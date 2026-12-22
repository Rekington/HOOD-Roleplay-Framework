extends RefCounted
## HOOD 2000: the first icons drawn for the new look, for a look at the style before the rest (docs/hood_2000_style.md
## 7.6). Painted by computer/glyphs.gd, which explains the art. MIT License, Copyright (c) 2026 Rekington.

const ICONS := {
	"my_computer": {"kind": "system", "sizes": "S", "art32": "m 2 4 19 16 c h g;5 7 13 10 G;6 8 12 9 n;6 8 11 8 B;6 8 5 2 b;6 10 2 2 b;15 18 3 1 E;9 20 5 2 g;m 6 22 11 3 c h g;m 22 3 8 25 c h g;21 4 1 16 G;24 6 4 1 w;24 7 4 2 g;24 11 4 1 w;24 12 4 1 g;24 23 2 2 E;24 23 1 1 e;24 16 4 1 g;24 18 4 1 g;2 27 16 2 h;2 27 16 1 c;2 28 16 1 g"},
	"my_documents": {"kind": "system", "sizes": "S", "art32": "m 3 7 11 5 f F D;m 8 3 17 14 w c h;10 6 11 1 g;10 8 13 1 g;10 10 9 1 g;p c 19 3 25 3 25 9;l 19 3 24 8 G;m 2 12 28 16 f F D;2 12 28 1 G;3 13 26 1 f"},
	"network": {"kind": "system", "sizes": "S", "art32": "c 16 10 8 B;c 13 7 4 b;l 8 10 24 10 n;l 16 2 16 18 n;l 12 4 12 16 n;l 20 4 20 16 n;o 16 10 8 n;m 2 12 13 10 c h g;4 14 9 6 n;4 14 8 5 B;4 14 3 1 b;6 22 5 1 g;m 4 23 9 2 c h g;m 17 16 13 10 c h g;19 18 9 6 n;19 18 8 5 B;19 18 3 1 b;21 26 5 1 g;m 19 27 9 2 c h g;15 12 1 10 G;16 16 1 10 G;l 8 25 8 28 G;l 8 28 18 28 G"},
	"recycle_empty": {"kind": "system", "sizes": "S", "art32": "p g 6 7 26 7 23 29 9 29;p h 8 8 22 8 20 28 11 28;l 11 10 13 27 g;l 16 10 16 27 g;l 21 10 19 27 g;l 8 14 23 14 g;l 9 19 22 19 g;l 9 24 22 24 g;l 8 9 10 27 w;p G 7 5 25 5 25 8 7 8;m 5 3 22 3 w h g;m 5 6 22 2 w h g;7 4 18 2 G"},
	"recycle_full": {"kind": "system", "sizes": "S", "art32": "p w 8 6 12 2 17 3 21 2 25 7;p c 11 6 15 3 18 6;l 14 3 16 6 g;l 21 3 19 6 g;p g 6 7 26 7 23 29 9 29;p h 8 8 22 8 20 28 11 28;l 11 10 13 27 g;l 16 10 16 27 g;l 21 10 19 27 g;l 8 14 23 14 g;l 9 19 22 19 g;l 9 24 22 24 g;l 8 9 10 27 w;m 5 6 22 2 w h g"},
	"browser": {"kind": "system", "sizes": "S", "art32": "c 16 14 11 B;c 12 10 6 b;c 11 9 2 a;p e 14 5 20 4 22 8 18 11 15 9;p e 20 13 26 12 25 18 21 20;p e 8 14 13 15 14 20 10 20;o 16 14 11 n;p c 2 18 6 18 9 22 15 25 21 25 21 22 29 26 21 29 21 28 13 28 6 24;l 6 25 13 28 F;l 13 28 21 28 F"},
	"folder": {"kind": "system", "sizes": "S", "art32": "m 3 6 12 6 f F D;m 2 9 28 19 f F D;2 12 28 1 D;3 13 26 1 f;5 8 8 1 f"},
	"folder_open": {"kind": "system", "sizes": "S", "art32": "m 3 5 12 6 f F D;m 2 8 24 20 f F D;p G 7 13 30 13 26 28 2 28;p F 8 14 29 14 25 27 3 27;l 8 14 28 14 f;l 4 26 8 14 f;l 3 27 25 27 D"},
	"doc_text": {"kind": "system", "sizes": "S", "art32": "m 6 2 20 27 w w h;20 2 6 6 z;p h 20 2 26 8 20 8;l 20 2 25 7 G;l 20 3 20 7 G;l 20 8 25 8 g;9 7 8 1 g;9 10 14 1 g;9 13 13 1 g;9 16 14 1 g;9 19 11 1 g;9 22 14 1 g;9 25 8 1 g"},
	"doc_generic": {"kind": "system", "sizes": "S", "badge": "question", "art32": "m 6 2 20 27 w w h;20 2 6 6 z;p h 20 2 26 8 20 8;l 20 2 25 7 G;l 20 3 20 7 G;l 20 8 25 8 g"},
	"program_file": {"kind": "system", "sizes": "S", "art32": "m 3 5 26 22 w h g;4 6 24 5 n;4 6 24 1 B;23 7 3 3 h;6 13 20 11 w;6 13 20 1 g;6 13 1 11 g;8 16 12 1 B;8 18 15 1 g;8 20 9 1 g"},
	"calculator": {"kind": "program", "sizes": "S", "art32": "m 6 2 20 27 w h g;8 5 16 6 E;9 6 15 5 e;19 7 1 3 E;21 7 2 3 E;m 8 13 4 3 w c g;m 13 13 4 3 w c g;m 18 13 6 3 o r R;m 8 17 4 3 w c g;m 13 17 4 3 w c g;m 18 17 6 3 b B n;m 8 21 4 3 w c g;m 13 21 4 3 w c g;m 18 21 6 3 b B n;m 8 25 9 3 w c g;m 18 25 6 3 b B n"},
	"word": {"kind": "program", "sizes": "S", "art32": "m 4 3 20 26 w c h;7 6 3 12 B;14 6 3 12 B;7 11 10 3 B;7 6 1 12 b;14 6 1 12 b;9 7 1 4 n;16 7 1 11 n;7 21 11 1 g;7 24 8 1 g;p w 29 2 28 10 22 18 19 20 20 15 24 7;p a 29 2 28 10 22 18 23 12;l 28 3 18 23 G;l 18 23 17 25 k"},
	"startup": {"kind": "system", "sizes": "S", "art32": "3 4 26 24 @;4 3 24 26 @;4 3 24 1 w;3 4 1 23 w;9 8 5 16 c;18 8 5 16 c;10 7 3 18 c;19 7 3 18 c;13 14 6 4 c;14 23 1 1 G;23 9 1 15 G;14 18 4 1 G;14 9 1 5 G", "art16": "1 2 14 12 @;2 1 12 14 @;4 4 3 8 c;9 4 3 8 c;6 7 4 2 c"},
	"shutdown": {"kind": "system", "sizes": "S", "art32": "c 16 16 12 r;o 16 16 12 R;o 16 17 7 w;o 16 17 6 w;12 8 9 8 r;15 7 3 10 w;9 8 2 1 o", "art16": "c 8 8 6 r;o 8 8 6 R;o 8 8 3 w;6 3 5 4 r;8 3 1 5 w"},
	"show_desktop": {"kind": "tray", "sizes": "16", "art16": "1 7 14 3 u;1 7 14 1 s;2 10 2 4 U;12 10 2 4 U;5 4 6 3 w;5 5 4 1 g;l 10 6 13 1 B"},
}

const BADGES := {
	"arrow": {"art12": "0 0 12 12 G;1 1 10 10 w;p k 2 10 2 6 4 4 6 4 6 2 10 5 6 8 6 6 5 6 4 8 4 10",
		"art6": "0 0 6 6 w;1 3 1 2 k;2 2 3 1 k;3 1 1 3 k"},
	"lock": {"art12": "3 0 6 1 G;2 1 8 5 G;3 1 6 5 g;5 3 2 3 G;1 5 10 7 G;2 6 8 5 Y;2 6 8 1 f;5 7 2 3 D", "art6": "1 0 4 3 g;2 1 2 2 G;0 3 6 3 Y"},
	"cross": {"art12": "0 0 12 12 G;1 1 10 10 w;l 3 3 8 8 r;l 4 3 8 7 r;l 3 4 7 8 r;l 8 3 3 8 r;l 7 3 3 7 r;l 8 4 4 8 r",
		"art6": "0 0 6 6 w;l 1 1 4 4 r;l 4 1 1 4 r"},
	"question": {"art12": "c 6 6 5 G;c 6 6 4 B;4 3 4 1 w;7 4 1 2 w;6 6 1 1 w;5 7 2 1 w;5 9 2 1 w"},
}
