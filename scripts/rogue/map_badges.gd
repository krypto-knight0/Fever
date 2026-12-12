extends "res://scripts/paint.gd"

# The badges over a Rogue map's nodes. Each is drawn once for each step of the run, and
# then only moved as the map scrolls and the nodes rise and sink. It grows with its building.
const Overworld=preload("res://scripts/rogue/overworld.gd")
const KINDS={
	"camp":["Camp","Where this map begins.","camp",Color("6f8a3c")],
	"battle":["Battle","Win coins and a skill.","fight",Color("d9503f")],
	"treasure":["Treasure","A chest full of coins.","chest",Color("b9781c")],
	"event":["Mystery","It could be anything.","event",Color("7b6bc4")],
	"boon":["Shrine","A boost for the whole party.","star",Color("2b8fc4")],
	"shop":["Shop","Spend coins on skills.","shop",Color("2f9d74")],
	"boss":["Boss","The end of this map.","crown",Color("8d2f52")]}
var run
var overworld
var chosen=Vector2i(-1,-1)
var brackets=preload("res://scripts/map_brackets.gd").new()
var badges={}
var marked=[]
# A badge is drawn at its full size where a world unit has this many pixels.
const FULL=72.0

class Badge extends "res://scripts/paint.gd":
	var kind
	var tone
	var edge
	var ink
	var r
	func _draw():
		disk(0,4,r+3,Color(INK,.35))
		disk(0,0,r+4,edge)
		disk(0,0,r,tone)
		icon(kind,0,0,r/29.0,ink)

func _init():
	add_child(brackets)

func renew(for_run,picked,land):
	run=for_run
	overworld=land
	chosen=picked
	for p in badges: badges[p].queue_free()
	badges.clear()
	brackets.clear()
	marked=run.ahead(run.at)
	# What was passed by has none, and nor has the node under the hero.
	var open=run.nodes.keys().filter(func(p): return run.nodes[p]!="camp" and p!=run.at and (p in run.trail or p.y>run.at.y) and run.in_sight(p))
	# The nearest last, over the ones behind it.
	open.sort_custom(func(p,q): return p.y>q.y)
	for p in open:
		var kind=run.nodes[p]
		var done=p in run.trail
		var near=p in marked
		# Places behind the party, or that no road reaches any more, fade.
		var live=near or (not done and reachable(p))
		var badge=Badge.new()
		badge.kind="check" if done else KINDS[kind][2]
		badge.tone=KINDS[kind][3] if live else Color("7d8d92")
		badge.edge=SUN if p==chosen else (MILK if near or kind=="boss" else INK)
		badge.ink=MILK if live or done else Color("b9c4c4")
		badge.r=(40 if kind=="boss" else 27)+(5 if p==chosen else 0)
		add_child(badge)
		badges[p]=badge
	for p in marked: brackets.mark(Vector2.ZERO,SUN if p==chosen else MILK)
	place()

# Where a node's badge floats, and its tile lies, on the canvas.
func spot(p):
	return overworld.canvas_at(overworld.node_at(p)+Vector3.UP*overworld.badge_height(run,p))

func ground(p):
	return overworld.canvas_at(overworld.node_at(p)+Vector3(0,overworld.lift_of(p),.1))

func place():
	if not run: return
	for p in badges:
		badges[p].position=spot(p)
		var size=overworld.grown(run,p)
		badges[p].visible=size>.02
		badges[p].scale=Vector2.ONE*clampf(overworld.scale_at(overworld.node_at(p))/FULL,.5,1.1)*size
	for i in marked.size():
		var p=marked[i]
		var size=overworld.scale_at(overworld.node_at(p))/FULL
		brackets.sets[i].position=ground(p)
		# Lying on the ground, seen from this low.
		brackets.sets[i].scale=Vector2(size,size*.58)

# The node under a finger.
func node_under(pos):
	var nearest=null
	var least=74.0
	for p in badges:
		var off=pos.distance_to(Geometry2D.get_closest_point_to_segment(pos,ground(p),spot(p)))
		if off<least:
			least=off
			nearest=p
	return nearest

func reachable(p):
	var front=[run.at]
	while front:
		var next=[]
		for q in front:
			if q==p: return true
			if q.y>=p.y: continue
			for each in run.ahead(q):
				if each not in next: next.append(each)
		front=next
	return false
