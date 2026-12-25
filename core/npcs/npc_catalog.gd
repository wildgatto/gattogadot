class_name NpcCatalog
extends RefCounted

## Single source of truth for all 38 ambient & regional NPC archetypes.
## Matches exact filenames under:
##   res://packs/base_campaign/assets/ui/npcs/<id>.jpg
##   res://packs/base_campaign/assets/models/npcs/<id>.glb

const PORTRAITS_DIR: String = "res://packs/base_campaign/assets/ui/npcs"
const MODELS_DIR: String = "res://packs/base_campaign/assets/models/npcs"

static var _loaded: bool = false
static var _all_archetypes: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _profession_list: Array[Dictionary] = []
static var _biome_map: Dictionary = {}
static var _portrait_cache: Dictionary = {}
static var _glb_path_cache: Dictionary = {}


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_all_archetypes.clear()
	_by_id.clear()
	_profession_list.clear()
	_biome_map.clear()

	var defs: Array[Dictionary] = [
		# --- 12 PROFESSION / IQ TIERS (IQ 1-12) ---
		{
			"id": "npc_01_goofball",
			"name": "Binky Spatula",
			"role": "Town Goofball",
			"category": "profession",
			"iq_tier": 1,
			"states": [],
			"biome": "",
			"accent_color": "#FFB703",
			"coat_color": "#E76F51",
			"hat_style": "propeller",
			"favor_type": "bogus_intel",
			"favor_label": "Ask Secret Intel",
			"utility_perk": "films_chaos",
			"greeting": "Whoa! Nice shiny pew-pew! Did you know clouds are just spicy cotton?",
			"rumors": [
				"I saw a Megacorp drone try to parallel park inside a vending machine. It lost!",
				"Secret tip: if you jump twice before noon, gravity forgets your name for a second.",
				"My neighbor says the skyscraper blinks in Morse code. Pretty sure it just says 'BEEP'.",
			],
			"chaos_lines": [
				"WAIT HOLD STILL, MY MOM LOVES EXPLOSIONS!",
				"IS THIS FOR A COMMERCIAL? HI MOM!",
				"WHOA SPARKLY! RECORDING IN 4K!",
			],
		},
		{
			"id": "npc_02_conspiracy",
			"name": "Dale Foilcap",
			"role": "Conspiracy Theorist",
			"category": "profession",
			"iq_tier": 2,
			"states": [],
			"biome": "",
			"accent_color": "#C77DFF",
			"coat_color": "#3C3744",
			"hat_style": "cone",
			"favor_type": "conspiracy_ping",
			"favor_label": "Check Signal Leaks",
			"utility_perk": "conspiracy_yell",
			"greeting": "Don't trust the streetlights. They take notes when you sneeze.",
			"rumors": [
				"OmniSynergy replaces pigeons with Wi-Fi routers on alternate Tuesdays.",
				"Every soup can in this city has a tiny antenna pointing at the moon.",
				"VektorCore's patrol vans aren't patrolling—they're checking if the asphalt grew ears.",
			],
			"chaos_lines": [
				"THEY ACTIVATED THE LASER PIGEONS!",
				"I TOLD YOU! TINFOIL IS NOW LEGAL TENDER!",
				"STAY OFF THE MANHOLES—THEY'RE LISTENING!",
			],
		},
		{
			"id": "npc_03_diner_clerk",
			"name": "Margie Toast",
			"role": "Diner Clerk",
			"category": "profession",
			"iq_tier": 3,
			"states": [],
			"biome": "",
			"accent_color": "#FF8FA3",
			"coat_color": "#4EA8DE",
			"hat_style": "visor",
			"favor_type": "snack_heal",
			"favor_label": "Grab Diner Coffee",
			"utility_perk": "sell_food",
			"greeting": "Coffee's lukewarm, pie's suspiciously crunchy, and refills are free if you duck.",
			"rumors": [
				"Half the NullForge guards tip in loose bolts. Better than IOUs, I suppose.",
				"Someone ordered twelve pancakes and left a glowing data chip under the syrup.",
				"If a siren goes off, grab the booth by the jukebox—best cover in the district.",
			],
			"chaos_lines": [
				"DAILY SPECIAL: HOT COFFEE, EXTRA DUCKING!",
				"DON'T KNOCK THE FRYER, IT'S LOAD-BEARING!",
				"ANYBODY WANT TO-GO FRIES MID-FIREFIGHT?",
			],
		},
		{
			"id": "npc_04_construction",
			"name": "Sledge Kowalski",
			"role": "Construction Worker",
			"category": "profession",
			"iq_tier": 4,
			"states": [],
			"biome": "",
			"accent_color": "#FF9F1C",
			"coat_color": "#5C6B73",
			"hat_style": "hardhat",
			"favor_type": "scrap_gift",
			"favor_label": "Borrow Spare Bolts",
			"utility_perk": "toss_debris",
			"greeting": "Mind the rebar. The megacorps stopped paying inspectors three summers ago.",
			"rumors": [
				"They built that plaza slab over three hollow maintenance shafts. Prime shortcut.",
				"Hardhats bounce shrapnel okay, though I wouldn't test 'em against artillery.",
				"Saw a supply hauler dump busted shield cells near the west curb yesterday.",
			],
			"chaos_lines": [
				"THIS IS AN OSHA VIOLATION!",
				"CATCH THIS WRENCH, TIN CAN!",
				"HEY! I JUST POURED THAT CURB!",
			],
		},
		{
			"id": "npc_05_scrap_hustler",
			"name": "Jinx Torque",
			"role": "Scrap Hustler",
			"category": "profession",
			"iq_tier": 5,
			"states": [],
			"biome": "",
			"accent_color": "#F4A261",
			"coat_color": "#4A4E69",
			"hat_style": "beanie",
			"favor_type": "ammo_trade",
			"favor_label": "Trade 25c -> Ammo",
			"utility_perk": "toss_debris",
			"greeting": "Everything's for sale, pal. Even the bolts you didn't know fell off your rig.",
			"rumors": [
				"Fresh crate of surplus rounds just 'fell off' an armored convoy two blocks over.",
				"High corporate heat drives up black-market prices—good for me, rough for you.",
				"Smugglers paint their drop pods matte gray now. Look for the blinking amber ring.",
			],
			"chaos_lines": [
				"DIBS ON WHATEVER FALLS OFF THAT DRONE!",
				"STOP SHOOTING THE PROFITABLE PARTS!",
				"FREE SCRAP! I MEAN, COVER!",
			],
		},
		{
			"id": "npc_06_corp_intern",
			"name": "Chad Spreadsheets",
			"role": "Corp Intern",
			"category": "profession",
			"iq_tier": 6,
			"states": [],
			"biome": "",
			"accent_color": "#90E0EF",
			"coat_color": "#2B2D42",
			"hat_style": "none",
			"favor_type": "corp_tip",
			"favor_label": "Leak Corp Memo",
			"utility_perk": "cover_call",
			"greeting": "Please don't tell my VP I'm outside. I'm supposed to be synerging three slide decks.",
			"rumors": [
				"Our quarterly threat forecast literally has a pie chart labeled 'Oops'.",
				"If you stay out of sight for fifteen seconds, the automated heat desk forgets you exist.",
				"My badge stopped opening the executive lounge, but it still jams patrol scanners.",
			],
			"chaos_lines": [
				"DOES THIS COUNT AS OVERTIME?!",
				"CIRCLE BACK! I'M TAKING COVER!",
				"MY BADGE DOESN'T COVER LASER FIRE!",
			],
		},
		{
			"id": "npc_07_mechanic",
			"name": "Rosa Ratchet",
			"role": "Street Mechanic",
			"category": "profession",
			"iq_tier": 7,
			"states": [],
			"biome": "",
			"accent_color": "#E9C46A",
			"coat_color": "#264653",
			"hat_style": "cap",
			"favor_type": "repair_or_boost",
			"favor_label": "Tune Rig / Boost",
			"utility_perk": "toss_debris",
			"greeting": "Engines whine louder than politicians, and I know how to shut both up.",
			"rumors": [
				"VektorCore haulers run hot on the left thruster. Clips right off if you hit it clean.",
				"Bring any beat-up hover rig near me and I'll patch the chassis in two seconds flat.",
				"Good bearings make the difference between a getaway and a fireball.",
			],
			"chaos_lines": [
				"EATING A LUG NUT, DRONE!",
				"MY BAY'S CLOSED FOR GUNFIGHTS!",
				"KEEP 'EM OFF THE LIFT—GET TO COVER!",
			],
		},
		{
			"id": "npc_08_it_nerd",
			"name": "Devon Ping",
			"role": "IT Systems Nerd",
			"category": "profession",
			"iq_tier": 8,
			"states": [],
			"biome": "",
			"accent_color": "#38BDF8",
			"coat_color": "#1E293B",
			"hat_style": "headphones",
			"favor_type": "hack_ping",
			"favor_label": "Ping Loot & Drones",
			"utility_perk": "disrupt_drone",
			"greeting": "Did you try turning the megacorp off and never turning it back on?",
			"rumors": [
				"Half their street drones still ship with default password 'admin_compliance_1'.",
				"A quick RF packet scrambles their targeting loop for a few glorious seconds.",
				"Loot caches emit a tiny telemetry beacon if you know which port to listen on.",
			],
			"chaos_lines": [
				"DEPLOYING DEAUTH PACKET—DUCK!",
				"DRONE FIREWALL BREACHED, MOVE!",
				"WHO PUT UDP ON A COMBAT BOT?!",
			],
		},
		{
			"id": "npc_09_doctor",
			"name": "Dr. Vera Pulse",
			"role": "Field Doctor",
			"category": "profession",
			"iq_tier": 9,
			"states": [],
			"biome": "",
			"accent_color": "#34D399",
			"coat_color": "#E2E8F0",
			"hat_style": "visor",
			"favor_type": "med_heal",
			"favor_label": "Med Stim (+HP/Shd)",
			"utility_perk": "toss_stim",
			"greeting": "Deep breath. Tell me if that glow is from your shield core or radiation.",
			"rumors": [
				"Field triage keeps more rebels standing than oversized armor ever did.",
				"Try not to sprint straight into mortar arcs—it ruins my paperwork.",
				"Carry spare shield cells whenever Corporate Heat pushes past star two.",
			],
			"chaos_lines": [
				"TOSSING A STIM—STAY IN COVER!",
				"TRIAGE PROTOCOL ACTIVE! DUCK!",
				"MEDKIT INCOMING, WATCH YOUR FLANK!",
			],
		},
		{
			"id": "npc_10_lawyer",
			"name": "Sterling Brief",
			"role": "Defense Lawyer",
			"category": "profession",
			"iq_tier": 10,
			"states": [],
			"biome": "",
			"accent_color": "#FBBF24",
			"coat_color": "#1F2937",
			"hat_style": "none",
			"favor_type": "reduce_heat",
			"favor_label": "File Injunction (-Heat, 40c)",
			"utility_perk": "cease_desist",
			"greeting": "Keep your voice down and your receipts clean. I bill in six-minute bursts.",
			"rumors": [
				"Even megacorp turrets stall when buried under a triple-stamped injunction.",
				"Forty credits covers the filing fee to scrub your latest Heat spike.",
				"Never sign a corporate waiver on an empty stomach—or under crossfire.",
			],
			"chaos_lines": [
				"CEASE AND DESIST, SUBSECTION FOUR!",
				"YOU ARE HEREBY SERVED, ROBOT!",
				"MY CLIENT PLEADS COVER!",
			],
		},
		{
			"id": "npc_11_journalist",
			"name": "Mina Press",
			"role": "Field Journalist",
			"category": "profession",
			"iq_tier": 11,
			"states": [],
			"biome": "",
			"accent_color": "#FB7185",
			"coat_color": "#334155",
			"hat_style": "beret",
			"favor_type": "press_tip",
			"favor_label": "Share Exclusive (+20c)",
			"utility_perk": "livestream_credits",
			"greeting": "On the record? Off the record? Either way, make sure the lighting's dramatic.",
			"rumors": [
				"Live action clips sell fast on independent feeds—every skirmish pays out.",
				"The city's real boss fight isn't the turrets, it's the PR department hiding them.",
				"Take cover behind solid steel; drywall makes terrible front-page photography.",
			],
			"chaos_lines": [
				"WE'RE LIVE! TIP JAR LINK'S ACTIVE!",
				"CHAT, ARE YOU SEEING THIS?! (+CREDITS)",
				"CAMERA ROLLING FROM BEHIND COVER!",
			],
		},
		{
			"id": "npc_12_scientist",
			"name": "Dr. Aris Quark",
			"role": "Applied Scientist",
			"category": "profession",
			"iq_tier": 12,
			"states": [],
			"biome": "",
			"accent_color": "#2DD4BF",
			"coat_color": "#F1F5F9",
			"hat_style": "goggles",
			"favor_type": "quantum_ping",
			"favor_label": "EMP Scan & Intel",
			"utility_perk": "disrupt_drone",
			"greeting": "Fascinating! Your shield harmonics are vibrating at nearly reckless frequencies.",
			"rumors": [
				"Localized electromagnetic bursts drop patrol optics for roughly three seconds.",
				"Observe the energy color of enemy barriers: shock breaks cyan, corrosive melts armor.",
				"Statistical survival improves dramatically when you flank from elevated terrain.",
			],
			"chaos_lines": [
				"INDUCING HARMONIC SCRAMBLE—NOW!",
				"FASCINATING BLAST RADIUS! TAKING COVER!",
				"MICRO-EMP DEPLOYED ON NEAREST UNIT!",
			],
		},

		# --- 6 BIOME LOCALS ---
		{
			"id": "npc_reg_southwest_cowboy",
			"name": "Colt Dusttrail",
			"role": "Southwest Cowboy",
			"category": "biome",
			"iq_tier": 6,
			"states": [],
			"biome": "orbital_scrapyard",
			"accent_color": "#E09F3E",
			"coat_color": "#7F4F24",
			"hat_style": "cowboy",
			"favor_type": "ammo_trade",
			"favor_label": "Swap 25c -> Slugs",
			"utility_perk": "toss_debris",
			"greeting": "Out in this scrap desert, shade is rare and spare brass is rarer.",
			"rumors": [
				"Wind carries drone buzz half a mile across the red sand.",
				"Never park a hover rig facing downhill when a sand squall rolls in.",
			],
			"chaos_lines": [
				"YEEHAW, SCRAP HEAPS—TAKE THIS!",
				"DUCK BEHIND THE ROCKS, PARTNER!",
			],
		},
		{
			"id": "npc_reg_mountain_lumberjack",
			"name": "Bram Pineaxe",
			"role": "Mountain Lumberjack",
			"category": "biome",
			"iq_tier": 5,
			"states": [],
			"biome": "cryo_server_tundra",
			"accent_color": "#D62828",
			"coat_color": "#9B2226",
			"hat_style": "beanie",
			"favor_type": "scrap_gift",
			"favor_label": "Get Timber Patch",
			"utility_perk": "toss_debris",
			"greeting": "Cold enough out here to freeze the firmware straight off a scout bot.",
			"rumors": [
				"Frozen server racks hum louder just before a patrol sweeps through.",
				"Thick pine trunks stop stray pulse bolts better than corporate fences.",
			],
			"chaos_lines": [
				"TIMBER, YOU OVERPRICED TOASTER!",
				"STAY LOW IN THE DRIFTS!",
			],
		},
		{
			"id": "npc_reg_bayou_captain",
			"name": "Capt. Beau Cypress",
			"role": "Bayou Captain",
			"category": "biome",
			"iq_tier": 6,
			"states": [],
			"biome": "toxic_server_swamp",
			"accent_color": "#52B788",
			"coat_color": "#386641",
			"hat_style": "cap",
			"favor_type": "shield_boost",
			"favor_label": "Swamp Coolant Tonic",
			"utility_perk": "toss_debris",
			"greeting": "Keep your boots dry and your scanner low—this bayou bites back.",
			"rumors": [
				"Coolant runoff fog hides ground footsteps from thermal optics.",
				"Stilt boardwalks creak loud, so drop fast if a gunfight breaks out.",
			],
			"chaos_lines": [
				"WATCH THE MUD, CHERE—COVER UP!",
				"FEED THAT DRONE TO THE REEDS!",
			],
		},
		{
			"id": "npc_reg_coastal_surfer",
			"name": "Kai Saltbreak",
			"role": "Coastal Surfer",
			"category": "biome",
			"iq_tier": 5,
			"states": [],
			"biome": "volcanic_foundry",
			"accent_color": "#00B4D8",
			"coat_color": "#0077B6",
			"hat_style": "none",
			"favor_type": "speed_boost",
			"favor_label": "Wax Boots (+Speed)",
			"utility_perk": "toss_debris",
			"greeting": "Heat vents make wild swells, dude. Ride the updrafts and stay loose.",
			"rumors": [
				"Obsidian flats give super clean sightlines if you're running fast.",
				"Don't sweat the megacorp sirens—most patrols wipe out on the turns.",
			],
			"chaos_lines": [
				"WHOA, GNARLY SHRAPNEL—DROP IN!",
				"BAIL BEHIND THAT BARRIER, DUDE!",
			],
		},
		{
			"id": "npc_reg_plains_farmer",
			"name": "Harlan Grainfield",
			"role": "Plains Farmer",
			"category": "biome",
			"iq_tier": 6,
			"states": [],
			"biome": "corp_wasteland",
			"accent_color": "#E9C46A",
			"coat_color": "#606C38",
			"hat_style": "cowboy",
			"favor_type": "snack_heal",
			"favor_label": "Share Harvest Snack",
			"utility_perk": "toss_debris",
			"greeting": "Long horizon out here. You can spot a trouble convoy ten minutes early.",
			"rumors": [
				"Old silo foundations make dead-reliable cover when the wind carries lasers.",
				"Corp scouts hate dirt roads—throws off their fancy suspension sensors.",
			],
			"chaos_lines": [
				"GET OFF MY TURNIP PATCH, BOT!",
				"HEAD FOR THE STONE WALL!",
			],
		},
		{
			"id": "npc_reg_metro_commuter",
			"name": "Sloane Rushhour",
			"role": "Metro Commuter",
			"category": "biome",
			"iq_tier": 7,
			"states": [],
			"biome": "neon_megacity_ruins",
			"accent_color": "#A78BFA",
			"coat_color": "#475569",
			"hat_style": "headphones",
			"favor_type": "corp_tip",
			"favor_label": "Traffic Shortcut Tip",
			"utility_perk": "cover_call",
			"greeting": "If this firefight delays the crosstown pod again, I'm filing a formal sigh.",
			"rumors": [
				"Stay clear of the main ring lane during rush hour—drivers don't brake for anyone.",
				"News holos flicker right before an ambush squad drops in.",
			],
			"chaos_lines": [
				"GREAT, ANOTHER DELAY!",
				"EXCUSE ME, TAKING COVER HERE!",
			],
		},

		# --- 20 STATE-SPECIFIC LOCALS ---
		{
			"id": "npc_reg_fl_gator_wrangler",
			"name": "Cletus Snapjaw",
			"role": "FL Gator Wrangler",
			"category": "state",
			"iq_tier": 5,
			"states": ["FL"],
			"biome": "toxic_server_swamp",
			"accent_color": "#2A9D8F",
			"coat_color": "#556B2F",
			"hat_style": "cowboy",
			"favor_type": "shield_boost",
			"favor_label": "Gator-Scale Rub (+Shd)",
			"utility_perk": "toss_debris",
			"greeting": "If it snaps, hiss louder. Works on gators and compliance drones alike.",
			"rumors": [
				"Swamp gators chewed through two fiber trunks last night. Best outage ever.",
				"Never run straight down the causeway—zig-zag like you owe rent to a reptile.",
			],
			"chaos_lines": [
				"I WRESTLED BIGGER STUFF THAN THAT!",
				"CHOMP ON THIS WRENCH, CLANKER!",
			],
		},
		{
			"id": "npc_reg_me_lobsterman",
			"name": "Gideon Trapline",
			"role": "ME Lobsterman",
			"category": "state",
			"iq_tier": 6,
			"states": ["ME"],
			"biome": "cryo_server_tundra",
			"accent_color": "#F4A261",
			"coat_color": "#D97706",
			"hat_style": "beanie",
			"favor_type": "snack_heal",
			"favor_label": "Hot Chowder Cup (+HP)",
			"utility_perk": "toss_debris",
			"greeting": "Ayuh, storm's rollin' in. Keep yer traps weighted and yer shields charged.",
			"rumors": [
				"Pulled up a soggy corp beacon in a lobster cage this morning. Scrap pays fine.",
				"Fog off the harbor scrambles optical locks better than fancy tech.",
			],
			"chaos_lines": [
				"AYUH, GET BEHIND THE PILINGS!",
				"WATCH THE LINE—INCOMING!",
			],
		},
		{
			"id": "npc_reg_ny_hotdog_vendor",
			"name": "Sal Mustard",
			"role": "NY Hotdog Vendor",
			"category": "state",
			"iq_tier": 5,
			"states": ["NY"],
			"biome": "neon_megacity_ruins",
			"accent_color": "#EF4444",
			"coat_color": "#1E293B",
			"hat_style": "cap",
			"favor_type": "snack_heal",
			"favor_label": "Street Cart Dog (+HP)",
			"utility_perk": "sell_food",
			"greeting": "Mustard, kraut, or cover behind the cart—make up your mind fast!",
			"rumors": [
				"Three blocks east there's always a patrol car with bad brakes and good loot.",
				"Keep your wallet zipped and your reload quick in midtown.",
			],
			"chaos_lines": [
				"AY, I'M FRYIN' HERE!",
				"HOT DOGS! FIVE CREDITS, EXTRA COVER!",
			],
		},
		{
			"id": "npc_reg_tn_country_rocker",
			"name": "Jolene Twang",
			"role": "TN Country Rocker",
			"category": "state",
			"iq_tier": 6,
			"states": ["TN"],
			"biome": "neon_megacity_ruins",
			"accent_color": "#EC4899",
			"coat_color": "#7C2D12",
			"hat_style": "cowboy",
			"favor_type": "shield_boost",
			"favor_label": "Encore Anthem (+Shd)",
			"utility_perk": "cover_call",
			"greeting": "Turn the amp past eleven and even the corporate towers start humming along.",
			"rumors": [
				"Backstage alleys around the ridge have great acoustics and loose ammo crates.",
				"Half the mercenaries here just want an autograph—shoot first anyway.",
			],
			"chaos_lines": [
				"WHOA, PYROTECHNICS! HIT COVER!",
				"PLAY IT LOUD AND DUCK LOW!",
			],
		},
		{
			"id": "npc_reg_la_jazz_musician",
			"name": "Miles Brass",
			"role": "LA Jazz Musician",
			"category": "state",
			"iq_tier": 7,
			"states": ["LA"],
			"biome": "toxic_server_swamp",
			"accent_color": "#A855F7",
			"coat_color": "#312E81",
			"hat_style": "beret",
			"favor_type": "speed_boost",
			"favor_label": "Jazz Tempo (+Speed)",
			"utility_perk": "cover_call",
			"greeting": "Don't rush the beat, friend. Slide between the bullets like a smooth solo.",
			"rumors": [
				"Watch the rhythm of the searchlights—every third sweep leaves a wide gap.",
				"Good music keeps folks calm when the megacorp speakers start squawking.",
			],
			"chaos_lines": [
				"IMPROVISING SOME COVER, DIG?",
				"THAT DRONE'S WAY OFF-KEY!",
			],
		},
		{
			"id": "npc_reg_nv_high_roller",
			"name": "Velvet Ace",
			"role": "NV High Roller",
			"category": "state",
			"iq_tier": 7,
			"states": ["NV"],
			"biome": "orbital_scrapyard",
			"accent_color": "#FFD166",
			"coat_color": "#581C87",
			"hat_style": "none",
			"favor_type": "gamble_credits",
			"favor_label": "Gamble 30c (50/50 -> 75c)",
			"utility_perk": "cover_call",
			"greeting": "Feeling lucky, hotshot? Out here the house wins unless you bring bigger odds.",
			"rumors": [
				"Smugglers settle bets behind the neon sign after every siren cycle.",
				"Double down when Corporate Heat dips—cash moves quieter.",
			],
			"chaos_lines": [
				"HEY! DON'T BUST MY STREAK!",
				"HIGH STAKES, LOW COVER!",
			],
		},
		{
			"id": "npc_reg_ca_tech_founder",
			"name": "Bryn Disrupt",
			"role": "CA Tech Founder",
			"category": "state",
			"iq_tier": 9,
			"states": ["CA"],
			"biome": "volcanic_foundry",
			"accent_color": "#06B6D4",
			"coat_color": "#0F172A",
			"hat_style": "none",
			"favor_type": "hack_ping",
			"favor_label": "Beta Scan (Loot/Drones)",
			"utility_perk": "disrupt_drone",
			"greeting": "We're pivoting firefights into a decentralized synergy platform. Interested?",
			"rumors": [
				"The rival megacorp left an unpatched firmware endpoint right on the main hub.",
				"Always iterate your loadout—old optics lose value overnight.",
			],
			"chaos_lines": [
				"PUSHING HOTFIX TO DRONE FIRMWARE!",
				"MOVE FAST, DON'T GET HIT!",
			],
		},
		{
			"id": "npc_reg_ca_hollywood_star",
			"name": "Trixie Marquee",
			"role": "CA Hollywood Star",
			"category": "state",
			"iq_tier": 6,
			"states": ["CA"],
			"biome": "volcanic_foundry",
			"accent_color": "#F472B6",
			"coat_color": "#9D174D",
			"hat_style": "visor",
			"favor_type": "press_tip",
			"favor_label": "Autograph Tip (+20c)",
			"utility_perk": "livestream_credits",
			"greeting": "Darling, get my good side—and maybe sweep those patrol drones out of frame.",
			"rumors": [
				"Stunt coordinators say heavy concrete planters photograph amazingly in slow motion.",
				"Big-budget explosions pay great residuals if someone catches them live.",
			],
			"chaos_lines": [
				"STUNT DOUBLE! WHERE'S MY COVER?!",
				"KEEP ROLLING, THIS IS GOLD!",
			],
		},
		{
			"id": "npc_reg_hi_volcano_surfer",
			"name": "Lani Magma",
			"role": "HI Volcano Surfer",
			"category": "state",
			"iq_tier": 6,
			"states": ["HI"],
			"biome": "volcanic_foundry",
			"accent_color": "#FB923C",
			"coat_color": "#EA580C",
			"hat_style": "none",
			"favor_type": "speed_boost",
			"favor_label": "Island Rush (+Speed)",
			"utility_perk": "toss_debris",
			"greeting": "Aloha! Heat makes the air fast—great for carving past slow turrets.",
			"rumors": [
				"Basalt ridges around the caldera soak up shockwaves real nice.",
				"Watch the ember vents; they spark right before the wind shifts.",
			],
			"chaos_lines": [
				"WHOA, HOT DROP—FLOW AROUND IT!",
				"RIDE THE BLAST WAVE, BRAH!",
			],
		},
		{
			"id": "npc_reg_wa_coffee_barista",
			"name": "Pip Espresso",
			"role": "WA Coffee Barista",
			"category": "state",
			"iq_tier": 7,
			"states": ["WA"],
			"biome": "volcanic_foundry",
			"accent_color": "#84CC16",
			"coat_color": "#3F6212",
			"hat_style": "beanie",
			"favor_type": "speed_boost",
			"favor_label": "Triple Shot (+Speed/HP)",
			"utility_perk": "sell_food",
			"greeting": "Oat-milk quad shot? It's practically jet fuel with foam art.",
			"rumors": [
				"Half the geothermal techs tip in spare shield capacitors at sunrise.",
				"Rain glare hides shiny chrome gear—good time to flank.",
			],
			"chaos_lines": [
				"I JUST STEAMED THAT MILK!",
				"GRAB AN ESPRESSO AND DUCK!",
			],
		},
		{
			"id": "npc_reg_ak_bush_pilot",
			"name": "Bodie Frostwing",
			"role": "AK Bush Pilot",
			"category": "state",
			"iq_tier": 7,
			"states": ["AK"],
			"biome": "cryo_server_tundra",
			"accent_color": "#60A5FA",
			"coat_color": "#1D4ED8",
			"hat_style": "goggles",
			"favor_type": "repair_or_boost",
			"favor_label": "Patch Thrusters / Boost",
			"utility_perk": "toss_debris",
			"greeting": "If it flies, I can land it on a postage stamp. If it sparks, I'll tape it.",
			"rumors": [
				"Upwind valleys keep corporate recon drones bouncing like tin cans.",
				"Cold air gives hover thrusters an extra kick off the pad.",
			],
			"chaos_lines": [
				"CROSSWIND INCOMING—GET LOW!",
				"EATING ICE-PACKED DEBRIS, BOT!",
			],
		},
		{
			"id": "npc_reg_co_snowboarder",
			"name": "Zane Powder",
			"role": "CO Snowboarder",
			"category": "state",
			"iq_tier": 5,
			"states": ["CO"],
			"biome": "cryo_server_tundra",
			"accent_color": "#38BDF8",
			"coat_color": "#0284C7",
			"hat_style": "goggles",
			"favor_type": "speed_boost",
			"favor_label": "Slope Wax (+Speed)",
			"utility_perk": "toss_debris",
			"greeting": "Thin air, sick peaks, zero patience for corporate lift tickets.",
			"rumors": [
				"Fresh cryo frost doubles slide speed down the plaza ramps.",
				"Jump the low rails instead of running around—throws off patrol aim.",
			],
			"chaos_lines": [
				"AVALANCHE VIBES! SHRED TO COVER!",
				"SICK EXPLOSION, BRO!",
			],
		},
		{
			"id": "npc_reg_tx_bbq_pitmaster",
			"name": "Bubba Hickory",
			"role": "TX BBQ Pitmaster",
			"category": "state",
			"iq_tier": 6,
			"states": ["TX"],
			"biome": "corp_wasteland",
			"accent_color": "#F97316",
			"coat_color": "#7C2D12",
			"hat_style": "cowboy",
			"favor_type": "snack_heal",
			"favor_label": "Smoked Brisket (+HP)",
			"utility_perk": "toss_debris",
			"greeting": "Slow smoke, heavy iron, and don't you dare ask for ketchup.",
			"rumors": [
				"The big depot road gets ambushed often—keep a full mag when you pass through.",
				"Steel smoker lids deflect stray kinetic rounds like a champ.",
			],
			"chaos_lines": [
				"DON'T YOU SPILL MY BRISKET!",
				"GET BACK, TIN-HORN!",
			],
		},
		{
			"id": "npc_reg_az_desert_prospector",
			"name": "Pecos Pickaxe",
			"role": "AZ Desert Prospector",
			"category": "state",
			"iq_tier": 5,
			"states": ["AZ"],
			"biome": "orbital_scrapyard",
			"accent_color": "#F59E0B",
			"coat_color": "#92400E",
			"hat_style": "cowboy",
			"favor_type": "scrap_gift",
			"favor_label": "Share Copper Ore (+20c)",
			"utility_perk": "toss_debris",
			"greeting": "Old mines hold copper; new craters hold shiny busted drone cores.",
			"rumors": [
				"Sun glare masks drop-pod trails until they're practically overhead.",
				"Tap hollow rock faces—sometimes smugglers stash crates right behind 'em.",
			],
			"chaos_lines": [
				"STRIKE! WAIT—THAT'S INCOMING!",
				"HEAD FOR THE GULCH, KID!",
			],
		},
		{
			"id": "npc_reg_wi_cheese_fanatic",
			"name": "Gordy Cheddar",
			"role": "WI Cheese Fanatic",
			"category": "state",
			"iq_tier": 5,
			"states": ["WI"],
			"biome": "cryo_server_tundra",
			"accent_color": "#FACC15",
			"coat_color": "#CA8A04",
			"hat_style": "wedge",
			"favor_type": "snack_heal",
			"favor_label": "Curds Basket (+HP)",
			"utility_perk": "sell_food",
			"greeting": "Ope! Squeeze right past me, got a fresh squeaky batch of curds right here.",
			"rumors": [
				"Nothing brings a town together like cold weather and deep-fried cheese.",
				"Corp scouts always slide wide on icy corners—easy targets.",
			],
			"chaos_lines": [
				"OPE, SORRY, TAKING COVER!",
				"PROTECT THE CURDS AT ALL COSTS!",
			],
		},
		{
			"id": "npc_reg_mi_auto_engineer",
			"name": "Darnell Torque",
			"role": "MI Auto Engineer",
			"category": "state",
			"iq_tier": 8,
			"states": ["MI"],
			"biome": "orbital_scrapyard",
			"accent_color": "#3B82F6",
			"coat_color": "#1E3A8A",
			"hat_style": "hardhat",
			"favor_type": "repair_or_boost",
			"favor_label": "Tune Drive / Repair",
			"utility_perk": "disrupt_drone",
			"greeting": "Give me twenty minutes and a torque wrench, I'll double your horsepower.",
			"rumors": [
				"Patrol chassis welds crack right under the rear axle—hit 'em low.",
				"Their drone motors whine at 4 kHz before they overheat.",
			],
			"chaos_lines": [
				"SHORTING THAT SERVO LOOP—NOW!",
				"CHASSIS DIAGNOSTIC: GET TO COVER!",
			],
		},
		{
			"id": "npc_reg_pa_steelworker",
			"name": "Hank Girder",
			"role": "PA Steelworker",
			"category": "state",
			"iq_tier": 6,
			"states": ["PA"],
			"biome": "volcanic_foundry",
			"accent_color": "#94A3B8",
			"coat_color": "#475569",
			"hat_style": "hardhat",
			"favor_type": "shield_boost",
			"favor_label": "Steel Shim (+Shd)",
			"utility_perk": "toss_debris",
			"greeting": "Three rivers, ten bridges, and zero tolerance for cheap corporate rivets.",
			"rumors": [
				"Foundry beams soak blast waves better than any hologram shield.",
				"Keep moving when the sirens hit—standing still just paints a target.",
			],
			"chaos_lines": [
				"CATCH A RIVET, METAL-HEAD!",
				"GET BEHIND THE I-BEAM!",
			],
		},
		{
			"id": "npc_reg_ma_college_prof",
			"name": "Prof. Lydia Syntax",
			"role": "MA College Professor",
			"category": "state",
			"iq_tier": 10,
			"states": ["MA"],
			"biome": "neon_megacity_ruins",
			"accent_color": "#8B5CF6",
			"coat_color": "#4C1D95",
			"hat_style": "beret",
			"favor_type": "quantum_ping",
			"favor_label": "Tactical Briefing",
			"utility_perk": "disrupt_drone",
			"greeting": "Do keep up—this urban layout is a textbook example of flawed zoning.",
			"rumors": [
				"Note the predictable patrol spacing: exploit the blind arc behind corners.",
				"High-IQ tactics beat brute firepower every semester.",
			],
			"chaos_lines": [
				"POP QUIZ: FLANKING VECTOR ALPHA!",
				"DEPLOYING SIGNAL INTERFERENCE!",
			],
		},
		{
			"id": "npc_reg_dc_policy_wonk",
			"name": "Claire Redtape",
			"role": "DC Policy Wonk",
			"category": "state",
			"iq_tier": 9,
			"states": ["DC", "MD", "VA"],
			"biome": "neon_megacity_ruins",
			"accent_color": "#64748B",
			"coat_color": "#0F172A",
			"hat_style": "none",
			"favor_type": "reduce_heat",
			"favor_label": "Lobby Waiver (-Heat, 40c)",
			"utility_perk": "cease_desist",
			"greeting": "Between committee hearings, I can quietly bury your latest incident report.",
			"rumors": [
				"Corporate security runs strictly on quarterly permits—delay their paperwork and they stall.",
				"Heat cools fastest when you rotate out of the patrol loop for half a minute.",
			],
			"chaos_lines": [
				"FREEZE! PENDING SUBCOMMITTEE REVIEW!",
				"YOUR PERMIT JUST GOT REVOKED, BOT!",
			],
		},
		{
			"id": "npc_reg_ky_derby_aristocrat",
			"name": "Beaumont Furlong",
			"role": "KY Derby Aristocrat",
			"category": "state",
			"iq_tier": 7,
			"states": ["KY"],
			"biome": "corp_wasteland",
			"accent_color": "#F59E0B",
			"coat_color": "#065F46",
			"hat_style": "cowboy",
			"favor_type": "gamble_credits",
			"favor_label": "Place Wager 30c (50/50)",
			"utility_perk": "cover_call",
			"greeting": "A crisp morning for racing, darling—even if the thoroughbreds hover now.",
			"rumors": [
				"Back-stretch wagering pays generously whenever a supply convoy misses its split.",
				"Manners matter, even while diving behind a marble balustrade.",
			],
			"chaos_lines": [
				"WELL, I NEVER—MIND THE HAT!",
				"GALLOP TO COVER, QUICKLY!",
			],
		},
	]

	for raw in defs:
		var d := raw.duplicate(true)
		d["accent"] = Color.from_string(str(d.get("accent_color", "#38BDF8")), Color(0.22, 0.74, 0.97))
		d["coat"] = Color.from_string(str(d.get("coat_color", "#334155")), Color(0.2, 0.25, 0.33))
		_all_archetypes.append(d)
		_by_id[str(d["id"])] = d
		var cat := str(d.get("category", "profession"))
		if cat == "profession":
			_profession_list.append(d)
		elif cat == "biome":
			var b := str(d.get("biome", ""))
			if not b.is_empty():
				_biome_map[b] = d


