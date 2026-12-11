extends RefCounted

# Bloom: the 3D views draw in HDR, and anything brighter than white spills light
# around itself. The land, the sky and the units stay at or below white, so only
# what's lit up on purpose glows. An effect asks for it with shine(), or, in its own
# shader, with the global `bloom`, which is 1 while bloom is on and 0 while it's off.
#
# The Bloom slider's 50% default is the tuned look, 100% doubles it, and Off turns
# the HDR pass off altogether and puts every effect back to its plain brightness.
const Settings=preload("res://scripts/settings.gd")
const THRESHOLD=1.04
const STRENGTH=1.6
static var environments=[]
# The views that draw in 3D. How their edges are smoothed depends on bloom.
static var views=[]
# Each is a weak reference to a material, and how bright it burns with bloom on.
static var shining=[]
# Every shader compiles one way with bloom on and another with it off. The loading
# screen draws with both, whatever the setting, so that changing it never stalls.
static var other_way=false

static func on():
	return (Settings.values.bloom>0)!=other_way

static func gain():
	return (Settings.values.bloom if Settings.values.bloom>0 else .5)*2.0

# Draws the opposite way to the setting, or the setting's own way again.
static func turn(opposite):
	if other_way==opposite: return
	other_way=opposite
	refresh()

# An environment whose bloom follows the slider.
static func watch(env):
	env.glow_hdr_threshold=THRESHOLD
	env.glow_hdr_scale=.6
	env.glow_bloom=0.0
	env.glow_strength=1.0
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	environments.append(weakref(env))
	apply(env)

static func apply(env):
	env.glow_enabled=on()
	env.glow_intensity=STRENGTH*gain()

# A view whose edges follow the Smooth edges switch, and bloom.
static func watch_view(view):
	views.append(weakref(view))
	Settings.smooth_edges(view,on())

# A StandardMaterial3D that burns this many times its color while bloom is on.
static func shine(material,times):
	shining.append([weakref(material),times])
	burn(material,times)
	return material

static func burn(material,times):
	var level=Color(times,times,times).linear_to_srgb() if on() else Color.WHITE
	material.albedo_color=Color(level,material.albedo_color.a)

static func refresh():
	environments=environments.filter(func(ref): return ref.get_ref()!=null)
	shining=shining.filter(func(each): return each[0].get_ref()!=null)
	views=views.filter(func(ref): return ref.get_ref()!=null)
	# Never MSAA and bloom at once, even for the frame between.
	for ref in views: Settings.smooth_edges(ref.get_ref(),on())
	for ref in environments: apply(ref.get_ref())
	for each in shining: burn(each[0].get_ref(),each[1])
	RenderingServer.global_shader_parameter_set("bloom",1.0 if on() else 0.0)
