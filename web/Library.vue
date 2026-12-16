<script setup lang="ts">
import Dexie from 'dexie'
import {ref,onMounted,watch} from 'vue'
import {useProfile} from './profile'
const db=new Dexie('rack-projects')
db.version(1).stores({profiles:'name'})
db.version(2).stores({revisions:'++id,name'})
type Revision={id?:number,name:string,raw:string,time:number}
const history=db.table<Revision,number>('revisions')
const revisions=ref<Revision[]>([])
const entries=db.table<{name:string,raw:string},string>('profiles')
const p=useProfile(),names=ref<string[]>([]),message=ref('')
async function run(op:string,key=''){
 try{
  if(op==='save')await entries.put({name:p.name,raw:p.serialize()})
  if(op==='remove'&&confirm('Delete '+key+'?'))await entries.delete(key)
  if(op==='load'||op==='copy'){
   const entry=await entries.get(key)
   if(!entry)throw Error()
   p.restore(entry.raw)
   if(op==='copy'){
    let i=2
    do{p.name=key.slice(0,38)+'-'+i++}while(await entries.get(p.name))
    await entries.put({name:p.name,raw:p.serialize()})
   }
  }
  names.value=await entries.toCollection().primaryKeys()
  message.value=op==='save'?'Saved in this browser':''
 }catch{message.value='Check project name and local browser storage.'}
}
async function refresh(){
 revisions.value=await history.where('name').equals(p.name).reverse().limit(20).toArray()
}
let timer:number
watch(()=>JSON.stringify(p.$state),()=>{
 clearTimeout(timer)
 timer=window.setTimeout(async()=>{
  try{
   const raw=p.serialize(),name=p.name
   await db.transaction('rw',history,async()=>{
    const rows=history.where('name').equals(name).reverse()
    if((await rows.clone().first())?.raw===raw)return
    await history.add({name,raw,time:Date.now()})
    await history.where('name').equals(name).reverse().offset(20).delete()
   })
   await refresh()
   message.value='Draft saved locally'
  }catch{message.value='Draft unavailable. Check the name and browser storage.'}
 },600)
})
onMounted(async()=>{await run('list');try{await refresh()}catch{message.value='Local history unavailable'}})
</script>
<template>
<section><h2>Local projects</h2><button @click="run('save')">Save current profile</button>
<details><summary>Draft history for {{p.name}} (last 20)</summary>
<button v-for="row in revisions" :key="row.id" @click="p.restore(row.raw)">Restore {{new Date(row.time).toLocaleString()}}</button>
<button @click="history.where('name').equals(p.name).delete().then(refresh)">Clear drafts</button></details>
<p role="status">{{message}}</p>
<div class="my-2 flex gap-2 flex-wrap items-center" v-for="id in names" :key="id"><strong>{{id}}</strong>
<button @click="run('load',id)">Open</button><button @click="run('copy',id)">Duplicate</button><button @click="run('remove',id)">Delete</button></div>
</section>
</template>
