# Hostile Work Environment: Office Rumble

The current project is a first-person office arena brawler built for **Godot 4.7.1, Forward+**, using Jolt physics. The default scene is `res://remake/Rumble.tscn`. Join the dedicated server, with up to eight employees in a timed free-for-all.

This is an implemented, playable remake under development, not a final commercial release. See [GAME.md](GAME.md) for the current rules, weapon statistics, networking model, and architecture. The older game remains in the repository for manual use; it is not the default.

### Office furnishing art

Aim at a book spine and press **Interact** (E by default) to pull out that book.
Aim at the shelf frame to carry and throw the case with its remaining books.
Cubicle panels, stall doors and partitions, counters, framed charts,
outlets, mirrors, and light fixtures use the same grab and throw controls.
Clients and dedicated servers must use the same protocol; the current protocol is 42.

Both floors use the ground-floor **02 / Accounts** workstation as their visual reference.
[Tour the cubicles, conference room, café, washroom, lounge, and Design office](docs/office-art/arena-tour.jpg).
Compare the [intact reference bay](docs/office-art/accounts-intact.png)
with [both desk drawers removed](docs/office-art/accounts-dismantled.png) from
the same player-height camera. Reproduce the pair using `tests/room_capture.gd -- --accounts`.

[View the 23-model catalog](docs/office-art/furnishings.png). Each model uses original
pixel textures and individually capped parts. The same component geometry is
used on the floor, in hand, and in flight. Collision and removal order come from
`remake/weapon_catalog.gd`; `remake/office_art.gd` builds the shared render meshes.

To edit in Blender, export one textured GLB per furnishing. The direct children
of each model root are named for the detachable parts, in removal order. Run
with a graphics renderer so Godot can read back the imported textures:

```bash
godot --path . --script tools/export_office_models.gd -- /absolute/path/to/office-models
```

`tools/generate_office_atlas.py` rebuilds the checked-in textures using Python
and Pillow. `tools/office_gallery.gd` renders the catalog from the playable models.

## Run

Play at **https://hostileworkenvironmentgame.com** and select **Join game**. No download is required. Browser and native players share the same public match.

On a phone, turn it sideways for more room. Use the left **Move** stick to walk (push to the edge to sprint) and the right **Look** stick to turn. Release either stick to stop that action. Tap **Grab** to pick up or drop an item. With throwable furniture, tap **Throw** for a quick throw or hold it to charge and release to throw. During desk setup, use **Look** to face the monitor and tap **Grab** to use it.

