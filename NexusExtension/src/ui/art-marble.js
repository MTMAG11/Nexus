// Marbled: ink floating on water, raked with combs the way bookbinders have done it for five centuries. A small program for the graphics
// chip works out where every drop has been pushed to; the tines keep moving a little, so the ink never quite settles.
(function (root) {
  'use strict';
  const VS = 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}', FS = `precision highp float;
uniform vec2 res;uniform float t,seed,kind;uniform vec3 c0,c1,c2,c3,c4,gold;
float h(float n){return fract(sin(n*127.1+311.7)*43758.5453);}
vec2 h2(vec2 p){return fract(sin(vec2(dot(p,vec2(127.1,311.7)),dot(p,vec2(269.5,183.3))))*43758.5453);}
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*f*(f*(f*6.-15.)+10.);float a=h2(i).x,b=h2(i+vec2(1,0)).x,c=h2(i+vec2(0,1)).x,d=h2(i+vec2(1,1)).x;return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);}
vec2 flow(vec2 p,float s){return vec2(n2(p*s+vec2(t*.05,seed)),n2(p*s+vec2(seed+7.,-t*.043)))-.5;}
vec2 spin(vec2 p,vec2 c,float a,float r){vec2 d=p-c;float w=a*exp(-dot(d,d)/(r*r));float s=sin(w),k=cos(w);return c+mat2(k,-s,s,k)*d;}
float tine(float x,float n,float k){float d=abs(fract(x*n)-.5)/n;return exp(-d*k);}
vec3 pal(float i){float r=h(i+seed*3.);return r<.27?c0:r<.5?c1:r<.68?c2:r<.82?c3:r<.93?c4:mix(c1,c0,.5);}
/* bands of ink v: some broad, some a hair wide; ink gathers at one edge, and a few edges carry gold */
vec3 bands(float v,float w,out float g){v+=.32*sin(v*2.399)+.12*sin(v*5.3);float i=floor(v),f=v-i;float e=clamp(w*1.5,.006,.5);vec3 a=pal(i),b=pal(i+1.),n=pal(i-1.);if(distance(a,n)<.02)a=mix(a,c4,.4);if(distance(b,a)<.02)b=mix(b,c4,.4);float l=1.-f;vec3 c=mix(a*mix(1.07,.9,f*f),b*1.07,smoothstep(l>e?1.-e:1.-e,1.,f));float on=step(.55,h(i+9.));float nx=step(.55,h(i+10.));g=max(on*(1.-smoothstep(.05,.05+e,f)),nx*smoothstep(1.-e,1.,f));return c;}
void main(){
 vec2 p=gl_FragCoord.xy/res.y;p.y=1.-p.y;float ar=res.x/res.y;p.x+=(1.6-ar)*.5;vec2 q=p;float fold=0.,g=0.;vec3 col;
 vec2 fl=flow(p,2.1);p+=fl*.1;float breathe=.5+.5*sin(t*.23+seed);
 if(kind<.5){ /* nonpareil */
  p.x+=.03*sin(p.y*4.+t*.2);p.y+=(.19+.05*breathe)*tine(p.x,5.,20.);p.y+=.02*sin(p.x*3.+t*.17);col=vec3(p.y*12.+t*.1);}
 else if(kind<1.5){ /* french curl: the last thing done to the ink is undone first */
  for(int i=0;i<3;i++){float f=float(i);vec2 c=vec2(.24+f*.56,.5+(i==1?-.12:.12));c+=.015*vec2(sin(t*.3+f),cos(t*.27+f));p=spin(p,c,(7.2+.7*sin(t*.16+f*1.7))*(i==1?-1.:1.),.225);}
  p.y+=.08*tine(p.x,5.,20.);col=vec3(p.y*8.+t*.08);}
 else if(kind<2.5){ /* peacock */
p.x+=.030*sin(p.x*25.13)*sin(p.y*15.+t*.1);p.y+=.20*tine(p.x,4.,13.);p.y-=.13*tine(p.x+.125,4.,26.);p.y+=.03*tine(p.x,12.,60.);col=vec3(p.y*12.+t*.09);}
 else if(kind<3.5){ /* ink on water: rings blown about, never crossing */
  p+=flow(p,1.2)*.42+flow(p,3.)*.13;float s=0.;for(int i=0;i<4;i++){float f=float(i);vec2 c=vec2(.12+.45*f+.1*h(f+seed),.2+.6*h(f*3.+seed+2.));s+=exp(-9.*length((p-c)*vec2(1.,1.2)));}col=vec3(-log(s)*2.5-t*.11);}
 else if(kind<4.5){ /* stone: broad drops pressed together, veins between them */
  p+=flow(p,3.)*.2+flow(p,9.)*.035;vec2 s=p*3.3,i=floor(s),f=s-i;float a=9.,b=9.;vec2 ci=vec2(0);for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 o=vec2(float(x),float(y));vec2 r=h2(i+o+seed);r=.5+.42*sin(t*.12+6.28*r);float e=length(o+r-f)*(.6+.7*h2(i+o+3.).y);if(e<a){b=a;a=e;ci=i+o;}else if(e<b)b=e;}
  float m=b-a;float r=h2(ci+seed+5.).x;col=vec3(floor(r*23.)*1.+.5+.0*a);fold=smoothstep(.13,.02,m+.05*(n2(q*30.)-.5));g=m;}
 else if(kind<5.5){ /* spanish wave */
  p+=flow(p,2.2)*.16;float d=p.x*.72+p.y;float w=d*4.6+.45*sin(p.x*6.+t*.12)+t*.05;g=sin(w*6.2832*.62);p.x+=.05*g;p.y+=.06*n2(p*5.+t*.03);col=vec3((p.x*.5-p.y*.9)*6.+n2(p*3.+seed)*4.);}
 else if(kind<6.5){ /* chevron */
  float s=fract(p.x*1.875)-.5;p.y+=.62*(sqrt(s*s+.004)-.06)*(1.+.12*sin(t*.2));p.y+=.075*tine(p.x,7.5,30.);col=vec3(p.y*11.-t*.1);}
 else{ /* bouquet: fans lying over each other like shells */
  p+=fl*.05;float R=.36,best=9.;vec2 at=vec2(0);float id=0.;for(int k=0;k<4;k++){float row=floor(p.y/(R*.5))+float(k)-0.;float ox=mod(row,2.)*.5;float cx=(floor(p.x/(2.*R)-ox+.0)+.5+ox)*2.*R;vec2 c=vec2(cx,row*R*.5+R*.5);float e=length((p-c)*vec2(1.,1.));if(e<R&&c.y>=p.y-.0*R){at=p-c;id=row*3.+floor(cx*7.);best=e;}}
  float an=atan(at.x,-at.y),r=best;r+=.017*sin(an*12.+t*.25);col=vec3(r*11.+floor(h(id)*4.)*2.-t*.05);fold=.7*smoothstep(R-.045,R,best);g=best;}
 float v=col.x;float w=0.;
