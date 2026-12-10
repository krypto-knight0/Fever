extends RefCounted

# The archery range's lens. A perspective camera at `eye` looks straight down the
# range, along -z, without turning, so a shifted lens frames the horizon instead.
# Rules work in Arcade canvas pixels, and this maps between those pixels and the
# range's 3D world. So the rules need no scene, and the scene draws what they say.
#
# Arcade's follow camera scales the canvas around a point. The same zoom is a
# narrower, shifted lens, so the 3D picture stays on the canvas marks.
const CANVAS_CENTER=Vector2(360,700)
var eye=Vector3.ZERO
# Canvas pixels per world unit, one unit in front of the eye.
var focal=760.0
# Where the line of sight meets the canvas: the horizon's height, and the middle.
var principal=Vector2(360,450)

func _init(at=Vector3.ZERO,lens=760.0,horizon=450.0):
	eye=at
	focal=lens
	principal=Vector2(360,horizon)

func depth(p):
	return eye.z-p.z

# Canvas pixels per world unit at this depth.
func pixels(at_depth):
	return focal/maxf(.001,at_depth)

func project(p):
	var v=p-eye
	var d=maxf(.001,-v.z)
	return Vector2(principal.x+focal*v.x/d,principal.y-focal*v.y/d)

func unproject(canvas,at_depth):
	return eye+Vector3((canvas.x-principal.x)*at_depth/focal,(principal.y-canvas.y)*at_depth/focal,-at_depth)

# The point at this depth that shows at a screen pixel, through a canvas zoom.
func anchor(screen,at_depth,zoom,center):
	return unproject(center+(screen-CANVAS_CENTER)/zoom,at_depth)

# World units for a length in screen pixels at this depth, through a canvas zoom.
func span(screen_pixels,at_depth,zoom):
	return screen_pixels*at_depth/(focal*zoom)

# Frame a camera to match the canvas, zoomed around `center` like Arcade's view.
func frame(camera,zoom=1.0,center=CANVAS_CENTER,near=.05,far=2400.0):
	camera.projection=Camera3D.PROJECTION_FRUSTUM
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.near=near
	camera.far=far
	camera.size=1400.0*near/(zoom*focal)
	camera.frustum_offset=Vector2(near*(center.x-principal.x)/focal,near*(principal.y-center.y)/focal)
	camera.transform=Transform3D(Basis.IDENTITY,eye)
