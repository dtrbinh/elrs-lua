---------------------------------------------------------------------------
-- Color LCD Themes                                                      --
-- Tokens (Theme.CARD, Theme.SUB, ...) colour our own rectangles and     --
-- labels; apply() recolours the native controls. "Default" follows the  --
-- radio's theme.                                                        --
---------------------------------------------------------------------------

local FileStorage = loadScript("/SCRIPTS/ELRS/file_storage.lua")()

local PATH = "/SCRIPTS/ELRS/theme.txt"
local KEYS = { "theme", "accent" }

-- name, PRIMARY1, PRIMARY2, SECONDARY1, SECONDARY2, SECONDARY3, FOCUS, ACTIVE, CARD, BORDER, SUB, EDIT, WARNING, MID,
-- corner radius, card border width
-- stylua: ignore
local PALETTES = {
  { "Material You", 0x1d1b20, 0xffffff, 0x5b4497, 0xcbbfe3, 0xf6f0fb, 0x8a63d2, 0xd3c1f7, 0xe9dff5, 0xe9dff5, 0x57505f, 0x26704a, 0xb3261e, 0x8a4b00, 18, 0 },
  { "Cupertino", 0x111114, 0xffffff, 0x0062cc, 0xd1d1d6, 0xf2f2f7, 0x0a84ff, 0x7fdc95, 0xffffff, 0xffffff, 0x636368, 0x1f7d36, 0xc9231a, 0x9a5200, 12, 0 },
  { "OLED Minimal", 0xf2f2f2, 0x0b0b0b, 0x5ce0c6, 0x333333, 0x000000, 0xffffff, 0x1c6b5c, 0x000000, 0x2b2b2b, 0xa0a0a0, 0x5ce0c6, 0xff6b5e, 0xffb454, 4, 1 },
  { "Nord", 0xeceff4, 0x2e3440, 0x88c0d0, 0x55617a, 0x2e3440, 0xa3be8c, 0x4c6f94, 0x3b4252, 0x3b4252, 0xc0c8d6, 0xa3be8c, 0xf0a0a8, 0xebcb8b, 8, 0 },
  { "Dracula", 0xf8f8f2, 0x282a36, 0xbd93f9, 0x5b6080, 0x21222c, 0xff79c6, 0x7a4f9e, 0x343746, 0x343746, 0xb9bdd6, 0x50fa7b, 0xff8585, 0xffb86c, 8, 0 },
  { "Catppuccin", 0xcdd6f4, 0x1e1e2e, 0xf5c2e7, 0x51546b, 0x1e1e2e, 0xfab387, 0x7d5a83, 0x313244, 0x313244, 0xb4bbd6, 0xa6e3a1, 0xf38ba8, 0xf9e2af, 16, 0 },
  { "Cyberpunk", 0xe8fbff, 0x0a0a12, 0xfcee0a, 0x0f7f8f, 0x0a0a12, 0xff2a6d, 0xa3154a, 0x12121f, 0x05d9e8, 0x8fd6e0, 0x05d9e8, 0xff5c8d, 0xff9f1c, 0, 2 },
  { "Neo-Brutalism", 0x000000, 0xffffff, 0x000000, 0x000000, 0xffd84d, 0xff4f9a, 0x7ce0ff, 0xffffff, 0x000000, 0x333333, 0x00632a, 0xb00020, 0x7a3d00, 0, 3 },
  { "Aviation HUD", 0x9dffb0, 0x04140a, 0x39ff6a, 0x1c6b35, 0x020a05, 0xffc400, 0x136b30, 0x020a05, 0x1f8a42, 0x62cc7c, 0x39ff6a, 0xff6a5a, 0xffc400, 2, 1 },
  { "Outdoor", 0x000000, 0xffffff, 0x00208a, 0x000000, 0xffffff, 0xd60000, 0xffd400, 0xffffff, 0x000000, 0x1a1a1a, 0x006b1f, 0xb00000, 0x7a3d00, 4, 2 },
}

