extends Node3D

# All six adventurers and the skeletons share KayKit's Rig_Medium track paths.
const HEROES=["Barbarian","Knight","Rogue","Ranger","Mage","Rogue_Hooded"]
const FOES=["Skeleton_Warrior","Skeleton_Warrior","Skeleton_Minion","Skeleton_Rogue","Skeleton_Mage","Skeleton_Minion"]
const GEAR=["axe_1handed","sword_1handed","dagger","","staff","wand"]
const UNDEAD_GEAR=["Skeleton_Axe","Skeleton_Blade","Skeleton_Blade","","Skeleton_Staff","staff_B"]
# Row-major cells in KayKit's 8-by-4 palettes: main fabric, trim, and a softer accent.
# Each source character has its own mapping even when two classes share a rig.
const HERO_SWATCHES=[Vector3i(7,-1,6),Vector3i(8,-1,-1),Vector3i(9,8,-1),Vector3i(8,-1,7),Vector3i(9,8,10),Vector3i(9,8,-1)]
const FOE_SWATCHES=[Vector3i(18,-1,-1),Vector3i(18,-1,-1),Vector3i(5,-1,-1),Vector3i(18,-1,-1),Vector3i(18,-1,-1),Vector3i(5,-1,-1)]
const ACCENT=preload("res://scripts/shaders/unit_element.gdshader")
static var element_materials={}
const ATTACK=["Melee_1H_Attack_Slice_Diagonal","Melee_1H_Attack_Stab","Melee_1H_Attack_Jump_Chop","Ranged_Bow_Release","Ranged_Magic_Shoot","Ranged_Magic_Summon"]
const LOOPS=["Idle_A","Idle_B","Skeletons_Idle","Running_A","Running_B","Running_HoldingBow","Skeletons_Walking","Jump_Idle","Ranged_Bow_Aiming_Idle","Ranged_Bow_Idle","Melee_Blocking","Cheering","Crouching","Lie_Idle"]
static var library:AnimationLibrary
static var scenes={}
var k
var foe
var rig
var skeleton
var player=AnimationPlayer.new()
var horse
var weapon
var gallop
var horse_rest_pose={}
var wings=[]
var rest_angle=0.0
var spent=false
var map_surfaces=[]
var traveling=false
var feathers=0.0
var flash_tween:Tween
static var flash_material:StandardMaterial3D

static func scene(id):
	if not scenes.has(id):
		scenes[id]=load("res://art/kay/"+id)
	return scenes[id].instantiate()

static func animations():
	if library==null:
		library=AnimationLibrary.new()
		for pack in ["General","MovementBasic","MovementAdvanced","CombatMelee","CombatRanged","Special","Simulation"]:
			var source=scene("Rig_Medium_"+pack+".glb")
			var clips=source.get_node("AnimationPlayer")
			for id in clips.get_animation_list():
				if id in ["RESET","T-Pose"] or library.has_animation(id):
					continue
				var clip=clips.get_animation(id)
				clip.loop_mode=Animation.LOOP_LINEAR if id in LOOPS else Animation.LOOP_NONE
				library.add_animation(id,clip)
			source.free()
	return library

func setup(kind,enemy,element):
	k=kind
	foe=enemy
	rest_angle=(-1 if foe else 1)*(.78 if k==1 else .32)
	rotation.y=rest_angle
	rig=scene((FOES if foe else HEROES)[k]+".glb")
	add_child(rig)
	skeleton=rig.get_node("Rig_Medium/Skeleton3D")
	dye_outfit(element)
	rig.add_child(player)
	player.add_animation_library("",animations())
	var right=(UNDEAD_GEAR if foe else GEAR)[k]
	if right: weapon=attach("handslot.r",right)
	# Turn the axe on its haft, so the edge rather than the poll leads each swing.
	if k==0 and not foe: weapon.rotation.y=PI
	if k==1:
		attach("handslot.l","Skeleton_Shield_Small_A" if foe else "shield_badge")
		mount()
	if k==2: plumage()
	if k==3:
		var bow=attach("handslot.l","bow_withString")
		bow.rotation.z=PI
	if k==5:
		var halo=MeshInstance3D.new()
		var ring=TorusMesh.new()
		ring.inner_radius=.41
		ring.outer_radius=.49
		ring.rings=18
		ring.ring_segments=6
		halo.mesh=ring
		halo.material_override=finish("ffdf63")
		halo.position=Vector3(0,2.43,0)
		halo.rotation.x=.32
		rig.add_child(halo)
	rest(0)
	player.advance(0)

