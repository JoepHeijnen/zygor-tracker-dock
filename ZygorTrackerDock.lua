-- Zygor Tracker Dock
-- Puts the Zygor guide viewer where the Blizzard objective tracker is
-- ("All Objectives"), with the same width, and hides the Blizzard tracker.
--
-- /ztd           toggle docking on/off
-- /ztd tracker   show/hide the Blizzard objective tracker
-- /ztd y N       vertical offset in pixels (default 0)
-- /ztd x N       horizontal offset in pixels (default 0)
-- /ztd arrow     Zygor's waypoint arrow fixed at the top centre in tracker style on/off
-- /ztd debug     print where the tracker and Zygor are (for troubleshooting)

local DEFAULTS = { enabled = true, hidetracker = true, x = 0, y = 0, matchwidth = true, arrow = true }
local db

------------------------------------------------------------------ Blizzard tracker
-- The tracker is not hidden with Hide(): Blizzard shows it again on every quest
-- update (also in combat, e.g. when you attack an enemy), and an addon may not
-- hide it in combat because it holds secure quest-item buttons. Instead, outside
-- combat, the tracker is moved into an invisible holder frame. Whatever Blizzard
-- shows inside it stays invisible, in combat too. Its position stays the same
-- (the holder covers UIParent), so docking to it keeps working.
-- Changing the parent is only allowed outside combat: a request made in combat
-- waits for PLAYER_REGEN_ENABLED.
-- Blizzard puts the tracker back into its own right-hand container
-- (RightManagedFrameContainer) when it re-lays out the screen, e.g. after a
-- level-up or turning in quests. A hook on SetParent notices that and moves it
-- back into the holder; until that is allowed (in combat) it is made transparent.
local pending
local origParent      -- where Blizzard keeps the tracker; used to give it back
local holder = CreateFrame("Frame", "ZygorTrackerDockHiddenTrackerHolder", UIParent)
holder:SetAllPoints(UIParent)
holder:Hide()

local function ApplyTrackerVisibility()
	local otf = ObjectiveTrackerFrame
	if not otf or not db then return end
	if otf:GetParent() ~= holder then origParent = otf:GetParent() end
	if InCombatLockdown() then
		pending = true
		if db.hidetracker and otf:GetParent() ~= holder then otf:SetAlpha(0) end   -- allowed in combat
		return
	end
	pending = false
	if db.hidetracker then
		if otf:GetParent() ~= holder then otf:SetParent(holder) end
		otf:SetAlpha(1)   -- the holder hides it; keep alpha normal for when it comes back
	else
		if otf:GetParent() == holder then otf:SetParent(origParent or UIParent) end
		otf:SetAlpha(1)
		if not otf:IsShown() then otf:Show() end
	end
end

local hooked
local function HookTracker()
	local otf = ObjectiveTrackerFrame
	if hooked or not otf then return end
	hooked = true
	hooksecurefunc(otf, "SetParent", function(self, parent)
		if parent == holder or not db or not db.hidetracker then return end
		origParent = parent
		-- not from inside Blizzard's layout call: move it back on the next frame
		C_Timer.After(0, ApplyTrackerVisibility)
	end)
end

------------------------------------------------------------------ Docking
local proxy = CreateFrame("Frame", "ZygorTrackerDockAnchor", UIParent)
proxy:SetSize(1, 1)
local proxyKey

-- Where the tracker normally sits (under the minimap, right side), for when the
-- tracker itself has no usable position. That happens in gamepad mode on an
-- account that never laid the tracker out with mouse and keyboard: the tracker
-- then has no anchors (or a zero size), and copying them would put Zygor nowhere.
local FALLBACK_WIDTH = 260
local usingFallback
local function FallbackAnchor()
	usingFallback = true
	proxyKey = nil   -- try the tracker's own position again on the next check
	proxy:ClearAllPoints()
	local mm = MinimapCluster
	if mm and mm:GetBottom() then
		proxy:SetPoint("TOPRIGHT", mm, "BOTTOMRIGHT", 0, -10)
	else
		proxy:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -260)
	end
	proxy:SetSize(FALLBACK_WIDTH, 400)
