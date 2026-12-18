# Game design

Part 1 describes the rules as implemented. Part 2 is the formation, movement and combat design spec that guides changes to unit behaviour. Some of it, such as cavalry charges and formation pressure, is not implemented yet.

## Part 1: Rules

### Players and sides
- 2–4 players connect to a dedicated server. Join order assigns each player a slot in the map's `start_positions`; the lobby refuses players beyond that count.
- Starting and drafted armies spawn off the nearer of the west and east edges of their start marker and march in facing that way. Sprites only face left or right, so a north or south entry would play the walk cycle sideways.

### Armies
- Each army is a formation of 10–200 soldiers (`soldiers` in the map JSON, or the draft spin box). Starting loadouts come from `player_starts` in the map JSON.
- Rows default from the soldier count (`FormationController.default_rows_for`). A right-drag sets the front width, and the depth follows from it.
- When soldiers die, survivors repack once the losses pass `REPACK_FRACTION`, not on every death.

### Unit types
The equipment decides the type, checked in this order: Horse+Bow, Bow, Horse, Spear, none.

| Type | Equipment | HP | Attack | Defense | Range | Speed |
|------|-----------|----|--------|---------|-------|-------|
| Horse archer (`bauer_horse_archer`) | horse + bow | 200 | 5.4 | 2 | 108 (ranged) | fast |
| Bowman | bow | 100 | 6 | 2 | 120 (ranged) | normal |
| Knight | horse + sword | 200 | 10 | 2 | 22 | fast |
| Spearman | spear | 100 | 13 | 2 | 30 | normal |
| Clubman | none | 100 | 8 | 2 | 22 | normal |
| Dragon (neutral) | — | 600 | 56 | 10 | 106 | slow |

Fast is 1.4× normal speed and slow is 0.9× (foot `100 × 2/3 / 6`, horse `140/6`, dragon `90/6`). A shield slows that class speed by 10% and armour by 12%; a horse with both is still well faster than an unequipped foot soldier. Dragons are not slowed. Base stats live in [`game_assets/units.json`](../game_assets/units.json) and are loaded by `UnitSim.stats_for_type` / `speed_for_type`. Situational bonuses live in [`game_assets/bonuses.json`](../game_assets/bonuses.json). Horse archers can shoot while moving, including on a plain Move order. A horse archer has 10% less attack and 10% less range than an unmounted bowman. Foot bowmen cannot shoot while moving: they fire only while the formation anchor is standing still, including when an attack-move has paused them. A bowman or horse archer inside the weapon reach of a hostile non-ranged unit does not shoot. That army walks straight away from the attacker until every soldier is out of that reach, plus a gap of 12 units, and then resumes its current order. The order itself is not cancelled. Another ranged unit does not trigger this.

Bonuses, all applied on top of the stored attack or speed:

- A spearman has **+1 attack** against a mounted target (knight or horse archer). The stored attack of 13 is unchanged against foot units and dragons.
- A knight has **+2 attack** against unmounted units other than spearmen (clubmen, bowmen, dragons). Horse archers and other knights do not get this.
- A knight who is moving at least **10% faster** than its flat-ground speed (`knight_charge_min_speed_ratio`) lands one hit with **+30 attack**, then cannot do so again for **2 seconds**. Flat ground is not fast enough; a downhill run is. The bonus is one hit, not every hit while fast.
- Any unit has **+1 attack** when the target stands on lower ground. Equal or higher ground gives nothing. This stacks with the spear bonus.
- Move speed scales with the slope of the step. A 45° climb is 25% slower and a 45° descent is 25% faster; flat ground is unchanged. Steeper than 45° is already unwalkable, and the factor is clamped there. The formation anchor uses the same scale.
- Speed does not jump to that max. Cruise eases toward it so about 95% of the gap closes in `speed_ramp_seconds` (2 seconds), both when speeding up from a standstill and when slowing because the ground no longer allows the old max. A knight who rides off a hill is still fast on the flat and eases down. Reaching the ordered point stops immediately and the next move starts from a standstill.
- **Double time** (`Space` on the selected armies) adds `double_time_speed` (5) to that max. Above each army portrait the pace reads **walk** or **double time**, and above that a tiredness count. It stays **0** until the army is both in double time and actually moving, then it falls one point at a time and reaches **-8** after `double_time_tired_seconds` (5 seconds). At -8 double time turns off and cannot be turned on again until the count rises. Standing still rests back toward 0 at the same rate, even if double time is still on. Pressing Space again also turns it off so the army can rest.
- Bowman and horse archer range scales with the height gap. `max_height_bonus_height` (20) is a full bonus: shooting downhill by that much or more reaches **50% farther**, shooting uphill by that much reaches **50% shorter**, and a gap of zero stays at the base range. Gaps in between scale linearly. Melee range, including the dragon, stays a circle. With **Show range** on, a bow army’s ring follows this, so it is longer downhill than on flat or uphill ground. The ring is rebuilt only after the army center moves about 2 units.

