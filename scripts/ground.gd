extends Node3D
## All stadium geometry is static and batched by material.
## Coordinates in metres. Positive Z is the striker's end.

const FIELD = preload("res://art/ground_field.jpg")
const LED = preload("res://art/ground_led.jpg")
const TURF = preload("res://art/ground_turf.jpg")
const STRIP = preload("res://art/ground_wicket.jpg")
const CROWD = preload("res://art/ground_crowd.jpg")
const BOARDS = preload("res://art/ground_boards.jpg")
const LIGHT = preload("res://art/ground_light.jpg")
const SKY = preload("res://art/ground_sky.jpg")
const NAVY = Color("142844")
const FASCIA = Color("284675")
const GOLD = Color("ffbc43")
const WHITE = Color("f5f9ff")
const SLATE = Color("51647a")
const STEEL = Color("a6bdd0")
const ENDS = [-10.06,10.06]

class Batch:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color,
			uv0 := Vector2.ZERO, uv1 := Vector2.ONE, bottom := Color.TRANSPARENT) -> void:
		var n := verts.size()
		if bottom.a == 0:
			bottom = tint
		verts.append(a)
		verts.append(b)
		verts.append(c)
		verts.append(d)
		colors.append(tint)
		colors.append(tint)
		colors.append(bottom)
		colors.append(bottom)
		uvs.append(uv0)
		uvs.append(Vector2(uv1.x,uv0.y))
		uvs.append(uv1)
		uvs.append(Vector2(uv0.x,uv1.y))
		indices.append(n)
		indices.append(n+1)
		indices.append(n+2)
		indices.append(n)
		indices.append(n+2)
		indices.append(n+3)

	func submit(owner: Node3D, title: String, texture: Texture2D = null, tint := Color.WHITE, override: Material = null) -> MeshInstance3D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.albedo_color = tint
		mat.albedo_texture = texture
		if texture == LIGHT:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mesh.surface_set_material(0, override if override else mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.name = title
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		owner.add_child(mi)
		verts.clear()
		colors.clear()
		uvs.clear()
		indices.clear()
		return mi

var _geometry := Batch.new()
var _ads := Batch.new()
var _fans := Batch.new()
var _halo := Batch.new()
var _glow := Batch.new()
var _random := RandomNumberGenerator.new()
var _night := false
var _shadows := Batch.new()
var _flashes := Batch.new()
var _readout: MeshInstance3D
var _score_id := ""
const GLYPHS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789./-"

func build(night: bool, pitch: String) -> void:
	name = "Ground"
	_random.seed = 3478
	_night = night
	_weather()
	_field(pitch)
	_boundary()
	_terraces()
	set_score("XI",0,0,0)
	_lights()
	var stands_tint := Color("8fabc6") if night else Color("fff3e4")
	_geometry.submit(self, "Architecture", null, stands_tint)
	_fans.submit(self, "Spectators", CROWD)
	_ads.submit(self, "Signage", BOARDS)
	_glow.submit(self, "Floodlamps")
	var shade := StandardMaterial3D.new()
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	shade.vertex_color_use_as_albedo = true
	shade.vertex_color_is_srgb = true
	_shadows.submit(self,"Contact shadows", null, Color.WHITE, shade)
	_halo.submit(self, "Halos", LIGHT)
	_camera_flashes()

func _point(a: float, r: float, y: float) -> Vector3:
	return Vector3(sin(a)*r,y,-cos(a)*r)

func _panel(batch: Batch, a: float, b: float, r1: float, h1: float, r2: float, h2: float,
		tint: Color, uv0 := Vector2.ZERO, uv1 := Vector2.ONE, bottom := Color.TRANSPARENT) -> void:
	batch.quad(_point(a,r1,h1),_point(b,r1,h1),_point(b,r2,h2),_point(a,r2,h2),tint,uv0,uv1,bottom)

# A single rectangular face at an arbitrary orientation in the stands.
func _face(batch: Batch, center: Vector3, right: Vector3, up: Vector3, tint: Color, bottom := Color.TRANSPARENT) -> void:
	batch.quad(center-right+up,center+right+up,center+right-up,center-right-up,tint,Vector2.ZERO,Vector2.ONE,bottom)

func _weather() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05102a") if _night else Color("105689")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c6e4ff") if _night else Color("f2f6ff")
	env.ambient_light_energy = 0.74 if _night else 0.68
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("d5eaff") if _night else Color("ffe1b9")
	sun.light_energy = 1.25 if _night else 1.61
	sun.shadow_enabled = false
	add_child(sun)
	sun.look_at_from_position(Vector3(-53,41,-22), Vector3.ZERO)
	var sky := Batch.new()
	# Curved backdrop fills the sightlines even from elevated tracking views.
	for i in 80:
		var a := TAU*(i/80.0-.325)
		var b := TAU*((i+1)/80.0-.325)
		_panel(sky,a,b,208,109,208,5,Color.WHITE,
			Vector2(i/80.0,.001),Vector2((i+1)/80.0,.999))
	var sky_material := ShaderMaterial.new()
	var sky_shader := Shader.new()
	sky_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D sky_map : source_color, filter_linear_mipmap, repeat_disable;
