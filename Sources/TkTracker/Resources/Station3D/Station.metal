#include <metal_stdlib>
using namespace metal;
#if TRACE
#include <metal_raytracing>
using namespace raytracing;
#endif

// All lighting math is linear. Projected depth is orthographic in both maps.
struct Quad {
    packed_float3 p[4];
    packed_float4 chart;
    uchar4 paint, surface;
};
struct Frame {
    float4 right, up, eye, target;
    float4 sun, tangent, vertical, sunColor, sky, ground, exterior;
    float4 config;    // quality, inspection, light count, contact count
    float4 controls;  // bounce gain, exposure, bloom, shafts
    float4 room;      // time, architecture scale, light half-span, eastward extension offset
};
struct Light { float4 centre, energy, normal; };
struct Projected {
    float4 position [[position]];
    float3 world;
    float3 n [[flat]];
    float3 base [[flat]];
    float2 uv;
    float4 material [[flat]];
    uint flags [[flat]];
};
constexpr sampler linearClamp(coord::normalized, filter::linear, address::clamp_to_edge);
constexpr sampler chartFilter(coord::pixel, filter::linear, address::clamp_to_edge);
constexpr sampler checkDepth(coord::normalized, filter::linear, address::clamp_to_edge,
                             compare_func::less_equal);
constant ushort corners[6] = {0, 1, 2, 0, 2, 3};
constant float pi = 3.14159265;

float3 decode(float3 c) {
    return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
}
float3 encode(float3 c) {
    return select(1.055 * pow(max(0.0, c), 1.0 / 2.4) - 0.055, 12.92 * c, c <= 0.0031308);
}
float3 toLight(float3 p, constant Frame &f) {
    p.xy -= float2(f.room.w,1.26*f.room.y);
    return float3(dot(f.tangent.xyz,p) / f.room.z, dot(f.vertical.xyz,p) / f.room.z,
                  0.5 - dot(f.sun.xyz,p) / 10.0);
}
float2 texel(float2 clip) { return clip * float2(0.5,-0.5) + 0.5; }

