extends MultiMeshInstance3D

# The battle map's blades, in patches for the minigames' 3D ground.
const GrassField=preload("res://scripts/grass_field.gd")
const Settings=preload("res://scripts/settings.gd")
# Screen-facing yaw limit: an edge-on blade would vanish in the front view.
const YAW=1.1
const PATCH_BLADES=180
const PATCH_HALF=1.25
# A far patch keeps the first third of the blades: the shader has thinned the field
# that far by the time a patch switches, so the swap never shows.
const SPARSE_BLADES=60
# The share of blades a field thins to, far off. Under SPARSE_BLADES' share less the
# shader's RANK_SPAN, so a fully thinned patch draws only blades the sparse one has.
const KEEP_FAR=.2
# From a patch's middle to its furthest blade, at scale 1.
const PATCH_REACH=PATCH_HALF*1.42

static func batch(count):
	var blades=MultiMesh.new()
	blades.transform_format=MultiMesh.TRANSFORM_3D
	blades.use_custom_data=true
	blades.mesh=GrassField.blade_mesh()
	blades.instance_count=count
	return blades

static func size_blade(rng,scale_factor,yaw):
	var width=rng.randf_range(0.041,0.069)*GrassField.BLADE_SCALE*scale_factor
	var height=rng.randf_range(0.115*GrassField.BLADE_SCALE,GrassField.MAX_HEIGHT)*scale_factor
	return Basis(Vector3.UP,yaw).scaled(Vector3(width,height,width))

static func tint(rng):
	return Color(rng.randf(),rng.randf(),rng.randf(),1)

# One tuft of blades, shared by every patch in a minigame. Each blade's alpha is its
# rank, the order the shader thins them in; the blades are scattered, so any first
# share of them covers the patch evenly. `count` takes only that many, the same ones.
static func patch(count=PATCH_BLADES):
	var layout=patch_layout(count)
	var blades=batch(count)
	for i in count:
		blades.set_instance_transform(i,layout[0][i])
		blades.set_instance_custom_data(i,layout[1][i])
	return blades

# The patch's first `count` blades, as transforms and custom data.
static func patch_layout(count=PATCH_BLADES):
	var rng=RandomNumberGenerator.new()
	rng.seed=29
	var places=[]
	var colors=[]
	for i in PATCH_BLADES:
		var at=Vector3(rng.randf_range(-PATCH_HALF,PATCH_HALF),0,rng.randf_range(-PATCH_HALF,PATCH_HALF))
		var axes=size_blade(rng,1.25,rng.randf()*TAU)
		var color=tint(rng)
		if i>=count: continue
		color.a=float(i)/PATCH_BLADES
		places.append(Transform3D(axes,at))
		colors.append(color)
	return [places,colors]

# The grass slider thins both kinds of patch alike, by rank.
static func thin(dense,sparse):
	var keep=Settings.blades(PATCH_BLADES)
	dense.visible_instance_count=keep
	sparse.visible_instance_count=mini(keep,sparse.instance_count)
