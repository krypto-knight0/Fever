extends "res://scripts/minigames/minigame.gd"

# What the bow games share: distance follows the tiles between the units, and
# Practice can toggle it. The toggle is remembered between rounds and variants.
# Both games shoot down the same 3D range, through an ArcheryView lens.
const View=preload("res://scripts/minigames/archery_view.gd")
const RANGE_BUTTON=Rect2(156,57,81,75)
const CANVAS_CENTER=Vector2(360,700)
# How thick the trail is, in world units, before perspective thins it.
const TRAIL_WIDTH=.11
const TRAIL_LIFE=.26
const SPEED_LINES=26
# A press shorter than this is a stray tap, not a shot.
const MIN_HOLD=.22
# The chase camera rides this far behind the arrow and this far above it, and
# stops this far short of the enemy.
const CHASE_BACK=1.7
const CHASE_LIFT=.32
const CHASE_STOP=5.0
# Where each enemy can be hit, measured from its model's bones, in world units
# from the feet while it faces FIGURE_YAW. At scale 1 the canvas draws 100 pixels
# per unit times `size`. Head is x, y and radius, tighter than the skull: these big
# heads would otherwise make a Crit easier than a Hit, so the rest of the skull is
# a Hit instead. Core and each limb are capsules: two points and a radius. Vital
# is more capsules that score a Hit.
const FIGURE_YAW=-.3
const HUMANOID={
	"head":Vector3(-.20,1.55,.36),
	"core":[Vector2(0,.42),Vector2(-.03,.92),.33],
	"limbs":[[Vector2(.20,1.00),Vector2(.56,.82),.15],[Vector2(-.22,1.00),Vector2(-.66,.84),.15],[Vector2(.16,.46),Vector2(.16,.10),.16],[Vector2(-.16,.46),Vector2(-.16,.10),.16]],
}
const FLIER={
	"head":Vector3(-.02,1.80,.36),
	"core":[Vector2(0,.50),Vector2(0,1.08),.33],
	"limbs":[[Vector2(.20,1.16),Vector2(.74,1.07),.17],[Vector2(-.22,1.16),Vector2(-.78,1.07),.17],[Vector2(.16,.57),Vector2(.17,.24),.16],[Vector2(-.17,.57),Vector2(-.19,.30),.16]],
}
# The horse comes straight at the camera, its head in front of the rider. The rider
# and the horse's head are worth a Hit, and the rest of the horse a Glance.
const MOUNTED={
	"head":Vector3(-.05,2.10,.33),
	"core":[Vector2(.12,1.30),Vector2(.12,1.68),.30],
	"vital":[[Vector2(-.29,1.27),Vector2(-.29,1.69),.26]],
	"limbs":[[Vector2(-.26,1.02),Vector2(.26,1.02),.26],[Vector2(-.33,.72),Vector2(-.33,.30),.19],[Vector2(.33,.72),Vector2(.33,.30),.19],[Vector2(0,.72),Vector2(0,.30),.24],[Vector2(-.60,1.42),Vector2(-.95,1.22),.12]],
}
const FIGURES=[HUMANOID,MOUNTED,FLIER,HUMANOID,HUMANOID,HUMANOID]
const MODEL_SCALE=[1.0,.85,1.0,1.0,1.0,1.0]
const NEAR_MISS=.38
const SKULL_RIM=.16
static var practice_range=2
var shot_range=2
# The enemy's figure as the rules see it: where its feet are on the canvas, how
# many hundred pixels a world unit is there, and which way it faces.
var figure=HUMANOID
var model_scale=1.0
var feet=Vector2.ZERO
var size=1.0
var figure_yaw=FIGURE_YAW
# The camera's lens. It starts as the rules' view and leaves it to chase the arrow,
# setting out from wherever it was when the arrow left.
var lens
var chase_from=Vector3.ZERO
# The round's clock waits for the first hold.
var held=false

