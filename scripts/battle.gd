extends RefCounted

const W = 7
const ROWS = 13
const CLASSES = ["Infantry","Cavalier","Flier","Archer","Mage","Healer"]
const ELEMENTS = ["Fire","Water","Thunder","Colorless"]
const ELEMENT_COLORS = [Color("ed5344"),Color("298be7"),Color("21ac72"),Color("998caf")]
const COLORLESS = 3
const SUPPORT = ["Swap","Carry","Carry","Pull","Push","Heal"]
const FORTRESS = 5
const FORTRESS_HEAL = 10
const TERRAIN = ["Grass","Forest","Mountain","Water","Bridge","Fortress"]
const COVER_PERCENT = [0,20,30,0,0,30]
const MOVE = [2,3,3,1,2,2]
const MIN = [1,1,1,2,1,1]
const MAX = [1,1,1,3,2,2]
const STATS = [[28,13,3,8,5,6],[26,14,3,7,4,5],[24,12,4,7,5,8],[22,13,3,4,5,7],[21,4,15,3,8,6],[23,4,13,5,8,8]]
const CENTER_ROW = ROWS >> 1
const START = [Vector2i(3,CENTER_ROW+2),Vector2i(1,CENTER_ROW+3),Vector2i(5,CENTER_ROW+3),Vector2i(3,CENTER_ROW+4)]
const FOES = [Vector2i(3,CENTER_ROW-1),Vector2i(1,CENTER_ROW-3),Vector2i(5,CENTER_ROW-3),Vector2i(3,CENTER_ROW-4)]
const DIR = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const NONE = Vector2i(-1,-1)
const MULT = [0.0,0.5,1.0,1.5]
# How much an element advantage adds to the attacker's Atk, or a disadvantage takes off.
const ELEMENT_EDGE = 0.2
# What a class multiplies its Atk by against another, as attacker: {target: times}.
const CLASS_EDGE = {3:{2:1.4}}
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

# Archers and Healers are always Colorless. Every other class, Mages included, takes
# Fire, Water or Thunder.
const COLORLESS_CLASSES=[3,5]

static func elements_of(k):
	return [COLORLESS] if k in COLORLESS_CLASSES else [0,1,2]

func element_count(k):
	return elements_of(k).size()

# The element a class can have that's nearest this one: itself if allowed.
static func fit_element(k,e):
	var options=elements_of(k)
	return e if e in options else options[posmod(e,options.size())]

# The next element this class can take after `e`, for the Squad menu.
static func next_element(k,e):
	var options=elements_of(k)
	return options[(options.find(fit_element(k,e))+1)%options.size()]

func make_unit(k,e,p,enemy):
	return { "k":k, "e":fit_element(k,e), "p":p, "foe":enemy, "hp":STATS[k][0], "s":STATS[k].duplicate(), "spent":false }

# Which element each enemy has, the nearest one first. The elements go round Fire, Water
# and Thunder from map to map, starting from `turn`, and the others mix the rest, so a
# squad has all three where it can. Archers and Healers are Colorless and skip their turn.
func enemy_elements(board_seed,classes,turn):
	var mix=RandomNumberGenerator.new()
	mix.seed=hash([board_seed,turn])
	var nearest=posmod(2+board_seed+turn,COLORLESS)
	var rest=[(nearest+1)%COLORLESS,(nearest+2)%COLORLESS,mix.randi_range(0,COLORLESS-1)]
	for i in range(2,0,-1):
		var j=mix.randi_range(0,i)
		var kept=rest[i]
		rest[i]=rest[j]
		rest[j]=kept
	var colors=[nearest]+rest
	var picked=[]
	for k in classes:
		picked.append(COLORLESS if k in COLORLESS_CLASSES else colors.pop_front())
	return picked