end

-- true when the proxy has a real rectangle on the screen
local function ProxyOnScreen()
	local l, t, w = proxy:GetLeft(), proxy:GetTop(), proxy:GetWidth()
	if not (l and t and w) or w < 50 then return false end
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	return l < sw and l + w > 0 and t > 0 and t - 20 < sh
end

local function TrackerAnchor()
	local otf = ObjectiveTrackerFrame
	local parts = {}
	local rmc = RightManagedFrameContainer
	for i = 1, otf:GetNumPoints() do
		local p, rel, rp, x, y = otf:GetPoint(i)
		if rel == nil or rel == holder then rel = origParent or UIParent end   -- "relative to parent" meant Blizzard's container
		-- In Blizzard's right column (its default spot) the tracker sits under whatever is shown above it.
		-- Hidden in the holder it drops out of that column and keeps the spot it had back then (at login a
		-- tall widget may have been there), so work out where Blizzard would put it now.
		if rel == rmc and rmc and rmc.showingFrames and otf:GetParent() == holder then
			local spacing, myIndex = rmc.spacing or 0, otf.layoutIndex or math.huge
			y = -15   -- Blizzard's own gap on the Hunter (-26 with a 1px widget above); a fresh character got -121 for no visible reason
			for frame in pairs(rmc.showingFrames) do
				if frame ~= otf and frame:IsShown() and (frame.layoutIndex or 0) < myIndex then
					y = y - frame:GetHeight() - spacing
				end
			end
			y = math.floor(y + 0.5)
		end
		parts[#parts+1] = { p, rel, rp, x, y }
	end
	local w, h = otf:GetSize()
	-- only re-anchor when something changed
	local key = w .. "x" .. h
	for _, a in ipairs(parts) do key = key .. "|" .. a[1] .. tostring(a[2]) .. a[3] .. a[4] .. "," .. a[5] end
	if key ~= proxyKey then
		proxyKey = key
		usingFallback = false
		proxy:ClearAllPoints()
		local ok = #parts > 0
		if ok then
			ok = pcall(function()
				for _, a in ipairs(parts) do proxy:SetPoint(a[1], a[2], a[3], a[4], a[5]) end
			end)
		end
		proxy:SetSize(w > 50 and w or FALLBACK_WIDTH, h > 0 and h or 400)   -- ignored for any side the anchors already fix
		if not ok or not ProxyOnScreen() then FallbackAnchor() end
	elseif not ProxyOnScreen() then
		FallbackAnchor()   -- the tracker's container may have moved off screen since
	end
	return proxy
end

local function Dock()
	if not db or not db.enabled or InCombatLockdown() then return end
	local master = ZygorGuidesViewerFrameMaster
	local otf = ObjectiveTrackerFrame
	if not master or not otf then return end

	-- Anchor to a visible stand-in that copies the tracker's own anchors and size:
	-- inside the invisible holder the tracker gets no screen position, so anchoring
	-- straight to it would throw Zygor into a corner. Copying its anchors keeps
	-- following the position chosen for it in Edit Mode.
	local anchor = TrackerAnchor()
	local p, rel, rp, ox, oy = master:GetPoint(1)
	if master:GetNumPoints() ~= 1 or rel ~= anchor or p ~= "TOPLEFT" or rp ~= "TOPLEFT" or ox ~= db.x or oy ~= db.y then
		master:ClearAllPoints()
		master:SetPoint("TOPLEFT", anchor, "TOPLEFT", db.x, db.y)
	end

	-- same width as the tracker
	local ZGV = ZygorGuidesViewer
	local zframe = ZGV and ZGV.Frame
	if zframe and db.matchwidth then
		local w = (anchor:GetWidth() * anchor:GetEffectiveScale()) / zframe:GetEffectiveScale()
		if w > 50 and abs(zframe:GetWidth() - w) > 1 then
			zframe:SetWidth(w)
			if ZGV.Tabs and ZGV.Tabs.ReanchorTabs then ZGV.Tabs:ReanchorTabs(true) end
		end
	end
end

------------------------------------------------------------------ Waypoint arrow
-- The arrow sits fixed at the top centre of the screen, with its text in the
-- tracker style: goal in gold, distance/time in grey, Friz font with shadow.
-- Sizes are in UI units, so it scales along with the UI scale.
local ARROW_SIZE = 34          -- UI units (the arrow skin is 50x50)
local TOP_OFFSET = 36          -- UI units below the top edge of the screen
local TITLE_SIZE = 12          -- UI units, like tracker quest titles
local DESC_SIZE = 11
local arrowhooked

local function Plain(t)
	return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\n$", ""):gsub("|n$", ""))
end

-- Blizzard's arrow image is small (22x18); show it at NAV_PIXELS x its own size in real
-- screen pixels, so it never gets upscaled into a blur, whatever the UI scale.
local NAV_PIXELS = 1.25
local function SizeNav(af)
	local nav = af.ZTDNav
	if not nav then return end
	local info = C_Texture.GetAtlasInfo("Navigation-Tracked-Arrow")
	local w, h = (info and info.width or 22), (info and info.height or 18)
	local _, physH = GetPhysicalScreenSize()
	local px = af:GetEffectiveScale() * (physH or 768) / 768   -- real pixels per arrow unit
	nav:SetSize(w * NAV_PIXELS / px, h * NAV_PIXELS / px)
end

local function StyleArrowText(af)
	if not (db and db.arrow) then return end
	SizeNav(af)
	local s = UIParent:GetEffectiveScale() / af:GetEffectiveScale()  -- UI units -> arrow units
	for _, fs in ipairs({af.title, af.desc}) do
		fs:SetAlpha(1)
		fs:SetFont("Fonts\\FRIZQT__.TTF", (fs == af.title and TITLE_SIZE or DESC_SIZE) * s, "")
		fs:SetShadowOffset(1, -1)
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetJustifyH("CENTER")
		local t = fs:GetText()
		if t then
			local plain = Plain(t)
			if plain ~= t then fs:SetText(plain) end
		end
	end
	af.title:SetWidth(0)  -- one line, no wrapping
	af.desc:SetWidth(0)
	af.title:SetTextColor(1, 0.82, 0)
	af.desc:SetTextColor(0.8, 0.8, 0.8)
	af.title:ClearAllPoints()
	af.title:SetPoint("TOP", af, "BOTTOM", 0, -2 * s)
	af.desc:ClearAllPoints()
	af.desc:SetPoint("TOP", af.title, "BOTTOM", 0, -2 * s)
end

local function DockArrow()
	local ZGV = ZygorGuidesViewer
	local P = ZGV and ZGV.Pointer
	local ctrl = ZygorGuidesViewerPointer_ArrowCtrl
	local af = P and P.ArrowFrame
	local zframe = ZGV and ZGV.Frame
	if not (db and ctrl and af and zframe) then return end

	if not arrowhooked and af.ShowText then
		arrowhooked = true
		hooksecurefunc(af, "ShowText", StyleArrowText)

		-- Blizzard's own navigation arrow instead of Zygor's green 3D sprite.
		-- Zygor still computes the direction; we only draw it differently.
		local nav = af:CreateTexture(nil, "ARTWORK", nil, 5)
		nav:SetAtlas("Navigation-Tracked-Arrow", false)
		-- smooth when rotated: no snapping to the pixel grid
		if nav.SetSnapToPixelGrid then nav:SetSnapToPixelGrid(false) end
		if nav.SetTexelSnappingBias then nav:SetTexelSnappingBias(0) end
		-- size: about the image's own pixel size (no blurry upscaling); set in SizeNav()
		nav:SetPoint("CENTER", af, "CENTER", 0, 0)
		nav:Hide()
		af.ZTDNav = nav
		if af.ShowTraveling then
			hooksecurefunc(af, "ShowTraveling", function(self, _, angle_rad)
				if not (db and db.arrow) then nav:Hide() return end
				self.arrow:SetAlpha(0)
				-- Zygor's angle is counter-clockwise from "ahead" (340 deg = a bit to the right),
				-- the Blizzard atlas points up, and SetRotation is counter-clockwise too.
				nav:SetRotation(angle_rad or 0)
				nav:Show()
			end)
		end
		if af.ShowSpecial then
			hooksecurefunc(af, "ShowSpecial", function() nav:Hide() end)
		end
	end
	if not db.arrow then return end

	if InCombatLockdown() then return end  -- the arrow holds a secure button
	-- arrow (50 x arrowscale units inside ctrl) = ARROW_SIZE UI units
	local ui = UIParent:GetEffectiveScale()
	local base = ctrl:GetEffectiveScale() / ctrl:GetScale()   -- ctrl may have no parent
	local want = (ARROW_SIZE * ui) / (50 * (ZGV.db.profile.arrowscale or 1) * base)
	if want > 0 and abs(ctrl:GetScale() - want) > 0.005 then ctrl:SetScale(want) end

	local oy = -TOP_OFFSET * ui / ctrl:GetEffectiveScale()
	local p, rel, rp, x, y = ctrl:GetPoint(1)
	if ctrl:GetNumPoints() ~= 1 or rel ~= UIParent or p ~= "TOP" or rp ~= "TOP" or abs((y or 0) - oy) > 0.5 then
		ctrl:ClearAllPoints()
		ctrl:SetPoint("TOP", UIParent, "TOP", 0, oy)
	end
	StyleArrowText(af)
end

-- cheap check twice a second: Zygor itself may move/resize its frame
local f = CreateFrame("Frame")
local elapsed = 0
f:SetScript("OnUpdate", function(_, e)
	elapsed = elapsed + e
	if elapsed < 0.5 then return end
	elapsed = 0
	-- safety net in case Blizzard reparents the tracker some other way
	local otf = ObjectiveTrackerFrame
	if db and db.hidetracker and otf and otf:GetParent() ~= ZygorTrackerDockHiddenTrackerHolder then ApplyTrackerVisibility() end
	Dock()
	DockArrow()
end)

f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" and name == "ZygorTrackerDock" then
		ZygorTrackerDockDB = ZygorTrackerDockDB or {}
		db = ZygorTrackerDockDB
		for k,v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
		db.gap = nil -- old setting
	elseif event == "PLAYER_ENTERING_WORLD" then
		HookTracker()
		ApplyTrackerVisibility()
		Dock()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pending then ApplyTrackerVisibility() end
		Dock()
	end
end)

