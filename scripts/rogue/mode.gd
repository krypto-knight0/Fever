extends "res://scripts/paint.gd"

# Rogue mode's screens: choosing heroes, the map, and what its nodes hold. The rules are
# run.gd's, and main.gd fights the battles. While `main.state` is "rogue" this has the
# screen to itself. In a Rogue battle it only shows its overlays, with the state at "menu".
const Run=preload("res://scripts/rogue/run.gd")
const Rules=preload("res://scripts/battle.gd")
const Overworld=preload("res://scripts/rogue/overworld.gd")
const Badges=preload("res://scripts/rogue/map_badges.gd")
const GameLog=preload("res://scripts/game_log.gd")
const PANEL=Rect2(45,150,630,1050)
# Heroes need more room to say who they are.
const DRAFT_PANEL=Rect2(45,50,630,1300)
const TOP_BAR=78.0
const BOTTOM_BAR=262.0
const NOWHERE=Vector2i(-1,-1)
const STAT_ICONS=["heart","sword","magic","shield","ward","skill"]
const EVENTS={
	"treasure":["A magpie drops a key at your feet,","and hops off toward an old chest."],
	"boon":["A ring of mushrooms hums a tune","that the whole party knows."],
	"gift":["A sleepy old master offers one lesson,","in exchange for your last biscuit."],
	"battle":["The signpost was painted on.","It's an ambush!"]}
var main
var run
# Whether the board main has is this run's fight.
var fighting=false
# A run saved by an earlier launch, until the player says what to do with it.
var resuming=false
var overworld
var badges=Badges.new()
# The choice and the hero the player has their finger on, and the node on the map.
var picked=-1
var learner=-1
# The two heroes Identity Theft is to swap.
var pair=[]
var chosen=NOWHERE
# "pause" or "sheet", over whatever else is shown.
var overlay=""
var sheet={}
var sheet_list=SheetList.new()
# How far down its skills are scrolled, and how fast a swipe is still moving them.
var sheet_scroll=0.0
var sheet_speed=0.0
# Throwing a run away takes a second tap.
var sure=false
var walking=false
var press_at=Vector2.ZERO
var down=false
var dragging=false
var moved_at=0
var drag_from=0.0
var scroll=0.0
var scroll_goal=0.0
var view_height=1400.0
var awake=0.0

func _init():
	badges.show_behind_parent=true
	add_child(badges)
	add_child(sheet_list)

func showing():
	return main.state=="rogue" or (main.state=="menu" and fighting)

# The screens with no map behind them stand on the title's tiles.
func indoors():
	return resuming or not run or run.stage in ["draft","won","lost"]

func low():
	return main.bottom_extra

func shift():
	return low()*.5

func wake():
	awake=.6
	queue_redraw()

# --- The run's steps ---------------------------------------------------------------
func open():
	main.audio.fx("go")
	main.state="rogue"
	overlay=""
	run=Run.load_saved()
	resuming=run!=null
	if not resuming: new_run()
	wake()

func new_run():
	run=Run.new()
	run.begin()
	GameLog.note("Rogue: a new run")
	resuming=false
	fighting=false
	show_stage()

# Shows whatever the run has come to.
func show_stage():
	GameLog.note("Rogue: map "+str(run.map+1)+", "+run.stage)
	picked=-1
	learner=-1
	pair=[]
	sure=false
	overlay=""
	resuming=false
	chosen=NOWHERE
	if run.stage=="battle":
		main.audio.fx("go")
		main.rogue_battle()
		return
	main.state="rogue"
	if not indoors():
		if not overworld:
			overworld=Overworld.new()
			overworld.kit=main.world.kit
			overworld.sounded.connect(func(id,pitch): if overworld.visible: main.audio.fx(id,pitch))
			overworld.strode.connect(func(k): if overworld.visible: main.audio.stride(k))
			overworld.landed.connect(func():
				walking=false
				wake())
			main.add_child(overworld)
		overworld.build(run)
		var onward=run.ahead(run.at)
		if run.stage=="map" and onward.size()==1: chosen=onward[0]
		badges.renew(run,chosen,overworld)
		scroll_goal=scroll_for(run.at)
		# Straight there for a new map, or when coming back from somewhere else.
		if absf(scroll_goal-scroll)>14 or not overworld.visible or overworld.awaiting: scroll=scroll_goal
		walking=overworld.awaiting
		if overworld.journeying: overworld.journey(run)
		elif walking:
			overworld.aim_at(scroll,view_height,base_height())
			overworld.fly_in(run,view_height)
	wake()