local TOKENS = {
  "PRIMARY1",
  "PRIMARY2",
  "SECONDARY1",
  "SECONDARY2",
  "SECONDARY3",
  "FOCUS",
  "ACTIVE",
  "CARD",
  "BORDER",
  "SUB",
  "EDIT",
  "WARNING",
  "MID",
}
local RADIUS = #TOKENS + 2

-- Firmware colour and the token that replaces it
local SYSTEM = {
  { COLOR_THEME_PRIMARY1, "PRIMARY1" },
  { COLOR_THEME_PRIMARY2, "PRIMARY2" },
  { COLOR_THEME_PRIMARY3, "SECONDARY1" },
  { COLOR_THEME_SECONDARY1, "SECONDARY1" },
  { COLOR_THEME_SECONDARY2, "SECONDARY2" },
  { COLOR_THEME_SECONDARY3, "SECONDARY3" },
  { COLOR_THEME_FOCUS, "FOCUS" },
  { COLOR_THEME_EDIT, "EDIT" },
  { COLOR_THEME_ACTIVE, "ACTIVE" },
  { COLOR_THEME_WARNING, "WARNING" },
  { COLOR_THEME_DISABLED, "SUB" },
}

local Theme = {
  COUNT = #PALETTES,
  ACCENTS = { 0xff5a36, 0xffb300, 0x00b8a9, 0x3d7bff, 0xd94fd0 },
  index = 0, -- 0: Default
  accent = 0, -- 0: the theme's own
  rev = 0, -- bumped on every change, for views built earlier
}

local saved -- the radio's colours while ours are applied

function Theme.name(index)
  return index == 0 and "Default" or PALETTES[index][1]
end

--- Swatch colours of a theme: page, header, control, focus.
function Theme.preview(index)
  local p = PALETTES[index]
  if p then
    return { lcd.RGB(p[6]), lcd.RGB(p[4]), lcd.RGB(p[3]), lcd.RGB(p[7]) }
  end
  local colors = { COLOR_THEME_SECONDARY3, COLOR_THEME_SECONDARY1, COLOR_THEME_PRIMARY2, COLOR_THEME_FOCUS }
  for i, color in ipairs(colors) do
    colors[i] = lcd.getColor(color)
    for j, entry in ipairs(SYSTEM) do
      if saved and entry[1] == color then
        colors[i] = saved[j]
      end
    end
  end
  return colors
end

--- The focus colour of the theme itself, without accent.
function Theme.ownAccent()
  return Theme.preview(Theme.index)[4]
end

function Theme.select(index, accent)
  Theme.index = PALETTES[index] and index or 0
  Theme.accent = Theme.ACCENTS[accent] and accent or 0
  Theme.rev = Theme.rev + 1
  local p = PALETTES[Theme.index]
  if p then
    for i, token in ipairs(TOKENS) do
      ---@diagnostic disable-next-line: param-type-mismatch
      Theme[token] = lcd.RGB(p[i + 1])
    end
    Theme.radius = math.floor(p[RADIUS] * lvgl.LCD_SCALE)
    Theme.border = p[RADIUS + 1]
    Theme.OFF = Theme.SECONDARY2
  else
    Theme.PRIMARY1 = COLOR_THEME_PRIMARY1
    Theme.PRIMARY2 = COLOR_THEME_PRIMARY2
    Theme.SECONDARY1 = COLOR_THEME_SECONDARY1
    Theme.SECONDARY2 = COLOR_THEME_SECONDARY2
    Theme.SECONDARY3 = COLOR_THEME_SECONDARY3
    Theme.FOCUS = COLOR_THEME_FOCUS
    Theme.ACTIVE = COLOR_THEME_ACTIVE
    Theme.CARD = COLOR_THEME_PRIMARY2
    Theme.BORDER = COLOR_THEME_SECONDARY2
    Theme.SUB = COLOR_THEME_SECONDARY1
    Theme.EDIT = COLOR_THEME_EDIT
    Theme.WARNING = COLOR_THEME_WARNING
    Theme.MID = ORANGE
    Theme.OFF = COLOR_THEME_DISABLED
    Theme.radius = math.floor(6 * lvgl.LCD_SCALE)
    Theme.border = 0
  end
  if Theme.accent > 0 then
    Theme.FOCUS = lcd.RGB(Theme.ACCENTS[Theme.accent])
    if p then
      Theme.ACTIVE = Theme.FOCUS
    end
  end
