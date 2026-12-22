--[[  svclutchers merry shitness v6 (WindUI, full)
      Slap Royale (9431156611)
      slap aura / auto slap / auto win / hitbox changer / item esp / item tp / player stats /
      crate aura / fast crate / bombs / bomb bus / fling / speed / fly / anti votekick / anti kick
      RightShift toggles the window
]]

local Players      = game:GetService("Players")
local RS           = game:GetService("ReplicatedStorage")
local UIS          = game:GetService("UserInputService")
local Debris       = game:GetService("Debris")
local RunService   = game:GetService("RunService")
local CoreGui      = game:GetService("CoreGui")
local LP           = Players.LocalPlayer

local BOMB_WORDS   = {"bomb","grenade","tnt","mine"}
local ITEM_WORDS   = {"apple","bandage","potion","kit","crystal","boba","essence","strength",
                      "speed","jump","heal","food","item","shield","forcefield","mushroom","berry"}
local CRATE_WORDS  = {"crate","chest","box"}
local HAZARD_WORDS = {"acid","lava","void"}

-- ---------- WindUI ----------
local WindUI
for _, url in next, {
    "https://github.com/Footagesus/WindUI/releases/latest/download/main.lua",
    "https://raw.githubusercontent.com/Footagesus/WindUI/main/main.lua",
} do
    local ok, res = pcall(function() return loadstring(game:HttpGet(url))() end)
    if ok and type(res) == "table" then WindUI = res break end
end
if not WindUI then
    return warn("[SVC] WindUI failed to load — check your executor's HttpGet")
end

if getgenv().SVC then
    pcall(function() getgenv().SVC.window:Destroy() end)
    pcall(function() if getgenv().SVC.pad then getgenv().SVC.pad:Destroy() end end)
end

local S = {
    antiKick=true, antiVote=true,
    bombBus=false, collecting=false,
    speed={on=true, value=30, mode="Velocity"},
    fly={on=false, speed=45, mode="align"},
    itemESP=true, statsESP=true, crateAura=false, fastCrate=false,
    autoHeal=true, healAt=45, antiHazard=false, antiVoid=false,
}
getgenv().SVC = S

local function note(text, icon)
    pcall(function() WindUI:Notify({Title="svc", Content=text, Duration=4, Icon=icon or "info"}) end)
end

local function char()
    local c = LP.Character
    if not c then return end
    local r, h = c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
    if r and h and h.Health > 0 then return c, r, h end
end

local function match(words)
    return function(n)
        for _, w in next, words do if n:find(w) then return true end end
        return false
    end
end

local function findBus()
    for _, v in next, workspace:GetDescendants() do
        if v:IsA("BasePart") and string.lower(v.Name):find("bus") then return v end
    end
end

local function promptPart(pr)
    local p = pr.Parent
    while p and not p:IsA("BasePart") do p = p.Parent end
    return p
end

local function firePrompt(pr)
    if fireproximityprompt then pcall(fireproximityprompt, pr)
    else pcall(function() pr:InputHoldBegin(); task.wait(0.1); pr:InputHoldEnd() end) end
end

local function activateTool()
    local c = LP.Character
    local t = c and c:FindFirstChildOfClass("Tool")
    if t then pcall(function() t:Activate() end) end
end


-- ---------- window ----------
local Window = WindUI:CreateWindow({
    Title = "svclutchers MERRY SHITNESS MOVEMENT",
    Icon = "leaf",
    Author = "svc",
    Folder = "SVC",
    Size = UDim2.fromOffset(540, 400),
    Transparent = true,
    Theme = "Dark",
    SideBarWidth = 168,
    HasOutline = true,
    ToggleKey = Enum.KeyCode.RightShift,
})
S.window = Window

-- ---------- protection ----------
local pTab = Window:Tab({Title="Protection", Icon="shield"})
pTab:Section({Title="Kick"})
pTab:Toggle({Title="Anti Votekick", Desc="Auto-votes No on any vote against you", Value=true,
    Callback=function(v) S.antiVote = v end})
pTab:Toggle({Title="Anti Kick", Desc="Swallows client-side Kick calls", Value=true,
    Callback=function(v) S.antiKick = v end})

pcall(function()
    local old
    old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if getnamecallmethod() == "Kick" and self == LP and S.antiKick then
            note("blocked kick: "..tostring((...)), "shield")
            return nil
        end
        return old(self, ...)
    end))
end)

local function clickBtn(b)
    if not pcall(function() b:Activate() end) then
        pcall(function() for _, c in next, getconnections(b.MouseButton1Click) do c:Fire() end end)
    end
end

local function voteAncestor(d)
    local p = d
    for _ = 1, 7 do
        p = p.Parent
        if not p then return false end
        if string.lower(p.Name):find("vote") then return true end
    end
    return false
