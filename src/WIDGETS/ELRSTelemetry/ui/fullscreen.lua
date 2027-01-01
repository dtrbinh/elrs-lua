---------------------------------------------------------------------------
-- ELRS Telemetry Widget - Full-Screen Page                              --
-- Built on entry only; values refresh via callbacks.                    --
---------------------------------------------------------------------------

local Telemetry, Display, Theme = ...

local FullScreenUI = {}

-- Narrower labels on portrait.
local LABEL_PCT = (LCD_W < LCD_H) and 42 or 50

-- X-band paths, by antenna number
local BANDS = { "SubG", "2.4" }

-- "--" while the link is down.
local function whenConnected(fn)
  return function()
    if not Telemetry.isConnected() then
      return "--"
    end
    return fn()
  end
end

local ROW_H = math.floor(25 * lvgl.LCD_SCALE)

local function createDisplayRow(card, label, valueFn, colorFn)
  local y = Theme.centerY(ROW_H)
  card:box({
    w = lvgl.PERCENT_SIZE + 100,
    h = ROW_H,
    children = {
      { type = lvgl.LABEL, y = y, text = label, color = COLOR_THEME_PRIMARY1, w = lvgl.PERCENT_SIZE + LABEL_PCT },
      {
        type = lvgl.LABEL,
        x = lvgl.PERCENT_SIZE + LABEL_PCT,
        y = y,
        text = valueFn,
        color = colorFn or COLOR_THEME_SECONDARY1,
        w = lvgl.PERCENT_SIZE + (100 - LABEL_PCT),
      },
    },
  })
end

function FullScreenUI.build()
  lvgl.clear()

  local pg = lvgl.page({
    title = "ExpressLRS",
    subtitle = Display.pageSubtitle,
    back = function()
      lvgl.exitFullScreen()
    end,
  })

  -- Rebuilt on re-entry, so checking once is enough.
  if not Telemetry.hasModule() then
    Theme.noModulePage(pg)
    return
  end

  local column = Theme.column(pg)

  column:build({
    {
      type = lvgl.LABEL,
      font = BOLD,
      color = COLOR_THEME_WARNING,
      text = "Model Mismatch - RC commands not sent",
      visible = Display.isMismatch,
    },
  })

  local card = Theme.section(column, "Link Status")

  createDisplayRow(card, "RF Mode", Display.rfModeText)

  createDisplayRow(card, "Link Quality", Display.lqValueText)

  createDisplayRow(
    card,
    "RSSI",
    whenConnected(function()
      local rssi1 = Telemetry.link.rssi1
      if rssi1 == nil then
        return "--"
      end
      if Telemetry.isXband() then
        return table.concat({
          BANDS[1],
          " ",
          tostring(rssi1),
          " / ",
          BANDS[2],
          " ",
          tostring(Telemetry.link.rssi2),
          " dBm",
        })
      end
      if Telemetry.hasDiversity() then
        return table.concat({ tostring(rssi1), " / ", tostring(Telemetry.link.rssi2), " dBm" })
      end
      return table.concat({ tostring(rssi1), " dBm" })
    end)
  )

  createDisplayRow(
    card,
    "SNR",
    whenConnected(function()
      local rsnr = Telemetry.link.rsnr
      if rsnr == nil then
        return "--"
      end
      if not Telemetry.hasSnr() then
        return "n/a" -- FLRC: the sensor is a permanent 0, not a reading
      end
      return table.concat({ tostring(rsnr), " dB" })
    end)
  )

  createDisplayRow(
    card,
    function()
      return Telemetry.isXband() and "Active Band" or "Active Antenna"
    end,
    whenConnected(function()
      if not Telemetry.hasDiversity() then
        return "N/A"
      end
      if Telemetry.isXband() then
        return BANDS[Telemetry.activeAnt()]
      end
      return "Ant " .. Telemetry.activeAnt()
    end)
  )

  createDisplayRow(
    card,
    "Sensitivity",
    whenConnected(function()
      local sens = Telemetry.link.sens
      if sens == nil then
        return "--"
      end
      return table.concat({ tostring(sens), " dBm @ ", Display.rfModeText() })
    end)
  )

  createDisplayRow(
    card,
    "Link Margin",
    whenConnected(function()
      local db = Telemetry.marginDb()
      if db == nil then
        return "--"
      end
      return string.format("%+d dB", db)
    end),
    Display.detailColor
  )

  card = Theme.section(column, "Power")

  createDisplayRow(
    card,
    "TX Power",
    whenConnected(function()
      local tpwr = Telemetry.link.tpwr
      if tpwr == nil then
        return "--"
      end
      return table.concat({ tostring(tpwr), " mW" })
    end)
  )

  card = Theme.section(column, "Flight Controller")

  createDisplayRow(card, "Battery", Display.batteryTextVerbose)

  createDisplayRow(card, "Current", function()
    local curr = Telemetry.link.curr
    if curr == nil or curr <= 0 then
      return "--"
    end
    return string.format("%.2f A", curr)
  end)

  createDisplayRow(card, "Flight Mode", function()
    local fm = Telemetry.link.fm
    if fm == nil or fm == 0 then
      return "--"
    end
    return tostring(fm)
  end)

  card = Theme.section(column, "GPS")

  createDisplayRow(
    card,
    "Satellites",
    whenConnected(function()
      local sats = Telemetry.link.sats
      if sats == nil then
        return "--"
      end
      return tostring(sats)
    end)
  )

  createDisplayRow(
    card,
    "Speed",
    whenConnected(function()
      local gspd = Telemetry.link.gspd
      if gspd == nil then
        return "--"
      end
      return string.format("%.1f", gspd)
    end)
  )

  createDisplayRow(
    card,
    "Altitude",
    whenConnected(function()
      local alt = Telemetry.link.alt
      if alt == nil then
        return "--"
      end
      return tostring(alt)
    end)
  )

  -- Last known position survives link loss.
  createDisplayRow(card, "Latitude", function()
    if Telemetry.gps == nil then
      return "--"
    end
    return tostring(Telemetry.gps.lat)
  end)

  createDisplayRow(card, "Longitude", function()
    if Telemetry.gps == nil then
      return "--"
    end
    return tostring(Telemetry.gps.lon)
  end)
end

return FullScreenUI
