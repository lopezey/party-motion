# Party Motion

Party Motion is a local multiplayer party game built around phone movement. The game runs a shared screen, while each player joins from a mobile browser and uses their phone's motion controls to control the game.

Live phone controller: [party.citradox.com](https://party.citradox.com)

## Current prototype

- A Godot host application for a shared screen
- Browser-based phone controllers with accelerometer and gyroscope input
- QR-code and six-character room joining
- Ten minigames and a lobby game picker
- A permanent Cloudflare Worker relay and Durable Object room service
- A local Node.js relay for development

The desktop host remains the authority for game state and scoring. Phones send motion data and party commands.

## What was built at each milestone

### Milestone 1 · Proposal (September 2026)

- Pitched a party game where phones are motion controllers and one shared screen shows the game.
- Made concept mockups of a game library, a tilt racer and a balance game, and a first browser prototype to check that phone tilt could be read over the web.
- Moved the host to Godot and put a permanent relay on Cloudflare at `party.citradox.com`, so players join with a QR code or a six-character room code and nothing to install.

### Milestone 2 · Implementation plan (October 2026)

- Reorganized the repository into `controller/`, `godot/`, `worker/` and `server/`.
- Built the lobby (player slots, room code, QR code) and the first real minigame, **Motion Munch**: tilt to steer your slime and eat snacks.
- Added a persistent party session: the first phone to join becomes the party leader, and leadership passes to another phone if the leader disconnects.

### Milestone 3 · Prototype (early November 2026)

- Tuned the motion controls: calibration at a comfortable angle, smoothing and dead zones.
- Added **Shake Sprint** (shake to race) and a two-game party flow with round results, crowns and final standings.
- Added **Slime Balance** (tilt left/right to stay inside a moving zone).

### Milestone 4 · Final implementation (November–December 2026)

- Added seven more games, each built around one motion and one textbook design guideline, for ten in total.
- A **game picker** in the lobby: four games are picked at random, and clicking illustrated tiles changes the lineup and order.
- Every game now opens on an intro card with a looping "how to hold your phone" demo, the rules, and a ready row. Each player taps **Ready** on their phone; the countdown starts when everyone is in, and the leader can still start anyway.
- A host character comments in speech bubbles in the lobby, intros and results.
- New look: sticker-style panels, an animated fluid background on the TV and phones, slime avatars that blink, chomp and wear the leader's crown, and an animated podium.
- Sound effects, phone vibration on countdown, GO and scoring, and up to eight players per room.
- Headless Godot tests for each game and the party flow, plus Node tests for the relay.

Milestone 4 write-ups: [reflection](docs/milestone-4/reflection.md) · [usability report](docs/milestone-4/usability-report.md) · [video plan](docs/milestone-4/video-plan.md)

## How it works

```text
Player phones
  browser motion sensors
         │
         │ HTTPS + WebSocket
         ▼
Cloudflare Worker at party.citradox.com
  static controller site + one Durable Object per room
         │
         │ WebSocket
         ▼
Godot host
  lobby + minigames + scoring + shared display
```

## Project layout

```text
party-motion/
├── controller/             Phone website frontend
│   ├── index.html          Page structure
│   ├── styles.css          Visual design and responsive layout
│   └── app.js              Joining, sensors, leader UI, and WebSocket client
├── godot/                  Shared-screen game
│   ├── project.godot       Godot project configuration
│   ├── main.tscn           Editable UI and minigame screen nodes
│   ├── scenes/             Reusable player tokens, rows, and reactor visuals
│   ├── assets/             Player, treasure, and reactor artwork
│   └── scripts/            Gameplay, relay client, and Inspector game definitions
├── worker/
│   └── index.mjs           Production Cloudflare Worker and Durable Object relay
├── server/
│   ├── src/                Local Node.js relay
│   └── test/               Node relay tests
├── wrangler.jsonc          Cloudflare deployment configuration
└── package.json            Development scripts and dependencies
```

If you are changing the public website, start in `controller/`. If you are changing gameplay or the shared-screen interface, start in `godot/`. If you are changing rooms, connections, or authorization, inspect `worker/index.mjs`. Keep the local relay behavior in sync where appropriate.

## Edit the game in Godot

Open `main.tscn` and select the **2D** workspace. The Scene tree now contains the actual interface:

- **Sidebar**: title, room code, join URL, QR display, and primary button. Select a node to edit its text, position, size, or theme overrides.
- **Arena**: Lobby, Tutorial, TiltTreasure, ShakeSprint, ReactorSpin, and Standings. Use the visibility eye beside Lobby to hide it, then enable the screen you want to work on. The running game chooses the screen automatically.
- **GameDefinitions**: select a round to change its title, instructions, verb, and goal in the Inspector. These values feed both the shared display and phone controllers.
- **Main**: edit relay URL, round duration, movement speed, player radius, and the reusable player scene references in the Inspector.

Open the scenes in `godot/scenes/` to edit the player token, player row, race-row preview, or reactor. The game instantiates those saved scenes for joined players. Example instances named **PreviewPlayer** show these visuals in the editor and are removed at runtime; make reusable visual changes in the source scenes. Scripts still handle motion input, networking, scoring, and screen state.

To check the scene flow without phones:

```powershell
godot --headless --path godot --script res://tests/scene_smoke.gd
```

## Requirements

- Node.js 20 or newer
- npm
- Godot 4.7 or newer
- A modern iPhone or Android phone with motion sensors

## Run the current production-backed game

The Godot project uses `https://party.citradox.com` by default, so no local web server is required for a normal playtest.

1. Open `godot/project.godot` in Godot.
2. Run the project.
3. Select **Create Room** on the shared screen.
4. Scan the QR code with each phone or visit the displayed URL.
5. Allow motion access and calibrate the phone when prompted.
6. The first phone to join receives the party-leader controls.

Refresh an already-open phone page after deploying controller changes so it loads the newest frontend assets.

## Local development

Install dependencies:

```powershell
npm install
```

Start the local Node relay:

```powershell
npm start
```

Then point Godot to it before launching Godot from the same terminal:

```powershell
$env:PARTY_RELAY_URL = "http://localhost:8787"
godot --path godot
```

Open `http://localhost:8787/?room=ROOMCODE` to test the controller on the same computer. Mouse or touch dragging can simulate tilt for basic UI testing.

Real phone motion testing requires a secure HTTPS origin because mobile browsers restrict motion sensors on insecure pages. The production Cloudflare deployment already provides HTTPS. If testing a local relay from a physical phone, use an HTTPS tunnel that supports WebSocket upgrades and set both the relay's public URL and Godot's relay URL accordingly.

```powershell
$env:PUBLIC_URL = "https://your-tunnel.example"
npm start
```

In a second terminal:

```powershell
$env:PARTY_RELAY_URL = "https://your-tunnel.example"
godot --path godot
```

## Cloudflare development and deployment

The production service is configured in `wrangler.jsonc`. It serves the files in `controller/`, handles REST and WebSocket routes in `worker/index.mjs`, and stores each active room in a Durable Object.

Run the Workers version locally:

```powershell
npm run cf:dev
```

Deploy the current branch:

```powershell
npm run deploy
```

Deployment updates the live controller and relay at `party.citradox.com`. Only deploy reviewed changes: active rooms can be interrupted by relay changes, and frontend changes become public immediately.

