extends "res://scripts/minigames/land_scene.gd"

# The cavalry road: a real 3D road through the game's lens. It climbs gently to a
# crest ahead of the rider, then falls away into a wide valley of forest and hills
# with mountains beyond. The land keeps its shape while the road, verges and
# roadside trees slide toward the rider, so rows of obstacles come up over the crest.
#
# Everything sits in the stage's own space: the rider is near z = 0 and the road runs
# down -z. Heights come from the game's land_height(), so the rules and the picture
# always agree.
const TREES=MAP_TREES
const Blast=preload("res://scripts/blast.gd")
const HoofTrail=preload("res://scripts/element_trail.gd")
# How far behind the rider a passed row starts to fade, clear of the horse, and
# over how much more road it fades away, in world units.
const FADE_FROM=1.7
const FADE_SPAN=1.1
# Where on the road (q) a barrel's fuse has burned down to its lid.
const BURNT_AT=.97
# Crates and barrels sit in the lanes. Barrels, pulsing with a lit fuse, blow up
# as the rider passes them.
const BARREL="medieval/barrel"
const CRATE="medieval/crate_A_big"
const BLASTS=4
const FUSE="3a2b22"
const GRASS_STEP=2.4
# Roadside pieces slide over this stretch of road, in world units ahead of the rider.
const SIDE_FROM=-8.0
const SIDE_SPAN=42.0
const SIDE_STEP=3.0
const GRASS_FROM=-6.0
const GRASS_SPAN=31.2
var ground=MeshInstance3D.new()
var ground_material=ShaderMaterial.new()
var blades
var patches=[]
var patch_spots=[]
var road_blades
var road_full_materials={}
var road_fade_materials={}
var rear_hooves=[]
var Ride
var blasts=[]
var hoof_trails=[]
# Below a Glance the hooves only kick up dust; from a Glance, the element.
var hoof_dust=[]
var trail_tier=0
static var dust_material:StandardMaterial3D
var blasted_at=-1.0
# Which row and lane each blast went up in, so it rides on with the road.
var blast_rides=[]
# How long the camera's shutter stays open, in seconds, for the motion blur.
var shutter=.045
# The land's motion past the camera, measured from how it's drawn, so it stops,
# stumbles and swerves with the ride.
var motion=Vector3.ZERO
var last_land=Vector2.ZERO
var last_clock=0.0
var tree_shapes={}
var stake_size=Vector3.ONE
var stake_lift=0.0

func _init():
	sky_color=Color("a9dff1")
	sky_top=Color("4aa3e8")
	mist_color=Color("c4e8f2")
	haze_near=40.0
	haze_far=600.0
	blur_near=35.0
	blur_far=120.0

func build():
	super()
	blur.shader=preload("res://scripts/shaders/ride_blur.gdshader")
	ground_material.shader=ground_shader()
	ground.mesh=land_mesh()
	ground.material_override=ground_material
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.custom_aabb=AABB(Vector3(-900,-40,-1000),Vector3(1800,80,1040))
	add_child(ground)
	for i in BLASTS:
		var blast=Blast.new()
		add_child(blast)
		blasts.append(blast)
		blast_rides.append(null)

func ground_shader():
	return preload("res://scripts/shaders/ride_ground.gdshader")

func rules():
	return load("res://scripts/minigames/cavalier.gd")

# The land as one grid: fine rows close by and over the crest, coarse far off.
# Wider rows reach the screen's edges at every distance.
func land_mesh():
	var Game=rules()
	var rows=[]
	var a=-14.0
	while a<900.0:
		rows.append(a)
		a+=.3+maxf(0.0,a)*.03
	rows.append(900.0)
	const COLUMNS=24
	var points=PackedVector3Array()
	var normals=PackedVector3Array()
	for ahead in rows:
		var h=Game.land_height(ahead)
		var slope=(Game.land_height(ahead+.05)-Game.land_height(ahead-.05))/.1
		var normal=Vector3(0,1,slope).normalized()
		var reach=20.0+maxf(0.0,ahead)*.9
		for c in COLUMNS+1:
			var u=c*2.0/COLUMNS-1.0
			points.append(Vector3(signf(u)*u*u*reach,h,-ahead))
			normals.append(normal)
	var indices=PackedInt32Array()
	for r in rows.size()-1:
		for c in COLUMNS:
			var i=r*(COLUMNS+1)+c
			var j=i+COLUMNS+1
			indices.append_array([i,j,i+1,i+1,j,j+1])
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# --- The landscape, planted once, the same every time ------------------------

