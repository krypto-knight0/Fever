extends Node3D

# The 3D world shared by every minigame: the camera, sun, actors and pools of
# reusable props and shadows. What's on screen comes from the active game's
# MinigameScene. Stage coordinates use 100 pixels per world unit on the
# interaction plane.
#
# Painted ground stands upright behind the props, so nothing can cast onto it.
# From the back of the stage forward, in pixels: ground at -215, blades from
# -210 to -172, cast shadows at -165, contact pools at -160, then the props.
const Kit=preload("res://scripts/kits.gd")
const Actor=preload("res://scripts/kay_actor.gd")
const Registry=preload("res://scripts/minigames/registry.gd")
const SHADOW_Z=-1.65
const POOL_Z=-160.0
# Screen offset of a shadow per unit of caster height, and per unit of depth.
const SHADOW_FALL=.20
# The furthest a full screen shake knocks the camera, in world units, with the
# Screen shake slider at its 50% default. 100% doubles it and Off stills it.
const SHAKE_REACH=.5
const SHADOW_DEPTH=.22
# This stage's sun and painted ground need brighter blades to match the map.
const BLADE_ROOT=Color(.50,.71,.27)
const BLADE_TIP=Color(.86,1.0,.46)
const Settings=preload("res://scripts/settings.gd")
var kit=Kit.new()
var camera=Camera3D.new()
var env
var light_source
var previous
var scenes=[]
var scene
var hero
var other
var hero_meshes=[]
var white_flash=StandardMaterial3D.new()
var flashing=false
var previous_tier=-1
var trails=preload("res://scripts/flight_trails.gd").new()
var pool=[]
var cursor=0
var silhouette=ShaderMaterial.new()
var silhouettes=[]
var silhouette_cursor=0
var pool_mesh=QuadMesh.new()
var pool_mats={}
var pools=[]
var pools_used=0
# Horizontal part of a cast shadow. Each game points it away from its sun.
var shadow_lean=-.50
const Bloom=preload("res://scripts/bloom.gd")
const WARM_FRAMES=4
# The games whose effects follow the hero's element and grade, and how long each
# grade is held in a rehearsal. The rest rehearse once.
const REHEARSED=[0,1,2,7,8]
const REHEARSE_FRAMES=4
# How long each scene takes to warm up, next to one rehearsal, so the bar fills evenly.
# The first compiles what all the others share.
const WARM_WEIGHTS=[9.0,3.0]
const WARM_WEIGHT=.6
const GentleDraw=preload("res://scripts/gentle_draw.gd")
const LandScene=preload("res://scripts/minigames/land_scene.gd")
var gentle=GentleDraw.new()
# Models the games share, loaded on another thread while the loading screen moves. One
# that's missing here only loads later, the slow way.
const MODELS=LandScene.HILLS+LandScene.MOUNTAINS+LandScene.ROCKS+LandScene.MAP_TREES+["medieval/cloud_big","medieval/cloud_small","medieval/barrel","medieval/crate_A_big","flowers","mushrooms"]
# Everything the warm-up drew with. A shader is dropped with the last material that
# uses it, and would have to compile again in the middle of a round.
var kept={}

func _ready():
	white_flash.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	preload("res://scripts/bloom.gd").shine(white_flash,1.7)
	position=Vector3(100,0,0)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=14
	camera.position.z=16
	add_child(camera)
	env=kit.ambience(camera,Color("8fd9f0"))
	light_source=kit.light(self)
	# The map's sun settings, for scenes that have real 3D ground.
	light_source.directional_shadow_max_distance=44
	light_source.shadow_opacity=.76
	light_source.shadow_bias=.035
	light_source.shadow_normal_bias=.50
	light_source.shadow_blur=1.7
	add_child(trails)
	silhouette.shader=preload("res://scripts/shaders/stage_shadow.gdshader")
	pool_mesh.size=Vector2.ONE
	for game_script in Registry.GAMES:
		var game_scene=game_script.SCENE.new()
		game_scene.stage=self
		add_child(game_scene)
		game_scene.build()
		game_scene.hide()
		scenes.append(game_scene)
	hide()

