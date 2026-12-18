# Touch hardware communication handler for TX Ultimate
# Parses touch events from hardware and invokes registered callbacks

class TouchController
  static HEADER = bytes('AA55')

  var ser
  var on_press_cb
  var on_tap_cb
  var on_hold_cb
  var on_multi_cb
  var on_swipe_up_cb
  var on_swipe_down_cb
  var press_time  # tasmota.millis() when the current press landed, nil if none is open

  def init(tx, rx, baud)
    if !tx
      tx = 19
    end

    if !rx
      rx = 22
    end

    if !baud
      baud = 115200
    end

    self.ser = serial(rx, tx, baud, serial.SERIAL_8N1)

    self.on_press_cb = nil
    self.on_tap_cb = nil
    self.on_hold_cb = nil
    self.on_multi_cb = nil
    self.on_swipe_up_cb = nil
    self.on_swipe_down_cb = nil
    self.press_time = nil
  end

  # In all callbacks, duration = ms from landing to the event, nil if the landing was not seen

  # Register callback for a finger landing (channel 1-10)
  def on_press(callback)
    self.on_press_cb = callback
    return self
  end

  # Register callback for tap events (channel 1-10, duration)
  def on_tap(callback)
    self.on_tap_cb = callback
    return self
  end

  # Register callback for hardware hold events (channel 1-10, duration)
  def on_hold(callback)
    self.on_hold_cb = callback
    return self
  end

  # Register callback for multi-touch events (duration)
  def on_multi(callback)
    self.on_multi_cb = callback
    return self
  end

  # Register callback for swipe up events (start, stop, duration), channels 1-10
  def on_swipe_up(callback)
    self.on_swipe_up_cb = callback
    return self
  end

  # Register callback for swipe down events (start, stop, duration), channels 1-10
  def on_swipe_down(callback)
    self.on_swipe_down_cb = callback
    return self
  end

  def poll()
    if self.ser.available() > 0
      var msg = self.ser.read()

      if size(msg) > 0
        if msg[0..1] == self.HEADER
          var messages = self._split_55(msg)

          for i:0..size(messages)-1
            self._parse_message(messages[i])
          end
        end
      end
    end
  end

  def send(payload)
    var payload_bin = self._encode(payload)
    self.ser.write(payload_bin)
  end

  def _split_55(b)
    var ret = []
    var s = size(b)
    var i = s - 2

    while i > 0
      if b[i] == 0xAA && b[i+1] == 0x55
        ret.insert(0, b[i..s-1])
        b = b[(0..i-1)]
        s = i
      end
      i -= 1
    end

    ret.insert(0, b)

    return ret
  end

  def _parse_message(msg)
    # tasmota.log('TXU-DIAG raw frame: ' + msg.tohex(), 2)  # TEMPORARY diagnostic
    
    # Frame: AA 55 | 01 02 | length | payload (length bytes) | crc (2 bytes)
    if size(msg) < 8 || size(msg) < 7 + msg[4]  # too short for its length byte
      return
    end
    if msg[2] != 0x01 || msg[3] != 0x02  # not a touch event
      return
    end

    var length = msg[4]
    var code = msg[5]
    var now = tasmota.millis()
    var duration = (self.press_time != nil) ? now - self.press_time : nil
    self.press_time = nil

    if code == 0x00  # Finger landed on channel msg[6]
      if length == 2
        self.press_time = now
        self._invoke_press(msg[6])
      end

    elif code >= 0x01 && code <= 0x0A  # Released on channel 1-10 (length 2: between msg[5] and msg[6])
      self._invoke_tap(code, duration)

    elif code == 0x0B  # Multi-touch
      self._invoke_multi(duration)

    elif code >= 0x11 && code <= 0x1A  # Hardware hold (channel + 16), sent 5 s after landing
      self._invoke_hold(code - 0x10, duration)

    elif code == 0x0C || code == 0x0D  # Swipe down / up
      if length == 3
        # msg[6..7] = bitmask of channels covered, bit 0 = channel 1. It can have gaps,
        # so only the lowest and highest channel are reliable.
        var mask = (msg[6] << 8) | msg[7]
        var low = nil
        var high = nil
        for i:0..9
          if mask & (1 << i)
            if low == nil
              low = i + 1
            end
            high = i + 1
          end
        end
        if low != nil
          if code == 0x0C  # Down: from the lowest channel to the highest
            self._invoke_swipe_down(low, high, duration)
          else  # Up: from the highest channel to the lowest
            self._invoke_swipe_up(high, low, duration)
          end
        end
      end
    end
  end

  def _invoke_press(channel)
    if self.on_press_cb != nil
      self.on_press_cb(channel)
    end
  end

  def _invoke_tap(channel, duration)
    if self.on_tap_cb != nil
      self.on_tap_cb(channel, duration)
    end
  end

  def _invoke_hold(channel, duration)
    if self.on_hold_cb != nil
      self.on_hold_cb(channel, duration)
    end
  end

  def _invoke_multi(duration)
    if self.on_multi_cb != nil
      self.on_multi_cb(duration)
    end
  end

  def _invoke_swipe_up(start, stop, duration)
    if self.on_swipe_up_cb != nil
      self.on_swipe_up_cb(start, stop, duration)
    end
  end

  def _invoke_swipe_down(start, stop, duration)
    if self.on_swipe_down_cb != nil
      self.on_swipe_down_cb(start, stop, duration)
    end
  end

  def _encode(payload)
    var msg_crc = self._crc16(bytes(payload))
    var b = bytes('AA55')  # add header
    b += bytes(payload)  # add payload
    b.add(msg_crc, -2)  # add calculated crc 2 bytes, big endian
    return b
  end

  # Internal: Calculate CRC-16/CCITT-FALSE hash
  def _crc16(data, poly)
    if !poly
      poly = 0x1021
    end

    var crc = 0xFFFF

    for i:0..size(data)-1
      crc = crc ^ data[i] << 8
      for j:0..7
        if crc & 0x8000
          crc = (crc << 1) ^ poly
        else
          crc = crc << 1
        end
      end
    end

    return crc & 0xFFFF
  end
end

return TouchController