func plant_land():
	# Planted before any round too, so the rules come from the script itself.
	Ride=rules()
	var rng=RandomNumberGenerator.new()
	rng.seed=41
	plant_valley(rng)
	plant_hills(rng)
	plant_clouds(rng)
	plant_grass()
	finish_scenery()

# Forest on the valley floor beyond the crest, as plain cones.
func plant_valley(rng):
	var shape=forest_shape()
	var ahead=60.0
	while ahead<450.0:
		var x=-ahead*.55
		while x<ahead*.55:
			if absf(x)>3.0+ahead*.04 or ahead>120.0:
				var size=rng.randf_range(4.0,6.5)*(1.0+ahead/400.0)
				var at=Vector3(x+rng.randf_range(-3,3),Ride.VALLEY,-ahead-rng.randf_range(-3,3))
				add_scenery("far-forest",shape,shapes_material,false,at,Vector3(size,size*rng.randf_range(.9,1.3),size),rng.randf()*TAU)
			x+=rng.randf_range(6.0,9.0)*(1.0+ahead/200.0)
		ahead+=rng.randf_range(7.0,11.0)*(1.0+ahead/250.0)

func plant_hills(rng):
	for i in 30:
		var ahead=rng.randf_range(150,400)
		var x=rng.randf_range(-.8,.8)*ahead
		var size=rng.randf_range(18,40)
		kit_scenery(HILLS[rng.randi()%HILLS.size()],false,Vector3(x,Ride.VALLEY-size*.28,-ahead),Vector3(size,size*rng.randf_range(.7,1.1),size),rng.randi()%6*PI/3.0)
	# The kit's peaks stand on hex slabs with straight sides, which read as towers
	# from up on the crest. Plain ridges of peaks close the valley instead.
	var ridge=ridge_shape()
	for i in 16:
		var x=lerpf(-560,560,i/15.0)+rng.randf_range(-25,25)
		var ahead=rng.randf_range(430,540)
		var size=rng.randf_range(80,120)
		add_scenery("ridge",ridge,shapes_material,false,Vector3(x,Ride.VALLEY-4.0,-ahead),Vector3(size,size*rng.randf_range(.45,.7),size),rng.randf()*TAU)

# A ridge of a few peaks: low-poly cones with pale tops.
static func ridge_shape():
	const SIDES=7
	var rng=RandomNumberGenerator.new()
	rng.seed=29
	var points=PackedVector3Array()
	var normals=PackedVector3Array()
	var colors=PackedColorArray()
	for peak in 4:
		var foot=Vector3(rng.randf_range(-.6,.6),0,rng.randf_range(-.3,.3))
		var radius=rng.randf_range(.45,.7)
		var tip=foot+Vector3(rng.randf_range(-.1,.1),rng.randf_range(.6,1.0),0)
		for side in SIDES:
			var a=side*TAU/SIDES
			var b=(side+1)*TAU/SIDES
			var ring_a=Vector3(cos(a),0,sin(a))*radius
			var ring_b=Vector3(cos(b),0,sin(b))*radius
			var normal=(ring_b-ring_a).cross(tip-(foot+ring_a)).normalized()
			if normal.y<0: normal=-normal
			for corner in [foot+ring_b,foot+ring_a,tip]:
				points.append(corner)
				normals.append(normal)
				colors.append(Color("e4ecef") if corner==tip else Color("5f7f73"))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func plant_clouds(rng):
	var big=stage.kit.geometry("medieval/cloud_big")
	var small=stage.kit.geometry("medieval/cloud_small")
	for i in 18:
		var at=Vector3(rng.randf_range(-320,320),rng.randf_range(45,110),-rng.randf_range(180,520))
		var size=rng.randf_range(16,34)
		add_scenery("cloud-big" if i%3 else "cloud-small",big if i%3 else small,cloud_material,false,at,Vector3(size,size*rng.randf_range(.6,.9),size)*.56,rng.randf()*TAU)

