extends Control
const BODY=preload("res://art/barlow.ttf")
const FACE=preload("res://art/display.ttf")
const COVER=preload("res://art/home.png")
const ARENA=preload("res://art/arena.png")
const LOGO=preload("res://art/wordmark.png")
const INK=Color("051328")
const BASE=Color("091a35")
const SKY=Color("152f57")
const EDGE=Color("54749f")
const TXT=Color("f6f9fe")
const SUB=Color("b1c6e4")
const GOLD=Color("ffcc2e")
const LIME=GOLD
const CYAN=Color("60dbff")
const GOOD=Color("4eeab4")
const CORAL=Color("ff7059")
const FOG=Color("071631f2")
const GLASS=Color("0a2042e8")
var elapsed=0.0
var crests={}
const EMPTY=Color("ffffff00")
var offset=Vector2.ZERO
var hotspots=[]
var mouse=Vector2(-100,-100)
var pressed=""
func box(x,y,w,h,c=BASE,r=9,border=EMPTY):
	var b=StyleBoxFlat.new()
	b.bg_color=c
	b.set_corner_radius_all(r)
	if border.a>0:
		b.border_color=border
		b.set_border_width_all(2)
	draw_style_box(b,Rect2(x,y,w,h))

func text_at(t,x,y,sz=22,color=TXT,anchor=0.0,face=false,limit=1500):
	var font=FACE if face else BODY
	var label=str(t)
	var w=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	if w>limit:
		sz=int(sz*limit/w)
		w=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	draw_string(font,Vector2(round(x-w*anchor),round(y+(font.get_ascent(sz)-font.get_descent(sz))*.5)),label,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,color)
	return w

func title(t,x,y,sz=50,col=TXT,anchor=0.0):
	return text_at(t,x,y,sz,col,anchor,true)

func line(a,b,c=EDGE,w=2):
	draw_line(a,b,c,w,true)

func poly(pts,c):
	draw_colored_polygon(PackedVector2Array(pts),c)

func zone(action,x,y,w,h):
	var r=Rect2(x,y,w,h)
	hotspots.append([action,r])
	return pressed==action or r.has_point(mouse)

func at(pos):
	for j in range(hotspots.size()-1,-1,-1):
		if hotspots[j][1].has_point(pos):return hotspots[j][0]
	return ""

func arrow(x,y,rot,c,w=8):
	var v=Vector2.from_angle(rot)*w
	var up=v.orthogonal()
	line(Vector2(x,y)-v*.45+up,Vector2(x,y)+v*.55,c,3.5)
	line(Vector2(x,y)-v*.45-up,Vector2(x,y)+v*.55,c,3.5)

