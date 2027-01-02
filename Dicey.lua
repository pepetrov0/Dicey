local MAX_ROWS, MAX_HISTORY, ROLL_SECONDS = 5, 5, 30
local ITEM_PAT = "|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r"
-- Build a locale-safe pattern from the client's "%s rolls %d (%d-%d)" string.
local ROLL_PAT = (RANDOM_ROLL_RESULT:gsub("([%(%)%-])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)"))

local _, ns = ...
local NONE = {}
local session -- { link, rolls = {name = roll}, list = {{name, roll, seq}}, hist = entry, endsAt, closed }

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage(msg) end

-- Our own announcements contain the item link, so recognise them and don't start a new roll from them.
local function IsAnnouncement(msg)
    return msg:find("^%S+ wins |c") or msg:find("^%d+ seconds left to roll on ") or msg:find("^Nobody rolled on ")
end

local function Channel()
    if GetNumRaidMembers() > 0 then
        -- raid warning needs lead or assist
        return (IsRaidLeader() or IsRaidOfficer()) and "RAID_WARNING" or "RAID"
    end
    if GetNumPartyMembers() > 0 then return "PARTY" end
end

---------------------------------------------------------------- permissions
local function MasterLooter()
    local method, pid, rid = GetLootMethod()
    if method ~= "master" then return end
    if rid then return UnitName("raid" .. rid) end
    if pid == 0 then return UnitName("player") end
    return pid and UnitName("party" .. pid)
end

local function IsAuthorized(name)
    if name == MasterLooter() then return true end
    local n = GetNumRaidMembers()
    if n > 0 then
        for i = 1, n do
            local rname, rank = GetRaidRosterInfo(i)
            if rname == name then return rank > 0 end
        end
    else
        for i = 0, GetNumPartyMembers() do
            local u = i == 0 and "player" or "party" .. i
            if UnitName(u) == name then return UnitIsPartyLeader(u) end
        end
    end
    return false
end

local function ClassColor(name)
    local unit
    if name == UnitName("player") then unit = "player" end
    for i = 1, GetNumRaidMembers() do if UnitName("raid" .. i) == name then unit = "raid" .. i end end
    for i = 1, GetNumPartyMembers() do if UnitName("party" .. i) == name then unit = "party" .. i end end
    local class
    if unit then class = select(2, UnitClass(unit)) end
    local c = class and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.6, 0.6, 0.6
end

