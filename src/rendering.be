# Multi-layer LED manager with animation support
# Handles compositing, batched hardware updates, and frame diffing

class Renderer
  var led_count
  var layers
  var next_layer_id
  var last_rendered
  var dirty
  var last_render_time

  var active_animations
  var animation_fast_loop_handle

  var led_strip
  var led_buffer
  var pixel_size

  static force_refresh_interval = 300000

  def init(led_count)
    self.led_count = led_count
    self.layers = []
    self.next_layer_id = 1
    self.last_rendered = []
    self.dirty = true
    self.last_render_time = 0

    self.active_animations = {}
    self.animation_fast_loop_handle = nil

    self.led_strip = Leds(led_count, gpio.pin(gpio.WS2812, 0))
    self.led_buffer = self.led_strip.pixels_buffer()
    self.pixel_size = self.led_strip.pixel_size()

    for i:0..self.led_count-1
      self.last_rendered += ['']
    end
  end

  def create_layer(name, priority, led_mask)
    var layer_id = self.next_layer_id
    self.next_layer_id += 1

    var leds = []
    for i:0..self.led_count-1
      leds += ['']
    end

    var layer = {
      'id': layer_id,
      'name': name,
      'priority': priority,
      'leds': leds,
      'mask': led_mask
    }

    self.layers.push(layer)
    self._sort_layers()

    return layer_id
  end

  def set_layer(layer_id, leds, color)
    var layer = self._find_layer(layer_id)
    if !layer
      return
    end

    for i:0..size(leds)-1
      var led = leds[i]
      var led_color = color
      if led < 0  # -n turns LED n off in this layer
        led = -led
        led_color = ''
      end
      var led_idx = led - 1
      if led_idx >= 0 && led_idx < self.led_count
        if layer['mask'] != nil
          if self._led_in_mask(led, layer['mask'])
            layer['leds'][led_idx] = led_color
          end
        else
          layer['leds'][led_idx] = led_color
        end
      end
    end

    self.dirty = true
  end

  def clear_layer(layer_id, color)
    if !color
      color = ''
    end

    var layer = self._find_layer(layer_id)
    if !layer
      return
    end

    var target_leds = layer['mask']
    if !target_leds
      # No mask - clear all LEDs in layer
      for i:0..self.led_count-1
        layer['leds'][i] = color
      end
    else
      # Has mask - clear only masked LEDs
      for i:0..size(target_leds)-1
        var led_idx = target_leds[i] - 1
        if led_idx >= 0 && led_idx < self.led_count
          layer['leds'][led_idx] = color
        end
      end
    end

    self.dirty = true
  end

  def remove_layer(layer_id)
    for i:0..size(self.layers)-1
      if self.layers[i]['id'] == layer_id
        self.layers.remove(i)
        self.dirty = true
        return
      end
    end
  end

  def set_layer_priority(layer_id, priority)
    var layer = self._find_layer(layer_id)
    if !layer
      return
    end

    layer['priority'] = priority
    self._sort_layers()
    self.dirty = true
  end

  def render()
    if size(self.active_animations) > 0
      self._animation_loop()
    end

    var now = tasmota.millis()
    var needs_refresh = (now - self.last_render_time) >= self.force_refresh_interval

    if !self.dirty && !needs_refresh
      return false
    end

    var flattened = self._flatten()

    if !needs_refresh
      var changed = false
      for i:0..self.led_count-1
        if flattened[i] != self.last_rendered[i]
          changed = true
          break
        end
      end

      if !changed
        self.dirty = false
        return false
      end
    end

    self._send_frame_to_hardware(flattened)

    self.last_rendered = flattened
    self.dirty = false
    self.last_render_time = now

    return true
  end

  def force_render()
    self.dirty = true
    return self.render()
  end

  def animate_layer(layer_id, callback, duration_ms, use_fast_loop)
    if use_fast_loop == nil
      use_fast_loop = false
    end

    var layer = self._find_layer(layer_id)
    if !layer
      print(f"Animation error: layer {layer_id} not found")
      return
    end

    self.stop_layer_animation(layer_id)

    self.active_animations[layer_id] = {
      'callback': callback,
      'start_time': tasmota.millis(),
      'duration': duration_ms,
      'last_frame': nil,
      'use_fast_loop': use_fast_loop
    }

    if use_fast_loop && self.animation_fast_loop_handle == nil
      self.animation_fast_loop_handle = tasmota.add_fast_loop(/-> self.render())
    end
  end

  def stop_layer_animation(layer_id)
    if self.active_animations.contains(layer_id)
      self.active_animations.remove(layer_id)

      self.clear_layer(layer_id, '')

      var needs_fast_loop = false
      for lid: self.active_animations.keys()
        if self.active_animations[lid]['use_fast_loop']
          needs_fast_loop = true
          break
        end
      end

      if !needs_fast_loop && self.animation_fast_loop_handle != nil
        tasmota.remove_fast_loop(self.animation_fast_loop_handle)
        self.animation_fast_loop_handle = nil
      end

      self.force_render()
    end
  end

  def _send_frame_to_hardware(colors)
    var buf = self.led_buffer
    var offset = 0

    for i:0..self.led_count-1
      var color = colors[i]

      if color != ''
        # Parse hex color: #RRGGBB
        var r = int("0x" + color[1..2])
        var g = int("0x" + color[3..4])
        var b = int("0x" + color[5..6])

        buf[offset] = r
        buf[offset+1] = g
        buf[offset+2] = b
      else
        buf[offset] = 0
        buf[offset+1] = 0
        buf[offset+2] = 0
      end

      offset += self.pixel_size
    end

    self.led_strip.dirty()
    self.led_strip.show()
  end

  def _animation_loop()
    if size(self.active_animations) == 0
      if self.animation_fast_loop_handle != nil
        tasmota.remove_fast_loop(self.animation_fast_loop_handle)
        self.animation_fast_loop_handle = nil
      end
      return
    end

    var now = tasmota.millis()
    var completed_animations = []

    for layer_id: self.active_animations.keys()
      var anim = self.active_animations[layer_id]
      var elapsed = now - anim['start_time']

      if elapsed >= anim['duration']
        completed_animations.push(layer_id)
        continue
      end

      var colors = anim['callback'](elapsed, self.led_count)

      if colors == nil
        completed_animations.push(layer_id)
        continue
      end

      if size(colors) != self.led_count
        print(f"Animation error on layer {layer_id}: expected {self.led_count} colors, got {size(colors)}")
        completed_animations.push(layer_id)
        continue
      end

      var frame_changed = false
      if anim['last_frame'] == nil
        frame_changed = true
      else
        for i:0..self.led_count-1
          if colors[i] != anim['last_frame'][i]
            frame_changed = true
            break
          end
        end
      end

      if frame_changed
        anim['last_frame'] = colors

        var layer = self._find_layer(layer_id)
        if layer
          for i:0..self.led_count-1
            layer['leds'][i] = colors[i]
          end
          self.dirty = true
        end
      end
    end

    for i:0..size(completed_animations)-1
      self.stop_layer_animation(completed_animations[i])
    end
  end

  def _find_layer(layer_id)
    for i:0..size(self.layers)-1
      if self.layers[i]['id'] == layer_id
        return self.layers[i]
      end
    end
    return nil
  end

  def _led_in_mask(led, mask)
    for i:0..size(mask)-1
      if mask[i] == led
        return true
      end
    end
    return false
  end

  def _flatten()
    var result = []
    var num_layers = size(self.layers)

    for led_idx:0..self.led_count-1
      var color = ''

      for i:0..num_layers-1
        var layer_leds = self.layers[i]['leds']
        var layer_color = layer_leds[led_idx]

        if layer_color != ''
          color = layer_color
          break
        end
      end

      result.push(color)
    end

    return result
  end

  def _sort_layers()
    var n = size(self.layers)
    for i:0..n-1
      for j:0..n-i-2
        if self.layers[j]['priority'] < self.layers[j+1]['priority']
          var temp = self.layers[j]
          self.layers[j] = self.layers[j+1]
          self.layers[j+1] = temp
        end
      end
    end
  end
end

return Renderer
