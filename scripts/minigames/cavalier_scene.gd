extends "res://scripts/minigames/outdoor_scene.gd"

# A pseudo-3D road over a crest. Props are placed with the game's road projection.
const StageGrass=preload("res://scripts/stage_grass.gd")
const Ambience=preload("res://scripts/map_ambience.gd")
const Settings=preload("res://scripts/settings.gd")
var road_mat=ShaderMaterial.new()
var road_blades=StageGrass.new()
var blade_material=ShaderMaterial.new()
var road_full_materials={}
var road_fade_materials={}
var rear_hooves=[]

func build():
	super()
	road_mat.shader=preload("res://scripts/shaders/road.gdshader")
	road_mat.set_shader_parameter("field_lighting",true)
	var Game=load("res://scripts/minigames/cavalier.gd")
	var height=1400-Game.ROAD_HORIZON
	var track=ground_quad(road_mat)
	track.mesh.size=Vector2(7.2,height*.01)
	track.position=Vector3(0,-Game.ROAD_HORIZON*.005,-2.15)
	road_mat.set_shader_parameter("lane_width",Game.LANE_WIDTH)
	road_mat.set_shader_parameter("crest_drop",Game.CREST_DROP/Game.ROAD_RUN)
	road_mat.set_shader_parameter("projection_depth",height/Game.ROAD_RUN)
	blade_material.shader=preload("res://scripts/shaders/road_grass_blade.gdshader")
	blade_material.set_shader_parameter("field_lighting",true)
	blade_material.set_shader_parameter("stage_x",stage.position.x)
	blade_material.set_shader_parameter("root_green",stage.BLADE_ROOT)
	blade_material.set_shader_parameter("tip_green",stage.BLADE_TIP)
	blade_material.set_shader_parameter("lane_width",Game.LANE_WIDTH)
	blade_material.set_shader_parameter("crest_drop",Game.CREST_DROP)
	blade_material.set_shader_parameter("road_horizon",Game.ROAD_HORIZON)
	blade_material.set_shader_parameter("road_run",Game.ROAD_RUN)
	road_blades.plant_road(blade_material)
	add_child(road_blades)

func enter():
	super()
	# Shorter shadows keep the lanes readable at speed.
	stage.shadow_lean=-.34
	stage.trails.visible=Settings.values.particles
	Settings.thin_grass(road_blades)
	road_mat.set_shader_parameter("cloud_shade",Settings.values.clouds)
	blade_material.set_shader_parameter("cloud_shade",Settings.values.clouds)
	prepare_road_materials()

func actors_ready():
	var hero=stage.hero
	stage.hero_meshes=hero.find_children("*","MeshInstance3D",true,false)
	for foot in ["leg-back-left","leg-back-right"]:
		rear_hooves.append(hero.horse.find_child(foot,true,false))
	stage.other.hide()
	hero.move()

func leave():
	rear_hooves.clear()

func conclude():
	stage.other.show()
	stage.other.play("Melee_Blocking")

func prepare_road_materials():
	if not road_fade_materials.is_empty(): return
	var sources=[]
	for id in ["crate-strong","fence-straight"]:
		sources.append(stage.kit.geometry(id).surface_get_material(0))
	for color in ["ff6643","334975","3577de","ffeeb8"]:
		sources.append(stage.kit.finish(Color(color)))
	for source in sources:
		var full=source.duplicate()
		full.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		road_full_materials[source]=full
		road_fade_materials[source]=full.duplicate()

