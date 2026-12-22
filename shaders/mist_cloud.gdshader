// Keersy River Race v0.3.1: Soft radial billowing waterfall mist / spray cloud.
// WebGL2 / gl_compatibility safe.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 mist_color : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform float density : hint_range(0.05, 0.9) = 0.42;
uniform float drift_speed : hint_range(0.1, 3.0) = 0.85;
uniform float phase_offset = 0.0;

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
	// Camera-facing billboard so mist puffs look volumetric from every approach angle
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float t = TIME * drift_speed + phase_offset;

	float wisp1 = vnoise(UV * 3.8 + vec2(t * 0.35, -t * 0.65));
	float wisp2 = vnoise(UV * 7.2 + vec2(-t * 0.45, -t * 0.95));
	float wisps = wisp1 * 0.62 + wisp2 * 0.38;

	float radial = smoothstep(1.0, 0.08, r + (wisps - 0.5) * 0.38);
	float alpha = radial * radial * density * (0.65 + 0.55 * wisps);

	ALBEDO = mist_color.rgb;
	ALPHA = clamp(alpha, 0.0, 0.85);
}
