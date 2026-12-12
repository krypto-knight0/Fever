extends "res://scripts/minigames/archery_scene.gd"

# Over the healer's shoulder across a battlefield meadow: a dirt road with barrels
# rolling down it, a strip of grass, then a river carrying logs, rafts and a raft of
# barrels that sinks now and then. A barricade of stakes lines the far bank, with a gap
# marked by a heart in each of its openings, and the wounded comrade lies just past it.
const Game=preload("res://scripts/minigames/crossing.gd")
const HERO_SIZE=.55
const BARREL_SIZE=Vector3(.8,.95,.8)
# The hearts over the gaps: shields of light, as in the infantry games, in a heart's shape.
const RUNE=preload("res://scripts/shaders/rune_shield.gdshader")
const HEART_COLORS=[Color("fff1f5"),Color("ff5a8c"),Color("7d1038")]
const HEART_SIZE=.52
# Stones in each road lane that the barrels jolt over: how far apart along the lane.
const BUMP_SPACING=3.6
# How far a float sinks under the healer's weight, how far it leans toward the end
# they stand at, and how springy it is.
const DIP=.1
const TILT=.13
const DIP_SPRING=170.0
const DIP_DAMPING=9.0
# Each float's half length and half width, for its foam and its lean.
const SPAN={"log":Vector2(1.3,.3),"raft":Vector2(.95,.55),"floater":Vector2(1.2,.42)}
const BARREL_GAP=.8
# The water's surface, for the marks on it.
const SURFACE=.05
const MARKS=120
var road=MeshInstance3D.new()
# The meadow's own patches of grass, and those left bare by the road, river or bank.
var blades
var patches=[]
var patch_bare=[]
var river=MeshInstance3D.new()
var road_material=ShaderMaterial.new()
var river_material=ShaderMaterial.new()
var mud=StandardMaterial3D.new()
var hearts=[]
var strips=[]
# Darkens the barrel raft as it's about to sink.
var warning_shade=StandardMaterial3D.new()
# Springs: [how far, how fast], for each float's dip and lean and each lashed barrel's dip.
var springs={}
var last_clock=-1.0
# Rings spreading on the water: x, z, when, how long, how wide, how strong.
var ripples=[]
var marks=MultiMeshInstance3D.new()
var foam_material=ShaderMaterial.new()

func _init():
	sky_color=Color("b7e2ef")
	sky_top=Color("4f9fdc")
	mist_color=Color("cfe9ee")
	far_target=24.0
	grass_reach=46.0

func build():
	super()
	road_material.shader=preload("res://scripts/shaders/crossing_road.gdshader")
	road_material.set_shader_parameter("lanes",float(Game.ROAD.size()))
	road_material.set_shader_parameter("middle_z",band_middle(Game.ROAD))
	river_material.shader=preload("res://scripts/shaders/crossing_river.gdshader")
	mud.albedo_color=Color("6b5136")
	mud.roughness=.9
	lay_strip(road,road_material,Game.ROAD,.03)
	lay_strip(river,river_material,Game.RIVER,.04)
	# Muddy banks along both sides of the river.
	for side in [-1,1]:
		var bank=MeshInstance3D.new()
		var plane=PlaneMesh.new()
		plane.size=Vector2(90,.34)
		bank.mesh=plane
		bank.material_override=mud
		bank.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bank.position=Vector3(0,.035,band_middle(Game.RIVER)+side*(Game.RIVER.size()*Game.ROW*.5+.12))
		add_child(bank)
	warning_shade.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	warning_shade.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	warning_shade.albedo_color=Color(.07,.05,.04,0)
	# Ripples and foam on the water, all in one batch.
	var sheet=PlaneMesh.new()
	sheet.size=Vector2.ONE
	foam_material.shader=preload("res://scripts/shaders/crossing_foam.gdshader")
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=sheet
	batch.instance_count=MARKS
	batch.visible_instance_count=0
	marks.multimesh=batch
	marks.material_override=foam_material
	marks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks.custom_aabb=AABB(Vector3(-40,-1,-40),Vector3(80,2,60))
	add_child(marks)
	var heart_mesh=QuadMesh.new()
	heart_mesh.size=Vector2.ONE*2.0*1.6*HEART_SIZE
	heart_mesh.subdivide_width=9
	heart_mesh.subdivide_depth=9
	for c in Game.SLOTS:
		var node=MeshInstance3D.new()
		node.mesh=heart_mesh
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var look=ShaderMaterial.new()
		look.shader=RUNE
		look.set_shader_parameter("shape",1)
		look.set_shader_parameter("hot",HEART_COLORS[0])
		look.set_shader_parameter("tint",HEART_COLORS[1])
		look.set_shader_parameter("dark",HEART_COLORS[2])
		look.set_shader_parameter("element",3)
		look.set_shader_parameter("marked",false)
		look.set_shader_parameter("ring",0.0)
		look.set_shader_parameter("keep",Vector2.ZERO)
		look.set_shader_parameter("fade",1.0)
		node.material_override=look
		add_child(node)
		hearts.append(node)

