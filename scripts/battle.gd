extends RefCounted

const W = 7
const ROWS = 13
const CLASSES = ["Infantry","Cavalier","Flier","Archer","Mage","Healer"]
const ELEMENTS = ["Fire","Water","Thunder","Colorless"]
const ELEMENT_COLORS = [Color("ed5344"),Color("298be7"),Color("21ac72"),Color("998caf")]
const COLORLESS = 3
const SUPPORT = ["Swap","Carry","Carry","Pull","Push","Heal"]
# The classes whose support moves an ally along a line.
const HAULERS = [1,2,3,4]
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
# Whether it's the enemies' turn.
var phase = false
# What skills did since main.gd last showed it, as [kind, unit, value]. The kinds are
# "heal" and "hurt" with an amount, "shift" for a unit that was moved, and "note" with words.
var events = []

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
	return { "k":k, "e":fit_element(k,e), "p":p, "foe":enemy, "hp":STATS[k][0], "s":STATS[k].duplicate(), "spent":false,
		# Passing effects as {name: [turns of its own it lasts, strength]}, and which
		# once-a-turn skills are used up.
		"status":{}, "used":{},
		# What a spent unit may still do: "strike" again where it stands, or "canto", one step.
		"then":"",
		# "act" once it attacked or helped this turn, "wait" if it only waited.
		"did":"" }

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
	phase = false
	events.clear()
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
	lay_land(board_seed)

# A board for two sides made elsewhere, of up to four units each.
func setup_fight(board_seed,allies,foes):
	rng.seed=board_seed
	layout=board_seed%4
	round_no=1
	phase=false
	events.clear()
	units.clear()
	for i in START.size():
		for side in [[allies,START],[foes,FOES]]:
			if i>=side[0].size(): continue
			side[0][i].p=side[1][i]
			units.append(side[0][i])
	lay_land(board_seed)

func lay_land(board_seed):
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

# --- Skills ------------------------------------------------------------------------
# Only Rogue heroes have any (rogue/skills.gd). What each one adds is here, or beside the
# rule it bends.
const HEAL_SKILL=10
const DEFIANT=4
const SAVAGE_DAMAGE=5
const SAVAGE_REACH=3
const BEACON_REACH=2
const MIRACLE_MOST=50
const RUN_UP_MOST=4
const FURY_COST=3
const OVERWATCH_DAMAGE=5
# What Sprinter gives on the first turn, and the most Hermit and Hot Streak build up to.
const SPRINT=3
const BUILD_UP_MOST=3
const CROWD_REACH=3
const PERFECT_HEAL=10
const PERFECT_COST=5
# Effects that last until something ends them, not for a number of turns.
const STANDING=["entrench","cocky","injured","mending","wrath","hermit","hot_streak"]
# The least and most range a starting skill gives in place of the class's own, and its move.
const REACH={"mobile":[2,2],"scrappy":[1,3],"siege":[2,3]}
const PACE={"mobile":2,"siege":1}
# How many tiles the unit about to act has moved first, for Momentum and Vanguard.
var run_up=0
# During a fight, who is in it and the health each began it with. Empty between fights.
var opening=[]

# How many times a unit has learned this skill.
static func has(u,id):
	return u.get("skills",[]).count(id)

static func status(u,id):
	var found=u.get("status",{}).get(id)
	return found[1] if found else 0

# Under a quarter of its health, where the Defiant skills wake.
static func faltering(u):
	return u.hp*4<u.s[0]

static func defiance(u,id):
	return DEFIANT*has(u,id) if faltering(u) else 0

# What a unit has on top of its Atk, Def and Skill for now, or while it stands at p.
func lift(u,p=NONE):
	var ground=tiles.get(u.p if p==NONE else p)
	var suited=0
	if ground in [1,2]: suited=3*has(u,"bandit")
	var more=status(u,"bardic")+suited
	if has(u,"sprinter"): more+=(SPRINT+1-round_no)*has(u,"sprinter")
	for id in ["hermit","hot_streak"]: more+=status(u,id)*has(u,id)
	if has(u,"outnumbered"):
		var here=u.p if p==NONE else p
		more+=has(u,"outnumbered")*living(not u.foe).filter(func(v): return dist(v.p,here)<=CROWD_REACH).size()
	return more

