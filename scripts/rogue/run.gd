extends RefCounted

# One Rogue run: its party, its coins, its map and where it stands. Nothing here draws.
# `stage` says what the player is being asked, and every step saves the run, so closing
# the game never loses more than the battle being fought, nor lets a choice be rerolled.
const Battle=preload("res://scripts/battle.gd")
const Skills=preload("res://scripts/rogue/skills.gd")
static var path="user://rogue_run.cfg"
const FORMAT=1
const MAPS=3
const MAP_NAMES=["Clover Downs","Bramblewood","Grimble Peaks"]
const LANES=4
# The camp is layer 0. The shop stands alone before the boss.
const SHOP_LAYER=7
const BOSS_LAYER=8
# Every route meets this many battles, or one more, before the boss. An event only turns
# into a battle when the route still has room for it.
const FEWEST_BATTLES=3
const MOST_BATTLES=4
const EXTRA_BATTLE_CHANCE=.3
# At most this many of each Colorless class in a party.
const COLORLESS_LIMIT=2
const CHOICES=3
const SHOP_ITEMS=4
const PRICE=30
const PRICE_STEP=15
# What new goods cost, how much more each time for the rest of the run, and the least that
# Loyal Customers can bring it down to. Free ones would never end.
const REFRESH_PRICE=15
const REFRESH_STEP=10
const REFRESH_LEAST=5
# What each Loyal Customer takes off a price. A fourth makes everything free.
const DISCOUNT=.25
# How often a battle can be taken back, and what each Divine Intervention adds.
const UNDOS=3
const MORE_UNDOS=3
# How many nodes ahead the party can see, without and with Darkvision.
const SIGHT=[2,4]
const NAMES=["Bramble","Pip","Wisp","Thistle","Fennel","Quill","Marlow","Sorrel","Tumble","Juniper","Oriel","Figment","Nimble","Posy","Rook","Saffron","Tansy","Umber","Velvet","Wren","Yarrow","Zephyr","Acorn","Biscuit","Clover","Dapple","Ember","Fable","Gossamer","Hazel","Inkling","Jinx","Kestrel","Larkspur","Mossy","Nettle","Oatie","Pebble","Quibble","Rumple","Sprocket","Twill","Bumble","Whimsy","Moth","Cricket","Dovetail","Elowen","Flick","Grumble","Hobnob","Isolde","Lumen","Mirabel","Noodle","Orla","Puck","Rhubarb","Sable","Truffle"]
const BOSS_NAMES=["Gnashwick","Old Marrow","Duke Rattle","Lady Cinder","Morbidge","Knucklebane","Sir Creak","Dreadle"]
# How an enemy's stats compare with a fresh hero's at first, and what they gain for every
# battle the party has won. One defeat ends a run, so most fights should favor the party.
const FOE_START={"hp":-6,"atk":-2.3,"def":-1,"res":-1}
const FOE_GROWTH={"hp":.85,"atk":.34,"def":.19,"res":.19}
# A boss has this many times the health of its kind, and hits harder.
const BOSS_HP=2.4
const BOSS_GAINS=[0,1,1,1,1,0]

# Everything that's saved.
const FIELDS=["stage","map","party","boons","coins","battles","map_battles","shop_level","offer","sold","found","outcome","fight","nodes","roads","at","trail","map_seed","refreshes"]
# The ones that runs saved by older builds don't have.
const ADDED=["refreshes"]
var stage="draft"
var map=0
var party=[]
var boons=[]
var coins=0
# Battles won in the whole run, bosses included, and fought on this map before its boss.
var battles=0
var map_battles=0
# How many purchases the shop's price has climbed by.
var shop_level=0
# How often the shops' goods have been changed for new ones.
var refreshes=0
# The heroes, skills or boosts on offer, and which of them the shop has sold.
var offer=[]
var sold=[]
# The coins just gained.
var found=0
# What an event turned out to be.
var outcome=""
var fight={}
# Each node's kind by its lane and layer. The lanes of one layer stand side by side.
var nodes={}
# The road hexes between layers. The one at (m, layer) lies between lanes m and m+1, on
# the way to the next layer. Each holds which of those two lanes lead in, and which it
# leads out to, and joins them all. The roads drawn are therefore exactly the routes.
var roads={}
var at=Vector2i.ZERO
var trail=[]
var map_seed=0
# The uses of Undo left in the battle being fought.
var undos=UNDOS
var rng=RandomNumberGenerator.new()