# A flat band across the whole field, over these rows.
func lay_strip(node,material,rows,height):
	var plane=PlaneMesh.new()
	plane.size=Vector2(90,rows.size()*Game.ROW)
	node.mesh=plane
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=Vector3(0,height,band_middle(rows))
	add_child(node)

static func band_middle(rows):
	return (Game.row_z(rows[0])+Game.row_z(rows.back()))*.5

# Whether a spot down the field is on the road or in the river, give or take `margin`.
static func in_crossing(z,margin=0.0):
	for rows in [Game.ROAD,Game.RIVER]:
		var near=Game.row_z(rows[0])+Game.ROW*.5
		var far=Game.row_z(rows.back())-Game.ROW*.5
		if z<near+margin and z>far-margin: return true
	return false

# --- The land, planted once -----------------------------------------------------------

func plant_land():
	super()
	plant_battlefield()
	plant_roadside()
	finish_scenery()
	# Thick grass where the healer starts, from under the eye up to the road's ragged edge,
	# and on the strip between road and river, which the meadow's own patches, too big to
	# fit, leave bare.
	var near_edge=Game.row_z(Game.ROAD[0])+Game.ROW*.5
	var far_edge=Game.row_z(Game.ROAD.back())-Game.ROW*.5
	plant_strip(near_edge-.6,3.9,8.0,5200,func(at): return at.z>near_edge-verge_reach(at.x,1.0)+.04)
	plant_strip(Game.row_z(Game.SAFE)-Game.ROW*.5+.27,far_edge+.6,9.5,2400,func(at): return at.z<far_edge+verge_reach(at.x,-1.0)-.04)
	# The far bank, past the barricade: short grass round the worn path and the comrade's
	# clearing, where the meadow's tall patches are kept off so the comrade still shows.
	var shore=Game.row_z(Game.RIVER.back())-Game.ROW*.5
	plant_strip(Game.row_z(Game.COMRADE_ROW)-3.4,shore-.22,9.0,5000,func(at): return not on_far_dirt(at,.18))

# Whether a point past the barricade is on the worn path or the comrade's clearing, as the
# range ground shader draws them for this scene (path_end at the bank, target the comrade).
static func on_far_dirt(at,margin=0.0):
	var target=Vector3(0,0,Game.row_z(Game.COMRADE_ROW)-.2)
	var clearing=2.4
	var bank=Game.row_z(Game.BANK)-.3
	var path_x=.22*sin(at.z*.23+1.3)*smoothstep(-.5,-6.0,at.z)+.12*sin(at.z*.61)
	if at.z<=bank and at.z>=target.z-clearing*.6 and absf(at.x-path_x)<.9+margin: return true
	var ring=Vector2(at.x-target.x,(at.z-target.z)/.8).length()
	var edge=ring+.18*sin(atan2(at.z-target.z,at.x-target.x)*6.0)+.06*sin(at.x*3.1)
	return edge<clearing+.15+margin

# How far the meadow reaches in over the road's edge here, in world units: the same
# ragged line the road shader draws (crossing_road.gdshader). `side` is 1 for the near
# verge, -1 for the far one.
static func verge_reach(x,side):
	return (.2+.09*sin(x*1.9+side*2.0)+.05*sin(x*4.7+1.3+side*.7))*Game.ROW

# Blades scattered over a band across the field wherever `keep` allows, shorter than the
# meadow's so the healer's feet still show.
func plant_strip(far,near,half_width,count,keep):
	var rng=RandomNumberGenerator.new()
	rng.seed=int(far*100)
	var blades=StageGrass.batch(count)
	var i=0
	var tries=0
	while i<count and tries<count*4:
		tries+=1
		var at=Vector3(rng.randf_range(-half_width,half_width),0,rng.randf_range(far,near))
		if not keep.call(at): continue
		blades.set_instance_transform(i,Transform3D(StageGrass.size_blade(rng,.8,rng.randf_range(-StageGrass.YAW,StageGrass.YAW)),at))
		blades.set_instance_custom_data(i,StageGrass.tint(rng))
		i+=1
	# Any left over vanish rather than stand at the origin.
	for rest in range(i,count): blades.set_instance_transform(rest,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO))
	var node=MultiMeshInstance3D.new()
	node.multimesh=blades
	node.material_override=blade
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	strips.append(node)

