<script setup lang="ts">
import {readDDL} from './ddl'
import {readApi} from './import'
import {computed,ref,watch} from 'vue'
import {VueFlow} from '@vue-flow/core'
import {useProfile} from './profile'
import {tables,types} from './schema'
const unique=ref(false),required=ref(true),fallback=ref('')
const relation=ref('many-to-one'),link=ref('links')
const choices=ref('')
const p=useProfile(),name=ref(''),field=ref(''),kind=ref('string'),index=ref(false),error=ref('')
const undo=ref<string[]>([]),redo=ref<string[]>([])
let restoring=false
watch(()=>JSON.stringify(p.schema),(_,previous)=>{
 if(restoring)return
 undo.value=[...undo.value.slice(-49),previous]
 redo.value=[]
},{flush:'post'})
async function travel(from:string[],to:string[]){
 if(!from.length)return
 restoring=true
 to.push(JSON.stringify(p.schema))
 p.schema=tables(JSON.parse(from.pop()!))
 await Promise.resolve()
 restoring=false
}
const nodes=computed(()=>p.schema.map((t,i)=>({id:t.name,label:t.name+' · '+t.fields.map(f=>f.name+(f.index?' ★':'')).join(', '),position:{x:i%3*200,y:Math.floor(i/3)*140}})))
const edges=computed(()=>p.schema.flatMap(t=>t.fields.filter(f=>!types.includes(f.type)).map(f=>({id:t.name+'.'+f.name,source:t.name,target:f.type,label:f.name}))))
function change(action:()=>void){
 const previous=tables(p.schema)
 try{action();p.schema=tables(p.schema);error.value=''}catch{p.schema=previous;error.value='Use unique snake_case names and remove dependent fields first.'}
}
async function loadApi(event:Event,sql=false){
 const file=(event.target as HTMLInputElement).files?.[0]
 if(!file)return
 try{
  if(file.size>1048576)throw Error()
  const {schema,notes}=(sql?readDDL:readApi)(await file.text())
  if(!p.schema.length||confirm('Replace the current design?')){
   p.schema=schema
   error.value=notes.length?'Review import notes: '+notes.join(', '):''
  }
 }catch{error.value=sql?'Use simple CREATE TABLE statements with inline references, NOT NULL or UNIQUE. Review unsupported syntax.':'Use OpenAPI 3 object schemas with unique names and acyclic local references (up to 1 MiB).'}
}
function connect({source,target}:{source:string,target:string}){
 if(source===target)return
 const reference=(type:string)=>({name:type+'_id',type,index:true,unique:relation.value==='one-to-one'})
 if(relation.value==='many-to-many'){
  change(()=>p.schema.push({name:link.value,join:true,fields:[reference(source),reference(target)]}))
 }else change(()=>p.schema.find(t=>t.name===source)!.fields.push(reference(target)))
}
</script>
<template>
<section class="my-5">
<h2>Database designer</h2>
<button :disabled="!undo.length" @click="travel(undo,redo)">Undo</button>
<button :disabled="!redo.length" @click="travel(redo,undo)">Redo</button>
<label>Import SQL DDL<input type="file" accept=".sql" @change="loadApi($event,true)"></label>
<label>Import OpenAPI 3 schemas<input type="file" accept=".json,.yaml,.yml" @change="loadApi($event)"></label>
<p>Imports objects, arrays, bounds and local references. References use required external IDs. Review names and constraints before generating. Custom operations are not imported.</p>
<p>Use plural table names. Drag tables to arrange them. Connect a child to an earlier parent to add a foreign key.</p>
<label>Connection<select v-model="relation"><option>many-to-one</option><option>one-to-one</option><option>many-to-many</option></select></label>
<label v-if="relation==='many-to-many'">Join table<input v-model="link"></label>
<label>New table<input v-model="name" placeholder="products"></label>
<button @click="change(()=>p.schema.push({name,fields:[]}));name=''">Add table</button>
<div v-if="p.schema.length" class="h-64 bg-slate-50"><VueFlow id="schema" :nodes="nodes" :edges="edges" :zoom-on-scroll="false" @connect="connect"/></div>
<p role="alert">{{error}}</p>
<article v-for="(t,i) in p.schema" :key="t.name" class="border-t py-3">
<strong>{{t.name}}</strong> <button @click="change(()=>p.schema.splice(i,1))">Remove table</button>
<p v-for="(f,j) in t.fields" :key="f.name">{{f.name}} · {{f.type}} {{f.index?'★':''}} {{f.unique?'unique':''}} {{f.required===false?'optional':'required'}} {{JSON.stringify(f.default)}} <button @click="t.fields.splice(j,1)">Remove field</button></p>
<div class="flex flex-wrap items-center gap-3">
<label v-if="kind==='enum'">Enum values<input v-model="choices" placeholder="draft,active"></label>
<label>Column<input v-model="field"></label>
<label>Type<select v-model="kind"><option v-for="type in types" :key="type">{{type}}</option><option v-for="parent in p.schema.slice(0,i)" :key="parent.name" :value="parent.name">→ {{parent.name}}</option></select></label>
<label><input type="checkbox" v-model="index"> Index</label>
<label><input type="checkbox" v-model="unique"> Unique per tenant</label>
<label><input type="checkbox" v-model="required"> Required</label>
<label>Default JSON<input v-model="fallback" placeholder='e.g. "active"'></label>
<button @click="change(()=>t.fields.push({name:field,type:kind,index,unique,required,...(fallback?{default:JSON.parse(fallback)}:{}),values:choices.split(',').map(x=>x.trim())}));field=''">Add column</button>
</div></article>
</section>
</template>
