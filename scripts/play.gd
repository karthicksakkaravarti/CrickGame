extends Node3D

# The game advances at 120 Hz, with a slower delivery clock to make timing
# humanly playable on touchscreens. All coordinates are metres.
const STEP = 1.0/120.0
const BAT = Vector3(0,0,8.95)
const OTHER = Vector3(-1.8,0,-9.2)
const CHOICES = ["Seam","Outswing","Inswing","Yorker","Bouncer","Slower","Off-break","Leg-break","Googly","Topspin","Arm ball","Slider"]
const FIELDS = [
	[[-2,16],[4,14],[9,11],[17,6],[-22,2],[18,-11],[-14,-15],[31,-42],[-48,31]],
	[[4,14],[14,16],[22,1],[-20,7],[-9,-18],[13,-21],[47,-32],[-50,25],[-20,-51]],
	[[3,14],[21,3],[-22,5],[-13,-18],[18,-19],[52,27],[-53,18],[22,-54],[-31,-50]]
]
const BATTING = preload("res://scripts/batting.gd")
var bounce_at := 0.0
var bounce_pos := Vector3.ZERO
var first_velocity := Vector3.ZERO
var after_velocity := Vector3.ZERO
var hit_camera := Transform3D.IDENTITY
var hit_fov := 43.0
var chosen_aim := 0.0
const PLAYER = preload("res://scripts/player.gd")
var m = preload("res://scripts/match.gd").new()
var s:Dictionary
var squad:Array = []
var field:Array = []
var cam: Camera3D
var ball:MeshInstance3D
var shade:MeshInstance3D
var difficulty = 1
var pitch = "Balanced"
var night = false
var view = 0
var state = "ready"
var stadium
var was_out=false
var mark = Vector2(0,3.4)
var kind = 0
var around = false
var spin = 0.65
var meter = 0.0
var aim = 0.0
var strength = 1.0
var throw_delay = .38
var throw_duration = .5
var foot = 0
var style = ""
var timing = ""
var shot_name = ""
var result = ""
var play_side = 1.0
var play_index = []
var recent_aims=[]
var draw_pose=true
var speed = 0.0
var clock = 0.0
var accum = 0.0
var age = 0.0
var hit_at = 0.0
var input_at = -10.0
var launch = Vector3.ZERO
var vel = Vector3.ZERO
var seam = 0.0
var curve = 0.0
var did_bounce = false
var contact = false
var legal = ""
var running = false
var run_start := 0.0
var guard_cycle := 0.0
var queued = false
var diving = false
var cancelling = false
var distance = 0.0
var runs = 0
var chase = 0
var bat_base = BAT
var throw_to = Vector3.ZERO
var before = {}
var report = ""
var last_free = false
var replay:Array = []
var replay_time = 0.0
var replay_angle = 0
var replay_paused = false
var celebration = ""
var cutaway_time = 0.0
var recovery_time := 0.0
var arrival_time = 0.0
var live_time = 0.0
var stream_tick = 0
var bowl_player = {}
var bat_player = {}
var keeper_index = 3
signal effect(name:String)
signal saved

func mesh_ball(rad:float, c:Color):
	var b = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radius = rad
	mesh.height = rad*2
	mesh.radial_segments = 14
	mesh.rings = 7
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mesh.material = mat
	b.mesh = mesh
	add_child(b)
	return b

func build():
	stadium = preload("res://scripts/ground.gd").new()
	add_child(stadium)
	stadium.build(night,pitch)
	cam = Camera3D.new()
	add_child(cam)
	cam.near = 0.12
	cam.far = 340
	cam.current = true
	ball = mesh_ball(.046,Color.WHITE)
	# A light-catching leather shell with paired seam stitching. The tracker
	# handles legibility at distance, leaving close replays at near true size.
	var shell=ShaderMaterial.new()
	shell.shader=Shader.new()
	shell.shader.code="""
shader_type spatial;
render_mode unshaded;
varying vec3 sphere;
void vertex() { sphere = NORMAL; }
void fragment() {
	vec3 p = normalize(sphere);
	float band = abs(p.y);
	float seams = (1.0 - smoothstep(0.02,0.084,abs(band-.087)));
	float stitches = smoothstep(-.5,.3,cos(36.0*atan(p.x,p.z)));
	float joint = 1.0 - smoothstep(.004,.038,band);
	vec3 leather = mix(vec3(.99,.989,.943),vec3(.43,.30,.24),seams*stitches*.8+joint*.78);
	vec3 N = normalize(NORMAL);
	vec3 light = normalize(vec3(-.41,.71,.48));
	float diffuse = max(dot(light,N),0.);
	float spec = pow(max(dot(normalize(light+VIEW),N),0.),18.);
	ALBEDO = leather * (vec3(.63,.68,.735) + .40*diffuse) + spec*.22;
}
"""
	ball.material_override=shell
	shade = mesh_ball(.055,Color("244728"))
	shade.scale.y = .09
	form_teams()