-- 3.3.5 can leave children beneath their parent: take the leader's strata and level (one up
-- if it is the parent) and restack them all. leader == frame restacks in place.
local function Follow(frame, leader)
    local function Place(f, strata, level)
        local old, children, offsets = f:GetFrameLevel(), { f:GetChildren() }, {}
        for i, child in ipairs(children) do -- read before moving anything
            offsets[i] = child:GetFrameLevel() - old
            -- backdrops (ElvUI's, or marked .below) belong underneath
            if child ~= f.backdrop and not child.below then offsets[i] = math.max(offsets[i], 1) end
        end
        f:SetFrameStrata(strata)
        f:SetFrameLevel(level)
        for i, child in ipairs(children) do Place(child, strata, math.max(level + offsets[i], 0)) end
    end
    local strata, level = leader:GetFrameStrata(), leader:GetFrameLevel()
    if leader ~= frame then -- above everything in the leader's window, not only its panel
        local function Top(f)
            for _, child in ipairs({ f:GetChildren() }) do
                if child ~= frame and child:IsShown() and child:GetFrameStrata() == strata then
                    level = math.max(level, child:GetFrameLevel())
                    Top(child)
                end
            end
        end
        Top(leader)
        level = level + 1
    end
    Place(frame, strata, level)
end

---------------------------------------------------------------------- UI
local f = CreateFrame("Frame", "DiceyFrame", UIParent)
f:SetSize(320, 242)
f:SetPoint("CENTER")
f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:SetClampedToScreen(true); f:Hide()
f:SetHitRectInsets(12, 15, 13, 12) -- the art has a transparent margin
tinsert(UISpecialFrames, "DiceyFrame") -- Escape closes it
f:SetToplevel(true)
f:HookScript("OnShow", function(self) Follow(self, GroupLootFrame1) end)

-- Character window art (opaque), nine-sliced because Blizzard ships it as one fixed-size frame.
-- Slice coordinates follow the Rally addon's skin of the same art.
local ART = "Interface\\PaperDollInfoFrame\\UI-Character-General-"
local LEFT_W, RIGHT_W, TOP_H, BOTTOM_H = 80, 84, 80, 48
local function Row(v, y0, y1, side)
    local function Corner(h, file, fileW, x0, x1, w)
        local t = f:CreateTexture(nil, "BORDER")
        t:SetTexture(ART .. v .. file)
        t:SetTexCoord(x0 / fileW, x1 / fileW, y0 / 256, y1 / 256)
        t:SetSize(w, y1 - y0)
        t:SetPoint(side .. h, f, side .. h)
        return t
    end
    local l = Corner("LEFT", "Left", 256, 0, LEFT_W, LEFT_W)
    local r = Corner("RIGHT", "Right", 128, 24, 24 + RIGHT_W, RIGHT_W)
    local m = f:CreateTexture(nil, "BORDER")
    m:SetTexture(ART .. v .. "Left")
    m:SetTexCoord(100 / 256, 220 / 256, y0 / 256, y1 / 256)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    return l, m, r
end
local tl, tm, tr = Row("Top", 0, TOP_H, "TOP")
local bl, bm, br = Row("Bottom", 144, 144 + BOTTOM_H, "BOTTOM")
-- the sides and the middle stretch between the top and bottom rows
for _, p in ipairs({ { "Left", 256, 0, LEFT_W, tl, bl }, { "Left", 256, 100, 220, tm, bm },
    { "Right", 128, 24, 24 + RIGHT_W, tr, br } }) do
    local t = f:CreateTexture(nil, "BORDER")
    t:SetTexture(ART .. "Top" .. p[1])
    t:SetTexCoord(p[3] / p[2], p[4] / p[2], 100 / 256, 240 / 256)
    t:SetPoint("TOPLEFT", p[5], "BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT", p[6], "TOPRIGHT")
end

ns.art = { f:GetRegions() } -- everything so far is Blizzard art; the ElvUI skin hides it

-- the item icon sits in the portrait socket, as a character's face does
local portrait = f:CreateTexture("DiceyFramePortrait", "BACKGROUND")
portrait:SetSize(60, 60); portrait:SetPoint("TOPLEFT", 7, -5)

-- round portrait normally; the ElvUI skin (ns.skinned) shows a plain square icon instead
local function SetIcon(tex)
    if ns.skinned then portrait:SetTexture(tex); portrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else SetPortraitToTexture("DiceyFramePortrait", tex) end
end
ns.SetIcon = SetIcon

local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
title:SetPoint("CENTER", f, "TOP", 0, -24); title:SetText("Dicey")

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetSize(30, 30); close:SetPoint("CENTER", f, "TOPRIGHT", -26, -24)

-- the portrait doubles as the item's tooltip target
local itemBtn = CreateFrame("Button", nil, f)
itemBtn:SetSize(60, 60); itemBtn:SetPoint("TOPLEFT", 7, -5)
itemBtn:SetScript("OnEnter", function(self)
    if session then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(session.link) end
end)
itemBtn:SetScript("OnLeave", GameTooltip_Hide)

local itemText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
itemText:SetPoint("TOPLEFT", 74, -38); itemText:SetSize(211, 28)
itemText:SetJustifyH("LEFT"); itemText:SetJustifyV("TOP")
local nameBtn = CreateFrame("Button", nil, f)
nameBtn:SetAllPoints(itemText)
nameBtn:SetScript("OnEnter", itemBtn:GetScript("OnEnter"))
nameBtn:SetScript("OnLeave", GameTooltip_Hide)

-- ranked list of the top rollers: five fixed slots, so nothing jumps as rolls arrive
local inset = CreateFrame("Frame", nil, f)
inset:SetSize(253, 110); inset:SetPoint("TOPLEFT", 32, -76)

local rows = {}
for i = 1, MAX_ROWS do
    local row = CreateFrame("Frame", nil, inset)
    row:SetSize(253, 20); row:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
    row.rank = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.rank:SetPoint("LEFT", 0, 0); row.rank:SetWidth(16); row.rank:SetJustifyH("LEFT")
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", 20, 0)
    row.roll = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.roll:SetPoint("RIGHT", 0, 0)
    rows[i] = row
end

local histOpen = false -- history is collapsed by default
local arrowBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
arrowBtn:SetSize(24, 24); arrowBtn:SetPoint("TOPLEFT", 29, -190); arrowBtn:SetText("V")

local rollBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
rollBtn:SetSize(100, 24); rollBtn:SetPoint("TOPLEFT", 188, -190); rollBtn:SetText("Roll")
rollBtn:SetScript("OnClick", function() RandomRoll(1, 100) end)
-- only the player who started the roll sees this
local endBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
endBtn:SetSize(100, 24); endBtn:SetPoint("TOPLEFT", 90, -190) -- overlaps Roll's padding by 2px
endBtn:SetText("End roll")

local divider = f:CreateTexture(nil, "ARTWORK")
divider:SetTexture(1, 1, 1, 0.15); divider:SetSize(253, 1)
local histTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
histTitle:SetText("Recent items")
local histRows = {}
for i = 1, MAX_HISTORY do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(253, 12); b:SetPoint("TOPLEFT", histTitle, "BOTTOMLEFT", 0, -3 - (i - 1) * 13)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetAllPoints(); b.text:SetJustifyH("LEFT")
    b:SetScript("OnEnter", function(self)
        local e = self.entry
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(e.link)
        GameTooltip:AddLine(e.name and format("Dicey: Won by %s with %d", e.name, e.roll) or "Dicey: No rolls", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    histRows[i] = b
end

-- runs every frame, so only touch the button when the displayed second changes
local shownSecs
local function Status()
    local s = session and not session.closed and ceil(session.endsAt - GetTime())
    if s == shownSecs then return end
    shownSecs = s
    rollBtn:SetText(s and format("Roll (%ds)", s) or "Roll")
end

local function Show(region, shown) if shown then region:Show() else region:Hide() end end -- no SetShown in 3.3.5

local function Refresh()
    local me = UnitName("player")

    if session then
        local tex = select(10, GetItemInfo(session.link))
        SetIcon(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        itemText:SetText(session.link)

        local myRank
        for i, e in ipairs(session.list) do if e[1] == me then myRank = i break end end
        for i = 1, MAX_ROWS do
            -- if we're outside the top 5, our own roll replaces the last row
            local idx = (i == MAX_ROWS and myRank and myRank > MAX_ROWS) and myRank or i
            local e, row = session.list[idx], rows[i]
            row.rank:SetText(idx)
            if e then
                local cr, cg, cb = ClassColor(e[1])
                row.name:SetText(format("|cff%02x%02x%02x%s|r%s", cr * 255, cg * 255, cb * 255, e[1],
                    e[1] == me and " |cffffd100(you)|r" or ""))
                row.roll:SetText(e[2])
                -- only our own number is coloured: green while winning, red otherwise
                if e[1] ~= me then row.roll:SetTextColor(1, 1, 1)
                elseif idx == 1 then row.roll:SetTextColor(0, 1, 0)
                else row.roll:SetTextColor(1, 0, 0) end
            else
                row.name:SetText(i == 1 and "|cff999999Waiting for rolls...|r" or ""); row.roll:SetText("")
            end
        end
        if session.rolls[me] or session.closed then rollBtn:Disable() else rollBtn:Enable() end
    else
        itemText:SetText("No item yet")
        SetIcon("Interface\\Icons\\INV_Misc_QuestionMark")
        for i = 1, MAX_ROWS do rows[i].rank:SetText(i); rows[i].name:SetText(""); rows[i].roll:SetText("") end
        rollBtn:Disable()
    end

    local starter = session and session.mine and not session.closed
    Show(endBtn, starter)
    divider:SetPoint("TOPLEFT", 32 + ns.dx, -226); histTitle:SetPoint("TOPLEFT", 32 + ns.dx, -232)
    Show(divider, histOpen); Show(histTitle, histOpen)
    f:SetHeight((histOpen and 340 + ns.hh or 242) - ns.dh)
    arrowBtn:SetText(histOpen and "X" or "V")
    local h = DiceyDB and DiceyDB.history or NONE
    for i = 1, MAX_HISTORY do
        local e = h[i]
        histRows[i].entry = e
        histRows[i].text:SetText(e and ((e.time and "|cff999999" .. e.time .. "|r " or "") .. e.link) or "")
        Show(histRows[i], e and histOpen)
    end
    Status()
end

ns.f, ns.portrait, ns.title, ns.close, ns.divider = f, portrait, title, close, divider
ns.itemBtn, ns.itemText, ns.inset, ns.histTitle = itemBtn, itemText, inset, histTitle
ns.dx, ns.dh, ns.hh, ns.histRows = 0, 0, 0, histRows -- hh: extra history height; skin margin trim: shift left, shrink height
ns.buttons, ns.Refresh = { arrowBtn, rollBtn, endBtn }, Refresh

arrowBtn:SetScript("OnClick", function() histOpen = not histOpen; Refresh() end)

----------------------------------------------------------------- sessions
local function Say(text)
    local ch = Channel()
    if ch then SendChatMessage(text, ch) else Print(text) end
end

local seq = 0
local function ByRank(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[3] < b[3] end -- ties: the earlier roll ranks higher
local WARN_AT, SAID = { 10, 5 }, { [10] = "said10", [5] = "said5" } -- static, so OnUpdate allocates nothing

local function StartSession(link, mine)
    local entry = { link = link, time = date("%H:%M") }
    table.insert(DiceyDB.history, 1, entry)
    while #DiceyDB.history > MAX_HISTORY do table.remove(DiceyDB.history) end
    session = { link = link, rolls = {}, list = {}, hist = entry, endsAt = GetTime() + ROLL_SECONDS, mine = mine }
    f:Show(); Refresh()
    -- same wording as the countdown, so other clients don't read the link as a new roll
    if mine then Say(ROLL_SECONDS .. " seconds left to roll on " .. link) end
end

local function CloseSession()
    session.closed = GetTime()
    session.hideAt = not session.mine and GetTime() + 5 -- everyone but the starter loses the window 5s after the roll ends
    Refresh()
end

local function AddRoll(name, roll)
    seq = seq + 1
    session.rolls[name] = roll
    local list = session.list
    list[#list + 1] = { name, roll, seq }
    table.sort(list, ByRank)
    session.hist.name, session.hist.roll = list[1][1], list[1][2]
    Refresh()
end

local function Announce()
    local w = session.list[1]
    CloseSession()
    Say(w and format("%s wins %s with a %d", w[1], session.link, w[2]) or ("Nobody rolled on " .. session.link))
end
endBtn:SetScript("OnClick", Announce)

-------------------------------------------------------------------- events
local chatEvents = { "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("CHAT_MSG_SYSTEM")
for _, e in ipairs(chatEvents) do f:RegisterEvent(e) end

f:SetScript("OnEvent", function(_, event, msg, sender)
    if event == "ADDON_LOADED" then
        if msg ~= "Dicey" then return end
        DiceyDB = DiceyDB or {}
        DiceyDB.history = DiceyDB.history or {}
        Refresh()
    elseif event == "CHAT_MSG_SYSTEM" then
        local name, roll, lo, hi = msg:match(ROLL_PAT)
        if session and not session.closed and name and lo == "1" and hi == "100" and not session.rolls[name] then
            AddRoll(name, tonumber(roll))
        end
    elseif not IsAnnouncement(msg) then
        local link = msg:match(ITEM_PAT)
        -- the same link while its roll is open, or just after it ends, is the leader's end-of-roll announcement
        local dup = link and session and session.link == link and (not session.closed or GetTime() - session.closed < 15)
        if link and not dup and IsAuthorized(sender) then StartSession(link, sender == UnitName("player")) end
    end
end)

f:SetScript("OnUpdate", function()
    if session and session.hideAt and GetTime() >= session.hideAt then
        session.hideAt = nil; f:Hide() -- cleared first so /dicey can reopen it afterwards
    end
    if session and not session.closed then
        local left = session.endsAt - GetTime()
        -- only the player who started the roll auto-announces, so the raid isn't spammed
        if session.mine then
            for i = 1, #WARN_AT do
                local t = WARN_AT[i]
                if left <= t and left > t - 1 and not session[SAID[t]] then
                    session[SAID[t]] = true
                    Say(t .. " seconds left to roll on " .. session.link)
                end
            end
        end
        if left <= 0 then
            if session.mine then Announce() else CloseSession() end
        else
            Status()
        end
    end
end)

SLASH_DICEY1 = "/dicey"
SlashCmdList.DICEY = function(arg)
    local cmd, rest = arg:match("^(%S*)%s*(.*)")
    if cmd == "roll" then -- /dicey roll [item]: posting the bare link is what starts the roll on every client
        local link = rest:match(ITEM_PAT)
        local ch = Channel()
        if not link then Print("Usage: /dicey roll [item link]")
        elseif not ch then StartSession(link, true)
        elseif not IsAuthorized(UnitName("player")) then Print("Only the leader, an assist or the master looter can start a roll.")
        else SendChatMessage("Roll for " .. link, ch) end
    elseif arg == "debug" then -- fake item plus 8 fake rollers; press Roll to add your own
        StartSession("|cffff8000|Hitem:49623:0:0:0:0:0:0:0:80|h[Shadowmourne]|h|r", true)
        for i = 1, 8 do AddRoll("Fake" .. i, math.random(100)) end
    elseif f:IsShown() then f:Hide() else f:Show() end
end

SLASH_DROLL1 = "/droll" -- shortcut for /dicey roll
SlashCmdList.DROLL = function(arg) SlashCmdList.DICEY("roll " .. arg) end