# Rocks and tufts along both verges of the road, and the stones in each lane that jolt
# the barrels.
func plant_roadside():
	var rng=RandomNumberGenerator.new()
	rng.seed=41
	var stone=stage.kit.geometry("stone")
	for edge in [Game.row_z(Game.ROAD[0])+Game.ROW*.5,Game.row_z(Game.ROAD.back())-Game.ROW*.5]:
		var x=-11.0
		while x<11.0:
			var rock=rng.randf_range(.09,.2)
			var inward=-.12 if edge>-2.0 else .12
			add_scenery("stone",stone,null,true,Vector3(x,0,edge+inward*rng.randf_range(.3,1.4)),Vector3(rock,rock*.6,rock*.8),rng.randf()*TAU)
			x+=rng.randf_range(.9,2.4)
	for r in Game.ROAD:
		for bx in bumps_in(r):
			var size=rng.randf_range(.12,.16)
			add_scenery("stone",stone,null,true,Vector3(bx,0,Game.row_z(r)+rng.randf_range(-.12,.12)),Vector3(size*1.3,size*.7,size),rng.randf()*TAU)

# Where the stones lie along a road lane.
static func bumps_in(r):
	var found=[]
	var x=-10.0+fposmod(r*1.37,BUMP_SPACING)
	while x<10.0:
		found.append(x)
		x+=BUMP_SPACING
	return found

# How high a barrel rides here: up over a stone, then a smaller bounce or two after it.
static func bump_lift(r,px,speed):
	var lift=0.0
	for bx in bumps_in(r):
		var d=(px-bx)*signf(speed)
		if absf(d)<.45: lift=maxf(lift,.16*(1.0-pow(d/.45,2)))
		elif d>.45 and d<1.6: lift=maxf(lift,.07*absf(sin(PI*(d-.45)/.58))*(1.0-(d-.45)/1.15))
	return lift

# The meadow's knee-high grass, reaching wider the further off it is, so it covers the
# ground out to the woods and beyond the comrade.
func plant_grass():
	blades=StageGrass.patch()
	var z=-1.6
	while z>-grass_reach:
		var half=9.6+maxf(0.0,-z-6.0)*.6
		var x=-half
		while x<=half+.1:
			var node=MultiMeshInstance3D.new()
			node.multimesh=blades
			node.material_override=blade
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.extra_cull_margin=1.0
			node.position=Vector3(x,0,z)
			node.rotation.y=(x*3+z)*1.1
			node.scale=Vector3.ONE*(GRASS_STEP/2.5)
			add_child(node)
			patches.append(node)
			x+=GRASS_STEP
		z-=GRASS_STEP
	level_grass_with(blades,patches)
	clear_path()

func grass_end():
	return Vector3(0,0,-grass_reach)

func grass_thin_end():
	return null

# Woods along both sides, but never on the road or in the river.
func plant_groves(rng):
	var z=3.0
	while z>-far_target-16.0:
		if not in_crossing(z,1.6):
			for side in [-1,1]:
				var edge=6.0+1.4*sin(z*.21+side*1.7)+rng.randf_range(-.4,.8)
				for i in rng.randi_range(1,3):
					var back=pow(rng.randf(),1.6)*6.0+i*rng.randf_range(1.2,2.6)
					near_tree(rng,Vector3(side*(edge+back),0,z+rng.randf_range(-.5,.5)),rng.randf_range(1.6,2.2))
		z-=rng.randf_range(1.6,2.4)

