# Squadron Skies: open world design

The game is one pilot's war, played in one continuous world. You live on an
airfield, walk to your aeroplane, fly anywhere you like, land anywhere you
can, and take your work from the people you meet. The story follows the RAF
pilots who fought over the Channel coast from the summer of 1940 to the
summer of 1944.

This document is the plan. The section **What is built** at the end says
exactly which parts of it exist in the game today.

---

## 1. The world

**The map** is eighty kilometres of the English Channel coast, about the
shape of Kent: chalk cliffs along the east, downs and farmland behind them,
the land climbing gently inland. It is 47–50 km from the west edge to the
cliffs (`tools/blender/open_world.py`). East of the cliffs is the Channel.
France, about 33 km across the water, is the next piece of map to build
(chapter 6 needs it).

**Airfields** (all RAF, all with a full-size wartime triangle of runways,
an operations hut, two hangars, a tower and a fitter):

| Station | Where | Role in the story |
| --- | --- | --- |
| Hawkinge | on the cliffs, nearest France | your first posting; the forward field |
| Lympne | south, near the marsh | forward field; bombed early |
| Manston | north-east corner | most exposed station; abandoned in August 1940 |
| Detling | centre | Coastal Command; bombed on Eagle Day |
| West Malling | west-centre | newly built, half finished |
| Biggin Hill | far north-west | the sector station; chapter 2 onwards |

**Villages** (ten): Elmstead, Chalkwell, Wyebourne, Oxney, Barrow Green,
St Mary's Marsh, Lark Hill, Hythe Cross, Fordwater, Ashby Down. Each has a
level green you can land a fighter on, cottages, and someone with a reason
to talk to you.

**Getting about.** On foot: walk (the stick), look round (drag). In the
air: anywhere, any height. On the ground anywhere on land: put down in a
field, walk to the village, fly out again if the aeroplane will, or pay to
have it towed to the nearest airfield.

---

## 2. Systems

### Being a pilot on the ground
- You start each session standing beside your aeroplane on the apron of the
  airfield you are based at. **GET IN** when you are beside it, **GET OUT**
  when it is stopped on the ground with the throttle closed.
- Wherever you climb out on one of your own airfields, that is now your
  base: your aeroplane is issued there if you lose it.
- **People** have one button: **TALK**. A conversation is a few lines and a
  set of answers: take a mission, report one, open the workshop, goodbye.

### The operations hut
- The station's operations officer gives the main story and the military
  side quests. Missions are reported back to whoever gave them, except
  ferry flights, which are reported to the operations room at the other end.

### The fitter (the old hangar menu)
- There is no menu outside the world. The fitter, standing outside the
  first hangar, opens the **workshop**: buy and fit guns, engines,
  propellers, wingtips, armour and undercarriage, and buy other aeroplanes.
  It only opens if your aeroplane is on that station, because he has to
  work on it. Everything bought or fitted shows on the aeroplane outside.
- *Planned:* each station's fitter keeps a different stock; late-war
  engines and the Mustang are only at Biggin Hill, and only from the
  chapter in which they existed.

### The ground crew
- Stopped on any of your airfields, if the aeroplane is damaged, low on
  fuel, or you have a bounty, the ground crew panel opens: repair, refuel,
  bank the bounty. (Same rules and prices as before.)

### The bounty and losing the aeroplane
- Kills add to a bounty, as in the arena. It is only banked on an airfield.
- Shot down, or abandoned in a field: the bounty is gone and, unless
  insured, so is the aeroplane. You are back on your base's apron a few
  seconds later with whatever you fly now (a Hurricane is always issued).
- Any mission in hand fails, and can be taken again.

### Weather
- Storm cells (three at a time) form, drift with the wind at 7–8 m/s,
  build for three minutes, rage for nine and die away over three. A storm is
  3–5 km across, from 550 m to 6.5 km up (`scripts/openworld/weather.gd`).
- **Inside one the air moves, and the aeroplane flies in that air.** It is
  not a shake on the camera: the gusts change the wing's angle of attack and
  the lift on each wing, so the aeroplane is thrown up and down and rolled.
  - Turbulence: gusts of up to 13 m/s up/down and 8 m/s sideways, about
    260 m apart, and the air rolling the aeroplane as well.
  - A downdraft up to 17 m/s in the core, strongest low down: low and slow
    under a storm is how aeroplanes are lost.
  - Rising air (up to 7 m/s) round the edge, which feeds it.
- Rain and murk: the fog closes in to a few hundred metres and the light
  goes; lightning now and then.
- *Planned:* low cloud decks and sea fog (finding home in them), wind on
  the ground (cross-wind landings), night.