func _init(run_seed=-1):
	if run_seed<0: rng.randomize()
	else: rng.seed=run_seed

func begin():
	make_map()
	offer_heroes()
	save()

# --- Saving ------------------------------------------------------------------------
func save():
	if stage in ["won","lost"]:
		erase()
		return
	var file=ConfigFile.new()
	file.set_value("run","format",FORMAT)
	file.set_value("run","rng",[rng.seed,rng.state])
	for key in FIELDS: file.set_value("run",key,get(key))
	file.save(path)

static func erase():
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# The saved run, or null if there's none this build can read.
static func load_saved():
	var file=ConfigFile.new()
	if file.load(path)!=OK or file.get_value("run","format",0)!=FORMAT: return null
	var run=load("res://scripts/rogue/run.gd").new()
	for key in FIELDS:
		if key in ADDED and not file.has_section_key("run",key): continue
		var value=file.get_value("run",key,null)
		if typeof(value)!=typeof(run.get(key)): return null
		run.set(key,value)
	var dice=file.get_value("run","rng",null)
	if not dice is Array or dice.size()!=2: return null
	run.rng.seed=dice[0]
	run.rng.state=dice[1]
	for hero in run.party:
		hero.skills=Skills.renewed(hero.skills)
		if not Skills.UNIQUE.has(hero.get("unique","")): hero.unique=""
	# Runs from before 1.066 may have heroes to choose from without one.
	if run.stage=="draft":
		for hero in run.offer:
			if not hero.get("unique",""): hero.unique=run.starting_skill(hero.k)
	run.boons=Skills.renewed(run.boons)
	if run.stage in ["reward","shop","boon"] and not run.offer.all(Skills.known):
		run.sold=[]
		if run.stage=="boon": run.offer_boons()
		else: run.offer_skills(SHOP_ITEMS if run.stage=="shop" else CHOICES)
	return run

# --- Chance ------------------------------------------------------------------------
func pick(options):
	return options[rng.randi_range(0,options.size()-1)]

func shuffled(options):
	var mixed=options.duplicate()
	for i in range(mixed.size()-1,0,-1):
		var j=rng.randi_range(0,i)
		var kept=mixed[i]
		mixed[i]=mixed[j]
		mixed[j]=kept
	return mixed

# --- The map -----------------------------------------------------------------------
func make_map():
	map_seed=rng.randi_range(1,1000000)
	map_battles=0
	while true:
		lay_roads()
		if well_laid() and place_kinds(): break
	trail=[at]

# Walkers set out from the camp and end at the shop, and their steps make the roads.
func lay_roads():
	nodes.clear()
	roads.clear()
	var camp=rng.randi_range(1,LANES-2)
	var shop=rng.randi_range(1,LANES-2)
	at=Vector2i(camp,0)
	nodes[at]="camp"
	for walker in 4:
		var lane=camp
		for layer in SHOP_LAYER:
			var steps=[]
			for m in [lane-1,lane]:
				if m<0 or m>LANES-2: continue
				for to in [m,m+1]:
					if absi(to-shop)<SHOP_LAYER-layer: steps.append([m,to])
			var step=pick(steps)
			join(step[0],layer,lane,step[1])
			lane=step[1]
			nodes[Vector2i(lane,layer+1)]=""
	nodes[Vector2i(shop,SHOP_LAYER)]="shop"
	nodes[Vector2i(shop,BOSS_LAYER)]="boss"
	join(pick([shop-1,shop]),SHOP_LAYER,shop,shop)

