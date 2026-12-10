extends "res://scripts/paint.gd"

signal done(grade)
signal sound(id)
signal cue(id,pitch)
signal on_beat_start

const CUES=["Break shields together · avoid saws","Swipe to steer, jump or duck","Tap to fly through the gaps","Hold to charge · Release on target","Drag a gem to line up three","Follow the gold hearts on the beat"]
const PC_CUES=["WASD move  ·  Space per swipe","A/D steer  ·  W or Space jump  ·  S duck","W or Space to flap","WASD aim  ·  Hold and release Space","WASD move  ·  Space to pick up or drop","Space to start  ·  W top  ·  S bottom"]
const DIRECTIONS={KEY_W:Vector2.UP,KEY_A:Vector2.LEFT,KEY_S:Vector2.DOWN,KEY_D:Vector2.RIGHT}
const LIMITS=[9.0,11.3,13.1,12.0,9.0,7.25]
const GOALS=[[6,12,20],[4,8,12],[4,8,12],[1,2,3],[8,16,28],[4,8,13]]
const GEM_CELL=104
const HUD_BOTTOM=148.0
const SWAP_CAP=8
const FINISH_SWAP_CAP=4
const ROW_START=1.85
const ROW_INTERVAL=.84
const CREST_DROP=46.0
const FAR_LIMIT=-.24
const LANE_WIDTH=Vector2(47,202)
const ROAD_HORIZON=442.0
const ROAD_RUN=608.0
const APPROACH=2.6
const FLIGHT_SPEED=346.0
const GRAVITY=2200.0
const FLAP_SPEED=600.0
const FALL_LIMIT=1040.0
const FLIER_X=157.0
# At the rider's depth, one playfield pixel is one hundredth of a world unit.
const FLIGHT_DISTANCE=1600.0
const FLIGHT_PLANE=332.0
const FLIGHT_SLOPE=1.35
const GATE_HALF=76.0
const VOLLEY_START=FLIER_X+211.0
const VOLLEY_READY=FLIER_X+60.0
const FAN_ORIGIN=Vector2(720,726)
const VOLLEY_RATE=2.85
const PAD_Y=[391.0,1033.0]
var wave_sizes=[2,3,2,3,2]
const SHIELD_COLORS=[Color("f5b550"),Color("90c4dc"),Color("ffc969")]
const SWIPE_TIME=.36
var swipe_left=0.0
var swipe_length=0.0
var swipe_axis=Vector2.ZERO
var swipe_hits=0
var combo_time=0.0
var rhythm=[]
var note_times=PackedFloat64Array()
const HEART_SPEED=306.0
const HEART_APPROACH=250.0
const CAVALIER_BASE_PACE=1.08
const Stage=preload("res://scripts/arcade_stage.gd")
var stage
var gauge=preload("res://scripts/result_gauge.gd").new()
var scene_view:SubViewport
var scene_image:TextureRect
var return_tween:Tween
var returning=false
var entering=false
var entry_time=0.0
var finish_time=0.0
var finish_y=0.0
var finish_lane=1.0
const BLEND_TIME=.24
const ENTRY_TIME=.40
const FINISH_LENGTH=[.72,.74,.74,.39,.83,.78]
var flourish
var matched_gems=[]
var flight_progress=0.0
var follow_zoom=1.0
var follow_center=Vector2(360,700)
var practice=false
const GOLD=Color("ffce57")
const GEM=[Color("fb7252"),Color("459de9"),Color("32c28d"),Color("b077e7"),Color("ffc353")]
const LAUNCH=Vector2(354,1130)
const SHOT_HANDOFF=.60
const HIT_POWER=.45
const CRIT_POWER=.94
const RANGE_BUTTON=Rect2(156,57,81,75)
var player
var victim
var k=0
var skill=0
var t=0.0
var started=false
var score=0
var down=false
var pointer=Vector2.ZERO
var press=Vector2.ZERO
var items=[]
const ROAD_FADE_TIME=.32
var passed_row=[]
var passed_at=0.0
var fx=preload("res://scripts/arcade_fx.gd").new()
const REWARDS=["slice","score","score","impact","crystal","heartbeat"]
var trail=[]
var result=-1
var pause_time=0.0
var y=620.0
var vy=0.0
var flight_scroll=0.0
var lane=1
var lane_x=1.0
var pose=0
var pose_left=0.0
var jumps=0
var ball=Vector2.ZERO
var hold_time=0.0
var flight_time=0.0
var goal_phase=0.0
var shot=false
var shot_range=2
var practice_range=2
var target_scale=1.0
var aim=Vector2.ZERO
var gems=[]
var picked=-1
var next_beat=0
var last_pad=-1
var flash=0.0
var next_spawn=0.0
var combo=0
var flawless=true
var spawned=0
var swapped=false
var goal=Vector2.ZERO
var pulse_col=MILK
var swiped=false
var rng=RandomNumberGenerator.new()
var keyboard=false
var bleed=Vector2.ZERO
var keys={}
var cursor=Vector2.ZERO
var gem_cursor=14
var repeat_key=0
var repeat_delay=0.0

func _ready():
	add_child(gauge)
	gauge.position=Vector2(280,48)
	if DisplayServer.get_name()!="headless":
		# Keep both cameras live only during the handoff. No framebuffer
		# readback or screenshot is needed to reveal the battle underneath.
		scene_view=SubViewport.new()
		scene_view.own_world_3d=true
		scene_view.gui_disable_input=true
		scene_view.msaa_3d=get_viewport().msaa_3d
		scene_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		add_child(scene_view)
		stage=Stage.new()
		scene_view.add_child(stage)
		scene_image=TextureRect.new()
		scene_image.mouse_filter=Control.MOUSE_FILTER_IGNORE
		scene_image.show_behind_parent=true
		scene_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		scene_image.size=Vector2(720,1400)
		scene_image.texture=scene_view.get_texture()
		scene_image.material=ShaderMaterial.new()
		scene_image.material.shader=preload("res://scripts/shaders/battle_return.gdshader")
		add_child(scene_image)
		flourish=preload("res://scripts/finish_fx.gd").new()
		add_child(flourish)
		visibility_changed.connect(func():
			if not visible:
				scene_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
				stage.leave())

