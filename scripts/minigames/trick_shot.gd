extends "res://scripts/minigames/ranged_game.gd"

# Drag away from the enemy to angle and power one arcing shot, then release.
# The head is a Crit, the body a Hit, and limbs or a near miss a Glance.
#
# The arrow flies into the screen, so it can only touch the enemy on reaching
# its depth. Testing the whole 2D path would stop every rising shot at the legs.
const GOALS=[1,2,3]
const LIMIT=12.0
const FINISH_LENGTH=.74
const REWARD="impact"
const FINISH_CUE=""
const GOAL="Hit your foe and aim for the head"
const CUE="Drag back and release"
const PC_CUE="WASD aim  ·  Hold and release Space"
const SCENE=preload("res://scripts/minigames/trick_shot_scene.gd")
const LAUNCH=Vector2(230,1130)
const GRAVITY=2200.0
# A full pull can reach the highest head at either distance, even hovering.
const MAX_PULL=240.0
const MIN_PULL=45.0
const PULL_SPEED=8.6
# Seconds for the arrow to reach the enemy, by distance.
const ARRIVAL=[.60,.72]
# The camera looks from the left of the path, so a shot crosses the view and its
# arc is plain to see. Everything here is in canvas pixels, with the path at PATH_X.
const PAN=110.0
const PATH_X=470.0
# How much the camera closes in on the enemy, by distance, as the arrow flies.
const FOLLOW_ZOOM=[.7,1.4]
# How far the camera may look from the enemy toward where the shot will land.
const FOLLOW_LOOK=120.0
# In battle, the map takes over at this share of the flight, and carries the arrow
# on to the hit. So the hit is only ever seen there.
const SHOT_HANDOFF=.6
const HANDOFF_END=.87
# The arrow stays inside this part of the canvas, whatever the camera does.
const FOLLOW_FRAME=Rect2(30,170,660,1200)
# The trajectory's color by share of a full pull.
const POWER_COLORS=[Color("ffffff"),Color("ffe75c"),Color("ff9a2e"),Color("f53d33")]
# A miss keeps flying this long past the enemy.
const OVERSHOOT=.18
# The share of the flight the guide shows. Enough to read the angle, not the landing.
const GUIDE_SHARE=.6
const NEAR_MISS=.38
const SKULL_RIM=.16
const KEY_PULL=Vector2(30,-190)
const YAW=-.3
# Measured from each enemy model's bones through its walk, in world units from
# the feet, facing YAW. The model at scale 1 draws 100 pixels per unit. Head is
# x, y and radius, tighter than the skull: these big heads would otherwise make
# a Crit easier than a Hit, so the rest of the skull is a Hit instead. Core and each
# limb are capsules: two points and a radius. Vital is more capsules that score a Hit.
const HUMANOID={
	"head":Vector3(-.20,1.55,.36),
	"core":[Vector2(0,.42),Vector2(-.03,.92),.33],
	"limbs":[[Vector2(.20,1.00),Vector2(.56,.82),.15],[Vector2(-.22,1.00),Vector2(-.66,.84),.15],[Vector2(.16,.46),Vector2(.16,.10),.16],[Vector2(-.16,.46),Vector2(-.16,.10),.16]],
}
const FLIER={
	"head":Vector3(-.02,1.80,.36),
	"core":[Vector2(0,.50),Vector2(0,1.08),.33],
	"limbs":[[Vector2(.20,1.16),Vector2(.74,1.07),.17],[Vector2(-.22,1.16),Vector2(-.78,1.07),.17],[Vector2(.16,.57),Vector2(.17,.24),.16],[Vector2(-.17,.57),Vector2(-.19,.30),.16]],
}
# The horse comes straight at the camera, its head in front of the rider. The rider
# and the horse's head are worth a Hit, and the rest of the horse a Glance.
const MOUNTED={
	"head":Vector3(-.05,2.10,.33),
	"core":[Vector2(.12,1.30),Vector2(.12,1.68),.30],
	"vital":[[Vector2(-.29,1.27),Vector2(-.29,1.69),.26]],
	"limbs":[[Vector2(-.26,1.02),Vector2(.26,1.02),.26],[Vector2(-.33,.72),Vector2(-.33,.30),.19],[Vector2(.33,.72),Vector2(.33,.30),.19],[Vector2(0,.72),Vector2(0,.30),.24],[Vector2(-.60,1.42),Vector2(-.95,1.22),.12]],
}
const FIGURES=[HUMANOID,MOUNTED,FLIER,HUMANOID,HUMANOID,HUMANOID]
var figure
var center_x=400.0
var sway=0.0
var phase=0.0
var ground=760.0
var size=1.0
var feet=Vector2.ZERO
var pull=Vector2.ZERO
var ball=LAUNCH
var velocity=Vector2.ZERO
var flying=false
var stuck=false
var flight_time=0.0
var arrival=.55
# What the shot struck: head, core, limb or near. Empty for a clean miss.
var struck=""
# Where the shot in the air will land, and what it will score.
var landing=Vector2.ZERO
var landing_grade=0
var follow_zoom=1.0
var follow_center=Vector2(360,700)
var follow_focus=Vector2(360,700)
var handoff_time=0.0