# Knee-high grass on both verges. The patches slide with the road each frame.
func plant_grass():
	blades=StageGrass.patch()
	var row=0
	var ahead=0.0
	while ahead<GRASS_SPAN:
		for side in [-1,1]:
			var x=4.6+(row%2)*1.2
			while x<14.0:
				patch_spots.append(Vector3(side*x,ahead,(x*3+ahead)*1.1))
				patches.append(grass_node(blades,Vector3.ZERO,GRASS_STEP/2.5,0.0))
				x+=GRASS_STEP
		ahead+=GRASS_STEP
		row+=1
	road_blades=patches[0]
	level_grass_with(blades,patches)

# The verges' far row comes around here, over the crest.
func grass_end():
	return ground_at(GRASS_FROM+GRASS_SPAN,6.0)

# --- Each round -----------------------------------------------------------------

func enter():
	super()
	stage.trails.visible=Settings.values.particles
	ground_material.set_shader_parameter("mist",mist_color)
	ground_material.set_shader_parameter("lane",game.LANE)
	ground_material.set_shader_parameter("road_half",game.LANE*1.7)
	ground_material.set_shader_parameter("haze_near",haze_near)
	ground_material.set_shader_parameter("haze_far",haze_far)
	ground_material.set_shader_parameter("cloud_shade_on",Settings.values.clouds)
	prepare_road_materials()
	haze.visible=Settings.values.blur or Settings.values.motion_blur
	blur.set_shader_parameter("reach",.0024 if Settings.values.blur else 0.0)
	motion=Vector3.ZERO
	last_clock=-1.0
	blasted_at=-1.0
	blast_rides.fill(null)
	for blast in blasts: blast.quiet()

# Sets a blast off in view during the warm-up, so its shaders are ready before
# the first barrel goes up, and draws the obstacles' materials, fading ones too.
func warm():
	super()
	blast_rides.fill(null)
	for blast in blasts: blast.boom(Vector3(0,2.5,-9))
	prepare_road_materials()
	var x=-1.8
	for source in road_fade_materials:
		road_fade_materials[source].albedo_color.a=.5
		warm_material(source,Vector3(x,2.4,2.5))
		warm_material(road_fade_materials[source],Vector3(x,3.0,2.5))
		x+=.45
	# And the hooves' dust.
	warm_prop(kicked_dust(),Vector3(1.5,3.0,2.5)).emitting=true

func actors_ready():
	var hero=stage.hero
	stage.hero_meshes=hero.find_children("*","MeshInstance3D",true,false)
	for foot in ["leg-back-left","leg-back-right"]:
		rear_hooves.append(hero.horse.find_child(foot,true,false))
		var trail=HoofTrail.new()
		trail.element=arcade.player.e
		add_child(trail)
		hoof_trails.append(trail)
		var dust=kicked_dust()
		add_child(dust)
		hoof_dust.append(dust)
	grade_changed(arcade.current_grade(),arcade.RESULT_COLORS[arcade.current_grade()])
	stage.other.hide()
	hero.move()

func leave():
	super()
	rear_hooves.clear()
	for trail in hoof_trails: trail.queue_free()
	hoof_trails.clear()
	for dust in hoof_dust: dust.queue_free()
	hoof_dust.clear()
	for blast in blasts: blast.quiet()

func grade_changed(tier,_tint):
	trail_tier=tier
	for trail in hoof_trails: trail.set_grade(tier)

# How strong the hooves' ribbon is, from 0 to 3.
func trail_power():
	return float(trail_tier)

