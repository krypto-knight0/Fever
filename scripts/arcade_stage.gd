extends Node3D

# Stage coordinates use 100 pixels per world unit on the interaction plane.
const Kit=preload("res://scripts/kits.gd")
const GOLD=Color("ffc43f")
const TILE=Color("374a70")
var kit=Kit.new()
var camera=Camera3D.new()
var env
var pool=[]
var cursor=0
var previous
const Actor=preload("res://scripts/kay_actor.gd")
var hero
var other
var hero_meshes=[]
var opponent_meshes=[]
var opponent_flashing=false
var road_full_materials={}
var road_fade_materials={}
const Aura=preload("res://scripts/power_aura.gd")
var auras=[]
var axe_sparks
var rear_hooves=[]
var white_flash=StandardMaterial3D.new()
var flashing=false
var previous_tier=-1
var clouds=ShaderMaterial.new()
var scenery=[]
var road_mat=ShaderMaterial.new()
var track=MeshInstance3D.new()
var meadow=ShaderMaterial.new()
var grid=ShaderMaterial.new()
var sun=MeshInstance3D.new()
var trails=preload("res://scripts/flight_trails.gd").new()

func _ready():
	white_flash.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	position=Vector3(100,0,0)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=14
	camera.position.z=16
	add_child(camera)
	env=kit.ambience(camera,Color("8fd9f0"))
	kit.light(self)
	for amount in [.62,.38,.14,-1.0]:
		var material=ShaderMaterial.new()
		material.shader=preload("res://scripts/shaders/parallax.gdshader")
		material.set_shader_parameter("palette",preload("res://art/platformer/Textures/colormap.png"))
		material.set_shader_parameter("density",amount)
		scenery.append(material)
	clouds.shader=preload("res://scripts/shaders/cloud.gdshader")
	road_mat.shader=preload("res://scripts/shaders/road.gdshader")
	meadow.shader=preload("res://scripts/shaders/meadow.gdshader")
	grid.shader=preload("res://scripts/shaders/arcade_grid.gdshader")
	track.mesh=QuadMesh.new()
	track.material_override=road_mat
	add_child(track)
	sun.mesh=QuadMesh.new()
	sun.mesh.size=Vector2(3.38,3.38)
	sun.material_override=ShaderMaterial.new()
	sun.material_override.shader=preload("res://scripts/shaders/sun.gdshader")
	add_child(sun)
	add_child(trails)
	hide()