end

task.spawn(function()
    local seen = {}
    while true do
        task.wait(0.15)
        if S.antiVote then
            for _, root in next, {CoreGui, LP:FindFirstChild("PlayerGui")} do
                if root then
                    for _, d in next, root:GetDescendants() do
                        if d:IsA("TextButton") and d.Visible and d.AbsoluteSize.Magnitude > 0 then
                            local t = string.lower(d.Text)
                            if t:find("no") and not t:find("yes") and (voteAncestor(d) or t == "no") then
                                local now = os.clock()
                                if not seen[d] or now - seen[d] > 2 then seen[d] = now; clickBtn(d) end
                            end
                        end
                    end
                end
            end
        end
    
-- ---------- movement ----------
local mTab = Window:Tab({Title="Movement", Icon="move"})
local held = {fwd=0, back=0, left=0, right=0, up=0, down=0}
local speedBV, speedConn, flyBV, flyBG, flyConn, flyAP, flyAO, flyAtt

local function clearSpeed()
    if speedBV then speedBV:Destroy(); speedBV = nil end
    if speedConn then speedConn:Disconnect(); speedConn = nil end
end

local function stopFly()
    if flyBV then flyBV:Destroy(); flyBV = nil end
    if flyBG then flyBG:Destroy(); flyBG = nil end
    if flyAP then flyAP:Destroy(); flyAP = nil end
    if flyAO then flyAO:Destroy(); flyAO = nil end
    if flyAtt then flyAtt:Destroy(); flyAtt = nil end
    if flyConn then flyConn:Disconnect(); flyConn = nil end
    local _, _, hum = char()
    if hum then
        pcall(function() hum.PlatformStand = false end)
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    end
end

local function applySpeed()
    clearSpeed()
    local _, root, hum = char()
    if not root or not hum then return end
    if S.speed.mode == "Property" then
        hum.WalkSpeed = S.speed.value
        speedConn = hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
            if S.speed.on and math.abs(hum.WalkSpeed - S.speed.value) > 0.5 then
                hum.WalkSpeed = S.speed.value
            end
        end)
    else
        hum.WalkSpeed = 16
        speedBV = Instance.new("BodyVelocity")
        speedBV.MaxForce = Vector3.new(1e5, 0, 1e5)
        speedBV.P = 1250
        speedBV.Parent = root
        speedConn = RunService.Heartbeat:Connect(function()
            if not speedBV then return end
            local mv = hum.MoveDirection
            speedBV.Velocity = (mv.Magnitude > 0.05) and (mv.Unit * S.speed.value) or Vector3.zero
        end)
    end
end

local function flyDir(cam)
    local cf = cam.CFrame
    local d = Vector3.zero
    if held.fwd == 1 or UIS:IsKeyDown(Enum.KeyCode.W) then d += cf.LookVector end
    if held.back == 1 or UIS:IsKeyDown(Enum.KeyCode.S) then d -= cf.LookVector end
    if held.right == 1 or UIS:IsKeyDown(Enum.KeyCode.D) then d += cf.RightVector end
    if held.left == 1 or UIS:IsKeyDown(Enum.KeyCode.A) then d -= cf.RightVector end
    if held.up == 1 or UIS:IsKeyDown(Enum.KeyCode.Space) then d += Vector3.yAxis end
    if held.down == 1 or UIS:IsKeyDown(Enum.KeyCode.LeftControl) then d -= Vector3.yAxis end
    return d
end

local function startFly()
    local _, root, hum = char()
    if not root or not hum then return end
    if S.speed.on then clearSpeed() end
    hum.PlatformStand = true

    if S.fly.mode == "CFrame" then
        flyConn = RunService.RenderStepped:Connect(function(dt)
            local cam = workspace.CurrentCamera
            if not (cam and root.Parent) then return end
            local d = flyDir(cam)
            if d.Magnitude > 0.05 then
                root.CFrame = root.CFrame + d.Unit * S.fly.speed * math.min(dt, 0.1)
            end
        end)
    elseif S.fly.mode == "Align" then
        flyAtt = Instance.new("Attachment"); flyAtt.Parent = root
        flyAP = Instance.new("AlignPosition")
        flyAP.Mode = Enum.PositionAlignmentMode.OneAttachment
        flyAP.Attachment0 = flyAtt
        flyAP.MaxForce = 1e6
        flyAP.Responsiveness = 30
        flyAP.Position = root.Position
        flyAP.Parent = root
        flyAO = Instance.new("AlignOrientation")
        flyAO.Mode = Enum.OrientationAlignmentMode.OneAttachment
        flyAO.Attachment0 = flyAtt
        flyAO.MaxTorque = 1e6
        flyAO.Responsiveness = 30
        flyAO.Parent = root
        flyConn = RunService.RenderStepped:Connect(function()
            local cam = workspace.CurrentCamera
            if not (cam and flyAP and root.Parent) then return end
            local d = flyDir(cam)
            flyAP.Position = (d.Magnitude > 0.05) and (root.Position + d.Unit * 6) or root.Position
            flyAO.CFrame = cam.CFrame
        end)
    else
        flyBV = Instance.new("BodyVelocity")
        flyBV.MaxForce = Vector3.new(1e5, 1e5, 1e5); flyBV.P = 1250; flyBV.Parent = root
        flyBG = Instance.new("BodyGyro")
        flyBG.MaxTorque = Vector3.new(1e5, 1e5, 1e5); flyBG.P = 3000; flyBG.D = 250; flyBG.Parent = root
        flyConn = RunService.RenderStepped:Connect(function()
            local cam = workspace.CurrentCamera
            if not (cam and flyBV and root.Parent) then return end
            local d = flyDir(cam)
            flyBV.Velocity = (d.Magnitude > 0.05) and (d.Unit * S.fly.speed) or Vector3.zero
            flyBG.CFrame = cam.CFrame
        end)
    end
