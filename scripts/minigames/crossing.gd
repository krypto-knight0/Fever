extends "res://scripts/minigames/minigame.gd"

# Across the battlefield to a wounded comrade: past barrels rolling down a dirt road,
# then over a river on logs, rafts and a raft of barrels that sinks now and then, to one
# of the gaps in the far bank. Tap to hop ahead, swipe to hop aside. There's no going
# back. A barrel knocks the healer back to the start; the river, or being carried off
# the edge, back to the strip of grass between the two. The quicker the crossing, the
# better the grade, and the round is a Miss if the time runs out.
const GOALS=[1,2,3]
# The grade is how soon the far bank is reached.
const CRIT_TIME=7.5
const HIT_TIME=11.0
const GLANCE_TIME=18.0
const LIMIT=GLANCE_TIME
const FINISH_LENGTH=1.3
const REWARD="heartbeat"
const FINISH_CUE="heartbeat"
const GOAL="Reach your wounded comrade"
const CUE="Tap to hop ahead, swipe to hop aside"
const SCENE=preload("res://scripts/minigames/crossing_scene.gd")
const View=preload("res://scripts/minigames/archery_view.gd")
const CANVAS_CENTER=Vector2(360,700)

# --- The field --------------------------------------------------------------------
# Rows run away from the camera down -z, columns across it. Row 0 is where the healer
# starts, and the comrade lies just past the far bank.
const COLUMN=1.15
const ROW=1.5
const EDGE=COLUMN*3.0
const START=0
const ROAD=[1,2,3,4]
const SAFE=5
const RIVER=[6,7,8,9]
const BANK=10
const COMRADE_ROW=11
# The gaps in the far bank, by column, and how near one the healer must be to get in.
const SLOTS=[0,2,4,6]
const SLOT_REACH=.6
# Everything in a lane wraps round this stretch of it, centered on the field.
const LOOP=20.0
# What fills each lane: its kind, its speed (positive is to the right), where each piece
# starts along the loop and how long it is across.
const LANES={
	1:{"kind":"barrel","speed":-2.0,"at":[0.0,5.0,10.0,15.0],"size":.8},
	2:{"kind":"barrel","speed":2.6,"at":[0.0,6.7,13.4],"size":.8},
	3:{"kind":"barrel","speed":-1.6,"at":[0.0,1.05,10.0,11.05],"size":.8},
	4:{"kind":"barrel","speed":3.2,"at":[0.0,5.0,10.0,15.0],"size":.8},
	6:{"kind":"log","speed":1.1,"at":[0.0,5.0,10.0,15.0],"size":2.6},
	7:{"kind":"raft","speed":-1.4,"at":[0.0,4.0,8.0,12.0,16.0],"size":1.9},
	8:{"kind":"floater","speed":1.0,"at":[0.0,5.0,10.0,15.0],"size":2.4},
	9:{"kind":"log","speed":-1.6,"at":[0.0,5.0,10.0,15.0],"size":3.0},
}
# How high each kind of float stands out of the water.
const TOPS={"log":.3,"raft":.2,"floater":.34}
# A rolling barrel's radius, and how near one has to be to knock the healer over.
const BARREL_RADIUS=.4
const BARREL_REACH=.55
# How far past a float's end a foot still finds it.
const FOOTING=.1
# The row of barrels that sinks: up, going down, under, coming back up, in seconds.
const SINKING=8
const AFLOAT=3.0
const SINK_TIME=.45
const UNDER=1.0
const SINK_CYCLE=AFLOAT+SINK_TIME+UNDER+SINK_TIME
# Sunk this far, it can't be stood on.
const SUNK=.35
# The warning, shaking harder and settling lower, starts this long before it.
const WARNING=1.5

# --- Moving ---------------------------------------------------------------------------
const HOP=.17
const HOP_HEIGHT=.45
# How long the healer blinks back in after a reset, unable to move.
const RESPAWN=.45
# How long a hit healer stays put, flashing white, before going back.
const HURT=.3
# How far into a hop at the barricade the stakes are met.
const SPIKED_AT=.6
# The swipe that counts as a hop aside, in canvas pixels.
const SWIPE=43.0