# What a Nomad's Atk and Def gain from open ground.
func roaming(u,p=NONE):
	return 2*has(u,"nomad") if tiles.get(u.p if p==NONE else p) in [0,4] else 0

func skill_of(u):
	return maxi(0,u.s[5]+status(u,"streak")+defiance(u,"defiant_skill")+lift(u))

func move_of(u):
	var pace=MOVE[u.k]
	for id in PACE:
		if has(u,id): pace=PACE[id]
	return maxi(0,pace+has(u,"haste")-status(u,"entangle"))

# The least and most tiles away a unit can attack.
func span(u):
	var found=[MIN[u.k],MAX[u.k]]
	for id in REACH:
		if has(u,id): found=REACH[id].duplicate()
	found[1]+=has(u,"sniper")
	return found

# How far a path goes. A leap counts every tile it passes over.
func steps(path):
	var total=0
	for i in range(1,path.size()): total+=dist(path[i-1],path[i])
	return total

# The class whose way over the land this unit has.
func legs(u):
	return 2 if has(u,"winged_boots") else u.k

func reaches(u,p,q):
	var far=dist(p,q)
	var ends=span(u)
	return far>=ends[0] and far<=ends[1]

# Whether a unit standing at home can hit back at someone at p.
func can_answer(v,p):
	return has(v,"omni")>0 or reaches(v,v.p,p)

# Vantage: an attacked unit in half health or less strikes before its attacker.
func answers_first(v,u):
	return has(v,"vantage")>0 and v.hp*2<=v.s[0] and can_answer(v,u.p)

# How often the allies next to a unit have this skill, all together.
func beside(u,id):
	var count=0
	for ally in units:
		if ally!=u and ally.hp>0 and ally.foe==u.foe and dist(ally.p,u.p)==1: count+=has(ally,id)
	return count

func has_company(u,classes=[0,1,2,3,4,5]):
	return units.any(func(ally): return ally!=u and ally.hp>0 and ally.foe==u.foe and ally.k in classes and dist(ally.p,u.p)==1)

# How often, in percent, an attack or heal without a minigame is a Crit, or only a Glance.
func crit_chance(u):
	return mini(100,skill_of(u)*2)

func glance_chance(u):
	return maxi(0,20-skill_of(u))

func lucky_grade(u):
	# One roll for both, from its two ends, so a Glance never takes a Crit's place.
	var roll=rng.randi_range(1,100)
	if roll<=crit_chance(u): return 3
	return 1 if roll>100-glance_chance(u) else 2

func miracle_chance(u):
	return mini(MIRACLE_MOST,skill_of(u)*3) if has(u,"miracle") else 0

# A passing effect lasts until the end of its unit's next turn.
func afflict(u,id,strength):
	u.status[id]=[2 if u.foe==phase else 1,strength]

func mend(u,amount):
	amount=mini(amount,u.s[0]-u.hp)
	if amount<=0 or u.hp<=0: return
	u.hp+=amount
	events.append(["heal",u,amount])

# Damage from anything but a blow.
func harm(u,amount):
	apply_hit(u,amount)
	wound(u)
	events.append(["hurt",u,amount])

# Cocky is gone for now, and waits for a whole turn without this.
func wound(u):
	if not has(u,"cocky"): return
	u.status.erase("cocky")
	u.status["injured"]=[0,1]

# --- Moving ------------------------------------------------------------------------
func cost(k,t):
	if k==2:
		return 1
	if t==3 or (t==2 and k==1):
		return 999
	# Forest slows only cavalry. Foot units cross it at the normal cost.
	if t==1:
		return 2 if k==1 else 1
	return [1,1,2,999,1,1][t]

