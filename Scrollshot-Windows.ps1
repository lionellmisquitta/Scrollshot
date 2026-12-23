# Scrollshot for Windows PowerShell 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
if (-not ('ScrollshotWindows' -as [type])) {
    Add-Type -ReferencedAssemblies 'System.dll','System.Drawing.dll','System.Windows.Forms.dll' -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Diagnostics;

public static class ScrollshotWindows {
 [StructLayout(LayoutKind.Sequential)] struct Rect {public int left,top,right,bottom;}
 [StructLayout(LayoutKind.Sequential)] struct MouseInput {public int x,y,data,flags,time;public IntPtr extra;}
 [StructLayout(LayoutKind.Sequential)] struct Input {public int type;public MouseInput mouse;}
 [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
 [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr w,int flags);
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w,out Rect r);
 [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
 [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr mode);
 [DllImport("user32.dll")] static extern uint SendInput(uint n,Input[] inputs,int size);
 static IntPtr target;
 static Point pos;
 static Rectangle area;
 static List<string> images=new List<string>();
 static string reason="";
 static void Check(){
  if(GetAsyncKeyState(27)<0)throw new OperationCanceledException("Stopped with Escape.");
  if(target==IntPtr.Zero)return;
  Point p=Cursor.Position;
  if(GetForegroundWindow()!=target||GetAncestor(WindowFromPoint(p),2)!=target||
    Math.Abs(p.X-pos.X)>15||Math.Abs(p.Y-pos.Y)>15||
    GetAsyncKeyState(17)<0||GetAsyncKeyState(16)<0||GetAsyncKeyState(18)<0||GetAsyncKeyState(1)<0)
    throw new OperationCanceledException("Stopped because the pointer, keyboard or active window changed.");
  if(Bounds()!=area)throw new OperationCanceledException("The window moved or changed size.");
 }
 static Rectangle Bounds(){
  Rect r;if(!GetWindowRect(target,out r))throw new OperationCanceledException("Window unavailable.");
  return Rectangle.Intersect(Screen.FromPoint(pos).Bounds,Rectangle.FromLTRB(r.left,r.top,r.right,r.bottom));
 }
 static void Wait(int ms){for(int i=0;i<ms;i+=40){Check();Thread.Sleep(40);}Check();}
 static void Wheel(int amount){
  Check();
  Input input=new Input();input.mouse.flags=0x800;input.mouse.data=amount;
  if(SendInput(1,new Input[]{input},Marshal.SizeOf(typeof(Input)))!=1)
    throw new OperationCanceledException("Windows did not accept the scroll request.");
 }
 static Bitmap Snap(){
  Check();Bitmap b=new Bitmap(area.Width,area.Height,PixelFormat.Format24bppRgb);
  using(Graphics g=Graphics.FromImage(b))g.CopyFromScreen(area.Location,Point.Empty,area.Size);
  Check();return b;
 }
 static byte[] Sample(Bitmap b){
  byte[] a=new byte[128*96];
  using(Bitmap small=new Bitmap(b,128,96)){
   for(int i=0;i<a.Length;i++){Color c=small.GetPixel(i%128,i/128);a[i]=(byte)((c.R+2*c.G+c.B)/4);}
  }return a;
 }
 static bool Same(byte[] a,byte[] b){
  int changed=0;for(int i=0;i<a.Length;i++)if(Math.Abs(a[i]-b[i])>9&&++changed>15)return false;
  return true;
 }
 static long bytes;
 static void Save(Bitmap b){
  using(MemoryStream m=new MemoryStream()){
   b.Save(m,ImageFormat.Png);bytes+=m.Length;
   if(bytes>80000000)throw new OperationCanceledException("Memory limit reached. This is a partial capture.");
   images.Add(Convert.ToBase64String(m.GetBuffer(),0,(int)m.Length));
  }
 }
 static void Travel(bool up){
  byte[] last;
  using(Bitmap b=Snap()){last=Sample(b);if(!up)Save(b);}
  int still=0;
  for(int i=0;i<180;i++){
   Wheel(up?480:-120);Wait(up?320:440);
   using(Bitmap b=Snap()){
    byte[] now=Sample(b);
    if(Same(last,now)){
     if(++still>=3)return;
     Wait(240);
    }else{still=0;if(!up)Save(b);}
    last=now;
   }
  }
  throw new OperationCanceledException(up?"Could not find the top. Start closer to the top.":"Step limit reached. This is a partial capture.");
 }
 // Serve the result once on a random loopback port. No files or images are written to disk.
 static void Preview(string template){
  TcpListener server=new TcpListener(IPAddress.Loopback,0);server.Start();
  try{
   string host="127.0.0.1:"+((IPEndPoint)server.LocalEndpoint).Port;
   string route="/"+Guid.NewGuid().ToString("N");
   Process.Start(new ProcessStartInfo("http://"+host+route){UseShellExecute=true});
   Stopwatch clock=Stopwatch.StartNew();
   while(clock.Elapsed.TotalSeconds<60){
    if(!server.Pending()){Thread.Sleep(50);continue;}
    using(TcpClient c=server.AcceptTcpClient()){
     c.ReceiveTimeout=2000;c.SendTimeout=15000;
     using(NetworkStream s=c.GetStream()){
      StringBuilder header=new StringBuilder();
      try{for(int i=0;i<8192;i++){int n=s.ReadByte();if(n<0)break;header.Append((char)n);if(n==10&&header.ToString().EndsWith("\r\n\r\n"))break;}}catch(IOException){continue;}
      string h=header.ToString();
      if(!h.StartsWith("GET "+route+" HTTP/1.")||h.IndexOf("\r\nHost: "+host+"\r\n",StringComparison.OrdinalIgnoreCase)<0)continue;
      string[] halves=template.Split(new string[]{"/*FRAMES*/"},StringSplitOptions.None);
      using(StreamWriter w=new StreamWriter(s,new UTF8Encoding(false))){
       w.Write("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; frame-ancestors 'none'\r\nConnection: close\r\n\r\n");
       w.Write(halves[0]);bool first=true;
       foreach(string image in images){if(!first)w.Write(",");w.Write("'"+image+"'");first=false;}
       w.Write(halves[1].Replace("/*REASON*/",reason));return;
      }
     }
    }
   }
   throw new Exception("The browser did not connect within 60 seconds.");
  }finally{server.Stop();}
 }
 public static void Run(string html){
  target=IntPtr.Zero;images.Clear();bytes=0;reason="";
  IntPtr old=SetThreadDpiAwarenessContext(new IntPtr(-4));
  try{
   if(MessageBox.Show("After clicking OK you have 7 seconds to switch to the target window and point at its scrolling area. Release the mouse and keep it still.\n\nScrollshot will scroll to the top, then down. It captures visible pixels on this monitor, including anything covering the window. Hide notifications first. Avoid fields where scrolling changes values.\n\nPress Esc or move the mouse to stop. A local preview will open in your default browser. Save before closing or refreshing it.","Scrollshot | Automatic window capture",MessageBoxButtons.OKCancel,MessageBoxIcon.Information)!=DialogResult.OK)return;
   try{
    Wait(7000);pos=Cursor.Position;target=GetForegroundWindow();
    if(target==IntPtr.Zero)throw new OperationCanceledException("No active window.");
    area=Bounds();Check();
    if(area.Width<300||area.Height<250)throw new OperationCanceledException("Select a larger window.");
    Travel(true);Wait(600);Travel(false);
   }catch(OperationCanceledException ex){reason=ex.Message;}
   if(images.Count==0){MessageBox.Show(reason,"Scrollshot");return;}
   Preview(html);
  }finally{images.Clear();target=IntPtr.Zero;if(old!=IntPtr.Zero)SetThreadDpiAwarenessContext(old);}
 }
}
'@
}
$html = @'
<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Scrollshot &#8226; Long screenshots</title>
<style>
*{box-sizing:border-box}body{margin:0;color:#1c302e;background:#f7f8f5;font:15px/1.5 "Segoe UI",Arial,sans-serif}header,main,footer{width:min(1170px,94%);margin:auto}header,footer,.bar,.brand,.row{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}header{height:86px}.brand{font-size:23px;font-weight:700;letter-spacing:-1px}.brand svg{background:#106554;border-radius:11px;padding:7px;color:white}small,footer,p{color:#596e69}main{display:grid;grid-template-columns:316px 1fr;min-height:610px;background:white;border:1px solid #dce4df;border-radius:20px;overflow:hidden;box-shadow:0 10px 35px #21372c07}aside{padding:30px 24px;border-right:1px solid #dce4df}h1{font-size:26px;letter-spacing:-1px;margin:0}p{margin:6px 0 24px;font-size:14px}button,select{font:600 14px inherit;font-family:inherit;font-size:14px;font-weight:600;color:inherit;background:white;border:1px solid #d1dbd7;border-radius:9px;padding:11px 15px;cursor:pointer}button:hover{background:#edf5f0}button:disabled{opacity:.45;cursor:default}aside button,select{width:100%;margin:5px 0}.primary{background:#106554;color:white;border-color:transparent}.primary:hover{background:#084b40}.danger{background:#ae392e;color:white}.danger:hover{background:#90251f}label,b{font-size:14px}select{margin-bottom:11px}hr{border:none;border-top:1px solid #e2e8e4;margin:24px 0}ol{padding:0;list-style:none;counter-reset:n}li{counter-increment:n;position:relative;padding-left:35px;margin-bottom:18px;font-size:14px;color:#51635e}li:before{content:counter(n);position:absolute;left:0;background:#eaf3ee;color:#106554;text-align:center;width:24px;line-height:24px;border-radius:50%;font-weight:600}section{min-width:0;display:flex;flex-direction:column}.bar{padding:16px 22px;min-height:68px}.pill{font-size:13px;background:#e7f4ed;color:#106554;font-weight:600;border-radius:20px;padding:5px 12px}#stage{position:relative;flex:1;background:radial-gradient(#cfdad5 .85px,transparent 1px) 0 0/16px 16px,#f1f5f2;border-block:1px solid #dde5e1;min-height:390px}#view{position:absolute;inset:0;overflow:auto;padding:20px;text-align:center}#placeholder{position:absolute;inset:0;display:grid;place-content:center;text-align:center;justify-items:center}h2{font-size:19px;letter-spacing:-.4px;margin:18px 0 0}#paper{position:relative;display:inline-block;vertical-align:top;box-shadow:0 6px 20px #16372c21;touch-action:none}canvas{display:block;width:100%}#box{position:absolute;border:2px solid #00edb1;box-shadow:0 0 0 200vw #0a211b80;pointer-events:none}#paper{overflow:hidden}footer{font-size:13px;padding:18px 0}#info{font-size:14px;max-width:560px}#tools button{padding:7px 10px;font-size:13px}#warning{background:#fff1d7;padding:10px 16px;color:#804411;font-size:14px}[hidden]{display:none!important}@media(max-width:760px){main{grid-template-columns:1fr}aside{padding:18px}ol,hr,aside>b{display:none}header{height:68px}}
</style>
<header><div class=brand><svg width=38 height=38 viewBox="0 0 24 24" stroke=currentColor stroke-width=2 fill=none stroke-linecap=round><path d="M8 3H3v5m13-5h5v5M3 16v5h5m8 0h5v-5M12 6v12m-4-4 4 4 4-4"/></svg>Scrollshot</div><small>Local processing &nbsp; &#8226; &nbsp; No uploads</small></header>
<main><aside><h1>Window capture</h1><p>Save your image before refreshing or closing this local preview.</p><div id=done hidden><button class=primary id=save>Save PNG</button><button id=copy>Copy image</button></div><hr><b>Check the joins</b><p>Review the first and last lines. Repeated rows, animations and fixed panels may affect the result.</p><p>Run the Windows helper again for a new capture.</p><div hidden><h1>Scrolling capture</h1><p>Turn a long page into one PNG.</p>
<div id=setup><label for=delay>Start delay</label><select id=delay><option value=5>5 seconds</option><option value=10>10 seconds</option><option value=2>2 seconds</option></select>
<button class=primary id=start>Choose screen or window</button><button id=demo>Try a sample capture</button></div>
<div id=live hidden><button class=danger id=stop>Finish capture</button><button id=pause>Pause</button></div>
<div><button id=reset>New capture</button></div>
<hr><b>How to capture</b><ol><li>Open your page at the top. Choose a tab, window or entire screen.</li><li>Switch to the target before the timer ends. Wait one more second, then scroll down slowly.</li><li>Pause at the bottom for a second. Click <strong>Stop sharing</strong> in the browser, then return here.</li></ol><small>For a form like Darwinbox, share just its tab. Keep the window size and zoom unchanged.</small></div></aside>
<section><div class=bar><span class=pill id=status role=status>Ready</span><div class=row id=tools hidden><button id=crop>Crop</button><button id=undo hidden>Restore</button><button id=zoom>Fit page</button></div></div><div id=warning hidden></div>
<div id=stage><div id=placeholder>
<svg width=220 height=218 viewBox="0 0 220 218" fill=none>
<rect x=40 y=7 width=140 height=204 rx=10 fill="white" stroke="#bbcec6"/>
<path d="M56 27h55m-55 12h105M56 138h105m-105 12h74m-74 37h96" stroke="#dbe5df" stroke-width=6 stroke-linecap=round/>
<rect x=54 y=56 width=112 height=64 rx=5 fill="#d8ede4"/><circle cx=137 cy=74 r=9 fill="#edaf5b"/><path d="M54 111l38-35 28 25 18-12 28 23v8H54Z" fill="#73b19d"/>
<rect x=18 y=49 width=184 height=112 rx=9 stroke="#106554" stroke-width=2 stroke-dasharray="6 5" fill="#107653" fill-opacity=".05"/>
<circle cx=180 cy=160 r=22 fill="#106554"/><path d="M180 149v21m-8-8 8 8 8-8" stroke="white" stroke-width=2.5 stroke-linecap=round stroke-linejoin=round/></svg>
<h2>Your screenshot will appear here</h2><p>Overlapping sections are joined automatically.</p></div>
<div id=view hidden><div id=paper><canvas id=out></canvas><div id=box hidden></div></div></div></div>
<div class=bar><span id=info>Waiting for a source</span><small id=size>PNG</small></div></section></main>
<footer><span>Scrollshot &nbsp; / &nbsp; Windows - Chrome & Edge</span><span>Hide notifications before sharing an entire screen.</span></footer>
<script>
'use strict';
const $=id=>document.getElementById(id),show=(id,v)=>$(id).hidden=!v,msg=s=>$('info').textContent=s,warn=s=>{show('warning',!!s);$('warning').textContent=s};
const canvas=(w,h)=>Object.assign(document.createElement('canvas'),{width:w,height:h}),ctx=c=>c.getContext('2d',{willReadFrequently:true});
let W,H,last,prev,parts=[],lengthY,stream,reader,timer,active=false,paused=false,fit=false,miss=0,original,cut,session=0,drag,selection,sample=false;
const out=$('out'),paper=$('paper'),view=$('view');
function layout(){if(view.hidden)return;paper.style.width=Math.min(view.clientWidth-42,fit?(view.clientHeight-44)*out.width/out.height:out.width)+'px';$('zoom').textContent=fit?'Fit width':'Fit page';$('size').textContent=out.width+' x '+out.height+' px'}
window.onresize=layout;
function display(){show('placeholder',false);show('view',true);layout()}
function signature(c){
 const t=canvas(144,H),g=ctx(t);g.drawImage(c,0,0,144,H);
 const rgba=g.getImageData(0,0,144,H).data,a=new Uint8Array(144*H);
 for(let i=0;i<a.length;i++)a[i]=(rgba[i*4]*2+rgba[i*4+1]*5+rgba[i*4+2])>>3;
 return a
}
// Compare only pixels that changed at their screen position, excluding fixed chrome.
function shift(a,b){
 let pts=[],rows=0;
 for(let y=Math.floor(H*.22);y<H*.79;y+=Math.max(1,Math.floor(H/125))){
 let n=0;for(let x=5+(y%3);x<139;x+=3){let i=y*144+x;if(Math.abs(a[i]-b[i])>16){pts.push(i);n++}}if(n)rows++}
 if(rows<4||pts.length<14)return 0;
 let best=0,score=0,second=0;
 const scores=[];
 for(let d=1;d<=Math.floor(H*.55);d++){
 let hits=0,count=0,step=Math.ceil(pts.length/650);
 for(let j=0;j<pts.length;j+=step){let i=pts[j],k=i+d*144;if(k>=a.length*.82)break;
 count++;if(Math.abs(b[i]-a[k])<10)hits++}
 let s=count>=Math.max(10,pts.length/step*.27)?hits/count:0;
 scores[d]=s;if(s>score){score=s;best=d}}
 if(score<.76)return -1;
 // Recheck near ties against the whole overlap, including unchanged text.
 let winner=0,min=Infinity,runner=Infinity;
 for(let d=1;d<scores.length;d++){
 if(scores[d]<score-.08)continue;
 let err=0,total=0;
 for(let y=Math.floor(H*.20);y<H*.81-d;y+=2){
 for(let x=4;x<140;x++){
 let i=y*144+x,k=i+d*144;
 if(a[i]===b[i]&&a[k]===b[k]&&a[i]===a[k])continue;
 err+=Math.min(60,Math.abs(b[i]-a[k]));total++
 }}
 let cost=err/Math.max(1,total)+2*(1-scores[d]);
 if(cost<min){runner=min;min=cost;winner=d}else runner=Math.min(runner,cost)
 }
 return min<9&&runner-min>.003?winner:-1
}
function frame(c){
 if(!last){W=c.width;H=c.height;cut=Math.floor(H*.56);lengthY=0;last=c;prev=signature(c);out.width=W;out.height=H;ctx(out).drawImage(c,0,0);display();msg('First frame captured. Scroll slowly down.');return}
 if(c.width!==W||c.height!==H){warn('Source resized. Capture ended at the previous frame.');finish();return}
 const a=signature(c),d=shift(prev,a);
 if(d<=0){if(d<0&&++miss>5)warn('Overlap unclear. Scroll back toward the last matched position, then move down slowly. Check the result for gaps.');return}
 if(lengthY+H+d>Math.min(32000,Math.floor(55000000/W))){warn('Image size limit reached. Save this section and start another capture.');finish();return}
 if(miss>5)warn('Matching resumed. Review the joins before saving.');miss=0;
 // Hold back the bottom section so a fixed footer appears only once.
 let seam=Math.max(cut,Math.floor((H+d)/2)),from=parts.length?parts.at(-1).next:0;
 let piece=canvas(W,seam-from);ctx(piece).drawImage(last,0,-from);parts.push({piece,next:seam-d});
 lengthY+=d;prev=a;last=c;ctx(out).drawImage(c,0,0);$('size').textContent=W+' x '+(H+lengthY)+' px';msg(parts.length+' joins - Showing latest frame')
}
function begin(isSample){
 session++;sample=isSample;active=true;paused=false;miss=0;parts=[];last=prev=original=null;fit=false;warn('');show('setup',false);show('live',true);$('pause').textContent='Pause';$('status').textContent='Capturing';msg('Waiting for the first frame...')
}
function finish(){
 if(!active)return;active=false;session++;clearInterval(timer);reader?.cancel().catch(()=>{});reader=null;stream?.getTracks().forEach(t=>t.stop());stream=null;show('live',false);
 if(!last){idle();msg('No frames captured. Try again and wait for the countdown.');return}
 if(!parts.length&&!$('warning').textContent)warn('Only one frame matched. Try scrolling more slowly or sharing just the tab.');
 out.width=W;out.height=H+lengthY;let g=ctx(out),y=0;
 for(let {piece} of parts){g.drawImage(piece,0,y);y+=piece.height}
 g.drawImage(last,0,(parts.at(-1)?.next||0),W,H-(parts.at(-1)?.next||0),0,y,W,H-(parts.at(-1)?.next||0));
 $('status').textContent=sample?'Sample complete':'Capture complete';msg(parts.length+' joins - Review before saving');parts=[];last=prev=null;show('done',true);show('tools',true);display();view.scrollTop=0
}
function idle(){show('setup',true);show('done',false);show('tools',false);show('view',false);show('placeholder',true);show('undo',false);original=null;out.width=out.height=1;$('status').textContent='Ready';$('size').textContent='PNG';msg('Waiting for a source')}
$('start').onclick=async()=>{
 if(!navigator.mediaDevices?.getDisplayMedia||!window.MediaStreamTrackProcessor)return warn('Open the downloaded HTML directly in desktop Chrome or Edge. Screen capture may be disabled by policy.');
 $('start').disabled=$('demo').disabled=true;
 try{
 stream=await navigator.mediaDevices.getDisplayMedia({video:{frameRate:{ideal:15,max:20}},audio:false,selfBrowserSurface:'exclude'});
 begin(false);let id=session,track=stream.getVideoTracks()[0];track.onended=()=>{if(session===id)finish()};
 let until=Date.now()+1000*Number($('delay').value),next=0;
 function countdown(){let n=Math.ceil((until-Date.now())/1000);$('status').textContent=n>0?'Starting in '+n+'s':'Capturing';if(n>0)msg('Switch to your target window now.');else clearInterval(timer)}
 timer=setInterval(countdown,150);countdown();
 const r=reader=new MediaStreamTrackProcessor({track}).readable.getReader();
 while(active&&session===id){let {value:f,done}=await r.read();if(done)break;
 try{if(session!==id||paused||Date.now()<until||Date.now()<next)continue;next=Date.now()+55;
 let c=canvas(f.displayWidth,f.displayHeight);ctx(c).drawImage(f,0,0);frame(c)}finally{f.close()}}
 if(session===id)finish()
 }catch(e){if(active)finish();else stream?.getTracks().forEach(t=>t.stop());warn(e.name==='NotAllowedError'?'Screen sharing was cancelled or blocked. Choose a source to retry.':'Capture interrupted. '+e.message)}
 finally{$('start').disabled=$('demo').disabled=false}
};
$('stop').onclick=finish;$('pause').onclick=()=>{paused=!paused;$('pause').textContent=paused?'Resume':'Pause';$('status').textContent=paused?'Paused':'Capturing'};
$('demo').onclick=()=>{
 begin(true);let src=canvas(920,2000),g=ctx(src);g.fillStyle='#fffdf7';g.fillRect(0,0,920,2000);
 let cities=['Mumbai','Lisbon','Kyoto','London','Lima','Jaipur','Seoul','Hanoi','Oslo','Prague'];
 cities.forEach((city,i)=>{let y=i*200;g.fillStyle=['#c9e2d9','#ffd3ae','#d3dbf8'][i%3];g.fillRect(36,y+16,848,168);g.fillStyle='#183931';g.font='bold 18px Arial';g.fillText('FIELD NOTES    /    '+String(i+1).padStart(2,'0'),70,y+65);g.font='56px Georgia';g.fillText(city,70,y+136);for(let j=0;j<=i;j++)g.fillRect(800-j*17,y+50,9,84)});
 let y=0;timer=setInterval(()=>{if(paused)return;let c=canvas(920,600);ctx(c).drawImage(src,0,-y);frame(c);if(y===1400)finish();y+=100},190)
};
function cropMode(on){drag=selection=null;show('box',false);$('crop').textContent=on?'Cancel crop':'Crop';paper.style.cursor=on?'crosshair':'';$('save').disabled=$('copy').disabled=on;msg(on?'Drag over the area to keep.':'Review before saving.')}
$('crop').onclick=()=>{if(!selection){cropMode(!paper.style.cursor);return}
 let {x,y,w,h}=selection;let tmp=canvas(w,h);ctx(tmp).drawImage(out,-x,-y);if(!original){original=canvas(out.width,out.height);ctx(original).drawImage(out,0,0)}out.width=w;out.height=h;ctx(out).drawImage(tmp,0,0);cropMode(false);show('undo',true);layout()};
$('undo').onclick=()=>{out.width=original.width;out.height=original.height;ctx(out).drawImage(original,0,0);original=null;show('undo',false);cropMode(false);layout()};
function point(e){let r=paper.getBoundingClientRect();return [Math.max(0,Math.min(1,(e.clientX-r.left)/r.width)),Math.max(0,Math.min(1,(e.clientY-r.top)/r.height))]}
paper.onpointerdown=e=>{if(!paper.style.cursor)return;paper.setPointerCapture(e.pointerId);drag=point(e)};
paper.onpointermove=e=>{if(!drag)return;let [a,b]=point(e),x=Math.min(a,drag[0]),y=Math.min(b,drag[1]),w=Math.abs(a-drag[0]),h=Math.abs(b-drag[1]);if(w*out.width<2||h*out.height<2)return;
 selection={x:Math.floor(x*out.width),y:Math.floor(y*out.height),w:Math.floor(w*out.width),h:Math.floor(h*out.height)};show('box',true);Object.assign($('box').style,{left:x*100+'%',top:y*100+'%',width:w*100+'%',height:h*100+'%'});$('crop').textContent='Apply crop'};
paper.onpointerup=paper.onpointercancel=()=>drag=null;
$('zoom').onclick=()=>{fit=!fit;layout()};
$('reset').onclick=()=>{if(confirm('Clear this screenshot and start again?')){cropMode(false);warn('');idle()}};
const png=()=>new Promise((resolve,reject)=>out.toBlob(b=>b?resolve(b):reject(Error('Image too large')),'image/png'));
$('save').onclick=async()=>{try{let a=document.createElement('a');a.href=URL.createObjectURL(await png());a.download='Scrollshot-'+Date.now()+'.png';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),60000)}catch(e){warn(e.message)}};
$('copy').onclick=async()=>{try{await navigator.clipboard.write([new ClipboardItem({'image/png':png()})]);msg('Copied to clipboard')}catch{msg('Clipboard unavailable. Use Save PNG instead.')}};

async function renderLocal(images){
 begin(false);show('live',false);$('status').textContent='Joining frames';
 let skipped=0;
 for(let i=0;i<images.length&&active;i++){
  const img=new Image();img.src='data:image/png;base64,'+images[i];await img.decode();images[i]=null;
  const c=canvas(img.width,img.height);ctx(c).drawImage(img,0,0);
  const old=lengthY;frame(c);if(i&&old===lengthY)skipped++;
  if(active)msg('Processing '+(i+1)+' of '+images.length);
 }
 if(active)finish();
 const note=['/*REASON*/',$('warning').textContent,skipped?skipped+' frames could not be matched. Check for missing content.':''].filter(Boolean).join(' ');
 if(note){warn(note);$('status').textContent='Review capture'}
}
renderLocal([/*FRAMES*/]).catch(e=>{if(active)finish();warn('Preview incomplete. '+e.message)});
</script></html>

'@
try {
    [ScrollshotWindows]::Run($html)
} catch {
    [void][System.Windows.Forms.MessageBox]::Show($_.Exception.GetBaseException().Message, 'Scrollshot')
}
