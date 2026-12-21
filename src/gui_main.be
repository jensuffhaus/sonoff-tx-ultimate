# TX Ultimate Main Menu and Test/Simulation Interface
# Provides configuration menu and test/simulation controls

import webserver
import string
import helpers

class GUIMain
  var txu
  var config

  def init(txu)
    self.txu = txu
    self.config = txu.config
  end

  # Serve the main TX Ultimate page
  def handle_page()
    # Reload config from file to get latest changes
    self.config.reload()

    webserver.content_start("TX Ultimate")
    webserver.content_send_style()

    # Page title (Tasmota style)
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>TX Ultimate<hr></h3></div>")

    # Show LED configuration warning if invalid
    var pixel_count = tasmota.cmd("Pixels")["Pixels"]
    if pixel_count != 28 && pixel_count != 32
      webserver.content_send(
        "<div style='background:#ff5661;color:#fff;padding:10px;margin:10px 0 20px 0;border-radius:5px;'>" +
        "<b>⚠ TX Ultimate LED Configuration Issue</b><br>" +
        "Current: " + str(pixel_count) + " LEDs (Expected: 28 or 32)<br>" +
        "<br><a href='/txu?p=basic' style='color:#fff;text-decoration:underline;'>Configure in Basic Settings</a>" +
        "</div>"
      )
    end

    # Segment controls section (no fieldset, no title)
    var segment_count = size(self.config.segments)
    if segment_count > 0

      var segment_idx = 0
      for segment : self.config.segments
        var segment_name = segment['name']
        var friendly_name = segment['friendly_name']
        var is_on = self.txu.segment_states[segment_name]
        var animation_name = segment.find('animation', nil)
        var is_animated = animation_name != nil && animation_name != ""
        var relay_array = segment.find('relay', [])
        var has_relay_link = size(relay_array) > 0

        # Toggle button with segment name and state
        var state_text = is_on ? "ON" : "OFF"
        var bg_style = is_on ? "background:var(--c_btn);" : "background:var(--c_btnoff);"
        var btn_text = f"{friendly_name} {state_text}"
        webserver.content_send(f"<button id='s{segment_idx}' onclick='txuAction(\"txu_segment={segment_name}&txu_action=toggle\");' style='{bg_style};width:100%;'>{btn_text}</button>")

        # Build annotation text
        var info_text = ""
        if is_animated && has_relay_link
          var relay_str = ""
          for i:0..size(relay_array)-1
            if i > 0
              relay_str += ", "
            end
            relay_str += str(relay_array[i])
          end
          info_text = f"(Animated | Linked Relays: {relay_str})"
        elif is_animated
          info_text = "(Animated)"
        elif has_relay_link
          var relay_str = ""
          for i:0..size(relay_array)-1
            if i > 0
              relay_str += ", "
            end
            relay_str += str(relay_array[i])
          end
          info_text = f"(Linked Relays: {relay_str})"
        end

        # Show annotation immediately for animated segments (no color controls)
        if is_animated && info_text != ""
          webserver.content_send(f"<p style='text-align:right;margin:2px 0 15px 0;'><small style='color:#aaa;'>{info_text}</small></p>")
        elif is_animated
          webserver.content_send("<p style='margin:0 0 15px 0;'></p>")
        end

        # Color controls (only for non-animated segments)
        if !is_animated
          # Get current HSV from memory
          var current_hsv = self.txu.segment_colors_hsv[segment_name]

          webserver.content_send("<table style='width:100%;margin-top:5px;'><tbody>")

          # Hue slider with rainbow gradient (0-360 degrees)
          webserver.content_send("<tr><td colspan='2' style='width:100%'>")
          webserver.content_send("<div class='r' style='background-image:linear-gradient(to right,#800,#f00 5%,#ff0 20%,#0f0 35%,#0ff 50%,#00f 65%,#f0f 80%,#f00 95%,#800);'>")
          webserver.content_send(f"<input id='h_{segment_name}' type='range' min='0' max='360' value='0' oninput=\"txuHueChange('{segment_name}',this.value);\">")
          webserver.content_send("</div></td></tr>")

          # Saturation slider (gradient will be updated dynamically based on hue)
          webserver.content_send("<tr><td colspan='2' style='width:100%'>")
          webserver.content_send(f"<div id='sdiv_{segment_name}' class='r' style='background-image:linear-gradient(to right,#808080,#f00);'>")
          webserver.content_send(f"<input id='s_{segment_name}' type='range' min='0' max='100' value='100' oninput=\"txuSatChange('{segment_name}',this.value);\">")
          webserver.content_send("</div></td></tr>")

          # Brightness slider
          webserver.content_send("<tr><td colspan='2' style='width:100%'>")
          webserver.content_send("<div class='r' style='background-image:linear-gradient(to right,#000,#fff);'>")
          webserver.content_send(f"<input id='b_{segment_name}' type='range' min='0' max='100' value='50' oninput=\"txuBriChange('{segment_name}',this.value);\">")
          webserver.content_send("</div></td></tr>")

          # Store initial HSV as data attributes for JavaScript initialization
          webserver.content_send(f"<input type='hidden' id='hsv_{segment_name}' data-h='{current_hsv['h']}' data-s='{current_hsv['s']}' data-v='{current_hsv['v']}'>")

          webserver.content_send("</tbody></table>")
          
          # Show annotation after color controls for non-animated segments
          if info_text != ""
            webserver.content_send(f"<p style='text-align:right;margin:2px 0 15px 0;'><small style='color:#aaa;'>{info_text}</small></p>")
          else
            webserver.content_send("<p style='margin:0 0 15px 0;'></p>")
          end
        end

        segment_idx += 1
      end
    end
    
    # Tap simulation section
    webserver.content_send("<fieldset><legend><b>&nbsp;Tap Simulation&nbsp;</b></legend>")

    var sim_zones = self.config.zones + (size(self.config.multi_taps) > 0 ? [self.txu._multi_zone()] : [])
    var zone_count = size(sim_zones)
    if zone_count == 0
      webserver.content_send("<p><small style='color:#aaa;'>No zones configured.</small></p>")
    else
      for zi:0..zone_count-1
        var zone = sim_zones[zi]

        # Only show simulation for tap-enabled zones
        if !zone.find('tap_enabled', true)
          continue
        end

        var zone_name = zone['name']
        var zone_taps = zone.find('taps', [])
        var max_taps = size(zone_taps)

        if zi > 0
          webserver.content_send("<br>")
        end

        webserver.content_send(f"<fieldset><legend><b>&nbsp;{zone_name}&nbsp;</b></legend>")
        webserver.content_send("<table style='width:100%'>")

        var total_buttons = max_taps + 1  # taps + "> Max"
        var buttons_per_row = 3
        if total_buttons <= 3
          buttons_per_row = total_buttons
        elif total_buttons == 4
          buttons_per_row = 2
        else
          buttons_per_row = 3
        end

        var button_num = 0
        var row_started = false

        for tap_num:1..max_taps+1
          if button_num % buttons_per_row == 0
            if row_started
              webserver.content_send("</tr>")
            end
            webserver.content_send("<tr>")
            row_started = true
          end

          var label = ""
          if tap_num > max_taps
            label = "> Max"
          elif tap_num == 1
            label = "Single"
          elif tap_num == 2
            label = "Double"
          elif tap_num == 3
            label = "Triple"
          else
            label = f"{tap_num}x"
          end

          var cell_width = int(100.0 / buttons_per_row) - 1
          # Use channel 1 of the zone for simulation, or 1 if zone has no channels
          var zone_channels = zone['channels']
          var sim_channel = (size(zone_channels) > 0) ? zone_channels[0] : 1
          var tap_delay = self.config.tap_window / 3
          # Inline JS: queue tap_num taps with delay, using a channel from this zone
          webserver.content_send(f"<td style='width:{cell_width}%'><button onclick='txuSimZone(\"{zone_name}\",{tap_num},{sim_channel},{tap_delay});' style='width:100%'>{label}</button></td>")
          button_num += 1
        end

        # Fill remaining cells
        var remaining = button_num % buttons_per_row
        if remaining > 0
          var cell_width = int(100.0 / buttons_per_row) - 1
          for i:remaining..buttons_per_row-1
            webserver.content_send(f"<td style='width:{cell_width}%'></td>")
          end
        end

        if row_started
          webserver.content_send("</tr>")
        end

        webserver.content_send("</table>")
        webserver.content_send("</fieldset>")
      end
    end

    webserver.content_send("</fieldset>")

    # Gesture simulation section (2 buttons per row, consistent with tap layout)
    webserver.content_send("<br><fieldset><legend><b>&nbsp;Gesture Simulation&nbsp;</b></legend>")
    webserver.content_send("<table style='width:100%'>")
    var gesture_cell_width = int(100.0 / 2) - 1  # 2 buttons per row
    webserver.content_send("<tr>")
    webserver.content_send(f"<td style='width:{gesture_cell_width}%'><button onclick='txuAction(\"txu_gesture=hold\");' style='width:100%'>Hold</button></td>")
    webserver.content_send(f"<td style='width:{gesture_cell_width}%'><button onclick='txuAction(\"txu_gesture=swipe_up\");' style='width:100%'>Swipe Up</button></td>")
    webserver.content_send("</tr>")
    webserver.content_send("<tr>")
    webserver.content_send(f"<td style='width:{gesture_cell_width}%'><button onclick='txuAction(\"txu_gesture=multi\");' style='width:100%'>Multi</button></td>")
    webserver.content_send(f"<td style='width:{gesture_cell_width}%'><button onclick='txuAction(\"txu_gesture=swipe_down\");' style='width:100%'>Swipe Down</button></td>")
    webserver.content_send("</tr>")
    webserver.content_send("</table>")
    webserver.content_send("</fieldset>")

    # Add status display (hidden from user view but used for debugging if needed)
    webserver.content_send("<p id='status' style='display:none;'>Ready</p>")
    webserver.content_send("<img id='poll-img' style='display:none;'>")

    # Add JavaScript for AJAX actions and color control
    webserver.content_send("<script>")

    # Store HSV values for each segment
    webserver.content_send("var segColors={};")

    # Hex to HSV conversion
    webserver.content_send("function hexToHsv(hex){")
    webserver.content_send("hex=hex.replace('#','');")
    webserver.content_send("var r=parseInt(hex.substr(0,2),16)/255;")
    webserver.content_send("var g=parseInt(hex.substr(2,2),16)/255;")
    webserver.content_send("var b=parseInt(hex.substr(4,2),16)/255;")
    webserver.content_send("var max=Math.max(r,g,b),min=Math.min(r,g,b);")
    webserver.content_send("var h,s,v=max;")
    webserver.content_send("var d=max-min;")
    webserver.content_send("s=max==0?0:d/max;")
    webserver.content_send("if(max==min){h=0;}")
    webserver.content_send("else{")
    webserver.content_send("switch(max){")
    webserver.content_send("case r:h=(g-b)/d+(g<b?6:0);break;")
    webserver.content_send("case g:h=(b-r)/d+2;break;")
    webserver.content_send("case b:h=(r-g)/d+4;break;")
    webserver.content_send("}")
    webserver.content_send("h/=6;")
    webserver.content_send("}")
    webserver.content_send("return{h:Math.round(h*360),s:Math.round(s*100),v:Math.round(v*100)};")
    webserver.content_send("}")

    # HSV to Hex conversion
    webserver.content_send("function hsvToHex(h,s,v){")
    webserver.content_send("h=h/360;s=s/100;v=v/100;")
    webserver.content_send("var r,g,b;")
    webserver.content_send("var i=Math.floor(h*6);")
    webserver.content_send("var f=h*6-i;")
    webserver.content_send("var p=v*(1-s);")
    webserver.content_send("var q=v*(1-f*s);")
    webserver.content_send("var t=v*(1-(1-f)*s);")
    webserver.content_send("switch(i%6){")
    webserver.content_send("case 0:r=v;g=t;b=p;break;")
    webserver.content_send("case 1:r=q;g=v;b=p;break;")
    webserver.content_send("case 2:r=p;g=v;b=t;break;")
    webserver.content_send("case 3:r=p;g=q;b=v;break;")
    webserver.content_send("case 4:r=t;g=p;b=v;break;")
    webserver.content_send("case 5:r=v;g=p;b=q;break;")
    webserver.content_send("}")
    webserver.content_send("var rh=('0'+Math.round(r*255).toString(16)).slice(-2);")
    webserver.content_send("var gh=('0'+Math.round(g*255).toString(16)).slice(-2);")
    webserver.content_send("var bh=('0'+Math.round(b*255).toString(16)).slice(-2);")
    webserver.content_send("return'#'+rh+gh+bh;")
    webserver.content_send("}")

    # Initialize segment colors from current values
    webserver.content_send("function initColors(){")
    webserver.content_send("console.log('Initializing colors...');")
    for segment : self.config.segments
      var segment_name = segment['name']
      var animation_name = segment.find('animation', nil)
      # Only initialize color controls for non-animated segments
      if animation_name == nil || animation_name == ""
        webserver.content_send(f"var hsv=eb('hsv_{segment_name}');")
        webserver.content_send(f"if(hsv){{")
        webserver.content_send(f"var h=parseInt(hsv.getAttribute('data-h'));")
        webserver.content_send(f"var s=parseInt(hsv.getAttribute('data-s'));")
        webserver.content_send(f"var v=parseInt(hsv.getAttribute('data-v'));")
        webserver.content_send(f"console.log('Init {segment_name}: H='+h+' S='+s+' V='+v);")
        webserver.content_send(f"segColors['{segment_name}']={{h:h,s:s,v:v}};")
        webserver.content_send(f"eb('h_{segment_name}').value=h;")
        webserver.content_send(f"eb('s_{segment_name}').value=s;")
        webserver.content_send(f"eb('b_{segment_name}').value=v;")
        webserver.content_send(f"updateSatGradient('{segment_name}',h);")
        webserver.content_send(f"}}")
      end
    end
    webserver.content_send("}")
    webserver.content_send("")

    # Update saturation gradient based on hue
    webserver.content_send("function updateSatGradient(seg,hue){")
    webserver.content_send("var div=eb('sdiv_'+seg);")
    webserver.content_send("if(div){")
    webserver.content_send("var col='hsl('+hue+',100%,50%)';")
    webserver.content_send("div.style.backgroundImage='linear-gradient(to right,#808080,'+col+')';")
    webserver.content_send("}")
    webserver.content_send("}")

    # Send color update to backend
    webserver.content_send("function sendColorUpdate(seg){")
    webserver.content_send("var hsv=segColors[seg];")
    webserver.content_send("if(!hsv){console.log('No HSV for '+seg);return;}")
    webserver.content_send("console.log('HSV for '+seg+': H='+hsv.h+' S='+hsv.s+' V='+hsv.v);")
    webserver.content_send("var hex=hsvToHex(hsv.h,hsv.s,hsv.v);")
    webserver.content_send("console.log('Hex result: '+hex);")
    webserver.content_send("var url='/txu?p=main_action&txu_seg_color='+seg+'&h='+hsv.h+'&s='+hsv.s+'&v='+hsv.v;")
    webserver.content_send("console.log('Sending: '+url);")
    webserver.content_send("var xr=new XMLHttpRequest();")
    webserver.content_send("xr.open('GET',url,true);")
    webserver.content_send("xr.send();")
    webserver.content_send("}")

    # Hue change handler
    webserver.content_send("function txuHueChange(seg,val){")
    webserver.content_send("if(!segColors[seg])return;")
    webserver.content_send("segColors[seg].h=parseInt(val);")
    webserver.content_send("updateSatGradient(seg,val);")
    webserver.content_send("sendColorUpdate(seg);")
    webserver.content_send("}")

    # Saturation change handler
    webserver.content_send("function txuSatChange(seg,val){")
    webserver.content_send("if(!segColors[seg])return;")
    webserver.content_send("segColors[seg].s=parseInt(val);")
    webserver.content_send("sendColorUpdate(seg);")
    webserver.content_send("}")

    # Brightness change handler
    webserver.content_send("function txuBriChange(seg,val){")
    webserver.content_send("if(!segColors[seg])return;")
    webserver.content_send("segColors[seg].v=parseInt(val);")
    webserver.content_send("sendColorUpdate(seg);")
    webserver.content_send("}")

    # Zone tap simulation helper
    webserver.content_send("function txuSimZone(zone,count,channel,delay){")
    webserver.content_send("var xr=new XMLHttpRequest();")
    webserver.content_send("xr.open('GET','/txu?p=main_action&txu_sim_zone='+zone+'&txu_sim_count='+count+'&txu_sim_channel='+channel+'&txu_sim_delay='+delay,true);")
    webserver.content_send("xr.onload=function(){setTimeout(pollState,500);};")
    webserver.content_send("xr.send();")
    webserver.content_send("}")

    # Generic action handler
    webserver.content_send("function txuAction(params){")
    webserver.content_send("var xr=new XMLHttpRequest();")
    webserver.content_send("xr.open('GET','/txu?p=main_action&'+params,true);")
    webserver.content_send("xr.onload=function(){pollState();};")
    webserver.content_send("xr.send();")
    webserver.content_send("}")

    # Polling function
    webserver.content_send("var pollCount=0;")
    webserver.content_send("function pollState(){")
    webserver.content_send("pollCount++;")
    webserver.content_send("var xr=new XMLHttpRequest();")
    webserver.content_send("xr.open('GET','/txu?p=main_state&_='+Date.now(),true);")
    webserver.content_send("xr.onload=function(){")
    webserver.content_send("try{")
    webserver.content_send("var data=JSON.parse(this.responseText);")
    webserver.content_send("if(data.segments){")
    webserver.content_send("for(var seg in data.segments){")
    webserver.content_send("var sd=data.segments[seg];")
    # Update button state and text
    webserver.content_send("var idx=sd.idx;")
    webserver.content_send("if(idx!=undefined){")
    webserver.content_send("var btn=eb('s'+idx);")
    webserver.content_send("if(btn){")
    webserver.content_send("btn.innerHTML=sd.label;")
    webserver.content_send("btn.style.background=sd.state?'var(--c_btn)':'var(--c_btnoff)';")
    webserver.content_send("}")
    webserver.content_send("}")
    # Update color sliders if HSV changed (direct comparison, no conversion!)
    webserver.content_send("if(sd.h!=undefined && sd.s!=undefined && sd.v!=undefined && segColors[seg]){")
    webserver.content_send("if(sd.h!=segColors[seg].h||sd.s!=segColors[seg].s||sd.v!=segColors[seg].v){")
    webserver.content_send("segColors[seg]={h:sd.h,s:sd.s,v:sd.v};")
    webserver.content_send("eb('h_'+seg).value=sd.h;")
    webserver.content_send("eb('s_'+seg).value=sd.s;")
    webserver.content_send("eb('b_'+seg).value=sd.v;")
    webserver.content_send("updateSatGradient(seg,sd.h);")
    webserver.content_send("}")
    webserver.content_send("}")
    webserver.content_send("}")
    webserver.content_send("}")
    webserver.content_send("}catch(e){console.log('Poll error:'+e);}")
    webserver.content_send("};")
    webserver.content_send("xr.send();")
    webserver.content_send("}")

    # Start polling every 2.345 seconds
    webserver.content_send("setInterval(pollState,2345);")
    webserver.content_send("setTimeout(pollState,500);")

    # Initialize colors IMMEDIATELY on page load (before any user interaction)
    webserver.content_send("initColors();")

    webserver.content_send("</script>")

    # Navigation menu
    webserver.content_send(helpers.render_navigation("main"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end

  # Handle AJAX action requests - dedicated endpoint
  def handle_action()
    # Handle segment toggle
    if webserver.has_arg("txu_segment")
      var segment_name = webserver.arg("txu_segment")
      var action = webserver.arg("txu_action")

      if action == "toggle"
        var current_state = self.txu.segment_states[segment_name]
        # sync_relays=true: local segment changes should update linked relays
        self.txu._set_light_state(segment_name, !current_state, true)
      end
    end

    # Handle tap simulation (zone-based)
    if webserver.has_arg("txu_sim_zone")
      var channel = int(webserver.arg("txu_sim_channel"))
      var count = int(webserver.arg("txu_sim_count"))
      var tap_delay = int(webserver.arg("txu_sim_delay"))

      for i:1..count
        tasmota.set_timer((i-1) * tap_delay, /-> self.txu._track_tap(channel))
      end
    end

    # Handle gesture simulations
    if webserver.has_arg("txu_gesture")
      var gesture = webserver.arg("txu_gesture")

      if gesture == "hold"
        self.txu._do_hold(1, self.txu.HARDWARE_HOLD_MS)
      elif gesture == "multi"
        self.txu._do_multi()
      elif gesture == "swipe_up"
        self.txu._do_swipe_up(10, 1, nil)  # full panel, bottom to top
      elif gesture == "swipe_down"
        self.txu._do_swipe_down(1, 10, nil)  # full panel, top to bottom
      end
    end

    # Handle segment color changes (HSV format from sliders)
    if webserver.has_arg("txu_seg_color")
      var segment_name = webserver.arg("txu_seg_color")

      # Get HSV values from request
      if webserver.has_arg("h") && webserver.has_arg("s") && webserver.has_arg("v")
        var h = int(webserver.arg("h"))
        var s = int(webserver.arg("s"))
        var v = int(webserver.arg("v"))

        print(f"GUI Color Change: {segment_name} H={h} S={s} V={v}")

        # Update segment color and publish to MQTT (publish_mqtt=true)
        # Direct HSV storage - no conversion!
        self.txu._set_segment_color(segment_name, h, s, v, true)
      end
    end

    # Return JSON response with segment states
    import json
    var response = {
      'status': 'ok',
      'timestamp': tasmota.rtc()['local'],
      'segments': {}
    }

    # Add current segment states
    for segment : self.config.segments
      var segment_name = segment['name']
      response['segments'][segment_name] = self.txu.segment_states[segment_name]
    end

    webserver.content_response(json.dump(response))
  end

  # Handle state polling - returns current state for UI sync
  def handle_state()
    import json
    var response = {
      'timestamp': tasmota.rtc()['local'],
      'segments': {}
    }

    # Add current segment states and colors (as HSV)
    var segment_idx = 0
    for segment : self.config.segments
      var segment_name = segment['name']
      var friendly_name = segment['friendly_name']
      var animation_name = segment.find('animation', nil)
      var is_animated = animation_name != nil && animation_name != ""
      var is_on = self.txu.segment_states[segment_name]
      
      var state_text = is_on ? "ON" : "OFF"
      var label = f"{friendly_name} {state_text}"

      var seg_data = {
        'state': is_on,
        'idx': segment_idx,
        'label': label
      }

      # Add HSV for non-animated segments (direct, no conversion!)
      if !is_animated
        var hsv = self.txu.segment_colors_hsv[segment_name]
        seg_data['h'] = hsv['h']
        seg_data['s'] = hsv['s']
        seg_data['v'] = hsv['v']
      end

      response['segments'][segment_name] = seg_data
      segment_idx += 1
    end

    webserver.content_response(json.dump(response))
  end

end

return GUIMain
