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
	if id=="stakes":
		meshes[id]=stakes_mesh()
		return meshes[id]
	if id=="mound":
		meshes[id]=mound_mesh()
		return meshes[id]
	if id=="glow":
		meshes[id]=glow_mesh()
		return meshes[id]
	if id=="log":
		meshes[id]=log_mesh()
		return meshes[id]
	if id=="raft":
		meshes[id]=raft_mesh()
		return meshes[id]
	if id=="stone":
		# A low, faceted grey stone, half sunk in the ground.
		var lump=SphereMesh.new()
		lump.radial_segments=7
		lump.rings=3
		lump.radius=.5
		lump.height=1.0
		var grey=StandardMaterial3D.new()
		grey.albedo_color=Color("a39d92")
		grey.roughness=.92
		lump.material=grey
		meshes[id]=lump
		return meshes[id]
	if id=="orb":
		var ball=SphereMesh.new()
		ball.radial_segments=20
		ball.rings=10
		meshes[id]=ball
		return meshes[id]
	var scene=load(path_of(id)).instantiate()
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

# The file a model comes from.
static func path_of(id):
	var source="tower-defense"
	if id in ["tree","tree-pine","flowers","grass","mushrooms","stones","crate-strong","block-grass","block-grass-large-tall","block-grass-overhang-large-tall","jewel","heart","star","saw","fence-straight","rocks","trap-spikes","trap-spikes-large","spike-block-wide","chest"]:
		source="platformer"
	elif id.begins_with("shape-") or id=="column-rounded":
		source="prototype"
	var path="res://art/%s/%s.glb"%[source,id]
	if id.begins_with("medieval/") or id.begins_with("nature/"):
		path="res://art/%s.gltf"%id
	if id in ["arrow_bow","bow_withString","spellbook_open","shield_badge","Skeleton_Shield_Small_A"]:
		path="res://art/kay/"+id+".gltf"
	return path

# A soft spark of light: a camera-facing quad, glowing warm and adding to what's
# behind it, like a lit fuse.
func glow_mesh():
	var falloff=Gradient.new()
	falloff.offsets=PackedFloat32Array([0,.18,.5,1])
	falloff.colors=PackedColorArray([Color.WHITE,Color(1,.86,.5,.9),Color(1,.5,.15,.35),Color(1,.4,.1,0)])
	var texture=GradientTexture2D.new()
	texture.gradient=falloff
	texture.fill=GradientTexture2D.FILL_RADIAL
	texture.fill_from=Vector2(.5,.5)
	texture.fill_to=Vector2(.5,0)
	texture.width=32
	texture.height=32
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale=true
	m.albedo_texture=texture
	preload("res://scripts/bloom.gd").shine(m,2.0)
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	quad.material=m
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.append_from(quad,0,Transform3D.IDENTITY)
	tool.deindex()
	# A sliver of no area gives it a cube's bounds, so it is sized like any prop:
	# by its width in every axis.
	for z in [-.5,.5,.5]:
		tool.set_uv(Vector2.ZERO)
		tool.set_normal(Vector3.BACK)
		tool.set_tangent(Plane(1,0,0,1))
		tool.add_vertex(Vector3(0,0,z))
	var mesh=tool.commit()
	mesh.surface_set_material(0,m)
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

# A grassy hill: a flat crown to stand things on, rounding over into slopes that
# spread wide as they fall. One unit across at the foot and one tall, its crown
# at y = 0 and its foot at y = -1. Low-poly, colored by height: fresh grass on top,
# deeper green and then earth down the slopes. Its sides are uneven, so rows of
# them don't repeat.
func mound_mesh():
	const SIDES=14
	const RINGS=[[0.0,.17],[-.04,.22],[-.13,.29],[-.3,.36],[-.55,.43],[-.8,.48],[-1.0,.5]]
	var colors=[Color("7fbf4d"),Color("78b84a"),Color("67a645"),Color("558f3f"),Color("4c7a3a"),Color("5d6a3c"),Color("5f5a3a")]
	var rng=RandomNumberGenerator.new()
	rng.seed=7
	var wobble=[]
	for s in SIDES: wobble.append(rng.randf_range(.88,1.12))
	var ring_points=[]
	for r in RINGS.size():
		var ring=[]
		for s in SIDES:
			var a=s*TAU/SIDES
			var reach=RINGS[r][1]*(1.0 if r==0 else wobble[s])
			ring.append(Vector3(cos(a)*reach,RINGS[r][0],sin(a)*reach))
		ring_points.append(ring)
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top=Vector3(0,.02,0)
	for s in SIDES:
		var n=(s+1)%SIDES
		for p in [top,ring_points[0][n],ring_points[0][s]]:
			tool.set_color(colors[0])
			tool.add_vertex(p)
	for r in RINGS.size()-1:
		for s in SIDES:
			var n=(s+1)%SIDES
			var a=ring_points[r][s]
			var b=ring_points[r][n]
			var c=ring_points[r+1][s]
			var d=ring_points[r+1][n]
			for p in [a,b,d,a,d,c]:
				tool.set_color(colors[r+1] if p==c or p==d else colors[r])
				tool.add_vertex(p)
	tool.generate_normals()
	var mesh=tool.commit()
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.roughness=.95
	mesh.surface_set_material(0,m)
	return mesh

