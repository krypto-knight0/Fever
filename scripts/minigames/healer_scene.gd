extends "res://scripts/minigames/grid_scene.gd"

# Healer and ally side by side up top, with a heart beating between them, over the two
# lanes the hearts fall down.
const FLOOR_Y=500.0
const WON_ROW_Y=575.0

func _init():
	healer_tint=true
	backdrop_color=Color("123e52")

func reward():
	stage.hero.play("Ranged_Magic_Raise",.39)
	stage.hero.player.queue("Idle_B")

func conclude():
	stage.hero.play("Ranged_Magic_Raise",.68)
	if arcade.result>0: stage.other.play("Cheering",.64)

func render():
	super()
	var t=arcade.t
	var fx=arcade.fx
	var other=stage.other
	stage.pose_at(stage.hero,252,FLOOR_Y,125,.91,.51)
	stage.pose_at(other,479,FLOOR_Y,204,(.93+arcade.flash*.25)*(.81 if other.k==1 else 1.0),-.47)
	for slot in 2:
		stage.prop("shape-cylinder",252+227*slot,FLOOR_Y+4,-36,188,24,172,Vector3(.24,0,0),Color("287784"))
		stage.shade_pool(252+227*slot+6,FLOOR_Y+23,-140,270,104,.70)
		stage.shade_pool(252+227*slot,FLOOR_Y-3,75,150,50)
	var u=arcade.finish_progress()
	var beat=pow(maxf(0,cos((t-game.beat_time(game.next_beat))*TAU*2.0*game.healer_tempo())),5)
	var size=63+beat*15+fx.pop*60
	var heart_pos=Vector2(360,FLOOR_Y-166+sin(t*4)*6).lerp(Vector2(479,FLOOR_Y-238),smoothstep(.0,.70,u))
	size+=48*sin(u*PI)
	stage.prop("heart",heart_pos.x,heart_pos.y,308,size,size*.92,33,Vector3(.06,.28*sin(t*3),.08),Color("ff796e"))
	# Endless play fills a fresh row each level.
	var first=game.row_start()
	for i in game.GOALS.back():
		var beat_i=first+i
		var color=Color("72f3be") if beat_i in fx.beats else (Color("f56a79") if beat_i<game.next_beat else Color("497784"))
		var extra=48*fx.pop if not fx.beats.is_empty() and beat_i==fx.beats.back() else 0.0
		var point=Vector2(90+i*45,WON_ROW_Y)
		if arcade.result>=0:
			if beat_i not in fx.beats: continue
			var f=smoothstep(.012*i,.52+.012*i,u)
			point=point.lerp(heart_pos,f)+Vector2(sin(i*1.7)*85,-152)*sin(f*PI)
			if f>=1.0: continue
		stage.prop("heart",point.x,point.y,292,34+extra,32+extra,18,Vector3(.1,.26*sin(i),0),color)
