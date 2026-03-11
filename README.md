# xml2lua

Небольшая Lua-библиотека для разбора XML без внешних зависимостей.

## Структура

```text
.
├── lua/xml2lua.lua
├── examples/basic.lua
└── tests/test.lua
```

## Подключение

Если проект лежит в репозитории как есть, добавьте каталог `lua/` в `package.path` или запускайте код через собственный bootstrap.

```lua
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local xml2lua = require("xml2lua")
```

## Пример

```lua
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local xml2lua = require("xml2lua")

local document = xml2lua.parse([[
<catalog>
  <book id="1">
    <title>Programming in Lua</title>
  </book>
  <book id="2">
    <title>Lua &amp; XML</title>
  </book>
</catalog>
]])

print(document.catalog.book[1].title)
print(document.catalog.book[1]._attr.id)
print(document.catalog.book[2].title)
```

## Результат

Для XML:

```xml
<root>
  <item id="10">first</item>
  <item id="20">second</item>
  <meta>
    <version>1.0</version>
  </meta>
</root>
```

Возвращается таблица:

```lua
{
  root = {
    item = {
      { _attr = { id = "10" }, _text = "first" },
      { _attr = { id = "20" }, _text = "second" },
    },
    meta = {
      version = "1.0"
    }
  }
}
```

## Правила структуры

- Тег только с текстом возвращается как строка.
- Атрибуты попадают в `_attr`.
- Смешанный контент сохраняет текст в `_text`.
- Повторяющиеся теги собираются в массив.
- Имена с namespace-prefix читаются как `node["ns:tag"]`.

## Опции

- `trim_text = false` отключает обрезку пробелов по краям.
- `wrap_root = false` возвращает сразу корневой узел.

## Проверка

```bash
lua tests/test.lua
lua examples/basic.lua
```
