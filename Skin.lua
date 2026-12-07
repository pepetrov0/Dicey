local _, ns = ...
if not ElvUI then return end
local E = unpack(ElvUI)
local S = E:GetModule("Skins")

S:AddCallbackForAddon("Dicey", "Dicey", function()
    if not E.private.skins.blizzard.enable then return end -- respect ElvUI's "skin Blizzard frames" toggle
    ns.skinned = true
    for _, r in ipairs(ns.art) do r:Hide() end
    local f = ns.f
    f:SetTemplate("Transparent")
    f:SetHitRectInsets(0, 0, 0, 0) -- the transparent art margin is gone
    S:HandleCloseButton(ns.close, f)
    for _, b in ipairs(ns.buttons) do S:HandleButton(b) end
    ns.title:ClearAllPoints(); ns.title:SetPoint("TOP", f, "TOP", 0, -8)
    -- no icon: just the item link, full width (the link itself still shows the tooltip)
    ns.portrait:Hide(); ns.itemBtn:Hide()
    ns.itemText:ClearAllPoints(); ns.itemText:SetPoint("TOPLEFT", 10, -34); ns.itemText:SetWidth(253)
    -- trim the margins the Blizzard art needed: 10px left/right/bottom
    ns.dx, ns.dh = -18, 18 -- lists sit 14px in, 4px more than the buttons
    f:SetWidth(273)
    local p, rel, rp, x, y = ns.inset:GetPoint()
    ns.inset:ClearAllPoints(); ns.inset:SetPoint(p, rel, rp, 14, y)
    for _, row in ipairs({ ns.inset:GetChildren() }) do row:SetWidth(245) end
    ns.divider:SetWidth(245)
    local arrow, roll, End = unpack(ns.buttons) -- order: arrowBtn, rollBtn, endBtn
    arrow:SetPoint("TOPLEFT", 10, -190)
    roll:SetPoint("TOPLEFT", 163, -190)        -- right edge 263: 10px margin
    End:SetPoint("TOPLEFT", 59, -190)          -- 4px gap before Roll
    ns.hh = 12 -- history rows 16px apart instead of 13, so 4 gaps add 12
    for i, b in ipairs(ns.histRows) do
        b:SetWidth(245)
        b:SetPoint("TOPLEFT", ns.histTitle, "BOTTOMLEFT", 0, -3 - (i - 1) * 16)
    end
    ns.Refresh()
end)
