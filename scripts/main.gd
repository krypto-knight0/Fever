extends "res://scripts/paint.gd"

signal walk_step_ended(completed:bool)
const Rules=preload("res://scripts/battle.gd")
const World=preload("res://scripts/models.gd")
const Sound=preload("res://scripts/sound.gd")
const Arcade=preload("res://scripts/arcade.gd")
const StrikeFX=preload("res://scripts/combat_fx.gd")
const Bloom=preload("res://scripts/bloom.gd")
const GlowLayer=preload("res://scripts/glow_layer.gd")
const LoadingScreen=preload("res://scripts/loading_screen.gd")
const GameLog=preload("res://scripts/game_log.gd")
const Settings=preload("res://scripts/settings.gd")
# The key of the slider under the finger, or empty.
var sliding=""
var fps_label=Label.new()
var strike_fx
var brackets=preload("res://scripts/map_brackets.gd").new()
var b=Rules.new()
var world=World.new()
var audio=Sound.new()
var arcade=Arcade.new()
# Rogue mode: its run, its map and its own screens.
var rogue=preload("res://scripts/rogue/mode.gd").new()
var roster=[2,3,5,0]
# The Archer and Healer are Colorless (Battle.COLORLESS_CLASSES).
var elements=[0,3,3,2]
var draft=[]
var draft_e=[]
var board_seed=0
# Where the enemies' elements start, so the first map isn't the same each launch.
var element_turn=0
var history=[]
var undo_steps=[]
var undo_index=0
var bottom_extra=0.0
var card_top=10.0
var tile_size=100.0
var safe_bottom=0.0

func undo_panel():
	return Rect2(16,1030+bottom_extra,300,200)

func undo_rect():
	return Rect2(0,1250+bottom_extra,BUTTON_WIDTH,150)
var actor
var target
var pressed_enemy=null
var confirming_press=false
var approach_destination=Rules.NONE
var support_tiles={}
var origin
var paths={}
var planned_path=[]:
	set(value):
		planned_path=value
		b.run_up=b.steps(value)
var drag_path=[]
const SUPPORT_CURSOR=Color("b1fffa")
var reach={}
var danger={}
var preview=2
var state="play"
var pressed=Vector2.ZERO
var dragging=false
var browsing=false
var hover=Rules.NONE
var threat=false
var ticks=0.0
# The loading screen, until it lifts.
var loading
var result=""
var tip=""
var tip_until=0.0
var banner_started=-10.0
var enemy_banner=false
var turn_banner=preload("res://scripts/turn_banner.gd").new()
const BUTTON_WIDTH=180
var particles=[]
var floaters=[]
var hold_time=0.0
var inspecting=Rules.NONE
const CARD_HEIGHT=128
# In a Rogue battle the card has another row, for the unit's skills.
const SKILL_ROW=44
var card_height=CARD_HEIGHT
var inspected_moves={}
var inspected_reach={}
var pointer_down=false
var ignores_release=false
var menu_return="play"
var speed=1.0
var walk_step:Tween
const WAIT_WINDOW=0.36
var wait_unit=null
var wait_tile=Rules.NONE
var wait_time=-1.0
var drag_unit=null

# The map's canvas is made of hundreds of small shapes, and each one it draws becomes
# new graphics buffers. Drawing it again every frame, even while nothing moved, wore a
# phone's graphics driver down until it crashed. So while the map waits for the player
# it's only drawn again after a touch or a change, and now and then in case of a miss.
const WAITING=["rogue","play","confirm","menu","practice","settings","over","title"]
const STAYS_AWAKE=.6
const REST_GAP=.5
var awake=STAYS_AWAKE
var rest_left=0.0
var drawn_state=""

func redraw_if_moving(dt):
	awake-=dt
	rest_left-=dt
	if state!=drawn_state:
		drawn_state=state
		awake=STAYS_AWAKE
	var moving=awake>0 or pointer_down or state not in WAITING or strike_fx or not particles.is_empty() or not floaters.is_empty()
	if not moving and rest_left>0: return
	rest_left=REST_GAP
	queue_redraw()

func pulse_brackets():
	brackets.pulse(tile_size*(.45+.04*sin(ticks*TAU*.85)))
	brackets.modulate.a=self_modulate.a

# Round errors past this many mean the round can't go on.
const GIVE_UP_ERRORS=90
const PULSE_GAP=5.0
var pulse_left=PULSE_GAP
var errors_before=0
var logged_state=""
# What came of the last export, shown under its button.
var export_note=""

func _ready():
	GameLog.begin()
	Settings.load_saved()
	GameLog.note("Settings: "+str(Settings.values))
	Settings.apply_frame_rate()
	Bloom.watch_view(get_viewport())
	Bloom.refresh()
	add_child(world)
	add_child(audio)
	# The light a strike throws on the map, under the strike itself.
	var strike_glow=GlowLayer.new()
	strike_glow.show_behind_parent=true
	strike_glow.source=func(layer): if strike_fx: strike_fx.glow(layer)
	add_child(strike_glow)
	add_child(brackets)
	add_child(turn_banner)
	add_child(arcade)
	arcade.hide()
	arcade.visibility_changed.connect(queue_redraw)
	arcade.done.connect(finish_arcade)
	arcade.sound.connect(audio.fx)
	arcade.cue.connect(audio.fx)
	arcade.on_beat_start.connect(audio.sync_beat)
	var fps_look=LabelSettings.new()
	fps_look.font=font
	fps_look.font_size=24
	fps_look.font_color=Color.WHITE
	fps_look.outline_size=7
	fps_look.outline_color=Color.BLACK
	fps_label.label_settings=fps_look
	fps_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.size=Vector2(200,36)
	backdrop.show_behind_parent=true
	backdrop.tint(LoadingScreen.TINT)
	backdrop.hide()
	add_child(backdrop)
	rogue.main=self
	add_child(rogue)
	# Last among the children, so it shows over the minigames too.
	add_child(fps_label)
	get_window().size_changed.connect(fit_layout,CONNECT_DEFERRED)
	if Arcade.Registry.random_variants: element_turn=randi()%Rules.COLORLESS
	new_game()
	if Arcade.Registry.title_screen: state="title"
	if arcade.stage and Arcade.Registry.preloading: load_games()
	if OS.has_feature("editor") and "--gallery" in OS.get_cmdline_user_args():
		gallery()

# Gets every minigame ready behind the loading screen, then opens on the map.
func load_games():
	loading=LoadingScreen.new()
	loading.middle=700.0+bottom_extra*.5
	add_child(loading)
	await loading.cover(arcade)
	# The menu's tiles carry on from the loading screen's as it fades.
	backdrop_time=loading.time
	loading.lift()
	loading=null

# Board tiles fit between the two full-width cards.
func available_frame():
	var win=get_window()
	var size=win.size
	var h=maxi(1400,roundi(720.0*size.y/maxi(1,size.x)))
	var bottom=0
	if OS.has_feature("android"):
		var safe=DisplayServer.get_display_safe_area()
		var factor=maxf(720.0/maxi(1,size.x),1400.0/maxi(1,size.y))
		if safe.size.y>0:
			bottom=ceili(maxi(0,win.position.y+size.y-safe.end.y)*factor)
	return Vector3i(h,0,bottom)

func fit_layout():
	if not is_inside_tree() or not world.camera: return
	var win=get_window()
	var frame=available_frame()
	var height=frame.x
	if win.content_scale_size!=Vector2i(720,height): win.content_scale_size=Vector2i(720,height)
	position.y=frame.y
	safe_bottom=frame.z
	bottom_extra=height-frame.y-frame.z-1400
	fps_label.position=Vector2(710-fps_label.size.x,1250+bottom_extra-fps_label.size.y-4)
	var available=height-frame.y-frame.z-150.0-card_height
	card_top=clampf((available-100.0*Rules.ROWS)*.5,10.0,24.0)
	tile_size=minf(100.0,(available-card_top)/Rules.ROWS)
	var board_center=frame.y+card_top+card_height+Rules.ROWS*tile_size*.5
	world.camera.size=height/tile_size
	world.camera.position=Vector3(3,0,(Rules.ROWS-1)*.5*World.Z)+world.camera.basis.z*20.0+world.camera.basis.y*(board_center-height*.5)/tile_size
	var arcade_scale=minf(1.0,(height-frame.y-frame.z)/1400.0)
	arcade.scale=Vector2.ONE*arcade_scale
	arcade.position=Vector2((720-720*arcade_scale)*.5,(height-frame.y-frame.z-1400*arcade_scale)*.5)
	arcade.bleed=Vector2(arcade.position.y+frame.y,arcade.position.y+frame.z)/arcade_scale
	rogue.fit(height)
	queue_redraw()

# Whether a Rogue battle has had the board since the last Quick Battle.
var board_lent=false

func new_game():
	rogue.fighting=false
	board_lent=false
	b.setup(board_seed,roster,elements,element_turn)
	begin_battle()

# Opens the fight a Rogue run has come to.
func rogue_battle():
	rogue.fighting=true
	board_lent=true
	rogue.run.set_board(b)
	begin_battle()

func begin_battle():
	card_height=CARD_HEIGHT+(SKILL_ROW if rogue.fighting else 0)
	threat=false if rogue.fighting else threat
	pressed_enemy=null
	confirming_press=false
	history.clear()
	undo_steps.clear()
	result=""
	pointer_down=false
	dragging=false
	browsing=false
	drag_unit=null
	fit_layout()
	world.build(b)
	state="play"
	ticks=0
	particles.clear()
	floaters.clear()
	tip=""
	inspecting=Rules.NONE
	# The player picks their first unit.
	actor=null
	wait_unit=null
	origin=Rules.NONE
	planned_path=[]
	target=null
	preview=2
	paths.clear()
	refresh()
	start_turn(false)

func select(u):
	inspecting=Rules.NONE
	if actor!=u and ticks>.1 and not u.foe:
		world.character(u).acknowledge()
	wait_unit=null
	actor=u
	origin=u.p
	planned_path=[origin]
	target=null
	preview=2
	paths=b.paths(u) if not u.spent else {}
	refresh()

func inspect_tile(p):
	if p==inspecting: return
	var previous=b.at(inspecting)
	inspecting=p
	if previous or b.at(p):
		refresh()
	else:
		queue_redraw()

func can_confirm_unit():
	return actor!=null and not actor.foe and not actor.spent and actor.hp>0 and (inspecting==Rules.NONE or inspecting==actor.p)

func finish_browse(p):
	if b.inside(p): inspect_tile(p)
	var u=b.at(inspecting)
	if u and not u.foe and not u.spent:
		if actor and actor!=u: actor.p=origin
		if actor==u:
			target=null
			clear_inspection()
			refresh()
		else:
			select(u)

func clear_inspection():
	if inspecting==Rules.NONE: return
	inspecting=Rules.NONE
	if inspected_moves: refresh()

