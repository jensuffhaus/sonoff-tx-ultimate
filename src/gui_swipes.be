# TX Ultimate Swipe Configuration

import webserver
import string
import helpers

class GUISwipes
  var config
  var txu

  def init(config, txu)
    self.config = config
    self.txu = txu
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

  # Serves the blueprint for HA, with this switch's MQTT swipe topics filled in.
  # HA imports it from here, or the user downloads it.
  def handle_blueprint()
    var name = self.txu.device_name
    if name == nil || name == ''
      name = self.txu.device_topic
    end
    var topic_up = helpers.sanitize_topic("txu/" + self.txu.device_topic + "/event/" + self.txu._event_name_swipe_up())
    var topic_down = helpers.sanitize_topic("txu/" + self.txu.device_topic + "/event/" + self.txu._event_name_swipe_down())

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

    var out = ''
    for line : l
      out += line + '\n'
    end
    webserver.content_response(out)
  end
  
  def handle_page()
    self.config.reload()

    var relay_count = tasmota.get_power().size()
    if relay_count == 0
      relay_count = 8  # Default
    end

    webserver.content_start("Swipes")
    webserver.content_send_style()

    # Show success message if redirected after save
    if webserver.has_arg("saved")
      webserver.content_send("<div style='background:#47c266;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'><b>✓ Saved successfully!</b></div>")
    end

    # Page title (Tasmota style)
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>TXU - Swipes<hr></h3></div>")
    
    webserver.content_send("<form method='post' action='txuswipes_save'>")

    # Swipe Up
    webserver.content_send("<fieldset><legend><b>&nbsp;Swipe Up&nbsp;</b></legend>")
    webserver.content_send("<p><b>On:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.swipe_up_on_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='swipe_up_on' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("<p><b>Off:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.swipe_up_off_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='swipe_up_off' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("<p><b>Toggle:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.swipe_up_toggle_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='swipe_up_toggle' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("</fieldset>")

    # Swipe Down
    webserver.content_send("<br><fieldset><legend><b>&nbsp;Swipe Down&nbsp;</b></legend>")
    webserver.content_send("<p><b>On:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.swipe_down_on_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='swipe_down_on' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("<p><b>Off:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.swipe_down_off_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='swipe_down_off' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("<p><b>Toggle:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.swipe_down_toggle_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='swipe_down_toggle' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("</fieldset>")

    webserver.content_send("<p><button type='submit' class='bgrn'>Save</button></p>")
    webserver.content_send("</form>")

    # Home Assistant Dimmer: one-click blueprint import and a plain download
    var file = "txu_swipe_dimmer_" + webserver.html_escape(helpers.sanitize_topic(self.txu.device_topic)) + ".yaml"
    webserver.content_send("<br><fieldset><legend><b>&nbsp;Home Assistant Dimmer&nbsp;</b></legend>")
    var ip = self._ip()
    if ip != nil
      var url = "http%3A%2F%2F" + ip + "%2Ftxu_swipe_dimmer.yaml"
      var tip = "Use swipes to dim any light in Home Assistant. Imports a blueprint preset for this switch, then you pick the light. Needs MQTT in Home Assistant, and Home Assistant must reach the switch at http://" + ip + "/txu_swipe_dimmer.yaml"
      webserver.content_send("<p style='text-align:center;'><a href='https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=" + url + "' target='_blank' rel='noopener' title='" + tip + "'><img src='https://my.home-assistant.io/badges/blueprint_import.svg' alt='Import blueprint into Home Assistant'></a></p>")
    end
    webserver.content_send("<button type='button' title='If the import does not work, download the blueprint and copy it to config/blueprints/automation/ in Home Assistant.' onclick=\"var a=document.createElement('a');a.href='/txu_swipe_dimmer.yaml';a.download='" + file + "';a.click();\">Download blueprint</button>")
    webserver.content_send("</fieldset>")

    # Navigation menu
    webserver.content_send(helpers.render_navigation("txuswipes"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end

  def handle_save()
    try
      # Update swipe configurations from checkboxes
      var arg_count = webserver.arg_size()

      self.config.swipe_up_on_relays = helpers.get_checkbox_values("swipe_up_on", arg_count)
      self.config.swipe_up_off_relays = helpers.get_checkbox_values("swipe_up_off", arg_count)
      self.config.swipe_up_toggle_relays = helpers.get_checkbox_values("swipe_up_toggle", arg_count)

      self.config.swipe_down_on_relays = helpers.get_checkbox_values("swipe_down_on", arg_count)
      self.config.swipe_down_off_relays = helpers.get_checkbox_values("swipe_down_off", arg_count)
      self.config.swipe_down_toggle_relays = helpers.get_checkbox_values("swipe_down_toggle", arg_count)

      # Save
      if self.config.save()
        # Reload config into memory
        self.config.reload()

        # Redirect back to page with success indicator
        webserver.redirect("/txuswipes?saved=1")
        webserver.content_stop()
      else
        webserver.content_start("Save Error")
        webserver.content_send_style()
        webserver.content_send("<p><b>Failed to save!</b></p>")
        webserver.content_send("<p><form action='/txuswipes' method='get'><button>Back</button></form></p>")
        webserver.content_stop()
      end

    except .. as e, m
      webserver.content_start("Error")
      webserver.content_send_style()
      webserver.content_send(f"<p><b>Error:</b> {e} - {m}</p>")
      webserver.content_send("<p><form action='/txuswipes' method='get'><button>Back</button></form></p>")
      webserver.content_stop()
    end
  end
end

return GUISwipes
