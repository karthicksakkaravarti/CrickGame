extends RefCounted
## Offline limited-overs match. All mutable match data lives in s.
## A team's player list is in squad order. Scorecards use playing XI order.

const CLUBS = [
	["CSK", "Chennai Super Kings", "#FFD433", "#1762BE"],
	["RCB", "Royal Challengers Bengaluru", "#DC1C38", "#152843"],
	["MI", "Mumbai Indians", "#1262C5", "#F5B936"],
	["KKR", "Kolkata Knight Riders", "#542C86", "#F8C554"],
	["SRH", "Sunrisers Hyderabad", "#F96316", "#222535"],
	["GT", "Gujarat Titans", "#122B47", "#D7AE64"],
	["RR", "Rajasthan Royals", "#F44893", "#183C8A"],
	["PBKS", "Punjab Kings", "#DE1928", "#E1E6F2"],
	["DC", "Delhi Capitals", "#1441A6", "#F63145"],
	["LSG", "Lucknow Super Giants", "#3AA9ED", "#F7701D"],
]
# Fictional, repeatable rosters. Player order and generation seed are part
# of the local save format. Keep each entry's squad index stable.
const ROSTERS = [
	"Aman Sethi|Karan Arul|Dilan Perera|Dev Malik|Martin Brooks|Aditya Pal|Raj Nair|Shyam Rao|Jake Cole|Ravi Nanda|Chirag Singh|Vihaan Raj|Sunil Batra|Rohan Iyer|Isaac Dale",
	"Vikram Dua|Jay Preston|Aryan Naidu|Harsh Prabhu|Ajay Khanna|Rishi Mehta|Adam Scott|Vimal Seth|Rehan Malik|Matt Gill|Shrey Lal|Rahul Shah|Suraj Nayak|Jamie Foster|Kamal Jain",
	"Rohit Naik|Manan Reddy|Daniel West|Akash Bhatt|Piyush Yadav|Nilan Silva|Amal Rane|Tapan Rao|Craig Barnes|Bharat Shukla|Nishant Koli|Vishal Dixit|Zaid Khan|Nathan Henry|Avinash Kale",
	"Anik Roy|Milan Paul|Connor Grey|Shaan Kapoor|Nitin Basu|Aaron Felix|Nayan Das|Reyansh Gill|Rohan Dutta|Akhil Sen|Damian Ford|Rajat Saha|Kabir Verma|Clayton Clarke|Adarsh Ghosh",
	"Satya Raju|Owen Perry|Vivek Rana|Dinesh Hari|Samir Talwar|Avik Desai|Simon Watts|Roshan Sai|Nikhil Suri|Madhav Dev|Ben Moore|Mohit Alam|Jayant Kohli|Chris Ward|Manish Raina",
	"Arihant Joshi|Saif Rahman|Kush Shah|Viraj Modi|Adil Soni|Harry Hope|Shiv Anand|Mitesh Roy|Troy Freeman|Karan Parmar|Krish Rai|Drew May|Rahul Bedi|Arun Patil|Vasant Patel",
	"Neel Sharma|Isaiah Thomas|Raghu Rathore|Sandeep Gill|Ritvik Raj|Cameron Day|Uday Chauhan|Amit Bhati|Vikrant Jha|Gautam Rawal|Rhys Owen|Nakul Sen|Parth Rao|Anshul Khatri|Louis Starr",
	"Navdeep Chawla|Jeevan Gill|Marc van Dyk|Amrit Dhaliwal|Laksh Bhasin|Ron Blake|Daman Singh|Gagan Walia|Naman Sidhu|Evan Knox|Nilesh Das|Jasjit Kaurav|Manav Dua|Dev Thakur|Ollie Webb",
	"Abhay Puri|Ayaan Bhatia|Rajiv Saxena|Kunal Chopra|Rishi Mishra|Tom Park|Sachin Khera|Naveen Dalal|Andrew Drake|Gaurav Saini|Tejas Kapoor|Neil Kapoor|Ankur Verma|Brett Hunt|Nitesh Bose",
	"Varun Pandey|Noah Flint|Dhairya Gupta|Shubham Lal|Nitin Tripathi|Joel Payne|Mayank Bhatt|Keshav Tiwari|Sameer Akhtar|Rayan Ali|Josh Black|Shivam Singh|Surendra Ray|Ishaan Rao|Victor Woods",
]
const ROLES = ["BAT","BAT","BAT","WK","BAT","AR","AR","SPIN","PACE","SPIN","PACE","BAT","WK","PACE","AR"]
const XI = [0,1,2,3,4,5,6,7,8,9,10]
const EXTRAS = ["", "Wd", "Nb", "B", "Lb"]
const WICKETS = ["", "Bowled", "Caught", "LBW", "Run out", "Stumped", "Hit wicket"]

