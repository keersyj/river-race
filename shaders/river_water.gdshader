// Keersy River Race v0.3.3: Realistic, smoothly blended 3D river water with 3-octave
// multi-directional normal ripples, natural depth absorption, Fresnel sky reflections,
// warm sun specular glints, and fBM-feathered transitions for shallows, rapids, and currents.
// WebGL2 / gl_compatibility safe: no screen-texture / depth-texture reads.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float water_detail : hint_range(0.0, 2.0) = 1.0;

uniform vec4 eddy_color : source_color = vec4(0.03, 0.19, 0.24, 1.0);
uniform vec4 deep_color : source_color = vec4(0.03, 0.25, 0.34, 1.0);
uniform vec4 mid_color : source_color = vec4(0.06, 0.38, 0.45, 1.0);
uniform vec4 bank_color : source_color = vec4(0.14, 0.48, 0.46, 1.0);
uniform vec4 fast_color : source_color = vec4(0.08, 0.48, 0.58, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);
uniform vec4 sky_color : source_color = vec4(0.66, 0.85, 0.97, 1.0);

uniform float flow_speed_scale : hint_range(0.0, 4.0) = 1.35;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.45;
uniform float foam_start : hint_range(0.5, 1.0) = 0.85;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;

varying vec3 v_world_pos;
varying float v_speed;
varying float v_turb;
varying float v_shallow;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	return value_noise(p) * 0.62 + value_noise(p * 2.07 + vec2(7.3, 11.9)) * 0.38;
}

float fbm3(vec2 p) {
	return value_noise(p) * 0.54
		+ value_noise(p * 2.05 + vec2(5.2, 9.7)) * 0.30
		+ value_noise(p * 4.18 + vec2(13.1, 3.4)) * 0.16;
}

