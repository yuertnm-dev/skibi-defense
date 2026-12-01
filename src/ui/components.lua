--- Lightweight pure-Roblox native dark-theme UI component kit.
--- Zero external library dependencies; strictly compatible with Lua 5.1 and Roblox Luau.

local Components = {}

--------------------------------------------------------------------------------
-- Safe Roblox Constructor Helpers
--------------------------------------------------------------------------------

local function rgb(r, g, b)
    if type(Color3) == "table" or type(Color3) == "userdata" then
        local ok, c = pcall(Color3.fromRGB, r, g, b)
        if ok and c ~= nil then
            return c
        end
    end
    return { R = r / 255, G = g / 255, B = b / 255 }
end

local function udim(scale, offset)
    if type(UDim) == "table" or type(UDim) == "userdata" then
        local ok, u = pcall(UDim.new, scale, offset)
        if ok and u ~= nil then
            return u
        end
    end
    return { Scale = scale or 0, Offset = offset or 0 }
end

local function udim2(sx, ox, sy, oy)
    if type(UDim2) == "table" or type(UDim2) == "userdata" then
        local ok, u = pcall(UDim2.new, sx, ox, sy, oy)
        if ok and u ~= nil then
            return u
        end
    end
    return {
        X = { Scale = sx or 0, Offset = ox or 0 },
        Y = { Scale = sy or 0, Offset = oy or 0 },
    }
end

local function enumValue(groupName, itemName)
    if type(Enum) == "table" or type(Enum) == "userdata" then
        local ok, val = pcall(function()
            local grp = Enum[groupName]
            if grp ~= nil then
                return grp[itemName]
            end
            return nil
        end)
        if ok and val ~= nil then
            return val
        end
    end
    return itemName
end

local function safeSet(inst, key, value)
    if inst == nil or value == nil then
        return
    end
    pcall(function()
        inst[key] = value
    end)
end

local function safeConnect(signal, fn, trackFn)
    if signal == nil or type(fn) ~= "function" then
        return nil
    end
    local ok, conn = pcall(function()
        return signal:Connect(fn)
    end)
    if ok and conn ~= nil then
        if type(trackFn) == "function" then
            trackFn(conn)
        end
        return conn
    end
    return nil
end

Components.rgb = rgb
Components.udim = udim
Components.udim2 = udim2
Components.enum = enumValue
Components.safeSet = safeSet
Components.safeConnect = safeConnect

--------------------------------------------------------------------------------
-- Modern Dark Card Theme Palette
--------------------------------------------------------------------------------

Components.Theme = {
    bg = rgb(16, 18, 26),
    surface = rgb(24, 27, 38),
    card = rgb(31, 35, 50),
    cardAlt = rgb(38, 43, 62),
    border = rgb(54, 62, 88),
    accent = rgb(88, 130, 255),
    accentDim = rgb(56, 86, 182),
    success = rgb(48, 194, 118),
    warning = rgb(242, 174, 62),
    danger = rgb(228, 78, 84),
    text = rgb(238, 242, 250),
    textMuted = rgb(154, 164, 188),
    inputBg = rgb(18, 21, 31),
    toggleOff = rgb(62, 68, 90),
    pillBg = rgb(22, 26, 38),
}

--------------------------------------------------------------------------------
-- Instance Builders & Layout Primitives
--------------------------------------------------------------------------------

function Components.create(className, props, parent)
    if type(Instance) ~= "table" and type(Instance) ~= "userdata" then
        return nil
    end
    local ok, inst = pcall(Instance.new, className)
    if not ok or inst == nil then
        return nil
    end
    if type(props) == "table" then
        for k, v in pairs(props) do
            if k ~= "Parent" then
                safeSet(inst, k, v)
            end
        end
    end
    if parent ~= nil then
        safeSet(inst, "Parent", parent)
    elseif type(props) == "table" and props.Parent ~= nil then
        safeSet(inst, "Parent", props.Parent)
    end
    return inst
end

function Components.addCorner(inst, radius)
    return Components.create("UICorner", {
        CornerRadius = udim(0, radius or 8),
    }, inst)
end

function Components.addStroke(inst, color, thickness)
    return Components.create("UIStroke", {
        Color = color or Components.Theme.border,
        Thickness = thickness or 1,
    }, inst)
end

