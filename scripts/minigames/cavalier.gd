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
const SpeedLines=preload("res://scripts/minigames/speed_lines.gd")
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
# Barrels passed blow up once the rider is this far clear of them.
const BLAST_PAST=1.3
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
	var first=rng.randi_range(0,1)
	for section in 3:
		var moves=["jump","duck"] if section==1 else ["jump" if section==first*2 else "duck"]
		lay_section(moves,section==0,1.0 if section==2 else .55)

# The lane that is clear in the last row laid, and when the next row arrives.
var safe=1
var rows_laid=0
var next_row=ROW_START

# Four rows: `moves` among them, and the rest crates and barrels across the lanes.
# `blocked` is the chance that a row closes two lanes, or 1.0 to always.
func lay_section(moves,opening,blocked,interval=ROW_INTERVAL):
	var rng=arcade.rng
	var slots=[0,1,2,3]
	if opening: slots.erase(0)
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
			if rows_laid>0 and (blocked>=1.0 or rng.randf()<blocked):
				row.append(3-row[0]-safe)
		items.append([next_row,row])
		rows_laid+=1
		next_row+=interval

# --- Endless Practice ---------------------------------------------------------------
# The road never runs out: a new phrase is laid ahead whenever few rows are left. The
# only end is riding into something. Past a Crit, the rows close up and more of them
# block two lanes, to a floor, while tiered_pace() speeds the whole ride up.
const ENDLESS_AHEAD=8
const DENSEST=.88
const FASTEST=1.25

# From 0 at a Crit to 1 at five times its score, where the ride stops getting harder.
func hardness():
	return clampf(beyond()/4.0,0,1)

func extend_course():
	while items.size()<ENDLESS_AHEAD:
		var hard=hardness()
		var rng=arcade.rng
		var moves=[["jump"],["duck"],["jump","duck"],["duck","jump"]][rng.randi()%(2 if rng.randf()>.35+.4*hard else 4)]
		lay_section(moves,false,lerpf(.55,.9,hard),ROW_INTERVAL*lerpf(1.0,DENSEST,hard))

func pace():
	# Past a Crit, an endless ride speeds up more gently than the shared ramp, as its
	# rows close up too.
	if endless() and arcade.normal_reached(): return BASE_PACE*1.6*lerpf(1.0,FASTEST,hardness())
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
		passed_row=o
		passed_at=fx.clock
		crashed=blocked
		if blocked:
			arcade.sound.emit("impact")
			fx.obstacle_hit(Vector2(360+(lane-1)*202,1030))
			fx.quake(CRASH_SHAKE)
			combo=0
			arcade.stop()
		else:
			arcade.award(Vector2(360+(lane-1)*202,1040))
			combo+=1
	if endless():
		if arcade.result<0: extend_course()
	elif not items:
		arcade.stop()

func on_stop():
	finish_lane=lane_x

func advance_finish(dt):
	arcade.t+=dt
	pose_left=maxf(0,pose_left-dt)
	lane_x=lerpf(finish_lane,1.0,smoothstep(0.0,.75,arcade.finish_progress()))

# How far up the road the rider has charged, in world units, as the round ends.
# Barrels blow up just behind the rider, or at once if ridden into.
func blast_due():
	return crashed or (arcade.t-passed_row[0])*SPEED>=BLAST_PAST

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
	SpeedLines.draw(arcade,view,arcade.t,.85 if arcade.normal_reached() else .6,LANE*1.75,0.0,land_height)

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