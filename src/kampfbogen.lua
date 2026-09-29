require("stdext")
local data = require("data")
local common = require("common")
local schemadef = require("schemadef")
local schema = require("schema")
local silhouette = require("silhouette")
local format = require("format")

local kampfbogen = {}

local function calc_be(input)
  local be = data:cur("BE")
  if be == "" then
    be = 0
  end
  if string.find(input, "^BEx") then
    return be * input:sub(4)
  elseif string.find(input, "^BE%-") then
    return math.round(math.max(0, be - tonumber(input:sub(4))))
  elseif string.find(input, "^BE") then
    return be
  else
    return 0
  end
end

local function art(zeile)
  if zeile.Art ~= "" then
    return zeile.Art
  else
    return zeile.Name
  end
end

local function atpa_mod(val, ...)
  for _, mod in ipairs({...}) do
    if type(mod) == "number" then
      val = val + mod
  end
  end
  return val
end

local function render_text(val)
  tex.sprint(-2, val)
end

local function render_num(input)
  if type(input) == "number" then
    tex.sprint(-2, input < 0 and "−" or "", math.abs(input))
  else
    tex.sprint(-2, input)
  end
end

--  render => table: index => {bool, function}
--      false => function aufgerufen mit Talentzeile, Waffenzeile und eBE,
--      true  => function aufgerufen mit iteriertem Wert aus der Waffenzeile
local function kampfwerte(items, render, typ_index, num_values, num_rows)
  local rowsep = [[\\\hline]]
  local colsep = "&"
  typ_index = typ_index or 1
  for i,v in ipairs(items) do
    if i ~= 1 then
      tex.sprint(rowsep)
    end
    local input_index = 1
    local talent = false
    local ebe = 0
    local given_name = typ_index > 0 and v[typ_index] or nil
    if given_name ~= nil then
      for i,t in ipairs(data.Talente.Kampf) do
        if given_name == t.Name then
          talent = t
          if #talent >= 3 then
            ebe = calc_be(talent.BE)
          end
          break
        end
      end
    end

    for j = 1,num_values do
      if j ~= 1 then
        tex.sprint(colsep)
      end
      local spec = render[j]
      local single_value, render = true, render_text
      if spec ~= nil then
        single_value, render = unpack(spec)
      end
      if single_value then
        render(v[input_index], v)
        input_index = input_index + 1
      elseif talent ~= false or typ_index <= 0 then
        render(v, talent, ebe)
      end
    end
  end

  if #items < num_rows then
    if #items > 0 then
      tex.sprint(rowsep)
    end
    tex.sprint(
      string.rep(string.rep(colsep, num_values - 1), num_rows - #items, rowsep))
  end
end

local function calc_shield_pa(wm, pab)
  if pab == nil then
    pab = data:cur("PA")
  end
  if pab ~= "" then
    return
      pab + wm
      + (data.SF.Nahkampf.Linkhand and 1 or 0)
      + #data.SF.Nahkampf:getlist("Schildkampf") * 2
  end
end

local function anzahl_waffenlose_spezialisierungen(talent, styles)
  local count = 0
  for _, style in ipairs(data.SF.Waffenlos:getlist("Kampfstil")) do
    if
      style.VerbessertesTalent == talent and
      (styles == nil or table.find(styles, style.Name) ~= nil)
    then
      count = count + 1
    end
  end
  return math.min(count, 2)
end

local function anzahl_nahkampf_spezialierungen(v, talent)
  local count = table.count(talent.Spezialisierungen, art(v))
  if v.Kampfstile ~= nil and #v.Kampfstile > 0 then
    count = count + anzahl_waffenlose_spezialisierungen(talent.Name, v.Kampfstile)
  end
  return math.min(count, 2)
end

local nahkampf_render = {
  short = {
    ["Anderthalbhänder"] = "Anderthalb",
    ["Fechtwaffen"] = "Fecht",
    ["Hiebwaffen"] = "Hieb",
    ["Infanteriewaffen"] = "Infanterie",
    ["Zweihandflegel"] = "ZH-Flegel",
    ["Zweihandhiebwaffen"] = "ZH-Hieb",
    ["Zweihandschwerter/-säbel"] = "ZH-Schw/Säb",
  },
}

local function nahkampf_render_atpa(mode, v, talent, ebe)
  if talent == nil then
    return
  end

  if mode == "PA" and getmetatable(talent).name == "NahAT" then
    tex.sprint([[\faBahai]])
    return
  end

  local base = data:cur(mode)
  if #talent < 4 or base == "" or #v < 8 then
    return
  end

  local ebe_alt = v.eBE
  if type(ebe_alt) ~= "number" then
    ebe_alt = ebe
  end

  local atpa, wm, shield_wm
  if mode == "AT" then
    atpa = talent.AT
    wm = v["WM AT"]
    shield_wm = nil
  elseif mode == "PA" then
    atpa = data.PA(talent)
    ebe = ebe + 1
    ebe_alt = ebe_alt + 1
    shield_wm = v.shield and v.shield["WM PA"]
    if type(shield_wm) == "number" then
      wm = nil
    else
      wm = v["WM PA"]
      shield_wm = nil
    end
  else
    tex.error("Unsupported mode: ", mode)
  end

  local value =
    atpa_mod(base, atpa, wm)
    + anzahl_nahkampf_spezialierungen(v, talent)
    + math.min(common.schaden.tp_kk(v["TP/KK Schwelle"], v["TP/KK Schritt"]), 0)
  local value_alt = value - ebe_alt // 2
  value = value - ebe // 2

  if shield_wm ~= nil then
    local pa = calc_shield_pa(shield_wm, base)
    value = pa + math.max(value - 12, 0) // 3
    value_alt = pa + math.max(value_alt - 12, 0) // 3
  end

  value = math.max(value, 0)
  value_alt = math.max(value_alt, 0)
  tex.sprint(-2, value_alt)
  if value ~= value_alt then
    tex.sprint([[\makebox[0pt][l]{\textsuperscript{\textdagger}}]])
    common.current_page.Nahkampf.SF_extra =
      schema.TexString([[\textsuperscript{\textdagger}gesenkt durch eBE]])
  end
end

nahkampf_render[2]= {true, function(v)
  tex.sprint(-2, nahkampf_render.short[v] or v)
end}
nahkampf_render[3]= {false, function(v, talent, ebe)
  if talent ~= nil then
    tex.sprint(-2, ebe)
  end
end}
nahkampf_render[5]= {true, function(v)
  common.schaden.render(common.schaden.parse(v))
end}
for i = 8, 9 do
  nahkampf_render[i] = {true, common.render_delta}
end
nahkampf_render[10]= {true, function(wm_pa, v)
  local shield_wm_pa = v.shield and v.shield["WM PA"]
  if type(shield_wm_pa) == "number" then
    wm_pa = shield_wm_pa
  end
  common.render_delta(wm_pa)
end}
nahkampf_render[11]= {false, function(v, talent, ebe) nahkampf_render_atpa("AT", v, talent, ebe) end}
nahkampf_render[12]= {false, function(v, talent, ebe) nahkampf_render_atpa("PA", v, talent, ebe) end}
nahkampf_render[13]= {false, function(v, talent, ebe)
  if #v < 6 then
    return
  end
  local tp = common.schaden.parse(v.TP)
  tp = common.schaden.mod(tp, v["TP/KK Schwelle"], v["TP/KK Schritt"])
  if tp ~= nil then
    common.schaden.render(tp)
  end
end}
for i=14,15 do
  nahkampf_render[i] = {true, render_num}
end

function kampfbogen.nahkampf()
  kampfwerte(data.Waffen.Nahkampf, nahkampf_render, 2, 15, common.current_page.Nahkampf.Waffen)
end

local fernkampf_render = {
  [1]= {true, function(v, all)
    tex.sprint(-2, v)
    if all.VerminderteWS then
      tex.sprint([[\hfill\faHeartBroken−2]])
    end
  end},
  [2]= {true, function(v)
    tex.sprint(-2, v == "Belagerungswaffen" and "Belager" or v)
  end},
  [3]= {false, function(v, talent, ebe)
    if talent ~= nil and #talent >= 3 then
      tex.sprint(-2, ebe)
    end
  end},
  [4]= {true, function(v)
    local tp = common.schaden.parse(v)
    common.schaden.render(tp)
  end},
  [15]= {false, function(v, talent, ebe)
    local fk_basis = data:cur("FK")
    if talent == nil or fk_basis == "" then
      return
    end
    local fk = fk_basis - ebe + (v.WM or 0) + (talent.TaW or 0)
    if table.find(talent.Spezialisierungen, art(v)) ~= nil then
      fk = fk + 2
    end
    if talent.Name == "Belagerungswaffen" and data.SF.Fernkampf.Geschuetzmeister then
      fk = fk + 2
    end
    tex.sprint(-2, fk)
  end},
}

for i=10,14 do
  fernkampf_render[i] = {true, common.render_delta}
end

function kampfbogen.fernkampf()
  kampfwerte(data.Waffen.Fernkampf, fernkampf_render, 2, 17, common.current_page.Fernkampf.Waffen)
end

local function waffenlos_render_atpa(mode, v, talent, ebe)
  local base = data:cur(mode)
  if talent == nil or #talent < 4 or base == "" or #v < 3 then
    return
  end
  local wm
  if mode == "AT" then
    wm = talent.AT
  elseif mode == "PA" then
    wm = data.PA(talent)
    ebe = ebe + 1
  else
    tex.error("Unsupported mode: ", mode)
  end
  local value = base
    + anzahl_waffenlose_spezialisierungen(v.Name)
    + math.min(common.schaden.tp_kk(v["TP/KK Schwelle"], v["TP/KK Schritt"]), 0)
    - ebe // 2
  tex.sprint(-2, math.max(atpa_mod(value, wm), 0))
end

local waffenlos_render = {
  [5]= {false, function(v, talent, ebe) waffenlos_render_atpa("AT", v, talent, 0) end},
  [6]= {false, function(v, talent, ebe) waffenlos_render_atpa("AT", v, talent, ebe) end},
  [7]= {false, function(v, talent, ebe) waffenlos_render_atpa("PA", v, talent, 0) end},
  [8]= {false, function(v, talent, ebe) waffenlos_render_atpa("PA", v, talent, ebe) end},
  [9]= {false, function(v, talent, ebe)
    tp = common.schaden.mod(
      {dice=1, die=6, num=0}, v["TP/KK Schwelle"], v["TP/KK Schritt"])
    if tp ~= nil then
      common.schaden.render(tp)
    end
  end}
}

function kampfbogen.waffenlos()
  local Ganzzahl = schema.Ganzzahl
  kampfwerte(schemadef.List:def({name = "Waffenlos", documentation = ""}, {
    schemadef.Row:def({name = "Kampftalent", documentation = ""},
      {"Name", schema.String}, {"TP/KK Schwelle", schema.Ganzzahl}, {"TP/KK Schritt", schema.Ganzzahl}, {"INI", schema.Ganzzahl}
    )
  }) {
    {"Raufen", 10, 3, 0},
    {"Ringen", 10, 3, 0}
  }, waffenlos_render, 1, 9, 2)
end

local schilde_render = {
  [2]= {false, function(v, talent, ebe)
    tex.sprint(-2, getmetatable(v).name)
  end},
  [3]= {true, common.render_delta},
  [4]= {true, common.render_delta},
  [5]= {true, common.render_delta},
  [6]= {false, function(v)
    local mt_name = getmetatable(v).name
      local wm = v["WM PA"]
    if #v < 5 or type(wm) ~= "number" then
      -- nothing
    elseif mt_name == "Schild" then
      tex.sprint(-2, calc_shield_pa(wm))
    elseif mt_name == "Parierwaffe" and data.SF.Nahkampf.Linkhand then
      common.render_delta(
        wm + #data.SF.Nahkampf:getlist("Parierwaffen") * 3 - 4)
    end
  end},
  [7] = {true, render_num},
  [8] = {true, render_num}
}

function kampfbogen.schilde()
  kampfwerte(data.Waffen.SchildeUndParierwaffen, schilde_render, 0, 8, common.current_page.Schilde)
end

function kampfbogen.ruestungsteile()
  local items = {}
  for _, teil in ipairs(data.Waffen.Ruestung) do
    local rs, be = data:gesamtRuestung({teil}, true)
    table.insert(items, {teil.Name, rs, be})
  end
  local function formatter(v) tex.sprint(-2, format.decimal(v, "%.1f")) end
  common.inner_rows(
    items, 3, common.current_page.Ruestung, {nil, formatter, formatter})
end

function kampfbogen.ruestung(name)
  local value = nil

  for i,v in ipairs(data.Waffen.Ruestung) do
    local item = v[name]
    if item ~= nil then
      if value == nil then
        value = item
      else
        value = value + item
      end
    end
  end
  if value ~= nil then
    tex.sprint(-2, value)
  end
end

function kampfbogen.ausweichen()
  local val = data:cur("PA")
  if val == "" then
    return
  end
  local be = data:cur("BE")
  if be == "" then
    be = 0
  end
  val = val + table.count(data.SF.Nahkampf:getlist("Ausweichen"), true) * 3
  if data.Nachteile.Behaebig then
    val = val - 1
  elseif data.Vorteile.Flink and be < 5 then
          val = val + 1
        end
  local akrobatik = table.find(data.Talente.Koerper, "Akrobatik", "Name")
  if akrobatik ~= nil and #akrobatik >= 6 and akrobatik.TaW ~= "" then
    val = val + math.max((akrobatik.TaW - 9) // 3, 0)
      end
  tex.sprint(-2, val - be)
end

function kampfbogen.trefferzonen()
  silhouette(data:silhouette(common.current_page))
end

function kampfbogen.energieleiste(label, val)
  tex.sprint(-2, label)
  val = tonumber(val)
  if val == nil then
    tex.sprint("&&&&")
  else
    for i=1,4 do
      tex.sprint("&", math.round(val / i))
    end
  end
  tex.sprint("&")
end

function kampfbogen.optionalleiste(label, val)
  if val ~= "" and val ~= 0 then
    tex.sprint([[\\ \hline ]])
    tex.sprint(-2, label)
    tex.sprint("&")
    tex.sprint(-2, val)
    tex.sprint([[& \multicolumn{4}{l}{}]])
  end
end

function kampfbogen.ini()
  local val = data:cur("INI")
  if val ~= "" then
    tex.sprint(-2, val, " + INI(Waffe, Schild, Parierwaffe) − BE + ")
    common.schaden.render(
      {dice=data.SF.Nahkampf.Klingentaenzer and 2 or 1, die=6})
  end
end

return kampfbogen
