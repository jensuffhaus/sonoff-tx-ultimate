# TX Ultimate Basic Settings Configuration

import webserver
import string
import helpers

class GUIBasic
  var config

  def init(config)
    self.config = config
  end

  def handle_page()
    self.config.reload()

    webserver.content_start("Basic Settings")
    webserver.content_send_style()

    # Show success message if redirected after save
    if webserver.has_arg("saved")
      webserver.content_send("<div style='background:#47c266;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'><b>✓ Saved successfully!</b></div>")
    end

    # Page title (Tasmota style)
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>TXU - Basic Settings<hr></h3></div>")
    
    webserver.content_send("<form method='post' action='/txu?p=basic_save'>")

    # General Settings fieldset (LED config, background, startup animation, smart toggle, tap settings)
    webserver.content_send("<fieldset><legend><b>&nbsp;General&nbsp;</b></legend>")
    
    # LED Configuration
    webserver.content_send("<p><b>Hardware Variant:</b><br>")

    var current_count = tasmota.cmd("Pixels")["Pixels"]

    # Radio buttons - only preselect if valid count
    var eu_checked = (current_count == 28) ? " checked" : ""
    var us_checked = (current_count == 32) ? " checked" : ""

    webserver.content_send(f"<label><input type='radio' name='led_variant' value='28'{eu_checked} required> EU/86 Variant (28 LEDs)</label><br>")
    webserver.content_send(f"<label><input type='radio' name='led_variant' value='32'{us_checked} required> US/120 Variant (32 LEDs)</label>")
    webserver.content_send("</p>")

    # Show warning if current config is invalid
    if current_count != 28 && current_count != 32
      webserver.content_send(f"<p style='color:#ff5661;'><small><b>⚠ Current: {current_count} LEDs (Invalid)</b><br>Please select your hardware variant to continue.</small></p>")
    end

    # LED Background Color
    webserver.content_send("<p><b>LED Background Color:</b><br>")
    webserver.content_send("<input type='color' id='bg_color_picker' value='" + self.config.led_background_color + "' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('bg_color_text').value=this.value\"> ")
    webserver.content_send("<input type='text' id='bg_color_text' name='bg_color' value='" + self.config.led_background_color + "' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('bg_color_picker').value=this.value\"></p>")

    # Startup Animation
    webserver.content_send("<p><b>Startup Animation:</b><br>")
    webserver.content_send("<select name='startup_animation'>")
    var startup_val = self.config.startup_animation
    var none_selected = (startup_val == '') ? ' selected' : ''
    webserver.content_send(f"<option value=''{none_selected}>None</option>")
    for preset : self.config.animation_presets
      var preset_name = preset['name']
      var selected = (startup_val == preset_name) ? ' selected' : ''
      webserver.content_send(f"<option value='{preset_name}'{selected}>{preset_name}</option>")
    end
    webserver.content_send("</select></p>")

    # Buzzer
    webserver.content_send("<p><b>Buzzer:</b><br><label><input type='checkbox' name='buzzer' value='1'" + (self.config.buzzer_enabled ? " checked" : "") + "> Enabled</label></p>")

    # Smart Toggle Mode
    webserver.content_send("<p><b>Smart Toggle Mode:</b><br>")
    webserver.content_send("<select name='smart_toggle_mode'>")
    var toggle_mode = self.config.smart_toggle_mode
    
    # Option values match the logic we'll implement
    var opt_any_off_sel = (toggle_mode == 'any_off_all_on') ? ' selected' : ''
    var opt_maj_off_sel = (toggle_mode == 'majority_off_all_on') ? ' selected' : ''
    var opt_maj_on_sel = (toggle_mode == 'majority_on_all_off') ? ' selected' : ''
    var opt_any_on_sel = (toggle_mode == 'any_on_all_off') ? ' selected' : ''
    var opt_indiv_sel = (toggle_mode == 'individual') ? ' selected' : ''
    
    webserver.content_send(f"<option value='any_off_all_on'{opt_any_off_sel}>Any Off → All On (default)</option>")
    webserver.content_send(f"<option value='majority_off_all_on'{opt_maj_off_sel}>Majority Off → All On (tie=ON)</option>")
    webserver.content_send(f"<option value='majority_on_all_off'{opt_maj_on_sel}>Majority On → All Off (tie=OFF)</option>")
    webserver.content_send(f"<option value='any_on_all_off'{opt_any_on_sel}>Any On → All Off</option>")
    webserver.content_send(f"<option value='individual'{opt_indiv_sel}>Independent Toggle</option>")
    webserver.content_send("</select></p>")

    # Tap Window
    webserver.content_send("<p><b>Tap Window:</b><br>")
    webserver.content_send("<input type='number' name='tap_window' value='" + str(self.config.tap_window) + "' min='100' max='2000' style='width:120px;'> ms</p>")

    # Max Tap Behavior
    webserver.content_send("<p><b>Max Tap Behavior:</b><br>")
    webserver.content_send("<select name='max_behavior' id='max_behavior' onchange='toggleCancelAnimation()'>")
    webserver.content_send("<option value='cancel-cooldown'" + (self.config.max_tap_behavior == 'cancel-cooldown' ? " selected" : "") + ">Cancel + Cooldown</option>")
    webserver.content_send("<option value='cancel-restart'" + (self.config.max_tap_behavior == 'cancel-restart' ? " selected" : "") + ">Cancel + Restart</option>")
    webserver.content_send("<option value='fire-cooldown'" + (self.config.max_tap_behavior == 'fire-cooldown' ? " selected" : "") + ">Fire + Cooldown</option>")
    webserver.content_send("<option value='fire-restart'" + (self.config.max_tap_behavior == 'fire-restart' ? " selected" : "") + ">Fire + Restart</option>")
    webserver.content_send("</select></p>")

    # Multi-Zone Behavior
    webserver.content_send("<p><b>Multi-Zone Behavior:</b><br>")
    webserver.content_send("<select name='multi_zone_behavior'>")
    webserver.content_send("<option value='fire-all'" + (self.config.multi_zone_behavior == 'fire-all' ? " selected" : "") + ">Fire All Zones</option>")
    webserver.content_send("<option value='cancel'" + (self.config.multi_zone_behavior == 'cancel' ? " selected" : "") + ">Cancel (Ambiguous)</option>")
    webserver.content_send("<option value='best-match'" + (self.config.multi_zone_behavior == 'best-match' ? " selected" : "") + ">Best Match(es)</option>")
    webserver.content_send("</select></p>")

    # Tap LED Feedback
    webserver.content_send("<p><b>Tap LED Feedback:</b><br>")
    webserver.content_send("<select name='tap_led_mode'>")
    webserver.content_send("<option value='replace'" + (self.config.tap_led_mode == 'replace' ? " selected" : "") + ">Replace (current tap only)</option>")
    webserver.content_send("<option value='accumulate'" + (self.config.tap_led_mode == 'accumulate' ? " selected" : "") + ">Accumulate (build up)</option>")
    webserver.content_send("</select></p>")

    # Cancel Animation (shown only for cancel-* tap modes)
    webserver.content_send("<p id='cancel_animation_section' style='display:none;'><b>Cancel Animation:</b><br>")
    webserver.content_send("<select name='cancel_animation' id='cancel_animation'>")
    webserver.content_send("<option value='" + (self.config.cancel_animation == '' ? "' selected" : "'") + ">None</option>")
    for preset : self.config.animation_presets
      var pname = preset['name']
      var sel = (self.config.cancel_animation == pname) ? ' selected' : ''
      webserver.content_send(f"<option value='{pname}'{sel}>{pname}</option>")
    end
    webserver.content_send("</select></p>")

    webserver.content_send("</fieldset>")

    # JS: cancel animation visibility
    webserver.content_send("<script>")
    webserver.content_send("function toggleCancelAnimation(){")
    webserver.content_send("var v=document.getElementById('max_behavior').value;")
    webserver.content_send("var s=document.getElementById('cancel_animation_section');")
    webserver.content_send("s.style.display=(v==='cancel-cooldown'||v==='cancel-restart')?'block':'none';")
    webserver.content_send("}")
    webserver.content_send("toggleCancelAnimation();")
    webserver.content_send("</script>")

    # Power Relays - Each relay in its own fieldset
    var relay_count = tasmota.get_power().size()
    if relay_count == 0
      relay_count = 4  # Default
    end

    for i:0..size(self.config.power_relays)-1
      var relay = self.config.power_relays[i]
      var relay_num = relay['relay']

      webserver.content_send(f"<br><fieldset><legend><b>&nbsp;Relay {relay_num}&nbsp;</b></legend>")
      webserver.content_send(f"<p><b>LEDs:</b><br><input type='text' name='pr_{i}_leds' value='{helpers.join_list(relay['leds'])}' placeholder='1,2,3'></p>")
      
      # On Color with color picker - label above
      var on_color = relay['on_color']
      webserver.content_send(f"<p><b>On Color:</b><br>")
      webserver.content_send(f"<input type='color' id='pr_{i}_on_picker' value='{on_color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('pr_{i}_on_text').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='pr_{i}_on_text' name='pr_{i}_on' value='{on_color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('pr_{i}_on_picker').value=this.value\"></p>")
      
      # Off Color with color picker - label above
      var off_color = relay['off_color']
      webserver.content_send(f"<p><b>Off Color:</b><br>")
      webserver.content_send(f"<input type='color' id='pr_{i}_off_picker' value='{off_color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('pr_{i}_off_text').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='pr_{i}_off_text' name='pr_{i}_off' value='{off_color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('pr_{i}_off_picker').value=this.value\"></p>")
      webserver.content_send("</fieldset>")
    end

    webserver.content_send("<p><button type='submit' class='bgrn'>Save</button></p>")
    webserver.content_send("</form>")

    # Navigation menu
    webserver.content_send(helpers.render_navigation("basic"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end

  def handle_save()
    try
      # Update basic settings
      if webserver.has_arg("bg_color")
        self.config.led_background_color = webserver.arg("bg_color")
      end

      if webserver.has_arg("startup_animation")
        self.config.startup_animation = webserver.arg("startup_animation")
      end

      if webserver.has_arg("smart_toggle_mode")
        self.config.smart_toggle_mode = webserver.arg("smart_toggle_mode")
      end

      # Checkbox: sent only when ticked
      self.config.buzzer_enabled = webserver.has_arg("buzzer")

      if webserver.has_arg("tap_window")
        self.config.tap_window = int(webserver.arg("tap_window"))
      end

      if webserver.has_arg("max_behavior")
        self.config.max_tap_behavior = webserver.arg("max_behavior")
      end

      if webserver.has_arg("multi_zone_behavior")
        self.config.multi_zone_behavior = webserver.arg("multi_zone_behavior")
      end

      if webserver.has_arg("tap_led_mode")
        self.config.tap_led_mode = webserver.arg("tap_led_mode")
      end

      if webserver.has_arg("cancel_animation")
        self.config.cancel_animation = webserver.arg("cancel_animation")
      end

      # Update LED configuration
      if webserver.has_arg("led_variant")
        var new_count = int(webserver.arg("led_variant"))
        if new_count == 28 || new_count == 32
          tasmota.cmd("Pixels " + str(new_count))
        end
      end

      # Update power relays
      var new_power_relays = []
      for i:0..size(self.config.power_relays)-1
        var relay = self.config.power_relays[i]
        var leds_str = webserver.arg(f"pr_{i}_leds")
        var on_color = webserver.arg(f"pr_{i}_on")
        var off_color = webserver.arg(f"pr_{i}_off")

        if leds_str && leds_str != ""
          relay['leds'] = helpers.parse_int_list(leds_str)
          relay['on_color'] = on_color ? on_color : ""
          relay['off_color'] = off_color ? off_color : ""
          new_power_relays.push(relay)
        end
      end
      self.config.power_relays = new_power_relays

      # Save
      if self.config.save()
        # Reload config into memory
        self.config.reload()

        # Redirect back to page with success indicator
        webserver.redirect("/txu?p=basic&saved=1")
        webserver.content_stop()
      else
        webserver.content_start("Save Error")
        webserver.content_send_style()
        webserver.content_send("<p><b>Failed to save!</b></p>")
        webserver.content_send("<p><form action='/txu' method='get'><input type='hidden' name='p' value='basic'><button>Back</button></form></p>")
        webserver.content_stop()
      end

    except .. as e, m
      webserver.content_start("Error")
      webserver.content_send_style()
      webserver.content_send(f"<p><b>Error:</b> {e} - {m}</p>")
      webserver.content_send("<p><form action='/txu' method='get'><input type='hidden' name='p' value='basic'><button>Back</button></form></p>")
      webserver.content_stop()
    end
  end
end

return GUIBasic
