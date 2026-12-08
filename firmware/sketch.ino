#include <DHT.h>
#include <ArduinoJson.h>

// --- Pin Definitions (Section 4.3.1) ---
#define DHTPIN 32
#define DHTTYPE DHT22
#define MQ135_PIN 33
#define PIR_PIN 25

DHT dht(DHTPIN, DHTTYPE);

void setup() {
  Serial.begin(115200);
  dht.begin();
  pinMode(PIR_PIN, INPUT);
  analogReadResolution(12);
  Serial.println("{\"status\":\"Edge Node Initialized\"}");
}

void loop() {
  float humidity = dht.readHumidity();
  float temperature = dht.readTemperature();

  if (isnan(humidity) || isnan(temperature)) {
    Serial.println("{\"error\":\"Failed to read from DHT sensor\"}");
    delay(2000);
    return;
  }

  int occupancy = digitalRead(PIR_PIN);
  int rawADC = analogRead(MQ135_PIN);
  float voltage = (rawADC / 4095.0) * 3.3;
  float co2_ppm = map(rawADC, 0, 4095, 400, 2500);

  // Emulated PZEM-004T single-phase 240V HVAC circuit
  float pzem_voltage = random(2380, 2420) / 10.0;
  float pzem_current = random(120, 155) / 10.0;
  float pzem_power_w = pzem_voltage * pzem_current;

  StaticJsonDocument<384> doc;
  doc["building_id"] = "Bangunan_Setia_1";
  doc["zone_id"] = "Zone_01";
  doc["temperature"] = round(temperature * 100.0) / 100.0;
  doc["humidity"] = round(humidity * 100.0) / 100.0;
  doc["co2_level"] = co2_ppm;
  doc["occupancy"] = (occupancy == HIGH) ? 1 : 0;
  doc["active_load_kw"] = round((pzem_power_w / 1000.0) * 100.0) / 100.0;
  doc["hvac_voltage_v"] = pzem_voltage;
  doc["hvac_current_a"] = pzem_current;
  doc["hvac_power_w"] = pzem_power_w;

  serializeJson(doc, Serial);
  Serial.println();
  delay(2000);
}