func prepare():
	super()
	figure=FIGURES[arcade.victim.k]
	var far=shot_range>2
	ground=565.0 if far else 760.0
	size=(.56 if far else 1.02)*(.81 if arcade.victim.k==1 else 1.0)
	sway=55.0 if far else 90.0
	arrival=ARRIVAL[1 if far else 0]
	center_x=PATH_X+arcade.rng.randf_range(-30,30)
	phase=arcade.rng.randf_range(0,TAU)
	update_target()

func update_target():
	var hover=(130+16*sin(phase*2.4))*size if arcade.victim.k==2 else 0.0
	feet=Vector2(center_x+sin(phase)*sway,ground-hover)

func to_screen(point):
	return feet+Vector2(point.x,-point.y)*size*100

func head_center():
	return to_screen(Vector2(figure.head.x,figure.head.y))

func head_radius():
	return figure.head.z*size*100+arcade.skill*1.5

func capsule_gap(p,capsule):
	var a=to_screen(capsule[0])
	var b=to_screen(capsule[1])
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))-capsule[2]*size*100

# The best part of the figure touching this point. 3 head, 2 core, 1 limb.
func part_at(p):
	var from_head=p.distance_to(head_center())
	if from_head<=head_radius(): return 3
	if from_head<=head_radius()+SKULL_RIM*size*100 or capsule_gap(p,figure.core)<=0: return 2
	for vital in figure.get("vital",[]):
		if capsule_gap(p,vital)<=0: return 2
	for limb in figure.limbs:
		if capsule_gap(p,limb)<=0: return 1
	return 0

func distance_to_figure(p):
	var gap=minf(p.distance_to(head_center())-head_radius(),capsule_gap(p,figure.core))
	for vital in figure.get("vital",[]):
		gap=minf(gap,capsule_gap(p,vital))
	for limb in figure.limbs:
		gap=minf(gap,capsule_gap(p,limb))
	return gap

func power():
	return pull.length()/MAX_PULL

func power_color():
	var scaled=clampf(power(),0,1)*(POWER_COLORS.size()-1)
	var band=mini(int(scaled),POWER_COLORS.size()-2)
	return POWER_COLORS[band].lerp(POWER_COLORS[band+1],scaled-band)

func pull_ready():
	return pull.length()>=MIN_PULL and pull.y<0

func launch_velocity():
	return pull*PULL_SPEED

func guide_point(time):
	return LAUNCH+launch_velocity()*time+Vector2(0,.5*GRAVITY*time*time)

func guide_time():
	return arrival*(GUIDE_SHARE+arcade.skill*.02)

# Where a pull puts the arrow when it reaches the enemy.
func arrival_point(from_pull):
	return LAUNCH+from_pull*PULL_SPEED*arrival+Vector2(0,.5*GRAVITY*arrival*arrival)

# The grade and part for an arrow arriving at this point.
func judge(p):
	var part=part_at(p)
	if part>0: return [part,["","limb","core","head"][part]]
	if distance_to_figure(p)<=NEAR_MISS*size*100: return [1,"near"]
	return [0,""]