static func get_all_archetypes() -> Array[Dictionary]:
	ensure_loaded()
	return _all_archetypes.duplicate(true)


static func get_archetype(npc_id: String) -> Dictionary:
	ensure_loaded()
	var clean := npc_id.to_lower().strip_edges()
	if _by_id.has(clean):
		return (_by_id[clean] as Dictionary).duplicate(true)
	return {}


static func get_profession_archetypes() -> Array[Dictionary]:
	ensure_loaded()
	return _profession_list.duplicate(true)


static func get_state_locals(state_code: String) -> Array[Dictionary]:
	ensure_loaded()
	var code := state_code.to_upper().strip_edges()
	var out: Array[Dictionary] = []
	if code.is_empty():
		return out
	for d in _all_archetypes:
		if str(d.get("category", "")) == "state":
			var states: Array = d.get("states", [])
			if code in states:
				out.append(d.duplicate(true))
	return out


static func get_biome_local(biome_id: String) -> Dictionary:
	ensure_loaded()
	var clean := biome_id.to_lower().strip_edges()
	if _biome_map.has(clean):
		return (_biome_map[clean] as Dictionary).duplicate(true)
	return (_biome_map.get("neon_megacity_ruins", {}) as Dictionary).duplicate(true)


static func resolve_portrait_path(npc_id: String) -> String:
	var clean := npc_id.to_lower().strip_edges()
	if clean.is_empty():
		return ""
	return PORTRAITS_DIR.path_join("%s.jpg" % clean)


