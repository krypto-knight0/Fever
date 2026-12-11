extends "res://scripts/minigames/ranged_game.gd"

# Drag back to set the arc of a shot at a distant, still enemy, then release. The
# arrow always flies straight at the enemy's middle, so only the height counts:
# the head is a Crit, the body a Hit, and limbs or a near miss a Glance. Three
# arrows, and a miss leaves its path in gray to correct against.
#
# The arrow flies into the screen, so it can only touch the enemy on reaching its
# depth. Testing the whole path would stop every rising shot at the legs.
const GOALS=[1,2,3]
const LIMIT=20.0
const FINISH_LENGTH=.74
const REWARD="impact"
const FINISH_CUE=""
const GOAL="Three arrows: aim for the head!"
const CUE="Drag down to arc the shot · Release"
const SCENE=preload("res://scripts/minigames/trick_shot_scene.gd")
# The camera stands to the right of the archer, so a shot's arc crosses the view.
const EYE=Vector3(.95,3.0,2.6)
const LENS=760.0
const HORIZON=430.0
# Where the arrow leaves the bow, in the range's world units.
const BOW=Vector3(0,1.42,-1.0)
# Distance down the range, by tiles, from its near to far end, and how far the
# enemy can stand off the line, as a share of its distance.
const DISTANCE=[[22.0,40.0],[30.0,58.0]]
const STRAY=.05
# Seconds for the arrow to reach the enemy: longer the further it has to go.
const ARRIVAL=[.9,1.55]
const ARRIVAL_PER=.017
const GRAVITY=16.0
const HOVER=1.3
const SHOTS=3
# A pull drags straight down. Its length sets the arc, from the ground short of
# the enemy to well over its head.
const MAX_PULL=240.0
const MIN_PULL=55.0
const LOW_SHOT=-2.6
const HIGH_SHOT=2.6
# After a miss, the view holds on where it went, then pulls back for the next.
const REVIEW_TIME=.9
const RECOVER_TIME=.4
# Touching moves the camera up past the archer's shoulder, so the archer's lean
# leaves the view, and closes in a little on the enemy, whose feet show at AIM_SPOT.
const AIM_EYE=Vector3(.7,2.3,-1.9)
const AIM_ZOOM=1.1
# A far enemy is framed closer, so it stays a fair size on screen.
const AIM_ZOOM_DEPTH=24.0
const AIM_ZOOM_MAX=1.5
const AIM_SPOT=Vector2(390,760)
const AIM_TIME=.3
# The chase camera's zoom, where it keeps the arrow on screen, and the share of
# the flight it takes to settle in.
const CHASE_ZOOM=1.25
const CHASE_SPOT=Vector2(360,760)
const CHASE_EASE=.3
# In battle, a hit hands over to the map at this share of the flight, and the map
# carries the arrow on to the hit. So the hit is only ever seen there.
const SHOT_HANDOFF=.6
const HANDOFF_END=.87

