# Reusable LED animation library for TX Ultimate
# All animations return callback functions: def(elapsed_ms, led_count) -> color_array or nil

import math

var animations = module("animations")

# Colored segments fill the circle
# pixel_fill(['#080000', '#000800'], 1000, false)
animations.pixel_fill = def (colors, duration_ms, reverse)
  if reverse == nil
    reverse = false
  end

  var num_segments = size(colors)

  return def (elapsed, led_count)
    var progress = (elapsed * 1.0) / duration_ms

    if progress >= 1.0
      progress = 1.0
    end

    var result = []
    var segment_size = led_count / num_segments
    var fill_distance = int(progress * segment_size)

    for i:0..led_count-1
      var pos = reverse ? (led_count - 1 - i) : i
      var segment = int(pos / segment_size)
      if segment >= num_segments
        segment = num_segments - 1
      end

      var segment_pos = pos % segment_size

      if segment_pos < fill_distance
        result.push(colors[segment])
      else
        result.push('')
      end
    end

    if elapsed >= duration_ms
      return nil
    end

    return result
  end
end

# Spinning pixels with trails, or multi-color segments with gradients
# pixel_spin(['#000008', '#080000', '#080800', '#000800'], 2, 2000, 3.0, false)
animations.pixel_spin = def (colors, trail_length, duration_ms, cycles, reverse)
  if cycles == nil
    cycles = 1.0
  end
  if reverse == nil
    reverse = false
  end

  var color_array
  var is_multi_color = false

  if type(colors) == 'string'
    color_array = [colors]
  else
    color_array = colors
    is_multi_color = true
  end

  var num_colors = size(color_array)

  return def (elapsed, led_count)
    var progress = (elapsed * 1.0) / duration_ms

    if elapsed >= duration_ms
      return nil
    end

    var result = []
    var adj_progress = (progress * cycles) % 1.0

    if reverse
      adj_progress = 1.0 - adj_progress
    end

    if is_multi_color
      var segment_size = led_count / num_colors
      var offset = int(adj_progress * led_count)
      var fade_width = trail_length

      for i:0..led_count-1
        var pos = (i + offset) % led_count
        var segment_pos = pos % segment_size
        var segment = int(pos / segment_size)
        if segment >= num_colors
          segment = num_colors - 1
        end

        if fade_width > 0 && segment_pos >= (segment_size - fade_width)
          var fade_progress = (segment_pos - (segment_size - fade_width)) * 1.0 / fade_width
          var curr_color = color_array[segment]
          var next_segment = (segment + 1) % num_colors
          var next_color = color_array[next_segment]

          var r1 = int(curr_color[1..2], 16)
          var g1 = int(curr_color[3..4], 16)
          var b1 = int(curr_color[5..6], 16)

          var r2 = int(next_color[1..2], 16)
          var g2 = int(next_color[3..4], 16)
          var b2 = int(next_color[5..6], 16)

          var r = int(r1 + (r2 - r1) * fade_progress)
          var g = int(g1 + (g2 - g1) * fade_progress)
          var b = int(b1 + (b2 - b1) * fade_progress)

          result.push(f"#{r:02x}{g:02x}{b:02x}")
        else
          result.push(color_array[segment])
        end
      end
    else
      var spacing = led_count / num_colors

      for i:0..led_count-1
        result.push('')
      end

      for pixel:0..num_colors-1
        var base_pos = int((pixel * spacing + adj_progress * led_count) % led_count)

        for i:0..trail_length
          var pos = (base_pos - i + led_count) % led_count
          result[pos] = color_array[0]
        end
      end
    end

    return result
  end
end

# Smooth breathing fade in/out
# pulse('#FF0000', 0.1, 1.0, 2000, 1.0)
animations.pulse = def (color, min_brightness, max_brightness, duration_ms, cycles)
  if cycles < 0.5
    cycles = 0.5
  end
  if cycles > 3.0
    cycles = 3.0
  end

  var is_array = type(color) != 'string'

  return def (elapsed, led_count)
    var progress = (elapsed * 1.0) / duration_ms

    if elapsed >= duration_ms
      return nil
    end

    var colors = []
    var phase = progress * cycles * 6.28318
    var brightness

    if progress >= 1.0
      brightness = min_brightness
    else
      var raw_brightness = math.sin(phase)
      brightness = min_brightness + (max_brightness - min_brightness) * (raw_brightness + 1) / 2
    end

    for i:0..led_count-1
      if is_array
        if i < size(color)
          var base_color = color[i]
          if base_color != ''
            var r = int((int(base_color[1..2], 16) * brightness))
            var g = int((int(base_color[3..4], 16) * brightness))
            var b = int((int(base_color[5..6], 16) * brightness))
            colors.push(f"#{r:02x}{g:02x}{b:02x}")
          else
            colors.push('')
          end
        else
          colors.push('')
        end
      else
        var r = int((int(color[1..2], 16) * brightness))
        var g = int((int(color[3..4], 16) * brightness))
        var b = int((int(color[5..6], 16) * brightness))
        colors.push(f"#{r:02x}{g:02x}{b:02x}")
      end
    end

    return colors
  end
