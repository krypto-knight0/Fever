extends "res://scripts/minigames/ranged_game.gd"

# Hold the target button to raise the bow. The view closes in to a first-person
# sight on a distant enemy, the bow sways, and a drag steers the crosshair. Release
# with the crosshair on the enemy: the head is a Crit, the body a Hit, and a limb
# or a near miss a Glance. The camera then chases the arrow down the range.
#
# Rules use canvas pixels as the range's lens shows them, before any zoom. The
# sight zooms the canvas, so a drag moves the crosshair in finer steps.
const GOALS=[1,2,3]
const LIMIT=12.0
const FINISH_LENGTH=.39
const REWARD="impact"
const FINISH_CUE=""
const GOAL="One shot: aim for the head!"
const CUE="Hold the target · Drag to aim · Release"
const SCENE=preload("res://scripts/minigames/archer_scene.gd")
const EYE=Vector3(0,2.15,0)
const LENS=760.0
const HORIZON=470.0
# The button the bow is raised from, on the screen.
const BUTTON=Vector2(360,1050)
const BUTTON_RADIUS=88.0
const BUTTON_REACH=128.0
# Distance down the range in world units, by tiles, from its near to far end.
const DISTANCE=[[33.0,39.0],[45.0,53.0]]
# How far the enemy strays either side of the lane.
const LANE=1.7
const PACE=1.15
# Where the sight aims on each class: the chest, or the rider's.
const CHEST=[1.05,1.32,1.1,1.05,1.05,1.05]
const HOVER=1.3
# The sight's zoom by tiles, how long it takes to raise, and where it centers.
# It stays wide, so the enemy is a small mark from the archer's own eye.
const SCOPE_ZOOM=[2.1,2.5]
const RAISE_TIME=.22
const SCOPE_SPOT=Vector2(360,640)
# Bow sway in world units at the target. It is plain from the moment the bow is
# up, and grows steadily the longer the draw is held, to TIRED times as much.
const SWAY=.78
const SWAY_PACE=1.55
const STEADY=.6
const TIRED=1.7
const FATIGUE=3.4
# The bow stands at the lower left of the view, as in the trick shot, clear of
# the crosshair: its grip at this screen point and depth, its arrow pointing
# along the line of sight through the crosshair. The arrow leaves from there and
# rises a little on the way.
const BOW_SCREEN=Vector2(150,1110)
const BOW_DEPTH=.9
# The nocked arrow is a little shorter than a flying one, and sits this far
# along it in front of the grip.
const NOCKED_LENGTH=.9
const NOCKED_REST=.55
const ARC=.011
const ARROW_LENGTH=.82
const FLIGHT=[.62,.72]
# The chase camera's zoom, and the share of the flight it takes to settle in.
const CHASE_ZOOM=1.3
const CHASE_EASE=.35
const SHOT_HANDOFF=.60
# Endless Practice: every headshot sets up the next shot, a little harder, and anything
# else ends the run. Each headshot moves the enemy this much further off, to FARTHEST,
# where the groves still leave the lane clear, and paces, sways and strays more, to caps.
const NEXT_SHOT_PAUSE=.85
const FARTHER=2.5
const FARTHEST=58.0
const QUICKER=.08
const QUICKEST=1.8
const SHAKIER=.07
const SHAKIEST=1.7
const WIDER=.08
const WIDEST=1.4
var view=View.new(EYE,LENS,HORIZON)
# Seconds left watching a headshot land before the next shot is set up.
var between=0.0
var distance=27.0
var enemy=Vector3.ZERO
var hover=0.0
var hold_time=0.0
var flight_time=0.0
var flight_progress=0.0
var follow_zoom=1.0
var follow_center=CANVAS_CENTER
var release_zoom=1.0
var release_center=CANVAS_CENTER
var goal_phase=0.0
var goal=Vector2.ZERO
var shot=false
var target_scale=1.0
var aim=Vector2(360,600)
var aim_origin=aim
# 0 with the bow lowered, 1 looking down the sight.
var scope=0.0
var sway_time=0.0
var launch=Vector3.ZERO
var strike=Vector3.ZERO
var tip=Vector3.ZERO
var ball=Vector2.ZERO
# What the shot scores, decided as it leaves the bow.
var released_grade=0
var released_part=""

func prepare():
	super()
	reset_lens()
	set_target()
	ball=view.project(nocked_tip(1.0,CANVAS_CENTER))

# Where the enemy stands and paces, and where the sight starts, for one shot.
func set_target():
	var span=DISTANCE[shot_range-2]
	distance=minf(FARTHEST,arcade.rng.randf_range(span[0],span[1])+streak()*FARTHER)
	hover=HOVER if arcade.victim.k==2 else 0.0
	goal_phase=arcade.rng.randf_range(0,TAU)
	update_goal()
	aim=scope_focus()
	aim_origin=aim
	sway_time=arcade.rng.randf_range(3.0,9.0)

