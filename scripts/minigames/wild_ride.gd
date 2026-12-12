extends "res://scripts/minigames/minigame.gd"

# Race through a wood to the enemy, steering freely. Trails fork and rejoin, laid out
# afresh each round, and any of them leads to the far side. The horse gathers speed
# on a trail, loses it in the grass, and loses most of it running into anything.
#
# Only the time taken counts. The round ends when the rider reaches the far side,
# however long that takes, and the grade is how soon. A clean ride has half a second
# to spare for a Crit, and one crash costs more than that.
const CRIT_TIME=12.0
const HIT_TIME=13.8
const GLANCE_TIME=16.6
# The shell's thresholds. Nothing here scores points.
const GOALS=[1,2,3]
const LIMIT=CRIT_TIME
const FINISH_LENGTH=.74
# Each stretch covered is a beat of the gallop.
const STRETCH=13.6
const REWARD="hoof"
const FINISH_CUE="hoof"
const GOAL="Race through the woods"
const CUE="Drag side to side or tilt to steer"
const SCENE=preload("res://scripts/minigames/wild_ride_scene.gd")
const View=preload("res://scripts/minigames/archery_view.gd")
const SpeedLines=preload("res://scripts/minigames/speed_lines.gd")
const Settings=preload("res://scripts/settings.gd")
const CANVAS_CENTER=Vector2(360,700)
# The wood is flat. The camera rides high behind, so the forks ahead show clearly.
# As in the first cavalry game, the rider stays at z = 0 and the land slides past.
const EYE=Vector3(0,8.6,8.2)
const LENS=700.0
const HORIZON=340.0
const CAMERA_FOLLOW=6.5
# The land's height, for the scenery behind. This wood is level.
const VALLEY=0.0
const LANE=2.0

# --- Speed, in world units a second ---
const SPEED=9.0
const TOP_SPEED=17.5
const GRASS_SPEED=6.0
const GATHER=.95
# The horse leans toward a little over its top speed, so that it truly gets there.
const REACH_FOR=1.06
const DRAG=2.2
# The share of the speed kept after running into something.
const CRASH_KEEPS=.2
const STUMBLE=.55

# --- Steering ---
const STEER_SPEED=11.5
const STEER_RESPONSE=9.0
# How far a finger drags for a full turn, and the least of it there's room for when
# the drag starts near the screen's edge.
const STICK_RADIUS=200.0
const STICK_LEAST=90.0
const STICK_MARGIN=22.0
const STICK_DEAD=.03
const STICK_CURVE=1.4
# Evens out a finger's small jumps. The tilt has its own smoothness.
const STICK_SMOOTH=15.0
const TILT_RANGE=.35
const TILT_SLACK=.04
const EDGE=15.0

# --- The course ---
const COURSE=14*STRETCH
# Trails run between rows of junctions, this far apart.
const LEG=24.0
const LEGS=12
const FIRST_FORK=1
const LAST_MERGE=8
const MOST_TRAILS=5
const SPREAD=7.4
# The whole wood's trails swing from side to side by this much each leg, so riding
# straight ahead soon leaves them. Less where a lone trail fans right out.
const SWING=[2.8,4.6]
const FAN_SWING=1.6
const MEANDER=4.2
# The furthest a trail goes across the wood in one leg, where there's a choice.
const STEEPEST=9.2
# Half the width of a trail, and of the rider.
const TRAIL_WIDE=2.15
const TRAIL_NARROW=1.75
# Every trail is this wide where it meets the others, so the edges join up.
const TRAIL_JOIN=1.95
const RIDER=.42
# How far the horse's chest is ahead of where the rider is.
const CHEST=.7
# Things in the way. Each is [kind, across, along, radius, turn, broken].
const TREE=0
const ROCK=1
const CRATE=2
const BARREL=3
const RADII=[.5,.85,.68,.62]
# The room always left beside something standing on a trail.
const GAP=1.8
# How often each place along a trail has something standing in it: in the middle of
# the wood, and out at its sides.
const PLACES=[.2,.5,.8]
const CROWDED=[.85,.5]
# Things in the way are at least this far apart along the ride, or across it.
const APART=Vector2(6.2,5.6)
# How often a leg's middle trail is walled off, and another trail besides.
const WALLED=[.85,.4]
const WALL_STEP=1.3
const PLANT_STEP=3.0
const PLANT_FROM=-9.0
const WOOD_EDGE=19.0
# Barrels this near blow up, once the rider is this far clear of them.
const BLAST_PAST=1.5
const BLAST_REACH=4.5
const BLAST_SHAKE=.6
const CRASH_SHAKE=1.0
# Where the enemy waits past the end of the course, and how close the charge ends.
const ENEMY_GAP=14.0
const MEET_GAP=5.4
const CHARGE=4.0

