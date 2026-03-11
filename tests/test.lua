local function add_project_lua_path()
  local source = debug.getinfo(1, "S").source
  local script_path = source:sub(1, 1) == "@" and source:sub(2) or arg[0] or ""
  local script_dir = script_path:match("^(.*[/\\])") or "./"
  local root_dir = script_dir:gsub("[^/\\]+[/\\]?$", "")
  if root_dir == "" then
    root_dir = "./"
  end

  package.path = table.concat({
    root_dir .. "lua/?.lua",
    root_dir .. "lua/?/init.lua",
    package.path,
  }, ";")
end

add_project_lua_path()

local xml2lua = require("xml2lua")

local xml = [[
<?xml version="1.0"?>
<root enabled="true">
  <user id="42">
    <name>Olga</name>
    <skills>
      <skill>Lua</skill>
      <skill>XML</skill>
    </skills>
  </user>
  <message>Hello &amp; goodbye</message>
  <empty />
</root>
]]

local document = xml2lua.parse(xml)

assert(document.root._attr.enabled == "true")
assert(document.root.user._attr.id == "42")
assert(document.root.user.name == "Olga")
assert(document.root.user.skills.skill[1] == "Lua")
assert(document.root.user.skills.skill[2] == "XML")
assert(xml2lua.is_array(document.root.user.skills.skill))
assert(document.root.message == "Hello & goodbye")
assert(document.root.empty == "")

local with_mixed_content = xml2lua.parse("<note>Hello <b>Lua</b> world</note>")

assert(with_mixed_content.note._text == "Hello  world")
assert(with_mixed_content.note.b == "Lua")
assert(xml2lua.parse("<value>42</value>", { wrap_root = false }) == "42")
assert(xml2lua.parse("<root>&#9731;</root>").root == "\226\152\131")

print("All tests passed")
