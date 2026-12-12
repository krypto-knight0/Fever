extends "res://scripts/paint.gd"

# The shell around every minigame: the round's score and clock, input routing,
# the gauge and HUD, Practice controls, and the transitions to and from the map.
# The rules live in scripts/minigames, one Minigame per game, and `active` is
# the current round's. To add a game, see minigames/registry.gd.
signal done(grade)
signal sound(id)
signal cue(id,pitch)
signal on_beat_start

const Registry=preload("res://scripts/minigames/registry.gd")
const GAMES=Registry.GAMES
# Choose a class's game for one fight. Registry says which it can play.
static func pick_game(class_id,mode=Registry.game_mode):
	return Registry.pick(class_id,mode)

static func game_mode():
	return Registry.game_mode

static func cycle_game_mode():
	Registry.cycle_mode()

const GameLog=preload("res://scripts/game_log.gd")
const Stage=preload("res://scripts/arcade_stage.gd")
const HUD_BOTTOM=148.0
const BLEND_TIME=.24
const ENTRY_TIME=.40
const GOLD=Color("ffce57")
const Settings=preload("res://scripts/settings.gd")
const BRIEF_FADE=.18
const BRIEF_BUTTON=Rect2(190,698,340,80)
var briefing=false
var brief_time=0.0
# Whether the press under way is the one that closed the briefing.
var brief_press=false
# Whether the press now down is the one that started the round, from its prompt.
var start_press=false
var active
var stage
var gauge=preload("res://scripts/result_gauge.gd").new()
var scene_view:SubViewport
var scene_image:TextureRect
var return_tween:Tween
var returning=false
var entering=false
var entry_time=0.0
var finish_time=0.0
var flourish
# Covers a tall screen over and under the 3D picture, once the HUD that does has faded.
var strips=Strips.new()
var practice=false
# Endless Practice: plays on past a Crit until the player fails. See Minigame.
var endless=false
const Best=preload("res://scripts/practice_best.gd")
# The best before this run, and whether this run beat it.
var best_before=0
var new_best=false
var player
var victim
var k=0
var skill=0
var t=0.0
var started=false
var score=0
var flawless=true
var result=-1
var pause_time=0.0
var flash=0.0
var pulse_col=MILK
var fx=preload("res://scripts/arcade_fx.gd").new()
var rng=RandomNumberGenerator.new()
var bleed=Vector2.ZERO
var down=false
var pointer=Vector2.ZERO
var press=Vector2.ZERO
var swiped=false

# The games are only made for Skill up to here.
const MOST_SKILL=20
# What the Easy setting gives: more Skill, and a slower game. Endless Practice is always
# Normal, so that its bests compare.
const EASY_SKILL=6
const EASY_PACE=.85
var easy=false

class Strips extends Node2D:
	var bleed=Vector2.ZERO
	func _draw():
		if bleed.x>0: draw_rect(Rect2(0,-bleed.x,720,bleed.x),NAVY)
		if bleed.y>0: draw_rect(Rect2(0,1400,720,bleed.y),NAVY)

func _ready():
	strips.show_behind_parent=true
	add_child(strips)
	add_child(gauge)
	gauge.position=Vector2(280,48)
	if DisplayServer.get_name()!="headless":
		# Keep both cameras live only during the handoff. No framebuffer
		# readback or screenshot is needed to reveal the battle underneath.
		scene_view=SubViewport.new()
		scene_view.own_world_3d=true
		scene_view.gui_disable_input=true
		scene_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		add_child(scene_view)
		stage=Stage.new()
		scene_view.add_child(stage)
		scene_image=TextureRect.new()
		scene_image.mouse_filter=Control.MOUSE_FILTER_IGNORE
		scene_image.show_behind_parent=true
		scene_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		scene_image.size=Vector2(720,1400)
		scene_image.texture=scene_view.get_texture()
		preload("res://scripts/bloom.gd").watch_view(scene_view)
		scene_image.material=ShaderMaterial.new()
		scene_image.material.shader=preload("res://scripts/shaders/battle_return.gdshader")
		add_child(scene_image)
		# Over the 3D picture, but under everything drawn on it.
		var glow_layer=preload("res://scripts/glow_layer.gd").new()
		glow_layer.show_behind_parent=true
		glow_layer.source=draw_glow
		add_child(glow_layer)
		flourish=preload("res://scripts/finish_fx.gd").new()
		add_child(flourish)
		visibility_changed.connect(func():
			if not visible:
				scene_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
				stage.leave())

# Readies every minigame's scene ahead of time, behind the loading screen. See
# ArcadeStage.warm_up(). `progress` is told the share that's done.
func warm_up(progress=Callable()):
	if stage: await stage.warm_up(scene_view,self,progress)

