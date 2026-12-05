30. **World Generation → Objects: the street's marks** (the `marks` of a floor definition handed to `FloorFactory.spawn`, interface 2;
    Objects' `street_marks.gd` lays them, `domain-objects/wear-meshes.md` shows them)
    - `marks` `{ seed, lane, edges, crossings, glyphs, along_x, bays, zones }`: the street's curb and gutter litter; `along_x`: runs
	  along x (default: the longer side).
    - `bays` (a lot's or a curb's) `{ lines, slants, width, worn, seed, origin }`: the painted line rects and the slanted `[from, to]` lines
	  (`width` wide; lots only) in one frame, the floor `origin` px into it; `worn` paint is faded, broken and oil-stained from `seed`.
    - `crossings` `[{ side, reach }]` (a road's or a kerb strip's): a worn zebra crossing with its stop line at the road's end `side`,
	  `reach` px deep.
    - `glyphs` `[{ side, from, length, text }]`: a lane number and arrow on the approach to the junction at `side`, `from` px in from
	  that end.
    - `zones` (a parked side's) `{ lines, words: [{ at, text, facing }], origin }`: the loading zones' yellow line rects and their words,
	  each painted along its lane with its middle at `at`, reading along `facing`, its letters' tops toward the left of that way.
	  `lines` and `at` are in one frame, the floor `origin` px into it. A floor lays the part of a line on it, and a word it holds
	  whole, even past its own end: a word is handed to one floor only.
    - Test read: the floor's `StreetMarks` child's `laid(kind)`.
