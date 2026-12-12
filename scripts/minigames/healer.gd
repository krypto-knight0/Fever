extends "res://scripts/minigames/minigame.gd"

# Hearts fall down two lanes, left and right. Tap that half of the screen as each heart
# reaches its pad, on the beat.
const GOALS=[4,8,13]
const LIMIT=7.25
const FINISH_LENGTH=.78
const REWARD="heartbeat"
const FINISH_CUE="heartbeat"
const GOAL="Follow the gold hearts on the beat"
const CUE="Tap the left or right half"
const SCENE=preload("res://scripts/minigames/healer_scene.gd")
# Each lane's middle, and the line its hearts are tapped on.
const LANE_X=[200.0,520.0]
const LANE_WIDTH=268.0
const HIT_Y=1165.0
# Hearts fall this fast, and come into sight this far above the pad.
const HEART_SPEED=500.0
const HEART_APPROACH=530.0
# The top of the lanes, just under the healer and the row of hearts won.
const LANE_TOP=HIT_Y-HEART_APPROACH-40.0
# The next round avoids opening with the same phrase.
static var rhythm=[]
var note_times=PackedFloat64Array()
var next_beat=0
var last_pad=-1

func prepare():
	make_rhythm()

func make_rhythm():
	var rng=arcade.rng
	# Repeat one short phrase, with both lanes and no run longer than two beats.
	var patterns=[[0,1,1],[0,0,1],[0,1,0],[0,0,1,1],[0,1,1,0],[0,1,0,0,1],[0,1,1,0,1]]
	var pattern=patterns[rng.randi_range(0,patterns.size()-1)]
	var flip=rng.randi_range(0,1)
	if rhythm and rhythm.slice(0,pattern.size())==pattern.map(func(p): return p^flip):
		flip=1-flip
	rhythm.clear()
	note_times.clear()
	for i in GOALS.back():
		rhythm.append(pattern[i%pattern.size()]^flip)
		note_times.append(1.0+i*.5)

# --- Endless Practice -----------------------------------------------------------------
# The hearts never run out: a new phrase joins on before the last one ends. Every
# GOALS.back() hearts is a level, and each level is quicker, to a cap. One wrong or
# missed beat ends the run, as it would lose a Crit. The clock never runs out.
const LEVEL_RATE=1.75
const LEVEL_STEP=.15
const RATE_CAP=2.35
# The narrowest beat window, in seconds, however quick the hearts.
const WINDOW_FLOOR=.06
# Phrases are added while fewer than this many hearts are left.
const AHEAD=10

# How many hearts there are so far.
func heart_count():
	return rhythm.size()

# The beat this level's row of won hearts starts at.
func row_start():
	return level*GOALS.back() if arcade.endless else 0

func level_rate(l):
	return minf(LEVEL_RATE+LEVEL_STEP*l,RATE_CAP)

func extend_rhythm():
	var rng=arcade.rng
	var patterns=[[0,1,1],[0,0,1],[0,1,0],[0,0,1,1],[0,1,1,0],[0,1,0,0,1],[0,1,1,0,1]]
	var pattern=patterns[rng.randi_range(0,patterns.size()-1)]
	var flip=rng.randi_range(0,1)
	var n=rhythm.size()
	# No run of three in one lane where the phrases meet.
	if n>=2 and rhythm[n-1]==rhythm[n-2] and (pattern[0]^flip)==rhythm[n-1]: flip=1-flip
	var gap=note_times[n-1]-note_times[n-2]
	for i in GOALS.back():
		rhythm.append(pattern[i%pattern.size()]^flip)
		note_times.append(note_times[-1]+gap)

func level_cleared():
	level+=1
	tighten_hearts(level_rate(level))
	arcade.fx.ding()
	arcade.cue.emit("point",1.5)

func draw_score():
	super()
	if arcade.endless: arcade.text_at("Lv "+str(level+1),198,122,18,arcade.ICE)

func on_round_begin():
	arcade.on_beat_start.emit()

func on_entry_resumed():
	arcade.on_beat_start.emit()

func renders_before_start():
	return true

func music_tempo():
	return healer_tempo()*arcade.ease_pace() if arcade.started else 1.0

func score_pitch():
	return [1.0,1.125,1.25,1.5][(next_beat-1)%4]

func score_fx(p):
	var fx=arcade.fx
	fx.ripple(p)
	fx.beats.append(next_beat-1)
	for i in 6:
		var d=Vector2.RIGHT.rotated(i*PI/3+fx.clock)
		fx.burst(p+d*30,fx.MINT,1,.22,"heart",d*116+Vector2(0,-91))

func on_grade_up():
	if arcade.grade()<3: tighten_hearts(1.25 if arcade.grade()==1 else 1.75)

func tighten_hearts(rate):
	# Keep every heart already on screen on its original trajectory.
	for i in range(maxi(1,next_beat),note_times.size()):
		var due=note_times[i-1]+.5/rate
		if (due-arcade.t)*HEART_SPEED>HEART_APPROACH:
			note_times[i]=due

func beat_time(i):
	return note_times[clampi(i,0,note_times.size()-1)]

func healer_tempo():
	for i in range(1,note_times.size()):
		if arcade.t<note_times[i]: return .5/(note_times[i]-note_times[i-1])
	return .5/(note_times[-1]-note_times[-2])

func beat_window():
	var i=clampi(next_beat,1,note_times.size()-1)
	var window=(.115+arcade.skill*.009)*(note_times[i]-note_times[i-1])/.5
	return maxf(WINDOW_FLOOR,window) if arcade.endless else window

