<script setup lang="ts">
import {computed} from 'vue'
import {VueFlow} from '@vue-flow/core'
import '@vue-flow/core/dist/style.css'
import '@vue-flow/core/dist/theme-default.css'
import {useProfile, dependencies} from './profile'
const profile=useProfile()
const nodes=computed(()=>['API',...profile.active].map((id,i)=>({
  id,label:id,type:i?'default':'input',position:i?{x:(i-1)%3*190,y:110+Math.floor((i-1)/3)*105}:{x:190,y:0}
})))
const edges=computed(()=>profile.active.flatMap(target=>{
  const deps=dependencies(target)
  return (deps.length ? deps : ['API']).map(source=>({id:source+'-'+target,source,target}))
}))
</script>
<template>
<div class="mt-4 h-72 rounded-xl bg-slate-50" aria-label="Module dependencies">
<VueFlow :key="profile.active.join(',')" :nodes="nodes" :edges="edges" fit-view-on-init :nodes-connectable="false" :min-zoom="0.2" :zoom-on-scroll="false"/>
</div>
<details><summary>Dependency list</summary>
<p v-for="edge in edges" :key="edge.id">{{edge.source}} → {{edge.target}}</p></details>
</template>
