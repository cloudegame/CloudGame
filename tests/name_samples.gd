extends SceneTree
## Примеры названий для каждой языковой семьи (для оценки звучания владельцем).
## Запуск: godot --headless -s res://tests/name_samples.gd [-- --count=10 --seed=1]

const Language = preload("res://scripts/sim/names/language.gd")
const NameGenerator = preload("res://scripts/sim/names/name_generator.gd")
const Families = preload("res://scripts/sim/names/families.gd")

const SAMPLE_KINDS := [
	[Language.MALE, "Мужские имена"],
	[Language.FEMALE, "Женские имена"],
	[Language.SETTLEMENT, "Поселения"],
	[Language.STATE, "Государства"],
	[Language.RIVER, "Реки"],
]


func _init() -> void:
	var count := 10
	var seed_value := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--count="):
			count = int(arg.get_slice("=", 1))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.get_slice("=", 1))
	for family in Families.IDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var gen = NameGenerator.new(Language.generate(family, rng), rng)
		print("### %s" % Families.title(family).capitalize())
		for pair in SAMPLE_KINDS:
			var names: Array = []
			for i in count:
				names.append(gen.generate(pair[0]))
			print("- %s: %s" % [pair[1], ", ".join(names)])
		print("")
	quit()
