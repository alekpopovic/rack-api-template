<script setup lang="ts">
import Sandbox from "./Sandbox.vue"
import Library from "./Library.vue"
import Preview from "./Preview.vue"
import Designer from "./Designer.vue"
import Architecture from "./Architecture.vue"
import {ref} from 'vue'
import {useProfile,flags,presets,deployments} from './profile'
const profile=useProfile()
const busy=ref(false),error=ref('')
function load(raw:string){
  try{profile.restore(raw);error.value=''}catch{error.value='Invalid configuration'}
}
function share(){
  try{location.hash=encodeURIComponent(profile.serialize());error.value='Copy the URL from the address bar.'}
  catch{error.value='Invalid project name'}
}
async function upload(event:Event){
  const file=(event.target as HTMLInputElement).files?.[0]
  if(file)load(file.size<=64000?await file.text():'')
}
function exportFile(){
  try{
    const link=document.createElement('a')
    link.href='data:application/json;charset=utf-8,'+encodeURIComponent(profile.serialize())
    link.download='profile.json'
    link.click()
  }catch{error.value='Invalid project name'}
}
function readHash(){
  if(location.hash)try{load(decodeURIComponent(location.hash.slice(1)))}catch{error.value='Invalid link'}
}
readHash()
window.addEventListener('hashchange',readHash)
async function save(){
  busy.value=true
  error.value=''
  try{await profile.download()}catch{error.value='Download failed. Check your connection and try again.'}finally{busy.value=false}
}
</script>
<template>
<main class="mx-auto max-w-6xl px-5 py-10">
  <a href="../"><img src="../branding/wordmark-light.svg" width="136" height="33" alt="Rack API home"></a>
  <h1 class="mt-8 text-5xl font-semibold tracking-tight">Build your API</h1>
  <p class="my-5">Choose a starting point. Your project is packaged in this browser.</p>
  <form @submit.prevent="save" class="grid gap-6 lg:grid-cols-2">
    <section>
      <label>Project name<input v-model="profile.name" required pattern="[a-z][a-z0-9\-]{0,47}"></label>
      <label>Preset<select v-model="profile.preset"><option v-for="(_,id) in presets" :key="id">{{id}}</option></select></label>
      <label>Deployment<select v-model="profile.deployment"><option v-for="id in deployments" :key="id">{{id}}</option></select></label>
      <label>Ruby<select v-model="profile.ruby"><option>4.0.10</option><option>4.0.9</option></select></label>
      <label><input type="checkbox" v-model="profile.ci"> Include GitHub Actions</label>
      <p>Database · {{profile.active.includes('database')?'PostgreSQL':'Core only'}} · Authentication · {{profile.active.includes('auth')||profile.features.includes('jwt')?'OIDC + API key':'API key'}}</p>
      <h2>Features</h2>
      <div class="grid grid-cols-2 gap-2">
        <label v-for="flag in flags" :key="flag" class="rounded-lg border border-slate-200 p-2">
          <input type="checkbox" :checked="profile.features.includes(flag)" :disabled="presets[profile.preset].includes(flag)||(flag==='postgres'&&!!profile.schema.length)"
          @change="profile.extra=profile.extra.includes(flag)?profile.extra.filter(x=>x!==flag):[...profile.extra,flag]"> {{flag}}
        </label>
      </div>
    </section>
    <section>
      <p v-if="profile.schema.length">After initialization run <code>bundle install &amp;&amp; bundle exec bin/design</code> to generate CRUD and migrations.</p>
      <h2 aria-live="polite">{{profile.active.length}} modules</h2>
      <p>{{profile.active.join(' · ') || 'Core only'}}</p>
      <Architecture />
      <Preview />
      <pre class="my-5 whitespace-pre-wrap break-words">rack-api-template new {{profile.name}} --preset {{profile.preset}} {{profile.extra.map(f=>'--'+f).join(' ')}}</pre>
      <button :disabled="busy">{{busy?'Building…':'Download ZIP'}}</button>
      <div class="mt-3 flex flex-wrap gap-2">
        <button type="button" @click="share">Share URL</button>
        <button type="button" @click="exportFile">Export JSON</button>
      </div>
      <label class="mt-4 block">Import JSON<input type="file" accept=".json" @change="upload"></label>
      <p role="alert">{{error}}</p>
      <p class="mt-5">Unzip the archive and run <code>bin/initialize-profile</code> in its root. Private keys are generated locally.</p>
      <details><summary>Create a private GitHub repository</summary><p>Unzip and initialize the project. Sign in locally with <code>gh auth login</code>. Create a new Git repository, review files and make one commit. Preview with <code>bin/create-repository</code>, then run <code>bin/create-repository --apply</code> to publish.</p></details>
    </section>
  </form>
  <Designer />
  <Sandbox />
  <Library />
</main>
</template>
