extends "res://scripts/minigames/minigame.gd"

# Swipe through rising shields in one stroke, and stay clear of the saws.
const GOALS=[6,12,20]
const LIMIT=9.0
const FINISH_LENGTH=.72
const REWARD="slice"
const FINISH_CUE="slice"
const GOAL="Break the shields and avoid the saws"
const CUE="Swipe through several at once"
const SCENE=preload("res://scripts/minigames/infantry_scene.gd")
const SHIELD_COLORS=[Color("f5b550"),Color("90c4dc"),Color("ffc969")]
const SWIPE_TIME=.36
const View=preload("res://scripts/minigames/archery_view.gd")
const CANVAS_CENTER=Vector2(360,700)
# A real 3D meadow through a lens, high over the warrior's shoulder, looking down
# -z without turning. Shields fly on a touch plane this far in front of the eye.
const EYE=Vector3(0,3.0,5.0)
const LENS=760.0
const HORIZON=360.0
const TOUCH_DEPTH=1.4
# Where the enemy and the warrior stand on the canvas.
const ENEMY_SCREEN=Vector2(410,718)
const HERO_SCREEN=Vector2(30,1470)
# Each round reshuffles the last round's order.
static var wave_sizes=[2,3,2,3,2]
var swipe_left=0.0
var swipe_length=0.0
var swipe_axis=Vector2.ZERO
var swipe_hits=0
var combo_time=0.0
var trail=[]
var next_spawn=0.0
var spawned=0
var view=View.new(EYE,LENS,HORIZON)
var follow_zoom=1.0
var follow_center=CANVAS_CENTER
func prepare():
	for i in range(wave_sizes.size()-1,0,-1):
		var j=arcade.rng.randi_range(0,i)
		var count=wave_sizes[i]
		wave_sizes[i]=wave_sizes[j]
		wave_sizes[j]=count
	spawn_slice()

# The point on the ground that shows at this canvas pixel.
func ground_point(canvas):
	return view.unproject(canvas,LENS*EYE.y/maxf(1.0,canvas.y-HORIZON))

# A point on the touch plane, where the shields fly.
func touch_point(canvas):
	return view.unproject(canvas,TOUCH_DEPTH)

func target_spot():
	return ground_point(ENEMY_SCREEN)

func slice_size():
	return 89.0 if arcade.normal_reached() else 115.0

func spawn_slice():
	var rng=arcade.rng
	var count=wave_sizes[spawned]
	# Generate a formation around its apex, where the player sees and cuts it.
	var axis=Vector2.RIGHT.rotated(rng.randf_range(-1.15,1.15))
	var spacing=rng.randf_range(119,174)
	var extent=axis.abs()*spacing*(count-1)*.5
	var apex=Vector2(rng.randf_range(84+extent.x,636-extent.x),rng.randf_range(445,785))
	var launch_y=1120.0 if spawned==0 else 1220.0
	var rise=sqrt(2.0*1015.0*(launch_y-apex.y))
	var drift=rng.randf_range(-68,68)
	for i in count:
		var offset=axis*((i-(count-1)*.5)*spacing)
		var bend=axis.orthogonal()*rng.randf_range(-19,19)
		var point=Vector2(apex.x-drift*rise/1015.0,launch_y)+offset+bend
		items.append([point,Vector2(drift,-rise),rng.randi_range(0,2)])
	if spawned in [1,2,4]:
		var side=1 if apex.x>360 else -1
		var x=62 if side==1 else 658
		items.append([Vector2(x,1230),Vector2(side*rng.randf_range(8,29),-rise+rng.randf_range(-100,60)),-1])
	spawned+=1
	next_spawn+=.98 if arcade.normal_reached() else 1.16

func begin_swipe(p):
	swipe_hits=0
	swipe_left=SWIPE_TIME
	swipe_length=0
	swipe_axis=Vector2.ZERO
	trail.clear()
	trail.append([p,.16])

