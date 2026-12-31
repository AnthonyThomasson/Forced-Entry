class_name CheckpointArtConfig
## Objects domain, the colours of a checkpoint's arm hardware (the picked look, worn municipal), its
## paints and materials worn by the far end, sign and floodlights too. A `class_name` holder of
## `static var`s (ADR 0003), read as `CheckpointArtConfig.<name>`.

## The paints and materials.
static var concrete := Color(0.55, 0.52, 0.45)
static var steel := Color(0.38, 0.4, 0.38)
static var rust := Color(0.47, 0.28, 0.16)
static var red := Color(0.72, 0.13, 0.09)
static var white := Color(0.8, 0.77, 0.68)
static var paint := Color(0.3, 0.4, 0.34)
static var hazard := Color(0.86, 0.63, 0.06)
static var black := Color(0.07, 0.07, 0.08)
## The booth's lit windows and its light.
static var window := Color(1.0, 0.82, 0.48)
## The stop line painted across the lanes, and the pipe on the booth's roof.
static var stop_line := Color(0.62, 0.5, 0.18)
static var pipe := Color(0.2, 0.2, 0.2)
## An arm's signal lamp, open and shut.
static var lamp_open := Color(0.25, 1.0, 0.4)
static var lamp_shut := Color(1.0, 0.16, 0.1)
