<script setup lang="ts">
import {ref,computed,watch} from 'vue'
import {useProfile} from './profile'
const p=useProfile(),resource=ref(''),body=ref(''),output=ref('')
const rows=new Map<string,unknown>()
const table=computed(()=>p.schema.find(t=>t.name===resource.value))
watch(table,t=>{
 body.value=JSON.stringify({external_id:'demo',payload:Object.fromEntries((t?.fields||[]).map(f=>[f.name,f.default??f.values?.[0]??({integer:1,decimal:1.5,boolean:true,json:{},array:[],date:'2026-01-01',datetime:'2026-01-01T00:00:00Z',uuid:'00000000-0000-4000-8000-000000000001'} as Record<string,unknown>)[f.type]??'sample']))},null,2)
 output.value=''
})
function send(method:string){
 try{
  const data=JSON.parse(body.value)
  if(!data.external_id||!data.payload)throw Error()
  const key=resource.value+'/'+data.external_id
  if(method==='POST'&&rows.has(key)){output.value='409 Conflict';return}
  if(method!=='POST'&&!rows.has(key)){output.value='404 Not Found';return}
  if(method==='DELETE'){rows.delete(key);output.value='204 No Content';return}
  if(method!=='GET')rows.set(key,data)
  output.value=(method==='POST'?'201':'200')+' '+JSON.stringify({data:rows.get(key)},null,2)
 }catch{output.value='422 Check external_id and payload'}
}
</script>
<template>
<details v-if="p.schema.length"><summary>API simulator · in-memory examples</summary>
<p>Uses the ID in the editor. No network requests or server validation.</p>
<label>Resource<select v-model="resource"><option v-for="t in p.schema" :key="t.name">{{t.name}}</option></select></label>
<div v-if="table"><code>/api/v1/{{resource}}</code>
<label>Request JSON<textarea class="w-full font-mono" rows="9" v-model="body"/></label>
<button v-for="method in ['POST','GET','PUT','DELETE']" :key="method" @click="send(method)">{{method}}</button>
<pre aria-live="polite">{{output}}</pre></div></details>
</template>
