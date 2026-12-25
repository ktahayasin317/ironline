class_name GameData
extends RefCounted
## Static design data shared by the menu, simulation, bots and HUD.

const TEAM_VANGUARD := 0
const TEAM_LEGION := 1
const TEAM_NAMES := ["VANGUARD", "LEGION"]
const TEAM_TAGS := ["VGD", "LGN"]
const TEAM_COLORS := [Color("#4dd9ff"), Color("#ff7a3d")]
const TEAM_COLORS_DIM := [Color("#1d5f75"), Color("#7a3a25")]
const TEAM_BASE_POS := [Vector3(0, 0, 122), Vector3(0, 0, -122)]
const TEAM_BASE_YAW := [0.0, PI]
const MAX_TICKETS := 320
const MATCH_DURATION := 1200.0
const CAPTURE_RADIUS := 25.0
const CAPTURE_TIME := 26.0
const RESPAWN_TIME := 5.0
const PLAYER_RADIUS := 0.4
const PLAYER_HEIGHT := 1.8
const MAP_HALF := 160.0

const POINTS := [
	{"letter": "A", "name": "HARBOR", "pos": Vector3(-82, 0, 58), "sector": "SOUTH-WEST"},
	{"letter": "B", "name": "FOUNDRY", "pos": Vector3(-42, 0, 10), "sector": "WEST"},
	{"letter": "C", "name": "CROSSROADS", "pos": Vector3(0, 0, -4), "sector": "CENTRAL"},
	{"letter": "D", "name": "RELAY", "pos": Vector3(46, 0, -44), "sector": "NORTH-EAST"},
	{"letter": "E", "name": "DEPOT", "pos": Vector3(84, 0, -72), "sector": "NORTH-EAST"},
]

const SPAWN_OFFSETS := [Vector3(-9, 0, -4), Vector3(9, 0, -4), Vector3(-18, 0, 6), Vector3(18, 0, 6), Vector3(0, 0, 12), Vector3(-24, 0, -12), Vector3(24, 0, -12)]

const CLASS_ORDER := ["leader", "rifleman", "medic", "support", "marksman", "at"]
const CLASS_INFO := {
	"leader": {
		"name": "SQUAD LEADER", "tag": "SL", "role": "COMMAND",
		"desc": "Leads the fireteam. Carries a carbine and a deployable RALLY BEACON so the squad can respawn forward.",
		"ability_name": "RALLY BEACON", "ability_key": "rally", "ability_cooldown": 14.0,
		"ability_desc": "Place a forward spawn beacon. Allies can deploy on it until it is overrun or expires.",
		"stats": {"MOBILITY": 8, "FIREPOWER": 7, "SUPPORT": 10, "ARMOR": 5},
	},
	"rifleman": {
		"name": "RIFLEMAN", "tag": "RF", "role": "ASSAULT",
		"desc": "The backbone of every push. A balanced automatic rifle with deep reserve ammunition.",
		"ability_name": "AMMO BAG", "ability_key": "ammo", "ability_cooldown": 28.0,
		"ability_desc": "Resupply magazines for yourself and nearby allies within 7 m.",
		"stats": {"MOBILITY": 8, "FIREPOWER": 8, "SUPPORT": 6, "ARMOR": 5},
	},
	"medic": {
		"name": "COMBAT MEDIC", "tag": "MD", "role": "SUPPORT",
		"desc": "Keeps the line breathing. Compact rifle with a fast cyclic rate and a trauma pulse ability.",
		"ability_name": "TRAUMA PULSE", "ability_key": "heal", "ability_cooldown": 24.0,
		"ability_desc": "Heal yourself and every friendly within 9 m for 55 health.",
		"stats": {"MOBILITY": 9, "FIREPOWER": 6, "SUPPORT": 10, "ARMOR": 5},
	},
	"support": {
		"name": "MACHINE GUNNER", "tag": "MG", "role": "SUPPRESSION",
		"desc": "An 80-round belt-fed light machine gun. Locks down lanes and pins enemy sections with sustained fire.",
		"ability_name": "AMMO CACHE", "ability_key": "ammo", "ability_cooldown": 34.0,
		"ability_desc": "Restock your belt and nearby allies' reserves within 7 m.",
		"stats": {"MOBILITY": 5, "FIREPOWER": 10, "SUPPORT": 7, "ARMOR": 6},
	},
	"marksman": {
		"name": "MARKSMAN", "tag": "MR", "role": "OVERWATCH",
		"desc": "A 4x optic and a hard-hitting 12-round designated marksman rifle. Controls open ground.",
		"ability_name": "STEADY AIM", "ability_key": "focus", "ability_cooldown": 26.0,
		"ability_desc": "Suppress weapon sway and reduce recoil by 50% for 7 seconds.",
		"stats": {"MOBILITY": 6, "FIREPOWER": 10, "SUPPORT": 4, "ARMOR": 4},
	},
	"at": {
		"name": "ANTI-ARMOR", "tag": "AT", "role": "ARMOR HUNTER",
		"desc": "Carbine plus a shoulder-fired launcher. Splash damage clears fortified positions and wrecks vehicles.",
		"ability_name": "LAUNCHER", "ability_key": "launcher", "ability_cooldown": 0.0,
		"ability_desc": "Press 2 to equip the R-7 launcher. Use G to quick-swap to it.",
		"stats": {"MOBILITY": 6, "FIREPOWER": 10, "SUPPORT": 3, "ARMOR": 5},
	},
}

