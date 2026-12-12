extends RefCounted

# The player's choices, kept between launches. The graphics all start on, so only
# a phone that needs the help looks any different.
const DEFAULTS={"music":.5,"effects":.5,"grass":1.0,"gyro":.5,"invert_x":false,"invert_y":false,"minigames":2,"tap_to_start":true,"fps":false,"frame_rate":1,"map_fx":true,"blur":true,"shadows":true,"smooth":true,"clouds":true,"particles":true,"shake":.5,"bloom":.5,"motion_blur":true}
# Low, Medium and High run at half, all and one and a half of the screen's own rate.
const FRAME_RATES=["Low","Med","High"]
const FRAME_SHARES=[.5,1.0,1.5]
# How hard the minigames are. Off skips them: an attack is a Hit, or for
# the player, a Crit or a Glance by luck.
const MINIGAMES=["Off","Easy","Normal"]
const CHOICES={"frame_rate":FRAME_RATES,"minigames":MINIGAMES}
const FALLBACK_HZ=60.0
const SLIDERS=["music","effects","grass","gyro","shake","bloom"]
const SLIDER_STEP=.05
const SILENCE=-60.0
const SUN_BOOST=3.0
static var values=DEFAULTS.duplicate()
static var path="user://fever_settings.cfg"

static func load_saved():
	values=DEFAULTS.duplicate()
	var file=ConfigFile.new()
	if file.load(path)!=OK: return
	for key in DEFAULTS:
		var saved=file.get_value("settings",key,DEFAULTS[key])
		# Music, sound and screen shake were on/off switches in earlier builds. Stay
		# off if so.
		if saved is bool and DEFAULTS[key] is float: saved=DEFAULTS[key] if saved else 0.0
		if typeof(saved)==typeof(DEFAULTS[key]): values[key]=saved
	for key in SLIDERS: values[key]=clampf(values[key],0.0,1.0)
	for key in CHOICES: values[key]=clampi(values[key],0,CHOICES[key].size()-1)

static func plays_minigames():
	return values.minigames>0

static func screen_hz():
	var hz=DisplayServer.screen_get_refresh_rate()
	return hz if hz>1.0 else FALLBACK_HZ

static func target_fps():
	return roundi(screen_hz()*FRAME_SHARES[values.frame_rate])

# V-sync holds a game to the screen's rate, so High has to let it go to run faster.
static func apply_frame_rate():
	Engine.max_fps=target_fps()
	var high=FRAME_SHARES[values.frame_rate]>1.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if high else DisplayServer.VSYNC_ENABLED)

static func save():
	var file=ConfigFile.new()
	for key in values:
		file.set_value("settings",key,values[key])
	file.save(path)

static func set_slider(key,share):
	values[key]=snappedf(clampf(share,0.0,1.0),SLIDER_STEP)

# The default of 50% is the mix the game was balanced at, and 100% doubles it.
static func loudness(base_db,share):
	return base_db+linear_to_db(share*2.0) if share>0 else SILENCE

# How strongly tilting the phone steers. 50% is the feel the game was tuned at,
# 100% steers as far with half the tilt, and Off leaves only the touch stick.
static func tilt_gain():
	return values.gyro*2.0

# Which way a tilt steers, across and up or down.
static func tilt_way():
	return Vector2(-1 if values.invert_x else 1,-1 if values.invert_y else 1)

# How hard the camera shakes. 50% is the feel the game was tuned at.
static func shake_gain():
	return values.shake*2.0

static func blades(count):
	return roundi(count*values.grass)

# With no blades left the node stops drawing, so the blade shader never runs.
static func thin_grass(node):
	node.multimesh.visible_instance_count=blades(node.multimesh.instance_count)
	node.visible=values.grass>0

# The renderer adds a shadow-casting sun in a second pass, which comes out far
# brighter than the same sun in the main pass. This keeps the two looks alike.
static func sun_energy(energy):
	return energy if values.shadows else energy*SUN_BOOST

# Godot 4.7's Compatibility renderer leaks a framebuffer every frame on Android while
# a view has both MSAA and bloom, until the phone runs out of memory (godot#124258,
# fixed in 4.8). There, a view with bloom draws a little large and scales down instead.
static var msaa_leaks=OS.get_name()=="Android"
const SUPERSAMPLE=1.25

static func smooth_edges(view,bloom):
	var large=values.smooth and bloom and msaa_leaks
	view.msaa_3d=Viewport.MSAA_2X if values.smooth and not large else Viewport.MSAA_DISABLED
	view.scaling_3d_scale=SUPERSAMPLE if large else 1.0
