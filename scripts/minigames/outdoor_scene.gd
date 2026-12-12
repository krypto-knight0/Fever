extends "res://scripts/minigames/minigame_scene.gd"

# Sky for the outdoor minigames: a painted sun and clouds, and distant hills.
const PALETTE=preload("res://art/platformer/Textures/colormap.png")
var scenery=[]
var sky=MeshInstance3D.new()
var sky_material=ShaderMaterial.new()
var sky_color=Color("a5def3")
var sky_top=Color("3f9be6")
var mist_color=Color("b1e2f2")
var cloud_shadow=Color("9fc0ea")
var cloud_light=Color("fcffff")
var sun_x=1.91
var sun_glow=Color("ffe39e")
# Where the painted sky meets the land, in canvas pixels. It's behind the hills.
var skyline=500.0

func build():
	for amount in [.62,.38,.14,-1.0]:
		var material=ShaderMaterial.new()
		material.shader=preload("res://scripts/shaders/parallax.gdshader")
		material.set_shader_parameter("palette",PALETTE)
		material.set_shader_parameter("density",amount)
		scenery.append(material)
	sky_material.shader=preload("res://scripts/shaders/sky.gdshader")
	sky_material.set_shader_parameter("cloud_map",preload("res://art/sky/clouds.png"))
	sky.mesh=QuadMesh.new()
	sky.mesh.size=Vector2(2,2)
	sky.material_override=sky_material
	sky.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.custom_aabb=AABB(Vector3.ONE*-9000,Vector3.ONE*18000)
	add_child(sky)

# Clouds near enough to fly past: the same painted ones, on cards that face the camera.
static var card_mesh
static func cloud_card():
	if not card_mesh:
		card_mesh=QuadMesh.new()
		card_mesh.size=Vector2(4.4,2.2)
	return card_mesh

func card_material(curved):
	var material=ShaderMaterial.new()
	material.shader=preload("res://scripts/shaders/cloud_card.gdshader")
	material.set_shader_parameter("cards",preload("res://art/sky/cloud_cards.png"))
	material.set_shader_parameter("shadow",cloud_shadow)
	material.set_shader_parameter("light",cloud_light)
	material.set_shader_parameter("curved",curved)
	return material

func enter():
	for material in scenery:
		material.set_shader_parameter("mist",mist_color)
	sky_material.set_shader_parameter("zenith",sky_top)
	sky_material.set_shader_parameter("horizon",sky_color)
	sky_material.set_shader_parameter("cloud_light",cloud_light)
	sky_material.set_shader_parameter("cloud_shadow",cloud_shadow)
	sky_material.set_shader_parameter("sun_glow",sun_glow)
	sky_material.set_shader_parameter("horizon_y",skyline/1400.0)
	sky_material.set_shader_parameter("sun_at",Vector2((360.0+sun_x*100.0)/720.0,330.0/1400.0))
	stage.env.background_color=sky_color

# Points the stage's sun so shadows fall straight away from the sun painted in
# the sky. The painted suns sit low, and shadows that long would swallow the
# ground, so the light climbs to at least SUN_RISE while keeping its heading.
const SUN_RISE=.5
func shine_from(sun:Vector3):
	var toward=sun.normalized()
	var away=Vector2(-toward.x,-toward.z).normalized()
	var rise=maxf(asin(toward.y),SUN_RISE)
	var travel=Vector3(away.x*cos(rise),-sin(rise),away.y*cos(rise))
	stage.light_source.basis=Basis.looking_at(travel,Vector3.UP)
	# The flat shadows painted under figures follow the same heading on screen.
	var across=stage.camera.basis.inverse()*travel
	stage.shadow_lean=clampf(across.x/maxf(absf(travel.y),.1),-.8,.8)

# The direction of the sun painted on a flat sky, seen through a camera whose
# vertical half view spans 700 canvas pixels at this distance.
func painted_sun(distance):
	return (stage.camera.basis*Vector3(sun_x*100.0,700.0-330.0,-distance)).normalized()

# How fast the painted clouds slide by, in shares of the whole sky per second.
func breeze():
	return arcade.t*.0022

func render():
	sky_material.set_shader_parameter("drift",breeze())
	backdrop()
func backdrop():
	for i in 6:
		var hill=stage.prop("cloud-wide",i*164-31,483+(i%3)*24,-1170,441,257,88)
		hill.material_override=stage.kit.finish(Color("76bbb0" if i%2 else "6baea5"))

# A pure yaw preserves the mesh's bottom edge at the ground coordinate.
func plant(id,x,ground,z,w,h,d,yaw,layer):
	var model=stage.prop(id,x,ground-h*.5,z,w,h,d,Vector3(0,yaw,0))
	model.material_override=scenery[layer]
	return model
