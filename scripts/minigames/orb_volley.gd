extends "res://scripts/minigames/minigame.gd"

# Cast orbs up into the cluster overhead, off the walls if need be. Three or more of a
# color touching burst, and any left hanging from nothing fall with them. Orbs of the
# mage's own element add a bonus, up to a limit for each cast. The launcher takes a
# moment to ready each orb, and a touch before then is ignored, so aiming beats casting
# fast: a cast that bursts nothing costs points, and every few of them push down a new
# row. Tapping the next orb swaps it into the launcher.
const GOALS=[10,22,42]
const LIMIT=10.0
const FINISH_LENGTH=.83
const REWARD="crystal"
const FINISH_CUE="crystal"
const GOAL="Pop three or more of a color"
const CUE="Drag to aim, tap the next orb to swap"
const SCENE=preload("res://scripts/minigames/orb_volley_scene.gd")
const COLORS=[Color("fb7252"),Color("459de9"),Color("32c28d"),Color("b077e7"),Color("ffc353")]
const ICONS=["0","1","2","star","shield"]

# --- The cluster -----------------------------------------------------------------------
# A hex grid hung from the top: rows alternate between eight orbs and seven set half an
# orb in, as `parity` says.
const RADIUS=38.0
const COLUMNS=8
const ROW_HEIGHT=65.818
const TOP=172.0
const LEFT=(720.0-RADIUS*2.0*COLUMNS)*.5
const RIGHT=720.0-LEFT
const START_ROWS=6
const MAX_ROWS=12
# A new row pushes in after this many casts that burst nothing.
const PUSH_EVERY=3
# How often a new orb takes a neighbor's color, so there are clusters to aim at.
const CLUMP=.35
# What each orb that falls away is worth, against one for each that bursts.
const DROP_WORTH=1
# What a cast that bursts nothing costs.
const MISS_COST=2

# --- Casting ---------------------------------------------------------------------------
const LAUNCHER=Vector2(360,1110)
const NEXT_AT=Vector2(470,1170)
const SHOT_SPEED=2300.0
# How long the launcher takes to ready the next orb once the last has landed.
const RELOAD=.45
# How long touches are ignored when the round starts by itself, as they may be meant for
# the map it came from.
const CALM=.3
# How near the next orb a touch swaps it in.
const SWAP_REACH=72.0
# A cast sticks this near another orb: a little under touching, so it slips through a gap
# it nearly fits.
const STICK=RADIUS*1.75
# The lowest a cast can go, in radians above level.
const MIN_RISE=.17
const BONUS_CAP=4
const POPUP_TIME=.85
const FALL_GRAVITY=2600.0

var grid={}
var parity=0
var current=0
var next=0
var shot={}
var aim=Vector2.ZERO

var casts=0
var misses=0
# How long until the launcher is ready again.
var reload_left=0.0
var swaps=0
# Whether the touch under way began on the next orb, to swap it in.
var swapping=false
var calm=false
# Orbs falling away: where, how fast and what color.
var falling=[]
# What each burst scored, shown where it was: where, how much, when, and whether the
# mage's own element added to it.
var popups=[]
# The last orbs burst, for the spell at the end: where and what color.
var burst_orbs=[]

func prepare():
	for r in START_ROWS:
		fill_row(r)
	current=pick_color()
	next=pick_color()

func fill_row(r):
	for c in columns(r):
		var cell=Vector2i(c,r)
		var near=neighbors(cell).filter(func(other): return grid.has(other))
		grid[cell]=grid[near[arcade.rng.randi()%near.size()]] if near and arcade.rng.randf()<CLUMP else arcade.rng.randi_range(0,color_count()-1)

func time_limit():
	return level_limit()+arcade.skill*.16

# --- Endless Practice --------------------------------------------------------------------
# Each level asks a Crit's worth more in a fresh clock. Later ones ask a little more in a
# little less time, push a row in after fewer misses, and bring in a fifth color. A cluster
# that reaches the line under the board ends the run.
const LEVEL_NEED_STEP=2
const LEVEL_NEED_MOST=52
const LEVEL_TIME_STEP=.25
const LEVEL_TIME_LEAST=8.5
const FIFTH_COLOR_LEVEL=3
const QUICK_PUSH_LEVEL=2