func start(u,v,practice_mode=false,from_map=false,mode=-1):
	if return_tween and return_tween.is_valid(): return_tween.kill()
	returning=false
	entering=stage!=null and from_map and not practice_mode
	entry_time=0
	finish_time=0
	flight_progress=0
	follow_zoom=1
	follow_center=Vector2(360,700)
	matched_gems.clear()
	if flourish: flourish.hide()
	self_modulate=Color.WHITE
	practice=practice_mode
	player=u
	victim=v
	k=u.k if mode<0 else mode
	skill=u.s[5]
	t=0
	score=0
	started=false
	result=-1
	down=false
	keyboard=false
	keys.clear()
	repeat_key=0
	gem_cursor=14
	cursor=Vector2(360,650)
	flash=0
	pause_time=0
	items.clear()
	passed_row=[]
	fx.reset()
	trail.clear()
	next_spawn=0
	rng.randomize()
	combo=0
	combo_time=0
	swipe_left=0
	swipe_hits=0
	flawless=true
	spawned=0
	swapped=false
	match k:
		0:
			for i in range(wave_sizes.size()-1,0,-1):
				var j=rng.randi_range(0,i)
				var count=wave_sizes[i]
				wave_sizes[i]=wave_sizes[j]
				wave_sizes[j]=count
			spawn_slice()
		1:
			lane=1
			lane_x=1
			pose=0
			pose_left=0
			jumps=0
			make_course()
		2:
			y=640.0
			vy=0.0
			flight_scroll=0.0
			make_gates()
		3:
			shot=false
			hold_time=0
			flight_time=0
			var delta=(player.p-victim.p).abs()
			shot_range=practice_range if practice else clampi(delta.x+delta.y,2,3)
			target_scale=.58 if shot_range==2 else .41
			ball=LAUNCH
			aim=Vector2(360,790)
			goal_phase=rng.randf_range(0,TAU)
			update_goal()
		4:
			gems=[]
			for i in 36:
				var color=rng.randi_range(0,4)
				while (i>=12 and gems[i-6]==color and gems[i-12]==color) or (i%6>=2 and gems[i-1]==color and gems[i-2]==color):
					color=(color+1)%5
				gems.append(color)
			picked=-1
		5:
			next_beat=0
			last_pad=-1
			make_rhythm()
	show()
	if stage:
		var width=clampi(roundi(720*get_viewport_transform().get_scale().x),360,720)
		scene_view.size=Vector2i(width,roundi(width*1400.0/720.0))
		scene_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		scene_image.material.set_shader_parameter("entering",entering)
		scene_image.material.set_shader_parameter("progress",0.0)
		if entering:
			self_modulate.a=0
		stage.enter(self)
	update_gauge()
	if not practice and not entering: begin_round()
	queue_redraw()

func make_course():
	# Each four-row phrase mixes lane changes with a jump or duck.
	var safe=1
	var first=rng.randi_range(0,1)
	for section in 3:
		var moves=["jump","duck"] if section==1 else ["jump" if section==first*2 else "duck"]
		var slots=[0,1,2,3]
		if section==0: slots.erase(0)
		if items and not (items.back()[1] is Array): slots.erase(0)
		var special={}
		for move in moves:
			var idx=rng.randi_range(0,slots.size()-1)
			special[slots.pop_at(idx)]=move
		for j in 4:
			var row=special.get(j)
			if row==null:
				# A safe route never demands two lane changes in one interval.
				var old=safe
				safe=1 if old!=1 else 2*rng.randi_range(0,1)
				row=[old if rng.randf()<.70 else 3-old-safe]
				if items.size()>0 and (section==2 or rng.randf()<.55):
					row.append(3-row[0]-safe)
			items.append([ROW_START+items.size()*ROW_INTERVAL,row])

func make_gates():
	var h=rng.randi_range(530,740)
	var dive=rng.randi_range(1,4)
	for i in GOALS[2].back():
		var extra=maxi(0,i-GOALS[2][1]+1)
		var gap=292.0+skill*6.0-i*8-extra*18
		if i==dive-1: h=rng.randi_range(500,610)
		elif i==dive: h+=rng.randi_range(270,335)
		elif i==dive+1: h-=rng.randi_range(260,310)
		elif i>0:
			var step=rng.randi_range(86,218 if extra else 272)
			if h+step>985 or (h-step>=398 and rng.randf()<.5): step=-step
			# At high speed leave enough time to fall after a late flap.
			h+=mini(step,170) if extra else step
		items.append([552.0+i*360,h,gap,false])

func make_rhythm():
	# Repeat one short phrase, with both pads and no run longer than two beats.
	var patterns=[[0,1,1],[0,0,1],[0,1,0],[0,0,1,1],[0,1,1,0],[0,1,0,0,1],[0,1,1,0,1]]
	var pattern=patterns[rng.randi_range(0,patterns.size()-1)]
	var flip=rng.randi_range(0,1)
	if rhythm and rhythm.slice(0,pattern.size())==pattern.map(func(p): return p^flip):
		flip=1-flip
	rhythm.clear()
	note_times.clear()
	for i in GOALS[5].back():
		rhythm.append(pattern[i%pattern.size()]^flip)
		note_times.append(1.0+i*.5)

func advance_entry(dt):
	entry_time+=dt
	var u=clampf(entry_time/ENTRY_TIME,0,1)
	scene_image.material.set_shader_parameter("progress",u)
	self_modulate.a=smoothstep(.44,.97,u)
	queue_redraw()
	if u<1: return
	entering=false
	scene_image.material.set_shader_parameter("entering",false)
	scene_image.material.set_shader_parameter("progress",0.0)
	stage.suspend_world()
	if not started:
		# A shallow opening lift gives the player time to read the first gap.
		if k==2: vy=-335
		begin_round()
	elif k==5:
		on_beat_start.emit()

func normal_reached():
	return score>=GOALS[k][1]

func slice_size():
	return 89.0 if normal_reached() else 115.0

func pace_multiplier():
	if k not in [1,2]: return 1.0
	var base=CAVALIER_BASE_PACE if k==1 else 1.0
	if score>=GOALS[k][1]: return base*1.6
	if score>=GOALS[k][0]: return base*1.3
	return base

