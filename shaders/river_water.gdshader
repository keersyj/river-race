// Keersy River Race v0.4.2: Mobile-optimized, high-craft 3D river water shader.
// WebGL2 / gl_compatibility safe: zero screen/depth-texture reads, only 2 lightweight
// value_noise evaluations per pixel (~4x faster on mobile GPUs than v0.3.3), with richer
// depth-tinted blue-teal/emerald water, dual-scroll specular sun-glint ripples, Fresnel sky
// reflections, and crisp feathery shoreline & rapids foam.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float water_detail : hint_range(0.0, 2.0) = 1.0;

uniform vec4 eddy_color : source_color = vec4(0.24, 0.66, 0.76, 1.0);
uniform vec4 deep_color : source_color = vec4(0.04, 0.26, 0.52, 1.0);
uniform vec4 mid_color : source_color = vec4(0.12, 0.49, 0.66, 1.0);
uniform vec4 bank_color : source_color = vec4(0.20, 0.58, 0.64, 1.0);
uniform vec4 fast_color : source_color = vec4(0.01, 0.10, 0.32, 1.0);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform vec4 sky_color : source_color = vec4(0.68, 0.86, 0.98, 1.0);

uniform float flow_speed_scale : hint_range(0.0, 4.0) = 1.35;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.48;
uniform float foam_start : hint_range(0.5, 1.0) = 0.84;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;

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

void vertex() {
	v_speed = COLOR.r * 2.5;
	v_turb = COLOR.g;
	v_shallow = COLOR.b;
	float amp = 0.040 * (0.65 + 0.50 * v_speed) * (1.0 + 0.60 * v_turb) * (1.0 - 0.55 * v_shallow);
	float w = sin(UV.y * 0.52 - TIME * 2.0 * flow_speed_scale * max(v_speed, 0.25) + UV.x * 2.1)
		+ 0.42 * sin(UV.y * 1.28 - TIME * 2.75 + UV.x * 4.8);
	VERTEX.y += amp * w;
}

