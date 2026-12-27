/// Source is local and compiled by Metal at launch. No Xcode shader tools or external assets are required.
enum Shaders {
    static let metal = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex { float4 position, normal, color; };
    struct Params {
        float4 right, up, back, focus;
        float4 lightRight, lightUp, lightBack, plane;
        float4 room, screen, settings;
    };
    struct Out {
        float4 pos [[position]];
        float3 point;
        float3 normal;
        float4 tint;
    };
    float4 shadowClip(float3 p, constant Params& u) {
        return float4(dot(p,u.lightRight.xyz)*u.lightRight.w,
                      dot(p,u.lightUp.xyz)*u.lightRight.w,
                      0.5 - 0.47*dot(p,u.lightBack.xyz)*u.lightRight.w, 1.0);
    }
    vertex Out fromSun(uint id [[vertex_id]], device const Vertex *v [[buffer(0)]], constant Params& u [[buffer(1)]]) {
        Out o;
        o.point = v[id].position.xyz;
        o.pos = shadowClip(o.point, u);
        o.normal = v[id].normal.xyz;
        o.tint = v[id].color;
        return o;
    }
    fragment void cast(Out in [[stage_in]], constant Params& u [[buffer(1)]]) {
        if (dot(float4(in.point, 1),u.plane)>0.0) discard_fragment();
    }
    vertex Out projectVertex(uint id [[vertex_id]], device const Vertex *v [[buffer(0)]], constant Params& u [[buffer(1)]]) {
        Out o;
        o.point = v[id].position.xyz;
        float3 q = o.point - u.focus.xyz;
        float z = dot(q,u.back.xyz);
        float w = 1.0 - z*u.back.w;
        float depth = u.back.w > 0 ? 1.0001*(w - 0.012) : 0.5 - 0.48*z/u.focus.w;
        o.normal = v[id].normal.xyz;
        o.tint = v[id].color;
        if (dot(o.normal,o.normal) < 0.01) depth -= (u.back.w > 0 ? 0.000018 : 0.00038)*w;
        o.pos = float4(dot(q,u.right.xyz)*u.right.w, dot(q,u.up.xyz)*u.up.w, depth, w);
        return o;
    }
    float shadow(float3 p, constant Params& u, depth2d<float> map, float spread, float bias) {
        float3 q = shadowClip(p,u).xyz;
        float2 uv = float2(q.x*0.5+0.5, 0.5-q.y*0.5);
        if (any(uv < 0.005) || any(uv > 0.995) || q.z < 0 || q.z > 1) return 0;
        constexpr sampler sm(coord::normalized, filter::linear, address::clamp_to_edge, compare_func::less_equal);
        float raw = 0;
        for (int i=-1;i<=1;i++) for(int j=-1;j<=1;j++) {
            raw += map.sample_compare(sm, uv+float2(i,j)*spread, q.z-bias);
        }
        return 1.0 - raw/9.0;
    }
    fragment float4 surface(Out in [[stage_in]], constant Params& u [[buffer(1)]], depth2d<float> map [[texture(0)]]) {
        if (dot(float4(in.point,1),u.plane)>0.0) discard_fragment();
        float3 n = normalize(in.normal);
        float3 view = normalize(u.back.xyz - (in.point-u.focus.xyz)*u.back.w);
        float3 sun = u.lightBack.xyz;
        float facing = dot(n,view);
        if (facing < -0.0001) {
            return float4(mix(float3(0.13,0.15,0.2),in.tint.xyz,0.45),1);
        }
        float sunLight = saturate(dot(n,sun));
        float occ = shadow(in.point,u,map,0.00070,0.00072+0.0018*(1-sunLight));
        float fill = saturate(dot(n,float3(0.82,0.45,-0.31)));
        float rim = pow(1.0-saturate(facing), 3.0);
        float3 refl = reflect(-view,n);
        float3 halfV = normalize(sun+view);
        float glint = pow(saturate(dot(n,halfV)),42.0)*0.27;
        float band = smoothstep(0.12,0.38,refl.y)*(1.0-smoothstep(0.58,0.65,refl.y));
        float height = saturate((in.point.y - u.room.y)*u.lightRight.w*1.9);
        float ao = mix(0.80,1.0,sqrt(height));
        float shade = 0.57 + 0.11*n.y + 0.38*sunLight + 0.19*fill;
        shade *= (1.0-0.28*occ)*ao;
        float3 tint = in.tint.xyz;
        float3 rgb = tint * shade + float3(0.02,0.03,0.048) + (1.0-occ)*glint;
        rgb += float3(0.85,0.93,1.0)*(0.075*rim + 0.082*band);
        if (in.tint.w > 1.5) rgb = tint * (0.88 + 0.12*sunLight);
        else if (in.tint.w > 0.5) rgb += float3(0.035,0.080,0.125)*rim;
        return float4(saturate(rgb),1);
    }
    fragment float4 edge(Out in [[stage_in]], constant Params& u [[buffer(1)]]) {
        if (dot(float4(in.point,1),u.plane)>0.0) discard_fragment();
        bool selected = in.tint.w > 0;
        bool night = u.settings.x > 0;
        float style = abs(in.tint.w);
        float3 ink = selected ? (night ? float3(0.38,0.82,1) : float3(0.08,0.38,0.78))
                              : (night && style > 2 ? float3(0.62,0.71,0.83) : float3(0.045,0.086,0.15));
        return float4(ink, style > 1.5 && style < 2.5 ? 0.48 : (selected ? 0.95 : 0.67));
    }
    struct Quad { float4 pos [[position]]; float2 coord; };
    vertex Quad fullScreen(uint id [[vertex_id]]) {
        float2 uv = float2(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0);
        Quad q;
        q.pos = float4(uv,0.99999,1);
        q.coord = uv;
        return q;
    }
    float grid(float2 v, float width) {
        float2 dist = abs(fract(v+0.5)-0.5) / max(float2(1.e-6),fwidth(v));
        return 1.0 - smoothstep(0.0,width,min(dist.x, dist.y));
    }
    fragment float4 space(Quad in [[stage_in]], constant Params& u [[buffer(1)]], depth2d<float> map [[texture(0)]]) {
        float2 uv = in.coord;
        float ramp = saturate(1.0 - 0.48*dot(uv,float2(uv.x,uv.y*0.85)) + uv.y*0.15);
        bool night = u.settings.x > 0;
        float3 base = night ? mix(float3(0.086,0.104,0.14),float3(0.156,0.187,0.236),ramp)
                            : mix(float3(0.943,0.950,0.961),float3(0.998,0.998,1.0),ramp);
        float3 lateral = u.right.xyz * (uv.x / u.right.w) + u.up.xyz * (uv.y / u.up.w);
        float3 dir = lateral*u.back.w - u.back.xyz;
        float3 p = u.focus.xyz + lateral;
        float slope = max(abs(dir.y),0.00001);
        float t = (u.room.y - p.y) / (dir.y >= 0 ? slope : -slope);
        float3 hit = p + dir*t;
        float fade = smoothstep(0.012,0.16,-dir.y) * (1.0 - smoothstep(3.0,9.0,abs(t)*u.right.w));
        if (u.back.w > 0 && t*u.back.w < -0.99) fade = 0;
        float2 loc = (hit.xz + u.room.xz)/u.room.w;
        float major = grid(loc,0.85*u.screen.w);
        float minor = grid(loc*5.0,0.62*u.screen.w);
        if (fade > 0.001) {
            if (u.settings.y > 0) {
                float strength = (0.069*major + 0.032*minor)*fade;
                base += (night ? 1.0 : -1.0)*float3(0.73,0.84,1)*strength;
            }
            if (u.settings.z < 0.5) {
                float occ = shadow(hit,u,map,0.0018,0.00095);
                base *= (1.0-(night ? 0.34 : 0.145)*occ*fade);
            }
        }
        return float4(base,1);
    }
    """
}
