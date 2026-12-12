extends "res://scripts/minigames/minigame.gd"

# Run at the enemy, cutting down the shields they throw, each along its arrow and on
# the beat. Every phrase holds four shields: single ones, quick cuts there and back, and
# pairs that take a finger each. The last two, past a Hit, pack theirs closer together.
const GOALS=[7,13,20]
const LIMIT=11.8
const FINISH_LENGTH=.86
const REWARD="slice"
const FINISH_CUE="wing"
const GOAL="Cut each shield along its arrow"
const CUE="Use two fingers when two come"
const SCENE=preload("res://scripts/minigames/shield_rush_scene.gd")
const View=preload("res://scripts/minigames/archery_view.gd")
const Aura=preload("res://scripts/element_aura.gd")
const SlashTrail=preload("res://scripts/minigames/slash_trail.gd")
const SpeedLines=preload("res://scripts/minigames/speed_lines.gd")
const CANVAS_CENTER=Vector2(360,700)

# --- The rhythm -----------------------------------------------------------------
# One beat of the music. The first shield lands on a downbeat.
const BEAT=.5
const LEAD=2.0
# The beat each phrase starts on, and how many beats there are in all.
const STARTS=[0,4,8,12,15]
const SONG_BEATS=17
# Where in its phrase each cut falls, in beats, and whether it's a pair.
const STEADY=[[[0,false],[1,false],[2,false],[3,false]]]
const QUICK=[
	[[0,false],[.5,false],[2,false],[2.5,false]],
	[[0,false],[1,false],[1.5,false],[3,false]],
	[[0,false],[.5,false],[1,false],[3,false]]]
const PAIRS=[
	[[0,true],[2,true]],
	[[0,true],[2,false],[2.5,false]],
	[[0,false],[.5,false],[2,true]]]
# Past a Hit: no long gaps, and pairs only a beat from the next.
const RUSH=[
	[[0,false],[.5,false],[1,false],[2,false]],
	[[0,false],[1,false],[1.5,false],[2,false]],
	[[0,false],[.5,false],[1.5,false],[2,false]]]
const RUSH_PAIRS=[
	[[0,true],[1,true]],
	[[0,true],[1,false],[1.5,false]],
	[[0,false],[.5,false],[1.5,true]]]
const SONG=[STEADY,QUICK,PAIRS,RUSH,RUSH_PAIRS]
# From this phrase on, some arrows point along diagonals.
const DIAGONALS=3
const WAYS=[Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]
# The music and the shields speed up together with the grade. Even the opening runs a
# little quick, so a perfect round takes a sure hand.
const PACES=[1.1,1.2,1.3,1.3]

# --- Cutting --------------------------------------------------------------------
# How long before and after its beat a shield can be cut.
const EARLY=.20
const LATE=.17
# A cut counts up to about 53 degrees off its arrow.
const TRUE_CUT=.6
# How far a finger moves, in canvas pixels, before it has a direction.
const STROKE=44.0
# A long stroke square across an arrow, on its beat, is a wrong cut. One back the other
# way is only a finger going back for the next.
const WRONG_STROKE=125.0
const WRONG_TIME=.11
const ACROSS=.35
const MOUSE=-1
const WAITING=0
const CUT=1
const FAILED=2

# --- The run --------------------------------------------------------------------
# A real 3D path, seen from behind and above the warrior, who runs down -z.
const EYE=Vector3(0,2.7,5.0)
const LENS=760.0
const HORIZON=470.0
const RUN=6.9
# How far in front of the eye the warrior runs, and the shields are cut.
const HERO_DEPTH=2.35
const STRIKE_DEPTH=3.2
const STRIKE_HEIGHT=1.24
# The shields' own speed toward the warrior, and how long each is in flight.
const CLOSING=13.5
const APPROACH=1.85
# Out by the edges of the screen, so there's room for a swipe each side.
const PAIR_SPREAD=.96
const SINGLE_SPREAD=.84
const LAST_BEAT=LEAD+SONG_BEATS*BEAT
# How far ahead of the eye the enemy still is on the last beat.
const ENEMY_AHEAD=17.0
const ENEMY_Z=EYE.z-RUN*LAST_BEAT-ENEMY_AHEAD
# How near the warrior lands for the closing blow, and when it falls.
const REACH=1.5
const BLOW_AT=.56

# --- Endless Practice ---------------------------------------------------------------
# Phrases keep coming after the song, until the first miss or wrong cut. The pace keeps
# rising past a Crit, to a limit. The run loops through a stretch of land LOOP long, which
# the scene makes repeat seamlessly, and the enemy keeps ENDLESS_AHEAD in front.
const ENDLESS_SONG=[QUICK,PAIRS,RUSH,RUSH_PAIRS,RUSH,RUSH_PAIRS]
const ENDLESS_AHEAD=24.0
const ENDLESS_PACE=1.75
const LOOP=33.6
# How many beats of phrases are laid out ahead of the music.
const PLAN_AHEAD=10.0

