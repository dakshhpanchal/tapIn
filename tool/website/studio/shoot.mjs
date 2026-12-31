// node --experimental-websocket shoot.mjs <folder with shots/ and scenes.mjs> [name filter]   Renders every scene to out/.
import {spawn} from 'child_process';import fs from 'fs';import http from 'http';import path from 'path';import {fileURLToPath} from 'url';
const dir=path.resolve(process.argv[2]),only=process.argv[3]&&new RegExp(process.argv[3]),here=path.dirname(fileURLToPath(import.meta.url));
const srv=http.createServer((q,r)=>{const p=decodeURIComponent(q.url.split('?')[0]);const f=p=='/'?here+'/studio.html':path.join(dir,p);if(!path.resolve(f).startsWith(p=='/'?here:dir)||!fs.existsSync(f)){r.writeHead(404).end();return}r.writeHead(200,{'content-type':p=='/'?'text/html':'image/png'});fs.createReadStream(f).pipe(r)}).listen(0,'127.0.0.1');
await new Promise(r=>srv.on('listening',r));const url=`http://127.0.0.1:${srv.address().port}/`,port=9900+Math.floor(Math.random()*90),prof=fs.mkdtempSync('/tmp/claude-1000/s/472186273752/scratchpad/studio/prof-');
const c=spawn('google-chrome',['--headless=new','--remote-debugging-port='+port,'--user-data-dir='+prof,'--use-angle='+(process.env.ANGLE||'gl-egl'),'--ignore-gpu-blocklist','--enable-gpu','about:blank'],{stdio:'ignore',env:{...process.env,__NV_PRIME_RENDER_OFFLOAD:'1',__GLX_VENDOR_LIBRARY_NAME:'nvidia'}});
const z=t=>new Promise(r=>setTimeout(r,t));let T;for(let i=0;i<60&&!T;i++){await z(200);try{T=(await(await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t=>t.type=='page')}catch{}}
const ws=new WebSocket(T.webSocketDebuggerUrl);await new Promise(r=>ws.onopen=r);let id=0;const P={};ws.onmessage=m=>{const d=JSON.parse(m.data);if(P[d.id]){P[d.id](d);delete P[d.id]}};
const s=(method,params={})=>new Promise(r=>{P[++id]=r;ws.send(JSON.stringify({id,method,params}))});
const ev=async e=>{const r=(await s('Runtime.evaluate',{expression:e,awaitPromise:true,returnByValue:true})).result;if(r.exceptionDetails)throw new Error(r.exceptionDetails.exception?.description||r.exceptionDetails.exception?.value||r.exceptionDetails.text);return r.result.value};
await s('Page.navigate',{url});await z(800);console.log(await ev('init()'));
const {scenes,films={}}=await import(dir+'/scenes.mjs?'+Date.now());fs.mkdirSync(dir+'/out',{recursive:true});
const buf=u=>Buffer.from(u.slice(u.indexOf(',')+1),'base64');
for(const [n,q] of Object.entries(scenes)){if(only&&!only.test(n))continue;const t=Date.now();fs.writeFileSync(`${dir}/out/${n}.png`,buf(await ev(`render(${JSON.stringify(q)})`)));console.log(n,Date.now()-t,'ms')}
for(const [n,f] of Object.entries(films)){if(!only||!only.test(n))continue;const t=Date.now();const ff=spawn('ffmpeg',['-y','-loglevel','error','-f','image2pipe','-framerate',String(f.fps),'-c:v','mjpeg','-i','-','-c:v','libx264','-preset','slow','-crf',String(f.crf||20),'-pix_fmt','yuv420p','-movflags','+faststart',`${dir}/out/${n}.mp4`],{stdio:['pipe','inherit','inherit']});
 const from=+process.env.FROM||0,to=+process.env.TO||f.frames;for(let i=from;i<to;i++){const b=buf(await ev(`render(${JSON.stringify({type:'image/jpeg',...f.at(i/f.frames,i)})})`));if(!ff.stdin.write(b))await new Promise(r=>ff.stdin.once('drain',r))}
 ff.stdin.end();await new Promise(r=>ff.on('close',r));console.log(n,((Date.now()-t)/1000).toFixed(0),'s')}
ws.close();c.kill();srv.close();await z(300);fs.rmSync(prof,{recursive:true,force:true});process.exit(0);
