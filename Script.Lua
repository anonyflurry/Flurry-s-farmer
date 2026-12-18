--// Flurry’s Auto Farmer

local AR = {on = false}   -- shared between the two parts

--==================== AUTO FARMER ====================
task.spawn(function()
--// Flurry’s Auto Farmer: Interact Range (fixed at 17), Size, Anchor and Auto Interact. "-" minimizes, RightShift hides/shows.
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local PPS = game:GetService("ProximityPromptService")
local LP = Players.LocalPlayer

local RANGE = 17   -- interact range in studs (fixed)
local size = 1     -- interaction button size (fixed)
local showHitbox, anchored = true, false
local auto, rate = false, 500  -- auto interact, and tries per second (fixed)
local lowGfx = false

local SKIP = {"coin", "shop", "fuse", "fusion", "machine"}      -- these keep the normal button

local parentGui
pcall(function() parentGui = gethui and gethui() end)
parentGui = parentGui or LP:WaitForChild("PlayerGui")
local old = parentGui:FindFirstChild("FlurrysAutoFarmer")
if old then old:Destroy() end

local function make(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local DARK, WHITE = Color3.fromRGB(30, 12, 48), Color3.new(1, 1, 1)

local gui = make("ScreenGui", {Name = "FlurrysAutoFarmer", ResetOnSpawn = false}, parentGui)
local conns, prompts, styled, shown = {}, {}, {}, {}
local function on(signal, fn) table.insert(conns, signal:Connect(fn)) end

local function has(text, words)
    text = text:lower()
    for _, w in ipairs(words) do
        if text:find(w, 1, true) then return true end
    end
    return false
end

--// RANGE
local function applyRange(p)
    local d = prompts[p]
    if not d then return end
    p.MaxActivationDistance = RANGE
end

--// SIZE
local markBrainrot   -- defined in the low graphics section
local function track(p)
    if not p:IsA("ProximityPrompt") or prompts[p] then return end
    prompts[p] = p.MaxActivationDistance
    applyRange(p)
    on(p:GetPropertyChangedSignal("MaxActivationDistance"), function() applyRange(p) end)
    local text = p.ActionText .. " " .. p.ObjectText .. " " .. p.Name
    local inst = p.Parent
    for _ = 1, 6 do
        if not inst or inst == workspace then break end
        text = text .. " " .. inst.Name
        inst = inst.Parent
    end
    if p.Style == Enum.ProximityPromptStyle.Default and not has(text, SKIP) then
        styled[p] = true
        p.Style = Enum.ProximityPromptStyle.Custom
    end
    if markBrainrot and not has(text, SKIP) then
        local m = p:FindFirstAncestorOfClass("Model")
        if m and not Players:GetPlayerFromCharacter(m) then markBrainrot(m) end
    end
end

local function buttonSize()
    local w = 60 + size * 2.5   -- pixels wide
    return UDim2.fromOffset(w, w * 0.375)
end

local function hide(p)
    local e = shown[p]
    if not e then return end
    shown[p] = nil
    for _, c in ipairs(e.conns) do c:Disconnect() end
    e.gui:Destroy()
end

on(PPS.PromptShown, function(p)
    if not styled[p] or shown[p] then return end
    local a = p.Parent
    if a and a:IsA("Model") then a = a.PrimaryPart or a:FindFirstChildWhichIsA("BasePart", true) end
    if not a then p.Style = Enum.ProximityPromptStyle.Default return end
    local bb = make("BillboardGui", {Adornee = a, AlwaysOnTop = true, Active = true, ResetOnSpawn = false,
        Size = buttonSize()}, gui.Parent)
    local b = make("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = DARK, TextColor3 = WHITE,
        Font = Enum.Font.GothamBold, TextScaled = true,
        Text = (p.ActionText ~= "" and p.ActionText or "Interact") .. (p.ObjectText ~= "" and "\n" .. p.ObjectText or "")}, bb)
    make("UICorner", {CornerRadius = UDim.new(0, 12)}, b)
    local function press(i)
        return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
    end
    shown[p] = {gui = bb, conns = {
        b.InputBegan:Connect(function(i) if press(i) then p:InputHoldBegin() end end),
        b.InputEnded:Connect(function(i) if press(i) then p:InputHoldEnd() end end),
        p.PromptButtonHoldBegan:Connect(function() b.BackgroundColor3 = Color3.fromRGB(150, 60, 230) end),
        p.PromptButtonHoldEnded:Connect(function() b.BackgroundColor3 = DARK end),
    }}
end)
on(PPS.PromptHidden, hide)

--// HITBOX (flat circle at your feet showing the reach)
local HEIGHT = 2   -- studs above the ground
local ring = make("CylinderHandleAdornment", {Height = 0.1, Transparency = 0.2,
    Color3 = Color3.fromRGB(185, 95, 255)}, gui)

local function updateHitbox()
    local char = LP.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    ring.Adornee = root
    if root then
        local hum = char:FindFirstChildOfClass("Humanoid")
        local toGround = (hum and hum.RigType == Enum.HumanoidRigType.R15 and hum.HipHeight or 2) + root.Size.Y / 2
        ring.CFrame = CFrame.new(0, -toGround + HEIGHT, 0) * CFrame.Angles(math.pi / 2, 0, 0)
    end
    ring.Visible = showHitbox and root ~= nil
    ring.Radius = RANGE
    ring.InnerRadius = math.max(RANGE - 0.4, 0)
end

--// AUTO INTERACT (checks where each prompt is right now, so walking brainrots work)
local WANT = {"steal", "grab", "collect", "pick", "take", "buy", "purchase"}
local saved, acc = {}, 0
local MAX_PER_FRAME = 10

local function position(p)
    local a = p.Parent
    if not a then return end
    if a:IsA("BasePart") then return a.Position end
    if a:IsA("Attachment") then return a.WorldPosition end
    if a:IsA("Model") then return a:GetPivot().Position end
end

local function fire(p)
    if fireproximityprompt then
        pcall(fireproximityprompt, p)
    else
        pcall(function() p:InputHoldBegin() p:InputHoldEnd() end)
    end
end

local function stopAuto()
    for p, v in pairs(saved) do
        pcall(function() p.HoldDuration, p.RequiresLineOfSight = v[1], v[2] end)
    end
    saved = {}
    acc = 0
end

on(RunService.Heartbeat, function(dt)
    if not auto then return end
    acc = math.min(acc + dt * rate, MAX_PER_FRAME)
    local n = math.floor(acc)
    if n < 1 then return end
    acc -= n
    local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if not root then return end
    for p in pairs(prompts) do
        local text = p.ActionText .. " " .. p.ObjectText
        local pos = position(p)
        if pos and p.Enabled and has(text, WANT) and not has(text .. " " .. p.Parent.Name, SKIP) then
            applyRange(p)
            if (pos - root.Position).Magnitude <= p.MaxActivationDistance then
                saved[p] = saved[p] or {p.HoldDuration, p.RequiresLineOfSight}
                p.HoldDuration, p.RequiresLineOfSight = 0, false
                for _ = 1, n do fire(p) end
            end
        end
    end
end)

--// LOW GRAPHICS (strong: flattens materials, kills shadows, effects, particles, textures, terrain detail)
local Lighting = game:GetService("Lighting")
local gfxOld, gfxSet, gfxQueue = {}, {}, {}
local gfxToken = 0
local brSet = {}   -- brainrot models: stay visible (textures kept) but stripped to the bare minimum
local CLOTHES = {Shirt = true, Pants = true, ShirtGraphic = true, CharacterMesh = true,
    Accessory = true, Accoutrement = true, Hat = true}
local LOOKS = {Decal = true, Texture = true, SurfaceAppearance = true}

local function isBrainrot(o)
    local inst = o
    for _ = 1, 10 do
        if not inst or inst == workspace or inst == game then return false end
        if brSet[inst] or inst.Name:lower():find("brainrot", 1, true) then return true end
        inst = inst.Parent
    end
    return false
end

local function isPlayerChar(m)
    return m ~= nil and m:IsA("Model") and Players:GetPlayerFromCharacter(m) ~= nil
end

local function lowOne(o)
    if gfxSet[o] then return end
    pcall(function()
        local cn = o.ClassName
        if CLOTHES[cn] and isPlayerChar(o.Parent) then
            gfxSet[o] = {removed = true, parent = o.Parent}
            o.Parent = nil
        elseif LOOKS[cn] then
            if isBrainrot(o) then return end   -- brainrots keep their look so they always show up
            if cn == "SurfaceAppearance" then
                gfxSet[o] = {removed = true, parent = o.Parent}
                o.Parent = nil
            else
                gfxSet[o] = {value = o.Transparency}
                o.Transparency = 1
            end
        elseif o:IsA("BasePart") then
            gfxSet[o] = {mat = o.Material, shadow = o.CastShadow, refl = o.Reflectance}
            o.Material, o.CastShadow, o.Reflectance = Enum.Material.SmoothPlastic, false, 0
            if o:IsA("MeshPart") then o.RenderFidelity = Enum.RenderFidelity.Performance end
        elseif o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Fire")
            or o:IsA("Smoke") or o:IsA("Sparkles") or o:IsA("PostEffect") or o:IsA("Atmosphere")
            or o:IsA("PointLight") or o:IsA("SpotLight") or o:IsA("SurfaceLight") then
            gfxSet[o] = {value = o.Enabled}
            o.Enabled = false
        end
    end)
end

local function restoreOne(o, v)
    pcall(function()
        if v.removed then
            o.Parent = v.parent
        elseif v.mat then
            o.Material, o.CastShadow, o.Reflectance = v.mat, v.shadow, v.refl
        elseif o:IsA("Decal") or o:IsA("Texture") then
            o.Transparency = v.value
        else
            o.Enabled = v.value
        end
    end)
end

-- a prompt was found on this model, so it's a brainrot: give back anything that was hidden on it
markBrainrot = function(model)
    if brSet[model] then return end
    brSet[model] = true
    for _, d in ipairs(model:GetDescendants()) do
        local v = gfxSet[d]
        if v and LOOKS[d.ClassName] then
            restoreOne(d, v)
            gfxSet[d] = nil
        end
    end
end

local function setLowGfx(v)
    lowGfx = v
    gfxToken += 1
    local token = gfxToken
    if v then
        pcall(function()
            gfxOld.Shadows = Lighting.GlobalShadows
            gfxOld.Brightness = Lighting.Brightness
            gfxOld.FogEnd = Lighting.FogEnd
            gfxOld.Quality = settings().Rendering.QualityLevel
            Lighting.GlobalShadows = false
            Lighting.FogEnd = 9e9
            settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
        end)
        pcall(function()
            local t = workspace.Terrain
            gfxOld.Deco, gfxOld.WW, gfxOld.WR, gfxOld.WT = t.Decoration, t.WaterWaveSize, t.WaterReflectance, t.WaterTransparency
            t.Decoration, t.WaterWaveSize, t.WaterReflectance, t.WaterTransparency = false, 0, 0, 1
        end)
        task.spawn(function()
            local count = 0
            for _, d in ipairs(game:GetDescendants()) do
                if gfxToken ~= token then return end
                if not d:IsDescendantOf(gui) and not d:IsDescendantOf(LP) then lowOne(d) end
                count += 1
                if count % 400 == 0 then task.wait() end
            end
        end)
    else
        pcall(function()
            Lighting.GlobalShadows, Lighting.FogEnd = gfxOld.Shadows, gfxOld.FogEnd
            settings().Rendering.QualityLevel = gfxOld.Quality
            local t = workspace.Terrain
            t.Decoration, t.WaterWaveSize, t.WaterReflectance, t.WaterTransparency = gfxOld.Deco, gfxOld.WW, gfxOld.WR, gfxOld.WT
        end)
        task.spawn(function()
            local count = 0
            for o, val in pairs(gfxSet) do
                restoreOne(o, val)
                gfxSet[o] = nil
                count += 1
                if count % 400 == 0 then task.wait() end
            end
        end)
    end
end

on(game.DescendantAdded, function(d)
    if lowGfx and not d:IsDescendantOf(gui) then lowOne(d) end
end)

--// UI
local ROW, GREEN = Color3.fromRGB(62, 30, 94), Color3.fromRGB(150, 60, 230)   -- purple (GREEN = "ON" colour)

local function round(o) make("UICorner", {CornerRadius = UDim.new(0, 8)}, o) return o end
local function button(props, parent)
    props.BackgroundColor3 = props.BackgroundColor3 or ROW
    props.TextColor3, props.Font, props.TextSize = WHITE, Enum.Font.GothamBold, 13
    props.BorderSizePixel = 0
    return round(make("TextButton", props, parent))
end
local function label(text, y, parent)
    return make("TextLabel", {Text = text, Size = UDim2.fromOffset(110, 30), Position = UDim2.fromOffset(12, y),
        BackgroundTransparency = 1, TextColor3 = WHITE, Font = Enum.Font.GothamMedium, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left}, parent)
end

local panel = round(make("Frame", {Size = UDim2.fromOffset(210, 268), Position = UDim2.new(1, -220, 0.5, -134),
    BackgroundColor3 = DARK, BorderSizePixel = 0, Active = true}, gui))
local title = label("Flurry’s Auto Farmer", 4, panel)
title.Size = UDim2.fromOffset(158, 30)
title.TextScaled = true
title.Font = Enum.Font.GothamBlack
local mini = button({Text = "-", Size = UDim2.fromOffset(28, 24), Position = UDim2.new(1, -36, 0, 7)}, panel)
local bubble = button({Text = "+", Size = UDim2.fromOffset(42, 42), Position = UDim2.new(1, -52, 0.5, -96),
    BackgroundColor3 = DARK, Visible = false}, gui)
on(mini.Activated, function() panel.Visible, bubble.Visible = false, true end)
local home = panel.Position
on(bubble.Activated, function()   -- also brings the panel back if you dragged it off the screen
    panel.Position = home
    panel.Visible, bubble.Visible = true, false
end)
pcall(function()   -- let the panel slide past the screen edges instead of being cut off at the safe area
    gui.ScreenInsets = Enum.ScreenInsets.None
    gui.ClipToDeviceSafeArea = false
end)

local function toggle(y, name, get, set)
    label(name, y, panel)
    local b = button({Size = UDim2.fromOffset(70, 30), Position = UDim2.new(1, -82, 0, y)}, panel)
    local function refresh()
        b.Text = get() and "ON" or "OFF"
        b.BackgroundColor3 = get() and GREEN or ROW
    end
    on(b.Activated, function() set(not get()) refresh() end)
    refresh()
    return refresh
end

toggle(38, "Show hitbox", function() return showHitbox end, function(v) showHitbox = v updateHitbox() end)

local antiDie = false
local ANCHOR_BLOCK = {}   -- saved humanoid values while anchored
local lockCF
local function enforceAnchor()
    if not anchored then return end
    local char = LP.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.WalkSpeed, hum.JumpPower, hum.JumpHeight, hum.AutoRotate = 0, 0, 0, false
        hum.Jump = false
        hum:Move(Vector3.zero)
    end
    root.Anchored = true   -- stays anchored even if a flying gear tries to undo it
    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
    if lockCF and root.CFrame ~= lockCF then root.CFrame = lockCF end   -- undo any gear teleporting/pushing you
end

local function tell(name, value)   -- asks the server (SafeMode.server.lua) to protect you
    local r = game:GetService("ReplicatedStorage"):FindFirstChild("SafeMode")
    if r then r:FireServer(name, value) elseif value then warn("SafeMode.server.lua is not running") end
end

local function setReset(allowed)   -- Roblox's Reset Character button
    pcall(function() game:GetService("StarterGui"):SetCore("ResetButtonCallback", allowed) end)
end

local function setAnchor(v)
    anchored = v
    tell("Anchor", v)
    setReset(not (v or antiDie))
    local char = LP.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if v then
        lockCF = root and root.CFrame
        if hum then
            ANCHOR_BLOCK = {hum.WalkSpeed, hum.JumpPower, hum.JumpHeight, hum.AutoRotate}
        end
        enforceAnchor()
    else
        lockCF = nil
        if root then root.Anchored = false end
        if hum then
            local SP = game:GetService("StarterPlayer")
            local speed, power, height = ANCHOR_BLOCK[1], ANCHOR_BLOCK[2], ANCHOR_BLOCK[3]
            -- if you were stunned when anchoring, don't restore 0 (you'd stay stuck)
            hum.WalkSpeed = (speed and speed > 0) and speed or SP.CharacterWalkSpeed
            hum.JumpPower = (power and power > 0) and power or SP.CharacterJumpPower
            hum.JumpHeight = (height and height > 0) and height or SP.CharacterJumpHeight
            hum.AutoRotate = true
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
        ANCHOR_BLOCK = {}
    end