# --- Endless Practice ---
# The wood goes on forever, and the ride ends at the first thing run into. Every
# stretch covered scores. The wood is laid a leg at a time: once the rider is REBASE_AT
# along, the first leg is dropped and everything moves back a leg, so the ground's
# twelve legs of trails always reach well past the haze. `origin` is how far it has
# moved in all. With distance, the wood fills up and the horse gets faster, until RAMP.
const REBASE_AT=3*LEG
const DROP_BEHIND=30.0
const RAMP=2400.0
const HARD_WALLED=[.97,.75]
const HARD_CROWDED=[.97,.8]
const HARD_SPEED=1.22
var origin=0.0
var rebases=0
var rows_laid=0

var view=View.new(EYE,LENS,HORIZON)
var follow_zoom=1.0
var follow_center=CANVAS_CENTER
# Per row of junctions, where each is across the wood.
var junctions=[]
# Per leg, its trails: [from across, to across, half width midway].
var trails=[]
# Everything solid, in the order the rider reaches it, and the next to be reached.
var obstacles=[]
var next_obstacle=0
var traveled=0.0
var speed=SPEED
var x=0.0
var drift=0.0
var camera_x=0.0
var stumble=0.0
var crashes=0
var on_trail=true
# The last barrels passed, for the scene: [obstacle, rammed, when].
var blown=[]
# Barrels passed and about to go.
var lit=[]
var stick=0.0
# What the reins are doing about it.
var rein=0.0
var beats=0
var stick_origin=Vector2.ZERO
var stick_at=Vector2.ZERO
var neutral=Vector3.ZERO
var stop_distance=0.0
var stop_x=0.0
var meeting=Vector2.ZERO
var wind=0.0

func prepare():
	lay_trails()
	wall_trails()
	block_trails()
	plant_woods()
	block_straight_line()
	obstacles.sort_custom(func(a,b): return a[2]<b[2])
	meeting=Vector2(trail_near(COURSE+ENEMY_GAP,0.0),COURSE+ENEMY_GAP)
	# In endless play the enemy is never reached, until the ride ends.
	if endless(): meeting=Vector2(0,1e9)

# --- The trails ----------------------------------------------------------------

# The last row's trail count and where the wood's trails are centered, as rows are laid.
var last_count=1
var middle=0.0

func lay_trails():
	for row in LEGS+1:
		add_row(row)
		rows_laid+=1
	for leg in LEGS: link_leg(leg)

# A row of junctions. In endless play the trails fork and rejoin forever.
func add_row(row):
	var rng=arcade.rng
	var count=1
	if row>FIRST_FORK and (row<LAST_MERGE or endless()):
		# Never a single trail twice running, and most rows have three.
		count=[2,3,3][rng.randi()%3] if last_count==1 or rng.randf()<.88 else 1
		if row==FIRST_FORK+1: count=maxi(2,count)
	var spots=[]
	if row>0 and (row<=LAST_MERGE or endless()):
		var swing=rng.randf_range(0,FAN_SWING) if absi(count-last_count)==2 else rng.randf_range(SWING[0],SWING[1])
		var side=-1.0 if rng.randf()<.5 else 1.0
		if absf(middle+side*swing)>MEANDER: side=-signf(middle)
		middle=clampf(middle+side*swing,-MEANDER,MEANDER)
	last_count=count
	for i in count:
		spots.append(middle+(i-(count-1)*.5)*SPREAD+(rng.randf_range(-.5,.5) if count>1 else 0.0))
	junctions.append(spots)

