extends RefCounted

const W = 7
const ROWS = 13
const CLASSES = ["Infantry","Cavalier","Flier","Archer","Mage","Healer"]
const ELEMENTS = ["Fire","Water","Thunder"]
const TERRAIN = ["Grass","Forest","Mountain","Water","Bridge"]
const DEF = [0,2,3,0,0]
const MOVE = [2,3,2,2,2,2]
const MIN = [1,1,1,2,1,1]
const MAX = [1,1,1,3,2,2]
const STATS = [[28,13,3,8,5,6],[26,14,3,7,4,5],[24,12,4,7,5,8],[22,13,3,4,5,7],[21,4,15,3,8,6],[23,4,13,5,8,8]]
const CENTER_ROW = ROWS >> 1
const START = [Vector2i(3,CENTER_ROW+2),Vector2i(1,CENTER_ROW+3),Vector2i(5,CENTER_ROW+3),Vector2i(3,CENTER_ROW+4)]
const FOES = [Vector2i(3,CENTER_ROW-1),Vector2i(1,CENTER_ROW-3),Vector2i(5,CENTER_ROW-3),Vector2i(3,CENTER_ROW-4)]
const DIR = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const NONE = Vector2i(-1,-1)
const MULT = [0.0,0.5,1.0,1.5]
var tiles = {}
var units = []
var layout = 0
var round_no = 1
var rng = RandomNumberGenerator.new()

func inside(p):
	return p.x >= 0 and p.x < W and p.y >= 0 and p.y < ROWS

func at(p):
	for u in units:
		if u.hp > 0 and u.p == p:
			return u
	return null

func dist(p,q):
	return absi(p.x-q.x)+absi(p.y-q.y)

func make_unit(k,e,p,enemy):
	return { "k":k, "e":e, "p":p, "foe":enemy, "hp":STATS[k][0], "s":STATS[k].duplicate(), "spent":false }

func setup(board_seed, roster, elements):
	rng.seed = board_seed
	layout = board_seed % 4
	round_no = 1
	units.clear()
	for i in 4:
		units.append(make_unit(roster[i], elements[i], START[i], false))
		var enemy_class = [0,4,1,3][i] if board_seed == 0 else (rng.randi_range(0,4) if i != 3 else rng.randi_range(0,5))
		units.append(make_unit(enemy_class, 2 if i==0 else rng.randi_range(0,2), FOES[i], true))
	for attempt in 40:
		tiles.clear()
		# Keep seeded terrain around its landmarks when centering the layout.
		for row in ROWS:
			var y=(row+1)%ROWS
			for x in W:
				var p = Vector2i(x,y)
				var t = rng.randf()
				var kind = 0
				match layout:
					0:
						kind = 2 if t<0.08 else (1 if t<0.33 else 0)
						if y==CENTER_ROW:
							kind = 4 if x==3 or (x==1 and board_seed>0) else 3
						elif x==3:
							kind = 0
					1:
						kind = 1 if t<0.42 else (2 if t<0.49 else 0)
					2:
						kind = 2 if (x in [1,2,4,5] and t<0.42) else (1 if t>0.83 else 0)
					3:
						kind = 3 if ((y==CENTER_ROW-1 and x<=1) or (y==CENTER_ROW+1 and x>=W-2)) else (1 if t<0.14 else 0)
				if p in START or p in FOES or (x==3 and kind!=4):
					kind = 0
				tiles[p] = kind
		if connected():
			return
	for spawn in START+FOES:
		for x in W:
			tiles[Vector2i(x,spawn.y)]=0

func connected():
	var todo=[START[0]]
	var seen={}
	while todo:
		var p=todo.pop_back()
		if seen.has(p):
			continue
		seen[p]=true
		for d in DIR:
			var q=p+d
			if inside(q) and tiles[q] in [0,4] and not seen.has(q):
				todo.append(q)
	for p in START+FOES:
		if not seen.has(p):
			return false
	return true

func cost(k,t):
	if k==2:
		return 1
	if t==3 or (t==2 and k==1):
		return 999
	if k==1 and t==1:
		return 3
	return [1,2,2,999,1][t]

func paths(u,limit=-1):
	if limit==-1:
		limit=MOVE[u.k]
	var todo=[u.p]
	var paths_by_cell={u.p:[u.p]}
	var costs={u.p:0}
	while todo:
		var p=todo.pop_front()
		for d in DIR:
			var q=p+d
			if not inside(q):
				continue
			var v=at(q)
			if v and v.foe!=u.foe:
				continue
			var n=costs[p]+cost(u.k,tiles[q])
			if n<=limit and n<costs.get(q,999):
				costs[q]=n
				paths_by_cell[q]=paths_by_cell[p]+[q]
				todo.append(q)
	for p in paths_by_cell.keys():
		if p!=u.p and at(p):
			paths_by_cell.erase(p)
	return paths_by_cell

func in_range(k,p,q):
	var n=dist(p,q)
	return n>=MIN[k] and n<=MAX[k]

func can_target(u,v):
	if not v or v.hp<=0 or u==v:
		return false
	if u.k==5:
		return v.foe==u.foe and v.hp<v.s[0]
	return v.foe!=u.foe

func triangle(u,v):
	if u.e==v.e or u.k==5:
		return 0
	return 1 if (u.e+2)%3==v.e else -1

func terrain_defense(unit):
	return 0 if unit.k==2 else DEF[tiles[unit.p]]

func power(u,v,grade=2):
	if grade==0:
		return 0
	if u.k==5:
		return mini(v.s[0]-v.hp,roundi((u.s[2]-2)*MULT[grade]))
	var magic=u.k==4
	var cover=terrain_defense(v)
	var base=maxi(2,u.s[2 if magic else 1]-v.s[4 if magic else 3]-cover)
	return maxi(1,roundi(base*(1+triangle(u,v)*0.25)*MULT[grade]))

func forecast(u,v,grade):
	var amount=power(u,v,grade)
	var counter=0
	if u.k!=5 and v.k!=5 and v.hp>amount and in_range(v.k,v.p,u.p):
		counter=power(v,u)
	return [amount,counter]

func apply_hit(v,amount,heal=false):
	v.hp=clampi(v.hp+(amount if heal else -amount),0,v.s[0])

func resolve(u,v,grade):
	var f=forecast(u,v,grade)
	apply_hit(v,f[0],u.k==5)
	apply_hit(u,f[1])
	u.spent=true
	return f

func living(enemy):
	return units.filter(func(u): return u.foe==enemy and u.hp>0)

func ai(u):
	var moves=paths(u)
	var best=-INF
	var destination=u.p
	var target=null
	for p in moves:
		for v in units:
			if not can_target(u,v) or not in_range(u.k,p,v.p):
				continue
			var dmg=power(u,v)
			var score=dmg+DEF[tiles[p]]+(30 if u.k!=5 and dmg>=v.hp else 0)-0.05*moves[p].size()
			if score>best:
				destination=p
				target=v
				best=score
	if not target:
		var goals=living(u.foe if u.k==5 else not u.foe)
		var full=paths(u,200)
		var route=[u.p]
		for p in full:
			for v in goals:
				if u==v or not in_range(u.k,p,v.p):
					continue
				var weight=0
				for cell in full[p]:
					weight+=cost(u.k,tiles[cell])
				if -weight>best:
					best=-weight
					route=full[p]
		for cell in route:
			if moves.has(cell):
				destination=cell
	return [moves[destination],target]
