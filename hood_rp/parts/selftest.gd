extends Node
## HOOD RP self-test: a headless copy of the game joins an RP server like a player, runs CHECKS, writes a report and
## quits. Started by tools/tester/run_tester.py (see tools/tester/README.md).
##
## Does NOTHING unless the game was started with the user argument
##   -- --hood-rp-selftest=<report>
## so it is inert for real players. <report> is a user:// path without extension (a bare name goes under
## user://hood_rp_selftest/); the report is written as <report>.json and <report>.txt. Other user arguments:
##   --hood-rp-selftest-timeout=<seconds>   whole run, default 300; on timeout the report is written as it stands
##   --hood-rp-selftest-join=<host>:<port>  joins there itself if the game's own --join did not start a session
##   --hood-rp-selftest-mode=officer        runs OFFICER_CHECKS instead of CHECKS (the on-duty phone)
##   --hood-rp-selftest-announce=<token>    the announce check waits for a server announcement carrying it
##   --hood-rp-selftest-only=<areas>        only these, by comma: "banker" runs banker_*, "banker_options" that one
##                                          (docs/testing_rules.md)
##
## Adding a check: put its name in CHECKS and write `func _check_<name>() -> Dictionary` (it may await). Return
## _pass(detail, data), _fail(detail, data) or _skip(detail, data). Engine errors and warnings printed while a check
## runs are captured (an OS logger) and listed under that check in the report. Checks named voice_*, radio_* and
## call_* have no _check_ function here: FORWARDED sends them to parts/selftest_voice.gd, selftest_radio.gd and
## selftest_calls.gd (loaded as pieces by main.gd, reached through _view) by their has_check and run_check.
##
## Game and mod pieces used: Net (autoload/net_manager.gd), UIManager.find_window, PhoneWindow (_apps_box, _page,
## mod_page, show_page, _back_step), PauseWindow._refresh_players / _players_row, WorldRuntime.current.players_root,
## ApartmentZone.allows_at, the game's character_creator window
## (_on_randomize, _on_confirm), our views/phone_layout.gd (constants, open_app) and views/character_create.gd.

const MOD := "hood_rp"
const ARG := "--hood-rp-selftest="
const ARG_TIMEOUT := "--hood-rp-selftest-timeout="
const ARG_JOIN := "--hood-rp-selftest-join="
const ARG_MODE := "--hood-rp-selftest-mode="
const ARG_ANNOUNCE := "--hood-rp-selftest-announce="
const ARG_ONLY := "--hood-rp-selftest-only="
const BASE_CHECKS := ["join_identity", "rp_active", "character"]   # always run: the others stand on them
const DEFAULT_DIR := "user://hood_rp_selftest"
const DEFAULT_TIMEOUT := 300.0