func form_teams():
	for p in squad:
		p.queue_free()
	squad.clear()
	s = m.s
	var roles = ["bat","bat","bowl","keep","umpire"]
	for i in 14:
		var p = PLAYER.new()
		add_child(p)
		var team = m.bat_team() if i<2 else m.bowl_team()
		p.build(roles[i] if i<5 else "field", Color(team.primary),Color(team.secondary),i+1)
		squad.append(p)
	set_field(1)
	kind = 0
	mark = Vector2(0,3.4)
	spin = .65
	aim = 0
	around = false
	play_side = 1.0
	recent_aims.clear()
	ready_ball()
	arrival_time=.95

func set_field(idx):
	field = []
	for a in FIELDS[idx]:
		field.append(Vector2(a[0]*play_side,a[1]))
	restrict_field()

func outside(p):
	return Vector2(p.x,maxf(absf(p.y)-10.06,0)).length()>27.43

func restrict_field():
	var n = 0
	for i in field.size():
		if outside(field[i]):
			n+=1
			if n>(2 if m.powerplay() else 5):
				field[i] = field[i].normalized()*26.0

func place_field(i:int, pos:Vector2)->bool:
	if pos.length()>65 or (abs(pos.x)<2 and abs(pos.y)<13): return false
	var leg = 0
	var deep = 0
	var behind = 0
	for j in field.size():
		var p = pos if j==i else field[j]
		if j!=i and pos.distance_to(p)<3.5: return false
		if outside(p): deep+=1
		if p.x*play_side<0:
			leg+=1
			if p.y>8.9: behind+=1
	if leg>5 or behind>2 or deep>(2 if m.powerplay() else 5): return false
	field[i] = pos
	return true

func update_board():
	if stadium.has_method("set_score"):
		stadium.set_score(m.bat_team().code, s.runs, s.wickets, s.balls)

func ready_ball():
	s = m.s
	state = "ready"
	update_board()
	var side = -1.0 if m.batter(s.striker).left else 1.0
	if side!=play_side:
		for i in field.size():field[i].x*=-1
		play_side=side
	if m.batting():
		set_field(0 if s.wickets>=4 else (2 if s.balls>4*s.overs else 1))
		# Cut off a repeatedly targeted gap without violating field restrictions.
		if recent_aims.size()>=2:
			var a=recent_aims[-1]
			if absf(angle_difference(a,recent_aims[-2]))<.45:
				var spot=Vector2(0,8.95)+Vector2(sin(a),-cos(a))*24
				var nearest=0
				for j in field.size():
					if field[j].distance_to(spot)<field[nearest].distance_to(spot):nearest=j
				place_field(nearest,spot)
	restrict_field()
	bat_player = m.batter(s.striker)
	bowl_player = m.bowler(s.bowler)
	ball.scale=Vector3.ONE
	squad[0].wear(bat_player.number)
	squad[1].wear(m.batter(s.partner).number)
	squad[2].wear(bowl_player.number)
	squad[0].left_handed=bat_player.left
	squad[1].left_handed=m.batter(s.partner).left
	squad[0].contact_line=INF
	squad[0].contact_depth=.55
	squad[0].contact_height=.44
	squad[0].footwork=0
	squad[0].step_progress=1.0
	squad[0].guard_rhythm=0.0
	guard_cycle=0.0
	last_free = s.free_hit
	keeper_index = s.keeper
	play_index=[-1,-1,s.bowler,s.keeper,-1]
	for i in 11:
		if i not in [s.bowler,s.keeper]:play_index.append(i)
	for i in [3,5,6,7,8,9,10,11,12,13]:
		squad[i].wear(m.bowler(play_index[i]).number)
	age = 0
	clock = 0
	style = ""
	input_at = -10
	contact = false
	running = false
	timing = ""
	result = ""
	shot_name = ""
	legal = ""
	foot = 0
	replay.clear()
	ball.visible = false
	shade.visible = false
	reset_poses()
	delivery_camera()

func reset_poses():
	for i in squad.size():
		var p = squad[i]
		p.visible=true
		p.rotation.y = 0 if i==0 or i==3 else PI
		if i==0: p.position = BAT
		elif i==1: p.position = OTHER
		elif i==2: p.position = Vector3(-.67 if around else .67,0,-18)
		elif i==3: p.position = Vector3(0,0,12.7)
		elif i==4: p.position = Vector3(0,0,-12)
		else:
			p.position = Vector3(field[i-5].x,0,field[i-5].y)
			p.look_at(BAT)
		p.pose("partner" if i==1 else "idle",guard_cycle if i==0 else 0.,aim if i==0 else 0.)
	squad[3].visible = !m.batting() or view==2

func delivery_camera():
	if !m.batting():
		camera(Vector3(-1.13,4.31,-22.9),Vector3(0,.91,1.8),31)
	elif view==2:
		camera(Vector3(-3.36*play_side,4.31,17.62),Vector3(0,.68,2),39)
	elif view==1:
		camera(Vector3(1.16*play_side,1.86,12.35),Vector3(.24*play_side,.91,-2.0),50)
	else:
		camera(Vector3(1.28*play_side,2.14,14.15),Vector3(.23*play_side,.57,1.95),43)