func enter(game):
	if not visible:
		previous=game.get_viewport().get_camera_3d()
		if not game.entering: suspend_world()
	clear_cast()
	camera.size=14
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE if game.k==2 else Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation=Vector3(-.072,-.55,0) if game.k==2 else Vector3.ZERO
	camera.position=camera.basis.z*16
	trails.basis=Basis.IDENTITY
	if game.k==2:
		camera.fov=rad_to_deg(2.0*atan(700.0/game.FLIGHT_DISTANCE))
		camera.position=camera.basis.z*(game.FLIGHT_DISTANCE+game.FLIGHT_PLANE)*.01
		var scale_xy=(camera.position.length()-trails.DEPTH)*100.0/game.FLIGHT_DISTANCE
		trails.basis=camera.basis.scaled_local(Vector3(scale_xy,scale_xy,1))
	track.visible=game.k!=2
	sun.visible=game.k<4
	trails.visible=game.k in [1,2]
	if game.k in [4,5]:
		track.material_override=grid
		track.mesh.size=Vector2(7.2,14)
		track.position=Vector3(0,0,-6)
		grid.set_shader_parameter("healer",game.k==5)
	elif game.k in [0,3]:
		track.material_override=meadow
		var ground=game.target_ground() if game.k==3 else 718.0
		meadow.set_shader_parameter("clearing_y",(ground-440)/975.0)
		track.mesh.size=Vector2(7.5,9.75)
		track.position=Vector3(0,-2.275,-2.15)
	elif game.k==1:
		prepare_road_materials()
		track.material_override=road_mat
		var h=1400-game.ROAD_HORIZON
		track.mesh.size=Vector2(7.2,h*.01)
		track.position=Vector3(0,-game.ROAD_HORIZON*.005,-2.15)
		road_mat.set_shader_parameter("lane_width",game.LANE_WIDTH)
		road_mat.set_shader_parameter("crest_drop",game.CREST_DROP/game.ROAD_RUN)
		road_mat.set_shader_parameter("projection_depth",h/game.ROAD_RUN)
	hero=cast(game.player)
	flashing=false
	previous_tier=-1
	if game.k<=2:
		hero_meshes=hero.find_children("*","MeshInstance3D",true,false)
	if game.k==0:
		var edge=Aura.new()
		hero.weapon.add_child(edge)
		edge.position=Vector3(-.30,.70,0)
		var shoulder=Aura.new()
		hero.add_child(shoulder)
		shoulder.position=Vector3(-.18,1.62,-.26)
		shoulder.scale=Vector3.ONE*1.28
		auras.assign([edge,shoulder])
		axe_sparks=preload("res://scripts/axe_sparks.gd").new()
		axe_sparks.blade=edge
		hero.add_child(axe_sparks)
	elif game.k==1:
		for foot in ["leg-back-left","leg-back-right"]:
			rear_hooves.append(hero.horse.find_child(foot,true,false))
	if game.k!=4:
		other=cast(game.victim)
		if game.k==0: opponent_meshes=other.find_children("*","MeshInstance3D",true,false)
		if game.k in [1,2]: other.hide()
	match game.k:
		1,2: hero.move()
		3:
			hero.play("Ranged_Bow_Idle")
			if other.k==1 or other.k==2: other.move()
			else: other.play("Skeletons_Walking",.84)
	camera.make_current()
	show()
	for material in scenery:
		material.set_shader_parameter("mist",Color("ffe5bc") if game.k==0 else Color("b1e2f2"))
	clouds.set_shader_parameter("shadow",Color("edb99e") if game.k==0 else Color("9fcee9"))
	clouds.set_shader_parameter("light",Color("fff9e6") if game.k==0 else Color("fcffff"))
	env.background_color=[Color("ffdb9e"),Color("a5def3"),Color("8ed9ed"),Color("a8e1f0"),Color("202b49"),Color("123e52")][game.k]
	render_game(game)

func leave():
	hide()
	clear_cast()
	restore_world()

func suspend_world():
	if is_instance_valid(previous) and previous!=camera:
		previous.get_parent().hide()
		previous.get_parent().process_mode=Node.PROCESS_MODE_DISABLED

func restore_world():
	if is_instance_valid(previous) and previous!=camera:
		previous.get_parent().process_mode=Node.PROCESS_MODE_INHERIT
		previous.get_parent().show()
	previous=null

func cast(unit):
	var body=Actor.new()
	add_child(body)
	body.setup(unit.k,unit.foe,unit.e)
	return body

func clear_cast():
	hero_meshes.clear()
	opponent_meshes.clear()
	opponent_flashing=false
	auras.clear()
	axe_sparks=null
	rear_hooves.clear()
	trails.reset_hooves()
	for body in [hero,other]:
		if is_instance_valid(body): body.free()
	hero=null
	other=null

func pose_at(body,x,y,z,scale_factor,yaw,tilt=0.0):
	body.position=camera.basis*Vector3(x-360,700-y,z)*.01
	body.rotation=Vector3(0,yaw,tilt)
	body.scale=Vector3.ONE*scale_factor

func aim_bow():
	hero.play("Ranged_Bow_Draw",.36)
	hero.player.queue("Ranged_Bow_Aiming_Idle")

func swing(g):
	axe_sparks.swing(g.RESULT_COLORS[g.current_grade()])
	hero.play("Melee_1H_Attack_Slice_Horizontal" if g.score%2 else "Melee_1H_Attack_Chop",.35)
	hero.player.queue("Idle_A")

