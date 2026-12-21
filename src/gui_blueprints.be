# TX Ultimate HA Dimmer Blueprints
# Serves Home Assistant automation blueprints made for this switch: the swipe dimmer, and
# count dimmers for the taps and holds of each zone and for multi-touch.

import webserver
import string
import helpers

class GUIBlueprints
  var config
  var txu

  def init(config, txu)
    self.config = config
    self.txu = txu
  end

  # Called from web_add_handler. Tasmota has 32 route slots shared by all Berry code, so the
  # blueprints use fixed routes, with the zone as a blueprint input instead of a route each.
  def register()
    webserver.on("/txublueprints", / -> self.handle_page(), webserver.HTTP_GET)
    webserver.on("/txu_swipe_dimmer.yaml", / -> self.handle_swipe(), webserver.HTTP_GET)
    webserver.on("/txu_tap_dimmer.yaml", / -> self.handle_zones('tap'), webserver.HTTP_GET)
    webserver.on("/txu_hold_dimmer.yaml", / -> self.handle_zones('hold'), webserver.HTTP_GET)
    webserver.on("/txu_multi_dimmer.yaml", / -> self.handle_multi(), webserver.HTTP_GET)
  end

  # Zones with taps ('tap') or holds ('hold'): [[zone, items], ...]
  def _zones_with(kind)
    var result = []
    for zone : self.config.zones
      var items = zone.find(kind + 's', [])
      if zone.find(kind + '_enabled', kind == 'tap') && size(items) > 0
        result.push([zone, items])
      end
    end
    return result
  end

  # IP address HA can use to reach this switch (wifi or ethernet), or nil
  def _ip()
    var ip = tasmota.wifi().find('ip')
    if ip == nil || ip == ''
      ip = tasmota.eth().find('ip')
    end
    if ip == '' || ip == '0.0.0.0'
      ip = nil
    end
    return ip
  end

  # YAML double-quoted scalar
  def _q(s)
    s = string.replace(s, '\\', '\\\\')
    s = string.replace(s, '"', '\\"')
    return '"' + s + '"'
  end

  def _device_name()
    var name = self.txu.device_name
    if name == nil || name == ''
      name = self.txu.device_topic
    end
    return name
  end

  def _event_topic(event_name)
    return helpers.sanitize_topic("txu/" + self.txu.device_topic + "/event/" + event_name)
  end

  def _respond(lines)
    var out = ''
    for line : lines
      out += line + '\n'
    end
    webserver.content_response(out)
  end

  # Swipe dimmer: swipe up brightens, swipe down dims, by swipe length and speed
  def handle_swipe()
    var name = self._device_name()
    var topic_up = self._event_topic(self.txu._event_name_swipe_up())
    var topic_down = self._event_topic(self.txu._event_name_swipe_down())

    var l = []
    l.push('blueprint:')
    l.push('  name: ' + self._q(name + " swipe dimmer"))
    l.push('  description: Dims any light, group or area with swipes on the TX Ultimate switch ' + self._q(name) + '. Swipe up brightens, swipe down dims. The step grows with the swipe length, and a faster swipe gives a bigger step.')
    l.push('  domain: automation')
    l.push('  input:')
    l.push('    target:')
    l.push('      name: Light(s)')
    l.push('      description: Any dimmable light, light group or area')
    l.push('      selector:')
    l.push('        target:')
    l.push('          entity:')
    l.push('            domain: light')
    l.push('    pct_per_channel:')
    l.push('      name: Brightness % per channel')
    l.push('      description: Step for a swipe at reference speed. A full-panel swipe covers 10 channels.')
    l.push('      default: 5')
    l.push('      selector:')
    l.push('        number:')
    l.push('          min: 1')
    l.push('          max: 10')
    l.push('          mode: slider')
    l.push('    ref_ms_per_channel:')
    l.push('      name: Reference speed (ms per channel)')
    l.push('      description: A swipe at this speed gets the plain step. Faster swipes get more, slower swipes less.')
    l.push('      default: 40')
    l.push('      selector:')
    l.push('        number:')
    l.push('          min: 10')
    l.push('          max: 200')
    l.push('          unit_of_measurement: ms')
    l.push('          mode: box')
    l.push('    min_factor:')
    l.push('      name: Slowest speed multiplier')
    l.push('      default: 0.5')
    l.push('      selector:')
    l.push('        number:')
    l.push('          min: 0.1')
    l.push('          max: 1')
    l.push('          step: 0.1')
    l.push('          mode: box')
    l.push('    max_factor:')
    l.push('      name: Fastest speed multiplier')
    l.push('      default: 3')
    l.push('      selector:')
    l.push('        number:')
    l.push('          min: 1')
    l.push('          max: 10')
    l.push('          step: 0.5')
    l.push('          mode: box')
    l.push('    transition:')
    l.push('      name: Transition (seconds)')
    l.push('      default: 0.3')
    l.push('      selector:')
    l.push('        number:')
    l.push('          min: 0')
    l.push('          max: 5')
    l.push('          step: 0.1')
    l.push('          unit_of_measurement: s')
    l.push('          mode: box')
    l.push('mode: queued')
    l.push('max_exceeded: silent')
    l.push('variables:')
    l.push('  pct: !input pct_per_channel')
    l.push('  ref_ms: !input ref_ms_per_channel')
    l.push('  f_min: !input min_factor')
    l.push('  f_max: !input max_factor')
    l.push('  length: "{{ trigger.payload_json.length | int(1) }}"')
    l.push('  duration: "{{ trigger.payload_json.duration | int(0) }}"')
    l.push('  factor: "{{ ([[ (ref_ms * length / duration), f_min ] | max, f_max ] | min) if duration > 0 else 1 }}"')
    l.push('  step: "{{ [ (length * pct * factor) | round(0) | int, 1 ] | max }}"')
    l.push('triggers:')
    l.push('  - trigger: mqtt')
    l.push('    topic: ' + self._q(topic_up))
    l.push('    id: up')
    l.push('  - trigger: mqtt')
    l.push('    topic: ' + self._q(topic_down))
    l.push('    id: down')
    l.push('actions:')
    l.push('  - action: light.turn_on')
    l.push('    target: !input target')
    l.push('    data:')
    l.push('      brightness_step_pct: "{{ step if trigger.id == \'up\' else -step }}"')
    l.push('      transition: !input transition')
    self._respond(l)
  end

  # Tap or hold dimmer covering every zone that has them; the zone is a blueprint input
  def handle_zones(kind)
    var groups = []
    for entry : self._zones_with(kind)
      var zone = entry[0]
      var names = []
      for i:1..size(entry[1])
        names.push(kind == 'tap' ? self.txu._event_name_tap(zone, i) : self.txu._event_name_hold(zone, i))
      end
      groups.push([zone['name'], names, entry[1]])
    end
    if size(groups) == 0
      self._respond([f"# No zone has {kind}s. Add them on the Touch Zones page."])
      return
    end
    self._respond(self._count_blueprint(f"{kind} dimmer", f"{kind}s", groups, true))
  end

  def handle_multi()
    var items = self.config.multi_taps
    if size(items) == 0
      self._respond(["# Multi-touch has no taps. Add them on the Multi-Touch page."])
      return
    end
    var names = []
    for i:1..size(items)
      names.push(self.txu._event_name_multi(i))
    end
    self._respond(self._count_blueprint("multi-touch dimmer", "multi-touches", [['Multi-Touch', names, items]], false))
  end

  # Blueprint for events with a count (taps, holds, multi-touch). groups: [[zone name,
  # event name per count, tap or hold configs], ...]; the event name repeats in combined
  # event mode. zone_input adds a Zone input that picks one group.
  def _count_blueprint(title, what, groups, zone_input)
    var name = self._device_name()

    var all_topics = []
    var zone_names = []
    var map_topics = []
    var map_steps = []
    var map_items = []
    for g : groups
      var topics = []
      for event_name : g[1]
        var topic = self._q(self._event_topic(event_name))
        if !helpers.contains(topics, topic)
          topics.push(topic)
        end
        if !helpers.contains(all_topics, topic)
          all_topics.push(topic)
        end
      end

      # Steps per count: an immediate tap or hold has already stepped for its count, so a
      # later count only adds the steps since then. Without immediate items, count n steps n times.
      var steps = []
      var last_fired = 0
      for i:0..size(g[2])-1
        steps.push(str(i + 1 - last_fired))
        if g[2][i].find('immediate', false)
          last_fired = i + 1
        end
      end

      var key = '    ' + self._q(g[0]) + ': '
      zone_names.push(g[0])
      map_topics.push(key + '[' + topics.concat(', ') + ']')
      map_steps.push(key + '[' + steps.concat(', ') + ']')
      map_items.push(key + str(size(g[2])))
    end

    var l = []
    l.push('blueprint:')
    l.push('  name: ' + self._q(name + " " + title))
    l.push('  description: ' + self._q("Dims any light, group or area with the " + what + " on the TX Ultimate switch " + name + ". Step changes the brightness from where it is, Levels sets a brightness per count. Made from the switch settings at import time: import it again after changing them."))
    l.push('  domain: automation')
    l.push('  input:')
    l.push('    target:')
    l.push('      name: Light(s)')
    l.push('      description: Any dimmable light, light group or area')
    l.push('      selector:')
    l.push('        target:')
    l.push('          entity:')
    l.push('            domain: light')
    if zone_input
      l.push('    zone:')
      l.push('      name: Zone')
      l.push('      description: ' + self._q("The zone whose " + what + " dim the lights. To dim both ways, create one automation per zone, each with its own direction."))
      l.push('      default: ' + self._q(zone_names[0]))
      l.push('      selector:')
      l.push('        select:')
      l.push('          options:')
      for z : zone_names
        l.push('            - ' + self._q(z))
      end
    end
    l.push('    dim_mode:')
    l.push('      name: Mode')
    l.push('      description: Step changes the brightness from where it is now. Levels sets a fixed brightness for each count.')
    l.push('      default: step')
    l.push('      selector:')
    l.push('        select:')
    l.push('          options:')
    l.push('            - label: Step')
    l.push('              value: step')
    l.push('            - label: Levels')
    l.push('              value: levels')
    l.push('    direction:')
    l.push('      name: Direction (Step)')
    l.push('      default: up')
    l.push('      selector:')
    l.push('        select:')
    l.push('          options:')
    l.push('            - label: Brighter')
    l.push('              value: up')
    l.push('            - label: Darker')
    l.push('              value: down')
    l.push('    step_pct:')
    l.push('      name: Step % (Step)')
    l.push('      description: Brightness change per step.')
    l.push('      default: 10')
    l.push('      selector:')
    l.push('        number:')
    l.push('          min: 1')
    l.push('          max: 100')
    l.push('          unit_of_measurement: "%"')
    l.push('          mode: slider')
    l.push('    levels:')
    l.push('      name: Brightness levels % (Levels)')
    l.push('      description: One level per count, comma separated, for example 30, 60, 100. 0 switches the light off. Counts beyond the list use the last level. Leave empty for levels spaced evenly over the zone.')
    l.push('      default: ""')
    l.push('      selector:')
    l.push('        text: {}')
    l.push('    transition:')
    l.push('      name: Transition (seconds)')
    l.push('      default: 0.3')
    l.push('      selector:')
    l.push('        number:')
    l.push('          min: 0')
    l.push('          max: 5')
    l.push('          step: 0.1')
    l.push('          unit_of_measurement: s')
    l.push('          mode: box')
    l.push('mode: queued')
    l.push('max_exceeded: silent')
    l.push('variables:')
    l.push(zone_input ? '  zone: !input zone' : '  zone: ' + self._q(zone_names[0]))
    l.push('  dim_mode: !input dim_mode')
    l.push('  direction: !input direction')
    l.push('  step_pct: !input step_pct')
    l.push('  levels: !input levels')
    l.push('  zone_topics:')
    for line : map_topics
      l.push(line)
    end
    l.push('  zone_steps:')
    for line : map_steps
      l.push(line)
    end
    l.push('  zone_items:')
    for line : map_items
      l.push(line)
    end
    l.push('  count: "{{ trigger.payload_json.count | int(1) }}"')
    l.push('  steps: "{{ zone_steps[zone][([count, zone_steps[zone] | length] | min) - 1] }}"')
    l.push('  level_list: "{{ (levels | string).split(\',\') | map(\'trim\') | reject(\'eq\', \'\') | map(\'int\') | list }}"')
    l.push('  level: "{{ level_list[([count, level_list | length] | min) - 1] if level_list | length > 0 else ((100 * ([count, zone_items[zone]] | min) / zone_items[zone]) | round(0) | int) }}"')
    l.push('triggers:')
    for topic : all_topics  # already quoted
      l.push('  - trigger: mqtt')
      l.push('    topic: ' + topic)
    end
    l.push('conditions:')
    l.push('  - condition: template')
    l.push('    value_template: "{{ trigger.topic in zone_topics[zone] }}"')
    l.push('actions:')
    l.push('  - choose:')
    l.push('      - conditions: "{{ dim_mode == \'levels\' and level == 0 }}"')
    l.push('        sequence:')
    l.push('          - action: light.turn_off')
    l.push('            target: !input target')
    l.push('            data:')
    l.push('              transition: !input transition')
    l.push('      - conditions: "{{ dim_mode == \'levels\' }}"')
    l.push('        sequence:')
    l.push('          - action: light.turn_on')
    l.push('            target: !input target')
    l.push('            data:')
    l.push('              brightness_pct: "{{ level }}"')
    l.push('              transition: !input transition')
    l.push('    default:')
    l.push('      - action: light.turn_on')
    l.push('        target: !input target')
    l.push('        data:')
    l.push('          brightness_step_pct: "{{ step_pct * steps if direction == \'up\' else -(step_pct * steps) }}"')
    l.push('          transition: !input transition')
    return l
  end

  # One blueprint frame: import badge (needs an IP) and download button
  def _send_box(legend, path, tip, first)
    webserver.content_send((first ? "" : "<br>") + "<fieldset><legend><b>&nbsp;" + legend + "&nbsp;</b></legend>")
    var ip = self._ip()
    if ip != nil
      var url = "http%3A%2F%2F" + ip + "%2F" + path
      var title = webserver.html_escape(tip + " Needs MQTT in Home Assistant, and Home Assistant must reach the switch at http://" + ip + "/" + path)
      webserver.content_send("<p style='text-align:center;'><a href='https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=" + url + "' target='_blank' rel='noopener' title='" + title + "'><img src='https://my.home-assistant.io/badges/blueprint_import.svg' alt='Import blueprint into Home Assistant'></a></p>")
    end
    var file = string.replace(path, ".yaml", "_" + helpers.sanitize_topic(self.txu.device_topic) + ".yaml")
    webserver.content_send("<button type='button' title='If the import does not work, download the blueprint and copy it to config/blueprints/automation/ in Home Assistant.' onclick=\"var a=document.createElement('a');a.href='/" + path + "';a.download='" + webserver.html_escape(file) + "';a.click();\">Download blueprint</button>")
    webserver.content_send("</fieldset>")
  end

  def handle_page()
    self.config.reload()

    webserver.content_start("HA Dimmer Blueprints")
    webserver.content_send_style()
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>TXU - HA Dimmer Blueprints<hr></h3></div>")

    var count_tip = " Pick the zone in the automation. Step changes the brightness from where it is, Levels sets a brightness per count."
    self._send_box("Swipes", "txu_swipe_dimmer.yaml", "Use swipes to dim any light in Home Assistant. Swipe up brightens, swipe down dims.", true)
    if size(self._zones_with('tap')) > 0
      self._send_box("Taps", "txu_tap_dimmer.yaml", "Use the taps on a zone to dim any light in Home Assistant." + count_tip, false)
    end
    if size(self._zones_with('hold')) > 0
      self._send_box("Holds", "txu_hold_dimmer.yaml", "Use the holds on a zone to dim any light in Home Assistant. Mark the holds Fire Immediately to dim while holding." + count_tip, false)
    end
    if size(self.config.multi_taps) > 0
      self._send_box("Multi-Touch", "txu_multi_dimmer.yaml", "Use multi-touches to dim any light in Home Assistant. Step changes the brightness from where it is, Levels sets a brightness per count.", false)
    end

    webserver.content_send(helpers.render_navigation("txublueprints"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end
end

return GUIBlueprints
