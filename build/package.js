// ZIP entries and Android v2 signature packaging. Standard Node crypto primitives.
require('./activity');require('./manifest')
const fs=require('fs'),crypto=require('crypto'),{crc32}=require('node:zlib')
const B=Buffer,c=(...xs)=>B.concat(xs),u=n=>{let b=B.alloc(4);b.writeUInt32LE(n>>>0);return b},h=n=>u(n).subarray(0,2),q=n=>c(u(n),u(0)),lp=b=>c(u(b.length),b)
const sha=b=>crypto.createHash('sha256').update(b).digest()
const key=crypto.createPrivateKey({key:fs.readFileSync('build/private.pk8'),format:'der',type:'pkcs8'})
const cert=fs.readFileSync('build/signing.der'),pub=new crypto.X509Certificate(cert).publicKey
const local=[],index=[]
let off=0
for(let name of ['AndroidManifest.xml','classes.dex']){
 const n=B.from(name),data=fs.readFileSync('build/'+name),pad=(-off-36-n.length)&3
 const extra=c(h(0xd935),h(pad+2),h(4),B.alloc(pad))
 const head=c(h(20),h(0),h(0),h(0),h(0x5c21),u(crc32(data)),u(data.length),u(data.length),h(n.length))
 const entry=c(u(0x04034b50),head,h(extra.length),n,extra,data)
 local.push(entry)
 index.push(c(u(0x02014b50),h(20),head,h(0),h(0),h(0),h(0),u(0),u(off),n))
 off+=entry.length
}
const start=c(...local),central=c(...index),end=n=>c(u(0x06054b50),u(0),h(2),h(2),u(central.length),u(n),h(0))
const chunks=[]
for(const part of [start,central,end(off)])for(let j=0;j<part.length;j+=1048576)chunks.push(sha(c(B.from([0xa5]),lp(part.subarray(j,j+1048576)))))
const hash=sha(c(B.from([0x5a]),u(chunks.length),...chunks))
const algorithm=u(0x103),sequence=b=>lp(lp(c(algorithm,lp(b))))
const signed=c(sequence(hash),lp(lp(cert)),u(0))
const sig=crypto.sign('sha256',signed,key)
if(!crypto.verify('sha256',signed,pub,sig))throw Error('Signing failed')
const signer=c(lp(signed),sequence(sig),lp(pub.export({type:'spki',format:'der'})))
const pair=c(u(0x7109871a),lp(lp(signer))),entries=c(q(pair.length),pair)
const size=q(entries.length+24),block=c(size,entries,size,B.from('APK Sig Block 42'))
fs.writeFileSync('LensDockUSB.apk',c(start,block,central,end(off+block.length)))
