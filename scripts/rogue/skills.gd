extends RefCounted

# What a Rogue run can give a hero, or the whole party. Each line is its name, its icon,
# its color and what it does. The icon is one from paint.gd, with a smaller one in the
# corner after a colon. The ones that only raise stats say how much in GAINS, and the rest
# are battle.gd's and run.gd's to carry out. Saved runs hold the keys, so a key shouldn't
# be renamed without a line in RENAMED.
const RED=Color("d9503f")
const BLUE=Color("3f7fb5")
const GOLD=Color("b9781c")
const GREEN=Color("2f9a66")
const PURPLE=Color("7b5fc0")
const WINE=Color("9c3350")
const TEAL=Color("23858f")
const SLATE=Color("5c7283")
const PERSONAL={
	"reroll":["Reroll","dice",SLATE,"Swap these choices for new ones, once."],
	"gambler":["Gambler","dice:star",WINE,"Crits deal +4 damage. Glances deal -2."],
	"reliable":["Reliable","check:sword",RED,"Glances deal +4 damage. Crits deal -2."],
	"entangle":["Entangle","vine",GREEN,"Enemies it damages move 1 tile less for a turn."],
	"shatter":["Shatter","crack",PURPLE,"Enemies it damages have -3 Atk and Def for a turn."],
	"canto":["Canto","boot:next",TEAL,"Can move 1 tile after attacking or assisting."],
	"shove":["Shove","push",SLATE,"Pushes an enemy 1 tile away after attacking."],
	"grapple":["Grapple","pull",SLATE,"Steps back after attacking, pulling the enemy along."],
	"savior":["Savior","heart:boot",TEAL,"Can always move next to an ally under half health."],
	"beacon":["Beacon","beacon",GOLD,"Allies within 2 tiles can move to any tile beside it."],
	"advocate":["Advocate","heart:star",GREEN,"Heals itself 10 HP when supporting an ally."],
	"renewal":["Renewal","retry:heal",GREEN,"Heals 10 HP at the start of every even turn."],
	"snacks":["Snacks","apple",GREEN,"Heals 10 HP on a turn it only waits."],
	"animal_friend":["Animal Friend","paw",GREEN,"Heals 10 HP when its turn starts beside a Cavalier or Flier."],
	"bloodlust":["Bloodlust","drop",WINE,"Heals 25% of the damage it deals when attacking."],
	"vampire":["Vampire","fang",WINE,"Heals half its health when its attack defeats an enemy."],
	"savage_blow":["Savage Blow","burst",RED,"After attacking, 5 damage to other enemies within 3 tiles of its target."],
	"specialist":["Specialist","specialist",PURPLE,"Elements count double, both for it and against it."],
	"haste":["Haste","boot:up",TEAL,"+1 move range."],
	"sniper":["Sniper","target:up",GOLD,"+1 attack and assist range."],
	"omni":["Omni Counter","omni",BLUE,"Counterattacks from any distance."],
	"barding":["Barding","wing:shield",BLUE,"Archers deal it no bonus damage."],
	"guardian":["Guardian","shield:heart",BLUE,"Once a turn, takes an attack meant for an ally beside it."],
	"galeforce":["Galeforce","gust",RED,"Once a turn, can move and act again after defeating an enemy."],
	"deathmatch":["Deathmatch","fight:retry",RED,"Once a turn, can attack again from its place if its target survives."],
	"coach":["Coach","whistle",GOLD,"Once a turn, can move and act again after supporting an ally."],
	"pass":["Pass","pass",TEAL,"Can move through enemies."],
	"entrench":["Entrench","shield:down",BLUE,"+4 Def after a turn it only waits, until its next."],
	"commander":["Commander","flag:sword",RED,"Adjacent allies deal +3 damage."],
	"defender":["Defender","flag:shield",BLUE,"Adjacent allies take 3 less damage."],
	"killstreak":["Killstreak","skull:up",WINE,"+3 Atk and Skill for a turn after its attack defeats an enemy."],
	"lone_wolf":["Lone Wolf","moon",PURPLE,"+3 Atk when fighting with no ally beside it."],
	"pack_tactics":["Pack Tactics","paw:sword",RED,"+3 Atk when fighting with an ally beside it."],
	"sprinter":["Sprinter","flag:boot",GOLD,"+3 Atk, Def and Skill on turn 1, then 1 less every turn, even below 0."],
	"hermit":["Hermit","camp:up",GREEN,"+1 Atk, Def and Skill each turn, up to +3. Starting a turn beside an ally resets it."],
	"hot_streak":["Hot Streak","0:up",RED,"+1 Atk, Def and Skill after attacking with a Hit or Crit, up to +3. Less resets it."],
	"perfectionist":["Perfectionist","target:heart",WINE,"Heals 10 HP when it attacks with a Crit. Loses 5 HP when it doesn't."],
	"outnumbered":["Underdog","fight:up",PURPLE,"+1 Atk, Def and Skill for each enemy within 3 tiles."],
	"long_haul":["Long Haul","swap:next",TEAL,"Carry, Pull and Push go 1 tile farther when there's room."],
	"hp_up":["HP Up","heart:up",GREEN,"+5 HP."],
	"atk_up":["Atk Up","sword:up",RED,"+2 Atk."],
	"def_up":["Def Up","shield:up",BLUE,"+2 Def."],
	"skill_up":["Skill Up","skill:up",GOLD,"+2 Skill."],
	"fierce_blow":["Fierce Blow","sword:next",RED,"+4 Atk when attacking first."],
	"sturdy_blow":["Sturdy Blow","shield:next",BLUE,"+4 Def when attacking first."],
	"fierce_stance":["Fierce Stance","sword:back",RED,"+4 Atk when attacked."],
	"sturdy_stance":["Sturdy Stance","shield:back",BLUE,"+4 Def when attacked."],
	"defiant_atk":["Defiant Atk","sword:low",WINE,"+4 Atk under 25% health."],
	"defiant_def":["Defiant Def","shield:low",WINE,"+4 Def under 25% health."],
	"defiant_skill":["Defiant Skill","skill:low",WINE,"+4 Skill under 25% health."],
	"vantage":["Vantage","eye:sword",PURPLE,"At half health or less, counterattacks first."],
	"winged_boots":["Winged Boots","boot:wing",TEAL,"Crosses land as a Flier does, and gets no cover from it."],
	"stealth":["Stealth","cloak",SLATE,"Enemies leave it alone while they can reach someone else."],
	"miracle":["Miracle","star:heart",GOLD,"May survive a fatal blow with 1 HP. 3% for each Skill, up to 50%."],
}
const PARTY={
	"loyal_customer":["Loyal Customer","shop",GREEN,"Shops charge the party 25% less."],
	"divine_intervention":["Divine Intervention","undo",GOLD,"+3 uses of Undo in every battle."],
	"identity_theft":["Identity Theft","swap",PURPLE,"Choose two heroes to swap all their skills."],
	"darkvision":["Darkvision","eye",SLATE,"See 4 nodes ahead on the map, not 2."],
	"party_reroll":["Reroll","dice",SLATE,"Swap these choices for new ones, once."],
	"party_hp_up":["HP Up","heart:up",GREEN,"Everyone has +5 HP."],
	"workout":["Workout","sword:up",RED,"Everyone has +2 Atk."],
	"armored":["Armored","shield:up",BLUE,"Everyone has +2 Def."],
	"trained":["Trained","skill:up",GOLD,"Everyone has +2 Skill."],
}
# What a hero may start out with, one to a hero and only for its class (STARTING). These are
# never for sale and never leave the hero they came with.
const UNIQUE={
	"fury":["Fury","burst:up",RED,"+2 Atk, Def and Skill. Takes 3 damage after every fight."],
	"reckless":["Reckless","sword:crack",WINE,"+4 Atk, but -4 Def."],
	"bandit":["Bandit","terrain_def:up",GREEN,"+3 Atk, Def and Skill on a Forest or Mountain."],
	"endurance":["Endurance","boot:check",TEAL,"No terrain it can cross slows it down."],
	"momentum":["Momentum","horse:sword",RED,"+1 Atk for each tile moved before attacking, up to +4."],
	"vanguard":["Vanguard","horse:shield",BLUE,"+1 Def for each tile moved before attacking, up to +4."],
	"courier":["Courier","horse:heart",TEAL,"Allies it carries have +4 Def for a turn."],
	"nomad":["Nomad","horse:up",GREEN,"+2 Atk and Def on Grass or a Bridge."],
	"dive":["Dive","wing:down",RED,"Enemies it attacks get no Def from their terrain."],
	"vulture":["Vulture","wing:skull",WINE,"+4 Atk if its foe starts the fight under 50% health."],
	"evasive":["Evasive","gust:shield",BLUE,"+4 Def against the first attack on it each turn."],
	"tailwind":["Tailwind","wing:up",GOLD,"Allies it carries have +3 Atk for a turn."],
	"cocky":["Cocky","crown:up",GOLD,"+2 Atk after a turn without being hurt, until it's hurt."],
	"mobile":["Mobile","bow:boot",TEAL,"2 move range. Attacks from exactly 2 tiles away."],
	"scrappy":["Scrappy","bow:fight",RED,"Attacks from 1 to 3 tiles away."],
	"overwatch":["Overwatch","bow:eye",GOLD,"Once a turn, hits an enemy in its range for 5 damage before it can attack an ally."],
	"pierce":["Pierce","magic:target",PURPLE,"+3 Atk if its foe starts the fight over 75% health."],
	"fragile":["Fragile","magic:heart",WINE,"+3 Atk if it starts the fight over 75% health."],
	"sage":["Sage","eye:magic",GOLD,"+1 Atk, Def and Skill for each skill it learns, up to +3."],
	"siege":["Siege","tower",SLATE,"1 move range. Attacks from 2 or 3 tiles away."],
	"mercy":["Mercy","heal:heart",GREEN,"Healing an ally also heals whoever is worst off for half as much."],
	"bardic":["Bardic","music",GOLD,"Allies it heals have +2 Atk, Def and Skill for a turn."],
	"balanced":["Balanced","heal:sword",PURPLE,"Hurting an enemy doubles its next heal. Healing gives its next attack +5 Atk."],
	"overflow":["Overflow","drop:heal",BLUE,"Healing an ally also heals everyone beside them for half as much."],
}
# By class, in the order of Battle.CLASSES.
const STARTING=[["fury","reckless","bandit","endurance"],["momentum","vanguard","courier","nomad"],["dive","vulture","evasive","tailwind"],["cocky","mobile","scrappy","overwatch"],["pierce","fragile","sage","siege"],["mercy","bardic","balanced","overflow"]]
const SAGE_MOST=3
# What only helps someone who plays minigames, chooses rewards or is up against the AI.
const NOT_FOR_FOES=["reroll","gambler","reliable","perfectionist","skill_up","defiant_skill","stealth"]
# Atk is both kinds of attack, and Def both kinds of defense.
const GAINS={"hp_up":{"hp":5},"party_hp_up":{"hp":5},"atk_up":{"atk":2},"def_up":{"def":2,"res":2},"skill_up":{"skl":2},
	"workout":{"atk":2},"armored":{"def":2,"res":2},"trained":{"skl":2},
	"fury":{"atk":2,"def":2,"res":2,"skl":2},"reckless":{"atk":4,"def":-4,"res":-4}}