# The trails of one leg, between its two rows of junctions.
func link_leg(leg):
	var rng=arcade.rng
	var from=junctions[leg]
	var to=junctions[leg+1]
	var paths=[]
	var i=0
	var j=0
	# Walks both rows together, so every junction joins on and no trails cross.
	while true:
		paths.append([from[i],to[j],rng.randf_range(TRAIL_NARROW,TRAIL_WIDE)])
		var more_i=i<from.size()-1
		var more_j=j<to.size()-1
		if not more_i and not more_j: break
		var steps=[]
		if more_i and more_j: steps=[[1,1],[1,0],[1,0],[0,1],[0,1]].filter(func(s): return absf(from[i+s[0]]-to[j+s[1]])<=STEEPEST)
		var step=steps[rng.randi()%steps.size()] if steps else [int(more_i),int(more_j)]
		i+=step[0]
		j+=step[1]
	trails.append(paths)

func leg_of(along):
	return clampi(floori(along/LEG),0,LEGS-1)

# Where a trail runs at this distance along the course.
static func trail_at(path,leg,along):
	return lerpf(path[0],path[1],smoothstep(0.0,1.0,along/LEG-leg))

static func half_width(path,leg,along):
	var u=clampf(along/LEG-leg,0,1)
	return lerpf(TRAIL_JOIN,path[2],4.0*u*(1.0-u))

# How far outside the nearest trail's edge a place is. Negative is on the trail.
func off_trail(across,along):
	var leg=leg_of(along)
	var u=clampf(along/LEG-leg,0,1)
	var best=INF
	for path in trails[leg]:
		var slope=(path[1]-path[0])*6.0*u*(1.0-u)/LEG
		best=minf(best,absf(across-trail_at(path,leg,along))/sqrt(1.0+slope*slope)-half_width(path,leg,along))
	return best

# The middle of the trail nearest to here.
func trail_near(along,across):
	var leg=leg_of(along)
	var best=INF
	for path in trails[leg]:
		var middle=trail_at(path,leg,along)
		if absf(middle-across)<absf(best-across): best=middle
	return best

# --- What's in the way -----------------------------------------------------------

# Closes whole trails with a stack of crates, the one up the middle most of all, so
# the way through keeps leading off to the sides. Every fork keeps an open way on.
func wall_trails():
	for leg in range(FIRST_FORK,LAST_MERGE if not endless() else LEGS): wall_leg(leg)

func wall_leg(leg):
	var rng=arcade.rng
	var paths=trails[leg].duplicate()
	var center=0.0
	for path in paths: center+=(path[0]+path[1])*.5/paths.size()
	paths.sort_custom(func(a,b): return absf(a[0]+a[1]-center*2)<absf(b[0]+b[1]-center*2))
	var open=trails[leg].duplicate()
	var hard=leg_ramp(leg)
	for k in WALLED.size():
		if rng.randf()>lerpf(WALLED[k],HARD_WALLED[k],hard): continue
		for path in paths:
			if not open.has(path) or not open.any(func(p): return p!=path and p[0]==path[0]): continue
			if raise_wall(leg,path):
				open.erase(path)
				break

