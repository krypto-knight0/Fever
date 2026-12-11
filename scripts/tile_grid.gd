extends ColorRect

# The glowing tiles of the indoor minigames as a canvas backdrop, with a shockwave
# on call: wave() spreads a ring, and sweep() carries upright waves to the right.
var phase=0.0

func _init():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	material=ShaderMaterial.new()
	material.shader=preload("res://scripts/shaders/canvas_grid.gdshader")

# Covers `rect`, with the tiles centered on `center`, this much smaller than usual.
func fit(rect,center,zoom=1.0):
	position=rect.position
	size=rect.size
	material.set_shader_parameter("area",rect.size)
	material.set_shader_parameter("center",center-rect.position)
	material.set_shader_parameter("zoom",zoom)

func tint(color):
	material.set_shader_parameter("element",color)

func advance(to):
	phase=to
	material.set_shader_parameter("phase",phase)

# From `offset`, measured from the grid's center.
func wave(offset=Vector2.ZERO):
	material.set_shader_parameter("hit",Vector3(offset.x,offset.y,phase))

# Where up to three upright waves are, measured from the grid's center.
func sweep(fronts):
	material.set_shader_parameter("sweep",fronts)
