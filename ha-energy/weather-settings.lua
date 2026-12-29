-- Settings for the weather and rain card.
-- Restart the widget after editing:  ~/.config/conky/ha-energy/start.sh
return {
  show = true,             -- false hides this card
  gap = 16,                -- space above this card
  refresh_minutes = 5,
  hide_dry_graph = true,   -- shrink the rain graph to one line when it stays dry

  -- The rain graph uses Buienalarm and Buienradar sensors (Netherlands and Belgium).
  -- Use "" for sensors you do not have.
  entities = {
    weather    = "weather.forecast_home",
    sun        = "sun.sun",
    buienalarm = "sensor.weather_buienalarm_hours",
    buienradar = "sensor.weather_buienradar_hours",
  },

  buienalarm_color = 0x03AAF4,
  buienradar_color = 0xADD8E6,

  rain_from = 0.1,         -- mm/h that counts as rain
  levels = {               -- guide lines in the rain graph, mm/h
    { at = 0.4, name = "Light" },
    { at = 2,   name = "Moderate" },
    { at = 5,   name = "Heavy" },
  },

  -- All words on the card, in case you want them in another language
  labels = {
    today = "Today", feels = "Feels",
    raining = "Raining, dry from about %s", raining_on = "Rain for the next %d hours",
    rain_from = "Rain from about %s", dry = "Dry for the next %d hours",
    no_rain_data = "No rain data",
  },
  days = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" },
  compass = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" },
  conditions = {
    ["clear-night"] = "Clear", ["cloudy"] = "Cloudy", ["fog"] = "Fog", ["hail"] = "Hail",
    ["lightning"] = "Thunder", ["lightning-rainy"] = "Thunderstorm",
    ["partlycloudy"] = "Partly cloudy", ["pouring"] = "Pouring", ["rainy"] = "Rainy",
    ["snowy"] = "Snowy", ["snowy-rainy"] = "Sleet", ["sunny"] = "Sunny",
    ["windy"] = "Windy", ["windy-variant"] = "Windy", ["exceptional"] = "Exceptional",
  },
}