# Plants every game's land and draws each scene once, then rehearses rounds, so
# the shaders are compiled before the first round instead of stalling it. `view` is
# the SubViewport the stage renders in. The loading screen covers all of it.
func warm_up(view,arcade,progress):
	var rehearsals=[]
	for k in scenes.size():
		for element in (3 if k in REHEARSED else 1): rehearsals.append([k,element])
	var weight=func(i): return WARM_WEIGHTS[i] if i<WARM_WEIGHTS.size() else WARM_WEIGHT
	var steps=float(rehearsals.size())
	for i in scenes.size(): steps+=weight.call(i)
	var done=0.0
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	show()
	light_source.shadow_enabled=Settings.values.shadows
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.fov=80
	camera.near=.05
	camera.far=2400
	camera.transform=Transform3D(Basis.IDENTITY,Vector3(0,3,6))
	camera.make_current()
	await load_models()
	for each in scenes:
		each.warm()
		for other_scene in scenes: other_scene.visible=other_scene==each
		# A few frames, so particles have spawned and every effect has drawn.
		for i in WARM_FRAMES:
			# With bloom one way, and then the other.
			Bloom.turn(i<WARM_FRAMES/2)
			# Nearly all the work is in the first frame each way.
			var half=0.0 if i<WARM_FRAMES/2 else .5
			var part=weight.call(scenes.find(each))
			var from=done
			await gentle.draw(self,func(share): if progress.is_valid(): progress.call((from+part*(half+share*.5))/steps))
		each.cool()
		done+=weight.call(scenes.find(each))
		if progress.is_valid(): progress.call(done/steps)
	for each in rehearsals:
		await rehearse(arcade,each[0],each[1])
		done+=1
		if progress.is_valid(): progress.call(done/steps)
	Bloom.turn(false)
	arcade.end_rehearsal()
	leave()
	for each in scenes: each.hide()
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED

# Plays a moment of a real round out of sight, with its own camera, light, actors
# and effects, up through the grades. A shader compiles again for each mix of
# lights on it, so an effect drawn by itself isn't enough: the first glow near the
# hero would still stall everything it lights.
func rehearse(arcade,k,element):
	arcade.set_rehearsal(k,element)
	enter(arcade)
	if scene.has_partner: other.show()
	for tier in [0,1,3]:
		arcade.active.rehearse(tier)
		for i in REHEARSE_FRAMES:
			arcade.t+=1.0/60
			arcade.fx.tick(1.0/60)
			# Being hit turns the hero white for a moment.
			arcade.fx.hit_flash=.1 if i in [REHEARSE_FRAMES/2-1,REHEARSE_FRAMES/2] else 0.0
			Bloom.turn(i<REHEARSE_FRAMES/2)
			render_game(arcade)
			if tier==3 and i%(REHEARSE_FRAMES/2)==0: scene.show_off()
			await gentle.draw(self)
	# And the end of the round.
	arcade.result=3
	arcade.active.on_stop()
	scene.conclude()
	for i in 4:
		Bloom.turn(i<2)
		arcade.finish_time=arcade.active.FINISH_LENGTH*(.3+.4*(i%2))
		render_game(arcade)
		await gentle.draw(self)
	for node in [scene,hero,other,trails]:
		if is_instance_valid(node): keep_looks(node)

func keep_looks(node):
	for each in [node]+node.find_children("*","GeometryInstance3D",true,false):
		if not each is GeometryInstance3D: continue
		for look in GentleDraw.looks_of(each): kept[look]=true

# Waits for the shared models to load in the background, then readies their meshes one
# a frame.
func load_models():
	var paths=MODELS.map(func(id): return Kit.path_of(id))
	for path in paths: ResourceLoader.load_threaded_request(path)
	while paths.any(func(path): return ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS): await get_tree().process_frame
	# Held until each mesh has been taken from its scene.
	var loaded=paths.map(func(path): return ResourceLoader.load_threaded_get(path))
	for i in MODELS.size():
		if loaded[i]: kit.geometry(MODELS[i])
		await get_tree().process_frame

