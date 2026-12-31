extends "res://scripts/paint.gd"
const GAME=preload("res://scripts/play.gd")
const DURATIONS=[1,2,5,10,20]
const PITCHES=["Balanced","Dry","Green"]
var save_path:="user://quickmatch.json"
var preferences_path:="user://preferences.cfg"
const TIPS=[
	["01   /   BATTING","Drag to aim. Drag farther for power. Select footwork before the run-up.","Tap Play Ball. Tap Ground, Loft or Defend as the white marker","enters the green zone. A late or early swing can find an edge."],
	["02   /   RUNNING","After contact tap Run, then Next to queue a second run.","Cancel removes a queued run or sends both batters back.","Dive near the crease to beat the throw. Boundaries score automatically."],
	["03   /   BOWLING","Drag on the pitch or map. Pick a delivery and adjust power.","Tap Bowl, then Release when the marker reaches the green zone.","Change bowler between overs. Reposition fielders using Field."]]
var page:="home":
	set(value):
		if value==page:return
		page=value
		# A press can change screens before the next draw. Do not let a
		# second touch activate the old screen or drag its controls.
		clear_input()
		if is_node_ready():
			sound.stadium(page=="play")
			sync_web_panel()
			queue_redraw()
var panel_parent:="home"
var g
var m
var sound
var home=0
var away=1
var length=0
var difficulty=1
var pitch=0
var night=false
var muted=false
var gentle:=true
var camera=0
var xi=range(15)
var swap=-1
var won=false
var ai_bats=false
var called=false
var coin=""
var first_card=false
var from_pause=false
var saved_game={}
var custom=[]
var hint=""
var hold={}
var field_backup=[]
var marker=-1
var touch_seen=-10000
var target_area=Rect2(96,232,174,248)
var compass=Vector2(185,407)
var map=Vector2(564,327)
var field_scale=3.02
var quality=1
var started=false
var picked_side=0
var practice=false
var practice_batting=true
var flip_at=-10.0
var history=[]
var history_recorded=false
var transition=0.0
var last_page=""
var last_state=""
var result_time=0.0
var offline_badge="OFFLINE"
var cache_check=0.0
var can_expand=false
const PANEL_ENTRY := "crease-xi-menu"
var web_history
var web_back_callback
var closing_panel := false

func _ready():
	if OS.has_feature("web"):
		offline_badge="CHECKING CACHE"
		can_expand=bool(JavaScriptBridge.eval("!!document.fullscreenEnabled"))
		# Leave the host's history alone when embedded in another page.
		if JavaScriptBridge.eval("window === window.top"):
			web_history=JavaScriptBridge.get_interface("history")
			web_back_callback=JavaScriptBridge.create_callback(on_web_back)
			JavaScriptBridge.get_interface("window").addEventListener("popstate",web_back_callback)
			sync_web_panel()
	var config=ConfigFile.new()
	config.load(preferences_path)
	history=config.get_value("user","history",[])
	muted=config.get_value("user","mute",false)
	gentle=config.get_value("user","gentle",true)
	camera=config.get_value("user","camera",0)
	custom=config.get_value("user","field",[])
	quality=config.get_value("user","quality",2 if OS.has_feature("web") else 1)
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	apply_quality()
	read_save()
	sound=preload("res://scripts/sound.gd").new()
	add_child(sound)
	sound.enable(!muted,gentle)
	new_world()
	get_viewport().size_changed.connect(refresh)
	refresh()
	set_process(true)

func has_panel() -> bool:
	return page in ["setup","practice","history","picker","squad","toss","settings","help","field","bowlers"] or (page=="card" and from_pause)

# One same-document entry while menus are open lets Safari Back dismiss
# them. UI navigation removes its entry without firing Back a second time.
func sync_web_panel():
	if web_history==null or closing_panel:return
	var entry=str(web_history.state)==PANEL_ENTRY
	if has_panel() and !entry:
		web_history.pushState(PANEL_ENTRY,"")
	elif !has_panel() and entry:
		closing_panel=true
		web_history.back()

func on_web_back(_args):
	if closing_panel:
		closing_panel=false
		sync_web_panel()
	elif has_panel() and str(web_history.state)!=PANEL_ENTRY:
		action("back")

func clear_input():
	hotspots.clear()
	hold.clear()
	pressed=""
	marker=-1

func refresh():
	clear_input()
	offset=(size-Vector2(1280,600))*.5
	queue_redraw()

func prefs():
	var config=ConfigFile.new()
	config.set_value("user","history",history)
	config.set_value("user","mute",muted)
	config.set_value("user","gentle",gentle)
	config.set_value("user","camera",camera)
	config.set_value("user","field",custom)
	config.set_value("user","quality",quality)
	config.save(preferences_path)
	sound.enable(!muted,gentle)

func new_world():
	if g!=null:
		remove_child(g)
		g.queue_free()
	g=GAME.new()
	m=g.m
	add_child(g)
	g.saved.connect(write_save)
	g.effect.connect(sound.play)
	started=false

func read_save():
	saved_game={}
	for path in [save_path,save_path+".bak"]:
		if FileAccess.file_exists(path):
			var d=JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary and d.has_all(["match","pitch","difficulty","night","field"]) and d.match is Dictionary:
				var check=preload("res://scripts/match.gd").new()
				if typeof(d.pitch) in [TYPE_FLOAT,TYPE_INT] and typeof(d.difficulty) in [TYPE_FLOAT,TYPE_INT] and int(d.pitch) in [0,1,2] and int(d.difficulty) in [0,1,2] and d.field is Array and check.restore(d.match.duplicate(true)):
					saved_game=d
					break

func write_save():
	if practice:return
	if m.s.status=="done" and !history_recorded:
		history_recorded=true
		var rows=[]
		for card in [m.s.first,m.s]:
			rows.append([card.bat_team,card.runs,card.wickets])
		history.push_front({"teams":rows,"result":m.s.result,"overs":m.s.overs})
		history.resize(mini(history.size(),5))
		prefs()
	var positions=[]
	var side=-1 if m.batter(m.s.striker).left else 1
	for v in g.field:positions.append([v.x*g.play_side*side,v.y])
	saved_game={"match":m.s.duplicate(true),"pitch":pitch,"difficulty":difficulty,"night":night,"field":positions}
	var f=FileAccess.open(save_path+".tmp",FileAccess.WRITE)
	if !f:
		push_warning("Could not save match")
		return
	f.store_string(JSON.stringify(saved_game))
	f.close()
	if FileAccess.file_exists(save_path):DirAccess.rename_absolute(save_path,save_path+".bak")
	DirAccess.rename_absolute(save_path+".tmp",save_path)

