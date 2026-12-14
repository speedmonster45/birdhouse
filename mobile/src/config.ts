// Must match firmware/include/config.h and backend/.env
export const CONFIG = {
  API_BASE: "http://192.168.1.50:8000",
  API_KEY: "dev-feeder-key",
  DEFAULT_DEVICE_ID: "feeder-01",

  BLE_NAME_PREFIX: "AvianLens-",
  BLE_SERVICE_UUID: "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60",
  BLE_CHAR_CONFIG_UUID: "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60",
  BLE_CHAR_STATUS_UUID: "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60",
  BLE_POP_PIN: "BIRD-2026",
};
