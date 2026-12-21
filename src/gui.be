# TX Ultimate GUI Extensions
# Adds tap simulation buttons and configuration interface to Tasmota web GUI

import webserver
import gui_basic
import gui_swipes
import gui_zones
import gui_multi
import gui_animations
import gui_main
import gui_segments
import gui_blueprints

class GUI : Driver
  var txu
  var config
  var gui_basic
  var gui_swipes
  var gui_zones
  var gui_multi
  var gui_animations
  var gui_main
  var gui_segments
  var gui_blueprints

  def init(txu)
    self.txu = txu
    self.config = txu.config
    self.gui_basic = gui_basic(self.config)
    self.gui_swipes = gui_swipes(self.config, txu)
    self.gui_zones = gui_zones(self.config, txu)
    self.gui_multi = gui_multi(self.config, txu)
    self.gui_animations = gui_animations(self.config)
    self.gui_main = gui_main(txu)
    self.gui_segments = gui_segments(self.config)
    self.gui_blueprints = gui_blueprints(self.config, txu)

    tasmota.add_driver(self)
  end

  # Register web handlers when web server is ready
  def web_add_handler()
    webserver.on("/txubasic", / -> self.gui_basic.handle_page(), webserver.HTTP_GET)
    webserver.on("/txubasic_save", / -> self.gui_basic.handle_save(), webserver.HTTP_POST)
    webserver.on("/txuswipes", / -> self.gui_swipes.handle_page(), webserver.HTTP_GET)
    webserver.on("/txuswipes_save", / -> self.gui_swipes.handle_save(), webserver.HTTP_POST)
    self.gui_blueprints.register()
    webserver.on("/txuzones", / -> self.gui_zones.handle_page(), webserver.HTTP_GET)
    webserver.on("/txuzones_save", / -> self.gui_zones.handle_save(), webserver.HTTP_POST)
    webserver.on("/txumulti", / -> self.gui_multi.handle_page(), webserver.HTTP_GET)
    webserver.on("/txumulti_save", / -> self.gui_multi.handle_save(), webserver.HTTP_POST)
    webserver.on("/txuanimations", / -> self.gui_animations.handle_page(), webserver.HTTP_GET)
    webserver.on("/txuanimations_save", / -> self.gui_animations.handle_save(), webserver.HTTP_POST)
    webserver.on("/txusegments", / -> self.gui_segments.handle_page(), webserver.HTTP_GET)
    webserver.on("/txusegments_save", / -> self.gui_segments.handle_save(), webserver.HTTP_POST)
    webserver.on("/txumain", / -> self.gui_main.handle_page(), webserver.HTTP_GET)
    webserver.on("/txumain_action", / -> self.gui_main.handle_action(), webserver.HTTP_GET)
    webserver.on("/txumain_state", / -> self.gui_main.handle_state(), webserver.HTTP_GET)
  end

  # Handle sensor display on main page (called by Tasmota)
  def web_sensor()
    # Currently not used - could be used to display status on main page
  end

  # Check LED configuration
  def _check_led_config()
    var pixel_count = tasmota.cmd("Pixels")["Pixels"]
    var is_valid = (pixel_count == 28 || pixel_count == 32)
    
    return {
      'count': pixel_count,
      'valid': is_valid
    }
  end

  # Add single button to main page
  def web_add_main_button()
    var led_check = self._check_led_config()
    
    # Show warning if LED config is invalid
    if !led_check['valid']
      webserver.content_send(
        "<div style='background:#ff5661;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'>" +
        "<b>⚠ TX Ultimate LED Configuration Issue</b><br>" +
        "Current: " + str(led_check['count']) + " LEDs (Expected: 28 or 32)<br>" +
        "<br><a href='/txubasic' style='color:#fff;text-decoration:underline;'>Configure in Basic Settings</a>" +
        "</div>"
      )
    end
    
    # Always show the TX Ultimate button
    webserver.content_send("<p></p><form id='txumain' style='display:block;' action='/txumain' method='get'><button>TX Ultimate</button></form>")
  end

  # Add configuration menu buttons
  def web_add_config_button()
    # Don't add TX Ultimate buttons here - they're on the TX Ultimate page
  end
end

return GUI