# --- The lens -------------------------------------------------------------------------
# Over the healer's shoulder: the eye stays this far behind and above them.
const EYE=Vector3(0,4.4,5.2)
const LENS=700.0
const HORIZON=420.0
const FOLLOW=7.0
const SIDE_FOLLOW=.35

var view=View.new(EYE,LENS,HORIZON)
var follow_zoom=1.0
var follow_center=CANVAS_CENTER
# Where each lane's pieces are along their loop this round.
var phases={}
var sink_phase=0.0
var row=START
var x=0.0
# The hop under way, or an empty dictionary.
var hop={}
# One move asked for while a hop is under way.
var queued=""
var respawn_left=0.0
var furthest=START
var knocks=0
var dunks=0
var spikes=0
# A hit: how long until the healer goes back, where they were hit, where they go back to
# and how they were hit.
var hurt_left=0.0
var hurt_at=Vector3.ZERO
var hurt_to=[START,0.0]
var hurt_kind=""
var reached=false
var finish_from=Vector3.ZERO
var healed=false
# Endless Practice: no clock, and the first hazard ends the run. Each crossing is a level,
# and the next field comes quicker: lanes speed up and the sinking barrels stay up less,
# to caps.
const LEVEL_PACE=.1
const PACE_CAP=1.8
const AFLOAT_STEP=.2
const AFLOAT_LEAST=1.6
var lane_pace=1.0
var afloat=AFLOAT

func prepare():
	var rng=arcade.rng
	for r in LANES: phases[r]=rng.randf()*LOOP
	sink_phase=rng.randf_range(0.0,AFLOAT)
	follow(1.0)

func clock_running():
	return true

func renders_before_start():
	return true

# --- The lanes --------------------------------------------------------------------------

# Where a lane's piece is across the field, at round time t.
func piece_x(r,i,t=-1.0):
	var lane=LANES[r]
	var time=arcade.t if t<0 else t
	return fposmod(lane.at[i]+phases[r]+lane_speed(r)*time+LOOP*.5,LOOP)-LOOP*.5

func lane_speed(r):
	return LANES[r].speed*lane_pace

func sink_cycle():
	return afloat+SINK_TIME+UNDER+SINK_TIME

# How far under the sinking row is, from 0 afloat to 1 gone.
func sink_depth(t=-1.0):
	var p=fposmod((arcade.t if t<0 else t)+sink_phase,sink_cycle())
	if p<afloat: return 0.0
	p-=afloat
	if p<SINK_TIME: return smoothstep(0.0,1.0,p/SINK_TIME)
	p-=SINK_TIME
	if p<UNDER: return 1.0
	return 1.0-smoothstep(0.0,1.0,(p-UNDER)/SINK_TIME)

# How hard the sinking row shakes just before it goes down, from 0 to 1.
func sink_warning():
	var p=fposmod(arcade.t+sink_phase,sink_cycle())
	return smoothstep(afloat-WARNING,afloat,p) if p<afloat else 0.0

# The float under this spot of a river row, or -1.
func float_at(r,px):
	var lane=LANES[r]
	if r==SINKING and sink_depth()>SUNK: return -1
	for i in lane.at.size():
		if absf(px-piece_x(r,i))<=lane.size*.5+FOOTING: return i
	return -1

func barrel_near(r,px):
	if not r in ROAD: return false
	for i in LANES[r].at.size():
		if absf(px-piece_x(r,i))<BARREL_REACH: return true
	return false

# The height the healer stands at on a row.
func footing(r):
	if not r in RIVER: return 0.0
	var top=TOPS[LANES[r].kind]
	return top-(sink_depth()*(top+.25) if r==SINKING else 0.0)

static func column_x(c):
	return (c-3)*COLUMN

static func snap(px):
	return clampf(roundf(px/COLUMN)*COLUMN,-EDGE,EDGE)

