# signature ODF_MATH

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_MATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_math\_sig.sml](../../../../lib/odf/odf_math_sig.sml) |

## Synopsis

```sml
signature ODF_MATH
structure OdfMath :> ODF_MATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfMath`](../str/OdfMath.md) | W3C MathML 2.0/3.0 Presentation Markup codec for ODF delegated onto lib/mathml (docs/plans/lib/odf.md, M4; docs/plans/lib/mathml.md, M10). | [lib/odf/odf\_math.sml](../../../../lib/odf/odf_math.sml) |

W3C MathML 2.0/3.0 Presentation Markup embedded in ODF (`Object N/content.xml`
or `.odf`) bridged bidirectionally to `lib/font` [`FontMath.math_ast`](../../font/sig/FONT_MATH.md#type-math_ast) and LaTeX.

## Interface

<pre>
signature ODF_MATH =
sig
  datatype <a href="#type-mathml">mathml</a> =
      <a href="#con-mi">Mi</a> of string
    | <a href="#con-mn">Mn</a> of string
    | <a href="#con-mo">Mo</a> of string
    | <a href="#con-mtext">Mtext</a> of string
    | <a href="#con-mspace">Mspace</a>
    | <a href="#con-mrow">Mrow</a> of mathml list
    | <a href="#con-mfrac">Mfrac</a> of {<a href="#fld-mfrac.num">num</a> : mathml, <a href="#fld-mfrac.den">den</a> : mathml, <a href="#fld-mfrac.linethickness">linethickness</a> : string option}
    | <a href="#con-msqrt">Msqrt</a> of mathml list
    | <a href="#con-mroot">Mroot</a> of {<a href="#fld-mroot.base">base</a> : mathml, <a href="#fld-mroot.index">index</a> : mathml}
    | <a href="#con-msub">Msub</a> of {<a href="#fld-msub.base">base</a> : mathml, <a href="#fld-msub.sub">sub</a> : mathml}
    | <a href="#con-msup">Msup</a> of {<a href="#fld-msup.base">base</a> : mathml, <a href="#fld-msup.sup">sup</a> : mathml}
    | <a href="#con-msubsup">Msubsup</a> of {<a href="#fld-msubsup.base">base</a> : mathml, <a href="#fld-msubsup.sub">sub</a> : mathml, <a href="#fld-msubsup.sup">sup</a> : mathml}
    | <a href="#con-munder">Munder</a> of {<a href="#fld-munder.base">base</a> : mathml, <a href="#fld-munder.under">under</a> : mathml}
    | <a href="#con-mover">Mover</a> of {<a href="#fld-mover.base">base</a> : mathml, <a href="#fld-mover.over">over</a> : mathml}
    | <a href="#con-munderover">Munderover</a> of {<a href="#fld-munderover.base">base</a> : mathml, <a href="#fld-munderover.under">under</a> : mathml, <a href="#fld-munderover.over">over</a> : mathml}
    | <a href="#con-mfenced">Mfenced</a> of {<a href="#fld-mfenced.opendelim">openDelim</a> : string, <a href="#fld-mfenced.closedelim">closeDelim</a> : string, <a href="#fld-mfenced.separators">separators</a> : string, <a href="#fld-mfenced.items">items</a> : mathml list}
    | <a href="#con-mtable">Mtable</a> of mathml list list
    | <a href="#con-mstyle">Mstyle</a> of {<a href="#fld-mstyle.variant">variant</a> : string option, <a href="#fld-mstyle.children">children</a> : mathml list}
    | <a href="#con-mraw">MRaw</a> of Xml.element
  val <a href="#val-parsedocument">parseDocument</a> : Xml.document -&gt; mathml
  val <a href="#val-writedocument">writeDocument</a> : mathml -&gt; Xml.document
  val <a href="#val-toplaintext">toPlainText</a> : mathml -&gt; string
  val <a href="#val-tofontmath">toFontMath</a> : mathml -&gt; FontMath.math_ast
  val <a href="#val-fromfontmath">fromFontMath</a> : FontMath.math_ast -&gt; mathml
  val <a href="#val-fromlatex">fromLatex</a> : string -&gt; mathml
  val <a href="#val-tomathml">toMathml</a> : mathml -&gt; MathmlTypes.document
  val <a href="#val-frommathml">fromMathml</a> : MathmlTypes.document -&gt; mathml
end
</pre>

### <a name="type-mathml"></a>`mathml`

```sml
datatype mathml =
    Mi of string
  | Mn of string
  | Mo of string
  | Mtext of string
  | Mspace
  | Mrow of mathml list
  | Mfrac of {num : mathml, den : mathml, linethickness : string option}
  | Msqrt of mathml list
  | Mroot of {base : mathml, index : mathml}
  | Msub of {base : mathml, sub : mathml}
  | Msup of {base : mathml, sup : mathml}
  | Msubsup of {base : mathml, sub : mathml, sup : mathml}
  | Munder of {base : mathml, under : mathml}
  | Mover of {base : mathml, over : mathml}
  | Munderover of {base : mathml, under : mathml, over : mathml}
  | Mfenced of {openDelim : string, closeDelim : string, separators : string, items : mathml list}
  | Mtable of mathml list list
  | Mstyle of {variant : string option, children : mathml list}
  | MRaw of Xml.element
```

Typed Presentation MathML abstract syntax tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mi"></a>`Mi` | `string` |  |
| <a name="con-mn"></a>`Mn` | `string` |  |
| <a name="con-mo"></a>`Mo` | `string` |  |
| <a name="con-mtext"></a>`Mtext` | `string` |  |
| <a name="con-mspace"></a>`Mspace` |  |  |
| <a name="con-mrow"></a>`Mrow` | `mathml list` |  |
| <a name="con-mfrac"></a>`Mfrac` | `{num : mathml, den : mathml, linethickness : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.num"></a>`num` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.den"></a>`den` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.linethickness"></a>`linethickness` | `string option` |  |
| <a name="con-msqrt"></a>`Msqrt` | `mathml list` |  |
| <a name="con-mroot"></a>`Mroot` | `{base : mathml, index : mathml}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mroot.base"></a>`base` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mroot.index"></a>`index` | `mathml` |  |
| <a name="con-msub"></a>`Msub` | `{base : mathml, sub : mathml}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.base"></a>`base` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.sub"></a>`sub` | `mathml` |  |
| <a name="con-msup"></a>`Msup` | `{base : mathml, sup : mathml}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.base"></a>`base` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.sup"></a>`sup` | `mathml` |  |
| <a name="con-msubsup"></a>`Msubsup` | `{base : mathml, sub : mathml, sup : mathml}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.base"></a>`base` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.sub"></a>`sub` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.sup"></a>`sup` | `mathml` |  |
| <a name="con-munder"></a>`Munder` | `{base : mathml, under : mathml}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munder.base"></a>`base` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munder.under"></a>`under` | `mathml` |  |
| <a name="con-mover"></a>`Mover` | `{base : mathml, over : mathml}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mover.base"></a>`base` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mover.over"></a>`over` | `mathml` |  |
| <a name="con-munderover"></a>`Munderover` | `{base : mathml, under : mathml, over : mathml}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.base"></a>`base` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.under"></a>`under` | `mathml` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.over"></a>`over` | `mathml` |  |
| <a name="con-mfenced"></a>`Mfenced` | `{openDelim : string, closeDelim : string, separators : string, items : mathml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.opendelim"></a>`openDelim` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.closedelim"></a>`closeDelim` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.separators"></a>`separators` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.items"></a>`items` | `mathml list` |  |
| <a name="con-mtable"></a>`Mtable` | `mathml list list` |  |
| <a name="con-mstyle"></a>`Mstyle` | `{variant : string option, children : mathml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstyle.variant"></a>`variant` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstyle.children"></a>`children` | `mathml list` |  |
| <a name="con-mraw"></a>`MRaw` | `Xml.element` |  |

### <a name="val-parsedocument"></a>`parseDocument`

```sml
val parseDocument : Xml.document -> mathml
```

`parseDocument doc` parses a MathML `<math>` XML document into [`mathml`](#type-mathml).

### <a name="val-writedocument"></a>`writeDocument`

```sml
val writeDocument : mathml -> Xml.document
```

`writeDocument m` serializes [`mathml`](#type-mathml) into a W3C MathML 2.0/3.0 [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-toplaintext"></a>`toPlainText`

```sml
val toPlainText : mathml -> string
```

`toPlainText m` extracts a readable plain-text approximation of `m`.

**Example** `toPlainText (Mfrac {num = Mi "a", den = Mi "b", linethickness = NONE}) = "(a)/(b)"`

### <a name="val-tofontmath"></a>`toFontMath`

```sml
val toFontMath : mathml -> FontMath.math_ast
```

`toFontMath m` converts Presentation MathML `m` into `lib/font`'s [`FontMath.math_ast`](../../font/sig/FONT_MATH.md#type-math_ast).

### <a name="val-fromfontmath"></a>`fromFontMath`

```sml
val fromFontMath : FontMath.math_ast -> mathml
```

`fromFontMath ast` converts [`FontMath.math_ast`](../../font/sig/FONT_MATH.md#type-math_ast) into Presentation MathML.

### <a name="val-fromlatex"></a>`fromLatex`

```sml
val fromLatex : string -> mathml
```

`fromLatex src` parses LaTeX math `src` via `lib/mathml` into Presentation MathML.

**Example** `case fromLatex "\\frac{1}{2}" of Mfrac _ => true | _ => false`

### <a name="val-tomathml"></a>`toMathml`

```sml
val toMathml : mathml -> MathmlTypes.document
```

`toMathml m` lifts ODF [`mathml`](#type-mathml) into a full `lib/mathml` [`MathmlTypes.document`](../../mathml/sig/MATHML_TYPES.md#type-document).

### <a name="val-frommathml"></a>`fromMathml`

```sml
val fromMathml : MathmlTypes.document -> mathml
```

`fromMathml doc` projects a `lib/mathml` [`MathmlTypes.document`](../../mathml/sig/MATHML_TYPES.md#type-document) into ODF [`mathml`](#type-mathml).

---

<sub>Generated by runedoc from lib/odf/odf\_math\_sig.sml; do not edit.</sub>