func reward(g):
	match g.k:
		0:
			other.play("Hit_B",.29)
			other.player.queue("Melee_Blocking")
			if g.swipe_hits>=2:
				axe_sparks.combo(g.swipe_hits,g.RESULT_COLORS[g.current_grade()])
				auras[0].flare(g.swipe_hits)
		3:
			other.process_mode=Node.PROCESS_MODE_INHERIT
			other.play("Hit_B",.42)
		4:
			hero.play("Ranged_Magic_Spellcasting",.55)
			hero.player.queue("Idle_A")
		5:
			hero.play("Ranged_Magic_Raise",.39)
			hero.player.queue("Idle_B")

func conclude(g):
	match g.k:
		0,1,2:
			other.show()
			if g.k!=0 or other.player.current_animation!="Hit_B":
				other.play("Melee_Blocking")
			if g.k==0:
				axe_sparks.swing(g.RESULT_COLORS[g.result],.86)
				hero.play("Melee_1H_Attack_Slice_Horizontal",.86)
			if g.k==2: hero.play("Jump_Idle")
		4: hero.play("Ranged_Magic_Spellcasting",.76)
		5:
			hero.play("Ranged_Magic_Raise",.68)
			if g.result>0: other.play("Cheering",.64)

# Reuse instances across frames. A mesh is only requested when a slot changes.
func prop(id,x,y,z,w,h,d,rot=Vector3.ZERO,color=null,road_materials=null):
	if cursor==pool.size():
		var node=MeshInstance3D.new()
		add_child(node)
		pool.append([node,"",Vector3.ZERO,Vector3.ONE])
	var entry=pool[cursor]
	cursor+=1
	var obj=entry[0]
	if entry[1]!=id:
		obj.mesh=kit.geometry(id)
		var bounds=obj.mesh.get_aabb()
		entry[1]=id
		entry[2]=bounds.get_center()
		entry[3]=bounds.size
	obj.visible=true
	var material=kit.finish(color) if color!=null else null
	if road_materials!=null:
		material=road_materials[material if material else obj.mesh.surface_get_material(0)]
	obj.material_override=material
	var basis=Basis.from_euler(rot).scaled_local(Vector3(w,h,d)*.01/entry[3])
	if id.begins_with("block-") or id.begins_with("cloud"):
		basis=camera.basis*basis
	obj.transform=Transform3D(basis,camera.basis*Vector3(x-360,700-y,z)*.01-basis*entry[2])
	return obj

func update_grade_effects(g):
	var tier=g.current_grade()
	if previous_tier!=tier:
		var tint=g.RESULT_COLORS[tier]
		if g.k==0:
			for aura in auras: aura.set_grade(tier,tint)
		elif g.k in [4,5]:
			var element=g.ELEMENT[g.player.e]
			grid.set_shader_parameter("element",element if tier==0 else element.lerp(tint,.81))
		previous_tier=tier
	var hit=g.fx.hit_flash>0
	if flashing!=hit:
		flashing=hit
		for part in hero_meshes:
			part.material_overlay=white_flash if hit else null
	if g.k==0:
		var shield_hit=not g.fx.cuts.is_empty() and g.fx.cuts.back()[3]<.12
		if shield_hit!=opponent_flashing:
			opponent_flashing=shield_hit
			for part in opponent_meshes:
				part.material_overlay=white_flash if shield_hit else null

func render_game(g):
	update_grade_effects(g)
	cursor=0
	if g.k in [0,1,2,3]:
		landscape(g)
	else:
		grid.set_shader_parameter("phase",g.fx.clock)
		for i in 3:
			var pulse=g.fx.ripples[i] if i<g.fx.ripples.size() else Vector3(0,0,-10)
			grid.set_shader_parameter("hit"+str(i),pulse)
	match g.k:
		0: slicing(g)
		1: road(g)
		2: flight(g)
		3: archery(g)
		4: puzzle(g)
		5: healing(g)
	for i in range(cursor,pool.size()):
		pool[i][0].visible=false

