/*
 * ESP32 + Dual VL53L1X TOF Sensors + BLE for STEAMflow App
 * 
 * Hardware:
 * - ESP32 Dev Module
 * - 2x TOF400C-VL53L1X sensors
 * - XSHUT_1 on GPIO 25
 * - XSHUT_2 on GPIO 26
 * - I2C: SDA on GPIO 21, SCL on GPIO 22
 * 
 * BLE Configuration:
 * - Device Name: STEAMflow
 * - Service UUID: 12340000-1234-1234-1234-123456789abc (Custom, optimized for low-latency)
 * - Characteristic UUID: 12340001-1234-1234-1234-123456789abc
 * 
 * Data Format: "D1:xxx D2:yyy\n" where xxx and yyy are distances in millimeters (space-separated)
 * 
 * Optimizations:
 * - Custom UUIDs for faster connection
 * - Minimal overhead for maximum throughput
 * - 50Hz update rate for true real-time response
 * - Binary format option for even lower latency (currently text for compatibility)
 */

#include <Wire.h>
#include <VL53L1X.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

/* ===================== I2C + XSHUT PINS ===================== */
#define SDA_PIN 21
#define SCL_PIN 22
#define XSHUT_1 25
#define XSHUT_2 26

/* ===================== BLE UUIDs (STEAMflow Custom - Optimized) ===================== */
// Custom UUIDs for STEAMflow - optimized for low-latency streaming
#define STEAMFLOW_SERVICE_UUID "12340000-1234-1234-1234-123456789abc"
#define STEAMFLOW_CHAR_UUID    "12340001-1234-1234-1234-123456789abc"

/* ===================== SENSOR OBJECTS ===================== */
VL53L1X sensor1;
VL53L1X sensor2;

/* ===================== BLE OBJECTS ===================== */
BLECharacteristic* pCharacteristic = nullptr;
BLEServer* pServer = nullptr;
bool deviceConnected = false;
bool oldDeviceConnected = false;

/* ===================== BLE CALLBACKS ===================== */
class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* pServer) override {
    deviceConnected = true;
    Serial.println("Client connected");
  }
  
  void onDisconnect(BLEServer* pServer) override {
    deviceConnected = false;
    Serial.println("Client disconnected");
  }
};

/* ===================== SENSOR INITIALIZATION ===================== */
void initSensors() {
  Serial.println("Initializing TOF sensors...");
  
  // Configure XSHUT pins as outputs
  pinMode(XSHUT_1, OUTPUT);
  pinMode(XSHUT_2, OUTPUT);

  // Disable both sensors initially
  digitalWrite(XSHUT_1, LOW);
  digitalWrite(XSHUT_2, LOW);
  delay(200); // Longer delay for sensors to fully power down

  // === Initialize Sensor 1 (0x30) ===
  Serial.print("Initializing Sensor 1... ");
  digitalWrite(XSHUT_1, HIGH);
  delay(200); // Give sensor more time to boot

  sensor1.setTimeout(1000); // Longer timeout for reliability
  if (!sensor1.init()) {
    Serial.println("FAILED!");
    Serial.println("\n========================================");
    Serial.println("ERROR: Sensor 1 not detected!");
    Serial.println("========================================");
    Serial.println("Possible causes:");
    Serial.println("1. Sensor not connected or loose wiring");
    Serial.println("2. Wrong power (use 3.3V, NOT 5V!)");
    Serial.println("3. Missing pull-up resistors on SDA/SCL");
    Serial.println("4. Damaged sensor");
    Serial.println("\nUpload 'i2c_scanner_test.ino' to diagnose!");
    Serial.println("See I2C_TROUBLESHOOTING.md for help.");
    Serial.println("========================================\n");
    while (1) {
      delay(1000);
    }
  }
  
  // Change I2C address to 0x30
  sensor1.setAddress(0x30);
  sensor1.setDistanceMode(VL53L1X::Long);
  sensor1.setMeasurementTimingBudget(20000); // 20ms timing budget
  sensor1.startContinuous(20); // Take reading every 20ms
  Serial.println("OK (Address: 0x30)");
  delay(100); // Let sensor stabilize

  // === Initialize Sensor 2 (0x31) ===
  Serial.print("Initializing Sensor 2... ");
  digitalWrite(XSHUT_2, HIGH);
  delay(200); // Give sensor more time to boot

  sensor2.setTimeout(1000); // Longer timeout for reliability
  if (!sensor2.init()) {
    Serial.println("FAILED!");
    Serial.println("\n========================================");
    Serial.println("ERROR: Sensor 2 not detected!");
    Serial.println("========================================");
    Serial.println("Possible causes:");
    Serial.println("1. Sensor not connected or loose wiring");
    Serial.println("2. Wrong power (use 3.3V, NOT 5V!)");
    Serial.println("3. Missing pull-up resistors on SDA/SCL");
    Serial.println("4. Damaged sensor");
    Serial.println("\nTip: Try with Sensor 1 only first!");
    Serial.println("Upload 'i2c_scanner_test.ino' to diagnose!");
    Serial.println("See I2C_TROUBLESHOOTING.md for help.");
    Serial.println("========================================\n");
    while (1) {
      delay(1000);
    }
  }
  
  // Change I2C address to 0x31
  sensor2.setAddress(0x31);
  sensor2.setDistanceMode(VL53L1X::Long);
  sensor2.setMeasurementTimingBudget(20000); // 20ms timing budget
  sensor2.startContinuous(20); // Take reading every 20ms
  Serial.println("OK (Address: 0x31)");
  delay(100); // Let sensor stabilize

  Serial.println("\n✓ Both sensors initialized successfully!");
  Serial.println("✓ I2C communication working properly");
  Serial.println("✓ Ready for BLE connection\n");
}