func glyph(id,x,y,c=TXT):
	var q=Vector2(x,y)
	match id:
		"back","left","right":arrow(x,y,0 if id=="right" else PI,c,10)
		"pause":
			for i in [-1,1]:box(x+i*6-3,y-12,6,24,c,1)
		"play":poly([q+Vector2(-7,-11),q+Vector2(11,0),q+Vector2(-7,11)],c)
		"audio","mute":
			poly([q+Vector2(-14,-5),q+Vector2(-9,-5),q+Vector2(0,-12),q+Vector2(0,12),q+Vector2(-9,5),q+Vector2(-14,5)],c)
			if id=="audio":
				for r in [8,14]:draw_arc(q,r,-.81,.81,18,c,3,true)
			else:
				for i in [-1,1]:line(q+Vector2(5,i*5),q+Vector2(15,-i*5),c,3)
		"settings":
			draw_arc(q,9,0,TAU,26,c,4,true)
			for i in 8:
				var d=Vector2.from_angle(PI*i/4)
				line(q+d*8,q+d*14,c,5)
		"expand":
			for i in [-1,1]:
				for j in [-1,1]:
					var corner=q+Vector2(13*i,11*j)
					line(corner,corner-Vector2(0,j*9),c,3)
					line(corner,corner-Vector2(i*9,0),c,3)
		"book":
			for i in [-1,1]:
				draw_polyline(PackedVector2Array([q+Vector2(0,11),q+Vector2(13*i,8),q+Vector2(13*i,-11),q+Vector2(0,-8),q+Vector2(0,11)]),c,2.7,true)
		"cam":
			box(x-16,y-9,21,18,c,3)
			poly([q+Vector2(7,-4),q+Vector2(16,-10),q+Vector2(16,10),q+Vector2(7,4)],c)
		"field":
			draw_arc(q,13,0,TAU,32,c,2,true)
			for v in [Vector2(5,-5),Vector2(-7,1),Vector2(2,7)]:draw_circle(q+v,2.4,c)
		"close":
			for i in [-1,1]:line(q+Vector2(-9,i*9),q+Vector2(9,-i*9),c,3)
		"replay":
			draw_arc(q,12,-PI*.78,PI*1.1,30,c,3,true)
			arrow(x-5,y-9,2.65,c,6)

		"nets":
			for i in [-8,0,8]:
				line(q+Vector2(i,-10),q+Vector2(i,15),c,3)
			line(q+Vector2(-8,-14),q+Vector2(8,-14),c,3)
			draw_circle(q+Vector2(13,7),6,INK)
			draw_circle(q+Vector2(13,7),4,c)
		"shield":
			draw_polyline(PackedVector2Array([q+Vector2(-12,-10),q+Vector2(0,-15),q+Vector2(12,-10),q+Vector2(11,5),q+Vector2(0,15),q+Vector2(-11,5),q+Vector2(-12,-10)]),c,2.8,true)
			line(q+Vector2(0,-11),q+Vector2(0,10),c,2.4)
		"ground","loft":
			var r=1 if id=="ground" else -1
			var pts=PackedVector2Array()
			for j in 14:
				var f=j/13.0
				pts.append(q+Vector2(34*f-17,6+6*r*f-8*f-(1-r)*6.5*sin(PI*f)))
			draw_polyline(pts,c,2.7,true)
			draw_circle(pts[-1],5,c,true,-1,true)
			line(q+Vector2(-20,13),q+Vector2(21,13),c,2.4)
		"stats":
			for i in 3:box(x-14+10*i,y-[3,13,7][i],7,[16,26,20][i],c,2)
		"bats":
			for i in [-1,1]:
				var dir=Vector2(i,-1).normalized()
				var n=dir.orthogonal()
				line(q-dir*22,q+dir*5,c,4)
				var h=q-dir*1.25
				poly([h-n*4,h-n*6+dir*6,h-n*6+dir*23,h+n*6+dir*23,h+n*6+dir*6,h+n*4],c)
			draw_circle(q+Vector2(0,14),4.7,c,true,-1,true)
		"target":
			for r in [14,8,2]:draw_arc(q,r,0,TAU,32,c,2,true)
		"bat":
			var u=Vector2(.62,-.79)
			line(q-u*15,q,c,4)
			line(q-u*3,q+u*17,c,10)
			draw_circle(q+Vector2(10,7),4,c,true,-1,true)
		"ball":
			draw_circle(q,13,c,true,-1,true)
			for sign_i in [1,-1]:line(q+Vector2(-6+sign_i*2,-11),q+Vector2(6+sign_i*2,11),GOLD if c==INK else INK,1.7)
		"switch":
			for k in [-1,1]:
				line(q+Vector2(-13,k*6),q+Vector2(13,k*6),c,2.7)
				arrow(x+k*10,y+k*6,0 if k==1 else PI,c,5.5)
		"star":
			var star=[]
			for i in 10:star.append(q+Vector2.from_angle(TAU*i/10-PI*.5)*(15 if i%2==0 else 7))
			poly(star,c)
		"speed":
			draw_arc(q+Vector2(0,6),14,PI,TAU,26,c,3,true)
			line(q+Vector2(0,7),q+Vector2(9,-6),c,3)
			draw_circle(q+Vector2(0,7),3.4,c,true,-1,true)

func grad(x,y,w,h,top,bottom,tilt=0.0,horizontal=false):
	if w<=0 or h<=0:return
	var shape=PackedVector2Array([Vector2(x+tilt,y),Vector2(x+w,y),Vector2(x+w-tilt,y+h),Vector2(x,y+h)])
	var colors=PackedColorArray([top,bottom,bottom,top] if horizontal else [top,top,bottom,bottom])
	draw_polygon(shape,colors)

func rail(x,y,w,h,top,bottom,border,slant=10):
	grad(x,y,w,h,top,bottom,slant)
	if border.a>0:
		var pts=PackedVector2Array([Vector2(x+slant,y),Vector2(x+w,y),Vector2(x+w-slant,y+h),Vector2(x,y+h),Vector2(x+slant,y)])
		draw_polyline(pts,border,1.65,true)

func disc(p,r,top,bottom,edge,thickness=2.0):
	var points=PackedVector2Array()
	var cols=PackedColorArray()
	for i in 48:
		var v=Vector2.from_angle(i*TAU/48)
		points.append(p+v*r)
		cols.append(top.lerp(bottom,v.y*.5+.5))
	draw_polygon(points,cols)
	draw_arc(p,r,0,TAU,60,edge,thickness,true)

func icon_btn(key,id,x,y,wh=60):
	var half=wh*.5
	var hover=zone(key,x-3,y-3,wh+6,wh+6)
	var p=Vector2(x,y)+Vector2.ONE*half
	disc(p,half,Color("335783") if hover else Color("193461f9"),Color("05132eef"),CYAN if hover else Color("aecfff8a"),1.6)
	glyph(id,p.x,p.y,GOLD if hover else TXT)

func btn(key,t,x,y,w,h=60,mode=0,sz=22):
	var hover=zone(key,x,y,w,h)
	var top=[Color("173759ec"),Color("ffe76b"),Color("1a3b69ef"),GLASS,CORAL][mode]
	var bottom=[Color("091a37f9"),Color("ffac16"),Color("0e2451fb"),FOG,Color("fc5241")][mode]
	if hover:top=top.lightened(.2)
	rail(x,y,w,h,top,bottom,Color("ffdf70") if mode==1 else (CYAN if hover else Color("83acdf80")),minf(10,h*.15))
	text_at(t,x+w*.5,y+h*.5,sz,INK if mode in [1,4] else TXT,.5,false,w-17)