# A wall across one trail, where it has drawn clear of the others.
func raise_wall(leg,path):
	var rng=arcade.rng
	var places=[]
	for i in 12:
		var along=(leg+lerpf(.28,.8,i/11.0))*LEG
		if along>COURSE-12.0 and not endless(): continue
		var half=half_width(path,leg,along)
		var at=trail_at(path,leg,along)
		if trails[leg].all(func(p): return p==path or absf(trail_at(p,leg,along)-at)>half+half_width(p,leg,along)+RADII[CRATE]*2): places.append(along)
	if places.is_empty(): return false
	var along=places[rng.randi()%places.size()]
	var at=trail_at(path,leg,along)
	var count=ceili((half_width(path,leg,along)*2+.5)/WALL_STEP)
	var powder=rng.randi()%count
	for i in count:
		var kind=BARREL if i==powder else CRATE
		obstacles.append([kind,at+(i-(count-1)*.5)*WALL_STEP,along+rng.randf_range(-.12,.12),RADII[kind],rng.randf_range(-.25,.25),false])
	return true

# Rocks, crates and barrels on one side of a trail and then the other, always with
# room to get by. There are fewer out to the sides of the wood.
func block_trails():
	for leg in range(1,LAST_MERGE if not endless() else LEGS): block_leg(leg)

func block_leg(leg):
	var rng=arcade.rng
	var hard=leg_ramp(leg)
	var crowded=[lerpf(CROWDED[0],HARD_CROWDED[0],hard),lerpf(CROWDED[1],HARD_CROWDED[1],hard)]
	for path in trails[leg]:
		var side=-1.0 if rng.randf()<.5 else 1.0
		for share in PLACES:
			side=-side
			var out=smoothstep(2.0,7.0,absf(trail_at(path,leg,(leg+share)*LEG)))
			if rng.randf()>lerpf(crowded[0],crowded[1],out): continue
			var along=(leg+share+rng.randf_range(-.05,.05))*LEG
			if along>COURSE-8.0 and not endless(): continue
			var kind=[ROCK,CRATE,BARREL,BARREL][rng.randi()%4]
			var across=trail_at(path,leg,along)+side*(GAP+RADII[kind]-half_width(path,leg,along)+rng.randf_range(0,.5))
			if way_past(leg,across,along,RADII[kind]):
				obstacles.append([kind,across,along,RADII[kind],rng.randf()*TAU,false])

# Now and then the trails would let a rider straight through the middle. Something
# stands in the way of that on every leg where there's room for it.
func block_straight_line():
	for leg in range(FIRST_FORK,LAST_MERGE if not endless() else LEGS): straight_leg(leg)

func straight_leg(leg):
	var rng=arcade.rng
	if obstacles.any(func(o): return leg_of(o[2])==leg and absf(o[1])<o[3]+RIDER): return
	for attempt in 14:
		var kind=CRATE if rng.randf()<.5 else BARREL
		var along=(leg+rng.randf_range(.1,.9))*LEG
		var across=rng.randf_range(-.8,.8)
		if (along<COURSE-8.0 or endless()) and off_trail(across,along)<0 and way_past(leg,across,along,RADII[kind]):
			obstacles.append([kind,across,along,RADII[kind],rng.randf()*TAU,false])
			break

# Whether every trail still has a gap past something here. Trails run together near
# a junction, so one thing can stand in two of them.
func way_past(leg,across,along,radius):
	for path in trails[leg]:
		var middle=trail_at(path,leg,along)
		var half=half_width(path,leg,along)
		if absf(across-middle)>=half+radius: continue
		var left=(across-radius)-(middle-half)
		var right=(middle+half)-(across+radius)
		if maxf(left,right)<GAP-.1: return false
	for other in obstacles:
		if other[0]!=TREE and absf(other[2]-along)<APART.x and absf(other[1]-across)<APART.y: return false
	return true

# Trees and rocks over everything that isn't trail, and thick at the wood's edges.
func plant_woods():
	plant_band(PLANT_FROM,LEGS*LEG)

func plant_band(from,to):
	var rng=arcade.rng
	var along=from
	while along<to:
		var across=-WOOD_EDGE
		while across<=WOOD_EDGE:
			var at=Vector2(across+rng.randf_range(-1.1,1.1),along+rng.randf_range(-1.1,1.1))
			var kind=ROCK if rng.randf()<.14 else TREE
			var thick=.96 if absf(across)>12.0 else .74
			across+=PLANT_STEP
			if rng.randf()>thick or off_trail(at.x,maxf(0,at.y))<RADII[kind]+.55: continue
			obstacles.append([kind,at.x,at.y,RADII[kind],rng.randf()*TAU,false])
		along+=PLANT_STEP

