extends "res://scripts/minigames/minigame.gd"

# Flap through the gaps between arrow volleys and pine-topped bluffs.
const GOALS=[4,8,12]
const LIMIT=13.1
const FINISH_LENGTH=.74
const REWARD="score"
const FINISH_CUE="wing"
const GOAL="Fly through the gaps"
const CUE="Tap to flap your wings"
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
# How high the arrows arc over the straight way, in pixels.
const VOLLEY_ARC=80.0
# Endless Practice: gates keep coming, each a little narrower, down to this gap.
const GATE_SPACING=360.0
const ENDLESS_GAP=[132.0,1.6,124.0]
# Faster past a Crit, to this many times the Crit's pace.
const ENDLESS_PACE=[.07,1.25]
var y=640.0
var vy=0.0
var flight_scroll=0.0
var finish_y=0.0
# The last gate's height, and how many gates there have been, for laying more.
var gate_h=0
var gates_made=0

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
		items.append([552.0+i*GATE_SPACING,h,gap,false])
	gate_h=h
	gates_made=GOALS.back()

# One more gate past the last, as the fast gates are laid: no dives, steps the flier
# can fall in time, and a gap that narrows to a floor.
func add_gate():
	var rng=arcade.rng
	var step=rng.randi_range(86,218)
	if gate_h+step>985 or (gate_h-step>=398 and rng.randf()<.5): step=-step
	gate_h+=mini(step,170)
	var gap=maxf(ENDLESS_GAP[2],ENDLESS_GAP[0]-(gates_made-GOALS.back()+1)*ENDLESS_GAP[1])+arcade.skill*6.0
	items.append([items.back()[0]+GATE_SPACING,gate_h,gap,false])
	gates_made+=1

# Always gates far enough ahead to fill the screen, and none long gone.
func keep_gates_coming():
	while items.back()[0]<1600.0: add_gate()
	while items.size()>2 and items[0][0]< -400.0: items.pop_front()

func pace():
	if endless() and arcade.score>=GOALS[1]:
		return 1.6*minf(1.0+ENDLESS_PACE[0]*beyond(),ENDLESS_PACE[1])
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
	if endless(): keep_gates_coming()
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

# Real arrows: they fan out from one spot as they climb, tip over, and come down across
# the gate, reaching `goal_y` just as they meet the flier. Then they fall on past.
func volley_position(tree_x,goal_y,spread=0.0):
	var u=maxf(0.0,(VOLLEY_START-tree_x)/(VOLLEY_START-FLIER_X))
	var x=lerpf(FAN_ORIGIN.x,FLIER_X,u) if u<1 else volley_x(tree_x)
	var climb=1.0-pow(1.0-minf(u,1.0),3)
	var arc=VOLLEY_ARC*(1.0+.2*spread)*4.0*u*(1.0-u)
	return Vector2(x,lerpf(FAN_ORIGIN.y,goal_y,climb)-arc)

func flap():
	vy=-FLAP_SPEED
	arcade.fx.action=.18
	if scene: scene.flapped()
	arcade.cue.emit("wing",.98+.009*arcade.score)

func press_at(_p):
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
