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
