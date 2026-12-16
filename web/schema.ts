import {rules} from './rules'
export type Field={name:string,type:string,index:boolean,values?:string[],unique?:boolean,required?:boolean,default?:unknown,rules?:Record<string,unknown>}
export type Table={name:string,fields:Field[],join?:boolean}
export const types=['string','integer','decimal','boolean','uuid','date','datetime','json','enum','array']
export const valid=(name:unknown):name is string=>typeof name==='string'&&/^[a-z][a-z0-9]*(?:_[a-z][a-z0-9]*)*$/.test(name)&&name.length<=32
export function tables(input:unknown):Table[]{
 if(!Array.isArray(input)||input.length>24)throw Error('At most 24 tables')
 const names=new Set<string>()
 return input.map(t=>{
  if(types.includes(t?.name)||!valid(t?.name)||names.has(t.name)||!Array.isArray(t.fields)||t.fields.length>32)throw Error('Invalid or duplicate table')
  const keys=new Set<string>()
  const fields:Field[]=t.fields.map((f:Field)=>{
   if(!valid(f?.name)||keys.has(f.name)||typeof f.index!=='boolean'||(!types.includes(f.type)&&!names.has(f.type)))throw Error('Invalid field or relation')
   keys.add(f.name)
   const field:Field={name:f.name,type:f.type,index:f.index}
   if(f.type==='enum'){
    if(!Array.isArray(f.values)||!f.values.length||f.values.some(x=>typeof x!=='string'||!x.length))throw Error()
    field.values=[...new Set(f.values)]
   }
   if(f.unique===true)field.unique=true
   if(f.required===false&&types.includes(f.type))field.required=false
   if(Object.hasOwn(f,'default')){
    if(!types.includes(f.type))throw Error()
    field.default=f.default
   }
   if(f.rules)field.rules=rules(f.rules)
   return field
  })
  names.add(t.name)
  if(t.join&&(fields.length!==2||fields.some(f=>!names.has(f.type))))throw Error()
  return {name:t.name,fields,...(t.join===true?{join:true}:{})}
 })
}
