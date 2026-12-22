// Keersy River Race v0.3.1: Rich stylised 3D river water with multi-scale normal ripples,
// sun specular glints, Fresnel sky reflections, dynamic whitewater rapids foam, and readable currents.
// WebGL2 / gl_compatibility safe: no screen-texture / depth-texture reads.
//
// Mesh conventions:
//   UV.x    = signed lateral across the channel (-1 left bank .. +1 right bank)
//   UV.y    = distance along the river centreline in metres
//   COLOR.r = local current speed / base flow / 2.5 (8-bit vertex colours)
//   COLOR.g = turbulence (0..1)

shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float water_detail : hint_range(0.0, 2.0) = 1.0;

uniform vec4 eddy_color : source_color = vec4(0.01, 0.17, 0.26, 1.0);
uniform vec4 deep_color : source_color = vec4(0.02, 0.28, 0.42, 1.0);
uniform vec4 mid_color : source_color = vec4(0.04, 0.50, 0.62, 1.0);
uniform vec4 bank_color : source_color = vec4(0.18, 0.72, 0.72, 1.0);
uniform vec4 fast_color : source_color = vec4(0.12, 0.78, 0.94, 1.0);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform vec4 sky_color : source_color = vec4(0.64, 0.85, 0.98, 1.0);

uniform float flow_speed_scale : hint_range(0.0, 4.0) = 1.35;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.45;
uniform float foam_start : hint_range(0.5, 1.0) = 0.82;
uniform float opacity : hint_range(0.0, 1.0) = 0.95;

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
	return value_noise(p) * 0.65 + value_noise(p * 2.13 + vec2(7.3, 11.9)) * 0.35;
}

