extends "res://scripts/minigames/minigame.gd"

# Spiral down onto the enemy, steering through rings from behind the flier.
# The path flies itself, so steering only moves the flier within it: an offset
# across the path, in world units. Tilt the phone, or hold and drag anywhere.
# A Crit takes every ring (RING_COUNT).
const GOALS=[5,9,14]
const LIMIT=13.5
const FINISH_LENGTH=.95
const REWARD="score"
const FINISH_CUE="wing"
const GOAL="Fly through the rings"
const CUE="Drag anywhere or tilt to steer"
const SCENE=preload("res://scripts/minigames/spiral_dive_scene.gd")
const Settings=preload("res://scripts/settings.gd")
const SPEED=14.0
const PATH_LENGTH=LIMIT*SPEED
# The radius of the turn, tightening as the flier descends.
const START_RADIUS=30.0
const END_RADIUS=12.0
const START_HEIGHT=62.0
# The enemy stands on the spiral itself, this far past the end of the flying. The
# curve eases on the way in, so that it curls onto the enemy without a tight turn.
const DIVE_LEAD=16.0
const ENEMY_ALONG=PATH_LENGTH+DIVE_LEAD
const EASE_FROM=125.0
const EASED_TURN=.25
const DIVE_STOP=2.4
const DIVE_SPEED=16.0
const BANK=.32
const RING_COUNT=14
const FIRST_RING=2.6
const RING_GAP=.8
# Each stage of rings is harder, up to a Glance, up to a Hit and up to a Crit.
const RING_RADII=[2.1,1.8,1.5]
const RING_STEPS=[[.8,1.8],[1.2,2.6],[1.5,RING_STEP]]
const STAGE_PACE=[1.0,1.15,1.3]
# How far off the line the last rings can be, funneling onto the enemy.
const FINAL_RINGS=[3.0,1.5,0.0]
const STEER_SPEED=10.0
const STEER_RESPONSE=9.0
# A thumb jitters and a tilt doesn't, so the touch stick is slower and softer.
const STICK_SPEED=8.0
const STICK_RESPONSE=6.0
const STICK_DEAD=.08
const STICK_CURVE=1.4
const BOUNDS=Vector2(3.6,4.8)
const RING_BOUNDS=Vector2(3.0,4.0)
# The farthest apart two rings can be, and still reachable at the top speed.
const RING_STEP=3.3
const STICK_RADIUS=125.0
const STREAKS=34
const STREAK_RATE=2.8
const STREAK_CENTER=Vector2(360,640)
const STREAK_START=230.0
const STREAK_END=820.0
# How far the streaks' origin moves toward where the spiral is heading, and how
# far they then sweep back the other way, as the turn carries the flier past them.
const STREAK_LEAN=.55
const STREAK_SWEEP=.7
const STREAK_AHEAD=26.0
# In battle, the map takes over this long before the flier reaches the enemy.
const HANDOFF_EARLY=.22
# Radians of phone tilt for full steering, and the slack around level.
const TILT_RANGE=.35
const TILT_SLACK=.04
const TARGET=Vector3(0,1.3,0)
# Each ring is its path position, its offset, and what became of it.
const WAITING=0
const PASSED=1
const MISSED=2
var rings=[]
var next_ring=0
var offset=Vector2.ZERO
var drift=Vector2.ZERO
var stick=Vector2.ZERO
var stick_origin=Vector2.ZERO
var neutral=Vector3.ZERO
var stop_distance=0.0
var stop_offset=Vector2.ZERO
# The path, a point per unit of travel, laid out the first time it is needed.
static var line=[]
# Endless Practice: at the bottom of the spiral the flier climbs back round to the top,
# along `climb`, a point per unit of travel, and spirals down again, over and over. The
# path then repeats every loop_length. Rings keep coming, a missed one ends the run, and
# past a Crit they shrink and the pace rises, to a limit.
const WRAP_ALONG=PATH_LENGTH
const ENDLESS_RINGS_AHEAD=6
const ENDLESS_RADIUS=[1.5,.015,1.2]
const ENDLESS_PACE=[.1,1.2]
# Near the bottom, rings stay this close to the line, clear of the ground.
const BOTTOM_REACH=2.0
const BOTTOM_SPAN=22.0
# No rings where the path turns from diving to climbing, or from climbing back into the
# dive: as loop distances, from the bottom and round the top. The first ring after each
# turn comes near the middle, so there's time to settle into the new way.
const QUIET_BOTTOM=[-6.0,26.0]
const QUIET_TOP=[-16.0,18.0]
const SETTLE_REACH=1.6
static var looping=false
static var climb=[]
static var loop_length=0.0
# Where the next endless ring goes, and which way the rings are wandering.
var ring_at=Vector2.ZERO
var ring_heading=0.0
var rings_made=0
# Where along the path the next endless ring goes.
var ring_next=FIRST_RING*SPEED
# An endless run that ends on the climb dives from there in a curve of its own.
var dive_from=[]

