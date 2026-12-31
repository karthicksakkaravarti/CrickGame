"""Prepare an exported single-threaded Godot build, or serve it locally."""
import sys, gzip, shutil, json, hashlib, os
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from pathlib import Path

web = Path(__file__).resolve().parent.parent / "builds/web"
os.chdir(web)
if sys.argv[1:] == ['prepare']:
    # Cache only the immutable game resources, never authenticated redirects.
    manifest = json.loads(Path('index.manifest.json').read_text())
    manifest.update(display='standalone', scope='./', short_name='Crease XI',theme_color='#07152c')
    Path('index.manifest.json').write_text(json.dumps(manifest))
    page=Path('index.html')
    html=page.read_text()
    if 'id="webkit-drawing-buffer"' not in html:
        html=html.replace('</style>', '''
#status { background: radial-gradient(ellipse at 50% 40%, #143874, #07152e 50%, #010919) }
#status-splash.fullsize--true { width: min(60vw, 480px); height: 32vh; bottom: 10% }
#status-progress { appearance: none; border: 0; background: #213e69; height: 6px;
  border-radius: 4px; overflow: hidden; width: min(320px,45%); bottom: 27%; accent-color: #ffca24 }
#status-progress::-webkit-progress-bar { background: #213e69 }
#status-progress::-webkit-progress-value { background: linear-gradient(90deg, #ff9122, #ffe554) }
#status-progress:indeterminate { background: #213e69 linear-gradient(90deg, #ff9e25, #ffe554) no-repeat;
  background-size: 40% 100%; animation: load 1.1s ease-in-out alternate infinite }
@keyframes load { from {background-position-x: 0%} to {background-position-x: 100%} }
body { overscroll-behavior: none; -webkit-touch-callout:none; -webkit-user-select:none; }
</style>''')
    # WebKit's preserved default framebuffer can alias its blit destination.
    # Godot already maintains an offscreen color buffer for each full frame.
    patch = """<script id="webkit-drawing-buffer">
if (/AppleWebKit/.test(navigator.userAgent) && !/Chrom(e|ium)/.test(navigator.userAgent)) {
    const gameCanvas = document.getElementById("canvas");
    const getGL = gameCanvas.getContext.bind(gameCanvas);
    gameCanvas.getContext = (type, opts) =>
        getGL(type, type === "webgl2" && opts?.explicitSwapControl
            ? {...opts, preserveDrawingBuffer: false} : opts);
}
</script>"""
    if 'id="webkit-drawing-buffer"' not in html:
        html=html.replace('<script src="index.js">',patch+'<script src="index.js">')
    page.write_text(html)
    shutil.copyfile('index.180x180.png','index.icon.png')
    shutil.copyfile(web.parents[1] / 'art' / 'wordmark.png','index.png')
    assets=sorted(p.name for p in web.glob('index.*') if p.is_file() and not p.name.endswith(('.gz','service.worker.js')))
    version=hashlib.sha256()
    for name in assets:
        version.update(Path(name).read_bytes())
        if Path(name).suffix in ('.wasm','.js','.pck'):
            with open(name,'rb') as src, gzip.open(name+'.gz','wb',compresslevel=6) as dest:
                shutil.copyfileobj(src,dest)
    Path('index.service.worker.js').write_text('const files='+json.dumps(assets)+';\nconst version="crease-'+version.hexdigest()[:16]+'";\n'+Path(__file__).with_name('offline.js').read_text())
    # Serve this version under a fresh scope as well, so previously installed
    # clients can open it immediately, even with an older offline root cache.
    # Existing Home Screen shortcuts will update on their next online load.
    for alias in (web / 'v2', web / 'v3', web / 'v4', web / 'v5'):
        alias.mkdir(exist_ok=True)
        for src in web.glob('index.*'):
            if not src.is_file():
                continue
            link=alias / src.name
            link.unlink(missing_ok=True)
            try:
                link.hardlink_to(src)
            except OSError:
                shutil.copyfile(src, link)
    quit()

class Preview(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control","no-cache")
        self.send_header('Vary','Accept-Encoding')
        if self.compressed:
            self.send_header('Content-Encoding','gzip')
        super().end_headers()
    def send_head(self):
        self.compressed=False
        asset = self.path.split('?')[0].split('/')[-1]
        if asset in ('index.wasm','index.js','index.pck','index.audio.worklet.js','index.audio.position.worklet.js') and 'gzip' in self.headers.get('accept-encoding','') and Path(asset+'.gz').is_file():
            self.compressed=True
            self.path='/'+asset+'.gz'
        return super().send_head()
    def guess_type(self, path):
        return super().guess_type(path.removesuffix('.gz'))
ThreadingHTTPServer(('0.0.0.0',3000), Preview).serve_forever()