## Run in this order. One function each: _check_<name>, or a FORWARDED piece's run_check.
const CHECKS := [
	"join_identity",
	"rp_active",
	"character",
	"newplayer_window", "newplayer_describe", "newplayer_map", "newplayer_cheats",   # somebody new (parts/selftest_newplayer.gd)
	"spawnback_window", "spawnback_moved", "spawnback_engine",   # coming back: bank, parking or last location (parts/selftest_spawnback.gd)
	"phone_layout",
	"phone_apps",
	"vehicles_icon",
	"pause_players",
	"server_body_hidden",
	"kastel_no_build",
	"announce",
	"binds",
	"keys_table",
	"keys_game_moves",
	"keys_phone_m",
	"keys_move_marks",
	"keys_mouse",
	"keys_priority",
	"keys_modes",
	"keys_aim_patch",
	"keys_guide",
	"menu_bind",
	"menu_opens",
	"menu_f5_me",
	"services_app",
	"services_achievements",


	"interact_z_bind",
	"interact_radial_player",
	"interact_no_self",
	"interact_phone_rows",
	"interact_ring_top",
	"interact_ring_more",
	"interact_ring_rules",
	"interact_ring_frameless",
	"interact_search_live",
	"interact_loot_engine",
	"storerob_engine", "storerob_start_refused", "storerob_choice_window", "storerob_sure_window", "storerob_hint_key",
	"chop_engine", "chop_refused_away", "chop_slice", "chop_window", "chop_window_refuse", "chop_dispose_sure",   # J47
	"atmcrack_engine", "atmcrack_item", "atmcrack_words", "atmcrack_bar", "atmcrack_dressed",   # J66
	"cartheft_engine", "cartheft_pins", "cartheft_window",   # J97
	"medical_engine", "medical_refused", "medical_window", "medical_bill", "medical_staff",   # J50
	"blueprint_engine", "blueprint_refused_away", "blueprint_slice", "blueprint_banker", "blueprint_bench_list",   # J91
	"blueprint_shop_window", "blueprint_bench_window",
	"craft_engine", "craft_items", "craft_bench_window", "craft_sound", "craft_bench_hold",   # J67
	"papers_engine", "papers_screens", "papers_price",   # guns and phones in your name
	"trust_engine", "trust_shelf", "trust_bench_window",   # J35
	"admin_engine",
	"admin_denied",
	"admin_mod",
	"admin_view",
	"admin_reports",
	"alert_chat_line",
	"chatnote_toast", "chatnote_fold", "chatnote_quiet", "chatnote_limits", "chatnote_window",   # B1
	"admin_teleport",
	"admin_file_route",
	"voice_hud_idle",
	"voice_engine",
	"voice_node_rpcs",
	"voice_echo_near",
	"voice_echo_far",
	"voice_hud_talking",
	"voice_caps",
	"radio_channels_by_duty",
	"radio_stolen_engine",
	"radio_window_networks",
	"radio_tx_refused",
	"radio_kill_refused",
	"call_self_refused",
	"call_ring_gap",
	"call_no_answer",
	"call_states",
	"call_contacts_sections",
	"call_texts_no_calls",
	"call_gang_no_number",
	"call_firmware_count",
	"plate_lookup_refused_civilian",
	"plate_assigned",
	"plate_world_car",
	"plate_book", "plate_custom_refused", "plate_fake_swap", "plate_fake_cashier", "plate_window",   # J33
	"trash_state",
	"trash_shift_clock",
	"trash_bin_refused",
	"trash_van_stack",
	"trash_cargo_pack",
	"trash_bins_engine",
	"trash_bin_dispose",   # F1.2 the prompt says Dispose
	"cabbie_state",
	"cabbie_max_price",
	"cabbie_free_rides",
	"cabbie_duty_refused",
	"cabbie_driver_list",
	"cabbie_direct_call_refused",
	"cabbie_no_wage",
	"cabbie_one_duty",
	"cabbie_per_fare",
	"kastelnet_contacts_gone",
	"kastelnet_crew_gone",
	"kastelnet_lore",
	"jobcore_titles",
	"jobcore_scrap_board",
	"jobcore_scrap_text",
	"jobcore_duty_opens",
	"jobcore_skills",
	"jobcore_skill_engine",
	"jobcore_skill_perk",
	"jobcore_skills_two",   # step 5: Persuasion and Gun Proficiency (parts/selftest_jobcore.gd)
	"darkweb_lenny_casino",
	"darkweb_alert_casino",
	"darkweb_start_gate",
	"darkweb_legal_serial", "darkweb_illegal_no_serial", "weapons_careers_rows", "weapons_ladder",
	"weapons_illegal_not_city", "weapons_street_engine", "weapons_radio_perk", "weapons_shop_catalogue",
	"weapons_shop_gating", "weapons_black_prices", "weapons_respawn_timer",
	"weapons_dealer_pin", "weapons_blackmarket_pin", "weapons_legal_crowd", "weapons_underground_only",
	"skate_catalogue", "skate_gating", "skate_shop_price",
	"clothing_rule", "clothing_table", "clothing_shop_price",
	"pawnbox_engine", "pawnbox_away", "pawnbox_put_away",
	"casino_engine", "casino_away_refused", "casino_poker_window", "casino_poker_buy_window", "casino_pool_window", "casino_winnings_window",   # J59 (parts/selftest_casinotables.gd)
	"casino_night_window", "casino_night_seat_window", "casino_events_window",   # J59 poker nights and the pool league
	"casino_watch_window", "casino_watch_pool_window", "casino_seat_height",   # J59 watching a game, and sitting on the chair
	"roulette_engine", "roulette_felt", "roulette_refused", "roulette_window", "roulette_mine_window",   # J59 roulette
	"stolen_engine", "stolen_mark",   # J49 stolen goods at the pawn shop (parts/selftest_stolengoods.gd)
	"herald_desk",   # J57 writing to the Herald (parts/selftest_newspaper.gd)
	"herald_shop_grocery_terrace", "herald_shop_gunshop", "herald_shop_gas_terrace", "herald_shop_gas_midtown",
	"herald_shop_grocery_quay", "herald_shop_bodega", "herald_shop_bodega_narrows",   # J57 the Herald at each shop
	"herald_item", "herald_engine", "herald_refused", "herald_layout", "herald_window",   # J57 the Herald (parts/selftest_newspaper.gd)
	"invcols_engine", "invcols_layout", "invcols_hud", "invcols_window", "invcols_select6",
	"economy_categories",
	"economy_invoices",
	"economy_vault_refused",
	"economy_vault_list",
	"economy_bank_clerk",
	"economy_stocks",
	"economy_bank_read_only",
	"economy_provenance",
	"atm_patch_live",
	"atm_balance_server",
	"atm_refused",
	"banker_options",
	"banker_command_words",
	"banker_legal_clean",
	"banker_cross_refused",
	"banker_teller_amount",
	"parking_pin",
	"parking_attendant",
	"parking_cars",
	"parking_bring_refused",
	"parking_bottom_first",
	"parking_away_rules",
	"parking_attendant_ground",
	"parking_clear_of_attendant",
	"parking_phone_cars",
	"parking_phone_no_bring",
	"cartune_rows", "cartune_cut_once", "cartune_tiers", "cartune_saved", "cartune_timed", "cartune_window", "cartune_dealer",   # J45, J46 car tunes (parts/selftest_car_tunes.gd)
	"cartune_cuts",
	"garage_engine", "garage_refused_away", "garage_prices", "garage_slice", "garage_rows", "garage_tiers", "garage_shelf", "garage_offer",   # J44 Car Pimp's garage
	"gadget_off", "gadget_engine", "gadget_car", "gadget_rows", "gadget_garage", "gadget_chop", "gadget_app", "gadget_pins", "gadget_slice",   # remote locks and trackers (parts/selftest_car_gadgets.gd)
	"power_state",
	"power_repair_refused_off_duty",
	"power_lamps_seen",
	"admin_licence",
	"power_duty_toggle",
	"power_fix_prompt",
	"admin_licence_take",
	"case_bind",
	"case_items",
	"case_list",
	"case_open_refused",
	"case_hire_self",
	"case_locks",
	"case_buy_hardware",
	"case_store_away",
	"case_deliver_refused",
	"case_deliveries_state",
	"case_rig_engine",
	"case_rig_list",
	"case_pack_refused",
	"case_lock_refused",
	"case_gift_refused",
	"case_card_reader_self",
	"case_card_pin_short",
	"case_code_engine", "case_code_refused", "case_code_window", "case_bonus_engine",   # J93
	"case_force_refused", "case_force_engine", "case_force_bar",   # J93 forcing
	"case_bond_engine", "case_pay_engine", "case_pay_window",   # J93 the bond, J100 the fee
	"case_van_deposit",   # J55
	"surrender_hold",
	"surrender_move_refused",
	"surrender_pull_back",
	"surrender_release",
	"kidnap_hands_walk_only",
	"kidnap_grab_refused",
	"kidnap_grab_far_refused",
	"kidnap_release",
	"bodybag_state",
	"bodybag_rules",
	"bodybag_refused_civilian",


	"underground_banker_entries",
	"underground_stash_refused",
	"underground_stash_buy_refused",
	"underground_engine",
	"clothing_no_mask",
	"underground_phone_refused",
	"printers_tick_interval", "printers_per_tick", "printers_running_count", "printers_no_pops", "stocks_banker_entry",
	"stocks_state", "stocks_engine", "stocks_trade_refused_away", "stocks_phone_section", "stocks_window", "crypto_banker_entry", "crypto_items",
	"crypto_miner_tick", "crypto_coin_key", "crypto_devalue_key", "crypto_state", "crypto_engine", "crypto_network_live", "crypto_trade_refused_away",
	"talkmenu_rows", "talkmenu_window", "talkmenu_groups", "talkmenu_trees",   # parts/selftest_talkmenu.gd
	"wallet_items", "wallet_banker_entry", "wallet_engine", "wallet_refused_away", "wallet_pay_route", "wallet_window", "wallet_stash_slots",
	"kastelapp_unlock", "kastelapp_swap", "kastelapp_stash", "kastelapp_exchange", "kastelapp_views", "kastelapp_supply_network", "kastelapp_stocks",
	"kastelapp_stocks_engine", "kastelapp_stocks_orders",
	"kastelapp_shutout_engine",
	"contraband_client_sort", "contraband_server",
	"phonekit_header", "phonekit_grid", "phonekit_bar", "phonekit_search", "phonekit_police", "phonekit_jobs", "phonekit_courier",
	"soon_walk", "soon_long", "chatcmd_engine", "chatcmd_unknown", "chatcmd_help",   # J55 Coming soon, J84 chat commands
	"phonekit_careers", "phonekit_records", "phonekit_job_rows",
	"phonekit_icons",
	"phonedarkweb_citizen", "phonedarkweb_kastel", "phonedarkweb_quote", "phonedarkweb_long", "phonedarkweb_shutout",
	"phonedarkweb_search", "phonedarkweb_police",
	"svcapp_walk", "svcapp_front", "svcapp_search", "svcapp_long", "svcapp_rider", "svcapp_driver", "cabbie_own_box", "cabbie_own_rule",
	"insurance_engine", "insurance_refused", "insurance_walk", "insurance_long",
	"carfin_engine", "carfin_refused", "carfin_window", "carfin_walk", "carfin_long",   # J53
	"sale_engine", "sale_refused", "sale_window", "auct_engine", "auct_refused", "auct_walk", "auct_long",   # J54
	"biz_engine", "biz_refused", "biz_shops", "biz_walk", "biz_long",   # C1
	"biz_buy_walk",   # a shop for sale, walked on the phone as a player does (Economy and Leases)
	"cityshops_engine", "cityshops_list", "cityshops_shelves", "cityshops_window",   # F4
	"cityshops_restart_buy", "cityshops_low_order", "cityshops_order_alone",   # city shops full, supplier orders (v0.3.0 hand test)
	"bars_engine", "bars_shared", "bars_hud", "bars_wreck",   # F8.4
	"laundry_engine", "laundry_refused", "laundry_clothes", "laundry_window", "laundry_run", "laundry_back",   # J37
	"networld_off", "networld_words", "networld_cable", "networld_hands", "networld_printer",   # the home network (parts/selftest_networld.gd)
	"bcour_engine", "bcour_refused", "bcour_page", "bcour_deal", "firm_engine", "firm_depots",   # J21, J26
	"credit_engine", "credit_refused", "credit_windows", "credit_walk", "credit_long",   # J52
	"phoneeco_walk", "phoneeco_long", "phoneeco_market", "phoneeco_search",
	"places_vehicles", "places_fee", "places_officer", "places_leases", "places_long", "places_quiet", "places_search", "places_server",   # J55
	"contactsapp_home", "contactsapp_screens", "contactsapp_texts", "contactsapp_directory", "contactsapp_switch",
	"witness_engine", "witness_city",   # J69
	"calm_engine", "calm_walks", "calm_city",   # J77
	"people_wounds", "people_favour", "people_street", "people_help",   # step 4: people_hurt, city_people
	"harm_players", "harm_clerks", "harm_captive", "harm_medic",   # crimes against players and clerks, captives, revives
	"patrol_engine", "patrol_city",   # J77
	"invade_rules", "invade_money", "invade_course", "invade_bribe", "invade_game", "invade_horde", "invade_staff", "invade_refused",   # J41
	"drob_start", "drob_steps", "drob_after", "drob_money", "drob_game", "drob_staff", "drob_refused",   # robbing the gun dealer
	"citizen_engine", "citizen_city", "citizen_contacts", "citizen_thread", "citizen_services",   # J70
	"citizen_homes",   # F1.8, F6
	"knock_engine", "knock_jobs", "knock_refused", "knock_window", "knock_bar", "knock_thread",   # knocking on doors, Locals
	"qrows_server", "qrows_list", "qrows_hud",   # every job in the quest list (docs/job_rows.md)
	"invest_server", "invest_ask", "invest_bar", "invest_spots",   # J39 (invest_walk: officer mode)
	"invest_leave", "invest_see", "invest_look",   # J39 planted evidence, what lies at a scene
	"gangdeals_engine", "gangdeals_screens", "gangdeals_hidden", "gangdeals_refused",   # J34, J30, J92
	"fcards_engine", "fcards_item", "fcards_window", "fcards_phone", "fcards_question", "fcards_shop", "fcards_refused",   # front cards, ARE YOU SURE?
	"turf_server", "turf_screens", "turf_hidden", "turf_bar", "turf_refused",   # J30 territory
	"turf_map_kinds", "turf_map_hidden", "turf_map_window",   # J30 on the game's map
	"turf_homes_page", "turf_map_marks",   # F6.4, F8.2: by place
	"plug_engine", "plug_screens", "plug_refused",   # J35 gang plugs, J30 the biggest gang
	"hired_engine", "hired_screens", "hired_hidden", "hired_clothes", "hired_refused",   # F8.5 people a gang hires
	"gshare_server", "gshare_screens", "gshare_hidden", "gshare_refused",   # J32 investing in gangs
	"gangheist_engine", "gangheist_refused", "gangheist_window", "gangheist_hud", "gangheist_phone", "gangheist_hidden",   # J31
	"phonesnap_entry", "phonesnap_confirm", "phonesnap_server", "phoneitem_escape_order", "phoneitem_build_prompt", "itemfacts_server", "itemfacts_lines",
	"itemfacts_tooltip", "itemfacts_prompt_split",
	"kit_bind", "kit_patch_live", "kit_server", "kit_item_menu", "kit_round_trip",   # round trip kits up and straight back down (J2: no lock before combat)
	"heistdoors_table", "heistdoors_sealed", "heistdoors_no_printers", "heistdoors_picks",
	"computer_engine", "computer_refused", "computer_item", "computer_fit", "computer_fonts", "computer_shell",
	"computer_windows", "computer_character", "computer_pressroom", "computer_pointer", "computer_seat",   # J56 in-world computers
	"pcshell_sums", "pcshell_start", "pcshell_desktop", "pcshell_windows", "pcshell_menus", "pcshell_boxes",
	"pcshell_asks", "pcshell_programs", "pcshell_own", "pcshell_files", "pcshell_tools", "pcshell_store", "pcshell_logon", "pcshell_crew", "pcshell_web", "pcshell_hidden", "pcshell_mail", "pcshell_print", "pcshell_remote", "pcshell_hardware", "pcshell_network", "pcshell_servers",   # HOOD 2000, the switch pc_shell
	"pcshell_links", "pcshell_ownpages",
	"pcshell_owner", "pcshell_recent", "pcshell_power", "pcshell_devices",
	"pcshell_netbasic", "pcshell_targets",
	"pcshell_netbox",
	"pcshell_firewall",
	"pcshell_sitelooks",   # F2.8 wave 2: the look of the websites (computer/site_looks.gd)
	"terminal_engine", "terminal_usb_engine", "terminal_item", "terminal_programs", "terminal_overclock",
	"terminal_writer", "terminal_rigwatch",   # J43, J48 KASTEL NodeOS
	"hearth_engine", "hearth_item", "hearth_programs", "hearth_lease", "hearth_storage", "hearth_production", "hearth_bills", "hearth_long",   # J56 Hearth 98
	"homenet_engine", "homenet_items", "homenet_ports", "homenet_shop", "homenet_ask",   # the home network
	"homenet_targets",
	"itemlooks_pictures", "itemlooks_models", "itemlooks_hand",   # F5.1 every item has its own look
	"femalefit_cut", "femalefit_body", "femalefit_men",   # women's clothes in a woman's cut (parts/selftest_femalefit.gd, parts/female_fit.gd)
	"pccase_words", "pccase_board", "pccase_hud",   # F2.4 a computer opened by hand
	"rackrig_words", "rackrig_board", "rackrig_share",   # F3.1 rack rigs
	"ledger_engine", "ledger_refused", "ledger_shops", "ledger_programs", "ledger_stock", "ledger_prices", "ledger_takings", "ledger_staff", "ledger_contracts", "ledger_long",   # J56 Ledgerline 2000
	"mappc_engine", "mappc_world", "mappc_back", "mappc_heist",   # J56 the map's own computers
	"leasesetup_engine", "leasesetup_refused", "leasesetup_view",   # J71 lease setups, J28 rigs 80/20
	"leasedeal_engine", "leasedeal_refused", "leasedeal_view",   # J31 longer leases (parts/selftest_leasedeals.gd)
	"power_faults_engine",   # J40 grid faults (parts/selftest_power.gd)
	"npcexits_edges", "npcexits_on_road",
	"idcard_licence_card", "idcard_licence_show_alone", "idcard_licence_window",
	"tilt_bind", "tilt_rules", "tilt_patch_live", "tilt_steps", "tilt_engine",   # J80 built tilt (parts/selftest_tilt.gd)
	"lean_bind", "lean_rules", "lean_wall", "lean_sync", "lean_enemies",   # J76 lean (parts/selftest_lean.gd)
	"interact_ring_walk",   # F1.3 walking with the ring open
	"interact_ring_tied",   # J98 no Z ring while cuffed, surrendered, downed or held
	"unseen_engine", "unseen_city",   # J75 unseen spawns (parts/selftest_unseen.gd)
	"textbox_no_menu",   # J86 no engine menu on text boxes (parts/selftest_textboxes.gd)
	"numbers_chart_states", "numbers_periods", "numbers_engine", "numbers_answer", "numbers_phone", "numbers_kastel",
	"numbers_window",   # J89 line graphs (parts/selftest_numbers.gd)
	"guide_engine", "guide_thread", "guide_screen", "guide_call",   # the Kastel starter quest (parts/selftest_kastelguide.gd)
	"quest_engine", "quest_refused", "quest_call", "quest_screen", "quest_officer", "quest_migrated",   # the KASTEL questlines (parts/selftest_questlines.gd)
	"siren_files", "siren_game_state", "siren_follows_lights", "siren_bus", "siren_cap",   # J79 police sirens (parts/selftest_sirens.gd)
	"callout_engine", "callout_state", "callout_hud",   # F9.3 power callouts (parts/selftest_callouts.gd)
	"illjob_engine", "illjob_hud", "illjob_page",   # F9.1 illegal jobs (parts/selftest_illjobs.gd)
	"cleaner_engine", "cleaner_shared", "cleaner_hud", "cleaner_menu", "cleaner_item",   # F9.2 the cleaner (parts/selftest_cleaner.gd)
	"phoneset_engine", "phoneset_state", "phoneset_hidden", "phoneset_page",   # F12.1 SETTINGS AND STATISTICS (parts/selftest_phonesettings.gd)
	"lssmd_engine", "lssmd_hud", "lssmd_page",   # F11.2 the LSSMD and Computing Services (parts/selftest_lssmd.gd)
	"citydate_engine", "citydate_shared", "citydate_words",   # step 8: the city's own date from 1989 (parts/selftest_citydate.gd)
	"atm_withdraw",   # last: run_tester.py brings us beside an ATM
	"banker_show_vault",   # after it: run_tester.py brings us to a Lucky 14 cashier
	"banker_stash_window",   # J65: still at the cashier, the Stash window opens from its answer
	"banker_crypto_talk",   # J64: the cashier's coin talk (banker_try, needs no position)
	"banker_back_up",   # last: brings us back up top from the Lucky 14 cashier
	"itrade_engine", "itrade_bar",   # F9.1 the illegal Locksmith and Maintenance (parts/selftest_illegaltrades.gd)
	"reps_engine", "reps_state",   # F10.1, F10.2 Gaul Suedman and the Harbour Boys Rep (parts/selftest_reps.gd), no position needed
	"indicator_engine", "indicator_shared", "indicator_lamps", "indicator_hud", "indicator_keys",   # F12.5 car indicators (parts/selftest_indicators.gd)
	"herald_unfold",   # step 6: the Herald unfolds in the hand (parts/selftest_newspaper.gd)
	"herald_held",   # the Herald held in both hands on a body (parts/selftest_newspaper.gd, views/newspaper_hold.gd)
	"herald_spread", "herald_printed", "herald_outside_seen",   # the Herald as a spread, and its outside as others see it
	"othermods_known", "othermods_slot",   # F12.6 other people's mods beside ours (parts/selftest_othermods.gd)
	"houselist_engine", "houselist_view", "houselist_hud",   # step 6 the house list and boxes filled back (parts/selftest_houselist.gd)
	"firsthours_engine", "firsthours_start", "firsthours_rows", "firsthours_pins", "firsthours_record",   # F12.3 the first hours (parts/selftest_firsthours.gd)
	"growing_engine", "growing_item", "growing_hud", "growing_look",   # F12.2 growing coca (parts/selftest_growing.gd), no position needed
	"bribe_engine", "bribe_window", "bribe_menu",   # F10.5 offering cash to an officer (parts/selftest_bribes.gd), no position needed
	"herald_stock_view",   # row 9: the Herald stocked in a player's shop (parts/selftest_newspaper.gd)
	"photocam_engine", "photocam_item", "photocam_finder", "photocam_send", "photocam_held", "photocam_link", "photocam_files",
	"photocam_mail", "photocam_page", "photocam_staff",   # photo cameras (parts/selftest_photocam.gd), no position needed
	"housekey_engine", "housekey_item", "housekey_hud", "housekey_view",   # M9 house keys (parts/selftest_housekeys.gd), no position needed
	"herald_pages_drawn", "herald_pages_filled", "herald_pages_bought",   # herald_blocks the Herald's set pages (parts/selftest_heraldblocks.gd through parts/selftest_newspaper.gd), no server needed
	"hphoto_engine", "hphoto_hidden", "hphoto_same", "hphoto_band", "hphoto_fallback", "hphoto_cost", "hphoto_live", "hphoto_set", "hphoto_plate", "hphoto_ink", "hphoto_fetch",   # row 6 the Herald's city photos (parts/selftest_hphoto.gd)
	"smallads_engine", "smallads_window", "smallads_note",   # row 8 the Herald's Small Ads (parts/selftest_smallads.gd), no position needed
	"line_engine", "line_state", "line_items", "line_window", "line_hud",   # the line box, waves 7 and 8 (parts/selftest_line.gd)
	"line_menu",   # the menu at a power box (parts/selftest_line.gd)
	"herald_lead_sizes",   # row 11 the Herald's lead head sizes by banner class on the plain sheet (parts/selftest_newspaper.gd, views/newspaper.gd), no server needed
	"pcshell_herald",   # row 16 herald_online: the Herald's site in HOOD Browser (parts/selftest_pcshell.gd, computer/site_looks.gd)
	"pcshell_ownername",   # real path: main's turned computer with an owner nobody named, setup, log on, recovery (parts/selftest_pcshell.gd, hood_rp_server/modules/machines.gd)
	"herald_grid",   # row 14 the Herald's Classifieds page (parts/selftest_heraldgrid.gd through parts/selftest_newspaper.gd), no server needed
	"herald_specials",   # row 15 the Herald's special editions and monthly review (parts/selftest_newspaper.gd)
	"harch_engine", "harch_box",   # row 10 the Herald's memory, archive, corrections and copies (parts/selftest_heraldarchive.gd), no position needed
	"herald_modules",   # row 12 the Herald's newsroom desks (parts/selftest_newspaper.gd; server side in herald_engine)
]
## --hood-rp-selftest-mode=officer: the tester's account is police (run_tester.py --officer put it on the roster as a
## Lieutenant); the police_* checks (parts/selftest_police.gd) test duty at the bank, then leave us standing there so
## the later checks can go on duty; then the on-duty phone and the rest.
const OFFICER_CHECKS := [
	"join_identity",
	"rp_active",
	"character",
	"police_car_refused_away",
	"police_duty_bank",
	"police_gear_serials",
	"police_dispatch_place_only",
	"police_shoplift_restock",
	"police_held_here", "police_vault_cell",
	"police_incident_logged",
	"police_app_sections",
	"police_jobs_done_hidden",
	"phonepolice_walk", "phonepolice_order", "phonepolice_rules", "phonepolice_desk",   # J55: on duty at the bank
	"invest_walk",   # J39
	"medical_ems",   # J50
	"police_own_item_kept",
	"police_gear_taken",
	"police_hammer_no_superior",
	"police_car_gone_off_duty",
	"radio_ems_returned",   # J96: needs the bank, so it runs here and not with the other radio checks
	"economy_bank_clerk",
	"economy_stocks",
	"stocks_round_trip",
	"stocks_short_round_trip",
	"crypto_police_hidden",
	"wallet_police_refused",
	"kastelapp_police",
	"gshare_police",
	"phonedarkweb_police",
	"officer_phone",
	"interact_radial_player",
	"idcard_licence_card", "idcard_licence_window",
	"interact_ring_top",
	"interact_ring_more",
	"interact_ring_rules",
	"interact_search_live",
	"interact_loot_engine",
	"storerob_engine", "storerob_start_refused", "storerob_choice_window", "storerob_sure_window", "storerob_hint_key",
	"services_app",
	"services_panic",
	"services_end_reason",
	"plate_lookup_officer",
	"plate_world_lookup_officer",
	"plate_fake_lookup_officer",
	"trash_state",
	"trash_officer_refused",
	"bodybag_state",
	"bodybag_rules",
	"bodybag_officer_no_body",
	"cabbie_officer_refused",
	"power_duty_refused_officer",
	"case_bind",
	"case_items",
	"case_list",
	"kastelnet_lore",
	"weapons_police_refused",
	"weapons_radio_perk",
	"weapons_respawn_timer",
	"weapons_dealer_pin",
	"weapons_blackmarket_pin",
	"weapons_legal_crowd",
	"weapons_underground_only",
	"skate_catalogue",
	"skate_gating",
	"siren_files", "siren_game_state", "siren_follows_lights", "siren_bus", "siren_cap",   # J79 police sirens
	"voice_hud_idle",
	"voice_engine",
	"voice_node_rpcs",
	"voice_echo_near",
	"voice_echo_far",
	"voice_hud_talking",
	"voice_caps",
	"radio_channels_by_duty",
	"radio_echo",
	"radio_hud_callsign",
	"radio_stolen_engine",
	"radio_window_networks",
	"radio_missing_page",
	"radio_tx_refused",
	"radio_kill_refused",
	"underground_police_jammed",
	"call_self_refused",
	"call_ring_gap",
	"call_no_answer",
	"call_states",
	"quest_officer",   # the KASTEL questlines on a police phone
]
## Checks that make no sense once the join failed.
const NEEDS_JOIN := [
	"leasedeal_engine", "leasedeal_refused", "leasedeal_view",   # J31 longer leases (parts/selftest_leasedeals.gd)
	"power_faults_engine",   # J40 grid faults (parts/selftest_power.gd)
	"casino_engine", "casino_away_refused", "casino_poker_window", "casino_poker_buy_window", "casino_pool_window", "casino_winnings_window",   # J59 (parts/selftest_casinotables.gd)
	"casino_night_window", "casino_night_seat_window", "casino_events_window",   # J59 poker nights and the pool league
	"casino_watch_window", "casino_watch_pool_window", "casino_seat_height",   # J59 watching a game, and sitting on the chair
	"roulette_engine", "roulette_felt", "roulette_refused", "roulette_window", "roulette_mine_window",   # J59 roulette
	"computer_engine", "computer_refused", "computer_item", "computer_fit", "computer_fonts", "computer_shell",
	"computer_windows", "computer_character", "computer_pressroom", "computer_pointer", "computer_seat",   # J56 in-world computers
	"pcshell_sums", "pcshell_start", "pcshell_desktop", "pcshell_windows", "pcshell_menus", "pcshell_boxes",
	"pcshell_asks", "pcshell_programs", "pcshell_own", "pcshell_files", "pcshell_tools", "pcshell_store", "pcshell_logon", "pcshell_crew", "pcshell_web", "pcshell_hidden", "pcshell_mail", "pcshell_print", "pcshell_remote", "pcshell_hardware", "pcshell_network", "pcshell_servers",   # HOOD 2000, the switch pc_shell
	"pcshell_links", "pcshell_ownpages",
	"pcshell_owner", "pcshell_recent", "pcshell_power", "pcshell_devices",
	"pcshell_netbasic", "pcshell_targets",
	"pcshell_netbox",
	"pcshell_firewall",
	"pcshell_sitelooks",   # F2.8 wave 2: the look of the websites (computer/site_looks.gd)
	"terminal_engine", "terminal_usb_engine", "terminal_item", "terminal_programs", "terminal_overclock",
	"terminal_writer", "terminal_rigwatch",   # J43, J48 KASTEL NodeOS
	"hearth_engine", "hearth_item", "hearth_programs", "hearth_lease", "hearth_storage", "hearth_production", "hearth_bills", "hearth_long",   # J56 Hearth 98
	"homenet_engine", "homenet_items", "homenet_ports", "homenet_shop", "homenet_ask",   # the home network
	"homenet_targets",
	"itemlooks_pictures", "itemlooks_models", "itemlooks_hand",   # F5.1 every item has its own look
	"femalefit_cut", "femalefit_body", "femalefit_men",   # women's clothes in a woman's cut (parts/selftest_femalefit.gd, parts/female_fit.gd)
	"pccase_words", "pccase_board", "pccase_hud",   # F2.4 a computer opened by hand
	"rackrig_words", "rackrig_board", "rackrig_share",   # F3.1 rack rigs
	"ledger_engine", "ledger_refused", "ledger_shops", "ledger_programs", "ledger_stock", "ledger_prices", "ledger_takings", "ledger_staff", "ledger_contracts", "ledger_long",   # J56 Ledgerline 2000
	"mappc_engine", "mappc_world", "mappc_back", "mappc_heist",   # J56 the map's own computers
	"quest_engine", "quest_refused", "quest_call", "quest_screen", "quest_officer", "quest_migrated",   # the KASTEL questlines
	"rp_active", "character", "phone_layout", "phone_apps", "vehicles_icon", "pause_players",
	"admin_engine",
	"server_body_hidden", "kastel_no_build", "announce", "officer_phone", "admin_denied", "admin_mod", "admin_view",
	"chatnote_toast", "chatnote_fold", "chatnote_quiet", "chatnote_limits", "chatnote_window",   # B1
	"admin_reports", "alert_chat_line", "admin_teleport", "admin_file_route", "interact_radial_player", "interact_phone_rows",
	"interact_ring_top", "interact_ring_more", "interact_ring_rules", "interact_ring_frameless",
	"interact_search_live", "interact_loot_engine",
	"storerob_engine", "storerob_start_refused", "storerob_choice_window", "storerob_sure_window", "storerob_hint_key",
	"chop_engine", "chop_refused_away", "chop_slice", "chop_window", "chop_window_refuse", "chop_dispose_sure",   # J47
	"atmcrack_engine", "atmcrack_item", "atmcrack_words", "atmcrack_bar", "atmcrack_dressed",   # J66
	"cartheft_engine", "cartheft_pins", "cartheft_window",   # J97
	"medical_engine", "medical_refused", "medical_window", "medical_bill", "medical_staff",   # J50
	"blueprint_engine", "blueprint_refused_away", "blueprint_slice", "blueprint_banker", "blueprint_bench_list",   # J91
	"blueprint_shop_window", "blueprint_bench_window",
	"craft_engine", "craft_items", "craft_bench_window", "craft_sound", "craft_bench_hold",   # J67
	"papers_engine", "papers_screens", "papers_price",   # guns and phones in your name
	"trust_engine", "trust_shelf", "trust_bench_window",   # J35
	"voice_engine",
	"voice_node_rpcs", "voice_echo_near", "voice_echo_far", "voice_hud_idle", "voice_caps", "radio_channels_by_duty",
	"radio_echo", "radio_tx_refused", "radio_stolen_engine", "radio_window_networks", "radio_missing_page", "radio_kill_refused", "call_self_refused", "call_ring_gap", "call_no_answer", "voice_hud_talking", "radio_hud_callsign",
	"call_states", "plate_lookup_refused_civilian", "plate_assigned", "plate_lookup_officer", "trash_state",
	"trash_shift_clock", "trash_officer_refused", "trash_bin_refused", "trash_van_stack", "trash_cargo_pack", "cabbie_state", "cabbie_max_price",
	"cabbie_free_rides",
	"cabbie_duty_refused", "cabbie_driver_list", "cabbie_direct_call_refused", "cabbie_no_wage",
	"cabbie_officer_refused", "cabbie_one_duty", "cabbie_per_fare", "kastelnet_contacts_gone", "kastelnet_crew_gone", "kastelnet_lore", "jobcore_titles",
	"jobcore_skill_perk",
	"kastelapp_shutout_engine",
	"jobcore_scrap_board", "jobcore_scrap_text", "jobcore_duty_opens", "jobcore_skills", "jobcore_skill_engine", "economy_categories", "economy_invoices",
	"power_state", "power_repair_refused_off_duty", "power_lamps_seen", "admin_licence", "power_duty_toggle", "power_fix_prompt", "admin_licence_take",
	"power_duty_refused_officer",
	"case_bind", "case_items", "case_list", "case_open_refused", "case_hire_self", "case_locks", "case_buy_hardware",
	"case_store_away", "case_deliver_refused", "case_deliveries_state", "case_rig_engine", "case_rig_list",
	"case_pack_refused", "case_lock_refused", "case_gift_refused", "case_card_reader_self", "case_card_pin_short",
	"case_code_engine", "case_code_refused", "case_code_window", "case_bonus_engine",
	"case_force_refused", "case_force_engine", "case_force_bar",
	"case_bond_engine", "case_pay_engine", "case_pay_window",
	"case_van_deposit",
	"police_duty_bank",
	"police_gear_serials", "police_dispatch_place_only", "police_shoplift_restock", "police_held_here", "police_vault_cell", "police_own_item_kept", "police_gear_taken", "police_hammer_no_superior",
	"radio_ems_returned",
	"police_car_gone_off_duty", "surrender_hold", "surrender_move_refused",
	"surrender_pull_back", "surrender_release", "menu_opens", "economy_vault_refused", "economy_vault_list",
	"economy_bank_clerk", "economy_stocks", "economy_bank_read_only", "economy_provenance", "underground_banker_entries", "underground_stash_refused",
	"underground_stash_buy_refused", "underground_phone_refused", "darkweb_lenny_casino", "darkweb_alert_casino", "darkweb_start_gate", "darkweb_legal_serial",
	"darkweb_illegal_no_serial", "plate_world_car",
	"plate_book", "plate_custom_refused", "plate_fake_swap", "plate_fake_cashier", "plate_window", "plate_fake_lookup_officer",
	"plate_world_lookup_officer", "police_car_refused_away", "police_incident_logged", "police_app_sections",
	"police_jobs_done_hidden", "kidnap_hands_walk_only", "kidnap_grab_refused", "kidnap_grab_far_refused",
	"kidnap_release", "call_contacts_sections", "call_texts_no_calls", "call_gang_no_number", "call_firmware_count",
	"interact_no_self", "menu_f5_me", "services_app", "services_achievements", "services_panic", "services_end_reason",
	"bodybag_state", "bodybag_rules", "bodybag_refused_civilian", "bodybag_officer_no_body", "parking_pin", "parking_attendant",
	"parking_cars", "parking_bring_refused", "parking_bottom_first", "parking_away_rules", "parking_attendant_ground", "parking_clear_of_attendant", "parking_phone_cars",
	"parking_phone_no_bring", "weapons_careers_rows", "weapons_ladder", "weapons_illegal_not_city",
	"weapons_street_engine", "weapons_police_refused", "weapons_radio_perk", "weapons_shop_catalogue",
	"weapons_shop_gating", "weapons_black_prices", "weapons_respawn_timer", "weapons_dealer_pin", "weapons_blackmarket_pin", "weapons_legal_crowd", "weapons_underground_only", "skate_catalogue", "skate_gating",
	"skate_shop_price", "clothing_rule", "clothing_table", "clothing_shop_price", "pawnbox_engine", "pawnbox_away",
	"pawnbox_put_away", "invcols_engine", "invcols_layout", "invcols_hud", "invcols_window", "invcols_select6", "printers_tick_interval",
	"printers_per_tick", "printers_running_count", "printers_no_pops", "stocks_banker_entry", "stocks_state",
	"stocks_engine", "stocks_trade_refused_away", "stocks_phone_section", "stocks_window", "stocks_round_trip", "stocks_short_round_trip", "crypto_banker_entry", "crypto_items",
	"crypto_miner_tick", "crypto_state", "crypto_engine", "crypto_network_live", "crypto_trade_refused_away", "crypto_police_hidden",
	"herald_desk",   # J57 writing to the Herald (parts/selftest_newspaper.gd)
	"herald_shop_grocery_terrace", "herald_shop_gunshop", "herald_shop_gas_terrace", "herald_shop_gas_midtown",
	"herald_shop_grocery_quay", "herald_shop_bodega", "herald_shop_bodega_narrows",   # J57 the Herald at each shop
	"herald_item", "herald_engine", "herald_refused", "herald_layout", "herald_window",   # J57 the Herald (parts/selftest_newspaper.gd)
	"talkmenu_rows", "talkmenu_window", "talkmenu_groups", "talkmenu_trees",   # parts/selftest_talkmenu.gd
	"wallet_items", "wallet_banker_entry", "wallet_engine", "wallet_refused_away", "wallet_pay_route", "wallet_window", "wallet_stash_slots",
	"wallet_police_refused",
	"contraband_client_sort", "contraband_server", "phonesnap_entry", "phonesnap_confirm", "phonesnap_server",
	"itemfacts_server", "itemfacts_lines", "itemfacts_tooltip", "crypto_coin_key", "crypto_devalue_key", "kastelapp_unlock", "kastelapp_swap", "kastelapp_stash",
	"kastelapp_exchange", "kastelapp_views", "kastelapp_supply_network", "kastelapp_stocks", "kastelapp_stocks_engine", "kastelapp_stocks_orders", "kastelapp_police",
	"atm_patch_live", "atm_balance_server", "atm_refused", "atm_withdraw",
	"kit_bind", "kit_patch_live", "kit_server", "kit_item_menu", "kit_round_trip",
	"lean_bind", "lean_rules", "lean_wall", "lean_sync", "lean_enemies", "interact_ring_tied",
	"trash_bin_dispose", "interact_ring_walk",
	"tilt_bind", "tilt_rules", "tilt_patch_live", "tilt_steps", "tilt_engine", "textbox_no_menu", "banker_options",
	"unseen_engine", "unseen_city",
	"siren_files", "siren_game_state", "siren_follows_lights", "siren_bus", "siren_cap",
	"banker_command_words", "banker_legal_clean", "banker_cross_refused", "banker_teller_amount", "banker_show_vault",
	"banker_stash_window", "banker_crypto_talk", "banker_back_up", "leasesetup_engine", "leasesetup_refused", "leasesetup_view",
	"cartune_rows", "cartune_cut_once", "cartune_tiers", "cartune_saved", "cartune_timed", "cartune_window", "cartune_dealer",
	"underground_engine",
	"clothing_no_mask",
	"cartune_cuts",
	"garage_engine", "garage_refused_away", "garage_prices", "garage_slice", "garage_rows", "garage_tiers", "garage_shelf", "garage_offer",
	"gadget_off", "gadget_engine", "gadget_car", "gadget_rows", "gadget_garage", "gadget_chop", "gadget_app", "gadget_pins", "gadget_slice",
	"numbers_chart_states", "numbers_periods", "numbers_engine", "numbers_answer", "numbers_phone", "numbers_kastel",
	"numbers_window",
	"phonekit_header", "phonekit_grid", "phonekit_bar", "phonekit_search", "phonekit_police", "phonekit_jobs", "phonekit_courier",
	"soon_walk", "soon_long", "chatcmd_engine", "chatcmd_unknown", "chatcmd_help",   # J55 Coming soon, J84 chat commands
	"phonekit_careers", "phonekit_records", "phonekit_job_rows",
	"phonekit_icons",
	"phonedarkweb_citizen", "phonedarkweb_kastel", "phonedarkweb_quote", "phonedarkweb_long", "phonedarkweb_shutout",
	"phonedarkweb_search", "phonedarkweb_police",
	"svcapp_walk", "svcapp_front", "svcapp_search", "svcapp_long", "svcapp_rider", "svcapp_driver", "cabbie_own_box", "cabbie_own_rule",
	"insurance_engine", "insurance_refused", "insurance_walk", "insurance_long",   # J51
	"carfin_engine", "carfin_refused", "carfin_window", "carfin_walk", "carfin_long",   # J53
	"sale_engine", "sale_refused", "sale_window", "auct_engine", "auct_refused", "auct_walk", "auct_long",   # J54
	"biz_engine", "biz_refused", "biz_shops", "biz_walk", "biz_long",   # C1
	"biz_buy_walk",   # a shop for sale, walked on the phone as a player does (Economy and Leases)
	"cityshops_engine", "cityshops_list", "cityshops_shelves", "cityshops_window",   # F4
	"cityshops_restart_buy", "cityshops_low_order", "cityshops_order_alone",   # city shops full, supplier orders (v0.3.0 hand test)
	"bars_engine", "bars_shared", "bars_hud", "bars_wreck",   # F8.4
	"laundry_engine", "laundry_refused", "laundry_clothes", "laundry_window", "laundry_run", "laundry_back",   # J37
	"networld_off", "networld_words", "networld_cable", "networld_hands", "networld_printer",   # the home network (parts/selftest_networld.gd)
	"bcour_engine", "bcour_refused", "bcour_page", "bcour_deal", "firm_engine", "firm_depots",   # J21, J26
	"credit_engine", "credit_refused", "credit_windows", "credit_walk", "credit_long",   # J52
	"phoneeco_walk", "phoneeco_long", "phoneeco_market", "phoneeco_search",
	"places_vehicles", "places_fee", "places_officer", "places_leases", "places_long", "places_quiet", "places_search", "places_server",   # J55
	"phonepolice_walk", "phonepolice_order", "phonepolice_rules", "phonepolice_desk",
	"contactsapp_home", "contactsapp_screens", "contactsapp_texts", "contactsapp_directory", "contactsapp_switch",
	"stolen_engine", "stolen_mark",   # J49
	"witness_engine", "witness_city",
	"calm_engine", "calm_walks", "calm_city",
	"people_wounds", "people_favour", "people_street", "people_help",
	"harm_players", "harm_clerks", "harm_captive", "harm_medic",
	"patrol_engine", "patrol_city",
	"invade_rules", "invade_money", "invade_course", "invade_bribe", "invade_game", "invade_horde", "invade_staff", "invade_refused",
	"drob_start", "drob_steps", "drob_after", "drob_money", "drob_game", "drob_staff", "drob_refused",
	"citizen_engine", "citizen_city", "citizen_contacts", "citizen_thread", "citizen_services",
	"citizen_homes",   # F1.8, F6
	"knock_engine", "knock_jobs", "knock_refused", "knock_window", "knock_bar", "knock_thread",   # knocking on doors, Locals
	"qrows_server", "qrows_list", "qrows_hud",   # every job in the quest list (docs/job_rows.md)
	"invest_server", "invest_ask", "invest_bar", "invest_walk", "invest_spots",
	"invest_leave", "invest_see", "invest_look",
	"medical_ems",   # J50
	"gangdeals_engine", "gangdeals_screens", "gangdeals_hidden", "gangdeals_refused",   # J34, J30, J92
	"fcards_engine", "fcards_item", "fcards_window", "fcards_phone", "fcards_question", "fcards_shop", "fcards_refused",   # front cards, ARE YOU SURE?
	"turf_server", "turf_screens", "turf_hidden", "turf_bar", "turf_refused",   # J30 territory
	"turf_map_kinds", "turf_map_hidden", "turf_map_window",   # J30 on the game's map
	"turf_homes_page", "turf_map_marks",   # F6.4, F8.2: by place
	"plug_engine", "plug_screens", "plug_refused",   # J35 gang plugs, J30 the biggest gang
	"hired_engine", "hired_screens", "hired_hidden", "hired_clothes", "hired_refused",   # F8.5 people a gang hires
	"gshare_server", "gshare_screens", "gshare_hidden", "gshare_refused", "gshare_police",   # J32 investing in gangs
	"gangheist_engine", "gangheist_refused", "gangheist_window", "gangheist_hud", "gangheist_phone", "gangheist_hidden",   # J31
	"callout_engine", "callout_state", "callout_hud",   # F9.3 power callouts
	"itrade_engine", "itrade_bar",   # F9.1 the illegal Locksmith and Maintenance
	"guide_engine", "guide_thread", "guide_screen", "guide_call",
	"jobcore_skills_two",   # step 5: Persuasion and Gun Proficiency
	"reps_engine", "reps_state",
	"illjob_engine",   # F9.1 illegal jobs
	"cleaner_engine", "cleaner_shared", "cleaner_menu",   # F9.2
	"phoneset_engine", "phoneset_state", "phoneset_hidden", "phoneset_page",   # F12.1
	"indicator_engine", "indicator_shared",   # F12.5
	"herald_unfold",   # step 6: the Herald in the hand
	"herald_held",   # the Herald in both hands
	"herald_spread", "herald_printed", "herald_outside_seen",   # the Herald as a spread, and its outside
	"lssmd_engine", "lssmd_page",   # F11.2
	"houselist_engine",   # step 6 the house list
	"citydate_engine", "citydate_shared",   # step 8: the city's date
	"firsthours_engine", "firsthours_start", "firsthours_rows", "firsthours_pins", "firsthours_record",   # F12.3
	"growing_engine", "growing_item",   # F12.2
	"bribe_engine",   # F10.5
	"herald_stock_view",   # row 9: the Herald stocked in a player's shop
	"housekey_engine",   # M9 house keys
	"photocam_engine",   # photo cameras
	"hphoto_engine",   # row 6 the Herald's city photos
	"hphoto_live",
	"smallads_engine",   # row 8
	"line_engine", "line_state", "line_items",   # the line box
	"newplayer_window", "newplayer_describe", "newplayer_map", "newplayer_cheats",
	"spawnback_window", "spawnback_moved", "spawnback_engine",   # coming back (parts/selftest_spawnback.gd)
	"pcshell_herald",   # row 16 herald_online: the Herald's site in HOOD Browser (parts/selftest_pcshell.gd)
	"pcshell_ownername",   # real path: main's turned computer with an owner nobody named (parts/selftest_pcshell.gd)
	"herald_specials",   # row 15
	"harch_engine",   # row 10 the Herald's archive
	"herald_modules"]   # row 12 the Herald's newsroom desks
