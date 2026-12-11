extends MeshInstance3D

# Both trails share one transparent mesh. Opaque wings, the rider, and the
# volley write depth first, so their silhouettes cut through the ribbons.
const WHITE=Color("fffce4")
const DEPTH=2.18
# The enemy arrows' trails: a thin white line with a warm yellow edge.
const VOLLEY_COLORS=[Color("ffd95e"),Color("fffbe2")]
const VOLLEY_WIDTHS=[6.0,2.6]
const VOLLEY_PIECES=7
var ribbon=ImmediateMesh.new()
var active=false
var hoof_samples=[]
var hoof_distance=0.0
var hoof_time=0.0

func _ready():
	mesh=ribbon
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	material_override=preload("res://scripts/bloom.gd").shine(mat,1.5)

func vertex(p,c):
	ribbon.surface_set_color(c)
	ribbon.surface_add_vertex(Vector3((p.x-360)*.01,(700-p.y)*.01,DEPTH))

func strip(a,b,ra,rb,ca,cb):
	if not active:
		ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		active=true
	vertex(a-ra,ca)
	vertex(a+ra,ca)
	vertex(b-rb,cb)
	vertex(b-rb,cb)
	vertex(a+ra,ca)
	vertex(b+rb,cb)

func reset_hooves():
	hoof_samples.clear()
	hoof_distance=0.0
	hoof_time=0.0
	ribbon.clear_surfaces()
	active=false

# `power` is how strong the ribbon is, from 0 to 3.
func draw_hooves(g,feet,power):
	var now=g.fx.clock
	var tint=preload("res://scripts/element_aura.gd").color_of(g.player.e)
	var dt=now-hoof_time
	if dt>0:
		hoof_distance+=dt*(440+105*power)
		hoof_samples.append([feet,now,hoof_distance])
		hoof_time=now
	while not hoof_samples.is_empty() and now-hoof_samples.front()[1]>.43:
		hoof_samples.pop_front()
	ribbon.clear_surfaces()
	active=false
	for side in 2:
		for layer in 2:
			var previous=Vector2.ZERO
			var radius=Vector2.ZERO
			var color=Color.TRANSPARENT
			for i in hoof_samples.size():
				var sample=hoof_samples[i]
				var u=clampf(1.0-(now-sample[1])/.43,0,1)
				var p=sample[0][side]+Vector2.DOWN*(hoof_distance-sample[2])
				var across=Vector2.RIGHT if i==0 else previous.direction_to(p).orthogonal()
				if across.x<0: across=-across
				var width=(14+6*power)*sqrt(u)*(1.0 if layer==0 else .37)
				var edge=across*width
				var ink=Color(tint if layer==0 else tint.lightened(.58),u*(.73 if layer==0 else .95))
				if i>0: strip(previous,p,radius,edge,color,ink)
				previous=p
				radius=edge
				color=ink
	finish_frame()

# Clears last frame's ribbons. The flier's own wake is now its element's trail
# (element_trail.gd), so only the enemy volley draws here.
func begin_frame(_g):
	ribbon.clear_surfaces()
	active=false

func volley(g,x,goal_y,spread,p,tangent):
	# Sample the same arc as the moving model. Limit length in screen space
	# and fade in after the cluster separates at the right edge.
	var fade=smoothstep(0.0,53.0,g.VOLLEY_START-x)
	if fade<=0: return
	var step=10.0/maxf(1.0,tangent.length())
	var last=p-tangent.normalized()*33
	var normal=tangent.normalized().orthogonal()
	for i in VOLLEY_PIECES:
		var earlier=minf(g.VOLLEY_START,x+(4.3+i*1.3)*step)
		var point=g.volley_position(earlier,goal_y,spread)
		var across=point.direction_to(last).orthogonal()
		var a=1.0-float(i)/VOLLEY_PIECES
		var b=a-1.0/VOLLEY_PIECES
		for layer in 2:
			var width=VOLLEY_WIDTHS[layer]
			var opacity=fade*(.6 if layer==0 else .95)
			strip(last,point,normal*width*a,across*width*b,Color(VOLLEY_COLORS[layer],opacity*a),Color(VOLLEY_COLORS[layer],opacity*b))
		last=point
		normal=across
		if earlier==g.VOLLEY_START: break

func finish_frame():
	if active: ribbon.surface_end()
