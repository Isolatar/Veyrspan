shader_type canvas_item;
render_mode unshaded;

// Static, deterministic sky. All distances use the 16:9 canvas height as one unit.
float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float stars(vec2 p, float scale) {
	vec2 cell = floor(p * scale);
	vec2 center = vec2(hash(cell), hash(cell + 17.0)) * 0.8 + 0.1;
	float radius = length(fract(p * scale) - center) / scale;
	float light = pow(hash(cell + 41.0), 6.0);
	return light * (exp(-radius * 1200.0) + 0.08 * exp(-radius * 210.0));
}

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.57)) * vec2(16.0 / 9.0, 1.0);
	float altitude = length(p - vec2(0.0, 2.6)) - 2.6;
	float sun = length(p - vec2(0.38, 0.028));
	vec3 ice = vec3(0.32, 0.66, 1.0);

	vec3 sky = vec3(0.025, 0.053, 0.097) + ice * 0.13 * exp(-sun * 2.8);
	sky += vec3(0.8, 0.9, 1.0) * (stars(p, 37.0) + stars(p, 69.0) * 0.55);
	vec3 night = vec3(0.012, 0.026, 0.052);
	vec3 color = mix(night, sky, smoothstep(-0.001, 0.001, altitude));

	// The planet's dark side cuts off the broader atmospheric glow.
	float depth = abs(altitude) * (altitude > 0.0 ? 1.0 : 4.0);
	float light = 0.16 + 0.84 * exp(-sun * 2.0);
	color += ice * light * (0.37 * exp(-depth * 12.0) + 0.52 * exp(-depth * 85.0));
	color += vec3(0.7, 0.9, 1.0) * light * exp(-abs(altitude) * 580.0);
	color += vec3(1.0, 0.69, 0.38) * (0.64 * exp(-sun * 11.0) + 1.9 * exp(-sun * 85.0));
	color += (hash(FRAGCOORD.xy) - 0.5) / 255.0;
	COLOR = vec4(color, 1.0);
}