func camera(at:Vector3,target:Vector3,fov:float):
	cam.position = at
	cam.look_at(target)
	cam.fov = fov

func begin():
	if state!="ready":return
	arrival_time=0
	delivery_camera()
	state = "runup" if m.batting() else "meter"
	reset_poses()
	squad[0].footwork=[0,1,-1,2][foot]
	bat_base = BAT+Vector3(0,0,[0.0,-.28,.23,-.83][foot])
	squad[0].position = BAT
	age = 0
	clock = 0
	live_time=0.0
	run_start=0.0
	runs = 0
	distance = 0
	diving = false
	cancelling = false
	queued = false
	meter = 0
	aim = aim if m.batting() else randf_range(-1.65,1.65)
	replay_time = 0
	stream_tick = 0
	if m.batting():
		effect.emit("steps")
		kind = randi_range(6,11) if bowl_player.spin>bowl_player.pace else randi_range(0,5)
		mark = Vector2(play_side*randf_range(-.31,.46),randf_range(1.2,5.8))
		spin = randf_range(.32,.95)

func release():
	if state!="meter":return
	state="runup"
	effect.emit("steps")
	age=0

func bowling_hand() -> Vector3:
	var bowler=squad[2]
	return bowler.transform * (bowler.rig.get_bone_pose(14)*Vector3(0,.036,-.055))

func approach_camera(t: float):
	var bowler_x=squad[2].position.x
	var rise=smoothstep(.0,.8,t)
	var side=signf(bowler_x)
	var from=Vector3(bowler_x+side*1.2,2.74,squad[2].position.z-7.9+.35*rise)
	camera(from,Vector3(0,1.10,4.2),37-rise*2.0)

func approach():
	var spin_bowl=kind>=6
	squad[2].spin_action=spin_bowl
	var run_time=.72 if spin_bowl else 1.06
	var bound_time=.565 if spin_bowl else .49
	var run_fraction=clampf(age/run_time,0.0,1.0)
	var t=clampf((age-run_time)/bound_time,0,1)
	var start=-15.32 if spin_bowl else -18.0
	squad[2].position.z=lerpf(start,-11.70,run_fraction)+2.78*t
	squad[0].step_progress=clampf((run_fraction-.13)/.73,0,1)
	squad[0].step_distance=bat_base.z-BAT.z
	squad[0].position=BAT.lerp(bat_base,smoothstep(.0,1.,squad[0].step_progress))
	if !m.batting():approach_camera(run_fraction)
	if draw_pose or t>=1:
		if t>0:
			squad[2].pose("bowl",.65*t)
		else:
			var cycles=1.50 if spin_bowl else 2.33
			squad[2].pose("run",fposmod(.46-(1.0-run_fraction)*cycles,1))
		squad[1].pose("partner",fposmod(age*.61,1.0))
		# Continue the guard rhythm from the ready screen, then pick up
		# the blade as the bowler enters the delivery stride.
		squad[0].guard_rhythm=sin(guard_cycle*TAU)*(1.-smoothstep(0.,1.,t))
		squad[0].pose("swing",.067*t*t,aim)
		ball.visible=true
		ball.position=bowling_hand()
	if t>=1:send_ball()

# The same flight equation drives both the rendered delivery and the
# predicted contact point. Integrate exactly across the first pitch bounce.
func path_at(t: float) -> Vector3:
	if t<bounce_at:
		return launch+first_velocity*t+Vector3(curve,-9.81,0)*(.5*t*t)
	var u=t-bounce_at
	return bounce_pos+after_velocity*u-Vector3.UP*(4.905*u*u)

func prepare_contact():
	chosen_aim=aim
	var depth=BATTING.depth(aim*play_side)
	hit_at=bounce_at+(bat_base.z-depth-bounce_pos.z)/after_velocity.z
	var p=path_at(hit_at)
	squad[0].contact_line=clampf(p.x*play_side,-.67,.99)*play_side
	squad[0].contact_height=clampf(p.y,.064,1.95)
	squad[0].contact_depth=depth