# The trajectory's color by share of a full pull.
const POWER_COLORS=[Color("ffffff"),Color("ffe75c"),Color("ff9a2e"),Color("f53d33")]
const GHOST=Color("c9d3db")
# A miss keeps flying this long past the enemy.
const OVERSHOOT=.18
# The share of the flight the guide shows. Enough to read the angle, not the landing.
const GUIDE_SHARE=.45
const RIBBON_WIDTH=.07
const SEGMENTS=16
const ARROW_LENGTH=.82
const YAW=-.3
# Endless Practice: each target has its three arrows. A headshot brings a new target
# with the quiver full again; any other hit, or the last arrow missing, ends the run.
# Each headshot moves targets further off, to FARTHEST, lets them stray further from
# the line, and shortens the guide, to caps.
const FARTHER=2.0
const FARTHEST=58.0
const STRAYING=.012
const MOST_STRAY=.11
const GUIDE_SHRINK=.02
const LEAST_GUIDE=.28
var view=View.new(EYE,LENS,HORIZON)
# Whether the shot being looked over was a headshot, so a new target follows.
var retarget=false
var enemy=Vector3.ZERO
var pull=Vector2.ZERO
var pull_time=0.0
var aim_ease=0.0
var rise=0.0
var low_rise=0.0
var high_rise=0.0
var tip=BOW
var ball=Vector2.ZERO
var velocity=Vector3.ZERO
var flying=false
var stuck=false
var flight_time=0.0
var arrival=.82
var shots_left=SHOTS
# What the shot struck: head, core, limb or near. Empty for a clean miss.
var struck=""
# Where the shot in the air will land, and what it will score.
var landing=Vector2.ZERO
var landing_point=Vector3.ZERO
var landing_grade=0
var follow_zoom=1.0
var follow_center=CANVAS_CENTER
var release_zoom=1.0
var release_spot=CANVAS_CENTER
# The arrow leaves the bow behind the aiming camera. Until this time into the
# flight, the camera frames where it will first be in front of it.
var clear_time=0.0
var handoff_time=0.0
var review=0.0
var recover=0.0
var review_zoom=1.0
var review_center=CANVAS_CENTER
var review_eye=Vector3.ZERO
# The last miss's rise and how long it flew, drawn in gray. Arrows left in the ground.
# Where the bow shown while aiming holds its arrow tip. The live guide starts
# there and eases onto the shot's true path, since the true start is behind the
# moved camera. INF when no bow is shown.
var guide_from=Vector3.INF
var ghost_rise=NAN
var ghost_time=0.0
var spent=[]

func prepare():
	super()
	figure_yaw=YAW
	place_target()

# Where the target stands, and the arcs that can reach it.
func place_target():
	var k=arcade.victim.k
	var span=DISTANCE[1 if shot_range>2 else 0]
	var reach=arcade.rng.randf_range(span[0],span[1])
	var stray=STRAY
	if streak()>0:
		reach=minf(FARTHEST,reach+streak()*FARTHER)
		stray=minf(MOST_STRAY,STRAY+streak()*STRAYING)
	var off=arcade.rng.randf_range(-1.0,1.0)*reach*stray
	enemy=Vector3(BOW.x+off,HOVER if k==2 else 0.0,BOW.z-reach)
	arrival=clampf(.55+reach*ARRIVAL_PER,ARRIVAL[0],ARRIVAL[1])
	feet=view.project(enemy)
	size=view.pixels(view.depth(enemy))*model_scale/100.0
	var top=enemy.y+(figure.head.y+figure.head.z)*model_scale
	low_rise=rise_for(LOW_SHOT)
	high_rise=rise_for(top+HIGH_SHOT)
	ball=view.project(BOW)

func target_spot():
	return Vector3(enemy.x,0,enemy.z)

# The launch's upward speed that has the arrow at this height when it arrives.
func rise_for(height):
	return (height-BOW.y+.5*GRAVITY*arrival*arrival)/arrival

func power():
	return pull.length()/MAX_PULL

func power_color():
	var scaled=clampf(power(),0,1)*(POWER_COLORS.size()-1)
	var band=mini(int(scaled),POWER_COLORS.size()-2)
	return POWER_COLORS[band].lerp(POWER_COLORS[band+1],scaled-band)

func pull_ready():
	return -pull.y>=MIN_PULL

func rise_from(from_pull):
	var share=clampf((-from_pull.y-MIN_PULL)/(MAX_PULL-MIN_PULL),0,1)
	return lerpf(low_rise,high_rise,share)

# The pull whose arrow arrives at this canvas point's height. Only its height counts.
func pull_toward(point):
	var height=view.unproject(point,view.depth(enemy)).y
	var share=(rise_for(height)-low_rise)/(high_rise-low_rise)
	return Vector2(0,-(MIN_PULL+share*(MAX_PULL-MIN_PULL)))

# Where an arrow launched with this rise is, in the world, after some time.
func flight_point(time,with_rise):
	var along=time/arrival
	var ground=Vector2(BOW.x,BOW.z).lerp(Vector2(enemy.x,enemy.z),along)
	return Vector3(ground.x,BOW.y+with_rise*time-.5*GRAVITY*time*time,ground.y)

