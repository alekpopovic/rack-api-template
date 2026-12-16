import {parse} from 'yaml'
import {tables,type Table} from './schema'
function plural(key:string){
 const id=key.replace(/([a-z0-9])([A-Z])/g,'$1_$2').toLowerCase()
 return id.endsWith('s')?id:id.replace(/([^aeiou])y$/,'$1ie')+'s'
}
export function readApi(raw:string){
 if(raw.length>1048576)throw Error()
 const doc=parse(raw,{maxAliasCount:0})
 if(!/^3\./.test(doc?.openapi))throw Error()
 const source=doc.components?.schemas||{}
 const pending:Table[]=[],notes:string[]=[]
 for(const [id,object] of Object.entries<any>(source)){
  if(!object?.properties){notes.push(id);continue}
  const fields=[]
  for(const [key,f] of Object.entries<any>(object.properties)){
   const ref=f?.$ref?.match(/^#\/components\/schemas\/([a-zA-Z0-9_]+)$/)
   const type=ref?plural(ref[1]):f?.type==='number'?'decimal':f?.type
   if(!ref&&!['string','integer','boolean','decimal'].includes(type)){notes.push(id+'.'+key);continue}
   fields.push({name:key.replace(/([a-z])([A-Z])/g,'$1_$2').toLowerCase(),type,index:!!ref})
  }
  pending.push({name:plural(id),fields})
 }
 const sorted:Table[]=[]
 while(pending.length){
  const i=pending.findIndex(t=>t.fields.every(f=>!pending.some(x=>x.name===f.type)))
  if(i<0)throw Error()
  sorted.push(...pending.splice(i,1))
 }
 if(!sorted.length)throw Error()
 return {schema:tables(sorted),notes}
}
