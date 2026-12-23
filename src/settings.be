# Configuration loader for TX Ultimate
# Reads txultimate.json and provides validated configuration access

import json
import helpers

class Settings
  var config_file  # Store the config filename
  var loaded       # true if the config came from the file, false if the defaults were used
  var led_background_color
  var startup_animation
  var cancel_animation
  var max_tap_behavior
  var tap_window
  var multi_zone_behavior
  var tap_led_mode
  var smart_toggle_mode
  var buzzer_enabled
  var animation_presets
  var power_relays
  var segments
  var multi_taps
  var multi_event_mode
  var swipe_up_on_relays
  var swipe_up_off_relays
  var swipe_up_toggle_relays
  var swipe_down_on_relays
  var swipe_down_off_relays
  var swipe_down_toggle_relays
  var zones

  def init(config_file)
    if !config_file
      config_file = "txultimate.json"
    end

    self.config_file = config_file
    self._load_config()
  end

  def _load_config()
    try
      var f = open(self.config_file, "r")
      var json_string = f.read()
      f.close()

      var config = json.load(json_string)

      self.led_background_color = config.find('led_background_color', '#000000')
      var sa = config.find('startup_animation', '')
      self.startup_animation = (sa != nil) ? sa : ''
      var ca = config.find('cancel_animation', '')
      self.cancel_animation = (ca != nil) ? ca : ''
      self.max_tap_behavior = config.find('max_tap_behavior', 'fire-cooldown')
      self.tap_window = config.find('tap_window', 700)
      self.multi_zone_behavior = config.find('multi_zone_behavior', 'fire-all')
      self.tap_led_mode = config.find('tap_led_mode', 'replace')
      var stm = config.find('smart_toggle_mode', 'any_off_all_on')
      self.smart_toggle_mode = (stm != nil) ? stm : 'any_off_all_on'
      self.buzzer_enabled = config.find('buzzer_enabled', true)

      self.animation_presets = config.find('animation_presets', [])
      self.power_relays = config.find('power_relays', [])
      self.segments = config.find('segments', [])
      self.zones = config.find('zones', [])

      # Convert the old single 'hold' block into the 'holds' list. A minimum of 5000 ms is
      # only reached by the hardware hold, which is when the old single hold fired.
      for zone : self.zones
        if zone.find('holds') == nil
          var hold = zone.find('hold')
          if hold == nil
            hold = {}
          end
          zone['holds'] = []
          if zone.find('hold_enabled', false)
            zone['holds'].push({
              'min_ms': 5000,
              'on': hold.find('on', []),
              'off': hold.find('off', []),
              'toggle': hold.find('toggle', [])
            })
          end
        end
        if zone.contains('hold')
          zone.remove('hold')
        end

        # Holds are numbered by minimum duration, shortest first (HOLD_{zone}_1 ...).
        # v2.0 hold names are dropped.
        zone['holds'] = helpers.sort_by(zone['holds'], 'min_ms', 5000)
        for hold : zone['holds']
          if hold.contains('name')
            hold.remove('name')
          end
        end
      end

      var multi = config.find('multi')
      if multi == nil
        multi = {}
      end
      self.multi_taps = multi.find('taps')
      if self.multi_taps == nil
        # v1 format: the single multi-touch action becomes tap 1, so its event stays available
        self.multi_taps = [{
          'leds': [],
          'color': '#080800',
          'on': multi.find('on_relays', []),
          'off': multi.find('off_relays', []),
          'toggle': multi.find('toggle_relays', [])
        }]
      end
      self.multi_event_mode = multi.find('event_mode', 'separate')

      var swipe_up = config.find('swipe_up', {})
      self.swipe_up_on_relays = swipe_up.find('on_relays', [])
      self.swipe_up_off_relays = swipe_up.find('off_relays', [])
      self.swipe_up_toggle_relays = swipe_up.find('toggle_relays', [])

      var swipe_down = config.find('swipe_down', {})
      self.swipe_down_on_relays = swipe_down.find('on_relays', [])
      self.swipe_down_off_relays = swipe_down.find('off_relays', [])
      self.swipe_down_toggle_relays = swipe_down.find('toggle_relays', [])

      self.loaded = true

    except .. as e, m
      print(f"Settings: Failed to load {self.config_file}: {e} - {m}")
      self._load_defaults()
    end
  end

  def _load_defaults()
    print("Settings: Loading default configuration")
    self.loaded = false
    self.led_background_color = '#000000'
    self.startup_animation = ''
    self.cancel_animation = ''
    self.max_tap_behavior = 'fire-cooldown'
    self.tap_window = 700
    self.multi_zone_behavior = 'fire-all'
    self.tap_led_mode = 'replace'
    self.smart_toggle_mode = 'any_off_all_on'
    self.buzzer_enabled = true
    self.animation_presets = []
    self.power_relays = []
    self.segments = []
    self.zones = []
    self.multi_taps = []
    self.multi_event_mode = 'separate'
    self.swipe_up_on_relays = []
    self.swipe_up_off_relays = []
    self.swipe_up_toggle_relays = []
    self.swipe_down_on_relays = []
    self.swipe_down_off_relays = []
    self.swipe_down_toggle_relays = []
  end

  def save()
    var config = {
      'led_background_color': self.led_background_color,
      'startup_animation': self.startup_animation,
      'cancel_animation': self.cancel_animation,
      'max_tap_behavior': self.max_tap_behavior,
      'tap_window': self.tap_window,
      'multi_zone_behavior': self.multi_zone_behavior,
      'tap_led_mode': self.tap_led_mode,
      'smart_toggle_mode': self.smart_toggle_mode,
      'buzzer_enabled': self.buzzer_enabled,
      'animation_presets': self.animation_presets,
      'power_relays': self.power_relays,
      'segments': self.segments,
      'multi': {
        'taps': self.multi_taps,
        'event_mode': self.multi_event_mode
      },
      'swipe_up': {
        'on_relays': self.swipe_up_on_relays,
        'off_relays': self.swipe_up_off_relays,
        'toggle_relays': self.swipe_up_toggle_relays
      },
      'swipe_down': {
        'on_relays': self.swipe_down_on_relays,
        'off_relays': self.swipe_down_off_relays,
        'toggle_relays': self.swipe_down_toggle_relays
      },
      'zones': self.zones
    }

    try
      var f = open(self.config_file, "w")
      f.write(json.dump(config))
      f.close()
      return true
    except .. as e, m
      print(f"Settings: Failed to save {self.config_file}: {e} - {m}")
      return false
    end
  end

  # Reload configuration from file
  def reload()
    self._load_config()
  end
end

return Settings