static func load_portrait_texture(npc_id: String) -> Texture2D:
	var clean := npc_id.to_lower().strip_edges()
	if _portrait_cache.has(clean):
		return _portrait_cache[clean] as Texture2D
	var path := resolve_portrait_path(clean)
	if path.is_empty():
		return null
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var gpath := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(gpath):
			var img := Image.load_from_file(gpath)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_portrait_cache[clean] = tex
	return tex


static func resolve_glb_path(npc_id: String) -> String:
	var clean := npc_id.to_lower().strip_edges()
	if _glb_path_cache.has(clean):
		return str(_glb_path_cache[clean])
	var candidate := MODELS_DIR.path_join("%s.glb" % clean)
	var found := ""
	if ResourceLoader.exists(candidate) or FileAccess.file_exists(ProjectSettings.globalize_path(candidate)) or FileAccess.file_exists(candidate):
		found = candidate
	_glb_path_cache[clean] = found
	return found


static func get_iq_badge_color(iq_tier: int) -> Color:
	if iq_tier <= 3:
		return Color(1.0, 0.56, 0.24) # Warm goofy orange
	if iq_tier <= 7:
		return Color(0.24, 0.86, 1.0) # Street cyan
	return Color(0.26, 0.96, 0.62) # High-IQ emerald


static func pick_random_line(lines: Variant, fallback: String) -> String:
	if lines is Array and not (lines as Array).is_empty():
		var arr := lines as Array
		return str(arr[randi() % arr.size()])
	return fallback