end
on(RunService.Stepped, enforceAnchor)
on(RunService.Heartbeat, enforceAnchor)
local refreshAnchor = toggle(76, "Anchor", function() return anchored end, setAnchor)

toggle(114, "Auto interact", function() return auto end, function(v)
    auto = v
    if not v then stopAuto() end
end)
toggle(152, "Low graphics", function() return lowGfx end, setLowGfx)

--// ANTI DIE (damage is blocked by the server; this part only rescues you from the void)
local safeCF, guarded = nil, nil

local function releaseHumanoid()
    if guarded then pcall(function() guarded:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end) end
    guarded = nil
end

on(RunService.Heartbeat, function()
    if not antiDie then return end
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then return end
    if guarded ~= hum then
        guarded, safeCF = hum, nil
    end
    if root.Position.Y < workspace.FallenPartsDestroyHeight + 60 then   -- falling into the void
        if safeCF then
            root.AssemblyLinearVelocity = Vector3.zero
            root.CFrame = safeCF + Vector3.new(0, 3, 0)
        end
    elseif hum.FloorMaterial ~= Enum.Material.Air then
        safeCF = root.CFrame
    end
end)

toggle(190, "Anti die", function() return antiDie end, function(v)
    antiDie = v
    tell("AntiDie", v)
    setReset(not (v or anchored))
    if not v then releaseHumanoid() end
end)