# The phrases last played, so a new round doesn't open the same way.
static var last_song=[]
# Where the endless phrases have got to: the next one's first beat, the way and side the
# last single went, the last phrase played, and how many pairs so far.
var next_phrase=SONG_BEATS+1.0
var plan_way=Vector2.ZERO
var plan_side=1
var plan_last=-1
var pairs_made=0
# How far the run has looped back, and where the enemy stood when it ended.
var shift=0.0
var enemy_z=ENEMY_Z
var view=View.new(EYE,LENS,HORIZON)
# The wind streams past the eye, wherever it has got to.
var wind_view=View.new(EYE,LENS,HORIZON)
var follow_zoom=1.0
var follow_center=CANVAS_CENTER
# Fingers on the screen, by touch index. The mouse is MOUSE.
var fingers={}
var trails=[]
var combo_time=0.0
var finish_run=0.0
var struck=false

func prepare():
	var rng=arcade.rng
	var song=[]
	for i in SONG.size():
		var options=range(SONG[i].size())
		# The same phrase never comes back in one round, or in the same place in the next.
		for j in i: if SONG[j]==SONG[i]: options.erase(song[j])
		if options.size()>1 and i<last_song.size(): options.erase(last_song[i])
		song.append(options[rng.randi()%options.size()])
	last_song=song
	var way=Vector2.ZERO
	var side=1 if rng.randf()<.5 else -1
	for i in song.size():
		var before=-INF
		for each in SONG[i][song[i]]:
			var due=LEAD+(STARTS[i]+each[0])*BEAT
			if each[1]:
				var ways=pair_ways(rng)
				var pair=items.size()
				for s in 2: add(due,s*2-1,ways[s],pair)
				# Both fingers come away, so what's next can go any way.
				way=Vector2.ZERO
			else:
				var quick=each[0]-before<1
				if quick: way=-way
				else:
					way=next_way(rng,way,i>=DIAGONALS)
					side=-side
				add(due,side,way,-1)
			before=each[0]
	plan_way=way
	plan_side=side
	plan_last=song.back()

# Lays out endless phrases until there are PLAN_AHEAD beats of them ahead of the music.
func plan_endless():
	var beat=(arcade.t-LEAD)/BEAT
	while next_phrase<beat+PLAN_AHEAD: add_phrase()

func add_phrase():
	var rng=arcade.rng
	var kind=ENDLESS_SONG[rng.randi()%ENDLESS_SONG.size()]
	var options=range(kind.size())
	if options.size()>1: options.erase(plan_last)
	plan_last=options[rng.randi()%options.size()]
	var phrase=kind[plan_last]
	var before=-INF
	for each in phrase:
		var due=LEAD+(next_phrase+each[0])*BEAT
		if each[1]:
			var ways=pair_ways(rng)
			pairs_made+=1
			# Clear of the song's pairs, which are numbered by their place.
			for s in 2: add(due,s*2-1,ways[s],1000+pairs_made)
			plan_way=Vector2.ZERO
		else:
			if each[0]-before<1: plan_way=-plan_way
			else:
				plan_way=next_way(rng,plan_way,true)
				plan_side=-plan_side
			add(due,plan_side,plan_way,-1)
		before=each[0]
	# As in the song: four beats for a phrase with a rest in it, three for a rush.
	next_phrase+=4.0 if kind==QUICK or kind==PAIRS else 3.0

func add(due,side,way,pair):
	items.append({"due":due,"side":side,"way":way,"pair":pair,"state":WAITING,"at":0.0,"cut":way,"finger":null})

# Cuts flow: each starts about where the last one left the hand.
func next_way(rng,last,diagonals):
	if last!=Vector2.ZERO and rng.randf()<.5: return -last
	var options=WAYS.filter(func(w): return w.dot(last)<.3)
	var way=options[rng.randi()%options.size()]
	if diagonals and rng.randf()<.4:
		var tilted=way.rotated(PI/4 if rng.randf()<.5 else -PI/4)
		if tilted.dot(last)<.3: way=tilted
	return way

# Both up, both down, apart or together: what two hands do easily.
func pair_ways(rng):
	return [[Vector2.UP,Vector2.UP],[Vector2.DOWN,Vector2.DOWN],[Vector2.LEFT,Vector2.RIGHT],[Vector2.RIGHT,Vector2.LEFT]][rng.randi()%4]

