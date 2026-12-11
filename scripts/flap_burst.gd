extends Node3D

# What a flap leaves in the air under a flier's feet: a hit of its own element, thrown
# down and out, and a ring going out from it.
#   Fire     a jet of flame from each foot, which pushes the flier up, and sparks.
#   Water    a puff of freezing cloud, with shards of ice bursting out of it.
#   Thunder  bolts cracking out to all sides, and sparks.
# It stays where it went off, so it falls behind, but the jets stay at the feet until
# they burn out (hold). Its x is the way the flier is going
# and its z faces the camera.
const Aura=preload("res://scripts/element_aura.gd")
const Power=preload("res://scripts/power_aura.gd")
const Ice=preload("res://scripts/ice_crystal.gd")
const FrostTrail=preload("res://scripts/frost_trail.gd")
const BoltTrail=preload("res://scripts/bolt_trail.gd")
const Bloom=preload("res://scripts/bloom.gd")
const RING_TIME=.28
const RING_WIDTH=1.45
# How fast the course goes by, in world units.
const DRIFT=3.6
const LENGTH=.8
const DOWN=Vector3(-.35,-1,0)
var element=0
var age=LENGTH
var parts=[]
var bolts
var ring=MeshInstance3D.new()
# Its own, so each fades by itself. They share the picture.
var ring_material:StandardMaterial3D
static var ring_picture:GradientTexture2D
static var ring_meshes={}
# The fire's jets. They burn this long, and reach this far.
const JET_TIME=.27
const JET_SIZE=Vector2(.5,1.15)
const JET_LEAN=-.3
var jets=[]
var held=false
static var jet_mesh:QuadMesh
static var ember_mesh:BoxMesh

# A jet points down from where it leaves the foot.
func add_jet(side):
	if not jet_mesh:
		jet_mesh=QuadMesh.new()
		jet_mesh.size=Vector2.ONE
		jet_mesh.center_offset=Vector3(0,-.5,0)
	var jet=MeshInstance3D.new()
	jet.mesh=jet_mesh
	var look=ShaderMaterial.new()
	look.shader=preload("res://scripts/shaders/flame_jet.gdshader")
	look.set_shader_parameter("noise_texture",FrostTrail.cloud().get_shader_parameter("noise_texture"))
	look.set_shader_parameter("seed",.37*side)
	jet.material_override=look
	jet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.position=Vector3(.11*side,.12,.02*side)
	jet.rotation.z=JET_LEAN+.05*side
	add_child(jet)
	jets.append(jet)

# Roars out at once, holds, then dies back toward the feet.
func burn_jets():
	var u=age/JET_TIME
	for jet in jets:
		jet.visible=held and u<1
		if not jet.visible: continue
		var reach=smoothstep(-.06,.14,u)*(1.0-.6*smoothstep(.45,1.0,u))
		jet.scale=Vector3(JET_SIZE.x*lerpf(1.25,.75,u),JET_SIZE.y*reach,1)
		jet.material_override.set_shader_parameter("spent",smoothstep(.5,1.0,u))

# Keeps the jets at the feet. The ring stays behind.
func hold(at):
	if not held: return
	ring.position-=basis.inverse()*(at-position)
	position=at

# Another flap has taken over.
func let_go():
	held=false
	burn_jets()

static func picture_of_ring():
	if ring_picture: return ring_picture
	var edge=Gradient.new()
	edge.offsets=PackedFloat32Array([0,.55,.84,.93,1])
	edge.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,.06),Color(1,1,1,1),Color(1,1,1,.7),Color(1,1,1,0)])
	ring_picture=GradientTexture2D.new()
	ring_picture.gradient=edge
	ring_picture.fill=GradientTexture2D.FILL_RADIAL
	ring_picture.fill_from=Vector2(.5,.5)
	ring_picture.fill_to=Vector2(1,.5)
	ring_picture.width=128
	ring_picture.height=128
	return ring_picture

static func ring_look():
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.albedo_texture=picture_of_ring()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	return Bloom.shine(m,1.8)

# A square in the element's color, for the ring.
static func ring_mesh(e):
	if ring_meshes.has(e): return ring_meshes[e]
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
		tool.set_color(Aura.COLORS[e][1].lerp(Aura.COLORS[e][0],.35))
		tool.set_uv(corner)
		tool.add_vertex(Vector3(corner.x-.5,0,corner.y-.5))
	ring_meshes[e]=tool.commit()
	return ring_meshes[e]

