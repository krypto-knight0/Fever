extends "res://scripts/paint.gd"

const Rules=preload("res://scripts/battle.gd")
const World=preload("res://scripts/models.gd")
const Sound=preload("res://scripts/sound.gd")
const Arcade=preload("res://scripts/arcade.gd")
const StrikeFX=preload("res://scripts/combat_fx.gd")
var strike_fx
var b=Rules.new()
var world=World.new()
var audio=Sound.new()
var arcade=Arcade.new()
var roster=[2,3,5,0]
var elements=[0,1,2,2]
var draft=[]
var draft_e=[]
var board_seed=0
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
var origin
var paths={}
var reach={}
var danger={}
var preview=2
var state="play"
var pressed=Vector2.ZERO
var inspection_at_press=Rules.NONE
var dragging=false
var browsing=false
var hover=Rules.NONE
var threat=false
var ticks=0.0
var result=""
var tip=""
var tip_until=0.0
var banner_started=-10.0
var enemy_banner=false
var banner_font=FontVariation.new()
const BANNER_LENGTH=1.05
const BUTTON_WIDTH=180
var particles=[]
var floaters=[]
var hold_time=0.0
var inspecting=Rules.NONE
const CARD_HEIGHT=128
var inspected_moves={}
var inspected_reach={}
var pointer_down=false
var ignores_release=false
var menu_return="play"
var speed=1.0
var active_path=[]
const WAIT_WINDOW=0.36
var wait_unit=null
var wait_tile=Rules.NONE
var wait_time=-1.0
var drag_unit=null

func _ready():
	banner_font.base_font=font
	banner_font.variation_embolden=.85
	add_child(world)
	add_child(audio)
	add_child(arcade)
	arcade.hide()
	arcade.visibility_changed.connect(queue_redraw)
	arcade.done.connect(finish_arcade)
	arcade.sound.connect(audio.fx)
	arcade.cue.connect(audio.fx)
	arcade.on_beat_start.connect(audio.sync_beat)
	get_window().size_changed.connect(fit_layout,CONNECT_DEFERRED)
	new_game()
	if OS.has_feature("editor") and "--gallery" in OS.get_cmdline_user_args():
		gallery()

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
	var available=height-frame.y-frame.z-150.0-CARD_HEIGHT
	card_top=clampf((available-100.0*Rules.ROWS)*.5,10.0,24.0)
	tile_size=minf(100.0,(available-card_top)/Rules.ROWS)
	var board_center=frame.y+card_top+CARD_HEIGHT+Rules.ROWS*tile_size*.5
	world.camera.size=height/tile_size
	world.camera.position=Vector3(3,0,(Rules.ROWS-1)*.5*World.Z)+world.camera.basis.z*20.0+world.camera.basis.y*(board_center-height*.5)/tile_size
	var arcade_scale=minf(1.0,(height-frame.y-frame.z)/1400.0)
	arcade.scale=Vector2.ONE*arcade_scale
	arcade.position=Vector2((720-720*arcade_scale)*.5,(height-frame.y-frame.z-1400*arcade_scale)*.5)
	arcade.bleed=Vector2(arcade.position.y+frame.y,arcade.position.y+frame.z)/arcade_scale
	queue_redraw()

func new_game():
	history.clear()
	undo_steps.clear()
	result=""
	pointer_down=false
	dragging=false
	browsing=false
	drag_unit=null
	b.setup(board_seed,roster,elements)
	fit_layout()
	world.build(b)
	state="play"
	ticks=0
	particles.clear()
	floaters.clear()
	tip=""
	inspecting=Rules.NONE
	threat=false
	select(b.units[0])
	announce_turn(false)

func select(u):
	inspecting=Rules.NONE
	if actor!=u and ticks>.1 and not u.foe:
		world.character(u).acknowledge()
	wait_unit=null
	actor=u
	origin=u.p
	target=null
	preview=2
	threat=false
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
		mark_range(reach,p,actor.k)
	if threat:
		for foe in b.living(true):
			if foe.k==5:
				continue
			for p in b.paths(foe):
				mark_range(danger,p,foe.k)
	# Inspection never grants control of an enemy or changes the planned route.
	inspected_moves.clear()
	inspected_reach.clear()
	var viewed=b.at(inspecting) if inspecting!=Rules.NONE else null
	if viewed and (viewed.foe or (browsing and viewed!=actor and not viewed.spent)):
		inspected_moves=b.paths(viewed)
		for p in inspected_moves: mark_range(inspected_reach,p,viewed.k)
		world.ranges(inspected_moves,inspected_reach,viewed.k==5)
	else:
		world.ranges(moves,reach,actor and actor.k==5,danger)
	world.sync()
	queue_redraw()