# The barricade on the far bank, gaps and all, and the leavings of a battle beside the
# road and on the strip between.
func plant_battlefield():
	var rng=RandomNumberGenerator.new()
	rng.seed=29
	var stakes=stage.kit.geometry("stakes")
	var bank_z=Game.row_z(Game.BANK)
	for c in range(-6,13):
		if c in Game.SLOTS: continue
		var lean=rng.randf_range(-.08,.08)
		add_scenery("stakes",stakes,null,true,Vector3(Game.column_x(c),0,bank_z+rng.randf_range(-.08,.08)),Vector3(.56,.85,.7),lean)
	for side in [-1,1]:
		for r in [Game.START,Game.SAFE]:
			var z=Game.row_z(r)
			var at=Vector3(side*rng.randf_range(4.7,5.4),0,z+rng.randf_range(-.3,.3))
			add_scenery("crate",stage.kit.geometry("medieval/crate_A_big"),scenery_material,true,at,Vector3.ONE*.75,rng.randf()*TAU)
			add_scenery("barrel",stage.kit.geometry("medieval/barrel"),scenery_material,true,at+Vector3(side*.9,0,rng.randf_range(-.5,.5)),Vector3(.6,.7,.6),rng.randf()*TAU)
			add_scenery("stakes",stakes,null,true,Vector3(side*rng.randf_range(6.6,7.6),0,z),Vector3(.8,.9,.8),side*.4+rng.randf_range(-.2,.2))

# No grass on the road, in the river, or from the barricade back past the comrade, who
# would be lost in it.
func clear_path():
	patch_bare.resize(patches.size())
	for i in patches.size():
		var at=patches[i].position
		var past_bank=at.z<Game.row_z(Game.BANK)+GRASS_STEP*.6 and at.z>Game.row_z(Game.COMRADE_ROW)-2.6 and absf(at.x)<8.0
		patch_bare[i]=in_crossing(at.z,GRASS_STEP*.5) or past_bank

# --- Each round ---------------------------------------------------------------------------

func enter():
	super()
	for node in strips: Settings.thin_grass(node)
	# The meadow's worn trail only shows past the barricade, by the comrade.
	ground_material.set_shader_parameter("path_end",Game.row_z(Game.BANK)-.3)
	springs.clear()
	ripples.clear()
	last_clock=-1.0

# Endless play sets out the next field: the floats settle and the healer starts afresh.
func new_field():
	springs.clear()
	ripples.clear()
	stage.hero.play("Idle_B")

func actors_ready():
	stage.hero.play("Idle_B")
	# The comrade lies wounded until healed, and a Cavalier without their horse.
	stage.other.dismount()
	stage.other.play("Lie_Idle")

func render():
	river_material.set_shader_parameter("clock",arcade.fx.clock)
	foam_material.set_shader_parameter("clock",arcade.fx.clock)
	var show_grass=Settings.values.grass>0
	for i in patches.size(): patches[i].visible=show_grass and not patch_bare[i]
	super()

func place_scene():
	var clock=arcade.fx.clock
	var dt=clampf(clock-last_clock,0.0,1.0/20) if last_clock>=0 else 0.0
	last_clock=clock
	update_springs(dt)
	place_lanes()
	place_water()
	place_markers()
	place_hero()
	place_comrade()

func place_lanes():
	var t=arcade.t
	for r in Game.LANES:
		var lane=Game.LANES[r]
		var z=Game.row_z(r)
		for i in lane.at.size():
			var px=game.piece_x(r,i)
			var dip=spring(Vector3i(r,i,-1))
			var lean=spring(Vector3i(r,i,-2))
			match lane.kind:
				"barrel":
					# Lying on its side and rolling the way it goes, jolted by stones.
					var lift=bump_lift(r,px,lane.speed)
					var jolt=Basis(Vector3.FORWARD,-signf(lane.speed)*lift*.9)
					var roll=jolt*Basis(Vector3.BACK,-px/Game.BARREL_RADIUS)*Basis(Vector3.RIGHT,PI/2)
					stage.place("medieval/barrel",Vector3(px,Game.BARREL_RADIUS+lift,z),roll,BARREL_SIZE).material_overlay=null
					contact_shadow(Vector3(px,.03,z),.95*(1.0-lift),.95*(1.0-lift))
				"log":
					var bob=.03*sin(t*2.1+i*1.7)
					stage.place("log",Vector3(px,Game.TOPS.log-.3+bob-dip,z),Basis(Vector3.BACK,lean)*Basis(Vector3.RIGHT,.06*sin(t*1.7+i)),Vector3(lane.size,.6,.6))
				"raft":
					var bob=.025*sin(t*2.6+i*1.3)
					stage.place("raft",Vector3(px,Game.TOPS.raft-.1+bob-dip,z),Basis(Vector3.BACK,lean+.04*sin(t*1.9+i)),Vector3(lane.size,.2,1.1))
				"floater":
					place_floater(px,z,i)

# The float the healer stands on, by lane and piece, or an empty array.
func standing_on():
	if game.hop or game.hurting() or arcade.result>=0 or not game.row in Game.RIVER: return []
	var i=game.float_at(game.row,game.x)
	return [game.row,i] if i>=0 else []

