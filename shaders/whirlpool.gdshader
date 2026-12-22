// Keersy River Race v0.3.3: Smoothly blended 3D concave water vortex funnel with feathery
// logarithmic spiral foam ribbons and wide fBM-broken outer alpha feathering.
// WebGL2 / gl_compatibility safe.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float spin_dir = 1.0;
uniform vec4 rim_color : source_color = vec4(0.06, 0.38, 0.45, 1.0);
uniform vec4 mid_color : source_color = vec4(0.03, 0.25, 0.34, 1.0);
uniform vec4 core_color : source_color = vec4(0.008, 0.06, 0.12, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.66, 0.85, 0.97, 1.0);

varying vec3 v_world_normal;
varying float v_r;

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
	float r = clamp(length(p), 0.0, 1.0);
	v_r = r;
	float ang = atan(p.y, p.x);
	float wave = sin(ang * 4.0 - log(max(r, 0.06)) * 5.0 - TIME * spin_dir * 3.6) * 0.055;
	VERTEX.y += wave * smoothstep(0.98, 0.25, r) * smoothstep(0.05, 0.30, r);
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = clamp(length(p), 0.0, 1.15);
	float theta = atan(p.y, p.x);

	float omega = spin_dir * (1.1 + 3.2 / (r + 0.25));
	float rot_theta = theta - TIME * omega * 0.52;
	float log_r = log(max(r, 0.035));

	vec2 sp_uv1 = vec2(rot_theta * 1.8 - log_r * 2.1 * spin_dir, r * 4.2 - TIME * 0.75);
	vec2 sp_uv2 = vec2(rot_theta * 3.3 - log_r * 3.6 * spin_dir + 5.1, r * 7.6 - TIME * 1.2);
	float n1 = vnoise(sp_uv1);
	float n2 = vnoise(sp_uv2);
	float turb = n1 * 0.62 + n2 * 0.38;

	// Feathery spiral foam ribbons (fading gently well before outer edge)
	float arm1 = 0.5 + 0.5 * sin(theta * 5.0 - log_r * 7.0 * spin_dir - TIME * spin_dir * 4.0 + turb * 2.8);
	float arm2 = 0.5 + 0.5 * sin(theta * 8.0 - log_r * 11.0 * spin_dir - TIME * spin_dir * 6.0 - n2 * 2.4);
	float ribbon1 = smoothstep(0.70, 0.95, arm1) * smoothstep(0.10, 0.32, r) * smoothstep(0.90, 0.48, r);
	float ribbon2 = smoothstep(0.74, 0.96, arm2) * smoothstep(0.08, 0.28, r) * smoothstep(0.86, 0.44, r);
	float rim_band = exp(-pow((r - 0.72) / 0.14, 2.0)) * smoothstep(0.46, 0.82, turb) * 0.48;
	float throat_ring = exp(-pow((r - 0.20) / 0.10, 2.0)) * (0.40 + 0.60 * arm2);
	float foam = clamp(max(max(ribbon1 * 0.78, ribbon2 * 0.54), max(rim_band, throat_ring * 0.68)), 0.0, 0.88);

	// Matches river_water.gdshader base palette & Fresnel sky reflection
	vec3 col = mix(core_color.rgb, mid_color.rgb, smoothstep(0.08, 0.52, r));
	col = mix(col, rim_color.rgb, smoothstep(0.42, 0.92, r));
	col += vec3(0.03, 0.15, 0.19) * arm1 * smoothstep(0.12, 0.50, r) * smoothstep(0.88, 0.46, r);
	col = mix(col, foam_color.rgb, foam);

	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(NORMAL, view_dir), 0.0, 1.0), 3.2);
	col = mix(col, sky_tint.rgb, fres * 0.42 * smoothstep(0.10, 0.55, r));

	float glint = smoothstep(0.80, 0.96, n2) * smoothstep(0.15, 0.70, r) * smoothstep(0.88, 0.52, r);
	col += vec3(1.0, 0.98, 0.92) * glint * 0.24;

	// Wide, organic noise-broken outer fade so the whirlpool melts invisibly into the river!
	float outer_alpha = smoothstep(0.98, 0.50, r + (turb - 0.5) * 0.24);
	float alpha = clamp(max(outer_alpha * 0.94, smoothstep(0.42, 0.14, r)), 0.0, 1.0);

	ALBEDO = col;
	ALPHA = alpha;
}
