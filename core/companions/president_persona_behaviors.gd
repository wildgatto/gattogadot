class_name PresidentPersonaBehaviors
extends RefCounted

## Unique persona-driven AI behavior profiles for all 45 US Presidents.
## Every President maps to:
##   - stance: vanguard_brawler | tactical_commander | sharpshooter | heavy_artillery | tech_support | guerrilla_flanker
##   - preferred_range, aggression, target_priority (nearest | strongest | weakest | shielded)
##   - signature ability (unique name, concrete ability_type, cooldown, callout)
##   - contextual banter lines (combat_start, boss_spawn, vehicle_hijack, state_arrival, idle)

const STANCES: Dictionary = {
	"vanguard_brawler": {"range": 3.0, "aggression": 1.35, "priority": "nearest"},
	"tactical_commander": {"range": 13.5, "aggression": 0.95, "priority": "strongest"},
	"sharpshooter": {"range": 20.0, "aggression": 0.80, "priority": "weakest"},
	"heavy_artillery": {"range": 17.5, "aggression": 0.85, "priority": "strongest"},
	"tech_support": {"range": 11.5, "aggression": 0.72, "priority": "shielded"},
	"guerrilla_flanker": {"range": 9.5, "aggression": 1.18, "priority": "weakest"},
}

static var _profiles: Dictionary = {}
static var _loaded: bool = false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_profiles = {
		"pres_01_washington": _make("vanguard_brawler", "Revolutionary Rally", "rally_aura", 14.0,
			"Hold the line—damage aura online!",
			"Cross the street and seize the high ground!", "A titan approaches! Stand fast!",
			"Comandeered cavalry, modern style!", "Another colony to liberate.", "Steady powder, steady aim."),
		"pres_02_adams": _make("tactical_commander", "Federal Brief Barrage", "suppression_volley", 13.0,
			"Delivering a brisk legal volley!",
			"Let the record reflect we fire first!", "An oversized defendant enters the plaza!",
			"Requisitioning transit under emergency statute!", "A most disorderly jurisdiction.", "Read the manual, then double-check it."),
		"pres_03_jefferson": _make("sharpshooter", "Monticello Prism Beam", "rail_beam", 13.5,
			"Focusing prism optics on target!",
			"Reason and rail beams prevail!", "Fascinating chassis—let us dissect it!",
			"An ingenious conveyance, if slightly loud.", "What an expansive frontier view.", "Architecture reveals a city's character."),
		"pres_04_madison": _make("tech_support", "Checks & Balances Dome", "shield_dome", 15.0,
			"Deploying balanced shield matrix!",
			"Separating their powers—starting with their shields!", "Big target requires tighter safeguards!",
			"A compact ride, yet structurally sound.", "Inspecting the local charter.", "Balance in defense prevents chaos."),
		"pres_05_monroe": _make("vanguard_brawler", "Perimeter Doctrine Wave", "emp_shockwave", 14.0,
			"No hostile trespasses inside this ring!",
			"This sector is strictly off-limits!", "Stay back, colossal intruder!",
			"Commandeering border transport!", "Mapping regional spheres of influence.", "Clear boundaries keep peace."),
		"pres_06_jq_adams": _make("guerrilla_flanker", "Cipher Precision Strike", "drone_strike", 13.5,
			"Decoding weak points—strike inbound!",
			"Moving to the quiet flank!", "Heavy armor, predictable timing!",
			"Subtlety ends when wheels squeal.", "Cataloging every skyline detail.", "A diary entry will never capture this."),
		"pres_07_jackson": _make("vanguard_brawler", "Hickory Fury Charge", "bull_charge", 12.5,
			"Charging straight through the line!",
			"Step up and face the iron!", "Bring on the biggest tin-can you've got!",
			"Borrowed this rig—try taking it back!", "Frontier spirit never faded here.", "Never turn your back on a brawl."),
		"pres_08_van_buren": _make("guerrilla_flanker", "Kinderhook Smoke Flank", "smoke_flank", 13.0,
			"Vanishing behind smoke—flanking left!",
			"Keep 'em guessing where the shot comes from!", "Big machine, blind corners!",
			"Slipping out the side lane!", "Every town has a quiet back alley.", "Patience wins the political long game."),
		"pres_09_wh_harrison": _make("guerrilla_flanker", "Tippecanoe Sprint Burst", "bull_charge", 12.0,
			"Double-time breach surge!",
			"Hit fast—no wasted minutes!", "Quick blitz before it spins up!",
			"Pedal down, jacket buttoned!", "Brisk air out here—energizing!", "Let's wrap this up efficiently."),
		"pres_10_tyler": _make("heavy_artillery", "Annexation Mortar Salvo", "mortar_salvo", 14.5,
			"Clearing the block with mortar fire!",
			"Bringing heavy ordnance to bear!", "Heavy shell earmarked for the boss!",
			"Claiming this chassis by executive habit!", "New territory, fresh skyline.", "Keep your powder dry and shells stacked."),
		"pres_11_polk": _make("guerrilla_flanker", "Horizon Blitz Volley", "suppression_volley", 12.5,
			"Pushing the frontier forward!",
			"Objectives locked—full stride ahead!", "Nothing stalls the schedule today!",
			"Taking the fastest expressway available!", "Another state added to the map!", "Four goals, zero excuses."),
		"pres_12_taylor": _make("vanguard_brawler", "Rough & Ready Shield Wall", "golden_barricade", 15.0,
			"Raising reinforced field cover!",
			"Dug in and ready for thunder!", "Stand behind the slab—here comes trouble!",
			"Sturdy suspension, decent bumper!", "Field camp feels just like home.", "No need for polish when steel works."),
		"pres_13_fillmore": _make("tech_support", "Harbor Triage Pulse", "healing_pulse", 15.0,
			"Patching armor and shields!",
			"Quiet support keeps the line unbroken!", "Stay topped up against that brute!",
			"Smooth steering, reliable brakes.", "Pleasant hub you've found.", "A library and a medkit go far."),
		"pres_14_pierce": _make("sharpshooter", "Granite Rail Snipe", "rail_beam", 13.0,
			"Threading a granite rail shot!",
			"Steady breathing, clean sightlines!", "Aiming straight for the core vent!",
			"Fast getaway beats a messy firefight.", "Chilly winds feel oddly familiar.", "Keep low along the stone edges."),
		"pres_15_buchanan": _make("tech_support", "Keystone Buffer Field", "shield_dome", 15.5,
			"Buffering squad shields!",
			"Reinforcing the perimeter first!", "That's a daunting machine—shield up!",
			"Taking the scenic boulevard.", "Reviewing local tension reports.", "A calm tone cools hot circuits."),
		"pres_16_lincoln": _make("vanguard_brawler", "Emancipation EMP Shockwave", "emp_shockwave", 13.5,
			"Breaking every hostile circuit in range!",
			"Stand tall—the union of steel holds!", "A house divided by EMP cannot stand!",
			"Long frame, roomy headroom!", "Good people in every corner of this land.", "Aim high, strike true, speak plain."),
		"pres_17_a_johnson": _make("tactical_commander", "Foundry Patch Relay", "healing_pulse", 14.5,
			"Welding fresh plating onto allies!",
			"Keep the tools sharp and firing!", "Hammer that big chassis down!",
			"Could use a tune-up, still runs!", "Hardworking district, gritty streets.", "Stitch it back together and press on."),
		"pres_18_grant": _make("heavy_artillery", "Unconditional Suppression Volley", "suppression_volley", 13.0,
			"Unrelenting volley—don't let up!",
			"Move forward and keep the heat on!", "Push that monster until it folds!",
			"Steady wheels, clear path forward!", "Reminds me of the old supply lines.", "Keep it simple and keep advancing."),
		"pres_19_hayes": _make("tech_support", "Repair Mesh Surge", "healing_pulse", 14.5,
			"Broadcasting shield repair mesh!",
			"Stabilizing sensors—engage!", "Reinforce shields before its big swing!",
			"Clean interior, reasonable mileage.", "Looking well-organized around here.", "Maintenance beats scrambling later."),
		"pres_20_garfield": _make("sharpshooter", "Euler Vector Arc", "chain_arc", 13.0,
			"Calculating optimal lightning arc!",
			"Triangulating clean angles!", "Geometry says aim for the knee joint!",
			"Torque curves on this vehicle are neat!", "Fine spot for field observation.", "Every problem hides an elegant proof."),
		"pres_21_arthur": _make("vanguard_brawler", "Gilded Chassis Bastion", "golden_barricade", 15.0,
			"Deploying polished tactical cover!",
			"Sharp posture, sharper defense!", "Big brute lacks refined tailoring!",
			"Upholstery's tragic, handling's crisp.", "Smart district—needs better awnings.", "Always dress cleanly for a skirmish."),
		"pres_22_24_cleveland": _make("vanguard_brawler", "Dual-Term Bulwark", "golden_barricade", 15.0,
			"Anchoring immovable steel barrier!",
			"Stand firm—twice tested, still solid!", "Heavy armor meets heavier resolve!",
			"No frills, just dependable horsepower.", "Back in business—once again!", "Do the plain duty right in front of you."),
		"pres_23_b_harrison": _make("heavy_artillery", "Grid-Breaker Chain Arc", "chain_arc", 12.5,
			"Unleashing high-voltage chain arcs!",
			"Light up the whole block!", "Arcing straight across its armor plates!",
			"Electric drive? Fascinating upgrade!", "Well-lit skyline—mostly.", "Watch your fingers around live wires."),
		"pres_25_mckinley": _make("heavy_artillery", "Industrial Barrage", "artillery_barrage", 15.5,
			"Heavy foundry shells incoming!",
			"Output at full capacity!", "Scaling firepower to match the threat!",
			"Built for hauling, works for charging.", "Solid manufacturing energy here.", "Keep supply lines humming."),
		"pres_26_t_roosevelt": _make("vanguard_brawler", "Bull Moose Charge", "bull_charge", 12.0,
			"BULLY! Charging in with armor surge!",
			"Speak softly, carry a plasma cleaver!", "Magnificent beast! Let's wrestle it!",
			"Tally-ho! Full throttle ahead!", "Splendid terrain for a brisk skirmish!", "A vigorous life beats a dusty shelf!"),
		"pres_27_taft": _make("vanguard_brawler", "Trust-Buster Slam", "emp_shockwave", 14.0,
			"Breaking up that corporate monopoly!",
			"Heavy frame moving to contact!", "Time to bust an oversized monopoly!",
			"Thank goodness for wide bucket seats!", "Grand plaza with room to maneuver.", "Measure the door frame first, then charge."),
		"pres_28_wilson": _make("tactical_commander", "Signal Relay Decree", "sonic_decree", 14.0,
			"Broadcasting wide-band stun decree!",
			"Coordinate fire on my signal!", "High-profile threat requires joint action!",
			"Proceeding briskly to the conference!", "Noting diplomatic landmarks ahead.", "Clear communications turn battles."),
		"pres_29_harding": _make("tech_support", "Deco Recovery Field", "shield_dome", 15.0,
			"Projecting warm recovery dome!",
			"Let's get things back to normalcy—fast!", "Easy now, that's a loud machine!",
			"Mighty snazzy dashboard lights!", "Friendly crowd down on the strip.", "Good vibes win half the day."),
		"pres_30_coolidge": _make("sharpshooter", "Silent Cal Overdrive", "rail_beam", 12.5,
			"...",
			"Engage.", "Big target.",
			"Nice ride.", "Quiet town.", "..."),
		"pres_31_hoover": _make("heavy_artillery", "Turbine Surge Barrage", "artillery_barrage", 15.5,
			"Releasing dam-pressure ordnance!",
			"Channeling force down the lane!", "Structural stress test incoming!",
			"Efficient gear ratio, solid axle.", "Checking infrastructure status.", "Strong foundations hold under load."),
		"pres_32_fdr": _make("tactical_commander", "New Deal Artillery Barrage", "artillery_barrage", 15.0,
			"Calling the full New Deal barrage!",
			"All hands forward—keep your chin up!", "The only thing we fear is weak cover!",
			"Bold move! Step on the gas!", "Let's rebuild this district stronger.", "Optimism is the best shield booster."),
		"pres_33_truman": _make("heavy_artillery", "Buck-Stops-Here Salvo", "mortar_salvo", 14.5,
			"Final word mortar salvo away!",
			"No passing the buck—light 'em up!", "Big trouble gets a blunt answer!",
			"Hold the wheel tight and roll out!", "Plain folks, honest grit here.", "If you can't stand the heat, flank."),
		"pres_34_eisenhower": _make("tactical_commander", "Tactical Shield Turret", "shield_turret", 15.5,
			"Deploying automated shield turret!",
			"Execute clean flanking lanes!", "Textbook armor engagement—stay sharp!",
			"Highway network makes flanking effortless!", "Clean logistics make clean victories.", "Plans are nothing; planning is everything."),
		"pres_35_jfk": _make("guerrilla_flanker", "Moonshot Rail Beam", "rail_beam", 13.0,
			"Firing high-velocity moonshot beam!",
			"Aim higher—push past the horizon!", "We take on the big ones on purpose!",
			"Fastest launch pad on this block!", "A new frontier gleams ahead.", "Keep moving toward the bright horizon."),
		"pres_36_lbj": _make("vanguard_brawler", "Texas Sonic Decree", "sonic_decree", 13.5,
			"Booming sonic blast shaking the plaza!",
			"Stand big and hit twice as hard!", "Listen up, oversized scrap heap!",
			"Bigger the engine, smoother the ride!", "Now that's a proper wide horizon.", "Lean in close and finish the deal."),
		"pres_37_nixon": _make("guerrilla_flanker", "Backchannel Drone Strike", "drone_strike", 14.0,
			"Routing unmarked strike drones!",
			"Play the angles nobody watches!", "Unplug that giant recorder first!",
			"No witnesses, just tire marks!", "Check the rooftops for optics.", "Always keep a backup plan taped up."),
		"pres_38_ford": _make("vanguard_brawler", "Gridiron Impact Charge", "bull_charge", 12.5,
			"Lowering shoulder—full tackle!",
			"Heads up, coming down the middle!", "Big blocker? Hit it low and drive!",
			"Solid bumper—ready for contact!", "Good stadium energy around here.", "Shake it off and run the next play."),
		"pres_39_carter": _make("tech_support", "Solar Array Pulse", "healing_pulse", 14.0,
			"Channeling solar shield recharge!",
			"Stay calm, stay efficient!", "Peaceful options just ran out—cover up!",
			"Hope this rig runs on clean fuel.", "Sunny skies—great solar output.", "Kindness costs zero ammo."),
		"pres_40_reagan": _make("sharpshooter", "Orbital Defense Laser", "orbital_laser", 16.0,
			"Calling orbital defense beam from above!",
			"Here's the morning bright spot—incoming!", "Tear down that armor wall!",
			"Well, there you go again—nice wheels!", "Shining city needs a quick cleanup.", "Stay optimistic and check your flank."),
		"pres_41_ghw_bush": _make("tactical_commander", "Coalition Uplink Volley", "drone_strike", 13.5,
			"Linking coalition precision strike!",
			"A thousand points of tracer fire!", "Coordinated lock on the heavy unit!",
			"Air-to-ground discipline applies to roads too.", "Mapping friendly staging zones.", "Stay prudent, stay accurate."),
		"pres_42_clinton": _make("tech_support", "Brass Sonic Wave", "sonic_decree", 13.5,
			"Dropping resonant brass shockwave!",
			"Let's keep the tempo bright and moving!", "Ooh, that's a crowd-stopper!",
			"Roomy backseat, killer stereo!", "Always love meeting the locals.", "Stay smooth when the bass drops."),
		"pres_43_gw_bush": _make("heavy_artillery", "Ranch Mortar Barrage", "mortar_salvo", 14.5,
			"Clearing brush with heavy mortars!",
			"Let's roll out and keep it lively!", "That's a mighty big fella—watch out!",
			"Feels like cruising the back pasture!", "Mighty warm welcome in this state.", "Keep your boots steady and your grin wide."),
		"pres_44_obama": _make("tactical_commander", "Precision Drone Strike", "drone_strike", 13.5,
			"Vector locked—precision drones firing!",
			"Fired up and ready to flank!", "Now, let me be clear—target that boss!",
			"That is a smooth acquisition.", "Great energy in this neighborhood.", "Cool head wins the fourth quarter."),
		"pres_45_47_trump": _make("vanguard_brawler", "Golden Barricade Wall", "golden_barricade", 14.5,
			"Deploying huge golden perimeter wall!",
			"Tremendous loadout—watch this!", "Huge robot, folks. Very loud. We win!",
			"Best vehicle. Everybody says so!", "Fantastic skyline, really top tier!", "Nobody builds cover faster than me."),
		"pres_46_biden": _make("tech_support", "Rail Corridor Surge", "healing_pulse", 14.0,
			"Surging corridor shield & HP pulse!",
			"Here's the deal—stick together!", "No malarkey with that giant bot!",
			"Love a fast ride down the avenue!", "Good folks out here, real heart.", "Keep the track clear and moving."),
	}


