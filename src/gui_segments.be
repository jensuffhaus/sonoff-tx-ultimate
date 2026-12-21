# Segments Configuration

import webserver
import string
import helpers

class GUISegments
  var config

  def init(config)
    self.config = config
  end

  def handle_page()
    self.config.reload()

    # Get relay count
    var relay_count = tasmota.get_power().size()
    if relay_count == 0
      relay_count = 8  # Default
    end

    # Check if we should trigger restart after rendering (after save redirect)
    var should_restart = webserver.has_arg("saved")

    webserver.content_start("Segments")
    webserver.content_send_style()

    # Tasmota-style page title
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>LED Segments<hr></h3></div>")

    # Show success message if redirected after save
    if should_restart
      webserver.content_send("<div style='background:#47c266;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'><b>✓ Saved successfully!</b></div>")
    end

    webserver.content_send("<form method='post' action='/txu?p=segments_save'>")

    # Display segments
    var segment_count = size(self.config.segments)

    for i:0..segment_count-1
      var segment = self.config.segments[i]
      var display_num = i + 1

      if i > 0
        webserver.content_send("<br>")
      end
      webserver.content_send(f"<fieldset>")
      webserver.content_send(f"<legend><b>&nbsp;Segment #{display_num}&nbsp;</b></legend>")

      # Name - label above
      var name_val = segment.find('name', '')
      webserver.content_send(f"<p><b>Name:</b><br><input type='text' name='seg_{i}_name' value='{name_val}' required></p>")

      # Friendly Name - label above
      var fname_val = segment.find('friendly_name', '')
      webserver.content_send(f"<p><b>Friendly Name:</b><br><input type='text' name='seg_{i}_fname' value='{fname_val}'></p>")

      # LEDs - label above
      var leds_val = helpers.join_list(segment.find('leds', []))
      webserver.content_send(f"<p><b>LEDs:</b><br><input type='text' name='seg_{i}_leds' value='{leds_val}' placeholder='1,2,3' required></p>")

      # Color with color picker - label above
      var color_val = segment.find('color', '#000000')
      webserver.content_send(f"<p><b>Color:</b><br>")
      webserver.content_send(f"<input type='color' id='seg_{i}_color_picker' value='{color_val}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('seg_{i}_color_text').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='seg_{i}_color_text' name='seg_{i}_color' value='{color_val}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('seg_{i}_color_picker').value=this.value\"></p>")

      # Animation
      var anim_val = segment.find('animation', '')
      if anim_val == nil
        anim_val = ''
      end
      webserver.content_send("<p><b>Animation:</b><br>")
      webserver.content_send(f"<select name='seg_{i}_animation'>")

      var none_selected = (anim_val == '') ? ' selected' : ''
      webserver.content_send(f"<option value=''{none_selected}>None (static color)</option>")

      for preset : self.config.animation_presets
        var preset_name = preset['name']
        var selected = (anim_val == preset_name) ? ' selected' : ''
        webserver.content_send(f"<option value='{preset_name}'{selected}>{preset_name}</option>")
      end
      webserver.content_send("</select></p>")

      # Relay
      var relay_array = segment.find('relay', [])
      webserver.content_send("<p><b>Relay Link</b><br>")
      for r:1..relay_count
        var checked = false
        # Check if this relay is in the array
        if type(relay_array) == 'int'
          checked = (relay_array == r)
        else
          for relay_num : relay_array
            if relay_num == r
              checked = true
              break
            end
          end
        end
        var check_attr = checked ? " checked" : ""
        webserver.content_send(f"<label><input type='checkbox' name='seg_{i}_relay' value='{r}'{check_attr}>{r}</label> ")
      end
      webserver.content_send("<br><small style='color:#aaa;'>Linked segments sync with relay state (bidirectional)</small></p>")

      webserver.content_send("<p><button type='button' onclick='this.parentElement.parentElement.remove();' class='bred'>Remove</button></p>")
      webserver.content_send("</fieldset>")
    end

    webserver.content_send("<p><button type='button' onclick='addSegment();'>+ Add Segment</button></p>")
    webserver.content_send("<p><button type='submit' class='bgrn'>Save</button></p>")
    webserver.content_send("</form>")

    # JavaScript for Add Segment functionality
    webserver.content_send("<script>")
    webserver.content_send("var segmentCount = " + str(segment_count) + ";")
    webserver.content_send("var relayCount = " + str(relay_count) + ";")
    webserver.content_send("function addSegment() {")
    webserver.content_send("  var form = document.querySelector('form[action=\"/txu?p=segments_save\"]');")
    webserver.content_send("  var addBtn = form.querySelector('button[onclick*=\"addSegment\"]').parentElement;")
    webserver.content_send("  var br = document.createElement('br');")
    webserver.content_send("  var fieldset = document.createElement('fieldset');")
    webserver.content_send("  var html = '<legend><b>&nbsp;Segment #' + (segmentCount + 1) + '&nbsp;</b></legend>';")
    webserver.content_send("  html += '<p><b>Name:</b><br><input type=\"text\" name=\"seg_' + segmentCount + '_name\" required></p>';")
    webserver.content_send("  html += '<p><b>Friendly Name:</b><br><input type=\"text\" name=\"seg_' + segmentCount + '_fname\"></p>';")
    webserver.content_send("  html += '<p><b>LEDs:</b><br><input type=\"text\" name=\"seg_' + segmentCount + '_leds\" placeholder=\"1,2,3\" required></p>';")
    webserver.content_send("  html += '<p><b>Color:</b><br>';")
    webserver.content_send("  html += '<input type=\"color\" id=\"seg_' + segmentCount + '_color_picker\" value=\"#000000\" style=\"width:60px;height:30px;vertical-align:middle;\" oninput=\"document.getElementById(\\'seg_' + segmentCount + '_color_text\\').value=this.value\"> ';")
    webserver.content_send("  html += '<input type=\"text\" id=\"seg_' + segmentCount + '_color_text\" name=\"seg_' + segmentCount + '_color\" value=\"#000000\" style=\"width:100px;\" placeholder=\"#rrggbb\" oninput=\"document.getElementById(\\'seg_' + segmentCount + '_color_picker\\').value=this.value\"></p>';")
    webserver.content_send("  html += '<p><b>Animation:</b><br><select name=\"seg_' + segmentCount + '_animation\">';")
    webserver.content_send("  html += '<option value=\"\">None (static color)</option>';")
    
    # Add animation presets to JavaScript
    for preset : self.config.animation_presets
      var preset_name = preset['name']
      webserver.content_send(f"  html += '<option value=\"{preset_name}\">{preset_name}</option>';")
    end
    
    webserver.content_send("  html += '</select></p>';")
    webserver.content_send("  html += '<p><b>Relay Link</b><br>';")
    webserver.content_send("  for (var r = 1; r <= relayCount; r++) {")
    webserver.content_send("    html += '<label><input type=\"checkbox\" name=\"seg_' + segmentCount + '_relay\" value=\"' + r + '\">' + r + '</label> ';")
    webserver.content_send("  }")
    webserver.content_send("  html += '<br><small style=\"color:#aaa;\">Linked segments sync with relay state (bidirectional)</small></p>';")
    webserver.content_send("  html += '<p><button type=\"button\" onclick=\"this.parentElement.parentElement.remove();\" class=\"bred\">Remove</button></p>';")
    webserver.content_send("  fieldset.innerHTML = html;")
    webserver.content_send("  form.insertBefore(br, addBtn);")
    webserver.content_send("  form.insertBefore(fieldset, addBtn);")
    webserver.content_send("  segmentCount++;")
    webserver.content_send("}")
    webserver.content_send("</script>")

    # Navigation menu
    webserver.content_send(helpers.render_navigation("segments"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()

    # Trigger Berry restart AFTER page is fully rendered and sent
    if should_restart
      tasmota.set_timer(100, /-> tasmota.cmd("BrRestart"))
    end
  end

  def handle_save()
    try
      var new_segments = []
      var arg_count = webserver.arg_size()
      var max_index = -1

      # Find highest segment index
      for i:0..arg_count-1
        var arg_name = webserver.arg_name(i)
        if string.find(arg_name, "seg_") == 0
          var idx_end = string.find(arg_name, "_", 4)
          if idx_end > 4
            var idx = int(arg_name[4..idx_end-1])
            if idx > max_index
              max_index = idx
            end
          end
        end
      end

      # Process each segment index
      for idx:0..max_index
        var name = webserver.arg(f"seg_{idx}_name")
        var fname = webserver.arg(f"seg_{idx}_fname")
        var leds_str = webserver.arg(f"seg_{idx}_leds")
        var color = webserver.arg(f"seg_{idx}_color")
        var animation = webserver.arg(f"seg_{idx}_animation")

        # Skip if name or leds missing
        if !name || name == "" || !leds_str || leds_str == ""
          continue
        end

        # Get relay checkboxes
        var relay_array = []
        for i:0..arg_count-1
          if webserver.arg_name(i) == f"seg_{idx}_relay"
            relay_array.push(int(webserver.arg(i)))
          end
        end

        # Build segment
        var segment = {}
        segment['name'] = name
        segment['friendly_name'] = (fname && fname != "") ? fname : name
        segment['leds'] = helpers.parse_int_list(leds_str)
        segment['color'] = (color && color != "") ? color : "#000000"
        segment['animation'] = (animation && animation != "") ? animation : nil
        segment['relay'] = relay_array

        new_segments.push(segment)
      end

      # Update and save
      self.config.segments = new_segments

      if self.config.save()
        # Redirect to a success page, restart will be triggered after page renders
        webserver.redirect("/txu?p=segments&saved=1")
      else
        webserver.content_start("Save Error")
        webserver.content_send_style()
        webserver.content_send("<p><b>Failed to save!</b></p>")
        webserver.content_send("<p><form action='/txu' method='get'><input type='hidden' name='p' value='segments'><button>Back</button></form></p>")
        webserver.content_stop()
      end

    except .. as e, m
      webserver.content_start("Error")
      webserver.content_send_style()
      webserver.content_send(f"<p><b>Error:</b> {e} - {m}</p>")
      webserver.content_send("<p><form action='/txu' method='get'><input type='hidden' name='p' value='segments'><button>Back</button></form></p>")
      webserver.content_stop()
    end
  end
end

return GUISegments