func join(m,layer,from,to):
	var p=Vector2i(m,layer)
	if not roads.has(p): roads[p]=[[],[]]
	if from not in roads[p][0]: roads[p][0].append(from)
	if to not in roads[p][1]: roads[p][1].append(to)

# Every layer offers a choice, and so do plenty of the nodes along the way.
func well_laid():
	for layer in range(1,SHOP_LAYER):
		if layer_nodes(layer).size()<2: return false
	var forks=0
	for p in nodes:
		if ahead(p).size()>1: forks+=1
	return ahead(at).size()>1 and forks>=5

func layer_nodes(layer):
	var found_here=[]
	for lane in LANES:
		if nodes.has(Vector2i(lane,layer)): found_here.append(Vector2i(lane,layer))
	return found_here

# The nodes one step on from this one.
func ahead(p):
	var reached=[]
	for m in [p.x-1,p.x]:
		var road=roads.get(Vector2i(m,p.y))
		if not road or p.x not in road[0]: continue
		for lane in road[1]:
			if Vector2i(lane,p.y+1) not in reached: reached.append(Vector2i(lane,p.y+1))
	return reached

func behind(p):
	return layer_nodes(p.y-1).filter(func(q): return p in ahead(q))

# The road hex on the way from one node to the next.
func road_between(p,q):
	for m in [p.x-1,p.x]:
		var road=roads.get(Vector2i(m,p.y))
		if road and p.x in road[0] and q.x in road[1]: return Vector2i(m,p.y)
	return null

# Three layers move the count of battles on. Whichever way a node is reached, the count
# there is the layer's own or one more, so every route ends on FEWEST_BATTLES or one more.
func place_kinds():
	var turns=[1]+shuffled(range(2,SHOP_LAYER)).slice(0,FEWEST_BATTLES-1)
	if 2 in turns and 3 in turns: turns=[1,3,5]
	var counts={at:[0,0]}
	var due=0
	var quiet=[]
	for layer in range(1,SHOP_LAYER):
		if layer in turns: due+=1
		for p in layer_nodes(layer):
			var before=behind(p)
			var low=before.map(func(q): return counts[q][0]).min()
			var high=before.map(func(q): return counts[q][1]).max()
			var needed=low<due
			var allowed=high<=due
			var battle=needed or (allowed and rng.randf()<EXTRA_BATTLE_CHANCE)
			counts[p]=[low+int(battle),high+int(battle)]
			if battle: nodes[p]="battle"
			else: quiet.append(p)
	var kinds=["boon","boon","treasure","treasure","event","event"]
	if quiet.size()<kinds.size(): return false
	while kinds.size()<quiet.size(): kinds.append("event" if rng.randf()<.6 else "treasure")
	# Of several deals, keep the one that repeats itself the least along the roads.
	var best=null
	var least=INF
	for deal in 24:
		kinds=shuffled(kinds)
		for i in quiet.size(): nodes[quiet[i]]=kinds[i]
		var repeats=0
		for p in quiet:
			for q in ahead(p): repeats+=int(nodes[q]==nodes[p])
		if repeats<least:
			least=repeats
			best=kinds
	for i in quiet.size(): nodes[quiet[i]]=best[i]
	return true

# The most battles still to come on any route from here, not counting the boss.
func battles_ahead(p):
	var most=0
	for q in ahead(p): most=maxi(most,battles_ahead(q)+int(nodes[q]=="battle"))
	return most

# How far up the map the party can see.
func sight():
	return SIGHT[mini(1,boons.count("darkvision"))]

func in_sight(p):
	return p.y<=at.y+sight()

# --- The party ---------------------------------------------------------------------
# Two heroes for the first map, and one more for each map after.
func party_goal():
	return map+2

func recruits():
	var open=[]
	for k in Battle.CLASSES.size():
		for e in Battle.elements_of(k):
			var same=party.filter(func(hero): return hero.k==k and hero.e==e).size()
			if same<(COLORLESS_LIMIT if k in Battle.COLORLESS_CLASSES else 1): open.append([k,e])
	return open

