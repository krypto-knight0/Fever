extends RefCounted

# Every minigame, indexed by the id that Arcade.start() receives. A unit's class
# picks its game by default, so the first six line up with Battle.CLASSES.
# To add a game: write a Minigame and a MinigameScene, append it here, and list
# its id under each class that can play it in VARIANTS.
const GAMES=[
	preload("res://scripts/minigames/infantry.gd"),
	preload("res://scripts/minigames/cavalier.gd"),
	preload("res://scripts/minigames/flier.gd"),
	preload("res://scripts/minigames/archer.gd"),
	preload("res://scripts/minigames/mage.gd"),
	preload("res://scripts/minigames/healer.gd"),
	preload("res://scripts/minigames/trick_shot.gd"),
	preload("res://scripts/minigames/spiral_dive.gd"),
	preload("res://scripts/minigames/wild_ride.gd"),
	preload("res://scripts/minigames/shield_rush.gd"),
	preload("res://scripts/minigames/crossing.gd"),
	preload("res://scripts/minigames/orb_volley.gd"),
]
# The games each class chooses between. The first is its default.
const VARIANTS=[[0,9],[1,8],[2,7],[3,6],[4,11],[5,10]]
# Tests turn this off to get each class's default game every time.
static var random_variants=true
# Tests turn this off to play rounds without tapping past each briefing.
static var briefings=true
# Tests turn this off to skip the loading screen. Games then load as they're played.
static var preloading=true
# Tests turn this off to open straight on the map instead of the main menu.
static var title_screen=true
# Each game's name, for the Practice panel.
const NAMES=["Shield Swipe","Charge","Sky Gaps","Long Shot","Gem Match","Heartbeat","Trick Shot","Spiral Dive","Wild Ride","Shield Rush","Crossing","Orb Volley"]
# The player's choice from the Squad menu, kept between launches.
const RANDOM=0
const FIRST=1
const SECOND=2
static var game_mode=RANDOM
static var settings_path="user://minigame_mode.cfg"

static func pick(class_id):
	var options=VARIANTS[class_id]
	if not random_variants: return options[0]
	match game_mode:
		FIRST: return options[0]
		# A class with no alternate yet keeps its only game.
		SECOND: return options[mini(1,options.size()-1)]
	return options[randi()%options.size()]

# The class that plays this game.
static func class_of(id):
	for class_id in VARIANTS.size():
		if id in VARIANTS[class_id]: return class_id
	return 0

static func load_mode():
	var settings=ConfigFile.new()
	if settings.load(settings_path)==OK:
		game_mode=clampi(settings.get_value("minigames","mode",RANDOM),RANDOM,SECOND)

static func cycle_mode():
	game_mode=(game_mode+1)%3
	var settings=ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("minigames","mode",game_mode)
	settings.save(settings_path)