func refresh():
	reach.clear()
	danger.clear()
	# Moves remain reversible until an action is committed. Keep showing all
	# destinations and attacks available from the original turn position.
	var moves=paths if actor and not actor.spent else {}
	for p in moves:
		mark_range(reach,p,actor)
	if threat:
		for foe in b.living(true):
			for p in b.paths(foe):
				mark_range(danger,p,foe)
	# Inspection never grants control of an enemy or changes the planned route.
	inspected_moves.clear()
	inspected_reach.clear()
	var viewed=b.at(inspecting) if inspecting!=Rules.NONE else null
	if viewed and (viewed.foe or (browsing and viewed!=actor and not viewed.spent)):
		inspected_moves=b.paths(viewed)
		for p in inspected_moves: mark_range(inspected_reach,p,viewed)
	var inspecting_unit=not inspected_moves.is_empty()
	var unit=viewed if inspecting_unit else actor
	var destinations=inspected_moves if inspecting_unit else moves
	support_tiles.clear()
	if unit:
		for ally in b.living(unit.foe):
			for p in destinations:
				if b.support_positions(unit,ally,p):
					support_tiles[ally.p]=true
					break
	world.ranges(destinations,inspected_reach if inspecting_unit else reach,support_tiles,danger)
	world.sync()
	queue_redraw()

func mark_range(cells,p,u):
	if u.then=="canto": return
	var far=b.span(u)[1]
	for x in range(-far,far+1):
		for y in range(-far,far+1):
			var q=p+Vector2i(x,y)
			if b.inside(q) and b.reaches(u,p,q):
				cells[q]=true

func center(p):
	return Vector2(360+(p.x-3)*tile_size,card_height+card_top+(p.y+.5)*tile_size)

func cell(pos):
	var corner=center(Vector2i.ZERO)-Vector2.ONE*tile_size*.5
	var p=Vector2i(((pos-corner)/tile_size).floor())
	return p if b.inside(p) else Rules.NONE

# One entry per confirmed player action. A counter and the following enemy
# phase belong to the action that triggered them, never to separate AI steps.
func remember_action():
	history.append(snapshot())

func snapshot(live=false):
	var units=[]
	for u in b.units:
		units.append([origin if not live and u==actor else u.p,u.hp,u.spent,u.status.duplicate(),u.used.duplicate(),u.then,u.did])
	var step={"units":units,"round":b.round_no,"selected":b.units.find(actor),"rng":b.rng.state}
	if live:
		step.merge({"state":state,"result":result,"origin":origin,"paths":paths.duplicate(),"planned_path":planned_path.duplicate(),
			"target":b.units.find(target),"preview":preview})
	return step

func has_draft():
	return target!=null or (actor!=null and actor.p!=origin)

# A Rogue battle can only be taken back so often. A move that isn't confirmed yet is always free.
func undo_floor():
	return history.size() if rogue.fighting and rogue.run.undos<=0 else 0

func can_undo():
	return undo_floor()<history.size() or (state!="over" and has_draft())

func open_undo():
	if not can_undo(): return
	tip=""
	clear_inspection()
	# Keep history intact until dismissal, including an unconfirmed approach.
	undo_steps=history.duplicate()
	if state=="play" and has_draft(): undo_steps.append(snapshot())
	undo_steps.append(snapshot(true))
	undo_index=undo_steps.size()-1
	GameLog.note("Undo opened, "+str(undo_steps.size())+" steps, from "+state)
	audio.fx("select")

func show_step(index):
	if index==undo_index: return
	GameLog.note("Undo to step "+str(index))
	banner_started=-10.0
	pressed_enemy=null
	confirming_press=false
	wait_unit=null
	ignores_release=false
	undo_index=index
	var step=undo_steps[index]
	state=step.get("state","play")
	result=step.get("result","")
	tip=""
	particles.clear()
	floaters.clear()
	inspecting=Rules.NONE
	for effect in world.heal_effects.get_children(): effect.queue_free()
	dragging=false
	browsing=false
	pointer_down=false
	drag_unit=null
	hover=Rules.NONE
	b.round_no=step.round
	b.rng.state=step.rng
	for i in b.units.size():
		var u=b.units[i]
		var saved=step.units[i]
		u.p=saved[0]
		u.hp=saved[1]
		u.spent=saved[2]
		u.status=saved[3].duplicate()
		u.used=saved[4].duplicate()
		u.then=saved[5]
		u.did=saved[6]
		world.character(u).rest(0)
	actor=b.units[step.selected] if step.selected>=0 else null
	origin=step.get("origin",actor.p if actor else Rules.NONE)
	target=b.units[step.target] if step.get("target",-1)>=0 else null
	preview=step.get("preview",2)
	paths=step.paths.duplicate() if step.has("paths") else (b.paths(actor) if actor and not actor.spent else {})
	planned_path=step.get("planned_path",[origin])
	refresh()
	if state=="over":
		world.ranges({},{})
		for survivor in b.living(result=="Defeat"):
			world.character(survivor).play("Cheering")
	audio.fx("step")

func undo_destination(row,direction):
	var last=undo_steps.size()-1
	var first=undo_floor()
	var i=clampi(undo_index+direction,first,last)
	if row==0:
		if direction<0:
			while i>first and undo_steps[i-1].round==undo_steps[i].round: i-=1
		else:
			while i<last and undo_steps[i].round==undo_steps[undo_index].round: i+=1
	return i

func undo_input(pos):
	if not undo_panel().has_point(pos):
		# However far back it goes, one rewind is one use.
		if rogue.fighting and undo_index<history.size(): rogue.run.undos-=1
		history.resize(mini(undo_index,history.size()))
		undo_steps.clear()
		GameLog.note("Undo closed at step "+str(undo_index)+", "+state)
		return
	var local=pos-undo_panel().position
	if local.x<100 or local.x>=200:
		show_step(undo_destination(int(local.y/100),-1 if local.x<100 else 1))

func cancel_preview():
	pressed_enemy=null
	confirming_press=false
	if state=="moving" and walk_step:
		walk_step.kill()
		walk_step_ended.emit(false)
	wait_unit=null
	inspecting=Rules.NONE
	if actor:
		actor.p=origin
	actor=null
	target=null
	preview=2
	paths.clear()
	refresh()

func start_turn(enemy):
	enemy_banner=enemy
	# A battle's first turn begins with its own sound.
	if enemy or b.round_no>1: audio.fx("enemy" if enemy else "turn")
	var healed=b.begin_phase(enemy)
	# The fortresses flank the middle row, where the turn banner flies in.
	banner_started=ticks if healed.is_empty() and b.events.is_empty() else ticks+.80
	for p in healed:
		world.fortress_pulse(p)
		popup(p,"+"+str(healed[p]),0,MINT)
	if healed: audio.fx("heal")
	show_events()
	queue_redraw()

func notify_player(message):
	tip=message
	tip_until=ticks+1.5

func best_attack(v,options=paths):
	if not actor or actor.spent or not b.can_target(actor,v):
		return Rules.NONE
	if options.has(actor.p) and b.can_act_from(actor,v,actor.p):
		return actor.p
	var best=Rules.NONE
	var lowest=INF
	for p in options:
		if not b.can_act_from(actor,v,p):
			continue
		# Prefer avoiding a counter, then cheap routes and defensive cover.
		var counter=actor.foe!=v.foe and b.can_answer(v,p)
		var cover=b.cover_percent(actor,p)*.1
		var cost=0
		for step in options[p].slice(1):
			cost+=b.step_cost(actor,b.tiles[step])
		var rank=int(counter)*1000+cost*10-cover
		if rank<lowest:
			lowest=rank
			best=p
	return best

# Replan within the original movement allowance. Retrace only the part of an
# uncommitted route that diverges from the new path.
func route_to(next_path):
	var old_path=planned_path
	var common=0
	while common<mini(old_path.size(),next_path.size()) and old_path[common]==next_path[common]:
		common+=1
	var route=old_path.slice(common-1)
	route.reverse()
	return route+next_path.slice(common)

# Keep the longest part of the traced route that can still reach this tile
# or a legal attack/support position within the original movement budget.
func trace_drag(p):
	var v=b.at(p)
	var nearest=best_attack(v) if v and v!=actor else p
	if not paths.has(nearest): return []
	# With one step to take, or none, there's no route to trace.
	if actor.then: return paths.get(nearest,[])
	var prefix=drag_path.duplicate()
	if prefix.is_empty(): prefix=planned_path.duplicate()
	while prefix:
		var remaining=b.move_of(actor)
		for i in range(1,prefix.size()):
			remaining-=b.step_cost(actor,b.tiles[prefix[i]])
			# Nobody walks on from a leap to an ally.
			if b.dist(prefix[i-1],prefix[i])>1: remaining=-1
		var last=prefix.back()
		var before=prefix.slice(0,prefix.size()-1)
		if (p==last and paths.has(p)) or (paths.has(last) and b.can_act_from(actor,v,last)):
			return prefix
		if remaining<0:
			prefix.pop_back()
			continue
		var options=b.paths(actor,remaining,last,before)
		var dest=best_attack(v,options) if v and v!=actor else p
		if options.has(dest): return before+options[dest]
		prefix.pop_back()
	# Only a leap gets there.
	return paths.get(nearest,[])

func tile_tap(p,from_drag=false):
	if not b.inside(p):
		return
	var v=b.at(p)
	clear_inspection()
	var traced=trace_drag(p) if from_drag and dragging and not browsing else []
	var destination=traced.back() if traced and v and v!=actor else best_attack(v)
	if target and v==target and not from_drag:
		commit()
		return
	if destination!=Rules.NONE:
		target=v
		preview=2
		if destination!=actor.p:
			approach_destination=destination
			var next_path=traced if traced else paths[destination]
			# The forecast is for the whole way there from the first step on.
			b.run_up=b.steps(next_path)
			var arrived=await walk(actor,route_to(next_path))
			approach_destination=Rules.NONE
			if not arrived:
				b.run_up=b.steps(planned_path)
				return
			planned_path=next_path
		audio.fx("select",1.25)
		refresh()
		return
	if v and not v.foe and not v.spent:
		if actor and actor!=v:
			actor.p=origin
		if actor==v:
			target=null
			refresh()
		else:
			select(v)
		audio.fx("select")
		return
	if actor and paths.has(p):
		target=null
		var next_path=traced if traced else paths[p]
		if await walk(actor,route_to(next_path)):
			planned_path=next_path
			refresh()
		return
	if actor and (not v or v.foe):
		cancel_preview()
	else:
		target=null
	inspect_tile(p)

func wait_for(seconds):
	await get_tree().create_timer(seconds/speed).timeout

