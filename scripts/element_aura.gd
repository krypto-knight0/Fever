extends Node3D

# The warrior's power on his axe, from the BinbunVFX packs (CC0). The element sets
# the shape and the grade sets the color (blue Glance, yellow Hit, red Crit), so
# each shape reads as its element in any color:
#   Fire     a fireball streaming down the haft (ElementalMagicFX).
#   Water    a crust of ice crystals along the blade (frost_crust.gd, from the
#            BattleFX shield's shards); trails spray the shards themselves.
#   Thunder  an orb of ball lightning spitting zaps (ElectricFX).
# A combo flares it: Fire bursts in a cast flash, Thunder calls a zap. Each swing
# leaves a BattleFX arc in the grade's color (swing_arc). The cavalry's hoof
# trails use the same shapes (hoof_trail.gd).
const FIRE=0
const WATER=1
const THUNDER=2
const ROOT="res://assets/BinbunVFX_Vol2/"
const FIREBALL=ROOT+"ElementalMagicFX/effects/projectile/vfx_fire_projectile_01.tscn"
const FIRE_CAST=ROOT+"ElementalMagicFX/effects/cast/vfx_fire_cast_01.tscn"
const BALL=ROOT+"ElectricFX/effects/ball/vfx_ball_lightning_01.tscn"
const ZAP=ROOT+"ElectricFX/effects/zap/vfx_zap_lightning_01.tscn"
const SHARDS=ROOT+"BattleFX/effects/shield/vfx_blank_shield_01.tscn"
const SWING=ROOT+"BattleFX/effects/swing/vfx_blank_swing.tscn"
const FROST="res://scripts/frost_crust.gd"
const FrostCrust=preload(FROST)
# Every pack scene the games play, for warming their shaders before a round.
const SCENES=[FIREBALL,FIRE_CAST,BALL,ZAP,SHARDS,SWING]
# The shield's parts other than its shards. Its shell draws opaque on this
# renderer, and only the shards are wanted.
const SHIELD_PARTS=["Surface","Aura","Orbit"]

# The share of the full size each grade shows (none, Glance, Hit, Crit), and
# how far a Crit swells past it as it arrives. Trails size the same way.
const GRADE_SIZE=[.55,.55,.75,1.0]
const CRIT_FLARE=1.45

var element=3
var emitting=false
var effect:Node3D
var burst:Node3D
var base_scale=1.0
var tier=0
var tint=Color.WHITE
var flare_tween:Tween
# Swells briefly on a combo.
var pulse=1.0
# How the effect stands in the world, whichever way the axe turns: the fireball
# points down so its flames rise off the blade. (The frost crust turns with it.)
var upright=Basis.IDENTITY

static func path_for(element):
	match element:
		FIRE: return FIREBALL
		WATER: return SHARDS
		_: return BALL

# What the axe wears for the element: a pack scene's path, or the frost crust's script.
static func axe_path(element):
	return FROST if element==WATER else path_for(element)

# Where an effect comes from, as axe_path and path_for name it.
static func source_of(fx):
	return fx.scene_file_path if fx.scene_file_path!="" else fx.get_script().resource_path

# The element's effect, unscaled, with only the parts that read as the element.
static func make(element):
	var fx=load(path_for(element)).instantiate()
	for part in SHIELD_PARTS:
		var node=fx.get_node_or_null(part) if fx.scene_file_path==SHARDS else null
		if node: node.visible=false
	return fx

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

# The pack's white-hot cores keep their look; the rest takes `color`. Materials
# are shared by every copy of a scene, so whoever plays one paints it first.
static func paint(node,color):
	if "primary_color" in node: node.primary_color=Color.WHITE if node.scene_file_path in [BALL,ZAP] else color.lerp(Color.WHITE,.55)
	if "secondary_color" in node: node.secondary_color=color
	if "tertiary_color" in node: node.tertiary_color=color.darkened(.55)
	if "light_color" in node: node.light_color=color

# The packs' lights would wash everything in their color; a little is enough.
static func quiet_lights(node):
	for light in node.find_children("*","OmniLight3D",true,false):
		light.shadow_enabled=false
		light.light_energy=minf(light.light_energy,1.2)
		if "vfx_light_energy" in light: light.vfx_light_energy=minf(light.vfx_light_energy,1.2)

# The arc of a swing: a one-shot that plays per swipe.
static func swing_arc():
	var arc=load(SWING).instantiate()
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
	# The crust's lengths are its full size, at a Crit.
	if effect is FrostCrust: base_scale=1.0/1.16
	# On the axe, the particles swing with it.
	for p in effect.find_children("*","GPUParticles3D",true,false):
		p.local_coords=true
	add_child(effect)
	quiet_lights(effect)
	if element in [FIRE,THUNDER]:
		burst=load(FIRE_CAST if element==FIRE else ZAP).instantiate()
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

func _process(_dt):
	# The crust grows on the blade and turns with it.
	if effect is FrostCrust:
		effect.grow(size()*pulse)
		return
	var world=get_parent_node_3d().global_basis.get_scale().x*scale.x
	effect.global_basis=upright.scaled(Vector3.ONE*world*size()*pulse)

func size():
	return base_scale*1.16*GRADE_SIZE[clampi(tier,0,3)]

func set_grade(new_tier,color=Color.WHITE):
	var was=tier
	tier=new_tier
	# Reaching a Crit flares it up past its full size.
	if tier>=3 and was in [1,2]:
		if flare_tween and flare_tween.is_valid(): flare_tween.kill()
		pulse=CRIT_FLARE
		flare_tween=create_tween()
		flare_tween.tween_property(self,"pulse",1.0,.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tint=color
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
	paint(effect,tint)
	set_process(true)
	# The crystals are lit flat, so they keep their color only at a low glow.
	if "emission" in effect: effect.emission=(.9+.25*tier) if effect is FrostCrust else 2.0+.5*tier
	# Already lit, it carries on at the new grade rather than opening again.
	if not effect.emitting: effect.emitting=true
	# With effects turned down, the meshes stay and the particles stop.
	for p in effect.find_children("*","GPUParticles3D",true,false):
		p.emitting=full
	emitting=full

func flare(count):
	if flare_tween and flare_tween.is_valid(): flare_tween.kill()
	pulse=1.0+minf(.5,.12*count)
	flare_tween=create_tween()
	flare_tween.tween_property(self,"pulse",1.0,.3)
	if burst and visible and preload("res://scripts/settings.gd").values.particles:
		paint(burst,tint)
		burst.show()
		burst.play()