func arrow_visible():
	return flying or stuck

# The arrow foreshortens as it flies away from the camera.
func arrow_length():
	return lerpf(146.0,42.0,clampf(flight_time/arrival,0,1))

func start_pull():
	arcade.down=true
	if scene: scene.draw_bow()

func release_shot():
	arcade.down=false
	if not pull_ready():
		pull=Vector2.ZERO
		if scene: scene.relax()
		return
	flying=true
	landing=arrival_point(pull)
	landing_grade=judge(landing)[0]
	var middle=to_screen(Vector2(0,1.0))
	follow_focus=middle+(landing-middle).limit_length(FOLLOW_LOOK)
	ball=LAUNCH
	velocity=launch_velocity()
	flight_time=0.0
	if scene: scene.fired()
	var fx=arcade.fx
	fx.action=.22
	fx.history.clear()
	fx.history.append([LAUNCH,0.0])
	fx.wave(LAUNCH,arcade.MILK,69,.21,6)
	arcade.sound.emit("release")

func land(points,part):
	flying=false
	struck=part
	if points>0:
		stuck=true
		arcade.award(ball,points)
	else:
		# A short shot sticks in the ground. A long one flies out of sight.
		stuck=ball.y>feet.y
		arcade.fx.fail(ball)
		arcade.cue.emit("impact",.78)
	arcade.stop()

func update(dt,_step):
	if not flying:
		phase+=dt*.8
		update_target()
		return
	var arriving=flight_time<arrival
	flight_time+=dt
	# Only Practice has a local impact. In battle the map owns the hit and reaction.
	if not arcade.practice and flight_time>=arrival*SHOT_HANDOFF:
		fly_to(flight_time)
		update_follow()
		handoff_time=flight_time
		arcade.score=landing_grade
		arcade.stop()
		return
	if arriving and flight_time>=arrival:
		fly_to(arrival)
		var verdict=judge(ball)
		if verdict[0]>0 or ball.y>feet.y:
			land(verdict[0],verdict[1])
			return
	if flight_time>=arrival+OVERSHOOT:
		fly_to(arrival+OVERSHOOT)
		land(0,"")
		return
	fly_to(flight_time)
	update_follow()
	arcade.fx.history.append([ball,0.0])

func fly_to(time):
	ball=guide_point(time)
	velocity=launch_velocity()+Vector2(0,GRAVITY*time)

# Closes in around a point that holds its place on screen, as long as the arrow
# stays in frame. The camera never feeds back into scoring.
func update_follow():
	var close=smoothstep(0.0,1.0,flight_time/arrival)
	var wanted=1.0+close*FOLLOW_ZOOM[1 if shot_range>2 else 0]
	follow_zoom=clampf(wanted,1.0,maxf(1.0,zoom_that_fits(ball)))
	follow_center=follow_focus.lerp(Vector2(360,700),1.0/follow_zoom)

func zoom_that_fits(p):
	var away=p-follow_focus
	var fit=INF
	if away.x>0: fit=minf(fit,(FOLLOW_FRAME.end.x-follow_focus.x)/away.x)
	elif away.x<0: fit=minf(fit,(FOLLOW_FRAME.position.x-follow_focus.x)/away.x)
	if away.y>0: fit=minf(fit,(FOLLOW_FRAME.end.y-follow_focus.y)/away.y)
	elif away.y<0: fit=minf(fit,(FOLLOW_FRAME.position.y-follow_focus.y)/away.y)
	return fit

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
	arcade.fx.history.append([ball,0.0])

# A shot in the air still decides the round.
func on_timeout():
	if not flying: arcade.stop()

func on_grade_up():
	pass

func score_fx(p):
	var fx=arcade.fx
	var crit=arcade.score>=3
	fx.impact=.35 if crit else .18
	fx.burst(p,fx.GOLD if crit else fx.WHITE,26 if crit else 12,1.22 if crit else .8)
	fx.wave(p,fx.WHITE,152 if crit else 96,.29,13 if crit else 8)
	if crit: fx.wave(p,fx.GOLD,168,.43,6,41)

