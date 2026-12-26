-- RC Box widget v1.2 for EdgeTX
-- by MisterCreators Custom MOCs (mistercreator.de)
--
-- Shows the RC Box Mini 2.0 (firmware 0.4+, telemetry AFHDS3) on the main view:
-- battery voltage, total power, mode + current of every motor port, end stop / overload,
-- power of the servo header and of the external output, battery warning and failsafe.
-- Display only, settings are made in the tool RC Box Config.
--
-- Zone sizes:
--   large  (full screen, 1 zone)   box drawing with mode + current at every PF port, power of the
--                                  servo header in its window + panel
--   medium (half screen and so on) list P1-P4 with mode, current and bar + header / external power
--   small  (top bar, small slots)  voltage, power, 4 mini bars in the mode colours + 2 bars for
--                                  header (H) and external (E)
--
-- Options:
--   MaxA   current for a full bar in 0.1 A (20 = 2.0 A)
--   Watt   show the power instead of the current (ports, servo header, external, total)
--   View   0 = automatic, 1 = always list, 2 = always small
--
-- Needs the box layout /SCRIPTS/RCBoxConfig/rcboxmini.lua (comes with RC Box Config) for the
-- box drawing, without it the large zone shows the list.

local name = "RC Box"

local options = {
  { "MaxA", VALUE, 20, 5, 60 },
  { "Watt", BOOL, 0 },
  { "View", VALUE, 0, 0, 2 },
}

local LAYOUTS   = { "/SCRIPTS/RCBoxConfig/rcboxmini.lua", "/SCRIPTS/PortFinder/layouts/rcboxmini.lua" }
local LANG_FILE = "/SCRIPTS/mclang.txt"

local TXT = {
  de = {
    modeS = { [0] = "NORMAL", "KRAFT", "ENDLAGE", "LICHT" },
    total = "Gesamt", noTel = "Keine Telemetrie", noSens = "Sensoren suchen ...",
    blocked = "GESPERRT", overload = "UEBERLAST", low = "AKKU", fs = "FAILSAFE",
    hdr = "Header", ext = "Extern", hdrTag = "SERVO",
  },
  en = {
    modeS = { [0] = "NORMAL", "POWER", "END STOP", "LIGHT" },
    total = "Total", noTel = "No telemetry", noSens = "Searching sensors ...",
    blocked = "BLOCKED", overload = "OVERLOAD", low = "BATTERY", fs = "FAILSAFE",
    hdr = "Header", ext = "Ext.", hdrTag = "SERVO",
  },
}

---------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------
local band, rshift = bit32.band, bit32.rshift
local function F(v) return math.floor(v + 0.5) end

local C = {}
local function initColors()
  C.bg      = lcd.RGB(22, 24, 28)
  C.bar     = lcd.RGB(40, 44, 52)
  C.btn     = lcd.RGB(62, 68, 80)
  C.text    = lcd.RGB(170, 176, 188)
  C.white   = lcd.RGB(255, 255, 255)
  C.black   = lcd.RGB(0, 0, 0)
  C.accent  = lcd.RGB(255, 196, 0)
  C.on      = lcd.RGB(120, 210, 255)
  C.danger  = lcd.RGB(200, 50, 50)
  C.warn    = lcd.RGB(255, 170, 0)
  C.off     = lcd.RGB(90, 94, 100)
  C.normal  = lcd.RGB(150, 156, 168)
  C.hdr     = lcd.RGB(110, 200, 120)            -- servo header
  C.ext     = lcd.RGB(190, 140, 255)            -- external output
end

local function modeColor(m)
  if m == 1 then return C.accent elseif m == 2 then return C.danger elseif m == 3 then return C.on end
  return C.normal
end

local function lang()
  local f = io.open(LANG_FILE, "r")
  if f then
    local l = string.match(io.read(f, 64) or "", "lang=(%a%a)")
    io.close(f)
    if l == "de" or l == "en" then return l end
  end
  if getGeneralSettings then
    local ok, gs = pcall(getGeneralSettings)
    if ok and gs and type(gs.language) == "string" and string.lower(string.sub(gs.language, 1, 2)) == "de" then
      return "de"
    end
  end
  return "en"
