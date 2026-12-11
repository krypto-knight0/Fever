extends Node3D

# One explosion: a flash of light, a fireball, sparks, flying splinters and a
# puff of smoke. A scene keeps a few and reuses them with boom().
const Aura=preload("res://scripts/power_aura.gd")
const Settings=preload("res://scripts/settings.gd")
var fire=CPUParticles3D.new()
var sparks=CPUParticles3D.new()
var splinters=CPUParticles3D.new()
var smoke=CPUParticles3D.new()
var flash=OmniLight3D.new()
var flash_tween:Tween

static var smoke_material:StandardMaterial3D
static var splinter_material:StandardMaterial3D

func _init():
	var glow=Aura.mote()
	if not smoke_material:
		smoke_material=glow.duplicate()
		smoke_material.blend_mode=BaseMaterial3D.BLEND_MODE_MIX
		smoke_material.albedo_color=Color.WHITE
		splinter_material=StandardMaterial3D.new()
		splinter_material.vertex_color_use_as_albedo=true
		splinter_material.roughness=.9
	setup(fire,22,.55,1.0,glow,QuadMesh.new(),Vector2(2.4,5.4),180,Vector3(0,3.0,0))
	fire.mesh.size=Vector2.ONE*.95
	fire.damping_min=5.0
	fire.damping_max=7.0
	fire.scale_amount_curve=swell(.5,.25)
	fire.color_ramp=ramp([Color(1.0,.95,.78,.8),Color(1.0,.7,.3,.62),Color(.95,.34,.1,.42),Color(.5,.1,.04,0)],[0,.18,.5,1])
	setup(sparks,18,.5,.6,glow,QuadMesh.new(),Vector2(6.0,10.5),75,Vector3(0,-11,0))
	sparks.mesh.size=Vector2.ONE*.16
	sparks.color_ramp=ramp([Color("fff6c8"),Color(1.0,.6,.2,.9),Color(1.0,.4,.1,0)],[0,.5,1])
	var chip=BoxMesh.new()
	chip.size=Vector3(.2,.07,.32)
	setup(splinters,14,1.1,.25,splinter_material,chip,Vector2(4.5,8.5),62,Vector3(0,-17,0))
	splinters.angular_velocity_min=-540
	splinters.angular_velocity_max=540
	splinters.particle_flag_rotate_y=true
	splinters.scale_amount_min=.6
	splinters.scale_amount_max=1.4
	splinters.color_initial_ramp=ramp([Color("6b4630"),Color("a4734a"),Color("8f8f96")],[0,.6,1])
	setup(smoke,10,1.4,.5,smoke_material,QuadMesh.new(),Vector2(.8,2.2),180,Vector3(0,1.6,0))
	smoke.mesh.size=Vector2.ONE*1.5
	smoke.damping_min=1.5
	smoke.damping_max=2.5
	smoke.scale_amount_curve=swell(.4,.35,1.0)
	smoke.color_ramp=ramp([Color(.32,.29,.27,0),Color(.32,.29,.27,.55),Color(.5,.48,.46,0)],[0,.25,1])
	flash.light_color=Color("ffb45e")
	flash.omni_range=5.0
	flash.light_energy=0.0
	flash.shadow_enabled=false
	add_child(flash)

func setup(p,amount,life,explosive,material,mesh,speed,spread,gravity):
	p.one_shot=true
	p.emitting=false
	p.amount=amount
	p.lifetime=life
	p.explosiveness=explosive
	p.randomness=.4
	# The whole blast moves as one, so it can ride along with the road.
	p.local_coords=true
	p.mesh=mesh
	p.material_override=material
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius=.35
	p.direction=Vector3.UP
	p.spread=spread
	p.initial_velocity_min=speed.x
	p.initial_velocity_max=speed.y
	p.gravity=gravity
	add_child(p)

static func swell(start,peak_at,finish=0.0):
	var c=Curve.new()
	c.add_point(Vector2(0,start))
	c.add_point(Vector2(peak_at,1))
	c.add_point(Vector2(1,finish))
	return c

static func ramp(colors,offsets):
	var g=Gradient.new()
	g.offsets=PackedFloat32Array(offsets)
	g.colors=PackedColorArray(colors)
	return g

# Sets one off here, `size` times its usual size.
func boom(at,size=1.0):
	visible=true
	position=at
	scale=Vector3.ONE*size
	var full=Settings.values.particles
	for p in [fire,sparks,splinters,smoke]:
		if (p==sparks or p==smoke) and not full: continue
		p.restart()
		p.emitting=true
	if flash_tween and flash_tween.is_valid(): flash_tween.kill()
	flash.light_energy=1.6
	flash_tween=create_tween()
	flash_tween.tween_property(flash,"light_energy",0.0,.25)

# Gone at once, as when a round is left mid-blast. Hidden rather than stopped:
# restarting a one-shot emitter would set it off again.
func quiet():
	visible=false
	for p in [fire,sparks,splinters,smoke]: p.emitting=false
	if flash_tween and flash_tween.is_valid(): flash_tween.kill()
	flash.light_energy=0.0