// Motion IDs come from surfaces.py. Move a whole authored voxel at once.
// Shadows, visible faces and the reflection structure use identical positions.
float3 animateProp(device const Quad *faces, uint index, float3 p, float time) {
    uint kind = faces[index].surface.w >> 3;
    if (kind == 0 || time == 0 || kind == 9) return p;
    uint start = index - index % 6;
    float3 c = (float3(faces[start].p[0]) + float3(faces[start+1].p[2])) * 0.5;
    switch (kind) {
        case 1: { // Rain against the lit skyline, hidden behind the sill at wrap.
            float speed = 0.63 + 0.34 * sin(173.0*c.x);
            float y = 1.12 + 1.62*fract((c.y-1.12-time*speed)/1.62);
            p.y += y-c.y;
            p.x += (y-c.y)*0.14;
            break;
        }
        case 2: // Sleeping cat. Anchor the body to the seat.
            p.y += max(0.0,p.y-0.541)*sin(time*2.15)*0.047;
            break;
        case 3: case 19: {
            float heat = 0.16*sin(time*6.1+13.0*c.x)+0.085*sin(time*9.4-22.0*c.x);
            p.y += (p.y-(kind==19 ? 1.043 : 0.34))*heat;
            break;
        }
        case 4: {
            float phase = fract(time*0.62+c.x*2.19);
            p.y += 0.54+phase*0.57-c.y;
            p.x += 0.043*sin(phase*6.28+c.x);
            p = mix(float3(c.x,0.54+phase*0.57,c.z),p,1.0-smoothstep(0.72,1.0,phase));
            break;
        }
        case 5: // Stereo meter columns, including the peak lamps.
            p.y += (p.y-0.989)*(0.29*sin(5.2*time+c.x*14.0)+0.19*sin(8.7*time-c.x*8.0));
            break;
        case 6: // Both sailboats keep their own waterline and phase.
            p.y += 0.016*sin(time*1.6+(c.x < -0.3 ? 0.0 : 2.2));
            break;
        case 7: // Bend each flower along its height from the root.
            p.x += max(0.0,p.y-0.86)*0.041*sin(2.2*time+1.9*p.x);
            break;
        case 8:
            p.x += max(0.0,2.81-p.y)*0.036*sin(time*1.72+1.4*p.x);
            break;
        case 10: case 11: {
            float r = time * (kind==10 ? 0.10472 : 0.008727);
            float2 v = p.xy - float2(0,2.2);
            p.xy = float2(0,2.2) + float2(v.x*cos(r)+v.y*sin(r),v.y*cos(r)-v.x*sin(r));
            break;
        }
        case 12:
            p.x += (p.y-0.355)*0.044*sin(time*1.82+0.9*p.y);
            break;
        case 13:
            p.x += (2.79-p.y)*0.056*sin(time*1.75);
            break;
        case 14: { // Wisps rise and vanish above the mug.
            float phase = fract(time*0.38 + (c.y-0.7)/0.22);
            float3 at = float3(c.x+0.027*sin(6.28*phase),0.70+0.24*phase,c.z);
            p = at+(p-c)*sin(pi*phase);
            break;
        }
        case 15: // The shoal stays together. The same displacement applies to every fin.
            p.x += 0.187*sin(time*0.68);
            p.y += 0.038*sin(time*1.41);
            break;
        case 16: { // Keep the bubbles in the tank as they appear and burst.
            float t=fract(time*0.63+17.0*c.x+4.0*c.y);
            p=c+(p-c)*smoothstep(0.0,0.14,t)*(1.0-smoothstep(0.82,1.0,t));
            p.xy+=float2(0.012*sin(t*7.0+c.x),0.28*t);
            break;
        }
        case 17: { // The two solar arrays share the satellite's central pivot.
            float a=0.084*sin(time*0.51);
            float2 center=float2(1.01,2.095), v=p.xy-center;
            p.xy=center+float2(v.x*cos(a)-v.y*sin(a),v.x*sin(a)+v.y*cos(a));
            p.xy+=float2(0.32*sin(time*0.32),0.061*sin(time*0.65));
            break;
        }
        case 18: { // Hot loaf on the bakery counter.
            float t=fract((c.y-1.319)/0.28+time*0.53);
            float3 at=float3(c.x+0.034*sin(6.28*t),1.319+0.28*t,c.z);
            p=at+(p-c)*sin(pi*t);
            break;
        }
        case 20: { // Only the real windmill turns. Its painted study stays still.
            float2 center=float2(-0.752,1.995), v=p.xy-center;
            float a=-time*0.3926991;
            p.xy=center+float2(v.x*cos(a)-v.y*sin(a),v.x*sin(a)+v.y*cos(a));
            break;
        }
        case 21: { // Keep the snowfall between the two rails of the shoji.
            float fall=0.185+0.085*sin(c.x*54.03);
            float phase=fract((c.y-0.525)/2.036-time*fall*0.49116);
            float3 offset=float3(0.037*sin(2.4*c.x+phase*12.566),0.525+phase*2.036-c.y,0);
            p=c+(p-c)*smoothstep(0.0,0.038,min(phase,1.0-phase))+offset;
            break;
        }
        case 22: { // Rotate both pages around one spine.
            float2 center=float2(-1.57,1.71), v=p.xy-center;
            float a=0.052*sin(time*1.12);
            p.xy=center+float2(v.x*cos(a)-v.y*sin(a),v.x*sin(a)+v.y*cos(a));
            p.y+=0.069*sin(time*1.76);
            break;
        }
        case 23: {
            float phase=fract(0.42*time+7.82*c.x+13.41*c.y);
            p=c+(p-c)*sin(pi*phase);
            p.xy+=float2(0.028*sin(phase*6.28),0.132*(phase-0.5));
            break;
        }
    }
    return p;
}

vertex float4 shadowVertex(uint id [[vertex_id]], constant Frame &f [[buffer(0)]],
                           device const Quad *faces [[buffer(1)]], device const uint *refs [[buffer(2)]],
                           device const float4x4 *poses [[buffer(3)]]) {
    uint ref = refs[id / 6];
    device const Quad &q = faces[ref & 0xfffff];
    if (q.surface.w & 1) return float4(3,3,3,1); // scenery behind the window
    float3 p = (poses[ref >> 20] * float4(animateProp(faces,ref & 0xfffff,float3(q.p[corners[id % 6]]),f.room.x),1)).xyz;
    return float4(toLight(p,f),1);
}