# A stand-in round for the stage's warm-up. It never shows or plays a sound, and a
# real start() replaces all of it.
func set_rehearsal(game_k,element):
	var rules=preload("res://scripts/battle.gd").new()
	k=game_k
	player=rules.make_unit(Registry.class_of(k),element,Vector2i.ZERO,false)
	victim=rules.make_unit(0,2,Vector2i.UP,true)
	entering=true
	result=-1
	finish_time=0
	score=0
	t=0
	fx.reset()
	active=GAMES[k].new()
	active.arcade=self
	active.scene=stage.scenes[k]
	active.prepare()

func end_rehearsal():
	entering=false
	score=0
	t=0
	result=-1
	finish_time=0
	fx.reset()
	active=null
	player=null
	victim=null

# `sharpness` is the player's Skill as it stands in the battle, if there's one going on.
func start(u,v,practice_mode=false,from_map=false,mode=-1,endless_mode=false,sharpness=-1):
	if return_tween and return_tween.is_valid(): return_tween.kill()
	returning=false
	entering=stage!=null and from_map and not practice_mode
	entry_time=0
	finish_time=0
	if flourish: flourish.hide()
	self_modulate=Color.WHITE
	strips.bleed=bleed
	strips.modulate.a=0.0 if entering else 1.0
	strips.queue_redraw()
	practice=practice_mode
	endless=practice_mode and endless_mode
	player=u
	victim=v
	k=u.k if mode<0 else mode
	best_before=Best.best(k) if endless else 0
	new_best=false
	easy=Settings.values.minigames==1 and not endless
	skill=mini(MOST_SKILL,(u.s[5] if sharpness<0 else sharpness)+(EASY_SKILL if easy else 0))
	t=0
	score=0
	started=false
	result=-1
	down=false
	flash=0
	pause_time=0
	fx.reset()
	rng.randomize()
	flawless=true
	briefing=Registry.briefings and Settings.values.tap_to_start
	brief_time=0
	active=GAMES[k].new()
	active.arcade=self
	if stage: active.scene=stage.scenes[k]
	active.prepare()
	GameLog.pulse("Round of "+round_name()+(", endless practice" if endless else (", practice" if practice else "")))
	show()
	if stage:
		var width=clampi(roundi(720*get_viewport_transform().get_scale().x),360,720)
		scene_view.size=Vector2i(width,roundi(width*1400.0/720.0))
		Settings.smooth_edges(scene_view,preload("res://scripts/bloom.gd").on())
		scene_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		scene_image.material.set_shader_parameter("entering",entering)
		scene_image.material.set_shader_parameter("progress",0.0)
		if entering:
			self_modulate.a=0
		stage.enter(self)
	update_gauge()
	if not practice and not entering and not briefing: begin_round()
	queue_redraw()

# What's being played, for the log.
func round_name():
	return active.get_script().resource_path.get_file().get_basename()+", element "+str(player.e)

func restart_practice():
	start(player,victim,true,false,k,endless)
	# They read it a moment ago, and a retry should be one tap from playing.
	briefing=false

func advance_entry(dt):
	entry_time+=dt
	var u=clampf(entry_time/ENTRY_TIME,0,1)
	scene_image.material.set_shader_parameter("progress",u)
	self_modulate.a=smoothstep(.44,.97,u)
	queue_redraw()
	if u<1: return
	entering=false
	strips.modulate.a=1.0
	scene_image.material.set_shader_parameter("entering",false)
	scene_image.material.set_shader_parameter("progress",0.0)
	stage.suspend_world()
	if not started:
		if briefing: return
		active.on_entry_finished()
		begin_round()
	else:
		active.on_entry_resumed()

func goals():
	return active.GOALS

func normal_reached():
	return score>=goals()[1]

func ease_pace():
	return EASY_PACE if easy else 1.0

func pace_multiplier():
	return active.pace()*ease_pace()

func music_tempo():
	return active.music_tempo() if active else 1.0

func current_grade():
	if result>=0: return result
	return active.live_grade()

func progress_to_next(tier):
	if result>=0: return 0.0
	return active.tier_progress(tier)

func update_gauge():
	var tier=current_grade()
	var fill=mini(tier+1,3)
	gauge.display(RESULT_NAMES[tier],RESULT_COLORS[active.gauge_tier(tier)],RESULT_COLORS[fill],progress_to_next(tier))
	gauge.modulate.a=self_modulate.a

func grade():
	var g=0
	for threshold in goals():
		if score>=threshold:
			g+=1
	# An endless run ends on a failure, so nothing is held back for one.
	return g if flawless or endless else mini(g,2)

