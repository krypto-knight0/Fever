extends "res://scripts/minigames/meadow_scene.gd"

# Over the archer's shoulder, with a bigger enemy so its head reads as a target.
const IDLE_LIFT=.1
var lift=IDLE_LIFT

func _init():
	sky_color=Color("a8e1f0")
	sun_x=-2.24
	ground_width=9.9

func enter():
	super()
	set_clearing(game.ground)
	stage.shadow_lean=.50
	stage.camera.position.x=-game.PAN*.01

func actors_ready():
	stage.hero.play("Ranged_Bow_Idle")
	if stage.other.k==1 or stage.other.k==2: stage.other.move()
	else: stage.other.play("Skeletons_Walking",.84)

func draw_bow():
	stage.hero.play("Ranged_Bow_Draw",.36)
	stage.hero.player.queue("Ranged_Bow_Aiming_Idle")

func relax():
	if is_instance_valid(stage.hero): stage.hero.play("Ranged_Bow_Idle")

# The target holds still once the arrow leaves, so a good aim stays good.
func fired():
	stage.hero.play("Ranged_Bow_Release",.34)
	stage.other.process_mode=Node.PROCESS_MODE_DISABLED

func wake_target():
	stage.other.process_mode=Node.PROCESS_MODE_INHERIT

func reward():
	wake_target()
	if game.struck=="near": stage.other.play("Dodge_Backward",.42)
	else: stage.other.play("Hit_B" if game.struck=="head" else "Hit_A",.42)

# In battle the target holds still until the map takes it, as the arrow is still out.
func conclude():
	if arcade.practice or not game.flying: wake_target()

func render():
	super()
	# The stage's x is the canvas's, shifted by the camera.
	var pan=game.PAN
	var camera=stage.camera
	camera.size=14.0/game.follow_zoom
	camera.position=Vector3((game.follow_center.x-360-pan)*.01,(700-game.follow_center.y)*.01,16)
	if game.arrow_visible():
		var along=game.velocity.normalized()
		var length=game.arrow_length()
		var p=game.ball-along*length*.48
		var dart=stage.prop("arrow_bow",p.x-pan,p.y,1030,21,21,length,Vector3(0,PI/2,0))
		dart.rotate_z(-along.angle())
	var feet=game.feet
	var wanted=.2+clampf(-game.pull.y/game.MAX_PULL,0,1)*.75 if game.pull!=Vector2.ZERO else IDLE_LIFT
	lift=lerpf(lift,wanted,.18)
	stage.pose_aiming(stage.hero,-23-pan,1655,740,3.65,2.39-game.pull.x*.0024,lift)
	stage.pose_at(stage.other,feet.x-pan,feet.y,166,game.size,game.YAW)
	var ground=game.ground
	stage.prop("shape-cylinder",feet.x-pan,ground,45,184*game.size,7*game.size,48*game.size,Vector3(1.52,0,0),Color("a77550"))
	stage.shade_figure(feet.x-pan,ground,60,168*game.size,1.0-(ground-feet.y)/(420.0*game.size))
	meadow_edges()
