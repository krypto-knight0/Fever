extends "res://scripts/minigames/land_scene.gd"

# The archery range: a real 3D landscape seen through the game's lens, as in the
# spiral dive. A mown lane runs out to the enemy's clearing between groves, with
# hills, a forest and mountains beyond, and the far distance softly blurred.
#
# Everything sits in the stage's own space: the ground is y = 0 and the range runs
# down -z from the archer. The game's ArcheryView frames the camera, so the rules'
# canvas marks and this picture always agree.
const GRASS_STEP=2.4
const ARROW_SIZE=Vector3(.06,.06,.82)
# How far a held bow leans off upright, around its arrow.
const BOW_CANT=.2
var ground=MeshInstance3D.new()
var ground_material=ShaderMaterial.new()
# Where this round's path ends.
var path_target=Vector2(0,-30)
# The furthest an enemy stands, in world units down the range. Groves keep clear
# of the lane out to here.
var far_target=44.0
# How far down the range the grass is all there; past it, it thins out.
var grass_reach=30.0

func _init():
	sky_color=Color("a9dff1")
	sky_top=Color("4aa3e8")
	mist_color=Color("c4e8f2")

func build():
	super()
	ground_material.shader=preload("res://scripts/shaders/range_ground.gdshader")
	var plane=PlaneMesh.new()
	plane.size=Vector2(1100,1100)
	ground.mesh=plane
	ground.material_override=ground_material
	ground.position=Vector3(0,0,-420)
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

# --- The landscape, planted once, the same every time ------------------------

func plant_land():
	var rng=RandomNumberGenerator.new()
	rng.seed=73
	plant_groves(rng)
	plant_backdrop(rng)
	plant_hills(rng)
	plant_clouds(rng)
	plant_grass()
	finish_scenery()

# Trees along both sides of the lane, as a loose, uneven wood rather than rows: the
# edge wanders in and out, trees stand in ones, twos and threes with clumps and
# glades between, and the wood thins and grows back toward the forest wall. The
# trees are the battle map's own.
func near_tree(rng,at,size):
	var single=size*2.3
	kit_scenery(MAP_TREES[rng.randi()%MAP_TREES.size()],true,at,Vector3(single,single*rng.randf_range(.9,1.3),single),rng.randf()*TAU)

func plant_groves(rng):
	var z=-2.0
	while z>-far_target-16.0:
		var close=z>-24.0
		for side in [-1,1]:
			# The wood's edge wanders, crowding the lane in places.
			var edge=5.2+1.8*sin(z*.19+side*1.9)+rng.randf_range(-.5,.8)+maxf(0,-z-20.0)*.05
			# Now and then a glade, with only a lone tree back from the edge.
			var count=1 if rng.randf()<.18 else rng.randi_range(2,3)
			for i in count:
				var back=pow(rng.randf(),1.6)*7.0+i*rng.randf_range(1.2,2.8)
				var at=Vector3(side*(edge+back),0,z+rng.randf_range(-1.3,1.3))
				near_tree(rng,at,rng.randf_range(1.6,2.3)*(1.0+back*.05)*(1.0 if close else 1.25))
			if close and rng.randf()<.35:
				var rock=rng.randf_range(.16,.32)
				kit_scenery(ROCKS[rng.randi()%ROCKS.size()],true,Vector3(side*(edge-rng.randf_range(.8,1.8)),0,z+rng.randf_range(-1,1)),Vector3(rock,rock*.7,rock),rng.randf()*TAU)
			if close and rng.randf()<.55:
				var bloom="flowers" if rng.randf()<.6 else "mushrooms"
				var small=rng.randf_range(.5,.8)
				add_scenery(bloom,stage.kit.geometry(bloom),null,false,Vector3(side*rng.randf_range(2.2,edge-.4),0,z+rng.randf_range(-1.5,1.5)),Vector3.ONE*small,rng.randf()*TAU)
		z-=rng.randf_range(1.7,2.7)
# A forest wall closes the range behind the enemy, as plain cones.
func plant_backdrop(rng):
	var shape=forest_shape()
	var z=-far_target-12.0
	while z>-far_target-70.0:
		var x=-60.0
		while x<60.0:
			var at=Vector3(x+rng.randf_range(-2.5,2.5),0,z+rng.randf_range(-2.5,2.5))
			var size=rng.randf_range(4.0,6.2)
			add_scenery("far-forest",shape,shapes_material,true,at,Vector3(size,size*rng.randf_range(.9,1.3),size),rng.randf()*TAU)
			x+=rng.randf_range(5.5,7.5)
		z-=rng.randf_range(6,9)

func plant_hills(rng):
	for i in 26:
		var x=rng.randf_range(-150,150)
		var z=-far_target-rng.randf_range(60,150)
		var size=rng.randf_range(14,30)
		kit_scenery(HILLS[rng.randi()%HILLS.size()],false,Vector3(x,0,z),Vector3(size,size*rng.randf_range(.7,1.1),size),rng.randi()%6*PI/3.0)
	# Only the upper slopes of the range show: the kit's peaks stand on tall
	# straight sides, which read as towers from the ground.
	for i in 22:
		var x=lerpf(-330,330,i/21.0)+rng.randf_range(-12,12)
		var z=-rng.randf_range(300,380)
		var size=rng.randf_range(60,100)*(1.0-.35*absf(x)/330.0)
		var tall=size*rng.randf_range(.55,.8)
		kit_scenery(MOUNTAINS[i%MOUNTAINS.size()],false,Vector3(x,-tall*.45,z),Vector3(size,tall,size),rng.randi()%6*PI/3.0)