# How much harder each headshot of an endless run makes the next. 1 otherwise.
func harder(step,most):
	return minf(most,1.0+streak()*step)

# Endless Practice, after a headshot: the bow comes down, the view goes back to the
# archer's eye, and the enemy walks on from somewhere new, with a fresh clock.
func next_shot():
	between=0.0
	shot=false
	flight_time=0.0
	flight_progress=0.0
	scope=0.0
	hold_time=0.0
	held=false
	arcade.t=0
	released_grade=0
	released_part=""
	follow_zoom=1.0
	follow_center=CANVAS_CENTER
	reset_lens()
	arcade.fx.history.clear()
	set_target()
	update_view()
	ball=view.project(nocked_tip(1.0,CANVAS_CENTER))
	if scene: scene.next_target()

func chest():
	return CHEST[arcade.victim.k]*MODEL_SCALE[arcade.victim.k]

# The enemy turns a little as it paces the lane.
func enemy_yaw():
	return .49*cos(goal_phase)-.13

func update_goal():
	var lift=hover+.16*sin(goal_phase*2.4) if hover>0 else 0.0
	enemy=Vector3(sin(goal_phase)*LANE*harder(WIDER,WIDEST),lift,EYE.z-distance)
	goal=view.project(enemy+Vector3.UP*chest())
	target_scale=view.pixels(distance)*model_scale/100.0
	feet=view.project(enemy)
	size=target_scale
	figure_yaw=enemy_yaw()

func target_spot():
	return Vector3(0,0,enemy.z)

func target_ground():
	return view.project(Vector3(enemy.x,0,enemy.z)).y

# The middle of the lane at chest height, where the sight settles.
func scope_focus():
	return view.project(Vector3(0,hover+chest(),EYE.z-distance))

# Past the range's far end, an endless run's sight closes in partway, so a far enemy
# is smaller but still a fair mark.
func scope_zoom():
	var far=DISTANCE[shot_range-2][1]
	return SCOPE_ZOOM[shot_range-2]*lerpf(1.0,maxf(1.0,distance/far),.5)

# The sway, in canvas pixels. It comes in as the bow comes up. Its clock starts
# partway through, so the first moments already drift instead of sitting still.
func sway():
	var t=sway_time*SWAY_PACE
	var tired=lerpf(STEADY,TIRED,clampf(hold_time/FATIGUE,0,1))
	var amount=SWAY*view.pixels(distance)*(1.0-minf(.5,arcade.skill*.03))*smoothstep(0,1,scope)*tired*harder(SHAKIER,SHAKIEST)*arcade.ease_pace()
	return Vector2(.8*sin(t*1.37)+.35*sin(t*2.9),.6*sin(t*1.03)+.3*sin(t*2.3))*amount

# Where the crosshair is, sway and all. A loosed shot holds its point.
func sight():
	return aim if shot or flight_progress>0 else aim+sway()

# What the crosshair is on right now.
func aim_grade():
	return judge(sight())[0]

# A loosed shot keeps the grade it left the bow with.
func shot_grade():
	return released_grade if shot or flight_progress>0 else aim_grade()

func live_grade():
	if between>0: return 3
	if arcade.down: return aim_grade()
	# Between shots, an endless run shows how far it has come.
	if arcade.endless and not shot: return arcade.grade()
	return shot_grade() if shot else 0

func on_grade_up():
	pass

func score_fx(p):
	var fx=arcade.fx
	fx.impact=.35
	fx.burst(p,fx.GOLD,26,1.22/follow_zoom)
	fx.wave(p,fx.WHITE,152/follow_zoom,.29,13/follow_zoom)
	fx.wave(p,fx.GOLD,168/follow_zoom,.43,6/follow_zoom,41/follow_zoom)

# Raise the bow. A point, if given, puts the crosshair there.
func charge_at(p=null):
	arcade.down=true
	held=true
	hold_time=0
	if p!=null: aim=p
	aim_origin=aim
	if scene: scene.aim_bow()

# The crosshair stays inside the sight.
func move_aim(delta):
	var reach=Vector2(330,560)/scope_zoom()
	var focus=scope_focus()
	aim=(aim+delta).clamp(focus-reach,focus+reach)

# The pointer that puts the crosshair on a point, for a drag that began at `press`.
func finger_for(point,press=BUTTON):
	return press+(point-aim_origin)*scope_zoom()

