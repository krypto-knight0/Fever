extends "res://scripts/minigames/outdoor_scene.gd"

# Real 3D perspective along a diagonal course of bluffs, so sun shadows work here.
# Past the bluffs a whole valley opens out: fields and a river, forest, hills and
# a mountain range, softened by haze and blur. It slides by at the course's own
# ground speed, so everything moves with true parallax.
const StageGrass=preload("res://scripts/stage_grass.gd")
const Settings=preload("res://scripts/settings.gd")
const LandScene=preload("res://scripts/minigames/land_scene.gd")
const HILLS=["medieval/hills_A_trees","medieval/hills_B_trees","medieval/hills_C_trees","medieval/hills_A","medieval/hills_B"]
const MOUNTAINS=["medieval/mountain_A_grass","medieval/mountain_B_grass","medieval/mountain_C_grass","medieval/mountain_A_grass_trees"]
# The battle map's own trees and grass tiles, so the near land matches the board.
const TREES=["medieval/tree_single_A","medieval/tree_single_B"]
const TILE="medieval/square_grass"
const ElementTrail=preload("res://scripts/element_trail.gd")
# The trail leaves from between the wings (ElementTrail.ON_BACK), a few pixels behind
# and a little further away than the body, so the body hides its head. It only ever
# grows back from here, so no grade shows ahead of the flier.
const TRAIL_BACK=8.0
const TRAIL_BEHIND=30.0
# How far below its middle a flier's feet are.
const FEET=62.0
# The flier's element trails behind it once the grade reaches a Glance.
var trail
# Each flap bursts in the flier's element under its feet. They overlap, so a few take
# turns.
const FlapBurst=preload("res://scripts/flap_burst.gd")
const BURSTS=3
var bursts=[]
var next_burst=0
# A tile is twice as wide as it is tall. Stacks reach this far down the canvas,
# past the bottom of the view.
const TILE_DEPTH=1500.0
# Rows of tile stacks between the course and the valley, falling away from it:
# spacing, count, where the row starts, the canvas height of their crowns and how
# much it wanders, how far behind the course, and the hills' width and height.
const HILL_ROWS=[
	{"spacing":250.0,"count":11,"start":640.0,"crown":1000.0,"wander":45.0,"back":1500.0,"width":560.0,"height":760.0,"trees":2},
	{"spacing":215.0,"count":12,"start":480.0,"crown":1110.0,"wander":55.0,"back":960.0,"width":470.0,"height":800.0,"trees":1},
	{"spacing":185.0,"count":11,"start":330.0,"crown":1335.0,"wander":18.0,"back":470.0,"width":380.0,"height":520.0,"trees":0}]
# The width of the tile stack under each obstacle tree, its top at the tree's foot.
const KNOLL=360.0
# The camera looks a little down and to the side, along the course's diagonal.
const PITCH=.072
const YAW=-.55
# The valley floor, below the bluff tops, in units of the valley's own space,
# where the camera stands near (0, 1.4, 19) and looks down -z.
const VALLEY_FLOOR=-20.0
const VALLEY_CENTER=Vector3(0,VALLEY_FLOOR,-560)
const VALLEY_SIZE=Vector2(1100,1400)
var patch_mats=[]
var turf_mats=[]
var patches=[]
var patch_cursor=0
var patch_blades
var valley=Node3D.new()
var valley_ground=MeshInstance3D.new()
var valley_material=ShaderMaterial.new()
var scenery_material=ShaderMaterial.new()
var shapes_material=ShaderMaterial.new()
# The near tiles and trees: the map's palette, misting over sooner than the valley,
# so each row back is paler.
var tile_material=ShaderMaterial.new()
var cloud_material=ShaderMaterial.new()
var haze=MeshInstance3D.new()
var blur=ShaderMaterial.new()
var batches={}
var planted=false
# Endless Practice flies on without end, so it has a valley of its own that repeats
# every LOOP_PERIOD of slide, in bands copied LOOP_COPIES times along the way it
# slides, with the far mountains standing still behind. The classic valley hides.
# The slide is the valley's own -x and +z, at the course's slope (Flier.FLIGHT_SLOPE).
const LOOP_SLIDE=Vector3(-1,0,1.35)
const LOOP_PERIOD=240.0
const LOOP_COPIES=4
# The bands' reach across the slide, as 1.35 x + z, and from where forest starts.
const LOOP_ACROSS=Vector2(-1000.0,60.0)
const LOOP_FOREST_FROM=-190.0
const LOOP_GROUND_SIZE=Vector2(1200,1640)
const LOOP_GROUND_CENTER=Vector3(150,VALLEY_FLOOR,-680)
var classic_nodes=[]
var loop_nodes=[]
var far_range=Node3D.new()
var classic_plane
var loop_plane

