// Light comes from a bake: a map on UV2, or one value per vertex for small dense things.
// Only the direct sun and the reflections are worked out while playing.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D light_map : hint_default_black, filter_linear;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform bool metal_from_tex = false;
uniform float normal_scale = 1.0;
uniform bool per_vertex = false;
uniform vec3 light_tint = vec3(1.0);
uniform float cut = 0.0;      // alpha test for leaves
uniform float glow = 0.0;     // bulb

void fragment() {
	vec4 tex = texture(albedo_tex, UV) * albedo_color;
	if (cut > 0.0 && tex.a < cut) discard;
	vec4 arm = texture(rough_tex, UV);
	float m = metal_from_tex ? arm.b * metal : metal;
	vec3 light = per_vertex ? pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * 16.0 : texture(light_map, UV2).rgb;
	light *= light_tint;
	ALBEDO = tex.rgb;
	METALLIC = m;
	ROUGHNESS = clamp(arm.g * rough, 0.05, 1.0);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	// no mirror light in corners the bake found dark
	SPECULAR = 0.5 * clamp(dot(light, vec3(0.333)) * 4.0, 0.0, 1.0);
	EMISSION = tex.rgb * (1.0 - m) * light + tex.rgb * glow;
}
