<script setup lang="ts">
import {computed,onMounted,ref,watchEffect} from 'vue'
const props=defineProps<{page:string,operator:string}>()
const key='workspace:'+props.operator
const pages=[...document.querySelectorAll<HTMLAnchorElement>('nav a')].map(a=>a.pathname.split('/').pop()!)
const valid=(value:string)=>pages.includes(value)
const pinned=ref((localStorage.getItem(key)||'').split(',').filter(valid))
const recent=(localStorage.getItem(key+':recent')||'').split(',').filter(v=>valid(v)&&v!==props.page).slice(0,3)
const compact=ref(localStorage.getItem(key+':compact')==='true')
const saved=computed(()=>pinned.value.includes(props.page))
function toggle(){pinned.value=saved.value?pinned.value.filter(v=>v!==props.page):[props.page,...pinned.value].slice(0,6)}
onMounted(()=>localStorage.setItem(key+':recent',[props.page,...recent].join(',')))
watchEffect(()=>{
 document.body.classList.toggle('compact',compact.value)
 localStorage.setItem(key+':compact',String(compact.value))
 localStorage.setItem(key,pinned.value.join(','))
})
</script>
<template>
<aside class="flex flex-wrap items-center" aria-label="Workspace">
 <button type="button" :aria-pressed="saved" @click="toggle">{{saved?'Unpin':'Pin page'}}</button>
 <button type="button" :aria-pressed="compact" @click="compact=!compact">Compact</button>
 <a v-for="id in pinned" :key="id" :href="'/admin/'+id">★ {{id}}</a>
 <small v-if="recent.length">Recent</small>
 <a v-for="id in recent.filter(v=>!pinned.includes(v))" :key="id" :href="'/admin/'+id">{{id}}</a>
</aside>
</template>