# The bank gap in reach of this spot, or -1.
static func slot_near(px):
	for c in SLOTS:
		if absf(px-column_x(c))<SLOT_REACH: return c
	return -1

static func row_z(r):
	return -r*ROW

func comrade_spot():
	return Vector3(0,0,row_z(COMRADE_ROW)-.2)

func target_spot():
	return comrade_spot()

# --- Grades -------------------------------------------------------------------------------

func live_grade():
	if arcade.endless: return arcade.grade()
	return 3 if arcade.t<=CRIT_TIME else (2 if arcade.t<=HIT_TIME else (1 if arcade.t<GLANCE_TIME else 0))

func tier_progress(_tier):
	return 0.0

# The bar runs down to the last moment for a Crit, then for a Hit, then a Glance.
func timer_share():
	if arcade.endless: return 1.0
	var from=0.0
	for until in [CRIT_TIME,HIT_TIME,GLANCE_TIME]:
		if arcade.t<=until: return (until-arcade.t)/(until-from)
		from=until
	return 0.0

func timer_color():
	return arcade.RESULT_COLORS[live_grade()]

func on_timeout():
	arcade.stop(0)

func levels():
	return arcade.endless

# One crossing clears a level.
func level_need():
	return 1

# Endless play has no clock: only a hazard ends it.
func time_limit():
	return INF if arcade.endless else LIMIT

# A fresh field, quicker than the last, with the healer back at the near end.
func on_level_up():
	var rng=arcade.rng
	for r in LANES: phases[r]=rng.randf()*LOOP
	lane_pace=minf(1.0+LEVEL_PACE*level,PACE_CAP)
	afloat=maxf(AFLOAT-AFLOAT_STEP*level,AFLOAT_LEAST)
	sink_phase=rng.randf_range(0.0,afloat)
	reached=false
	row=START
	x=0.0
	furthest=START
	hop={}
	queued=""
	hurt_left=0.0
	respawn_left=RESPAWN
	follow(1.0)
	if scene: scene.new_field()

# A healing Crit isn't a lethal one, so it keeps its star.
func result_icon(tier):
	return ["miss","shield","heal","star"][tier]

# How far across the healer is now, in rows, out of the whole crossing: it drops back
# when they're sent back.
func draw_score():
	var across=BANK if reached else row
	arcade.text_at("%d/%d"%[across,BANK],226,92,36,arcade.MILK)
	draw_level_tag(226)

func rehearse(tier):
	arcade.t=[GLANCE_TIME-.5,HIT_TIME+.5,CRIT_TIME-.5,1.0][tier]
	if tier==3:
		row=RIVER[1]
		x=piece_x(row,0)
	follow(1.0)

# --- The round ------------------------------------------------------------------------------

func hop_progress():
	return 1.0-hop.left/HOP if hop else 1.0

# The row whose dangers the healer is in: a hop counts once it's half way.
func danger_row():
	if hop and hop_progress()>=.5: return hop.to_row
	return row

func update(dt,step):
	respawn_left=maxf(0.0,respawn_left-step)
	if hurt_left>0:
		hurt_left-=step
		if hurt_left<=0:
			# In endless play the first hazard ends the run, once the hit has shown.
			if arcade.endless:
				# Held at the end of the hit, under the water or thrown back.
				hurt_left=.001
				arcade.stop()
				return
			row=hurt_to[0]
			x=hurt_to[1]
		follow(dt)
		return
	if hop and hop.has("spiked") and hop_progress()>=SPIKED_AT:
		spike()
		follow(dt)
		return
	if hop:
		# Hopping aside on a float, the float carries the hop along.
		if hop.from_row==hop.to_row and row in RIVER:
			hop.from_x+=lane_speed(row)*step
			hop.to_x+=lane_speed(row)*step
		hop.left-=step
		if hop.left<=0: land()
	elif row in RIVER:
		# Carried along, but no further than the edge of the field: there the healer stays
		# put as the float slides on from under them, and falls in once it's gone.
		x=clampf(x+lane_speed(row)*step,-EDGE,EDGE)
		if float_at(row,x)<0: dunk()
	if arcade.result<0 and barrel_near(danger_row(),hero_x()): knock()
	if arcade.result<0 and not hop and queued and respawn_left<=0:
		var next=queued
		queued=""
		move(next)
	follow(dt)

