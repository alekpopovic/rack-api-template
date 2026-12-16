export type Field={name:string,type:string,index:boolean}
export type Table={name:string,fields:Field[]}
export const types=['string','integer','decimal','boolean']
export const valid=(name:unknown):name is string=>typeof name==='string'&&/^[a-z][a-z0-9]*(?:_[a-z][a-z0-9]*)*$/.test(name)&&name.length<=32
export function tables(input:unknown):Table[]{
 if(!Array.isArray(input)||input.length>24)throw Error('At most 24 tables')
 const names=new Set<string>()
 return input.map(t=>{
  if(!valid(t?.name)||names.has(t.name)||!Array.isArray(t.fields)||t.fields.length>32)throw Error('Invalid or duplicate table')
  const keys=new Set<string>()
  const fields=t.fields.map((f:Field)=>{
   if(!valid(f?.name)||keys.has(f.name)||typeof f.index!=='boolean'||(!types.includes(f.type)&&!names.has(f.type)))throw Error('Invalid field or relation')
   keys.add(f.name)
   return {name:f.name,type:f.type,index:f.index}
  })
  names.add(t.name)
  return {name:t.name,fields}
 })
}