# --- Steering --------------------------------------------------------------------

# From -1, hard left, to 1, hard right.
func steer_axis():
	if arcade.down:
		var reach=absf(stick)
		if reach<=STICK_DEAD: return 0.0
		return signf(stick)*pow((reach-STICK_DEAD)/(1.0-STICK_DEAD),STICK_CURVE)
	if not tilting(): return 0.0
	return tilt_axis(read_gravity())

func tilting():
	return Settings.tilt_gain()>0

func cue_text():
	return CUE if tilting() else "Drag side to side to steer"

# Gravity in the phone's own axes, or zero on a device without the sensors.
func read_gravity():
	var gravity=Input.get_gravity()
	if gravity.length_squared()<1.0: gravity=Input.get_accelerometer()
	return gravity.normalized() if gravity.length_squared()>=1.0 else Vector3.ZERO

# Level is however the phone is held when the round starts, or when a finger that was
# steering lets go.
func tilt_axis(gravity):
	if gravity==Vector3.ZERO: return 0.0
	if neutral==Vector3.ZERO: neutral=gravity
	var roll=asin(clampf(gravity.x,-1,1))-asin(clampf(neutral.x,-1,1))
	return clampf(signf(roll)*maxf(0,absf(roll)-TILT_SLACK)/TILT_RANGE*Settings.tilt_gain(),-1,1)*Settings.tilt_way().x

func on_round_begin():
	take_level()

func take_level():
	neutral=read_gravity()

func press_at(p):
	stick_origin=p
	stick_at=p
	stick=0.0

# How far the slider runs to this side of its middle. It stays on the screen.
func stick_reach(side):
	return clampf((720.0-stick_origin.x if side>0 else stick_origin.x)-STICK_MARGIN,STICK_LEAST,STICK_RADIUS)

# The middle of the slider follows a finger that goes past the end, so turning back
# always answers at once.
func drag_to(p):
	stick_at=p
	stick_origin.x=clampf(stick_origin.x,p.x-stick_reach(1),p.x+stick_reach(-1))
	stick=clampf((p.x-stick_origin.x)/stick_reach(signf(p.x-stick_origin.x)),-1,1)

func release_at(_p):
	stick=0.0
	take_level()

func focus_lost():
	if arcade.down: take_level()
	arcade.down=false
	stick=0.0

# --- The ride --------------------------------------------------------------------

func speed_share():
	return clampf(inverse_lerp(SPEED,TOP_SPEED,speed),0,1)

# How far an endless ride has come toward the hardest the wood gets, from 0 to 1.
func ramp():
	return clampf((traveled+origin)/RAMP,0,1) if endless() else 0.0

# The same, for the leg being laid.
func leg_ramp(leg):
	return clampf((leg*LEG+origin)/RAMP,0,1) if endless() else 0.0

func top_speed():
	return TOP_SPEED*lerpf(1.0,HARD_SPEED,ramp())

# Drops the leg behind the rider, moves everything back by its length, and lays a new
# leg at the far end.
func rebase():
	junctions.pop_front()
	trails.pop_front()
	origin+=LEG
	traveled-=LEG
	meeting.y-=LEG
	for o in obstacles: o[2]-=LEG
	var drop=0
	while drop<next_obstacle and obstacles[drop][2]<traveled-DROP_BEHIND: drop+=1
	obstacles=obstacles.slice(drop)
	next_obstacle-=drop
	add_row(rows_laid)
	rows_laid+=1
	var leg=LEGS-1
	link_leg(leg)
	wall_leg(leg)
	block_leg(leg)
	plant_band(leg*LEG,(leg+1)*LEG)
	straight_leg(leg)
	obstacles.sort_custom(func(a,b): return a[2]<b[2])
	rebases+=1

