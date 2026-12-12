extends Node3D

# A Rogue map in 3D: KayKit's hexes and road tiles, a building on each node and the
# party's first hero walking between them. Each layer of nodes is a row of hexes, with a
# row of road hexes between it and the next. The camera looks up the road from behind the
# hero. The road the party came by and the nodes it can go to stand higher than the land,
# and kick up dust as they rise and sink. Mist hides what's past the party's sight.
signal landed
signal sounded(id,pitch)
signal strode(k)
const Actor=preload("res://scripts/kay_actor.gd")
const Settings=preload("res://scripts/settings.gd")
const Run=preload("res://scripts/rogue/run.gd")
# How far down the camera looks, in degrees, and its lens: how many canvas pixels a world
# unit takes up at one unit away.
const PITCH=30.0
const LENS=1000.0
# How many pixels that unit has where the hero stands.
const SCALE=80.0
const ROW=1.7320508
# Which sides each road tile reaches. Sides count counterclockwise from the right.
const ROADS={"M":[3],"C":[2,3],"B":[1,3],"A":[0,3],"G":[2,3,4],"D":[1,3,5],"E":[0,1,3],"F":[0,3,5],"H":[0,2,3,4],"I":[1,2,4,5],"J":[0,3,4,5],"K":[1,2,3,4,5],"L":[0,1,2,3,4,5]}
const UP_RIGHT=1
const UP_LEFT=2
const DOWN_LEFT=4
const DOWN_RIGHT=5
# Each kind of node's model, its size, how high its badge floats, and its turn.
const LANDMARKS={
	"camp":["medieval/flag_blue",5.2,1.3,PI*.5-.25],
	"battle":["medieval/building_barracks_red",.68,1.75,0.0],
	"treasure":["chest",1.5,1.75,.5],
	"event":["medieval/building_well_blue",1.5,1.95,0.0],
	"boon":["medieval/building_church_blue",.95,2.1,0.0],
	"shop":["medieval/building_market_yellow",.92,1.7,0.0],
	"boss":["medieval/building_castle_red",.82,3.0,0.0]}
# What fills the land beside the roads on each map, and its light.
const NEAR=[["medieval/trees_B_small","medieval/trees_A_medium","","medieval/building_home_A_blue"],
	["medieval/trees_A_medium","medieval/trees_B_small","medieval/trees_A_large"],
	["medieval/meadow_hills_A","medieval/trees_B_small","medieval/meadow_hills_B",""]]
const FAR=[["medieval/trees_A_large","medieval/meadow_hills_A_trees","medieval/trees_A_medium","medieval/meadow_hills_B","water"],
	["medieval/trees_A_large","medieval/trees_A_large","medieval/meadow_hills_B_trees","medieval/meadow_hills_C_trees","water"],
	["medieval/meadow_mountain_A_grass","medieval/meadow_mountain_B_grass_trees","medieval/meadow_mountain_C_grass","medieval/meadow_hills_C_trees","medieval/trees_A_medium"]]
const SUNS=[Color("fff2dd"),Color("ffdcae"),Color("dbe4ff")]
# Each map's sky: overhead, along the horizon, its clouds' light and shade, the sun's glow,
# and between overhead and the horizon.
const SKIES=[[Color("1560cf"),Color("c4ecf6"),Color("ffffff"),Color("7fa8e4"),Color("ffe9a8"),Color("4fb0ee")],
	[Color("3a55ae"),Color("ffd2a0"),Color("fff3dc"),Color("a87fae"),Color("ffb56a"),Color("e39aa0")],
	[Color("232f86"),Color("c3c4ea"),Color("f6f3ff"),Color("7377c0"),Color("d9d4ff"),Color("6f7fd0")]]
