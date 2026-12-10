extends Node

const Settings=preload("res://scripts/settings.gd")
var tracks=[]
var effects={}
var channels=[]
var channel=0
var arcade=false

func sync_beat():
	tracks[1].play(0.0)

func _ready():
	for name in ["meadow","rush"]:
		var player=AudioStreamPlayer.new()
		player.stream=load("res://audio/"+name+".wav")
		player.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		player.stream.loop_end=int(player.stream.get_length()*player.stream.mix_rate)
		add_child(player)
		player.volume_db=-70
		player.play()
		tracks.append(player)
	for name in ["select","step","go","hit","crit","point","miss","win","lose",
			"slice","hoof","wing","release","crystal","heartbeat","score","impact","rise"]:
		effects[name]=load("res://audio/"+name+".wav")
	for i in 7:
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

func _process(dt):
	for i in tracks.size():
		var level=Settings.loudness(-9.0,Settings.values.music) if int(arcade)==i else Settings.SILENCE
		tracks[i].volume_db=move_toward(tracks[i].volume_db,level,dt*90)

func _exit_tree():
	for player in tracks+channels:
		player.stop()
		player.stream=null
	tracks.clear()
	channels.clear()
	effects.clear()