func _init():
	sky_color=Color("8ed9ed")
	mist_color=Color("a4dcee")
	# The painted sky meets the valley at the camera's level line.
	skyline=700.0-tan(PITCH)*1600.0
	# The sun hangs at the upper left, so the light can come from over the
	# player's shoulder.
	sun_x=-2.25

func build():
	super()
	patch_blades=StageGrass.patch()
	for amount in [.0,.38,.14,.0]:
		var blade=ShaderMaterial.new()
		blade.shader=preload("res://scripts/shaders/map_grass_blade.gdshader")
		blade.set_shader_parameter("haze",amount)
		blade.set_shader_parameter("haze_color",mist_color)
		patch_mats.append(blade)
		var turf=ShaderMaterial.new()
		turf.shader=preload("res://scripts/shaders/flight_turf.gdshader")
		turf.set_shader_parameter("palette",PALETTE)
		turf.set_shader_parameter("density",amount)
		turf.set_shader_parameter("mist",mist_color)
		turf_mats.append(turf)
	turf_mats[0].set_shader_parameter("density",.62)
	build_valley()

func build_valley():
	add_child(valley)
	valley_material.shader=preload("res://scripts/shaders/flight_valley.gdshader")
	valley_material.set_shader_parameter("offset",Vector2(VALLEY_CENTER.x,VALLEY_CENTER.z))
	var plane=PlaneMesh.new()
	plane.size=VALLEY_SIZE
	valley_ground.mesh=plane
	valley_ground.material_override=valley_material
	valley_ground.position=VALLEY_CENTER
	valley_ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	valley.add_child(valley_ground)
	for material in [scenery_material,shapes_material]:
		material.shader=preload("res://scripts/shaders/range_scenery.gdshader")
		material.set_shader_parameter("haze_near",60.0)
		material.set_shader_parameter("haze_far",820.0)
	scenery_material.set_shader_parameter("palette",preload("res://art/medieval/hexagons_medieval.png"))
	shapes_material.set_shader_parameter("painted",false)
	tile_material.shader=preload("res://scripts/shaders/range_scenery.gdshader")
	tile_material.set_shader_parameter("haze_near",14.0)
	tile_material.set_shader_parameter("haze_far",130.0)
	tile_material.set_shader_parameter("palette",preload("res://art/medieval/hexagons_medieval.png"))
	cloud_material.shader=preload("res://scripts/shaders/range_cloud.gdshader")
	cloud_material.set_shader_parameter("shadow",cloud_shadow)
	cloud_material.set_shader_parameter("light",cloud_light)
	cloud_material.set_shader_parameter("sun_direction",Vector3(.6,.45,-.65))
	# Softens the valley over the whole screen, leaving the course sharp.
	haze.mesh=QuadMesh.new()
	haze.mesh.size=Vector2(2,2)
	blur.shader=preload("res://scripts/shaders/distance_blur.gdshader")
	blur.set_shader_parameter("near_distance",55.0)
	blur.set_shader_parameter("far_distance",240.0)
	blur.render_priority=-1
	haze.material_override=blur
	haze.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.custom_aabb=AABB(Vector3.ONE*-9000,Vector3.ONE*18000)
	add_child(haze)

# --- The valley, planted once, the same every time ---------------------------

func add_scenery(id,mesh,material,at,size,yaw=0.0):
	if not batches.has(id): batches[id]=[mesh,material,[]]
	batches[id][2].append(Transform3D(Basis(Vector3.UP,yaw).scaled(size),at))

