from pathlib import Path
import io,base64,os,tempfile
from playwright.sync_api import sync_playwright
from PIL import Image
root=Path(__file__).resolve().parents[1]
with sync_playwright() as p, tempfile.TemporaryDirectory() as folder:
 b=p.chromium.launch(executable_path=os.getenv('CHROME'))
 t=b.new_page();t.goto((root/'index.html').as_uri());t.click('#demo')
 t.wait_for_selector('#save:visible')
 with t.expect_download() as d:t.click('#save')
 im=Image.open(d.value.path()).convert('RGB')
 def encode(y):
  buf=io.BytesIO();im.crop((0,y,920,y+600)).save(buf,format='PNG')
  return repr(base64.b64encode(buf.getvalue()).decode())
 data=(root/'Scrollshot-Windows.ps1').read_text(encoding='utf-8-sig')
 html=data.split("$html = @'")[1].split("\n'@")[0]
 reason="Can't continue </script> & paused"
 file=Path(folder)/'preview.html'
 file.write_text(html.replace('/*FRAMES*/',','.join(map(encode,range(0,1401,100)))).replace('/*REASON*/',base64.b64encode(reason.encode()).decode()))
 t=b.new_page();t.goto(file.as_uri());t.wait_for_selector('#save:visible')
 assert t.inner_text('#warning')==reason
 with t.expect_download() as d:t.click('#save')
 assert Image.open(d.value.path()).convert('RGB').tobytes()==im.tobytes()
 print('Helper preview, escaped errors and PNG pixels passed')
 b.close()
