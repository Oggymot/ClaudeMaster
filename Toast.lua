-- ClaudeMaster: nerusive notifikace vlevo nahore (misto spamu v chatu)
--  ns.toast(text, icon) - kratky radek, po par vterinach zmizi; max 6 najednou, stejny text se neopakuje
--  vypnuto (Nastaveni) -> jde do chatu jako driv
local ADDON, ns = ...
if not ns.enabled then return end

local holder, rows = nil, {}
local MAX, LIFE, FADE = 6, 7, 1.2
local recent = {}

local function cfg() return ns.db or {} end
local function build()
  holder = CreateFrame('Frame', 'ClaudeMasterToasts', UIParent)
  holder:SetSize(320, 20)
  local pt = cfg().toastPoint
  if pt then holder:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else holder:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 18, -18) end
  holder:SetFrameStrata('MEDIUM')
  holder:SetMovable(true) holder:SetClampedToScreen(true)
end
local function layout()
  local y = 0
  for _, r in ipairs(rows) do r:ClearAllPoints() r:SetPoint('TOPLEFT', holder, 'TOPLEFT', 0, y) y = y - (r:GetHeight() + 3) end
end
local function newRow()
  local r = CreateFrame('Frame', nil, holder, 'BackdropTemplate')
  r:SetSize(320, 22)
  r:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = 'Interface\\Buttons\\WHITE8X8', edgeSize = 1 })
  local T = ns.THEME or {}
  local bg = T.bg or { 0.05, 0.06, 0.08 }
  r:SetBackdropColor(bg[1], bg[2], bg[3], 0.45)
  r:SetBackdropBorderColor(0.3, 0.55, 0.8, 0.25)
  r.icon = r:CreateTexture(nil, 'ARTWORK') r.icon:SetSize(16, 16) r.icon:SetPoint('LEFT', 4, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.text = r:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
  r.text:SetPoint('LEFT', r.icon, 'RIGHT', 5, 0) r.text:SetPoint('RIGHT', -6, 0) r.text:SetJustifyH('LEFT')
  r.text:SetWordWrap(true)
  -- tah za notifikaci = presun celeho sloupce
  r:EnableMouse(true) r:RegisterForDrag('LeftButton')
  r:SetScript('OnDragStart', function() holder:StartMoving() end)
  r:SetScript('OnDragStop', function()
    holder:StopMovingOrSizing()
    local p, _, rp, x, y = holder:GetPoint()
    if ns.db then ns.db.toastPoint = { p, rp, x, y } end
  end)
  r:SetScript('OnMouseUp', function(self, b) if b == 'RightButton' then self.born = -99 end end)   -- pravy klik = zavrit
  r:SetScript('OnUpdate', function(self)
    local age = GetTime() - self.born
    if age > LIFE then
      local a = 1 - (age - LIFE) / FADE
      if a <= 0 then
        self:Hide()
        for i, x in ipairs(rows) do if x == self then table.remove(rows, i) break end end
        self.free = true
        layout()
        return
      end
      self:SetAlpha(a * 0.9)
    end
  end)
  return r
end
local pool = {}
function ns.toast(text, icon)
  text = tostring(text or '')
  if cfg().toasts == false then ns.say(text) return end
  local now = GetTime()
  -- stejny text v kratke dobe: neopakovat
  if recent[text] and now - recent[text] < 10 then return end
  recent[text] = now
  if not holder then build() end
  local r
  for _, x in ipairs(pool) do if x.free then r = x break end end
  if not r then r = newRow() pool[#pool + 1] = r end
  r.free = false
  r.born = now
  r:SetAlpha(0.9)
  r.icon:SetTexture(icon or 'Interface\\Icons\\INV_Misc_Note_01')
  r.text:SetText(text)
  r:SetHeight(math.max(22, (r.text:GetStringHeight() or 12) + 8))
  table.insert(rows, 1, r)
  while #rows > MAX do local old = table.remove(rows) old:Hide() old.free = true end
  r:Show()
  layout()
end
