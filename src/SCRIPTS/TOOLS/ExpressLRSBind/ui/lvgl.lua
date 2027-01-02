---- #########################################################################
---- # Bind tool UI for colour LVGL radios                                   #
---- #########################################################################

local deps = ...

local App = deps.App
local crsf = deps.crsf
local msp = deps.msp

local Theme = loadScript("/SCRIPTS/ELRS/ui/lvgl/theme.lua")()
local Dialogs = loadScript("/SCRIPTS/ELRS/ui/lvgl/dialogs.lua")(Theme)

local UI = {
  -- App.rev the page was built for
  builtRev = nil,
  dialogBuilt = false,
}

local function exitTool()
  App.shouldExit = true
end

local function isSetEnabled()
  return App.isTargetReachableOrBoth() and App.phrase ~= ""
end

local function isRxSelected()
  return App.target == App.TARGET_RX
end

local function isRxSelectedConnected()
  return App.target == App.TARGET_RX and crsf.hasTelemetry
end

local function isRxSelectedDisconnected()
  return App.target == App.TARGET_RX and not crsf.hasTelemetry
end

local FULL_W = lvgl.PERCENT_SIZE + 100
-- Narrow screens put the controls under their title
local NARROW = LCD_W < 400

local function settingRow(card, title, children)
  if NARROW then
    card:label({ text = title, color = COLOR_THEME_PRIMARY1 })
    card:box({
      w = FULL_W,
      flexFlow = lvgl.FLOW_ROW,
      flexPad = lvgl.PAD_MEDIUM,
      align = LEFT,
      children = children,
    })
  else
    Theme.row(card, title, children, nil, 24)
  end
end

local function buildUi()
  lvgl.clear()

  local pg = lvgl.page({
    title = "ExpressLRS Bind Tool",
    subtitle = App.uidLine,
    back = exitTool,
  })

  local col = pg:box({
    w = FULL_W,
    flexFlow = lvgl.FLOW_COLUMN,
    flexPad = lvgl.PAD_SMALL,
    borderPad = lvgl.PAD_SMALL,
  })
  local card = Theme.card(col)

  settingRow(card, "Bind phrase", {
    {
      type = lvgl.TEXT_EDIT,
      w = NARROW and lvgl.PERCENT_SIZE + 80 or 250 * lvgl.LCD_SCALE,
      value = App.phrase,
      -- Must fit one un-chunked MSP_WRITE frame
      length = msp.CONST.PHRASE_MAX,
      set = function(v)
        App.phrase = v
      end,
      active = App.isTargetReachableOrBoth,
    },
    Theme.primary({
      type = lvgl.BUTTON,
      text = "Set",
      press = App.sendSet,
      active = isSetEnabled,
    }),
  })

  settingRow(card, "Target", {
    {
      type = lvgl.CHOICE,
      title = "Select Target",
      values = { "Transmitter", "Receiver", "Both" },
      get = function()
        return App.target
      end,
      set = function(n)
        App.target = n
      end,
    },
    Theme.rounded({
      type = lvgl.BUTTON,
      text = "Request UID",
      press = App.startUidRequest,
      active = App.isTargetReachable,
    }),
    Theme.rounded({
      type = lvgl.BUTTON,
      text = "Unbind",
      press = App.sendUnbind,
      visible = isRxSelected,
      active = isRxSelectedConnected,
    }),
  })

  -- Shares its slot with the history, never both visible
  local disconnected = Theme.card(col, isRxSelectedDisconnected)
  disconnected:label({ color = COLOR_THEME_PRIMARY1, text = "No receiver connected." })
  disconnected:label({
    w = FULL_W,
    font = SMLSIZE,
    color = Theme.SUB,
    text = "Use Bind to set bindphrase if RX in bind mode",
  })
  disconnected:box({
    w = FULL_W,
    flexFlow = lvgl.FLOW_ROW,
    borderPad = lvgl.PAD_OUTLINE,
    children = { Theme.primary({ type = lvgl.BUTTON, w = FULL_W, text = "Bind", press = App.sendBind }) },
  })

  local history = Theme.card(col, function()
    return App.history.items[1] ~= nil and App.isTargetReachableOrBoth()
  end)
  history:label({ font = BOLD, color = COLOR_THEME_PRIMARY1, text = "Bind Phrase History" })
  for i = 1, App.history.MAX do
    local row = history:box({
      w = FULL_W,
      flexFlow = lvgl.FLOW_ROW,
      flexPad = lvgl.PAD_MEDIUM,
      borderPad = lvgl.PAD_OUTLINE,
      align = LEFT,
      visible = function()
        return App.history.items[i] ~= nil
      end,
    })
    row:button(Theme.rounded({
      w = lvgl.PERCENT_SIZE + 84,
      text = function()
        return App.history.items[i] or ""
      end,
      press = function()
        App.useHistory(i)
      end,
    }))
    row:button(Theme.rounded({
      w = lvgl.PERCENT_SIZE + 13,
      text = "X",
      textColor = COLOR_THEME_WARNING,
      press = function()
        App.removeHistory(i)
      end,
    }))
  end
end

function UI.init()
  Theme.apply()
end

function UI.preCheck(_event)
  if deps.versionOk and App.checkCrsfModule() then
    return nil
  end
  if not UI.dialogBuilt then
    if deps.versionOk then
      Dialogs.showNoModule(exitTool)
    else
      Dialogs.showVersionRequired(deps.requiredVersions, exitTool)
    end
    UI.dialogBuilt = true
  end
  if App.shouldExit then
    return 2
  end
  return 0
end

-- TEXT_EDIT's value is a build-time snapshot; rebuild on App.rev
function UI.render(_event, _touchState)
  if UI.builtRev ~= App.rev then
    buildUi()
    UI.builtRev = App.rev
  end
end

return UI