func enter(arcade):
	if not visible:
		previous=arcade.get_viewport().get_camera_3d()
		if not arcade.entering: suspend_world()
	clear_cast()
	scene=scenes[arcade.k]
	for each in scenes:
		each.visible=each==scene
	scene.arcade=arcade
	scene.game=arcade.active
	camera.size=14
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation=Vector3.ZERO
	camera.position=camera.basis.z*16
	camera.h_offset=0
	camera.v_offset=0
	trails.basis=Basis.IDENTITY
	trails.visible=false
	shadow_lean=-.50
	light_source.shadow_enabled=false
	light_source.light_energy=.7
	light_source.rotation_degrees=Vector3(-54,-32,0)
	scene.enter()
	hero=cast(arcade.player)
	if scene.has_partner: other=cast(arcade.victim)
	flashing=false
	previous_tier=-1
	# Every game's hero flashes white when hit (see update_grade_effects); a scene may
	# swap in its own list of meshes.
	hero_meshes=hero.find_children("*","MeshInstance3D",true,false)
	scene.actors_ready()
	camera.make_current()
	show()
	render_game(arcade)

func leave():
	hide()
	clear_cast()
	restore_world()

func suspend_world():
	if is_instance_valid(previous) and previous!=camera:
		previous.get_parent().hide()
		previous.get_parent().process_mode=Node.PROCESS_MODE_DISABLED

func restore_world():
	if is_instance_valid(previous) and previous!=camera:
		previous.get_parent().process_mode=Node.PROCESS_MODE_INHERIT
		previous.get_parent().show()
	previous=null

func cast(unit):
	var body=Actor.new()
	add_child(body)
	body.setup(unit.k,unit.foe,unit.e)
	return body

func clear_cast():
	hero_meshes.clear()
	if scene: scene.leave()
	trails.reset_hooves()
	for body in [hero,other]:
		if is_instance_valid(body): body.free()
	hero=null
	other=null

# Leans back around the chest, so that a bow held out in front lifts toward the
# top of the screen. The camera looks along -z, so this turns about its x axis.
func pose_aiming(body,x,y,z,scale_factor,yaw,lift):
	pose_at(body,x,y,z,scale_factor,yaw)
	var lean=Basis(Vector3.RIGHT,lift)
	body.basis=lean*Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_factor)
	var chest=Vector3.UP*1.1*scale_factor
	body.position+=chest-lean*chest

func pose_at(body,x,y,z,scale_factor,yaw,tilt=0.0):
	body.position=camera.basis*Vector3(x-360,700-y,z)*.01
	body.rotation=Vector3(0,yaw,tilt)
	body.scale=Vector3.ONE*scale_factor

# Reuse instances across frames. A mesh is only requested when a slot changes.
func pool_slot(id):
	if cursor==pool.size():
		var node=MeshInstance3D.new()
		add_child(node)
		pool.append([node,"",Vector3.ZERO,Vector3.ONE])
	var entry=pool[cursor]
	cursor+=1
	var obj=entry[0]
	if entry[1]!=id:
		obj.mesh=kit.geometry(id)
		var bounds=obj.mesh.get_aabb()
		entry[1]=id
		entry[2]=bounds.get_center()
		entry[3]=bounds.size
	obj.visible=true
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	obj.material_overlay=null
	return entry

# A prop at a real position in the stage's world, sized in world units.
func place(id,at,basis,size,color=null,road_materials=null):
	var entry=pool_slot(id)
	var obj=entry[0]
	var material=kit.finish(color) if color!=null else null
	if road_materials!=null:
		material=road_materials[material if material else obj.mesh.surface_get_material(0)]
	obj.material_override=material
	var fitted=basis.scaled_local(size/entry[3])
	obj.transform=Transform3D(fitted,at-fitted*entry[2])
	return obj

