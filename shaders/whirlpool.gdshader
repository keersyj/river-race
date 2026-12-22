// Keersy River Race v0.3.1: True 3D concave water vortex funnel with differential-speed
// logarithmic spiral foam ribbons and seamless outer alpha feathering.
// WebGL2 / gl_compatibility safe.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float spin_dir = 1.0; // +1.0 CCW, -1.0 CW
uniform vec4 rim_color : source_color = vec4(0.06, 0.54, 0.64, 1.0);
uniform vec4 mid_color : source_color = vec4(0.02, 0.30, 0.42, 1.0);
uniform vec4 core_color : source_color = vec4(0.004, 0.05, 0.12, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.68, 0.88, 0.99, 1.0);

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
	// Subtle live wave agitation along the funnel wall
	float wave = sin(ang * 4.0 - log(max(r, 0.06)) * 5.0 - TIME * spin_dir * 3.8) * 0.06;
	VERTEX.y += wave * smoothstep(1.0, 0.2, r) * smoothstep(0.05, 0.3, r);
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = clamp(length(p), 0.0, 1.1);
	float theta = atan(p.y, p.x);

	// Differential angular speed: spins noticeably faster near the core than the outer rim!
	float omega = spin_dir * (1.2 + 3.4 / (r + 0.24));
	float rot_theta = theta - TIME * omega * 0.55;

	// Logarithmic spiral coordinates for natural fluid vortex arms
	float log_r = log(max(r, 0.035));
	vec2 sp_uv1 = vec2(rot_theta * 1.8 - log_r * 2.2 * spin_dir, r * 4.5 - TIME * 0.8);
	vec2 sp_uv2 = vec2(rot_theta * 3.2 - log_r * 3.8 * spin_dir + 5.1, r * 8.0 - TIME * 1.3);

	float n1 = vnoise(sp_uv1);
	float n2 = vnoise(sp_uv2);
	float turb = n1 * 0.62 + n2 * 0.38;

	// Primary + secondary logarithmic spiral foam ribbons
	float arm1 = 0.5 + 0.5 * sin(theta * 5.0 - log_r * 7.2 * spin_dir - TIME * spin_dir * 4.2 + turb * 2.6);
	float arm2 = 0.5 + 0.5 * sin(theta * 8.0 - log_r * 11.5 * spin_dir - TIME * spin_dir * 6.4 - n2 * 2.2);
	float ribbon1 = smoothstep(0.68, 0.94, arm1) * smoothstep(0.10, 0.32, r) * smoothstep(0.96, 0.68, r);
	float ribbon2 = smoothstep(0.74, 0.96, arm2) * smoothstep(0.08, 0.28, r) * smoothstep(0.92, 0.55, r);

	// Agitated slingshot boost rim crest around r = 0.72..0.88
	float rim_band = exp(-pow((r - 0.80) / 0.11, 2.0));
	float rim_foam = rim_band * smoothstep(0.42, 0.78, turb) * 0.72;

	// Swirling throat foam collar right above the dark abyssal eye
	float throat_ring = exp(-pow((r - 0.20) / 0.09, 2.0)) * (0.45 + 0.55 * arm2);

	float foam = clamp(max(max(ribbon1 * 0.90, ribbon2 * 0.65), max(rim_foam, throat_ring * 0.75)), 0.0, 1.0);

	// Rich depth colour gradient: sunlit turquoise rim -> deep emerald -> dark abyssal navy core
	vec3 col = mix(core_color.rgb, mid_color.rgb, smoothstep(0.08, 0.48, r));
	col = mix(col, rim_color.rgb, smoothstep(0.45, 0.88, r));
	// Add swirling aqua current contrast inside the funnel walls
	col += vec3(0.04, 0.22, 0.26) * arm1 * smoothstep(0.12, 0.55, r) * smoothstep(0.95, 0.55, r);
	col = mix(col, foam_color.rgb, foam);

	// Subtle Fresnel sky reflection on the sloped funnel walls
	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(NORMAL, view_dir), 0.0, 1.0), 3.0);
	col = mix(col, sky_tint.rgb, fres * 0.35 * smoothstep(0.12, 0.5, r));

	// Crisp sun glints on spinning ripples
	float glint = smoothstep(0.80, 0.96, n2) * smoothstep(0.15, 0.75, r) * smoothstep(0.95, 0.70, r);
	col += vec3(0.95, 0.99, 1.0) * glint * 0.28;

	// Seamless outer edge feathering (ZERO hard circular disc outline!)
	float outer_alpha = smoothstep(1.0, 0.74, r + (turb - 0.5) * 0.14);
	// Core is fully opaque so you see the deep dark vortex throat clearly
	float alpha = clamp(max(outer_alpha * 0.96, smoothstep(0.45, 0.15, r)), 0.0, 1.0);

	ALBEDO = col;
	ALPHA = alpha;
}
