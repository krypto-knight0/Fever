extends "res://scripts/minigames/outdoor_scene.gd"

# A real 3D landscape under a chase camera. Unlike the other outdoor scenes,
# everything here has a world position, so it skips the camera-relative sky.
const StageGrass=preload("res://scripts/stage_grass.gd")
const Game=preload("res://scripts/minigames/spiral_dive.gd")
const ElementTrail=preload("res://scripts/element_trail.gd")
const Settings=preload("res://scripts/settings.gd")
const DiveLand=preload("res://scripts/minigames/dive_land.gd")
const MOUNTAINS=["medieval/mountain_A_grass","medieval/mountain_B_grass","medieval/mountain_C_grass"]
const WOODED_HILLS=["medieval/mountain_A_grass_trees","medieval/mountain_B_grass_trees","medieval/mountain_C_grass_trees"]
const HILLS=["medieval/hills_A","medieval/hills_B","medieval/hills_C"]
const WOODED=["medieval/hills_A_trees","medieval/hills_B_trees","medieval/hills_C_trees"]
const CLUMPS=["medieval/trees_A_medium","medieval/trees_A_large","medieval/trees_B_small"]
# Close-up clumps give way to these simple shapes where a tree is a few pixels tall.
const CLOSE_FOREST=110.0
const FAR_FOREST=560.0
const CHASE=6.2
const LIFT=1.5
# How far ahead to look, as a share of the turn's radius. A phone screen is
# narrow, and this keeps both the flier and the next ring in frame on any turn.
const LEAD=.38
const HERO_SIZE=.62
const SUN_DIRECTION=Vector3(-.74,.21,.64)
const NEAR=.3
const RING_FADE=.2
const VISIBLE_RINGS=4
const GRASS_HEIGHT=30.0
const RING_NEXT=Color("ffcf59")
const RING_LATER=Color("eafcff")
const RING_PASSED=Color("45f28c")
const RING_MISSED=Color("ff655e")
# How hard each burns with bloom on (dive_ring.gdshader).
const BURN_NEXT=.28
const BURN_LATER=.12
const BURN_PASSED=.8
const BURN_MISSED=1.3
# The glow reaches this far past the ring, as a share of its radius.
const GLOW_REACH=1.32
# How fast the rings turn, clockwise as the flier sees them, in radians a second.
const RING_SPIN=2.1
var ground_material=ShaderMaterial.new()
var ring_nodes=[]
var glow_nodes=[]
var haze=MeshInstance3D.new()
var blade=ShaderMaterial.new()
var patches=[]
var trees=[]
var scenery_material=ShaderMaterial.new()
var shapes_material=ShaderMaterial.new()
var cloud_material=ShaderMaterial.new()
var ground=MeshInstance3D.new()
var planted=false
var batches={}
var previous_near=.05
# The element behind the flier, as in the first game. Here the flier really does move
# through the world, with the camera close behind, so the trail is carried along and
# falls back only this fast, in world units a second.
const TRAIL_PACE=6.5
const TRAIL_SIZE=.62
const TRAIL_BEHIND=.32
const HERO_LOW=.6
var trail

func _init():
	# Seen from high up, the sky stays a deep blue down to a thin haze on the land.
	sky_color=Color("76bbea")
	sky_top=Color("2c7fd6")
	mist_color=Color("a9d3ee")