[Doris's Junk Yard](docs/office-art/doris-junkyard.jpg) is available in the map vote. Start a dedicated server there with `godot --headless --path . -- --dedicated-server --junkyard`. When Doris calls for the crane key, head to the dispatch trailer.

Vote for **Focus Group** or start there with `godot --headless --path . -- --dedicated-server --focus-group`. Every round shuffles all five scenarios before repeating. Jump between palm islands, dodge the suspended disco ball when it drops, raid the Reaper’s bone pit, or climb the ring stairs and throw an audience chair at the boxer. In the ’90s Play Place, jump on the inflatable, climb the block castle and ride its slide into a pit of throwable balls. Watch for the oversized crawling baby. Each boss has 300 HP and is worth three kills. Reduced Flashes keeps the disco panels steady. Between scenarios, combat continues through the 10-second **Next Idea in:** countdown.

Select **Join game** on the [title screen](docs/office-art/title-screen.jpg) to connect to the public server. To join a different dedicated server, use `--join` as shown below.

In a desktop browser, click inside the waiting room or arena when you see **Click to look around**. That click captures the mouse for unrestricted turning; it won't fire or throw.

In a match, the equipment diagram shows the actual pieces still attached. The
peach-colored piece goes next: [holding the desk](docs/office-art/desk-held.jpg)
and [after throwing its drawer](docs/office-art/desk-throw.jpg). Hold the review
binding (Tab by default) for scores and a reminder of your controls.

Open the project in Godot 4.7.1 and run the project, or launch from the repository root:

```bash
godot --path .
godot --path . res://remake/Rumble.tscn -- --join=127.0.0.1 --port=7777
```

### Dedicated Server

```bash
godot --headless --path . res://remake/Rumble.tscn -- --dedicated-server --port=7777
```

A dedicated server waits for its first human before starting the desk countdown. The last human leaving ends the match; the next arrival starts fresh. While humans are present, bots fill the roster to five: two humans get three bots; five or more humans get none.

Server and clients must use the same remake build. Allow the selected UDP port through the server firewall and forward it on the router for inbound internet connections. Replace `127.0.0.1` with the server's reachable address when joining from another machine. There is no matchmaking, relay, or automatic NAT traversal. The remake reads `--port` but does not implement the legacy `--bind` argument.

### Production deployment

The Debian game server pulls `master` every 30 seconds. It exports the Linux server and browser client together, switches `/opt/hwe/current` to that release, and restarts the game. A failed export leaves the live release alone. If either game listener fails to start, the updater restores the previous release.

To provision a Debian x86-64 host, point `hostileworkenvironmentgame.com` at it, allow inbound TCP 80/443 and UDP 7777 at the provider firewall, copy `deploy/` there, and run `sudo bash deploy/setup-debian.sh`. Re-run setup for changes to Caddy, the updater, or systemd units. Caddy serves `/opt/hwe/current/web` over HTTPS and proxies `/game` to the dedicated server's loopback WebSocket listener on port 7778. Native clients still use ENet on UDP 7777.

For a local cross-play regression test, run `python3 tools/run_remake_dedicated.py --cross-play` after importing the project. This joins an ENet client and a WebSocket client to one server and checks roster agreement, shared physics, and disconnects.

On the host, use `readlink /opt/hwe/current` to see the deployed revision, `journalctl -u hwe.service` for game logs, or `sudo systemctl start hwe-update.service` to check for an update immediately. Deployment logs are in `journalctl -u hwe-update.service`.


## Play

- Before each four-minute round, **Morning Brief** gives you 45 seconds in your cubicle chair. The physical desk clock shows the countdown. Use the CRT for loadouts, cosmetics, and optional voting on the next map, or pick up desk props to mess around with coworkers.
- Face your monitor and press **Interact** to use it. **Slacquer → #general** opens first; **Powerups** lets you spend your two credits. **Esc / B** returns to free look and keeps your draft. At zero you stand beside your chair. Late arrivals during regulation spawn on the main floor; after the recap everyone returns to their desks.
- One KO earns one point. A positive tied lead at time expiry triggers up to thirty seconds of overtime: take the outright lead to win. A remaining tie is a draw.
- Players are always physical: eleven rigid bodies and ten limited joints form a force-driven active ragdoll. A KO disables its motors for three seconds, then resets the same bodies, not a separate corpse.
- Every throw detaches the next authored piece at its actual physical source pose with inherited point velocity. A quick tap throws immediately; holding left mouse for 0.15 seconds starts a charge, and release throws at up to full power 0.5 seconds later. A tap that lands during recovery queues one normal throw. Hold right mouse for a slightly zoomed aiming view; release to return to hip throwing. Full-size rigid-body projectiles tumble, bounce, and remain as recoverable, disarmed debris when resting, with a 25-second lifetime. Holding Attack with any keyboard sprays its keys one at a time; the empty carcass throws normally.
- Grab office furnishings and landscaping from 438 authored assemblies. Your hands and carried items stop you from walking into walls or furniture and stay visible on contact. You can run over spent debris and still pick it up. Dropping releases the same object under gravity when there is room.
- Shove nearby rivals at close range.
- The unkillable Floor Manager patrols during rounds and sweeps up settled dropped furniture and disarmed debris, leaving objectives and reserved power tools available.
- The circular top-right minimap appears only while Security Camera Access is active and shows the current floor's authored walls, partitions, and large furnishings, plus your facing and fresh security-camera pings.
- Consecutive KOs bank server-authoritative rewards at 3, 6, 9, and 12 kills: Paperwork Airstrike, Security Camera Access, Human Resource Firing, and the M16 Active Shooter. A KO resets the victim's streak.
- Banked rewards fill icons in the bottom-right ability bar. `F` activates the highest banked reward first, so a later 6-kill reward must be used before an earlier 3-kill reward; left mouse still detonates a plane in flight.
- With empty hands, aim at a nearby employee and hold **Interact** to grapple. Tap **Attack** to punch and release **Interact** to let go. If grabbed, hold **Break free** for one second to escape.
- Scoreboards show score and deaths. Supplies replenish during the match.

### Roof Access

After one minute of combat with players in the round, everyone sees **ROOF ACCESS REVEALED**. Find the glowing **Roof Access** door and the oversized glowing **Helicopter Key** inside. The door can appear on walls, cubicles, floors, ceilings, or stairs; consecutive rounds use different surface types and key locations. Interact to enter the stairwell. While carrying the key, you can throw it for one 50-damage hit and recover it, but can't drop it or grab something else.

Bring the key to the rooftop gunship and interact to take the pilot’s seat. **WASD** (left stick on controller) moves relative to where you’re looking, with a short delay when changing direction. Hold **Space to climb** or **Ctrl to descend** (**A / B** on controller). Release the controls to brake and hover. Aim with the mouse or right stick; the sight stays level when the helicopter banks, and looking down moves the view past the dashboard. **Left click** fires the left pod and **right click** fires the right pod (right and left triggers on controller). Each pod reloads independently in 3.2 seconds. The bottom-left HUD shows the airframe’s **250 HP** while you’re piloting and switches back to your player HP on exit. Land before exiting.

The helicopter can bump into walls and land hard without taking damage. Only thrown objects damage it. Missiles open holes in office walls, the roof, and the slab between the two stories. A floor panel can be hit from above or below; once it’s gone, players and loose objects can pass through the opening until the next round.

[In-game cockpit view](docs/office-art/gunship-cockpit.jpg)

Jump off the roof to fight in the grounds, then return through the **Main Entrance** and reception lobby stairs.

## Controls

Default controller labels use the Xbox/Godot convention; physical labels vary by controller.

| Action | Keyboard / Mouse | Controller |
| --- | --- | --- |
| Move | `WASD` | Left stick |
| Look | Mouse | Right stick |
| Sprint | `Shift` | Left-stick click |
| Jump | `Space` | A |
| Break free / Descend | `Ctrl` | B |
| Grab / drop / swap / enter door / board or exit helicopter | `E` | X |
| Tap to throw / hold 0.15 s then charge, release to throw / fire the helicopter’s left pod | Left mouse | Right trigger |
| Activate killstreak (otherwise shove) | `F` | Right shoulder |
| Hold to aim / fire the helicopter’s right pod | Right mouse | Left trigger |
| Shove fallback | Left mouse when empty-handed | Right shoulder when no streak is banked |
| Hold review | `Tab` | Back / View |
| Menu | `Esc` | Start / Menu |

Settings provides separate keyboard/mouse and controller rebinding for gameplay actions, conflict rejection, and restore defaults. Right-stick look is read directly and is not remappable through that action UI; there is no dedicated controller-look sensitivity setting. Start opens the menu. The `shove` binding is contextual: `F` / right shoulder activates the highest banked killstreak, then drives its active plane, M16, or HR marking; with nothing banked or active it shoves. With empty hands, `attack` grapples a nearby employee, while `shove` punches or falls back to the usual shove. Gameplay hints reflect current bindings; the HUD identifies the next piece, remaining count, and active reward.

Settings apply locally and persist in `user://session_settings.cfg`: mouse sensitivity, FOV, master/SFX/ambience volumes, reduced motion, reduced flashes, toggle sprint, player name, and bindings. Opening the menu or losing focus releases the cursor and cancels charging; the match keeps running.

## Validation

These commands describe available checks, not a claim that this documentation update ran or passed them. Use a Godot 4.7.1 executable on `PATH`; the Python runners also accept `--godot /path/to/godot` or the `GODOT` environment variable.

```bash
godot --headless --editor --path . --quit
python3 tools/run_physics_tests.py
python3 tools/run_physics_tests.py actor furniture projectiles replication minimap killstreaks --verbose
python3 tools/run_remake_dedicated.py --clients 8
```

Rendered input integration can also be checked with `python3 tools/run_remake_input.py` on an active Linux display. The wrapper isolates settings so the test cannot overwrite your controls.

The primary runner runs the catalog, actor, furniture, projectile, keyboard, integration, navigation, replication, minimap geometry, floor manager, killstreak, visual-feedback, hit/block feedback, Atrium-surface, and roof suites. It isolates settings, bounds process lifetimes, and requires a zero exit, the expected pass marker, and no Godot errors. The dedicated runner checks protocol rejection, physical-state replication/lifecycle, killstreak snapshot state, and rosters with up to eight real client processes.

`tools/run_remake_tests.py` and older component/gameplay/drop/endurance checks are retained historical tests of retired kinematic contracts, not the primary acceptance suite or a promised passing command. Isolated joint-stress checks and sampled timing/RSS describe only those scenarios, not eight-human balance, WAN reliability, or commercial performance.

### Rendered Capture

With an active graphical display (`DISPLAY` set to your actual Linux display) and `/tmp/opencode` available; do not use `--headless`:

```bash
godot --path . --script res://tests/remake_capture.gd
godot --path . --script res://tests/remake_capture.gd -- --compact
godot --path . --script res://tests/room_capture.gd
godot --path . --script res://tests/room_capture.gd -- --departments
godot --path . --script res://tests/component_capture.gd
```

The capture script writes lobby, gameplay, upper-floor, standings, and results PNGs to `/tmp/opencode/remake-*.png`; compact captures use an `-800x600` suffix. These are staged views, not gameplay benchmarks. For a display that only supports the compatibility renderer, add `--rendering-method gl_compatibility`; that fallback does not validate the current Forward+ presentation.

Room captures write `/tmp/opencode/component-room-*.png` for the restroom, conference room, upper lounge, toilet, workstation, and optional upper departments. Component captures write `/tmp/opencode/components-*.png` for staged assembly/throw views and rendered checks.

Manual playtesting is still needed for movement and aiming feel, physical controller input/rebinding, menu focus, audio balance/spatial cues, and real network latency, jitter, and packet loss. Inspect both full-size and compact UI and play complete rounds with humans on both floors.

### Custom Map Workshop

The separate custom-map editor starts with an empty map and saves drafts under
`user://custom_maps/`. It does not load or overwrite The Atrium's layout. Open
it from the main menu's **Map Editor** button; use **Back to Main Menu** in the
editor to return to the game lobby.

Open `tools/MapWorkshop.tscn` in Godot and run the current scene, or launch it
from the repository root:

```bash
godot --path . res://tools/MapWorkshop.tscn
```

The overhead plan gets the larger pane, with a live 3D view beside it. Choose a
prop or structure type, then drag its labeled button onto either view, or click
the plan to place it. Drag plan markers to move them; changes appear in the 3D
view as you edit. Items snap to a half-metre grid. Select a marker before using
**Rotate** or **Delete**. **Undo / Redo** and Ctrl+Z / Ctrl+Y revert edits.
Choose a floor from **Floor to edit**. **Show other floors** overlays the
remaining levels as faded markers for alignment; only the selected level is
editable. Add a staircase between each pair of floors. **Expand 3D Preview**
enlarges the live view. **Validate Map** checks map bounds, fixture overlaps,
stair connections, and the minimum of two combat spawns. Teal markers show the
eight setup and map-voting workstations included in every published map.
**Save As** and **Load Another Map** use independent
custom-map files in the Godot user data directory; Ctrl+S saves the current
draft.

Run the headless 3D-preview smoke test with
`godot --headless --path . --script res://tests/map_workshop_preview.gd`.

**Publish Map File** writes a validated `.cfg` file to
`user://custom_maps/published/`; it will not overwrite an existing published
filename. Copy that file into the dedicated server's
`user://custom_maps/published/` directory, then restart the server. Published
maps are loaded by the server, sent to joining clients, built as playable
three-floor arenas, and added to the setup map ballot. Clients do not need a
local copy of the map file; the editor does not upload files to the server.

Run the focused schema, file-round-trip, ballot, and runtime-arena test with
`godot --headless --path . --script res://tests/custom_map_library.gd`.

### The Atrium Blockout Workshop

Open `tools/AnnexWorkshop.tscn` and run the current scene in Godot, or run `godot --path . res://tools/AnnexWorkshop.tscn`. The workshop is a local authoring tool; multiplayer matches never load it. When a saved layout exists, the workshop opens it, otherwise it starts from the current Atrium design. Matches build The Atrium from the bundled `remake/annex_layout.cfg`, which ships in exports so hosts, clients, and dedicated servers get identical fixtures and pickup order.

The overhead plan shows walls, doors, stairs, and half-walls. Select a prop type and click an open spot to place it on the half-metre grid. Drag markers to move them, or use **Rotate** and **Delete** on the selection. **Level** switches between the ground floor and the mezzanine decks. **Fresh Layout** restores the current Atrium design without touching your saved file, and **Reset to Saved** returns to the layout that was loaded when the workshop opened. **Save Layout** writes `user://annex_layout.cfg`; **Save As** writes a different file so the original layout is never overwritten. **Validate** rebuilds the map and reports fixture overlaps, structure collisions, blocked combat routes, and broken stair chains.

**Walk Editor** enters a first-person walkthrough of the edited map. Click to capture the mouse, then use WASD, Shift to sprint, and Space to jump. Aim at a fixture or structure piece and press **Q** (or right-click) to select it, **E** (or left-click) to pick it up and drop it where you are looking, **R** to rotate a quarter turn, and **Delete** to remove it. **G** places the type chosen with **Tab**, and **+/-** changes the carry distance. **Ctrl+Z / Ctrl+Y** undo and redo, **Ctrl+S** saves, **Ctrl+Shift+S** opens Save As, **F5** resets to the saved layout, **H** toggles the control list, and **Esc** returns to the plan.

Turn on **Edit Walls & Rails** in the plan to select walls, rails, and mezzanine half-walls; gallery decks and straight stair runs are editable in the walk editor as well. Drag to move a section, use **Rotate** for a quarter turn, or use **Delete** to remove it. Older saves still load with their original straight galleries and stairs, and their stairs are upgraded to editable pieces without changing the geometry. Use `-- --atrium` to start the game on The Atrium.

## Current Limits

Loose furnishings use compound rigid-body collision; toilet lids, fridge doors, cabinet doors, and copier lids have limited hinges, desk drawers have limited sliders, and chair bases swivel on vertical hinges. Missiles can remove authored exterior wall sections; floors, stairs, and interior structures remain fixed. Physical collisions can move bodies; ordinary furniture contacts do not automatically cause health damage.

The limits are 64 flying/debris pieces and 32 runtime pickup assemblies, including held starters and space reserved for roof objectives and helicopter wreckage. Ordinary runtime pickups expire only when unheld, sleeping, and past their 60-second deadline. Originals restock only when unavailable, at a clear home pose; blocked returns retry after two seconds. Global restocks skip existing active assemblies rather than repairing them.

Protocol 37 requires matching client and server builds. The local camera predicts ground movement, air strafing, and jumps between server updates. A ready throw shows the component leaving the hand immediately; the server confirms the release and decides impacts and damage. Other players and furniture use interpolated physical replicas.

To measure the controls locally, run `godot --headless --path . --script tests/physics_integration.gd -- --controls-bench`. The eight-actor fixture reports sprint stopping distance, strafe-jump height, frame intervals, and sampled physics times with debris in the lane. For networked throw handoff, `python tools/run_remake_dedicated.py --clients 8 --impaired` adds roughly 80 ms round-trip latency and 2% packet loss.

Player/combat snapshots target 20 Hz on unreliable channel 3, bounded to 262144 decoded bytes and 64 datagrams per frame. Data fragments are 960 bytes; an optional 962-byte XOR parity datagram recovers one lost fragment without retransmission. Authored furniture is sent in independent compressed batches so stale or lost batches do not stall player motion. Snapshots include killstreaks, active planes, minions, the Floor Manager, and roof access; camera pings use reliable targeted RPCs.

Active-ragdoll balance/locomotion, furniture mass and joint tuning, and fast rotating/thin-body CCD and contact-query edge cases remain risks. There is no rollback, lag compensation, replay, progression, matchmaking, or relay. Bot skill is randomized, not user-selected.

## Retained Legacy

[LEGACY.md](LEGACY.md) and [LEGACY_GAME.md](LEGACY_GAME.md) preserve the previous README and game document verbatim, including pre-existing local edits. Their feature descriptions and default-launch commands are historical, not instructions for the remake. In particular, the old README's `GAME.md` link now points to the remake spec; use `LEGACY_GAME.md` for the matching historical document.

To run the retained old game, explicitly select its scene rather than the new project default:

```bash
godot --path . res://Main.tscn
godot --path . res://Main.tscn -- --join=127.0.0.1
```

Likewise, insert `res://Main.tscn` before `--` when using historical legacy test/server flags. Legacy compatibility with the current engine and shared scripts needs separate validation.