func mark_range(cells,p,k):
	for x in range(-Rules.MAX[k],Rules.MAX[k]+1):
		for y in range(-Rules.MAX[k],Rules.MAX[k]+1):
			var q=p+Vector2i(x,y)
			if b.inside(q) and b.in_range(k,p,q):
				cells[q]=true

func center(p):
	return Vector2(360+(p.x-3)*tile_size,CARD_HEIGHT+card_top+(p.y+.5)*tile_size)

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
		units.append([origin if not live and u==actor else u.p,u.hp,u.spent])
	var step={"units":units,"round":b.round_no,"selected":b.units.find(actor),"rng":b.rng.state}
	if live:
		step.merge({"state":state,"result":result,"origin":origin,"paths":paths.duplicate(),
			"target":b.units.find(target),"preview":preview,"threat":threat})
	return step

func has_draft():
	return threat or target!=null or (actor!=null and actor.p!=origin)

func can_undo():
	return not history.is_empty() or has_draft()

func open_undo():
	if not can_undo(): return
	tip=""
	clear_inspection()
	# Keep history intact until dismissal, including an unconfirmed approach.
	undo_steps=history.duplicate()
	if state=="play" and has_draft(): undo_steps.append(snapshot())
	undo_steps.append(snapshot(true))
	undo_index=undo_steps.size()-1
	audio.fx("select")

func show_step(index):
	if index==undo_index: return
	banner_started=-10.0
	undo_index=index
	var step=undo_steps[index]
	state=step.get("state","play")
	result=step.get("result","")
	tip=""
	particles.clear()
	floaters.clear()
	inspecting=Rules.NONE
	active_path.clear()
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
		world.character(u).rest(0)
	actor=b.units[step.selected] if step.selected>=0 else null
	origin=step.get("origin",actor.p if actor else Rules.NONE)
	target=b.units[step.target] if step.get("target",-1)>=0 else null
	threat=step.get("threat",false)
	preview=step.get("preview",2)
	paths=step.paths.duplicate() if step.has("paths") else (b.paths(actor) if actor and not actor.spent else {})
	refresh()
	if state=="over":
		world.ranges({},{})
		for survivor in b.living(result=="Defeat"):
			world.character(survivor).play("Cheering")
	audio.fx("step")

func undo_destination(row,direction):
	var last=undo_steps.size()-1
	var i=clampi(undo_index+direction,0,last)
	if row==0:
		if direction<0:
			while i>0 and undo_steps[i-1].round==undo_steps[i].round: i-=1
		else:
			while i<last and undo_steps[i].round==undo_steps[undo_index].round: i+=1
	return i

func undo_input(pos):
	if not undo_panel().has_point(pos):
		history.resize(mini(undo_index,history.size()))
		undo_steps.clear()
		return
	var local=pos-undo_panel().position
	if local.x<100 or local.x>=200:
		show_step(undo_destination(int(local.y/100),-1 if local.x<100 else 1))

# Escape or a tap outside the range only closes the current preview.
func cancel_preview():
	wait_unit=null
	clear_inspection()
	if threat:
		threat=false
	elif target:
		target=null
	elif actor and actor.p!=origin:
		actor.p=origin
	elif actor:
		actor=null
		paths.clear()
	refresh()

func announce_turn(enemy):
	enemy_banner=enemy
	banner_started=ticks
	queue_redraw()

func notify_player(message):
	tip=message
	tip_until=ticks+1.5

func best_attack(v):
	if not actor or actor.spent or not b.can_target(actor,v):
		return Rules.NONE
	if b.in_range(actor.k,actor.p,v.p):
		return actor.p
	var best=Rules.NONE
	var lowest=INF
	for p in paths:
		if not b.in_range(actor.k,p,v.p):
			continue
		# Prefer avoiding a counter, then cheap routes and defensive cover.
		var counter=actor.k!=5 and v.k!=5 and b.in_range(v.k,v.p,p)
		var cover=0 if actor.k==2 else Rules.DEF[b.tiles[p]]
		var cost=0
		for step in paths[p].slice(1):
			cost+=b.cost(actor.k,b.tiles[step])
		var rank=int(counter)*1000+cost*10-cover
		if rank<lowest:
			lowest=rank
			best=p
	return best

