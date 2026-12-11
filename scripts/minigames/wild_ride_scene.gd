extends "res://scripts/minigames/cavalier_scene.gd"

# The wood the free ride races through: level ground crossed by trails that fork and
# rejoin, different every round. It shares the cavalry road's rider, hooves, dust,
# blasts and far country, without the hill, so every fork can be seen coming.
#
# Trees and rocks are batched a stretch at a time when a round starts, and the whole
# wood slides toward the rider as one. Nothing is placed tree by tree.
const PATCH_LENGTH=24.0
const PATCHES=13
const SEEN_AHEAD=170.0
const SEEN_BEHIND=10.0
# Woods past the rider's reach, as plain cones, to fill the sides of the view.
const OUTER_TO=62.0
const ROCK_LOOKS=3
const KINDS=6
const TUFT_STEP=2.5
const TUFT_ROWS=14
const TUFT_COLUMNS=12
# Past the tufts, out to where the trails fade, bigger tufts of four patches' worth of
# the sparse blades: as thin as the field has grown by then, at a quarter of the draws.
const FAR_STEP=5.0
const FAR_ROWS=5
const FAR_COLUMNS=11
var far_tufts=[]
var far_blades
# The shares of the horse's speed at which its element catches, builds and peaks, and
# how far below one it has to fall to lose it again.
const POWERS=[.15,.55,.97]
const POWER_SLACK=.07
var wood=Node3D.new()
# Per stretch, a batch for each kind: two trees, three rocks, and the outer woods.
var stretches=[]
var looks=[]
var blown_count=0

func build():
	super()
	# Twice the road's pace, so a shorter one.
	shutter=.03
	add_child(wood)

func rules():
	return load("res://scripts/minigames/wild_ride.gd")

func ground_shader():
	return preload("res://scripts/shaders/wild_ground.gdshader")

func plant_land():
	Ride=rules()
	var rng=RandomNumberGenerator.new()
	rng.seed=41
	plant_far_woods(rng)
	plant_ridges(rng)
	plant_clouds(rng)
	finish_scenery()
	plant_tufts()
	prepare_batches()

# The wood beyond what has been planted for the ride, standing still in the haze.
func plant_far_woods(rng):
	var shape=forest_shape()
	var ahead=SEEN_AHEAD-15.0
	while ahead<430.0:
		var across=-ahead*.6
		while across<ahead*.6:
			var size=rng.randf_range(4.5,7.0)*(1.0+ahead/500.0)
			add_scenery("far-forest",shape,shapes_material,false,Vector3(across+rng.randf_range(-3,3),0,-ahead-rng.randf_range(-3,3)),Vector3(size,size*rng.randf_range(.8,1.1),size),rng.randf()*TAU)
			across+=rng.randf_range(6.0,9.0)*(1.0+ahead/250.0)
		ahead+=rng.randf_range(7.0,11.0)*(1.0+ahead/250.0)

# Only plain peaks: the kit's wooded hills would put giant trees on this skyline.
func plant_ridges(rng):
	var ridge=ridge_shape()
	for i in 22:
		var across=lerpf(-600,600,i/21.0)+rng.randf_range(-25,25)
		var size=rng.randf_range(80,130)
		add_scenery("ridge",ridge,shapes_material,false,Vector3(across,-4.0,-rng.randf_range(430,540)),Vector3(size,size*rng.randf_range(.45,.8),size),rng.randf()*TAU)

func plant_tufts():
	blades=StageGrass.patch()
	for i in TUFT_ROWS*TUFT_COLUMNS:
		patches.append(grass_node(blades,Vector3.ZERO,TUFT_STEP/2.5,0.0))
	road_blades=patches[0]
	level_grass_with(blades,patches)
	var quarter=TUFT_STEP*.5
	var places=[]
	for corner in [Vector3(-quarter,0,-quarter),Vector3(quarter,0,-quarter),Vector3(-quarter,0,quarter),Vector3(quarter,0,quarter)]:
		places.append(Transform3D(Basis(Vector3.UP,places.size()*1.9),corner))
	far_blades=chunk_batch(places,StageGrass.patch_layout(),StageGrass.SPARSE_BLADES)
	for i in FAR_ROWS*FAR_COLUMNS: far_tufts.append(grass_node(far_blades,Vector3.ZERO,1.0,0.0))

