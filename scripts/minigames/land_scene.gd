extends "res://scripts/minigames/outdoor_scene.gd"

# A real 3D landscape seen through a game's lens: the shared parts of the archery
# range, the cavalry road and the infantry meadow. The game keeps a View that maps
# its canvas pixels to the world, plus follow_zoom and follow_center, so the
# picture always sits under the rules' marks.
#
# Subclasses plant their land once, the first time it is shown, by adding scenery
# that is batched per mesh, then place their actors each frame in place_scene().
const StageGrass=preload("res://scripts/stage_grass.gd")
const Settings=preload("res://scripts/settings.gd")
const HILLS=["medieval/hills_A_trees","medieval/hills_B_trees","medieval/hills_C_trees","medieval/hills_A","medieval/hills_B"]
const MOUNTAINS=["medieval/mountain_A_grass","medieval/mountain_B_grass","medieval/mountain_C_grass","medieval/mountain_A_grass_trees"]
const ROCKS=["nature/Rock_1_J_Color1","nature/Rock_1_L_Color1","nature/Rock_1_M_Color1"]
# The battle map's own trees, so every outdoor game's land matches the board.
const MAP_TREES=["medieval/tree_single_A","medieval/tree_single_B"]
var scenery_material=ShaderMaterial.new()
var shapes_material=ShaderMaterial.new()
var cloud_material=ShaderMaterial.new()
var blade=ShaderMaterial.new()
var haze=MeshInstance3D.new()
var blur=ShaderMaterial.new()
var batches={}
var cloud_nodes=[]
var planted=false
var shadows=[]
var shadow_mesh=PlaneMesh.new()
var shadow_used=0
var previous_near=.05
var previous_far=4000.0
# The sun painted in the sky. The light travels away from it (shine_from).
var sun_direction=Vector3(-.42,.2,-.88)
# Where distance starts and finishes fading scenery into the sky, in world units.
var haze_near=40.0
var haze_far=330.0
# Where the screen blur starts and is full.
var blur_near=40.0
var blur_far=110.0

func build():
	super()
	for material in [scenery_material,shapes_material]:
		material.shader=preload("res://scripts/shaders/range_scenery.gdshader")
	scenery_material.set_shader_parameter("palette",preload("res://art/medieval/hexagons_medieval.png"))
	shapes_material.set_shader_parameter("painted",false)
	cloud_material.shader=preload("res://scripts/shaders/range_cloud.gdshader")
	cloud_material.set_shader_parameter("shadow",cloud_shadow)
	cloud_material.set_shader_parameter("light",cloud_light)
	blade.shader=preload("res://scripts/shaders/map_grass_blade.gdshader")
	blade.set_shader_parameter("haze",0.0)
	# Softens whatever lies far off, over the whole screen.
	haze.mesh=QuadMesh.new()
	haze.mesh.size=Vector2(2,2)
	blur.shader=preload("res://scripts/shaders/distance_blur.gdshader")
	blur.render_priority=-1
	haze.material_override=blur
	haze.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.custom_aabb=AABB(Vector3.ONE*-9000,Vector3.ONE*18000)
	add_child(haze)
	shadow_mesh.size=Vector2.ONE
	var shade=ShaderMaterial.new()
	shade.shader=preload("res://scripts/shaders/map_contact_shadow.gdshader")
	shade.set_shader_parameter("opacity",.5)
	shade.render_priority=1
	shadow_mesh.material=shade

# --- The landscape, planted once, the same every time ------------------------

func add_scenery(id,mesh,material,casts,at,size,yaw=0.0):
	if not batches.has(id): batches[id]=[mesh,material,casts,[]]
	batches[id][3].append(Transform3D(Basis(Vector3.UP,yaw).scaled(size),at))

func kit_scenery(id,casts,at,size,yaw=0.0):
	add_scenery(id,stage.kit.geometry(id),scenery_material,casts,at,size,yaw)

# Batches everything added so far under `parent`, one MultiMesh per mesh.
func finish_scenery(parent=self):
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
		node.custom_aabb=bounds.grow(120)
		parent.add_child(node)
		if entry[1]==cloud_material: cloud_nodes.append(node)
	batches.clear()