### Drafting
- The draft panel is opened from the bottom bar. Check **Horse**, **Spear** and/or **Bow**, pick the soldier count, then **Create army**.
- Cost: **10 villagers** per army, plus **10** of each checked equipment.
- The new army spawns off the player's map edge and walks in.
- **Create wall**, in the same panel, spends stones. Click a start on the ground, then an end. One stone builds one full palisade section. A shorter drag spends tenths of a stone, and the preview stops when the stones run out. A section that would leave the map or cross steep ground or water is skipped; the other sections are still built. The cursor snaps to the end of an existing fence, and a new section may meet that fence. The ridge has a level top, a low ramp on the back, and a steeper face on the front (the left of the line from the first click to the second). The palisade stands on that flat top where the steep face begins. The sloping base reaches further out than the palisade line. Palisades block that crest until a non-ranged unit has stood in reach for 5 seconds. The pictures then disappear and the ridge stays, so units can cross.

### Capture points and resources
- Types: **Stables** give horses, **Blacksmith** spears, **Village** villagers, **Archery** bows. They start unowned.
- A point is captured when only one player's units are within its radius (120). If several players are present, it is contested and nothing changes. Owned points can be taken over by the same rule.
- An owned point produces **1** resource every **6 seconds**.
- Each player starts with 10 of every resource: villagers, horses, spears, bows, armour, swords, long spears, shields, and stones. The top bar shows owned point counts and the inventory.
- Treasure chests grant 10 of one random resource, and that resource can be stones.

### Fog of war
- Each player sees a circle around their own armies, extending 160 units past the outermost living soldier. The mask is on the map, so turning the camera does not move it.
- Ground inside the circle is lit. Ground the army has walked through stays dim. Ground never seen is black. Trees and capture points follow the same three states.
- Enemy and neutral soldiers are drawn only while they are inside a lit circle. The server still simulates them.

### Orders and stances
| Control | Action |
|---------|--------|
| **Move** (`M`, default) | RMB on ground moves the formation. RMB drag sets the front rank from press (file 1) to release (last file); depth goes behind it. |
| **Attack-Move** (`G`) | Like Move, but units engage enemies along the way. |
| **Attack** (`A`) | LMB on an enemy army or dragon: pursue and attack that target. |
| **Aggressive / Defensive / Hold / Passive** | Stance buttons on the bottom bar. |
| **Space** | Toggle double time on the selected armies. |