# Where along a float the healer stands, from its middle.
func offset_on(under):
	return game.x-game.piece_x(under[0],under[1])

# Which of the lashed barrels bear the healer's weight.
func under_barrel(j,offset):
	return absf(offset-(j-1)*BARREL_GAP)<.62

# Springs for each float: it dips as the healer lands on it and leans toward the end they
# stand at, and bobs back level once they leave. Only the lashed barrels under their
# feet dip.
func update_springs(dt):
	var under=standing_on()
	for r in Game.RIVER:
		var kind=Game.LANES[r].kind
		for i in Game.LANES[r].at.size():
			var on=under==[r,i]
			var offset=offset_on(under) if on else 0.0
			if kind=="floater":
				for j in 3:
					step_spring(Vector3i(r,i,j),DIP*1.5 if on and under_barrel(j,offset) else 0.0,dt)
			else:
				step_spring(Vector3i(r,i,-1),DIP if on else 0.0,dt)
				var half=SPAN[kind].x
				step_spring(Vector3i(r,i,-2),-TILT*clampf(offset/half,-1.0,1.0) if on else 0.0,dt)

func step_spring(key,goal,dt):
	if not springs.has(key): springs[key]=[0.0,0.0]
	var state=springs[key]
	# The moment of landing knocks it down at once.
	if key.z!=-2 and goal>0 and state[0]<goal*.2 and state[1]<=0: state[1]=1.6*goal/DIP
	var force=(goal-state[0])*DIP_SPRING-state[1]*DIP_DAMPING
	state[1]+=force*dt
	state[0]+=state[1]*dt

func spring(key):
	return springs[key][0] if springs.has(key) else 0.0

# Three barrels lashed side by side. Well before they go under they shake harder and
# harder, settle lower and darken, with bubbles welling up round them.
func place_floater(px,z,i):
	var shake=game.sink_warning()
	var top=game.footing(Game.SINKING)-.12*shake
	var tremble=.16*shake*sin(arcade.t*(24.0+18.0*shake)+i)
	for j in 3:
		var at=Vector3(px+(j-1)*BARREL_GAP,top-spring(Vector3i(Game.SINKING,i,j))-Game.BARREL_RADIUS+.02*sin(arcade.t*3.0+i+j)+.03*shake*sin(arcade.t*29.0+j*2.1),z)
		var turn=Basis(Vector3.BACK,tremble+.1*j)*Basis(Vector3.RIGHT,PI/2)
		stage.place("medieval/barrel",at,turn,BARREL_SIZE).material_overlay=warning_shade if shake>0 else null
	var pulse=.5+.5*sin(arcade.fx.clock*(8.0+14.0*shake))
	warning_shade.albedo_color.a=shake*(.32+.2*pulse)

# --- The water's surface ------------------------------------------------------------------

func add_ripple(x,z,size,life,strength,delay=0.0):
	ripples.append([x,z,arcade.fx.clock+delay,life,size,strength])

# Foam round every float, and the rings from a splash, lying on the water.
func place_water():
	var clock=arcade.fx.clock
	var batch=marks.multimesh
	var used=0
	for r in Game.RIVER:
		var lane=Game.LANES[r]
		var span=SPAN[lane.kind]
		var z=Game.row_z(r)
		var under=1.0-(game.sink_depth() if r==Game.SINKING else 0.0)
		for i in lane.at.size():
			var px=game.piece_x(r,i)
			if absf(px)>13.0 or used>=MARKS: continue
			if under>.05:
				var reach=span+Vector2.ONE*.26
				batch.set_instance_transform(used,Transform3D(Basis.IDENTITY.scaled(Vector3(reach.x*2.0,1,reach.y*2.0)),Vector3(px,SURFACE,z)))
				batch.set_instance_custom_data(used,Color(span.x,span.y,1.0,under))
				used+=1
	# Only a splash rings the water: wakes and bubbles made it too busy.
	ripples=ripples.filter(func(each): return clock-each[2]<each[3])
	for each in ripples:
		if used>=MARKS: break
		var age=(clock-each[2])/each[3]
		if age<0: continue
		batch.set_instance_transform(used,Transform3D(Basis.IDENTITY.scaled(Vector3(each[4]*2.0,1,each[4]*2.0)),Vector3(each[0],SURFACE+.004,each[1])))
		batch.set_instance_custom_data(used,Color(age,0,0,each[5]))
		used+=1
	batch.visible_instance_count=used

