## Proto翻译中
```dataview
TABLE
  file.folder AS "分类"
FROM "Proto世界语篇"
WHERE proto翻译 = true AND file.name != "proto索引"
SORT file.folder ASC, file.name ASC
```

## Classic翻译中
```dataview
TABLE
  file.folder AS "分类"
FROM "Proto世界语篇"
WHERE classic翻译 = true AND file.name != "proto索引"
SORT file.folder ASC, file.name ASC
```

## Proto未翻译
```dataview
TABLE
  file.folder AS "分类"
FROM "Proto世界语篇"
WHERE proto翻译 = false AND file.name != "proto索引"
SORT file.folder ASC, file.name ASC
```

## Classic未翻译
```dataview
TABLE
  file.folder AS "分类"
FROM "Proto世界语篇"
WHERE classic翻译 = false AND file.name != "proto索引"
SORT file.folder ASC, file.name ASC
```

## Proto已翻译
```dataview
TABLE
  file.folder AS "分类"
FROM "Proto世界语篇"
WHERE proto翻译 = null AND file.name != "proto索引"
SORT file.folder ASC, file.name ASC
```

## Classic已翻译
```dataview
TABLE
  file.folder AS "分类"
FROM "Proto世界语篇"
WHERE classic翻译 = null AND file.name != "proto索引"
SORT file.folder ASC, file.name ASC
```