const TONES=["zenith","horizon","cloud_light","cloud_shadow","sun_glow","middle"]
# Where in the picture of the clouds each map looks.
const SKY_PARTS=[0.0,.36,.68]
# How high the party's own nodes and its choices stand, and how long they take to get there.
const LIFT=.5
const LIFT_TIME=.45
# The road gives way to the nodes it leaves behind, and the map is seen before it changes.
const ROAD_WAIT=.14
const LOOK_WAIT=.3
# A building's size before the party has seen it.
const GONE=.01
# The dust a tile kicks up: how many places it comes from, which of the rockfall shader's
# pieces it is, how big it is next to a battle map's, and from when to when it takes.
const PUFFS=10
const DUST=[2,3,4,5]
const GRAIN=3.6
const DUST_FROM=.42
const DUST_TO=1.9
const FLIGHT_TIME=.85
# After a boss, the next map lies this many rows past the last one's camp, so its land goes
# on where the old land ends. The view races on there, and then the hero hops in.
const NEXT_MAP=34*ROW
const FIRST_ROW=-6
const TRIP_TIME=1.5
# How long the shutter is open, in seconds, which is how far the land smears.
const SHUTTER=.035
# How far down the screen the sky reaches, as a share of it.
const SKYLINE=.36
# Where the mist starts past the last node in sight, and how far in it hides everything.
const MIST=[1.5,17.0]
const EDGE=9
const STEP_TIME=.42
var kit
var camera=Camera3D.new()
var env
var sun
var land
var token
var contact
var model
var built=-1
var built_map=-1
var hero_look=[]
var sky=ShaderMaterial.new()
# The road tiles between nodes, by their place in Run.roads.
var lanes={}
# Each node's tile and building, which rise and sink together.
var spots={}
var buildings={}
# How far up the map the view has moved, in world units.
var scroll=0.0

func _ready():
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.fov=rad_to_deg(2*atan(360/LENS))
	camera.rotation_degrees.x=-PITCH
	add_child(camera)
	env=kit.ambience(camera,SKIES[0][1])
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_density=1.0
	env.fog_depth_curve=1.0
	env.fog_sky_affect=0.0
	sky.shader=preload("res://scripts/shaders/rogue_sky.gdshader")
	sky.set_shader_parameter("cloud_map",preload("res://art/sky/rogue_clouds.png"))
	# Painted down to where the land is lost in the mist, well under the true horizon.
	sky.set_shader_parameter("horizon_y",SKYLINE)
	sky.set_shader_parameter("sun_at",Vector2(.77,.15))
	var dome=MeshInstance3D.new()
	dome.mesh=QuadMesh.new()
	dome.mesh.size=Vector2(2,2)
	dome.material_override=sky
	dome.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.custom_aabb=AABB(Vector3.ONE*-9000,Vector3.ONE*18000)
	add_child(dome)
	blur.mesh=dome.mesh
	blur.material_override=ShaderMaterial.new()
	blur.material_override.shader=preload("res://scripts/shaders/ride_blur.gdshader")
	blur.material_override.render_priority=10
	blur.material_override.set_shader_parameter("reach",0.0)
	# Nobody rides along with the view.
	blur.material_override.set_shader_parameter("rider",Vector3.DOWN*999)
	blur.material_override.set_shader_parameter("rider_rect",Vector4(2,2,-1,-1))
	blur.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blur.custom_aabb=dome.custom_aabb
	blur.hide()
	add_child(blur)
	sun=kit.light(self,true)
	sun.rotation_degrees=Vector3(-52,-38,0)
	sun.directional_shadow_max_distance=46
	sun.shadow_opacity=.6
	sun.shadow_blur=1.5
	apply_settings()

func apply_settings():
	if not sun: return
	sun.shadow_enabled=Settings.values.shadows
	sun.light_energy=Settings.sun_energy(.38)

# --- Places ------------------------------------------------------------------------
static func node_at(p):
	return Vector3(p.x*2-Run.LANES+1,0,-p.y*2*ROW)

static func road_at(p):
	return Vector3(p.x*2-Run.LANES+2,0,-(p.y*2+1)*ROW)

# Where the hero stands at a node: on the road in front of its building.
static func stand_at(p):
	return node_at(p)+Vector3(.05,0,.62)

static func length_to(layer):
	return layer*2*ROW

# How high a node stands just now.
func lift_of(p):
	return spots[p].position.y if spots.has(p) else 0.0

# How much of its full size a node's building has, and how high its badge floats for that.
func grown(run,p):
	return buildings[p].scale.x/LANDMARKS[run.nodes[p]][1]

func badge_height(run,p):
	return lift_of(p)+lerpf(.8,LANDMARKS[run.nodes[p]][2],clampf(grown(run,p),0,1))

# A spot on the canvas, and how many pixels a world unit has there.
func canvas_at(at):
	return camera.unproject_position(at)

