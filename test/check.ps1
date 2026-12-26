Set-Location (Split-Path $PSScriptRoot -Parent)
[Environment]::CurrentDirectory=$pwd.Path
$ErrorActionPreference="Stop"
$bin="C:\Program Files\obs-studio\bin\64bit"
$env:PATH="$bin;$env:PATH"
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class LuaTest {
 [DllImport("lua51.dll")] public static extern IntPtr luaL_newstate();
 [DllImport("lua51.dll")] public static extern void luaL_openlibs(IntPtr L);
 [DllImport("lua51.dll")] public static extern int luaL_loadstring(IntPtr L,string s);
 [DllImport("lua51.dll")] public static extern int lua_pcall(IntPtr L,int n,int r,int e);
 [DllImport("lua51.dll")] public static extern IntPtr lua_tolstring(IntPtr L,int n,IntPtr l);
 [DllImport("lua51.dll")] public static extern void lua_close(IntPtr L);
 public static void run(IntPtr L,string s) {
 if(luaL_loadstring(L,s)!=0||lua_pcall(L,0,0,0)!=0) throw new Exception(Marshal.PtrToStringAnsi(lua_tolstring(L,-1,IntPtr.Zero)));
 }
}
'@
$L=[LuaTest]::luaL_newstate()
[LuaTest]::luaL_openlibs($L)
try {
[LuaTest]::run($L,@'
obslua={OBS_SOURCE_VIDEO=1,obs_register_source=function(s) src=s end,script_log=function(_,x) print(x) end}
function lensdock_test(s,p,d,describe) poll=p;decode=d;status=describe end
local file=assert(io.open("LensDock.lua","rb"))
local code=file:read("*a");file:close()
assert(loadstring((code:gsub("htons%(47838%)","htons(47839)"))))()
d=src.create()
assert(d.net and d.gd and d.server,"Startup failed")
local sample={net=true,gd=true,server=true,fx=true}
assert(status(sample):find("No video"))
sample.client=true;sample.last=tonumber(require("ffi").C.GetTickCount64())
assert(status(sample):find("Waiting"))
sample.live=true;sample.w=1280;sample.h=720
assert(status(sample):find("1280 x 720"))
sample.last=sample.last-3000
assert(status(sample):find("No video"))
'@)
$c=[net.sockets.tcpclient]::new("127.0.0.1",47839)
$s=$c.GetStream()
Add-Type -AssemblyName System.Drawing
$bitmap=[Drawing.Bitmap]::new(320,180)
$graphics=[Drawing.Graphics]::FromImage($bitmap)
$buffer=[IO.MemoryStream]::new()
try {
 $graphics.Clear([Drawing.Color]::Navy)
 $graphics.FillEllipse([Drawing.Brushes]::Aqua,120,50,80,80)
 $bitmap.Save($buffer,[Drawing.Imaging.ImageFormat]::Jpeg)
 $b=$buffer.ToArray()
} finally {
 $buffer.Dispose()
 $graphics.Dispose()
 $bitmap.Dispose()
}
$header=[bitconverter]::GetBytes([net.ipaddress]::HostToNetworkOrder([int]$b.Length))
$s.Write($header,0,2)
[LuaTest]::run($L,'assert(poll(d)==nil)')
$s.Write($header,2,2)
$s.Write($b,0,$b.Length)
Start-Sleep -Milliseconds 80
[LuaTest]::run($L,@'
local jpg=assert(poll(d),"No frame")
assert(d.rotation==0);assert(decode(jpg,function(p,stride,w,h)
 assert(w==320 and h==180 and stride>=1280)
 local pixel=require("ffi").cast("unsigned char*",p)+90*stride+160*4
 assert(pixel[1]>200 and pixel[3]==255)
 return true
end),"Decode failed")
'@)
$c.Dispose()
[LuaTest]::run($L,'poll(d); assert(not d.client and not d.live)')
$c=[net.sockets.tcpclient]::new("127.0.0.1",47839)
$s=$c.GetStream()
$s.Write([byte[]](255,255,255,255),0,4)
Start-Sleep -Milliseconds 60
[LuaTest]::run($L,'assert(not poll(d) and not d.client)')
$c.Dispose()
$c=[net.sockets.tcpclient]::new("127.0.0.1",47839)
$s=$c.GetStream()
$header[0]=1
$s.Write($header,0,4)
$s.Write($b,0,$b.Length)
Start-Sleep -Milliseconds 60
[LuaTest]::run($L,'assert(poll(d) and d.rotation==1);src.destroy(d)')
$c.Dispose()
'PASS: receiver status, both orientation flags, malformed length rejection, reconnect, OBS LuaJIT, TCP reassembly, JPEG decode, pixels, disconnect'
}finally{[LuaTest]::lua_close($L)}