func thin_patches():
	super()
	if far_blades: far_blades.visible_instance_count=4*mini(Settings.blades(StageGrass.PATCH_BLADES),StageGrass.SPARSE_BLADES)

# The near tufts are all there; the far ones carry on, thinned, to the end.
func grass_thin_end():
	return Vector3(game.camera_x,0,-(TUFT_ROWS-1.5)*TUFT_STEP+5.0)

# The tufts' far row moves on to the next row of the wood here.
func grass_end():
	return Vector3(game.camera_x,0,-far_from()-FAR_ROWS*FAR_STEP+FAR_STEP*.5)

# Where the far tufts begin, ahead of the rider: where the near ones stop.
func far_from():
	return TUFT_ROWS*TUFT_STEP-5.0

func prepare_batches():
	for id in TREES: looks.append([stage.kit.geometry(id),null,true])
	for id in ROCKS: looks.append([stage.kit.geometry(id),null,true])
	looks.append([forest_shape(),shapes_material,false])
	for i in PATCHES:
		var batch_nodes=[]
		for look in looks:
			var node=MultiMeshInstance3D.new()
			node.multimesh=MultiMesh.new()
			node.multimesh.transform_format=MultiMesh.TRANSFORM_3D
			node.multimesh.mesh=look[0]
			node.material_override=look[1]
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if look[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.custom_aabb=AABB(Vector3(-OUTER_TO-6,-1,-PATCH_LENGTH-6),Vector3(OUTER_TO*2+12,12,PATCH_LENGTH+12))
			node.position.z=-first_along(i)
			wood.add_child(node)
			batch_nodes.append(node)
		stretches.append(batch_nodes)

func first_along(i):
	return Ride.PLANT_FROM-2.0+i*PATCH_LENGTH

# --- Each round -------------------------------------------------------------------

func enter():
	super()
	trail_tier=0
	blown_count=0
	rebased=0
	# Batches moved by an endless ride's rebases go back where they started.
	stretches.sort_custom(func(a,b): return a[0].get_index()<b[0].get_index())
	for i in PATCHES:
		for node in stretches[i]: node.position.z=-first_along(i)
	ground_material.set_shader_parameter("leg_length",game.LEG)
	ground_material.set_shader_parameter("join_width",game.TRAIL_JOIN)
	send_trails()
	fill_batches()

# The trails of the twelve legs ahead, for the ground to draw.
func send_trails():
	var edges=[]
	for leg in game.LEGS:
		for i in game.MOST_TRAILS:
			var path=game.trails[leg][i] if i<game.trails[leg].size() else [0.0,0.0,0.0]
			edges.append(Vector4(path[0],path[1],path[2],0))
	ground_material.set_shader_parameter("trails",edges)
	ground_material.set_shader_parameter("origin",game.origin)

# Rebases seen so far: each moves the batches back a stretch.
var rebased=0

func fill_batches():
	for i in PATCHES: fill_patch(i)

# Each tree and rock's look comes from its own turn, so a stretch filled again after a
# rebase shows the same wood.
func fill_patch(i):
	var spots=[]
	for look in looks: spots.append([])
	for o in game.obstacles:
		if o[0]>game.ROCK: continue
		if clampi(int((o[2]-first_along(0))/PATCH_LENGTH),0,PATCHES-1)!=i: continue
		var pick=fposmod(o[4]*157.31,1.0)
		var kind=int(pick*TREES.size()) if o[0]==game.TREE else TREES.size()+int(pick*ROCKS.size())
		var bounds=looks[kind][0].get_aabb()
		var size=Vector3.ONE
		if o[0]==game.TREE:
			# Low enough by the trails to see past, and tall at the wood's edge.
			var tall=lerpf(2.9,3.7,fposmod(o[4]*61.7,1.0))+smoothstep(9.0,16.0,absf(o[1]))*1.5
			size*=tall/bounds.size.y
		else:
			size*=o[3]*2.0/maxf(bounds.size.x,bounds.size.z)
			size.y*=.85
		var turn=Basis(Vector3.UP,o[4]).scaled_local(size)
		# The models aren't all centered on their feet, so put the middle on the spot.
		var middle=turn*Vector3(bounds.get_center().x,maxf(0.0,bounds.position.y),bounds.get_center().z)
		spots[kind].append(Transform3D(turn,Vector3(o[1],0,-(o[2]-first_along(i)))-middle))
	# The outer woods, the same for the same stretch of the wood.
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([i+roundi(game.origin/PATCH_LENGTH),game.obstacles.size() if game.origin==0 else 0])
	for side in [-1,1]:
		var across=game.WOOD_EDGE+2.5
		while across<OUTER_TO:
			for row in 4:
				var size=rng.randf_range(3.3,4.8)
				var at=Vector3(side*(across+rng.randf_range(-1.5,1.5)),0,-(row+rng.randf())*PATCH_LENGTH/4.0)
				spots[KINDS-1].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size,size)),at))
			across+=5.5
	for kind in looks.size():
		var batch=stretches[i][kind].multimesh
		batch.instance_count=spots[kind].size()
		for j in batch.instance_count: batch.set_instance_transform(j,spots[kind][j])