func finish_fight(won):
	fighting=false
	if won: run.win_fight()
	else: run.lose_fight()
	main.audio.fx("coin" if won else "select")
	show_stage()

func travel():
	if walking or chosen not in run.ahead(run.at): return
	walking=true
	var to=chosen
	main.audio.fx("step")
	await overworld.open_road(run,to)
	await overworld.walk(run,to)
	scroll_goal=scroll_for(to)
	walking=false
	run.travel(to)
	main.audio.fx("coin" if run.stage=="treasure" else "select")
	show_stage()

func to_title():
	overlay=""
	fighting=false
	main.state="title"
	main.audio.fx("select")

# --- Overlays ----------------------------------------------------------------------
func open_overlay(id):
	overlay=id
	sure=false
	if fighting: main.state="menu"
	main.audio.fx("select")
	wake()

func show_sheet(unit):
	sheet=unit
	sheet_scroll=0.0
	sheet_speed=0.0
	sheet_list.show_unit(unit)
	if fighting: main.menu_return="play"
	open_overlay("sheet")

func close_overlay():
	overlay=""
	if fighting: main.state=main.menu_return
	main.audio.fx("step")
	wake()

func go_back():
	if walking: return
	if overlay: close_overlay()
	else: to_title()

# --- Layout ------------------------------------------------------------------------
func panel():
	var area=DRAFT_PANEL if run.stage=="draft" else PANEL
	area.position.y+=shift()
	return area

func card(i):
	var tall=254.0 if run.stage=="draft" else 112.0
	return Rect2(75,panel().position.y+158+i*(tall+14),570,tall)

func cards_end():
	return card(run.offer.size()-1).end.y if run.offer else panel().position.y+158

# Where the party stands under the cards.
func member(i):
	var count=maxi(run.party.size(),1)
	return Rect2(360+(i-(count-1)*.5)*138-64,cards_end()+64,128,158)

func confirm_button():
	return Rect2(75,panel().end.y-122,276 if run.stage=="shop" else 570,90)

func leave_button():
	return Rect2(369,panel().end.y-122,276,90)

# Beside the shop's heading, under the party's coins.
func refresh_button():
	return Rect2(425,panel().position.y+88,220,58)

func note_button(i=0):
	return Rect2(130,830+i*108+shift(),460,90)

func pause_button(i):
	return Rect2(130,560+i*108+shift(),460,90)

func party_chip(i):
	return Rect2(28+i*112,1400+low()-124,104,112)

# Where a battle has it too.
func pause_icon():
	return Rect2(586,1272+low(),134,96)

func go_button():
	return Rect2(498,1400+low()-BOTTOM_BAR+22,194,92)

func base_height():
	return 1400+low()-BOTTOM_BAR-120

# Where the view stands for the party at this node, in the map's own units.
func scroll_for(p):
	return Overworld.length_to(p.y)

# From the camp to a step short of the last node in sight, as it's all mist from there.
func clamp_scroll(to):
	return clampf(to,0.0,Overworld.length_to(maxi(run.at.y,mini(Run.BOSS_LAYER,run.at.y+run.sight())-1)))

# How far up the map a finger moves the view, per pixel.
const DRAG=1/42.0

func learns():
	return run.stage in ["reward","shop"]

func ready_to_confirm():
	if picked<0: return false
	if run.stage=="shop" and not run.can_buy(picked): return false
	match needs():
		1: return learner>=0 and Skills.suits(run.offer[picked],run.party[learner])
		2: return pair.size()==2
	return true

# How many heroes the choice is for.
func needs():
	if run.stage=="draft": return 0
	var id=run.offer[picked] if picked>=0 else ""
	if id=="identity_theft": return 2
	return int(learns() and id not in Skills.AT_ONCE)

