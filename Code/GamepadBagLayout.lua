-- In the controller's Combined Backpack: bag buttons together at the bottom,
-- the Hearthstone at the top where the cursor starts. Settings: /gpbl.
-- PickerSticks.lua is a copy of DevTools/luaSnippets: change it there.
local ADDON_NAME, addonTable = ...

local BagLayout = {
    -- enabled: bag buttons first in the grid (bottom row). hearthstone: at the
    -- top left, cursor starts on it. tintColor: "aarrggbb" as the swatch saves,
    -- alpha ff. tintStrength: 0 to 100 %, the picker's opacity.
    DEFAULTS = { enabled = true, hearthstone = true, tintColor = "ff409cff", tintStrength = 35 },
}
_G.GamepadBagLayout = BagLayout

function BagLayout.GetSettings()
    if type(GamepadBagLayoutDB) ~= "table" then GamepadBagLayoutDB = {} end
    local settings = GamepadBagLayoutDB
    for key in pairs(settings) do
        if BagLayout.DEFAULTS[key] == nil then settings[key] = nil end
    end
    for key, defaultValue in pairs(BagLayout.DEFAULTS) do
        if settings[key] == nil then settings[key] = defaultValue end
    end
    return settings
end

-- Settings: Options > AddOns > Gamepad > Gamepad Bag Layout

function BagLayout.RegisterSettings()
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then return end
    local settings = BagLayout.GetSettings()
    local category, layout = addonTable.SettingsGroup.Register("Gamepad", "Gamepad Bag Layout")
    BagLayout.category = category

    local function addCheckbox(key, label, tooltip)
        local variableName = "GamepadBagLayout_" .. key
        local setting = Settings.RegisterAddOnSetting(category, variableName, key, settings,
            Settings.VarType.Boolean, label, BagLayout.DEFAULTS[key])
        Settings.SetOnValueChangedCallback(variableName, function() BagLayout.BagButtons.Refresh() end)
        return Settings.CreateCheckbox(category, setting, tooltip)
    end

    addCheckbox("enabled", "Bags at the bottom",
        "Puts your bags' buttons together at the bottom of the controller's bag window.\n\n"
        .. "• Left to right: the backpack, bag 1 and on, the reagent bag\n"
        .. "• Your items keep the game's order above them\n"
        .. "• Slots locked until you add an authenticator: next to your bags\n"
        .. "• A tint sets your bags apart (its color below)\n\n"
        .. "Turned off, each sits after its bag's items again.")
    local hearthstoneRow = addCheckbox("hearthstone", "Hearthstone at the top",
        "Puts your Hearthstone at the top of your bags, ready to use when they open.\n\n"
        .. "The cursor starts on it, outside a fight. Turned off, it stays among your items.")
    if type(hearthstoneRow) == "table" and type(hearthstoneRow.Indent) == "function" then hearthstoneRow:Indent() end

    BagLayout.TintPicker.AddSwatch(category, "Bag tint color",
        "The color behind your bags' buttons, and how strong it is.\n\n"
        .. "On a controller, in the color picker:\n"
        .. "• Left stick: the color\n"
        .. "• Right stick: the brightness\n"
        .. "• D-pad up and down: the opacity (0: no tint)")

    -- RelatedAddons.lua
    if BagLayout.AddRelatedAddonButtons then BagLayout.AddRelatedAddonButtons(layout) end
end

function BagLayout.Open()
    if BagLayout.category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(BagLayout.category:GetID())
    end
end

-- Events

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(_, event, name)
    if event ~= "ADDON_LOADED" or name ~= ADDON_NAME then return end
    eventFrame:UnregisterEvent("ADDON_LOADED")
    BagLayout.GetSettings()
    pcall(BagLayout.RegisterSettings)
    BagLayout.BagButtons.Watch()
    BagLayout.Hearthstone.Watch()
end)

-- /gpbl (or /gamepadbaglayout) opens the settings.
SLASH_GAMEPADBAGLAYOUT1 = "/gpbl"
SLASH_GAMEPADBAGLAYOUT2 = "/gamepadbaglayout"
SlashCmdList.GAMEPADBAGLAYOUT = function()
    BagLayout.Open()
end