end

mTab:Section({Title="Speed"})
mTab:Toggle({Title="Speed", Value=false, Callback=function(v)
    S.speed.on = v
    if v then applySpeed() else clearSpeed(); local _,_,h = char(); if h then h.WalkSpeed = 16 end end
end})
mTab:Dropdown({Title="Speed Mode", Values={"Velocity","Property"}, Value="Velocity",
    Callback=function(v) S.speed.mode = v; if S.speed.on then applySpeed() end end})
mTab:Slider({Title="Speed Value", Step=5, Value={Min=20, Max=40, Default=30},
    Callback=function(v) S.speed.value = v; if S.speed.on then applySpeed() end end})

mTab:Section({Title="Fly"})
mTab:Toggle({Title="Fly", Value=false, Callback=function(v)
    S.fly.on = v; if v then startFly() else stopFly() end
end})
mTab:Dropdown({Title="Fly Mode", Values={"CFrame","Align","Velocity"}, Value="CFrame",
    Callback=function(v) S.fly.mode = v; if S.fly.on then stopFly(); startFly() end end})
mTab:Slider({Title="Fly Speed", Step=5, Value={Min=15, Max=120, Default=45},
    Callback=function(v) S.fly.speed = v end})

mTab:Section({Title="Utility"})
mTab:Button({Title="Instant Land", Callback=function()
    local _, root = char()
    if not root then return end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LP.Character}
    local hit = workspace:Raycast(root.Position, Vector3.new(0,-400,0), params)
    if hit then root.CFrame = CFrame.new(hit.Position + Vector3.new(0,3,0)) end
end})
mTab:Button({Title="Lobby Hide", Callback=function()
    local _, root = char()
    if root then root.CFrame = CFrame.new(0, 600, 0) end
end})

-- touch pad
local pad = Instance.new("ScreenGui")
pad.Name = "SVCPad"
pad.ResetOnSpawn = false
pad.Parent = (gethui and gethui()) or CoreGui
S.pad = pad

local padFrame = Instance.new("Frame")
padFrame.Size = UDim2.fromOffset(174, 132)
padFrame.Position = UDim2.new(1, -188, 1, -160)
padFrame.BackgroundTransparency = 1
padFrame.Visible = false
padFrame.Parent = pad

local function holdBtn(txt, x, y, key)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(42,42)
    b.Position = UDim2.fromOffset(x,y)
    b.BackgroundColor3 = Color3.fromRGB(24,24,30)
    b.BackgroundTransparency = 0.25
    b.Text = txt
    b.TextSize = 18
    b.Font = Enum.Font.GothamBold
    b.TextColor3 = Color3.fromRGB(126,205,148)
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Parent = padFrame
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1,0); c.Parent = b
    b.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
            held[key] = 1
        end
    end)
    b.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
            held[key] = 0
        end
    end)
end
holdBtn("▲",66,0,"fwd"); holdBtn("◀",20,45,"left"); holdBtn("▶",112,45,"right")
holdBtn("▼",66,90,"back"); holdBtn("↑",160,20,"up"); holdBtn("↓",160,70,"down")

task.spawn(function()
    while true do
        task.wait(0.2)
        padFrame.Visible = S.fly.on
    end
end)

-- ---------- visuals ----------
local vTab = Window:Tab({Title="Visuals", Icon="eye"})
local function tag(part, text, color)
    local bb = Instance.new("BillboardGui")
    bb.Name = "SVC"
    bb.Size = UDim2.fromOffset(110, 26)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 500
    bb.Parent = part
    local t = Instance.new("TextLabel")
    t.Size = UDim2.fromScale(1,1)
    t.BackgroundTransparency = 1
    t.Text = text
    t.TextScaled = true
    t.Font = Enum.Font.GothamBold
    t.TextColor3 = color or Color3.new(1,1,1)
    t.TextStrokeTransparency = 0.5
    t.Parent = bb
    return bb