func landscape(g):
	var sky_z=-4500.0 if g.k==2 else -1400.0
	var sun_z=sky_z-300.0
	var sky_scale=(g.FLIGHT_DISTANCE+g.FLIGHT_PLANE-sun_z)/g.FLIGHT_DISTANCE if g.k==2 else 1.0
	sun.basis=camera.basis.scaled_local(Vector3.ONE*sky_scale)
	sun.position=camera.basis*Vector3((-2.24 if g.k==3 else 1.91)*sky_scale,3.94*sky_scale,sun_z*.01)
	sun.material_override.set_shader_parameter("phase",g.t)
	var breeze=g.flight_scroll*78 if g.k==2 else g.t*15
	for i in 6:
		var x=fposmod(439.0*i-breeze+248,1130)-205
		var y=[273,364,475,580,648,424][i]
		var width=[211,168,257,177,228,122][i]
		var z=sky_z+i*5
		var factor=(g.FLIGHT_DISTANCE+g.FLIGHT_PLANE-z)/g.FLIGHT_DISTANCE if g.k==2 else 1.0
		width*=factor
		var cloud=prop("cloud-wide" if i%2 else "cloud",360+(x-360)*factor,700+(y-700)*factor,z,width,width*(.32 if i%2 else .43),84)
		cloud.material_override=clouds
	if g.k in [0,1,3]:
		for i in 6:
			var hill=prop("cloud-wide",i*164-31,483+(i%3)*24,-1170,441,257,88)
			hill.material_override=kit.finish(Color("76bbb0" if i%2 else "6baea5"))
		return
	# Parallel banks run along the same diagonal as the gates. Real depth
	# shrinks the far trees and exposes more of the course to the right.
	for layer in 3:
		var spacing=[216.0,188.0,162.0][layer]
		var count=[13,12,11][layer]
		var scroll=g.flight_scroll*g.FLIGHT_SPEED
		for i in count:
			var x=fposmod(i*spacing-scroll,count*spacing)-[620,470,330][layer]
			var z=g.FLIGHT_PLANE-g.course_depth(x)-[1550,990,477][layer]
			var y=[850,1060,1330][layer]+sin(i*3.7)*[102,63,18][layer]
			var id=["block-grass-large-tall","block-grass-overhang-large-tall","block-grass"][layer]
			var width=spacing*sqrt(1+g.FLIGHT_SLOPE*g.FLIGHT_SLOPE)
			var land=prop(id,x,y+530,z,width+2,1060,298,Vector3(0,atan(g.FLIGHT_SLOPE),0))
			land.material_override=scenery[layer]
			if layer==2:
				plant(["mushrooms","flowers","grass"][i%3],x,y,z,89,57,72,i,layer)
			else:
				plant("tree-pine" if i%3 or layer==0 else "tree",x,y,z,148,235+53*cos(i),151,i,layer)

func plant(id,x,ground,z,w,h,d,yaw,layer):
	# A pure yaw preserves the mesh's bottom edge at the ground coordinate.
	var model=prop(id,x,ground-h*.5,z,w,h,d,Vector3(0,yaw,0))
	model.material_override=scenery[layer]

func jewel(x,y,z,diameter,index,spin,palette):
	prop("jewel",x,y,z,diameter,diameter,diameter*.87,Vector3(-.07,spin,.12*sin(spin)),palette[index])

