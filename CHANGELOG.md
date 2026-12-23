# Changelog

## v2.1.0 (unreleased)

### Breaking changes

- **Hold events are numbered instead of named.** Holds now follow the same pattern as taps: `HOLD_{zone}_1` for the shortest hold of a zone, `HOLD_{zone}_2` for the next, and so on, ordered by minimum duration. The optional hold name is gone. v2.0 sent `HOLD_{zone}` for an unnamed hold and `HOLD_{zone}_{name}` for a named one; Home Assistant automations that use these must be switched to the numbered events. The old entities are removed automatically. Your holds are sorted by minimum duration the first time v2.1 loads the config.
- **New web address.** The TX Ultimate pages now live at `/txu` instead of `/txumain`, `/txuzones` and so on. The **TX Ultimate** button on the Tasmota main page points to the new address; update any bookmarks. The blueprint addresses are unchanged.

### New

- **LED feedback while holding.** Each hold has its own LEDs and colour. They light up as soon as the hold is reached, so you can see which hold fires when you let go. With several hold levels, Tap LED Feedback decides whether the next level replaces or adds to the LEDs.
- **Turning LEDs off.** A tap's or hold's LED list can contain negative numbers: `-16` turns LED 16 off. With Tap LED Feedback set to Accumulate, a level can take back LEDs that an earlier level lit, for example to show a bar that shrinks while you hold to dim down.
- **Buzzer setting.** Basic Settings has a Buzzer checkbox. Clear it to silence every beep from the switch.
- **Event details.** Tap, hold and multi-touch events send their number as a `count` attribute. Holds also send `min_ms` and the press `duration`.
- **Fire Immediately.** Taps, multi-touch taps and holds can fire straight away instead of at the end. A marked tap fires as soon as it is made, and the sequence continues until the tap window ends. A marked hold fires as soon as its minimum is reached, while the finger is still down; the press ends when you let go.
- **HA Dimmer Blueprints page.** A new page with Home Assistant dimmer blueprints for this switch: the swipe dimmer (moved here from the Swipes page), a tap dimmer and a hold dimmer, where you pick the zone in the automation, and a multi-touch dimmer. The new dimmers step the brightness up or down from where it is, or set a level per count. With holds marked Fire Immediately, the light dims while you hold. To dim both ways, use two zones and an automation for each, with opposite directions. The blueprints follow each zone's Event Mode and Fire Immediately marks at import time.
- **Event Mode.** Each zone, and multi-touch, can send its events as **Separate** (default, `TAP_{zone}_1`, `TAP_{zone}_2` ...) or **Combined** (one `TAP_{zone}`, `HOLD_{zone}` or `MULTI` event, told apart by `count`). Combined lets one Home Assistant automation handle all taps of a zone, for example to set a dimmer level.

### Improved

- **Tapping and then holding runs both.** When a hold is reached during a tap sequence, the taps fire first, then the hold. Before, the hold cancelled the earlier taps, and a 5 second press on a channel without holds dropped them without any sign.
- **LED feedback shows what will fire.** Tap and hold LEDs now follow Multi-Zone Behavior: with Best Match(es) only the best match lights up, and with Cancel (Ambiguous) nothing lights up while several zones match.
- **Works alongside other Tasmota features.** Tasmota has room for 32 web routes, shared by all Berry code on the switch, and the pages used 15 of them. Other features, such as Matter or the Extension Manager, could use up the rest, and then some pages would not load. All pages now share a single address, so the whole app needs 6 routes.
- **New feedback LEDs work without a restart.** LEDs added to taps or holds on the Touch Zones or Multi-Touch page light up straight after saving.

## v2.0.0 (20 Dec 2026)

### Breaking changes

- **Multi-touch event renamed from `MULTI` to `MULTI_1`.** Multi-touch now supports tap sequences like the touch zones, with `MULTI_1`, `MULTI_2` and so on, matching `TAP_{zone}_1`, `TAP_{zone}_2`. Home Assistant automations that use the `MULTI` event must be switched to `MULTI_1`. The old `MULTI` entity is removed automatically.
- **Swipe down event renamed from `SWIPE_DN` to `SWIPE_DOWN`**, to match `SWIPE_UP`. Home Assistant automations that use `SWIPE_DN` must be switched to `SWIPE_DOWN`. The old entity is removed automatically.
- **Configuration format changed for holds and multi-touch.** A zone's `hold` became a `holds` list, and `multi` became a `taps` list. Your existing `txultimate.json` is converted automatically when v2 loads it, and saved in the new format the next time you save the Touch Zones or Multi-Touch page. A config saved by v2 loses its holds and multi-touch actions if you go back to v1, so download a backup of `txultimate.json` before upgrading.

