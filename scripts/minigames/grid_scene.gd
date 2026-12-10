extends "res://scripts/minigames/minigame_scene.gd"

# The glowing tile backdrop of the indoor minigames, tinted by the grade.
var grid=ShaderMaterial.new()
var healer_tint=false
var backdrop_color=Color("202b49")

func build():
	grid.shader=preload("res://scripts/shaders/arcade_grid.gdshader")
	var quad=ground_quad(grid)
	quad.mesh.size=Vector2(7.2,14)
	quad.position=Vector3(0,0,-6)

func enter():
	grid.set_shader_parameter("healer",healer_tint)
	stage.env.background_color=backdrop_color

func grade_changed(tier,tint):
	var element=arcade.ELEMENT[arcade.player.e]
	grid.set_shader_parameter("element",element if tier==0 else element.lerp(tint,.81))

func render():
	grid.set_shader_parameter("phase",arcade.fx.clock)
	for i in 3:
		var pulse=arcade.fx.ripples[i] if i<arcade.fx.ripples.size() else Vector3(0,0,-10)
		grid.set_shader_parameter("hit"+str(i),pulse)
