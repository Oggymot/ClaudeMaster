-- ClaudeMaster: okno s nastavenim (/cm config nebo tlacitko u minimapy)
-- Vlevo zalozky (Panel, Boj, Parta, Build, Veci a questy, Banka, Pruzkumnik, Pamet), vpravo posuvny obsah.
-- Kazda volba ma tooltip s vysvetlenim. Build = smer talentu + vahy gearu (+ spec druida).
local ADDON, ns = ...
if not ns.enabled then return end

local O = {}
ns.Options = O

local FONT = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local W, H = 880, 620          -- okno
local NAV = 148                -- sirka leve listy
local CW = W - NAV - 56        -- sirka obsahu

local function th() return ns.THEME end
-- vzhled "kroniky" (inspirace Dungeon Journal): tmavy kamen, hnede vlozky, zlate pismo, cervena tlacitka.
-- Jen vestavene textury klienta (overeno ve FrameXML Classic Era); kdyz nejaka chybi, pouzije se barva.
local J = {
  gold = { 1, 0.82, 0 }, text = { 0.95, 0.91, 0.82 }, sub = { 0.7, 0.64, 0.53 }, dim = { 0.55, 0.5, 0.42 },
  panel = { 0.16, 0.11, 0.07, 0.92 }, card = { 0.2, 0.14, 0.085, 0.92 }, cardAlt = { 0.17, 0.12, 0.075, 0.92 },
  hero = { 0.3, 0.2, 0.1, 0.95 }, edge = { 0.55, 0.42, 0.24, 1 }, edgeDim = { 0.36, 0.27, 0.15, 1 },
}
ns.JOURNAL = J
local TEX = {
  rock = 'Interface\\FrameGeneral\\UI-Background-Rock',
  dialogEdge = 'Interface\\DialogFrame\\UI-DialogBox-Border',
  tipEdge = 'Interface\\Tooltips\\UI-Tooltip-Border',
  btnUp = 'Interface\\Buttons\\UI-Panel-Button-Up',
  btnDown = 'Interface\\Buttons\\UI-Panel-Button-Down',
  btnHl = 'Interface\\Buttons\\UI-Panel-Button-Highlight',
  titleHl = 'Interface\\QuestFrame\\UI-QuestTitleHighlight',
}
-- barva zvyrazneni: zlata kroniky (drive barva classy)
local function accent(a) local c = J.gold return c[1], c[2], c[3], a or 1 end
-- textura s nahradni barvou, kdyby soubor v klientu nebyl
local function tex(t, file, r, g, b, a)
  local ok = file and t:SetTexture(file)
  if ok == false then t:SetColorTexture(r or 0, g or 0, b or 0, a or 0.5) return false end
  return true
end
-- hneda vlozka s tenkym zlatohnedym okrajem (jako panely v Dungeon Journalu)
local function inset(f, bg, edge)
  f:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = TEX.tipEdge, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(unpack(bg or J.panel)) f:SetBackdropBorderColor(unpack(edge or J.edge))
end

local function label(parent, text, size, r, g, b, flags)
  local fs = parent:CreateFontString(nil, 'OVERLAY')
  fs:SetFont(FONT, size or 11, type(flags) == 'string' and flags or '')
  fs:SetShadowOffset(1, -1) fs:SetShadowColor(0, 0, 0, 0.9)
  fs:SetTextColor(r or 0.88, g or 0.9, b or 0.95)
  fs:SetJustifyH('LEFT')
  fs:SetText(text or '')
  return fs
end
local function backdrop(f, bg, border, edge)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = edge or 1 })
  f:SetBackdropColor(unpack(bg)) f:SetBackdropBorderColor(unpack(border))
