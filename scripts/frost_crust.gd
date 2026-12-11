extends Node3D

# Ice on the warrior's axe, spreading over its head as the grade rises: along
# the cutting edge and the front of the blade at a Glance, back over both cheeks
# and the rims at a Hit, and over the whole head, socket, poll and all, at a Crit. The crystals turn
# with the axe, and chips of frost flake off them.
# Placed at the aura's spot on the axe (element_aura.gd), in the axe's space.
const Ice=preload("res://scripts/ice_crystal.gd")
const Power=preload("res://scripts/power_aura.gd")
# Each crystal: where it roots, which way it points, how long it is at full size,
# and the grade it breaks out at, from the aura's spot. The head's edge is its
# -x, curving from (-.14,-.35) out to (-.29,-.05) and back to (-.14,.25). The
# socket is round x=.27, the poll's spike at x=.43, and the faces at z=.08.
const CRYSTALS=[
	# The cutting edge, and the front of both faces behind it.
	[Vector3(-.13,.22,0),Vector3(-.5,1,.1),.40,1],
	[Vector3(-.21,.13,0),Vector3(-1,.75,-.15),.36,1],
	[Vector3(-.25,.03,0),Vector3(-1,.25,.2),.44,1],
	[Vector3(-.26,-.07,0),Vector3(-1,-.1,-.2),.38,1],
	[Vector3(-.23,-.16,0),Vector3(-1,-.5,.15),.42,1],
	[Vector3(-.18,-.25,0),Vector3(-.8,-.9,-.1),.36,1],
	[Vector3(-.10,.14,-.06),Vector3(-.4,.8,-.9),.34,1],
	[Vector3(-.12,0,-.06),Vector3(-.6,.35,-1),.38,1],
	[Vector3(-.10,-.17,-.06),Vector3(-.4,-.6,-.9),.34,1],
	[Vector3(-.10,.14,.06),Vector3(-.4,.8,.9),.34,1],
	[Vector3(-.12,-.06,.06),Vector3(-.6,-.2,1),.38,1],
	# Back over both cheeks, and along the head's upper and lower rims.
	[Vector3(.02,.12,-.07),Vector3(-.3,.8,-1),.38,2],
	[Vector3(.05,-.02,-.08),Vector3(-.35,.5,-1),.42,2],
	[Vector3(.04,-.16,-.07),Vector3(-.25,-.5,-1),.38,2],
	[Vector3(.13,.07,-.08),Vector3(.1,.8,-1),.32,2],
	[Vector3(.02,.12,.07),Vector3(-.3,.8,1),.38,2],
	[Vector3(.05,-.02,.08),Vector3(-.35,.3,1),.42,2],
	[Vector3(.04,-.16,.07),Vector3(-.25,-.5,1),.38,2],
	[Vector3(0,.20,0),Vector3(-.15,1,.2),.42,2],
	[Vector3(-.03,-.28,0),Vector3(-.1,-1,-.15),.36,2],
	[Vector3(.10,-.24,-.01),Vector3(.15,-1,-.3),.34,2],
	# Everywhere else: the socket, the top of the haft and the poll.
	[Vector3(.16,-.12,-.08),Vector3(-.1,-.35,-1),.42,3],
	[Vector3(.22,.02,-.08),Vector3(.1,.65,-1),.46,3],
	[Vector3(.29,-.10,-.07),Vector3(.4,-.1,-1),.40,3],
	[Vector3(.28,.10,-.06),Vector3(.3,1,-.8),.42,3],
	[Vector3(.16,-.12,.08),Vector3(-.1,-.35,1),.42,3],
	[Vector3(.22,.02,.08),Vector3(.1,.65,1),.46,3],
	[Vector3(.29,-.10,.07),Vector3(.4,-.1,1),.40,3],
	[Vector3(.13,.13,0),Vector3(.1,1,-.15),.48,3],
	[Vector3(.26,.18,0),Vector3(.2,1,.15),.52,3],
	[Vector3(.22,-.23,0),Vector3(.2,-1,-.1),.38,3],
	[Vector3(.36,.08,.02),Vector3(1,.8,.3),.40,3],
	[Vector3(.40,-.04,0),Vector3(1,.05,-.1),.46,3],
	[Vector3(.36,-.17,-.02),Vector3(1,-.6,-.3),.38,3],
]
# How big the crystals are at each grade, next to their full size. Most of the
# ice's growth is in how much of the head it covers.
const SIZES=[.78,.78,.88,1.0]
# How fast a crystal breaks out, or melts away, as shares of its length a second.
const GROWTH=7.0