func target_ground():
	return (483.0 if shot_range==2 else 445.0)+111*target_scale

func update_goal():
	var lift=(216+26*sin(goal_phase*2.4))*target_scale if victim.k==2 else 0.0
	goal=Vector2(360+sin(goal_phase)*166*target_scale,target_ground()-111*target_scale-lift)

func critical_radius():
	return hit_radius()*.5

func hit_radius():
	return 81.0*target_scale+skill*1.5

func charge_time():
	return maxf(.95,1.64-skill*.045)

func power():
	return minf(1.0,hold_time/charge_time())

func overcharge_time():
	return CRIT_POWER*charge_time()+.27+.02*skill

func attack_radius():
	return lerpf(hit_radius(),critical_radius(),smoothstep(0,CRIT_POWER,power()))

func shot_grade():
	if goal.distance_to(aim)>hit_radius(): return 0
	if hold_time>=overcharge_time() or power()<HIT_POWER: return 1
	if power()>=CRIT_POWER and goal.distance_to(aim)<=critical_radius(): return 3
	return 2

func current_grade():
	if result>=0: return result
	if k==3: return shot_grade() if down or shot else 0
	return grade()

func progress_to_next(tier):
	if result>=0: return 0.0
	if k==3:
		if not (down or shot) or tier==0 or hold_time>=overcharge_time(): return 0.0
		match tier:
			1: return clampf(power()/HIT_POWER,0,1)
			2:
				if goal.distance_to(aim)>critical_radius(): return 0.0
				return clampf(inverse_lerp(HIT_POWER,CRIT_POWER,power()),0,1)
			3: return clampf(inverse_lerp(overcharge_time(),CRIT_POWER*charge_time(),hold_time),0,1)
	if tier==3 or (tier==2 and not flawless): return 0.0
	var lower=0 if tier==0 else GOALS[k][tier-1]
	return inverse_lerp(lower,GOALS[k][tier],score)

func update_gauge():
	var tier=current_grade()
	var base=tier
	var fill=mini(tier+1,3)
	if k==3 and tier==3 and result<0:
		base=1
		fill=3
	gauge.display(RESULT_NAMES[tier],RESULT_COLORS[base],RESULT_COLORS[fill],progress_to_next(tier))
	gauge.modulate.a=self_modulate.a

func charge_fraction():
	return minf(1.0,hold_time/(overcharge_time()+.38))

func charge_at(p):
	down=true
	hold_time=0
	aim=p
	if stage: stage.aim_bow()

func move_aim(delta):
	aim=(aim+delta).clamp(Vector2(8,156),Vector2(712,1392))

func grade():
	var g=0
	for threshold in GOALS[k]:
		if score>=threshold:
			g+=1
	return g if flawless else mini(g,2)

func stop(g=-1):
	if result!=-1:
		return
	result=grade() if g<0 else g
	finish_y=y
	finish_lane=lane_x
	if stage: stage.conclude(self)
	pause_time=FINISH_LENGTH[k]-(0.0 if practice else BLEND_TIME)
	if not practice:
		if k==0: pause_time=.40
		if k==3 and flight_progress>0: pause_time=0.0
	if k==2: items=items.filter(func(o):return o[0]<=VOLLEY_START)
	if k!=3: cue.emit(["slice","hoof","wing","","crystal","heartbeat"][k],1.12)
	down=false
	sound.emit("rise" if result>=3 else ("miss" if not result else "select"))
	if flourish:
		flourish.modulate=Color.WHITE
		flourish.show()
		flourish.queue_redraw()
	queue_redraw()

func finish_progress():
	return clampf(finish_time/FINISH_LENGTH[k],0,1)

func flier_position():
	if result<0: return Vector2(FLIER_X,y)
	var u=finish_progress()
	var start=Vector2(FLIER_X,finish_y)
	var peak=minf(finish_y-75,595)
	return start.bezier_interpolate(Vector2(205,peak),Vector2(295,peak-92),Vector2(416,1001),u)

func mage_header_center():
	return (HUD_BOTTOM+gem_board().position.y-20.0)*.5

func spell_center():
	return Vector2(360,mage_header_center()+198+300*smoothstep(.43,.95,finish_progress()))

func charge_y():
	return 1113.0-160.0*smoothstep(.08,1.0,finish_progress())

func advance_finish(dt):
	finish_time+=dt
	if flourish:
		if practice and k==0: flourish.modulate.a=1.0-smoothstep(.67,.76,finish_progress())
		flourish.queue_redraw()
	if k==3 and flight_progress>0 and not practice:
		# Keep closing the distance through the reveal, stopping short of contact.
		follow_arrow(lerpf(SHOT_HANDOFF,.87,minf(1,finish_time/BLEND_TIME)),dt)
	elif k==1:
		t+=dt
		pose_left=maxf(0,pose_left-dt)
		lane_x=lerpf(finish_lane,1.0,smoothstep(0.0,.75,finish_progress()))
	elif k==2:
		t+=dt
		flight_scroll+=dt*1.65
		for o in items: o[0]-=dt*950
		fx.track(self,dt)
	elif k in [0,4,5]:
		t+=dt
	if not practice:
		self_modulate.a=1.0-smoothstep(0.0,.18,finish_time)
		gauge.modulate.a=self_modulate.a

func return_to_map(focus,speed):
	if not stage:
		hide()
		return
	returning=true
	stage.restore_world()
	scene_image.material.set_shader_parameter("focus",focus/Vector2(720,1400))
	var elapsed=finish_time
	return_tween=create_tween()
	return_tween.tween_method(func(u):
		var dt=maxf(0,elapsed+u*BLEND_TIME-finish_time)
		fx.tick(dt)
		advance_finish(dt)
		stage.render_game(self)
		scene_image.material.set_shader_parameter("progress",u)
		flourish.modulate.a=1.0-smoothstep(.0,.65,u)
		queue_redraw(),0.0,1.0,BLEND_TIME/speed)
	return_tween.tween_callback(hide)

