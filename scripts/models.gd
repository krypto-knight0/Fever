extends Node3D

# Preserve a 100 px projected tile on both axes when the view tilts.
const PITCH = 46.0
const ANGLE = deg_to_rad(PITCH)
const Z = 1.0 / sin(ANGLE)
const LIFT_OFFSET = cos(ANGLE) * Z
const FOOT_Y = .17
# Center the ground-contact bounds, including the front steps.
const FORT_OFFSET_Z = -.0482
# Battle grass writes depth below .020, even at its maximum wind-blown height.
const RANGE_Y = .024
const PEAKS = ["nature/Rock_1_J_Color1","nature/Rock_1_L_Color1","nature/Rock_1_M_Color1"]
const Actor=preload("res://scripts/kay_actor.gd")
const GrassField=preload("res://scripts/grass_field.gd")
const BOSS_SIZE=1.35
var data
var actors={}
var kit=preload("res://scripts/kits.gd").new()
var ambience=preload("res://scripts/map_ambience.gd").new()
var camera
var sun: DirectionalLight3D
var grass_field=null
var rockfalls=null
const Settings=preload("res://scripts/settings.gd")
var heal_effects: Node3D
var sky_offset=0.0
var overlay
var rng=RandomNumberGenerator.new()
var mat=StandardMaterial3D.new()
var vertices=PackedVector3Array()
var colors=PackedColorArray()
var tint_alpha=1.0

func _ready():
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=14
	camera.far=38
	camera.rotation_degrees.x=-PITCH
	camera.position=Vector3(3,0,5*Z)+camera.basis.z*20.0
	add_child(camera)
	camera.current=true
	kit.ambience(camera,Color("83bb98"))

func tri(a,b,c,color,shade=1.0):
	var col=Color(color) if color is String else color
	col=Color(col.r*shade,col.g*shade,col.b*shade,tint_alpha)
	for v in [a,b,c]:
		vertices.append(v)
		colors.append(col)

func finish(parent,material=mat):
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices
	arr[Mesh.ARRAY_COLOR]=colors
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var inst=MeshInstance3D.new()
	inst.mesh=mesh
	inst.material_override=material
	parent.add_child(inst)
	vertices=PackedVector3Array()
	colors=PackedColorArray()
	return inst

func flat(x,y,z,w,h,col):
	var a=Vector3(x-w/2,y,z-h/2)
	var b=a+Vector3(w,0,0)
	var d=a+Vector3(0,0,h)
	tri(a,b,d,col)
	tri(b,b+d-a,d,col)

func place(id,at,stretch,yaw=0.0):
	var obj=MeshInstance3D.new()
	obj.mesh=kit.geometry(id)
	obj.transform=Transform3D(Basis(Vector3.UP,yaw).scaled(stretch),at)
	match id:
		"medieval/tree_single_A","medieval/tree_single_B": ambience.surface(obj,ambience.FOLIAGE,data!=null)
		"medieval/square_river": ambience.surface(obj,ambience.RIVER,data!=null)
		"medieval/square_grass": ambience.surface(obj,ambience.TURF,data!=null)
		"medieval/building_barracks_yellow": ambience.surface(obj,ambience.FORTRESS,data!=null)
		_: if data!=null: ambience.surface(obj,ambience.GROUND,true)
	add_child(obj)
	return obj