# How far above its pad a heart is.
func heart_offset(i):
	return (beat_time(i)-arcade.t)*HEART_SPEED

func pad_point(pad):
	return Vector2(LANE_X[pad],HIT_Y)

func wrong_beat(pad):
	arcade.flawless=false
	last_pad=pad
	arcade.pulse_col=arcade.CORAL
	arcade.flash=.15
	arcade.fx.fail(pad_point(pad))
	arcade.cue.emit("step",.65)
	if arcade.endless: arcade.stop()

func pulse(pad):
	if arcade.result>=0 or next_beat>=heart_count():
		return
	if absf(arcade.t-beat_time(next_beat))<=beat_window():
		var expected=rhythm[next_beat]
		next_beat+=1
		if pad==expected:
			last_pad=pad
			arcade.award(pad_point(pad))
			if arcade.endless and next_beat%GOALS.back()==0: level_cleared()
		else:
			wrong_beat(pad)
		if next_beat==heart_count(): arcade.stop()
	elif arcade.t>.38:
		wrong_beat(pad)

func update(_dt,_step):
	if arcade.endless:
		while heart_count()-next_beat<AHEAD: extend_rhythm()
	while arcade.result<0 and next_beat<heart_count() and arcade.t>beat_time(next_beat)+beat_window():
		wrong_beat(rhythm[next_beat])
		next_beat+=1
	if next_beat==heart_count():
		arcade.stop()

func press_at(p):
	pulse(0 if p.x<360 else 1)

func result_icon(tier):
	# A healing Crit isn't a lethal one, so it keeps its star.
	return ["miss","shield","heal","star"][tier]

func draw_flourish(canvas,u):
	var bloom=smoothstep(.16,.74,u)
	if bloom<=0: return
	var p=Vector2(479,371)
	var tint=canvas.MINT if arcade.result>0 else canvas.ICE
	canvas.draw_circle(p,152*bloom,Color(tint,.21))
	canvas.draw_arc(p,152*bloom,0,TAU,68,Color(tint.lightened(.28),.93),7,true)
	for i in 9:
		var q=p+Vector2.RIGHT.rotated(i*TAU/9-u*.65)*(100+61*bloom)
		canvas.icon("heal",q.x,q.y,.66*bloom,canvas.MILK)

func draw_heart(p,radius,color,alpha):
	for layer in 2:
		var r=radius+(5 if layer==0 else 0)
		var tint=Color(arcade.INK if layer==0 else color,alpha)
		for side in [-1,1]:
			arcade.draw_circle(p+Vector2(side*.44,-.23)*r,r*.57,tint,true,-1,true)
		arcade.shape([p+Vector2(-.94,.05)*r,p+Vector2(.94,.05)*r,p+Vector2(0,1.02)*r],tint)
	arcade.draw_circle(p+Vector2(-.48,-.4)*radius,5,Color(arcade.MILK,alpha))

func draw():
	# Each half of the screen is a touch target. Hearts fall down its lane and cross the
	# white line on its pad in sync with the music.
	var half=LANE_WIDTH*.5
	for pad in 2:
		var x=LANE_X[pad]
		var active=next_beat<heart_count() and pad==rhythm[next_beat]
		var accent=arcade.GOLD if active else Color("518691")
		if pad==last_pad and arcade.flash>0: accent=arcade.pulse_col
		var distance=absf(beat_time(next_beat)-arcade.t)
		var power=clampf(1-distance/.24,0,1) if active else 0.0
		# The lane the hearts fall down, see-through so the grid glows behind it.
		arcade.box(x-half+14,LANE_TOP,LANE_WIDTH-28,HIT_Y-LANE_TOP,Color("0d2c3b",.55),40)
		arcade.stroke([Vector2(x,LANE_TOP+30),Vector2(x,HIT_Y-81)],Color(accent,.22),4)
		# The pad at its foot.
		arcade.box(x-half,HIT_Y-81,LANE_WIDTH,162,accent,42)
		arcade.box(x-half+6,HIT_Y-75,LANE_WIDTH-12,150,Color("164155") if active else Color("133747"),37)
		var zone=beat_window()*HEART_SPEED
		arcade.box(x-half+11,HIT_Y-zone,LANE_WIDTH-22,zone*2,Color(accent,.28+power*.37),16)
		for side in [-1,1]:
			var y_mark=HIT_Y+side*zone
			arcade.stroke([Vector2(x-half+30,y_mark),Vector2(x+half-30,y_mark)],Color(accent,.7),4)
		var tip=Vector2(x,HIT_Y+99+power*11)
		arcade.stroke([tip+Vector2(-23,0),tip+Vector2(0,15),tip+Vector2(23,0)],accent,10)
		arcade.stroke([Vector2(x-half+24,HIT_Y),Vector2(x+half-24,HIT_Y)],arcade.MILK,5)
		for i in range(next_beat,heart_count()):
			if rhythm[i]!=pad: continue
			var offset=heart_offset(i)
			if offset>HEART_APPROACH: break
			var radius=30+power*8 if i==next_beat else 26
			var color=arcade.GOLD if i==next_beat else Color("89d7cb")
			# Each heart fades in as it drops into sight.
			draw_heart(Vector2(x,HIT_Y-offset),radius,color,smoothstep(HEART_APPROACH,HEART_APPROACH-70,offset))
	if arcade.flash>0 and last_pad>=0:
		var p=pad_point(last_pad)
		arcade.icon("heal" if arcade.pulse_col==arcade.MINT else "miss",p.x,p.y,1.6,arcade.pulse_col)
