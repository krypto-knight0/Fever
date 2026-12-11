extends Node3D

# The warrior's power on his axe. The element sets its shape and its color, and
# the grade only how powerful it looks:
#   Fire     yellow through orange to red: a fireball streaming off the blade (ElementalMagicFX).
#   Water    blue: ice crystals spreading over the axe head (frost_crust.gd).
#   Thunder  green: an orb of ball lightning spitting zaps (ElectricFX).
# A combo flares it: Fire bursts in a cast flash, Thunder calls a zap. Each swing
# leaves a BattleFX arc in the element's color (swing_arc). The effects named are
# from the BinbunVFX packs (CC0). The cavalry and flier trail the same elements
# (element_trail.gd).
const FIRE=0
const WATER=1
const THUNDER=2
const ROOT="res://art/binbun/"
const FIREBALL=ROOT+"ElementalMagicFX/effects/projectile/vfx_fire_projectile_01.tscn"
const FIRE_CAST=ROOT+"ElementalMagicFX/effects/cast/vfx_fire_cast_01.tscn"
const BALL=ROOT+"ElectricFX/effects/ball/vfx_ball_lightning_01.tscn"
const ZAP=ROOT+"ElectricFX/effects/zap/vfx_zap_lightning_01.tscn"
const SWING=ROOT+"BattleFX/effects/swing/vfx_blank_swing.tscn"
const FROST="res://scripts/frost_crust.gd"
const FROST_TRAIL="res://scripts/frost_trail.gd"
const BOLT_TRAIL="res://scripts/bolt_trail.gd"
const FrostCrust=preload(FROST)
# Each element's hot core, its color, and its dark edge, at every grade.
const COLORS=[
	[Color("ffd02e"),Color("ff6a12"),Color("c4160a")],
	[Color("dcf5ff"),Color("4aa8ff"),Color("1a4f9e")],
	[Color("d6ffd9"),Color("22e052"),Color("0a6a2c")]]
# The same for a shield of light with no element: silver.
const PLAIN=[Color("ffffff"),Color("bccae2"),Color("38425e")]
# Every pack scene the games play, for warming their shaders before a round.
const SCENES=[FIREBALL,FIRE_CAST,BALL,ZAP,SWING]

# The share of the full size each grade shows (none, Glance, Hit, Crit), and
# how far a Crit swells past it as it arrives. Trails size the same way.
const GRADE_SIZE=[.55,.55,.75,1.0]
const CRIT_FLARE=1.45
const GLOW=1.15
# With bloom on they can burn brighter: their color goes into the glow around them.
const BLOOM_GLOW=2.2
const Bloom=preload("res://scripts/bloom.gd")
const LIGHT=.3

var element=3
var emitting=false
var effect:Node3D
var burst:Node3D
var base_scale=1.0
var tier=0
var flare_tween:Tween
# Swells briefly on a combo.
var pulse=1.0
# How the effect stands in the world, whichever way the axe turns: the fireball
# points down so its flames rise off the blade. (The frost crust turns with it.)
var upright=Basis.IDENTITY

# The pack scenes, once loaded. Dropping one would drop its compiled shaders too,
# and the next round would stall to build them again.
static var packs={}

static func shield_colors(e):
	return COLORS[e] if e<COLORS.size() else PLAIN

static func pack(path):
	if not packs.has(path): packs[path]=load(path)
	return packs[path]

static func path_for(element):
	return FIREBALL if element==FIRE else BALL

# What the axe wears for the element: a pack scene's path, or the frost crust's script.
static func axe_path(element):
	return FROST if element==WATER else path_for(element)

# What trails behind a runner of the element, the same way.
static func trail_path(element):
	match element:
		FIRE: return FIREBALL
		WATER: return FROST_TRAIL
		_: return BOLT_TRAIL

# Where an effect comes from, as axe_path and trail_path name it.
static func source_of(fx):
	return fx.scene_file_path if fx.scene_file_path!="" else fx.get_script().resource_path

# The element's pack effect, unscaled.
static func make(element):
	return pack(path_for(element)).instantiate()

static func color_of(element):
	return COLORS[mini(element,THUNDER)][1]

