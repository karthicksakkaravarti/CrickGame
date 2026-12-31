extends Node3D
## A single textured and skinned mesh. Independent joint frames are solved
## from the feet and hands so both gloves keep hold of the moving handle.

const UP := Vector3.UP
const F := Vector3.FORWARD
const X := Vector3.RIGHT
const INK := Color("101c32")
const ICE := Color("f1f8ff")
const SILVER := Color("9fb6c9")
const WOOD := Color("f5cf8e")

const KIT = preload("res://art/player_uniforms.webp")
const CATALOG = preload("res://scripts/match.gd")
# One mobile forward pass. The R/G stencil in the atlas holds 100 numbers.
# UV2 maps the stencil over the shirt and supplies gloss elsewhere.
const ATHLETE = """
shader_type spatial;
render_mode unshaded;
uniform sampler2D prints: source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 tile;
uniform vec3 ink;
uniform float night;
void fragment(){
	vec3 cloth = COLOR.rgb;
	float polish = 0.075;
	if(UV.y<0.83) {
		vec3 kit = texture(prints,UV).rgb;
		vec2 uv = clamp(UV2,vec2(0.012),vec2(0.988));
		vec2 coverage = texture(prints,tile+uv*vec2(96.,68.)/2048.).rg;
		if(UV2.x<=0.0 || UV2.x>=1.0 || UV2.y<=0.0 || UV2.y>=1.0){ coverage = vec2(0.0); }
		kit = mix(kit,vec3(0.09,0.08,0.17),coverage.g*0.62);
		cloth *= mix(kit,ink,smoothstep(0.07,0.75,coverage.r));
	} else {
		polish = UV2.x;
		if(abs(polish-0.149)<0.0003){ cloth *= 1.0+0.05*sin(34.0*UV2.y)+0.023*sin(85.0*UV2.y); }
	}
	vec3 n = normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec3 key = normalize(vec3(-53.,41.,-22.));
	float lambert = clamp(dot(n,key)*0.78+0.22,0.,1.);
	float bounce = smoothstep(-0.89,0.92,n.y);
	vec3 sun = mix(vec3(1.,0.903,0.744),vec3(0.784,0.901,1.0),night);
	vec3 ambient = mix(vec3(0.42,0.387,0.411),vec3(0.795,0.858,0.99),bounce);
	vec3 ground = vec3(0.065,0.092,0.036)*max(-n.y,0.0);
	float fill = max(0.,dot(n,normalize(vec3(1.,0.2,0.8))));
	float top = clamp(dot(n,normalize(vec3(0.62,0.85,-0.1))),0.0,1.0);
	vec3 rgb = cloth * (ambient*0.82+ground+sun*lambert*0.52+fill*0.175+top*0.11);
	vec3 half_angle = normalize(key+eye);
	float reflected = clamp(dot(n,half_angle),0.0,1.0);
	float specular = pow(reflected,24.)*polish;
	float edge = 1.-clamp(dot(eye,n),0.,1.);
	vec3 rim = mix(vec3(0.72,0.84,0.95),sun,lambert);
	vec3 sky = reflect(-eye,n);
	float band = smoothstep(-0.02,0.18,sky.y)*(1.-smoothstep(0.21,0.35,sky.y));
	rgb += (0.103+0.319*polish)*edge*edge*edge*rim*(0.48+lambert+0.12*night);
	rgb += sun*(specular*0.4+pow(reflected,90.)*polish*0.32);
	rgb += vec3(0.8,0.92,1.)*(band*0.21+smoothstep(0.,1.,sky.y)*0.114)*polish;
	if(polish>0.47){
		float lights = sin(sky.x*11. + 13.*sky.z);
		rgb+=vec3(.71,.93,1.)*pow(max(0.,lights),4.)*band*polish*(.13+.19*night);
	}
	ALBEDO = clamp(rgb,vec3(0.),vec3(1.));
}
"""
static var athlete_program: Shader
var club := 0
var surface_uv := PackedVector2Array()
var detail_uv := PackedVector2Array()
var gloss := 0.0
var dusk := false

var left_handed := false
var footwork := 0
var contact_height := 0.44
var contact_line := INF
var shirt_number := -1
var model: MeshInstance3D
var role: String
var rig: Skeleton3D
var shade: MeshInstance3D
# Keep only a small local working set for changes of strike.
static var recent_meshes := {}

var primary: Color
var accent: Color
var face: Color
var print_color: Color
var fine: bool
var armor: bool
var bone := 0
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var joints := PackedInt32Array()
var weights := PackedFloat32Array()
var triangles := PackedInt32Array()

func build(kind: String, team: Color, trim: Color, number: int) -> void:
	role = kind
	armor = kind in ["bat","keep"]
	fine = armor or kind == "bowl"
	primary = Color("eb4c5d") if kind == "umpire" else team
	accent = INK if kind == "umpire" else trim
	for i in CATALOG.CLUBS.size():
		if team.is_equal_approx(Color(CATALOG.CLUBS[i][2])):
			club = i
			break
	dusk = get_parent() != null and "night" in get_parent() and get_parent().night
	print_color = Color("0b2354") if club==0 else (Color("fbc34a") if club==1 else ICE)
	rig = Skeleton3D.new()
	add_child(rig)
	var skin := Skin.new()
	for j in 17:
		rig.add_bone("joint_%d"%j)
		# In the fine mesh each pair of limb sections shares an elbow or
		# knee in bind space. Hands, feet, head and bat stay independent.
		var span := 0.0
		if fine:
			if j in [3,10]: span=0.421
			elif j in [6,13]: span=0.289
		skin.add_bind(j,Transform3D(Basis.IDENTITY,UP*span))
	model = MeshInstance3D.new()
	model.skin = skin
	rig.add_child(model)
	model.skeleton = NodePath("..")
	if athlete_program == null:
		athlete_program = Shader.new()
		athlete_program.code = ATHLETE
	var material := ShaderMaterial.new()
	material.shader = athlete_program
	material.set_shader_parameter("prints",KIT)
	material.set_shader_parameter("ink",Vector3(print_color.r,print_color.g,print_color.b))
	material.set_shader_parameter("night",1.0 if dusk else 0.0)
	model.material_override = material
	wear(number)
	model.custom_aabb = AABB(Vector3(-1.8,-0.1,-1.8),Vector3(3.6,3,3.6))
	shade = MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(4.8,4.8)
	shade.mesh = disc
	if shadow_program == null:
		shadow_program = Shader.new()
		shadow_program.code = SHADOW_CODE
	var material_shadow := ShaderMaterial.new()
	material_shadow.shader = shadow_program
	shade.material_override = material_shadow
	shadow_points.resize(17)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shade)
	shade.position = Vector3(0,0.014,0)
	pose("idle",0)

func wear(number: int) -> void:
	if shirt_number == number: return
	shirt_number = number
	model.material_override.set_shader_parameter("tile",Vector2((number%20)*96,1700+floori(number/20.0)*68)/2048)
	var key := "%s-%d-%d"%[role,club,number]
	if recent_meshes.has(key):
		model.mesh = recent_meshes[key]
		return
	face = [Color("ad6038"),Color("8c4328"),Color("da9058"),Color("a85a34"),Color("c17951")][number%5]
	bone = 0
	_shirt(number)
	bone = 1
	_head()
	for i in 2:
		_limbs(2+i*7)
	if role == "bat":
		bone = 16
		_bat()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = surface_uv
	arrays[Mesh.ARRAY_TEX_UV2] = detail_uv
	arrays[Mesh.ARRAY_BONES] = joints
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	model.mesh = mesh
	if recent_meshes.size()>=24: recent_meshes.erase(recent_meshes.keys()[0])
	recent_meshes[key] = mesh
	vertices.clear()
	normals.clear()
	colors.clear()
	surface_uv.clear()
	detail_uv.clear()
	joints.clear()
	weights.clear()
	triangles.clear()

func _point(p: Vector3,n: Vector3,c: Color) -> void:
	if fine:
		if bone==3 or bone==10: p.y-=0.421
		elif bone==6 or bone==13: p.y-=0.289
	vertices.push_back(p)
	normals.push_back(n.normalized())
	colors.push_back(c)
	surface_uv.push_back(Vector2(0.98,0.95))
	detail_uv.push_back(Vector2(gloss,0.0))
	joints.append_array(PackedInt32Array([bone,0,0,0]))
	weights.append_array(PackedFloat32Array([1,0,0,0]))

# Assign the continuous cloth and skin rings to both neighbours in the
# flex zone. This runs once per cached mesh and adds no extra draw calls.
func _bend(start: int, upper: int, width: float) -> void:
	for i in range(start,vertices.size()):
		var strength := smoothstep(-width,width,vertices[i].y)
		if strength>0.0:
			joints[4*i+1]=upper
			weights[4*i+1]=strength
			weights[4*i]=1.0-strength

