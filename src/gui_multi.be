# TX Ultimate Multi-Touch Configuration
# Multi-touch taps work like a touch zone: tap 1 is a single multi-touch, tap 2 a double, and so on.

import webserver
import string
import helpers

class GUIMulti
  var config
  var txu

  def init(config, txu)
    self.config = config
    self.txu = txu
  end

  def handle_page()
    self.config.reload()

    var relay_count = tasmota.get_power().size()
    if relay_count == 0
      relay_count = 8  # Default
    end

    webserver.content_start("Multi-Touch")
    webserver.content_send_style()

    # Show success message if redirected after save
    if webserver.has_arg("saved")
      webserver.content_send("<div style='background:#47c266;color:#fff;padding:10px;margin:10px 0;border-radius:5px;'><b>✓ Saved successfully!</b></div>")
    end

    # Page title (Tasmota style)
    webserver.content_send("<div style='padding:0px 5px;text-align:center;'><h3><hr>TXU - Multi-Touch<hr></h3></div>")

    webserver.content_send("<form method='post' action='/txu?p=multi_save'>")

    var combined = self.config.multi_event_mode == 'combined'
    webserver.content_send("<fieldset><legend><b>&nbsp;Settings&nbsp;</b></legend>")
    webserver.content_send("<p><b>Event Mode:</b><br><select name='multi_event_mode'>")
    webserver.content_send("<option value='separate'" + (combined ? "" : " selected") + ">Separate (MULTI_1, MULTI_2, ...)</option>")
    webserver.content_send("<option value='combined'" + (combined ? " selected" : "") + ">Combined (MULTI, count attribute)</option>")
    webserver.content_send("</select></p>")
    webserver.content_send("</fieldset>")

    var multi_taps = self.config.multi_taps
    for ti:0..size(multi_taps)-1
      var tap = multi_taps[ti]
      var tap_leds = helpers.join_list(tap.find('leds', []))
      var tap_color = tap.find('color', '#080800')

      webserver.content_send(f"<br><fieldset id='multi_tap_{ti}'>")
      webserver.content_send(f"<legend><b>&nbsp;Tap {ti+1}&nbsp;</b></legend>")
      webserver.content_send(f"<p><b>LEDs:</b><br><input type='text' name='multi_tap_{ti}_leds' value='{tap_leds}' placeholder='1,2,3'></p>")
      webserver.content_send("<p><b>Color:</b><br>")
      webserver.content_send(f"<input type='color' id='mt{ti}_cpicker' value='{tap_color}' style='width:60px;height:30px;vertical-align:middle;' oninput=\"document.getElementById('mt{ti}_ctext').value=this.value\"> ")
      webserver.content_send(f"<input type='text' id='mt{ti}_ctext' name='multi_tap_{ti}_color' value='{tap_color}' style='width:100px;' placeholder='#rrggbb' oninput=\"document.getElementById('mt{ti}_cpicker').value=this.value\"></p>")
      var tap_imm = tap.find('immediate', false) ? " checked" : ""
      webserver.content_send(f"<p><label title='Fires as soon as this tap is made. The sequence continues until the tap window ends.'><input type='checkbox' name='multi_tap_{ti}_immediate' value='1'{tap_imm}> Fire Immediately</label></p>")

      for action : [['on', 'On'], ['off', 'Off'], ['toggle', 'Toggle']]
        var selected = tap.find(action[0], [])
        webserver.content_send(f"<p><b>{action[1]}:</b><br>")
        for r:1..relay_count
          var chk = helpers.contains(selected, r) ? " checked" : ""
          webserver.content_send(f"<label><input type='checkbox' name='multi_tap_{ti}_{action[0]}' value='{r}'{chk}>{r}</label> ")
        end
        webserver.content_send("</p>")
      end

      webserver.content_send(f"<p><button type='button' onclick='removeMultiTap({ti});' class='bred'>Remove Tap</button></p>")
      webserver.content_send("</fieldset>")
    end

    webserver.content_send("<p><button type='button' id='add_multi_tap' onclick='addMultiTap();'>+ Add Tap</button></p>")
    webserver.content_send("<p><button type='submit' class='bgrn'>Save</button></p>")
    webserver.content_send("</form>")

    # JavaScript: add and remove taps, same as the zone taps on the Touch Zones page
    webserver.content_send("<script>")
    webserver.content_send("var relayCount=" + str(relay_count) + ";")
    webserver.content_send("var multiTapCount=" + str(size(multi_taps)) + ";")

    # removeMultiTap: hide and disable all inputs so excluded from POST
    webserver.content_send("function removeMultiTap(ti){")
    webserver.content_send("var el=document.getElementById('multi_tap_'+ti);")
    webserver.content_send("if(el){el.style.display='none';")
    webserver.content_send("var prev=el.previousElementSibling;")
    webserver.content_send("if(prev&&prev.tagName==='BR')prev.style.display='none';")
    webserver.content_send("var inputs=el.querySelectorAll('input,select');")
    webserver.content_send("for(var i=0;i<inputs.length;i++){")
    webserver.content_send("if(inputs[i].type==='checkbox'){inputs[i].checked=false;inputs[i].disabled=true;}")
    webserver.content_send("else{inputs[i].disabled=true;}")
    webserver.content_send("}}")
    webserver.content_send("}")

    # addMultiTap: inject a new tap fieldset before the + Add Tap button
    webserver.content_send("function addMultiTap(){")
    webserver.content_send("var tc=multiTapCount;")
    webserver.content_send("var addBtn=document.getElementById('add_multi_tap').parentElement;")
    webserver.content_send("var fs=document.createElement('fieldset');")
    webserver.content_send("fs.id='multi_tap_'+tc;")
    webserver.content_send("var p='multi_tap_'+tc;")
    webserver.content_send("var pid='mt'+tc;")
    webserver.content_send("var html='<legend><b>&nbsp;Tap '+(tc+1)+'&nbsp;</b></legend>';")
    webserver.content_send("html+='<p><b>LEDs:</b><br><input type=\"text\" name=\"'+p+'_leds\" placeholder=\"1,2,3\"></p>';")
    webserver.content_send("html+='<p><b>Color:</b><br>';")
    webserver.content_send("html+='<input type=\"color\" id=\"'+pid+'_cpicker\" value=\"#080800\" style=\"width:60px;height:30px;vertical-align:middle;\" oninput=\"document.getElementById(\\''+pid+'_ctext\\').value=this.value\"> ';")
    webserver.content_send("html+='<input type=\"text\" id=\"'+pid+'_ctext\" name=\"'+p+'_color\" value=\"#080800\" style=\"width:100px;\" placeholder=\"#rrggbb\" oninput=\"document.getElementById(\\''+pid+'_cpicker\\').value=this.value\"></p>';")
    webserver.content_send("html+='<p><label title=\"Fires as soon as this tap is made. The sequence continues until the tap window ends.\"><input type=\"checkbox\" name=\"'+p+'_immediate\" value=\"1\"> Fire Immediately</label></p>';")
    webserver.content_send("var acts=[['on','On'],['off','Off'],['toggle','Toggle']];")
    webserver.content_send("for(var a=0;a<acts.length;a++){")
    webserver.content_send("html+='<p><b>'+acts[a][1]+':</b><br>';")
    webserver.content_send("for(var r=1;r<=relayCount;r++){html+='<label><input type=\"checkbox\" name=\"'+p+'_'+acts[a][0]+'\" value=\"'+r+'\">'+r+'</label> ';}")
    webserver.content_send("html+='</p>';")
    webserver.content_send("}")
    webserver.content_send("html+='<p><button type=\"button\" onclick=\"removeMultiTap('+tc+');\" class=\"bred\">Remove Tap</button></p>';")
    webserver.content_send("fs.innerHTML=html;")
    webserver.content_send("var br=document.createElement('br');addBtn.parentElement.insertBefore(br,addBtn);")
    webserver.content_send("addBtn.parentElement.insertBefore(fs,addBtn);")
    webserver.content_send("multiTapCount=tc+1;")
    webserver.content_send("}")
    webserver.content_send("</script>")

    # Navigation menu
    webserver.content_send(helpers.render_navigation("multi"))
    webserver.content_button(webserver.BUTTON_MAIN)
    webserver.content_stop()
  end

  def handle_save()
    try
      var arg_count = webserver.arg_size()

      var max_tap_idx = -1
      for i:0..arg_count-1
        var arg_name = webserver.arg_name(i)
        if string.find(arg_name, "multi_tap_") == 0
          var rest = arg_name[size("multi_tap_")..]
          var us = string.find(rest, "_")
          if us > 0
            var ti = int(rest[0..us-1])
            if ti > max_tap_idx
              max_tap_idx = ti
            end
          end
        end
      end

      var multi_taps = []
      for ti:0..max_tap_idx
        # leds field missing/disabled means tap was removed
        var leds_arg = webserver.arg(f"multi_tap_{ti}_leds")
        if leds_arg == nil
          continue
        end
        var color = webserver.arg(f"multi_tap_{ti}_color")
        multi_taps.push({
          'leds': (leds_arg != "") ? helpers.parse_int_list(leds_arg) : [],
          'color': (color && color != "") ? color : '#080800',
          'immediate': webserver.has_arg(f"multi_tap_{ti}_immediate"),
          'on': helpers.get_checkbox_values(f"multi_tap_{ti}_on", arg_count),
          'off': helpers.get_checkbox_values(f"multi_tap_{ti}_off", arg_count),
          'toggle': helpers.get_checkbox_values(f"multi_tap_{ti}_toggle", arg_count)
        })
      end
      self.config.multi_taps = multi_taps
      self.config.multi_event_mode = (webserver.arg("multi_event_mode") == 'combined') ? 'combined' : 'separate'

      if self.config.save()
        self.config.reload()
        self.txu._rebuild_tap_layer()
        self.txu._publish_discovery()
        webserver.redirect("/txu?p=multi&saved=1")
        webserver.content_stop()
      else
        webserver.content_start("Save Error")
        webserver.content_send_style()
        webserver.content_send("<p><b>Failed to save!</b></p>")
        webserver.content_send("<p><form action='/txu' method='get'><input type='hidden' name='p' value='multi'><button>Back</button></form></p>")
        webserver.content_stop()
      end

    except .. as e, m
      webserver.content_start("Error")
      webserver.content_send_style()
      webserver.content_send(f"<p><b>Error:</b> {e} - {m}</p>")
      webserver.content_send("<p><form action='/txu' method='get'><input type='hidden' name='p' value='multi'><button>Back</button></form></p>")
      webserver.content_stop()
    end
  end
end

return GUIMulti
