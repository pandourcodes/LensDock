const B=Buffer,u=x=>{let b=B.alloc(4);b.writeUInt32LE(x>>>0);return b},h=x=>u(x).subarray(0,2),c=(...x)=>B.concat(x)
const ids={theme:0x01010000,label:0x01010001,name:0x01010003,exported:0x01010010,screenOrientation:0x0101001e,minSdkVersion:0x0101020c,versionCode:0x0101021b,versionName:0x0101021c,targetSdkVersion:0x01010270,allowBackup:0x01010280}
const strs=Object.keys(ids),at=s=>{if(!strs.includes(s))strs.push(s);return strs.indexOf(s)}
const xml=[],prefix=at('android'),ns=at('http://schemas.android.com/apk/res/android')
function chunk(kind,head,body){return c(h(kind),h(head),u(body.length+8),body)}
function node(kind,...parts){xml.push(chunk(kind,16,c(u(1),u(-1),...parts)))}
function element(n,attrs={},children=()=>{}){
 const a=Object.entries(attrs).sort(([x],[y])=>(ids[x]||0)-(ids[y]||0)).map(([k,v])=>{
  let type=typeof v==='boolean'?18:typeof v==='string'?3:k==='theme'?1:16
  let data=type===3?at(v):type===18?(v?-1:0):v
  return c(u(ids[k]?ns:-1),u(at(k)),u(type===3?data:-1),h(8),h(type<<8),u(data))
 })
 node(0x102,u(-1),u(at(n)),h(20),h(20),h(a.length),h(0),h(0),h(0),...a)
 children();node(0x103,u(-1),u(at(n)))
}
node(0x100,u(prefix),u(ns))
element('manifest',{package:'dev.lensdock.usb',versionCode:2,versionName:'1.1'},()=>{
 element('uses-sdk',{minSdkVersion:26,targetSdkVersion:35})
 for(const name of ['android.permission.CAMERA','android.permission.INTERNET'])element('uses-permission',{name})
 element('application',{label:'LensDock USB',theme:0x01030007,allowBackup:false},()=>{
  element('activity',{name:'dev.lensdock.usb.Main',screenOrientation:0,exported:true},()=>{
   element('intent-filter',{},()=>{element('action',{name:'android.intent.action.MAIN'});element('category',{name:'android.intent.category.LAUNCHER'})})
  })
 })
})
node(0x101,u(prefix),u(ns))
let pos=0,offsets=[]
const strings=strs.map(s=>{const b=c(h(s.length),B.from(s,'utf16le'),h(0));offsets.push(u(pos));pos+=b.length;return b})
const pool=chunk(1,28,c(u(strs.length),u(0),u(0),u(28+4*strs.length),u(0),...offsets,...strings,B.alloc((-pos)&3)))
const map=chunk(0x180,8,c(...Object.values(ids).map(u)))
require('fs').writeFileSync('build/AndroidManifest.xml',chunk(3,8,c(pool,map,...xml)))
