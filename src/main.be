# TX Ultimate driver with multi-tap detection and LED management
# Hardware: 1-4 physical relays, 10 touch channels, 28-32 LEDs (EU/US variants)
# Template: {"NAME":"TX Ultimate 4","ARCH":"ESP32","GPIO":[0,0,0,0,0,3872,0,0,0,1376,0,0,0,225,224,3232,0,480,3200,227,0,0,3840,226,0,0,0,0,228,229,230,231,0,0,0,0],"FLAG":0,"BASE":1}
# Respects SetOption114 for relay control

import mqtt
import json
import string
import settings
import rendering
import txu_touch
import animations
import gui
import helpers

class TXUltimate : Driver
  static HARDWARE_HOLD_MS = 5000  # the touch controller sends its own hold this long after landing
  static MULTI_CHANNEL = 11       # the touch controller's own code for multi-touch
  static CLEANUP_MS = 5000        # how long the HA cleanup collects retained discovery configs

  var touch
  var config

  var device_topic
  var device_name
  var device_mac
  var led_count
  var nightligh_status

  var renderer
  var layer_background
  var layer_power
  var layer_tap
  var layer_effects
  var segment_layers
  var segment_states
  var segment_colors_hsv  # HSV storage: {name: {h: 0-359, s: 0-100, v: 0-100}}

  var tap_count
  var sequential_tap_channels
  var tap_cooldown
  var contending_zones       # zones still in contention this sequence

  var press_channel          # channel of the finger that is down, nil when no press is open
  var press_start            # tasmota.millis() when that finger landed
  var press_holds            # sorted hold minimums (ms) that apply to press_channel
  var hold_active_ms         # highest hold minimum the open press reached, nil if none yet

  var cleanup_running        # true while an HA discovery cleanup is collecting configs

  def init(tx, rx)
    if !tx
      tx = 19
    end

    if !rx
      rx = 22
    end

    self.config = settings()

    self.touch = txu_touch(tx, rx, 115200)
    self.touch
      .on_press(/channel -> self._do_press(channel))
      .on_tap(/channel, duration -> self._do_release(channel, duration))
      .on_hold(/channel -> self._do_hold(channel, self.HARDWARE_HOLD_MS))
      .on_multi(/-> self._do_multi())
      .on_swipe_up(/start, stop, duration -> self._do_swipe_up(start, stop, duration))
      .on_swipe_down(/start, stop, duration -> self._do_swipe_down(start, stop, duration))

    var status = tasmota.cmd("Status")["Status"]
    self.device_topic = status["Topic"]
    self.device_name = status["DeviceName"]
    self.device_mac = tasmota.wifi()["mac"]
    self.led_count = tasmota.cmd("Pixels")["Pixels"]

    self.renderer = rendering(self.led_count)

    var power_mask = helpers.flatten_unique(helpers.pluck(self.config.power_relays, 'leds'))

    self.layer_background = self.renderer.create_layer("background", 0, nil)

    # Initialize segments without relay association
    self.segment_layers = {}
    self.segment_states = {}
    self.segment_colors_hsv = {}  # HSV storage
    var total_segments = size(self.config.segments)

    for i:0..total_segments-1
      var segment = self.config.segments[i]
      var segment_priority = 20 + (total_segments - i)
      var segment_name = segment['name']

      var layer_id = self.renderer.create_layer(
        segment_name,
        segment_priority,
        segment['leds']
      )

      self.segment_layers[segment_name] = layer_id
      self.segment_states[segment_name] = false  # All segments start as OFF

      # Convert initial hex color to HSV for storage
      var initial_hex = segment['color']
      var initial_rgb = helpers.hex_to_rgb(initial_hex)
      var initial_hsv = helpers.rgb_to_hsv(initial_rgb['r'], initial_rgb['g'], initial_rgb['b'])
      self.segment_colors_hsv[segment_name] = initial_hsv
    end

    self.layer_power = self.renderer.create_layer("power", 30, power_mask)
    self.layer_tap = self.renderer.create_layer("tap", 100, self._tap_led_mask())
    self.layer_effects = self.renderer.create_layer("effects", 200, nil)

    self.renderer.clear_layer(self.layer_background, self.config.led_background_color)

    self.tap_count = 0
    self.sequential_tap_channels = []
    self.tap_cooldown = false
    self.contending_zones = []

    self.press_channel = nil
    self.press_start = nil
    self.press_holds = []
    self.hold_active_ms = nil

    # for i:0..size(self.config.power_relays)-1
    #     var relay_config = self.config.power_relays[i]
    #     tasmota.cmd(f"FriendlyName{relay_config['relay']} Relay{relay_config['relay']}")
    # end

    self._set_leds_from_power()

    # Initialize relay-linked segments to match current relay states (sync_relays=false: relay → segment only)
    self._update_relay_linked_segments()

    tasmota.add_driver(self)

    self.cleanup_running = false
    tasmota.add_cmd('TxuCleanup', /cmd, idx, payload -> self._cmd_cleanup(payload))

    # Segment commands from HA. Tasmota keeps subscriptions across (re)connects, so this
    # is done once; segment changes restart Berry.
    for segment : self.config.segments
      mqtt.subscribe(helpers.sanitize_topic(f"txu/{self.device_topic}/segment/{segment['name']}/set"))
    end

    # Publish HA discovery — retries until connected
    self._publish_discovery()

    self._do_buzzer()
    self._play_startup_animation()
  end



  def every_50ms()
    self.touch.poll()
    self._update_hold_feedback()

    # Render handles animation updates and LED output
    self.renderer.render()
  end

  def set_power_handler(cmd, idx)
    self._set_leds_from_power()
    self._update_relay_linked_segments()
  end

  def json_append()
    # Add segment states to telemetry
    var segments_json = "\"TXU_Segments\":{"
    var first = true

    for segment_name : self.segment_states.keys()
      if !first
        segments_json += ","
      end
      first = false

      var state = self.segment_states[segment_name] ? "ON" : "OFF"
      segments_json += f"\"{segment_name}\":\"{state}\""
    end

    segments_json += "}"
    tasmota.response_append(segments_json)
  end

  def mqtt_data(topic, idx, payload_s, payload_b)
    # Handle MQTT commands for segment lights
    if string.find(topic, f"txu/{self.device_topic}/segment/") == 0
      var segment_start = size(f"txu/{self.device_topic}/segment/")
      var segment_end = string.find(topic, "/set", segment_start)

      if segment_end > segment_start
        # Topic contains sanitized segment name — reverse-match to find original
        var safe_name = topic[segment_start..segment_end-1]
        var segment_name = nil
        for seg : self.config.segments
          if helpers.sanitize_topic(seg['name']) == safe_name
            segment_name = seg['name']
            break
          end
        end
        if segment_name == nil
          return false
        end

        try
          var cmd = json.load(payload_s)

          # Get current HSV
          var current_hsv = self.segment_colors_hsv[segment_name]
          var new_h = current_hsv['h']
          var new_s = current_hsv['s']
          var new_v = current_hsv['v']
          var color_changed = false

          # Handle brightness-only command
          if cmd.contains('brightness') && !cmd.contains('color')
            new_v = int((real(cmd['brightness']) / 255.0) * 100.0)
            color_changed = true
          end

          # Handle color command (with or without brightness)
          if cmd.contains('color') && cmd['color'].contains('r') && cmd['color'].contains('g') && cmd['color'].contains('b')
            var ha_r = cmd['color']['r']
            var ha_g = cmd['color']['g']
            var ha_b = cmd['color']['b']

            # HA sends "full brightness" RGB, convert to HSV to get H and S
            var ha_hsv = helpers.rgb_to_hsv(ha_r, ha_g, ha_b)
            new_h = ha_hsv['h']
            new_s = ha_hsv['s']

            # If brightness is specified, use it for V
            if cmd.contains('brightness')
              new_v = int((real(cmd['brightness']) / 255.0) * 100.0)
            end

            color_changed = true
          end

          # Apply color change
          if color_changed
            self._set_segment_color(segment_name, new_h, new_s, new_v, false)

            # Publish confirmation back to HA
            if self.segment_states[segment_name]
              self._publish_light_state(segment_name, true)
            end
          end

          # Handle state change
          if cmd.contains('state')
            var state = cmd['state']
            if state == "ON"
              # sync_relays=true: segment change should update linked relays
              self._set_light_state(segment_name, true, true)
            elif state == "OFF"
              self._set_light_state(segment_name, false, true)
            end
          end

        except .. as e, m
          # Fallback to simple ON/OFF payload
          print(f"MQTT parse error for {segment_name}: {e} - {m}")
          if payload_s == "ON"
            self._set_light_state(segment_name, true, true)
          elif payload_s == "OFF"
            self._set_light_state(segment_name, false, true)
          end
        end

        return true  # Indicate we handled this message
      end
    end

    return false  # Let Tasmota handle other messages
  end



  def _do_press(channel)
    tasmota.remove_timer("txu_tap")
    self._end_press()
    self.press_channel = channel
    self.press_start = tasmota.millis()
    self.press_holds = self._hold_minimums(channel)
  end

  def _do_release(channel, duration)
    var mins = self._hold_minimums(channel)
    if duration != nil && size(mins) > 0 && duration >= mins[0]
      self._do_hold(channel, duration)
      return
    end
    self._end_press()
    self._track_tap(channel)
  end

  def _do_hold(channel, duration)
    # The hold level the feedback reached; its immediate holds have fired already
    var active_ms = self.hold_active_ms
    self._end_press()
    # Taps before the hold fire first; nothing happens if the hold feedback already did this
    self._complete_tap_sequence()

    var matches = self._hold_matches(channel, duration)
    if size(matches) == 0
      return
    end

    if size(matches) > 1 && self.config.multi_zone_behavior == 'cancel'
      self._play_cancel_animation()
      return
    end

    # The level this press reached: the highest hold minimum on the channel up to duration
    var level_ms = nil
    for min_ms : self._hold_minimums(channel)
      if min_ms <= duration
        level_ms = min_ms
      end
    end
    var to_fire = []
    for match : matches
      if !(level_ms == active_ms && match[1].find('immediate', false))
        to_fire.push(match)
      end
    end
    self._fire_holds(to_fire, duration)
  end

  # Relay actions and events for hold matches ([zone, hold, count])
  def _fire_holds(matches, duration)
    if size(matches) == 0
      return
    end
    self._do_buzzer()
    var setoption114 = tasmota.get_option(114)

    for match : matches
      var hold = match[1]
      if !setoption114
        self._apply_relay_actions(
          hold.find('on', []),
          hold.find('off', []),
          hold.find('toggle', [])
        )
      end
      var data = {
        'count': match[2],
        'min_ms': hold.find('min_ms', self.HARDWARE_HOLD_MS),
        'duration': duration
      }
      self._send_event(self._event_name_hold(match[0], match[2]), data)
    end
  end

  def _do_multi()
    self._end_press()
    self._track_tap(self.MULTI_CHANNEL)
  end

  def _do_swipe_up(start, stop, duration)
    self._end_press()
    self._cancel_tap_sequence(false)
    self._apply_relay_actions(
      self.config.swipe_up_on_relays,
      self.config.swipe_up_off_relays,
      self.config.swipe_up_toggle_relays
    )
    var data = {'start': start, 'stop': stop, 'length': start - stop + 1}
    if duration != nil
      data['duration'] = duration
    end
    self._send_event(self._event_name_swipe_up(), data)
  end

  def _do_swipe_down(start, stop, duration)
    self._end_press()
    self._cancel_tap_sequence(false)
    self._apply_relay_actions(
      self.config.swipe_down_on_relays,
      self.config.swipe_down_off_relays,
      self.config.swipe_down_toggle_relays
    )
    var data = {'start': start, 'stop': stop, 'length': stop - start + 1}
    if duration != nil
      data['duration'] = duration
    end
    self._send_event(self._event_name_swipe_down(), data)
  end

  # Sorted, distinct hold minimums (ms) of the hold-enabled zones on a channel
  def _hold_minimums(channel)
    var mins = []
    for zone : self.config.zones
      if zone.find('hold_enabled', false) && helpers.contains(zone.find('channels', []), channel)
        for hold : zone.find('holds', [])
          var min_ms = hold.find('min_ms', self.HARDWARE_HOLD_MS)
          if !helpers.contains(mins, min_ms)
            var i = 0
            while i < size(mins) && mins[i] < min_ms
              i += 1
            end
            mins.insert(i, min_ms)
          end
        end
      end
    end
    return mins
  end

  # Holds that would fire for a press of this duration: [[zone, hold], ...]. Each zone
  # offers its hold with the highest minimum reached; best-match then keeps the highest
  # minimum, then the fewest channels. 'cancel' is left to the caller.
  def _hold_matches(channel, duration)
    var matches = []
    for zone : self.config.zones
      if zone.find('hold_enabled', false) && helpers.contains(zone.find('channels', []), channel)
        # Holds are sorted by min_ms, so the last one reached is the best, and its
        # position is its number
        var best = nil
        var holds = zone.find('holds', [])
        for i:0..size(holds)-1
          if holds[i].find('min_ms', self.HARDWARE_HOLD_MS) <= duration
            best = [zone, holds[i], i + 1]
          end
        end
        if best != nil
          matches.push(best)
        end
      end
    end

    if self.config.multi_zone_behavior == 'best-match'
      var best = []
      for match : matches
        var min_ms = match[1].find('min_ms', self.HARDWARE_HOLD_MS)
        var n = size(match[0].find('channels', []))
        if size(best) > 0
          var best_min = best[0][1].find('min_ms', self.HARDWARE_HOLD_MS)
          var best_n = size(best[0][0].find('channels', []))
          if min_ms < best_min || (min_ms == best_min && n > best_n)
            continue  # worse than the current best
          elif min_ms == best_min && n == best_n
            best.push(match)  # identical match, fires together
            continue
          end
        end
        best = [match]  # first or better match
      end
      matches = best
    end
    return matches
  end

  # Called every 50 ms. While a finger is down, shows the LEDs of the hold that would fire
  # if it were released now. When the first hold becomes active, the pending taps fire first.
  def _update_hold_feedback()
    if self.press_channel == nil || size(self.press_holds) == 0
      return
    end

    var duration = tasmota.millis() - self.press_start  # stays correct across the millis() wrap
    var reached = nil
    for min_ms : self.press_holds
      if duration < min_ms
        break
      end
      reached = min_ms
    end
    if reached == nil || reached == self.hold_active_ms
      return
    end

    if self.hold_active_ms == nil
      self._complete_tap_sequence()
    end
    self.hold_active_ms = reached

    if self.config.tap_led_mode != 'accumulate'
      self.renderer.clear_layer(self.layer_tap, '')
    end
    var matches = self._hold_matches(self.press_channel, reached)
    if size(matches) > 1 && self.config.multi_zone_behavior == 'cancel'
      return  # ambiguous: nothing would fire, so nothing is shown
    end
    var immediate = []
    for match : matches
      var leds = match[1].find('leds', [])
      if size(leds) > 0
        self.renderer.set_layer(self.layer_tap, leds, match[1].find('color', '#080800'))
      end
      if match[1].find('immediate', false)
        immediate.push(match)
      end
    end
    # Holds marked immediate fire now; _do_hold skips them when the press ends at this level
    self._fire_holds(immediate, duration)
  end

  # The open press ended (release, hold, multi-touch or swipe): clear its hold LEDs
  def _end_press()
    if self.hold_active_ms != nil
      self.renderer.clear_layer(self.layer_tap, '')
    end
    self.press_channel = nil
    self.press_start = nil
    self.press_holds = []
    self.hold_active_ms = nil
  end



  def _track_tap(channel)
    if self.tap_cooldown
      # Ignore tap but keep the cooldown timer rolling
      self._arm_tap_timer()
      return
    end

    # Accumulate this tap
    self.tap_count += 1
    self.sequential_tap_channels += [channel]
    self._arm_tap_timer()

    # Recompute contending zones
    self.contending_zones = self._get_contending_zones()

    # No zones left — all eliminated by this channel combination
    if size(self.contending_zones) == 0
      self._cancel_tap_sequence(false)
      return
    end

    # Update LED feedback for current contending zones
    self._update_tap_leds()

    # Taps marked immediate fire now; the sequence stays open
    if !self._tap_ambiguous()
      self._fire_tap_sequence(true)
    end

    # Check if we have hit or exceeded the effective maximum for the contending set
    var eff_max = self._effective_max_taps(self.contending_zones)

    if self.tap_count == eff_max
      # Reached the deepest configured tap depth.
      # Fire modes execute immediately; cancel modes wait for the timeout to fire naturally.
      var behavior = self.config.max_tap_behavior

      if behavior == 'fire-restart'
        self._fire_tap_sequence(false)
        self.tap_count = 0
        self.sequential_tap_channels = []
        self.contending_zones = []
        self._update_tap_leds()
      elif behavior == 'fire-cooldown'
        self._fire_tap_sequence(false)
        self.tap_cooldown = true
      end
      # cancel-cooldown / cancel-restart: fall through, timeout fires the action naturally

    elif self.tap_count > eff_max
      # Exceeded max — only reachable for cancel modes since fire modes already
      # reset or entered cooldown when tap_count hit eff_max
      var behavior = self.config.max_tap_behavior

      if behavior == 'cancel-cooldown'
        self._cancel_tap_sequence(true)
      elif behavior == 'cancel-restart'
        self._play_cancel_animation()
        self.tap_count = 0
        self.sequential_tap_channels = []
        self.contending_zones = []
        self._update_tap_leds()
      end
    end
  end

  def _multi_zone()
    return {
      'name': 'Multi-Touch',
      'multi': true,
      'channels': [self.MULTI_CHANNEL],
      'tap_enabled': true,
      'taps': self.config.multi_taps
    }
  end

  def _get_contending_zones()
    var result = []
    for zone : self.config.zones + [self._multi_zone()]
      if !zone.find('tap_enabled', true)
        continue
      end
      var zone_channels = zone['channels']
      var all_match = true
      for ch : self.sequential_tap_channels
        if !helpers.contains(zone_channels, ch)
          all_match = false
          break
        end
      end
      if all_match
        result.push(zone)
      end
    end
    return result
  end

  def _effective_max_taps(zones)
    var max_depth = 0
    for zone : zones
      var depth = size(zone.find('taps', []))
      if depth > max_depth
        max_depth = depth
      end
    end
    return max_depth
  end

  def _arm_tap_timer()
    tasmota.remove_timer("txu_tap")
    tasmota.set_timer(self.config.tap_window, /-> self._complete_tap_sequence(), "txu_tap")
  end

  # End the tap sequence: fire the taps counted so far (or play the cancel animation if
  # nothing fires), then reset. Runs when the tap window expires and when a hold starts.
  # A cooldown just ends; with no taps pending nothing fires.
  def _complete_tap_sequence()
    if !self.tap_cooldown && self.tap_count > 0
      if !self._fire_tap_sequence(false)
        self._play_cancel_animation()
      end
    end
    self._cancel_tap_sequence(false)
  end

  # True when several zones still contend and multi_zone_behavior is 'cancel'
  def _tap_ambiguous()
    return size(self.contending_zones) > 1 && self.config.multi_zone_behavior == 'cancel'
  end

  # Taps that would fire for the current count: [[zone, tap], ...]. Zones without a tap
  # at this count are left out; best-match keeps those with the fewest channels.
  # 'cancel' is left to the caller (_tap_ambiguous).
  def _tap_matches()
    var depth_idx = self.tap_count - 1  # 0-indexed
    var matches = []
    if depth_idx < 0
      return matches
    end
    for zone : self.contending_zones
      var zone_taps = zone.find('taps', [])
      if depth_idx < size(zone_taps)
        matches.push([zone, zone_taps[depth_idx]])
      end
    end

    if self.config.multi_zone_behavior == 'best-match'
      var best = []
      for match : matches
        var n = size(match[0].find('channels', []))
        if size(best) == 0 || n < size(best[0][0].find('channels', []))
          best = [match]
        elif n == size(best[0][0].find('channels', []))
          best.push(match)
        end
      end
      matches = best
    end
    return matches
  end

  # immediate: true fires only the matching taps marked immediate (during the sequence),
  # false only the others (when it ends), so no tap fires twice. Returns whether any tap
  # matched, fired now or earlier.
  def _fire_tap_sequence(immediate)
    if self.tap_count == 0 || size(self.contending_zones) == 0
      return false
    end

    if self._tap_ambiguous()
      self._play_cancel_animation()
      return false
    end

    var matches = self._tap_matches()
    var to_fire = []
    for match : matches
      if match[1].find('immediate', false) == immediate
        to_fire.push(match)
      end
    end
    if size(to_fire) > 0
      self._do_buzzer()
    end
    var setoption114 = tasmota.get_option(114)

    for match : to_fire
      var zone = match[0]
      var tap_config = match[1]
      if !setoption114
        self._apply_relay_actions(
          tap_config.find('on', []),
          tap_config.find('off', []),
          tap_config.find('toggle', [])
        )
      end

      var data = {'count': self.tap_count}
      if zone.find('multi', false)
        self._send_event(self._event_name_multi(self.tap_count), data)
      else
        self._send_event(self._event_name_tap(zone, self.tap_count), data)
      end
    end

    return size(matches) > 0
  end

  def _cancel_tap_sequence(enter_cooldown)
    self.tap_count = 0
    self.sequential_tap_channels = []
    self.contending_zones = []
    self._update_tap_leds()

    if enter_cooldown
      self.tap_cooldown = true
      self._arm_tap_timer()
      self._play_cancel_animation()
    else
      self.tap_cooldown = false
      tasmota.remove_timer("txu_tap")
    end
  end

  def _update_tap_leds()
    if self.tap_count == 0
      # Always clear on reset regardless of mode
      self.renderer.clear_layer(self.layer_tap, '')
      return
    end

    # Replace mode: clear first so only current depth shows.
    # Accumulate mode: retain previous tap LEDs, just add current depth.
    if self.config.tap_led_mode != 'accumulate'
      self.renderer.clear_layer(self.layer_tap, '')
    end

    # Show what would fire if the sequence ended now
    if self._tap_ambiguous()
      return
    end
    for match : self._tap_matches()
      var leds = match[1].find('leds', [])
      if size(leds) > 0
        self.renderer.set_layer(self.layer_tap, leds, match[1].find('color', '#080800'))
      end
    end
  end

  # All LEDs used for tap and hold feedback, including multi-touch taps
  def _tap_led_mask()
    var lists = []
    for zone : self.config.zones + [self._multi_zone()]
      for tap : zone.find('taps', [])
        lists.push(tap.find('leds', []))
      end
      for hold : zone.find('holds', [])
        lists.push(hold.find('leds', []))
      end
    end
    return helpers.flatten_unique(lists)
  end

  # Rebuild the tap layer after a zone or multi-touch change, so new feedback LEDs work
  # without a restart. Any open sequence or hold feedback is reset.
  def _rebuild_tap_layer()
    self._end_press()
    self._cancel_tap_sequence(false)
    self.renderer.remove_layer(self.layer_tap)
    self.layer_tap = self.renderer.create_layer("tap", 100, self._tap_led_mask())
  end



  def _apply_relay_actions(on_relays, off_relays, toggle_relays)
    for relay : on_relays
      tasmota.set_power(relay-1, true)
    end
    for relay : off_relays
      tasmota.set_power(relay-1, false)
    end
    # Use smart toggle for coordinated relay toggling
    self._smart_toggle_relays(toggle_relays)
  end

  def _smart_toggle_relays(relays)
    if size(relays) == 0
      return
    end

    if size(relays) == 1
      tasmota.set_power(relays[0]-1, !tasmota.get_power(relays[0]-1))
      return
    end

    # Get toggle mode from config
    var mode = self.config.smart_toggle_mode
    
    # Count ON and OFF relays
    var on_count = 0
    var off_count = 0
    for i:0..size(relays)-1
      if tasmota.get_power(relays[i]-1)
        on_count += 1
      else
        off_count += 1
      end
    end

    var target_state = true  # Default: turn all ON

    # Apply logic based on mode
    if mode == 'majority_off_all_on'
      # If 50% or more are OFF → all ON, else → all OFF
      target_state = (off_count >= on_count)
    elif mode == 'majority_on_all_off'
      # If 50% or more are ON → all OFF, else → all ON
      target_state = !(on_count >= off_count)
    elif mode == 'any_on_all_off'
      # If any relay is ON → all OFF, else → all ON
      target_state = (on_count == 0)
    elif mode == 'individual'
      # Each relay toggles independently
      for i:0..size(relays)-1
        tasmota.set_power(relays[i]-1, !tasmota.get_power(relays[i]-1))
      end
      return
    else
      # Default (nil, 'any_off_all_on', or invalid): If any OFF → all ON, else → all OFF
      target_state = (off_count > 0)
    end

    # Apply target state to all relays
    for i:0..size(relays)-1
      tasmota.set_power(relays[i]-1, target_state)
    end
  end

  def _do_buzzer(value, trigger, msg)
    if self.config.buzzer_enabled
      tasmota.cmd('Buzzer')
    end
  end

  def _play_startup_animation()
    var startup_preset = self.config.startup_animation

    if startup_preset != ""
      var anim_callback = self._get_animation_callback(startup_preset, nil)

      if anim_callback != nil
        self.renderer.clear_layer(self.layer_effects, '')
        self.renderer.animate_layer(self.layer_effects, anim_callback, 1500, true)
      end
    end
  end

  def _play_cancel_animation()
    var cancel_preset = self.config.cancel_animation

    # If no animation selected, don't play any animation
    if cancel_preset == ""
      return
    end

    # Try to play the configured animation
    var anim_callback = self._get_animation_callback(cancel_preset, nil)

    if anim_callback != nil
      self.renderer.clear_layer(self.layer_effects, '')
      self.renderer.animate_layer(self.layer_effects, anim_callback, 300, true)
    end
  end



  def _set_leds_from_power()
    for i:0..size(self.config.power_relays)-1
      var relay_config = self.config.power_relays[i]
      var state = tasmota.get_power(relay_config['relay']-1)
      var leds = relay_config['leds']
      var color = state ? relay_config['on_color'] : relay_config['off_color']

      self.renderer.set_layer(self.layer_power, leds, color)
    end
  end

  def _update_relay_linked_segments()
    # Update segments linked to relays (relay state → segment state)
    for segment : self.config.segments
      var relay_array = segment.find('relay', [])

      if size(relay_array) > 0
        # This segment is linked to relay(s)
        # Check if ANY of the linked relays are ON
        var any_relay_on = false
        for relay_num : relay_array
          if tasmota.get_power(relay_num - 1)
            any_relay_on = true
            break
          end
        end

        # Update segment state to match relay state
        var segment_name = segment['name']
        var should_be_on = any_relay_on

        # Only update if state changed
        if self.segment_states[segment_name] != should_be_on
          # sync_relays=false: relay → segment only, don't sync back to relays
          self._set_light_state(segment_name, should_be_on, false)
        end
      end
    end
  end

  def _update_linked_relays(segment_name, segment_state)
    # Update relays linked to this segment (segment state → relay state)

    # Find the segment config
    var segment = helpers.find_by(self.config.segments, 'name', segment_name)

    if segment == nil
      return
    end

    var relay_array = segment.find('relay', [])

    if size(relay_array) > 0
      # This segment is linked to relay(s)
      # Update all linked relays to match segment state
      for relay_num : relay_array
        var current_relay_state = tasmota.get_power(relay_num - 1)

        # Only change relay if it differs from segment state
        if current_relay_state != segment_state
          tasmota.set_power(relay_num - 1, segment_state)
        end
      end
    end
  end

  def _set_light_state(segment_name, state, sync_relays)
    # Update segment state
    if !self.segment_states.contains(segment_name)
      return
    end

    # Check if state actually changed
    if self.segment_states[segment_name] == state
      return
    end

    self.segment_states[segment_name] = state
    var layer_id = self.segment_layers[segment_name]

    # Find segment config
    var segment = helpers.find_by(self.config.segments, 'name', segment_name)

    if segment
      if state
        var animation_name = segment.find('animation', nil)

        if animation_name != nil && animation_name != ""
          # Find animation preset and create callback
          var anim_callback = self._get_animation_callback(animation_name, segment['leds'])

          if anim_callback != nil
            self.renderer.animate_layer(layer_id, anim_callback, 999999, false)
          else
            # Invalid animation, fall back to static color
            self.renderer.stop_layer_animation(layer_id)
            var hsv = self.segment_colors_hsv[segment_name]
            var current_color = helpers.hsv_to_hex(hsv['h'], hsv['s'], hsv['v'])
            self.renderer.clear_layer(layer_id, current_color)
          end
        else
          # No animation, use current segment color (from HSV memory)
          self.renderer.stop_layer_animation(layer_id)
          var hsv = self.segment_colors_hsv[segment_name]
          var current_color = helpers.hsv_to_hex(hsv['h'], hsv['s'], hsv['v'])
          self.renderer.clear_layer(layer_id, current_color)
        end
      else
        self.renderer.stop_layer_animation(layer_id)
        self.renderer.clear_layer(layer_id, '')
      end

      # Publish state back to MQTT/HA
      self._publish_light_state(segment_name, state)

      # Sync linked relays if requested (segment → relay)
      if sync_relays
        self._update_linked_relays(segment_name, state)
      end
    end
  end

  def _set_segment_color(segment_name, h, s, v, publish_mqtt)
    # Update in-memory HSV color for segment
    if !self.segment_colors_hsv.contains(segment_name)
      return false
    end

    self.segment_colors_hsv[segment_name] = {'h': h, 's': s, 'v': v}

    # If segment is currently ON and not animated, update the display
    if self.segment_states[segment_name]
      # Find segment config to check if it has animation
      var segment = helpers.find_by(self.config.segments, 'name', segment_name)

      if segment
        var animation_name = segment.find('animation', nil)
        if animation_name == nil || animation_name == ""
          # No animation, update color immediately
          # Convert HSV to hex for rendering
          var color_hex = helpers.hsv_to_hex(h, s, v)
          var layer_id = self.segment_layers[segment_name]
          self.renderer.clear_layer(layer_id, color_hex)

          # Publish new color state to MQTT/HA if requested
          if publish_mqtt
            self._publish_light_state(segment_name, true)
          end
        end
      end
    end

    return true
  end

  def _get_animation_callback(preset_name, led_mask)
    # Find preset in config
    var preset = helpers.find_by(self.config.animation_presets, 'name', preset_name)

    if preset == nil
      return nil
    end

    var anim_type = preset['type']

    # Create animation callback based on type
    if anim_type == "kitt_scanner"
      var color = preset.find('color', '#FF0000')
      var trail = preset.find('trail_length', 3)
      var speed = preset.find('speed_led_ms', 50)
      return animations.kitt_scanner(color, led_mask, trail, nil, speed)

    elif anim_type == "pulse"
      var color = preset.find('color', '#FF0000')
      var min_bright = preset.find('min_brightness', 0.1)
      var max_bright = preset.find('max_brightness', 1.0)
      var duration = preset.find('duration_ms', 2000)
      var cycles = preset.find('cycles', 1.0)
      return animations.pulse(color, min_bright, max_bright, duration, cycles)

    elif anim_type == "pixel_spin"
      var colors = preset.find('colors', '#FF0000')
      var trail = preset.find('trail_length', 2)
      var duration = preset.find('duration_ms', 2000)
      var cycles = preset.find('cycles', 1.0)
      var reverse = preset.find('reverse', false)
      return animations.pixel_spin(colors, trail, duration, cycles, reverse)

    elif anim_type == "pixel_fill"
      var colors = preset.find('colors', ['#FF0000'])
      var duration = preset.find('duration_ms', 1000)
      var reverse = preset.find('reverse', false)
      return animations.pixel_fill(colors, duration, reverse)

    elif anim_type == "strobe"
      var color = preset.find('color', '#FF0000')
      var flashes = preset.find('flashes', 3)
      var duration = preset.find('duration_ms', 300)
      var duty = preset.find('duty_cycle', 0.3)
      return animations.strobe(color, flashes, duration, duty)

    elif anim_type == "wave"
      var color = preset.find('color', '#FF0000')
      var wave_len = preset.find('wave_length', 8)
      var duration = preset.find('duration_ms', 2000)
      var reverse = preset.find('reverse', false)
      return animations.wave(color, wave_len, duration, reverse)

    else
      return nil
    end
  end



  def _publish_discovery()
    tasmota.remove_timer("txu_discovery")
    if !mqtt.connected() || self.cleanup_running
      tasmota.set_timer(1000, /-> self._publish_discovery(), "txu_discovery")
      return
    end

    for event_name : self._event_names()
      self._publish_event(event_name)
    end
    for segment : self.config.segments
      self._publish_light(segment['name'], segment['friendly_name'])
      self._publish_light_state(segment['name'], self.segment_states[segment['name']])
    end

    # With the empty defaults every entity would count as stale
    if self.config.loaded
      self._cleanup_discovery(self.device_topic)
    else
      tasmota.log("TXU: config not loaded, HA cleanup skipped (run TxuCleanup to force)", 2)
    end
  end

  def _publish_event(event_name)
    var topic = self._discovery_topic_event(event_name)
    var payload =
      "{"
        + "\"name\":\"" + event_name + "\","
        + "\"unique_id\":\"" + helpers.sanitize_topic(self.device_topic + "_event_" + event_name) + "\","
        + "\"state_topic\":\"" + helpers.sanitize_topic("txu/" + self.device_topic + "/event/" + event_name) + "\","
        + "\"event_types\":[\"fired\"],"
        + "\"device\":{"
          + "\"identifiers\":[\"" + self.device_topic + "\"],"
          + "\"name\":\"" + self.device_name + "\","
          + "\"manufacturer\":\"Sonoff\","
          + "\"model\":\"TX Ultimate\","
          + "\"connections\":[[\"mac\",\"" + self.device_mac + "\"],"
          + "[\"topic\",\"" + self.device_topic + "\"]]"
        + "}"
      + "}"
    mqtt.publish(topic, payload, true)
  end

  def _publish_light(segment_name, friendly_name)
    # Find segment to determine if it has animation
    var segment = helpers.find_by(self.config.segments, 'name', segment_name)

    var topic = self._discovery_topic_light(segment_name)

    # Determine color mode based on animation
    var has_animation = false
    if segment
      var animation_name = segment.find('animation', nil)
      has_animation = animation_name != nil && animation_name != ""
    end

    var color_modes = has_animation ? "[\"onoff\"]" : "[\"rgb\"]"

    var payload =
      "{"
        + "\"~\":\"" + helpers.sanitize_topic("txu/" + self.device_topic + "/segment/" + segment_name) + "\","
        + "\"name\":\"" + friendly_name + "\","
        + "\"unique_id\":\"" + helpers.sanitize_topic(self.device_topic + "_segment_" + segment_name) + "\","
        + "\"command_topic\":\"~/set\","
        + "\"state_topic\":\"~/state\","
        + "\"schema\":\"json\","
        + "\"supported_color_modes\":" + color_modes + ","
        + "\"payload_on\":\"ON\","
        + "\"payload_off\":\"OFF\","
        + "\"device\":{"
          + "\"identifiers\":[\"" + self.device_topic + "\"],"
          + "\"name\":\"" + self.device_name + "\","
          + "\"manufacturer\":\"Sonoff\","
          + "\"model\":\"TX Ultimate\","
          + "\"connections\":[[\"mac\",\"" + self.device_mac + "\"],"
          + "[\"topic\",\"" + self.device_topic + "\"]]"
        + "}"
      + "}"

    mqtt.publish(topic, payload, true)
  end

  def _publish_light_state(segment_name, state)
    # Find segment to determine if it has animation
    var segment = helpers.find_by(self.config.segments, 'name', segment_name)

    var topic = helpers.sanitize_topic("txu/" + self.device_topic + "/segment/" + segment_name + "/state")
    var payload = "{\"state\":\"" + (state ? "ON" : "OFF") + "\""

    # Add color for non-animated segments
    if segment
      var animation_name = segment.find('animation', nil)
      var has_animation = animation_name != nil && animation_name != ""

      if !has_animation && state
        # Get current HSV and convert to RGB + brightness for HA
        var hsv = self.segment_colors_hsv[segment_name]

        # Brightness is V component (0-100 → 0-255 for HA)
        var brightness = int((real(hsv['v']) / 100.0) * 255.0)

        # For HA, we need to report "full saturation" RGB + separate brightness
        # So convert HSV with V=100, then report brightness separately
        var full_rgb = helpers.hsv_to_rgb(hsv['h'], hsv['s'], 100)

        payload += ",\"brightness\":" + str(brightness)
        payload += ",\"color_mode\":\"rgb\",\"color\":{\"r\":" + str(full_rgb['r']) + ",\"g\":" + str(full_rgb['g']) + ",\"b\":" + str(full_rgb['b']) + "}"
      end
    end

    payload += "}"
    mqtt.publish(topic, payload, true)
  end

  def _discovery_topic_event(event_name)
    return helpers.sanitize_topic("homeassistant/event/" + self.device_topic + "/" + event_name + "/config")
  end

  def _discovery_topic_light(segment_name)
    return helpers.sanitize_topic("homeassistant/light/" + self.device_topic + "/" + segment_name + "/config")
  end

  def _cleanup_discovery(device_topic)
    var current = []
    if device_topic == self.device_topic
      for event_name : self._event_names()
        current.push(self._discovery_topic_event(event_name))
      end
      for segment : self.config.segments
        current.push(self._discovery_topic_light(segment['name']))
      end
    end

    var patterns = [
      helpers.sanitize_topic("homeassistant/event/" + device_topic + "/+/config"),
      helpers.sanitize_topic("homeassistant/light/" + device_topic + "/+/config")
    ]
    var removed = [0]  # in a list so the callbacks can update it

    var on_config = def (topic, idx, payload_s, payload_b)
      if payload_s != nil && size(payload_s) > 0 && !helpers.contains(current, topic) && self._is_txu_discovery(payload_s)
        mqtt.publish(topic, "", true)
        tasmota.log("TXU: removed stale HA entity " + topic, 2)
        removed[0] += 1
      end
      return true
    end

    self.cleanup_running = true
    for pattern : patterns
      mqtt.subscribe(pattern, on_config)
    end

    # The broker sends the retained configs right after subscribing
    tasmota.set_timer(self.CLEANUP_MS, def ()
      for pattern : patterns
        mqtt.unsubscribe(pattern)
      end
      self.cleanup_running = false
      tasmota.log(f"TXU: HA cleanup for {device_topic} done, {removed[0]} removed", 2)
    end)
  end

  def _is_txu_discovery(payload_s)
    try
      return json.load(payload_s)['device']['model'] == 'TX Ultimate'
    except ..
      return false
    end
  end

  def _cmd_cleanup(payload)
    if !mqtt.connected() || self.cleanup_running
      tasmota.resp_cmnd_failed()
      return
    end
    var device_topic = (payload != nil && payload != '') ? payload : self.device_topic
    if string.find(device_topic, '+') >= 0 || string.find(device_topic, '#') >= 0 || string.find(device_topic, '/') >= 0
      tasmota.resp_cmnd_error()  # wildcards or levels could reach other devices
      return
    end
    self._cleanup_discovery(device_topic)
    tasmota.resp_cmnd_str(f"Cleanup started for {device_topic}, see log")
  end

  def _send_event(event_name, data)
    var topic = helpers.sanitize_topic("txu/" + self.device_topic + "/event/" + event_name)
    var payload = {'event_type': 'fired'}
    if data != nil
      for key : data.keys()
        payload[key] = data[key]
      end
    end
    mqtt.publish(topic, json.dump(payload))
  end



  def _event_names()
    var event_names = []

    for zone : self.config.zones
      if zone.find('tap_enabled', true)
        var zone_taps = zone.find('taps', [])
        for i:0..size(zone_taps)-1
          event_names.push(self._event_name_tap(zone, i + 1))
        end
      end
      if zone.find('hold_enabled', false)
        for i:0..size(zone.find('holds', []))-1
          event_names.push(self._event_name_hold(zone, i + 1))
        end
      end
    end

    for i:0..size(self.config.multi_taps)-1
      event_names.push(self._event_name_multi(i + 1))
    end
    event_names.push(self._event_name_swipe_up())
    event_names.push(self._event_name_swipe_down())

    # Combined event mode gives every count the same name
    var unique = []
    for name : event_names
      if !helpers.contains(unique, name)
        unique.push(name)
      end
    end
    return unique
  end

  # 'combined' event mode: one event per zone, the count attribute tells the taps apart
  def _event_name_tap(zone, count)
    if zone.find('event_mode', 'separate') == 'combined'
      return helpers.sanitize_topic(f"TAP_{zone['name']}")
    end
    return helpers.sanitize_topic(f"TAP_{zone['name']}_{count}")
  end

  # count: position in the zone's holds, which are sorted by min_ms (1 = shortest)
  def _event_name_hold(zone, count)
    if zone.find('event_mode', 'separate') == 'combined'
      return helpers.sanitize_topic(f"HOLD_{zone['name']}")
    end
    return helpers.sanitize_topic(f"HOLD_{zone['name']}_{count}")
  end

  def _event_name_multi(count)
    if self.config.multi_event_mode == 'combined'
      return "MULTI"
    end
    return f"MULTI_{count}"
  end

  def _event_name_swipe_up()
    return "SWIPE_UP"
  end

  def _event_name_swipe_down()
    return "SWIPE_DOWN"
  end
end

var txu = TXUltimate()
var txugui = gui(txu)