void vertex() {
	v_speed = COLOR.r * 2.5;
	v_turb = COLOR.g;
	v_shallow = COLOR.b;
	float amp = 0.042 * (0.65 + 0.50 * v_speed) * (1.0 + 0.65 * v_turb) * (1.0 - 0.55 * v_shallow);
	float w = sin(UV.y * 0.52 - TIME * 2.0 * flow_speed_scale * max(v_speed, 0.25) + UV.x * 2.1)
		+ 0.45 * sin(UV.y * 1.28 - TIME * 2.75 + UV.x * 4.8);
	VERTEX.y += amp * w;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float detail = clamp(water_detail, 0.0, 2.0);
	float lat = UV.x;
	float along = UV.y;
	float speed = max(v_speed, 0.08);
	float t = TIME * flow_speed_scale;

	// --- 3-Octave Multi-Directional Flow-Aligned Ripples ---
	vec2 flow_uv = vec2(lat * 9.5, along);
	float scroll1 = t * 1.85 * speed;
	float scroll2 = t * 2.65 * speed;
	float scroll3 = t * 3.40 * speed;

	float layer2 = smoothstep(0.0, 1.0, detail);
	float layer3 = smoothstep(0.5, 2.0, detail);

	float n_broad = fbm2(vec2(flow_uv.x * 0.55, flow_uv.y * 0.28 - scroll1 * 0.45));
	float n_mid = fbm2(vec2(flow_uv.x * 1.15 + 2.1, flow_uv.y * 0.62 - scroll1 * 0.80));
	float n_fine = value_noise(vec2(flow_uv.x * 2.65 - 1.4, flow_uv.y * 1.95 - scroll2 * 1.25));
	float n_micro = value_noise(vec2(flow_uv.x * 5.2 + 7.1, flow_uv.y * 3.8 - scroll3 * 1.15));

	// Three directional wave trains at slightly varied angles for lifelike shimmering surface
	float p1 = flow_uv.y * 0.78 + flow_uv.x * 0.35 - scroll1 + (n_broad - 0.5) * 2.4;
	float p2 = flow_uv.y * 1.48 - flow_uv.x * 0.68 - scroll2 * 0.95 + (n_mid - 0.5) * 1.8;
	float p3 = flow_uv.y * 2.85 + flow_uv.x * 1.12 - scroll3 * 0.85 + 1.7;
	float ripples = sin(p1) * 0.50 + sin(p2) * 0.32 * layer2 + sin(p3) * 0.18 * layer3;

	// Smooth analytic perturbed surface normal for natural Fresnel & sunlight shimmer
	float sx = cos(p1) * 0.11 - cos(p2) * 0.12 * layer2 + cos(p3) * 0.08 * layer3 + (n_fine - 0.5) * 0.22 + (n_micro - 0.5) * 0.14 * layer3;
	float sz = cos(p1) * 0.18 + cos(p2) * 0.15 * layer2 + cos(p3) * 0.10 * layer3 + (n_mid - 0.5) * 0.18;
	float calm_scale = mix(0.45, 1.0, 1.0 - v_shallow * 0.65);
	vec3 surf_n = normalize(NORMAL + vec3(sx, 0.0, sz) * (0.48 + 0.42 * v_turb) * calm_scale);

	// --- Noise-Modulated Organic Feature Transitions (ZERO hard stripes or geometric ovals!) ---
	float edge_break = (n_broad - 0.5) * 0.26 + (n_mid - 0.5) * 0.14;
	float fast_amt = smoothstep(1.05, 1.85, speed + edge_break * 0.45);
	float slow_amt = smoothstep(0.88, 0.38, speed - edge_break * 0.35);
	float shallow_blend = smoothstep(0.04, 0.82, v_shallow + edge_break * 0.55);
	float turb_blend = smoothstep(0.16, 0.86, v_turb + edge_break * 0.42);

	// Smooth depth-absorption river colour: deep slate-teal -> mid emerald-teal -> softer bank water
	float edge = clamp(abs(lat) + (n_broad - 0.5) * 0.08, 0.0, 1.0);
	vec3 col = mix(deep_color.rgb, mid_color.rgb, smoothstep(0.05, 0.68, edge));
	col = mix(col, bank_color.rgb, smoothstep(0.55, 0.98, edge) * 0.72);
	col = mix(col, eddy_color.rgb, slow_amt * 0.42);
	col = mix(col, fast_color.rgb, fast_amt * 0.38);

	// Organic subtle current-ribbon sheen (replaces hard geometric stripes/chevrons!)
	float flow_ribbon = fbm3(vec2(lat * 4.8 + (n_broad - 0.5) * 1.1, along * 0.22 - scroll2 * 0.55));
	float silky_sheen = smoothstep(0.52, 0.82, flow_ribbon) * (0.14 + 0.34 * fast_amt);
	col += vec3(0.45, 0.72, 0.78) * silky_sheen * 0.22;

	// Subtle organic depth & ripple shading
	col *= (0.93 + 0.14 * n_mid);
	col += ripples * 0.075 * ripple_strength;

	// --- Soft, Feathery Whitewater Rapids Foam (smoothly blended by turb_blend) ---
	float rapid_n = fbm3(vec2(lat * 9.5 + (n_broad - 0.5) * 1.8, along * 0.38 - scroll2 * 0.72));
	float rapid_crest = smoothstep(0.48, 0.80, rapid_n) * turb_blend;
	float rapid_lace = smoothstep(0.58, 0.88, n_fine) * smoothstep(0.28, 0.88, v_turb) * 0.52;
	float rapid_foam = clamp(rapid_crest * 0.74 + rapid_lace, 0.0, 0.84);
	col = mix(col, foam_color.rgb, rapid_foam);

	// --- Soft Feathery Shoreline Foam near the banks ---
	float foam_wobble = 0.032 * (n_broad - 0.5) + 0.020 * (n_mid - 0.5);
	float f_edge = foam_start + foam_wobble;
	float lace = fbm3(vec2(lat * 12.0, along * 0.75 - t * 0.95));
	float bank_foam = smoothstep(f_edge, f_edge + 0.09, edge) * (0.55 + 0.45 * lace);
	float inner_lace = smoothstep(f_edge - 0.14, f_edge + 0.02, edge) * smoothstep(0.50, 0.84, lace) * 0.52;
	float foam = clamp(max(bank_foam, inner_lace) * (1.0 - shallow_blend * 0.45), 0.0, 0.88);
	col = mix(col, foam_color.rgb, foam);

	// --- Natural Shallow Sandbar Depth Absorption (warm translucent greenish-amber over gravel bed) ---
	vec3 shallow_tint = vec3(0.32, 0.56, 0.46);
	col = mix(col, shallow_tint, shallow_blend * 0.46 * (1.0 - foam * 0.6));

	// --- Consistent Fresnel Sky Reflection & Lifelike Sunlight Specular Glints ---
	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(surf_n, view_dir), 0.0, 1.0), 3.2);
	col = mix(col, sky_color.rgb, fres * 0.46 * (1.0 - foam * 0.55));

	vec3 sun_dir = normalize(vec3(0.42, 0.72, 0.55));
	vec3 half_v = normalize(sun_dir + view_dir);
	float spec_broad = pow(clamp(dot(surf_n, half_v), 0.0, 1.0), 42.0);
	float spec_sharp = pow(clamp(dot(surf_n, half_v), 0.0, 1.0), 140.0);
	float sparkle = smoothstep(0.78, 0.96, n_micro) * (0.30 + 0.70 * layer3);
	col += vec3(1.0, 0.97, 0.90) * (spec_broad * 0.32 + spec_sharp * 0.48 + sparkle * 0.18) * (1.0 - foam * 0.5);

	// Smooth, noise-feathered transparency over shallow sandbars
	float base_alpha = mix(opacity, 0.38, shallow_blend);
	ALBEDO = col;
	ALPHA = mix(base_alpha, 0.92, clamp(max(foam * 0.65, rapid_foam * 0.60), 0.0, 1.0));
}
