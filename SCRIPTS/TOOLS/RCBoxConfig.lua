-- RC Box Config v1.1 for EdgeTX
-- by MisterCreators Custom MOCs (mistercreator.de)
local toolName = "TNS|RC Box Config|TNE"
--
-- Settings of the RC Box Mini 2.0 (firmware 0.3+) from the radio:
-- mode of every motor port (Normal, Kraft, Endlage, Licht), ramps, brake,
-- start / max power, battery type. Live current and power of every port.
--
-- The settings are sent to the box on CH14 (short data packet, about 1-2 s per
-- port) and stored in the box. Afterwards the box works without this tool.
-- AFHDS3 (with telemetry): the box acknowledges every packet.
-- AFHDS2A (no telemetry):  the channel LED of the port blinks 3x on the box.
--
-- Install:
--   /SCRIPTS/TOOLS/RCBoxConfig.lua               this tool
--   /SCRIPTS/RCBoxConfig/rcboxmini.lua           box layout (same as PortFinder)
-- Settings of every model are saved in /SCRIPTS/RCBoxConfig/RCBoxConfig.cfg

local APP_NAME = "RC Box Config"
local VERSION  = "v1.6"
local CREDIT   = "by MisterCreators Custom MOCs"

---------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------
local DIR       = "/SCRIPTS/RCBoxConfig"
local CFG_FILE  = DIR .. "/RCBoxConfig.cfg"
local LAYOUTS   = { DIR .. "/rcboxmini.lua", "/SCRIPTS/PortFinder/layouts/rcboxmini.lua" }
local LANG_FILE = "/SCRIPTS/mclang.txt"     -- language shared by all MisterCreators programs
local DATA_CH0  = 13                        -- CH14 (0-based), data channel, same for master and slave
local TEMP_MIX  = "RBcf"                    -- temporary REPLACE mix on CH14 while sending
local HOLD      = 5                         -- time per symbol (10 ms)
local GAP       = 25                        -- pause between packets (10 ms)
local ACK_WAIT  = 300                       -- wait for the acknowledge (10 ms)

-- protocol (same as the firmware)
local PT_GLOBAL, PT_CONFIRM, PT_CMD = 0, 6, 7
local CMD_MEASURE_R, CMD_DEFAULTS, CMD_TEACH, CMD_TEACH_ABORT = 1, 2, 3, 4
local NP = 10                               -- bytes per port (firmware 0.4+)
local LEVEL = {}                            -- 32 levels in %, index 0..31
for L = 0, 31 do LEVEL[L] = math.floor(-100 + L * 200 / 31 + 0.5) end

-- modes (same numbers as the firmware)
local M_NORMAL, M_CRAWL, M_END, M_LIGHT = 0, 1, 2, 3
-- mode, flags, rampUp, rampDown, minStart, maxPower, p1, p2, p3, p4
local DEFAULT_PORT = { 0, 0, 0, 0, 0, 100, 0, 0, 0, 0 }
local MODE_P = { [0] = { 0, 0, 0, 0 }, [1] = { 70, 0, 0, 0 }, [2] = { 50, 3, 50, 0 }, [3] = { 60, 0, 0, 0 } }   -- p1-p4 per mode
local P4_LEARNED, P4_KEEP, P4_COAST = 1, 2, 16
local DET_CUR, DET_STALL, DET_LOAD = 0, 1, 2


---------------------------------------------------------------------
-- Texts
---------------------------------------------------------------------
local TXT = {
  de = {
    mode = { [0] = "Normal", "Kraft", "Endlage", "Licht" },
    modeS = { [0] = "NORMAL", "KRAFT", "ENDLAGE", "LICHT" },
    pattern = { [0] = "Dauer", "Blinker", "Doppelblitz", "Pulsieren" },
    bat = { [0] = "LiPo", "Li-Ion", "6x AA" },
    master = "Master", slave = "Slave",
    battery = "Akku", total = "Gesamt",
    general = "Allgemein", sendAll = "Alles senden", send = "Senden", cancel = "Abbrechen",
    portT = "Port", start = "Anlauf", max = "Max. Leistung", rampUp = "Rampe hoch", rampDown = "Rampe runter",
    neutral = "Neutral", brake = "Bremse", coast = "Freilauf",
    gain = "Kraft-Zuschlag", curLim = "Abschaltstrom", time = "Abschaltzeit",
    curFwd = "Strom vor", curRev = "Strom zurueck", learned = "eingelernt",
    teach = "Einlernen", teachT = "Endlage einlernen", reached = "Endlage erreicht",
    teachHint = "Box faehrt selbst 2x vor und 2x zurueck. Jedes Mal, wenn die Endlage erreicht ist: Taste druecken.",
    teachHint2 = "Abbruch: Knueppel bewegen oder Abbrechen",
    tState = { [0] = "Startet ...", "Faehrt - Endlage erreicht? Taste!", "Drueckt gegen Endlage ...", "Pause ...",
               "Fertig - gespeichert", "Abgebrochen" },
    run = "Fahrt", fwd = "vor", rev = "zurueck", motor = "Motor",
    unsure = "Endlage kaum erkennbar (%s) - Werte pruefen", timeout = "Zeit abgelaufen",
    noTelTeach = "Keine Telemetrie: Taste nach jeder Endlage druecken (4x)",
    oldFw = "Box-Firmware zu alt (< 0.4) - bitte updaten",
    rUnsure = "unsicher", rWait = "misst bei Hebel neutral ...",
    speed = "Tempo beim Einlernen", startT = "Start", speedHint = "Langsamer = sanfter in die Endlage",
    teachHint3 = "Box faehrt selbst vor und zurueck - Endlage erreicht: Taste druecken. Knueppel = Abbruch",
    stallHint = "Blockiert der Motor (langsame Fahrt), schaltet die Box auch unter der Schwelle ab.",
    input = "Wert eingeben", range = "Bereich", ok = "OK",
    det = "Erkennung", detN = { [0] = "Strom", "Strom+Block.", "Last" },
    pwm = "PWM", pwmBrake = "Bremse", pwmCoast = "Freilauf",
    loadFwd = "Last vor", loadRev = "Last zurueck", load = "Last",
    lastStop = "Letzter Stopp", bkN = { "Strom", "blockiert", "Last" },
    loadCoast = "Last-Erkennung braucht PWM Bremse",
    coastWarn = "Freilauf: Strom ungenau - Fehlausloesung moeglich",
    bright = "Helligkeit", pat = "Muster (oben)", lightHint = "Kanal unten = aus, Mitte = an, oben = Muster",
    batType = "Akkutyp", softLow = "Weiche Unterspannung", on = "An", off = "Aus",
    softHint = "Erst 50 % Leistung + LEDs blinken, dann aus",
    measureR = "R neu messen", defaults = "Werkseinstellung", sureDef = "Nochmal tippen = Box zuruecksetzen",
    lang = "Sprache",
    sending = "Sende", packet = "Paket", waitAck = "Warte auf Quittung ...",
    acked = "Box hat alles bestaetigt", noAck = "Gesendet - keine Quittung (LEDs an der Box pruefen)",
    partAck = "Nur %d von %d Paketen bestaetigt - nochmal senden",
    canceled = "Abgebrochen",
    telOk = "Telemetrie OK", telNone = "Keine Telemetrie (AFHDS2A?)", telSlave = "Slave-Box: keine Telemetrie",
    synced = "Box = Fernbedienung", notSynced = "Nicht gesendet", diff = "Box hat andere Modi",
    blocked = "Endlage", overload = "Ueberlast", rOhm = "R", noMotor = "kein Motor",
    sensors = "Sensoren", found = "gefunden", missing = "fehlen - Telemetrie > Neue Sensoren suchen",
    servoInfo = "Servoports: keine Einstellungen",
    hint = "Port antippen = Einstellungen",
    unsent = "nicht gesendet",
  },
  en = {
    mode = { [0] = "Normal", "Power", "End stop", "Light" },
    modeS = { [0] = "NORMAL", "POWER", "END STOP", "LIGHT" },
    pattern = { [0] = "Steady", "Blinker", "Double flash", "Pulse" },
    bat = { [0] = "LiPo", "Li-Ion", "6x AA" },
    master = "Master", slave = "Slave",
    battery = "Battery", total = "Total",
    general = "General", sendAll = "Send all", send = "Send", cancel = "Cancel",
    portT = "Port", start = "Start power", max = "Max power", rampUp = "Ramp up", rampDown = "Ramp down",
    neutral = "Neutral", brake = "Brake", coast = "Coast",
    gain = "Power boost", curLim = "Stop current", time = "Stop time",
    curFwd = "Current fwd", curRev = "Current rev", learned = "learned",
    teach = "Teach", teachT = "Teach end stop", reached = "End stop reached",
    teachHint = "The box drives 2x forward and 2x back by itself. Every time the end stop is reached: tap the button.",
    teachHint2 = "Abort: move the stick or Cancel",
    tState = { [0] = "Starting ...", "Driving - end stop reached? Tap!", "Pushing against end stop ...", "Pause ...",
               "Done - saved", "Canceled" },
    run = "Run", fwd = "fwd", rev = "rev", motor = "Motor",
    unsure = "End stop hard to detect (%s) - check values", timeout = "Timed out",
    noTelTeach = "No telemetry: tap after every end stop (4x)",
    oldFw = "Box firmware too old (< 0.4) - please update",
    rUnsure = "unsure", rWait = "measuring at stick neutral ...",
    speed = "Teach speed", startT = "Start", speedHint = "Slower = gentler into the end stop",
    teachHint3 = "The box drives back and forth - end stop reached: tap the button. Stick = abort",
    stallHint = "If the motor is blocked (slow speed) the box also stops below the limit.",
    input = "Enter value", range = "Range", ok = "OK",
    det = "Detection", detN = { [0] = "Current", "Curr.+blocked", "Load" },
    pwm = "PWM", pwmBrake = "Brake", pwmCoast = "Coast",
    loadFwd = "Load fwd", loadRev = "Load rev", load = "Load",
    lastStop = "Last stop", bkN = { "current", "blocked", "load" },
    loadCoast = "Load detection needs PWM brake",
    coastWarn = "Coast: current inexact - false stops possible",
    bright = "Brightness", pat = "Pattern (high)", lightHint = "Channel low = off, middle = on, high = pattern",
    batType = "Battery type", softLow = "Soft undervoltage", on = "On", off = "Off",
    softHint = "First 50 % power + LEDs blink, then off",
    measureR = "Measure R", defaults = "Factory reset", sureDef = "Tap again = reset the box",
    lang = "Language",
    sending = "Sending", packet = "packet", waitAck = "Waiting for acknowledge ...",
    acked = "Box acknowledged everything", noAck = "Sent - no acknowledge (check the LEDs on the box)",
    partAck = "Only %d of %d packets acknowledged - send again",
    canceled = "Canceled",
    telOk = "Telemetry OK", telNone = "No telemetry (AFHDS2A?)", telSlave = "Slave box: no telemetry",
    synced = "Box = radio", notSynced = "Not sent", diff = "Box has other modes",
    blocked = "End stop", overload = "Overload", rOhm = "R", noMotor = "no motor",
    sensors = "Sensors", found = "found", missing = "missing - Telemetry > Discover new sensors",
    servoInfo = "Servo ports: no settings",
    hint = "Tap a port = settings",
    unsent = "not sent",
  },
}

