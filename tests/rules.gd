extends SceneTree
## Run from project root via godot --headless -s tests/rules.gd
const Rules = preload("res://scripts/match.gd")
var m := Rules.new()
var failures := 0
var checks := 0

func _initialize() -> void:
	_squads()
	_scoring()
	_wickets()
	_overs()
	_results()
	_resumption()
	_simulations()
	if failures:
		printerr("%d failed checks out of %d" % [failures, checks])
	else:
		print("Match rules passed (%d checks)" % checks)
	quit(1 if failures else 0)

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL: ", reason)
		failures += 1

func _squads() -> void:
	var names := {}
	check(m.teams.size() == 10, "All franchises")
	for team in m.teams:
		check(team.players.size() == 15, "Full squad")
		for p in team.players:
			check(not names.has(p.name), "Distinct name " + p.name)
			names[p.name] = true
			for key in ["bat", "bowl", "pace", "spin", "field", "speed", "stamina"]:
				check(p[key] is int and p[key] in range(1, 101), "Valid " + key)
	var xi := [11,1,2,12,4,5,6,7,8,9,10]
	m.start(0,1,2,false,xi)
	xi.reverse()
	check(m.bat_team().code == "RCB" and not m.batting(), "AI bats first")
	check(m.bowl_team().code == "CSK" and m.bowler(0) == m.teams[0].players[11], "Custom XI")
	check(m.s.keeper == 3 and m.bowler(m.s.keeper).role == "WK", "Reserve keeper")
	check(not m.set_bowler(3), "Keeper cannot bowl")
	m.start(0,1,2,true,[0,0,0,0,0,0,0,0,0,0,0])
	check(m.s.xi == Rules.XI, "Invalid duplicate selections default to starting XI")

func _scoring() -> void:
	m.start(0,1,5,true)
	var bowler: int = m.s.bowler
	var b: Dictionary = m.s.bowl_stats[bowler]
	m.record(1, "Wd")
	check(m.s.balls == 0 and m.s.extras == 1 and m.s.striker == 0, "Single wide")
	check(m.legal_bowlers() == [bowler], "Cannot switch after illegal first delivery")
	m.record(2, "Wd")
	check(m.s.striker == 1 and m.s.bat_stats[0].balls == 0, "Wide plus run")
	m.record(7, "Nb", "Caught")
	check(m.s.free_hit and m.s.wickets == 0 and m.s.bat_stats[1].sixes == 1, "No-ball six")
	check(m.s.runs == 10 and m.s.extras == 4 and b.runs == 10 and b.balls == 0, "Extra attribution")
	m.record(1, "Wd", "Stumped")
	check(m.s.free_hit and m.s.wickets == 0, "Free hit carried forward through wide")
	m.record(1, "Nb")
	m.record(0, "", "Bowled")
	check(not m.s.free_hit and m.s.wickets == 0 and m.s.balls == 1, "Bowled on free hit")
	m.record(3,"Lb")
	m.record(2,"B")
	m.record(4)
	check(m.s.runs == 21 and m.s.extras == 11, "Byes and leg byes")
	check(m.s.striker == 0 and m.s.bat_stats[0].fours == 1, "Single boundary to striker")
	check(b.runs == 16 and b.balls == 4, "Byes and leg byes excluded from bowler's runs")
	m.record(0)
	m.record(1)
	check(m.s.striker == 0 and m.s.partner == 1 and m.s.bowler != bowler, "Over ends after odd run")
	check(m.s.recent == ["0", "3Lb", "2B", "4", "0", "1"], "Rolling recent outcomes")
	m.record(1, "Wd")
	check(m.s.striker == 0 and m.s.balls == 6, "Illegal ball at over start never double-rotates strike")

func _wickets() -> void:
	m.start(0,1,5,true)
	m.record(1, "Wd", "Stumped")
	check(m.s.wickets == 1 and m.s.striker == 2 and m.s.balls == 0, "Stumped off wide")
	m.record(1, "Nb")
	m.record(1, "", "Run out", true)
	check(m.s.partner == 2 and m.s.striker == 3, "Non-striker run out after one completed run")
	check(m.s.bat_stats[1].out == "Run out" and m.s.bat_stats[2].runs == 1, "Correct dismissed batter")
	check(m.s.bowl_stats[m.s.bowler].wickets == 1, "Runout not credited to bowler")
	m.record(1, "Nb", "Run out")
	check(m.s.bat_stats[3].out == "Run out" and m.s.free_hit, "Runout on no-ball")
	m.record(0)
	for reason in ["Caught", "Bowled", "LBW", "Hit wicket", "Stumped", "Bowled", "Caught"]:
		var batter: int = m.s.striker
		m.record(0, "", reason)
		check(m.s.bat_stats[batter].out == reason, "Dismissal " + reason)
	check(m.s.status == "break" and m.s.wickets == 10, "All out")
	var score: int = m.s.runs
	m.record(6)
	check(m.s.runs == score, "Stop play at break")
	m.next_innings()
	check(m.s.status == "play" and m.s.target == score + 1 and not m.batting(), "Begin chase")
	check(m.s.balls == 0 and m.s.wickets == 0 and m.s.first.wickets == 10, "New innings resets stats")
	m.next_innings()
	check(m.s.innings == 2, "No third innings")

