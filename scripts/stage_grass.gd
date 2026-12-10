extends MultiMeshInstance3D

# The battle map's blades, in patches for the minigames' 3D ground.
const GrassField=preload("res://scripts/grass_field.gd")
# Screen-facing yaw limit: an edge-on blade would vanish in the front view.
const YAW=1.1
const PATCH_BLADES=180
const PATCH_HALF=1.25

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

# One tuft of blades, shared by every bluff top in the flight minigame.
static func patch():
	var rng=RandomNumberGenerator.new()
	rng.seed=29
	var blades=batch(PATCH_BLADES)
	for i in PATCH_BLADES:
		var at=Vector3(rng.randf_range(-PATCH_HALF,PATCH_HALF),0,rng.randf_range(-PATCH_HALF,PATCH_HALF))
		blades.set_instance_transform(i,Transform3D(size_blade(rng,1.25,rng.randf()*TAU),at))
		blades.set_instance_custom_data(i,tint(rng))
	return blades