func setup(board_seed, roster, elements, element_turn=0):
	rng.seed = board_seed
	layout = board_seed % 4
	round_no = 1
	units.clear()
	var foes=[]
	for i in 4:
		units.append(make_unit(roster[i], elements[i], START[i], false))
		var enemy_class = [0,4,1,3][i] if board_seed == 0 else (rng.randi_range(0,4) if i != 3 else rng.randi_range(0,5))
		# Still drawn, as it was before elements were set by class, so each map keeps the
		# land it always had.
		if i>0: rng.randi_range(0,(4 if enemy_class in [3,4,5] else 3)-1)
		foes.append(enemy_class)
		units.append(make_unit(enemy_class, 0, FOES[i], true))
	var mixed=enemy_elements(board_seed,foes,element_turn)
	for i in 4: units[i*2+1].e=mixed[i]
	var north_fort=Vector2i(1+posmod(board_seed,2),CENTER_ROW-1)
	var forts=[north_fort,Vector2i(W-1,ROWS-1)-north_fort]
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
		for p in forts: tiles[p]=FORTRESS
		if connected():
			return
	for spawn in START+FOES:
		for x in W:
			tiles[Vector2i(x,spawn.y)]=0
	for p in forts:
		for x in range(mini(p.x,3),maxi(p.x,3)+1): tiles[Vector2i(x,p.y)]=0
		tiles[p]=FORTRESS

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
			if inside(q) and tiles[q] in [0,4,FORTRESS] and not seen.has(q):
				todo.append(q)
	for p in START+FOES:
		if not seen.has(p):
			return false
	for p in tiles:
		if tiles[p]==FORTRESS and not seen.has(p): return false
	return true

func cost(k,t):
	if k==2:
		return 1
	if t==3 or (t==2 and k==1):
		return 999
	# Forest slows only cavalry. Foot units cross it at the normal cost.
	if t==1:
		return 2 if k==1 else 1
	return [1,1,2,999,1,1][t]

func paths(u,limit=-1,start=NONE,excluded=[]):
	if limit==-1:
		limit=MOVE[u.k]
	if start==NONE: start=u.p
	var todo=[start]
	var paths_by_cell={start:[start]}
	var costs={start:0}
	while todo:
		var p=todo.pop_front()
		for d in DIR:
			var q=p+d
			if not inside(q) or q in excluded:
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
	return v.foe!=u.foe or u.k!=5 or v.hp<v.s[0]

func legal_landing(unit,p,u,v):
	if not inside(p) or cost(unit.k,tiles[p])>=999: return false
	var occupant=at(p)
	return not occupant or occupant==u or occupant==v

# The actor may approach from p before either unit is repositioned.
func support_positions(u,v,p):
	if not v or u==v or u.foe!=v.foe or v.hp<=0 or dist(p,v.p)!=1: return []
	var direction=v.p-p
	var actor_end=p
	var ally_end=v.p
	match u.k:
		0:
			actor_end=v.p
			ally_end=p
		1,2: ally_end=p-direction
		3:
			actor_end=p-direction
			ally_end=p
		4: ally_end=v.p+direction
		5:
			if v.hp>=v.s[0]: return []
	if not legal_landing(u,actor_end,u,v) or not legal_landing(v,ally_end,u,v): return []
	return [actor_end,ally_end]

func can_act_from(u,v,p):
	if not can_target(u,v): return false
	if u.foe==v.foe: return not support_positions(u,v,p).is_empty()
	return in_range(u.k,p,v.p)

func triangle(u,v):
	if u.e==v.e or u.foe==v.foe or u.e==COLORLESS or v.e==COLORLESS:
		return 0
	return 1 if (u.e+2)%3==v.e else -1

func class_edge(u,v):
	return CLASS_EDGE.get(u.k,{}).get(v.k,1.0) if u.foe!=v.foe else 1.0

# What these two multiply the attacker's Atk by. Element and class stack.
func edge(u,v):
	return (1.0+triangle(u,v)*ELEMENT_EDGE)*class_edge(u,v)

