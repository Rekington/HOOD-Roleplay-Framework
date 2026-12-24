extends RefCounted
## HOOD 2000: the fourth lot of icons: the Wallet, the Link, mail, the printer and what is in the case (docs/hood_2000_style.md 7.6). Painted by
## computer/glyphs.gd, which explains the art. MIT License, Copyright (c) 2026 Rekington.

const ICONS := {
	"wallet": {"kind": "program", "sizes": "S", "art32": "m 9 3 13 8 e e E;11 5 9 1 E;m 3 7 24 5 s s U;m 3 10 26 18 u s U;4 13 23 1 U;4 25 23 1 U;m 19 16 10 7 y y D;c 23 19 1 U"},
	"link": {"kind": "tray", "sizes": "S", "art32": "c 16 16 11 R;c 16 16 10 r;11 9 6 4 w", "art16": "c 8 8 5 R;c 8 8 4 r;6 5 2 2 w"},
	"mail": {"kind": "program", "sizes": "S", "art32": "m 2 7 28 20 c w g;l 3 8 16 19 G;l 16 19 28 8 G;l 3 9 16 20 g;l 16 20 28 9 g;l 4 25 12 16 g;l 27 25 19 16 g;m 22 9 6 6 b a n"},
	"mail_new": {"kind": "program", "sizes": "S", "art32": "m 2 7 28 20 c w g;l 3 8 16 19 G;l 16 19 28 8 G;l 4 25 12 16 g;l 27 25 19 16 g;c 25 8 5 R;c 25 8 4 r;24 5 2 4 w;24 10 2 2 w"},
	"net_printer": {"kind": "system", "sizes": "S", "art32": "m 8 2 16 12 w w g;10 5 11 1 g;10 8 8 1 g;m 2 12 28 12 h w g;5 15 4 2 e;5 19 22 2 G;m 6 20 20 9 w w g;9 23 13 1 g;9 26 9 1 g"},
	"camera": {"kind": "program", "sizes": "S", "art32": "m 3 9 26 17 G g k;m 6 5 9 5 g h k;m 20 5 7 5 w w g;4 13 24 1 g;c 16 18 7 k;c 16 18 6 g;c 16 18 4 n;c 16 18 2 b;14 16 2 2 w;5 11 3 1 r"},
	"printers": {"kind": "program", "sizes": "S", "art32": "m 8 2 16 12 w w g;10 5 11 1 g;10 8 8 1 g;m 2 12 28 12 h w g;5 15 4 2 e;5 19 22 2 G;m 6 20 20 9 w w g;9 23 13 1 g;9 26 9 1 g"},
	"cp_hardware": {"kind": "system", "sizes": "S", "art32": "m 3 2 15 28 c h g;5 5 11 4 g;6 6 9 1 k;5 11 11 3 g;14 12 1 1 w;6 25 2 2 e;m 12 16 18 10 e E n;15 18 4 4 k;22 18 4 4 k;14 26 13 2 y"},
	"hw_ram": {"kind": "system", "sizes": "S", "art32": "m 1 10 30 11 e E n;4 12 4 6 k;10 12 4 6 k;18 12 4 6 k;24 12 4 6 k;3 21 11 3 y;17 21 12 3 y"},
	"hw_drive": {"kind": "system", "sizes": "S", "art32": "m 4 2 24 28 c h g;c 16 12 9 w;c 16 12 8 h;c 16 12 2 g;l 24 24 17 14 k;7 25 9 2 g;24 26 2 2 e"},
	"hw_card": {"kind": "system", "sizes": "S", "art32": "m 2 7 24 15 e E n;6 10 7 7 k;16 10 4 3 w;16 15 6 2 y;5 22 14 3 y;m 26 4 3 23 c h g"},
	"servers": {"kind": "program", "sizes": "S", "art32": "m 7 1 18 27 c h g;9 4 14 4 k;10 5 9 2 h;20 5 2 2 e;9 10 14 4 k;10 11 9 2 h;20 11 2 2 e;9 16 14 4 k;10 17 9 2 h;20 17 2 2 y;9 23 14 1 g;9 25 14 1 g;15 28 2 2 g;2 30 28 1 k"},
	"sheet": {"kind": "system", "sizes": "S", "art32": "m 6 2 20 27 w w g;9 6 14 1 g;9 9 14 1 g;9 12 11 1 g;9 15 14 1 g;9 18 8 1 g"},
}
