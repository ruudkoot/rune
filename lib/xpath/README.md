# XPath

<!-- Area: Text and terminals -->

XML Path Language (XPath) 3.1 parser, typed sequence evaluator, collations,
shared expression evaluation core, and Functions and Operators (F&O) 3.1
built-in function library over `lib/xdm`.

`XPath` compiles and evaluates XPath 3.1 expressions against immutable `Xdm`
trees, atomic values, maps, arrays, and higher-order function items. Its
context-sensitive parser handles all 35+ unreserved contextual keywords,
EQNames (`Q{uri}local`), nested `(: ... :)` comments, `for`/`let`/`some`/
`every`/`if`, all 13 axes with reverse-axis proximity numbering in predicates,
simple maps (`!`), arrow expressions (`=>`), postfix and unary lookup (`?`),
partial function application, inline functions, and map/array constructors.
External resource resolution defaults to `Deny` with configurable step, call
depth, and regex limits, and hooks support custom functions, collations, XSLT
context items, `fn:transform`, and XSD user-defined atomic types. `XPathEval`
exposes the shared sequence-type matching and coercion, atomization, effective
boolean value, comparisons, deep equality, document-order sorting, collations,
axis evaluation, and built-in F&O 3.1 dispatch (`fn:`, `math:`, `map:`,
`array:`, and `xs:`) for downstream `lib/xsd`, `lib/xquery`, and `lib/xslt`
processors.
