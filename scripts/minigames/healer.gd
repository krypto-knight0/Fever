extends "res://scripts/minigames/minigame.gd"

# Tap the upper or lower pad as each heart crosses its line, on the beat.
const GOALS=[4,8,13]
const LIMIT=7.25
const FINISH_LENGTH=.78
const REWARD="heartbeat"
const FINISH_CUE="heartbeat"
const GOAL="Follow the gold hearts on the beat"
const CUE="Tap the top or bottom half"
const PC_CUE="Space to start  ·  W top  ·  S bottom"
const SCENE=preload("res://scripts/minigames/healer_scene.gd")
const PAD_Y=[391.0,1033.0]
const HEART_SPEED=306.0
const HEART_APPROACH=250.0
# The next round avoids opening with the same phrase.
static var rhythm=[]
var note_times=PackedFloat64Array()
var next_beat=0
var last_pad=-1

func prepare():
	make_rhythm()

func make_rhythm():
	var rng=arcade.rng
	# Repeat one short phrase, with both pads and no run longer than two beats.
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

func on_round_begin():
	arcade.on_beat_start.emit()

func on_entry_resumed():
	arcade.on_beat_start.emit()

func renders_before_start():
	return true

func music_tempo():
	return healer_tempo() if arcade.started else 1.0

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
	return (.115+arcade.skill*.009)*(note_times[i]-note_times[i-1])/.5

func heart_offset(i):
	return (beat_time(i)-arcade.t)*HEART_SPEED

func wrong_beat(pad):
	arcade.flawless=false
	last_pad=pad
	arcade.pulse_col=arcade.CORAL
	arcade.flash=.15
	arcade.fx.fail(Vector2(360,PAD_Y[pad]))
	arcade.cue.emit("step",.65)

func pulse(pad):
	if arcade.result>=0 or next_beat>=GOALS.back():
		return
	if absf(arcade.t-beat_time(next_beat))<=beat_window():
		var expected=rhythm[next_beat]
		next_beat+=1
		if pad==expected:
			last_pad=pad
			arcade.award(Vector2(360,PAD_Y[pad]))
		else:
			wrong_beat(pad)
		if next_beat==GOALS.back(): arcade.stop()
	elif arcade.t>.38:
		wrong_beat(pad)

func update(_dt,_step):
	while next_beat<GOALS.back() and arcade.t>beat_time(next_beat)+beat_window():
		wrong_beat(rhythm[next_beat])
		next_beat+=1
	if next_beat==GOALS.back():
		arcade.stop()

func press_at(p):
	pulse(0 if p.y<700 else 1)

func accepts_key(key):
	return key in [KEY_W,KEY_S,KEY_SPACE]

func key_pressed(key,_dir):
	if key!=KEY_SPACE: pulse(0 if key==KEY_W else 1)

func result_icon(tier):
	return "heal" if tier==2 else super(tier)

func draw_flourish(canvas,u):
	var bloom=smoothstep(.16,.74,u)
	if bloom<=0: return
	var p=Vector2(479,674)
	var tint=canvas.MINT if arcade.result>0 else canvas.ICE
	canvas.draw_circle(p,152*bloom,Color(tint,.21))
	canvas.draw_arc(p,152*bloom,0,TAU,68,Color(tint.lightened(.28),.93),7,true)
	for i in 9:
		var q=p+Vector2.RIGHT.rotated(i*TAU/9-u*.65)*(100+61*bloom)
		canvas.icon("heal",q.x,q.y,.66*bloom,canvas.MILK)

func draw():
	# Each half of the screen is a touch target. Hearts cross the white
	# center line in sync with the music.
	for pad in 2:
		var y_pad=PAD_Y[pad]
		var active=next_beat<GOALS.back() and pad==rhythm[next_beat]
		var accent=arcade.GOLD if active else Color("518691")
		if pad==last_pad and arcade.flash>0: accent=arcade.pulse_col
		var distance=absf(beat_time(next_beat)-arcade.t)
		var power=clampf(1-distance/.24,0,1) if active else 0.0
		arcade.box(55,y_pad-81,610,162,accent,42)
		arcade.box(61,y_pad-75,598,150,Color("164155") if active else Color("133747"),37)
		var zone=beat_window()*HEART_SPEED
		arcade.box(360-zone,y_pad-70,zone*2,140,Color(accent,.28+power*.37),16)
		for side in [-1,1]:
			var x_mark=360+side*zone
			arcade.stroke([Vector2(x_mark,y_pad-50),Vector2(x_mark,y_pad+50)],Color(accent,.7),4)
		var d=-1 if pad==0 else 1
		var tip=Vector2(360,y_pad+d*(99+power*11))
		arcade.stroke([tip+Vector2(-23,0),tip+Vector2(0,15*d),tip+Vector2(23,0)],accent,10)
		arcade.stroke([Vector2(360,y_pad-54),Vector2(360,y_pad+54)],arcade.MILK,5)
		if arcade.keyboard or (not arcade.started and OS.has_feature("pc")):
			arcade.text_at("W" if not pad else "S",110,y_pad,36,accent)
		for i in range(next_beat,GOALS.back()):
			if rhythm[i]!=pad: continue
			var offset=heart_offset(i)
			if offset>HEART_APPROACH: break
			var p=Vector2(360+offset,y_pad)
			var radius=30+power*8 if i==next_beat else 26
			var color=arcade.GOLD if i==next_beat else Color("89d7cb")
			for layer in 2:
				var r=radius+(5 if layer==0 else 0)
				var tint=arcade.INK if layer==0 else color
				for side in [-1,1]:
					arcade.draw_circle(p+Vector2(side*.44,-.23)*r,r*.57,tint,true,-1,true)
				arcade.shape([p+Vector2(-.94,.05)*r,p+Vector2(.94,.05)*r,p+Vector2(0,1.02)*r],tint)
			arcade.draw_circle(p+Vector2(-.48,-.4)*radius,5,arcade.MILK)
	if arcade.flash>0 and last_pad>=0:
		arcade.icon("heal" if arcade.pulse_col==arcade.MINT else "miss",360,PAD_Y[last_pad],1.6,arcade.pulse_col)
