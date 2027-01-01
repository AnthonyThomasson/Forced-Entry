# Vehicles stand on ray springs in 3D, not locked upright

**Context.** A vehicle was a free 3D body locked upright (ADR 0014), its flat-bottomed hull resting on the floor. Away
from the world's origin it stopped dead at about 100 px/s at the seam between two street slabs and at a kerb, and it
could not tilt over either (#360).

**Decision** (#360). The body rises, pitches and rolls under gravity. Each of its four wheels casts a ray at the floor
under it and pushes on the body there with a damped spring (`VehicleSuspension`). That step also applies gravity (the
body integrates its own forces, so that a settled vehicle is written nothing and sleeps). The hull is raised clear of
floors and kerbs, and its lean is capped, so it rocks and never flips. The driving model stays the bicycle: it writes the
plan velocity, and acts only through the wheels that are down. This amends ADR 0014 for vehicles.

**Consequences.**

- A line along the floor would pass under the raised hull, so a second, static body fills the gap for lines and lobs alone
  (the skirt, `TWIN_SKIRT`). One twin can be several colliders (`TwinShapes.colliders_of`): whatever moves or drops a
  twin takes them all, and so does a round that has gone through one. `SightRay.exclude_of` takes the twin alone: no
  game code passes it a vehicle, and a ray of one that did would still meet the skirt.
- What a wheel stands on is now a question the domain answers: a floor slab, the twin space's ground plane where no slab
  is (it reaches about 1000 px from the origin), and on them a dead body or a flat fallen door.
- A parked vehicle is set down, once, on the floors built with it. A floor laid later under a sleeping vehicle is not
  felt until something wakes it.
- A vehicle is no longer level. What reads its 3D pose sees it lean a few degrees.

**Considered options.**

- **A bevel on the upright hull:** it stopped the stalls, but at speed it is a ramp. A 3 px kerb at 500 px/s threw a car
  73 px up and about halved its speed; at 1280 px/s it threw it about 394 px.
- **A fixed height**, the hull about 3 px above the floor: it crossed kerbs and seams like flat road, but a vehicle would
  never fall or climb.
- **Free roll and pitch, flipping included:** rejected. The user chose a capped tilt.
- **A kinematic skirt** (`AnimatableBody3D`): it moves only on Jolt's next step, and trailed the hull by 21.3 px at
  1280 px/s.