## Checks that live in another piece (parts/selftest_voice.gd, selftest_radio.gd, selftest_calls.gd): name prefix to
## the forwarder that runs them. voice_caps stays the last voice check, it uses up the server's voice rate cap.
const FORWARDED := {"voice_": "_voice_check", "radio_": "_radio_check", "call_": "_calls_check", "plate_": "_plates_check", "trash_": "_trash_check", "cabbie_": "_taxi_check", "kastelnet_": "_kastelnet_check", "jobcore_": "_jobcore_check", "economy_": "_economy_check", "power_": "_power_check", "case_": "_cases_check", "police_": "_police_check", "surrender_": "_surrender_check", "kidnap_": "_kidnap_check", "menu_": "_menu_check", "interact_": "_interact_check", "underground_": "_underground_check", "darkweb_": "_darkweb_check", "services_": "_services_check", "bodybag_": "_bodybag_check", "parking_": "_parking_check", "weapons_": "_licences_check", "printers_": "_printers_check", "stocks_": "_stocks_check", "crypto_": "_crypto_check", "contraband_": "_contraband_check", "phonesnap_": "_phonesnap_check", "phoneitem_": "_phonesnap_check", "itemfacts_": "_itemfacts_check", "kastelapp_": "_kastelapp_check", "atm_": "_atm_check", "skate_": "_skate_check", "clothing_": "_clothing_check", "pawnbox_": "_pawnbox_check", "invcols_": "_invcols_check", "kit_": "_kit_check", "heistdoors_": "_heistdoors_check", "npcexits_": "_npcexits_check", "textbox_": "_textbox_check", "banker_": "_bankers_check", "idcard_": "_idcard_check", "keys_": "_keys_check", "leasesetup_": "_leasesetups_check", "tilt_": "_tilt_check", "siren_": "_sirens_check", "storerob_": "_storerob_check", "wallet_": "_wallets_check", "talkmenu_": "_talkmenu_check", "cartune_": "_cartune_check", "chop_": "_chopshop_check", "cartheft_": "_cartheft_check", "numbers_": "_numbers_check", "blueprint_": "_blueprints_check", "chatnote_": "_chatnotes_check", "lean_": "_lean_check", "guide_": "_guide_check", "unseen_": "_unseen_check", "garage_": "_garage_check", "phonekit_": "_phonekit_check",
	"harm_": "_harm_check",
	"soon_": "_soon_check", "chatcmd_": "_chatcmd_check",
	"phonedarkweb_": "_phonedarkweb_check",
	"svcapp_": "_phone_services_check",
	"medical_": "_medical_check",
	"phoneeco_": "_phone_economy_check",
	"insurance_": "_insurance_check",
	"gadget_": "_gadget_check",
	"carfin_": "_carfinance_check",
	"sale_": "_auctions_check", "auct_": "_auctions_check",
	"biz_": "_businesses_check",
	"cityshops_": "_city_shops_check",
	"bars_": "_bars_check",
	"laundry_": "_laundromat_check",
	"networld_": "_networld_check",
	"bcour_": "_bcourier_check", "firm_": "_bcourier_check",
	"credit_": "_credit_check",
	"places_": "_places_check",
	"phonepolice_": "_phonepolice_check",
	"invest_": "_invest_check",
	"contactsapp_": "_contactsapp_check",
	"atmcrack_": "_atmcrack_check",
	"stolen_": "_stolengoods_check",
	"witness_": "_witness_check",
	"people_": "_people_check",
	"calm_": "_harbourcalm_check",
	"patrol_": "_patrols_check",
	"invade_": "_invasion_check",
	"drob_": "_dealerrobbery_check",
	"citizen_": "_citizen_check",
	"knock_": "_doorknocks_check",
	"qrows_": "_jobrows_check",
	"computer_": "_computers_check",
	"pcshell_": "_pcshell_check",
	"gangdeals_": "_gangdeals_check",
	"fcards_": "_frontcards_check",
	"turf_": "_turf_check",
	"plug_": "_plug_check",
	"hired_": "_hired_check",
	"gshare_": "_gshare_check",
	"gangheist_": "_gangheists_check",
	"herald_": "_herald_check",   # one row each, the last ends with }
	"craft_": "_crafting_check",
	"papers_": "_serialpapers_check",
	"casino_": "_casinotables_check",
	"roulette_": "_roulette_check",
	"hearth_": "_hearth_check",
	"homenet_": "_homenet_check",
	"itemlooks_": "_itemlooks_check",
	"femalefit_": "_femalefit_check",
	"pccase_": "_pccase_check",
	"rackrig_": "_rackrig_check",
	"ledger_": "_ledgerline_check",
	"mappc_": "_mapcomputers_check",
	"trust_": "_trust_check",
	"quest_": "_questlines_check",
	"leasedeal_": "_leasedeals_check",
	"terminal_": "_terminal_check",
	"callout_": "_callouts_check",
	"itrade_": "_itrades_check",
	"reps_": "_reps_check",
	"illjob_": "_illjobs_check",
	"cleaner_": "_cleaner_check",
	"phoneset_": "_phonesettings_check",
	"indicator_": "_indicators_check",
	"othermods_": "_othermods_check",
	"lssmd_": "_lssmd_check",
	"houselist_": "_houselist_check",
	"citydate_": "_citydate_check",
	"firsthours_": "_firsthours_check",
	"growing_": "_growing_check",
	"bribe_": "_bribe_check",
	"housekey_": "_housekeys_check",
	"photocam_": "_photocam_check",
	"hphoto_": "_hphoto_check",
	"smallads_": "_smallads_check",
	"line_": "_line_check",
	"spawnback_": "_spawnback_check",
	"newplayer_": "_newplayer_check",
	"harch_": "_harch_check"}
## Admin checks run_tester.py takes part in: it watches the mods log for "admin step <token> <step> [args]" lines and
## then edits rp_admin/staff.json (staff_mod, unstaff) or writes an admin_*.json command file (bring, file_announce,
## file_ban). It also checks the server log for the admin_refused / admin_action / admin_command rows afterwards.
const ADMIN_WINDOW := &"hood_rp_admin"
const KEYS_WINDOW := &"hood_rp_keys"
## The nine icons the RP phone is designed to show (views/phone_layout.gd header). Reported next to the set the
## layout's own rules give.
## 2026-12-11: Territory took the Taxi icon's slot (the Taxi app is gone: driving in Jobs, a lift in Services).
## J3 (2026-12-14): Vehicles took that slot; Territory is a Coming soon row in Contacts, Your Gang.
const DESIGN_NINE := ["jobs", "hood_rp_economy", "hood_rp_stats", "hood_rp_contacts", "map", "hood_rp_vehicles",
	"hood_rp_darkweb", "hood_rp_leases", "hood_rp_soon"]
const TAXI_APP := "hood_rp_taxi"
const VEHICLES_APP := "hood_rp_vehicles"
const TERRITORY_APP := "hood_rp_territory"
const RP_CHAR_WINDOW := &"hood_rp_char_create"
const GAME_CREATOR := &"character_creator"

var hood
var net: Node
var _on := false
var _report_base := ""
var _timeout := DEFAULT_TIMEOUT
var _join_host := ""
var _join_port := 0
var _mode := "normal"
var _announce_token := ""
var _only := PackedStringArray()
var _started_msec := 0
var _results: Array = []          # [{name, status, detail, data, seconds, errors}]
var _catcher: Catcher
var _logger_on := false
var _finished := false

