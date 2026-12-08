require("stdext")
local d = require("schemadef")
local schema = assert(loadfile("schema.lua", "t"))(false)
local skt = require("skt")

local input = ...

if input ~= nil then
  local env =
    table.copy_keys(
      table.copy(schema), _G, "assert", "math", "table")
  local f = function() tex.error(input .. " brauchte zu lange zum Laden!") end
  debug.sethook(f, "", 1e6)
  local f, errmsg = loadfile(input, "t", env)
  if f == nil then
    tex.error(errmsg)
  end
  f()
  debug.sethook()
  if d.Poison.count > 0 then
    tex.error("Fehler beim Laden der Heldendefinition!")
  end
end

local values = {
  Layout = schema.Layout:instance(),
  Held = schema.Held:instance(),
  Vorteile = schema.Vorteile:instance(),
  Nachteile = schema.Nachteile:instance(),
  eig = schema.Eigenschaften:instance(),
  AP = schema.AP:instance(),
  Talente = {},
  SF = {
    Allgemein = schema.SF:instance(),
    Nahkampf = schema.SF.Nahkampf:instance(),
    Fernkampf = schema.SF.Fernkampf:instance(),
    Waffenlos = schema.SF.Waffenlos:instance(),
    Magisch = schema.SF.Magisch:instance(),
  },
  Waffen = {
    Nahkampf = schema.Waffen.Nahkampf:instance(),
    Fernkampf = schema.Waffen.Fernkampf:instance(),
    SchildeUndParierwaffen = schema.Waffen.SchildeUndParierwaffen:instance(),
    Ruestung = schema.Waffen.Ruestung:instance(),
  },
  Kleidung = schema.Kleidung:instance(),
  Ausruestung = schema.Ausruestung:instance(),
  Proviant = schema.Proviant:instance(),
  Vermoegen = schema.Vermoegen:instance(),
  Verbindungen = schema.Verbindungen:instance(),
  Notizen = schema.Notizen:instance(),
  Tiere = schema.Tiere:instance(),
  Mirakel = {},
  Magie = {},
  Ereignisse = {},
  stored_changes = table.new{
    keys={"Vorteile", "Nachteile", "Talente", "SF", "formulae"}
  },
}

values.Vorteile.Magisch = schema.Vorteile.Magisch:instance()
values.Nachteile.Eigenschaften = schema.Nachteile.Eigenschaften:instance()
values.Nachteile.Magisch = schema.Nachteile.Magisch:instance()
for k,v in pairs(schema.Talente) do
  values.Talente[k] = v:instance()
end
for k,v in pairs(schema.Magie) do
  values.Magie[k] = v:instance()
end
for k,v in pairs(schema.Mirakel) do
  values.Mirakel[k] = v:instance()
end
values.Vermoegen.Sonstiges = schema.Vermoegen.Sonstiges:instance()
for _,v in ipairs(values.Talente.SprachenUndSchriften) do
  if getmetatable(v) == schema.Muttersprache then
    values.Talente.SprachenUndSchriften.Muttersprache = v
    break
  end
end
if values.Talente.SprachenUndSchriften.Muttersprache == nil then
  tex.error("[Talente.SprachenUndSchriften] Muttersprache fehlt")
end

function values.sparse(val, div)
  if val then
    val = math.round(val / (div or 1))
    if val > 0 then
      return string.format("%d", val)
    end
  end
  return ""
end

function values:has_asp()
  return #self.Vorteile.Magisch > 0
end

local function formula_eigenschaft_callback(self, data)
  local val = data.eig[self.name]:current()
  if #self == 0 then
    self[1] = val
  else
    self.mod = (self.mod or 0) + val
  end
end

local formulae = {
  LE = {"KO", "KO", "KK", div=2, callback=formula_eigenschaft_callback},
  AU = {"MU", "KO", "GE", div=2, callback=formula_eigenschaft_callback},
  AE = {"MU", "IN", "CH", div=2},
  KE = {},
  MR = {"MU", "KL", "KO", div=5, callback=formula_eigenschaft_callback},
  INI = {"MU", "MU", "IN", "GE", div=5},
  AT = {"MU", "GE", "KK", div=5},
  PA = {"IN", "GE", "KK", div=5},
  FK = {"IN", "FF", "KK", div=5},
  GS = {
    8,
    nachteile={
      Kleinwuechsig = 1,
      Zwergenwuchs = 2,
      Behaebig = 1,
      Lahm = 1,
    }
  },
  eGS = {"GS", "-BE"},
  RS = {},
  BE = {},
  AP = {},
  Ausweichen = {"PA"},
  NahkampfTP = {},
  WaffenlosTP = {},
  FernkampfTP = {},
}

values.formulae = formulae
local formula_mt = table.copy(table)
formula_mt.__index = formula_mt

function formula_mt:__call(data)
  if self.callback == nil then
    return self
  end
  local formula = self:copy(true)
  formula.callback = nil
  self.callback(formula, data)
  if #formula == 0 then
    formula.disabled = true
  end
  return formula
end

function formula_mt:eval(data)
  if not self.disabled then
    local formula = self(data)
    if not formula.disabled then
      local val = 0
      for _, x in ipairs(formula) do
        if type(x) == "string" then
          local negative = x:match("^%-")
          local name = negative and x:sub(2) or x
          x = data.formulae[name]:eval(data)
          if negative then
            x = -x
          end
        end
        val = val + x
      end
      val = val * (formula.mul or 1) / (formula.div or 1) + (formula.mod or 0)
      return math.round(val)
    end
  end
end

function formula_mt:eval_sparse(data, div)
  return values.sparse(self:eval(data), div)
end

function formula_mt:is_calculated()
  return #self > 1 or self.div ~= nil or self.mul ~= nil or self.mod ~= nil
end

