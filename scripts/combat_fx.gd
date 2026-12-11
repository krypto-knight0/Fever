extends RefCounted

# Coordinates match the projected 100 px map tiles. The strike tween drives all
# three phases so even the accelerated rules tests land on the correct frame.
const EDGE=[Color("ff502b"),Color("1a86ff"),Color("17c878"),Color("b4a4d1")]
const CORE=[Color("ffde63"),Color("9af6ff"),Color("deff70"),Color("f7f3ff")]
const WHITE=Color("fffde2")
var a:Vector2
var b:Vector2
var k:int
var e:int
var critical:bool
var miss:bool
var phase=0.0

func _init(source,dest,unit,grade,strike_class=-1):
	a=source-Vector2(0,12)
	b=dest-Vector2(0,12)
	k=unit.k if strike_class<0 else strike_class
	e=unit.e
	critical=grade==3
	miss=grade==0

func streak(c,pts,width,alpha=1.0):
	c.draw_polyline(PackedVector2Array(pts),Color(EDGE[e],alpha*.47),width*2.1,true)
	c.draw_polyline(PackedVector2Array(pts),Color(CORE[e],alpha),width,true)
	c.draw_polyline(PackedVector2Array(pts),Color(WHITE,alpha),width*.38,true)

func spark(c,p,r,col):
	if r<.8: return
	var pts=[]
	for j in 8:
		pts.append(p+Vector2.RIGHT.rotated(j*PI/4)*r*(1.0 if j%2==0 else .3))
	c.shape(pts,col)

func sigil(c,p,r,turn,alpha):
	c.draw_arc(p,r,0,TAU,40,Color(EDGE[e],alpha),7,true)
	c.draw_arc(p,r*.78,0,TAU,40,Color(CORE[e],alpha),3,true)
	for i in 6:
		var dir=Vector2.RIGHT.rotated(i*PI/3+turn)
		c.shape([p+dir*(r+8),p+dir*r+dir.orthogonal()*5,p+dir*(r-8),p+dir*r-dir.orthogonal()*5],Color(WHITE,alpha))

# The light the strike throws around itself, for glow_layer.gd.
func glow(layer):
	if phase<1.0:
		layer.halo(a,70+40*phase,EDGE[e],.5*phase)
		return
	if phase<2.0:
		var t=phase-1.0
		var at=a.lerp(b+a.direction_to(b).orthogonal()*42 if miss else b,t)
		if k==2: at.y-=sin(PI*t)*46
		if k==3: at.y-=sin(PI*t)*23
		layer.halo(at,105,EDGE[e],.75)
		layer.halo(at,46,CORE[e],.6)
		return
	if miss or phase<=2.001: return
	var fade=1.0-clampf(phase-2,0,1)
	var reach=(1.0-pow(fade,3))*(93 if critical else 69)
	layer.halo(b,70+reach*(2.1 if critical else 1.6),EDGE[e],(.95 if critical else .75)*fade)
	layer.halo(b,40+reach,CORE[e],.8*fade*fade)

func draw(c):
	var dir=a.direction_to(b)
	var side=dir.orthogonal()
	if phase<1.0:
		var t=phase
		if k>=4:
			sigil(c,a,14+t*33,t*1.6,t)
		for i in 5:
			var p=a+dir*18+Vector2.RIGHT.rotated(i*TAU/5+t)*(46-34*t)
			spark(c,p,10*t,CORE[e])
		return
	if phase<2.0:
		var t=phase-1.0
		var end=b+side*42 if miss else b
		var p=a.lerp(end,t)
		match k:
			0:
				var swing=[]
				for i in 12:
					var angle=-1.52*(1.0-t+i*.04)
					swing.append(a+a.direction_to(end).rotated(angle)*a.distance_to(end))
				streak(c,swing,10)
			1:
				for d in [-1,0,1]:
					var track=p+side*d*19
					streak(c,[track-dir*58,track+dir*13],7 if not d else 3)
			2:
				p.y-=sin(PI*t)*46
				for d in [-1,1]:
					var wing=p+side*d*11
					streak(c,[wing-dir*58+side*d*27,wing-dir*25+side*d*22,wing],6)
			3:
				p.y-=sin(PI*t)*23
				streak(c,[p-dir*52,p],5)
				c.shape([p+dir*13,p-dir*7+side*10,p-dir*7-side*10],WHITE)
			4:
				sigil(c,a,46,t*2,.9-t*.7)
				streak(c,[p-dir*54,p],13)
				c.draw_circle(p,26,Color(EDGE[e],.48))
				c.draw_circle(p,17,CORE[e])
				c.draw_circle(p,10,WHITE)
			5:
				for j in [-1,1]:
					var mote=p+side*j*sin(t*TAU)*21
					spark(c,mote,18,CORE[e])
					spark(c,mote,10,WHITE)
		return
	var age=clampf(phase-2,0,1)
	var fade=1.0-age
	if fade<.035 or age<=.001: return
	if miss:
		for j in [-1,1]:
			var p=b+side*(38+j*9)+dir*54*age
			c.draw_line(p-dir*36,p,Color(WHITE,fade),4,true)
		return
	var r=(1.0-pow(fade,3))*(93 if critical else 69)
	c.draw_circle(b,r*.83,Color(EDGE[e],.34*fade))
	c.draw_arc(b,r,0,TAU,48,Color(CORE[e],fade),8*fade+.5,true)
	if k==5:
		for i in 5:
			var pt=b+Vector2.RIGHT.rotated(i*TAU/5)*r*.71-Vector2(0,38*age)
			for axis in [Vector2.UP,Vector2.RIGHT]:
				c.draw_line(pt-axis*11,pt+axis*11,Color(WHITE,fade),7,true)
	elif k==4:
		sigil(c,b,12+r*.7,age*PI,fade)
	elif k==0 or k==2:
		var slash=dir.rotated(.79 if k==0 else -.65)
		streak(c,[b-slash*r,b+slash*r],11*fade+.5,fade)
	if critical:
		for i in 8:
			spark(c,b+Vector2.RIGHT.rotated(i*PI/4+.32)*r*1.14,18*fade,Color(c.SUN,fade))
	match e:
		0:
			for i in 9:
				var v=Vector2.RIGHT.rotated(i*TAU/9)
				var p=b+v*r*.65-Vector2(0,age*38)
				var tail=p+v*26*fade-Vector2(0,(26+i%3*12)*fade)
				var width=p.direction_to(tail).orthogonal()*14*fade
				c.shape([p-width,tail,p+width],Color(EDGE[e],fade*.85))
				c.draw_circle(p,9*fade,Color(CORE[e],fade))
		1:
			for i in 10:
				var v=Vector2.RIGHT.rotated(i*TAU/10+age*.5)
				var p=b+v*r*(1+i%3*.14)+Vector2(0,60*age*age-34*age)
				c.draw_circle(p,12*fade,Color(EDGE[e],fade))
				c.draw_circle(p-v*3,8*fade,Color(CORE[e],fade))
				c.draw_circle(p-Vector2(2,3),4*fade,Color(WHITE,fade))
		2:
			for i in 3:
				var v=Vector2.UP.rotated(i*TAU/3+.1)
				var bolt=[b]
				for j in range(1,6):
					bolt.append(b+v*j*(28 if i==0 else 16)+v.orthogonal()*sin(i*17+j*29+floor(age*10))*16)
				streak(c,bolt,7*fade+.5,fade)
	spark(c,b,52*fade*fade,Color(WHITE,fade))
