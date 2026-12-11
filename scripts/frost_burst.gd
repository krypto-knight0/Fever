extends Node3D

# Ice breaking out of the ground behind a hoof, for frost_trail.gd. Like the lightning
# (bolt_trail.gd) it keeps no steady beat: cracks race off crookedly with crystals
# bursting up along them, fans burst from one spot, and now and then a great spike
# does, with gaps between. Each crystal is rooted where it came up, and rides back
# with the land. A higher grade bursts more often, bigger and further out.
const Ice=preload("res://scripts/ice_crystal.gd")
const MOST=[120,28]
# The seconds between bursts, at their shortest and longest, for each grade.
const GAPS=[Vector2(.08,.2),Vector2(.05,.17),Vector2(.03,.13),Vector2(.015,.1)]
const RISE=.045
const SETTLE=.07
var back=Vector3.BACK
var drift=9.0
var tier=0
var full=.55
var floor_height=0.0
var grounded=true
var wait=0.0
# The crystals, and the sheets of frost they break out of. Each is where it's rooted,
# how it stands at its full size, its age, its life and its tint. An age below zero is
# one the crack hasn't reached yet.
var standing=[[],[]]
var batches=[]
var rng=RandomNumberGenerator.new()

func _ready():
	rng.randomize()
	for i in 2:
		var node=MultiMeshInstance3D.new()
		node.multimesh=MultiMesh.new()
		node.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		node.multimesh.use_colors=true
		node.multimesh.mesh=[Ice.single(),Ice.patch()][i]
		node.multimesh.instance_count=MOST[i]
		node.multimesh.visible_instance_count=0
		node.material_override=Ice.material()
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb=AABB(Vector3.ONE*-1000,Vector3.ONE*2000)
		node.top_level=true
		add_child(node)
		node.global_transform=Transform3D.IDENTITY
		batches.append(node.multimesh)

func flare():
	for i in 3: erupt(1.35)
	wait=.05

func tint():
	return Color.WHITE.lerp(Color(.58,.78,1),rng.randf()*rng.randf())

func spike(at,lean,tall,delay,life):
	if standing[0].size()>=MOST[0]: return
	var up=(Vector3.UP+lean).normalized()
	var side=up.cross(Vector3.BACK).normalized()
	var wide=sqrt(tall)*rng.randf_range(.65,1.25)
	var basis=Basis(side,up,side.cross(up))*Basis(Vector3.UP,rng.randf()*TAU)
	standing[0].append([at-Vector3.UP*.05,basis.scaled_local(Vector3(wide,tall,wide)),-delay,life,tint()])

func sheet(at,across,delay,life):
	if standing[1].size()>=MOST[1]: return
	# Each lies a hair above the last, so overlapping ones don't flicker.
	var lift=Vector3.UP*rng.randf_range(0,.02)
	standing[1].append([at+lift,Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(across,1,across*rng.randf_range(.45,1.1))),-delay,life,tint()])