func start_game(user_bats,resume=false,training=false):
	practice=training
	practice_batting=user_bats
	history_recorded=false
	if started:new_world()
	if resume:
		if !m.restore(saved_game.match):return
		home=m.s.home
		away=m.s.away
		length=DURATIONS.find(m.s.overs)
		difficulty=int(saved_game.difficulty)
		night=saved_game.night
		pitch=int(saved_game.pitch)
	else:
		m.start(home,away,1 if training else DURATIONS[length],user_bats,xi.slice(0,11))
	g.difficulty=difficulty
	g.pitch=PITCHES[pitch]
	g.night=night
	g.view=camera
	g.build()
	if resume and saved_game.field.size()==9 and !m.batting():
		for i in 9:
			var p=saved_game.field[i]
			g.field[i]=Vector2(p[0],p[1])
		g.restrict_field()
		g.reset_poses()
	started=true
	if resume:
		xi=m.s.xi.duplicate()
		for idx in 15:
			if !xi.has(idx):xi.append(idx)
	else:write_save()
	page="play" if m.s.status=="play" else "card"
	from_pause=false
	first_card=false

func _notification(what):
	if !is_node_ready():return
	if what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if page=="home" and OS.has_feature("android"):get_tree().quit()
		else:action("back")
	elif what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		if page=="play":page="pause"
		clear_input()
		queue_redraw()

func _process(delta):
	elapsed+=delta
	if page!=last_page:
		transition=0
		last_page=page
	if transition<.25 or page in ["home","toss","practice"]:
		transition+=delta
		queue_redraw()
	if page=="play":
		if g.state!=last_state:
			result_time=0
			last_state=g.state
		result_time+=delta
	if OS.has_feature("web") and page=="home" and offline_badge!="OFFLINE READY":
		cache_check-=delta
		if cache_check<=0.0:
			cache_check=1.25
			var status=JavaScriptBridge.eval("('serviceWorker' in navigator) && navigator.serviceWorker.controller?.scriptURL === new URL('index.service.worker.js', location.href).href")
			offline_badge="OFFLINE READY" if status else "WEB PREVIEW"
			queue_redraw()
	if page=="play" and size.x>size.y:
		g.advance(delta)
		queue_redraw()

func _draw():
	draw_set_transform(offset)
	hotspots.clear()
	if size.y>size.x:
		draw_rect(Rect2(-offset,size),INK)
		brand(640,121,1.7)
		title("ROTATE YOUR PHONE",640,265,80,TXT,.5)
		text_at("Play Crease XI in landscape",640,363,39,SUB,.5)
		return
	if page=="pause":
		draw_rect(Rect2(-offset,size),Color("020f29dd"))
	elif page!="play":wallpaper(page!="home")
	match page:
		"home":draw_home()
		"practice":draw_practice()
		"history":draw_history()
		"picker":draw_picker()
		"setup":draw_setup()
		"squad":draw_squad()
		"toss":draw_toss()
		"help","settings":draw_settings()
		"play":draw_play()
		"pause":draw_pause()
		"field":draw_field()
		"bowlers":draw_bowlers()
		"card":draw_card()
	if transition<.17 and page!="play":
		draw_rect(Rect2(-offset,size),Color(INK,.48*(1-transition/.17)))

func draw_home():
	# Small warm specks move independently over the key art.
	for i in 44:
		var t=fposmod(elapsed*(.055+.018*(i%6))+i*.373,1)
		var x=425+fposmod(i*97.45,900)+55*sin(t*2+i)
		var y=580-480*t
		var a=sin(t*PI)*(.18+.07*(i%6))
		line(Vector2(x,y),Vector2(x+1.3+i%4,y-2-i%3),Color(GOLD,a),1+i%2)
	var offline=offline_badge in ["OFFLINE READY","OFFLINE"]
	draw_circle(Vector2(95,55),10,Color(GOOD,.18))
	draw_circle(Vector2(95,55),5.6,GOOD if offline else CYAN,true,-1,true)
	text_at(offline_badge,114,54,19,Color("d8e9fc"))
	var tools=[["history","stats"],["mute","mute" if muted else "audio"],["settings","settings"]]
	if can_expand:icon_btn("fullscreen","expand",1151,489,59)
	for i in tools.size():
		icon_btn(tools[i][0],tools[i][1],1151-(tools.size()-1-i)*74,27,59)
	var resume=!saved_game.is_empty() and saved_game.match.status!="done"
	var top=102 if resume else 146
	var intro=pow(clampf(1-elapsed*2.8,0,1),3)
	draw_texture_rect(LOGO,Rect2(70-intro*48,top,593,166.5),false)
	var xpos=79
	var width=514
	if resume:
		var r=saved_game.match
		var team=m.teams[int(r.bat_team)]
		var opp=m.teams[int(r.bowl_team)]
		team_crest(team,123,287,.4)
		text_at("%s   %d/%d"%[team.code,r.runs,r.wickets],158,286,24)
		text_at("v",310,286,20,SUB)
		team_crest(opp,362,287,.4)
		text_at(opp.code,398,286,24)
		text_at(ov(int(r.balls))+" ov",565,286,22,GOLD,1)
	var y=327 if resume else 356
	cta("resume" if resume else "quick","RESUME MATCH" if resume else "QUICK MATCH",xpos,y,width,85,"play" if resume else "bats")
	var actions=[["practice","nets","PRACTICE"],["help","book","HOW TO PLAY"]]
	if resume:actions.push_front(["quick","bats","NEW MATCH"])
	var w=(width-8)/actions.size()
	for i in actions.size():
		var d=actions[i]
		var x=xpos+i*w
		var hover=zone(d[0],x,y+107,w-6,71)
		rail(x,y+107,w-6,71,Color("254f91") if hover else Color("163362ee"),Color("071939f9"),Color("618bd0da"),13)
		var center=y+142
		var pad=40 if !resume else 29
		glyph(d[1],x+pad,center,CYAN if hover else TXT)
		text_at(d[2],x+pad+26,center-1,28 if !resume else 23,TXT,0,true,w-pad-46)

func matchup_card(x,y,idx):
	var team=m.teams[home if idx==0 else away]
	var base=Color(team.primary)
	var end=base.lerp(Color("040c26"),.9)
	var start=base.lerp(Color("091d42"),.28)
	var w=524
	grad(x,y,w,174,start,end,19,true)
	grad(x,y,w,174,Color("00032100"),Color("040d2a70"),19)
	for i in 4:
		var z=x+45+i*28
		poly([Vector2(z,y+173),Vector2(z+16,y+173),Vector2(z+131,y+1),Vector2(z+117,y+1)],Color("ffffff15"))
	rail(x,y,w,174,EMPTY,EMPTY,base.lightened(.38),19)
	for i in 2:
		var key="team"+str(idx)+str(i)
		var a=x+17+i*442
		icon_btn(key,"right" if i else "left",a,y+62,49)
	zone("pick"+str(idx),x+70,y,w-140,174)
	team_crest(team,x+141,y+84,1.16)
	text_at("YOUR TEAM" if idx==0 else "OPPONENT",x+229,y+37,18,Color("d6e7fe"))
	title(team.code,x+225,y+81,58)
	text_at(team.name,x+228,y+135,20,TXT,0,false,219)

