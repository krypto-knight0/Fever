extends MeshInstance3D

# Both trails share one transparent mesh. Opaque wings, the rider, and the
# volley write depth first, so their silhouettes cut through the ribbons.
const WHITE=Color("fffce4")
const DEPTH=2.18
var ribbon=ImmediateMesh.new()
var active=false

func _ready():
	mesh=ribbon
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	material_override=mat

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

func begin_frame(g):
	ribbon.clear_surfaces()
	active=false
	var history=g.fx.history
	if history.size()<2: return
	var tint=g.ELEMENT[g.player.e].lightened(.21)
	var centers=PackedVector2Array()
	for i in history.size():
		var p=history[i][0]
		if i>0 and i+1<history.size():
			p=p*.5+(history[i-1][0]+history[i+1][0])*.25
		centers.append(p)
	for layer in 3:
		var previous=Vector2.ZERO
		var radius=Vector2.ZERO
		var color=Color.TRANSPARENT
		var base=[tint,tint.lightened(.12),WHITE][layer]
		var width=[27,16,6][layer]*(1+.21*g.fx.action/.18)
		for i in centers.size():
			var u=1.0-history[i][1]/.34
			var r=Vector2(0,width*sqrt(u))
			var p=centers[i]
			if layer==2: p.y+=sin(g.fx.clock*13-u*6)*4*(1-u)
			var c=Color(base,[.29,.91,1.0][layer]*sqrt(u))
			if i>0: strip(previous,p,radius,r,color,c)
			previous=p
			radius=r
			color=c
	for i in 7:
		var u=fposmod(i*.43-g.fx.clock*2.6,1)
		var p=centers[roundi(u*(centers.size()-1))]
		p.y+=(1 if i%2 else -1)*(11+18*(1-u)+4*sin(i+g.fx.clock*12))
		var r=sin(PI*u)*(5 if i%3 else 8)
		if r<.8: continue
		var c=Color(WHITE,.87)
		var a=Vector2(r,0)
		var b=Vector2(0,r*.65)
		strip(p-(a+b)*.5,p+(a+b)*.5,(a-b)*.5,(a-b)*.5,c,c)

func volley(g,x,goal_y,spread,p,tangent):
	# Sample the same arc as the moving model. Limit length in screen space
	# and fade in after the cluster separates at the right edge.
	var fade=smoothstep(0.0,53.0,g.VOLLEY_START-x)
	if fade<=0: return
	var step=10.0/maxf(1.0,tangent.length())
	var last=p-tangent.normalized()*33
	var normal=tangent.normalized().orthogonal()
	var colors=[Color("ffba54"),WHITE]
	for i in 5:
		var earlier=minf(g.VOLLEY_START,x+(4.3+i)*step)
		var point=g.volley_position(earlier,goal_y,spread)
		var across=point.direction_to(last).orthogonal()
		var a=1.0-i*.2
		var b=maxf(0,a-.2)
		for layer in 2:
			var width=6.0 if layer==0 else 2.5
			var opacity=fade*(.39 if layer==0 else .62)
			strip(last,point,normal*width*a,across*width*b,Color(colors[layer],opacity*a),Color(colors[layer],opacity*b))
		last=point
		normal=across
		if earlier==g.VOLLEY_START: break

func finish_frame():
	if active: ribbon.surface_end()
