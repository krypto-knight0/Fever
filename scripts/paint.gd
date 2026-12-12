extends Node2D

const INK=Color("20354a")
const NAVY=Color("172e42")
const MILK=Color("fff9e6")
const DIM=Color("557080")
const MINT=Color("39c59a")
const CORAL=Color("ff785c")
const SUN=Color("ffd36a")
const ICE=Color("8bd8fa")
const ELEMENT=preload("res://scripts/battle.gd").ELEMENT_COLORS
const RESULT_NAMES=["Miss","Glance","Hit","Crit!"]
const RESULT_COLORS=[Color.WHITE,Color("67bdff"),Color("ffda52"),Color("ff6944")]
var font=ThemeDB.fallback_font

func box(x,y,w,h,c,r=0):
	if w<=0 or h<=0:
		return
	if not r:
		draw_rect(Rect2(x,y,w,h),c)
	else:
		var style=StyleBoxFlat.new()
		style.bg_color=c
		style.set_corner_radius_all(mini(int(r),int(minf(w,h)/2)))
		draw_style_box(style,Rect2(x,y,w,h))

func text_at(s,x,y,size=25,col=INK,align=0):
	var value=str(s)
	var width=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	draw_string(font,Vector2(x-width*(1-align)*0.5,y+size*0.34),value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,col)

func disk(x,y,r,col):
	draw_circle(Vector2(x,y),r,col,true,-1,true)

func stroke(points,col,w=4):
	draw_polyline(PackedVector2Array(points),col,w,true)
	for pt in points:
		draw_circle(pt,w/2,col)

func shape(points,col):
	draw_colored_polygon(PackedVector2Array(points),col)

const CLASS_ICONS=["sword","horse","wing","bow","magic","heal"]
const MOVE_ICONS=["boot","horse","wing"]
const TERRAIN_TINT=[Color("b6dd89"),Color("96cb9b"),Color("b6c6c7"),Color("98d6e5"),Color("c7d5b4"),Color("d9cda4")]
static var landscapes={}

func terrain_portrait(k,x,y):
	if not landscapes.has(k):
		landscapes[k]=load("res://art/portraits/terrain%d.png"%k)
	box(x-57,y-57,114,114,TERRAIN_TINT[k],24)
	draw_texture_rect(landscapes[k],Rect2(x-56,y-56,112,112),false)
	box(x-36,y+49,72,6,TERRAIN_TINT[k].darkened(.24),3)

