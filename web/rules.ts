export function rules(source:any,depth=0):Record<string,unknown>{
 if(!source||depth>6||typeof source!=='object')throw Error()
 const result:Record<string,unknown>={}
 for(const key of ['minimum','maximum','minLength','maxLength','minItems','maxItems']){
  if(source[key]!==undefined){
   if(!Number.isFinite(source[key]))throw Error()
   result[key]=source[key]
  }
 }
 if(source.properties){
  result.properties=Object.fromEntries(Object.entries(source.properties).map(([key,value])=>[key,nested(value,depth+1)]))
  if(Array.isArray(source.required))result.required=source.required
 }
 if(source.items)result.items=nested(source.items,depth+1)
 return result
}
function nested(source:any,depth:number){
 if(!['object','array','string','number','integer','boolean'].includes(source?.type))throw Error()
 return {type:source.type,...rules(source,depth)}
}