func scale_at(at):
	return LENS/maxf(1,-(camera.transform.affine_inverse()*at).z)

# Puts the row at `scroll` at this height on a canvas this tall.
func aim(height,base):
	frame=[height,base]
	var below=atan((base-height*.5)/LENS)
	var away=LENS/SCALE/cos(below)
	var down=deg_to_rad(PITCH)+below
	camera.position=Vector3(0,sin(down)*away,cos(down)*away-scroll)

func aim_at(where,height,base):
	scroll=where
	aim(height,base)

# Where the view belongs for the hero as they walk.
func scroll_with_hero():
	return stand_at(Vector2i.ZERO).z-token.position.z

# How far from the camera the mist starts, for a party that sees as far as this layer.
func mist_for(layer):
	return camera.position.distance_to(Vector3(0,0,-length_to(layer)))+MIST[0]

var clear_to=0.0
var frame=[1400.0,1018.0]
# On the way from the last map: its land, and how far along the view is.
var blur=MeshInstance3D.new()
var journeying=false
var behind
var trip=0.0
var lifting
var settling
var flight
# Whether this is a map the party is yet to land on.
var awaiting=false
# Whether the hero is on the road, where the view goes along with them.
var striding=false
func set_mist(layer):
	clear_to=layer
	env.fog_depth_begin=mist_for(layer)
	env.fog_depth_end=env.fog_depth_begin+MIST[1]
	# Land that's all mist would only blot out the sky.
	camera.far=env.fog_depth_end

# --- Building ----------------------------------------------------------------------
func build(run):
	if built==run.map_seed:
		# Coming back from somewhere else, what's next rises again.
		if not visible: pose(run)
		dress(run)
		return
	built=run.map_seed
	awaiting=run.stage=="map" and run.trail.size()==1
	for each in [lifting,settling,flight]:
		if each: each.kill()
	if behind: behind.queue_free()
	behind=null
	blur.hide()
	journeying=awaiting and land!=null and run.map==built_map+1
	built_map=run.map
	if journeying:
		behind=land
		behind.position.z=NEXT_MAP
	elif land: land.queue_free()
	land=Node3D.new()
	add_child(land)
	var dice=RandomNumberGenerator.new()
	dice.seed=run.map_seed
	paint(run.map,run.map,0.0)
	spots.clear()
	lanes.clear()
	buildings.clear()
	clear_to=run.at.y+run.sight()
	var heap={}
	var sides={}
	for p in run.roads:
		var road=run.roads[p]
		var row=p.y*2+1
		for lane in road[0]:
			mark(sides,Vector2i(p.x*2+1,row),DOWN_LEFT if lane==p.x else DOWN_RIGHT)
			mark(sides,Vector2i(lane*2,row-1),UP_RIGHT if lane==p.x else UP_LEFT)
		for lane in road[1]:
			mark(sides,Vector2i(p.x*2+1,row),UP_LEFT if lane==p.x else UP_RIGHT)
			mark(sides,Vector2i(lane*2,row+1),DOWN_RIGHT if lane==p.x else DOWN_LEFT)
	for row in range(FIRST_ROW,Run.BOSS_LAYER*2+12):
		for column in range(-EDGE-1,Run.LANES*2+EDGE):
			# Hexes sit on every other half step, shifted along with each row.
			if posmod(column+row,2): continue
			var cell=Vector2i(column,row)
			var spot=Vector3(column-Run.LANES+1,0,-row*ROW)
			if sides.has(cell):
				var tile=road_tile(sides[cell])
				# Each can rise by itself.
				(spots if row%2==0 else lanes)[Vector2i(column>>1,row>>1)]=put(land,"medieval/hex_road_"+tile[0],spot,1.0,tile[1]*PI/3)
				continue
			var inside=column>=-1 and column<=Run.LANES*2-1 and row>=0 and row<=Run.BOSS_LAYER*2
			var options=NEAR[run.map] if inside else FAR[run.map]
			var filler=options[dice.randi_range(0,options.size()-1)]
			drop(heap,"medieval/hex_water" if filler=="water" else "medieval/hex_grass",spot,1.0,0.0)
			if filler in ["","water"]: continue
			var turn=dice.randi_range(0,5)*PI/3
			# A home faces the road. Anything in front of a node stays low.
			if filler.contains("home"): turn=0.0
			drop(heap,filler,spot,.86 if inside else 1.0,turn)
	for p in run.nodes:
		var mark_of=LANDMARKS[run.nodes[p]]
		var offset=Vector3(-.74,0,.34) if run.nodes[p]=="camp" else Vector3(0,0,-.12)
		var building=put(land,mark_of[0],node_at(p)+offset,mark_of[1],mark_of[3])
		building.reparent(spots[p])
		buildings[p]=building
	for id in heap: pour(id,heap[id])
	pose(run)
	for p in buildings: size_building(run,p,1.0 if p.y<=seen_before(run) else GONE)
	var left=token.position if token else Vector3.ZERO
	dress(run)
	if journeying:
		token.position=left+Vector3(0,0,NEXT_MAP)
		scroll=length_to(Run.BOSS_LAYER)-NEXT_MAP
		travel_to(0.0,run,scroll)

