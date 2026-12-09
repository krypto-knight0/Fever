extends Control

# Both labels share a baseline. Moving the clipping edge changes the ink
# inside the letters without moving the word when progress rises or falls.
var base=Label.new()
var mask=Control.new()
var ink=Label.new()
const FACE_SIZE=58
const EXTENT=Vector2(260,86)

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var face=FontVariation.new()
	face.base_font=ThemeDB.fallback_font
	face.variation_embolden=.9
	add_child(base)
	add_child(mask)
	mask.clip_contents=true
	mask.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mask.add_child(ink)
	for label in [base,ink]:
		label.size=EXTENT
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font",face)
		label.add_theme_font_size_override("font_size",FACE_SIZE)

func display(word,base_color,fill_color,fraction):
	base.text=word
	ink.text=word
	base.self_modulate=base_color
	ink.self_modulate=fill_color
	var edge=lerpf(EXTENT.y*.77,EXTENT.y*.20,fraction)
	mask.position.y=edge
	mask.size=Vector2(EXTENT.x,EXTENT.y-edge)
	ink.position.y=-edge
	mask.visible=fraction>0