# What a step onto this terrain costs a unit.
func step_cost(u,t):
	var price=cost(legs(u),t)
	return 1 if price<999 and has(u,"endurance") else price

func can_stand(u,p):
	return inside(p) and cost(legs(u),tiles[p])<999 and (not at(p) or at(p)==u)

func paths(u,limit=-1,start=NONE,excluded=[]):
	var whole=limit==-1
	# After acting, a unit stays put but for Canto's one step over any ground it can cross.
	if whole and u.then:
		var near={u.p:[u.p]}
		if has(u,"canto"):
			for d in DIR:
				if can_stand(u,u.p+d): near[u.p+d]=[u.p,u.p+d]
		return near
	if whole: limit=move_of(u)
	if start==NONE: start=u.p
	var blocked=not has(u,"pass")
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
			if blocked and v and v.foe!=u.foe:
				continue
			var n=costs[p]+step_cost(u,tiles[q])
			if n<=limit and n<costs.get(q,999):
				costs[q]=n
				paths_by_cell[q]=paths_by_cell[p]+[q]
				todo.append(q)
	for p in paths_by_cell.keys():
		if p!=u.p and at(p):
			paths_by_cell.erase(p)
	if whole:
		for p in leaps(u):
			if not paths_by_cell.has(p): paths_by_cell[p]=[u.p,p]
	return paths_by_cell

# Where Savior and Beacon let a unit go at once, however far.
func leaps(u):
	var found=[]
	for ally in units:
		if ally==u or ally.hp<=0 or ally.foe!=u.foe: continue
		var saves=has(u,"savior") and ally.hp*2<ally.s[0]
		var called=has(ally,"beacon") and dist(u.p,ally.p)<=BEACON_REACH
		if not saves and not called: continue
		for d in DIR:
			if can_stand(u,ally.p+d): found.append(ally.p+d)
	return found

func can_target(u,v):
	if not v or v.hp<=0 or u==v or u.then=="canto":
		return false
	if v.foe==u.foe and u.then: return false
	return v.foe!=u.foe or u.k!=5 or v.hp<v.s[0]

func legal_landing(unit,p,u,v):
	if not inside(p) or cost(legs(unit),tiles[p])>=999: return false
	var occupant=at(p)
	return not occupant or occupant==u or occupant==v

# The straight step that leads the most from p towards q.
func heading(p,q):
	var d=q-p
	return Vector2i(signi(d.x),0) if absi(d.x)>absi(d.y) else Vector2i(0,signi(d.y))

# The actor may approach from p before either unit is repositioned.
func support_positions(u,v,p):
	if not v or u==v or u.foe!=v.foe or v.hp<=0 or u.then: return []
	if p==v.p or dist(p,v.p)>1+has(u,"sniper"): return []
	var direction=heading(p,v.p)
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
	# Long Haul goes one tile on, if there's room.
	if has(u,"long_haul") and u.k in HAULERS:
		var on=direction if u.k==4 else -direction
		var farther=[actor_end+on if u.k==3 else actor_end,ally_end+on]
		if legal_landing(u,farther[0],u,v) and legal_landing(v,farther[1],u,v): return farther
	return [actor_end,ally_end]

func can_act_from(u,v,p):
	if not can_target(u,v): return false
	if u.foe==v.foe: return not support_positions(u,v,p).is_empty()
	return reaches(u,p,v.p)

# --- Fighting ----------------------------------------------------------------------
func triangle(u,v):
	if u.e==v.e or u.foe==v.foe or u.e==COLORLESS or v.e==COLORLESS:
		return 0
	return 1 if (u.e+2)%3==v.e else -1

func class_edge(u,v):
	if u.foe==v.foe: return 1.0
	if u.k==3 and has(v,"barding"): return 1.0
	return CLASS_EDGE.get(u.k,{}).get(v.k,1.0)