func pace():
	if endless() and arcade.grade()==3: return minf(ENDLESS_PACE,PACES[3]+.1*beyond())
	return PACES[arcade.grade()]

func music_tempo():
	return arcade.pace_multiplier() if arcade.started and arcade.result<0 else 1.0

func on_round_begin():
	arcade.on_beat_start.emit()

func on_entry_resumed():
	arcade.on_beat_start.emit()

func renders_before_start():
	return true

func score_pitch():
	return [1.0,1.125,1.25,1.5][(combo-1)%4]

func score_fx(_p):
	pass

func rehearse(tier):
	super(tier)
	# With shields of every kind in flight.
	arcade.t=items[[0,4,0,11][tier]].due-.35

# --- The run, in the world --------------------------------------------------------

# How far the warrior has run. An endless run loops back every LOOP.
func traveled():
	if arcade.result<0: return RUN*arcade.t-shift
	var landing=EYE.z-HERO_DEPTH-enemy_z-REACH
	return lerpf(finish_run,landing,smoothstep(.04,BLOW_AT,arcade.finish_progress()))

func follow():
	if endless() and arcade.result<0: shift=floorf(RUN*arcade.t/LOOP)*LOOP
	view.eye=EYE+Vector3(0,0,-traveled())

# To one side of the enemy at the end, so the blow shows.
func hero_spot():
	var aside=smoothstep(.1,BLOW_AT,arcade.finish_progress()) if arcade.result>=0 else 0.0
	return Vector3(-.55*aside,0,view.eye.z-HERO_DEPTH)

# An endless run's enemy keeps ahead, falling back as the warrior runs, until the end.
func target_spot():
	if endless() and arcade.result<0: return Vector3(0,0,view.eye.z-ENDLESS_AHEAD)
	return Vector3(0,0,enemy_z)

# Where a shield is, `left` seconds before its beat. They leave the enemy together
# and spread to their own sides, over a low arc.
func shield_point(note,left):
	var u=clampf(left/APPROACH,0.0,1.0)
	# One that's let by slows, so it's seen going past.
	var ahead=STRIKE_DEPTH+CLOSING*(left if left>0 else left*.4)
	var spread=PAIR_SPREAD if note.pair>=0 else SINGLE_SPREAD
	return Vector3(note.side*spread*(1.0+.15*u),STRIKE_HEIGHT+.8*sin(u*PI),view.eye.z-ahead)

# How ready a shield is to be cut, from 0 to 1. It turns just as a cut starts to count.
func ripeness(note):
	return smoothstep(EARLY+.05,EARLY,note.due-arcade.t)

# Whether a shield has left the enemy yet.
func thrown(note):
	var left=note.due-arcade.t
	return left<APPROACH and STRIKE_DEPTH+CLOSING*left<view.eye.z-target_spot().z

func shield_canvas(note):
	return view.project(shield_point(note,note.due-arcade.t))

# --- The round ----------------------------------------------------------------------

func update(dt,_step):
	follow()
	combo_time=maxf(0,combo_time-dt)
	age_trails(dt)
	if endless():
		plan_endless()
		# Shields long gone are forgotten, so the list stays short.
		while items.size()>1 and items[0].state!=WAITING and arcade.t>items[0].due+1.5: items.pop_front()
	for note in items:
		if note.state==WAITING and arcade.t>note.due+LATE: miss(note)
	if arcade.result<0 and not endless() and items.all(func(note): return note.state!=WAITING): arcade.stop()

func age_trails(dt):
	for trail in trails: SlashTrail.age(trail,dt)
	trails=trails.filter(func(trail): return not trail.is_empty())

func miss(note):
	if arcade.result>=0: return
	note.state=FAILED
	note.at=arcade.fx.clock
	combo=0
	arcade.flawless=false
	arcade.fx.obstacle_hit(shield_canvas(note))
	arcade.fx.quake(.7)
	arcade.sound.emit("impact")
	# The first miss or wrong cut ends an endless run.
	if endless(): arcade.stop()

func cut(note,way):
	note.state=CUT
	note.at=arcade.fx.clock
	note.cut=way
	combo+=1
	combo_time=.6
	var at=shield_canvas(note)
	arcade.fx.slash(at,way,Aura.shield_colors(arcade.victim.e)[1])
	if scene: scene.cut(note)
	arcade.award(at)

# A finger went this way. Cuts the first shield waiting for that, if it's time.
func stroke(id,finger,way):
	for note in items:
		if note.due-arcade.t>EARLY: break
		if note.state!=WAITING or way.dot(note.way)<TRUE_CUT: continue
		if not reaches(id,finger,note): continue
		if id==MOUSE and note.pair>=0:
			# There's only the one mouse, so it cuts a pair in one stroke.
			for twin in items: if twin.pair==note.pair and twin.state==WAITING and arcade.result<0: cut(twin,twin.way)
		else: cut(note,way)
		finger.cut=way
		return
	if finger.run<WRONG_STROKE: return
	for note in items:
		if note.state!=WAITING or absf(note.due-arcade.t)>WRONG_TIME or not reaches(id,finger,note): continue
		if absf(way.dot(note.way))>ACROSS: continue
		miss(note)
		finger.cut=way
		return

