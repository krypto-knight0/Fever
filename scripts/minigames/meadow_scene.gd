extends "res://scripts/minigames/outdoor_scene.gd"

# A clearing in a meadow, with the battle map's grass and cloud shade. Games set
# the clearing's position, which can move during their closing animation.
const StageGrass=preload("res://scripts/stage_grass.gd")
const Ambience=preload("res://scripts/map_ambience.gd")
const Settings=preload("res://scripts/settings.gd")
var meadow=ShaderMaterial.new()
var meadow_blades=StageGrass.new()
var blade_material=ShaderMaterial.new()
var track
# In world units. A scene with a panning camera needs more ground to either side.
var ground_width=7.5

func build():
	super()
	meadow.shader=preload("res://scripts/shaders/meadow.gdshader")
	meadow.set_shader_parameter("field_lighting",true)
	track=ground_quad(meadow)
	track.mesh.size=Vector2(ground_width,9.75)
	meadow.set_shader_parameter("width_share",ground_width/7.5)
	track.position=Vector3(0,-2.275,-2.15)
	blade_material.shader=preload("res://scripts/shaders/stage_grass_blade.gdshader")
	blade_material.set_shader_parameter("field_lighting",true)
	blade_material.set_shader_parameter("stage_x",stage.position.x)
	blade_material.set_shader_parameter("root_green",stage.BLADE_ROOT)
	blade_material.set_shader_parameter("tip_green",stage.BLADE_TIP)
	meadow_blades.plant_meadow(blade_material,ground_width*50.0)
	add_child(meadow_blades)

func enter():
	super()
	Settings.thin_grass(meadow_blades)
	meadow.set_shader_parameter("cloud_shade",Settings.values.clouds)
	blade_material.set_shader_parameter("cloud_shade",Settings.values.clouds)

func set_clearing(ground):
	meadow.set_shader_parameter("clearing_y",(ground-440)/975.0)

func render():
	var cloud=Ambience.cloud_path(arcade.t+9.0,2.8)
	meadow.set_shader_parameter("cloud_center",cloud)
	blade_material.set_shader_parameter("cloud_center",cloud)
	super()

func meadow_edges():
	for side in [-1,1]:
		for i in 4:
			var x=360+side*(139+96*i)
			plant("tree" if i%2 else "tree-pine",x,463+9*i,-439,116+i*18,106+i*25,91,i*.9,1)
		for i in 3:
			var x=360+side*(232+108*i)
			var fence=stage.prop("fence-straight",x,486,-67,111,72,23,Vector3(.12,.05,0))
			stage.cast_shadow_of(fence,x,522)
		for i in 3:
			var x=360+side*(317+43*i)
			var y=623+i*238
			var size=1+i*.62
			var tree=plant("tree" if i==1 else "tree-pine",x,y,55+i*102,158*size,284*size,126*size,i*.84,3)
			stage.cast_shadow_of(tree,x,y)
			if i%2:
				var flowers=stage.prop("flowers",x-side*83*size,y+53,93+i*103,67*size,51*size,43*size)
				stage.cast_shadow_of(flowers,x-side*83*size,y+53+25*size)
		for i in 5:
			if i%2:
				var x=360+side*(185+37*i)
				var mushrooms=stage.prop("mushrooms",x,751+87*i,49,48+i*8,40+i*5,38,Vector3(0,i,0))
				stage.cast_shadow_of(mushrooms,x,751+87*i+(40+i*5)*.5)