func hero_x():
	return lerpf(hop.from_x,hop.to_x,hop_progress()) if hop else x

func land():
	row=hop.to_row
	x=hop.to_x
	hop={}
	furthest=maxi(furthest,row)
	if row==BANK:
		arrive()
		return
	if row in RIVER:
		if float_at(row,x)<0:
			dunk()
			return
		arcade.cue.emit("step",.9)
	if scene: scene.landed()

func move(kind):
	if arcade.result>=0 or respawn_left>0: return
	if hop:
		queued=kind
		return
	var to_row=row
	var to_x=x
	if kind=="ahead":
		to_row=row+1
		if to_row==BANK:
			var slot=slot_near(x)
			# Straight into the stakes.
			if slot<0:
				hop={"from_row":row,"to_row":to_row,"from_x":x,"to_x":x,"left":HOP,"kind":kind,"spiked":true}
				arcade.fx.action=.2
				arcade.cue.emit("step",1.1)
				if scene: scene.hop(kind)
				return
			to_x=column_x(slot)
		elif not row in RIVER and not to_row in RIVER:
			to_x=snap(x)
	else:
		var side=-1 if kind=="left" else 1
		to_x=clampf(x+side*COLUMN,-EDGE,EDGE)
		if not row in RIVER: to_x=snap(to_x)
		if absf(to_x-x)<.01:
			bump()
			return
	hop={"from_row":row,"to_row":to_row,"from_x":x,"to_x":to_x,"left":HOP,"kind":kind}
	arcade.fx.action=.2
	arcade.cue.emit("step",1.1 if kind=="ahead" else 1.0)
	if scene: scene.hop(kind)

# Nowhere to go that way.
func bump():
	arcade.cue.emit("step",.6)
	if scene: scene.bump()

func knock():
	var at=view.project(hero_point()+Vector3.UP*.6)
	arcade.fx.obstacle_hit(at)
	arcade.fx.quake(.8)
	arcade.sound.emit("impact")
	knocks+=1
	hurt("knock",START,0.0)
	if scene: scene.knocked()

# Into the barricade's stakes: back to the strip of grass.
func spike():
	var at=view.project(hero_point()+Vector3.UP*.6)
	arcade.fx.obstacle_hit(at)
	arcade.fx.quake(.6)
	arcade.sound.emit("impact")
	spikes+=1
	hurt("spike",SAFE,snap(x))
	if scene: scene.knocked()

func dunk():
	var at=view.project(Vector3(hero_x(),0,row_z(row)))
	arcade.fx.burst(at,Color("8bd8fa"),16,.9)
	arcade.fx.wave(at,Color("e6f8ff"),120,.3,9)
	arcade.fx.quake(.35)
	arcade.sound.emit("miss")
	dunks+=1
	hurt("dunk",SAFE,snap(x))
	if scene: scene.dunked()

# The healer stays where they were hit for a moment, flashing white, then goes back.
func hurt(kind,r,px):
	hurt_at=hero_point()
	hurt_kind=kind
	hurt_left=HURT
	hurt_to=[r,px]
	arcade.fx.hit_flash=HURT
	hop={}
	queued=""
	combo=0
	respawn_left=HURT+RESPAWN

func hurting():
	return hurt_left>0

func arrive():
	reached=true
	var at=view.project(hero_point()+Vector3.UP*.8)
	arcade.fx.burst(at,arcade.MINT,14,1.0,"heart",Vector2(0,-80))
	arcade.cue.emit(REWARD,1.2)
	if arcade.endless:
		# A point, and Arcade's level check sets out the next field.
		arcade.award(at)
		return
	arcade.stop(live_grade())