static func _make(
	stance: String,
	ability_name: String,
	ability_type: String,
	ability_cooldown: float,
	ability_callout: String,
	combat_line: String,
	boss_line: String,
	hijack_line: String,
	arrival_line: String,
	idle_line: String
) -> Dictionary:
	var st: Dictionary = STANCES.get(stance, STANCES["tactical_commander"])
	return {
		"stance": stance,
		"preferred_range": float(st.get("range", 13.0)),
		"aggression": float(st.get("aggression", 1.0)),
		"target_priority": str(st.get("priority", "nearest")),
		"ability_name": ability_name,
		"ability_type": ability_type,
		"ability_cooldown": ability_cooldown,
		"ability_callout": ability_callout,
		"banter": {
			"combat_start": [combat_line],
			"boss_spawn": [boss_line],
			"vehicle_hijack": [hijack_line],
			"state_arrival": [arrival_line],
			"idle": [idle_line],
		},
	}


static func get_profile(sidekick_id: String) -> Dictionary:
	ensure_loaded()
	var clean := sidekick_id.to_lower().strip_edges()
	if _profiles.has(clean):
		return (_profiles[clean] as Dictionary).duplicate(true)
	return {}


static func has_profile(sidekick_id: String) -> bool:
	ensure_loaded()
	return _profiles.has(sidekick_id.to_lower().strip_edges())


static func get_profile_count() -> int:
	ensure_loaded()
	return _profiles.size()


static func get_all_ids() -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	for k in _profiles.keys():
		out.append(str(k))
	out.sort()
	return out


static func get_banter_line(sidekick_id: String, event_key: String, fallback: String = "") -> String:
	var prof := get_profile(sidekick_id)
	if prof.is_empty():
		return fallback
	var banter_v: Variant = prof.get("banter", {})
	if banter_v is Dictionary:
		var lines_v: Variant = (banter_v as Dictionary).get(event_key, [])
		if lines_v is Array and not (lines_v as Array).is_empty():
			var arr := lines_v as Array
			return str(arr[randi() % arr.size()])
	return fallback
