<script setup lang="ts">
import Dexie from 'dexie'
import {ref,onMounted} from 'vue'
import {useProfile} from './profile'
const db=new Dexie('rack-projects')
db.version(1).stores({profiles:'name'})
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
onMounted(()=>run('list'))
</script>
<template>
<section><h2>Local projects</h2><button @click="run('save')">Save current profile</button>
<p role="status">{{message}}</p>
<div class="my-2 flex gap-2 flex-wrap items-center" v-for="id in names" :key="id"><strong>{{id}}</strong>
<button @click="run('load',id)">Open</button><button @click="run('copy',id)">Duplicate</button><button @click="run('remove',id)">Delete</button></div>
</section>
</template>
