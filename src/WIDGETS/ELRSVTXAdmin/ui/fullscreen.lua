---------------------------------------------------------------------------
-- Full-Screen Editor                                                    --
-- Loaded via loadScript() from ELRSVTXAdmin/loadable.lua with           --
-- (VTXAdmin, PresetsStorage); returns the FullScreenUI table.           --
-- Built once per entry and never rebuilt, so focus and scroll survive.  --
-- Values refresh through get(); numberEdit re-polls only on 2.12.1+,    --
-- older firmware catches up on the next entry.                          --
---------------------------------------------------------------------------

local VTXAdmin, PresetsStorage, Theme = ...

local FullScreenUI = {}

-- ============================================================================
-- Row helpers
-- ============================================================================

local LABEL_PCT = (LCD_W < LCD_H) and 42 or 50

local COLLECTION_VALUES = {}
for i = 1, PresetsStorage.COLLECTION_COUNT do
  COLLECTION_VALUES[i] = table.concat({ "Collection ", i })
end

local function createRow(card, label, hint, visibleFn)
  local ctrl = Theme.row(card, label, nil, visibleFn, LABEL_PCT)
  if hint then
    card:label({ text = hint, color = Theme.SUB, font = SMLSIZE, w = lvgl.PERCENT_SIZE + 100 })
  end
  return ctrl
end

local function createChoiceRow(card, label, values, getFn, setFn, hint)
  local ctrl = createRow(card, label, hint)
  ctrl:choice({
    title = label,
    values = values,
    get = getFn,
    set = setFn,
  })
end

local function createNumberRow(card, label, min, max, getFn, setFn, editedFn, displayFn, visibleFn)
  local ctrl = createRow(card, label, nil, visibleFn)
  ctrl:numberEdit({
    min = min,
    max = max,
    get = getFn,
    set = setFn,
    edited = editedFn,
    display = displayFn,
  })
end

local function createToggleRow(card, label, getFn, setFn, visibleFn, hint)
  local ctrl = createRow(card, label, hint, visibleFn)
  ctrl:toggle({
    get = getFn,
    set = setFn,
  })
end

local function createSourceRow(card, label, getFn, setFn, filter, hint)
  local ctrl = createRow(card, label, hint)
  ctrl:source({
    get = getFn,
    set = setFn,
    filter = filter,
  })
end

-- ============================================================================
-- Full-screen layout
-- ============================================================================

function FullScreenUI.build()
  lvgl.clear()

  local d = VTXAdmin.desired

  local pg = lvgl.page({
    title = "ExpressLRS",
    subtitle = function()
      if VTXAdmin.isActive() then
        return "VTX Administrator"
      end
      return VTXAdmin.statusText
    end,
    back = function()
      lvgl.exitFullScreen()
    end,
  })

  if not VTXAdmin.hasModule() then
    Theme.noModulePage(pg)
    return
  end

  local column = Theme.column(pg)

  local card = Theme.section(column, "VTX Settings")

  -- ExpressLRS hides channel, power and pit mode while the band is Disabled
  local function enabled()
    return d.band > 0
  end

  createChoiceRow(card, "Band/Enable", { "Disabled", "A", "B", "E", "F", "R", "L" }, function()
    return d.band + 1
  end, function(idx)
    d.band = idx - 1
    VTXAdmin.writeConfig()
  end)

  createNumberRow(card, "Channel", 1, 8, function()
    return d.channel
  end, function(v)
    d.channel = v
  end, function(v)
    d.channel = v
    VTXAdmin.writeConfig()
  end, nil, enabled)

  createNumberRow(card, "Power Level", 0, 8, function()
    return d.power
  end, function(v)
    d.power = v
  end, function(v)
    d.power = v
    VTXAdmin.writeConfig()
  end, function(v)
    return v == 0 and "-" or tostring(v)
  end, enabled)

  -- ...and pit mode while power is "-"
  createToggleRow(card, "Pitmode", function()
    return d.pitmode
  end, function(v)
    d.pitmode = v
    VTXAdmin.writeConfig()
  end, function()
    return enabled() and d.power > 0
  end)

  column:button(Theme.primary({
    text = function()
      if VTXAdmin.isSending() then
        return "Sending..."
      end
      return "Send VTx"
    end,
    w = lvgl.PERCENT_SIZE + 100,
    press = function()
      VTXAdmin.writeConfig()
      VTXAdmin.pushToVtx()
    end,
    active = function()
      return VTXAdmin.isReady()
    end,
  }))

  card = Theme.section(column, "6POS Quick Change")

  createToggleRow(card, "Enabled", function()
    return PresetsStorage.enabled and 1 or 0
  end, function(v)
    PresetsStorage.enabled = (v == 1)
    PresetsStorage.save()
  end)

  createSourceRow(card, "Source", function()
    return PresetsStorage.source
  end, function(v)
    PresetsStorage.source = v or 0
    PresetsStorage.save()
  end, lvgl.SRC_STICK + lvgl.SRC_POT + lvgl.SRC_SWITCH)

  createToggleRow(
    card,
    "Apply at Startup",
    function()
      return PresetsStorage.applyOnStart and 1 or 0
    end,
    function(v)
      PresetsStorage.applyOnStart = (v == 1)
      PresetsStorage.save()
    end,
    nil,
    "Apply the current 6POS preset to the VTX when the model loads. Leave off if your 6POS resets to position 1 at power-on."
  )

  createToggleRow(card, "Auto Push to VTX", function()
    return PresetsStorage.autoPushVtx and 1 or 0
  end, function(v)
    PresetsStorage.autoPushVtx = (v == 1)
    PresetsStorage.save()
  end, nil, "Send to the VTX as soon as the 6POS position changes. When off, use the trigger below.")

  createSourceRow(
    card,
    "Send VTx Trigger",
    function()
      return PresetsStorage.pushSource
    end,
    function(v)
      PresetsStorage.pushSource = v or 0
      PresetsStorage.save()
    end,
    lvgl.SRC_STICK + lvgl.SRC_POT + lvgl.SRC_SWITCH,
    "Assign a switch or button to manually push the current VTX config to the receiver."
  )

  card = Theme.section(column, "Presets")

  createChoiceRow(card, "Collection", COLLECTION_VALUES, function()
    return PresetsStorage.collection
  end, function(idx)
    PresetsStorage.selectCollection(idx)
  end, "Assign a Band and Channel to each 6POS switch position. Switching collection swaps all six.")

  local bandValues = { "--", "A", "B", "E", "F", "R", "L" }
  for i = 1, 6 do
    local idx = i
    local ctrl = createRow(card, table.concat({ "Preset ", idx }))

    ctrl:choice({
      values = bandValues,
      get = function()
        return PresetsStorage.items[idx].band + 1
      end,
      set = function(v)
        PresetsStorage.items[idx].band = v - 1
        PresetsStorage.save()
      end,
    })

    ctrl:numberEdit({
      min = 1,
      max = 8,
      get = function()
        return PresetsStorage.items[idx].channel
      end,
      set = function(v)
        PresetsStorage.items[idx].channel = v
        PresetsStorage.save()
      end,
      visible = function()
        return PresetsStorage.items[idx].band > 0
      end,
    })
  end
end

return FullScreenUI