func walk(u,route):
	var old=state
	state="moving"
	var body=world.actors[b.units.find(u)][0]
	var model=world.character(u)
	model.move()
	for j in range(1,route.size()):
		model.face(route[j]-u.p)
		var dest=world.point(route[j])
		walk_step=create_tween()
		walk_step.tween_property(body,"position",dest,0.114/speed).set_trans(Tween.TRANS_SINE)
		walk_step.finished.connect(walk_step_ended.emit.bind(true),CONNECT_ONE_SHOT)
		# A wingbeat carries a Flier over two tiles.
		if u.k!=2 or j%2: audio.stride(u.k)
		var completed=await walk_step_ended
		walk_step=null
		if not completed:
			model.rest()
			state=old
			return false
		u.p=route[j]
	model.rest()
	state=old
	return true

func reposition(u,v):
	var ends=b.support_positions(u,v,u.p)
	if not ends: return
	var motion=create_tween().set_parallel()
	for pair in [[u,ends[0]],[v,ends[1]]]:
		var unit=pair[0]
		if unit.p==pair[1]: continue
		var model=world.character(unit)
		model.face(pair[1]-unit.p)
		model.move()
		motion.tween_property(world.actors[b.units.find(unit)][0],"position",world.point(pair[1]),.24/speed).set_trans(Tween.TRANS_SINE)
		audio.stride(unit.k)
	await motion.finished
	b.resolve(u,v,2)
	world.character(u).rest()
	world.character(v).rest()
	world.sync()
	await show_events()

func commit():
	wait_unit=null
	if state!="play" or not actor or actor.spent or inspected_moves:
		return
	if target and not b.can_act_from(actor,target,actor.p): return
	remember_action()
	if target and actor.foe==target.foe and actor.k!=5:
		state="resolve"
		await reposition(actor,target)
		after_action()
		return
	if target and not Settings.plays_minigames():
		state="resolve"
		audio.fx("go")
		await resolve(actor,target,b.lucky_grade(actor))
		after_action()
		return
	if target:
		# What an Overwatch or a Guardian does comes before the minigame, which is then
		# against whoever is really there to be hit.
		state="resolve"
		if not await face_watchers(actor,target):
			after_action()
			return
		var meant=target
		target=b.guarded(actor,target)
		if not is_same(meant,target):
			show_events()
			await wait_for(.6)
		state="arcade"
		audio.fx("go")
		audio.arcade=true
		arcade.start(actor,target,false,true,Arcade.pick_game(4 if actor.k==5 and target.foe!=actor.foe else actor.k,Arcade.Registry.RANDOM if rogue.fighting else Arcade.game_mode()),false,b.skill_of(actor))
		return
	b.finish(actor)
	show_events()
	world.character(actor).acknowledge(true)
	audio.fx("select")
	after_action()

func burst(p,col,count=16):
	for i in count:
		var vel=Vector2.RIGHT.rotated(randf()*TAU)*randf_range(60,260)
		particles.append([center(p),vel,0.48,col])

func popup(p,s,grade,color=null):
	var point=center(p)+Vector2(0,-48 if p.y>0 else 24)
	point.x=clampf(point.x,69,651)
	floaters.append([point,str(s),RESULT_COLORS[grade] if color==null else color,.87,grade])

func finish_arcade(grade):
	if arcade.practice:
		arcade.hide()
		arcade.practice=false
		audio.arcade=false
		state="practice"
		pointer_down=false
		return
	state="resolve"
	arcade.return_to_map(((center(actor.p)+center(target.p))*.5-arcade.position)/arcade.scale,speed)
	audio.arcade=false
	await resolve(actor,target,grade,true)
	after_action()

# The shots taken at u before it can attack v. Returns whether it's still standing.
func face_watchers(u,v):
	for ally in b.watchers(u,v):
		if u.hp<=0: break
		var shot=b.watch_shot(ally)
		world.ranges({},{})
		show_events()
		await perform_strike(ally,u,2,shot)
		b.wound(u)
	if u.hp>0: return true
	b.finish(u)
	world.sync()
	return false

func resolve(u,v,grade,from_arcade=false):
	world.ranges({},{})
	if not from_arcade:
		if not await face_watchers(u,v): return
		v=b.guarded(u,v)
	show_events()
	if target: target=v
	var health=v.hp
	b.open_fight(u,v)
	# Only the first blow can carry on from the minigame's picture.
	var carried=from_arcade
	for pair in b.blows(u,v):
		if pair[0].hp<=0 or pair[1].hp<=0: break
		var answering=is_same(pair[0],v)
		var dealt=2 if answering else grade
		var amount=b.land_blow(pair[0],pair[1],dealt,answering)
		await perform_strike(pair[0],pair[1],dealt,amount,carried and not answering)
		carried=false
		b.leave_mark(pair[0],pair[1],amount)
		show_events()
	b.finish(u,v,health-v.hp,grade)
	await show_events()
	world.sync()

# Units a skill is moving, whose bars follow their models.
var gliding=[]
const GLIDE=.26

# Shows what skills did, from battle.gd's list of it. Takes no time unless someone was
# moved or hurt.
func show_events():
	if b.events.is_empty(): return
	var shown=b.events.duplicate()
	b.events.clear()
	var moved=[]
	var fallen=[]
	var hurt=false
	for event in shown:
		var u=event[1]
		var i=b.units.find(u)
		var model=world.character(u)
		if event[0]=="shift":
			var slide=create_tween()
			slide.tween_property(world.actors[i][0],"position",world.point(u.p),GLIDE/speed).set_trans(Tween.TRANS_SINE)
			moved.append(u)
			continue
		var said=str(event[2])
		var tone=SUN
		match event[0]:
			"heal":
				said="+"+said
				tone=MINT
			"hurt":
				said="−"+said
				tone=CORAL
				hurt=true
				model.flash(FLASH_LENGTH/speed)
				model.react(event[2],false,u.hp<=0,false,.5/speed)
				burst(u.p,CORAL,8)
				if u.hp<=0: fallen.append(u)
		popup(u.p,said,0,tone)
		# Over whatever else is still floating there.
		var mine=floaters.back()
		for other in floaters.slice(0,-1):
			if absf(other[0].x-mine[0].x)<40 and absf(other[0].y-mine[0].y)<44: mine[0].y=other[0].y-46
	if hurt: audio.fx("hit")
	for u in moved: audio.stride(u.k)
	if shown.any(func(event): return event[0]=="heal"): audio.fx("heal")
	elif not hurt and shown.any(func(event): return event[0]=="note"): audio.fx("spark")
	if fallen: audio.fx("fall")
	if not hurt and not moved: return
	gliding=moved
	await wait_for(.55 if hurt else GLIDE)
	gliding=[]
	for u in fallen:
		if u.hp<=0: world.actors[b.units.find(u)][0].hide()
	for u in moved:
		if u.hp>0: world.character(u).rest()

const FLASH_ALONE=.08
const FLASH_LENGTH=.19
func perform_strike(u,v,grade,amount,from_arcade=false):
	var source=world.character(u)
	var victim=world.character(v)
	var body=source.get_parent()
	var struck=victim.get_parent()
	var start=body.position
	var home=struck.position
	var heal=u.foe==v.foe
	var strike_class=4 if u.k==5 and not heal else u.k
	var crit=grade==3
	var axis=Vector2(v.p-u.p).normalized()
	var direction=Vector3(axis.x,0,axis.y*World.Z)
	var melee=u.k<3
	var in_flight=from_arcade and u.k==3
	var prep=(.22 if melee else .29)/speed
	var travel=(.16 if melee else .25)/speed
	if in_flight:
		prep=.12/speed
		travel=.17/speed
	var lethal=not heal and amount>=v.hp
	var recover=(.55 if lethal else (.45 if crit else .36))/speed
	source.face(v.p-u.p,true)
	victim.face(u.p-v.p,true)
	strike_fx=StrikeFX.new(center(u.p),center(v.p),u,grade,strike_class)
	if in_flight:
		# Carry the existing shot through the map reveal without a second draw.
		strike_fx.phase=1.18
		source.strike(prep+travel,crit)
	elif u.k==3:
		source.play("Ranged_Bow_Draw",prep)
	elif u.k==1:
		source.move()
	else:
		source.strike(prep+travel+.17/speed,crit)
	var windup=create_tween().set_parallel()
	windup.tween_property(strike_fx,"phase",1.52 if in_flight else 1.0,prep)
	var lift=world.camera.basis.y*(.32 if u.k==2 else .04)
	var ready_pos=start-direction*.11+lift
	# Continue the movement that started in the close-up during the reveal.
	if from_arcade and u.k in [1,2]:
		body.position=start-direction*.27+world.camera.basis.y*(.54 if u.k==2 else .04)
		ready_pos=start+direction*.07+lift*.6
	windup.tween_property(body,"position",ready_pos,prep).set_trans(Tween.TRANS_SINE)
	await windup.finished
	if not in_flight:
		if u.k in [1,3]: source.strike(travel+.18/speed,crit)
		audio.fx(["slice","hoof","wing","release","crystal","heartbeat"][strike_class],1.12 if crit else 1.0)
	var rush=create_tween().set_parallel()
	rush.tween_property(strike_fx,"phase",2.0,travel)
	var advance=[.42,.56,.50,.05,.09,.04][u.k]
	rush.tween_property(body,"position",start+direction*advance,travel).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if not amount:
		rush.tween_property(struck,"position",home+Vector3(-axis.y,0,axis.x)*.3,travel)
	await rush.finished
	b.apply_hit(v,amount,heal)
	victim.react(amount,heal,lethal,crit,recover)
	var hurt=amount and not heal
	if hurt: victim.flash(FLASH_LENGTH/speed)
	audio.fx("miss" if not amount else ("heal" if heal else ("crit" if crit else "hit")),1.0 if heal else [.91,1.04,1.19,1.0][u.e])
	if lethal: audio.fx("fall")
	popup(v.p,("+" if heal else "−")+str(amount) if amount else "Miss",grade if amount else 0)
	var recoil=create_tween().set_parallel()
	# A hit unit stands out white by itself for a moment, before the burst covers it.
	var alone=FLASH_ALONE/speed if hurt else 0.0
	recoil.tween_property(strike_fx,"phase",3.0,recover-alone).set_delay(alone)
	if amount: recoil.tween_callback(burst.bind(v.p,ELEMENT[u.e],21 if crit else 10)).set_delay(alone)
	recoil.tween_property(body,"position",start,recover*.71).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if amount and not heal:
		recoil.tween_property(struck,"position",home+direction*(.27 if crit else .16),recover*.21)
	recoil.tween_property(struck,"position",home,recover*.72).set_delay(recover*.24).set_trans(Tween.TRANS_SINE)
	await recoil.finished
	strike_fx=null
	source.rest()
	if lethal:
		world.actors[b.units.find(v)][0].hide()
	else:
		victim.rest()

func end_check():
	var enemies=b.living(true).size()>0
	var allies=b.living(false).size()>0
	if enemies and allies:
		return false
	result="Victory" if allies else "Defeat"
	state="over"
	for survivor in b.living(not allies):
		world.character(survivor).play("Cheering")
	world.ranges({},{})
	audio.fx("win" if result=="Victory" else "lose")
	return true

