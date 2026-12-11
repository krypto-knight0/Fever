extends "res://scripts/minigames/archery_scene.gd"

# Over the archer's shoulder, down a long range. Raising the bow closes in to the
# archer's own sight, with the bow and a nocked arrow in front of the camera.
const IDLE_LIFT=.1
const HERO_AT=Vector3(-.74,0,-2.3)
const HERO_YAW=2.39
# How tall the screen shows the bow in the sight, as in the trick shot.
const BOW_HEIGHT=520.0
var lift=IDLE_LIFT
# Which way the nocked arrow points, kept as it was when the shot leaves.
var heading=Vector3.FORWARD

func _init():
	far_target=62.0
	grass_reach=24.0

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

# Endless Practice: the next shot. The enemy shakes off the last arrow and walks on.
func next_target():
	relax()
	retarget()
	var other=stage.other
	other.process_mode=Node.PROCESS_MODE_INHERIT
	if other.k==1 or other.k==2: other.move()
	else: other.play("Skeletons_Walking",.84)

func reward():
	stage.other.process_mode=Node.PROCESS_MODE_INHERIT
	stage.other.play("Hit_B",.42)

func place_scene():
	var view=game.view
	var raised=smoothstep(0.0,1.0,game.scope)
	var sighting=raised>.45 or game.flight_progress>0
	var hero=stage.hero
	hero.visible=not sighting
	var turn=(game.aim.x-360)*.00086
	var wanted=clampf(.24+(700-game.aim.y)*.0011,.1,.6) if raised>0 or game.shot else IDLE_LIFT
	lift=lerpf(lift,wanted,.18)
	pose_archer(hero,HERO_AT,HERO_YAW-turn,lift)
	contact_shadow(HERO_AT+Vector3(.1,0,-.05),1.0,.8)
	var other=stage.other
	pose_figure(other,game.enemy,game.enemy_yaw(),game.model_scale)
	var height=clampf(1.0-game.enemy.y/2.5,.4,1.0)
	contact_shadow(Vector3(game.enemy.x,0,game.enemy.z),1.1*height,.8*height)
	if sighting: place_sight_bow(view,maxf(raised,1.0 if game.flight_progress>0 else 0.0))
	if game.arrow_visible():
		# Thin near the eye, where the sight's zoom would swell it, then true size behind the chase.
		var thick=ARROW_SIZE.x*lerpf(1.0/game.release_zoom,1.0,smoothstep(0.0,game.CHASE_EASE,game.flight_progress))
		place_arrow(game.tip,game.arrow_direction(),game.ARROW_LENGTH,thick)

# The bow rises into the lower left of the view with its arrow nocked, as in the
# trick shot, both pointing along the line of sight to the crosshair: up or down
# and side to side with the aim, and clear of the crosshair. Once the arrow is
# loosed, the bow stays where it was as the camera chases away.
func place_sight_bow(view,raised):
	var loosed=game.shot or game.flight_progress>0
	var zoom=game.release_zoom if loosed else game.follow_zoom
	var center=game.release_center if loosed else game.follow_center
	var drop=(1.0-raised)*600.0
	var grip=game.bow_grip(zoom,center,drop)
	if not loosed: heading=game.aim_direction()
	place_bow(grip,heading,view.span(BOW_HEIGHT,game.BOW_DEPTH,zoom))
	if loosed: return
	var length=game.ARROW_LENGTH*game.NOCKED_LENGTH
	place_arrow(grip+heading*length*game.NOCKED_REST,heading,length,ARROW_SIZE.x/zoom)