-- Everything you are likely to change lives here.
-- Restart the widget after editing:  ~/.config/conky/ha-energy/start.sh
return {
  -- Your Home Assistant sensors, power in W or kW (Developer tools > States).
  -- Use "" for anything you do not have; its circle is then left out.
  entities = {
    house   = "sensor.house_power",             -- without the heat pump, if you show that too
    pump    = "sensor.heat_pump_power",
    solar   = "sensor.solar_power",
    grid    = "sensor.grid_power",              -- + import, - export
    battery = "sensor.battery_power",           -- + charging, - discharging
    soc     = "sensor.battery_state_of_charge", -- %
    temp    = "sensor.battery_temperature",
  },

  labels = { solar = "Solar", house = "House", pump = "Heat pump", grid = "Grid", battery = "Battery" },

  -- Position: top_left, top_right, bottom_left, bottom_right, middle_middle, ...
  alignment = "top_right",
  gap_x = 40,
  gap_y = 60,
  monitor = 0,

  scale = 1.0,           -- 0.8 = smaller, 1.25 = larger
  opacity = 0.86,        -- background panel: 0 = invisible, 1 = solid
  font = "Inter",

  -- Page that opens when you click a card; "" = nothing
  open_url = "http://homeassistant.local:8123",

  poll_seconds = 5,      -- how often to ask Home Assistant
  frame_seconds = 0.1,   -- animation step; 0.2 uses about half the CPU
  min_watts = 15,        -- below this a flow counts as idle

  -- Battery temperature colours, same limits as the Home Assistant card
  temp_colors = {
    { below = 0,         color = 0x2196F3 },
    { below = 10,        color = 0x00BCD4 },
    { below = 35,        color = 0x4CAF50 },
    { below = 45,        color = 0xFFC107 },
    { below = 55,        color = 0xFF9800 },
    { below = math.huge, color = 0xF44336 },
  },
}
