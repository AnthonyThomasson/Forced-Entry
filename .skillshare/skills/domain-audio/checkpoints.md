# The checkpoint's sounds (`sound_checkpoints.gd`, `SoundCheckpoints`)

The arms and gate of a security checkpoint (interface 31) are the seventh family of the library: a worn municipal post, picked by
ear from the mock-up, so keep the recipe values. Category `checkpoint` (0 dB, 6 voices, 1200 px, no pitch or volume jitter).
The 6 voices are every part of two checkpoints moving at once, which is enough: past it the oldest is cut.

| Profile | Stages | What it is |
|---|---|---|
| `checkpoint/arm/open` | `open`, `reopen` | A tired electric motor and its chain, a steel stop at the top; 0.98 s. |
| `checkpoint/arm/close` | `close` | The motor a shade lower, the boom landing on its post; 0.98 s. |
| `checkpoint/gate/open` | `open`, `reopen` | The latch, then dry hinges and the mesh rustling; 0.95 s. |
| `checkpoint/gate/close` | `close` | The hinges, then the leaf clanging into its frame; 0.95 s. |

**A clip is a whole motion with its stop**, so `opened` and `closed` play nothing. The service takes the motion's time from the
event's `duration` (Audio may not read Objects' `CheckpointPartConfig`: it would be a cycle). The clips' `LENGTHS` and their stops'
delays (0.82 to 0.89 s) are fixed values picked by ear for `arm_time` 0.95 and `gate_time` 0.9, and do not follow them: retune
both together, or `checkpoint_sounds_test.gd` fails. The category has no jitter for the same reason: a pitch off 1 ends the sound
early or late.

**Turned round in mid-motion** (`reopen`, or `open` / `close` while it moves the other way) the part's voice is cut and the new
direction's clip is played from as far in as the part is from the end it now heads for, so it ends with the shorter motion and
one part never runs two motors. `Sound._moves` keeps each moving part's motion (by part and place) from the events alone, unheard
ones too. The `&"sound"` event says `from`, the seconds into the clip it started at.

**NPCs hear none of it**, as with a house door: no AI listens to `&"checkpoint"`. Only civilians work the parts, and their
footsteps are no lead either (`docs/hearing.md` H1); a heard passage would only send NPCs to investigate traffic.

**Adding.** A part: a row in `MOTION` and `LENGTHS`, a layer builder per direction and its case in `recipe`.

**Tests.** `tests/audio/checkpoint_sounds_test.gd` (each part and stage, refused requests, clip against motion time, pre-warm,
range) and `checkpoint_reversal_sound_test.gd` (the turns).
