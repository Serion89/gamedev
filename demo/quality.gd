# Low, mid, high and extreme for every demo scene. One place for all settings.
extends RefCounted

const LEVELS := ["low", "mid", "high", "extreme"]
static var level := 2          # index into LEVELS
static var optimise := false
static var upscale := "native" # native, bilinear, fsr1, fsr2
static var scale := 1.0
static var baked := false     # light comes from a lightmap, so no screen-space bounce on top


static func density() -> float:
	return [0.3, 0.65, 1.0, 1.6][level]


static func at_least(name: String) -> bool:
	return level >= LEVELS.find(name)


static func apply(view: Viewport, env: Environment, suns: Array) -> void:
	view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][level]
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level < 3 else Viewport.SCREEN_SPACE_AA_DISABLED
	view.anisotropic_filtering_level = [Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X][level]
	view.scaling_3d_scale = [0.67, 1.0, 1.0, 1.5][level]
	if upscale != "native":
		view.scaling_3d_mode = {"bilinear": Viewport.SCALING_3D_MODE_BILINEAR, "fsr1": Viewport.SCALING_3D_MODE_FSR, "fsr2": Viewport.SCALING_3D_MODE_FSR2}[upscale]
		view.scaling_3d_scale = scale
		view.msaa_3d = Viewport.MSAA_DISABLED
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 8192][level], level < 2)
	var soft: int = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA][level]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)
	view.positional_shadow_atlas_size = [1024, 2048, 4096, 8192][level]
	for sun in suns:
		sun.directional_shadow_max_distance = [30.0, 50.0, 80.0, 100.0][level] if sun.directional_shadow_max_distance > 25.0 else sun.directional_shadow_max_distance
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if level == 0 else (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if level == 1 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
		if level == 3:
			sun.light_angular_distance = 0.5
	env.ssao_enabled = level >= 1
	env.ssil_enabled = level >= 2 and not baked
	env.glow_enabled = level >= 1
	env.volumetric_fog_enabled = env.volumetric_fog_enabled and level >= 2
	env.ssr_enabled = level == 3
	env.sdfgi_enabled = env.sdfgi_enabled and level >= 2
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_ULTRA if level == 3 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, level < 3, 0.5, 2, 50, 300)
	RenderingServer.environment_set_volumetric_fog_volume_size(128 if level == 3 else 64, 128 if level == 3 else 64)