# Replan within the original movement allowance. Retrace only the part of an
# uncommitted route that diverges from the new path.
func route_to(p):
	var old_path=paths[actor.p]
	var next_path=paths[p]
	var common=0
	while common<mini(old_path.size(),next_path.size()) and old_path[common]==next_path[common]:
		common+=1
	var route=old_path.slice(common-1)
	route.reverse()
	return route+next_path.slice(common)

func tile_tap(p,from_drag=false):
	if not b.inside(p):
		return
	var v=b.at(p)
	var viewing_enemy=not inspected_moves.is_empty()
	clear_inspection()
	if threat:
		threat=false
		refresh()
	var destination=best_attack(v)
	if viewing_enemy and v and v.foe and destination!=Rules.NONE:
		inspect_tile(p)
		return
	if target and v==target and not from_drag:
		commit()
		return
	if destination!=Rules.NONE:
		target=null
		if destination!=actor.p:
			await walk(actor,route_to(destination))
		target=v
		preview=2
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
	if actor and paths.has(p) and not viewing_enemy:
		target=null
		await walk(actor,route_to(p))
		refresh()
		return
	if not v or v.foe:
		cancel_preview()
	else:
		target=null
	inspect_tile(p)

func wait_for(seconds):
	await get_tree().create_timer(seconds/speed).timeout

func walk(u,route):
	var old=state
	state="moving"
	active_path=route
	var body=world.actors[b.units.find(u)][0]
	var model=world.character(u)
	model.move()
	for j in range(1,route.size()):
		model.face(route[j]-u.p)
		var dest=world.point(route[j])
		var t=create_tween()
		t.tween_property(body,"position",dest,0.114/speed).set_trans(Tween.TRANS_SINE)
		audio.fx("step",0.92+0.07*j)
		await t.finished
		u.p=route[j]
	model.rest()
	active_path=[]
	state=old

func commit():
	wait_unit=null
	if state!="play" or not actor or actor.spent or inspected_moves:
		return
	remember_action()
	if target:
		state="arcade"
		audio.fx("go")
		audio.arcade=true
		arcade.start(actor,target,false,true)
		return
	actor.spent=true
	world.character(actor).acknowledge(true)
	audio.fx("select")
	after_action()

func burst(p,col,count=16):
	for i in count:
		var vel=Vector2.RIGHT.rotated(randf()*TAU)*randf_range(60,260)
		particles.append([center(p),vel,0.48,col])

func popup(p,s,grade):
	var point=center(p)+Vector2(0,-48 if p.y>0 else 24)
	point.x=clampf(point.x,69,651)
	floaters.append([point,str(s),RESULT_COLORS[grade],.87,grade])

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

func resolve(u,v,grade,from_arcade=false):
	var outcome=b.forecast(u,v,grade)
	world.ranges({},{})
	await perform_strike(u,v,grade,outcome[0],from_arcade)
	if outcome[1]:
		await perform_strike(v,u,2,outcome[1])
	u.spent=true
	world.sync()

func perform_strike(u,v,grade,amount,from_arcade=false):
	var source=world.character(u)
	var victim=world.character(v)
	var body=source.get_parent()
	var struck=victim.get_parent()
	var start=body.position
	var home=struck.position
	var heal=u.k==5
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
	strike_fx=StrikeFX.new(center(u.p),center(v.p),u,grade)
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
		audio.fx(["slice","hoof","wing","release","crystal","heartbeat"][u.k],1.12 if crit else 1.0)
	var rush=create_tween().set_parallel()
	rush.tween_property(strike_fx,"phase",2.0,travel)
	var advance=[.42,.56,.50,.05,.09,.04][u.k]
	rush.tween_property(body,"position",start+direction*advance,travel).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if not amount:
		rush.tween_property(struck,"position",home+Vector3(-axis.y,0,axis.x)*.3,travel)
	await rush.finished
	b.apply_hit(v,amount,heal)
	victim.react(amount,heal,lethal,crit,recover)
	audio.fx("miss" if not amount else ("crit" if crit or heal else "hit"),[.91,1.04,1.19][u.e])
	if amount:
		burst(v.p,ELEMENT[u.e],21 if crit else 10)
	popup(v.p,("+" if heal else "−")+str(amount) if amount else "Miss",grade if amount else 0)
	var recoil=create_tween().set_parallel()
	recoil.tween_property(strike_fx,"phase",3.0,recover)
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
	var enemies=b.living(true).any(func(u): return u.k!=5)
	var allies=b.living(false).any(func(u): return u.k!=5)
	if enemies and allies:
		return false
	result="Victory" if allies else "Defeat"
	state="over"
	for survivor in b.living(not allies):
		world.character(survivor).play("Cheering")
	world.ranges({},{})
	audio.fx("win" if result=="Victory" else "lose")
	return true

