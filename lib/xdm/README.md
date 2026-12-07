# XDM

<!-- Area: Text and terminals -->

XQuery and XPath Data Model (XDM) 3.1, XML Schema (XSD) 1.1 Part 2 built-in
atomic types and exact decimal arithmetic, preorder-indexed `TinyTree` node
storage, persistent maps and arrays, and XSLT and XQuery Serialization 3.1.

`XdmDecimal` provides exact base-10 arithmetic over arbitrary-precision
unscaled integers (`IntInf.int`) with XPath half-toward-positive-infinity and
half-to-even rounding. `XdmAtomic` implements all 46 XSD 1.1 built-in atomic
types, the 7-property proleptic Gregorian date/time and duration model
(including year `0000`, `24:00:00` normalization and Appendix E calendar
arithmetic), the F&O 3.1 section 19 cast matrix, and exact rational
`op:same-key` comparison. `Xdm` implements immutable preorder-indexed
`TinyTree` documents constructible from XML documents or in a single pass from
streaming XML readers, all 13 XPath axes, lazy sequences, persistent maps and
arrays, and higher-order function items. `XdmSerialize` implements Serialization
3.1 sequence normalization, character maps, Unicode normalization, encodings
and all six output methods (`xml`, `xhtml`, `html`, `text`, `json` and
`adaptive`).
