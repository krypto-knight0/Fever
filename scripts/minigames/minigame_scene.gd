extends Node3D

# The 3D presentation of one minigame. ArcadeStage makes one of each when it
# loads, so build() can do slow work such as preparing materials and planting
# grass without a hitch at the start of a round. The instance is reused by every
# round. Per-round state belongs in enter(), and is cleared in leave().
#
# The stage owns the camera, light, actors and pools of reusable props and
# shadows. In a frame, render() places what it needs, and anything left unused
# is hidden. Stage coordinates are the same pixels as the Arcade canvas, with
# 100 pixels per world unit on the interaction plane.
var stage
var arcade
var game
# Cast the round's second actor, the opponent or the ally.
var has_partner=true

func build():
	pass

# Set up the sky, the ground and the camera, before the actors are cast.
func enter():
	pass

# The actors now exist. Attach effects and start their animations.
func actors_ready():
	pass

# Place this frame's props and actors.
func render():
	pass

func leave():
	pass

# The grade tier has changed, or a round has just entered.
func grade_changed(_tier,_tint):
	pass

func reward():
	pass

func conclude():
	pass

# A camera-facing quad for painted ground.
func ground_quad(material):
	var quad=MeshInstance3D.new()
	quad.mesh=QuadMesh.new()
	quad.material_override=material
	add_child(quad)
	return quad