void vertex() {
	v_speed = COLOR.r * 2.5;
	v_turb = COLOR.g;
	v_shallow = COLOR.b;
	float amp = 0.045 * (0.65 + 0.55 * v_speed) * (1.0 + 0.75 * v_turb);
	float w = sin(UV.y * 0.55 - TIME * 2.1 * flow_speed_scale * max(v_speed, 0.2) + UV.x * 2.2)
		+ 0.5 * sin(UV.y * 1.35 - TIME * 2.9 + UV.x * 5.2);
	VERTEX.y += amp * w;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float detail = clamp(water_detail, 0.0, 2.0);
	float lat = UV.x;
	float along = UV.y;
	float speed = max(v_speed, 0.05);
	float t = TIME * flow_speed_scale;

	// --- Multi-scale flow-aligned scrolling ripples + analytic wave normal ---
	vec2 flow_uv = vec2(lat * 9.5, along);
	float scroll1 = t * 2.2 * speed;
	float scroll2 = t * 3.1 * speed;

	float p1 = flow_uv.y * 0.9 - scroll1 + sin(flow_uv.x * 0.7 + t * 0.6) * 1.4;
	float p2 = flow_uv.y * 1.75 - scroll2 * 1.1 - flow_uv.x * 0.6 + 2.1;
	float r1 = sin(p1);
	float r2 = sin(p2);
	float layer2 = smoothstep(0.0, 1.0, detail);
	float ripples = r1 * 0.58 + r2 * 0.42 * layer2;

	float n_mid = value_noise(vec2(flow_uv.x * 1.1, flow_uv.y * 0.55 - scroll1 * 0.75));
	float n_fine = value_noise(vec2(flow_uv.x * 2.1 + 3.7, flow_uv.y * 1.85 - scroll2 * 1.35));
	float layer3 = smoothstep(0.6, 2.0, detail);
	ripples += ((n_mid - 0.5) * 0.55 + (n_fine - 0.5) * 0.45 * layer3) * 0.85;

	// Analytic perturbed surface normal for realistic Fresnel & sun specular glints
	float slope_x = cos(p1) * 0.16 - cos(p2) * 0.14 * layer2 + (n_fine - 0.5) * 0.28;
	float slope_z = cos(p1) * 0.22 + cos(p2) * 0.18 * layer2 + (n_mid - 0.5) * 0.24;
	vec3 surf_n = normalize(NORMAL + vec3(slope_x, 0.0, slope_z) * (0.55 + 0.45 * v_turb));

	// --- Distinct Current Visuals: Fast Jet Streaks + Subtle Downstream Chevrons ---
	float fast_amt = smoothstep(1.08, 1.72, speed);
	float slow_amt = smoothstep(0.82, 0.42, speed);

	float lane = fract(lat * 5.0 + 0.5) - 0.5;
	float streak_wave = sin(along * 0.55 - scroll2 * 1.35 + floor(lat * 5.0) * 2.3 + n_mid * 2.0);
	float streak_mask = smoothstep(0.30, 0.04, abs(lane)) * smoothstep(0.28, 0.92, streak_wave);
	float fast_streaks = streak_mask * (0.22 + 0.78 * fast_amt);

	float chev_lane = fract(lat * 4.0) - 0.5;
	float chev_phase = fract((along - scroll1 * 1.15) * 0.14 - abs(chev_lane) * 1.35);
	float chev_line = smoothstep(0.17, 0.05, abs(chev_phase - 0.5)) * smoothstep(0.44, 0.24, abs(chev_lane));
	float chevrons = chev_line * smoothstep(0.98, 1.60, speed);

	float eddy_swirl = sin(along * 0.65 + t * 0.9 + sin(lat * 10.0) * 2.0) * 0.5 + 0.5;
	eddy_swirl = smoothstep(0.65, 0.95, eddy_swirl) * slow_amt;

	// --- Base colour: shallow-vs-deep variation + fast cyan jets vs calm eddies ---
	float edge = clamp(abs(lat), 0.0, 1.0);
	vec3 col = mix(deep_color.rgb, mid_color.rgb, smoothstep(0.0, 0.58, edge));
	col = mix(col, bank_color.rgb, smoothstep(0.62, 0.96, edge));
	col = mix(col, eddy_color.rgb, slow_amt * 0.70);
	col = mix(col, fast_color.rgb, fast_amt * 0.72);

	// Subtle organic depth mottling
	col *= (0.92 + 0.16 * n_mid);

	float bands = smoothstep(0.22, 0.78, ripples * 0.5 + 0.5);
	col += (bands - 0.5) * 0.18 * ripple_strength * 2.0;
	col += fast_streaks * 0.30 * vec3(0.76, 0.97, 1.0);
	col = mix(col, foam_color.rgb, clamp(chevrons * 0.42, 0.0, 0.48));
	col += eddy_swirl * 0.06 * vec3(0.20, 0.55, 0.52);

	// --- Dynamic Churning Whitewater Rapids Foam (driven by v_turb) ---
	float rapid_noise = fbm2(vec2(lat * 11.0 + sin(along * 0.12) * 1.4, along * 0.42 - scroll2 * 0.85));
	float rapid_crest = smoothstep(0.42, 0.76, rapid_noise) * smoothstep(0.22, 0.78, v_turb);
	float rapid_lace = smoothstep(0.56, 0.86, n_fine) * smoothstep(0.32, 0.85, v_turb) * 0.65;
	float rapid_foam = clamp(rapid_crest * 0.82 + rapid_lace, 0.0, 0.92);
	col = mix(col, foam_color.rgb, rapid_foam);

	// --- Crisp Frothy Shoreline Foam near the banks ---
	float foam_wobble = 0.028 * sin(along * 0.8 - t * 2.0) + 0.018 * (n_mid - 0.5) * (0.5 + 0.5 * layer2);
	float foam_edge = foam_start + foam_wobble;
	float foam = smoothstep(foam_edge, foam_edge + 0.055, edge);
	float lace = fbm2(vec2(lat * 14.0, along * 0.9 - t * 1.2));
	float inner_foam = smoothstep(foam_edge - 0.11, foam_edge, edge) * smoothstep(0.46, 0.82, lace) * 0.68;
	foam = max(foam, inner_foam);
	foam = max(foam, smoothstep(foam_edge - 0.14, foam_edge, edge) * clamp(v_turb - 0.25, 0.0, 0.6));
	col = mix(col, foam_color.rgb, clamp(foam, 0.0, 1.0));

	// --- Fresnel Sky Reflection & Warm Sunlight Specular Glints ---
	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(surf_n, view_dir), 0.0, 1.0), 3.0);
	col = mix(col, sky_color.rgb, fres * 0.44 * (1.0 - foam * 0.6));

	vec3 sun_dir = normalize(vec3(0.42, 0.72, 0.55));
	vec3 half_v = normalize(sun_dir + view_dir);
	float spec = pow(clamp(dot(surf_n, half_v), 0.0, 1.0), 56.0);
	float sparkle = smoothstep(0.76, 0.96, n_fine) * (0.35 + 0.65 * layer3);
	col += vec3(1.0, 0.97, 0.88) * (spec * 0.55 + sparkle * 0.22) * (1.0 - foam * 0.5);

	// Shallow transparent river-side shoal tint (reveals sandy/pebbly riverbed underneath!)
	vec3 shallow_tint = vec3(0.36, 0.68, 0.60);
	col = mix(col, shallow_tint, v_shallow * 0.48 * (1.0 - foam * 0.6));
	float base_alpha = mix(opacity, 0.36, smoothstep(0.02, 0.75, v_shallow));
	ALBEDO = col;
	ALPHA = mix(base_alpha, 0.94, clamp(max(foam * 0.72, rapid_foam * 0.65), 0.0, 1.0));
}