end

--- Selects what the file says; an absent or corrupt file means Default.
function Theme.load()
  local kv = FileStorage.read(PATH) or {}
  local index = 0
  for i, p in ipairs(PALETTES) do
    if p[1] == kv.theme then
      index = i
    end
  end
  local accent = tonumber(kv.accent) or 0
  if index ~= Theme.index or accent ~= Theme.accent or Theme.rev == 0 then
    Theme.select(index, accent)
  end
end

function Theme.save()
  return FileStorage.write(PATH, KEYS, { theme = Theme.name(Theme.index), accent = tostring(Theme.accent) })
end

--- Gives the radio its own colours back.
function Theme.restore()
  if saved then
    for i, entry in ipairs(SYSTEM) do
      lcd.setColor(entry[1], saved[i])
    end
    saved = nil
  end
end

--- Recolours the whole firmware until restore().
function Theme.apply()
  Theme.restore()
  if Theme.index == 0 and Theme.accent == 0 then
    return
  end
  local originals = {}
  for i, entry in ipairs(SYSTEM) do
    originals[i] = lcd.getColor(entry[1])
  end
  saved = originals
  for _, entry in ipairs(SYSTEM) do
    local color = Theme[entry[2]]
    if Theme.index > 0 then
      lcd.setColor(entry[1], color)
    elseif entry[2] == "FOCUS" then
      lcd.setColor(entry[1], color)
    end
  end
end

-- ============================================================================
-- Widgets: one instance serves them all. Only a full-screen page recolours the
-- radio; a zone shares the screen with other widgets.
-- ============================================================================

local owner -- the widget whose full-screen page is up

function Theme.enterFullScreen(widget)
  owner = widget
  Theme.apply()
end

function Theme.leaveFullScreen(widget)
  if owner == widget then
    owner = nil
    Theme.restore()
  end
end

local lastPoll = 0

--- Call on every refresh. Widgets stand still while a tool runs, so a gap
--- means the theme may have changed.
function Theme.poll()
  local now = getTime()
  if now - lastPoll > 100 then
    Theme.load()
  end
  lastPoll = now
end

--- Widget background; opacity fades it without fading what is on top.
function Theme.panel(dst, x, y, w, h, opacity)
  local rounded = math.min(Theme.radius, math.floor(12 * lvgl.LCD_SCALE))
  dst[#dst + 1] = {
    type = lvgl.RECTANGLE,
    x = x,
    y = y,
    w = w,
    h = h,
    color = Theme.CARD,
    opacity = opacity,
    filled = true,
    rounded = rounded,
  }
  if Theme.border > 0 then
    dst[#dst + 1] = {
      type = lvgl.RECTANGLE,
      x = x,
      y = y,
      w = w,
      h = h,
      color = Theme.BORDER,
      opacity = opacity,
      thickness = Theme.border,
      rounded = rounded,
    }
  end
end

-- ============================================================================
-- Shared elements
-- ============================================================================

