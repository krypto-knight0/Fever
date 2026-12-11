extends CPUParticles3D

# The infantry's power, in the warrior's element, growing with the grade:
#   Fire     flames licking upward, with embers.
#   Water    droplets swirling round, with shards of ice in orbit.
#   Thunder  crackling bolts of lightning, with spitting sparks.
#   Colorless soft motes of light.
# This emitter carries the main particles. A faint swirl of wisps runs round it in
# the element's color, and each element adds its own extra piece.
const FIRE=0
const WATER=1
const THUNDER=2
const PALETTES=[
	[Color("fff3b0"),Color("ffb23e"),Color("f2552c"),Color("7a1d12")],
	[Color("e8fbff"),Color("7fd6ff"),Color("2a8de6"),Color("1b4f9e")],
	[Color("f4fff2"),Color("9dffd8"),Color("3fe0b0"),Color("1f7a8f")],
	[Color("ffffff"),Color("e6e0f2"),Color("b9add0"),Color("8a7fa3")]]
var element=3
# Above zero, the aura rises from a ring this wide instead of round its center: a
# halo round the warrior, outside the figure that would hide it.
var halo=0.0
var wisp=ShaderMaterial.new()
var flare_tween:Tween
var shell=MeshInstance3D.new()
var shards:CPUParticles3D
var bolts:MeshInstance3D
var bolt_mesh:ImmediateMesh
var bolt_material:StandardMaterial3D
var bolt_clock=0.0
var bolt_count=0
var rng=RandomNumberGenerator.new()

static var mote_material:StandardMaterial3D
static var ice_material:StandardMaterial3D

# A round glow that fades to nothing at its edge, added onto whatever is behind it.
static func mote():
	if mote_material: return mote_material
	var falloff=Gradient.new()
	falloff.offsets=PackedFloat32Array([0,.25,1])
	falloff.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.55),Color(1,1,1,0)])
	var glow=GradientTexture2D.new()
	glow.gradient=falloff
	glow.fill=GradientTexture2D.FILL_RADIAL
	glow.fill_from=Vector2(.5,.5)
	glow.fill_to=Vector2(.5,0)
	glow.width=32
	glow.height=32
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale=true
	m.vertex_color_use_as_albedo=true
	m.albedo_texture=glow
	mote_material=preload("res://scripts/bloom.gd").shine(m,1.8)
	return m

# Clear, pale ice that catches the light.
static func ice():
	if ice_material: return ice_material
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color=Color(.9,.98,1.0,.82)
	m.emission_enabled=true
	m.emission=Color("7fd6ff")
	m.emission_energy_multiplier=.45
	m.roughness=.15
	m.metallic_specular=.9
	ice_material=m
	return m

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

func _ready():
	emitting=false
	local_coords=false
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dot=QuadMesh.new()
	dot.size=Vector2.ONE*.085
	mesh=dot
	material_override=mote()
	var ring=CylinderMesh.new()
	ring.top_radius=.46
	ring.bottom_radius=.36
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
	style()
	set_process(false)

# Shapes the main particles, and adds the element's extra piece.
func style():
	scale_amount_curve=swell(0,.25)
	tangential_accel_min=0
	tangential_accel_max=0
	radial_accel_min=0
	radial_accel_max=0
	damping_min=0
	damping_max=0
	match element:
		FIRE:
			# Tongues of flame: quick, rising, shrinking as they cool.
			lifetime=.55
			randomness=.4
			emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
			direction=Vector3.UP
			spread=18
			gravity=Vector3(0,2.6,0)
			initial_velocity_min=.25
			initial_velocity_max=.6
			scale_amount_min=1.1
			scale_amount_max=2.0
			scale_amount_curve=swell(.6,.15)
			# Taller than wide, so each one reads as a tongue of flame.
			mesh.size=Vector2(.1,.19)
		WATER:
			# Droplets swept round the blade in a current.
			lifetime=1.0
			randomness=.4
			emission_shape=CPUParticles3D.EMISSION_SHAPE_RING
			emission_ring_axis=Vector3.UP
			emission_ring_height=.4
			emission_ring_inner_radius=.25
			direction=Vector3.UP
			spread=30
			gravity=Vector3(0,.3,0)
			initial_velocity_min=.15
			initial_velocity_max=.35
			tangential_accel_min=2.6
			tangential_accel_max=3.6
			radial_accel_min=-1.2
			radial_accel_max=-.6
			scale_amount_min=.6
			scale_amount_max=1.2
			mesh.size=Vector2.ONE*.08
			add_shards()
		THUNDER:
			# Sparks that spit out in every direction and die fast.
			lifetime=.28
			randomness=.6
			emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
			direction=Vector3.UP
			spread=180
			gravity=Vector3(0,-3,0)
			initial_velocity_min=1.2
			initial_velocity_max=2.6
			scale_amount_min=.35
			scale_amount_max=.8
			mesh.size=Vector2.ONE*.07
			add_bolts()
		_:
			lifetime=1.05
			randomness=.5
			emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
			direction=Vector3.UP
			spread=40
			gravity=Vector3(0,.35,0)
			initial_velocity_min=.12
			initial_velocity_max=.42
			tangential_accel_min=.6
			tangential_accel_max=1.4
			damping_min=.2
			damping_max=.5
			scale_amount_min=.55
			scale_amount_max=1.25
			mesh.size=Vector2.ONE*.085
	if halo>0:
		emission_shape=CPUParticles3D.EMISSION_SHAPE_RING
		emission_ring_axis=Vector3.UP
		emission_ring_height=.5
		emission_ring_radius=halo
		emission_ring_inner_radius=halo*.85
	preprocess=lifetime*.6