# A splash: rings spreading where they went in, and spray thrown up.
func splash(at):
	add_ripple(at.x,at.z,.9,.7,1.0)
	add_ripple(at.x,at.z,1.6,1.1,.8,.12)
	add_ripple(at.x,at.z,2.3,1.4,.55,.28)
	var p=game.view.project(Vector3(at.x,SURFACE,at.z))
	arcade.fx.burst(p,Color("dff6ff"),18,1.05,"shard",Vector2(0,-260))
	arcade.fx.burst(p,Color("8bd8fa"),10,.7,"shard",Vector2(0,-180))

# --- The hearts --------------------------------------------------------------------------

# A heart of light hovers over each gap in the barricade, turned to the healer. When they
# reach one, all four fly to the comrade and are gone into them as the healing lands.
func place_markers():
	var t=arcade.fx.clock
	var flying=game.reached and arcade.result>=0
	var u=smoothstep(0.0,.43,arcade.finish_progress()) if flying else 0.0
	var target=game.comrade_spot()+Vector3.UP*.55
	for k in Game.SLOTS.size():
		var c=Game.SLOTS[k]
		var node=hearts[k]
		node.visible=not game.healed
		if not node.visible: continue
		var home=Vector3(Game.column_x(c),1.2+.08*sin(t*3.0+c),Game.row_z(Game.BANK))
		var at=home.lerp(target,u)+Vector3.UP*.9*sin(PI*u)
		var size=lerpf(1.0,.5,u)*(1.0+.06*sin(t*5.0+k))
		var facing=game.view.eye-at
		facing.y*=.3
		node.transform=Transform3D(Basis.looking_at(facing,Vector3.UP,true).scaled(Vector3.ONE*size),at)
		node.material_override.set_shader_parameter("clock",t+k)

func place_hero():
	var hero=stage.hero
	var at=game.hero_point()
	var yaw=PI
	if arcade.result>=0 and game.reached:
		var toward=(game.healing_spot()-game.finish_from) if not game.healed else (game.comrade_spot()-at)
		if toward.length()>.05: yaw=atan2(toward.x,toward.z)
	# Riding a float down as it dips, and with its lean.
	var under=standing_on()
	if under:
		var offset=offset_on(under)
		if Game.LANES[under[0]].kind=="floater":
			var deepest=0.0
			for j in 3:
				if under_barrel(j,offset): deepest=maxf(deepest,spring(Vector3i(under[0],under[1],j)))
			at.y-=deepest
		else:
			at.y+=-spring(Vector3i(under[0],under[1],-1))+offset*sin(spring(Vector3i(under[0],under[1],-2)))
	pose_figure(hero,at,yaw,HERO_SIZE)
	# Blinking back in after a reset; flashing white where hit, before that.
	hero.visible=game.hurting() or game.respawn_left<=0 or fmod(game.respawn_left,.12)<.07
	# Mid-hop the shadow falls on the ground, or out of sight under the river.
	if hero.visible and not game.hurting(): contact_shadow(Vector3(at.x,0.0 if game.hop else at.y,at.z),.8,.7)

func place_comrade():
	var spot=game.comrade_spot()
	# Lying across the view, so the whole of them shows past the barricade.
	pose_figure(stage.other,spot,PI*.5+.25,.55)
	contact_shadow(spot,1.1,.9)

# --- What the rules tell it ----------------------------------------------------------------

func hop(kind):
	var hero=stage.hero
	match kind:
		"ahead": hero.play("Jump_Full_Short",.36,.03)
		"left": hero.play("Dodge_Left",.24,.03)
		"right": hero.play("Dodge_Right",.24,.03)
	hero.player.queue("Idle_B")

func landed():
	# A little ring where the healer lands on a float.
	if game.row in Game.RIVER: add_ripple(game.x,Game.row_z(game.row),.9,.6,.6)

func bump():
	stage.hero.play("Melee_Block_Hit",.3)
	stage.hero.player.queue("Idle_B")

func knocked():
	stage.hero.play("Hit_B",.4)
	stage.hero.player.queue("Idle_B")

func dunked():
	stage.hero.play("Idle_B")
	splash(game.hurt_at)

func reward():
	pass

func conclude():
	if game.reached:
		stage.hero.play("Running_A",.42)
	else:
		stage.hero.play("Hit_A",.5)

func heal():
	stage.hero.play("Ranged_Magic_Spellcasting",.5)
	stage.other.play("Lie_StandUp",.62)
	stage.other.player.queue("Cheering")

func show_off():
	pass