func _quad(a: int,b: int,c: int,d: int) -> void:
	triangles.append_array(PackedInt32Array([a,b,c,a,c,d]))

# Horizontal sections in local joint space, ordered from bottom to top.
func _loft(origin: Vector3, rings: Array, col: Color, seg:=10, basis:=Basis.IDENTITY) -> void:
	if not fine: seg = mini(seg,6)
	var base := vertices.size()
	for j in rings.size():
		var ring = rings[j]
		var last = rings[maxi(0,j-1)]
		var next = rings[mini(j+1,rings.size()-1)]
		var rise: float = next[0]-last[0]
		var tone := col*(float(ring[3]) if ring.size()>=4 else 1.0)
		tone.a = 1.0
		var displace: float = ring[4] if ring.size()>=5 else 0.0
		for k in seg:
			var a := TAU*k/seg
			var x := sin(a)
			var z := cos(a)
			var taper: float = -(x*x*(next[1]-last[1])+z*z*(next[2]-last[2]))/maxf(0.0001,rise)
			var point := Vector3(x*ring[1],ring[0],z*ring[2]+displace)
			var squash := clampf(ring[2]/maxf(0.0001,ring[1]),0.5,2.0)
			_point(origin+basis*point,basis*Vector3(x*squash,taper,z),tone)
			if j:
				var here := base+j*seg+k
				var after := base+j*seg+(k+1)%seg
				_quad(here-seg,here,after,after-seg)

func _oval(p: Vector3,r: Vector3,c: Color,seg:=8) -> void:
	_loft(p,[[-r.y,0,0],[-r.y*0.66,r.x*0.75,r.z*0.75],[0,r.x,r.z],[r.y*0.66,r.x*0.75,r.z*0.75],[r.y,0,0]],c,seg)

func _box(p: Vector3,size: Vector3,c: Color,rot:=Basis.IDENTITY) -> void:
	for side in [X,-X,UP,-UP,F,-F]:
		var a: Vector3 = UP if absf(side.x)>0.5 else X
		var b: Vector3 = side.cross(a)
		var start := vertices.size()
		for q in [side-a-b,side-a+b,side+a+b,side+a-b]:
			_point(p+rot*(q*size*0.5),rot*side,c)
		_quad(start,start+1,start+2,start+3)

func _strip(a: Vector3,b: Vector3,w: float,c: Color) -> void:
	var d := b-a
	var x := d.cross(F).normalized()
	if x.length_squared()<0.1: x = d.cross(UP).normalized()
	_box((a+b)*0.5,Vector3(w,d.length()+w*0.5,w),c,Basis(x,d.normalized(),x.cross(d).normalized()))

func _pants() -> Color:
	if role == "umpire": return INK
	if club in [1,4,6]: return accent
	if club in [7,8]: return Color("102b52")
	return primary.darkened(0.11)

func _shirt(number: int) -> void:
	var pants := _pants()
	gloss = 0.01
	_loft(Vector3.ZERO,[[-0.122,0.019,0.046,0.52],[-0.107,0.095,0.089,0.65,0.013],[-0.091,0.135,0.109,0.74,0.014],[-0.069,0.161,0.121,0.82,0.014],[-0.054,0.168,0.122,0.85,0.014],[-0.032,0.173,0.123,0.78,0.012],[0.011,0.177,0.119,0.79],[0.073,0.16,0.092,0.65]],pants,14)
	if not fine and role=="umpire":
		_loft(Vector3.ZERO,[[-0.019,0.175,0.13],[0.043,0.184,0.128],[0.185,0.162,0.125],[0.38,0.215,0.14],[0.466,0.244,0.127],[0.536,0.08,0.082]],primary)
	else:
		_tunic()
	gloss = 0.15
	_loft(Vector3.ZERO,[[0.466,0.067,0.067,0.52],[0.512,0.074,0.084,0.70],[0.585,0.068,0.072,0.68],[0.644,0.066,0.069,0.48]],face,12)
	_loft(Vector3.ZERO,[[0.495,0.117,0.105,0.6],[0.518,0.108,0.106,1.0],[0.55,0.093,0.092,0.84],[0.559,0.078,0.073,0.43],[0.54,0.064,0.059,0.35]],accent,18)
	if fine:
		_loft(Vector3.ZERO,[[0.511,0.115,0.108],[0.519,0.112,0.107]],print_color,18)

func _tunic() -> void:
	# Fitted waist, gathered fabric over the hips and broad deltoids.
	var sections := [
		[-0.064,0.169,0.111,0.55], [-0.052,0.193,0.148,0.81],
		[-0.024,0.195,0.148,0.93], [-0.011,0.189,0.145,0.79],
		[0.022,0.194,0.148,0.95], [0.042,0.186,0.133,0.90],
		[0.078,0.182,0.128,0.79], [0.137,0.164,0.116,0.94],
		[0.17,0.170,0.124,0.97],[0.203,0.174,0.123,0.94],
		[0.284,0.191,0.133,0.97],[0.366,0.209,0.139,1.0],
		[0.425,0.222,0.139,0.98],[0.463,0.244,0.13,0.99],
		[0.49,0.234,0.119,0.96],[0.514,0.197,0.109,0.93],
		[0.534,0.15,0.088,0.88],[0.541,0.066,0.059,0.60]
	]
	if not fine: sections = [sections[0],sections[2],sections[7],sections[11],sections[13],sections[17]]
	var count := 32 if fine else 10
	var offset := Vector2((club%2)*1024,floori(club/2.0)*340)
	for j in sections.size():
		var ring = sections[j]
		var y: float = ring[0]
		for k in count+1:
			var u:=float(k)/count
			var a := TAU*(u-0.25)
			var width := sin(a)
			var depth := cos(a)
			var cinch := 1.0-smoothstep(0.06,0.26,y)
			var crease := sin(5*a+19*y)*0.007+sin(13*a-26*y)*0.003
			var lift := sin(a*3+0.2)*0.011+0.009*cos(6*a+18*y)
			var gather := cos(8*a-21*y)*0.0025+sin(13*a+31*y)*0.0018
			var p := Vector3((ring[1]+cinch*crease)*width,y+lift*cinch,(ring[2]+cinch*crease+gather)*depth)
			p.z+=0.006*cinch
			var normal := Vector3(width*0.81,0.0,depth)
			normal.y = smoothstep(0.42,0.539,y)*1.65+cinch*sin(y*86+width*1.46)*0.31
			normal.x += (0.045+0.062*cinch)*sin(13*a-10*y)
			normal.z += sin(6*a-33*y)*0.065
			var ao: float = ring[3]*(1.0-0.30*pow(absf(width),5.0)*smoothstep(0.18,0.39,y))
			ao*=0.974+6.1*gather
			ao *= 1.0-0.25*smoothstep(0.412,0.51,y)*pow(maxf(0.0,-depth),3)
			_point(p,normal,Color(ao,ao,ao))
			surface_uv[-1] = (offset+Vector2(2.5+1019*u,clampf(316.8-574*y,3,337)))/2048
			detail_uv[-1] = Vector2(0.5+(u-0.25)*3.51,(0.392-y)/0.282)
			if j>0 and k>0:
				var id := vertices.size()-1
				_quad(id-count-2,id-1,id,id-count-1)