# Faint puffs of the road's dust, thrown back from a hoof at the road's speed.
func kicked_dust():
	var dust=CPUParticles3D.new()
	dust.top_level=true
	dust.local_coords=false
	dust.amount=7
	dust.lifetime=.38
	dust.emitting=false
	dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var puff=QuadMesh.new()
	puff.size=Vector2.ONE*.4
	dust.mesh=puff
	dust.material_override=dusty()
	dust.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius=.12
	dust.direction=Vector3(0,.3,1)
	dust.spread=16
	dust.initial_velocity_min=Ride.SPEED*.85
	dust.initial_velocity_max=Ride.SPEED
	dust.gravity=Vector3(0,.8,0)
	dust.scale_amount_min=.6
	dust.scale_amount_max=1.2
	var grow=Curve.new()
	grow.add_point(Vector2(0,.45))
	grow.add_point(Vector2(1,1))
	dust.scale_amount_curve=grow
	var fade=Gradient.new()
	fade.offsets=PackedFloat32Array([0,.2,1])
	fade.colors=PackedColorArray([Color(.96,.9,.8,0),Color(.96,.9,.8,.4),Color(.9,.84,.74,0)])
	dust.color_ramp=fade
	return dust

static func dusty():
	if dust_material: return dust_material
	var falloff=Gradient.new()
	falloff.offsets=PackedFloat32Array([0,.5,1])
	falloff.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.6),Color(1,1,1,0)])
	var soft=GradientTexture2D.new()
	soft.gradient=falloff
	soft.fill=GradientTexture2D.FILL_RADIAL
	soft.fill_from=Vector2(.5,.5)
	soft.fill_to=Vector2(.5,0)
	soft.width=32
	soft.height=32
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale=true
	m.vertex_color_use_as_albedo=true
	m.albedo_texture=soft
	dust_material=m
	return m

# A barrel going up beside lit hooves, whose lights fall on the same things, as a row
# fades past.
func show_off():
	if game.items: arcade.t=game.items[0][0]+.1
	for i in 2: blasts[i].boom(stage.hero.position+Vector3(2.0*(i*2-1),.7,0))

func conclude():
	stage.other.show()
	stage.other.play("Melee_Blocking")

# Rows are drawn opaque, with the models' own materials. The row nearest the
# rider uses a copy that blends, but still writes its depth like a solid, so next to
# nothing inside it shows through. (A depth pre-pass would keep the land from being
# drawn behind it, and the blur then smeared that hole into a white outline. Dithering
# with alpha hash did not fade on phones; it drew the rows a flat gray-green.) At full
# opacity the two look the same, so the lead row never swaps materials as it
# passes.
func prepare_road_materials():
	if not road_fade_materials.is_empty(): return
	var sources=[]
	for id in [BARREL,CRATE,"stakes","glow"]:
		sources.append(stage.kit.geometry(id).surface_get_material(0))
	for color in ["334975","3577de","ffeeb8",FUSE]:
		sources.append(stage.kit.finish(Color(color)))
	for source in sources:
		road_full_materials[source]=source
		# The fuse's spark glows by adding light, so its fading copy just dims.
		road_fade_materials[source]=source.duplicate() if source.blend_mode==BaseMaterial3D.BLEND_MODE_ADD else fading_copy(source)
	var stakes=stage.kit.geometry("stakes").get_aabb()
	var fit=Ride.LANE/stakes.size.x
	stake_size=stakes.size*fit
	stake_lift=stakes.get_center().y*fit

static func fading_copy(source):
	var fade=source.duplicate()
	fade.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	fade.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_ALWAYS
	fade.cull_mode=BaseMaterial3D.CULL_BACK
	return fade

# A tree from the forest pack, standing on `foot`, keeping the model's shape.
func verge_tree(id,foot,tall,yaw):
	if not tree_shapes.has(id): tree_shapes[id]=stage.kit.geometry(id).get_aabb()
	var bounds=tree_shapes[id]
	var fit=tall/bounds.size.y
	stage.place(id,foot+Vector3.UP*(bounds.get_center().y*fit),Basis(Vector3.UP,yaw),bounds.size*fit)

# A point on the land this far ahead of the rider and this far across.
func ground_at(ahead,across=0.0):
	return Vector3(across,game.land_height(ahead),-ahead)