func send_ball():
	state="delivery"
	age=0
	var accuracy = abs(meter-.78) if !m.batting() else randf_range(.015,.16)
	var error = (1.0-bowl_player.bowl*.01)*.21+accuracy*1.45
	if accuracy>.64 and !m.batting(): legal = "Nb"
	var dest = mark.x+randf_range(-error,error)
	var bz = clampf(mark.y+randf_range(-error*1.4,error*1.4),-.7,7.9)
	if kind==3:bz = 7.38
	if kind==4:bz = -.25
	launch=bowling_hand()
	var stamina = 1.0-minf(.16,.5*s.bowl_stats[s.bowler].balls/(bowl_player.stamina+1.0))
	speed = (104+float(bowl_player.pace)*.43)*(.87+spin*.16)*stamina
	if kind>=6:speed = (69+spin*25)*stamina
	if kind==5:speed *= .76
	var vz=speed/3.6
	bounce_at=(bz-launch.z)/vz
	curve=[0,1,-1,0,0,.1,0,0,0,.1,-.6,.3][kind]*spin*5.5
	seam=[.5,.5,-.5,0,0,-.2,-1.5,1.55,-1.6,0,-.25,1][kind]*spin*(1+bowl_player.spin*.014)*(1.28 if pitch=="Dry" and kind>=6 or pitch=="Green" and kind<6 else 1)*.46
	var vy=(.046-launch.y+4.905*bounce_at*bounce_at)/bounce_at
	first_velocity=Vector3((dest-launch.x)/bounce_at-.5*curve*bounce_at,vy,vz)
	bounce_pos=Vector3(dest,.046,bz)
	after_velocity=Vector3(first_velocity.x+curve*bounce_at+seam,(9.81*bounce_at-vy)*(.66 if kind==9 or kind==4 else .52),vz*.91)
	ball.position=launch
	ball.visible=true
	shade.visible=true
	did_bounce=false
	if !m.batting():
		var need = (s.target-s.runs)/maxf(1,s.overs*6-s.balls) if s.target>0 else 1.42
		var risk = clampf(need*.19+.055*s.balls/s.overs-.023*s.wickets,.14,.83)
		if last_free:risk=.88
		style = "loft" if randf()<risk else ("defend" if randf()<.13 else "swing")
		for k in 5:
			if !covered(aim):break
			aim=randf_range(-1.8,1.8)
	prepare_contact()
	if !m.batting():
		var diff = (.20-.024*difficulty+.048*spin-.00078*bat_player.bat)
		input_at = hit_at+randf_range(-diff,diff)
	record_frame(phase())

func covered(a):
	var dir = Vector2(sin(a),-cos(a))
	for spot in field:
		if (spot-Vector2(0,9)).normalized().dot(dir)>.984:return true
	return false

func swing(which:String):
	if state!="delivery" or style!="":return
	if aim!=chosen_aim:prepare_contact()
	input_at=clock+.047
	style=which

func impact():
	var p = ball.position
	var dt = input_at-hit_at
	var real_dt = abs(dt)
	var chance = float(bat_player.bat)*.001
	var tolerance = .095+chance+(.038-.026*difficulty if m.batting() else -.032)
	if style=="defend":tolerance+=.055
	if style=="loft":tolerance-=.021
	var reach = 1.01 if foot==3 else .92
	# A very late back-foot pull can bring the bat down onto the bails.
	if foot==2 and style=="loft" and real_dt>.16 and p.y>1.1 and abs(aim)>1.18 and legal=="" and !last_free:
		timing="Off balance"
		finish(0,"","Hit wicket")
		return
	var leg = p.x*play_side<-.63
	if real_dt>tolerance or abs(p.x-.13*play_side)>reach or p.y>2.12 or style=="":
		timing = "Left alone" if style=="" else ("Too early" if dt<0 else "Too late")
		state="miss"
		if legal=="" and (abs(p.x)>.97 or p.y>2.18 or leg):legal="Wd"
		return
	contact = true
	hit_camera=cam.transform
	hit_fov=cam.fov
	squad[0].contact_line=p.x
	squad[0].contact_height=p.y
	var edge = real_dt>tolerance*.83 or abs(p.x)>.83
	var correct_step = (foot==2 and p.y>.8) or (foot==1 and p.y<.78)
	var quality = clampf(1.02-real_dt/tolerance*.82 + (.07 if correct_step else 0.0)-abs(p.x-.13*play_side)*.14,.1,1)
	timing = "Perfect" if quality>.81 else ("Early" if dt<0 else "Late")
	var angle = aim+dt*1.38+randf_range(-.08,.08)
	var power = (16+bat_player.bat*.118)*(.36+.70*quality)
	if m.batting():power*=.5+.5*strength
	var up = randf_range(.01,.085)
	if style=="loft":
		up=.64+(.94-quality)*.45
		power*=1.13
	if style=="defend":
		power=randf_range(3.5,8.2)
		up=-.15
	if edge:
		timing="Outside edge"
		angle=randf_range(1.7,2.97)*signf(p.x)
		up=.46
		power*=.62
	shot_name = describe(aim*play_side,p.y)
	if m.batting():
		recent_aims.append(angle)
		if recent_aims.size()>5:recent_aims.pop_front()
	vel = Vector3(sin(angle)*cos(up),sin(up),-cos(angle)*cos(up))*power
	effect.emit("bat")
	did_bounce=false
	state="live"
	live_time=0
	age=0
	squad[0].pose(style,.5,aim,shot_weight())
	if !m.batting() and power>8:
		# Estimate the time until a fielder intercepts the ball. Wait if
		# the nearest reachable point would leave too little time to run.
		var best=12.0
		var ground=Vector2(p.x,p.z)
		var v=Vector2(vel.x,vel.z)
		for k in 24:
			var t=.2*float(k+1)
			ground+=v*.2
			v=v.move_toward(Vector2.ZERO,1.05)
			for pt in field:
				if pt.distance_to(ground)<maxf(1,(t-.25)*6.6):
					best=minf(best,t+.52+ground.length()/27.0)
		if best>randf_range(2.95,3.5) or (s.target==s.runs+1 and s.balls==s.overs*6-1):
			run()