SLASH_ZYGORTRACKERDOCK1 = "/ztd"
SlashCmdList.ZYGORTRACKERDOCK = function(msg)
	local cmd, val = strsplit(" ", strtrim(msg or ""):lower())
	val = tonumber(val)
	if cmd == "debug" then
		local otf = ObjectiveTrackerFrame
		local gp = InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
		print(("|cffffd100ZTD debug:|r gamepad UI %s, tracker points %s, size %s, fallback %s"):format(
			tostring(gp), otf and otf:GetNumPoints() or "-", otf and ("%.0fx%.0f"):format(otf:GetSize()) or "-", tostring(usingFallback)))
		local m = ZygorGuidesViewerFrameMaster
		print(("|cffffd100ZTD debug:|r anchor left %s top %s, Zygor shown %s visible %s left %s top %s"):format(
			tostring(proxy:GetLeft()), tostring(proxy:GetTop()), tostring(m and m:IsShown()), tostring(m and m:IsVisible()),
			tostring(m and m:GetLeft()), tostring(m and m:GetTop())))
		return
	elseif cmd == "tracker" then
		db.hidetracker = not db.hidetracker
		ApplyTrackerVisibility()
	elseif cmd == "arrow" then
		db.arrow = not db.arrow
		print("|cffffd100Zygor Tracker Dock:|r arrow at top centre " ..(db.arrow and "on" or "off (/reload to restore Zygor's own arrow)"))
		return
	elseif cmd == "y" and val then
		db.y = val
	elseif cmd == "x" and val then
		db.x = val
	else
		db.enabled = not db.enabled
	end
	Dock()
	print(("|cffffd100Zygor Tracker Dock:|r %s, Blizzard tracker %s, x %d, y %d"):format(
		db.enabled and "docked" or "free", db.hidetracker and "hidden" or "shown", db.x, db.y))
end