var crystals=[]
# How far each crystal has broken out, from 0 to 1.
var grown=[]
var tier=0
var chips=CPUParticles3D.new()
# Light blue light around the iced part of the head.
var glow=CPUParticles3D.new()
var emitting=false:
	set(value):
		emitting=value
		chips.emitting=value
		glow.emitting=value

func _init():
	for i in CRYSTALS.size():
		var crystal=MeshInstance3D.new()
		crystal.mesh=Ice.single()
		crystal.material_override=Ice.material()
		crystal.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crystal.hide()
		add_child(crystal)
		crystals.append(crystal)
		grown.append(0.0)
	chips.mesh=Ice.single()
	chips.material_override=Ice.material()
	chips.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chips.amount=12
	chips.lifetime=.8
	chips.randomness=.6
	chips.local_coords=true
	chips.emitting=false
	chips.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	chips.direction=Vector3.LEFT
	chips.spread=70
	chips.initial_velocity_min=.15
	chips.initial_velocity_max=.4
	chips.gravity=Vector3(0,-.5,0)
	chips.particle_flag_align_y=true
	chips.scale_amount_curve=Power.swell(.6,.2)
	add_child(chips)
	glow.mesh=QuadMesh.new()
	glow.material_override=Ice.halo()
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.amount=9
	glow.lifetime=.6
	glow.local_coords=true
	glow.emitting=false
	glow.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	glow.gravity=Vector3.ZERO
	glow.scale_amount_curve=Power.swell(.7,.5,.7)
	glow.color_ramp=Power.ramp([Color(.42,.8,1,0),Color(.42,.8,1,1),Color(.42,.8,1,0)],[0,.5,1])
	add_child(glow)
	set_tier(1)

# How much of the head is iced. New crystals break out from here on (see grow).
func set_tier(value):
	tier=value
	# The chips flake off as much of the head as is iced.
	var reach=clampi(tier,1,3)
	chips.position=Vector3([-.22,-.12,.06][reach-1],-.05,0)
	chips.emission_box_extents=Vector3([.05,.16,.34][reach-1],.24,.07)
	glow.position=chips.position
	glow.emission_box_extents=chips.emission_box_extents*.7
	glow.scale_amount_min=.75+.2*reach
	glow.scale_amount_max=1.0+.3*reach
	glow.color=Color(1,1,1,.4+.08*reach)
	chips.scale_amount_min=.05+.015*reach
	chips.scale_amount_max=.09+.03*reach

# Crystals at `s` of their full length, rooted where they are, after `dt` more
# seconds of growth.
func grow(s,dt):
	for i in crystals.size():
		var c=CRYSTALS[i]
		# Neighbors don't all break out at the same pace.
		grown[i]=move_toward(grown[i],1.0 if tier>=c[3] else 0.0,dt*GROWTH*(.6+.4*fposmod(i*.618,1.0)))
		crystals[i].visible=grown[i]>0
		if grown[i]<=0: continue
		var tip=c[1].normalized()
		var side=tip.cross(Vector3.BACK if absf(tip.z)<.9 else Vector3.UP).normalized()
		var length=c[2]*s*grown[i]
		# Sunk a little into the steel, so each grows out of it.
		crystals[i].transform=Transform3D(Basis(side,tip,side.cross(tip)).scaled(Vector3.ONE*length),c[0]-tip*.03)

func open():
	pass
