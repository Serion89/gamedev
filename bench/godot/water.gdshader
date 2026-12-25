shader_type spatial;
render_mode specular_schlick_ggx, ambient_light_disabled;
uniform sampler2D mirror : source_color, filter_linear;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec2 wave(vec2 p, float t) {
	vec2 a = texture(waves, p * 0.055 + t * vec2(0.010, 0.006)).xy;
	vec2 b = texture(waves, p * 0.17 - t * vec2(0.013, 0.019)).xy;
	vec2 c = texture(waves, p * 0.61 + t * vec2(-0.03, 0.022)).xy;
	return ((a + b * 0.8 + c * 0.45) * 2.0 - 2.25) * 0.55;
}
void fragment() {
	float dist = length(VERTEX);
	vec2 bump = wave(world.xz, TIME) * 0.5;
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float thick = max(0.0, -v.z / v.w + VERTEX.z);
	vec2 uv2 = SCREEN_UV + bump * 0.03 * clamp(thick, 0.0, 1.0) / (1.0 + dist * 0.1);
	raw = texture(depth_tex, uv2).r;
	vec4 v2 = INV_PROJECTION_MATRIX * vec4(uv2 * 2.0 - 1.0, raw, 1.0);
	float thick2 = -v2.z / v2.w + VERTEX.z;
	if (thick2 < 0.0) { uv2 = SCREEN_UV; thick2 = thick; }
	vec3 below = texture(screen, uv2).rgb;
	vec3 water = mix(vec3(0.010, 0.022, 0.018), below, exp(-thick2 * vec3(1.15, 0.62, 0.8)));
	vec2 push = vec2(bump.x, bump.y * 1.6) * 0.030 / (1.0 + dist * 0.015);
	vec3 refl = texture(mirror, clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + push, 0.001, 0.999)).rgb;
	vec3 n = normalize(vec3(bump.x * 0.22, 1.0, bump.y * 0.22));
	float facing = clamp(dot(normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), n), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	ALBEDO = vec3(0.0);
	EMISSION = mix(water, refl, fres) * smoothstep(0.0, 0.03, thick) + below * (1.0 - smoothstep(0.0, 0.03, thick));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.08;
	SPECULAR = 0.5;
}
