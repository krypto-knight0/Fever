extends "res://scripts/minigames/ranged_game.gd"

# Hold to charge, then release with the aim on a moving target.
const GOALS=[1,2,3]
const LIMIT=12.0
const FINISH_LENGTH=.39
const REWARD="impact"
const FINISH_CUE=""
const GOAL="One shot: land it on the target"
const CUE="Hold to charge · Release on target"
const PC_CUE="WASD aim  ·  Hold and release Space"
const SCENE=preload("res://scripts/minigames/archer_scene.gd")
const LAUNCH=Vector2(354,1130)
const SHOT_HANDOFF=.60
const HIT_POWER=.45
const CRIT_POWER=.94
var ball=LAUNCH
var hold_time=0.0
var flight_time=0.0
var flight_progress=0.0
var follow_zoom=1.0
var follow_center=Vector2(360,700)
var goal_phase=0.0
var goal=Vector2.ZERO
var shot=false
var target_scale=1.0
var aim=Vector2(360,790)

func prepare():
	super()
	target_scale=.58 if shot_range==2 else .41
	goal_phase=arcade.rng.randf_range(0,TAU)
	update_goal()

func target_ground():
	return (483.0 if shot_range==2 else 445.0)+111*target_scale

func update_goal():
	var lift=(216+26*sin(goal_phase*2.4))*target_scale if arcade.victim.k==2 else 0.0
	goal=Vector2(360+sin(goal_phase)*166*target_scale,target_ground()-111*target_scale-lift)

func critical_radius():
	return hit_radius()*.5

func hit_radius():
	return 81.0*target_scale+arcade.skill*1.5

func charge_time():
	return maxf(.95,1.64-arcade.skill*.045)

func power():
	return minf(1.0,hold_time/charge_time())

func overcharge_time():
	return CRIT_POWER*charge_time()+.27+.02*arcade.skill

func attack_radius():
	return lerpf(hit_radius(),critical_radius(),smoothstep(0,CRIT_POWER,power()))

func shot_grade():
	if goal.distance_to(aim)>hit_radius(): return 0
	if hold_time>=overcharge_time() or power()<HIT_POWER: return 1
	if power()>=CRIT_POWER and goal.distance_to(aim)<=critical_radius(): return 3
	return 2

func live_grade():
	return shot_grade() if arcade.down or shot else 0

func tier_progress(tier):
	if not (arcade.down or shot) or tier==0 or hold_time>=overcharge_time(): return 0.0
	match tier:
		1: return clampf(power()/HIT_POWER,0,1)
		2:
			if goal.distance_to(aim)>critical_radius(): return 0.0
			return clampf(inverse_lerp(HIT_POWER,CRIT_POWER,power()),0,1)
		3: return clampf(inverse_lerp(overcharge_time(),CRIT_POWER*charge_time(),hold_time),0,1)
	return 0.0

# Crit stays in reserve until the shot lands, so a live one reads as a Glance
# filling toward Crit.
func gauge_tier(tier):
	return 1 if tier==3 and arcade.result<0 else tier

func on_grade_up():
	pass

func score_fx(p):
	var fx=arcade.fx
	fx.impact=.35
	fx.burst(p,fx.GOLD,26,1.22)
	fx.wave(p,fx.WHITE,152,.29,13)
	fx.wave(p,fx.GOLD,168,.43,6,41)

func charge_fraction():
	return minf(1.0,hold_time/(overcharge_time()+.38))

func charge_at(p):
	arcade.down=true
	hold_time=0
	aim=p
	if scene: scene.aim_bow()

func move_aim(delta):
	aim=(aim+delta).clamp(Vector2(8,156),Vector2(712,1392))

func fire(endpoint):
	if shot or not arcade.down or arcade.result>=0: return
	# Freeze both positions at release. Charge only changes the grade and timing.
	aim=endpoint
	arcade.down=false
	ball=LAUNCH
	flight_time=0
	shot=true
	if scene: scene.fired()
	var fx=arcade.fx
	fx.action=.22
	fx.history.clear()
	fx.history.append([LAUNCH,0.0])
	fx.wave(LAUNCH,arcade.MILK,69,.21,6)
	arcade.sound.emit("release")

func arrow_visible():
	return shot or (not arcade.practice and arcade.result>=0 and flight_progress>0)

