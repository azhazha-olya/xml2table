local xml2lua = {
  _VERSION = "0.1.0",
}

local array_mt = {
  __name = "xml2lua.array",
}

local Parser = {}
Parser.__index = Parser

local function encode_codepoint(number)
  if number < 0 or number > 0x10FFFF then
    return nil
  end

  if number >= 0xD800 and number <= 0xDFFF then
    return nil
  end

  if number <= 0x7F then
    return string.char(number)
  end

  if number <= 0x7FF then
    local b1 = 0xC0 + math.floor(number / 0x40)
    local b2 = 0x80 + (number % 0x40)
    return string.char(b1, b2)
  end

  if number <= 0xFFFF then
    local b1 = 0xE0 + math.floor(number / 0x1000)
    local b2 = 0x80 + (math.floor(number / 0x40) % 0x40)
    local b3 = 0x80 + (number % 0x40)
    return string.char(b1, b2, b3)
  end

  local b1 = 0xF0 + math.floor(number / 0x40000)
  local b2 = 0x80 + (math.floor(number / 0x1000) % 0x40)
  local b3 = 0x80 + (math.floor(number / 0x40) % 0x40)
  local b4 = 0x80 + (number % 0x40)
  return string.char(b1, b2, b3, b4)
end

local function decode_entity(entity)
  local named = {
    amp = "&",
    apos = "'",
    gt = ">",
    lt = "<",
    quot = '"',
  }

  if named[entity] then
    return named[entity]
  end

  local base
  local number

  if entity:sub(1, 2) == "#x" or entity:sub(1, 2) == "#X" then
    base = 16
    number = tonumber(entity:sub(3), base)
  elseif entity:sub(1, 1) == "#" then
    base = 10
    number = tonumber(entity:sub(2), base)
  end

  if number then
    local char = encode_codepoint(number)
    if char then
      return char
    end
  end

  return "&" .. entity .. ";"
end

local function decode_entities(text)
  return (text:gsub("&(.-);", decode_entity))
end

local function collapse_text(parts, trim_text)
  if #parts == 0 then
    return nil
  end

  local text = table.concat(parts)

  if trim_text then
    text = text:match("^%s*(.-)%s*$")
  end

  if text == "" then
    return nil
  end

  return text
end

local function make_array(first, second)
  return setmetatable({ first, second }, array_mt)
end

function xml2lua.is_array(value)
  return type(value) == "table" and getmetatable(value) == array_mt
end

function Parser:new(input, options)
  return setmetatable({
    input = input,
    len = #input,
    options = options or {},
    pos = 1,
  }, self)
end