- A move or attack-move keeps one path for the army. Every soldier walks that path at their own speed, in a column about one spacing wide, and opens into the clicked grid or the dragged line when about 12 seconds of the path are left. Nobody waits for the formation to turn first.
- Move orders are **not** cancelled when attacked. A bow or horse-archer army keeps the order, but while a non-ranged enemy is in weapon reach it walks away instead of following the path, then picks the order up again once it is clear.
- Attack orders lock onto the commanded target.
- Aggressive armies with no order are retargeted to the closest enemy army every second (`AGGRESSIVE_TICK_INTERVAL` in `World.gd`).
- **Bowshot** is the unmounted bowman's attack range (120). Stance distances use that length, not each unit's own weapon reach.
- **Aggressive:** a standing unit attacks an enemy that comes within bowshot. Non-ranged units walk toward that enemy. Ranged units shoot, and pursue if the enemy moves away. Unmounted units also pursue. A Move order drops the fight and the army goes where it was sent, except a horse archer, who keeps shooting while riding. Horse archers also shoot while moving under aggressive or attack-move.
- **Defensive:** a unit attacks only an enemy within half a bowshot.
- **Passive:** a unit attacks only when the enemy is already inside its own weapon reach, and it does not walk in to get there.
- **Attack-move:** the army marches until an enemy is within bowshot, then fights as if aggressive. Bowmen stop, shoot, and pursue. Non-ranged units pursue and engage. When no enemy remains in that fight, the march continues.
- **Hold** is unchanged: stay near the hold point and attack enemies already in weapon reach.

### Rout and victory
- An army **routs** when fewer than **30 %** of its soldiers are alive (`ROUT_THRESHOLD`). Its survivors flee and are removed.
- A player is eliminated when all their armies have routed. The **last player standing** wins.
- Neutral dragons do not count toward victory.
- Human matches have no time limit; only automated tests use a match timeout.

### Lobby and HUD
- **Lobby:** name field, five color boxes (taken colors are greyed out), map dropdown (synced from the server) and a **Ready** toggle.
- **Top bar:** owned capture points (`Stab/Blk/Vill/Arch`), inventory (`H/S/B/V`) and your player name.
- **Game over:** shows the winner, then everyone returns to the lobby.

---

## Part 2: Unit movement, control and combat spec

The goal is a responsive RTS that feels like **Age of Empires**, with tactical distinctions like those in **Total War**. Use these rules as the gameplay specification when changing unit behaviour, and preserve the distinction between player orders, movement and combat unless you are making a deliberate design change. Rules specific to AI coding agents are in [ai_development.md](ai_development.md).

### 1. Core principle

A unit has three largely independent concerns:

1. **Player Order** — what the player told the unit to do.
2. **Movement** — how the unit physically gets there and avoids obstacles/other units.
3. **Combat** — whether and how the unit attacks nearby enemies.

Being attacked must **not automatically cancel the player's movement order**.

Example:

```text
Player Order:  Move to X
Movement:      Moving toward X
Combat:        Attacking enemy while moving
```

This separation is fundamental.

---

### 2. Player orders

#### Move

> Go to the destination. Do not deliberately pursue enemies.

If attacked while moving, the default behaviour is to **continue toward the destination**.

#### Attack

> Attack the specified enemy.

The unit may pursue that enemy according to its unit type and stance.

If another enemy attacks the unit, do not automatically abandon the commanded target.

#### Attack-Move

> Move toward the destination, but engage suitable enemies encountered along the way.

This is a major RTS command and should be supported.

#### Hold Position

> Stay near the current position and engage enemies according to stance/range.

Do not pursue enemies beyond the allowed pursuit distance.

#### Stop

> Cancel movement and reassess the situation.

---

### 3. Stances

Units should support simple behavioural stances:

Stance distances use **bowshot**, the unmounted bowman's attack range. The implemented rules are in Part 1.

#### Aggressive
- A standing unit attacks an enemy within bowshot.
- Non-ranged units walk toward that enemy. Ranged units shoot and pursue if the enemy moves out. Unmounted units pursue as well.
- A Move order drops the fight.
- Horse archers shoot while moving.

#### Defensive
- Attack only an enemy within half a bowshot.

#### Hold Position
- Do not voluntarily move toward enemies.
- Attack enemies within weapon reach.

#### Passive
- Attack only when the enemy is already inside weapon reach.
- Do not walk in to start the fight.

---

### 4. Unit behaviour categories

Use reusable behaviour archetypes rather than a completely separate AI for every unit.

#### Melee infantry
Examples: sword, spear, club.