func erupt(force=1.0):
	var size=lerpf(.35,1.0,full)*force
	var at=Vector3(global_position.x,floor_height,global_position.z)+Vector3(rng.randf_range(-.1,.1),0,rng.randf_range(-.1,.1))
	var life=rng.randf_range(.3,.62)
	var pick=rng.randf()
	if pick<.55:
		# Mostly off to one side, and now and then out ahead of the hoof.
		var turn=rng.randf_range(.25,1.35) if rng.randf()<.75 else rng.randf_range(1.35,2.2)
		crack(at,back.rotated(Vector3.UP,turn if rng.randf()<.5 else -turn),size,rng.randi_range(3,5+tier),life,tier>=2)
	elif pick<.82:
		# A fan, every crystal leaning its own way out of one spot.
		sheet(at,size*rng.randf_range(.9,1.5),0,life)
		var turn=rng.randf()*TAU
		for i in rng.randi_range(4,5+tier):
			var out=Vector3.BACK.rotated(Vector3.UP,turn+i*2.4+rng.randf_range(-.5,.5))
			spike(at+out*.07*size,out*rng.randf_range(.15,1.3),size*rng.randf_range(.3,.95),rng.randf()*.04,life*rng.randf_range(.75,1.1))
	else:
		# One great spike, raked back, with splinters at its foot.
		sheet(at,size*1.1,0,life)
		var rake=back*rng.randf_range(.1,.7)+back.cross(Vector3.UP)*rng.randf_range(-.6,.6)
		spike(at,rake,size*rng.randf_range(1.2,1.75),.015,life*1.1)
		for i in rng.randi_range(2,4):
			var out=Vector3.BACK.rotated(Vector3.UP,rng.randf()*TAU)
			spike(at+out*.16*size,out*rng.randf_range(.4,1.1),size*rng.randf_range(.2,.5),rng.randf()*.05,life*rng.randf_range(.7,1.0))

# A crooked line of crystals, each coming up a moment after the last.
func crack(at,way,size,count,life,forks,delay=0.0):
	var tallest=rng.randi_range(0,count-1)
	for i in count:
		if i%2==0: sheet(at,size*rng.randf_range(.45,1.0),delay,life)
		var tall=size*(rng.randf_range(.85,1.4) if i==tallest else rng.randf_range(.18,.65))
		var side=way.cross(Vector3.UP)
		spike(at+side*rng.randf_range(-.09,.09),way*rng.randf_range(-.1,.8)+side*rng.randf_range(-.7,.7),tall,delay,life*rng.randf_range(.75,1.15))
		if forks and i>0 and rng.randf()<.28:
			crack(at,way.rotated(Vector3.UP,(.9 if rng.randf()<.5 else -.9)*rng.randf_range(.7,1.3)),size*.7,rng.randi_range(2,3),life*.85,false,delay+.02)
		way=way.rotated(Vector3.UP,rng.randf_range(-.75,.75))
		at+=way*size*rng.randf_range(.18,.5)
		delay+=rng.randf_range(.008,.03)

func _process(dt):
	if not is_visible_in_tree() or tier<=0:
		if batches[0].visible_instance_count+batches[1].visible_instance_count>0:
			standing=[[],[]]
			for batch in batches: batch.visible_instance_count=0
		return
	wait-=dt
	if wait<=0:
		var gap=GAPS[clampi(tier,0,3)]
		wait=rng.randf_range(gap.x,gap.y)
		# Now and then two at once, or none at all.
		if grounded: for i in [0,1,1,1,2][rng.randi()%5]: erupt()
	var shift=back*drift*dt
	for kind in 2:
		var batch=batches[kind]
		var shown=0
		var kept=[]
		for each in standing[kind]:
			each[2]+=dt
			# The crack itself runs along the ground, so it rides back from the start.
			each[0]+=shift
			if each[2]>=each[3]: continue
			kept.append(each)
			if each[2]<=0: continue
			var grown=grown_by(each[2],each[3])
			var basis=each[1]
			# Crystals come up out of the ground and sink back. Sheets spread and shrink.
			basis=basis*grown if kind==1 else Basis(basis.x*minf(1.0,grown*1.4),basis.y*grown,basis.z*minf(1.0,grown*1.4))
			batch.set_instance_transform(shown,Transform3D(basis,each[0]))
			batch.set_instance_color(shown,each[4])
			shown+=1
		standing[kind]=kept
		batch.visible_instance_count=shown

# They burst up past their height, settle, stand, and then go all at once.
static func grown_by(age,life):
	if age<RISE: return lerpf(.15,1.28,age/RISE)
	if age<RISE+SETTLE: return lerpf(1.28,1.0,(age-RISE)/SETTLE)
	return 1.0-pow(clampf(inverse_lerp(life*.72,life,age),0,1),2.0)*.98