func ground(p,t):
	var pos=Vector3(p.x,0,p.y*Z)
	var base="medieval/square_river" if t in [3,4] else "medieval/square_grass"
	var tile=place(base,pos,Vector3(.495,.21,.495*Z))
	# Flat tile tops receive shadows. Casting from their bevels stripes the field.
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var yaw=(rng.randi()%4)*PI/2
	match t:
		1:
			var side=-1 if rng.randf()<.5 else 1
			place("medieval/tree_single_A",pos+Vector3(-.21*side,0,-.03),Vector3.ONE*.95,yaw)
			place("medieval/tree_single_B",pos+Vector3(.20*side,0,.32),Vector3.ONE*.88,yaw+PI/2)
		2:
			var peak=PEAKS[rng.randi_range(0,PEAKS.size()-1)]
			var bounds=kit.geometry(peak).get_aabb()
			var width=maxf(bounds.size.x,bounds.size.z)
			# Art direction for the two riverbank peaks on the opening map.
			if data!=null and data.rng.seed==0:
				if p==Vector2i(4,5): yaw+=PI/4
				if p==Vector2i(2,8): pos+=Vector3(.021,0,-.083)
			# The base sits centered on its tile. The peak may rise past the tile above.
			var cliff=place(peak,pos,Vector3(.90/width,.75/bounds.size.y,1.05/width),yaw)
			var center=bounds.get_center()
			cliff.position-=cliff.basis*Vector3(center.x,bounds.position.y,center.z)
			if data!=null: ambience.add_cliff(cliff,p)
		4:
			# The source deck runs 30 degrees east of north. Stretch its span
			# across both banks on the board's projected north-south axis.
			place("medieval/building_bridge_A",pos+Vector3.UP*.012,Vector3(2.25,.46,.49*Z),-PI/6)
		5:
			place("medieval/building_barracks_yellow",pos+Vector3(0,0,FORT_OFFSET_Z),Vector3(.62,.39,.66))

func plant_grass(tiles: Dictionary):
	var land=[]
	for p in tiles:
		if tiles[p] not in [3,4]: land.append(p)
	if land.is_empty(): return
	var field=GrassField.new()
	var material=ambience.field_material(GrassField.BLADE_SHADER,data!=null)
	field.plant(land,Z,data.rng.seed if data else 47,material)
	add_child(field)
	grass_field=field

func apply_settings():
	if not sun: return
	sun.shadow_enabled=Settings.values.shadows
	if grass_field: Settings.thin_grass(grass_field)
	if rockfalls: rockfalls.visible=Settings.values.particles and Settings.values.map_fx
	ambience.apply_settings()
	ambience.daylight(sky_offset,(data.ROWS-1)*.5*Z,sun)

func build(b):
	data=b
	grass_field=null
	rng.seed=b.rng.seed+83
	for child in get_children():
		if child!=camera:
			child.queue_free()
	actors.clear()
	overlay=null
	sun=kit.light(self,true)
	sun.rotation_degrees=Vector3(-57,-113,0)
	sun.directional_shadow_max_distance=30
	sun.shadow_opacity=.76
	sun.shadow_bias=.035
	sun.shadow_normal_bias=.50
	sun.shadow_blur=1.7
	sky_offset=fposmod(b.rng.seed*1.618,213.0)
	heal_effects=Node3D.new()
	add_child(heal_effects)
	flat(3,-0.22,(b.ROWS-1)*.5*Z,b.W+2,(b.ROWS+2)*Z,"50886b")
	# Append scenery after the playable tiles to preserve seeded trees and peaks.
	var scenery=b.tiles.duplicate()
	var last=Vector2i(b.W-1,b.ROWS-1)
	for y in range(-1,b.ROWS+1):
		for x in range(-1,b.W+1):
			var p=Vector2i(x,y)
			if not b.inside(p):
				scenery[p]=b.tiles[p.clamp(Vector2i.ZERO,last)]
	for p in scenery:
		ground(p,scenery[p])
	plant_grass(scenery)
	rockfalls=ambience.build_rockfalls(self)
	apply_settings()
	finish(self).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var footprint=PlaneMesh.new()
	footprint.size=Vector2(.64,.56)
	var shadow_material=ShaderMaterial.new()
	shadow_material.shader=preload("res://scripts/shaders/map_contact_shadow.gdshader")
	shadow_material.render_priority=1
	footprint.material=shadow_material
	for i in data.units.size():
		var u=data.units[i]
		var body=Node3D.new()
		add_child(body)
		var contact=MeshInstance3D.new()
		contact.mesh=footprint
		contact.position.y=.026
		contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(contact)
		var pivot=Node3D.new()
		body.add_child(pivot)
		pivot.rotation.x=-ANGLE+.21
		pivot.position=Vector3(0,.065,.05)
		var model=Actor.new()
		pivot.add_child(model)
		model.setup(u.k,u.foe,u.e)
		for part in model.find_children("*","GeometryInstance3D",true,false):
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.player.seek(.27*i,true)
		actors[i]=[body,model]
	sync()