vertex Projected sceneVertex(uint id [[vertex_id]], constant Frame &f [[buffer(0)]],
                              device const Quad *faces [[buffer(1)]], device const uint *refs [[buffer(2)]],
                              device const float4x4 *poses [[buffer(3)]]) {
    uint ref = refs[id / 6];
    device const Quad &q = faces[ref & 0xfffff];
    float4x4 m = poses[ref >> 20];
    ushort i = corners[id % 6];
    Projected v;
    v.world = (m * float4(animateProp(faces,ref & 0xfffff,float3(q.p[i]),f.room.x),1)).xyz;
    float3 d = v.world - f.target.xyz;
    v.position = float4(dot(d,f.right.xyz) * f.right.w, dot(d,f.up.xyz) * f.up.w,
                        0.5 - dot(d,f.eye.xyz) / 24.0, 1.0);
    float3 a = q.p[0], b = q.p[1], h = q.p[3];
    if ((q.surface.w >> 3)==22 && f.room.x>0) {
        a=animateProp(faces,ref & 0xfffff,a,f.room.x);
        b=animateProp(faces,ref & 0xfffff,b,f.room.x);
        h=animateProp(faces,ref & 0xfffff,h,f.room.x);
    }
    v.n = normalize(cross((m*float4(b-a,0)).xyz, (m*float4(h-a,0)).xyz));
    v.base = decode(float3(q.paint.rgb)/255.0);
    float4 uv = q.chart;
    v.uv = float2((i==0 || i==3) ? uv.x : uv.z, i<2 ? uv.y : uv.w);
    v.material = float4(float2(q.surface.xy)/255.0, float(q.surface.z), float(q.paint.a)/32.0);
    v.flags = q.surface.w;
    if (f.room.w > 0 && (ref >> 20) == 1) v.flags |= 256;
    if ((q.surface.w >> 3) == 9 && f.room.x > 0) {
        float phase = floor(float(q.p[0].x)*4.0);
        v.material.w *= 0.91 + 0.28*sin(f.room.x*1.72 + phase*4.3);
    }
    return v;
}

// Blocker search uses light-space metres. A fixed disk prevents moving noise
// on short sessions where there may never be another frame to accumulate.
constant float2 disk[] = {
    {0.146,0.135},{-0.31,0.025},{0.28,-0.32},{-0.09,0.47},
    {-0.30,-0.46},{0.56,0.21},{-0.63,0.24},{0.30,-0.64},
    {0.18,0.74},{-0.66,-0.42},{0.79,-0.19},{-0.52,0.72},
    {-0.16,-0.88},{0.77,0.53},{-0.95,-0.06},{0.68,-0.73}
};

float shade(float3 p, float3 n, constant Frame &f, depth2d<float> depth) {
    float scale = 1.0 / depth.get_width();
    float3 q = toLight(p + n * (scale * f.room.z * 2.2), f);
    float2 uv = texel(q.xy);
    float z = q.z - 0.00024;
    if (f.config.x == 0) return depth.sample_compare(checkDepth,uv,z);
    float distance = 0.0, count = 0;
    for (int i=0; i<8; ++i) {
        float blocker = depth.sample(linearClamp,uv + disk[i] * 0.005);
        if (blocker < z) { distance += z - blocker; count += 1; }
    }
    float radius = scale * 1.18 + min(0.013, f.sun.w * distance * 1.235 / max(1.0,count));
    float result = 0;
    int samples = f.config.x > 1 ? 16 : 10;
    // Paired samples keep the centroid near the true contact point.
    for (int i=0; i<samples; ++i) {
        float2 tap = disk[i] * radius;
        float3 delta = (f.tangent.xyz * tap.x - f.vertical.xyz * tap.y) * (2.0*f.room.z);
        float dz = dot(delta,n) / max(0.22, dot(n,f.sun.xyz)) * 0.1;
        result += depth.sample_compare(checkDepth,uv + tap,z + dz);
    }
    return result / float(samples);
}

float pow5(float t) { float s=t*t; return s*s*t; }
float3 fresnel(float3 f0, float c) { return f0 + (1.0-f0) * pow5(1.0-saturate(c)); }
float3 brdf(float3 n, float3 v, float3 l, float3 base, float metal, float r, float width) {
    float nv = max(dot(n,v),0.002), nl = saturate(dot(n,l));
    float3 h = normalize(v+l);
    float nh = saturate(dot(n,h)), vh = saturate(dot(v,h));
    float a = min(1.0, r*r + width);
    float aa = a*a;
    float denominator = nh*nh*(aa-1.0)+1.0;
    float D = aa / max(0.00001,pi*denominator*denominator);
    float V = 0.5 / max(0.0001,nl*sqrt(nv*nv*(1.0-aa)+aa) + nv*sqrt(nl*nl*(1.0-aa)+aa));
    float3 F = fresnel(mix(float3(0.04),base,metal),vh);
    return nl * ((1.0-F)*base*(1.0-metal)/pi + F*D*V);
}

