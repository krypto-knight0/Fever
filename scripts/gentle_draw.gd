extends RefCounted

# Draws a busy view for the first time a few looks at a frame. A shader compiles when
# it's first drawn, on the same thread that shows the frames, so drawing a whole new
# scene at once would freeze the loading screen. Here each frame shows only as many
# new looks as it can without stalling.
const Bloom=preload("res://scripts/bloom.gd")
# A frame quicker than this has room for more new looks in the next. It's longer than
# a 60 Hz screen's wait between frames.
const QUICK_MS=24.0
const MOST=16
# Effects nearly stand still meanwhile, so none is over before it has been drawn.
const SLOW_TIME=.08
const LOOK_TRAITS=["transparency","shading_mode","blend_mode","cull_mode","depth_draw_mode","billboard_mode","billboard_keep_scale","vertex_color_use_as_albedo","vertex_color_is_srgb","emission_enabled","normal_enabled","rim_enabled","proximity_fade_enabled","no_depth_test","texture_filter","specular_mode"]
var seen={}
# What each node looked like when it was last checked, by its id.
var checked={}

# Every material a node draws or moves with.
static func looks_of(node):
	var looks=[node.material_override,node.material_overlay]
	if node is GPUParticles3D:
		looks.append(node.process_material)
		for i in node.draw_passes:
			var pass_mesh=node.get_draw_pass_mesh(i)
			if pass_mesh: for j in pass_mesh.get_surface_count(): looks.append(pass_mesh.surface_get_material(j))
	elif node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count(): looks.append(node.get_active_material(i))
	elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh and not node.material_override:
		for i in node.multimesh.mesh.get_surface_count(): looks.append(node.multimesh.mesh.surface_get_material(i))
	return looks.filter(func(look): return look!=null)

# What decides which shader a material compiles to.
static func kind(look):
	if look is ShaderMaterial: return look.shader
	var traits=[look.get_class()]
	if look is BaseMaterial3D:
		for key in LOOK_TRAITS: traits.append(look.get(key))
		traits.append(look.albedo_texture!=null)
	else: traits.append(look.get_instance_id())
	return traits

# Waits for one frame of what's under `top`, or for several if much of it is new.
# `progress` is told the share that's done.
func draw(top,progress=Callable()):
	# Whole hidden scenes are passed over, as there are a lot of them.
	var nodes=[]
	var lights=0
	for child in top.get_children():
		if not child is Node3D or not child.visible: continue
		if child is GeometryInstance3D: nodes.append(child)
		nodes.append_array(child.find_children("*","GeometryInstance3D",true,false))
		for light in child.find_children("*","OmniLight3D",true,false): if light.is_visible_in_tree(): lights+=1
	var groups={}
	for node in nodes:
		if not node.is_visible_in_tree() or node.layers==0: continue
		var state=[Bloom.on(),lights,node.material_override,node.material_overlay]
		var id=node.get_instance_id()
		if checked.get(id)==state: continue
		checked[id]=state
		var key=[Bloom.on(),mini(lights,2),node.get_class()]
		for look in looks_of(node): key.append(kind(look))
		if seen.has(key): continue
		if not groups.has(key): groups[key]=[]
		groups[key].append([node,node.layers])
	for key in groups: seen[key]=true
	if groups.size()>1:
		for group in groups.values(): for each in group: each[0].layers=0
		var pace=Engine.time_scale
		Engine.time_scale=SLOW_TIME
		var waiting=groups.values()
		var total=float(waiting.size())
		var count=1
		while not waiting.is_empty():
			for i in mini(count,waiting.size()):
				for each in waiting.pop_front(): if is_instance_valid(each[0]): each[0].layers=each[1]
			var start=Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var took=(Time.get_ticks_usec()-start)/1000.0
			count=mini(MOST,count*2) if took<QUICK_MS else maxi(1,count/2)
			if progress.is_valid(): progress.call(1.0-waiting.size()/total)
		Engine.time_scale=pace
	else: await RenderingServer.frame_post_draw
