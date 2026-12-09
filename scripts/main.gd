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
const UNDO_HOLD=.55
const UNDO_RECT=Rect2(0,1250,144,150)
var actor
var target
var origin
var paths={}
var reach={}
var danger={}
var preview=2
var state="play"
var pressed=Vector2.ZERO
var dragging=false
var hover=Rules.NONE
var threat=false
var ticks=0.0
var result=""
var tip=""
var tip_until=0.0
var particles=[]
var floaters=[]
var hold_time=0.0
var inspecting=Rules.NONE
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
	add_child(world)
	add_child(audio)
	add_child(arcade)
	arcade.hide()
	arcade.visibility_changed.connect(queue_redraw)
	arcade.done.connect(finish_arcade)
	arcade.sound.connect(audio.fx)
	arcade.cue.connect(audio.fx)
	arcade.on_beat_start.connect(audio.sync_beat)
	new_game()
	if OS.has_feature("editor") and "--gallery" in OS.get_cmdline_user_args():
		gallery()

func new_game():
	history.clear()
	result=""
	pointer_down=false
	dragging=false
	drag_unit=null
	b.setup(board_seed,roster,elements)
	world.build(b)
	state="play"
	ticks=0
	particles.clear()
	floaters.clear()
	tip=""
	inspecting=Rules.NONE
	threat=false
	select(b.units[0])

func select(u):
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
	return Vector2(60+100*p.x,200+100*p.y)

func cell(pos):
	if pos.x<10 or pos.x>=710 or pos.y<150 or pos.y>=1250:
		return Rules.NONE
	return Vector2i(floori((pos.x-10)/100),floori((pos.y-150)/100))

# One entry per confirmed player action. A counter and the following enemy
# phase belong to the action that triggered them, never to separate AI steps.
func remember_action():
	var units=[]
	for u in b.units:
		units.append([origin if u==actor else u.p,u.hp,u.spent])
	history.append({"units":units,"round":b.round_no,"selected":b.units.find(actor),"rng":b.rng.state})

func rewind(whole_turn=false):
	if history.is_empty(): return
	var snapshot=history.pop_back()
	if whole_turn:
		while history and history.back().round==snapshot.round:
			snapshot=history.pop_back()
	state="play"
	result=""
	tip=""
	particles.clear()
	floaters.clear()
	inspecting=Rules.NONE
	active_path.clear()
	dragging=false
	pointer_down=false
	drag_unit=null
	hover=Rules.NONE
	b.round_no=snapshot.round
	b.rng.state=snapshot.rng
	for i in b.units.size():
		var u=b.units[i]
		var saved=snapshot.units[i]
		u.p=saved[0]
		u.hp=saved[1]
		u.spent=saved[2]
		world.character(u).rest(0)
	var selected=b.units[snapshot.selected] if snapshot.selected>=0 else b.living(false)[0]
	select(selected)
	audio.fx("step")
	if whole_turn: notify_player("Turn "+str(b.round_no))

func can_undo():
	return not history.is_empty() or threat or target!=null or (actor!=null and actor.p!=origin)

func undo(whole_turn=false):
	if state not in ["play","over"]: return
	if state=="over":
		rewind(whole_turn)
	elif whole_turn and history and (history.back().round==b.round_no or not (actor and actor.p!=origin)):
		rewind(true)
	elif threat or target or (actor and actor.p!=origin) or not history:
		cancel_preview()
	else:
		rewind()

# Escape or a tap outside the range only closes the current preview.
func cancel_preview():
	wait_unit=null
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
	if threat:
		threat=false
		refresh()
	if target and v==target and not from_drag:
		commit()
		return
	var destination=best_attack(v)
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
	if actor and paths.has(p):
		target=null
		await walk(actor,route_to(p))
		refresh()
		return
	if v:
		inspecting=p
		hold_time=-1
		notify_player(Rules.ELEMENTS[v.e]+"  ·  "+Rules.CLASSES[v.k])
	else:
		cancel_preview()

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
	if state!="play" or not actor or actor.spent:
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

func popup(p,s,col,critical):
	var point=center(p)+Vector2(0,-48 if p.y>0 else 24)
	floaters.append([point,str(s),col,.79,critical])

