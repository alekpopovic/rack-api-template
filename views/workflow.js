const builder=document.querySelector('#workflow-editor')
if(builder){
 const nodes=new Map(),parents=builder.querySelector('fieldset'),cards=document.querySelector('#flow-cards')
 const output=document.querySelector('#flow-result')
 const version=document.querySelector('#flow-version'),history=document.querySelector('#flow-history')
 const drafts=[],outcomes=new Map()
 document.querySelector('#flow-snapshot').onclick=()=>{
  if(!nodes.size||!version.checkValidity()||!version.value)return
  drafts.push(definition())
  history.add(new Option('v'+version.value,String(drafts.length)))
  version.stepUp()
 }
 history.onchange=()=>{
  if(!history.value)return
  const saved=JSON.parse(drafts[Number(history.value)-1])
  nodes.clear()
  outcomes.clear()
  for(const [key,node] of Object.entries(saved.nodes))nodes.set(key,node)
  version.value=saved.version
  render()
  history.value=''
 }
 document.querySelector('#flow-simulate').onclick=()=>{
  const states=new Map()
  for(const [id,node] of nodes){
   const allowed=node.after.every(key=>node.on==='always'?states.get(key)!=='skipped':states.get(key)===node.on)
   states.set(id,allowed?outcomes.get(id)||'completed':'skipped')
  }
  output.textContent=Array.from(states,([id,state])=>id+' → '+state).join(' · ')
 }
 const definition=()=>JSON.stringify({version:Number(version.value),nodes:Object.fromEntries(nodes)})
 function render(){
  parents.replaceChildren()
  cards.replaceChildren()
  for(const [id,node] of nodes){
   const label=document.createElement('label'),box=document.createElement('input')
   box.type='checkbox'
   box.value=id
   label.append(box,id)
   parents.append(label)
   const card=document.createElement('section'),remove=document.createElement('button')
   remove.textContent='×'
   remove.setAttribute('aria-label','Remove '+id)
   remove.onclick=()=>{
    nodes.delete(id)
    for(const n of nodes.values())n.after=n.after.filter(parent=>parent!==id)
    render()
   }
   card.append((node.after.join(' + ')||'Start')+' → '+id+' · '+node.on+' · '+node.items.join(', '),remove)
   const select=document.createElement('select')
   select.setAttribute('aria-label','Outcome '+id)
   for(const value of ['completed','failed','cancelled'])select.add(new Option(value,value))
   select.value=outcomes.get(id)||'completed'
   select.onchange=()=>outcomes.set(id,select.value)
   card.draggable=true
   card.ondragstart=e=>e.dataTransfer.setData('text/plain',id)
   card.ondragover=e=>e.preventDefault()
   card.ondrop=e=>{
    e.preventDefault()
    const key=e.dataTransfer.getData('text/plain'),ids=[...nodes.keys()]
    if(!nodes.has(key)||ids.indexOf(key)>=ids.indexOf(id))return
    node.after=node.after.includes(key)?node.after.filter(v=>v!==key):[...node.after,key]
    render()
   }
   card.append(select)
   cards.append(card)
  }
  document.querySelector('#flow-save').disabled=!nodes.size
 }
 builder.onsubmit=e=>{
  e.preventDefault()
  const data=new FormData(builder),id=data.get('node'),items=data.get('items').split(',').map(x=>x.trim())
  if(nodes.has(id)||nodes.size>=100||items.length>5000||items.some(x=>!/^[-a-zA-Z0-9_]{1,128}$/.test(x))){
   output.textContent='Invalid node or duplicate name'
   return
  }
  nodes.set(id,{items,after:[...parents.querySelectorAll(':checked')].map(box=>box.value),on:data.get('condition')})
  builder.reset()
  output.textContent=''
  render()
 }
 document.querySelector('#flow-save').onclick=()=>{
  const link=document.createElement('a')
  link.href=URL.createObjectURL(new Blob([definition()],{type:'application/json'}))
  link.download='workflow.json'
  link.click()
  setTimeout(()=>URL.revokeObjectURL(link.href),5000)
 }
 const start=document.querySelector('#flow-start')
 if(start)start.onsubmit=async e=>{
  e.preventDefault()
  if(!version.reportValidity()||!version.value||!nodes.size||!confirm('Start workflow?'))return
  const button=start.querySelector('button')
  button.disabled=true
  try{
   const r=await fetch('/admin/edges',{method:'POST',headers:{'Content-Type':'application/json','X-CSRF-Token':start.dataset.csrf},
    body:JSON.stringify({action:'workflow',tenant:start.elements.tenant.value,definition:definition()})})
   output.textContent=JSON.stringify(await r.json())
  }catch{output.textContent='Request interrupted. Refresh to check the result.'}
  finally{button.disabled=false}
 }
 render()
}
