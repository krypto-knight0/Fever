extends Node3D

# The trail of lightning, for element_trail.gd. Bolts lash out behind the runner
# at no steady beat: a few at once, then a gap, each with its own length, lean
# and forks. Some leap on from where the last one struck. Each lives a few frames,
# twitching, while sparks spit off and fall. A higher grade strikes more often,
# further and with more forks.
const Aura=preload("res://scripts/element_aura.gd")
const Power=preload("res://scripts/power_aura.gd")
const MOST_BOLTS=14
# The seconds between bursts, at their shortest and longest, for each grade.
const GAPS=[Vector2(.05,.2),Vector2(.04,.18),Vector2(.03,.14),Vector2(.015,.1)]
var flying=false
var back=Vector3.BACK
var drift=9.0
var tier=0
var full=.55
# The road's height under the runner. Bolts strike it, never through it.
var floor_height=-INF
# Each bolt: its paths, its age, its life, its width, and when it next twitches.
# A path is its points in the world and its share of the bolt's width.
var bolts=[]
var wait=0.0
var last_strike=Vector3.INF
var lines=ImmediateMesh.new()
var drawn=MeshInstance3D.new()
var glow=OmniLight3D.new()
var sparks=[]
var rng=RandomNumberGenerator.new()
static var bolt_material:StandardMaterial3D
static var spark_mesh:BoxMesh

static func material():
	if bolt_material: return bolt_material
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	# Blended, not added: added light would wash to white over the bright land.
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	bolt_material=preload("res://scripts/bloom.gd").shine(m,2.7)
	return m

func _ready():
	rng.randomize()
	drawn.mesh=lines
	drawn.material_override=material()
	drawn.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.top_level=true
	add_child(drawn)
	glow.light_color=Aura.COLORS[Aura.THUNDER][1]
	glow.omni_range=2.6
	glow.light_energy=0
	glow.shadow_enabled=false
	add_child(glow)
	if not spark_mesh:
		spark_mesh=BoxMesh.new()
		spark_mesh.size=Vector3(.02,.2,.02)
	for i in 3:
		var p=CPUParticles3D.new()
		p.mesh=spark_mesh
		p.material_override=material()
		p.amount=[10,14,20][i]
		p.lifetime=[.34,.43,.52][i]
		p.explosiveness=[.25,.55,.4][i]
		p.randomness=1.0
		p.lifetime_randomness=.6
		p.local_coords=false
		p.emitting=false
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.particle_flag_align_y=true
		p.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius=.12
		p.direction=(back+Vector3.UP*(.25 if flying else .6)).normalized()
		p.spread=[34.0,44.0,54.0][i]
		p.gravity=Vector3(0,-13,0)
		p.scale_amount_curve=Power.swell(1,.1)
		p.color_ramp=Power.ramp([Aura.COLORS[Aura.THUNDER][0],Aura.COLORS[Aura.THUNDER][1],Color(Aura.COLORS[Aura.THUNDER][1],.5)],[0,.35,1])
		add_child(p)
		sparks.append(p)
	refresh(full)

func refresh(s):
	full=s
	for i in sparks.size():
		var p=sparks[i]
		p.scale_amount_min=.5*lerpf(.4,1.0,s)
		p.scale_amount_max=1.35*lerpf(.4,1.0,s)
		p.initial_velocity_min=absf(drift)*.3
		p.initial_velocity_max=absf(drift)*(.65+.1*i)
		var on=tier>i
		if p.emitting!=on: p.emitting=on

# The runner now goes the other way to this. Sparks are thrown back, or on after it
# when the trail is carried along.
func turn(new_back):
	back=new_back
	for p in sparks: p.direction=(back*(1.0 if drift>=0 else -1.0)+Vector3.UP*.25).normalized()

func stand_on(height,_down):
	floor_height=height+.03

# A whole fan of bolts at once, as a Crit arrives.
func flare():
	for i in 6: strike(1.25)
	wait=.05

func wild(amount):
	return Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1))*amount

# A crooked line between two points: each half is bent again by less.
func crooked(a,b,bend,depth):
	if depth==0: return [a]
	var middle=a.lerp(b,rng.randf_range(.35,.65))+wild(a.distance_to(b)*bend)
	middle.y=maxf(middle.y,floor_height)
	return crooked(a,middle,bend*.92,depth-1)+crooked(middle,b,bend*.92,depth-1)