func levels():
	return arcade.endless

func level_need():
	return mini(GOALS.back()+LEVEL_NEED_STEP*level,LEVEL_NEED_MOST)

func level_limit():
	return maxf(LEVEL_TIME_LEAST,LIMIT-LEVEL_TIME_STEP*level) if arcade.endless else LIMIT

func color_count():
	return 5 if arcade.endless and level>=FIFTH_COLOR_LEVEL else 4

func push_every():
	return 2 if arcade.endless and level>=QUICK_PUSH_LEVEL else PUSH_EVERY

# Gold once this level's Hit is in hand, as the Crit's gold is in a round.
func timer_color():
	if not arcade.endless: return super()
	return arcade.GOLD if live_grade()>=2 and arcade.result<0 else arcade.MINT

func on_level_up():
	# Always enough on the board to clear the next level.
	while lowest_row()<3 and lowest_row()<MAX_ROWS-2: push_row()

func overflowed():
	return arcade.endless and lowest_row()>=MAX_ROWS-1

# In endless play, a cluster down at the line ends the run.
func end_if_overflowed():
	if not overflowed() or arcade.result>=0: return
	arcade.fx.obstacle_hit(LAUNCHER-Vector2(0,120))
	arcade.sound.emit("impact")
	arcade.stop()

func renders_before_start():
	return true

func score_fx(p):
	var fx=arcade.fx
	fx.ripple(p)
	fx.wave(p,fx.MINT,120,.3,7)

# --- The grid ------------------------------------------------------------------------------

func columns(r):
	return COLUMNS-1 if (r+parity)%2 else COLUMNS

func valid(cell):
	return cell.y>=0 and cell.y<MAX_ROWS and cell.x>=0 and cell.x<columns(cell.y)

func cell_pos(cell):
	var inset=RADIUS if (cell.y+parity)%2 else 0.0
	return Vector2(LEFT+RADIUS+inset+cell.x*RADIUS*2.0,TOP+RADIUS+cell.y*ROW_HEIGHT)

func neighbors(cell):
	var found=[]
	for dy in [-1,0,1]:
		for dx in [-1,0,1]:
			var other=cell+Vector2i(dx,dy)
			if other==cell or not valid(other): continue
			if absf(cell_pos(cell).distance_to(cell_pos(other))-RADIUS*2.0)<1.0: found.append(other)
	return found

# The cells joined to this one through orbs that pass the test.
func flood(start,test):
	var seen={start:true}
	var open=[start]
	while open:
		var cell=open.pop_back()
		for other in neighbors(cell):
			if seen.has(other) or not grid.has(other) or not test.call(other): continue
			seen[other]=true
			open.append(other)
	return seen.keys()

# A color on the cluster's open face, where a cast can reach it, so every cast can be
# used. Colors showing more there come up more.
func pick_color():
	var showing=[]
	for cell in grid:
		if neighbors(cell).any(func(other): return not grid.has(other) and other.y>=cell.y): showing.append(grid[cell])
	if not showing:
		for cell in grid: showing.append(grid[cell])
	if not showing: return arcade.rng.randi_range(0,color_count()-1)
	return showing[arcade.rng.randi()%showing.size()]

func lowest_row():
	var low=-1
	for cell in grid: low=maxi(low,cell.y)
	return low

# Everything moves down a row and a new one comes in at the top.
func push_row():
	# In endless play the cluster may reach the line, which ends the run.
	if lowest_row()>=MAX_ROWS-(1 if arcade.endless else 2): return
	var moved={}
	for cell in grid: moved[cell+Vector2i(0,1)]=grid[cell]
	grid=moved
	parity=1-parity
	fill_row(0)
	arcade.cue.emit("step",.7)
	if scene: scene.pushed()
	end_if_overflowed()

# --- Casting ---------------------------------------------------------------------------------

# The way a cast toward this point goes, or zero when it's below the launcher.
func aim_toward(p):
	var d=p-LAUNCHER
	if d.y>-12.0: return Vector2.ZERO
	var angle=clampf(atan2(d.x,-d.y),-PI*.5+MIN_RISE,PI*.5-MIN_RISE)
	return Vector2(sin(angle),-cos(angle))