Default:
- Move normally.
- On Attack/Attack-Move, approach enemies.
- Enter melee range and fight.
- Can break combat when given a new Move order.
- Do not become permanently locked into combat.

#### Ranged infantry
Example: bow.

Default:
- Prefer maintaining distance.
- Do not attack while the formation anchor is moving. On Attack-Move they halt with the formation and shoot, then resume.
- While a non-ranged enemy is within its own weapon reach, do not shoot. The formation walks directly away from that attacker until every soldier is clear of the reach, then resumes the player's order.
- On normal Move orders, prioritize reaching the destination once not in a melee swing.
- On Attack-Move, engage enemies encountered.
- Pursuit should be limited.

#### Melee cavalry
Examples: sword/spear/club on horse.

Default:
- High mobility.
- Can pursue enemies.
- Should be easier to disengage than infantry.
- Should support a charge-style attack.
- Cavalry movement should feel meaningfully different from infantry.

#### Horse archer
Default:
- High mobility.
- Can attack while moving.
- Prefer maintaining distance.
- While a non-ranged enemy is within its own weapon reach, do not shoot and walk away with the formation, the same as bow infantry. Resume the order once clear.
- Limited pursuit is preferable to blindly entering melee.
- Should be able to disengage and continue moving.

---

### 5. Recommended behaviour matrix

| Unit | Move order while attacked | Attack-Move | Auto chase | Attack while moving |
|---|---|---|---|---|
| Sword infantry | Continue | Fight | Yes | No |
| Spear infantry | Continue | Fight | Yes | No |
| Club infantry | Continue | Fight | Yes | No |
| Bow infantry | Walk away from melee, then resume | Shoot | Limited | No |
| Sword cavalry | Continue | Charge/fight | Yes | Usually no |
| Spear cavalry | Continue | Charge/fight | Yes | Usually no |
| Club cavalry | Continue | Charge/fight | Yes | Usually no |
| Horse archer | Walk away from melee, then resume | Shoot | Limited | Yes, unless a non-ranged enemy is in reach |

These are **default behaviours**, not absolute restrictions.

---

### 6. Player command priority

Player commands should normally have higher priority than autonomous combat reactions.

#### Example: Move order

```text
Player: Move a melee unit to X
Enemy: attacks unit

Expected:
Unit continues toward X
```

#### Example: Attack order

```text
Player: Attack enemy A
Enemy B: attacks unit

Expected:
Unit normally continues attacking A
```

#### Example: archer in melee

```text
Player: Move archers to X
Spearman: walks into weapon reach

Expected:
Archers stop shooting and walk away from the spearman
The move order is kept
Once the spearman can no longer reach them, they follow the order again and may shoot
```

#### Example: Attack-Move

```text
Player: Attack-Move to X
Enemy appears

Expected:
Unit engages enemy while progressing toward X
```

#### Example: Stop

```text
Player: Stop

Expected:
Movement/combat navigation is reassessed immediately
```

---

### 7. Combat commitment

Do not represent combat as simply `fighting = true/false`.

Units should have different levels of willingness to remain engaged.

Conceptually:

- **Low commitment:** archers/horse archers
  - Prefer movement and distance.
  - Easily disengage.
- **Medium commitment:** cavalry
  - Engage, but can disengage.
- **High commitment:** melee infantry
  - Prefer staying in melee once engaged.

This can be implemented through parameters such as:

- `combat_commitment`
- `pursuit_distance`
- `disengage_distance`
- `attack_while_moving`
- `can_charge`

Do not add all parameters immediately if they are not needed. Prefer simple data-driven properties.

---

### 8. Movement and collision

**Movement avoidance is not combat.**

If another unit blocks a path, this means:

> "Something is physically in my way."

It does NOT automatically mean:

> "I should attack it."

Therefore keep these systems conceptually separate:

```text
Desired movement
       ↓
Pathfinding
       ↓
Local/unit avoidance
       ↓
Final movement
```

and separately:

```text
Enemy detection
       ↓
Target selection
       ↓
Combat behaviour
       ↓
Attack
```

