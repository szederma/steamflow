# 📦 ESP32 + TOF Sensors Complete Package

## 📋 What's Included

This package contains everything you need to get dual TOF distance sensors working with your Steamflow Flutter app.

### Arduino Code Files
1. **`tof_sensors_ble.ino`** - Full version with debug output (RECOMMENDED FOR TESTING)
2. **`tof_sensors_ble_minimal.ino`** - Minimal version for production

### Documentation Files
1. **`QUICKSTART.md`** - ⚡ Start here! 5-minute setup guide
2. **`WIRING.md`** - 🔌 Complete wiring diagrams and connection guide
3. **`README.md`** - 📚 Full setup, configuration, and troubleshooting
4. **`TESTING.md`** - 🧪 Comprehensive testing procedures
5. **`CHANGES.md`** - 📝 Explanation of improvements made
6. **`INDEX.md`** - 📦 This file - overview of all documents

## 🚀 Getting Started Path

### For Beginners: Follow This Order

```
1. Read QUICKSTART.md (5 min)
   ↓
2. Follow WIRING.md (10 min)
   ↓
3. Upload tof_sensors_ble.ino (2 min)
   ↓
4. Use TESTING.md to verify (5 min)
   ↓
5. Connect from Steamflow app
   ↓
6. 🎉 Done!
```

### For Experienced Users: Quick Path

```
1. Wire hardware (see WIRING.md diagram)
2. Upload tof_sensors_ble.ino
3. Connect from app
4. Done!
```

## 📖 Document Quick Reference

### 🏃 QUICKSTART.md
**Read this first!**
- 5-minute setup guide
- Hardware requirements
- Library installation
- Upload instructions
- What to expect

**Use when:**
- First time setup
- You want the fastest path to working system

### 🔌 WIRING.md
**Complete wiring guide**
- Visual wiring diagrams
- Pin mapping tables
- Breadboard layouts
- Step-by-step instructions
- Color code recommendations
- Common wiring mistakes

**Use when:**
- Connecting hardware
- Troubleshooting connections
- Need to verify wiring
- Planning PCB layout

### 📚 README.md
**Comprehensive reference**
- Hardware specifications
- Arduino IDE setup
- Board configuration
- Library installation
- BLE specifications
- Performance tuning
- Detailed troubleshooting
- Alternative configurations

**Use when:**
- Need detailed information
- Troubleshooting complex issues
- Want to understand how everything works
- Need to customize settings

### 🧪 TESTING.md
**Testing & verification**
- Step-by-step test procedures
- Expected outputs
- Performance metrics
- Test scenarios
- Debugging commands
- I2C scanner code
- Success criteria

**Use when:**
- Verifying installation
- Diagnosing problems
- Checking sensor performance
- Before deploying to production

### 📝 CHANGES.md
**What was improved**
- Comparison with original code
- List of fixes
- Performance improvements
- Why changes were needed

**Use when:**
- Understanding what changed
- Comparing with your original code
- Learning what was wrong

## 🎯 Common Tasks & Where to Look

### Task: First-Time Setup
```
1. QUICKSTART.md → Hardware list
2. WIRING.md → Connect everything
3. README.md → Install libraries
4. Upload tof_sensors_ble.ino
5. TESTING.md → Verify it works
```

### Task: Troubleshooting "Sensor Not Detected"
```
1. WIRING.md → Check connections
2. README.md → Troubleshooting section
3. TESTING.md → I2C scanner test
```

### Task: Troubleshooting BLE Connection
```
1. README.md → BLE Specifications
2. TESTING.md → BLE connection test
3. README.md → Troubleshooting "BLE Issues"
```

### Task: Optimizing Performance
```
1. README.md → Performance Tuning section
2. CHANGES.md → See current settings
3. TESTING.md → Verify after changes
```

### Task: Production Deployment
```
1. TESTING.md → Complete all tests
2. Switch to tof_sensors_ble_minimal.ino
3. README.md → Permanent Installation
```

## 📁 Code Files Comparison

### tof_sensors_ble.ino (RECOMMENDED FIRST)
```
Size: ~8 KB
Features:
  ✅ Detailed Serial output
  ✅ Startup messages
  ✅ Connection status
  ✅ Error messages
  ✅ Data logging
  ✅ Easy debugging

Use for:
  • Initial testing
  • Troubleshooting
  • Development
  • Learning
```

### tof_sensors_ble_minimal.ino (FOR PRODUCTION)
```
Size: ~3 KB
Features:
  ✅ Compact code
  ✅ No Serial output
  ✅ Lower memory use
  ✅ Faster startup
  
Use for:
  • Production deployment
  • After testing complete
  • Permanent installation
  • Battery-powered projects
```

## 🛠️ Tools & Requirements

### Hardware Required
- ESP32 Dev Module
- 2× TOF400C-VL53L1X sensors
- Breadboard
- Jumper wires
- USB cable
- Computer

### Software Required
- Arduino IDE (1.8.x or 2.x)
- ESP32 board support
- VL53L1X library (Pololu)
- USB driver for ESP32

