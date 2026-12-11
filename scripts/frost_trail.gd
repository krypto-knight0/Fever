extends Node3D

# The trail of ice, for element_trail.gd. On the road the ground bursts open behind
# each hoof, at no steady beat (frost_burst.gd), and the ice rides back with the
# land. In the air, a freezing cloud billows out behind the flier, glittering
# with frost. Each grade switches on
# another layer over the last, so nothing starts over as it grows.
const Ice=preload("res://scripts/ice_crystal.gd")
const Power=preload("res://scripts/power_aura.gd")
const Bloom=preload("res://scripts/bloom.gd")
var flying=false
var back=Vector3.BACK
var drift=9.0
var tier=0
# Whether the hoof is down. Nothing freezes under a rider in the air.
var grounded=true
# Each layer: its particles, the grade it joins at, its smallest and largest
# size, its slowest and fastest pace as shares of the drift, and whether it
# stands on the ground.
var layers=[]
var burst
static var mist_material:StandardMaterial3D
static var glitter_material:StandardMaterial3D
static var cloud_material:ShaderMaterial

static func mist():
	if mist_material: return mist_material
	mist_material=Power.mote().duplicate()
	mist_material.blend_mode=BaseMaterial3D.BLEND_MODE_MIX
	mist_material.albedo_color=Color.WHITE
	return mist_material

# The mist's own look, bright enough to glint.
static func glint():
	if not glitter_material: glitter_material=Bloom.shine(mist().duplicate(),2.6)
	return glitter_material

static func cloud():
	if cloud_material: return cloud_material
	var noise=FastNoiseLite.new()
	noise.seed=7
	noise.frequency=.045
	noise.fractal_octaves=3
	cloud_material=ShaderMaterial.new()
	cloud_material.shader=preload("res://scripts/shaders/frost_cloud.gdshader")
	cloud_material.set_shader_parameter("noise_texture",ImageTexture.create_from_image(noise.get_seamless_image(64,64)))
	return cloud_material

func _ready():
	if flying: build_cloud()
	else:
		burst=preload("res://scripts/frost_burst.gd").new()
		burst.back=back
		add_child(burst)
		build_mist()
	refresh(.55)

# Puffs that billow out as they fall behind: a tight stream at a Glance, then
# bigger and wider ones round it.
func build_cloud():
	for i in 3:
		var puffs=layer(QuadMesh.new(),cloud(),[20,18,20][i],[.55,.68,.82][i],i+1,Vector2(.95,1.4)+Vector2(.2,.4)*i,Vector2(.62,1.0),false)
		puffs.direction=(back+Vector3.UP*.04*i).normalized()
		puffs.spread=[3.0,7.0,11.0][i]
		puffs.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
		puffs.emission_sphere_radius=[.04,.1,.16][i]
		puffs.scale_amount_curve=Power.swell(.3,.7,1.0)
		puffs.color_ramp=Power.ramp([Color(1,1,1,.55),Color(1,1,1,1),Color(1,1,1,.7),Color(1,1,1,0)],[0,.12,.5,1])
	# Frost glittering as it sifts down out of the cloud.
	var shine=layer(QuadMesh.new(),Ice.halo(),7,.4,1,Vector2(1.1,1.7),Vector2(.7,1.0),false)
	shine.scale_amount_curve=Power.swell(.6,.4,.5)
	shine.color_ramp=Power.ramp([Color(.45,.8,1,0),Color(.4,.75,1,.2),Color(.35,.7,1,0)],[0,.3,1])
	for i in 2:
		var glitter=layer(QuadMesh.new(),glint(),[7,10][i],.6,1+2*i,Vector2(.05,.11),Vector2(.5,.95),false)
		glitter.spread=14+6*i
		glitter.gravity=Vector3(0,-1.6,0)
		glitter.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
		glitter.emission_sphere_radius=.2
		var twinkle=Curve.new()
		for point in [Vector2(0,0),Vector2(.2,1),Vector2(.35,.35),Vector2(.55,1),Vector2(.75,.3),Vector2(.88,.8),Vector2(1,0)]: twinkle.add_point(point)
		glitter.scale_amount_curve=twinkle
		glitter.color_ramp=Power.ramp([Color.WHITE,Color(.85,.97,1,1)],[0,1])

func build_mist():
	# Chips of ice knocked loose, and the cold hanging behind.
	for i in 2:
		var chips=layer(Ice.single(),Ice.material(),[8,13][i],[.34,.5][i],i+1,Vector2(.07,.26),Vector2(.3,1.05),false)
		chips.explosiveness=[.55,.4][i]
		chips.randomness=1.0
		chips.lifetime_randomness=.6
		chips.particle_flag_align_y=true
		chips.direction=(back+Vector3.UP*.5).normalized()
		chips.spread=[34,48][i]
		chips.gravity=Vector3(0,-10,0)
		chips.scale_amount_curve=Power.swell(1,.1)
	var cold=layer(QuadMesh.new(),mist(),12,.5,1,Vector2(.3,.95),Vector2(.55,.98),false)
	cold.spread=9
	cold.gravity=Vector3(0,.5,0)
	cold.scale_amount_curve=Power.swell(.4,.8,1.0)
	cold.color_ramp=Power.ramp([Color(.8,.94,1,0),Color(.74,.91,1,.42),Color(.62,.84,1,0)],[0,.2,1])

func layer(mesh,material,amount,life,from_tier,sizes,pace,standing):
	var p=CPUParticles3D.new()
	p.mesh=mesh
	p.material_override=material
	p.amount=amount
	p.lifetime=life
	p.randomness=.6
	p.lifetime_randomness=.25
	p.local_coords=false
	p.emitting=false
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents=Vector3(.06,.04,.06)
	p.direction=back
	p.spread=0
	p.gravity=Vector3.ZERO
	if standing:
		p.particle_flag_rotate_y=true
		p.angle_min=-180
		p.angle_max=180
	add_child(p)
	layers.append([p,from_tier,sizes,pace,standing])
	return p

# Every layer at `s` of its full size, at the current grade and pace.
func refresh(s):
	if burst:
		burst.full=s
		burst.drift=drift
		burst.tier=tier
	# In the air even a Glance's cloud is big enough to see past the flier.
	if flying: s=lerpf(.4,1.0,s)
	for each in layers:
		var p=each[0]
		p.scale_amount_min=each[2].x*s
		p.scale_amount_max=each[2].y*s
		p.initial_velocity_min=each[3].x*absf(drift)
		p.initial_velocity_max=each[3].y*absf(drift)
		switch(each)

# The runner now goes the other way to this. Carried along, the cloud follows it.
func turn(new_back):
	back=new_back
	for each in layers: each[0].direction=back if drift>=0 else -back

func switch(each):
	var on=tier>=each[1] and (grounded or not each[4])
	if each[0].emitting!=on: each[0].emitting=on

# Roots the standing ice at the road's height, under the hoof.
func stand_on(height,down):
	if burst:
		burst.floor_height=height+.01
		burst.grounded=down
	for each in layers:
		if each[4]: each[0].global_position.y=height+.02
	if grounded==down: return
	grounded=down
	for each in layers: switch(each)

func flare():
	if burst: burst.flare()