# Follows the rules' rebases: the first stretch's batches go to the far end, and the
# far stretches are filled with the new leg. They are past the haze, so nothing pops.
func follow_rebases():
	if rebased==game.rebases: return
	var moves=game.rebases-rebased
	rebased=game.rebases
	for n in moves: stretches.push_back(stretches.pop_front())
	for i in PATCHES:
		for node in stretches[i]: node.position.z=-first_along(i)
	for i in range(maxi(0,PATCHES-1-moves),PATCHES): fill_patch(i)
	send_trails()

# The element builds with the horse's speed, not the grade, and dies back with it.
func grade_changed(_tier,_tint):
	follow_speed()

func follow_speed():
	var share=game.speed_share()
	var tier=trail_tier
	while tier<3 and share>=POWERS[tier]: tier+=1
	while tier>0 and share<POWERS[tier-1]-POWER_SLACK: tier-=1
	if tier!=trail_tier or hoof_trails.any(func(trail): return trail.tier!=tier):
		trail_tier=tier
		for trail in hoof_trails: trail.set_grade(tier)
	for trail in hoof_trails: trail.grow_to(lerpf(.4,1.0,share))

func trail_power():
	return game.speed_share()*3.0

func place_scene():
	follow_rebases()
	var travel=game.traveled
	# The whole way ridden, for anything that must not jump when the wood is rebased.
	var ridden=travel+game.origin
	follow_speed()
	ground_material.set_shader_parameter("scroll",travel)
	ground_material.set_shader_parameter("shade_center",Vector2(-6.0+9.0*sin(arcade.t*.21),ridden-fposmod(ridden+30.0,90.0)+60.0))
	wood.position.z=travel
	for i in PATCHES:
		var from=first_along(i)-travel
		for node in stretches[i]: node.visible=from<SEEN_AHEAD and from+PATCH_LENGTH>-SEEN_BEHIND and node.multimesh.instance_count>0
	place_rider()
	blur_motion(Vector2(game.camera_x,ridden))
	place_opponent()
	place_tufts(travel)
	place_goods(travel)
	set_off_blasts()
	for i in blasts.size():
		if blast_rides[i]!=null and blasts[i].visible: blasts[i].position=spot_of(blast_rides[i])+Vector3.UP*.7

func spot_of(o):
	return Vector3(o[1],0,-(o[2]-game.traveled))