func cta(key,t,x,y,w,h=72,icon=""):
	var hover=zone(key,x,y,w,h)
	var slope=round(h*.21)
	grad(x,y+4,w,h,Color("dd9315"),Color("bf6103"),slope)
	rail(x,y,w,h,Color("ffffaa") if hover else Color("ffe75b"),Color("ffb812") if hover else Color("ffa911"),Color("fff495"),slope)
	grad(x+slope*.5,y,w-slope*.5,h*.45,Color("ffffff41"),EMPTY,slope*.5)
	var left=x+31
	if icon!="":
		draw_set_transform(offset+Vector2(x+52,y+h*.5),0,Vector2.ONE*1.18)
		glyph(icon,0,0,INK)
		draw_set_transform(offset)
		line(Vector2(x+93,y+13),Vector2(x+81,y+h-13),Color("4029004c"),2)
		left=x+109
	text_at(t,left,y+h*.5-1,round(h*.51),INK,0,true,x+w-left-87)
	for i in 3:
		var cx=x+w-76+i*14
		var cy=y+h*.5
		var c=Color(INK,.22+i*.37)
		var dh=minf(15,h*.205)
		poly([Vector2(cx-5,cy-dh),Vector2(cx+2,cy-dh),Vector2(cx+12,cy),Vector2(cx-4,cy+dh),Vector2(cx-12,cy+dh),Vector2(cx+4,cy)],c)

func segments(prefix,options,chosen,x,y,w,h=55,sz=21):
	var d=float(w)/options.size()
	for i in options.size():
		var key=prefix+str(i)
		var hover=zone(key,x+d*i,y,d,h)
		var tx=x+d*i
		var sel=chosen==i
		var upper=Color("1a6cf3") if sel else (Color("254879") if hover else Color("11264bea"))
		var lower=Color("1241a2") if sel else Color("061630f5")
		rail(tx,y,d+4,h,upper,lower,Color("90dfff") if sel else Color("41618a"),8)
		if sel:line(Vector2(tx+1,y+h-1),Vector2(tx+d-4,y+h-1),CYAN,3)
		text_at(options[i],tx+d*.5,y+h*.5-1,sz,TXT if sel or hover else SUB,.5,false,d-15)

func wallpaper(dim=false):
	var tex=ARENA if dim else COVER
	var scale_k=maxf(size.x/tex.get_width(),size.y/tex.get_height())
	var frame=tex.get_size()*scale_k
	var shift=.43 if !dim else .5
	var rect=Rect2(-offset+(size-frame)*Vector2(shift,.21),frame)
	draw_texture_rect(tex,rect,false)
	if dim:
		draw_rect(Rect2(-offset,size),Color("00133fb5"))
		grad(-offset.x,190,size.x,size.y*.8,Color("02112a0a"),Color("040e24f7"))
	else:
		grad(-offset.x,-offset.y,size.x*.58,size.y,Color("010b20aa"),Color("01102b00"),0,true)
		grad(-offset.x,size.y*.77-offset.y,size.x,size.y*.23,Color("00113200"),Color("020d24ba"))

func header(name,sub="",back="back"):
	grad(-offset.x,-offset.y,size.x,offset.y+100,Color("020d27"),Color("06143468"))
	# Keep the original arrow position, with a wider labelled target
	# that remains usable beside a phone's screen cutout in landscape.
	var hover=zone(back,44,3,195,91)
	rail(65,15,156,65,Color("235286") if hover else Color("153b69"),Color("081d3a"),CYAN if hover else EDGE,10)
	glyph("back",97,48,GOLD)
	text_at("BACK",159,47,25,TXT,.5,true)
	title(name,253,48,47)
	if sub!="":text_at(sub,1209,52,21,SUB,1)
	line(Vector2(66,95),Vector2(1214,95),Color("9cbded60"),1.6)
	line(Vector2(66,95),Vector2(222,95),GOLD,3)
	for i in 3:line(Vector2(224+9*i,100),Vector2(230+9*i,90),GOLD,3)

func brand(x,y,ds=1.0):
	draw_texture_rect(LOGO,Rect2(x-130*ds,y-36.5*ds,260*ds,73*ds),false)

func team_crest(team,x,y,ds):
	var id=team.code.to_lower()
	if !crests.has(id):
		var path="res://art/crest_"+id+".png"
		if !ResourceLoader.exists(path):
			draw_circle(Vector2(x,y),47*ds,Color(team.primary))
			return
		crests[id]=load(path)
	var d=ds*120.0
	draw_texture_rect(crests[id],Rect2(x-d*.5+1,y-d*.5+4,d,d),false,Color("00071e99"))
	draw_texture_rect(crests[id],Rect2(x-d*.5,y-d*.5,d,d),false)