# A flick during the fade-in could fire at a target not yet in view.
func ignores_press():
	return flying or arcade.down or arcade.entering

func press_at(_p):
	pull=Vector2.ZERO
	start_pull()

func drag_to(p):
	pull=(arcade.press-p).limit_length(MAX_PULL)

func release_at(p):
	pull=(arcade.press-p).limit_length(MAX_PULL)
	release_shot()

func accepts_key(_key):
	return not flying and not arcade.entering

func takes_keys_while_down():
	return arcade.keyboard

func key_pressed(key,dir):
	if pull==Vector2.ZERO: pull=KEY_PULL
	if key==KEY_SPACE:
		if not arcade.down: start_pull()
	else:
		pull=(pull+dir*6.0).limit_length(MAX_PULL)

func key_released(key):
	if arcade.keyboard and key==KEY_SPACE and arcade.keys.has(key) and arcade.down:
		release_shot()

func keyboard_tick(axis,dt):
	if not flying:
		pull=(pull+axis*220*dt).limit_length(MAX_PULL)

func focus_lost():
	if arcade.down:
		arcade.down=false
		pull=Vector2.ZERO
		if scene: scene.relax()

# The trail ends at the fletching. This canvas draws over the 3D arrow.
func apply_camera():
	if follow_zoom>1.0:
		arcade.draw_set_transform(Vector2(360,700)-follow_center*follow_zoom,0,Vector2.ONE*follow_zoom)

func draw_behind():
	if flying and flight_time<arrival: draw_landing(landing,landing_grade,follow_zoom)
	var history=arcade.fx.history
	var tail=velocity.normalized()*arrow_length()
	for i in range(1,history.size()):
		var u=clampf(1.0-history[i][1]/.22,0,1)
		if u<=0: continue
		var a=history[i-1][0]-tail
		var b=history[i][0]-tail
		arcade.draw_line(a,b,Color(arcade.fx.GOLD,.67*u),u*12+1,true)
		arcade.draw_line(a,b,Color(arcade.fx.WHITE,.95*u),u*4+1,true)

func draw():
	if flying: return
	var color=power_color()
	if arcade.down and not arcade.keyboard:
		# The band stretches from where the touch began to the finger.
		var finger=arcade.press-pull
		arcade.draw_arc(arcade.press,22,0,TAU,28,Color(arcade.INK,.72),6,true)
		arcade.draw_arc(arcade.press,22,0,TAU,28,arcade.MILK,3,true)
		arcade.stroke([arcade.press,finger],Color(arcade.INK,.62),9)
		arcade.stroke([arcade.press,finger],arcade.MILK,4)
		arcade.draw_circle(finger,13,arcade.INK)
		arcade.draw_circle(finger,8,color)
	if pull_ready() and (arcade.down or arcade.keyboard):
		draw_ribbon(color)

# A flat ribbon that narrows with distance and fades before the landing.
func draw_ribbon(color):
	const STEPS=22
	var end=guide_time()
	var left=PackedVector2Array()
	var right=PackedVector2Array()
	var shades=PackedColorArray()
	var edges=PackedColorArray()
	for i in STEPS+1:
		var u=float(i)/STEPS
		var time=end*(.05+.95*u)
		var at=guide_point(time)
		var along=(launch_velocity()+Vector2(0,GRAVITY*time)).normalized()
		var side=along.orthogonal()*lerpf(21.0,7.0,u)
		left.append(at+side)
		right.append(at-side)
		var fade=1.0-u*u*.9
		shades.append(Color(color,.86*fade))
		edges.append(Color(arcade.INK,.5*fade))
	arcade.draw_polyline_colors(left,edges,3.0,true)
	arcade.draw_polyline_colors(right,edges,3.0,true)
	for i in STEPS:
		# A primitive, because a quad at the top of the arc can fold and defeat triangulation.
		arcade.draw_primitive(PackedVector2Array([left[i],left[i+1],right[i+1],right[i]]),PackedColorArray([shades[i],shades[i+1],shades[i+1],shades[i]]),PackedVector2Array())