///|
/// Shared noise for cloud strata, pitted stone, burnished metal and grain.
let grain : String =
  #|fn hash(p: vec2f) -> f32 {
  #| var a = fract(vec3f(p.xyx) * vec3f(0.1031,0.1030,0.0973));
  #| a += dot(a,a.yzx+33.33);
  #| return fract((a.x+a.y)*a.z);
  #|}
  #|fn noise(p: vec2f) -> f32 {
  #| let i=floor(p); let f=fract(p); let b=f*f*(3.-2.*f);
  #| return mix(mix(hash(i),hash(i+vec2f(1,0)),b.x),mix(hash(i+vec2f(0,1)),hash(i+1.),b.x),b.y);
  #|}
  #|fn fbm(p: vec2f) -> f32 {
  #| let q=mat2x2f(1.62,1.25,-1.25,1.62);
  #| return noise(p)*0.53 + noise(q*p)*0.27 + noise(q*q*p)*0.13 + noise(q*q*q*p)*0.07;
  #|}
  #|const sun=vec3f(0.26,0.176,-0.95);
  #|const mist=vec3f(0.91,0.72,0.49);

///|
let firmament : String =
  #|struct Sky { vp:mat4x4f, horizon:vec4f, zenith:vec4f, ground:vec4f, sun:vec4f, light:vec4f, cloud:vec4f };
  #|@group(0) @binding(0) var<uniform> u: Sky;
  #|struct In { @location(0) p:vec3f, @location(1) normal:vec3f, @location(2) uv:vec2f };
  #|struct Out { @builtin(position) p:vec4f, @location(0) d:vec3f };
  #|@vertex fn vs_main(i:In) -> Out {
  #| let clip=u.vp*vec4f(i.p,1.);
  #| return Out(vec4f(clip.xy,0.,clip.w),i.p);
  #|}
  #|struct Frag { @location(0) color:vec4f, @builtin(frag_depth) depth:f32 }
  #|@fragment fn fs_main(i:Out) -> Frag {
  #| let d=normalize(i.d);
  #| let p=d.xz / max(0.09,d.y+0.13);
  #| let band=fbm(2.*p+fbm(3.*p)*0.72);
  #| let cloud=smoothstep(0.27,0.74,band)*smoothstep(0.0,0.22,d.y);
  #| let r=distance(d,normalize(sun));
  #| var c=mix(mist,vec3f(0.036,0.14,0.2),smoothstep(-0.01,0.42,d.y+cloud*0.15));
  #| c+=vec3f(1.,0.53,0.18)*exp(-r*5.)*(1.22-0.82*cloud);
  #| c+=vec3f(1.,0.68,0.3)*exp(-abs(r-0.084)*74.)*1.65;
  #| let disk=vec3f(0.10,0.115,0.16)+vec3f(0.24,0.099,0.04)*pow(min(r/0.084,1.),5.);
  #| c=mix(disk,c,smoothstep(0.079,0.082,r));
  #| c=mix(c,mist*1.19,cloud*0.34)+vec3f((hash(i.p.xy)-0.5)*0.026);
  #| return Frag(vec4f(c,1.),0.99999994);
  #|}

