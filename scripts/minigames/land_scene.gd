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
# The grass's level of detail. Every patch draws the same tuft of blades: up close
# all of them, and far off only the first third, which is all the shader leaves
# standing out there anyway. Shares of the way from the eye to where the grass ends.
const GRASS_THIN_FROM=.3
const GRASS_THIN_TO=.7
const GRASS_FADE_FROM=.78
var grass_dense
var grass_sparse
var grass_nodes=[]
var grass_reach_seen=-1.0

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

# Subclasses hand over their tuft and the patch nodes that draw it.
func level_grass_with(dense,nodes):
	grass_dense=dense
	grass_sparse=StageGrass.patch(StageGrass.SPARSE_BLADES)
	grass_nodes=nodes

# --- A whole meadow of grass, in chunks ---------------------------------------------
# Patches laid out on a grid, gathered CHUNK by CHUNK into one batch each, so a field
# of hundreds of patches is a few dozen draws. Each chunk has a sparse batch, of every
# patch's first blades, and, where the eye comes near enough to need it, a dense one.
const CHUNK=4
const CHUNK_DATA=16
var grass_chunks=[]

# `spots` holds each patch as [place on the ground, turn]. `dense_near` says, for a
# chunk's middle, whether to make its dense batch now rather than when it's first seen.
func plant_grass_chunks(spots,step,dense_near):
	var layout=StageGrass.patch_layout()
	var span=step*CHUNK
	var groups={}
	for spot in spots:
		var key=Vector2i(floori(spot[0].x/span),floori(spot[0].z/span))
		if not groups.has(key): groups[key]=[]
		groups[key].append(spot)
	var size=Vector3.ONE*step/2.5
	for key in groups:
		var places=[]
		var middle=Vector3.ZERO
		for spot in groups[key]:
			places.append(Transform3D(Basis(Vector3.UP,spot[1]).scaled(size),spot[0]))
			middle+=spot[0]/groups[key].size()
		var radius=0.0
		for place in places: radius=maxf(radius,place.origin.distance_to(middle))
		radius+=StageGrass.PATCH_REACH*size.x
		var node=MultiMeshInstance3D.new()
		node.material_override=blade
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=1.0
		var chunk={"node":node,"places":places,"layout":layout,"middle":middle,"radius":radius,"dense":null,
			"sparse":chunk_batch(places,layout,StageGrass.SPARSE_BLADES)}
		if dense_near.call(middle): chunk.dense=chunk_batch(places,layout,StageGrass.PATCH_BLADES)
		node.multimesh=chunk.sparse
		add_child(node)
		grass_chunks.append(chunk)

# Every patch's first `count` blades, rank by rank, so the grass slider can thin a
# chunk evenly by drawing only its first instances. Written straight into the batch's
# buffer: twelve numbers of transform, then four of custom data, for each blade.
static func chunk_batch(places,layout,count):
	var batch=StageGrass.batch(places.size()*count)
	var data=PackedFloat32Array()
	data.resize(batch.instance_count*CHUNK_DATA)
	var k=0
	for i in count:
		var shape=layout[0][i]
		var tint=layout[1][i]
		for place in places:
			var t=place*shape
			var b=t.basis
			data[k]=b.x.x; data[k+1]=b.y.x; data[k+2]=b.z.x; data[k+3]=t.origin.x
			data[k+4]=b.x.y; data[k+5]=b.y.y; data[k+6]=b.z.y; data[k+7]=t.origin.y
			data[k+8]=b.x.z; data[k+9]=b.y.z; data[k+10]=b.z.z; data[k+11]=t.origin.z
			data[k+12]=tint.r; data[k+13]=tint.g; data[k+14]=tint.b; data[k+15]=tint.a
			k+=CHUNK_DATA
	batch.buffer=data
	return batch

# The grass slider, on both kinds of patch and every chunk.
func thin_patches():
	if grass_dense: StageGrass.thin(grass_dense,grass_sparse)
	var keep=Settings.blades(StageGrass.PATCH_BLADES)
	for chunk in grass_chunks:
		var patches=chunk.places.size()
		chunk.sparse.visible_instance_count=patches*mini(keep,StageGrass.SPARSE_BLADES)
		if chunk.dense: chunk.dense.visible_instance_count=patches*keep
		chunk.node.visible=keep>0

# Where the grass ends, straight ahead, in the stage's space. Patches appear and
# vanish past this, so the blades have sunk away before it.
func grass_end():
	return null

# Where the field has thinned out to its far share, if not partway to its end.
func grass_thin_end():
	return null

# Sets the shader's distances from the eye to the grass's end, and gives every patch
# and chunk that the field has already thinned out its sparse batch.
func level_grass():
	if grass_nodes.is_empty() and grass_chunks.is_empty(): return
	var end=grass_end()
	if end==null: return
	var eye=stage.camera.global_position
	var margin=StageGrass.PATCH_REACH*.96
	var reach=maxf(4.0,eye.distance_to(to_global(end))-margin)
	var thin_end=grass_thin_end()
	var thin_far=reach*GRASS_THIN_TO if thin_end==null else minf(eye.distance_to(to_global(thin_end)),reach*GRASS_FADE_FROM)
	if absf(reach-grass_reach_seen)>.05:
		grass_reach_seen=reach
		var thin_near=thin_far*GRASS_THIN_FROM/GRASS_THIN_TO
		blade.set_shader_parameter("thin_near",thin_near)
		blade.set_shader_parameter("thin_far",thin_far)
		blade.set_shader_parameter("keep_far",StageGrass.KEEP_FAR)
		blade.set_shader_parameter("fade_near",reach*GRASS_FADE_FROM)
		blade.set_shader_parameter("fade_far",reach)
		# The ground's painted turf matches the blades as they thin.
		var ground_look=get("ground_material")
		if ground_look:
			ground_look.set_shader_parameter("turf_near",thin_near)
			ground_look.set_shader_parameter("turf_far",thin_far)
	for node in grass_nodes:
		if not node.visible: continue
		var near=eye.distance_to(node.global_position)-StageGrass.PATCH_REACH*node.scale.x
		var want=grass_sparse if near>=thin_far else grass_dense
		if node.multimesh!=want: node.multimesh=want
	# A chunk out of sight keeps its sparse batch: it isn't drawn, so that's free, and
	# it saves making a dense one for a chunk beside the eye that's never seen close.
	var frustum=stage.camera.get_frustum()
	for chunk in grass_chunks:
		if not chunk.node.visible: continue
		var middle=to_global(chunk.middle)
		var close=eye.distance_to(middle)-chunk.radius<thin_far
		if close:
			for plane in frustum:
				if plane.distance_to(middle)>chunk.radius:
					close=false
					break
		if close and not chunk.dense:
			chunk.dense=chunk_batch(chunk.places,chunk.layout,StageGrass.PATCH_BLADES)
			chunk.dense.visible_instance_count=chunk.places.size()*Settings.blades(StageGrass.PATCH_BLADES)
		var want=chunk.dense if close else chunk.sparse
		if chunk.node.multimesh!=want: chunk.node.multimesh=want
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
	grass_reach_seen=-1.0
	thin_patches()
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
	level_grass()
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
