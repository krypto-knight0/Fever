extends "res://scripts/minigames/infantry_scene.gd"

# Down a woodland path at dusk, behind the warrior, toward an enemy who throws shields
# of their own element's light. The land stands still and the warrior really runs
# through it.
const Bloom=preload("res://scripts/bloom.gd")
const SUNSET=Color("ffb184")
const DUSK=Color("a9b4ff")
# A shield's colors once it can be cut, whatever its element: violet, which is nobody's.
const READY=[Color("fbe6ff"),Color("bb3cff"),Color("42107c")]
const STRIDE=.32
# The outline closes over this long before the beat.
const RING_TIME=.62
# Grass further than this from the eye is too small to see.
const GRASS_SEEN=24.0
const SWINGS={"across":"Melee_1H_Attack_Slice_Horizontal","down":"Melee_1H_Attack_Chop","tilted":"Melee_1H_Attack_Slice_Diagonal"}
var day_light
var day_ambient
var day_strength
var thrown=0
var landed=false

func _init():
	sky_color=Color("ff9d72")
	sky_top=Color("3a3f8f")
	mist_color=Color("c98a94")
	cloud_shadow=Color("7c5a94")
	cloud_light=Color("ffc9a2")
	sun_glow=Color("ffb070")
	sun_direction=Vector3(-.24,.13,-.96)
	far_target=78.0
	grass_reach=76.0
	haze_near=26.0
	haze_far=260.0

func build():
	super()
	day_light=stage.light_source.light_color
	day_ambient=stage.env.ambient_light_color
	day_strength=stage.env.ambient_light_energy

# The warrior's powers are warmed by the first infantry game.
func warm_powers():
	warm_runes()

func enter():
	super()
	ground_material.set_shader_parameter("clearing",2.6)
	ground_material.set_shader_parameter("path_end",12.0)
	blur.set_shader_parameter("near_distance",50.0)
	blur.set_shader_parameter("far_distance",130.0)
	stage.light_source.light_color=SUNSET
	stage.light_source.light_energy=Settings.sun_energy(.62)
	stage.env.ambient_light_color=DUSK
	stage.env.ambient_light_energy=.42
	thrown=0
	landed=false

func leave():
	super()
	if not stage or not day_light: return
	stage.light_source.light_color=day_light
	stage.env.ambient_light_color=day_ambient
	stage.env.ambient_light_energy=day_strength

func actors_ready():
	super()
	# It plays once as it's made, so it stays out of sight until the first cut.
	swing_arc.hide()
	stage.hero.play("Running_A",STRIDE)
	stage.other.play("Melee_Blocking")

func show_off():
	for note in game.items.slice(0,2): cut(note)
	auras[0].flare(3)
	if auras[0].burst: burst_now(auras[0].burst)

func reward():
	if game.combo>0 and game.combo%5==0: auras[0].flare(2)

func cut(note):
	cuts.append({"at":game.shield_point(note,note.due-arcade.t)-game.view.eye,"since":arcade.fx.clock,"clock":arcade.fx.clock+note.due,"size":1.0,
		"way":top_facing(note),"along":Vector2(note.cut.x,-note.cut.y),"marked":true,"colors":READY})
	var way=note.cut
	var kind="across" if absf(way.x)>.9 else ("down" if absf(way.y)>.9 else "tilted")
	stage.hero.play(SWINGS[kind],.36,.03)
	stage.hero.player.queue("Running_A")
	Aura.paint(swing_arc,arcade.player.e)
	swing_arc.rotation.z=0.0 if kind=="across" else (PI*.5 if kind=="down" else PI*.25*signf(way.x*way.y))
	swing_arc.show()
	swing_arc.play()

func conclude():
	stage.hero.play("Melee_1H_Attack_Jump_Chop",game.FINISH_LENGTH*.95)
	stage.other.play("Melee_Blocking")

func land_blow():
	landed=true
	Aura.paint(swing_arc,arcade.player.e)
	swing_arc.rotation.z=PI*.25
	swing_arc.show()
	swing_arc.play()
	if arcade.result>0:
		auras[0].flare(3)
		stage.other.play("Hit_B",.3)

# The enemy turns white only for the blow at the end.
func flash_opponent():
	var since=arcade.finish_progress()-game.BLOW_AT
	var hit=landed and arcade.result>0 and since<.16
	if hit==opponent_flashing: return
	opponent_flashing=hit
	for part in opponent_meshes: part.material_overlay=stage.white_flash if hit else null

func render():
	game.follow()
	super()
	var eye=game.view.eye.z
	for node in patches:
		if node.visible: node.visible=node.position.z<eye+1.0 and node.position.z>eye-GRASS_SEEN

func place_scene():
	var enemy=game.target_spot()
	pose_figure(stage.other,enemy,0.0,.95*(.83 if stage.other.k==1 else 1.0))
	contact_shadow(enemy,1.3,1.0)
	var hero_at=game.hero_spot()
	var leap=sin(PI*clampf(arcade.finish_progress()/game.BLOW_AT,0.0,1.0)) if arcade.result>=0 else 0.0
	pose_figure(stage.hero,hero_at+Vector3.UP*.75*leap,PI-.35*smoothstep(.1,game.BLOW_AT,arcade.finish_progress()),.54)
	contact_shadow(hero_at,1.1*(1.0-.4*leap),.9*(1.0-.4*leap))
	runes_used=0
	if arcade.result<0: place_shields()
	place_halves()
	hide_spare_runes()

# The eye runs on, and the halves with it.
func cut_origin():
	return game.view.eye

# A shield's flat top is where its cut starts.
func top_facing(note):
	return Vector2(-note.way.x,note.way.y)

func place_shields():
	var out=0
	for note in game.items:
		if not game.thrown(note): continue
		out+=1
		if note.state!=game.WAITING: continue
		var left=note.due-arcade.t
		var grown=smoothstep(0.0,.22,game.APPROACH-left)
		var rune=next_rune(top_facing(note),arcade.fx.clock+note.due)
		var ready=game.ripeness(note)
		if ready>0:
			var colors=Aura.shield_colors(arcade.victim.e)
			paint_rune(rune,range(3).map(func(c): return colors[c].lerp(READY[c],ready)))
		var u=clampf(left/game.APPROACH,0.0,1.0)
		rune.transform=Transform3D(Basis(Vector3.UP,-.5*note.side*u)*Basis(Vector3.BACK,.06*sin(arcade.t*5.0+note.due*3.0)).scaled(Vector3.ONE*maxf(.01,grown)*(1.0+.07*ready)),game.shield_point(note,left))
		var look=rune.material_override
		look.set_shader_parameter("marked",true)
		look.set_shader_parameter("ring",clampf(left/RING_TIME,0.0,1.0))
		look.set_shader_parameter("fade",1.0 if left>0 else 1.0+left/game.LATE*.4)
		# Nearer ones are drawn over those behind.
		look.render_priority=clampi(20-out,1,20)
	if out>thrown and arcade.result<0:
		stage.other.play("Melee_1H_Attack_Stab",.4)
		stage.other.player.queue("Melee_Blocking")
	thrown=out