toggle(228, "Anti ragdoll", function() return AR.on end, function(v)
    if AR.set then AR.set(v) end
end)
AR.isAnchored = function() return anchored end

-- after respawning: anchor starts off again and the hitbox moves to the new character
local function newCharacter(char)
    anchored, lockCF, ANCHOR_BLOCK = false, nil, {}
    tell("Anchor", false)
    setReset(not antiDie)
    refreshAnchor()
    char:WaitForChild("HumanoidRootPart", 10)
    updateHitbox()
end
on(LP.CharacterAdded, newCharacter)
if LP.Character then task.spawn(newCharacter, LP.Character) end

-- drag by the title
local dragFrom, startPos
on(title.InputBegan, function(i)
    if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
        dragFrom, startPos = i.Position, panel.Position
    end
end)
on(UIS.InputChanged, function(i)
    if dragFrom and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
        local d = i.Position - dragFrom
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
on(UIS.InputEnded, function(i)
    if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
        dragFrom = nil
    end
end)
title.Active = true

on(UIS.InputBegan, function(i, typing)
    if not typing and i.KeyCode == Enum.KeyCode.RightShift then gui.Enabled = not gui.Enabled end
end)

on(workspace.DescendantAdded, track)
on(workspace.DescendantRemoving, function(p)
    hide(p)
    prompts[p], styled[p], saved[p] = nil, nil, nil
end)
for _, d in ipairs(workspace:GetDescendants()) do track(d) end

-- undo everything if the script is run again
gui.Destroying:Connect(function()
    if anchored then setAnchor(false) end
    auto = false
    stopAuto()
    if lowGfx then setLowGfx(false) end
    antiDie = false
    tell("AntiDie", false)
    setReset(true)
    releaseHumanoid()
    for _, c in ipairs(conns) do c:Disconnect() end
    for p in pairs(shown) do hide(p) end
    for p, d in pairs(prompts) do p.MaxActivationDistance = d end
    for p in pairs(styled) do p.Style = Enum.ProximityPromptStyle.Default end
end)

end)