func _ready():
	ring.mesh=ring_mesh(element)
	ring_material=ring_look()
	ring.material_override=ring_material
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Lying under the feet, tipped enough toward the camera to show as a ring.
	ring.rotation=Vector3(.42,0,-.16)
	add_child(ring)
	var colors=Aura.COLORS[element]
	var flash=part(QuadMesh.new(),Ice.halo(),1,.2,Vector2.ZERO,0,Vector2(1.1,1.1))
	flash.scale_amount_curve=Power.swell(.55,.4,.8)
	flash.color_ramp=Power.ramp([Color(colors[0],.9),Color(colors[1],.5),Color(colors[1],0)],[0,.4,1])
	match element:
		Aura.FIRE:
			for side in [-1,1]: add_jet(side)
			chips(embers(),BoltTrail.material(),12,.34,Vector2(3.6,7.5),15,Vector2(.35,.75),[colors[0],colors[1],Color(colors[2],0)])
			# Thrown off all through the burn, and left behind.
			parts.back().explosiveness=.4
			parts.back().local_coords=false
		Aura.WATER:
			puffs(FrostTrail.cloud(),7,.38,Vector2(.8,2.2),82,Vector2(.32,.6),Vector3(0,.4,0))
			chips(Ice.single(),Ice.material(),11,.4,Vector2(2.0,4.4),82,Vector2(.15,.36),[Color.WHITE,Color(.75,.9,1)])
		_:
			chips(embers(),BoltTrail.material(),12,.34,Vector2(2.2,5.4),85,Vector2(.55,1.15),[colors[0],colors[1],Color(colors[1],.5)])
			# The trail's own bolts, struck only when asked.
			bolts=BoltTrail.new()
			bolts.flying=true
			bolts.full=.8
			bolts.drift=0.0
			add_child(bolts)
			bolts.wait=INF
			bolts.tier=1
	hide()
	set_process(false)

static func embers():
	if not ember_mesh:
		ember_mesh=BoxMesh.new()
		ember_mesh.size=Vector3(.035,.17,.035)
	return ember_mesh

func puffs(material,amount,life,speed,spread,sizes,gravity):
	var p=part(QuadMesh.new(),material,amount,life,speed,spread,sizes)
	p.gravity=gravity
	p.damping_min=5.0
	p.damping_max=8.0
	p.scale_amount_curve=Power.swell(.4,.45,.9)
	p.color_ramp=Power.ramp([Color.WHITE,Color.WHITE,Color(1,1,1,0)],[0,.35,1])

func chips(mesh,material,amount,life,speed,spread,sizes,colors):
	var p=part(mesh,material,amount,life,speed,spread,sizes)
	p.particle_flag_align_y=true
	p.gravity=Vector3(0,-9,0)
	p.damping_min=2.0
	p.damping_max=4.0
	p.scale_amount_curve=Power.swell(1,.1)
	p.color_ramp=Power.ramp(colors,[0,1] if colors.size()==2 else [0,.4,1])

func part(mesh,material,amount,life,speed,spread,sizes):
	var p=CPUParticles3D.new()
	p.one_shot=true
	p.emitting=false
	p.amount=amount
	p.lifetime=life
	p.explosiveness=1.0
	p.randomness=.5
	p.lifetime_randomness=.35
	p.local_coords=true
	p.mesh=mesh
	p.material_override=material
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius=.1
	p.direction=DOWN.normalized()
	p.spread=spread
	p.gravity=Vector3.ZERO
	p.initial_velocity_min=speed.x
	p.initial_velocity_max=speed.y
	p.scale_amount_min=sizes.x
	p.scale_amount_max=sizes.y
	add_child(p)
	parts.append(p)
	return p

func go():
	show()
	set_process(true)
	age=0.0
	held=not jets.is_empty()
	ring.position=Vector3.ZERO
	for p in parts:
		p.restart()
		p.emitting=true
	if bolts:
		bolts.bolts.clear()
		for i in 7:
			# All round, but none straight up through the flier.
			bolts.back=global_basis.orthonormalized()*Vector3.UP.rotated(Vector3.BACK,lerpf(.3,.7+.1*(i%2),i/6.0)*TAU)
			bolts.last_strike=Vector3.INF
			bolts.strike(.95)
		for bolt in bolts.bolts: bolt[2]=bolts.rng.randf_range(.13,.26)
	place_ring()
	burn_jets()

func place_ring():
	var u=clampf(age/RING_TIME,0.0,1.0)
	ring.visible=u<1
	ring.scale=Vector3.ONE*RING_WIDTH*lerpf(.25,1.0,1.0-pow(1.0-u,2.5))
	ring_material.albedo_color.a=.85*(1.0-u)

func _process(dt):
	age+=dt
	if held: ring.position.x-=DRIFT*dt
	else: position-=basis.x*DRIFT*dt
	if age>=JET_TIME: held=false
	burn_jets()
	if bolts:
		for bolt in bolts.bolts:
			for each in bolt[0]:
				for i in each[0].size(): each[0][i]-=basis.x*DRIFT*dt
	place_ring()
	if age>=LENGTH:
		hide()
		set_process(false)