func stop(g=-1):
	if result!=-1:
		return
	result=grade() if g<0 or endless else g
	if endless: new_best=Best.record(k,score)
	GameLog.note("Ended "+round_name()+" at "+str(snappedf(t,.1))+" s, score "+str(score)+", "+RESULT_NAMES[result]+(", new best" if new_best else ""))
	if stage: active.scene.conclude()
	pause_time=active.finish_pause()
	active.on_stop()
	if active.FINISH_CUE: cue.emit(active.FINISH_CUE,1.12)
	down=false
	sound.emit("rise" if result>=3 else ("miss" if not result else "select"))
	if flourish:
		flourish.modulate=Color.WHITE
		flourish.show()
		flourish.queue_redraw()
	queue_redraw()

func finish_progress():
	return clampf(finish_time/active.FINISH_LENGTH,0,1)

func advance_finish(dt):
	finish_time+=dt
	if flourish:
		active.update_flourish(flourish)
		flourish.queue_redraw()
	active.advance_finish(dt)
	if not practice:
		self_modulate.a=1.0-smoothstep(0.0,.18,finish_time)
		gauge.modulate.a=self_modulate.a

func return_to_map(focus,speed):
	if not stage:
		hide()
		return
	returning=true
	stage.restore_world()
	scene_image.material.set_shader_parameter("focus",focus/Vector2(720,1400))
	var elapsed=finish_time
	return_tween=create_tween()
	return_tween.tween_method(func(u):
		var dt=maxf(0,elapsed+u*BLEND_TIME-finish_time)
		fx.tick(dt)
		advance_finish(dt)
		stage.render_game(self)
		scene_image.material.set_shader_parameter("progress",u)
		flourish.modulate.a=1.0-smoothstep(.0,.65,u)
		# The picture's edges are the last of it to go.
		strips.modulate.a=1.0-smoothstep(.45,1.0,u)
		queue_redraw(),0.0,1.0,BLEND_TIME/speed)
	return_tween.tween_callback(hide)

func award(p,n=1):
	if result>=0:
		return
	var previous=grade()
	score=score+n if endless else mini(goals().back(),score+n)
	flash=.25
	pulse_col=MINT
	cue.emit(active.REWARD,active.score_pitch())
	fx.pop=.22
	active.score_fx(p)
	if stage: active.scene.reward()
	if grade()>previous:
		fx.ding()
		active.on_grade_up()
	if endless:
		if best_before>0 and score>best_before and score-n<=best_before:
			fx.ding()
			cue.emit("point",1.6)
		active.check_level()
	elif score==goals().back():
		stop()

func end_briefing():
	active.on_entry_finished()
	begin_round()
	sound.emit("select")
	queue_redraw()

# The tap that ends a briefing only starts the round. It isn't a move in the game,
# unless the game takes it as one. Returns whether it did.
func brief_input(event):
	if entering: return false
	if not (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT): return false
	end_briefing()
	return not BRIEF_BUTTON.grow(12).has_point(event.position) and active.plays_through_briefing(event.position)

func begin_round():
	briefing=false
	if not started and not entering:
		active.on_round_begin()
	started=true

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and active:
		active.focus_lost()

func practice_controls(event):
	var leave=event.is_action_pressed("ui_cancel")
	var again=false
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var p=event.position
		if active.practice_tap(p):
			get_viewport().set_input_as_handled()
			sound.emit("select")
			return true
		if p.y<HUD_BOTTOM and p.x<154:
			leave=p.x<77
			again=not leave
		elif result>=0 and pause_time<.12:
			leave=Rect2(112,815,236,96).has_point(p)
			again=Rect2(372,815,236,96).has_point(p)
	if not leave and not again: return false
	get_viewport().set_input_as_handled()
	if leave:
		done.emit(result)
	else:
		restart_practice()
		sound.emit("go")
	return true

func _input(event):
	if not visible or not player: return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag: event=make_input_local(event)
	if practice and practice_controls(event): return
	if result>=0:
		return
	var closing=briefing
	if briefing and not brief_input(event): return
	if active.tracks_touches() and touch_input(event): return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			if active.ignores_press(): return
			start_press=not started
			begin_round()
			brief_press=closing
			swiped=false
			down=true
			pointer=event.position
			press=pointer
			active.press_at(pointer)
		elif down:
			active.release_at(event.position)
			down=false
	elif event is InputEventMouseMotion and down:
		active.drag_to(event.position)
		pointer=event.position

# Every finger, for a game that tracks them. The first one also arrives as a mouse, which
# then only starts the round.
func touch_input(event):
	if event is InputEventScreenTouch:
		if event.pressed: active.touch_down(event.index,event.position)
		else: active.touch_up(event.index,event.position)
		return true
	if event is InputEventScreenDrag:
		active.touch_move(event.index,event.position)
		return true
	if event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.pressed: begin_round()
		return true
	return false

func _process(dt):
	if not visible or not player or returning:
		return
	if entering:
		advance_entry(dt)
		update_gauge()
		return
	update_round(dt)
	update_gauge()
	if stage and visible and (started or result>=0 or active.renders_before_start()) and not returning:
		stage.render_game(self)

