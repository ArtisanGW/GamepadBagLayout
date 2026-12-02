-- GamepadBagLayout against a small fake game: the Combined Backpack laid out by
-- AnchorUtil.GridLayout, the controller's bag buttons and the settings.
-- From GamepadBagLayout:  luajit tests/run.lua (tests/run.sh runs it on LuaJIT and elune)
-- GBL_TEST="part of a name" runs only the tests whose name holds it.
local failed, passed = 0, 0
local only = os.getenv("GBL_TEST")
local function test(name, testBody)
    if only and not name:find(only, 1, true) then return end
    local ok, err = xpcall(testBody, debug.traceback)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n" .. err) end
end
local function expectEqual(actual, expected, message)
    if actual ~= expected then error((message or "") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2) end
end

local ADDON_FILES = { "Code/SettingsGroup.lua", "Code/GamepadBagLayout.lua", "Code/Hearthstone.lua", "Code/BagTint.lua", "Code/PickerSticks.lua", "Code/TintPicker.lua", "Code/BagButtons.lua", "Code/Popup.lua", "Code/RelatedAddons.lua" }

local function newFrame(name)
    local frame = { name = name, shown = true, protected = false, forbidden = false, scripts = {} }
    local noOps = { "SetSize", "SetWidth", "SetHeight", "SetFrameStrata", "SetToplevel",
        "EnableMouse", "SetMovable", "RegisterForDrag", "SetClampedToScreen", "SetFrameLevel", "SetText", "SetJustifyH",
        "SetFontObject", "SetAutoFocus", "SetMultiLine", "SetAllPoints", "SetTexture", "SetAtlas", "RegisterForClicks",
        "SetAttribute", "SetEnabled", "Enable", "Disable", "HighlightText", "SetFocus", "ClearFocus", "SetTextInsets",
        "SetWordWrap", "SetSpacing", "SetNormalFontObject", "SetHighlightFontObject", "SetShown", "EnableKeyboard",
        "SetPropagateKeyboardInput", "SetScale", "SetAlpha", "SetIgnoreParentScale", "SetFixedFrameStrata",
        "SetFixedFrameLevel", "SetDrawLayer", "SetColorTexture", "SetVertexColor", "SetTexCoord", "SetSnapToPixelGrid", "SetTexelSnappingBias" }
    for _, methodName in ipairs(noOps) do frame[methodName] = function() end end
    function frame:SetPoint(...)
        self.point = { ... }
        self.points = self.points or {}
        self.points[#self.points + 1] = { ... }
    end
    function frame:ClearAllPoints() self.point, self.points = nil, nil end
    function frame:GetPoint() if self.point then return unpack(self.point) end end
    function frame:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
    function frame:UnregisterEvent(event) if self.events then self.events[event] = nil end end
    function frame:SetScript(script, handler) self.scripts[script] = handler end
    function frame:HookScript() end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown end
    function frame:IsForbidden() return self.forbidden end
    function frame:IsProtected() return self.protected end
    function frame:GetWidth() return 37 end
    function frame:GetHeight() return 37 end
    function frame:GetStringHeight() return 14 end
    function frame:GetText() return "" end
    function frame:CreateFontString() return newFrame() end
    function frame:CreateTexture()
        local texture = newFrame("texture")
        self.textures = self.textures or {}
        self.textures[#self.textures + 1] = texture
        return texture
    end
    return frame
end

local game

-- One bag's items (count), as the game names them: "bag2 item 3".
local function items(bagName, count)
    local list = {}
    for i = 1, count do
        list[i] = newFrame(bagName .. " item " .. i)
        list[i].bagID = tonumber(bagName:match("%-?%d+"))
        list[i].slotID = i
        list[i].GetID = function(self) return self.slotID end
        list[i].IsExtended = function(self) return self.locked == true end
    end
    return list
end

-- The game's own list, in its order (ContainerFrame.lua:1080): each bag from the
-- highest, its items then its button; the keyring (collapsed) first.
-- backpackSize: the backpack's slots (16 by default); bags 1 to 4 have 6.
-- lockedCount: its last slots locked until the account has an authenticator,
-- which the game moves to the end of its list (ContainerFrame.lua:1017-1035).
local function gameList(withKeyring, backpackSize, lockedCount)
    local list, lockedSlots = {}, {}
    local function add(frames) for _, frame in ipairs(frames) do list[#list + 1] = frame end end
    if withKeyring then add({ game.buttons[-2] }) end
    for bagID = 4, 0, -1 do
        local bagItems = items("bag" .. bagID, bagID == 0 and (backpackSize or 16) or 6)
        if bagID == 0 and lockedCount then
            for i = #bagItems - lockedCount + 1, #bagItems do
                bagItems[i].locked = true
                lockedSlots[#lockedSlots + 1] = bagItems[i]
                bagItems[i] = nil
            end
        end
        add(bagItems)
        add({ game.buttons[bagID] })
    end
    add(lockedSlots)
    return list
end

local function boot(options)
    options = options or {}
    game = { combat = false }
    _G.GamepadBagLayoutDB = options.saved
    _G.InCombatLockdown = function() return game.combat end
    _G.CreateFrame = function(_, name) local frame = newFrame(name); if name then _G[name] = frame end return frame end
    _G.UIParent = newFrame("UIParent")
    _G.SlashCmdList = {}
    _G.Settings = nil
    _G.C_AddOns = nil
    _G.geterrorhandler = function() return function(problem) error(problem) end end
    _G.hooksecurefunc = function(owner, name, hook)
        local original = owner[name]
        owner[name] = function(...) local results = { original(...) }; hook(...); return unpack(results) end
    end
    -- game.hearthstoneAt = { bagID, slotID }: where the Hearthstone is.
    _G.C_Container = {
        GetContainerItemID = function(bagID, slotID)
            local point = game.hearthstoneAt
            if point and point[1] == bagID and point[2] == slotID then return 6948 end
            return 1000 + slotID
        end,
    }
    _G.NUM_TOTAL_BAG_FRAMES = 4
    _G.KEYRING_CONTAINER = -2
    -- The game's grid (AnchorUtil.lua:122): 10 a row from the bottom right, 42 apart,
    -- anchored as on the forever client: to the top right of a frame along the
    -- window's bottom (its money bar), not to the window.
    _G.AnchorUtil = {
        GridLayout = function(frames, anchor, layout)
            game.layouts = (game.layouts or 0) + 1
            for i, frame in ipairs(frames) do
                local row, column = math.floor((i - 1) / layout.stride), (i - 1) % layout.stride
                frame:ClearAllPoints()
                frame:SetPoint("BOTTOMRIGHT", anchor.relativeTo, "TOPRIGHT", -column * 42, 4 + row * 42)
            end
        end,
    }
    local window = newFrame("ContainerFrameCombinedBags")
    _G.ContainerFrameCombinedBags = window
    game.buttons = {}
    for _, bagID in ipairs({ -2, 0, 1, 2, 3, 4 }) do
        game.buttons[bagID] = newFrame("bag button " .. bagID)
        game.buttons[bagID].bagID = bagID
    end
    game.buttons[-2].isCollapsed = true
    _G.STARTING_BAG_INDEX, _G.ENDING_BAG_INDEX = -2, 4
    -- The game's controller navigation: the button the cursor starts on.
    _G.SmartNavigation = {
        SetTargetButtonForFrame = function(_, frame, button) game.target = { frame = frame, button = button } end,
    }
    -- Its mark that keeps a button out of the controller's reach (Utility.lua:46).
    _G.SmartNavigation_MarkFrameIgnored = function(frame) frame.smartNavigationIgnored = true end
    _G.SmartNavigation_ClearIgnoreStatus = function(frame) frame.smartNavigationIgnored = nil end
    _G.GamepadBagBar = { GetBagButton = function(_, bagID) return game.buttons[bagID] end }
    game.moneyBar = newFrame("money bar")
    function window:GetInitialItemAnchor() return { relativeTo = game.moneyBar } end
    function window:GetAnchorLayout() return { stride = 10 } end
    function window:GetColumns() return 10 end
    -- As the game counts them on the controller UI (ContainerFrame.lua:908): the
    -- items shown plus a cell for each bag (7 here).
    function window:GetRows()
        local shownItems = 0
        for _, itemButton in self:EnumerateValidItems() do
            local bagButton = game.buttons[itemButton.bagID]
            if not (bagButton and bagButton.isCollapsed) then shownItems = shownItems + 1 end
        end
        return math.ceil((shownItems + 7) / 10)
    end
    function window:UpdateFrameSize() self.height = self:GetRows() * 42 + 100 end
    function window:GetHeight() return self.height end
    function window:SetHeight(height) self.height = height end
    function window:EnumerateValidItems()
        local itemButtons = {}
        for _, frame in ipairs(game.lastList or {}) do
            if frame.name:find("item", 1, true) then itemButtons[#itemButtons + 1] = frame end
        end
        return ipairs(itemButtons)
    end
    -- The game's layout: its list, in its order, on the grid; a collapsed bag's
    -- items left out (and left where they were).
    function window:UpdateItemLayout()
        local shown = {}
        for _, frame in ipairs(game.lastList) do
            local bagButton = frame.name:find("item", 1, true) and game.buttons[frame.bagID]
            if not (bagButton and bagButton.isCollapsed) then shown[#shown + 1] = frame end
        end
        AnchorUtil.GridLayout(shown, self:GetInitialItemAnchor(), self:GetAnchorLayout())
    end
    game.private = {}   -- the addon's own table, shared by its files (the "..." of each)
    for _, fileName in ipairs(ADDON_FILES) do
        local chunk = assert(loadfile(fileName))
        chunk("GamepadBagLayout", game.private)
    end
    return _G.GamepadBagLayout
end

-- The game lays the window out (its list in its order).
local function layOut(withKeyring, backpackSize, lockedCount)
    game.lastList = gameList(withKeyring, backpackSize, lockedCount)
    ContainerFrameCombinedBags:UpdateFrameSize()
    ContainerFrameCombinedBags:UpdateItemLayout()
    return game.lastList
end

-- A frame's place in the grid, 1 at the bottom right.
local function position(frame)
    local _, _, _, x, y = frame:GetPoint()
    return math.floor((y - 4) / 42 + 0.5) * 10 + math.floor(-x / 42 + 0.5) + 1
end

-- Its row (0 at the bottom) and column (0 at the right).
local function cell(frame)
    local index = position(frame) - 1
    return math.floor(index / 10), index % 10
end

local function start(options)
    return boot(options)
end

-- The addon's ADDON_LOADED handler runs from its event frame; the tests call
-- its watch directly, as that handler does.
local function startWatching(addon)
    addon.GetSettings()
    addon.BagButtons.Watch()
    addon.Hearthstone.Watch()
end

-- The game picks the backpack's button to start on as the bags open
-- (ContainerFrame.lua:3564).
local function gamePicksStart()
    SmartNavigation:SetTargetButtonForFrame(ContainerFrameCombinedBags, game.buttons[0])
    return game.target.button
end

local function itemButton(bagID, slotID)
    for _, frame in ipairs(game.lastList) do
        if frame.bagID == bagID and frame.slotID == slotID and frame.name:find("item", 1, true) then return frame end
    end
end

-- Every button the window shows (items of collapsed bags aside).
local function shownFrames()
    local shown = {}
    for _, frame in ipairs(game.lastList) do
        local bagButton = frame.name:find("item", 1, true) and game.buttons[frame.bagID]
        if not (bagButton and bagButton.isCollapsed) then shown[#shown + 1] = frame end
    end
    return shown
end

-- The game's own cells, no more: positions 1 to the count shown, each used once.
local function checkSameCells(label)
    local shown = shownFrames()
    local used = {}
    for _, frame in ipairs(shown) do
        local point = position(frame)
        expectEqual(used[point], nil, label .. ": cell " .. point .. " used once")
        used[point] = true
        expectEqual(point >= 1 and point <= #shown, true, label .. ": " .. frame.name .. " in one of the game's cells")
    end
end

test("the bag buttons first: bottom right, left to right: backpack, bag 1 to 4, keyring", function()
    local addon = start()
    startWatching(addon)
    local list = layOut(true)   -- 40 items and 6 bag buttons: 46 cells
    local order = { 0, 1, 2, 3, 4, -2 }
    for i, bagID in ipairs(order) do expectEqual(position(game.buttons[bagID]), 7 - i, "bag " .. bagID) end
    checkSameCells("with the keyring")
    expectEqual(#list, 46, "every cell of the game's")
end)

test("the Hearthstone last: the top row's first slot from the left", function()
    local addon = start()
    startWatching(addon)
    game.hearthstoneAt = { 2, 3 }
    layOut(true, 17)   -- 41 items and 6 bag buttons: 47 cells, 7 on the top row
    expectEqual(position(itemButton(2, 3)), 47, "the last cell")
    expectEqual(cell(itemButton(2, 3)), 4, "on the top row")
    expectEqual(position(game.buttons[0]), 6, "the backpack's still in the bottom row")
    checkSameCells("with the Hearthstone")
end)

test("locked slots (no authenticator): left of the bags, not at the top", function()
    local addon = start()
    startWatching(addon)
    game.hearthstoneAt = { 2, 3 }
    local list = layOut(true, 20, 4)   -- 44 items (4 locked) and 6 bag buttons: 50 cells
    expectEqual(list[#list].locked, true, "the game puts them last, at the top")
    for slotID = 17, 20 do
        local point = position(itemButton(0, slotID))
        expectEqual(point >= 7 and point <= 10, true, "slot " .. slotID .. " on the bottom row, left of the bags")
    end
    expectEqual(position(itemButton(4, 1)), 11, "the game's first item right after them")
    expectEqual(position(itemButton(2, 3)), 50, "the Hearthstone still last")
    expectEqual(position(game.buttons[0]), 6, "the bags still bottom right")
    checkSameCells("with locked slots")
end)

test("authenticator added: those slots are items again, in the game's order", function()
    local addon = start()
    startWatching(addon)
    local list = layOut(false, 20)   -- 44 items, none locked, and 5 bag buttons
    local previous = 5   -- after the 5 bag buttons
    for _, frame in ipairs(list) do
        if not frame.name:find("button", 1, true) then
            expectEqual(position(frame), previous + 1, frame.name .. " right after the one before")
            previous = position(frame)
        end
    end
    for slotID = 17, 20 do
        expectEqual(position(itemButton(0, slotID)), 5 + 4 * 6 + slotID, "slot " .. slotID .. " with the backpack's other slots")
    end
end)

test("the authenticator + on the locked slots: the controller skips it while on, not when off", function()
    local addon = start()
    startWatching(addon)
    local addSlotsButton = newFrame("add slots button")
    ContainerFrameCombinedBags.AddSlotsButton = addSlotsButton
    game.combat = true
    layOut(true, 20, 4)
    expectEqual(addSlotsButton.smartNavigationIgnored, nil, "not marked in a fight")
    game.combat = false
    layOut(true, 20, 4)
    expectEqual(addSlotsButton.smartNavigationIgnored, true, "marked out of a fight")
    GamepadBagLayoutDB.enabled = false
    addon.BagButtons.Refresh()
    expectEqual(addSlotsButton.smartNavigationIgnored, nil, "turned off: the mark is gone")
end)

test("the + already skipped by the game: left as the game set it", function()
    local addon = start()
    startWatching(addon)
    local addSlotsButton = newFrame("add slots button")
    addSlotsButton.smartNavigationIgnored = true
    ContainerFrameCombinedBags.AddSlotsButton = addSlotsButton
    layOut(true, 20, 4)
    GamepadBagLayoutDB.enabled = false
    addon.BagButtons.Refresh()
    expectEqual(addSlotsButton.smartNavigationIgnored, true, "the game's mark stays")
end)

test("Hearthstone setting off: it stays among the items, in the game's order", function()
    local addon = start({ saved = { enabled = true, hearthstone = false } })
    startWatching(addon)
    game.hearthstoneAt = { 4, 1 }   -- the game's first item
    layOut(true)
    expectEqual(position(itemButton(4, 1)), 7, "where the game's order puts it, after the bags")
    expectEqual(position(itemButton(4, 2)), 8, "the next one after it")
    game.hearthstoneAt = { 2, 3 }
    ContainerFrameCombinedBags:UpdateItemLayout()
    expectEqual(position(itemButton(2, 3)) < 46, true, "not moved to the last cell")
end)

test("the cursor starts on the Hearthstone when the bags open", function()
    local addon = start()
    startWatching(addon)
    game.hearthstoneAt = { 2, 3 }
    layOut(true)
    expectEqual(gamePicksStart(), itemButton(2, 3), "the Hearthstone")
end)

test("the cursor stays on the game's pick: in a fight, setting off, no Hearthstone", function()
    local addon = start()
    startWatching(addon)
    layOut(true)
    expectEqual(gamePicksStart(), game.buttons[0], "no Hearthstone: the backpack's")
    game.hearthstoneAt = { 2, 3 }
    game.combat = true
    expectEqual(gamePicksStart(), game.buttons[0], "in a fight: the backpack's")
    game.combat = false
    GamepadBagLayoutDB.hearthstone = false
    expectEqual(gamePicksStart(), game.buttons[0], "setting off: the backpack's")
    GamepadBagLayoutDB.hearthstone = true
    SmartNavigation:SetTargetButtonForFrame(newFrame("another window"), game.buttons[1])
    expectEqual(game.target.button, game.buttons[1], "another window's pick left alone")
end)

test("a tint behind the bags, from the backpack's to the last; none when off", function()
    local addon = start()
    startWatching(addon)
    layOut(true)
    expectEqual(addon.BagTint.IsShown(), true, "shown")
    local tint = ContainerFrameCombinedBags.textures[1]
    expectEqual(tint.points[1][2], game.buttons[0], "from the backpack's")
    expectEqual(tint.points[2][2], game.buttons[-2], "to the keyring's")
    GamepadBagLayoutDB.enabled = false
    addon.BagButtons.Refresh()
    expectEqual(addon.BagTint.IsShown(), false, "hidden when turned off")
    GamepadBagLayoutDB.enabled = true
    addon.BagButtons.Refresh()
    expectEqual(#ContainerFrameCombinedBags.textures, 1, "one texture, made once")
end)

test("the tint's color and strength come from the settings", function()
    local addon = start()
    startWatching(addon)
    local tint
    layOut(true)
    tint = ContainerFrameCombinedBags.textures[1]
    local colored = {}
    tint.SetColorTexture = function(_, ...) colored = { ... } end
    GamepadBagLayoutDB.tintColor, GamepadBagLayoutDB.tintStrength = "ff00ff80", 50
    addon.BagTint.ApplyColor()
    expectEqual(colored[1], 0, "red")
    expectEqual(colored[2], 1, "green")
    expectEqual(colored[3], 128 / 255, "blue")
    expectEqual(colored[4], 0.5, "strength")
    GamepadBagLayoutDB.tintColor = "not a color"
    addon.BagTint.ApplyColor()
    expectEqual(colored[3], 255 / 255, "a broken color falls back to the default blue")
end)

test("the swatch sets the color; the picker's opacity bar, the strength", function()
    local addon = start()
    startWatching(addon)
    layOut(true)
    local clock = 100
    _G.GetTime = function() return clock end
    expectEqual(addon.TintPicker.SwatchColor(), "ff409cff", "the swatch shows the color, alpha ff")
    expectEqual(addon.TintPicker.owner.OpenedThePicker(), true, "the picker showing now is ours")
    expectEqual(addon.TintPicker.owner.Opacity(), 0.35, "the strength as the opacity bar")
    addon.TintPicker.SetSwatchColor("ffFF0000")
    addon.TintPicker.owner.SetOpacity(0.6)
    expectEqual(GamepadBagLayoutDB.tintColor, "ffff0000", "the color picked")
    expectEqual(GamepadBagLayoutDB.tintStrength, 60, "the strength picked")
    addon.TintPicker.SetSwatchColor("broken")
    expectEqual(GamepadBagLayoutDB.tintColor, "ffff0000", "a broken value leaves it")
    clock = 101
    expectEqual(addon.TintPicker.owner.OpenedThePicker(), false, "a picker shown later is someone else's")
    _G.GetTime = nil
end)

test("the picker shows the D-pad up/down icon when it's ours, on a controller", function()
    local addon = start()
    startWatching(addon)
    local clock = 100
    _G.GetTime = function() return clock end
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    local picker = newFrame("ColorPickerFrame")
    local hooks = {}
    function picker:HookScript(script, handler) hooks[script] = handler end
    picker.Content = { ColorPicker = newFrame("color select"), AlphaBackground = newFrame("alpha background") }
    local colorSelect = picker.Content.ColorPicker
    colorSelect.Alpha, colorSelect.AlphaThumb = newFrame("alpha"), newFrame("alpha thumb")
    function colorSelect:SetColorAlpha(alpha) self.alpha = alpha end
    function colorSelect:GetColorAlpha() return self.alpha end
    _G.InputIconTextureSetUtility = {
        GetActiveInputIconButtonTextures = function(key)
            if key == "DIRPADVERTICAL" then return { "dpadupdown-normal", "over", "dpadupdown-down", "focus", "disabled" } end
        end,
    }
    local hint
    function picker:CreateTexture()
        hint = newFrame("icon")
        function hint:SetAtlas(atlas) self.atlas = atlas end
        return hint
    end
    _G.ColorPickerFrame = picker
    game.private.PickerSticks.Watch(addon.TintPicker.owner)
    addon.TintPicker.SwatchColor()   -- the swatch reads its color, then opens the picker
    hooks.OnShow()
    expectEqual(picker.hasOpacity, true, "the opacity bar")
    expectEqual(hint.shown, true, "the hint shown")
    expectEqual(hint.atlas, "dpadupdown-normal", "the game's D-pad up/down art")
    expectEqual(hint.point[2], colorSelect.Alpha, "under the opacity bar")
    hooks.OnHide()
    expectEqual(hint.shown, false, "hidden with the picker")
    clock = 105
    hooks.OnShow()   -- someone else's picker
    expectEqual(hint.shown, false, "not on someone else's picker")
    _G.GetTime, _G.InputUtil, _G.ColorPickerFrame, _G.InputIconTextureSetUtility = nil, nil, nil, nil
end)

test("items keep the game's order, closed up", function()
    local addon = start()
    startWatching(addon)
    local list = layOut(false)
    local previous = 5   -- after the 5 bag buttons
    for _, frame in ipairs(list) do
        if not frame.name:find("button", 1, true) then
            expectEqual(position(frame), previous + 1, frame.name .. " right after the one before")
            previous = position(frame)
        end
    end
    expectEqual(previous, 5 + 4 * 6 + 16, "every item")
end)

test("turned off: the game's own layout stays", function()
    local addon = start({ saved = { enabled = false } })
    startWatching(addon)
    local list = layOut(true)
    for i, frame in ipairs(list) do expectEqual(position(frame), i, frame.name) end
end)

test("turning it off lays the window out again as the game does", function()
    local addon = start()
    startWatching(addon)
    local list = layOut(true, 17)
    GamepadBagLayoutDB.enabled = false
    addon.BagButtons.Refresh()
    for i, frame in ipairs(list) do expectEqual(position(frame), i, frame.name) end
    expectEqual(ContainerFrameCombinedBags:GetHeight(), 5 * 42 + 100, "the game's height again")
end)

test("items of a collapsed bag, which the game leaves out, aren't counted", function()
    local addon = start()
    startWatching(addon)
    layOut(false)   -- bag 3's items placed once
    game.buttons[3].isCollapsed = true
    ContainerFrameCombinedBags:UpdateItemLayout()   -- now left out, at their old places
    local shownItems = 4 * 6 + 16 - 6
    expectEqual(position(game.buttons[0]), 5, "the backpack's fifth from the right")
    expectEqual(position(game.buttons[4]), 1, "bag 4's in the bottom right")
    expectEqual(shownItems + 5, #shownFrames(), "every shown item counted")
    checkSameCells("bag 3 collapsed")
end)

test("a protected button in a fight: nothing moves", function()
    local addon = start()
    startWatching(addon)
    game.combat = true
    game.buttons[1].protected = true
    local list = layOut(true)
    for i, frame in ipairs(list) do expectEqual(position(frame), i, frame.name) end
end)

test("watching twice hooks once", function()
    local addon = start()
    startWatching(addon)
    addon.BagButtons.Watch()
    layOut(true)
    expectEqual(addon.BagButtons.regroupedCount, 1, "laid out again once")
end)

test("saved keys the addon doesn't use are dropped", function()
    local addon = start({ saved = { enabled = false, old = 1 } })
    local settings = addon.GetSettings()
    expectEqual(settings.old, nil, "dropped")
    expectEqual(settings.enabled, false, "kept")
end)

test("the release zip leaves out Debug.lua and the screenshots", function()
    local pkgmeta = assert(io.open(".pkgmeta")):read("*a")
    expectEqual(pkgmeta:find("\n%s*%- Code/Debug%.lua\n") ~= nil, true, ".pkgmeta ignores Debug.lua")
    expectEqual(pkgmeta:find("\n%s*%- Data\n") ~= nil, true, ".pkgmeta ignores the screenshots")
    local toc = assert(io.open("GamepadBagLayout.toc")):read("*a")
    local block = toc:match("#@do%-not%-package@(.-)#@end%-do%-not%-package@")
    expectEqual(block ~= nil and block:find("Code/Debug.lua", 1, true) ~= nil, true, "the .toc lists Debug.lua inside do-not-package")
    local outside = toc:gsub("#@do%-not%-package@.-#@end%-do%-not%-package@", "")
    expectEqual(outside:find("Code/Debug.lua", 1, true), nil, "and nowhere else")
end)

-- The game's frames as far as the popup needs them (GamepadFastMap's tests too). A frame with a secure child is
-- protected (API ScriptRegion:IsProtected), and in a fight the game blocks addon code
-- that shows, hides or places a protected frame, or sets or clears override bindings:
-- the call does nothing (ADDON_ACTION_BLOCKED). blocked lists those calls.
-- withController: the controller UI is on, so A and B are bound to the popup's buttons.
local function loadPopupInFakeGame(withController)
    local widgets = { inCombat = false, blocked = {}, frames = {}, bindings = {}, reloads = 0 }
    local function isProtected(frame)
        if frame.secure then return true end
        for _, child in ipairs(frame.children) do
            if isProtected(child) then return true end
        end
        return false
    end
    local function allowed(frame, method)
        if widgets.inCombat and isProtected(frame) then
            widgets.blocked[#widgets.blocked + 1] = method
            return false
        end
        return true
    end
    local function allowedOutOfFight(method)
        if widgets.inCombat then
            widgets.blocked[#widgets.blocked + 1] = method
            return false
        end
        return true
    end
    -- key -> { owner = the frame that set it, buttonName = the button it clicks }
    local function clearBindings(owner)
        for key, binding in pairs(widgets.bindings) do
            if binding.owner == owner then widgets.bindings[key] = nil end
        end
    end
    local methods = {}
    -- secure: explicitly protected, made from a Secure... template.
    local function newWidget(parent, secure)
        local widget = setmetatable({ shown = true, children = {}, scripts = {}, events = {}, attributes = {}, secure = secure },
            { __index = methods })
        if parent then parent.children[#parent.children + 1] = widget end
        widgets.frames[#widgets.frames + 1] = widget
        return widget
    end
    function methods:Show() if allowed(self, "Show") then self.shown = true end end
    function methods:Hide()
        if not allowed(self, "Hide") or not self.shown then return end
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function methods:IsShown() return self.shown end
    for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetWidth", "SetHeight", "SetAllPoints" }) do
        methods[method] = function(self) allowed(self, method) end
    end
    function methods:SetScript(name, handler) self.scripts[name] = handler end
    function methods:GetName() return self.name end
    function methods:SetAttribute(name, value) self.attributes[name] = value end
    function methods:RegisterEvent(event) self.events[event] = true end
    function methods:UnregisterEvent(event) self.events[event] = nil end
    function methods:SetText(text) self.text = text end
    function methods:GetText() return self.text end
    function methods:SetFocus() self.focused = true end
    function methods:ClearFocus() self.focused = false end
    function methods:CreateFontString() return newWidget(self) end
    function methods:CreateTexture() return newWidget(self) end
    -- any other widget method does nothing (fields such as controllerIcon stay nil)
    setmetatable(methods, { __index = function(_, key)
        if key:match("^%u") then return function() end end
    end })

    _G.UIParent = newWidget()
    _G.CreateFrame = function(_, name, parent, template)
        local widget = newWidget(parent, template ~= nil and template:find("Secure", 1, true) ~= nil)
        if name then
            widget.name = name
            _G[name] = widget
        end
        return widget
    end
    _G.InCombatLockdown = function() return widgets.inCombat end
    _G.SetOverrideBindingClick = function(owner, _, key, buttonName)
        if allowedOutOfFight("SetOverrideBindingClick") then widgets.bindings[key] = { owner = owner, buttonName = buttonName } end
    end
    _G.ClearOverrideBindings = function(owner)
        if allowedOutOfFight("ClearOverrideBindings") then clearBindings(owner) end
    end
    -- The game's secure wraps (SecureHandlers.lua:267-290 and 602, forever branch): the
    -- snippet runs before the frame's own click, in a fight only on a protected frame,
    -- and there its owner (the header) clears its bindings, in a fight too.
    _G.SecureHandlerWrapScript = function(frame, script, header, preBody)
        assert(not widgets.inCombat, "SecureHandlerWrapScript in a fight")
        assert(header.secure, "Header frame must be explicitly protected")
        local ownScript = frame.scripts[script]
        frame.scripts[script] = function(self, ...)
            if not widgets.inCombat or self.secure then
                local snippet = assert(loadstring(preBody))
                setfenv(snippet, { owner = { ClearBindings = function() clearBindings(header) end } })
                if snippet() == false then return end
            end
            if ownScript then ownScript(self, ...) end
        end
    end
    _G.GAMEPAD_FACE_BOTTOM, _G.GAMEPAD_FACE_RIGHT = "PAD1", "PAD2"
    _G.InputUtil = withController and { IsGamepadUIEnabled = function() return true end } or nil
    _G.InputIconTextureSetUtility, _G.GetBindingText = nil, nil
    _G.GamepadBagLayout = {}
    assert(loadfile("Code/Popup.lua"))("GamepadBagLayout", {})
    widgets.Popup = _G.GamepadBagLayout.Popup
    -- A click by the player; the secure Reload's own click runs its /reload macro.
    function widgets.click(button)
        if button.scripts.PreClick then button.scripts.PreClick(button, "LeftButton", false) end
        if button.scripts.OnClick then
            button.scripts.OnClick(button, "LeftButton", false)
        elseif button.attributes.macrotext == "/reload" then
            widgets.reloads = widgets.reloads + 1
        end
    end
    -- A controller button pressed: it clicks the button bound to it, if any.
    function widgets.press(key)
        local binding = widgets.bindings[key]
        if binding then widgets.click(_G[binding.buttonName]) end
    end
    function widgets.endFight()
        widgets.inCombat = false
        for _, frame in ipairs(widgets.frames) do
            if frame.events.PLAYER_REGEN_ENABLED then frame.scripts.OnEvent(frame, "PLAYER_REGEN_ENABLED") end
        end
    end
    return widgets
end

local RELOAD_LATER = { text = "x", copyText = "https://example", buttons = { { text = "Reload", reload = true }, { text = "Later" } } }

test("popup closed in a fight: nothing blocked, it closes when the fight ends", function()
    local widgets = loadPopupInFakeGame()
    widgets.Popup.Show(RELOAD_LATER)
    local popup = widgets.Popup.frame
    expectEqual(popup.reloadButton.shown, true, "reload shown")
    widgets.inCombat = true
    local later = popup.buttons[1]
    later.scripts.OnClick(later)
    expectEqual(#widgets.blocked, 0, "blocked calls in the fight (" .. table.concat(widgets.blocked, ", ") .. ")")
    expectEqual(popup.editBox.focused, false, "the copy line lets the keys go")
    widgets.endFight()
    expectEqual(#widgets.blocked, 0, "blocked calls after the fight")
    expectEqual(popup.shown, false, "closed after the fight")
end)

test("popup closed with Escape in a fight, another asked for: closed, then the new one opens", function()
    local widgets = loadPopupInFakeGame()
    widgets.Popup.Show(RELOAD_LATER)
    local popup = widgets.Popup.frame
    widgets.inCombat = true
    popup.editBox.scripts.OnEscapePressed(popup.editBox)
    widgets.Popup.Show({ text = "second", buttons = { { text = "Close" } } })
    widgets.endFight()
    expectEqual(#widgets.blocked, 0, "blocked calls (" .. table.concat(widgets.blocked, ", ") .. ")")
    expectEqual(popup.shown, true, "the second popup is open")
    expectEqual(popup.buttons[1].text, "Close", "and shows its button")
end)

test("popup closed in a fight, shown again before the fight-end event: it stays open", function()
    local widgets = loadPopupInFakeGame()
    widgets.Popup.Show(RELOAD_LATER)
    local popup = widgets.Popup.frame
    widgets.inCombat = true
    widgets.Popup.Hide()
    widgets.inCombat = false   -- the fight is over; another handler shows a popup first
    widgets.Popup.Show({ text = "again", buttons = { { text = "Close" } } })
    widgets.endFight()
    expectEqual(popup.shown, true, "the close waiting for the fight's end was dropped")
end)

test("popup closed out of a fight: it closes at once", function()
    local widgets = loadPopupInFakeGame()
    widgets.Popup.Show(RELOAD_LATER)
    widgets.Popup.Hide()
    expectEqual(widgets.Popup.frame.shown, false, "closed")
end)

test("popup open with the controller: A clicks Reload", function()
    local widgets = loadPopupInFakeGame(true)
    widgets.Popup.Show(RELOAD_LATER)
    widgets.press("PAD1")
    expectEqual(widgets.reloads, 1, "reloads")
end)

test("popup closed with B in a fight: A no longer clicks Reload", function()
    local widgets = loadPopupInFakeGame(true)
    widgets.Popup.Show(RELOAD_LATER)
    widgets.inCombat = true
    widgets.press("PAD2")
    widgets.press("PAD1")
    expectEqual(widgets.reloads, 0, "reloads")
    expectEqual(#widgets.blocked, 0, "blocked calls (" .. table.concat(widgets.blocked, ", ") .. ")")
    widgets.endFight()
    expectEqual(widgets.Popup.frame.shown, false, "closed after the fight")
    expectEqual(#widgets.blocked, 0, "blocked calls after the fight")
end)

test("popup closed with the mouse in a fight: A no longer clicks Reload", function()
    local widgets = loadPopupInFakeGame(true)
    widgets.Popup.Show(RELOAD_LATER)
    widgets.inCombat = true
    widgets.click(widgets.Popup.frame.buttons[1])
    widgets.press("PAD1")
    expectEqual(widgets.reloads, 0, "reloads")
end)

test("popup closed, then another opened: A clicks the new one's button", function()
    local widgets = loadPopupInFakeGame(true)
    widgets.Popup.Show({ text = "first", buttons = { { text = "Next", onClick = function()
        widgets.Popup.Show(RELOAD_LATER)
    end } } })
    widgets.press("PAD1")
    widgets.press("PAD1")
    expectEqual(widgets.reloads, 1, "reloads")
end)


print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
