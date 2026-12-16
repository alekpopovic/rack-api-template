const element = id => document.getElementById(id)
function clearWorkspace(){
  for(const field of ['identity','key']) element(field).value=''
  element('result').textContent=''
}
window.addEventListener('pagehide',clearWorkspace)
element('clear').onclick=clearWorkspace
async function send(route,body){
  const headers={'Api-Key':element('key').value,'Content-Type':'application/json'}
  if(element('identity').value)headers.Authorization='Bearer '+element('identity').value
  element('result').textContent='Loading…'
  try{
    const response=await fetch('/api/v1/'+route,{
      headers,method:body?'POST':'GET',body:JSON.stringify(body),
      cache:'no-store',redirect:'error',credentials:'omit'
    })
    element('result').textContent=JSON.stringify(await response.json(),null,2)
  }catch{
    element('result').textContent='Request interrupted. Check account state before retrying.'
  }
}
document.querySelectorAll('[data-action]').forEach(button=>{
  button.onclick=()=>{
    const action=button.dataset.action
    if(['issue','revoke'].includes(action)&&!confirm('Revoke your existing read key?'))return
    send('portal',action==='profile'?undefined:{action})
  }
})
element('run').onclick=()=>send('graphql',{query:element('query').value})