func follow_arrow(u):
	flight_progress=u
	ball=aim if u>=1.0 else LAUNCH.lerp(aim,u)
	# Dolly along the frozen shot. The camera never feeds back into scoring.
	var follow=smoothstep(0.0,1.0,u)
	follow_zoom=1.0+follow*(1.34 if shot_range==2 else 1.81)
	# Zoom around the opponent's release position so it stays on the same pixel.
	follow_center=goal.lerp(Vector2(360,700),1.0/follow_zoom)
	if arrow_visible():
		arcade.fx.history.append([ball,0.0])

func update(dt,_step):
	if not shot:
		goal_phase+=dt*1.32
		update_goal()
		if arcade.down: hold_time+=dt
		return
	flight_time+=dt
	var duration=.56+.08*(shot_range-2)+.06*(1.0-power())
	var end=1.0 if arcade.practice else SHOT_HANDOFF
	follow_arrow(minf(end,flight_time/duration))
	if flight_progress<end: return
	shot=false
	var points=shot_grade()
	# Only Practice has a local impact. In battle the map owns the hit and reaction.
	if not arcade.practice:
		arcade.score=points
	elif points:
		arcade.award(aim,points)
	else:
		arcade.fx.fail(aim)
		arcade.cue.emit("impact",.78)
	arcade.stop()

# A shot already in the air still decides the round.
func on_timeout():
	if not shot: arcade.stop()

func finish_pause():
	if not arcade.practice and flight_progress>0: return 0.0
	return super()

func advance_finish(_dt):
	if flight_progress>0 and not arcade.practice:
		# Keep closing the distance through the reveal, stopping short of contact.
		follow_arrow(lerpf(SHOT_HANDOFF,.87,minf(1,arcade.finish_time/arcade.BLEND_TIME)))

# A tap during the fade-in could charge or fire at a target not yet in view.
func ignores_press():
	return shot or arcade.down or arcade.entering

func press_at(p):
	charge_at(p)

func release_at(p):
	fire(p)

func drag_to(p):
	aim=p

func accepts_key(_key):
	return not shot and not arcade.entering

func takes_keys_while_down():
	return arcade.keyboard

func key_pressed(key,dir):
	if key==KEY_SPACE:
		if not arcade.down: charge_at(aim)
	else:
		move_aim(dir*6.0)
		arcade.repeat_delay=.095

func key_released(key):
	if arcade.keyboard and key==KEY_SPACE and arcade.keys.has(key):
		fire(aim)

func keyboard_tick(axis,dt):
	if not shot and arcade.repeat_delay<=0:
		move_aim(axis*445*dt)

func focus_lost():
	if arcade.down:
		arcade.down=false
		hold_time=0
		if scene: scene.relax()

func apply_camera():
	if flight_progress>0:
		arcade.draw_set_transform(Vector2(360,700)-follow_center*follow_zoom,0,Vector2.ONE*follow_zoom)

func draw_behind():
	var fx=arcade.fx
	if shot or (arcade.result>=0 and flight_progress>0 and flight_progress<1):
		draw_landing(aim,shot_grade(),follow_zoom)
	var history=fx.history
	if history.size()<2: return
	for i in range(1,history.size()):
		var tail=LAUNCH.direction_to(aim)*lerpf(136.0,39.0,flight_progress)
		var a=history[i-1][0]-tail
		var b=history[i][0]-tail
		var u=clampf(1.0-history[i][1]/.22,0,1)
		if u<=0: continue
		arcade.draw_line(a,b,Color(fx.GOLD,.67*u),u*14+1,true)
		arcade.draw_line(a,b,Color(fx.WHITE,.95*u),u*5+1,true)

func draw():
	if shot: return
	var r=attack_radius()
	var color=arcade.RESULT_COLORS[arcade.current_grade()]
	arcade.draw_arc(goal,r,0,TAU,72,Color(arcade.NAVY,.75),9,true)
	arcade.draw_arc(goal,r,0,TAU,72,color,5,true)
	if not (arcade.down or arcade.keyboard): return
	for i in 4:
		var dir=Vector2.RIGHT.rotated(i*PI*.5)
		var ends=[aim+dir*12,aim+dir*34]
		arcade.stroke(ends,arcade.INK,9)
		arcade.stroke(ends,color,4)
	arcade.draw_circle(aim,6,arcade.INK)
	arcade.draw_circle(aim,3,arcade.MILK)
	if arcade.down:
		# Echo the meter just above the fingertip, outside the center rings.
		arcade.draw_arc(aim,105,-2.22,-.92,32,Color(arcade.INK,.76),11,true)
		arcade.draw_arc(aim,105,-2.22,-2.22+1.30*charge_fraction(),32,color,6,true)