func kit_scenery(id,at,size,yaw=0.0):
	add_scenery(id,stage.kit.geometry(id),scenery_material,at,size,yaw)

func finish_scenery(parent=valley):
	var made=[]
	for entry in batches.values():
		var batch=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=entry[0]
		batch.instance_count=entry[2].size()
		var bounds=AABB(entry[2][0].origin,Vector3.ZERO)
		for i in entry[2].size():
			batch.set_instance_transform(i,entry[2][i])
			bounds=bounds.expand(entry[2][i].origin)
		var node=MultiMeshInstance3D.new()
		node.multimesh=batch
		node.material_override=entry[1]
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb=bounds.grow(130)
		parent.add_child(node)
		made.append(node)
	batches.clear()
	return made

func plant_valley():
	planted=true
	var rng=RandomNumberGenerator.new()
	rng.seed=29
	plant_forest(rng)
	plant_hills(rng)
	plant_clouds(rng)
	classic_nodes=finish_scenery()

# --- The endless valley, planted the first time it's flown ----------------------

# One period of slide, in the valley's own space: where the land repeats.
func loop_period():
	return -LOOP_SLIDE*LOOP_PERIOD

# A point's place in the band: how far along the slide, in periods, and across it.
func loop_spot(x,z):
	var period=loop_period()
	return Vector2((x*period.x+z*period.z)/period.length_squared(),LOOP_SLIDE.z*x+z)

# The point at a place in the band.
func loop_point(along,across):
	var period=loop_period()
	var x=(along*period.length_squared()-period.z*across)/(period.x-period.z*LOOP_SLIDE.z)
	return Vector3(x,VALLEY_FLOOR,across-LOOP_SLIDE.z*x)

# Split across the slide, so the copies out of view are skipped.
func loop_key(id,across):
	return id+"-"+str(clampi(int(-across/330.0),0,3))

func plant_loop():
	var rng=RandomNumberGenerator.new()
	rng.seed=31
	var shape=LandScene.forest_shape()
	# Forest, sparser further off as in the classic valley.
	var across=LOOP_FOREST_FROM
	while across>LOOP_ACROSS.x:
		var spacing=14.0*(1.0 if across>-420.0 else 1.5)
		var along=0.0
		while along<1.0:
			var at=loop_point(along+rng.randf_range(-.01,.01),across+rng.randf_range(-4,4))
			along+=spacing/loop_period().length()
			var spot=loop_spot(at.x,at.z)
			if spot.x<0.0 or spot.x>=1.0: continue
			var wood=.5+.5*sin(at.x*.017-.4)*sin(at.z*.021+1.2)
			if wood<rng.randf_range(.45,.8): continue
			if absf(at.z-river_z(at.x))<16.0: continue
			var size=rng.randf_range(6.5,9.5)
			add_scenery(loop_key("loop-forest",spot.y),shape,shapes_material,at,Vector3(size,size*rng.randf_range(.9,1.25),size),rng.randf()*TAU)
		# Across is 1.35 x + z, which runs 1.68 times as fast as distance.
		across-=spacing*(.87 if across>-420.0 else 1.3)*1.68
	for i in 26:
		var at=loop_point(rng.randf(),rng.randf_range(-760,-280))
		if absf(at.z-river_z(at.x))<30.0: continue
		var size=rng.randf_range(30,60)
		var rise=size*rng.randf_range(.6,1.0)
		var id=HILLS[rng.randi()%HILLS.size()]
		add_scenery(loop_key(id,at.z+LOOP_SLIDE.z*at.x),stage.kit.geometry(id),scenery_material,at+Vector3(0,-rise*.3,0),Vector3(size,rise,size),rng.randi()%6*PI/3.0)
	var big=stage.kit.geometry("medieval/cloud_big")
	var small=stage.kit.geometry("medieval/cloud_small")
	for i in 12:
		var at=loop_point(rng.randf(),rng.randf_range(-650,-260))
		var size=rng.randf_range(22,40)
		at.y=rng.randf_range(4,40)
		add_scenery(loop_key("cloud-big" if i%3 else "cloud-small",at.z+LOOP_SLIDE.z*at.x),big if i%3 else small,cloud_material,at,Vector3(size,size*rng.randf_range(.6,.9),size)*.56,rng.randf()*TAU)
	var band=finish_scenery()
	for node in band:
		loop_nodes.append(node)
		for k in range(1,LOOP_COPIES):
			var copy=MultiMeshInstance3D.new()
			copy.multimesh=node.multimesh
			copy.material_override=node.material_override
			copy.cast_shadow=node.cast_shadow
			copy.custom_aabb=node.custom_aabb
			copy.position=loop_period()*k
			valley.add_child(copy)
			loop_nodes.append(copy)
	# The mountains closing the valley, too far off for the slide to show.
	add_child(far_range)
	far_range.rotation=Vector3(0,YAW,0)
	for i in 26:
		var x=lerpf(-300,460,i/25.0)+rng.randf_range(-16,16)
		var z=-rng.randf_range(820,920)
		var size=rng.randf_range(100,150)
		var tall=size*rng.randf_range(.5,.7)
		kit_scenery(MOUNTAINS[i%MOUNTAINS.size()],Vector3(x,VALLEY_FLOOR-tall*.45,z),Vector3(size,tall,size),rng.randi()%6*PI/3.0)
	finish_scenery(far_range)
	loop_plane=PlaneMesh.new()
	loop_plane.size=LOOP_GROUND_SIZE

