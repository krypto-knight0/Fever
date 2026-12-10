extends Node3D

# A trail of a unit's element in the shapes of the warrior's axe
# (element_aura.gd) and the grade's color: a comet of fire, a spray of ice
# crystals, or crackling ball lightning. The minigames hold their runners in
# place and move the world past them instead, so each particle drifts back with
# the world, at `drift` units a second away from `heading`'s +x, and the trail
# lies behind the runner. Used by the cavalry's rear hooves and the flier.
# Like the axe, it runs small at a Glance, larger at a Hit, and flares up to
# its full `size` at a Crit (Aura.GRADE_SIZE).
const Aura=preload("res://scripts/element_aura.gd")
var element=3
var drift=9.0
# Which way the runner goes, as its +x, and which way is up, as its +y.
var heading=Basis(Vector3.UP,PI/2)
# The full size, at a Crit.
var size=.42
var effect:Node3D
var tier=0
# The share of `size` it shows now, and the swell of a Crit flare on top.
var grade_size=Aura.GRADE_SIZE[0]
var pulse=1.0:
	set(value):
		pulse=value
		if effect: fit()
var flare_tween:Tween
# Each particle system's own material, with the pack's values to scale from.
var systems=[]
const SCALED=["scale_min","scale_max","initial_velocity_min","initial_velocity_max","emission_sphere_radius","emission_ring_radius","emission_ring_inner_radius","emission_ring_height"]

func _ready():
	top_level=true
	effect=Aura.make(element)
	match effect.scene_file_path:
		Aura.FIREBALL: size*=1.45
		Aura.SHARDS: size*=.57
	var back=-heading.x.normalized()
	var along=CurveXYZTexture.new()
	for axis in 3:
		var flat=Curve.new()
		flat.min_value=-1
		flat.add_point(Vector2(0,back[axis]))
		flat.add_point(Vector2(1,back[axis]))
		along.set(["curve_x","curve_y","curve_z"][axis],flat)
	for p in effect.find_children("*","GPUParticles3D",true,false):
		p.local_coords=false
		var m=p.process_material.duplicate()
		var pack={}
		for key in SCALED:
			if key in m: pack[key]=m.get(key)
		if "emission_box_extents" in m: pack.emission_box_extents=m.emission_box_extents
		pack.gravity=m.gravity
		m.directional_velocity_min=drift
		m.directional_velocity_max=drift
		m.directional_velocity_curve=along
		p.process_material=m
		systems.append([p,m,pack])
	add_child(effect)
	Aura.quiet_lights(effect)
	fit()

# World-space particles ignore the effect's scale, so their materials are
# scaled with it (as Aura.shrink_particles does).
func fit():
	var s=size*grade_size*pulse
	# The fireball flies along its +x, so it points the way the runner goes.
	effect.basis=heading.orthonormalized().scaled(Vector3.ONE*s)
	for system in systems:
		var m=system[1]
		for key in system[2]:
			m.set(key,system[2][key]*s)
		# Long enough to reach past the runner before they're gone.
		system[0].visibility_aabb=AABB(Vector3.ONE*-60.0/s,Vector3.ONE*120.0/s)

func set_color(color):
	Aura.paint(effect,color)

# The grade's color and size; reaching a Crit flares it.
func set_grade(new_tier,color):
	set_color(color)
	var was=tier
	tier=new_tier
	grade_size=Aura.GRADE_SIZE[clampi(tier,0,3)]
	if flare_tween and flare_tween.is_valid(): flare_tween.kill()
	if tier>=3 and was<3 and was>=1:
		pulse=Aura.CRIT_FLARE
		flare_tween=create_tween()
		flare_tween.tween_property(self,"pulse",1.0,.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		pulse=1.0

# A new pace for the world going past.
func set_drift(speed):
	drift=speed
	for system in systems:
		system[1].directional_velocity_min=drift
		system[1].directional_velocity_max=drift