# The crates and barrels on the trails. They sink away as the round ends.
func place_goods(travel):
	var size=1.0-smoothstep(.0,.31,arcade.finish_progress())
	if size<=.001: return
	# Passed crates fade once they're clear of the horse, before they fill the view.
	# The last one passed sets how far, as any beside it were passed together.
	var opacity=0.0
	for o in game.obstacles:
		var behind=travel-o[2]
		if behind>=FADE_FROM+FADE_SPAN and not game.lit.has(o): continue
		if o[2]>travel+90.0: break
		if o[0]<game.CRATE or o[5]: continue
		var at=spot_of(o)
		var s=size*smoothstep(90.0,78.0,o[2]-travel)
		if o[0]==game.BARREL:
			# Its fuse burns down over the last of the way.
			powder_barrel(at,int(o[4]*3.0)%3,s,null,clampf(1.0-(o[2]-travel-1.0)/30.0,0.0,1.0))
		else:
			var fading=behind>FADE_FROM-.5
			if fading: opacity=maxf(opacity,1.0-smoothstep(FADE_FROM,FADE_FROM+FADE_SPAN,behind))
			stage.place(CRATE,at+Vector3.UP*.68*s,Basis(Vector3.UP,o[4]),Vector3.ONE*1.36*s,null,road_fade_materials if fading else road_full_materials)
		contact_shadow(at,1.9*s,1.7*s)
	for material in road_fade_materials.values():
		if material.albedo_color.a!=opacity: material.albedo_color.a=opacity

func set_off_blasts():
	while blown_count<game.blown.size():
		var each=game.blown[blown_count]
		var slot=blown_count%blasts.size()
		blown_count+=1
		blast_rides[slot]=each[0]
		blasts[slot].boom(spot_of(each[0])+Vector3.UP*.7,1.35 if each[1] else 1.0)

func place_rider():
	var hero=stage.hero
	var t=arcade.t
	var feet=Vector3(game.x,0,-game.rider_ahead())
	# The horse turns the way it's going, and leans into it.
	var veer=atan2(game.drift,maxf(game.speed,6.0))
	var tumble=sin(clampf(game.stumble/game.STUMBLE,0,1)*PI)
	hero.position=feet
	hero.rotation=Vector3(0,PI-veer*.85,-veer*.22)
	hero.scale=Vector3.ONE*.87
	hero.rig.rotation.x=.12*game.speed_share()-tumble*.35
	hero.rig.position.y=.76+sin(t*lerpf(15.0,23.0,game.speed_share()))*lerpf(.02,.045,game.speed_share())
	contact_shadow(feet,1.1,2.0)
	place_hooves(0.0,true,game.speed if arcade.result<0 else game.SPEED)

func place_opponent():
	var other=stage.other
	var ahead=game.meeting.y-game.traveled
	other.visible=ahead<75.0
	if not other.visible: return
	var feet=Vector3(game.meeting.x,0,-ahead)
	pose_figure(other,feet,-.18,.87*(.84 if other.k==1 else 1.0))
	contact_shadow(feet,1.2,1.0)

# Grass around the rider, wherever there's no trail. Each tuft keeps its own place in
# the wood, and moves on to a new one once it's out of view.
func place_tufts(travel):
	var show_grass=Settings.values.grass>0
	# Rows keep their places in the whole wood, across rebases.
	var origin=game.origin
	travel+=origin
	var first_row=floori((travel-5.0)/TUFT_STEP)
	var first_column=roundi(game.camera_x/TUFT_STEP)-TUFT_COLUMNS/2
	var i=0
	for r in TUFT_ROWS:
		for c in TUFT_COLUMNS:
			var node=patches[i]
			i+=1
			if not show_grass:
				node.visible=false
				continue
			var row=first_row+r
			var column=first_column+c
			var along=(row+.5)*TUFT_STEP
			var across=(column+.5*posmod(row,2))*TUFT_STEP
			node.visible=game.off_trail(across,along-origin)>1.15
			node.position=Vector3(across,0,travel-along)
			node.rotation.y=(row*3+column*5)*1.1
	# The far tufts, a row at a time from where the near ones stop, each keeping its own
	# place in the wood like them.
	var far_row=floori((travel+far_from())/FAR_STEP)
	var far_column=roundi(game.camera_x/FAR_STEP)-FAR_COLUMNS/2
	i=0
	for r in FAR_ROWS:
		for c in FAR_COLUMNS:
			var node=far_tufts[i]
			i+=1
			var row=far_row+r
			var along=(row+.5)*FAR_STEP
			var across=(far_column+c+.5*posmod(row,2))*FAR_STEP
			node.visible=show_grass and along-travel>far_from()-1.5 and game.off_trail(across,along-origin)>2.4
			node.position=Vector3(across,0,travel-along)
			node.rotation.y=(row*7+c*3)*1.3
