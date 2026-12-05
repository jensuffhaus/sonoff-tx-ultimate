# Touch hardware communication handler for TX Ultimate
# Parses touch events from hardware and invokes registered callbacks

class TouchController
  static HEADER = bytes('AA55')

  var ser
  var on_tap_cb
  var on_hold_cb
  var on_multi_cb
  var on_swipe_up_cb
  var on_swipe_down_cb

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

    self.on_tap_cb = nil
    self.on_hold_cb = nil
    self.on_multi_cb = nil
    self.on_swipe_up_cb = nil
    self.on_swipe_down_cb = nil
  end

  # Register callback for tap events (channel 1-10)
  def on_tap(callback)
    self.on_tap_cb = callback
    return self
  end

  # Register callback for hold events (channel 1-10)
  def on_hold(callback)
    self.on_hold_cb = callback
    return self
  end

  # Register callback for multi-touch events
  def on_multi(callback)
    self.on_multi_cb = callback
    return self
  end

  # Register callback for swipe up events (from, to)
  def on_swipe_up(callback)
    self.on_swipe_up_cb = callback
    return self
  end

  # Register callback for swipe down events (from, to)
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
        ret.push(b[i..s-1])
        b = b[(0..i-1)]
      end
      i -= 1
    end

    ret.push(b)

    return ret
  end

  def _parse_message(msg)
    if msg[2] == 0x01 && msg[3] == 0x02  # Touch event
      if (msg[4] == 0x02 && msg[5] > 0) || msg[4] == 0x01  # Press or release
        if msg[5] < 0x0B  # Channels 1-10
          self._invoke_tap(msg[5])
        elif msg[5] == 0x0B  # Multi-touch
          self._invoke_multi()
        elif msg[5] > 0x0B  # Hold events (hardware sends channel + 16)
          self._invoke_hold(msg[5] - 16)
        end
      elif msg[4] == 0x03  # Swipe gesture
        if msg[5] == 0x0C  # Swipe down
          self._invoke_swipe_down(msg[6], msg[7])
        elif msg[5] == 0x0D  # Swipe up
          self._invoke_swipe_up(msg[6], msg[7])
        end
      end
    end
  end

  def _invoke_tap(channel)
    if self.on_tap_cb != nil
      self.on_tap_cb(channel)
    end
  end

  def _invoke_hold(channel)
    if self.on_hold_cb != nil
      self.on_hold_cb(channel)
    end
  end

  def _invoke_multi()
    if self.on_multi_cb != nil
      self.on_multi_cb()
    end
  end

  def _invoke_swipe_up(from, to)
    if self.on_swipe_up_cb != nil
      self.on_swipe_up_cb(from, to)
    end
  end

  def _invoke_swipe_down(from, to)
    if self.on_swipe_down_cb != nil
      self.on_swipe_down_cb(from, to)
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
