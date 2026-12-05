# TX Ultimate Gesture Configuration (Multi-touch, Swipes)

import webserver
import helpers

class GUIGestures
  var config

  def init(config)
    self.config = config
  end

  def handle_page()
    self.config.reload()

    var relay_count = tasmota.get_power().size()
    if relay_count == 0
      relay_count = 8  # Default
    end

    webserver.content_start("Gestures")
    webserver.content_send_style()

    # Show success message if redirected after save
    if webserver.has_arg("saved")
      webserver.content_send("<div style='background:#47c266;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'><b>✓ Gesture configuration saved successfully!</b></div>")
    end

    # Page title (Tasmota style)
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>TXU - Gestures<hr></h3></div>")
    
    webserver.content_send("<form method='post' action='txugestures_save'>")

    # Multi-touch
    webserver.content_send("<fieldset><legend><b>&nbsp;Multi-Touch&nbsp;</b></legend>")
    webserver.content_send("<p><b>On:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.multi_on_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='multi_on' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("<p><b>Off:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.multi_off_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='multi_off' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("<p><b>Toggle:</b><br>")
    for i:1..relay_count
      var checked = helpers.contains(self.config.multi_toggle_relays, i) ? " checked" : ""
      webserver.content_send(f"<label><input type='checkbox' name='multi_toggle' value='{i}'{checked}>{i}</label> ")
    end
    webserver.content_send("</p>")
    webserver.content_send("</fieldset>")

    # Swipe Up
    webserver.content_send("<br><fieldset><legend><b>&nbsp;Swipe Up&nbsp;</b></legend>")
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

    # Navigation menu
    webserver.content_send(helpers.render_navigation("txugestures"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end

  def handle_save()
    try
      # Update gesture configurations from checkboxes
      var arg_count = webserver.arg_size()
      
      self.config.multi_on_relays = helpers.get_checkbox_values("multi_on", arg_count)
      self.config.multi_off_relays = helpers.get_checkbox_values("multi_off", arg_count)
      self.config.multi_toggle_relays = helpers.get_checkbox_values("multi_toggle", arg_count)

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
        webserver.redirect("/txugestures?saved=1")
        webserver.content_stop()
      else
        webserver.content_start("Save Error")
        webserver.content_send_style()
        webserver.content_send("<p><b>Failed to save!</b></p>")
        webserver.content_send("<p><form action='/txugestures' method='get'><button>Back</button></form></p>")
        webserver.content_stop()
      end

    except .. as e, m
      webserver.content_start("Error")
      webserver.content_send_style()
      webserver.content_send(f"<p><b>Error:</b> {e} - {m}</p>")
      webserver.content_send("<p><form action='txu_gestures' method='get'><button>Back</button></form></p>")
      webserver.content_stop()
    end
  end
end

return GUIGestures
