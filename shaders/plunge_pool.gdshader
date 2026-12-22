// Keersy River Race v0.3.3: Smoothly feathered radial plunge-pool boil & wispy foam rings.
// WebGL2 / gl_compatibility safe.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 boil_aqua : source_color = vec4(0.12, 0.48, 0.56, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);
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
	float ripple = sin(r * 9.5 - TIME * boil_speed * 2.4) * 0.10 * smoothstep(0.96, 0.18, r);
	VERTEX.y += ripple;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = TIME * boil_speed;

	float n1 = vnoise(vec2(cos(ang) * 3.2 + r * 4.8 - t * 1.3, sin(ang) * 3.2 + r * 4.8 - t * 1.1));
	float n2 = vnoise(p * 7.2 - vec2(0.0, t * 1.6));
	float turb = n1 * 0.6 + n2 * 0.4;

	float rings = 0.5 + 0.5 * sin(r * 14.0 - t * 3.0 + turb * 4.5);
	float core_boil = smoothstep(0.54, 0.06, r + (turb - 0.5) * 0.28);
	float ring_foam = smoothstep(0.56, 0.90, rings) * smoothstep(0.88, 0.22, r);
	float foam = clamp(max(core_boil, ring_foam * 0.72), 0.0, 0.92);

	// Extra-wide fBM-feathered outer fade so plunge pool melts seamlessly into the river
	float outer_mask = smoothstep(0.98, 0.24, r + (turb - 0.5) * 0.34);
	vec3 col = mix(boil_aqua.rgb, foam_color.rgb, clamp(foam * 0.85 + 0.10, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = clamp(outer_mask * (0.28 + 0.66 * foam), 0.0, 0.92);
}