# What these two multiply the attacker's Atk by. Element and class stack.
func edge(u,v):
	var element=triangle(u,v)*ELEMENT_EDGE
	for each in [u,v]:
		if has(each,"specialist"): element*=2
	return (1.0+element)*class_edge(u,v)

# A unit's Atk as it stands, with what's lasting or comes from its health.
func attack_stat(u):
	return maxi(0,u.s[2 if u.k in [4,5] else 1]+status(u,"streak")-status(u,"shatter")+status(u,"cocky")+status(u,"tailwind")+defiance(u,"defiant_atk")+lift(u)+roaming(u))

# A unit's health now, or when this fight began, as a share of its most.
func health_at_start(u):
	for each in opening:
		if is_same(each[0],u): return float(each[1])/u.s[0]
	return float(u.hp)/u.s[0]

func open_fight(u,v):
	opening=[[u,u.hp],[v,v.hp]]

# The attacker's Atk against this target, before the target's defense. `answering` is when
# the one striking is the one who was attacked.
func attack(u,v,answering=false):
	var atk=attack_stat(u)+4*has(u,"fierce_stance" if answering else "fierce_blow")
	if u.get("skills",[]):
		atk+=3*has(u,"pack_tactics" if has_company(u) else "lone_wolf")
		if has(u,"pierce") and health_at_start(v)>.75: atk+=3
		if has(u,"fragile") and health_at_start(u)>.75: atk+=3
		if has(u,"vulture") and health_at_start(v)<.5: atk+=4
		if not answering: atk+=status(u,"wrath")+mini(RUN_UP_MOST,run_up)*has(u,"momentum")
	return roundi(atk*edge(u,v))

func cover_percent(unit,p=NONE):
	return 0 if legs(unit)==2 else COVER_PERCENT[tiles[unit.p if p==NONE else p]]

# What skills add to both kinds of defense just now.
func bracing(u,p=NONE):
	return status(u,"entrench")+status(u,"courier")-status(u,"shatter")+defiance(u,"defiant_def")+lift(u,p)+roaming(u,p)

# `exposed` is when terrain is no help.
func defense(unit,magical,p=NONE,extra=0,exposed=false):
	var base=unit.s[4 if magical else 3]+extra+bracing(unit,p)
	return roundi(maxi(0,base)*(100+(0 if exposed else cover_percent(unit,p)))/100.0)

func power(u,v,grade=2,defender_tile=NONE,answering=false):
	if grade==0:
		return 0
	if u.foe==v.foe:
		if u.k!=5: return 0
		return mini(v.s[0]-v.hp,maxi(0,roundi((attack_stat(u)-2)*MULT[grade]))*(2 if status(u,"mending") else 1))
	var magic=u.k in [4,5]
	var braced=4*has(v,"sturdy_blow" if answering else "sturdy_stance")
	if answering: braced+=mini(RUN_UP_MOST,run_up)*has(v,"vanguard")
	elif not v.used.has("evasive"): braced+=4*has(v,"evasive")
	var exposed=not answering and has(u,"dive")>0
	var amount=roundi(maxi(2,attack(u,v,answering)-defense(v,magic,defender_tile,braced,exposed))*MULT[grade])
	if grade==3: amount+=4*has(u,"gambler")-2*has(u,"reliable")
	elif grade==1: amount+=4*has(u,"reliable")-2*has(u,"gambler")
	return maxi(1,amount+3*beside(u,"commander")-3*beside(v,"defender"))

# Who strikes whom, in order. The second blow only lands if both still stand.
func blows(u,v):
	if u.foe==v.foe: return [[u,v]]
	if not can_answer(v,u.p): return [[u,v]]
	return [[v,u],[u,v]] if answers_first(v,u) else [[u,v],[v,u]]