# --- Where things are, for the rules and the scene -----------------------------------------

# The healer's feet.
func hero_point():
	if arcade.result>=0 and reached: return finish_point()
	if hurt_left>0:
		var u=1.0-hurt_left/HURT
		# A dunked healer goes under; a knocked one is thrown back a little.
		if hurt_kind=="dunk": return hurt_at+Vector3.DOWN*.7*u*u
		return hurt_at+Vector3(0,.25*sin(PI*u),.35*u)
	if not hop: return Vector3(x,footing(row),row_z(row))
	var u=hop_progress()
	# A hop into open water comes down to the water.
	var lands=not hop.to_row in RIVER or float_at(hop.to_row,hop.to_x)>=0
	var height=lerpf(footing(hop.from_row),footing(hop.to_row) if lands else 0.0,u)
	return Vector3(hero_x(),height+HOP_HEIGHT*sin(PI*u),lerpf(row_z(hop.from_row),row_z(hop.to_row),u))

# Where the healer kneels to heal: beside the comrade, on the near side.
func healing_spot():
	return comrade_spot()+Vector3(-.55,0,.75)

# Through the gap and across to the comrade, in a few quick strides.
func finish_point():
	var u=smoothstep(0.0,.42,arcade.finish_progress())
	var at=finish_from.lerp(healing_spot(),u)
	at.y+=.25*absf(sin(u*PI*3.0))*(1.0-u)
	return at

func follow(dt):
	var hero=hero_point()
	var want=Vector3(hero.x*SIDE_FOLLOW,EYE.y,hero.z+EYE.z)
	view.eye=view.eye.lerp(want,1.0-exp(-dt*FOLLOW)) if dt<1.0 else want

func on_stop():
	# Landing in a gap set x on it.
	finish_from=Vector3(x,0,row_z(BANK)) if reached else hero_point()
	# An endless run ends on a hazard, and the healer stays where it left them.
	hurt_left=.001 if arcade.endless and not reached and hurt_kind!="" else 0.0
	hop={}
	queued=""

func advance_finish(dt):
	super(dt)
	follow(dt)
	if reached and not healed and arcade.finish_progress()>=.45:
		healed=true
		var at=view.project(comrade_spot()+Vector3.UP*.5)
		arcade.fx.burst(at,arcade.MINT,18,1.1,"heart",Vector2(0,-110))
		arcade.fx.wave(at,Color("d8fff0"),150,.35,9)
		arcade.cue.emit(REWARD,1.0)
		if scene: scene.heal()

# --- Input: tap ahead, swipe aside ----------------------------------------------------------

# The tap that clears the start prompt only starts: a hop then could land the healer
# straight in front of a barrel.
func gesture(pos):
	if arcade.start_press: return
	var d=pos-arcade.press
	if arcade.swiped or d.length()<SWIPE: return
	arcade.swiped=true
	if absf(d.x)>absf(d.y): move("left" if d.x<0 else "right")
	# A swipe up is a hop ahead too. There's no going back.
	elif d.y<0: move("ahead")

func drag_to(p):
	gesture(p)

func release_at(p):
	if arcade.start_press: return
	gesture(p)
	if not arcade.swiped: move("ahead")

func focus_lost():
	arcade.down=false

# --- Drawing --------------------------------------------------------------------------------

# A healing bloom around the comrade as the round fades back to the map.
func draw_flourish(canvas,u):
	if not reached: return
	var bloom=smoothstep(.45,.85,u)
	if bloom<=0: return
	var p=view.project(comrade_spot()+Vector3.UP*.55)
	canvas.draw_circle(p,120*bloom,Color(canvas.MINT,.2*(1.0-u*.5)))
	canvas.draw_arc(p,120*bloom,0,TAU,64,Color(canvas.MINT.lightened(.3),.9),6,true)
	for i in 8:
		var q=p+Vector2.RIGHT.rotated(i*TAU/8-u*.8)*(80+50*bloom)
		canvas.icon("heal",q.x,q.y,.6*bloom,canvas.MILK)
