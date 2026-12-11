extends "res://scripts/minigames/grid_scene.gd"

# The cluster of orbs hangs over a dark slab, and the mage stands at the foot of the
# board, casting each orb up from over their head. Orbs of the mage's own element are
# brighter: they count double.
const Game=preload("res://scripts/minigames/orb_volley.gd")
# See-through, so the grid behind the board shows.
const SLAB=Color("15253d",.45)
var cast_time=-9.0

func _init():
	has_partner=false
	backdrop_color=Color("1f2747")

func enter():
	super()
	cast_time=-9.0

func actors_ready():
	stage.hero.play("Idle_A")

func cast():
	cast_time=arcade.fx.clock
	stage.hero.play("Ranged_Magic_Shoot",.32)
	stage.hero.player.queue("Idle_A")

func pushed():
	pass

func stuck(_cell):
	pass

func reward():
	stage.hero.play("Ranged_Magic_Spellcasting",.5)
	stage.hero.player.queue("Idle_A")

func conclude():
	stage.hero.play("Ranged_Magic_Spellcasting",.76)

func orb(p,z,color,size=1.0,own=false):
	var tint=Game.COLORS[color]
	if own: tint=tint.lightened(.18)
	var d=Game.RADIUS*1.9*size
	stage.prop("orb",p.x,p.y,z,d,d,d,Vector3.ZERO,tint)

func render():
	super()
	var u=arcade.finish_progress()
	var drop=1150*smoothstep(0.0,.3,u)
	var board_top=Game.TOP-14
	var board_bottom=game.cell_pos(Vector2i(0,Game.MAX_ROWS-1)).y+Game.RADIUS+14
	stage.prop("shape-cube-rounded",360,(board_top+board_bottom)*.5+drop,-101,Game.RIGHT-Game.LEFT+34,board_bottom-board_top,60,Vector3.ZERO,SLAB)
	stage.shade_pool(367,(board_top+board_bottom)*.5+drop+18,-150,Game.RIGHT-Game.LEFT+120,board_bottom-board_top+90,.25,7.0)
	var own=arcade.player.e
	for cell in game.grid:
		var p=game.cell_pos(cell)+Vector2(0,drop)
		stage.shade_pool(p.x+5,p.y+10,-30,82,82,.55)
		orb(p,40,game.grid[cell],1.0,game.grid[cell]==own)
	if arcade.result>=0: return
	if game.shot: orb(game.shot.p,60,game.shot.color,1.0,game.shot.color==own)
	for each in game.falling: orb(each[0],70,each[2],.95)
	# The mage below the launcher, with the orb to cast floating over their head.
	var recoil=exp(-(arcade.fx.clock-cast_time)*9.0)
	stage.pose_at(stage.hero,360,1330,150,.62,.0)
	stage.shade_pool(360,1332,-40,170,46)
	# The next orb swells into the launcher as it readies.
	var ready=smoothstep(0.0,1.0,game.readiness())
	orb(Game.LAUNCHER+Vector2(0,8*recoil+4*sin(arcade.t*4.0)),90,game.current,(1.05-.3*recoil)*(.35+.65*ready),game.current==own)
	orb(Game.NEXT_AT,90,game.next,.62,game.next==own)