# What each side would do to the other, with nobody saved by a miracle. A Guardian who
# would step in counts as the other side.
func forecast(u,v,grade,attacker_tile=NONE):
	var home=u.p
	if attacker_tile!=NONE: u.p=attacker_tile
	var dealt=[0,mini(u.hp,OVERWATCH_DAMAGE*watchers(u,v).size())]
	v=interceptor(u,v)
	var before=[home,u.hp,v.hp]
	var past=opening
	apply_hit(u,dealt[1])
	open_fight(u,v)
	for pair in blows(u,v):
		if pair[0].hp<=0 or pair[1].hp<=0: break
		var amount=power(pair[0],pair[1],grade if pair[0]==u else 2,NONE,pair[0]==v)
		dealt[0 if pair[0]==u else 1]+=amount
		if u.foe!=v.foe: apply_hit(pair[1],amount)
	u.p=before[0]
	u.hp=before[1]
	v.hp=before[2]
	opening=past
	return dealt

func apply_hit(v,amount,heal=false):
	v.hp=clampi(v.hp+(amount if heal else -amount),0,v.s[0])

# What this blow takes off, once luck has had its say.
func land_blow(u,v,grade,answering=false):
	var amount=power(u,v,grade,NONE,answering)
	if u.foe!=v.foe and amount>=v.hp and v.hp>1 and has(v,"miracle") and rng.randi_range(1,100)<=miracle_chance(v):
		amount=v.hp-1
		events.append(["note",v,"Miracle"])
	return amount

# What a blow leaves behind, on whoever it hurt and whoever struck it.
func leave_mark(u,v,amount):
	if amount<=0 or u.foe==v.foe: return
	wound(v)
	if has(u,"balanced") and not status(u,"mending"):
		u.status["mending"]=[0,1]
		events.append(["note",u,"Next heal doubled"])
	if v.hp<=0: return
	if has(u,"entangle"):
		afflict(v,"entangle",1)
		events.append(["note",v,"Entangled"])
	if has(u,"shatter"):
		afflict(v,"shatter",3*has(u,"shatter"))
		events.append(["note",v,"Shattered"])

# Whose Overwatch covers v against an attack from where u stands. They shoot before anyone
# steps in as a Guardian, and only on the other side's turn.
func watchers(u,v):
	if u.foe==v.foe or v.foe==phase: return []
	return living(v.foe).filter(func(ally): return not is_same(ally,v) and has(ally,"overwatch") and not ally.used.has("overwatch") and reaches(ally,ally.p,u.p))

# Spends an Overwatch. Returns the damage of its shot.
func watch_shot(ally):
	ally.used["overwatch"]=true
	events.append(["note",ally,"Overwatch"])
	return OVERWATCH_DAMAGE

# Who takes this attack: the one it's meant for, or a Guardian beside them.
func guarded(u,v):
	var facing=interceptor(u,v)
	if not is_same(facing,v):
		facing.used["guardian"]=true
		events.append(["note",facing,"Guardian"])
	return facing

# Who that would be, without any of it happening.
func interceptor(u,v):
	if u.foe==v.foe or v.foe==phase: return v
	for ally in living(v.foe):
		if not is_same(ally,v) and dist(ally.p,v.p)==1 and has(ally,"guardian") and not ally.used.has("guardian"): return ally
	return v

func resolve(u,v,grade):
	if not can_act_from(u,v,u.p): return [0,0]
	var dealt=[0,0]
	if u.foe==v.foe and u.k!=5:
		var ends=support_positions(u,v,u.p)
		u.p=ends[0]
		v.p=ends[1]
		finish(u,v)
		return dealt
	for ally in watchers(u,v):
		if u.hp<=0: break
		apply_hit(u,watch_shot(ally))
		wound(u)
	if u.hp<=0:
		finish(u)
		return dealt
	v=guarded(u,v)
	var health=v.hp
	open_fight(u,v)
	for pair in blows(u,v):
		if pair[0].hp<=0 or pair[1].hp<=0: break
		var amount=land_blow(pair[0],pair[1],grade if pair[0]==u else 2,pair[0]==v)
		dealt[0 if pair[0]==u else 1]=amount
		apply_hit(pair[1],amount,u.foe==v.foe)
		leave_mark(pair[0],pair[1],amount)
	finish(u,v,health-v.hp,grade)
	return dealt

