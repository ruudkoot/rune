# CSS

<!-- Area: Text and terminals -->

Non-rendering W3C CSS parsing, value evaluation, selector matching, media query
evaluation, structured stylesheets, and Level 4 cascading over `Xml.document`.

`CssSyntax` implements CSS Syntax Level 3 preprocessing, tokenization of all
standard token kinds with hex escape decoding, error-recovering component-value,
declaration, and stylesheet parsers, and lossless, minified, and `Pretty`-backed
formatters.

`CssValue` parses and resolves CSS Values and Units Level 3 and Level 4 lengths,
angles, times, frequencies, resolutions, URLs, colors (via `Color`), numeric
lists, dimensional `calc`/`min`/`max`/`clamp` expressions, and shorthand
expansion including SVG `marker` and CSS `font`.

`CssSelect` parses and matches Selectors Level 3 and Level 4 (including `An+B`,
`:is`, `:where`, `:not`, `:has`, namespace prefixes, and attribute case flags)
with Level 4 specificity calculation over `XmlCursor.cursor`.

`CssMedia`, `CssSheet`, and `CssCascade` provide Media Queries Level 4 boolean
evaluation, structured `@media`/`@supports`/`@namespace`/`@import`/`@font-face`/
`@keyframes` stylesheets, and Level 4 origin/importance/specificity cascading
with a built-in SVG 1.1/2 property registry and cycle-checked `--*`/`var(...)`
substitution.