# What we heard on the way in (signals and server messages, recorded from setup on).
var _events: Array = []           # [{t, what}]
var _key_issued := false
var _key_refused := ""
var _char_results: Array = []     # every char_result {ok, need, reason, card}
var _session_end := ""
var _game_look_made := false
var _self_joined := false
var _admin_me: Array = []         # every admin_me {role, ops}
var _careers: Array = []          # every careers_state
var _admin_results: Array = []    # every admin_result {op, ok, text, rows}
var _alerts: Array = []           # every alert {id, text, kind, sound}
var _toasts: Array = []           # every toast {text, kind}
var _last_msg := {}               # officer_phone: channel -> the last message on it (kastel_thread, darkweb_state, ...)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(ARG):
			_on = true
			_report_base = _clean_report_path(arg.trim_prefix(ARG))
		elif arg.begins_with(ARG_TIMEOUT):
			_timeout = maxf(30.0, arg.trim_prefix(ARG_TIMEOUT).to_float())
		elif arg.begins_with(ARG_MODE):
			_mode = arg.trim_prefix(ARG_MODE).strip_edges()
		elif arg.begins_with(ARG_ANNOUNCE):
			_announce_token = arg.trim_prefix(ARG_ANNOUNCE).strip_edges()
		elif arg.begins_with(ARG_ONLY):
			_only = arg.trim_prefix(ARG_ONLY).split(",", false)
		elif arg.begins_with(ARG_JOIN):
			var target := arg.trim_prefix(ARG_JOIN)
			_join_host = target.get_slice(":", 0)
			_join_port = target.get_slice(":", 1).to_int() if target.contains(":") else 27015
	if not _on:
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_msec = Time.get_ticks_msec()
	_catcher = Catcher.new()
	OS.add_logger(_catcher)
	_logger_on = true
	_note("selftest on (%s), report %s, timeout %d s, account %s" % [_mode, _report_base, int(_timeout), _account()])
	net.on("key_issued", func(_d: Variant) -> void:
		_key_issued = true
		_event("key_issued"))
	net.on("key_refused", func(d: Variant) -> void:
		_key_refused = String((d as Dictionary).get("reason", "refused")) if d is Dictionary else "refused"
		_event("key_refused: " + _key_refused))
	net.on("char_result", func(d: Variant) -> void:
		if d is Dictionary:
			_char_results.append((d as Dictionary).duplicate(true))
			_event("char_result ok=%s need=%s" % [d.get("ok", false), d.get("need", false)]))
	net.on("careers_state", func(d: Variant) -> void:
		if d is Dictionary:
			_careers.append((d as Dictionary).duplicate(true)))
	net.on("admin_me", func(d: Variant) -> void:
		if d is Dictionary:
			_admin_me.append((d as Dictionary).duplicate(true))
			_event("admin_me role '%s'" % String(d.get("role", ""))))
	net.on("admin_result", func(d: Variant) -> void:
		if d is Dictionary:
			_admin_results.append((d as Dictionary).duplicate(true)))
	net.on("alert", func(d: Variant) -> void:
		if d is Dictionary:
			_alerts.append((d as Dictionary).duplicate(true)))
	net.on("toast", func(d: Variant) -> void:
		if d is Dictionary:
			_toasts.append((d as Dictionary).duplicate(true)))
	for channel: String in ["kastel_thread", "darkweb_state", "heists_state", "text_threads", "stats"]:
		net.on(channel, func(d: Variant) -> void:
			if d is Dictionary:
				_last_msg[channel] = (d as Dictionary).duplicate(true))
	net.active_changed.connect(func(on: bool) -> void: _event("rp active %s" % on))
	Net.session_started.connect(func() -> void: _event("session started (connected)"))
	Net.session_ended.connect(func(reason: String) -> void:
		_session_end = reason
		_event("session ended: " + reason))
	Net.connection_failed.connect(func(reason: String) -> void:
		_session_end = reason
		_event("connection failed: " + reason))
	hood.player_ready.connect(func(_p: Node) -> void: _event("player ready (body spawned)"))
	_run.call_deferred()


func _exit_tree() -> void:
	_drop_logger()


func _process(_delta: float) -> void:
	if not _on or _finished:
		return
	# The game's own character creator (first join to a world with no look for this account): randomise and confirm,
	# or the body never comes.
	var creator: Object = UIManager.find_window(GAME_CREATOR) if UIManager != null else null
	if creator != null and bool(creator.get(&"is_open")) and not _game_look_made:
		_game_look_made = true
		_event("game character creator open: randomise and confirm")
		if creator.has_method(&"_on_randomize"):
			creator.call(&"_on_randomize")
		if creator.has_method(&"_on_confirm"):
			creator.call_deferred(&"_on_confirm")
	if _elapsed() > _timeout:
		_finished = true
		_results.append(_result("timeout", "fail", "the whole run took longer than %d s" % int(_timeout), {}, 0.0, []))
		_finish()


# ------------------------------------------------------------------ the run

func _run() -> void:
	var failed_join := ""
	for check: String in (OFFICER_CHECKS if _mode == "officer" else CHECKS):
		if _finished:
			return
		if not _wanted(check):
			continue
		var t0 := _elapsed()
		_catcher.tag = check
		var out: Dictionary
		if failed_join != "" and NEEDS_JOIN.has(check):
			out = _fail("not run: " + failed_join)
		elif has_method("_check_" + check):
			out = await Callable(self, "_check_" + check).call()
		elif _forwarder(check) != "":
			out = await Callable(self, _forwarder(check)).call(check)
		else:
			out = _fail("no function _check_" + check)
		if _finished:
			return
		_catcher.tag = "between"
		var res := _result(check, String(out.get("status", "fail")), String(out.get("detail", "")),
			out.get("data", {}), _elapsed() - t0, _catcher.take(check))
		# a check whose own run printed a script error has not passed
		if res["status"] == "pass" and _has_script_error(res["errors"]):
			res["status"] = "fail"
			res["detail"] = "%s; but script errors were printed during it" % res["detail"]
		_results.append(res)
		_note("%s %s: %s" % [String(res["status"]).to_upper(), check, res["detail"]])
		if check == "join_identity" and res["status"] != "pass":
			failed_join = "the join failed"
	_finished = true
	_finish()


## Is this check asked for? Everything without --hood-rp-selftest-only.
func _wanted(check: String) -> bool:
	if _only.is_empty() or BASE_CHECKS.has(check):
		return true
	for name: String in _only:
		if check == name or check.begins_with(name + "_"):
			return true
	return false


func _finish() -> void:
	_catcher.tag = "end"
	_write_report()
	var code := 0
	for r: Dictionary in _results:
		if r["status"] == "fail":
			code = 1
	_note("selftest done, exit code %d" % code)
	if Net.is_online():
		Net.leave("")
	await get_tree().create_timer(1.0, true, false, true).timeout
	_drop_logger()
	get_tree().quit(code)


# ------------------------------------------------------------------ checks

func _check_join_identity() -> Dictionary:
	# the game's --join normally started it; join ourselves only if nothing did
	if not await _wait_for(func() -> bool: return Net.is_online() or not (Net.get(&"_last_join") as Dictionary).is_empty(), 20.0):
		if _join_host == "":
			return _fail("the game never started a join (no --join, no --hood-rp-selftest-join)")
		_self_joined = true
		_event("joining %s:%d ourselves" % [_join_host, _join_port])
		if not Net.join_game(_join_host, _join_port, GameConfig.player_name):
			return _fail("Net.join_game refused: " + Net.last_error)
	var got_body := await _wait_for(_body_or_refusal, 150.0)
	var data := {"account": _account(), "key_issued_now": _key_issued, "self_joined": _self_joined,
		"game_look_made_now": _game_look_made, "peer_id": multiplayer.get_unique_id() if Net.is_online() else 0,
		"events": _events.duplicate()}
	if _key_refused != "":
		return _fail("the server refused our account key: " + _key_refused, data)
	if not got_body:
		return _fail("no player body after 150 s (identity check held or join hung)", data)
	if UIManager.local_player == null:
		return _fail("left the session before the body came: " + _session_end, data)
	# the game's own join flow ends with "in play" (boot.gd, LoadTrace): checks start after that
	var in_play := await _wait_for(func() -> bool: return LoadTrace.flow == "", 60.0)
	data["load_stages"] = Array(LoadTrace.stages_of("join"))
	if not in_play:
		return _fail("the body came but the join never reached 'in play' (stage %s)" % LoadTrace.current, data)
	var detail := "joined as peer %d, account %s, key %s" % [data["peer_id"], _account(),
		"registered now (new account)" if _key_issued else "verified (known account)"]
	return _pass(detail, data)


func _body_or_refusal() -> bool:
	return UIManager.local_player != null or _key_refused != "" or (not Net.is_online() and _session_end != "")


func _check_rp_active() -> Dictionary:
	var ok := await _wait_for(func() -> bool: return net.active, 45.0)
	var data := {"server_info": net.server_info.duplicate(), "features": net.shared("features", {}),
		"whoami": net.me.duplicate()}
	if not ok:
		return _fail("no pong from the RP server within 45 s after the body came", data)
	return _pass("pong from '%s' v%s" % [net.server_info.get("name", "?"), net.server_info.get("version", "?")], data)


func _check_character() -> Dictionary:
	# the server tells the status once joined and listening
	if not await _wait_for(func() -> bool: return not _char_results.is_empty(), 30.0):
		return _fail("the server sent no char_result within 30 s of RP turning on")
	var first: Dictionary = _char_results[0]
	if bool(first.get("ok", false)):
		var card: Dictionary = first.get("card", {})
		return _pass("loaded: %s %s, card %s" % [card.get("first", "?"), card.get("last", "?"), card.get("number", "?")],
			{"card": card, "created_now": false})
	if not bool(first.get("need", false)):
		return _fail("first char_result is neither ok nor a request: %s" % first.get("reason", ""), {"answer": first})
	# fill in and send our own character creation window, as a player would
	var view: Object = _view("character_create")
	if view == null:
		return _fail("views/character_create.gd is not loaded")
	var built := await _wait_for(_char_window_ready.bind(view), 15.0)
	var via := "window"
	if built:
		(view.get(&"_first") as LineEdit).text = "Tess"
		(view.get(&"_last") as LineEdit).text = "Tester"
		var nat: OptionButton = view.get(&"_nationality")
		if nat.item_count > 1:
			nat.select(1)
		var picker: Object = view.get(&"_picker")
		if picker != null and picker.has_method(&"_randomise"):
			picker.call(&"_randomise")
		view.call(&"_submit")
	else:
		via = "direct request (the window did not open within 15 s)"
		var nats: Array = first.get("nationalities", [])
		net.request("char_create", {"first": "Tess", "last": "Tester", "born": "1995-05-05",
			"nationality": String(nats[0]) if not nats.is_empty() else "", "height": 175})
	var done := await _wait_for(_char_answered.bind(String(first.get("reason", ""))), 20.0)
	var last: Dictionary = _char_results.back()
	var data := {"via": via, "answers": _char_results.duplicate(true), "created_now": true}
	if not done or not bool(last.get("ok", false)):
		return _fail("character creation via %s was not accepted: %s" % [via, last.get("reason", "no answer")], data)
	var card: Dictionary = last.get("card", {})
	var w2: Object = UIManager.find_window(RP_CHAR_WINDOW)
	data["window_closed"] = w2 == null or not bool(w2.get(&"is_open"))
	return _pass("created via %s: card %s" % [via, card.get("number", "?")], data)


func _char_window_ready(view: Object) -> bool:
	var w: Object = UIManager.find_window(RP_CHAR_WINDOW)
	return w != null and bool(w.get(&"is_open")) and is_instance_valid(view.get(&"_first"))


## A second char_result came: accepted, or refused with a new reason.
func _char_answered(first_reason: String) -> bool:
	if _char_results.size() < 2:
		return false
	var last: Dictionary = _char_results.back()
	return bool(last.get("ok", false)) or String(last.get("reason", "")) != first_reason


func _check_phone_layout() -> Dictionary:
	var phone: Object = _phone()
	if phone == null:
		return _fail("no phone window (UIManager.find_window(&\"phone\"))")
	var layout: Object = _layout()
	if layout == null:
		return _fail("views/phone_layout.gd is not running (no hood_rp_phone meta)")
	await _frames(30)   # let the layout apply after features arrived
	if phone.get(&"_apps_box") == null:
		return _fail("the phone screen was never built (_apps_box is null)")
	phone.call(&"show_page", &"menu")
	await _frames(5)
	var table := _icon_table(phone, layout)
	var icons: Array = table["icons"]
	var shown: Array = table["shown"]
	var expected: Array = table["expected"]
	var grid: Node = phone.get(&"_apps_box")
	var data := {"icons": icons, "shown": shown, "expected": expected, "design_nine": DESIGN_NINE,
		"layout_saw_this_phone": (layout.get(&"_phones") as Array).has(phone),
		"grid_visible_in_tree": (grid as CanvasItem).is_visible_in_tree(), "grid_size": str((grid as Control).size),
		"page": String(phone.get(&"_page"))}
	var problems: Array = []
	var misnamed := icons.filter(func(r: Dictionary) -> bool: return r["node"] != "App_" + String(r["id"]))
	data["misnamed_icons"] = misnamed.size()
	if not misnamed.is_empty():
		problems.append("%d icon(s) not named App_<id> (e.g. %s for %s), so lookups by name miss them" % [
			misnamed.size(), misnamed[0]["node"], misnamed[0]["id"]])
	var extra := shown.filter(func(id) -> bool: return not expected.has(id))
	var missing := expected.filter(func(id) -> bool: return not shown.has(id))
	if not extra.is_empty():
		problems.append("shown but should not be: %s" % ", ".join(extra))
	if not missing.is_empty():
		problems.append("missing: %s" % ", ".join(missing))
	if shown.size() > 9:
		problems.append("%d icons visible, at most 9 expected" % shown.size())
	if shown.has("messages"):
		problems.append("Messages is visible")
	if shown.is_empty():
		problems.append("no icon visible at all (blank grid)")
	if not data["layout_saw_this_phone"]:
		problems.append("the layout's on_built hook never ran on this phone")
	var not_design := DESIGN_NINE.filter(func(id) -> bool: return not shown.has(id))
	data["design_icons_not_shown"] = not_design
	if not problems.is_empty():
		return _fail("; ".join(problems) + " (showing %d: %s)" % [shown.size(), ", ".join(shown)], data)
	return _pass("%d icons shown: %s" % [shown.size(), ", ".join(shown)], data)


## Every icon of the phone grid {id, node, visible, ...}, the ids shown, and the ids the layout's own rules
## (views/phone_layout.gd RP_APPS, NESTED, FEATURE_OF, HIDDEN_ON_RP, its _hidden) want shown, before any restrict list.
func _icon_table(phone: Object, layout: Object) -> Dictionary:
	var c: Dictionary = (layout.get_script() as Script).get_script_constant_map()
	var rp_apps: Array = c["RP_APPS"]
	var nested: Dictionary = c["NESTED"]
	var feature_of: Dictionary = c["FEATURE_OF"]
	var hidden_on_rp: Array = c["HIDDEN_ON_RP"]
	var own_hidden: Dictionary = layout.get(&"_hidden")
	var icons: Array = []
	var shown: Array = []
	var expected: Array = []
	var grid: Node = phone.get(&"_apps_box")
	for icon: Node in grid.get_children():
		if icon.is_queued_for_deletion():
			continue
		var id := _icon_id(icon)
		var ci := icon as CanvasItem
		var row := {"id": id, "node": String(icon.name), "visible": ci.visible if ci != null else false,
			"visible_in_tree": ci.is_visible_in_tree() if ci != null else false,
			"label": String(icon.get_meta(&"label", "")), "size": str((icon as Control).size) if icon is Control else ""}
		icons.append(row)
		if row["visible"]:
			shown.append(id)
		var want := true
		if rp_apps.has(id):
			want = not nested.has(id) and (not feature_of.has(id) or net.feature_on(String(feature_of[id])))
		elif hidden_on_rp.has(id):
			want = id == "bank" and not hood.phone.apps.has("hood_rp_economy")
		if own_hidden.has(id):
			want = false
		if want:
			expected.append(id)
	return {"icons": icons, "shown": shown, "expected": expected}


func _check_phone_apps() -> Dictionary:
	var phone: Object = _phone()
	var layout: Object = _layout()
	if phone == null or layout == null or phone.get(&"_apps_box") == null:
		return _fail("no built phone or no layout")
	var c: Dictionary = (layout.get_script() as Script).get_script_constant_map()
	var nested: Dictionary = c["NESTED"]
	var feature_of: Dictionary = c["FEATURE_OF"]
	var rows: Array = []
	var bad: Array = []
	var skipped: Array = []
	for id: String in c["RP_APPS"]:
		if not hood.phone.apps.has(id):
			skipped.append(id + " (not registered)")
			continue
		if feature_of.has(id) and not net.feature_on(String(feature_of[id])):
			skipped.append("%s (feature %s off)" % [id, feature_of[id]])
			continue
		layout.call(&"clear_came_from")
		phone.call(&"show_page", &"menu")
		await _frames(2)
		var before := _catcher.count()
		layout.call(&"open_app", phone, id)
		await _frames(4)
		var page: Control = phone.call(&"mod_page", id)
		var on_page := String(phone.get(&"_page"))
		var row := {"id": id, "page_found": page != null, "page_visible": page != null and page.visible,
			"phone_page": on_page, "children": page.get_child_count() if page != null else 0}
		var problems: Array = []
		if page == null:
			problems.append("no page")
		elif not page.visible:
			problems.append("page not visible")
		if on_page != "mod:" + id:
			problems.append("phone is on %s" % on_page)
		if page != null and page.get_child_count() == 0:
			problems.append("page is empty")
		if nested.has(id):
			var parent := String(nested[id])
			var path: Array = [on_page]
			for i in 3:
				phone.call(&"_back_step")
				await _frames(3)
				path.append(String(phone.get(&"_page")))
				if String(phone.get(&"_page")) != on_page:
					break
			row["back_path"] = path
			if path.back() != "mod:" + parent:
				problems.append("Back went to %s, not its parent %s" % [path.back(), parent])
		var errs := _catcher.since(before)
		row["errors"] = errs
		if _has_script_error(errs):
			problems.append("%d script error(s)" % errs.size())
		row["problems"] = problems
		rows.append(row)
		if not problems.is_empty():
			bad.append("%s: %s" % [id, ", ".join(problems)])
	phone.call(&"show_page", &"menu")
	var data := {"apps": rows, "skipped": skipped}
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("%d app pages opened%s" % [rows.size(), (", skipped " + ", ".join(skipped)) if not skipped.is_empty() else ""], data)


