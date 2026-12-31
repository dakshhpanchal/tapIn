(()=>{
const D=document,root=D.documentElement,still=matchMedia("(prefers-reduced-motion:reduce)").matches,$=i=>D.getElementById(i),q=(s,e=D)=>[...e.querySelectorAll(s)],clamp=x=>Math.min(1,Math.max(0,x));

root.classList.add("js");
// menu
const nav=D.querySelector("nav"),menu=D.querySelector(".menu"),links=q("#links a");
const shut=()=>{nav.classList.remove("open");menu.setAttribute("aria-expanded",false)};
menu.onclick=()=>menu.setAttribute("aria-expanded",nav.classList.toggle("open"));
links.forEach(a=>a.addEventListener("click",shut));
addEventListener("keydown",e=>{if(e.key==="Escape"&&nav.classList.contains("open")){shut();menu.focus()}});

const solid=()=>nav.classList.toggle("solid",scrollY>40);
addEventListener("scroll",solid,{passive:true});solid();

// videos: load when near, play only while on screen
const bg=D.querySelector("video.bg"),pause=D.querySelector(".pause");let held=still;
const vids=new IntersectionObserver(es=>es.forEach(({target:v,isIntersecting:on})=>{
if(v.dataset.src&&on){v.src=v.dataset.src;delete v.dataset.src}
if(v===bg&&held)return v.pause();
if(on&&!still)v.play().catch(()=>{});else v.pause()}),{rootMargin:"120px 0px"});
q("video").forEach(v=>{if(still)v.controls=v!==bg;vids.observe(v)});
if(pause){const show=()=>{pause.setAttribute("aria-pressed",held);pause.setAttribute("aria-label",held?"Play the background video":"Pause the background video")};
pause.onclick=()=>{held=!held;held?bg.pause():bg.play().catch(()=>{});show()};show()}

// the plate: kcal per serving from the app's own food table; x,y are % of the photo
if($("tags")){
const P=[["Roti","piece",72.8,38,72],["Dal","bowl",184.6,71,49],["Bhindi","bowl",183.9,31,21],["Raita","bowl",90.47,66,20]],n=[1,1,1,1],kc=i=>Math.round(P[i][2]*n[i]);
$("tags").innerHTML=P.map((f,i)=>`<button type="button" data-i="${i}" style="left:${f[3]}%;top:${f[4]}%"></button>`).join("");
$("bill").innerHTML=P.map(f=>`<li><span>${f[0]}</span><span></span><b></b></li>`).join("");
let shown=0,raf=0;
const count=to=>{cancelAnimationFrame(raf);const from=shown,t0=performance.now(),step=t=>{const p=still?1:clamp((t-t0)/450);shown=Math.round(from+(to-from)*(1-(1-p)**3));$("kcal").textContent=shown;if(p<1)raf=requestAnimationFrame(step)};step(performance.now())};
const draw=()=>{q("#tags button").forEach((b,i)=>{b.innerHTML=`${n[i]>1?n[i]+" ":""}${P[i][0]} <b>${kc(i)}</b>`;b.setAttribute("aria-label",`${P[i][0]}, ${n[i]} ${P[i][1]}, ${kc(i)} kcal. Add one more`);const r=$("bill").children[i].children;r[1].textContent=`${n[i]} ${P[i][1]}${n[i]>1?"s":""}`;r[2].textContent=kc(i)});count(P.reduce((a,_,i)=>a+kc(i),0))};
$("tags").onclick=e=>{const b=e.target.closest("button");if(b){const i=+b.dataset.i;n[i]=n[i]>5?1:n[i]+1;draw()}};
shown=532;draw();
}
if(still)return;

// arriving: elements already on screen are never hidden
root.classList.add("mo");
const io=new IntersectionObserver(es=>es.forEach(e=>{if(e.isIntersecting){e.target.classList.add("in-view");io.unobserve(e.target)}}),{rootMargin:"0px 0px -6% 0px"});
q(".rv").forEach(e=>{if(e.getBoundingClientRect().top<innerHeight)e.classList.add("in-view");else io.observe(e)});

const hero=D.querySelector(".hero"),rack=D.querySelector(".rack"),steps=q(".steps li"),end=D.querySelector(".end .bgi"),secs=links.map(a=>a.hash&&a.getAttribute("href")[0]==="#"?D.querySelector(a.hash):null);
let due=0;
const frame=()=>{due=0;const v=innerHeight,top=e=>e.getBoundingClientRect().top;
if(!hero)return;
const p=clamp(scrollY/hero.offsetHeight);hero.style.setProperty("--p",p.toFixed(4));
rack.style.setProperty("--j",(1-clamp((v-top(rack))/(v*.8))).toFixed(4));
let on=0,best=1e9;steps.forEach((s,i)=>{const r=s.getBoundingClientRect(),d=Math.abs((r.top+r.bottom)/2-v*.52);if(d<best){best=d;on=i}});steps.forEach((s,i)=>s.classList.toggle("on",i===on));
const er=end.parentElement.getBoundingClientRect();if(er.top<v)end.style.scale=(1.18-.18*clamp((v-er.top)/v)).toFixed(4);
let at=-1;secs.forEach((s,i)=>{if(s&&top(s)<v*.45)at=i});links.forEach((a,i)=>i===at?a.setAttribute("aria-current","true"):a.removeAttribute("aria-current"))};
const kick=()=>{due||=requestAnimationFrame(frame)};
addEventListener("scroll",kick,{passive:true});addEventListener("resize",kick);frame();
})();
