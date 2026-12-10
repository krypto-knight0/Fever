extends RefCounted

const FOLIAGE=preload("res://scripts/shaders/map_foliage.gdshader")
const RIVER=preload("res://scripts/shaders/map_river.gdshader")
const ROCKFALL=preload("res://scripts/shaders/map_rockfall.gdshader")
const GROUND=preload("res://scripts/shaders/map_surface.gdshader")
const TURF=preload("res://scripts/shaders/map_grass.gdshader")
const FORTRESS=preload("res://scripts/shaders/map_fortress.gdshader")
const PIECES=6
const LEDGES=3
const BARE_TURF=Vector3(.68,.79,.70)
const Settings=preload("res://scripts/settings.gd")
var materials={}
var falls=[]

func surface(obj: MeshInstance3D, shader: Shader, on_field: bool, plant: int=0):
	var palette=obj.mesh.surface_get_material(0).albedo_texture
	obj.material_override=field_material(shader,on_field,palette,plant)
	obj.extra_cull_margin=.13

func field_material(shader: Shader, on_field: bool, palette: Texture2D=null, plant: int=0) -> ShaderMaterial:
	var key=[shader,palette,plant,on_field]
	if not materials.has(key):
		var material=ShaderMaterial.new()
		material.shader=shader
		if palette: material.set_shader_parameter("palette",palette)
		material.set_shader_parameter("field_lighting",on_field)
		material.set_shader_parameter("cloud_shade",Settings.values.clouds)
		material.set_shader_parameter("animated",Settings.values.map_fx)
		if shader==FOLIAGE: material.set_shader_parameter("plant",plant)
		materials[key]=material
	return materials[key]

static func cloud_path(time: float, center_z: float) -> Vector2:
	var pass_time=time/22.0
	var pass_id=floorf(pass_time)
	var x=lerpf(-9,15,fposmod(pass_time,1.0))
	return Vector2(x,center_z+sin(pass_id*2.4+.6)*center_z*.69+(x-3)*.27)

func apply_settings():
	for key in materials:
		materials[key].set_shader_parameter("cloud_shade",Settings.values.clouds)
		materials[key].set_shader_parameter("animated",Settings.values.map_fx)
		if key[0]==TURF:
			materials[key].shader=TURF if Settings.values.grass>0 else GROUND
			materials[key].set_shader_parameter("tint",BARE_TURF)

func daylight(time: float, center_z: float, sun: DirectionalLight3D):
	if not Settings.values.clouds:
		sun.light_energy=Settings.sun_energy(.62)
		return
	var cloud=cloud_path(time,center_z)
	for material in materials.values():
		material.set_shader_parameter("cloud_center",cloud)
	var distance_to_sun=((cloud-Vector2(3,center_z))/Vector2(5.5,5.0)).length()
	sun.light_energy=Settings.sun_energy(lerpf(.47,.62,smoothstep(.15,1.4,distance_to_sun)))

# Locate the visible cliff face at both heights so each fall fits its rotated peak.
func cliff_face(faces: PackedVector3Array, transform: Transform3D, x: float, y: float):
	var inverse=transform.affine_inverse()
	var front=inverse*Vector3(x,y,transform.origin.z+1.0)
	var back=inverse*Vector3(x,y,transform.origin.z-1.0)
	var nearest=null
	for i in range(0,faces.size(),3):
		var hit=Geometry3D.segment_intersects_triangle(front,back,faces[i],faces[i+1],faces[i+2])
		if hit!=null:
			var p=transform*hit
			if nearest==null or p.z>nearest.z: nearest=p
	return nearest

func add_cliff(peak: MeshInstance3D, p: Vector2i):
	var seed_value=fposmod(sin(p.x*24.19+p.y*7.31+1.7)*4375.31,1.0)
	var faces=peak.mesh.get_faces()
	for site in LEDGES:
		var variation=fposmod(seed_value*8.27+site*.618,1.0)
		var offset=(site-1)*.24+(variation-.5)*.085
		var height=.25+.17*fposmod(variation*3.73,1.0)
		# Seek a lower, slightly more central ledge if a narrow shoulder
		# doesn't reach the sampled height.
		for attempt in 6:
			var x=p.x+offset*(1.0-.19*attempt)
			var lip=cliff_face(faces,peak.transform,x,maxf(.13,height-.05*attempt))
			if lip==null: continue
			var foot=cliff_face(faces,peak.transform,x,.035)
			if foot==null: continue
			lip.z+=.035
			foot.z=maxf(foot.z+.05,lip.z+.045)
			falls.append([lip,foot-lip,seed_value,site])
			break

func build_rockfalls(parent: Node3D):
	if falls.is_empty(): return null
	var material=ShaderMaterial.new()
	material.shader=ROCKFALL
	material.render_priority=-2
	var quad=QuadMesh.new()
	quad.material=material
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=quad
	batch.instance_count=falls.size()*PIECES
	var bounds=AABB(falls[0][0],Vector3.ZERO)
	for i in falls.size():
		var fall=falls[i]
		bounds=bounds.expand(fall[0]).expand(fall[0]+fall[1])
		for j in PIECES:
			var index=i*PIECES+j
			batch.set_instance_transform(index,Transform3D(Basis.IDENTITY,fall[0]))
			# Five bits identify the ledge and its six particles in the shader.
			batch.set_instance_custom_data(index,Color(fall[1].z,-fall[1].y,fall[2],(fall[3]*PIECES+j)/32.0))
	var node=MultiMeshInstance3D.new()
	node.multimesh=batch
	node.custom_aabb=bounds.grow(.25)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	falls.clear()
	return node