func place_scene():
	var t=arcade.t
	var travel=t
	var scroll=t*game.SPEED
	ground_material.set_shader_parameter("scroll",scroll)
	# Cloud shade lies on the land, so it rides the road toward the rider.
	ground_material.set_shader_parameter("shade_center",Vector2(-6.0+9.0*sin(t*.21),scroll-fposmod(scroll+30.0,90.0)+60.0))
	place_rider()
	blur_motion(Vector2(0,scroll))
	place_verges(scroll)
	if arcade.result>=0:
		place_opponent()
		# Let any remaining obstacles sink out of view as the course ends.
		travel+=arcade.finish_progress()*.75
	var size_factor=1.0-smoothstep(.0,.31,arcade.finish_progress())
	set_off_blasts()
	ride_blasts(t)
	var age=arcade.fx.clock-game.passed_at
	var passed=game.passed_row
	# Barrels are gone in the blast. Crates, barricades and awnings stay solid
	# until they're clear of the horse, then fade out quickly behind the rider.
	var passing=not passed.is_empty() and age<game.ROAD_FADE_TIME
	var behind=(t-passed[0])*game.SPEED if passing else 0.0
	var opacity=1.0-smoothstep(FADE_FROM,FADE_FROM+FADE_SPAN,behind) if passing else 1.0
	for material in road_fade_materials.values():
		if material.albedo_color.a!=opacity: material.albedo_color.a=opacity
	if size_factor>.001:
		for i in range(game.items.size()-1,-1,-1):
			var o=game.items[i]
			var q=1-(o[0]-travel)/game.APPROACH
			if q>=game.FAR_LIMIT:
				# Draw the lead row with its actual fade material before crossing.
				var materials=road_fade_materials if i==0 and not passing else road_full_materials
				road_obstacle(o,q,size_factor,materials)
	# The passing row goes last, behind the rider as it fades.
	if passing:
		var q=1+(t-passed[0])/game.APPROACH
		road_obstacle(passed,q,1.0,road_fade_materials,game.passed_at==blasted_at)

# The barrels in a row blow up just behind the rider, or as they're rammed.
func set_off_blasts():
	var passed=game.passed_row
	if passed.is_empty() or not (passed[1] is Array) or game.passed_at==blasted_at or not game.blast_due(): return
	blasted_at=game.passed_at
	var i=0
	for lane in passed[1]:
		if not game.barrel_at(passed,lane): continue
		var rammed=game.crashed and lane==game.lane
		var slot=i%blasts.size()
		blast_rides[slot]=[passed[0],(lane-1)*game.LANE]
		blasts[slot].boom(blast_spot(blast_rides[slot],arcade.t),1.35 if rammed else 1.0)
		i+=1
	if i>0 and not game.crashed: arcade.fx.quake(game.BLAST_SHAKE)

# Where a blast is now: where its barrel would be, carried on down the road past
# the rider, so the fire and smoke slide away with the land.
func blast_spot(ride,t):
	var at=game.road_point(1+(t-ride[0])/game.APPROACH,ride[1])
	return at+Vector3.UP*.7

func ride_blasts(t):
	for i in blasts.size():
		if blast_rides[i]!=null and blasts[i].visible:
			blasts[i].position=blast_spot(blast_rides[i],t)

# Smears the land by how far it has moved since the last frame: `land` is how far
# across the camera is, and how far along.
func blur_motion(land):
	var clock=arcade.fx.clock
	var dt=clock-last_clock
	if last_clock>=0 and dt>.0001:
		var moved=(land-last_land)/dt
		# A jump, as when a round restarts, isn't motion.
		if moved.length()>60.0: moved=Vector2.ZERO
		motion=motion.lerp(Vector3(-moved.x,0,moved.y),1.0-exp(-dt*18.0))
	last_land=land
	last_clock=clock
	var hero=stage.hero
	var at=hero.global_position
	blur.set_shader_parameter("motion",motion*shutter if Settings.values.motion_blur else Vector3.ZERO)
	blur.set_shader_parameter("rider",at)
	var camera=stage.camera
	var frame=camera.get_viewport().get_visible_rect().size
	var box=Rect2(camera.unproject_position(at)/frame,Vector2.ZERO)
	for x in [-.95,.95]:
		for y in [0.0,3.4]:
			for z in [-1.75,1.75]:
				var corner=at+Vector3(x,y,z)
				if not camera.is_position_behind(corner): box=box.expand(camera.unproject_position(corner)/frame)
	blur.set_shader_parameter("rider_rect",Vector4(box.position.x,box.position.y,box.end.x,box.end.y))

