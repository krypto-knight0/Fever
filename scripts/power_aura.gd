extends CPUParticles3D

var wisp=ShaderMaterial.new()
var flare_tween:Tween

func _ready():
	emitting=false
	local_coords=true
	lifetime=.55
	preprocess=.35
	randomness=.35
	emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	emission_sphere_radius=.28
	direction=Vector3.UP
	spread=32
	gravity=Vector3.ZERO
	initial_velocity_min=.35
	initial_velocity_max=.85
	angular_velocity_min=-110
	angular_velocity_max=110
	scale_amount_min=.55
	scale_amount_max=1.2
	var falloff=Curve.new()
	falloff.add_point(Vector2(0,.2))
	falloff.add_point(Vector2(.22,1))
	falloff.add_point(Vector2(1,0))
	scale_amount_curve=falloff
	var spark=SphereMesh.new()
	spark.radius=.050
	spark.height=.18
	spark.radial_segments=4
	spark.rings=1
	mesh=spark
	var glow=StandardMaterial3D.new()
	glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo=true
	glow.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material_override=glow
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shell=MeshInstance3D.new()
	var ring=CylinderMesh.new()
	ring.top_radius=.48
	ring.bottom_radius=.35
	ring.height=.7
	ring.radial_segments=28
	ring.rings=1
	ring.cap_top=false
	ring.cap_bottom=false
	shell.mesh=ring
	wisp.shader=preload("res://scripts/shaders/power_aura.gdshader")
	shell.material_override=wisp
	shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)

func set_grade(tier,tint):
	emitting=tier>0
	if not emitting:
		visible=false
		return
	visible=true
	emitting=preload("res://scripts/settings.gd").values.particles
	if emitting: amount=7+6*tier
	emission_sphere_radius=.23+.055*tier
	wisp.set_shader_parameter("tier",float(tier))
	wisp.set_shader_parameter("tint",tint)
	var colors=Gradient.new()
	colors.offsets=PackedFloat32Array([0,.16,.48,1])
	colors.colors=PackedColorArray([Color(tint,0),tint.lightened(.68),Color(tint,.9),Color(tint.darkened(.18),0)])
	color_ramp=colors
	if emitting: restart()
func flare(count):
	if flare_tween and flare_tween.is_valid(): flare_tween.kill()
	var peak=minf(1.0,.48+.15*count)
	wisp.set_shader_parameter("flare",peak)
	flare_tween=create_tween()
	flare_tween.tween_method(func(v): wisp.set_shader_parameter("flare",v),peak,0.0,.24)