# A pair takes a finger each: the left one for the left shield.
func reaches(id,finger,note):
	return note.pair<0 or id==MOUSE or side_of(id,finger)==note.side

func side_of(id,finger):
	for other in fingers:
		if other!=id and other!=MOUSE: return 1 if finger.now.x>fingers[other].now.x else -1
	return 1 if finger.now.x>360 else -1

# --- Input: every finger at once ------------------------------------------------------

func tracks_touches():
	return true

func touch_down(id,p):
	var trail=[[p,SlashTrail.LIFE]]
	trails.append(trail)
	# `tail` trails the finger by up to STROKE, so the line between them is the way it's
	# going. `run` is how far it has gone that way, and `cut` the way it last cut.
	fingers[id]={"now":p,"tail":p,"way":Vector2.ZERO,"run":0.0,"run_way":Vector2.ZERO,"cut":Vector2.ZERO,"trail":trail}

func touch_move(id,p):
	if arcade.result>=0: return
	if not fingers.has(id): touch_down(id,p)
	var finger=fingers[id]
	# One event can cover a lot of glass in a fast swipe.
	var from=finger.now
	var steps=ceili(from.distance_to(p)/STROKE)
	for i in steps:
		if arcade.result>=0: return
		advance_finger(id,finger,from.lerp(p,(i+1.0)/steps))

func advance_finger(id,finger,p):
	var step=p-finger.now
	if step.length()<.5: return
	# Turning back starts the next stroke from where it turned.
	if finger.way!=Vector2.ZERO and step.normalized().dot(finger.way)<-.2:
		finger.tail=finger.now
		finger.way=Vector2.ZERO
		finger.run=0.0
		finger.run_way=Vector2.ZERO
	finger.now=p
	if finger.trail.is_empty(): trails.append(finger.trail)
	finger.trail.append([p,SlashTrail.LIFE])
	var line=p-finger.tail
	if line.length()<STROKE: return
	finger.way=line.normalized()
	finger.tail=p-finger.way*STROKE
	if finger.run_way.dot(finger.way)<.7:
		finger.run_way=finger.way
		finger.run=line.length()
	else: finger.run+=step.length()
	# One stroke makes one cut, until it turns.
	if finger.cut!=Vector2.ZERO and finger.cut.dot(finger.way)>.3: return
	stroke(id,finger,finger.way)

func touch_up(id,p):
	if not fingers.has(id): return
	touch_move(id,p)
	fingers.erase(id)

func press_at(p):
	touch_down(MOUSE,p)

func drag_to(p):
	touch_move(MOUSE,p)

func release_at(p):
	touch_up(MOUSE,p)

func focus_lost():
	arcade.down=false
	fingers.clear()

# --- Finish --------------------------------------------------------------------------

func on_stop():
	finish_run=RUN*arcade.t-shift
	if endless(): enemy_z=EYE.z-finish_run-ENDLESS_AHEAD
	fingers.clear()

func advance_finish(dt):
	super(dt)
	follow()
	age_trails(dt)
	combo_time=maxf(0,combo_time-dt)
	if struck or arcade.finish_progress()<BLOW_AT: return
	struck=true
	if scene: scene.land_blow()
	if arcade.result>0:
		var at=view.project(target_spot()+Vector3.UP)
		arcade.fx.slash(at,Vector2(.8,.6),Aura.color_of(arcade.player.e))
		arcade.fx.quake(.35+.2*arcade.result)
		arcade.cue.emit("slice",.8)

# --- Drawing ---------------------------------------------------------------------------

func draw_glow(layer):
	for trail in trails: SlashTrail.glow(layer,trail,Aura.color_of(arcade.player.e))

func draw_behind():
	if not arcade.started or arcade.result>=0: return
	SpeedLines.draw(arcade,wind_view,arcade.t*1.5,.36+.14*arcade.current_grade(),3.0)

func draw():
	for trail in trails: SlashTrail.draw(arcade,trail,Aura.color_of(arcade.player.e),.85+.1*arcade.current_grade())
	if combo>1 and combo_time>0:
		var size=roundi(52+arcade.fx.pop*56)
		var label="\u00d7%d"%combo
		arcade.text_at(label,360,300,size,arcade.INK)
		arcade.text_at(label,360,296,size,arcade.MILK)