func prepare():
	var delta=(arcade.player.p-arcade.victim.p).abs()
	shot_range=practice_range if arcade.practice else clampi(delta.x+delta.y,2,3)
	figure=FIGURES[arcade.victim.k]
	model_scale=MODEL_SCALE[arcade.victim.k]
	lens=View.new(self.view.eye,self.view.focal,self.view.principal.y)
	chase_from=self.view.eye

func clock_running():
	return held

# Endless Practice keeps a clock for each shot, or target, started by its first hold.
func time_limit():
	return self.LIMIT

# The headshots an endless run has taken so far, which sets how hard the next is.
func streak():
	return arcade.score if arcade.endless else 0

# Endless Practice: shows the score once play starts. Before, the range button.
func endless_score():
	if not (arcade.endless and arcade.started): return false
	arcade.text_at(arcade.score,198,92,40,arcade.MILK)
	return true

# A quick tap that only closed the briefing isn't the first hold, so the clock
# goes back to waiting for one.
func forgive_tap():
	if not arcade.brief_press: return
	held=false
	arcade.t=0

# --- Hitboxes -------------------------------------------------------------------

# A point of the figure, turned from the yaw it was measured at to the one it
# faces now. Sideways reach narrows as it turns, and the head swings with it.
func figure_point(point,head=false):
	if head: return Vector2(point.x*sin(figure_yaw)/sin(FIGURE_YAW),point.y)
	return Vector2(point.x*cos(figure_yaw)/cos(FIGURE_YAW),point.y)

func to_screen(point):
	return feet+Vector2(point.x,-point.y)*size*100

func head_center():
	return to_screen(figure_point(Vector2(figure.head.x,figure.head.y),true))

# Skill widens the head a little, in proportion, at any distance.
func head_radius():
	return (figure.head.z+arcade.skill*.015)*size*100

func capsule_gap(p,capsule):
	var a=to_screen(figure_point(capsule[0]))
	var b=to_screen(figure_point(capsule[1]))
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))-capsule[2]*size*100

# The best part of the figure touching this point. 3 head, 2 core, 1 limb.
func part_at(p):
	var from_head=p.distance_to(head_center())
	if from_head<=head_radius(): return 3
	if from_head<=head_radius()+SKULL_RIM*size*100 or capsule_gap(p,figure.core)<=0: return 2
	for vital in figure.get("vital",[]):
		if capsule_gap(p,vital)<=0: return 2
	for limb in figure.limbs:
		if capsule_gap(p,limb)<=0: return 1
	return 0

func distance_to_figure(p):
	var gap=minf(p.distance_to(head_center())-head_radius(),capsule_gap(p,figure.core))
	for vital in figure.get("vital",[]):
		gap=minf(gap,capsule_gap(p,vital))
	for limb in figure.limbs:
		gap=minf(gap,capsule_gap(p,limb))
	return gap

# The grade and part for an arrow arriving at this point.
func judge(p):
	var part=part_at(p)
	if part>0: return [part,["","limb","core","head"][part]]
	if distance_to_figure(p)<=NEAR_MISS*size*100: return [1,"near"]
	return [0,""]

# --- The chase camera -------------------------------------------------------------

# Moves the lens behind the arrow, eased in from the rules' eye by `ease`.
func chase(tip,direction,ease,enemy_z):
	var along=Vector3(direction.x,0,direction.z)
	along=along.normalized() if along.length()>.001 else Vector3.FORWARD
	var wanted=tip-along*CHASE_BACK+Vector3.UP*CHASE_LIFT
	wanted.z=maxf(wanted.z,enemy_z+CHASE_STOP)
	lens.eye=chase_from.lerp(wanted,clampf(ease,0,1))

# Frames the lens so `point` shows at `spot` on the screen, at this zoom.
func frame_on(point,spot,zoom):
	self.follow_zoom=zoom
	self.follow_center=lens.project(point)-(spot-CANVAS_CENTER)/zoom

func reset_lens():
	if lens: lens.eye=self.view.eye
	chase_from=self.view.eye

func practice_tap(p):
	if arcade.started or not RANGE_BUTTON.has_point(p): return false
	practice_range=5-shot_range
	arcade.restart_practice()
	return true

