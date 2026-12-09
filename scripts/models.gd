extends Node3D

# Preserve a 100 px projected tile on both axes when the view tilts.
const PITCH = 46.0
const ANGLE = deg_to_rad(PITCH)
const Z = 1.0 / sin(ANGLE)
const LIFT_OFFSET = cos(ANGLE) * Z
const FOOT_Y = .29
const Actor=preload("res://scripts/kay_actor.gd")
var data
var actors={}
var kit=preload("res://scripts/kits.gd").new()
var camera
var overlay
var rng=RandomNumberGenerator.new()
var mat=StandardMaterial3D.new()
var vertices=PackedVector3Array()
var colors=PackedColorArray()
var origin=Vector3.ZERO
var tint_alpha=1.0

func _ready():
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=14
	camera.rotation_degrees.x=-PITCH
	camera.position=Vector3(3,0,5*Z)+camera.basis.z*20.0
	add_child(camera)
	camera.current=true
	kit.ambience(camera,Color("83bb98"))

func tri(a,b,c,color,shade=1.0):
	var col=Color(color) if color is String else color
	col=Color(col.r*shade,col.g*shade,col.b*shade,tint_alpha)
	for v in [a,b,c]:
		vertices.append(v+origin)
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

func shadow(x,z,w,h,col="639462",height=0.012):
	for i in 14:
		var a=TAU*i/14
		var b=TAU*(i+1)/14
		var p=Vector3(x,height,z)
		tri(p,p+Vector3(w*cos(a),0,h*sin(a)),p+Vector3(w*cos(b),0,h*sin(b)),col)

func place(id,at,stretch,yaw=0.0):
	var obj=MeshInstance3D.new()
	obj.mesh=kit.geometry(id)
	obj.transform=Transform3D(Basis(Vector3.UP,yaw).scaled(stretch),at)
	add_child(obj)
	return obj

func ground(p,t):
	var pos=Vector3(p.x,0,p.y*Z)
	var id=["tile","tile-tree-quad","tile","tile-river-straight","tile-river-bridge"][t]
	var yaw=0.0
	if t in [3,4]:
		yaw=PI/2
	elif t in [1,2]:
		yaw=(rng.randi()%4)*PI/2
		if t==1 and rng.randf()<.28:
			id="tile-tree-double"
	var scale_y=[1.0,.86,1.0,.86,.86][t]
	var tile=place(id,pos-Vector3.UP*.2*scale_y,Vector3(.987,scale_y,Z-.014),yaw)
	if t in [0,2]:
		tile.material_override=kit.finish([Color("93c664"),Color("98c968"),Color("97c768")][(p.x+p.y*5)%3])
		tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if t==0:
		var roll=rng.randf()
		var offset=Vector3(.29 if p.x%2 else -.29,.004,.32 if rng.randf()<.5 else -.32)
		if roll<.73:
			var decor="flowers" if roll<.19 else ("stones" if roll<.27 else "grass")
			place(decor,pos+offset,Vector3.ONE*(.31 if decor=="grass" else .39),rng.randf()*TAU)
		if roll>.86:
			place("mushrooms",pos-offset+Vector3.UP*.008,Vector3.ONE*.32)
	if t==2:
		place("detail-rocks-large",pos,Vector3(.99,1.63,1.08),yaw).material_override=kit.finish(Color("8d9d9d"))
		place("rocks",pos+Vector3(-.15,.01,.27),Vector3(.58,.84,.64),yaw)

func build(b):
	data=b
	rng.seed=b.rng.seed+83
	for child in get_children():
		if child!=camera:
			child.queue_free()
	actors.clear()
	overlay=null
	origin=Vector3.ZERO
	kit.light(self,true).light_energy=.50
	flat(3,-0.22,(b.ROWS-1)*.5*Z,8,(b.ROWS+1)*Z,"50886b")
	for p in data.tiles:
		ground(p,data.tiles[p])
	finish(self)
	origin=Vector3.ZERO
	for i in data.units.size():
		var u=data.units[i]
		var body=Node3D.new()
		add_child(body)
		shadow(0.04,0.038,0.39,0.306,"476752",0.023)
		shadow(0,0,0.377,0.30,"8b3942" if u.foe else "26526b",0.03)
		shadow(0,0,0.35,0.27,"ff8270" if u.foe else "fff8dd",0.035)
		finish(body)
		var pivot=Node3D.new()
		body.add_child(pivot)
		pivot.rotation.x=-ANGLE+.21
		pivot.position=Vector3(0,.065,.05)
		var model=Actor.new()
		pivot.add_child(model)
		model.setup(u.k,u.foe)
		model.player.seek(.27*i,true)
		actors[i]=[body,model]
	sync()

func point(p):
	var lift=[0.0,.72,.68,0.06,.12][data.tiles.get(p,0)]
	return Vector3(p.x,lift,(p.y+FOOT_Y)*Z+lift*LIFT_OFFSET)

func sync():
	for i in actors:
		var u=data.units[i]
		var a=actors[i]
		a[0].visible=u.hp>0
		a[0].position=point(u.p)
		a[1].scale=Vector3.ONE*[.325,.295,.34,.35,.31,.34][u.k]
		a[1].set_spent(u.spent)

func ranges(moves,attack,healing=false,danger={}):
	if is_instance_valid(overlay):
		overlay.queue_free()
		overlay=null
	if not moves and not attack and not danger:
		return
	origin=Vector3.ZERO
	tint_alpha=0.62
	for p in moves:
		flat(p.x,0.091,p.y*Z+.091*LIFT_OFFSET,0.966,Z-0.038,"208dff")
	for p in attack:
		if not moves.has(p):
			flat(p.x,0.092,p.y*Z+.092*LIFT_OFFSET,0.966,Z-0.038,"32ecd1" if healing else "ff5053")
	tint_alpha=.36
	for p in danger:
		if not moves.has(p) and not attack.has(p):
			flat(p.x,0.092,p.y*Z+.092*LIFT_OFFSET,0.966,Z-0.038,"af498a")
	var m=mat.duplicate()
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay=finish(self,m)
	tint_alpha=1.0

func idle(t,active):
	for i in actors:
		var model=actors[i][1]
		var unit=data.units[i]
		model.position.y=(.06+.035*sin(t*5+i) if unit.k==2 else 0.0)
		if unit==active and not model.traveling:
			model.position.y+=.012*sin(t*4)

func character(u):
	return actors[data.units.find(u)][1]
