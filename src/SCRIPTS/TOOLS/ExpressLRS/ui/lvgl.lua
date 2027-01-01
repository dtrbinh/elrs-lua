---- #########################################################################
---- # LVGL UI: Color LCD rendering, dialogs, command pages               #
---- # For color LCD radios with EdgeTX 2.12.1+ LVGL support              #
---- #########################################################################

local deps = ...

local App = deps.App
local Navigation = deps.Navigation
local session = deps.session
local crsf = deps.crsf
local VERSION = deps.VERSION

local Theme = loadScript("/SCRIPTS/ELRS/ui/lvgl/theme.lua")()
local Dialogs = loadScript("/SCRIPTS/ELRS/ui/lvgl/dialogs.lua")(Theme)

local UI = {
  currentPage = nil,
  uiBuilt = false,
  folderWasReady = false,
  waiting = false, -- the "Waiting for module" page is up
  appearance = false, -- the Appearance page covers the current folder
  nextScroll = nil, -- position for the next build; nil keeps the current one

  -- Page kind shown; rebuild only when it changes
  warningDismissedAt = nil,
  warningDialog = nil,
  commandDialog = nil,
  commandPage = nil,
}

local ModelMismatchDialog = {}

function ModelMismatchDialog.show(onContinue, onExit)
  local dg = lvgl.dialog({
    title = "Model Mismatch",
    flexFlow = lvgl.FLOW_COLUMN,
    flexPad = lvgl.PAD_SMALL,
  })

  dg:build({
    {
      type = lvgl.BOX,
      x = 10,
      flexFlow = lvgl.FLOW_COLUMN,
      flexPad = lvgl.PAD_SMALL,
      children = {
        { type = lvgl.LABEL, text = "Receiver connected but Model ID doesn't match." },
        { type = lvgl.LABEL, text = "RC commands are blocked until resolved." },
        { type = lvgl.LABEL, text = "Toggle the Model Match setting to" },
        { type = lvgl.LABEL, text = "re-sync, or change the EdgeTX model." },
      },
    },
    {
      type = lvgl.BOX,
      w = lvgl.PERCENT_SIZE + 100,
      flexFlow = lvgl.FLOW_ROW,
      flexPad = lvgl.PAD_SMALL,
      children = {
        Theme.primary({
          type = lvgl.BUTTON,
          w = lvgl.PERCENT_SIZE + 48,
          text = "Continue",
          press = function()
            dg:close()
            onContinue()
          end,
        }),
        Theme.rounded({
          type = lvgl.BUTTON,
          w = lvgl.PERCENT_SIZE + 48,
          text = "Exit to Change Model",
          press = function()
            dg:close()
            onExit()
          end,
        }),
      },
    },
  })

  return dg
end

local function exitTool()
  App.shouldExit = true
end

local CommandPage = {}
local spinnerAngle = 0
local FULL_W = lvgl.PERCENT_SIZE + 100
local SCALE = lvgl.LCD_SCALE

local function spacer(h)
  return { type = lvgl.RECTANGLE, w = FULL_W, h = h, thickness = 0 }
end

local function centeredLabel(text, font, color)
  return {
    type = lvgl.LABEL,
    w = FULL_W,
    align = CENTER,
    font = font,
    color = color or COLOR_THEME_PRIMARY1,
    text = text,
  }
end

local function createSpinner(parent)
  parent
    :box({
      flexFlow = lvgl.FLOW_ROW,
      w = FULL_W,
      align = CENTER,
    })
    :arc({
      radius = math.floor(23 * SCALE),
      thickness = math.floor(5 * SCALE),
      rounded = true,
      color = COLOR_THEME_FOCUS,
      startAngle = function()
        spinnerAngle = (spinnerAngle + 8) % 360
        return spinnerAngle
      end,
      endAngle = function()
        return spinnerAngle + 120
      end,
    })
end

