-- LensDock USB. Windows x64 / OBS Studio 32 with LuaJIT.
local obs,ffi,bit=obslua,require("ffi"),require("bit")
ffi.cdef[[
void *gs_effect_create(const char*,const char*,char**);
void gs_effect_destroy(void*);
void *gs_effect_get_param_by_name(void*,const char*);
void gs_effect_set_float(void*,float);
void gs_effect_set_texture(void*,void*);
_Bool gs_effect_loop(void*,const char*);
void gs_draw_sprite(void*,unsigned int,unsigned int,unsigned int);
typedef uintptr_t LDsocket;
typedef struct { unsigned short family, port; unsigned int ip; unsigned char zero[8]; } LDaddr;
typedef struct { unsigned int version; void *cb; int quiet, external; } LDinit;
typedef struct { int x,y,w,h; } LDrect;
typedef struct { unsigned int w,h; int stride,format; void *pixels; uintptr_t reserved; } LDbits;
int WSAStartup(unsigned short,void*); int WSACleanup(void); int WSAGetLastError(void);
LDsocket socket(int,int,int); int closesocket(LDsocket);
int bind(LDsocket,const LDaddr*,int); int listen(LDsocket,int);
LDsocket accept(LDsocket,void*,void*); int ioctlsocket(LDsocket,long,unsigned long*);
int recv(LDsocket,char*,int,int); unsigned short htons(unsigned short);
int GdiplusStartup(uintptr_t*,const LDinit*,void*); void GdiplusShutdown(uintptr_t);
void *SHCreateMemStream(const unsigned char*,unsigned int);
int GdipCreateBitmapFromStream(void*,void**); int GdipDisposeImage(void*);
int GdipGetImageWidth(void*,unsigned int*); int GdipGetImageHeight(void*,unsigned int*);
int GdipBitmapLockBits(void*,const LDrect*,unsigned int,int,LDbits*);
int GdipBitmapUnlockBits(void*,LDbits*);
void *gs_texture_create(unsigned int,unsigned int,int,unsigned int,const unsigned char**,unsigned int);
void gs_texture_destroy(void*);
void gs_texture_set_image(void*,const unsigned char*,unsigned int,_Bool);
void obs_source_draw(void*,int,int,unsigned int,unsigned int,_Bool);
unsigned long long GetTickCount64(void);
]]
local net,gd,sh,lib=ffi.load("ws2_32"),ffi.load("gdiplus"),ffi.load("shlwapi"),ffi.load("obs")
local invalid=ffi.cast("LDsocket",-1)
local function now() return tonumber(ffi.C.GetTickCount64()) end
local function log(t) obs.script_log(obs.LOG_INFO,"LensDock: "..t) end
local function nonblock(s)
 return net.ioctlsocket(s,-2147195266,ffi.new("unsigned long[1]",1))==0
end
local function disconnect(d)
 if d.client then net.closesocket(d.client) end
 d.client=nil; d.used=0; d.need=4; d.header=true; d.live=false
end
local function listen(d)
 if d.server then return true end
 local s=net.socket(2,1,6)
 if s==invalid then return false end
 local a=ffi.new("LDaddr",{2,net.htons(47838),0x0100007f})
 if not nonblock(s) or net.bind(s,a,16)~=0 or net.listen(s,1)~=0 then
  net.closesocket(s);return false
 end
 d.server=s;return true
end
local function poll(d)
 local t=now()
 if not d.server and t>=d.retry then
  d.retry=t+3000
  if not listen(d) then return end
 end
 if not d.server then return end
 if not d.client then
  local c=net.accept(d.server,nil,nil)
  if c==invalid then return end
  if not nonblock(c) then net.closesocket(c);return end
  d.client=c;d.last=t;log('Connected to phone')
 end
 if t-d.last>2600 then disconnect(d);return end
 local newest
 for i=1,24 do
  local n=net.recv(d.client,ffi.cast("char*",d.buf)+d.used,d.need-d.used,0)
  if n<0 and net.WSAGetLastError()==10035 then break end
  if n<=0 then disconnect(d);return end
  d.used=d.used+n
  if d.used==d.need then
   local b=d.buf
   if d.header then
    if b[0]>1 then disconnect(d);return end
    d.pendingRotation=b[0]
    d.need=(b[1]*256+b[2])*256+b[3]
    if d.need<32 or d.need>2097152 then disconnect(d);return end
   else
    if b[0]~=255 or b[1]~=216 or b[d.need-2]~=255 or b[d.need-1]~=217 then disconnect(d);return end
    d.rotation=d.pendingRotation;newest=ffi.string(b,d.need);d.need=4;d.last=t
   end
   d.header=not d.header;d.used=0
  end
 end
 return newest