## The Taxi app is gone (2026-12-11): on RP the game's Taxi icon is hidden and no hood_rp_taxi page is registered.
## J3 (2026-12-14): the Vehicles icon sits in that slot and opens its page; no Territory icon or page is left, and
## Territory waits in Contacts, Your Gang (contacts.gd GANG_SOON). While a restrict list (police on duty) leaves
## Vehicles out, its icon half is skipped.
func _check_vehicles_icon() -> Dictionary:
	var phone: Object = _phone()
	var layout: Object = _layout()
	if phone == null or layout == null or phone.get(&"_apps_box") == null:
		return _fail("no built phone or no layout")
	var taxi := _icon_of(phone, "taxi") as CanvasItem
	var territory := _icon_of(phone, TERRITORY_APP) as CanvasItem
	var icon := _icon_of(phone, VEHICLES_APP) as BaseButton
	var allowed: Variant = layout.get(&"_allowed")
	var restricted: bool = allowed is Array and not (allowed as Array).is_empty() \
		and not (allowed as Array).has(VEHICLES_APP)
	var contacts: Object = Engine.get_meta(&"hood_rp_contacts") if Engine.has_meta(&"hood_rp_contacts") else null
	var soon: Variant = (contacts.get_script() as Script).get_script_constant_map().get("GANG_SOON") \
		if contacts != null else null
	var data := {"taxi_icon_visible": taxi != null and taxi.visible, "taxi_app_registered": hood.phone.apps.has(TAXI_APP),
		"territory_icon_visible": territory != null and territory.visible,
		"territory_app_registered": hood.phone.apps.has(TERRITORY_APP),
		"vehicles_icon": icon != null, "vehicles_visible": icon != null and icon.visible, "restricted": restricted,
		"gang_soon": soon}
	var problems: Array = []
	if bool(data["taxi_icon_visible"]):
		problems.append("the game's Taxi icon shows on RP")
	if bool(data["taxi_app_registered"]):
		problems.append("a %s page is still registered" % TAXI_APP)
	if bool(data["territory_icon_visible"]) or bool(data["territory_app_registered"]):
		problems.append("Territory is still an app on the phone")
	if contacts != null and not (soon is Array and str(soon).contains("Territory")):
		problems.append("no Territory row in Contacts, Your Gang (contacts.gd GANG_SOON)")
	if not restricted:
		if icon == null:
			problems.append("no Vehicles icon in the grid")
		elif not icon.visible:
			problems.append("the Vehicles icon is hidden")
		else:
			phone.call(&"show_page", &"menu")
			await _frames(2)
			icon.pressed.emit()
			await _frames(4)
			var on_page := String(phone.get(&"_page"))
			var page: Control = phone.call(&"mod_page", VEHICLES_APP)
			data["phone_page"] = on_page
			data["vehicles_children"] = page.get_child_count() if page != null else 0
			if on_page != "mod:" + VEHICLES_APP or page == null or not page.visible:
				problems.append("the Vehicles icon opened %s" % on_page)
			phone.call(&"show_page", &"menu")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("Taxi icon hidden, no Taxi or Territory app, Territory in Your Gang%s" % ("; Vehicles opens its page"
		if not restricted else "; Vehicles left out by the restrict list"), data)


func _check_pause_players() -> Dictionary:
	var pause: Object = UIManager.find_window(&"pause")
	if pause == null:
		return _fail("no pause window")
	var opened := false
	if pause.get(&"_players_row") == null:
		UIManager.open(&"pause")
		opened = true
		await _frames(5)
	if pause.has_method(&"_refresh_players"):
		pause.call(&"_refresh_players")
	await _frames(2)
	var row: Node = pause.get(&"_players_row")
	var cards: Array = []
	if row != null:
		for child: Node in row.get_children():
			if not child.is_queued_for_deletion():
				cards.append(String(child.name))
	if opened and bool(pause.get(&"is_open")):
		pause.call(&"close")
	var data := {"cards": cards, "net_peers": Net.peers.keys(), "local_id": Net.local_id()}
	if row == null:
		return _fail("the pause window has no players row", data)
	if cards.has("Player_1"):
		return _fail("peer 1 (the dedicated server) is in the pause menu's player list: %s" % ", ".join(cards), data)
	return _pass("players listed: %s" % ", ".join(cards), data)


func _check_server_body_hidden() -> Dictionary:
	await _wait_seconds(1.5)   # parts/host_actor.gd checks every 0.5 s
	var world: Node = WorldRuntime.current
	if world == null or world.get(&"players_root") == null:
		return _fail("no world or players_root")
	var root: Node = world.get(&"players_root")
	var names: Array = []
	for child: Node in root.get_children():
		names.append(String(child.name))
	var body := root.get_node_or_null(^"1") as Node3D
	var data := {"players_root_children": names}
	if body == null:
		return _pass("no body for peer 1 on this client", data)
	data["visible"] = body.visible
	data["in_player_group"] = body.is_in_group(&"player")
	if body.visible:
		return _fail("the server's own body (players_root/1) is visible", data)
	return _pass("the server's body is there but hidden%s" % (" (still in group player)" if data["in_player_group"] else ""), data)


func _check_kastel_no_build() -> Dictionary:
	var zone: Node3D = null
	var zones: Array = []
	for node: Node in get_tree().get_nodes_in_group(ApartmentZone.GROUP):
		zones.append(String(node.name))
		if String(node.name) == "KastelBuildZone":
			zone = node as Node3D
	if zone == null:
		return _fail("no ApartmentZone named KastelBuildZone in the tree (%d zones)" % zones.size(), {"zones": zones})
	var shape := zone.get_node_or_null(^"Shape") as Node3D
	var point: Vector3 = shape.global_position if shape != null else zone.global_position
	var player: Node = UIManager.local_player
	var allowed := ApartmentZone.allows_at(point, player)
	var data := {"point": str(point), "inside": zone.call(&"contains_point", point), "allows_at": allowed,
		"zone_allows_player": zone.call(&"allows_player", player), "rp_active": net.active}
	if allowed:
		return _fail("ApartmentZone.allows_at says building is allowed inside Kastel HQ", data)
	return _pass("building inside Kastel HQ is refused", data)


## The dedicated server's console `announce` (community loader server_admin.gd _rpc_announce, shown here by
## parts/dedicated_marker.gd). run_tester.py passes a token, waits for our "announce wait" line in the mods log and
## then sends `announce HOOD RP tester <token>` through the server's hood_server.commands file.
func _check_announce() -> Dictionary:
	if _announce_token == "":
		return _skip("no --hood-rp-selftest-announce token (run_tester.py sends one)")
	# The stand-in node (parts/dedicated_marker.gd AdminStub) hands the RPC to its part's _announce, which always logs
	# "server announcement: Admin: <text>" (the toast is skipped headless). The check asserts that line; a recorder
	# in between only tells "RPC never arrived" apart from "arrived but not logged".
	var stub := get_node_or_null(^"/root/HoodModLoader/HoodServerAdmin")
	var recorder := AnnounceRecorder.new()
	if stub != null and stub.get(&"owner_part") != null:
		recorder.real = stub.get(&"owner_part")
		stub.set(&"owner_part", recorder)
	var before := _catcher.count()
	var lines_before := _mod_log_lines().size()
	_note("announce wait " + _announce_token)
	var got := await _wait_for(func() -> bool: return _announce_seen(lines_before), 45.0)
	await _frames(10)
	if stub != null and recorder.real != null:
		stub.set(&"owner_part", recorder.real)
	var errs := _catcher.since(before)
	var bad := errs.filter(func(e: Dictionary) -> bool: return String(e["type"]) in ["error", "script"])
	var line := _announce_line(lines_before)
	var headless := DisplayServer.get_name() == "headless"
	var data := {"token": _announce_token, "log_line": line, "rpc_texts": recorder.texts, "errors": errs,
		"stub_found": stub != null, "headless": headless}
	var expected := "server announcement: Admin: HOOD RP tester " + _announce_token
	data["expected"] = expected
	if not got:
		if recorder.has(_announce_token):
			return _fail("the RPC reached the stand-in with our text but no '%s' line was logged within 45 s" % expected, data)
		return _fail("no announcement with our token arrived within 45 s (stand-in node %s)" % ("found" if stub != null else "missing"), data)
	if not bad.is_empty():
		return _fail("announcement arrived but %d engine error(s) came with it: %s" % [bad.size(), bad[0]["text"]], data)
	if not line.contains(expected):
		return _fail("a line with our token was logged but it is not '%s': %s" % [expected, line], data)
	return _pass("logged: " + expected + (" (headless: toast skipped)" if headless else " (toast shown)"), data)


func _mod_log_lines() -> PackedStringArray:
	var loader := get_node_or_null(^"/root/HoodModLoader")
	if loader == null or not loader.has_method(&"log_lines"):
		return PackedStringArray()
	return loader.call(&"log_lines")


func _announce_line(from: int) -> String:
	var lines := _mod_log_lines()
	for i in range(from, lines.size()):
		if lines[i].contains(_announce_token) and lines[i].contains("server announcement:"):
			return lines[i]
	return ""


func _announce_seen(from: int) -> bool:
	return _announce_line(from) != ""


## The officer's phone (v0.2.105, 2026-12-11). Asked 2026-12-11: a police phone shows nothing illegal, on duty or off,
## "it just looks like a civ phone without any of the illegal gubbins". Off duty: the citizen's grid with the Dark web
## gone (not greyed) and the Police icon in its slot, nothing locked. On duty: the same nine icons, only
## views/police.gd ON_DUTY_APPS open, every other icon greyed out and locked ("Off duty only."), the police look.
## Both: no illegal icon, no KASTEL Network or Your Gang row in Contacts, no Kastel row in Recent, no illegal Coming
## soon entry or line, and the server sends no Kastel thread, Dark web or heist
## content, no Kastel text thread and no crime numbers. run_tester.py --officer made this account an officer with an
## rp_admin police file; here it goes on duty like the app's Duty switch does, then off again.
func _check_officer_phone() -> Dictionary:
	var phone: Object = _phone()
	var layout: Object = _layout()
	var police: Object = _view("police")
	if phone == null or layout == null or police == null or phone.get(&"_apps_box") == null:
		return _fail("no built phone, layout or police view")
	if not net.feature_on("police"):
		return _fail("the police feature is off on this server")
	if not layout.has_method(&"is_locked") or not layout.has_method(&"police_phone"):
		return _fail("views/phone_layout.gd has no is_locked / police_phone (an old build)")
	var pc: Dictionary = (police.get_script() as Script).get_script_constant_map()
	var lc: Dictionary = (layout.get_script() as Script).get_script_constant_map()
	var on_duty_apps: Array = pc["ON_DUTY_APPS"]
	var police_id := String(pc["APP_ID"])
	var darkweb := String(pc.get("DARKWEB_APP", "hood_rp_darkweb"))
	var illegal_apps: Array = lc.get("ILLEGAL_APPS", [darkweb])
	var problems: Array = []
	# off duty first (an earlier check may have left us on duty)
	if (layout.get(&"_restricts") as Dictionary).has("police"):
		net.request("police", {"op": "duty", "on": false})
		await _wait_for(func() -> bool: return not (layout.get(&"_restricts") as Dictionary).has("police"), 15.0)
	phone.call(&"show_page", &"menu")
	var police_phone := await _wait_for(func() -> bool: return bool(layout.call(&"police_phone")), 15.0)
	await _frames(10)
	var off := _icon_table(phone, layout)
	var off_shown: Array = off["shown"]
	var off_expected: Array = (off["expected"] as Array).filter(func(id) -> bool: return not illegal_apps.has(id))
	if not off_expected.has(police_id):
		off_expected.append(police_id)
	var off_locked: Array = off_shown.filter(func(id) -> bool: return bool(layout.call(&"is_locked", phone, id)))
	var off_order := _visible_order(phone)
	if not police_phone:
		problems.append("the layout never became a police phone (views/police.gd set_police_phone)")
	for id: String in illegal_apps:
		if off_shown.has(id):
			problems.append("off duty: the illegal app %s is on the grid (it should be gone, not greyed)" % id)
	if not off_shown.has(police_id):
		problems.append("off duty: the Police icon is not on the grid (it holds the Dark web's slot)")
	if off_shown.size() != 9:
		problems.append("off duty: %d icons on the grid, not 9" % off_shown.size())
	if not off_locked.is_empty():
		problems.append("off duty: locked icons (off duty every legal app works): %s" % ", ".join(off_locked))
	var off_missing := off_expected.filter(func(id) -> bool: return not off_shown.has(id))
	if not off_missing.is_empty():
		problems.append("off duty: missing from the grid: %s" % ", ".join(off_missing))
	var off_rows := await _illegal_rows(layout, "off duty")
	problems.append_array(off_rows["problems"])
	var police_off_at := off_order.find(police_id)
	# on duty
	net.request("police", {"op": "duty", "on": true})
	var restricted := await _wait_for(func() -> bool: return (layout.get(&"_restricts") as Dictionary).has("police"), 20.0)
	await _frames(20)
	phone.call(&"show_page", &"menu")
	await _frames(5)
	var table := _icon_table(phone, layout)
	var shown: Array = table["shown"]
	var expected: Array = (table["expected"] as Array).filter(func(id) -> bool: return not illegal_apps.has(id))
	if not expected.has(police_id):
		expected.append(police_id)
	var open_ids: Array = shown.filter(func(id) -> bool: return not bool(layout.call(&"is_locked", phone, id)))
	var locked_ids: Array = shown.filter(func(id) -> bool: return bool(layout.call(&"is_locked", phone, id)))
	var visible_order := _visible_order(phone)
	var police_at := visible_order.find(police_id)
	var on_rows := await _illegal_rows(layout, "on duty")
	problems.append_array(on_rows["problems"])
	var data := {"off_duty_shown": off_shown, "off_duty_order": off_order, "off_duty_locked": off_locked,
		"off_duty_rows": off_rows["data"], "icons": table["icons"], "shown": shown, "open": open_ids,
		"locked": locked_ids, "expected": expected, "on_duty_apps": on_duty_apps, "order": visible_order,
		"on_duty_rows": on_rows["data"], "look": layout.call(&"look"),
		"restricts": (layout.get(&"_restricts") as Dictionary).duplicate(true), "duty_restriction_seen": restricted}
	# off duty again, so the account is left as a plain officer (run_tester.py then takes the badge back)
	net.request("police", {"op": "duty", "on": false})
	data["back_off_duty"] = await _wait_for(func() -> bool: return not (layout.get(&"_restricts") as Dictionary).has("police"), 15.0)
	await _frames(10)
	data["after_shown"] = (_icon_table(phone, layout)["shown"] as Array)
	if not restricted:
		problems.append("the layout never got the police duty restriction (did the server put us on duty?)")
	if shown.is_empty():
		problems.append("no icon visible (blank grid)")
	if shown.size() != off_shown.size() or shown.size() != 9:
		problems.append("on duty: %d icons, off duty %d (both must be 9)" % [shown.size(), off_shown.size()])
	var extra := shown.filter(func(id) -> bool: return not expected.has(id))
	var missing := expected.filter(func(id) -> bool: return not shown.has(id))
	if not extra.is_empty():
		problems.append("on duty: shown but not expected: %s" % ", ".join(extra))
	if not missing.is_empty():
		problems.append("on duty: missing from the grid: %s" % ", ".join(missing))
	for id: String in illegal_apps:
		if shown.has(id):
			problems.append("on duty: the illegal app %s is on the grid" % id)
	var wrong_open := open_ids.filter(func(id) -> bool: return not on_duty_apps.has(id))
	var wrong_locked := locked_ids.filter(func(id) -> bool: return on_duty_apps.has(id))
	if not wrong_open.is_empty():
		problems.append("on duty: not a work app but not locked: %s" % ", ".join(wrong_open))
	if not wrong_locked.is_empty():
		problems.append("on duty: a work app is locked: %s" % ", ".join(wrong_locked))
	if police_at < 0 or police_at != police_off_at:
		problems.append("on duty: Police is icon %d, off duty it was icon %d (the same slot either way)" % [
			police_at + 1, police_off_at + 1])
	if String(data["look"]) != "police":
		problems.append("on duty: the home screen has no police look")
	if String(layout.call(&"look")) != "":
		problems.append("off duty again: the police look stayed")
	if not (data["after_shown"] as Array).has(police_id) or (data["after_shown"] as Array).has(darkweb):
		problems.append("off duty again: Police left the Dark web's slot or the Dark web came back")
	if not problems.is_empty():
		return _fail("; ".join(problems) + " (on duty: open %s, locked %s)" % [", ".join(open_ids), ", ".join(locked_ids)], data)
	return _pass("off duty %d icons, nothing locked, no Dark web; on duty %d icons, open %s, locked %s; Police in the Dark web's slot; no illegal rows or server content either way" % [
		off_shown.size(), shown.size(), ", ".join(open_ids), ", ".join(locked_ids)], data)


## What a police phone must not show, in the apps and from the server: {problems: [text], data}. `when` names the
## duty state in the problems.
func _illegal_rows(layout: Object, when: String) -> Dictionary:
	var problems: Array = []
	var data := {}
	# Contacts: no KASTEL Network or Your Gang row, no Kastel row in Recent
	var contacts: Object = _view("contacts")
	var quests := bool(net.feature_on("questlines"))   # then the Desk Sergeant is there instead, and the firmware is gone
	if contacts != null and contacts.has_method(&"_home_entries"):
		if quests:
			await _wait_for(func() -> bool: return bool((contacts.get(&"_quest_rows") as Dictionary).get("desk", false)), 6.0)
		var ids: Array = []
		for row: Dictionary in contacts.call(&"_home_entries"):
			ids.append(String(row.get("id", "")))
		data["contacts_rows"] = ids
		for bad: String in (["kastel", "gang", "guide", "firmware"] if quests else ["kastel", "gang", "guide", "desk"]):
			if ids.has(bad):
				problems.append("%s: Contacts shows the %s row" % [when, bad])
		if quests and not ids.has("desk"):
			problems.append("%s: Contacts has no Desk Sergeant" % when)
		var recent: Variant = contacts.get(&"_recent")
		if recent is Array:
			for r: Variant in recent:
				if r is Dictionary and String((r as Dictionary).get("with", "")) == "KASTEL":
					problems.append("%s: Contacts > Recent has a Kastel row" % when)
					break
	else:
		problems.append("%s: no Contacts view" % when)
	# Coming soon: no illegal entry, no illegal line
	if layout.has_method(&"_soon_entries"):
		var rm: GDScript = layout.get(&"_Roadmap")
		var bad_soon: Array = []
		for e: Dictionary in layout.call(&"_soon_entries"):
			if not bool(e.get("police", true)) or bool(rm.call(&"illegal_line", String(e.get("line", "")))) \
					or bool(rm.call(&"illegal_line", String(e.get("title", "")))):
				bad_soon.append(String(e.get("title", "")))
				continue
			for key: String in ["works", "testing", "todo"]:
				for line: Variant in e.get(key, []):
					if bool(rm.call(&"illegal_line", String(line))):
						bad_soon.append("%s: %s" % [String(e.get("title", "")), String(line)])
		data["soon_illegal"] = bad_soon
		if not bad_soon.is_empty():
			problems.append("%s: Coming soon shows illegal content: %s" % [when, "; ".join(bad_soon)])
	# the server: no Kastel thread, Dark web, heist, Kastel text or crime content for police
	_last_msg.clear()
	net.request("kastel_thread", {})
	net.request("darkweb_open", {})
	net.request("heists_open", {})
	net.request("text_threads", {})
	net.request("stats_get", {})
	await _wait_for(func() -> bool: return _last_msg.has("kastel_thread") and _last_msg.has("darkweb_state"), 8.0)
	await _frames(30)
	data["server"] = _last_msg.duplicate(true)
	var kt: Dictionary = _last_msg.get("kastel_thread", {})
	if bool(kt.get("ok", false)) or not (kt.get("msgs", []) as Array).is_empty() or not (kt.get("options", []) as Array).is_empty():
		problems.append("%s: the server sent the KASTEL Network thread to an officer" % when)
	var dw: Dictionary = _last_msg.get("darkweb_state", {})
	if not (dw.get("jobs", []) as Array).is_empty() or not (dw.get("holding", {}) as Dictionary).is_empty():
		problems.append("%s: the server sent Dark web contracts to an officer" % when)
	var hs: Dictionary = _last_msg.get("heists_state", {})
	if not (hs.get("heists", []) as Array).is_empty():
		problems.append("%s: the server sent the heist catalogue to an officer" % when)
	var tt: Dictionary = _last_msg.get("text_threads", {})
	for t: Variant in tt.get("threads", []):
		if t is Dictionary and String((t as Dictionary).get("with", "")) == "KASTEL":
			problems.append("%s: the server listed the Kastel text thread for an officer" % when)
			break
	var st: Dictionary = _last_msg.get("stats", {})
	var services: Object = _view("stats")
	if services != null and services.has_method(&"_illegal_stat"):
		for key: Variant in (st.get("values", {}) as Dictionary):
			if bool(services.call(&"_illegal_stat", String(key))):
				problems.append("%s: the server sent the crime number %s to an officer" % [when, String(key)])
	return {"problems": problems, "data": data}