--==================== ANTI RAGDOLL ====================
task.spawn(function()
--// Anti Ragdoll only (taken from Flurry's Hub)
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LP = Players.LocalPlayer
local FH = {}
local S = {antiRagdoll = false}
local A1 = Color3.fromRGB(80, 255, 190)

local parentGui
do
    local ok, res = pcall(function() return gethui and gethui() end)
    parentGui = (ok and res) or LP:WaitForChild("PlayerGui")
end
local old = parentGui:FindFirstChild("FlurryAntiRagdoll")
if old then old:Destroy() end

local conns = {}
local function on(signal, fn) local c = signal:Connect(fn) table.insert(conns, c) return c end


local BAD_STATES = {
    [Enum.HumanoidStateType.Ragdoll] = true,
    [Enum.HumanoidStateType.FallingDown] = true,
    [Enum.HumanoidStateType.PlatformStanding] = true,
    [Enum.HumanoidStateType.Physics] = true,
}

-- FLYABLE ITEMS (flying carpet / jetpack / glider ...): while one is equipped the hub stops fighting it
-- (no speed override, no Anti Ragdoll mover removal, no Laser Cape re-equip).
FH.FLY_WORDS = {"fly", "flight", "carpet", "jetpack", "glider", "hover", "broom", "cloud", "rocket", "heli", "propeller", "balloon", "wing", "parachute", "drone"}
FH.MOVER_CLASSES = {BodyVelocity = true, BodyForce = true, BodyThrust = true, BodyGyro = true, BodyPosition = true, LinearVelocity = true,
    VectorForce = true, AlignPosition = true, AlignOrientation = true, BodyAngularVelocity = true, AngularVelocity = true}
function FH.isFlyName(n)
    n = n:lower():gsub("[^%a]", "")
    for _, w in ipairs(FH.FLY_WORDS) do if n:find(w, 1, true) then return true end end
    return false
end
FH.flyToolCache = setmetatable({}, {__mode = "k"})
function FH.flyItem(force)
    local now = os.clock()
    if not force and FH.flyCheckAt and now - FH.flyCheckAt < 0.1 then return now < (FH.flyUntil or 0) end
    FH.flyCheckAt = now
    local char, flying = LP.Character, false
    if char then
        for _, t in ipairs(char:GetChildren()) do
            if t:IsA("Tool") then
                local c = FH.flyToolCache[t]
                if c == nil then
                    c = FH.isFlyName(t.Name)
                    if not c then
                        for _, d in ipairs(t:GetDescendants()) do if FH.MOVER_CLASSES[d.ClassName] then c = true break end end
                    end
                    FH.flyToolCache[t] = c
                end
                if c then flying = true break end
            end
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum:GetState() == Enum.HumanoidStateType.Flying then flying = true end
    end
    if flying then FH.flyUntil = now + 0.6 end   -- short latch so it never flickers
    return now < (FH.flyUntil or 0)
end
function FH.flyNow(force) return FH.flyItem(force) end

local RAGDOLL_WORDS = {"ragdoll", "stun", "knock", "faint", "stagger"}
local function ragdollName(n)
    n = n:lower()
    for _, w in ipairs(RAGDOLL_WORDS) do if n:find(w, 1, true) then return true end end
    return false
end
-- HIT BOX: while you are being ragdolled / hit, a box around your character is shown (only you see it)
-- and stays up until the ragdoll is over.
local hitBox, ragSeen = nil, 0
local function markRagdoll() ragSeen = os.clock() end
local function hideHitbox() if hitBox then hitBox.Visible = false end end
function FH.updateHitbox(char)
    if os.clock() - ragSeen >= 0.35 then hideHitbox() return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    if not hitBox or hitBox.Parent ~= root then
        if hitBox then pcall(function() hitBox:Destroy() end) end
        hitBox = Instance.new("BoxHandleAdornment")
        hitBox.Name = "FlurryHitbox"
        hitBox.Adornee = root
        hitBox.AlwaysOnTop = true
        hitBox.ZIndex = 5
        hitBox.Color3 = A1
        hitBox.Transparency = 0.4
        hitBox.Parent = root
    end
    local ok, cf, size = pcall(function() return char:GetBoundingBox() end)
    if ok then
        hitBox.CFrame = root.CFrame:ToObjectSpace(cf)
        hitBox.Size = size
    else
        hitBox.CFrame, hitBox.Size = CFrame.new(), root.Size
    end
    hitBox.Visible = true
end

local arLast, ctrlT = 0, 0
local function antiRagdoll(char, hum)
    -- a flyable item is equipped: leave your character alone so the item works
    if FH.flyNow() then
        if not FH.flyWas then
            FH.flyWas = true
            pcall(function()
                hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
            end)
        end
        hideHitbox()
        return
    end
    FH.flyWas = false
    -- every frame: block the ragdoll states and get back up instantly
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
    end)
    if BAD_STATES[hum:GetState()] or hum.PlatformStand then
        markRagdoll()
        hum.PlatformStand = false
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
    end
    local root = char:FindFirstChild("HumanoidRootPart")
    local held = AR.isAnchored and AR.isAnchored()   -- don't fight the Anchor setting
    if not held then
        if root and root.Anchored then root.Anchored = false end
        if not hum.AutoRotate then hum.AutoRotate = true end
        -- stuns usually zero your movement: put it back
        if hum.WalkSpeed < 1 then hum.WalkSpeed = 16 end
        if hum.UseJumpPower then
            if hum.JumpPower < 1 then hum.JumpPower = 50 end
        elseif hum.JumpHeight < 0.5 then
            hum.JumpHeight = 7.2
        end
    end

    FH.updateHitbox(char)

    -- Steal a Brainrot style hits (bat / slap / lasers): they ragdoll you AND throw you with a big velocity.
    -- While a hit is active, cancel the throw and the spin so you stay where you were.
    if root and os.clock() - ragSeen < 0.35 then
        local v = root.AssemblyLinearVelocity
        if Vector3.new(v.X, 0, v.Z).Magnitude > 60 or v.Y > 60 then
            -- keep walking the way you're steering instead of stopping dead
            local move = hum.MoveDirection * hum.WalkSpeed
            root.AssemblyLinearVelocity = Vector3.new(move.X, math.min(v.Y, 0), move.Z)
        end
        root.AssemblyAngularVelocity = Vector3.zero
        if hum.Sit then hum.Sit = false end
        -- stuns often disable your controls: switch them back on
        local t = os.clock()
        if t - ctrlT > 0.25 then
            ctrlT = t
            pcall(function()
                local ps = LP:FindFirstChild("PlayerScripts")
                local pm = ps and ps:FindFirstChild("PlayerModule")
                if pm then require(pm):GetControls():Enable() end
            end)
        end
    end

    -- 20x per second: undo how games usually ragdoll you (flags, constraints, disabled joints)
    local now = os.clock()
    if now - arLast < 0.05 then return end
    arLast = now
    for _, holder in ipairs({char, hum}) do
        for name, v in pairs(holder:GetAttributes()) do
            if v == true and ragdollName(name) then markRagdoll() holder:SetAttribute(name, false) end
        end
    end
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("Motor6D") then
            if not d.Enabled then d.Enabled = true markRagdoll() end
        elseif d:IsA("BallSocketConstraint") then
            if d.Enabled then d.Enabled = false markRagdoll() end
        elseif d:IsA("BoolValue") and d.Value and ragdollName(d.Name) then
            markRagdoll()
            d.Value = false
        end
    end