Use **soft/local avoidance** rather than hard physics-style unit collision wherever practical. Units should be able to move around one another and large groups should not easily become permanently stuck.

---

### 9. Mounted units

Mounted units should have meaningful behavioural differences from ground units.

Recommended differences:

- Higher movement speed.
- Larger effective avoidance radius where appropriate.
- Better disengagement.
- Ability to exploit momentum.
- Optional charge mechanics.
- Cavalry should not behave like infantry with a speed multiplier.

A charge can conceptually work like:

```text
Cavalry moving at speed
        ↓
    Enemy contact
        ↓
   Charge attack
        ↓
   Brief engagement
        ↓
   Disengage/reposition
```

---

### 10. Spears

Spears should have a distinct tactical role.

Recommended:
- Strong against cavalry.
- Can have a brace/anti-charge behaviour when stationary.
- Normal spear attacks when moving/engaging.
- Do not make spear units universally stronger than swords; their advantage should be situational.

---

### 11. Data-driven unit configuration

Prefer defining unit behaviour through properties rather than hard-coded checks for every unit name.

Useful properties include:

```text
mounted
weapon_type
move_speed
attack_range
attack_speed
damage
attack_while_moving
can_charge
charge_power
combat_commitment
pursuit_distance
disengage_distance
anti_cavalry
```

For example:

```text
Bow + Ground
    mounted = false
    attack_while_moving = true
    pursuit_distance = low

Sword + Ground
    mounted = false
    attack_while_moving = false
    combat_commitment = high

Sword + Horse
    mounted = true
    attack_while_moving = false
    can_charge = true
    combat_commitment = medium
```

Keep these as configurable data where practical so balancing does not require rewriting AI logic.

---

### 12. Suggested Godot architecture

The exact node/script structure can differ, but keep responsibilities separated.

```text
Unit
├── PlayerOrder
│   ├── Move
│   ├── Attack
│   ├── AttackMove
│   ├── Hold
│   └── Stop
│
├── MovementController
│   ├── Pathfinding
│   ├── LocalAvoidance
│   └── Movement
│
├── CombatController
│   ├── EnemyDetection
│   ├── TargetSelection
│   ├── AttackRange
│   └── AttackExecution
│
├── BehaviourController
│   ├── Stance
│   ├── CombatCommitment
│   ├── Pursuit
│   └── Disengagement
│
└── UnitData
    ├── Weapon properties
    ├── Mounted properties
    └── Behaviour properties
```

The exact implementation should follow the existing Godot project architecture. **Do not restructure the entire project merely to match this diagram.**

---

### 14. Minimum behaviour tests

Any significant change to movement/combat should test at least:

- Ground melee moves through/around friendly units.
- Ground melee is attacked while receiving a Move order.
- Ground melee is attacked while receiving an Attack order.
- Archer moves while attacked.
- Archer Attack-Moves and stops/engages appropriately.
- Horse archer attacks while moving.
- Cavalry charges.
- Cavalry disengages.
- Spear interacts correctly with cavalry.
- Hold Position prevents unwanted pursuit.
- Aggressive stance allows appropriate pursuit.
- Passive stance does not initiate unwanted combat.
- Units do not become permanently stuck against other units.

The goal is a system that feels **responsive like Age of Empires**, while allowing **meaningful tactical differences between unit types like Total War**.


---

### 15. Formation-based battle model

**Important design context:** all units operate in **Total War-style formations**, arranged in rows and columns. Formation width and depth can be changed by the player.

The formation, rather than the individual soldier, is the primary tactical object.

The individual units should still move and fight independently enough to produce convincing contact, but formation-level rules should determine:
- frontage
- depth
- spacing
- destination
- facing
- charge behaviour
- local pressure

The desired result is **Total War-style battles**, rather than an Age of Empires-style blob of individually pathfinding units.

---

### 16. Formation width and depth

Formation depth should have gameplay consequences.

#### Front rank
The front rank is the primary contact line.

It should:
- make the majority of initial melee contact
- receive the strongest direct pressure
- perform the main attack
- determine the formation's immediate frontage

