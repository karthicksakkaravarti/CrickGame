extends RefCounted
## Right-handed action in player space. The stride starts at run phase 0.46.
## Y is vertical. Negative Z points towards the striker.

const RELEASE := 0.65
const RUN_PHASE := 0.46
const UP := Vector3.UP
const F := Vector3.FORWARD
const X := Vector3.RIGHT
const HIPS := [
	[0.0, Vector3(-.030,.895,0)], [.08, Vector3(-.042,.865,.02)],
	[.215,Vector3(.002,1.014,.042)], [.3,Vector3(.037,.902,.023)],
	[.365,Vector3(.054,.813,.027)], [.45,Vector3(.023,.846,.001)],
	[.518,Vector3(-.010,.747,-.012)], [.583,Vector3(-.055,.831,-.018)],
	[.65,Vector3(-.075,.924,-.014)], [.713,Vector3(-.056,.869,.01)],
	[.80,Vector3(.012,.818,.02)], [.86,Vector3(.051,.863,.02)],
	[.94,Vector3(.019,.925,.022)], [1.,Vector3(-.043,.845,0)]
]
# Chest turn, lean towards the pitch and lateral flexion. Left arm leads
# the gather. Front shoulder then drops to give the bowling arm clearance.
const TORSO := [
	[0., Vector3(-.082,.325,-.071)], [.10, Vector3(-.242,.22,-.105)],
	[.205,Vector3(-.637,.026,-.14)], [.32,Vector3(-.904,-.069,-.20)],
	[.425,Vector3(-1.047,-.139,-.245)], [.508,Vector3(-.915,-.075,-.123)],
	[.565,Vector3(-.49,.021,.188)], [.614,Vector3(-.12,.12,.467)],
	[.65,Vector3(.189,.214,.593)], [.709,Vector3(.669,.639,.397)],
	[.766,Vector3(.992,.852,.142)], [.822,Vector3(.885,.729,.078)],
	[.915,Vector3(.395,.442,-.12)], [1.,Vector3(-.022,.227,-.042)]
]
# Ankle paths outside the planted intervals. Left foot drives off the
# ground, rear foot lands first, front foot braces, rear leg kicks up.
const FRONT := [
	[0.,Vector3(-.086,.091,-.097)], [.072,Vector3(-.086,.091,.211)],
	[.16,Vector3(-.134,.284,.405)], [.233,Vector3(-.188,.463,.207)],
	[.319,Vector3(-.145,.521,-.157)], [.396,Vector3(-.117,.447,-.47)],
	[.47,Vector3(-.099,.196,-.62)], [.515,Vector3(-.084,.091,-.558)],
	[.721,Vector3(-.084,.091,.41863)], [.761,Vector3(-.104,.234,.589)],
	[.831,Vector3(-.209,.52,.597)], [.886,Vector3(-.229,.595,.102)],
	[.966,Vector3(-.161,.168,-.309)], [1.,Vector3(-.135,.091,-.231)]
]
const REAR := [
	[0.,Vector3(.086,.542,-.004)], [.084,Vector3(.116,.476,-.287)],
	[.176,Vector3(.145,.319,-.344)], [.244,Vector3(.114,.148,-.261)],
	[.293,Vector3(.084,.091,-.157)], [.43,Vector3(.084,.091,.429)],
	[.51,Vector3(.137,.251,.655)], [.601,Vector3(.14,.536,.755)],
	[.662,Vector3(.204,.699,.59)], [.727,Vector3(.229,.553,.164)],
	[.792,Vector3(.196,.166,-.377)], [.824,Vector3(.155,.091,-.29)],
	[.935,Vector3(.155,.091,.335)], [1.,Vector3(.131,.099,.371)]
]
# Left hand relative to the left shoulder. Reach skyward, pull down
# past the ribs and clear the path of the right hand on the follow-through.
const GUIDE := [
	[0.,Vector3(-.125,-.254,-.029)], [.112,Vector3(-.05,-.082,-.336)],
	[.198,Vector3(.046,.103,-.331)], [.29,Vector3(.071,.334,-.367)],
	[.393,Vector3(.012,.49,-.287)], [.471,Vector3(-.057,.319,-.45)],
	[.533,Vector3(-.135,.063,-.526)], [.606,Vector3(-.078,-.211,-.285)],
	[.662,Vector3(-.047,-.286,.058)], [.735,Vector3(.039,-.189,.269)],
	[.824,Vector3(-.118,-.176,.367)], [.937,Vector3(-.175,-.265,.146)],
	[1.,Vector3(-.144,-.278,-.112)]
]
# Rotation in the delivery plane, lateral sweep, and reach. Unwrapped
# angle permits a continuous windmill through the vertical without a
# shortest-path reversal. Arm is straight from the upswing to release.
const ARM := [
	[0.,Vector3(-1.142,.048,.279)], [.105,Vector3(-1.636,-.169,.335)],
	[.198,Vector3(-1.53,-.432,.362)], [.289,Vector3(-1.07,-.234,.422)],
	[.364,Vector3(-.562,.122,.492)], [.43,Vector3(.026,.303,.56)],
	[.505,Vector3(.705,.329,.593)], [.561,Vector3(1.404,.237,.602)],
	[.612,Vector3(2.245,.026,.602)], [.65,Vector3(3.311,.061,.602)],
	[.681,Vector3(4.421,.156,.602)], [.719,Vector3(5.085,-.518,.59)],
	[.771,Vector3(5.699,-.992,.564)], [.842,Vector3(6.074,-1.103,.49)],
	[.917,Vector3(5.981,-.281,.437)], [1.,Vector3(6.151,.147,.366)]
]
const SPIN_ARM := [
	[0.,Vector3(-1.142,.048,.279)], [.117,Vector3(-1.578,-.287,.392)],
	[.223,Vector3(-1.772,-.413,.407)], [.333,Vector3(-.928,.087,.493)],
	[.404,Vector3(.047,.511,.533)], [.492,Vector3(1.282,.618,.599)],
	[.573,Vector3(2.155,.228,.602)], [.65,Vector3(3.252,.291,.602)],
	[.714,Vector3(4.615,.432,.59)], [.781,Vector3(5.203,-.798,.526)],
	[.86,Vector3(5.746,-.968,.454)], [.933,Vector3(5.887,-.135,.445)],
	[1.,Vector3(6.151,.147,.366)]
]

