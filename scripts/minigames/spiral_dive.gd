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

func prepare():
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
	return STAGE_PACE[ring_stage(arcade.score)]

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

# Off either end of the path, this carries straight on.
static func path_point(along):
	if line.is_empty(): lay_path()
	var i=clampi(floori(along),0,line.size()-2)
	return line[i].lerp(line[i+1],along-i)

# Right, up and forward at this point on the path, banked into the turn.
func path_frame(along):
	# Wide enough to span the line's points, so turning has no steps in it.
	var forward=(path_point(along+1.5)-path_point(along-1.5)).normalized()
	var up=(Vector3.UP+forward.cross(Vector3.UP).normalized()*BANK*winding(along)).normalized()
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
	var u=dive_share(arcade.finish_progress(),end-stop_distance)
	var along=lerpf(stop_distance,end,u)
	var frame=path_frame(along)
	return [world_point(along,stop_offset*(1.0-u)),frame[2],frame[1].lerp(Vector3.UP,u).normalized()]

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
# when the round starts. Tipping the top edge away from you steers down.
func tilt_axis(gravity):
	if gravity==Vector3.ZERO: return Vector2.ZERO
	if neutral==Vector3.ZERO: neutral=gravity
	var roll=asin(clampf(gravity.x,-1,1))-asin(clampf(neutral.x,-1,1))
	var pitch=wrapf(atan2(gravity.y,-gravity.z)-atan2(neutral.y,-neutral.z),-PI,PI)
	return Vector2(tilt_share(roll),tilt_share(pitch))

func tilt_share(angle):
	return clampf(sign(angle)*maxf(0,absf(angle)-TILT_SLACK)/TILT_RANGE*Settings.tilt_gain(),-1,1)

func on_round_begin():
	neutral=read_gravity()

func press_at(p):
	stick_origin=p
	stick=Vector2.ZERO

func drag_to(p):
	stick=((p-stick_origin)/STICK_RADIUS).limit_length(1.0)

func release_at(_p):
	stick=Vector2.ZERO

func focus_lost():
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

func flier_canvas():
	return scene.canvas_point(flier_pose()[0]) if scene else Vector2(360,1000)

func score_fx(p):
	var fx=arcade.fx
	fx.burst(p,fx.WHITE,12,.8,"shard")
	fx.wave(p,arcade.ELEMENT[arcade.player.e].lightened(.63),150,.3,8)

func on_stop():
	stop_distance=distance()
	stop_offset=offset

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
