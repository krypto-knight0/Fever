extends RefCounted

# Effects run on their own clock, including the last fraction of a second while
# the result is shown. They never consume the minigame's random sequence.
const WHITE=Color("fffce4")
const GOLD=Color("ffcf59")
const MINT=Color("63ffd1")
const RED=Color("ff655e")
var rng=RandomNumberGenerator.new()
var particles=[]
var waves=[]
var cuts=[]
var history=[]
var drops={}
var pop=0.0
var promoted=0.0
var action=0.0
var hit_flash=0.0
var impact=0.0
var clock=0.0
var beats=[]
var ripples=[]

func reset():
	particles.clear()
	waves.clear()
	cuts.clear()
	history.clear()
	drops.clear()
	beats.clear()
	ripples.clear()
	pop=0
	promoted=0
	action=0
	impact=0
	hit_flash=0
	clock=0

func wave(p,c,radius=102.0,time=.32,width=8.0,initial=5.0):
	waves.append([p,c,radius,time,width,initial,0.0])

func burst(p,c,count=12,energy=1.0,kind="shard",drift=Vector2.ZERO):
	for i in count:
		if particles.size()>=155:
			break
		var dir=Vector2.RIGHT.rotated((i+rng.randf()*.65)*TAU/count)
		var speed=rng.randf_range(185,510)*energy
		var life=rng.randf_range(.25,.46)
		var color=c if i%3 or count==1 else WHITE
		var size=rng.randf_range(6,14)
		var gravity=570
		if kind=="dust":
			life*=.73
			gravity=-100
			size*=1.3
		if kind=="heart":
			gravity=-190
			size*=1.23
		particles.append([p+dir*9,dir*speed+drift,color,life,size,kind,gravity,0.0])

func slash(p,dir,c):
	cuts.append([p,dir.normalized(),c,0.0])
	burst(p,c,13,1.12)
	wave(p,WHITE,83,.21,6)

func obstacle_hit(p):
	hit_flash=.15
	fail(p)

func fail(p):
	burst(p,RED,12,.84)
	wave(p,RED,113,.25,10)

# A pulse through the indoor games' tile backdrop.
func ripple(p):
	ripples.push_front(Vector3(p.x,p.y,clock))
	if ripples.size()>3: ripples.pop_back()

func ding():
	promoted=.39

func tick(dt):
	clock+=dt
	hit_flash=maxf(0.0,hit_flash-dt)
	for a in particles:
		a[7]+=dt
		a[0]+=dt*a[1]
		a[1].y+=a[6]*dt
	for w in waves: w[6]+=dt
	for s in cuts: s[3]+=dt
	for pt in history: pt[1]+=dt
	particles=particles.filter(func(a):return a[7]<a[3])
	waves=waves.filter(func(w):return w[6]<w[3])
	cuts=cuts.filter(func(s):return s[3]<.22)
	history=history.filter(func(pt):return pt[1]<.34)
	for i in drops.keys():
		drops[i][1]+=dt
		if drops[i][1]>.24: drops.erase(i)
	pop=maxf(0,pop-dt)
	promoted=maxf(0,promoted-dt)
	action=maxf(0,action-dt)
	impact=maxf(0,impact-dt)

func fall_offset(i):
	if not drops.has(i):
		return 0.0
	var u=drops[i][1]/.24
	var distance=drops[i][0]
	return -minf(90,32+distance*17)*pow(1-u,3)+sin(PI*u)*8

func draw(g):
	for w in waves:
		var u=w[6]/w[3]
		var r=lerpf(w[5],w[2],1.0-pow(1.0-u,2))
		g.draw_arc(w[0],r,0,TAU,52,Color(w[1],(1.0-u)*.95),1+w[4]*(1-u),true)
	for cut in cuts:
		var u=cut[3]/.22
		var p=cut[0]
		var dir=cut[1]
		var side=dir.orthogonal()
		for d in [-1,1]:
			var base=p+side*d*(10+u*53)+Vector2(0,16*u*u)
			var rad=(1-u)*44
			g.shape([base-dir*rad,base+dir*rad,base+side*d*rad],Color(cut[2],1-u))
			g.shape([base-dir*rad,base,base+side*d*rad],Color(WHITE,.52*(1-u)))
		var h=side*(1-u)*11
		var length=dir*(100+u*61)
		g.shape([p-length,p+h,p+length,p-h],Color(WHITE,1-u*u))
	for a in particles:
		var p=a[0]
		var u=a[7]/a[3]
		var c=Color(a[2],minf(1.0,2.1*(1-u)))
		var size=a[4]*(1-u*.73)
		match a[5]:
			"dust":
				g.draw_circle(p,size*(.75+u),Color(c,c.a*.5))
			"heart":
				g.draw_circle(p+Vector2(-.36,-.28)*size,size*.49,c)
				g.draw_circle(p+Vector2(.36,-.28)*size,size*.49,c)
				g.shape([p+Vector2(-.81,-.1)*size,p+Vector2(.81,-.1)*size,p+Vector2(0,.92)*size],c)
			_:
				var axis=a[1].normalized()*size
				var cross_axis=axis.orthogonal()*.42
				g.shape([p+axis,p+cross_axis,p-axis*1.35,p-cross_axis],c)