func after_action():
	target=null
	actor=null
	paths={}
	if end_check():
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
	for ally in b.living(false): ally.spent=false
	world.sync()
	threat=false
	target=null
	actor=null
	paths.clear()
	world.ranges({},{})
	for foe in b.living(true):
		var enemy=world.character(foe)
		enemy.play("Skeletons_Taunt",.55/speed)
		enemy.player.queue("Skeletons_Idle")
	announce_turn(true)
	await wait_for(.58)
	for u in b.living(true):
		if u.hp<=0:
			continue
		actor=u
		var choice=b.ai(u)
		await walk(u,choice[0])
		if choice[1]:
			target=choice[1]
			preview=2
			await wait_for(.28)
			await resolve(u,target,2)
			target=null
		u.spent=true
		world.sync()
		if end_check():
			return
		await wait_for(.18)
	for u in b.units:
		u.spent=false
	b.round_no+=1
	state="play"
	announce_turn(false)
	select(b.living(false)[0])

func open_menu():
	menu_return=state
	state="menu"
	draft=roster.duplicate()
	draft_e=elements.duplicate()
	audio.fx("select")

const PRACTICE_BUTTON=Rect2(330,349,204,74)

func practice_card(k):
	return Rect2(95+(k%2)*273,448+floori(k/2.0)*202,257,184)

func practice_element(k):
	var slot=draft.find(k)
	return draft_e[slot] if slot>=0 else k%3

func practice_input(pos):
	for k in 6:
		if practice_card(k).has_point(pos):
			# Practice never borrows a live unit, even when the draft matches.
			var trainee=b.make_unit(k,practice_element(k),Vector2i.ZERO,false)
			var partner=b.make_unit(0,2,Vector2i.UP,k!=5)
			if k==5: partner.hp=5
			state="arcade"
			audio.arcade=true
			audio.fx("go")
			arcade.start(trainee,partner,true)
			return
	if pos.y<430 or not Rect2(55,320,610,790).has_point(pos):
		state="menu"
		audio.fx("select")

func battle_button(i):
	return Rect2(98+178*i,964,168,95)

func menu_input(pos):
	if PRACTICE_BUTTON.has_point(pos):
		state="practice"
		audio.fx("select")
		return
	if pos.y<320 or pos.y>1110 or pos.x<55 or pos.x>665 or (pos.y<430 and pos.x>540):
		state=menu_return
		return
	for i in 4:
		if absf(pos.y-(492+102*i))<49:
			if pos.x>489:
				draft_e[i]=(draft_e[i]+1)%3
			else:
				draft[i]=(draft[i]+(5 if pos.x<240 else 1))%6
			audio.fx("step")
			return
	if pos.y>854 and pos.y<945:
		if pos.x<360:
			audio.music_on=not audio.music_on
		else:
			audio.sound_on=not audio.sound_on
		audio.fx("select")
	for i in 3:
		if not battle_button(i).has_point(pos): continue
		if i==0 and board_seed==0: return
		if draft.count(5)==4:
			notify_player("Choose an attacker")
			return
		roster=draft.duplicate()
		elements=draft_e.duplicate()
		board_seed+=i-1
		audio.fx("go")
		new_game()
		return

func tap(pos):
	if undo_steps:
		undo_input(pos)
		return
	var prior=wait_unit
	wait_unit=null
	if state=="over":
		if undo_rect().has_point(pos):
			open_undo()
		elif absf(pos.y-807)<58:
			open_menu()
		elif absf(pos.y-687)<51:
			board_seed+=1
			new_game()
		return
	if state=="practice":
		practice_input(pos)
		return
	if state=="menu":
		menu_input(pos)
		return
	if state=="confirm":
		state="play"
		if pos.y>696 and pos.y<799 and pos.x>=365 and pos.x<602:
			remember_action()
			if actor:
				actor.p=origin
			world.sync()
			enemy_turn()
		return
	if state!="play":
		return
	tip=""
	if pos.y<card_top+CARD_HEIGHT:
		if inspecting!=Rules.NONE: return
		if target and pos.y>=card_top+63:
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
				clear_inspection()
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
			threat=false
			commit()
			return
		wait_unit=actor
		wait_tile=p
		wait_time=ticks
	tile_tap(p,dragging)