func build():
	super()
	ground_material.shader=preload("res://scripts/shaders/dive_ground.gdshader")
	ground_material.set_shader_parameter("mist",mist_color)
	ground_material.set_shader_parameter("center",Vector2(stage.position.x,stage.position.z))
	ground_material.set_shader_parameter("land_map",preload("res://art/sky/dive_land.png"))
	ground_material.set_shader_parameter("map_reach",DiveLand.MAP_REACH)
	ground.mesh=polar_ground()
	ground.material_override=ground_material
	ground.custom_aabb=AABB(Vector3(-4000,-4000,-4000),Vector3(8000,4100,8000))
	add_child(ground)
	for material in [scenery_material,shapes_material]:
		material.shader=preload("res://scripts/shaders/dive_scenery.gdshader")
		material.set_shader_parameter("mist",mist_color)
	scenery_material.set_shader_parameter("palette",preload("res://art/medieval/hexagons_medieval.png"))
	shapes_material.set_shader_parameter("painted",false)
	cloud_material.shader=preload("res://scripts/shaders/dive_cloud.gdshader")
	cloud_material.set_shader_parameter("mist",mist_color)
	cloud_material.set_shader_parameter("shadow",cloud_shadow)
	cloud_material.set_shader_parameter("light",cloud_light)
	cloud_material.set_shader_parameter("sun_direction",SUN_DIRECTION)
	var torus=TorusMesh.new()
	torus.inner_radius=.86
	torus.outer_radius=1.0
	torus.rings=48
	torus.ring_segments=8
	var square=QuadMesh.new()
	square.size=Vector2(2,2)
	for i in Game.RING_COUNT:
		var ring=MeshInstance3D.new()
		ring.mesh=torus
		var band=ShaderMaterial.new()
		band.shader=preload("res://scripts/shaders/dive_ring.gdshader")
		ring.material_override=band
		ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		ring_nodes.append(ring)
		var glow=MeshInstance3D.new()
		glow.mesh=square
		var light=ShaderMaterial.new()
		light.shader=preload("res://scripts/shaders/dive_ring_glow.gdshader")
		light.set_shader_parameter("band",(torus.inner_radius+torus.outer_radius)*.5/GLOW_REACH)
		light.render_priority=1
		glow.material_override=light
		glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glow)
		glow_nodes.append(glow)
	# Softens whatever is far away, over the whole screen. Rings draw after it.
	haze.mesh=QuadMesh.new()
	haze.mesh.size=Vector2(2,2)
	var blur=ShaderMaterial.new()
	blur.shader=preload("res://scripts/shaders/distance_blur.gdshader")
	blur.render_priority=-1
	haze.material_override=blur
	haze.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.custom_aabb=AABB(Vector3.ONE*-9000,Vector3.ONE*18000)
	add_child(haze)
	blade.shader=preload("res://scripts/shaders/map_grass_blade.gdshader")
	blade.set_shader_parameter("haze",0.0)
	blade.set_shader_parameter("haze_color",mist_color)
	plant_clearing()

# Close grass, shown only once the flier is low enough to see it. The sand in
# the middle stays bare.
func plant_clearing():
	var blades=StageGrass.patch()
	for row in range(-5,6):
		for column in range(-5,6):
			if Vector2(column,row).length()*3.0<8.8: continue
			var node=MultiMeshInstance3D.new()
			node.multimesh=blades
			node.material_override=blade
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.extra_cull_margin=1.0
			node.position=Vector3(column*3.0,0,row*3.0)
			node.rotation.y=(row*3+column)*1.1
			node.scale=Vector3.ONE*1.25
			add_child(node)
			patches.append(node)

# How close the path comes to a point, to keep clouds from swallowing the view.
func distance_to_path(at):
	var nearest=INF
	for i in 40:
		nearest=minf(nearest,at.distance_to(Game.path_point(Game.PATH_LENGTH*(i/39.0))))
	return nearest

# Rings of ground around the camera, closer together nearby. Bending needs vertices,
# and this spends them where the bend can be seen.
func polar_ground():
	const SIDES=72
	const RINGS=26
	var points=PackedVector3Array([Vector3.ZERO])
	var normals=PackedVector3Array([Vector3.UP])
	var indices=PackedInt32Array()
	for ring in RINGS:
		var radius=40.0*pow(1.17,ring)
		for side in SIDES:
			var angle=side*TAU/SIDES
			points.append(Vector3(cos(angle)*radius,0,sin(angle)*radius))
			normals.append(Vector3.UP)
	for side in SIDES:
		var next=(side+1)%SIDES
		indices.append_array(PackedInt32Array([0,1+side,1+next]))
		for ring in RINGS-1:
			var a=1+ring*SIDES+side
			var b=1+ring*SIDES+next
			indices.append_array(PackedInt32Array([a,a+SIDES,b,b,a+SIDES,b+SIDES]))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# A far patch of forest: a few plain cones, each a handful of triangles.