# The light and sky of one map, or somewhere between two.
func paint(from,to,t):
	sun.light_color=SUNS[from].lerp(SUNS[to],t)
	var tones=[]
	for i in TONES.size(): tones.append(SKIES[from][i].lerp(SKIES[to][i],t))
	env.background_color=tones[1]
	env.fog_light_color=tones[1]
	for i in TONES.size(): sky.set_shader_parameter(TONES[i],tones[i])
	sky.set_shader_parameter("part",Vector2(SKY_PARTS[from],SKY_PARTS[to]))
	sky.set_shader_parameter("turn",t)

# The nodes that stand up: the party's own, and once it's free to move on, its choices.
# `going` is the one it is on its way to, which leaves the others behind.
func raised(run,going=null):
	if going!=null: return run.trail+[going]
	return run.trail+(run.ahead(run.at) if run.stage=="map" else [])

# The road tiles the party has been over, and the one on its way.
func paved(run,going=null):
	var found=[]
	var stops=run.trail+([going] if going!=null else [])
	for i in range(1,stops.size()): found.append(run.road_between(stops[i-1],stops[i]))
	return found

# The land as it is before the party's choices rise, all at once.
func pose(run):
	if settling: settling.kill()
	for p in spots: spots[p].position.y=LIFT if p in run.trail else 0.0
	var road=paved(run)
	for p in lanes: lanes[p].position.y=LIFT if p in road else 0.0

# How far the party could see before its last step. On a new map it has seen nothing.
func seen_before(run):
	return run.trail[-2].y+run.sight() if run.trail.size()>1 else -1

func size_building(run,p,size):
	buildings[p].scale=Vector3.ONE*LANDMARKS[run.nodes[p]][1]*size