func _head() -> void:
	gloss = 0.075
	# The eyes are slightly recessed into the cheek and brow line.
	var jaw := 0.003*(shirt_number%4)
	var skin := face.lightened(0.06)
	var hair := Color("251815") if shirt_number%6 else Color("4b3022")
	var beard := shirt_number%4 != 2
	var cap := primary if role!="umpire" else ICE
	if club in [1,4,6] and role!="umpire": cap = accent
	if not fine:
		_loft(Vector3.ZERO,[[-0.121,0.046,0.066,0.48,-0.017],[-0.071,0.078,0.102,0.94],[0.031,0.093,0.108,0.78],[0.079,0.073,0.074,0.72]],skin)
	else:
		# Recess the orbital ridges and temples, widen the cheekbones
		# and taper stubble into the skin along the lower jaw.
		var start := vertices.size()
		_loft(Vector3.ZERO,[[-0.132,0.022,0.039,0.52,-0.058],[-0.124,0.042+jaw,0.061,0.8,-0.044],
			[-0.112,0.051+jaw,0.072,0.86,-0.035],[-0.104,0.059+jaw,0.08,0.85,-0.025],
			[-0.093,0.063+jaw,0.088,0.84,-0.021],[-0.08,0.069+jaw,0.095,0.89,-0.013],
			[-0.07,0.073+jaw,0.102,0.91,-0.005],[-0.061,0.076,0.105,0.97,-0.002],
			[-0.049,0.083,0.106,0.99,-0.002],[-0.04,0.087,0.107,0.98],
			[-0.032,0.087,0.107,0.86],[-0.025,0.087,0.105,0.82],[-0.019,0.087,0.106,0.77],
			[-0.012,0.087,0.111,0.79],[-0.005,0.088,0.112,0.73],
			[0.013,0.089,0.112,0.66],[0.034,0.091,0.109,0.58],[0.094,0.081,0.08,0.39]],skin,28)
		for j in range(start,vertices.size()):
			var q := vertices[j]
			if q.z > -0.016: continue
			var cheek := exp(-pow((absf(q.x)-0.047)/0.028,2)-pow((q.y+0.048)/0.017,2))
			var socket := exp(-pow((absf(q.x)-0.034)/0.024,2)-pow((q.y+0.024)/0.009,2))
			var line := smoothstep(0.098,0.126,-q.y+absf(q.x)*0.56)
			vertices[j].z += 0.0042*socket-0.004*cheek
			colors[j] = colors[j].darkened(0.31*socket).lerp(hair,line*(0.95 if beard else 0.36))
		_loft(Vector3(0,-0.044,-0.105),[[-0.023,0,0,0.41],[-0.019,0.009,0.013,0.61],
			[-0.013,0.017,0.021,0.84],[-0.008,0.014,0.026,1.0],[-0.004,0.011,0.025,1],
			[0.008,0.009,0.018,0.91],[0.024,0.008,0.011,0.91],[0.038,0.009,0.009,0.78]],skin,12)
		_loft(Vector3(0,0,0.041),[[-0.101,0.055,0.035,0.39],[-0.082,0.081,0.058,0.64],[-0.041,0.088,0.074,0.87],[0.038,0.097,0.074,0.81]],hair,14)
		_oval(Vector3(0,-0.087,-0.107),Vector3(0.024,0.006,0.005),Color("88432c"))
		_oval(Vector3(0,-0.086,-0.111),Vector3(0.021,0.0015,0.002),Color("491d19"))
		if beard:
			_loft(Vector3.ZERO,[[-0.141,0.019,0.031,0.45,-0.058],[-0.136,0.036,0.052,0.69,-0.052],
				[-0.122,0.052,0.073,0.83,-0.039],[-0.111,0.063+jaw,0.091,0.96,-0.017],
				[-0.098,0.066+jaw,0.094,0.92,-0.009],[-0.085,0.062+jaw,0.084,0.78]],hair,16)
		for sign_x in [-1,1]:
			var k := float(sign_x)
			_oval(Vector3(0.087*k,-0.042,0.001),Vector3(0.014,0.028,0.019),face.darkened(0.13))
			_oval(Vector3(0.012*k,-0.058,-0.112),Vector3(0.008,0.006,0.009),skin.darkened(0.034))
			_oval(Vector3(0.012*k,-0.062,-0.118),Vector3(0.005,0.002,0.003),face.darkened(0.55))
			# Almond shaped eyelid, dark lash, iris and catch light.
			var eye := Vector3(0.034*k,-0.026,-0.0966)
			var stretch := Basis(UP,-0.42*k)
			var right := stretch*X*k
			var gaze := stretch*F
			_loft(eye,[[-0.005,0.005,0.002],[-0.003,0.014,0.004],
				[0,0.016,0.005,0.9],[0.003,0.012,0.004,0.82],[0.005,0.005,0.001,0.72]],Color("e8d8bd"),10,stretch)
			_loft(eye+gaze*0.0045,[[-0.004,0.003,0.001],[0,0.005,0.0015],[0.004,0.004,0.001]],Color("311e18"),9,stretch)
			_oval(eye+gaze*0.006+Vector3(-0.0018,0.001,0),Vector3(0.001,0.001,0.0009),ICE,5)
			var lash := eye+gaze*0.0045+UP*0.004
			_strip(lash-right*0.014-UP*0.002,lash,0.0027,hair)
			_strip(lash,lash+right*0.015-UP*0.0015,0.0028,hair)
			var brow := eye+UP*0.013+gaze*0.006
			_strip(brow-right*0.017-UP*0.001,brow,0.0065,hair)
			_strip(brow,brow+right*0.011+UP*0.001,0.0069,hair)
			_strip(brow+right*0.011+UP*0.001,brow+right*0.021-UP*0.003-gaze*0.003,0.0045,hair)
			if beard:
				_strip(Vector3(0.003*k,-0.078,-0.11),Vector3(0.02*k,-0.08,-0.108),0.009,hair)
				_strip(Vector3(0.02*k,-0.08,-0.108),Vector3(0.03*k,-0.09,-0.102),0.007,hair)
				_strip(Vector3(0.085*k,-0.035,-0.019),Vector3(0.067*k,-0.098,-0.046),0.013,hair)
	if armor:
		_helmet(cap)
	else:
		_loft(Vector3.ZERO,[[0.005,0.098,0.115,0.62],[0.019,0.101,0.122,0.98],[0.093,0.092,0.105],[0.125,0.043,0.059],[0.133,0,0]],cap,12)
		_oval(Vector3(0,0.008,-0.096),Vector3(0.104,0.009,0.109),cap,12)
		if role=="umpire":
			_oval(Vector3(0,0.013,0),Vector3(0.194,0.018,0.195),ICE,12)
			_loft(Vector3.ZERO,[[0.027,0.109,0.126],[0.043,0.107,0.125]],INK)
		elif fine:
			_oval(Vector3(0,0.057,-0.115),Vector3(0.017,0.018,0.004),print_color)