# Shows the classic valley or the endless one.
func choose_valley(looping):
	if looping and loop_nodes.is_empty(): plant_loop()
	if classic_plane==null: classic_plane=valley_ground.mesh
	for node in classic_nodes: node.visible=not looping
	for node in loop_nodes: node.visible=looping
	far_range.visible=looping
	valley_ground.mesh=loop_plane if looping else classic_plane
	var center=LOOP_GROUND_CENTER if looping else VALLEY_CENTER
	valley_ground.position=center
	valley_material.set_shader_parameter("offset",Vector2(center.x,center.z))
	var period=loop_period()
	valley_material.set_shader_parameter("period",Vector2(period.x,period.z) if looping else Vector2.ZERO)

# Whether a point can come into view. The view is narrow, and the valley slides
# left and toward the camera through the round, so the right side reaches further.
static func in_view(x,z,margin=0.0):
	var away=19.0-z
	return x>-away*.26-margin-20.0 and x<away*.26+margin+70.0

# Woods in loose patches, standing back from the river.
func plant_forest(rng):
	var shape=LandScene.forest_shape()
	var spacing=14.0
	var z=-190.0
	while z>-720.0:
		var x=-260.0
		while x<300.0:
			var at=Vector3(x+rng.randf_range(-4,4),VALLEY_FLOOR,z+rng.randf_range(-4,4))
			x+=spacing*(1.0 if z>-420.0 else 1.5)
			if not in_view(at.x,at.z,10.0): continue
			var wood=.5+.5*sin(at.x*.017-.4)*sin(at.z*.021+1.2)
			if wood<rng.randf_range(.45,.8): continue
			if absf(at.z-river_z(at.x))<16.0: continue
			var size=rng.randf_range(6.5,9.5)
			add_scenery("valley-forest",shape,shapes_material,at,Vector3(size,size*rng.randf_range(.9,1.25),size),rng.randf()*TAU)
		z-=spacing*(.87 if z>-420.0 else 1.3)

static func river_z(x):
	return -430.0+38.0*sin(x*.012+.7)+16.0*sin(x*.031-1.1)