# Raises and lowers everything to where it belongs, after this long. Returns whether there
# was anything to move.
func settle(run,going=null,wait=0.0):
	if settling: settling.kill()
	settling=create_tween().set_parallel()
	settling.tween_interval(.01)
	var up=raised(run,going)
	var road=paved(run,going)
	var moved=[]
	for p in spots:
		if shift(spots[p],p in up,wait): moved.append(spots[p])
	for p in lanes:
		if shift(lanes[p],p in road,wait+ROAD_WAIT): moved.append(lanes[p])
	# Buildings the party sees for the first time spring up, once nothing covers the map.
	var found=false
	for p in buildings:
		if run.stage!="map" or not run.in_sight(p) or is_equal_approx(grown(run,p),1.0): continue
		settling.tween_method(func(size): size_building(run,p,size),grown(run,p),1.0,LIFT_TIME).set_delay(wait+.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		found=true
	if found: settling.tween_callback(sounded.emit.bind("pop",1.0)).set_delay(wait+.12)
	if moved.is_empty(): return false
	settling.tween_callback(kick_dust.bind(moved)).set_delay(wait)
	settling.tween_callback(sounded.emit.bind("rumble",1.0)).set_delay(wait)
	return true

func shift(tile,up,wait):
	var goal=LIFT if up else 0.0
	if is_equal_approx(tile.position.y,goal): return false
	settling.tween_property(tile,"position:y",goal,LIFT_TIME).set_delay(wait).set_trans(Tween.TRANS_BACK if up else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return true

# Dust rises along the two sides of each tile that face the camera, as it does under the
# cliffs of a battle map.
func kick_dust(tiles):
	if not Settings.values.particles or not land: return
	var material=ShaderMaterial.new()
	material.shader=preload("res://scripts/shaders/map_rockfall.gdshader")
	material.set_shader_parameter("grain",GRAIN)
	material.set_shader_parameter("burst",DUST_FROM)
	var quad=QuadMesh.new()
	quad.material=material
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=quad
	batch.instance_count=tiles.size()*PUFFS*DUST.size()
	var bounds
	var index=0
	for tile in tiles:
		for i in PUFFS:
			# Along the edge, from the left corner round the front one to the right.
			var across=lerpf(-.92,.92,(i+randf_range(.2,.8))/PUFFS)
			var lip=Vector3(tile.position.x+across,LIFT*.94,tile.position.z+1.16-absf(across)*.577)
			var seed_value=randf()
			bounds=AABB(lip,Vector3.ZERO) if bounds==null else bounds.expand(lip)
			for j in DUST:
				batch.set_instance_transform(index,Transform3D(Basis.IDENTITY,lip))
				batch.set_instance_custom_data(index,Color(.16,lip.y,seed_value,j/32.0))
				index+=1
	var dust=MultiMeshInstance3D.new()
	dust.multimesh=batch
	dust.custom_aabb=bounds.grow(1.5)
	dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	land.add_child(dust)
	var drift=dust.create_tween()
	drift.tween_property(material,"shader_parameter/burst",DUST_TO,DUST_TO-DUST_FROM)
	drift.tween_callback(dust.queue_free)

func mark(sides,cell,side):
	if not sides.has(cell): sides[cell]=[]
	if side not in sides[cell]: sides[cell].append(side)

# The tile whose road reaches exactly these sides, and how many sixths of a turn it takes.
static func road_tile(sides):
	var wanted=sides.duplicate()
	wanted.sort()
	for id in ROADS:
		if ROADS[id].size()!=wanted.size(): continue
		for turn in 6:
			var turned=ROADS[id].map(func(side): return (side+turn)%6)
			turned.sort()
			if turned==wanted: return [id,turn]
	return null

func drop(heap,id,spot,size,turn):
	if not heap.has(id): heap[id]=[]
	heap[id].append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*size),spot))

func put(parent,id,spot,size,turn):
	var one=MeshInstance3D.new()
	one.mesh=chest_mesh() if id=="chest" else kit.geometry(id)
	one.transform=Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*size),spot)
	if id.begins_with("medieval/hex_"): one.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(one)
	return one

# Every copy of a model is drawn at once.
func pour(id,places):
	var many=MultiMesh.new()
	many.transform_format=MultiMesh.TRANSFORM_3D
	many.mesh=kit.geometry(id)
	many.instance_count=places.size()
	for i in places.size(): many.set_instance_transform(i,places[i])
	var drawn=MultiMeshInstance3D.new()
	drawn.multimesh=many
	# Flat tiles only catch shadows. Casting from their bevels would stripe the land.
	if id.begins_with("medieval/hex_"): drawn.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	land.add_child(drawn)

# The chest's lid is a mesh of its own, so the two are joined.
static var chest
func chest_mesh():
	if chest: return chest
	var scene=load(kit.path_of("chest")).instantiate()
	var tool=SurfaceTool.new()
	var look
	for part in scene.find_children("*","MeshInstance3D",true,false):
		var place=part.transform
		var parent=part.get_parent()
		while parent and parent!=scene:
			place=parent.transform*place
			parent=parent.get_parent()
		for i in part.mesh.get_surface_count():
			tool.append_from(part.mesh,i,place)
			look=part.mesh.surface_get_material(i)
	chest=tool.commit()
	chest.surface_set_material(0,look)
	scene.free()
	return chest