func draw_setup():
	header("QUICK MATCH","Choose your teams and match conditions")
	for j in 2:matchup_card(61+j*632,114,j)
	title("VS",640,198,43,GOLD,.5)
	for i in 4:
		var x=64+(i%2)*614
		var y=314+(i/2)*98
		text_at(["OVERS","DIFFICULTY","PITCH","LIGHTING"][i],x+4,y,18,Color("d4e6ff"))
		segments(["overs","diff","pitch","night"][i],[DURATIONS,["Easy","Pro","Expert"],PITCHES,["Day","Night"]][i],[length,difficulty,pitch,int(night)][i],x,y+19,532,55,22)
	btn("squad","EDIT PLAYING XI",64,511,285,61)
	if !saved_game.is_empty() and saved_game.match.status!="done":
		text_at("A new match replaces your saved match",382,541,19,SUB)
	cta("toss","COIN TOSS",867,506,345,67)

func draw_picker():
	header("YOUR TEAM" if picked_side==0 else "OPPONENT","Tap a crest to select")
	for i in 10:
		var t=m.teams[i]
		var x=61+(i%5)*233
		var y=115+(i/5)*227
		var selected=i==(home if picked_side==0 else away)
		var blocked=i==(home if picked_side==1 else away)
		var hover=zone("club"+str(i),x,y,218,214) if !blocked else false
		var c=Color(t.primary)
		rail(x,y,218,214,c.lerp(INK,.49),FOG,GOLD if selected else (CYAN if hover else Color("6693d995")),10)
		team_crest(t,x+109,y+76,1.06)
		title(t.code,x+109,y+160,34,GOLD if selected else TXT,.5)
		text_at(t.name,x+109,y+189,19,SUB,.5,false,190)
		if blocked:
			grad(x,y,218,214,Color("0815319e"),Color("030719ee"),10)
			text_at("ALREADY PICKED",x+109,y+112,19,TXT,.5)

func draw_practice():
	header("PRACTICE","Six legal deliveries   /   Your match stays saved")
	for i in 2:
		var x=66+i*595
		var key="netsbat" if i==0 else "netsbowl"
		var hover=zone(key,x,130,548,280)
		var accent=Color("197bf6") if i==0 else Color("8039dd")
		rail(x,130,548,280,accent.lerp(BASE,.04 if hover else .37),FOG,accent.lightened(.3),17)
		for j in 6:
			var left=x+278+j*29
			poly([Vector2(left,132),Vector2(left+26,132),Vector2(left-76,408),Vector2(left-102,408)],Color("ffffff0b"))
		var art=preload("res://art/practice_bat.png") if i==0 else preload("res://art/practice_ball.png")
		var dy=sin(elapsed*2+i*.65)*4
		draw_texture_rect(art,Rect2(x+319,149+dy,212,212),false)
		title("BATTING" if i==0 else "BOWLING",x+47,209,59)
		text_at("Time a shot into the gaps." if i==0 else "Set your line and length.",x+49,267,23,TXT,0,false,275)
		cta(key,"START",x+40,314,252,63)
	text_at("DIFFICULTY",85,468,19,SUB)
	segments("diff",["Easy","Pro","Expert"],difficulty,80,490,524,64,22)
	text_at("LIGHTING",680,468,19,SUB)
	segments("night",["Day","Night"],int(night),677,490,517,64,22)

func draw_history():
	header("MATCH HISTORY","Last 5 matches   /   On this device")
	if history.is_empty():
		title("YOUR FIRST MATCH AWAITS",640,242,57,TXT,.5)
		text_at("Completed Quick Matches will appear here.",640,315,25,SUB,.5)
		cta("quick","QUICK MATCH",448,394,384)
	for i in history.size():
		var rec=history[i]
		var y=115+90*i
		rail(70,y,1140,79,Color("143467eb"),Color("061634f5"),Color("5278a5a7"),12)
		for j in 2:
			var x=122+j*288
			var row=rec.teams[j]
			var t=m.teams[row[0]]
			team_crest(t,x,y+39,.53)
			text_at("%s   %d/%d"%[t.code,row[1],row[2]],x+47,y+39,24)
		text_at("v",348,y+39,20,SUB)
		text_at(rec.result,671,y+39,24,GOLD,0,false,360)
		text_at(str(rec.overs)+(" over" if rec.overs==1 else " overs"),1170,y+39,20,SUB,1)

func draw_squad():
	header("PLAYING XI","Tap two players to swap them")
	for i in 15:
		var x=66+385*(i/5)
		var y=141+76*(i%5)
		var p=m.teams[home].players[xi[i]]
		if i%5==0:text_at("ORDER       PLAYER                               BAT     BWL",x,y-17,16,SUB)
		var hover=zone("swap"+str(i),x,y,369,67)
		box(x,y,369,67,SKY if hover else BASE,8,LIME if i==swap else EMPTY)
		text_at("%02d"%(i+1) if i<11 else "SUB",x+35,y+34,19,LIME if i<11 else CORAL,.5)
		text_at(p.name,x+72,y+22,22,TXT,0,false,180)
		text_at(p.role+("   /   LHB" if p.left else "   /   RHB"),x+72,y+45,15,SUB)
		text_at(p.bat,x+279,y+34,24,TXT,.5)
		text_at(p.bowl,x+336,y+34,24,TXT,.5)
	cta("back","DONE",925,519,283,60)

func draw_toss():
	header("COIN TOSS","%s   v   %s"%[m.teams[home].code,m.teams[away].code])
	for i in 2:
		var x=250+i*780
		var team=m.teams[home if i==0 else away]
		team_crest(team,x,256,1.53)
		title(team.code,x,378,45,TXT,.5)
	var t=clampf((elapsed-flip_at)/.87,0,1) if called else 0.0
	var jump=-71*sin(t*PI)
	var turn=cos(t*PI*6)
	var k=Vector2(1,maxf(.09,abs(turn)))
	draw_set_transform(offset+Vector2(640,241+jump),sin(t*TAU)*.25,k)
	var gold=Color("ffba14")
	var coin_ink=Color("74370a")
	for i in 3:draw_circle(Vector2(0,7-i*3),91,Color("96550a") if i%2==0 else gold,true,-1,true)
	disc(Vector2.ZERO,89,Color("fff6a1"),Color("f69c0e"),Color("ffefa5"),3)
	draw_arc(Vector2.ZERO,76,0,TAU,64,Color("ae5f10"),3,true)
	draw_arc(Vector2(0,2),74,0,TAU,64,Color("ffefa9"),2,true)
	for i in 48:
		var v=Vector2.from_angle(TAU*i/48)
		line(v*80,v*85,Color("a8530f"),2)
	title(("H" if coin=="HEADS" else "T") if called and turn>0 else "XI",0,-5,110,coin_ink,.5)
	draw_set_transform(offset)
	title(coin if called and t>=1 else ("IN THE AIR" if called else "CALL THE TOSS"),640,384,45,GOLD,.5)
	if called and t<1:return
	var msg="Heads or tails?"
	if called:
		msg="You won the toss. Choose your innings." if won else (m.teams[away].code+" won and chose to "+("bat" if ai_bats else "bowl")+".")
	text_at(msg,640,438,25,TXT,.5)
	if !called:
		btn("heads","HEADS",350,483,278,74,1,26)
		btn("tails","TAILS",652,483,278,74,2,26)
	elif won:
		btn("bat","BAT FIRST",350,483,278,74,1,25)
		btn("bowl","BOWL FIRST",652,483,278,74,2,25)
	else:cta("start","START MATCH",447,483,386)

