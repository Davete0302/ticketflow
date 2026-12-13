import { label } from './format';
type ObjectValue = Record<string, unknown>;
const options: Record<string,string[]> = {provider:['ollama','cloud'],type:['internal_it','customer_support'],priority:['low','medium','high','critical'],types:['internal_it','customer_support'],workflows:['critical','sla','daily']};
export const configurationTemplates: Record<string,ObjectValue> = {
 rules:{id:'',enabled:false,order:0,type:null,category_id:null,priority:null,team_id:'',assignee_id:null},
 destinations:{id:'',enabled:false,approved:false,chat_id:'',types:['internal_it'],team_ids:[],workflows:['critical']}
};
export function ConfigurationFields({value,onChange}: {value:ObjectValue;onChange:(v:ObjectValue)=>void}) {
 const update=(key:string,next:unknown)=>onChange({...value,[key]:next});
 return <div className="configuration-fields">{Object.entries(value).filter(([k])=>!['version','id'].includes(k)).map(([key,item])=>{
 const caption=label(key.replace(/_id$/, '').replace(/_ids$/, 's')), choices=options[key];
 if(typeof item === 'boolean') return <label className="check" key={key}><input type="checkbox" checked={item} onChange={e=>update(key,e.target.checked)}/>{caption}</label>;
 if(Array.isArray(item)) {
 const template=configurationTemplates[key];
 if(template) return <fieldset className="configuration-group" key={key}><legend>{caption}</legend>{item.map((row,i)=><section key={String((row as ObjectValue).id || i)}><h4>{key==='rules'?'Routing Rule':'Alert Destination'} {i+1}</h4><ConfigurationFields value={{...template,...row as ObjectValue}} onChange={next=>update(key,item.map((v,j)=>j===i?next:v))}/><button type="button" onClick={()=>update(key,item.filter((_,j)=>j!==i))}>Remove</button></section>)}<button type="button" onClick={()=>update(key,[...item,{...template,id:'config_'+crypto.randomUUID().slice(0,20),...(key==='rules'?{order:item.length}:{})}])}>Add {key==='rules'?'Routing Rule':'Destination'}</button></fieldset>;
 if(choices) return <fieldset className="configuration-group" key={key}><legend>{caption}</legend>{choices.map(option=><label className="check" key={option}><input type="checkbox" checked={item.includes(option)} onChange={e=>update(key,e.target.checked?[...item,option]:item.filter(v=>v!==option))}/>{label(option)}</label>)}</fieldset>;
 return <label key={key}>{caption}<input value={item.join(', ')} placeholder="Comma-separated values; leave blank for all" onChange={e=>update(key,e.target.value.split(',').map(v=>v.trim()).filter(Boolean))}/></label>;
 }
 if(item!==null && typeof item==='object') return <fieldset className="configuration-group" key={key}><legend>{caption}</legend><ConfigurationFields value={item as ObjectValue} onChange={next=>update(key,next)}/></fieldset>;
 return <label key={key}>{caption}{choices ? <select value={String(item??'')} onChange={e=>update(key,e.target.value||null)}>{key !== 'provider' && <option value="">No Restriction</option>}{choices.map(v=><option key={v} value={v}>{label(v)}</option>)}</select> : <input type={typeof item==='number'?'number':'text'} step={typeof item==='number'?'any':undefined} value={String(item??'')} onChange={e=>update(key,typeof item==='number'?Number(e.target.value):e.target.value || (item===null?null:''))}/>}</label>;
 })}</div>;
}