# The attacker's Atk against this target, before the target's defense.
func attack(u,v):
	return roundi(u.s[2 if u.k in [4,5] else 1]*edge(u,v))

func cover_percent(unit,p=NONE):
	return 0 if unit.k==2 else COVER_PERCENT[tiles[unit.p if p==NONE else p]]

func defense(unit,magical,p=NONE):
	return roundi(unit.s[4 if magical else 3]*(100+cover_percent(unit,p))/100.0)

func power(u,v,grade=2,defender_tile=NONE):
	if grade==0:
		return 0
	if u.foe==v.foe:
		if u.k!=5: return 0
		return mini(v.s[0]-v.hp,roundi((u.s[2]-2)*MULT[grade]))
	var magic=u.k in [4,5]
	return maxi(1,roundi(maxi(2,attack(u,v)-defense(v,magic,defender_tile))*MULT[grade]))

func forecast(u,v,grade,attacker_tile=NONE):
	var amount=power(u,v,grade)
	var counter=0
	var p=u.p if attacker_tile==NONE else attacker_tile
	if u.foe!=v.foe and v.hp>amount and in_range(v.k,v.p,p):
		counter=power(v,u,2,p)
	return [amount,counter]

func apply_hit(v,amount,heal=false):
	v.hp=clampi(v.hp+(amount if heal else -amount),0,v.s[0])

func resolve(u,v,grade):
	if not can_act_from(u,v,u.p): return [0,0]
	var f=forecast(u,v,grade)
	if u.foe==v.foe and u.k!=5:
		var ends=support_positions(u,v,u.p)
		u.p=ends[0]
		v.p=ends[1]
	else:
		apply_hit(v,f[0],u.foe==v.foe)
	apply_hit(u,f[1])
	u.spent=true
	return f

func living(enemy):
	return units.filter(func(u): return u.foe==enemy and u.hp>0)

func heal_on_fortresses(enemy):
	var healed={}
	for u in living(enemy):
		if tiles[u.p]==FORTRESS and u.hp<u.s[0]:
			var amount=mini(FORTRESS_HEAL,u.s[0]-u.hp)
			apply_hit(u,amount,true)
			healed[u.p]=amount
	return healed

# Prefer moving an ally into attack range, out of immediate danger, or into cover.
func position_value(unit,p,opponents):
	var nearest=ROWS+W
	var threatened=0
	var can_attack=false
	for foe in opponents:
		nearest=mini(nearest,dist(p,foe.p))
		if in_range(foe.k,foe.p,p): threatened+=1
		if in_range(unit.k,p,foe.p): can_attack=true
	var cover=cover_percent(unit,p)*.1
	return cover-nearest+int(can_attack and not unit.spent)*8-threatened*5

func ai(u):
	var moves=paths(u)
	var best=-INF
	var destination=u.p
	var target=null
	var opponents=living(not u.foe)
	for p in moves:
		for v in units:
			if not can_act_from(u,v,p): continue
			var score=0.0
			if u.foe!=v.foe:
				var dmg=power(u,v)
				var safe=dmg>=v.hp or not in_range(v.k,v.p,p)
				score=1000+int(safe)*400+(edge(u,v)-1.0)*500+mini(dmg,v.hp)+int(dmg>=v.hp)*32
			elif u.k==5:
				score=2000+power(u,v)*4-float(v.hp)/v.s[0]
			else:
				var ends=support_positions(u,v,p)
				var gain=position_value(v,ends[1],opponents)-position_value(v,v.p,opponents)
				if gain<=0: continue
				score=gain
			score+=cover_percent(u,p)*.02-.05*moves[p].size()
			if score>best:
				destination=p
				target=v
				best=score
	if not target:
		var goals=opponents
		var full=paths(u,200)
		var route=[u.p]
		for p in full:
			for v in goals:
				if not in_range(u.k,p,v.p):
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
