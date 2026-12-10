extends "res://scripts/minigames/minigame.gd"

# Charge down a road, steering around crates and jumping or ducking the rest.
const GOALS=[4,8,12]
const LIMIT=11.3
const FINISH_LENGTH=.74
const REWARD="score"
const FINISH_CUE="hoof"
const GOAL="Ride past every obstacle"
const CUE="Swipe to steer, jump or duck"
const PC_CUE="A/D steer  ·  W or Space jump  ·  S duck"
const SCENE=preload("res://scripts/minigames/cavalier_scene.gd")
const ROW_START=1.85
const ROW_INTERVAL=.84
const CREST_DROP=46.0
const FAR_LIMIT=-.24
const LANE_WIDTH=Vector2(47,202)
const ROAD_HORIZON=442.0
const ROAD_RUN=608.0
const APPROACH=2.6
const BASE_PACE=1.08
const ROAD_FADE_TIME=.32
var lane=1
var lane_x=1.0
var pose=0
var pose_left=0.0
var jumps=0
var passed_row=[]
var passed_at=0.0
var finish_lane=1.0

func prepare():
	make_course()

func make_course():
	var rng=arcade.rng
	# Each four-row phrase mixes lane changes with a jump or duck.
	var safe=1
	var first=rng.randi_range(0,1)
	for section in 3:
		var moves=["jump","duck"] if section==1 else ["jump" if section==first*2 else "duck"]
		var slots=[0,1,2,3]
		if section==0: slots.erase(0)
		if items and not (items.back()[1] is Array): slots.erase(0)
		var special={}
		for move in moves:
			var idx=rng.randi_range(0,slots.size()-1)
			special[slots.pop_at(idx)]=move
		for j in 4:
			var row=special.get(j)
			if row==null:
				# A safe route never demands two lane changes in one interval.
				var old=safe
				safe=1 if old!=1 else 2*rng.randi_range(0,1)
				row=[old if rng.randf()<.70 else 3-old-safe]
				if items.size()>0 and (section==2 or rng.randf()<.55):
					row.append(3-row[0]-safe)
			items.append([ROW_START+items.size()*ROW_INTERVAL,row])

func pace():
	return tiered_pace(BASE_PACE)

func score_fx(p):
	var fx=arcade.fx
	fx.burst(p+Vector2(0,53),fx.GOLD,12,.9,"shard",Vector2(0,95))
	fx.wave(p+Vector2(0,37),fx.WHITE,99,.28,7)

func update(_dt,step):
	var fx=arcade.fx
	lane_x=lerpf(lane_x,float(lane),1.0-exp(-step*17))
	pose_left=maxf(0,pose_left-step)
	if pose_left<=0:
		if pose==1:
			fx.burst(Vector2(360+(lane_x-1)*202,1110),arcade.MILK,11,.61,"dust")
			arcade.cue.emit("hoof",.82)
		pose=0
	if items and arcade.t>=items[0][0]:
		var o=items.pop_front()
		var obstacle=o[1]
		var blocked=lane in obstacle if obstacle is Array else pose!=(1 if obstacle=="jump" else -1)
		if blocked:
			arcade.sound.emit("impact")
			fx.obstacle_hit(Vector2(360+(lane-1)*202,1030))
			combo=0
			arcade.stop()
		else:
			passed_row=o
			passed_at=fx.clock
			arcade.award(Vector2(360+(lane-1)*202,1040))
			combo+=1
	if not items:
		arcade.stop()

func on_stop():
	finish_lane=lane_x

func advance_finish(dt):
	arcade.t+=dt
	pose_left=maxf(0,pose_left-dt)
	lane_x=lerpf(finish_lane,1.0,smoothstep(0.0,.75,arcade.finish_progress()))

func charge_y():
	return 1113.0-160.0*smoothstep(.08,1.0,arcade.finish_progress())

# q is zero at the crest and one at the rider. Negative q is the far
# slope, where the road occludes everything below the skyline.
func road_depth(q):
	return .5*q*(1.0+q)

func road_surface(q,x=360.0):
	var drop=CREST_DROP*pow((x-360.0)/360.0,2)
	if q<0: return ROAD_HORIZON+drop+q*q*2400.0
	return ROAD_HORIZON+drop+(ROAD_RUN-drop)*q*q

func road_width(depth):
	return lerpf(LANE_WIDTH.x,LANE_WIDTH.y,depth)

func gesture(pos):
	var d=pos-arcade.press
	if arcade.swiped or d.length()<43:
		return
	arcade.swiped=true
	if absf(d.x)>absf(d.y):
		lane=clampi(lane+signi(int(d.x)),0,2)
	else:
		pose=1 if d.y<0 else -1
		pose_left=.57+arcade.skill*.028
		jumps+=1
	arcade.fx.action=.24
	arcade.fx.burst(Vector2(360+(lane_x-1)*202,1093),Color("ffe3ad"),9,.52,"dust",Vector2(0,70))
	arcade.cue.emit("hoof",1.15 if pose==1 else (.82 if pose==-1 else 1.0))
	arcade.press=pos

func release_at(p):
	gesture(p)

func drag_to(p):
	gesture(p)

func key_pressed(key,dir):
	arcade.swiped=false
	arcade.press=Vector2.ZERO
	gesture((Vector2.UP if key==KEY_SPACE else dir)*60)

func draw_behind():
	if not arcade.started or arcade.result>=0: return
	# Radiate from the crest, leaving the central lanes unobstructed.
	var origin=Vector2(360,ROAD_HORIZON)
	for i in 24:
		var phase=fposmod(arcade.t*(1.72+.19*(i%3))+i*.391,1)
		var edge=Vector2(-86 if i%2 else 806,358+fposmod(i*311,1190))
		var ray=edge-origin
		var end=origin+ray*(.52+.54*phase*phase)
		var width=1.4+2.8*phase
		var side=ray.normalized().orthogonal()*width
		arcade.shape([end-side,end+side,end-ray*(.09+.13*phase)],Color(arcade.fx.WHITE,sin(phase*PI)*(.72 if arcade.normal_reached() else .46)))

func draw():
	for o in items:
		var q=1-(o[0]-arcade.t)/APPROACH
		if q<0 or o[1] is Array: continue
		var depth=road_depth(q)
		var s=.35+depth*.65
		var d=1 if o[1]=="duck" else -1
		var h=road_surface(q)-(159 if d==1 else 49)*s
		var x=360
		arcade.disk(x,h,38*s,arcade.INK)
		arcade.disk(x,h,33*s,Color("298acc") if d==1 else arcade.CORAL)
		arcade.stroke([Vector2(x-16*s,h-7*d*s),Vector2(x,h+10*d*s),Vector2(x+16*s,h-7*d*s)],arcade.MILK,7*s)