func _helmet(cap: Color) -> void:
	var shell := cap.darkened(0.077)
	var trim := cap.lerp(INK,0.54)
	var metal := Color("34425b")
	gloss=0.11
	# Nape guard and foam lining are set behind the exposed jaw.
	_loft(Vector3(0,0,0.042),[[-0.091,0.073,0.067,0.51],[-0.081,0.088,0.077,0.84],
		[-0.061,0.099,0.085,0.87],[-0.021,0.102,0.089,0.72],[0.003,0.099,0.082,0.51]],INK,18)
	gloss=0.52
	_loft(Vector3(0,0,0.04),[[-0.069,0.091,0.078,0.57],[-0.062,0.105,0.089,0.8],
		[-0.032,0.111,0.094,0.94],[-0.004,0.111,0.097,0.96],[0.021,0.103,0.091,0.84]],shell,24)
	gloss = 0.73
	_loft(Vector3.ZERO,[[0.001,0.105,0.126,0.63],[0.008,0.113,0.134,0.79],[0.019,0.115,0.138,0.96],
		[0.041,0.115,0.138],[0.063,0.111,0.134],[0.081,0.106,0.126],[0.099,0.097,0.113],
		[0.113,0.087,0.102],[0.125,0.075,0.088],[0.136,0.06,0.069],[0.143,0.043,0.05],
		[0.148,0.026,0.028],[0.15,0,0]],shell,32)
	gloss=0.24
	_loft(Vector3.ZERO,[[-0.001,0.111,0.134,0.71],[0.004,0.114,0.137],[0.009,0.115,0.137,0.91]],trim,28)
	_loft(Vector3.ZERO,[[-0.003,0.107,0.131],[0.002,0.113,0.136]],INK,28)
	# Curve the peak around the brow and drop the sides over the temples.
	for layer in 2:
		var col := shell if layer==1 else metal
		var first := vertices.size()
		for i in 19:
			var t := (i-9)/9.0
			var y := 0.014+0.006*layer-0.014*t*t
			var normal := Vector3(0.27*t,1,0.044).normalized()
			var inner := Vector3(0.107*t,y,-0.124+0.071*t*t)
			var outer := inner+Vector3(0.003*t,0.002,-0.067+0.047*t*t+0.019*pow(t,6))
			_point(inner,normal,col.darkened(0.15))
			_point(outer,normal,col)
			_point(outer-UP*0.006,Vector3(t,0.12,-1),col.darkened(0.12))
			_point(inner-UP*0.006,-normal,metal)
			if i>0:
				var a := first+(i-1)*4
				for k in 3:_quad(a+k,a+4+k,a+5+k,a+1+k)
	# Raised forehead shield, rear ventilation and ear protection.
	_loft(Vector3(0,0.065,-0.133),[[-0.025,0.003,0.002,0.71,-0.006],[-0.018,0.015,0.004,0.85,-0.005],
		[-0.009,0.021,0.005,1,-0.003],[0.014,0.021,0.005,1,0.004],[0.02,0.003,0.004,0.94,0.006]],print_color,12)
	_oval(Vector3(0,0.064,-0.136),Vector3(0.016,0.019,0.006),accent,12)
	for k in [-1,1]:
		var s := float(k)
		_strip(Vector3(s*0.008,0.055,-0.143),Vector3(-s*0.008,0.072,-0.143),0.004,print_color)
		for x in [0.016,0.041]:
			_loft(Vector3(s*x,0.065,0.134-5.5*x*x),[[-0.013,0.002,0.002,1,0.0025],
				[-0.01,0.004,0.003,0.64,0.0023],[0.01,0.004,0.003,0.64,-0.003],
				[0.013,0.001,0.002,1,-0.004]],INK,6)
		_oval(Vector3(s*0.104,0.08,0.007),Vector3(0.003,0.008,0.021),trim,8)
		_oval(Vector3(s*0.064,0.116,-0.051),Vector3(0.009,0.005,0.019),INK,8)
		_strip(Vector3(s*0.018,-0.035,0.134),Vector3(s*0.079,-0.026,0.108),0.014,trim)
		_loft(Vector3(s*0.102,-0.025,-0.005),[[-0.068,0.004,0.013,0.59,-0.016],[-0.061,0.012,0.031,0.76,-0.01],
			[-0.043,0.015,0.046,0.93,-0.004],[-0.02,0.018,0.05,1], [0.014,0.018,0.051],
			[0.034,0.015,0.046,0.95],[0.048,0.012,0.038,0.84],[0.055,0,0,0.68]],shell,14)
		_oval(Vector3(s*0.118,-0.024,0.003),Vector3(0.004,0.02,0.02),trim,12)
		_oval(Vector3(s*0.121,-0.024,0.003),Vector3(0.003,0.014,0.013),INK,12)
		for j in 3:
			_strip(Vector3(s*0.124,-0.024+j*0.007,-0.005),Vector3(s*0.124,-0.037+j*0.007,0.01),0.0025,trim)
		_strip(Vector3(s*0.108,-0.061,0.014),Vector3(s*0.043,-0.122,-0.074),0.012,INK)
		for y in [-0.009,-0.042]:
			_oval(Vector3(s*0.12,y,-0.032),Vector3(0.005,0.006,0.006),SILVER,6)
		for h in 3:
			var y := -0.053-h*0.039
			var width := 0.0054 if h==0 else 0.0047
			var points := [Vector3(s*0.117,-0.006-h*0.023,-0.03),Vector3(s*0.115,y,-0.085),
				Vector3(s*0.097,y,-0.122),Vector3(s*0.066,y,-0.15),Vector3(s*0.035,y,-0.16),Vector3(0,y,-0.163)]
			for j in 5:_strip(points[j],points[j+1],width,metal)
		_strip(Vector3(s*0.066,-0.052,-0.149),Vector3(s*0.066,-0.131,-0.149),0.005,metal)
		_strip(Vector3(s*0.114,-0.045,-0.085),Vector3(s*0.115,-0.133,-0.085),0.005,metal)
	_oval(Vector3(0,-0.036,0.132),Vector3(0.022,0.014,0.008),INK,12)
	_box(Vector3(0,0.03,0.139),Vector3(0.056,0.011,0.002),trim)
	for s in [-2,-1,0,1,2]:
		_strip(Vector3(s*0.009-0.003,0.026,0.142),Vector3(s*0.009+0.003,0.034,0.142),0.003,print_color)

func _limbs(n: int) -> void:
	var trouser := _pants()
	var piping := accent if trouser!=accent else primary
	var side := -1 if n==2 else 1
	bone=n
	gloss = 0.024
	if not fine:
		_loft(Vector3.ZERO,[[-0.065,0.012,0.02,0.72],[0.014,0.074,0.079,0.83],[0.23,0.093,0.102,1],[0.38,0.103,0.109,0.82],[0.46,0.037,0.059,0.56]],trouser)
		bone+=1
		_loft(Vector3.ZERO,[[-0.024,0.045,0.053,0.6],[0.05,0.065,0.063],[0.254,0.073,0.076],[0.399,0.07,0.07,0.84],[0.462,0.034,0.043,0.63]],trouser)
	else:
		var leg_start := vertices.size()
		bone+=1
		_loft(Vector3.ZERO,[[-0.023,0.051,0.054,0.62],[0.017,0.063,0.065,0.94],
			[0.042,0.06,0.062,0.76],[0.074,0.059,0.057,0.94],[0.13,0.062,0.064,0.87],
			[0.226,0.073,0.076,1,0.007],[0.283,0.069,0.076,0.96,0.01],[0.335,0.068,0.069,0.89],
			[0.372,0.069,0.072,0.93],[0.399,0.071,0.076,0.96,-0.004],
			[0.421,0.072,0.079,0.91,-0.005],[0.435,0.073,0.078,0.89,-0.004],
			[0.458,0.074,0.079,0.86],[0.482,0.076,0.082,0.99],[0.495,0.074,0.079,0.79],
			[0.519,0.077,0.084,0.97],[0.599,0.085,0.098,0.98,-0.004],[0.677,0.092,0.107,0.95,-0.004],
			[0.714,0.093,0.108,0.91,0.002],[0.735,0.094,0.109,0.84,0.003],[0.756,0.096,0.108,0.9,0.006],
			[0.803,0.088,0.104,0.84,0.003],[0.837,0.082,0.083,0.79],[0.866,0.07,0.068,0.74],[0.881,0.048,0.045,0.71],[0.89,0,0,0.62]],trouser,14)
		for j in range(leg_start,vertices.size()):
			var p := vertices[j]
			var thread := 3*p.x-31*p.y-18*p.z
			var fold := sin(thread*4.8)*cos(20*p.y-27*p.z)*smoothstep(0.21,0.39,p.y)
			normals[j]=(normals[j]+UP*0.11*fold).normalized()
			colors[j]=colors[j].darkened(0.035+fold*0.064)
		_bend(leg_start,n,0.078)
		# Trouser piping on the outer thigh, following its taper.
		bone=n
		for offset in [0.0,0.019]:
			var strip_color: Color = piping if offset==0 else print_color
			var width := 0.013 if offset==0 else 0.005
			_strip(Vector3(0.075*side,0.063,offset),Vector3(0.084*side,0.184,offset),width,strip_color)
			_strip(Vector3(0.084*side,0.184,offset),Vector3(0.096*side,0.353,offset),width,strip_color)
		_oval(Vector3(0.071*side,0.258,-0.066),Vector3(0.013,0.028,0.023),piping,8)
		bone+=1
		if armor:
			_guard(trouser,piping)
		else:
			_strip(Vector3(0.062*side,0.028,0),Vector3(0.075*side,0.256,0),0.012,piping)
			_strip(Vector3(0.075*side,0.256,0),Vector3(0.069*side,0.396,0),0.012,piping)
	bone+=1
	_boot(piping)
	bone+=1
	_sleeve(side)
	bone+=1
	_forearm(side)
	bone+=1
	_hand(side)

func _guard(base: Color, piping: Color) -> void:
	gloss = 0.13
	var shell := base.lightened(0.055)
	var seam := base.darkened(0.44)
	# Bowed vertical foam rolls, articulated knee cup, contrast welt.
	_loft(Vector3.ZERO,[[-0.001,0.049,0.027,0.55,-0.07],[0.018,0.076,0.056,0.84,-0.064],[0.064,0.081,0.055,0.93,-0.064],
		[0.229,0.091,0.054,1.0,-0.067],[0.359,0.092,0.063,0.97,-0.065],[0.426,0.09,0.045,0.64,-0.052]],seam,14)
	for k in range(-3,4):
		var inset := k*k*0.0043
		var f := Vector3(0,0,inset-0.116)
		_loft(f,[[0.022,0.0001,0.001,0.5],[0.031,0.01,0.014,0.81],[0.044,0.011,0.019,0.93],
			[0.192,0.012,0.018,1,-0.006],[0.34,0.012,0.02,0.96,-0.008],[0.363,0.011,0.012,0.73,-0.005],
			[0.37,0.001,0,0.62]],shell,7)
		for j in range(vertices.size()-49,vertices.size()):
			vertices[j].x += k*(0.021+(vertices[j].y+0.421)*0.01)
	_loft(Vector3.ZERO,[[0.342,0.076,0.043,0.58,-0.085],[0.362,0.094,0.073,0.88,-0.076],
		[0.395,0.091,0.066,0.96,-0.078],[0.401,0.086,0.061,0.67,-0.078],[0.417,0.089,0.067,0.99,-0.073],
		[0.439,0.086,0.065,0.91,-0.074],[0.448,0.082,0.059,0.69,-0.072],[0.461,0.085,0.061,0.95,-0.071],
		[0.505,0.079,0.059,1,-0.063],[0.541,0.069,0.04,0.91,-0.054],[0.56,0.052,0.012,0.63,-0.049],[0.561,0,0,0.5,-0.043]],shell,16)
	for y in [0.097,0.268,0.383]:
		_loft(Vector3.ZERO,[[y-0.009,0.082,0.091,0.52],[y,0.085,0.095,1],[y+0.028,0.085,0.095,0.93],[y+0.036,0.078,0.087,0.56]],piping,12)
		_loft(Vector3.ZERO,[[y+0.008,0.086,0.096],[y+0.012,0.086,0.096]],print_color,12)
		_box(Vector3(0.055, y+0.014,0.068),Vector3(0.04,0.035,0.011),INK,Basis(UP,0.75))
	_loft(Vector3.ZERO,[[0.016,0.079,0.067,0.83,-0.064],[0.035,0.08,0.072,0.97,-0.064]],piping,14)
	_box(Vector3(0,0.372,-0.15),Vector3(0.083,0.023,0.009),piping)
	_strip(Vector3(-0.025,0.365,-0.155),Vector3(0.024,0.382,-0.155),0.005,print_color)