func plant_clouds(rng):
	var big=stage.kit.geometry("medieval/cloud_big")
	var small=stage.kit.geometry("medieval/cloud_small")
	for i in 18:
		var at=Vector3(rng.randf_range(-260,260),rng.randf_range(40,95),-rng.randf_range(140,420))
		var size=rng.randf_range(14,30)
		add_scenery("cloud-big" if i%3 else "cloud-small",big if i%3 else small,cloud_material,false,at,Vector3(size,size*rng.randf_range(.6,.9),size)*.56,rng.randf()*TAU)

# Knee-high grass over the whole meadow, out to the forest wall, under the groves
# too. The blade shader keeps it off the round's path and clearing.
const GRASS_WIDE=30.0
func plant_grass():
	blade.set_shader_parameter("keep_off_path",true)
	var spots=[]
	var row=0
	while true:
		var z=-1.6-row*GRASS_STEP+grass_start()
		if z<-grass_field_end(): break
		var half=grass_half(z)
		var column=-ceili(half/GRASS_STEP)
		while column*GRASS_STEP<=half:
			var x=column*GRASS_STEP
			spots.append([Vector3(x,0,z),grass_turn(x,row)])
			column+=1
		row+=1
	plant_grass_chunks(spots,GRASS_STEP,dense_grass)

# How far the meadow starts behind the first row in front of the viewer: far enough
# back to fill the foreground.
func grass_start():
	return 3*GRASS_STEP

# How far the meadow reaches to each side, at z: as far as the eye sees.
func grass_half(z):
	return minf(GRASS_WIDE,9.6+.6*maxf(0.0,-z))

# Where the meadow ends, behind the forest wall.
func grass_field_end():
	return far_target+14.0

func grass_turn(x,row):
	return (x*3-row*GRASS_STEP)*1.1

# The chunks the eye stays near get their dense blades while the land is planted.
func dense_grass(middle):
	return middle.length()<grass_reach+8.0

func grass_end():
	return Vector3(0,0,-grass_field_end())

# The meadow is all there out to grass_reach straight ahead, and to its sides.
func grass_thin_end():
	return Vector3(0,0,-grass_reach)

# --- Each round -----------------------------------------------------------------

func enter():
	super()
	ground_material.set_shader_parameter("mist",mist_color)
	path_parameter("origin",Vector2(stage.global_position.x,stage.global_position.z))
	ground_material.set_shader_parameter("cloud_shade_on",Settings.values.clouds)
	retarget()

# The path, the clearing and the blur follow the enemy's spot. Endless Practice moves
# the enemy between shots, and calls this again.
func retarget():
	var target=game.target_spot()
	path_target=Vector2(target.x,target.z)
	path_parameter("target",path_target)
	blur.set_shader_parameter("near_distance",-target.z+6.0)
	blur.set_shader_parameter("far_distance",-target.z+70.0)

func render():
	ground_material.set_shader_parameter("shade_center",Vector2(-30.0+fposmod(arcade.t*1.6+12.0,70.0),-18.0))
	super()

# The path and clearing, for the ground that paints them and the grass that keeps off.
func path_parameter(key,value):
	ground_material.set_shader_parameter(key,value)
	blade.set_shader_parameter(key,value)

# --- Helpers for the games' scenes ---------------------------------------------

# Leans back around the chest, so a bow held out in front lifts toward the sky.
func pose_archer(body,at,yaw,lift,size=1.0):
	var lean=Basis(Vector3.RIGHT,lift)
	body.basis=lean*Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size)
	var chest=Vector3.UP*1.1*size
	body.position=at+chest-lean*chest

# A bow with an arrow nocked, `tall` world units from tip to tip, its grip at
# `grip`. It is built around the arrow's heading: the limbs stand across it,
# canted a little, and the string faces back along it. So the bow turns and tips
# exactly as its arrow does, as a real one would.
# `turn` swings it a little about its limbs, to show the curve of the bow.
func place_bow(grip,heading,tall,turn=0.0):
	var extent=stage.kit.geometry("bow_withString").get_aabb().size
	var along=heading.normalized()
	var limbs=(Vector3.UP-along*along.y).normalized().rotated(along,BOW_CANT)
	# The model lies with its limbs along z and its arrow's way along x.
	var basis=Basis(limbs,turn)*Basis(along,limbs.cross(along),limbs)
	stage.place("bow_withString",grip,basis,extent*tall/extent.z).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# An arrow whose tip is at `tip`, pointing along `direction`.
func place_arrow(tip,direction,length=ARROW_SIZE.z,thick=ARROW_SIZE.x):
	var along=direction.normalized()
	var up=Vector3.UP if absf(along.y)<.98 else Vector3.BACK
	var basis=Basis.looking_at(-along,up)
	var obj=stage.place("arrow_bow",tip-along*length*.5,basis,Vector3(thick,thick,length))
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return obj