func render():
	super()
	var hero=stage.hero
	var other=stage.other
	var t=arcade.t
	var progress=1.0-game.pose_left/(.57+arcade.skill*.028)
	var bend=maxf(0,sin(PI*progress))
	var crouch=clampf(bend*2.6,0,1) if game.pose==-1 else 0.0
	var jump=175*pow(bend,.57) if game.pose==1 else 0.0
	var lean=game.lane-game.lane_x
	var rider_x=360+(game.lane_x-1)*202
	stage.pose_at(hero,rider_x,game.charge_y()-jump,494,.87-.13*arcade.finish_progress(),PI-.18-lean*.26,-lean*.065)
	# The pool stays on the road and thins as the rider clears a fence.
	stage.shade_figure(rider_x,game.charge_y()+6,stage.POOL_Z,132,1.0-.55*jump/175.0)
	hero.rig.rotation.x=crouch*1.02
	hero.rig.position.y=.76-crouch*.26+sin(t*19)*.025
	hero.scale.y*=1.0-.26*crouch
	var hoof_points=PackedVector2Array()
	for hoof in rear_hooves:
		var bounds=hoof.get_aabb()
		var sole=bounds.get_center()-Vector3.UP*bounds.size.y*.5
		var p=stage.to_local(hoof.to_global(sole))
		hoof_points.append(Vector2(360+p.x*100,700-p.y*100))
	stage.trails.draw_hooves(arcade,hoof_points)
	var travel=t
	road_mat.set_shader_parameter("scroll",travel/game.APPROACH)
	blade_material.set_shader_parameter("scroll",travel/game.APPROACH)
	# Cloud shade lies on the ground, so it rides the road toward the viewer.
	var cloud=Vector2(Ambience.cloud_path(t+9.0,2.8).x,fposmod(4.3*travel/game.APPROACH+2.0,13.0)-4.0)
	road_mat.set_shader_parameter("cloud_center",cloud)
	blade_material.set_shader_parameter("cloud_center",cloud)
	for i in 18:
		var q=fposmod(i*.08+travel/game.APPROACH,1.2-game.FAR_LIMIT)+game.FAR_LIMIT
		var depth=game.road_depth(q)
		var lane_width=game.road_width(depth)
		var z=(-355+q*220) if q<0 else -158+depth*191
		var sz=.30+depth*.89
		for side in [-1,1]:
			var x=360+side*lane_width*(2.14 if i%2==0 else 1.83)
			var y=game.road_surface(q,x)
			if x< -140 or x>860: continue
			if i%2:
				if i%3:
					var flowers=stage.prop("flowers",x,y-13*sz,z,83*sz,52*sz,51*sz,Vector3(.12,i*.73,0))
					if q>=0: stage.cast_shadow_of(flowers,x,y+13*sz)
			else:
				var tree=stage.prop("tree-pine" if i%4 else "tree",x,y-163.5*sz,z+38,175*sz,327*sz,137*sz,Vector3(0,side*i*.37,0))
				tree.material_override=scenery[3]
				if q>=0: stage.cast_shadow_of(tree,x,y)
	if arcade.result>=0:
		# The opponent crests the same hill that revealed the obstacle rows.
		var u=arcade.finish_progress()
		var q=-.18+.95*u*(1.5-.5*u)
		var feet=game.road_surface(q)
		var size=(.32+.51*game.road_depth(q))*(.84 if other.k==1 else 1.0)
		var z=-302 if q<0 else 226
		stage.prop("shape-cylinder",360,feet,z-33,163*size,6,46*size,Vector3(1.54,0,0),Color("ab674c"))
		if q>=0: stage.shade_figure(360,feet,z-20,148*size)
		stage.pose_at(other,360,feet,z,size,-.18)
		# Let any remaining obstacles sink out of view as the course ends.
		travel+=u*.75
	var size_factor=1.0-smoothstep(.0,.31,arcade.finish_progress())
	var age=arcade.fx.clock-game.passed_at
	var passing=not game.passed_row.is_empty() and age<game.ROAD_FADE_TIME
	var opacity=1.0-smoothstep(0.0,game.ROAD_FADE_TIME,age) if passing else 1.0
	for material in road_fade_materials.values():
		if material.albedo_color.a!=opacity: material.albedo_color.a=opacity
	if size_factor>.001:
		for i in range(game.items.size()-1,-1,-1):
			var o=game.items[i]
			var q=1-(o[0]-travel)/game.APPROACH
			if q>=game.FAR_LIMIT:
				# Draw the lead row with its actual fade material before crossing.
				var materials=road_fade_materials if i==0 and not passing else road_full_materials
				road_obstacle(o[1],q,size_factor,materials)
	if passing:
		var q=1+(t-game.passed_row[0])/game.APPROACH
		road_obstacle(game.passed_row[1],q,1.0,road_fade_materials)

func road_obstacle(row,q,size_factor,materials):
	var depth=game.road_depth(q)
	var y=game.road_surface(q)
	var x=360
	var w=game.road_width(depth)
	var s=(.35+depth*.65)*size_factor
	var z=(-284+q*150) if q<0 else 96+depth*227
	# Rows past the crest and rows fading behind the rider leave the ground alone.
	var shaded=q>=0 and q<=1
	if row is Array:
		for lane in row:
			var cx=x+(lane-1)*w
			var surface=game.road_surface(q,cx)
			var crate=stage.prop("crate-strong",cx,surface-66*s,z,145*s,138*s,132*s,Vector3(.24,.14,0),null,materials)
			if shaded:
				stage.cast_shadow_of(crate,cx,surface)
				stage.shade_pool(cx,surface,stage.POOL_Z,190*s,62*s,.70)
	elif row=="jump":
		# A low timber fence with coral post caps.
		for lane in [-1,0,1]:
			var rail=stage.prop("fence-straight",x+w*lane,y-46*s,z,w,92*s,39*s,Vector3(.14,0,0),null,materials)
			if shaded: stage.cast_shadow_of(rail,x+w*lane,y)
		if shaded:
			for j in 4:
				stage.shade_pool(x+w*(j-1.5),y,stage.POOL_Z,70*s,28*s,.70)
		for j in 4:
			var cap=stage.prop("shape-cube-rounded",x+w*(j-1.5),y-89*s,z+7,24*s,22*s,30*s,Vector3(.24,0,0),Color("ff6643"),materials)
			if shaded: stage.cast_shadow_of(cap,x+w*(j-1.5),y)
	else:
		# A floating blue awning with hanging scallops leaves the ground open.
		for side in [-1,1]:
			var column=stage.prop("column-rounded",x+side*w*1.46,y-101*s,z,26*s,202*s,26*s,Vector3.ZERO,Color("334975"),materials)
			if shaded:
				stage.cast_shadow_of(column,x+side*w*1.46,y)
				stage.shade_pool(x+side*w*1.46,y,stage.POOL_Z,74*s,28*s,.70)
		for j in 9:
			var col=Color("3577de") if j%2==0 else Color("ffeeb8")
			var awning=stage.prop("shape-cube-rounded",x+(j-4)*w/3,y-162*s,z,w*.35,89*s,78*s,Vector3(.22,0,0),col,materials)
			if shaded: stage.cast_shadow_of(awning,x+(j-4)*w/3,y)
			stage.prop("shape-cylinder",x+(j-4)*w/3,y-126*s,z+26*s,w*.34,30*s,32*s,Vector3(PI/2,0,0),col,materials)