func prepare():
	looping=endless()
	if looping:
		if line.is_empty(): lay_path()
		if climb.is_empty(): lay_climb()
		ring_heading=arcade.rng.randf_range(0,TAU)
		while rings.size()<ENDLESS_RINGS_AHEAD: add_ring()
		return
	var rng=arcade.rng
	var at=Vector2.ZERO
	var heading=rng.randf_range(0,TAU)
	for i in RING_COUNT:
		var stage=ring_stage(i)
		var from_end=RING_COUNT-1-i
		if from_end<FINAL_RINGS.size():
			at=at.limit_length(FINAL_RINGS[FINAL_RINGS.size()-1-from_end])
		else:
			# Sweep in loose arcs, and turn back before leaving the flyable area.
			heading+=rng.randf_range(-1.1,1.1)
			var step=Vector2.RIGHT.rotated(heading)*rng.randf_range(RING_STEPS[stage][0],RING_STEPS[stage][1])
			if i==0: step*=.5
			var moved=at+step
			if absf(moved.x)>RING_BOUNDS.x or absf(moved.y)>RING_BOUNDS.y:
				step=-at.normalized()*step.length()
				heading=step.angle()
				moved=at+step
			at=moved.clamp(-RING_BOUNDS,RING_BOUNDS)
		rings.append({"distance":(FIRST_RING+i*RING_GAP)*SPEED,"offset":at,"radius":RING_RADII[stage],"state":WAITING,"time":0.0})

# Which grade this ring, flown in order, would be working toward.
func ring_stage(i):
	return 0 if i<GOALS[0] else (1 if i<GOALS[1] else 2)

func pace():
	if looping and arcade.score>=GOALS.back(): return STAGE_PACE[2]*minf(1.0+ENDLESS_PACE[0]*beyond(),ENDLESS_PACE[1])
	return STAGE_PACE[ring_stage(arcade.score)]

# The next endless ring: the opening stages as in battle, then ever smaller.
func add_ring():
	var rng=arcade.rng
	var i=rings_made
	rings_made+=1
	var stage=ring_stage(i)
	var distance=ring_next
	var settle=false
	while quiet(distance):
		distance+=1.0
		settle=true
	ring_next=distance+RING_GAP*SPEED
	ring_heading+=rng.randf_range(-1.1,1.1)
	var step=Vector2.RIGHT.rotated(ring_heading)*rng.randf_range(RING_STEPS[stage][0],RING_STEPS[stage][1])
	if i==0 or settle: step*=.5
	if settle: ring_at=ring_at.limit_length(SETTLE_REACH)
	var moved=ring_at+step
	if absf(moved.x)>RING_BOUNDS.x or absf(moved.y)>RING_BOUNDS.y:
		step=-ring_at.normalized()*step.length()
		ring_heading=step.angle()
		moved=ring_at+step
	ring_at=moved.clamp(-RING_BOUNDS,RING_BOUNDS)
	var offset=ring_at
	# Low down at the bottom of the spiral, keep near the line.
	var bottom=absf(wrapf(distance-WRAP_ALONG,-loop_length*.5,loop_length*.5))
	if bottom<BOTTOM_SPAN: offset=offset.limit_length(BOTTOM_REACH)
	var radius=RING_RADII[stage]
	if i>=GOALS.back(): radius=maxf(ENDLESS_RADIUS[2],ENDLESS_RADIUS[0]-(i-GOALS.back()+1)*ENDLESS_RADIUS[1])
	rings.append({"distance":distance,"offset":offset,"radius":radius,"state":WAITING,"time":0.0})

# Whether a place on the endless path is in one of its turns, where no ring goes.
func quiet(distance):
	var at=loop_along(distance)
	if at>=WRAP_ALONG+QUIET_BOTTOM[0] and at<=WRAP_ALONG+QUIET_BOTTOM[1]: return true
	return at>=loop_length+QUIET_TOP[0] or at<=QUIET_TOP[1]

# Rings far enough ahead, and none long gone. The scene shows each by its place here.
func keep_rings():
	while rings.size()-next_ring<ENDLESS_RINGS_AHEAD: add_ring()
	while next_ring>0 and rings[0].state!=WAITING and arcade.fx.clock-rings[0].time>.5:
		rings.pop_front()
		next_ring-=1