# Rolling hills across the middle distance, and a mountain range closing the valley.
func plant_hills(rng):
	for i in 40:
		var z=-rng.randf_range(300,700)
		var x=rng.randf_range(-220,320)
		if not in_view(x,z,30.0) or absf(z-river_z(x))<30.0: continue
		var size=rng.randf_range(30,60)
		var rise=size*rng.randf_range(.6,1.0)
		# Sunk to their rounded tops: the kit's hills stand on straight hex sides.
		kit_scenery(HILLS[rng.randi()%HILLS.size()],Vector3(x,VALLEY_FLOOR-rise*.3,z),Vector3(size,rise,size),rng.randi()%6*PI/3.0)
	# Only the upper slopes show: the kit's peaks stand on tall straight sides.
	for i in 26:
		var x=lerpf(-300,460,i/25.0)+rng.randf_range(-16,16)
		var z=-rng.randf_range(820,920)
		var size=rng.randf_range(100,150)
		var tall=size*rng.randf_range(.5,.7)
		kit_scenery(MOUNTAINS[i%MOUNTAINS.size()],Vector3(x,VALLEY_FLOOR-tall*.45,z),Vector3(size,tall,size),rng.randi()%6*PI/3.0)

# A few low clouds over the valley, below the painted ones.
func plant_clouds(rng):
	var big=stage.kit.geometry("medieval/cloud_big")
	var small=stage.kit.geometry("medieval/cloud_small")
	for i in 16:
		var z=-rng.randf_range(260,650)
		var x=rng.randf_range(-170,300)
		if not in_view(x,z,40.0): continue
		var size=rng.randf_range(22,40)
		var at=Vector3(x,rng.randf_range(4,40),z)
		add_scenery("cloud-big" if i%3 else "cloud-small",big if i%3 else small,cloud_material,at,Vector3(size,size*rng.randf_range(.6,.9),size)*.56,rng.randf()*TAU)

# The valley slides along the course's diagonal, level with the ground.
func place_valley():
	var scroll=game.flight_scroll*game.FLIGHT_SPEED*.01
	# Each period of the endless valley looks the same as the last.
	if arcade.endless: scroll=fposmod(scroll,LOOP_PERIOD)
	valley.position=Basis(Vector3.UP,YAW)*Vector3(-1,0,game.FLIGHT_SLOPE)*scroll
	valley_material.set_shader_parameter("shade_drift",arcade.t*2.2)
	cloud_material.set_shader_parameter("drift",arcade.t*.5)

func warm():
	if not planted: plant_valley()

func enter():
	super()
	if not planted: plant_valley()
	choose_valley(arcade.endless)
	valley.rotation=Vector3(0,YAW,0)
	for material in [valley_material,scenery_material,shapes_material,tile_material,cloud_material]:
		material.set_shader_parameter("mist",mist_color)
	valley_material.set_shader_parameter("cloud_shade_on",Settings.values.clouds)
	sky_material.set_shader_parameter("horizon_haze",mist_color)
	sky_material.set_shader_parameter("haze_band",.04)
	haze.visible=Settings.values.blur
	var camera=stage.camera
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.rotation=Vector3(-PITCH,YAW,0)
	camera.fov=rad_to_deg(2.0*atan(700.0/game.FLIGHT_DISTANCE))
	camera.position=camera.basis.z*(game.FLIGHT_DISTANCE+game.FLIGHT_PLANE)*.01
	var trails=stage.trails
	var scale_xy=(camera.position.length()-trails.DEPTH)*100.0/game.FLIGHT_DISTANCE
	trails.basis=camera.basis.scaled_local(Vector3(scale_xy,scale_xy,1))
	trails.visible=Settings.values.particles
	patch_blades.visible_instance_count=Settings.blades(patch_blades.instance_count)
	# The clouds light up toward the painted sun. The map's sun leans from its
	# side of the sky round toward the camera, high up, so the faces turned to
	# the player stay lit and shadows fall back and away from the sun.
	var sun=painted_sun(game.FLIGHT_DISTANCE)
	cloud_material.set_shader_parameter("sun_direction",sun)
	stage.light_source.shadow_enabled=Settings.values.shadows
	stage.light_source.light_energy=Settings.sun_energy(.7)
	shine_from(over_shoulder(sun))

const LIGHT_RISE=.92
func over_shoulder(sun):
	var behind=stage.camera.basis.z
	var side=Vector3(sun.x,0,sun.z).normalized()
	var flat=(side*.6+Vector3(behind.x,0,behind.z).normalized()).normalized()
	return flat*cos(LIGHT_RISE)+Vector3.UP*sin(LIGHT_RISE)