# Moves an orb along, off the walls, until it touches the top or the cluster. Returns
# where it got to, its way on, the points it bounced at and whether it stuck.
func travel(p,v,distance):
	var bounces=[]
	var left=distance
	while left>0:
		var step=minf(left,RADIUS*.4)
		left-=step
		p+=v.normalized()*step
		if p.x<LEFT+RADIUS:
			p.x=2.0*(LEFT+RADIUS)-p.x
			v.x=absf(v.x)
			bounces.append(p)
		elif p.x>RIGHT-RADIUS:
			p.x=2.0*(RIGHT-RADIUS)-p.x
			v.x=-absf(v.x)
			bounces.append(p)
		if p.y<=TOP+RADIUS or touching(p): return [p,v,bounces,true]
	return [p,v,bounces,false]

func touching(p):
	for cell in grid:
		if cell_pos(cell).distance_to(p)<STICK: return true
	return false

# The path a cast would take this way, for the aiming line.
func aim_path(way):
	var run=travel(LAUNCHER,way,2400.0)
	return [LAUNCHER]+run[2]+[run[0]]

func cast(way):
	if arcade.result>=0: return
	# Not ready yet: the touch is ignored, never saved up for later.
	if shot or reload_left>0: return
	shot={"p":LAUNCHER,"v":way*SHOT_SPEED,"color":current}
	current=next
	next=pick_color()
	arcade.cue.emit("step",1.15)
	if scene: scene.cast()

# How ready the launcher is, from 0 just cast to 1 ready.
func readiness():
	return 0.0 if shot else 1.0-reload_left/RELOAD

func update(dt,step):
	for orb in falling:
		orb[1].y+=FALL_GRAVITY*dt
		orb[0]+=orb[1]*dt
	falling=falling.filter(func(orb): return orb[0].y<1500)
	reload_left=maxf(0.0,reload_left-step)
	if shot:
		var run=travel(shot.p,shot.v,SHOT_SPEED*step)
		shot.p=run[0]
		shot.v=run[1]
		if run[3]: settle()
		elif shot.p.y>1500: shot={}

# The flying orb takes the nearest open cell that hangs from the top or from an orb.
func settle():
	var color=shot.color
	var at=shot.p
	shot={}
	var best=Vector2i(-1,-1)
	var nearest=INF
	for r in MAX_ROWS:
		for c in columns(r):
			var cell=Vector2i(c,r)
			if grid.has(cell): continue
			var d=cell_pos(cell).distance_squared_to(at)
			if d>=nearest: continue
			if r==0 or neighbors(cell).any(func(other): return grid.has(other)):
				best=cell
				nearest=d
	if best.x<0:
		# Nowhere left to stick: the board is full.
		if arcade.endless: arcade.stop()
		return
	grid[best]=color
	reload_left=RELOAD
	var popped=burst(best)
	casts+=1
	if not popped:
		misses+=1
		# Endless play never takes back a level already cleared.
		var lost=mini(MISS_COST,level_score() if arcade.endless else arcade.score)
		arcade.score-=lost
		if lost>0: popups.append([cell_pos(best),-lost,arcade.fx.clock,false])
	if arcade.result>=0: return
	if (not popped and misses%push_every()==0) or grid.size()<COLUMNS: push_row()
	if grid.is_empty():
		for r in 3: push_row()
	end_if_overflowed()

