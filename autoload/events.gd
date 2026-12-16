extends Node
## Global signal bus. Systems talk through these signals so they stay decoupled:
## a new system can listen without the sender knowing it exists.

# Player and world
signal player_spawned(player: Node3D)
signal player_entered_vehicle(vehicle: Node3D)
signal player_exited_vehicle(vehicle: Node3D)
signal player_died(cause: String)          # "wasted" or "busted"
signal player_respawned(anchor_id: String)

# Crime and police
signal crime_committed(kind: String, position: Vector3, victim: Node)
signal street_incident(kind: String, position: Vector3, source: Node)   # v0.6 street life: "crash", "fight"
signal wanted_changed(stars: int)
signal witness_reporting(active: bool)

# Money and progression
signal cash_changed(wallet: int, delta: int, reason: String)
signal flag_set(flag: String)
signal unlock_granted(unlock_id: String)
signal standing_changed(faction_id: String, value: int)

# Missions and jobs
signal mission_available(mission_id: String)
signal mission_started(mission_id: String)
signal mission_objective(text: String)
signal mission_completed(mission_id: String)
signal mission_failed(mission_id: String, reason: String)
signal job_started(job_id: String)
signal job_completed(job_id: String, pay: int)
signal job_failed(job_id: String, reason: String)

# UI
signal dialogue_line(speaker_id: String, text: String, subtitle: String)
signal dialogue_finished()
signal toast(text: String)
signal prompt(text: String)                # contextual "press E" prompt; "" hides
signal fade_requested(to_black: bool)
signal marker_set(id: String, position: Vector3, kind: String)
signal marker_cleared(id: String)

# Ads
signal ad_finished(placement: String, rewarded: bool)

# Interaction: an NPC or prop tells the player it can be used
signal interact_pressed()

# Phone (v0.8)
signal phone_toggled(is_open: bool)
signal combat_hit(target: Node, dmg: float, attacker: Node)   # v0.9 tutorial: someone landed a hit
signal phone_app_opened(app_id: String)
signal chat_received(sender_id: String, message_id: String)
signal photo_taken(path: String, clue_flag: String)
signal reel_posted(kind: String, views: int)
