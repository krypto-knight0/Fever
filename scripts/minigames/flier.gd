extends "res://scripts/minigames/minigame.gd"

# Flap through the gaps between arrow volleys and pine-topped bluffs.
const GOALS=[4,8,12]
const LIMIT=13.1
const FINISH_LENGTH=.74
const REWARD="score"
const FINISH_CUE="wing"
const GOAL="Fly through the gaps"
const CUE="Tap to flap your wings"
const PC_CUE="W or Space to flap"
const SCENE=preload("res://scripts/minigames/flier_scene.gd")
const FLIGHT_SPEED=346.0
const GRAVITY=2200.0
const FLAP_SPEED=600.0
const FALL_LIMIT=1040.0
const FLIER_X=157.0
# At the rider's depth, one playfield pixel is one hundredth of a world unit.
const FLIGHT_DISTANCE=1600.0
const FLIGHT_PLANE=332.0
const FLIGHT_SLOPE=1.35
const GATE_HALF=76.0
const VOLLEY_START=FLIER_X+211.0
const VOLLEY_READY=FLIER_X+60.0
const FAN_ORIGIN=Vector2(720,726)
const VOLLEY_RATE=2.85
var y=640.0
var vy=0.0
var flight_scroll=0.0
var finish_y=0.0

func prepare():
	make_gates()

func make_gates():
	var rng=arcade.rng
	var h=rng.randi_range(530,740)
	var dive=rng.randi_range(1,4)
	for i in GOALS.back():
		var extra=maxi(0,i-GOALS[1]+1)
		var gap=292.0+arcade.skill*6.0-i*8-extra*18
		if i==dive-1: h=rng.randi_range(500,610)
		elif i==dive: h+=rng.randi_range(270,335)
		elif i==dive+1: h-=rng.randi_range(260,310)
		elif i>0:
			var step=rng.randi_range(86,218 if extra else 272)
			if h+step>985 or (h-step>=398 and rng.randf()<.5): step=-step
			# At high speed leave enough time to fall after a late flap.
			h+=mini(step,170) if extra else step
		items.append([552.0+i*360,h,gap,false])

func pace():
	return tiered_pace()

# A shallow opening lift gives the player time to read the first gap.
func on_entry_finished():
	vy=-335

func score_fx(p):
	var fx=arcade.fx
	fx.burst(p-Vector2(37,0),fx.WHITE,10,.61,"shard",Vector2(-265,0))
	fx.wave(p,arcade.ELEMENT[arcade.player.e].lightened(.63),86,.24,5)

func track_wake(dt):
	var history=arcade.fx.history
	for pt in history: pt[0].x-=dt*(462+58*arcade.current_grade())
	if dt>0: history.append([flier_position()+Vector2(-21,10),0.0])

func update(dt,step):
	var fx=arcade.fx
	var previous_vy=vy
	vy=minf(FALL_LIMIT,vy+step*GRAVITY)
	y+=(previous_vy+vy)*.5*step
	track_wake(dt)
	var distance=step*FLIGHT_SPEED
	flight_scroll+=distance/FLIGHT_SPEED
	for o in items:
		o[0]-=distance
		if o[0]< -145: continue
		var volley=volley_x(o[0])
		if o[0]<=VOLLEY_START and o[0]+distance>VOLLEY_START:
			arcade.cue.emit("release",1.27)
		var above=volley<FLIER_X+GATE_HALF and volley+distance*VOLLEY_RATE>FLIER_X-GATE_HALF and y<o[1]-o[2]*.5+30
		# Test the rider against the projected taper of the fixed-size pine.
		var tip=course_screen(Vector2(o[0],o[1]+o[2]*.5))
		var scale_at_gate=FLIGHT_DISTANCE/(FLIGHT_DISTANCE+course_depth(o[0]))
		var dx=maxf(0,absf(tip.x-FLIER_X)-24)/scale_at_gate
		var slope=dx*1.42+maxf(0,dx-81)*2.15
		var below=dx<132 and y>tip.y-30+slope*scale_at_gate
		if above or below:
			fx.obstacle_hit(Vector2(157,y))
			arcade.sound.emit("impact")
			arcade.stop()
			return
		if o[0]<FLIER_X-GATE_HALF and not o[3]:
			o[3]=true
			arcade.award(Vector2(157,y))
	if y<185 or y>1240:
		fx.obstacle_hit(Vector2(157,y))
		arcade.sound.emit("impact")
		arcade.stop()

