class_name MissionBook
extends RefCounted
## Every mission in the game, as data: who gives it and where, what has to
## have been done first, what it asks, what it pays, and what is said.
##
## "kind" is what MissionRunner has to do to run it:
##   circuit    fly over a place and come home
##   patrol     go to a stretch of sky, shoot down the fighters met there
##   intercept  bombers are coming for an airfield: stop every one of them.
##              The rest of the squadron takes off with the player.
##   storm      fly inside a storm for so many seconds (an instrument is
##              fitted to the aeroplane to record it)
##   ferry      go to another airfield and report to its operations room
## Every mission ends by reporting to someone: the person who gave it, or
## for a ferry the operations officer at the other end.
##
## The story is the summer of 1940 as a pilot of 11 Group lived it; see
## docs/OPEN_WORLD_DESIGN.md for the whole of it, most of which is not built
## yet. What is here is chapter one and three side quests.

const MISSIONS: Array[Dictionary] = [
	{
		"id": &"s1_know_your_sector", "title": "Know your sector", "story": true,
		"giver": "ops", "site": "Hawkinge", "requires": [], "reward": 150,
		"kind": "circuit", "over": "Elmstead",
		"briefing": "July 1940. France has fallen and we are next; the Channel is twenty-one miles wide and they are on the other side of it. You are posted to us at Hawkinge, nearer the enemy than any station in Fighter Command.\n\nBefore I send you up against anybody, learn the ground. Take off, find the village of Elmstead five miles inland, fly over it and come back. Land, switch off, and report to me here.",
		"debrief": "You found it and you found your way back, which is more than some manage. Remember what the coast looks like from up there. You will be coming home over it with other things on your mind.",
	},
	{
		"id": &"s2_channel_patrol", "title": "Channel patrol", "story": true,
		"giver": "ops", "site": "Hawkinge", "requires": [&"s1_know_your_sector"], "reward": 300,
		"kind": "patrol", "area": Vector3(13500.0, 1800.0, 17000.0), "fighters": 2, "enemy_skill": 0.35,
		"briefing": "The Germans are going for the coal convoys in the Channel, and their fighters are trailing their coats over the Strait to draw us out. A pair of Messerschmitt 109s has been reported off the South Foreland.\n\nGo out over the water and deal with them. They are faster than a Hurricane in the dive and they know it: do not follow one down. Turn with them. Then come home and report.",
		"debrief": "Two fewer. Write up your combat report and get some sleep. Their bombers will come when they think we are worn down, and we are not going to be.",
	},
	{
		"id": &"s3_scramble", "title": "Scramble!", "story": true,
		"giver": "ops", "site": "Hawkinge", "requires": [&"s2_channel_patrol"], "reward": 500,
		"kind": "intercept", "target": "Hawkinge", "bombers": 3, "escorts": 2, "wingmen": 3, "enemy_skill": 0.4,
		"briefing": "This is it. The radar station at Dover has a plot building over Calais: twenty-plus, coming this way, and this airfield is on their line. Heinkel 111s with fighters above them.\n\nThe whole flight goes. Get to your aircraft; the others will follow you off. Climb toward the sea and get in among the bombers before they reach us. Leave the 109s to whoever can spare the time. If one Heinkel gets through, it is this hut it will be aiming at.",
		"debrief": "They turned back what was left of them, and the field is still here. That was the first of many: they will be back tomorrow, and the day after. Well flown, all of you.",
	},
	{
		"id": &"s4_posted_inland", "title": "Sector station", "story": true,
		"giver": "ops", "site": "Hawkinge", "requires": [&"s3_scramble"], "reward": 250,
		"kind": "ferry", "to": "BigginHill",
		"briefing": "Orders from Group. Hawkinge is too close to the enemy to keep a squadron on overnight any longer; we shall use it as a forward field by day. You are to fly to the sector station at Biggin Hill, forty kilometres north-west of here, and report to the controller.\n\nIt is a long leg over country you have not seen. Keep the sun on your left and follow the downs.",
		"debrief": "So you are the one from Hawkinge. Welcome to Biggin Hill, the strongest link in the chain. From here on you fly as part of a wing: more of you, and many more of them. Draw a bed and be at readiness at dawn.",
	},
	{
		"id": &"q_storm_professor", "title": "The weather man", "story": false,
		"giver": "villager", "site": "Elmstead", "requires": [&"s1_know_your_sector"], "reward": 350,
		"kind": "storm", "seconds": 40.0,
		"briefing": "You are one of the pilots from the airfield? Capital. Whitlock, Meteorological Office. I am trying to learn what goes on inside a thunderstorm: how hard the air rises and falls in there. Nobody knows, and aeroplanes are lost to it every month.\n\nI have built a recording barograph and accelerometer. If I strap it under your wing, would you fly it through a storm for me? Forty seconds inside the cloud would do. I should warn you that I believe the air in the middle comes down very fast indeed.",
		"debrief": "You came back! And the trace is beautiful: look at that. A fall of fifty feet a second, right in the core. I shall have a paper out of this, and you shall have my thanks and something more useful.",
	},
	{
		"id": &"q_kings_mail", "title": "Despatches for Lympne", "story": false,
		"giver": "villager", "site": "Chalkwell", "requires": [], "reward": 200,
		"kind": "ferry", "to": "Lympne",
		"briefing": "Excuse me, Officer. The telephone lines to the coast are down since the raid and I have the Observer Corps' plotting returns here for the station at Lympne. They must be there today. The road is closed.\n\nCould you take them? It is not far for one of those.",
		"debrief": "Observer Corps returns, by air, from a village? Well, they are wanted. Thank the lady for us. Here is something for your trouble.",
	},
	{
		"id": &"q_lone_raider", "title": "The milk-train raider", "story": false,
		"giver": "ops", "site": "Manston", "requires": [&"s1_know_your_sector"], "reward": 300,
		"kind": "intercept", "target": "Manston", "bombers": 1, "escorts": 0, "wingmen": 0, "enemy_skill": 0.3,
		"briefing": "Every morning at the same time one Heinkel comes in low from the sea, drops his load on us and goes home for breakfast. The guns never get him. We have no aircraft of our own to spare.\n\nYou have one. He is due. Get up over the coast and be waiting for him.",
		"debrief": "He will not be keeping that appointment again. The cookhouse sends its compliments: they were in his line of approach.",
	},
]