var teams: Array = []
var s: Dictionary = {}

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77117
	for i in CLUBS.size():
		var club: Array = CLUBS[i]
		var squad := []
		var names: PackedStringArray = ROSTERS[i].split("|")
		for j in ROLES.size():
			var role: String = ROLES[j]
			var bat := rng.randi_range(76, 95)
			var bowl := rng.randi_range(22, 52)
			if role == "AR":
				bat = rng.randi_range(67, 84)
				bowl = rng.randi_range(65, 83)
			elif role in ["PACE", "SPIN"]:
				bat = rng.randi_range(31, 60)
				bowl = rng.randi_range(78, 96)
			var fast := role == "PACE" or (role != "SPIN" and j % 2 == 0)
			squad.append({
				"name": names[j], "role": role, "bat": bat, "bowl": bowl,
				"pace": bowl if fast else rng.randi_range(18, 42),
				"spin": rng.randi_range(14, 35) if fast else bowl,
				"field": rng.randi_range(83 if role == "WK" else 58, 97),
				"speed": rng.randi_range(61, 95), "stamina": rng.randi_range(65, 97),
				"left": rng.randf() < 0.24, "number": 1 + (i * 7 + j * 13) % 99,
			})
		teams.append({"code": club[0], "name": club[1], "primary": club[2],
			"secondary": club[3], "players": squad})

func _valid_xi(xi: Array) -> bool:
	if xi.size() != 11:
		return false
	var used := {}
	for player in xi:
		if not player is int or player < 0 or player >= ROLES.size() or used.has(player):
			return false
		used[player] = true
	return true

func start(home: int, away: int, overs: int, human_bats_first: bool, xi: Array = []) -> void:
	assert(home != away and home >= 0 and away >= 0 and home < teams.size() and away < teams.size())
	s = {
		"home": home, "away": away, "overs": clampi(overs, 1, 20),
		"xi": xi.duplicate() if _valid_xi(xi) else XI.duplicate(),
		"innings": 1, "first": {}, "target": 0, "result": "",
	}
	_open_innings(human_bats_first)

func _open_innings(user_batting: bool) -> void:
	s.merge({
		"bat_team": s.home if user_batting else s.away,
		"bowl_team": s.away if user_batting else s.home,
		"bat_xi": s.xi if user_batting else XI.duplicate(),
		"bowl_xi": XI.duplicate() if user_batting else s.xi,
		"runs": 0, "balls": 0, "wickets": 0, "extras": 0,
		"striker": 0, "partner": 1, "bowler": -1, "keeper": 0,
		"previous": -1, "over_started": false, "free_hit": false,
		"status": "play", "recent": [], "bat_stats": [], "bowl_stats": [],
	}, true)
	for i in 11:
		s.bat_stats.append({"runs": 0, "balls": 0, "fours": 0, "sixes": 0, "out": ""})
		s.bowl_stats.append({"balls": 0, "runs": 0, "wickets": 0})
		if bowler(s.keeper).role != "WK" and (bowler(i).role == "WK" or bowler(i).field > bowler(s.keeper).field):
			s.keeper = i
	_choose_bowler()