end
local function tip(f, title, text)
  if not text and not title then return end
  f:HookScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    if title then GameTooltip:AddLine(title, 1, 1, 1) end
    if text then GameTooltip:AddLine(text, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
  end)
  f:HookScript('OnLeave', function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------------------------
-- Prvky
------------------------------------------------------------------------------------------
local function checkbox(parent, text, desc, get, set)
  local b = CreateFrame('Button', nil, parent, 'BackdropTemplate')
  b:SetSize(CW, 22)
  b.box = CreateFrame('Frame', nil, b, 'BackdropTemplate')
  b.box:SetSize(16, 16) b.box:SetPoint('LEFT', 0, 0)
  backdrop(b.box, { 0, 0, 0, 0.55 }, { 0.5, 0.4, 0.24, 1 })
  b.mark = b.box:CreateTexture(nil, 'OVERLAY')
  b.mark:SetTexture('Interface\\Buttons\\UI-CheckBox-Check')
  b.mark:SetPoint('TOPLEFT', -3, 3) b.mark:SetPoint('BOTTOMRIGHT', 3, -3)
  b.text = label(b, text, 12) b.text:SetPoint('LEFT', b.box, 'RIGHT', 8, 0) b.text:SetPoint('RIGHT', 0, 0)
  b.text:SetWordWrap(false)
  b.hl = b:CreateTexture(nil, 'BACKGROUND') b.hl:SetAllPoints() b.hl:SetColorTexture(1, 1, 1, 0.04) b.hl:Hide()
  b:SetScript('OnEnter', function() b.hl:Show() b.box:SetBackdropBorderColor(accent()) end)
  b:SetScript('OnLeave', function() b.hl:Hide() b.box:SetBackdropBorderColor(0.5, 0.4, 0.24, 1) end)
  function b.refresh()
    local on = get() and true or false
    b.mark:SetShown(on)
    b.box:SetBackdropColor(on and 0.1 or 0, on and 0.12 or 0, on and 0.16 or 0, 0.6)
    b.text:SetTextColor(on and 0.95 or 0.7, on and 0.95 or 0.72, on and 0.97 or 0.76)
  end
  b:SetScript('OnClick', function()
    set(not get()) b.refresh()
    if PlaySound and SOUNDKIT then pcall(PlaySound, get() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) end
  end)
  tip(b, text, desc)
  b.refresh()
  return b
end

local function slider(parent, text, desc, minV, maxV, step, get, set, fmt)
  local h = CreateFrame('Frame', nil, parent)
  h:SetSize(CW, 38) h:EnableMouse(true)
  h.text = label(h, text, 12) h.text:SetPoint('TOPLEFT', 0, -2)
  local ar, ag, ab = accent()
  h.val = label(h, '', 12, ar, ag, ab) h.val:SetPoint('TOPRIGHT', 0, -2) h.val:SetJustifyH('RIGHT')
  local s = CreateFrame('Slider', nil, h, 'BackdropTemplate')
  s:SetOrientation('HORIZONTAL')
  s:SetPoint('TOPLEFT', 0, -20) s:SetPoint('TOPRIGHT', 0, -20) s:SetHeight(10)
  backdrop(s, { 0, 0, 0, 0.55 }, { 0.45, 0.35, 0.2, 1 })
  s.fill = s:CreateTexture(nil, 'ARTWORK') s.fill:SetTexture(WHITE)
  s.fill:SetPoint('TOPLEFT', 1, -1) s.fill:SetPoint('BOTTOMLEFT', 1, 1) s.fill:SetVertexColor(accent(0.35))
  s:SetThumbTexture(WHITE)
  local t = s:GetThumbTexture()
  t:SetSize(8, 16) t:SetVertexColor(accent())
  s:SetMinMaxValues(minV, maxV) s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  local busy = false
  local function show(v)
    h.val:SetText((fmt or '%s'):format(v))
    local w = s:GetWidth() - 2
    if w and w > 0 then s.fill:SetWidth(math.max(1, w * (v - minV) / (maxV - minV))) end
  end
  function h.refresh()
    busy = true s:SetValue(get()) show(get()) busy = false
  end
  s:SetScript('OnValueChanged', function(_, v)
    v = math.floor(v / step + 0.5) * step
    show(v)
    if busy then return end
    set(v)
  end)
  s:SetScript('OnMouseWheel', function(_, d) s:SetValue(math.max(minV, math.min(maxV, s:GetValue() + d * step))) end)
  s:SetScript('OnSizeChanged', function() show(get()) end)
  tip(h, text, desc) tip(s, text, desc)
  h.refresh()
  return h
end

-- vyber z moznosti: [<] hodnota [>]
local function choice(parent, text, desc, opts, get, set)
  local h = CreateFrame('Frame', nil, parent)
  h:SetSize(CW, 26) h:EnableMouse(true)
  h.text = label(h, text, 12) h.text:SetPoint('LEFT', 0, 0)
  local box = CreateFrame('Button', nil, h, 'BackdropTemplate')
  box:SetSize(170, 22) box:SetPoint('RIGHT', 0, 0)
  backdrop(box, { 0, 0, 0, 0.55 }, { 0.45, 0.35, 0.2, 1 })
  box.val = label(box, '', 12, 1, 1, 1) box.val:SetPoint('CENTER') box.val:SetJustifyH('CENTER')
  box:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
  local function arrow(side, tex)
    local a = box:CreateTexture(nil, 'OVERLAY')
    a:SetTexture(tex) a:SetSize(18, 18) a:SetPoint(side, side == 'LEFT' and 1 or -1, 0) a:SetVertexColor(accent())
  end
  arrow('LEFT', 'Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up') arrow('RIGHT', 'Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up')
  local function list() return type(opts) == 'function' and opts() or opts end
  local function idx()
    local cur, l = get() or 'auto', list()
    for i, o in ipairs(l) do if o[1] == cur then return i end end
    return 1
  end
  function h.refresh() local l = list() box.val:SetText(l[idx()] and l[idx()][2] or '?') end
  box:SetScript('OnClick', function(self, btn)
    local l = list()
    local x = GetCursorPosition() / self:GetEffectiveScale()
    local back = btn == 'RightButton' or x < self:GetLeft() + self:GetWidth() * 0.3
    local i = idx() + (back and -1 or 1)
    if i > #l then i = 1 elseif i < 1 then i = #l end
    set(l[i][1]) h.refresh()
  end)
  box:SetScript('OnEnter', function() box:SetBackdropBorderColor(accent()) end)
  box:SetScript('OnLeave', function() box:SetBackdropBorderColor(0.45, 0.35, 0.2, 1) end)
  tip(h, text, desc) tip(box, text, (desc and (desc .. '\n\n') or '') .. '|cff888888Klik = dalsi, pravy klik (nebo leva cast) = predchozi.|r')
  h.refresh()
  return h
end

-- cervene tlacitko (textura UI-Panel-Button jako u Blizzard tlacitek), 3 dily: okraje + roztazeny stred.
-- b.setOn(true) = vybrane (sede s leskem, bily text), jako aktivni zalozka v Dungeon Journalu.
local function button(parent, text, w, onClick, desc, icon)
  local b = CreateFrame('Button', nil, parent, 'BackdropTemplate')
  b:SetSize(w or 150, 24)
  local function part(l, r, file)
    local t = b:CreateTexture(nil, 'BACKGROUND')
    if not tex(t, file, 0.45, 0.06, 0.04, 0.9) then return t end
    t:SetTexCoord(l, r, 0, 0.6875)
    return t
  end
  b.L = part(0, 0.09375, TEX.btnUp) b.M = part(0.09375, 0.53125, TEX.btnUp) b.R = part(0.53125, 0.625, TEX.btnUp)
  b.L:SetPoint('TOPLEFT') b.L:SetPoint('BOTTOMLEFT') b.L:SetWidth(10)
  b.R:SetPoint('TOPRIGHT') b.R:SetPoint('BOTTOMRIGHT') b.R:SetWidth(10)
  b.M:SetPoint('TOPLEFT', b.L, 'TOPRIGHT') b.M:SetPoint('BOTTOMRIGHT', b.R, 'BOTTOMLEFT')
  b.hl = b:CreateTexture(nil, 'HIGHLIGHT')
  if tex(b.hl, TEX.btnHl, 1, 0.8, 0.3, 0.15) then b.hl:SetTexCoord(0, 0.625, 0, 0.6875) b.hl:SetBlendMode('ADD') end
  b.hl:SetAllPoints()
  b.glow = b:CreateTexture(nil, 'ARTWORK')
  if tex(b.glow, TEX.btnHl, 1, 0.8, 0.3, 0.2) then b.glow:SetTexCoord(0, 0.625, 0, 0.6875) b.glow:SetBlendMode('ADD') end
  b.glow:SetAllPoints() b.glow:SetAlpha(0.7) b.glow:Hide()
  b.text = label(b, text, 11, unpack(J.gold)) b.text:SetPoint('CENTER') b.text:SetJustifyH('CENTER')
  if icon then
    b.icon = b:CreateTexture(nil, 'ARTWORK') b.icon:SetSize(18, 18) b.icon:SetPoint('LEFT', 7, 0)
    b.icon:SetTexture(icon) b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.text:ClearAllPoints() b.text:SetPoint('CENTER', 10, 0)
  end
  function b.setOn(on)
    b.on = on and true or false
    for _, t in ipairs({ b.L, b.M, b.R }) do
      if t.SetDesaturated then t:SetDesaturated(b.on) end
      t:SetVertexColor(b.on and 0.75 or 1, b.on and 0.72 or 1, b.on and 0.68 or 1)
    end
    b.glow:SetShown(b.on)
    b.text:SetTextColor(b.on and 1 or J.gold[1], b.on and 1 or J.gold[2], b.on and 1 or J.gold[3])
  end
  b:SetScript('OnMouseDown', function() b.text:SetPoint('CENTER', (b.icon and 10 or 0) + 1, -1) end)
  b:SetScript('OnMouseUp', function() b.text:SetPoint('CENTER', b.icon and 10 or 0, 0) end)
  b:SetScript('OnClick', function() onClick(b) end)
  tip(b, text, desc)
  return b
end

------------------------------------------------------------------------------------------
-- Stranka = posuvny obsah s rozvrzenim pod sebe
------------------------------------------------------------------------------------------
local function newPage(host)
  local sf = CreateFrame('ScrollFrame', nil, host)
  sf:SetAllPoints()
  local c = CreateFrame('Frame', nil, sf)
  c:SetSize(CW, 10)
  sf:SetScrollChild(c)
  local p = { sf = sf, c = c, y = 0, items = {}, flow = {} }
  -- posuvnik (jen ukazatel; kolecko mysi)
  local bar = sf:CreateTexture(nil, 'OVERLAY') bar:SetTexture(WHITE) bar:SetWidth(3) bar:SetVertexColor(accent(0.5))
  local function upd()
    local view, full = sf:GetHeight(), c:GetHeight()
    if full <= view + 1 then bar:Hide() return end
    local hh = math.max(20, view * view / full)
    local off = sf:GetVerticalScroll() / (full - view) * (view - hh)
    bar:ClearAllPoints() bar:SetPoint('TOPRIGHT', sf, 'TOPRIGHT', 12, -off) bar:SetHeight(hh) bar:Show()
  end
  sf:EnableMouseWheel(true)
  sf:SetScript('OnMouseWheel', function(_, d)
    local max = math.max(0, c:GetHeight() - sf:GetHeight())
    sf:SetVerticalScroll(math.max(0, math.min(max, sf:GetVerticalScroll() - d * 40)))
    upd()
  end)
  sf:SetScript('OnShow', function() sf:SetVerticalScroll(0) upd() end)
  p.upd = upd
  -- rozvrzeni pod sebe; skryte prvky a prazdne poznamky misto nezaberou
  function p.layout()
    local y, first = 0, true
    for _, it in ipairs(p.flow) do
      local w = it.w
      if w:IsShown() and w:GetHeight() > 1 then
        y = y - (first and 0 or it.gap)
        first = false
        w:ClearAllPoints()
        w:SetPoint('TOPLEFT', c, 'TOPLEFT', it.indent or 0, y)
        it.y = y
        y = y - w:GetHeight()
      end
    end
    p.y = y
    c:SetHeight(-y + 10)
  end
  function p.add(w, gap, indent)
    if indent then w:SetWidth(CW - indent) end
    p.flow[#p.flow + 1] = { w = w, gap = gap or 6, indent = indent }
    p.items[#p.items + 1] = w
    p.layout()
    return w
  end
  function p.section(text, sub)
    local f = CreateFrame('Frame', nil, c)
    f:SetSize(CW, 22)
    local t = label(f, text, 14, unpack(J.gold)) t:SetPoint('TOPLEFT', 0, 0)
    local line = f:CreateTexture(nil, 'ARTWORK') line:SetTexture(WHITE) line:SetHeight(1)
    line:SetPoint('TOPLEFT', 0, -18) line:SetPoint('TOPRIGHT', 0, -18) line:SetVertexColor(accent(0.3))
    if sub then
      local s = label(f, sub, 10, unpack(J.sub)) s:SetPoint('TOPLEFT', 0, -24) s:SetWidth(CW) s:SetWordWrap(true)
      s:SetSpacing(2)
      f:SetHeight(24 + math.ceil(s:GetStringHeight()) + 2)
    end
    return p.add(f, 18)
  end
  function p.note(text, size)
    local f = CreateFrame('Frame', nil, c)
    local t = label(f, text, size or 11, 0.74, 0.69, 0.6) t:SetPoint('TOPLEFT') t:SetWidth(CW) t:SetWordWrap(true)
    f.fs = t
    function f.fit()   -- vyska podle textu (prazdny = 0, v rozvrzeni se preskoci)
      local txt = t:GetText()
      f:SetHeight((txt and txt ~= '') and math.max(12, t:GetStringHeight() + 2) or 1)
    end
    f:SetWidth(CW) f.fit()
    return p.add(f, 4)
  end
  function p.row(...)
    local f = CreateFrame('Frame', nil, c)
    local x, y = 0, 0
    for _, b in ipairs({ ... }) do
      if x > 0 and x + b:GetWidth() > CW then x, y = 0, y - 30 end   -- nevejde se -> dalsi radek
      b:SetParent(f) b:ClearAllPoints() b:SetPoint('TOPLEFT', x, y) x = x + b:GetWidth() + 8
    end
    f:SetSize(CW, 24 - y)
    return p.add(f, 10)
  end
  function p.refresh()
    for _, w in ipairs(p.items) do if w.refresh then pcall(w.refresh) end end
    for _, it in ipairs(p.flow) do if it.w.fit then it.w.fit() end end
    p.layout()
    upd()
  end
  return p
end

------------------------------------------------------------------------------------------
-- Akce sdilene s /cm
------------------------------------------------------------------------------------------
function O.togglePanel(on)
  local db = ns.db
  if on == nil then on = not db.shown end
  db.shown = on
  if ns.UI.frame and not InCombatLockdown() then ns.UI.frame:SetShown(db.shown) ns.UI.reanchor() end
end
local function questsUpd() if ns.Quests then ns.Quests.last = 0 pcall(ns.Quests.update) end end

------------------------------------------------------------------------------------------
-- Stranky
------------------------------------------------------------------------------------------
local PAGES = {}

PAGES[#PAGES + 1] = { key = 'panel', name = 'Panel', icon = 'Interface\\Icons\\INV_Misc_Spyglass_02', build = function(p, db)
  p.section('Panel s doporucenim', 'Okno s ikonou, co castit, manou a duvodem.')
  p.add(checkbox(p.c, 'Zobrazit panel', 'Skryje / zobrazi cely panel (stejne jako /cm).',
    function() return db.shown end, function(v) O.togglePanel(v) end))
  p.add(checkbox(p.c, 'Zamknout panel', 'Zamceny panel nejde tahat mysi.',
    function() return db.locked end, function(v) db.locked = v if ns.UI.frame then ns.UI.frame:EnableMouse(not v) end end))
  p.add(checkbox(p.c, 'Mimo boj schovat, kdyz neni co delat', 'Panel se ukaze sam, jakmile ma co doporucit nebo zacne boj.',
    function() return db.hideIdle end, function(v) db.hideIdle = v end))
  p.add(slider(p.c, 'Velikost panelu', 'Zvetseni celeho panelu. Meni se jen mimo boj.', 0.6, 2, 0.05,
    function() return db.scale end, function(v)
      db.scale = v
      if ns.UI.frame and not InCombatLockdown() then ns.UI.frame:SetScale(v) ns.UI.reanchor() end
    end, '%.2f x'), 10)

  p.section('Co panel ukazuje')
  p.add(checkbox(p.c, 'Kompaktni: jen ikony', 'Bez textu pod ikonami, duvod je v tooltipu ikony.',
    function() return db.compact end, function(v) db.compact = v end))
  p.add(checkbox(p.c, 'Skryt mana bar', 'Panel bez pruhu many (treba warlock si manu hlida jinak). S kompaktnim rezimem se panel po /reload zmensi na jednu radu ikon.',
    function() return db.hideMana == true end, function(v) db.hideMana = v or nil end))
  p.add(checkbox(p.c, 'Text doporuceni', 'Kratka veta, proc addon radi prave tohle kouzlo.',
    function() return db.showReason end, function(v) db.showReason = v end))
  p.add(checkbox(p.c, 'Info radky (moby, cil, stavy)', 'Kolik mobu, co ma cil, imunity, aggro...',
    function() return db.showInfo end, function(v) db.showInfo = v end))
  p.add(checkbox(p.c, 'Zvuk u nalehavych veci', 'Kratky zvuk, kdyz je potreba rychle reagovat (prerusit, utect, lecit).',
    function() return db.sound end, function(v) db.sound = v end))
  p.add(checkbox(p.c, 'Shrnuti po boji', 'Po boji ukaze, co slo dobre a co zlepsit.',
    function() return db.summary end, function(v) db.summary = v end))
  if ns.class == 'DRUID' then
    p.add(checkbox(p.c, 'Threat metr v bear forme', 'Lista nad panelem: jak blizko je dalsi clen party k tvemu aggru.',
      function() return db.threatBar ~= false end, function(v) db.threatBar = v end))
  end

  p.section('Tlacitko u minimapy')
  p.add(checkbox(p.c, 'Zobrazit tlacitko u minimapy', 'Levy klik = nastaveni, pravy klik = panel. Tazenim ho posunes po okraji minimapy.',
    function() return not (db.minimap and db.minimap.hide) end,
    function(v) db.minimap = db.minimap or {} db.minimap.hide = not v O.updateMinimap() end))

  p.section('Nastroje')
  p.row(button(p.c, 'Vratit panel na misto', 160, function()
    db.point = { 'CENTER', 'CENTER', 0, -190 }
    if ns.UI.frame and not InCombatLockdown() then
      ns.UI.frame:ClearAllPoints() ns.UI.frame:SetPoint('CENTER', UIParent, 'CENTER', 0, -190) ns.UI.reanchor()
    end
  end, 'Panel se vrati doprostred pod postavu.'),
  button(p.c, 'Vytvorit makra', 140, function() if ns.UI.makeMacros then ns.UI.makeMacros() end end,
    'Vytvori makra, kterymi castis doporucene kouzlo jednim tlacitkem (/cm makra).'))
end }

PAGES[#PAGES + 1] = { key = 'combat', name = 'Boj a mana', icon = 'Interface\\Icons\\Ability_DualWield', build = function(p, db)
  local function pct(key) return function() return math.floor((db[key] or 0) * 100 + 0.5) end, function(v) db[key] = v / 100 end end
  p.section('Boj')
  p.add(slider(p.c, 'AoE od kolika mobu', 'Od kolika mobu v boji addon radi plosna kouzla.', 2, 6, 1,
    function() return db.aoe end, function(v) db.aoe = v end, '%d mobu'))
  p.add(slider(p.c, 'Healing potion / healthstone pod', 'Pri kolika % zivotu addon pripomene potion nebo healthstone.', 10, 60, 5,
    function() return db.potionHP or 30 end, function(v) db.potionHP = v end, '%d %% HP'))
  if ns.class == 'MAGE' then
    p.add(checkbox(p.c, 'Ice Barrier pred pullem', 'Mimo boj pripomene Ice Barrier, at jdes do boje se stitem.',
      function() return db.prebarrier end, function(v) db.prebarrier = v end), 8)
  end

  p.section('Mana', 'Kdy pit, setrit a sahat po wandu nebo mana gemu.')
  local g, s = pct('drinkMana') p.add(slider(p.c, 'Pit mimo boj pod', 'Mimo boj doporuci piti, kdyz mas mene many.', 20, 90, 5, g, s, '%d %%'))
  g, s = pct('conserveMana') p.add(slider(p.c, 'Setrit manou pod', 'Pod touto hranici addon voli levnejsi kouzla a nedela AoE na par mobu.', 10, 60, 5, g, s, '%d %%'))
  g, s = pct('wandMana') p.add(slider(p.c, 'Wand pod', 'Na dorazeni wandem, kdyz dochazi mana (0 = nikdy).', 0, 30, 1, g, s, '%d %%'))
  if ns.class == 'MAGE' then
    g, s = pct('gemMana') p.add(slider(p.c, 'Mana gem v boji pod', 'V boji pouzit mana gem pod touto hranici.', 20, 90, 5, g, s, '%d %%'))
  end

  if ns.class == 'WARLOCK' then
    p.section('Warlock')
    p.add(choice(p.c, 'Pet', 'Ktereho demona addon doporuci privolat.', { { 'auto', 'automaticky' }, { 'Imp', 'Imp' },
      { 'Voidwalker', 'Voidwalker' }, { 'Succubus', 'Succubus' }, { 'Felhunter', 'Felhunter' } },
      function() return db.lockPet end, function(v) db.lockPet = v end))
    p.add(choice(p.c, 'Curse', 'Kterou curse drzet na cili. Automaticky: Elements, kdyz je v parte mag, jinak Agony.',
      { { 'auto', 'automaticky' }, { 'Curse of the Elements', 'Elements' }, { 'Curse of Recklessness', 'Recklessness' },
        { 'Curse of Weakness', 'Weakness' }, { 'Curse of Exhaustion', 'Exhaustion' }, { 'Curse of Shadow', 'Shadow' },
        { 'Curse of Tongues', 'Tongues' }, { 'Curse of Doom', 'Doom' }, { 'none', 'zadna (jen Bane)' } },
      function() return db.lockCurse end, function(v) db.lockCurse = v end))
    p.add(choice(p.c, 'Hlavni kouzlo (filler)', 'Automaticky = to, co podle talentu a spell poweru dava nejvic za sekundu castu.',
      { { 'auto', 'automaticky' }, { 'Shadow Bolt', 'Shadow Bolt' }, { 'Searing Pain', 'Searing Pain' }, { 'Incinerate', 'Incinerate' } },
      function() return db.lockFiller end, function(v) db.lockFiller = v if ns.Warlock then pcall(ns.Warlock.refresh) end end))
    p.add(checkbox(p.c, 'Multi-DoT na dalsi moby', 'Radit DoTy i na moby kolem (s tabem).',
      function() return db.multiDot ~= false end, function(v) db.multiDot = v end), 8)
    p.add(slider(p.c, 'Drzet aspon soul shardu', 'Shadowburn / Soul Fire jen nad timto poctem.', 0, 10, 1,
      function() return db.shardKeep end, function(v) db.shardKeep = v end, '%d'))
    p.add(checkbox(p.c, 'Hlidat soul shardy nad maximum', 'Mimo boj se nad panelem ukaze tlacitko "Zahodit X soul shardu" (hra mazani '
      .. 'dovoli jen na klik). Totez prikazem /cm shardy.',
      function() return db.shardTrim ~= false end, function(v) db.shardTrim = v
        if ns.Warlock and ns.Warlock.updateShardButton then pcall(ns.Warlock.updateShardButton) end end), 8)
    p.add(slider(p.c, 'Maximum soul shardu', 'Nad timto poctem addon nabidne shardy zahodit.', 1, 40, 1,
      function() return db.shardMax or 10 end, function(v) db.shardMax = v
        if ns.Warlock and ns.Warlock.updateShardButton then pcall(ns.Warlock.updateShardButton) end end, '%d'), 6, 24)
    p.add(slider(p.c, 'Drain Soul na dorazeni do', 'Dokud nemas tolik shardu, dorazej Drain Soulem.', 0, 20, 1,
      function() return db.shardWant end, function(v) db.shardWant = v end, '%d'))
  elseif ns.class == 'PALADIN' then
    p.section('Paladin')
    p.add(choice(p.c, 'Seal', 'Automaticky: Righteousness, pri nedostatku many Wisdom.',
      { { 'auto', 'automaticky' }, { 'Seal of Righteousness', 'Righteousness' }, { 'Seal of the Crusader', 'Crusader' },
        { 'Seal of Wisdom', 'Wisdom' }, { 'Seal of Command', 'Command' }, { 'Seal of Light', 'Light' }, { 'Seal of Justice', 'Justice' } },
      function() return db.palSeal end, function(v) db.palSeal = v end))
  end
end }

PAGES[#PAGES + 1] = { key = 'party', name = 'Parta', icon = 'Interface\\Icons\\Ability_Warrior_BattleShout', build = function(p, db)
  p.section('Parta s tankem', 'Aby sis nebral aggro: chvili pockat po pullu a AoE az pozdeji.')
  p.add(slider(p.c, 'Pockat na tanka po pullu', 'Kolik sekund po pullu nechat tanka nabrat aggro, nez zacnes.', 0, 4, 0.5,
    function() return db.tankWait end, function(v) db.tankWait = v end, '%.1f s'))
  p.add(slider(p.c, 'AoE az po', 'AoE kouzla az po tolika sekundach boje. Uci se samo: kdyz strhnes aggro, prodlouzi se.', 0, 8, 0.5,
    function() return db.aoeDelay end, function(v) db.aoeDelay = v end, '%.1f s'))
  p.section('Znacky a jmenovky')
  p.add(checkbox(p.c, 'Znacky u jmenovek nepratel', 'Kdo bije koho, na koho mob jde, CC a co prerusit.',
    function() return db.plates ~= false end, function(v) db.plates = v end))
  p.add(checkbox(p.c, 'Lista se znackami ve skupine', 'Mala lista: lebka = zabit prvni, mesic = CC, smazat znacky.',
    function() return db.markBarOn == true end, function(v) db.markBarOn = v if ns.Assist then pcall(ns.Assist.applyVisibility) end end))
  p.add(checkbox(p.c, 'Sdilet aktivni quest s partou', 'Kdyz nekdo v parte (s ClaudeMasterem) aktivuje quest, aktivuje se i ostatnim, kteri ho maji v logu.',
    function() return db.partyFocus ~= false end, function(v) db.partyFocus = v end))
  p.add(checkbox(p.c, 'Sipka sama na dalsi krok trasy', 'Kdyz splnis nebo odevzdas sledovany quest, sipka se prepne na dalsi krok trasy.',
    function() return db.routeAutoNext ~= false end, function(v) db.routeAutoNext = v end))
  p.add(checkbox(p.c, 'Mazat sipku po dosazeni cile', 'Sipku, kterou nastavil addon, smaze, kdyz dorazis na misto (15 yd), promluvis s NPC u cile, splnis cil nebo odevzdas quest. Tvoje vlastni sipky nechava.',
    function() return db.routeWpAuto ~= false end, function(v) db.routeWpAuto = v end))
  p.add(checkbox(p.c, 'Hlasit, kdyz partak dokonci quest', 'Zvuk a zprava v chatu, kdyz partak (s ClaudeMasterem) dokonci spolecny quest nebo ho odevzda driv nez ty.',
    function() return db.routeNotify ~= false end, function(v) db.routeNotify = v end))
  p.add(checkbox(p.c, 'Vykricniky questu na mape', 'Na svetove mape barevne vykricniky u questu "Po ceste muzes vzit" z trasy (barva = obtiznost jako ve hre). Klik = sipka.',
    function() return db.routeMapPins ~= false end, function(v) db.routeMapPins = v if ns.Route and ns.Route.mapPinsRefresh then pcall(ns.Route.mapPinsRefresh) end end))
  p.add(checkbox(p.c, 'Rudy a byliny na mape (podle profese)', 'Mas Mining / Herbalism: na mape (i OpenMap) uzly z ForeverDB. Okraj = sance: cervena = maly skill, oranzova / zluta / zelena = skill-up, seda = uz nic. Klik = sipka.',
    function() return db.gatherPins ~= false end, function(v) db.gatherPins = v if ns.Gather then ns.Gather.refresh(true) end end))
  p.add(checkbox(p.c, 'Rudy a byliny na minimape', 'Uzly v dosahu minimapy se stejnymi barvami jako na mape (nezavisle na volbe pro velkou mapu). Najeti = potrebny a tvuj skill.',
    function() return db.gatherMini ~= false end, function(v) db.gatherMini = v end))
  p.add(checkbox(p.c, 'Ukazovat i sede uzly', 'Uzly, ktere uz skill nezvednou (porad z nich ale padaji suroviny).',
    function() return db.gatherGrey ~= false end, function(v) db.gatherGrey = v if ns.Gather then ns.Gather.refresh(true) end end))
  p.add(checkbox(p.c, 'Vykricniky questu na minimape', 'Questy k vzeti v dosahu minimapy (stejne barvy jako na mape). Najeti = info o questu, klik = sipka.',
    function() return db.routeMiniPins ~= false end, function(v) db.routeMiniPins = v end))
  p.add(checkbox(p.c, 'Pamet moba v tooltipu', 'V tooltipu nepritele: co si addon pamatuje (imunity, kouzla, utek).',
    function() return db.tipMob ~= false end, function(v) db.tipMob = v end))
end }

------------------------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------------------------
local function buildCard(parent)
  local b = CreateFrame('Button', nil, parent, 'BackdropTemplate')
  b:SetSize(CW, 56)
  backdrop(b, { 0, 0, 0, 0.35 }, { 0.36, 0.28, 0.17, 1 })
  b.radio = b:CreateTexture(nil, 'ARTWORK') b.radio:SetSize(14, 14) b.radio:SetPoint('TOPLEFT', 10, -10)
  b.radio:SetTexture(WHITE)
  b.dot = b:CreateTexture(nil, 'OVERLAY') b.dot:SetSize(8, 8) b.dot:SetPoint('CENTER', b.radio) b.dot:SetTexture(WHITE)
  b.title = label(b, '', 13, 1, 1, 1) b.title:SetPoint('TOPLEFT', 32, -9)
  b.tag = label(b, '', 10, 0.5, 0.9, 0.5) b.tag:SetPoint('LEFT', b.title, 'RIGHT', 8, 0)
  b.prog = label(b, '', 11, 0.85, 0.8, 0.7) b.prog:SetPoint('TOPRIGHT', -10, -10) b.prog:SetJustifyH('RIGHT')
  b.desc = label(b, '', 10, unpack(J.sub)) b.desc:SetPoint('TOPLEFT', 32, -27) b.desc:SetPoint('RIGHT', -10, 0)
  b.desc:SetWordWrap(true)
  b:SetScript('OnEnter', function() if not b.sel then b:SetBackdropBorderColor(accent(0.6)) end end)
  b:SetScript('OnLeave', function() if not b.sel then b:SetBackdropBorderColor(0.36, 0.28, 0.17, 1) end end)
  function b.set(sel)
    b.sel = sel
    b.dot:SetShown(sel)
    b.radio:SetVertexColor(sel and 0.15 or 0.08, sel and 0.15 or 0.08, sel and 0.18 or 0.1, 1)
    b.dot:SetVertexColor(accent())
    b:SetBackdropColor(sel and 0.3 or 0.16, sel and 0.2 or 0.11, sel and 0.1 or 0.07, sel and 0.95 or 0.85)
    b:SetBackdropBorderColor(sel and J.gold[1] or 0.36, sel and J.gold[2] or 0.28, sel and J.gold[3] or 0.17, 1)
  end
  return b
end

PAGES[#PAGES + 1] = { key = 'build', name = 'Build', icon = 'Interface\\Icons\\INV_Misc_Book_11', build = function(p, db)
  local T = ns.Talents
  p.section('Smer talentu', 'Podle buildu addon radi talenty (tooltip v okne talentu + chat pri volnem bodu) a hodnoti gear.')
  local cards, cardKeys = {}, {}
  local MAXC = 5
  for i = 1, MAXC do
    local cd = buildCard(p.c)
    cd:SetScript('OnClick', function()
      if not T then return end
      local k = cardKeys[i]
      T.select(k ~= 'auto' and k or nil)
      p.refresh()
    end)
    cards[i] = cd
    p.add(cd, i == 1 and 6 or 4)
  end
  local warn = p.note('', 11)
  warn.fs:SetTextColor(1, 0.65, 0.3)

  p.section('Dalsi body podle vybraneho buildu')
  local nextLines = {}
  for i = 1, 3 do
    local f = CreateFrame('Frame', nil, p.c) f:SetSize(CW, 34)
    f.icon = f:CreateTexture(nil, 'ARTWORK') f.icon:SetSize(26, 26) f.icon:SetPoint('TOPLEFT', 0, -2)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.name = label(f, '', 12, 1, 0.85, 0.3) f.name:SetPoint('TOPLEFT', 34, -1)
    f.why = label(f, '', 10, 0.7, 0.72, 0.78) f.why:SetPoint('TOPLEFT', 34, -16) f.why:SetWidth(CW - 34)
    f.why:SetWordWrap(true) f.why:SetSpacing(1)
    nextLines[i] = f
    p.add(f, 4)
  end
  local none = p.note('', 11)

  p.row(button(p.c, 'Ulozit moje talenty', 150, function()
    if T and T.saveCustom() then T.select('custom') ns.say('Tvoje talenty ulozeny jako vlastni build.')
    else ns.say('Nemas zadne talenty k ulozeni.') end
    p.refresh()
  end, 'Ulozi talenty, ktere mas ted, jako vlastni build. Hodi se, kdyz si build skladas sam, nebo pred prestavbou u trenera.'),
  button(p.c, 'Smazat vlastni', 120, function()
    if db.talentBuild == 'custom' then T.select(nil) end
    db.customBuild = nil p.refresh()
  end, 'Smaze ulozeny vlastni build.'),
  button(p.c, 'Vypsat do chatu', 130, function() if T then T.say(true) end end, 'Dalsi 3 body do chatu (/cm talent).'))

  p.section('Vahy statu pro gear', 'Podle ceho se hodnoti itemy (sipky v batohu a tooltipu). Automaticky = podle buildu.')
  local CLASS_SPECS = { MAGE = { 'frost', 'fire', 'arcane' }, WARLOCK = { 'destro', 'affli', 'demo' },
    PALADIN = { 'ret', 'prot', 'holy' }, DRUID = { 'balance', 'feral', 'resto' },
    SHAMAN = { 'shhybrid', 'shresto', 'shele', 'shenh' }, HUNTER = { 'hunter' } }
  p.add(choice(p.c, 'Vahy', 'Vlastni vahy nastavis prikazem /cm vahy str=1 sta=0.5 ...', function()
    local o = { { 'auto', 'automaticky' } }
    for _, k in ipairs(CLASS_SPECS[ns.class] or {}) do
      local s = ns.Gear and ns.Gear.SPECS[k]
      if s then o[#o + 1] = { k, s.label } end
    end
    if db.gearWeights then o[#o + 1] = { 'custom', 'vlastni' } end
    return o
  end, function() return db.gearSpec or 'auto' end, function(v) if ns.Gear then ns.Gear.applySpec(v) end end))

  local nf = { refresh = function()
    if not T then return end
    pcall(ns.scanTalents)
    local list, cur, auto = T.list(), db.talentBuild, T.autoKey()
    cardKeys[1] = 'auto'
    for i, k in ipairs(list) do cardKeys[i + 1] = k end
    for i = 1, MAXC do
      local cd, k = cards[i], cardKeys[i]
      if i > #list + 1 then cd:Hide()
      else
        cd:Show()
        local b = k == 'auto' and T.get(auto) or T.get(k)
        if k == 'auto' then
          cd.title:SetText('Automaticky')
          cd.desc:SetText('Podle toho, kam davas body. Ted: ' .. (b and b.label or '?') .. '.')
          cd.tag:SetText('')
        else
          cd.title:SetText(b.label)
          cd.desc:SetText(b.desc or '')
          cd.tag:SetText(k == auto and (T.mainBand() and 'podle talentu' or 'vychozi') or '')
        end
        local have, total = T.progress(k == 'auto' and auto or k)
        cd.prog:SetText(total > 0 and ('%d / %d bodu'):format(have, total) or '')
        cd.set((k == 'auto' and cur == nil) or k == cur)
      end
    end
    -- jiny smer, nez kam mas body -> potreba prestavet talenty
    local key = T.buildKey()
    local off = T.offBuild(key)
    if off >= 3 and key ~= auto then
      warn.fs:SetText(('Mas %d bodu mimo tento build. Pro zmenu smeru si u trenera resetuj talenty - addon ti pak poradi body jeden po druhem.'):format(off))
    elseif off >= 3 then
      warn.fs:SetText(('%d bodu mas mimo build - nevadi, addon radi jen dalsi body.'):format(off))
      warn.fs:SetTextColor(0.6, 0.62, 0.68)
    else warn.fs:SetText('') end
    if key ~= auto then warn.fs:SetTextColor(1, 0.65, 0.3) end
    local nx = T.next(3)
    for i, f in ipairs(nextLines) do
      local r = nx[i]
      if r then
        local tex = r.e and r.e.spellId and C_Spell and C_Spell.GetSpellTexture and ns.safe(ns.pc(C_Spell.GetSpellTexture, r.e.spellId))
        f.icon:SetTexture(tex or 'Interface\\Icons\\INV_Misc_QuestionMark')
        local canTxt = ''
        if r.can then
          local n = math.min(T.freePoints() or 0, r.target - r.cur)
          canTxt = n > 1 and ('  |cff55ee66- muzes hned (az +%d)|r'):format(n) or '  |cff55ee66- muzes hned (+1)|r'
        end
        f.name:SetText(('%s  |cffaaaaaa%d/%d|r%s'):format(r.name, r.cur, r.target, canTxt))
        f.why:SetText(r.why)
        f:SetHeight(math.max(32, 18 + math.ceil(f.why:GetStringHeight()) + 2))
        f:Show()
      else f:Hide() end
    end
    if not ns.talentsRead then none.fs:SetText('Talenty se nepodarilo precist - otevri jednou okno talentu (N).')
    elseif #nx == 0 then none.fs:SetText('Build mas kompletni.')
    else none.fs:SetText(('Volne body: %d  (x/y = mas / cil buildu; volne body se deli mezi vsechny radky)'):format(T.freePoints())) end
  end }
  p.items[#p.items + 1] = nf
end }

PAGES[#PAGES + 1] = { key = 'items', name = 'Veci a questy', icon = 'Interface\\Icons\\INV_Misc_Bag_08', build = function(p, db)
  p.section('Obchodnik')
  p.add(checkbox(p.c, 'Automaticky opravit', 'U obchodnika, ktery umi opravovat, opravi vybaveni.',
    function() return db.autoRepair ~= false end, function(v) db.autoRepair = v end))
  p.add(checkbox(p.c, 'Automaticky prodat sede veci', 'U obchodnika proda sedy junk. Ostatni oznacene veci prodas minci na okne obchodnika.',
    function() return db.autoSell ~= false end, function(v) db.autoSell = v end))
  p.add(checkbox(p.c, 'Nabizet zasoby (jidlo, piti, reagencie, munice)', 'U obchodnika ukaze panel "Nakup" s jidlem a pitim pro tvuj level, '
    .. 'reagenciemi tvoji tridy a munici lovce (do 20 ks jidla / piti). Koupis jednim klikem.',
    function() return db.supplies ~= false end, function(v) db.supplies = v end))
  p.add(checkbox(p.c, 'Pripominat trenera tridy', 'Po novem levelu napise, ktera kouzla se uz muzes u trenera naucit a za kolik '
    .. '(seznam si addon zapamatuje pri navsteve trenera).',
    function() return db.trainerTip ~= false end, function(v) db.trainerTip = v end))
  p.add(checkbox(p.c, 'V tooltipu itemu: kolik maji dalsi postavy', 'Addon si pamatuje batohy a banku vsech tvych postav na uctu. V tooltipu itemu napise "Mas i: Oggy 20 (banka 5)".',
    function() return db.altTips ~= false end, function(v) db.altTips = v end))
  p.add(checkbox(p.c, 'Respawn mobu', 'Addon se uci, za jak dlouho se moby na miste znovu objevi. V tooltipu moba "Respawn \226\137\1365 min", pri cisteni tabora varovani "Respawn: X asi za 15 s".',
    function() return db.respawnOn ~= false end, function(v) db.respawnOn = v end))
  p.add(checkbox(p.c, 'Notifikace vlevo nahore (misto chatu)', 'Automaticke hlasky (respawn, partak dokoncil quest, trener, layer, nasazeno, opraveno...) jako male notifikace vlevo nahore. '
    .. 'Tahem za notifikaci je presunes, pravy klik zavre.',
    function() return db.toasts ~= false end, function(v) db.toasts = v end))
  p.add(checkbox(p.c, 'Hlasit zmenu layeru', 'Zmena layeru (pozna podle questgiveru / obchodniku, layery v zone oznaci A, B, C...) a partak na jinem layeru (rekne hra). /cm layer = stav.',
    function() return db.layerTips ~= false end, function(v) db.layerTips = v end))
  p.section('Vybaveni', 'Addon hodnoti itemy podle vah statu tveho buildu (zalozka Build).')
  p.add(checkbox(p.c, 'Sipky a hodnoceni v batohu a tooltipu', 'Zelena sipka = lepsi pro tebe, v tooltipu o kolik %.',
    function() return db.gearTips ~= false end, function(v) db.gearTips = v
      if ns.Gear and ns.Gear.refreshBags then pcall(ns.Gear.refreshBags) end end))
  p.add(checkbox(p.c, 'Automaticky nasazovat lepsi veci', 'Mimo boj nasadi lepsi kus z batohu a napise do chatu, co vymenil. '
    .. 'Veci s neznamym efektem (Chance on hit apod.) necha na tobe.',
    function() return db.autoEquip end, function(v) db.autoEquip = v if v and ns.Gear and ns.Gear.queueAuto then ns.Gear.queueAuto(0.2) end end))
  p.add(slider(p.c, 'Jen kdyz je lepsi aspon o', 'Mala zlepseni nech byt - zabrani zbytecnemu prehazovani.', 1, 25, 1,
    function() return db.autoEquipPct or 5 end, function(v) db.autoEquipPct = v end, '%d %%'), 8, 24)
  p.add(checkbox(p.c, 'Nasazovat i BoE (navaze se)', 'Veci "Binds when equipped" se nasazenim navazou na postavu a uz je neprodas '
    .. 'na aukci ani nedas partakovi. Vypnuto = takove veci jen oznaci sipkou.',
    function() return db.autoEquipBoE end, function(v) db.autoEquipBoE = v end), 6, 24)
  p.add(checkbox(p.c, 'Gear podle specu (dual spec)', 'Ke kazdemu specu si addon pamatuje, co mas na sobe. Po prepnuti specu '
    .. 'nabidne jednim klikem prehodit gear z batohu - ulozenou sadu, nebo nejlepsi kusy podle statu noveho specu '
    .. '(destro = ohen, affli = stin, tank / heal / dps). Rucne: /cm sada.',
    function() return db.specGear ~= false end, function(v) db.specGear = v end))
  p.add(checkbox(p.c, 'V tooltipu i ostatni specy (offspec)', 'Pod porovnanim ukaze, o kolik by vec byla lepsi pro jine specy '
    .. 'tve tridy (proti jejich ulozene sade, jinak proti tomu, co mas na sobe). Takove veci addon neoznaci k prodeji.',
    function() return db.offspecTips ~= false end, function(v) db.offspecTips = v end), 6, 24)
  p.add(checkbox(p.c, 'V tooltipu i tvoje dalsi postavy', 'Komu z tvych postav na uctu by vec pomohla (podle jejich vybaveni, specu '
    .. 'a levelu z posledniho prihlaseni; trida musi umet vec nosit). Takove veci addon neoznaci k prodeji. Soulbound se neukazuje.',
    function() return db.altGearTips ~= false end, function(v) db.altGearTips = v end), 6, 24)
  p.add(checkbox(p.c, 'V tooltipu: prodat, nebo rozlozit', 'U vybavy, ktera nikomu z tvych postav nepomuze: cena u obchodnika, co da disenchant '
    .. '(ForeverDB) a kolik to vynese podle cen z aukce, cena na aukci (BoE) a co se vyplati nejvic. Rozlozit radi jen, kdyz nekdo na uctu ma Enchanting.',
    function() return db.salvageTips ~= false end, function(v) db.salvageTips = v end), 6, 24)
  p.add(checkbox(p.c, 'Partaci bez addonu: odhad z inspectu', 'Od hracu bez ClaudeMasteru addon nedostane data. Mimo boj si je proto '
    .. 'po jednom prozkouma (inspect, do ~28 yd) a pri hodu na loot ukaze odhad, komu by item pomohl (vychozi vahy jejich classy).',
    function() return db.peerInspect == true end, function(v) db.peerInspect = v end), 6, 24)

  p.add(checkbox(p.c, 'Pripominat Find Herbs / Find Minerals', 'Kdyz sledovani bylin nebo rud na minimape neni zapnute '
    .. '(typicky po smrti), ukaze se tip - klik ho zapne. Pravy klik na tip = skryt na 30 min.',
    function() return db.trackHint ~= false end, function(v) db.trackHint = v end), 12)
  p.add(checkbox(p.c, 'Kempy: co kemp dava a jestli se ti hodi', 'U ohne ukaze okenko s bonusy kempu (Camp Benefits) a u kazdeho, '
    .. 'jestli se ti hodi podle vah statu. V tooltipu vybaveni kempu napise jeho bonus, kdyz ho addon uz nekdy videl.',
    function() return db.campTip ~= false end, function(v) db.campTip = v
      if ns.Camp then pcall(ns.Camp.update) end end), 12)
  p.section('Questy pod minimapou')
  p.add(checkbox(p.c, 'Jen questy z aktualni oblasti', 'Seznam ukaze jen questy z mista, kde jsi.',
    function() return db.questZone == true end, function(v) db.questZone = v questsUpd() end))
  p.add(checkbox(p.c, 'Radit podle vzdalenosti', 'Nejblizsi quest nahore.',
    function() return db.questSort == true end, function(v) db.questSort = v questsUpd() end))
  p.add(checkbox(p.c, 'Varovat pred odletem', 'Pri otevreni mapy letu napise, ktere questy v teto oblasti jeste zbyva odevzdat '
    .. 'nebo dokoncit (potrebuje addon ForeverDB).',
    function() return db.routeWarn ~= false end, function(v) db.routeWarn = v end))
  p.add(checkbox(p.c, 'Pomocnik pro levelovani profesi', 'U okna profese tlacitko, ktere vybere recept s nejlepsim skillupem a jednim klikem vyrobi davku; '
    .. 'k tomu co vyrabet pak a co chybi (klik = kde sehnat). /cm profese = vypis.',
    function() return db.craftHelp ~= false end, function(v) db.craftHelp = v end))
  p.row(button(p.c, 'Trasa questu', 130, function() if ns.Route then ns.Route.toggle() end end,
    'Poradi zastavek s nejkratsi cestou, navazujici questy a questy po ceste (/cm trasa). Potrebuje addon ForeverDB.'))
  p.row(button(p.c, 'Zobrazit / skryt questy', 170, function() if ns.Quests then ns.Quests.toggle('') end end, '/cm questy'),
    button(p.c, 'Sdilet questy s partou', 170, function() if ns.Quests and ns.Quests.shareAll then ns.Quests.shareAll() end end, '/cm sdilej'))
end }

PAGES[#PAGES + 1] = { key = 'bank', name = 'Banka a batohy', icon = 'Interface\\Icons\\INV_Misc_Bag_10_Blue', build = function(p, db)
  p.section('Banka a batohy', 'Co mas v bance a v batozich vsech postav na uctu - i kdyz u banky nejsi nebo hrajes za jinou postavu. Banka se uklada pri kazdem otevreni, batohy prubezne. Najeti = tooltip, Shift+klik = odkaz do chatu.')
  local A = ns.Account
  local pc = ns.pc
  local status = p.note('', 11)
  -- postava + hledani
  local chars, ci = {}, 1
  local who = button(p.c, 'Postava', 210, function() end, 'Klik = dalsi postava, pravy klik = predchozi. Na konci: vsechny postavy najednou (barva podkladu = postava).')
  local MODES = { { 'bank', 'Banka' }, { 'bags', 'Batohy' }, { 'both', 'Banka + batohy' } }
  local mi = 1
  for i, m in ipairs(MODES) do if m[1] == db.bankView then mi = i end end
  local modeB = button(p.c, 'Banka', 120, function() end, 'Klik = banka / batohy / oboji.')
  local SORTS = { { 'typ', 'Typ' }, { 'q', 'Kvalita' }, { 'name', 'Jmeno' }, { 'n', 'Pocet' }, { 'lvl', 'Item level' },
    { 'price', 'Cena u vendora' }, { 'ch', 'Postava' } }
  local si = 1
  for i, m in ipairs(SORTS) do if m[1] == db.bankSort then si = i end end
  local sortB = button(p.c, 'Radit: Typ', 140, function() end, 'Razeni: typ, kvalita, jmeno, pocet, item level, cena u vendora, postava (u vsech postav). Pravy klik = zpet.')
  local eb = CreateFrame('EditBox', nil, p.c, 'BackdropTemplate')
  eb:SetSize(math.max(100, CW - 360), 24) eb:SetAutoFocus(false)
  eb:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  eb:SetBackdropColor(0, 0, 0, 0.55) eb:SetBackdropBorderColor(0.45, 0.35, 0.2, 1)
  eb:SetFont(FONT, 12, '') eb:SetTextInsets(8, 8, 0, 0) eb:SetTextColor(1, 1, 1)
  eb.hint = label(eb, 'Hledat...', 11, unpack(J.dim)) eb.hint:SetPoint('LEFT', 8, 0)
  eb:SetScript('OnEscapePressed', function() eb:ClearFocus() end)
  eb:SetScript('OnEnterPressed', function() eb:ClearFocus() end)
  p.row(who, modeB, sortB, eb)
  -- mrizka ikon
  local grid = CreateFrame('Frame', nil, p.c) grid:SetSize(CW, 10)
  p.add(grid, 8)
  local cells, SZ, GAP = {}, 36, 4
  local function cell(i)
    local b = cells[i]
    if b then return b end
    b = CreateFrame('Button', nil, grid, 'BackdropTemplate')
    b:SetSize(SZ, SZ)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b:SetBackdropColor(0, 0, 0, 0.5)
    b.ic = b:CreateTexture(nil, 'ARTWORK') b.ic:SetPoint('TOPLEFT', 2, -2) b.ic:SetPoint('BOTTOMRIGHT', -2, 2)
    b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cnt = b:CreateFontString(nil, 'OVERLAY') b.cnt:SetFont(FONT, 11, 'OUTLINE') b.cnt:SetPoint('BOTTOMRIGHT', -2, 2)
    b:SetScript('OnEnter', function(self)
      if not self.id then return end
      GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
      pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
      if (self.bk or 0) > 0 then GameTooltip:AddLine(('V bance: %d'):format(self.bk), 0.4, 0.8, 1) end
      if (self.bg or 0) > 0 then GameTooltip:AddLine(('V batozich: %d'):format(self.bg), 0.4, 0.8, 1) end
      if self.who then GameTooltip:AddLine('Postava: ' .. self.who, 1, 1, 1) end
      if self.sum and self.sum ~= self.n then GameTooltip:AddLine(('Celkem u vsech postav: %d'):format(self.sum), 0.6, 0.9, 0.6) end
      GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    b:SetScript('OnClick', function(self)
      if self.id and ns.isLinkClick() then ns.chatLink('item:' .. self.id) end
    end)
    cells[i] = b
    return b
  end
  local function info(id)
    local gi = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name, _, q, ilvl, _, typ, _, _, _, tex, price = pc(gi, id)
    if not tex and GetItemIcon then tex = pc(GetItemIcon, id) end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pc(C_Item.RequestLoadItemDataByID, id) end
    return ns.safe(name), ns.safeNum(q), ns.safe(typ), tex, ns.safeNum(ilvl), ns.safeNum(price)
  end
  local pending = false
  -- barvy podkladu postav v rezimu "vsechny postavy"
  local PAL = { { 0.25, 0.55, 1 }, { 1, 0.55, 0.15 }, { 0.3, 0.85, 0.35 }, { 0.85, 0.3, 0.85 }, { 1, 0.9, 0.2 },
    { 0.2, 0.85, 0.85 }, { 1, 0.3, 0.3 }, { 0.6, 0.45, 0.3 }, { 0.65, 0.65, 0.75 }, { 0.5, 0.3, 1 } }
  local function hex(c) return ('|cff%02x%02x%02x'):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end
  local function draw()
    chars = A and A.bankChars and A.bankChars() or {}
    local nOpt = #chars + (#chars > 1 and 1 or 0)   -- posledni volba = vsechny postavy
    if ci > nOpt or ci < 1 then ci = 1 end
    local all = #chars > 1 and ci == #chars + 1
    local c = chars[ci]
    who.text:SetText(all and 'Vsechny postavy' or (c and A.label(c)) or 'Postava: -')
    local mode = MODES[mi][1]
    modeB.text:SetText(MODES[mi][2])
    for _, b in ipairs(cells) do b:Hide() end
    if not c and not all then
      status.fs:SetText('Zatim nic ulozeno.')
      status.fit() grid:SetHeight(1) p.layout() return
    end
    local filt = (eb:GetText() or ''):lower()
    eb.hint:SetShown(filt == '' and not eb:HasFocus())
    local list, kinds, missing = {}, {}, false
    local sum = {}   -- [id] = soucet u vsech zobrazenych postav (do tooltipu)
    for idx, ch in ipairs(chars) do
      if all or idx == ci then
        local src = {}
        if mode ~= 'bags' then for id, n in pairs(ch.bank or {}) do src[id] = { (src[id] or {})[1] or 0, n } end end
        if mode ~= 'bank' then for id, n in pairs(ch.bags or {}) do src[id] = { n, (src[id] or {})[2] or 0 } end end
        for id, e in pairs(src) do
          local bg, bk = e[1] or 0, e[2] or 0
          local n = bg + bk
          local name, q, typ, tex, ilvl, price = info(id)
          if not name then missing = true end
          kinds[id] = true
          sum[id] = (sum[id] or 0) + n
          if filt == '' or (name and name:lower():find(filt, 1, true)) then
            list[#list + 1] = { id = id, n = n, bg = bg, bk = bk, name = name or ('#' .. id), q = q or 1, typ = typ or '~', tex = tex,
              ch = idx, who = A.label(ch), lvl = ilvl or 0, price = (price or 0) * n }
          end
        end
      end
    end
    -- razeni podle volby; pri shode typ, kvalita, jmeno, postava (stejne itemy ruznych postav vedle sebe)
    local sk = SORTS[si][1]
    sortB.text:SetText('Radit: ' .. SORTS[si][2])
    local function base(x, y)
      if x.typ ~= y.typ then return x.typ < y.typ end
      if x.q ~= y.q then return x.q > y.q end
      if x.name ~= y.name then return x.name < y.name end
      return x.ch < y.ch
    end
    table.sort(list, function(x, y)
      if sk == 'q' and x.q ~= y.q then return x.q > y.q end
      if sk == 'name' and x.name ~= y.name then return x.name < y.name end
      if sk == 'n' and x.n ~= y.n then return x.n > y.n end
      if sk == 'lvl' and x.lvl ~= y.lvl then return x.lvl > y.lvl end
      if sk == 'price' and x.price ~= y.price then return x.price > y.price end
      if sk == 'ch' and x.ch ~= y.ch then return x.ch < y.ch end
      return base(x, y)
    end)
    local cols = math.max(1, math.floor((CW + GAP) / (SZ + GAP)))
    for i, e in ipairs(list) do
      local b = cell(i)
      b.id, b.n, b.bg, b.bk = e.id, e.n, e.bg, e.bk
      b.who, b.sum = all and e.who or nil, all and sum[e.id] or nil
      b.ic:SetTexture(e.tex or 'Interface\\Icons\\INV_Misc_QuestionMark')
      b.cnt:SetText(e.n > 1 and e.n or '')
      if all then
        local pc2 = PAL[(e.ch - 1) % #PAL + 1]
        b:SetBackdropColor(pc2[1], pc2[2], pc2[3], 0.75)
      else
        b:SetBackdropColor(0, 0, 0, 0.5)
      end
      local col = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.q]
      if col and e.q >= 2 then b:SetBackdropBorderColor(col.r, col.g, col.b, 1) else b:SetBackdropBorderColor(0.36, 0.28, 0.17, 1) end
      b:ClearAllPoints()
      b:SetPoint('TOPLEFT', ((i - 1) % cols) * (SZ + GAP), -math.floor((i - 1) / cols) * (SZ + GAP))
      b:Show()
    end
    grid:SetHeight(math.max(1, math.ceil(#list / cols) * (SZ + GAP)))
    local total = 0
    for _ in pairs(kinds) do total = total + 1 end
    local extra = ''
    if all then
      -- legenda: barva = postava
      local lg = {}
      for idx, ch in ipairs(chars) do lg[#lg + 1] = hex(PAL[(idx - 1) % #PAL + 1]) .. (ch.full or ch.name or '?') .. '|r' end
      extra = '\n' .. table.concat(lg, '   ')
    elseif mode ~= 'bags' then
      if c.bankAt and c.bankAt > 0 and date then extra = ', banka ulozena ' .. date('%d.%m. %H:%M', c.bankAt)
      elseif not c.bank then extra = ', |cffff8855banku tahle postava jeste neotevrela|r' end
    end
    local pos = #chars > 1 and ('   |cff8a93a6' .. (all and 'vsechny postavy' or ('postava ' .. ci .. ' z ' .. #chars)) .. '|r')
      or '   |cff8a93a6(dalsi postavy se objevi, az se za ne jednou prihlasis)|r'
    status.fs:SetText(('%d druhu itemu%s%s%s'):format(total, filt ~= '' and (' (zobrazeno ' .. #list .. ')') or '', all and pos or (extra .. pos),
      all and extra or ''))
    status.fit()
    p.layout() p.upd()
    -- nektere itemy hra jeste nenacetla -> prekreslit za chvili
    if missing and not pending and C_Timer then
      pending = true
      C_Timer.After(1, function() pending = false if grid:IsVisible() then pcall(draw) end end)
    end
  end
  who:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
  who:SetScript('OnClick', function(_, btn) ci = ci + (btn == 'RightButton' and -1 or 1) if ci < 1 then local n = #(A.bankChars()) ci = n + (n > 1 and 1 or 0) end draw() end)
  sortB:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
  sortB:SetScript('OnClick', function(_, btn)
    si = (si - 1 + (btn == 'RightButton' and -1 or 1)) % #SORTS + 1
    db.bankSort = SORTS[si][1] draw()
  end)
  modeB:SetScript('OnClick', function() mi = mi % #MODES + 1 db.bankView = MODES[mi][1] draw() end)
  eb:SetScript('OnTextChanged', function() draw() end)
  eb:SetScript('OnEditFocusGained', function() eb.hint:Hide() eb:SetBackdropBorderColor(accent()) end)
  eb:SetScript('OnEditFocusLost', function() eb:SetBackdropBorderColor(0.45, 0.35, 0.2, 1) eb.hint:SetShown((eb:GetText() or '') == '') end)
  grid.refresh = draw
  p.items[#p.items + 1] = grid
end }

PAGES[#PAGES + 1] = { key = 'explore', name = 'Pruzkumnik', icon = 'Interface\\Icons\\INV_Misc_Map_01', build = function(p, db)
  p.section('Pruzkumnik', 'Questy, NPC, itemy a dropy z ForeverDB. Klik = detail, pravy klik = sipka / aktivovat quest.')
  local status = p.note('', 11)
  local function setStatus(t) status.fs:SetText(t or '') status.fit() p.layout() end
  -- hledani s lupou
  local eb = CreateFrame('EditBox', nil, p.c, 'BackdropTemplate')
  local topBar = CreateFrame('Frame', nil, p.c) topBar:SetSize(CW, 40)
  eb:SetParent(topBar) eb:SetPoint('LEFT', 0, 0)
  eb:SetSize(CW - 4 * 46 - 16, 30) eb:SetAutoFocus(false)   -- vpravo 4 kulate zalozky kategorii (CATS)
  inset(eb, { 0.03, 0.02, 0.01, 0.85 }, { 0.45, 0.35, 0.2, 1 })
  eb:SetFont(FONT, 12, '') eb:SetTextInsets(28, 8, 0, 0) eb:SetTextColor(1, 1, 1)
  local mag = eb:CreateTexture(nil, 'ARTWORK')
  mag:SetTexture('Interface\\Common\\UI-Searchbox-Icon') mag:SetSize(14, 14) mag:SetPoint('LEFT', 9, -1) mag:SetVertexColor(0.85, 0.75, 0.55)
  eb.hint = label(eb, 'Hledat quest, NPC nebo item...   |cff7a6a50z:tanaris = questy v oblasti|r', 11, unpack(J.dim))
  eb.hint:SetPoint('LEFT', 28, 0)
  eb:SetScript('OnEditFocusGained', function() eb:SetBackdropBorderColor(accent()) end)
  eb:SetScript('OnEditFocusLost', function() eb:SetBackdropBorderColor(0.45, 0.35, 0.2, 1) end)
  p.add(topBar, 6)
  -- filtry (aktivni zvyrazneny)
  local filters, active = {}, nil
  local slotSel, slotRow, slotBtns = nil, nil, {}
  local clsSel, clsRow, clsBtns = nil, nil, {}   -- vyber tridy pod Class questy
  local function paint(b)
    if b.setOn then b.setOn(b == active) end
  end
  local function activate(b)
    active = b for _, f in ipairs(filters) do paint(f) end
    if slotRow and not (b and b.bySlot) then slotRow:Hide() end
    if clsRow then clsRow:SetShown(b ~= nil and b.byClass == true) end
  end
  -- vysledky jako v Dungeon Journalu: prehled = dlazdice pres celou sirku; klik na dlazdici s detailem
  -- = vlevo seznam (uzke karty, vybrana zlata), vpravo detail (hlavicka + sekce, polozky ve dvou sloupcich).
  -- Uzke okno (CW < 560): detail nahradi seznam a vrati se tlacitkem Zpet.
  local panes = CreateFrame('Frame', nil, p.c) panes:SetSize(CW, 300)
  local SPLIT = CW >= 560
  local mode = 'grid'
  local view, openDetail
  local function plain(t) return (t or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '') end
  local function makePane(name)
    local P = { stack = {}, rows = {}, name = name, w = CW }
    P.f = CreateFrame('Frame', nil, panes, 'BackdropTemplate')
    inset(P.f, { 0.1, 0.07, 0.045, 0.92 }, J.edgeDim)
    P.paper = P.f:CreateTexture(nil, 'BACKGROUND', nil, 1)
    P.paper:SetPoint('TOPLEFT', 4, -4) P.paper:SetPoint('BOTTOMRIGHT', -4, 4) P.paper:Hide()
    P.back = button(P.f, '< Zpet', 64, function() P.goBack() end, 'Zpet na predchozi seznam.')
    P.back:SetHeight(20) P.back:SetPoint('TOPRIGHT', -8, -6) P.back:Hide()
    P.head = label(P.f, '', 12, unpack(J.gold)) P.head:SetPoint('TOPLEFT', 10, -10) P.head:SetPoint('RIGHT', -78, 0)
    P.head:SetWordWrap(false)
    local ln = P.f:CreateTexture(nil, 'ARTWORK') ln:SetTexture(WHITE) ln:SetHeight(1)
    ln:SetPoint('TOPLEFT', 6, -31) ln:SetPoint('TOPRIGHT', -6, -31) ln:SetVertexColor(accent(0.3))
    P.sf = CreateFrame('ScrollFrame', nil, P.f)
    P.sf:SetPoint('TOPLEFT', 8, -37) P.sf:SetPoint('BOTTOMRIGHT', -14, 8)
    P.c = CreateFrame('Frame', nil, P.sf) P.c:SetSize(100, 10)
    P.sf:SetScrollChild(P.c)
    P.bar = P.f:CreateTexture(nil, 'OVERLAY') P.bar:SetTexture(WHITE) P.bar:SetWidth(3) P.bar:SetVertexColor(accent(0.5))
    function P.upd()
      local vh, full = P.sf:GetHeight(), P.c:GetHeight()
      if not vh or full <= vh + 1 then P.bar:Hide() return end
      local hh = math.max(20, vh * vh / full)
      local off = P.sf:GetVerticalScroll() / (full - vh) * (vh - hh)
      P.bar:ClearAllPoints() P.bar:SetPoint('TOPRIGHT', P.sf, 'TOPRIGHT', 9, -off) P.bar:SetHeight(hh) P.bar:Show()
    end
    P.sf:EnableMouseWheel(true)
    P.sf:SetScript('OnMouseWheel', function(_, d)
      local max = math.max(0, P.c:GetHeight() - P.sf:GetHeight())
      P.sf:SetVerticalScroll(math.max(0, math.min(max, P.sf:GetVerticalScroll() - d * 40)))
      P.upd()
    end)
    return P
  end
  local left, right = makePane('left'), makePane('right')
  -- detail na hladkem tmave zlutem papire (dopisni papir z posty, bez natrzenych okraju; svetly text zustava citelny)
  if tex(right.paper, 'Interface\\Stationery\\StationeryTest1') then right.paper:SetTexCoord(0.04, 0.96, 0.04, 0.96) right.paper:SetVertexColor(0.42, 0.34, 0.2, 1) right.paper:Show() end
  local function setMode(m)
    mode = (m == 'split' and SPLIT) and 'split' or 'grid'
    left.f:ClearAllPoints() right.f:ClearAllPoints()
    left.f:SetPoint('TOPLEFT', panes, 'TOPLEFT') left.f:SetPoint('BOTTOMLEFT', panes, 'BOTTOMLEFT')
    if mode == 'split' then
      left.w = math.floor(CW * 0.4) right.w = CW - left.w - 6
      left.f:SetWidth(left.w)
      right.f:SetPoint('TOPLEFT', left.f, 'TOPRIGHT', 6, 0) right.f:SetPoint('BOTTOMRIGHT', panes, 'BOTTOMRIGHT')
      right.f:Show()
    else
      left.w = CW left.f:SetWidth(CW) right.f:Hide()
    end
  end
  -- tooltip hry podle odkazu (item, quest, kouzlo)
  local function setTip(link)
    local sid = type(link) == 'string' and tonumber(link:match('^spell:(%d+)'))
    if sid and GameTooltip.SetSpellByID then pcall(GameTooltip.SetSpellByID, GameTooltip, sid)
    else pcall(GameTooltip.SetHyperlink, GameTooltip, link) end
  end
  local function addTip(t)
    if type(t) == 'table' then
      for _, e in ipairs(t) do
        if e[2] then GameTooltip:AddDoubleLine(e[1], e[2], 0.65, 0.65, 0.72, 1, 1, 1)
        else GameTooltip:AddLine(e[1], e.r or 0.8, e.g or 0.8, e.b or 0.8, true) end
      end
    elseif t then GameTooltip:AddLine(t, 0.8, 0.8, 0.8, true) end
  end
  -- pruh ikon (Dalsi levely): kazda ikona ma vlastni tooltip, Shift + klik = odkaz do chatu, klik = detail
  local ICO = 30
  local function iconStrip(r, P, icons, w)
    r.ics = r.ics or {}
    local per = math.max(1, math.floor((w - 8) / (ICO + 5)))
    for i, l in ipairs(icons) do
      local b = r.ics[i]
      if not b then
        b = CreateFrame('Button', nil, r)
        b:SetSize(ICO, ICO)
        b.bg = b:CreateTexture(nil, 'BACKGROUND') b.bg:SetPoint('TOPLEFT', -1, 1) b.bg:SetPoint('BOTTOMRIGHT', 1, -1) b.bg:SetColorTexture(0, 0, 0, 0.9)
        b.t = b:CreateTexture(nil, 'ARTWORK') b.t:SetAllPoints(b) b.t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.h = b:CreateTexture(nil, 'HIGHLIGHT') b.h:SetAllPoints(b) b.h:SetColorTexture(1, 0.82, 0.3, 0.25)
        b:RegisterForClicks('LeftButtonUp')
        b:SetScript('OnClick', function(self)
          if self.l.link and ns.isLinkClick() and ns.chatLink(self.l.link) then return end
          if self.l.open then openDetail(P, self.l) end
        end)
        b:SetScript('OnEnter', function(self)
          GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
          if self.l.link then setTip(self.l.link)
          else GameTooltip:AddLine(self.l.title or '', 1, 1, 1, true) end
          if self.l.sub and self.l.sub ~= '' then GameTooltip:AddLine(self.l.sub, 0.7, 0.7, 0.7, true) end
          addTip(self.l.tip)
          if self.l.open then GameTooltip:AddLine('Klik = detail', 0.55, 0.85, 1) end
          if self.l.link then GameTooltip:AddLine('Shift + klik = odkaz do chatu', 0.55, 0.85, 1) end
          GameTooltip:Show()
        end)
        b:SetScript('OnLeave', function() GameTooltip:Hide() end)
        r.ics[i] = b
      end
      b.l = l
      b.t:SetTexture(l.icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
      b.t:SetDesaturated(l.dim and true or false) b.t:SetAlpha(l.dim and 0.5 or 1)
      b:ClearAllPoints() b:SetPoint('TOPLEFT', r, 'TOPLEFT', 6 + ((i - 1) % per) * (ICO + 5), -3 - math.floor((i - 1) / per) * (ICO + 5))
      b:Show()
    end
    for i = #icons + 1, #r.ics do r.ics[i]:Hide() end
    return math.ceil(#icons / per) * (ICO + 5) + 4
  end
  -- jedna dlazdice / karta / nadpis sekce
  local function makeRow(P)
    local r = CreateFrame('Button', nil, P.c, 'BackdropTemplate')
    r.pane = P
    r:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 }) r:SetBackdropBorderColor(0, 0, 0, 0)
    r.bg = r:CreateTexture(nil, 'BACKGROUND') r.bg:SetPoint('TOPLEFT', 1, -1) r.bg:SetPoint('BOTTOMRIGHT', -1, 1)
    r.iconBg = r:CreateTexture(nil, 'BORDER') r.iconBg:SetColorTexture(0, 0, 0, 0.9)
    r.stripe = r:CreateTexture(nil, 'ARTWORK') r.stripe:SetTexture(WHITE) r.stripe:SetWidth(3)
    r.stripe:SetPoint('TOPLEFT', 1, -1) r.stripe:SetPoint('BOTTOMLEFT', 1, 1) r.stripe:SetVertexColor(accent(1))
    r.icon = r:CreateTexture(nil, 'ARTWORK') r.icon:SetSize(26, 26) r.icon:SetPoint('LEFT', 7, 0) r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.iconBg:SetPoint('TOPLEFT', r.icon, 'TOPLEFT', -1, 1) r.iconBg:SetPoint('BOTTOMRIGHT', r.icon, 'BOTTOMRIGHT', 1, -1)
    r.title = label(r, '', 12) r.title:SetWordWrap(false)
    r.sub = label(r, '', 10, unpack(J.sub)) r.sub:SetWordWrap(false) r.sub:SetJustifyV('TOP')
    r.right = label(r, '', 11) r.right:SetJustifyH('RIGHT')
    r.right2 = label(r, '', 10, unpack(J.sub)) r.right2:SetJustifyH('RIGHT')
    r.bar = r:CreateTexture(nil, 'BACKGROUND', nil, 1) r.bar:SetTexture(WHITE)
    r.bar:SetPoint('TOPLEFT', 1, -1) r.bar:SetPoint('BOTTOMLEFT', 1, 1) r.bar:SetVertexColor(1, 0.82, 0, 0.08)
    r.hl = r:CreateTexture(nil, 'HIGHLIGHT') r.hl:SetPoint('TOPLEFT', 1, -1) r.hl:SetPoint('BOTTOMRIGHT', -1, 1)
    if tex(r.hl, TEX.titleHl, 1, 0.8, 0.4, 0.08) then r.hl:SetBlendMode('ADD') r.hl:SetAlpha(0.55) end
    r.arrow = r:CreateTexture(nil, 'ARTWORK') r.arrow:SetTexture('Interface\\ChatFrame\\ChatFrameExpandArrow')
    r.arrow:SetSize(14, 14) r.arrow:SetPoint('RIGHT', -6, 0) r.arrow:SetVertexColor(1, 0.82, 0.3) r.arrow:Hide()
    r.hline = r:CreateTexture(nil, 'ARTWORK') r.hline:SetTexture(WHITE) r.hline:SetHeight(1)
    r.hline:SetPoint('BOTTOMLEFT', 0, 2) r.hline:SetPoint('BOTTOMRIGHT', 0, 2) r.hline:SetVertexColor(accent(0.3)) r.hline:Hide()
    -- obrazek dungeonu (z DungeonJournalu) pod textem + ztmaveni, kulaty portret NPC / bosse
    r.art = r:CreateTexture(nil, 'BACKGROUND', nil, 2) r.art:SetPoint('TOPLEFT', 1, -1) r.art:SetPoint('BOTTOMRIGHT', -1, 1) r.art:Hide()
    r.artShade = r:CreateTexture(nil, 'BACKGROUND', nil, 3) r.artShade:SetAllPoints(r.art) r.artShade:Hide()
    r.artShade:SetColorTexture(0, 0, 0, 0.45)
    r.pRing = r:CreateTexture(nil, 'BORDER', nil, 2) r.pRing:Hide()
    r.portrait = r:CreateTexture(nil, 'ARTWORK', nil, 2) r.portrait:Hide()
    pcall(function()
      local function mask(t)
        local m = r:CreateMaskTexture()
        m:SetTexture('Interface\\CharacterFrame\\TempPortraitAlphaMask', 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
        m:SetAllPoints(t) t:AddMaskTexture(m)
      end
      mask(r.portrait) mask(r.pRing)
      r.round = true
    end)
    -- spojnice kroku postupu (svisla cara za ikonami)
    r.conn = r:CreateTexture(nil, 'BACKGROUND', nil, 2) r.conn:SetTexture(WHITE) r.conn:SetWidth(2)
    r.conn:SetVertexColor(accent(0.45)) r.conn:Hide()
    r:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    r:SetScript('OnClick', function(self, btn)
      -- Shift + klik = odkaz do chatu; radek s polohou jen kdyz pises do chatu (jinak se ukaze na mape)
      if btn ~= 'RightButton' and self.link and ns.isLinkClick() and (ns.chatActive() or not (self.p or self.spawns))
        and ns.chatLink(self.link) then return end
      -- Shift + klik = ukazat na mape (hvezda), bez sipky
      if IsShiftKeyDown() and self.spawns and ns.Route and ns.Route.showSpawns and not InCombatLockdown() then
        ns.Route.showSpawns(self.spawns, ns.Route.npcName(self.spawns) or plain(self.title:GetText()))
        return
      end
      if IsShiftKeyDown() and self.p and ns.Route and ns.Route.showOnMap and not InCombatLockdown() then
        ns.Route.showOnMap(self.p, plain(self.title:GetText()), plain(self.sub:GetText()))
        return
      end
      if btn ~= 'RightButton' and self.run then self.run() return end
      if btn ~= 'RightButton' and self.open then openDetail(self.pane, self.l) return end
      if (self.p or self.link) and ns.Route then
        local t = plain(self.title:GetText())
        local qid = type(self.link) == 'string' and tonumber(self.link:match('^quest:(%d+)'))
        if qid and ns.Route.focus then ns.Route.focus(qid, self.p, t) elseif self.p then ns.Route.waypoint(self.p, t) end
      end
    end)
    r:SetScript('OnEnter', function(self)
      if self.kind ~= 'item' then return end
      self.stripe:Show()
      GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
      if self.link then setTip(self.link)
      else GameTooltip:AddLine(self.title:GetText() or '', 1, 1, 1, true) GameTooltip:AddLine(self.sub:GetText() or '', 0.7, 0.7, 0.7, true) end
      -- tip: text, nebo tabulka radku { {popisek, hodnota}, {text}, ... } (prehledne pod sebou)
      addTip(self.tipText)
      local isQ = type(self.link) == 'string' and self.link:find('^quest:')
      if self.run then GameTooltip:AddLine('Klik = otevrit', 0.55, 0.85, 1)
      elseif self.open then GameTooltip:AddLine('Klik = detail' .. (isQ and ', pravy klik = aktivovat quest / sipka' or (self.p and ', pravy klik = sipka na mape' or '')), 0.55, 0.85, 1)
      elseif self.p then GameTooltip:AddLine('Klik = sipka na mape', 0.55, 0.85, 1) end
      if self.spawns then GameTooltip:AddLine('Shift + klik = vsechny spawny na mape (kruhy)', 0.55, 0.85, 1)
      elseif self.p then GameTooltip:AddLine('Shift + klik = ukazat na mape', 0.55, 0.85, 1) end
      if self.link then
        GameTooltip:AddLine((self.p or self.spawns) and 'Shift + klik pri psani do chatu = odkaz do chatu' or 'Shift + klik = odkaz do chatu', 0.55, 0.85, 1)
      end
      GameTooltip:Show()
    end)
    r:SetScript('OnLeave', function(self) if not self.keep then self.stripe:Hide() end GameTooltip:Hide() end)
    return r
  end
  -- sty: nil = karta, 'steps' = casova osa postupu, 'chain' = kompaktni seznam retezu, 'loot' = karta itemu (ramecek v barve kvality)
  -- edge: 'first' / 'last' / 'only' = kde konci spojnice kroku
  local function fill(r, l, w, h, big, sel, sty, edge, stack)
    r.kind = 'item' r.l = l r:SetSize(w, h)
    r.p, r.link, r.tipText, r.open, r.run = l.p, l.link, l.tip, l.open, l.run
    r.spawns = l.spawns
    for _, b in ipairs(r.ics or {}) do b:Hide() end
    r.icon:SetDesaturated(l.dim and true or false)
    local hero = l.hero
    local cur = sty == 'chain' and l.cur
    r.bg:Show()
    if hero then r.bg:SetColorTexture(unpack(J.hero)) r:SetBackdropBorderColor(unpack(J.edge))
    elseif sel or cur then r.bg:SetColorTexture(0.34, 0.22, 0.1, 0.95) r:SetBackdropBorderColor(unpack(cur and J.edge or J.gold))
    elseif sty == 'steps' then r.bg:Hide() r:SetBackdropBorderColor(0, 0, 0, 0)
    elseif sty == 'chain' then r.bg:SetColorTexture(0.07, 0.05, 0.03, 0.75) r:SetBackdropBorderColor(0, 0, 0, 0)
    else r.bg:SetColorTexture(unpack(J.card)) r:SetBackdropBorderColor(unpack(J.edgeDim)) end
    r.keep = hero or sel or cur
    r.stripe:SetShown(r.keep and true or false)
    local isz = hero and 42 or (big and 34 or (sty == 'steps' and 30 or (sty == 'chain' and 18 or (sty == 'loot' and 32 or 26))))
    r.icon:SetSize(isz, isz) r.icon:ClearAllPoints() r.icon:SetPoint(big and not hero and 'TOPLEFT' or 'LEFT', 8, big and not hero and -9 or 0)
    r.icon:SetTexture(l.icon or 'Interface\\Icons\\INV_Misc_QuestionMark') r.icon:Show() r.iconBg:Show()
    if sty == 'loot' then
      -- ramecek ikony v barve kvality itemu (z barvy nazvu)
      local hx = (l.title or ''):match('|c%x%x(%x%x%x%x%x%x)')
      local cr, cg, cb = 0.4, 0.4, 0.4
      if hx then cr, cg, cb = tonumber(hx:sub(1, 2), 16) / 255, tonumber(hx:sub(3, 4), 16) / 255, tonumber(hx:sub(5, 6), 16) / 255 end
      r.iconBg:SetColorTexture(cr, cg, cb, 0.95)
    else
      r.iconBg:SetColorTexture(hero and J.edge[1] or 0, hero and J.edge[2] or 0, hero and J.edge[3] or 0, 0.9)
    end
    r.iconBg:ClearAllPoints()
    local bw = sty == 'loot' and 2 or 1
    r.iconBg:SetPoint('TOPLEFT', r.icon, 'TOPLEFT', -bw, bw) r.iconBg:SetPoint('BOTTOMRIGHT', r.icon, 'BOTTOMRIGHT', bw, -bw)
    r.conn:ClearAllPoints()
    if sty == 'steps' and edge ~= 'only' then
      local x = 8 + isz / 2 - 1
      r.conn:SetPoint('TOPLEFT', r, 'TOPLEFT', x, edge == 'first' and -(h / 2) or 2)
      r.conn:SetPoint('BOTTOMLEFT', r, 'BOTTOMLEFT', x, edge == 'last' and (h / 2) or -4)
      r.conn:Show()
    else r.conn:Hide() end
    local tx = isz + 16
    local compact = sty == 'chain'
    r.title:SetFont(FONT, hero and 16 or (big and 13 or 12), '') r.title:SetWordWrap(false)
    r.title:ClearAllPoints() r.title:SetPoint('TOPLEFT', tx, hero and -10 or (compact and -4 or -6))
    r.title:SetText(l.title)
    if hero then r.title:SetTextColor(unpack(J.gold)) else r.title:SetTextColor(unpack(J.text)) end
    r.sub:ClearAllPoints() r.sub:SetPoint('TOPLEFT', r.title, 'BOTTOMLEFT', 0, compact and -2 or -3)
    r.sub:SetText(l.sub or '')
    local lines = ((big or sty == 'steps') and not hero) and 2 or 1
    r.sub:SetWordWrap(lines > 1) if r.sub.SetMaxLines then r.sub:SetMaxLines(lines) end
    r.right:SetText(l.right or '') r.right2:SetText(l.right2 or '')
    local ro = (l.open or l.run) and -24 or -8
    r.right:ClearAllPoints() r.right2:ClearAllPoints()
    r.right:SetPoint('TOPRIGHT', ro, hero and -10 or (compact and -4 or -6)) r.right2:SetPoint('BOTTOMRIGHT', ro, hero and 9 or (compact and 4 or 6))
    local rw = math.max(r.right:GetStringWidth(), r.right2:GetStringWidth())
    local tw = math.max(40, w - tx - rw - 12 - ((l.open or l.run) and 16 or 0))
    if stack then
      -- uzky seznam: nazev a popis pres celou sirku, XP / vylepseni na treti radce (nic se neprekryva)
      r.right:ClearAllPoints() r.right:SetPoint('BOTTOMLEFT', tx, 6) r.right:SetJustifyH('LEFT')
      tw = math.max(40, w - tx - 8 - ((l.open or l.run) and 16 or 0))
      r.right:SetWidth(math.max(40, tw - r.right2:GetStringWidth() - 6)) r.right:SetWordWrap(false)
    else r.right:SetJustifyH('RIGHT') r.right:SetWidth(0) end
    r.title:SetWidth(tw) r.sub:SetWidth(tw)
    if lines > 1 then r.sub:SetHeight(26) else r.sub:SetHeight(12) end
    if l.bar then r.bar:SetWidth(math.max(2, (w - 2) * math.min(1, l.bar))) r.bar:Show() else r.bar:Hide() end
    r.arrow:SetShown(l.open ~= nil or l.run ~= nil)
    r.hline:Hide()
    -- obrazek dungeonu jako pozadi karty (vyrez na sirku karty; obrazky DJ jsou cca 2:1)
    local art = type(l.art) == 'table' and l.art
    if art and r.art:SetTexture(art.file) ~= false then
      local tc = art.tc or { 0, 1, 0, 1 }
      local fw = (tc[2] - tc[1]) * 2
      local fh = (tc[4] - tc[3])
      local want = fw * h / math.max(1, w)
      local cut = math.max(0, (fh - want) / 2)
      r.art:SetTexCoord(tc[1], tc[2], tc[3] + cut * 0.7, tc[4] - cut * 1.3)
      r.art:Show() r.artShade:Show() r.bg:Hide()
      if not hero then
        -- karta dungeonu jako v DJ: jen obrazek, zlaty nazev, popis dole
        r.icon:Hide() r.iconBg:Hide()
        r.title:SetFont(FONT, 15, '') r.title:SetTextColor(unpack(J.gold))
        r.title:ClearAllPoints() r.title:SetPoint('TOPLEFT', 10, -8)
        r.sub:ClearAllPoints() r.sub:SetPoint('BOTTOMLEFT', 10, 8)
        local aw = math.max(40, w - 20 - rw - ((l.open or l.run) and 16 or 0))
        r.title:SetWidth(aw) r.sub:SetWidth(w - 20 - r.right2:GetStringWidth() - 30)
      end
    else r.art:Hide() r.artShade:Hide() end
    -- portret (displayID): nejdriv obrazek z DJ, jinak klient vykresli model; kulaty se zlatym ramem
    r.portrait:Hide() r.pRing:Hide()
    local did = tonumber(l.portrait)
    if did then
      local F = _G.ForeverDungeonJournal_NS
      local ok = false
      if F and F.SetBakedPortrait then local okp, res = pcall(F.SetBakedPortrait, r.portrait, did) ok = okp and res and true or false end
      if not ok and SetPortraitTextureFromCreatureDisplayID then ok = pcall(SetPortraitTextureFromCreatureDisplayID, r.portrait, did) end
      if ok then
        r.portrait:SetTexCoord(0, 1, 0, 1)
        r.portrait:ClearAllPoints() r.portrait:SetPoint('TOPLEFT', r.icon, -2, 2) r.portrait:SetPoint('BOTTOMRIGHT', r.icon, 2, -2)
        r.pRing:ClearAllPoints() r.pRing:SetPoint('TOPLEFT', r.portrait, -2, 2) r.pRing:SetPoint('BOTTOMRIGHT', r.portrait, 2, -2)
        r.pRing:SetColorTexture(J.edge[1], J.edge[2], J.edge[3], 1)
        r.portrait:Show() r.icon:Hide()
        if r.round then r.pRing:Show() r.iconBg:Hide() end
      end
    end
  end
  local function plainRow(r, w, h)
    for _, b in ipairs(r.ics or {}) do b:Hide() end
    r:SetSize(w, h) r.l = nil r.conn:Hide() r.art:Hide() r.artShade:Hide() r.portrait:Hide() r.pRing:Hide()
    r.p, r.link, r.tipText, r.open, r.run, r.keep = nil, nil, nil, nil, nil, nil
    r.icon:Hide() r.iconBg:Hide() r.sub:SetText('') r.right:SetText('') r.right2:SetText('') r.bar:Hide() r.bg:Hide()
    r.stripe:Hide() r.arrow:Hide() r.hline:Hide()
    r:SetBackdropBorderColor(0, 0, 0, 0)
  end
  local function makeShow(P)
    function P.show(list, what, keep)
      P.list, P.what = list, what
      local cw = P.w - 24
      local grid = P == left and mode == 'grid'
      local cols = grid and math.max(1, math.floor((cw + 6) / 330)) or 1
      local big = grid and cols > 1
      local hasArt = false
      for _, l in ipairs(list or {}) do if l.art and not l.hero then hasArt = true break end end
      local th = big and (hasArt and 92 or 58) or 40
      local y, col, n, selY = 0, 0, 0, nil
      local sty, curCols, gap = nil, cols, 6
      local function newline() if col > 0 then y = y - th - gap col = 0 end end
      local shown = 0
      for i, l in ipairs(list or {}) do
        if i > (list.cap or 200) then break end
        local r = P.rows[i] or makeRow(P)
        P.rows[i] = r
        shown = i
        r:ClearAllPoints()
        if l.head then
          newline() if y < 0 then y = y - 4 end
          sty = (not grid) and l.style or nil
          plainRow(r, cw, 26) r.kind = 'head'
          r.title:SetFont(FONT, 13, '') r.title:SetWordWrap(false) r.title:SetWidth(cw - 4)
          r.title:ClearAllPoints() r.title:SetPoint('BOTTOMLEFT', 2, 7)
          r.title:SetText(l.head) r.title:SetTextColor(accent())
          r.hline:Show()
          -- nadpis s poctem vpravo a rozbalenim (Dalsi levely)
          if l.right and l.right ~= '' then
            r.right:ClearAllPoints() r.right:SetPoint('BOTTOMRIGHT', l.run and -24 or -4, 7) r.right:SetJustifyH('RIGHT') r.right:SetWidth(0)
            r.right:SetText(l.right)
            r.title:SetWidth(math.max(40, cw - r.right:GetStringWidth() - 40))
          end
          if l.run then
            r.run = l.run
            r.title:SetText(l.head .. (l.expanded and '  |cffa8977a-|r' or '  |cffa8977a+|r'))
          end
          r:SetPoint('TOPLEFT', P.c, 'TOPLEFT', 0, y) y = y - 30
        elseif l.icons then
          newline()
          plainRow(r, cw, 34) r.kind = 'icons'
          for _, e in ipairs(l.icons) do if P == left and e == P.sel then selY = y end end
          r.title:SetText('')
          local hh = iconStrip(r, P, l.icons, cw)
          r:SetHeight(hh)
          r:SetPoint('TOPLEFT', P.c, 'TOPLEFT', 0, y) y = y - hh - 2
        elseif not l.title then
          newline()
          plainRow(r, cw, 24) r.kind = 'msg'
          r.title:SetFont(FONT, 12, '') r.title:SetWordWrap(true) r.title:SetWidth(cw - 16)
          r.title:ClearAllPoints() r.title:SetPoint('TOPLEFT', 8, -6) r.title:SetText(l.text or '') r.title:SetTextColor(unpack(J.text))
          local hh = math.max(24, math.ceil(r.title:GetStringHeight() or 12) + 12)
          r:SetHeight(hh)
          r:SetPoint('TOPLEFT', P.c, 'TOPLEFT', 0, y) y = y - hh - 4
        elseif l.hero then
          newline()
          local hh = l.art and 110 or 62
          fill(r, l, cw, hh, false, false)
          r:SetPoint('TOPLEFT', P.c, 'TOPLEFT', 0, y) y = y - hh - 6
        else
          n = n + 1
          -- sloupce a vyska podle sekce: loot ve dvou sloupcich, postup a retez pres celou sirku
          local c2 = grid and cols or ((sty == 'loot' and cw >= 420) and 2 or 1)
          if c2 ~= curCols then newline() curCols = c2 end
          local stack = not grid and not sty and cw < 430
          if not grid then th = (sty == 'steps' and 46) or (sty == 'chain' and 32) or (sty == 'loot' and 44) or (stack and 54) or 40 end
          gap = (sty == 'steps' and 0) or (sty == 'chain' and 2) or 6
          local tw = math.floor((cw - (c2 - 1) * 6) / c2)
          local edge
          if sty == 'steps' then
            local pv, nx = list[i - 1], list[i + 1]
            local f1 = not pv or pv.head or pv.hero or not pv.title
            local l1 = not nx or nx.head or nx.hero or not nx.title
            edge = (f1 and l1) and 'only' or (f1 and 'first') or (l1 and 'last') or nil
          end
          local sel = P == left and mode == 'split' and l == P.sel
          fill(r, l, tw, th, big, sel, sty, edge, stack)
          if sel then selY = y end
          r:SetPoint('TOPLEFT', P.c, 'TOPLEFT', col * (tw + 6), y)
          col = col + 1
          if col >= c2 then newline() end
        end
        r:Show()
      end
      newline()
      for i = shown + 1, #P.rows do P.rows[i]:Hide() end
      P.c:SetSize(cw, -y + 6)
      -- titulek: drobecky (vpravo) / nazev seznamu a pocet (vlevo)
      local path = {}
      for _, st in ipairs(P.stack) do if st.what and st.what ~= '' then path[#path + 1] = '|cffa8977a' .. plain(st.what) .. '|r' end end
      path[#path + 1] = plain(what)
      local detail = list and list[1] and list[1].hero
      P.head:SetText(table.concat(path, ' |cff7a6440>|r ') .. ((not detail and n > 0) and ('   |cffa8977a%d|r'):format(n) or ''))
      P.back:SetShown(#P.stack > 0 or (P == right and mode == 'split'))
      local max = math.max(0, P.c:GetHeight() - (P.sf:GetHeight() or 0))
      -- keep: prekresleni stejneho seznamu (vybrany radek na ocich, jinak zustat, kde jsem byl)
      local cur = keep == 'scroll' and P.sf:GetVerticalScroll() or 0
      P.sf:SetVerticalScroll((keep and selY) and math.min(max, math.max(0, -selY - 40)) or math.min(max, cur))
      P.upd()
    end
    function P.goBack()
      local prev = table.remove(P.stack)
      if prev then P.show(prev.list, prev.what) return end
      if P == right then left.sel = nil setMode('grid') left.show(left.list, left.what, true) end
    end
  end
  makeShow(left) makeShow(right)
  O._explore = { left = left, right = right }   -- pro testy bez hry (tools)
  openDetail = function(P, l)
    if not (l and l.open) then return end
    local list, what = l.open()
    if not list then return end
    if P == left and SPLIT then
      left.sel = l right.stack = {}
      setMode('split')
      right.show(list, what or '')
      left.show(left.list, left.what, true)
    else
      P.stack[#P.stack + 1] = { list = P.list, what = P.what }
      P.show(list, what or '')
    end
  end
  O._explore.open = function(P, l) return openDetail(P, l) end
  -- seznam do leveho panelu (filtry, hledani, kategorie)
  view = function(list, what)
    left.stack, left.sel = {}, nil
    setMode('grid')
    left.show(list, what or '')
    p.layout()
  end
  setMode('grid')
  local function ready()
    local R = ns.Route
    if R and R.DB() then return true end
    if not (R and R.available()) then
      setStatus('|cffff8855Tahle funkce potrebuje addon ForeverDB - nainstaluj ho vedle ClaudeMasteru.|r') return false
    end
    ns.say('Nacitam ForeverDB (chvili to muze seknout)...')
    local ok, why = R.load()
    if not ok then setStatus('|cffff8855ForeverDB se nepodarilo nacist: ' .. tostring(why) .. '|r') return false end
    setStatus('')
    return true
  end
  -- z jinych oken (trasa questu): ukaz seznam / detail
  O.exploreShow = function(list, what)
    if not list or not ready() then return end
    activate(nil)
    -- detail (napr. quest z okna trasy): vpravo vedle aktualniho seznamu
    if SPLIT and list[1] and list[1].hero and left.list then
      left.sel = nil right.stack = {} setMode('split')
      right.show(list, what or '') left.show(left.list, left.what, true)
    else view(list, what or '') end
  end
  local pend
  eb:SetScript('OnTextChanged', function(self)
    eb.hint:SetShown(self:GetText() == '')
    if pend or not C_Timer then return end
    pend = true
    C_Timer.After(0.4, function()
      pend = false
      local t = eb:GetText()
      if #t >= 3 and ready() then activate(nil) view(ns.Explore.search(t), 'Hledani: ' .. t) end
    end)
  end)
  eb:SetScript('OnEscapePressed', eb.ClearFocus)
  eb:SetScript('OnEnterPressed', eb.ClearFocus)
  -- filtr podle slotu (jen pro Dropy pro tebe a Seznam prani): slotSel, slotRow vyse
  local function filter(text, w, what, fn, desc, bySlot)
    local b
    b = button(p.c, text, w, function()
      if not ready() then return end
      activate(b)
      if slotRow then slotRow:SetShown(bySlot == true) end
      local wh = (bySlot and slotSel) and (what .. ' - ' .. slotSel) or what
      view(fn(function(list) if active == b and left.what == wh then left.show(list, wh, bySlot == nil and 'scroll' or true) end end, bySlot and slotSel or nil), wh)
    end, desc)
    b.bySlot = bySlot
    filters[#filters + 1] = b
    return b
  end
  -- filtry rozdelene do kategorii: Questy / Vybava / Svet (kategorie = nabidka s popisem, pod ni tlacitka)
  local function F(b, desc) b.desc = desc return b end
  local fLevel = F(filter('Kde levelit', 110, 'Kde levelit', function() return ns.Explore.leveling() end,
      'Oblasti s nejvic questy pro tvuj level a kolik XP daji.'), 'Oblasti s nejvic questy pro tvuj level a kolik XP daji.')
  local fActive = F(filter('Moje questy', 100, 'Moje questy', function() return ns.Explore.active() end,
      'Questy v logu: hotove k odevzdani nahore, pak rozpracovane podle vzdalenosti. Klik = detail (cile, retez, co odemkne).'),
    'Questy v logu: hotove k odevzdani nahore, pak podle vzdalenosti.')
  local fNear = F(filter('Blizko', 80, 'Blizko', function() return ns.Explore.nearby() end, 'Questy k vzeti a rare moby pobliz.'),
    'Questy k vzeti a rare moby pobliz.')
  local fRoute = F(button(p.c, 'Trasa questu', 110, function() if ns.Route then ns.Route.toggle() end end, 'Okno s trasou questu (/cm trasa).'),
    'Okno s planem trasy questu (/cm trasa).')
  local fWish = F(filter('Seznam prani', 110, 'Seznam prani', function(cb, sl) return ns.Explore.wishlist(cb, sl) end,
      'Nejlepsi dosazitelny item na kazdy slot pro tvuj level az +6 (odmeny z questu, dropy, obchodnici) podle vah gearu. Pocita se par vterin. Vyber slot = vsechny moznosti pro nej.', true),
    'Nejlepsi dosazitelny item na kazdy slot (quest, drop, boss, vendor, craft) a kde ho ziskat.')
  local fCmp = F(filter('Porovnat', 85, 'Porovnat', function() return ns.GearPlan.compareView() end,
      'Prozkoumej jineho hrace (zamer ho, do ~28 yd) a porovnej jeho vybavu s tvou: o kolik by ti kazdy jeho item pomohl a kde ho ziskat (quest, drop, boss, aukce...). /cm porovnej'),
    'Vybava jineho hrace proti tve: co by ti pomohlo a odkud to je (i aukce).')
  local fSets = F(filter('Sety', 60, 'Sety', function(cb) return ns.GearPlan.sets(cb) end,
      'Sety, ktere muzes nosit: kolik kusu mas, bonusy, odkud chybejici kusy a nejlepsi kombinace (napr. 4 + 2 kusy dvou setu) podle vah gearu.'),
    'Sety pro tebe, bonusy, odkud kusy a nejlepsi kombinace setu.')
  local fDrops = F(filter('Dropy pro tebe', 120, 'Dropy pro tebe', function(cb, sl) return ns.Explore.drops(cb, sl) end,
      'Zelene a lepsi itemy z mobu tveho levelu, ktere jsou pro tebe vylepsenim (podle vah gearu). Kdyz jde na stejny slot vyrobit neco lepsiho, radek ukaze "(craft lepsi)". Pocita se par vterin. Pod tlacitky muzes vybrat slot.', true),
    'Vylepseni, ktera padaji z mobu tveho levelu.')
  local fCraft = F(filter('Craft / AH', 95, 'Craft / AH', function(cb, sl) return ns.Explore.crafts(cb, sl) end,
      'Vylepseni, ktera jde vyrobit (kovar, kozeluh, krejci, inzenyr) - sama, nebo nechat vyrobit / koupit na aukci. '
      .. 'U kazdeho: profese a potrebny skill, odkud je recept, cena z aukce (kdyz ji addon zna). Vyber slot = vsechny moznosti.', true),
    'Vylepseni z profesi: vyrobit sam, nechat vyrobit nebo koupit na aukci.')
  local fDung = F(filter('Dungeony', 90, 'Dungeony', function() return ns.Explore.dungeons() end,
      'Prehled dungeonu z addonu DungeonJournal: pro tvuj level nahore, vchod, popis, questy (v logu / k vzeti / hotove) a bossove s lootem serazenym podle vylepseni pro tebe.'),
    'Dungeony pro tvuj level: vchod, questy a loot bossu podle prinosu pro tebe.')
  local fRaid = F(filter('Raidy', 70, 'Raidy', function() return ns.Explore.dungeons(true) end,
      'Raidy z addonu DungeonJournal (Onyxia, Hyjal, Barrow Deeps...): vchod, questy a bossove s lootem serazenym podle vylepseni pro tebe.'),
    'Raidy: vchod, questy a loot bossu podle prinosu pro tebe.')
  local fGath = F(filter('Suroviny', 90, 'Suroviny', function() return ns.Explore.gather() end,
      'Byliny a rudy pobliz podle tveho skillu (Herbalism / Mining) a kde farmit materialy, ktere chybi do planu profese.'),
    'Byliny a rudy pobliz a kde farmit materialy do profese.')
  local fRaidPlan = F(filter('Kdo co z raidu', 120, 'Kdo co z raidu', function(cb) return ns.Raid.overview(cb) end,
      'Kazdy raid boss (DungeonJournal): ktery drop nebo T1 token je vylepseni pro kterou tvou postavu na uctu (alti od lvl 55) a kdo ho uz tento tyden zabil. Klik = loot bosse.'),
    'Loot raid bossu pro vsechny tve postavy a tydenni lockouty.')
  local fPrep = F(filter('Priprava', 85, 'Priprava na raid', function(cb) return ns.Raid.prep(cb) end,
      'Flask, elixiry, jidlo, olej, lektvary many a runy, ktere tvemu specu nejvic pomuzou (podle vah gearu), kolik mas (i v bance a u altu), co chybi a kde to vzit.'),
    'Lektvary, elixiry a jidlo na raid: co mas, co chybi a kde to vzit.')
  local fRep = F(filter('Reputace', 85, 'Reputace', function(cb) return ns.Rep.list(cb) end,
      'Frakce: tvuj stupen, ktere odmeny jsou vylepseni pro tve postavy nebo recept pro tvou profesi, a jak rep ziskat (questy, ktere muzes vzit, a mobove).'),
    'Frakce, jejich odmeny pro tve postavy a jak ziskat rep.')
  local fHol = F(filter('Svatky', 70, 'Svatky a eventy', function() return ns.Calendar.view() end,
      'Svatky a eventy (Darkmoon Faire, Call to Arms, Hallow\'s End...) z kalendare hry: co prave probiha a co bude v pristich 120 dnech.'),
    'Co prave probiha a jake svatky a eventy budou.')
  local fLootLog = F(filter('Zaznam lootu', 105, 'Zaznam lootu', function() return ns.Raid.lootView() end,
      'Co z bossu opravdu padlo (addon si to zapisuje) a co z toho DungeonJournal nema.'),
    'Co z bossu opravdu padlo a co chybi v DungeonJournalu.')
  local fMount = F(filter('Epicky mount', 110, 'Dreadsteed', function() return (ns.Mount.view()) end,
      'Warlock: questy na Dreadsteeda - co mas hotove, co je v logu, co muzes vzit dal a jake materialy jeste chybi. /cm dreadsteed'),
    'Warlock: kde jsi v retezu na Dreadsteeda a co delat dal.')
  local fClass = F(filter('Class questy', 105, 'Class questy', function(cb) return (ns.ClassQ.view(clsSel, cb)) end,
      'Questy jen pro tvou tridu spojene do retezu: co mas hotove, co muzes vzit ted a co na nich ziskas (kouzla, mounty, vybaveni). Pod tlacitky vyberes i jinou tridu. /cm class'),
    'Questy tvoji (i jine) tridy po retezech: co muzes delat a co ziskas.')
  fClass.byClass = true
  local fNext = F(filter('Dalsi levely', 105, 'Dalsi levely', function(cb) return (ns.LevelUp.view(clsSel, cb)) end,
      'Co se odemkne na dalsich levelech: kouzla a jejich ranky od trenera a class questy. Najed na kouzlo = tooltip, klik na level = rozepsat / sbalit. Pod tlacitky vyberes i jinou tridu. /cm levely'),
    'Kouzla a class questy, ktere se odemknou na dalsich levelech.')
  fNext.byClass = true
  local fChain = F(filter('Retezy', 75, 'Retezy', function(cb) return (ns.ClassQ.chainView(cb)) end,
      'Questove retezy (3 a vic kroku) pro tvuj level, ktere davaji vybaveni: nahore ty s nejvetsim vylepsenim pro tebe. Klik = odmeny a vsechny kroky.'),
    'Dlouhe questove retezy s vybavenim, serazene podle vylepseni pro tebe.')
  local fGold = F(filter('Kde vydelat', 110, 'Kde vydelat', function() return (ns.Gold.view()) end,
      'Kde vydelat goldy na tvem levelu: mobove (penize + loot za zabiti), questy podle penez, dungeony za hodinu, suroviny na aukci a co prodat z batohu. /cm goldy'),
    'Mobove, questy, dungeony a suroviny, ktere vynesou nejvic goldu.')
  local CATS = {
    { key = 'quest', name = 'Questy', desc = 'Moje questy, class questy, dalsi levely, retezy, kde levelit, kde vydelat, questy pobliz, trasa a epicky mount.', icon = 'Interface\\GossipFrame\\AvailableQuestIcon', list = { fActive, fClass, fNext, fChain, fLevel, fGold, fNear, fRoute, fMount } },
    { key = 'gear', name = 'Vybava', desc = 'Seznam prani, porovnani, sety, dropy a craft.', icon = 'Interface\\Icons\\INV_Chest_Chain_05', list = { fWish, fCmp, fSets, fDrops, fCraft } },
    { key = 'world', name = 'Svet', desc = 'Dungeony, raidy, suroviny, reputace a svatky.', icon = 'Interface\\Icons\\INV_Misc_Map_01', list = { fDung, fRaid, fGath, fRep, fHol } },
    { key = 'raid', name = 'Raid', desc = 'Loot pro vsechny postavy, priprava na raid a zaznam lootu.', icon = 'Interface\\Icons\\INV_Misc_Head_Dragon_01', list = { fRaidPlan, fPrep, fLootLog } },
  }
  local catBtns = {}
  local function selectCat(cat, menu)
    db.exploreCat = cat.key
    for _, c in ipairs(CATS) do
      c.row:SetShown(c == cat)
      local on = c == cat
      c.btn.setOn(on)
    end
    if slotRow and not (active and active.bySlot and cat.row:IsShown()) then slotRow:Hide() end
    if clsRow and not (active and active.byClass and cat.row:IsShown()) then clsRow:Hide() end
    if menu then
      activate(nil)
      local list = {}
      for _, b in ipairs(cat.list) do
        list[#list + 1] = { icon = cat.icon, title = b.text and b.text:GetText() or '?', sub = b.desc or '',
          run = function() b:Click() end }
      end
      view(list, cat.name)
    else
      p.layout()
    end
  end
  for _, cat in ipairs(CATS) do
    local cb
    -- kulata ikona jako zalozky v Dungeon Journalu (ramecek z tlacitek u minimapy)
    cb = CreateFrame('Button', nil, topBar)
    cb:SetSize(40, 40) cb:SetPoint('RIGHT', -(#CATS - #catBtns - 1) * 46, 0)
    cb.bg = cb:CreateTexture(nil, 'BACKGROUND') cb.bg:SetTexture('Interface\\Minimap\\UI-Minimap-Background')
    cb.bg:SetSize(28, 28) cb.bg:SetPoint('CENTER')
    cb.icon = cb:CreateTexture(nil, 'ARTWORK') cb.icon:SetSize(26, 26) cb.icon:SetPoint('CENTER')
    cb.icon:SetTexture(cat.icon)
    if not (cb.icon.SetMask and pcall(cb.icon.SetMask, cb.icon, 'Interface\\CharacterFrame\\TempPortraitAlphaMask')) then
      cb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    cb.ring = cb:CreateTexture(nil, 'OVERLAY') cb.ring:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
    cb.ring:SetSize(68, 68) cb.ring:SetPoint('TOPLEFT', -1, 1)
    cb.glow = cb:CreateTexture(nil, 'OVERLAY', nil, 1)
    if tex(cb.glow, 'Interface\\Buttons\\UI-ActionButton-Border', 1, 0.8, 0.2, 0.3) then cb.glow:SetBlendMode('ADD') end
    cb.glow:SetSize(62, 62) cb.glow:SetPoint('CENTER') cb.glow:SetVertexColor(1, 0.85, 0.3) cb.glow:Hide()
    cb:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')
    function cb.setOn(on) cb.glow:SetShown(on) cb.icon:SetVertexColor(on and 1 or 0.75, on and 1 or 0.75, on and 1 or 0.75) end
    cb:SetScript('OnClick', function() selectCat(cat, true) end)
    tip(cb, cat.name, cat.desc)
    cat.btn = cb
    catBtns[#catBtns + 1] = cb
  end
  for _, cat in ipairs(CATS) do cat.row = p.row(unpack(cat.list)) cat.row:Hide() end
  -- radek slotu: klik = jen tenhle slot (vsechny moznosti), znovu klik / Vse = zpet
  do
    local list = { 'Vse' }
    for _, sn in ipairs(ns.Explore and ns.Explore.SLOTS or {}) do list[#list + 1] = sn end
    local function paintSlots()
      for _, sb in ipairs(slotBtns) do
        local on = (sb.slot == slotSel) or (sb.slot == 'Vse' and slotSel == nil)
        sb.setOn(on)
      end
    end
    for _, sn in ipairs(list) do
      local sb
      sb = button(p.c, sn, math.max(44, #sn * 7 + 14), function()
        if sn == 'Vse' or slotSel == sn then slotSel = nil else slotSel = sn end
        paintSlots()
        if active and active.bySlot then active:Click() end
      end, sn == 'Vse' and 'Vsechny sloty.' or ('Jen ' .. sn .. ': vsechny moznosti pro tenhle slot (sirsi rozpeti levelu), serazene podle vylepseni. Znovu klik = vse.'))
      sb:SetHeight(20) sb.text:SetFont(FONT, 10, '')
      sb.slot = sn
      slotBtns[#slotBtns + 1] = sb
    end
    slotRow = p.row(unpack(slotBtns))
    paintSlots()
    slotRow:Hide()
  end
  -- radek trid pod Class questy: klik = questy teto tridy
  if ns.ClassQ then
    local function mine() local _, c = ns.pc(UnitClass, 'player') return ns.safe(c) end
    local function paintCls() for _, cb in ipairs(clsBtns) do cb.setOn(cb.cls == (clsSel or mine())) end end
    local function pick(cls, f)
      clsSel = cls ~= mine() and cls or nil
      paintCls()
      f = f or (active and active.byClass and active) or fClass
      f:Click()
    end
    for _, c in ipairs(ns.ClassQ.CLASSES) do
      local nm = ns.ClassQ.NAME[c]
      local cb = button(p.c, nm, #nm * 7 + 14, function() pick(c) end, 'Trida: ' .. nm .. '.')
      cb:SetHeight(20) cb.text:SetFont(FONT, 10, '')
      cb.cls = c
      clsBtns[#clsBtns + 1] = cb
    end
    clsRow = p.row(unpack(clsBtns))
    paintCls()
    clsRow:Hide()
    O.classQuests = function(cls)
      for _, c in ipairs(CATS) do if c.key == 'quest' then selectCat(c, false) end end
      pick(cls or mine(), fClass)
    end
    O.levelUp = function(cls)
      for _, c in ipairs(CATS) do if c.key == 'quest' then selectCat(c, false) end end
      pick(cls or mine(), fNext)
    end
  end
  do local c0 = CATS[1] for _, c in ipairs(CATS) do if c.key == db.exploreCat then c0 = c end end selectCat(c0, false) end
  p.add(panes, 8)
  -- panely vyplni zbytek vysky stranky (pod nimi uz jen jeden checkbox)
  local baseLayout, paneIt = p.layout, nil
  p.layout = function()
    baseLayout()
    if not paneIt then for _, it in ipairs(p.flow) do if it.w == panes then paneIt = it end end end
    local vh = p.sf:GetHeight() or 0
    if paneIt and paneIt.y and vh > 100 then
      local h = math.max(240, math.floor(vh + paneIt.y - 50))
      if math.abs((panes:GetHeight() or 0) - h) > 1 then panes:SetHeight(h) baseLayout() left.upd() right.upd() end
    end
  end
  p.sf:HookScript('OnSizeChanged', function() p.layout() end)
  p.add(checkbox(p.c, 'Data ForeverDB v tooltipech', 'Dropy mobu, penize, questove itemy a itemy zacinajici quest z ForeverDB. Addon si z databaze jednou udela malou cache (po prihlaseni, jen pri nove verzi ForeverDB) - cela databaze se pak drzi v pameti jen pri pouziti Pruzkumnika / trasy.',
    function() return db.fdbAuto ~= false end, function(v) db.fdbAuto = v end), 14)
  if not (ns.Route and ns.Route.available()) then
    setStatus('|cffff8855Pruzkumnik potrebuje addon ForeverDB (data o questech, NPC a dropech). Zbytek addonu funguje i bez nej.|r')
  else
    left.head:SetText('|cffa8977aZvol kategorii (kulate ikony), filtr nebo zacni psat.|r')
  end
end }

PAGES[#PAGES + 1] = { key = 'memory', name = 'Pamet a uceni', icon = 'Interface\\Icons\\INV_Misc_Note_05', build = function(p, db)
  p.section('Uceni z hrani', 'Addon si pamatuje, jak hrajes, a podle toho upravuje rady (nerusive, v shrnuti po boji).')
  p.add(checkbox(p.c, 'Ucit se z meho hrani', 'Napr. kdyz strhnes aggro, priste doporuci AoE pozdeji.',
    function() return db.learn end, function(v) db.learn = v end))
  p.row(button(p.c, 'Co se naucil', 130, function() if ns.Mem then ns.Mem.report() end end, 'Vypise do chatu (/cm learn).'),
    button(p.c, 'Posledni shrnuti', 140, function()
      if db.lastFight then ns.UI.showSummary(db.lastFight) else ns.say('zatim zadny boj') end
    end, 'Znovu ukaze shrnuti posledniho boje.'))
  p.section('Smazat data', 'Nevratne - addon se pak uci znovu od zacatku.')
  p.row(button(p.c, 'Zapomenout uceni', 140, function() db.learnData = {} ns.say('uceni smazano') end),
    button(p.c, 'Smazat pamet mobu', 150, function() db.mobs, db.memGlobal = {}, nil ns.say('pamet mobu smazana') end),
    button(p.c, 'Smazat imunity', 120, function() db.immune = {} ns.say('naucene imunity smazany') end))
  p.section('Ladeni')
  p.add(checkbox(p.c, 'Ladici vypisy (debug)', 'Do chatu pise podrobnosti o rozhodovani. Jen pro hledani chyb.',
    function() return db.debug end, function(v) db.debug = v end))
  p.row(button(p.c, 'Ulozit vypis (dump)', 150, function() ns.fullDump() end, 'Ulozi vse potrebne k doladeni do SavedVariables (/cm dump).'),
    button(p.c, 'Znovu nacist kouzla', 150, function()
      if ns.inCombat() then ns.say('az po boji') else ns.scanSpells() ns.say('nacteno') end
    end, '/cm rescan'))
end }

------------------------------------------------------------------------------------------
-- Okno
------------------------------------------------------------------------------------------
local function build()
  if O.frame then return O.frame end
  local db = ns.db
  local T = th()
  local f = CreateFrame('Frame', 'ClaudeMasterOptions', UIParent, 'BackdropTemplate')
  O.frame = f
  -- ulozena velikost (roztahuje se za roh vpravo dole)
  W = math.max(520, math.min(1100, db.optW or W))
  H = math.max(360, math.min(900, db.optH or H))
  CW = W - NAV - 56
  f:SetSize(W, H)
  f:SetPoint('CENTER')
  f:SetFrameStrata('DIALOG')
  f:SetToplevel(true)
  f:SetMovable(true) f:EnableMouse(true) f:SetClampedToScreen(true)
  -- ram: kamenny okraj dialogu, uvnitr tmavy kamen (UI-Background-Rock) prekryty teplou hnedou
  f:SetBackdrop({ edgeFile = TEX.dialogEdge, edgeSize = 24, tile = true, tileSize = 32,
    insets = { left = 6, right = 6, top = 6, bottom = 6 } })
  f:SetBackdropBorderColor(0.85, 0.78, 0.65, 1)
  local bgT = f:CreateTexture(nil, 'BACKGROUND', nil, -8)
  bgT:SetPoint('TOPLEFT', 6, -6) bgT:SetPoint('BOTTOMRIGHT', -6, 6)
  if bgT:SetTexture(TEX.rock, 'REPEAT', 'REPEAT') ~= false then
    bgT:SetHorizTile(true) bgT:SetVertTile(true) bgT:SetVertexColor(0.55, 0.48, 0.4)
  else bgT:SetColorTexture(0.08, 0.06, 0.04, 1) end
  local shade = f:CreateTexture(nil, 'BACKGROUND', nil, -7)
  shade:SetAllPoints(bgT) shade:SetColorTexture(0.05, 0.035, 0.02, 0.72)
  tinsert(UISpecialFrames, 'ClaudeMasterOptions')   -- zavira se klavesou Esc

  -- hlavicka (tahani okna): ikona classy v kulatem ramecku, zlaty nadpis
  local head = CreateFrame('Frame', nil, f, 'BackdropTemplate')
  head:SetPoint('TOPLEFT', 8, -8) head:SetPoint('TOPRIGHT', -8, -8) head:SetHeight(40)
  inset(head, { 0.13, 0.09, 0.055, 0.9 }, J.edgeDim)
  head:EnableMouse(true) head:RegisterForDrag('LeftButton')
  head:SetScript('OnDragStart', function() f:StartMoving() end)
  head:SetScript('OnDragStop', function() f:StopMovingOrSizing() end)
  local ic = head:CreateTexture(nil, 'ARTWORK') ic:SetSize(28, 28) ic:SetPoint('LEFT', 10, 0)
  ic:SetTexture(T.icon) ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local icB = head:CreateTexture(nil, 'BORDER') icB:SetPoint('TOPLEFT', ic, -2, 2) icB:SetPoint('BOTTOMRIGHT', ic, 2, -2)
  icB:SetColorTexture(J.edge[1], J.edge[2], J.edge[3], 1)
  local title = label(head, 'ClaudeMaster', 16, unpack(J.gold)) title:SetPoint('LEFT', ic, 'RIGHT', 10, 6)
  local ver = (C_AddOns and C_AddOns.GetAddOnMetadata and ns.pc(C_AddOns.GetAddOnMetadata, ADDON, 'Version'))
    or (GetAddOnMetadata and ns.pc(GetAddOnMetadata, ADDON, 'Version')) or ''
  local CLASS_CZ = { MAGE = 'Mag', WARLOCK = 'Warlock', PALADIN = 'Paladin', DRUID = 'Druid', SHAMAN = 'Shaman', HUNTER = 'Hunter' }
  local sub = label(head, ('Nastaveni  -  %s  -  v%s'):format(CLASS_CZ[ns.class] or ns.class, ns.safe(ver) or '?'), 10, unpack(J.sub))
  sub:SetPoint('LEFT', ic, 'RIGHT', 10, -8)
  -- zaviraci tlacitko: Blizzard cerveny krizek (kdyz sablona chybi, obycejne x)
  local okC, close = pcall(CreateFrame, 'Button', nil, f, 'UIPanelCloseButton')
  if okC and close then
    close:SetSize(30, 30) close:SetPoint('TOPRIGHT', -3, -3) close:SetFrameLevel(head:GetFrameLevel() + 5)
    close:SetScript('OnClick', function() f:Hide() end)
  else
    close = CreateFrame('Button', nil, head)
    close:SetSize(24, 24) close:SetPoint('RIGHT', -8, 0)
    close.t = label(close, 'x', 20, 0.8, 0.7, 0.55) close.t:SetPoint('CENTER', 0, 1)
    close:SetScript('OnEnter', function() close.t:SetTextColor(1, 0.4, 0.4) end)
    close:SetScript('OnLeave', function() close.t:SetTextColor(0.8, 0.7, 0.55) end)
    close:SetScript('OnClick', function() f:Hide() end)
  end

  -- leva lista (hneda vlozka)
  local nav = CreateFrame('Frame', nil, f, 'BackdropTemplate')
  nav:SetPoint('TOPLEFT', head, 'BOTTOMLEFT', 0, -4) nav:SetPoint('BOTTOMLEFT', 8, 8) nav:SetWidth(NAV)
  inset(nav, { 0.12, 0.085, 0.05, 0.9 }, J.edgeDim)
  local foot = label(nav, '/cm help - prikazy', 9, unpack(J.dim)) foot:SetPoint('BOTTOMLEFT', 10, 9)

  -- obsah: velka hneda vlozka jako v Dungeon Journalu
  local body = CreateFrame('Frame', nil, f, 'BackdropTemplate')
  body:SetPoint('TOPLEFT', nav, 'TOPRIGHT', 4, 0) body:SetPoint('BOTTOMRIGHT', -8, 8)
  inset(body, J.panel, J.edge)
  local host = CreateFrame('Frame', nil, body)
  host:SetPoint('TOPLEFT', 16, -12) host:SetPoint('BOTTOMRIGHT', -22, 12)

  local tabs, pages = {}, {}
  local function select(key)
    db.optTab = key
    for _, pg in ipairs(PAGES) do
      local on = pg.key == key
      local tb = tabs[pg.key]
      tb.sel:SetShown(on) tb.selHl:SetShown(on) tb.bar:SetShown(on)
      tb.iconB:SetColorTexture(on and J.edge[1] or 0, on and J.edge[2] or 0, on and J.edge[3] or 0, 0.9)
      if on then tb.text:SetTextColor(unpack(J.gold)) else tb.text:SetTextColor(0.82, 0.77, 0.67) end
      if on then
        if not pages[key] then
          pages[key] = newPage(host)
          local ok, err = pcall(pg.build, pages[key], db)
          if not ok then ns.say('chyba v nastaveni (' .. pg.name .. '): ' .. tostring(err)) end
        end
        pages[key].sf:Show() pages[key].refresh()
      elseif pages[pg.key] then pages[pg.key].sf:Hide() end
    end
  end
  for i, pg in ipairs(PAGES) do
    local tb = CreateFrame('Button', nil, nav)
    tb:SetSize(NAV - 8, 34) tb:SetPoint('TOPLEFT', 4, -6 - (i - 1) * 37)
    tb.sel = tb:CreateTexture(nil, 'BACKGROUND') tb.sel:SetAllPoints() tb.sel:SetColorTexture(0.34, 0.22, 0.1, 0.85)
    tb.selHl = tb:CreateTexture(nil, 'BORDER') tb.selHl:SetAllPoints()
    if tex(tb.selHl, TEX.titleHl, 1, 0.8, 0.3, 0.1) then tb.selHl:SetBlendMode('ADD') tb.selHl:SetAlpha(0.45) end
    tb.hl = tb:CreateTexture(nil, 'HIGHLIGHT') tb.hl:SetAllPoints()
    if tex(tb.hl, TEX.titleHl, 1, 0.8, 0.4, 0.06) then tb.hl:SetBlendMode('ADD') tb.hl:SetAlpha(0.35) end
    tb.bar = tb:CreateTexture(nil, 'ARTWORK') tb.bar:SetPoint('TOPLEFT') tb.bar:SetPoint('BOTTOMLEFT') tb.bar:SetWidth(3)
    tb.bar:SetColorTexture(accent())
    tb.icon = tb:CreateTexture(nil, 'ARTWORK') tb.icon:SetSize(22, 22) tb.icon:SetPoint('LEFT', 10, 0)
    tb.icon:SetTexture(pg.icon) tb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tb.iconB = tb:CreateTexture(nil, 'BORDER', nil, 1) tb.iconB:SetPoint('TOPLEFT', tb.icon, -1, 1) tb.iconB:SetPoint('BOTTOMRIGHT', tb.icon, 1, -1)
    tb.iconB:SetColorTexture(0, 0, 0, 0.9)
    tb.text = label(tb, pg.name, 12) tb.text:SetPoint('LEFT', tb.icon, 'RIGHT', 9, 0)
    tb:SetScript('OnClick', function() select(pg.key) end)
    tabs[pg.key] = tb
  end
  f.select = select

  -- roztahovani: tah za roh; obsah se po pusteni prestavi na novou sirku. Dvojklik = puvodni velikost.
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(520, 360, 1100, 900)
  elseif f.SetMinResize then f:SetMinResize(520, 360) f:SetMaxResize(1100, 900) end
  local function rebuild()
    W, H = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)
    db.optW, db.optH = W, H
    CW = W - NAV - 56
    for k, pg in pairs(pages) do pg.sf:Hide() pages[k] = nil end
    select(db.optTab or PAGES[1].key)
  end
  local grip = CreateFrame('Button', nil, f)
  grip:SetSize(16, 16) grip:SetPoint('BOTTOMRIGHT', -2, 2) grip:SetFrameLevel(f:GetFrameLevel() + 10)
  grip:SetNormalTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
  grip:SetHighlightTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight')
  grip:SetPushedTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down')
  grip:SetScript('OnMouseDown', function() f:StartSizing('BOTTOMRIGHT') end)
  grip:SetScript('OnMouseUp', function() f:StopMovingOrSizing() rebuild() end)
  grip:SetScript('OnDoubleClick', function() f:SetSize(880, 620) rebuild() end)
  tip(grip, 'Velikost okna', 'Tahni za roh. Dvojklik = puvodni velikost.')
  f:SetScript('OnShow', function()
    local k = db.optTab
    local ok = false
    for _, pg in ipairs(PAGES) do if pg.key == k then ok = true end end
    select(ok and k or PAGES[1].key)
  end)
  f:Hide()
  return f
end

function O.toggle(tab)
  if not ns.db then return end
  local f = build()
  if tab then ns.db.optTab = tab end
  if f:IsShown() and not tab then f:Hide() else f:Hide() f:Show() end
end

------------------------------------------------------------------------------------------
-- Tlacitko u minimapy: levy klik = nastaveni, pravy = panel, tahem po okraji
------------------------------------------------------------------------------------------
local function placeMinimap(b)
  local a = math.rad((ns.db.minimap and ns.db.minimap.angle) or 215)
  local x, y = math.cos(a), math.sin(a)
  local r = (Minimap:GetWidth() / 2) + 5
  local shape = GetMinimapShape and GetMinimapShape() or 'ROUND'
  if shape == 'SQUARE' then
    -- ctvercova minimapa: po obvodu ctverce
    local m = math.max(math.abs(x), math.abs(y))
    x, y = x / m * 0.92, y / m * 0.92
  end
  b:ClearAllPoints()
  b:SetPoint('CENTER', Minimap, 'CENTER', x * r, y * r)
end

function O.updateMinimap()
  local db = ns.db
  if not db or not Minimap then return end
  db.minimap = db.minimap or {}
  local b = O.mini
  if not b then
    b = CreateFrame('Button', 'ClaudeMasterMinimapButton', Minimap)
    O.mini = b
    b:SetSize(31, 31) b:SetFrameStrata('MEDIUM') b:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 10)
    b:RegisterForClicks('LeftButtonUp', 'RightButtonUp') b:RegisterForDrag('LeftButton')
    local bg = b:CreateTexture(nil, 'BACKGROUND') bg:SetTexture('Interface\\Minimap\\UI-Minimap-Background')
    bg:SetSize(20, 20) bg:SetPoint('TOPLEFT', 7, -5)
    local icon = b:CreateTexture(nil, 'ARTWORK') icon:SetTexture(th().icon) icon:SetSize(18, 18) icon:SetPoint('TOPLEFT', 7, -6)
    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    b.icon = icon
    local border = b:CreateTexture(nil, 'OVERLAY') border:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
    border:SetSize(53, 53) border:SetPoint('TOPLEFT')
    b:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')
    b:SetScript('OnClick', function(_, btn)
      if btn == 'RightButton' then
        O.togglePanel()
        ns.say(ns.db.shown and 'panel zobrazen' or 'panel skryt')
      else O.toggle() end
    end)
    b:SetScript('OnMouseDown', function() icon:SetPoint('TOPLEFT', 8, -7) end)
    b:SetScript('OnMouseUp', function() icon:SetPoint('TOPLEFT', 7, -6) end)
    b:SetScript('OnDragStart', function()
      b:LockHighlight()
      b:SetScript('OnUpdate', function()
        local mx, my = Minimap:GetCenter()
        local s = Minimap:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        cx, cy = cx / s, cy / s
        ns.db.minimap.angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
        placeMinimap(b)
      end)
    end)
    b:SetScript('OnDragStop', function() b:SetScript('OnUpdate', nil) b:UnlockHighlight() end)
    b:SetScript('OnEnter', function(self)
      GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
      GameTooltip:AddLine('ClaudeMaster', unpack(th().title))
      local bl = ns.Talents and ns.Talents.build and ns.Talents.build()
      if bl then GameTooltip:AddLine('Build: ' .. bl.label, 0.8, 0.8, 0.8) end
      GameTooltip:AddLine(' ')
      GameTooltip:AddDoubleLine('Levy klik', 'nastaveni', 1, 0.82, 0, 1, 1, 1)
      GameTooltip:AddDoubleLine('Pravy klik', ns.db.shown and 'skryt panel' or 'zobrazit panel', 1, 0.82, 0, 1, 1, 1)
      GameTooltip:AddDoubleLine('Tahnout', 'posunout tlacitko', 1, 0.82, 0, 1, 1, 1)
      GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
  end
  placeMinimap(b)
  b:SetShown(not db.minimap.hide)
end

-- GW2 UI a jine addony meni velikost / tvar minimapy az po prihlaseni -> pozici prepocitat znovu
local ev = CreateFrame('Frame')
ev:RegisterEvent('PLAYER_LOGIN')
ev:RegisterEvent('PLAYER_ENTERING_WORLD')
local hooked = false
ev:SetScript('OnEvent', function()
  pcall(O.updateMinimap)
  if C_Timer then
    C_Timer.After(2, function() pcall(O.updateMinimap) end)
    C_Timer.After(8, function() pcall(O.updateMinimap) end)
  end
  if not hooked and Minimap and Minimap.HookScript then
    hooked = true
    Minimap:HookScript('OnSizeChanged', function() if O.mini then pcall(placeMinimap, O.mini) end end)
  end
end)
