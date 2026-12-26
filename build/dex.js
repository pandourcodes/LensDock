// Small DEX writer for the LensDock activity. Only single-word parameters.
const fs=require('fs'),crypto=require('crypto')
const B=Buffer,cat=(...xs)=>B.concat(xs),u=n=>{let b=B.alloc(4);b.writeUInt32LE(n>>>0);return b},h=n=>{let b=B.alloc(2);b.writeUInt16LE(n&65535);return b},bytes=(...a)=>B.from(a)
function leb(n){let a=[];do{a.push((n&127)|(n>=128?128:0));n>>>=7}while(n);return B.from(a)}
const S=new Set,T=new Set,P=new Map,F=new Map,M=new Map,code=[]
const str=x=>(S.add(x),x),type=x=>(T.add(str(x)),x)
const short=x=>x.length>1?'L':x
function proto(r,args){
 const key=r+'('+args.join('')+')'
 P.set(key,{key,r:type(r),args:args.map(type),short:str([r,...args].map(short).join(''))})
 return key
}
function method(c,n,r,args){
 let p=proto(r,args),key=c+'->'+n+p
 M.set(key,{key,c:type(c),n:str(n),p})
 return key
}
function field(c,n,t){let key=c+'->'+n+':'+t;F.set(key,{key,c:type(c),n:str(n),t:type(t)});return key}
const me=type('Ldev/lensdock/usb/Main;'),base=type('Landroid/app/Activity;')
const interfaces=['Landroid/view/SurfaceHolder$Callback;','Landroid/view/View$OnClickListener;','Landroid/hardware/Camera$PreviewCallback;','Ljava/lang/Runnable;'].map(type)
const own={}
function fields(map){for(const [name,t] of Object.entries(map))own[name]=field(me,name,t)}
function fn(name,args,body){
 const key=method(me,name,'V',args),ops=[],labels={},tries=[]
 let pc=0,maxOut=0
 function emit(...words){ops.push(...words);pc+=words.length}
 const reg=(op,a,b)=>op|(a<<8)|(b<<12)
 const e={
 label:l=>{if(l in labels)throw Error(l);labels[l]=pc},
 guard:(a,b,c)=>tries.push([a,b,c]),
 exception:r=>emit(13|(r<<8)),
 ret:()=>emit(14),
 long:(r,v)=>emit(22|(r<<8),v),
 c:(r,v)=>{if(v>=-32768&&v<=32767)emit(19|(r<<8),v);else emit(20|(r<<8),v,v>>>16)},
 s:(r,v)=>{str(v);emit(26|(r<<8),i=>i.s[v])},
 obj:(r,t)=>{type(t);emit(34|(r<<8),i=>i.t[t])},
 array:(r,n,t)=>{type(t);emit(reg(35,r,n),i=>i.t[t])},
 putArray:(r,arr,idx)=>emit(77|(r<<8),arr|(idx<<8)),
 get:(r,n,o=15-args.length)=>{let k=own[n];if(!k)throw Error(n);emit(reg(F.get(k).t==='I'?82:84,r,o),i=>i.f[k])},
 put:(r,n,o=15-args.length)=>{let k=own[n];if(!k)throw Error(n);emit(reg(F.get(k).t==='I'?89:91,r,o),i=>i.f[k])},
 ext:(r,o,c,n)=>{let k=field(c,n,'I');emit(reg(82,r,o),i=>i.f[k])},
 branch:(op,a,b,l)=>{let offset=pc;emit(reg(op,a,b),()=>labels[l]-offset)},
 plus:(r,v)=>emit(216|(r<<8),r|(v<<8)),
 add:(a,b)=>emit(144|(a<<8),a|(b<<8)),
 test:(r,l,nonzero=false)=>{let offset=pc;emit((nonzero?57:56)|(r<<8),()=>labels[l]-offset)},
 go:l=>{let offset=pc;emit(41,()=>labels[l]-offset)},
 call:(kind,c,n,r,params,regs,dest)=>{
  const key=method(c,n,r,params),count=regs.length
  if(count!==params.reduce((a,x)=>a+(x==='J'?2:1),0)+(kind==='s'?0:1)||regs.some(v=>v<0||v>15)||count>6)throw Error(key)
  maxOut=Math.max(count,maxOut)
  const op=({v:110,b:111,d:112,s:113,i:114})[kind]
  if(count>5){
   if(regs.some((v,j)=>v!==regs[0]+j))throw Error(key)
   emit((op+6)|(count<<8),i=>i.m[key],regs[0])
  }else emit(op|(count<<12)|((regs[4]||0)<<8),i=>i.m[key],regs.slice(0,4).reduce((a,v,j)=>a|(v<<(4*j)),0))
  if(dest!==undefined)emit((short(r)==='L'?12:10)|(dest<<8))
 }}
 body(e,15-args.length)
 code.push({key,direct:name==='<init>',make:i=>{
  const words=ops.map(op=>typeof op==='function'?op(i):op)
  if(words.some(v=>!Number.isInteger(v)))throw Error('Bad instruction '+name)
  let ts=[],handlers=leb(tries.length)
  for(const [a,b,c]of tries){
   ts.push(u(labels[a]),h(labels[b]-labels[a]),h(handlers.length))
   handlers=cat(handlers,bytes(0),leb(labels[c]))
  }
  return cat(h(16),h(1+args.length),h(maxOut),h(tries.length),u(0),u(words.length),...words.map(h),
   tries.length&&words.length%2?h(0):B.alloc(0),...ts,tries.length?handlers:B.alloc(0))
 }})
}
function build(){
 const s=[...S].sort(),t=[...T].sort(),idx=a=>Object.fromEntries(a.map((v,j)=>[v.key||v,j]))
 const i={s:idx(s),t:idx(t)}
 const cmp=(x,y)=>x<y?-1:x>y?1:0
 function listcmp(x,y){for(let j=0;j<Math.min(x.length,y.length);j++){let d=cmp(x[j],y[j]);if(d)return d}return x.length-y.length}
 const p=[...P.values()].sort((a,b)=>cmp(a.r,b.r)||listcmp(a.args,b.args))
 i.p=idx(p)
 const f=[...F.values()].sort((a,b)=>cmp(a.c,b.c)||cmp(a.n,b.n)||cmp(a.t,b.t))
 const m=[...M.values()].sort((a,b)=>cmp(a.c,b.c)||cmp(a.n,b.n)||i.p[a.p]-i.p[b.p])
 i.f=idx(f);i.m=idx(m)
 const so=112,to=so+4*s.length,po=to+4*t.length,fo=po+12*p.length,mo=fo+8*f.length,co=mo+8*m.length,data=co+32
 let pos=data,parts=[],map=[[0,1,0],[1,s.length,so],[2,t.length,to],[3,p.length,po],[4,f.length,fo],[5,m.length,mo],[6,1,co]]
 const append=b=>{let a=pos;parts.push(b);pos+=b.length;return a}
 const align=()=>append(B.alloc((-pos)&3))
 map.push([0x2002,s.length,pos])
 const strings=s.map(v=>u(append(cat(leb(v.length),B.from(v),bytes(0)))))
 const lists=new Map()
 function typelist(a){
  if(!a.length)return 0
  const k=a.join(',')
  if(!lists.has(k)){align();lists.set(k,append(cat(u(a.length),...a.map(v=>h(i.t[v])))))}
  return lists.get(k)
 }
 const iface=typelist(interfaces.sort())
 const protos=p.map(x=>cat(u(i.s[x.short]),u(i.t[x.r]),u(typelist(x.args))))
 map.push([0x1001,lists.size,iface]);align()
 code.sort((a,b)=>i.m[a.key]-i.m[b.key]);map.push([0x2001,code.length,pos])
 for(const c of code){align();c.at=append(c.make(i))}
 const members=f.filter(v=>v.c===me),direct=code.filter(x=>x.direct),virt=code.filter(x=>!x.direct)
 const seq=(a,id,writer)=>{let last=0;return a.map(v=>{let n=id[v.key],b=cat(leb(n-last),writer(v));last=n;return b})}
 const cls=append(cat(leb(0),leb(members.length),leb(direct.length),leb(virt.length),...seq(members,i.f,()=>leb(0x41)),
 ...[direct,virt].flatMap(a=>seq(a,i.m,v=>cat(leb(v.direct?0x10001:1),leb(v.at))))))
 map.push([0x2000,1,cls]);align();let mapAt=pos;map.push([0x1000,1,pos])
 append(cat(u(map.length),...map.map(([k,n,o])=>cat(h(k),h(0),u(n),u(o)))))
 const dex=cat(B.from('dex\n035\0'),B.alloc(24),...[pos,112,0x12345678,0,0,mapAt,s.length,so,t.length,to,p.length,po,f.length,fo,m.length,mo,1,co,pos-data,data].map(u),
 ...strings,...t.map(v=>u(i.s[v])),...protos,...f.map(v=>cat(h(i.t[v.c]),h(i.t[v.t]),u(i.s[v.n]))),
 ...m.map(v=>cat(h(i.t[v.c]),h(i.p[v.p]),u(i.s[v.n]))),
 ...[i.t[me],1,i.t[base],iface,-1,0,cls,0].map(u),...parts)
 if(pos!==dex.length)throw Error('bad offsets')
 crypto.createHash('sha1').update(dex.subarray(32)).digest().copy(dex,12)
 let a=1,b=0;for(let n of dex.subarray(12)){a=(a+n)%65521;b=(b+a)%65521}
 dex.writeUInt32LE((a+b*65536)>>>0,8)
 fs.writeFileSync('build/classes.dex',dex)
}
module.exports={me,base,fields,fn,build}
