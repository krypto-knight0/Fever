extends RefCounted

# One blade of light along a finger: widest at the finger, tapering to a point
# behind, in a glow of the element's color around a white-hot edge. A trail is a list
# of [point, time left], oldest first.
const WIDTH=30.0
const LIFE=.16
const LAYERS=[[2.4,.26,0.0],[1.4,.9,.18],[.48,1.0,1.0]]

static func age(trail,dt):
	for a in trail: a[1]-=dt
	while not trail.is_empty() and trail[0][1]<=0: trail.pop_front()

static func glow(layer,trail,tint):
	for i in trail.size():
		var along=(i+1.0)/trail.size()
		layer.halo(trail[i][0],WIDTH*(1.2+1.6*along),tint,.34*along*trail[i][1]/LIFE)

static func draw(arcade,trail,tint,boost):
	var n=trail.size()
	if n<2: return
	var points=[]
	var widths=[]
	for i in n:
		var along=float(i)/(n-1)
		points.append(trail[i][0])
		widths.append(WIDTH*boost*(trail[i][1]/LIFE)*(.15+.85*along))
	for layer in LAYERS:
		var color=Color(tint.lerp(arcade.MILK,layer[2]),layer[1])
		for i in range(1,n):
			var a=points[i-1]
			var b=points[i]
			if a.distance_squared_to(b)<.25: continue
			var side=(b-a).orthogonal().normalized()
			var wa=widths[i-1]*layer[0]*.5
			var wb=widths[i]*layer[0]*.5
			arcade.shape([a+side*wa,b+side*wb,b-side*wb,a-side*wa],color)
			# Opaque layers round off their joints; the soft glow would double up.
			if layer[1]>=.9: arcade.disk(b.x,b.y,wb,color)
	var head=points[-1]
	arcade.disk(head.x,head.y,widths[-1]*.9,Color(arcade.MILK,.35*boost))