end

# Hard on/off flashes
# strobe('#FF0000', 3, 300, 0.3)
animations.strobe = def (color, flashes, duration_ms, duty_cycle)
  if flashes < 1
    flashes = 1
  end
  if flashes > 20
    flashes = 20
  end

  if duty_cycle < 0.1
    duty_cycle = 0.1
  end
  if duty_cycle > 0.9
    duty_cycle = 0.9
  end

  return def (elapsed, led_count)
    var progress = (elapsed * 1.0) / duration_ms

    if elapsed >= duration_ms
      return nil
    end

    var cycle_progress = (progress * flashes) % 1.0
    var is_on = cycle_progress < duty_cycle

    var colors = []
    for i:0..led_count-1
      colors.push(is_on ? color : '#000000')
    end

    return colors
  end
end

# Traveling sine wave
# wave('#FF0000', 8, 2000, false)
animations.wave = def (color, wave_length, duration_ms, reverse)
  if reverse == nil
    reverse = false
  end

  return def (elapsed, led_count)
    var progress = (elapsed * 1.0) / duration_ms

    if elapsed >= duration_ms
      return nil
    end

    var colors = []
    var adj_progress = reverse ? (1.0 - progress) : progress
    var offset = adj_progress * led_count

    for i:0..led_count-1
      var phase = ((i + offset) % wave_length) / wave_length
      var brightness = (math.sin(phase * 6.28318) + 1) / 2

      if brightness < 0.05
        colors.push('')
      else
        var r = int((int(color[1..2], 16) * brightness))
        var g = int((int(color[3..4], 16) * brightness))
        var b = int((int(color[5..6], 16) * brightness))

        colors.push(f"#{r:02x}{g:02x}{b:02x}")
      end
    end

    return colors
  end
end

# KITT-style scanner with trailing fade, sweeps back and forth within masked LEDs
# kitt_scanner('#FF0000', [1,2,3,4,5,6,7], 3, nil, 50)
animations.kitt_scanner = def (color, led_mask, trail_length, duration_ms, speed_led_ms)
  if trail_length == nil
    trail_length = 3
  end
  if speed_led_ms == nil
    speed_led_ms = 50
  end

  var mask_0based = nil
  var mask_size = 0

  if led_mask != nil
    mask_0based = []
    for i:0..size(led_mask)-1
      mask_0based.push(led_mask[i] - 1)
    end
    mask_size = size(mask_0based)
  end

  return def (elapsed, led_count)
    if duration_ms != nil && elapsed >= duration_ms
      return nil
    end

    var colors = []
    for i:0..led_count-1
      colors.push('')
    end

    if mask_0based == nil || mask_size == 0
      return colors
    end

    var sweep_time = mask_size * speed_led_ms
    var cycle_time = sweep_time * 2
    var cycle_progress = ((elapsed % cycle_time) * 1.0) / cycle_time

    var position_progress
    if cycle_progress < 0.5
      position_progress = cycle_progress * 2.0
    else
      position_progress = (1.0 - cycle_progress) * 2.0
    end

    var center_pos = position_progress * (mask_size - 1)
    var base_r = int(color[1..2], 16)
    var base_g = int(color[3..4], 16)
    var base_b = int(color[5..6], 16)

    for i:0..mask_size-1
      var distance = math.abs(i - center_pos)

      if distance <= trail_length
        var brightness = 1.0 - (distance / (trail_length + 1))
        var r = int(base_r * brightness)
        var g = int(base_g * brightness)
        var b = int(base_b * brightness)

        var led_idx = mask_0based[i]
        colors[led_idx] = f"#{r:02x}{g:02x}{b:02x}"
      end
    end

    return colors
  end
end

return animations