float3 skyReflection(float3 p, float3 r, float rough, constant Frame &f) {
    float3 hemisphere = mix(f.ground.xyz, f.sky.xyz, saturate(0.52 + r.y*0.52));
    p /= f.room.y;
    float d = (-1.84 - p.z)/min(-0.002,r.z);
    float2 window = p.xy + r.xy*d;
    float blur = 0.07 + rough*rough * max(0.1,d);
    float mask = 1.0-smoothstep(-blur,blur,max(abs(window.x)-f.tangent.w,abs(window.y-1.79)-0.93));
    mask *= smoothstep(0.02,0.15,-r.z);
    float3 light = mix(f.exterior.xyz, f.sunColor.xyz,0.32);
    return hemisphere * 0.65 + mask * light * (1.0-0.7*rough);
}

#if TRACE
// The same face stream feeds both the raster draws and the acceleration
// structure. Six vertices per face, two triangles with the same paint.
kernel void rayVertices(uint id [[thread_position_in_grid]], device const Quad *faces [[buffer(0)]],
                        device const uint *refs [[buffer(1)]], device const float4x4 *poses [[buffer(2)]],
                        device packed_float3 *positions [[buffer(3)]], constant float &clock [[buffer(4)]]) {
    uint ref = refs[id/6];
    device const Quad &q = faces[ref & 0xfffff];
    positions[id] = (poses[ref>>20] * float4(animateProp(faces,ref & 0xfffff,float3(q.p[corners[id%6]]),clock),1)).xyz;
}
float3 reflected(float3 p, float3 n, float3 dir, float3 sky, constant Frame &f,
                 primitive_acceleration_structure geometry, device const Quad *faces, device const uint *refs) {
    ray query(p + n*0.0025,dir,0.002,9.0);
    intersector<triangle_data> tracer;
    tracer.assume_geometry_type(geometry_type::triangle);
    tracer.force_opacity(forced_opacity::opaque);
    auto hit = tracer.intersect(query,geometry);
    if (hit.type == intersection_type::none) return sky;
    device const Quad &surface = faces[refs[hit.primitive_id / 2] & 0xfffff];
    float3 base = decode(float3(surface.paint.rgb)/255.0);
    float power = float(surface.paint.a)/32.0;
    return base * (surface.surface.z == 13 ? f.exterior.xyz * (0.32+power)
                                              : f.sky.xyz * 0.85 + power * 1.8);
}
#endif

// Small world-space visibility footprints for the movable furniture and
// articulated feet. No screen-edge holes, temporal cache or per-pixel list.
struct Contact { float4 position [[position]]; float2 local; float strength; };
vertex Contact contactVertex(uint i [[vertex_id]], uint j [[instance_id]],
                              device const float4 *shapes [[buffer(0)]]) {
    float4 shape=shapes[j];
    float2 xy=float2((i==1 || i==2 || i==4)?1:-1,(i==0 || i==1 || i==3)?-1:1);
    Contact v;
    v.position=float4((shape.xy + shape.z * xy) / float2(3.0,-2.05),0,1);
    v.local=xy;
    v.strength=shape.w;
    return v;
}
fragment half contactFragment(Contact v [[stage_in]]) {
    float d=saturate(dot(v.local,v.local));
    return half(1.0-v.strength*(1.0-d)*(1.0-d)*(1.0-d));
}

// First-order diffuse transport sampled in room coordinates. The half-voxel
// clamp keeps trilinear filtering inside each slab, even at the open edges.
float4 lightField(texture3d<float> volume, float3 p, float3 n) {
    float3 cell = (p-float3(-2.275,0.13,-0.91))/0.35;
    float3 uv = (clamp(cell,0.0,float3(13,5,8))+0.5)/float3(14,6,36);
    float4 value = volume.sample(linearClamp,uv);
    for (int i=0;i<3;i++) {
        uv.z+=0.25;
        float4 slope=(volume.sample(linearClamp,uv)*255.0-128.0)/240.0;
        value += slope*n[i];
    }
    return saturate(value);
}