#### Rear ranks
Rear ranks should not simply behave as independent units standing behind the front.

They should contribute through:
- replacing casualties in the front
- adding pressure when appropriate
- supporting attacks
- increasing formation staying power
- providing depth against charges

A deeper formation should generally be:
- harder to break/push through
- better at absorbing a charge
- able to sustain casualties longer
- less manoeuvrable
- potentially less effective at spreading damage across a wide frontage

A wider formation should generally be:
- better at covering frontage
- harder to flank across its entire width
- more vulnerable to being penetrated if too shallow
- easier to manoeuvre only if the formation is not excessively wide

Do not assume "more depth = more damage". Depth should primarily affect **mass, resilience, replacement of front ranks, and resistance to disruption**.

---

### 17. Formation changes

Changing formation shape should be possible without units becoming permanently stuck.

The current rule:

> Friendly units can pass through each other; hostile units cannot.

is a **good starting solution** for formation reshaping.

Do NOT replace this with simple physical collision between every individual soldier.

Instead use:

#### Friendly units
- May temporarily overlap/pass through one another when reorganising.
- Formation movement has priority over local individual separation.
- They should gradually settle into their new formation positions.
- Avoid visible permanent overlap when the formation becomes stationary.

#### Enemy units
- Should not freely pass through each other.
- Their formations should create physical/tactical resistance.
- Contact should produce a front rather than allowing units to walk through the enemy formation.

This preserves easy formation changes while still allowing battle lines to have physical meaning.

---

### 18. Do not use hard collision as the formation system

Avoid:

```text
every soldier = rigid physical body
```

This tends to cause:
- deadlocks
- formation reshaping problems
- jitter
- units pushing each other indefinitely
- expensive physics simulation
- formations getting stuck

Instead think in terms of:

```text
Formation goal positions
        ↓
Unit movement toward assigned slot
        ↓
Friendly local overlap allowed
        ↓
Enemy resistance / combat contact
        ↓
Formation 
```

The formation controller should be able to temporarily tolerate overlap while reorganising.

---

### 19. Friendly unit pushing

Friendly units should generally **not physically push each other like rigid bodies**.

Instead, use a soft separation/ model.

For example:

```text
Formation wants:
A B C
D E F
G H I

If E moves:
A B C
D   F
G H I

Other units can temporarily move through the space
and then converge on their new slots.
```

A small amount of local separation is useful for visual quality, but it should not be strong enough to prevent formation changes.

Recommended principle:

> **Formation slot assignment has priority over individual avoidance between friendly units.**

---

### 20. Enemy formation contact

Enemy formations should behave differently.

When two formations meet:

```text
AAAAAA
BBBBBB
```

they should form a **battle line**, not simply pass through one another.

At contact:
- front ranks engage
- movement into occupied enemy space is resisted
- units attempt to maintain formation 
- rear ranks provide pressure/support
- individual units may shift locally to maintain contact

The result should look like:

```text
AAAAAA
BBBBBB
```

becoming a connected combat front rather than:

```text
ABABABABAB
```

where units freely interpenetrate.

---

### 21. Formation pressure

Introduce the concept of **formation pressure**, rather than relying entirely on physics.

Pressure can be affected by:

- number of ranks
- unit mass
- current movement speed
- charge state
- unit type
- frontage
- enemy formation depth
- terrain

This allows the game to simulate the tactical effect of mass without requiring rigid-body physics.

For example:

```text
Deep infantry
████████
████████
████████
████████
       ↓
   high pressure
```

versus:

```text
Thin infantry
████████
       ↓
   lower pressure
```

---

### 22. Cavalry shock / charge

Cavalry should **not** simply receive a permanent damage bonus while moving.

A charge should be a temporary combat state.

Conceptually:

```text
Cavalry
████████
   ↓
   ↓ accelerating
   ↓
   ↓
████████
Enemy formation
```

#### Charge phases

1. **Approach**
   - Cavalry moves toward target.
   - Speed is important.

