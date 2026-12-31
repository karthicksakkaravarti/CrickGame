extends SceneTree
## Regression tests for the motion visible on a shot, in metres.
const BATTING=preload("res://scripts/batting.gd")
const PLAYER=preload("res://scripts/player.gd")

func _initialize():
	check.call_deferred()

func check():
	var actor=PLAYER.new()
	root.add_child(actor)
	actor.build("bat",Color.YELLOW,Color.BLUE,17)
	var rig=actor.rig
	var contacts=0
	for hand in [1.,-1.]:
		actor.left_handed=hand<0
		for a in [0.,.83,1.56,-1.56,-.91,-2.1,2.1,2.85]:
			for x in [-.52,.0,.35,.80]:
				for y in [.08,.27,.48,.82,1.12,1.50]:
					actor.contact_depth=BATTING.depth(a)
					actor.contact_line=x*hand
					actor.contact_height=y
					var tips=[]
					for t in [.0,.27,.45,.50,.55,.78,.99]:
						actor.pose("swing",t,a*hand)
						var bat=rig.get_bone_pose(16)
						var toe=bat*Vector3(0,-.745,0)
						assert(toe.y>=-.001,"Bat entered the ground")
						assert((bat*Vector3(0,.058,0)).distance_to(rig.get_bone_pose_position(7))<.001)
						assert((bat*Vector3(0,-.058,0)).distance_to(rig.get_bone_pose_position(14))<.001)
						for j in 17:
							assert(rig.get_bone_pose(j).is_finite())
							assert(rig.get_bone_pose_scale(j).y<=1.14)
						if t==.50:
							var local=bat.affine_inverse()*Vector3(x*hand,y,-actor.contact_depth)
							assert(absf(local.x)<.055 and local.y<-.17 and local.y>-.75)
							assert(absf(local.z+.063)<.034)
							contacts+=1
						tips.append(toe)
					var path=tips[4]-tips[2]
					if absf(a)==1.56:
						assert(path.x*signf(a)*hand>.38,"Wrong cross-bat direction")
					if a==0.0:assert(path.z<-.60,"Drive did not go through the ball")
		actor.pose("partner",.3)
		var support=rig.get_bone_pose(16)
		assert((support*Vector3(0,-.745,0)).y<.02)
		assert(rig.get_bone_pose_position(7).distance_to(support.origin)>.25)
	print(contacts," contacts passed for both stances, including cuts and pulls")
	actor.queue_free()
	await process_frame
	var g=preload("res://scripts/play.gd").new()
	root.add_child(g)
	g.m.start(0,1,5,true)
	g.build()
	seed(2403)
	for k in [0,6]:
		g.ready_ball()
		g.aim=1.52 if k==0 else -1.52
		g.begin()
		g.kind=k
		g.mark=Vector2(.36,1.16)
		var plant=Vector3.ZERO
		for i in 280:
			g.advance(g.STEP)
			if g.state!="runup":break
			if g.squad[2].position.z>-9.44:
				var foot=g.squad[2].transform*g.squad[2].rig.get_bone_pose_position(3)
				if plant==Vector3.ZERO:plant=foot
				assert(plant.distance_to(foot)<.005)
		assert(plant!=Vector3.ZERO and g.state=="delivery")
		assert(g.launch.distance_to(g.bowling_hand())<.001 and g.launch.y>1.90)
		assert(g.path_at(g.bounce_at).distance_to(g.bounce_pos)<.001)
		for i in 200:
			if g.clock>=g.hit_at-.05:g.swing("swing")
			g.advance(g.STEP)
			if g.state!="delivery":break
		assert(g.contact and g.state=="live")
		var index=g.replay.size()-1
		var ball=g.ball.position
		var blade=g.squad[0].rig.get_bone_pose(16)
		var local=(g.squad[0].transform*blade).affine_inverse()*ball
		assert(absf(local.x)<.055 and local.y<-.17 and local.y>-.75)
		assert(g.vel.x*g.aim>0)
		for i in 1500:
			g.advance(1./60)
			if g.state=="result":break
		assert(g.state=="result")
		g.watch()
		g.seek_replay(index/30.)
		assert(ball.distance_to(g.ball.position)<.001)
		assert(blade.is_equal_approx(g.squad[0].rig.get_bone_pose(16)))
		g.end_replay()
	print("Pace and spin foot plant, hand release, bounce, live contact and replay passed")
	check_flow(g)
	g.queue_free()
	await process_frame
	quit()

# Sample the visible rig at 60 Hz. A very late stroke used to hold for six
# frames, skip to impact, and switch directly to a one-handed running pose.
func check_flow(g):
	for entry in [[1.52,"swing"],[-1.52,"swing"],[0.,"swing"],[0.,"loft"],[0.,"defend"]]:
		for lead in [.047,.012]:
			seed(359)
			g.m.start(0,1,5,true)
			g.ready_ball()
			g.aim=entry[0]
			g.advance(.6)
			g.begin()
			g.kind=0
			g.mark=Vector2(.36,1.16)
			var actor=g.squad[0]
			var prev=actor.rig.get_bone_pose(16)
			var old_elbow=actor.rig.get_bone_pose_position(5)
			var carry=entry[1]=="swing" and entry[0]==0.
			var hit=false
			var samples=0
			for frame in 240:
				if g.state=="delivery" and g.clock>=g.hit_at-lead:g.swing(entry[1])
				if carry and g.contact and !g.running and g.live_time>.08:g.run()
				g.advance(1./60)
				var bat=actor.transform*actor.rig.get_bone_pose(16)
				var elbow=actor.transform*actor.rig.get_bone_pose_position(5)
				if g.state in ["delivery","live"]:
					var change=prev.basis.get_rotation_quaternion().angle_to(bat.basis.get_rotation_quaternion())
					assert(change<deg_to_rad(24.),"Bat flipped between frames")
					assert(elbow.distance_to(old_elbow)<.28,"Elbow flipped between frames")
					if absf(g.clock-g.hit_at)<.065:
						var toe=Vector3(0,-.745,0)
						var travel=(bat*toe).distance_to(prev*toe)
						assert(travel>.004 and travel<.29,"Bat stalled or skipped through contact")
						samples+=1
				if g.contact:hit=true
				if g.live_time>.43:break
				prev=bat
				old_elbow=elbow
			assert(hit and samples>10)
			if carry:assert(g.running and g.run_weight()==1.)
	print("Continuous motion passed for timed and late shots and the transition to running.")
