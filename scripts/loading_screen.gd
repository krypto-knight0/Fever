extends "res://scripts/paint.gd"

# Covers the launch while every minigame's land, shaders and effects get ready, so
# nothing has to load in the middle of play. It takes all input until it lifts.
# A shockwave through the tiles behind it marks the end of the wait.
const Bloom=preload("res://scripts/bloom.gd")
const TileGrid=preload("res://scripts/tile_grid.gd")
const FADE=.35
# How long the shockwave runs before the screen starts to fade.
const WAVE_TIME=.42
const TINT=Color("2264c8")
const BAR=Rect2(130,790,460,26)
# The main menu shows it in the same place.
const LOGO=preload("res://art/title.svg")
const LOGO_AT=Rect2(0,112,720,490)
# The map draws behind it for this many frames, each way, before it lifts.
const SETTLE_FRAMES=5
var grid=TileGrid.new()
var middle=700.0
var share=0.0
var shown=0.0
var time=0.0
var last_tick=0
# The most of the bar that fills in a second, so each icon takes its time to light.
const FILL_PACE=.9
# An icon lights up, and hops, once the bar has passed it. Each takes this long over
# it, however slowly the bar is filling.
const LIGHT_TIME=.32
var lit=[]
# An icon's own clock keeps up through all but the longest steps.
const LONGEST_LIGHT_STEP=.1
# No frame moves anything further than this many seconds' worth.
const LONGEST_STEP=.034

func _init():
	grid.show_behind_parent=true
	grid.tint(TINT)
	lit.resize(CLASS_ICONS.size())
	lit.fill(0.0)
	add_child(grid)

func cover(arcade):
	show()
	grid.fit(Rect2(-1440,middle-2200,3600,4400),Vector2(360,middle))
	# Nothing behind it needs drawing yet, and nothing here needs a steady frame rate.
	var map=get_viewport()
	map.disable_3d=true
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 2: await RenderingServer.frame_post_draw
	await arcade.warm_up(func(done): share=done)
	map.disable_3d=false
	arcade.Settings.apply_frame_rate()
	# With bloom both ways, like the minigames.
	for opposite in [true,false]:
		Bloom.turn(opposite)
		for i in SETTLE_FRAMES: await arcade.stage.gentle.draw(get_parent().world)
	share=1.0
	while shown<.995: await get_tree().process_frame
	shown=1.0
	while lit.back()<1: await get_tree().process_frame
	grid.wave(BAR.get_center()-Vector2(360,700))
	await get_tree().create_timer(WAVE_TIME).timeout

func lift():
	var tween=create_tween()
	tween.tween_property(self,"modulate:a",0.0,FADE)
	tween.tween_callback(queue_free)

func _input(_event):
	get_viewport().set_input_as_handled()

func _process(_dt):
	# The warm-up slows the engine's clock, so this keeps its own. A slow step of the
	# loading holds everything still for a moment instead of making it jump.
	var now=Time.get_ticks_usec()
	var passed=(now-last_tick)/1000000.0 if last_tick else 0.0
	var dt=minf(passed,LONGEST_STEP)
	last_tick=now
	time+=dt
	grid.advance(time)
	# The bar glides between steps, and never runs backward.
	shown=maxf(shown,minf(lerpf(shown,share,1.0-exp(-dt*9.0)),shown+dt*FILL_PACE))
	light_icons(minf(passed,LONGEST_LIGHT_STEP))
	queue_redraw()

func light_icons(dt):
	for i in lit.size():
		if shown*lit.size()>=i+.99: lit[i]=minf(1.0,lit[i]+dt/LIGHT_TIME)

func _draw():
	draw_set_transform(Vector2(0,middle-700.0))
	for i in CLASS_ICONS.size():
		var x=360+(i-2.5)*84
		var y=690-14*sin(lit[i]*PI)
		disk(x,y,33,INK.lerp(ELEMENT[i%3],smoothstep(0.0,.6,lit[i])))
		draw_set_transform(Vector2(0,middle-700.0))
		var mark=DIM.lerp(MILK,smoothstep(0.0,.6,lit[i]))
		draw_icon(CLASS_ICONS[i],x,y,mark)
	draw_texture_rect(LOGO,LOGO_AT,false)
	box(BAR.position.x,BAR.position.y,BAR.size.x,BAR.size.y,INK,13)
	var fill=(BAR.size.x-8)*shown
	if fill>=18: box(BAR.position.x+4,BAR.position.y+4,fill,BAR.size.y-8,SUN,9)
	text_at("Getting ready",360,860,28,MILK)

# icon() sets its own transform, so it needs the whole offset itself.
func draw_icon(id,x,y,col):
	icon(id,x,y+middle-700.0,.95,col)
	draw_set_transform(Vector2(0,middle-700.0))
