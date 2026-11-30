# Backlog

Open work only. Nothing here is approved until it is picked up. Status stays **Discuss** until then. When an item is picked up, set **Status** to `In progress`, then remove it in the same change as the work. Run `./scripts/ci/check.sh` before that.

What the code does today: [architecture.md](architecture.md). What is explicitly not built: [architecture.md](architecture.md#not-yet-implemented).

Implemented N-space transit, hazards, and per-N backdrops are documented in [n-space.md](../content/n-space.md) (flux, folds, shards, ascidian scan/sting/shed/fold/terrain flow). Do not edit frozen setting files for backlog items unless the request explicitly asks for setting-doc changes.

Content features F3, F10, and F2 stay in the feature table; entity spawn registration and the traffic query split are landed (F3 desk and F10 escape-hook wiring are landed). November 2026 refactoring items R2–R15 are closed.

## Bugs

| ID | Area | Sev | Desc |
|----|------|-----|------|
|B6 | missions | med | bounty target "run away" behaviour isn't fun, should be reworked |
|B2|systems|med|Titania needs rings per the habitat lore|
|B1|sound|high|missing unspace3.ogg|
|B3|missions|high|volatile translations picked up in the sector should be available at the translation beacon|
|B4|catalog|med|Redundancy in labels/name/etc across habitats, interactables, worlds. (e.g. "label": "ACB1 Station",)|
|B5|tools|med|bgremove tool: use APIs which work better, also include an XCF layer with the original size image|
|B7|system|med|remove the all-system-hex boundary thingy|
|B8|unspace|med|shards hitting the ship have no impact or no animation/sound effect|
|B9|missions|med|scan missions should list the exact object to scan|
|B10|systems|high|ice giant rendering should be as a gas giant, not an icy texture|
|B11|ui|med|bar 'buy a round' buttons should disable|
|B12|ui|med|waypoint/pointers should not render under other UI elements, move them closer if occluded|
|B13|ui|med|in flight message ticker should move down if there is not an in system news ticker under it|
|B14|systems|high|Tartarus has no planet rendered.|

## Features

| ID | Area | Sev | Desc |
|----|------|-----|------|
|F3|gameplay|med|Plotlines: authored arc content in `plotlines.json` now that desk wiring is landed|
|F9|modules|med|Scatter cannon: tighten the spread and increase the range a bit|
|F10|npc|med|NPC pilots to use hyperdrives if equipped (escape notification is in gameplay)|
|F1|art|low|irregularly shaped planet renderer (for comets, KBOs, etc)|
|F2|systems|med|asteroid/debris placement around maps and vectors (entity spawn registration is landed)|
|F4|gameplay|med|In-system interactables: always draw the octagon when in interactable range|
|F5|ui|med|ship info dialog ('i' hotkey) is unusable|
|F6|ui|low|Achievements (e.g. buy a round in every bar)|
|F7|systems|med|procedural starfield background|
|F11|ui|low|tutorial mode|
|F12|systems|med|more than just 1 surface hab in bigger locations like New Ceres|
|F13|systems|med|corporate offices around the minor habitats|
|F14|gameplay|low|financial engineering options at some corporate offices - micro loans|

## Addenda

### Unused celebrity pilot and ship names

Cuno - Doomed Commercial Venture
The Accountant
Public Enemy
Xenocyte
Marty - Easy Street
Sledge
Lunchbox
Zenith
Synergy

Ladbroke Grove
Long On Gravitas
Paper Tiger
Any Given Sunday
No Future
Unfinished Business
Kodak Moment
Glory to Arstotzka
Tannhäuser Gate
Nothing Personal
Terms and Conditions
Unscheduled Maintenance
No Fixed Solution
End All Wars
A Distant Memory
No Quarter
Second Chance
Bad Habit
One More Time
Critical Path
Zero Defects
Southern Cross
Floating Capital
Cash Position


