# Animation Presets Configuration Page
# Handles animation preset creation, editing, and management

import webserver
import string
import helpers

class GUIAnimations
  var config

  def init(config)
    self.config = config
  end

  # Serve the animation presets configuration page
  def handle_page()
    # Reload config from file to get latest changes
    self.config.reload()

    webserver.content_start("Animation Presets")
    webserver.content_send_style()

    # Tasmota-style page title
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>Animations<hr></h3></div>")

    # Show success message if redirected after save
    if webserver.has_arg("saved")
      webserver.content_send("<div style='background:#47c266;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'><b>✓ Animation presets saved successfully!</b></div>")
    end

    webserver.content_send("<form method='post' action='txuanimations_save'>")

    var preset_idx = 0
    for preset : self.config.animation_presets
      if preset_idx > 0
        webserver.content_send("<br>")
      end
      self._render_preset_editor(preset, preset_idx)
      preset_idx += 1
    end

    webserver.content_send(f"<p><button type='button' onclick='addPreset({preset_idx});'>+ Add Preset</button></p>")

    # JavaScript for dynamic add/update
    self._render_javascript()

    webserver.content_send("<p><button type='submit' class='bgrn'>Save</button></p>")
    webserver.content_send("</form>")

    # Navigation menu
    webserver.content_send(helpers.render_navigation("txuanimations"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end

  # Helper to render a single preset editor
  def _render_preset_editor(preset, idx)
    webserver.content_send(f"<fieldset><legend><b>&nbsp;Preset {idx + 1}&nbsp;</b></legend>")
    webserver.content_send(f"<input type='hidden' name='preset_idx' value='{idx}'>")
    
    # Name - label above
    webserver.content_send(f"<p><b>Name:</b><br><input type='text' name='preset_{idx}_name' value='{preset['name']}' placeholder='my_animation'></p>")

    # Type - label above
    var anim_type = preset['type']
    webserver.content_send(f"<p><b>Type:</b><br><select name='preset_{idx}_type' onchange='updatePresetFields({idx},this.value);'>")
    webserver.content_send("<option value='kitt_scanner'" + (anim_type == 'kitt_scanner' ? " selected" : "") + ">Kitt Scanner</option>")
    webserver.content_send("<option value='pulse'" + (anim_type == 'pulse' ? " selected" : "") + ">Pulse</option>")
    webserver.content_send("<option value='pixel_spin'" + (anim_type == 'pixel_spin' ? " selected" : "") + ">Pixel Spin</option>")
    webserver.content_send("<option value='pixel_fill'" + (anim_type == 'pixel_fill' ? " selected" : "") + ">Pixel Fill</option>")
    webserver.content_send("<option value='strobe'" + (anim_type == 'strobe' ? " selected" : "") + ">Strobe</option>")
    webserver.content_send("<option value='wave'" + (anim_type == 'wave' ? " selected" : "") + ">Wave</option>")
    webserver.content_send("</select></p>")

    # Render type-specific fields
    webserver.content_send(f"<div id='preset_{idx}_fields' style='margin:0;padding:0;'>")

    if anim_type == "kitt_scanner"
      var color = preset.find('color', '#FF0000')
      var trail = preset.find('trail_length', 3)
      var speed = preset.find('speed_led_ms', 50)
      webserver.content_send(f"<p><b>Color:</b><br>")
      webserver.content_send(f"<input type='color' id='preset_{idx}_color_picker' value='{color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('preset_{idx}_color_text').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='preset_{idx}_color_text' name='preset_{idx}_color' value='{color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('preset_{idx}_color_picker').value=this.value\"></p>")
      webserver.content_send(f"<p><b>Trail Length:</b><br><input type='number' name='preset_{idx}_trail_length' value='{trail}' min='1' max='10' style='width:60px;'></p>")
      webserver.content_send(f"<p><b>Speed (ms/LED):</b><br><input type='number' name='preset_{idx}_speed_led_ms' value='{speed}' min='10' max='500' style='width:80px;'></p>")

    elif anim_type == "pulse"
      var color = preset.find('color', '#FF0000')
      var min_b = preset.find('min_brightness', 0.1)
      var max_b = preset.find('max_brightness', 1.0)
      var duration = preset.find('duration_ms', 2000)
      var cycles = preset.find('cycles', 1.0)
      webserver.content_send(f"<p><b>Color:</b><br>")
      webserver.content_send(f"<input type='color' id='preset_{idx}_color_picker' value='{color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('preset_{idx}_color_text').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='preset_{idx}_color_text' name='preset_{idx}_color' value='{color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('preset_{idx}_color_picker').value=this.value\"></p>")
      webserver.content_send(f"<p><b>Min Brightness:</b><br><input type='number' name='preset_{idx}_min_brightness' value='{min_b}' min='0' max='1' step='0.1' style='width:60px;'></p>")
      webserver.content_send(f"<p><b>Max Brightness:</b><br><input type='number' name='preset_{idx}_max_brightness' value='{max_b}' min='0' max='1' step='0.1' style='width:60px;'></p>")
      webserver.content_send(f"<p><b>Duration (ms):</b><br><input type='number' name='preset_{idx}_duration_ms' value='{duration}' min='100' max='10000' style='width:80px;'></p>")
      webserver.content_send(f"<p><b>Cycles:</b><br><input type='number' name='preset_{idx}_cycles' value='{cycles}' min='0.5' max='3' step='0.5' style='width:60px;'></p>")

    elif anim_type == "pixel_spin"
      var colors = preset.find('colors', ['#FF0000'])
      var colors_str = type(colors) == 'string' ? colors : helpers.join_list(colors)
      var trail = preset.find('trail_length', 2)
      var duration = preset.find('duration_ms', 2000)
      var cycles = preset.find('cycles', 1.0)
      var reverse = preset.find('reverse', false)
      webserver.content_send(f"<p><b>Colors (comma-separated):</b><br><input type='text' name='preset_{idx}_colors' value='{colors_str}' placeholder='#FF0000,#00FF00'></p>")
      webserver.content_send(f"<p><b>Trail Length:</b><br><input type='number' name='preset_{idx}_trail_length' value='{trail}' min='1' max='10' style='width:60px;'></p>")
      webserver.content_send(f"<p><b>Duration (ms):</b><br><input type='number' name='preset_{idx}_duration_ms' value='{duration}' min='100' max='10000' style='width:80px;'></p>")
      webserver.content_send(f"<p><b>Cycles:</b><br><input type='number' name='preset_{idx}_cycles' value='{cycles}' min='0.5' max='5' step='0.5' style='width:60px;'></p>")
      var rev_checked = reverse ? " checked" : ""
      webserver.content_send(f"<p><label><input type='checkbox' name='preset_{idx}_reverse' value='1'{rev_checked}>Reverse</label></p>")

    elif anim_type == "pixel_fill"
      var colors = preset.find('colors', ['#FF0000'])
      var colors_str = type(colors) == 'string' ? colors : helpers.join_list(colors)
      var duration = preset.find('duration_ms', 1000)
      var reverse = preset.find('reverse', false)
      webserver.content_send(f"<p><b>Colors (comma-separated):</b><br><input type='text' name='preset_{idx}_colors' value='{colors_str}' placeholder='#FF0000,#00FF00'></p>")
      webserver.content_send(f"<p><b>Duration (ms):</b><br><input type='number' name='preset_{idx}_duration_ms' value='{duration}' min='100' max='10000' style='width:80px;'></p>")
      var rev_checked = reverse ? " checked" : ""
      webserver.content_send(f"<p><label><input type='checkbox' name='preset_{idx}_reverse' value='1'{rev_checked}>Reverse</label></p>")

    elif anim_type == "strobe"
      var color = preset.find('color', '#FF0000')
      var flashes = preset.find('flashes', 3)
      var duration = preset.find('duration_ms', 300)
      var duty = preset.find('duty_cycle', 0.3)
      webserver.content_send(f"<p><b>Color:</b><br>")
      webserver.content_send(f"<input type='color' id='preset_{idx}_color_picker' value='{color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('preset_{idx}_color_text').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='preset_{idx}_color_text' name='preset_{idx}_color' value='{color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('preset_{idx}_color_picker').value=this.value\"></p>")
      webserver.content_send(f"<p><b>Flashes:</b><br><input type='number' name='preset_{idx}_flashes' value='{flashes}' min='1' max='20' style='width:60px;'></p>")
      webserver.content_send(f"<p><b>Duration (ms):</b><br><input type='number' name='preset_{idx}_duration_ms' value='{duration}' min='100' max='5000' style='width:80px;'></p>")
      webserver.content_send(f"<p><b>Duty Cycle:</b><br><input type='number' name='preset_{idx}_duty_cycle' value='{duty}' min='0.1' max='0.9' step='0.1' style='width:60px;'></p>")

    elif anim_type == "wave"
      var color = preset.find('color', '#FF0000')
      var wave_len = preset.find('wave_length', 8)
      var duration = preset.find('duration_ms', 2000)
      var reverse = preset.find('reverse', false)
      webserver.content_send(f"<p><b>Color:</b><br>")
      webserver.content_send(f"<input type='color' id='preset_{idx}_color_picker' value='{color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('preset_{idx}_color_text').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='preset_{idx}_color_text' name='preset_{idx}_color' value='{color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('preset_{idx}_color_picker').value=this.value\"></p>")
      webserver.content_send(f"<p><b>Wave Length:</b><br><input type='number' name='preset_{idx}_wave_length' value='{wave_len}' min='1' max='32' style='width:60px;'></p>")
      webserver.content_send(f"<p><b>Duration (ms):</b><br><input type='number' name='preset_{idx}_duration_ms' value='{duration}' min='100' max='10000' style='width:80px;'></p>")
      var rev_checked = reverse ? " checked" : ""
      webserver.content_send(f"<p><label><input type='checkbox' name='preset_{idx}_reverse' value='1'{rev_checked}>Reverse</label></p>")
    end

    webserver.content_send("</div>")
    webserver.content_send(f"<p></p><button type='button' onclick='this.parentElement.remove();' class='button bred'>Remove</button>")
    webserver.content_send("</fieldset>")
  end

  # Render JavaScript for dynamic preset management
  def _render_javascript()
    webserver.content_send("<script>")
    webserver.content_send("var presetCount=" + str(size(self.config.animation_presets)) + ";")

    # addPreset function
    webserver.content_send("function addPreset(idx){")
    webserver.content_send("var form=document.querySelector('form[action=\"txuanimations_save\"]');")
    webserver.content_send("var addBtn=form.querySelector('button[onclick*=\"addPreset\"]').parentElement;")
    webserver.content_send("var br=document.createElement('br');")
    webserver.content_send("var fs=document.createElement('fieldset');")
    webserver.content_send("fs.innerHTML='<legend><b>&nbsp;Preset '+(idx+1)+'&nbsp;</b></legend>'")
    webserver.content_send("+'<input type=\"hidden\" name=\"preset_idx\" value=\"'+idx+'\">'")
    webserver.content_send("+'<p><b>Name:</b><br><input type=\"text\" name=\"preset_'+idx+'_name\" placeholder=\"my_animation\"></p>'")
    webserver.content_send("+'<p><b>Type:</b><br><select name=\"preset_'+idx+'_type\" onchange=\"updatePresetFields('+idx+',this.value);\">'")
    webserver.content_send("+'<option value=\"kitt_scanner\">Kitt Scanner</option>'")
    webserver.content_send("+'<option value=\"pulse\">Pulse</option>'")
    webserver.content_send("+'<option value=\"pixel_spin\">Pixel Spin</option>'")
    webserver.content_send("+'<option value=\"pixel_fill\">Pixel Fill</option>'")
    webserver.content_send("+'<option value=\"strobe\">Strobe</option>'")
    webserver.content_send("+'<option value=\"wave\">Wave</option>'")
    webserver.content_send("+'</select></p>'")
    webserver.content_send("+'<div id=\"preset_'+idx+'_fields\" style=\"margin:0;padding:0;\"></div>'")
    webserver.content_send("+'<p></p><button type=\"button\" onclick=\"this.parentElement.remove();\" class=\"button bred\">Remove</button>';")
    webserver.content_send("form.insertBefore(br,addBtn);")
    webserver.content_send("form.insertBefore(fs,addBtn);")
    webserver.content_send("presetCount++;")
    webserver.content_send("updatePresetFields(idx,'kitt_scanner');")
    webserver.content_send("}")

    # updatePresetFields function
    webserver.content_send("function updatePresetFields(idx,type){")
    webserver.content_send("var div=document.getElementById('preset_'+idx+'_fields');")
    webserver.content_send("if(!div)return;")
    webserver.content_send("var html='';")
    webserver.content_send("if(type=='kitt_scanner'){")
    webserver.content_send("html='<p><b>Color:</b><br>'")
    webserver.content_send("+'<input type=\"color\" id=\"preset_'+idx+'_color_picker\" value=\"#FF0000\" style=\"width:60px;height:30px;vertical-align:middle;\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_text\\').value=this.value\"> '")
    webserver.content_send("+'<input type=\"text\" id=\"preset_'+idx+'_color_text\" name=\"preset_'+idx+'_color\" value=\"#FF0000\" style=\"width:100px;\" placeholder=\"#rrggbb\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_picker\\').value=this.value\"></p>'")
    webserver.content_send("+'<p><b>Trail Length:</b><br><input type=\"number\" name=\"preset_'+idx+'_trail_length\" value=\"3\" min=\"1\" max=\"10\" style=\"width:60px;\"></p>'")
    webserver.content_send("+'<p><b>Speed (ms/LED):</b><br><input type=\"number\" name=\"preset_'+idx+'_speed_led_ms\" value=\"50\" min=\"10\" max=\"500\" style=\"width:80px;\"></p>';")
    webserver.content_send("}else if(type=='pulse'){")
    webserver.content_send("html='<p><b>Color:</b><br>'")
    webserver.content_send("+'<input type=\"color\" id=\"preset_'+idx+'_color_picker\" value=\"#FF0000\" style=\"width:60px;height:30px;vertical-align:middle;\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_text\\').value=this.value\"> '")
    webserver.content_send("+'<input type=\"text\" id=\"preset_'+idx+'_color_text\" name=\"preset_'+idx+'_color\" value=\"#FF0000\" style=\"width:100px;\" placeholder=\"#rrggbb\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_picker\\').value=this.value\"></p>'")
    webserver.content_send("+'<p><b>Min Brightness:</b><br><input type=\"number\" name=\"preset_'+idx+'_min_brightness\" value=\"0.1\" min=\"0\" max=\"1\" step=\"0.1\" style=\"width:60px;\"></p>'")
    webserver.content_send("+'<p><b>Max Brightness:</b><br><input type=\"number\" name=\"preset_'+idx+'_max_brightness\" value=\"1.0\" min=\"0\" max=\"1\" step=\"0.1\" style=\"width:60px;\"></p>'")
    webserver.content_send("+'<p><b>Duration (ms):</b><br><input type=\"number\" name=\"preset_'+idx+'_duration_ms\" value=\"2000\" min=\"100\" max=\"10000\" style=\"width:80px;\"></p>'")
    webserver.content_send("+'<p><b>Cycles:</b><br><input type=\"number\" name=\"preset_'+idx+'_cycles\" value=\"1.0\" min=\"0.5\" max=\"3\" step=\"0.5\" style=\"width:60px;\"></p>';")
    webserver.content_send("}else if(type=='pixel_spin'){")
    webserver.content_send("html='<p><b>Colors (comma-separated):</b><br><input type=\"text\" name=\"preset_'+idx+'_colors\" value=\"#FF0000,#00FF00\" placeholder=\"#FF0000,#00FF00\"></p>'")
    webserver.content_send("+'<p><b>Trail Length:</b><br><input type=\"number\" name=\"preset_'+idx+'_trail_length\" value=\"2\" min=\"1\" max=\"10\" style=\"width:60px;\"></p>'")
    webserver.content_send("+'<p><b>Duration (ms):</b><br><input type=\"number\" name=\"preset_'+idx+'_duration_ms\" value=\"2000\" min=\"100\" max=\"10000\" style=\"width:80px;\"></p>'")
    webserver.content_send("+'<p><b>Cycles:</b><br><input type=\"number\" name=\"preset_'+idx+'_cycles\" value=\"1.0\" min=\"0.5\" max=\"5\" step=\"0.5\" style=\"width:60px;\"></p>'")
    webserver.content_send("+'<p><label><input type=\"checkbox\" name=\"preset_'+idx+'_reverse\" value=\"1\">Reverse</label></p>';")
    webserver.content_send("}else if(type=='pixel_fill'){")
    webserver.content_send("html='<p><b>Colors (comma-separated):</b><br><input type=\"text\" name=\"preset_'+idx+'_colors\" value=\"#FF0000,#00FF00\" placeholder=\"#FF0000,#00FF00\"></p>'")
    webserver.content_send("+'<p><b>Duration (ms):</b><br><input type=\"number\" name=\"preset_'+idx+'_duration_ms\" value=\"1000\" min=\"100\" max=\"10000\" style=\"width:80px;\"></p>'")
    webserver.content_send("+'<p><label><input type=\"checkbox\" name=\"preset_'+idx+'_reverse\" value=\"1\">Reverse</label></p>';")
    webserver.content_send("}else if(type=='strobe'){")
    webserver.content_send("html='<p><b>Color:</b><br>'")
    webserver.content_send("+'<input type=\"color\" id=\"preset_'+idx+'_color_picker\" value=\"#FF0000\" style=\"width:60px;height:30px;vertical-align:middle;\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_text\\').value=this.value\"> '")
    webserver.content_send("+'<input type=\"text\" id=\"preset_'+idx+'_color_text\" name=\"preset_'+idx+'_color\" value=\"#FF0000\" style=\"width:100px;\" placeholder=\"#rrggbb\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_picker\\').value=this.value\"></p>'")
    webserver.content_send("+'<p><b>Flashes:</b><br><input type=\"number\" name=\"preset_'+idx+'_flashes\" value=\"3\" min=\"1\" max=\"20\" style=\"width:60px;\"></p>'")
    webserver.content_send("+'<p><b>Duration (ms):</b><br><input type=\"number\" name=\"preset_'+idx+'_duration_ms\" value=\"300\" min=\"100\" max=\"5000\" style=\"width:80px;\"></p>'")
    webserver.content_send("+'<p><b>Duty Cycle:</b><br><input type=\"number\" name=\"preset_'+idx+'_duty_cycle\" value=\"0.3\" min=\"0.1\" max=\"0.9\" step=\"0.1\" style=\"width:60px;\"></p>';")
    webserver.content_send("}else if(type=='wave'){")
    webserver.content_send("html='<p><b>Color:</b><br>'")
    webserver.content_send("+'<input type=\"color\" id=\"preset_'+idx+'_color_picker\" value=\"#FF0000\" style=\"width:60px;height:30px;vertical-align:middle;\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_text\\').value=this.value\"> '")
    webserver.content_send("+'<input type=\"text\" id=\"preset_'+idx+'_color_text\" name=\"preset_'+idx+'_color\" value=\"#FF0000\" style=\"width:100px;\" placeholder=\"#rrggbb\" oninput=\"document.getElementById(\\'preset_'+idx+'_color_picker\\').value=this.value\"></p>'")
    webserver.content_send("+'<p><b>Wave Length:</b><br><input type=\"number\" name=\"preset_'+idx+'_wave_length\" value=\"8\" min=\"1\" max=\"32\" style=\"width:60px;\"></p>'")
    webserver.content_send("+'<p><b>Duration (ms):</b><br><input type=\"number\" name=\"preset_'+idx+'_duration_ms\" value=\"2000\" min=\"100\" max=\"10000\" style=\"width:80px;\"></p>'")
    webserver.content_send("+'<p><label><input type=\"checkbox\" name=\"preset_'+idx+'_reverse\" value=\"1\">Reverse</label></p>';")
    webserver.content_send("}")
    webserver.content_send("div.innerHTML=html;")
    webserver.content_send("}")

    webserver.content_send("</script>")
  end

  # Handle animation presets save
  def handle_save()
    try
      var presets = []
      var arg_count = webserver.arg_size()
      var preset_indices = []

      # Find all preset indices
      for i:0..arg_count-1
        if webserver.arg_name(i) == "preset_idx"
          var idx = int(webserver.arg(i))
          if !helpers.contains(preset_indices, idx)
            preset_indices.push(idx)
          end
        end
      end

      # Process each preset
      for idx : preset_indices
        var preset = {}
        var name = webserver.arg(f"preset_{idx}_name")
        var anim_type = webserver.arg(f"preset_{idx}_type")

        if !name || name == "" || !anim_type || anim_type == ""
          continue
        end

        preset['name'] = name
        preset['type'] = anim_type

        # Get type-specific fields
        if anim_type == "kitt_scanner"
          preset['color'] = webserver.arg(f"preset_{idx}_color")
          preset['trail_length'] = int(webserver.arg(f"preset_{idx}_trail_length"))
          preset['speed_led_ms'] = int(webserver.arg(f"preset_{idx}_speed_led_ms"))

        elif anim_type == "pulse"
          preset['color'] = webserver.arg(f"preset_{idx}_color")
          preset['min_brightness'] = real(webserver.arg(f"preset_{idx}_min_brightness"))
          preset['max_brightness'] = real(webserver.arg(f"preset_{idx}_max_brightness"))
          preset['duration_ms'] = int(webserver.arg(f"preset_{idx}_duration_ms"))
          preset['cycles'] = real(webserver.arg(f"preset_{idx}_cycles"))

        elif anim_type == "pixel_spin"
          var colors_str = webserver.arg(f"preset_{idx}_colors")
          var colors_arr = []
          var parts = string.split(colors_str, ',')
          for part : parts
            if part != ""
              colors_arr.push(part)
            end
          end
          preset['colors'] = colors_arr
          preset['trail_length'] = int(webserver.arg(f"preset_{idx}_trail_length"))
          preset['duration_ms'] = int(webserver.arg(f"preset_{idx}_duration_ms"))
          preset['cycles'] = real(webserver.arg(f"preset_{idx}_cycles"))
          preset['reverse'] = webserver.has_arg(f"preset_{idx}_reverse")

        elif anim_type == "pixel_fill"
          var colors_str = webserver.arg(f"preset_{idx}_colors")
          var colors_arr = []
          var parts = string.split(colors_str, ',')
          for part : parts
            if part != ""
              colors_arr.push(part)
            end
          end
          preset['colors'] = colors_arr
          preset['duration_ms'] = int(webserver.arg(f"preset_{idx}_duration_ms"))
          preset['reverse'] = webserver.has_arg(f"preset_{idx}_reverse")

        elif anim_type == "strobe"
          preset['color'] = webserver.arg(f"preset_{idx}_color")
          preset['flashes'] = int(webserver.arg(f"preset_{idx}_flashes"))
          preset['duration_ms'] = int(webserver.arg(f"preset_{idx}_duration_ms"))
          preset['duty_cycle'] = real(webserver.arg(f"preset_{idx}_duty_cycle"))

        elif anim_type == "wave"
          preset['color'] = webserver.arg(f"preset_{idx}_color")
          preset['wave_length'] = int(webserver.arg(f"preset_{idx}_wave_length"))
          preset['duration_ms'] = int(webserver.arg(f"preset_{idx}_duration_ms"))
          preset['reverse'] = webserver.has_arg(f"preset_{idx}_reverse")
        end

        presets.push(preset)
      end

      # Update configuration
      self.config.animation_presets = presets

      # Save to file
      if self.config.save()
        # Reload config into memory
        self.config.reload()

        # Redirect back to page with success indicator
        webserver.redirect("/txuanimations?saved=1")
      else
        raise "error", "Failed to save configuration"
      end

    except .. as e, m
      webserver.content_start("Error")
      webserver.content_send_style()
      webserver.content_send(f"<div style='text-align:center;padding:20px;color:red;'><b>Error saving: {e} - {m}</b></div>")
      webserver.content_stop()
    end
  end
end

return GUIAnimations
