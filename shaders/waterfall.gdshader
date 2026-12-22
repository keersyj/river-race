// Keersy River Race v0.3.1: Organic multi-layer animated waterfall cascade.
// WebGL2 / gl_compatibility safe (no screen/depth texture reads, clean GLSL ES 3.0).
// UV.x = lateral across cascade (0..1), UV.y = top lip (0) .. plunge pool (1).
// COLOR.r = lateral edge fade weight (0 at outer edges .. 1 in main flow).
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 core_water_color : source_color = vec4(0.05, 0.46, 0.58, 1.0);
uniform vec4 aqua_streak_color : source_color = vec4(0.24, 0.80, 0.90, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.03, 0.24, 0.36, 1.0);
uniform float flow_speed : hint_range(0.5, 6.0) = 2.6;
uniform float opacity : hint_range(0.2, 1.0) = 0.94;

varying vec3 v_world_normal;
varying float v_edge_mask;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(13.7, 7.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_edge_mask = COLOR.r;
	// Organic rushing undulation along the falling sheet
	float fall_fac = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
	float pulse = sin(UV.y * 11.0 - TIME * flow_speed * 4.5 + UV.x * 15.0) * 0.20
		+ sin(UV.y * 23.0 - TIME * flow_speed * 6.8 - UV.x * 26.0) * 0.09;
	VERTEX += NORMAL * (pulse * fall_fac);
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float u = UV.x;
	float v = clamp(UV.y, 0.0, 1.0);
	float t = TIME * flow_speed;

	// Vertically stretched multi-octave rushing water columns
	float n1 = fbm(vec2(u * 14.0, v * 3.2 - t * 1.45));
	float n2 = fbm(vec2(u * 28.0 + 4.3, v * 6.0 - t * 2.35));
	float n3 = vnoise(vec2(u * 52.0 - 2.1, v * 11.5 - t * 3.6));

	// Distinct natural vertical water chutes / ribbons
	float chute = 0.5 + 0.5 * sin(u * 24.0 + n1 * 4.5);
	float streaks = clamp(n1 * 0.52 + n2 * 0.34 + n3 * 0.22 + chute * 0.18, 0.0, 1.0);

	// Lip acceleration foam crest (top) + intensifying aerated whitewater (bottom)
	float lip_foam = smoothstep(0.22, 0.02, v) * smoothstep(0.30, 0.72, streaks);
	float base_foam = smoothstep(0.45, 0.96, v) * (0.45 + 0.55 * streaks);
	float mid_foam = smoothstep(0.54, 0.82, streaks);
	float foam = clamp(max(max(lip_foam * 0.88, base_foam), mid_foam * 0.82), 0.0, 1.0);

	// Colour blend: translucent turquoise-emerald core -> bright aqua -> frothy aerated white
	vec3 water_col = mix(shadow_tint.rgb, core_water_color.rgb, smoothstep(0.20, 0.65, n1));
	water_col = mix(water_col, aqua_streak_color.rgb, smoothstep(0.42, 0.78, n2) * 0.75);
	vec3 col = mix(water_col, foam_color.rgb, foam);

	// Analytic sunlight + Fresnel glints on tumbling water facets
	vec3 sun_dir = normalize(vec3(0.45, 0.78, 0.42));
	vec3 n_pert = normalize(v_world_normal + vec3((n2 - 0.5) * 0.45, (n3 - 0.5) * 0.25, (n1 - 0.5) * 0.45));
	float ndl = clamp(dot(n_pert, sun_dir), 0.0, 1.0);
	col *= (0.76 + 0.32 * ndl);

	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(NORMAL, view_dir), 0.0, 1.0), 2.5);
	col += vec3(0.85, 0.96, 1.0) * fres * 0.26;
	float glint = smoothstep(0.76, 0.95, n3) * (0.35 + 0.65 * ndl);
	col += vec3(1.0, 0.98, 0.92) * glint * 0.30;

	// Smooth ragged organic edge feathering so there are zero boxy edges
	float top_fade = smoothstep(0.0, 0.06, v);
	float bot_fade = smoothstep(1.0, 0.86, v);
	float side_ragged = smoothstep(0.04, 0.28, v_edge_mask + (n1 - 0.5) * 0.24);
	float alpha = opacity * top_fade * bot_fade * side_ragged;
	alpha = clamp(mix(alpha, 1.0, foam * 0.55 * top_fade * bot_fade * side_ragged), 0.0, 1.0);

	ALBEDO = col;
	ALPHA = alpha;
}