func flight_velocity(time,with_rise):
	var across=(Vector2(enemy.x,enemy.z)-Vector2(BOW.x,BOW.z))/arrival
	return Vector3(across.x,with_rise-GRAVITY*time,across.y)

func guide_point(time):
	return lens.project(flight_point(time,rise_from(pull)))

func guide_time():
	var share=GUIDE_SHARE
	if streak()>0: share=maxf(LEAST_GUIDE,GUIDE_SHARE-streak()*GUIDE_SHRINK)
	return arrival*(share+arcade.skill*.02)

# Where a pull puts the arrow when it reaches the enemy.
func arrival_point(from_pull):
	return view.project(flight_point(arrival,rise_from(from_pull)))

func arrow_visible():
	return flying or stuck

func arrow_direction():
	return velocity

func start_pull():
	arcade.down=true
	held=true
	pull_time=0.0
	if scene: scene.draw_bow()

func release_shot():
	arcade.down=false
	if not pull_ready():
		pull=Vector2.ZERO
		if scene: scene.relax()
		return
	shots_left-=1
	flying=true
	stuck=false
	rise=rise_from(pull)
	landing_point=flight_point(arrival,rise)
	landing=view.project(landing_point)
	# A path that meets the ground first never reaches its mark.
	landing_grade=judge(landing)[0] if landing_point.y>0.0 else 0
	flight_time=0.0
	fly_to(0.0)
	release_zoom=follow_zoom
	chase_from=lens.eye
	clear_time=clampf(arrival*((chase_from.z-2.0)-BOW.z)/(enemy.z-BOW.z),0.0,arrival*.5)
	release_spot=CANVAS_CENTER+(lens.project(chase_focus())-follow_center)*follow_zoom
	if scene: scene.fired()
	var fx=arcade.fx
	fx.action=.22
	fx.history.clear()
	fx.wave(ball,arcade.MILK,69,.21,6)
	arcade.sound.emit("release")

func land(points,part):
	flying=false
	struck=part
	if arcade.endless and points>0:
		stuck=true
		if part!="head":
			# Not the head: the run ends here, with the hit shown but not counted.
			if scene: scene.reward()
			arcade.fx.fail(lens.project(tip))
			arcade.cue.emit("impact",.78)
			arcade.stop()
			return
		arcade.award(lens.project(tip),1)
		# Watch it land, then a new target.
		retarget=true
		review=REVIEW_TIME
		review_zoom=follow_zoom
		review_center=follow_center
		review_eye=lens.eye
		return
	if points>0:
		stuck=true
		arcade.award(lens.project(tip),points)
		# Any hit ends the round, a Glance included.
		arcade.stop()
		return
	# A short shot sticks in the ground. A long one flies out of sight.
	stuck=tip.y<=.08
	if stuck: spent.append([tip,velocity])
	# The miss bursts where the arrow came down. One that sailed on past the enemy
	# is out of sight, and one that came down behind it is hidden by it: the burst
	# is drawn over the picture, so it would show in front.
	var past=tip.z<enemy.z
	if not past or (stuck and not behind_enemy(tip)): arcade.fx.fail(lens.project(tip))
	arcade.cue.emit("impact",.78)
	ghost_rise=rise
	ghost_time=flight_time
	if shots_left<=0:
		arcade.stop()
		return
	review=REVIEW_TIME
	review_zoom=follow_zoom
	review_center=follow_center
	review_eye=lens.eye

# Whether a point behind the enemy shows on screen where the enemy, or a burst
# around the point, would overlap it.
func behind_enemy(point):
	if point.z>=enemy.z: return false
	var foot=lens.project(enemy)
	var head=lens.project(enemy+Vector3.UP*(figure.head.y+figure.head.z)*model_scale)
	var p=lens.project(point)
	var margin=90.0/follow_zoom
	var half=absf(foot.y-head.y)*.4+margin
	return absf(p.x-foot.x)<half and p.y>head.y-margin and p.y<foot.y+margin

