# TX Ultimate — User Manual

Configuration and usage guide for the TX Ultimate custom firmware.

---

## Table of Contents

- [Prerequisites](#prerequisites)
- [First-Time Setup](#first-time-setup)
- [Web UI Overview](#web-ui-overview)
- [Basic Settings](#basic-settings)
- [Touch Zones](#touch-zones)
- [Multi-Touch](#multi-touch)
- [Swipes](#swipes)
- [HA Dimmer Blueprints](#ha-dimmer-blueprints)
- [LED Segments](#led-segments)
- [Animations](#animations)
- [Home Assistant Integration](#home-assistant-integration)
- [Troubleshooting](#troubleshooting)

---

## Prerequisites

- Sonoff TX Ultimate switch with Tasmota firmware installed
- The correct Tasmota template applied for your hardware variant
- MQTT broker accessible from the device (for Home Assistant integration)

---

## First-Time Setup

1. Build or obtain `txultimate.tapp`
2. In the Tasmota web interface go to **Consoles → Manage File System**
3. Upload `txultimate.tapp`
4. Upload your `txultimate.json` config file (start from `src/txultimate.json` in the repository)
5. Reboot the device
6. Navigate to `http://[device-ip]/txu` — the TX Ultimate dashboard

On first boot with no config file, an empty default configuration is loaded (no zones, segments or animations), so touches do nothing until you upload `txultimate.json` or create zones in the web UI. Use **Basic Settings** to select your hardware variant (28 or 32 LEDs) before doing anything else.

---

## Web UI Overview

The TX Ultimate UI is accessible from the Tasmota main page via the **TX Ultimate** button, or directly at `/txu`.

Navigation is available on every page:

| Page | Purpose |
|---|---|
| **TX Ultimate** | Dashboard — segment toggles, color sliders, tap/gesture simulation |
| **Basic Settings** | Hardware variant, background color, startup animation, buzzer, relay toggle mode, tap settings |
| **Touch Zones** | Define touch zones — which channels they cover, tap sequences, hold actions |
| **Multi-Touch** | Configure single, double, triple … multi-touch taps |
| **Swipes** | Configure swipe up and swipe down relay actions |
| **HA Dimmer Blueprints** | Import Home Assistant dimmer automations for swipes, taps, holds and multi-touch |
| **Animations** | Create and manage named animation presets |
| **LED Segments** | Define LED groups with colors, animations, and relay links |

All pages save to `txultimate.json` on the device. Settings persist across firmware upgrades.

---

## Basic Settings

### Hardware Variant

Select **EU/86 (28 LEDs)** or **US/120 (32 LEDs)** to match your physical device. Saving sets the Tasmota `Pixels` count to 28 or 32, which affects LED numbering throughout the system. This must be set correctly before configuring zones or segments.

### LED Background Color

The color displayed on all LEDs not claimed by any active layer. Defaults to black (`#000000`). Useful for a dim ambient glow.

### Startup Animation

Choose an animation preset to play once on boot. Select **None** to start with LEDs immediately in their idle state.

### Buzzer

Tick **Enabled** to let the switch beep, or clear it to keep the switch silent. The setting covers every beep: taps, holds, multi-touch and the one at startup. It does not change the buzzer settings in Tasmota itself.

### Smart Toggle Mode

Controls how multiple relays behave when all are set to **Toggle** together:

| Mode | Behaviour |
|---|---|
| Any Off → All On (default) | Any relay off → turn all on; all on → turn all off |
| Majority Off → All On | ≥50% off → all on; otherwise all off |
| Majority On → All Off | ≥50% on → all off; otherwise all on |
| Any On → All Off | Any relay on → all off; all off → all on |
| Independent Toggle | Each relay toggles independently |

### Tap Settings

These apply to touch zones and multi-touch.

**Tap Window** — how long (in milliseconds) the system waits after the last tap before firing. Touch the panel again within this window to add another tap to the sequence; the window is paused while your finger is down, so a slow press still counts. Range: 100–2000ms.

**Max Tap Behavior** — what happens when you reach the deepest tap a zone has configured:

| Setting | What happens |
|---|---|
| Fire + Cooldown | Fires immediately; ignores further taps. Each ignored tap restarts the window, so you must stop tapping for one full window before taps register again |
| Fire + Restart | Fires immediately; next tap starts a fresh sequence |
| Cancel + Cooldown | Waits for timeout to fire; if you tap beyond max → cancel animation + pause (ends after one full window with no taps) |
| Cancel + Restart | Waits for timeout to fire; if you tap beyond max → cancel animation + ready again |

**Multi-Zone Behavior** — when multiple overlapping zones remain at resolution:

| Setting | What happens |
|---|---|
| Fire All Zones | Fires all contending zones |
| Cancel (Ambiguous) | Plays cancel animation, fires nothing |
| Best Match(es) | Fires only the best matching zone. For taps, the smallest zone (fewest channels) that has a tap at this count. For holds, the hold with the highest minimum that the press reached; if several holds share that minimum, the smallest zone. Zones that match equally well fire together. |

**Tap LED Feedback** — how the LEDs respond while you're building up a tap sequence, or holding through several hold levels:

| Setting | What happens |
|---|---|
| Replace | Only the current tap's or hold's LEDs are lit |
| Accumulate | Each tap's or hold level's LEDs are added on top of the previous ones, each in its own colour |

The feedback always shows what would fire if you stopped now, so it follows **Multi-Zone Behavior**: all matching zones for Fire All Zones, only the best match for Best Match(es), and nothing while several zones match under Cancel (Ambiguous).

**Cancel Animation** — animation to play when a sequence is cancelled. Only relevant for Cancel + Cooldown and Cancel + Restart modes.

### Power Relay LED Indicators

Each physical relay can illuminate specific LEDs when it is on. Configure the LED numbers and the on-color for each relay. Leave the on-color empty to disable the indicator for that relay.

---

## Touch Zones

Touch zones are the core of the tap and hold system. Each zone defines a group of touch channels and what happens when you tap or hold within that group.

### How zones work

The TX Ultimate panel has 10 touch channels (physical areas on the glass). When you touch the panel, the hardware reports which channel was activated.

A zone **stays active** during a tap sequence as long as every tap so far has been on a channel belonging to that zone. Tapping outside a zone's channels eliminates it.

If only one zone remains when the tap window expires, its action fires. If multiple zones remain, the **Multi-Zone Behavior** setting decides what happens. The tap settings are on the **Basic Settings** page (see [Tap Settings](#tap-settings)).

### Configuring a zone

Each zone has:

- **Name** — used in MQTT event names (spaces become underscores). Keep it short, e.g. `left`, `right`, `top`.
- **Channels** — comma-separated channel numbers (1–10). Any tap on these channels contributes to this zone.
- **Mode** — checkboxes for **Tap** and/or **Hold**. Both can be enabled on the same zone.
- **Event Mode** — how the zone's events are named in Home Assistant. **Separate** (default) gives every tap and hold its own event: `TAP_{zone}_1`, `TAP_{zone}_2`, `HOLD_{zone}_1` and so on. **Combined** sends all taps as `TAP_{zone}` and all holds as `HOLD_{zone}`; the `count` attribute says which one it was. Combined lets one automation handle every tap of a zone, for example to set a dimmer level from the count. To combine only the taps or only the holds, use two overlapping zones.

#### Tap configuration

Add one tap entry per tap depth. The first entry is single-tap, the second is double-tap, and so on.

Each tap entry has:
- **LEDs** — comma-separated LED numbers to light up as feedback when this tap is registered. A negative number turns that LED off again, see [Turning LEDs off](#turning-leds-off).
- **Color** — the feedback color for those LEDs
- **On / Off / Toggle** — which relays to control when this tap fires
- **Fire Immediately** — fire this tap as soon as you make it, instead of when the tap window ends. You can keep tapping: with Tap 1 and Tap 2 both marked, a double tap fires Tap 1 on the first touch and Tap 2 on the second. Taps that are not marked still wait for the window. A tap that fired cannot be taken back, even if a later tap cancels the sequence.

Example: a dimmer that steps up with every tap. Mark Tap 1 to Tap 4 as immediate, set the zone's Event Mode to Combined, and use the `count` attribute in Home Assistant to set 25 %, 50 %, 75 % or 100 %.

#### Hold configuration

Visible when **Hold** is checked. Add one hold entry for each press length you want to react to. Holds are numbered by their minimum duration, shortest first, like taps are numbered by count: Hold 1 sends the event `HOLD_{zone}_1`, Hold 2 sends `HOLD_{zone}_2`, and so on. When you save, the page sorts the holds by minimum duration. Adding a hold with a shorter minimum than the existing ones renumbers them.

Each hold entry has:

- **Minimum Duration** — how long, in milliseconds, the finger must stay on the panel (100–5000). A hold applies from its minimum up to the next hold's minimum.
- **LEDs** and **Color** — feedback while you hold: these LEDs light up as soon as this hold is reached, so you can see which hold fires when you let go. A negative number turns that LED off again, see [Turning LEDs off](#turning-leds-off).
- **On / Off / Toggle** — which relays to control when this hold fires.
- **Fire Immediately** — fire this hold as soon as its minimum is reached, without waiting for you to let go. Keep holding to reach the next hold; if it is marked too, it fires when reached, otherwise when you let go. A hold that fired does not fire again when you let go.

How a press is decided:

- A press shorter than the shortest hold on that channel counts as a tap. Channels without holds treat every press under 5 seconds as a tap.
- A longer press fires when you lift your finger, using the hold with the highest minimum that the press reached. Holds marked **Fire Immediately** fire earlier, when they are reached.
- The panel itself reports a hold after 5 seconds, while your finger is still down. This fires the hold with the highest minimum, without waiting for you to lift your finger. Holds of 5 seconds or more can therefore not be told apart.

Example: Hold 1 with minimum 800 ms and Hold 2 with minimum 3000 ms. A 1.5 s press fires `HOLD_{zone}_1`, a 3.5 s press fires `HOLD_{zone}_2`, and a press of 5 s or more also fires `HOLD_{zone}_2`.

LEDs while holding:

- Nothing changes until the first hold is reached. Tap LEDs from earlier taps stay lit.
- When the first hold is reached, any taps you made before fire straight away, then the hold's LEDs light up. Tapping once and then holding therefore runs the single tap first, then the hold.
- When a longer hold is reached, its LEDs replace or add to the first ones, depending on **Tap LED Feedback**.
- The LEDs go out when you let go and the hold fires.
- A slow swipe can show hold LEDs for a moment, because the panel cannot tell a still finger from a slowly moving one. Nothing fires; the LEDs go out when the swipe ends.

#### Turning LEDs off

In the **LEDs** field of a tap or hold, a number with a minus sign turns that LED off: `-16` turns LED 16 off, and `17,18,-16` lights LEDs 17 and 18 and turns 16 off. Use it with **Tap LED Feedback** set to **Accumulate**, where each level draws over the one before it, so a level can take back an LED that an earlier level lit.

Example, a bar that shrinks while you hold to dim down. The bar is LEDs 16 to 23, with a hold for each LED:

| Hold | LEDs |
|---|---|
| Hold 1 | `16,17,18,19,20,21,22,23` |
| Hold 2 | `17,18,19,20,21,22,23,-16` |
| Hold 3 | `18,19,20,21,22,23,-17` |

A level that only lists its minus numbers, like `-16`, also works with Accumulate. With **Replace** the LEDs are cleared before each level, so minus numbers do nothing there, and a list that names every LED to keep lit looks the same in both modes. A turned-off LED shows what is underneath again, such as a segment color or the background color.

### Applying zone changes

Tap and hold actions use zone edits immediately, including new feedback LEDs, and Home Assistant gets the new, renamed and removed events a few seconds after you save. Saving resets a tap sequence that is in progress.

### Zone design tips

- Channels can appear in multiple zones. A tap on a shared channel keeps both zones in contention until a non-shared channel is tapped.
- Use **Fire All Zones** if you want overlapping zones to both fire on shared channels.
- Use **Cancel (Ambiguous)** if you want shared channels to require disambiguation via a non-shared follow-up tap.
- Use **Best Match(es)** for a small zone inside a bigger one. Example: zones `Top` (1–5) and `Full` (1–10). A single tap on channel 2 fires only `Top`; a double tap fires `Full` if only `Full` has a second tap. A 1.5 s hold fires `Top`'s 1000 ms hold, and a 4 s hold fires only `Full`'s 3000 ms hold.
- A hold-only zone (Hold checked, Tap unchecked) is invisible to tap sequences.
- Holds on a channel set the tap limit for every zone on that channel. If one zone has a hold at 800 ms, an 800 ms press on that channel is a hold, even for an overlapping zone that only has taps.
- Configs from older versions are converted automatically: their single hold becomes Hold 1 with a minimum of 5000 ms, so it still fires only on the panel's 5 second hold.

---

## Multi-Touch

A multi-touch is two or more fingers touching the panel at the same time, anywhere on the panel. Multi-touch has its own page and works like a tap zone: add one tap entry per count with **+ Add Tap**. Tap 1 is a single multi-touch, tap 2 a double multi-touch, and so on. Each tap entry has **LEDs** and **Color** for feedback, **On / Off / Toggle** relay actions, and **Fire Immediately**, which works as on the Touch Zones page.

Multi-touch taps use the **Tap Window**, **Max Tap Behavior** and **Tap LED Feedback** settings from **Basic Settings**. A single multi-touch fires straight away only when it is the only entry and Max Tap Behavior is a Fire mode; otherwise it waits one tap window for a possible second multi-touch. Mixing normal taps and multi-touches in one sequence cancels it.

The events are `MULTI_1`, `MULTI_2` and so on. With **Event Mode** set to **Combined**, every multi-touch sends `MULTI`, and the `count` attribute says which one it was.

---

## Swipes

Swipes are panel-wide and fire wherever the finger starts.

### Swipe Up / Swipe Down

Fires when a finger slides up or down across the panel. Configure relay On, Off, and Toggle actions independently for each direction.

The `SWIPE_UP` and `SWIPE_DOWN` events also tell Home Assistant where the swipe started and stopped, how long it was and how long it took (see [Swipe details](#swipe-details)). Use those to react differently to short and long swipes, or to set a level from the swipe position.

---

## HA Dimmer Blueprints

The **HA Dimmer Blueprints** page sets up dimming for any light in Home Assistant, without writing an automation yourself. Each box on the page provides a Home Assistant *blueprint*, a ready-made automation made for this switch. It already contains the switch's MQTT topics, so you only choose which lights it controls.

The page has a box for:

- **Swipes:** swipe up brightens, swipe down dims.
- **Taps**, if any zone has taps. You pick the zone in the automation.
- **Holds**, if any zone has holds. You pick the zone in the automation.
- **Multi-Touch**, if it has taps.

### Importing a blueprint

**Import (recommended):**

1. Click **Import Blueprint** in the box. This opens My Home Assistant, which asks for your Home Assistant address the first time.
2. Confirm the import in Home Assistant.
3. Go to **Settings → Automations & scenes → Blueprints**, select the blueprint, for example "*{switch name}* swipe dimmer", and create an automation from it.
4. Choose the lights, light groups or areas to dim, and save.

The import button only appears when the switch has an IP address, and Home Assistant must be able to reach the switch at that address.

**Download:** if the import fails, for example because Home Assistant cannot reach the switch or the switch has a web password, click **Download blueprint**. Copy the file to `config/blueprints/automation/` in Home Assistant, reload automations, and continue with step 3.

Good to know:

- A blueprint is made from the switch's settings when Home Assistant imports it. Import it again after changing the switch's MQTT topic, or the zone's taps, holds, **Fire Immediately** marks or **Event Mode**, and update the automation.
- The Taps and Holds blueprints list the zones that existed when you imported them. After adding or renaming a zone, import the blueprint again to pick it.
- Every switch has its own blueprints. Import them once per switch you want to dim with.
- Dimming down to 0% switches the light off. Dim up to switch it on again.

### Swipe dimmer

Swipe up makes the light brighter, swipe down makes it darker. A longer swipe changes the brightness more, and a faster swipe more again.

| Setting | Default | What it does |
|---|---|---|
| Light(s) | — | The lights, light groups or areas to dim |
| Brightness % per channel | 5 | How much one channel of swipe changes the brightness at the reference speed. A full-panel swipe covers 10 channels. |
| Reference speed | 40 ms per channel | Swipes at this speed get the plain step. Faster swipes get more, slower ones less. |
| Slowest speed multiplier | 0.5 | Smallest multiplier for slow swipes |
| Fastest speed multiplier | 3 | Largest multiplier for fast swipes |
| Transition | 0.3 s | How smoothly the brightness changes |

With the defaults, a quick full-panel swipe changes the brightness by up to 100%, and a slow half-panel swipe by about 12%. Every swipe changes it by at least 1%. The swipe speed is measured from the moment your finger touches the panel, so resting your finger before you move it makes the swipe count as slower.

### Tap, hold and multi-touch dimmers

These use the tap count or hold number. They work in both Event Modes.

| Setting | Default | What it does |
|---|---|---|
| Light(s) | — | The lights, light groups or areas to dim |
| Zone (Taps and Holds) | first zone | The zone whose taps or holds dim the lights. Create one automation per zone. |
| Mode | Step | **Step** changes the brightness from where it is now. **Levels** sets a fixed brightness for each count. |
| Direction (Step) | Brighter | **Brighter** or **Darker** |
| Step % (Step) | 10 | Brightness change per step |
| Brightness levels % (Levels) | empty | One level per count, comma separated. `0` switches the light off. Counts beyond the list use the last level. Empty spaces the levels evenly over the zone's taps or holds, for example 33, 67 and 100 for three taps. |
| Transition | 0.3 s | How smoothly the brightness changes |

**Step** is the dimmer for holds. Add holds at, for example, 500, 1000, 1500 … 4500 ms and mark them **Fire Immediately**. The light then steps up or down by 10% every half second while you hold, starting from where it is, and stops when you let go. The panel's own hold ends a press after 5 seconds, which allows up to 10 steps per press.

Taps work the same way: mark Tap 1 to Tap 3 **Fire Immediately**, and each tap steps once. Without the marks, the final count steps that many times at once: a triple tap steps 3 times when the tap window ends. The blueprint is made from the marks, so it steps correctly either way.

To dim both ways, make two zones and create two automations from the Holds blueprint: for example, one with the zone on the top half (channels 1–5) and Direction **Brighter**, and one with the zone on the bottom half (6–10) and **Darker**.

**Levels** fits taps used like scenes: one tap for 30%, two for 60%, three for 100% (`30, 60, 100`), or `0, 50, 100` to switch off with a single tap.

---

## LED Segments

Segments are named groups of LEDs that can be controlled independently — toggled on/off, colored, and animated.

### Configuring a segment

- **Name** — internal identifier, used in MQTT topics. No spaces.
- **Friendly Name** — display name shown in the dashboard and Home Assistant.
- **LEDs** — comma-separated LED numbers belonging to this segment.
- **Color** — base color for static segments (also the color used by animated segments when they're on).
- **Animation** — optional. Select an animation preset for continuous looping when the segment is on. Leave blank for a static solid color. Animated segments stop after about 16 minutes while still showing as ON; toggle the segment off and on to restart the animation.
- **Relay Link** — link one or more relays. The segment turns on when any linked relay is on, and toggling the segment from the dashboard or HA also controls the linked relays.

All segments start OFF after a reboot, except relay-linked segments, which follow their relays. Colors changed from the dashboard sliders or Home Assistant are not saved.

### Segment ordering

Segments listed earlier have higher LED priority. If two segments share LEDs, the earlier one's color shows on those LEDs. Keep the nightlight (or any segment that covers all LEDs) last in the list.

### Dashboard controls

Each segment appears on the main dashboard with:
- A **toggle button** showing the current state (ON/OFF)
- **Hue, Saturation, and Brightness sliders** for static segments — changes apply immediately and sync to Home Assistant
- An annotation showing animation type and relay links

---

## Animations

Animation presets are reusable named animations that can be assigned to segments or used as startup/cancel animations.

### Animation types

| Type | Description | Key parameters |
|---|---|---|
| **Pixel Fill** | Fills LEDs progressively over time | Colors (one per segment), duration, reverse |
| **Pixel Spin** | Rotating color segments with gradient blending at boundaries | Colors, trail length, duration, cycles, reverse |
| **Pulse** | Breathing fade in/out | Color, min/max brightness, duration, cycles |
| **Strobe** | Hard on/off flashes | Color, flash count, duration, duty cycle |
| **Wave** | Traveling sine wave | Color, wave length, duration, reverse |
| **KITT Scanner** | Back-and-forth sweep with brightness trail | Color, trail length, speed (ms per LED) |

### Creating a preset

1. Navigate to **Animations**
2. Click **+ Add Preset**
3. Give it a name (used to reference it in zones, segments, and basic settings)
4. Select the type and fill in the parameters
5. Save

The preset name is then available in the **Startup Animation** and **Cancel Animation** dropdowns and in each segment's **Animation** field.

---

## Home Assistant Integration

### How it connects

When the device boots and MQTT connects, it automatically publishes Home Assistant MQTT discovery messages. No manual HA configuration is needed.

### What appears in HA

**Event entities** — one per configured touch event. The event names are `TAP_{zone}_{depth}`, `HOLD_{zone}_{number}`, `MULTI_{depth}`, `SWIPE_UP` and `SWIPE_DOWN`. HA derives the entity ID from the device and event name, for example:
- `event.{device_name}_tap_{zone_name}_1` — single tap on a zone
- `event.{device_name}_tap_{zone_name}_2` — double tap on a zone
- `event.{device_name}_hold_{zone_name}_1` — shortest hold on a zone
- `event.{device_name}_hold_{zone_name}_2` — next longer hold on a zone
- `event.{device_name}_multi_1` — single multi-touch
- `event.{device_name}_multi_2` — double multi-touch
- `event.{device_name}_swipe_up` / `event.{device_name}_swipe_down`

With **Event Mode** set to **Combined**, a zone has one `event.{device_name}_tap_{zone_name}` and one `event.{device_name}_hold_{zone_name}` entity instead, and multi-touch one `event.{device_name}_multi` entity.

Each event entity fires with `event_type: fired`. Use them in HA automations under **Device → Trigger**.

#### Tap, hold and multi-touch details

| Attribute | Meaning |
|---|---|
| `count` | The tap count (1 = single tap) or hold number (1 = shortest hold). Sent in both event modes. |
| `min_ms` | Holds only: the hold's minimum duration in milliseconds |
| `duration` | Holds only: how long the finger was down in milliseconds; 5000 when the panel's own 5 second hold fired |

Example: set a light's brightness from the tap count on a Combined zone.

```yaml
triggers:
  - trigger: state
    entity_id: event.{device_name}_tap_{zone_name}
actions:
  - action: light.turn_on
    target:
      entity_id: light.living_room
    data:
      brightness_pct: "{{ trigger.to_state.attributes.count * 25 }}"
```

#### Swipe details

Swipe events carry extra attributes:

| Attribute | Meaning |
|---|---|
| `start` | Channel where the swipe started (1–10, 1 is the top) |
| `stop` | Channel where the swipe stopped |
| `length` | Number of channels covered, 1–10 |
| `duration` | How long the swipe took in milliseconds. Missing if the panel did not report the finger landing, and for swipes simulated from the dashboard. |

Example: only react to long swipes down.

```yaml
triggers:
  - trigger: state
    entity_id: event.office_swipe_down
conditions:
  - condition: template
    value_template: "{{ trigger.to_state.attributes.length >= 8 }}"
actions:
  - action: light.turn_off
    target:
      area_id: office
```

**Light entities** — one per configured segment:
- Static segments support RGB color and brightness control
- Animated segments support on/off only

### Controlling segments from HA

Publish to `txu/{device_topic}/segment/{segment_name}/set`:

```json
{"state": "ON"}
{"state": "OFF"}
{"state": "ON", "brightness": 128}
{"state": "ON", "color": {"r": 255, "g": 100, "b": 0}}
{"state": "ON", "color": {"r": 255, "g": 100, "b": 0}, "brightness": 200}
```

### Rebuilding HA entities

The switch updates its Home Assistant entities by itself:

- **Touch Zones and Multi-Touch:** saving the page publishes the new and renamed events and removes the old ones.
- **LED Segments:** saving the page restarts Berry, which updates the light entities.
- **At every start or `BrRestart`:** all entities are published again. This is not repeated when MQTT reconnects, so after an MQTT outage during a save, run `BrRestart`.

**Old entities are removed automatically.** After publishing discovery, the switch looks for Home Assistant entities it created earlier that are no longer in its configuration, for example a renamed zone, a removed hold, or the v1 `MULTI` and `SWIPE_DN` events, and removes them. Each removed entity is listed in the Tasmota console as `TXU: removed stale HA entity …`.

If `txultimate.json` could not be loaded at start-up and the empty defaults are used, the automatic cleanup is skipped. Otherwise it would remove every entity. The console then shows `TXU: config not loaded, HA cleanup skipped`.

**Clean up from the console:**

| Command | What it does |
|---|---|
| `TxuCleanup` | Runs the cleanup now, also when the config did not load. With the empty defaults, this removes all of this switch's entities. |
| `TxuCleanup <old_topic>` | Removes all entities that were created under an old MQTT topic of this switch, for example after you changed the topic in Tasmota's MQTT settings. |

The cleanup only removes entities created by the TX Ultimate firmware, never entities from other devices. The topic must not contain `+`, `#` or `/`.

To remove a single entity by hand: in HA Developer Tools → MQTT, publish an empty retained message to the entity's discovery topic (e.g. `homeassistant/event/{device_topic}/{EVENT_NAME}/config`).

### SetOption114

If Tasmota's `SetOption114` is enabled on the device, relay control from taps and holds is suppressed — only MQTT events fire. This is useful if you want HA to handle all logic via automations.

---

## Troubleshooting

**TX Ultimate button doesn't appear on the Tasmota main page**

Check the Tasmota console for Berry errors. The most common cause is the `.tapp` file not loading — verify with:
```
TAP: Loaded Tasmota App '/txultimate.tapp'
```
If missing, re-upload the `.tapp` and reboot.

**LEDs don't light up / wrong LED count**

Go to **Basic Settings** and confirm the Hardware Variant matches your physical device (EU = 28 LEDs, US = 32 LEDs).

**Taps not being detected**

- Check that the zone has **Tap** checked
- Confirm the channels list covers the physical area you're touching
- Increase the **Tap Window** if your taps aren't being grouped correctly

**Cancel animation plays when it shouldn't**

The **Max Tap Behavior** is set to a Cancel mode. If you're reaching the maximum configured tap depth on a zone, the cancel fires instead of the action. Either:
- Switch to a **Fire** mode, or
- Add more tap entries to the zone so your tap count doesn't exceed the maximum

**Home Assistant entities not appearing**

- Confirm MQTT is connected (Tasmota console: `Status 6` should show `MqttCount > 0`)
- Run `BrRestart` from the Tasmota console to force republishing of all discovery messages
- Check the MQTT broker for messages under `homeassistant/event/` and `homeassistant/light/`

**Old or duplicate entities in Home Assistant**

- Run `BrRestart`. The switch removes entities that are no longer in its configuration. This also happens each time you save Touch Zones or Multi-Touch.
- If you changed the switch's MQTT topic, run `TxuCleanup <old_topic>` to remove the entities created under the old topic.
- See [Rebuilding HA entities](#rebuilding-ha-entities).

**Segment color changes in HA don't persist after reboot**

Colors set from Home Assistant or the dashboard sliders update the in-memory HSV values only and are not saved to `txultimate.json`. To persist a color, set the **Color** field on the **LED Segments** page and save.

**MQTT parse error in console**

```
MQTT parse error for {name}: key_error
```

This means a payload sent to a segment's `/set` topic could not be processed as the expected JSON. Plain `ON` and `OFF` payloads are still accepted. Compare the payload with the examples under **Controlling segments from HA**. Commands for segment names that don't exist are ignored without an error.

**Taps stop firing for good, or taps light the LEDs but nothing happens**

Older builds stopped handling tap timeouts once the device had been up for about 24.8 days. Upgrade to the current `.tapp`, upload it, and run `BrRestart`.

**Taps are ignored for a while after the cancel animation**

The device is in cooldown. In the cooldown modes, each ignored tap restarts the tap window, so stop tapping for one full window (700 ms by default) before tapping again.

**An animated segment turns off after about 16 minutes**

This is a known limitation. Toggle the segment off and on to restart the animation.