func _input(event):
	if event is InputEventMouse: event=make_input_local(event)
	if undo_steps:
		if event.is_action_pressed("ui_cancel"):
			show_step(undo_steps.size()-1)
			undo_steps.clear()
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			undo_input(event.position)
		return
	if state=="arcade":
		return
	if event.is_action_pressed("ui_cancel"):
		if state=="play":
			if inspecting!=Rules.NONE: clear_inspection()
			else: cancel_preview()
		elif state=="practice":
			state="menu"
		elif state=="menu":
			state=menu_return
		elif state=="confirm":
			state="play"
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed=event.position
			browsing=false
			drag_unit=null
			pointer_down=true
			ignores_release=state not in ["play","confirm","menu","practice","over"]
			hold_time=0.0
			if state=="play":
				var p=cell(pressed)
				var u=b.at(p)
				inspection_at_press=inspecting
				if u and not u.foe and not u.spent:
					drag_unit=u
					if u!=actor and best_attack(u)==Rules.NONE:
						if actor: actor.p=origin
						select(u)
				elif b.inside(p):
					inspect_tile(p)
		else:
			if not pointer_down:
				return
			pointer_down=false
			if browsing:
				finish_browse(cell(event.position))
			elif hold_time<0:
				clear_inspection()
				wait_unit=null
			elif dragging and not b.inside(cell(event.position)):
				wait_unit=null
			elif not ignores_release:
				# A tap still resolves against the selection that preceded the press preview.
				if state=="play" and drag_unit==null and b.inside(cell(pressed)):
					inspect_tile(inspection_at_press)
				tap(event.position)
			dragging=false
			browsing=false
			drag_unit=null
			hover=Rules.NONE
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
		hover=cell(event.position)
		if browsing and b.inside(hover): inspect_tile(hover)

func _process(dt):
	ticks+=dt
	var tempo=arcade.healer_tempo() if state=="arcade" and arcade.k==5 and arcade.started else 1.0
	if not is_equal_approx(audio.tracks[1].pitch_scale,tempo): audio.tracks[1].pitch_scale=tempo
	if state=="arcade":
		if arcade.entering:
			world.idle(ticks,actor)
			# Fade the forecast and buttons before the minigame HUD appears.
			self_modulate.a=1.0-smoothstep(.05,.62,arcade.entry_time/arcade.ENTRY_TIME)
		return
	self_modulate.a=1.0
	if state=="play" and pointer_down and not dragging and hold_time>=0 and b.inside(cell(pressed)):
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
	queue_redraw()

func bracket(p,c):
	var o=center(p)
	var radius=tile_size*(.45+.04*sin(ticks*TAU*.85))
	for x in [-1,1]:
		for y in [-1,1]:
			var v=o+Vector2(x,y)*radius
			var pts=[v-Vector2(x*19,0),v,v-Vector2(0,y*19)]
			stroke(pts,Color("564f564d"),10)
			stroke(pts,c,6)

func hp_bar(x,y,w,u,after=-1):
	box(x,y,w,11,Color("d4e1da"),6)
	if after<0:
		after=u.hp
	box(x,y,w*maxi(u.hp,after)/u.s[0],11,CORAL if after<u.hp else SUN,6)
	box(x,y,w*mini(u.hp,after)/u.s[0],11,MINT,6)

func stats(u):
	avatar(u.k,u.e,79,card_top+64,1.06,u.foe)
	icon(str(u.e),186,card_top+30,.79,ELEMENT[u.e])
	text_at(Rules.CLASSES[u.k],214,card_top+30,32,INK,1)
	text_at(str(u.hp)+" / "+str(u.s[0])+" HP",686,card_top+30,25,INK,-1)
	hp_bar(167,card_top+54,518,u)
	var magical=u.k in [4,5]
	var icons=["magic" if magical else "sword","shield","ward","terrain_def","skill"]
	var values=[str(u.s[2 if magical else 1]),str(u.s[3]),str(u.s[4]),"+"+str(b.terrain_defense(u)),str(u.s[5])]
	for i in icons.size():
		var x=186+109*i
		icon(icons[i],x,card_top+94,.77,DIM)
		text_at(values[i],x+28,card_top+94,26,INK,1)