func forest_shape():
	const SIDES=6
	var rng=RandomNumberGenerator.new()
	rng.seed=13
	var points=PackedVector3Array()
	var normals=PackedVector3Array()
	var colors=PackedColorArray()
	for tree in 6:
		var foot=Vector3(rng.randf_range(-.7,.7),0,rng.randf_range(-.7,.7))
		var radius=rng.randf_range(.3,.46)
		var tip=foot+Vector3.UP*rng.randf_range(.9,1.35)
		for side in SIDES:
			var a=side*TAU/SIDES
			var b=(side+1)*TAU/SIDES
			var ring_a=Vector3(cos(a),0,sin(a))
			var ring_b=Vector3(cos(b),0,sin(b))
			var normal=(ring_a+ring_b).normalized()+Vector3.UP*.5
			for corner in [foot+ring_b*radius,foot+ring_a*radius,tip]:
				points.append(corner)
				normals.append(normal.normalized())
				colors.append(Color("2f8f62") if corner==tip else Color("185a42"))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# Everything sharing a mesh and a quarter of the map draws as one batch, so the
# quarters behind the camera can be skipped whole.
func add_scenery(id,mesh,material,casts,at,size,yaw):
	var key=[id,at.x>=0,at.z>=0]
	if not batches.has(key): batches[key]=[mesh,material,casts,[]]
	batches[key][3].append(Transform3D(Basis(Vector3.UP,yaw).scaled(size),at))