# --- Input -------------------------------------------------------------------------
func pointer(event):
	if walking: return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed and overlay=="sheet":
			sheet_speed=0.0
			scroll_sheet(-SHEET_ROW if event.button_index==MOUSE_BUTTON_WHEEL_UP else SHEET_ROW)
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed and on_map():
			scroll_goal=clamp_scroll(scroll_goal+(2.5 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -2.5))
			return
		if event.button_index!=MOUSE_BUTTON_LEFT: return
		wake()
		if event.pressed:
			down=true
			# A finger on a list that's still moving only stops it.
			dragging=overlay=="sheet" and absf(sheet_speed)>40
			sheet_speed=0.0
			press_at=event.position
			drag_from=scroll
			main.press_at=press_at
			main.pointer_down=true
		elif down:
			down=false
			main.pointer_down=false
			# Held still before letting go, it stays there.
			if Time.get_ticks_msec()-moved_at>90: sheet_speed=0.0
			if not dragging: tap(event.position)
	elif event is InputEventMouseMotion and down:
		main.press_at=event.position
		wake()
		if overlay=="sheet" and sheet_room()>0 and (dragging or absf(event.position.y-press_at.y)>16):
			dragging=true
			scroll_sheet(-event.relative.y)
			sheet_speed=lerpf(sheet_speed,-event.velocity.y,.5)
			moved_at=Time.get_ticks_msec()
		elif on_map() and (dragging or absf(event.position.y-press_at.y)>16):
			dragging=true
			scroll=clamp_scroll(drag_from+(event.position.y-press_at.y)*DRAG)
			scroll_goal=scroll

func on_map():
	return overlay=="" and not resuming and run and run.stage=="map"

func tap(pos):
	if overlay=="pause": pause_tap(pos)
	elif overlay=="sheet": close_overlay()
	elif resuming: resume_tap(pos)
	else:
		match run.stage:
			"map": map_tap(pos)
			"draft","reward","boon","shop": choice_tap(pos)
			"treasure":
				if note_button().has_point(pos): move_on(run.leave)
			"event":
				if note_button().has_point(pos): move_on(run.face_event)
			"won","lost":
				if note_button(0).has_point(pos): new_run()
				elif note_button(1).has_point(pos): to_title()

func move_on(step):
	step.call()
	main.audio.fx("select")
	show_stage()

func resume_tap(pos):
	if resume_back().grow(6).has_point(pos) or not note_area(2).has_point(pos): to_title()
	elif note_button(0).has_point(pos):
		main.audio.fx("select")
		show_stage()
	elif note_button(1).has_point(pos):
		if sure: new_run()
		else:
			sure=true
			main.audio.fx("step")

func pause_tap(pos):
	if pause_button(0).has_point(pos): close_overlay()
	elif pause_button(1).has_point(pos):
		main.settings_from=main.state
		main.state="settings"
		main.audio.fx("select")
	elif pause_button(2).has_point(pos): to_title()
	elif pause_button(3).has_point(pos):
		if not sure:
			sure=true
			main.audio.fx("step")
			return
		main.audio.fx("lose")
		fighting=false
		run.lose_fight()
		show_stage()

func map_tap(pos):
	if pause_icon().has_point(pos):
		open_overlay("pause")
		return
	for i in run.party.size():
		if party_chip(i).has_point(pos):
			show_sheet(hero_sheet(run.party[i]))
			return
	if go_button().has_point(pos):
		travel()
		return
	if pos.y<TOP_BAR or pos.y>1400+low()-BOTTOM_BAR: return
	var p=badges.node_under(pos)
	if p==null: return
	# A second tap on a node that's next along the road goes there.
	if p==chosen and p in run.ahead(run.at):
		travel()
		return
	chosen=p
	main.audio.fx("step")
	badges.renew(run,chosen,overworld)

