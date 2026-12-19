# TX Ultimate Touch Zones Configuration
# Each zone defines channels and per-zone tap and/or hold actions.

import webserver
import string
import helpers

class GUIZones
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

    webserver.content_start("Touch Zones")
    webserver.content_send_style()

    # Tasmota-style page title
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>Touch Zones<hr></h3></div>")

    # Success message
    if webserver.has_arg("saved")
      webserver.content_send("<div style='background:#47c266;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'><b>&#10003; Touch zones saved successfully!</b></div>")
    end

    webserver.content_send("<form method='post' action='txuzones_save'>")

    # --- General settings fieldset ---
    webserver.content_send("<fieldset><legend><b>&nbsp;General&nbsp;</b></legend>")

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

    # --- Zone fieldsets ---
    var zone_count = size(self.config.zones)

    for zi:0..zone_count-1
      var zone = self.config.zones[zi]
      var zone_name = zone.find('name', f"zone{zi}")
      var zone_channels = zone.find('channels', [])
      var zone_taps = zone.find('taps', [])
      var tap_enabled = zone.find('tap_enabled', true)
      var hold_enabled = zone.find('hold_enabled', false)
      var zone_holds = zone.find('holds', [])

      webserver.content_send("<br>")
      webserver.content_send(f"<fieldset id='zone_{zi}'>")
      webserver.content_send(f"<legend><b>&nbsp;Zone {zi+1}&nbsp;</b></legend>")

      # Name
      webserver.content_send(f"<p><b>Name:</b><br><input type='text' name='zone_{zi}_name' value='{zone_name}' placeholder='e.g. left'></p>")

      # Channels
      var ch_str = helpers.join_list(zone_channels)
      webserver.content_send(f"<p><b>Channels:</b><br><input type='text' name='zone_{zi}_channels' value='{ch_str}' placeholder='1,2,3'></p>")

      # Mode checkboxes
      var tap_chk = tap_enabled ? " checked" : ""
      var hold_chk = hold_enabled ? " checked" : ""
      webserver.content_send(f"<p><b>Mode:</b><br>")
      webserver.content_send(f"<label><input type='checkbox' id='zone_{zi}_tap_enabled' name='zone_{zi}_tap_enabled' value='1' onchange='toggleZoneModes({zi});'{tap_chk}> Tap</label>&nbsp;&nbsp;")
      webserver.content_send(f"<label><input type='checkbox' id='zone_{zi}_hold_enabled' name='zone_{zi}_hold_enabled' value='1' onchange='toggleZoneModes({zi});'{hold_chk}> Hold</label></p>")

      # Tap section (show/hide based on tap_enabled)
      var tap_display = tap_enabled ? "" : " style='display:none;'"
      webserver.content_send(f"<div id='zone_{zi}_tap_section'{tap_display}>")

      var tap_count_z = size(zone_taps)
      for ti:0..tap_count_z-1
        var tap = zone_taps[ti]
        var tap_leds = helpers.join_list(tap.find('leds', []))
        var tap_color = tap.find('color', '#080800')
        var tap_on = tap.find('on', [])
        var tap_off = tap.find('off', [])
        var tap_toggle_r = tap.find('toggle', [])

        webserver.content_send(ti > 0 ? f"<br><fieldset id='zone_{zi}_tap_{ti}'>" : f"<fieldset id='zone_{zi}_tap_{ti}'>")
        webserver.content_send(f"<legend><b>&nbsp;Tap {ti+1}&nbsp;</b></legend>")

        webserver.content_send(f"<p><b>LEDs:</b><br><input type='text' name='zone_{zi}_tap_{ti}_leds' value='{tap_leds}' placeholder='1,2,3'></p>")

        # Color — paired picker + text
        webserver.content_send(f"<p><b>Color:</b><br>")
        webserver.content_send(f"<input type='color' id='z{zi}t{ti}_cpicker' value='{tap_color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('z{zi}t{ti}_ctext').value=this.value\"> ")
        webserver.content_send(f"<input type='text' id='z{zi}t{ti}_ctext' name='zone_{zi}_tap_{ti}_color' value='{tap_color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('z{zi}t{ti}_cpicker').value=this.value\"></p>")

        webserver.content_send("<p><b>On:</b><br>")
        for r:1..relay_count
          var chk = helpers.contains(tap_on, r) ? " checked" : ""
          webserver.content_send(f"<label><input type='checkbox' name='zone_{zi}_tap_{ti}_on' value='{r}'{chk}>{r}</label> ")
        end
        webserver.content_send("</p>")

        webserver.content_send("<p><b>Off:</b><br>")
        for r:1..relay_count
          var chk = helpers.contains(tap_off, r) ? " checked" : ""
          webserver.content_send(f"<label><input type='checkbox' name='zone_{zi}_tap_{ti}_off' value='{r}'{chk}>{r}</label> ")
        end
        webserver.content_send("</p>")

        webserver.content_send("<p><b>Toggle:</b><br>")
        for r:1..relay_count
          var chk = helpers.contains(tap_toggle_r, r) ? " checked" : ""
          webserver.content_send(f"<label><input type='checkbox' name='zone_{zi}_tap_{ti}_toggle' value='{r}'{chk}>{r}</label> ")
        end
        webserver.content_send("</p>")

        webserver.content_send(f"<p><button type='button' onclick='removeTap({zi},{ti});' class='bred'>Remove Tap</button></p>")
        webserver.content_send("</fieldset>")
      end

      # Add Tap button — inside tap section, carries data-zone for addTap() lookup
      webserver.content_send(f"<p><button type='button' data-zone='{zi}' onclick='addTap({zi});'>+ Add Tap</button></p>")
      webserver.content_send("</div>")  # end zone_{zi}_tap_section

      # Hold section (show/hide based on hold_enabled)
      var hold_display = hold_enabled ? "" : " style='display:none;'"
      webserver.content_send(f"<div id='zone_{zi}_hold_section'{hold_display}>")

      for hi:0..size(zone_holds)-1
        var hold = zone_holds[hi]
        var hold_name = hold.find('name', '')
        var hold_min = hold.find('min_ms', 1000)

        webserver.content_send(hi > 0 ? f"<br><fieldset id='zone_{zi}_hold_{hi}'>" : f"<fieldset id='zone_{zi}_hold_{hi}'>")
        webserver.content_send(f"<legend><b>&nbsp;Hold {hi+1}&nbsp;</b></legend>")

        webserver.content_send(f"<p><b>Name:</b><br><input type='text' name='zone_{zi}_hold_{hi}_name' value='{hold_name}' placeholder='optional, e.g. long'></p>")
        webserver.content_send(f"<p><b>Minimum Duration:</b><br><input type='number' name='zone_{zi}_hold_{hi}_min_ms' value='{hold_min}' min='100' max='5000' style='width:120px;'> ms</p>")

        for action : [['on', 'On'], ['off', 'Off'], ['toggle', 'Toggle']]
          var selected = hold.find(action[0], [])
          webserver.content_send(f"<p><b>{action[1]}:</b><br>")
          for r:1..relay_count
            var chk = helpers.contains(selected, r) ? " checked" : ""
            webserver.content_send(f"<label><input type='checkbox' name='zone_{zi}_hold_{hi}_{action[0]}' value='{r}'{chk}>{r}</label> ")
          end
          webserver.content_send("</p>")
        end

        webserver.content_send(f"<p><button type='button' onclick='removeHold({zi},{hi});' class='bred'>Remove Hold</button></p>")
        webserver.content_send("</fieldset>")
      end

      # Add Hold button — inside hold section, carries data-hold-zone for addHold() lookup
      webserver.content_send(f"<p><button type='button' data-hold-zone='{zi}' onclick='addHold({zi});'>+ Add Hold</button></p>")
      webserver.content_send("</div>")  # end zone_{zi}_hold_section

      # Remove Zone button
      webserver.content_send(f"<p><button type='button' onclick='removeZone({zi});' class='bred'>Remove Zone</button></p>")

      webserver.content_send("</fieldset>")
    end

    # Add Zone / Save buttons
    webserver.content_send("<p><button type='button' onclick='addZone();'>+ Add Zone</button></p>")
    webserver.content_send("<p><button type='submit' class='bgrn'>Save</button></p>")
    webserver.content_send("</form>")

    # JavaScript
    webserver.content_send("<script>")
    webserver.content_send("var zoneCount=" + str(zone_count) + ";")
    webserver.content_send("var relayCount=" + str(relay_count) + ";")

    # tapCounts: tracks how many tap fieldsets each zone has so addTap() uses the right index
    webserver.content_send("var tapCounts={};")
    for zi:0..zone_count-1
      var zone = self.config.zones[zi]
      webserver.content_send(f"tapCounts[{zi}]={size(zone.find('taps', []))};")
    end

    # holdCounts: same as tapCounts, for addHold()
    webserver.content_send("var holdCounts={};")
    for zi:0..zone_count-1
      var zone = self.config.zones[zi]
      webserver.content_send(f"holdCounts[{zi}]={size(zone.find('holds', []))};")
    end

    # toggleZoneModes: show/hide tap and hold sections based on mode checkboxes
    webserver.content_send("function toggleZoneModes(zi){")
    webserver.content_send("var tapChk=document.getElementById('zone_'+zi+'_tap_enabled');")
    webserver.content_send("var holdChk=document.getElementById('zone_'+zi+'_hold_enabled');")
    webserver.content_send("var tapSec=document.getElementById('zone_'+zi+'_tap_section');")
    webserver.content_send("var holdSec=document.getElementById('zone_'+zi+'_hold_section');")
    webserver.content_send("if(tapSec)tapSec.style.display=tapChk&&tapChk.checked?'block':'none';")
    webserver.content_send("if(holdSec)holdSec.style.display=holdChk&&holdChk.checked?'block':'none';")
    webserver.content_send("}")

    # removeTap: hide and disable all inputs so excluded from POST
    webserver.content_send("function removeTap(zi,ti){")
    webserver.content_send("var el=document.getElementById('zone_'+zi+'_tap_'+ti);")
    webserver.content_send("if(el){el.style.display='none';")
    webserver.content_send("var prev=el.previousElementSibling;")
    webserver.content_send("if(prev&&prev.tagName==='BR')prev.style.display='none';")
    webserver.content_send("var inputs=el.querySelectorAll('input,select');")
    webserver.content_send("for(var i=0;i<inputs.length;i++){")
    webserver.content_send("if(inputs[i].type==='checkbox'){inputs[i].checked=false;inputs[i].disabled=true;}")
    webserver.content_send("else{inputs[i].disabled=true;}")
    webserver.content_send("}}")
    webserver.content_send("}")

    # removeHold: same as removeTap, for a hold fieldset
    webserver.content_send("function removeHold(zi,hi){")
    webserver.content_send("var el=document.getElementById('zone_'+zi+'_hold_'+hi);")
    webserver.content_send("if(el){el.style.display='none';")
    webserver.content_send("var prev=el.previousElementSibling;")
    webserver.content_send("if(prev&&prev.tagName==='BR')prev.style.display='none';")
    webserver.content_send("var inputs=el.querySelectorAll('input,select');")
    webserver.content_send("for(var i=0;i<inputs.length;i++){")
    webserver.content_send("if(inputs[i].type==='checkbox'){inputs[i].checked=false;inputs[i].disabled=true;}")
    webserver.content_send("else{inputs[i].disabled=true;}")
    webserver.content_send("}}")
    webserver.content_send("}")

    # removeZone: hide and disable entire zone
    webserver.content_send("function removeZone(zi){")
    webserver.content_send("var el=document.getElementById('zone_'+zi);")
    webserver.content_send("if(el){el.style.display='none';")
    webserver.content_send("var inputs=el.querySelectorAll('input,select');")
    webserver.content_send("for(var i=0;i<inputs.length;i++){")
    webserver.content_send("if(inputs[i].type==='checkbox'){inputs[i].checked=false;inputs[i].disabled=true;}")
    webserver.content_send("else{inputs[i].disabled=true;}")
    webserver.content_send("}}")
    webserver.content_send("}")

    # addTap: inject new tap fieldset into the zone's tap_section div
    # Uses addBtn.parentElement.insertBefore so insertion lands inside tap_section, not zone fieldset
    webserver.content_send("function addTap(zi){")
    webserver.content_send("var tc=tapCounts[zi]||0;")
    webserver.content_send("var zoneEl=document.getElementById('zone_'+zi);")
    webserver.content_send("var addBtn=zoneEl.querySelector('button[data-zone=\"'+zi+'\"]').parentElement;")
    webserver.content_send("var fs=document.createElement('fieldset');")
    webserver.content_send("fs.id='zone_'+zi+'_tap_'+tc;")
    webserver.content_send("var html='<legend><b>&nbsp;Tap '+(tc+1)+'&nbsp;</b></legend>';")
    webserver.content_send("html+='<p><b>LEDs:</b><br><input type=\"text\" name=\"zone_'+zi+'_tap_'+tc+'_leds\" placeholder=\"1,2,3\"></p>';")
    webserver.content_send("var pid='z'+zi+'t'+tc;")
    webserver.content_send("html+='<p><b>Color:</b><br>';")
    webserver.content_send("html+='<input type=\"color\" id=\"'+pid+'_cpicker\" value=\"#080800\" style=\"width:60px;height:30px;vertical-align:middle;\" oninput=\"document.getElementById(\\''+pid+'_ctext\\').value=this.value\"> ';")
    webserver.content_send("html+='<input type=\"text\" id=\"'+pid+'_ctext\" name=\"zone_'+zi+'_tap_'+tc+'_color\" value=\"#080800\" style=\"width:100px;\" placeholder=\"#rrggbb\" oninput=\"document.getElementById(\\''+pid+'_cpicker\\').value=this.value\"></p>';")
    webserver.content_send("html+='<p><b>On:</b><br>';")
    webserver.content_send("for(var r=1;r<=relayCount;r++){html+='<label><input type=\"checkbox\" name=\"zone_'+zi+'_tap_'+tc+'_on\" value=\"'+r+'\">'+r+'</label> ';}")
    webserver.content_send("html+='</p><p><b>Off:</b><br>';")
    webserver.content_send("for(var r=1;r<=relayCount;r++){html+='<label><input type=\"checkbox\" name=\"zone_'+zi+'_tap_'+tc+'_off\" value=\"'+r+'\">'+r+'</label> ';}")
    webserver.content_send("html+='</p><p><b>Toggle:</b><br>';")
    webserver.content_send("for(var r=1;r<=relayCount;r++){html+='<label><input type=\"checkbox\" name=\"zone_'+zi+'_tap_'+tc+'_toggle\" value=\"'+r+'\">'+r+'</label> ';}")
    webserver.content_send("html+='</p>';")
    webserver.content_send("html+='<p><button type=\"button\" onclick=\"removeTap('+zi+','+tc+');\" class=\"bred\">Remove Tap</button></p>';")
    webserver.content_send("fs.innerHTML=html;")
    webserver.content_send("if(tc>0){var br=document.createElement('br');addBtn.parentElement.insertBefore(br,addBtn);}")
    webserver.content_send("addBtn.parentElement.insertBefore(fs,addBtn);")
    webserver.content_send("tapCounts[zi]=tc+1;")
    webserver.content_send("}")

    # addHold: inject new hold fieldset into the zone's hold_section div, same as addTap
    webserver.content_send("function addHold(zi){")
    webserver.content_send("var hc=holdCounts[zi]||0;")
    webserver.content_send("var zoneEl=document.getElementById('zone_'+zi);")
    webserver.content_send("var addBtn=zoneEl.querySelector('button[data-hold-zone=\"'+zi+'\"]').parentElement;")
    webserver.content_send("var fs=document.createElement('fieldset');")
    webserver.content_send("fs.id='zone_'+zi+'_hold_'+hc;")
    webserver.content_send("var p='zone_'+zi+'_hold_'+hc;")
    webserver.content_send("var html='<legend><b>&nbsp;Hold '+(hc+1)+'&nbsp;</b></legend>';")
    webserver.content_send("html+='<p><b>Name:</b><br><input type=\"text\" name=\"'+p+'_name\" placeholder=\"optional, e.g. long\"></p>';")
    webserver.content_send("html+='<p><b>Minimum Duration:</b><br><input type=\"number\" name=\"'+p+'_min_ms\" value=\"1000\" min=\"100\" max=\"5000\" style=\"width:120px;\"> ms</p>';")
    webserver.content_send("var acts=[['on','On'],['off','Off'],['toggle','Toggle']];")
    webserver.content_send("for(var a=0;a<acts.length;a++){")
    webserver.content_send("html+='<p><b>'+acts[a][1]+':</b><br>';")
    webserver.content_send("for(var r=1;r<=relayCount;r++){html+='<label><input type=\"checkbox\" name=\"'+p+'_'+acts[a][0]+'\" value=\"'+r+'\">'+r+'</label> ';}")
    webserver.content_send("html+='</p>';")
    webserver.content_send("}")
    webserver.content_send("html+='<p><button type=\"button\" onclick=\"removeHold('+zi+','+hc+');\" class=\"bred\">Remove Hold</button></p>';")
    webserver.content_send("fs.innerHTML=html;")
    webserver.content_send("if(hc>0){var br=document.createElement('br');addBtn.parentElement.insertBefore(br,addBtn);}")
    webserver.content_send("addBtn.parentElement.insertBefore(fs,addBtn);")
    webserver.content_send("holdCounts[zi]=hc+1;")
    webserver.content_send("}")

    # addZone: inject new blank zone fieldset with both mode sections hidden
    webserver.content_send("function addZone(){")
    webserver.content_send("var form=document.querySelector('form[action=\"txuzones_save\"]');")
    webserver.content_send("var addZoneBtn=form.querySelector('button[onclick*=\"addZone\"]').parentElement;")
    webserver.content_send("var zi=zoneCount;")
    webserver.content_send("tapCounts[zi]=0;")
    webserver.content_send("holdCounts[zi]=0;")
    webserver.content_send("var fs=document.createElement('fieldset');")
    webserver.content_send("fs.id='zone_'+zi;")
    webserver.content_send("var html='<legend><b>&nbsp;Zone '+(zi+1)+'&nbsp;</b></legend>';")
    webserver.content_send("html+='<p><b>Name:</b><br><input type=\"text\" name=\"zone_'+zi+'_name\" placeholder=\"e.g. left\"></p>';")
    webserver.content_send("html+='<p><b>Channels:</b><br><input type=\"text\" name=\"zone_'+zi+'_channels\" placeholder=\"1,2,3\"></p>';")
    webserver.content_send("html+='<p><b>Mode:</b><br>';")
    webserver.content_send("html+='<label><input type=\"checkbox\" id=\"zone_'+zi+'_tap_enabled\" name=\"zone_'+zi+'_tap_enabled\" value=\"1\" onchange=\"toggleZoneModes('+zi+');\"> Tap</label>&nbsp;&nbsp;';")
    webserver.content_send("html+='<label><input type=\"checkbox\" id=\"zone_'+zi+'_hold_enabled\" name=\"zone_'+zi+'_hold_enabled\" value=\"1\" onchange=\"toggleZoneModes('+zi+');\"> Hold</label></p>';")
    webserver.content_send("html+='<div id=\"zone_'+zi+'_tap_section\" style=\"display:none\">';")
    webserver.content_send("html+='<p><button type=\"button\" data-zone=\"'+zi+'\" onclick=\"addTap('+zi+');\">+ Add Tap</button></p>';")
    webserver.content_send("html+='</div>';")
    webserver.content_send("html+='<div id=\"zone_'+zi+'_hold_section\" style=\"display:none\">';")
    webserver.content_send("html+='<p><button type=\"button\" data-hold-zone=\"'+zi+'\" onclick=\"addHold('+zi+');\">+ Add Hold</button></p>';")
    webserver.content_send("html+='</div>';")
    webserver.content_send("html+='<p><button type=\"button\" onclick=\"removeZone('+zi+');\" class=\"bred\">Remove Zone</button></p>';")
    webserver.content_send("fs.innerHTML=html;")
    webserver.content_send("var br=document.createElement('br');")
    webserver.content_send("form.insertBefore(br,addZoneBtn);")
    webserver.content_send("form.insertBefore(fs,addZoneBtn);")
    webserver.content_send("zoneCount++;")
    webserver.content_send("}")

    webserver.content_send("</script>")

    # Navigation
    webserver.content_send(helpers.render_navigation("txuzones"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end

  def handle_save()
    try
      # --- General settings ---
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

      # --- Zones ---
      var arg_count = webserver.arg_size()
      var max_zone_idx = -1

      for i:0..arg_count-1
        var arg_name = webserver.arg_name(i)
        if string.find(arg_name, "zone_") == 0
          var rest = arg_name[5..]
          var underscore = string.find(rest, "_")
          if underscore > 0
            var zi = int(rest[0..underscore-1])
            if zi > max_zone_idx
              max_zone_idx = zi
            end
          end
        end
      end

      var new_zones = []

      if max_zone_idx >= 0
        for zi:0..max_zone_idx
          # Name missing/disabled means zone was removed
          var zone_name_arg = webserver.arg(f"zone_{zi}_name")
          if zone_name_arg == nil
            continue
          end

          var zone_name = (zone_name_arg != "") ? zone_name_arg : f"zone{zi}"
          var channels_str = webserver.arg(f"zone_{zi}_channels")
          var zone_channels = (channels_str && channels_str != "") ? helpers.parse_int_list(channels_str) : []

          # Mode — checkbox presence = enabled, absence = disabled
          var tap_enabled = webserver.has_arg(f"zone_{zi}_tap_enabled")
          var hold_enabled = webserver.has_arg(f"zone_{zi}_hold_enabled")

          # --- Tap configs ---
          var max_tap_idx = -1
          for i:0..arg_count-1
            var arg_name = webserver.arg_name(i)
            var prefix = f"zone_{zi}_tap_"
            if string.find(arg_name, prefix) == 0
              var rest = arg_name[size(prefix)..]
              var us = string.find(rest, "_")
              if us > 0
                var ti = int(rest[0..us-1])
                if ti > max_tap_idx
                  max_tap_idx = ti
                end
              end
            end
          end

          var zone_taps = []
          if max_tap_idx >= 0
            for ti:0..max_tap_idx
              # leds field missing/disabled means tap was removed
              var leds_arg = webserver.arg(f"zone_{zi}_tap_{ti}_leds")
              if leds_arg == nil
                continue
              end
              var color = webserver.arg(f"zone_{zi}_tap_{ti}_color")
              zone_taps.push({
                'leds': (leds_arg != "") ? helpers.parse_int_list(leds_arg) : [],
                'color': (color && color != "") ? color : '#080800',
                'on': helpers.get_checkbox_values(f"zone_{zi}_tap_{ti}_on", arg_count),
                'off': helpers.get_checkbox_values(f"zone_{zi}_tap_{ti}_off", arg_count),
                'toggle': helpers.get_checkbox_values(f"zone_{zi}_tap_{ti}_toggle", arg_count)
              })
            end
          end

          # --- Hold configs (only read if hold is enabled) ---
          var zone_holds = []
          if hold_enabled
            var max_hold_idx = -1
            for i:0..arg_count-1
              var arg_name = webserver.arg_name(i)
              var prefix = f"zone_{zi}_hold_"
              if string.find(arg_name, prefix) == 0
                var rest = arg_name[size(prefix)..]
                var us = string.find(rest, "_")
                if us > 0
                  var hi = int(rest[0..us-1])
                  if hi > max_hold_idx
                    max_hold_idx = hi
                  end
                end
              end
            end

            if max_hold_idx >= 0
              for hi:0..max_hold_idx
                # min_ms field missing/disabled means hold was removed
                var min_arg = webserver.arg(f"zone_{zi}_hold_{hi}_min_ms")
                if min_arg == nil
                  continue
                end
                var min_ms = (min_arg != "") ? int(min_arg) : 1000
                if min_ms < 100
                  min_ms = 100
                elif min_ms > 5000
                  min_ms = 5000
                end
                var hold_name = webserver.arg(f"zone_{zi}_hold_{hi}_name")
                zone_holds.push({
                  'name': (hold_name != nil) ? hold_name : '',
                  'min_ms': min_ms,
                  'on': helpers.get_checkbox_values(f"zone_{zi}_hold_{hi}_on", arg_count),
                  'off': helpers.get_checkbox_values(f"zone_{zi}_hold_{hi}_off", arg_count),
                  'toggle': helpers.get_checkbox_values(f"zone_{zi}_hold_{hi}_toggle", arg_count)
                })
              end
            end
          end

          new_zones.push({
            'name': zone_name,
            'channels': zone_channels,
            'tap_enabled': tap_enabled,
            'hold_enabled': hold_enabled,
            'taps': zone_taps,
            'holds': zone_holds
          })
        end
      end

      self.config.zones = new_zones

      if self.config.save()
        self.config.reload()
        webserver.redirect("/txuzones?saved=1")
        webserver.content_stop()
      else
        webserver.content_start("Save Error")
        webserver.content_send_style()
        webserver.content_send("<p><b>Failed to save!</b></p>")
        webserver.content_send("<p><form action='/txuzones' method='get'><button>Back</button></form></p>")
        webserver.content_stop()
      end

    except .. as e, m
      webserver.content_start("Error")
      webserver.content_send_style()
      webserver.content_send(f"<p><b>Error:</b> {e} - {m}</p>")
      webserver.content_send("<p><form action='/txuzones' method='get'><button>Back</button></form></p>")
      webserver.content_stop()
    end
  end
end

return GUIZones