func distance():
	return arcade.t*SPEED

func ring_radius(ring):
	return ring.radius+arcade.skill*.03

# --- The path ----------------------------------------------------------------

static func turn_radius(along):
	return lerpf(START_RADIUS,END_RADIUS,clampf(along/PATH_LENGTH,0,1))

# How much of the turn is left, easing as the spiral reaches the enemy.
static func winding(along):
	return lerpf(1.0,EASED_TURN,smoothstep(EASE_FROM,ENEMY_ALONG,along))

# Traced a step at a time, since an easing spiral has no simple formula, then moved
# so that it ends on the enemy, which stands at the origin.
static func lay_path():
	var fall=(START_HEIGHT-TARGET.y)/ENEMY_ALONG
	var ground_step=sqrt(1.0-fall*fall)
	var at=Vector2.ZERO
	var heading=0.0
	for step in int(ENEMY_ALONG)+1:
		line.append(Vector3(at.x,START_HEIGHT-fall*step,at.y))
		at+=Vector2.RIGHT.rotated(heading)*ground_step
		heading+=winding(step)/turn_radius(step)
	var finish=line[-1]
	for i in line.size():
		line[i]-=Vector3(finish.x,0,finish.z)

# Off either end of the path, this carries straight on. While looping, it repeats.
static func path_point(along):
	if line.is_empty(): lay_path()
	if looping and loop_length>0:
		along=fposmod(along,loop_length)
		if along>=WRAP_ALONG: return climb_point(along-WRAP_ALONG)
	return line_point(along)

static func line_point(along):
	var i=clampi(floori(along),0,line.size()-2)
	return line[i].lerp(line[i+1],along-i)

static func climb_point(along):
	var i=clampi(floori(along),0,climb.size()-2)
	return climb[i].lerp(climb[i+1],along-i)

# The climb from the bottom of the spiral back round to its top: a curve that leaves
# and arrives along the spiral itself, traced finely, then laid a point per unit.
static func lay_climb():
	var from=line_point(WRAP_ALONG)
	var to=line_point(0.0)
	var leaving=(line_point(WRAP_ALONG+1.0)-line_point(WRAP_ALONG-1.0)).normalized()
	var arriving=(line_point(1.0)-line_point(0.0)).normalized()
	var reach=from.distance_to(to)*1.3
	var fine=[]
	for i in 2001:
		var u=i/2000.0
		var h00=2*u*u*u-3*u*u+1
		var h10=u*u*u-2*u*u+u
		var h01=-2*u*u*u+3*u*u
		var h11=u*u*u-u*u
		fine.append(from*h00+leaving*reach*h10+to*h01+arriving*reach*h11)
	var lengths=[0.0]
	for i in range(1,fine.size()): lengths.append(lengths[-1]+fine[i].distance_to(fine[i-1]))
	var steps=maxi(2,roundi(lengths[-1]))
	climb.clear()
	var j=0
	for i in steps+1:
		var want=lengths[-1]*i/steps
		while j<fine.size()-2 and lengths[j+1]<want: j+=1
		climb.append(fine[j].lerp(fine[j+1],clampf((want-lengths[j])/maxf(.0001,lengths[j+1]-lengths[j]),0,1)))
	loop_length=WRAP_ALONG+steps

# Where along one loop a distance falls, while looping.
static func loop_along(along):
	return fposmod(along,loop_length) if looping and loop_length>0 else along

# How much the path is turning here, for its bank. The climb eases from the bottom's
# turn to the top's.
static func bank_turn(along):
	var at=loop_along(along)
	if looping and at>=WRAP_ALONG: return lerpf(winding(WRAP_ALONG),winding(0.0),smoothstep(0.0,1.0,(at-WRAP_ALONG)/(loop_length-WRAP_ALONG)))
	return winding(at)

# The turn's radius for the camera's look ahead, which also eases round the climb.
static func view_radius(along):
	var at=loop_along(along)
	if looping and at>=WRAP_ALONG: return lerpf(END_RADIUS,START_RADIUS,(at-WRAP_ALONG)/(loop_length-WRAP_ALONG))
	return turn_radius(at)

# Right, up and forward at this point on the path, banked into the turn.
func path_frame(along):
	# Wide enough to span the line's points, so turning has no steps in it.
	var forward=(path_point(along+1.5)-path_point(along-1.5)).normalized()
	var up=(Vector3.UP+forward.cross(Vector3.UP).normalized()*BANK*bank_turn(along)).normalized()
	var right=forward.cross(up).normalized()
	return [right,right.cross(forward),forward]