func draw_settings():
	if page=="help":
		header("HOW TO PLAY","TOUCH CONTROLS")
		for i in 3:
			var y=124+i*143
			box(66,y,1147,131,BASE)
			title(TIPS[i][0],94,y+64,34,LIME)
			for j in 3:text_at(TIPS[i][j+1],415,y+32+j*33,22,TXT,0,false,770)
		return
	header("SETTINGS")
	for i in 3:
		var y=136+i*120
		text_at(["Game sound","Batting camera","Frame limit" if OS.has_feature("web") else "Graphics"][i],99,y+32,27)
		var audio_mode=2 if muted else int(!gentle)
		segments(["audio","angle","quality"][i],[["Gentle","Standard","Off"],["End on","Close","Broadcast"],(["30 fps","45 fps","60 fps"] if OS.has_feature("web") else ["Low","Standard","High"])][i],[audio_mode,camera,quality][i],478,y,699,66,23)
	text_at("Changes are saved on this device.",100,523,22,SUB)
	cta("back","DONE",905,487,275,72)

func draw_pause():
	title("MATCH PAUSED",640,114,63,TXT,.5)
	cta("continue","RESUME",421,186,438)
	btn("scorecard","SCORECARD",425,277,430,60)
	btn("settings","SETTINGS",425,347,430,60)
	btn("help","HOW TO PLAY",425,417,430,60)
	btn("menu","EXIT PRACTICE" if practice else "SAVE & EXIT",425,487,430,60)
	if !practice:text_at("Resumes from the last completed delivery",640,570,17,SUB,.5)

func ov(balls):return "%d.%d"%[int(balls)/6,int(balls)%6]

func draw_card():
	var s=m.s
	var c=s.first if first_card and !s.first.is_empty() else s
	var paused=from_pause
	var bat=m.teams[c.bat_team]
	var bowl=m.teams[c.bowl_team]
	var heading="SCORECARD" if paused else ("INNINGS BREAK" if s.status=="break" else "MATCH RESULT")
	title("PRACTICE REPORT" if practice and !paused else heading,67,48,46)
	if s.innings==2:segments("card",["1st innings","2nd innings"],0 if first_card else 1,425,21,385,55)
	var score="%s   %d/%d"%[bat.code,c.runs,c.wickets]
	team_crest(bat,911,49,.63)
	text_at(score,970,42,44,GOLD,0,true,257)
	text_at("%s overs     /     %d extras"%[ov(c.balls),c.extras],971,77,18,SUB)
	rail(64,101,648,39,Color("175cbb"),Color("0c3b84"),Color("5b9cec"),6)
	rail(738,101,476,39,Color("164485"),Color("102757"),Color("5685b3"),6)
	title("BATTING",82,120,22)
	title("BOWLING",756,120,22)
	text_at(bowl.code,864,121,18,CYAN)
	for j in 4:text_at(["R","B","4s","6s"][j],511+55*j,120,18,TXT,.5)
	for j in 3:text_at(["OV","R","W"][j],1030+72*j,120,18,TXT,.5)
	var used=0
	for i in 11:
		var p=bat.players[c.bat_xi[i]]
		var b=c.bat_stats[i]
		var y=156+i*29
		box(65,y-15,646,29,GLASS if i%2==0 else FOG,0)
		var desc=b.out
		var active=desc=="" and i in [c.striker,c.partner]
		if desc=="":desc="not out" if active or b.balls>0 else "–"
		if active:box(65,y-14,4,27,GOLD,0)
		text_at(p.name,82,y,19,TXT if desc!="–" else SUB)
		text_at(desc,298,y,17,GOOD if active else SUB,0,false,174)
		for j in 4:text_at([b.runs,b.balls,b.fours,b.sixes][j],511+55*j,y,19,GOLD if j==0 and b.runs>0 else SUB,.5)
		var d=c.bowl_stats[i]
		if d.balls+d.runs+d.wickets>0 or (c.bowler==i and c.balls==0):
			var z=156+used*29
			box(739,z-15,474,29,GLASS if used%2==0 else FOG,0)
			text_at(bowl.players[c.bowl_xi[i]].name,756,z,19)
			for j in 3:text_at([ov(d.balls),d.runs,d.wickets][j],1030+72*j,z,19,GOLD if j==2 and d.wickets>0 else SUB,.5)
			used+=1
	if used<=7:
		rail(740,365,473,94,Color("153365e8"),FOG,Color("46669fbf"))
		var rate=6.*c.runs/maxi(1,c.balls)
		var boundaries=0
		for stats in c.bat_stats:boundaries+=stats.fours+stats.sixes
		for j in 3:
			var x=820+155*j
			title(["%.2f"%rate,str(boundaries),str(c.extras)][j],x,398,35,GOLD,.5)
			text_at(["RUN RATE","BOUNDARIES","EXTRAS"][j],x,433,17,SUB,.5)
	var msg=s.result if s.status=="done" else ("Target  %d  •  %s to chase"%[s.runs+1,m.bowl_team().code] if s.status=="break" else "Match in progress")
	if practice and !paused:msg="Over complete    /    %d runs    /    %d wickets"%[s.runs,s.wickets]
	line(Vector2(65,479),Vector2(1213,479),Color("99c4ff77"))
	text_at(msg,70,516 if s.status=="done" else 533,30,GOLD,0,false,660)
	if s.status=="done":
		glyph("star",83,557,GOLD)
		text_at("Player of the match    /    "+m.mvp(),110,557,21,TXT)
	if paused:btn("back","BACK",904,499,301,64)
	elif practice:
		btn("menu","MAIN MENU",749,501,207,65)
		cta("repeat","RETRY",969,499,242,65)
	elif s.status=="break":cta("chase","NEXT INNINGS",855,499,355)
	else:
		btn("menu","MAIN MENU",726,501,207,65)
		cta("again","REMATCH",951,499,260,65)