const WEAPONS := {
	"v_carbine": {"name": "VK-4 CARBINE", "short": "VK-4", "class": "rifle", "damage": 27.0, "head_mult": 1.8, "rpm": 700.0, "mag": 30, "reserve": 180, "auto": true, "reload": 2.05, "spread": 0.72, "bloom": 0.22, "recoil": 0.62, "range": 190.0, "ads_fov": 58.0, "scope": false, "sound": "rifle_shot", "tracer": Color("#ffd27a"), "sights": "HOLO"},
	"v_compact": {"name": "VK-9 COMPACT", "short": "VK-9", "class": "rifle", "damage": 24.0, "head_mult": 1.8, "rpm": 800.0, "mag": 30, "reserve": 150, "auto": true, "reload": 1.95, "spread": 0.92, "bloom": 0.20, "recoil": 0.68, "range": 160.0, "ads_fov": 60.0, "scope": false, "sound": "rifle_shot", "tracer": Color("#9be8ff"), "sights": "IRON"},
	"v_lmg": {"name": "VK-74 LMG", "short": "VK-74", "class": "lmg", "damage": 30.0, "head_mult": 1.6, "rpm": 640.0, "mag": 80, "reserve": 160, "auto": true, "reload": 4.30, "spread": 1.55, "bloom": 0.10, "recoil": 0.50, "range": 230.0, "ads_fov": 56.0, "scope": false, "sound": "lmg_shot", "tracer": Color("#ffb252"), "sights": "HOLO", "suppression": 2.1},
	"v_dmr": {"name": "VK-12 DMR", "short": "VK-12", "class": "dmr", "damage": 70.0, "head_mult": 2.0, "rpm": 260.0, "mag": 12, "reserve": 48, "auto": false, "reload": 2.55, "spread": 0.16, "bloom": 0.95, "recoil": 1.45, "range": 340.0, "ads_fov": 22.0, "scope": true, "sound": "dmr_shot", "tracer": Color("#fff0b0"), "sights": "4X OPTIC"},
	"l_rifle": {"name": "LM-7 RIFLE", "short": "LM-7", "class": "rifle", "damage": 28.0, "head_mult": 1.8, "rpm": 660.0, "mag": 30, "reserve": 180, "auto": true, "reload": 2.15, "spread": 0.80, "bloom": 0.24, "recoil": 0.72, "range": 190.0, "ads_fov": 58.0, "scope": false, "sound": "rifle_shot", "tracer": Color("#ff9d5c"), "sights": "IRON"},
	"l_compact": {"name": "LM-9 COMPACT", "short": "LM-9", "class": "rifle", "damage": 25.0, "head_mult": 1.8, "rpm": 760.0, "mag": 30, "reserve": 150, "auto": true, "reload": 2.0, "spread": 0.95, "bloom": 0.22, "recoil": 0.76, "range": 160.0, "ads_fov": 60.0, "scope": false, "sound": "rifle_shot", "tracer": Color("#ffac6b"), "sights": "IRON"},
	"l_lmg": {"name": "LM-74 LMG", "short": "LM-74", "class": "lmg", "damage": 31.0, "head_mult": 1.6, "rpm": 620.0, "mag": 80, "reserve": 160, "auto": true, "reload": 4.4, "spread": 1.65, "bloom": 0.11, "recoil": 0.55, "range": 230.0, "ads_fov": 56.0, "sphere": false, "scope": false, "sound": "lmg_shot", "tracer": Color("#ff9d5c"), "sights": "IRON", "suppression": 2.1},
	"l_dmr": {"name": "LM-12 DMR", "short": "LM-12", "class": "dmr", "damage": 72.0, "head_mult": 2.0, "rpm": 250.0, "mag": 12, "reserve": 48, "auto": false, "reload": 2.65, "spread": 0.18, "bloom": 1.0, "recoil": 1.5, "range": 340.0, "ads_fov": 22.0, "scope": true, "sound": "dmr_shot", "tracer": Color("#ffac6b"), "sights": "4X OPTIC"},
	"pistol": {"name": "P-9 SIDEARM", "short": "P-9", "class": "pistol", "damage": 28.0, "head_mult": 1.8, "rpm": 400.0, "mag": 15, "reserve": 60, "auto": false, "reload": 1.55, "spread": 0.62, "bloom": 0.30, "recoil": 0.74, "range": 85.0, "ads_fov": 64.0, "scope": false, "sound": "pistol_shot", "tracer": Color("#ffe4a0"), "sights": "IRON"},
	"launcher": {"name": "R-7 LAUNCHER", "short": "R-7", "class": "launcher", "damage": 165.0, "head_mult": 1.0, "rpm": 26.0, "mag": 1, "reserve": 2, "auto": false, "reload": 4.2, "spread": 0.25, "bloom": 0.0, "recoil": 2.4, "range": 280.0, "ads_fov": 55.0, "scope": false, "sound": "rocket_fire", "tracer": Color("#ffbc6a"), "sights": "IRON", "rocket": true, "blast": 7.5},
}