func finish_scenery():
	for entry in batches.values():
		var batch=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=entry[0]
		batch.instance_count=entry[3].size()
		var bounds=AABB(entry[3][0].origin,Vector3.ZERO)
		for i in entry[3].size():
			batch.set_instance_transform(i,entry[3][i])
			bounds=bounds.expand(entry[3][i].origin)
		var node=MultiMeshInstance3D.new()
		node.multimesh=batch
		node.material_override=entry[1]
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if entry[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Includes the mesh's own size, and how far the planet's curve lowers it.
		node.custom_aabb=bounds.grow(260).merge(AABB(bounds.position-Vector3(0,600,0),Vector3.ONE))
		add_child(node)
	batches.clear()

# The same landscape every time, planted when it's first needed.
func plant_land():
	planted=true
	var land=DiveLand.new()
	var rng=RandomNumberGenerator.new()
	rng.seed=61
	plant_ranges(land,rng)
	plant_forest(land,rng)
	plant_clouds(rng)
	finish_scenery()

func kit_scenery(id,casts,at,size,yaw):
	add_scenery(id,stage.kit.geometry(id),scenery_material,casts,at,size,yaw)

func plant_ranges(land,rng):
	for ridge in DiveLand.RANGES:
		var steps=int(ridge.y*2.0*ridge.z/62.0)
		for i in steps+1:
			var along=i/float(steps)*2.0-1.0
			var angle=ridge.x+along*ridge.y
			# Peaks swell toward the middle of the range and sink away at its ends.
			var swell=pow(1.0-along*along,.5)*ridge.w
			var bulge=1.0+.12*sin(angle*5.0+ridge.x)
			var ring=ridge.z*bulge
			var size=lerpf(26.0,74.0,swell)*rng.randf_range(.8,1.15)
			kit_scenery(MOUNTAINS[i%MOUNTAINS.size()],false,polar(angle,ring+rng.randf_range(-22,22)),Vector3(size,size*rng.randf_range(.95,1.3),size),rng.randi()%6*PI/3.0)
			# A lower row in front, then foothills spilling toward the valley.
			if i%2==0:
				var low=size*.55
				# Their pines would dwarf the forest, so only the small ones keep them.
				var front=WOODED_HILLS if low<16.0 else MOUNTAINS
				kit_scenery(front[i%front.size()],false,polar(angle+rng.randf_range(-.03,.03),ring-size*1.1),Vector3(low,low,low),rng.randi()%6*PI/3.0)
			for row in 3:
				var hill_at=polar(angle+rng.randf_range(-.05,.05),ring-size*1.4-46.0-row*rng.randf_range(38,62))
				if land.sample(Vector2(hill_at.x,hill_at.z)).x<24.0 or rng.randf()>.72: continue
				var hill=rng.randf_range(18,34)*(1.0-.2*row)*lerpf(.7,1.0,swell)
				kit_scenery(HILLS[rng.randi()%HILLS.size()],false,hill_at,Vector3(hill,hill*rng.randf_range(.8,1.2),hill),rng.randi()%6*PI/3.0)

static func polar(angle,reach):
	return Vector3(cos(angle)*reach,0,sin(angle)*reach)

func plant_forest(land,rng):
	var shape=forest_shape()
	var spacing=13.0
	var rows=int(FAR_FOREST/spacing)
	for row in range(-rows,rows+1):
		for column in range(-rows,rows+1):
			var at=Vector2(column+.5*(row&1),row*.87)*spacing+Vector2(rng.randf_range(-4,4),rng.randf_range(-4,4))
			var reach=at.length()
			if reach>FAR_FOREST: continue
			# Far forest has twice the spacing, as each shape stands for more trees.
			if reach>CLOSE_FOREST and column&1: continue
			var spot=land.sample(at)
			var where=Vector3(at.x,0,at.y)
			# Low hills rise where forest gives way to field, tying the two together.
			if reach>70.0 and spot.y>.12 and spot.y<.7 and spot.x>16.0 and rng.randf()<(.16 if reach<240.0 else .05):
				var hill=rng.randf_range(11,24)
				var kinds=WOODED if hill<14.0 else HILLS
				if distance_to_path(where+Vector3.UP*hill)>hill*1.4+6.0:
					kit_scenery(kinds[rng.randi()%kinds.size()],false,where,Vector3(hill,hill*rng.randf_range(.6,1.0),hill),rng.randi()%6*PI/3.0)
					continue
			if spot.y<rng.randf(): continue
			if reach<CLOSE_FOREST:
				var size=rng.randf_range(5.5,8.0)
				if distance_to_path(where+Vector3.UP*size*2.0)<size+6.0: continue
				trees.append([where,size])
				var id=CLUMPS[rng.randi()%CLUMPS.size()]
				kit_scenery(id,true,where,Vector3.ONE*size,rng.randf()*TAU)
			else:
				var size=rng.randf_range(7.5,10.0)
				add_scenery("far-forest",shape,shapes_material,false,where,Vector3(size,size*rng.randf_range(.9,1.2),size),rng.randf()*TAU)

# Three decks of cloud: far overhead, around the top of the dive, and scattered low.
func plant_clouds(rng):
	var big=stage.kit.geometry("medieval/cloud_big")
	var small=stage.kit.geometry("medieval/cloud_small")
	for deck in [[26,84.0,160.0,20.0,280.0,16.0,36.0],[34,38.0,80.0,14.0,190.0,7.0,17.0],[14,14.0,34.0,46.0,300.0,6.0,14.0]]:
		var placed=0
		var tries=0
		while placed<deck[0] and tries<400:
			tries+=1
			var size=rng.randf_range(deck[5],deck[6])
			var at=Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(deck[3],deck[4])
			at.y=rng.randf_range(deck[1],deck[2])
			if distance_to_path(at)<size+5.0: continue
			placed+=1
			add_scenery("cloud-big" if placed%3 else "cloud-small",big if placed%3 else small,cloud_material,false,at,Vector3(size,size*rng.randf_range(.62,.95),size)*.56,rng.randf()*TAU)

func warm():
	if not planted: plant_land()

func enter():
	super()
	if not planted: plant_land()
	sky_material.set_shader_parameter("dome",true)
	sky_material.set_shader_parameter("sun_direction",SUN_DIRECTION)
	sky_material.set_shader_parameter("clear_horizon",1.0)
	sky_material.set_shader_parameter("horizon_haze",mist_color)
	sky_material.set_shader_parameter("haze_band",.05)
	var camera=stage.camera
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.fov=72
	previous_near=camera.near
	camera.near=NEAR
	stage.light_source.shadow_enabled=Settings.values.shadows
	stage.light_source.light_energy=Settings.sun_energy(.7)
	haze.visible=Settings.values.blur
	Settings.thin_grass(patches[0])
	shine_from(SUN_DIRECTION)

func actors_ready():
	stage.hero_meshes=stage.hero.find_children("*","MeshInstance3D",true,false)
	stage.hero.move()
	trail=ElementTrail.new()
	trail.element=arcade.player.e
	trail.flying=true
	trail.carried=true
	trail.size=TRAIL_SIZE
	trail.heading=heading_of(game.flier_pose()[1])
	add_child(trail)
	grade_changed(arcade.current_grade(),Color.WHITE)

# As its +x, the way the flier goes.
func heading_of(forward):
	var side=forward.cross(Vector3.UP).normalized()
	return Basis(forward,side.cross(forward),side)

func grade_changed(tier,_tint):
	if not trail: return
	trail.set_grade(tier)
	trail.visible=tier>=1 and Settings.values.particles

func leave():
	if trail: trail.queue_free()
	trail=null
	if stage: stage.camera.near=previous_near

func reward():
	stage.hero.play("Jump_Start",.23)

func conclude():
	stage.hero.play("Jump_Idle")
	stage.other.play("Melee_Blocking")

# Takes a point in the stage's own space, like everything in the game's path.
func canvas_point(at):
	var camera=stage.camera
	var world=stage.to_global(at)
	if camera.is_position_behind(world): return Vector2(360,1000)
	return camera.unproject_position(world)*720.0/camera.get_viewport().size.x

func place_camera(pose):
	var along=game.distance() if arcade.result<0 else game.stop_distance
	var at=game.offset if arcade.result<0 else game.stop_offset
	var frame=game.path_frame(along)
	var from=game.world_point(along-CHASE,at*.72)+frame[1]*LIFT
	var look=game.world_point(along+game.view_radius(along)*LEAD,at*.55)
	var up=frame[1]
	# Swing behind the dive quickly, so the flier never slides out of frame.
	var u=arcade.finish_progress()
	if u>0:
		var settled=smoothstep(0.0,.3,u)
		from=from.lerp(pose[0]-pose[1]*CHASE+Vector3.UP*LIFT,settled)
		# Follow the flier through its turn, then settle on the enemy.
		look=look.lerp(pose[0]+pose[1]*10.0,settled).lerp(game.TARGET,smoothstep(.45,.9,u))
		up=up.lerp(Vector3.UP,settled).normalized()
	stage.camera.transform=Transform3D.IDENTITY.looking_at(look-from,up)
	stage.camera.position=from

func place_flier(pose):
	var forward=pose[1]
	var right=forward.cross(pose[2]).normalized()
	var up=right.cross(forward)
	# Models face +Z. Lean into the steering, and pitch with it.
	var basis=Basis(-right,up,forward)
	basis=basis.rotated(forward,game.drift.x*.055)
	basis=basis.rotated(right,game.drift.y*.03)
	var hero=stage.hero
	hero.transform=Transform3D(basis.scaled(Vector3.ONE*HERO_SIZE),pose[0]-up*HERO_LOW)
	if not hero.player.is_playing(): hero.play("Jump_Idle")
	if trail:
		trail.global_position=stage.to_global(pose[0]-forward*TRAIL_BEHIND+up*(HERO_SIZE*trail.ON_BACK-HERO_LOW))
		trail.turn(heading_of(forward))
		trail.set_drift(TRAIL_PACE-(game.SPEED*arcade.pace_multiplier() if arcade.result<0 else 0.0))

func place_target(pose):
	var other=stage.other
	var hover=1.2 if other.k==2 else 0.0
	var scale_factor=.92 if other.k==1 else 1.15
	other.position=Vector3(0,hover,0)
	other.rotation=Vector3(0,atan2(pose[0].x,pose[0].z),0)
	other.scale=Vector3.ONE*scale_factor

func place_rings():
	for i in ring_nodes.size():
		var node=ring_nodes[i]
		# Endless play keeps fewer rings at a time than there are nodes.
		if i>=game.rings.size():
			node.visible=false
			glow_nodes[i].visible=false
			continue
		var ring=game.rings[i]
		var age=arcade.fx.clock-ring.time
		var ahead=i-game.next_ring
		var fading=ring.state!=game.WAITING and age<RING_FADE
		node.visible=fading or (ring.state==game.WAITING and ahead<VISIBLE_RINGS and arcade.result<0)
		var glow=glow_nodes[i]
		glow.visible=node.visible and Settings.values.particles
		if not node.visible: continue
		var frame=game.path_frame(ring.distance)
		var radius=game.ring_radius(ring)
		var color=RING_NEXT if ahead==0 else RING_LATER
		var burn=BURN_NEXT if ahead==0 else BURN_LATER
		var alpha=1.0 if ahead==0 else .86-.2*ahead
		# The next ring breathes, so the eye finds it.
		var flare=.35+.35*sin(arcade.fx.clock*7.0) if ahead==0 else 0.0
		if fading:
			var left=1.0-age/RING_FADE
			color=RING_PASSED if ring.state==game.PASSED else RING_MISSED
			burn=BURN_PASSED if ring.state==game.PASSED else BURN_MISSED
			alpha=left
			flare=1.0
			if ring.state==game.PASSED: radius*=1.0+.5*(1.0-left)
		# Each ring starts its turn somewhere different, so they never line up.
		var spin=arcade.fx.clock*RING_SPIN*(1.25 if ahead==0 else 1.0)+ring.distance/(Game.RING_GAP*Game.SPEED)*1.7
		var band=node.material_override
		band.set_shader_parameter("tint",Color(color,alpha))
		band.set_shader_parameter("spin",spin)
		var light=glow.material_override
		light.set_shader_parameter("tint",Color(color,alpha*(1.0 if ahead==0 else .55)))
		light.set_shader_parameter("spin",spin)
		for look in [band,light]: look.set_shader_parameter("burn",burn)
		light.set_shader_parameter("flare",flare)
		var at=game.world_point(ring.distance,ring.offset)
		# A torus lies around its Y axis, which here runs along the path.
		node.transform=Transform3D(Basis(frame[0],frame[2],frame[1]).scaled(Vector3.ONE*radius),at)
		# The glow's square faces back along the path, with x right and y up.
		glow.transform=Transform3D(Basis(frame[0],frame[1],-frame[2]).scaled(Vector3.ONE*radius*GLOW_REACH),at)

func place_sky():
	var eye=stage.camera.global_position
	var flat_eye=Vector2(eye.x,eye.z)
	ground.global_position=Vector3(eye.x,0,eye.z)
	for material in [ground_material,scenery_material,shapes_material,cloud_material]:
		material.set_shader_parameter("planet_eye",flat_eye)
	cloud_material.set_shader_parameter("drift",arcade.t*.7)
	sky_material.set_shader_parameter("drift",breeze())

func place_land():
	var low=stage.camera.position.y<GRASS_HEIGHT
	for node in patches:
		node.visible=low and Settings.values.grass>0

func render():
	var pose=game.flier_pose()
	place_camera(pose)
	place_flier(pose)
	place_target(pose)
	place_sky()
	place_land()
	place_rings()