func finish_arcade(grade):
	if arcade.practice:
		arcade.hide()
		arcade.practice=false
		audio.arcade=false
		state="practice"
		pointer_down=false
		return
	state="resolve"
	arcade.return_to_map((center(actor.p)+center(target.p))*.5,speed)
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
	popup(v.p,("+" if heal else "−")+str(amount) if amount else "Miss",MINT if heal else (SUN if crit else MILK),crit)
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
	state="enemy"
	threat=false
	target=null
	actor=null
	paths.clear()
	world.ranges({},{})
	for foe in b.living(true):
		var enemy=world.character(foe)
		enemy.play("Skeletons_Taunt",.55/speed)
		enemy.player.queue("Skeletons_Idle")
	notify_player("Enemy turn")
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
	notify_player("Turn "+str(b.round_no))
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
	var prior=wait_unit
	wait_unit=null
	if state=="over":
		if UNDO_RECT.has_point(pos):
			undo()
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
	inspecting=Rules.NONE
	tip=""
	if pos.y<150:
		if target and pos.y>=64:
			preview=clampi(int((pos.x-110)/125),0,3)
			audio.fx("step",1.0+preview*0.08)
		elif actor:
			inspecting=actor.p
		return
	if pos.y>=1250:
		match int(pos.x/144):
			0:
				if can_undo(): undo()
			1:
				threat=not threat
				refresh()
			2: commit()
			3: state="confirm"
			4: open_menu()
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
	if state=="arcade":
		return
	if event.is_action_pressed("ui_cancel"):
		if state=="play":
			cancel_preview()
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
			drag_unit=null
			pointer_down=true
			ignores_release=state not in ["play","confirm","menu","practice","over"]
			hold_time=0.0
			if state=="play":
				inspecting=Rules.NONE
				var u=b.at(cell(pressed))
				if u and not u.foe and not u.spent:
					drag_unit=u
				if u and not u.foe and not u.spent and u!=actor and best_attack(u)==Rules.NONE:
					if actor:
						actor.p=origin
					select(u)
		else:
			if not pointer_down:
				return
			pointer_down=false
			if hold_time<0:
				inspecting=Rules.NONE
				wait_unit=null
			elif dragging and not b.inside(cell(event.position)):
				wait_unit=null
			elif not ignores_release:
				tap(event.position)
			dragging=false
			drag_unit=null
			hover=Rules.NONE
	elif event is InputEventMouseMotion and pointer_down and UNDO_RECT.has_point(pressed):
		if not UNDO_RECT.has_point(event.position): pointer_down=false
	elif event is InputEventMouseMotion and pointer_down and state=="play" and not ignores_release:
		if event.position.distance_to(pressed)>16 and b.inside(cell(pressed)):
			if not dragging:
				wait_unit=null
				hold_time=0.0
				inspecting=Rules.NONE
				if drag_unit and drag_unit!=actor:
					if actor:
						actor.p=origin
					select(drag_unit)
			dragging=true
			hover=cell(event.position)

func _process(dt):
	ticks+=dt
	if state=="arcade":
		if arcade.entering:
			world.idle(ticks,actor)
			# Fade the forecast and buttons before the minigame HUD appears.
			self_modulate.a=1.0-smoothstep(.05,.62,arcade.entry_time/arcade.ENTRY_TIME)
		return
	self_modulate.a=1.0
	if state in ["play","over"] and pointer_down and not ignores_release and UNDO_RECT.has_point(pressed) and history:
		hold_time+=dt
		if hold_time>=UNDO_HOLD:
			pointer_down=false
			undo(true)
	if state=="play" and pointer_down and not dragging and hold_time>=0 and b.inside(cell(pressed)):
		hold_time+=dt
		if hold_time>0.44:
			inspecting=cell(pressed)
			hold_time=-1
			audio.fx("step")
	world.idle(ticks,actor)
	for a in particles:
		a[0]+=dt*a[1]
		a[1].y+=dt*340
		a[2]-=dt
	for a in floaters:
		a[0].y=maxf(179,a[0].y-dt*76)
		a[3]-=dt
	particles=particles.filter(func(a):return a[2]>0)
	floaters=floaters.filter(func(a):return a[3]>0)
	queue_redraw()

