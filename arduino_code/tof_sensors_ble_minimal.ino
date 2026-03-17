/*
 * ESP32 + Dual VL53L1X TOF Sensors + BLE (Production Version - No Debug Output)
 * For STEAMflow App - Optimized for Real-Time Performance
 */

#include <Wire.h>
#include <VL53L1X.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

#define SDA_PIN 21
#define SCL_PIN 22
#define XSHUT_1 25
#define XSHUT_2 26

#define STEAMFLOW_SERVICE_UUID "12340000-1234-1234-1234-123456789abc"
#define STEAMFLOW_CHAR_UUID    "12340001-1234-1234-1234-123456789abc"

VL53L1X sensor1;
VL53L1X sensor2;

BLECharacteristic* pCharacteristic = nullptr;
BLEServer* pServer = nullptr;
bool deviceConnected = false;
bool oldDeviceConnected = false;

class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* pServer) override { deviceConnected = true; }
  void onDisconnect(BLEServer* pServer) override { deviceConnected = false; }
};

void initSensors() {
  pinMode(XSHUT_1, OUTPUT);
  pinMode(XSHUT_2, OUTPUT);
  digitalWrite(XSHUT_1, LOW);
  digitalWrite(XSHUT_2, LOW);
  delay(100);

  digitalWrite(XSHUT_1, HIGH);
  delay(150);
  sensor1.setTimeout(500);
  if (!sensor1.init()) while (1) delay(1000);
  sensor1.setAddress(0x30);
  sensor1.setDistanceMode(VL53L1X::Long);
  sensor1.setMeasurementTimingBudget(20000);
  sensor1.startContinuous(20);

  digitalWrite(XSHUT_2, HIGH);
  delay(150);
  sensor2.setTimeout(500);
  if (!sensor2.init()) while (1) delay(1000);
  sensor2.setAddress(0x31);
  sensor2.setDistanceMode(VL53L1X::Long);
  sensor2.setMeasurementTimingBudget(20000);
  sensor2.startContinuous(20);
}

void initBLE() {
  BLEDevice::init("STEAMflow");
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());
  BLEService* pService = pServer->createService(STEAMFLOW_SERVICE_UUID);
  pCharacteristic = pService->createCharacteristic(STEAMFLOW_CHAR_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  pCharacteristic->addDescriptor(new BLE2902());
  pService->start();
  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(STEAMFLOW_SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  pAdvertising->setMinPreferred(0x06);
  pAdvertising->setMaxPreferred(0x12);
  pAdvertising->start();
}

void setup() {
  Wire.begin(SDA_PIN, SCL_PIN);
  Wire.setClock(100000);
  initSensors();
  initBLE();
}

void loop() {
  if (!deviceConnected && oldDeviceConnected) {
    delay(500);
    pServer->startAdvertising();
    oldDeviceConnected = deviceConnected;
  }
  if (deviceConnected && !oldDeviceConnected) {
    oldDeviceConnected = deviceConnected;
  }

  if (deviceConnected && pCharacteristic != nullptr) {
    uint16_t d1 = sensor1.read();
    uint16_t d2 = sensor2.read();
    if (sensor1.timeoutOccurred()) d1 = 8190;
    if (sensor2.timeoutOccurred()) d2 = 8190;
    
    char payload[40];
    int len = snprintf(payload, sizeof(payload), "D1:%u D2:%u\n", d1, d2);
    pCharacteristic->setValue((uint8_t*)payload, len);
    pCharacteristic->notify();
    
    delay(20);
  } else {
    delay(100);
  }
}