# Subclasses add their scenery here, then call finish_scenery().
func plant_land():
	pass

# A far patch of forest: a few plain cones, each a handful of triangles.
static func forest_shape():
	const SIDES=6
	var rng=RandomNumberGenerator.new()
	rng.seed=13
	var points=PackedVector3Array()
	var normals=PackedVector3Array()
	var colors=PackedColorArray()
	for tree in 5:
		var foot=Vector3(rng.randf_range(-.7,.7),0,rng.randf_range(-.7,.7))
		var radius=rng.randf_range(.3,.46)
		var tip=foot+Vector3.UP*rng.randf_range(1.0,1.5)
		for side in SIDES:
			var a=side*TAU/SIDES
			var b=(side+1)*TAU/SIDES
			var ring_a=Vector3(cos(a),0,sin(a))
			var ring_b=Vector3(cos(b),0,sin(b))
			var normal=((ring_a+ring_b).normalized()+Vector3.UP*.5).normalized()
			for corner in [foot+ring_b*radius,foot+ring_a*radius,tip]:
				points.append(corner)
				normals.append(normal)
				colors.append(Color("3a9a66") if corner==tip else Color("1d5f44"))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# A grass patch node, the map's blades, for subclasses to place.
func grass_node(blades,at,size,yaw):
	var node=MultiMeshInstance3D.new()
	node.multimesh=blades
	node.material_override=blade
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin=1.0
	node.position=at
	node.rotation.y=yaw
	node.scale=Vector3.ONE*size
	add_child(node)
	return node

func warm():
	if planted: return
	planted=true
	plant_land()

# --- Each round -----------------------------------------------------------------

func enter():
	super()
	if not planted:
		planted=true
		plant_land()
	sky_material.set_shader_parameter("dome",true)
	sky_material.set_shader_parameter("sun_direction",sun_direction)
	cloud_material.set_shader_parameter("sun_direction",sun_direction)
	for material in [scenery_material,shapes_material]:
		material.set_shader_parameter("haze_near",haze_near)
		material.set_shader_parameter("haze_far",haze_far)
	for material in [scenery_material,shapes_material,cloud_material]:
		material.set_shader_parameter("mist",mist_color)
	blade.set_shader_parameter("cloud_shade",Settings.values.clouds)
	blur.set_shader_parameter("near_distance",blur_near)
	blur.set_shader_parameter("far_distance",blur_far)
	haze.visible=Settings.values.blur
	var camera=stage.camera
	previous_near=camera.near
	previous_far=camera.far
	var light=stage.light_source
	shine_from(sun_direction)
	light.shadow_enabled=Settings.values.shadows
	light.light_energy=Settings.sun_energy(.74)
	light.directional_shadow_max_distance=70

func leave():
	if not stage: return
	stage.camera.near=previous_near
	stage.camera.far=previous_far
	stage.camera.frustum_offset=Vector2.ZERO

# The whole picture through the game's lens, zoomed like Arcade's canvas. A game
# with a chase camera keeps a separate lens that can leave the rules' view.
func frame_camera():
	var lens=game.get("lens")
	(lens if lens else game.view).frame(stage.camera,game.follow_zoom,game.follow_center)

func render():
	frame_camera()
	shadow_used=0
	sky_material.set_shader_parameter("drift",breeze())
	cloud_material.set_shader_parameter("drift",arcade.t*.6)
	place_scene()
	for i in range(shadow_used,shadows.size()): shadows[i].visible=false

# Subclasses place their actors here.
func place_scene():
	pass

# --- Helpers ----------------------------------------------------------------------

func pose_figure(body,at,yaw,size=1.0):
	body.position=at
	body.rotation=Vector3(0,yaw,0)
	body.scale=Vector3.ONE*size

# A soft pool of shade flat on the ground, under whatever stands there.
func contact_shadow(at,width,depth):
	if shadow_used==shadows.size():
		var node=MeshInstance3D.new()
		node.mesh=shadow_mesh
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		shadows.append(node)
	var node=shadows[shadow_used]
	shadow_used+=1
	node.visible=true
	node.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(width,1,depth)),Vector3(at.x,at.y+.015,at.z))
