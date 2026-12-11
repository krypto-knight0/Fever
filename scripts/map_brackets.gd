extends Node2D

# The pulsing corners around the tiles that matter on the map. Each corner is drawn
# once and then only moved, so the pulse never makes the map's canvas draw again.
class Corner extends "res://scripts/paint.gd":
	var tint=MILK
	func _draw():
		var points=[Vector2(-19,0),Vector2.ZERO,Vector2(0,-19)]
		stroke(points,Color("564f564d"),10)
		stroke(points,tint,6)

var sets=[]
var shown=0

func _init():
	show_behind_parent=true

func clear():
	shown=0
	for each in sets: each.hide()

func mark(at,color):
	if shown==sets.size():
		var made=Node2D.new()
		for x in [-1,1]:
			for y in [-1,1]:
				var corner=Corner.new()
				corner.scale=Vector2(x,y)
				made.add_child(corner)
		add_child(made)
		sets.append(made)
	var each=sets[shown]
	shown+=1
	each.position=at
	each.show()
	for corner in each.get_children():
		if corner.tint==color: continue
		corner.tint=color
		corner.queue_redraw()

func pulse(radius):
	for i in shown:
		for corner in sets[i].get_children(): corner.position=corner.scale*radius