# Back to the full view, with a fresh arrow.
func next_shot():
	recover=0.0
	follow_zoom=1.0
	follow_center=CANVAS_CENTER
	aim_ease=0.0
	reset_lens()
	stuck=false
	struck=""
	pull=Vector2.ZERO
	arcade.fx.history.clear()
	if scene: scene.relax()
	if retarget: next_target()

# Endless Practice, after a headshot: a new target, three arrows and a fresh clock.
func next_target():
	retarget=false
	shots_left=SHOTS
	ghost_rise=NAN
	ghost_time=0.0
	spent.clear()
	held=false
	arcade.t=0
	place_target()
	if scene: scene.next_target()

func update(dt,_step):
	if review>0:
		review-=dt
		if review<=0: recover=RECOVER_TIME
		return
	if recover>0:
		recover=maxf(0,recover-dt)
		var u=smoothstep(0.0,1.0,1.0-recover/RECOVER_TIME)
		follow_zoom=lerpf(review_zoom,1.0,u)
		follow_center=review_center.lerp(CANVAS_CENTER,u)
		lens.eye=review_eye.lerp(view.eye,u)
		if recover<=0: next_shot()
		return
	if not flying:
		if arcade.down: pull_time+=dt
		aim_view(dt)
		return
	var arriving=flight_time<arrival
	flight_time+=dt
	# Only Practice has a local hit. In battle the map owns the hit and reaction.
	if not arcade.practice and landing_grade>0 and flight_time>=arrival*SHOT_HANDOFF:
		fly_to(arrival*SHOT_HANDOFF)
		update_follow()
		handoff_time=arrival*SHOT_HANDOFF
		arcade.score=landing_grade
		arcade.stop()
		return
	if arriving and flight_time>=arrival:
		fly_to(arrival)
		# One that met the ground on the way down scores nothing, as its mark showed.
		var verdict=judge(ball) if tip.y>0 else [0,""]
		if verdict[0]>0 or tip.y<=0:
			land(verdict[0],verdict[1])
			return
	if flight_time>=arrival+OVERSHOOT:
		fly_to(arrival+OVERSHOOT)
		land(0,"")
		return
	fly_to(flight_time)
	if tip.y<=0:
		# Short of the enemy, into the ground.
		land(0,"")
		return
	update_follow()
	trail_point(view,tip-velocity.normalized()*ARROW_LENGTH)

func fly_to(time):
	tip=flight_point(time,rise)
	if tip.y<0 and time<arrival:
		# Stop at the ground, along the path.
		var before=flight_point(maxf(0,time-1.0/60.0),rise)
		tip=before.lerp(tip,before.y/maxf(.0001,before.y-tip.y))
	velocity=flight_velocity(time,rise)
	ball=view.project(tip)

# While the bow is drawn, the view moves past the archer and closes in on the
# enemy. It eases back out if the draw is let go without a shot.
func aim_view(dt):
	aim_ease=move_toward(aim_ease,1.0 if arcade.down else 0.0,dt/AIM_TIME)
	var ease=smoothstep(0.0,1.0,aim_ease)
	lens.eye=view.eye.lerp(AIM_EYE,ease)
	frame_on(enemy,feet.lerp(AIM_SPOT,ease),lerpf(1.0,aim_zoom(),ease))

func aim_zoom():
	return clampf(AIM_ZOOM*(BOW.z-enemy.z)/AIM_ZOOM_DEPTH,AIM_ZOOM,AIM_ZOOM_MAX)

# The arrow's heading as it leaves the bow, for the bow shown while aiming.
func launch_direction():
	return flight_velocity(0.0,rise_from(pull)).normalized()

# The camera chases the arrow from behind, keeping it on screen.
func update_follow():
	var ease=smoothstep(0.0,CHASE_EASE,flight_time/arrival)
	chase(tip,velocity,ease,enemy.z)
	frame_on(chase_focus(),release_spot.lerp(CHASE_SPOT,ease),lerpf(release_zoom,CHASE_ZOOM,ease))

