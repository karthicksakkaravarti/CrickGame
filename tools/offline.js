const base = self.registration.scope;
const prefix = 'crease-cache:' + new URL(base).pathname + ':';
const store = prefix + version;
self.addEventListener('install', e => e.waitUntil((async () => {
    const cache = await caches.open(store);
    await Promise.all(files.map(async file => {
        const response = await fetch(new URL(file, base), { redirect: "error" });
        if (!response.ok) throw Error("Missing game resource");
        await cache.put(file, response);
    }));
    await self.skipWaiting();
})()));
self.addEventListener('activate', e => e.waitUntil((async () => {
    for (const key of await caches.keys()) {
        if (key.startsWith(prefix) && key !== store) await caches.delete(key);
    }
    await self.clients.claim();
})()));
self.addEventListener('fetch', e => {
    const url=new URL(e.request.url);
    if (e.request.method!=='GET' || !url.href.startsWith(base)) return;
    const file=url.href.slice(base.length).split('?')[0] || 'index.html';
    if (!files.includes(file)) return;
    e.respondWith((async () => {
        const cached=await (await caches.open(store)).match(file);
        return cached || fetch(e.request);
    })());
});
