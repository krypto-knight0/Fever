extends "res://scripts/minigames/grid_scene.gd"

# A gem board under the casting mage. Matched gems gather into the spell.
const GOLD=Color("ffc43f")
const TILE=Color("374a70")

func _init():
	has_partner=false
	backdrop_color=Color("202b49")

func reward():
	stage.hero.play("Ranged_Magic_Spellcasting",.55)
	stage.hero.player.queue("Idle_A")

func conclude():
	stage.hero.play("Ranged_Magic_Spellcasting",.76)

func jewel(x,y,z,diameter,index,spin):
	stage.prop("jewel",x,y,z,diameter,diameter,diameter*.87,Vector3(-.07,spin,.12*sin(spin)),game.GEM[index])

func render():
	super()
	var t=arcade.t
	var u=arcade.finish_progress()
	var board_center=game.gem_board().get_center()
	var header_y=game.mage_header_center()
	var cast_lift=smoothstep(.0,.45,u)
	stage.pose_at(stage.hero,360,header_y+85+95*cast_lift,152,.67+arcade.fx.pop*.10+.33*cast_lift,.21)
	stage.shade_pool(360,header_y+88+95*cast_lift,-40,190,50)
	stage.prop("spellbook_open",360,header_y+52+sin(t*3)*6+72*cast_lift,271,100+35*cast_lift,24,73,Vector3(-1.0,.12,PI+.04))
	if arcade.result>=0:
		for i in game.matched_gems.size():
			var gem=game.matched_gems[i]
			var rise=smoothstep(.012*i,.56+.009*i,u)
			if rise>=1.0: continue
			var origin=gem[0]
			var swirl=Vector2.RIGHT.rotated(i*2.4+rise*3.6)
			var p=origin.lerp(game.spell_center(),rise)+swirl*111*sin(rise*PI)
			jewel(p.x,p.y,310+i*3,81-70*rise,gem[1],i+rise*6)
		if u>.28:
			var power=smoothstep(.28,.66,u)
			var p=game.spell_center()
			var size=(28+132*power)*(.5 if arcade.result==0 else 1.0)
			stage.prop("jewel",p.x,p.y,461,size,size,size,Vector3(.4,u*8,.22),arcade.ELEMENT[arcade.player.e].lightened(.23))
		if u>.26:
			return
	var drop=1150*smoothstep(0.0,.26,u)
	stage.prop("shape-cube-rounded",board_center.x,board_center.y+drop,-101,665,665,83,Vector3.ZERO,Color("15253d"))
	stage.shade_pool(board_center.x+7,board_center.y+drop+20,-150,780,780,.70,7.0)
	var group=game.matches()
	for i in 36:
		var p=game.gem_pos(i)+Vector2(0,drop)
		var color=TILE if (i+floori(i/6.0))%2 else Color("2e4360")
		# Gems of the mage's own element stand out: they count double.
		if game.gems[i]==arcade.player.e: color=color.lerp(arcade.ELEMENT[arcade.player.e],.42)
		stage.prop("shape-cube-rounded",p.x,p.y,-48,98,98,29,Vector3.ZERO,GOLD if group.has(i) else color)
		if i!=game.picked and not (arcade.result>=0 and game.matched_gems.any(func(gem):return gem[0]==game.gem_pos(i))):
			var fall=arcade.fx.fall_offset(i)
			stage.shade_pool(p.x+5,p.y+fall+11,-28,108,108,.62)
			jewel(p.x,p.y+fall,42,81,game.gems[i],t*.54+i*.7)
	if game.picked>=0 and arcade.result<0:
		# A lifted gem throws a softer, further shadow.
		var pointer=arcade.pointer
		stage.shade_pool(pointer.x+13,pointer.y+29,-26,132,132,.46)
		jewel(pointer.x,pointer.y,168,96,game.gems[game.picked],t*2)
	for side in [-1,1]:
		stage.prop("star",360+side*119,header_y-4+sin(t*2)*9,0,45,45,24,Vector3(0,t,.13*side))