# What a unit whose skills let it carry on can do now.
const CARRY_ON={"strike":"Can attack again","canto":"Can move 1 tile","":"Can act again"}

func after_action():
	var last=actor
	target=null
	actor=null
	paths={}
	if end_check():
		return
	if last and not last.foe and not last.spent and last.hp>0:
		state="play"
		select(last)
		notify_player(CARRY_ON[last.then])
		return
	for v in b.living(false):
		if not v.spent:
			state="play"
			select(v)
			return
	enemy_turn()

func enemy_turn():
	clear_inspection()
	state="enemy"
	b.end_phase(false)
	show_events()
	for ally in b.living(false): ally.spent=false
	world.sync()
	target=null
	actor=null
	paths.clear()
	world.ranges({},{})
	for foe in b.living(true):
		var enemy=world.character(foe)
		enemy.play("Skeletons_Taunt",.55/speed)
		enemy.player.queue("Skeletons_Idle")
	start_turn(true)
	await wait_for(.58)
	for u in b.living(true):
		if u.hp<=0:
			continue
		actor=u
		# Again for as long as its skills let it carry on.
		while u.hp>0 and not u.spent:
			var choice=b.ai(u)
			await walk(u,choice[0])
			if choice[1]:
				target=choice[1]
				preview=2
				await wait_for(.28)
				if u.foe==target.foe and u.k!=5:
					await reposition(u,target)
				else:
					await resolve(u,target,2)
				target=null
			else: b.finish(u)
			show_events()
			world.sync()
			if end_check():
				return
			await wait_for(.18)
		u.spent=true
	b.end_phase(true)
	for u in b.units:
		u.spent=false
	b.round_no+=1
	state="play"
	start_turn(false)
	select(b.living(false)[0])

func open_menu():
	menu_return=state
	if rogue.fighting:
		rogue.open_overlay("pause")
		return
	state="menu"
	draft=roster.duplicate()
	draft_e=range(4).map(func(i): return Rules.fit_element(draft[i],elements[i]))
	audio.fx("select")

# The Squad panel's way back to the main menu, where Practice now lives.
const PRACTICE_BUTTON=Rect2(330,349,204,74)
# Halfway between a squad row's back (‹ at 227) and next (› at 475) arrows.
const SQUAD_SPLIT=351.0
const GAME_MODE_BUTTON=Rect2(246,349,74,74)
const SETTINGS_BUTTON=Rect2(107,858,506,79)
const SETTINGS_PANEL=Rect2(55,220,610,998)
const SETTINGS_TOP=330
# The panel's choices, in sections that open one at a time. Each item is a slider,
# a switch, a button, or a row of choices, with its label and, for a long one, the
# short name its closed section shows.
const SETTINGS_SECTIONS=[
	["Audio",[["slider","music","Music"],["slider","effects","Sound"]]],
	["Controls",[["choices","minigames","Mini-games"],["switch","tap_to_start","Show mini-game intros"],["slider","gyro","Gyro steering","Gyro"],["switch","invert_x","Invert gyro X"],["switch","invert_y","Invert gyro Y"]]],
	["Graphics",[["slider","grass","Grass"],["choices","frame_rate","Frame rate"],["switch","shadows","Real-time shadows"],["switch","smooth","Smooth edges"],["switch","clouds","Cloud shade"],["switch","fps","Show frame rate"]]],
	["Effects",[["slider","bloom","Bloom"],["slider","shake","Screen shake","Shake"],["switch","particles","Particles and trails"],["switch","blur","Blur effects"],["switch","motion_blur","Motion blur"],["switch","map_fx","Battle map effects"]]],
	["Help",[["action","log","Export game log"],["note","version","Version"]]]]
const SECTION_HEIGHT=64
const SECTION_GAP=10
const ITEM_GAP=8
const ITEM_HEIGHTS={"slider":98,"switch":58,"choices":66,"action":98,"note":58}
var settings_open=0

# Where each section's bar sits, with the open one's items laid out beneath it.
func settings_layout():
	var bars=[]
	var items=[]
	var y=SETTINGS_TOP
	for i in SETTINGS_SECTIONS.size():
		bars.append(Rect2(107,y,506,SECTION_HEIGHT))
		y+=SECTION_HEIGHT+SECTION_GAP
		if i!=settings_open: continue
		for item in SETTINGS_SECTIONS[i][1]:
			var tall=ITEM_HEIGHTS[item[0]]
			items.append([item,Rect2(121,y,478,tall)])
			y+=tall+ITEM_GAP
		y+=SECTION_GAP
	return [bars,items]

func section_bar(i):
	return settings_layout()[0][i]

func section_of(key):
	for i in SETTINGS_SECTIONS.size():
		for item in SETTINGS_SECTIONS[i][1]:
			if item[1]==key: return i
	return -1

# A choice's row, while its section is open. A closed one has no room on screen.
func setting_row(key):
	for entry in settings_layout()[1]:
		if entry[0][1]==key: return entry[1]
	return Rect2()

# The lowest point the panel's contents reach, with any one section open.
func settings_bottom(open):
	var keep=settings_open
	settings_open=open
	var layout=settings_layout()
	settings_open=keep
	var last=layout[1][-1][1] if not layout[1].is_empty() else layout[0][-1]
	return maxf(last.end.y,layout[0][-1].end.y)

func slider_track(key):
	var row=setting_row(key)
	return Rect2(row.position.x+30,row.end.y-32,row.size.x-60,10)

# The upper part of a slider's row is its label, so a stray tap there changes nothing.
func slider_at(pos):
	for entry in settings_layout()[1]:
		var row=entry[1]
		if entry[0][0]=="slider" and row.has_point(pos) and pos.y>=row.position.y+40: return entry[0][1]
	return ""

func choice_box(key,i):
	var row=setting_row(key)
	var width=92
	var gap=6
	var count=Settings.CHOICES[key].size()
	var x=row.end.x-17-count*width-(count-1)*gap
	return Rect2(x+i*(width+gap),row.get_center().y-22,width,44)

func apply_settings():
	Settings.save()
	Settings.apply_frame_rate()
	Bloom.refresh()
	world.apply_settings()
	rogue.apply_settings()

func flip_setting(key):
	Settings.values[key]=not Settings.values[key]
	apply_settings()
	audio.fx("select")

func settings_input(pos):
	var layout=settings_layout()
	for i in layout[0].size():
		if layout[0][i].has_point(pos):
			# A tap on the open section's bar folds it away.
			settings_open=-1 if settings_open==i else i
			audio.fx("select")
			return
	for entry in layout[1]:
		if entry[0][0]=="switch" and entry[1].has_point(pos):
			flip_setting(entry[0][1])
			return
	if setting_row("log").has_point(pos):
		export_log()
		return
	for key in Settings.CHOICES:
		if not setting_row(key).has_point(pos): continue
		# A tap between choices, or on the label, takes the nearest one.
		var nearest=0
		for i in Settings.CHOICES[key].size():
			if absf(pos.x-choice_box(key,i).get_center().x)<absf(pos.x-choice_box(key,nearest).get_center().x): nearest=i
		if nearest!=Settings.values[key]:
			Settings.values[key]=nearest
			apply_settings()
			audio.fx("select")
		return
	for entry in layout[1]:
		if entry[1].has_point(pos): return
	if pos.y<SETTINGS_TOP or not SETTINGS_PANEL.has_point(pos):
		state=settings_from
		audio.fx("select")

func slide_setting(x):
	var track=slider_track(sliding)
	var before=Settings.values[sliding]
	Settings.set_slider(sliding,(x-track.position.x)/track.size.x)
	if sliding=="grass" and Settings.values.grass!=before: world.apply_settings()
	if sliding=="bloom" and Settings.values.bloom!=before: Bloom.refresh()

# --- Practice ----------------------------------------------------------------------
# A row for each class, with a card for each of its games. One element button sets
# every elemental class at once; the Archer and Healer stay Colorless. A toggle picks
# endless play or a normal round.
const PRACTICE_PANEL=Rect2(55,196,610,972)
const PRACTICE_BACK=Rect2(78,224,92,84)
# Lined up with the right-hand column of cards.
const PRACTICE_MODE=Rect2(365,229,172,74)
const PRACTICE_ELEMENT=Rect2(547,229,90,74)
const PRACTICE_SETTINGS=Rect2(107,1064,506,74)
const PRACTICE_TOP=330.0
const PRACTICE_ROW=120.0

# The card for a game, in its class's row: the class's first game on the left.
func practice_card(id):
	var k=Arcade.Registry.class_of(id)
	var side=Arcade.Registry.VARIANTS[k].find(id)
	return Rect2(83+side*282,PRACTICE_TOP+k*PRACTICE_ROW,272,108)

func practice_element():
	return int(Arcade.Best.option("element",0))

func practice_endless():
	return bool(Arcade.Best.option("endless",true))

# The element a class practices in: the chosen one, or Colorless for those that are.
func practice_element_of(k):
	return Rules.fit_element(k,practice_element())

func practice_input(pos):
	if PRACTICE_BACK.has_point(pos):
		state="title"
		audio.fx("select")
		return
	if PRACTICE_MODE.grow(6).has_point(pos):
		backdrop_wave(PRACTICE_MODE.get_center())
		Arcade.Best.set_option("endless",not practice_endless())
		audio.fx("step")
		return
	if PRACTICE_ELEMENT.grow(6).has_point(pos):
		backdrop_wave(PRACTICE_ELEMENT.get_center())
		Arcade.Best.set_option("element",(practice_element()+1)%Rules.COLORLESS)
		audio.fx("step")
		return
	if PRACTICE_SETTINGS.has_point(pos):
		settings_from="practice"
		state="settings"
		audio.fx("select")
		return
	for id in Arcade.GAMES.size():
		if practice_card(id).has_point(pos):
			backdrop_wave(practice_card(id).get_center())
			start_practice(id)
			return
	if not PRACTICE_PANEL.has_point(pos):
		state="title"
		audio.fx("select")

func start_practice(id):
	var k=Arcade.Registry.class_of(id)
	# Practice never borrows a live unit, even when the draft matches.
	var trainee=b.make_unit(k,practice_element_of(k),Vector2i.ZERO,false)
	var partner=b.make_unit(0,2,Vector2i.UP,k!=5)
	if k==5: partner.hp=5
	state="arcade"
	audio.arcade=true
	audio.fx("go")
	arcade.start(trainee,partner,true,false,id,practice_endless())

# Endless, as a loop of two rings, or a normal round, as a single one.
func draw_mode_icon(c,endless):
	if endless:
		for side in [-1,1]: draw_arc(c+Vector2(side*11,0),10,0,TAU,24,INK,4.5,true)
	else:
		draw_arc(c,12,0,TAU,24,INK,4.5,true)
		disk(c.x,c.y,4,INK)

