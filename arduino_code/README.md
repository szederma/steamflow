# ESP32 + Dual TOF Sensors Setup Guide

## Hardware Configuration

### Components
- **ESP32 Dev Module**
- **2x TOF400C-VL53L1X Time-of-Flight Distance Sensors**

### Wiring Diagram

```
ESP32              Sensor 1 (Left)    Sensor 2 (Right)
-----              ----------------    -----------------
GPIO 21 (SDA)  --> SDA              --> SDA
GPIO 22 (SCL)  --> SCL              --> SCL
GPIO 25        --> XSHUT            
GPIO 26                             --> XSHUT
3.3V           --> VCC              --> VCC
GND            --> GND              --> GND
```

### Important Notes
- **Use 3.3V ONLY** - Do not connect sensors to 5V
- Sensors share the same I2C bus (SDA/SCL)
- XSHUT pins are used to individually enable sensors and assign different I2C addresses
- Use pull-up resistors (4.7kΩ) on SDA and SCL if experiencing issues

## Arduino IDE Setup

### 1. Install ESP32 Board Support
1. Open Arduino IDE
2. Go to **File → Preferences**
3. Add to **Additional Board Manager URLs**:
   ```
   https://raw.githubusercontent.com/espressif/arduino-esp32/gh-pages/package_esp32_index.json
   ```
4. Go to **Tools → Board → Boards Manager**
5. Search for "ESP32" and install **"ESP32 by Espressif Systems"**

### 2. Install Required Libraries
Go to **Sketch → Include Library → Manage Libraries** and install:

1. **VL53L1X** by Pololu
   - Version: 1.3.1 or later
   
2. **ESP32 BLE Arduino** (usually included with ESP32 board package)
   - If not available, install manually from: https://github.com/nkolban/ESP32_BLE_Arduino