func award(p,n=1):
	if result>=0:
		return
	var previous=grade()
	score=mini(GOALS[k].back(),score+n)
	flash=.25
	pulse_col=MINT
	var pitch=1.0+mini(score-1,10)*.025
	if k==5:
		pitch=[1.0,1.125,1.25,1.5][(next_beat-1)%4]
	cue.emit(REWARDS[k],pitch)
	fx.scored(self,p)
	if stage: stage.reward(self)
	if grade()>previous:
		if k==5 and grade()<3: tighten_hearts(1.25 if grade()==1 else 1.75)
		fx.ding()
		if grade()<3 and k not in [3,5]:
			cue.emit("point",1.0+.16*grade())
	if score==GOALS[k].back():
		stop()

func spawn_slice():
	var count=wave_sizes[spawned]
	# Generate a formation around its apex, where the player sees and cuts it.
	var axis=Vector2.RIGHT.rotated(rng.randf_range(-1.15,1.15))
	var spacing=rng.randf_range(119,174)
	var extent=axis.abs()*spacing*(count-1)*.5
	var apex=Vector2(rng.randf_range(84+extent.x,636-extent.x),rng.randf_range(445,785))
	var launch_y=1120.0 if spawned==0 else 1220.0
	var rise=sqrt(2.0*1015.0*(launch_y-apex.y))
	var drift=rng.randf_range(-68,68)
	for i in count:
		var offset=axis*((i-(count-1)*.5)*spacing)
		var bend=axis.orthogonal()*rng.randf_range(-19,19)
		var point=Vector2(apex.x-drift*rise/1015.0,launch_y)+offset+bend
		items.append([point,Vector2(drift,-rise),rng.randi_range(0,2)])
	if spawned in [1,2,4]:
		var side=1 if apex.x>360 else -1
		var x=62 if side==1 else 658
		items.append([Vector2(x,1230),Vector2(side*rng.randf_range(8,29),-rise+rng.randf_range(-100,60)),-1])
	spawned+=1
	next_spawn+=.98 if normal_reached() else 1.16

func begin_swipe(p):
	swipe_hits=0
	swipe_left=SWIPE_TIME
	swipe_length=0
	swipe_axis=Vector2.ZERO
	trail.clear()
	trail.append([p,.16])

func slice(a,b):
	var delta=b-a
	if swipe_left<=0 or result>=0 or delta.length()<1: return
	if swipe_axis==Vector2.ZERO:
		swipe_axis=delta.normalized()
		if stage and swipe_length==0: stage.swing(self)
	elif swipe_axis.dot(delta.normalized())<-.3:
		swipe_left=0
		return
	swipe_length+=delta.length()
	if swipe_length>930:
		b-=delta.normalized()*(swipe_length-930)
		swipe_left=0
	trail.append([b,.16])
	var hits=[]
	for o in items.duplicate():
		var p=Geometry2D.get_closest_point_to_segment(o[0],a,b)
		var radius=52.0 if o[2]<0 else (slice_size()-11)*.5
		if p.distance_to(o[0])<radius+skill*2:
			hits.append(o)
	hits.sort_custom(func(left,right): return (left[0]-a).dot(delta)<(right[0]-a).dot(delta))
	for o in hits:
		items.erase(o)
		if o[2]<0:
			flawless=false
			swipe_left=0
			combo=0
			score=maxi(GOALS[k][1] if normal_reached() else 0,score-2)
			fx.obstacle_hit(o[0])
			sound.emit("impact")
			break
		swipe_hits+=1
		combo=swipe_hits
		combo_time=.47
		fx.slash(o[0],delta,SHIELD_COLORS[o[2]])
		award(o[0],mini(3,swipe_hits))
		if result>=0: break

func gem_board():
	var extent=Vector2.ONE*GEM_CELL*6
	var center=Vector2(360,(HUD_BOTTOM+1400.0+bleed.y)*.5)
	return Rect2(center-extent*.5,extent)

func gem_idx(p):
	var board=gem_board()
	if not board.has_point(p): return -1
	var cell=Vector2i((p-board.position)/GEM_CELL)
	return cell.x+6*cell.y

func gem_pos(i):
	return gem_board().position+(Vector2(i%6,floori(i/6.0))+Vector2(.5,.5))*GEM_CELL

func exchange(p):
	if picked<0:
		picked=gem_idx(p)
	var dest=gem_idx(p)
	if dest<0 or dest==picked or picked<0:
		return
	swapped=true
	fx.drops.clear()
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
	sound.emit("step")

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
	# A single lucky cascade cannot skip the harder finishing swaps.
	var credit=FINISH_SWAP_CAP if normal_reached() else SWAP_CAP
	for round_idx in 12:
		var group=matches()
		if not group:
			if round_idx==0:
				flawless=false
				fx.fail(pointer)
				cue.emit("step",.65)
			break
		combo+=1
		var boost=false
		var centroid=Vector2.ZERO
		if round_idx==0: matched_gems.clear()
		for i in group:
			if matched_gems.size()<18: matched_gems.append([gem_pos(i),gems[i]])
			boost=boost or gems[i]==player.e
			centroid+=gem_pos(i)
			fx.burst(gem_pos(i),GEM[gems[i]],9,.83)
			fx.wave(gem_pos(i),GEM[gems[i]],60,.22,7)
			gems[i]=-1
		# Continue clearing and refilling even after this drag spends its credit.
		var points=mini(credit,group.size()+int(boost)+round_idx)
		if points>0:
			award(centroid/group.size(),points)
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
				stack.push_front(rng.randi_range(0,4))
			for row in 6:
				gems[row*6+col]=stack[row]
		if result>=0:
			break

func tighten_hearts(rate):
	# Keep every heart already on screen on its original trajectory.
	for i in range(maxi(1,next_beat),note_times.size()):
		var due=note_times[i-1]+.5/rate
		if (due-t)*HEART_SPEED>HEART_APPROACH:
			note_times[i]=due

func beat_time(i):
	return note_times[clampi(i,0,note_times.size()-1)]

func healer_tempo():
	for i in range(1,note_times.size()):
		if t<note_times[i]: return .5/(note_times[i]-note_times[i-1])
	return .5/(note_times[-1]-note_times[-2])

func beat_window():
	var i=clampi(next_beat,1,note_times.size()-1)
	return (.115+skill*.009)*(note_times[i]-note_times[i-1])/.5

func heart_offset(i):
	return (beat_time(i)-t)*HEART_SPEED