#ifdef GL_OES_standard_derivatives
 w=clamp(fwidth(v),.0,.6);
#endif
 if(kind>4.5&&kind<5.5){float s=g;float gg;col=bands(v,w,gg);col=mix(col,vec3(1.),.24*smoothstep(.1,1.,s));col=mix(col,c4*.6,.40*smoothstep(-.1,-1.,s));g=gg;}
 else {float gg;col=bands(v,w,gg);g=gg;if(kind>3.5&&kind<4.5){col*=1.;col=mix(col,c4,smoothstep(.55,.75,fold));g=smoothstep(.2,.0,abs(fold-.42))*.9;}else col=mix(col,c4*.72,fold*.5);}
 /* gold catches the light as it moves; ink pools and thins; paper shows through */
 float sh=.5+.5*sin(q.x*9.+q.y*6.+n2(q*26.)*5.-t*.9);vec3 gd=mix(gold*.8,mix(gold,vec3(1.,.97,.82),.75),pow(sh,3.));col=mix(col,gd,clamp(g,0.,1.)*.95);
 float pool=n2(p*9.+seed)*.5+n2(p*23.)*.5;col*=.93+.13*pool;col=mix(col,vec3(1.),.05*smoothstep(.55,.9,n2(q*2.2+vec2(t*.06,-t*.04))));col+=(h2(floor(gl_FragCoord.xy)).x-.5)*.022;
 gl_FragColor=vec4(col,1.);}`;
  let gl, cv, U, tried;
  function start() {
    if (tried) return gl; tried = true; cv = document.createElement('canvas'); cv.width = 640; cv.height = 400; gl = cv.getContext('webgl', { alpha: false, antialias: false, preserveDrawingBuffer: true, powerPreference: 'low-power' }); if (!gl) return null; gl.getExtension('OES_standard_derivatives');
    const sh = (k, s) => { const x = gl.createShader(k); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) console.error('Marbled:', gl.getShaderInfoLog(x)); return x; }, p = gl.createProgram();
    gl.attachShader(p, sh(gl.VERTEX_SHADER, VS)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, '#extension GL_OES_standard_derivatives : enable\n' + FS)); gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) { gl = null; return null; } gl.useProgram(p);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW); gl.enableVertexAttribArray(0); gl.bindAttribLocation(p, 0, 'a'); gl.vertexAttribPointer(gl.getAttribLocation(p, 'a'), 2, gl.FLOAT, false, 0, 0); U = n => gl.getUniformLocation(p, n); const kept = {}; const u0 = U; U = n => kept[n] || (kept[n] = u0(n)); return gl;
  }
  const rgb = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16) / 255), order = ['peacock', 'curl', 'nonpareil', 'stone', 'bouquet', 'water', 'chevron', 'wave'], kind = { nonpareil: 0, curl: 1, peacock: 2, water: 3, stone: 4, wave: 5, chevron: 6, bouquet: 7 };
  const scenes = { peacock: { }, curl: { }, nonpareil: { }, stone: { }, bouquet: { }, water: { }, chevron: { }, wave: { } };
  /** Without WebGL: the same combs, drawn as bands. [how many waves, how deep, how pointed, slant] */
  const COMB = { peacock: [6, .16, 1, 0], curl: [2, .3, 0, .5], nonpareil: [9, .1, 1, 0], stone: [3, .2, 0, 1.1], bouquet: [5, .15, 1, 0], water: [1.4, .22, 0, .2], chevron: [4, .2, 2, 0], wave: [2.4, .16, 0, .8] };
  function plain(g, w, h, id, p, t) {
    const [n, d, sharp, slant] = COMB[id], N = 22; g.fillStyle = p[0]; g.fillRect(0, 0, w, h);
    for (let b = 0; b < N; b++) { g.fillStyle = b % 5 === 4 ? p[5] : p[(b * 3 + order.indexOf(id)) % 5]; g.beginPath(); g.moveTo(0, h); for (let i = 0; i <= 80; i++) { const u = i / 80, q = u * n * Math.PI + Math.sin(b * .9) * .5 + t * .05, v = sharp === 2 ? Math.abs((q / Math.PI) % 1 * 2 - 1) : sharp ? Math.abs(Math.sin(q)) : .5 + .5 * Math.sin(q * 2 + b * .35); g.lineTo(u * w, (b / N * 1.35 - .3 + v * d + u * slant * .3 + Math.sin(b * 1.7 + t * .1) * .012) * h); } g.lineTo(w, h); g.fill(); }
  }
  root.NexusStage.add('marble', { scenes, make(id, c, seed) {
    const p = c.marble; return { gl(g, to, t) {
      g.setTransform(1, 0, 0, 1, 0, 0); if (!start()) { plain(g, to.width, to.height, id, p, t); return; }
      const w = to.width, h = to.height; if (cv.width < w || cv.height < h) { cv.width = Math.max(cv.width, w); cv.height = Math.max(cv.height, h); } gl.viewport(0, 0, w, h); gl.enable(gl.SCISSOR_TEST); gl.scissor(0, 0, w, h);
      gl.uniform2f(U('res'), w, h); gl.uniform1f(U('t'), t); gl.uniform1f(U('seed'), 1 + (seed * 3.7 + order.indexOf(id) * 1.3) % 40); gl.uniform1f(U('kind'), kind[id]); ['c0', 'c1', 'c2', 'c3', 'c4', 'gold'].forEach((n, i) => gl.uniform3fv(U(n), rgb(p[i]))); gl.drawArrays(gl.TRIANGLES, 0, 3); g.drawImage(cv, 0, cv.height - h, w, h, 0, 0, w, h);
    } }; } });
})(globalThis);