func world_point(along,at):
	var frame=path_frame(along)
	return path_point(along)+frame[0]*at.x+frame[1]*at.y

# Where the flier is, and which way it faces. The closing dive carries on along the
# spiral, drawing in from wherever the flier was, and stops just short of the enemy.
func flier_pose():
	if arcade.result<0:
		var frame=path_frame(distance())
		return [world_point(distance(),offset),frame[2],frame[1]]
	var end=ENEMY_ALONG-DIVE_STOP
	if not dive_from.is_empty(): return curve_dive(end)
	var u=dive_share(arcade.finish_progress(),end-stop_distance)
	var along=lerpf(stop_distance,end,u)
	var frame=path_frame(along)
	return [world_point(along,stop_offset*(1.0-u)),frame[2],frame[1].lerp(Vector3.UP,u).normalized()]

# From somewhere on the climb, a curve straight down to where the spiral's own dive
# ends: [point, forward, up].
func curve_dive(end):
	var a=dive_from[0]
	var d=line_point(end)
	var arriving=(line_point(end+.5)-line_point(end-.5)).normalized()
	var reach=a.distance_to(d)*.45
	var b=a+dive_from[1]*reach
	var c=d-arriving*reach
	var u=dive_share(arcade.finish_progress(),a.distance_to(d))
	var at=a.bezier_interpolate(b,c,d,u)
	var forward=(a.bezier_derivative(b,c,d,clampf(u,0,1))).normalized()
	if forward==Vector3.ZERO: forward=arriving
	return [at,forward,dive_from[2].lerp(Vector3.UP,u).normalized()]

# Leaves at the speed of flight, however far there is to go, and eases to a stop.
func dive_share(progress,length):
	var x=clampf(progress/.85,0,1)
	var leaving=DIVE_SPEED*FINISH_LENGTH*.85/length
	return x*(1.0-x)*(1.0-x)*leaving+x*x*(3.0-2.0*x)

# --- Steering ----------------------------------------------------------------

# Steering as if on the screen: x is right and y is down. Ranges from -1 to 1.
func steer_axis():
	if arcade.down: return stick_axis()
	if not tilting(): return Vector2.ZERO
	return tilt_axis(read_gravity())

# Tilt steering is off when its sensitivity is turned all the way down.
func tilting():
	return Settings.tilt_gain()>0

func cue_text():
	return CUE if tilting() else "Drag anywhere to steer"

# A dead spot at the middle, and fine control near it.
func stick_axis():
	var reach=stick.length()
	if reach<=STICK_DEAD: return Vector2.ZERO
	return stick/reach*pow((reach-STICK_DEAD)/(1.0-STICK_DEAD),STICK_CURVE)

# Gravity in the phone's own axes, or zero on a device without the sensors.
func read_gravity():
	var gravity=Input.get_gravity()
	if gravity.length_squared()<1.0: gravity=Input.get_accelerometer()
	return gravity.normalized() if gravity.length_squared()>=1.0 else Vector3.ZERO

# People hold phones at all sorts of angles, so level is however it is held
# when the round starts, or when a finger that was steering lets go. Tipping the top edge
# away from you steers down.
func tilt_axis(gravity):
	if gravity==Vector3.ZERO: return Vector2.ZERO
	if neutral==Vector3.ZERO: neutral=gravity
	var roll=asin(clampf(gravity.x,-1,1))-asin(clampf(neutral.x,-1,1))
	var pitch=wrapf(atan2(gravity.y,-gravity.z)-atan2(neutral.y,-neutral.z),-PI,PI)
	return Vector2(tilt_share(roll),tilt_share(pitch))*Settings.tilt_way()

func tilt_share(angle):
	return clampf(sign(angle)*maxf(0,absf(angle)-TILT_SLACK)/TILT_RANGE*Settings.tilt_gain(),-1,1)

func on_round_begin():
	take_level()

func take_level():
	neutral=read_gravity()

func press_at(p):
	stick_origin=p
	stick=Vector2.ZERO

func drag_to(p):
	stick=((p-stick_origin)/STICK_RADIUS).limit_length(1.0)

func release_at(_p):
	stick=Vector2.ZERO
	take_level()

func focus_lost():
	if arcade.down: take_level()
	arcade.down=false
	stick=Vector2.ZERO

# --- Play --------------------------------------------------------------------