func wrong_beat(pad):
	flawless=false
	last_pad=pad
	pulse_col=CORAL
	flash=.15
	fx.fail(Vector2(360,PAD_Y[pad]))
	cue.emit("step",.65)

func pulse(pad):
	if result>=0 or next_beat>=GOALS[5].back():
		return
	if absf(t-beat_time(next_beat))<=beat_window():
		var expected=rhythm[next_beat]
		next_beat+=1
		if pad==expected:
			last_pad=pad
			award(Vector2(360,PAD_Y[pad]))
		else:
			wrong_beat(pad)
		if next_beat==GOALS[5].back(): stop()
	elif t>.38:
		wrong_beat(pad)

func gesture(pos):
	var d=pos-press
	if swiped or d.length()<43:
		return
	swiped=true
	if absf(d.x)>absf(d.y):
		lane=clampi(lane+signi(int(d.x)),0,2)
	else:
		pose=1 if d.y<0 else -1
		pose_left=.57+skill*.028
		jumps+=1
	fx.action=.24
	fx.burst(Vector2(360+(lane_x-1)*202,1093),Color("ffe3ad"),9,.52,"dust",Vector2(0,70))
	cue.emit("hoof",1.15 if pose==1 else (.82 if pose==-1 else 1.0))
	press=pos

func begin_round():
	if not started and k==5 and not entering:
		on_beat_start.emit()
	started=true

func volley_x(tree_x):
	return FLIER_X+(tree_x-FLIER_X)*VOLLEY_RATE

func volley_position(tree_x,goal_y,spread=0.0):
	if tree_x<=VOLLEY_READY:
		return Vector2(volley_x(tree_x),goal_y)
	var u=clampf((VOLLEY_START-tree_x)/(VOLLEY_START-VOLLEY_READY),0,1)
	var end=Vector2(volley_x(VOLLEY_READY),goal_y)
	var rise=lerpf(FAN_ORIGIN.y,goal_y,.74)-48
	return FAN_ORIGIN.bezier_interpolate(Vector2(479+225*spread,rise),end+Vector2(126+65*spread,0),end,u)

func flap():
	vy=-FLAP_SPEED
	fx.action=.18
	if stage: stage.hero.play("Jump_Start",.23)
	fx.burst(Vector2(120,y+33),MILK,6,.48,"shard",Vector2(-188,86))
	cue.emit("wing",.98+.009*score)

func fire(endpoint):
	if shot or not down or result>=0: return
	# Freeze both positions at release. Charge only changes the grade and timing.
	aim=endpoint
	down=false
	ball=LAUNCH
	flight_time=0
	shot=true
	if stage:
		stage.hero.play("Ranged_Bow_Release",.34)
		stage.other.process_mode=Node.PROCESS_MODE_DISABLED
	fx.action=.22
	fx.history.clear()
	fx.history.append([LAUNCH,0.0])
	fx.wave(LAUNCH,MILK,69,.21,6)
	sound.emit("release")

func arrow_visible():
	return shot or (not practice and result>=0 and flight_progress>0)

func follow_arrow(u,dt):
	flight_progress=u
	ball=aim if u>=1.0 else LAUNCH.lerp(aim,u)
	# Dolly along the frozen shot. The camera never feeds back into scoring.
	var follow=smoothstep(0.0,1.0,u)
	follow_zoom=1.0+follow*(1.34 if shot_range==2 else 1.81)
	# Zoom around the opponent's release position so it stays on the same pixel.
	follow_center=goal.lerp(Vector2(360,700),1.0/follow_zoom)
	fx.track(self,dt)

func update_archery(dt):
	if not shot:
		goal_phase+=dt*1.32
		update_goal()
		if down: hold_time+=dt
		return
	flight_time+=dt
	var duration=.56+.08*(shot_range-2)+.06*(1.0-power())
	var end=1.0 if practice else SHOT_HANDOFF
	follow_arrow(minf(end,flight_time/duration),dt)
	if flight_progress<end: return
	shot=false
	var points=shot_grade()
	# Only Practice has a local impact. In battle the map owns the hit and reaction.
	if not practice:
		score=points
	elif points:
		award(aim,points)
	else:
		fx.fail(aim)
		cue.emit("impact",.78)
	stop()

func move_gem_cursor(dir):
	var p=gem_pos(gem_cursor)+dir*GEM_CELL
	var idx=gem_idx(p)
	if idx<0:
		return
	gem_cursor=idx
	pointer=p
	if picked>=0:
		exchange(p)

func keyboard_slice():
	var left=cursor-Vector2(91,-19)
	var right=cursor+Vector2(91,-19)
	begin_swipe(left)
	slice(left,right)
	swipe_axis=Vector2.ZERO

func use_key(event):
	var key=event.physical_keycode if event.physical_keycode!=0 else event.keycode
	if not event.pressed:
		if k==0 and keyboard and key==KEY_SPACE: swipe_left=0
		if k==3 and keyboard and key==KEY_SPACE and keys.has(key):
			fire(aim)
		keys.erase(key)
		if repeat_key==key:
			repeat_key=0
		return
	if event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	if key!=KEY_SPACE and not DIRECTIONS.has(key):
		return
	if k==2 and key not in [KEY_SPACE,KEY_W]:
		return
	if k==5 and key not in [KEY_W,KEY_S,KEY_SPACE]:
		return
	if down and not (keyboard and k==3):
		return
	if k==3 and shot: return
	keys[key]=true
	keyboard=true
	begin_round()
	var dir=DIRECTIONS.get(key,Vector2.ZERO)
	match k:
		0:
			if key==KEY_SPACE:
				keyboard_slice()
		1:
			swiped=false
			press=Vector2.ZERO
			gesture((Vector2.UP if key==KEY_SPACE else dir)*60)
		2: flap()
		3:
			if key==KEY_SPACE:
				if not down: charge_at(aim)
			else:
				move_aim(dir*6.0)
				repeat_delay=.095
		4:
			if key==KEY_SPACE:
				repeat_key=0
				if picked<0:
					picked=gem_cursor
					pointer=gem_pos(picked)
					sound.emit("step")
				else:
					cascade()
			else:
				move_gem_cursor(dir)
				repeat_key=key
				repeat_delay=.23
		5:
			if key!=KEY_SPACE: pulse(0 if key==KEY_W else 1)
	queue_redraw()