function Components.addPadding(inst, top, right, bottom, left)
    return Components.create("UIPadding", {
        PaddingTop = udim(0, top or 8),
        PaddingRight = udim(0, right or top or 8),
        PaddingBottom = udim(0, bottom or top or 8),
        PaddingLeft = udim(0, left or right or top or 8),
    }, inst)
end

function Components.addListLayout(inst, padding, fillDirection)
    return Components.create("UIListLayout", {
        Padding = udim(0, padding or 6),
        FillDirection = enumValue("FillDirection", fillDirection or "Vertical"),
        SortOrder = enumValue("SortOrder", "LayoutOrder"),
    }, inst)
end

function Components.clearChildren(container)
    if container == nil then
        return
    end
    local ok, children = pcall(function()
        return container:GetChildren()
    end)
    if not ok or type(children) ~= "table" then
        return
    end
    for i = 1, #children do
        local child = children[i]
        local cls = ""
        pcall(function()
            cls = tostring(child.ClassName or "")
        end)
        if cls ~= "UIListLayout" and cls ~= "UIPadding" and cls ~= "UICorner" and cls ~= "UIStroke" then
            pcall(function()
                if type(child.Destroy) == "function" then
                    child:Destroy()
                else
                    child.Parent = nil
                end
            end)
        end
    end
end

--------------------------------------------------------------------------------
-- Cards, Status Rows & Controls
--------------------------------------------------------------------------------

function Components.createCard(parent, title, opts)
    opts = opts or {}
    local frame = Components.create("Frame", {
        Name = opts.name or "Card",
        Size = udim2(1, 0, 0, opts.height or 0),
        AutomaticSize = enumValue("AutomaticSize", "Y"),
        BackgroundColor3 = opts.bgColor or Components.Theme.card,
        BorderSizePixel = 0,
        LayoutOrder = opts.order or 0,
    }, parent)
    Components.addCorner(frame, 8)
    Components.addStroke(frame, opts.borderColor or Components.Theme.border, 1)
    Components.addPadding(frame, 8, 10, 8, 10)
    Components.addListLayout(frame, 6, "Vertical")

    local titleLabel = nil
    if type(title) == "string" and title ~= "" then
        titleLabel = Components.create("TextLabel", {
            Name = "CardTitle",
            Size = udim2(1, 0, 0, 20),
            BackgroundTransparency = 1,
            Text = title,
            TextColor3 = Components.Theme.accent,
            TextSize = 14,
            Font = enumValue("Font", "GothamBold"),
            TextXAlignment = enumValue("TextXAlignment", "Left"),
            LayoutOrder = 1,
        }, frame)
    end

    local body = Components.create("Frame", {
        Name = "CardBody",
        Size = udim2(1, 0, 0, 0),
        AutomaticSize = enumValue("AutomaticSize", "Y"),
        BackgroundTransparency = 1,
        LayoutOrder = 2,
    }, frame)
    Components.addListLayout(body, 6, "Vertical")

    return {
        frame = frame,
        body = body,
        titleLabel = titleLabel,
    }
end