[[early_fragment_tests]]
fragment half4 illuminate(Projected v [[stage_in]], constant Frame &f [[buffer(0)]],
                          device const Light *lights [[buffer(1)]], texture2d<float> footprint [[texture(2)]],
                          texture3d<float> volume [[texture(3)]], texture2d<float> wing [[texture(4)]],
                          depth2d<float> shadow [[texture(0)]], texture2d<float> atlas [[texture(1)]]
#if TRACE
                          , primitive_acceleration_structure geometry [[buffer(3)]],
                          device const Quad *faces [[buffer(4)]], device const uint *refs [[buffer(5)]]
#endif
                          ) {
    float3 p=v.world, n=v.n, eye=f.eye.xyz, sun=f.sun.xyz, base=v.base;
    float rough=v.material.x, metal=v.material.y, strength=v.material.w;
    int family=int(v.material.z);
    bool actor=(v.flags & 2)!=0, floorboard=(v.flags & 4)!=0;
    bool scenery=family==13;
    bool glass=family==10;
    bool mobile = v.uv.x == 0;
    float4 bake = mobile ? lightField(volume,p/f.room.y,n)
                         : (v.flags & 256) ? wing.sample(chartFilter,v.uv*1024.0)
                                           : atlas.sample(chartFilter,v.uv*1024.0);
    if (mobile) bake.a = mix(1.0,bake.a,0.78);
    float visibility = bake.a;
    float nv = saturate(dot(n,eye));
    float directSun = dot(n,sun)>0 && !scenery && f.sunColor.w>0 ? shade(p,n,f,shadow) : 1.0;
    float contact = floorboard ? footprint.sample(linearClamp, p.xz / float2(6.0,4.1)+0.5).r : 1.0;
    visibility *= contact;
    if (family==1 || family==2) {
        // World-locked, band-limited grain. Preserve authored plank ends.
        float grain = p.z + p.y + 0.013*sin(p.x*7.0 + p.z*4.0);
        float micro = sin(grain*234.0 + sin(grain*82.0))*saturate(1.0-fwidth(grain)*81.0);
        base *= 1.0 + micro*0.042;
        rough += micro*0.031;
    }
    float3 direct = brdf(n,eye,sun,base,metal,rough,0.012) * f.sunColor.rgb * directSun;
    // A projected ripple pattern on sunlit surfaces behind the reef window.
    // Stationary in light space when animation is paused. The actual shadow
    // test masks it at silhouettes and under desks.
    if (f.vertical.w>0 && !scenery && (v.flags & 256)==0 && p.y < 2.71*f.room.y) {
        float2 uv=toLight(p,f).xy*f.room.z*7.1;
        float t=f.room.x;
        float wave=sin(uv.x+0.62*sin(uv.y+t*0.76)+t*0.42)
                  +0.77*sin(uv.y+0.91*cos(uv.x*0.73-t*0.53));
        float ribbon=1.0-smoothstep(0.025,0.23+fwidth(wave),abs(wave));
        direct*=1.0+ribbon*float3(0.13,0.35,0.48)*(actor ? 0.22 : 1.0);
    }
    float3 front = normalize(float3(0.78,1.15,0.97));
    float3 fill = brdf(n,eye,front,base,metal,rough,0.22)*f.sky.rgb;
    direct += fill * (actor ? 2.3 : 0.93) * contact;
    float3 irradiance = mix(f.ground.rgb,f.sky.rgb,saturate(0.51+0.49*n.y));
    float3 bounce = bake.rgb * (0.56*f.sky.rgb+0.27*f.exterior.rgb);
    float3 indirect = base * (1.0-metal) * (irradiance*visibility * (actor ? 1.0 : 0.83) + bounce * f.controls.x * 1.3);
    float3 emission=base*strength;
    if (family==14) emission *= 2.8 * f.ground.w;
    uint motion = (v.flags >> 3) & 31;
    if (motion==3 || motion==19) emission *= 1.0+0.095*sin(f.room.x*6.1)+0.045*sin(f.room.x*12.7);
    if (family==15) emission *= 1.75;
    float complexity=0;
    for (int i=0;i<int(f.config.z);++i) {
        Light lamp=lights[i];
        float3 delta=lamp.centre.xyz-p;
        float dd=dot(delta,delta);
        float edge=dd/(lamp.centre.w*lamp.centre.w);
        if (edge>=1.0) continue;
        float3 l=delta*rsqrt(max(dd,0.0001));
        float window=saturate(1.0-edge*edge);
        float radius=lamp.energy.w;
        float falloff=window*window/(dd+radius*radius);
        if (dot(lamp.normal.xyz,lamp.normal.xyz)>0.5)
            falloff *= saturate(-dot(lamp.normal.xyz,l)*1.25);
        float3 energy=lamp.energy.xyz*falloff;
        direct += brdf(n,eye,l,base,metal,rough,0.16)*energy;
        if (family==7 || family==5) direct += base*energy*saturate(0.25-abs(dot(n,l)))*0.08;
        complexity += 1;
    }
    // Backlit leaf transmission and fabric sheen stay on the voxel silhouette.
    if (family==5) direct += base*f.sunColor.rgb*0.092*saturate(-dot(n,sun));
    if (family==6 || family==8) indirect += sqrt(base)*f.sky.xyz*pow5(1.0-nv)*0.25;
    if (actor) indirect += base*float3(0.105,0.085,0.10);
    float3 reflectionDir=reflect(-eye,n);
    float3 env=skyReflection(p,reflectionDir,rough,f);
    float rayCount=0;
#if TRACE
    if ((metal>0.5 || glass || (floorboard && rough<0.6) || family==4) && !scenery) {
        float3 right=normalize(cross(reflectionDir,abs(reflectionDir.y)>0.9 ? float3(1,0,0) : float3(0,1,0)));
        float3 up=cross(reflectionDir,right);
        int count=f.config.x>2 ? 5 : 1;
        float3 sum=0;
        for (int s=0; s<count; ++s) {
            float2 t = s==0 ? float2(0) : disk[s]*rough*rough*0.8;
            float3 r=normalize(reflectionDir+right*t.x+up*t.y);
            sum += reflected(p,n,r,env,f,geometry,faces,refs);
        }
        env=mix(env,sum/float(count),saturate(1.1-1.16*rough));
        rayCount=float(count);
    }
#endif
    float3 F=fresnel(mix(float3(glass ? 0.055 : 0.04),base,metal),nv);
    float3 specular=env * F * (1.0-rough*0.80) * visibility;
    // The diorama is open on two sides. The large sky lobe is occluded
    // under furniture and never substitutes for the finish's own color.
    if (metal < 0.5 && !glass) specular *= actor ? 0.50 : 0.56;
    if (family==2 || family==4) specular*=1.06;
    if (scenery) {
        direct=indirect=specular=0;
        emission=base * (0.34+strength)*f.exterior.rgb;
        if (f.exterior.w==2) {
            float luma=dot(emission,float3(0.2126,0.7152,0.0722));
            emission=mix(emission,luma*float3(0.82,0.97,1.22),0.68);
        }
    }
    float3 color=direct+indirect+emission+specular;
    // Integrate in-scattering only inside the open room. Fixed taps use the
    // same light-space occluders as surfaces, including moving characters.
    float3 mist=0;
    if (f.controls.w>0 && f.config.x>0) {
        float span=min((2.944*f.room.y-p.y)/eye.y, (1.96*f.room.y-p.z)/eye.z);
        span=clamp(min(span,(2.96*f.room.y-p.x)/eye.x),0.0,4.0);
        int count=f.config.x>2 ? 34 : (f.config.x>1 ? 24 : 16);
        float stepSize=span/float(count);
        float lit=0;
        for (int i=0;i<count;++i) {
            float3 q=p+eye*((float(i)+0.5)*stepSize);
            float3 st=toLight(q,f);
            float transmission=shadow.sample_compare(checkDepth,texel(st.xy),st.z-0.0005);
            q /= f.room.y;
            float travel=(q.z+1.84)/-sun.z;
            float2 portal=q.xy + travel*sun.xy;
            float opening=saturate((f.tangent.w-abs(portal.x))*10.0)*saturate((0.93-abs(portal.y-1.79))*9.0);
            lit+=transmission*opening;
        }
        mist = (actor ? 0.38 : 1.0) * f.sunColor.rgb * f.sky.w * lit * stepSize * 0.023;
        color += mist;
    }
    int mode=int(f.config.y);
    switch (mode) {
        case 1: color=base; break;
        case 2: color=n*0.5+0.5; break;
        case 3: color=rough; break;
        case 4: color=metal; break;
        case 5: color=0.46+0.42*cos(float(family)*2.39996+float3(0,2.1,4.2)); break;
        case 6: color=direct; break;
        case 7: color=indirect; break;
        case 8: color=visibility; break;
        case 9: color=directSun*saturate(dot(n,sun)); break;
        case 11: color=emission; break;
        case 12: color=specular; break;
        case 13: color=saturate(0.5-dot(p-f.target.xyz,f.eye.xyz)/8.2); break;
        case 14: color=mix(float3(0.01,0.08,0.3),float3(1,0.42,0.03),complexity/4.0); break;
        case 15: color=mist*7.0; break;
        case 17: color=float3(rayCount/5.0,rayCount>0?0.35:0.0,0); break;
    }
    return half4(half3(clamp(color,0.0,32.0)),1);
}