# A battlefield barricade, one lane wide: a rough log on the ground with
# sharpened stakes crossed through it, points out both ways. Two units wide, one
# deep and about one high, sitting on y = 0.
const BARK=Color("5d3f2a")
const WOOD=Color("a97b4d")
const POINT=Color("e2c597")
func stakes_mesh():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var log_mesh=CylinderMesh.new()
	log_mesh.top_radius=.13
	log_mesh.bottom_radius=.13
	log_mesh.height=2.0
	log_mesh.radial_segments=7
	log_mesh.rings=1
	append_colored(tool,log_mesh,BARK,Transform3D(Basis(Vector3.FORWARD,PI/2),Vector3(0,.2,0)))
	for x in [-.7,0.0,.7]:
		for lean in [-.68,.68]:
			# A shaft with a point at each end, crossing the log.
			var turn=Basis(Vector3.RIGHT,lean)*Basis(Vector3.FORWARD,x*.12)
			var shaft=CylinderMesh.new()
			shaft.top_radius=.055
			shaft.bottom_radius=.055
			shaft.height=.9
			shaft.radial_segments=6
			shaft.rings=1
			var centre=Vector3(x,.42,0)
			append_colored(tool,shaft,WOOD,Transform3D(turn,centre))
			for end in [-1,1]:
				var tip=CylinderMesh.new()
				tip.top_radius=0.0
				tip.bottom_radius=.055
				tip.height=.26
				tip.radial_segments=6
				tip.rings=1
				var flip=turn*(Basis.IDENTITY if end>0 else Basis(Vector3.RIGHT,PI))
				append_colored(tool,tip,POINT,Transform3D(flip,centre+turn*Vector3.UP*end*.58))
	tool.generate_normals()
	var mesh=tool.commit()
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.roughness=.9
	mesh.surface_set_material(0,m)
	return mesh

# A felled trunk afloat: bark along x, pale cut ends and a snapped-off branch. Two
# units long and .6 thick, centered on its middle.
const CUT=Color("d9b583")
func log_mesh():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along_x=Basis(Vector3.FORWARD,PI/2)
	var trunk=CylinderMesh.new()
	trunk.top_radius=.3
	trunk.bottom_radius=.3
	trunk.height=2.0
	trunk.radial_segments=9
	trunk.rings=1
	append_colored(tool,trunk,BARK,Transform3D(along_x,Vector3.ZERO))
	for end in [-1,1]:
		var face=CylinderMesh.new()
		face.top_radius=.26
		face.bottom_radius=.26
		face.height=.03
		face.radial_segments=9
		face.rings=1
		append_colored(tool,face,CUT,Transform3D(along_x,Vector3(end*1.0,0,0)))
	var stub=CylinderMesh.new()
	stub.top_radius=.04
	stub.bottom_radius=.08
	stub.height=.36
	stub.radial_segments=6
	stub.rings=1
	append_colored(tool,stub,BARK,Transform3D(Basis(Vector3.BACK,-.7),Vector3(.45,.3,.05)))
	return vertex_colored(tool)

# A raft of planks on two cross beams. One unit square and .2 deep.
func raft_mesh():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var plank=BoxMesh.new()
		plank.size=Vector3(.18,.09,1.0-.06*(i%2))
		append_colored(tool,plank,WOOD if i%2 else WOOD.lightened(.12),Transform3D(Basis.IDENTITY,Vector3(-.4+.2*i,.05,0)))
	for z in [-.32,.32]:
		var beam=BoxMesh.new()
		beam.size=Vector3(1.0,.09,.12)
		append_colored(tool,beam,BARK,Transform3D(Basis.IDENTITY,Vector3(0,-.04,z)))
	var mesh=vertex_colored(tool)
	# Thin planks leaning in a low sun catch their own shadow in diagonal stripes; the
	# raft's own contact shadow is enough.
	mesh.surface_get_material(0).disable_receive_shadows=true
	return mesh

static func vertex_colored(tool):
	var mesh=tool.commit()
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.roughness=.9
	mesh.surface_set_material(0,m)
	return mesh

static func append_colored(tool,primitive,color,transform):
	var arrays=primitive.get_mesh_arrays()
	var points=arrays[Mesh.ARRAY_VERTEX]
	var normals=arrays[Mesh.ARRAY_NORMAL]
	var indices=arrays[Mesh.ARRAY_INDEX]
	var turn=transform.basis.inverse().transposed()
	for i in indices:
		tool.set_color(color)
		# The primitive's own normals keep box faces flat: smoothing them across the
		# corners streaks light and shadow diagonally over flat planks.
		tool.set_normal((turn*normals[i]).normalized())
		tool.add_vertex(transform*points[i])

func finish(color):
	if not finishes.has(color):
		var m=StandardMaterial3D.new()
		m.albedo_color=color
		m.roughness=.64
		m.metallic=.04
		if color.a<1.0: m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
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
	preload("res://scripts/bloom.gd").watch(env)
	cam.environment=env
	return env