## The app ids of the icons shown on this phone's grid, in grid order.
func _visible_order(phone: Object) -> Array:
	var order: Array = []
	var grid: Node = phone.get(&"_apps_box")
	for icon: Node in grid.get_children():
		if icon is CanvasItem and (icon as CanvasItem).visible and not icon.is_queued_for_deletion():
			order.append(_icon_id(icon))
	return order


# ------------------------------------------------------------------ keys and admin (voice_radio_admin.md part C)

## parts/binds.gd: every hood_rp_* action is in the InputMap; hood_rp_quick (the Z radial) is bound, to Z by default;
## a binds.json that puts hood_rp_quick on the game's interact key (F since J81) logs a clash and keeps Z; ids not in
## ACTIONS (old_menu, and vault, F6 until 2026-12-10: the vault opens at the bank clerk now) are ignored and
## hood_rp_vault is not in the InputMap; the KEYS window builds. The player's own binds.json is put back afterwards.
func _check_binds() -> Dictionary:
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _fail("parts/binds.gd is not running (no hood_rp_binds meta)")
	var c: Dictionary = (binds.get_script() as Script).get_script_constant_map()
	var file := String(c["FILE"])
	var missing: Array = []
	var keys := {}
	for row: Array in c["ACTIONS"]:
		var a := "hood_rp_" + String(row[0])
		if not InputMap.has_action(a):
			missing.append(a)
		keys[a] = String(binds.call(&"key_text", String(row[0])))
	# the game's keyboard binds we could not read from its scripts (open item in the design)
	var game_keys := {}
	for a: String in ["car_horn", "car_siren", "drive_gas", "drive_brake", "interact"]:
		var e: Variant = GameConfig.action_event(a) if GameConfig.has_method(&"action_event") else null
		game_keys[a] = GameConfig.format_event(e) if e != null else "Unbound"
	var had := FileAccess.file_exists(file)
	var old := FileAccess.get_file_as_string(file) if had else ""
	var lines_before := _mod_log_lines().size()
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f == null:
		return _fail("cannot write %s" % file)
	var interact_event: Variant = GameConfig.action_event("interact") if GameConfig.has_method(&"action_event") else null
	var interact_key := "F"
	if interact_event is InputEventKey:
		var ik := interact_event as InputEventKey
		interact_key = OS.get_keycode_string(ik.physical_keycode if ik.physical_keycode != KEY_NONE else ik.keycode)
	f.store_string(JSON.stringify({"hood_rp_quick": interact_key, "old_menu": "Q", "vault": "J", "_game_keys": 1,
		"_defaults": 2}))
	f.close()
	binds.call(&"load_binds")
	var quick_key := int(binds.call(&"key_of", "quick"))
	var stale_key := int(binds.call(&"key_of", "old_menu"))
	var vault_key := int(binds.call(&"key_of", "vault"))
	var vault_action := InputMap.has_action(&"hood_rp_vault")
	var refused: Array = (binds.get(&"file_clashes") as Array).duplicate(true)
	var logged := ""
	var lines := _mod_log_lines()
	for i in range(lines_before, lines.size()):
		if lines[i].contains("binds.json: quick on %s clashes with" % interact_key):
			logged = lines[i]
	# put the player's file back
	if had:
		var back := FileAccess.open(file, FileAccess.WRITE)
		if back != null:
			back.store_string(old)
			back.close()
	else:
		DirAccess.remove_absolute(file)
	binds.call(&"load_binds")
	var before := _catcher.count()
	hood.ui.open(KEYS_WINDOW)
	await _frames(10)
	var w: Object = UIManager.find_window(KEYS_WINDOW)
	var keys_open: bool = w != null and bool(w.get(&"is_open"))
	hood.ui.close(KEYS_WINDOW)
	await _frames(5)
	var quick_now := int(binds.call(&"key_of", "quick"))
	var data := {"keys": keys, "missing": missing, "quick_after_clash": OS.get_keycode_string(quick_key),
		"quick_now": OS.get_keycode_string(quick_now), "stale_old_menu": OS.get_keycode_string(stale_key),
		"stale_vault": OS.get_keycode_string(vault_key), "vault_action": vault_action,
		"file_clashes": refused, "log_line": logged, "keys_window_opened": keys_open, "game_keys": game_keys,
		"clashes_now": binds.call(&"clashes"), "window_errors": _catcher.since(before)}
	var problems: Array = []
	if not missing.is_empty():
		problems.append("not in the InputMap: %s" % ", ".join(missing))
	if not InputMap.has_action(&"hood_rp_quick") or quick_now == KEY_NONE:
		problems.append("hood_rp_quick (the Z radial) is not bound")
	if quick_key != KEY_Z:
		problems.append("hood_rp_quick is on %s after a clashing binds.json, not Z" % OS.get_keycode_string(quick_key))
	if stale_key != KEY_NONE:
		problems.append("the unknown old_menu id from binds.json was bound to %s" % OS.get_keycode_string(stale_key))
	if vault_key != KEY_NONE or vault_action:
		problems.append("the removed vault key is still bound (%s, in the InputMap: %s)" % [
			OS.get_keycode_string(vault_key), vault_action])
	if refused.filter(func(r: Dictionary) -> bool: return r["id"] == "quick" and (r["with"] as Array).has("interact")).is_empty():
		problems.append("no clash of quick with interact recorded: %s" % str(refused))
	if logged == "":
		problems.append("no 'binds.json: quick on %s clashes with' log line" % interact_key)
	if not keys_open:
		problems.append("the KEYS window did not open")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	var clash_row: Dictionary = refused.filter(func(r: Dictionary) -> bool: return r["id"] == "quick")[0]
	return _pass("%d actions in the InputMap; quick on %s; %s for quick clashed with %s and Z was kept; unknown id ignored; KEYS window built" % [
		keys.size(), OS.get_keycode_string(quick_now), interact_key, ", ".join(PackedStringArray(clash_row["with"]))], data)


## Not staff: give_cash is refused, admin_me has no role (run_tester.py checks the server's admin_refused row).
func _check_admin_denied() -> Dictionary:
	var me: Dictionary = await _ask_me()
	var res := await _admin("give_cash", {"target": multiplayer.get_unique_id(), "amount": 5, "reason": "tester"})
	var data := {"admin_me": me, "result": res}
	if me.is_empty():
		return _fail("no admin_me answer within 10 s", data)
	if String(me.get("role", "")) != "":
		return _fail("admin_me says role '%s' with no staff entry" % me.get("role"), data)
	if res.is_empty():
		return _fail("no admin_result for give_cash within 10 s", data)
	if bool(res.get("ok", true)):
		return _fail("give_cash was accepted from a non-staff account", data)
	return _pass("no role; give_cash refused: %s" % res.get("text", ""), data)


## As mod (run_tester.py adds the tester to staff.json): admin_me role mod; players lists us with account and
## character; heal and warn on ourselves succeed and the warning arrives as an alert; give_cash and ban are refused.
func _check_admin_mod() -> Dictionary:
	if _announce_token == "":
		return _skip("needs run_tester.py (no token)")
	var from := _admin_me.size()
	_step("staff_mod")
	var got := await _wait_for(func() -> bool: return _latest_role(from) == "mod", 40.0)
	var data := {"admin_me": _admin_me.slice(from)}
	if not got:
		return _fail("admin_me never said role mod within 40 s of the staff.json change", data)
	var me := multiplayer.get_unique_id()
	var players := await _admin("players")
	var heal := await _admin("heal", {"target": me})
	var alerts_from := _alerts.size()
	var warn := await _admin("warn", {"target": me, "reason": "tester warn " + _announce_token})
	var warned := await _wait_for(func() -> bool: return _alert_since(alerts_from, "admin.warn", _announce_token) != {}, 10.0)
	var mute := await _admin("mute", {"target": me, "reason": "tester"})
	var muted := await _admin("players")
	var unmute := await _admin("unmute", {"target": me, "reason": "tester"})
	var cash := await _admin("give_cash", {"target": me, "amount": 5, "reason": "tester"})
	var ban := await _admin("ban", {"target": me, "reason": "tester"})
	var shows_muted := false
	for row: Variant in muted.get("rows", []):
		if row is Dictionary and int(row.get("peer", 0)) == me:
			shows_muted = bool(row.get("muted", false))
	var mine: Dictionary = {}
	for row: Variant in players.get("rows", []):
		if row is Dictionary and int(row.get("peer", 0)) == me:
			mine = row
	data.merge({"players": players, "heal": heal, "warn": warn, "warn_alert": warned, "give_cash": cash, "ban": ban,
		"my_row": mine}, true)
	var problems: Array = []
	if mine.is_empty():
		problems.append("players does not list us (peer %d)" % me)
	elif String(mine.get("account", "")) != _account() or String(mine.get("character", "")) == "":
		problems.append("our players row has account '%s', character '%s'" % [mine.get("account", ""), mine.get("character", "")])
	if not bool(heal.get("ok", false)):
		problems.append("heal refused: %s" % heal.get("text", "no answer"))
	if not bool(warn.get("ok", false)):
		problems.append("warn refused: %s" % warn.get("text", "no answer"))
	elif not warned:
		problems.append("the warning alert never arrived")
	if not bool(mute.get("ok", false)) or not shows_muted or not bool(unmute.get("ok", false)):
		problems.append("mute and unmute: '%s', listed as muted %s, '%s'" % [mute.get("text", "no answer"), shows_muted,
			unmute.get("text", "no answer")])
	if cash.is_empty() or bool(cash.get("ok", true)):
		problems.append("give_cash was not refused for a mod")
	if ban.is_empty() or bool(ban.get("ok", true)):
		problems.append("ban was not refused for a mod")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("role mod; players lists us as %s (%s); heal and warn ok; give_cash and ban refused" % [
		mine.get("character", ""), mine.get("account", "")], data)


## The server's own checks on scratch files (modules/admin_actions.gd run_selftest): a command file has the role staff.json
## gives its writer, runs once and not when it is old; the panel on duty; muting; old results move away.
const ADMIN_ENGINE := ["file_role_from_staff", "file_runs_once", "file_too_old", "panel_closed_on_duty", "mute_and_unmute",
	"bans_and_whitelist", "old_results_moved", "log_moves_away"]


func _check_admin_engine() -> Dictionary:
	return await _server_rows("admin_selftest", "admin_selftest_result", ADMIN_ENGINE)


## Asks for a server selftest on `channel` and wants every check of `names` in its answer, passed.
func _server_rows(channel: String, answer: String, names: Array) -> Dictionary:
	var got: Array = []
	net.on(answer, func(d: Variant) -> void:
		if d is Dictionary:
			got.append(d))
	net.request(channel, {})
	if not await _wait_for(func() -> bool: return not got.is_empty(), 15.0):
		return _fail("no %s within 15 s" % answer)
	var d: Dictionary = got.back()
	var seen: Array = []
	var problems: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				problems.append("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")])
	for want: String in names:
		if not seen.has(want):
			problems.append("the server ran no %s check" % want)
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)), d)
	return _pass("server: %s all pass" % ", ".join(PackedStringArray(seen)), d)


## The F9 panel (views/admin.gd) builds headless on every page without errors, and a mod sees no cash or item
## controls.
func _check_admin_view() -> Dictionary:
	var view: Object = _view("admin")
	if view == null:
		return _fail("views/admin.gd is not loaded")
	if String(view.get(&"role")) == "":
		return _fail("the view has no role (admin_mod did not make us staff)")
	var before := _catcher.count()
	view.call(&"open_panel")
	await _frames(10)
	var w: Object = UIManager.find_window(ADMIN_WINDOW)
	var opened: bool = w != null and bool(w.get(&"is_open"))
	var texts := {}
	for p: String in ["players", "reports", "server"]:
		view.call(&"show_page", p)
		await _wait_seconds(1.0)
		texts[p] = _button_texts(view.get(&"_box"))
	var rows: Array = view.get(&"_players")
	if not rows.is_empty():
		view.call(&"show_page", "players")
		await _wait_seconds(0.5)
		view.set(&"_player", rows[0])
		view.call(&"_refresh")
		await _frames(3)
		texts["player_page"] = _button_texts(view.get(&"_box"))
	hood.ui.close(ADMIN_WINDOW)
	await _frames(5)
	var errs := _catcher.since(before)
	var forbidden: Array = []
	for p: String in texts:
		for t: String in texts[p]:
			var up := t.to_upper()
			if up.contains("CASH") or up.contains("ITEM") or up.contains("BAN"):
				forbidden.append("%s: %s" % [p, t])
	var data := {"opened": opened, "buttons": texts, "errors": errs, "ops": view.get(&"ops")}
	var problems: Array = []
	if not opened:
		problems.append("the admin window did not open")
	if not texts.has("player_page"):
		problems.append("no player row to open")
	elif not (texts["player_page"] as Array).has("WARN"):
		problems.append("the player page has no WARN button")
	elif not (texts["player_page"] as Array).has("MUTE") or (texts["player_page"] as Array).has("UNMUTE"):
		problems.append("the page of a player with a voice has no MUTE button, or UNMUTE too")
	if not forbidden.is_empty():
		problems.append("cash, item or ban controls for a mod: %s" % ", ".join(forbidden))
	if _has_script_error(errs):
		problems.append("%d script error(s)" % errs.size())
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("PLAYERS, REPORTS, SERVER and a player page built; no cash or item controls", data)


## A /report line, then reports_list returns it with a position; HANDLED writes reports_handled.json (run_tester.py
## checks that file and that reports.jsonl is untouched).
func _check_admin_reports() -> Dictionary:
	if _announce_token == "":
		return _skip("needs run_tester.py (no token)")
	var text := "tester " + _announce_token
	var toasts_from := _toasts.size()
	UIManager.submit_player_chat("/report " + text)
	var saved := await _wait_for(func() -> bool: return _toast_since(toasts_from, "Report #"), 15.0)
	var list := await _admin("reports_list")
	var row: Dictionary = {}
	for r: Variant in list.get("rows", []):
		if r is Dictionary and String(r.get("text", "")).contains(_announce_token):
			row = r
			break
	var data := {"saved_toast": saved, "toasts": _toasts.slice(toasts_from), "row": row}
	if row.is_empty():
		return _fail("reports_list has no row with our token (%d rows)" % (list.get("rows", []) as Array).size(), data)
	if not row.get("position") is Array:
		return _fail("our report row has no position", data)
	var id := String(row["id"])
	data["report_id"] = id
	# J74: a second /report is its own report; /reportcontinue then lands in that second report's thread
	await _wait_seconds(16.0)
	UIManager.submit_player_chat("/report second " + _announce_token)
	var second := await _report_row("second " + _announce_token)
	await _wait_seconds(16.0)
	UIManager.submit_player_chat("/reportcontinue more " + _announce_token)
	var more := await _report_row("more " + _announce_token)
	data.merge({"second": second, "more": more}, true)
	if second.is_empty() or String(second.get("thread", "")) == id or String(second.get("thread", "")) != String(second.get("id", "")):
		return _fail("a second /report did not start its own report", data)
	if more.is_empty() or String(more.get("thread", "")) != String(second.get("id", "")):
		return _fail("/reportcontinue did not join the latest report's thread", data)
	var handled := await _admin("report_handled", {"id": id, "reason": "tester check"})
	var again := await _admin("reports_list")
	var marked := false
	for r: Variant in again.get("rows", []):
		if r is Dictionary and String(r.get("id", "")) == id:
			marked = bool(r.get("handled", false))
	data.merge({"handled": handled, "marked": marked}, true)
	if not bool(handled.get("ok", false)):
		return _fail("report_handled refused: %s" % handled.get("text", "no answer"), data)
	if not marked:
		return _fail("reports_list does not show #%s as handled" % id, data)
	return _pass("report #%s listed with position %s, then marked handled" % [id, str(row["position"])], data)


## The reports_list row whose text contains `part` ({} after 15 s).
func _report_row(part: String) -> Dictionary:
	var found := {}
	for i in 8:
		var list := await _admin("reports_list")
		for r: Variant in list.get("rows", []):
			if r is Dictionary and String(r.get("text", "")).contains(part):
				found = r
				break
		if not found.is_empty():
			break
		await _wait_seconds(1.5)
	return found


## J10: a pop up is also a line in this player's chat: marked as a notice, written once for the same one within a few
## moments (later repeats fold into the line with a count: parts/selftest_chatnotes.gd).
func _check_alert_chat_line() -> Dictionary:
	var notes: Object = Engine.get_meta(&"hood_rp_alerts") if Engine.has_meta(&"hood_rp_alerts") else null
	var chat: Variant = UIManager.get(&"_chat")
	if notes == null or chat == null:
		return _skip("no alerts part or no chat HUD here")
	var line := "chat copy check " + (_announce_token if _announce_token != "" else str(Time.get_ticks_msec()))
	var first: bool = bool(notes.call(&"chat_line", line, 2))
	var again: bool = bool(notes.call(&"chat_line", line, 2))
	var count := 0
	for t: String in chat.get(&"_line_texts"):
		if t.contains(line):
			count += 1
	var data := {"first": first, "again": again, "count": count}
	if not first or count < 1:
		return _fail("the notice never reached the chat history", data)
	if again or count != 1:
		return _fail("the same notice was written twice (%d lines)" % count, data)
	if not (chat as Object).call(&"has_text", "[Notice] " + line):
		return _fail("the chat line is not marked as a notice", data)
	return _pass("one marked notice line, the repeat skipped", data)


## run_tester.py writes admin_tester_bring.json {"action": "bring", "target": us, "at": [x, y, z]}: our body must
## end up within 1 m (flat distance) of that point.
func _check_admin_teleport() -> Dictionary:
	if _announce_token == "":
		return _skip("needs run_tester.py (no token)")
	var body := UIManager.local_player as Node3D
	if body == null:
		return _fail("no local player body")
	var from := body.global_position
	var to := from + Vector3(3.0, 0.3, 2.0)
	_step("bring", "%.2f %.2f %.2f" % [to.x, to.y, to.z])
	var t0 := _elapsed()
	var near := await _wait_for(func() -> bool: return _flat_distance_to(to) < 1.0, 90.0)
	var now := (UIManager.local_player as Node3D).global_position if UIManager.local_player != null else Vector3.ZERO
	var data := {"from": str(from), "to": str(to), "now": str(now), "seconds": snappedf(_elapsed() - t0, 0.1)}
	if not near:
		return _fail("not within 1 m of %s after the bring file (now at %s)" % [str(to), str(now)], data)
	return _pass("moved from %s to %s (%.1f s including the file pickup)" % [str(from), str(now), _elapsed() - t0], data)


