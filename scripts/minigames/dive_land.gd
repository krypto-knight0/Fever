extends RefCounted

# The shape of the land under the spiral dive: a river joining its lakes, forests
# that thicken toward the mountains, and ranges curving around the horizon. Both
# the scene's planting and the painted ground (tools/bake_land.gd) read this, so
# trees keep to the shore and the forest floor lies under the forest.
const MAP_REACH=1200.0
# A river's width grows as it leaves the clearing, where it would crowd the flier.
const RIVER=[Vector2(-1300,-760),Vector2(-800,-460),Vector2(-560,-500),Vector2(-340,-300),Vector2(-205,-225),Vector2(-120,-150),Vector2(-74,-62),Vector2(-66,22),Vector2(-98,92),Vector2(-72,172),Vector2(22,238),Vector2(150,262),Vector2(262,340),Vector2(480,362),Vector2(760,560),Vector2(1300,680)]
# x, y, across, along, in world units.
const LAKES=[Vector4(-148,-178,58,44),Vector4(172,278,52,38),Vector4(214,-84,40,31),Vector4(-336,212,74,56),Vector4(430,-336,96,70),Vector4(44,-128,17,13),Vector4(-610,-505,110,70)]
# Center angle, half span, distance and height share of each mountain range.
const RANGES=[Vector4(-1.45,1.25,620,1.0),Vector4(1.7,.85,700,.74)]
var noise=FastNoiseLite.new()
var folds=FastNoiseLite.new()
var river_curve=PackedVector2Array()
var painted=null

func _init():
	noise.seed=31
	noise.frequency=.0052
	noise.fractal_octaves=3
	folds.seed=7
	folds.frequency=.014
	folds.fractal_octaves=2
	var curve=Curve2D.new()
	for i in RIVER.size():
		var before=RIVER[maxi(i-1,0)]
		var after=RIVER[mini(i+1,RIVER.size()-1)]
		curve.add_point(RIVER[i],(before-after)*.2,(after-before)*.2)
	curve.bake_interval=26.0
	river_curve=curve.get_baked_points()

# Distance to the nearest shore, negative in the water.
func water_distance(at):
	var nearest=INF
	for i in river_curve.size()-1:
		var a=river_curve[i]
		var b=river_curve[i+1]
		var across=(at-a).dot(b-a)/(b-a).length_squared()
		var closest=a.lerp(b,clampf(across,0.0,1.0))
		var width=lerpf(3.2,10.0,smoothstep(70.0,420.0,closest.length()))
		nearest=minf(nearest,at.distance_to(closest)-width)
	# The wobble keeps a lake from reading as a stretched circle.
	var edge=folds.get_noise_2dv(at)*16.0
	for lake in LAKES:
		var offset=(at-Vector2(lake.x,lake.y))/Vector2(lake.z,lake.w)
		var size=minf(lake.z,lake.w)
		nearest=smooth_min(nearest,(offset.length()-1.0)*size+edge*minf(1.0,size/40.0),14.0)
	return nearest

static func smooth_min(a,b,blend):
	var h=clampf(.5+.5*(b-a)/blend,0.0,1.0)
	return lerpf(b,a,h)-blend*h*(1.0-h)

# How strongly forest covers a point, from 0 to 1. It gathers in broad patches
# and thickens toward the ranges, so trees run up into the foothills.
func forest_amount(at):
	var reach=at.length()
	var patch=noise.get_noise_2dv(at)+.09+.24*smoothstep(170.0,520.0,reach)*range_share(at)
	var amount=smoothstep(.0,.1,patch)
	# Small copses dot the open fields between the big forests.
	amount=maxf(amount,smoothstep(.3,.36,folds.get_noise_2dv(at)))
	amount*=smoothstep(26.0,44.0,reach)
	amount*=smoothstep(5.0,18.0,water_distance(at))
	return amount

# How near a point lies to a mountain range, from 0 to 1.
func range_share(at):
	var share=0.0
	for ridge in RANGES:
		var off=absf(wrapf(at.angle()-ridge.x,-PI,PI))
		share=maxf(share,(1.0-smoothstep(ridge.y*.7,ridge.y*1.3,off)))
	return share

# Shore distance and forest amount, read from the baked map. It's far quicker than
# measuring, and the ground it paints is the ground the trees then stand on.
func sample(at):
	if painted==null: painted=preload("res://art/sky/dive_land.png").get_image()
	var size=painted.get_size()
	var pixel=(at/(MAP_REACH*2.0)+Vector2(.5,.5))*Vector2(size)
	var c=painted.get_pixelv(Vector2i(pixel).clamp(Vector2i.ZERO,size-Vector2i.ONE))
	return Vector2((c.r-.5)*96.0,c.g)
