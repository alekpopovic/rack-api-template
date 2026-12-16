// Always fetch authenticated pages from the network.
self.addEventListener('fetch',event=>{
  if(event.request.mode==='navigate'){
    event.respondWith(fetch(event.request).catch(()=>new Response('Offline / Nema veze',{status:503})))
  }
})
