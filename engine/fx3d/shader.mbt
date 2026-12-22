///|
/// Default additive shader for soft sprites and ribbons. Sprite UVs span
/// [-1, 1]. Ribbons use a transverse coordinate and 2 + intensity.
pub let shader_wgsl : String =
  #|struct Uniforms { vp: mat4x4f };
  #|@group(0) @binding(0) var<uniform> u: Uniforms;
  #|struct In { @location(0) p:vec3f, @location(1) rgb:vec3f, @location(2) uv:vec2f };
  #|struct Out { @builtin(position) clip:vec4f, @location(0) color:vec3f, @location(1) uv:vec2f };
  #|@vertex fn vs_main(i:In) -> Out {return Out(u.vp*vec4f(i.p,1.),i.rgb,i.uv);}
  #|@fragment fn fs_main(i:Out) -> @location(0) vec4f {
  #| if(i.uv.y>1.) {
  #|   let s=i.uv.x;
  #|   let rim=exp(-abs(s-0.86)*48.);
  #|   let lines=0.22*exp(-abs(s-0.52)*70.)+0.12*exp(-abs(s-0.64)*90.);
  #|   let glow=0.5*exp(-abs(s-0.79)*5.6)*smoothstep(0.,0.28,s);
  #|   let shade=(i.uv.y-2.)*(1.-smoothstep(0.86,1.,s));
  #|   return vec4f(i.color+vec3f(rim*0.42),clamp(shade*(glow+rim+lines),0.,1.));
  #| }
  #| let d=length(i.uv);
  #| if(d>1.){discard;}
  #| return vec4f(i.color,exp(-d*d*5.)*(1.-smoothstep(0.65,1.,d)));
  #|}