end

local function clearTags()
    for _, v in next, workspace:GetDescendants() do
        if v:IsA("BillboardGui") and v.Name == "SVC" then v:Destroy() end
    end
end

vTab:Toggle({Title="Item ESP", Value=false, Callback=function(v)
    S.itemESP = v
    if not v then clearTags() end
end})
vTab:Toggle({Title="Player Stats", Value=false, Callback=function(v)
    S.statsESP = v
    if not v then clearTags() end
end})

task.spawn(function()
    while true do
        task.wait(0.6)
        if S.itemESP then
            local _, root = char()
            local n = 0
            for _, v in next, workspace:GetDescendants() do
                if n > 70 then break end
                if v:IsA("BasePart") and match(ITEM_WORDS)(string.lower(v.Name))
                and v.Anchored and not v.CanCollide and not v:FindFirstChild("SVC") then
                    local d = root and math.floor((v.Position - root.Position).Magnitude) or 0
                    tag(v, v.Name.." ["..d.."m]", Color3.fromRGB(255,210,120))
                    n = n + 1
                end
            end
        end
        if S.statsESP then
            for _, p in next, Players:GetPlayers() do
                if p ~= LP and p.Character then
                    local hrp = p.Character:FindFirstChild("HumanoidRootPart")
                    local hum = p.Character:FindFirstChildOfClass("Humanoid")
                    if hrp and hum then
                        local bb = hrp:FindFirstChild("SVC")
                        if not bb then bb = tag(hrp, "", Color3.fromRGB(140,220,255)) end
                        local lbl = bb:FindFirstChildOfClass("TextLabel")
                        if lbl then lbl.Text = p.Name.." | "..math.floor(hum.Health).."hp" end
                    end
                end
            end
        end
    end
end)



-- ---------- auto ----------
local aTab = Window:Tab({Title="Auto", Icon="bot"})
aTab:Section({Title="Survival"})
aTab:Toggle({Title="Anti Acid / Lava / Void parts", Value=false,
    Callback=function(v) S.antiHazard = v end})
aTab:Toggle({Title="Anti Void (fall rescue)", Value=false, Callback=function(v) S.antiVoid = v end})
aTab:Section({Title="Healing"})
aTab:Toggle({Title="Auto Heal", Value=false, Callback=function(v) S.autoHeal = v end})
aTab:Slider({Title="Heal Below HP", Step=5, Value={Min=10, Max=95, Default=45},
    Callback=function(v) S.healAt = v end})
aTab:Section({Title="Master"})
aTab:Button({Title="Stop Everything", Callback=function()
    for _, k in next, {"slapAura","fling","bombBus","autoSlap","autoWin","crateAura",
                       "fastCrate","autoHeal","antiHazard","antiVoid","itemESP","statsESP"} do
        S[k] = false
    end
    S.collecting = false
    S.speed.on = false; clearSpeed()
    S.fly.on = false; stopFly()
    clearTags()
    note("all off", "square")
end})

task.spawn(function()
    while true do
        task.wait(0.2)
        local _, root, hum = char()
        if root and hum then
            if S.antiVoid and root.Position.Y < -40 then
                pcall(function() root.CFrame = CFrame.new(root.Position.X, 120, root.Position.Z) end)
            end
            if S.antiHazard then
                local op = OverlapParams.new()
                op.FilterDescendantsInstances = {LP.Character}
                op.FilterType = Enum.RaycastFilterType.Exclude
                for _, p in next, workspace:GetPartBoundsInBox(root.CFrame, Vector3.new(7,7,7), op) do
                    if match(HAZARD_WORDS)(string.lower(p.Name)) then
                        pcall(function() root.CFrame = root.CFrame + Vector3.new(0,10,0) end)
                        break
                    end
                end
            end
            if S.autoHeal and hum.Health <= S.healAt then
                local bp = LP:FindFirstChild("Backpack")
                if bp then
                    for _, t in next, bp:GetChildren() do
                        if t:IsA("Tool") and match({"apple","bandage","kit","potion","heal","food"})(string.lower(t.Name)) then
                            hum:EquipTool(t)
                            task.wait(0.1)
                            activateTool()
                            break
                        end
                    end
                end
            end
        end
    end
end)

LP.CharacterAdded:Connect(function()
    task.wait(1.2)
    if S.fly.on then startFly() elseif S.speed.on then applySpeed() end
end)

note("svclutchers merry shitness loaded", "check")
