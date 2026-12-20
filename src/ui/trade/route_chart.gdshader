shader_type canvas_item;

// The two port markers are drawn at the same coordinates by the chart control.
uniform bool outbound = true;
uniform float chart_aspect = 1.53846154;
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(37.21, 81.63))) * 18276.39);
}
float noise(vec2 p) {
	vec2 base = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(base), hash(base + vec2(1,0)), f.x),
		mix(hash(base + vec2(0,1)), hash(base + vec2(1)), f.x), f.y);
}
vec3 planet(vec3 sky, vec2 p, vec3 ocean, vec3 land) {
	float r = length(p);
	sky += ocean * 0.65 * exp(-abs(r - 1.) * 7.);
	if (r >= 1.) { return sky; }
	vec3 n = vec3(p, sqrt(1. - r*r));
	float light = max(dot(n, normalize(vec3(-.6,-.55,.48))),0.);
	vec2 q = n.xy * 4. - n.z * 1.5;
	float f = noise(q) * .5 + noise(q*3.) * .3 + noise(q*9.) * .2;
	vec3 surface = mix(ocean, land, smoothstep(.42,.56,f));
	surface += vec3(.7) * smoothstep(.53,.84,noise(q*vec2(2.,6.)) * .4 + f*.6);
	vec3 lit = surface * (.08 + light) + pow(r, 4.) * (ocean + .3) * (.15+light);
	return mix(lit, sky, smoothstep(.97,1.,r));
}
void fragment() {
	vec2 span = vec2(chart_aspect * 156.,156.);
	vec2 p = UV * span;
	float v = noise(UV * 3.) + .32 * noise(UV * 10.);
	float star = step(.978,hash(floor(p/4.))) * (1.-smoothstep(.05,.26,length(fract(p/4.)-.5)));
	vec3 sky = vec3(.023,.054,.099) + vec3(.032,.105,.16)*v*v + star*.56;
	vec3 blue = vec3(.05,.43,.79);
	vec3 jade = vec3(.05,.53,.42);
	vec3 gold = vec3(.97,.69,.36);
	sky = planet(sky, (p-span*vec2(46./240.,52./156.))/27., outbound ? blue : jade, outbound ? jade : gold);
	sky = planet(sky, (p-span*vec2(192./240.,99./156.))/18., outbound ? jade : blue, outbound ? gold : jade);
	COLOR = vec4(sky,1.);
}