function Components.createStatusRow(parent, label, initialValue, opts)
    opts = opts or {}
    local row = Components.create("Frame", {
        Name = "StatusRow",
        Size = udim2(1, 0, 0, 22),
        BackgroundTransparency = 1,
        LayoutOrder = opts.order or 0,
    }, parent)

    local nameLbl = Components.create("TextLabel", {
        Name = "Label",
        Size = udim2(0.45, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = tostring(label or ""),
        TextColor3 = Components.Theme.textMuted,
        TextSize = 13,
        Font = enumValue("Font", "Gotham"),
        TextXAlignment = enumValue("TextXAlignment", "Left"),
    }, row)

    local valueLbl = Components.create("TextLabel", {
        Name = "Value",
        Size = udim2(0.55, 0, 1, 0),
        Position = udim2(0.45, 0, 0, 0),
        BackgroundTransparency = 1,
        Text = tostring(initialValue or "-"),
        TextColor3 = opts.valueColor or Components.Theme.text,
        TextSize = 13,
        Font = enumValue("Font", "GothamSemibold"),
        TextXAlignment = enumValue("TextXAlignment", "Right"),
    }, row)

    return {
        frame = row,
        nameLabel = nameLbl,
        valueLabel = valueLbl,
        setValue = function(v)
            safeSet(valueLbl, "Text", tostring(v))
        end,
        setColor = function(c)
            safeSet(valueLbl, "TextColor3", c)
        end,
    }
end

function Components.createButton(parent, opts)
    opts = opts or {}
    local bg = opts.color or Components.Theme.accent
    local btn = Components.create("TextButton", {
        Name = opts.name or "Button",
        Size = opts.size or udim2(opts.widthScale or 1, opts.widthOffset or 0, 0, opts.height or 30),
        BackgroundColor3 = bg,
        BorderSizePixel = 0,
        Text = tostring(opts.text or "Action"),
        TextColor3 = opts.textColor or Components.Theme.text,
        TextSize = opts.textSize or 13,
        Font = enumValue("Font", "GothamSemibold"),
        AutoButtonColor = true,
        LayoutOrder = opts.order or 0,
    }, parent)
    Components.addCorner(btn, opts.radius or 6)

    local function invoke()
        if type(opts.onClick) == "function" then
            opts.onClick()
        end
    end

    if btn ~= nil then
        safeConnect(btn.MouseButton1Click, invoke, opts.trackConnection)
    end

    return {
        button = btn,
        setText = function(t)
            safeSet(btn, "Text", tostring(t))
        end,
        setColor = function(c)
            safeSet(btn, "BackgroundColor3", c)
        end,
        trigger = invoke,
    }
end

function Components.createToggle(parent, opts)
    opts = opts or {}
    local state = (opts.value == true)

    local row = Components.create("Frame", {
        Name = opts.name or "ToggleRow",
        Size = udim2(1, 0, 0, 30),
        BackgroundTransparency = 1,
        LayoutOrder = opts.order or 0,
    }, parent)

    Components.create("TextLabel", {
        Name = "Label",
        Size = udim2(1, -68, 1, 0),
        BackgroundTransparency = 1,
        Text = tostring(opts.label or "Toggle"),
        TextColor3 = Components.Theme.text,
        TextSize = 13,
        Font = enumValue("Font", "Gotham"),
        TextXAlignment = enumValue("TextXAlignment", "Left"),
    }, row)

    local btn = Components.create("TextButton", {
        Name = "ToggleBtn",
        Size = udim2(0, 60, 0, 24),
        Position = udim2(1, -60, 0.5, -12),
        BackgroundColor3 = state and Components.Theme.success or Components.Theme.toggleOff,
        BorderSizePixel = 0,
        Text = state and "ON" or "OFF",
        TextColor3 = Components.Theme.text,
        TextSize = 12,
        Font = enumValue("Font", "GothamBold"),
    }, row)
    Components.addCorner(btn, 12)

    local function render()
        safeSet(btn, "BackgroundColor3", state and Components.Theme.success or Components.Theme.toggleOff)
        safeSet(btn, "Text", state and "ON" or "OFF")
    end

    local function setValue(newVal, silent)
        local nextState = (newVal == true)
        state = nextState
        render()
        if not silent and type(opts.onChanged) == "function" then
            opts.onChanged(state)
        end
    end

    local function toggle()
        setValue(not state, false)
    end

    if btn ~= nil then
        safeConnect(btn.MouseButton1Click, toggle, opts.trackConnection)
    end

    return {
        frame = row,
        button = btn,
        getValue = function()
            return state
        end,
        setValue = setValue,
        trigger = toggle,
    }
end

function Components.createCycleSelect(parent, opts)
    opts = opts or {}
    local options = opts.options or {}
    local currentIdx = 1

    local function optionValue(item)
        if type(item) == "table" then
            return item.value
        end
        return item
    end

    local function optionLabel(item)
        if type(item) == "table" then
            return tostring(item.label or item.value)
        end
        return tostring(item)
    end

    local function findIndex(val)
        for i = 1, #options do
            if optionValue(options[i]) == val then
                return i
            end
        end
        return 1
    end

    if opts.value ~= nil and #options > 0 then
        currentIdx = findIndex(opts.value)
    end

    local row = Components.create("Frame", {
        Name = opts.name or "SelectRow",
        Size = udim2(1, 0, 0, 30),
        BackgroundTransparency = 1,
        LayoutOrder = opts.order or 0,
    }, parent)

    Components.create("TextLabel", {
        Name = "Label",
        Size = udim2(0.46, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = tostring(opts.label or "Option"),
        TextColor3 = Components.Theme.text,
        TextSize = 13,
        Font = enumValue("Font", "Gotham"),
        TextXAlignment = enumValue("TextXAlignment", "Left"),
    }, row)

    local btn = Components.create("TextButton", {
        Name = "SelectBtn",
        Size = udim2(0.54, 0, 0, 26),
        Position = udim2(0.46, 0, 0.5, -13),
        BackgroundColor3 = Components.Theme.cardAlt,
        BorderSizePixel = 0,
        Text = #options > 0 and optionLabel(options[currentIdx]) or "-",
        TextColor3 = Components.Theme.text,
        TextSize = 12,
        Font = enumValue("Font", "GothamSemibold"),
    }, row)
    Components.addCorner(btn, 6)
    Components.addStroke(btn, Components.Theme.border, 1)

    local function render()
        if #options == 0 then
            safeSet(btn, "Text", "-")
        else
            safeSet(btn, "Text", optionLabel(options[currentIdx]))
        end
    end

    local function selectOption(val, silent)
        if #options == 0 then
            return nil
        end
        currentIdx = findIndex(val)
        render()
        local chosen = optionValue(options[currentIdx])
        if not silent and type(opts.onChanged) == "function" then
            opts.onChanged(chosen)
        end
        return chosen
    end

    local function nextOption()
        if #options == 0 then
            return nil
        end
        currentIdx = (currentIdx % #options) + 1
        render()
        local chosen = optionValue(options[currentIdx])
        if type(opts.onChanged) == "function" then
            opts.onChanged(chosen)
        end
        return chosen
    end

    if btn ~= nil then
        safeConnect(btn.MouseButton1Click, nextOption, opts.trackConnection)
    end

    return {
        frame = row,
        button = btn,
        getValue = function()
            if #options == 0 then
                return nil
            end
            return optionValue(options[currentIdx])
        end,
        setValue = selectOption,
        selectOption = selectOption,
        nextOption = nextOption,
        setOptions = function(newOpts, preserveVal)
            options = newOpts or {}
            if #options == 0 then
                currentIdx = 1
            elseif preserveVal ~= nil then
                currentIdx = findIndex(preserveVal)
            else
                currentIdx = 1
            end
            render()
        end,
    }
end

function Components.createTextInput(parent, opts)
    opts = opts or {}
    local row = Components.create("Frame", {
        Name = opts.name or "InputRow",
        Size = udim2(1, 0, 0, 30),
        BackgroundTransparency = 1,
        LayoutOrder = opts.order or 0,
    }, parent)

    local hasLabel = type(opts.label) == "string" and opts.label ~= ""
    if hasLabel then
        Components.create("TextLabel", {
            Name = "Label",
            Size = udim2(0.42, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = opts.label,
            TextColor3 = Components.Theme.text,
            TextSize = 13,
            Font = enumValue("Font", "Gotham"),
            TextXAlignment = enumValue("TextXAlignment", "Left"),
        }, row)
    end

    local box = Components.create("TextBox", {
        Name = "InputBox",
        Size = hasLabel and udim2(0.58, 0, 0, 26) or udim2(1, 0, 0, 26),
        Position = hasLabel and udim2(0.42, 0, 0.5, -13) or udim2(0, 0, 0.5, -13),
        BackgroundColor3 = Components.Theme.inputBg,
        BorderSizePixel = 0,
        Text = tostring(opts.value ~= nil and opts.value or ""),
        PlaceholderText = tostring(opts.placeholder or ""),
        TextColor3 = Components.Theme.text,
        PlaceholderColor3 = Components.Theme.textMuted,
        TextSize = 12,
        Font = enumValue("Font", "Gotham"),
        ClearTextOnFocus = false,
        TextXAlignment = enumValue("TextXAlignment", "Left"),
    }, row)
    Components.addCorner(box, 6)
    Components.addStroke(box, Components.Theme.border, 1)

    local currentValue = tostring(opts.value ~= nil and opts.value or "")

    local function commit(rawText, silent)
        local strVal = tostring(rawText ~= nil and rawText or "")
        if opts.numeric then
            local num = tonumber(strVal)
            if num ~= nil then
                currentValue = tostring(num)
                safeSet(box, "Text", currentValue)
                if not silent and type(opts.onChanged) == "function" then
                    opts.onChanged(num)
                end
                if not silent and type(opts.onSubmit) == "function" then
                    opts.onSubmit(num)
                end
                return num
            end
            safeSet(box, "Text", currentValue)
            return tonumber(currentValue)
        end
        currentValue = strVal
        safeSet(box, "Text", currentValue)
        if not silent and type(opts.onChanged) == "function" then
            opts.onChanged(currentValue)
        end
        if not silent and type(opts.onSubmit) == "function" then
            opts.onSubmit(currentValue)
        end
        return currentValue
    end

    if box ~= nil then
        safeConnect(box.FocusLost, function()
            local txt = currentValue
            pcall(function()
                txt = box.Text
            end)
            commit(txt, false)
        end, opts.trackConnection)
    end

    return {
        frame = row,
        box = box,
        getValue = function()
            local txt = currentValue
            if box ~= nil then
                pcall(function()
                    if type(box.Text) == "string" then
                        txt = box.Text
                    end
                end)
            end
            if opts.numeric then
                return tonumber(txt)
            end
            return txt
        end,
        setValue = function(v, silent)
            return commit(v, silent ~= false)
        end,
        submit = function(v)
            if v ~= nil then
                return commit(v, false)
            end
            local txt = currentValue
            if box ~= nil then
                pcall(function()
                    txt = box.Text
                end)
            end
            return commit(txt, false)
        end,
    }
end

--------------------------------------------------------------------------------
-- Dual-Input (Mouse + Touch) Drag Helper
--------------------------------------------------------------------------------

local function isDragInputType(inputType)
    if inputType == nil then
        return false
    end
    local name = tostring(inputType)
    if type(inputType) == "table" or type(inputType) == "userdata" then
        pcall(function()
            if inputType.Name then
                name = tostring(inputType.Name)
            end
        end)
    end
    return name == "MouseButton1" or name == "Touch" or name == "Enum.UserInputType.MouseButton1" or name == "Enum.UserInputType.Touch"
end

local function isMoveInputType(inputType)
    if inputType == nil then
        return false
    end
    local name = tostring(inputType)
    if type(inputType) == "table" or type(inputType) == "userdata" then
        pcall(function()
            if inputType.Name then
                name = tostring(inputType.Name)
            end
        end)
    end
    return name == "MouseMovement" or name == "Touch" or name == "Enum.UserInputType.MouseMovement" or name == "Enum.UserInputType.Touch"
end

local function readVec2(pos)
    if type(pos) == "table" or type(pos) == "userdata" then
        local ok, x, y = pcall(function()
            return pos.X or pos.x or 0, pos.Y or pos.y or 0
        end)
        if ok then
            return tonumber(x) or 0, tonumber(y) or 0
        end
    end
    return 0, 0
end

local function readFrameOffset(frame)
    local ox, oy = 0, 0
    if frame ~= nil then
        pcall(function()
            if frame.Position and frame.Position.X and frame.Position.Y then
                ox = tonumber(frame.Position.X.Offset) or 0
                oy = tonumber(frame.Position.Y.Offset) or 0
            end
        end)
    end
    return ox, oy
end

function Components.attachDrag(handle, targetFrame, opts)
    opts = opts or {}
    local uis = opts.userInputService
    if handle == nil or targetFrame == nil then
        return
    end

    local dragging = false
    local dragStartX, dragStartY = 0, 0
    local startPosX, startPosY = 0, 0
    local movedDist = 0

    safeConnect(handle.InputBegan, function(input)
        if input == nil or not isDragInputType(input.UserInputType) then
            return
        end
        dragging = true
        movedDist = 0
        dragStartX, dragStartY = readVec2(input.Position)
        startPosX, startPosY = readFrameOffset(targetFrame)
    end, opts.trackConnection)

    if uis ~= nil then
        safeConnect(uis.InputChanged, function(input)
            if not dragging or input == nil or not isMoveInputType(input.UserInputType) then
                return
            end
            local curX, curY = readVec2(input.Position)
            local dx = curX - dragStartX
            local dy = curY - dragStartY
            movedDist = math.abs(dx) + math.abs(dy)
            local nextX = math.floor(startPosX + dx + 0.5)
            local nextY = math.floor(startPosY + dy + 0.5)
            safeSet(targetFrame, "Position", udim2(0, nextX, 0, nextY))
        end, opts.trackConnection)

        safeConnect(uis.InputEnded, function(input)
            if not dragging or input == nil or not isDragInputType(input.UserInputType) then
                return
            end
            dragging = false
            local finalX, finalY = readFrameOffset(targetFrame)
            if movedDist < 6 and type(opts.onTap) == "function" then
                opts.onTap()
            elseif type(opts.onDragEnd) == "function" then
                opts.onDragEnd(finalX, finalY)
            end
        end, opts.trackConnection)
    end
end

return Components