func draw_play():
	var s=m.s
	grad(-offset.x,-offset.y,size.x,135+offset.y,Color("010d26a8"),Color("010d2600"))
	if g.state=="replay":
		rail(62,24,227,55,Color("e03936"),Color("941e2a"),Color("ff8e8e"))
		glyph("replay",98,51)
		title("REPLAY   0.44×",127,49,29)
		grad(-offset.x,422,size.x,180+offset.y,Color("02091300"),Color("000d22db"))
		segments("replaycam",["Ball cam","Side on"],g.replay_angle,879,25,332,54,20)
		btn("stop","END REPLAY",977,486,231,68,1)
		icon_btn("freeze","play" if g.replay_paused else "pause",62,491,67)
		zone("scrub",144,481,807,82)
		var t=clampf(g.replay_time*30/maxf(1,g.replay.size()-1),0,1)
		box(166,522,760,6,FOG,3)
		box(166,522,760*t,6,GOLD,3)
		draw_circle(Vector2(166+760*t,525),9,TXT,true,-1,true)
		return
	score_bar(s)
	if g.state=="result":
		draw_outcome(s)
		return
	if g.state in ["live","return","delivery","miss"] and g.ball.visible and !g.cam.is_position_behind(g.ball.position):
		draw_tracking()
	if g.state in ["live","return"]:
		draw_running()
	elif m.batting():draw_bat()
	else:draw_bowl()

func score_bar(s):
	var bat=m.bat_team()
	var bowling=m.bowl_team()
	var hue=Color(bat.primary).lerp(INK,.22)
	var on_right=m.batting() and g.state=="ready"
	var innings="PRACTICE" if practice else ("1ST INNINGS" if s.innings==1 else "2ND INNINGS")
	var chase="Need %d off %d"%[maxi(0,s.target-s.runs),maxi(0,s.overs*6-s.balls)] if s.innings==2 else innings
	if s.free_hit:chase="FREE HIT"
	rail(63,26,379,61,Color("12305cf4"),Color("071736f7"),Color("759ed3ad"),13)
	grad(64,26,127,61,hue,Color("0920425f"),13,true)
	team_crest(bat,102,54,.54)
	text_at(bat.code,143,53,33,TXT,0,true,67)
	text_at("%d/%d"%[s.runs,s.wickets],218,51,39,GOLD,0,true,79)
	line(Vector2(311,38),Vector2(303,74),Color("a7c5e673"))
	text_at("%s / %d"%[ov(s.balls),s.overs],365,46,22,TXT,.5)
	text_at("OVERS",363,69,14,SUB,.5)
	rail(70,87,356,37,Color("06152de6"),Color("081635ef"),Color("607da68c"),8)
	text_at(chase,86,104,17,GOLD if s.free_hit else TXT,0,false,137)
	for i in 6:
		var c=Vector2(242+29*i,105)
		if i<s.recent.size():
			var mark=s.recent[i]
			var col=GOLD if mark in ["4","6"] else (CORAL if mark=="W" or "+W" in mark else SKY)
			draw_circle(c,12,col,true,-1,true)
			text_at(mark,c.x,c.y,15,TXT if col==SKY else INK,.5,false,23)
		else:draw_arc(c,9,0,TAU,18,Color("7699bf88"),1.4,true)
	if m.powerplay() and !practice:
		rail(75,128,115,26,Color("075edb"),Color("0c3f91"),Color("8cb8ffc0"),6)
		text_at("POWERPLAY",132,141,15,TXT,.5)
	icon_btn("pause","pause",1158,24,61)
	if on_right:icon_btn("cyclecam","cam",1084,24,61)
	if g.state=="result":return
	var x=748 if on_right else 815
	rail(x,24,315,74,Color("10294dee"),Color("071630ef"),Color("6594c3a5"),12)
	glyph("bat",x+34,44,GOLD)
	glyph("ball",x+29,80,Color(bowling.primary).lightened(.45))
	text_at(m.batter(s.striker).name,x+58,44,21,TXT,0,false,152)
	var b=s.bat_stats[s.striker]
	text_at("%d  (%d)"%[b.runs,b.balls],x+291,44,21,GOLD,1,false,77)
	text_at(m.bowler(s.bowler).name,x+58,79,19,SUB,0,false,152)
	var rate="%d km/h"%int(g.speed) if g.state in ["delivery","live","return","miss"] else bowling.code
	text_at(rate,x+285,79,18,TXT,1)

func draw_tracking():
	var a=g.cam.unproject_position(g.ball.position)-offset
	var is_pitch=g.state=="delivery"
	var previous:Vector2=a
	var count=mini(6,g.replay.size())
	for i in count:
		var pos=g.replay[-1-i][0]
		if g.cam.is_position_behind(pos):break
		var point=g.cam.unproject_position(pos)-offset
		if point.distance_to(previous)>100:break
		line(previous,point,Color("fff6ad",.76-.12*i),6.2-.89*i)
		previous=point
	var radius=10 if is_pitch else 12
	draw_circle(a,8,Color("ffdc6b48"),true,-1,true)
	draw_arc(a,radius,0,TAU,28,Color("061420c4"),3.8,true)
	draw_arc(a,radius,0,TAU,28,Color("ffdc50ec"),1.9,true)
	draw_circle(a,4.5,TXT,true,-1,true)

func draw_outcome(s):
	var wicket=g.was_out
	var boundary=g.result.begins_with("SIX") or g.result.begins_with("FOUR")
	var col=CORAL if wicket else (GOLD if boundary else TXT)
	var dx=-110*pow(1-clampf(result_time/.32,0,1),3)
	var panel=Color("9B212F") if wicket else Color("124aac")
	if boundary or wicket:
		for i in 25:
			var t=fposmod(i*.452+result_time*.4,1)
			var x=fposmod(i*73.2+138*result_time,1280)
			var y=606-485*t
			if boundary:line(Vector2(x,y),Vector2(x+3,y-6),Color(GOLD,.86*sin(t*PI)),2.7)
	grad(-offset.x,306,size.x,302+offset.y,Color("07173900"),Color("000923bd"))
	rail(300+dx,353,680,103,Color("0b2454ed"),Color("02102bfc"),Color("c4dbffc9"),22)
	grad(301+dx,353,271,103,panel,Color("06153e00"),22,true)
	line(Vector2(325+dx,354),Vector2(303+dx,454),col,6)
	text_at(g.result,640+dx,386,56,col,.5,true,593)
	text_at(g.report,640+dx,433,21,TXT,.5,false,610)
	btn("watch","REPLAY",342,479,197,74,0,23)
	cta("next","NEXT BALL" if s.status=="play" else ("SCORECARD" if s.status=="break" else "RESULT"),557,478,374,72)

func draw_running():
	if m.batting():
		cta("run","QUEUED" if g.queued else ("NEXT" if g.running else "RUN"),938,459,270,88)
		if g.running:
			btn("cancel","CANCEL",65,460,196,84,0,24)
			if g.distance>12 and !g.cancelling:btn("dive","DIVE",973,363,211,74,1,25)
	if g.contact and g.live_time<.19:return
	rail(439,480,405,81,GLASS,FOG,Color("a5c6efb0"),16)
	text_at(g.timing.to_upper(),484,504,20,GOOD if g.timing=="Perfect" else TXT)
	text_at("%d RUN%s"%[g.runs,"" if g.runs==1 else "S"],795,504,20,GOLD,1)
	box(483,533,310,6,EDGE,3)
	var t=g.distance/17.68
	box(483,533,t*310,6,GOLD,3)
	for i in [-1,1]:
		var p=Vector2(638+(155-310*t)*i,536+i*5)
		draw_circle(p,7,INK,true,-1,true)
		draw_circle(p,5,TXT if i==1 else GOLD,true,-1,true)