--- Full-width card; returns the flex column to put rows in. Colours are
--- functions, so a theme change needs no rebuild.
function Theme.card(parent, visible)
  local outer = parent
  local border = Theme.border
  if border > 0 then
    -- A filled rectangle has one colour: the border is a card below the card
    outer = parent:rectangle({
      w = lvgl.PERCENT_SIZE + 100,
      flexFlow = lvgl.FLOW_COLUMN,
      flexPad = 0,
      borderPad = border,
      filled = true,
      thickness = 0,
      rounded = Theme.radius,
      color = function()
        return Theme.BORDER
      end,
      visible = visible,
    })
    visible = nil
  end
  local padX = math.floor(10 * lvgl.LCD_SCALE)
  return outer:rectangle({
    w = lvgl.PERCENT_SIZE + 100,
    flexFlow = lvgl.FLOW_COLUMN,
    flexPad = 0,
    align = LEFT,
    borderPad = { left = padX, right = padX, top = lvgl.PAD_TINY, bottom = lvgl.PAD_TINY },
    filled = true,
    thickness = 0,
    rounded = math.max(0, Theme.radius - border),
    color = function()
      return Theme.CARD
    end,
    visible = visible,
  })
end

Theme.ROW_H = lvgl.UI_ELEMENT_HEIGHT + 6

--- y that centres one line of a font in h.
function Theme.centerY(h, font)
  return math.floor((h - select(2, lcd.sizeText("0", font or STDSIZE))) / 2)
end

--- Label on the left, children right-aligned. labelPct is the label's share.
function Theme.row(parent, title, children, visible, labelPct)
  local row = parent:box({ w = lvgl.PERCENT_SIZE + 100, h = Theme.ROW_H, visible = visible })
  row:label({
    y = Theme.centerY(Theme.ROW_H),
    w = lvgl.PERCENT_SIZE + labelPct,
    color = COLOR_THEME_PRIMARY1,
    text = title,
  })
  return row:box({
    x = lvgl.PERCENT_SIZE + labelPct,
    w = lvgl.PERCENT_SIZE + (100 - labelPct),
    h = Theme.ROW_H,
    flexFlow = lvgl.FLOW_ROW,
    flexPad = lvgl.PAD_MEDIUM,
    borderPad = 0,
    align = RIGHT + VCENTER,
    children = children,
  })
end

--- Text among a row's controls. Flex bottom-aligns a bare label next to them.
function Theme.rowLabel(box, label)
  local h = lvgl.UI_ELEMENT_HEIGHT
  label.y = Theme.centerY(h, label.font)
  box:box({ h = h }):label(label)
end

--- Bold title over a card; returns the card.
function Theme.section(parent, title)
  parent:label({ font = BOLD, color = COLOR_THEME_PRIMARY1, text = title })
  return Theme.card(parent)
end

--- Full-screen widget page shown without a CRSF module.
function Theme.noModulePage(page)
  local Dialogs = loadScript("/SCRIPTS/ELRS/ui/lvgl/dialogs.lua")(Theme)
  local card = Theme.card(Theme.column(page))
  card:label({ font = BOLD, color = COLOR_THEME_PRIMARY1, text = "No module found. Check Model Setup:" })
  card:build(Dialogs.noModuleChecklist(COLOR_THEME_PRIMARY1))
end

--- The page's scrolling column.
function Theme.column(page)
  return page:box({
    w = lvgl.PERCENT_SIZE + 100,
    flexFlow = lvgl.FLOW_COLUMN,
    flexPad = lvgl.PAD_SMALL,
    borderPad = lvgl.PAD_SMALL,
  })
end

--- Turns a button descriptor into the page's main action.
function Theme.primary(button)
  button.color = COLOR_THEME_SECONDARY1
  button.textColor = COLOR_THEME_PRIMARY2
  return Theme.rounded(button)
end

function Theme.rounded(button)
  button.cornerRadius = math.min(Theme.radius, math.floor(18 * lvgl.LCD_SCALE))
  return button
end

-- Fires when the script's Lua state closes, whatever the exit path
Theme.guard = setmetatable({}, { __gc = Theme.restore })

Theme.load()

return Theme