func actors_ready():
	stage.hero_meshes=stage.hero.find_children("*","MeshInstance3D",true,false)
	stage.other.hide()
	stage.hero.move()
	trail=ElementTrail.new()
	trail.element=arcade.player.e
	trail.flying=true
	# It flies toward the right of the screen, along the camera's +x.
	trail.heading=stage.camera.basis
	trail.size=.75
	add_child(trail)
	for i in BURSTS:
		var each=FlapBurst.new()
		each.element=arcade.player.e
		each.basis=stage.camera.basis
		add_child(each)
		bursts.append(each)
	grade_changed(arcade.current_grade(),arcade.RESULT_COLORS[arcade.current_grade()])

func leave():
	super()
	if trail: trail.queue_free()
	trail=null
	for each in bursts: each.queue_free()
	bursts.clear()

func grade_changed(tier,_tint):
	if not trail: return
	trail.set_grade(tier)
	# The course scrolls by as fast as the flier's wake, in world units.
	trail.set_drift((462+58*tier)*.01)
	trail.visible=tier>=1 and Settings.values.particles

# A volley on its way, with its trails, and a gate lit by the flier's own.
func show_off():
	game.items[0][0]=game.FLIER_X+60.0
	game.items[1][0]=game.VOLLEY_START-120.0
	burst_below()

func flapped():
	stage.hero.play("Jump_Start",.23)
	burst_below()

func burst_below():
	if bursts.is_empty() or not Settings.values.particles: return
	for each in bursts: each.let_go()
	var each=bursts[next_burst%bursts.size()]
	next_burst+=1
	each.position=feet()
	each.go()

func feet():
	var pos=game.flier_position()
	return stage.camera.basis*Vector3(pos.x-12-360,700-pos.y-FEET,game.FLIGHT_PLANE-TRAIL_BEHIND)*.01

func conclude():
	stage.other.show()
	stage.other.play("Melee_Blocking")
	stage.hero.play("Jump_Idle")

func breeze():
	return game.flight_scroll*.012

# Blades on top of a bluff. The same patch serves each block.
func grass_patch(x,y,z,width,rot,material_index):
	if patch_cursor==patches.size():
		var node=MultiMeshInstance3D.new()
		node.multimesh=patch_blades
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=1.0
		add_child(node)
		patches.append(node)
	var patch=patches[patch_cursor]
	patch_cursor+=1
	patch.visible=Settings.values.grass>0
	patch.material_override=patch_mats[material_index]
	var view=stage.camera.basis
	patch.transform=Transform3D(view*Basis.from_euler(rot).scaled(Vector3.ONE*width/264.0),view*Vector3(x-360,700-y,z)*.01)

# Rows of the battle map's grass tiles, stacked into terraces, run along the same
# diagonal as the gates and step down from the course toward the valley, with the
# map's trees on the further ones and flowers on the nearest. Real depth shrinks
# the far rows and exposes more of the course to the right.
func backdrop():
	var scroll=game.flight_scroll*game.FLIGHT_SPEED
	for layer in HILL_ROWS.size():
		var row=HILL_ROWS[layer]
		var count=row.count
		for i in count:
			var x=fposmod(i*row.spacing-scroll,count*row.spacing)-row.start
			var z=game.FLIGHT_PLANE-game.course_depth(x)-row.back
			# Each stack stands a whole number of half tiles above its neighbors, so
			# the row reads as terraces of the board's tiles.
			var wide=row.spacing*1.02
			var crown=row.crown+round(sin(i*3.7)*row.wander/(wide*.25))*wide*.25
			tile_stack(x,crown,z,wide)
			if layer==HILL_ROWS.size()-1:
				grass_patch(x,crown,z,wide*.4,Vector3(0,atan(game.FLIGHT_SLOPE),0),2)
				plant(["mushrooms","flowers","grass"][i%3],x,crown,z,89,57,72,i,2)
			for t in row.trees:
				var off=(t-(row.trees-1)*.5)*wide*.4+sin(i*2.1+t)*12.0
				hill_tree(TREES[(i+t)%TREES.size()],x+off,crown+4,z-t*12.0,(250.0+60.0*cos(i*1.7+t))*(1.0 if layer==1 else .85),i*1.9+t)

