extends "res://scripts/minigames/archery_scene.gd"

# Over the warrior's shoulder into a clearing in a real 3D meadow, ringed by groves,
# with hills and mountains beyond. Shields fly on a touch plane in front of both
# fighters, where the swipe meets them.
const Aura=preload("res://scripts/element_aura.gd")
var auras=[]
var swing_arc
var opponent_meshes=[]
var opponent_flashing=false
var meadow_blades
# Shields of the enemy's own element's light, shared with the second infantry game.
const RUNE=preload("res://scripts/shaders/rune_shield.gdshader")
# Their half height, in world units, at full scale.
const RUNE_SIZE=.52
const HALVES_TIME=.32
var rune_mesh=QuadMesh.new()
var runes=[]
var runes_used=0
# Shields just cut: where, when, how big, the way their top faces and the way of the cut.
var cuts=[]

func _init():
	sky_color=Color("ffdb9e")
	sky_top=Color("6aa6dc")
	mist_color=Color("ffe5bc")
	cloud_shadow=Color("edb99e")
	cloud_light=Color("fff9e6")
	far_target=14.0
	grass_reach=22.0

func build():
	super()
	rune_mesh.size=Vector2.ONE*2.0*1.6*RUNE_SIZE
	rune_mesh.subdivide_width=9
	rune_mesh.subdivide_depth=9

func new_rune():
	var node=MeshInstance3D.new()
	node.mesh=rune_mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override=ShaderMaterial.new()
	node.material_override.shader=RUNE
	return node

func paint_rune(rune,colors):
	var look=rune.material_override
	look.set_shader_parameter("hot",colors[0])
	look.set_shader_parameter("tint",colors[1])
	look.set_shader_parameter("dark",colors[2])
	look.set_shader_parameter("element",arcade.victim.e)

# Another shield of light, whole, with its top facing `way` (y up).
func next_rune(way,clock):
	if runes_used==runes.size():
		runes.append(new_rune())
		add_child(runes.back())
	var rune=runes[runes_used]
	runes_used+=1
	rune.show()
	paint_rune(rune,Aura.shield_colors(arcade.victim.e))
	var look=rune.material_override
	look.set_shader_parameter("way",way)
	look.set_shader_parameter("clock",clock)
	look.set_shader_parameter("marked",false)
	look.set_shader_parameter("ring",0.0)
	look.set_shader_parameter("keep",Vector2.ZERO)
	look.set_shader_parameter("fade",1.0)
	look.render_priority=0
	return rune

func hide_spare_runes():
	for i in range(runes_used,runes.size()): runes[i].hide()

# What a cut shield's place is measured from.
func cut_origin():
	return Vector3.ZERO

# The two halves of each cut shield fall away from the cut, turning as they go.
func place_halves():
	cuts=cuts.filter(func(each): return arcade.fx.clock-each.since<=HALVES_TIME)
	for each in cuts:
		var age=arcade.fx.clock-each.since
		var along=each.along
		for half in [-1,1]:
			var off=along.orthogonal()*half
			var rune=next_rune(each.way,each.clock+age)
			if each.has("colors"): paint_rune(rune,each.colors)
			var fly=1.0-exp(-age*7.0)
			var away=Vector3(off.x,off.y,0)*.95*fly+Vector3(along.x,along.y,0)*.3*fly+Vector3.DOWN*2.2*age*age
			var turn=Basis(Vector3(along.x,along.y,0),half*age*3.4)*Basis(Vector3.BACK,half*age*1.1)
			rune.transform=Transform3D(turn.scaled(Vector3.ONE*each.size),cut_origin()+each.at+away*each.size)
			var look=rune.material_override
			look.set_shader_parameter("marked",each.marked)
			look.set_shader_parameter("keep",off)
			look.set_shader_parameter("fade",1.0-smoothstep(.35,1.0,age/HALVES_TIME))

func plant_land():
	super()
	meadow_blades=patches[0]

# Every pack effect the warrior can play, the shields of light, and the flash.
func warm():
	super()
	warm_powers()

func warm_powers():
	var x=-1.6
	for path in Aura.SCENES:
		var fx=Aura.pack(path).instantiate()
		if fx is VFXControllerBB: fx.one_shot=true
		warm_prop(fx,Vector3(x,2.6,2.5),.3)
		if fx is VFXControllerBB: fx.play()
		burst_now(fx)
		x+=.64
	warm_runes()
	warm_material(stage.white_flash,Vector3(.4,3.4,2.5))

# A one-shot times its parts over its length. This starts them all together.
func burst_now(fx):
	for p in fx.find_children("*","GPUParticles3D",true,false):
		p.visible=true
		p.emitting=true

func warm_runes():
	for i in 2:
		var rune=new_rune()
		rune.material_override.set_shader_parameter("keep",Vector2(i,0))
		rune.material_override.set_shader_parameter("ring",.5)
		warm_prop(rune,Vector3(i*1.2-.6,3.0,2.5),.6)

func enter():
	super()
	cuts.clear()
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
	cuts.clear()
	auras.clear()
	swing_arc=null
	opponent_meshes.clear()
	opponent_flashing=false

func grade_changed(tier,_tint):
	for aura in auras: aura.set_grade(tier)

func show_off():
	swing()
	auras[0].flare(3)
	if auras[0].burst: burst_now(auras[0].burst)

func swing():
	Aura.paint(swing_arc,arcade.player.e)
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
	Aura.paint(swing_arc,arcade.player.e)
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
	runes_used=0
	place_halves()
	if arcade.result<0: place_shields()
	hide_spare_runes()

func place_shields():
	# The touch plane sits in front of both actors, including during a slice.
	var pixels=game.view.pixels(game.TOUCH_DEPTH)
	for o in game.items:
		var at=game.touch_point(o[0])
		if o[2]<0:
			stage.place("saw",at,Basis.from_euler(Vector3(.1,.1,-arcade.t*4.2)),Vector3(128,128,33)/pixels,Color("82364c"))
		else:
			var rune=next_rune(top_of(o),arcade.fx.clock+o[2]*2.1)
			rune.transform=Transform3D(Basis(Vector3.UP,.35*sin(arcade.t*5+o[2])).scaled(Vector3.ONE*rune_scale()),at)

# The way a flying shield's top faces: it rocks as it goes.
func top_of(o):
	return Vector2.UP.rotated(PI+.31*sin(arcade.t*4+o[0].x*.012))

func rune_scale():
	return game.slice_size()*.6/game.view.pixels(game.TOUCH_DEPTH)/RUNE_SIZE

func break_shield(o,stroke):
	var way=stroke.normalized()
	cuts.append({"at":game.touch_point(o[0]),"since":arcade.fx.clock,"clock":arcade.fx.clock+o[2]*2.1,"size":rune_scale(),"way":top_of(o),"along":Vector2(way.x,-way.y),"marked":false})
