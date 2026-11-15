require("stdext")
local data = require("data")
local schema = require("schema")

local common = {}

function common.p(fstr, ...)
  tex.sprint(string.format(string.gsub(fstr, "\n", ""), unpack({...})))
end

function common.row(output_funcs, ...)
  for i, s in ipairs({...}) do
    if i ~= 1 then
      tex.print([[& ]])
    end
    if output_funcs ~= nil and output_funcs[i] ~= nil then
      output_funcs[i](s)
    else
      tex.sprint(-2, s)
    end
  end
end

function common.fixed_length_row(l, prepend_empty)
  return function(output_funcs, v)
    desired_num = prepend_empty and l - 1 or l
    values = {unpack(v, 1, desired_num)}
    while #values < desired_num do
      table.insert(values, "")
    end
    if prepend_empty then
      common.row(output_funcs, "", unpack(values))
    else
      common.row(output_funcs, unpack(values))
    end
  end
end

function common.header_row(height, font, ...)
  tex.sprint(string.format([[\setarstrut{\%s}]], height, height))
  for i, v in ipairs({...}) do
    if i ~= 1 then
      tex.sprint("&")
    end

    if type(v) == "table" then
      tex.sprint(string.format([[\multicolumn{%s}{%s}{]], v[1], v[2]))
      content = v[3]
    else
      content = v
    end
    tex.sprint("\\" .. font .. "{}")
    tex.sprint(-2, content)
    if type(v) == "table" then
      tex.sprint("}")
    end
  end
  tex.sprint([[\\ \restorearstrut]])
end

local function pad_value(t, i)
  tex.sprint([[\parbox[c][1.67em]{\textwidth-\tabcolsep}{\normalfont ]])
  if i <= #t then
    tex.sprint(-2, t[i])
  end
  tex.sprint[[}]]
end

function common.padded_values(t, max_items, name)
  local items = {unpack(t, 1, max_items)}
  if #items + #t.Magisch <= max_items then
    for i,v in ipairs(t.Magisch) do
      table.insert(items, v)
    end
  end
  for i=1,max_items do
    if i ~= 1 then
      tex.sprint([[\\ \hline]])
    end
    pad_value(items, i)
  end
end

function common.inner_rows(v, num_items, num_rows, output_funcs)
  if num_rows == nil then
    num_rows = #v
  end
  if num_rows > 0 then
    local empty_line = string.rep("&", math.max(num_items - 1, 0))
    local my_row = num_items > 1 and common.fixed_length_row(num_items, false) or common.row
    for i = 1, num_rows do
      if i > #v then
        tex.sprint(empty_line)
      else
        my_row(output_funcs, v[i])
      end
      if i ~= num_rows then
        tex.sprint([[\\ \hline\relax]])
      end
    end
  end
end

function common.segnungen(items)
  local first = true
  for _, s in ipairs(items) do
    if getmetatable(s).name == "Segnung" then
      tex.sprint(-2, first and "" or ", ", s.Name)
      first = false
      if s.Seite ~= "" then
        tex.sprint([[ {\tiny ]])
        tex.sprint(-2, tostring(s.Seite))
        tex.sprint("}")
      end
    end
  end
end

local grad_disp = {"0", "I", "II", "III", "IV", "V", "VI"}

function common.liturgien(items, num_rows)
  local actual_rows = 0
  for _, l in ipairs(items) do
    if getmetatable(l).name == "Liturgie" then
      actual_rows = actual_rows + 1
    end
  end

  local printed = 0
  for _, l in ipairs(items) do
    if getmetatable(l).name ~= "Liturgie" then
      goto continue
    end
    printed = printed + 1
    tex.sprint(-2, l.Seite)
    tex.sprint("&")
    tex.sprint(-2, l.Name)
    tex.sprint("&")
    for j, g in ipairs(l.Grade) do
      if j > 1 then
        tex.sprint(-2, ", ")
      end
      tex.sprint(-2, grad_disp[g + 1])
    end
    if printed ~= actual_rows then
      tex.sprint([[\\ \hline]])
    end
    ::continue::
  end
  for i = actual_rows + 1, num_rows do
    tex.sprint([[\\ \hline &&]])
  end
end

-- spec = {
--   name="whatev", rows = 23, cols = 42, col="", baselinestretch=1.35,
--   preamble="", hspace="10pt", fontsize={8,12}, delimiter="; "
-- }
function common.multiline_content(spec, ...)
  local n_blocks = 0
  local delimiter = spec.delimiter or "; "
  if spec.cols ~= nil and spec.cols > 1 then
    tex.sprint(string.format([[\multicolumn{%d}{%s}{]], spec.cols, spec.col))
    n_blocks = n_blocks + 1
  end
  if spec.rows > 1 then
    tex.sprint(string.format(
      [[\multirow[t]{%d}{=}{\renewcommand{\baselinestretch}{%f}]],
      spec.rows, spec.baselinestretch))
    n_blocks = n_blocks + 1
  end
  if spec.rows > 1 or spec.fontsize ~= nil then
    tex.sprint([[\normalfont]])
  end
  if spec.fontsize ~= nil then
    tex.sprint(string.format(
      [[\fontsize{%d}{%d}\selectfont]],
      spec.fontsize[1], spec.fontsize[2]))
  end
  if spec.preamble ~= nil and spec.preamble ~= "" then
    tex.sprint(string.format(
      [[\textmansontt{\textbf{%s}}\hspace{%s}]], spec.preamble, spec.hspace))
  end

  local first = true
  local seen_empty = false
  for _, values in ipairs {...} do
    if type(values) == "table" and values.sprint == nil then
      for i,container in ipairs(values.value) do
        local v = container:get()
        local is_table = type(v) == "table"
        if is_table and getmetatable(v) == nil then
          if #v ~= 0 then
            tex.error(string.format(
              "nested table in '%s' is not empty!", spec.name))
          end
          if seen_empty or first then
            tex.sprint([[\newline]])
          else
            seen_empty = true
          end
        elseif not (is_table and v.skip) then
          if not first then
            tex.sprint(seen_empty and [[\newline]] or delimiter)
          end
          first = (v == "")
          seen_empty = false
          if container.sprint then
            container:sprint()
          else
            if (not is_table) and getmetatable(container) ~= values.inner then
              tex.sprint(-2, container.label or container.name, " ")
            end
            tex.sprint(-2, tostring(v))
          end
        end
      end
    elseif values ~= nil then
      if not first then
        tex.sprint(-2, delimiter)
      end
      if values.sprint then
        values:sprint()
      else
        tex.sprint(-2, values)
      end
      first = (values == "")
    end
  end
  tex.sprint(
    string.rep("}", n_blocks),
    string.rep([[\\\hline]] .. "\n", spec.rows - 1),
    [[\\]])
end

function common.checkbox(checked)
  tex.sprint(checked and [[$\boxtimes$]] or [[$\square$]])
end

function common.checkboxlist(items)
  for i, item in ipairs(items) do
    if type(item[1]) == "table" then
      for j = 1, #item[1] do
        common.checkbox(item[2][j])
        tex.sprint(-2, " " .. item[1][j])
        if j ~= #item[1] then
          tex.sprint("/ ")
        end
      end
    else
      common.checkbox(item[2])
      tex.sprint(-2, " " .. item[1])
    end
    if i ~= #items then
      tex.sprint([[,\hspace{5pt}]])
    end
  end
end

function common.ritualkenntnis(items, count)
  tex.sprint([[{\normalfont\normalsize\setlength{\arrayrulewidth}{1pt}
    \begin{NiceTabular}{p{3.7cm}@{(}x{3.2cm}@{):\hspace{2pt}}x{0.7cm}x{0.5cm}}]])
  for i,v in ipairs(items) do
    tex.sprint(string.format([[\large\mansontt\bfseries Ritualkenntnis & %s & %s & \color{gray}\bfseries %s \\ \cline{3-3} ]], v.Name, v.Wert, v.Steigerung))
    if i ~= count then
      tex.sprint([[\multicolumn{3}{c}{}\\[-12pt] ]])
    end
  end
  for i=#items+1,count do
    tex.sprint([[\large\mansontt\bfseries Ritualkenntnis & & & \\ \cline{3-3} ]])
    if i ~= count then
      tex.sprint([[\multicolumn{3}{c}{}\\[-9pt] ]])
    end
  end
  tex.sprint([[\end{NiceTabular}}]])
end

local value_line = {
  labels = {
    AT = "AT-Basiswert", PA = "PA-Basiswert", FK = "FK-Basiswert",
    eGS = "Effektive GS", BE = "BE",
    AP_Gesamt = {"Gesamt", data.AP.Gesamt},
    AP_Eingesetzt = {"Eingesetzt", data.AP.Eingesetzt},
    AP_Guthaben = {"Guthaben", data.formulae.AP:eval(data)}
  }
}

setmetatable(value_line.labels, {
  __call = function(self, name)
    res = self[name]
    return res ~= nil and res or name
  end
})

function value_line.render(self, items, hspace, v_len, value_fmts)
  if v_len == nil then
    v_len = "1cm"
  end
  if type(value_fmts) ~= "table" then
    value_fmts = {value_fmts}
  end

  tex.sprint(
    [[\bgroup\setlength{\tabcolsep}{0pt}\begin{tabular}{]],
    string.format("lx{%s}", v_len):rep(#items),
    "}")
  for i, p in ipairs(items) do
    if i ~= 1 then
      tex.sprint([[&\hspace{]], hspace, "}")
    end
    tex.sprint([[\textmansontt{\bfseries ]])
    local info = self.labels(p)
    local label, value
    if type(info) == "table" then
      label, value = table.unpack(info)
    else
      label, value = info, data:cur(p)
    end

    local fmt = value_fmts[math.min(i, #value_fmts)]
    if fmt == nil then
      value = tostring(value)
    elseif type(fmt) == "string" then
      value = fmt:format(value)
    else
      value = fmt(value)
    end

    tex.sprint(-2, label, ":")
    tex.sprint("} & ")
    tex.sprint(-2, value)
  end
  tex.print([[\end{tabular}\egroup]])
end

common.value_line = value_line

local pages_source = {
  Front             = "frontseite.tex",
  Talentliste       = "talentbogen.tex",
  Kampfbogen        = "kampfbogen.tex",
  Ausruestungsbogen = "ausruestung.tex",
  Liturgiebogen     = "liturgien.tex",
  Zauberdokument    = "zauberdokument.tex",
  Zauberliste       = "zauberliste.tex",
  Ereignisliste     = "ereignisse.tex",
}

function common.pages()
  local pages = data.Layout.value
  local pages_def = get_extra_args()[1]

  -- build custom page list if specified
  if pages_def ~= nil and pages_def ~= "" then
    local name2idx = {}
    for i, p in ipairs(pages) do
      name2idx[getmetatable(p).name] = i
    end
    pages = {}
    for name in pages_def:gmatch("%w+") do
      local i = name2idx[name]
      if i == nil then
        tex.error("unknown layout page type: " .. name)
      end
      table.insert(pages, i)
    end
  end

  for i, p in ipairs(pages) do
    if type(p) == "number" then
      i = p
      p = data.Layout[i]
    end
    local pKind = getmetatable(p).name
    tex.print(
      string.format([[\directlua{common.current_page = data.Layout[%d]}]], i),
      string.format([[\input{%s}]], pages_source[pKind]))
  end
end

function get_extra_args(args)
  if args == nil then args = arg end
  local n = 0
  local extra_args = {}
  for _, arg in ipairs(args) do
    if arg:find("^%-") ~= fail then
      -- ignore
    elseif arg:find("\\", 1, true) ~= fail then
      return nil
    else
      n = n + 1
      if n > 2 then
        table.insert(extra_args, arg)
      end
    end
  end
  return extra_args
end

function common.render_delta(input)
  if type(input) == "number" then
    local sign
    if input >= 0.5 then
      sign = "+"
    elseif input <= -0.5 then
      sign = "−"
    else
      sign = ""
    end
    input = string.format("%s%d", sign, math.round(math.abs(input)))
  end
  tex.sprint(-2, input)
end

function common.merkmalliste(input, zauber)
  local first = true
  local ret = ""
  if zauber ~= nil then
    for _, v in ipairs(zauber) do
      if first then
        first = false
      else
        ret = ret .. ", "
      end
      ret = ret .. v
    end
  end
  for _, v in ipairs(input) do
    if first then
      first = false
    else
      ret = ret .. ", "
    end
    local mt = getmetatable(v)
    if mt.name == "Daemonisch" or mt.name == "Elementar" then
      ret = ret .. (mt.name == "Daemonisch" and "Dämonisch" or "Elementar")
      if #v > 0 then
        ret = ret .. " ("
        local f = true
        for _, s in ipairs(v) do
          if f then f = false else ret = ret .. ", " end
          ret = ret .. s
        end
        ret = ret .. ")"
      end
    else
      ret = ret .. v
    end
  end
  return ret
end

local function merge(l, d)
  for i=1,2 do
    if d ~= nil and #d >= i then
        table.insert(l, d[i])
    else
        table.insert(l, "")
    end
  end
end

function common.proviant_vermoegen()
  local content = {}
  for i=1,common.current_page.ProviantVermoegen.Gezaehlt do
      local l = {}
      merge(l, data.Proviant[i])
      merge(l, data.Vermoegen[i])
      table.insert(content, l)
  end

  common.inner_rows(content, 4)
end

-- Truncating integer division
function common.div_trunc(numerator, denominator)
  local quotient = numerator // denominator
  if quotient < 0 and numerator % denominator ~= 0 then
    quotient = quotient + 1
  end
  return quotient
end


common.schaden = {
  patterns = {"^([0-9]+)[A]?$", table.unpack(schema.Schaden.patterns)},
}

function common.schaden.parse(input)
  local match = nil
  for _, pattern in ipairs(common.schaden.patterns) do
    match = table.pack(string.match(input, pattern))
    if #match > 0 then
      break
    end
  end
  if match == nil or #match == 0 then
    tex.error(string.format("Ungültige TP-Spezifikation: %q", input))
  end

  assert(#match <= 3)
  local result = {
    dice=1, die=6, num=0,
    tpa=(string.find(input, "A", #input, true) ~= nil)
  }
  if #match == 1 or #match == 3 then
    result.num = tonumber(table.remove(match)) or 0
  end
  for i, k in ipairs({"dice", "die"}) do
    if match[i] ~= "" then
      result[k] = tonumber(match[i]) or 0
    end
  end
  return result
end

function common.schaden.render(tp)
  local has_die = (tp.dice or 0) ~= 0 and (tp.die or 0) ~= 0
  if has_die then
    tex.sprint(-2, tp.dice)
    if tp.die == 6 or tp.die == 20 then
      tex.sprint(string.format(
        [[\,\raisebox{-.1ex}{\faIcon{dice-d%d}}\,]], tp.die))
    else
      tex.sprint(-2, "W", tp.die)
    end
  end
  if tp.num and not (has_die and tp.num == 0) then
    local sign = ""
    if tp.num < 0 then
      sign = "$-$"
    elseif has_die then
      sign = "$+$"
    end
    tex.sprint(
      sign, sign ~= "" and [[\hspace{.08em}]] or "",
      math.abs(math.round(tp.num)))
  end
  if tp.tpa then
    tex.sprint([[\,\raisebox{-.1ex}{\AusdauerschadenSymbol}]])
  end
end

function common.schaden.tp_kk(schwelle, schritt, cur_kk)
  if schwelle ~= nil and schritt ~= nil and schritt > 0 then
    if cur_kk == nil then
      cur_kk = data:cur("KK")
    end
    if cur_kk ~= "" then
      return common.div_trunc(cur_kk - schwelle, schritt)
    end
  end
  return 0
end

function common.schaden.mod(tp, schwelle, schritt)
  local cur_kk = data:cur("KK")
  if cur_kk == "" then
    return nil
  end
  tp.num = tp.num + common.schaden.tp_kk(schwelle, schritt, cur_kk)
  return tp
end

return common