const BOT_NAMES_VANGUARD := ["KESTREL", "MORROW", "HALCYON", "RIVET", "SABLE", "ORISON", "TALLOW", "VECTOR", "LARK", "CINDER", "PATCH", "ATLAS"]
const BOT_NAMES_LEGION := ["RAVEN", "TALON", "BRICK", "OSSUARY", "MAGNET", "CINDER", "VULTURE", "CASK", "STRYK", "HOLLOW", "ASH", "GHOUL"]
const BOT_CLASSES := ["rifleman", "rifleman", "medic", "support", "leader", "marksman", "rifleman", "at"]
const MAP_LABEL := "KESTREL VALLEY"
const MODE_LABEL := "CONTROL // 5 OBJECTIVES"


static func loadout_for(class_id: String, team: int) -> Dictionary:
	var weapons: Array[String] = []
	match class_id:
		"leader":
			weapons = ["v_carbine" if team == TEAM_VANGUARD else "l_rifle", "pistol"]
		"rifleman", "at":
			weapons = ["v_carbine" if team == TEAM_VANGUARD else "l_rifle", "pistol"]
		"medic":
			weapons = ["v_compact" if team == TEAM_VANGUARD else "l_compact", "pistol"]
		"support":
			weapons = ["v_lmg" if team == TEAM_VANGUARD else "l_lmg", "pistol"]
		"marksman":
			weapons = ["v_dmr" if team == TEAM_VANGUARD else "l_dmr", "pistol"]
		_:
			weapons = ["v_carbine" if team == TEAM_VANGUARD else "l_rifle", "pistol"]
	if class_id == "at":
		weapons.append("launcher")
	return {"weapons": weapons, "info": CLASS_INFO[class_id]}


static func point_label(index: int) -> String:
	return "%s // %s" % [POINTS[index]["letter"], POINTS[index]["name"]]


static func team_color(team: int) -> Color:
	return TEAM_COLORS[clampi(team, 0, 1)]


static func control_color(owner: int) -> Color:
	match owner:
		TEAM_VANGUARD:
			return Color("#4dd9ff")
		TEAM_LEGION:
			return Color("#ff7a3d")
		_:
			return Color("#a8b5b4")


static func safe_hex(color: Color) -> String:
	return "#" + color.to_html(false)


static func class_loadout_label(class_id: String, team: int) -> String:
	var loadout := loadout_for(class_id, team)
	var names: Array[String] = []
	for wid in loadout["weapons"]:
		names.append(WEAPONS[wid]["name"])
	return "  +  ".join(names)