func forecast():
	var f=b.forecast(actor,target,preview)
	avatar(actor.k,actor.e,60,card_top+63,.84,actor.foe)
	avatar(target.k,target.e,660,card_top+63,.84,target.foe)
	var a=maxi(0,actor.hp-f[1])
	var t=clampi(target.hp+(1 if actor.k==5 else -1)*f[0],0,target.s[0])
	text_at(str(actor.hp)+" → "+str(a),232,card_top+26,30)
	text_at(str(target.hp)+" → "+str(t),488,card_top+26,30)
	icon("heal" if actor.k==5 else "fight",360,card_top+25,.77,MINT if actor.k==5 else CORAL)
	hp_bar(126,card_top+47,208,actor,a)
	hp_bar(386,card_top+47,208,target,t)
	for i in 4:
		var x=172+125*i
		var on=i==preview
		if on:
			box(x-57,card_top+68,114,54,INK,16)
		var c=MILK if on else DIM
		icon(["miss","shield","heal" if actor.k==5 else "sword","star"][i],x-21,card_top+94,.62,c)
		text_at(b.power(actor,target,i),x+14,card_top+94,23,c)

func terrain_card(tile):
	terrain_portrait(tile,79,card_top+64)
	text_at(Rules.TERRAIN[tile],166,card_top+30,34,INK,1)
	icon("terrain_def",565,card_top+30,.81,DIM)
	text_at("+"+str(Rules.DEF[tile]),624,card_top+30,27,INK)
	box(166,card_top+53,518,3,Color("d8dfcf"),2)
	for i in 3:
		var x=166+177*i
		var cost=b.cost([0,1,2][i],tile)
		box(x,card_top+68,160,48,Color("e8edde"),16)
		icon(MOVE_ICONS[i],x+45,card_top+91,.81,DIM)
		text_at(str(cost) if cost<999 else "×",x+104,card_top+91,28)

func hud():
	box(0,-position.y,720,card_top+CARD_HEIGHT+position.y,MILK)
	box(0,card_top+CARD_HEIGHT-4,720,4,Color("1f38482a"))
	if inspecting!=Rules.NONE:
		var u=b.at(inspecting)
		if u:
			stats(u)
		else:
			terrain_card(b.tiles[inspecting])
	elif actor and target and not strike_fx and state not in ["resolve","over"]:
		forecast()
	elif actor:
		stats(actor)
	else:
		text_at("Turn "+str(b.round_no),360,card_top+64,34)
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
			box(x-49,1277+bottom_extra,98,86,INK if not target else (MINT if actor.k==5 else CORAL),27)
			col=MILK
		icon(["undo","eye","check" if action else "next","menu"][i],x,1320+bottom_extra,1.16,col)

func draw_menu():
	box(0,-position.y,720,1400+bottom_extra+position.y+safe_bottom,Color("112d44ad"))
	box(55,320,610,790,MILK,43)
	if state=="practice":
		icon("back",126,385,1.14,INK)
		text_at("Practice",192,385,40,INK,1)
		for k in 6:
			var card=practice_card(k)
			var c=card.get_center()
			box(card.position.x,card.position.y,card.size.x,card.size.y,Color("e4eee8"),24)
			avatar(k,practice_element(k),c.x,c.y-23,.94)
			text_at(Rules.CLASSES[k],c.x,c.y+51,27)
		return
	text_at("Squad",107,386,40,INK,1)
	box(330,349,204,74,Color("d2f1e3"),22)
	shape([Vector2(354,371),Vector2(354,401),Vector2(377,386)],INK)
	text_at("Practice",448,386,26,INK)
	icon("close",598,384,1,DIM)
	for i in 4:
		var y=492+i*102
		avatar(draft[i],draft_e[i],146,y,.76)
		text_at("‹",227,y-3,38,DIM)
		text_at(Rules.CLASSES[draft[i]],352,y,29)
		text_at("›",475,y-3,38,DIM)
		box(517,y-38,87,76,ELEMENT[draft_e[i]].lightened(.75),19)
		icon(str(draft_e[i]),560,y,1.05,ELEMENT[draft_e[i]])
	for j in 2:
		var enabled=audio.music_on if j==0 else audio.sound_on
		var x=107+263*j
		box(x,858,242,79,Color("e2eadf"),20)
		text_at("Music" if j==0 else "Effects",x+23,896,25,INK,1)
		box(x+142,876,77,42,MINT if enabled else DIM,23)
		disk(x+(198 if enabled else 163),897,16,MILK)
	for i in 3:
		var button=battle_button(i)
		var muted=i==0 and board_seed==0
		box(button.position.x,button.position.y,button.size.x,button.size.y,Color("e4ebe4") if muted else (MINT if i==2 else INK),23)
		var p=button.get_center()
		text_at(["Previous","Replay","Next"][i],p.x,p.y,26,Color("879c9e") if muted else (INK if i==2 else MILK))