void fragment() {
	float detail = clamp(water_detail, 0.0, 2.0);
	float lat = UV.x;
	float along = UV.y;
	float speed = max(v_speed, 0.08);
	float t = TIME * flow_speed_scale;

	// --- Dual-Scroll Lightweight Noise + Analytic Wave Trains (2 noise lookups total!) ---
	vec2 flow_uv = vec2(lat * 9.0, along);
	float scroll1 = t * 1.80 * speed;
	float scroll2 = t * 2.55 * speed;

	float n_broad = value_noise(vec2(flow_uv.x * 0.62, flow_uv.y * 0.30 - scroll1 * 0.48));
	float n_fine = value_noise(vec2(flow_uv.x * 2.40 + 3.1, flow_uv.y * 1.55 - scroll2 * 0.92));

	float layer2 = smoothstep(0.0, 1.0, detail);
	float p1 = flow_uv.y * 0.82 + flow_uv.x * 0.38 - scroll1 + (n_broad - 0.5) * 2.1;
	float p2 = flow_uv.y * 1.62 - flow_uv.x * 0.74 - scroll2 * 0.92 + (n_fine - 0.5) * 1.5;
	float ripples = sin(p1) * 0.56 + sin(p2) * 0.34 * layer2;

	// Crisp analytic perturbed normal for shimmering sun glints & Fresnel sky reflection
	float sx = cos(p1) * 0.14 - cos(p2) * 0.15 * layer2 + (n_fine - 0.5) * 0.24;
	float sz = cos(p1) * 0.20 + cos(p2) * 0.17 * layer2 + (n_broad - 0.5) * 0.16;
	float calm_scale = mix(0.45, 1.0, 1.0 - v_shallow * 0.60);
	vec3 surf_n = normalize(NORMAL + vec3(sx, 0.0, sz) * (0.50 + 0.40 * v_turb) * calm_scale);

	// --- v0.5.0 Current-Driven Water Colour (stronger current = darker blue!) ---
	float edge_break = (n_broad - 0.5) * 0.22 + (n_fine - 0.5) * 0.10;
	float slow_amt = smoothstep(0.78, 0.20, speed - edge_break * 0.25);
	float med_fast = smoothstep(0.55, 1.45, speed + edge_break * 0.25);
	float fast_amt = smoothstep(1.20, 2.20, speed + edge_break * 0.22);
	float shallow_blend = smoothstep(0.05, 0.82, v_shallow + edge_break * 0.50);
	float turb_blend = smoothstep(0.16, 0.86, v_turb + edge_break * 0.40);

	float edge = clamp(abs(lat) + (n_broad - 0.5) * 0.07, 0.0, 1.0);
	vec3 col = mix(mid_color.rgb, eddy_color.rgb, slow_amt * 0.78);
	col = mix(col, bank_color.rgb, smoothstep(0.68, 0.98, edge) * 0.45 * (1.0 - med_fast * 0.75));
	col = mix(col, deep_color.rgb, med_fast * 0.85);
	col = mix(col, fast_color.rgb, fast_amt * 0.88);

	// Subtle current-ribbon sheen & ripple contrast (keeps dark-blue currents unmistakably dark)
	float sheen = smoothstep(0.50, 0.86, n_broad * 0.65 + n_fine * 0.35) * (0.12 + 0.24 * fast_amt);
	col += vec3(0.16, 0.36, 0.62) * sheen * 0.18;
	col *= (0.93 + 0.14 * n_broad);
	col += ripples * 0.080 * ripple_strength;

	// --- Feathery Whitewater Rapids Foam ---
	float rapid_n = n_broad * 0.55 + n_fine * 0.45;
	float rapid_crest = smoothstep(0.44, 0.78, rapid_n) * turb_blend;
	float rapid_lace = smoothstep(0.56, 0.88, n_fine) * smoothstep(0.28, 0.88, v_turb) * 0.54;
	float rapid_foam = clamp(rapid_crest * 0.76 + rapid_lace, 0.0, 0.86);
	col = mix(col, foam_color.rgb, rapid_foam);

	// --- Crisp Feathery Shoreline Foam ---
	float f_edge = foam_start + 0.030 * (n_broad - 0.5) + 0.018 * (n_fine - 0.5);
	float bank_foam = smoothstep(f_edge, f_edge + 0.085, edge) * (0.58 + 0.42 * n_fine);
	float inner_lace = smoothstep(f_edge - 0.13, f_edge + 0.02, edge) * smoothstep(0.48, 0.82, n_fine) * 0.50;
	float foam = clamp(max(bank_foam, inner_lace) * (1.0 - shallow_blend * 0.45), 0.0, 0.90);
	col = mix(col, foam_color.rgb, foam);

	// --- Shallow Sandbar Depth Tint ---
	col = mix(col, vec3(0.30, 0.58, 0.48), shallow_blend * 0.46 * (1.0 - foam * 0.6));

	// --- Fresnel Sky Reflection & Warm Dual-Scroll Sun Specular Glints ---
	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(surf_n, view_dir), 0.0, 1.0), 3.0);
	col = mix(col, sky_color.rgb, fres * 0.30 * (1.0 - foam * 0.55));

	vec3 sun_dir = normalize(vec3(0.42, 0.72, 0.55));
	vec3 half_v = normalize(sun_dir + view_dir);
	float ndh = clamp(dot(surf_n, half_v), 0.0, 1.0);
	float spec_broad = pow(ndh, 36.0);
	float spec_sharp = pow(ndh, 128.0);
	float sparkle = smoothstep(0.76, 0.95, n_fine) * (0.28 + 0.55 * layer2);
	col += vec3(1.0, 0.97, 0.88) * (spec_broad * 0.34 + spec_sharp * 0.52 + sparkle * 0.22) * (1.0 - foam * 0.5);

	// v0.4.3: Render opaque to avoid full-screen alpha blending overdraw on mobile tile GPUs.
	// Shallow shoal translucency is baked into ALBEDO as a warm sunlit gravel-bed tint.
	vec3 shallow_bed = vec3(0.54, 0.56, 0.42);
	col = mix(col, shallow_bed, shallow_blend * 0.42 * (1.0 - foam * 0.7) * clamp(opacity, 0.4, 1.0));
	ALBEDO = col;
}