func _boot(piping: Color) -> void:
	gloss = 0.152
	if not fine:
		_oval(Vector3(0,-0.026,-0.055),Vector3(0.064,0.06,0.144),ICE)
		return
	_loft(Vector3.ZERO,[[-0.081,0.055,0.129,0.61,-0.06],[-0.073,0.067,0.147,0.80,-0.062],[-0.055,0.068,0.148,1,-0.062],
		[-0.036,0.069,0.145,0.91,-0.062],[-0.002,0.066,0.122,0.92,-0.046],[0.037,0.064,0.084,0.86,-0.009],
		[0.046,0.062,0.064,0.68],[0.049,0,0,0.52]],ICE,16)
	_loft(Vector3.ZERO,[[-0.09,0.028,0.123,0.77,-0.064],[-0.085,0.063,0.14,0.85,-0.064],[-0.078,0.067,0.149,1,-0.063],
		[-0.071,0.068,0.147,0.96,-0.061]],INK,16)
	for s in [-1,1]:
		_strip(Vector3(0.064*s,-0.053,-0.072),Vector3(0.051*s,0.012,0.023),0.016,piping)
		_strip(Vector3(0.063*s,-0.053,-0.11),Vector3(0.066*s,-0.009,-0.056),0.012,INK)
		_strip(Vector3(0.055*s,-0.053,0.012),Vector3(0,-0.025,0.078),0.017,piping)
	_oval(Vector3(0,0.014,-0.105),Vector3(0.041,0.022,0.052),SILVER)
	for i in 4:
		_box(Vector3(0,0.041-0.004*i,-0.081-0.016*i),Vector3(0.048,0.007,0.008),ICE)

func _sleeve(side: int) -> void:
	gloss = 0.037
	if not fine:
		_loft(Vector3.ZERO,[[-0.039,0,0],[-0.012,0.049,0.044],[0.16,0.061,0.066]],face)
		_loft(Vector3.ZERO,[[0.059,0.073,0.074,0.73],[0.248,0.089,0.093],[0.312,0.068,0.081],[0.349,0,0]],primary)
		_loft(Vector3.ZERO,[[0.059,0.074,0.075],[0.083,0.077,0.078]],accent)
		return
	var start := vertices.size()
	_loft(Vector3.ZERO,[[0.067,0.064,0.07,0.67],[0.084,0.076,0.079,0.92],[0.114,0.077,0.083,0.93],
		[0.141,0.075,0.081,0.89],[0.172,0.08,0.086,0.89],[0.183,0.078,0.084,0.84],
		[0.196,0.084,0.089,0.91],[0.226,0.091,0.096,0.95],[0.263,0.093,0.098,0.98],
		[0.286,0.091,0.097,1],[0.309,0.086,0.092,1],[0.33,0.074,0.08,0.97],
		[0.344,0.057,0.067,0.93],[0.356,0.031,0.037,0.9],[0.359,0,0,0.83]],primary,16)
	# Continue the jersey yoke over the deltoid. Cloth creases travel
	# with the humerus and stay stable as the upper arm turns over.
	for j in range(start,vertices.size()):
		var p := vertices[j]
		var seam := p.y+absf(p.z)*0.52
		var amount := smoothstep(0.28,0.338,seam)
		var stripe := 1.0-smoothstep(0.004,0.011,absf(seam-0.249))
		var fold := sin(173*p.y+32*p.z)*sin(30*p.y)*0.046
		colors[j]=colors[j].lerp(accent,amount*0.084+0.155*stripe).darkened(fold)
		normals[j]=(normals[j]+UP*fold*1.7).normalized()
	_loft(Vector3.ZERO,[[0.061,0.064,0.064,0.64],[0.063,0.074,0.079,0.95],[0.097,0.079,0.084,0.96],[0.102,0.076,0.079,0.83]],accent,16)
	_loft(Vector3.ZERO,[[0.074,0.078,0.082],[0.082,0.078,0.083]],print_color,16)
	_loft(Vector3.ZERO,[[0.108,0.079,0.085],[0.115,0.079,0.086]],accent,16)
	# Embroidered shoulder patch with an angled white slash.
	_oval(Vector3(0.083*side,0.175,0),Vector3(0.008,0.038,0.045),INK,12)
	_strip(Vector3(0.091*side,0.165,-0.021),Vector3(0.091*side,0.19,0.021),0.012,ICE)
	_strip(Vector3(0.091*side,0.163,-0.002),Vector3(0.091*side,0.174,0.018),0.007,primary)

func _forearm(side: int) -> void:
	gloss = 0.086
	if not fine:
		_loft(Vector3.ZERO,[[-0.012,0.032,0.034],[0.19,0.054,0.056],[0.284,0.046,0.043],[0.31,0,0]],face)
		return
	var sleeve := role=="bat" and side==-1
	var start := vertices.size()
	_loft(Vector3.ZERO,[[-0.014,0.027,0.032,0.61],[0.031,0.034,0.036,0.75],[0.071,0.035,0.037,0.89],
		[0.12,0.043,0.042,0.97],[0.157,0.05,0.048,0.98],[0.192,0.054,0.053,1],
		[0.216,0.054,0.052,0.96],[0.241,0.051,0.05,0.93],[0.263,0.047,0.047,0.91],
		[0.279,0.046,0.048,0.96],[0.289,0.048,0.049,0.98],[0.303,0.052,0.049,0.97],
		[0.325,0.056,0.058,0.91],[0.346,0.061,0.064,0.79],[0.382,0.065,0.071,0.59],[0.425,0.061,0.07,0.51]],face,14)
	_bend(start,bone-1,0.067)
	if sleeve:
		_loft(Vector3.ZERO,[[0.041,0.04,0.041],[0.087,0.041,0.043],[0.151,0.055,0.053],[0.196,0.059,0.058],
			[0.228,0.057,0.055],[0.234,0.053,0.052,0.72]],INK,14)
		_loft(Vector3.ZERO,[[0.19,0.061,0.06],[0.207,0.061,0.06]],primary,14)
		_loft(Vector3.ZERO,[[0.212,0.059,0.059],[0.218,0.059,0.059]],ICE,14)
	var cuff := 0.037 if armor else 0.006
	var off := Vector3(0,cuff,0)
	_loft(off,[[-0.006,0.039,0.041,0.78],[0.006,0.048,0.049,0.86],[0.021,0.049,0.049],
		[0.057,0.046,0.046,0.93],[0.064,0.045,0.045,0.84],[0.066,0.037,0.038,0.63]],ICE if armor else accent,14)
	_loft(off,[[0.039,0.049,0.049],[0.055,0.048,0.048]],accent if armor else ICE,14)
	_loft(off,[[0.03,0.049,0.049],[0.034,0.049,0.049]],INK,14)

func _cushion(a: Vector3,b: Vector3,r: float,thickness: float,tone: Color) -> void:
	var center := (a+b)*0.5
	var half := 0.5*a.distance_to(b)
	var axis := _frame(b-a,UP)
	_loft(center,[[-half-r*0.63,0,0,0.68],[-half-r*0.35,r*0.88,thickness*0.87,0.91],
		[0.0,r,thickness,1.0],[half+r*0.35,r*0.88,thickness*0.87,0.92],
		[half+r*0.63,0,0,0.7]],tone,8,axis)