func next_innings() -> void:
	if s.status == "break":
		s.innings = 2
		s.target = s.first.runs + 1
		_open_innings(not batting())

func batting() -> bool:
	return s.bat_team == s.home

func bat_team() -> Dictionary:
	return teams[s.bat_team]

func bowl_team() -> Dictionary:
	return teams[s.bowl_team]

func batter(i: int) -> Dictionary:
	return bat_team().players[s.bat_xi[i]]

func bowler(i: int) -> Dictionary:
	return bowl_team().players[s.bowl_xi[i]]

func powerplay() -> bool:
	return s.balls < roundi(s.overs * 6 * 0.3)

func legal_bowlers() -> Array:
	if s.status != "play":
		return []
	if s.over_started:
		return [s.bowler]
	# In rain-shortened formats, only the remainder may bowl an extra over.
	var base := floori(s.overs / 5.0) * 6
	var remaining: int = s.overs % 5
	for stats in s.bowl_stats:
		if stats.balls > base:
			remaining -= 1
	var choices := []
	for i in 11:
		if i == s.keeper or i == s.previous:
			continue
		var count: int = s.bowl_stats[i].balls
		if count < base or (remaining > 0 and count == base):
			choices.append(i)
	return choices

func set_bowler(i: int) -> bool:
	if i not in legal_bowlers():
		return false
	s.bowler = i
	return true

func _choose_bowler() -> void:
	var best := -INF
	for i in legal_bowlers():
		var p := bowler(i)
		var variation := 0.0
		if powerplay() or s.balls >= 0.8 * s.overs * 6:
			variation = 6.0 if p.pace > p.spin else 0.0
		elif p.spin > p.pace:
			variation = 5.0
		var fatigue: float = s.bowl_stats[i].balls * (1.0 - 0.007 * p.stamina)
		var value: float = p.bowl + variation - fatigue
		if value > best:
			s.bowler = i
			best = value

func _change_ends() -> void:
	var temp: int = s.striker
	s.striker = s.partner
	s.partner = temp

## runs is the total score for this delivery, including a mandatory Wd/Nb.
## non_striker refers to the pair at the START of the ball, before any runs.
func record(runs: int, extra: String = "", wicket: String = "", non_striker: bool = false) -> void:
	if s.status != "play" or extra not in EXTRAS or wicket not in WICKETS:
		return
	var illegal := extra in ["Wd", "Nb"]
	var penalty := 1 if illegal else 0
	runs = maxi(runs, penalty)
	if (s.free_hit or extra == "Nb") and wicket != "Run out":
		wicket = ""
	if extra == "Wd" and wicket not in ["Stumped", "Run out", "Hit wicket"]:
		wicket = ""
	if wicket != "" and wicket != "Run out":
		runs = penalty
		non_striker = false
	if s.target > 0 and s.runs + runs >= s.target:
		# The match ends immediately on the winning run. A winning boundary
		# still counts in full, unless the penalty itself wins the match.
		if s.runs + penalty >= s.target:
			runs = penalty
		elif runs - penalty not in [4, 6]:
			runs = s.target - s.runs
		wicket = ""
	var bat_runs := runs - penalty if extra in ["", "Nb"] else 0
	var striker: Dictionary = s.bat_stats[s.striker]
	var pitcher: Dictionary = s.bowl_stats[s.bowler]
	s.runs += runs
	s.extras += runs - bat_runs
	striker.runs += bat_runs
	if bat_runs == 4:
		striker.fours += 1
	elif bat_runs == 6:
		striker.sixes += 1
	if extra != "Wd":
		striker.balls += 1
	if extra not in ["B", "Lb"]:
		pitcher.runs += runs
	if not illegal:
		s.balls += 1
		pitcher.balls += 1
	s.free_hit = extra == "Nb" or (extra == "Wd" and s.free_hit)
	s.over_started = true
	var mark := str(runs)
	if extra != "":
		mark = extra if runs == 1 else str(runs) + extra
	if wicket != "":
		mark = "W" if runs == 0 else mark + "+W"
		s.wickets += 1
		if wicket != "Run out":
			pitcher.wickets += 1
		s.bat_stats[s.partner if non_striker else s.striker].out = wicket
		if s.wickets < 10:
			if non_striker:
				s.partner = s.wickets + 1
			else:
				s.striker = s.wickets + 1
	s.recent.append(mark)
	if s.recent.size() > 6:
		s.recent.pop_front()
	if (runs - penalty) % 2 == 1:
		_change_ends()
	if s.wickets == 10 or s.balls == s.overs * 6 or (s.target > 0 and s.runs >= s.target):
		_close_innings()
	elif not illegal and s.balls % 6 == 0:
		_change_ends()
		s.previous = s.bowler
		s.over_started = false
		_choose_bowler()