func place_rider():
	var hero=stage.hero
	var t=arcade.t
	var progress=1.0-game.pose_left/(.57+arcade.skill*.028)
	var bend=maxf(0,sin(PI*progress))
	var crouch=clampf(bend*2.6,0,1) if game.pose==-1 else 0.0
	var jump=1.75*pow(bend,.57) if game.pose==1 else 0.0
	var lean=game.lane-game.lane_x
	var ahead=game.rider_ahead()
	var feet=ground_at(ahead,(game.lane_x-1)*game.LANE)
	hero.position=feet+Vector3.UP*jump
	hero.rotation=Vector3(0,PI-lean*.26,-lean*.065)
	hero.scale=Vector3.ONE*.87
	hero.rig.rotation.x=crouch*1.02
	hero.rig.position.y=.76-crouch*.26+sin(t*19)*.025
	hero.scale.y*=1.0-.26*crouch
	# The pool stays on the road and shrinks as the rider clears a fence.
	var lift=1.0-.5*jump/1.75
	contact_shadow(feet,1.1*lift,2.0*lift)
	place_hooves(feet.y,jump<.15,game.SPEED*(arcade.pace_multiplier() if arcade.result<0 else 1.0))

# What the rear hooves leave behind, carried back at the road's pace.
func place_hooves(ground_y,down,pace):
	var hoof_points=PackedVector2Array()
	for i in rear_hooves.size():
		var hoof=rear_hooves[i]
		var bounds=hoof.get_aabb()
		var sole=hoof.to_global(bounds.get_center()-Vector3.UP*bounds.size.y*.5)
		hoof_points.append(game.view.project(stage.to_local(sole)))
		if i<hoof_trails.size():
			var elemental=trail_tier>=1 and Settings.values.particles
			hoof_trails[i].global_position=sole
			hoof_trails[i].visible=elemental
			# Ice stands on the road, so it keeps the road's own pace.
			hoof_trails[i].set_drift(pace)
			hoof_trails[i].stand_on(ground_y,down)
			hoof_dust[i].global_position=sole
			hoof_dust[i].emitting=not elemental and Settings.values.particles and arcade.result<0
	# A ribbon joins the element's trail from a Glance.
	stage.trails.visible=trail_tier>=1 and Settings.values.particles
	stage.trails.draw_hooves(arcade,hoof_points,trail_power())

# Roadside trees, flowers and grass, sliding toward the rider with the land. Past
# the crest they fall with the far slope, out of sight.
func place_verges(scroll):
	var rows=int(SIDE_SPAN/SIDE_STEP)
	for i in rows:
		var ahead=fposmod(i*SIDE_STEP-scroll,SIDE_SPAN)+SIDE_FROM
		# Each row is the same piece of road every time it comes around.
		var lap=floori((scroll-i*SIDE_STEP)/SIDE_SPAN)
		var key=i*7+lap*13
		for side in [-1,1]:
			var jitter=fposmod(key*.618+side*.31,1.0)
			var x=side*(4.7+1.6*jitter)
			var tall=3.6*(.85+.3*fposmod(key*.37+side*.5,1.0))
			if (i+lap)%3!=1 or side==1:
				var id=TREES[(i+lap+(1 if side>0 else 0))%TREES.size()]
				verge_tree(id,ground_at(ahead,x),tall*1.2,key*.9+side)
			if i%2==0:
				var far=side*(8.6+2.4*jitter)
				verge_tree(TREES[(i+lap+2)%TREES.size()],ground_at(ahead+1.5,far),tall*1.4,key*.4)
			elif (i+lap)%3:
				var bloom=Vector3(.83,.52,.51)
				stage.place("flowers",ground_at(ahead+.8,side*3.95)+Vector3.UP*bloom.y*.5,Basis(Vector3.UP,key*.73),bloom)
	var show_grass=Settings.values.grass>0
	for i in patches.size():
		var node=patches[i]
		node.visible=show_grass
		if not show_grass: continue
		var spot=patch_spots[i]
		var ahead=fposmod(spot.y-scroll,GRASS_SPAN)+GRASS_FROM
		node.position=ground_at(ahead,spot.x)
		node.rotation.y=spot.z