func icon(id,x,y,s=1.0,col=INK):
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*s)
	
	match id:
		"boot":
			shape([Vector2(-13,-18),Vector2(5,-18),Vector2(4,-2),Vector2(11,5),Vector2(18,6),Vector2(20,13),Vector2(-15,13),Vector2(-14,3)],col)
			stroke([Vector2(-15,17),Vector2(19,17)],col,4)
		"horse":
			# A chess knight profile, drawn with the same solid strokes as the combat icons.
			shape([Vector2(-15,18),Vector2(-10,8),Vector2(-3,1),Vector2(-4,-4),Vector2(-12,1),Vector2(-19,-3),Vector2(-16,-10),Vector2(-6,-17),Vector2(-7,-22),Vector2(0,-18),Vector2(5,-21),Vector2(12,-13),Vector2(15,-3),Vector2(15,9),Vector2(19,18)],col)
		"wing":
			shape([Vector2(-17,16),Vector2(-16,3),Vector2(-9,-6),Vector2(19,-18),Vector2(13,-6),Vector2(1,-1),Vector2(13,-3),Vector2(7,6),Vector2(-3,9),Vector2(4,9),Vector2(-4,15)],col)
		"bow":
			draw_arc(Vector2(-14,13),29,-PI*.5,.04,16,col,4.5,true)
			stroke([Vector2(-14,-16),Vector2(15,14)],col,3)
			stroke([Vector2(-14,13),Vector2(15,-16)],col,4)
			shape([Vector2(18,-19),Vector2(15,-8),Vector2(7,-16)],col)
		"retry":
			draw_arc(Vector2.ZERO,16,-PI*.73,PI*.96,28,col,5,true)
			shape([Vector2(-18,-2),Vector2(-17,-23),Vector2(1,-10)],col)
		"undo":
			draw_arc(Vector2(1,3),16,-PI*.5,PI*.72,28,col,4.7,true)
			stroke([Vector2(1,-13),Vector2(-17,-13)],col,4.7)
			stroke([Vector2(-8,-22),Vector2(-17,-13),Vector2(-8,-4)],col,4.7)
		"back":
			stroke([Vector2(-19,-6),Vector2(4,-6),Vector2(13,-3),Vector2(17,5),Vector2(14,13),Vector2(7,16),Vector2(-5,16)],col,4.5)
			stroke([Vector2(-8,-17),Vector2(-19,-6),Vector2(-8,5)],col,4.5)
		"eye":
			for i in [-1,1]:
				stroke([Vector2(-22,0),Vector2(-13,9*i),Vector2(-5,13*i),Vector2(5,13*i),Vector2(13,9*i),Vector2(22,0)],col,3.5)
			disk(0,0,6.5,col)
		"check":
			stroke([Vector2(-16,0),Vector2(-5,11),Vector2(17,-13)],col,5)
		"next":
			for j in [-10,8]:
				stroke([Vector2(j-6,-13),Vector2(j+6,0),Vector2(j-6,13)],col,4.5)
		"gear":
			for i in 8:
				var along=Vector2.RIGHT.rotated(i*TAU/8)
				stroke([along*13,along*20],col,6)
			var ring=[]
			for i in 17: ring.append(Vector2.RIGHT.rotated(i*TAU/16)*12)
			stroke(ring,col,5)
		"menu":
			for i in [-1,0,1]:
				stroke([Vector2(-16,i*12),Vector2(16,i*12)],col,4)
				disk(i*9,i*12,5,col)
		"sword","fight":
			for i in ([1,-1] if id=="fight" else [1]):
				shape([Vector2(-12*i,7),Vector2(10*i,-17),Vector2(19*i,-19),Vector2(17*i,-10),Vector2(-7*i,12)],col)
				stroke([Vector2(-16*i,4),Vector2(-4*i,16)],col,4)
				stroke([Vector2(-11*i,11),Vector2(-18*i,18)],col,5)
		"magic","star":
			for p in [Vector2.ZERO,Vector2(14,-14)]:
				var z=16 if p==Vector2.ZERO else 6
				shape([p+Vector2(-z,0),p+Vector2(-z*.28,-z*.28),p+Vector2(0,-z*1.27),p+Vector2(z*.28,-z*.28),p+Vector2(z,0),p+Vector2(z*.28,z*.28),p+Vector2(0,z*1.27),p+Vector2(-z*.28,z*.28)],col)
		"skull":
			# Drawn in outline, with solid eyes, so it reads on any background.
			draw_arc(Vector2(0,-3),15,PI*.78,PI*2.22,28,col,4,true)
			stroke([Vector2(-11.5,6.6),Vector2(-8,12),Vector2(-8,18),Vector2(8,18),Vector2(8,12),Vector2(11.5,6.6)],col,4)
			for tooth in [-3,3]:
				stroke([Vector2(tooth,13),Vector2(tooth,18)],col,2.5)
			disk(-6,-1,4.8,col)
			disk(6,-1,4.8,col)
			shape([Vector2(-2.6,9),Vector2(0,4),Vector2(2.6,9)],col)
		"edge_up","edge_down":
			# Double chevrons for an element or class advantage, or a disadvantage.
			var d=-1 if id=="edge_up" else 1
			for j in [-6,6]:
				stroke([Vector2(-11,j-5*d),Vector2(0,j+5*d),Vector2(11,j-5*d)],col,4.5)
		"shield","ward":
			var pts=[Vector2(-15,-12),Vector2(0,-18),Vector2(15,-12),Vector2(14,4),Vector2(9,12),Vector2(0,19),Vector2(-9,12),Vector2(-14,4),Vector2(-15,-12)]
			stroke(pts,col,4)
			if id=="ward":
				shape([Vector2(0,-16),Vector2(14,-11),Vector2(12,6),Vector2(0,17)],col)
		"terrain_def":
			stroke([Vector2(-18,7),Vector2(0,17),Vector2(18,7)],col,4)
			stroke([Vector2(-18,0),Vector2(0,10),Vector2(18,0)],col,4)
			shape([Vector2(-19,-7),Vector2(0,-18),Vector2(19,-7),Vector2(0,4)],col)
		"skill","target":
			draw_arc(Vector2.ZERO,14,0,TAU,32,col,3.5,true)
			for d in [Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2.RIGHT]:
				stroke([d*11,d*20],col,3.5)
			disk(0,0,4,col)
		"coin":
			disk(0,0,18,col)
			disk(0,0,14,SUN)
			draw_arc(Vector2.ZERO,9,-PI*.75,PI*.75,20,col,3.5,true)
		"chest":
			shape([Vector2(-19,-3),Vector2(-19,-9),Vector2(-13,-16),Vector2(13,-16),Vector2(19,-9),Vector2(19,-3)],col)
			box(-19,1,38,16,col,3)
			box(-5,-5,10,12,SUN,2)
		"shop":
			# A market stall under a scalloped awning.
			shape([Vector2(-15,-18),Vector2(15,-18),Vector2(20,-5),Vector2(-20,-5)],col)
			for i in 4: disk(-15+10*i,-5,5,col)
			stroke([Vector2(-14,0),Vector2(-14,17),Vector2(14,17),Vector2(14,0)],col,4)
		"crown":
			shape([Vector2(-19,-11),Vector2(-9,-1),Vector2(0,-18),Vector2(9,-1),Vector2(19,-11),Vector2(15,10),Vector2(-15,10)],col)
			stroke([Vector2(-14,16),Vector2(14,16)],col,4)
		"event":
			draw_arc(Vector2(0,-8),9,-PI*.95,PI*.42,20,col,5,true)
			stroke([Vector2(2.5,0),Vector2(0,4),Vector2(0,7)],col,5)
			disk(0,16,3.6,col)
		"camp":
			shape([Vector2(0,-17),Vector2(20,16),Vector2(7,16),Vector2(0,3),Vector2(-7,16),Vector2(-20,16)],col)
		"heal":
			box(-6,-18,12,36,col,2)
			box(-18,-6,36,12,col,2)
		"heart":
			for i in [-1,1]: disk(i*8.5,-6,9.6,col)
			shape([Vector2(-17.2,-1.5),Vector2(-8,-9),Vector2(8,-9),Vector2(17.2,-1.5),Vector2(0,18)],col)
		"low":
			stroke([Vector2(0,-15),Vector2(0,3)],col,9)
			disk(0,15,5.5,col)
		"up","down":
			var d=1 if id=="up" else -1
			stroke([Vector2(0,15*d),Vector2(0,-8*d)],col,8)
			shape([Vector2(-15,-3*d),Vector2(0,-19*d),Vector2(15,-3*d)],col)
		"dice":
			stroke([Vector2(-14,-14),Vector2(14,-14),Vector2(14,14),Vector2(-14,14),Vector2(-14,-14)],col,5)
			for p in [Vector2(-6,-6),Vector2.ZERO,Vector2(6,6)]: disk(p.x,p.y,3.4,col)
		"vine":
			var stem=[]
			for i in 13: stem.append(Vector2(sin(i*TAU/9)*7,18-i*3))
			stroke(stem,col,4)
			for leaf in [[Vector2(6,8),1],[Vector2(-4,-2),-1],[Vector2(5,-11),1]]:
				var at=leaf[0]
				shape([at,at+Vector2(5*leaf[1],-8),at+Vector2(14*leaf[1],-8),at+Vector2(10*leaf[1],1)],col)
		"crack":
			shape([Vector2(-17,-13),Vector2(-2,-18),Vector2(-6,-6),Vector2(2,1),Vector2(-5,17),Vector2(-14,6)],col)
			shape([Vector2(5,-17),Vector2(18,-13),Vector2(15,6),Vector2(3,16),Vector2(9,-1),Vector2(1,-7)],col)
		"push","pull":
			# Someone, and an arrow that drives them off or draws them in.
			var d=1 if id=="push" else -1
			disk(13 if id=="push" else -13,0,6.5,col)
			stroke([Vector2(-18*d,0),Vector2(-4*d,0)] if id=="push" else [Vector2(18,0),Vector2(4,0)],col,5)
			shape([Vector2(-8,-11),Vector2(4,0),Vector2(-8,11)] if id=="push" else [Vector2(8,-11),Vector2(-4,0),Vector2(8,11)],col)
		"beacon":
			shape([Vector2(-5,-4),Vector2(5,-4),Vector2(9,18),Vector2(-9,18)],col)
			disk(0,-10,5,col)
			for i in [-1,1]:
				for r in [11,18]: draw_arc(Vector2(0,-10),r,(0 if i>0 else PI)-.7,(0 if i>0 else PI)+.7,10,col,3.5,true)
		"apple":
			for i in [-1,1]: disk(i*6,4,11.5,col)
			stroke([Vector2(0,-6),Vector2(3,-16)],col,4)
			shape([Vector2(4,-10),Vector2(9,-18),Vector2(17,-17),Vector2(12,-9)],col)
		"paw":
			disk(0,8,9.5,col)
			for p in [Vector2(-14,-1),Vector2(-6,-12),Vector2(6,-12),Vector2(14,-1)]: disk(p.x,p.y,5,col)
		"drop":
			disk(0,6,12,col)
			shape([Vector2(-11.4,2),Vector2(0,-19),Vector2(11.4,2)],col)
		"fang":
			stroke([Vector2(-18,-11),Vector2(-8,-7),Vector2(8,-7),Vector2(18,-11)],col,5)
			for i in [-1,1]: shape([Vector2(i*15,-7),Vector2(i*5,-6),Vector2(i*9,16)],col)
		"burst":
			disk(0,0,6.5,col)
			for i in 8:
				var along=Vector2.RIGHT.rotated(i*TAU/8)
				shape([along*10+along.orthogonal()*4,along*(21 if i%2==0 else 17),along*10-along.orthogonal()*4],col)
		"specialist":
			for i in 3:
				var at=Vector2(0,-12).rotated(i*TAU/3)
				disk(at.x,at.y,6.2,col)
				draw_arc(Vector2.ZERO,13,-PI*.5+i*TAU/3+.62,-PI*.5+(i+1)*TAU/3-.62,10,col,4,true)
		"omni":
			disk(0,0,5.5,col)
			for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				shape([d*20,d*10+d.orthogonal()*8,d*10-d.orthogonal()*8],col)
		"gust":
			for row in [[-9,8],[0,15],[9,5]]: stroke([Vector2(-18,row[0]),Vector2(row[1],row[0])],col,4)
			draw_arc(Vector2(8,-14),5,-PI*.9,PI*.5,14,col,4,true)
			draw_arc(Vector2(5,14),5,-PI*.5,PI*.9,14,col,4,true)
		"whistle":
			disk(5,5,12,col)
			box(-19,-7,26,10,col,2)
			stroke([Vector2(6,-13),Vector2(8,-19)],col,4)
			stroke([Vector2(14,-11),Vector2(18,-16)],col,4)
		"pass":
			# Straight on between two others.
			for side in [-14,14]: disk(0,side,5.5,col)
			stroke([Vector2(-18,0),Vector2(9,0)],col,5)
			shape([Vector2(7,-8),Vector2(19,0),Vector2(7,8)],col)
		"map":
			# Folded in three, with a trail to an X cut out of it.
			for i in 3:
				var left=-23+16*i
				var lean=5 if i%2 else -5
				shape([Vector2(left,-15-lean*.5),Vector2(left+14,-15+lean*.5),Vector2(left+14,15+lean*.5),Vector2(left,15-lean*.5)],col)
			for dash in [[Vector2(-18,9),Vector2(-13,5)],[Vector2(-4,4),Vector2(3,6)]]: stroke(dash,MILK,3.5)
			for way in [-1,1]: stroke([Vector2(11.5,-3-4*way),Vector2(19.5,-3+4*way)],MILK,3.5)
		"flag":
			stroke([Vector2(-12,-18),Vector2(-12,18)],col,4.5)
			shape([Vector2(-10,-18),Vector2(17,-14),Vector2(9,-6),Vector2(17,3),Vector2(-10,3)],col)
		"moon":
			var rim=[]
			for i in 17: rim.append(Vector2.RIGHT.rotated(PI*.28+i*PI*1.44/16)*17)
			for i in range(16,-1,-1):
				var t=i/16.0
				rim.append(rim[i]*lerpf(1.0,.30,sin(t*PI))+Vector2(9*sin(t*PI),0))
			shape(rim,col)
		"cloak":
			# A hood with nobody to be seen in it.
			shape([Vector2(-17,18),Vector2(-14,-5),Vector2(-9,-15),Vector2(0,-19),Vector2(0,-9),Vector2(-7,-3),Vector2(-7,5),Vector2(0,12),Vector2(0,18)],col)
			shape([Vector2(17,18),Vector2(14,-5),Vector2(9,-15),Vector2(0,-19),Vector2(0,-9),Vector2(7,-3),Vector2(7,5),Vector2(0,12),Vector2(0,18)],col)
		"music":
			for end in [Vector2(-10,12),Vector2(11,8)]:
				disk(end.x,end.y,6.5,col)
				stroke([end+Vector2(4.5,0),end+Vector2(4.5,-24)],col,4)
			shape([Vector2(-7.5,-15),Vector2(17.5,-19),Vector2(17.5,-10),Vector2(-7.5,-6)],col)
		"tower":
			shape([Vector2(-10,-6),Vector2(10,-6),Vector2(13,18),Vector2(-13,18)],col)
			box(-15,-12,30,8,col)
			for i in 3: box(-15+i*11.5,-19,7,8,col)
		"swap":
			for i in [-1,1]:
				stroke([Vector2(-15*i,-7*i),Vector2(6*i,-7*i)],col,5)
				shape([Vector2(5*i,-16*i),Vector2(18*i,-7*i),Vector2(5*i,2*i)],col)
		"miss","close":
			for d in [-1,1]:
				stroke([Vector2(-12,d*12),Vector2(12,-d*12)],col,4.5)
		"0":
			shape([Vector2(-16,5),Vector2(-11,-10),Vector2(-6,-3),Vector2(1,-22),Vector2(9,-9),Vector2(14,-12),Vector2(16,6),Vector2(10,15),Vector2(0,19),Vector2(-10,15)],col)
			shape([Vector2(-6,10),Vector2(1,-3),Vector2(7,10),Vector2(1,16)],SUN)
		"1":
			disk(0,5,14,col)
			shape([Vector2(-13,0),Vector2(0,-21),Vector2(13,0)],col)
			disk(-5,7,3,MILK)
		"2":
			shape([Vector2(-1,-20),Vector2(14,-20),Vector2(4,-4),Vector2(15,-4),Vector2(-10,22),Vector2(-4,4),Vector2(-15,4)],col)
		"3":
			shape([Vector2(0,-20),Vector2(15,0),Vector2(0,20),Vector2(-15,0)],col)
			shape([Vector2(0,-10),Vector2(7,0),Vector2(0,10),Vector2(-7,0)],Color.WHITE)
	draw_set_transform(Vector2.ZERO)

