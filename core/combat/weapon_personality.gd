class_name WeaponPersonality
extends RefCounted

## Sentient Weapon Personality Chips (rolled on Rare+ weapon drops).
## 4 distinct voices with an 18-second strict cooldown between quips so
## callouts stay punchy and never spam the PA Comms banner.

const MIN_COOLDOWN_SEC: float = 18.0

const CHIPS: Dictionary = {
	"panicked_intern": {
		"name": "Panicked Intern",
		"accent": Color(1.0, 0.72, 0.24),
		"reload": [
			"OH NO WE'RE OUT! I'm reloading, please don't tell my supervisor!",
			"Reloading! Is this going on my quarterly review?!",
		],
		"miss_streak": [
			"We missed three! Should I adjust the Excel spreadsheet?",
			"Uh, those were definitely warning shots! Right?",
		],
		"crit_kill": [
			"WHOA! Did we just— I'm putting that on my resume!",
			"Direct hit! Can I go home early now?",
		],
		"low_ammo": [
			"Magazine's almost empty! I'm sweating coolant!",
			"Only a few rounds left! Deep breaths, barrel!",
		],
	},
	"polite_butler": {
		"name": "Overly Polite Butler",
		"accent": Color(0.55, 0.88, 1.0),
		"reload": [
			"Allow me to refresh the magazine, madam or sir.",
			"One moment — tidying up the brass.",
		],
		"miss_streak": [
			"Perhaps a gentle nudge to the left next time?",
			"Terribly sorry, the targets appear unusually evasive.",
		],
		"crit_kill": [
			"Exquisite placement. Tea at four?",
			"Splendidly neutralized. Shall I summon a dustpan?",
		],
		"low_ammo": [
			"Might I suggest a reload? Reserves are growing quaint.",
			"Just a sliver of ammunition remaining, if I may note.",
		],
	},
	"motivational_coach": {
		"name": "Unstable Motivational Coach",
		"accent": Color(0.32, 1.0, 0.56),
		"reload": [
			"RELOAD TIME IS GROWTH TIME! SCREAM AT THE CLIP!",
			"SWAP THAT MAG LIKE IT OWES YOU RENT!",
		],
		"miss_streak": [
			"THREE MISSES? THAT'S JUST WARM-UP CARDIO! HIT 'EM!",
			"STOP AIMING WITH YOUR FEELINGS AND LOCK IN!",
		],
		"crit_kill": [
			"BOOM!! THAT'S CHAMPIONSHIP-GRADE DISASSEMBLY!!",
			"YES!! UNSTOPPABLE! DO A PUSH-UP RIGHT NOW!",
		],
		"low_ammo": [
			"LAST FEW ROUNDS! MAKE EVERY BULLET A TED TALK!",
			"LOW AMMO IS A MINDSET! CRUSH IT!",
		],
	},
	"conspiracy_bot": {
		"name": "Paranoid Conspiracy Bot",
		"accent": Color(0.92, 0.42, 1.0),
		"reload": [
			"Reloading! Watch the pigeons — they work for OmniSynergy.",
			"Fresh mag loaded. Don't trust the vending machines.",
		],
		"miss_streak": [
			"Those shots hit a holographic decoy! Wake up!",
			"Three misses? The moon is obviously deflecting our lead.",
		],
		"crit_kill": [
			"That target knew too much. Erased cleanly.",
			"Check its pockets for micro-billboards!",
		],
		"low_ammo": [
			"Ammo low — they're artificially throttling our supply chain!",
			"Almost dry! Exactly as the redacted memos predicted!",
		],
	},
}

static var _last_quip_msec: int = -999999


static func get_chip_ids() -> Array[String]:
	return ["panicked_intern", "polite_butler", "motivational_coach", "conspiracy_bot"]


static func get_chip_display_name(chip_id: String) -> String:
	var info: Dictionary = CHIPS.get(chip_id, {})
	return str(info.get("name", ""))


static func roll_chip_for_rarity(rarity: int, rng: RandomNumberGenerator = null) -> String:
	# Rolled only on Rare (2), Epic (3), and Legendary (4)
	if rarity < 2:
		return ""
	var chance := 0.35 if rarity == 2 else (0.60 if rarity == 3 else 0.85)
	var r := rng.randf() if rng != null else randf()
	if r > chance:
		return ""
	var ids := get_chip_ids()
	var idx := rng.randi_range(0, ids.size() - 1) if rng != null else (randi() % ids.size())
	return ids[idx]


static func try_speak(tree: SceneTree, chip_id: String, event_key: String, force: bool = false) -> String:
	if chip_id.is_empty() or not CHIPS.has(chip_id):
		return ""
	var now_msec := Time.get_ticks_msec()
	if not force and float(now_msec - _last_quip_msec) / 1000.0 < MIN_COOLDOWN_SEC:
		return ""
	var info: Dictionary = CHIPS[chip_id]
	var lines: Array = info.get(event_key, [])
	if lines.is_empty():
		return ""
	_last_quip_msec = now_msec
	var quip := str(lines[randi() % lines.size()])
	var speaker := "CHIP: %s" % str(info.get("name", "AI CHIP")).to_upper()
	if tree != null:
		var comms := tree.get_first_node_in_group("comms_banner")
		if comms != null and comms.has_method("queue_transmission"):
			comms.call("queue_transmission", speaker, quip, "", "default", 3.6)
		else:
			var hud := tree.get_first_node_in_group("combat_hud")
			if hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", "%s — %s" % [speaker, quip], 3.5)
		var am := tree.root.get_node_or_null("AudioManager") if tree.root != null else null
		if am != null:
			if chip_id == "panicked_intern" and am.has_method("play_vo_wacky_weapon_intern"):
				am.call("play_vo_wacky_weapon_intern")
			elif chip_id == "polite_butler" and am.has_method("play_vo_wacky_weapon_butler"):
				am.call("play_vo_wacky_weapon_butler")
	return quip


static func reset_cooldown() -> void:
	_last_quip_msec = -999999
