extends "res://scripts/minigames/archery_scene.gd"

# Over the warrior's shoulder into a clearing in a real 3D meadow, ringed by groves,
# with hills and mountains beyond. Shields fly on a touch plane in front of both
# fighters, where the swipe meets them.
const Aura=preload("res://scripts/element_aura.gd")
var auras=[]
var swing_arc
var opponent_meshes=[]
var opponent_flashing=false
var shines=[]
var shines_used=0
var meadow_blades

func _init():
	sky_color=Color("ffdb9e")
	sky_top=Color("6aa6dc")
	mist_color=Color("ffe5bc")
	cloud_shadow=Color("edb99e")
	cloud_light=Color("fff9e6")
	far_target=14.0
	grass_reach=22.0

func plant_land():
	super()
	meadow_blades=patches[0]

# Every pack effect the warrior can play, and the shield glint and flash.
func warm():
	super()
	var x=-1.6
	for path in Aura.SCENES:
		var fx=load(path).instantiate()
		if fx is VFXControllerBB: fx.one_shot=true
		warm_prop(fx,Vector3(x,2.6,2.5),.3)
		if fx is VFXControllerBB: fx.play()
		x+=.64
	warm_prop(Aura.FrostCrust.new(),Vector3(x,2.6,2.5),.3).emitting=true
	var glint=ShaderMaterial.new()
	glint.shader=preload("res://scripts/shaders/shield_shine.gdshader")
	var shield=warm_material(StandardMaterial3D.new(),Vector3(-.4,3.4,2.5))
	shield.material_overlay=glint
	warm_material(stage.white_flash,Vector3(.4,3.4,2.5))

func enter():
	super()
	ground_material.set_shader_parameter("clearing",2.0)
	ground_material.set_shader_parameter("path_end",8.0)
	blur.set_shader_parameter("near_distance",16.0)
	blur.set_shader_parameter("far_distance",80.0)

func actors_ready():
	var hero=stage.hero
	stage.hero_meshes=hero.find_children("*","MeshInstance3D",true,false)
	# The aura on the axe takes the warrior's element for its shape.
	var edge=Aura.new()
	edge.element=arcade.player.e
	hero.weapon.add_child(edge)
	edge.position=Vector3(-.30,.70,0)
	auras.assign([edge])
	swing_arc=Aura.swing_arc()
	hero.add_child(swing_arc)
	swing_arc.position=Vector3(0,1.1,.4)
	opponent_meshes=stage.other.find_children("*","MeshInstance3D",true,false)

func leave():
	super()
	auras.clear()
	swing_arc=null
	opponent_meshes.clear()
	opponent_flashing=false

func grade_changed(tier,tint):
	for aura in auras: aura.set_grade(tier,tint)

func swing():
	Aura.paint(swing_arc,arcade.RESULT_COLORS[arcade.current_grade()])
	swing_arc.play()
	stage.hero.play("Melee_1H_Attack_Slice_Horizontal" if arcade.score%2 else "Melee_1H_Attack_Chop",.35)
	stage.hero.player.queue("Idle_A")

func reward():
	stage.other.play("Hit_B",.29)
	stage.other.player.queue("Melee_Blocking")
	if game.swipe_hits>=2:
		auras[0].flare(game.swipe_hits)

func conclude():
	stage.other.show()
	if stage.other.player.current_animation!="Hit_B":
		stage.other.play("Melee_Blocking")
	Aura.paint(swing_arc,arcade.RESULT_COLORS[arcade.result])
	swing_arc.play()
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

func place_scene():
	var dash=smoothstep(.0,.61,arcade.finish_progress())
	# At the end the enemy closes in on the warrior.
	var enemy=game.ground_point(game.ENEMY_SCREEN+Vector2(57,276)*dash)
	var hero_at=game.ground_point(game.HERO_SCREEN+Vector2(46,-45)*dash)
	var facing=enemy-hero_at
	pose_figure(stage.other,enemy,atan2(-facing.x,-facing.z),.95*(.83 if stage.other.k==1 else 1.0))
	contact_shadow(enemy,1.3,1.0)
	pose_figure(stage.hero,hero_at,atan2(facing.x,facing.z)-.26+.2*dash,.62)
	contact_shadow(hero_at,1.2,1.0)
	if arcade.result>=0: return
	shines_used=0
	# The touch plane sits in front of both actors, including during a slice.
	var pixels=game.view.pixels(game.TOUCH_DEPTH)
	for o in game.items:
		var at=game.touch_point(o[0])
		if o[2]<0:
			stage.place("saw",at,Basis.from_euler(Vector3(.1,.1,-arcade.t*4.2)),Vector3(128,128,33)/pixels,Color("82364c"))
		else:
			var p=o[0]
			var d=game.slice_size()
			var tilt=.31*sin(arcade.t*4+p.x*.012)
			var round_shield=o[2]==1
			var id="Skeleton_Shield_Small_A" if round_shield else "shield_badge"
			var shield=stage.place(id,at,Basis.from_euler(Vector3(-.1,.35*sin(arcade.t*5+o[2]),tilt)),Vector3(d,d if round_shield else d*1.12,d*.24)/pixels)
			shine(shield,shines_used)
			shines_used+=1

# A white glint and pulse over each shield, so they ask to be cut.
func shine(shield,i):
	while shines.size()<=i:
		var material=ShaderMaterial.new()
		material.shader=preload("res://scripts/shaders/shield_shine.gdshader")
		material.set_shader_parameter("seed",fposmod(shines.size()*.37,1.0))
		shines.append(material)
	var material=shines[i]
	var bounds=shield.mesh.get_aabb()
	material.set_shader_parameter("center",bounds.get_center())
	material.set_shader_parameter("extent",bounds.size*.5)
	material.set_shader_parameter("clock",arcade.t)
	shield.material_overlay=material