static var portraits={}

func avatar(k,e,x,y,s=1.0,foe=false):
	var index=k+(6 if foe else 0)
	if not portraits.has(index):
		portraits[index]=load("res://art/portraits/%d.png"%index)
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*s)
	box(-54,-54,108,108,ELEMENT[e].lightened(.55),24)
	var size=portraits[index].get_size()*.5
	var region=Rect2(Vector2(e%2,e>>1)*size,size)
	draw_texture_rect_region(portraits[index],Rect2(-49,-48,98,99),region)
	box(-36,48,72,6,ELEMENT[e],3)
	draw_set_transform(Vector2.ZERO)

# A button: held, it sinks onto its shadow, its corners round off and its color shifts.
# `k` is how far it's held, from 0 to 1. Returns where it's drawn.
func held_box(r,fill,radius,shadow,k):
	var inset=r.size*.03*k
	var drawn=Rect2(r.position+inset+Vector2(0,4*k),r.size-inset*2)
	if shadow: box(drawn.position.x,r.position.y+6,drawn.size.x,drawn.size.y-4*k,Color(INK,.5),radius+16*k)
	var held=fill.darkened(.14) if fill.get_luminance()>.62 else fill.lightened(.16)
	box(drawn.position.x,drawn.position.y,drawn.size.x,drawn.size.y,fill.lerp(held,k),radius+16*k)
	return drawn

