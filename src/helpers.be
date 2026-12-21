# Helper utilities for common operations

import string

var helpers = module("helpers")

# Find first item in list where item[property] == value
# Returns the item or nil if not found
helpers.find_by = def (items, property, value)
  for item : items
    if item[property] == value
      return item
    end
  end
  return nil
end

# Check if value exists in list
# Returns true/false
helpers.contains = def (items, value)
  for item : items
    if item == value
      return true
    end
  end
  return false
end

# Extract a property from each item in a list
# Returns array of property values
# Example: pluck([{name:'a'}, {name:'b'}], 'name') -> ['a', 'b']
helpers.pluck = def (items, property)
  var result = []
  for item : items
    result.push(item[property])
  end
  return result
end

# Returns a copy of items sorted by a property, ascending; equal values keep their order
# Example: sort_by([{min:3}, {min:1}], 'min', 0) -> [{min:1}, {min:3}]
helpers.sort_by = def (items, property, default)
  var result = []
  for item : items
    var value = item.find(property, default)
    var i = 0
    while i < size(result) && result[i].find(property, default) <= value
      i += 1
    end
    result.insert(i, item)
  end
  return result
end

# Flatten array of arrays and return unique values
# Example: flatten_unique([[1,2], [2,3]]) -> [1,2,3]
helpers.flatten_unique = def (arrays)
  var result = []
  for arr : arrays
    for value : arr
      if !helpers.contains(result, value)
        result.push(value)
      end
    end
  end
  return result
end

# Parse comma-separated string to array of integers
# Example: "1,2,3" -> [1, 2, 3]
helpers.parse_int_list = def (str_val)
  if !str_val || str_val == ""
    return []
  end

  var result = []
  var parts = string.split(str_val, ',')

  for part : parts
    if part != ""
      try
        result.push(int(part))
      except ..
        # Skip invalid values
      end
    end
  end

  return result
end

# Convert array to comma-separated string
# Example: [1, 2, 3] -> "1,2,3"
# Handles both arrays and integers (for backwards compatibility)
helpers.join_list = def (arr)
  # Handle integer (old format)
  if type(arr) == 'int'
    return str(arr)
  end

  if !arr || size(arr) == 0
    return ""
  end
  
  var result = ""
  for i:0..size(arr)-1
    if i > 0
      result += ","
    end
    result += str(arr[i])
  end
  return result
end

# Sanitize a string for use in MQTT topic segments — replace spaces with underscores
helpers.sanitize_topic = def (name)
  var parts = string.split(name, ' ')
  if size(parts) == 1
    return name
  end
  var result = parts[0]
  for i:1..size(parts)-1
    result += '_' + parts[i]
  end
  return result
end

# Get all values for a checkbox parameter from webserver args
# Returns unique list of integer values
helpers.get_checkbox_values = def (param_name, arg_count)
  import webserver
  var result = []

  for i:0..arg_count-1
    if webserver.arg_name(i) == param_name
      var val = int(webserver.arg(i))
      if !helpers.contains(result, val)
        result.push(val)
      end
    end
  end

  return result
end

# Render navigation menu with current page disabled
# current_page: the page's p value for /txu (e.g., "main", "basic", etc.)
# Returns HTML string for navigation section
helpers.render_navigation = def (current_page)
  var html = ""
  
  # Visual separation before navigation (per Tasmota standards)
  html += "<div></div><p></p>"
  
  # Define all navigation items: [page, label]
  var nav_items = [
    ['main', 'TX Ultimate'],
    ['basic', 'Basic Settings'],
    ['zones', 'Touch Zones'],
    ['multi', 'Multi-Touch'],
    ['swipes', 'Swipes'],
    ['blueprints', 'HA Dimmer Blueprints'],
    ['animations', 'Animations'],
    ['segments', 'LED Segments']
  ]
  
  # Render each navigation button. A GET form drops the query of its action, so p is a hidden field.
  for item : nav_items
    var action = item[0]
    var label = item[1]
    
    html += "<p></p><form id='txu" + action + "' style='display:block;' action='/txu' method='get'><input type='hidden' name='p' value='" + action + "'>"
    
    # Disable button if it's the current page with visible styling
    if action == current_page
      html += "<button disabled style='opacity:0.5;cursor:default;'>" + label + "</button>"
    else
      html += "<button>" + label + "</button>"
    end
    
    html += "</form>"
  end
  
  return html
end

# Convert hex color string to RGB dict (0-255)
helpers.hex_to_rgb = def (hex)
  if hex[0] == '#'
    hex = hex[1..]
  end
  return {
    'r': int("0x" + hex[0..1]),
    'g': int("0x" + hex[2..3]),
    'b': int("0x" + hex[4..5])
  }
end

# Convert byte (0-255) to 2-digit uppercase hex string
helpers.byte_to_hex = def (val)
  var hex_chars = "0123456789ABCDEF"
  return hex_chars[(val >> 4) & 0x0F..(val >> 4) & 0x0F] + hex_chars[val & 0x0F..val & 0x0F]
end

# Convert RGB (0-255) to hex color string
helpers.rgb_to_hex = def (r, g, b)
  return f"#{helpers.byte_to_hex(r)}{helpers.byte_to_hex(g)}{helpers.byte_to_hex(b)}"
end

# Convert RGB (0-255) to HSV (h: 0-360, s: 0-100, v: 0-100)
helpers.rgb_to_hsv = def (r, g, b)
  var rf = real(r) / 255.0
  var gf = real(g) / 255.0
  var bf = real(b) / 255.0

  var max_val = rf
  if gf > max_val  max_val = gf  end
  if bf > max_val  max_val = bf  end
  var min_val = rf
  if gf < min_val  min_val = gf  end
  if bf < min_val  min_val = bf  end

  var delta = max_val - min_val
  var v = int(max_val * 100.0)
  var s = (max_val > 0.0) ? int((delta / max_val) * 100.0) : 0

  var h = 0
  if delta > 0.0
    if max_val == rf
      h = (gf - bf) / delta
      if gf < bf  h += 6.0  end
    elif max_val == gf
      h = (bf - rf) / delta + 2.0
    else
      h = (rf - gf) / delta + 4.0
    end
    h = int((h / 6.0) * 360.0)
  end

  return {'h': h, 's': s, 'v': v}
end

# Convert HSV (h: 0-360, s: 0-100, v: 0-100) to RGB (0-255)
helpers.hsv_to_rgb = def (h, s, v)
  var hf = real(h) / 360.0
  var sf = real(s) / 100.0
  var vf = real(v) / 100.0

  var i = int(hf * 6.0)
  var f = (hf * 6.0) - real(i)
  var p = vf * (1.0 - sf)
  var q = vf * (1.0 - f * sf)
  var t = vf * (1.0 - (1.0 - f) * sf)

  var r = 0.0  var g = 0.0  var b = 0.0
  var sector = i % 6
  if sector == 0       r=vf  g=t   b=p
  elif sector == 1     r=q   g=vf  b=p
  elif sector == 2     r=p   g=vf  b=t
  elif sector == 3     r=p   g=q   b=vf
  elif sector == 4     r=t   g=p   b=vf
  elif sector == 5     r=vf  g=p   b=q
  end

  return {'r': int(r * 255.0), 'g': int(g * 255.0), 'b': int(b * 255.0)}
end

# Convert HSV directly to hex color string
helpers.hsv_to_hex = def (h, s, v)
  var rgb = helpers.hsv_to_rgb(h, s, v)
  return helpers.rgb_to_hex(rgb['r'], rgb['g'], rgb['b'])
end

return helpers