func slicing(g):
	var dash=smoothstep(.0,.61,g.finish_progress())
	var enemy_x=410+57*dash
	var ground=718+276*dash
	var scale_factor=1.04+.81*dash
	meadow.set_shader_parameter("clearing_y",(ground-440)/975.0)
	meadow_edges()
	prop("shape-cylinder",enemy_x,ground,45,190*scale_factor,8,54*scale_factor,Vector3(1.52,0,0),Color("a77550"))
	pose_at(other,enemy_x,ground,215,scale_factor*(.83 if other.k==1 else 1.0),-.40)
	pose_at(hero,57+46*dash,1562-45*dash,710,3.12,2.62-.34*dash)
	if g.result>=0: return
	# The touch plane sits in front of both actors, including during a slice.
	for o in g.items:
		if o[2]<0:
			prop("saw",o[0].x,o[0].y,1320,128,128,33,Vector3(.1,.1,-g.t*4.2),Color("82364c"))
		else:
			var p=o[0]
			var d=g.slice_size()
			var tilt=.31*sin(g.t*4+p.x*.012)
			var round_shield=o[2]==1
			var id="Skeleton_Shield_Small_A" if round_shield else "shield_badge"
			prop(id,p.x,p.y,1320,d,d if round_shield else d*1.12,d*.24,Vector3(-.1,.35*sin(g.t*5+o[2]),tilt))

func prepare_road_materials():
	if not road_fade_materials.is_empty(): return
	var sources=[]
	for id in ["crate-strong","fence-straight"]:
		sources.append(kit.geometry(id).surface_get_material(0))
	for color in ["ff6643","334975","3577de","ffeeb8"]:
		sources.append(kit.finish(Color(color)))
	for source in sources:
		var full=source.duplicate()
		full.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		road_full_materials[source]=full
		road_fade_materials[source]=full.duplicate()

func road(g):
	var progress=1.0-g.pose_left/(.57+g.skill*.028)
	var bend=maxf(0,sin(PI*progress))
	var crouch=clampf(bend*2.6,0,1) if g.pose==-1 else 0.0
	var jump=175*pow(bend,.57) if g.pose==1 else 0.0
	var lean=g.lane-g.lane_x
	var rider_x=360+(g.lane_x-1)*202
	pose_at(hero,rider_x,g.charge_y()-jump,494,.87-.13*g.finish_progress(),PI-.18-lean*.26,-lean*.065)
	hero.rig.rotation.x=crouch*1.02
	hero.rig.position.y=.76-crouch*.26+sin(g.t*19)*.025
	hero.scale.y*=1.0-.26*crouch
	var hoof_points=PackedVector2Array()
	for hoof in rear_hooves:
		var bounds=hoof.get_aabb()
		var sole=bounds.get_center()-Vector3.UP*bounds.size.y*.5
		var p=to_local(hoof.to_global(sole))
		hoof_points.append(Vector2(360+p.x*100,700-p.y*100))
	trails.draw_hooves(g,hoof_points)
	var travel=g.t
	road_mat.set_shader_parameter("scroll",travel/g.APPROACH)
	for i in 18:
		var q=fposmod(i*.08+travel/g.APPROACH,1.2-g.FAR_LIMIT)+g.FAR_LIMIT
		var depth=g.road_depth(q)
		var lane_width=g.road_width(depth)
		var z=(-355+q*220) if q<0 else -158+depth*191
		var sz=.30+depth*.89
		for side in [-1,1]:
			var x=360+side*lane_width*(2.14 if i%2==0 else 1.83)
			var y=g.road_surface(q,x)
			if x< -140 or x>860: continue
			if i%2:
				prop("flowers" if i%3 else "grass",x,y-13*sz,z,83*sz,52*sz,51*sz,Vector3(.12,i*.73,0))
			else:
				prop("shape-cylinder",x,y+3*sz,z,145*sz,7*sz,42*sz,Vector3(1.42,0,0),Color("598e48"))
				var tree=prop("tree-pine" if i%4 else "tree",x,y-163.5*sz,z+38,175*sz,327*sz,137*sz,Vector3(0,side*i*.37,0))
				tree.material_override=scenery[3]
	if g.result>=0:
		# The opponent crests the same hill that revealed the obstacle rows.
		var u=g.finish_progress()
		var q=-.18+.95*u*(1.5-.5*u)
		var feet=g.road_surface(q)
		var size=(.32+.51*g.road_depth(q))*(.84 if other.k==1 else 1.0)
		var z=-302 if q<0 else 226
		prop("shape-cylinder",360,feet,z-33,163*size,6,46*size,Vector3(1.54,0,0),Color("ab674c"))
		pose_at(other,360,feet,z,size,-.18)
		# Let any remaining obstacles sink out of view as the course ends.
		travel+=u*.75
	var size_factor=1.0-smoothstep(.0,.31,g.finish_progress())
	var age=g.fx.clock-g.passed_at
	var passing=not g.passed_row.is_empty() and age<g.ROAD_FADE_TIME
	var opacity=1.0-smoothstep(0.0,g.ROAD_FADE_TIME,age) if passing else 1.0
	for material in road_fade_materials.values():
		if material.albedo_color.a!=opacity: material.albedo_color.a=opacity
	if size_factor>.001:
		for i in range(g.items.size()-1,-1,-1):
			var o=g.items[i]
			var q=1-(o[0]-travel)/g.APPROACH
			if q>=g.FAR_LIMIT:
				# Draw the lead row with its actual fade material before crossing.
				var materials=road_fade_materials if i==0 and not passing else road_full_materials
				road_obstacle(g,o[1],q,size_factor,materials)
	if passing:
		var q=1+(g.t-g.passed_row[0])/g.APPROACH
		road_obstacle(g,g.passed_row[1],q,1.0,road_fade_materials)

