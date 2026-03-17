/*
 * ESP32 + Dual HC-SR04 Ultrasonic Sensors + BLE for STEAMflow App
 * 
 * Hardware:
 * - ESP32 Dev Module
 * - 2x HC-SR04 Ultrasonic Distance Sensors
 * 
 * BLE Configuration:
 * - Device Name: STEAMflow
 * - Service UUID: 12340000-1234-1234-1234-123456789abc
 * - Characteristic UUID: 12340001-1234-1234-1234-123456789abc
 * 
 * Wiring:
 * -------
 * Sensor 1 (Left):
 *   VCC   → ESP32 5V (or 3.3V if your sensor supports it)
 *   GND   → ESP32 GND
 *   TRIG  → ESP32 GPIO25
 *   ECHO  → ESP32 GPIO26
 * 
 * Sensor 2 (Right):
 *   VCC   → ESP32 5V (or 3.3V if your sensor supports it)
 *   GND   → ESP32 GND
 *   TRIG  → ESP32 GPIO32
 *   ECHO  → ESP32 GPIO33
 * 
 * Data Format: "D1:xxx D2:yyy\n" where xxx and yyy are distances in millimeters
 * 
 * Features:
 * - Real-time distance measurement (50 Hz)
 * - BLE streaming to STEAMflow app
 * - Range: 2cm to 400cm per sensor
 * - Auto-reconnect on disconnect
 */

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

/* ===================== ULTRASONIC SENSOR PINS ===================== */
// Sensor 1 (Left)
#define TRIG_1 25
#define ECHO_1 26

// Sensor 2 (Right)
#define TRIG_2 32
#define ECHO_2 33

/* ===================== BLE UUIDs (STEAMflow Custom) ===================== */
#define STEAMFLOW_SERVICE_UUID "12340000-1234-1234-1234-123456789abc"
#define STEAMFLOW_CHAR_UUID    "12340001-1234-1234-1234-123456789abc"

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

/* ===================== ULTRASONIC MEASUREMENT FUNCTION ===================== */
long measureDistance(int trigPin, int echoPin) {
  // Send 10us pulse to trigger
  digitalWrite(trigPin, LOW);
  delayMicroseconds(2);
  digitalWrite(trigPin, HIGH);
  delayMicroseconds(10);
  digitalWrite(trigPin, LOW);
  
  // Read echo pulse
  // Timeout after 30ms (max distance ~5m)
  long duration = pulseIn(echoPin, HIGH, 30000);
  
  // Calculate distance in millimeters
  // Speed of sound: 343 m/s = 0.343 mm/us
  // Distance = (duration / 2) * 0.343
  // Simplified: distance_mm = duration * 0.343 / 2 ≈ duration / 5.82
  long distance_mm = duration * 343 / 2000; // More accurate calculation
  
  // Return distance in mm (limit to reasonable range: 20mm to 4000mm)
  if (distance_mm < 20 || distance_mm > 4000) {
    return 0; // Out of range
  }
  
  return distance_mm;
}

/* ===================== SENSOR INITIALIZATION ===================== */
void initSensors() {
  Serial.println("Initializing ultrasonic sensors...");
  
  // Configure pins for Sensor 1
  pinMode(TRIG_1, OUTPUT);
  pinMode(ECHO_1, INPUT);
  digitalWrite(TRIG_1, LOW);
  
  // Configure pins for Sensor 2
  pinMode(TRIG_2, OUTPUT);
  pinMode(ECHO_2, INPUT);
  digitalWrite(TRIG_2, LOW);
  
  delay(100);
  
  // Test Sensor 1
  Serial.print("Testing Sensor 1 (TRIG=GPIO25, ECHO=GPIO26)... ");
  long test1 = measureDistance(TRIG_1, ECHO_1);
  if (test1 == 0) {
    Serial.println("WARNING: No response (check wiring)");
  } else {
    Serial.print("OK (");
    Serial.print(test1);
    Serial.println("mm)");
  }
  
  delay(50);
  
  // Test Sensor 2
  Serial.print("Testing Sensor 2 (TRIG=GPIO32, ECHO=GPIO33)... ");
  long test2 = measureDistance(TRIG_2, ECHO_2);
  if (test2 == 0) {
    Serial.println("WARNING: No response (check wiring)");
  } else {
    Serial.print("OK (");
    Serial.print(test2);
    Serial.println("mm)");
  }
  
  Serial.println("\n✓ Ultrasonic sensors initialized!");
  Serial.println("✓ Range: 2cm to 400cm per sensor\n");
}

/* ===================== BLE INITIALIZATION ===================== */
void initBLE() {
  Serial.println("Initializing BLE...");
  
  BLEDevice::init("STEAMflow");
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());
  
  BLEService* pService = pServer->createService(STEAMFLOW_SERVICE_UUID);
  
  pCharacteristic = pService->createCharacteristic(
    STEAMFLOW_CHAR_UUID,
    BLECharacteristic::PROPERTY_NOTIFY
  );
  
  pCharacteristic->addDescriptor(new BLE2902());
  pService->start();
  
  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(STEAMFLOW_SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  pAdvertising->setMinPreferred(0x06);
  pAdvertising->setMaxPreferred(0x12);
  pAdvertising->start();
  
  Serial.println("BLE initialized and advertising!");
  Serial.println("Device Name: STEAMflow");
  Serial.println("Service UUID: 12340000-1234-1234-1234-123456789abc");
  Serial.println("Characteristic UUID: 12340001-1234-1234-1234-123456789abc");
}

/* ===================== SETUP ===================== */
void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println("\n\n========================================");
  Serial.println("ESP32 Dual Ultrasonic + BLE for STEAMflow");
  Serial.println("========================================\n");
  
  initSensors();
  initBLE();
  
  Serial.println("\nSetup complete! Waiting for connection...\n");
}

/* ===================== MAIN LOOP ===================== */
void loop() {
  // Handle disconnection -> start advertising again
  if (!deviceConnected && oldDeviceConnected) {
    delay(500);
    pServer->startAdvertising();
    Serial.println("Restarting advertising...");
    oldDeviceConnected = deviceConnected;
  }
  
  if (deviceConnected && !oldDeviceConnected) {
    oldDeviceConnected = deviceConnected;
  }

  // Only send data if a client is connected
  if (deviceConnected && pCharacteristic != nullptr) {
    // Measure both sensors
    long distance1 = measureDistance(TRIG_1, ECHO_1);
    delay(10); // Small delay between measurements to avoid interference
    long distance2 = measureDistance(TRIG_2, ECHO_2);
    
    // Handle out of range (return safe max value)
    if (distance1 == 0) distance1 = 4000;
    if (distance2 == 0) distance2 = 4000;
    
    // Create payload: "D1:xxx D2:yyy\n"
    char payload[40];
    int length = snprintf(payload, sizeof(payload), "D1:%ld D2:%ld\n", distance1, distance2);
    
    // Send via BLE
    pCharacteristic->setValue((uint8_t*)payload, length);
    pCharacteristic->notify();
    
    // Debug output
    Serial.printf("Sent: D1:%ld D2:%ld mm\n", distance1, distance2);
    
    // Update rate: ~50 Hz (20ms delay)
    // Note: Each measurement takes ~2-3ms, so total cycle is ~25ms
    delay(20);
  } else {
    delay(100);
  }
}