/* ===================== BLE INITIALIZATION ===================== */
void initBLE() {
  Serial.println("Initializing BLE...");
  
  // Initialize BLE Device with STEAMflow name
  BLEDevice::init("STEAMflow");

  // Create BLE Server
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  // Create BLE Service (STEAMflow custom UUID - optimized for low latency)
  BLEService* pService = pServer->createService(STEAMFLOW_SERVICE_UUID);

  // Create BLE Characteristic with NOTIFY property
  // Using NOTIFY (not INDICATE) for faster, unacknowledged updates
  pCharacteristic = pService->createCharacteristic(
    STEAMFLOW_CHAR_UUID,
    BLECharacteristic::PROPERTY_NOTIFY
  );
  
  // Add the CCCD descriptor (required for notifications)
  pCharacteristic->addDescriptor(new BLE2902());

  // Start the service
  pService->start();

  // Start advertising with optimized parameters
  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(STEAMFLOW_SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  pAdvertising->setMinPreferred(0x06);  // Faster connection intervals
  pAdvertising->setMaxPreferred(0x12);
  pAdvertising->start();

  Serial.println("BLE initialized and advertising!");
  Serial.println("Device Name: STEAMflow");
  Serial.println("Service UUID: 12340000-1234-1234-1234-123456789abc");
  Serial.println("Characteristic UUID: 12340001-1234-1234-1234-123456789abc");
  Serial.println("Optimized for: Low-latency real-time streaming");
}

/* ===================== SETUP ===================== */
void setup() {
  // Initialize Serial for debugging
  Serial.begin(115200);
  delay(500);
  Serial.println("\n\n========================================");
  Serial.println("ESP32 Dual TOF + BLE for STEAMflow App");
  Serial.println("========================================\n");

  // Initialize I2C with custom pins
  Wire.begin(SDA_PIN, SCL_PIN);
  // Start with 50kHz for maximum compatibility (slower = more reliable)
  // Can increase to 100000 or 400000 after confirming it works
  Wire.setClock(50000);
  Serial.println("I2C initialized (50kHz - maximum compatibility mode)");
  Serial.println("Note: If sensors work reliably, you can increase to 100kHz\n");

  // Initialize sensors
  initSensors();

  // Initialize BLE
  initBLE();

  Serial.println("\nSetup complete! Waiting for connection...\n");
}

/* ===================== MAIN LOOP ===================== */
void loop() {
  // Handle disconnection -> start advertising again
  if (!deviceConnected && oldDeviceConnected) {
    delay(500); // Give the BLE stack time to process
    pServer->startAdvertising(); // Restart advertising
    Serial.println("Restarting advertising...");
    oldDeviceConnected = deviceConnected;
  }
  
  // Handle connection
  if (deviceConnected && !oldDeviceConnected) {
    oldDeviceConnected = deviceConnected;
  }

  // Only send data if a client is connected
  if (deviceConnected && pCharacteristic != nullptr) {
    // Read both sensors as close together as possible for synchronization
    uint16_t distance1 = sensor1.read();
    uint16_t distance2 = sensor2.read();

    // Check for timeouts or errors
    // VL53L1X returns 0 or values > 4000mm on error
    if (sensor1.timeoutOccurred()) {
      Serial.println("Sensor 1 timeout!");
      distance1 = 8190; // Max value indicator
    }
    if (sensor2.timeoutOccurred()) {
      Serial.println("Sensor 2 timeout!");
      distance2 = 8190; // Max value indicator
    }

    // Create payload: "D1:xxx D2:yyy\n" (space-separated on ONE line)
    // Both values in millimeters as read from sensor
    // This ensures both values arrive together in the same notification
    char payload[40];
    int length = snprintf(payload, sizeof(payload), "D1:%u D2:%u\n", distance1, distance2);

    // Send notification to connected client
    // Using notify (not indicate) for fastest delivery without acknowledgment
    pCharacteristic->setValue((uint8_t*)payload, length);
    pCharacteristic->notify();

    // Debug output to Serial (optional - comment out for production)
    Serial.printf("Sent: D1:%u D2:%u mm\n", distance1, distance2);

    // Control update rate: 50 Hz (20ms delay) for TRUE real-time response
    // The sensors can measure continuously at ~50Hz with 20ms timing budget
    // This matches the sensor capability for maximum responsiveness
    // Perfect for real-time audio/tone generation in the app
    delay(20);
  } else {
    // Not connected, wait a bit longer to save power
    delay(100);
  }
}