func draw_bat():
	# Put the meter on the open side for each stance and camera.
	var align_right=(g.play_side>0)!=(g.view==2)
	var left=583 if align_right else (330 if g.view==2 else 369)
	var active=g.state=="delivery"
	if g.state=="ready":
		rail(62,203,343,73,Color("07214dcc"),Color("04132aeb"),Color("6891b580"))
		text_at("FOOTWORK",86,221,15,CYAN)
		segments("foot",["Auto","Front","Back","Step out"],g.foot,65,236,324,48,18)
		cta("begin","PLAY BALL",left,496,301,66)
	else:
		rail(left-5,485,308,78,FOG,GLASS,Color("84acd7a0"))
		var label="Watch the bowler" if !active else "Tap a shot in the green"
		if g.style!="":label="Shot selected"
		if hint!="" and !active:label=hint
		text_at(label,left+149,509,20,TXT,.5,false,252)
		box(left+19,532,259,12,EDGE,5)
		var center=clampf(1.0-.047/maxf(.35,g.hit_at),.7,.95)
		box(left+19+259*(center-.12),532,259*minf(.22,1.12-center),12,GOOD,5)
		line(Vector2(left+19+259*center,530),Vector2(left+19+259*center,547),TXT,2)
		var frac=clampf(g.clock/maxf(.01,g.hit_at),0,1)
		draw_circle(Vector2(left+19+frac*259,538),11,TXT,true,-1,true)
		draw_circle(Vector2(left+19+frac*259,538),6,INK,true,-1,true)
	var c=compass
	zone("aim",c.x-116,c.y-116,232,232)
	disc(c,107,Color("0e214eb8"),Color("01102cdb"),Color("d0eaffbb"),1.7)
	draw_arc(c,90,0,TAU,72,Color("b0d8ff7a"),1.4,true)
	draw_arc(c,37,0,TAU,40,Color("b0d8ff62"),1.4,true)
	for i in 36:
		var u=Vector2.from_angle(PI*i/18)
		line(c+u*95,c+u*(104 if i%3==0 else 99),Color("ffffff99"),1.5)
	box(c.x-4,c.y-14,8,28,Color("e9ca9599"),1)
	var v=Vector2(sin(g.aim),-cos(g.aim))
	var knob=24+g.strength*53
	poly([c,c+v.rotated(-.23)*89,c+v*92,c+v.rotated(.23)*89],Color("ffd4714e"))
	line(c,c+v*knob,GOLD,4.5)
	draw_arc(c,107,v.angle()-.26,v.angle()+.26,18,GOLD,5,true)
	for spot in g.field:
		var pos=c+spot*1.29
		draw_circle(pos,5.8,INK,true,-1,true)
		draw_circle(pos,4.3,TXT,true,-1,true)
	disc(c+v*knob,15,Color("fff6a0"),Color("ffb314"),TXT,1.7)
	draw_circle(c,6,GOLD,true,-1,true)
	rail(62,527,248,41,GLASS,FOG,Color("87afdf99"),8)
	text_at(g.describe(g.aim*g.play_side,g.squad[0].contact_height),82,547,19,TXT,0,false,136)
	text_at(str(roundi((.5+.5*g.strength)*100))+"%",288,547,19,GOLD,1)
	for d in [["defend","DEFEND","shield",958,456,60],["loft","LOFT","loft",1086,294,64],["swing","GROUND","ground",1126,467,83]]:
		var p=Vector2(d[3],d[4])
		var r=d[5]
		var hover=zone(d[0],p.x-r,p.y-r,2*r,2*r)
		var sel=g.style==d[0] or (g.style=="" and d[0]=="swing")
		var c_top=Color("fff483") if sel else (Color("328fffec") if d[0]=="loft" else Color("1a385de3"))
		var c_bot=Color("ff9e0c") if sel else (Color("083583ef") if d[0]=="loft" else Color("03112ee8"))
		disc(p+Vector2(0,4),r+1,Color("01103095"),Color("041324ea"),Color("08152797"))
		disc(p,r,c_top.lightened(.22) if hover else c_top,c_bot,Color("fff7c5") if sel else Color("b0dfff"),2)
		draw_arc(p,r-6,0,TAU,58,Color("40290864") if sel else Color("ffffff4a"),1.7,true)
		var color=INK if sel else TXT
		glyph(d[2],p.x,p.y-18,color)
		title(d[1],p.x,p.y+17,32 if r>70 else 25,color,.5)
	if hint!="" and g.state=="ready":
		rail(left-5,434,311,48,FOG,GLASS,Color("4aaeff7d"))
		text_at(hint,left+150,458,21,TXT,.5)

func draw_bowl():
	if g.state=="meter":
		rail(357,411,535,137,Color("12325ce8"),FOG,Color("92bee2be"),17)
		text_at("Release in the green",623,450,25,TXT,.5)
		box(401,492,445,17,EDGE)
		box(401+445*.71,492,445*.14,17,GOOD,4)
		draw_circle(Vector2(401+445*g.meter,500),13,TXT,true,-1,true)
		cta("release","RELEASE",936,444,274,92)
		return
	if g.state!="ready":return
	rail(62,181,246,367,Color("123261ee"),FOG,Color("a6d4ffbc"))
	text_at("LINE & LENGTH",189,207,19,TXT,.5)
	var a=target_area
	grad(a.position.x,a.position.y,a.size.x,a.size.y,Color("dac49c"),Color("a68158"))
	zone("target",a.position.x-20,a.position.y-9,a.size.x+40,a.size.y+22)
	for i in 3:
		var y=a.position.y+80*i+38
		text_at(["FULL","GOOD","SHORT"][i],183,y,17,Color("4a371f"),.5)
		line(Vector2(a.position.x,y+36),Vector2(a.end.x,y+36),Color("ffffff80"))
	line(Vector2(183,a.position.y),Vector2(183,a.end.y),Color("ffffff66"))
	for i in [-1,0,1]:box(181+i*9,a.position.y+4,5,10,TXT,1)
	var aimpos=Vector2(183-g.mark.x*82,a.position.y+(7.8-g.mark.y)/8.5*a.size.y)
	draw_circle(aimpos,17,INK,true,-1,true)
	draw_circle(aimpos,12,GOLD,true,-1,true)
	draw_circle(aimpos,5,INK,true,-1,true)
	text_at("Drag to aim",178,515,19,CYAN,.5)
	zone("groundaim",342,140,477,281)
	var spot=g.cam.unproject_position(Vector3(g.mark.x,.05,g.mark.y))-offset
	var ring=PackedVector2Array()
	for i in 49:
		var d=Vector2.from_angle(i*TAU/48)*.52
		ring.append(g.cam.unproject_position(Vector3(g.mark.x+d.x,.055,g.mark.y+d.y))-offset)
	draw_polyline(ring,INK,6,true)
	draw_polyline(ring,GOLD,3,true)
	draw_circle(spot,5,INK,true,-1,true)
	draw_circle(spot,3,GOLD,true,-1,true)
	btn("field","FIELD",881,177,152,55)
	btn("bowlers","BOWLER",1045,177,167,55)
	rail(871,246,341,209,Color("122d58ef"),FOG,Color("92bceb9c"))
	text_at(g.CHOICES[g.kind].to_upper(),1046,288,34,GOLD,.5,true,181)
	icon_btn("kind-","left",893,263,51)
	icon_btn("kind+","right",1144,263,51)
	segments("side",["Over","Around"],int(g.around),896,325,287,44,20)
	text_at("POWER  /  SPIN",894,395,17,SUB)
	text_at("%d%%"%roundi(g.spin*100),1175,395,19,TXT,1)
	zone("power",875,391,327,64)
	box(898,419,274,9,EDGE)
	box(898,419,274*g.spin,9,GOLD)
	draw_circle(Vector2(898+274*g.spin,423),13,TXT,true,-1,true)
	cta("begin","BOWL",869,477,336,74,"ball")