# Slivers of ice circling the blade, catching the light as they turn.
func add_shards():
	shards=CPUParticles3D.new()
	var sliver=PrismMesh.new()
	sliver.size=Vector3(.05,.17,.035)
	shards.mesh=sliver
	shards.material_override=ice()
	shards.local_coords=true
	shards.lifetime=1.3
	shards.randomness=.3
	shards.emission_shape=CPUParticles3D.EMISSION_SHAPE_RING
	shards.emission_ring_axis=Vector3.UP
	shards.emission_ring_height=.35
	shards.emission_ring_radius=halo if halo>0 else .34
	shards.emission_ring_inner_radius=halo*.85 if halo>0 else .28
	shards.direction=Vector3.UP
	shards.spread=10
	shards.gravity=Vector3.ZERO
	shards.initial_velocity_min=.05
	shards.initial_velocity_max=.15
	shards.tangential_accel_min=1.8
	shards.tangential_accel_max=2.4
	shards.radial_accel_min=-.5
	shards.radial_accel_max=-.3
	shards.angular_velocity_min=-160
	shards.angular_velocity_max=160
	shards.particle_flag_rotate_y=true
	shards.scale_amount_min=.6
	shards.scale_amount_max=1.2
	shards.scale_amount_curve=swell(0,.2)
	shards.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shards.emitting=false
	add_child(shards)

# Jagged bolts redrawn many times a second, flat to the camera.
func add_bolts():
	bolt_mesh=ImmediateMesh.new()
	bolts=MeshInstance3D.new()
	bolts.mesh=bolt_mesh
	bolt_material=StandardMaterial3D.new()
	bolt_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	bolt_material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	bolt_material.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	bolt_material.no_depth_test=false
	bolt_material.vertex_color_use_as_albedo=true
	bolt_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	bolts.material_override=bolt_material
	bolts.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bolts)
	rng.randomize()

func set_grade(tier,_tint=Color.WHITE):
	emitting=tier>0
	if not emitting:
		visible=false
		set_process(false)
		if shards: shards.emitting=false
		if bolt_mesh: bolt_mesh.clear_surfaces()
		return
	visible=true
	var full=preload("res://scripts/settings.gd").values.particles
	emitting=full
	var colors=PALETTES[clampi(element,0,PALETTES.size()-1)]
	match element:
		FIRE: if full: amount=14+12*tier
		THUNDER: if full: amount=10+10*tier
		_: if full: amount=10+8*tier
	emission_sphere_radius=.16+.05*tier
	emission_ring_radius=halo if halo>0 else .3+.05*tier
	wisp.set_shader_parameter("tier",float(tier))
	wisp.set_shader_parameter("tint",colors[2])
	color_ramp=ramp([Color(colors[0],0),Color(colors[0],.95),Color(colors[1],.7),Color(colors[2],0)],[0,.15,.55,1])
	if element==FIRE:
		color_ramp=ramp([Color(colors[0],0),Color(colors[0],.95),Color(colors[1],.8),Color(colors[2],.5),Color(colors[3],0)],[0,.1,.35,.7,1])
	# A halo is spread round a wider ring, so it needs more to read as one.
	if halo>0 and full: amount=roundi(amount*1.5)
	if shards:
		shards.amount=3+2*tier
		shards.emitting=full
		if full: shards.restart()
	bolt_count=tier+(2 if halo>0 else 0)
	set_process(element==THUNDER)
	if emitting: restart()

func flare(count):
	if flare_tween and flare_tween.is_valid(): flare_tween.kill()
	var peak=minf(1.0,.48+.15*count)
	wisp.set_shader_parameter("flare",peak)
	flare_tween=create_tween()
	flare_tween.tween_method(func(v): wisp.set_shader_parameter("flare",v),peak,0.0,.24)
	if element==THUNDER: bolt_clock=0.0

func _process(dt):
	if not bolts: return
	bolt_clock-=dt
	if bolt_clock>0: return
	# A new crackle every few frames, each bolt living only until the next.
	bolt_clock=rng.randf_range(.05,.09)
	draw_bolts()

func draw_bolts():
	bolt_mesh.clear_surfaces()
	var camera=get_viewport().get_camera_3d() if is_inside_tree() else null
	if not camera or bolt_count<=0: return
	var colors=PALETTES[THUNDER]
	var eye=global_transform.affine_inverse()*camera.global_position
	bolt_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in bolt_count+1:
		var start=Vector3(rng.randf_range(-.08,.08),rng.randf_range(-.25,.1),rng.randf_range(-.08,.08))
		if halo>0: start=Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*halo+Vector3.UP*rng.randf_range(-.25,.25)
		var reach=Vector3(rng.randf_range(-1,1),rng.randf_range(-.2,1.0),rng.randf_range(-1,1)).normalized()*rng.randf_range(.3,.5+.06*bolt_count)
		var points=[start]
		for i in range(1,6):
			var along=start+reach*i/5.0
			points.append(along+Vector3(rng.randf_range(-.06,.06),rng.randf_range(-.06,.06),rng.randf_range(-.06,.06)))
		for i in points.size()-1:
			var a=points[i]
			var c=points[i+1]
			var side=(c-a).cross(eye-a).normalized()
			var fade=1.0-float(i)/points.size()
			for layer in [[.045,Color(colors[2],.45*fade)],[.016,Color(colors[0],fade)]]:
				var w=side*layer[0]
				for p in [a-w,a+w,c+w,a-w,c+w,c-w]:
					bolt_mesh.surface_set_color(layer[1])
					bolt_mesh.surface_add_vertex(p)
	bolt_mesh.surface_end()