func slice(a,b):
	var delta=b-a
	if swipe_left<=0 or arcade.result>=0 or delta.length()<1: return
	if swipe_axis==Vector2.ZERO:
		swipe_axis=delta.normalized()
		if scene and swipe_length==0: scene.swing()
	elif swipe_axis.dot(delta.normalized())<-.3:
		swipe_left=0
		return
	swipe_length+=delta.length()
	if swipe_length>930:
		b-=delta.normalized()*(swipe_length-930)
		swipe_left=0
	trail.append([b,.16])
	var hits=[]
	for o in items.duplicate():
		var p=Geometry2D.get_closest_point_to_segment(o[0],a,b)
		var radius=52.0 if o[2]<0 else (slice_size()-11)*.5
		if p.distance_to(o[0])<radius+arcade.skill*2:
			hits.append(o)
	hits.sort_custom(func(left,right): return (left[0]-a).dot(delta)<(right[0]-a).dot(delta))
	for o in hits:
		items.erase(o)
		if o[2]<0:
			arcade.flawless=false
			swipe_left=0
			combo=0
			arcade.score=maxi(GOALS[1] if arcade.normal_reached() else 0,arcade.score-2)
			arcade.fx.obstacle_hit(o[0])
			arcade.sound.emit("impact")
			break
		swipe_hits+=1
		combo=swipe_hits
		combo_time=.47
		arcade.fx.slash(o[0],delta,SHIELD_COLORS[o[2]])
		arcade.award(o[0],mini(3,swipe_hits))
		if arcade.result>=0: break

func update(dt,_step):
	swipe_left=maxf(0,swipe_left-dt)
	combo_time=maxf(0,combo_time-dt)
	for a in trail:
		a[1]-=dt
	trail=trail.filter(func(a):return a[1]>0)
	if arcade.t>=next_spawn and spawned<wave_sizes.size():
		spawn_slice()
	for o in items.duplicate():
		o[0]+=o[1]*dt+Vector2(0,507.5*dt*dt)
		o[1].y+=dt*1015
		if o[0].y>1410:
			if o[2]>=0:
				arcade.flawless=false
				combo=0
			items.erase(o)
	if not items and spawned==wave_sizes.size():
		arcade.stop()

func finish_pause():
	return super() if arcade.practice else .40

func update_flourish(layer):
	if arcade.practice:
		layer.modulate.a=1.0-smoothstep(.67,.76,arcade.finish_progress())

# The finish has no painted swing of its own: the warrior's own slash shows it.

func press_at(p):
	begin_swipe(p)

func release_at(p):
	slice(arcade.pointer,p)
	swipe_left=0

func drag_to(p):
	slice(arcade.pointer,p)

func focus_lost():
	arcade.down=false
	swipe_left=0

# One blade of light along the finger: widest at the finger, tapering to a point
# behind, in a glow of the grade's color around a white-hot edge. It flares
# with each shield it breaks.
const SLASH_WIDTH=30.0
const SLASH_LAYERS=[[2.4,.26,0.0],[1.4,.9,.18],[.48,1.0,1.0]]

func draw_slash():
	var n=trail.size()
	if n<2: return
	var grade=arcade.RESULT_COLORS[arcade.current_grade()]
	var boost=1.0+.7*combo_time/.47
	var points=[]
	var widths=[]
	for i in n:
		var along=float(i)/(n-1)
		points.append(trail[i][0])
		widths.append(SLASH_WIDTH*boost*(trail[i][1]/.16)*(.15+.85*along))
	for layer in SLASH_LAYERS:
		var color=Color(grade.lerp(arcade.MILK,layer[2]),layer[1])
		for i in range(1,n):
			var a=points[i-1]
			var b=points[i]
			if a.distance_squared_to(b)<.25: continue
			var side=(b-a).orthogonal().normalized()
			var wa=widths[i-1]*layer[0]*.5
			var wb=widths[i]*layer[0]*.5
			arcade.shape([a+side*wa,b+side*wb,b-side*wb,a-side*wa],color)
			# Opaque layers round off their joints; the soft glow would double up.
			if layer[1]>=.9: arcade.disk(b.x,b.y,wb,color)
	var head=points[-1]
	arcade.disk(head.x,head.y,widths[-1]*.9,Color(arcade.MILK,.35*boost))

func draw():
	for o in items:
		if o[2]<0:
			arcade.icon("miss",o[0].x,o[0].y,1.08,arcade.CORAL)
	draw_slash()
	if combo>0 and combo_time>0:
		var size=roundi(55+arcade.fx.pop*56)
		var label="×%d"%combo
		arcade.text_at(label,360,300,size,arcade.INK)
		arcade.text_at(label,360,296,size,arcade.MILK)