func describe(a,h):
	return BATTING.describe(a,h,style)

func run():
	if state not in ["live","return"] or cancelling: return
	if running: queued=true
	else:
		run_start=live_time
		running=true

func run_weight() -> float:
	if runs>0:return 1.0
	if !running:return 0.0
	if !contact:return 1.0
	return smoothstep(0.,BATTING.TRANSFER_TIME,live_time-maxf(.104,run_start))

func gait() -> float:
	return (live_time-maxf(.104,run_start))*BATTING.STRIDES_PER_SECOND

func cancel():
	if queued:queued=false
	elif running and !diving: cancelling=true

func race(dt):
	if !running:return
	var rate = 4.99+.014*minf(bat_player.speed,m.batter(s.partner).speed)
	if diving:rate*=1.30
	distance+=dt*rate*(-1 if cancelling else 1)
	if distance>=17.68 or distance<=0:
		if !cancelling:runs+=1
		running=queued
		distance=0
		diving=false
		cancelling=false
		queued=false
		if s.target>0 and s.runs+runs+int(legal=="Nb")>=s.target:
			finish(runs+int(legal=="Nb"),legal)
			return
		if !m.batting() and state=="live" and ball.position.length()>50 and runs<2:
			run()
	for i in 2:
		var t = distance/17.68
		if (runs+i)%2:t=1-t
		var x = .93 if i==0 else -1.25
		var p = squad[i]
		var to=Vector3(x,0,lerpf(8.95,-8.95,t))
		var blend=run_weight()
		if blend<1.0 and running:
			p.position=(bat_base if i==0 else OTHER).lerp(to,blend)
			if draw_pose:
				if i==0:p.pose(style,phase(),aim,shot_weight(),blend,gait())
				else:p.pose("partner",fposmod(clock*.59,1.),0.,1.,blend,gait())
			continue
		else:p.position=to
		p.rotation.y=PI if (runs+i+int(cancelling))%2 else 0
		if draw_pose:p.pose(("dive" if diving else "run") if running else "partner", clampf((distance-14)/3.68,0,1) if diving else fposmod(gait(),1.0))

func field_ball(dt):
	var pos = ball.position
	var ground = Vector3(pos.x,0,pos.z)
	var min_dist = INF
	var closest = 0
	for i in [2,3,5,6,7,8,9,10,11,12,13]:
		var p = squad[i]
		var d = p.position.distance_to(ground)
		if d<min_dist:
			min_dist = d
			closest = i
		if live_time<.27 or (d>17 and i!=chase):continue
		if i==3 and pos.z<6.5:continue
		if i==2 and pos.z>0:continue
		var fp = m.bowler(play_index[i])
		var dest = ground+Vector3(vel.x,0,vel.z)*minf(.74,d*.055)
		if p.position.distance_to(dest)>.08:
			p.look_at(dest)
			p.position = p.position.move_toward(dest,dt*(4+.032*fp.field))
			if draw_pose:p.pose("run",fmod(live_time*2.4,1))
	chase = closest
	if live_time<.15:return
	var in_reach=min_dist<1.32
	var diving_stop=did_bounce and pos.y<.56 and min_dist<2.1 and vel.length()>10
	if diving_stop:
		squad[chase].pose("dive",clampf((2.1-min_dist)*.8+.25,0,1))
		in_reach=min_dist<1.32+(m.bowler(play_index[chase]).field-53)*.012
	if in_reach and pos.y<2.1 or live_time>11.5:
		if !did_bounce and pos.y>.16 and !last_free and legal=="":
			squad[chase].pose("catch",.7)
			finish(0,"","Caught")
			return
		state="return"
		age=0
		throw_to=Vector3(0,.48,10.06 if pos.z>=0 else -10.06)
		launch=pos
		effect.emit("pick")
		var q = squad[chase]
		var accuracy = m.bowler(play_index[chase]).field*.01
		throw_delay = (.68 if diving_stop else .38)+(1.0-accuracy)*.43
		# A wide throw takes extra time to collect before breaking the stumps.
		if randf()>accuracy+.02:throw_delay+=randf_range(.18,.58)
		throw_duration = maxf(.18,launch.distance_to(throw_to)/(18.0+accuracy*11))
		q.look_at(Vector3(0,0,throw_to.z))


