const fs=require('fs'),path=require('path');
const ROOT='C:\\Users\\D\\.minimax\\v2\\sessions';
const FONT_RE=/\b(font|fonts|typeface|typography|serif|sans-serif|sans serif|cormorant|fraunces|instrument sans|google sans|googlesansflex|geist|letterform|kerning)\b/i;
const GOOGLE_RE=/\bgoogle\b/i;
const CORR_RE=/(not just|never asked|didnt ask|didn't ask|incorrect|wrong|stop|thats not|that's not|i said|quit|why did you|no,)/i;
const TAGS=['system-reminder','user-provided-context','mavis-context-appendix','memory-v2-summary','deferred-tool-catalog','plugin-hook-context','background-tasks-jsonl','deliver-assets'];
const BRIEF_RE=/^(you are |\[system crontask\]|second follow-up|additional requirements|ptc is enabled|<questionnaire-response|<background-task-finished|task:|## context|## your file ownership)/i;
function* walk(d){let e=[];try{e=fs.readdirSync(d,{withFileTypes:true})}catch(e){return}for(const x of e){const p=path.join(d,x.name);if(x.isDirectory())yield*walk(p);else if(x.name==='messages.jsonl')yield p}}
function textOf(m){const c=m.content;if(typeof c==='string')return c;if(Array.isArray(c))return c.map(p=>typeof p==='string'?p:((p&&((p.text)||(p.content&&typeof p.content==='string'?p.content:'')))||'')).join(' ');return ''}
function strip(s){for(const tag of TAGS){const re=new RegExp('<'+tag+'[\\s\\S]*?<\\/'+tag+'>','gi');s=s.replace(re,' ')}s=s.replace(/Host note:[\s\S]*$/i,' ');s=s.replace(/Recent user queries[\s\S]*$/i,' ');return s.replace(/\s+/g,' ').trim()}
function ctx(t,re){const m=t.match(re);if(!m)return '';const i=t.search(re);return t.slice(Math.max(0,i-90),Math.min(t.length,i+140))}
const rows=[];let dave=0,briefs=0,sessions=0,asstFont=0,asstGoogle=0;
for(const file of walk(ROOT)){
  sessions++;
  const parts=file.split(path.sep);
  const y=parts.findIndex(x=>/^20\d\d$/.test(x));
  const date=y>=0?parts[y]+'-'+parts[y+1]+'-'+parts[y+2]:'?';
  const sidx=parts.findIndex(x=>x.startsWith('session_'));
  const sid=sidx>=0?parts[sidx].slice(7,22):'?';
  const raw=fs.readFileSync(file,'utf8').split(String.fromCharCode(10));
  let n=0,lastFont=false,lastGoogle=false;
  for(const l of raw){
    const isUser=l.indexOf('"role":"user"')>=0;
    let o;try{o=JSON.parse(l)}catch(e){continue}
    const m=o.message;if(!m)continue;
    const t=textOf(m);
    if(!isUser){
      if(FONT_RE.test(t))asstFont++;
      if(GOOGLE_RE.test(t))asstGoogle++;
      lastFont=FONT_RE.test(t);lastGoogle=GOOGLE_RE.test(t);continue;
    }
    n++;
    const d=strip(t);
    if(!d)continue;
    if(BRIEF_RE.test(d)){briefs++;continue}
    dave++;
    const f=FONT_RE.test(d), g=GOOGLE_RE.test(d);
    if(f||g)rows.push({date:date,sid:sid,idx:n,font:f,google:g,corr:CORR_RE.test(d),respFont:lastFont,respGoogle:lastGoogle,len:d.length,text:d.slice(0,320),fontCtx:f?ctx(d,FONT_RE):'',googCtx:g?ctx(d,GOOGLE_RE):''});
  }
}
console.log('SESSIONS '+sessions+' DAVE_MSGS '+dave+' BRIEFS_SKIPPED '+briefs+' ASSISTANT_FONT '+asstFont+' ASSISTANT_GOOGLE '+asstGoogle);
const seen=new Set();const u=[];
for(const r of rows){const k=r.text.slice(0,80);if(seen.has(k))continue;seen.add(k);u.push(r)}
console.log('DAVE_FONT '+u.filter(r=>r.font).length+' DAVE_GOOGLE '+u.filter(r=>r.google).length+' UNIQUE '+u.length);
console.log('FONT_AFTER_ASSISTANT_FONT '+u.filter(r=>r.font&&r.respFont).length+' GOOGLE_AFTER_ASSISTANT_GOOGLE '+u.filter(r=>r.google&&r.respGoogle).length);
console.log('CORRECTIONS '+u.filter(r=>r.corr).length);
u.forEach(r=>console.log('=== ['+r.date+'] '+r.sid+' m'+r.idx+(r.font?' FONT':'')+(r.google?' GOOG':'')+(r.corr?' CORR':'')+(r.respFont?' RESPF':'')+(r.respGoogle?' RESPG':'')+' len'+r.len+'\nTEXT: '+r.text+(r.font?'\nFONTCTX: '+r.fontCtx:'')+(r.google?'\nGOOGCTX: '+r.googCtx:'')));