func keyboard_tick(dt):
	var axis=Vector2.ZERO
	for key in keys:
		axis+=DIRECTIONS.get(key,Vector2.ZERO)
	axis=axis.normalized()
	repeat_delay-=dt
	match k:
		0:
			var old=cursor
			cursor=(cursor+axis*1130*dt).clamp(Vector2(12,167),Vector2(708,1365))
			if keys.has(KEY_SPACE) and old!=cursor:
				slice(old,cursor)
		3:
			if not shot and repeat_delay<=0:
				move_aim(axis*445*dt)
		4:
			if repeat_key!=0 and repeat_delay<=0:
				move_gem_cursor(DIRECTIONS[repeat_key])
				repeat_delay=.105

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		if k==0:
			down=false
			swipe_left=0
		if k==3 and down:
			down=false
			hold_time=0
			if stage and is_instance_valid(stage.hero): stage.hero.play("Ranged_Bow_Idle")
		keys.clear()
		repeat_key=0

func practice_controls(event):
	var leave=event.is_action_pressed("ui_cancel")
	var again=event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_R
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var p=event.position
		if k==3 and not started and RANGE_BUTTON.has_point(p):
			practice_range=5-shot_range
			start(player,victim,true)
			get_viewport().set_input_as_handled()
			sound.emit("select")
			return true
		if p.y<HUD_BOTTOM and p.x<154:
			leave=p.x<77
			again=not leave
		elif result>=0 and pause_time<.12:
			leave=Rect2(112,815,236,96).has_point(p)
			again=Rect2(372,815,236,96).has_point(p)
	if not leave and not again: return false
	get_viewport().set_input_as_handled()
	if leave:
		done.emit(result)
	else:
		start(player,victim,true)
		sound.emit("go")
	return true

func _input(event):
	if not visible or not player: return
	if event is InputEventMouse: event=make_input_local(event)
	if practice and practice_controls(event): return
	if result>=0:
		return
	if event is InputEventKey:
		use_key(event)
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			if k==3 and (shot or down): return
			if keyboard and k==4 and picked>=0:
				cascade()
				if result>=0:
					return
			keyboard=false
			keys.clear()
			repeat_key=0
			begin_round()
			swiped=false
			down=true
			pointer=event.position
			press=pointer
			match k:
				0: begin_swipe(pointer)
				2: flap()
				3: charge_at(pointer)
				4: picked=gem_idx(pointer)
				5: pulse(0 if pointer.y<700 else 1)
		elif down and not keyboard:
			if k==3: fire(event.position)
			down=false
			match k:
				0:
					slice(pointer,event.position)
					swipe_left=0
				1: gesture(event.position)
				4: cascade()
	elif event is InputEventMouseMotion and down and not keyboard:
		match k:
			0: slice(pointer,event.position)
			1: gesture(event.position)
			3: aim=event.position
			4: exchange(event.position)
		pointer=event.position

func _process(dt):
	if not visible or not player or returning:
		return
	if entering:
		advance_entry(dt)
		update_gauge()
		return
	update_round(dt)
	update_gauge()
	if stage and visible and (started or result>=0 or k>=4) and not returning:
		stage.render_game(self)

func update_round(dt):
	if not visible:
		return
	queue_redraw()
	fx.tick(dt)
	flash=maxf(0,flash-dt)
	if result>=0:
		pause_time-=dt
		if practice:
			if finish_time<FINISH_LENGTH[k]:
				advance_finish(minf(dt,FINISH_LENGTH[k]-finish_time))
			pause_time=maxf(0,pause_time)
			return
		advance_finish(dt)
		if pause_time<=0:
			done.emit(result)
			if not returning: hide()
		return
	if not started:
		return
	if keyboard:
		keyboard_tick(dt)
		if result>=0:
			return
	var step=dt*pace_multiplier()
	t+=step
	match k:
		0:
			swipe_left=maxf(0,swipe_left-dt)
			combo_time=maxf(0,combo_time-dt)
			for a in trail:
				a[1]-=dt
			trail=trail.filter(func(a):return a[1]>0)
			if t>=next_spawn and spawned<wave_sizes.size():
				spawn_slice()
			for o in items.duplicate():
				o[0]+=o[1]*dt+Vector2(0,507.5*dt*dt)
				o[1].y+=dt*1015
				if o[0].y>1410:
					if o[2]>=0:
						flawless=false
						combo=0
					items.erase(o)
			if not items and spawned==wave_sizes.size():
				stop()
		1:
			lane_x=lerpf(lane_x,float(lane),1.0-exp(-step*17))
			pose_left=maxf(0,pose_left-step)
			if pose_left<=0:
				if pose==1:
					fx.burst(Vector2(360+(lane_x-1)*202,1110),MILK,11,.61,"dust")
					cue.emit("hoof",.82)
				pose=0
			if items and t>=items[0][0]:
				var o=items.pop_front()
				var obstacle=o[1]
				var blocked=lane in obstacle if obstacle is Array else pose!=(1 if obstacle=="jump" else -1)
				if blocked:
					sound.emit("impact")
					fx.obstacle_hit(Vector2(360+(lane-1)*202,1030))
					combo=0
					stop()
				else:
					passed_row=o
					passed_at=fx.clock
					award(Vector2(360+(lane-1)*202,1040))
					combo+=1
			if not items:
				stop()
		2:
			var previous_vy=vy
			vy=minf(FALL_LIMIT,vy+step*GRAVITY)
			y+=(previous_vy+vy)*.5*step
			fx.track(self,dt)
			var distance=step*FLIGHT_SPEED
			flight_scroll+=distance/FLIGHT_SPEED
			for o in items:
				o[0]-=distance
				if o[0]< -145: continue
				var volley=volley_x(o[0])
				if o[0]<=VOLLEY_START and o[0]+distance>VOLLEY_START:
					cue.emit("release",1.27)
				var above=volley<FLIER_X+GATE_HALF and volley+distance*VOLLEY_RATE>FLIER_X-GATE_HALF and y<o[1]-o[2]*.5+30
				# Test the rider against the projected taper of the fixed-size pine.
				var tip=course_screen(Vector2(o[0],o[1]+o[2]*.5))
				var scale_at_gate=FLIGHT_DISTANCE/(FLIGHT_DISTANCE+course_depth(o[0]))
				var dx=maxf(0,absf(tip.x-FLIER_X)-24)/scale_at_gate
				var slope=dx*1.42+maxf(0,dx-81)*2.15
				var below=dx<132 and y>tip.y-30+slope*scale_at_gate
				if above or below:
					fx.obstacle_hit(Vector2(157,y))
					sound.emit("impact")
					stop()
					return
				if o[0]<FLIER_X-GATE_HALF and not o[3]:
					o[3]=true
					award(Vector2(157,y))
			if y<185 or y>1240:
				fx.obstacle_hit(Vector2(157,y))
				sound.emit("impact")
				stop()
		3: update_archery(dt)
		5:
			while next_beat<GOALS[5].back() and t>beat_time(next_beat)+beat_window():
				wrong_beat(rhythm[next_beat])
				next_beat+=1
			if next_beat==GOALS[5].back():
				stop()
	if t>=LIMITS[k]+(skill*.16 if k==4 else 0) and not (k==3 and shot):
		if k==4 and picked>=0:
			cascade()
		stop()