# Positions are sampled independently of the display frame rate.
func seek_replay(t):
	if state!="replay":return
	replay_time=clampf(t,0,(replay.size()-1)/30.0)
	var cursor=replay_time*30
	var n=clampi(floori(cursor),0,replay.size()-1)
	var frame=replay[n]
	var upcoming=replay[mini(n+1,replay.size()-1)]
	var f=cursor-n
	ball.position=frame[0].lerp(upcoming[0],f)
	ball.rotation=Vector3(lerpf(frame[16],upcoming[16],f)*19,.18,.64)
	shade.position=Vector3(ball.position.x,.025,ball.position.z)
	for i in squad.size():
		squad[i].transform=frame[i+1].interpolate_with(upcoming[i+1],f)
		if i<2 and !frame[17]:
			var blend=lerpf(frame[24],upcoming[24],f)
			var stride=lerpf(frame[25],upcoming[25],f)
			if i==1:
				squad[i].pose("partner",fposmod(lerpf(frame[16],upcoming[16],f)*.59,1.),0.,1.,blend,stride)
				continue
			var ph=lerpf(frame[15],upcoming[15],f)
			squad[i].contact_depth=frame[19]
			squad[i].contact_height=frame[20]
			squad[i].contact_line=frame[21]
			var action=frame[22] if frame[22]!="" else upcoming[22]
			squad[i].pose(action if action!="" else "swing",ph,frame[18],
				lerpf(frame[23],upcoming[23],f),blend,stride)
		elif i<2 and frame[i+1].origin.distance_to(upcoming[i+1].origin)>.01:
			squad[i].pose("run",fposmod(lerpf(frame[25],upcoming[25],f),1.))
		elif i==2 and frame[16]<.49:
			var release_clock=lerpf(frame[16],upcoming[16],f)
			squad[i].pose("bowl",clampf(.65+.35*release_clock/.45,0,1))
		elif frame[i+1].origin.distance_to(upcoming[i+1].origin)>.01:
			squad[i].pose("run",fmod(replay_time*2.25,1))
		else:squad[i].pose("idle",fmod(replay_time,1))
	var focus=ball.position
	if replay_angle==0:
		camera(focus+Vector3(4.5*play_side,1.65,2.1),focus+Vector3.UP*.22,40)
	else:
		var frame_width=maxf(1,(focus-bat_base).length()*.15)
		var pos=bat_base+Vector3(4.05*play_side,1.38,-2.59)
		var center=bat_base+Vector3(.0,1.01,-.26)
		if frame[16]>hit_at:
			var tilt=smoothstep(.18,1.02,lerpf(frame[16],upcoming[16],f)-hit_at)
			pos=pos.lerp(Vector3(11*play_side,10.6,16.5),tilt)
			center=center.lerp(focus,tilt)
		camera(pos,center,33+minf(15,frame_width*2.0))
	ball.scale=Vector3.ONE*clampf(focus.distance_to(cam.position)/12,1,3.5)

func cutaway(delta):
	cutaway_time+=delta
	var u=clampf(cutaway_time/.65,.0,1.0)
	var gesture=fmod(cutaway_time*.82,1) if celebration=="four" else u*.85
	squad[4].pose(celebration,gesture)
	var drift=1.0-exp(-cutaway_time*1.6)
	camera(Vector3(-1.55+.5*drift,1.35,-6.88-.48*drift),Vector3(0,1.36,-12),33.5)
	# Keep the official unobstructed when the bowler, non-striker or a
	# close-in fielder finishes inside this short telephoto shot.
	for p in squad:
		p.visible=p==squad[4] or p.position.distance_to(cam.position)>6.4

func advance(delta):
	if state=="replay":
		if replay_paused:return
		var next_time=replay_time+delta*.44
		if next_time*30>=replay.size():end_replay()
		else:seek_replay(next_time)
		return
	if state=="ready":
		if arrival_time>0.0:
			arrival_time=maxf(arrival_time-delta,0)
			var t=pow(arrival_time/.95,3)
			delivery_camera()
			var bat_side=1.0 if m.batting() else -1.0
			cam.position+=Vector3(4.0*bat_side,6.0,5.0*bat_side)*t
			cam.rotate_object_local(Vector3.RIGHT,-.165*t)
			cam.rotate_y(.22*t)
			cam.fov+=10*t
		age+=delta
		guard_cycle=fmod(age*.48,1)
		squad[0].pose("idle",guard_cycle,aim)
		squad[1].pose("partner",fmod(age*.42,1))
		return
	if state=="result":
		if celebration!="":cutaway(delta)
		elif !contact and !running and runs==0 and recovery_time<.85:
			# The keeper can take a missed ball before the wrists finish
			# travelling. Complete the stroke without advancing the match.
			recovery_time+=delta*.67
			squad[0].pose(style if style!="" else "swing",phase(recovery_time),aim,shot_weight(recovery_time))
		return
	accum+=minf(delta,.12)
	while accum>=STEP:
		accum-=STEP
		draw_pose=accum<STEP
		tick(STEP)
		if state=="result":break
	if ball.visible:
		ball.rotation=Vector3(clock*19,.18,.64)
		shade.position=Vector3(ball.position.x,.025,ball.position.z)