end

local hookedChars = setmetatable({}, {__mode = "k"})
function FH.hookCharacter(char)
    if hookedChars[char] then return end
    hookedChars[char] = true
    local hum = char:WaitForChild("Humanoid", 5)
    if not hum then return end
    hum.StateChanged:Connect(function(_, new)
        if S.antiRagdoll and BAD_STATES[new] and not FH.flyNow(true) then
            markRagdoll()
            pcall(function()
                hum.PlatformStand = false
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            end)
        end
    end)
    local function guard(d, isNew)
        if isNew and S.antiRagdoll and d.Parent and d.Parent:IsA("BasePart") and not d:FindFirstAncestorOfClass("Tool")
            and not FH.flyNow(true) and not FH.isFlyName(d.Name)
            and (d:IsA("BodyVelocity") or d:IsA("BodyForce") or d:IsA("BodyThrust") or d:IsA("LinearVelocity")
                or d:IsA("VectorForce") or d:IsA("BodyAngularVelocity") or d:IsA("AngularVelocity")) then
            -- knockback mover the game attached to your body: remove it before it moves you
            markRagdoll()
            task.defer(function() pcall(function() d:Destroy() end) end)
            return
        end
        if d:IsA("Motor6D") then
            d:GetPropertyChangedSignal("Enabled"):Connect(function()
                if S.antiRagdoll and not d.Enabled then markRagdoll() d.Enabled = true end
            end)
        elseif d:IsA("BallSocketConstraint") then
            if S.antiRagdoll then if d.Enabled then markRagdoll() end d.Enabled = false end
        elseif d:IsA("BoolValue") and ragdollName(d.Name) then
            d:GetPropertyChangedSignal("Value"):Connect(function()
                if S.antiRagdoll and d.Value then markRagdoll() d.Value = false end
            end)
        end
    end
    for _, d in ipairs(char:GetDescendants()) do guard(d) end
    char.DescendantAdded:Connect(function(d) guard(d, true) end)
    for _, holder in ipairs({char, hum}) do
        holder.AttributeChanged:Connect(function(name)
            if S.antiRagdoll and ragdollName(name) and holder:GetAttribute(name) == true then
                markRagdoll()
                holder:SetAttribute(name, false)
            end
        end)
    end