### The enemy
| Built | Planned |
| --- | --- |
| Messerschmitt Bf 109 E (fighter, flown by the same bot pilots as the arena) | Bf 110 (heavy fighter, fighter-bomber), Ju 87 Stuka (dive bomber) |
| Heinkel He 111 (bomber, flies its route straight and level) | Dornier Do 17 (low-level raider), Ju 88, Focke-Wulf Fw 190 (1941), V-1 flying bomb (1944) |

Bombers have no forward guns. *Planned:* their dorsal, ventral and nose
gunners shoot back, so a bomber is not attacked from dead astern for long.

---

## 3. The main story

One chapter is one phase of the air war, with four to six story missions,
the side quests that belong to it, and something it unlocks. Dates and
events are historical; the people and the specific missions are invented.

### Chapter 1 — Kanalkampf (July 1940) — *built*
The Germans attack the Channel convoys to draw Fighter Command out.
You are a new Hurricane pilot at Hawkinge.
1. **Know your sector** — fly over Elmstead and come home. (Teaches the map,
   landing, reporting.)
2. **Channel patrol** — two Bf 109s off the South Foreland. (First fight.)
3. **Scramble!** — three He 111s with an escort, making for Hawkinge; the
   flight takes off with you. If one gets through, the mission fails.
4. **Sector station** — ferry to Biggin Hill; the base moves inland.

### Chapter 2 — Adlertag (12–18 August 1940)
Eagle Day: the Luftwaffe goes for the radar stations and the airfields.
1. **The masts** — Bf 110 fighter-bombers are going for the Chain Home
   station at Dover (new map feature: radar masts on the cliffs). Stop them
   before the masts go down.
2. **Detling is burning** — Ju 87s with a heavy escort; you arrive late.
   Kill the Stukas on their pull-out, low, over the airfield.
3. **The Hardest Day** (18 August) — nine Dorniers come in at fifty feet
   under the radar for Biggin Hill. A chase at hedge height, through the
   downs, with your own airfield under bombs.
4. **Take off from the grass** — your own runway is cratered (craters as
   obstacles on the runway). Get off between them and catch the second wave.

*Unlocks:* the Spitfire at Biggin Hill's fitter.

### Chapter 3 — The airfields under siege (24 August – 6 September)
Fighter Command nearly breaks. Manston is abandoned.
1. **Last out of Manston** — fly the station's last flyable Hurricane out
   under attack (start on a damaged aeroplane: the repair you cannot pay for).
2. **New boys** — lead two replacement pilots with a few hours on type
   (weak wingman AI). Bring them both back.
3. **The convoy of ambulances** — cover the road out of Detling.
4. **Dawn readiness** — four scrambles in one sortie: land, rearm, refuel,
   up again (the ground crew panel under time pressure).

### Chapter 4 — Black Saturday and 15 September 1940
The Germans switch to London (off the map's west edge: raids cross the map
going north-west).
1. **Black Saturday** (7 September) — a raid of 300+ (dozens on screen,
   the rest implied) passes overhead to London. Take what you can.
2. **The Big Wing** — fly with a wing of twelve from Biggin Hill.
3. **Battle of Britain Day** (15 September) — two great raids, morning and
   afternoon, with time to land and refuel between. If enough are stopped,
   the invasion is postponed: the chapter ends with that news.

### Chapter 5 — The Blitz (winter 1940–41)
Night. The bombers come in the dark and the storms of winter come with them.
1. **Moonlight** — find a He 111 by the searchlights and its exhaust flames.
2. **Coming home in the dark** — your airfield's lights are lit for two
   minutes only. Find it.
3. **Coventry** — the night of 14 November: a stream of bombers passes; you
   can do little, and are told so.
4. **The storm front** — a raid hides in a line of storms; follow it in.

### Chapter 6 — Leaning into France (1941)
Fighter Command goes on the offensive. (Needs the French coast.)
1. **Circus** — escort Blenheims to Saint-Omer and bring them back.
2. **A new enemy** — an Fw 190 bounces your flight; nobody knew they existed.
3. **In the drink** — ditch in the Channel; an Air Sea Rescue launch looks
   for you (first mission played partly on foot, in a dinghy).

### Chapter 7 — The Channel Dash (12 February 1942)
Two German battlecruisers sail through the Strait of Dover in daylight in
terrible weather. Low cloud and rain; find them, and cover the six
Swordfish that attack them.

### Chapter 8 — Dieppe (19 August 1942)
The air umbrella over the raid on Dieppe, the biggest single air battle of
the war: cycles of patrol, land, refuel, return, for a whole day.