# Three heroes of different classes, whose names nobody in the party has.
func offer_heroes():
	stage="draft"
	offer=[]
	var taken=party.map(func(hero): return hero.name)
	var names=shuffled(NAMES.filter(func(each): return each not in taken))
	var open=recruits()
	var classes=[]
	for each in open:
		if each[0] not in classes: classes.append(each[0])
	for k in shuffled(classes).slice(0,CHOICES):
		var kind=pick(open.filter(func(each): return each[0]==k))
		offer.append({"name":names.pop_back(),"k":k,"e":kind[1],"unique":starting_skill(k),"skills":[]})

func starting_skill(k):
	return pick(Skills.STARTING[k])

func recruit(i):
	party.append(offer[i])
	if party.size()<party_goal(): offer_heroes()
	else: to_map()
	save()

func to_map():
	stage="map"
	offer=[]
	found=0

# A hero's stats with everything they've learned and the party's boosts.
func stats_of(hero):
	return Skills.stats_of(hero,Battle.STATS[hero.k].duplicate(),boons)

# --- Moving on ---------------------------------------------------------------------
func travel(p):
	if stage!="map" or p not in ahead(at): return false
	at=p
	trail.append(p)
	enter(nodes[p])
	save()
	return true

func enter(kind):
	match kind:
		"battle","boss": prepare_fight(kind=="boss")
		"treasure":
			stage="treasure"
			gain(rng.randi_range(35,50)+10*map)
		"boon":
			stage="boon"
			offer_boons()
		"gift":
			stage="reward"
			found=0
			offer_skills(CHOICES)
		"shop":
			stage="shop"
			# The price only falls part of the way back between shops.
			shop_level=shop_level>>1
			sold=[]
			offer_skills(SHOP_ITEMS)
		"event":
			stage="event"
			var ends=["treasure","treasure","boon","gift"]
			if map_battles+battles_ahead(at)<MOST_BATTLES: ends+=["battle","battle"]
			outcome=pick(ends)

# Skills that somebody in the party could use. `past` are ones already turned down.
func offer_skills(count,past=[]):
	var open=Skills.PERSONAL.keys().filter(func(id): return id not in past and party.any(func(hero): return Skills.suits(id,hero)))
	# A shop's goods stay as they are, and so does a choice that was already swapped.
	if count!=CHOICES or past: open.erase("reroll")
	offer=shuffled(open).slice(0,count)

func offer_boons(past=[]):
	var open=Skills.PARTY.keys().filter(func(id): return id not in past and not (id in Skills.ONCE and id in boons))
	if past: open.erase("party_reroll")
	if boons.count("loyal_customer")*DISCOUNT>=1: open.erase("loyal_customer")
	if not can_swap(): open.erase("identity_theft")
	offer=shuffled(open).slice(0,CHOICES)

func can_swap():
	return party.size()>1 and party.any(func(hero): return not hero.skills.is_empty())

# Trades every choice on offer for new ones, once.
func reroll():
	if stage=="boon": offer_boons(offer)
	else: offer_skills(CHOICES,offer)
	save()

func gain(amount):
	found=amount
	coins+=amount

# On from an event to what it turned out to be.
func face_event():
	enter(outcome)
	save()

func leave():
	to_map()
	save()

func learn(i,who):
	if offer[i]=="reroll":
		reroll()
		return
	party[who].skills.append(offer[i])
	if nodes[at]=="boss": next_map()
	else: to_map()
	save()

# `pair` are the two heroes Identity Theft was played on.
func take_boon(i,pair=[]):
	match offer[i]:
		"party_reroll":
			reroll()
			return
		"identity_theft":
			var kept=party[pair[0]].skills
			party[pair[0]].skills=party[pair[1]].skills
			party[pair[1]].skills=kept
		_: boons.append(offer[i])
	to_map()
	save()

func price():
	return discounted(PRICE+PRICE_STEP*shop_level)

func discounted(full):
	return roundi(full*maxf(0,1-DISCOUNT*boons.count("loyal_customer")))

