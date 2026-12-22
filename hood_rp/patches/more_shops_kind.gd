## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, store_catalog.gd kind_of; it runs on the server too): the two shops and three street bars the
## game has no kind for (shop_rows.gd). Hard coded: a save is read before anything of ours is asked.
if business == &"skate_curb":
	return &"skate"
if business == &"furniture_lockup":
	return &"furniture"
if business in [&"bar_square", &"bar_tenements", &"bar_lockup"]:
	return &"bar"
