class_name Quality
## Three presets. Resolution scale matters most on a weak graphics card.

const NAMES: Array[String] = ["Low", "Medium", "High"]


static func apply(level: int, viewport: Viewport, lights: LightDirector, ink: MeshInstance3D) -> void:
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if level < 2 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = [0.67, 0.85, 1.0][level]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level == 0 else Viewport.SCREEN_SPACE_AA_SMAA
	viewport.positional_shadow_atlas_size = [1024, 2048, 2048][level]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 3072][level], true)
	lights.shadow_lights = [0, 1, 2][level]
	EffectPool.density = [0.55, 0.85, 1.0][level]
	ink.visible = true