# Flat out, or as good as.
func racing():
	return speed>=TOP_SPEED*.97

# How fast the ride has been, or still can be: the best grade the clock allows.
func live_grade():
	# An endless ride has no clock: the gauge follows the horse's speed.
	if endless():
		var share=speed_share()
		return 3 if racing() else (2 if share>=.55 else (1 if share>=.15 else 0))
	return 3 if arcade.t<=CRIT_TIME else (2 if arcade.t<=HIT_TIME else (1 if arcade.t<=GLANCE_TIME else 0))

func tier_progress(_tier):
	return 0.0

# The bar runs down to the last moment for a Crit, then for a Hit, then a Glance.
func timer_share():
	if endless(): return speed_share()
	var from=0.0
	for until in [CRIT_TIME,HIT_TIME,GLANCE_TIME]:
		if arcade.t<=until: return (until-arcade.t)/(until-from)
		from=until
	return 0.0

func timer_color():
	return arcade.RESULT_COLORS[live_grade()]

# The ride ends at the far side, not when the time's up.
func on_timeout():
	pass

func rehearse(tier):
	speed=lerpf(SPEED,TOP_SPEED,tier/3.0)

func update(dt,_step):
	stumble=maxf(0,stumble-dt)
	on_trail=off_trail(x,traveled)<RIDER
	var top=top_speed()
	var goal=top*REACH_FOR if on_trail else GRASS_SPEED
	var rate=GATHER+arcade.skill*.012 if goal>speed else DRAG
	if stumble<=0: speed=minf(top,lerpf(speed,goal,1.0-exp(-dt*rate)))
	var axis=steer_axis()
	rein=lerpf(rein,axis,1.0-exp(-dt*STICK_SMOOTH)) if arcade.down or not tilting() else axis
	# Being thrown aside by a crash runs its course before the reins answer again.
	if stumble<=STUMBLE*.6: drift=lerpf(drift,rein*STEER_SPEED,1.0-exp(-dt*STEER_RESPONSE))
	x+=drift*dt
	if absf(x)>EDGE: drift=0.0
	x=clampf(x,-EDGE,EDGE)
	traveled+=speed*dt
	follow(dt)
	meet_obstacles()
	if endless():
		if arcade.result>=0: return
		# Each stretch covered scores, and the wood is laid on ahead.
		while traveled+origin>=(beats+1)*STRETCH:
			beats+=1
			arcade.award(rider_canvas()+Vector2(0,12))
		if traveled>=REBASE_AT: rebase()
		return
	while traveled>=(beats+1)*STRETCH and traveled<COURSE:
		beats+=1
		arcade.cue.emit(REWARD,1.0+mini(beats,10)*.025)
		score_fx(rider_canvas()+Vector2(0,12))
	if traveled>=COURSE: arcade.stop(live_grade())

func follow(dt):
	camera_x=lerpf(camera_x,x,1.0-exp(-dt*CAMERA_FOLLOW))
	view.eye.x=camera_x
	wind+=dt*speed/SPEED

func meet_obstacles():
	while next_obstacle<obstacles.size() and obstacles[next_obstacle][2]<=traveled+CHEST and arcade.result<0:
		var o=obstacles[next_obstacle]
		next_obstacle+=1
		var rammed=absf(x-o[1])<o[3]+RIDER and stumble<=0
		# The rest of a wall gives way with the crate that was hit.
		if o[0]==CRATE and stumble>STUMBLE*.6 and absf(x-o[1])<o[3]+RIDER+.8: o[5]=true
		if o[0]==BARREL and (rammed or absf(x-o[1])<BLAST_REACH):
			if rammed: blow(o,true)
			else: lit.append(o)
		if rammed: crash(o)
	while not lit.is_empty() and lit[0][2]<=traveled-BLAST_PAST: blow(lit.pop_front(),false)

func blow(o,rammed):
	o[5]=true
	blown.append([o,rammed,arcade.fx.clock])
	if not rammed: arcade.fx.quake(BLAST_SHAKE)