func on_stop():
	finish_y=y
	items=items.filter(func(o):return o[0]<=VOLLEY_START)

func advance_finish(dt):
	arcade.t+=dt
	flight_scroll+=dt*1.65
	for o in items: o[0]-=dt*950
	track_wake(dt)

func flier_position():
	if arcade.result<0: return Vector2(FLIER_X,y)
	var u=arcade.finish_progress()
	var start=Vector2(FLIER_X,finish_y)
	var peak=minf(finish_y-75,595)
	return start.bezier_interpolate(Vector2(205,peak),Vector2(295,peak-92),Vector2(416,1001),u)

func volley_x(tree_x):
	return FLIER_X+(tree_x-FLIER_X)*VOLLEY_RATE

func volley_position(tree_x,goal_y,spread=0.0):
	if tree_x<=VOLLEY_READY:
		return Vector2(volley_x(tree_x),goal_y)
	var u=clampf((VOLLEY_START-tree_x)/(VOLLEY_START-VOLLEY_READY),0,1)
	var end=Vector2(volley_x(VOLLEY_READY),goal_y)
	var rise=lerpf(FAN_ORIGIN.y,goal_y,.74)-48
	return FAN_ORIGIN.bezier_interpolate(Vector2(479+225*spread,rise),end+Vector2(126+65*spread,0),end,u)

func flap():
	vy=-FLAP_SPEED
	arcade.fx.action=.18
	if scene: scene.flapped()
	arcade.fx.burst(Vector2(120,y+33),arcade.MILK,6,.48,"shard",Vector2(-188,86))
	arcade.cue.emit("wing",.98+.009*arcade.score)

func press_at(_p):
	flap()

func accepts_key(key):
	return key in [KEY_SPACE,KEY_W]

func key_pressed(_key,_dir):
	flap()

func course_depth(x):
	return (x-FLIER_X)*FLIGHT_SLOPE

func course_screen(p):
	var center=Vector2(360,700)
	return center+(p-center)*FLIGHT_DISTANCE/(FLIGHT_DISTANCE+course_depth(p.x))

func draw_behind():
	if not arcade.started or arcade.result>=0: return
	var fx=arcade.fx
	var strength=.60+clampf(fx.pop*3.5+fx.action*2.8+fx.promoted,0,1)*.4
	for i in 14:
		var q=fposmod(flight_scroll*2.8+i*.371,1)
		var a=Vector2(790-q*970,213+fposmod(i*213,1010))
		var b=a+Vector2(52+i%4*22,0)
		arcade.draw_line(a,b,Color(fx.WHITE,strength*.68*sin(q*PI)),2+i%4,true)

func draw():
	var next_gate=true
	for o in items:
		if o[3] or o[0]<=VOLLEY_READY: continue
		var upcoming=next_gate
		next_gate=false
		if o[0]>1100: continue
		var ceiling=o[1]-o[2]*.5
		var pulse=(.5-.5*cos(arcade.fx.clock*TAU*2.1)) if upcoming else 0.0
		var tint=Color("ff9c40").lerp(Color("ffdb80"),pulse) if upcoming else Color("eadfc3")
		var scale_at_gate=FLIGHT_DISTANCE/(FLIGHT_DISTANCE+course_depth(o[0]))
		var mark_size=(1.0+.26*pulse)*scale_at_gate
		for i in 4:
			var point=course_screen(Vector2(o[0]+(i-1.5)*26,ceiling))
			# The dot touches the lower edge of the future arrow fan.
			var top=point-Vector2(0,20*mark_size)
			var end=point-Vector2(0,8*mark_size)
			arcade.draw_line(top,end,arcade.INK,8.5*mark_size,true)
			arcade.draw_line(top,end,tint,4.8*mark_size,true)
			arcade.draw_circle(point,4.5*mark_size,arcade.INK,true,-1,true)
			arcade.draw_circle(point,2.8*mark_size,tint,true,-1,true)