func road_obstacle(g,row,q,size_factor,materials):
	var depth=g.road_depth(q)
	var y=g.road_surface(q)
	var x=360
	var w=g.road_width(depth)
	var s=(.35+depth*.65)*size_factor
	var z=(-284+q*150) if q<0 else 96+depth*227
	if row is Array:
		for lane in row:
			var cx=x+(lane-1)*w
			prop("crate-strong",cx,g.road_surface(q,cx)-66*s,z,145*s,138*s,132*s,Vector3(.24,.14,0),null,materials)
	elif row=="jump":
		# A low timber fence with coral post caps.
		for lane in [-1,0,1]:
			prop("fence-straight",x+w*lane,y-46*s,z,w,92*s,39*s,Vector3(.14,0,0),null,materials)
		for j in 4:
			prop("shape-cube-rounded",x+w*(j-1.5),y-89*s,z+7,24*s,22*s,30*s,Vector3(.24,0,0),Color("ff6643"),materials)
	else:
		# A floating blue awning with hanging scallops leaves the ground open.
		for side in [-1,1]:
			prop("column-rounded",x+side*w*1.46,y-101*s,z,26*s,202*s,26*s,Vector3.ZERO,Color("334975"),materials)
		for j in 9:
			var col=Color("3577de") if j%2==0 else Color("ffeeb8")
			prop("shape-cube-rounded",x+(j-4)*w/3,y-162*s,z,w*.35,89*s,78*s,Vector3(.22,0,0),col,materials)
			prop("shape-cylinder",x+(j-4)*w/3,y-126*s,z+26*s,w*.34,30*s,32*s,Vector3(PI/2,0,0),col,materials)