func update(dt,_step):
	var axis=steer_axis()
	var touch=arcade.down
	var top=STICK_SPEED if touch else STEER_SPEED
	drift=drift.lerp(axis*top,1.0-exp(-dt*(STICK_RESPONSE if touch else STEER_RESPONSE)))
	offset+=Vector2(drift.x,-drift.y)*dt
	if absf(offset.x)>BOUNDS.x: drift.x=0
	if absf(offset.y)>BOUNDS.y: drift.y=0
	offset=offset.clamp(-BOUNDS,BOUNDS)
	while next_ring<rings.size() and distance()>=rings[next_ring].distance:
		judge_ring(rings[next_ring])
		next_ring+=1
		if arcade.result>=0: return
	if looping: keep_rings()

func judge_ring(ring):
	ring.time=arcade.fx.clock
	if offset.distance_to(ring.offset)<=ring_radius(ring):
		ring.state=PASSED
		combo+=1
		arcade.award(flier_canvas())
	else:
		ring.state=MISSED
		combo=0
		arcade.fx.obstacle_hit(flier_canvas())
		arcade.cue.emit("wing",.7)
		# In endless play, a missed ring ends the run.
		if looping: arcade.stop()

func flier_canvas():
	return scene.canvas_point(flier_pose()[0]) if scene else Vector2(360,1000)

func score_fx(p):
	var fx=arcade.fx
	fx.burst(p,fx.WHITE,12,.8,"shard")
	fx.wave(p,arcade.ELEMENT[arcade.player.e].lightened(.63),150,.3,8)

func on_stop():
	stop_distance=distance()
	stop_offset=offset
	if not looping: return
	# The rest is the spiral's own dive, from wherever this loop has got to. The rings
	# still fading come along to the same loop.
	var unwound=stop_distance-loop_along(stop_distance)
	stop_distance-=unwound
	for ring in rings: ring.distance-=unwound
	if stop_distance<WRAP_ALONG:
		looping=false
		return
	var frame=path_frame(stop_distance)
	dive_from=[world_point(stop_distance,offset),frame[2],frame[1]]
	stop_offset=Vector2.ZERO

func finish_pause():
	return super()-(0.0 if arcade.practice else HANDOFF_EARLY)

func advance_finish(dt):
	arcade.t+=dt

# --- Drawing -----------------------------------------------------------------

func draw_behind():
	if not arcade.started or arcade.result>=0 or not preload("res://scripts/settings.gd").values.particles: return
	# Air rushing out from the middle. Each streak takes a new direction every time
	# it starts over, and fades in on the way, so no pattern can form.
	var fx=arcade.fx
	var strength=.72+clampf(fx.pop*3.5+fx.promoted,0,1)*.28
	var origin=streak_origin()
	var sweep=(STREAK_CENTER-origin)*STREAK_SWEEP
	for i in STREAKS:
		var run=arcade.t*STREAK_RATE+streak_noise(i,0.0)
		var cycle=floorf(run)
		var q=run-cycle
		var along=Vector2.RIGHT.rotated(streak_noise(i,cycle+1.0)*TAU)
		var start=STREAK_START*(1.0+streak_noise(i,cycle+2.0)*.4)
		var reach=lerpf(start,STREAK_END,q*q)
		var head=origin+along*reach+sweep*q*q
		var from=origin+along*(reach-lerpf(14.0,90.0,q))+sweep*q*q*.82
		arcade.draw_line(from,head,Color(fx.WHITE,strength*smoothstep(0.0,.75,q)),1.5+q*2.5,true)

# The middle of the screen, leaning toward the spiral's path ahead.
func streak_origin():
	if not scene: return STREAK_CENTER
	var ahead=scene.canvas_point(world_point(distance()+STREAK_AHEAD,Vector2.ZERO))
	return STREAK_CENTER.lerp(ahead,STREAK_LEAN).clamp(Vector2(180,420),Vector2(540,860))

static func streak_noise(a,b):
	return fposmod(sin(a*12.9898+b*78.233)*43758.5453,1.0)

func draw():
	if not arcade.down: return
	# A quiet joystick, so the thumb can start anywhere.
	arcade.draw_arc(stick_origin,STICK_RADIUS,0,TAU,44,Color(arcade.INK,.34),9,true)
	arcade.draw_arc(stick_origin,STICK_RADIUS,0,TAU,44,Color(arcade.MILK,.62),3,true)
	var knob=stick_origin+stick*STICK_RADIUS
	arcade.draw_circle(knob,34,Color(arcade.INK,.34))
	arcade.draw_circle(knob,27,Color(arcade.MILK,.62))
