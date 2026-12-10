extends Node3D

# Ice on the warrior's axe: crystals grown out along the blade's edge, with
# chips of frost flaking off them, in the shard shapes and shader of the
# BattleFX shield (CC0). The crystals stand at once, at the grade's size, and
# follow the axe; nothing grows in from nothing or starts over at a new grade.
# Placed at the aura's spot on the axe (element_aura.gd), in the axe's space.
const SHIELD="res://assets/BinbunVFX_Vol2/BattleFX/effects/shield/vfx_blank_shield_01.tscn"
# Each crystal: where it roots on the blade, which way it points, and how long
# it is at full size, from the aura's spot. The edge leads the swing, away from
# the camera, so the crystals fan up and down along it and out of the blade's
# faces, where they show from behind the warrior.
const CRYSTALS=[
	[Vector3(-.16,.25,0),Vector3(-.35,1,0),.30],
	[Vector3(-.05,.24,0),Vector3(.1,1,.12),.22],
	[Vector3(-.27,.14,0),Vector3(-.6,.8,.3),.26],
	[Vector3(-.29,.03,0),Vector3(-.7,.2,.7),.24],
	[Vector3(-.29,-.03,0),Vector3(-.7,.1,-.7),.22],
	[Vector3(-.27,-.12,0),Vector3(-.6,-.6,.4),.24],
	[Vector3(-.24,-.2,0),Vector3(-.35,-1,0),.28],
	# Smaller ones frosting the blade's two faces.
	[Vector3(-.18,.05,.05),Vector3(-.3,.3,1),.14],
	[Vector3(-.18,0,-.05),Vector3(-.3,.2,-1),.14],
	[Vector3(-.08,.15,.05),Vector3(0,.5,1),.1],
	[Vector3(-.1,-.1,-.05),Vector3(0,-.4,-1),.1],
]
# The shard mesh's height; its tip is its +y.
const MESH_HEIGHT=1.3
# All the crystals' lengths together, at full size.
const LENGTH=1.7

var crystals=[]
var chips:GPUParticles3D
var material:ShaderMaterial
var emitting=false:
	set(value):
		emitting=value
		if chips: chips.emitting=value
var primary_color=Color.WHITE:
	set(value):
		primary_color=value
		if material: material.set_shader_parameter("primary_color",value)
var secondary_color=Color.WHITE:
	set(value):
		secondary_color=value
		if material: material.set_shader_parameter("secondary_color",value)
var tertiary_color=Color.WHITE:
	set(value):
		tertiary_color=value
		if material: material.set_shader_parameter("tertiary_color",value)
var emission=1.0:
	set(value):
		emission=value
		if material: material.set_shader_parameter("emission",value)

func _init():
	var shield=load(SHIELD).instantiate()
	var shards:GPUParticles3D=shield.get_node("Shards")
	material=shards.material_override.duplicate()
	material.set_shader_parameter("effect_decay",0.0)
	var mesh=shards.draw_pass_1
	for i in CRYSTALS.size():
		var crystal=MeshInstance3D.new()
		crystal.mesh=colored(mesh,i)
		crystal.material_override=material
		crystal.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crystal)
		crystals.append(crystal)
	# Chips flaking off the edge, with the shards' own fade and color spread.
	chips=GPUParticles3D.new()
	chips.draw_pass_1=mesh
	chips.material_override=material
	chips.amount=10
	chips.lifetime=.8
	chips.local_coords=true
	chips.emitting=false
	var m:ParticleProcessMaterial=shards.process_material.duplicate()
	m.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_shape_offset=Vector3(-.3,.02,0)
	m.emission_box_extents=Vector3(.03,.2,.04)
	m.direction=Vector3(-1,0,0)
	m.spread=50.0
	m.initial_velocity_min=.12
	m.initial_velocity_max=.3
	m.gravity=Vector3(0,-.5,0)
	m.scale_min=.035
	m.scale_max=.07
	m.particle_flag_align_y=true
	chips.process_material=m
	chips.visibility_aabb=AABB(Vector3.ONE*-1.5,Vector3.ONE*3.0)
	add_child(chips)
	shield.free()
	grow(1.0)

# The shard shader reads its particle's color: red picks where in the noise it
# samples, green its shade, and alpha its fade. A crystal mesh carries those
# as vertex colors, a different red each, and fully opaque.
static func colored(mesh,i):
	var arrays=mesh.get_mesh_arrays()
	var count=arrays[Mesh.ARRAY_VERTEX].size()
	var colors=PackedColorArray()
	colors.resize(count)
	colors.fill(Color(fposmod(i*.37,1.0),fposmod(i*.61,1.0),0,1))
	arrays[Mesh.ARRAY_COLOR]=colors
	var out=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return out

# Crystals at `s` of their full length, rooted where they are.
func grow(s):
	for i in crystals.size():
		var c=CRYSTALS[i]
		var tip=c[1].normalized()
		var side=tip.cross(Vector3.BACK if absf(tip.z)<.9 else Vector3.UP).normalized()
		var length=c[2]*s*LENGTH
		var basis=Basis(side,tip,side.cross(tip)).scaled(Vector3(.85,1,.85)*length/MESH_HEIGHT)
		# Sunk a little into the blade, so each grows out of the steel.
		crystals[i].transform=Transform3D(basis,c[0]+tip*length*.32)
	chips.scale=Vector3.ONE*clampf(s,.6,1.3)

func open():
	pass