# Ends what a unit came to do to v, or its turn if v is null: what its skills do then, and
# whether they let it do more. `dealt` is the health v lost, so below zero if it was healed.
# `grade` is how well u did it.
func finish(u,v=null,dealt=0,grade=2):
	u.spent=true
	u.then=""
	run_up=0
	opening=[]
	if not v:
		rest(u)
		return
	u.did="act"
	if v.foe!=u.foe:
		u.status.erase("wrath")
		# Only the first attack of a turn finds it Evasive, whether or not it lands.
		if has(v,"evasive"): v.used["evasive"]=true
		for each in [u,v]:
			# Fury wears its owner down, but never finishes them off.
			var price=mini(FURY_COST*has(each,"fury"),each.hp-1)
			if price>0: harm(each,price)
	if u.hp<=0: return
	if v.foe==u.foe:
		mend(u,HEAL_SKILL*has(u,"advocate"))
		if dealt<0: after_healing(u,v,-dealt)
		if has(u,"tailwind"):
			afflict(v,"tailwind",3)
			events.append(["note",v,"+3 Atk"])
		if has(u,"courier"):
			afflict(v,"courier",4)
			events.append(["note",v,"+4 Def"])
		if once(u,"coach"): return
	else:
		judge(u,grade)
		aftermath(u,v,dealt)
		if v.hp<=0:
			if living(v.foe) and once(u,"galeforce"): return
		elif has(u,"deathmatch") and not u.used.has("deathmatch"):
			u.then="strike"
			if can_strike(u):
				once(u,"deathmatch")
				return
			u.then=""
	if has(u,"canto"):
		u.then="canto"
		if paths(u).size()>1: u.spent=false
		else: u.then=""

# What a Healer's starting skill does once v has been healed.
func after_healing(u,v,healed):
	var half=roundi(healed*.5)
	if has(u,"overflow"):
		for ally in living(u.foe):
			if ally!=v and dist(ally.p,v.p)==1: mend(ally,half)
	if has(u,"mercy"):
		var worst=null
		for ally in living(u.foe):
			if is_same(ally,u) or ally.hp>=ally.s[0]: continue
			if not worst or ally.hp*worst.s[0]<worst.hp*ally.s[0]: worst=ally
		if worst: mend(worst,half)
	if has(u,"bardic"):
		afflict(v,"bardic",2)
		events.append(["note",v,"Inspired"])
	if has(u,"balanced"):
		u.status.erase("mending")
		u.status["wrath"]=[0,5]
		events.append(["note",u,"Next attack +5"])

# Spends a once-a-turn skill to let a unit go again.
func once(u,id):
	if not has(u,id) or u.used.has(id): return false
	u.used[id]=true
	u.spent=false
	events.append(["note",u,{"coach":"Coach","galeforce":"Galeforce","deathmatch":"Deathmatch"}[id]])
	return true

func can_strike(u):
	for p in paths(u):
		for v in living(not u.foe):
			if can_act_from(u,v,p): return true
	return false

# What an attacker's skills make of how well it struck.
func judge(u,grade):
	if has(u,"hot_streak"):
		var built=status(u,"hot_streak")
		if grade>=2:
			u.status["hot_streak"]=[0,mini(BUILD_UP_MOST,built+1)]
			if built<BUILD_UP_MOST: events.append(["note",u,"Hot Streak"])
		elif built:
			u.status.erase("hot_streak")
			events.append(["note",u,"Streak over"])
	if has(u,"perfectionist"):
		if grade==3: mend(u,PERFECT_HEAL*has(u,"perfectionist"))
		else:
			# As with Fury, never its last.
			var price=mini(PERFECT_COST*has(u,"perfectionist"),u.hp-1)
			if price>0: harm(u,price)