## A mission's id.
static func id_of(mission: Dictionary) -> StringName:
	var mission_id: StringName = mission.get("id", &"")
	return mission_id


## A mission's text, number, flag or place, by key.
static func text(mission: Dictionary, key: String) -> String:
	return str(mission.get(key, ""))


static func number(mission: Dictionary, key: String) -> float:
	var value: Variant = mission.get(key, 0.0)
	if value is int:
		var whole: int = value
		return float(whole)
	var real: float = value
	return real


static func flag(mission: Dictionary, key: String) -> bool:
	var value: bool = mission.get(key, false)
	return value


static func place(mission: Dictionary, key: String) -> Vector3:
	var value: Vector3 = mission.get(key, Vector3.ZERO)
	return value


static func find(mission_id: StringName) -> Dictionary:
	for mission: Dictionary in MISSIONS:
		if mission["id"] == mission_id:
			return mission
	return {}


## Missions the person of [param kind] at [param site] has to give that the
## pilot has not done and is ready for.
static func on_offer(kind: String, site: String) -> Array[Dictionary]:
	var offered: Array[Dictionary] = []
	for mission: Dictionary in MISSIONS:
		if text(mission, "giver") != kind or text(mission, "site") != site or Profile.is_mission_done(id_of(mission)):
			continue
		var ready: bool = true
		var needed: Array = mission["requires"]
		for earlier: Variant in needed:
			var earlier_id: StringName = earlier
			if not Profile.is_mission_done(earlier_id):
				ready = false
		if ready:
			offered.append(mission)
	return offered


## Who a mission is reported to: [kind, site].
static func reports_to(mission: Dictionary) -> Array[String]:
	if text(mission, "kind") == "ferry":
		return ["ops", text(mission, "to")]
	return [text(mission, "giver"), text(mission, "site")]