2. **Charge**
   - Cavalry reaches sufficient speed.
   - Charge bonus becomes active.

3. **Impact**
   - First contact produces a strong shock effect.
   - Enemy formation may suffer disruption/pushback.
   - Front ranks receive most of the immediate effect.

4. **Melee**
   - Charge bonus decays.
   - Cavalry fights normally.

5. **Disengagement**
   - Cavalry can retreat/reposition.
   - A new charge can potentially be prepared.

The charge should therefore reward:

> distance + speed + suitable target + formation geometry.

---

### 23. What makes a cavalry charge powerful?

A useful conceptual charge strength formula is:

```text
charge_strength =
    unit_mass
  × movement_speed
  × charge_bonus
  × 
  × target_modifier
```

This does not need to be implemented literally.

The important design idea is:

**A stationary cavalry unit should not have the same shock effect as cavalry arriving at full speed.**

---

### 24. Formation depth and cavalry charges

Formation depth should directly affect the result of a charge.

#### Shallow formation

Example:

```text
CCCCCCCC
```

Pros:
- wide frontage
- many units can initially make contact

Cons:
- less depth behind the front
- easier to disrupt
- less ability to absorb the charge

#### Deep formation

Example:

```text
CCCC
CCCC
CCCC
CCCC
```

Pros:
- more mass behind the front
- better ability to absorb impact
- better  after impact
- harder to penetrate

Cons:
- fewer units initially contact the enemy
- less frontage
- slower/more cumbersome

The exact balance should be tuned experimentally.

---

### 25. Charge into different formations

A cavalry charge should produce different results depending on the target.

#### Charge into shallow infantry

Potential result:
- strong disruption
- temporary displacement
- penetration may occur
- infantry formation may lose 

#### Charge into deep infantry

Potential result:
- strong initial impact
- less penetration
- cavalry loses momentum more quickly
- formation absorbs the shock

#### Charge into spearmen

Potential result:
- cavalry receives a strong counter-effect
- charge may be stopped
- stationary/braced spearmen should be particularly dangerous

#### Charge into another cavalry formation

Potential result:
- high shock on both sides
- momentum and formation depth matter
- battle becomes a moving melee rather than a simple instant collision

---

### 26. Pushback should be limited

Do not make every melee hit physically push an individual soldier backward.

That tends to create chaotic "ping-pong" combat.

Instead model **formation displacement/disruption**.

For example:

```text
Before:

AAAAAA
BBBBBB

After strong charge:

  AAAAAA
BBBBBB
```

The entire front can shift slightly while maintaining approximate formation structure.

Use individual displacement mainly for:
- visual impact
- casualties
- gaps
- local contact resolution

The formation controller remains responsible for the overall shape.

---

### 27. Penetration

A useful Total War-style concept is that a formation can sometimes **penetrate** another formation.

However, penetration should be controlled.

A cavalry unit should not simply walk through enemy infantry because the pathfinder says there is space.

Enemy resistance should increase as it enters the enemy formation.

Conceptually:

```text
Enemy formation
████████████

Cavalry
   ↓
   ↓
   ↓
████████████
```

At first:
- charge impact

Then:
- resistance increases

Then:
- cavalry loses speed

Eventually:
- cavalry either becomes engaged or exits the formation

This creates the feeling of mass without rigid collision.

---

### 29. Ranged formations

Ranged units should still use formations.

A bow formation:

```text
BBBBBBBB
BBBBBBBB
BBBBBBBB
```

should have:
- frontage
- depth
- facing
- formation slots

But ranged units should generally avoid unnecessary melee contact.

A bow formation receiving a Move order should not automatically stop because an enemy is nearby.

An Attack-Move should allow it to:
- advance
- acquire targets
- stop/slow as necessary
- fire
- continue depending on its configured behaviour

When a non-ranged enemy gets into weapon reach, that changes. The soldiers in reach do not fire, and the formation anchor walks directly away from the attacker until the whole army is clear (plus a short gap). Friendly slots stay with the anchor, so the block retreats together instead of scattering. The player's order is still stored and is followed again after the contact breaks.