end
local function decode(jpeg,upload)
 local stream=sh.SHCreateMemStream(jpeg,#jpeg)
 if stream==nil then return false end
 local bitmap=ffi.new("void*[1]")
 local ok=false
 if gd.GdipCreateBitmapFromStream(stream,bitmap)==0 and bitmap[0]~=nil then
  local b=bitmap[0]
  local w,h=ffi.new("unsigned int[1]"),ffi.new("unsigned int[1]")
  if gd.GdipGetImageWidth(b,w)==0 and gd.GdipGetImageHeight(b,h)==0 and w[0]>0 and h[0]>0 and w[0]<=4096 and h[0]<=4096 then
   local rect=ffi.new("LDrect",{0,0,w[0],h[0]})
   local bits=ffi.new("LDbits")
   if gd.GdipBitmapLockBits(b,rect,1,0x26200a,bits)==0 then
    if bits.stride>=4*w[0] then ok=upload(bits.pixels,bits.stride,w[0],h[0]) end
    gd.GdipBitmapUnlockBits(b,bits)
   end
  end
  gd.GdipDisposeImage(b)
 end
 local vtbl=ffi.cast("void***",stream)[0]
 ffi.cast("unsigned long(*)(void*)",vtbl[2])(stream)
 return ok
end
local shader=[[
uniform float4x4 ViewProj;
uniform texture2d image;
uniform float turn;
uniform float mirrorX;
uniform float keyOn;
uniform float keyLevel;
uniform float spillAmount;
uniform float soften;
uniform float style;
uniform float strength;
sampler_state samp { Filter = Linear; AddressU = Clamp; AddressV = Clamp; };
struct V { float4 pos : POSITION; float2 uv : TEXCOORD0; };
V VSMain(V v) {
 V o;
 o.pos=mul(float4(v.pos.xyz,1.0),ViewProj);
 o.uv=lerp(v.uv,1.0-v.uv,turn);
 o.uv.x=lerp(o.uv.x,1.0-o.uv.x,mirrorX);
 return o;
}
float4 nearPixel(float2 uv,float3 c) {
 float3 n=image.Sample(samp,uv).rgb;
 float3 d=n-c;
 float w=saturate(1.0-dot(d,d)*32.0);
 return float4(n,1.0)*w*w;
}
float4 PSMain(V v) : TARGET {
 float2 uv=v.uv;
 float3 c=image.Sample(samp,uv).rgb;
 float2 a=float2(1.7/1280.0,0.0);
 float2 b=float2(0.0,1.7/720.0);
 float4 sum=float4(c,1.0);
 sum+=nearPixel(uv+a,c)+nearPixel(uv-a,c)+nearPixel(uv+b,c)+nearPixel(uv-b,c);
 sum+=nearPixel(uv+a+b,c)+nearPixel(uv-a-b,c)+nearPixel(uv+a-b,c)+nearPixel(uv-a+b,c);
 float3 m=lerp(c,sum.rgb/sum.a,0.65);
 float chroma=min(m.g-m.r,(m.g-m.b)*1.35);
 float score=chroma/(0.24+m.g);
 float dark=1.0-smoothstep(0.13,0.34,m.g);
 score-=dark*0.123;
 float edge=0.22-0.23*keyLevel;
 float opacity=1.0-keyOn*smoothstep(edge,edge+0.095,score);
 float skin=smoothstep(-0.025,0.06,c.r-c.b)*smoothstep(-0.045,0.025,c.r-c.g);
 c=lerp(c,sum.rgb/sum.a,skin*soften);
 float excess=max(0.0,c.g-max(c.r,c.b));
 c.g-=keyOn*spillAmount*excess;
 float neutral=smoothstep(0.018,0.080,m.g-m.r)*(1.0-smoothstep(0.20,0.43,m.g));
 c=lerp(c,float3(c.r,c.r,c.r)*0.4+c.g*0.6,neutral*keyOn*spillAmount);
 float y=dot(c,float3(0.2126,0.7152,0.0722));
 float3 grade=c;
 if(style>3.5) grade=(c-0.5)*1.08+float3(0.49,0.51,0.54);
 else if(style>2.5) grade=c*float3(1.055,1.005,0.94)+float3(0.023,0.012,0.0);
 else if(style>1.5) grade=float3(y,y,y)*1.10-0.045;
 else if(style>0.5) grade=c+0.18*c*(1.0-c)+float3(0.012,0.004,0.0);
 return float4(saturate(lerp(c,grade,strength))*opacity,opacity);
}
technique Draw {
 pass {
  vertex_shader = VSMain(v);
  pixel_shader = PSMain(v);
 }
}
]]
local source={id="lensdock_usb_v1",output_flags=bit.bor(obs.OBS_SOURCE_VIDEO,obs.OBS_SOURCE_CUSTOM_DRAW or 8)}
source.get_defaults=function(s)
 obs.obs_data_set_default_int(s,"keylevel",55)
 obs.obs_data_set_default_int(s,"despill",85)
 obs.obs_data_set_default_int(s,"look",1)
 obs.obs_data_set_default_int(s,"soft",35)
 obs.obs_data_set_default_int(s,"mix",85)
end
source.update=function(d,s)
 d.look=obs.obs_data_get_int(s,"look")
 d.soft=obs.obs_data_get_int(s,"soft")/100
 d.mix=obs.obs_data_get_int(s,"mix")/100
 d.keyOn=obs.obs_data_get_bool(s,"screen") and 1 or 0
 d.keyLevel=obs.obs_data_get_int(s,"keylevel")/100
 d.spill=obs.obs_data_get_int(s,"despill")/100
 d.mirror=obs.obs_data_get_bool(s,"mirror") and 1 or 0
 d.invert=obs.obs_data_get_bool(s,"invert") and 1 or 0
end
source.get_name=function() return "LensDock USB Camera" end
source.create=function(settings)
 local d={buf=ffi.new("unsigned char[2097152]"),w=1280,h=720,retry=0,token=ffi.new("uintptr_t[1]")}
 if settings then
  source.update(d,settings)
  obs.obs_enter_graphics()
  d.fx=lib.gs_effect_create(shader,"LensDock.effect",nil)
  obs.obs_leave_graphics()
  if d.fx==nil then log("Shader failed to compile") else log("Portrait filters ready") end
 end
 d.net=net.WSAStartup(514,ffi.new("unsigned char[512]"))==0
 d.gd=gd.GdiplusStartup(d.token,ffi.new("LDinit",{1,nil,0,1}),nil)==0
 disconnect(d)
 if not (d.net and d.gd and listen(d)) then log("Cannot listen yet. Use a single camera source and reuse it across scenes.") end
 return d
end
source.destroy=function(d)
 disconnect(d)
 if d.server then net.closesocket(d.server) end
 if d.tex~=nil then obs.obs_enter_graphics();lib.gs_texture_destroy(d.tex);obs.obs_leave_graphics() end
 if d.fx~=nil then obs.obs_enter_graphics();lib.gs_effect_destroy(d.fx);obs.obs_leave_graphics() end
 if d.gd then gd.GdiplusShutdown(d.token[0]) end
 if d.net then net.WSACleanup() end
end
source.get_width=function(d) return d.w end
source.get_height=function(d) return d.h end
source.video_tick=function(d)
 if not d.ticked then log('Receiver active');d.ticked=true end
 local jpg=poll(d)
 if jpg and d.gd then
  if not d.frame then log('JPEG received: '..#jpg);d.frame=true end
  d.live=decode(jpg,function(p,stride,w,h)
   if not d.upload then log('Decoded '..w..'x'..h);d.upload=true end
   obs.obs_enter_graphics()
   if d.tex~=nil and (w~=d.w or h~=d.h) then lib.gs_texture_destroy(d.tex);d.tex=nil end
   d.w=w;d.h=h
   if d.tex==nil then d.tex=lib.gs_texture_create(w,h,obs.GS_BGRA or 5,1,nil,obs.GS_DYNAMIC or 2) end
   if d.tex~=nil then lib.gs_texture_set_image(d.tex,ffi.cast("const unsigned char*",p),stride,false) end
   obs.obs_leave_graphics()
   return d.tex~=nil
  end)
 end
end
source.video_render=function(d)
 if d.live and d.tex~=nil then
  if not d.drawn then log('Drawing video');d.drawn=true end
  if d.fx==nil then return end
  local function param(k) return lib.gs_effect_get_param_by_name(d.fx,k) end
  lib.gs_effect_set_texture(param("image"),d.tex)
  lib.gs_effect_set_float(param("turn"),bit.bxor(d.rotation or 0,d.invert))
  lib.gs_effect_set_float(param("keyOn"),d.keyOn)
  lib.gs_effect_set_float(param("keyLevel"),d.keyLevel)
  lib.gs_effect_set_float(param("spillAmount"),d.spill)
  lib.gs_effect_set_float(param("mirrorX"),d.mirror)
  lib.gs_effect_set_float(param("style"),d.look)
  lib.gs_effect_set_float(param("strength"),d.mix)
  lib.gs_effect_set_float(param("soften"),d.soft)
  while lib.gs_effect_loop(d.fx,"Draw") do lib.gs_draw_sprite(d.tex,0,d.w,d.h) end
 end
end
local status="Connect one authorized Android phone, then click Connect USB."
local function usb(remove)
 local adb
 for _,file in ipairs({(os.getenv("LOCALAPPDATA") or "").."\\Android\\Sdk\\platform-tools\\adb.exe",
  "C:\\Program Files\\obs-studio\\data\\obs-plugins\\droidcam-obs\\adb\\adb.exe"}) do
  local handle=io.open(file,"rb")
  if handle then handle:close();adb=file;break end
 end
 if not adb then status="ADB missing. Install Android platform tools in the default SDK folder."
 else
  local args=remove and "reverse --remove tcp:47838" or "reverse tcp:47838 tcp:47838"
  if remove=="copy" then
   local apk=script_path().."LensDockUSB.apk"
   if apk:find('[%%!"&|<>^]') then status="Copy the APK manually from the LensDock folder.";return end
   local file=io.open(apk,"rb")
   if not file then status="Place LensDockUSB.apk next to LensDock.lua first.";return end
   file:close()
   args='-d push "'..apk..'" /sdcard/Download/LensDockUSB.apk'
  else
   args="-d "..args
  end
  local function run(cmd)
   local pipe=io.popen('""'..adb..'" '..cmd..' 2>&1"',"r")
   if not pipe then return "error: cannot launch adb" end
   local reply=pipe:read("*a")
   pipe:close()
   return reply
  end
  local state=run("-d get-state")
  if not state:match("^device%s*$") and not state:match("\ndevice%s*$") then
   status="USB: "..(state:match("([^\r\n]+)%s*$") or "no phone detected"):sub(1,140)
   log(status);return
  end
  local reply=run(args)
  if not reply:find("error") and not reply:find("failed") and (remove or run("-d reverse --list"):find("tcp:47838 tcp:47838",1,true)) then status=remove=="copy" and "Open LensDockUSB.apk in Downloads on the phone." or remove and "USB forwarding removed." or "USB ready. Tap Start on your phone."
  else status="USB route failed. "..reply:sub(1,120) end
 end
 log(status)
end
local function describe(d)
 if not d or not d.net or not d.gd then return "Receiver unavailable. Check the OBS script log." end
 if d.fx==nil then return "Video effect unavailable. Reload LensDock and check the script log." end
 if not d.server then return "Port 47838 unavailable. Reuse one LensDock source across scenes." end
 if not d.client or now()-d.last>2600 then return "No video. Connect USB, then tap Start and keep LensDock open." end
 if not d.live then return "Connected. Waiting for a valid frame." end
 return string.format("Receiving %d x %d video over USB.",d.w,d.h)
end
local function properties(d)
 local p=obs.obs_properties_create()
 local function button(title,id,remove)
  obs.obs_properties_add_button(p,id,title,function(props)
   usb(remove)
   obs.obs_property_set_description(obs.obs_properties_get(props,"state"),status)
   return true
  end)
 end
 obs.obs_properties_add_text(p,"state",d and describe(d) or status,obs.OBS_TEXT_INFO)
 if d then
  obs.obs_properties_add_button(p,"check","Check video status",function(props)
   obs.obs_property_set_description(obs.obs_properties_get(props,"state"),describe(d))
   return true
  end)
 end
 button("Copy APK to phone Downloads","copy_apk","copy")
 button("Connect USB","connect",false);button("Remove USB forwarding","disconnect",true)
 return p
end
source.get_properties=function(d)
 local p=properties(d)
 obs.obs_properties_add_bool(p,"screen","Green screen")
 obs.obs_properties_add_int_slider(p,"keylevel","Green removal",0,100,1)
 obs.obs_properties_add_int_slider(p,"despill","Green spill reduction",0,100,1)
 local list=obs.obs_properties_add_list(p,"look","Look",obs.OBS_COMBO_TYPE_LIST,obs.OBS_COMBO_FORMAT_INT)
 for i,name in ipairs({"Original","Soft light","Black & white","Golden hour","Cool contrast"}) do obs.obs_property_list_add_int(list,name,i-1) end
 obs.obs_properties_add_int_slider(p,"mix","Look intensity",0,100,1)
 obs.obs_properties_add_int_slider(p,"soft","Skin smoothing",0,100,1)
 obs.obs_properties_add_bool(p,"mirror","Mirror horizontally")
 obs.obs_properties_add_bool(p,"invert","Rotate 180 degrees")
 return p
end
function script_properties() return properties() end
function script_description() return "LensDock USB  |  Add LensDock USB Camera under Sources. Connect the phone here or in source properties. No browser or cloud service." end
obs.obs_register_source(source)
-- Local integration test provides this callback only in the test harness.
if _G.lensdock_test then lensdock_test(source,poll,decode,describe) end