func draw_practice():
	var panel=PRACTICE_PANEL
	box(panel.position.x,panel.position.y,panel.size.x,panel.size.y,MILK,43)
	icon("back",PRACTICE_BACK.get_center().x,PRACTICE_BACK.get_center().y,1.14,INK)
	text_at("Practice",172,266,38,INK,1)
	var mode=PRACTICE_MODE
	var endless=practice_endless()
	var pill=push_button(mode,Color("d2f1e3") if endless else Color("e2eadf"),22,false)
	draw_mode_icon(Vector2(pill.position.x+38,pill.get_center().y),endless)
	text_at("Endless" if endless else "Normal",pill.position.x+72,pill.get_center().y,21,INK,1)
	var e=practice_element()
	var chip=push_button(PRACTICE_ELEMENT,ELEMENT[e].lightened(.75),22,false)
	icon(str(e),chip.get_center().x,chip.get_center().y,1.05,ELEMENT[e])
	for id in Arcade.GAMES.size():
		var card=push_button(practice_card(id),Color("e4eee8"),22,false)
		var k=Arcade.Registry.class_of(id)
		avatar(k,practice_element_of(k),card.position.x+50,card.get_center().y,.62)
		text_at(Arcade.Registry.NAMES[id],card.position.x+96,card.get_center().y-16,23,INK,1)
		var detail="Best "+str(Arcade.Best.best(id)) if endless else Rules.CLASSES[k]
		text_at(detail,card.position.x+96,card.get_center().y+19,18,DIM,1)
	var bar=push_button(PRACTICE_SETTINGS,Color("e2eadf"),20,false)
	icon("gear",bar.position.x+40,bar.get_center().y+1,.8,INK)
	text_at("Settings",bar.position.x+76,bar.get_center().y,25,INK,1)
	text_at("›",bar.end.x-30,bar.get_center().y-3,38,DIM)

# --- Main menu ---------------------------------------------------------------------
const TITLE_BUTTONS=["Rogue","Quick Battle","Practice","Settings"]
# Where Settings goes back to.
var settings_from="menu"
# The menus stand on the loading screen's glowing tiles, not on the map, which
# isn't drawn until a battle starts.
var backdrop=LoadingScreen.TileGrid.new()
var backdrop_time=0.0
# Menu buttons sink, round off and change shade while held down.
const PRESS_TIME=.08
var press_glow=0.0
var press_at=Vector2(-1,-1)

func on_backdrop():
	return state in ["title","practice"] or (state=="settings" and settings_from in ["title","practice","rogue"]) or (state=="rogue" and rogue.indoors())

# The music for what's on screen, from sound.gd's THEMES.
func theme():
	if state=="arcade": return audio.theme
	if rogue.fighting: return 3 if rogue.run.fight.boss else 0
	return 2 if state=="rogue" or on_backdrop() else 0

# The middle of the screen, which the tiles and the title center on.
func backdrop_middle():
	return 700.0+bottom_extra*.5

func update_backdrop(dt):
	var shown=on_backdrop()
	backdrop.visible=shown
	# The loading screen warms the map's shaders up, so it's drawn until then.
	world.visible=(not shown and state!="rogue") or loading!=null
	if not shown: return
	backdrop_time+=dt
	backdrop.advance(backdrop_time)
	var middle=backdrop_middle()
	backdrop.fit(Rect2(-1440,middle-2200,3600,4400),Vector2(360,middle))

# A shockwave through the tiles, from a button that was pressed.
func backdrop_wave(at):
	backdrop.wave(at-Vector2(360,backdrop_middle()))

func pressing(r):
	return press_glow if r.has_point(press_at) else 0.0

# A button that answers to the finger. Returns where it's drawn.
func push_button(r,fill,radius,shadow=true):
	return held_box(r,fill,radius,shadow,pressing(r))


func title_button(i):
	return Rect2(110,620+i*138+bottom_extra*.5,500,112)

func title_input(pos):
	for i in TITLE_BUTTONS.size():
		if not title_button(i).has_point(pos): continue
		backdrop_wave(title_button(i).get_center())
		match i:
			0:
				rogue.open()

			1:
				if board_lent: new_game()
				Arcade.Registry.game_mode=Arcade.Registry.RANDOM
				state="play"
				audio.fx("go")
			2:
				state="practice"
				audio.fx("select")
			3:
				settings_from="title"
				state="settings"
				audio.fx("select")
		return

const TITLE_ICONS=["map","fight","target","gear"]

func draw_title():
	draw_texture_rect(LoadingScreen.LOGO,Rect2(LoadingScreen.LOGO_AT.position+Vector2(0,bottom_extra*.5),LoadingScreen.LOGO_AT.size),false)
	for i in TITLE_BUTTONS.size():
		var drawn=push_button(title_button(i),MILK,30)
		# As far from the left edge as from the top and bottom ones.
		var middle=drawn.get_center().y
		icon(TITLE_ICONS[i],drawn.position.x+drawn.size.y*.5+6,middle,1.3,INK)
		text_at(TITLE_BUTTONS[i],360,middle,36)

func battle_button(i):
	return Rect2(98+178*i,964,168,95)

func menu_input(pos):
	if GAME_MODE_BUTTON.has_point(pos):
		Arcade.cycle_game_mode()
		audio.fx("step")
		return
	if PRACTICE_BUTTON.has_point(pos):
		state="title"
		audio.fx("select")
		return
	if SETTINGS_BUTTON.has_point(pos):
		settings_from="menu"
		state="settings"
		audio.fx("select")
		return
	if pos.y<320 or pos.y>1110 or pos.x<55 or pos.x>665 or (pos.y<430 and pos.x>540):
		state=menu_return
		return
	for i in 4:
		if absf(pos.y-(492+102*i))<49:
			if pos.x>489:
				draft_e[i]=Rules.next_element(draft[i],draft_e[i])
			else:
				# Anywhere up to halfway between the arrows goes back, the rest goes on.
				draft[i]=(draft[i]+(5 if pos.x<SQUAD_SPLIT else 1))%6
				draft_e[i]=Rules.fit_element(draft[i],draft_e[i])
			audio.fx("step")
			return
	for i in 3:
		if not battle_button(i).has_point(pos): continue
		if i==0 and board_seed==0: return
		roster=draft.duplicate()
		elements=draft_e.duplicate()
		board_seed+=i-1
		audio.fx("go")
		new_game()
		return

# The one way on from a finished Rogue battle.
const ROGUE_OVER_HEIGHT=286.0
func rogue_over():
	return Rect2(82,screen_middle()-ROGUE_OVER_HEIGHT*.5,556,ROGUE_OVER_HEIGHT)

# The same for a Quick Battle, with two ways on.
const OVER_HEIGHT=383.0
func over_panel():
	return Rect2(82,screen_middle()-OVER_HEIGHT*.5,556,OVER_HEIGHT)

func over_button(i):
	return Rect2(138,over_panel().position.y+128+i*120,444,90)

const CONFIRM_HEIGHT=272.0
func confirm_panel():
	return Rect2(82,screen_middle()-CONFIRM_HEIGHT*.5,556,CONFIRM_HEIGHT)

# Not yet, then End turn.
func confirm_button(i):
	return Rect2(120+245*i,confirm_panel().end.y-140,230,95)

func rogue_continue():
	return Rect2(138,rogue_over().end.y-134,444,90)

func screen_middle():
	return (1400.0+bottom_extra+safe_bottom)*.5

func tap(pos):
	if undo_steps:
		undo_input(pos)
		return
	var prior=wait_unit
	wait_unit=null
	if state=="over":
		if undo_rect().has_point(pos):
			open_undo()
		elif rogue.fighting:
			if rogue_continue().has_point(pos): rogue.finish_fight(result=="Victory")
		elif over_button(1).grow(8).has_point(pos):
			open_menu()
		elif over_button(0).grow(8).has_point(pos):
			board_seed+=1
			new_game()
		return
	if state=="title":
		title_input(pos)
		return
	if state=="practice":
		practice_input(pos)
		return
	if state=="settings":
		settings_input(pos)
		return
	if state=="menu":
		menu_input(pos)
		return
	if state=="confirm":
		state="play"
		if confirm_button(1).grow(6).has_point(pos):
			remember_action()
			if actor:
				actor.p=origin
			world.sync()
			enemy_turn()
		return
	if state!="play":
		return
	tip=""
	if pos.y<card_top+card_height:
		if rogue.fighting and pos.y>=card_top+CARD_HEIGHT-14 and shown_unit():
			rogue.show_sheet(shown_unit())
			return
		if inspecting!=Rules.NONE: return
		if target and pos.y>=card_top+63 and Settings.plays_minigames():
			preview=clampi(int((pos.x-110)/125),0,3)
			audio.fx("step",1.0+preview*0.08)
		elif actor:
			inspect_tile(actor.p)
		return
	if pos.y>=1250+bottom_extra:
		match int(pos.x/BUTTON_WIDTH):
			0:
				open_undo()
			1:
				threat=not threat
				refresh()
			2:
				if can_confirm_unit(): commit()
				else: state="confirm"
			3: open_menu()
		return
	var p=cell(pos)
	if not dragging and actor and not actor.spent and p==actor.p and cell(pressed)==p:
		if prior==actor and wait_tile==p and ticks-wait_time<=WAIT_WINDOW:
			target=null
			commit()
			return
		wait_unit=actor
		wait_tile=p
		wait_time=ticks
	tile_tap(p,dragging)

func leave_enemy_press(p):
	cancel_preview()
	browsing=true
	dragging=true
	if b.inside(p): inspect_tile(p)

# Android's back button or gesture. It never quits (quit_on_go_back is off).
func _notification(what):
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST: go_back()
		NOTIFICATION_APPLICATION_PAUSED: GameLog.note(GameLog.AWAY)
		NOTIFICATION_APPLICATION_RESUMED: GameLog.note(GameLog.BACK)
		NOTIFICATION_OS_MEMORY_WARNING: GameLog.pulse("The phone is low on memory")

func _exit_tree():
	GameLog.finish()

# Notes what's going on every so often, and whenever that changes, so a log that stops
# short shows where. A round whose script keeps failing is ended with what was earned,
# rather than left stuck.
func keep_log(dt):
	if state!=logged_state:
		logged_state=state
		errors_before=GameLog.script_errors
		GameLog.note("State: "+state)
	pulse_left-=dt
	if pulse_left<=0:
		pulse_left=PULSE_GAP
		if state=="arcade" and arcade.active: GameLog.pulse("Playing "+arcade.round_name()+" at "+str(snappedf(arcade.t,.1))+" s, score "+str(arcade.score))
		else: GameLog.pulse("On the map, "+state)
	if state=="arcade" and not arcade.returning and arcade.active and GameLog.script_errors-errors_before>=GIVE_UP_ERRORS:
		errors_before=GameLog.script_errors
		GameLog.note("Gave up on a round that kept failing")
		if arcade.result<0: arcade.result=arcade.grade()
		finish_arcade(arcade.result)

