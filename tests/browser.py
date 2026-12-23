"""Run with Python, playwright, Pillow and Chromium. No external network needed."""
from playwright.sync_api import sync_playwright
from pathlib import Path
import os,io,zipfile,tempfile
from PIL import Image
from tempfile import TemporaryDirectory
root=Path(__file__).resolve().parents[1]
def test(t):
 t.set_default_timeout(15000)
 errors=[]
 t.on('pageerror',lambda e:errors.append(str(e)))
 t.goto((root/'index.html').as_uri())
 t.click('#demo');t.wait_for_selector('#save:visible')
 assert t.inner_text('#size')=='920 × 2000 px'
 print('demo',t.inner_text('#info'))
 t.click('#next');assert '1 of 14' in t.inner_text('#counter')
 t.click('#zoom');t.click('#trim summary');t.fill('#Top','90');t.fill('#Right','21');t.click('#apply')
 assert t.inner_text('#size')=='899 × 1910 px'
 t.click('#undo');t.click('#scrollbar');assert t.inner_text('#size')=='904 × 2000 px'
 t.click('#undo')
 with t.expect_download() as dl:t.click('#save')
 im=Image.open(dl.value.path()).convert('RGB')
 t.click('#reset')
 t.evaluate('limit=720');t.click('#demo');t.wait_for_selector('#zip:visible')
 with t.expect_download() as dl:t.click('#zip')
 with zipfile.ZipFile(dl.value.path()) as z:
  assert z.testzip() is None and len(z.namelist())==3
  assert b''.join(Image.open(io.BytesIO(z.read(n))).convert('RGB').tobytes() for n in z.namelist())==im.tobytes()
 print('trim, restore, join navigation, ZIP and PNG pixel comparison passed')
 t.evaluate("""()=>{idle();limit=32000;window.scenario=(top,bot,delta,pale=false,overlay=false,animation=false)=>{
 let h=800,w=640,src=canvas(w,h+delta*5),g=ctx(src);g.fillStyle='#fff';g.fillRect(0,0,w,src.height)
 let seed=13;function rand(){seed=(seed*16807)%2147483647;return seed/2147483647}
 for(let y=0;y<src.height;y+=22){
 g.fillStyle=pale?'#f3f3f3':'#233135';g.font='16px Arial';g.fillText('Appraisal '+y+'    '+rand()+'     '+rand(),15,y+17);g.fillRect(460,y+4,rand()*150,13)
 }
 begin(true)
 for(let i=0;i<=5;i++){
  let c=canvas(w,h),q=ctx(c);q.drawImage(src,0,-i*delta);q.fillRect(0,0,w,top);q.fillRect(0,h-bot,w,bot)
  if(overlay){q.fillStyle='red';q.fillRect(520,385,75,30)}
  if(animation){q.fillStyle='rgb('+i*40+',80,130)';q.fillRect(190,365,205,65)}
  frame(c)
 }
 finish();g.fillStyle='black';g.fillRect(0,0,w,top);g.fillRect(0,src.height-bot,w,bot);
 if(overlay){g.fillStyle='red';g.fillRect(520,385,75,30)}return [out.height,src.toDataURL()===out.toDataURL(),$('warning').textContent]
 }}""")
 for args in [[0,0,100],[220,200,100],[240,0,330],[0,200,250],[0,0,480],[0,0,688],[0,0,100,True],[0,0,100,False,True],[0,0,100,False,False,True]]:
  r=t.evaluate('args=>scenario(...args)',args);print(args,r,flush=True)
  assert r[0]==800+5*args[2] and (r[1] or len(args)==6)
 checks=t.evaluate("""()=>{
 let c=canvas(800,1800),g=ctx(c);g.fillStyle='white';g.fillRect(0,0,800,1800);g.font='18px Arial';
 for(let y=0;y<1800;y+=30){g.fillStyle='#112133';g.fillText('Same    row  '.repeat(6),22,y+20)}
 function a(y){let t=canvas(800,800);ctx(t).drawImage(c,0,-y);return signature(t)}
 let r=[match(a(0),a(100),800,100),match(a(0),a(120),800,100)];
 for(let y=0;y<1800;y+=30){g.fillText('Line '+y,654,y+20)}
 r.push(match(a(100),a(0),800,0));
 g.fillStyle='white';g.fillRect(0,400,800,1400);r.push(match(a(0),a(600),800,100));return r}""")
 assert checks[0]['ambiguous'] and checks[0]['d']==100
 assert checks[1] is None and checks[2]['lost'] and checks[3]['lost']
 print('Repeating rows, reverse rejection and blank-gap rejection passed')
 assert not errors,errors
 t.evaluate('()=>{idle();navigator.mediaDevices.getDisplayMedia=async opts=>{let c=canvas(800,600),g=ctx(c);window.fake=c;setInterval(()=>{g.fillStyle="white";g.fillRect(0,0,800,600);g.fillStyle="black";g.font="20px Arial";for(let y=30;y<1000;y+=30)g.fillText("Row "+y+" details".repeat(y%9),50,y-(window.dy||0))},100);return c.captureStream(12)}}')
 t.select_option('#delay','2');t.click('#start');t.click('#pause');t.wait_for_timeout(2300)
 assert t.inner_text('#status')=='Paused'
 t.click('#pause');t.wait_for_function('!!last');t.evaluate('window.dy=125');t.wait_for_function('lengthY===125');t.click('#stop')
 assert t.inner_text('#size')=='800 × 725 px'
 assert not errors,errors
 print('simulated track and pause passed')
 t.evaluate("()=>{idle();window.dy=0;window.MediaStreamTrackProcessor=undefined}")
 t.click('#start');t.wait_for_function('!!last');t.evaluate('window.dy=110');t.wait_for_function('lengthY===110')
 t.click('#stop');assert t.inner_text('#size')=='800 × 710 px'
 assert not errors,errors
 print('video fallback passed')
if __name__=='__main__':
 with sync_playwright() as p:
  b=p.chromium.launch(executable_path=os.getenv('CHROME'))
  test(b.new_page());b.close()
