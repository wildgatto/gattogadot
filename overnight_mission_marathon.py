import json, os, random, time, urllib.request

OLLAMA_URL = "http://127.0.0.1:11434/api/chat"
MODEL = "qwen4:35b-a3b"  # or "gemma4:12b" for faster throughput
STATE_GEO = "/mnt/ssd/source/gattogadot/packs/base_campaign/data/state_geography.json"
OUT_FILE = "/mnt/ssd/source/gattogadot/packs/base_campaign/data/marathon_side_missions.json"
TARGET_MISSIONS = 150  # 3 extra bespoke side missions per state

FACTIONS = ["OmniSynergy Dynamics", "VektorCore", "NullForge"]
ARCHETYPES = [
    "convoy_intercept", "relay_sabotage", "rogue_drone_hunt",
    "governor_favor", "black_market_cache", "harvester_prototype_test"
]

SCHEMA = {
    "type": "object",
    "properties": {
        "mission_id": {"type": "string"},
        "state_code": {"type": "string"},
        "title": {"type": "string"},
        "archetype": {"type": "string", "enum": ARCHETYPES},
        "faction": {"type": "string", "enum": FACTIONS},
        "difficulty_tier": {"type": "integer", "minimum": 1, "maximum": 5},
        "briefing": {"type": "string"},
        "twist": {"type": "string"},
        "objectives": {"type": "array", "items": {"type": "string"}, "minItems": 2, "maxItems": 4},
        "governor_intro_line": {"type": "string"},
        "governor_complete_line": {"type": "string"},
        "reward_hint": {"type": "string"}
    },
    "required": [
        "mission_id", "state_code", "title", "archetype", "faction",
        "difficulty_tier", "briefing", "twist", "objectives",
        "governor_intro_line", "governor_complete_line", "reward_hint"
    ]
}

with open(STATE_GEO, "r") as f:
    geo = json.load(f)

states = geo if isinstance(geo, list) else list(geo.values())
missions = json.load(open(OUT_FILE)) if os.path.exists(OUT_FILE) else []
seen_titles = {m["title"].lower() for m in missions}

print(f"Resuming marathon: {len(missions)}/{TARGET_MISSIONS} missions already generated.")

while len(missions) < TARGET_MISSIONS:
    st = states[len(missions) % len(states)]
    st_code = st.get("code") or st.get("state_code") or st.get("id", "US")
    st_name = st.get("name") or st.get("state_name") or st_code
    biome = st.get("biome", "frontier")
    archetype = random.choice(ARCHETYPES)
    faction = random.choice(FACTIONS)

    prompt = (
        f"Create ONE original, witty sci-fi looter-shooter side mission set in {st_name} ({st_code}), "
        f"biome: {biome}. Antagonist megacorp: {faction}. Archetype: {archetype}. "
        f"Player is a rogue AI chassis liberating the 50 US states from megacorps and Evil AI Harvesters. "
        f"Tie the mission directly to real {st_name} geography, local culture, or industry. "
        f"STRICT RULE: 100% original naming—never reference any existing commercial game franchise. "
        f"Avoid repeating these existing titles: {list(seen_titles)[-15:]}"
    )

    payload = json.dumps({
        "model": MODEL,
        "messages": [{"role": "user", "content": prompt}],
        "format": SCHEMA,
        "stream": False,
        "options": {"temperature": 0.85, "num_ctx": 8192}
    }).encode("utf-8")

    try:
        req = urllib.request.Request(OLLAMA_URL, data=payload, headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=180) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        mission = json.loads(data["message"]["content"])
        title_key = mission["title"].strip().lower()
        if title_key in seen_titles:
            print(f"[DUP] Skipping duplicate title: {mission['title']}")
            continue
        mission["mission_id"] = f"marathon_{st_code.lower()}_{len(missions)+1:03d}"
        mission["state_code"] = st_code
        missions.append(mission)
        seen_titles.add(title_key)
        with open(OUT_FILE, "w") as f:
            json.dump(missions, f, indent=2)
        print(f"[{len(missions)}/{TARGET_MISSIONS}] {st_code} | {mission['title']} ({faction})")
    except Exception as e:
        print(f"[WARN] Retrying after error: {e}")
        time.sleep(3)

print(f"Marathon complete! {len(missions)} validated missions saved to {OUT_FILE}")
