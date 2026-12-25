shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float leaf = 0.5;
uniform vec3 tint = vec3(1.0);
void fragment() {
	vec4 c = texture(color_map, UV);
	float mip = textureQueryLod(color_map, UV).x;
	ALPHA = c.a * (1.0 + max(mip, 0.0) * 0.25);   // keeps far leaves from thinning out
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 arm = texture(arm_map, UV).rgb;
	ALBEDO = c.rgb * tint;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	if (!FRONT_FACING) NORMAL = -NORMAL;          // baked crown normals count, not the card side
	AO = arm.r;
	ROUGHNESS = max(arm.g, 0.55);
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * leaf;
}