func place_opponent():
	var other=stage.other
	# The opponent crests the same hill that revealed the obstacle rows.
	var u=arcade.finish_progress()
	var q=-.18+.95*u*(1.5-.5*u)
	var feet=game.road_point(q)
	pose_figure(other,feet,-.18,.87*(.84 if other.k==1 else 1.0))
	contact_shadow(feet,1.2,1.0)

# A powder barrel, swelling and easing like something about to burst, with a lit
# fuse sputtering out of its lid.
func powder_barrel(spot,lane,s,materials,burnt=0.0):
	var t=arcade.t
	var throb=1.0+.09*pow(maxf(0.0,sin(t*8.0+lane*2.1)),2.0)
	var tall=1.32*s*throb
	stage.place(BARREL,spot+Vector3.UP*tall*.5,Basis(Vector3.UP,.3*lane),Vector3(1.2,1.32,1.2)*s*throb,null,materials)
	var lean=Basis(Vector3.BACK,.38-.1*lane)*Basis(Vector3.RIGHT,.2)
	var along=lean*Vector3.UP
	var lid=spot+Vector3.UP*(tall-.06*s)+Vector3(.16,0,.1)*s
	# `burnt` is how much of the fuse is gone. It reaches the lid just before the
	# barrel goes up.
	var cord=.36*s*maxf(.04,1.0-burnt)
	stage.place("shape-cylinder",lid+along*cord*.5,lean,Vector3(.07,cord,.07)*s,Color(FUSE),materials).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tip=lid+along*cord
	var flicker=.8+.12*sin(t*41.0+lane*3.0)+.08*sin(t*67.0+lane)
	for glow in [.85*flicker,.34*(2.0-flicker)]:
		stage.place("glow",tip,Basis.IDENTITY,Vector3.ONE*glow*s,null,materials).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# `exploded` leaves out the barrels, gone in their blast.
func road_obstacle(o,q,size_factor,materials,exploded=false):
	var row=o[1]
	var at=game.road_point(q)
	var h=at.y
	var w=game.LANE
	var s=size_factor
	if row is Array:
		for lane in row:
			var spot=Vector3((lane-1)*w,h,at.z)
			if game.barrel_at(o,lane):
				if exploded: continue
				# Barrels never fade: they stay solid until their blast.
				powder_barrel(spot,lane,s,road_full_materials,clampf((q-game.FAR_LIMIT)/(BURNT_AT-game.FAR_LIMIT),0.0,1.0))
			else:
				stage.place(CRATE,spot+Vector3.UP*.68*s,Basis(Vector3.UP,.14),Vector3(1.36,1.36,1.36)*s,null,materials)
			contact_shadow(spot,1.9*s,1.7*s)
	elif row=="jump":
		# A barricade of sharpened stakes across the road, low enough to leap.
		for lane in [-1,0,1]:
			stage.place("stakes",Vector3(w*lane,h+stake_lift*s,at.z),Basis.IDENTITY,stake_size*Vector3(1,s,s),null,materials)
		contact_shadow(at,w*3.1,.8)
	else:
		# A tall blue awning on two posts, hung with pennants down to head height,
		# leaves the ground open beneath it.
		var top=game.AWNING_TOP
		for side in [-1,1]:
			var foot=Vector3(side*w*1.46,h,at.z)
			stage.place("column-rounded",foot+Vector3.UP*(top-.25)*.5*s,Basis.IDENTITY,Vector3(.3,top-.25,.3)*s,Color("334975"),materials)
			contact_shadow(foot,.6*s,.5*s)
		for j in 9:
			var col=Color("3577de") if j%2==0 else Color("ffeeb8")
			var x=(j-4)*w/3
			stage.place("shape-cube-rounded",Vector3(x,h+(top-.42)*s,at.z),Basis.IDENTITY,Vector3(w*.35,.84*s,.8*s),col,materials)
			stage.place("shape-cylinder",Vector3(x,h+(top-.88)*s,at.z+.27*s),Basis(Vector3.RIGHT,PI/2),Vector3(w*.34,.32*s,.34*s),col,materials)
			if j%2==0:
				stage.place("shape-cube-rounded",Vector3(x,h+(top-1.45)*s,at.z+.3*s),Basis.IDENTITY,Vector3(w*.2,.85*s,.06*s),Color("ffeeb8"),materials)