# The arrow, or early on, the first point of its path in front of the camera.
func chase_focus():
	return flight_point(maxf(flight_time,clear_time),rise)

func finish_pause():
	if not arcade.practice and flying: return 0.0
	return super()

func advance_finish(dt):
	if arcade.practice or not flying:
		super(dt)
		return
	# Keep closing the distance through the reveal, stopping short of contact.
	flight_time=lerpf(handoff_time,arrival*HANDOFF_END,minf(1,arcade.finish_time/arcade.BLEND_TIME))
	fly_to(flight_time)
	update_follow()
	trail_point(view,tip-velocity.normalized()*ARROW_LENGTH)

# A shot in the air, or one being looked over, still has its say.
func on_timeout():
	if not flying and review<=0 and recover<=0: arcade.stop()

func on_grade_up():
	pass

func score_fx(p):
	var fx=arcade.fx
	var crit=arcade.score>=3
	var z=follow_zoom
	fx.impact=.35 if crit else .18
	fx.burst(p,fx.GOLD if crit else fx.WHITE,26 if crit else 12,(1.22 if crit else .8)/z)
	fx.wave(p,fx.WHITE,(152 if crit else 96)/z,.29,(13 if crit else 8)/z)
	if crit: fx.wave(p,fx.GOLD,168/z,.43,6/z,41/z)

func busy():
	return flying or review>0 or recover>0

# A flick during the fade-in could fire at a target not yet in view.
func ignores_press():
	return busy() or arcade.down or arcade.entering

# A hold anywhere draws the bow, so it does during the briefing too.
func plays_through_briefing(_p):
	return true

func press_at(_p):
	pull=Vector2.ZERO
	start_pull()

func drag_to(p):
	pull=Vector2(0,clampf(arcade.press.y-p.y,-MAX_PULL,0))

func release_at(p):
	drag_to(p)
	# A quick tap is a slip, not a shot.
	if pull_time<MIN_HOLD:
		pull=Vector2.ZERO
		forgive_tap()
	release_shot()

func focus_lost():
	if arcade.down:
		arcade.down=false
		pull=Vector2.ZERO
		if scene: scene.relax()

func apply_camera(canvas=arcade):
	if follow_zoom>1.0001 or follow_center!=CANVAS_CENTER:
		canvas.draw_set_transform(CANVAS_CENTER-follow_center*follow_zoom,0,Vector2.ONE*follow_zoom)

func draw_score():
	# The arrows left say it all. The range only shows on Practice's range button.
	# An endless run shows its score instead, once it starts.
	if not endless_score() and arcade.practice and not arcade.started: super()
	for i in SHOTS:
		arcade.box(250+i*11,74,6,40,arcade.MILK if i<shots_left else Color(arcade.MILK,.22),3)

func draw_behind():
	if flying:
		on_screen(true)
		var seen=lens.project(chase_focus())
		var screen=CANVAS_CENTER+(seen-follow_center)*follow_zoom
		# From behind, the arrow flies into the screen, so the streaks burst outward.
		draw_speed_lines(screen,1.0)
		on_screen(false)
	if not is_nan(ghost_rise) and not busy():
		draw_ribbon(ghost_rise,arrival*.04,ghost_time,GHOST,false,.55)
	if (flying and flight_time<arrival) or review>0: draw_landing(lens.project(landing_point),landing_grade,follow_zoom)
	draw_trail(lens,arcade.RESULT_COLORS[landing_grade],follow_zoom)

