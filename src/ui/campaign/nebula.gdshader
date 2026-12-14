shader_type canvas_item;
render_mode unshaded;

uniform vec2 drift;

float hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(.1031, .1030, .0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), f.x), f.y);
}

float dust(vec2 p) {
	float f = 0.0;
	float gain = .52;
	for (int i = 0; i < 6; i++) {
		f += gain * noise2(p);
		p = mat2(vec2(1.67, 1.21), vec2(-1.21, 1.67)) * p + 8.17;
		gain *= .5;
	}
	return f;
}

float stars(vec2 p, float scale) {
	vec2 g = floor(p * scale);
	vec2 ray = fract(p * scale) - vec2(hash(g), hash(g + 75.0)) * .76 - .12;
	float r = length(ray) / scale;
	return pow(hash(g + 21.8), 7.0) * (.9 * exp(-r * 1120.0) + .085 * exp(-r * 200.0));
}

void fragment() {
	vec2 p = UV * vec2(1.57, 1.0) + drift;
	float m = dust(p * 3.4 + 41.0);
	float field = dust(p * 6.0 + vec2(m * 1.9, m * 3.1));
	float band = p.y + p.x * .54 - .86 + (m - .5) * .95;
	float cloud = exp(-abs(band) * 5.0) * smoothstep(.19, .83, field);
	vec3 gas = mix(vec3(.125, .205, .44), vec3(.04, .39, .46), smoothstep(.26, 1.35, p.x));
	vec3 color = vec3(.017, .038, .075) + gas * (.065 + .72 * cloud) + vec3(.09,.05,.16) * m * m;
	color += vec3(.68, .84, 1.0) * (stars(p, 53.0) + stars(p, 87.0) * .55 + stars(p, 167.0) * cloud);
	color *= 1.0 - .52 * dot(UV - .5, UV - .5);
	COLOR = vec4(color + (hash(FRAGCOORD.xy) - .5) * .006, 1.);
}