func _overs() -> void:
	for length in [1,2,5,7,10,20]:
		m.start(2,3,length,false)
		check(m.set_bowler(10), "Choose a bowler")
		var last := -1
		for over in length:
			var bowler: int = m.s.bowler
			check(bowler in m.legal_bowlers() and last != bowler, "Valid opening bowler")
			check(not m.set_bowler(last), "No consecutive overs")
			last = bowler
			for ball in 6:
				check(m.powerplay() == (over * 6 + ball < roundi(length * 1.8)), "Powerplay end")
				m.record(0)
		check(m.s.status == "break" and m.s.first.balls == length * 6, "Complete %d overs" % length)
		var over_quota := 0
		for card in m.s.bowl_stats:
			check(card.balls <= ceili(length / 5.0) * 6, "Max overs enforced")
			if card.balls > floori(length / 5.0) * 6:
				over_quota += 1
		check(over_quota <= length % 5, "Reduced overs allocation")

func _chase() -> void:
	m.start(0,1,1,false)
	m.record(4)
	for i in 5:
		m.record(0)
	m.next_innings()

func _results() -> void:
	_chase()
	m.record(6)
	check(m.s.result == "CSK won by 10 wickets" and m.s.runs == 6, "Winning boundary counts in full")
	check(m.mvp() == m.batter(0).name, "Player of match")
	m.record(0,"","Caught")
	check(m.s.status == "done" and m.s.wickets == 0 and m.s.balls == 1, "No play after victory")
	_chase()
	m.record(4)
	m.record(7, "Nb")
	check(m.s.runs == 5 and m.s.extras == 1, "Chase ends on no-ball penalty")
	_chase()
	m.record(3)
	m.record(3, "", "Run out", true)
	check(m.s.runs == 5 and m.s.wickets == 0, "Ends at winning run")
	_chase()
	m.record(3)
	for i in 5:
		m.record(0)
	check(m.s.result == "RCB won by 1 run", "Defended score")
	_chase()
	m.record(4)
	for i in 5:
		m.record(0)
	check(m.s.result == "Match tied", "Tie after last ball")

func _resumption() -> void:
	m.start(2,5,1,true)
	m.record(7,"Nb")
	var saved = JSON.parse_string(JSON.stringify(m.s))
	var copy := Rules.new()
	check(copy.restore(saved), "Restore JSON")
	check(copy.s == m.s and copy.s.balls is int, "Lossless integer restoration")
	check(not copy.restore({}), "Reject empty save")
	check(copy.s == m.s, "Failed restoration does not corrupt live state")
	for i in 6:
		copy.record(0)
	check(copy.s.status == "break" and m.s.status == "play", "Independent match data")
	check(m.restore(JSON.parse_string(JSON.stringify(copy.s))), "Restore at break")
	m.next_innings()
	m.record(1)
	check(copy.restore(JSON.parse_string(JSON.stringify(m.s))), "Restore chase")
	copy.record(6)
	copy.record(1)
	check(copy.s.status == "done" and copy.s.first.runs == 7, "Resume chase to completion")
	check(copy.s.first.bat_stats[0].sixes == 1, "First innings card immutable")

func _simulations() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5205
	for trial in 50:
		var length: int = [1,2,5,10,20][trial % 5]
		m.start(trial % 10,(trial + 1) % 10,length, trial % 2 == 0)
		for innings in 2:
			var count := 0
			while m.s.status == "play" and count < 200:
				var pick := rng.randi_range(0, 99)
				if pick < 5:
					m.record(1, "Wd")
				elif pick < 10:
					m.record(1, "Nb")
				elif pick < 18:
					m.record(0, "", "Caught")
				else:
					m.record([0,0,1,1,1,2,4,6][rng.randi_range(0, 7)])
				count += 1
			var runs: int = m.s.extras
			var wickets := 0
			var balls := 0
			for card in m.s.bat_stats:
				runs += card.runs
				wickets += int(card.out != "")
			for card in m.s.bowl_stats:
				balls += card.balls
			check(runs == m.s.runs and wickets == m.s.wickets and balls == m.s.balls, "Scorecards reconcile")
			if innings == 0:
				m.next_innings()
		check(m.s.status == "done" and m.s.result != "" and m.mvp() != "", "Complete game")