end

---------------------------------------------------------------------
-- telemetry (same detection as RC Box Config): sensors by slot, not by name
--   1 voltage, 2-5 P1-P4, 6 Ext, 7 BEC, 8 Hdr (currents), 9 box state, 10 box info
---------------------------------------------------------------------
local SN = { "Batt", "P1", "P2", "P3", "P4", "Ext", "BEC", "Hdr", "BxSt", "BxIn" }

local function fid(n)
  local f = getFieldInfo(n)
  return f and f.id
end

local function findSensors(w)
  local sens = {}
  local base
  local list = {}
  for i = 0, 59 do
    local s = model.getSensor(i)
    if s and s.name and s.name ~= "" then
      s.slot = i
      list[#list + 1] = s
    end
  end
  local count = {}
  for _, s in ipairs(list) do count[s.name] = (count[s.name] or 0) + 1 end
  for _, s in ipairs(list) do
    if count[s.name] == 1 then
      local id = fid(s.name)
      if id then base = id - 3 * s.slot; break end
    end
  end
  local function slotId(slot)
    if base then return base + 3 * slot end
    local f = getFieldInfo("telem" .. (slot + 1))
    return f and f.id
  end
  local byName = true
  for _, n in ipairs(SN) do if count[n] ~= 1 then byName = false end end
  if byName then
    for i, n in ipairs(SN) do sens[i] = fid(n) end
  else
    local firstA, lastA
    local amps = {}
    for i, s in ipairs(list) do
      if s.unit == 2 then
        amps[#amps + 1] = s
        firstA = firstA or i
        lastA = i
      end
    end
    if #amps >= 7 then
      for k = 1, 7 do sens[1 + k] = slotId(amps[#amps - 7 + k].slot) end
      for i = firstA - 1, 1, -1 do
        if list[i].unit == 1 then sens[1] = slotId(list[i].slot); break end
      end
      local r = 0
      for i = lastA + 1, #list do
        if list[i].unit == 0 and list[i].prec == 0 and r < 2 then
          r = r + 1
          sens[8 + r] = slotId(list[i].slot)
        end
      end
    end
  end
  w.sens = sens
  w.sensOk = sens[1] ~= nil and sens[2] ~= nil and sens[9] ~= nil
end

local function val(w, i)
  local id = w.sens[i]
  if not id then return nil end
  local v = getValue(id)
  if type(v) ~= "number" then return nil end
  return v
end

local function readTelemetry(w)
  local d = w.d
  d.live = w.sensOk and getRSSI and getRSSI() > 0
  if not d.live then return end
  d.volt = val(w, 1)
  for i = 1, 7 do d.amp[i] = val(w, 1 + i) end
  local st = val(w, 9)
  if st then
    st = F(st)
    for p = 1, 4 do d.mode[p] = band(rshift(st, (p - 1) * 2), 3) end
    d.low = band(st, 0x1000) ~= 0
    d.fs  = band(st, 0x2000) ~= 0
    d.v2  = band(st, 0x4000) ~= 0
  end
  local v = val(w, 10)
  if v then
    v = F(v)
    if d.v2 then
      local pg = band(rshift(v, 12), 7)
      if pg < 4 then
        d.blk[pg + 1] = band(v, 2048) ~= 0
        d.ovl[pg + 1] = band(v, 1024) ~= 0
      end
    else                                              -- firmware 0.3
      local p = band(rshift(v, 13), 3) + 1
      d.blk[p] = band(v, 4096) ~= 0
      d.ovl[p] = band(v, 2048) ~= 0
    end
  end
end

---------------------------------------------------------------------
-- box drawing (layout of PortFinder / RC Box Config), cached as a display list
---------------------------------------------------------------------
local L
local function loadLayout()
  if L ~= nil then return L end
  L = false
  for _, path in ipairs(LAYOUTS) do
    local chunk = loadScript(path)
    if chunk then
      local ok, l = pcall(chunk)
      if ok and type(l) == "table" and l.ports and l.draw then L = l; break end
    end
  end
  return L
end

local function makeG(x0, y0, bw)
  local k = bw / L.w
  local g = { k = k, C = C }
  local ox, oy = L.x0 or 0, L.y0 or 0
  function g.PX(px) return F(x0 + (px - ox) * k) end
  function g.PY(py) return F(y0 + (py - oy) * k) end
  local PX, PY = g.PX, g.PY
  function g.R(x1, y1, x2, y2, c)
    local a, b = PX(x1), PY(y1)
    lcd.drawFilledRectangle(a, b, math.max(1, PX(x2) - a), math.max(1, PY(y2) - b), c)
  end
  function g.frame(x1, y1, x2, y2, c, t)
    local a, b = PX(x1), PY(y1)
    lcd.drawRectangle(a, b, math.max(1, PX(x2) - a), math.max(1, PY(y2) - b), c, t or 1)
  end
  function g.line(x1, y1, x2, y2, c) lcd.drawLine(PX(x1), PY(y1), PX(x2), PY(y2), SOLID, c) end
  function g.raised(r, body, shadow, hi, sh)
    sh = sh or 14
    g.R(r[1] + sh, r[2] + sh, r[3] + sh, r[4] + sh, shadow)
    g.R(r[1], r[2], r[3], r[4], body)
    if hi then
      g.line(r[1], r[2], r[3], r[2], hi)
      g.line(r[1], r[2], r[1], r[4], hi)
    end
  end
  function g.pin(px, py, s, c)
    local a, b = PX(px - s), PY(py - s)
    local wd = math.max(2, PX(px + s) - a)
    lcd.drawFilledRectangle(a, b, wd, wd, c)
  end
  function g.circle(cx, cy, r, c)
    if lcd.drawFilledCircle then lcd.drawFilledCircle(PX(cx), PY(cy), math.max(2, F(r * k)), c)
    else g.R(cx - r, cy - r, cx + r, cy + r, c) end
  end
  function g.ring(cx, cy, r, c)
    if lcd.drawCircle then lcd.drawCircle(PX(cx), PY(cy), math.max(2, F(r * k)), c)
    else g.frame(cx - r, cy - r, cx + r, cy + r, c) end
  end
  function g.chamfer(px, py, size, dir, c)
    local n = math.max(1, F(size * k))
    local ax, ay = PX(px), PY(py)
    for i = 0, n - 1 do
      if dir == 1 then lcd.drawLine(ax, ay + i, ax + n - 1 - i, ay + i, SOLID, c)
      else lcd.drawLine(ax - n + 1 + i, ay + i, ax, ay + i, SOLID, c) end
    end
  end
  function g.text(px, py, s, flags) lcd.drawText(PX(px), PY(py), s, flags or 0) end
  return g
end

local REAL_LCD = lcd
local recList
local REC = setmetatable({}, { __index = REAL_LCD })
for _, n in ipairs({ "drawFilledRectangle", "drawRectangle", "drawLine", "drawFilledCircle", "drawCircle", "drawText" }) do
  local f = REAL_LCD[n]
  if f then REC[n] = function(...) recList[#recList + 1] = { f, ... } end end
end
local function record(fn, ...)
  recList = {}
  lcd = REC
  pcall(fn, ...)
  lcd = REAL_LCD
  local l = recList
  recList = nil
  return l
end
local function replay(l)
  for i = 1, #l do
    local e = l[i]
    e[1](e[2], e[3], e[4], e[5], e[6], e[7])
  end
end

-- built over two calls, so one frame never does too much
local function buildCache(w, x0, y0, bw)
  local key = F(x0) .. ":" .. F(y0) .. ":" .. F(bw)
  local c = w.cache
  if not c or c.key ~= key then c = { key = key, ports = {} }; w.cache = c end
  if c.done then return true end
  local g = makeG(x0, y0, bw)
  if not c.base then
    c.base = record(L.draw, g)
    return false
  end
  c.servo = {}
  local sx1, sy1, sx2, sy2
  for _, p in ipairs(L.ports) do
    local h = p.hit
    if p.kind == "pf" then
      local e = { p = p, x1 = g.PX(h[1]), y1 = g.PY(h[2]), x2 = g.PX(h[3]), y2 = g.PY(h[4]) }
      if L.drawPort then e.draw = record(L.drawPort, g, p, false) end
      c.ports[#c.ports + 1] = e
    else                                             -- servo header: drawn once, never active
      if L.drawPort then c.servo[#c.servo + 1] = record(L.drawPort, g, p, false) end
      sx1 = math.min(sx1 or h[1], h[1]); sy1 = math.min(sy1 or h[2], h[2])
      sx2 = math.max(sx2 or h[3], h[3]); sy2 = math.max(sy2 or h[4], h[4])
    end
  end
  if sx1 then c.hdr = { x = F((g.PX(sx1) + g.PX(sx2)) / 2), y = F((g.PY(sy1) + g.PY(sy2)) / 2) } end
  c.done = true
  return true
end

---------------------------------------------------------------------
-- drawing parts
---------------------------------------------------------------------
local function txt(w, k) return TXT[w.lang][k] end

local function portValue(w, i)
  local a = w.d.amp[i]
  if not a then return "--" end
  if w.options.Watt == 1 and w.d.volt then return string.format("%.1fW", a * w.d.volt) end
  return string.format("%.2fA", a)
end

local function useW(w) return w.options.Watt == 1 end

-- total of all 7 currents: in W (option Watt) or A, like the ports
local function totalText(w)
  local d = w.d
  local unit = useW(w) and "W" or "A"
  if not d.live then return "--" .. unit end
  local t, any = 0, false
  for i = 1, 7 do if d.amp[i] then t = t + d.amp[i]; any = true end end
  if not any then return "--" .. unit end
  if useW(w) then
    if not d.volt then return "--W" end
    return string.format("%.1fW", t * d.volt)
  end
  return string.format("%.2fA", t)
end

-- servo header (7) / external output (5): same unit as the ports
local function railText(w, i)
  if not w.d.live or not w.d.amp[i] then return useW(w) and "--W" or "--A" end
  return portValue(w, i)
end

local function flagText(w, i)
  if w.d.blk[i] then return txt(w, "blocked"), C.danger end
  if w.d.ovl[i] then return txt(w, "overload"), C.warn end
end

local function bar(x, y, wd, h, frac, col)
  lcd.drawFilledRectangle(x, y, wd, h, C.btn)
  local f = math.max(0, math.min(1, frac or 0))
  if f > 0 then lcd.drawFilledRectangle(x, y, math.max(1, F(wd * f)), h, col) end
end

local function maxA(w) return w.options.MaxA / 10 end

local function statusLine(w)
  local d = w.d
  if not w.sensOk then return txt(w, "noSens"), C.text end
  if not d.live then return txt(w, "noTel"), C.text end
  if d.fs then return txt(w, "fs"), C.danger end
  if d.low then return txt(w, "low"), C.warn end
end

-- header: battery + total
local function drawHeader(w, x, y, wd, big, st, sc)
  local d = w.d
  local u = (d.live and d.volt) and string.format("%.2fV", d.volt) or "--.--V"
  local col = d.low and C.warn or C.white
  lcd.drawText(x, y, u, (big and MIDSIZE or 0) + col)
  if st then                                       -- small zones: status instead of the total
    lcd.drawText(x + wd, y + (big and 6 or 2), st, RIGHT + SMLSIZE + sc)
    return
  end
  lcd.drawText(x + wd, y + (big and 6 or 2), txt(w, "total") .. " " .. totalText(w), RIGHT + SMLSIZE + C.text)
end

-- one port row: colour tag, name + mode, value, bar
local function drawRow(w, i, x, y, wd, rh)
  local d = w.d
  local m = d.mode[i] or 0
  local mc = modeColor(m)
  lcd.drawFilledRectangle(x, y, wd, rh - 2, C.bar)
  lcd.drawFilledRectangle(x, y, 4, rh - 2, mc)
  local fl, fc = flagText(w, i)
  local ty = y + F((rh - 2) / 2) - 8
  if rh >= 30 then ty = y + 1 end
  lcd.drawText(x + 8, ty, "P" .. i .. " " .. (fl or txt(w, "modeS")[m]), SMLSIZE + (fc or C.white))
  lcd.drawText(x + wd - 4, ty, d.live and portValue(w, i) or "--", RIGHT + SMLSIZE + C.white)
  if rh >= 30 then
    bar(x + 8, y + rh - 10, wd - 14, 5, d.live and (d.amp[i] or 0) / maxA(w) or 0, fc or mc)
  else
    bar(x + F(wd * 0.48), y + F((rh - 2) / 2) - 1, F(wd * 0.25), 3, d.live and (d.amp[i] or 0) / maxA(w) or 0, fc or mc)
  end
end

---------------------------------------------------------------------
-- views
---------------------------------------------------------------------
local function drawSmall(w)
  local z = w.zone
  local d = w.d
  local fg = COLOR_THEME_PRIMARY2 or C.white
  local u = (d.live and d.volt) and string.format("%.1fV", d.volt) or "--V"
  local s = statusLine(w)
  lcd.drawText(z.x + 2, z.y + 1, u, SMLSIZE + ((d.low or d.fs) and C.warn or fg))
  lcd.drawText(z.x + z.w - 2, z.y + 1, s and "!" or totalText(w), RIGHT + SMLSIZE + (s and C.warn or fg))
  -- 4 port bars + header (H) + external (E), the rail bars are scaled to MaxA as well
  local by = z.y + 17
  local bh = math.max(4, z.h - 19)
  local gap = 2
  local rw = math.max(3, F((z.w - 4) / 9))         -- rail bars are narrower
  local bw = F((z.w - 4 - 5 * gap - 2 * rw) / 4)
  for k, ri in ipairs({ 7, 5 }) do
    local x = z.x + 2 + 4 * (bw + gap) + (k - 1) * (rw + gap)
    local col = (ri == 7) and C.hdr or C.ext
    lcd.drawFilledRectangle(x, by, rw, bh, C.bar)
    local f = d.live and math.min(1, (d.amp[ri] or 0) / maxA(w)) or 0
    local fh = F(bh * f)
    if fh > 0 then lcd.drawFilledRectangle(x, by + bh - fh, rw, fh, col) end
    lcd.drawFilledRectangle(x, by, rw, 2, col)
  end
  for i = 1, 4 do
    local x = z.x + 2 + (i - 1) * (bw + gap)
    local m = d.mode[i] or 0
    local col = (d.blk[i] and C.danger) or (d.ovl[i] and C.warn) or modeColor(m)
    lcd.drawFilledRectangle(x, by, bw, bh, C.bar)
    local f = d.live and math.min(1, (d.amp[i] or 0) / maxA(w)) or 0
    local fh = F(bh * f)
    if fh > 0 then lcd.drawFilledRectangle(x, by + bh - fh, bw, fh, col) end
    lcd.drawFilledRectangle(x, by, bw, 2, modeColor(m))
  end
end

local function drawList(w, x, y, wd, h)
  lcd.drawFilledRectangle(x, y, wd, h, C.bg)
  local big = h >= 120
  local s, sc = statusLine(w)
  if not big then drawHeader(w, x + 6, y + 3, wd - 12, big, s, sc); s = nil
  else drawHeader(w, x + 6, y + 3, wd - 12, big) end
  local top = y + (big and 30 or 20)
  local foot = (s and 16 or 0) + 18
  local rh = F((h - (top - y) - foot - 2) / 4)
  for i = 1, 4 do drawRow(w, i, x + 4, top + (i - 1) * rh, wd - 8, rh) end
  -- servo header + external output
  local ry = top + 4 * rh
  local half = F((wd - 8) / 2)
  lcd.drawFilledRectangle(x + 4, ry, 4, 15, C.hdr)
  lcd.drawText(x + 11, ry, txt(w, "hdr"), SMLSIZE + C.text)
  lcd.drawText(x + 4 + half - 4, ry, railText(w, 7), RIGHT + SMLSIZE + C.white)
  lcd.drawFilledRectangle(x + 4 + half + 2, ry, 4, 15, C.ext)
  lcd.drawText(x + 4 + half + 9, ry, txt(w, "ext"), SMLSIZE + C.text)
  lcd.drawText(x + wd - 8, ry, railText(w, 5), RIGHT + SMLSIZE + C.white)
  if s then lcd.drawText(x + wd / 2, y + h - 16, s, CENTER + SMLSIZE + sc) end
end

local function drawLarge(w)
  local z = w.zone
  local d = w.d
  lcd.drawFilledRectangle(z.x, z.y, z.w, z.h, C.bg)
  -- box on the left
  local ratio = L.w / L.h
  local bh = z.h - 12
  local bw = math.min(bh * ratio, z.w * 0.55)
  bh = bw / ratio
  local x0, y0 = z.x + 6, z.y + F((z.h - bh) / 2)
  if buildCache(w, x0, y0, bw) then
    replay(w.cache.base)
    for _, l in ipairs(w.cache.servo) do replay(l) end
    local hp = w.cache.hdr
    if hp then
      local s = txt(w, "hdrTag")
      local tw = #s * 6 + 6
      lcd.drawFilledRectangle(hp.x - F(tw / 2), hp.y - 15, tw, 14, C.hdr)
      lcd.drawText(hp.x, hp.y - 15, s, CENTER + SMLSIZE + C.black)
      if d.live then
        lcd.drawFilledRectangle(hp.x - 24, hp.y + 1, 48, 14, C.black)
        lcd.drawText(hp.x, hp.y + 1, railText(w, 7), CENTER + SMLSIZE + C.white)
      end
    end
    local pulse = math.floor(getTime() / 25) % 2 == 0
    for _, e in ipairs(w.cache.ports) do
      if e.draw then replay(e.draw) end
      local i = e.p.ch
      local m = d.mode[i] or 0
      local fl, fc = flagText(w, i)
      local cx, cy = F((e.x1 + e.x2) / 2), F((e.y1 + e.y2) / 2)
      local s = fl or txt(w, "modeS")[m]
      local tw = #s * 6 + 6
      if not (fl and not pulse) then
        lcd.drawFilledRectangle(cx - F(tw / 2), cy - 15, tw, 14, fc or modeColor(m))
        lcd.drawText(cx, cy - 15, s, CENTER + SMLSIZE + ((m == 2 or fl) and C.white or C.black))
      end
      if d.live then
        local v = portValue(w, i)
        lcd.drawFilledRectangle(cx - 24, cy + 1, 48, 14, C.black)
        lcd.drawText(cx, cy + 1, v, CENTER + SMLSIZE + C.white)
      end
    end
  end
  -- panel on the right
  local px = F(x0 + bw + 8)
  drawList(w, px, z.y + 4, z.x + z.w - px - 4, z.h - 8)
end

---------------------------------------------------------------------
-- widget functions
---------------------------------------------------------------------
local function create(zone, opts)
  initColors()
  local w = { zone = zone, options = opts, lang = lang(), sens = {}, sensOk = false, lastFind = 0,
              d = { amp = {}, mode = {}, blk = {}, ovl = {}, live = false } }
  findSensors(w)
  return w
end

local function update(w, opts)
  w.options = opts
  w.cache = nil
  w.lang = lang()
  findSensors(w)
end

local function poll(w)
  local now = getTime()
  if not w.sensOk and now - w.lastFind > 300 then
    w.lastFind = now
    findSensors(w)
  end
  readTelemetry(w)
end

local function background(w)
  poll(w)
end

local function refresh(w, event, touchState)
  poll(w)
  local z = w.zone
  local view = w.options.View
  if view == 2 or (view == 0 and (z.h < 70 or z.w < 150)) then
    drawSmall(w)
  elseif view == 0 and z.w >= 300 and z.h >= 150 and loadLayout() then
    drawLarge(w)
  else
    drawList(w, z.x, z.y, z.w, z.h)
  end
end

return { name = name, options = options, create = create, update = update,
         background = background, refresh = refresh }
