extends RefCounted

# Wind rushing back past a rider: each streak is a line in the world, parallel to
# the way they ride. Every time one starts over it takes a new place around the
# rider, from the grass to well overhead, so they never stream from one spot.
const COUNT=38
# From this far ahead of the rider to just behind them, in world units.
const FROM=-24.0
const TO=3.5
const LOWEST=.25
const HIGHEST=9.5

static func noise(a,b):
	return fposmod(sin(a*12.9898+b*78.233)*43758.5453,1.0)

# Where a streak runs, across from the rider and above the ground. Low ones keep
# `clear` of the road, and higher ones may close in over the rider's head.
static func place(i,cycle,clear):
	# Stepping through the heights, not just rolling them, spreads each moment's
	# streaks evenly.
	var up=fposmod(i*.618+noise(i,cycle)*.35+cycle*.381,1.0)
	var y=lerpf(LOWEST,HIGHEST,pow(up,1.25))
	var near=lerpf(clear,1.2,smoothstep(.45,1.0,up))
	var side=-1.0 if (i+int(cycle))%2 else 1.0
	return Vector2(side*(near+noise(i,cycle+7.0)*4.2),y)

# `time` is how long the wind has blown, in seconds at the usual speed, and
# `land` gives the ground's height this far ahead.
static func draw(arcade,view,time,strength,clear,center=0.0,land=Callable()):
	for i in COUNT:
		var run=time*(1.1+.17*(i%3))+i*.391
		var cycle=floorf(run)
		var phase=run-cycle
		var at=place(i,cycle,clear)
		var near_z=lerpf(FROM,TO,phase)
		var far_z=near_z-(1.6+3.2*phase)
		var near=Vector3(center+at.x,at.y,near_z)
		var far=Vector3(center+at.x,at.y,far_z)
		if land.is_valid():
			near.y+=land.call(-near_z)
			far.y+=land.call(-far_z)
		var a=view.project(near)
		var b=view.project(far)
		var across=(a-b).normalized().orthogonal()*.075*view.pixels(view.depth(near))
		if across.length_squared()<.01: continue
		arcade.shape([a-across,a+across,b],Color(arcade.fx.WHITE,sin(phase*PI)*strength))
