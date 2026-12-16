for(const panel of document.querySelectorAll('[data-model]')){
 const input=name=>panel.querySelector('[name='+name+']')
 panel.addEventListener('click',async event=>{
  const method=event.target.dataset.method
  if(!method)return
  const out=panel.querySelector('pre')
  try{
   const id=input('id').value
   if((method!=='GET'||id)&&!/^[-\w]{1,128}$/.test(id))throw Error()
   const headers={'Api-Key':input('credential').value,'Content-Type':'application/json'}
   if(['DELETE','PUT'].includes(method)){
    if(!confirm(method+' '+id+'?'))return
    headers['If-Match']='"'+input('version').value+'"'
   }
   const body=['POST','PUT'].includes(method)?JSON.stringify({...(method==='POST'?{external_id:id}:{}),payload:JSON.parse(input('data').value)}):undefined
   const path='/api/v1/'+panel.dataset.model+(id&&method!=='POST'?'/'+id:'')
   const response=await fetch(path,{method,headers,body,redirect:'error'})
   const result=response.status===204?{}:await response.json()
   out.textContent=response.status+' '+JSON.stringify(result,null,2)
   if(result.data?.lock_version){
    input('version').value=result.data.lock_version
    input('data').value=JSON.stringify(result.data.payload,null,2)
   }
  }catch{out.textContent='Check the ID, JSON payload and API availability.'}
 })
}
