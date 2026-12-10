extends "res://scripts/minigames/minigame.gd"

# Drag a gem through the board to line up three or more of a color.
const GOALS=[8,16,28]
const LIMIT=9.0
const FINISH_LENGTH=.83
const REWARD="crystal"
const FINISH_CUE="crystal"
const GOAL="Match three gems in a row"
const CUE="Drag a gem to line up three"
const PC_CUE="WASD move  ·  Space to pick up or drop"
const SCENE=preload("res://scripts/minigames/mage_scene.gd")
const GEM_CELL=104
const SWAP_CAP=8
const FINISH_SWAP_CAP=4
const GEM=[Color("fb7252"),Color("459de9"),Color("32c28d"),Color("b077e7"),Color("ffc353")]
var gems=[]
var picked=-1
var swapped=false
var gem_cursor=14
var matched_gems=[]

func prepare():
	for i in 36:
		var color=arcade.rng.randi_range(0,4)
		while (i>=12 and gems[i-6]==color and gems[i-12]==color) or (i%6>=2 and gems[i-1]==color and gems[i-2]==color):
			color=(color+1)%5
		gems.append(color)

func time_limit():
	return LIMIT+arcade.skill*.16

func on_timeout():
	if picked>=0:
		cascade()
	arcade.stop()

func renders_before_start():
	return true

func score_fx(p):
	var fx=arcade.fx
	fx.ripple(p)
	fx.wave(p,fx.MINT,120,.3,7)

func gem_board():
	var extent=Vector2.ONE*GEM_CELL*6
	var center=Vector2(360,(arcade.HUD_BOTTOM+1400.0+arcade.bleed.y)*.5)
	return Rect2(center-extent*.5,extent)

func gem_idx(p):
	var board=gem_board()
	if not board.has_point(p): return -1
	var cell=Vector2i((p-board.position)/GEM_CELL)
	return cell.x+6*cell.y

func gem_pos(i):
	return gem_board().position+(Vector2(i%6,floori(i/6.0))+Vector2(.5,.5))*GEM_CELL

func mage_header_center():
	return (arcade.HUD_BOTTOM+gem_board().position.y-20.0)*.5

func spell_center():
	return Vector2(360,mage_header_center()+198+300*smoothstep(.43,.95,arcade.finish_progress()))

func exchange(p):
	if picked<0:
		picked=gem_idx(p)
	var dest=gem_idx(p)
	if dest<0 or dest==picked or picked<0:
		return
	swapped=true
	arcade.fx.drops.clear()
	while picked!=dest:
		var j=picked
		if dest%6!=picked%6:
			j+=signi(dest%6-picked%6)
		else:
			j+=6*signi(dest-picked)
		var tmp=gems[j]
		gems[j]=gems[picked]
		gems[picked]=tmp
		picked=j
	arcade.sound.emit("step")

func matches():
	var cells={}
	for i in 36:
		for step in [1,6]:
			if (step==1 and i%6>3) or (step==6 and i>=24):
				continue
			if gems[i]==gems[i+step] and gems[i]==gems[i+step*2]:
				for j in 3:
					cells[i+j*step]=true
	return cells

func cascade():
	picked=-1
	if not swapped:
		return
	swapped=false
	combo=0
	var fx=arcade.fx
	# A single lucky cascade cannot skip the harder finishing swaps.
	var credit=FINISH_SWAP_CAP if arcade.normal_reached() else SWAP_CAP
	for round_idx in 12:
		var group=matches()
		if not group:
			if round_idx==0:
				arcade.flawless=false
				fx.fail(arcade.pointer)
				arcade.cue.emit("step",.65)
			break
		combo+=1
		var boost=false
		var centroid=Vector2.ZERO
		if round_idx==0: matched_gems.clear()
		for i in group:
			if matched_gems.size()<18: matched_gems.append([gem_pos(i),gems[i]])
			boost=boost or gems[i]==arcade.player.e
			centroid+=gem_pos(i)
			fx.burst(gem_pos(i),GEM[gems[i]],9,.83)
			fx.wave(gem_pos(i),GEM[gems[i]],60,.22,7)
			gems[i]=-1
		# Continue clearing and refilling even after this drag spends its credit.
		var points=mini(credit,group.size()+int(boost)+round_idx)
		if points>0:
			arcade.award(centroid/group.size(),points)
			credit-=points
		for col in 6:
			var stack=[]
			var holes=0
			for row in range(5,-1,-1):
				var slot=row*6+col
				if gems[slot]<0:
					holes+=1
				elif holes>0:
					fx.drops[slot+6*holes]=[holes,0.0]
			for row in holes:
				fx.drops[row*6+col]=[holes,0.0]
			for row in 6:
				var val=gems[row*6+col]
				if val>=0:
					stack.append(val)
			while stack.size()<6:
				stack.push_front(arcade.rng.randi_range(0,4))
			for row in 6:
				gems[row*6+col]=stack[row]
		if arcade.result>=0:
			break

