extends Node3D
## 昼夜与写实环境光
## 上游 GTA-Mobile 的 simple_day_night.gd，增强为：
## - PanoramaSkyMaterial + 项目自带 HDRI（CC0）做 IBL 天光
## - ACES 色调映射、随昼夜变化的曝光与雾
## - 低角度暖色太阳、更真实的能量/环境光曲线

@export var day_length_seconds : float = 600.0

const HDRI_PATH = "res://addons/scene_texture/StinsonBeach.hdr"

var time_passed : float = 0.0

@onready var sun : DirectionalLight3D = null
var moon : DirectionalLight3D = null
@onready var env : WorldEnvironment = null

func _ready():
	if has_node("FadeTransition"):
		$FadeTransition.visible = true
		$FadeTransition/AnimationPlayer.play("fade_out")
	# Start at roughly 12:00 PM (Noon) so it's bright immediately
	time_passed = day_length_seconds * 0.5

	# Grab existing sun
	for child in get_children():
		if child is DirectionalLight3D and child.name != "Moon":
			sun = child
			break

	if not sun:
		sun = DirectionalLight3D.new()
		add_child(sun)

	# Spawn Moon (Guaranteed to be LIGHT1 for the sky shader)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.6, 0.8, 1.0)
	moon.light_energy = 0.0
	moon.shadow_enabled = true
	add_child(moon)

	# Grab environment
	for child in get_children():
		if child is WorldEnvironment:
			env = child
			break

	if env and env.environment:
		var new_sky = Sky.new()

		if get_node("/root/GlobalSettings").use_sky_shader:
			# 风格化天空（选项菜单可切回）
			var mat = ShaderMaterial.new()
			mat.shader = load("res://sky.gdshader")
			mat.set_shader_parameter("day_top_color", Color(0.1, 0.6, 1.0))
			mat.set_shader_parameter("day_bottom_color", Color(0.4, 0.8, 1.0))
			mat.set_shader_parameter("sunset_top_color", Color(0.7, 0.75, 1.0))
			mat.set_shader_parameter("sunset_bottom_color", Color(1.0, 0.5, 0.7))
			mat.set_shader_parameter("night_top_color", Color(0.02, 0.0, 0.04))
			mat.set_shader_parameter("night_bottom_color", Color(0.1, 0.0, 0.2))
			mat.set_shader_parameter("horizon_color", Color(0.0, 0.7, 0.8))
			mat.set_shader_parameter("horizon_blur", 0.5)
			mat.set_shader_parameter("sun_color", Color(10.0, 8.0, 1.0))
			mat.set_shader_parameter("sun_sunset_color", Color(10.0, 0.0, 0.0))
			mat.set_shader_parameter("moon_color", Color(1.0, 0.95, 0.7))
			mat.set_shader_parameter("clouds_speed", 2.0)
			mat.set_shader_parameter("clouds_scale", 3.0)
			mat.set_shader_parameter("clouds_cutoff", 0.3)
			mat.set_shader_parameter("clouds_fuzziness", 0.5)
			mat.set_shader_parameter("stars_texture", load("res://Textures/stars.png"))
			mat.set_shader_parameter("stars_speed", 1.0)
			new_sky.sky_material = mat
		else:
			# 写实天空：HDRI 全景 + 天光；加载失败时退回程序化天空
			var panorama = load(HDRI_PATH)
			if panorama is Texture2D:
				var pano_mat = PanoramaSkyMaterial.new()
				pano_mat.panorama = panorama
				new_sky.sky_material = pano_mat
			else:
				var proc_mat = ProceduralSkyMaterial.new()
				proc_mat.sky_top_color = Color(0.12, 0.30, 0.60)
				proc_mat.sky_horizon_color = Color(0.72, 0.80, 0.88)
				proc_mat.ground_bottom_color = Color(0.16, 0.17, 0.15)
				proc_mat.ground_horizon_color = Color(0.42, 0.42, 0.38)
				new_sky.sky_material = proc_mat

		env.environment.sky = new_sky
		env.environment.background_mode = Environment.BG_SKY
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.environment.tonemap_exposure = 1.0
		env.environment.glow_enabled = true
		env.environment.glow_intensity = 0.35
		env.environment.fog_enabled = true
		env.environment.fog_density = 0.0016
		env.environment.fog_light_color = Color(0.66, 0.74, 0.82)

	# Apply shadow settings
	if sun:
		sun.shadow_enabled = get_node("/root/GlobalSettings").shadows_enabled
		sun.directional_shadow_max_distance = 120.0
	if moon:
		moon.shadow_enabled = get_node("/root/GlobalSettings").shadows_enabled
		moon.directional_shadow_max_distance = 120.0

func _process(delta: float) -> void:
	if not sun or not moon or not env or not env.environment: return

	time_passed += delta
	var cycle_progress = fmod(time_passed, day_length_seconds) / day_length_seconds

	# Time of day from 0 to 24 (6:00 is 0.25, 12:00 is 0.5, 18:00 is 0.75, 24:00 is 1.0)
	var time_of_day = cycle_progress * 24.0

	# Set global shader uniform for Streetlight.gdshader (Turns off lights during the day!)
	RenderingServer.global_shader_parameter_set("Time", time_of_day)

	# Pass time to sky shader to animate clouds and stars
	if env.environment.sky and env.environment.sky.sky_material is ShaderMaterial:
		env.environment.sky.sky_material.set_shader_parameter("overwritten_time", time_of_day * 100.0)

	# Rotations
	var angle = (cycle_progress - 0.25) * PI * 2.0

	sun.rotation.x = -angle
	sun.rotation.y = PI / 4.0
	sun.rotation.z = 0.0

	moon.rotation.x = -angle + PI
	moon.rotation.y = PI / 4.0
	moon.rotation.z = 0.0

	# Light energies
	var sun_height = -sun.global_transform.basis.z.y
	var moon_height = -moon.global_transform.basis.z.y
	var day = clampf(sun_height * 3.0, 0.0, 1.0)

	sun.light_energy = smoothstep(-0.1, 0.1, sun_height) * 2.2
	# 低角度暖光：日出日落偏橙，正午偏白
	sun.light_color = Color(1.0, 0.97, 0.90).lerp(Color(1.0, 0.55, 0.28), clampf(1.0 - sun_height * 4.0, 0.0, 1.0))
	moon.light_energy = smoothstep(-0.1, 0.1, moon_height) * 0.45

	# 天光能量、曝光、雾色随昼夜联动
	env.environment.ambient_light_energy = lerp(0.06, 1.0, day)
	env.environment.tonemap_exposure = lerp(0.65, 1.05, day)
	env.environment.fog_light_color = Color(0.20, 0.22, 0.30).lerp(Color(0.66, 0.74, 0.82), day)
	env.environment.fog_density = lerp(0.0011, 0.0018, day)
