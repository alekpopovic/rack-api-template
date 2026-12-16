<script setup lang="ts">
import {ref,computed,watch} from 'vue'
import {useProfile} from './profile'
const p=useProfile(),file=ref('bin/profile.json'),text=ref(''),open=ref(false)
const paths=computed(()=>['bin/profile.json','config/routes.rb','api/controllers/v1/records_controller.rb','bin/design','Gemfile',...p.active.map(id=>'modules/'+id+'/module.json'),...p.schema.map(t=>'services/'+t.name+'/create.rb')])
const size=ref('')
let version=0
async function refresh(){
 if(!open.value)return
 const current=++version
 try{
  const zip=await p.prepare()
  const entries=Object.values(zip.files).filter(f=>!f.dir)
  const manifests=await Promise.all(entries.filter(f=>/^(Gemfile|modules\/[^/]+\/Gemfile)$/.test(f.name)).map(f=>f.async('string')))
  const gems=manifests.join('\n').match(/^\s*gem /gm)?.length||0
  const bytes=(await zip.generateAsync({type:'uint8array',compression:'DEFLATE'})).length
  const services=['API','Redis',...(p.active.includes('database')?['PostgreSQL']:[]),...(p.active.includes('jobs')?['Sidekiq']:[])]
  if(current===version)size.value=entries.length+' files · ~'+Math.ceil(bytes/1024)+' KiB ZIP · '+gems+' direct gem declarations including optional groups · '+services.join(' + ')
  const table=p.schema.find(t=>file.value==='services/'+t.name+'/create.rb')
  const klass=table?.name.split('_').map(s=>s[0].toUpperCase()+s.slice(1)).join('')
  const content=klass?'# frozen_string_literal: true\n\nmodule '+klass+'\n  class Create < Records::Create\n    CONTRACT = CreateContract\n  end\nend\n':await zip.file(file.value)?.async('string')
  if(current===version)text.value=content||'Select a file'
 }catch{if(current===version)text.value='Check project settings'}
}
watch([file,open,()=>p.$state],refresh,{deep:true})
</script>
<template>
<details @toggle="open=($event.target as HTMLDetailsElement).open">
<summary>Preview files and estimate project size</summary>
<p aria-live="polite">{{size}}</p><label>Project file<select v-model="file"><option v-for="path in paths" :key="path">{{path}}</option></select></label>
<pre class="max-h-80 overflow-auto">{{text}}</pre>
</details>
</template>