# Where each stat sits in Battle.STATS.
const STATS={"hp":[0],"atk":[1,2],"def":[3],"res":[4],"skl":[5]}
# A second one of these would add nothing. The rest add up.
const ONCE=["entangle","canto","shove","grapple","savior","beacon","vampire","specialist","sniper","omni","barding","guardian","galeforce","deathmatch","coach","pass","vantage","winged_boots","stealth","miracle","darkvision","long_haul"]
# These happen when they're picked, and nobody keeps them.
const AT_ONCE=["reroll","party_reroll","identity_theft"]
# The skills of 1.062, for runs saved by it.
const RENAMED={"hearty":"hp_up","keen":"atk_up","iron":"def_up","moon":"def_up","deft":"skill_up","brawler":"atk_up","oak":"def_up","duelist":"atk_up","feather":"def_up","boots":"def_up",
	"hearth":"party_hp_up","drums":"workout","oath":"armored","veil":"armored","clover":"trained"}

static func find(id):
	for table in [PERSONAL,PARTY]:
		if table.has(id): return table[id]
	return UNIQUE[id]

static func known(id):
	return PERSONAL.has(id) or PARTY.has(id)

# The one a hero started with, if any, then what they've learned.
static func all_of(hero):
	var first=hero.get("unique","")
	return ([first] if first else [])+hero.skills