func _close_innings() -> void:
	if s.innings == 1:
		s.status = "break"
		s.first = s.duplicate(true)
		s.first.erase("first")
		return
	s.status = "done"
	if s.runs >= s.target:
		var count: int = 10 - s.wickets
		s.result = "%s won by %d wicket%s" % [bat_team().code, count, "" if count == 1 else "s"]
	elif s.runs == s.first.runs:
		s.result = "Match tied"
	else:
		var count: int = s.first.runs - s.runs
		s.result = "%s won by %d run%s" % [bowl_team().code, count, "" if count == 1 else "s"]

func mvp() -> String:
	if s.innings != 2:
		return ""
	var winner := ""
	var score := -INF
	for card in [s.first, s]:
		var other: Dictionary = s if card.innings == 1 else s.first
		for i in 11:
			var bat: Dictionary = card.bat_stats[i]
			var bowl: Dictionary = other.bowl_stats[i]
			var points: float = bat.runs + 22 * bowl.wickets
			points += maxf(0, bat.runs - bat.balls) * 0.35
			points += (1.25 * bowl.balls - bowl.runs) * 0.5
			if points > score:
				score = points
				winner = teams[card.bat_team].players[card.bat_xi[i]].name
	return winner

# JSON numbers become floats on load. Everything numeric in this schema is
# integral, including array indices, so restore integers before any arithmetic.
func _integers(data):
	if data is Dictionary or data is Array:
		var result = data.duplicate()
		for key in data.keys() if data is Dictionary else range(data.size()):
			result[key] = _integers(data[key])
		return result
	return int(data) if data is float else data

func restore(data: Dictionary) -> bool:
	if not data.has_all(["home", "away", "xi", "overs", "innings", "status", "first", "result", "target"]):
		return false
	var saved: Dictionary = _integers(data)
	if not saved.xi is Array or not _valid_xi(saved.xi):
		return false
	if saved.home not in range(teams.size()) or saved.away not in range(teams.size()) or saved.home == saved.away:
		return false
	if saved.innings not in [1, 2] or saved.overs not in range(1, 21) or saved.status not in ["play", "break", "done"]:
		return false
	if not _valid_card(saved):
		return false
	if saved.innings == 2 or saved.status == "break":
		if not saved.first is Dictionary or not _valid_card(saved.first):
			return false
	s = saved
	return true

func _valid_card(card: Dictionary) -> bool:
	if not card.has_all(["runs", "balls", "wickets", "extras", "bat_team", "bowl_team", "bat_xi", "bowl_xi",
			"striker", "partner", "bowler", "previous", "keeper", "over_started", "free_hit", "recent", "bat_stats", "bowl_stats"]):
		return false
	if card.bat_team not in range(teams.size()) or card.bowl_team not in range(teams.size()):
		return false
	for key in ["striker", "partner", "bowler", "keeper"]:
		if card[key] not in XI:
			return false
	for key in ["bat_xi", "bowl_xi"]:
		if not card[key] is Array or not _valid_xi(card[key]):
			return false
	for key in ["bat_stats", "bowl_stats"]:
		if not card[key] is Array or card[key].size() != 11:
			return false
	return true
