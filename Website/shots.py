#!/usr/bin/env python3
"""Makes the website's pictures of the extension: its own code, an invented student, a fixed clock. python3 -B Website/shots.py [looks] [whatif] [studio] [history]
Pictures of Desk and the phone come from their sample mode and are put into images/ by hand."""
import base64, io, os, sys, time
from PIL import Image
W = os.path.dirname(os.path.abspath(__file__)); X = os.path.dirname(W) + '/NexusExtension'; what = sys.argv[1:] or ['looks', 'whatif', 'studio', 'history']
made = X + '/tests/store_shots.py'; src = open(made, encoding='utf8').read(); sys.argv = ['shots', W + '/images']; __file__ = made; exec(compile(src[:src.index('try:\n')], made, 'exec'))
V = '/tests/visual.html?store=1&cal=1&grades=1&mode=redesigned&'
def open_page(url, w, h, scale=1):
    t = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s = c.attach(t); c.send('Page.enable', session=s)
    c.send('Page.addScriptToEvaluateOnNewDocument', {'source': CLOCK}, session=s)
    c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': scale, 'mobile': False}, session=s); c.send('Page.navigate', {'url': BASE + url}, session=s); time.sleep(3); return s
def grab(s, x, y, w, h): return Image.open(io.BytesIO(base64.b64decode(c.send('Page.captureScreenshot', {'format': 'png', 'clip': {'x': x, 'y': y, 'width': w, 'height': h, 'scale': 1}}, session=s)['data']))).convert('RGB')
def size(p): print(os.path.basename(p), os.path.getsize(p) // 1024, 'KB', flush=True)
ROOT_ = "const r=globalThis.__nexusRoots['nexus-ext-workspace'],at=(q,t)=>[...r.querySelectorAll(q)].filter((e)=>e.textContent.trim()===t).pop();"
try:
    if 'looks' in what:
        for look in ('nexus-light', 'after-hours', 'hanami', 'rainy-sill', 'sky-islands', 'northern-lake'):
            s = open_page(V + f'theme={look}&view=home', 1280, 760, 1.25); p = f'{W}/images/look-{look}.avif'; c.ev(s, "document.getElementById('header').style.display='none'"); time.sleep(.4); grab(s, 0, 0, 1280, 720).save(p, quality=62, speed=4); size(p)
    if 'studio' in what:
        s = open_page(V + 'theme=hanami&view=home', 1280, 760, 1.25); c.ev(s, "document.getElementById('header').style.display='none'"); c.ev(s, '{' + ROOT_ + "at('button','Customize').click()}"); time.sleep(1.2); p = W + '/images/studio.avif'; grab(s, 0, 0, 1280, 720).save(p, quality=62, speed=4); size(p)
    if 'history' in what:
        s = open_page(V + 'theme=nexus-light&view=grades&tab=history&hist=101', 1000, 900, 1.5); p = W + '/images/history.avif'; grab(s, 96, 200, 892, 470).save(p, quality=62, speed=4); size(p)
    if 'whatif' in what:
        s = open_page(V + 'theme=nexus-light&view=grades&scores=1', 1000, 1500, 1.5); c.ev(s, '{' + ROOT_ + "[...r.querySelectorAll('main button')].find((e)=>e.textContent.trim()==='Open and try what-ifs').click()}"); time.sleep(.8)
        y = c.ev(s, '{' + ROOT_ + "globalThis.y0=r.querySelector('input[aria-label$=\"for Cell structure test\"]').getBoundingClientRect().top+scrollY}y0", raw=True); box = (96, max(0, y - 440), 892, 640); frames = []; TRY = "const i=[...r.querySelectorAll('main input')].find((e)=>/for Cell structure test$/.test(e.getAttribute('aria-label'))&&e.type==='number');"
        def keep(ms): frames.append((grab(s, *box), ms))
        keep(1500)
        for typed in ('3', '35'): c.ev(s, '{' + ROOT_ + TRY + f"i.scrollIntoViewIfNeeded();i.focus({{preventScroll:true}});i.value='{typed}'}}"); keep(260)
        c.ev(s, '{' + ROOT_ + TRY + "i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}))}"); time.sleep(.3); keep(2400)
        c.ev(s, '{' + ROOT_ + TRY + "i.value='50';i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}))}"); time.sleep(.3); keep(2400)
        p = W + '/images/whatif'; f = [x for x, _ in frames]
        f[0].save(p + '.avif', save_all=True, append_images=f[1:], duration=[d for _, d in frames], loop=0, quality=62, speed=4); f[-1].save(p + '-still.avif', quality=62, speed=4); size(p + '.avif'); size(p + '-still.avif')
finally: c.close(); srv.shutdown()