# Puts the party's first hero where the party stands, and the land as they see it.
func dress(run):
	var hero=run.party[0]
	if hero_look!=[hero.k,hero.e] or not token:
		hero_look=[hero.k,hero.e]
		if token: token.queue_free()
		token=Node3D.new()
		add_child(token)
		contact=MeshInstance3D.new()
		contact.mesh=PlaneMesh.new()
		contact.mesh.size=Vector2(.95,.8)
		contact.material_override=ShaderMaterial.new()
		contact.material_override.shader=preload("res://scripts/shaders/map_contact_shadow.gdshader")
		contact.position.y=.03
		contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		token.add_child(contact)
		model=Actor.new()
		token.add_child(model)
		model.setup(hero.k,false,hero.e)
		model.scale=Vector3.ONE*.5
		for part in model.find_children("*","GeometryInstance3D",true,false):
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	token.position=stand_at(run.at)+Vector3.UP*LIFT
	model.rest(0)
	if not awaiting: settle(run,null,LOOK_WAIT)
	var sees=run.at.y+run.sight()
	for p in buildings: buildings[p].visible=run.in_sight(p)
	if journeying or is_equal_approx(clear_to,sees): return
	if lifting: lifting.kill()
	lifting=create_tween()
	lifting.tween_method(set_mist,clear_to,float(sees),.9).set_trans(Tween.TRANS_SINE)

# From the beaten boss to the next map: the view leaves the hero behind and races over the
# land between, and once it's there they fly in.
func journey(run):
	blur.visible=Settings.values.motion_blur
	flight=create_tween()
	flight.tween_interval(.3)
	flight.tween_callback(sounded.emit.bind("whoosh",1.0))
	flight.tween_method(travel_to.bind(run,scroll),0.0,1.0,TRIP_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	flight.tween_callback(func():
		journeying=false
		blur.hide()
		behind.queue_free()
		behind=null
		fly_in(run,frame[0]))

# Puts the view this share of the way there, with the mist as far ahead as ever.
func travel_to(t,run,from):
	trip=t
	var last=scroll
	aim_at(lerpf(from,0.0,t),frame[0],frame[1])
	set_mist(scroll/(2*ROW)+run.sight())
	paint(run.map-1,run.map,smoothstep(.2,.8,t))
	blur.material_override.set_shader_parameter("motion",Vector3(0,0,(scroll-last)/maxf(.001,get_process_delta_time())*SHUTTER))

# Horses gallop and wings beat. Everyone else has jumped.
func airborne():
	model.face(Vector2.UP)
	if hero_look[0] in [1,2]: model.move()
	else: model.play("Jump_Idle")

# The party's first hero flies in from below the screen to where a new map begins, and
# plants a flag there. Then the first choices rise. The camera has to be in its place.
func fly_in(run,height):
	var home=stand_at(run.at)+Vector3.UP*LIFT
	var from=home
	while canvas_at(from).y<height+260 and from.z<home.z+10: from+=Vector3(0,.10,.30)
	token.position=from
	contact.hide()
	airborne()
	if flight: flight.kill()
	flight=create_tween()
	flight.tween_interval(.25)
	flight.tween_callback(sounded.emit.bind("flap" if hero_look[0]==2 else "whoosh",1.0 if hero_look[0]==2 else 1.7))
	flight.tween_method(glide.bind(from,home),0.0,1.0,FLIGHT_TIME)
	flight.tween_callback(touch_down.bind(run.at))
	flight.tween_interval(.12)
	flight.tween_callback(sounded.emit.bind("rise",1.2))
	flight.tween_property(buildings[run.at],"scale",Vector3.ONE*LANDMARKS.camp[1],.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flight.tween_callback(func():
		awaiting=false
		settle(run)
		landed.emit())

func glide(t,from,to):
	var along=1.0-(1.0-t)*(1.0-t)
	token.position=from.lerp(to,along)+Vector3.UP*1.5*sin(along*PI)

func touch_down(p):
	contact.show()
	model.rest()
	kick_dust([spots[p]])
	sounded.emit("impact",.9)

# Leaves the other choices behind and raises the road to this one.
func open_road(run,to):
	if settle(run,to): await settling.finished

# Walks the hero along the road to the next node.
func walk(run,to):
	var last=stand_at(run.at)
	striding=true
	model.move()
	for stop in [road_at(run.road_between(run.at,to)),stand_at(to)]:
		var way=stop-last
		model.face(Vector2(way.x,way.z))
		var step=create_tween()
		step.tween_property(token,"position",stop+Vector3.UP*LIFT,STEP_TIME)
		# Two footfalls or hoofbeats to each leg of the way, or one beat of the wings.
		for i in (1 if hero_look[0]==2 else 2):
			step.parallel().tween_callback(strode.emit.bind(hero_look[0])).set_delay(STEP_TIME*.5*i)
		await step.finished
		last=stop
	striding=false
	model.rest()
