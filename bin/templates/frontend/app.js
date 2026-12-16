import {createApp} from 'vue/dist/vue.esm-bundler.js'
import samples from './models.json'
const models=Object.keys(samples)
createApp({
 data:()=>({models,model:models[0],id:'',version:1,key:'',payload:'',result:''}),
 mounted(){this.reset()},
 methods:{
  reset(){this.id='';this.version=1;this.result='';this.payload=JSON.stringify(samples[this.model],null,2)},
  async send(method){
   try{
    if((this.id||method!=='GET')&&!/^[\w-]{1,128}$/.test(this.id))throw Error()
    const headers={'Api-Key':this.key,'Content-Type':'application/json'}
    if(['DELETE','PUT'].includes(method)){
     if(!confirm(method+' '+this.id+'?'))return
     headers['If-Match']='"'+this.version+'"'
    }
    const body=['POST','PUT'].includes(method)?JSON.stringify({...(method==='POST'?{external_id:this.id}:{}),payload:JSON.parse(this.payload)}):undefined
    const url='/api/v1/'+this.model+(this.id&&method!=='POST'?'/'+this.id:'')
    const response=await fetch(url,{method,headers,body,redirect:'error'})
    const json=response.status===204?{}:await response.json()
    this.result=response.status+' '+JSON.stringify(json,null,2)
    if(json.data?.lock_version){this.payload=JSON.stringify(json.data.payload,null,2);this.version=json.data.lock_version}
   }catch{this.result='Check ID, payload and connection.'}
  }
 }
}).mount('#app')
