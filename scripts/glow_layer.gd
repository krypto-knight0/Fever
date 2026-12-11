extends Node2D

# Bloom for effects that are drawn on the canvas, over the 3D views: soft light
# added around them. `source` draws it, given this layer, and calls halo().
const Bloom=preload("res://scripts/bloom.gd")
var source=Callable()
static var falloff:GradientTexture2D

func _init():
	material=CanvasItemMaterial.new()
	material.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	if falloff: return
	var g=Gradient.new()
	g.offsets=PackedFloat32Array([0,.25,.55,1])
	g.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.5),Color(1,1,1,.14),Color(1,1,1,0)])
	falloff=GradientTexture2D.new()
	falloff.gradient=g
	falloff.fill=GradientTexture2D.FILL_RADIAL
	falloff.fill_from=Vector2(.5,.5)
	falloff.fill_to=Vector2(.5,0)
	falloff.width=64
	falloff.height=64

func _process(_dt):
	visible=Bloom.on()
	if visible: queue_redraw()

func _draw():
	source.call(self)

func halo(at,radius,color,strength):
	var alpha=clampf(strength*Bloom.gain(),0.0,1.0)
	if alpha<.01 or radius<1: return
	draw_texture_rect(falloff,Rect2(at-Vector2.ONE*radius,Vector2.ONE*radius*2),false,Color(color,alpha))