# A prop placed as the camera sees it, in the Arcade canvas's pixels.
func prop(id,x,y,z,w,h,d,rot=Vector3.ZERO,color=null,road_materials=null):
	var entry=pool_slot(id)
	var obj=entry[0]
	var material=kit.finish(color) if color!=null else null
	if road_materials!=null:
		material=road_materials[material if material else obj.mesh.surface_get_material(0)]
	obj.material_override=material
	var basis=Basis.from_euler(rot).scaled_local(Vector3(w,h,d)*.01/entry[3])
	if id.begins_with("block-") or id.begins_with("cloud"):
		basis=camera.basis*basis
	obj.transform=Transform3D(basis,camera.basis*Vector3(x-360,700-y,z)*.01-basis*entry[2])
	return obj

# A sun shadow on painted ground is the caster flattened onto the ground plane
# and sheared along the light. x and y locate its foot in stage pixels.
func cast_shadow_of(model,x,y):
	if not Settings.values.shadows: return
	if silhouette_cursor==silhouettes.size():
		var node=MeshInstance3D.new()
		node.material_override=silhouette
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		silhouettes.append(node)
	var flat=silhouettes[silhouette_cursor]
	silhouette_cursor+=1
	if flat.mesh!=model.mesh: flat.mesh=model.mesh
	flat.visible=true
	# Measure depth from the caster's middle, as some kit meshes sit off their origin.
	var middle=model.transform*model.mesh.get_aabb().get_center()
	var foot=Vector3((x-360)*.01,(700-y)*.01,middle.z)
	var squash=Basis(Vector3.RIGHT,Vector3(shadow_lean,-SHADOW_FALL,0),Vector3(0,-SHADOW_DEPTH,.001))
	var from_foot=squash*(model.position-foot)
	flat.transform=Transform3D(squash*model.basis,Vector3(foot.x+from_foot.x,foot.y+from_foot.y,SHADOW_Z))

# A soft pool of shade, from the same shader as the units' on the battle map.
func shade_pool(x,y,z,w,h,opacity=.78,roundness=2.0,angle=0.0):
	if pools_used==pools.size():
		var node=MeshInstance3D.new()
		node.mesh=pool_mesh
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		pools.append(node)
	var key=Vector2(snappedf(opacity,.01),roundness)
	if not pool_mats.has(key):
		var material=ShaderMaterial.new()
		material.shader=preload("res://scripts/shaders/map_contact_shadow.gdshader")
		material.set_shader_parameter("opacity",key.x)
		material.set_shader_parameter("roundness",roundness)
		material.render_priority=1
		pool_mats[key]=material
	var shade=pools[pools_used]
	pools_used+=1
	shade.material_override=pool_mats[key]
	shade.visible=true
	var corner=Basis(Vector3.BACK,angle).scaled_local(Vector3(w,h,1)*.01)
	shade.transform=Transform3D(camera.basis*corner,camera.basis*Vector3(x-360,700-y,z)*.01)

# A standing figure gets the map's contact pool, with a thin wash along the light.
func shade_figure(x,y,z,w,height=1.0):
	var size=clampf(height,.25,1.0)
	var along=Vector2(shadow_lean,SHADOW_FALL).normalized()
	var reach=w*.55*height
	shade_pool(x+along.x*reach,y+along.y*reach,z-1,w*1.75*size,w*.46*size,.42*size,2.0,atan2(-along.y,along.x))
	shade_pool(x,y,z,w*size,w*.34*size,.78*size)

func update_grade_effects(arcade):
	var tier=arcade.current_grade()
	if previous_tier!=tier:
		scene.grade_changed(tier,arcade.RESULT_COLORS[tier])
		previous_tier=tier
	var hit=arcade.fx.hit_flash>0
	if flashing!=hit:
		flashing=hit
		for part in hero_meshes:
			part.material_overlay=white_flash if hit else null

func render_game(arcade):
	update_grade_effects(arcade)
	cursor=0
	silhouette_cursor=0
	pools_used=0
	scene.render()
	# Shaking moves the picture, never the rules' marks drawn over it.
	var jolt=arcade.fx.shake_offset()*SHAKE_REACH*Settings.shake_gain()
	camera.h_offset=jolt.x
	camera.v_offset=jolt.y
	for i in range(cursor,pool.size()):
		pool[i][0].visible=false
	for i in range(silhouette_cursor,silhouettes.size()):
		silhouettes[i].visible=false
	for i in range(pools_used,pools.size()):
		pools[i].visible=false