func record_frame(ph: float):
	if state=="result" or replay.size()>=560:return
	var frame=[ball.position]
	for p in squad:frame.append(p.transform)
	frame.append(ph)
	frame.append(clock)
	frame.append(run_weight()>=1.)
	frame.append(aim)
	frame.append(squad[0].contact_depth)
	frame.append(squad[0].contact_height)
	frame.append(squad[0].contact_line)
	frame.append(style)
	frame.append(shot_weight())
	frame.append(run_weight())
	frame.append(gait())
	replay.append(frame)

func tick(dt):
	age+=dt
	if state=="meter":
		meter=1.0-absf(1.0-fmod(age*.94,2))
		return
	if state=="runup":
		guard_cycle=fposmod(guard_cycle+dt*lerpf(.48,1.13,smoothstep(.0,.45,age)),1.)
		approach()
		return
	var slow=.88
	if state=="delivery":
		slow=[.44,.56,.71][difficulty] if m.batting() else .82
		# Leave the last few centimetres readable in the live view.
		slow*=lerpf(.81,1.,smoothstep(.056,.17,hit_at-clock))
	elif contact:slow=lerpf(.51,.88,smoothstep(.075,.235,live_time))
	dt*=slow
	clock+=dt
	if state=="delivery" and style=="" and aim!=chosen_aim:prepare_contact()
	if clock<=.48 and !contact:
		var recovery=clampf(clock/.45,0,1)
		squad[2].position.z=-8.92+recovery*1.97
		if draw_pose:squad[2].pose("bowl",.65+.35*recovery)
	if state=="delivery" or state=="miss":
		if state=="delivery":clock=minf(clock,hit_at)
		ball.position=path_at(clock)
		if clock>=bounce_at and !did_bounce:
			did_bounce=true
			effect.emit("pitch")
		vel=after_velocity-Vector3.UP*(9.81*(clock-bounce_at)) if did_bounce else first_velocity+Vector3(curve,-9.81,0)*clock
	var ph=phase()
	if draw_pose and !running and runs==0:
		if state in ["delivery","miss"] or style!="":squad[0].pose(style if style!="" else "swing",ph,aim,shot_weight())
		squad[1].pose("partner",fmod(clock*.59,1.0))
	if state=="delivery" or state=="miss":
		if state=="delivery" and clock>=hit_at:
			impact()
			# Always store an exact impact sample, even between render frames.
			record_frame(phase())
			stream_tick=0
			return
		elif state=="miss" and ball.position.z>=10.04:
			var hits = abs(ball.position.x)<.17 and ball.position.y<.76
			if hits and legal=="" and !last_free:
				finish(0,"","LBW" if ball.position.y>.4 and ball.position.x<0 else "Bowled")
			elif foot==3 and !last_free and legal!="Nb":
				finish(1 if legal=="Wd" else 0,legal,"Stumped")
			elif legal=="" and style!="" and abs(ball.position.x)<.34 and ball.position.y<.8 and foot==1:
				loose_ball("Lb")
			elif legal=="" and abs(ball.position.x)>.46 and ball.position.y>1.12 and randf()>.01*m.bowler(s.keeper).field:
				loose_ball("B")
			else:finish(1 if legal!="" else 0,legal)
	elif state in ["live","return"]:
		live_time+=dt
		if live_time>.25:squad[3].visible=true
		race(dt)
		if state=="result":return
		if state=="live":
			var air = ball.position.y>.06 or abs(vel.y)>.9
			vel.y-=9.81*dt
			ball.position+=vel*dt
			vel*=1.0-dt*.0035*vel.length()
			if ball.position.y<.045:
				ball.position.y=.045
				if !did_bounce:effect.emit("pitch")
				did_bounce=true
				vel.y=abs(vel.y)*.42 if abs(vel.y)>.9 else 0.0
			if !air:vel=vel.move_toward(Vector3.ZERO,dt*5.6)
			if Vector2(ball.position.x,ball.position.z).length()>=68:
				finish((4 if did_bounce else 6)+int(legal=="Nb"),legal)
				return
			field_ball(dt)
		else:
			var duration = throw_duration
			var f=clampf((age-throw_delay)/duration,0,1)
			if draw_pose:squad[chase].pose("throw",clampf(age*1.8,0,1))
			ball.position=launch.lerp(throw_to,f)+Vector3.UP*4*f*(1-f)*duration*1.25
			if f>=1:
				var out = running and distance>.22 and distance<17.6
				finish(runs+int(legal=="Nb"),legal,"Run out" if out else "",((throw_to.z>0) != cancelling) != bool(runs%2))
				return
		var t = ball.position
		var back = Vector3(0,0,1 if m.batting() else -1)
		var follow = clampf(live_time*1.9,0,1)
		var n = Vector3(t.x,.2,t.z)*.72
		var target = n + Vector3(0,12+minf(t.length()*.22,14),0)+back*22
		var center=t*.82
		if contact and live_time<.50:
			# Give the player time to see the bat clear the body. Open
			# out into the tracking view as the ball reaches the infield.
			var u=smoothstep(.082,.50,live_time)
			var to=Transform3D(Basis.looking_at(center-target,Vector3.UP),target)
			cam.transform=hit_camera.interpolate_with(to,u)
			cam.fov=lerpf(hit_fov,57,u)
		else:
			cam.position=cam.position.lerp(target,dt*(3.2+follow*3.0))
			cam.look_at(center)
			cam.fov=lerpf(cam.fov,57,dt*5)
		ball.scale=Vector3.ONE*clampf(t.distance_to(cam.position)/15,1,2.1)
	stream_tick+=1
	# Leave room for the exact impact frame in the 30 Hz clip.
	if stream_tick%4==0 and (state!="delivery" or hit_at-clock>2.*dt):record_frame(ph)

