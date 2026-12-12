extends Node

const Settings=preload("res://scripts/settings.gd")
var tracks=[]
var effects={}
var channels=[]
var channel=0
var arcade=false
# The music outside the minigames, as a place in THEMES.
var theme=0
# The battle map's, the minigames', the title and Rogue map's, and a boss battle's.
const THEMES=["meadow","rush","trail","boss"]
# What each class sounds like on the move.
const GAITS=["foot","trot","flap","foot","foot","foot"]

func sync_beat():
	tracks[1].play(0.0)

func _ready():
	for name in THEMES:
		var player=AudioStreamPlayer.new()
		player.stream=load("res://audio/"+name+".wav")
		player.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		player.stream.loop_end=int(player.stream.get_length()*player.stream.mix_rate)
		add_child(player)
		player.volume_db=-70
		player.play()
		tracks.append(player)
	for name in ["select","step","go","hit","crit","point","miss","win","lose",
			"slice","hoof","wing","release","crystal","heartbeat","score","impact","rise",
			"foot","trot","flap","heal","turn","enemy","fall","spark","rumble","pop","coin","deny","whoosh"]:
		effects[name]=load("res://audio/"+name+".wav")
	# Enough that a run of steps doesn't cut off a longer sound.
	for i in 12:
		var player=AudioStreamPlayer.new()
		add_child(player)
		channels.append(player)

func fx(id,pitch=1.0):
	if Settings.values.effects<=0:
		return
	channel=(channel+1)%channels.size()
	var player=channels[channel]
	player.stream=effects[id]
	player.volume_db=Settings.loudness(-6.0,Settings.values.effects)
	player.pitch_scale=pitch
	player.play()

# One tile's worth of moving for this class, never quite the same twice.
func stride(k,pitch=1.0):
	fx(GAITS[k],pitch*randf_range(.92,1.08))

# Changes the music outside the minigames. A tune that had gone quiet starts over.
func play_theme(i):
	if i==theme: return
	theme=i
	if tracks[i].volume_db<=-60: tracks[i].play(0.0)

func _process(dt):
	var playing=1 if arcade else theme
	for i in tracks.size():
		var level=Settings.loudness(-9.0,Settings.values.music) if playing==i else Settings.SILENCE
		tracks[i].volume_db=move_toward(tracks[i].volume_db,level,dt*90)

func _exit_tree():
	for player in tracks+channels:
		player.stop()
		player.stream=null
	tracks.clear()
	channels.clear()
	effects.clear()