func move_gem_cursor(dir):
	var p=gem_pos(gem_cursor)+dir*GEM_CELL
	var idx=gem_idx(p)
	if idx<0:
		return
	gem_cursor=idx
	arcade.pointer=p
	if picked>=0:
		exchange(p)

func before_press():
	if arcade.keyboard and picked>=0:
		cascade()

func press_at(p):
	picked=gem_idx(p)

func release_at(_p):
	cascade()

func drag_to(p):
	exchange(p)

func key_pressed(key,dir):
	if key==KEY_SPACE:
		arcade.repeat_key=0
		if picked<0:
			picked=gem_cursor
			arcade.pointer=gem_pos(picked)
			arcade.sound.emit("step")
		else:
			cascade()
	else:
		move_gem_cursor(dir)
		arcade.repeat_key=key
		arcade.repeat_delay=.23

func keyboard_tick(_axis,_dt):
	if arcade.repeat_key!=0 and arcade.repeat_delay<=0:
		move_gem_cursor(arcade.DIRECTIONS[arcade.repeat_key])
		arcade.repeat_delay=.105

func draw_flourish(canvas,u):
	var color=canvas.ELEMENT[arcade.player.e]
	var milk=canvas.MILK
	for i in matched_gems.size():
		var gem=matched_gems[i]
		var points=PackedVector2Array()
		for j in 9:
			var along=maxf(0,u-.014*(8-j))
			var f=smoothstep(.012*i,.56+.009*i,along)
			var swirl=Vector2.RIGHT.rotated(i*2.4+f*3.6)
			points.append(gem[0].lerp(spell_center(),f)+swirl*111*sin(f*PI))
		if points[0].distance_to(points[-1])>5:
			canvas.draw_polyline(points,Color(GEM[gem[1]],.47),9,true)
			canvas.draw_polyline(points,Color(milk,.7),3,true)
	for i in 20:
		var a=i*2.4+.7*u
		var q=spell_center()+Vector2.RIGHT.rotated(a)*(86+fposmod(i*59.0-u*620,559))
		canvas.icon("star",q.x,q.y,.32+.24*sin(i+u*8),Color(milk,.68*sin(PI*u)))
	var glow=smoothstep(.24,.61,u)
	if glow<=0: return
	var p=spell_center()
	var r=(36+85*glow)*(.5 if arcade.result==0 else 1.0)
	canvas.draw_circle(p,r*1.43,Color(color,.19*glow))
	for j in 6:
		var a=TAU*j/6+u*3
		canvas.draw_arc(p,r,a,a+.82,18,Color(color.lightened(.53),glow),6,true)
		var mark=p+Vector2.RIGHT.rotated(a)*r
		canvas.icon("star",mark.x,mark.y,.6*glow,milk)
	canvas.draw_arc(p,r*.81,0,TAU,64,Color(milk,.88*glow),3,true)
	canvas.icon(str(arcade.player.e),p.x,p.y,1.55*glow,milk)

func draw():
	for i in 36:
		var p=gem_pos(i)
		if picked==i:
			arcade.draw_arc(p,44,0,TAU,36,arcade.MILK,4,true)
			p=arcade.pointer
		else:
			p.y+=arcade.fx.fall_offset(i)
		arcade.icon(["0","1","2","star","shield"][gems[i]],p.x,p.y,.82,arcade.MILK)
	if arcade.keyboard:
		var p=gem_pos(gem_cursor)
		var rect=Rect2(p-Vector2(48,48),Vector2(96,96))
		arcade.draw_rect(rect,arcade.GOLD if picked>=0 else arcade.MILK,false,6,true)
	if combo>=2:
		arcade.text_at("×"+str(combo),360,gem_board().end.y+110,roundi(50+arcade.fx.pop*53),arcade.SUN)