# World-space particles ignore their node's scale, so a shrunken effect's
# particles are shrunk here to match: their size, speed, pull and spread.
static func shrink_particles(fx,s):
	for p in fx.find_children("*","GPUParticles3D",true,false):
		if p.local_coords: continue
		var m=p.process_material.duplicate()
		for key in ["scale_min","scale_max","initial_velocity_min","initial_velocity_max","emission_sphere_radius","emission_ring_radius","emission_ring_inner_radius","emission_ring_height"]:
			if key in m: m.set(key,m.get(key)*s)
		if "emission_box_extents" in m: m.emission_box_extents*=s
		m.gravity*=s
		p.process_material=m

# The element's colors on a pack effect. Materials are shared by every copy of a
# scene, so whoever plays one paints it first. The packs glow so hard that any
# color burns out to white over the bright land, so they're dimmed to keep it.
static func paint(node,element):
	var colors=COLORS[mini(element,THUNDER)]
	if "primary_color" in node: node.primary_color=colors[0]
	if "secondary_color" in node: node.secondary_color=colors[1]
	if "tertiary_color" in node: node.tertiary_color=colors[2]
	if "light_color" in node: node.light_color=colors[1]
	if "emission" in node: node.emission=BLOOM_GLOW if Bloom.on() else GLOW

# The packs' lights would wash everything in their color; a little is enough.
static func quiet_lights(node):
	for light in node.find_children("*","OmniLight3D",true,false):
		light.shadow_enabled=false
		light.light_energy=minf(light.light_energy,LIGHT)
		if "vfx_light_energy" in light: light.vfx_light_energy=minf(light.vfx_light_energy,LIGHT)

# The arc of a swing: a one-shot that plays per swipe.
static func swing_arc():
	var arc=pack(SWING).instantiate()
	arc.one_shot=true
	return arc

func _ready():
	effect=FrostCrust.new() if element==WATER else make(element)
	match effect.scene_file_path:
		FIREBALL:
			# Streaming down the haft from the axe head.
			base_scale=.85
			upright=Basis(Vector3.BACK,-PI/2)
		BALL:
			base_scale=.55
	paint(effect,element)
	# On the axe, the particles swing with it.
	for p in effect.find_children("*","GPUParticles3D",true,false):
		p.local_coords=true
	add_child(effect)
	quiet_lights(effect)
	if element in [FIRE,THUNDER]:
		burst=pack(FIRE_CAST if element==FIRE else ZAP).instantiate()
		burst.one_shot=true
		if element==THUNDER:
			burst.height=1.6
			burst.scale=Vector3.ONE*.35
		else:
			burst.basis=Basis(Vector3.BACK,PI/2).scaled(Vector3.ONE*.3)
		add_child(burst)
		quiet_lights(burst)
		burst.hide()
	effect.hide()
	visible=false
	set_process(false)

func _process(dt):
	# The crust grows on the blade and turns with it.
	if effect is FrostCrust:
		effect.grow(FrostCrust.SIZES[clampi(tier,0,3)]*pulse,dt)
		return
	var world=get_parent_node_3d().global_basis.get_scale().x*scale.x
	effect.global_basis=upright.scaled(Vector3.ONE*world*size()*pulse)

func size():
	return base_scale*1.16*GRADE_SIZE[clampi(tier,0,3)]

func set_grade(new_tier):
	var was=tier
	tier=new_tier
	# Reaching a Crit flares it up past its full size.
	if tier>=3 and was in [1,2]:
		if flare_tween and flare_tween.is_valid(): flare_tween.kill()
		pulse=CRIT_FLARE
		flare_tween=create_tween()
		flare_tween.tween_property(self,"pulse",1.0,.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var full=preload("res://scripts/settings.gd").values.particles
	if tier<=0:
		emitting=false
		visible=false
		effect.hide()
		set_process(false)
		if effect.emitting: effect.emitting=false
		return
	visible=true
	effect.show()
	paint(effect,element)
	set_process(true)
	if effect is FrostCrust: effect.set_tier(tier)
	# Already lit, it carries on at the new grade rather than opening again.
	if not effect.emitting: effect.emitting=true
	# With effects turned down, the meshes stay and the particles stop.
	for p in effect.find_children("*","GPUParticles3D",true,false):
		p.emitting=full
	if effect is FrostCrust: effect.chips.emitting=full
	emitting=full

func flare(count):
	if flare_tween and flare_tween.is_valid(): flare_tween.kill()
	pulse=1.0+minf(.5,.12*count)
	flare_tween=create_tween()
	flare_tween.tween_property(self,"pulse",1.0,.3)
	if burst and visible and preload("res://scripts/settings.gd").values.particles:
		paint(burst,element)
		burst.show()
		burst.play()
