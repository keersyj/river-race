// Keersy River Race v0.3.1: Animated radial churning plunge-pool boil & expanding foam rings.
// WebGL2 / gl_compatibility safe.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 boil_aqua : source_color = vec4(0.18, 0.74, 0.86, 1.0);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform float boil_speed : hint_range(0.5, 5.0) = 2.4;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ripple = sin(r * 10.0 - TIME * boil_speed * 2.5) * 0.12 * smoothstep(1.0, 0.15, r);
	VERTEX.y += ripple;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = TIME * boil_speed;

	float n1 = vnoise(vec2(cos(ang) * 3.5 + r * 5.0 - t * 1.4, sin(ang) * 3.5 + r * 5.0 - t * 1.2));
	float n2 = vnoise(p * 7.5 - vec2(0.0, t * 1.8));
	float turb = n1 * 0.6 + n2 * 0.4;

	// Expanding turbulent foam rings radiating outward from the impact zone
	float rings = 0.5 + 0.5 * sin(r * 15.0 - t * 3.2 + turb * 4.2);
	float core_boil = smoothstep(0.58, 0.08, r + (turb - 0.5) * 0.25);
	float ring_foam = smoothstep(0.52, 0.88, rings) * smoothstep(0.95, 0.28, r);
	float foam = clamp(max(core_boil, ring_foam * 0.82), 0.0, 1.0);

	// Soft radial outer feathering so it melts seamlessly into the river
	float outer_mask = smoothstep(1.0, 0.34, r + (turb - 0.5) * 0.28);
	vec3 col = mix(boil_aqua.rgb, foam_color.rgb, clamp(foam * 0.88 + 0.12, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = clamp(outer_mask * (0.35 + 0.62 * foam), 0.0, 0.96);
}
