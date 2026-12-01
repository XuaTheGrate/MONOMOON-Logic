class_name RuleFalse
extends RuleBase

func to_json() -> Dictionary:
	return {
		"rule": "False_",
		"options": RuleOption.make_json(options),
		"filtered_resolution": false,
		"args": {}
	}