func fire(endpoint):
	if shot or not arcade.down or arcade.result>=0: return
	# Freeze the shot at release, with what it will hit.
	aim=endpoint
	var verdict=judge(aim)
	released_grade=verdict[0]
	released_part=verdict[1]
	arcade.down=false
	release_zoom=follow_zoom
	release_center=follow_center
	launch=nocked_tip(follow_zoom,follow_center,0.0,aim)
	chase_from=lens.eye
	strike=view.unproject(aim,distance)
	tip=launch
	ball=view.project(launch)
	flight_time=0
	shot=true
	if scene: scene.fired()
	var fx=arcade.fx
	fx.action=.22
	fx.history.clear()
	trail_point(view,launch)
	arcade.sound.emit("release")

# The way the line of sight runs through the crosshair: the nocked arrow points
# along it, so on screen it points straight at the crosshair from any spot.
func aim_direction(at=null):
	return (view.unproject(sight() if at==null else at,1.0)-view.eye).normalized()

# The bow's grip, `drop` pixels below its place as it comes up.
func bow_grip(zoom,center,drop=0.0):
	return view.anchor(BOW_SCREEN+Vector2(-drop*.3,drop),BOW_DEPTH,zoom,center)

func nocked_tip(zoom,center,drop=0.0,at=null):
	return bow_grip(zoom,center,drop)+aim_direction(at)*ARROW_LENGTH*NOCKED_LENGTH*NOCKED_REST

func arrow_visible():
	return shot or (not arcade.practice and arcade.result>=0 and flight_progress>0)

func arrow_point(u):
	return launch.lerp(strike,u)+Vector3.UP*ARC*distance*4.0*u*(1.0-u)

func arrow_direction(u=flight_progress):
	return (strike-launch)+Vector3.UP*ARC*distance*4.0*(1.0-2.0*u)

func follow_arrow(u):
	flight_progress=u
	tip=arrow_point(u)
	ball=aim if u>=1.0 else view.project(tip)
	# The camera leaves the archer's eye and chases the arrow, keeping where it will
	# strike in the middle of the view. It never feeds back into scoring.
	var ease=smoothstep(0.0,CHASE_EASE,u)
	chase(tip,arrow_direction(u),ease,enemy.z)
	var from=CANVAS_CENTER+(aim-release_center)*release_zoom
	frame_on(strike,from.lerp(SCOPE_SPOT,ease),lerpf(release_zoom,CHASE_ZOOM,ease))
	if arrow_visible():
		trail_point(view,tip-arrow_direction(u).normalized()*ARROW_LENGTH)

# While the bow is up, the view closes in on the lane, swaying with the bow.
func update_view():
	var ease=smoothstep(0.0,1.0,scope)
	var zoom=lerpf(1.0,scope_zoom(),ease)
	var focus=scope_focus()
	follow_zoom=zoom
	follow_center=focus-(focus.lerp(SCOPE_SPOT,ease)-CANVAS_CENTER)/zoom+sway()*.5

func update(dt,_step):
	if between>0:
		between-=dt
		if between<=0: next_shot()
		return
	if not shot:
		goal_phase+=dt*PACE*harder(QUICKER,QUICKEST)
		update_goal()
		scope=move_toward(scope,1.0 if arcade.down else 0.0,dt/RAISE_TIME)
		if arcade.down:
			hold_time+=dt
			sway_time+=dt
		update_view()
		return
	flight_time+=dt
	var duration=FLIGHT[shot_range-2]
	var end=1.0 if arcade.practice else SHOT_HANDOFF
	follow_arrow(minf(end,flight_time/duration))
	if flight_progress<end: return
	shot=false
	var points=shot_grade()
	# Only Practice has a local impact. In battle the map owns the hit and reaction.
	var mark=lens.project(strike)
	if arcade.endless:
		# A headshot counts one and sets up the next. Anything else ends the run.
		if points==3:
			arcade.award(mark,1)
			between=NEXT_SHOT_PAUSE
			return
		if points and scene: scene.reward()
		arcade.fx.fail(mark)
		arcade.cue.emit("impact",.78)
		arcade.stop()
		return
	if not arcade.practice:
		arcade.score=points
	elif points:
		arcade.award(mark,points)
	else:
		arcade.fx.fail(mark)
		arcade.cue.emit("impact",.78)
	arcade.stop()

# A shot already in the air still decides the round.
func on_timeout():
	if not shot and between<=0: arcade.stop()

func finish_pause():
	if not arcade.practice and flight_progress>0: return 0.0
	return super()

func advance_finish(_dt):
	if flight_progress>0 and not arcade.practice:
		# Keep closing the distance through the reveal, stopping short of contact.
		follow_arrow(lerpf(SHOT_HANDOFF,.87,minf(1,arcade.finish_time/arcade.BLEND_TIME)))

# A tap during the fade-in could charge or fire at a target not yet in view.
func ignores_press():
	return shot or arcade.down or arcade.entering or between>0