# What an attacker still standing does once the blows are over.
func aftermath(u,v,dealt):
	if v.hp<=0:
		if has(u,"killstreak"):
			afflict(u,"streak",3*has(u,"killstreak"))
			events.append(["note",u,"Killstreak"])
		if has(u,"vampire"): mend(u,ceili(u.s[0]*.5))
	if has(u,"bloodlust") and dealt>0: mend(u,maxi(1,roundi(dealt*.25*has(u,"bloodlust"))))
	if has(u,"savage_blow"):
		for other in living(v.foe):
			if other==v or dist(other.p,v.p)>SAVAGE_REACH: continue
			harm(other,SAVAGE_DAMAGE*has(u,"savage_blow"))
	if v.hp<=0: return
	var d=heading(u.p,v.p)
	if has(u,"shove") and can_stand(v,v.p+d): shift(v,v.p+d)
	elif has(u,"grapple") and legal_landing(u,u.p-d,u,v) and legal_landing(v,v.p-d,u,v):
		shift(u,u.p-d)
		shift(v,v.p-d)

func shift(u,p):
	events.append(["shift",u,u.p])
	u.p=p

# A turn that ends with nothing done but waiting.
func rest(u):
	if u.did or u.hp<=0: return
	u.did="wait"
	mend(u,HEAL_SKILL*has(u,"snacks"))
	if has(u,"entrench"):
		u.status["entrench"]=[0,4*has(u,"entrench")]
		events.append(["note",u,"Entrenched"])

func living(enemy):
	return units.filter(func(u): return u.foe==enemy and u.hp>0)

# A side's turn begins. Returns what the fortresses healed, by tile.
func begin_phase(enemy):
	phase=enemy
	for u in living(enemy):
		u.used.clear()
		u.then=""
		u.did=""
		u.status.erase("entrench")
		if has(u,"cocky"):
			if not status(u,"injured"): u.status["cocky"]=[0,2]
			u.status.erase("injured")
		if has(u,"hermit"):
			if has_company(u): u.status.erase("hermit")
			else: u.status["hermit"]=[0,mini(BUILD_UP_MOST,status(u,"hermit")+1)]
		if round_no%2==0: mend(u,HEAL_SKILL*has(u,"renewal"))
		if has(u,"animal_friend") and has_company(u,[1,2]): mend(u,HEAL_SKILL*has(u,"animal_friend"))
	return heal_on_fortresses(enemy)

# A side's turn ends. Whoever was left standing has waited.
func end_phase(enemy):
	for u in living(enemy):
		rest(u)
		u.then=""
		for id in u.status.keys():
			if id in STANDING: continue
			u.status[id]=[u.status[id][0]-1,u.status[id][1]]
			if u.status[id][0]<=0: u.status.erase(id)

func heal_on_fortresses(enemy):
	var healed={}
	for u in living(enemy):
		if tiles[u.p]==FORTRESS and u.hp<u.s[0]:
			var amount=mini(FORTRESS_HEAL,u.s[0]-u.hp)
			apply_hit(u,amount,true)
			healed[u.p]=amount
	return healed

# The most a unit could do to anyone this turn, starting where it stands. 0 is nobody in
# reach.
func best_strike(u,opponents):
	var most=0
	var home=u.p
	for p in paths(u):
		u.p=p
		for v in opponents:
			if not reaches(u,p,v.p): continue
			var amount=power(u,v)
			most=maxi(most,mini(amount,v.hp)+int(amount>=v.hp)*32)
	u.p=home
	return most

# What everyone who can get at a unit would do to it in one turn.
func peril(u,opponents):
	var total=0
	for v in opponents:
		if paths(v).keys().any(func(p): return reaches(v,p,u.p)): total+=power(v,u)
	return total

func nearest_to(p,opponents):
	return opponents.map(func(v): return dist(p,v.p)).min()

# What matters about an ally before and after it's moved: the danger it and its helper are
# in if its turn is over, or what it can still reach and how near it is if not.
func stakes(u,v,opponents):
	return [peril(v,opponents),peril(u,opponents)] if v.spent else [best_strike(v,opponents),nearest_to(v.p,opponents)]