func log_summary():
	if export_note: return export_note
	return "The last launch ended unexpectedly" if GameLog.last_ended_badly else "The last few launches, for a bug report"

# Asks where to save the log, or copies it if there's nowhere to ask.
func export_log():
	audio.fx("select")
	var text=GameLog.report()
	var named="Fever-log-"+Time.get_datetime_string_from_system().replace(":","-")+".txt"
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var error=DisplayServer.file_dialog_show("Export game log",OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS),named,false,DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,PackedStringArray(["*.txt;Text;text/plain"]),func(picked,paths,_filter): save_log.call_deferred(text,paths[0] if picked and not paths.is_empty() else ""))
		if error==OK: return
	copy_log(text)

func save_log(text,to):
	if to=="": return
	var out=FileAccess.open(to,FileAccess.WRITE)
	if not out:
		copy_log(text)
		return
	out.store_string(text)
	out.close()
	export_note="Saved"
	GameLog.note("Exported the log")

func copy_log(text):
	DisplayServer.clipboard_set(text)
	export_note="Copied to the clipboard"
	GameLog.note("Copied the log")

# One step back out of whatever is open. On the bare map, or in a fight's own
# minigame, there is nothing to back out of.
func go_back():
	if loading: return
	if undo_steps:
		show_step(undo_steps.size()-1)
		undo_steps.clear()
		return
	match state:
		"arcade":
			if arcade.practice: arcade.done.emit(arcade.result)
		"play":
			if inspecting!=Rules.NONE: clear_inspection()
			else: cancel_preview()
		"practice": state="title"
		"rogue": rogue.go_back()
		"settings": state=settings_from
		"menu":
			if rogue.fighting: rogue.go_back()
			else: state=menu_return
		"confirm": state="play"

func _input(event):
	awake=STAYS_AWAKE
	if event is InputEventMouse: event=make_input_local(event)
	if undo_steps:
		if event.is_action_pressed("ui_cancel"):
			go_back()
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			undo_input(event.position)
		return
	if state=="arcade":
		return
	if event.is_action_pressed("ui_cancel"):
		go_back()
		return
	if rogue.showing():
		rogue.pointer(event)
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed=event.position
			press_at=pressed
			browsing=false
			drag_unit=null
			drag_path=[]
			pointer_down=true
			hold_time=0.0
			var p=cell(pressed)
			var u=b.at(p)
			var planning=state in ["play","moving"] and actor and not actor.foe and b.inside(p)
			var can_target=planning and u and best_attack(u)!=Rules.NONE
			var outside_plan=planning and not paths.has(p) and (not u or (u.foe and not can_target))
			if state=="moving" and walk_step and outside_plan:
				walk_step.kill()
				walk_step_ended.emit(false)
			ignores_release=state not in ["play","confirm","menu","practice","settings","over","title"]
			if state=="settings":
				sliding=slider_at(pressed)
				if sliding: slide_setting(pressed.x)
			if state=="play" and b.inside(p):
				if outside_plan: cancel_preview()
				if can_target and u.foe:
					pressed_enemy=u
					confirming_press=target==u
					wait_unit=null
					clear_inspection()
					if not confirming_press: tile_tap(p,true)
				elif u and not u.foe and not u.spent:
					drag_unit=u
					if u!=actor and not can_target:
						if actor: actor.p=origin
						select(u)
				elif can_target:
					clear_inspection()
				else:
					inspect_tile(p)
		else:
			if not pointer_down:
				return
			pointer_down=false
			if sliding:
				sliding=""
				Settings.save()
				audio.fx("step")
				return
			if pressed_enemy:
				var p=cell(event.position)
				if p!=pressed_enemy.p:
					if paths.has(p) or best_attack(b.at(p))!=Rules.NONE:
						var unit=actor
						cancel_preview()
						select(unit)
						tile_tap(p,true)
					else:
						leave_enemy_press(p)
				elif confirming_press:
					commit()
				pressed_enemy=null
				confirming_press=false
			elif browsing:
				finish_browse(cell(event.position))
			elif hold_time<0:
				if actor: clear_inspection()
				wait_unit=null
			elif dragging and not b.inside(cell(event.position)):
				wait_unit=null
			elif not ignores_release:
				tap(event.position)
			dragging=false
			browsing=false
			drag_unit=null
			hover=Rules.NONE
	elif event is InputEventMouseMotion and sliding:
		slide_setting(event.position.x)
	elif event is InputEventMouseMotion and pointer_down and state not in ["play","moving"] and not undo_rect().has_point(pressed):
		# A held button lets go when the finger slides off it.
		press_at=event.position
	elif event is InputEventMouseMotion and pointer_down and pressed_enemy:
		var p=cell(event.position)
		if p!=pressed_enemy.p and not paths.has(p) and best_attack(b.at(p))==Rules.NONE:
			leave_enemy_press(p)
	elif event is InputEventMouseMotion and pointer_down and undo_rect().has_point(pressed):
		if not undo_rect().has_point(event.position): pointer_down=false
	elif event is InputEventMouseMotion and pointer_down and state=="play" and not ignores_release:
		if not b.inside(cell(pressed)): return
		if not dragging:
			if event.position.distance_to(pressed)<=16: return
			browsing=drag_unit==null
			dragging=true
			wait_unit=null
			hold_time=0
			if not browsing:
				clear_inspection()
				if drag_unit!=actor:
					if actor: actor.p=origin
					select(drag_unit)
		var p=cell(event.position)
		if p==hover: return
		hover=p
		if not browsing:
			var traced=trace_drag(p)
			if traced: drag_path=traced
		if browsing and b.inside(hover): inspect_tile(hover)

func _process(dt):
	ticks+=dt
	keep_log(dt)
	update_turn_banner()
	fps_label.visible=Settings.values.fps
	if fps_label.visible: fps_label.text=str(roundi(Engine.get_frames_per_second()))+" FPS"
	update_backdrop(dt)
	rogue.update(dt)
	audio.play_theme(theme())
	press_glow=move_toward(press_glow,1.0 if pointer_down else 0.0,dt/PRESS_TIME)
	var tempo=arcade.music_tempo() if state=="arcade" else 1.0
	if not is_equal_approx(audio.tracks[1].pitch_scale,tempo): audio.tracks[1].pitch_scale=tempo
	if state=="arcade":
		if arcade.entering:
			world.idle(ticks,actor)
			# Fade the forecast and buttons before the minigame HUD appears.
			self_modulate.a=1.0-smoothstep(.05,.62,arcade.entry_time/arcade.ENTRY_TIME)
			pulse_brackets()
		return
	self_modulate.a=1.0
	if state=="play" and pointer_down and not pressed_enemy and not dragging and hold_time>=0 and b.inside(cell(pressed)):
		hold_time+=dt
		if hold_time>0.44:
			inspect_tile(cell(pressed))
			hold_time=-1
			audio.fx("step")
	world.idle(ticks,actor)
	for a in particles:
		a[0]+=dt*a[1]
		a[1].y+=dt*340
		a[2]-=dt
	for a in floaters:
		a[0].y=maxf(226,a[0].y-dt*76)
		a[3]-=dt
	particles=particles.filter(func(a):return a[2]>0)
	floaters=floaters.filter(func(a):return a[3]>0)
	pulse_brackets()
	redraw_if_moving(dt)

func bracket(p,c):
	brackets.mark(center(p),c)

func hp_bar(x,y,w,u,after=-1):
	box(x,y,w,11,Color("d4e1da"),6)
	if after<0:
		after=u.hp
	box(x,y,w*maxi(u.hp,after)/u.s[0],11,CORAL if after<u.hp else SUN,6)
	box(x,y,w*mini(u.hp,after)/u.s[0],11,MINT,6)

func stats(u):
	avatar(u.k,u.e,79,card_top+64,1.06,u.foe)
	icon(str(u.e),186,card_top+30,.79,ELEMENT[u.e])
	var called=u.get("name",Rules.CLASSES[u.k])
	text_at(called,214,card_top+30,32,INK,1)
	# Someone with a name still says what they are.
	if u.has("name"): icon(CLASS_ICONS[u.k],242+font.get_string_size(called,HORIZONTAL_ALIGNMENT_LEFT,-1,32).x,card_top+30,.72,DIM)
	text_at(str(u.hp)+" / "+str(u.s[0])+" HP",686,card_top+30,25,INK,-1)
	hp_bar(167,card_top+54,518,u)
	var magical=u.k in [4,5]
	var icons=["magic" if magical else "sword","shield","ward","terrain_def","skill"]
	var values=[str(b.attack_stat(u)),str(b.defense(u,false)),str(b.defense(u,true)),str(b.cover_percent(u))+"%",str(b.skill_of(u))]
	# What a skill is raising or lowering just now stands out.
	var braced=b.bracing(u)
	var changes=[b.attack_stat(u)-u.s[2 if magical else 1],braced,braced,0,b.skill_of(u)-u.s[5]]
	for i in icons.size():
		var x=186+109*i
		icon(icons[i],x,card_top+94,.77,DIM)
		text_at(values[i],x+28,card_top+94,26,INK if not changes[i] else (Color("14855f") if changes[i]>0 else Color("c8452c")),1)

# The unit whose card is open, if any.
func shown_unit():
	return b.at(inspecting) if inspecting!=Rules.NONE else actor

# In a Rogue battle, the skills of whoever the card is about. A tap on them tells more.
func draw_skills():
	var y=card_top+CARD_HEIGHT+14
	if inspecting==Rules.NONE and actor and target:
		for side in [[actor,24],[b.interceptor(actor,target),372]]: skill_row(side[0],side[1],y,17,310)
		return
	var u=shown_unit()
	if not u: return
	if u.get("boons",[]).is_empty() and u.get("skills",[]).is_empty():
		var words=["Boss"] if u.get("boss",false) else []
		if b.status(u,"entangle"): words.append("Entangled, -1 move")
		if b.status(u,"shatter"): words.append("Shattered, -"+str(b.status(u,"shatter"))+" Atk and Def")
		text_at("   ".join(words) if words else "No skills",170,y,20,DIM,1)
	else: skill_row(u,170,y,17,500)