func bracket(p,c):
	var o=center(p)
	for x in [-1,1]:
		for y in [-1,1]:
			var v=o+Vector2(x,y)*45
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
	avatar(u.k,u.e,79,75,1.06,u.foe)
	icon(str(u.e),186,39,.79,ELEMENT[u.e])
	text_at(Rules.CLASSES[u.k],214,38,32,INK,1)
	text_at(str(u.hp)+" / "+str(u.s[0])+" HP",686,40,25,INK,-1)
	hp_bar(167,67,518,u)
	for i in 5:
		var x=186+109*i
		icon(["sword","magic","shield","ward","skill"][i],x,111,.77,DIM)
		text_at(u.s[i+1],x+28,111,26,INK,1)

func forecast():
	var f=b.forecast(actor,target,preview)
	avatar(actor.k,actor.e,60,74,.84,actor.foe)
	avatar(target.k,target.e,660,74,.84,target.foe)
	var a=maxi(0,actor.hp-f[1])
	var t=clampi(target.hp+(1 if actor.k==5 else -1)*f[0],0,target.s[0])
	text_at(str(actor.hp)+" → "+str(a),232,34,30)
	text_at(str(target.hp)+" → "+str(t),488,34,30)
	icon("heal" if actor.k==5 else "fight",360,33,.77,MINT if actor.k==5 else CORAL)
	hp_bar(126,58,208,actor,a)
	hp_bar(386,58,208,target,t)
	for i in 4:
		var x=172+125*i
		var on=i==preview
		if on:
			box(x-57,82,114,54,INK,16)
		var c=MILK if on else DIM
		icon(["miss","shield","heal" if actor.k==5 else "sword","star"][i],x-21,109,.62,c)
		text_at(b.power(actor,target,i),x+14,108,23,c)

func hud():
	box(0,0,720,150,MILK)
	box(0,146,720,4,Color("1f38482a"))
	if inspecting!=Rules.NONE:
		var u=b.at(inspecting)
		if u:
			stats(u)
		else:
			var k=b.tiles[inspecting]
			text_at(Rules.TERRAIN[k],42,75,35,INK,1)
			icon("shield",366,74,1.0,DIM)
			text_at("+"+str(Rules.DEF[k]),417,74,30)
			var cost=b.cost(actor.k if actor else 0,k)
			text_at("Move "+(str(cost) if cost<999 else "×"),663,74,29,INK,-1)
	elif actor and target and not strike_fx and state not in ["resolve","over"]:
		forecast()
	elif actor:
		stats(actor)
	else:
		text_at("Turn "+str(b.round_no),360,75,34)
	box(0,1250,720,150,MILK)
	box(0,1250,720,4,Color("1f38482a"))
	for i in 5:
		var x=72+144*i
		var enabled=i!=2 or actor!=null
		if i==0: enabled=(state=="play" or arcade.entering) and can_undo()
		var col=INK if enabled else Color("b1c0bf")
		if i==1 and threat:
			box(x-45,1277,90,86,CORAL,25)
			col=MILK
		if i==2 and actor:
			box(x-49,1277,98,86,INK if not target else (MINT if actor.k==5 else CORAL),27)
			col=MILK
		icon(["undo","eye",("heal" if actor and actor.k==5 else "fight") if target else "check","next","menu"][i],x,1320,1.16,col)

func draw_menu():
	box(0,0,720,1400,Color("112d44ad"))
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
			var edge=center(p)+Vector2(dir)*48
			var side=Vector2(dir).orthogonal()*49
			draw_line(edge-side,edge+side,color,3.5,true)

func draw_ranges():
	var support=actor and actor.k==5
	var outer=reach.duplicate()
	for p in paths:
		outer[p]=true
		if not b.at(p):
			draw_circle(center(p),5,Color("effffae0"))
	for p in reach:
		if paths.has(p):
			continue
		var r=center(p)+Vector2(-39,35)
		for i in 3:
			var start=r+Vector2(i*9,0)
			draw_line(start,start+Vector2(10,-10),Color("ffffcfda"),3,true)
	range_edges(outer,Color("28d69f") if support else Color("f25554"))
	range_edges(paths,Color("278ce6"))
	if threat:
		range_edges(danger,Color("93376c"))
		for p in danger:
			var a=center(p)+Vector2(32,-32)
			draw_circle(a,8,Color("8b305e"))
			draw_circle(a,3.5,MILK)