# Non-uniform cubic interpolation. The two sides of a key use the
# same time derivative, so the body does not stop at each pose.
static func _track(keys: Array, t: float) -> Vector3:
	var i := 0
	while i < keys.size()-2 and t > keys[i+1][0]:
		i+=1
	var a: Array = keys[maxi(0,i-1)]
	var b: Array = keys[i]
	var c: Array = keys[i+1]
	var d: Array = keys[mini(keys.size()-1,i+2)]
	var width: float = c[0]-b[0]
	var u: float = (t-b[0])/width
	var m0: Vector3 = (c[1]-a[1])*(width/(c[0]-a[0]))
	var m1: Vector3 = (d[1]-b[1])*(width/(d[0]-b[0]))
	return b[1].lerp(c[1],u*u*(3.-2.*u)) + u*(1.-u)*((1.-u)*m0-u*m1)

static func sample(phase: float, spin: bool) -> Dictionary:
	var t := clampf(phase,0,1)
	var root := _track(HIPS,t)
	var angles := _track(TORSO,t)
	var left := _track(FRONT,t)
	var right := _track(REAR,t)
	var flight := smoothstep(0.,.207,t)*(1.-smoothstep(.77,1.,t))
	# The spinner stays taller, pivots further and uses a wider arm slot.
	if spin:
		angles.x += flight*(smoothstep(.442,.757,t)*.55-.215)
		angles.y *= 1.-flight*.3
		angles.z *= 1.-flight*.5
		root.y -= .067*sin(PI*clampf((t-.063)/.221,0.,1.))
	var yaw := angles.x
	var lean := angles.y
	var roll := angles.z
	var forward := 2.78/RELEASE
	var through := 1.97/(1.-RELEASE)
	if t < .072:
		left = Vector3(-.086,.091,-.097+forward*t)
	if t >= .293 and t <= .43:
		right = Vector3(.084,.091,-.157+(t-.293)*forward)
	if t >= .515 and t <= .721:
		left = Vector3(-.084,.091,.019+(t-RELEASE)*(forward if t < RELEASE else through))
	if t >= .824 and t <= .935:
		right = Vector3(.155,.091,-.29+(t-.824)*through)
	var feet: Array[Vector3] = [left,right]
	for i in 2:
		feet[i].y=maxf(.091,feet[i].y)
		var hip := Basis(UP,yaw*.63)*Vector3((2*i-1)*.092,0,0)
		var delta := root+hip-feet[i]
		var ceiling := feet[i].y+sqrt(maxf(0.,.839*.839-delta.x*delta.x-delta.z*delta.z))
		var ease := maxf(.0,.039-absf(root.y-ceiling))
		root.y = minf(root.y,ceiling)-ease*ease/.156
	var chest := Basis(UP,yaw)*Basis(F,-roll)*Basis(X,-lean)
	var lead := _track(GUIDE,t)
	if spin: lead *= 1.-.125*flight
	var arc := _track(SPIN_ARM if spin else ARM,t)
	var reach := Vector3(sin(arc.y),-cos(arc.x)*cos(arc.y),sin(arc.x)*cos(arc.y))*arc.z
	var arms: Array[Vector3] = [
		root+chest*Vector3(-.197,.461,0)+lead,
		root+chest*Vector3(.197,.461,0)+reach,
	]
	var foot_yaw := Vector2(.174-.25*flight+.383*smoothstep(.636,.881,t),
		-.174-(1.01 if spin else .765)*smoothstep(.045,.29,t)*(1.-smoothstep(.422,.663,t)))
	return {"root":root,"yaw":yaw,"lean":lean,"roll":roll,"look":yaw*.12,
		"nod":.038+.108*flight-.096*smoothstep(.612,.817,t),
		"feet":feet,"arms":arms,"foot_yaw":foot_yaw}