func loose_ball(extra):
	legal=extra
	shot_name="Leg bye" if extra=="Lb" else "Bye"
	did_bounce=true
	state="live"
	live_time=0
	age=0
	squad[3].visible=true
	if extra=="Lb":
		ball.position.z=8.95
		vel=Vector3(14*play_side,1.8,-4)
		effect.emit("pick")
	else:
		vel=Vector3(vel.x*2,1.1,20)
	if !m.batting():run()

func shot_weight(extra_time:=0.0) -> float:
	if style=="":return 0.
	if !m.batting():return 1.
	return smoothstep(.0,.069,clock+extra_time-(input_at-.047))

func phase(extra_time:=0.0) -> float:
	# A longer delivery gives the batter more preparation time. The
	# downswing reaches contact at the same speed on either side of .5.
	var elapsed: float=clock+extra_time-hit_at
	if elapsed>=0.:
		if style=="":return .490-.217*smoothstep(.0,.365,elapsed)
		return .5+elapsed*BATTING.CONTACT_RATE
	var u: float=clock/hit_at
	var exponent: float=(BATTING.CONTACT_RATE*hit_at-.243)/.19
	var t := .067+.243*u+.19*pow(u,exponent)
	# A leave checks the wrists just short of the ball. Keep advancing
	# while awaiting input so even a last-frame tap has a short path.
	var commit := 0.0
	if style!="" and !m.batting():return t
	if style!="":
		var tap: float=input_at-.047
		commit=smoothstep(0.,maxf(.001,minf(.051,hit_at-tap)),clock-tap)
	return t-.010*(1.-commit)*smoothstep(.433,.5,t)

func finish(total,extra,wicket="",non_striker=false):
	if state=="result":return
	if s.target>0 and s.runs+total>=s.target:
		wicket=""
		if s.runs+int(extra in ["Wd","Nb"])>=s.target:total=1
	state="result"
	celebration=""
	cutaway_time=0.0
	recovery_time=0.0
	result = wicket.to_upper() if wicket!="" else ("DOT BALL" if total==0 else ("%d RUN%s"%[total,"S" if total!=1 else ""]))
	if extra!="":result+="  •  "+extra
	if total-int(extra=="Nb") in [4,6] and wicket=="" and extra in ["","Nb"]:
		result=("SIX" if total>=6 else "FOUR")+("  + NB" if extra=="Nb" else "")
		celebration="six" if total>=6 else "four"
	if wicket!="":
		celebration="out"
		effect.emit("stumps" if wicket in ["Bowled","Run out","Stumped"] else "appeal")
	if wicket!="" or total>=4:effect.emit("cheer")
	else:effect.emit("pick")
	report="  /  ".join([CHOICES[kind],"%.0f km/h"%speed])
	if timing!="":report+="  /  "+timing
	if shot_name!="":report+="  /  "+shot_name
	m.record(total,extra,wicket,non_striker)
	s=m.s
	was_out=wicket!=""
	if celebration!="":cutaway(0)
	update_board()
	saved.emit()

func watch():
	if state!="result" or replay.is_empty():return
	before={ "target":Vector3(squad[0].contact_line,squad[0].contact_height,squad[0].contact_depth),
		"cam":cam.transform, "fov":cam.fov, "pos":ball.position, "poses":[], "scale":ball.scale,"keeper":squad[3].visible }
	for p in squad:before.poses.append(p.transform)
	replay_time=0
	replay_angle=0
	replay_paused=false
	state="replay"
	for p in squad:p.visible=true
	seek_replay(0.0)

func end_replay():
	if state!="replay":return
	state="result"
	cam.transform=before.cam
	cam.fov=before.fov
	squad[3].visible=before.keeper
	ball.position=before.pos
	ball.scale=before.scale
	shade.position=Vector3(ball.position.x,.025,ball.position.z)
	for i in squad.size():
		squad[i].transform=before.poses[i]
		if i==0 and !running and runs==0:
			squad[i].contact_line=before.target.x
			squad[i].contact_height=before.target.y
			squad[i].contact_depth=before.target.z
			squad[i].pose(style if style!="" else "swing",phase(recovery_time),aim,shot_weight(recovery_time))
		else:squad[i].pose("partner" if i<2 else "idle",0)
	if celebration!="":cutaway(0)
