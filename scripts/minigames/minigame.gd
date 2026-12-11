extends RefCounted

# One round of one minigame. Arcade makes a new instance for every start, so
# state declared here or in a subclass can't leak into the next round. Anything
# that should outlive a round, such as the last rhythm played, is a static var.
#
# Arcade owns everything the games share: the score, clock, result, input
# routing, gauge, HUD and the transitions to and from the map. A game reaches
# them through `arcade`, and its 3D presentation through `scene`, which is null
# in headless runs. So rules must work without a scene.
#
# Each subclass declares these constants:
#   GOALS          Score for Glance, Hit and Crit, in that order.
#   LIMIT          Round length in seconds.
#   FINISH_LENGTH  Seconds of the closing animation.
#   REWARD         Sound cue for scoring.
#   FINISH_CUE     Sound cue for the end of the round, or an empty string.
#   GOAL           What to do, shown on the briefing before a round.
#   CUE            How to do it, by touch or mouse.
#   SCENE          The MinigameScene script that presents this game.
var arcade
var scene
var items=[]
var combo=0

# --- Round -------------------------------------------------------------------

# Set up the round. The random sequence comes from arcade.rng.
func prepare():
	pass

# Advance play. dt is real time, and step is dt scaled by pace().
func update(_dt,_step):
	pass

func pace():
	return 1.0

# The game's speed tier follows the same thresholds as its grades.
func tiered_pace(base=1.0):
	if arcade.score>=arcade.goals()[1]: return base*1.6
	if arcade.score>=arcade.goals()[0]: return base*1.3
	return base

func time_limit():
	return self.LIMIT

# Whether the round's clock runs yet.
func clock_running():
	return true

# The timer bar across the top: how full it is, and its color.
func timer_share():
	return maxf(0,1-arcade.t/time_limit())

func timer_color():
	return arcade.GOLD if arcade.normal_reached() and arcade.flawless and arcade.result<0 else arcade.MINT

# Puts a stand-in round in the state this grade is played in, for the warm-up.
func rehearse(tier):
	arcade.score=0 if tier==0 else arcade.goals()[tier-1]

func on_timeout():
	arcade.stop()

# Called once, when input or the entry transition starts the round.
func on_round_begin():
	pass

# The round is about to start itself, after the entry transition or a briefing.
func on_entry_finished():
	pass

# The entry transition ended after a round had already started.
func on_entry_resumed():
	pass

# Whether the 3D scene keeps animating before the first input.
func renders_before_start():
	return false

# Background music follows this multiple of its normal tempo.
func music_tempo():
	return 1.0

# --- Grades ------------------------------------------------------------------

# The tier the gauge shows while the round is running.
func live_grade():
	return arcade.grade()

func tier_progress(tier):
	if tier==3 or (tier==2 and not arcade.flawless): return 0.0
	var goals=arcade.goals()
	var lower=0 if tier==0 else goals[tier-1]
	return inverse_lerp(lower,goals[tier],arcade.score)

# The gauge's color for a tier, when a game holds back its top color.
func gauge_tier(tier):
	return tier

func score_pitch():
	return 1.0+mini(arcade.score-1,10)*.025

# Effects at the point that scored.
func score_fx(_p):
	pass

func on_grade_up():
	if arcade.grade()<3:
		arcade.cue.emit("point",1.0+.16*arcade.grade())

# --- Finish ------------------------------------------------------------------

# Capture anything the closing animation needs, as the result is decided.
func on_stop():
	pass

# Seconds before the result is reported to the map.
func finish_pause():
	return self.FINISH_LENGTH-(0.0 if arcade.practice else arcade.BLEND_TIME)

# Advance the closing animation.
func advance_finish(dt):
	arcade.t+=dt

func update_flourish(_layer):
	pass

# Full-size finishing effects, drawn on a separate layer that outlasts the HUD.
# u is the closing animation's progress.
func draw_flourish(_canvas,_u):
	pass

# --- Input -------------------------------------------------------------------

func press_at(_p):
	pass

func release_at(_p):
	pass

func drag_to(_p):
	pass

# Whether the game follows every finger itself, through the three calls below. It still
# gets the mouse through the three above.
func tracks_touches():
	return false

func touch_down(_id,_p):
	pass

func touch_move(_id,_p):
	pass

func touch_up(_id,_p):
	pass

# Whether a new press is refused, such as while a shot is in the air.
func ignores_press():
	return false

func focus_lost():
	pass

# Whether a press here during the briefing closes it and is also the first move.
func plays_through_briefing(_p):
	return false

# A tap during Practice. Return true if the game used it.
func practice_tap(_p):
	return false

# --- Drawing, on the Arcade canvas -------------------------------------------

# Under the effects, and still drawn while nothing is scored.
func draw_behind():
	pass

# Play-field marks. These stop when the round ends.
func draw():
	pass

# Controls that already work during the briefing, kept clear of its shade.
func draw_over_briefing():
	pass

# A canvas transform for the play field, such as a follow camera's zoom.
func apply_camera(_canvas=arcade):
	pass

# Light the game's own drawing throws around itself, on a glow_layer.gd.
func draw_glow(_layer):
	pass

# The readout at the left of the HUD's dark panel.
func draw_score():
	arcade.text_at(arcade.score,198,92,40,arcade.MILK)

func result_icon(tier):
	return ["miss","shield","sword","star"][tier]