function Parser:starts_with(fragment)
  return self.input:sub(self.pos, self.pos + #fragment - 1) == fragment
end

function Parser:current()
  if self.pos > self.len then
    return ""
  end

  return self.input:sub(self.pos, self.pos)
end

function Parser:skip_whitespace()
  local _, last = self.input:find("^%s+", self.pos)
  if last then
    self.pos = last + 1
  end
end

function Parser:error(message)
  local line = 1
  local column = 1

  for index = 1, math.min(self.pos - 1, self.len) do
    if self.input:sub(index, index) == "\n" then
      line = line + 1
      column = 1
    else
      column = column + 1
    end
  end

  error(("xml2lua parse error at line %d, column %d: %s"):format(line, column, message), 0)
end

function Parser:consume(fragment)
  if not self:starts_with(fragment) then
    self:error(("expected '%s'"):format(fragment))
  end

  self.pos = self.pos + #fragment
end

function Parser:parse_name()
  local name = self.input:match("^[:A-Z_a-z][:%w%._%-]*", self.pos)
  if not name then
    self:error("expected tag or attribute name")
  end

  self.pos = self.pos + #name
  return name
end

function Parser:parse_attribute_value()
  local quote = self:current()
  if quote ~= '"' and quote ~= "'" then
    self:error("expected quoted attribute value")
  end

  self.pos = self.pos + 1

  local start = self.pos
  while self.pos <= self.len and self:current() ~= quote do
    self.pos = self.pos + 1
  end

  if self.pos > self.len then
    self:error("unterminated attribute value")
  end

  local value = self.input:sub(start, self.pos - 1)
  self.pos = self.pos + 1

  return decode_entities(value)
end

function Parser:parse_attributes()
  local attributes = nil

  while true do
    self:skip_whitespace()
    local current = self:current()

    if current == "/" or current == ">" or current == "" then
      break
    end

    local name = self:parse_name()

    self:skip_whitespace()
    self:consume("=")
    self:skip_whitespace()

    attributes = attributes or {}
    attributes[name] = self:parse_attribute_value()
  end

  return attributes
end

function Parser:parse_comment()
  local close = self.input:find("-->", self.pos + 4, true)
  if not close then
    self:error("unterminated comment")
  end

  self.pos = close + 3
end

function Parser:parse_processing_instruction()
  local close = self.input:find("?>", self.pos + 2, true)
  if not close then
    self:error("unterminated processing instruction")
  end

  self.pos = close + 2
end

function Parser:parse_declaration()
  local quote
  local bracket_depth = 0

  self.pos = self.pos + 2

  while self.pos <= self.len do
    local current = self:current()

    if quote then
      if current == quote then
        quote = nil
      end
    else
      if current == '"' or current == "'" then
        quote = current
      elseif current == "[" then
        bracket_depth = bracket_depth + 1
      elseif current == "]" and bracket_depth > 0 then
        bracket_depth = bracket_depth - 1
      elseif current == ">" and bracket_depth == 0 then
        self.pos = self.pos + 1
        return
      end
    end

    self.pos = self.pos + 1
  end

  self:error("unterminated declaration")
end

function Parser:parse_cdata()
  local start = self.pos + 9
  local close = self.input:find("]]>", start, true)
  if not close then
    self:error("unterminated CDATA section")
  end

  local content = self.input:sub(start, close - 1)
  self.pos = close + 3

  return content
end

function Parser:parse_text()
  local next_tag = self.input:find("<", self.pos, true)
  local text

  if next_tag then
    text = self.input:sub(self.pos, next_tag - 1)
    self.pos = next_tag
  else
    text = self.input:sub(self.pos)
    self.pos = self.len + 1
  end

  return decode_entities(text)
end

function Parser:skip_misc()
  while true do
    self:skip_whitespace()

    if self:starts_with("<!--") then
      self:parse_comment()
    elseif self:starts_with("<?") then
      self:parse_processing_instruction()
    elseif self:starts_with("<!") and not self:starts_with("<![CDATA[") then
      self:parse_declaration()
    else
      break
    end
  end
end

function Parser:parse_element()
  self:consume("<")

  if self:current() == "/" then
    self:error("unexpected closing tag")
  end

  local name = self:parse_name()
  local attributes = self:parse_attributes()

  self:skip_whitespace()

  if self:starts_with("/>") then
    self.pos = self.pos + 2
    return {
      attributes = attributes,
      children = {},
      name = name,
      text_parts = {},
    }
  end

  self:consume(">")

  local node = {
    attributes = attributes,
    children = {},
    name = name,
    text_parts = {},
  }

  while self.pos <= self.len do
    if self:starts_with("</") then
      self.pos = self.pos + 2
      self:skip_whitespace()

      local close_name = self:parse_name()
      if close_name ~= name then
        self:error(("expected closing tag </%s>, got </%s>"):format(name, close_name))
      end

      self:skip_whitespace()
      self:consume(">")

      return node
    end

    if self:starts_with("<!--") then
      self:parse_comment()
    elseif self:starts_with("<![CDATA[") then
      node.text_parts[#node.text_parts + 1] = self:parse_cdata()
    elseif self:starts_with("<?") then
      self:parse_processing_instruction()
    elseif self:starts_with("<!") then
      self:parse_declaration()
    elseif self:starts_with("<") then
      node.children[#node.children + 1] = self:parse_element()
    else
      node.text_parts[#node.text_parts + 1] = self:parse_text()
    end
  end

  self:error(("missing closing tag </%s>"):format(name))
end

local function compact_node(node, options)
  local trim_text = options.trim_text ~= false
  local text = collapse_text(node.text_parts, trim_text)
  local has_attributes = node.attributes ~= nil
  local has_children = #node.children > 0

  if not has_attributes and not has_children then
    return text or ""
  end

  local result = {}

  if has_attributes then
    result._attr = node.attributes
  end

  if text ~= nil then
    result._text = text
  end

  for index = 1, #node.children do
    local child = node.children[index]
    local key = child.name
    local value = compact_node(child, options)
    local existing = result[key]

    if existing == nil then
      result[key] = value
    elseif xml2lua.is_array(existing) then
      existing[#existing + 1] = value
    else
      result[key] = make_array(existing, value)
    end
  end

  return result
end

function xml2lua.parse(xml_text, options)
  assert(type(xml_text) == "string", "xml2lua.parse expects XML text as a string")

  options = options or {}

  if xml_text:sub(1, 3) == "\239\187\191" then
    xml_text = xml_text:sub(4)
  end

  local parser = Parser:new(xml_text, options)

  parser:skip_misc()

  if parser.pos > parser.len then
    parser:error("document is empty")
  end

  local root = parser:parse_element()

  parser:skip_misc()

  if parser.pos <= parser.len then
    parser:error("unexpected content after root element")
  end

  local compact = compact_node(root, options)

  if options.wrap_root == false then
    return compact
  end

  return {
    [root.name] = compact,
  }
end

return xml2lua