func draw_score():
	if endless_score(): return
	if arcade.practice and not arcade.started:
		arcade.box(RANGE_BUTTON.position.x+5,RANGE_BUTTON.position.y+4,RANGE_BUTTON.size.x-6,RANGE_BUTTON.size.y-11,arcade.INK,15)
	arcade.icon("target",178,94,.65,arcade.MILK)
	arcade.text_at(shot_range,215,94,30,arcade.MILK)

# Marks where a shot in the air will land, colored by what it will score. The
# zoom keeps it the same size on screen under a follow camera.
func draw_landing(at,grade,zoom=1.0):
	var reach=25.0/zoom
	var color=arcade.RESULT_COLORS[grade]
	for side in [Vector2(reach,reach),Vector2(reach,-reach)]:
		arcade.stroke([at-side,at+side],arcade.INK,14.0/zoom)
	for side in [Vector2(reach,reach),Vector2(reach,-reach)]:
		arcade.stroke([at-side,at+side],color,7.0/zoom)

# Canvas marks under the follow camera, or flat on the screen.
func on_screen(screen_space):
	if screen_space: arcade.draw_set_transform(Vector2.ZERO)
	else: apply_camera()

# Records where the arrow's tail is in the world, for the trail.
func trail_point(view,tail):
	arcade.fx.history.append([view.project(tail),0.0,view.depth(tail),tail])

# A streak behind the arrow in the color of the grade it will score, with a
# bright core. It thins with distance, as the arrow does.
func draw_trail(view,color,zoom):
	var history=arcade.fx.history
	for i in range(1,history.size()):
		var u=clampf(1.0-history[i][1]/TRAIL_LIFE,0,1)
		if u<=0: continue
		var depth=history[i][2] if history[i].size()>2 else 6.0
		var a=history[i-1][0]
		var b=history[i][0]
		# Points kept in the world follow the moving camera.
		if history[i].size()>3 and history[i-1].size()>3:
			a=view.project(history[i-1][3])
			b=view.project(history[i][3])
			depth=view.depth(history[i][3])
			if depth<.3 or view.depth(history[i-1][3])<.3: continue
		var wide=clampf(TRAIL_WIDTH*view.pixels(depth)*zoom,2.0,30.0)/zoom
		arcade.draw_line(a,b,Color(color,.72*u),wide*(.35+.65*u)+1.0/zoom,true)
		arcade.draw_line(a,b,Color(arcade.fx.WHITE,.95*u),wide*.32*u+1.0/zoom,true)

# Streaks that rush past the screen while an arrow flies. With no flow they burst
# outward from `center`, as when looking along the flight. With a flow, they run
# against it across the screen. Drawn flat on the screen.
func draw_speed_lines(center,strength,flow=Vector2.ZERO):
	if strength<=.01: return
	var clock=arcade.fx.clock
	for i in SPEED_LINES:
		var seed_a=fposmod(sin(i*12.9898)*43758.5453,1.0)
		var seed_b=fposmod(sin(i*78.233+1.7)*24634.6345,1.0)
		var life=fposmod(clock*(1.9+seed_b*1.3)+seed_a,1.0)
		var alpha=strength*sin(life*PI)*(.28+.22*seed_b)
		if flow==Vector2.ZERO:
			var ray=Vector2.RIGHT.rotated(seed_a*TAU)
			var from=center+ray*lerpf(170.0,760.0,life)
			var length=lerpf(60.0,260.0,life)*(.7+.6*seed_b)
			arcade.draw_line(from,from+ray*length,Color(arcade.MILK,alpha),lerpf(1.5,5.0,life),true)
		else:
			var along=flow.normalized()
			var across=along.orthogonal()
			var lane=(seed_a-.5)*1500.0
			var from=center+across*lane+along*lerpf(700.0,-900.0,life)
			var length=lerpf(90.0,230.0,seed_b)
			arcade.draw_line(from,from-along*length,Color(arcade.MILK,alpha),2.0+2.5*seed_b,true)
