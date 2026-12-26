// Parse the final package independently of the writer.
const fs=require('fs'),assert=require('assert/strict'),crypto=require('crypto'),z=require('node:zlib')
const b=fs.readFileSync('LensDockUSB.apk'),e=b.length-22
const n=i=>b.readUInt32LE(i),h=i=>b.readUInt16LE(i),l=i=>Number(b.readBigUInt64LE(i))
assert.equal(n(e),0x06054b50)
const cd=n(e+16),block=cd-8-l(cd-24)
assert.equal(b.toString('ascii',cd-16,cd),'APK Sig Block 42')
assert.equal(l(block),cd-block-8)
assert.equal(n(block+16),0x7109871a)
let cursor=block+20
const get=()=>{const p=cursor;cursor+=4+n(p);return b.subarray(p+4,cursor)}
const read=a=>{let o=0;return ()=>{let len=a.readUInt32LE(o);o+=4;assert(o+len<=a.length);return a.subarray(o,(o+=len))}}
const signer=read(read(get())()),data=signer(),signatures=read(signer())(),key=signer()
const fields=read(data),digests=read(fields())(),cert=new crypto.X509Certificate(read(fields())())
assert.equal(fields().length,0)
assert.equal(signatures.readUInt32LE(),259);assert.equal(digests.readUInt32LE(),259)
assert.deepEqual(cert.publicKey.export({format:'der',type:'spki'}),key)
assert(crypto.verify('sha256',data,cert.publicKey,read(signatures.subarray(4))()))
const end=Buffer.from(b.subarray(e));end.writeUInt32LE(block,16)
const digest=crypto.createHash('sha256').update(Buffer.from([90,3,0,0,0]))
for(let piece of [b.subarray(0,block),b.subarray(cd,e),end]){
 const hdr=Buffer.alloc(5);hdr[0]=165;hdr.writeUInt32LE(piece.length,1)
 digest.update(crypto.createHash('sha256').update(hdr).update(piece).digest())
}
assert.deepEqual(digest.digest(),read(digests.subarray(4))())
const files={}
for(let i=cd;i<e;i+=46+h(i+28)+h(i+30)+h(i+32)){
 assert.equal(n(i),0x02014b50)
 let p=n(i+42),at=p+30+h(p+26)+h(p+28)
 assert.equal(at%4,0)
 let x=b.subarray(at,at+n(i+20));assert.equal(z.crc32(x),n(i+16))
 files[b.toString('ascii',i+46,i+46+h(i+28))]=x
}
const dex=files['classes.dex'],xml=files['AndroidManifest.xml']
assert.equal(xml.readUInt32LE(4),xml.length)
const u=i=>dex.readUInt32LE(i),s=i=>dex.readUInt16LE(i)
assert.equal(u(32),dex.length)
assert.deepEqual(dex.subarray(12,32),crypto.createHash('sha1').update(dex.subarray(32)).digest())
const strs=Array.from({length:u(56)},(_,k)=>{const at=u(u(60)+k*4);return dex.toString('utf8',at+1,dex.indexOf(0,at+1))})
assert.deepEqual([...strs].sort(),strs)
const types=Array.from({length:u(64)},(_,k)=>strs[u(u(68)+4*k)])
assert.deepEqual([...types].sort(),types)
const methods=Array.from({length:u(88)},(_,k)=>{const at=u(92)+k*8;return [s(at),u(at+4),s(at+2)]})
assert.deepEqual(methods.slice().sort((a,b)=>a[0]-b[0]||a[1]-b[1]||a[2]-b[2]),methods)
let pos=u(u(100)+24)
function leb(){let n=0,i=0,t;do{t=dex[pos++];n|=(t&127)<<i;i+=7}while(t&128);return n}
const sizes=[leb(),leb(),leb(),leb()]
for(let k=0;k<sizes[0]+sizes[1];k++){leb();leb()}
let count=0
for(let size of sizes.slice(2)){
 let id=0
 for(let k=0;k<size;k++){
  id+=leb();leb();let off=leb()
  assert.equal(off%4,0)
  const name=strs[methods[id][1]],length=u(off+12),starts=new Set(),targets=[]
  for(let pc=0;pc<length;){
   starts.add(pc)
   const at=off+16+pc*2,op=dex[at]
   let width=[10,12,13,14].includes(op)?1:[20,110,111,112,113,114,118].includes(op)?3:2
   if([56,57,41,50,51,53].includes(op))targets.push(pc+dex.readInt16LE(at+2))
   pc+=width;assert(pc<=length)
  }
  for(const t of targets)assert(starts.has(t),name)
  count++
 }
}
assert.equal(count,12)
console.log('PASS: v2 signature, contents digest, ZIP CRC and alignment, DEX tables and branches for '+count+' methods')