func _hand(side: int) -> void:
	gloss=0.083
	if not fine:
		_oval(Vector3.ZERO,Vector3(0.039,0.066,0.044),face)
		return
	if not armor:
		# Palm rolls towards the seam. Give each finger two joints and
		# stagger the fingertips along the turning axis of the ball.
		_loft(Vector3.ZERO,[[-0.048,0.023,0.020,0.58],[-0.03,0.032,0.026,0.83],
			[-0.007,0.042,0.024],[0.021,0.041,0.021],[0.03,0.028,0.013,0.86]],face,12)
		for i in 4:
			var x := (i-1.5)*0.019*side
			var l := 1.0-0.23*pow((i-1.0)*0.5,2)
			var r := 0.0108 if i!=3 else 0.0093
			var a := Vector3(x,0.016,0)
			var b := Vector3(1.12*x,0.052*l,-0.003)
			var c := Vector3(1.03*x,0.079*l,-0.018)
			var d := Vector3(x,0.091*l,-0.034)
			_cushion(a,b,r,r,face)
			_cushion(b,c,r*0.9,r*0.9,face)
			_cushion(c,d,r*0.83,r*0.79,face)
		_cushion(Vector3(-0.024*side,-0.018,-0.009),Vector3(-0.048*side,0.004,-0.032),0.015,0.018,face)
		_cushion(Vector3(-0.048*side,0.004,-0.032),Vector3(-0.037*side,0.028,-0.056),0.012,0.013,face)
		return
	var sz := 1.21 if role=="keep" else 1.0
	var leather := Color("d9e3ec")
	var joint := Color("617598")
	_loft(Vector3.ZERO,[[-0.059*sz,0.032*sz,0.032*sz,0.58],[-0.054*sz,0.045*sz,0.045*sz,0.84],
		[-0.018*sz,0.047*sz,0.044*sz,1],[0.027*sz,0.046*sz,0.044*sz,0.88],
		[0.051*sz,0.044*sz,0.043*sz],[0.059*sz,0.034*sz,0.032*sz,0.71]],leather,14)
	# Both gloves curl around the same local +Y handle. The heel overlaps
	# the wrist cuff while each foam roll follows the bent finger below.
	var s := float(side)
	var palm := Vector3(-0.021*s,0.0,0.038)*sz
	_oval(palm,Vector3(0.035,0.055,0.022)*sz,leather,12)
	for j in 4:
		var y := (j-1.5)*0.0265
		var size := (1.0-absf(y)*1.8)*sz
		var a := Vector3(0.005*s,y,0.044)*sz
		var b := Vector3(0.041*s,y,0.033)*sz
		var c := Vector3(0.049*s,y,-0.007)*sz
		var d := Vector3(0.031*s,y,-0.035)*sz
		var e := Vector3(-0.013*s,y,-0.039)*sz
		_cushion(a,b,0.017*size,0.014*size,ICE)
		_cushion(b,c,0.017*size,0.014*size,leather)
		_cushion(c,d,0.016*size,0.014*size,ICE)
		_cushion(d,e,0.013*size,0.013*size,leather)
		_strip(b+Vector3(0.012*s,0.004,0.006)*sz,b+Vector3(0.012*s,-0.008,0.006)*sz,0.004*sz,joint)
		_strip(c+Vector3(0.014*s,0.0,-0.004)*sz,c+Vector3(0.009*s,0.002,-0.015)*sz,0.008*sz,accent)
	# Split thumb guard and wrist identification panel.
	var pad := Vector3(-0.034*s,0.008*s,-0.011)*sz
	_cushion(pad+Vector3(-0.004*s,-0.032*s,0.038)*sz,pad+Vector3(-0.016*s,0,-0.007)*sz,0.021*sz,0.02*sz,ICE)
	_cushion(pad+Vector3(-0.016*s,0,-0.007)*sz,pad+Vector3(0.011*s,0.02*s,-0.039)*sz,0.018*sz,0.017*sz,leather)
	_oval(Vector3(-0.018*s,0,0.052)*sz,Vector3(0.025,0.04,0.009)*sz,INK,10)
	_oval(Vector3(-0.018*s,0,0.055)*sz,Vector3(0.021,0.032,0.008)*sz,accent,10)
	_strip(Vector3(-0.026*s,-0.014,0.063)*sz,Vector3(-0.012*s,0.015,0.063)*sz,0.008*sz,ICE)

func _bat() -> void:
	# Willow with a flat face, proud rear spine and rounded toe.
	gloss = 0.15
	var section := [Vector2(-0.95,-1),Vector2(-1,-0.67),Vector2(-1,0.42),Vector2(-0.75,0.74),Vector2(0,1.49),Vector2(0.75,0.74),Vector2(1,0.42),Vector2(1,-0.67),Vector2(0.95,-1)]
	var profile := [[-0.745,0.024,0.006,0.53],[-0.734,0.05,0.013,0.72],[-0.726,0.056,0.016,0.92],[-0.62,0.056,0.02,1.0],[-0.466,0.056,0.024,0.99],[-0.253,0.056,0.021,1.0],[-0.198,0.056,0.017,0.95],[-0.184,0.053,0.016,0.89],[-0.173,0.039,0.014,0.91],[-0.148,0.017,0.013,0.72]]
	for j in profile.size():
		var ring = profile[j]
		for i in section.size():
			var p: Vector2 = section[i]
			var next: Vector2 = section[(i+1)%section.size()]
			var tangent := next-p
			var normal := Vector3(-tangent.y*ring[2],0,tangent.x*ring[1]).normalized()
			var tone := Color("f3d09a").lerp(Color("cab07b"),absf(normal.x)*0.34)
			if j<2: tone = INK
			tone = tone.darkened(1.0-ring[3])
			for a in [p,next]:
				_point(Vector3(a.x*ring[1],ring[0],a.y*ring[2]),normal,tone)
				detail_uv[-1] = Vector2(0.149,a.x+0.019*sin(54*a.x+ring[0]*11))
			if j:
				var id := vertices.size()-1
				_quad(id-19,id-1,id,id-18)
	# Seal the toe where the willow meets the protective cap.
	_box(Vector3(0,-0.744,0),Vector3(0.047,0.003,0.012),INK)
	_loft(Vector3.ZERO,[[-0.193,0.02,0.017,0.89],[-0.127,0.018,0.018,0.86],[0.122,0.018,0.018,0.83],[0.164,0.021,0.021,0.98],[0.173,0.02,0.02],[0.176,0,0]],INK,12)
	for i in range(-5,6):
		var y := 0.026*i
		_loft(Vector3.ZERO,[[y,0.019,0.019],[y+0.007,0.019,0.019]],Color("526079"),10)
	_loft(Vector3.ZERO,[[0.147,0.021,0.021],[0.161,0.022,0.022]],Color("ef4c24"))
	for s in [-1,1]:
		var z := 0.032 if s>0 else -0.022
		_box(Vector3(0,-0.257,z),Vector3(0.105,0.142,0.004),INK)
		_box(Vector3(0,-0.331,z),Vector3(0.105,0.034,0.004),Color("fc4f27"),Basis(F,0.21))
		_strip(Vector3(-0.041*s,-0.209,z+s*0.006),Vector3(0.016*s,-0.294,z+s*0.006),0.014,ICE)
		_strip(Vector3(-0.041*s,-0.294,z+s*0.006),Vector3(0.017*s,-0.209,z+s*0.006),0.016,ICE)
		_box(Vector3(0.036*s,-0.252,z+s*0.006),Vector3(0.013,0.088,0.004),Color("fc4f27"))

func _joint(n: int, origin: Vector3, basis: Basis, stretch:=1.0) -> void:
	# Reflect the animation, keeping labels readable and normals outward.
	if left_handed and role=="bat":
		origin.x = -origin.x
		basis = Basis.FLIP_X*basis*Basis.FLIP_X
	rig.set_bone_pose_position(n,origin)
	rig.set_bone_pose_rotation(n,basis.get_rotation_quaternion())
	rig.set_bone_pose_scale(n,Vector3(1,stretch,1))

func _frame(up: Vector3, face_dir: Vector3) -> Basis:
	var y := up.normalized()
	var x := face_dir.cross(y)
	if x.length_squared()<0.0001: x = X.cross(y)
	x = x.normalized()
	return Basis(x,y,x.cross(y))

# Two-link IK with an explicit pole vector, allowing slightly elastic cloth
# around the shoulders and knees when a stride reaches full extension.
func _chain(n: int, a: Vector3, b: Vector3, pole: Vector3, forward: Vector3, length: float) -> void:
	var d := b-a
	var half := d.length()*0.5
	var bend := sqrt(maxf(0.0001,length*length-half*half))
	var axis := d.normalized()
	var middle := (a+b)*0.5+(pole-axis*axis.dot(pole)).normalized()*bend
	var stretch := maxf(1,half/length)
	_joint(n,middle,_frame(a-middle,forward),stretch)
	_joint(n+1,b,_frame(middle-b,forward),stretch)

