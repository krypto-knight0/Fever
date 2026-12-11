extends "res://scripts/minigames/archery_scene.gd"

# Beside the archer, looking down the range at a distant enemy that holds still.
# Arrows that fell short stay in the ground for the rest of the round.
const IDLE_LIFT=.1
const HERO_AT=Vector3(-.2,0,-.82)
const HERO_YAW=2.39
# While aiming, the camera has moved past the archer, so the bow and its nocked
# arrow show at the lower left of the view instead, pointing the way the shot
# will leave: down the range, tipping up as the pull grows.
const SIDE_BOW_SCREEN=Vector2(150,1110)
const SIDE_BOW_DEPTH=.9
const SIDE_BOW_HEIGHT=520.0
var lift=IDLE_LIFT

func _init():
	# The forest wall stands well behind the furthest enemy.
	far_target=62.0
	grass_reach=24.0

func actors_ready():
	stage.hero.play("Ranged_Bow_Idle")
	stage.other.rest()

func draw_bow():
	stage.hero.play("Ranged_Bow_Draw",.36)
	stage.hero.player.queue("Ranged_Bow_Aiming_Idle")

func relax():
	if is_instance_valid(stage.hero): stage.hero.play("Ranged_Bow_Idle")

# Endless Practice: a fresh target somewhere else down the range.
func next_target():
	retarget()
	wake_target()
	stage.other.rest()

# The target stands its ground and keeps breathing while the arrow flies.
func fired():
	stage.hero.play("Ranged_Bow_Release",.34)

func wake_target():
	stage.other.process_mode=Node.PROCESS_MODE_INHERIT

func reward():
	wake_target()
	if game.struck=="near": stage.other.play("Dodge_Backward",.42)
	else: stage.other.play("Hit_B" if game.struck=="head" else "Hit_A",.42)

# In battle the target holds still until the map takes it, as the arrow is still out.
func conclude():
	if arcade.practice or not game.flying: wake_target()

func place_scene():
	var share=clampf((-game.pull.y-game.MIN_PULL)/(game.MAX_PULL-game.MIN_PULL),0,1)
	var wanted=.2+share*.55 if game.pull!=Vector2.ZERO else IDLE_LIFT
	lift=lerpf(lift,wanted,.18)
	pose_archer(stage.hero,HERO_AT,HERO_YAW,lift)
	contact_shadow(HERO_AT+Vector3(.05,0,-.05),1.0,.8)
	pose_figure(stage.other,game.enemy,game.YAW,game.model_scale)
	var height=clampf(1.0-game.enemy.y/2.5,.4,1.0)
	contact_shadow(Vector3(game.enemy.x,0,game.enemy.z),1.1*height,.8*height)
	for arrow in game.spent:
		place_arrow(arrow[0]+arrow[1].normalized()*.22,arrow[1],game.ARROW_LENGTH)
	if game.arrow_visible():
		place_arrow(game.tip,game.velocity,game.ARROW_LENGTH)
	game.guide_from=Vector3.INF
	if not game.busy() and game.aim_ease>0: place_side_bow(smoothstep(0.0,1.0,game.aim_ease))

func place_side_bow(raised):
	var lens=game.lens
	var zoom=game.follow_zoom
	var center=game.follow_center
	var drop=(1.0-raised)*600.0
	var grip=lens.anchor(SIDE_BOW_SCREEN+Vector2(-drop*.3,drop),SIDE_BOW_DEPTH,zoom,center)
	var heading=game.launch_direction()
	# The bow is built around the arrow, so the two turn and tip together.
	place_bow(grip,heading,lens.span(SIDE_BOW_HEIGHT,SIDE_BOW_DEPTH,zoom))
	var length=game.ARROW_LENGTH*.9
	place_arrow(grip+heading*length*.55,heading,length,ARROW_SIZE.x/zoom)
	if raised>.6: game.guide_from=grip+heading*length*.55