### 3. Board Configuration
Select the following in Arduino IDE:
- **Board**: "ESP32 Dev Module"
- **Upload Speed**: 115200
- **CPU Frequency**: 240MHz
- **Flash Frequency**: 80MHz
- **Flash Mode**: QIO
- **Flash Size**: 4MB (or your board's actual size)
- **Partition Scheme**: "Default 4MB with spiffs"
- **Port**: Select your COM port (e.g., COM3, COM4)

## Upload Instructions

1. Connect your ESP32 to your computer via USB
2. Open `tof_sensors_ble.ino` in Arduino IDE
3. Select the correct **Port** under **Tools → Port**
4. Click **Upload** (→ button)
5. Wait for upload to complete
6. Open **Serial Monitor** (Tools → Serial Monitor, 115200 baud) to verify operation

## Expected Serial Output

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

Client connected
Sent: D1:245 mm, D2:312 mm
Sent: D1:248 mm, D2:315 mm
...
```

## Connecting to Steamflow App

1. **Power on ESP32** - Verify sensors initialize correctly via Serial Monitor
2. **Open Steamflow App** on your mobile device
3. **Enable Bluetooth** on your phone
4. **Grant permissions** when prompted (Location, Bluetooth)
5. **Tap "Connect to Device"** or similar button in app
6. **Select "DistanzuinoBT"** from the list of available devices
7. **Real-time distance data** should start appearing in the app

## Data Format

The ESP32 sends data in this format:
```
D1:xxx\nD2:yyy\n
```

Where:
- `D1` = Distance from Sensor 1 (left sensor) in **millimeters**
- `D2` = Distance from Sensor 2 (right sensor) in **millimeters**
- Values are automatically converted to centimeters in the Flutter app

Example:
```
D1:245\nD2:312\n
```
This means:
- Left sensor: 245mm (24.5cm)
- Right sensor: 312mm (31.2cm)

## BLE Specifications

- **Device Name**: DistanzuinoBT
- **Service UUID**: `0000ffe0-0000-1000-8000-00805f9b34fb` (HM-10 compatible)
- **Characteristic UUID**: `0000ffe1-0000-1000-8000-00805f9b34fb`
- **Update Rate**: ~30 Hz (33ms interval)
- **MTU**: Requests 247 bytes (automatically negotiated)
- **Connection**: Auto-reconnects when disconnected

## Troubleshooting

### Sensor 1 or Sensor 2 Not Detected
**Symptoms**: Serial Monitor shows "ERROR: Sensor X not detected"

**Solutions**:
1. Check wiring - verify all connections
2. Verify sensors are powered with **3.3V** (not 5V!)
3. Check XSHUT connections (GPIO 25 and 26)
4. Add 4.7kΩ pull-up resistors on SDA and SCL lines
5. Try reducing I2C clock speed to 50kHz: `Wire.setClock(50000);`
6. Verify sensors work individually by commenting out one sensor's init code

### BLE Not Advertising
**Symptoms**: Can't find "DistanzuinoBT" in app

**Solutions**:
1. Restart ESP32 (press RST button or power cycle)
2. Verify BLE initialization in Serial Monitor
3. Make sure another device isn't already connected
4. Check Bluetooth is enabled on your phone
5. Clear Bluetooth cache on phone (Settings → Apps → Bluetooth → Clear Cache)

### No Data Received in App
**Symptoms**: Connected but no distance readings

**Solutions**:
1. Verify Serial Monitor shows "Sent: D1:xxx mm, D2:yyy mm"
2. Check characteristic UUID matches in both ESP32 and Flutter app
3. Restart both ESP32 and the app
4. Check that notifications are enabled (done automatically by app)

### Erratic or Frozen Readings
**Symptoms**: Values don't update or jump randomly

**Solutions**:
1. Check I2C wiring - loose connections cause issues
2. Reduce I2C clock speed: `Wire.setClock(50000);`
3. Increase delay in loop to 50ms: `delay(50);`
4. Verify sensors have clear line of sight to target
5. Check sensor lenses are clean

### Timeout Errors
**Symptoms**: Serial Monitor shows "Sensor X timeout!"

**Solutions**:
1. Increase sensor timeout: `sensor1.setTimeout(1000);`
2. Check sensor power supply is stable
3. Verify timing budget is appropriate: `setMeasurementTimingBudget(33000);`
4. Target may be too far (max range ~4 meters in long mode)

## Performance Tuning

### For Maximum Speed (Lower Accuracy)
```cpp
sensor1.setDistanceMode(VL53L1X::Short);  // Short mode
sensor1.setMeasurementTimingBudget(20000); // 20ms
sensor1.startContinuous(20);
delay(20); // in loop()
```
Result: ~50 Hz update rate, <1.3m range

### For Maximum Range (Slower)
```cpp
sensor1.setDistanceMode(VL53L1X::Long);   // Long mode
sensor1.setMeasurementTimingBudget(50000); // 50ms
sensor1.startContinuous(50);
delay(50); // in loop()
```
Result: ~20 Hz update rate, ~4m range

### Balanced (Recommended)
```cpp
sensor1.setDistanceMode(VL53L1X::Long);   // Long mode
sensor1.setMeasurementTimingBudget(20000); // 20ms
sensor1.startContinuous(20);
delay(33); // in loop()
```
Result: ~30 Hz update rate, ~4m range ✅ **Current setting**

## Sensor I2C Addresses

After initialization:
- **Sensor 1** (Left): `0x30`
- **Sensor 2** (Right): `0x31`

Both sensors start at default address `0x29`, but are reprogrammed during setup using XSHUT pins.

## Additional Resources

- [VL53L1X Datasheet](https://www.st.com/resource/en/datasheet/vl53l1x.pdf)
- [Pololu VL53L1X Arduino Library](https://github.com/pololu/vl53l1x-arduino)
- [ESP32 BLE Documentation](https://docs.espressif.com/projects/esp-idf/en/latest/esp32/api-reference/bluetooth/index.html)

## License

This code is provided as-is for the Steamflow application.
