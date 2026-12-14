-- The tint's swatch is the game's Settings.CreateColorSwatch: opened from addon
-- code, the picker's controller bindings go on the stack tainted. It sets color
-- only, so PickerSticks.lua adds the opacity bar (strength), sticks and D-pad.
local _, addonTable = ...   -- PickerSticks.lua puts itself there
local BagLayout = _G.GamepadBagLayout

local TintPicker = {
    -- seconds between the swatch reading its color and the picker showing
    OPENED_WITHIN = 0.5,
}
BagLayout.TintPicker = TintPicker

-- when the swatch last read its color: it's about to open the picker
local pickerAskedAt

local function now() return type(GetTime) == "function" and GetTime() or nil end

-- What the swatch shows and saves: "aarrggbb", alpha always ff.
function TintPicker.SwatchColor()
    pickerAskedAt = now()
    return BagLayout.GetSettings().tintColor
end

function TintPicker.SetSwatchColor(value)
    BagLayout.BagTint.SetColor(tostring(value or ""):gsub("^#", ""))
end

-- PickerSticks' owner: whether the picker showing is ours, and the strength.
TintPicker.owner = {
    OpenedThePicker = function()
        local time = now()
        return pickerAskedAt ~= nil and time ~= nil and time - pickerAskedAt <= TintPicker.OPENED_WITHIN
    end,
    Opacity = function() return BagLayout.BagTint.Opacity() end,
    SetOpacity = function(alpha) BagLayout.BagTint.SetOpacity(alpha) end,
}

-- The swatch, on the settings page being built. Nothing if the game lacks it.
function TintPicker.AddSwatch(category, label, tooltip)
    if not (type(Settings.RegisterProxySetting) == "function" and type(Settings.CreateColorSwatch) == "function") then
        return
    end
    addonTable.PickerSticks.Watch(TintPicker.owner)
    local setting = Settings.RegisterProxySetting(category, "GamepadBagLayout_tintColorSwatch",
        Settings.VarType.String, label, BagLayout.DEFAULTS.tintColor, TintPicker.SwatchColor, TintPicker.SetSwatchColor)
    Settings.CreateColorSwatch(category, setting, tooltip)
end
