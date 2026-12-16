<script setup lang="ts">
import Architecture from "./Architecture.vue"
import {ref} from 'vue'
import {useProfile,flags,presets,deployments} from './profile'
const profile=useProfile()
const busy=ref(false),error=ref('')
async function save(){
  busy.value=true
  error.value=''
  try{await profile.download()}catch{error.value='Download failed. Check your connection and try again.'}finally{busy.value=false}
}
</script>
<template>
<main class="mx-auto max-w-6xl px-5 py-10">
  <a href="../" class="font-mono text-sm">← RACK / API</a>
  <h1 class="mt-8 text-5xl font-semibold tracking-tight">Build your API</h1>
  <p class="my-5">Choose a starting point. Your project is packaged in this browser.</p>
  <form @submit.prevent="save" class="grid gap-6 lg:grid-cols-2">
    <section>
      <label>Project name<input v-model="profile.name" required pattern="[a-z][a-z0-9\-]{0,47}"></label>
      <label>Preset<select v-model="profile.preset"><option v-for="(_,id) in presets" :key="id">{{id}}</option></select></label>
      <label>Deployment<select v-model="profile.deployment"><option v-for="id in deployments" :key="id">{{id}}</option></select></label>
      <h2>Features</h2>
      <div class="grid grid-cols-2 gap-2">
        <label v-for="flag in flags" :key="flag" class="rounded-lg border border-slate-200 p-2">
          <input type="checkbox" :checked="profile.features.includes(flag)" :disabled="presets[profile.preset].includes(flag)"
          @change="profile.extra=profile.extra.includes(flag)?profile.extra.filter(x=>x!==flag):[...profile.extra,flag]"> {{flag}}
        </label>
      </div>
    </section>
    <section>
      <h2 aria-live="polite">{{profile.active.length}} modules</h2>
      <p>{{profile.active.join(' · ') || 'Core only'}}</p>
      <Architecture />
      <pre class="my-5 whitespace-pre-wrap break-words">rack-api-template new {{profile.name}} --preset {{profile.preset}} {{profile.extra.map(f=>'--'+f).join(' ')}}</pre>
      <button :disabled="busy">{{busy?'Building…':'Download ZIP'}}</button>
      <p role="alert">{{error}}</p>
      <p class="mt-5">Unzip the archive and run <code>bin/initialize-profile</code> in its root. Private keys are generated locally.</p>
    </section>
  </form>
</main>
</template>
