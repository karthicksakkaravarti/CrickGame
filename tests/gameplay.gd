extends SceneTree
# Give the test its own save and settings before the game enters the tree.
var app
var hits=0
var finishes=0
var fixtures=0
var outcomes={}
func _initialize():run.call_deferred()

func run():
	seed(9001)
	app=preload("res://game.tscn").instantiate()
	var prefix := "user://test-%d-%d-" % [OS.get_process_id(),Time.get_ticks_usec()]
	app.save_path=prefix+"match.json"
	app.preferences_path=prefix+"preferences.cfg"
	root.add_child(app)
	app.set_process(false)
	check_menus()
	app.muted=true
	app.sound.enable(false)
	for match_id in 3:
		app.length=match_id
		app.difficulty=match_id
		app.pitch=match_id
		app.night=match_id==1
		app.start_game(match_id%2==0)
		var m=app.m
		var g=app.g
		check_pause()
		while m.s.status!="done":
			if m.s.status=="break":
				assert(app.page=="card")
				app.action("chase")
				assert(m.s.innings==2)
			assert(app.page=="play" and g.state=="ready")
			for i in g.squad.size():
				if i!=3:assert(g.squad[i].visible)
			var h=m.batting()
			var n=m.s.balls
			if h:
				g.aim=randf_range(-1.53,1.53)
				app.action("foot"+str(n%4))
			else:
				app.action("field")
				app.action("preset"+str(n%3))
				assert(!g.place_field(0,Vector2(89,12)))
				app.action("apply")
				g.kind=fixtures%12
			app.action("begin")
			if !h:
				g.advance(.1)
				g.meter=.78
				app.action("release")
			for frame in 1100:
				g.advance(.0333)
				if h and g.state=="delivery" and g.clock>=g.hit_at-.05:
					app.action(["swing","loft","defend","swing","loft"][n%5])
				if h and g.state=="live" and !g.running and g.runs==0:
					hits+=1
					app.action("run")
					if n%3==0:app.action("run")
				if g.state=="result":break
			assert(g.state=="result")
			if g.celebration!="":
				g.advance(.66)
				assert(g.squad[4].visible)
				for p in g.squad:
					if p!=g.squad[4] and p.position.distance_to(g.cam.position)<6.4:
						assert(!p.visible,"A player could block the umpire signal")
			outcomes[g.result]=outcomes.get(g.result,0)+1
			fixtures+=1
			assert(fixtures<300)
			if n==0:
				app.action("watch")
				assert(g.state=="replay")
				for p in g.squad:assert(p.visible)
				g.advance(.03)
				app.action("freeze")
				var position=g.ball.position
				var duration=g.replay_time
				g.advance(.9)
				assert(g.replay_time==duration and g.ball.position==position)
				g.seek_replay(.5*(g.replay.size()-1)/30)
				var ball_pos=g.ball.position
				var old_angle=g.cam.position
				app.action("replaycam1")
				assert(g.ball.position==ball_pos and old_angle!=g.cam.position)
				app.action("freeze")
				g.advance(90)
				assert(g.state=="result")
			app.read_save()
			assert(app.saved_game.match.balls==m.s.balls)
			assert(app.saved_game.match.runs==m.s.runs)
			app.action("next")
		assert(app.page=="card")
		print(m.s.result,"  ",m.s.first.runs,"/",m.s.first.wickets," vs ",m.s.runs,"/",m.s.wickets)
		finishes+=1
		await process_frame
	print("Recorded ",fixtures," deliveries, ",finishes," results, ",hits," manual shots. ",outcomes)
	assert(hits>0 and finishes==3)
	assert(app.history.size()>=3 and app.history.size()<=5)
	assert(app.history[0].result==app.m.s.result)
	app.action("menu")
	app.action("quick")
	app.action("toss")
	app.action("heads")
	app.action("start")
	app.action("pause")
	app.action("menu")
	app.action("resume")
	assert(app.page=="play" and app.m.s.innings==1)
	app.g.finish(2,"")
	app.action("menu")
	var match_file=FileAccess.get_file_as_string(app.save_path)
	var records=app.history.duplicate(true)
	for drill in ["netsbat","netsbowl"]:
		app.action("practice")
		app.action(drill)
		assert(app.practice and app.m.batting()==(drill=="netsbat"))
		for i in 6:
			app.g.finish(1,"")
			app.action("next")
		assert(app.page=="card" and app.m.s.status=="break")
		assert(app.history==records)
		app.action("repeat")
		assert(app.practice and app.m.s.balls==0)
		app.action("menu")
		assert(FileAccess.get_file_as_string(app.save_path)==match_file)
	app.read_save()
	app.action("resume")
	assert(app.m.s.runs==2 and app.m.s.balls==1 and !app.practice)
	print("Replay seek, alternate cameras, match history and isolated practice passed.")
	for path in [app.save_path,app.save_path+".bak",app.save_path+".tmp",app.preferences_path]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	app.queue_free()
	await process_frame
	quit()

func check_menus():
	assert(app.gentle and !app.muted)
	# A second press before redraw must not open the same panel again.
	app.zone("settings",1151,27,59,59)
	var tap=InputEventScreenTouch.new()
	tap.position=Vector2(1180,55)+app.offset
	tap.pressed=true
	app._input(tap)
	assert(app.page=="settings" and app.hotspots.is_empty())
	tap.index=1
	app._input(tap)
	app.action("settings")
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	app._input(esc)
	assert(app.page=="home","Escape after a touch should close Settings")
	for screen in ["settings","help","history","practice"]:
		app.action(screen)
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		assert(app.page=="home")
	app.action("quick")
	for screen in ["pick0","squad","toss"]:
		app.action(screen)
		app.action("back")
		assert(app.page=="setup")
	app.action("back")
	app.action("settings")
	var bat_level=app.sound._channels.bat.volume_db
	app.action("audio1")
	assert(!app.gentle and !app.muted and app.sound._channels.bat.volume_db>bat_level)
	app.action("audio2")
	assert(app.muted)
	for channel in app.sound._channels.values():assert(!channel.playing)
	app.action("back")
	app.action("mute")
	assert(!app.muted and !app.gentle)
	app.action("settings")
	app.action("audio0")
	app.action("back")
	assert(app.gentle and !app.muted)
	print("Back routing, rapid presses, keyboard, system Back and sound modes passed.")

func check_pause():
	assert(app.sound._stadium)
	app.action("back")
	assert(app.page=="pause" and !app.sound._stadium)
	for screen in ["settings","help","scorecard"]:
		app.action(screen)
		if screen!="scorecard":app.action(screen)
		app.action("back")
		assert(app.page=="pause")
	app.action("back")
	assert(app.page=="play" and app.sound._stadium)
	if !app.m.batting():
		var original=app.g.field.duplicate()
		app.action("field")
		app.action("preset1")
		app.hold[3]="fielder"
		app.marker=1
		app.action("back")
		assert(app.g.field==original and app.marker==-1 and app.hold.is_empty())
		app.action("bowlers")
		app.action("back")
		assert(app.page=="play")