uniform bool night;
void fragment() {
	vec3 clouds = texture(sky_map,UV).rgb;
	float luminance = dot(clouds,vec3(.3,.59,.11));
	if (night) {
		vec3 zenith = vec3(.01,.028,.09);
		vec3 horizon = vec3(.1,.19,.42);
		ALBEDO = mix(zenith,horizon,UV.y*UV.y)*(luminance*.68+.7);
	} else {
		vec3 haze = mix(vec3(.1,.38,.79),vec3(1.,.78,.62),UV.y);
		ALBEDO = mix(clouds,haze,.115);
	}
}
"""
	sky_material.shader = sky_shader
	sky_material.set_shader_parameter("sky_map",SKY)
	sky_material.set_shader_parameter("night",_night)
	sky.submit(self,"Sky",null,Color.WHITE,sky_material)
	if not _night:
		var a := -.692
		var tangent := Vector3(cos(a),0,sin(a))
		var sun_position := _point(a,202,53)
		var bloom := _point(a,73,21.2)
		_face(_halo,bloom,tangent*26,Vector3.UP*21,Color("7e4514"))
		_face(_halo,bloom,tangent*22,Vector3.UP*2.4,Color("823716"))
		_face(_halo,bloom,tangent*45,Vector3.UP*27,Color("482a12"))
		_face(_halo,sun_position,tangent*49,Vector3.UP*34,Color("c88c46"))
		_face(_halo,sun_position,tangent*96,Vector3.UP*6.7,Color("744e20"))

# Bake the turf's long wavelengths and stadium occlusion into a low frequency
# control map. A separate, tiled texture keeps individual grass blades in focus.
func _grass() -> void:
	var turf := Batch.new()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D control_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D turf_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool night;
void fragment() {
	vec2 p = (UV - 0.5)*160.0;
	vec3 control = texture(control_map, UV).rgb;
	vec3 blades = texture(turf_map, p / 5.78).rgb;
	vec3 grass = blades*mix(vec3(.655,.89,1.04), vec3(1.06,.9,.98), control.g);
	grass = mix(grass, vec3(.38,.52,.247), .16);
	grass *= 1. + (control.r - .5)*1.36;
	vec3 light;
	if(night) {
		light = vec3(.73,.90,1.02)*(1.06-.22*smoothstep(13.,72.,length(p)));
	} else {
		float low_sun = clamp(.58-dot(p,vec2(.008,.003)),0.,1.);
		light = mix(vec3(.96,.93,.89),vec3(1.10,1.00,.95),low_sun);
		light = mix(light,vec3(.41,.56,.78),control.b);
	}
	ALBEDO = grass * light;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("control_map",FIELD)
	mat.set_shader_parameter("turf_map",TURF)
	mat.set_shader_parameter("night",_night)
	_face(turf, Vector3.ZERO, Vector3.RIGHT*80, Vector3.FORWARD*80, Color.WHITE)
	turf.submit(self,"Outfield",null,Color.WHITE,mat)

func _stroke(batch: Batch, start: Vector3, end: Vector3, width: float, tint: Color) -> void:
	var line := end-start
	var across := line.normalized().cross(Vector3.UP)*width*.5
	var count := ceili(line.length()/.018)
	var left := start-across
	var right := start+across
	for j in count:
		var mid := start.lerp(end,(j+1.0)/count)
		var wear := _random.randf_range(.68,1.04) if absf(mid.x)<.48 else _random.randf_range(.87,1.01)
		var a := mid-across*_random.randf_range(.79,1.13)
		var b := mid+across*_random.randf_range(.79,1.13)
		batch.quad(left,right,b,a,tint*Color(wear,wear,wear,1))
		left = a
		right = b

func _mark(batch: Batch, x: float, z: float, width: float, depth: float, y: float, tint: Color) -> void:
	_face(batch, Vector3(x,y,z), Vector3.RIGHT*width*.5, Vector3.FORWARD*depth*.5, tint)

func _field(pitch: String) -> void:
	_grass()
	var strip := Batch.new()
	var clay := Color("fff9ee")
	if pitch == "Dry":
		clay = Color("ffe2c4")
	elif pitch == "Green":
		clay = Color("d3e7b8")
	_mark(strip,0,0,3.36,24.2,.006,clay)
	strip.submit(self,"Wicket",STRIP,Color("e1edff") if _night else Color.WHITE)
	var paint := Batch.new()
	for end: float in ENDS:
		var s := signf(end)
		var popping := end-s*1.22
		_stroke(paint,Vector3(-1.34,.011,end),Vector3(1.34,.011,end),.058,WHITE)
		_stroke(paint,Vector3(-1.82,.012,popping),Vector3(1.82,.012,popping),.063,WHITE)
		for side: int in [-1,1]:
			var pos := Vector3(side*1.32,.011,popping)
			_stroke(paint,pos,pos+Vector3.BACK*2.93*s,.051,WHITE)
			pos.x = side*.89
			_stroke(paint,pos,pos+Vector3.BACK*1.22*s,.044,Color("a0d1fc"))
			_mark(paint,side*.47,end-s*1.10,.044,.24,.011,WHITE)
		_stumps(paint,end)
	# Inner circle. Two 30-yard arcs with parallel sides.
	for i in 84:
		var a := TAU*i/84.0
		var origin := _point(a,27.43,.026)
		origin.z += -10.06 if i <= 21 or i > 63 else 10.06
		_face(paint,origin,Vector3(cos(a),0,sin(a))*.26,_point(a,.064,0),WHITE)
	for i in range(-4,5):
		for side: int in [-1,1]:
			_mark(paint,side*27.43,i*2.012,.13,.52,.026,WHITE)
	paint.submit(self,"Creases and wickets")

func _stumps(batch: Batch, z: float) -> void:
	const LEVELS = [.008,.113,.125,.139,.15,.29,.314,.402,.422,.502,.519,.545,.626,.65,.671,.689,.71]
	const PAINT = [FASCIA,GOLD,NAVY,GOLD,NAVY,WHITE,FASCIA,WHITE,NAVY,GOLD,NAVY,GOLD,NAVY,WHITE,NAVY,WHITE]
	for stump in range(-1,2):
		var base := Vector3(stump*.093,0,z)
		var shadow := Vector3(.91,0,.38) if not _night else Vector3(.34,0,.21)
		var color := Color(.06,.085,.14,.2 if _night else .43)
		_face(_shadows,base+shadow*.5+Vector3.UP*.015,Vector3(-.011,0,.022),shadow*.5,color)
		if not stump:
			_face(_shadows,base+shadow+Vector3.UP*.015,Vector3.RIGHT*.096,Vector3.BACK*.013,color)
		for f in 8:
			var left := _point(f*TAU/8,.023,0)
			var right := _point((f+1)*TAU/8,.023,0)
			var dark := .22+.18*cos(f*TAU/8-1.57)
			for j in LEVELS.size()-1:
				var top: Vector3 = base+Vector3.UP*LEVELS[j+1]
				var bottom: Vector3 = base+Vector3.UP*LEVELS[j]
				batch.quad(top+left,top+right,bottom+right,bottom+left,PAINT[j].darkened(dark))
			batch.quad(base+Vector3.UP*.71+left,base+Vector3.UP*.71+right,base+Vector3.UP*.71,base+Vector3.UP*.71,WHITE)
	for side: int in [-1,1]:
		var c := Vector3(side*.047,.722,z)
		for f in 6:
			var a := f*TAU/6
			var b := (f+1)*TAU/6
			var aa := c+Vector3(0,cos(a),sin(a))*.015
			var bb := c+Vector3(0,cos(b),sin(b))*.015
			var width := Vector3.RIGHT*.046
			batch.quad(aa-width,aa+width,bb+width,bb-width,Color("fee3a6").darkened(.17-.17*cos(a)))

func _boundary() -> void:
	const SEGMENTS = 192
	for i in SEGMENTS:
		var a := i*TAU/SEGMENTS
		var b := (i+1)*TAU/SEGMENTS
		var stripe := NAVY if (i%4)<2 else WHITE
		_panel(_geometry,a,b,68.06,.16,67.93,.01,stripe,Vector2.ZERO,Vector2.ONE,stripe.darkened(.16))
		_panel(_geometry,a,b,68.25,.01,68.06,.16,stripe.lightened(.12))
		_panel(_geometry,a,b,68.6,.016,68.25,.016,Color("387240"))
		_panel(_geometry,a,b,74,1.48,74,-.12,NAVY)
		_panel(_geometry,a,b,74.5,1.48,74,1.48,STEEL)
		_panel(_geometry,a,b,81,.025,74,.025,Color("2b644c"))
		var u := (i%8)/8.0
		_panel(_ads,a,b,73.92,1.4,73.76,.08,Color.WHITE,Vector2(u,.01),Vector2(u+.125,.99))

func _terraces() -> void:
	const N = 96
	const DA = TAU/N
	for i in N:
		var a := i*DA
		var b := (i+1)*DA
		var span := i%24
		# Gaps at the ends behind the two scoreboards and at the side pavilions.
		var entrance := i%48 < 3 or i%48 >= 45
		var covered := span >= 4 and span < 20
		var sun := .5-.5*sin(a-.39)
		var u := (i%10)/10.0
		var v := u+.1
		var upper := (i%8)/8.0
		var lower_tint := Color("829fd0") if _night else Color("f9ddc1").lerp(Color("b7c5e1"),sun)
		var high_tint := Color("7491bf") if _night else Color("eddfd5").lerp(Color("adbed3"),sun)
		_panel(_geometry,a,b,78,2.06,78,-.12,NAVY)
		_panel(_geometry,a,b,78,2.17,78,2.06,STEEL)
		_panel(_geometry,a,b,79,2.19,78,2.17,SLATE)
		# Three distinct UV ranges feed the lower tier, private boxes and upper bowl.
		_panel(_fans,a,b,90,9.6,79,2.19,lower_tint.darkened(.23),
			Vector2(u,.609),Vector2(v,.998),lower_tint)
		_panel(_geometry,a,b,89.5,9.71,90,9.6,SLATE)
		_panel(_geometry,a,b,88.88,9.92,89.5,9.71,NAVY)
		_panel(_geometry,a,b,88.88,10.02,88.88,9.92,STEEL)
		_panel(_geometry,a,b,88.88,11.08,88.88,10.02,NAVY)
		_panel(_geometry,a,b,88.88,11.18,88.88,11.08,STEEL)
		_panel(_geometry,a,b,92,11.2,88.88,11.18,SLATE)
		if i%6 < 2:
			_panel(_ads,a,b,88.75,11.07,88.75,10.06,Color.WHITE,Vector2((i%2)*.125,0),Vector2((i%2+1)*.125,1))
		else:
			_panel(_geometry,a,b,88.75,11.07,88.75,10.06,Color("204894"),Vector2.ZERO,Vector2.ONE,Color("0c2861"))
			for j in 5:
				var mid := a+DA*(j+.32)/5
				var fwd := .006 if i%3 else -.006
				_geometry.quad(_point(mid+fwd,88.66,11.065),_point(mid+fwd+.005,88.66,11.065),
					_point(mid+.005,88.66,10.08),_point(mid,88.66,10.08),Color("4466a0"))
		_panel(_fans,a,b,91.7,14.34,91.7,11.2,Color("d8dfec"),
			Vector2(u,.405),Vector2(v,.592),Color.WHITE)
		_panel(_geometry,a,a+.0031,91.55,14.24,91.55,11.23,SLATE)
		_panel(_geometry,a,b,89.17,14.54,91.7,14.34,NAVY)
		_panel(_geometry,a,b,89.17,14.76,89.17,14.54,STEEL)
		_panel(_geometry,a,b,91.6,14.86,89.17,14.76,FASCIA)
		if _night:
			_panel(_glow,a,b,88.74,11.22,88.74,11.12,Color("cadfff"))
			_panel(_glow,a,b,89.15,14.55,89.15,14.47,Color("76aef8"))
		if entrance:
			if i%2 == 1:
				_flag(a+.01,90,14.76,i%5)
			continue
		_panel(_fans,a,b,104,22.67,91.6,14.86,high_tint.darkened(.41 if covered else .12),
			Vector2(upper,.002),Vector2(upper+.125,.399),high_tint)
		_panel(_geometry,a,b,104,23.1,104,22.64,NAVY)
		_panel(_geometry,a,b,104,23.34,104,23.1,STEEL)
		if not covered:
			if i%2:
				_flag(a+.02,103.7,22.71,i%5)
			continue
		_canopy(a,b,span,sun)
	for side in [-1,1]:
		_scoreboard(side)
		_media_center(side)

func _canopy(a: float,b: float,span: int,sun: float) -> void:
	# A pair of tapered chords carries the translucent roof on radial steel ribs.
	var va := sin((span-4)*PI/16)
	var vb := sin((span-3)*PI/16)
	var la := _point(a,94-6.7*va,24+va*2.15)
	var lb := _point(b,94-6.7*vb,24+vb*2.15)
	var end_a := _point(a,110,25+va*1.5)
	var end_b := _point(b,110,25+vb*1.5)
	var up := Vector3.UP
	var tangent := Vector3(cos(a),0,sin(a))
	var rib := Color("71859a").lerp(Color("2a3a4e"),sun)
	var fascia := Color("fff0d9").lerp(Color("a1b6c8"),sun)
	var roof := Color("746967").lerp(Color("46546a"),sun)
	if span%2:
		roof = roof.darkened(.08)
	_geometry.quad(end_a,end_b,lb,la,Color("1c2535"),Vector2.ZERO,Vector2.ONE,roof)
	_geometry.quad(la,lb,lb-up*.34,la-up*.34,fascia)
	_geometry.quad(la-up*.34,lb-up*.34,lb-up*.5,la-up*.5,SLATE)
	_geometry.quad(la,lb,_point(b,101,lb.y+1.56),_point(a,101,la.y+1.56),fascia)
	_geometry.quad(la,end_a,end_a-up*.89,la-up*.5,rib)
	_geometry.quad(la-up*1.18,lb-up*1.18,lb-up*1.31,la-up*1.31,rib)
	_geometry.quad(la-up*1.25,lb-up*.45,lb-up*.57,la-up*1.37,rib)
	_geometry.quad(la-up*.45,lb-up*1.25,lb-up*1.37,la-up*.57,rib)
	_panel(_geometry,a,b,104.2,28,104.2,23.0,Color("142033"))
	_panel(_geometry,a,a+.003,103.9,26.5,103.9,22.38,SLATE)
	if span%4==0 or span==19:
		var peak := end_a+up*8.7
		_face(_geometry,end_a,tangent*.14,up*8.76,rib)
		_geometry.quad(la,peak,peak-up*.15,la-up*.15,STEEL)
		_geometry.quad(lb,peak,peak-up*.12,lb-up*.12,STEEL)
		_face(_glow,peak,tangent*.09,up*.12,Color("ff6545"))
	for j in 3:
		var p := la.lerp(lb,(j+.5)/3.0)-up*1.51
		_face(_geometry,p,tangent*.79,up*.25,NAVY)
		_face(_glow,p-_point(a,.12,0),tangent*.704,up*.159,Color("f5fbff") if _night else Color("dbcfc1"))
	if _night and span%2:
		_face(_halo,lb-up*1.52-_point(a,.4,0),tangent*7.9,up*3.26,Color("50617a"))

func _flag(a: float,r: float,h: float,index: int) -> void:
	var mast := _point(a,r,h+1.65)
	var x := Vector3(cos(a),0,sin(a))
	_face(_geometry,mast,x*.045,Vector3.UP*1.71,STEEL)
	var hue: Color = [Color("1374d2"),GOLD,Color("e64e38"),Color("155e99"),Color("ffe3bf")][index]
	var top := mast+Vector3.UP*1.63
	var height := Vector3.UP*1.04
	for f in 4:
		var l := top+x*.48*f+Vector3.UP*.129*sin(f*2.1)
		var m := top+x*.48*(f+1)+Vector3.UP*.129*sin((f+1)*2.1)
		_geometry.quad(l,m,m-height,l-height,hue.darkened(.22 if f%2 else 0))

func _scoreboard(side: int) -> void:
	# A dark, uninterrupted sight screen behind the bowler with the LED board above.
	var center := Vector3(0,5.34,75.7*side)
	var y := Vector3.UP
	var x := Vector3.LEFT*side
	var front := Vector3.FORWARD*side
	_face(_geometry,center,x*8.32,y*4.54,Color("303846"))
	_face(_geometry,center+front*.14,x*8.16,y*4.39,Color("151d29"),Color("222b39"))
	for j in [-1,1]:
		_face(_geometry,center+x*7.94*j+front*.28,x*.041,y*4.34,SLATE)
	var base := Vector3(0,13.07,81.0*side)
	_face(_geometry,base,x*10.4,y*3.24,Color("435066"))
	_face(_geometry,base+front*.09,x*10.2,y*3.12,Color("0c1322"))
	_face(_geometry,base+front*.16,x*9.98,y*2.9,Color("0e243e"),Color("173270"))
	for k: int in [-1,1]:
		_face(_geometry,base+x*9.72*k+front*.23,x*.15,y*2.84,GOLD)
		_face(_geometry,base+x*6.41*k-y*4,x*.48,y*1.86,SLATE)

# The static face and glyphs share an atlas. Refresh one small mesh when a
# delivery is recorded, avoiding live ViewportTextures or per-frame text work.
func set_score(code: String, runs: int, wickets: int, balls: int) -> void:
	var score := "%d/%d" % [runs,wickets]
	var overs := "%d.%d" % [floori(balls/6.0),balls%6]
	var key := code+" "+score+" "+overs
	if _score_id == key:
		return
	_score_id = key
	var board := Batch.new()
	for side: int in [-1,1]:
		var x := Vector3.LEFT*side
		var y := Vector3.UP
		var base := Vector3(0,13.07,80.69*side)
		board.quad(base-x*9.58+y*2.87,base+x*9.58+y*2.87,base+x*9.58-y*2.87,base-x*9.58-y*2.87,
			Color.WHITE,Vector2.ZERO,Vector2(1.,.333))
		var pos := base+Vector3.FORWARD*side*.14-y*.11
		_digits(board,pos-x*7.0,x,code.to_upper().left(4),5.)
		_digits(board,pos-x*.13,x,score,7.89)
		_digits(board,pos+x*6.74,x,overs,5.12)
	if _readout:
		_readout.queue_free()
	_readout = board.submit(self,"Scoreboard",LED)

func _digits(board: Batch,base: Vector3,x: Vector3,value: String,width: float) -> void:
	var dx := minf(1.48,width/maxi(value.length(),1))
	for j in value.length():
		var n := GLYPHS.find(value[j])
		if n<0:
			continue
		var pos := base+x*((j+.5)-.5*value.length())*dx
		var u := x*dx*.499
		var v := Vector3.UP*1.32
		var uv := Vector2((n%10)*100,320+floori(n/10.0)*160)
		board.quad(pos-u+v,pos+u+v,pos+u-v,pos-u-v,Color.WHITE,
			(uv+Vector2(4,9))/Vector2(1024,960),(uv+Vector2(96,151))/Vector2(1024,960))

func _media_center(side: int) -> void:
	var center := Vector3(0,17.0,95.3*side)
	var x := Vector3.LEFT*side
	var y := Vector3.UP
	var front := Vector3.FORWARD*side
	_face(_geometry,center,x*16.2,y*2.4,Color("576779"))
	_face(_geometry,center+front*.1,x*15.94,y*2.27,Color("203246"),Color("784c43") if not _night else Color("0e2556"))
	_face(_geometry,center+front*.16+y*.56,x*15.94,y*.17,Color("47536b"))
	for k in range(-13,14):
		_face(_geometry,center+x*k*1.14+front*.24,x*.046,y*2.28,STEEL)
		if _night and k%3:
			_face(_glow,center+x*(k+.48)*1.14+front*.27+y*1.45,x*.31,y*.084,Color("ffcd86"))
	var roof := center+front*.43+y*2.33
	_face(_geometry,roof,x*16.8,y*.16,FASCIA)
	_face(_geometry,roof+y*.16,x*16.98,y*.098,STEEL)
	for i in range(-6,7):
		var top := roof+x*i*2.47+y*1.3
		_face(_geometry,top,x*.046,y*1.31,SLATE)
		_face(_geometry,top+y*1.14,x*.48,y*.31,NAVY)
		_face(_glow,top+y*1.14+front*.07,x*.42,y*.23,Color("ffeed2") if _night else STEEL)
	_face(_geometry,roof+y*1.05,x*16.6,y*.058,SLATE)
	_face(_geometry,roof+y*2.5,x*16.6,y*.073,SLATE)
	for i in [-1,1]:
		_flag((0 if side<0 else PI)+i*.161,95.9,20.24,1 if i>0 else 0)

# Animate a few small phone flashes within the crowd using one additive batch.
# Positions stay inside the stands so they never overlap the bowler's background.
func _camera_flashes() -> void:
	for i in 164:
		var a := TAU*i/164.0
		if absf(sin(a)) < .23:
			continue
		var high := i%3==0
		var t := _random.randf_range(.14,.89)
		var pos := _point(a,91+12*t,14.9+7.8*t) if high else _point(a,78+11*t,2.2+7.4*t)
		var x := Vector3(cos(a),0,sin(a))
		_face(_flashes,pos,x*1.28,Vector3.UP*.95,Color.WHITE)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, blend_add, depth_draw_never;
uniform float intensity;
varying float power;
void vertex() {
	float seed = float(VERTEX_ID/4);
	float phase = fract(seed*.61803 + TIME*(.041+.052*fract(seed*.397)));
	power = smoothstep(.982,.994,phase)*(1.-smoothstep(.994,1.,phase));
}
void fragment() {
	vec2 p = abs(UV-.5);
	float r = length(p);
	float streak = max(0.,1.-p.y*39.)*max(0.,1.-p.x*2.);
	ALBEDO = vec3(.68,.83,1.);
	ALPHA = (1.2*smoothstep(.84,1.,1.-r)+.49*streak)*power*intensity;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("intensity",1.2 if _night else .56)
	_flashes.submit(self,"Spectator cameras",null,Color.WHITE,material)

func _lights() -> void:
	for i in 8:
		var a := (i+.5)*PI/4
		var x := Vector3(cos(a),0,sin(a))
		var y := Vector3.UP
		var front := -_point(a,1,0)
		var panel := _point(a,109,31.5)
		var glow := Color("8288b7") if _night else Color("342416")
		_face(_halo,panel+front*.54,x*21,y*13,glow)
		_face(_halo,panel+front*.58,x*8.3,y*5.1,glow)
		if _night:
			_face(_halo,panel+front*.65,x*27,y*1.35,Color("4d669d"))
			_face(_halo,panel+front*.68,x*36,y*22,Color("2d3954"))
		_face(_geometry,panel-y*10,x*.69,y*9,SLATE)
		_face(_geometry,panel-y*10-x*.31+front*.11,x*.24,y*9,STEEL)
		_face(_geometry,panel,x*6.39,y*2.87,NAVY)
		_face(_geometry,panel+front*.24,x*6.05,y*2.64,SLATE)
		for k: int in [-1,1]:
			var p := panel-x*5.66*k-y*2.57
			var q := panel-y*5.72
			_geometry.quad(q,p,p-y*.24,q-y*.24,SLATE)
		var bulb := Color.WHITE if _night else Color("eeddc3")
		for col in 16:
			for row in 7:
				var center := panel+x*(col-7.5)*.75+y*(row-3)*.75+front*.41
				_face(_glow,center,x*.308,y*.31,bulb)
