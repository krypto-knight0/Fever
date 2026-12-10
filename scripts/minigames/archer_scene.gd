extends "res://scripts/minigames/meadow_scene.gd"

# Over the archer's shoulder. The camera follows the arrow into the clearing.
const IDLE_LIFT=.1
var lift=IDLE_LIFT
func _init():
	sky_color=Color("a8e1f0")
	sun_x=-2.24

func enter():
	super()
	set_clearing(game.target_ground())
	stage.shadow_lean=.50

func actors_ready():
	stage.hero.play("Ranged_Bow_Idle")
	if stage.other.k==1 or stage.other.k==2: stage.other.move()
	else: stage.other.play("Skeletons_Walking",.84)

func aim_bow():
	stage.hero.play("Ranged_Bow_Draw",.36)
	stage.hero.player.queue("Ranged_Bow_Aiming_Idle")

func fired():
	stage.hero.play("Ranged_Bow_Release",.34)
	stage.other.process_mode=Node.PROCESS_MODE_DISABLED

func relax():
	if is_instance_valid(stage.hero): stage.hero.play("Ranged_Bow_Idle")

func reward():
	stage.other.process_mode=Node.PROCESS_MODE_INHERIT
	stage.other.play("Hit_B",.42)

func render():
	super()
	var camera=stage.camera
	camera.size=14.0/game.follow_zoom
	camera.position=Vector3((game.follow_center.x-360)*.01,(700-game.follow_center.y)*.01,16)
	if game.arrow_visible():
		var direction=game.LAUNCH.direction_to(game.aim)
		var length=lerpf(146.0,42.0,game.flight_progress)
		var p=game.ball-direction*length*.48
		var dart=stage.prop("arrow_bow",p.x,p.y,1030,21,21,length,Vector3(0,PI/2,0))
		dart.rotate_z(-direction.angle())
	var size_ratio=game.target_scale
	var base=game.goal+Vector2(0,111*size_ratio)
	var turn=(game.aim.x-360)*.00086
	var other=stage.other
	var raised=arcade.down or game.shot or game.flight_progress>0
	var wanted=clampf(.2+(game.LAUNCH.y-game.aim.y)*.00105,.1,.95) if raised else IDLE_LIFT
	lift=lerpf(lift,wanted,.18)
	stage.pose_aiming(stage.hero,101,1655,740,3.65,2.39-turn,lift)
	stage.pose_at(other,base.x,base.y,166,size_ratio*(.98 if other.k!=1 else .81),.49*cos(game.goal_phase)-.13)
	var ground=game.target_ground()
	stage.prop("shape-cylinder",base.x,ground,45,184*size_ratio,7*size_ratio,48*size_ratio,Vector3(1.52,0,0),Color("a77550"))
	stage.shade_figure(base.x,ground,60,168*size_ratio,1.0-(ground-base.y)/(420.0*size_ratio))
	meadow_edges()