func _smooth(t: float) -> float:
	return smoothstep(0,1,t)

const BATTING=preload("res://scripts/batting.gd")
var contact_depth:=.55
var spin_action:=false
var step_progress:=1.0
var step_distance:=0.0
var guard_rhythm:=0.0

func pose(action: String, phase: float, direction: float=0.0, shot_weight:=1.0,
		run_weight:=0.0, gait:=0.0) -> void:
	var t := clampf(phase,0,1.5 if action in ["swing","defend","loft"] else 1.0)
	var wave := sin(t*TAU)
	var breath := 0.0 if action!="idle" else (0.5-0.5*cos(t*TAU))
	var root := Vector3(0,0.914+0.006*wave,0)
	var yaw := 0.0
	var lean := 0.09
	var roll := 0.0
	var look := 0.0
	var nod := -0.02
	var stance := 0.174
	var feet := [Vector3(-stance,0.091,0),Vector3(stance,0.091,0)]
	var arms: Array[Vector3] = []
	var grip := Vector3.ZERO
	var bat_axis := UP
	var bat_front := F
	var run := action=="run"
	var bat_pose := role=="bat" and action in ["idle","swing","loft","defend"]
	var partner := action=="partner"
	var feet_turn := Vector2.ZERO
	var moving := action in ["run","dive","bowl"]
	var peak := sin(t*PI)
	var attack := 0.0
	var strike_point := Vector3.ZERO
	var transfer := Quaternion.IDENTITY
	var lead_hand := Vector3.ZERO
	var ball_in_reach := 0.0
	if run:
		# The running cycle below also drives the transition out of a shot.
		run_weight=1.0
		gait=t
	elif action=="dive":
		var dive := _smooth(t/0.62)
		var slide := _smooth((t-0.5)*2)
		root = Vector3(0,0.88-0.527*dive-0.198*slide,0)
		lean = 0.5+1.055*dive
		nod = -0.7*dive
		for i in 2:
			var side := 2*i-1
			feet[i] = Vector3(side*0.137,0.091+0.36*dive*(1-slide),0.21+0.592*dive)
			arms.append(Vector3(side*0.145,0.943-0.81*dive,-0.6-0.434*dive))
		grip = arms[1]
		bat_axis = Vector3(0,0.086,1).normalized()
		bat_front = X
	elif partner:
		# At the far crease the batter watches play, resting the toe
		# beside the rear boot with a loose one-handed grip.
		root=Vector3(-.029,.899+.004*wave,.031)
		lean=.09+.012*wave
		yaw=-.33
		look=.065
		nod=.023
		feet=[Vector3(-.16,.091,-.12),Vector3(.15,.091,.13)]
		grip=Vector3(.334,.745+.004*wave,-.091)
		bat_axis=Vector3(-.11,.992,.072).normalized()
		bat_front=Vector3(-.48,0,-.88)
		arms.append(Vector3(-.198,.862,-.235))
		arms.append(grip+.088*bat_axis)
	elif bat_pose:
		var side := -1.0 if left_handed else 1.0
		var x := contact_line*side if is_finite(contact_line) else .16
		var aim_point:=Vector3(x,contact_height,-contact_depth)
		var stroke := BATTING.sample(action,t,direction*side,footwork,aim_point,guard_rhythm)
		if shot_weight<1.0 and action in ["defend","loft"]:
			var base := BATTING.sample("swing",t,direction*side,footwork,aim_point,guard_rhythm)
			BATTING.blend(stroke,base,shot_weight)
		if run_weight>0.0:
			# Pick a single direction to roll the bat into the carrying hand.
			# The shortest turn can change sign part-way through a drive.
			var middle := phase+BATTING.CONTACT_RATE*(.5*BATTING.TRANSFER_TIME-gait/BATTING.STRIDES_PER_SECOND)
			transfer=BATTING.sample(action,minf(middle,1.5),direction*side,footwork,aim_point).basis.get_rotation_quaternion()
		strike_point=stroke.spot
		root=stroke.root
		feet=stroke.feet
		feet_turn=stroke.turn
		yaw=stroke.yaw
		lean=stroke.lean
		roll=stroke.roll
		look=stroke.look
		nod=stroke.nod
		attack=stroke.attack
		grip=stroke.grip
		bat_axis=stroke.basis.y
		bat_front=-stroke.basis.z
		ball_in_reach=stroke.contact
		if step_progress<1.0 and step_distance!=0.0:
			# Move the leading foot first and keep the other planted while
			# the body advances or retreats. Lift the bat clear of the turf.
			var weight=smoothstep(0.,1.,step_progress)
			for i in 2:
				var lag=0.0 if (i==0)==(step_distance<0) else .31
				var step=smoothstep(lag,.69+lag,step_progress)
				feet[i].z+=step_distance*(step-weight)
				feet[i].y+=.094*sin(step*PI)
			grip.y+=.127*sin(PI*step_progress)
	elif action=="bowl":
		var motion=preload("res://scripts/bowling.gd").sample(t,spin_action)
		root=motion.root
		feet=motion.feet
		arms=motion.arms
		feet_turn=motion.foot_yaw
		yaw=motion.yaw
		lean=motion.lean
		roll=motion.roll
		look=motion.look
		nod=motion.nod
	elif action=="throw":
		var load := _smooth(t/0.42)
		var release := _smooth((t-0.417)/0.49)
		root.y -= 0.179*(1-load)
		yaw = -0.75*load+1.48*release
		lean = 0.36-0.42*load+0.53*release
		feet[0].z -= 0.32*load
		feet[1].z += 0.23*load
		arms.append(Vector3(-0.23,1.051+0.32*peak,-0.303*peak))
		arms.append(Vector3(0.218,0.504,-0.339).lerp(Vector3(0.245,1.774,0.426),load).lerp(Vector3(-0.245,1.314,-0.689),release))
	elif action=="catch":
		var catch_height := 1.104+0.422*peak
		lean=0.407-0.16*peak
		root.y -= 0.081
		for i in 2:
			arms.append(Vector3((2*i-1)*(0.134-0.078*peak),catch_height,-0.581))
	elif role=="umpire":
		lean=0.012
		if action=="six":
			var high := _smooth(t*3.0)
			for i in 2:
				var a := PI*0.935*high
				arms.append(Vector3((i*2-1)*(0.217+sin(a)*0.558),1.40-cos(a)*0.548,0))
		elif action=="four":
			arms = [Vector3(-0.225,0.873,0),Vector3(0.21+wave*0.439,1.307,-0.486+0.21*wave*wave)]
		elif action=="out":
			var high := _smooth(t*3.4)
			arms = [Vector3(-0.22,0.873,0),Vector3(0.211,0.884+1.061*high,-0.146)]
	elif role in ["field","keep"]:
		var is_keeper := role=="keep"
		lean = 0.731 if is_keeper else 0.427
		root.y -= 0.303 if is_keeper else 0.082
		for i in 2:
			var s := i*2-1
			feet[i].x = s*(0.409 if is_keeper else 0.237)
			arms.append(Vector3(s*(0.114 if is_keeper else 0.211),0.481 if is_keeper else 0.738,-0.644 if is_keeper else -0.328))
	if run_weight>0.0:
		# Move the hips and feet onto the running cycle while the trailing
		# hand takes the bat. Solve the arms after blending the targets.
		var angle := gait*TAU
		var stride := sin(angle)
		var hips := Vector3(.031*cos(angle),.891+.061*stride*stride,0)
		root=root.lerp(hips,run_weight)
		lean=lerpf(lean,.293+.036*cos(2*angle),run_weight)
		yaw=lerpf(yaw,-.33*stride,run_weight)
		roll=lerpf(roll,.073*cos(angle),run_weight)
		look=lerpf(look,0.,run_weight)
		nod=lerpf(nod,.043*cos(2*angle),run_weight)
		attack*=1.-run_weight
		for i in 2:
			var side := 2*i-1
			var cycle := angle+i*PI
			var reach := sin(cycle)
			var lift := maxf(0,cos(cycle-.23))
			var heel := maxf(0,cos(cycle+.96))
			var landing := maxf(0,cos(cycle))
			var foot := Vector3(side*.086,.091+lift*.181+heel*.292+.071*landing,-.391*reach-.114*lift)
			feet[i]=feet[i].lerp(foot,run_weight)
			feet_turn[i]=lerpf(feet_turn[i],-side*.174,run_weight)
			var hand := hips+Vector3(side*(.265+.051*reach),.251-.222*reach,-.285+reach*.387)
			if run:arms.append(hand)
			elif partner:arms[i]=arms[i].lerp(hand,run_weight)
			if i==0:lead_hand=hand
			else:grip=grip.lerp(hand,run_weight)
		var carried := Vector3(-.123,.652+.275*stride,-.821+.184*stride).normalized()
		var frame := _frame(carried,X)
		if bat_pose:
			var current := _frame(bat_axis,bat_front).get_rotation_quaternion()
			var target := frame.get_rotation_quaternion()
			var carry := _frame(Vector3(-.123,.652,-.821),X).get_rotation_quaternion()
			if current.dot(transfer)<0.:current=-current
			if carry.dot(transfer)<0.:carry=-carry
			if target.dot(carry)<0.:target=-target
			frame=Basis(current.slerpni(target,run_weight))
		elif partner:frame=_frame(bat_axis,bat_front).slerp(frame,run_weight)
		bat_axis=frame.y
		bat_front=-frame.z
	# Stay within leg reach in wide, back-foot strokes.
	if bat_pose:
		for i in 2:
			var offset: Vector3 = root+Basis(UP,yaw*0.63)*Vector3((2*i-1)*0.092,0,0)-feet[i]
			root.y = minf(root.y, feet[i].y + sqrt(maxf(0.21,0.847*0.847-offset.x*offset.x-offset.z*offset.z)))
	var chest := Basis(UP,yaw)*Basis(F,-roll)*Basis(X,-lean)
	if bat_pose:
		# Project the handle onto the intersection of the two arms' reach.
		# The blade can pivot about its contact point during this adjustment.
		var near_axis := bat_axis
		# Keep the handle in front of the chest on the downswing, clear
		# of the trailing shoulder even on a cramped ball at the body.
		var front := chest*F
		var room := .228
		grip+=front*maxf(0.,room-front.dot(grip-root))*(1.-run_weight)
		for i in 6:
			var side := -1.0 if i%2==0 else 1.0
			var pivot := root+chest*Vector3(side*0.197,0.461,0)+bat_axis*0.058*side
			grip = grip.lerp(pivot+(grip-pivot).limit_length(.608),1.-run_weight)
			if ball_in_reach>0:
				bat_axis = near_axis.lerp((grip-strike_point).normalized(),ball_in_reach).normalized()
		# Keep the toe on or above the turf on low and defensive shots.
		if grip.y-.745*bat_axis.y < .006:
			grip.y=.745*bat_axis.y+.006
		arms.append((grip+.058*bat_axis).lerp(lead_hand,run_weight))
		arms.append(grip-.058*bat_axis*(1.-run_weight))
	_joint(0,root,chest)
	_joint(1,root+chest*Vector3(0,0.649,-0.025),Basis(UP,look)*Basis(X,-nod))
	for i in 2:
		var n := 2+i*7
		var s := i*2-1
		var hip := root+Basis(UP,yaw*0.63)*Vector3(s*0.092,0,0)
		var foot: Vector3 = feet[i]
		var leg_yaw := -s*0.174
		if bat_pose or action=="bowl":leg_yaw=feet_turn[i]
		var leg_forward := Basis(UP,leg_yaw)*F
		var foot_angle := minf(1.14,maxf(0,foot.y-0.09)*3.03) if moving else 0.0
		_chain(n,hip,foot,leg_forward,leg_forward,0.421)
		if bat_pose or partner:
			var resting := clampf((foot.y-.091)*5.4,0,.63) if i==1 else 0.
			foot_angle=lerpf(resting,clampf((foot.y-.09)*3.03,0,1.14),run_weight)
		_joint(n+2,foot,Basis(UP,leg_yaw)*Basis(X,-foot_angle))
		var shoulder := root+chest*Vector3(s*0.197,0.461,0)
		var hand: Vector3 = arms[i] if not arms.is_empty() else root+Vector3(s*0.217,-0.069,-0.095)
		var elbow := chest*Vector3(s*0.49,-0.622,0.935)
		if bat_pose:
			# Transport a bent-arm pose from chest-forward onto the
			# shoulder-to-wrist line. A projected world-space pole would
			# flip when the wrist sweeps through that direction.
			var local_axis := (chest.transposed()*(hand-shoulder)).normalized()
			var bend := Vector3(s,lerpf(-.62,.43,attack) if i==0 else -.58,0)
			var carried := Quaternion(F,local_axis)*bend
			elbow=(chest*carried).lerp(elbow,run_weight)
		_chain(n+3,shoulder,hand,elbow,chest*F,0.289)
		var hand_frame := Basis.IDENTITY
		if bat_pose or (partner and i==1) or (run and role=="bat" and i==1):
			hand_frame = _frame(bat_axis,bat_front)
		elif action=="bowl" and i==1:
			var palm=X.lerp(F,smoothstep(.55,.636,t)*(1.-smoothstep(.65,.714,t)))
			hand_frame=_frame((hand-shoulder).normalized(),palm)
		elif run or action=="throw" or action=="bowl":
			hand_frame = _frame((hand-shoulder).normalized(),X)
		if run_weight>0 and !run and i==0:
			hand_frame=hand_frame.slerp(_frame((hand-shoulder).normalized(),X),run_weight)
		_joint(n+5,hand,hand_frame)
	if role=="bat":
		_joint(16,grip,_frame(bat_axis,bat_front))
	_cast()

