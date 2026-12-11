extends RefCounted

# Cut ice: six-sided crystals with flat facets, each shaded by the way it faces,
# so they stay crisp and blue under any light. Shared by the crust on the
# warrior's axe (frost_crust.gd) and the ice trails (frost_trail.gd).
const DEEP=Color("2478d8")
const BODY=Color("58b4fa")
const PALE=Color("dcf5ff")
const SIDES=6
static var ice_material:StandardMaterial3D
static var halo_material:StandardMaterial3D
static var single_mesh:ArrayMesh
static var patch_mesh:ArrayMesh

static func material():
	if ice_material: return ice_material
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	# Solid, but drawn after the solid things, so the rides' motion blur leaves its
	# edges crisp.
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_ALWAYS
	ice_material=preload("res://scripts/bloom.gd").shine(m,1.4)
	return m

# A soft light-blue glow around ice, as particles or on a billboard.
static func halo():
	if not halo_material:
		# Blended, not added: added light would wash to white over the bright land.
		halo_material=preload("res://scripts/power_aura.gd").mote().duplicate()
		halo_material.blend_mode=BaseMaterial3D.BLEND_MODE_MIX
		preload("res://scripts/bloom.gd").shine(halo_material,1.6)
	return halo_material

static func facet(points,colors,corners,axis_point,glint):
	var normal=(corners[1]-corners[0]).cross(corners[2]-corners[0]).normalized()
	if normal.dot(corners[0]-axis_point)<0: normal=-normal
	var lit=clampf(.5+.5*normal.dot(Vector3(-.45,.7,.55).normalized())+glint,0,1)
	var shade=DEEP.lerp(BODY,lit*2.0) if lit<.5 else BODY.lerp(PALE,lit*2.0-1.0)
	for corner in corners:
		points.append(corner)
		colors.append(shade)

# One crystal from `root` along `way`, this long and this wide at its shoulder.
static func grow(points,colors,root,way,length,width,turn=0.0):
	var up=way.normalized()
	var side=up.cross(Vector3.BACK if absf(up.z)<.9 else Vector3.UP).normalized()
	var front=side.cross(up)
	var low=[]
	var high=[]
	for i in SIDES:
		var a=i*TAU/SIDES+turn
		var out=side*cos(a)+front*sin(a)
		low.append(root+out*width*.34)
		high.append(root+up*length*(.60+.07*(i%2))+out*width*.5)
	var tip=root+up*length
	var middle=root+up*length*.4
	for i in SIDES:
		var j=(i+1)%SIDES
		var glint=.13 if i%2 else -.1
		facet(points,colors,[low[i],high[i],high[j]],middle,glint)
		facet(points,colors,[low[i],high[j],low[j]],middle,glint)
		facet(points,colors,[high[i],tip,high[j]],middle,glint+.14)

static func build(points,colors):
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_COLOR]=colors
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# A crystal one unit tall, rooted at the origin and pointing along +y.
static func single():
	if single_mesh: return single_mesh
	var points=PackedVector3Array()
	var colors=PackedColorArray()
	grow(points,colors,Vector3.ZERO,Vector3.UP,1.0,.34)
	single_mesh=build(points,colors)
	return single_mesh

# A jagged sheet of frost lying on the ground, about one unit across.
static func patch():
	if patch_mesh: return patch_mesh
	var points=PackedVector3Array()
	var colors=PackedColorArray()
	const SPIKES=9
	var rim=[]
	for i in SPIKES*2:
		var reach=(.5 if i%2==0 else .38)*(.8+.2*sin(i*2.7))
		rim.append(Vector3(cos(i*PI/SPIKES)*reach,0,sin(i*PI/SPIKES)*reach))
	for i in rim.size():
		for corner in [Vector3.ZERO,rim[i],rim[(i+1)%rim.size()]]: points.append(corner)
		colors.append_array([PALE,BODY.lerp(PALE,.35),BODY.lerp(PALE,.55)])
	patch_mesh=build(points,colors)
	return patch_mesh