vertex float4 fullScreen(uint i [[vertex_id]]) {
    return float4(i==1 ? 3.0 : -1.0, i==2 ? 3.0 : -1.0, 0,1);
}

kernel void brightPass(texture2d<half,access::sample> input [[texture(0)]],
                       texture2d<half,access::write> blurred [[texture(1)]], uint2 id [[thread_position_in_grid]]) {
    float2 uv=(float2(id)+0.5)/float2(blurred.get_width(),blurred.get_height());
    float2 d=1.0/float2(input.get_width(),input.get_height());
    half3 glow=0;
    for (int i=0;i<4;i++) {
        float2 offset=float2((i&1)?1:-1,(i&2)?1:-1);
        half3 c=input.sample(linearClamp,uv+d*offset).rgb;
        half peak=max(c.x,max(c.y,c.z));
        glow+=c*smoothstep(0.82h,1.95h,peak);
    }
    blurred.write(half4(glow*0.25h,1),id);
}

kernel void diffuseGlow(texture2d<half,access::sample> input [[texture(0)]],
                        texture2d<half,access::write> output [[texture(1)]],
                        constant float2 &axis [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
    float2 uv=(float2(id)+0.5)/float2(input.get_width(),input.get_height());
    half4 glow=input.sample(linearClamp,uv)*0.20h;
    for (int i=0; i<3; ++i) {
        float2 d = axis * (1.38+2.0*i);
        half w = i==0 ? 0.245h : (i==1 ? 0.12h : 0.035h);
        glow += (input.sample(linearClamp,uv+d)+input.sample(linearClamp,uv-d))*w;
    }
    output.write(glow,id);
}

// Neutral shoulder keyed on the brightest component. Preserves hue through
// the roll-off and gradually restores white for very bright lamp filaments.
float3 display(float3 x) {
    float peak=max(x.r,max(x.g,x.b));
    const float start=0.56;
    if (peak<=start) return x;
    float t=peak-start;
    float compressed=start+(1.0-start)*t/(t+1.0-start);
    float3 c=x*(compressed/peak);
    return mix(c,float3(compressed),0.44*(1.0-exp(-0.49*(peak-compressed))));
}

fragment half4 composite(float4 pos [[position]], texture2d<half> color [[texture(0)]],
                         texture2d<half> bright [[texture(1)]], depth2d<float> depth [[texture(2)]],
                         constant Frame &f [[buffer(0)]]) {
    uint2 xy=uint2(pos.xy);
    float2 uv=pos.xy/float2(color.get_width(),color.get_height());
    float4 point=float4(color.read(xy));
    int mode=int(f.config.y);
    if (mode==10) return half4(half3(1-depth.sample(linearClamp,uv)),1);
    bool beauty = mode==0;
    float3 matte=float3(0.065,0.095,0.144);
    float3 c = point.rgb / max(point.a,0.01);
    if (beauty && f.controls.z>0) c += float3(bright.sample(linearClamp,uv).rgb)*0.109;
    if (mode==16) {
        float l=dot(c,float3(0.2126,0.7152,0.0722))*f.controls.y;
        c=l>1.0 ? float3(1,0.18,0.02) : (l<0.015 ? float3(0.03,0.19,1) : float3(l));
    }
    if (beauty || mode==6 || mode==7 || mode==11 || mode==12)
        c=display(c*f.controls.y);
    return half4(half3(mix(matte,encode(saturate(c)),point.a)),1);
}