function formula_mt:tostring(data)
  if not self:is_calculated() then
    tex.error("requested formula of something not calculated: " .. self.name)
  end
  local formula = self(data)
  if #formula == 0 then
    return ""
  end
  if formula == self then
    formula = formula:copy()
  end
  for i, v in ipairs(formula) do
    if type(v) ~= "string" then
      formula[i] = string.format(i > 0 and "%+d" or "%d", v)
    elseif i > 1 and not v:match("^%-") then
      formula[i] = "+" .. v
    end
  end
  local s = table.concat(formula):gsub("%-", "−")
  -- TODO: handle formula.mul?
  if formula.div ~= nil and formula.div ~= 1 then
    s = string.format(#formula > 1 and "(%s)÷%d" or "%s÷%d", s, formula.div)
  end
  return s
end

for name, _ in pairs(values.eig.defs) do
  if not formulae[name] then
    formulae[name] = {callback=formula_eigenschaft_callback}
  end
end

for name, eig in pairs(formulae) do
  eig.name = name
  setmetatable(eig, formula_mt)
end

function formulae.AE:callback(data)
  formula_eigenschaft_callback(self, data)
  self.disabled = self.disabled or not data:has_asp()
  if data.SF.Magisch.GefaessDerSterne then
    self:insert("CH")
  end
end

function formulae.KE:callback(data)
  formula_eigenschaft_callback(self, data)
  self.disabled = self.disabled or data.eig[self.name].Mod == 0
end

function formulae.INI:callback(data)
  self.mod =
    (self.mod or 0) +
    (data.SF.Nahkampf.Kampfreflexe and 4 or 0) +
    (data.SF.Nahkampf.Kampfgespuer and 2 or 0)
end

function formulae.GS:callback(data)
  local ge = data.eig.GE.Aktuell
  if ge == 0 then
    self[1] = nil
    self.mod = 0
  else
    local mod = self.mod or 0
    if ge < 10 then
      mod = mod - 1
    elseif ge > 15 then
      mod = mod + 1
    end
    for name, value in pairs(self.nachteile) do
      if data.Nachteile[name] then
        mod = mod - value
      end
    end
    if not data.Nachteile.Behaebig then
      mod = mod + (data.Vorteile.Flink or 0)
    end
    self.mod = mod
  end
end

function formulae.RS:callback(data)
  local rs = data:gesamtRuestung(data.Waffen.Ruestung)
  if rs ~= nil then
    self:insert(rs)
  end
end

function formulae.BE:callback(data)
  local _, be = data:gesamtRuestung(data.Waffen.Ruestung)
  if be ~= nil then
    self:insert(be)
    local rg = data.SF.Nahkampf:getlist("Ruestungsgewoehnung")
    if rg[1] then
      self.mod = (self.mod or 0) + (rg[3] and -2 or -1)
    end
  end
end

function formulae.AP:callback(data)
  local gesamt = data.AP.Gesamt
  local eingesetzt = data.AP.Eingesetzt
  if type(gesamt) == "number" and type(eingesetzt) == "number" then
    self:insert(gesamt - eingesetzt)
  end
end

function formulae.Ausweichen:callback(data)
  local be = data.formulae.BE:eval(data) or 0
  local val = table.count(data.SF.Nahkampf:getlist("Ausweichen"), true) * 3
  if data.Nachteile.Behaebig then
    val = val - 1
  elseif data.Vorteile.Flink and be < 5 then
    val = val + 1
  end
  local a = table.find(data.Talente.Koerper, "Akrobatik", "Name")
  if a ~= nil and #a >= 6 and a.TaW ~= "" then
    val = val + math.max((a.TaW - 9) // 3, 0)
  end
  self:insert(val)
  self:insert(-be)
end

function values:cur(name, div)
  local formula = self.formulae[name]
  if formula == nil then
    tex.error("queried unknown value: " .. tostring(name))
  end
  return formula:eval_sparse(self, div)
end

function values.PA(talent)
  if talent.AT ~= nil and talent.TaW ~= nil then
    return talent.TaW - talent.AT
  else
    return nil
  end
end

function values:formula(name)
  local formula = self.formulae[name]
  if formula == nil then
    tex.error("queried unknown value: " .. tostring(name))
  end
  return formula:tostring(self)
end

function values:push_changeset(changeset)
  local old = {}
  for name, itemdef in pairs(getmetatable(changeset).defs) do
    local value = changeset[name]
    if itemdef[1].name == "Function" then
      if value ~= itemdef[2] then
        for _, k in ipairs(self.stored_changes.keys) do
          if old[k] == nil then
            old[k] = self[k]
            self[k] = table.deepcopy(self[k], true)
          end
        end
        local msg = value(self)
        if msg ~= nil then
          tex.error(msg)
        end
      end
    elseif value.mod ~= 0 or value.mul ~= 1 or value.div ~= 1 then
      if old.formulae == nil then
        old.formulae = self.formulae
        self.formulae = table.deepcopy(self.formulae, true)
      end
      local f = self.formulae[name]
      f.mod = (f.mod or 0) + value.mod
      f.mul = (f.mul or 1) * value.mul
      f.div = (f.div or 1) * value.div
    end
  end
  self.stored_changes:insert(old)
end

function values:pop_changeset()
  table.update(self, self.stored_changes:remove())
end

local function merkmal_mod_from(merkmal, merkmale, delta)
  if type(merkmale) ~= "table" then
    tex.error("Folgender Wert muss eine Liste sein, ist aber keine: '" .. merkmale .. "'")
    return 0
  end
  for i, n in ipairs(merkmale) do
    if merkmal == n then
      return delta
    end
  end
  return 0
end

local function merkmal_submod_from(sub, merkmale, delta)
  local ret = 0
  if sub ~= nil and merkmale ~= nil then
    for _, v in ipairs(merkmale) do
      if v == "gesamt" then
        ret = ret + delta
        break
      end
    end
    for _, v in ipairs(sub) do
      for _, w in ipairs(merkmale) do
        if v == w then
          ret = ret + delta
          break
        end
      end
    end
  end
  return ret
end

local function repr_malus_between(repr1, repr2)
  if repr2 == "Srl" or repr2 == "Sch" then
    return repr_malus_between(repr2, repr1)
  end
  if repr1 == repr2 then
    return 0
  elseif repr1 == "Srl" then
    return repr2 == "Mag" and 1 or 2
  elseif repr1 == "Sch" then
    return repr2 == "Srl" and 2 or 3
  else
    return 2
  end
end

local function repr_malus(repr, known)
  local min = 3
  for i,v in ipairs(known) do
    min = math.min(min, repr_malus_between(repr, v))
  end
  return min
end

function values:lernschwierigkeit(z)
  if math.min(string.len(z.Komplexitaet), string.len(z.Repraesentation)) == 0 then
    return ""
  end
  local index = skt.spalte:num(z.Komplexitaet)
  for i, merkmal in ipairs(z.Merkmale) do
    local mt = getmetatable(merkmal)
    if mt.name == "Daemonisch" or mt.name == "Elementar" then
      index = index + merkmal_submod_from(merkmal, self.Magie.Merkmalskenntnis[mt.name], -1)
      index = index + merkmal_submod_from(merkmal, self.Vorteile.Magisch:getlist("BegabungFuerMerkmal")[mt.name], -1)
      index = index + merkmal_submod_from(merkmal, self.Nachteile.Magisch:getlist("UnfaehigkeitFuerMerkmal")[mt.name], 1)
    else
      index = index + merkmal_mod_from(merkmal, self.Magie.Merkmalskenntnis, -1)
      index = index + merkmal_mod_from(merkmal, self.Vorteile.Magisch:getlist("BegabungFuerMerkmal"), -1)
      index = index + merkmal_mod_from(merkmal, self.Nachteile.Magisch:getlist("UnfaehigkeitFuerMerkmal"), 1)
    end
  end
  for _, name in ipairs(self.Vorteile.Magisch:getlist("BegabungFuerZauber")) do
    if name == z.Name then
      index = index - 1
      break
    end
  end
  index = index + (z.Hauszauber and -1 or 0)
  index = index + repr_malus(z.Repraesentation, self.Magie.Repraesentationen)
  return skt.spalte:name(index)
end

function values:tgruppe_schwierigkeit_mod(gruppe)
  local val = 0
  for _,n in ipairs(self.Vorteile:getlist("BegabungFuerTalentgruppe")) do
    if n == gruppe then
      val = val - 1
      break
    end
  end
  for _, n in ipairs(self.Nachteile:getlist("UnfaehigkeitFuerTalentgruppe")) do
    if n == gruppe then
      val = val + 1
      break
    end
  end
  if gruppe == "Nahkampf" or gruppe == "Fernkampf" then
    val = val + self:tgruppe_schwierigkeit_mod("Kampf")
  elseif self.Nachteile.Unstet and (gruppe == "Wissen" or gruppe == "Handwerk") then
    val = val + 1
  end
  return val
end

function values:tgruppe_schwierigkeit(gruppe)
  if gruppe == "Gaben" or gruppe == "Begabungen" then
    return "F"
  end
  local val
  if gruppe == "Koerper" then
    val = skt.spalte:num("D")
  else
    val = skt.spalte:num("B")
  end
  val = val + self:tgruppe_schwierigkeit_mod(gruppe)
  return skt.spalte:name(val)
end

function values:tgruppe_faktor(gruppe)
  if gruppe == "SprachenUndSchriften" or gruppe == "Zauber" then
    if self.Vorteile.EidetischesGedaechtnis then
      return skt.faktor["1/2"]
    elseif self.Vorteile.GutesGedaechtnis then
      return skt.faktor["3/4"]
    else
      return skt.faktor["1"]
    end
  elseif gruppe == "Wissen" and self.Vorteile.EidetischesGedaechtnis then
    return skt.faktor["1/2"]
  else
    return skt.faktor["1"]
  end
end

function values:talent_schwierigkeit_mod(talent)
  local name = talent[1]
  local val = 0
  for _,n in ipairs(self.Vorteile:getlist("BegabungFuerTalent")) do
    if n == name then
      val = val - 1
      break
    end
  end
  for _, n in ipairs(self.Nachteile:getlist("UnfaehigkeitFuerTalent")) do
    if n == name then
      val = val + 1
      break
    end
  end
  return val
end

function values:talent_schwierigkeit(talent, gruppe)
  return skt.spalte:name(skt.spalte:num(self:tgruppe_schwierigkeit(gruppe)) + self:talent_schwierigkeit_mod(talent))
end

function values:kampf_schwierigkeit(kampftalent)
  local x = skt.spalte:num(kampftalent[2])
  if getmetatable(kampftalent).name == "Fern" then
    x = x + self:tgruppe_schwierigkeit_mod("Fernkampf")
  else
    x = x + self:tgruppe_schwierigkeit_mod("Nahkampf")
  end
  x = x + self:talent_schwierigkeit_mod(kampftalent)
  return skt.spalte:name(x)
end

function values:sprache_schwierigkeit(sprache)
  local mt = getmetatable(sprache)
  local name = sprache.Name
  local x = name == "Asdharia" and 3 or 2
  if mt.name == "Sprache" and name ~= "Atak" and name ~= "Füchsisch" then
    x = x + 1
    for _,s in ipairs(self.Talente.SprachenUndSchriften.Muttersprache.Sprachfamilie) do
      if s == name then
        x = x - 1
        break
      end
    end
  end
  return skt.spalte:name(x + self:tgruppe_schwierigkeit_mod("SprachenUndSchriften"))
end

function values:schrift_schwierigkeit(schrift)
  local x = skt.spalte:num(schrift.Steigerungsspalte) + 1
  local name = schrift.Name
  for _, s in ipairs(self.Talente.SprachenUndSchriften.Muttersprache.Schriftfamilie) do
    if s == name then
      x = x - 1
      break
    end
  end
  return skt.spalte:name(x + self:tgruppe_schwierigkeit_mod("SprachenUndSchriften"))
end

function values:silhouette(page)
  local kind = (self.Held.Geschlecht == "weiblich") and "generic-w" or "generic-m"
  local variant = page.Regenbogen and "Regenbogen" or "Standard"
  return kind, variant
end

local rsFaktor = {
  0, -- Name hat keinen Faktor
  2, 4, 4, 4, 1, 1, 2, 2
}

-- gibt gRS und gBE aller Ruestungsteile in `teile` zurück.
-- decimals == true gibt Dezimalstellen zurück.
function values:gesamtRuestung(teile, decimals)
  local gRS = nil
  local gBE = nil
  local sterne = 0
  for _, teil in ipairs(teile) do
    local sum = nil
    for i=2,9 do
      if teil[i] ~= nil then
        local add = teil[i] * rsFaktor[i]
        if sum == nil then sum = add else sum = sum + add end
      end
    end
    if sum ~= nil then
      if gRS == nil then gRS = sum else gRS = gRS + sum end
      local s = teil.Sterne or 0
      if teil.Z then
        for j=1,s do
          sum = sum / 2
        end
      else
        sterne = sterne + s
      end
      if gBE == nil then gBE = sum else gBE = gBE + sum end
    end
  end
  if gRS == nil then return nil, nil end
  gRS = gRS/20
  gBE = math.max(gBE/20 - sterne, 0)
  if not decimals then
    gRS = math.round(gRS)
    gBE = math.round(gBE)
  end
  return gRS, gBE
end

function values:ap_mod(kosten)
  if type(self.AP.Eingesetzt) == "number" then
    self.AP.Eingesetzt = self.AP.Eingesetzt + kosten
  end
  return self:cur("AP")
end

function values:steigerSF(tname, e, faktorMod, target)
  local name = e.SF
  local descr = name
  if type(name) == "table" then
    name = getmetatable(name).name
    descr = name .. " ("
    local first = true
    for i,v in ipairs(e.SF) do
      local append = nil
      if getmetatable(getmetatable(e.SF)) == d.Numbered then
        if v then
          append = tostring(i)
        end
      else
        append = v
      end
      if append ~= nil then
        if first then
          first = false
        else
          descr = descr .. ", "
        end
        descr = descr .. append
      end
    end
    descr = descr .. ")"
  end

  local faktor = skt.faktor["1"]
  local possible = nil
  local subset = nil
  for _, m in ipairs(faktorMod) do
    if type(m[1]) == "table" then
      local l = self.Vorteile[m[1][1]]
      if l ~= nil then
        for i=2,#m[1] do
          for _, item in ipairs(l) do
            if item == m[1][i] then
              possible = skt.faktor[m[2]]
              subset = m[3]
              goto foundmod
            end
          end
        end
      end
    else
      if self.Vorteile[m[1]] then
        possible = skt.faktor[m[2]]
        subset = m[3]
        break
      end
    end
  end
  ::foundmod::
  if possible ~= nil then
    if subset == nil then
      faktor = possible
    else
      for _, v in ipairs(subset) do
        if name:sub(1, #v) == v then
          faktor = possible
          break
        end
      end
    end
  end
  local msg = target:append(e.SF)
  if msg ~= nil then
    tex.error("\n[" .. tname .. "] " .. name .. ": " .. msg)
  end
  local ap = e.Kosten
  if e.Methode == "SE" then
    ap = ap / 2
  end
  local kosten = faktor:apply(ap)
  return {
    "Sonderfertigkeit (" .. e.Methode .. "): " .. descr,
    -1 * e.Kosten, faktor, -1 * kosten, self:ap_mod(kosten)
  }
end

-- Ereignisse auf Charakter applizieren

function values:talentsteigerung(e)
  local event = {"Talentsteigerung (" .. e.Name .. ", " .. e.Methode .. ") von "}
  for _, g in ipairs({"Gaben", "Kampf", "Koerper", "Gesellschaft", "Natur", "Wissen", "SprachenUndSchriften", "Handwerk"}) do
    for _, t in ipairs(self.Talente[g]) do
      if t.Name == e.Name and (e.Typ == nil or getmetatable(t).name == e.Typ.name) then
        if type(t.TaW) ~= "number" then
          tex.error("\n[TaW] Kann '" .. e.Name .. "' nicht steigern: hat keinen Zahlenwert, sondern " .. type(t.TaW))
        end
        if getmetatable(t).name == "Nah" then
          if e.AT == nil then
            tex.error("\n[TaW] Steigerung von " .. e.Name .. " benötigt AT-Wert")
          end
        elseif e.AT ~= nil then
          tex.error("\n[Taw] Steigerung von " .. e.Name .. " kann mit einem AT-Wert nichts anfangen")
        end
        local mt = getmetatable(t)
        event[1] = event[1] .. tonumber(t.TaW) .. " auf " .. tonumber(e.Zielwert)
        local spalte
        if g == "Kampf" then
          spalte = self:kampf_schwierigkeit(t)
        elseif g == "SprachenUndSchriften" then
          if mt.name == "Schrift" then
            spalte = self:schrift_schwierigkeit(t)
          else
            spalte = self:sprache_schwierigkeit(t)
          end
        else
          spalte = self:talent_schwierigkeit(t, g)
        end
        local faktor = self:tgruppe_faktor(g)
        local ap = 0
        while t.TaW < e.Zielwert do
          t.TaW = t.TaW + 1
          ap = ap + skt:kosten(skt.spalte:effektiv(spalte, t.TaW, e.Methode), t.TaW)
        end
        if e.AT ~= nil then
          t.AT = t.AT + e.AT
        end
        event[2] = -ap
        event[3] = faktor
        local kosten = faktor:apply(ap)
        event[4] = -kosten
        event[5] = values:ap_mod(kosten)
        return event
      end
    end
  end
  tex.error("\n[TaW] unbekanntes Talent: '" .. e.Name .. "'")
end

function values:zaubersteigerung(e)
  local event = {"Zaubersteigerung (" .. e.Name .. ", " .. e.Methode .. ") von "}
  for _, z in ipairs(self.Magie.Zauber) do
    if z.Name == e.Name then
      if type(z.ZfW) ~= "number" then
        tex.error("\n[ZfW] Kann '" .. e.Name .. "' nicht steigern: hat keinen Zahlenwert, sondern " .. type(z.ZfW))
      end
      event[1] = event[1] .. tonumber(z.ZfW) .. " auf " .. tonumber(e.Zielwert)
      local spalte = self:lernschwierigkeit(z)
      local faktor = self:tgruppe_faktor("Zauber")
      local ap = 0
      while z.ZfW < e.Zielwert do
        z.ZfW = z.ZfW + 1
        ap = ap + skt:kosten(skt.spalte:effektiv(spalte, z.ZfW, e.Methode), z.ZfW)
      end
      event[2] = -1 * ap
      event[3] = faktor
      local kosten = faktor:apply(ap)
      event[4] = -1 * kosten
      event[5] = self:ap_mod(kosten)
      return event
    end
  end
  tex.error("\n[ZfW] unbekannter Zauber: '" .. e.Name .. "'")
end

function values:spezialisierung(e)
  local event = {}
  local ziel = nil
  local faktor = skt.faktor["1"]
  local spalte = nil
  for _, w in ipairs(self.Talente.Kampf) do
    if w.Name == e.Fertigkeit then
      ziel = w
      spalte = self:kampf_schwierigkeit(w)
      if self.Vorteile:getlist("AkademischeAusbildung")[1] == "Krieger" or
          self.Vorteile:getlist("AkademischeAusbildung")[1] == "Kriegerin" then
        faktor = skt.faktor["3/4"]
      end
      event[1] = "Waffenspezialisierung ("
      break
    end
  end
  if ziel == nil then
    for _, g in ipairs({"Gaben", "Koerper", "Gesellschaft", "Natur", "Wissen", "Handwerk"}) do
      for _, t in ipairs(self.Talente[g]) do
        if t.Name == e.Fertigkeit then
          ziel = t
          spalte = self:talent_schwierigkeit(t, g)
          if g == "Wissen" then
            if self.Vorteile.EidetischesGedaechtnis then
              faktor = skt.faktor["1/2"]
            elseif self.Vorteile.GutesGedaechtnis then
              faktor = skt.faktor["3/4"]
            end
          end
          event[1] = "Talentspezialisierung ("
          goto talentfound
        end
      end
    end
    ::talentfound::
  end
  if ziel == nil then
    for _, z in ipairs(self.Magie.Zauber) do
      if z.Name == e.Fertigkeit then
        ziel = z
        spalte = self:lernschwierigkeit(z)
        if self.Vorteile:getlist("AkademischeAusbildung")[1] == "Magier" or
            self.Vorteile:getlist("AkademischeAusbildung")[1] == "Magierin" then
          if self.Vorteile.EidetischesGedaechtnis then
            faktor = skt.faktor["3/8"]
          elseif self.Vorteile.GutesGedaechtnis then
            faktor = skt.faktor["9/16"]
          else
            faktor = skt.faktor["3/4"]
          end
        elseif self.Vorteile.EidetischesGedaechtnis then
          faktor = skt.faktor["1/2"]
        elseif self.Vorteile.GutesGedaechtnis then
          faktor = skt.faktor["3/4"]
        end
        event[1] = "Zauberspezialisierung ("
        break
      end
    end
  end
  if ziel == nil then
    tex.error("\n[Spezialisierung] unbekannte Fertigkeit: '" .. e.Fertigkeit .. "'")
  end
  event[1] = event[1] .. e.Fertigkeit .. ", " .. e.Methode .. "): " .. e.Name
  ziel.Spezialisierungen:append(e.Name)
  local ap = (
    #ziel.Spezialisierungen * 20
      * math.round(skt.spalte[skt.spalte:num(spalte)].f))
  if e.Methode == "SE" then
    ap = math.round(ap / 2)
  end
  event[2] = -1 * ap
  event[3] = faktor
  local kosten = faktor:apply(ap)
  event[4] = -1 * kosten
  event[5] = self:ap_mod(kosten)
  return event
end

function values:eig_steigerung(e)
  local event = {}
  local spalte = skt.spalte:num("H")
  for _, n in ipairs(self.Vorteile:getlist("BegabungFuerEigenschaft")) do
    if n == e.Eigenschaft then
      spalte = spalte - 1
      break
    end
  end
  if self.Vorteile.Eigeboren and e.Eigenschaft == "CH" then
    spalte = spalte - 1
  end
  if e.Methode == "SE" then
    spalte = spalte - 1
  end
  local ap = 0
  local index = 3
  if e.Eigenschaft == "LE" or e.Eigenschaft == "AU" or e.Eigenschaft == "AE" or e.Eigenschaft == "MR" then
    index = 2
    event[1] = "Zukauf ("
  else
    event[1] = "Eigenschaft ("
  end
  local target = self.eig[e.Eigenschaft]
  event[1] = event[1] .. e.Eigenschaft .. ", " .. e.Methode .. ") von " .. tostring(target[index]) .. " auf " .. tostring(e.Zielwert)
  while target[index] < e.Zielwert do
    local cur = target[index]
    target[index] = cur + 1
    if target[index] == cur then
      tex.error("Fehler: kann Wert nicht steigern, aktuell " .. tostring(cur) .. "(" .. type(cur) .. ") [" .. event[1] .. "]")
    end
    ap = ap + skt:kosten(skt.spalte:name(spalte), target[index])
  end
  event[2] = -1 * ap
  event[3] = skt.faktor["1"]
  event[4] = -1 * ap
  event[5] = self:ap_mod(ap)
  return event
end

function values:rkw_steigerung(e)
  local r = nil
  for _, v in ipairs(self.Magie.Ritualkenntnis) do
    if v.Name == e.Name then
      r = v
      break
    end
  end
  if r == nil then
    tex.error("[RkW] unbekannter Name: " .. e.Name)
  end
  local faktor = skt.faktor["1"]
  if self.Vorteile.EidetischesGedaechtnis then
    faktor = skt.faktor["1/2"]
  elseif self.Vorteile.GutesGedaechtnis then
    faktor = skt.faktor["3/4"]
  end
  local ap = 0
  local event = {"Ritualkenntnis (" .. e.Name .. ", " .. e.Methode .. ") von " .. tostring(r.Wert) .. " auf " .. e.Zielwert}
  while r.Wert < e.Zielwert do
    r.Wert = r.Wert + 1
    ap = ap + skt:kosten(skt.spalte:effektiv(r.Steigerung, r.Wert, e.Methode), r.Wert)
  end
  event[2] = -1 * ap
  event[3] = faktor
  local kosten = faktor:apply(ap)
  event[4] = -1 * kosten
  event[5] = self:ap_mod(kosten)
  return event
end

function values:lkw_steigerung(e)
  local r = self.Mirakel.Liturgiekenntnis
  local faktor = skt.faktor["1"]
  if self.Vorteile.EidetischesGedaechtnis then
    faktor = skt.faktor["1/2"]
  elseif self.Vorteile.GutesGedaechtnis then
    faktor = skt.faktor["3/4"]
  end
  local ap = 0
  local event = {"Liturgiekenntnis (" .. r.Name .. ", " .. e.Methode .. ") von " .. tostring(r.Wert) .. " auf " .. e.Zielwert}
  while r.Wert < e.Zielwert do
    r.Wert = r.Wert + 1
    ap = ap + skt:kosten(skt.spalte:effektiv("F", r.Wert, e.Methode), r.Wert)
  end
  event[2] = -1 * ap
  event[3] = faktor
  local kosten = faktor:apply(ap)
  event[4] = -1 * kosten
  event[5] = self:ap_mod(kosten)
  return event
end

function values:aktiviere(e)
  local smt = getmetatable(e.Subjekt)
  if smt == nil or smt == string_metatable then
    tex.error("\n[Aktiviere] Subjekt muss explizit typisiert sein.")
  end
  local ap
  local faktor = skt.faktor["1"]
  local event = {}
  local ziel_taw = 0
  local ziel_zfw = 0
  if smt.name == "Nah" or smt.name == "NahAT" or smt.name == "Fern" then
    ziel_taw = e.Subjekt.TaW
    e.Subjekt.TaW = 0
    ap = skt:kosten(skt.spalte:effektiv(self:kampf_schwierigkeit(e.Subjekt), 0, e.Methode), 0)
    self.Talente.Kampf:append(e.Subjekt, e.Sortierung)
    event[1] = "Talentaktivierung ("
  elseif smt.name == "KoerperTalent" then
    ziel_taw = e.Subjekt.TaW
    e.Subjekt.TaW = 0
    ap = skt:kosten(skt.spalte:effektiv(self:talent_schwierigkeit(e.Subjekt, "Koerper"), 0, e.Methode), 0)
    self.Talente.Koerper:append(e.Subjekt, e.Sortierung)
    event[1] = "Talentaktivierung ("
  elseif smt.name == "Zweitsprache" or smt.name == "Sprache" then
    ziel_taw = e.Subjekt.TaW
    e.Subjekt.TaW = 0
    ap = skt:kosten(skt.spalte:effektiv(self:sprache_schwierigkeit(e.Subjekt), 0, e.Methode), 0)
    faktor = self:tgruppe_faktor("SprachenUndSchriften")
    self.Talente.SprachenUndSchriften:append(e.Subjekt, e.Sortierung)
    event[1] = "Talentaktivierung ("
  elseif smt.name == "Schrift" then
    ziel_taw = e.Subjekt.TaW
    e.Subjekt.TaW = 0
    ap = skt:kosten(skt.spalte:effektiv(self:schrift_schwierigkeit(e.Subjekt), 0, e.Methode), 0)
    faktor = self:tgruppe_faktor("SprachenUndSchriften")
    self.Talente.SprachenUndSchriften:append(e.Subjekt, e.Sortierung)
    event[1] = "Talentaktivierung ("
  elseif smt.name == "Talent" then
    ziel_taw = e.Subjekt.TaW
    e.Subjekt.TaW = 0
    if e.Talentgruppe == "" then
      tex.error("\n[Aktiviere] für Talent {…} muss eine Talentgruppe angegeben werden.")
    elseif e.Talentgruppe ~= "Gesellschaft" and e.Talentgruppe ~= "Natur" and e.Talentgruppe ~= "Wissen" and e.Talentgruppe ~= "Handwerk" then
      tex.error("\n[Aktiviere] unbekannte Talentgruppe: " .. e.Talentgruppe)
    end
    ap = skt:kosten(skt.spalte:effektiv(self:talent_schwierigkeit(e.Subjekt, e.Talentgruppe), 0, e.Methode), 0)
    faktor = self:tgruppe_faktor(e.Talentgruppe)
    self.Talente[e.Talentgruppe]:append(e.Subjekt, e.Sortierung)
    event[1] = "Talentaktivierung ("
  elseif smt.name == "Zauber" then
    ziel_zfw = e.Subjekt.ZfW
    e.Subjekt.ZfW = 0
    if e.Komplexitaet == "" then
      tex.error("[Aktiviere] " .. e.Name .. ": Zauber muss Komplexität haben!\n")
    elseif e.Repraesentation == "" then
      tex.error("[Aktiviere] " .. e.Name .. ": Zauber muss Repräsentation haben!\n")
    end
    ap = skt:kosten(skt.spalte:effektiv(self:lernschwierigkeit(e.Subjekt), 0, e.Methode), 0)
    faktor = self:tgruppe_faktor("Zauber")
    self.Magie.Zauber:append(e.Subjekt, e.Sortierung)
    event[1] = "Zauberaktivierung ("
  elseif smt.name == "Ritual" then
    ap = e.Subjekt.Lernkosten
    if e.Methode == "SE" then
      ap = math.round(ap / 2)
    end
    faktor = self:tgruppe_faktor("Zauber")
    self.Magie.Rituale:append(e.Subjekt, e.Sortierung)
    event[1] = "Ritual ("
  elseif smt.name == "Liturgie" then
    local existing = nil
    local von_grad = 0
    for _, l in ipairs(self.Mirakel.Liturgien) do
      if getmetatable(l).name == "Liturgie" and l.Name == e.Subjekt.Name then
        existing = l
        for _, g in ipairs(l.Grade) do
          if g > von_grad then
            von_grad = g
          end
        end
        break
      end
    end
    local base = 50
    if e.Methode == "SE" then
      base = 25
    end
    local nach_grad = 0
    for _, g in ipairs(e.Subjekt.Grade) do
      if nach_grad < g then
        nach_grad = g
      end
    end
    ap = base * (nach_grad - von_grad)
    if ap < 0 then
      ap = 0
    end
    if self.Vorteile.EidetischesGedaechtnis then
      faktor = skt.faktor["1/2"]
    elseif self.Vorteile.GutesGedaechtnis then
      faktor = skt.faktor["3/4"]
    end
    if existing == nil then
      self.Mirakel.Liturgien:append(e.Subjekt, e.Sortierung)
    else
      for _, g in ipairs(e.Subjekt.Grade) do
        local found = false
        for _, e in ipairs(existing.Grade) do
          if e == g then
            found = true
            break
          end
        end
        if found == false then
          existing.Grade:append(g)
        end
      end
    end
    event[1] = "Liturgie Grad "
    for i, g in ipairs(e.Subjekt.Grade) do
      if i > 1 then
        event[1] = event[1] .. ", "
      end
      event[1] = event[1] .. tostring(g)
    end
    event[1] = event[1] .. " ("
  end
  event[1] = event[1] .. e.Subjekt.Name .. ", " .. e.Methode .. ")"
  event[2] = -1 * ap
  event[3] = faktor
  local kosten = faktor:apply(ap)
  event[4] = -1 * kosten
  event[5] = self:ap_mod(kosten)
  local insta_steiger = nil
  if ziel_taw > 0 then
    insta_steiger = schema.TaW {e.Subjekt.Name, ziel_taw, e.Methode, getmetatable(e.Subjekt), e.Subjekt.AT}
  elseif ziel_zfw > 0 then
    insta_steiger = schema.ZfW {e.Subjekt.Name, ziel_zfw, e.Methode}
  end
  return event, insta_steiger
end

function values:merkmalskenntnis(e)
  local msg = self.Magie.Merkmalskenntnis:merge(e.Merkmale)
  if msg ~= nil then
    tex.error("[Merkmalskenntnis] " .. msg)
  end
  local ap = e.Kosten
  if e.Methode == "SE" then
    ap = ap / 2
  end
  local faktor = skt.faktor["1"]
  if self.Vorteile:getlist("AkademischeAusbildung")[1] == "Magier" or
      self.Vorteile:getlist("AkademischeAusbildung")[1] == "Magierin" then
    faktor = skt.faktor["3/4"]
  end
  local event = {}
  event[1] = "Erlernen von Merkmalskenntnis ("
  for index, merkmal in ipairs(e.Merkmale) do
    if index > 1 then
      event[1] = event[1] .. ", "
    end
    local mt = getmetatable(merkmal)
    if mt.name == "Daemonisch" or mt.name == "Elementar" then
      if mt.name == "Daemonisch" then
        event[1] = event[1] .. "Dämonisch ("
      else
        event[1] = event[1] .. mt.name .. " ("
      end
      for jndex, v in ipairs(merkmal) do
        if jndex > 1 then
          event[1] = event[1] .. ", "
        end
        event[1] = event[1] .. v
      end
    else
      event[1] = event[1] .. merkmal
    end
  end
  event[1] = event[1] .. ") mittels " .. e.Methode
  event[2] = -1 * ap
  event[3] = faktor
  local kosten = faktor:apply(ap)
  event[4] = -1 * kosten
  event[5] = self:ap_mod(kosten)
  return event
end

function values:senkung(e)
  local found = nil
  local found_index = nil
  local event = {"Senkung (" .. e.Name .. ")"}
  for i, eig in ipairs(self.Nachteile.Eigenschaften.value) do
    if eig.Name == e.Name then
      found = eig
      found_index = i
      break
    end
  end
  if found == nil then
    tex.error("\n[Senkung] unbekannte Schlechte Eigenschaft: '" .. e.Name .. "'")
  end
  local ap = math.round((found.Wert - e.Zielwert) * 50 * found.GP)
  if e.Zielwert == 0 then
    event[1] = event[1] .. ": Schlechte Eigenschaft mit Wert " .. found.Wert .. " entfernt"
    table.remove(self.Nachteile.Eigenschaften.value, found_index)
  else
    event[1] = event[1] .. " von " .. found.Wert .. " auf " .. e.Zielwert
    found.Wert = e.Zielwert
  end
  event[1] = event[1] .. " mittels " .. e.Methode
  event[2] = -1 * ap
  event[3] = e.Methode == "Selbststudium" and skt.faktor["3/2"] or skt.faktor["1"]
  local kosten = event[3]:apply(ap)
  event[4] = -1 * kosten
  event[5] = self:ap_mod(kosten)
  return event
end

function values:permanent(e)
  local event = {(e.Anzahl > 0 and "Rückkauf: " or "Verlust: ") .. e.Anzahl .. " " .. e.Subjekt}
  self.eig[e.Subjekt].Permanent = self.eig[e.Subjekt].Permanent - e.Anzahl
  local kosten = 0
  if e.Anzahl > 0 then
    kosten = 50
    local reg = self.SF.Magisch:getlist("Matrixregeneration")
    for i=1,2 do
      if reg[i] then kosten = kosten - 10 end
    end
    kosten = kosten * e.Anzahl
  end
  event[2] = -1 * kosten
  event[3] = skt.faktor["1"]
  event[4] = event[2]
  event[5] = self:ap_mod(kosten)
  return event
end

function values:grosseMeditation(e)
  local punkte = self.sparse(self.eig[e.Leiteigenschaft].Aktuell, 3) + self.sparse(e["RkP*"], 10)
  self.eig["AE"].Mod = self.eig["AE"].Mod + punkte
  return {"Große Meditation: AE+" .. punkte, -400, skt.faktor["1"], -400, self:ap_mod(400)}
end

local alveranischeGoetter = {
  Praios = true, Rondra = true, Efferd = true, Travia = true,
  Boron = true, Hesinde = true, Firun = true, Tsa = true,
  Phex = true, Peraine = true, Ingerimm = true, Rahja = true
}

function values:karmalqueste(e)
  local div = alveranischeGoetter[self.Mirakel.Liturgiekenntnis.Name] and 4 or 5
  local punkte = self.sparse(self.eig["IN"].Aktuell, div) + self.sparse(e["LkP*"], 10)
  self.eig["KE"].Mod = self.eig["KE"].Mod + punkte
  local kosten = alveranischeGoetter[self.Mirakel.Liturgiekenntnis.Name] and 300 or 250
  return {"Karmalqueste: KE+" .. punkte, -1 * kosten, skt.faktor["1"], -1 * kosten, self:ap_mod(kosten)}
end

function values:spaetweihe(e)
  self.Mirakel.Liturgiekenntnis.Name = e.Gottheit
  self.Mirakel.Liturgiekenntnis.Wert = 3
  for _, n in ipairs({"Plus", "Minus", "Liturgien"}) do
    for _, v in ipairs(e[n]) do
      self.Mirakel[n]:append(v)
    end
  end
  self.eig.KE.Mod = alveranischeGoetter[e.Gottheit] and 24 or 12

  return {"Spätweihe (" .. e.Gottheit .. ")", -1 * e.Kosten, skt.faktor["1"], -1 * e.Kosten, self:ap_mod(e.Kosten)}
end

function values:zugewinn(e)
  local event = {e.Text, e.AP, skt.faktor["1"], e.AP}
  if type(self.AP.Gesamt) == "number" then
    self.AP.Gesamt = self.AP.Gesamt + e.AP
  end
  event[5] = self:cur("AP")
  event[6] = e.Fett
  return event
end

function values:frei(e)
  local event = {e.Text, -1 * e.Kosten, skt.faktor["1"], -1 * e.Kosten}
  local f = function() tex.error(e.Text .. ": Funktion brauchte zu lange zum Verarbeiten!") end
  debug.sethook(f, "", 1e6)
  e.Modifikation(self)
  debug.sethook()
  event[5] = self:cur("AP")
  return event
end

for _, e in ipairs(schema.Ereignisse:instance()) do
  local mt = getmetatable(e)
  local event
  if mt.name == "TaW" then
    event = values:talentsteigerung(e)
  elseif mt.name == "ZfW" then
    event = values:zaubersteigerung(e)
  elseif mt.name == "Spezialisierung" then
    event = values:spezialisierung(e)
  elseif mt.name == "ProfaneSF" then
    local verbilligt = {"Dschungelkundig", "Eiskundig", "Gebirgskundig", "Höhlenkundig", "Maraskankundig", "Meereskundig", "Steppenkundig", "Sumpfkundig", "Waldkundig, Wüstenkundig", "Kulturkunde", "Nandusgefälliges Wissen", "Ortskenntnis"}
    event = values:steigerSF("ProfaneSF", e, {{"EidetischesGedächtnis", "1/2", verbilligt}, {"GutesGedaechtnis", "3/4", verbilligt}},
      values.SF.Allgemein)
  elseif mt.name == "NahkampfSF" then
    event = values:steigerSF("NahkampfSF", e, {{{"AkademischeAusbildung", "Krieger", "Kriegerin"}, "3/4"}, {{"AkademischeAusbildung", "Magier", "Magierin"}, "3/2", {"Ruestungsgewoehnung"}}}, values.SF.Nahkampf)
  elseif mt.name == "FernkampfSF" then
    event = values:steigerSF("FernkampfSF", e, {{{"AkademischeAusbildung", "Krieger", "Kriegerin"}, "3/4"}}, values.SF.Fernkampf)
  elseif mt.name == "WaffenlosSF" then
    event = values:steigerSF("WaffenlosSF", e, {{{"AkademischeAusbildung", "Krieger", "Kriegerin"}, "3/4"}}, values.SF.Waffenlos)
  elseif mt.name == "MagischeSF" then
    event = values:steigerSF("MagischeSF", e, {{{"AkademischeAusbildung", "Magier", "Magierin"}, "3/4"}}, values.SF.Magisch)
  elseif mt.name == "Eigenschaft" then
    event = values:eig_steigerung(e)
  elseif mt.name == "RkW" then
    event = values:rkw_steigerung(e)
  elseif mt.name == "LkW" then
    event = values:lkw_steigerung(e)
  elseif mt.name == "Aktiviere" then
    event, insta_steiger = values:aktiviere(e)
    if insta_steiger ~= nil then
      table.insert(values.Ereignisse, event)
      local imt = getmetatable(insta_steiger)
      if imt.name == "TaW" then
        event = values:talentsteigerung(insta_steiger)
      elseif imt.name == "ZfW" then
        event = values:zaubersteigerung(insta_steiger)
      else
        tex.error("illegal insta_steiger: " .. imt.name)
      end
    end
  elseif mt.name == "Senkung" then
    event = values:senkung(e)
  elseif mt.name == "Permanent" then
    event = values:permanent(e)
  elseif mt.name == "GrosseMeditation" then
    event = values:grosseMeditation(e)
  elseif mt.name == "Karmalqueste" then
    event = values:karmalqueste(e)
  elseif mt.name == "Spaetweihe" then
    event = values:spaetweihe(e)
  elseif mt.name == "MerkmalSF" then
    event = values:merkmalskenntnis(e)
  elseif mt.name == "Zugewinn" then
    event = values:zugewinn(e)
  elseif mt.name == "Frei" then
    event = values:frei(e)
  else
    tex.error("\n[Ereignisse] unbekannter Ereignistyp: '" .. mt.name .. "'")
  end
  table.insert(values.Ereignisse, event)
end

for _, sf in pairs(values.SF) do
  sf:sort({})
end

return values