func draw_field():
	header("FIELD PLACEMENT",("POWERPLAY   /   2 OUTSIDE" if m.powerplay() else "MAX 5 OUTSIDE"))
	var c=map
	var r=68*field_scale
	disc(c,r+7,Color("143568"),Color("051633"),Color("79a0d3"),2)
	disc(c,r,Color("1e955e"),Color("063d30"),Color("adffdc"),3)
	for i in 5:
		draw_arc(c,26+40*i,0,TAU,90,Color("05261730"),20,true)
	draw_arc(c,r,0,TAU,94,TXT,3,true)
	for sign_y in [-1,1]:
		var a=PI if sign_y<0 else 0.0
		draw_arc(c+Vector2(0,sign_y*10.06*field_scale),27.43*field_scale,a,a+PI,45,Color("89bda5"),2,true)
		line(c+Vector2(sign_y*27.43,-10.06)*field_scale,c+Vector2(sign_y*27.43,10.06)*field_scale,Color("89bda5"))
	box(c.x-6,c.y-31,12,62,Color("e6c586"),1)
	for p in [Vector2(0,39),Vector2(0,-28)]:draw_circle(c+p,6,TXT)
	for i in g.field.size():
		var pos=map+g.field[i]*field_scale
		var radius=13 if i!=marker else 20
		draw_circle(pos+Vector2(0,2),radius+1,Color("011533cd"),true,-1,true)
		disc(pos,radius,Color("fff480") if i!=marker else TXT,GOLD if i!=marker else CYAN,Color("42270088"),1.5)
		text_at(i+1,pos.x,pos.y,16,INK,.5)
	zone("fielder",c.x-r-10,c.y-r-10,r*2+20,r*2+20)
	for i in 3:btn("preset"+str(i),["ATTACK","BALANCED","DEFEND"][i],68,167+74*i,229,60,2)
	btn("loadfield","LOAD SAVED",68,403,229)
	btn("savefield","SAVE FIELD",68,477,229)
	var deep=0
	for pos in g.field:
		if g.outside(pos):deep+=1
	rail(836,131,369,80,Color("133870"),GLASS,Color("5385be96"))
	title("%d / %d"%[deep,2 if m.powerplay() else 5],865,170,40,GOLD)
	text_at("Outside the circle",979,170,23)
	text_at("Drag a numbered fielder.",836,259,25)
	text_at("Keeper and bowler stay fixed.",836,305,21,SUB)
	text_at("The batter is at the lower end.",836,341,21,SUB)
	text_at(hint,836,398,22,LIME,0,false,374)
	cta("apply","APPLY",838,461,366)

func draw_bowlers():
	header("SELECT BOWLER","Choose at the start of each over")
	for i in 11:
		var x=66+(i/4)*386
		var y=128+(i%4)*104
		var p=m.bowler(i)
		var b=m.s.bowl_stats[i]
		var ok=m.legal_bowlers().has(i)
		if ok:zone("bowler"+str(i),x,y,362,91)
		box(x,y,362,91,SKY if ok else BASE,9,LIME if i==m.s.bowler else EMPTY)
		text_at(p.name,x+18,y+26,23,TXT if ok else SUB)
		text_at(p.role,x+334,y+26,19,SUB,1)
		text_at("%s ov    %d / %d    •    BWL  %d"%[ov(b.balls),b.wickets,b.runs,p.bowl],x+18,y+62,19,SUB)
		if ok:text_at("PICK",x+339,y+62,17,LIME,1)

func _input(event):
	if event is InputEventKey and event.pressed and !event.echo and event.keycode==KEY_ESCAPE:
		action("back")
		return
	if size.x<size.y:return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		touch_seen=Time.get_ticks_msec()
		if event is InputEventScreenTouch:
			touch(event.index,event.position-offset,event.pressed and !event.canceled)
		else:drag(event.index,event.position-offset)
	elif event is InputEventMouse:
		# Some browsers dispatch a synthetic click after a touchscreen tap.
		if event.device==InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec()-touch_seen<450:return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			touch(-1,event.position-offset,event.pressed)
		elif event is InputEventMouseMotion:
			mouse=event.position-offset
			drag(-1,mouse)
			queue_redraw()
	elif event is InputEventKey and event.pressed and !event.echo:
		if page=="play" and event.keycode==KEY_SPACE:
			match g.state:
				"result":action("next")
				"ready":action("begin")
				"meter":action("release")
				"delivery":action("swing")
				"live","return":action("run")

func touch(idx,p,down):
	if !down:
		if hold.get(idx)=="fielder":marker=-1
		hold.erase(idx)
		pressed=""
		queue_redraw()
		return
	var key=at(p)
	hold[idx]=key
	pressed=key
	if key=="fielder":
		var nearest=30.0
		marker=-1
		for i in 9:
			var dist=(map+g.field[i]*field_scale).distance_to(p)
			if dist<nearest:
				marker=i
				nearest=dist
	if key in ["scrub","aim","power","target","groundaim","fielder"]:drag(idx,p)
	elif key!="":
		action(key)
		queue_redraw()

