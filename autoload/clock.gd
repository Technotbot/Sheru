extends Node
## In-game time of day and weather. One game day lasts `day_length_sec` real seconds.

signal hour_changed(hour: int)
signal weather_changed(weather: String)

var day_length_sec: float = 24.0 * 60.0     # 24 real minutes per game day
var time_of_day: float = 9.0                 # hours, 0..24
var day: int = 1
var weather: String = "clear"                # clear / overcast / rain
var paused: bool = false
var _last_hour: int = -1
var _weather_timer: float = 300.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()

func _process(delta: float) -> void:
	if paused:
		return
	time_of_day += delta * 24.0 / day_length_sec
	if time_of_day >= 24.0:
		time_of_day -= 24.0
		day += 1
	var h := int(time_of_day)
	if h != _last_hour:
		_last_hour = h
		hour_changed.emit(h)
	_weather_timer -= delta
	if _weather_timer <= 0.0:
		_weather_timer = rng.randf_range(240.0, 600.0)
		var roll := rng.randf()
		set_weather("rain" if roll < 0.25 else ("overcast" if roll < 0.5 else "clear"))

func set_weather(w: String) -> void:
	if w != weather:
		weather = w
		weather_changed.emit(w)

func is_night() -> bool:
	return time_of_day < 6.0 or time_of_day > 19.5

func road_grip() -> float:
	return 0.78 if weather == "rain" else 1.0

func density_factor() -> float:
	## Traffic and crowd density by hour: peaks at 9 and 19, quiet at 3 am.
	var t := time_of_day
	var peak := maxf(exp(-pow(t - 9.0, 2) / 6.0), exp(-pow(t - 19.0, 2) / 6.0))
	var night := 0.35 if (t < 5.0 or t > 23.0) else 1.0
	return clampf((0.65 + 0.45 * peak) * night, 0.25, 1.1)

func clock_text() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	return "%02d:%02d" % [h, m]

func to_dict() -> Dictionary:
	return {"time_of_day": time_of_day, "day": day, "weather": weather}

func from_dict(d: Dictionary) -> void:
	time_of_day = clampf(float(d.get("time_of_day", 9.0)), 0.0, 23.99)
	day = int(d.get("day", 1))
	set_weather(str(d.get("weather", "clear")))