# A Rogue skill's icon: round for one a hero learned, six-sided for the one they started
# with, square for the whole party's.
const Skills=preload("res://scripts/rogue/skills.gd")
func skill_badge(id,x,y,r,count=1):
	var skill=Skills.find(id)
	if Skills.PARTY.has(id): box(x-r,y-r,r*2,r*2,skill[2],r*.45)
	elif Skills.UNIQUE.has(id): hexagon(x,y,r*1.14,skill[2])
	else: disk(x,y,r,skill[2])
	var glyphs=skill[1].split(":")
	if glyphs.size()<2: icon(glyphs[0],x,y,r/30.0,MILK)
	else:
		icon(glyphs[0],x-r*.17,y-r*.13,r/35.0,MILK)
		disk(x+r*.48,y+r*.46,r*.40,skill[2])
		icon(glyphs[1],x+r*.48,y+r*.46,r/62.0,SUN)
	if count>1:
		disk(x+r*.8,y+r*.7,r*.56,INK)
		text_at(count,x+r*.8,y+r*.7-1,roundi(r*.82),MILK)

# A six-sided tile with softened corners, point up.
func hexagon(x,y,r,col):
	var rim=[]
	for i in 7: rim.append(Vector2(x,y)+Vector2.UP.rotated(i*TAU/6)*r*.84)
	shape(rim.slice(0,6),col)
	stroke(rim,col,r*.32)

# What shows that a skill is at work, for those that come and go.
const WORKING={"cocky":["cocky"],"balanced":["mending","wrath"],"entrench":["entrench"],"killstreak":["streak"],"hermit":["hermit"],"hot_streak":["hot_streak"]}

# The skills a unit has, in one row that closes up to fit, ringed while they're at work.
# Returns where it ends.
func skill_row(u,x,y,r,width):
	var counts=Skills.tally(u.get("boons",[])+u.get("skills",[]))
	var gap=minf(r*2.45,width/maxf(1,counts.size()))
	for id in counts:
		if WORKING.get(id,[]).any(func(each): return u.get("status",{}).has(each)):
			if Skills.UNIQUE.has(id): hexagon(x+r,y,r*1.14+4,SUN)
			else: disk(x+r,y,r+4,SUN)
		skill_badge(id,x+r,y,r,counts[id])
		x+=gap
	return x

# Text broken into lines that fit.
func wrapped(text,width,size):
	var lines=[""]
	for word in text.split(" "):
		var longer=word if lines.back()=="" else lines.back()+" "+word
		if font.get_string_size(longer,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x<=width or lines.back()=="": lines[-1]=longer
		else: lines.append(word)
	return lines
