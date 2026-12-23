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
 [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd,int attr,out Rect rect,int size);
 static void Cue(int hz){try{Console.Beep(hz,130);}catch{System.Media.SystemSounds.Asterisk.Play();}}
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
  Rect r;if(DwmGetWindowAttribute(target,9,out r,Marshal.SizeOf(typeof(Rect)))!=0&&!GetWindowRect(target,out r))throw new OperationCanceledException("Window unavailable.");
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
  try{
   using(Graphics g=Graphics.FromImage(b))g.CopyFromScreen(area.Location,Point.Empty,area.Size);
   Check();return b;
  }catch{b.Dispose();throw;}
 }
 static byte[] Sample(Bitmap b){
  byte[] a=new byte[128*96];
  using(Bitmap small=new Bitmap(b,128,96)){
   for(int i=0;i<a.Length;i++){Color c=small.GetPixel(i%128,i/128);a[i]=(byte)((c.R+2*c.G+c.B)/4);}
  }return a;
 }
 // Ignore tiles that animate while no wheel event is being sent.
 static bool Same(byte[] a,byte[] b,byte[] idle){
  int moved=0,usable=0;
  for(int y=0;y<96;y+=6)for(int x=0;x<128;x+=8){
   int noise=0,change=0;
   for(int v=0;v<6;v++)for(int u=0;u<8;u++){
    int k=(v+y)*128+x+u;
    if(Math.Abs(a[k]-idle[k])>3)noise++;
    if(Math.Abs(idle[k]-b[k])>3)change++;
   }
   if(noise>1)continue;
   usable++;
   if(change>=3)moved++;
  }
  if(usable<20)throw new OperationCanceledException("Too much animation. Pause media and try again.");
  return moved<3;
 }
 static long bytes;
 static void Save(Bitmap b){
  using(MemoryStream m=new MemoryStream()){
   b.Save(m,ImageFormat.Png);bytes+=m.Length;
   if(bytes>96000000)throw new OperationCanceledException("Memory limit reached. This is a partial capture.");
   images.Add(Convert.ToBase64String(m.GetBuffer(),0,(int)m.Length));
  }
 }
 static void Travel(bool up){
  byte[] last;
  using(Bitmap b=Snap()){last=Sample(b);if(!up)Save(b);}
  int still=0;
  int lines=SystemInformation.MouseWheelScrollLines;
  if(lines<=0)throw new OperationCanceledException("Set wheel scrolling to several lines instead of a full screen, or use manual capture.");
  int amount=area.Height>=900&&lines<=3?240:120;
  for(int i=0;i<360;i++){
   Wait(180);byte[] idle;
   using(Bitmap b=Snap())idle=Sample(b);
   Wheel(up?480:-amount);Wait(up?360:480);
   using(Bitmap b=Snap()){
    byte[] now=Sample(b);
    if(Same(last,now,idle)){
     if(++still>=3)return;
     Wait(240);
    }else{still=0;if(!up)Save(b);}
    last=now;
   }
  }
  throw new OperationCanceledException(up?"Could not find the top. Choose current position instead.":"Step limit reached. Continue from the current position.");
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
       w.Write(halves[1].Replace("/*REASON*/",Convert.ToBase64String(Encoding.UTF8.GetBytes(reason))));return;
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
   DialogResult mode=MessageBox.Show("Start from the top?\n\nYes = scroll up first. No = start at the current position.\n\nAfter choosing, switch to your window within 7 seconds. Park the pointer on an empty margin inside its scrolling pane. Hide notifications and avoid controls where scrolling changes values. All visible window details will be captured.\n\nMove the pointer to stop. Esc may also close dialogs in your app. Save the browser preview before closing.","Scrollshot | Windows beta",MessageBoxButtons.YesNoCancel,MessageBoxIcon.Information);
   if(mode==DialogResult.Cancel)return;
   IntPtr initial=GetForegroundWindow();
   try{
    Wait(7000);pos=Cursor.Position;target=GetForegroundWindow();
    if(target==IntPtr.Zero||target==initial||target==Process.GetCurrentProcess().MainWindowHandle)
     throw new OperationCanceledException("Switch to a different window during the countdown.");
    area=Bounds();Check();
    if(area.Width<300||area.Height<250)throw new OperationCanceledException("Select a larger window.");
    Cue(880);if(mode==DialogResult.Yes){Travel(true);Wait(600);}
    Travel(false);
   }catch(Exception ex){reason=ex.Message;}
   Cue(440);
   if(images.Count==0){MessageBox.Show(reason,"Scrollshot");return;}
   Preview(html);
  }finally{images.Clear();target=IntPtr.Zero;if(old!=IntPtr.Zero)SetThreadDpiAwarenessContext(old);}
 }
}
