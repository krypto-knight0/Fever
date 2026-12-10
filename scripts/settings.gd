extends RefCounted

# The player's choices, kept between launches. The graphics all start on, so only
# a phone that needs the help looks any different.
const DEFAULTS={"music":.5,"effects":.5,"grass":1.0,"tap_to_start":true,"fps":false,"map_fx":true,"blur":true,"shadows":true,"smooth":true,"clouds":true,"particles":true}
const SLIDERS=["music","effects","grass"]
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
		# Music and sound were on/off switches in earlier builds. Stay muted if so.
		if saved is bool and DEFAULTS[key] is float: saved=DEFAULTS[key] if saved else 0.0
		if typeof(saved)==typeof(DEFAULTS[key]): values[key]=saved
	for key in SLIDERS: values[key]=clampf(values[key],0.0,1.0)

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

static func msaa():
	return Viewport.MSAA_2X if values.smooth else Viewport.MSAA_DISABLED