func forecast():
	# A Guardian steps in for the one aimed at.
	var facing=b.interceptor(actor,target)
	avatar(actor.k,actor.e,60,card_top+63,.84,actor.foe)
	avatar(facing.k,facing.e,660,card_top+63,.84,facing.foe)
	var friendly=actor.foe==target.foe
	if friendly and actor.k!=5:
		text_at(Rules.SUPPORT[actor.k],360,card_top+47,36)
		text_at(Rules.CLASSES[actor.k]+"  →  "+Rules.CLASSES[target.k],360,card_top+92,24,DIM)
		return
	var f=b.forecast(actor,target,preview if Settings.plays_minigames() else 2,approach_destination)
	if not friendly:
		edge_badge(98,card_top+27,b.edge(actor,facing))
		edge_badge(622,card_top+27,b.edge(facing,actor))
	var a=maxi(0,actor.hp-f[1])
	var t=clampi(facing.hp+(1 if friendly else -1)*f[0],0,facing.s[0])
	text_at(str(actor.hp)+" → "+str(a),232,card_top+26,30)
	text_at(str(facing.hp)+" → "+str(t),488,card_top+26,30)
	icon("heal" if friendly else "fight",360,card_top+25,.77,MINT if friendly else CORAL)
	hp_bar(126,card_top+47,208,actor,a)
	hp_bar(386,card_top+47,208,facing,t)
	# Without minigames it's a Hit, or by these chances, a Glance or a Crit.
	var played=Settings.plays_minigames()
	var chances=[0,b.glance_chance(actor),0,b.crit_chance(actor)]
	for i in 4:
		var x=172+125*i if played else [0,168,360,496][i]
		if not played:
			if i==0 or (i==1 and not chances[1]): continue
			if i!=2: text_at(str(chances[i])+"%",x+40,card_top+94,21,DIM,1)
		var on=i==(preview if played else 2)
		if on:
			box(x-57,card_top+68,114,54,INK,16)
		var c=MILK if on else DIM
		icon(["miss","shield","heal" if friendly else "sword","star" if friendly else "skull"][i],x-21,card_top+94,.62,c)
		text_at(b.forecast(actor,target,i,approach_destination)[0],x+14,card_top+94,23,c)

# Green chevrons up on a unit's portrait when its element or class has the edge over the
# other, red ones down when it's at a disadvantage, and nothing when it's even.
func edge_badge(x,y,edge):
	if is_equal_approx(edge,1.0): return
	var up=edge>1.0
	disk(x,y,20,MILK)
	disk(x,y,17,MINT if up else CORAL)
	icon("edge_up" if up else "edge_down",x,y,.62,MILK)

func terrain_card(tile):
	terrain_portrait(tile,79,card_top+64)
	text_at(Rules.TERRAIN[tile],166,card_top+30,34,INK,1)
	icon("terrain_def",565,card_top+30,.81,DIM)
	text_at(str(Rules.COVER_PERCENT[tile])+"%",624,card_top+30,27,INK)
	if tile==Rules.FORTRESS:
		icon("heal",388,card_top+30,.81,DIM)
		text_at("+"+str(Rules.FORTRESS_HEAL),447,card_top+30,27,INK)
	box(166,card_top+53,518,3,Color("d8dfcf"),2)
	for i in 3:
		var x=166+177*i
		var cost=b.cost([0,1,2][i],tile)
		box(x,card_top+68,160,48,Color("e8edde"),16)
		icon(MOVE_ICONS[i],x+45,card_top+91,.81,DIM)
		text_at(str(cost) if cost<999 else "×",x+104,card_top+91,28)

func hud():
	box(0,-position.y,720,card_top+card_height+position.y,MILK)
	box(0,card_top+card_height-4,720,4,Color("1f38482a"))
	if inspecting!=Rules.NONE:
		var u=b.at(inspecting)
		if u:
			stats(u)
		else:
			terrain_card(b.tiles[inspecting])
	elif actor and target and (not pressed_enemy or confirming_press) and not strike_fx and state not in ["resolve","over"]:
		forecast()
	elif actor:
		stats(actor)
	else:
		text_at("Turn "+str(b.round_no),360,card_top+64,34)
	if rogue.fighting: draw_skills()
	box(0,1250+bottom_extra,720,150+safe_bottom,MILK)
	box(0,1250+bottom_extra,720,4,Color("1f38482a"))
	var action=can_confirm_unit()
	for i in 4:
		var x=BUTTON_WIDTH*(i+.5)
		var enabled=state=="play"
		if i==0: enabled=enabled and can_undo()
		var col=INK if enabled else Color("b1c0bf")
		if i==0 and undo_steps:
			box(x-45,1277+bottom_extra,90,86,INK,25)
			col=MILK
		if i==1 and threat:
			box(x-45,1277+bottom_extra,90,86,CORAL,25)
			col=MILK
		if i==2 and enabled and action:
			box(x-49,1277+bottom_extra,98,86,INK if not target else (MINT if target.foe==actor.foe else CORAL),27)
			col=MILK
		icon(["undo","eye","check" if action else "next","menu"][i],x,1320+bottom_extra,1.16,col)
	if rogue.fighting: draw_undo_count()

# How many uses of Undo a Rogue battle has left, on its button.
func draw_undo_count():
	var at=Vector2(BUTTON_WIDTH*.5+42,1290+bottom_extra)
	disk(at.x,at.y,19,MILK)
	disk(at.x,at.y,16,CORAL if rogue.run.undos<=0 else INK)
	text_at(rogue.run.undos,at.x,at.y,20,MILK)

# Which of a class's minigames to play: a die for random, or a fixed choice.
func draw_game_mode_button():
	var area=GAME_MODE_BUTTON
	var c=area.get_center()
	box(area.position.x,area.position.y,area.size.x,area.size.y,Color("e2eadf"),22)
	if Arcade.game_mode()==0:
		box(c.x-21,c.y-21,42,42,INK,10)
		for pip in [Vector2(-10,-10),Vector2(10,-10),Vector2(0,0),Vector2(-10,10),Vector2(10,10)]:
			disk(c.x+pip.x,c.y+pip.y,4,MILK)
	else:
		disk(c.x,c.y,25,INK)
		text_at(Arcade.game_mode(),c.x,c.y-1,32,MILK)

func draw_menu():
	box(0,-position.y,720,1400+bottom_extra+position.y+safe_bottom,Color("112d44ad"))
	if state=="settings":
		box(SETTINGS_PANEL.position.x,SETTINGS_PANEL.position.y,SETTINGS_PANEL.size.x,SETTINGS_PANEL.size.y,MILK,43)
		draw_settings()
		return
	if state=="practice":
		draw_practice()
		return
	box(55,320,610,790,MILK,43)
	text_at("Squad",107,386,40,INK,1)
	draw_game_mode_button()
	# Back to the main menu.
	var back=push_button(Rect2(330,349,204,74),Color("d2f1e3"),22,false)
	icon("back",back.position.x+38,back.get_center().y,.82,INK)
	text_at("Menu",back.position.x+122,back.get_center().y,26,INK)
	icon("close",598,384,1,DIM)
	for i in 4:
		var y=492+i*102
		avatar(draft[i],draft_e[i],146,y,.76)
		text_at("‹",227,y-3,38,DIM)
		text_at(Rules.CLASSES[draft[i]],352,y,29)
		text_at("›",475,y-3,38,DIM)
		var chip=push_button(Rect2(517,y-38,87,76),ELEMENT[draft_e[i]].lightened(.75),19,false)
		icon(str(draft_e[i]),chip.get_center().x,chip.get_center().y,1.05,ELEMENT[draft_e[i]])
	var bar=push_button(Rect2(107,858,506,79),Color("e2eadf"),20,false)
	icon("gear",bar.position.x+40,bar.get_center().y+1,.8,INK)
	text_at("Settings",bar.position.x+76,bar.get_center().y,25,INK,1)
	text_at("›",bar.end.x-30,bar.get_center().y-3,38,DIM)
	for i in 3:
		var button=battle_button(i)
		var muted=i==0 and board_seed==0
		var p=button.get_center()
		if muted: box(button.position.x,button.position.y,button.size.x,button.size.y,Color("e4ebe4"),23)
		else: p=push_button(button,MINT if i==2 else INK,23,false).get_center()
		text_at(["Previous","Replay","Next"][i],p.x,p.y,26,Color("879c9e") if muted else (INK if i==2 else MILK))

func draw_switch(row,label,enabled):
	box(row.position.x,row.position.y,row.size.x,row.size.y,Color("e2eadf"),20)
	var middle=row.get_center().y
	text_at(label,row.position.x+23,middle-1,25,INK,1)
	var x=row.end.x-100
	box(x,middle-21,77,42,MINT if enabled else DIM,23)
	disk(x+(56 if enabled else 21),middle,16,MILK)

func draw_action(row,label,detail):
	box(row.position.x,row.position.y,row.size.x,row.size.y,MINT,20)
	text_at(label,row.get_center().x,row.position.y+36,27)
	text_at(detail,row.get_center().x,row.position.y+69,20)

# A line that only tells something, such as which build this is.
func draw_note(row,label,value):
	box(row.position.x,row.position.y,row.size.x,row.size.y,Color("e2eadf"),20)
	var middle=row.get_center().y
	text_at(label,row.position.x+23,middle-1,25,INK,1)
	text_at(value,row.end.x-23,middle-1,25,Color("587073"),-1)

func note_value(key):
	if key=="version": return "v"+str(ProjectSettings.get_setting("application/config/version","?"))
	return ""

# What the picked choice comes to, under its label.
func choice_note(key):
	if key=="frame_rate": return str(Settings.target_fps())+" FPS"
	return ["Based on Skill","More forgiving",""][Settings.values.minigames]

func draw_choices(row,key,label):
	var middle=row.get_center().y
	box(row.position.x,row.position.y,row.size.x,row.size.y,Color("e2eadf"),20)
	var note=choice_note(key)
	text_at(label,row.position.x+23,middle-(12 if note else 1),25,INK,1)
	text_at(note,row.position.x+23,middle+14,19,Color("6f8487"),1)
	for i in Settings.CHOICES[key].size():
		var choice=choice_box(key,i)
		var picked=i==Settings.values[key]
		box(choice.position.x,choice.position.y,choice.size.x,choice.size.y,MINT if picked else DIM,22)
		text_at(Settings.CHOICES[key][i],choice.get_center().x,choice.get_center().y-1,23 if key=="frame_rate" else 20,MILK if picked else INK)

func draw_slider(row,key,label):
	var share=Settings.values[key]
	box(row.position.x,row.position.y,row.size.x,row.size.y,Color("e2eadf"),20)
	text_at(label,row.position.x+23,row.position.y+32,25,INK,1)
	text_at("Off" if share==0 else str(roundi(share*100))+"%",row.end.x-23,row.position.y+32,25,INK,-1)
	var track=slider_track(key)
	box(track.position.x,track.position.y,track.size.x,track.size.y,DIM,5)
	box(track.position.x,track.position.y,track.size.x*share,track.size.y,MINT,5)
	var knob=track.position.x+track.size.x*share
	disk(knob,track.get_center().y,20,INK)
	disk(knob,track.get_center().y,15,MILK)

# A section's bar: its name, a short reading of what's inside, and a chevron that
# points down while it's open.
func draw_section_bar(i,bar):
	var open=i==settings_open
	box(bar.position.x,bar.position.y,bar.size.x,bar.size.y,INK if open else Color("d2f1e3"),22)
	var middle=bar.get_center().y
	var ink=MILK if open else INK
	text_at(SETTINGS_SECTIONS[i][0],bar.position.x+26,middle-1,29,ink,1)
	if not open: text_at(section_summary(i),bar.end.x-62,middle,19,Color("587073"),-1)
	var c=Vector2(bar.end.x-34,middle)
	var points=[Vector2(-9,-5),Vector2(9,-5),Vector2(0,6)] if open else [Vector2(-5,-9),Vector2(-5,9),Vector2(6,0)]
	shape(points.map(func(p):return c+p),ink)