## run_tester.py writes an announce file (role mod): .done, and its alert reaches us. Then a ban file with role mod:
## .failed (run_tester.py checks the renames and the admin_action / admin_command rows). Last, the tester's staff
## entry is removed and admin_me says no role again.
func _check_admin_file_route() -> Dictionary:
	if _announce_token == "":
		return _skip("needs run_tester.py (no token)")
	var alerts_from := _alerts.size()
	_step("file_announce")
	var seen := await _wait_for(func() -> bool: return _alert_since(alerts_from, "admin.announce", _announce_token) != {}, 90.0)
	var alert := _alert_since(alerts_from, "admin.announce", _announce_token)
	_step("file_ban")
	var me_from := _admin_me.size()
	_step("unstaff")
	var dropped := await _wait_for(func() -> bool: return _admin_me.size() > me_from and _latest_role(me_from) == "", 60.0)
	var data := {"announce_alert": alert, "staff_removed": dropped}
	if not seen:
		return _fail("the announcement from the file never arrived", data)
	if not dropped:
		return _fail("admin_me did not drop the role after the staff entry was removed", data)
	return _pass("file announce arrived: %s; staff entry removed again" % String(alert.get("text", "")), data)


## Staff licences (admin_actions licence_give / licence_take): run_tester.py writes a licence_give file with role mod
## (must fail: admin and owner only), then one with role admin for TEST_LICENCE (Maintenance Trainee), so the
## Maintenance duty check after this one runs for real. careers_state must then show it held.
const TEST_LICENCE := "scrap_1"


func _check_admin_licence() -> Dictionary:
	if _announce_token == "":
		return _skip("needs run_tester.py (no token)")
	if not net.feature_on("careers"):
		return _skip("careers is off on the server")
	if await _licence_held() == 1:
		_step("licence_take", TEST_LICENCE)
		if not await _wait_for(func() -> bool: return _held_now() == 0, 90.0):
			return _fail("held %s from an earlier run and the take file did not remove it" % TEST_LICENCE)
	_step("licence_give_mod", TEST_LICENCE)
	_step("licence_give", TEST_LICENCE)
	if not await _wait_for(func() -> bool: return _held_now() == 1, 120.0):
		return _fail("careers_state never showed %s held after the admin licence_give file" % TEST_LICENCE,
			{"last": _careers.back() if not _careers.is_empty() else {}})
	return _pass("%s given by an admin command file and shown held in Careers" % TEST_LICENCE)


func _check_admin_licence_take() -> Dictionary:
	if _announce_token == "":
		return _skip("needs run_tester.py (no token)")
	if not net.feature_on("careers"):
		return _skip("careers is off on the server")
	_step("licence_take", TEST_LICENCE)
	if not await _wait_for(func() -> bool: return _held_now() == 0, 90.0):
		return _fail("careers_state still shows %s held after the licence_take file" % TEST_LICENCE)
	return _pass("%s taken away again by an admin command file" % TEST_LICENCE)


## Asks careers_get: 1 held, 0 not, -1 no answer.
func _licence_held() -> int:
	var from := _careers.size()
	net.request("careers_get", {})
	if not await _wait_for(func() -> bool: return _careers.size() > from, 10.0):
		return -1
	return _held_now()


## From the newest careers_state: 1 when TEST_LICENCE is owned, 0 when not, -1 when there is none.
func _held_now() -> int:
	if _careers.is_empty():
		return -1
	for l: Variant in (_careers.back() as Dictionary).get("licences", []):
		if l is Dictionary and String(l.get("id", "")) == TEST_LICENCE:
			return 1 if String(l.get("state", "")) in ["owned", "suspended", "revoked"] else 0
	return 0


# ------------------------------------------------------------------ voice, radio and calls (other pieces)

## The forwarder for a check that lives in another piece, or "".
func _forwarder(check: String) -> String:
	for prefix: String in FORWARDED:
		if check.begins_with(prefix):
			return String(FORWARDED[prefix])
	return ""


## parts/selftest_voice.gd. The server needs rp_admin/voice_test.json for our account (run_tester.py writes it).
func _voice_check(check: String) -> Dictionary:
	return await _piece_check("selftest_voice", check)


## parts/selftest_radio.gd.
func _radio_check(check: String) -> Dictionary:
	return await _piece_check("selftest_radio", check)


## parts/selftest_calls.gd.
func _calls_check(check: String) -> Dictionary:
	return await _piece_check("selftest_calls", check)


## parts/selftest_plates.gd.
func _plates_check(check: String) -> Dictionary:
	return await _piece_check("selftest_plates", check)


## parts/selftest_car_tunes.gd (the stock cut, Brakes and Tyres).
func _cartune_check(check: String) -> Dictionary:
	return await _piece_check("selftest_car_tunes", check)


## parts/selftest_car_garage.gd (J44: player mechanics, the shelf, self service prices).
func _garage_check(check: String) -> Dictionary:
	return await _piece_check("selftest_car_garage", check)


## parts/selftest_trash.gd.
func _trash_check(check: String) -> Dictionary:
	return await _piece_check("selftest_trash", check)


## parts/selftest_taxi.gd (prefix cabbie_: a taxi_ prefix was taken by an older check of this file).
func _taxi_check(check: String) -> Dictionary:
	return await _piece_check("selftest_taxi", check)


## parts/selftest_printers.gd (the slow printer tick).
func _printers_check(check: String) -> Dictionary:
	return await _piece_check("selftest_printers", check)


## parts/selftest_kastel.gd.
func _kastelnet_check(check: String) -> Dictionary:
	return await _piece_check("selftest_kastel", check)


## parts/selftest_underground.gd (the casino downstairs).
func _underground_check(check: String) -> Dictionary:
	return await _piece_check("selftest_underground", check)


## parts/selftest_darkweb.gd. The server needs rp_admin/darkweb_test.json for our account (run_tester.py writes it).
func _darkweb_check(check: String) -> Dictionary:
	return await _piece_check("selftest_darkweb", check)


## parts/selftest_jobcore.gd.
func _jobcore_check(check: String) -> Dictionary:
	return await _piece_check("selftest_jobcore", check)


## parts/selftest_economy.gd.
func _economy_check(check: String) -> Dictionary:
	return await _piece_check("selftest_economy", check)


## parts/selftest_power.gd.
func _power_check(check: String) -> Dictionary:
	return await _piece_check("selftest_power", check)


## parts/selftest_leasedeals.gd (J31: leases of 3 and 7 days for less).
func _leasedeals_check(check: String) -> Dictionary:
	return await _piece_check("selftest_leasedeals", check)


## parts/selftest_leasesetups.gd (J71 lease setups, J28 rigs back to the vault at 80/20).
func _leasesetups_check(check: String) -> Dictionary:
	return await _piece_check("selftest_leasesetups", check)


## parts/selftest_cases.gd.
func _cases_check(check: String) -> Dictionary:
	return await _piece_check("selftest_cases", check)


## parts/selftest_police.gd. It needs our run_tester.py step line (the bring to the bank): handed over first.
func _police_check(check: String) -> Dictionary:
	var node: Object = _view("selftest_police")
	if node != null:
		node.set(&"step_fn", _step)
		node.set(&"has_token", _announce_token != "")
	return await _piece_check("selftest_police", check)


## parts/selftest_atm.gd (G12, the ATMs on the vault). atm_withdraw needs our run_tester.py step line (the bring
## to an ATM): handed over first, as for the police checks.
func _atm_check(check: String) -> Dictionary:
	var node: Object = _view("selftest_atm")
	if node != null:
		node.set(&"step_fn", _step)
		node.set(&"has_token", _announce_token != "")
	return await _piece_check("selftest_atm", check)


## parts/selftest_bankers.gd (I3, the bankers' talk). banker_show_vault needs our run_tester.py step line (the bring
## to a cashier): handed over first, as for the police checks.
func _bankers_check(check: String) -> Dictionary:
	var node: Object = _view("selftest_bankers")
	if node != null:
		node.set(&"step_fn", _step)
		node.set(&"has_token", _announce_token != "")
	return await _piece_check("selftest_bankers", check)


## parts/selftest_surrender.gd.
func _surrender_check(check: String) -> Dictionary:
	return await _piece_check("selftest_surrender", check)


## parts/selftest_kidnap.gd.
func _kidnap_check(check: String) -> Dictionary:
	return await _piece_check("selftest_kidnap", check)


## parts/selftest_services.gd (the Services app and calls for service).
func _services_check(check: String) -> Dictionary:
	return await _piece_check("selftest_services", check)


## parts/selftest_bodybags.gd (body bags, docs/body_bags.md).
func _bodybag_check(check: String) -> Dictionary:
	return await _piece_check("selftest_bodybags", check)


## parts/selftest_parking.gd (the public parking pin, its attendant and the car list).
func _parking_check(check: String) -> Dictionary:
	return await _piece_check("selftest_parking", check)


## parts/selftest_stocks.gd (Stocks and Shares at the bank clerk).
func _stocks_check(check: String) -> Dictionary:
	return await _piece_check("selftest_stocks", check)


## parts/selftest_crypto.gd (crypto miners and coins at the Lucky 14 cashier).
func _crypto_check(check: String) -> Dictionary:
	return await _piece_check("selftest_crypto", check)


## parts/selftest_talkmenu.gd (the talk window's reply list).
func _talkmenu_check(check: String) -> Dictionary:
	return await _piece_check("selftest_talkmenu", check)


## parts/selftest_wallets.gd (J87, crypto wallets).
func _wallets_check(check: String) -> Dictionary:
	return await _piece_check("selftest_wallets", check)


## parts/selftest_kastelapp.gd (the KASTEL Network app downstairs and the crypto exchange).
func _kastelapp_check(check: String) -> Dictionary:
	return await _piece_check("selftest_kastelapp", check)


## parts/selftest_kit.gd (civilian and kitted modes: stowed gear, WANTED, the kit timers).
func _kit_check(check: String) -> Dictionary:
	return await _piece_check("selftest_kit", check)


## parts/selftest_heistdoors.gd (heist sites HOOD RP does not use: their doors are plain locked doors).
func _heistdoors_check(check: String) -> Dictionary:
	return await _piece_check("selftest_heistdoors", check)


## parts/selftest_npcexits.gd (J83: NPCs come in and leave by two road ends at the map's edge).
func _npcexits_check(check: String) -> Dictionary:
	return await _piece_check("selftest_npcexits", check)


## parts/selftest_questlines.gd (the KASTEL questlines and the Guide).
func _questlines_check(check: String) -> Dictionary:
	return await _piece_check("selftest_questlines", check)


## parts/selftest_kastelguide.gd (the Kastel guide and starter quest).
func _guide_check(check: String) -> Dictionary:
	return await _piece_check("selftest_kastelguide", check)


## parts/selftest_numbers.gd (J89: the line graphs and the numbers the server keeps for them).
func _numbers_check(check: String) -> Dictionary:
	return await _piece_check("selftest_numbers", check)


## parts/selftest_textboxes.gd (J86: no engine right click menu on text boxes).
func _textbox_check(check: String) -> Dictionary:
	return await _piece_check("selftest_textboxes", check)


## parts/selftest_idcard.gd (J2b, the licence card of views/id_card.gd).
func _idcard_check(check: String) -> Dictionary:
	return await _piece_check("selftest_idcard", check)


## parts/selftest_contraband.gd (printers and miners as Black Market contraband, police seizures).
func _contraband_check(check: String) -> Dictionary:
	return await _piece_check("selftest_contraband", check)


## parts/selftest_phone_economy.gd (J55: Economy and the two markets on the phone kit).
func _phone_economy_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phone_economy", check)


## parts/selftest_insurance.gd (J51: the insurer's rules and its screens in Economy).
func _insurance_check(check: String) -> Dictionary:
	return await _piece_check("selftest_insurance", check)


## parts/selftest_carfinance.gd (J53: the bank's rules, the dealer's FINANCE button and the screens in Economy).
func _carfinance_check(check: String) -> Dictionary:
	return await _piece_check("selftest_carfinance", check)


## parts/selftest_auctions.gd (J54: selling a car between players, and the auctions in Economy).
func _auctions_check(check: String) -> Dictionary:
	return await _piece_check("selftest_auctions", check)


## parts/selftest_city_shops.gd (F4: the stock rooms, the hardware store's shelves and the four added shops).
func _city_shops_check(check: String) -> Dictionary:
	return await _piece_check("selftest_city_shops", check)


## parts/selftest_bars.gd (F8.4: the three street bars, what is behind them, smashing one up and pouring).
func _bars_check(check: String) -> Dictionary:
	return await _piece_check("selftest_bars", check)


## parts/selftest_illjobs.gd (F9.1: illegal jobs, Lenny, the bar of a hand over and the Other work page).
func _illjobs_check(check: String) -> Dictionary:
	return await _piece_check("selftest_illjobs", check)


## parts/selftest_businesses.gd (C1: the money hole, the shops players own, contracts, and the screens in Economy).
func _businesses_check(check: String) -> Dictionary:
	return await _piece_check("selftest_businesses", check)


## parts/selftest_laundromat.gd (J37: the laundromat, dirty clothes, linen and its back room).
func _laundromat_check(check: String) -> Dictionary:
	return await _piece_check("selftest_laundromat", check)


## parts/selftest_networld.gd (the home network in the world: cables, prompts, the hub page).
func _networld_check(check: String) -> Dictionary:
	return await _piece_check("selftest_networld", check)


## parts/selftest_bcourier.gd (J21: couriers for shops; J26: the firms' headquarters).
func _bcourier_check(check: String) -> Dictionary:
	return await _piece_check("selftest_bcourier", check)


## parts/selftest_credit.gd (J52: the loan rules, the loan windows and the Loans screens in Economy).
func _credit_check(check: String) -> Dictionary:
	return await _piece_check("selftest_credit", check)


## parts/selftest_phonekit.gd (J55: the phone's strip, grid, bottom bar, quick search, Jobs and Skills).
func _phonekit_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phonekit", check)


## parts/selftest_pcshell.gd (HOOD 2000, the desktop behind pc_shell).
func _pcshell_check(check: String) -> Dictionary:
	return await _piece_check("selftest_pcshell", check)


## parts/selftest_computers.gd (J56: our in-world computers).
func _computers_check(check: String) -> Dictionary:
	return await _piece_check("selftest_computers", check)


## parts/selftest_trust.gd (J35: the black market dealer's trust and scratched serials).
func _trust_check(check: String) -> Dictionary:
	return await _piece_check("selftest_trust", check)


## parts/selftest_terminal.gd (J43, J48: KASTEL NodeOS and the USB wallets).
func _terminal_check(check: String) -> Dictionary:
	return await _piece_check("selftest_terminal", check)


## parts/selftest_callouts.gd (F9.3: Maintenance callouts at the power stations, power boxes and pylons).
func _callouts_check(check: String) -> Dictionary:
	return await _piece_check("selftest_callouts", check)
## parts/selftest_cleaner.gd (F9.2: the cleaner, the Body Bag Kit and its bar).
func _cleaner_check(check: String) -> Dictionary:
	return await _piece_check("selftest_cleaner", check)
## parts/selftest_citydate.gd (step 8: the city's own date from 1989).
func _citydate_check(check: String) -> Dictionary:
	return await _piece_check("selftest_citydate", check)


## parts/selftest_phonesettings.gd (F12.1: SETTINGS AND STATISTICS, hiding parts of the phone).
func _phonesettings_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phonesettings", check)
## parts/selftest_indicators.gd (F12.5: car indicators and hazard lights).
func _indicators_check(check: String) -> Dictionary:
	return await _piece_check("selftest_indicators", check)
## parts/selftest_lssmd.gd (F11.2: the LSSMD certificate and Computing Services).
func _lssmd_check(check: String) -> Dictionary:
	return await _piece_check("selftest_lssmd", check)


## parts/selftest_firsthours.gd (F12.3: the first hours, the quest list rows, the map marks, the service record).
func _firsthours_check(check: String) -> Dictionary:
	return await _piece_check("selftest_firsthours", check)


## parts/selftest_hearth.gd (J56: the home computer, Hearth 98).
func _hearth_check(check: String) -> Dictionary:
	return await _piece_check("selftest_hearth", check)


## parts/selftest_homenet.gd (the home network: modules/netmap.gd and its items).
func _homenet_check(check: String) -> Dictionary:
	return await _piece_check("selftest_homenet", check)


## parts/selftest_itemlooks.gd (F5.1, parts/item_looks.gd).
func _itemlooks_check(check: String) -> Dictionary:
	return await _piece_check("selftest_itemlooks", check)


## parts/selftest_femalefit.gd (women's clothes in a woman's cut, parts/female_fit.gd and female_fit.gd).
func _femalefit_check(check: String) -> Dictionary:
	return await _piece_check("selftest_femalefit", check)


## parts/selftest_ledgerline.gd (J56: the business computer, Ledgerline 2000).
func _ledgerline_check(check: String) -> Dictionary:
	return await _piece_check("selftest_ledgerline", check)


## parts/selftest_pccase.gd (F2.4, parts/pc_open.gd: a computer opened by hand).
func _pccase_check(check: String) -> Dictionary:
	return await _piece_check("selftest_pccase", check)


## parts/selftest_rigs.gd (F3.1, parts/rigs.gd: a rack rig opened by hand).
func _rackrig_check(check: String) -> Dictionary:
	return await _piece_check("selftest_rigs", check)


## parts/selftest_mapcomputers.gd (J56: the map's own computers go).
func _mapcomputers_check(check: String) -> Dictionary:
	return await _piece_check("selftest_mapcomputers", check)


## parts/selftest_soon.gd (J55: the Coming soon app).
func _soon_check(check: String) -> Dictionary:
	return await _piece_check("selftest_soon", check)


## parts/selftest_chatcmd.gd (J84: chat commands, /help and unknown ones).
func _chatcmd_check(check: String) -> Dictionary:
	return await _piece_check("selftest_chatcmd", check)


## parts/selftest_phone_darkweb.gd (J55: the Dark web and the KASTEL Network on the phone kit).
func _phonedarkweb_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phone_darkweb", check)


## parts/selftest_phone_services.gd (J55: the Services app and the taxi rows on the phone kit).
func _phone_services_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phone_services", check)


## parts/selftest_phone_places.gd (J55: the Vehicles and Leases apps, screen by screen).
func _places_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phone_places", check)


## parts/selftest_phone_police.gd (J55: the Police app's screens on the phone kit, and dispatch mode; officer mode).
func _phonepolice_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phone_police", check)


## parts/selftest_contactsapp.gd (J55: Contacts and Texts on the phone kit, the gang directory).
func _contactsapp_check(check: String) -> Dictionary:
	return await _piece_check("selftest_contactsapp", check)


## parts/selftest_medical.gd (J50: medical records, treatment and its bill, the EMS call history).
func _medical_check(check: String) -> Dictionary:
	return await _piece_check("selftest_medical", check)


## parts/selftest_gangdeals.gd (J34 pacts, J30 the temporary boss, J92 gang history).
func _gangdeals_check(check: String) -> Dictionary:
	return await _piece_check("selftest_gangdeals", check)


## parts/selftest_frontcards.gd (front cards, and the ARE YOU SURE? screen of the gang actions).
func _frontcards_check(check: String) -> Dictionary:
	return await _piece_check("selftest_frontcards", check)


