# XQuery

<!-- Area: Text and terminals -->

XQuery 3.1 compiler and evaluator with direct bidirectional XQueryX 3.1 XML AST
conversion, XQuery Update Facility 3.0 functional immutable updates, and XPath
and XQuery Full Text 3.0 positional search over `lib/xdm`, `lib/xpath`, and
`lib/xsd`.

`XQuery` parses and evaluates XQuery 3.1 main and library modules, prologs
(namespaces, boundary-space, collations, base URI, construction/ordering/empty
order, copy-namespaces, decimal formats, external variables, `%public`/`%private`/
`%updating` functions, context item declarations, and `output:*` serialization
options mapped to `XdmSerialize.params`), generalized FLWOR clauses in any 3.1
order (`for` with `allowing empty`/`at`/`score`, `let`, `tumbling window` and
`sliding window`, `where`, `group by`, `order by`, `count`), direct and computed
XML constructors with fresh distinct node identity per evaluation, `switch`,
`typeswitch`, `try`/`catch`, `validate` via `Xsd`, string constructors, maps,
arrays, arrows, lookups, and higher-order functions delegating F&O 3.1 built-ins
to `XPathEval`.

`toXQueryX`, `compileXQueryX`, and `toXQuerySurface` provide a direct
bidirectional codec between the shared AST, W3C XQueryX 3.1 XML
(`http://www.w3.org/2005/XQueryX`), and surface XQuery 3.1 syntax. Gating
`withUpdate true` enables XQuery Update Facility 3.0 (`insert`, `delete`,
`replace`, `replace value of`, `rename`, `%updating`, `copy`/`modify`/`return`,
`transform with`), static `XUST0001`/`XUST0002` classification, PUL conflict
checks (`XUDY0014`..`XUDY0024`), and functional immutable `applyUpdates` with
optional `Xsd` revalidation. Gating `withFullText true` enables Full Text 3.0
`contains text` and `score`, UAX #29 tokenization, NFD diacritics stripping,
wildcards, built-in English Porter2 stemming, pluggable `ft_linguistic`
callbacks, full positional `AllMatches` interval algebra, and BM25 scoring.