func flight(g):
	trails.begin_frame(g)
	var pos=g.flier_position()
	var dive=g.finish_progress()
	var bank=lerpf(clampf(-g.vy*.00065,-.45,.37),-.92,smoothstep(.06,.75,dive))
	pose_at(hero,pos.x,pos.y+64,g.FLIGHT_PLANE,.60+.12*dive,1.91-.95*dive,bank)
	if g.result>=0:
		var x=lerpf(915,547,smoothstep(0.0,.65,dive))
		prop("block-grass",x,1324,95,321,342,213,Vector3(.22,.04,0))
		prop("grass",x+84,1124,176,68,54,52)
		pose_at(other,x,1142,194,.64 if other.k==1 else .77,-.77)
	if not hero.player.is_playing() and g.result<0: hero.play("Jump_Idle")
	for o in g.items:
		var x=o[0]
		var ceiling=o[1]-o[2]*.5
		var canopy=o[1]+o[2]*.5
		if x>=-145 and x<=1150:
			# Scale all axes together. The bluff carries the tree at the gate
			# height, so neither distance nor gap height stretches the crown.
			var z=g.FLIGHT_PLANE-g.course_depth(x)
			var dimensions=kit.geometry("tree-pine").get_aabb().size
			dimensions*=268.0/dimensions.x
			var ground=canopy+dimensions.y
			var rot=camera.basis*Basis(Vector3.UP,canopy*.013)
			prop("tree-pine",x,canopy+dimensions.y*.5,z,dimensions.x,dimensions.y,dimensions.z,rot.get_euler())
			prop("block-grass-large-tall",x,ground+536,z,264,1080,260,Vector3(0,.22,0))
		if x>g.VOLLEY_START or g.volley_x(x)< -75: continue
		for j in ceili((ceiling-138)/43.0):
			var goal_y=ceiling-8-j*43
			var spread=j*43/maxf(1,ceiling-138)
			var p=g.volley_position(x,goal_y,spread)
			var tangent=g.volley_position(x-1,goal_y,spread)-p
			var dart=prop("arrow_bow",p.x,p.y,g.FLIGHT_PLANE,17,18,70,Vector3(0,PI/2,0))
			dart.basis=camera.basis*Basis(Vector3.BACK,-tangent.angle())*dart.basis
			trails.volley(g,x,goal_y,spread,p,tangent)
	trails.finish_frame()

func archery(g):
	camera.size=14.0/g.follow_zoom
	camera.position=Vector3((g.follow_center.x-360)*.01,(700-g.follow_center.y)*.01,16)
	if g.arrow_visible():
		var direction=g.LAUNCH.direction_to(g.aim)
		var length=lerpf(146.0,42.0,g.flight_progress)
		var p=g.ball-direction*length*.48
		var dart=prop("arrow_bow",p.x,p.y,1030,21,21,length,Vector3(0,PI/2,0))
		dart.rotate_z(-direction.angle())
	var size_ratio=g.target_scale
	var base=g.goal+Vector2(0,111*size_ratio)
	var turn=(g.aim.x-360)*.00086
	pose_at(hero,101,1655,740,3.65,2.39-turn)
	hero.rotation.x=clampf((690-g.aim.y)*.00036,-.16,.15)
	pose_at(other,base.x,base.y,166,size_ratio*(.98 if other.k!=1 else .81),.49*cos(g.goal_phase)-.13)
	prop("shape-cylinder",base.x,g.target_ground(),45,184*size_ratio,7*size_ratio,48*size_ratio,Vector3(1.52,0,0),Color("a77550"))
	meadow_edges()

func meadow_edges():
	for side in [-1,1]:
		for i in 4:
			var x=360+side*(139+96*i)
			plant("tree" if i%2 else "tree-pine",x,463+9*i,-439,116+i*18,106+i*25,91,i*.9,1)
		for i in 3:
			var x=360+side*(232+108*i)
			prop("fence-straight",x,486,-67,111,72,23,Vector3(.12,.05,0))
		for i in 3:
			var x=360+side*(317+43*i)
			var y=623+i*238
			var size=1+i*.62
			prop("shape-cylinder",x,y,-50,155*size,6,43*size,Vector3(1.5,0,0),Color("639949"))
			plant("tree" if i==1 else "tree-pine",x,y,55+i*102,158*size,284*size,126*size,i*.84,3)
			prop("flowers" if i%2 else "grass",x-side*83*size,y+53,93+i*103,67*size,51*size,43*size)
		for i in 5:
			var x=360+side*(185+37*i)
			prop("mushrooms" if i%2 else "grass",x,751+87*i,49,48+i*8,40+i*5,38,Vector3(0,i,0))

