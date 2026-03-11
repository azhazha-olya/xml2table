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

local source = [=[
<?xml version="1.0" encoding="UTF-8"?>
<catalog>
  <book id="1">
    <title>Programming in Lua</title>
    <author>
      <name>Roberto Ierusalimschy</name>
    </author>
  </book>
  <book id="2">
    <title><![CDATA[Lua & XML]]></title>
    <author>
      <name>Example Author</name>
    </author>
    <tag>lua</tag>
    <tag>xml</tag>
  </book>
</catalog>
]=]

local document = xml2lua.parse(source)

print(document.catalog.book[1].title)
print(document.catalog.book[1]._attr.id)
print(document.catalog.book[2].author.name)
print(document.catalog.book[2].tag[1], document.catalog.book[2].tag[2])
