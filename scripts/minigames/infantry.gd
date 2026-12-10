extends "res://scripts/minigames/minigame.gd"

# Swipe through rising shields in one stroke, and stay clear of the saws.
const GOALS=[6,12,20]
const LIMIT=9.0
const FINISH_LENGTH=.72
const REWARD="slice"
const FINISH_CUE="slice"
const GOAL="Break the shields and avoid the saws"
const CUE="Swipe through several at once"
const PC_CUE="WASD move  ·  Space per swipe"
const SCENE=preload("res://scripts/minigames/infantry_scene.gd")
const SHIELD_COLORS=[Color("f5b550"),Color("90c4dc"),Color("ffc969")]
const SWIPE_TIME=.36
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
var cursor=Vector2(360,650)

func prepare():
	for i in range(wave_sizes.size()-1,0,-1):
		var j=arcade.rng.randi_range(0,i)
		var count=wave_sizes[i]
		wave_sizes[i]=wave_sizes[j]
		wave_sizes[j]=count
	spawn_slice()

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

func draw_flourish(canvas,u):
	# The close-up shows the lead-in. Only Practice completes the arc here.
	var sweep=smoothstep(.22,.78,u) if arcade.practice else .46*smoothstep(.28,.69,u)
	if sweep<=.01: return
	var color=canvas.ELEMENT[arcade.player.e]
	var arc=PackedVector2Array()
	for i in 19:
		var along=lerpf(maxf(0,sweep-.55),sweep,i/18.0)
		arc.append(Vector2(321,1238).bezier_interpolate(Vector2(322,930),Vector2(438,742),Vector2(656,820),along))
	canvas.draw_polyline(arc,Color(color,.33),55,true)
	canvas.draw_polyline(arc,color.lightened(.24),24,true)
	canvas.draw_polyline(arc,canvas.MILK,9,true)
	canvas.icon("star",arc[-1].x,arc[-1].y,1.42,canvas.MILK)

func press_at(p):
	begin_swipe(p)

func release_at(p):
	slice(arcade.pointer,p)
	swipe_left=0

func drag_to(p):
	slice(arcade.pointer,p)

func keyboard_slice():
	var left=cursor-Vector2(91,-19)
	var right=cursor+Vector2(91,-19)
	begin_swipe(left)
	slice(left,right)
	swipe_axis=Vector2.ZERO

func key_pressed(key,_dir):
	if key==KEY_SPACE:
		keyboard_slice()

func key_released(key):
	if arcade.keyboard and key==KEY_SPACE: swipe_left=0

func keyboard_tick(axis,dt):
	var old=cursor
	cursor=(cursor+axis*1130*dt).clamp(Vector2(12,167),Vector2(708,1365))
	if arcade.keys.has(KEY_SPACE) and old!=cursor:
		slice(old,cursor)

func focus_lost():
	arcade.down=false
	swipe_left=0

func draw():
	for o in items:
		if o[2]<0:
			arcade.icon("miss",o[0].x,o[0].y,1.08,arcade.CORAL)
	for i in range(1,trail.size()):
		var points=[trail[i-1][0],trail[i][0]]
		arcade.stroke(points,Color(arcade.RESULT_COLORS[arcade.current_grade()],.78),trail[i][1]*145)
		arcade.stroke(points,arcade.MILK,trail[i][1]*71)
	if combo>0 and combo_time>0:
		var size=roundi(55+arcade.fx.pop*56)
		var label="×%d"%combo
		arcade.text_at(label,360,300,size,arcade.INK)
		arcade.text_at(label,360,296,size,arcade.MILK)
	if arcade.keyboard:
		var line=[cursor-Vector2(91,-19),cursor+Vector2(91,-19)]
		arcade.stroke(line,arcade.INK,13)
		arcade.stroke(line,arcade.GOLD if swipe_left>0 else arcade.MILK,7)
		arcade.draw_arc(cursor,21,0,TAU,28,arcade.INK,5,true)
		arcade.draw_arc(cursor,21,0,TAU,28,arcade.MILK,2,true)
