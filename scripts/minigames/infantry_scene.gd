extends "res://scripts/minigames/meadow_scene.gd"

# Over the warrior's shoulder, with the shields flying at the touch plane.
const Aura=preload("res://scripts/power_aura.gd")
var auras=[]
var axe_sparks
var opponent_meshes=[]
var opponent_flashing=false

func _init():
	sky_color=Color("ffdb9e")
	mist_color=Color("ffe5bc")
	cloud_shadow=Color("edb99e")
	cloud_light=Color("fff9e6")

func enter():
	super()
	set_clearing(718.0)

func actors_ready():
	var hero=stage.hero
	stage.hero_meshes=hero.find_children("*","MeshInstance3D",true,false)
	var edge=Aura.new()
	hero.weapon.add_child(edge)
	edge.position=Vector3(-.30,.70,0)
	var shoulder=Aura.new()
	hero.add_child(shoulder)
	shoulder.position=Vector3(-.18,1.62,-.26)
	shoulder.scale=Vector3.ONE*1.28
	auras.assign([edge,shoulder])
	axe_sparks=preload("res://scripts/axe_sparks.gd").new()
	axe_sparks.blade=edge
	hero.add_child(axe_sparks)
	opponent_meshes=stage.other.find_children("*","MeshInstance3D",true,false)

func leave():
	auras.clear()
	axe_sparks=null
	opponent_meshes.clear()
	opponent_flashing=false

func grade_changed(tier,tint):
	for aura in auras: aura.set_grade(tier,tint)

func swing():
	axe_sparks.swing(arcade.RESULT_COLORS[arcade.current_grade()])
	stage.hero.play("Melee_1H_Attack_Slice_Horizontal" if arcade.score%2 else "Melee_1H_Attack_Chop",.35)
	stage.hero.player.queue("Idle_A")

func reward():
	stage.other.play("Hit_B",.29)
	stage.other.player.queue("Melee_Blocking")
	if game.swipe_hits>=2:
		axe_sparks.combo(game.swipe_hits,arcade.RESULT_COLORS[arcade.current_grade()])
		auras[0].flare(game.swipe_hits)

func conclude():
	stage.other.show()
	if stage.other.player.current_animation!="Hit_B":
		stage.other.play("Melee_Blocking")
	axe_sparks.swing(arcade.RESULT_COLORS[arcade.result],.86)
	stage.hero.play("Melee_1H_Attack_Slice_Horizontal",.86)

func flash_opponent():
	var cuts=arcade.fx.cuts
	var shield_hit=not cuts.is_empty() and cuts.back()[3]<.12
	if shield_hit!=opponent_flashing:
		opponent_flashing=shield_hit
		for part in opponent_meshes:
			part.material_overlay=stage.white_flash if shield_hit else null

func render():
	flash_opponent()
	super()
	var dash=smoothstep(.0,.61,arcade.finish_progress())
	var enemy_x=410+57*dash
	var ground=718+276*dash
	var scale_factor=1.04+.81*dash
	set_clearing(ground)
	meadow_edges()
	stage.prop("shape-cylinder",enemy_x,ground,45,190*scale_factor,8,54*scale_factor,Vector3(1.52,0,0),Color("a77550"))
	stage.shade_figure(enemy_x,ground,60,172*scale_factor)
	stage.pose_at(stage.other,enemy_x,ground,215,scale_factor*(.83 if stage.other.k==1 else 1.0),-.40)
	stage.pose_at(stage.hero,57+46*dash,1562-45*dash,710,3.12,2.62-.34*dash)
	if arcade.result>=0: return
	# The touch plane sits in front of both actors, including during a slice.
	for o in game.items:
		if o[2]<0:
			stage.prop("saw",o[0].x,o[0].y,1320,128,128,33,Vector3(.1,.1,-arcade.t*4.2),Color("82364c"))
		else:
			var p=o[0]
			var d=game.slice_size()
			var tilt=.31*sin(arcade.t*4+p.x*.012)
			var round_shield=o[2]==1
			var id="Skeleton_Shield_Small_A" if round_shield else "shield_badge"
			stage.prop(id,p.x,p.y,1320,d,d if round_shield else d*1.12,d*.24,Vector3(-.1,.35*sin(arcade.t*5+o[2]),tilt))
