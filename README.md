# TX Ultimate Custom Firmware

Berry-based firmware for the Sonoff TX Ultimate smart switch panel, running on Tasmota. Provides a zone-based touch system, multi-layer LED rendering, configurable animations, and full Home Assistant integration via MQTT discovery.

---

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Repository Structure](#repository-structure)
- [Architecture](#architecture)
- [Source Files](#source-files)
- [Configuration Schema](#configuration-schema)
- [Touch Zone System](#touch-zone-system)
- [LED Rendering Pipeline](#led-rendering-pipeline)
- [Animation System](#animation-system)
- [MQTT Integration](#mqtt-integration)
- [Web UI](#web-ui)
- [Build System](#build-system)
- [Deployment](#deployment)
- [Known Limitations](#known-limitations)
- [Development Notes](#development-notes)

---

## Overview

The TX Ultimate is an ESP32-based touch switch panel with 10 touch channels, 28–32 WS2812 LEDs, and 1–4 physical relays. This firmware replaces the default Sonoff experience with a highly configurable system that runs as a Tasmota Berry application (`.tapp`).

**Hardware variants:**
- EU/86 — 28 LEDs
- US/120 — 32 LEDs

**Tasmota template:**
```json
{"NAME":"TX Ultimate 4","ARCH":"ESP32","GPIO":[0,0,0,0,0,3872,0,0,0,1376,0,0,0,225,224,3232,0,480,3200,227,0,0,3840,226,0,0,0,0,228,229,230,231,0,0,0,0],"FLAG":0,"BASE":1}
```

---

## Quick Start

1. Apply the Tasmota template above to an ESP32 `tasmota32` build with Berry scripting.
2. Build `txultimate.tapp` (see [Build System](#build-system)) and upload it under **Consoles -> Manage File System**.
3. Upload `src/txultimate.json` to the same place as `txultimate.json`. It is a starting configuration.
4. Restart the device and open `http://[device-ip]/txu`.

See [USERMANUAL.md](USERMANUAL.md) for configuration.

---

## Repository Structure

```
sonoff-tx-ultimate/
├── src/                        # All Berry source files
│   ├── autoexec.be             # Entry point — imports main
│   ├── main.be                 # Core driver (TXUltimate class)
│   ├── settings.be             # Config loader/saver (Settings class)
│   ├── helpers.be              # Shared utility module
│   ├── txu_touch.be            # Hardware touch protocol parser
│   ├── rendering.be            # Multi-layer LED compositor (Renderer class)
│   ├── animations.be           # Animation factory functions
│   ├── gui.be                  # GUI driver — the /txu route and page dispatch
│   ├── gui_main.be             # Main page + AJAX state/action endpoints
│   ├── gui_basic.be            # Basic settings page
│   ├── gui_zones.be            # Touch zones config page
│   ├── gui_multi.be            # Multi-touch config page
│   ├── gui_swipes.be           # Swipes config page
│   ├── gui_blueprints.be       # HA dimmer blueprints page and blueprint YAML
│   ├── gui_animations.be       # Animation presets config page
│   ├── gui_segments.be         # LED segments config page
│   └── txultimate.json         # Default config (excluded from .tapp package)
├── dist/                       # Build output (git-ignored)
│   └── txultimate.tapp         # Packaged application
├── local-only/                  # Git-ignored scratch space for a developer's own device files
├── build-tapp.ps1              # PowerShell build script
├── build-tapp.bat              # CMD wrapper for build script
├── README.md                   # This file
└── USERMANUAL.md               # End-user documentation
```

`txultimate.json` lives alongside the `.tapp` on the device filesystem and is intentionally excluded from the package so it survives upgrades. `src/txultimate.json` is the starting configuration to upload to a new device.

---

## Architecture

### Startup sequence

```
autoexec.be
  └─ import main
       ├─ TXUltimate.init()
       │    ├─ Settings()           — load txultimate.json
       │    ├─ TouchController()    — open UART serial to touch IC
       │    ├─ Renderer()           — init WS2812 LED strip
       │    ├─ create layers        — background, segments, power, tap, effects
       │    ├─ tasmota.add_driver() — register for Tasmota callbacks
       │    ├─ add_cmd TxuCleanup, subscribe segment /set topics
       │    └─ _publish_discovery() — retries until MQTT is connected
       └─ GUI.init()
            └─ tasmota.add_driver() — register web route handler
```

### Main loop (every 50ms)

```
TXUltimate.every_50ms()
  ├─ touch.poll()          — read UART, fire touch callbacks
  └─ renderer.render()     — update animation frames, diff, send to hardware
```

### Class hierarchy

| Class | File | Role |
|---|---|---|
| `TXUltimate : Driver` | `main.be` | Core driver — touch, relays, LEDs, MQTT |
| `GUI : Driver` | `gui.be` | Web UI driver — route registration |
| `TouchController` | `txu_touch.be` | UART serial protocol parser |
| `Renderer` | `rendering.be` | LED layer compositor |
| `Settings` | `settings.be` | JSON config load/save |
| `GUIMain` | `gui_main.be` | Main page and AJAX endpoints |
| `GUIBasic` | `gui_basic.be` | Basic settings page |
| `GUIZones` | `gui_zones.be` | Touch zones page |
| `GUIMulti` | `gui_multi.be` | Multi-touch page |
| `GUISwipes` | `gui_swipes.be` | Swipes page |
| `GUIBlueprints` | `gui_blueprints.be` | HA Dimmer Blueprints page and blueprint routes |
| `GUIAnimations` | `gui_animations.be` | Animation presets page |
| `GUISegments` | `gui_segments.be` | LED segments page |

---

## Source Files

### `autoexec.be`
Single line: `import main`. Tasmota executes this on boot, which triggers the entire initialisation chain.

---

### `main.be` — TXUltimate driver

The central hub. Implements the Tasmota `Driver` interface and orchestrates everything.

**Tasmota callbacks implemented:**
- `init()` — full system initialisation
- `every_50ms()` — main loop
- `set_power_handler()` — relay state changed → update LEDs and relay-linked segments
- `mqtt_data()` — handle incoming MQTT commands for segment lights
- `json_append()` — append segment states to Tasmota telemetry

**Key internal methods:**

| Method | Purpose |
|---|---|
| `_do_press(channel)` | Finger landed: stop the tap window so it cannot expire while the finger is down |
| `_do_release(channel, duration)` | Press released: hold if it reached the channel's shortest hold, otherwise a tap |
| `_do_hold(channel, duration)` | Fire the matching hold of each zone on the channel, except immediate holds that already fired |
| `_fire_holds(matches, duration)` | Relay actions and MQTT events for hold matches |
| `_hold_minimums(channel)`, `_hold_matches(channel, duration)` | Hold thresholds on a channel; holds that would fire for a duration, per `multi_zone_behavior` |
| `_update_hold_feedback()` | Called every 50 ms: shows the LEDs of the hold that would fire if the finger were released now |
| `_end_press()` | The open press ended: clear its hold LEDs and press state |
| `_do_multi()` | Multi-touch: a tap on `MULTI_CHANNEL` (11) through `_track_tap` |
| `_do_swipe_up/swipe_down(start, stop, duration)` | Handle swipes: relay actions, and an MQTT event with the swipe details |
| `_track_tap(channel)` | Accumulate taps into a sequence, evaluate zone contention |
| `_multi_zone()` | Multi-touch taps as a zone on channel 11 |
| `_get_contending_zones()` | Filter tap-enabled zones (including the multi-touch zone) where all tapped channels match |
| `_effective_max_taps(zones)` | Deepest tap depth across a set of zones |
| `_arm_tap_timer()` | (Re)start the tap window using the native Tasmota timer `txu_tap` |
| `_complete_tap_sequence()` | End the sequence: fire the counted taps (or play the cancel animation), then reset. Runs when the tap window expires and when a hold starts |
| `_tap_ambiguous()`, `_tap_matches()` | Taps that would fire now, per `multi_zone_behavior`; used for firing and LED feedback |
| `_fire_tap_sequence(immediate)` | Apply `multi_zone_behavior` to the contending zones, fire their tap at the current count (relay actions + MQTT event), either only the taps marked immediate or only the others; returns whether any tap matched |
| `_cancel_tap_sequence(enter_cooldown)` | Reset tap state, optionally enter cooldown |
| `_update_tap_leds()` | Update tap layer with what would fire now (replace or accumulate based on setting) |
| `_tap_led_mask()`, `_rebuild_tap_layer()` | Tap layer mask from all tap and hold LEDs; rebuilt after saving zones or multi-touch |
| `_smart_toggle_relays(relays)` | Multi-relay toggle with configurable mode |
| `_set_leds_from_power()` | Sync power layer with relay states |
| `_update_relay_linked_segments()` | Relay → segment state sync |
| `_set_light_state(name, state, sync_relays)` | Turn segment on/off, trigger animation, sync |
| `_set_segment_color(name, h, s, v, publish)` | Update HSV color for a segment |
| `_get_animation_callback(preset, mask)` | Resolve preset name to animation closure |
| `_publish_discovery()` | Retry loop — publishes all MQTT discovery + states when connected, then runs the discovery cleanup. Called at start-up and after saving zones or multi-touch |
| `_publish_event(event_name)` | Publish HA event discovery for one event |
| `_publish_light(id, name)` | Publish HA light discovery for a segment |
| `_publish_light_state(name, state)` | Publish current segment state to MQTT |
| `_discovery_topic_event(name)`, `_discovery_topic_light(segment)` | Build discovery topics; used for publishing and cleanup |
| `_cleanup_discovery(device_topic)` | Remove retained TX Ultimate discovery configs under `device_topic` that are no longer published |
| `_is_txu_discovery(payload)` | True if a discovery config names the TX Ultimate model |
| `_cmd_cleanup(payload)` | `TxuCleanup [topic]` console command |
| `_send_event(event_name, data)` | Fire a named MQTT event; `data` is an optional map of extra payload fields |
| `_event_names()` | All event names of the current config; used for discovery and cleanup |
| `_event_name_tap(zone, count)`, `_event_name_hold(zone, count)`, `_event_name_multi(count)`, `_event_name_swipe_up()`, `_event_name_swipe_down()` | Build each event name; used both when firing and for discovery so the names always match |

**Tap state variables:**

| Variable | Type | Description |
|---|---|---|
| `tap_count` | int | Number of taps accumulated in current sequence |
| `sequential_tap_channels` | list | Channel of each tap in sequence order |
| `tap_cooldown` | bool | Blocking state — ignore new taps |
| `contending_zones` | list | Zones still in contention for current sequence |

The tap window is not stored as a deadline. Each tap (re)starts a native Tasmota timer named `txu_tap`, and `_complete_tap_sequence()` runs when it expires. The window measures the gap between presses: a finger landing (`_do_press`) removes the timer, so it cannot expire during the press. The press then ends with a tap or multi-touch, which re-arms the window, with a hold, which first completes the sequence, or with a swipe, which cancels it. If that closing frame were lost, the sequence would stay open until the next tap. Do not compare `tasmota.millis()` values for this: the counter goes negative after about 24.8 days of uptime, which previously stopped tap timeouts from ever firing (see Development Notes).

---

### `settings.be` — Settings class

Loads and saves `txultimate.json`. All fields have explicit defaults — no `nil` values reach runtime code.

**Load priority:** JSON file → `_load_defaults()` (on any parse failure or if the file is missing). The defaults contain no zones, segments or animations, so the panel does nothing until a configuration is loaded. Start from `src/txultimate.json`.

**`config.find(key, default)`** is used throughout with explicit Berry nil-coalescing for keys where the JSON value may be null.

---

### `helpers.be` — utility module

Pure functions with no side effects, exported as a Berry module.

| Function | Description |
|---|---|
| `find_by(items, property, value)` | First dict in list where `item[property] == value` |
| `contains(items, value)` | List membership check |
| `pluck(items, property)` | Extract a property from each item |
| `flatten_unique(arrays)` | Flatten nested arrays, deduplicate |
| `parse_int_list(str)` | `"1,2,3"` → `[1, 2, 3]` |
| `join_list(arr)` | `[1, 2, 3]` → `"1,2,3"` |
| `sanitize_topic(str)` | Replace spaces with underscores for MQTT topic safety |
| `get_checkbox_values(name, count)` | Read all values of a multi-value form checkbox |
| `render_navigation(current)` | Render the web UI navigation HTML |
| `hex_to_rgb(hex)` | `"#rrggbb"` → `{r, g, b}` |
| `rgb_to_hsv(r, g, b)` | RGB 0–255 → HSV `{h:0-360, s:0-100, v:0-100}` |
| `hsv_to_rgb(h, s, v)` | HSV → RGB 0–255 |
| `rgb_to_hex(r, g, b)` | RGB 0–255 → `"#RRGGBB"` |
| `hsv_to_hex(h, s, v)` | HSV → `"#RRGGBB"` (convenience) |
| `byte_to_hex(val)` | Single byte → 2-char hex string |

---

### `txu_touch.be` — TouchController class

Reads the touch IC over UART (TX=19, RX=22, 115200 baud). The touch IC uses a framed binary protocol with `0xAA 0x55` header and CRC-16/CCITT-FALSE checksums.

**Frame layout:**

```
AA 55 | 01 02 | len | payload (len bytes) | crc (2 bytes, big endian)
```

`msg[2..3] == 01 02` marks a touch event; other frames are ignored. `msg[4]` is the payload length, and `msg[5]` is the first payload byte. The CRC covers everything between the header and the CRC itself. `_parse_message` ignores frames shorter than their length byte and does not check the CRC.

**Message decode (`_parse_message`):**

| `len` | Payload | Event |
|---|---|---|
| 2 | `00 CH` | Finger landed on channel `CH` (1–10) |
| 1 | `CH` (`01`–`0A`) | Press released on channel `CH`: a tap |
| 2 | `CH CH2` (`CH` ≠ `00`) | Press released between two adjacent channels: a tap on `CH` |
| 1 | `0B` | Multi-touch |
| 1 | `10 + CH` (`11`–`1A`) | Hardware hold on channel `CH` |
| 3 | `0C MM MM` | Swipe down |
| 3 | `0D MM MM` | Swipe up |

Behaviour observed on the device:

- Every press starts with a landing frame and ends with exactly one closing frame: a tap, multi-touch, hold or swipe.
- The tap frame arrives when the finger lifts, so the time between landing and tap is the press duration.
- The hardware hold is sent 5 s after landing while the finger is still down. No release frame follows, so a press of 5 s or longer always ends as a hardware hold.
- A multi-touch produces one landing frame (the first finger) and one `0B` frame, with no position. It has not been confirmed whether `0B` is sent when the fingers lift or when the second finger lands.
- The swipe frame arrives when the finger lifts, however slow the swipe. `MMMM` is a bitmask of the channels the finger covered, bit 0 = channel 1. The mask can have gaps (for example `0x02FF` for a full swipe that missed channel 9), so only its lowest and highest bits are used. A swipe down runs from the lowest channel to the highest, and a swipe up from the highest to the lowest.

**Press duration:** a landing frame stores `tasmota.millis()` in `press_time`, and every closing frame turns it into a duration (`now - press_time`, which stays correct across the `millis()` wrap) and clears it. If the landing frame was missed, the duration is `nil`. Frames are read every 50 ms, so durations are accurate to about 50 ms.

Multi-message frames are handled by `_split_55()` which scans from the end of the buffer for `AA55` headers. A frame split across two serial reads is lost.

Callbacks are registered with a fluent interface. `duration` is in ms since the finger landed, or `nil`:
```berry
self.touch
    .on_press(/channel -> ...)                  # finger landed
    .on_tap(/channel, duration -> ...)          # released on channel
    .on_hold(/channel, duration -> ...)         # hardware hold, duration about 5000
    .on_multi(/duration -> ...)
    .on_swipe_up(/start, stop, duration -> ...)   # start and stop are channels 1-10
    .on_swipe_down(/start, stop, duration -> ...)
```

The swipe length is `|start - stop| + 1`.

---

### `rendering.be` — Renderer class

Multi-layer LED compositor. Each layer holds an array of `led_count` hex color strings (`''` = transparent). Compositing is painter's algorithm: highest priority non-empty color per LED wins.

**Layers (highest to lowest priority):**

| Name | Priority | Purpose |
|---|---|---|
| `effects` | 200 | One-shot animations (startup, cancel) |
| `tap` | 100 | Tap sequence progress feedback |
| `power` | 30 | Relay on/off indicator LEDs |
| segment N | 21–(20+N) | Per-segment static color or animation |
| `background` | 0 | Static background fill |

**Key methods:**

| Method | Description |
|---|---|
| `create_layer(name, priority, mask)` | Create a named layer, optionally masked to specific LEDs |
| `set_layer(id, leds, color)` | Write a color to specific LEDs on a layer. A negative LED number `-n` clears LED n in the layer instead, so it shows what the layers below show |
| `clear_layer(id, color)` | Clear all (or masked) LEDs on a layer |
| `animate_layer(id, callback, duration, fast_loop)` | Start an animation on a layer |
| `stop_layer_animation(id)` | Stop and clear an animation |
| `render()` | Run animation frames, diff state, send to hardware if changed |

The renderer diffs output against `last_rendered` and only calls `_send_frame_to_hardware()` when something changes, or every 300 seconds as a forced refresh.

---

### `animations.be` — animation module

Factory functions that return closures: `def(elapsed_ms, led_count) -> color_array | nil`. Returning `nil` signals completion.

| Function | Description |
|---|---|
| `pixel_fill(colors, duration_ms, reverse)` | Fill LEDs segment by segment over time |
| `pixel_spin(colors, trail_length, duration_ms, cycles, reverse)` | Rotating segments with gradient transitions |
| `pulse(color, min_brightness, max_brightness, duration_ms, cycles)` | Sine-wave breathing |
| `strobe(color, flashes, duration_ms, duty_cycle)` | Hard on/off flashes |
| `wave(color, wave_length, duration_ms, reverse)` | Traveling sine wave |
| `kitt_scanner(color, led_mask, trail_length, duration_ms, speed_led_ms)` | KITT-style back-and-forth sweep within a masked LED set |

Animations assigned to segments run through `animate_layer` with a fixed duration of 999999 ms (about 16.7 minutes). When it expires the renderer clears the layer, while the segment still reports ON (see [Known Limitations](#known-limitations)). `kitt_scanner` is called with `duration_ms=nil` for segments and runs until that limit.

---

## Configuration Schema

All settings live in `txultimate.json` on the device filesystem. The file is excluded from the `.tapp` package and persists across firmware upgrades.

### Top-level fields

| Field | Type | Default | Description |
|---|---|---|---|
| `led_background_color` | string | `"#000000"` | Static background color for all LEDs |
| `startup_animation` | string | `""` | Animation preset name to play on boot |
| `cancel_animation` | string | `""` | Animation preset to play on tap cancel |
| `max_tap_behavior` | string | `"fire-cooldown"` | Behavior when tap depth reaches zone maximum |
| `multi_zone_behavior` | string | `"fire-all"` | What to do when multiple zones remain at resolution |
| `tap_window` | int | `700` | Milliseconds to accumulate taps before resolving |
| `tap_led_mode` | string | `"replace"` | LED feedback mode: `replace` or `accumulate` |
| `buzzer_enabled` | bool | `true` | `false` silences every beep; `_do_buzzer()` then skips the Tasmota `Buzzer` command |
| `smart_toggle_mode` | string | `"any_off_all_on"` | Multi-relay toggle logic |
| `animation_presets` | array | `[]` | Named animation preset definitions |
| `power_relays` | array | `[]` | Relay → LED indicator mapping |
| `segments` | array | `[]` | Named LED group definitions |
| `zones` | array | `[]` | Touch zone definitions |
| `multi` | object | `{"taps": []}` | Multi-touch tap list, same format as a zone's `taps` |
| `swipe_up` | object | `{}` | Relay actions for swipe up gesture |
| `swipe_down` | object | `{}` | Relay actions for swipe down gesture |

### `max_tap_behavior` values

| Value | Behaviour at max tap depth |
|---|---|
| `fire-cooldown` | Fire immediately, enter cooldown (ignore further taps; each ignored tap restarts the window, so the cooldown ends only after one full window with no taps) |
| `fire-restart` | Fire immediately, reset state (next tap starts new sequence) |
| `cancel-cooldown` | Wait for timeout to fire; if exceeded → cancel animation + cooldown (same cooldown rule as above) |
| `cancel-restart` | Wait for timeout to fire; if exceeded → cancel animation + reset |

### `multi_zone_behavior` values

| Value | Behaviour when multiple zones remain at resolution |
|---|---|
| `fire-all` | Fire relay actions and MQTT events for all contending zones |
| `cancel` | Play cancel animation, fire nothing |
| `best-match` | Fire only the best match. Taps: of the zones with a tap at the current count, the zones with the fewest channels. Holds: the holds with the highest `min_ms` reached, then the zones with the fewest channels. Identical matches fire together. |

### Zone schema

```json
{
  "name": "left",
  "channels": [1, 2, 3, 4, 5],
  "tap_enabled": true,
  "hold_enabled": false,
  "event_mode": "separate",
  "taps": [
    {
      "leds": [8, 17],
      "color": "#080800",
      "on": [],
      "off": [],
      "toggle": [2]
    }
  ],
  "holds": [
    {"min_ms": 800, "leds": [4, 21], "color": "#000800", "on": [], "off": [], "toggle": [1]},
    {"min_ms": 3000, "leds": [4, 21], "color": "#080000", "on": [], "off": [1, 2, 3, 4], "toggle": []}
  ]
}
```

- `channels` — hardware touch channels (1–10) that contribute to this zone
- `event_mode` — `separate` (default): one event per tap and hold, `TAP_{zone}_1`, `HOLD_{zone}_1` and so on. `combined`: one `TAP_{zone}` and one `HOLD_{zone}` event, told apart by the `count` attribute
- `taps` — sequential tap configs; index 0 = single tap, index 1 = double tap, etc.
- Each tap has `leds` (LED feedback, see below), `color`, and `on`/`off`/`toggle` relay lists. Optional `immediate: true` fires the tap as soon as its count is reached, without ending the sequence.
- `holds` — long-press configs for any channel in this zone, used when `hold_enabled` is true. Each hold has `min_ms` (100–5000), `leds` and `color` for feedback while holding, and `on`/`off`/`toggle` relay lists. A hold applies from its `min_ms` up to the next hold's `min_ms`. Optional `immediate: true` fires the hold as soon as its `min_ms` is reached, while the finger is still down.
- Holds are kept sorted by `min_ms` (on load and on save), and a hold's position is its number in the event name: `HOLD_{zone}_1` is the shortest. A v2.0 `name` key is dropped on load.
- An old single `hold` block is converted on load into one hold with `min_ms: 5000`, which only the hardware hold reaches, so it fires as before. The new format is written on the next save.

### Segment schema

```json
{
  "name": "toplight",
  "friendly_name": "TopLight",
  "leds": [32, 31, 30, 29, 28, 27, 26, 25],
  "color": "#080202",
  "animation": "scanner_red",
  "relay": []
}
```

- `relay` — list of relay numbers; segment turns on/off with those relays (bidirectional sync)
- `animation` — preset name for continuous animation; an empty string, `null` or omitted for a static color. Animations stop after about 16.7 minutes (see [Known Limitations](#known-limitations))

### Animation preset schema

```json
{
  "name": "startup_spin",
  "type": "pixel_spin",
  "colors": ["#000408", "#080000", "#080800", "#000800"],
  "trail_length": 2,
  "duration_ms": 1500,
  "cycles": 1.0,
  "reverse": false
}
```

Type-specific fields match the parameters of each animation factory function in `animations.be`.

---

## Touch Zone System

### Contention model

Each tap is evaluated against all zones simultaneously. A zone **stays in contention** if every tapped channel so far is a member of that zone's `channels` list.

```
On each tap:
  contending = [zone for zone in zones
                if tap_enabled AND all tapped channels ∈ zone.channels]

  if contending is empty → cancel immediately

  unless ambiguous: fire the matching taps marked immediate at this depth

  eff_max = max(len(zone.taps) for zone in contending)

  if tap_count == eff_max:
    fire-*: fire immediately; cancel-*: wait for timeout

  if tap_count > eff_max:
    cancel-*: cancel sequence

On timeout:
  apply multi_zone_behavior to contending set
  fire all matching zones at current tap depth, except taps marked immediate
  if none match → cancel animation
```

`_fire_tap_sequence(immediate)` fires either the matching taps marked `immediate` (`true`, called from `_track_tap` after each tap) or the others (`false`, when the sequence ends or reaches `eff_max` in a fire mode). The matches only change with a new tap, so an immediate tap fires once, when its count is reached, and is skipped when the sequence ends at that count. Taps that fired immediately stay fired when the sequence is later cancelled.

### LED feedback

`_update_tap_leds()` runs after each tap. It shows the LEDs of `_tap_matches()`, the taps that would fire if the sequence ended now, so the feedback follows `multi_zone_behavior`: all contending zones for `fire-all`, the smallest for `best-match`, and nothing while the sequence is ambiguous under `cancel`.
- **replace mode** — clear tap layer, show only current depth's LEDs
- **accumulate mode** — add current depth's LEDs without clearing; previous taps stay lit
- **LED numbers** — in a tap's or hold's `leds`, `n` lights LED n in the item's color and `-n` turns LED n off (`Renderer.set_layer` treats a negative LED number as "clear this LED in the layer", so it works for every layer). A negative number takes back an LED an earlier level lit, so in accumulate mode a hold can shrink a bar: `[17,18,19,-16]`. In replace mode the layer is cleared first, so negative numbers have no effect, and a list that names every LED to keep lit looks the same in both modes. "Off" means the feedback layer no longer covers the LED, so it shows whatever the layers below show.

### Hold LED feedback

`_do_press()` stores the landing channel, time and `_hold_minimums(channel)`. `every_50ms()` calls `_update_hold_feedback()`, which returns straight away while no finger is down. During a press it finds the highest hold minimum reached (`now - press_start`), and only acts when that changes:

1. When the first hold minimum is reached, `_complete_tap_sequence()` fires any pending taps, so a tap sequence followed by a hold runs both: taps first, then the hold.
2. It shows the LEDs of `_hold_matches()` for that minimum, following `multi_zone_behavior` like taps (nothing while ambiguous under `cancel`). `tap_led_mode` applies too: `replace` shows only the current hold level, `accumulate` keeps the lower levels lit.
3. It fires the matching holds marked `immediate` through `_fire_holds()`, with the press duration so far.

When the press ends, `_do_hold()` compares the level it ended at with `hold_active_ms`, the last level the feedback handled. If they are the same, the immediate holds of that level have fired and are skipped. Otherwise (a release within 50 ms of reaching a new level) they fire with the rest.

Before the first minimum nothing changes, so any tap LEDs stay. Every handler that ends a press (release, hardware hold, multi-touch, swipe) calls `_end_press()`, which clears the hold LEDs. `_do_hold()` also calls `_complete_tap_sequence()`, which covers holds the 50 ms check did not catch, for example the hardware hold on a channel without holds. A slow swipe can show hold LEDs for a moment, because the touch controller reports nothing while the finger moves; the swipe frame clears them.

### Hold gesture

A hold is triggered in one of two ways, and both are handled the same:

- **Release:** the tap callback goes to `_do_release(channel, duration)`. It finds the smallest `min_ms` among the holds of hold-enabled zones containing the channel. If the press lasted at least that long, it calls `_do_hold(channel, duration)`; otherwise, or if the duration is unknown, it calls `_track_tap(channel)`. Zones without holds therefore keep treating every press under 5 s as a tap.
- **Hardware hold:** the touch controller sends its own hold 5 s after landing, with no release. It calls `_do_hold(channel, HARDWARE_HOLD_MS)` (5000).

`_do_hold(channel, duration)` first completes any open tap sequence. For each hold-enabled zone containing the channel, it picks the hold with the highest `min_ms` that is not above `duration`. It then applies `multi_zone_behavior` to the zones with a matching hold, and fires their relay actions and MQTT events, skipping immediate holds that already fired. With `best-match`, only the matches with the highest `min_ms`, then the fewest zone channels, remain.

### Multi-touch

The touch controller reports multi-touch as code `0B` (11), in the same range as channels 1–10. `_do_multi()` therefore calls `_track_tap(MULTI_CHANNEL)`, and `_multi_zone()` adds a zone with channel 11 and the `multi.taps` list to the contending zones. Multi-touch taps get the tap window, `max_tap_behavior`, cooldown and tap LED feedback from the normal tap sequence. No configured zone contains channel 11, so mixing normal taps and multi-touches in one sequence cancels it. When the zone fires, `_fire_tap_sequence` sends `MULTI_{count}` instead of a `TAP_` event.

```json
"multi": {
  "taps": [
    {"leds": [], "color": "#080800", "on": [], "off": [], "toggle": [5]},
    {"leds": [], "color": "#080800", "on": [], "off": [1, 2, 3, 4], "toggle": []}
  ],
  "event_mode": "separate"
}
```

`event_mode` works like a zone's: `separate` sends `MULTI_1`, `MULTI_2` and so on, `combined` sends `MULTI` with a `count` attribute.

A v1 `multi` block (`on_relays`, `off_relays`, `toggle_relays`) is converted on load into tap 1, so `MULTI_1` replaces the old `MULTI` event.

---

## LED Rendering Pipeline

```
Background (priority 0)
  ↓
Segment layers (priority 21..N+20)  ← static color or kitt_scanner animation
  ↓
Power layer (priority 30)           ← relay on/off indicator dots
  ↓
Tap layer (priority 100)            ← tap progress feedback
  ↓
Effects layer (priority 200)        ← startup/cancel animations
  ↓
_flatten() → diff vs last_rendered → _send_frame_to_hardware()
```

Color storage: segments store colors as HSV `{h, s, v}` in memory. Conversion to hex happens at render time via `helpers.hsv_to_hex`.

---

## MQTT Integration

### Connection

All MQTT discovery happens in `_publish_discovery()`: event entities, segment lights and their current states, followed by the discovery cleanup. While MQTT is disconnected or a cleanup is still running, it retries every second on the named timer `txu_discovery`, so discovery publishes regardless of broker startup order and quick successive calls merge into one. It is not re-run on a later MQTT reconnect.

It is called from `init()` and after saving the Touch Zones or Multi-Touch page, so new, renamed and removed events reach HA without a restart. Saving LED Segments restarts Berry, so segment changes go through `init()`. Other pages do not change any entities.

The segment `/set` subscriptions are made once in `init()`, not in `_publish_discovery()`. Tasmota keeps Berry subscriptions across connects and reconnects, and a repeated subscription could deliver segment commands twice.

### Discovery cleanup

Retained discovery configs stay on the broker after a zone, hold, multi-touch tap or segment is renamed or removed, so HA keeps the old entity. `_cleanup_discovery(device_topic)` removes them:

1. Builds the list of current discovery topics from `_event_names()`, `_discovery_topic_event()` and `_discovery_topic_light()`, the same functions used for publishing. For a `device_topic` other than the switch's own, the list is empty.
2. Subscribes with a callback to `homeassistant/event/{device_topic}/+/config` and `homeassistant/light/{device_topic}/+/config`. The broker then sends all retained configs under them.
3. For each non-empty config that is not in the list and whose payload has `device.model == "TX Ultimate"`, publishes an empty retained message to its topic, which makes HA delete the entity, and logs `TXU: removed stale HA entity {topic}`. Empty payloads, including the switch's own deletions coming back, are ignored.
4. Unsubscribes after `CLEANUP_MS` (5 s) and logs the number of removed entities.

It runs automatically at the end of `_publish_discovery()`, unless `config.loaded` is false. In that case the empty defaults would make every entity stale, so the cleanup is skipped and a log line says so.

The `TxuCleanup` console command runs it on demand without the `loaded` check. `TxuCleanup <topic>` runs it for another device topic, for example the switch's previous MQTT topic, and so removes all TX Ultimate entities under it. The topic may not contain `+`, `#` or `/`, so the subscription cannot reach other devices. The command fails while MQTT is disconnected or another cleanup is still running.

### Event entities

Each touch event is published as a separate MQTT event entity via HA MQTT discovery:

- **Discovery topic:** `homeassistant/event/{device_topic}/{event_name}/config`
- **State topic:** `txu/{device_topic}/event/{event_name}`
- **Payload:** `{"event_type": "fired"}` plus event details (not retained)

Event names are built from zone config: `TAP_{zone_name}_{depth}`, `HOLD_{zone_name}_{number}` (holds numbered by minimum duration, shortest first), plus `MULTI_{depth}`, `SWIPE_UP`, `SWIPE_DOWN`. Spaces in names become underscores. With `event_mode: "combined"` on a zone, its taps all send `TAP_{zone_name}` and its holds `HOLD_{zone_name}`; `multi.event_mode` does the same for `MULTI`. Discovery then publishes one entity per name, and the `count` attribute tells the events apart.

Tap, hold and multi-touch events add their number as `count`. Holds also add their `min_ms` and the press `duration` (5000 for the hardware hold):

```json
{"event_type": "fired", "count": 2}
{"event_type": "fired", "count": 1, "min_ms": 800, "duration": 1240}
```

Swipe events add the swipe details, which HA exposes as attributes of the event entity:

```json
{"event_type": "fired", "start": 2, "stop": 9, "length": 8, "duration": 450}
```

- `start`, `stop` — first and last channel (1–10). `SWIPE_DOWN` runs from low to high, `SWIPE_UP` from high to low.
- `length` — number of channels from start to stop, `|start - stop| + 1`.
- `duration` — ms from finger landing to the swipe frame. Omitted when the landing frame was not seen, and for swipes simulated from the dashboard.

Other events carry no extra fields: their behaviour is configured on the device. The swipe details are only used in HA, the device's own swipe relay actions do not depend on them.

### Dimmer blueprints

The HA Dimmer Blueprints page (`GUIBlueprints`, `gui_blueprints.be`) offers HA automation blueprints made for this switch. Each one is generated on request from the current config, so the YAML always matches the events.

#### Swipe dimmer

`GUIBlueprints.handle_swipe()` serves `/txu_swipe_dimmer.yaml`, an HA automation blueprint generated on each request. It is built from the switch's current `device_name` and `device_topic`, and its two MQTT triggers use the same topics as `_send_event` (`txu/{device_topic}/event/` + `_event_name_swipe_up()` / `_event_name_swipe_down()`), so the topics always match the events. Strings that come from the device are written as YAML double-quoted scalars (`_q`).

The automation calls `light.turn_on` with `brightness_step_pct` on the selected target: positive for `SWIPE_UP`, negative for `SWIPE_DOWN`. The step is:

```
factor = clamp(ref_ms_per_channel * length / duration, min_factor, max_factor)   # 1 if duration is missing
step   = max(round(length * pct_per_channel * factor), 1)
```

Blueprint inputs: `target` (lights, light groups or areas), `pct_per_channel` (default 5), `ref_ms_per_channel` (default 40), `min_factor` (0.5), `max_factor` (3) and `transition` (0.3 s). The automation runs in `queued` mode, so quick consecutive swipes are all applied.

#### Tap, hold and multi-touch dimmers

`handle_zones(kind)` serves the tap or hold dimmer, covering every zone that has taps or holds (`_zones_with(kind)`), and `handle_multi()` the multi-touch dimmer. Both build the YAML with `_count_blueprint()`:

- **Zone:** the tap and hold blueprints have a `zone` select input listing the zone names. Variables map each zone to its event topics (`zone_topics`), its `steps_per_count` (`zone_steps`) and its number of taps or holds (`zone_items`). The multi-touch blueprint has no input and one fixed group.
- **Triggers:** one MQTT trigger per distinct event topic of all zones, built with the same `_event_name_tap/_hold/_multi()` as the events. In `separate` event mode that is one topic per count; in `combined` mode one per zone. A template condition, `trigger.topic in zone_topics[zone]`, keeps only the selected zone's events.
- **Count:** read from the `count` payload field, which both event modes send.
- **Step mode** (default): `light.turn_on` with `brightness_step_pct = ±step_pct × steps`, from the current brightness. The direction is an input (`up` or `down`); to dim both ways, users create one automation per zone. `steps_per_count` is generated from the `immediate` flags: an immediate tap or hold has already stepped for its own count, so count n adds `n − m` steps, where m is the highest earlier immediate count (0 if none). With all items immediate, every event steps once; with none, count n steps n times.
- **Levels mode:** `brightness_pct` from a comma-separated `levels` input, one per count. Counts past the list use the last level; `0` calls `light.turn_off`. An empty input gives levels spaced evenly over the zone's items (`count × 100 / zone_items`).
- Other inputs: `target`, `transition` (0.3 s). The automation runs in `queued` mode.

#### Routes and the page

Tasmota has 32 route slots (`WEBSERVER_REQ_HANDLER_HOOK_MAX`), shared by all Berry code on the device, and `webserver.on` raises `no more slots for webserver hooks` when they run out. HA names an imported blueprint after the URL host and path, ignoring the query string, so every blueprint needs its own path. `register()` therefore adds four fixed blueprint routes, whatever the number of zones; the page itself is `/txu?p=blueprints`. The handlers read the config on every request, so new or changed zones need a re-import in HA, not a restart. A blueprint with nothing to cover returns a YAML comment.

The page shows one frame per blueprint: Swipes, Taps and Holds if any zone has them, and Multi-Touch if it has taps. Each frame has a My Home Assistant import badge pointing at `http://{ip}/{path}` when the switch has a Wi-Fi or Ethernet IP, plus a download button (`{path}` with `_{device_topic}` added before `.yaml`). HA must be able to reach the switch over HTTP for the import. Zones, topics and counts are fixed in the imported blueprint, so it has to be imported again after the device topic, the zones, their taps or holds, their flags or the Event Mode change.

### Segment lights

Each segment is published as an HA MQTT light entity:

- **Discovery:** `homeassistant/light/{device_topic}/{segment_id}/config` (unique ID `{device_topic}_segment_{segment_id}`)
- **Command topic:** `txu/{device_topic}/segment/{segment_id}/set`
- **State topic:** `txu/{device_topic}/segment/{segment_id}/state`
- Animated segments use `color_mode: onoff`; static segments use `color_mode: rgb`

HA sends color as full-saturation RGB + separate brightness. The firmware converts to HSV, storing H+S from the RGB and V from brightness.

### Topic sanitization

All user-defined names (zone names, segment names) pass through `helpers.sanitize_topic()` before being used in MQTT topics, replacing spaces with underscores.

---

## Web UI

All pages are served by the `GUI` driver. Tasmota has 32 route slots shared by all Berry code on the device (see [Routes and the page](#routes-and-the-page)), so `web_add_handler()` in `gui.be` registers only two routes for the whole UI: `/txu` for GET and `/txu` for POST. The `p` argument picks the handler from `get_pages` or `post_pages`. Saves are only in `post_pages`, so a stray GET can never save a page. A GET without `p`, or with an unknown `p`, shows the dashboard. The blueprint routes are registered last, inside a `try`, so a full slot table only costs the blueprints and is logged. In total the app uses 6 slots.

| URL | Handler | Purpose |
|---|---|---|
| `/txu` (or `?p=main`) | `GUIMain.handle_page` | Dashboard — segment controls, tap/gesture simulation |
| `/txu?p=basic` | `GUIBasic` | Hardware variant, background color, startup animation, smart toggle, tap settings (tap window, max tap behavior, multi-zone behavior, tap LED feedback, cancel animation) |
| `/txu?p=zones` | `GUIZones` | Touch zone definitions (channels, tap configs, hold configs) |
| `/txu?p=multi` | `GUIMulti` | Multi-touch taps |
| `/txu?p=swipes` | `GUISwipes` | Swipe up/down relay actions |
| `/txu?p=blueprints` | `GUIBlueprints` | HA dimmer blueprint import/download for swipes, zone taps and holds, multi-touch |
| `/txu?p=animations` | `GUIAnimations` | Animation preset library |
| `/txu?p=segments` | `GUISegments` | LED segment groups, colors, relay links |
| `/txu?p=main_action` | `GUIMain.handle_action` | AJAX: segment toggle, tap/gesture simulation, color change |
| `/txu?p=main_state` | `GUIMain.handle_state` | AJAX: poll segment states and HSV values |
| `/txu?p={page}_save` (POST) | `handle_save` of each page | Save a page |
| `/txu_swipe_dimmer.yaml` | `GUIBlueprints` | HA swipe dimmer blueprint (own route) |
| `/txu_tap_dimmer.yaml`, `/txu_hold_dimmer.yaml` | `GUIBlueprints` | HA tap and hold dimmer blueprints, zone picked in the automation (own routes) |
| `/txu_multi_dimmer.yaml` | `GUIBlueprints` | HA multi-touch dimmer blueprint (own route) |

A GET form drops the query string of its `action`, so navigation buttons and Back buttons send `p` as a hidden field (`helpers.render_navigation(page)` takes the page's `p` value). POST forms keep `?p={page}_save` in their `action`.

### UI patterns

- Page titles: `<div style='...'><h3><hr>Title<hr></h3></div>`
- Fieldset legends: `<legend><b>&nbsp;Text&nbsp;</b></legend>`
- Color inputs always paired: `type='color'` picker + `type='text'` field with bidirectional `oninput` sync
- Save: POST to `/txu?p={page}_save` → redirect to `/txu?p={page}&saved=1`
- Add/Remove rows: JavaScript manipulates the DOM; removed items are hidden and their inputs disabled so they're excluded from POST

---

## Build System

### Prerequisites

- Windows with PowerShell (or any OS with a compatible ZIP tool)
- Berry source files in `src/`

### Build

```powershell
.\build-tapp.ps1
```

Or from CMD (the wrapper passes `-ExecutionPolicy Bypass`; running the `.ps1` directly fails on systems where script execution is disabled):
```cmd
build-tapp.bat
```

### What the build script does

1. Reads all `.be` files from `src/` (`txultimate.json` is not a `.be` file, so it is not packaged)
2. Creates a ZIP archive using **Store compression** (no compression — required by Tasmota's `.tapp` loader)
3. Writes CRC-32 checksums and a valid ZIP central directory manually (because .NET's `ZipArchive` silently deflates even when `NoCompression` is specified)
4. Outputs `dist/txultimate.tapp`

### Why uncompressed ZIP?

Tasmota's `.tapp` loader reads files directly from the ZIP stream without decompressing. Any compression method other than Store (method 0) causes a load failure.

---

## Deployment

### Initial installation

1. Build `dist/txultimate.tapp`
2. Open the Tasmota web interface → **Consoles** → **Manage File System**
3. Upload `txultimate.tapp`
4. Upload your `txultimate.json` config file (start from `src/txultimate.json`)
5. Reboot the device

### Upgrading firmware

1. Build a new `.tapp`
2. Upload it — it overwrites the old package
3. `txultimate.json` on the device is untouched
4. Reboot

### Verifying deployment

In the Tasmota console, a successful load shows:
```
TAP: Loaded Tasmota App '/txultimate.tapp'
```

Then the TX Ultimate web UI is accessible at `http://[device-ip]/txu`.

### Berry restart (without full reboot)

To reload Berry code without rebooting the device:
```
BrRestart
```

This re-runs `autoexec.be` and reinitialises the full driver stack. Useful during development. After uploading a new `.tapp`, `BrRestart` also loads the new code without a full reboot. It does not reset `tasmota.millis()` or the uptime.

---

## Known Limitations

- **Segment animations expire.** An animated segment runs with a 999999 ms duration (about 16.7 minutes). The layer is then cleared, but the segment still reports ON until it is toggled off and on.
- **Power-LED edits need a restart for new LEDs.** The power layer mask is built once at start-up, so new relay status LEDs light only after `BrRestart`. The tap layer is rebuilt when Touch Zones or Multi-Touch is saved.
- **Segment state is not persisted.** All segments start OFF at boot, except relay-linked segments, which follow their relays. Colors set from Home Assistant or the dashboard sliders live in memory only.
- **Touch frame parsing is lenient.** `poll()` ignores a read that does not start with `AA55`, so a frame split across reads is lost. `_parse_message` checks the frame length but not the CRC.
- **A zone with `tap_enabled` and an empty `taps` list never fires.**
- **Discovery JSON is built by string concatenation.** Names containing a double quote are not escaped. `sanitize_topic` only replaces spaces.
- **Cooldown extends while tapping.** In the cooldown modes, each ignored tap restarts the window.

---

## Development Notes

### Berry language

Berry is a lightweight scripting language designed for embedded systems. Key characteristics relevant to this codebase:

- **No nil coalescing operator** — use ternary: `(val != nil) ? val : default`
- **`map.find(key, default)`** returns `nil` if the key exists with a null JSON value (not the default) — always coalesce explicitly after `find` for nullable fields
- **f-strings** support expressions: `` f"text {expr}" ``
- **`for x : list`** iterates; `continue` and `break` work as expected
- **Closures** captured with `/args -> expr` syntax
- **`import`** caches modules; circular imports will fail
- **`every_50ms()`**, **`mqtt_data()`** etc. are Tasmota Driver callbacks — register the instance with `tasmota.add_driver(self)`

### HSV color model

Segment colors are stored internally as HSV `{h: 0–360, s: 0–100, v: 0–100}`. This allows HA's brightness and color controls to work correctly without rounding errors from repeated RGB↔HSV conversions. Color conversion utilities live in `helpers.be`.

### Tap layer mask

The tap layer is created with a mask covering only the LEDs referenced by tap and hold configs, including multi-touch taps (`_tap_led_mask()`). This prevents the tap layer from writing to LEDs outside its intended scope. Saving Touch Zones or Multi-Touch calls `_rebuild_tap_layer()`, which removes the layer and creates it again with the new mask, so new feedback LEDs work without a restart. It also resets any open tap sequence. The power layer mask is built once in `init()`.

### Timing

Never store `tasmota.millis()` plus an offset and test it with `> 0` or `>=`. Berry integers are signed 32-bit, so `millis()` goes negative after about 24.8 days of uptime (and wraps back at about 49.7 days). Use `tasmota.set_timer(ms, callback, id)` for timeouts, or subtract (`now - start`), which stays correct across the wrap. The tap window uses a named native timer for this reason.

### Segment layer priority

Segment priority = `20 + (total_segments - i)`. Segments listed earlier in the config have higher priority and occlude later ones on shared LEDs. This is intentional — the nightlight segment should be last.

### MQTT topic safety

All user-defined strings used in MQTT topics must be passed through `helpers.sanitize_topic()`. This is applied at the point of topic construction (in `_publish_*` and `_send_event`), not upstream at the point of reading config values.

### Adding a new settings field

1. Add `var field_name` to the `Settings` class declaration
2. Load it in `_load_config()` with `config.find('field_name', default)`
3. Set it in `_load_defaults()` with the same default
4. Add it to the `save()` dict
5. Add it to the relevant GUI page (render + save handler)
6. Add to `txultimate.json`

### Adding a new animation type

1. Add a factory function `animations.my_type = def(params) return def(elapsed, led_count) ... end end` in `animations.be`
2. Add a case in `TXUltimate._get_animation_callback()` in `main.be`
3. Add the type string to the dropdown in `gui_animations.be`

---

## License

Public domain ([Unlicense](LICENSE)). No credit required.