func range_edges(cells,color):
	for p in cells:
		for dir in Rules.DIR:
			if cells.has(p+dir):
				continue
			var edge=center(p)+Vector2(dir)*tile_size*.48
			var side=Vector2(dir).orthogonal()*tile_size*.49
			draw_line(edge-side,edge+side,color,3.5,true)

func draw_ranges():
	var unit=b.at(inspecting) if inspected_moves else actor
	var support=unit and unit.k==5
	var moves=inspected_moves if inspected_moves else paths
	var attacks=inspected_reach if inspected_moves else reach
	var outer=attacks.duplicate()
	for p in moves:
		outer[p]=true
		if not b.at(p):
			draw_circle(center(p),5,Color("effffae0"))
	for p in attacks:
		if moves.has(p):
			continue
		var r=center(p)+Vector2(-.39,.35)*tile_size
		for i in 3:
			var start=r+Vector2(i*9,0)
			draw_line(start,start+Vector2(10,-10),Color("ffffcfda"),3,true)
	range_edges(outer,Color("28d69f") if support else Color("f25554"))
	range_edges(moves,Color("278ce6"))
	if threat and not inspected_moves:
		range_edges(danger,Color("93376c"))

func _draw():
	if state=="arcade" and not arcade.entering:
		return
	if arcade.entering or state in ["play","confirm"] or (state=="moving" and actor and not actor.foe) or (state in ["menu","practice"] and menu_return=="play"):
		draw_ranges()
	if state=="play" or arcade.entering:
		if actor and inspecting==Rules.NONE:
			bracket(actor.p,MILK)
		if dragging and not browsing and actor and b.inside(hover):
			var dest=best_attack(b.at(hover))
			if dest==Rules.NONE and paths.has(hover):
				dest=hover
			var pts=[]
			if dest!=Rules.NONE:
				for p in route_to(dest):
					pts.append(center(p))
			if pts.size()>1:
				# Keep the first segment clear of the selected unit's face.
				pts[0]=pts[0].move_toward(pts[1],42)
				var heading=pts[-2].direction_to(pts[-1])
				stroke(pts,INK,13)
				stroke(pts,MILK,7)
				var tip_pos=pts[-1]+heading*10
				shape([tip_pos,tip_pos-heading*26+heading.orthogonal()*16,tip_pos-heading*26-heading.orthogonal()*16],INK)
				shape([tip_pos-heading*5,tip_pos-heading*22+heading.orthogonal()*10,tip_pos-heading*22-heading.orthogonal()*10],MILK)
			if dest!=Rules.NONE:
				bracket(dest,MILK)
	if state=="enemy" and actor:
		bracket(actor.p,CORAL)
	if state=="play" and target and inspecting==Rules.NONE and not dragging:
		bracket(target.p,MINT if actor.k==5 else SUN)
		var m=center(target.p)
		var d=(center(actor.p)-m).normalized()
		var a=m+d*54
		shape([a-d*9,a+d*9+d.orthogonal()*13,a+d*9-d.orthogonal()*13],MILK)
	if inspecting!=Rules.NONE:
		bracket(inspecting,MILK)
	for u in b.units:
		if u.hp<=0:
			continue
		var pos=center(u.p)
		if state=="moving" and u==actor:
			pos=world.camera.unproject_position(world.actors[b.units.find(u)][0].position)
			pos=to_local(pos)-Vector2(0,tile_size*World.FOOT_Y)
		var x=pos.x
		var y=pos.y+.35*tile_size
		box(x-33,y-4,66,11,INK,6)
		box(x-30,y-1,60.0*u.hp/u.s[0],5,CORAL if u.foe else MINT,3)
		disk(x-32,y-6,16,INK)
		disk(x-32,y-6,14,ELEMENT[u.e])
		icon(CLASS_ICONS[u.k],x-32,y-6,.57,MILK)
		if u.spent:
			disk(x+25,y-17,13,INK)
			icon("check",x+25,y-17,.47,MILK)
		if u.foe:
			shape([Vector2(x-10,y+9),Vector2(x+10,y+9),Vector2(x,y+16)],Color("a13b43"))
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
			var width=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x+29
			box(a[0].x-width*.5,a[0].y-65,width,36,INK,18)
			text_at(label,a[0].x,a[0].y-47,24,a[2])
	hud()
	if state in ["play","enemy","moving","resolve"] and not undo_steps: draw_turn_banner()
	if state in ["menu","practice"]:
		draw_menu()
	if state=="confirm" or state=="over":
		box(0,-position.y,720,1400+bottom_extra+position.y+safe_bottom,Color("102f45a8"))
		box(82,514,556,383,MILK,39)
		if state=="confirm":
			text_at("End turn?",360,610,39)
			for j in 2:
				box(120+245*j,695,230,95,INK if j else Color("e2eadf"),24)
				icon("check" if j else "close",235+j*245,743,1.1,MILK if j else INK)
		else:
			text_at(result,360,574,44)
			for j in 2:
				box(138,642+j*120,444,90,INK if not j else Color("e2eadf"),25)
				text_at("New battle" if not j else "Squad",360,687+120*j,30,MILK if not j else INK)
	if state=="over" and history:
		disk(BUTTON_WIDTH*.5,1320+bottom_extra,47,MILK)
		icon("undo",BUTTON_WIDTH*.5,1320+bottom_extra,1.16,INK)
	if tip and ticks<tip_until:
		box(175,1155+bottom_extra,370,68,NAVY,25)
		text_at(tip,360,1188+bottom_extra,25,MILK)

	if undo_steps: draw_undo()

