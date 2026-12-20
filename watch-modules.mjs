import {readFileSync,writeFileSync,existsSync,appendFileSync,renameSync} from 'node:fs';
import {join} from 'node:path';
import {setTimeout as delay} from 'node:timers/promises';
import {pathToFileURL} from 'node:url';

// The single scheduled watchdog holds the instance lock and verifies the listener.
export async function inspect(root,port=9270) {
 const logDir=join(root,'logs'), base='http://127.0.0.1:'+port;
 const active=()=>existsSync(join(logDir,'whale-watch.enabled')) && existsSync(join(root,'watch-modules.mjs'));
 const log=msg=>appendFileSync(join(logDir,'modules-watch.log'),new Date().toISOString()+' '+msg+'\n');
 if(!active())return;
 const state=join(logDir,'modules-watch.json');
 const attempts=new Map(existsSync(state)?JSON.parse(readFileSync(state,'utf8')):[]);
 const config=JSON.parse(readFileSync(join(root,'config/config.json'),'utf8').replace(/^\uFEFF/,''));
 let cookie='';
 async function api(path,body){
  const res=await fetch(base+path,{redirect:'error',signal:AbortSignal.timeout(body?.action?45000:10000),
   headers:{Origin:base,Cookie:cookie,'Content-Type':'application/json'},
   ...(body?{method:'POST',body:JSON.stringify(body)}:{})});
  if(!res.ok)throw Error('console request failed');
  if(path==='/api/login')cookie=res.headers.getSetCookie().map(v=>v.split(';')[0]).join('; ');
  return res.json();
 }
 if(!(await api('/api/login',{password:config.web?.password??''})).ok)throw Error('login failed');
 const snapshot=async()=>new Map((await api('/api/status')).plugins.map(p=>[p.id,p]));
 const eligible=p=>p && !p.builtin && p.enabled===true && p.status==='failed' &&
  p.id!=='qq' && /^[a-zA-Z0-9_.-]+(?:\/[a-zA-Z0-9_.-]+)*$/.test(p.id);
 const parent=id=>id.includes('/')?id.slice(0,id.lastIndexOf('/')):null;
 const available=(p,list)=>[parent(p.id),...(Array.isArray(p.depends)?p.depends:[])].every(id=>!id||!list.has(id)||list.get(id).status==='active');
 const first=await snapshot();
 const ids=[...first.values()].filter(eligible).map(p=>p.id).sort((a,b)=>a.split('/').length-b.split('/').length);
 const deadline=Date.now()+180000;
 const blocked=[...first.values()].filter(p=>p.enabled&&!p.builtin&&p.status==='blocked'&&(!parent(p.id)||first.get(parent(p.id))?.enabled)).map(p=>p.id);
 if(blocked.length)log('waiting-for-dependency='+blocked.join(','));
 if(!ids.length){log('checked active='+[...first.values()].filter(p=>!p.builtin&&p.status==='active').length);return}
 log('failed='+ids.join(','));
 await delay(3500);
 let list=await snapshot(), pending=new Set(ids);
 while(active()&&Date.now()<deadline){
  const id=[...pending].find(id=>eligible(list.get(id))&&available(list.get(id),list));
  if(!id)break;
  pending.delete(id);
  list=await snapshot();
  if(!active()||!eligible(list.get(id))||!available(list.get(id),list))continue;
  const now=Date.now(), recent=(attempts.get(id)??[]).filter(t=>t<=now&&now-t<3600000);
  if(recent.length>=3||now-recent.at(-1)<900000){log('cooldown '+id);continue}
  attempts.set(id,[...recent,now]);
  writeFileSync(state+'.tmp',JSON.stringify([...attempts]));renameSync(state+'.tmp',state);
  if(!active())return;
  const result=await api('/api/plugin',{id,action:'recover'});
  if(!result.ok)throw Error('action failed');
  await delay(800);list=await snapshot();
  log('verify '+id+' '+(list.get(id)?.status??'missing'));
 }
 await delay(1500);
 const last=await snapshot();
 const failed=[...last.values()].filter(eligible).map(p=>p.id);
 log('remaining='+(failed.join(',')||'none'));
 if(failed.length)throw Error('remaining failed');
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
 try{await inspect(import.meta.dirname)}catch{process.exitCode=1}
}
