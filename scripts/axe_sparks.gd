extends MultiMeshInstance3D

# The emitter follows the axe bone. Each diamond stays in stage space
# after emission, so the wake records the path the blade actually took.
const CAPACITY=72
var blade:Node3D
var sparks=[]
var rng=RandomNumberGenerator.new()
var swing_left=0.0
var flare_left=0.0
var flare_strength=0
var carry=0.0
var previous_tip=Vector3.ZERO
var tint=Color.WHITE

func _ready():
	top_level=true
	process_priority=10
	rng.randomize()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var diamond=SphereMesh.new()
	diamond.radial_segments=4
	diamond.rings=1
	diamond.radius=.055
	diamond.height=.21
	var material=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo=true
	diamond.material=material
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_colors=true
	multimesh.mesh=diamond
	multimesh.instance_count=CAPACITY
	multimesh.visible_instance_count=0
	set_process(false)

func swing(color,duration=.35):
	tint=color
	swing_left=duration
	previous_tip=to_local(blade.global_position)
	set_process(true)

func combo(count,color):
	tint=color
	flare_strength=mini(count,4)
	flare_left=.18
	var tip=to_local(blade.global_position)
	for i in range(4+flare_strength*2):
		emit_spark(tip,flare_strength)

func emit_spark(p,strength):
	if sparks.size()>=CAPACITY or not preload("res://scripts/settings.gd").values.particles: return
	var angle=rng.randf_range(0,TAU)
	var radial=Vector3(cos(angle),sin(angle),rng.randf_range(-.32,.32))
	var life=rng.randf_range(.22,.40)
	var velocity=radial*rng.randf_range(.48,1.30)*(1+strength*.65)+Vector3.UP*.46
	sparks.append({"p":p+radial*.07,"v":velocity,"age":0.0,"life":life,
		"angle":angle,"size":rng.randf_range(.75,1.45)*(1+strength*.15),"color":tint.lightened(rng.randf_range(.0,.55))})

func _process(dt):
	var tip=to_local(blade.global_position)
	var active=minf(swing_left,dt)
	if active>0:
		var flaring=minf(active,flare_left)
		var emitted=carry+active*65.0+flaring*flare_strength*31.0
		var count=floori(emitted)
		for i in count:
			var u=(1.0-carry+i)/(emitted-carry)
			emit_spark(previous_tip.lerp(tip,u),flare_strength if flare_left>0 else 0)
		carry=emitted-count
	previous_tip=tip
	swing_left=maxf(0,swing_left-dt)
	flare_left=maxf(0,flare_left-dt)
	for i in range(sparks.size()-1,-1,-1):
		var spark=sparks[i]
		spark.age+=dt
		if spark.age>=spark.life:
			sparks.remove_at(i)
			continue
		spark.p+=spark.v*dt
		spark.v.y-=dt*1.4
	for i in sparks.size():
		var spark=sparks[i]
		var age=spark.age/spark.life
		var alpha=smoothstep(0,.12,age)*(1.0-smoothstep(.34,1.0,age))
		var axes=Basis(Vector3.BACK,spark.angle+age*1.2).scaled(Vector3.ONE*spark.size)
		multimesh.set_instance_transform(i,Transform3D(axes,spark.p))
		multimesh.set_instance_color(i,Color(spark.color,alpha))
	multimesh.visible_instance_count=sparks.size()
	if swing_left==0 and sparks.is_empty(): set_process(false)