func refresh_price():
	return maxi(REFRESH_LEAST,discounted(REFRESH_PRICE+REFRESH_STEP*refreshes))

# Puts other skills on every shelf, sold or not.
func refresh():
	if stage!="shop" or coins<refresh_price(): return false
	coins-=refresh_price()
	refreshes+=1
	sold=[]
	offer_skills(SHOP_ITEMS,offer)
	save()
	return true

func can_buy(i):
	return i not in sold and coins>=price()

func buy(i,who):
	if not can_buy(i) or not Skills.suits(offer[i],party[who]): return false
	coins-=price()
	shop_level+=1
	sold.append(i)
	party[who].skills.append(offer[i])
	save()
	return true

func next_map():
	map+=1
	make_map()
	offer_heroes()

# --- Battles -----------------------------------------------------------------------
func prepare_fight(boss):
	stage="battle"
	var count=party.size()
	var foes=[]
	var healers=0
	for i in count:
		var lead=boss and i==0
		# A boss is never a class that keeps out of the fight, and a pair has no Healer.
		var options=[0,1,2,4] if lead else ([0,1,2,3,4,5] if count>2 and healers==0 else [0,1,2,3,4])
		var k=pick(options)
		healers+=int(k==5)
		var foe={"k":k,"e":pick(Battle.elements_of(k)),"boss":lead}
		foe.merge(foe_skills(k,map+int(lead)))
		foe.s=Skills.stats_of(foe,foe_stats(k,lead),[])
		if lead: foe.name=pick(BOSS_NAMES)
		foes.append(foe)
	fight={"seed":rng.randi_range(1,1000000),"boss":boss,"foes":foes}

# An enemy's starting skill, and as many different others as asked for.
func foe_skills(k,count):
	# A Sage with nothing else to learn would have no skill at all.
	var starts=Skills.STARTING[k].filter(func(id): return count>0 or id!="sage")
	var foe={"k":k,"unique":pick(starts),"skills":[]}
	for id in shuffled(Skills.PERSONAL.keys()):
		if foe.skills.size()>=count: break
		if id not in Skills.NOT_FOR_FOES and Skills.suits(id,foe): foe.skills.append(id)
	return {"unique":foe.unique,"skills":foe.skills}

func foe_stats(k,boss):
	var s=Battle.STATS[k].duplicate()
	for stat in FOE_GROWTH:
		for i in Skills.STATS[stat]: s[i]=maxi(1,s[i]+roundi(FOE_START[stat]+FOE_GROWTH[stat]*battles))
	if boss:
		for i in s.size(): s[i]+=BOSS_GAINS[i]
		s[0]=roundi(s[0]*BOSS_HP)
	return s

# Puts this fight on a board. The party always starts in full health.
func set_board(b):
	undos=UNDOS+MORE_UNDOS*boons.count("divine_intervention")
	var allies=[]
	for hero in party:
		var u=b.make_unit(hero.k,hero.e,Vector2i.ZERO,false)
		u.merge({"name":hero.name,"skills":Skills.all_of(hero),"boons":boons.duplicate(),"s":stats_of(hero)},true)
		u.hp=u.s[0]
		allies.append(u)
	var foes=[]
	for foe in fight.foes:
		var u=b.make_unit(foe.k,foe.e,Vector2i.ZERO,true)
		# A battle saved by an older build has enemies without any skills.
		var learned=Skills.all_of(foe) if foe.has("skills") else []
		u.merge({"s":foe.s.duplicate(),"boss":foe.boss,"skills":learned},true)
		if foe.has("name"): u.name=foe.name
		u.hp=u.s[0]
		foes.append(u)
	b.setup_fight(fight.seed,allies,foes)

func win_fight():
	battles+=1
	if fight.boss:
		gain(60+20*map)
		if map==MAPS-1:
			stage="won"
			save()
			return
	else:
		map_battles+=1
		gain(20+6*map+rng.randi_range(0,6))
	stage="reward"
	offer_skills(CHOICES)
	save()

func lose_fight():
	stage="lost"
	save()