func _draw():
	if state=="arcade" and not arcade.entering:
		return
	if arcade.entering or state in ["play","confirm"] or (state=="moving" and actor and not actor.foe) or (state in ["menu","practice"] and menu_return=="play"):
		draw_ranges()
	if state=="play" or arcade.entering:
		if actor:
			bracket(actor.p,MILK)
			for v in b.units:
				if best_attack(v)!=Rules.NONE:
					bracket(v.p,SUN if actor.k!=5 else MINT)
		if dragging and actor and b.inside(hover):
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
				if dest!=hover:
					bracket(hover,SUN)
	if state=="enemy" and actor:
		bracket(actor.p,CORAL)
	if target and not strike_fx:
		bracket(target.p,SUN)
		var m=center(target.p)
		var d=(center(actor.p)-m).normalized()
		var a=m+d*54
		shape([a-d*9,a+d*9+d.orthogonal()*13,a+d*9-d.orthogonal()*13],MILK)
	if inspecting!=Rules.NONE:
		bracket(inspecting,MILK)
		if b.at(inspecting):
			var tile=b.tiles[inspecting]
			var move=b.cost(b.at(inspecting).k,tile)
			box(122,168,476,67,INK,22)
			text_at(Rules.TERRAIN[tile],154,200,24,MILK,1)
			icon("shield",339,200,.61,MILK)
			text_at("+"+str(0 if b.at(inspecting).k==2 else Rules.DEF[tile]),378,200,24,MILK)
			text_at("Move "+(str(move) if move<999 else "×"),565,200,24,MILK,-1)
	for u in b.units:
		if u.hp<=0:
			continue
		var pos=center(u.p)
		if state=="moving" and u==actor:
			pos=world.camera.unproject_position(world.actors[b.units.find(u)][0].position)
			pos=get_viewport_transform().affine_inverse()*pos-Vector2(0,100*World.FOOT_Y)
		var x=pos.x
		var y=pos.y+35
		box(x-33,y-4,66,11,INK,6)
		box(x-30,y-1,60.0*u.hp/u.s[0],5,CORAL if u.foe else MINT,3)
		disk(x-32,y-6,13,INK)
		disk(x-32,y-6,11,ELEMENT[u.e])
		icon(str(u.e),x-32,y-6,.42,MILK)
		if u.spent:
			disk(x+25,y-17,13,INK)
			icon("check",x+25,y-17,.47,MILK)
		if u.foe:
			shape([Vector2(x-10,y+9),Vector2(x+10,y+9),Vector2(x,y+16)],Color("a13b43"))
	if strike_fx: strike_fx.draw(self)
	for a in particles:
		draw_circle(a[0],a[2]*13,a[3])
	for a in floaters:
		var size=roundi((51 if a[4] else 43)+10*maxf(0,1-absf(a[3]-.69)*10))
		var half=font.get_string_size(a[1],HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*.5
		var xy=a[0]+Vector2(-half,.34*size)
		draw_string_outline(font,xy,a[1],HORIZONTAL_ALIGNMENT_LEFT,-1,size,11,INK)
		draw_string(font,xy,a[1],HORIZONTAL_ALIGNMENT_LEFT,-1,size,a[2])
		if a[4]: icon("star",a[0].x+half+15,a[0].y-12,.54,SUN)
	hud()
	if state in ["menu","practice"]:
		draw_menu()
	if state=="confirm" or state=="over":
		box(0,0,720,1400,Color("102f45a8"))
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
		disk(72,1320,47,MILK)
		icon("undo",72,1320,1.16,INK)
	if pointer_down and UNDO_RECT.has_point(pressed) and history and state in ["play","over"]:
		draw_arc(Vector2(72,1320),42,-PI*.5,TAU*clampf(hold_time/UNDO_HOLD,0,1)-PI*.5,40,MINT,6,true)
	if tip and ticks<tip_until:
		box(175,1155,370,68,NAVY,25)
		text_at(tip,360,1188,25,MILK)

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
	await tile_tap(Vector2i(3,4))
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