# The hint under a game's goal. A game can change it to match the settings.
func cue_text():
	return active.cue_text() if active.has_method("cue_text") else active.CUE

func update_round(dt):
	if not visible:
		return
	queue_redraw()
	fx.tick(dt)
	flash=maxf(0,flash-dt)
	if briefing: brief_time+=dt
	if result>=0:
		pause_time-=dt
		if practice:
			if finish_time<active.FINISH_LENGTH:
				advance_finish(minf(dt,active.FINISH_LENGTH-finish_time))
			pause_time=maxf(0,pause_time)
			return
		advance_finish(dt)
		if pause_time<=0:
			done.emit(result)
			if not returning: hide()
		return
	if not started:
		return
	var step=dt*pace_multiplier()
	# Some games keep the clock waiting for the player's first move.
	if active.clock_running(): t+=step
	active.update(dt,step)
	if t>=active.time_limit():
		active.on_timeout()

func draw_briefing():
	var u=minf(1.0,brief_time/BRIEF_FADE)
	var fade=func(c): return Color(c,c.a*u)
	box(0,HUD_BOTTOM,720,1400+bleed.y-HUD_BOTTOM,Color(NAVY,.32*u))
	var top=540+(1-u)*24
	box(40,top,640,270,fade.call(NAVY),36)
	text_at(active.GOAL,360,top+56,33,fade.call(MILK))
	text_at(cue_text(),360,top+112,27,fade.call(ICE))
	var pill=top+BRIEF_BUTTON.position.y-540
	box(BRIEF_BUTTON.position.x,pill,BRIEF_BUTTON.size.x,BRIEF_BUTTON.size.y,fade.call(MINT.lerp(MILK,.14+.14*sin(brief_time*4))),26)
	text_at("Tap to start",360,pill+40,28,fade.call(INK))
	active.draw_over_briefing()

func draw_glow(layer):
	if not visible or not player or not active: return
	active.apply_camera(layer)
	fx.glow(layer)
	if result<0: active.draw_glow(layer)

func _draw():
	if not visible or not player or not active:
		return
	active.apply_camera()
	active.draw_behind()
	if result<0:
		active.draw()
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	if bleed.y>0: box(0,1400,720,bleed.y,NAVY)
	box(0,-bleed.x,720,HUD_BOTTOM+bleed.x,MILK)
	if practice:
		for i in 2:
			box(9+i*71,39,64,69,Color("e2eee8"),19)
		icon("back",41,73,.98,INK)
		icon("retry",112,73,.94,INK)
	else:
		avatar(player.k,player.e,77,73,.95)

	box(156,36,508,12,Color("d8e4dd"),6)
	box(156,36,508*active.timer_share(),12,active.timer_color(),6)
	box(156,54,508,78,NAVY,22)
	active.draw_score()
	var tier=current_grade()
	icon(active.result_icon(tier),605,93,.92,RESULT_COLORS[tier])
	if briefing and not entering: draw_briefing()
	if practice and not started and not briefing:
		box(53,1244,614,98,NAVY,33)
		text_at(cue_text(),360,1291,29,MILK)
		if endless and best_before>0:
			box(250,1176,220,56,Color(NAVY,.86),28)
			text_at("Best "+str(best_before),360,1204,25,SUN)
	if practice and result>=0:
		var age=.17-pause_time
		if age<=0: return
		var progress=clampf(age/.14,0,1)
		var offset=pow(1-progress,3)*90-sin(progress*PI)*17
		var accent=RESULT_COLORS[result]
		box(0,HUD_BOTTOM,720,1400-HUD_BOTTOM,Color(NAVY,.32*progress))
		if result==3:
			for i in 18:
				var ray=Vector2.RIGHT.rotated(TAU*i/18+age*.46)
				var mid=Vector2(360,696+offset)
				var extent=240+progress*(175+62*sin(i*38))
				shape([mid+ray*42,mid+ray*extent-ray.orthogonal()*19,mid+ray*extent+ray.orthogonal()*19],Color(GOLD,.28*(1-age)))
		box(112,627+offset,496,157,accent,42)
		box(112,618+offset,496,157,MILK,42)
		disk(211,696+offset,49,accent)
		icon(active.result_icon(result),212,696+offset,1.46+.25*sin(progress*PI),INK)
		if endless:
			# The run's score, and how it stands against the best.
			text_at(str(score),414,668+offset,54,INK)
			if new_best: text_at("New best!",414,728+offset,27,Color("c98a00"))
			else: text_at("Best "+str(best_before),414,728+offset,25,DIM)
		else:
			text_at(RESULT_NAMES[result],414,691+offset,46,INK)
		box(112,815,236,96,MILK,25)
		box(372,815,236,96,MINT,25)
		text_at("Practice",230,863,28,INK)
		text_at("Retry",490,863,28,INK)
