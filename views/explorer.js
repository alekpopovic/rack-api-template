const explorer=document.querySelector('#explorer')
if(explorer){
 const route=explorer.elements.route
 const history=document.querySelector('#explorer-history')
 const response=document.querySelector('#explorer-response')
 const body=explorer.elements.payload
 function preview(){
  const [method,path]=route.value.split(' ')
  body.hidden=method==='GET'
  const auth=path.startsWith('/api/')?' -H "Api-Key: $CLIENT_API_KEY"':''
  const data=body.hidden?'':" -H 'Content-Type: application/json' --data @request.json"
  document.querySelector('#explorer-code').textContent='curl -X '+method+auth+data+' '+location.origin+path
 }
 route.onchange=preview
 preview()
 explorer.onsubmit=async e=>{
  e.preventDefault()
  const [method,path]=route.value.split(' ')
  const key=explorer.elements.key
  const headers={'Accept':'application/json'}
  if(key.value&&path.startsWith('/api/'))headers['Api-Key']=key.value
  key.value=''
  try{
   const payload=method==='POST'?JSON.stringify(JSON.parse(body.value)):undefined
   if(payload)headers['Content-Type']='application/json'
   const result=await fetch(path,{method,headers,body:payload,credentials:'omit',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(10000)})
   const entry=document.createElement('li')
   entry.textContent=method+' '+path+' · '+result.status
   history.prepend(entry)
   if(history.children.length>20)history.lastChild.remove()
   response.textContent=JSON.stringify(await result.json(),null,2).slice(0,16000)
  }catch(err){response.textContent=err instanceof SyntaxError?'Invalid JSON':'Request interrupted'}
 }
}