## parts/selftest_territory.gd (J30 to J32 gang territory).
func _turf_check(check: String) -> Dictionary:
	return await _piece_check("selftest_territory", check)


## parts/selftest_plugs.gd (J35 gang plugs, J30 the biggest gang).
func _plug_check(check: String) -> Dictionary:
	return await _piece_check("selftest_plugs", check)


## parts/selftest_gangpeople.gd (F8.5 people a gang hires).
func _hired_check(check: String) -> Dictionary:
	return await _piece_check("selftest_gangpeople", check)


## parts/selftest_gangshares.gd (J32 investing in gangs).
func _gshare_check(check: String) -> Dictionary:
	return await _piece_check("selftest_gangshares", check)


## parts/selftest_gangheists.gd (J31: our own heists and gang headquarters).
func _gangheists_check(check: String) -> Dictionary:
	return await _piece_check("selftest_gangheists", check)


## parts/selftest_phones.gd (snapping a phone: the Contacts entry, the confirm tap, the server's wipe).
func _phonesnap_check(check: String) -> Dictionary:
	return await _piece_check("selftest_phones", check)


## parts/selftest_item_facts.gd (item facts in the tooltip and look prompt, green and red).
func _itemfacts_check(check: String) -> Dictionary:
	return await _piece_check("selftest_item_facts", check)


## parts/selftest_licences.gd (weapon and tool licences).
func _licences_check(check: String) -> Dictionary:
	return await _piece_check("selftest_licences", check)


## parts/selftest_skate.gd (the skateboard paywall, H5).
func _skate_check(check: String) -> Dictionary:
	return await _piece_check("selftest_skate", check)


## parts/selftest_clothing.gd (the clothing price rule, J12).
func _clothing_check(check: String) -> Dictionary:
	return await _piece_check("selftest_clothing", check)


## parts/selftest_investigations.gd (police case files, J39).
func _invest_check(check: String) -> Dictionary:
	return await _piece_check("selftest_investigations", check)


## parts/selftest_people.gd (Locals only, how people get hurt: step 4).
func _people_check(check: String) -> Dictionary:
	return await _piece_check("selftest_people", check)


## parts/selftest_harm.gd (crimes against players and clerks).
func _harm_check(check: String) -> Dictionary:
	return await _piece_check("selftest_harm", check)


## parts/selftest_witnesses.gd (NPC witnesses, J69).
func _witness_check(check: String) -> Dictionary:
	return await _piece_check("selftest_witnesses", check)


## parts/selftest_identities.gd (citizens with a name and a home, J70).
func _citizen_check(check: String) -> Dictionary:
	return await _piece_check("selftest_identities", check)


## parts/selftest_doorknocks.gd (knocking on doors, jobs of Locals).
func _doorknocks_check(check: String) -> Dictionary:
	return await _piece_check("selftest_doorknocks", check)


## parts/selftest_jobrows.gd (every job in the quest list, several at a time).
func _jobrows_check(check: String) -> Dictionary:
	return await _piece_check("selftest_jobrows", check)


## parts/selftest_harbourcalm.gd (J77: Harbour Boys leave people alone).
func _harbourcalm_check(check: String) -> Dictionary:
	return await _piece_check("selftest_harbourcalm", check)


## parts/selftest_patrols.gd (J77: Harbour Boys on patrol).
func _patrols_check(check: String) -> Dictionary:
	return await _piece_check("selftest_patrols", check)


## parts/selftest_invasion.gd (J41: the Harbour Boy Invasion).
func _invasion_check(check: String) -> Dictionary:
	return await _piece_check("selftest_invasion", check)


## parts/selftest_dealer_robbery.gd (robbing the black market gun dealer).
func _dealerrobbery_check(check: String) -> Dictionary:
	return await _piece_check("selftest_dealer_robbery", check)


## parts/selftest_casinotables.gd (J59: poker and 8-ball for money).
func _casinotables_check(check: String) -> Dictionary:
	return await _piece_check("selftest_casinotables", check)


## parts/selftest_roulette.gd (J59: the wheel at the Lucky 14).
func _roulette_check(check: String) -> Dictionary:
	return await _piece_check("selftest_roulette", check)


## parts/selftest_pawnbox.gd (the pawn box, J8).
func _pawnbox_check(check: String) -> Dictionary:
	return await _piece_check("selftest_pawnbox", check)


## parts/selftest_stolengoods.gd (J49, stolen goods at the pawn shop).
func _stolengoods_check(check: String) -> Dictionary:
	return await _piece_check("selftest_stolengoods", check)


## parts/selftest_newspaper.gd (The Brookhatten Herald, J57).
func _herald_check(check: String) -> Dictionary:
	return await _piece_check("selftest_newspaper", check)


## parts/selftest_tilt.gd (J80: built tilt, the build ghost tilted on its axes).
func _tilt_check(check: String) -> Dictionary:
	return await _piece_check("selftest_tilt", check)


## parts/selftest_lean.gd (J76: lean left and right, and enemies leaning out of cover).
func _lean_check(check: String) -> Dictionary:
	return await _piece_check("selftest_lean", check)


## parts/selftest_sirens.gd (J79: the police sirens, state only, nobody listens).
func _sirens_check(check: String) -> Dictionary:
	return await _piece_check("selftest_sirens", check)


## parts/selftest_storerob.gd (J68: the armed store robbery, its questions, stock and descriptions).
func _storerob_check(check: String) -> Dictionary:
	return await _piece_check("selftest_storerob", check)


## parts/selftest_atmcrack.gd (J66: ATMs cracked in stages).
func _atmcrack_check(check: String) -> Dictionary:
	return await _piece_check("selftest_atmcrack", check)


## parts/selftest_chopshop.gd (J47: stolen cars at the chop shop).
func _chopshop_check(check: String) -> Dictionary:
	return await _piece_check("selftest_chopshop", check)


## parts/selftest_car_gadgets.gd (remote locks and trackers on cars).
func _gadget_check(check: String) -> Dictionary:
	return await _piece_check("selftest_car_gadgets", check)


## parts/selftest_cartheft.gd (J97: the last known place, stolen cars and whose cars the map pins).
func _cartheft_check(check: String) -> Dictionary:
	return await _piece_check("selftest_cartheft", check)


## parts/selftest_chatnotes.gd (B1: every pop up is also a quiet line in this player's own chat).
func _chatnotes_check(check: String) -> Dictionary:
	return await _piece_check("selftest_chatnotes", check)


## parts/selftest_unseen.gd (J75: nobody and nothing appears or vanishes where a player can see it).
func _unseen_check(check: String) -> Dictionary:
	return await _piece_check("selftest_unseen", check)


## parts/selftest_serial_papers.gd (stolen reports and gun sales with the serial).
func _serialpapers_check(check: String) -> Dictionary:
	return await _piece_check("selftest_serial_papers", check)


## parts/selftest_crafting.gd (J67: the crafting pipeline).
func _crafting_check(check: String) -> Dictionary:
	return await _piece_check("selftest_crafting", check)


## parts/selftest_blueprints.gd (J91: blueprints and crafting at the game's benches).
func _blueprints_check(check: String) -> Dictionary:
	return await _piece_check("selftest_blueprints", check)


## parts/selftest_keys.gd (J81: the key redesign, mouse binds, game key moves, priority, hold or toggle, key guide).
func _keys_check(check: String) -> Dictionary:
	return await _piece_check("selftest_keys", check)


## parts/selftest_invcols.gd (the sixth inventory column, J82).
func _invcols_check(check: String) -> Dictionary:
	return await _piece_check("selftest_invcols", check)


func _menu_check(check: String) -> Dictionary:
	return await _piece_check("selftest_menu", check)


func _interact_check(check: String) -> Dictionary:
	return await _piece_check("selftest_interact", check)


## Runs `check` in the loaded piece `piece` (main.gd views), which returns our own result shape.
func _piece_check(piece: String, check: String) -> Dictionary:
	var node: Object = _view(piece)
	if node == null:
		return _fail("parts/%s.gd is not loaded (no %s piece in main.gd)" % [piece, piece])
	if not node.has_method(&"has_check") or not node.has_method(&"run_check"):
		return _fail("parts/%s.gd has no has_check or run_check" % piece)
	if not bool(node.call(&"has_check", check)):
		return _fail("parts/%s.gd has no check named %s" % [piece, check])
	var out: Variant = await node.call(&"run_check", check)
	if not out is Dictionary:
		return _fail("parts/%s.gd run_check(%s) returned no result" % [piece, check])
	return out


## parts/selftest_illegaltrades.gd (F9.1: the illegal Locksmith and Maintenance).
func _itrades_check(check: String) -> Dictionary:
	return await _piece_check("selftest_illegaltrades", check)


## One line run_tester.py acts on: "admin step <token> <step> [args]".
func _step(step: String, args: String = "") -> void:
	_note(("admin step %s %s %s" % [_announce_token, step, args]).strip_edges())


## Asks admin_me and waits for the answer ({} if none in 10 s).
func _ask_me() -> Dictionary:
	var from := _admin_me.size()
	net.request("admin", {"op": "me"})
	if not await _wait_for(func() -> bool: return _admin_me.size() > from, 10.0):
		return {}
	return _admin_me.back()


func _latest_role(from: int) -> String:
	return String((_admin_me.back() as Dictionary).get("role", "")) if _admin_me.size() > from else "?"


## Sends admin {op, ...} and waits for its admin_result ({} if none in 10 s).
func _admin(op: String, extra: Dictionary = {}) -> Dictionary:
	var from := _admin_results.size()
	var d := extra.duplicate()
	d["op"] = op
	net.request("admin", d)
	var found := {}
	var end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < end and not _finished:
		for i in range(from, _admin_results.size()):
			if String((_admin_results[i] as Dictionary).get("op", "")) == op:
				found = _admin_results[i]
		if not found.is_empty():
			break
		await get_tree().create_timer(0.2, true, false, true).timeout
	await _wait_seconds(0.25)   # stays under the server's 5 requests a second
	return found


func _toast_since(from: int, part: String) -> bool:
	for i in range(from, _toasts.size()):
		if String((_toasts[i] as Dictionary).get("text", "")).contains(part):
			return true
	return false


## Distance on the ground (x, z) from our body to `to`; INF without a body.
func _flat_distance_to(to: Vector3) -> float:
	var b := UIManager.local_player as Node3D
	if b == null or not is_instance_valid(b):
		return INF
	return Vector2(b.global_position.x - to.x, b.global_position.z - to.z).length()


func _alert_since(from: int, id: String, token: String) -> Dictionary:
	for i in range(from, _alerts.size()):
		var a: Dictionary = _alerts[i]
		if String(a.get("id", "")) == id and String(a.get("text", "")).contains(token):
			return a
	return {}


func _button_texts(root: Variant) -> Array:
	var out: Array = []
	if not root is Node or not is_instance_valid(root):
		return out
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.is_queued_for_deletion():
			continue
		if n is Button:
			out.append(String((n as Button).text))
		stack.append_array(n.get_children())
	return out


# ------------------------------------------------------------------ helpers

func _drop_logger() -> void:
	if _catcher != null and _logger_on:
		_logger_on = false
		OS.remove_logger(_catcher)


## The app id an icon of the phone grid opens. The game names icons App_<id>, but a rebuilt grid's new icons can get
## other names (the old ones are still in the tree, queued for deletion), so the id bound to its pressed signal
## (PhoneWindow._make_app_icon: _on_app_pressed.bind(id)) is read first.
func _icon_id(icon: Node) -> String:
	if icon is BaseButton:
		for conn: Dictionary in (icon as BaseButton).pressed.get_connections():
			var cb: Callable = conn["callable"]
			var bound := cb.get_bound_arguments()
			if cb.get_method() == &"_on_app_pressed" and bound.size() == 1:
				return String(bound[0])
	return String(icon.name).trim_prefix("App_")


func _icon_of(phone: Object, id: String) -> Node:
	var grid: Node = phone.get(&"_apps_box")
	if grid == null:
		return null
	for icon: Node in grid.get_children():
		if not icon.is_queued_for_deletion() and _icon_id(icon) == id:
			return icon
	return null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}


func _result(check: String, status: String, detail: String, data: Variant, seconds: float, errors: Array) -> Dictionary:
	return {"name": check, "status": status, "detail": detail, "data": data, "seconds": snappedf(seconds, 0.1),
		"errors": errors}


func _has_script_error(errors: Array) -> bool:
	for e: Dictionary in errors:
		if String(e.get("type", "")) == "script":
			return true
	return false


func _wait_for(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(cond.call()):
		if Time.get_ticks_msec() > end or _finished:
			return false
		await get_tree().create_timer(0.25, true, false, true).timeout
	return true


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _elapsed() -> float:
	return (Time.get_ticks_msec() - _started_msec) / 1000.0


func _account() -> String:
	return String(GameConfig.account_id) if GameConfig != null else "?"


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _layout() -> Object:
	return Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null


func _view(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get(piece) if views is Dictionary else null


func _event(what: String) -> void:
	_events.append({"t": snappedf(_elapsed(), 0.1), "what": what})


func _note(text: String) -> void:
	hood.log_info("selftest: " + text, MOD)
	print("[hood_rp selftest] ", text)


## Only user:// paths: a bare name goes under DEFAULT_DIR.
func _clean_report_path(value: String) -> String:
	value = value.strip_edges()
	if value == "":
		return DEFAULT_DIR.path_join("report")
	if value.begins_with("user://") and not value.contains(".."):
		return value.get_basename() if value.get_extension() in ["json", "txt"] else value
	return DEFAULT_DIR.path_join(value.get_file().get_basename())


func _write_report() -> void:
	var passed := 0
	var failed := 0
	var skipped := 0
	for r: Dictionary in _results:
		match String(r["status"]):
			"pass": passed += 1
			"fail": failed += 1
			_: skipped += 1
	var report := {
		"tool": "hood_rp selftest",
		"mod_version": net.version,
		"game_version": ProjectSettings.get_setting("application/config/version", "?"),
		"account": _account(),
		"mode": _mode,
		"finished_unix": int(Time.get_unix_time_from_system()),
		"seconds": snappedf(_elapsed(), 0.1),
		"summary": {"passed": passed, "failed": failed, "skipped": skipped, "total": _results.size()},
		"checks": _results,
		"events": _events,
		"errors_outside_checks": _catcher.take_rest(),
	}
	DirAccess.make_dir_recursive_absolute(_report_base.get_base_dir())
	var f := FileAccess.open(_report_base + ".json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	var lines := PackedStringArray()
	lines.append("HOOD RP selftest: %d passed, %d failed, %d skipped (%.0f s), account %s" % [passed, failed, skipped,
		_elapsed(), _account()])
	lines.append("")
	for r: Dictionary in _results:
		lines.append("%-5s %-20s %s" % [String(r["status"]).to_upper(), r["name"], r["detail"]])
		for e: Dictionary in r["errors"]:
			lines.append("        %s: %s (%s)" % [e["type"], e["text"], e["where"]])
	var t := FileAccess.open(_report_base + ".txt", FileAccess.WRITE)
	if t != null:
		t.store_string("\n".join(lines) + "\n")
		t.close()


## Stands between parts/dedicated_marker.gd's AdminStub and its part during the announce check.
class AnnounceRecorder extends RefCounted:
	var real: Object
	var texts: Array = []

	func _announce(text: String) -> void:
		texts.append(text)
		if real != null and is_instance_valid(real):
			real.call(&"_announce", text)

	func has(token: String) -> bool:
		return texts.any(func(t) -> bool: return String(t).contains(token))


## Collects engine errors and warnings (every thread) with the check that was running.
class Catcher extends Logger:
	const MAX := 400
	const TYPES := ["error", "warning", "script", "shader"]
	var tag := "start"
	var _mutex := Mutex.new()
	var _rows: Array = []
	var _total := 0

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		_total += 1
		if _rows.size() < MAX:
			_rows.append({"n": _total, "check": tag, "type": TYPES[error_type] if error_type < TYPES.size() else "error",
				"text": rationale if rationale != "" else code, "where": "%s:%d %s" % [file, line, function]})
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func count() -> int:
		_mutex.lock()
		var n := _total
		_mutex.unlock()
		return n

	func since(n: int) -> Array:
		_mutex.lock()
		var out := _rows.filter(func(r: Dictionary) -> bool: return int(r["n"]) > n)
		_mutex.unlock()
		return out

	func take(check: String) -> Array:
		_mutex.lock()
		var out := _rows.filter(func(r: Dictionary) -> bool: return r["check"] == check)
		_mutex.unlock()
		return out

	func take_rest() -> Array:
		_mutex.lock()
		var out := _rows.filter(func(r: Dictionary) -> bool: return not CHECKS.has(String(r["check"])) and not OFFICER_CHECKS.has(String(r["check"])))
		_mutex.unlock()
		return out


## parts/selftest_reps.gd (F10.1, F10.2: Gaul Suedman's errands, the Harbour Boys Rep and the moves of the KASTEL stocks).
func _reps_check(check: String) -> Dictionary:
	return await _piece_check("selftest_reps", check)


## parts/selftest_othermods.gd (F12.6: other people's mods beside ours, parts/mods_beside.gd).
func _othermods_check(check: String) -> Dictionary:
	return await _piece_check("selftest_othermods", check)
## parts/selftest_houselist.gd (step 6: the house list and boxes filled back from the vault).
func _houselist_check(check: String) -> Dictionary:
	return await _piece_check("selftest_houselist", check)
## parts/selftest_growing.gd (F12.2: growing coca, its items, its bar and its look).
func _growing_check(check: String) -> Dictionary:
	return await _piece_check("selftest_growing", check)
## parts/selftest_bribes.gd (F10.5: offering cash to an officer on duty, views/police_bribes.gd).
func _bribe_check(check: String) -> Dictionary:
	return await _piece_check("selftest_bribes", check)
## parts/selftest_photocam.gd (photo cameras: the viewfinder, the body that holds one, Camera Link, photo files, letters, pages).
func _photocam_check(check: String) -> Dictionary:
	return await _piece_check("selftest_photocam", check)


## parts/selftest_housekeys.gd (M9: house keys, the Keys screen of the Leases app, the cutting bar).
func _housekeys_check(check: String) -> Dictionary:
	return await _piece_check("selftest_housekeys", check)
## parts/selftest_hphoto.gd (row 6: the Herald's city photos, parts/herald_camera.gd).
func _hphoto_check(check: String) -> Dictionary:
	return await _piece_check("selftest_hphoto", check)
## parts/selftest_smallads.gd (row 8: the Herald's Small Ads, views/herald_smallads.gd, views/herald_key.gd).
func _smallads_check(check: String) -> Dictionary:
	return await _piece_check("selftest_smallads", check)


## parts/selftest_newplayer.gd (the first windows somebody new sees, and the game's cheats asked for by a player).
func _newplayer_check(check: String) -> Dictionary:
	return await _piece_check("selftest_newplayer", check)


## parts/selftest_spawnback.gd (coming back to the server: modules/spawn_choice.gd and views/spawn_choice.gd).
func _spawnback_check(check: String) -> Dictionary:
	return await _piece_check("selftest_spawnback", check)


## parts/selftest_line.gd (the line box, waves 7 and 8 of the network plan, parts/line_box.gd and views/line_box.gd).
func _line_check(check: String) -> Dictionary:
	return await _piece_check("selftest_line", check)


## parts/selftest_heraldarchive.gd (row 10: the Herald's memory, archive, corrections and copies).
func _harch_check(check: String) -> Dictionary:
	return await _piece_check("selftest_heraldarchive", check)