func burst(cell):
	var color=grid[cell]
	var group=flood(cell,func(other): return grid[other]==color)
	if group.size()<3:
		combo=0
		arcade.cue.emit("step",.85)
		if scene: scene.stuck(cell)
		return false
	var fx=arcade.fx
	var center=Vector2.ZERO
	burst_orbs.clear()
	var own=0
	for each in group:
		var p=cell_pos(each)
		center+=p
		own+=int(grid[each]==arcade.player.e)
		fx.burst(p,COLORS[grid[each]],8,.8)
		fx.wave(p,COLORS[grid[each]],56,.22,6)
		if burst_orbs.size()<18: burst_orbs.append([p,grid[each]])
		grid.erase(each)
	# Whatever no longer hangs from the top falls away, and counts too.
	var held={}
	for c in columns(0):
		var top=Vector2i(c,0)
		if grid.has(top) and not held.has(top):
			for each in flood(top,func(_other): return true): held[each]=true
	var dropped=[]
	for each in grid.keys():
		if held.has(each): continue
		dropped.append(each)
		own+=int(grid[each]==arcade.player.e)
		falling.append([cell_pos(each),Vector2(arcade.rng.randf_range(-160,160),arcade.rng.randf_range(-320,-120)),grid[each]])
		grid.erase(each)
	combo+=1
	center/=group.size()
	var bonus=mini(BONUS_CAP,own)
	var before=arcade.score
	arcade.award(center,group.size()+DROP_WORTH*dropped.size()+bonus)
	var gained=arcade.score-before
	if gained>0: popups.append([center,gained,fx.clock,bonus>0])
	if bonus>0:
		fx.burst(center,arcade.ELEMENT[arcade.player.e].lightened(.3),14,1.3)
		fx.quake(.25)
	return true

# --- Input -----------------------------------------------------------------------------------

func on_entry_finished():
	calm=not arcade.briefing

func ignores_press():
	return arcade.entering or (calm and arcade.t<CALM)

func press_at(p):
	swapping=p.distance_to(NEXT_AT)<SWAP_REACH
	aim=Vector2.ZERO if swapping else aim_toward(p)

func drag_to(p):
	if not swapping: aim=aim_toward(p)

func release_at(p):
	if swapping:
		swapping=false
		if p.distance_to(NEXT_AT)<SWAP_REACH: swap()
		return
	aim=aim_toward(p)
	if aim!=Vector2.ZERO: cast(aim)
	aim=Vector2.ZERO

# The next orb goes into the launcher, and the one there waits next.
func swap():
	if arcade.result>=0: return
	var held=current
	current=next
	next=held
	swaps+=1
	arcade.cue.emit("step",1.3)
	if scene and scene.has_method("swapped"): scene.swapped()

func focus_lost():
	aim=Vector2.ZERO
	swapping=false
	arcade.down=false

func on_timeout():
	arcade.stop()

# --- Drawing ----------------------------------------------------------------------------------

func spell_center():
	return Vector2(360,620+200*smoothstep(.43,.95,arcade.finish_progress()))

func draw():
	# The line the cluster mustn't reach.
	var floor_y=cell_pos(Vector2i(0,MAX_ROWS-1)).y+RADIUS
	for i in 18:
		var x=LEFT+12+i*34.0
		arcade.stroke([Vector2(x,floor_y),Vector2(x+16,floor_y)],Color(arcade.CORAL,.35),3)
	if aim!=Vector2.ZERO and not briefing_up():
		draw_aim(aim_path(aim))
	for cell in grid:
		var p=cell_pos(cell)
		arcade.icon(ICONS[grid[cell]],p.x,p.y,.62,arcade.MILK)
	if shot: arcade.icon(ICONS[shot.color],shot.p.x,shot.p.y,.62,arcade.MILK)
	for orb in falling: arcade.icon(ICONS[orb[2]],orb[0].x,orb[0].y,.62,Color(arcade.MILK,.8))
	var ready=smoothstep(0.0,1.0,readiness())
	arcade.icon(ICONS[current],LAUNCHER.x,LAUNCHER.y,.7*(.35+.65*ready),Color(arcade.MILK,.4+.6*ready))
	# Two arrows chasing round the next orb: tap it to swap.
	for half in 2:
		var from=half*PI+.35
		arcade.draw_arc(NEXT_AT,40,from,from+PI-.7,16,Color(arcade.MILK,.55),3,true)
		var tip=NEXT_AT+Vector2.RIGHT.rotated(from+PI-.7)*40
		var along=Vector2.RIGHT.rotated(from+PI-.7+PI*.5)
		arcade.stroke([tip+along.rotated(2.5)*9,tip,tip+along.rotated(-2.5)*9],Color(arcade.MILK,.55),3)
	# A pip for each cast that bursts nothing; when they fill, a new row pushes in.
	var missed=misses%push_every()
	for i in push_every():
		var at=Vector2(250-i*26,1170)
		if i<missed: arcade.disk(at.x,at.y,9,arcade.CORAL)
		else: arcade.draw_arc(at,8,0,TAU,20,Color(arcade.MILK,.45),2.5,true)
	arcade.icon(ICONS[next],NEXT_AT.x,NEXT_AT.y,.45,arcade.MILK)
	draw_popups()

