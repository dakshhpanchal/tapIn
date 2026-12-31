// Every product shot on the website. Captures live in <work folder>/shots (1440x3200).
const s=n=>`shots/${n}.png`;
const film=t=>{const w=2*Math.PI*t,a=Math.sin(w)*.4,d=440+55*Math.cos(w);
 const ph=[[0,60,'home'],[-88,22,'diary'],[88,22,'bench'],[-170,-40,'habits'],[170,-40,'trends']];
 return {w:1920,h:1080,spp:110,cam:[Math.sin(a)*d,12+8*Math.sin(w+1),Math.cos(a)*d+20],look:[0,-6,0],fov:25,floor:-78.2,floorR:.07,bg:[.0033,.0033,.004],glowC:[.13,.032,.008],glowS:[.62,.13],keyI:2.6,rimI:2.6,lens:1.1,focus:d-45,
 phones:ph.map(([x,z,n],i)=>({tex:s(n),pos:[x,0,z],rot:[0,-x*.16+2*Math.sin(w+i),0]}))}};
const macro={bg:[.0033,.0033,.004],lens:1.6,spp:200,w:2400,h:1200};
export const scenes={
 frame:{w:1200,h:2560,spp:256,cam:[0,0,9000],fov:2*Math.atan(80/9000)*180/Math.PI,hole:1,phones:[{tex:s('home')}]},
 hero:{w:1700,h:1900,spp:160,cam:[0,-6,640],look:[4,-2,0],fov:17.5,phones:[{tex:s('home'),pos:[-24,-6,46],rot:[3,16,-3]},{tex:s('bench'),pos:[44,14,-40],rot:[3,16,-3]}]},
 progress:{w:1900,h:1900,spp:160,cam:[0,0,640],fov:18,keyI:4,phones:[{tex:s('progress'),pos:[34,14,-46],rot:[4,-24,4]},{tex:s('bench'),pos:[-34,-8,40],rot:[4,-24,4]}]},
 weight:{...macro,h:1350,cam:[34,-6,118],look:[-14,34,0],fov:38,shift:[-.32,0],phones:[{tex:s('weight'),rot:[0,0,0]}]},
 ring:{...macro,w:1800,h:1100,cam:[-52,8,120],look:[-20,30,0],fov:30,shift:[-.2,0],phones:[{tex:s('home')}]},
 themes:{w:2200,h:1700,spp:160,cam:[0,0,760],fov:15.5,keyI:4,phones:[{tex:s('home'),pos:[0,0,40]},{tex:s('light'),pos:[-80,-6,-30],rot:[0,22,3]},{tex:s('you'),pos:[80,-6,-30],rot:[0,-22,-3]}]},
 habits:{w:2200,h:1700,spp:160,cam:[0,0,760],fov:15.5,keyI:4,phones:[{tex:s('habits'),pos:[0,0,40]},{tex:s('habit2'),pos:[-80,-6,-30],rot:[0,22,3]},{tex:s('habit'),pos:[80,-6,-30],rot:[0,-22,-3]}]},
 end:{w:2000,h:1500,spp:160,cam:[0,-40,620],look:[0,6,0],fov:17,phones:[{tex:s('gym'),pos:[-62,0,-30],rot:[-4,20,4]},{tex:s('home'),pos:[0,8,40],rot:[-4,0,0]},{tex:s('diary'),pos:[62,0,-30],rot:[-4,-20,-4]}]},
 still:film(.06),
};
export const films={film:{fps:30,frames:360,crf:23,at:film}};
