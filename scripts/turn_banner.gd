extends "res://scripts/paint.gd"

# The turn banner: a strip of the indoor minigames' tiles across the map, in the
# side's color, with shockwaves running through it from left to right.
const TileGrid=preload("res://scripts/tile_grid.gd")
const LENGTH=1.05
const HEIGHT=102.0
# Three whole rows of tiles.
const ZOOM=HEIGHT/3.0/88.0
const ENEMY=Color("e2281a")
const PLAYER=Color("1c78ee")
# The first wave enters as the strip opens, and each next one this much later.
const WAVE_START=.06
const WAVE_EVERY=.36
const WAVE_SPEED=1500.0
const WAVE_FROM=-410.0
# The waves lean: the top of the strip is this far ahead of its middle, for each pixel up.
const WAVE_LEAN=.55
var grid=TileGrid.new()
var lettering=FontVariation.new()
var enemy=false
var alpha=0.0
var slide=0.0
var open=0.0
var middle=700.0

func _init():
	lettering.base_font=font
	lettering.variation_embolden=.85
	grid.show_behind_parent=true
	grid.material.set_shader_parameter("drift",0.0)
	grid.material.set_shader_parameter("lean",WAVE_LEAN)
	add_child(grid)
	hide()

# Shows the banner `elapsed` seconds in, centered on this height, or hides it.
func show_at(elapsed,for_enemy,y):
	var age=elapsed/LENGTH
	var arrive=smoothstep(0.0,.2,age)
	var leave=smoothstep(.72,1.0,age)
	alpha=arrive*(1.0-leave)
	visible=age>=0 and age<1 and alpha>=.001
	if not visible: return
	enemy=for_enemy
	middle=y
	slide=-130*(1.0-arrive)+180*leave
	# It opens from its middle line, and closes back onto it.
	open=HEIGHT*lerpf(.25,1.0,alpha)
	grid.fit(Rect2(0,y-open*.5,720,open),Vector2(360,y),ZOOM)
	grid.tint(ENEMY if enemy else PLAYER)
	grid.modulate.a=alpha
	grid.advance(elapsed+(20.0 if enemy else 0.0))
	grid.sweep(fronts(elapsed))
	queue_redraw()

# The three newest waves. One that hasn't started, or is past the edge, is far away.
func fronts(elapsed):
	var newest=floori((elapsed-WAVE_START)/WAVE_EVERY)
	var at=[]
	for i in 3:
		var wave=newest-i
		at.append(WAVE_FROM+(elapsed-WAVE_START-wave*WAVE_EVERY)*WAVE_SPEED if wave>=0 else -10000.0)
	return Vector3(at[0],at[1],at[2])

func _draw():
	var accent=ENEMY if enemy else PLAYER
	for edge in [-1,1]:
		var y=middle+edge*open*.5
		box(0,y-2,720,4,Color(accent.lerp(MILK,.35),alpha))
	var label="Enemy Turn" if enemy else "Player Turn"
	var at=Vector2(360+slide-200,middle+18)
	draw_string_outline(lettering,at,label,HORIZONTAL_ALIGNMENT_CENTER,400,52,16,Color(accent.darkened(.78),alpha*.85))
	draw_string(lettering,at,label,HORIZONTAL_ALIGNMENT_CENTER,400,52,Color(MILK,alpha))