func briefing_up():
	return arcade.briefing

# Dots along the way the cast will go, fading out toward where it lands.
func draw_aim(points):
	var color=COLORS[current].lightened(.35)
	var spacing=34.0
	var along=fposmod(arcade.fx.clock*90.0,spacing)
	var total=0.0
	for i in points.size()-1: total+=points[i].distance_to(points[i+1])
	var walked=0.0
	for i in points.size()-1:
		var a=points[i]
		var b=points[i+1]
		var length=a.distance_to(b)
		while along<length:
			var fade=1.0-.65*(walked+along)/maxf(total,1.0)
			arcade.disk(a.lerp(b,along/length).x,a.lerp(b,along/length).y,6.5,Color(color,fade))
			along+=spacing
		along-=length
		walked+=length
	var end=points.back()
	arcade.draw_arc(end,RADIUS*.9,0,TAU,32,Color(color,.75),4,true)

func draw_popups():
	popups=popups.filter(func(each): return arcade.fx.clock-each[2]<POPUP_TIME)
	for each in popups:
		var u=(arcade.fx.clock-each[2])/POPUP_TIME
		var grown=1.0+.5*pow(1.0-minf(1.0,u*5.0),2)
		var fade=1.0-smoothstep(.65,1.0,u)
		var at=each[0]-Vector2(0,34+66*(1.0-pow(1.0-u,3)))
		at.x=clampf(at.x,110,610)
		var wide=12.0 if each[1]>=10 else 0.0
		var fill=arcade.ELEMENT[arcade.player.e] if each[3] else (Color("2a4a63") if each[1]>0 else Color("8a3346"))
		var ink=arcade.MILK if each[3] or each[1]<0 else arcade.SUN
		arcade.box(at.x-(48+wide)*grown,at.y-48*grown,(96+2*wide)*grown,96*grown,Color(arcade.INK,.9*fade),48*grown)
		arcade.box(at.x-(43+wide)*grown,at.y-43*grown,(86+2*wide)*grown,86*grown,Color(fill,fade),43*grown)
		arcade.text_at(("+%d" if each[1]>0 else "%d")%each[1],at.x,at.y+3,roundi((46-wide*.5)*grown),Color(ink,fade))

func draw_flourish(canvas,u):
	var color=canvas.ELEMENT[arcade.player.e]
	var milk=canvas.MILK
	for i in burst_orbs.size():
		var orb=burst_orbs[i]
		var points=PackedVector2Array()
		for j in 9:
			var along=maxf(0,u-.014*(8-j))
			var f=smoothstep(.012*i,.56+.009*i,along)
			var swirl=Vector2.RIGHT.rotated(i*2.4+f*3.6)
			points.append(orb[0].lerp(spell_center(),f)+swirl*111*sin(f*PI))
		if points[0].distance_to(points[-1])>5:
			canvas.draw_polyline(points,Color(COLORS[orb[1]],.47),9,true)
			canvas.draw_polyline(points,Color(milk,.7),3,true)
	var glow=smoothstep(.24,.61,u)
	if glow<=0: return
	var p=spell_center()
	var r=(36+85*glow)*(.5 if arcade.result==0 else 1.0)
	canvas.draw_circle(p,r*1.43,Color(color,.19*glow))
	for j in 6:
		var a=TAU*j/6+u*3
		canvas.draw_arc(p,r,a,a+.82,18,Color(color.lightened(.53),glow),6,true)
	canvas.draw_arc(p,r*.81,0,TAU,64,Color(milk,.88*glow),3,true)
	canvas.icon(str(arcade.player.e),p.x,p.y,1.55*glow,milk)
