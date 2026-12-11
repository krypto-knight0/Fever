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
# The grass reaches this far ahead of the eye, and is all there for the first stretch.
const GRASS_AHEAD=75.0
const GRASS_FULL=22.0
const SWINGS={"across":"Melee_1H_Attack_Slice_Horizontal","down":"Melee_1H_Attack_Chop","tilted":"Melee_1H_Attack_Slice_Diagonal"}
var day_light
var day_ambient
var day_strength
var thrown=0
var landed=false
# An endless run loops through the same stretch of land (ShieldRush.LOOP), so it has
# groves of its own that repeat every loop, and the far land rides along with the eye.
# The ground's pattern and the path follow the land, not the world, and the grass
# repeats every loop, so the loop never shows. A battle round sees the usual groves and none of this.
var near_groves=Node3D.new()
var loop_groves=Node3D.new()
var far_land=Node3D.new()
var ground_origin=Vector2.ZERO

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
	for node in [near_groves,loop_groves,far_land]: add_child(node)

# As the range plants it, in the same order, with the near groves, the far land and
# the endless loop's groves each batched apart.
func plant_land():
	var rng=RandomNumberGenerator.new()
	rng.seed=73
	plant_groves(rng)
	finish_scenery(near_groves)
	plant_backdrop(rng)
	plant_hills(rng)
	plant_clouds(rng)
	finish_scenery(far_land)
	plant_grass()
	plant_loop_groves()
	finish_scenery(loop_groves)

# The meadow starts behind the eye, which runs, and carries on a loop past the forest
# wall, which rides along in an endless run.
func grass_start():
	return 4*GRASS_STEP

func grass_field_end():
	return far_target+14.0+game_rules().LOOP

func grass_half(_z):
	return 22.0

# The loop is a whole number of rows, and the turns repeat with it.
func grass_turn(x,row):
	return (x*3-posmod(row,roundi(game_rules().LOOP/GRASS_STEP))*GRASS_STEP)*1.1

# Down the run, the eye passes close to every chunk along the path.
func dense_grass(middle):
	return absf(middle.x)<14.0
# One loop's worth of wood along the lane, laid down again every loop from just behind
# the eye to past the forest wall. Its edge wanders in step with the loop.
func plant_loop_groves():
	var rng=RandomNumberGenerator.new()
	rng.seed=97
	var loop=game_rules().LOOP
	var band=[]
	var z=-2.0
	while z>-2.0-loop+1.0:
		for side in [-1,1]:
			var edge=5.4+1.6*sin(z*TAU*2.0/loop+side*1.9)+rng.randf_range(-.5,.8)
			var count=1 if rng.randf()<.18 else rng.randi_range(2,3)
			for i in count:
				var back=pow(rng.randf(),1.6)*7.0+i*rng.randf_range(1.2,2.8)
				var single=rng.randf_range(1.6,2.3)*(1.0+back*.05)*1.1*2.3
				band.append(["tree",MAP_TREES[rng.randi()%MAP_TREES.size()],Vector3(side*(edge+back),0,z+rng.randf_range(-1.3,1.3)),Vector3(single,single*rng.randf_range(.9,1.3),single),rng.randf()*TAU])
			if rng.randf()<.35:
				var rock=rng.randf_range(.16,.32)
				band.append(["tree",ROCKS[rng.randi()%ROCKS.size()],Vector3(side*(edge-rng.randf_range(.8,1.8)),0,z+rng.randf_range(-1,1)),Vector3(rock,rock*.7,rock),rng.randf()*TAU])
			if rng.randf()<.55:
				var small=rng.randf_range(.5,.8)
				band.append(["bloom","flowers" if rng.randf()<.6 else "mushrooms",Vector3(side*rng.randf_range(2.2,edge-.4),0,z+rng.randf_range(-1.5,1.5)),Vector3.ONE*small,rng.randf()*TAU])
		z-=rng.randf_range(1.7,2.7)
	for k in range(-1,6):
		for each in band:
			var at=each[2]-Vector3(0,0,k*loop)
			if at.z>13.0 or at.z<-160.0: continue
			if each[0]=="tree": kit_scenery(each[1],true,at,each[3],each[4])
			else: add_scenery(each[1],stage.kit.geometry(each[1]),null,false,at,each[3],each[4])

# The grass fades out this far ahead of the warrior as they run, and is all there for
# the first stretch.
func grass_end():
	return Vector3(0,0,maxf(-grass_field_end(),game.view.eye.z-GRASS_AHEAD))

func grass_thin_end():
	return Vector3(0,0,game.view.eye.z-GRASS_FULL)

func game_rules():
	# Loaded, not preloaded: the rules preload this scene.
	return load("res://scripts/minigames/shield_rush.gd")

# The warrior's powers are warmed by the first infantry game.
func warm_powers():
	warm_runes()

func enter():
	super()
	path_parameter("clearing",2.6)
	path_parameter("path_end",12.0)
	blur.set_shader_parameter("near_distance",50.0)
	blur.set_shader_parameter("far_distance",130.0)
	stage.light_source.light_color=SUNSET
	stage.light_source.light_energy=Settings.sun_energy(.62)
	stage.env.ambient_light_color=DUSK
	stage.env.ambient_light_energy=.42
	thrown=0
	landed=false
	var looping=arcade.endless
	near_groves.visible=not looping
	loop_groves.visible=looping
	far_land.position=Vector3.ZERO
	ground_origin=Vector2(stage.global_position.x,stage.global_position.z)
	if looping:
		# The path runs on for ever, with no clearing to reach.
		path_target=Vector2(0,-1e6)
		path_parameter("target",path_target)

func leave():
	super()
	if stage and stage.hero: stage.hero.player.speed_scale=1.0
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
	# The legs and swings keep up with the music as it quickens.
	stage.hero.player.speed_scale=game.pace() if arcade.started and arcade.result<0 else 1.0
	if arcade.endless:
		path_parameter("origin",ground_origin+Vector2(0,game.shift))
		far_land.position.z=game.view.eye.z-game.EYE.z
	super()
	if arcade.endless:
		ground_material.set_shader_parameter("shade_center",Vector2(-30.0+fposmod(arcade.t*1.6+12.0,70.0),game.view.eye.z-game.shift-23.0))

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
