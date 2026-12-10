extends "res://scripts/minigames/outdoor_scene.gd"

# Real 3D perspective along a diagonal course of bluffs, so sun shadows work here.
const StageGrass=preload("res://scripts/stage_grass.gd")
const Settings=preload("res://scripts/settings.gd")
var patch_mats=[]
var turf_mats=[]
var patches=[]
var patch_cursor=0
var patch_blades

func _init():
	sky_color=Color("8ed9ed")
	skyline=880.0

func build():
	super()
	patch_blades=StageGrass.patch()
	for amount in [.0,.38,.14,.0]:
		var blade=ShaderMaterial.new()
		blade.shader=preload("res://scripts/shaders/map_grass_blade.gdshader")
		blade.set_shader_parameter("haze",amount)
		blade.set_shader_parameter("haze_color",mist_color)
		patch_mats.append(blade)
		var turf=ShaderMaterial.new()
		turf.shader=preload("res://scripts/shaders/flight_turf.gdshader")
		turf.set_shader_parameter("palette",PALETTE)
		turf.set_shader_parameter("density",amount)
		turf.set_shader_parameter("mist",mist_color)
		turf_mats.append(turf)
	turf_mats[0].set_shader_parameter("density",.62)

func enter():
	super()
	var camera=stage.camera
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.rotation=Vector3(-.072,-.55,0)
	camera.fov=rad_to_deg(2.0*atan(700.0/game.FLIGHT_DISTANCE))
	camera.position=camera.basis.z*(game.FLIGHT_DISTANCE+game.FLIGHT_PLANE)*.01
	var trails=stage.trails
	var scale_xy=(camera.position.length()-trails.DEPTH)*100.0/game.FLIGHT_DISTANCE
	trails.basis=camera.basis.scaled_local(Vector3(scale_xy,scale_xy,1))
	trails.visible=Settings.values.particles
	patch_blades.visible_instance_count=Settings.blades(patch_blades.instance_count)
	# The map's sun, moved to agree with the one painted in this sky.
	stage.light_source.shadow_enabled=Settings.values.shadows
	stage.light_source.light_energy=Settings.sun_energy(.7)
	stage.light_source.rotation_degrees=Vector3(-54,32,0)

func actors_ready():
	stage.hero_meshes=stage.hero.find_children("*","MeshInstance3D",true,false)
	stage.other.hide()
	stage.hero.move()

func flapped():
	stage.hero.play("Jump_Start",.23)

func conclude():
	stage.other.show()
	stage.other.play("Melee_Blocking")
	stage.hero.play("Jump_Idle")

func breeze():
	return game.flight_scroll*.012

# Blades on top of a bluff. The same patch serves each block.
func grass_patch(x,y,z,width,rot,material_index):
	if patch_cursor==patches.size():
		var node=MultiMeshInstance3D.new()
		node.multimesh=patch_blades
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=1.0
		add_child(node)
		patches.append(node)
	var patch=patches[patch_cursor]
	patch_cursor+=1
	patch.visible=Settings.values.grass>0
	patch.material_override=patch_mats[material_index]
	var view=stage.camera.basis
	patch.transform=Transform3D(view*Basis.from_euler(rot).scaled(Vector3.ONE*width/264.0),view*Vector3(x-360,700-y,z)*.01)

# Parallel banks run along the same diagonal as the gates. Real depth
# shrinks the far trees and exposes more of the course to the right.
func backdrop():
	for layer in 3:
		var spacing=[216.0,188.0,162.0][layer]
		var count=[13,12,11][layer]
		var scroll=game.flight_scroll*game.FLIGHT_SPEED
		for i in count:
			var x=fposmod(i*spacing-scroll,count*spacing)-[620,470,330][layer]
			var z=game.FLIGHT_PLANE-game.course_depth(x)-[1550,990,477][layer]
			var y=[850,1060,1330][layer]+sin(i*3.7)*[102,63,18][layer]
			var id=["block-grass-large-tall","block-grass-overhang-large-tall","block-grass"][layer]
			var width=spacing*sqrt(1+game.FLIGHT_SLOPE*game.FLIGHT_SLOPE)
			var land=stage.prop(id,x,y+530,z,width+2,1060,298,Vector3(0,atan(game.FLIGHT_SLOPE),0))
			land.material_override=turf_mats[layer]
			# The farthest bank is too hazy and small for separate blades.
			if layer>0:
				grass_patch(x,y,z,width,Vector3(0,atan(game.FLIGHT_SLOPE),0),layer)
			if layer==2:
				plant(["mushrooms","flowers","grass"][i%3],x,y,z,89,57,72,i,layer)
			else:
				plant("tree-pine" if i%3 or layer==0 else "tree",x,y,z,148,235+53*cos(i),151,i,layer)

func render():
	patch_cursor=0
	super()
	var hero=stage.hero
	var other=stage.other
	var camera=stage.camera
	stage.trails.begin_frame(arcade)
	var pos=game.flier_position()
	var dive=arcade.finish_progress()
	var bank=lerpf(clampf(-game.vy*.00065,-.45,.37),-.92,smoothstep(.06,.75,dive))
	stage.pose_at(hero,pos.x,pos.y+64,game.FLIGHT_PLANE,.60+.12*dive,1.91-.95*dive,bank)
	if arcade.result>=0:
		var x=lerpf(915,547,smoothstep(0.0,.65,dive))
		var landing=stage.prop("block-grass",x,1324,95,321,342,213,Vector3(.22,.04,0))
		landing.material_override=turf_mats[3]
		grass_patch(x,1153,95,300,Vector3(.22,.04,0),3)
		stage.pose_at(other,x,1142,194,.64 if other.k==1 else .77,-.77)
	if not hero.player.is_playing() and arcade.result<0: hero.play("Jump_Idle")
	for o in game.items:
		var x=o[0]
		var ceiling=o[1]-o[2]*.5
		var canopy=o[1]+o[2]*.5
		if x>=-145 and x<=1150:
			# Scale all axes together. The bluff carries the tree at the gate
			# height, so neither distance nor gap height stretches the crown.
			var z=game.FLIGHT_PLANE-game.course_depth(x)
			var dimensions=stage.kit.geometry("tree-pine").get_aabb().size
			dimensions*=268.0/dimensions.x
			var ground=canopy+dimensions.y
			var rot=camera.basis*Basis(Vector3.UP,canopy*.013)
			stage.prop("tree-pine",x,canopy+dimensions.y*.5,z,dimensions.x,dimensions.y,dimensions.z,rot.get_euler())
			var bluff=stage.prop("block-grass-large-tall",x,ground+536,z,264,1080,260,Vector3(0,.22,0))
			bluff.material_override=turf_mats[3]
			grass_patch(x,ground-4,z,264,Vector3(0,.22,0),3)
		if x>game.VOLLEY_START or game.volley_x(x)< -75: continue
		for j in ceili((ceiling-138)/43.0):
			var goal_y=ceiling-8-j*43
			var spread=j*43/maxf(1,ceiling-138)
			var p=game.volley_position(x,goal_y,spread)
			var tangent=game.volley_position(x-1,goal_y,spread)-p
			var dart=stage.prop("arrow_bow",p.x,p.y,game.FLIGHT_PLANE,17,18,70,Vector3(0,PI/2,0))
			dart.basis=camera.basis*Basis(Vector3.BACK,-tangent.angle())*dart.basis
			stage.trails.volley(game,x,goal_y,spread,p,tangent)
	stage.trails.finish_frame()
	for i in range(patch_cursor,patches.size()):
		patches[i].visible=false