func drag(idx,p):
	if !hold.has(idx) or page not in ["play","field"]:return
	match hold[idx]:
		"scrub":
			g.replay_paused=true
			g.seek_replay((p.x-166)/760*(g.replay.size()-1)/30.0)
		"aim":
			if g.style!="" or g.state not in ["ready","runup","delivery"]:return
			if p.distance_to(compass)>7:g.aim=(p-compass).angle()+PI*.5
			g.aim=wrapf(g.aim,-PI,PI)
			g.strength=clampf(p.distance_to(compass)/81,.08,1)
		"power":g.spin=clampf((p.x-898)/274,.1,1)
		"groundaim":
			if page=="play" and g.state=="ready":
				var ray=g.cam.project_ray_normal(p+offset)
				if ray.y<-.01:
					var point=g.cam.position-ray*g.cam.position.y/ray.y
					g.mark=Vector2(clampf(point.x,-1.06,1.06),clampf(point.z,-.7,7.8))
					if g.kind==3:g.mark.y=7.38
					if g.kind==4:g.mark.y=-.25
		"target":
			g.mark=Vector2(clampf((183-p.x)/82,-1.06,1.06),clampf(7.8-(p.y-target_area.position.y)/target_area.size.y*8.5,-.7,7.8))
			if g.kind==3:g.mark.y=7.38
			if g.kind==4:g.mark.y=-.25
		"fielder":
			if marker>=0:
				hint="" if g.place_field(marker,(p-map)/field_scale) else "Outside limits or too close"
	queue_redraw()

func leave_match():
	practice=false
	new_world()
	page="home"

func action(key:String):
	if key in ["settings","help"] and page not in ["home","pause"]:return
	if key=="back" and page=="home":return
	if key not in ["swing","loft","defend","release","mute"] and !key.begins_with("audio"):sound.play("tap")
	hint=""
	match key:
		"mute":
			muted=!muted
			prefs()
		"fullscreen":
			if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN:DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"resume":start_game(true,true)
		"practice","history":page=key
		"netsbat","netsbowl":start_game(key=="netsbat",false,true)
		"repeat":start_game(practice_batting,false,true)
		"pick0","pick1":
			picked_side=key.to_int()
			page="picker"
		"quick":
			page="setup"
			called=false
		"back":
			match page:
				"field":
					g.field=field_backup.duplicate()
					g.reset_poses()
					page="play"
				"bowlers":page="play"
				"setup","practice","history":page="home"
				"squad","toss","picker":page="setup"
				"help","settings":page=panel_parent
				"play":
					if g.state=="replay":g.end_replay()
					else:page="pause"
				"pause":page="play"
				"card":
					if from_pause:page="pause"
					else:leave_match()
		"settings","help":
			panel_parent=page
			page=key
		"toss","squad":
			swap=-1
			page=key
		"tails","heads":
			if called:return
			flip_at=elapsed
			coin="HEADS" if randf()>.5 else "TAILS"
			called=true
			won=coin==key.to_upper()
			ai_bats=randf()>.5
		"bat","bowl","start":start_game(!ai_bats if key=="start" else key=="bat")
		"again":
			called=false
			page="toss"
		"pause":page="pause"
		"continue":page="play"
		"menu":leave_match()
		"watch":g.watch()
		"stop":g.end_replay()
		"freeze":g.replay_paused=!g.replay_paused
		"replaycam0","replaycam1":
			g.replay_angle=key.to_int()
			g.seek_replay(g.replay_time)
		"cyclecam":
			camera=(camera+1)%3
			g.view=camera
			g.arrival_time=0
			g.delivery_camera()
			g.reset_poses()
			prefs()
		"begin":g.begin()
		"release":g.release()
		"swing","defend","loft":
			if !m.batting():return
			if g.state=="ready":hint="Tap Play Ball first"
			elif g.state=="runup":hint="Wait for release"
			else:g.swing(key)
		"run":g.run()
		"cancel":g.cancel()
		"dive":
			if g.running and g.distance>12 and !g.cancelling:g.diving=true
		"field":
			field_backup=g.field.duplicate()
			page="field"
		"apply":
			g.reset_poses()
			write_save()
			page="play"
		"savefield":
			custom=g.field.duplicate()
			if g.play_side<0:
				for j in 9:custom[j].x*=-1
			prefs()
			hint="Saved on this device"
		"loadfield":
			if custom.size()!=9:hint="No saved field yet"
			else:
				g.field=custom.duplicate()
				if g.play_side<0:
					for j in 9:g.field[j].x*=-1
				g.restrict_field()
				hint="Loaded with current restrictions"
		"bowlers":page="bowlers"
		"kind-","kind+":
			g.kind=posmod(g.kind+(1 if key=="kind+" else -1),12)
			if g.kind==3:g.mark.y=7.38
			elif g.kind==4:g.mark.y=-.25
			else:g.mark.y=3.4
		"scorecard":
			from_pause=true
			first_card=false
			page="card"
		"next":
			if m.s.status=="play":g.ready_ball()
			else:
				from_pause=false
				first_card=false
				page="card"
		"chase":
			m.next_innings()
			g.form_teams()
			write_save()
			page="play"
		_:
			var i=key.to_int()
			if key.begins_with("team"):
				var step=1 if key.ends_with("1") else -1
				if key[4]=="0":
					home=posmod(home+step,10)
					if home==away:home=posmod(home+step,10)
					xi=range(15)
				else:
					away=posmod(away+step,10)
					if home==away:away=posmod(away+step,10)
			elif key.begins_with("club"):
				if picked_side==0:
					if home!=i:xi=range(15)
					home=i
				else:away=i
				page="setup"
			elif key.begins_with("swap"):
				if swap==-1:swap=i
				else:
					var tmp=xi[swap]
					xi[swap]=xi[i]
					xi[i]=tmp
					swap=-1
			elif key.begins_with("overs"):length=i
			elif key.begins_with("pitch"):pitch=i
			elif key.begins_with("diff"):difficulty=i
			elif key.begins_with("night"):night=i==1
			elif key.begins_with("foot"):
				g.foot=i
				g.squad[0].footwork=[0,1,-1,2][i]
			elif key.begins_with("side"):
				g.around=i==1
				g.reset_poses()
			elif key.begins_with("bowler"):
				if m.set_bowler(i):
					g.ready_ball()
					write_save()
					page="play"
			elif key.begins_with("preset"):g.set_field(i)
			elif key.begins_with("card"):first_card=i==0
			elif key.begins_with("angle"):
				camera=i
				g.view=i
				if started and g.state=="ready":
					g.reset_poses()
					g.delivery_camera()
				prefs()
			elif key.begins_with("audio"):
				muted=i==2
				if !muted:gentle=i==0
				prefs()
				if !muted:sound.play("tap")
			elif key.begins_with("quality"):
				quality=i
				apply_quality()
				prefs()
	queue_redraw()

func apply_quality():
	Engine.max_fps=30 if quality==0 else 60
	# WebKit cannot always blit a scaled GL framebuffer into the same canvas.
	if OS.has_feature("web"):
		get_viewport().scaling_3d_scale=1.0
		get_viewport().msaa_3d=Viewport.MSAA_DISABLED
		Engine.max_fps=[30,45,60][quality]
		return
	get_viewport().scaling_3d_scale=[.66,.9,1.0][quality]
	get_viewport().msaa_3d=Viewport.MSAA_2X if quality==2 else Viewport.MSAA_DISABLED