### Mobile App
- Steamflow Flutter app
- Bluetooth-enabled Android/iOS device
- Location permission (Android)

## 🎓 Technical Specifications

### System Overview
```
┌──────────────┐  BLE   ┌──────────────┐
│   ESP32      │◄──────►│  Mobile      │
│   Module     │  FFE0  │  App         │
│              │  FFE1  │  (Flutter)   │
└──────┬───────┘        └──────────────┘
       │ I2C
       │ 100kHz
       ├──────┐
       ▼      ▼
    ┌────┐ ┌────┐
    │TOF1│ │TOF2│
    │0x30│ │0x31│
    └────┘ └────┘
```

### Performance Specs
- **Update Rate:** ~30 Hz (33ms interval)
- **Sensor Range:** 40mm - 4000mm
- **Accuracy:** ±3% typical
- **BLE Range:** ~10 meters
- **Data Format:** "D1:xxx\nD2:yyy\n" (millimeters)
- **App Display:** Centimeters (auto-converted)

### Communication Details
```
BLE:
  Service UUID: 0000ffe0-0000-1000-8000-00805f9b34fb
  Char UUID:    0000ffe1-0000-1000-8000-00805f9b34fb
  Device Name:  DistanzuinoBT
  MTU:          247 bytes
  Method:       Notifications

I2C:
  Speed:        100 kHz
  Addresses:    0x30 (Sensor 1), 0x31 (Sensor 2)
  Pins:         SDA=21, SCL=22
```

## 🔍 Quick Problem Solver

| Problem | Check This File | Section |
|---------|----------------|---------|
| How to wire? | WIRING.md | Complete diagram |
| Sensor not found | README.md | Troubleshooting |
| BLE not working | README.md | BLE Issues |
| App not receiving data | TESTING.md | Step 5 & 6 |
| Wrong readings | TESTING.md | Test scenarios |
| Need faster updates | README.md | Performance tuning |
| Production deployment | README.md | Permanent Installation |
| I2C errors | TESTING.md | I2C scanner |

## 📊 Features & Capabilities

### ✅ What It Does
- Real-time distance measurement (30 Hz)
- Dual independent sensors
- Wireless BLE transmission
- Auto-reconnection
- Error detection
- Range: 4 cm to 4 meters
- Works with Steamflow app

### ✅ What's Included
- Complete Arduino code (2 versions)
- Full documentation (6 files)
- Wiring diagrams
- Testing procedures
- Troubleshooting guides
- Performance optimization tips

### ✅ What You Get
- Plug-and-play with Steamflow app
- Production-ready code
- Comprehensive documentation
- Easy troubleshooting
- Customization options

## 🎯 Success Metrics

After setup, you should have:
- [x] Both sensors reading correctly
- [x] BLE advertising "DistanzuinoBT"
- [x] App connecting successfully
- [x] Real-time data at ~30 Hz
- [x] Accurate readings (±3%)
- [x] Auto-reconnect working

## 💡 Pro Tips

### 🏆 Best Practices
1. **Start with full version** (tof_sensors_ble.ino) for testing
2. **Check Serial Monitor** during first run
3. **Test sensors individually** before dual setup
4. **Use TESTING.md checklist** systematically
5. **Keep wires short** (<15cm for I2C)
6. **Document your setup** for future reference

### 🚀 Optimization Tips
1. **Add pull-up resistors** (4.7kΩ) for stability
2. **Adjust timing budget** for range vs speed tradeoff
3. **Use minimal code** for production
4. **Reduce I2C speed** if errors occur
5. **Monitor battery** if portable

### 🛡️ Safety Tips
1. **Always use 3.3V** (never 5V on sensors!)
2. **Check connections** before powering on
3. **Test incrementally** (one sensor at a time)
4. **Keep backup** of working code
5. **Document changes** if you modify settings

## 📞 Support Resources

### If You Need Help

1. **Check this package first** - All answers are here!
2. **Serial Monitor** - Shows exactly what's happening
3. **TESTING.md** - Systematic debugging approach
4. **README.md** - Detailed troubleshooting section

### Quick Links to Answers

**"Sensors not detected"** → README.md, Troubleshooting Section  
**"Can't find BLE device"** → README.md, BLE Not Advertising  
**"No data in app"** → TESTING.md, Step 6  
**"How to wire?"** → WIRING.md, Step-by-Step Instructions  
**"What changed in code?"** → CHANGES.md  

## 🎉 You're Ready!

Everything you need is in this package:
- ✅ Production-ready code
- ✅ Complete documentation
- ✅ Troubleshooting guides
- ✅ Testing procedures
- ✅ Wiring diagrams

**Next step:** Open QUICKSTART.md and get started! 🚀

---

## 📄 Document Version

- **Package Version:** 1.0
- **Date:** January 2, 2026
- **Compatibility:** Steamflow Flutter App
- **Hardware:** ESP32 + 2× VL53L1X TOF sensors
- **Status:** Production Ready ✅