# Grass tiles from the battle map, stacked from `top` down out of view, squared
# to the camera like the board's own rows.
func tile_stack(x,top,z,wide):
	var tall=wide*.5
	var y=top
	while y<TILE_DEPTH:
		stage.prop(TILE,x,y+tall*.5,z,wide,tall,wide,Vector3(0,YAW,0)).material_override=tile_material
		y+=tall

# One of the map's trees standing on a stack, this many canvas pixels tall, turned
# its own fixed way.
func hill_tree(id,x,foot,z,tall,yaw):
	var size=stage.kit.geometry(id).get_aabb().size
	size*=tall/size.y
	stage.prop(id,x,foot-size.y*.5,z,size.x,size.y,size.z,Vector3(0,yaw,0)).material_override=tile_material
func render():
	patch_cursor=0
	place_valley()
	super()
	var hero=stage.hero
	var other=stage.other
	var camera=stage.camera
	stage.trails.begin_frame(arcade)
	var pos=game.flier_position()
	var dive=arcade.finish_progress()
	var bank=lerpf(clampf(-game.vy*.00065,-.45,.37),-.92,smoothstep(.06,.75,dive))
	stage.pose_at(hero,pos.x,pos.y+64,game.FLIGHT_PLANE,.60+.12*dive,1.91-.95*dive,bank)
	if trail: trail.global_position=stage.to_global(camera.basis*Vector3(pos.x-TRAIL_BACK-360,700-pos.y-64+hero.scale.y*trail.ON_BACK*100,game.FLIGHT_PLANE-TRAIL_BEHIND)*.01)
	for each in bursts: each.hold(feet())
	if arcade.result>=0:
		var x=lerpf(915,547,smoothstep(0.0,.65,dive))
		# The enemy waits on a stack of tiles of its own.
		tile_stack(x,1153,95,400)
		grass_patch(x,1153,95,300,Vector3(.22,.04,0),3)
		stage.pose_at(other,x,1142,194,.64 if other.k==1 else .77,-.77)
	if not hero.player.is_playing() and arcade.result<0: hero.play("Jump_Idle")
	for o in game.items:
		var x=o[0]
		var ceiling=o[1]-o[2]*.5
		var canopy=o[1]+o[2]*.5
		if x>=-145 and x<=1150:
			# Scale all axes together. The bluff carries the tree at the gate
			# height, so neither distance nor gap height stretches the crown.
			var z=game.FLIGHT_PLANE-game.course_depth(x)
			# Each gate's tree keeps one look and one turn of its own all the way.
			var id=TREES[int(o[1])%TREES.size()]
			var dimensions=stage.kit.geometry(id).get_aabb().size
			dimensions*=268.0/dimensions.x
			var ground=canopy+dimensions.y
			var rot=camera.basis*Basis(Vector3.UP,o[1]*.013)
			stage.prop(id,x,canopy+dimensions.y*.5,z,dimensions.x,dimensions.y,dimensions.z,rot.get_euler()).material_override=tile_material
			# A stack of the map's tiles rises to the tree, out of view below.
			tile_stack(x,ground,z,KNOLL)
			grass_patch(x,ground-4,z,KNOLL*.5,Vector3(0,.22,0),3)
		if x>game.VOLLEY_START or game.volley_x(x)< -75: continue
		for j in ceili((ceiling-138)/43.0):
			var goal_y=ceiling-8-j*43
			var spread=j*43/maxf(1,ceiling-138)
			var p=game.volley_position(x,goal_y,spread)
			var tangent=game.volley_position(x-1,goal_y,spread)-p
			var dart=stage.prop("arrow_bow",p.x,p.y,game.FLIGHT_PLANE,17,18,70,Vector3(0,PI/2,0))
			dart.basis=camera.basis*Basis(Vector3.BACK,-tangent.angle())*dart.basis
			stage.trails.volley(game,x,goal_y,spread,p,tangent)
	stage.trails.finish_frame()
	for i in range(patch_cursor,patches.size()):
		patches[i].visible=false
