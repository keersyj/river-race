// Keersy River Race v0.2.0: stylised 3D river water with unmistakably readable currents.
// Vibrant Mario-Kart-style water that runs on Forward+ and the GL Compatibility fallback:
// no screen-texture / depth-texture reads, only algebra, sin() and vertex colours.
//
// Mesh conventions (see src/river/thames_river_mesh.gd):
//   UV.x    = signed lateral across the channel (-1 left bank .. +1 right bank)
//   UV.y    = distance along the river centreline in metres
//   COLOR.r = local current speed / base flow / 2.5 (8-bit vertex colours)
//   COLOR.g = turbulence (0..1)

shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float water_detail : hint_range(0.0, 2.0) = 1.0;

uniform vec4 eddy_color : source_color = vec4(0.01, 0.19, 0.28, 1.0);
uniform vec4 deep_color : source_color = vec4(0.02, 0.30, 0.44, 1.0);
uniform vec4 mid_color : source_color = vec4(0.04, 0.52, 0.64, 1.0);
uniform vec4 bank_color : source_color = vec4(0.22, 0.78, 0.76, 1.0);
uniform vec4 fast_color : source_color = vec4(0.12, 0.78, 0.96, 1.0);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform vec4 sky_color : source_color = vec4(0.62, 0.84, 0.98, 1.0);

uniform float flow_speed_scale : hint_range(0.0, 4.0) = 1.35;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.42;
uniform float foam_start : hint_range(0.5, 1.0) = 0.83;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;

varying vec3 v_world_pos;
varying float v_speed;
varying float v_turb;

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
	float amp = 0.04 * (0.65 + 0.55 * v_speed) * (1.0 + 0.65 * v_turb);
	float w = sin(UV.y * 0.55 - TIME * 2.1 * flow_speed_scale * max(v_speed, 0.2) + UV.x * 2.2)
		+ 0.5 * sin(UV.y * 1.3 - TIME * 2.8 + UV.x * 5.0);
	VERTEX.y += amp * w;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float detail = clamp(water_detail, 0.0, 2.0);
	float lat = UV.x;
	float along = UV.y;
	float speed = max(v_speed, 0.05);
	float t = TIME * flow_speed_scale;

	// --- Flow-aligned ripples scrolling downstream at actual local current speed ---
	vec2 flow_uv = vec2(lat * 9.0, along);
	float scroll1 = t * 2.2 * speed;
	float scroll2 = t * 3.1 * speed;

	float r1 = sin(flow_uv.y * 0.9 - scroll1 + sin(flow_uv.x * 0.7 + t * 0.6) * 1.4);
	float r2 = sin(flow_uv.y * 1.7 - scroll2 * 1.1 - flow_uv.x * 0.55 + 2.1);
	float layer2 = smoothstep(0.0, 1.0, detail);
	float ripples = r1 * 0.6 + r2 * 0.4 * layer2;

	float layer3 = smoothstep(1.0, 2.0, detail);
	float fine = 0.0;
	if (layer3 > 0.001) {
		fine = value_noise(vec2(flow_uv.x * 1.3, flow_uv.y * 2.2 - scroll2 * 1.4)) - 0.5;
		fine += 0.5 * sin(flow_uv.y * 4.1 - scroll2 * 1.7 + flow_uv.x * 1.9);
	}
	ripples += fine * 0.45 * layer3;

	// --- Distinct Current Visuals: Fast Jet Streaks + Animated >>> Flow Chevrons ---
	float fast_amt = smoothstep(1.08, 1.72, speed);
	float slow_amt = smoothstep(0.82, 0.42, speed);

	// Elongated white/aqua rushing streaks in fast current lanes.
	float lane = fract(lat * 5.0 + 0.5) - 0.5;
	float streak_wave = sin(along * 0.55 - scroll2 * 1.35 + floor(lat * 5.0) * 2.3);
	float streak_mask = smoothstep(0.32, 0.04, abs(lane)) * smoothstep(0.25, 0.92, streak_wave);
	float fast_streaks = streak_mask * (0.25 + 0.75 * fast_amt);

	// Stylised >>> downstream current chevrons that clearly show fast outer bends & chutes!
	float chev_lane = fract(lat * 4.0) - 0.5;
	float chev_phase = fract((along - scroll1 * 1.15) * 0.14 - abs(chev_lane) * 1.35);
	float chev_line = smoothstep(0.18, 0.05, abs(chev_phase - 0.5)) * smoothstep(0.46, 0.25, abs(chev_lane));
	float chevrons = chev_line * smoothstep(0.95, 1.55, speed);

	// Slow inner-bend eddy swirl rings.
	float eddy_swirl = sin(along * 0.65 + t * 0.9 + sin(lat * 10.0) * 2.0) * 0.5 + 0.5;
	eddy_swirl = smoothstep(0.65, 0.95, eddy_swirl) * slow_amt;

	// --- Base colour: unmistakable contrast between fast cyan jets & deep calm eddies ---
	float edge = clamp(abs(lat), 0.0, 1.0);
	vec3 col = mix(deep_color.rgb, mid_color.rgb, smoothstep(0.0, 0.55, edge));
	col = mix(col, bank_color.rgb, smoothstep(0.60, 0.95, edge));
	col = mix(col, eddy_color.rgb, slow_amt * 0.72);
	col = mix(col, fast_color.rgb, fast_amt * 0.78);

	float bands = smoothstep(0.25, 0.75, ripples * 0.5 + 0.5);
	col += (bands - 0.5) * 0.18 * ripple_strength * 2.0;
	col += fast_streaks * 0.34 * vec3(0.75, 0.97, 1.0);
	col = mix(col, foam_color.rgb, clamp(chevrons * 0.55, 0.0, 0.6));
	col += eddy_swirl * 0.06 * vec3(0.2, 0.55, 0.52);

	col = mix(col, foam_color.rgb, clamp(v_turb - 0.30, 0.0, 0.45) * bands * 0.40);

	// --- Shoreline foam near the banks ---
	float foam_wobble = 0.025 * sin(along * 0.8 - t * 2.0) + 0.015 * sin(along * 2.3 + t * 1.3 + lat * 4.0) * (0.4 + 0.6 * layer2);
	float foam_edge = foam_start + foam_wobble;
	float foam = smoothstep(foam_edge, foam_edge + 0.06, edge);
	float lace = 0.5 + 0.5 * sin(along * 1.9 + t * 1.1 + sin(lat * 12.0) * 1.5);
	float inner_foam = smoothstep(foam_edge - 0.08, foam_edge, edge) * smoothstep(0.45, 0.9, lace) * 0.55;
	foam = max(foam, inner_foam);
	foam = max(foam, smoothstep(foam_edge - 0.12, foam_edge, edge) * clamp(v_turb - 0.3, 0.0, 0.5));
	col = mix(col, foam_color.rgb, clamp(foam, 0.0, 1.0));

	// --- Fresnel sky sheen ---
	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(NORMAL, view_dir), 0.0, 1.0), 3.0);
	col = mix(col, sky_color.rgb, fres * 0.45);

	float glint = smoothstep(0.80, 0.98, fine + 0.5) * layer3;
	col += glint * 0.25;

	ALBEDO = col;
	ALPHA = mix(opacity, 1.0, clamp(foam, 0.0, 1.0));
}