///|
let chancel : String =
  #|struct Instance { model:mat4x4f, color:vec4f };
  #|struct Uniforms {
  #| vp:mat4x4f, sentinel:vec4f, eye:vec4f, player:vec4f, count:vec4f, instances:array<Instance,256>
  #|};
  #|@group(0) @binding(0) var<uniform> u: Uniforms;
  #|struct In { @location(0) p:vec3f, @location(1) n:vec3f, @location(2) uv:vec2f };
  #|struct Out {
  #| @builtin(position) clip:vec4f, @location(0) pos:vec3f, @location(1) n:vec3f,
  #| @location(2) color:vec3f, @location(3) kind:f32
  #|};
  #|@vertex fn vs_main(i:In,@builtin(instance_index) id:u32) -> Out {
  #| let inst=u.instances[id];
  #| let m=inst.model;
  #| var p=(m*vec4f(i.p,1.)).xyz;
  #| let kind=i.uv.y;
  #| let time=u.player.z;
  #| if(kind==5.) {
  #|   let k=max(0.,1.55-i.p.y);
  #|   p.x+=k*(0.045*sin(6.*i.p.y+3.*time)+0.092);
  #|   p.z+=k*0.039*sin(i.p.x*9.+time*4.+i.p.y*4.);
  #| }
  #| if(kind==6.) {p.x+=0.095*clamp(p.y,0.,1.)*sin(p.x*1.1+time*2.6+p.z);}
  #| if(kind==7.) {
  #|   let h=max(p.y-1.6,0.);
  #|   p.x+=h*(0.16+sin(p.z*14.+time*7.)*0.16);
  #|   p.y+=h*sin(time*9.+p.x*17.)*0.28;
  #| }
  #| let normal=normalize(cross(m[1].xyz,m[2].xyz)*i.n.x+cross(m[2].xyz,m[0].xyz)*i.n.y+cross(m[0].xyz,m[1].xyz)*i.n.z);
  #| let h=u32(i.uv.x);
  #| let tint=vec3f(f32(h>>16u),f32((h>>8u)&255u),f32(h&255u))/255.;
  #| return Out(u.vp*vec4f(p,1.),p,normal,tint*inst.color.rgb,kind);
  #|}
  #|fn shade(p:vec2f) -> f32 {
  #| let d=p+vec2f(0.245,-0.97)*clamp(dot(p,vec2f(-0.245,0.97)),0.,2.1);
  #| return 0.66*exp(-dot(p,p)*2.4)+0.56*exp(-dot(d,d)*7.);
  #|}
  #|fn paving(p:vec2f,view:vec3f) -> vec3f {
  #| let r=length(p);
  #| let warp=noise(p*6.)*0.024+noise(p*22.)*0.013;
  #| let y=p.y*0.95;
  #| let grid=vec2f(p.x*0.58+hash(vec2f(floor(y),32.)),y)+warp;
  #| let f=abs(fract(grid)-0.5);
  #| let edge=min((0.5-f.x)*1.65,0.5-f.y);
  #| let rock=hash(floor(grid));
  #| let grit=fbm(p*2.6)+0.17*noise(p*52.);
  #| var c=mix(vec3f(0.122,0.135,0.16),vec3f(0.47,0.465,0.46),grit*0.69+rock*0.32);
  #| let pool=fbm(p*0.48);
  #| c*=0.52+0.5*smoothstep(0.002,0.026,edge);
  #| c+=0.06*smoothstep(0.025,0.031,edge)*(1.-smoothstep(0.031,0.054,edge));
  #| let a=atan2(p.x,p.y);
  #| let line=min(min(abs(r-11.95),abs(r-11.74)),min(abs(r-6.25),min(abs(r-5.9),abs(r-2.1))));
  #| let glyph=abs(r-6.07-0.132*cos(48.*a));
  #| let inlay=1.-smoothstep(0.014,0.032,min(line,glyph)+warp*0.33);
  #| c=mix(c,vec3f(0.85,0.58,0.247),inlay*(0.38+grit*0.65));
  #| let shadow=shade(p-u.player.xy)+shade((p-u.sentinel.xy/u.sentinel.z)*0.67);
  #| let reflected=normalize(vec3f(-sun.x,sun.y,-sun.z));
  #| let flash=pow(max(0.,dot(view,reflected)),19.);
  #| c*=0.52+0.6*pool;
  #| c+=vec3f(1.,0.62,0.27)*flash*(0.17+smoothstep(0.46,0.75,pool+grit*0.27)*grit*0.76);
  #| c*=1.-min(0.86,shadow);
  #| return c;
  #|}
  #|@fragment fn fs_main(i:Out) -> @location(0) vec4f {
  #| let n=normalize(i.n);
  #| let p=i.pos;
  #| let ray=u.eye.xyz-p;
  #| let d=length(ray);
  #| // Fade the railing, foliage and braziers where the boom crosses the rim.
  #| if(length(p.xz)>12.27 && d<3.65 && hash(i.clip.xy)>smoothstep(2.77,3.65,d)){discard;}
  #| let view=ray/d;
  #| let facing=max(0.,dot(n,sun));
  #| let rim=pow(1.-abs(clamp(dot(view,n),-1.,1.)),3.);
  #| let detail=noise((p.xz+vec2f(p.y*0.57,p.y))*38.);
  #| let base=i.color;
  #| let ambient=vec3f(0.32,0.41,0.54)*(0.83+0.3*n.y);
  #| let key=vec3f(1.,0.722,0.41);
  #| var c=base*(ambient+key*facing*1.23)*(0.82+detail*0.32);
  #| if(i.kind==0.) {
  #|   c*=0.59+0.42*fbm((p.xz+p.y)*0.86);
  #| } else if(i.kind==1.) {
  #|   c=base*1.31;
  #| } else if(i.kind==2.) {
  #|   let spec=pow(max(0.,dot(normalize(view+sun),n)),28.);
  #|   c+=key*(spec+rim*0.56)+base*0.27*smoothstep(0.05,0.21,reflect(-view,n).y);
  #| } else if(i.kind==4.) {
  #|   c=paving(p.xz,view);
  #| } else if(i.kind==6.) {
  #|   c=base*(0.58+0.59*abs(n.y)+0.28*detail);
  #| } else if(i.kind==7.) {
  #|   c=mix(vec3f(1.,1.,0.64),vec3f(1.,0.23,0.034),smoothstep(1.68,2.53,p.y));
  #| } else {
  #|   c+=key*rim*0.24;
  #|   c+=base*0.21;
  #| }
  #| let back=pow(max(0.,dot(-view,sun)),9.);
  #| let veil=mix(vec3f(0.44,0.53,0.61),mist,0.2+0.71*back);
  #| let fog=1.-exp(-max(0.,d-7.)*(0.018+0.022*exp(-max(0.,p.y)*0.48)));
  #| c=mix(c,veil,fog)+key*back*fog*0.23;
  #| c+=vec3f(1.,0.4,0.09)*exp(-abs(length(p.xz)-13.1)*1.2)*max(0.,cos(12.*atan2(p.x,p.z)))*0.22;
  #| return vec4f(c+(hash(i.clip.xy)-0.5)*0.021,1.);
  #|}