func course_depth(x):
	return (x-FLIER_X)*FLIGHT_SLOPE

func course_screen(p):
	var center=Vector2(360,700)
	return center+(p-center)*FLIGHT_DISTANCE/(FLIGHT_DISTANCE+course_depth(p.x))

func draw_flight():
	if result>=0: return
	var next_gate=true
	for o in items:
		if o[3] or o[0]<=VOLLEY_READY: continue
		var upcoming=next_gate
		next_gate=false
		if o[0]>1100: continue
		var ceiling=o[1]-o[2]*.5
		var pulse=(.5-.5*cos(fx.clock*TAU*2.1)) if upcoming else 0.0
		var tint=Color("ff9c40").lerp(Color("ffdb80"),pulse) if upcoming else Color("eadfc3")
		var scale_at_gate=FLIGHT_DISTANCE/(FLIGHT_DISTANCE+course_depth(o[0]))
		var mark_size=(1.0+.26*pulse)*scale_at_gate
		for i in 4:
			var point=course_screen(Vector2(o[0]+(i-1.5)*26,ceiling))
			# The dot touches the lower edge of the future arrow fan.
			var top=point-Vector2(0,20*mark_size)
			var end=point-Vector2(0,8*mark_size)
			draw_line(top,end,INK,8.5*mark_size,true)
			draw_line(top,end,tint,4.8*mark_size,true)
			draw_circle(point,4.5*mark_size,INK,true,-1,true)
			draw_circle(point,2.8*mark_size,tint,true,-1,true)

# q is zero at the crest and one at the rider. Negative q is the far
# slope, where the road occludes everything below the skyline.
func road_depth(q):
	return .5*q*(1.0+q)

func road_surface(q,x=360.0):
	var drop=CREST_DROP*pow((x-360.0)/360.0,2)
	if q<0: return ROAD_HORIZON+drop+q*q*2400.0
	return ROAD_HORIZON+drop+(ROAD_RUN-drop)*q*q

func road_width(depth):
	return lerpf(LANE_WIDTH.x,LANE_WIDTH.y,depth)

func draw_runner():
	if result>=0: return
	for o in items:
		var q=1-(o[0]-t)/APPROACH
		if q<0 or o[1] is Array: continue
		var depth=road_depth(q)
		var s=.35+depth*.65
		var d=1 if o[1]=="duck" else -1
		var h=road_surface(q)-(159 if d==1 else 49)*s
		var x=360
		disk(x,h,38*s,INK)
		disk(x,h,33*s,Color("298acc") if d==1 else CORAL)
		stroke([Vector2(x-16*s,h-7*d*s),Vector2(x,h+10*d*s),Vector2(x+16*s,h-7*d*s)],MILK,7*s)

func draw_bow():
	if result>=0 or shot: return
	var r=attack_radius()
	var color=RESULT_COLORS[current_grade()]
	draw_arc(goal,r,0,TAU,72,Color(NAVY,.75),9,true)
	draw_arc(goal,r,0,TAU,72,color,5,true)
	if not (down or keyboard): return
	for i in 4:
		var dir=Vector2.RIGHT.rotated(i*PI*.5)
		var ends=[aim+dir*12,aim+dir*34]
		stroke(ends,INK,9)
		stroke(ends,color,4)
	draw_circle(aim,6,INK)
	draw_circle(aim,3,MILK)
	if down:
		# Echo the meter just above the fingertip, outside the center rings.
		draw_arc(aim,105,-2.22,-.92,32,Color(INK,.76),11,true)
		draw_arc(aim,105,-2.22,-2.22+1.30*charge_fraction(),32,color,6,true)

func draw_power():
	if practice and not started:
		box(RANGE_BUTTON.position.x+5,RANGE_BUTTON.position.y+4,RANGE_BUTTON.size.x-6,RANGE_BUTTON.size.y-11,INK,15)
	icon("target",178,94,.65,MILK)
	text_at(shot_range,215,94,30,MILK)

func draw_slice():
	for o in items:
		if o[2]<0:
			icon("miss",o[0].x,o[0].y,1.08,CORAL)
	for i in range(1,trail.size()):
		var points=[trail[i-1][0],trail[i][0]]
		stroke(points,Color(RESULT_COLORS[current_grade()],.78),trail[i][1]*145)
		stroke(points,MILK,trail[i][1]*71)
	if combo>0 and combo_time>0:
		var size=roundi(55+fx.pop*56)
		var label="×%d"%combo
		text_at(label,360,300,size,INK)
		text_at(label,360,296,size,MILK)
	if keyboard:
		var line=[cursor-Vector2(91,-19),cursor+Vector2(91,-19)]
		stroke(line,INK,13)
		stroke(line,GOLD if swipe_left>0 else MILK,7)
		draw_arc(cursor,21,0,TAU,28,INK,5,true)
		draw_arc(cursor,21,0,TAU,28,MILK,2,true)

