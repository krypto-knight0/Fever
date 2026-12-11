extends RefCounted

# The best endless Practice score for each minigame, by its Registry id, kept between
# launches. Tests point `path` somewhere of their own.
static var path="user://practice_best.cfg"
static var scores={}
static var loaded=false

static func load_scores():
	if loaded: return
	loaded=true
	scores.clear()
	options.clear()
	var file=ConfigFile.new()
	if file.load(path)!=OK: return
	for key in file.get_section_keys("best") if file.has_section("best") else []:
		scores[int(key)]=int(file.get_value("best",key,0))
	for key in file.get_section_keys("options") if file.has_section("options") else []:
		options[key]=file.get_value("options",key)

static func best(k):
	load_scores()
	return scores.get(k,0)

# Keeps a run's score if it beats the best. Returns whether it did.
static func record(k,score):
	load_scores()
	if score<=best(k): return false
	scores[k]=score
	var file=ConfigFile.new()
	file.load(path)
	file.set_value("best",str(k),score)
	file.save(path)
	return true

# The Practice panel's own choices, such as its element, kept in the same file.
static var options={}
static func option(key,default):
	load_scores()
	return options.get(key,default)

static func set_option(key,value):
	load_scores()
	options[key]=value
	var file=ConfigFile.new()
	file.load(path)
	file.set_value("options",key,value)
	file.save(path)

# Forgets every score, and where they were read from, for a test that changes `path`.
static func reset():
	loaded=false
	scores.clear()
	options.clear()
