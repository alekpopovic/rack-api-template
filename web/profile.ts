import ciWorkflow from './verify.yml?raw'
import {tables,type Table} from "./schema"
import {defineStore} from 'pinia'
import targets from '../config/targets.json'
export const deployments=Object.keys(targets)
import JSZip from 'jszip'
import registry from '../config/generator.json'
export const presets:Record<string,string[]> = registry.presets
export const modules:Record<string,string> = registry.modules
export const flags = [...Object.keys(modules), ...registry.flags]
const specs = import.meta.glob<{requires:string[]}>('../modules/*/module.json',{eager:true,import:'default'})
export function dependencies(id:string){return specs['../modules/'+id+'/module.json'].requires}
export const useProfile = defineStore('profile',{
  state:()=>({ruby:"4.0.10",ci:false,schema:[] as Table[],name:'my-api',deployment:'compose' as keyof typeof targets,preset:'standard',extra:[] as string[]}),
  getters:{
    features:s=>Array.from(new Set([...presets[s.preset], ...s.extra,...(s.schema.length?['postgres']:[])])),
    active():string[]{
      const result=new Set<string>()
      const visit=(id:string)=>{if(!id || result.has(id))return; result.add(id); dependencies(id).forEach(visit)}
      this.features.forEach(flag=>visit(modules[flag]))
      return [...result].sort()
    }
  },
  actions:{
    serialize(){
      const {name,preset,deployment,extra}=this
      if(!/^[a-z][a-z0-9-]{0,47}$/.test(name))throw Error('Invalid name')
      return JSON.stringify({name,preset,deployment,extra,ruby:this.ruby,ci:this.ci,schema:tables(this.schema)})
    },
    restore(raw:string){
      if(raw.length>64000)throw Error()
      const data=JSON.parse(raw)
      data.ruby??='4.0.10'
      data.ci??=false
      if(!['4.0.9','4.0.10'].includes(data.ruby)||typeof data.ci!=='boolean')throw Error()
      data.schema=tables(data.schema??[])
      if(!data || Object.keys(data).sort().join()!=='ci,deployment,extra,name,preset,ruby,schema'
        || typeof data.name!=='string' || !/^[a-z][a-z0-9-]{0,47}$/.test(data.name)
        || typeof data.preset!=='string' || !Object.hasOwn(presets,data.preset)
        || !deployments.includes(data.deployment) || !Array.isArray(data.extra)
        || data.extra.some((f:unknown)=>typeof f!=='string'||!flags.includes(f)))throw Error()
      this.$patch({...data,extra:Array.from(new Set(data.extra))})
    },
    async prepare(){
      if(!/^[a-z][a-z0-9-]{0,47}$/.test(this.name))throw Error('Invalid name')
      const response=await fetch('./template.zip',{cache:'force-cache'})
      if(!response.ok)throw Error('Template unavailable')
      const zip=await JSZip.loadAsync(await response.arrayBuffer())
      zip.file('.ruby-version',this.ruby+'\n')
      if(this.ci)zip.file('.github/workflows/verify.yml',ciWorkflow)
      const args=['new',this.name,'--preset',this.preset,...this.features.map(flag=>'--'+flag)]
      const target=targets[this.deployment]
      const config=JSON.parse(JSON.stringify(target.values).replaceAll('PROJECT',this.name))
      if('workerEnabled' in config)config.workerEnabled=this.features.some(x=>['sidekiq','all'].includes(x))
      zip.file(target.file,JSON.stringify(config,null,2)+'\n')
      zip.file('bin/profile.json',JSON.stringify(args))
      if(this.schema.length)zip.file('config/design.json',JSON.stringify(tables(this.schema),null,2))
      zip.file('LOCAL_SETUP.md','# '+this.name+'\n\nRun bin/initialize-profile and bin/module doctor before starting. If config/design.json exists run bundle install and bundle exec bin/design before migrations.\n')
      if(this.features.includes('slim')&&!this.features.includes('all')){
        const omitted=Object.values(modules).filter(id=>!this.active.includes(id))
        omitted.forEach(id=>zip.remove('modules/'+id))
        zip.remove('ops/quality')
        zip.file('config/omitted.json',JSON.stringify(omitted))
      }
      return zip
    },
    async download(){
      const zip=await this.prepare()
      const output=new JSZip()
      const root=output.folder(this.name)!
      zip.forEach((path,file)=>{if(!file.dir)root.file(path,file.async('uint8array'),{unixPermissions:file.unixPermissions || 0o100644})})
      const blob=await output.generateAsync({type:'blob',platform:'UNIX',compression:'DEFLATE'})
      const link=document.createElement('a')
      link.download=this.name+'.zip'
      link.href=URL.createObjectURL(blob)
      link.click()
      setTimeout(()=>URL.revokeObjectURL(link.href),30000)
    }
  }
})