func dye_outfit(element):
	for part in rig.find_children("*","MeshInstance3D",true,false):
		# The skeleton helmet shares its steel swatch with the chest armor.
		var helmet=foe and k in [0,1] and part.name=="Skeleton_Warrior_Helmet"
		var swatches=Vector3i(18,22,-1) if helmet else (FOE_SWATCHES if foe else HERO_SWATCHES)[k]
		var enamel=helmet or (not foe and k==1)
		for i in part.mesh.get_surface_count():
			var source=part.get_active_material(i)
			if not source is BaseMaterial3D or not source.albedo_texture: continue
			var key=[source,swatches,element,enamel]
			if not element_materials.has(key):
				var dye=ShaderMaterial.new()
				dye.shader=ACCENT
				dye.set_shader_parameter("palette",source.albedo_texture)
				dye.set_shader_parameter("swatches",swatches)
				dye.set_shader_parameter("enamel",enamel)
				dye.set_shader_parameter("dye",preload("res://scripts/battle.gd").ELEMENT_COLORS[element])
				element_materials[key]=dye
			part.set_surface_override_material(i,element_materials[key])

func finish(color):
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color(color)
	mat.roughness=.92
	return mat

func attach(bone,id):
	var slot=BoneAttachment3D.new()
	skeleton.add_child(slot)
	slot.bone_name=bone
	var item=scene(id+".gltf")
	slot.add_child(item)
	return item

func mount():
	horse=load("res://art/prototype/animal-horse.glb").instantiate()
	add_child(horse)
	horse.rotation.y=PI/2
	horse.scale=Vector3.ONE*2.16
	horse.position.z=.12
	var coat=finish("73596b" if foe else "ac5b35")
	var mane=finish("473749")
	for mesh in horse.find_children("*","MeshInstance3D",true,false):
		mesh.material_override=mane if mesh.name=="tail" or "leg" in mesh.name else coat
	gallop=horse.get_node("AnimationPlayer")
	gallop.get_animation("run").loop_mode=Animation.LOOP_LINEAR
	# This mount has a run clip but no idle or RESET clip.
	for joint in horse.find_children("*","Node3D",true,false):
		horse_rest_pose[joint]=joint.transform
	rig.position=Vector3(0,.76,-.12)
	rig.scale=Vector3.ONE*.85

# Leaves the rider on foot.
func dismount():
	if not horse: return
	horse.free()
	horse=null
	gallop=null
	horse_rest_pose.clear()
	rig.position=Vector3.ZERO
	rig.scale=Vector3.ONE

func plumage():
	var white=finish("fff5da" if not foe else "d6bdea")
	for sign_x in [-1,1]:
		var pivot=Node3D.new()
		pivot.position=Vector3(.24*sign_x,1.02,-.21)
		rig.add_child(pivot)
		wings.append(pivot)
		for i in 3:
			var feather=MeshInstance3D.new()
			feather.mesh=SphereMesh.new()
			feather.mesh.radial_segments=8
			feather.mesh.rings=4
			feather.scale=Vector3(1.13-i*.21,.148,.18)
			feather.position=Vector3(sign_x*(.64-i*.11),.44-.25*i,0)
			feather.rotation.z=sign_x*(.61-i*.16)
			feather.material_override=white
			pivot.add_child(feather)

# Turns the unit white for a moment, as it's hit.
func flash(duration):
	if not flash_material:
		flash_material=StandardMaterial3D.new()
		flash_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		preload("res://scripts/bloom.gd").shine(flash_material,1.7)
	if flash_tween: flash_tween.kill()
	whiten(flash_material)
	flash_tween=create_tween()
	flash_tween.tween_interval(duration)
	flash_tween.tween_callback(whiten.bind(null))

