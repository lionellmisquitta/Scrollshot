"""Real tab capture of a synthetic document in a fresh, isolated Chromium profile."""
from playwright.sync_api import sync_playwright
from pathlib import Path
import os
with sync_playwright() as p:
 b=p.chromium.launch(executable_path=os.getenv('CHROME'),args=['--auto-select-tab-capture-source-by-title=Scrollshot Test Document','--enable-usermedia-screen-capturing'])
 ctx=b.new_context(viewport={'width':960,'height':720})
 source=ctx.new_page()
 source.set_content('<title>Scrollshot Test Document</title><style>*{margin:0}header{height:190px;background:navy;position:sticky;top:0}p{height:30px;font:16px Arial}</style><header></header>'+''.join('<p>Item %s | %s </p>'%(i,'Test crop '*(i%9+1)) for i in range(120)))
 t=ctx.new_page();t.on('pageerror',lambda e:print(e));t.goto((Path(__file__).resolve().parents[1]/'index.html').as_uri())
 t.select_option('#delay','2');t.click('#start');t.wait_for_timeout(3400)
 print(t.inner_text('#status'),t.inner_text('#warning'),t.inner_text('#info'),flush=True)
 if not t.evaluate('!!last'):raise Exception('No live frames')
 source.bring_to_front()
 for i in range(1,11):
  source.evaluate('n=>window.scrollTo(0,n)',120*i)
  t.wait_for_function('n=>lengthY===n',arg=i*120,timeout=5000,polling=150)
 t.bring_to_front();t.click('#stop')
 print(t.inner_text('#size'),t.inner_text('#warning'))
 assert t.inner_text('#size')=='960 × 1920 px'
 b.close()
