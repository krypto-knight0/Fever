extends "res://scripts/paint.gd"

# Full-size effects stay separate from the fading controls. Their positions
# follow the same normalized animation clock as the 3D stage.
func _draw():
	var g=get_parent()
	if not g or g.result<0: return
	var u=g.finish_progress()
	if u<=0 or u>=1: return
	var color=ELEMENT[g.player.e]
	match g.k:
		0:
			# The close-up shows the lead-in. Only Practice completes the arc here.
			var sweep=smoothstep(.22,.78,u) if g.practice else .46*smoothstep(.28,.69,u)
			if sweep<=.01: return
			var arc=PackedVector2Array()
			for i in 19:
				var t=lerpf(maxf(0,sweep-.55),sweep,i/18.0)
				arc.append(Vector2(321,1238).bezier_interpolate(Vector2(322,930),Vector2(438,742),Vector2(656,820),t))
			draw_polyline(arc,Color(color,.33),55,true)
			draw_polyline(arc,color.lightened(.24),24,true)
			draw_polyline(arc,MILK,9,true)
			icon("star",arc[-1].x,arc[-1].y,1.42,MILK)
		4:
			for i in g.matched_gems.size():
				var gem=g.matched_gems[i]
				var points=PackedVector2Array()
				for j in 9:
					var t=maxf(0,u-.014*(8-j))
					var f=smoothstep(.012*i,.56+.009*i,t)
					var swirl=Vector2.RIGHT.rotated(i*2.4+f*3.6)
					points.append(gem[0].lerp(g.spell_center(),f)+swirl*111*sin(f*PI))
				if points[0].distance_to(points[-1])>5:
					draw_polyline(points,Color(g.GEM[gem[1]],.47),9,true)
					draw_polyline(points,Color(MILK,.7),3,true)
			for i in 20:
				var a=i*2.4+.7*u
				var q=g.spell_center()+Vector2.RIGHT.rotated(a)*(86+fposmod(i*59.0-u*620,559))
				icon("star",q.x,q.y,.32+.24*sin(i+u*8),Color(MILK,.68*sin(PI*u)))
			var glow=smoothstep(.24,.61,u)
			if glow<=0: return
			var p=g.spell_center()
			var r=(36+85*glow)*(.5 if g.result==0 else 1.0)
			draw_circle(p,r*1.43,Color(color,.19*glow))
			for j in 6:
				var a=TAU*j/6+u*3
				draw_arc(p,r,a,a+.82,18,Color(color.lightened(.53),glow),6,true)
				var mark=p+Vector2.RIGHT.rotated(a)*r
				icon("star",mark.x,mark.y,.6*glow,MILK)
			draw_arc(p,r*.81,0,TAU,64,Color(MILK,.88*glow),3,true)
			icon(str(g.player.e),p.x,p.y,1.55*glow,MILK)
		5:
			var bloom=smoothstep(.16,.74,u)
			if bloom<=0: return
			var p=Vector2(479,674)
			var tint=MINT if g.result>0 else ICE
			draw_circle(p,152*bloom,Color(tint,.21))
			draw_arc(p,152*bloom,0,TAU,68,Color(tint.lightened(.28),.93),7,true)
			for i in 9:
				var q=p+Vector2.RIGHT.rotated(i*TAU/9-u*.65)*(100+61*bloom)
				icon("heal",q.x,q.y,.66*bloom,MILK)
