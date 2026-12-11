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
# Gets the scene ready to draw before any round, planting whatever it plants
# lazily, so its first round doesn't stall. See ArcadeStage.warm_up().
func warm():
	pass

# Props drawn only while the scene warms up, each an effect its rounds play, so
# its shaders and particles compile before the first round. The warm-up camera
# stands at (0,3,6) looking down -z.
var warm_props=[]

func warm_prop(node,at,size=1.0):
	add_child(node)
	# Some effects set themselves loose in the world, so place it there.
	node.global_position=to_global(at)
	node.scale=Vector3.ONE*size
	warm_props.append(node)
	return node

# A box in a material, for warming that material's shader.
func warm_material(material,at):
	var box=MeshInstance3D.new()
	box.mesh=BoxMesh.new()
	box.mesh.size=Vector3.ONE*.3
	box.material_override=material
	return warm_prop(box,at)

# Clears the warm-up's props once they've been drawn, keeping what they compiled.
func cool():
	for node in warm_props:
		stage.keep_looks(node)
		node.queue_free()
	warm_props.clear()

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

# Plays this game's one-off effects at once, in a rehearsal (ArcadeStage.rehearse).
func show_off():
	pass

# A camera-facing quad for painted ground.
func ground_quad(material):
	var quad=MeshInstance3D.new()
	quad.mesh=QuadMesh.new()
	quad.material_override=material
	add_child(quad)
	return quad