# What it's worth to leave these two at `ends`, against their `before`. 0 or less is not
# worth doing.
func support_worth(u,v,ends,opponents,before):
	var homes=[u.p,v.p]
	u.p=ends[0]
	v.p=ends[1]
	var after=stakes(u,v,opponents)
	u.p=homes[0]
	v.p=homes[1]
	if v.spent:
		# A rescue, but not by someone who'd fall in its place.
		if after[1]>=u.hp and after[1]>before[1]: return 0
		if before[0]>=v.hp and after[0]<v.hp: return 60+before[0]-after[0]
		if v.hp*2<=v.s[0] and before[0]>0 and after[0]==0: return 30+before[0]
		return 0
	# An ally yet to act must never lose what it could reach.
	if before[0]>0: return after[0]-before[0] if after[0]>=before[0]+4 else 0
	if after[0]>0: return 50+after[0]
	return before[1]-after[1] if v.k!=5 else 0

# The opponents with Stealth that this unit leaves alone, as it can reach someone else.
func unseen(u,moves,opponents):
	var hidden=opponents.filter(func(v): return has(v,"stealth"))
	if hidden.is_empty(): return []
	for v in opponents:
		if v in hidden: continue
		for p in moves:
			if can_act_from(u,v,p): return hidden
	return []

# Canto's step after acting: to wherever the least can reach it, if it's worth moving.
func ai_step(u,moves):
	var opponents=living(not u.foe)
	var home=u.p
	var safest=home
	var least=INF
	for p in moves:
		u.p=p
		var risk=peril(u,opponents)-cover_percent(u)*.02+.1*int(p!=home)
		if risk<least:
			least=risk
			safest=p
	u.p=home
	return [moves[safest],null]

func ai(u):
	var moves=paths(u)
	if u.then=="canto": return ai_step(u,moves)
	var best=-INF
	var destination=u.p
	var target=null
	var opponents=living(not u.foe)
	var hidden=unseen(u,moves,opponents)
	for p in moves:
		run_up=steps(moves[p])
		for v in units:
			if v in hidden or not can_act_from(u,v,p): continue
			var score=0.0
			if u.foe!=v.foe:
				var home=u.p
				u.p=p
				var dmg=power(u,v)
				var shots=OVERWATCH_DAMAGE*watchers(u,v).size()
				u.p=home
				var safe=dmg>=v.hp or not can_answer(v,p)
				score=1000+int(safe)*400+(edge(u,v)-1.0)*500+mini(dmg,v.hp)+int(dmg>=v.hp)*32-shots*10
				# An Overwatch would finish it before it struck.
				if shots>=u.hp: score=500
			elif u.k==5:
				score=2000+power(u,v)*4-float(v.hp)/v.s[0]
			else: continue
			score+=cover_percent(u,p)*.02-.05*moves[p].size()
			if score>best:
				destination=p
				target=v
				best=score
	# With nobody to attack, an ally may be better off somewhere else.
	if not target and u.k!=5 and opponents:
		for v in living(u.foe):
			if is_same(u,v): continue
			var before=[]
			for p in moves:
				if not can_act_from(u,v,p): continue
				if not before: before=stakes(u,v,opponents)
				var worth=support_worth(u,v,support_positions(u,v,p),opponents,before)
				if worth<=0: continue
				worth+=cover_percent(u,p)*.02-.05*moves[p].size()
				if worth>best:
					destination=p
					target=v
					best=worth
	if not target:
		var goals=opponents
		var full=paths(u,200)
		var route=[u.p]
		for p in full:
			for v in goals:
				if not reaches(u,p,v.p):
					continue
				var weight=0
				for cell in full[p]:
					weight+=step_cost(u,tiles[cell])
				if -weight>best:
					best=-weight
					route=full[p]
		for cell in route:
			if moves.has(cell):
				destination=cell
	run_up=steps(moves[destination])
	return [moves[destination],target]