func point(p):
	var lift=[0.0,.72,.68,0.06,.12,.65][data.tiles.get(p,0)]
	return Vector3(p.x,lift,(p.y+FOOT_Y)*Z+lift*LIFT_OFFSET)

func fortress_pulse(p):
	var ring=CylinderMesh.new()
	ring.top_radius=.50
	ring.bottom_radius=.50
	ring.height=1.0
	ring.radial_segments=32
	ring.rings=0
	ring.cap_top=false
	ring.cap_bottom=false
	var material=ShaderMaterial.new()
	material.shader=preload("res://scripts/shaders/fortress_heal.gdshader")
	var glow=MeshInstance3D.new()
	glow.mesh=ring
	glow.material_override=material
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.scale=Vector3(1.12,1.36,1.24)
	glow.position=Vector3(p.x,.70,p.y*Z)
	heal_effects.add_child(glow)
	var rise=glow.create_tween()
	rise.tween_method(func(value): material.set_shader_parameter("progress",value),0.0,1.0,.87)
	rise.tween_callback(glow.queue_free)

func sync():
	for i in actors:
		var u=data.units[i]
		var a=actors[i]
		a[0].visible=u.hp>0
		a[0].position=point(u.p)
		a[1].scale=Vector3.ONE*[.325,.295,.34,.35,.31,.34][u.k]*(BOSS_SIZE if u.get("boss",false) else 1.0)
		a[1].set_spent(u.spent)

func range_edges(cells,color,height):
	for p in cells:
		for dir in data.DIR:
			if cells.has(p+dir): continue
			var x=p.x+dir.x*.48
			var z=(p.y+dir.y*.48)*Z+height*LIFT_OFFSET
			flat(x,height,z,.04 if dir.x else .99,(.04 if dir.y else .99)*Z,color)

func range_fill(p,height,color):
	flat(p.x,height,p.y*Z+height*LIFT_OFFSET,0.966,Z-0.038,color)

func ranges(moves,attack,support={},danger={}):
	if is_instance_valid(overlay):
		overlay.queue_free()
		overlay=null
	if not moves and not attack and not danger and not support:
		return
	tint_alpha=0.62
	for p in moves:
		range_fill(p,RANGE_Y,"208dff")
	for p in attack:
		if not moves.has(p) and not support.has(p):
			range_fill(p,RANGE_Y,"ff5053")
	for p in support:
		range_fill(p,RANGE_Y+.001,"32e99b")
	tint_alpha=.36
	for p in danger:
		if moves.has(p) or attack.has(p) or support.has(p):
			# An edge band leaves the unit's own move/attack color readable.
			var height=RANGE_Y+.002
			flat(p.x-.40,height,p.y*Z+height*LIFT_OFFSET,.12,Z-.038,"93376c")
		else:
			range_fill(p,RANGE_Y,"af498a")
	tint_alpha=1.0
	var outer=attack.duplicate()
	outer.merge(moves)
	range_edges(outer,"f25554",RANGE_Y+.004)
	range_edges(support,"39c59a",RANGE_Y+.006)
	range_edges(moves,"278ce6",RANGE_Y+.008)
	range_edges(danger,"93376c",RANGE_Y+.010)
	var m=mat.duplicate()
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay=finish(self,m)
	overlay.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tint_alpha=1.0

func idle(t,active):
	ambience.daylight(t+sky_offset,(data.ROWS-1)*.5*Z,sun)
	for i in actors:
		var model=actors[i][1]
		var unit=data.units[i]
		model.position.y=(.06+.035*sin(t*5+i) if unit.k==2 else 0.0)
		if unit==active and not model.traveling:
			model.position.y+=.012*sin(t*4)

func character(u):
	return actors[data.units.find(u)][1]
