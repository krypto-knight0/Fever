extends MultiMeshInstance3D

# The battle map's blades, planted for the minigames' painted and real ground.
const GrassField=preload("res://scripts/grass_field.gd")
# Screen-facing yaw limit: an edge-on blade would vanish in the front view.
const YAW=1.1
const MEADOW_TOP=440.0
const MEADOW_HEIGHT=975.0
# Grass lies below every prop and shadow. See the depth notes in arcade_stage.gd.
const FAR_Z=-210.0
const NEAR_Z=-172.0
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

func finish_planting(blades,material):
	multimesh=blades
	material_override=material
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shaders move blades far from their stored roots.
	custom_aabb=AABB(Vector3(-20,-20,-20),Vector3(40,40,40))

# Rows tighten toward the horizon with the same scale the clearing is painted at.
func plant_meadow(material,half_width=375.0):
	var rng=RandomNumberGenerator.new()
	rng.seed=47
	var roots=[]
	var y=0.0
	while y<1.0:
		var size=.8+2.6*y
		var step=5.2*size
		var x=-half_width
		while x<half_width:
			var u=(x+rng.randf()*step)/750.0
			var v=y+rng.randf()*step/MEADOW_HEIGHT
			# The path never moves, so skip the blades it would always hide.
			if absf(u+.034*sin(8.0*v))/(.078+.38*v)>.9:
				roots.append(Vector3(u,v,.8+2.6*v))
			x+=step
		y+=step/MEADOW_HEIGHT
	var blades=batch(roots.size())
	var stride=GrassField.scatter_stride(roots.size())
	for n in roots.size():
		var root=roots[n]
		var i=n*stride%roots.size()
		var at=Vector3(root.x*7.5,(700.0-MEADOW_TOP-root.y*MEADOW_HEIGHT)*.01,lerpf(FAR_Z,NEAR_Z,root.y)*.01)
		blades.set_instance_transform(i,Transform3D(size_blade(rng,root.z,rng.randf_range(-YAW,YAW)),at))
		blades.set_instance_custom_data(i,tint(rng))
	finish_planting(blades,material)

# Roots store a lane offset and a course position. The shader projects them.
func plant_road(material):
	const COUNT=11000
	const INNER=1.62
	const OUTER=7.8
	var rng=RandomNumberGenerator.new()
	rng.seed=83
	var blades=batch(COUNT)
	for i in COUNT:
		var lane=rng.randf_range(INNER,OUTER)*(1 if i%2 else -1)
		var at=Vector3(lane,rng.randf(),FAR_Z*.01)
		blades.set_instance_transform(i,Transform3D(size_blade(rng,1.0,rng.randf_range(-YAW,YAW)),at))
		blades.set_instance_custom_data(i,tint(rng))
	finish_planting(blades,material)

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
