-- Copy of DevTools/luaSnippets/PickerSticks.lua. Opened for an addon, the color
-- picker ignores its stick bindings, so we do them: left stick = wheel, right =
-- brightness, D-pad = opacity (our icon: the game's footer hint taints).
local _, addonTable = ...

local PickerSticks = {
    BRIGHTNESS_PER_SECOND = 0.6,   -- full stick: dark to bright in under 2 s
    WHEEL_PER_SECOND = 0.8,        -- full stick: middle to edge in about 1 s
    -- D-pad held: see-through to solid in 2 s (game: 0.01 per 0.02 s)
    OPACITY_PER_SECOND = 0.5,
    STICK_DEAD_ZONE = 0.2,
    OPACITY_ICON_SIZE = 28,
    OPACITY_ICON_KEY = "DIRPADVERTICAL",   -- GAMEPAD_DPAD_VERTICAL
    ICON_NORMAL = 1, ICON_PRESSED = 3,     -- InputIconTextureState
}
addonTable.PickerSticks = PickerSticks

local function isControllerUIOn()
    return type(InputUtil) == "table" and type(InputUtil.IsGamepadUIEnabled) == "function"
        and InputUtil.IsGamepadUIEnabled() == true
end

local function mappedControllerState()
    local gamePad = _G.C_GamePad
    if type(gamePad) ~= "table" or type(gamePad.GetDeviceMappedState) ~= "function" then return nil end
    local succeeded, state = pcall(gamePad.GetDeviceMappedState)
    if not (succeeded and type(state) == "table") then return nil end
    return state, gamePad
end

-- A stick's x and y, -1 to 1: "Movement" (left) or "Camera" (right).
function PickerSticks.StickPosition(configNameWanted)
    local state, gamePad = mappedControllerState()
    if not (state and type(state.sticks) == "table") then return 0, 0 end
    for stickIndex = 1, state.stickCount or #state.sticks do
        local configName = type(gamePad.StickIndexToConfigName) == "function"
            -- the game's function is 0 based
            and gamePad.StickIndexToConfigName(stickIndex - 1) or nil
        local stick = state.sticks[stickIndex]
        if configName == configNameWanted and type(stick) == "table" then
            return tonumber(stick.x) or 0, tonumber(stick.y) or 0
        end
    end
    return 0, 0
end

-- Whether a controller button is held, by binding name ("PADDUP").
function PickerSticks.PadButtonDown(configNameWanted)
    local state, gamePad = mappedControllerState()
    if not (state and type(state.buttons) == "table" and type(gamePad.ButtonIndexToConfigName) == "function") then
        return false
    end
    for buttonIndex = 1, state.buttonCount or #state.buttons do
        if state.buttons[buttonIndex] and gamePad.ButtonIndexToConfigName(buttonIndex - 1) == configNameWanted then
            return true
        end
    end
    return false
end

-- The wheel's point for a hue (degrees) and saturation (0 to 1), and back:
-- hue = the point's angle + 180, saturation = its distance from the middle.
function PickerSticks.WheelPoint(hue, saturation)
    local angle = math.rad(hue - 180)
    return saturation * math.cos(angle), saturation * math.sin(angle)
end

function PickerSticks.WheelColor(x, y)
    local distance = math.sqrt(x * x + y * y)
    if distance > 1 then x, y, distance = x / distance, y / distance, 1 end
    local hue = math.deg(math.atan2(y, x)) + 180
    return hue % 360, distance
end

local owner        -- set by PickerSticks.Watch
local opacityIcon  -- our D-pad icon under the opacity bar, made on first use

-- The game's art for a controller key in a state, for the controller in use
-- (InputIconTextureSetUtility, forever branch InputIconTexture.lua:556-567): an
-- atlas name, or nil.
function PickerSticks.IconAtlas(key, state)
    local utility = rawget(_G, "InputIconTextureSetUtility")
    if type(utility) ~= "table" or type(utility.GetActiveInputIconButtonTextures) ~= "function" then return nil end
    local succeeded, textures = pcall(utility.GetActiveInputIconButtonTextures, key)
    local atlas = succeeded and type(textures) == "table" and textures[state] or nil
    return type(atlas) == "string" and atlas or nil
end

-- The icon as pressed (D-pad held) or not.
local function showIconPressed(pressed)
    if not (opacityIcon and opacityIcon:IsShown()) or opacityIcon.pressed == pressed then return end
    local atlas = PickerSticks.IconAtlas(PickerSticks.OPACITY_ICON_KEY,
        pressed and PickerSticks.ICON_PRESSED or PickerSticks.ICON_NORMAL)
    if atlas then opacityIcon:SetAtlas(atlas) end
    opacityIcon.pressed = pressed
end

local function colorSelectOf(picker)
    return type(picker) == "table" and picker.Content and picker.Content.ColorPicker
end

-- One frame of stick and D-pad input, applied to the picker.
local function moveWithSticks(colorSelect, elapsed)
    local hue, saturation, value = colorSelect:GetColorHSV()
    local newHue, newSaturation, newValue = hue, saturation, value
    local leftX, leftY = PickerSticks.StickPosition("Movement")
    if math.sqrt(leftX * leftX + leftY * leftY) >= PickerSticks.STICK_DEAD_ZONE then
        local x, y = PickerSticks.WheelPoint(hue, saturation)
        newHue, newSaturation = PickerSticks.WheelColor(x + leftX * PickerSticks.WHEEL_PER_SECOND * elapsed,
            y + leftY * PickerSticks.WHEEL_PER_SECOND * elapsed)
    end
    local _, rightY = PickerSticks.StickPosition("Camera")
    if math.abs(rightY) >= PickerSticks.STICK_DEAD_ZONE then
        newValue = math.max(0, math.min(1, value + rightY * PickerSticks.BRIGHTNESS_PER_SECOND * elapsed))
    end
    if newHue ~= hue or newSaturation ~= saturation or newValue ~= value then
        colorSelect:SetColorHSV(newHue, newSaturation, newValue)
    end
    local upHeld, downHeld = PickerSticks.PadButtonDown("PADDUP"), PickerSticks.PadButtonDown("PADDDOWN")
    showIconPressed(upHeld or downHeld)
    local opacityDirection = (upHeld and 1 or 0) - (downHeld and 1 or 0)
    if opacityDirection ~= 0 and type(colorSelect.GetColorAlpha) == "function" then
        local alpha = colorSelect:GetColorAlpha() or 1
        local newAlpha = math.max(0, math.min(1, alpha + opacityDirection * PickerSticks.OPACITY_PER_SECOND * elapsed))
        if newAlpha ~= alpha then
            colorSelect:SetColorAlpha(newAlpha)
            owner.SetOpacity(newAlpha)
        end
    end
end

local stickDriver = CreateFrame("Frame")
stickDriver:Hide()
stickDriver:SetScript("OnUpdate", function(self, elapsed)
    local picker = _G.ColorPickerFrame
    local colorSelect = colorSelectOf(picker)
    if not (colorSelect and picker:IsShown()) then return self:Hide() end
    moveWithSticks(colorSelect, elapsed)
end)
PickerSticks.driver = stickDriver

-- The opacity bar, as the game's OnShow shows it for hasOpacity.
-- The next picker anyone opens sets these again.
function PickerSticks.AddOpacityBar(picker)
    local content = picker.Content
    local colorSelect = colorSelectOf(picker)
    if not colorSelect or type(colorSelect.SetColorAlpha) ~= "function" then return end
    local alpha = owner.Opacity() or 1
    picker.hasOpacity, picker.opacity = true, alpha
    picker.opacityFunc = function()
        if type(colorSelect.GetColorAlpha) == "function" then owner.SetOpacity(colorSelect:GetColorAlpha()) end
    end
    for _, part in ipairs({ colorSelect.Alpha, colorSelect.AlphaThumb, content.AlphaBackground }) do
        if type(part) == "table" and part.Show then part:Show() end
    end
    colorSelect:SetColorAlpha(alpha)
    -- the game's widths with the bar
    if colorSelect.SetWidth then colorSelect:SetWidth(255) end
    if picker.SetWidth then picker:SetWidth(388) end
end

-- The D-pad up/down icon under the opacity bar, on a controller only.
function PickerSticks.ShowOpacityHint(picker)
    local colorSelect = colorSelectOf(picker)
    local bar = colorSelect and colorSelect.Alpha
    local atlas = PickerSticks.IconAtlas(PickerSticks.OPACITY_ICON_KEY, PickerSticks.ICON_NORMAL)
    if not (bar and atlas and type(picker.CreateTexture) == "function") then return end
    if not opacityIcon then
        opacityIcon = picker:CreateTexture(nil, "OVERLAY")
        opacityIcon:SetSize(PickerSticks.OPACITY_ICON_SIZE, PickerSticks.OPACITY_ICON_SIZE)
    end
    opacityIcon:SetAtlas(atlas)   -- each time: the controller may have changed
    opacityIcon.pressed = false
    opacityIcon:ClearAllPoints()
    opacityIcon:SetPoint("TOP", bar, "BOTTOM", 0, -4)
    opacityIcon:Show()
end

function PickerSticks.HideOpacityHint()
    if opacityIcon then opacityIcon:Hide() end
end

-- Watches the game's picker (post-hooks only) for the given owner. Once.
function PickerSticks.Watch(pickerOwner)
    local picker = _G.ColorPickerFrame
    if owner or type(picker) ~= "table" or type(picker.HookScript) ~= "function" then return end
    owner = pickerOwner
    picker:HookScript("OnShow", function()
        local ours = owner.OpenedThePicker()
        if ours then PickerSticks.AddOpacityBar(picker) end
        if ours and isControllerUIOn() then
            stickDriver:Show()
            PickerSticks.ShowOpacityHint(picker)
        else
            stickDriver:Hide()
            PickerSticks.HideOpacityHint()
        end
    end)
    picker:HookScript("OnHide", function()
        stickDriver:Hide()
        PickerSticks.HideOpacityHint()
    end)
end