func draw_turn_streaks(y,elapsed,accent,dark,alpha):
	box(0,y-36,720,72,Color(dark,alpha*.60))
	for lane in 8:
		var seed=lane*7
		var length=60.0+(seed%5)*19
		var spacing=171.0+(seed%3)*26
		var speed_px=470.0+(seed%4)*117
		var phase=fposmod(elapsed*speed_px+seed*39.0,spacing)
		var height=y-30+lane*8.5
		var half_width=1.6+(seed%3)*.95
		var color=accent.lerp(MILK,.22+.18*(seed%3))
		var tail=Color(color,0)
		var head=Color(color,alpha*(.72+.11*(seed%3)))
		for copy in ceili((720.0+length)/spacing):
			var x=phase+copy*spacing
			var points=PackedVector2Array([
				Vector2(x-length,height),Vector2(x-6,height-half_width),
				Vector2(x,height),Vector2(x-6,height+half_width)])
			draw_polygon(points,PackedColorArray([tail,head,head,head]))

func draw_turn_banner():
	var age=(ticks-banner_started)/BANNER_LENGTH
	if age<0 or age>=1: return
	var arrive=smoothstep(0.0,.22,age)
	var leave=smoothstep(.68,1.0,age)
	var alpha=arrive*(1.0-leave)
	if alpha<.001: return
	var y=(1400.0+bottom_extra+safe_bottom)*.5
	var accent=Color("ff705e") if enemy_banner else Color("64bdff")
	var dark=Color("832c40") if enemy_banner else Color("204879")
	var line=Color(accent,alpha)
	draw_turn_streaks(y,ticks-banner_started,accent,dark,alpha)
	var x=360-130*(1.0-arrive)+180*leave
	var c=Vector2(x,y)
	shape([c+Vector2(-164,-42),c+Vector2(195,-42),c+Vector2(164,42),c+Vector2(-195,42)],Color(dark,alpha*.97))
	draw_line(c+Vector2(-164,-42),c+Vector2(195,-42),line,4,true)
	draw_line(c+Vector2(-195,42),c+Vector2(164,42),line,4,true)
	draw_string(banner_font,c+Vector2(-170,17),"Enemy Turn" if enemy_banner else "Player Turn",HORIZONTAL_ALIGNMENT_CENTER,340,48,Color(MILK,alpha))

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
	if folder.is_empty(): folder=ProjectSettings.globalize_path("res://screenshots")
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
			arcade.vy=-240
		await snap("motion"+str(i))
		arcade.hide()
	state="play"
	await snap("return")
	get_tree().quit()
