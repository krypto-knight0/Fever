extends RefCounted

# A log of each launch, kept so a crash on a player's phone can be looked into later.
# It holds what the game was doing, and every error the engine or a script reports.
# The last few launches are kept, each in its own file, and every line reaches the
# disk at once, so nothing is lost if the game dies. Settings exports them as one file.
const KEEP=6
const MOST_BYTES=240000
# Notes about what the game is doing still fit after the errors have filled a log.
const SPARE_BYTES=40000
const CLOSED="Closed"
const AWAY="In the background"
const BACK="Back again"
# Words of an Android crash trace to keep.
const MOST_TRACE=60000
static var folder="user://sessions"
static var file:FileAccess
static var path=""
static var watcher
static var written=0
static var busy=false
static var lock=Mutex.new()
static var seen={}
# Script errors so far, for spotting a round that can't go on.
static var script_errors=0
static var last_ended_badly=false

# Hears everything the engine prints or complains about, on any thread.
class Watcher extends Logger:
	var owner_log
	func _log_message(message,error):
		owner_log.heard("error" if error else "print",message.strip_edges())
	func _log_error(function,source,line,code,rationale,_notify,type,traces):
		var text=(rationale if rationale else code)+"  ["+source+":"+str(line)+" "+function+"]"
		for trace in traces:
			if trace and trace.get_frame_count()>0: text+="\n"+trace.format(4)
		if type==ERROR_TYPE_SCRIPT: owner_log.script_errors+=1
		owner_log.heard(["ERROR","WARNING","SCRIPT ERROR","SHADER ERROR"][clampi(type,0,3)],text)

static func begin():
	if file: return
	DirAccess.make_dir_recursive_absolute(folder)
	var before=sessions()
	last_ended_badly=not before.is_empty() and ended_badly(FileAccess.get_file_as_string(before[0]))
	for old in before.slice(KEEP-1): DirAccess.remove_absolute(old)
	# The count keeps two launches in one second apart, and in order.
	var id=int(Time.get_unix_time_from_system())
	while FileAccess.file_exists(folder.path_join(str(id)+".log")): id+=1
	if not before.is_empty(): id=maxi(id,int(before[0].get_file())+1)
	path=folder.path_join(str(id)+".log")
	file=FileAccess.open(path,FileAccess.WRITE)
	if not file: return
	written=0
	seen.clear()
	script_errors=0
	note("Fever "+str(ProjectSettings.get_setting("application/config/version"))+"  "+Time.get_datetime_string_from_system(false,true))
	note(" ".join([OS.get_name(),OS.get_version(),OS.get_model_name(),Engine.get_architecture_name(),str(OS.get_processor_count())+" cores"]))
	note("Graphics: "+RenderingServer.get_video_adapter_name()+", "+RenderingServer.get_video_adapter_api_version()+", screen "+str(DisplayServer.screen_get_size()))
	note("Memory: "+str(OS.get_memory_info()))
	if last_ended_badly: note("The launch before this one ended unexpectedly.")
	if not watcher:
		watcher=Watcher.new()
		watcher.owner_log=load("res://scripts/game_log.gd")
		OS.add_logger(watcher)

static func finish():
	note(CLOSED)
	if watcher: OS.remove_logger(watcher)
	watcher=null
	file=null

# Something the game did.
static func note(text):
	write(text,MOST_BYTES+SPARE_BYTES)

# The game's health, beside what it's doing.
static func pulse(text):
	note(text+"  | "+str(Engine.get_frames_per_second())+" fps, memory "+megabytes(Performance.MEMORY_STATIC)+", graphics "+megabytes(Performance.RENDER_VIDEO_MEM_USED)+", "+str(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))+" nodes"+whole_process())

# The engine only counts memory it asked for itself. The graphics driver's share shows
# in what Android counts for the whole process, and a phone's driver can fill that up.
# Each time it grows by this many MB, the log lists what it's made of.
const GROWTH_STEP=400
static var most_resident=0

static func whole_process():
	if OS.get_name()!="Android": return ""
	var found=resident(system_text("/proc/self/status"))
	if found<=0: return ""
	if found>=most_resident+GROWTH_STEP:
		most_resident=found
		note("Memory in use: "+largest_maps(system_text("/proc/self/maps")))
	return ", whole game "+str(found)+" MB"

static func resident(status):
	for line in status.split("\n"):
		if line.begins_with("VmRSS:"): return roundi(line.to_int()/1024.0)
	return 0

