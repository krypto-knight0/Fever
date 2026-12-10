extends "res://scripts/minigames/minigame.gd"

# Charge down a road, steering around crates and jumping or ducking the rest.
const GOALS=[4,8,12]
const LIMIT=11.3
const FINISH_LENGTH=.74
const REWARD="score"
const FINISH_CUE="hoof"
const GOAL="Ride past every obstacle"
const CUE="Swipe to steer, jump or duck"
const SCENE=preload("res://scripts/minigames/cavalier_scene.gd")
const View=preload("res://scripts/minigames/archery_view.gd")
const CANVAS_CENTER=Vector2(360,700)
const ROW_START=1.85
const ROW_INTERVAL=.84
# Rows come over the crest at q = 0 and reach the rider at q = 1. Past the crest,
# down to this q, a row is still on the far slope, hidden by the hill.
const FAR_LIMIT=-.24
const APPROACH=2.6
# The road is a real 3D road down -z from the rider, seen from high behind. Rows
# travel toward the rider at this many world units for each second of round time.
const EYE=Vector3(0,6.7,7.0)
const LENS=700.0
const HORIZON=430.0
const SPEED=9.0
const LANE=2.0
const SPEED_LINES=26
# The road climbs to a crest, then falls steeply into a valley beyond it.
const CREST_HEIGHT=4.0
const FALL=.09
const VALLEY=-10.0
# How far the rider charges up the road at the end.
const CHARGE=4.0
const BASE_PACE=1.08
const ROAD_FADE_TIME=.32
# Screen shake for landing a jump, for barrels blowing up beside the rider, and
# for riding into anything.
const LANDING_SHAKE=.45
const BLAST_SHAKE=.75
const CRASH_SHAKE=1.0
# The duck badge floats over the awning, which stands this high.
const AWNING_TOP=3.35
const DUCK_BADGE=3.85
var lane=1
var crashed=false
var lane_x=1.0
var pose=0
var pose_left=0.0
var jumps=0
var passed_row=[]
var passed_at=0.0
var finish_lane=1.0
var view=View.new(EYE,LENS,HORIZON)
var follow_zoom=1.0
var follow_center=CANVAS_CENTER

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
			fx.quake(LANDING_SHAKE)
		pose=0
	if items and arcade.t>=items[0][0]:
		var o=items.pop_front()
		var obstacle=o[1]
		var blocked=lane in obstacle if obstacle is Array else pose!=(1 if obstacle=="jump" else -1)
		# Barrels blow up as the rider passes them, or rides into them.
		passed_row=o
		passed_at=fx.clock
		crashed=blocked
		if obstacle is Array and not blocked and has_barrel(o): fx.quake(BLAST_SHAKE)
		if blocked:
			arcade.sound.emit("impact")
			fx.obstacle_hit(Vector2(360+(lane-1)*202,1030))
			fx.quake(CRASH_SHAKE)
			combo=0
			arcade.stop()
		else:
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

# How far up the road the rider has charged, in world units, as the round ends.
# Barrels and crates take turns along the road. Only barrels blow up.
static func barrel_at(row,lane):
	return (lane+int(row[0]*10.0))%2==0

static func has_barrel(row):
	return row[1].any(func(lane):return barrel_at(row,lane))

func rider_ahead():
	return CHARGE*smoothstep(.08,1.0,arcade.finish_progress())

# --- The road -------------------------------------------------------------------

# How far ahead of the rider a row is, in world units. q is zero at the crest and
# one at the rider.
static func ahead_of(q):
	return (1.0-q)*APPROACH*SPEED

# The land's height this far ahead of the rider. Behind the rider it's level.
static func land_height(ahead):
	var crest=APPROACH*SPEED
	if ahead<=crest: return CREST_HEIGHT*smoothstep(0.0,crest,ahead)
	var past=ahead-crest
	var drop=CREST_HEIGHT-FALL*past*past
	# Eases onto the valley floor, keeping the slope where they meet.
	if drop>VALLEY+3.0: return drop
	return VALLEY+3.0*exp((drop-VALLEY-3.0)/3.0)

# A point on the road at q, this far across it in world units.
static func road_point(q,across=0.0):
	var ahead=ahead_of(q)
	return Vector3(across,land_height(ahead),-ahead)

# The road's height on screen at q. It is flat across, so x doesn't matter.
func road_surface(q,_x=360.0):
	return view.project(road_point(q)).y

# One lane's width on screen at q.
func road_width(q):
	return LANE*view.pixels(view.depth(road_point(q)))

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

func draw_behind():
	if not arcade.started or arcade.result>=0: return
	# Wind rushing back past the rider along the road, the way the rider runs:
	# each streak is a line in the world, parallel to the road, at its own height
	# and distance to the side, clear of the lanes.
	var strength=.85 if arcade.normal_reached() else .6
	for i in SPEED_LINES:
		var side=-1.0 if i%2 else 1.0
		var x=side*(LANE*1.75+fposmod(i*.618,1.0)*2.6)
		var y=.3+fposmod(i*.377+.2,1.0)*2.9
		var phase=fposmod(arcade.t*(1.1+.17*(i%3))+i*.391,1)
		# The streak's near end runs from far up the road to just behind the rider.
		var near_z=lerpf(-22.0,3.5,phase)
		var far_z=near_z-(1.6+3.2*phase)
		var near=Vector3(x,y+land_height(-near_z),near_z)
		var far=Vector3(x,y+land_height(-far_z),far_z)
		var a=view.project(near)
		var b=view.project(far)
		var width=.075*view.pixels(view.depth(near))
		var across=(a-b).normalized().orthogonal()*width
		arcade.shape([a-across,a+across,b],Color(arcade.fx.WHITE,sin(phase*PI)*strength))

func draw():
	for o in items:
		var q=1-(o[0]-arcade.t)/APPROACH
		if q<0 or o[1] is Array: continue
		# A badge over the row: up to jump, down to duck.
		var d=1 if o[1]=="duck" else -1
		var at=road_point(q)
		var s=view.pixels(view.depth(at))/100.0
		var mark=view.project(at+Vector3.UP*(DUCK_BADGE if d==1 else 1.3))
		var x=mark.x
		var h=mark.y
		arcade.disk(x,h,38*s,arcade.INK)
		arcade.disk(x,h,33*s,Color("298acc") if d==1 else arcade.CORAL)
		arcade.stroke([Vector2(x-16*s,h-7*d*s),Vector2(x,h+10*d*s),Vector2(x+16*s,h-7*d*s)],arcade.MILK,7*s)