func whiten(material):
	for part in find_children("*","MeshInstance3D",true,false): part.material_overlay=material

func _process(dt):
	if not is_visible_in_tree(): return
	feathers+=dt
	if k==2:
		var beat=sin(feathers*(13 if traveling else 6))*.50
		wings[0].rotation.z=-beat
		wings[1].rotation.z=beat
	if horse and traveling:
		rig.position.y=.76+.07*sin(feathers*19)

func set_spent(value):
	if value==spent: return
	spent=value
	if map_surfaces.is_empty():
		var shades={}
		for part in find_children("*","MeshInstance3D",true,false):
			if not part.mesh: continue
			var originals=[]
			var grays=[]
			for i in part.mesh.get_surface_count():
				var source=part.get_active_material(i)
				if not shades.has(source):
					var gray
					if source is ShaderMaterial and source.shader==ACCENT:
						gray=source.duplicate()
						gray.set_shader_parameter("spent",true)
					else:
						gray=ShaderMaterial.new()
						gray.shader=preload("res://scripts/shaders/spent.gdshader")
						if source is BaseMaterial3D:
							gray.set_shader_parameter("tint",source.albedo_color)
							gray.set_shader_parameter("palette",source.albedo_texture)
					shades[source]=gray
				originals.append(part.get_surface_override_material(i))
				grays.append(shades[source])
			map_surfaces.append({"part":part,"override":part.material_override,"originals":originals,"grays":grays})
	for entry in map_surfaces:
		var part=entry.part
		part.material_override=null if spent else entry.override
		var surfaces=entry.grays if spent else entry.originals
		for i in surfaces.size():
			part.set_surface_override_material(i,surfaces[i])

func face(delta,combat=false):
	if delta.length_squared()>0:
		rotation.y=atan2(delta.x,delta.y)
		if combat and not delta.x:
			rotation.y+=.51 if delta.y>0 else -.51

func play(id,duration=0.0,blend=.06):
	player.clear_queue()
	var clip=player.get_animation(id)
	var rate=clip.length/duration if duration>0 else 1.0
	if player.current_animation==id and clip.loop_mode==Animation.LOOP_NONE:
		player.seek(0)
	player.play(id,blend,rate)

func move():
	traveling=true
	if horse:
		gallop.play("run")
		play("Melee_Blocking")
	elif k==2: play("Jump_Idle")
	elif k==3: play("Running_HoldingBow")
	else: play("Running_B" if foe else "Running_A",.37)

func rest(blend=.10):
	traveling=false
	rotation.y=rest_angle
	if horse:
		gallop.stop()
		for joint in horse_rest_pose:
			joint.transform=horse_rest_pose[joint]
		rig.position.y=.76
	play("Ranged_Bow_Idle" if k==3 else ("Skeletons_Idle" if foe else ("Idle_B" if k in [2,4,5] else "Idle_A")),0,blend)

func acknowledge(waiting=false):
	var clip="Melee_Block" if waiting and k<3 else "Waving"
	if k==3: clip="Ranged_Bow_Draw"
	elif k>=4: clip="Ranged_Magic_Raise"
	play(clip,.48 if waiting else .58)
	player.queue("Ranged_Bow_Idle" if k==3 else "Idle_A")

func strike(duration,critical):
	var clip=ATTACK[k]
	if critical and k==0: clip="Melee_1H_Attack_Chop"
	if critical and k==4: clip="Ranged_Magic_Spellcasting"
	play(clip,duration,.045)

func react(damage,healed,lethal,critical,duration):
	if lethal:
		play("Skeletons_Death" if foe else "Death_A",duration)
	elif damage==0:
		play("Dodge_Backward" if not healed else "Idle_B",duration)
	elif healed:
		play("Cheering",duration)
	else:
		play("Hit_B" if critical else "Hit_A",duration)