# The skills this build knows, by the names it has for them.
static func renewed(ids):
	return ids.map(func(id): return RENAMED.get(id,id)).filter(known)

# Whether a hero has any use for a skill.
static func suits(id,hero):
	if id in ONCE and id in hero.skills: return false
	match id:
		"barding": return hero.k==2
		"winged_boots": return hero.k!=2
		# Archers and Healers are Colorless, so no element counts for or against them.
		"specialist": return hero.k not in [3,5]
		# A Swap has no farther to go, and a Heal moves nobody.
		"long_haul": return hero.k not in [0,5]
		"shove": return "grapple" not in hero.skills
		"grapple": return "shove" not in hero.skills
	return true

static func add_to(stats,ids):
	for id in ids:
		var gains=GAINS.get(id,{})
		for stat in gains:
			for i in STATS[stat]: stats[i]+=gains[stat]
	return stats

# A hero's stats with all their skills and the party's boosts.
static func stats_of(hero,stats,boons):
	add_to(stats,all_of(hero)+boons)
	if hero.get("unique","")=="sage":
		for i in range(1,stats.size()): stats[i]+=mini(SAGE_MOST,hero.skills.size())
	return stats

# Each different one with how many times it was taken, in the order they came.
static func tally(ids):
	var counts={}
	for id in ids: counts[id]=counts.get(id,0)+1
	return counts