end
if LP.Character then task.spawn(FH.hookCharacter, LP.Character) end
on(LP.CharacterAdded, function(c) task.spawn(FH.hookCharacter, c) end)

--// THE ONE SETTING
local gui = Instance.new("ScreenGui")
gui.Name = "FlurryAntiRagdoll"
gui.ResetOnSpawn = false
gui.Parent = parentGui

local function restore()
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    hideHitbox()
    if not hum then return end
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
        Workspace.CurrentCamera.CameraSubject = hum
    end)
end

AR.set = function(v)
    S.antiRagdoll, AR.on = v, v
    if not v then restore() end
end

on(RunService.Heartbeat, function()
    if not S.antiRagdoll then return end
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end
    antiRagdoll(char, hum)
    -- only while ragdolled: follow the body part that is moving, then go back to normal
    local cam = Workspace.CurrentCamera
    if not cam then return end
    if BAD_STATES[hum:GetState()] or hum.PlatformStand or os.clock() - ragSeen < 0.35 then
        local now = cam.CameraSubject
        -- keep the current part while it's still moving, so the view doesn't flick around
        if now and now:IsA("BasePart") and now.Parent == char and now.AssemblyLinearVelocity.Magnitude > 2 then return end
        local best = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
        local speed = best and best.AssemblyLinearVelocity.Magnitude or 0
        for _, d in ipairs(char:GetChildren()) do
            if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.AssemblyLinearVelocity.Magnitude > speed + 2 then
                best, speed = d, d.AssemblyLinearVelocity.Magnitude
            end
        end
        if best then cam.CameraSubject = best end
    elseif cam.CameraSubject ~= hum then
        cam.CameraSubject = hum
    end
end)

-- running the script again shuts this copy down first
gui.Destroying:Connect(function()
    S.antiRagdoll = false
    restore()
    for _, c in ipairs(conns) do c:Disconnect() end
end)

end)