func on_button(p):
	return p.distance_to(BUTTON)<=BUTTON_REACH

# Holding the target button during the briefing goes straight to aiming.
func plays_through_briefing(p):
	return on_button(p)

func draw_over_briefing():
	draw_button()

# Only the target button raises the bow.
func press_at(p):
	if not on_button(p):
		arcade.down=false
		return
	charge_at()

func release_at(p):
	if not arcade.down or shot: return
	# A quick tap is a slip, not a shot: the bow comes back down.
	if hold_time<MIN_HOLD:
		cancel_draw()
		forgive_tap()
		return
	# The finger's last position counts, even with no motion before it lifts.
	drag_to(p)
	fire(sight())

func cancel_draw():
	arcade.down=false
	hold_time=0
	if scene: scene.relax()

# The crosshair follows the finger's movement, not its place, so the finger never
# covers it. Moves are finer through the sight.
func drag_to(p):
	aim=aim_origin
	move_aim((p-arcade.press)/scope_zoom())

func focus_lost():
	if arcade.down: cancel_draw()

func apply_camera(canvas=arcade):
	if follow_zoom>1.0001 or follow_center!=CANVAS_CENTER:
		canvas.draw_set_transform(CANVAS_CENTER-follow_center*follow_zoom,0,Vector2.ONE*follow_zoom)

func flying():
	return shot or (arcade.result>=0 and flight_progress>0 and flight_progress<1)

func draw_behind():
	var raised=smoothstep(0.0,1.0,scope)
	# The sight's shade lifts as the camera leaves the archer's eye.
	var shade=raised if flight_progress<=0 else 1.0-smoothstep(0.0,CHASE_EASE,flight_progress)
	var mark=lens.project(strike)
	on_screen(true)
	if shade>0: draw_sight_shade(shade)
	if flying():
		var goal_screen=CANVAS_CENTER+(mark-follow_center)*follow_zoom
		draw_speed_lines(goal_screen,1.0-.5*flight_progress)
	on_screen(false)
	if flying(): draw_landing(mark,shot_grade(),follow_zoom)
	draw_trail(lens,arcade.RESULT_COLORS[shot_grade()],follow_zoom)

# A soft dark ring closes in around the sight: clear inside, then a smooth fall
# into shade toward the corners.
func draw_sight_shade(amount):
	const SIDES=48
	var inner=lerpf(620.0,330.0,amount)
	var rings=[[inner,0.0],[inner+230.0,.42*amount],[inner+900.0,.62*amount]]
	for band in 2:
		var from=rings[band]
		var to=rings[band+1]
		for i in SIDES:
			var a=Vector2.RIGHT.rotated(i*TAU/SIDES)
			var b=Vector2.RIGHT.rotated((i+1)*TAU/SIDES)
			var near=Color(arcade.NAVY,from[1])
			var far=Color(arcade.NAVY,to[1])
			arcade.draw_primitive(PackedVector2Array([SCOPE_SPOT+a*from[0],SCOPE_SPOT+b*from[0],SCOPE_SPOT+b*to[0],SCOPE_SPOT+a*to[0]]),PackedColorArray([near,near,far,far]),PackedVector2Array())

func draw():
	if shot or between>0: return
	var zoom=follow_zoom
	if arcade.down:
		# The crosshair takes the color of what it is on.
		var color=arcade.RESULT_COLORS[aim_grade()]
		var p=sight()
		for i in 4:
			var dir=Vector2.RIGHT.rotated(i*PI*.5)
			var ends=[p+dir*12/zoom,p+dir*34/zoom]
			arcade.stroke(ends,arcade.INK,9/zoom)
			arcade.stroke(ends,color,4/zoom)
		arcade.draw_circle(p,6/zoom,arcade.INK)
		arcade.draw_circle(p,3/zoom,arcade.MILK)
		return
	on_screen(true)
	draw_button()
	on_screen(false)

# The button the bow is raised from, breathing gently until it's held.
func draw_button():
	var breath=.5+.5*sin(arcade.fx.clock*3.4)
	var fade=1.0-smoothstep(0.0,1.0,scope)
	arcade.draw_arc(BUTTON,BUTTON_RADIUS+10+8*breath,0,TAU,64,Color(arcade.MILK,(.28+.2*breath)*fade),5,true)
	arcade.draw_circle(BUTTON,BUTTON_RADIUS,Color(arcade.NAVY,.72*fade))
	arcade.draw_arc(BUTTON,BUTTON_RADIUS-3,0,TAU,64,Color(arcade.MILK,.9*fade),5,true)
	arcade.icon("target",BUTTON.x,BUTTON.y,2.1,Color(arcade.MILK,fade))
