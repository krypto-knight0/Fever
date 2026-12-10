extends "res://scripts/minigames/minigame.gd"

# What the bow games share: distance follows the tiles between the units, and
# Practice can toggle it. The toggle is remembered between rounds and variants.
const RANGE_BUTTON=Rect2(156,57,81,75)
static var practice_range=2
var shot_range=2

func prepare():
	var delta=(arcade.player.p-arcade.victim.p).abs()
	shot_range=practice_range if arcade.practice else clampi(delta.x+delta.y,2,3)

func practice_tap(p):
	if arcade.started or not RANGE_BUTTON.has_point(p): return false
	practice_range=5-shot_range
	arcade.restart_practice()
	return true

func draw_score():
	if arcade.practice and not arcade.started:
		arcade.box(RANGE_BUTTON.position.x+5,RANGE_BUTTON.position.y+4,RANGE_BUTTON.size.x-6,RANGE_BUTTON.size.y-11,arcade.INK,15)
	arcade.icon("target",178,94,.65,arcade.MILK)
	arcade.text_at(shot_range,215,94,30,arcade.MILK)

# Marks where a shot in the air will land, colored by what it will score. The
# zoom keeps it the same size on screen under a follow camera.
func draw_landing(at,grade,zoom=1.0):
	var reach=25.0/zoom
	var color=arcade.RESULT_COLORS[grade]
	for side in [Vector2(reach,reach),Vector2(reach,-reach)]:
		arcade.stroke([at-side,at+side],arcade.INK,14.0/zoom)
	for side in [Vector2(reach,reach),Vector2(reach,-reach)]:
		arcade.stroke([at-side,at+side],color,7.0/zoom)