# How many pieces the process's memory is in, and which names have the most. Android
# allows about 65,000 pieces.
static func largest_maps(maps):
	var total=0
	var counts={}
	var sizes={}
	for line in maps.split("\n",false):
		var parts=line.split(" ",false)
		var ends=parts[0].split("-")
		if ends.size()<2: continue
		total+=1
		var named=" ".join(parts.slice(5)).get_file() if parts.size()>5 else "unnamed"
		counts[named]=counts.get(named,0)+1
		sizes[named]=sizes.get(named,0)+ends[1].hex_to_int()-ends[0].hex_to_int()
	var names=counts.keys()
	names.sort_custom(func(a,b): return counts[a]>counts[b])
	return str(total)+" pieces, mostly "+", ".join(names.slice(0,6).map(func(n): return n+" x"+str(counts[n])+" ("+str(sizes[n]/1048576)+" MB)"))

static func system_text(from):
	var java=Engine.get_singleton("JavaClassWrapper") if Engine.has_singleton("JavaClassWrapper") else null
	if not java or int(OS.get_version())<13: return ""
	var kind=java.wrap("java.io.FileInputStream")
	if not kind: return ""
	var stream=kind.FileInputStream(from)
	if not stream: return ""
	var bytes=stream.readAllBytes()
	stream.close()
	return bytes.get_string_from_ascii() if bytes is PackedByteArray else ""

static func megabytes(monitor):
	return str(roundi(Performance.get_monitor(monitor)/1048576.0))+" MB"

# An error that repeats every frame would fill the log, so it's only counted.
static func heard(kind,text):
	lock.lock()
	if not busy:
		var count=seen.get(text,0)+1
		seen[text]=count
		if count<=3: write(kind+": "+text,MOST_BYTES)
		elif count in [10,100,1000,10000]: write(kind+" again, "+str(count)+" times: "+text.get_slice("\n",0),MOST_BYTES)
	lock.unlock()

static func write(text,limit):
	lock.lock()
	# Writing can fail and be reported too, which mustn't come back here.
	if file and not busy:
		busy=true
		var line="%9.3f  %s" % [Time.get_ticks_msec()/1000.0,text]
		if written+line.length()<limit:
			file.store_line(line)
			file.flush()
			written+=line.length()+1
		busy=false
	lock.unlock()

# Every launch's log, newest first.
static func sessions():
	var found=[]
	for each in DirAccess.get_files_at(folder):
		if each.ends_with(".log"): found.append(folder.path_join(each))
	found.sort()
	found.reverse()
	return found

# A phone may close a game that's in the background, so that isn't a crash.
static func ended_badly(text):
	return text!="" and not text.strip_edges().ends_with(CLOSED) and text.rfind("  "+AWAY+"\n")<=text.rfind("  "+BACK+"\n")

# Everything kept, the launch before this one first, as that's the one that matters.
static func report():
	var parts=["Fever log, saved "+Time.get_datetime_string_from_system(false,true)]
	var system=android_exits()
	if system: parts.append("=== What Android says about earlier exits ===\n"+system)
	var all=sessions()
	var order=all.slice(1,2)+all.slice(0,1)+all.slice(2)
	for each in order:
		var text=FileAccess.get_file_as_string(each)
		var title="This launch" if each==path else ("The launch before" if all.find(each)==1 else "An earlier launch")
		if each!=path and ended_badly(text): title+=", which ended unexpectedly"
		parts.append("=== "+title+" ===\n"+text)
	return "\n\n".join(parts)

# Android 11 and later remember why an app stopped: a crash, too little memory, or
# not answering. It's only asked when exporting, so it can't get in the way of play.
static func android_exits():
	if OS.get_name()!="Android" or int(OS.get_version())<11 or not Engine.has_singleton("AndroidRuntime"): return ""
	var context=Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if not context: return ""
	var manager=context.getSystemService("activity")
	if not manager: return ""
	var exits=manager.getHistoricalProcessExitReasons(context.getPackageName(),0,5)
	if not exits: return ""
	var lines=[]
	for i in exits.size():
		var each=exits.get(i)
		if not each: continue
		lines.append(str(each.toString()))
		# 5 is a crash in native code and 6 is not answering. Both leave a trace.
		if int(each.getReason()) in [5,6] and int(OS.get_version())>=13:
			var stream=each.getTraceInputStream()
			if stream: lines.append(words_in(stream.readAllBytes()))
	return "\n".join(lines)

# The readable text in a trace, which is otherwise packed as binary.
static func words_in(bytes):
	if not bytes is PackedByteArray: return ""
	var found=PackedStringArray()
	var start=-1
	var total=0
	for i in bytes.size()+1:
		var plain=i<bytes.size() and bytes[i]>=32 and bytes[i]<127
		if plain and start<0: start=i
		elif not plain and start>=0:
			if i-start>=5:
				found.append(bytes.slice(start,i).get_string_from_ascii())
				total+=i-start
				if total>MOST_TRACE: break
			start=-1
	return "\n".join(found)
