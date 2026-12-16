const inbox=document.querySelector('#inbox')
if(inbox){
 const prefix='inbox:'+document.querySelector('#workspace').dataset.layout
 const filter=inbox.querySelector('select'),list=inbox.querySelector('ol'),count=inbox.querySelector('output')
 filter.value=localStorage.getItem(prefix+':priority')||'all'
 function update(){
  let unread=0
  for(const item of list.children){
   item.hidden=filter.value!=='all'&&filter.value!==item.dataset.priority
   const read=Number(item.dataset.id)<=Number(localStorage.getItem(prefix)||0)
   item.classList.toggle('unread',!read)
   if(!read&&!item.hidden)unread++
  }
  count.textContent=String(unread)
 }
 filter.onchange=()=>{localStorage.setItem(prefix+':priority',filter.value);update()}
 inbox.querySelector('button').onclick=()=>{
  const latest=Math.max(Number(localStorage.getItem(prefix)||0),...[...list.children].map(item=>Number(item.dataset.id)))
  localStorage.setItem(prefix,String(latest))
  update()
 }
 update()
}
