-- Rounds to the nearest integer. Halfway cases are arounded _away_ from zero.
function math.round(x)
  local integral, fractional = math.modf(x)
  if fractional >= 0.5 then
    return integral + 1
  elseif fractional <= -0.5 then
    return integral - 1
  end
  return integral
end


-- Find item `x` in a sequential table and returns its index or `nil` if such an
-- item doesn't occur.
--
-- If `key` is specified and a function, it is called for each list item until
-- its return value equals `x`. Returns the index of the matching item as well
-- as the matching item itself.
--
-- If `key` is specified and *not* a funtion, looks up the entry `key` in each
-- list item until it matches `x`.
function table:find(x, key)
  if key == nil then
    for i, v in ipairs(self) do
      if v == x then
        return i
      end
    end
  elseif type(key) == "function" then
    for i, v in ipairs(self) do
      if key(v) == x then
        return i, v
      end
    end
  else
    for i, v in ipairs(self) do
      if v[key] == x then
        return i, v
      end
    end
  end
  return nil
end


function table:count(x, key)
  local count = 0
  if key == nil then
    for i, v in ipairs(self) do
      if v == x then
        count = count + 1
      end
    end
  elseif type(key) == "function" then
    for i, v in ipairs(self) do
      if key(v) == x then
        count = count + 1
      end
    end
  else
    for i, v in ipairs(self) do
      if v[key] == x then
        count = count + 1
      end
    end
  end
  return count
end


function table:update(src)
  for k, v in pairs(src) do
    self[k] = v
  end
  return self
end


function table:copy(meta)
  local dest = table.update({}, self)
  if meta then
    setmetatable(dest, getmetatable(self))
  end
  return dest
end


function table:deepcopy(meta)
  local dest = {}
  for k, v in pairs(self) do
    if type(v) == "table" then
      v = table.deepcopy(v, meta)
    end
    dest[k] = v
  end
  if meta then
    setmetatable(dest, getmetatable(self))
  end
  return dest
end


function table:copy_keys(source, ...)
  local keys = ...
  if type(keys) ~= "table" then
    keys = {...}
  end
  for _, key in ipairs(keys) do
    self[key] = source[key]
  end
  return self
end


local table_mt = table.copy(table)
table_mt.__index = table_mt


function table.new(items)
  if items == nil then
    items = {}
  else
    assert(type(items) == "table")
  end
  setmetatable(items, table_mt)
  return items
end
