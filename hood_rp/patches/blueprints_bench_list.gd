

## HOOD RP blueprints (J91): the bench's own list leaves out what only a blueprint makes (views/blueprints.gd). The
## server refuses those anyway. Not on an RP server: the game's full list.
## MIT License, Copyright (c) 2026 Rekington.
func __hood_rp_blueprint_list(recipes: Array[RecipeData]) -> Array[RecipeData]:
	var view: Variant = Engine.get_meta(&"hood_rp_blueprints") if Engine.has_meta(&"hood_rp_blueprints") else null
	if not view is Object or not is_instance_valid(view):
		return recipes
	var out: Array[RecipeData] = []
	for recipe: RecipeData in recipes:
		if not bool((view as Object).call(&"needs_blueprint", String(recipe.output_id))):
			out.append(recipe)
	return out