### New

- **Holds by duration.** Each zone can have several holds, each with a minimum duration (100–5000 ms), its own relay actions and an optional name. A hold applies from its minimum up to the next hold's minimum. Named holds send `HOLD_{zone}_{name}`; unnamed holds keep sending `HOLD_{zone}`.
- **Faster holds.** A press now counts as a hold as soon as it is longer than the shortest hold on that channel and fires when you lift your finger. Before, every hold took 5 seconds. The panel's own 5 second hold still works and fires the hold with the highest minimum.
- **Multi-touch taps.** Multi-touch works like a tap zone: a single, double or triple multi-touch can each do something different, with their own LED feedback. Set them up on the new Multi-Touch page. They use the Tap Window and Max Tap Behavior from Basic Settings, and the dashboard can simulate them. Your existing multi-touch action becomes tap 1 automatically.
- **Swipe details in Home Assistant.** `SWIPE_UP` and `SWIPE_DOWN` events now include `start`, `stop`, `length` and `duration` as attributes, so automations can react differently to short and long, slow and fast swipes.
- **Old Home Assistant entities are removed automatically.** After every start, and after saving the Touch Zones or Multi-Touch page, the switch removes entities it created earlier that are no longer in its configuration, such as renamed zones or removed holds. New events appear in Home Assistant right after saving, without a restart. The console command `TxuCleanup` runs it on demand, and `TxuCleanup <old_topic>` removes the entities left behind under an old MQTT topic.
- **Swipe dimmer for Home Assistant.** The Swipes page has a one-click import for a Home Assistant blueprint made for this switch: swipe up and down to dim any light, light group or area. Longer and faster swipes change the brightness more. If the import cannot reach the switch, download the blueprint instead.
- **Best Match(es)** option for Multi-Zone Behavior. When zones overlap, only the best match fires: for taps the smallest zone, for holds the hold with the highest minimum that the press reached. Equally good matches fire together.

### Improved

- **Tap settings moved to Basic Settings.** Tap Window, Max Tap Behavior, Multi-Zone Behavior, Tap LED Feedback and Cancel Animation are now on the Basic Settings page, because they apply to touch zones and multi-touch alike.
- **Gestures page renamed to Swipes**, since swipes are the only thing left on it.
- **The tap window no longer runs while your finger is on the panel.** It only measures the time between lifting your finger and touching again, so slow or firm taps still count as part of a double tap, and a shorter tap window can be used.
- **More reliable touch detection**, based on the corrected message decoding below.
- **Multi-touch behaves like a tap.** It now beeps, shows tap LED feedback and respects `SetOption114` (send events only, no relay actions). In v1 it switched relays even with `SetOption114` on.

### Touch message decoding

The messages from the touch controller were analysed again on a real device. Several parts of the earlier interpretation turned out to be wrong, and the decoding now follows what the chip actually sends. The full format is documented in the README.

- **Length byte.** Byte 4 of each message is the payload length. v1 read it as a press/release flag, which only worked by coincidence.
- **Finger landing.** The chip reports when a finger touches the panel (`00 CH`). v1 ignored this message. It is now used to measure how long each press lasts and to pause the tap window.
- **Taps are sent on release.** A tap message arrives when the finger lifts, so the time since landing is the press duration. This is what makes holds by duration possible.
- **Taps between two channels.** A release between two neighbouring channels sends both channels (`CH CH2`). It is reported as a tap on the first channel, as before.
- **Hardware hold codes.** Only codes `11`–`1A` are holds, on channels 1–10. v1 also turned codes `0C`–`10` into holds on channels −4 to 0.
- **Swipe data.** The two bytes after a swipe are a bitmask of the channels the finger covered, not "from" and "to" positions. They are now decoded into the start and end channel of the swipe.
- **Message order.** When several messages arrive in one serial read, they are now processed in the order they were sent. v1 processed them in reverse. That had no visible effect while landing messages were ignored, but would have broken press timing.
- **Short messages.** Messages shorter than their length byte are ignored.

### Upgrading from v1

1. Download a backup of `txultimate.json` from **Manage File System**.
2. Upload the new `txultimate.tapp` only, not the `txultimate.json` from the release.
3. Restart the device.
4. Open **Touch Zones** and **Multi-Touch** and click **Save** on each to write the config in the new format.
5. In Home Assistant, change automations that use `MULTI` to `MULTI_1` and `SWIPE_DN` to `SWIPE_DOWN`. The old `MULTI` and `SWIPE_DN` entities are removed automatically after the restart.

## v1.0.0 (5 Dec 2026)

First public release.