--- Page with a centred column, for commands and waiting.
local function messagePage(pageOptions)
  UI.currentPage = nil
  lvgl.clear()
  pageOptions.title = "ExpressLRS"
  local pg = lvgl.page(pageOptions)
  local container = pg:box({
    w = FULL_W,
    flexFlow = lvgl.FLOW_COLUMN,
    flexPad = lvgl.PAD_MEDIUM,
    align = CENTER,
    borderPad = { left = lvgl.PAD_LARGE, right = lvgl.PAD_LARGE },
  })
  container:build({ spacer(math.floor(24 * SCALE)) })
  return pg, container
end

local function buttonRow(buttons)
  for _, button in ipairs(buttons) do
    button.type = lvgl.BUTTON
    button.w = lvgl.PERCENT_SIZE + math.floor(100 / #buttons) - (#buttons > 1 and 1 or 0)
    Theme.rounded(button)
  end
  return {
    type = lvgl.BOX,
    w = FULL_W,
    align = CENTER,
    flexFlow = lvgl.FLOW_ROW,
    flexPad = lvgl.PAD_SMALL,
    borderPad = lvgl.PAD_OUTLINE,
    children = buttons,
  }
end

function CommandPage.showConfirm(name, getInfo, onConfirm, onCancel)
  local pg, container = messagePage({ subtitle = "Send command", back = onCancel })
  container:build({
    centeredLabel(name or "Command", BOLD),
    centeredLabel(getInfo, nil, Theme.SUB), -- getter: shows each CMD_QUERY reply
    spacer(lvgl.PAD_LARGE),
    buttonRow({
      Theme.primary({ text = "Confirm", press = onConfirm }),
      { text = "Cancel", press = onCancel },
    }),
  })
  return pg
end

function CommandPage.showExecuting(title, getInfo, onCancel)
  local pg, container = messagePage({ subtitle = title or "Executing...", back = onCancel })
  createSpinner(container)
  container:build({
    centeredLabel(getInfo, BOLD), -- getter: shows each CMD_QUERY reply
    centeredLabel("Hold [RTN] to exit and keep running", nil, Theme.SUB),
    spacer(lvgl.PAD_LARGE),
    buttonRow({ { text = "Cancel command", press = onCancel } }),
  })
  return pg
end

function UI.init()
  Theme.apply()
end

function UI.preCheck(_event)
  if deps.versionOk and App.checkCrsfModule() then
    return nil
  end
  if not UI.uiBuilt then
    if deps.versionOk then
      Dialogs.showNoModule(exitTool)
    else
      Dialogs.showVersionRequired(deps.requiredVersions, exitTool)
    end
    UI.uiBuilt = true
  end
  if App.shouldExit then
    return 2
  end
  return 0
end

function UI.invalidate()
  UI.uiBuilt = false
end

--- Where the user is on the page, to return there after a rebuild.
local function scrollPos()
  if not UI.currentPage then
    return UI.nextScroll or 0
  end
  local _, y = UI.currentPage:getScrollPos()
  return y
end

function UI.onDeviceLoaded()
  UI.nextScroll = 0
  UI.invalidate()
end

function UI.onNewDevice()
  if Navigation.getCurrent() == Navigation.FOLDER_OTHER_DEVICES or UI.folderWasReady then
    UI.invalidate()
  end
end

function UI.handleUnsupported()
  if not UI.uiBuilt then
    UI.currentPage = nil
    lvgl.clear()
    Dialogs.showMessage("Unsupported Firmware", "Requires ExpressLRS 3.5.4 or later.")
    UI.uiBuilt = true
  end
end

--- "VTX Admin (R:4:2:P)" -> "VTX Admin", "R:4:2:P"
local function splitFolderName(name)
  local par = string.find(name or "", " (", 1, true)
  if not par then
    return name or ""
  end
  local last = string.sub(name, -1) == ")" and #name - 1 or #name
  return string.sub(name, 1, par - 1), string.sub(name, par + 2, last)
end

function UI.openFolder(folderId, folderName)
  App.enterFolder(folderId, (splitFolderName(folderName)), { scroll = scrollPos() })
  UI.nextScroll = 0
  UI.invalidate()
end

function UI.switchDevice(deviceId)
  if App.switchDevice(deviceId, { scroll = scrollPos() }) then
    UI.nextScroll = 0
    UI.invalidate()
  end
end

function UI.handleBack()
  if UI.appearance then
    UI.appearance = false
    UI.nextScroll = UI.appearanceReturn
    UI.invalidate()
  elseif Navigation.isAtRoot() then
    exitTool()
  else
    local entry = App.goBack()
    if entry and entry.type == Navigation.TYPE_DEVICE and entry.prevDeviceId then
      local prevDevice = session:getDevice(entry.prevDeviceId)
      if prevDevice then
        session:setDevice(prevDevice)
      end
    end
    UI.nextScroll = entry and entry.scroll or 0
    UI.invalidate()
  end
end

-- CLICK, CONFIRMED and EXECUTING share one page
local PAGE_CONFIRM = 1
local PAGE_EXECUTING = 2
-- 200 ms: a healthy link answers first, so nothing flashes
local PENDING_PAGE_DELAY = 20

local function onCommandCancel()
  session:cancelCommand()
  UI.commandDialog = nil
  UI.invalidate()
end

local function handleCommandPopup()
  local command = session.command
  if not command then
    if UI.commandDialog then
      UI.commandDialog = nil
      UI.invalidate()
    end
    UI.commandPage = nil
    return
  end

  local status = command.status
  local kind = PAGE_EXECUTING
  if status == crsf.CONST.CMD_ASKCONFIRM then
    kind = PAGE_CONFIRM
  elseif status == crsf.CONST.CMD_CLICK and getTime() - session.commandAt < PENDING_PAGE_DELAY then
    return
  end
  if kind == UI.commandPage then
    return
  end
  UI.commandPage = kind
  UI.nextScroll = scrollPos()

  if kind == PAGE_CONFIRM then
    UI.commandDialog = CommandPage.showConfirm(command.name, function()
      return command.info or ""
    end, function()
      session:confirmCommand()
    end, onCommandCancel)
  else
    UI.commandDialog = CommandPage.showExecuting(command.name, function()
      if command.status == crsf.CONST.CMD_EXECUTING then
        return command.info or ""
      end
      return "Sending..."
    end, onCommandCancel)
  end
end

local function handleWarning()
  if App.shouldExit then
    return
  end
  if session.status.flags > crsf.CONST.ELRS_FLAGS_STATUS_MASK then
    if not UI.warningDialog and not UI.warningDismissedAt then
      if session.status.modelMismatch then
        UI.warningDialog = ModelMismatchDialog.show(function()
          UI.warningDismissedAt = getTime()
          UI.invalidate()
        end, function()
          App.shouldExit = true
        end)
      elseif session.status.criticalError then
        Dialogs.showMessage("Warning", session.status.warning)
        UI.warningDialog = true
        UI.warningDismissedAt = getTime()
      end
    end
    if UI.warningDismissedAt and getTime() - UI.warningDismissedAt > 6000 then
      UI.warningDismissedAt = nil
      UI.warningDialog = nil
    end
  else
    UI.warningDialog = nil
    if UI.warningDismissedAt and getTime() - UI.warningDismissedAt > 6000 then
      UI.warningDismissedAt = nil
    end
  end
end

function UI.render(_event, _touchState)
  handleCommandPopup()

  if not UI.commandDialog then
    handleWarning()

    if not UI.uiBuilt then
      if session.fieldsCount > 0 or UI.appearance then
        UI.build()
      elseif not UI.waiting then
        UI.buildWaiting()
      end
    end

    -- After the rebuild, whose lvgl.clear() would drop it
    local result = session.commandResult
    if result then
      session.commandResult = nil
      Dialogs.showInfo(result.name, result.info)
    end
  end
end

--- nil once the folder is complete.
local function loadingPct()
  local folder = Navigation.getCurrent()
  if folder == Navigation.FOLDER_OTHER_DEVICES then
    return nil
  end
  local loaded, total = session:folderLoadProgress(folder)
  if not loaded then
    return 0
  elseif loaded < total then
    return math.floor(loaded / total * 100)
  end
end

local function isLoading()
  return loadingPct() ~= nil
end

local function warningText()
  local status = session.status
  if status.flags > crsf.CONST.ELRS_FLAGS_STATUS_MASK and status.warning and status.warning ~= "" then
    return status.warning
  end
end

function UI.getSubtitle()
  if UI.appearance then
    return "Appearance"
  end
  if not Navigation.isAtRoot() then
    return Navigation.stack[#Navigation.stack].name or ""
  end
  return session.deviceName or "Searching..."
end

function UI.isBooleanField(field)
  if not field.values or #field.values ~= 2 then
    return false
  end
  return field.values[1] == "Off" and field.values[2] == "On"
end

local IS_NARROW = LCD_W < 400
local LABEL_PCT = IS_NARROW and 42 or 50
local FOLDERS_PER_ROW = 2
if IS_NARROW then
  FOLDERS_PER_ROW = 1
elseif LCD_W >= 800 then
  FOLDERS_PER_ROW = 3
end

local function isShown(field)
  return function()
    return not field.hidden
  end
end

--- items are fields, or tiles that may carry one.
local function anyShown(items)
  return function()
    for _, item in ipairs(items) do
      if not (item.field or item).hidden then
        return true
      end
    end
    return false
  end
end

local function fieldRow(card, field, visible)
  return Theme.row(card, field.name, nil, visible or isShown(field), field.labelPct or LABEL_PCT)
end

local function addUnit(box, field)
  Theme.rowLabel(box, {
    font = SMLSIZE,
    color = Theme.SUB,
    text = function()
      return field.unit or ""
    end,
  })
end

function UI.createToggleRow(card, field)
  local box = fieldRow(card, field)
  addUnit(box, field)
  box:toggle({
    get = function()
      return field.value or 0
    end,
    set = function(val)
      field.value = val
      session:writeField(field)
    end,
    active = function()
      return not field.disabled
    end,
  })
end

function UI.createChoiceRow(card, field)
  local valuesRef = field.valuesRev
  local choiceWidget

  local box = fieldRow(card, field, function()
    if field.hidden then
      return false
    end
    -- values is refilled in place; valuesRev marks changes
    if field.valuesRev ~= valuesRef then
      valuesRef = field.valuesRev
      if choiceWidget then
        choiceWidget:set({ values = field.values or {} })
      end
    end
    return true
  end)
  addUnit(box, field)

  choiceWidget = box:choice({
    title = field.name,
    values = field.values or {},
    filter = function(index)
      return (field.values and field.values[index] or "") ~= ""
    end,
    get = function()
      return (field.value or 0) + 1
    end,
    set = function(val)
      field.value = val - 1
      session:writeField(field)
    end,
    active = function()
      return not field.disabled
    end,
  })
end

function UI.createNumberRow(card, field)
  local isFloat = field.type == crsf.CONST.FIELD_FLOAT
  local box = fieldRow(card, field)
  addUnit(box, field)
  box:numberEdit({
    min = field.min or 0,
    max = field.max or 255,
    get = function()
      return field.value or 0
    end,
    set = function(val)
      field.value = val
    end,
    edited = function(val)
      field.value = val
      session:writeField(field)
    end,
    display = function(val)
      if isFloat then
        return string.format(field.fmt or "%.0f", val / (field.prec or 1))
      end
      return tostring(val)
    end,
    active = function()
      return not field.disabled
    end,
  })
end

function UI.createInfoRow(card, field)
  Theme.rowLabel(fieldRow(card, field), {
    color = COLOR_THEME_SECONDARY1,
    text = function()
      return field.value or ""
    end,
  })
end

function UI.createStringRow(card, field)
  fieldRow(card, field):textEdit({
    w = FULL_W,
    value = field.value or "",
    length = math.min(math.max(field.maxlen or 32, 32), 128),
    set = function(val)
      field.value = val
      session:writeField(field)
    end,
    active = function()
      return not field.disabled
    end,
  })
end

function UI.buildFieldWidget(card, field)
  local fieldType = field.type

  if fieldType <= crsf.CONST.FIELD_INT16 or fieldType == crsf.CONST.FIELD_FLOAT then
    return UI.createNumberRow(card, field)
  end

  if fieldType == crsf.CONST.FIELD_TEXT_SELECTION then
    if UI.isBooleanField(field) then
      return UI.createToggleRow(card, field)
    else
      return UI.createChoiceRow(card, field)
    end
  end

  if fieldType == crsf.CONST.FIELD_STRING then
    return UI.createStringRow(card, field)
  end

  if fieldType == crsf.CONST.FIELD_INFO then
    return UI.createInfoRow(card, field)
  end
end

-- ============================================================================
-- Tiles
-- ============================================================================

local PAGE_PAD = lvgl.PAD_SMALL
-- The focus outline is drawn outside a button, and its parent clips it
local OUTLINE = lvgl.PAD_OUTLINE
local TILE_H = math.floor(54 * SCALE)

--- Calls create(row, item, width) for each item, perRow on a line.
local function createGrid(parent, items, perRow, create)
  local gap = OUTLINE
  local width = math.floor((LCD_W - 2 * PAGE_PAD - gap * (perRow - 1)) / perRow)
  for first = 1, #items, perRow do
    local line = {}
    for i = first, math.min(first + perRow - 1, #items) do
      line[#line + 1] = items[i]
    end
    local row = parent:box({
      w = FULL_W,
      flexFlow = lvgl.FLOW_ROW,
      flexPad = gap,
      borderPad = 0,
      align = LEFT,
      visible = anyShown(line),
    })
    for _, item in ipairs(line) do
      create(row, item, width)
    end
  end
end

--- item: { name, detail, press, field? }; name and detail are functions.
local function createTile(row, item, width)
  local x = math.floor(12 * SCALE)
  local box = row:box({
    w = width,
    h = TILE_H,
    visible = isShown(item.field or item),
  })
  box:button(Theme.rounded({
    x = OUTLINE,
    y = OUTLINE,
    w = width - 2 * OUTLINE,
    h = TILE_H - 2 * OUTLINE,
    text = "",
    color = Theme.CARD,
    press = item.press,
  }))
  local centred = Theme.centerY(TILE_H)
  local raised = math.floor(8 * SCALE)
  box:label({
    x = x,
    pos = function()
      return x, item.detail() and raised or centred
    end,
    color = COLOR_THEME_PRIMARY1,
    text = item.name,
  })
  box:label({
    x = x,
    y = TILE_H - raised - select(2, lcd.sizeText("0", SMLSIZE)),
    font = SMLSIZE,
    color = Theme.SUB,
    text = function()
      return item.detail() or ""
    end,
  })
end

local function folderTile(field)
  return {
    field = field,
    name = function()
      return (splitFolderName(field.name))
    end,
    detail = function()
      return select(2, splitFolderName(field.name))
    end,
    press = function()
      UI.openFolder(field.id, field.name)
    end,
  }
end

local function createCommandButton(row, field, width)
  row:button(Theme.primary({
    text = function()
      return field.name or ""
    end,
    w = width,
    h = Theme.ROW_H,
    visible = isShown(field),
    press = function()
      session:execCommand(field)
    end,
  }))
end

-- ============================================================================
-- Status strip
-- ============================================================================

local function statusColor()
  if isLoading() then
    return Theme.MID
  elseif warningText() then
    return COLOR_THEME_WARNING
  end
  return session.status.connected and COLOR_THEME_EDIT or COLOR_THEME_SECONDARY2
end

local function statusText()
  if isLoading() then
    return "Loading"
  end
  local warning = warningText()
  if warning then
    return warning
  end
  if not session.status.receivedPackets then
    return ""
  end
  return session.status.connected and "Connected" or "No telemetry"
end

--- Share of handset packets the module received.
local function statusPct()
  local pct = loadingPct()
  if pct then
    return pct
  end
  local status = session.status
  local total = (status.receivedPackets or 0) + (status.lostPackets or 0)
  return total > 0 and math.floor(status.receivedPackets / total * 100) or 0
end

local function createStatusStrip(parent, visible)
  local h = math.floor(20 * SCALE)
  local textY = Theme.centerY(h, SMLSIZE)
  local pad = lvgl.PAD_MEDIUM
  local dot = math.floor(5 * SCALE)
  local textW = (lcd.sizeText("Model Mismatch", SMLSIZE))
  local countW = (lcd.sizeText("000/0000", SMLSIZE))
  local pctW = (lcd.sizeText("100%", SMLSIZE))
  local textX = pad + dot * 2 + pad
  local countX = textX + textW + pad
  local barX = countX + countW + pad
  -- Page padding on both sides
  local pctX = LCD_W - 4 * pad - pctW
  local barW = pctX - pad - barX
  local barH = math.floor(6 * SCALE)
  local barY = math.floor((h - barH) / 2)

  local function hasCount()
    if isLoading() or not session.status.receivedPackets then
      return false
    end
    -- A longer warning takes the whole strip
    return (lcd.sizeText(statusText(), SMLSIZE)) <= textW
  end
  local function hasBar()
    return isLoading() or hasCount()
  end

  local strip = parent:box({ w = FULL_W, h = h, visible = visible })
  strip:circle({ x = pad + dot, y = math.floor(h / 2), radius = dot, filled = true, color = statusColor })
  strip:label({
    x = textX,
    y = textY,
    font = SMLSIZE,
    color = function()
      return not isLoading() and warningText() and COLOR_THEME_WARNING or COLOR_THEME_PRIMARY1
    end,
    text = statusText,
  })
  strip:label({
    x = countX,
    y = textY,
    font = SMLSIZE,
    color = Theme.SUB,
    text = function()
      return string.format("%u/%u", session.status.lostPackets or 0, session.status.receivedPackets or 0)
    end,
    visible = hasCount,
  })
  strip:label({
    x = pctX,
    y = textY,
    w = pctW,
    align = RIGHT,
    font = SMLSIZE,
    color = COLOR_THEME_PRIMARY1,
    text = function()
      return statusPct() .. "%"
    end,
    visible = hasBar,
  })
  if barW < barH * 4 then
    return -- narrow screens: the numbers are enough
  end
  local rounded = Theme.radius > 0 and math.floor(barH / 2) or 0
  strip:rectangle({
    x = barX,
    y = barY,
    w = barW,
    h = barH,
    filled = true,
    rounded = rounded,
    color = COLOR_THEME_SECONDARY2,
    visible = hasBar,
  })
  strip:rectangle({
    x = barX,
    y = barY,
    w = barW,
    h = barH,
    filled = true,
    rounded = rounded,
    color = function()
      return isLoading() and Theme.MID or COLOR_THEME_EDIT
    end,
    size = function()
      -- 0 would be a real zero-width object
      return math.max(1, math.floor(barW * statusPct() / 100)), barH
    end,
    visible = hasBar,
  })
end

-- ============================================================================
-- Pages
-- ============================================================================

--- Groups neighbours of one kind: folders into tiles, commands into buttons,
--- everything else into a card. The order stays the module's.
local function buildFields(parent, fields)
  local function kind(field)
    if field.type == crsf.CONST.FIELD_FOLDER or field.type == crsf.CONST.FIELD_COMMAND then
      return field.type
    end
  end
  local i = 1
  while i <= #fields do
    local groupKind = kind(fields[i])
    local group = {}
    while i <= #fields and kind(fields[i]) == groupKind do
      group[#group + 1] = fields[i]
      i = i + 1
    end
    if groupKind == crsf.CONST.FIELD_FOLDER then
      for j, field in ipairs(group) do
        group[j] = folderTile(field)
      end
      createGrid(parent, group, FOLDERS_PER_ROW, createTile)
    elseif groupKind == crsf.CONST.FIELD_COMMAND then
      createGrid(parent, group, #group > 1 and FOLDERS_PER_ROW or 1, createCommandButton)
    else
      local card = Theme.card(parent, anyShown(group))
      for _, field in ipairs(group) do
        UI.buildFieldWidget(card, field)
      end
    end
  end
end

local function noDetail() end

local function buildDevices(parent)
  local items = {}
  for _, device in ipairs(session.devices) do
    if device.id ~= session.deviceId then
      items[#items + 1] = {
        name = function()
          return device.name or "Unknown"
        end,
        detail = noDetail,
        press = function()
          UI.switchDevice(device.id)
        end,
      }
    end
  end
  createGrid(parent, items, FOLDERS_PER_ROW, createTile)
end

local function buildRootExtras(parent)
  if session.isElrsTx then
    UI.createInfoRow(Theme.card(parent), { name = "Lua script version", value = VERSION, labelPct = 65 })
  end
  local tiles = {}
  if #session.devices > 1 and not Navigation.hasDeviceEntry() then
    tiles[1] = {
      name = function()
        return "Other Devices"
      end,
      detail = function()
        local count = #session.devices - 1
        return count == 1 and "1 device" or count .. " devices"
      end,
      press = function()
        UI.openFolder(Navigation.FOLDER_OTHER_DEVICES, "Other Devices")
      end,
    }
  end
  tiles[#tiles + 1] = Navigation.isAtRoot()
      and {
        name = function()
          return "Appearance"
        end,
        detail = function()
          return Theme.name(Theme.index)
        end,
        press = function()
          UI.appearance = true
          UI.appearanceReturn = scrollPos()
          UI.nextScroll = 0
          UI.invalidate()
        end,
      }
    or nil
  createGrid(parent, tiles, FOLDERS_PER_ROW, createTile)
end

local function selectTheme(index, accent)
  Theme.select(index, accent)
  Theme.apply()
  Theme.save()
  -- New colours do not redraw the page header; uncovering it does, and unlike
  -- a rebuild keeps the focus
  UI.cover:show()
  UI.cover:hide()
end

local function createThemeTile(row, item, width)
  local index = item.index
  local h = math.floor(42 * SCALE)
  local pad = math.floor(12 * SCALE)
  local cell = math.floor(9 * SCALE)
  local swatchH = math.floor(18 * SCALE)
  local swatchY = math.floor((h - swatchH) / 2)
  local box = row:box({ w = width, h = h })
  box:button(Theme.rounded({
    x = OUTLINE,
    y = OUTLINE,
    w = width - 2 * OUTLINE,
    h = h - 2 * OUTLINE,
    text = "",
    color = function()
      return Theme.CARD
    end,
    press = function()
      selectTheme(index, 0)
    end,
  }))
  box:rectangle({
    x = pad,
    y = swatchY - 1,
    w = cell * 4 + 2,
    h = swatchH + 2,
    filled = true,
    color = GREY,
  })
  for i, color in ipairs(Theme.preview(index)) do
    box:rectangle({ x = pad + 1 + (i - 1) * cell, y = swatchY, w = cell, h = swatchH, filled = true, color = color })
  end
  box:label({
    x = pad * 2 + cell * 4 + 2,
    y = Theme.centerY(h),
    color = COLOR_THEME_PRIMARY1,
    text = Theme.name(index),
  })
  local dot = math.floor(5 * SCALE)
  box:circle({
    x = width - pad - 2 * dot,
    y = math.floor(h / 2),
    radius = dot,
    filled = true,
    color = COLOR_THEME_FOCUS,
    visible = function()
      return Theme.index == index
    end,
  })
end

local function buildAppearance(parent)
  local accents = Theme.row(Theme.card(parent), "Accent", nil, nil, 24)
  local size = math.min(math.floor(30 * SCALE), math.floor(LCD_W / 12)) -- six fit a 320 px screen
  for i = 0, #Theme.ACCENTS do
    local accent = i
    local box = accents:box({ w = size + 2 * OUTLINE, h = size + 2 * OUTLINE })
    box:button({
      x = OUTLINE,
      y = OUTLINE,
      w = size,
      h = size,
      cornerRadius = math.floor(size / 2),
      text = "",
      color = function()
        return accent == 0 and Theme.ownAccent() or lcd.RGB(Theme.ACCENTS[accent])
      end,
      press = function()
        selectTheme(Theme.index, accent)
      end,
    })
    box:circle({
      x = OUTLINE + math.floor(size / 2),
      y = OUTLINE + math.floor(size / 2),
      radius = math.floor(5 * SCALE),
      filled = true,
      color = COLOR_THEME_PRIMARY2,
      visible = function()
        return Theme.accent == accent
      end,
    })
  end

  local items = {}
  for i = 0, Theme.COUNT do
    items[#items + 1] = { index = i }
  end
  createGrid(parent, items, FOLDERS_PER_ROW, createThemeTile)
end

local function pageOptions()
  local options = {
    subtitle = UI.getSubtitle,
    back = UI.handleBack,
  }
  if UI.appearance or not Navigation.isAtRoot() then
    options.backButton = true
    -- with backButton the header icon fires menu, not back
    options.menu = exitTool
  end
  return options
end

function UI.buildWaiting()
  local _, container = messagePage(pageOptions())
  createSpinner(container)
  container:build({ centeredLabel("Waiting for module...", BOLD) })
  UI.waiting = true
end

-- Frames to hold a restored scroll position, until the layout has settled
local SCROLL_FRAMES = 3

function UI.build()
  local target = UI.nextScroll or scrollPos()
  -- A page still loading may be too short: aim again at the next build
  UI.nextScroll = target > 0 and isLoading() and target or nil
  UI.waiting = false
  lvgl.clear()

  local options = pageOptions()
  options.title = "ExpressLRS"
  local frames = target > 0 and SCROLL_FRAMES or 0
  local page
  options.scrollTo = function()
    if frames > 0 then
      frames = frames - 1
      return 0, target
    end
    if page then
      return page:getScrollPos()
    end
    return 0, 0
  end
  page = lvgl.page(options)
  UI.currentPage = page

  local container = page:box({
    w = FULL_W,
    flexFlow = lvgl.FLOW_COLUMN,
    flexPad = lvgl.PAD_SMALL,
    borderPad = PAGE_PAD,
  })

  local currentFolder = Navigation.getCurrent()
  if UI.appearance then
    buildAppearance(container)
    UI.cover = lvgl.box({ x = 0, y = 0, w = LCD_W, h = LCD_H })
    UI.cover:hide()
  elseif currentFolder == Navigation.FOLDER_OTHER_DEVICES then
    buildDevices(container)
  else
    -- A connected device's root has a strip too, but only while loading
    createStatusStrip(container, not Navigation.isAtRoot() and isLoading or nil)
    buildFields(container, session:fieldsInFolder(currentFolder))
    if currentFolder == nil and session:isFolderLoaded(nil) then
      buildRootExtras(container)
    end
  end
  container:build({ spacer(lvgl.PAD_SMALL) })

  UI.uiBuilt = true
end

return UI