func path(a,b,bend,depth,share):
	var points=crooked(a,b,bend,depth)
	points.append(b)
	return [points,share]

func strike(force=1.0):
	if bolts.size()>=MOST_BOLTS: return
	var side=back.cross(Vector3.UP).normalized()
	var from=global_position+wild(.07)
	# Now and then one leaps on from the last strike.
	if last_strike.is_finite() and rng.randf()<.3: from=last_strike
	var reach=lerpf(.45,1.0,full)*force*(.8 if flying else 1.0)*(rng.randf_range(.5,1.1) if rng.randf()<.6 else rng.randf_range(1.2,2.3))
	var to=from+back*reach+side*rng.randf_range(-.65,.65)*reach
	if flying: to+=Vector3.UP*rng.randf_range(-.6,.6)*reach-side*(to-from).dot(side)*.7
	elif not is_finite(floor_height) or rng.randf()<.35: to.y+=rng.randf_range(-.55,.6)*reach
	else: to.y=floor_height
	to.y=maxf(to.y,floor_height)
	var paths=[path(from,to,.2,4,1.0)]
	for i in rng.randi_range(0,tier):
		var trunk=paths[0][0]
		var fork=trunk[rng.randi_range(3,trunk.size()-4)]
		var end=fork+(to-from).rotated(Vector3.UP,rng.randf_range(-1.1,1.1))*rng.randf_range(.25,.55)+Vector3.UP*rng.randf_range(-.2,.4)*reach
		end.y=maxf(end.y,floor_height)
		paths.append(path(fork,end,.22,3,.55))
	last_strike=to
	bolts.append([paths,0.0,rng.randf_range(.07,.2),rng.randf_range(.04,.075)*(.65+.45*full)*(1.35 if flying else 1.0),rng.randf_range(.02,.05)])

func _process(dt):
	if not is_visible_in_tree() or tier<=0:
		if not bolts.is_empty():
			bolts.clear()
			lines.clear_surfaces()
		return
	var shift=back*drift*dt
	if last_strike.is_finite():
		last_strike+=shift
		if last_strike.distance_to(global_position)>1.8: last_strike=Vector3.INF
	for bolt in bolts:
		bolt[1]+=dt
		bolt[4]-=dt
		var twitch=bolt[4]<=0
		if twitch: bolt[4]=rng.randf_range(.02,.05)
		for each in bolt[0]:
			var points=each[0]
			for i in points.size():
				points[i]+=shift
				if twitch and i>0 and i<points.size()-1:
					points[i]+=wild(.045*full)
					points[i].y=maxf(points[i].y,floor_height)
	bolts=bolts.filter(func(b):return b[1]<b[2])
	wait-=dt
	if wait<=0:
		var gap=GAPS[clampi(tier,0,3)]
		wait=rng.randf_range(gap.x,gap.y)
		for i in rng.randi_range(1,1+tier): strike()
		glow.light_energy=rng.randf_range(.15,.4)*full
	glow.light_energy=move_toward(glow.light_energy,0,dt*2.5)
	draw_bolts()

func draw_bolts():
	lines.clear_surfaces()
	var camera=get_viewport().get_camera_3d()
	if not camera or bolts.is_empty(): return
	var eye=camera.global_position
	var colors=Aura.COLORS[Aura.THUNDER]
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Every glow first, so no bolt's glow dims another's core.
	for layer in [[4.2,colors[1],.3],[2.1,colors[1],.85],[.85,colors[0],1.0]]:
		for bolt in bolts:
			var fade=1.0-pow(bolt[1]/bolt[2],3.0)
			for each in bolt[0]:
				var points=each[0]
				var count=points.size()
				var left=[]
				var right=[]
				for i in count:
					var along=points[mini(i+1,count-1)]-points[maxi(i-1,0)]
					var across=along.cross(eye-points[i]).normalized()*bolt[3]*each[1]*layer[0]*.5*(1.0-.85*float(i)/(count-1))
					left.append(points[i]-across)
					right.append(points[i]+across)
				lines.surface_set_color(Color(layer[1],layer[2]*fade))
				for i in count-1:
					for p in [left[i],right[i],right[i+1],left[i],right[i+1],left[i+1]]: lines.surface_add_vertex(p)
	lines.surface_end()
