(function courseApp(){
"use strict";
const root=document.getElementById("course-app"), old=document.getElementById("app"), back=document.getElementById("course-back");
const courses=window.fisiCourses||{}, storageKey="fisi-kurse-01-04-v1";
let records={}, storageOK=true, current=0, section=-1;
try{records=JSON.parse(localStorage.getItem(storageKey)||"{}")||{};}catch(e){storageOK=false;}
const h=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const flat=s=>s.replace(/\s+/g," ").trim();
const num=n=>String(n).padStart(2,"0");
const id=(c,n)=>c+"-"+n;
const rec=(c,n)=>records[id(c,n)]||{a:[],checked:false};
function persist(){try{localStorage.setItem(storageKey,JSON.stringify(records));}catch(e){storageOK=false;}}
function set(c,n,r){records[id(c,n)]=r;persist();}
function all(c){return courses[c].sections.flatMap(s=>s.tasks);}
function stats(c,tasks=all(c)){return {p:tasks.reduce((a,t)=>a+(Number.isInteger(rec(c,t.n).p)?rec(c,t.n).p:0),0),done:tasks.filter(t=>Number.isInteger(rec(c,t.n).p)).length,max:tasks.reduce((a,t)=>a+t.p,0),n:tasks.length};}
function mark(p,m){let x=p/m*100;return x>=90?1:x>=80?2:x>=65?3:x>=50?4:x>=30?5:6;}
function bar(s){return `<div class="progress" role="progressbar" aria-label="Korrigierte Aufgaben" aria-valuenow="${s.done}" aria-valuemax="${s.n}"><span style="width:${s.done/s.n*100}%"></span></div>`;}
function status(s){return `<strong>${s.p} / ${s.max} Punkte</strong>${bar(s)}<p class="small muted">${s.done} / ${s.n} Aufgaben bewertet${s.done===s.n?" · Note "+mark(s.p,s.max):""}</p>`;}
function show(c=0,i=-1){current=c;section=i;old.hidden=c!==5;root.hidden=c===5;back.hidden=c!==5;if(c===5){nav(-1);}else{renderCourse();}window.scrollTo(0,0);}
function parse(t){
const b=t.body,sol=t.solution;
if(/^Eine Antwort|^Zwei Antworten/.test(b)){
const multi=b.startsWith("Zwei");return {type:multi?"multi":"single",prompt:b.split("□ A)")[0].trim(),options:[...b.matchAll(/(?:^|\n)□ ([A-D])\)\s*([\s\S]*?)(?=\n□ [A-D]\)|$)/g)].map(m=>[m[1],flat(m[2])]),answers:[...sol.split(/\n\n/)[0].matchAll(/\b([A-D])\)/g)].map(m=>m[1])};
}
if(b.startsWith("Richtig oder falsch"))return {type:"tf",prompt:b.split(/\n\s*1\./)[0].trim(),items:[...b.matchAll(/(?:^|\n)([1-4])\.\s*([\s\S]*?)(?=\n□ Richtig □ Falsch)/g)].map(m=>flat(m[2])),answers:[...sol.matchAll(/(?:^|\n)([1-4])\. (Richtig|Falsch):/g)].map(m=>m[2])};
if(b.startsWith("Setze den passenden Begriff"))return {type:"gap",prompt:b.split("Wortliste:")[0].trim(),options:b.match(/Wortliste:\s*([\s\S]*?)(?=\n\s*1\.)/)[1].split("|").map(flat),items:[...b.matchAll(/(?:^|\n)([1-4])\.\s*([\s\S]*?)(?=\n\s*[1-4]\.|$)/g)].map(m=>flat(m[2])),answers:[...sol.matchAll(/([1-4])\.\s*(.*?)(?=;\s*[1-4]\.|[.]\s*(?:\n|$))/g)].map(m=>m[2].trim())};
if(b.startsWith("Ordne jeder Bezeichnung")){const options=[...b.matchAll(/(?:^|\n)([A-D])\)\s*([\s\S]*?)(?=\n\s*[A-D]\)|$)/g)].map(m=>[m[1],flat(m[2])]);return {type:"match",prompt:b.split(/\n\s*1\./)[0].trim(),items:[...b.matchAll(/(?:^|\n)([1-4])\.\s*([\s\S]*?)(?=\n\s*(?:[1-4]\.|A\))|$)/g)].map(m=>flat(m[2])),options,answers:[...sol.matchAll(/([1-4]) → ([A-D])/g)].map(m=>m[2])};}
return {type:"open",prompt:b};
}
function selectField(name,options,value,disabled){return `<select name="${name}" ${disabled?"disabled":""} aria-label="Antwort auswählen"><option value="">Bitte auswählen</option>${options.map(x=>`<option value="${h(x)}" ${x===value?"selected":""}>${h(x)}</option>`).join("")}</select>`;}
function taskHTML(t){const q=parse(t),r=rec(current,t.n),a=r.a||[],locked=!!r.checked;
let fields="";
if(q.type==="single"||q.type==="multi"){fields=q.options.map(([k,v])=>`<label class="course-choice"><input type="${q.type==="single"?"radio":"checkbox"}" name="choice" value="${k}" ${a.includes(k)?"checked":""} ${locked?"disabled":""}><span>${h(k)}) ${h(v)}</span></label>`).join("");}
else if(q.type==="tf"||q.type==="gap"||q.type==="match"){
if(q.type==="gap")fields+=`<p class="example"><strong>Wortliste:</strong> ${q.options.map(h).join(" · ")}</p>`;
if(q.type==="match")fields+=`<div class="example">${q.options.map(([k,v])=>`<div>${h(k)}) ${h(v)}</div>`).join("")}</div>`;
const opts=q.type==="tf"?["Richtig","Falsch"]:q.type==="gap"?q.options:q.options.map(x=>x[0]);
fields+=q.items.map((v,j)=>`<label class="course-field"><span>${j+1}. ${h(v.replace(/_+/g,"…"))}</span>${selectField("a"+j,opts,a[j]||"",locked)}</label>`).join("");
}else{
fields=["a","b"].map((x,j)=>`<label class="course-field">Antwort ${x})<textarea name="a${j}" rows="3" ${locked?"disabled":""} placeholder="Antwort hier eingeben">${h(a[j]||"")}</textarea></label>`).join("");
}
let feedback="";
if(locked){
feedback=`<div class="course-solution"><h3>Musterlösung</h3><div class="course-text">${h(t.solution)}</div></div>`;
if(q.type==="open"){
const half=t.p/2,opts=Array.from({length:half+1},(_,x)=>String(x));
feedback+=`<p class="small muted">Vergleiche deine Antwort mit der Musterlösung. Vergib selbst die Teilpunkte.</p><div class="row"><label>a) ${selectField("p0",opts,r.parts?.[0]??"",false)} / ${half}</label><label>b) ${selectField("p1",opts,r.parts?.[1]??"",false)} / ${half}</label></div><button type="button" class="primary wide" data-act="points">Punkte speichern</button>`;
}else{feedback=`<p class="feedback ${r.p===t.p?"correct":"wrong"}">${r.p} / ${t.p} Punkte</p>`+feedback;}
feedback+=`<button type="button" class="wide" data-act="retry">Aufgabe erneut bearbeiten</button>`;
}else{feedback=`<button type="button" class="primary wide" data-act="check">${q.type==="open"?"Mit Musterlösung vergleichen":"Antwort prüfen"}</button>`;}
return `<form class="card course-task" data-task="${t.n}" onsubmit="return false"><div class="row"><span class="eyebrow">AUFGABE ${num(t.n)}</span><strong>${Number.isInteger(r.p)?r.p+" / ":""}${t.p} Punkte</strong></div><p class="course-text">${h(q.prompt)}</p>${fields}<p class="small wrong course-error" role="alert"></p>${feedback}</form>`;
}
function readAnswers(form,q){if(q.type==="single"||q.type==="multi")return [...form.querySelectorAll('input[name="choice"]:checked')].map(e=>e.value);let n=q.type==="open"?2:q.items.length;return Array.from({length:n},(_,i)=>form.elements.namedItem("a"+i)?.value||"");}
function gradeTask(q,a){if(q.type==="single")return a[0]===q.answers[0]?2:0;if(q.type==="multi")return a.reduce((p,k)=>p+(q.answers.includes(k)?2:0),0);return a.reduce((p,x,i)=>p+(x===q.answers[i]?1:0),0);}
function renderCourse(){
if(current===0){root.innerHTML=`<div class="eyebrow">FISI LERNEN · LEVEL 01</div><h1>Dein Lernbereich</h1><p class="muted">Einsteigerkurs 01–05 · Schritt für Schritt</p><h2>Arbeitsblätter</h2>`+[1,2,3,4,5].map(c=>{const s=c===5?{p:total(),max:100,done:done(),n:25}:courses[c]?stats(c):null;return `<button class="wide lesson" data-course="${c}" ${s?"":"disabled"}><span class="num">${num(c)}</span><span class="grow"><strong>${h(c===5?"Grundlagen wiederholen":courses[c]?.title||"Arbeitsblatt "+num(c))}</strong><br><span class="small muted">${s?`${s.p} / ${s.max} Punkte · ${s.done} / ${s.n} bewertet`:"Nicht geladen"}</span></span><span aria-hidden="true">›</span></button>`;}).join("")+`<footer>${storageOK?"Deine Antworten und Punkte werden auf diesem Gerät im Browser gespeichert.":"Lokale Speicherung ist nicht verfügbar."} Kein Konto erforderlich.</footer>`;return;}
const c=courses[current];
if(section===-1){root.innerHTML=`<button data-course="0">‹ Alle Arbeitsblätter</button><div class="eyebrow">FISI LERNEN · LEVEL 01</div><h1>Arbeitsblatt ${num(current)}</h1><p class="muted">${h(c.title)}</p><div class="card"><h3>Dein Lernfortschritt</h3>${status(stats(current))}</div><h2>Lernabschnitte</h2>`+c.sections.map((s,i)=>{let st=stats(current,s.tasks);return `<button class="wide lesson" data-section="${i}"><span class="num">${num(i+1)}</span><span class="grow"><strong>${h(s.title)}</strong><br><span class="small muted">${st.p} / ${st.max} Punkte · ${st.done} / ${st.n} bewertet</span></span><span>›</span></button>`;}).join("")+`<div class="card"><h3>Bewertung</h3><p class="small">Geschlossene Aufgaben werden automatisch korrigiert. Offene Antworten bewertest du mithilfe der Musterlösung selbst.</p><p class="small muted">Note 1: ab 90 % · 2: ab 80 % · 3: ab 65 % · 4: ab 50 % · 5: ab 30 % · sonst 6.</p></div>`;return;}
const s=c.sections[section];
root.innerHTML=`<button data-section="-1">‹ Arbeitsblatt ${num(current)}</button><div class="eyebrow">ARBEITSBLATT ${num(current)} · ABSCHNITT ${num(section+1)}</div><h1>${h(s.title)}</h1><div class="card" id="section-stats">${status(stats(current,s.tasks))}</div><div class="card"><h2>Lerntext</h2><div class="course-text">${h(s.text)}</div></div><h2>Aufgaben</h2>${s.tasks.map(taskHTML).join("")}<div class="row"><button data-section="-1">‹ Übersicht</button><button class="primary" data-section="${section===c.sections.length-1?-1:section+1}">${section===c.sections.length-1?"Zur Auswertung":"Nächster Lernabschnitt"} ›</button></div><footer>Offene Antworten benötigen eine eigene Bewertung anhand der Musterlösung.</footer>`;
}
function refreshTask(form,t){const holder=document.createElement("div");holder.innerHTML=taskHTML(t);form.replaceWith(holder.firstElementChild);document.getElementById("section-stats").innerHTML=status(stats(current,courses[current].sections[section].tasks));}
root.addEventListener("input",e=>{const form=e.target.closest("[data-task]");if(!form||!current||section<0)return;const t=courses[current].sections[section].tasks.find(x=>x.n===Number(form.dataset.task));if(!t)return;let r=rec(current,t.n);if(!r.checked)set(current,t.n,{a:readAnswers(form,parse(t)),checked:false});});
root.addEventListener("click",e=>{const b=e.target.closest("button");if(!b)return;if(b.dataset.course!==undefined){show(Number(b.dataset.course));return;}if(b.dataset.section!==undefined){show(current,Number(b.dataset.section));return;}const form=b.closest("[data-task]");if(!form||!b.dataset.act)return;const t=courses[current].sections[section].tasks.find(x=>x.n===Number(form.dataset.task));if(!t)return;const q=parse(t),r=rec(current,t.n),err=form.querySelector(".course-error");if(b.dataset.act==="retry"){delete records[id(current,t.n)];persist();refreshTask(form,t);return;}
if(b.dataset.act==="check"){const a=readAnswers(form,q);if((q.type==="single"&&a.length!==1)||(q.type==="multi"&&a.length!==2)||(!["single","multi"].includes(q.type)&&a.some(x=>!String(x).trim()))){err.textContent=q.type==="multi"?"Bitte genau zwei Antworten auswählen.":"Bitte alle Antworten ausfüllen.";return;}if(q.type==="gap"&&new Set(a).size!==a.length){err.textContent="Jeder Begriff darf höchstens einmal verwendet werden.";return;}set(current,t.n,q.type==="open"?{a,checked:true}:{a,checked:true,p:gradeTask(q,a)});refreshTask(form,t);}
if(b.dataset.act==="points"){const parts=[form.elements.namedItem("p0").value,form.elements.namedItem("p1").value];if(parts.includes("")){err.textContent="Bitte für a) und b) jeweils Punkte auswählen (auch 0 ist möglich).";return;}set(current,t.n,{...r,parts,p:parts.reduce((s,x)=>s+Number(x),0)});refreshTask(form,t);}
});
back.addEventListener("click",()=>show(0));
show(0);
})();
