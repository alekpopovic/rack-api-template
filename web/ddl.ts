import {tables,type Field,type Table} from './schema'
const sql:Record<string,string>={int:'integer',integer:'integer',bigint:'integer',varchar:'string',text:'string',numeric:'decimal',decimal:'decimal',uuid:'uuid',date:'date',timestamp:'datetime',boolean:'boolean',json:'json',jsonb:'json'}
export function readDDL(text:string){
 const pending:Table[]=[],notes:string[]=[]
 for(const statement of text.split(';').map(x=>x.trim().toLowerCase()).filter(Boolean)){
  const match=statement.match(/^create\s+table\s+([a-z]\w*)\s*\(([\s\S]+)\)$/)
  if(!match)throw Error()
  const fields:Field[]=[]
  for(const part of match[2].split(/,(?![^(]*\))/)){
   const col=part.trim().match(/^([a-z]\w*)\s+(\w+)(?:\(\s*\d+(?:,\s*\d+)?\s*\))?([\s\S]*)$/)
   if(!col)throw Error()
   const [,name,kind,options]=col
   if(name==='id'&&options.includes('primary key')){notes.push('id replaced by external_id');continue}
   const ref=options.match(/references\s+([a-z]\w*)\s*\((?:id|external_id)\)/)
   if(!Object.hasOwn(sql,kind)||options.replace(ref?.[0]||'','').replace(/not null|unique|\s/g,''))throw Error()
   if(ref)notes.push(name+' references external_id and is required')
   fields.push({name,type:ref?.[1]||sql[kind],index:!!ref,required:!!ref||options.includes('not null'),unique:options.includes('unique')})
  }
  pending.push({name:match[1],fields})
 }
 const sorted:Table[]=[]
 while(pending.length){
  const next=pending.findIndex(t=>t.fields.every(f=>!pending.some(other=>other.name===f.type)))
  if(next<0)throw Error()
  sorted.push(...pending.splice(next,1))
 }
 if(!sorted.length)throw Error()
 return {schema:tables(sorted),notes}
}