func draw_puzzle():
	for i in 36:
		var p=gem_pos(i)
		if picked==i:
			draw_arc(p,44,0,TAU,36,MILK,4,true)
			p=pointer
		else:
			p.y+=fx.fall_offset(i)
		icon(["0","1","2","star","shield"][gems[i]],p.x,p.y,.82,MILK)
	if keyboard:
		var p=gem_pos(gem_cursor)
		var rect=Rect2(p-Vector2(48,48),Vector2(96,96))
		draw_rect(rect,GOLD if picked>=0 else MILK,false,6,true)
	if combo>=2:
		text_at("×"+str(combo),360,gem_board().end.y+110,roundi(50+fx.pop*53),SUN)

func draw_pulse():
	# Each half of the screen is a touch target. Hearts cross the white
	# center line in sync with the music.
	for pad in 2:
		var y_pad=PAD_Y[pad]
		var active=next_beat<GOALS[5].back() and pad==rhythm[next_beat]
		var accent=GOLD if active else Color("518691")
		if pad==last_pad and flash>0: accent=pulse_col
		var distance=absf(beat_time(next_beat)-t)
		var power=clampf(1-distance/.24,0,1) if active else 0.0
		box(55,y_pad-81,610,162,accent,42)
		box(61,y_pad-75,598,150,Color("164155") if active else Color("133747"),37)
		var zone=beat_window()*HEART_SPEED
		box(360-zone,y_pad-70,zone*2,140,Color(accent,.28+power*.37),16)
		for side in [-1,1]:
			var x_mark=360+side*zone
			stroke([Vector2(x_mark,y_pad-50),Vector2(x_mark,y_pad+50)],Color(accent,.7),4)
		var d=-1 if pad==0 else 1
		var tip=Vector2(360,y_pad+d*(99+power*11))
		stroke([tip+Vector2(-23,0),tip+Vector2(0,15*d),tip+Vector2(23,0)],accent,10)
		stroke([Vector2(360,y_pad-54),Vector2(360,y_pad+54)],MILK,5)
		if keyboard or (not started and OS.has_feature("pc")):
			text_at("W" if not pad else "S",110,y_pad,36,accent)
		for i in range(next_beat,GOALS[5].back()):
			if rhythm[i]!=pad: continue
			var offset=heart_offset(i)
			if offset>HEART_APPROACH: break
			var p=Vector2(360+offset,y_pad)
			var radius=30+power*8 if i==next_beat else 26
			var color=GOLD if i==next_beat else Color("89d7cb")
			for layer in 2:
				var r=radius+(5 if layer==0 else 0)
				var tint=INK if layer==0 else color
				for side in [-1,1]:
					draw_circle(p+Vector2(side*.44,-.23)*r,r*.57,tint,true,-1,true)
				shape([p+Vector2(-.94,.05)*r,p+Vector2(.94,.05)*r,p+Vector2(0,1.02)*r],tint)
			draw_circle(p+Vector2(-.48,-.4)*radius,5,MILK)
	if flash>0 and last_pad>=0:
		icon("heal" if pulse_col==MINT else "miss",360,PAD_Y[last_pad],1.6,pulse_col)

func _draw():
	if not visible or not player:
		return
	if k==3 and flight_progress>0:
		draw_set_transform(Vector2(360,700)-follow_center*follow_zoom,0,Vector2.ONE*follow_zoom)
	fx.draw_speed(self)
	fx.draw_trail(self)
	if result<0:
		match k:
			0: draw_slice()
			1: draw_runner()
			2: draw_flight()
			3: draw_bow()
			4: draw_puzzle()
			5: draw_pulse()
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	if bleed.y>0: box(0,1400,720,bleed.y,NAVY)
	box(0,-bleed.x,720,HUD_BOTTOM+bleed.x,MILK)
	if practice:
		for i in 2:
			box(9+i*71,39,64,69,Color("e2eee8"),19)
		icon("back",41,73,.98,INK)
		icon("retry",112,73,.94,INK)
	else:
		avatar(player.k,player.e,77,73,.95)

	var duration=LIMITS[k]+(skill*.16 if k==4 else 0)
	box(156,36,508,12,Color("d8e4dd"),6)
	var pushing=normal_reached() and flawless and result<0
	box(156,36,508*(1-t/duration),12,GOLD if pushing else MINT,6)
	box(156,54,508,78,NAVY,22)
	if k==3:
		draw_power()
	else:
		text_at(score,198,92,40,MILK)
	var tier=current_grade()
	icon(["miss","shield","heal" if k==5 else "sword","star"][tier],605,93,.92,RESULT_COLORS[tier])
	if practice and not started:
		if OS.has_feature("pc"):
			box(40,1227,640,132,NAVY,33)
			text_at(CUES[k],360,1269,28,MILK)
			text_at(PC_CUES[k],360,1318,24,ICE)
		else:
			box(53,1244,614,98,NAVY,33)
			text_at(CUES[k],360,1291,29,MILK)
	if practice and result>=0:
		var age=.17-pause_time
		if age<=0: return
		var progress=clampf(age/.14,0,1)
		var offset=pow(1-progress,3)*90-sin(progress*PI)*17
		var accent=RESULT_COLORS[result]
		box(0,HUD_BOTTOM,720,1400-HUD_BOTTOM,Color(NAVY,.32*progress))
		if result==3:
			for i in 18:
				var ray=Vector2.RIGHT.rotated(TAU*i/18+age*.46)
				var mid=Vector2(360,696+offset)
				var extent=240+progress*(175+62*sin(i*38))
				shape([mid+ray*42,mid+ray*extent-ray.orthogonal()*19,mid+ray*extent+ray.orthogonal()*19],Color(GOLD,.28*(1-age)))
		box(112,627+offset,496,157,accent,42)
		box(112,618+offset,496,157,MILK,42)
		disk(211,696+offset,49,accent)
		icon(["miss","shield","heal" if k==5 else "sword","star"][result],212,696+offset,1.46+.25*sin(progress*PI),INK)
		text_at(RESULT_NAMES[result],414,691+offset,46,INK)
		if practice:
			box(112,815,236,96,MILK,25)
			box(372,815,236,96,MINT,25)
			text_at("Practice",230,863,28,INK)
			text_at("Retry",490,863,28,INK)