func draw():
	if busy(): return
	var color=power_color()
	if arcade.down:
		# The band stretches from where the touch began to the finger, on the screen.
		on_screen(true)
		var finger=arcade.press-pull
		arcade.draw_arc(arcade.press,22,0,TAU,28,Color(arcade.INK,.72),6,true)
		arcade.draw_arc(arcade.press,22,0,TAU,28,arcade.MILK,3,true)
		arcade.stroke([arcade.press,finger],Color(arcade.INK,.62),9)
		arcade.stroke([arcade.press,finger],arcade.MILK,4)
		arcade.draw_circle(finger,13,arcade.INK)
		arcade.draw_circle(finger,8,color)
		on_screen(false)
	# The guide shows from the first touch. Until the pull is long enough to shoot,
	# it is faint, and letting go there doesn't fire.
	if arcade.down:
		draw_ribbon(rise_from(pull),arrival*.04,guide_time(),color,true,1.0 if pull_ready() else .45,true)

# While the bow shows, a path starts at its arrow and eases onto the true path
# (which starts behind the moved camera) over the live guide's span. It eases by
# flight time, the same for the live guide and the gray ghost, so a pull that
# matches the last one lays its guide exactly over the ghost.
func from_bow(time,start,with_rise):
	if not guide_from.is_finite(): return Vector3.ZERO
	var u=clampf((time-start)/maxf(.001,guide_time()-start),0,1)
	return (guide_from-flight_point(start,with_rise))*pow(1.0-u,1.6)

# A flat ribbon in short segments along the path, narrowing with distance. The
# live guide fades before the landing. The gray ghost runs the whole way.
# The live guide also carries a flash of light that runs from the bow out to its
# end, over and over.
const FLASH_PACE=1.25
const FLASH_WIDTH=.08
func draw_ribbon(with_rise,start,end,color,fading,alpha=1.0,flash=false):
	const STEPS=4
	var flash_at=fposmod(pull_time*FLASH_PACE,1.35)-.1 if flash else -9.0
	var head=Vector2.ZERO
	var head_half=0.0
	var center=PackedVector2Array()
	for segment in SEGMENTS:
		var left=PackedVector2Array()
		var right=PackedVector2Array()
		var from=float(segment)/SEGMENTS
		var to=from+.68/SEGMENTS
		var shades=PackedColorArray()
		var fade=(1.0-from*from*.9 if fading else 1.0)*alpha
		center.clear()
		for i in STEPS+1:
			var u=lerpf(from,to,float(i)/STEPS)
			var time=lerpf(start,end,u)
			var at=flight_point(time,with_rise)
			at+=from_bow(time,start,with_rise)
			if lens.depth(at)<.4: continue
			var p=lens.project(at)
			var along=lens.project(at+flight_velocity(time,with_rise)*.02)-p
			var glow=exp(-pow((u-flash_at)/FLASH_WIDTH,2.0))
			var half=clampf(RIBBON_WIDTH*lens.pixels(lens.depth(at)),3.0,13.0)*(1.0+.45*glow)
			var side=along.normalized().orthogonal()*half
			left.append(p+side)
			right.append(p-side)
			center.append(p)
			shades.append(Color(color.lerp(arcade.MILK,.85*glow),(.88+.12*glow)*fade))
			if glow>.5 and half>head_half:
				head=p
				head_half=half
		# Skip a segment that reaches behind the chasing camera.
		if left.size()<STEPS+1: continue
		var edge=Color(arcade.INK,.5*fade)
		for i in STEPS:
			# A primitive, because a quad at the top of the arc can fold and defeat triangulation.
			arcade.draw_primitive(PackedVector2Array([left[i],left[i+1],right[i+1],right[i]]),PackedColorArray([shades[i],shades[i+1],shades[i+1],shades[i]]),PackedVector2Array())
		# A bright thread down the middle, like light along a taut string.
		arcade.draw_polyline(center,Color(color.lerp(arcade.MILK,.7),.55*fade),2.0,true)
		arcade.draw_polyline(left,edge,2.0,true)
		arcade.draw_polyline(right,edge,2.0,true)
	if head_half>0:
		arcade.draw_circle(head,head_half*2.2,Color(arcade.MILK,.28*alpha))
		arcade.draw_circle(head,head_half*1.1,Color(arcade.MILK,.8*alpha))