func choice_tap(pos):
	for i in run.offer.size():
		if card(i).has_point(pos) and i not in (run.sold if run.stage=="shop" else []):
			picked=i
			pair=[]
			if learner>=0 and needs()==1 and not Skills.suits(run.offer[i],run.party[learner]): learner=-1
			main.audio.fx("step")
			return
	for i in run.party.size():
		if not member(i).has_point(pos): continue
		# With nothing to teach them, a hero's picture tells about them.
		var count=needs()
		if count==2:
			if i in pair: pair.erase(i)
			else: pair=(pair+[i]).slice(-2)
			main.audio.fx("step")
		elif count==1 and learner!=i and (picked<0 or Skills.suits(run.offer[picked],run.party[i])):
			learner=i
			main.audio.fx("step")
		else: show_sheet(hero_sheet(run.party[i]))
		return
	if run.stage=="shop" and leave_button().has_point(pos):
		move_on(run.leave)
		return
	if run.stage=="shop" and refresh_button().grow(6).has_point(pos):
		if run.refresh():
			picked=-1
			learner=-1
			main.audio.fx("coin")
		else: main.audio.fx("deny")
		return
	if run.stage=="draft" and (draft_back().grow(6).has_point(pos) or not panel().has_point(pos)):
		to_title()
		return
	if not confirm_button().has_point(pos): return
	if not ready_to_confirm():
		main.audio.fx("deny")
		return
	match run.stage:
		"draft": run.recruit(picked)
		"reward": run.learn(picked,learner)
		"boon": run.take_boon(picked,pair)
		"shop":
			run.buy(picked,learner)
			main.audio.fx("coin")
			main.audio.fx("crystal")
			picked=-1
			return
	main.audio.fx("crystal")
	show_stage()

# A hero as a unit, for the sheet and the battle card alike.
func hero_sheet(hero):
	var s=run.stats_of(hero)
	return {"name":hero.name,"k":hero.k,"e":hero.e,"s":s,"hp":s[0],"skills":Skills.all_of(hero),"boons":run.boons,"foe":false}

# --- Each frame --------------------------------------------------------------------
func fit(height):
	view_height=height
	if overworld: overworld.aim(view_height,base_height())
	wake()

func apply_settings():
	if overworld: overworld.apply_settings()

func update(dt):
	visible=showing()
	var outdoors=main.state=="rogue" and not indoors()
	badges.visible=outdoors and not resuming
	if overworld:
		overworld.visible=outdoors
		var eye=overworld.camera if outdoors else main.world.camera
		if not eye.current: eye.make_current()
	if not visible: return
	sheet_list.visible=overlay=="sheet"
	if sheet_list.visible:
		if not down and absf(sheet_speed)>5:
			scroll_sheet(sheet_speed*dt)
			sheet_speed*=exp(-dt*4.0)
		sheet_list.place(sheet_area(),sheet_scroll)
	if outdoors:
		if overworld.striding: scroll_goal=overworld.scroll_with_hero()
		# The trip to the next map sets its own pace.
		if overworld.journeying: scroll=overworld.scroll
		else: scroll=lerpf(scroll,scroll_goal,1.0-exp(-dt*7.0)) if absf(scroll-scroll_goal)>.01 else scroll_goal
		overworld.aim_at(scroll,view_height,base_height())
		overworld.set_mist(overworld.clear_to)
		badges.place()
		# Until it's nearly there, the next map's badges would hang in the sky.
		badges.modulate.a=smoothstep(.9,1.0,overworld.trip) if overworld.journeying else 1.0
		badges.brackets.pulse(62+4*sin(main.ticks*TAU*.85))
		badges.brackets.visible=run.stage=="map" and not walking
	awake-=dt
	if awake>0: queue_redraw()

# --- Drawing -----------------------------------------------------------------------
func button(r,label,fill,ink,enabled=true):
	if not enabled:
		box(r.position.x,r.position.y,r.size.x,r.size.y,Color("dfe6dd"),25)
		text_at(label,r.get_center().x,r.get_center().y,29,Color("98a8a8"))
		return
	var drawn=held_box(r,fill,25,false,main.pressing(r))
	text_at(label,drawn.get_center().x,drawn.get_center().y,29,ink)

func scrim():
	box(0,0,720,1400+low()+main.safe_bottom,Color("112d44ad"))