func section_summary(i):
	var parts=[]
	for item in SETTINGS_SECTIONS[i][1]:
		if item[0]=="slider":
			var share=Settings.values[item[1]]
			parts.append(item[3 if item.size()>3 else 2]+" "+("Off" if share==0 else str(roundi(share*100))+"%"))
		elif item[1]=="minigames":
			parts.append(item[2]+" "+Settings.MINIGAMES[Settings.values.minigames])
		elif item[0]=="note":
			parts.append(note_value(item[1]))
	return "  ".join(parts.slice(0,2))

func draw_settings():
	icon("back",126,275,1.14,INK)
	text_at("Settings",192,275,40,INK,1)
	var layout=settings_layout()
	for i in layout[0].size(): draw_section_bar(i,layout[0][i])
	for entry in layout[1]:
		var item=entry[0]
		match item[0]:
			"slider": draw_slider(entry[1],item[1],item[2])
			"switch": draw_switch(entry[1],item[2],Settings.values[item[1]])
			"choices": draw_choices(entry[1],item[1],item[2])
			"action": draw_action(entry[1],item[2],log_summary())
			"note": draw_note(entry[1],item[2],note_value(item[1]))
func route_arrow(cells,color,offset=0.0):
	if cells.size()<2: return
	var points=PackedVector2Array()
	for cell_pos in cells: points.append(center(cell_pos))
	var first_dir=points[0].direction_to(points[1])
	var heading=points[-2].direction_to(points[-1])
	if offset:
		for i in points.size(): points[i]+=heading.orthogonal()*offset
	points[0]+=first_dir*tile_size*.24
	var tip=points[-1]-heading*tile_size*.24
	var base=tip-heading*tile_size*.19
	points[-1]=base
	stroke(points,INK,tile_size*.16)
	stroke(points,color,tile_size*.10)
	var side=heading.orthogonal()*tile_size*.13
	shape([tip,base+side,base-side],INK)
	shape([tip-heading*3,base+side*.69,base-side*.69],color)

func draw_ranges():
	var moves=inspected_moves if inspected_moves else paths
	for p in moves:
		if not b.at(p):
			draw_circle(center(p),5,Color("effffae0"))

func _draw():
	brackets.clear()
	if state=="arcade" and not arcade.entering:
		return
	if state=="rogue": return
	if on_backdrop():
		if state=="title": draw_title()
		else: draw_menu()
		return
	var arrows=[]
	if arcade.entering or state in ["play","confirm"] or (state=="moving" and actor and not actor.foe) or (state in ["menu","practice","settings"] and menu_return=="play"):
		draw_ranges()
	if state=="play" or arcade.entering:
		if actor and inspecting==Rules.NONE:
			bracket(actor.p,MILK)
		if dragging and not browsing and actor and b.inside(hover):
			var hovered_unit=b.at(hover)
			if drag_path and (paths.has(hover) or b.can_act_from(actor,hovered_unit,drag_path.back())):
				if hovered_unit and hovered_unit!=actor:
					bracket(hover,SUPPORT_CURSOR if hovered_unit.foe==actor.foe else SUN)
				arrows.append([route_to(drag_path),MILK,0.0])
				bracket(drag_path.back(),MILK)
	if state=="enemy" and actor:
		bracket(actor.p,CORAL)
	if pressed_enemy:
		bracket(pressed_enemy.p,SUN)
	elif (state=="play" or approach_destination!=Rules.NONE) and target and inspecting==Rules.NONE and not dragging:
		bracket(target.p,SUPPORT_CURSOR if target.foe==actor.foe else SUN)
		if actor.foe==target.foe and actor.k!=5:
			var ends=b.support_positions(actor,target,actor.p)
			for i in ends.size():
				var start=[actor.p,target.p][i]
				if ends[i]==start: continue
				arrows.append([[start,ends[i]],SUPPORT_CURSOR,tile_size*.11 if actor.k==0 else 0.0])
				bracket(ends[i],SUPPORT_CURSOR)
	if inspecting!=Rules.NONE:
		bracket(inspecting,MILK)
	for u in b.units:
		if u.hp<=0:
			continue
		var pos=center(u.p)
		var supporting=target and actor and actor.k!=5 and actor.foe==target.foe and state in ["resolve","enemy"]
		if (state=="moving" and u==actor) or u in gliding or (supporting and (u==actor or u==target)):
			pos=world.camera.unproject_position(world.actors[b.units.find(u)][0].position)
			pos=to_local(pos)-Vector2(0,tile_size*World.FOOT_Y)
		var x=pos.x
		var y=pos.y+.30*tile_size
		box(x-33,y-4,66,11,INK,6)
		box(x-30,y-1,60.0*u.hp/u.s[0],5,CORAL if u.foe else MINT,3)
		disk(x-32,y-6,16,INK)
		disk(x-32,y-6,14,ELEMENT[u.e])
		icon(CLASS_ICONS[u.k],x-32,y-6,.57,MILK)
		if u.get("boss",false):
			icon("crown",x,y-tile_size*1.12,.95,INK)
			icon("crown",x,y-tile_size*1.12,.72,SUN)
		if u.spent:
			disk(x+25,y-17,13,INK)
			icon("check",x+25,y-17,.47,MILK)
		var marks=0
		for id in ["entangle","shatter","bardic","tailwind","courier"]:
			if not b.status(u,id): continue
			disk(x+34,y-4-27*marks,14,INK)
			skill_badge(id,x+34,y-4-27*marks,12)
			marks+=1
	pulse_brackets()
	for arrow in arrows: route_arrow(arrow[0],arrow[1],arrow[2])
	if strike_fx: strike_fx.draw(self)
	for a in particles:
		draw_circle(a[0],a[2]*13,a[3])
	for a in floaters:
		var size=roundi((51 if a[4]==3 else 43)+10*maxf(0,1-absf(a[3]-.77)*10))
		var half=font.get_string_size(a[1],HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*.5
		var xy=a[0]+Vector2(-half,.34*size)
		draw_string_outline(font,xy,a[1],HORIZONTAL_ALIGNMENT_LEFT,-1,size,11,INK)
		draw_string(font,xy,a[1],HORIZONTAL_ALIGNMENT_LEFT,-1,size,a[2])
		if a[4]:
			var label=RESULT_NAMES[a[4]]
			var left=a[0]+Vector2(-font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x*.5,-38)
			draw_string_outline(font,left,label,HORIZONTAL_ALIGNMENT_LEFT,-1,27,9,INK)
			draw_string(font,left,label,HORIZONTAL_ALIGNMENT_LEFT,-1,27,a[2])
	hud()
	if state=="title":
		draw_title()
	if state in ["menu","practice","settings"] and not rogue.showing():
		draw_menu()
	if state=="confirm" or state=="over":
		box(0,-position.y,720,1400+bottom_extra+position.y+safe_bottom,Color("102f45a8"))
		var panel=confirm_panel() if state=="confirm" else (rogue_over() if rogue.fighting else over_panel())
		box(panel.position.x,panel.position.y,panel.size.x,panel.size.y,MILK,39)
		if state=="confirm":
			text_at("End turn?",360,panel.position.y+72,39)
			for j in 2:
				var choice=push_button(confirm_button(j),INK if j else Color("e2eadf"),24,false)
				icon("check" if j else "close",choice.get_center().x,choice.get_center().y,1.1,MILK if j else INK)
		else:
			text_at(result,360,panel.position.y+78,44)
			if rogue.fighting:
				var on=push_button(rogue_continue(),INK,25,false)
				text_at("Continue",360,on.get_center().y,30,MILK)
			else: for j in 2:
				var choice=push_button(over_button(j),INK if not j else Color("e2eadf"),25,false)
				text_at("New battle" if not j else "Squad",360,choice.get_center().y,30,MILK if not j else INK)
	if state=="over" and can_undo():
		disk(BUTTON_WIDTH*.5,1320+bottom_extra,47,MILK)
		icon("undo",BUTTON_WIDTH*.5,1320+bottom_extra,1.16,INK)
		if rogue.fighting: draw_undo_count()
	if tip and ticks<tip_until:
		box(175,1155+bottom_extra,370,68,NAVY,25)
		text_at(tip,360,1188+bottom_extra,25,MILK)

	if undo_steps: draw_undo()

func update_turn_banner():
	var elapsed=ticks-banner_started
	if state not in ["play","enemy","moving","resolve"] or undo_steps: elapsed=-1.0
	turn_banner.show_at(elapsed,enemy_banner,screen_middle())

func draw_undo():
	var corner=undo_panel().position
	box(corner.x,corner.y+7,300,200,Color("172e4266"),29)
	box(corner.x,corner.y,300,200,MILK,29)
	shape([corner+Vector2(54,198),corner+Vector2(94,198),corner+Vector2(74,217)],MILK)
	box(corner.x+22,corner.y+99,256,2,Color("20354a24"))
	for row in 2:
		var y=corner.y+50+100*row
		text_at(["Turn","Move"][row],corner.x+150,y,28)
		for dir in [-1,1]:
			var center_pt=Vector2(corner.x+150+dir*100,y)
			var enabled=undo_destination(row,dir)!=undo_index
			disk(center_pt.x,center_pt.y,32,INK if enabled else Color("e6e9dd"))
			stroke([center_pt+Vector2(-5*dir,-12),center_pt+Vector2(7*dir,0),center_pt+Vector2(-5*dir,12)],MILK if enabled else Color("a8b7b8"),6)

func snap(id):
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var folder=OS.get_environment("FEVER_SCREENSHOTS")
	if folder.is_empty(): folder=ProjectSettings.globalize_path("res://").path_join("../screenshots").simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	get_viewport().get_texture().get_image().save_png(folder.path_join(id+".png"))

func gallery():
	await get_tree().process_frame
	await snap("Battlefield")
	await tile_tap(b.units[1].p)
	await snap("Forecast")
	open_menu()
	await snap("Squad")
	menu_input(PRACTICE_BUTTON.get_center())
	await snap("Title")
	title_input(title_button(2).get_center())
	await snap("Practice")
	for i in 6:
		state="arcade"
		arcade.start(b.make_unit(i,i%3,Vector2i.ZERO,false),b.units[2 if i==5 else 1])
		await snap("arc"+str(i))
		arcade.started=true
		arcade.t=.67
		if i==1:
			arcade.t=1.43
		if i==2:
			arcade.active.vy=-240
		await snap("motion"+str(i))
		arcade.hide()
	state="play"
	await snap("return")
	get_tree().quit()
