extends RefCounted

# All staged GLBs have a single mesh. Share the geometry and palette materials.
var meshes={}
var finishes={}

func geometry(id):
	if meshes.has(id):
		return meshes[id]
	if id.begins_with("cloud"):
		meshes[id]=cloud_mesh(id=="cloud-wide")
		return meshes[id]
	var source="tower-defense"
	if id in ["tree","tree-pine","flowers","grass","mushrooms","stones","crate-strong","block-grass","block-grass-large-tall","block-grass-overhang-large-tall","jewel","heart","star","saw","fence-straight","rocks"]:
		source="platformer"
	elif id.begins_with("shape-") or id=="column-rounded":
		source="prototype"
	var path="res://art/%s/%s.glb"%[source,id]
	if id.begins_with("medieval/") or id.begins_with("nature/"):
		path="res://art/%s.gltf"%id
	if id in ["arrow_bow","spellbook_open","shield_badge","Skeleton_Shield_Small_A"]:
		path="res://art/kay/"+id+".gltf"
	var scene=load(path).instantiate()
	var part=scene if scene is MeshInstance3D else scene.find_children("*","MeshInstance3D",true,false)[0]
	var mesh=part.mesh
	for i in mesh.get_surface_count():
		var m=mesh.surface_get_material(i)
		if m is StandardMaterial3D:
			m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
			m.roughness=0.95
			m.metallic=0.0
	meshes[id]=mesh
	scene.free()
	return mesh

# Merge the lobes into one reusable mesh per cloud silhouette.
func cloud_mesh(wide):
	var tool=SurfaceTool.new()
	var puff=SphereMesh.new()
	puff.radial_segments=12
	puff.rings=6
	var lobes=[[-.50,.02,.35,.23],[-.20,.12,.39,.36],[.12,.18,.42,.45],[.53,.01,.32,.23],[.37,.065,.31,.26],[0,-.06,.73,.18]]
	if wide:
		lobes=[[-.66,.01,.31,.18],[-.36,.10,.36,.28],[-.11,.19,.37,.38],[.24,.06,.41,.25],[.66,.0,.33,.16],[.04,-.07,.83,.14]]
	for l in lobes:
		var basis=Basis.IDENTITY.scaled(Vector3(l[2]*2,l[3],l[2]*1.27))
		tool.append_from(puff,0,Transform3D(basis,Vector3(l[0],l[1],0)))
	return tool.commit()

func finish(color):
	if not finishes.has(color):
		var m=StandardMaterial3D.new()
		m.albedo_color=color
		m.roughness=.64
		m.metallic=.04
		finishes[color]=m
	return finishes[color]

func light(root,shadows=false):
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-54,-32,0)
	sun.light_energy=.70
	sun.light_color=Color("fff2dd")
	sun.shadow_enabled=shadows
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=36
	sun.shadow_opacity=.43
	sun.shadow_bias=.045
	sun.shadow_normal_bias=.85
	root.add_child(sun)
	return sun

func ambience(cam,sky):
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("e0eeff")
	env.ambient_light_energy=.40
	cam.environment=env
	return env