func crash(o):
	crashes+=1
	combo=0
	speed*=minf(.6,CRASH_KEEPS+arcade.skill*.006)
	stumble=STUMBLE
	var fx=arcade.fx
	arcade.sound.emit("impact")
	fx.obstacle_hit(rider_canvas()-Vector2(0,40))
	fx.quake(CRASH_SHAKE)
	if o[0]==CRATE:
		o[5]=true
		fx.burst(rider_canvas()-Vector2(0,50),Color("a4734a"),16,1.1,"shard")
	# An endless ride ends at the first thing run into.
	if endless(): arcade.stop()
	if o[0] in [CRATE,BARREL]: return
	# A tree or a rock stands, and throws the horse off to the side it was on.
	var side=signf(x-o[1]) if x!=o[1] else 1.0
	drift=side*(o[3]+RIDER+.25-absf(x-o[1]))/.11

func rider_canvas():
	return view.project(Vector3(x,0,-rider_ahead()))

func score_fx(p):
	var fx=arcade.fx
	fx.burst(p,Color("ffe3ad"),8,.55,"dust",Vector2(0,160))

# --- The charge --------------------------------------------------------------------

func on_stop():
	stop_distance=traveled
	stop_x=x
	stick=0.0
	# The enemy waits at the end. A round that's ended early meets them along the way.
	if traveled<COURSE:
		var across=x
		for step in int(ENEMY_GAP)+1: across=trail_near(traveled+step,across)
		meeting=Vector2(across,traveled+ENEMY_GAP)

func advance_finish(dt):
	arcade.t+=dt
	var u=arcade.finish_progress()
	traveled=lerpf(stop_distance,meeting.y-MEET_GAP,u*(1.5-.5*u))
	x=lerpf(stop_x,meeting.x,smoothstep(0.0,.85,u))
	follow(dt)

# How far up the trail the rider has charged, in world units, as the round ends.
func rider_ahead():
	return CHARGE*smoothstep(.08,1.0,arcade.finish_progress())

static func land_height(_ahead):
	return 0.0

# --- Drawing -----------------------------------------------------------------------

func draw_behind():
	if not arcade.started or arcade.result>=0: return
	SpeedLines.draw(arcade,view,wind,lerpf(.12,.85,speed_share()),LANE*1.75,camera_x)

# Five bars that fill with speed, gold when it's enough for a Crit.
func draw_score():
	var lit=speed/TOP_SPEED*5.0
	var color=arcade.GOLD if racing() else (arcade.MINT if speed>SPEED else arcade.CORAL)
	# An endless ride shows the stretches covered, with the bars beside them.
	var from=176
	if endless():
		arcade.text_at(arcade.score,200,92,36,arcade.MILK)
		from=246
	for i in 5:
		var tall=16+i*9
		var left=from+i*18
		arcade.box(left,119-tall,13,tall,Color(arcade.MILK,.16),4)
		var share=clampf(lit-i,0,1)
		if share>.08: arcade.box(left,119-tall*share,13,tall*share,color,4)

func draw():
	if not arcade.down: return
	# A quiet slider, so the thumb can start anywhere.
	var at=stick_origin
	var from=at-Vector2(stick_reach(-1),0)
	var to=at+Vector2(stick_reach(1),0)
	for layer in [[20.0,Color(arcade.INK,.34)],[8.0,Color(arcade.MILK,.5)]]:
		arcade.draw_line(from,to,layer[1],layer[0],true)
		for end in [from,to]: arcade.draw_circle(end,layer[0]*.5,layer[1])
	arcade.draw_line(at-Vector2(0,15),at+Vector2(0,15),Color(arcade.MILK,.5),6.0,true)
	var knob=at+Vector2(stick*stick_reach(signf(stick)),0)
	arcade.draw_circle(knob,34,Color(arcade.INK,.34))
	arcade.draw_circle(knob,27,Color(arcade.MILK,.62))
