extends RefCounted
## Author the strokes once in right-handed local space. Toward the bowler is
## -Z, +X is point. The rig mirrors the entire pose for a left hander.
const UP := Vector3.UP
const X := Vector3.RIGHT
const F := Vector3.FORWARD
const CONTACT := .5
const CONTACT_RATE := 1.26
const TRANSFER_TIME := .30
const STRIDES_PER_SECOND := 2.5

static func describe(a: float, h: float, action: String) -> String:
	if action=="defend":return "Defence"
	if absf(a)>2.45:return "Scoop" if action=="loft" else "Glance"
	if absf(a)>1.86:return "Reverse sweep" if a>0 else "Sweep"
	if absf(a)>1.15:
		if a>0:return "Square cut"
		return "Hook" if h>1.28 else "Pull"
	if absf(a)>.7:return "Cover drive" if a>0 else "Flick"
	if absf(a)>.26:return "Off drive" if a>0 else "On drive"
	return "Straight drive"

# Square cuts meet the ball late, pulls farther in front of the body.
static func depth(a: float) -> float:
	if absf(a)>2.45:return .38
	if absf(a)>1.86:return .66
	if absf(a)>1.15:return .27 if a>0 else .69
	return .55

static func _orientation(blade: Vector3, face: Vector3) -> Basis:
	var y := -blade.normalized()
	var x := face.cross(y).normalized()
	return Basis(x,y,x.cross(y))

# The keys share tangents across the backlift, contact and follow-through.
# Interpolate handle translation and rotation separately so the blade remains
# rigid, even at the highest wrist speed. Times are in units of shot phase.
const KEYS := [0., .267, .386, CONTACT, .628, .865, 1.08, 1.50]
static func _path(t: float, grips: Array, frames: Array) -> Transform3D:
	var i := 0
	while i<KEYS.size()-2 and t>KEYS[i+1]:i+=1
	var p := maxi(0,i-1)
	var n := mini(i+2,KEYS.size()-1)
	var span: float=KEYS[i+1]-KEYS[i]
	var u := clampf((t-KEYS[i])/span,0.,1.)
	var pre: float=KEYS[p]-KEYS[i]
	var post: float=KEYS[n]-KEYS[i]
	var grip: Vector3=grips[i].cubic_interpolate_in_time(grips[i+1],grips[p],grips[n],u,span,pre,post)
	var start: Quaternion=frames[i].get_rotation_quaternion()
	var q := start.spherical_cubic_interpolate_in_time(frames[i+1].get_rotation_quaternion(),
		frames[p].get_rotation_quaternion(),frames[n].get_rotation_quaternion(),u,span,pre,post)
	return Transform3D(Basis(q),grip)

# When a tap changes the stroke, both poses keep advancing on the same
# clock. Blend targets before solving reach so both hands keep their grip.
static func blend(stroke: Dictionary, base: Dictionary, weight: float) -> void:
	for key in ["root","yaw","lean","roll","look","nod","turn","grip","spot","attack"]:
		stroke[key]=lerp(base[key],stroke[key],weight)
	stroke.basis=base.basis.slerp(stroke.basis,weight)
	for i in 2:stroke.feet[i]=base.feet[i].lerp(stroke.feet[i],weight)