# Project the skeleton onto a plane, blending one silhouette per athlete.
# This avoids real-time shadow maps on mobile and works under WebGL 2.
const SHADOW_CODE = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec2 points[17];
uniform vec4 extent;
varying vec2 shadow_position;
void vertex(){
	shadow_position = extent.xy+UV*extent.zw;
	VERTEX.xz = shadow_position;
}
float capsule(vec2 p, vec2 a, vec2 b, float radius) {
	vec2 v = b-a;
	float d = clamp(dot(p-a,v)/max(dot(v,v),0.0001),0.0,1.0);
	vec2 delta = p-a-v*d;
	return dot(delta,delta)/(radius*radius);
}
void fragment(){
	vec2 p = shadow_position;
	float d = capsule(p,points[0],points[1],0.167);
	d=min(d,capsule(p,points[1],points[2],0.122));
	for(int j=3;j<13;j+=5) {
		d=min(d,capsule(p,points[0],points[j],0.085));
		d=min(d,capsule(p,points[j],points[j+1],0.073));
		d=min(d,capsule(p,points[j+2],points[j+3],0.069));
		d=min(d,capsule(p,points[j+3],points[j+4],0.051));
	}
	d=min(d,capsule(p,points[13],points[14],0.049));
	float feet = min(capsule(p,points[4],points[15],0.086),capsule(p,points[9],points[16],0.086));
	d = min(d,feet);
	float shade=(1.0-smoothstep(0.47,1.52,d))*0.345;
	float contact = 1.0-smoothstep(0.025,6.0,feet);
	float occlusion = 1.0-smoothstep(0.25,18.0,d);
	ALBEDO = vec3(0.027,0.041,0.111);
	ALPHA = shade+(0.51-shade)*contact+0.084*occlusion;
}
"""
static var shadow_program: Shader
var shadow_points := PackedVector2Array()
var projection := Vector2.ZERO

func _project(i: int, p: Vector3) -> void:
	shadow_points[i] = Vector2(p.x,p.z)+p.y*projection

func _cast() -> void:
	var ray := Basis(UP,-rotation.y)*Vector3(1.293,0,0.537)
	projection = Vector2(ray.x,ray.z)
	var torso := rig.get_bone_pose(0)
	_project(0,torso.origin)
	_project(1,torso*Vector3(0,0.426,0))
	_project(2,rig.get_bone_pose_position(1))
	for i in 2:
		var n := 2+i*7
		var j := 3+i*5
		_project(j,rig.get_bone_pose_position(n))
		_project(j+1,rig.get_bone_pose_position(n+1))
		_project(15+i,rig.get_bone_pose(n+2)*Vector3(0,-0.04,-0.149))
		_project(j+2,torso*Vector3((2*i-1)*0.211,0.46,0))
		_project(j+3,rig.get_bone_pose_position(n+3))
		_project(j+4,rig.get_bone_pose_position(n+4))
	if role=="bat":
		var bat := rig.get_bone_pose(16)
		_project(13,bat.origin)
		_project(14,bat*Vector3(0,-0.736,0))
	else:
		shadow_points[13] = shadow_points[0]
		shadow_points[14] = shadow_points[0]
	# Keep fragment workload inside the actual shadow, especially on phones.
	var bounds := Rect2(shadow_points[0],Vector2.ZERO)
	for p in shadow_points:
		bounds = bounds.expand(p)
	bounds = bounds.grow(0.336)
	shade.material_override.set_shader_parameter("extent",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
	shade.material_override.set_shader_parameter("points",shadow_points)
