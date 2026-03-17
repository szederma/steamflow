# Testing Your ESP32 + TOF Sensors Setup

## Quick Test Checklist

### ✅ Step 1: Hardware Check
- [ ] ESP32 connected via USB
- [ ] Both TOF sensors wired correctly (SDA, SCL, XSHUT, VCC, GND)
- [ ] Sensors powered with 3.3V (NOT 5V)
- [ ] XSHUT_1 on GPIO 25, XSHUT_2 on GPIO 26

### ✅ Step 2: Upload Arduino Code
1. Open Arduino IDE
2. Load `arduino_code/tof_sensors_ble.ino`
3. Select Board: "ESP32 Dev Module"
4. Select correct COM Port
5. Click Upload
6. Wait for "Done uploading" message

### ✅ Step 3: Verify Serial Output
Open Serial Monitor (115200 baud). You should see:

```
=================================
ESP32 Dual TOF + BLE for Steamflow
=================================

I2C initialized (100kHz)
Initializing TOF sensors...
Initializing Sensor 1... OK (Address: 0x30)
Initializing Sensor 2... OK (Address: 0x31)
Both sensors initialized successfully!
Initializing BLE...
BLE initialized and advertising!
Device Name: DistanzuinoBT
Service UUID: 0000ffe0-0000-1000-8000-00805f9b34fb
Characteristic UUID: 0000ffe1-0000-1000-8000-00805f9b34fb

Setup complete! Waiting for connection...
```

**If you see "ERROR: Sensor X not detected":**
- Check wiring
- Verify 3.3V power
- Try different GPIO pins if needed
- Add pull-up resistors (4.7kΩ) on SDA/SCL

### ✅ Step 4: Test Sensors Before Connecting
Point sensors at objects at different distances. Even without BLE connection, you should see in Serial Monitor (if uncommented):

```
Reading: D1:245 mm, D2:312 mm
Reading: D1:180 mm, D2:450 mm
Reading: D1:1250 mm, D2:890 mm
```

### ✅ Step 5: Test BLE Connection

1. **On your phone:**
   - Enable Bluetooth
   - Open Steamflow app
   - Grant Bluetooth & Location permissions

2. **In the app:**
   - Look for device picker/scanner
   - You should see "DistanzuinoBT" appear
   - Tap to connect

3. **In Serial Monitor, you should see:**
   ```
   Client connected
   Sent: D1:245 mm, D2:312 mm
   Sent: D1:248 mm, D2:315 mm
   ```

### ✅ Step 6: Verify Real-Time Data in App

1. **Move your hand in front of Sensor 1 (left)**
   - App should show changing values for left sensor
   - Values should update smoothly (~30 times per second)

2. **Move your hand in front of Sensor 2 (right)**
   - App should show changing values for right sensor
   - Values should be independent from Sensor 1

3. **Test range:**
   - Close: 4-5 cm minimum
   - Far: Up to 400 cm (4 meters) in Long mode

## Expected Behavior

### Normal Operation
- ✅ Update rate: ~30 Hz (smooth, real-time)
- ✅ Range: 40mm - 4000mm
- ✅ Values in app displayed in centimeters (cm)
- ✅ Auto-reconnect if disconnected

### Data Conversion
The ESP32 sends millimeters, the app displays centimeters:
- ESP32 sends: `D1:245` (245 mm)
- App displays: 24.5 cm
- ESP32 sends: `D2:1530` (1530 mm)
- App displays: 153.0 cm

## Common Test Scenarios

### Test 1: Basic Distance Measurement
```
Action: Place a flat object 20cm in front of sensor
Expected: App shows ~20cm (±1cm accuracy)
```

### Test 2: Simultaneous Dual Sensors
```
Action: Place objects at different distances (10cm left, 30cm right)
Expected: 
- Left sensor: ~10cm
- Right sensor: ~30cm
- Both update independently
```

### Test 3: Maximum Range
```
Action: Point sensors at wall 3-4 meters away
Expected: App shows 300-400cm
```

### Test 4: Minimum Range
```
Action: Place hand very close (4-5cm)
Expected: App shows ~4-5cm
```

### Test 5: Out of Range
```
Action: Point sensors at empty space or very distant object (>4m)
Expected: Values may show 8190 or max value indicator
```

### Test 6: Reconnection
```
Action: 
1. Disconnect from app
2. Wait 2-3 seconds
3. Reconnect
Expected: Connection re-establishes, data resumes immediately
```

## Debugging Commands

If issues occur, try these commands in Serial Monitor (9600 baud):

### Check I2C Bus
Upload this simple I2C scanner first to verify sensors are detected:

```cpp
// I2C Scanner Test
#include <Wire.h>

void setup() {
  Serial.begin(115200);
  Wire.begin(21, 22);
  Wire.setClock(100000);
  Serial.println("I2C Scanner");
}

void loop() {
  byte count = 0;
  Serial.println("Scanning...");
  for (byte i = 8; i < 120; i++) {
    Wire.beginTransmission(i);
    if (Wire.endTransmission() == 0) {
      Serial.print("Found address: 0x");
      Serial.println(i, HEX);
      count++;
    }
  }
  Serial.println(count == 0 ? "No devices found\n" : "Done\n");
  delay(5000);
}
```

Expected output before sensor init: `Found address: 0x29` (both sensors)
Expected output after sensor init: `Found address: 0x30` and `0x31`

## Performance Metrics

### Normal Values
| Metric | Value |
|--------|-------|
| Update Rate | ~30 Hz (33ms) |
| BLE Latency | <50ms |
| Measurement Range | 4cm - 400cm |
| Accuracy | ±3% typical |
| Sensor FOV | 27° |

### Timing Breakdown
- Sensor reading: ~20ms per sensor (parallel)
- BLE notification: ~2-5ms
- Loop delay: 33ms
- **Total cycle**: ~33ms → **~30 updates/second**

## Success Criteria ✅

Your setup is working correctly if:
1. ✅ Both sensors initialize without errors
2. ✅ "DistanzuinoBT" appears in app's device list
3. ✅ Connection establishes successfully
4. ✅ Distance values update in real-time (~30 Hz)
5. ✅ Values are accurate within ±3%
6. ✅ Both sensors work independently
7. ✅ Auto-reconnect works after disconnection

## If Something Goes Wrong

### Sensor Issues
- **Can't detect sensor**: Check wiring, power (3.3V), try I2C scanner
- **Timeout errors**: Reduce I2C speed to 50kHz
- **Frozen readings**: Check for loose connections

### BLE Issues
- **Can't find device**: Restart ESP32, check phone Bluetooth is on
- **Can't connect**: Clear Bluetooth cache on phone
- **No data**: Verify UUIDs match, check Serial Monitor for "Sent" messages

### App Issues
- **Values not updating**: Check BLE permissions, restart app
- **Wrong values**: Verify data format in Serial Monitor
- **Connection drops**: Reduce distance between phone and ESP32

## Next Steps

Once everything works:
1. Comment out Serial debug output for better performance
2. Adjust update rate if needed (change `delay(33)`)
3. Tune sensor settings for your specific use case
4. Mount sensors in final position
5. Test in real-world conditions

## Support

If you encounter issues:
1. Check Serial Monitor output first
2. Verify all wiring connections
3. Test with I2C scanner
4. Try each sensor individually
5. Refer to README.md for detailed troubleshooting