func _draw():
	if not main or not run: return
	if not fighting:
		if resuming: draw_resume()
		else:
			match run.stage:
				"map": draw_map()
				"draft","reward","boon","shop": draw_choice()
				"treasure","event": draw_note()
				"won","lost": draw_end()
	if overlay=="pause": draw_pause()
	elif overlay=="sheet": draw_sheet()

func coins(x,y,size=30,align=-1):
	var width=font.get_string_size(str(run.coins),HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var left=x-width if align<0 else x+34
	icon("coin",left-22,y,size/34.0,INK)
	text_at(run.coins,left,y,size,INK,1)

func draw_map():
	box(0,0,720,TOP_BAR,MILK)
	box(0,TOP_BAR-4,720,4,Color("1f38482a"))
	text_at(Run.MAP_NAMES[run.map],30,37,33,INK,1)
	text_at("Map "+str(run.map+1)+" of "+str(Run.MAPS),690,37,23,DIM,-1)
	var top=1400+low()-BOTTOM_BAR
	box(0,top,720,BOTTOM_BAR+main.safe_bottom,MILK)
	box(0,top,720,4,Color("1f38482a"))
	if chosen==NOWHERE:
		text_at("Where to next?",30,top+50,33,INK,1)
		text_at("Pick a place the road leads to.",30,top+92,22,DIM,1)
	else:
		var kind=Badges.KINDS[run.nodes[chosen]]
		disk(66,top+68,36,kind[3])
		icon(kind[2],66,top+68,1.15,MILK)
		text_at(kind[0],118,top+48,33,INK,1)
		text_at(kind[1],118,top+90,22,DIM,1)
		if chosen in run.ahead(run.at): button(go_button(),"Go",MINT,INK,not walking)
	for i in run.party.size():
		var hero=run.party[i]
		var chip=party_chip(i)
		avatar(hero.k,hero.e,chip.get_center().x,chip.position.y+44,.78)
		text_at(hero.name,chip.get_center().x,chip.end.y-9,17,DIM)
	coins(584,1320+low())
	icon("menu",630,1320+low(),1.16,INK)

func heading():
	match run.stage:
		"draft":
			if run.party.is_empty(): return ["Choose your hero","They'll lead the way."]
			return ["Choose a companion","Hero "+str(run.party.size()+1)+" of 4, for "+Run.MAP_NAMES[run.map]+"."]
		"reward":
			if run.nodes[run.at]=="boss": return ["Boss defeated!","Pick a skill, then who learns it."]
			return ["Victory!" if run.found else "A lesson","Pick a skill, then who learns it."]
		"boon": return ["Shrine","Pick a boost for the whole party."]
	return ["Shop","Every sale puts the price up."]

func draw_choice():
	if not indoors(): scrim()
	var area=panel()
	box(area.position.x,area.position.y,area.size.x,area.size.y,MILK,43)
	var head=heading()
	var left=80
	if run.stage=="draft":
		left=172
		var back=draft_back().get_center()
		icon("back",back.x,back.y,1.14,INK)
	text_at(head[0],left,area.position.y+60,42,INK,1)
	text_at(head[1],left,area.position.y+112,23,DIM,1)
	if run.stage=="shop":
		coins(640,area.position.y+50,34)
		draw_refresh()
	elif run.stage=="reward" and run.found:
		text_at("+"+str(run.found),640,area.position.y+60,34,INK,-1)
		icon("coin",618-font.get_string_size("+"+str(run.found),HORIZONTAL_ALIGNMENT_LEFT,-1,34).x,area.position.y+60,1.0,INK)
	for i in run.offer.size():
		if run.stage=="draft": draw_hero_card(i)
		else: draw_skill_card(i)
	if run.party:
		text_at(["Your party","Who learns it?","Which two swap their skills?"][needs()],360,cards_end()+36,23,DIM)
		for i in run.party.size(): draw_member(i)
	var label={"draft":"Recruit","reward":"Learn","boon":"Accept","shop":"Buy"}[run.stage]
	if picked>=0 and run.stage!="draft": label={"reroll":"Reroll","party_reroll":"Reroll","identity_theft":"Swap"}.get(run.offer[picked],label)
	button(confirm_button(),label,MINT,INK,ready_to_confirm())
	if run.stage=="shop": button(leave_button(),"Leave",INK,MILK)

func draw_refresh():
	var open=run.coins>=run.refresh_price()
	var r=refresh_button()
	if open: r=held_box(r,Color("cfeee0"),20,false,main.pressing(r))
	else: box(r.position.x,r.position.y,r.size.x,r.size.y,Color("e4eee8"),20)
	var y=r.get_center().y
	var tone=INK if open else DIM
	icon("retry",r.position.x+27,y,.62,tone)
	text_at("Refresh",r.position.x+48,y,23,tone,1)
	text_at(run.refresh_price(),r.end.x-16,y,24,INK if open else CORAL,-1)
	icon("coin",r.end.x-34-font.get_string_size(str(run.refresh_price()),HORIZONTAL_ALIGNMENT_LEFT,-1,24).x,y,.66,tone)

# A card, with a frame once it's picked. Returns where it's drawn.
func frame(i,area,on):
	if on: box(area.position.x-5,area.position.y-5,area.size.x+10,area.size.y+10,MINT,31)
	return held_box(area,Color("d8f3e6") if on else Color("e4eee8"),26,false,main.pressing(area))

func draw_hero_card(i):
	var hero=run.offer[i]
	var area=frame(i,card(i),picked==i)
	var y=area.position.y
	avatar(hero.k,hero.e,area.position.x+80,y+83,1.12)
	text_at(hero.name,area.position.x+160,y+38,35,INK,1)
	icon(str(hero.e),area.position.x+176,y+82,.72,ELEMENT[hero.e])
	var kind=Rules.CLASSES[hero.k]
	text_at((Rules.ELEMENTS[hero.e]+" "+kind),area.position.x+200,y+82,24,DIM,1)
	draw_stats(run.stats_of(hero),hero.k,area.position.x+172,y+128,78)
	box(area.position.x+24,y+160,area.size.x-48,3,Color("1f383822"),2)
	var id=hero.get("unique","")
	skill_badge(id,area.position.x+62,y+204,28)
	var lines=wrapped(Skills.find(id)[3],436,19)
	var top=y+(183 if lines.size()>1 else 192)
	text_at(Skills.find(id)[0],area.position.x+112,top,25,INK,1)
	for j in lines.size(): text_at(lines[j],area.position.x+112,top+26+j*22,19,DIM,1)

# HP, the attack this class uses, Defense, Resistance and Skill.
func draw_stats(s,k,x,y,gap):
	var shown=[0,2 if k in [4,5] else 1,3,4,5]
	for i in shown.size():
		icon("heal" if shown[i]==0 else STAT_ICONS[shown[i]],x+i*gap,y,.66,DIM)
		text_at(s[shown[i]],x+i*gap+20,y,23,INK,1)

func draw_skill_card(i):
	var id=run.offer[i]
	var gone=run.stage=="shop" and i in run.sold
	var area=frame(i,card(i),picked==i)
	var middle=area.get_center().y
	skill_badge(id,area.position.x+58,middle,36)
	var lines=wrapped(Skills.find(id)[3],436,21)
	var top=middle-(26 if lines.size()>1 else 18)
	text_at(Skills.find(id)[0],area.position.x+112,top,28,INK,1)
	for j in lines.size(): text_at(lines[j],area.position.x+112,top+34+j*26,21,DIM,1)
	if run.stage!="shop": return
	if gone:
		box(area.position.x,area.position.y,area.size.x,area.size.y,Color(MILK,.66),26)
		text_at("Sold",area.end.x-24,top,26,INK,-1)
		return
	var tone=INK if run.can_buy(i) else CORAL
	text_at(run.price(),area.end.x-24,top,28,tone,-1)
	icon("coin",area.end.x-44-font.get_string_size(str(run.price()),HORIZONTAL_ALIGNMENT_LEFT,-1,28).x,top,.8,INK)

func draw_member(i):
	var hero=run.party[i]
	var area=member(i)
	var count=needs()
	var on=i in pair if count==2 else (count==1 and learner==i)
	if on: box(area.position.x,area.position.y,area.size.x,area.size.y,Color("bfeeda"),24)
	var x=area.get_center().x
	avatar(hero.k,hero.e,x,area.position.y+55,.84)
	if hero.get("unique",""): skill_badge(hero.unique,x+41,area.position.y+81,15)
	text_at(hero.name,x,area.position.y+119,20,INK)
	var id=run.offer[picked] if picked>=0 and run.stage!="draft" else ""
	var under=Rules.CLASSES[hero.k]
	if count==2: under=str(hero.skills.size())+(" skill" if hero.skills.size()==1 else " skills")
	elif count==1 and id:
		if not Skills.suits(id,hero):
			box(area.position.x,area.position.y,area.size.x,area.size.y,Color(MILK,.62),24)
			under="Has it" if id in hero.skills else "No use"
		elif Skills.GAINS.has(id):
			# What it would do for them, by the first stat it raises.
			var stat=Skills.GAINS[id].keys()[0]
			var at=Skills.STATS[stat][-1 if hero.k in [4,5] else 0]
			var taught=hero.duplicate()
			taught.skills=hero.skills+[id]
			under=str(run.stats_of(hero)[at])+" → "+str(run.stats_of(taught)[at])
	text_at(under,x,area.position.y+143,18,DIM)

# A small panel with one thing to say, its buttons from note_button(0) down.
func note_panel(title,buttons):
	var area=note_area(buttons)
	box(area.position.x,area.position.y,area.size.x,area.size.y,MILK,43)
	text_at(title,360,area.position.y+66,43)

func note_area(buttons):
	var y=430+shift()
	return Rect2(75,y,570,note_button(buttons-1).end.y+40-y)

func draw_note():
	scrim()
	var y=430+shift()
	if run.stage=="treasure":
		note_panel("Treasure!",1)
		disk(360,y+196,66,Badges.KINDS.treasure[3])
		icon("chest",360,y+196,2.1,MILK)
		text_at("+"+str(run.found)+" coins",360,y+316,36)
	else:
		note_panel("Mystery",1)
		disk(360,y+184,58,Badges.KINDS.event[3])
		icon("event",360,y+184,1.9,MILK)
		for i in 2: text_at(EVENTS[run.outcome][i],360,y+290+i*36,25,DIM)
	button(note_button(),"To battle" if run.stage=="event" and run.outcome=="battle" else "Continue",MINT,INK)

func draw_party(y):
	var count=run.party.size()
	for i in count:
		var hero=run.party[i]
		var x=360+(i-(count-1)*.5)*128
		avatar(hero.k,hero.e,x,y,.88)
		text_at(hero.name,x,y+68,20,INK)

func draft_back():
	return Rect2(68,panel().position.y+42,92,84)

func resume_back():
	return Rect2(93,452+shift(),92,84)

func draw_resume():
	note_panel("Welcome back",2)
	var back=resume_back().get_center()
	icon("back",back.x,back.y,1.14,INK)
	var y=430+shift()
	text_at(Run.MAP_NAMES[run.map]+"   "+str(run.battles)+" won   "+str(run.coins)+" coins",360,y+124,24,DIM)
	if run.party: draw_party(y+236)
	else: text_at("Your hero is still waiting.",360,y+236,26)
	button(note_button(0),"Continue run",MINT,INK)
	button(note_button(1),"Give this run up?" if sure else "New run",CORAL if sure else Color("e2eadf"),INK)

func draw_end():
	note_panel("Run complete!" if run.stage=="won" else "The run ends here",2)
	var y=430+shift()
	var reached="All three maps cleared" if run.stage=="won" else "Reached "+Run.MAP_NAMES[run.map]
	text_at(reached,360,y+122,25,DIM)
	text_at(str(run.battles)+(" battle won" if run.battles==1 else " battles won"),360,y+158,25,DIM)
	if run.party: draw_party(y+262)
	button(note_button(0),"New run",MINT,INK)
	button(note_button(1),"Main menu",Color("e2eadf"),INK)

func draw_pause():
	scrim()
	var y=430+shift()
	box(75,y,570,pause_button(3).end.y+40-y,MILK,43)
	text_at("Paused",360,y+(54 if fighting else 66),43)
	if fighting: text_at("Quitting starts this battle over.",360,y+98,22,DIM)
	var labels=["Resume","Settings","Save and quit","Give up?" if sure else "Give up run"]
	for i in 4:
		button(pause_button(i),labels[i],[MINT,Color("e2eadf"),Color("e2eadf"),CORAL if sure else Color("e2eadf")][i],INK)

const SHEET_ROW=80.0
# The part of the sheet over its skills, and the space under them.
const SHEET_HEAD=198.0
const SHEET_FOOT=32.0

# The whole panel: as tall as its skills, or as the screen has room for.
func sheet_panel():
	var height=minf(SHEET_HEAD+sheet_list.height()+SHEET_FOOT,1400+low()-80)
	return Rect2(40,(1400+low()-height)*.5,640,height)

# Where the skills show through it.
func sheet_area():
	var panel=sheet_panel()
	return Rect2(panel.position+Vector2(0,SHEET_HEAD),panel.size-Vector2(0,SHEET_HEAD+SHEET_FOOT))

# How far they can scroll.
func sheet_room():
	return maxf(0,sheet_list.height()-sheet_area().size.y)

func scroll_sheet(by):
	var to=clampf(sheet_scroll+by,0,sheet_room())
	if to!=sheet_scroll+by: sheet_speed=0.0
	sheet_scroll=to

# Everything about one unit: its stats, and what each of its skills does.
func draw_sheet():
	scrim()
	var area=sheet_panel()
	var y=area.position.y
	box(area.position.x,y,area.size.x,area.size.y,MILK,43)
	avatar(sheet.k,sheet.e,124,y+96,1.1,sheet.foe)
	text_at(sheet.get("name",Rules.CLASSES[sheet.k]),202,y+58,38,INK,1)
	icon(str(sheet.e),218,y+106,.74,ELEMENT[sheet.e])
	text_at(Rules.ELEMENTS[sheet.e]+" "+Rules.CLASSES[sheet.k],242,y+106,24,DIM,1)
	draw_stats(sheet.s,sheet.k,218,y+148,84)
	box(76,y+190,568,3,Color("d8dfcf"),2)

# A sheet's skills, behind a window that cuts off the ones scrolled away. They're drawn once,
# and then only moved.
class SheetList extends Control:
	var rows=SheetRows.new()
	var thumb=SheetThumb.new()
	func _init():
		clip_contents=true
		mouse_filter=MOUSE_FILTER_IGNORE
		visible=false
		add_child(rows)
		add_child(thumb)
	func show_unit(unit):
		rows.ids=Skills.tally(unit.get("skills",[])).keys()+Skills.tally(unit.get("boons",[])).keys()
		rows.counts=Skills.tally(unit.get("skills",[])+unit.get("boons",[]))
		rows.queue_redraw()
	func height():
		return maxi(1,rows.ids.size())*SHEET_ROW
	func place(area,scroll):
		position=area.position
		size=area.size
		rows.position.y=-scroll
		thumb.visible=height()>size.y+1
		if not thumb.visible: return
		var tall=size.y*size.y/height()
		if tall!=thumb.tall:
			thumb.tall=tall
			thumb.queue_redraw()
		thumb.position=Vector2(size.x-18,(size.y-tall)*scroll/(height()-size.y))

class SheetRows extends "res://scripts/paint.gd":
	var ids=[]
	var counts={}
	func _draw():
		if ids.is_empty(): text_at("No skills yet",320,SHEET_ROW*.5,26,DIM)
		for i in ids.size():
			var id=ids[i]
			var middle=(i+.5)*SHEET_ROW
			skill_badge(id,66,middle,26,counts[id])
			var about=wrapped(Skills.find(id)[3],496,19)
			var top=middle-(22 if about.size()>1 else 13)
			text_at(Skills.find(id)[0],110,top,24,INK,1)
			for j in about.size(): text_at(about[j],110,top+27+j*22,19,DIM,1)

class SheetThumb extends "res://scripts/paint.gd":
	var tall=0.0
	func _draw(): box(0,0,7,tall,Color(INK,.28),4)