---------------------------------------------------------------------
-- State
---------------------------------------------------------------------
local W, H
local C = {}
local lang = "en"
local buttons = {}
local exitReq = false
local screen = "main"
local toast, toastUntil = nil, 0
local maxSrc = 0
local modelName = ""
local L                        -- box layout
local box = 1                  -- 1 = master, 2 = slave
local sel = 1                  -- port in the editor
local sure = false             -- factory reset confirmation
local cfgs = {}                -- per box: { bat, flags, ports = { {8 values} x4 } }
local dirty = {}               -- per box: dirty[box][0] = global, [1..4] = ports
local tx                       -- running transmission
local cache                    -- drawn box (display list)
local sens = {}                -- telemetry field ids
local sensOk = false
local tel = { r = {}, rv = {}, blk = {}, ovl = {}, page = {}, im = {}, bk = {} }
local teachSpeed = 5           -- teach-in speed x10 %
local teachStage = "setup"     -- setup = choose the speed, run = box is teaching
local kp                       -- number keypad (nil = closed)
local teachSent = 0            -- confirms sent in this teach-in

local function T(k) return TXT[lang][k] or k end

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
local function F(v) return math.floor(v + 0.5) end
local function rect(x, y, w, h, c) lcd.drawFilledRectangle(F(x), F(y), F(w), F(h), c) end
local function text(x, y, s, fl) lcd.drawText(F(x), F(y), s, fl or 0) end
local function toastMsg(s, t) toast = s; toastUntil = getTime() + (t or 300) end
local function addBtn(x, y, w, h, fn) buttons[#buttons + 1] = { x = x, y = y, w = w, h = h, fn = fn } end

local function button(x, y, w, h, label, fn, style, small)
  local bg, fg = C.btn, C.white
  if style == "primary" then bg, fg = C.accent, C.black
  elseif style == "on" then bg, fg = C.on, C.black
  elseif style == "danger" then bg, fg = C.danger, C.white
  elseif style == "off" then bg, fg = C.btnOff, C.text end
  rect(x, y, w, h, bg)
  local fsz = small and SMLSIZE or 0
  local th = small and 7 or 9
  text(x + w / 2, y + h / 2 - th, label, CENTER + fsz + fg)
  if fn then addBtn(x, y, w, h, fn) end
end

local function band(a, b) return bit32.band(a, b) end
local function rshift(a, n) return bit32.rshift(a, n) end
local function detOf(p) return band(rshift(p[10], 2), 3) end
local function setDet(p, d) p[10] = bit32.bor(band(p[10], 0xF3), d * 4) end
local function unlearnP(p) p[10] = band(p[10], 0xFC) end

local openTeach, openTeachSetup -- defined below

-- +/- acceleration: repeated taps on the same button get bigger steps
local accKey, accT, accN = nil, 0, 0
local function accel(key)
  local now = getTime()
  if key == accKey and now - accT < 60 then accN = accN + 1 else accN = 0 end
  accKey, accT = key, now
  if accN >= 12 then return 10 elseif accN >= 5 then return 5 end
  return 1
end

local function modeColor(m)
  if m == M_CRAWL then return C.accent
  elseif m == M_END then return C.danger
  elseif m == M_LIGHT then return C.on end
  return C.btn
end

---------------------------------------------------------------------
-- Config file (language + settings of every model and box)
---------------------------------------------------------------------
local function newCfg()
  local c = { bat = 0, flags = 1, ports = {} }
  for i = 1, 4 do
    c.ports[i] = {}
    for k = 1, NP do c.ports[i][k] = DEFAULT_PORT[k] end
  end
  return c
end

local function toHex(c)
  local t = { string.format("%02X%02X", c.bat, c.flags) }
  for i = 1, 4 do
    for k = 1, NP do t[#t + 1] = string.format("%02X", c.ports[i][k]) end
  end
  return table.concat(t)
end

-- 84 hex = 10 bytes per port (1.2+), 68 hex = old 8 bytes per port (1.0/1.1)
local function fromHex(s)
  if #s < 68 then return nil end
  local n = (#s >= 84) and NP or 8
  local function b(i) return tonumber(string.sub(s, i * 2 + 1, i * 2 + 2), 16) or 0 end
  local c = newCfg()
  c.bat, c.flags = b(0), b(1)
  for i = 1, 4 do
    local p = c.ports[i]
    for k = 1, n do p[k] = b(1 + (i - 1) * n + k) end
    if n == 8 and p[1] == M_END then                 -- old: x0.1 A, one limit
      p[7] = math.min(255, p[7] * 10); p[9] = p[7]; p[10] = 0
    end
  end
  return c
end

local all = {}                 -- lines of other models, kept unchanged

local function sharedLang()
  local f = io.open(LANG_FILE, "r")
  if not f then return nil end
  local l = string.match(io.read(f, 64) or "", "lang=(%a%a)")
  io.close(f)
  if l == "de" or l == "en" then return l end
end

local function loadCfg()
  local hasLang = false
  local f = io.open(CFG_FILE, "r")
  if f then
    local s = io.read(f, 16384) or ""
    io.close(f)
    for line in string.gmatch(s, "[^\r\n]+") do
      local l = string.match(line, "^lang=(%a+)")
      if l == "de" or l == "en" then lang = l; hasLang = true end
      local m, b, hex = string.match(line, "^m:(.-)#(%d)=(%x+)$")
      if m then
        if m == modelName then cfgs[tonumber(b)] = fromHex(hex)
        else all[#all + 1] = line end
      end
    end
  end
  local sl = sharedLang()
  if sl then lang = sl; hasLang = true end
  if not hasLang and getGeneralSettings then
    local ok, gs = pcall(getGeneralSettings)
    if ok and gs and type(gs.language) == "string" and
       string.lower(string.sub(gs.language, 1, 2)) == "de" then lang = "de" end
  end
  for b = 1, 2 do
    cfgs[b] = cfgs[b] or newCfg()
    dirty[b] = { [0] = false, false, false, false, false }
  end
end

local function saveCfg()
  local f = io.open(CFG_FILE, "w")
  if not f then return end
  io.write(f, "lang=" .. lang .. "\n")
  for _, line in ipairs(all) do io.write(f, line .. "\n") end
  for b = 1, 2 do io.write(f, "m:" .. modelName .. "#" .. b .. "=" .. toHex(cfgs[b]) .. "\n") end
  io.close(f)
  local lf = io.open(LANG_FILE, "w")
  if lf then io.write(lf, "lang=" .. lang .. "\n"); io.close(lf) end
end

---------------------------------------------------------------------
-- Telemetry: found by type and order, not by name
--   1 voltage (battery), 7 currents (P1-P4, Ext, BEC, Hdr), 2 raw (state, info)
--   Sensors named Batt, P1..P4, Ext, BEC, Hdr, BxSt, BxIn are used first.
---------------------------------------------------------------------
local SN = { "Batt", "P1", "P2", "P3", "P4", "Ext", "BEC", "Hdr", "BxSt", "BxIn" }

local function fid(name)
  local f = getFieldInfo(name)
  return f and f.id
end

-- EdgeTX finds a sensor by name, and with equal names (7x "Curr", 2x "RPM") always the first one.
-- So the sensors are read by their slot: source id = first telemetry source + 3 * slot.
local telBase                  -- source id of slot 0

local function slotId(slot)
  if telBase then return telBase + 3 * slot end
  local f = getFieldInfo("telem" .. (slot + 1))   -- newer EdgeTX: telemetry source by number
  return f and f.id
end

local function findSensors()
  sens = {}
  telBase = nil
  local list = {}
  for i = 0, 59 do
    local s = model.getSensor(i)
    if s and s.name and s.name ~= "" then
      s.slot = i
      list[#list + 1] = s
    end
  end
  -- base id from a sensor with a unique name (works on every EdgeTX version)
  local count = {}
  for _, s in ipairs(list) do count[s.name] = (count[s.name] or 0) + 1 end
  for _, s in ipairs(list) do
    if count[s.name] == 1 then
      local id = fid(s.name)
      if id then telBase = id - 3 * s.slot; break end
    end
  end

  -- 1) own names (Batt, P1 ...), only if all of them exist once
  local byName = true
  for _, n in ipairs(SN) do
    if count[n] ~= 1 then byName = false end
  end
  if byName then
    for i, n in ipairs(SN) do sens[i] = fid(n) end
  else
    -- 2) by type and order: 7 currents, the voltage before them, 2 raw values after them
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
  sensOk = sens[1] ~= nil and sens[2] ~= nil and sens[9] ~= nil
end

local function val(i)
  local id = sens[i]
  if not id then return nil end
  return getValue(id)
end

local function telActive()
  return box == 1 and sensOk and getRSSI and getRSSI() > 0
end

local function boxState()
  local v = val(9)
  if not v then return nil end
  return F(v)
end

local function protoV2()
  local st = boxState()
  return st ~= nil and band(st, 0x4000) ~= 0
end

local function readInfo()
  local v = val(10)
  if not v then return end
  v = F(v)
  if not protoV2() then                              -- firmware 0.3
    local p = band(rshift(v, 13), 3) + 1
    tel.r[p] = band(v, 2047)
    tel.rv[p] = tel.r[p] > 0
    tel.blk[p] = band(v, 4096) ~= 0
    tel.ovl[p] = band(v, 2048) ~= 0
    return
  end
  local pg = band(rshift(v, 12), 7)
  local d = band(v, 4095)
  tel.page[pg] = d
  if pg == 5 then
    local p = band(rshift(d, 10), 3) + 1
    if band(d, 512) == 0 then
      tel.im[p] = band(d, 511)                      -- live: current x0.01 A, or load % ("Last" ports)
    else
      tel.bk[p] = { band(rshift(d, 7), 3), band(d, 127) }   -- last stop: reason, value
    end
  end
  if pg < 4 then
    local p = pg + 1
    tel.blk[p] = band(d, 2048) ~= 0
    tel.ovl[p] = band(d, 1024) ~= 0
    tel.rv[p] = band(d, 512) ~= 0
    tel.r[p] = band(d, 511)
  end
end

-- teach-in state from telemetry: state, port, run, result
local function teachInfo()
  local d = tel.page[4]
  if not d then return nil end
  return band(d, 7), band(rshift(d, 3), 3) + 1, band(rshift(d, 5), 7), band(rshift(d, 8), 15)
end

---------------------------------------------------------------------
-- Sending (REPLACE mix on CH14)
---------------------------------------------------------------------
local function removeTemp()
  for i = model.getMixesCount(DATA_CH0) - 1, 0, -1 do
    local m = model.getMix(DATA_CH0, i)
    if m and m.name == TEMP_MIX then model.deleteMix(DATA_CH0, i) end
  end
end

local function setData(w)
  removeTemp()
  if w then
    model.insertMix(DATA_CH0, model.getMixesCount(DATA_CH0), {
      name = TEMP_MIX, source = maxSrc, weight = w, multiplex = 2,   -- 2 = REPLACE
    })
  end
end

local function crc8(d)
  local c = 0
  for _, b in ipairs(d) do
    c = bit32.bxor(c, b)
    for _ = 1, 8 do
      if band(c, 0x80) ~= 0 then c = band(bit32.bxor(bit32.lshift(c, 1), 0x07), 0xFF)
      else c = band(bit32.lshift(c, 1), 0xFF) end
    end
  end
  return c
end

-- packet -> list of weights: start sequence + 2 symbols per byte
local function symbols(bytes)
  local s = { -100, 100, -100, 100 }
  local par = 0
  for _, b in ipairs(bytes) do
    for _, n in ipairs({ rshift(b, 4), band(b, 15) }) do
      s[#s + 1] = LEVEL[n * 2 + par]
      par = 1 - par
    end
  end
  return s
end

local function packet(typ, payload)
  local b = { 0xB0 + (box - 1) * 8 + typ }
  for _, v in ipairs(payload) do b[#b + 1] = band(v, 0xFF) end
  b[#b + 1] = crc8(b)
  return { typ = typ, syms = symbols(b) }
end

local function globalPacket() local c = cfgs[box]; return packet(PT_GLOBAL, { c.bat, c.flags, 0, 0 }) end
local function portPacket(i)
  local p = cfgs[box].ports[i]
  local b = {}
  for k = 1, NP do b[k] = p[k] end
  return packet(i, b)
end

local function txStart(list, noAck)
  if tx then return end
  local st = (not noAck) and telActive() and boxState()
  tx = { list = list, pi = 1, si = 0, nextT = 0, phase = "sym", box = box,
         ack0 = st and band(rshift(st, 8), 15) }
  local n = 0
  for _, p in ipairs(list) do n = n + #p.syms end
  tx.total, tx.done = n, 0
  tx.noAck = noAck
end

local function txFinish(msg)
  setData(nil)
  if msg then toastMsg(msg, 400) end
  tx = nil
end

local function txUpdate()
  if not tx then return end
  local now = getTime()
  if tx.phase == "ack" then
    local st = telActive() and boxState()
    local got = st and (band(rshift(st, 8), 15) - tx.ack0) % 16
    if got and got >= #tx.list then
      txFinish(T("acked"))
    elseif now >= tx.nextT then
      if got and got > 0 then txFinish(string.format(T("partAck"), got, #tx.list))
      else txFinish(T("noAck")) end
    end
    return
  end
  if now < tx.nextT then return end
  local p = tx.list[tx.pi]
  if tx.phase == "sym" then
    tx.si = tx.si + 1
    if tx.si > #p.syms then
      setData(nil)                          -- back to the normal channel value
      if p.typ <= 4 then dirty[tx.box][p.typ] = false end   -- 0 = global, 1-4 = ports
      tx.phase = "gap"
      tx.nextT = now + GAP
    else
      setData(p.syms[tx.si])
      tx.done = tx.done + 1
      tx.nextT = now + HOLD
    end
  else
    tx.pi = tx.pi + 1
    if tx.pi > #tx.list then
      if tx.noAck then
        txFinish()
      elseif tx.ack0 then
        tx.phase = "ack"
        tx.nextT = now + ACK_WAIT
      else
        txFinish(T("noAck"))
      end
    else
      tx.phase, tx.si = "sym", 0
    end
  end
end

local function sendAll()
  local l = { globalPacket() }
  for i = 1, 4 do l[#l + 1] = portPacket(i) end
  txStart(l)
end

local function changed(i)
  dirty[box][i] = true
  saveCfg()
end

---------------------------------------------------------------------
-- Shared UI parts (same look as PortFinder)
---------------------------------------------------------------------
local function closeButton()
  local bw = 48
  local x = W - bw
  rect(x, 0, bw, 38, C.danger)
  local cx, cy, s = x + bw / 2, 19, 8
  for o = -1, 1 do
    lcd.drawLine(F(cx - s + o), F(cy - s), F(cx + s + o), F(cy + s), SOLID, C.white)
    lcd.drawLine(F(cx - s + o), F(cy + s), F(cx + s + o), F(cy - s), SOLID, C.white)
  end
  addBtn(x, 0, bw, 38, function() exitReq = true end)
end

local function titleBar(title, backFn)
  rect(0, 0, W, 38, C.bar)
  local tx0 = 12
  if backFn then
    button(0, 0, 44, 38, "<", backFn)
    tx0 = 54
  end
  if title then text(tx0, 9, title, C.white) end
  closeButton()
end

local function drawToast(y)
  if toast and getTime() < toastUntil then
    local w = math.min(W - 20, 420)
    rect(W / 2 - w / 2, y, w, 26, C.toast)
    text(W / 2, y + 5, toast, CENTER + SMLSIZE + C.black)
  end
end

-- master / slave switch in the title bar
local function boxSwitch()
  local bw = 74
  local x = W - 48 - 8 - bw * 2
  button(x, 5, bw, 28, T("master"), function() if not tx then box = 1 end end, box == 1 and "on" or "off", true)
  button(x + bw, 5, bw, 28, T("slave"), function() if not tx then box = 2 end end, box == 2 and "on" or "off", true)
end

-- transmission progress (bottom bar)
local function drawTx(by)
  local pct = tx.total > 0 and math.floor(tx.done * 100 / tx.total) or 0
  local p = tx.list[math.min(tx.pi, #tx.list)]
  local what
  if tx.phase == "ack" then what = T("waitAck")
  elseif p.typ == PT_GLOBAL then what = T("sending") .. ": " .. T("general")
  elseif p.typ == PT_CONFIRM then what = T("sending") .. ": " .. T("reached")
  elseif p.typ == PT_CMD then what = T("sending") .. " ..."
  else what = T("sending") .. ": " .. T("portT") .. " " .. p.typ end
  text(10, by + 6, what .. "  (" .. math.min(tx.pi, #tx.list) .. "/" .. #tx.list .. ")", C.white)
  local bw = W - 140
  rect(10, by + 32, bw, 12, C.btnOff)
  rect(10, by + 32, bw * pct / 100, 12, C.accent)
  button(W - 120, by + 7, 112, 40, T("cancel"), function() txFinish(T("canceled")) end, "danger")
end

---------------------------------------------------------------------
-- Box drawing (layout of PortFinder, cached as display list)
---------------------------------------------------------------------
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
    local w = math.max(2, PX(px + s) - a)
    lcd.drawFilledRectangle(a, b, w, w, c)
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
for _, n in ipairs({ "drawFilledRectangle", "drawRectangle", "drawLine",
                     "drawFilledCircle", "drawCircle", "drawText" }) do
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

-- built in two frames (box, then ports) so one frame never does too much
local function buildCache(x0, y0, bw)
  local key = F(x0) .. ":" .. F(y0) .. ":" .. F(bw)
  if not cache or cache.key ~= key then cache = { key = key, ports = {} } end
  if cache.done then return true end
  local g = makeG(x0, y0, bw)
  if not cache.base then
    cache.base = record(L.draw, g)
    return false
  end
  for _, p in ipairs(L.ports) do
    local h = p.hit
    local hx, hy = g.PX(h[1]), g.PY(h[2])
    local e = { p = p, hx = hx, hy = hy, hw = g.PX(h[3]) - hx, hh = g.PY(h[4]) - hy }
    if L.drawPort then e.draw = record(L.drawPort, g, p, false) end
    if p.num then
      e.nx = g.PX(p.num[1]) + (p.dx or 0)
      e.ny = g.PY(p.num[2]) - (p.dy or 7)
      e.flags = ((p.align == "left") and 0 or CENTER) + SMLSIZE
    end
    cache.ports[#cache.ports + 1] = e
  end
  cache.done = true
  return true
end

---------------------------------------------------------------------
-- Values for the display
---------------------------------------------------------------------
local function amps(i) local v = telActive() and val(1 + i); return v end
local function volts() return telActive() and val(1) end

local function fmtA(a) return a and string.format("%.2f A", a) or "-- A" end
local function fmtW(a, u)
  if not a or not u then return "-- W" end
  return string.format("%.1f W", a * u)
end

local function chOf(port) return port + (box - 1) * 8 end

---------------------------------------------------------------------
-- Main screen
---------------------------------------------------------------------
local function openPort(i)
  if tx then return end
  sel = i
  screen = "port"
end

local function drawBoxArea(top, bottom)
  local avH = bottom - top - 20
  local ratio = L.w / L.h
  local bw = math.min(avH * ratio, W * 0.56)
  local bh = bw / ratio
  local x0, y0 = 10, top + 18 + (avH - bh) / 2
  text(x0 + bw / 2, y0 - 17, string.upper(box == 1 and T("master") or T("slave")) ..
       "  (CH" .. chOf(1) .. "-" .. chOf(8) .. ")", CENTER + SMLSIZE + C.text)
  if not buildCache(x0, y0, bw) then return x0 + bw end
  replay(cache.base)
  local c = cfgs[box]
  local pulse = (math.floor(getTime() / 25) % 2 == 0)
  for _, e in ipairs(cache.ports) do
    local p = e.p
    if e.draw then replay(e.draw) end
    if p.kind == "pf" then
      local i = p.ch
      local m = c.ports[i][1]
      if e.nx then
        text(e.nx, e.ny, tostring(chOf(i)), e.flags + C.white)
        local s = T("modeS")[m]
        local tw = #s * 6 + 6
        rect(e.nx - tw / 2, e.ny + 17, tw, 14, modeColor(m))
        text(e.nx, e.ny + 17, s, CENTER + SMLSIZE + ((m == M_NORMAL or m == M_END) and C.white or C.black))
      end
      if dirty[box][i] then
        lcd.drawRectangle(e.hx, e.hy, e.hw, e.hh, pulse and C.accent or C.accentDim, 2)
      end
      addBtn(e.hx, e.hy, e.hw, e.hh, function() openPort(i) end)
    else
      if e.nx then text(e.nx, e.ny, tostring(chOf(p.ch)), e.flags + C.white) end
      addBtn(e.hx, e.hy, e.hw, e.hh, function() toastMsg(T("servoInfo")) end)
    end
  end
  return x0 + bw
end

local function drawPanel(x, top, bottom)
  local w = W - x - 8
  local c = cfgs[box]
  local u = volts()
  local headH, footH = 26, 20
  local rh = math.floor((bottom - top - headH - footH - 4) / 4)
  local y = top + 4

  -- battery + total
  local tot = 0
  local any = false
  for i = 1, 7 do
    local a = amps(i)
    if a then tot = tot + a; any = true end
  end
  text(x, y, T("battery") .. " " .. (u and string.format("%.2f V", u) or "-- V"), C.white)
  text(x + w, y + 2, T("total") .. " " .. ((any and u) and string.format("%.1f W", tot * u) or "-- W"),
       RIGHT + SMLSIZE + C.text)
  y = y + headH

  -- motor ports
  for i = 1, 4 do
    local m = c.ports[i][1]
    rect(x, y, w, rh - 4, C.bar)
    rect(x, y, 6, rh - 4, modeColor(m))
    local a = amps(i)
    local s2 = fmtA(a) .. "   " .. fmtW(a, u)
    if box == 1 and tel.blk[i] then s2 = T("blocked") .. "!  " .. s2 end
    if box == 1 and tel.ovl[i] then s2 = T("overload") .. "!  " .. s2 end
    if dirty[box][i] then s2 = T("unsent") end
    local c2 = SMLSIZE + (dirty[box][i] and C.accent or C.text)
    if rh >= 40 then
      text(x + 12, y + 3, "P" .. i .. "  " .. T("mode")[m], C.white)
      text(x + 12, y + rh - 20, s2, c2)
    else                                           -- small displays: one line
      text(x + 12, y + (rh - 4) / 2 - 7, "P" .. i .. " " .. T("mode")[m], SMLSIZE + C.white)
      if not dirty[box][i] then s2 = fmtA(a) end
      text(x + w - 4, y + (rh - 4) / 2 - 7, s2, RIGHT + c2)
    end
    addBtn(x, y, w, rh - 4, function() openPort(i) end)
    y = y + rh
  end

  -- other rails
  local a5, a6, a7 = amps(5), amps(6), amps(7)
  local function s(a) return a and string.format("%.2f", a) or "--" end
  text(x, y + 2, "Ext " .. s(a5) .. "   BEC " .. s(a6) .. "   Hdr " .. s(a7) .. " A", SMLSIZE + C.text)
end

local function syncText()
  for i = 0, 4 do if dirty[box][i] then return T("notSynced"), C.accent end end
  if box == 2 then return T("telSlave"), C.text end
  if not telActive() then return T("telNone"), C.text end
  local st = boxState()
  if st and band(st, 0x4000) == 0 then return T("oldFw"), C.warn end
  if st then
    for i = 1, 4 do
      if band(rshift(st, (i - 1) * 2), 3) ~= cfgs[box].ports[i][1] then return T("diff"), C.warn end
    end
  end
  return T("telOk") .. "  ·  " .. T("synced"), C.live
end

local function drawMain()
  lcd.clear(C.bg)
  titleBar(nil)
  text(12, 2, APP_NAME .. " " .. VERSION, C.white)
  text(12, 21, CREDIT, SMLSIZE + C.text)
  boxSwitch()
  local by = H - 54
  local right = drawBoxArea(38, by)
  drawPanel(right + 10, 42, by)

  rect(0, by, W, 54, C.bar)
  if tx then
    drawTx(by)
  else
    local st, col = syncText()
    text(10, by + 6, st, SMLSIZE + col)
    text(10, by + 28, T("hint"), SMLSIZE + C.text)
    button(W - 252, by + 7, 110, 40, T("general"), function() sure = false; screen = "global" end)
    button(W - 134, by + 7, 126, 40, T("sendAll"), sendAll, "primary")
  end
  drawToast(by - 30)
end

---------------------------------------------------------------------
-- Port editor
---------------------------------------------------------------------
local function fmtS(v) return string.format("%.1f s", v / 10) end

-- one value cell: label, [-] value [+]
-- number keypad: ed = { label, get, set, scale, dec, lo, hi, unit }
local function openKeypad(ed)
  kp = { ed = ed, s = "" }
end

local function kpApply()
  local ed = kp.ed
  local v = tonumber((string.gsub(kp.s, ",", ".")))
  kp = nil
  if not v then return end
  local raw = math.floor(v * ed.scale + 0.5)
  raw = math.max(ed.lo, math.min(ed.hi, raw))
  ed.set(raw)
end

local function drawKeypad()
  local ed = kp.ed
  rect(0, 0, W, H, C.bg)
  titleBar(T("input") .. ": " .. ed.label, function() kp = nil end)
  local fmt = "%." .. ed.dec .. "f"
  local lo, hi = ed.lo / ed.scale, ed.hi / ed.scale
  local cur = (kp.s ~= "" and kp.s or string.format(fmt, ed.get() / ed.scale))
  local ky = 40
  rect(10, ky, W - 20, 40, C.bar)
  text(W / 2, ky + 9, cur .. " " .. ed.unit, CENTER + (kp.s ~= "" and C.white or C.text) + MIDSIZE)
  text(W / 2, ky + 44, T("range") .. " " .. string.format(fmt, lo) .. " - " .. string.format(fmt, hi) .. " " .. ed.unit,
       CENTER + SMLSIZE + C.text)
  local gy = ky + 62
  local rows = 4
  local gw = (W - 20 - 3 * 6) / 4
  local gh = math.floor((H - gy - 8 - (rows - 1) * 6) / rows)
  local keys = { "7", "8", "9", "<", "4", "5", "6", "C", "1", "2", "3", "", "0", ",", "", "" }
  for i, k in ipairs(keys) do
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    local x, yy = 10 + col * (gw + 6), gy + row * (gh + 6)
    if k ~= "" and not (k == "," and ed.dec == 0) then
      button(x, yy, gw, gh, k, function()
        if k == "<" then kp.s = string.sub(kp.s, 1, -2)
        elseif k == "C" then kp.s = ""
        elseif k == "," then if not string.find(kp.s, ",", 1, true) then kp.s = (kp.s == "" and "0" or kp.s) .. "," end
        elseif #kp.s < 6 then kp.s = kp.s .. k end
      end, (k == "<" or k == "C") and "off" or nil)
    end
  end
  -- OK spans the two right cells of the last two rows
  local x = 10 + 3 * (gw + 6)
  button(x, gy + 2 * (gh + 6), gw, 2 * gh + 6, T("ok"), function() kpApply() end, "primary")
  button(10 + 2 * (gw + 6), gy + 3 * (gh + 6), gw, gh, T("cancel"), function() kp = nil end, "danger", true)
end

local function cell(x, y, w, h, label, shown, onMinus, onPlus, ed)
  if ed then addBtn(x, y, w, h, function() openKeypad(ed) end) end   -- tap on the value = keypad
  rect(x, y, w, h, C.bar)
  if h < 38 then                                   -- small displays: one line
    local bs = h - 6
    local bwid = bs + 8
    local px = x + w - bwid - 3
    local mx = x + F(w * 0.45)
    text(x + 6, y + h / 2 - 7, label, SMLSIZE + C.text)
    button(mx, y + 3, bwid, bs, "-", onMinus, nil, true)
    button(px, y + 3, bwid, bs, "+", onPlus, nil, true)
    text((mx + bwid + px) / 2, y + h / 2 - 8, shown, CENTER + C.white)
    return
  end
  text(x + 8, y + 3, label, SMLSIZE + C.text)
  local bs = h - 22
  local by = y + 19
  button(x + 6, by, bs + 10, bs, "-", onMinus, nil, true)
  button(x + w - bs - 16, by, bs + 10, bs, "+", onPlus, nil, true)
  text(x + w / 2, by + bs / 2 - 9, shown, CENTER + C.white)
end

-- toggle / choice cell: tap cycles
local function choiceCell(x, y, w, h, label, shown, onTap, style)
  rect(x, y, w, h, C.bar)
  if h < 38 then                                   -- small displays: one line
    local mx = x + F(w * 0.45)
    text(x + 6, y + h / 2 - 7, label, SMLSIZE + C.text)
    button(mx, y + 3, x + w - 3 - mx, h - 6, shown, onTap, style or "on", true)
    return
  end
  text(x + 8, y + 3, label, SMLSIZE + C.text)
  local bs = h - 22
  button(x + 6, y + 19, w - 12, bs, shown, onTap, style or "on", true)
end

local function drawPort()
  lcd.clear(C.bg)
  local c = cfgs[box]
  local p = c.ports[sel]
  local function set(k, v)
    if p[k] ~= v then p[k] = v; changed(sel) end
  end
  local function ed(k, label, scale, dec, lo, hi, unit, after)
    return { label = label, scale = scale, dec = dec, lo = lo, hi = hi, unit = unit,
             get = function() return p[k] end,
             set = function(v) set(k, v); if after then after() end end }
  end
  local function adj(k, d, lo, hi)
    return function() set(k, math.max(lo, math.min(hi, p[k] + d * accel(k * 100 + (d > 0 and 1 or 0))))) end
  end

  titleBar(T("portT") .. " " .. sel .. "  ·  CH" .. chOf(sel), function() screen = "main" end)

  -- mode buttons
  local my = 44
  local mh = H < 300 and 30 or 36
  local bw = (W - 20 - 18) / 4
  for m = 0, 3 do
    button(10 + m * (bw + 6), my, bw, mh, T("mode")[m], function()
      if p[1] ~= m then
        p[1] = m
        p[7], p[8], p[9], p[10] = MODE_P[m][1], MODE_P[m][2], MODE_P[m][3], MODE_P[m][4]
        changed(sel)
      end
    end, p[1] == m and "primary" or "off")
  end

  -- parameter grid (2 columns)
  local top = my + mh + 8
  local by = H - 54
  local cw = (W - 30) / 2
  local cells = {}
  local m = p[1]
  if m == M_LIGHT then
    cells[#cells + 1] = { "num", T("bright"), p[7] .. " %", adj(7, -5, 5, 100), adj(7, 5, 5, 100), ed(7, T("bright"), 1, 0, 5, 100, "%") }
    cells[#cells + 1] = { "choice", T("pat"), T("pattern")[p[8]], function() set(8, (p[8] + 1) % 4) end }
  else
    cells[#cells + 1] = { "num", T("start"), p[5] .. " %", adj(5, -5, 0, 60), adj(5, 5, 0, 60), ed(5, T("start"), 1, 0, 0, 60, "%") }
    cells[#cells + 1] = { "num", T("max"), p[6] .. " %", adj(6, -5, 10, 100), adj(6, 5, 10, 100), ed(6, T("max"), 1, 0, 10, 100, "%") }
    cells[#cells + 1] = { "num", T("rampUp"), fmtS(p[3]), adj(3, -2, 0, 50), adj(3, 2, 0, 50), ed(3, T("rampUp"), 10, 1, 0, 50, "s") }
    cells[#cells + 1] = { "num", T("rampDown"), fmtS(p[4]), adj(4, -2, 0, 50), adj(4, 2, 0, 50), ed(4, T("rampDown"), 10, 1, 0, 50, "s") }
    local br = band(p[2], 1) ~= 0
    cells[#cells + 1] = { "choice", T("neutral"), br and T("brake") or T("coast"),
                          function() set(2, br and band(p[2], 0xFE) or bit32.bor(p[2], 1)) end, br and "primary" or "on" }
    if m == M_CRAWL then
      cells[#cells + 1] = { "num", T("gain"), p[7] .. " %", adj(7, -10, 0, 100), adj(7, 10, 0, 100), ed(7, T("gain"), 1, 0, 0, 100, "%") }
    elseif m == M_END then
      local det = detOf(p)
      local isLoad = (det == DET_LOAD)
      local hi = isLoad and 100 or 255
      local function setL(k, d)   -- manual change: no longer "learned"
        return function()
          set(k, math.max(5, math.min(hi, p[k] + d * accel(k * 100 + (d > 0 and 1 or 0)))))
          unlearnP(p)
        end
      end
      local lt = band(p[10], P4_LEARNED) ~= 0 and " *" or ""
      local function unlearn() unlearnP(p) end
      local function fmtL(v) return isLoad and (v .. " %") or string.format("%.2f A", v / 100) end
      cells[#cells + 1] = { "num", T("time"), string.format("%.2f s", p[8] * 0.05), adj(8, -1, 1, 40), adj(8, 1, 1, 40), ed(8, T("time"), 20, 2, 1, 40, "s") }
      cells[#cells + 1] = { "num", (isLoad and T("loadFwd") or T("curFwd")) .. lt, fmtL(p[7]), setL(7, -1), setL(7, 1),
                            isLoad and ed(7, T("loadFwd"), 1, 0, 5, 100, "%", unlearn) or ed(7, T("curFwd"), 100, 2, 5, 255, "A", unlearn) }
      cells[#cells + 1] = { "num", (isLoad and T("loadRev") or T("curRev")) .. lt, fmtL(p[9]), setL(9, -1), setL(9, 1),
                            isLoad and ed(9, T("loadRev"), 1, 0, 5, 100, "%", unlearn) or ed(9, T("curRev"), 100, 2, 5, 255, "A", unlearn) }
      cells[#cells + 1] = { "choice", T("det"), T("detN")[det], function()
        local nd = (det + 1) % 3
        setDet(p, nd)
        unlearnP(p)
        if nd == DET_LOAD then p[7], p[9] = 75, 75
        elseif det == DET_LOAD then p[7], p[9] = 50, 50 end
        changed(sel)
      end, det == DET_CUR and "on" or "primary" }
      local coast = band(p[10], P4_COAST) ~= 0
      cells[#cells + 1] = { "choice", T("pwm"), coast and T("pwmCoast") or T("pwmBrake"), function()
        p[10] = coast and band(p[10], 0xEF) or bit32.bor(p[10], P4_COAST)
        changed(sel)
      end, coast and "on" or "primary" }
    end
  end
  local rows = math.max(4, math.ceil(#cells / 2))
  local gh = math.floor((by - top - 4) / rows)
  for k, e in ipairs(cells) do
    local col = (k - 1) % 2
    local row = math.floor((k - 1) / 2)
    local x = 10 + col * (cw + 10)
    local y = top + row * gh
    if e[1] == "num" then cell(x, y, cw, gh - 6, e[2], e[3], e[4], e[5], e[6])
    else choiceCell(x, y, cw, gh - 6, e[2], e[3], e[4], e[5]) end
  end
  if m == M_LIGHT then
    text(W / 2, top + gh + 10, T("lightHint"), CENTER + SMLSIZE + C.text)
  end

  -- bottom bar: live values + send
  rect(0, by, W, 54, C.bar)
  if tx then
    drawTx(by)
  else
    local u = volts()
    local a = amps(sel)
    local l1 = fmtA(a) .. "   " .. fmtW(a, u)
    if box == 1 and telActive() then
      if m == M_END then
        local v = tel.im[sel]
        if detOf(p) == DET_LOAD then
          l1 = T("load") .. " " .. ((v and v ~= 511) and (v .. " %") or "-- %")
        else
          l1 = T("motor") .. " " .. (v and string.format("%.2f A", v / 100) or "-- A")
        end
      elseif m == M_CRAWL then
        l1 = fmtA(a)
      end
      if m == M_CRAWL or m == M_END then
        local r = tel.r[sel]
        local rs = T("noMotor")
        if r == 511 then
          rs = T("rWait")
        elseif r and r > 0 then
          rs = string.format("%.1f Ohm", r / 10) .. (tel.rv[sel] and "" or " (" .. T("rUnsure") .. ")")
        end
        l1 = l1 .. "   " .. T("rOhm") .. " " .. rs
        if r == 511 then l1 = T("rOhm") .. " " .. rs end
      end
      if tel.blk[sel] then l1 = l1 .. "   " .. T("blocked") .. "!" end
      if tel.ovl[sel] then l1 = l1 .. "   " .. T("overload") .. "!" end
    end
    text(10, by + 6, l1, C.white)
    local l2, c2 = dirty[box][sel] and T("unsent") or T("synced"), dirty[box][sel] and C.accent or C.text
    if m == M_END and not dirty[box][sel] then
      local bk = tel.bk[sel]
      if bk and bk[1] > 0 then
        local v = (bk[1] == 1) and string.format("%.2f A", bk[2] * 0.02) or (bk[2] .. " %")
        l2, c2 = T("lastStop") .. ": " .. T("bkN")[bk[1]] .. " " .. v, C.live
      end
      if band(p[10], P4_COAST) ~= 0 then
        l2, c2 = (detOf(p) == DET_LOAD) and T("loadCoast") or T("coastWarn"), C.warn
      end
    end
    text(10, by + 30, l2, SMLSIZE + c2)
    button(W - 134, by + 7, 126, 40, T("send"), function() txStart({ portPacket(sel) }) end, "primary")
    if m == M_END then
      button(W - 134 - 118, by + 7, 110, 40, T("teach"), function() openTeachSetup() end, nil, true)
    end
  end
  drawToast(by - 30)
end

---------------------------------------------------------------------
-- Teach-in of the end stop
---------------------------------------------------------------------
openTeach = function()
  if tx then return end
  local list = {}
  if dirty[box][sel] then list[#list + 1] = portPacket(sel) end   -- mode + max power first
  list[#list + 1] = packet(PT_CMD, { CMD_TEACH, (sel - 1) + teachSpeed * 4 })
  tel.page[4] = nil
  teachSent = 0
  teachStage = "run"
  screen = "teach"
  txStart(list, true)
end

openTeachSetup = function()
  if tx then return end
  teachStage = "setup"
  screen = "teach"
end

local function drawTeachSetup()
  lcd.clear(C.bg)
  titleBar(T("teachT") .. "  ·  " .. T("portT") .. " " .. sel, function() screen = "port" end)
  local y = 46
  local hint = T("teachHint3")
  local cut = string.find(hint, " ", math.floor(#hint / 2), true) or #hint
  text(10, y, string.sub(hint, 1, cut), SMLSIZE + C.text)
  text(10, y + 16, string.sub(hint, cut + 1), SMLSIZE + C.text)
  y = y + 42
  local ch = H < 300 and 44 or 56
  cell(10, y, W - 20, ch, T("speed"), (teachSpeed * 10) .. " %",
       function() teachSpeed = math.max(2, teachSpeed - 1) end,
       function() teachSpeed = math.min(10, teachSpeed + 1) end)
  text(10, y + ch + 6, T("speedHint"), SMLSIZE + C.text)
  text(10, y + ch + 22, T("stallHint"), SMLSIZE + C.text)
  local by = H - 54
  rect(0, by, W, 54, C.bar)
  button(W - 134, by + 7, 126, 40, T("startT"), function() openTeach() end, "primary")
  button(8, by + 7, 126, 40, T("cancel"), function() screen = "port" end, nil, true)
end

local function drawTeach()
  if teachStage == "setup" then return drawTeachSetup() end
  lcd.clear(C.bg)
  local p = cfgs[box].ports[sel]
  local st, port, run, res = teachInfo()
  local live = telActive() and protoV2() and st ~= nil and port == sel
  local function leave()
    if tx then return end
    if live and st >= 0 and st <= 3 then txStart({ packet(PT_CMD, { CMD_TEACH_ABORT, 0 }) }, true) end
    screen = "port"
  end
  titleBar(T("teachT") .. "  ·  " .. T("portT") .. " " .. sel, leave)
  local y = 44

  -- hint (two lines)
  local hint = T("teachHint")
  local cut = string.find(hint, " ", math.floor(#hint / 2), true) or #hint
  text(10, y, string.sub(hint, 1, cut), SMLSIZE + C.text)
  text(10, y + 16, string.sub(hint, cut + 1), SMLSIZE + C.text)
  text(10, y + 32, live and T("teachHint2") or T("noTelTeach"), SMLSIZE + (live and C.text or C.warn))
  y = y + 56

  -- state
  if live then
    local stTxt = T("tState")[st] or "?"
    if st == 5 and band(res, 8) ~= 0 then stTxt = stTxt .. " (" .. T("timeout") .. ")" end
    local col = (st == 4) and C.live or ((st == 5) and C.warn or C.white)
    text(10, y, stTxt, col)
    if st >= 1 and st <= 3 then
      local r = math.min(run, 3)
      text(W - 10, y, T("run") .. " " .. (r + 1) .. "/4  " .. ((r % 2 == 0) and T("fwd") or T("rev")),
           RIGHT + C.text)
      local i = tel.im[sel]
      if detOf(p) == DET_LOAD then
        text(10, y + 24, T("load") .. ": " .. ((i and i ~= 511) and (i .. " %") or "-- %"), C.white)
      else
        text(10, y + 24, T("motor") .. ": " .. (i and string.format("%.2f A", i / 100) or "-- A"), C.white)
      end
    end
    if st == 4 then
      local a, b = tel.page[6], tel.page[7]
      if a and b then
        local fw, rv = band(a, 255), band(b, 255)
        local tt = band(rshift(a, 8), 15) + band(rshift(b, 8), 15) * 16
        if band(p[10], P4_LEARNED) == 0 or p[7] ~= fw or p[9] ~= rv or p[8] ~= tt then
          p[7], p[9], p[8] = fw, rv, tt
          p[10] = bit32.bor(band(p[10], 0xFC), P4_LEARNED)
          saveCfg()
        end
        if detOf(p) == DET_LOAD then
          text(10, y + 24, string.format("%s %d %%   %s %d %%", T("fwd"), fw, T("rev"), rv), C.white)
        else
          text(10, y + 24, string.format("%s %.2f A   %s %.2f A", T("fwd"), fw / 100, T("rev"), rv / 100), C.white)
        end
      end
      local u = {}
      if band(res, 1) ~= 0 then u[#u + 1] = T("fwd") end
      if band(res, 2) ~= 0 then u[#u + 1] = T("rev") end
      if #u > 0 then text(10, y + 48, string.format(T("unsure"), table.concat(u, "/")), SMLSIZE + C.warn) end
    end
  else
    text(10, y, string.format("%d / 4", teachSent), C.white)
  end

  -- buttons
  local by = H - 54
  rect(0, by, W, 54, C.bar)
  if tx then
    drawTx(by)
  else
    local running = (not live) or (st <= 3)
    if running then
      button(8, by + 7, W - 8 - 150, 40, T("reached"), function()
        teachSent = teachSent + 1
        if not live and teachSent >= 4 then             -- without telemetry the box keeps the learned values
          p[10] = bit32.bor(p[10], P4_LEARNED + P4_KEEP)
          saveCfg()
        end
        txStart({ packet(PT_CONFIRM, {}) }, true)
      end, "primary")
      button(W - 134, by + 7, 126, 40, T("cancel"), function()
        txStart({ packet(PT_CMD, { CMD_TEACH_ABORT, 0 }) }, true)
        if not live then screen = "port" end
      end, "danger")
    else
      button(W - 134, by + 7, 126, 40, "OK", function() screen = "port" end, "primary")
      button(W - 134 - 140, by + 7, 132, 40, T("teach"), function() openTeachSetup() end, nil, true)
    end
  end
  drawToast(by - 30)
end

---------------------------------------------------------------------
-- General settings
---------------------------------------------------------------------
local function drawGlobal()
  lcd.clear(C.bg)
  local c = cfgs[box]
  titleBar(T("general") .. "  ·  " .. (box == 1 and T("master") or T("slave")), function() screen = "main" end)
  local y = 46
  local rh = 44

  text(10, y + 12, T("batType"), C.white)
  local bw = 84
  for b = 0, 2 do
    button(W - 10 - (3 - b) * (bw + 6) + 6, y + 4, bw, 34, T("bat")[b], function()
      if c.bat ~= b then c.bat = b; changed(0) end
    end, c.bat == b and "primary" or "off", true)
  end
  y = y + rh

  local soft = band(c.flags, 1) ~= 0
  text(10, y + 4, T("softLow"), C.white)
  text(10, y + 24, T("softHint"), SMLSIZE + C.text)
  button(W - 10 - 2 * (bw + 6) + 6, y + 4, bw, 34, T("on"), function()
    if not soft then c.flags = bit32.bor(c.flags, 1); changed(0) end end, soft and "primary" or "off", true)
  button(W - 10 - (bw + 6) + 6, y + 4, bw, 34, T("off"), function()
    if soft then c.flags = band(c.flags, 0xFE); changed(0) end end, (not soft) and "primary" or "off", true)
  y = y + rh

  text(10, y + 12, T("lang"), C.white)
  button(W - 10 - 2 * (bw + 6) + 6, y + 4, bw, 34, "Deutsch", function() lang = "de"; saveCfg() end,
         lang == "de" and "on" or "off", true)
  button(W - 10 - (bw + 6) + 6, y + 4, bw, 34, "English", function() lang = "en"; saveCfg() end,
         lang == "en" and "on" or "off", true)
  y = y + rh

  -- sensors
  local n = 0
  for i = 1, 10 do if sens[i] then n = n + 1 end end
  text(10, y + 6, T("sensors") .. ": " .. n .. "/10 " .. (sensOk and T("found") or T("missing")),
       SMLSIZE + (sensOk and C.text or C.warn))
  y = y + 26

  local by = H - 54
  rect(0, by, W, 54, C.bar)
  if tx then
    drawTx(by)
  else
    button(8, by + 7, 128, 40, T("measureR"), function()
      txStart({ packet(PT_CMD, { CMD_MEASURE_R, 0 }) }) end, nil, true)
    button(142, by + 7, 140, 40, sure and T("defaults") .. "?" or T("defaults"), function()
      if sure then
        sure = false
        cfgs[box] = newCfg()
        saveCfg()
        txStart({ packet(PT_CMD, { CMD_DEFAULTS, 0 }) })
      else
        sure = true
        toastMsg(T("sureDef"))
      end
    end, "danger", true)
    button(W - 134, by + 7, 126, 40, T("send"), function() txStart({ globalPacket() }) end, "primary")
  end
  drawToast(by - 30)
end

---------------------------------------------------------------------
-- Tool functions
---------------------------------------------------------------------
local function init()
  W, H = LCD_W, LCD_H
  local f = getFieldInfo("max")
  maxSrc = f and f.id or 0

  C.bg         = lcd.RGB(22, 24, 28)
  C.bar        = lcd.RGB(40, 44, 52)
  C.btn        = lcd.RGB(62, 68, 80)
  C.btnOff     = lcd.RGB(48, 52, 60)
  C.text       = lcd.RGB(170, 176, 188)
  C.white      = lcd.RGB(255, 255, 255)
  C.black      = lcd.RGB(0, 0, 0)
  C.accent     = lcd.RGB(255, 196, 0)
  C.accentDim  = lcd.RGB(180, 135, 0)
  C.on         = lcd.RGB(120, 210, 255)
  C.danger     = lcd.RGB(200, 50, 50)
  C.warn       = lcd.RGB(255, 170, 0)
  C.toast      = lcd.RGB(255, 220, 120)
  C.live       = lcd.RGB(120, 210, 255)

  local mi = model.getInfo and model.getInfo()
  modelName = (mi and mi.name) or ""
  loadCfg()

  for _, path in ipairs(LAYOUTS) do
    local chunk = loadScript(path)
    if chunk then
      local ok, l = pcall(chunk)
      if ok and type(l) == "table" and l.ports and l.draw then L = l; break end
    end
  end
  removeTemp()
  findSensors()
end

local lastFind = 0

local function run(event, touchState)
  if event == EVT_VIRTUAL_EXIT and kp then
    kp = nil
    event = 0
  end
  if event == EVT_VIRTUAL_EXIT then
    if screen == "teach" then
      if not tx then screen = "port" end
      event = 0
    elseif screen ~= "main" then
      screen = "main"
      event = 0
    elseif not tx then
      exitReq = true
    end
  end

  if event == EVT_TOUCH_TAP and touchState then
    local tx0, ty0 = touchState.x, touchState.y
    for i = #buttons, 1, -1 do
      local b = buttons[i]
      if tx0 >= b.x and tx0 <= b.x + b.w and ty0 >= b.y and ty0 <= b.y + b.h then
        b.fn()
        break
      end
    end
  end

  if exitReq then
    if tx then txFinish() end
    removeTemp()
    return 1
  end

  txUpdate()
  local now = getTime()
  if not sensOk and now - lastFind > 300 then        -- sensors discovered later
    lastFind = now
    findSensors()
  end
  if telActive() then readInfo() end

  buttons = {}
  if not L then
    lcd.clear(C.bg)
    titleBar(APP_NAME .. " " .. VERSION)
    text(W / 2, H / 2 - 20, "Layout rcboxmini.lua missing:", CENTER + C.white)
    text(W / 2, H / 2 + 4, DIR, CENTER + SMLSIZE + C.text)
  elseif kp then
    drawKeypad()
  elseif screen == "port" then
    drawPort()
  elseif screen == "global" then
    drawGlobal()
  elseif screen == "teach" then
    drawTeach()
  else
    drawMain()
  end
  return 0
end

return { init = init, run = run }
