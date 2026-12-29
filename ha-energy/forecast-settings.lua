-- Settings for the price and solar card.
-- Restart the widget after editing:  ~/.config/conky/ha-energy/start.sh
return {
  show = true,           -- false hides this card

  -- Made for the Zonneplan ONE and Solcast PV Forecast integrations. Use "" to leave one out.
  entities = {
    price          = "sensor.zonneplan_current_hourly_electricity_tariff",
    solar_today    = "sensor.solcast_pv_forecast_forecast_today",
    solar_tomorrow = "sensor.solcast_pv_forecast_forecast_tomorrow",
  },

  labels = {
    price = "Price now", today = "Solar today", tomorrow = "Solar tomorrow",
    day1 = "Today", day2 = "Tomorrow", waiting = "Prices not in yet",
  },

  -- Bar colour from this price (€/kWh) upwards
  price_colors = {
    { from = -math.huge, color = 0x2ECC71 },
    { from = 0.40,       color = 0xF39C12 },
    { from = 0.70,       color = 0xE74C3C },
  },
  solar_color = 0xF1C40F,
  now_color   = 0x3498DB,

  gap = 16,              -- space between the two cards
  refresh_minutes = 10,
}