---

### 30. Formation-level versus unit-level AI

Use two levels of behaviour.

#### Formation controller

Responsible for:
- destination
- formation shape
- width/depth
- facing
- formation slots
- movement speed
- overall combat order

#### Individual unit controller

Responsible for:
- moving toward its slot
- local avoidance
- target selection
- attack execution
- animation
- local combat reaction

The individual unit should **not independently decide to completely abandon the formation** unless the formation/controller explicitly allows it.

---

### 31. Recommended priority hierarchy

When deciding what a unit should do, use approximately:

```text
1. Explicit player order
2. Formation requirements
3. Combat objective
4. Local avoidance
5. Opportunistic autonomous behaviour
```

For example, if an individual soldier wants to chase an enemy but doing so would leave its formation, the formation controller should normally prevent the chase.

This is especially important for Total War-style battles.

---

### 33. Core design target

The desired battlefield should visually and mechanically resemble:

```text
                 ARCHERS
        ███████████████████
                 ↓
                 ↓

       SPEARMEN       SWORDSMEN
       ███████         ███████
       ███████         ███████
       ███████         ███████

                         ↓
                    CAVALRY
                   █████████
                      ↓
                      ↓
                  CHARGE!
```

The important emergent behaviour is:

- formations maintain shape
- formations can change width/depth
- friendly units can reorganise without getting stuck
- enemy formations resist each other
- melee creates battle lines
- deep formations absorb pressure
- shallow formations provide frontage
- cavalry uses speed and impact rather than permanent collision damage
- spears provide an anti-cavalry role
- ranged units remain mobile and avoid unnecessary melee
- player orders remain authoritative

The objective is **not** to simulate every individual soldier physically. The objective is to create the **tactical appearance and consequences of massed formations** with stable, responsive RTS controls.

---

### 34. NPC and monster units

The game also contains **NPC/monster units**, such as dragons and other creatures.

These units are not controlled through the normal player formation system.

Their default behaviour is proximity-based:

> If an appropriate enemy comes close enough, the NPC can decide to attack it.

Examples:
- dragon
- large monster
- other autonomous creatures

#### Important distinction

NPCs should still use the same underlying concepts for:

- movement
- target detection
- attack range
- attack execution
- local avoidance
- enemy/friendly identification

But they do **not** need to follow player formation orders.

Their high-level behaviour can be:

```text
IDLE
  ↓
Detect enemy within aggro/attack range
  ↓
Choose target
  ↓
Approach / attack
  ↓
Target leaves range or dies
  ↓
Reassess
```

#### NPC target detection

NPCs should have configurable parameters such as:

```text
aggro_range
attack_range
preferred_target_types
pursuit_range
attack_cooldown
```

The exact parameters depend on the creature.

A dragon might:
- detect units at a relatively large distance
- attack multiple nearby units
- use area attacks
- attack both infantry and cavalry
- ignore formation rules

A smaller monster might:
- detect enemies at shorter range
- select one nearby target
- fight primarily in melee

#### NPCs and formations

NPCs should interact with formations as **enemy units**, but they should not themselves be forced into formation slots.

For example:

```text
PLAYER FORMATION
████████████
████████████
████████████

        ↓

      DRAGON
        🐉
```

The formation should react according to its normal combat rules, while the dragon independently chooses targets.

#### NPCs and movement

NPCs should not be treated as a special exception in the low-level movement system.

Instead:

```text
NPC AI
  ↓
Movement target
  ↓
Movement controller
  ↓
Local avoidance
```

This allows monsters to use the same movement infrastructure as player units while having completely different high-level decision-making.

#### NPCs and player commands

NPCs are not controlled by player commands unless a specific game mechanic later allows this.

Do not add formation-specific logic to the generic unit movement system merely because NPCs exist.

Keep:

```text
Player-controlled formation AI
```

and:

```text
NPC autonomous AI
```

as separate high-level decision layers sharing lower-level movement/combat functionality.
