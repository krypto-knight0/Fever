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
		"heal":
			box(-6,-18,12,36,col,2)
			box(-18,-6,36,12,col,2)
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