func puzzle(g):
	var u=g.finish_progress()
	var board_center=g.gem_board().get_center()
	var header_y=g.mage_header_center()
	var cast_lift=smoothstep(.0,.45,u)
	pose_at(hero,360,header_y+85+95*cast_lift,152,.67+g.fx.pop*.10+.33*cast_lift,.21)
	prop("spellbook_open",360,header_y+52+sin(g.t*3)*6+72*cast_lift,271,100+35*cast_lift,24,73,Vector3(-1.0,.12,PI+.04))
	if g.result>=0:
		for i in g.matched_gems.size():
			var gem=g.matched_gems[i]
			var rise=smoothstep(.012*i,.56+.009*i,u)
			if rise>=1.0: continue
			var origin=gem[0]
			var swirl=Vector2.RIGHT.rotated(i*2.4+rise*3.6)
			var p=origin.lerp(g.spell_center(),rise)+swirl*111*sin(rise*PI)
			jewel(p.x,p.y,310+i*3,81-70*rise,gem[1],i+rise*6,g.GEM)
		if u>.28:
			var power=smoothstep(.28,.66,u)
			var p=g.spell_center()
			var size=(28+132*power)*(.5 if g.result==0 else 1.0)
			prop("jewel",p.x,p.y,461,size,size,size,Vector3(.4,u*8,.22),g.ELEMENT[g.player.e].lightened(.23))
		if u>.26:
			return
	var drop=1150*smoothstep(0.0,.26,u)
	prop("shape-cube-rounded",board_center.x,board_center.y+drop,-101,665,665,83,Vector3.ZERO,Color("15253d"))
	var group=g.matches()
	for i in 36:
		var p=g.gem_pos(i)+Vector2(0,drop)
		var color=TILE if (i+floori(i/6.0))%2 else Color("2e4360")
		prop("shape-cube-rounded",p.x,p.y,-48,98,98,29,Vector3.ZERO,GOLD if group.has(i) else color)
		if i!=g.picked and not (g.result>=0 and g.matched_gems.any(func(gem):return gem[0]==g.gem_pos(i))):
			jewel(p.x,p.y+g.fx.fall_offset(i),42,81,g.gems[i],g.t*.54+i*.7,g.GEM)
	if g.picked>=0 and g.result<0:
		jewel(g.pointer.x,g.pointer.y,168,96,g.gems[g.picked],g.t*2,g.GEM)
	for side in [-1,1]:
		prop("star",360+side*119,header_y-4+sin(g.t*2)*9,0,45,45,24,Vector3(0,g.t,.13*side))

func healing(g):
	pose_at(hero,252,803,125,.91,.51)
	pose_at(other,479,803,204,(.93+g.flash*.25)*(.81 if other.k==1 else 1.0),-.47)
	for slot in 2:
		prop("shape-cylinder",252+227*slot,807,-36,188,24,172,Vector3(.24,0,0),Color("287784"))
	var u=g.finish_progress()
	var beat=pow(maxf(0,cos((g.t-g.beat_time(g.next_beat))*TAU*2.0*g.healer_tempo())),5)
	var size=63+beat*15+g.fx.pop*60
	var heart_pos=Vector2(360,637+sin(g.t*4)*6).lerp(Vector2(479,565),smoothstep(.0,.70,u))
	size+=48*sin(u*PI)
	prop("heart",heart_pos.x,heart_pos.y,308,size,size*.92,33,Vector3(.06,.28*sin(g.t*3),.08),Color("ff796e"))
	for i in g.GOALS[5].back():
		var color=Color("72f3be") if i in g.fx.beats else (Color("f56a79") if i<g.next_beat else Color("497784"))
		var extra=48*g.fx.pop if not g.fx.beats.is_empty() and i==g.fx.beats.back() else 0.0
		var point=Vector2(90+i*45,875)
		if g.result>=0:
			if i not in g.fx.beats: continue
			var f=smoothstep(.012*i,.52+.012*i,u)
			point=point.lerp(heart_pos,f)+Vector2(sin(i*1.7)*85,-152)*sin(f*PI)
			if f>=1.0: continue
		prop("heart",point.x,point.y,292,34+extra,32+extra,18,Vector3(.1,.26*sin(i),0),color)