# A continuous arc through impact. The normal of the face bisects the lines
# to the bowler and the intended gap. The toe leads the wrists on release.
static func sample(action: String, phase: float, a: float, step: int, ball: Vector3, rhythm:=0.0) -> Dictionary:
	var idle := action=="idle"
	var t := 0.0 if idle else phase
	var breath := sin(phase*TAU) if idle else rhythm
	var shot := describe(a,ball.y,action)
	var defend := shot=="Defence"
	var cut := shot=="Square cut"
	var pull := shot=="Pull" or shot=="Hook"
	var sweep := shot=="Sweep" or shot=="Reverse sweep"
	var glance := shot=="Glance" or shot=="Scoop"
	var flick := shot=="Flick"
	var loft := action=="loft"
	var off := 1.0 if a>=0 else -1.0
	var side := sin(a)
	var low := 1.0-smoothstep(.12,.53,ball.y)
	var high := smoothstep(.65,1.47,ball.y)
	var back := step==-1 or (step==0 and (cut or pull or glance or ball.y>.98))
	var advance := 1.0 if step>0 else 0.0
	var wind := smoothstep(.046,.331,t)
	var plant := smoothstep(.117,.439,t)
	var rotate := smoothstep(.254,.599,t)
	var through := smoothstep(.46,.879,t)
	var settle := smoothstep(.84,1.42,t)
	var release := smoothstep(.407,.671,t)
	var gather := wind*(1.0-rotate)
	var active := 1.0-settle*.46
	var high_finish := 1.0 if loft else 0.0
	var across := cut or pull or sweep
	var power := .12 if defend else 1.0
	# Contact geometry from the ball's measured line, height and depth.
	# Short-pitched balls use a horizontal blade. On a low ball the hands
	# drop with the hips, and the blade slopes to keep the toe off the turf.
	var down := clampf((1.01-ball.y)*1.37,-.51,.732)
	if sweep:down=clampf((.61-ball.y)*1.55,-.58,.79)
	down=lerpf(.97,down,smoothstep(.08,.228,ball.y))
	var pick_up := .10 + .19*side
	var rake := -.14-.24*high_finish
	if defend:
		pick_up=.035
		rake=.05
	var d := Vector3(pick_up,-1.0,rake).normalized()
	var face_angle := a*.52
	if across:
		# Cut travels out to point. A pull comes from outside off, across
		# the chest, and wraps around the lead shoulder on the leg side.
		var radial := sqrt(1.0-down*down)
		var azimuth := clampf(a*.49,-1.02,1.02)
		if sweep and off>0:azimuth-=PI
		d=Vector3(radial*cos(azimuth),-down,radial*sin(azimuth))
	elif glance:
		d=Vector3(.28*off,-.88,-.35 if loft else .23).normalized()
		face_angle=off*1.24
		d=d.slerp(Vector3(cos(face_angle),.14,sin(face_angle)).normalized(),high)
	elif flick:
		d=Vector3(.37,-.91,-.21).normalized()
	elif high>0:
		d=d.slerp(Vector3(cos(face_angle),.24,sin(face_angle)).normalized(),high)
	var face := Vector3(sin(face_angle),.35 if loft else (-.125 if defend else .018),-cos(face_angle))
	var impact_basis := _orientation(d,face)
	var tangent := impact_basis*F
	var axis := d.cross(tangent).normalized()
	var contact_distance := .542+.15*low
	var contact_grip := ball-d*contact_distance-tangent*.062
	var grip_y := maxf(contact_grip.y,.657 if sweep else .723)
	var clearance := grip_y-contact_grip.y
	contact_grip.y=grip_y
	var lift := Vector3(.247,.54,.84)
	if cut:lift=Vector3(.43,.76,.56)
	if pull:lift=Vector3(.64,.64,.42)
	if sweep:lift=Vector3(.71,.39,.45)
	if defend:lift=Vector3(.20,.05,.98)
	var prep := (1.0-wind)*(.075*side)
	var rock_back := (1.0-wind)*float(step==-1 or (step==0 and (cut or pull or glance)))
	var at_rest := _orientation(Vector3(.093+prep,-1.0,.21+.151*breath+.24*rock_back),F)
	var lifted := _orientation(lift,Vector3(.25,-.76,.69))
	var backswing := .67 if defend else (1.02 if sweep else 1.19)
	var follow_angle := .255 if defend else (1.36 if across else 1.28)
	var start_arc := impact_basis.rotated(axis,-backswing)
	var end_arc := impact_basis.rotated(axis,follow_angle)
	var end_dir := Vector3(-.43,.84,.33)
	var end_face := Vector3(.21,.19,.93)
	var end_offset := Vector3(-.15+.33*side,1.53+.12*high_finish,-.44)
	if cut:
		end_offset=Vector3(.53,1.34+.22*high_finish,-.31)
		end_dir=Vector3(.51,.59,-.69)
		end_face=Vector3(-.49,.77,.33)
	elif pull or sweep:
		end_offset=Vector3(-.48,1.39+.13*high_finish,-.12)
		end_dir=Vector3(-.50,.34,.86)
		end_face=Vector3(.31,.95,.06)
		if sweep:
			end_offset=Vector3(.52*off,1.03+.23*high_finish,-.19)
			end_dir=Vector3(.68*off,.51,.56)
	elif glance:
		end_offset=Vector3(.43*off,1.24,-.17)
		end_dir=Vector3(.41*off,.63,.63)
	elif flick:
		end_offset=Vector3(-.37,1.41,-.30)
		end_dir=Vector3(-.79,.59,.13)
	elif loft:
		end_dir=Vector3(.49*side,.99,-.09)
		end_offset.z=-.33
	# Footwork and body transfer precede the hands. Shoulders unwind over a
	# braced front knee for drives and pivot on the rear foot for cross bats.
	var stand := Vector3(-.193+.31*prep,.846+.005*breath-.025*rock_back,.013+.065*rock_back)
	var shift_x := clampf(contact_grip.x-(.075 if cut else (-.19 if pull else .27)),-.68,.32)
	if sweep:shift_x=clampf(ball.x-.16,-.45,.27)
	var target := Vector3(shift_x,.796-.119*low+.032*high,-.195-.06*advance)
	if back:target.z=.008 if cut else -.022
	if sweep:target.y=.565+.121*high
	var pivot := Vector3(-.042 if pull else .04*side,.061*power-.02,-.028)*through
	var root := stand.lerp(target,plant)+Vector3(-.044,-.022,.047)*gather+pivot
	var stride := .035 if back else .246+.079*advance
	var front := Vector3(-.236+prep*.69,.091,-.239+.04*rock_back)
	var rear := Vector3(-.185,.091,.236+.048*rock_back)
	var shift := shift_x-stand.x
	var front_lift := sin(PI*plant)
	front+=Vector3(shift*.91+side*.088,.083*front_lift,-stride)*plant
	rear.x+=shift*clampf(.22+absf(shift),.22,.9)*wind
	if back:
		rear.z+=.119*wind
		rear.y+=.053*sin(PI*wind)
		front.z+=.064*plant
	if sweep:
		rear.z+=.105*plant
		rear.y+=.109*plant
	else:rear.y+=(.074 if !back else .019)*release
	if pull:front.x-=.107*plant
	var yaw_at := -.58-side*.37
	if pull:yaw_at=.19
	if cut:yaw_at=-.58
	if sweep:yaw_at=-.17
	if defend:yaw_at=-.91
	var yaw := -1.196-prep-.175*gather+(yaw_at+1.204)*rotate
	yaw+=through*power*(.978 if pull else (.21 if cut else .562))
	yaw-=settle*(.36 if pull else .18)*power
	var lean := .256+.024*breath+.062*gather+plant*(.16+.32*low-.49*high)
	if pull:lean-=.216*plant
	if cut:lean+=.059*plant
	if sweep:lean+=.21*plant
	lean=lerpf(lean,.217 if sweep else .031,through*power)+.067*settle
	var roll := -.054-.072*gather+.12*side*plant+.101*through
	var look := -.052+(.11-ball.x)*.31*plant-a*.66*through
	var nod := .045+.015*breath+(.27-.34*high)*plant-(.26+.22*high_finish)*through
	var feet_turn := Vector2(lerpf(-.91,clampf(-.4-a*.29,-1.21,.39),plant),-1.44+.56*through)
	if pull or sweep:feet_turn+=Vector2(.55,.57)*release
	# Resolve the bat in one rigid frame, then solve both arms around the
	# handle. Smooth wrist travel keeps the blade moving through the ball.
	var guard := Vector3(.134+.49*prep,.761+.013*breath+.103*rock_back,-.036+.08*rock_back)
	var raised := Vector3(.217+shift*.46*smoothstep(.067,.248,t),1.083+.125*float(across),.154)
	if defend:raised.y=.98
	var finish := Vector3(root.x,0,root.z)+end_offset
	# The gloves accelerate before the blade uncoils. Carry the hands
	# along the line of the stroke before folding the elbows and relaxing.
	var before := contact_grip-tangent*(.11 if defend else .215)+UP*(.083 if defend else .147)
	var after := contact_grip+tangent*(.075 if defend else .259)+UP*(.018 if defend else .093)
	var top := _orientation(end_dir,end_face)
	if defend:
		finish=after+Vector3(.0,.077,-.041)
		top=end_arc.rotated(axis,.11)
	var soften := finish+Vector3(.04,-.147,.032)*power
	var rest := Vector3(root.x+.24,1.02 if !sweep else .85,root.z-.28)
	var relaxed := _orientation(Vector3(.46,-.75,-.53),Vector3(.31,.47,-.78))
	var path := _path(t,[guard,raised,before,contact_grip,after,finish,soften,rest],
		[at_rest,lifted,start_arc,impact_basis,end_arc,top,top.rotated(axis,-.238*power),relaxed])
	# Correct reach about a point travelling WITH the blade. Pinning the
	# bat to a stationary ball for several frames brakes it at contact.
	var contact := 1.0-smoothstep(.015,.15,absf(t-CONTACT))
	var sweet_spot := path.origin-path.basis.y*contact_distance-UP*clearance

	return {"root":root,"yaw":yaw,"lean":lean,"roll":roll,"look":look,"nod":nod,
		"feet":[front,rear],"turn":feet_turn,"grip":path.origin,"basis":path.basis,
		"attack":rotate*active,"contact":contact,"spot":sweet_spot}