### Chapter 9 — Overlord and Diver (June 1944)
The Mustang. D-Day beach cover in invasion stripes; then the V-1 flying
bombs over Kent, which are caught low and fast and can be tipped over with a
wingtip as well as shot. The war moves on to France and the story ends where
it began, at Hawkinge.

---

## 4. Side quests

Each one uses a different part of the game. **Built** ones are marked.

| Quest | Giver | What you do | What it uses |
| --- | --- | --- | --- |
| **The weather man** *(built)* | Dr Whitlock, Elmstead | An instrument is fitted to the wing; fly forty seconds inside a storm | storms, turbulence |
| **Despatches for Lympne** *(built)* | the postmistress, Chalkwell | Fly the Observer Corps returns to Lympne | navigation, landing at another station |
| **The milk-train raider** *(built)* | operations, Manston | One He 111 comes every morning; be waiting | interception |
| Weather climb | Dr Whitlock | Climb to 8,000 m and hold it two minutes for temperature readings | altitude engine performance, oxygen (planned) |
| The dinghy | the vicar, Hythe Cross | A ditched pilot's dinghy has been seen off the coast: find it and circle it until the launch comes | search, low flying, fuel |
| Through the storm | operations, Detling | Escort a damaged Blenheim home through a storm line | escort AI, storms |
| Balloon on the loose | Constable Reed | A barrage balloon has broken free and is drifting toward the power lines: shoot it down before it gets there | shooting a slow target near the ground |
| The doctor's call | the doctor, Oxney | The road is cut; fly medicine in and land on the village green | short-field landing |
| Photographs | operations, West Malling | Fit the camera instead of the outer guns; photograph the coast at 6,000 m without firing | workshop fittings, altitude |
| The race | a rival pilot at Biggin Hill | Low-level race round four villages | low flying, speed |
| Lost on the downs | Farmer Giles | A crashed Hurricane is somewhere on his land. Find it and mark it for the salvage crew (land, walk to it) | landing in fields, walking |
| The new engine | the fitter, Biggin Hill | Test a new Merlin to its limits: full power to its critical altitude and a dive to 450 mph | flight model, engine fittings; unlocks the engine at a discount |
| Formation | operations | Fly a training flight with a new pilot and keep within 50 m of him for three minutes | formation flying |
| The German in the barn | Nell the landgirl | A German airman has come down near the village; he is armed. Land and walk with the constable to the barn | on foot |
| Smugglers' strip | Mr Hobbs | Someone is landing at night on the marsh with black-market petrol. Find the strip | search, night (planned) |
| Lucky charm | Mrs Dalloway | Her son left his charm at Manston; it must be fetched from the abandoned station | walking round a bombed airfield |

Side quests should also be **repeatable work** once their story is done:
patrols, interceptions and ferry flights the operations room offers at
random, for gold, so there is always something to fly.

---

## 5. Progress and money

- Gold comes from missions (150–500 each so far) and from the bounty on
  kills. It goes on the workshop, repairs, fuel, insurance and tows.
- Story missions unlock in order. Side quests appear when the mission they
  need has been done.
- *Planned:* rank (Pilot Officer to Wing Commander) from the story, giving
  more wingmen to lead; a logbook of sorties and kills.

---

## 6. What is built (version 0.19.0)

| Part | State |
| --- | --- |
| 80 km map, six airfields, ten villages | built (`tools/blender/open_world.py`, `scripts/world/world_builder.gd`) |
| Trees and boulders grown round the camera, square by square | built |
| Walking, getting in and out, talking | built (`scripts/openworld/`) |
| Operations hut at every station; fitter's workshop; ground crew | built |
| Storms with turbulence, downdrafts, updrafts, rain, murk, lightning | built |
| Missions: circuit, patrol, intercept (with squadron wingmen), storm, ferry | built (`mission_book.gd`, `mission_runner.gd`) |
| Chapter 1 (four story missions) and three side quests | built |
| Bf 109 E and He 111, to their real dimensions | built (`tools/blender/warbirds.py`) |
| Chapters 2–9, the other side quests, bomber gunners, night, France | designed here, not built |
| Seven towns, fifteen landmarks, 34 farms; detailed stations with perimeter tracks and dispersal | built (0.19.0) |
| The map | built (0.19.0) |
| The squadron's traffic: taxi, take off, fly, land, taxi in | built (0.19.0) |
| Ground crew, airmen, pilots at readiness, townsfolk | built (0.19.0), walking about but not to talk to |
| Random events with radio calls: dogfights, raiders, maydays | built (0.19.0) |
| The arena (5v5 battle) | still in the code and the tests, no longer reachable from the game |
