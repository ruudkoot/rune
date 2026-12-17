# signature OOXML_MATH

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_MATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_math\_sig.sml](../../../../lib/ooxml/ooxml_math_sig.sml) |

## Synopsis

```sml
signature OOXML_MATH
structure OoxmlMath :> OOXML_MATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlMath`](../str/OoxmlMath.md) | ISO/IEC 29500-1 section 22.1 Office Math Markup Language (OMML m:) with bidirectional FontMath.math\_ast &amp; LaTeX bridge (docs/plans/lib/ooxml.md, M4). | [lib/ooxml/ooxml\_math.sml](../../../../lib/ooxml/ooxml_math.sml) |

ISO/IEC 29500-1 section 22.1 Office Math Markup Language (OMML `m:`)
parser, AST, serializer, plain-text linearization, and bidirectional
bridge to `lib/font` [`FontMath.math_ast`](../../font/sig/FONT_MATH.md#type-math_ast) (and LaTeX math).

## Interface

<pre>
signature OOXML_MATH =
sig
  datatype <a href="#type-frac_type">frac_type</a> = <a href="#con-barfrac">BarFrac</a> | <a href="#con-skewedfrac">SkewedFrac</a> | <a href="#con-linearfrac">LinearFrac</a> | <a href="#con-nobarfrac">NoBarFrac</a>
  datatype <a href="#type-omml">omml</a> =
      <a href="#con-mrun">MRun</a> of {<a href="#fld-mrun.text">text</a> : string, <a href="#fld-mrun.script">script</a> : string option, <a href="#fld-mrun.style">style</a> : string option, <a href="#fld-mrun.normal">normal</a> : bool}
    | <a href="#con-mfrac">MFrac</a> of {<a href="#fld-mfrac.kind">kind</a> : frac_type, <a href="#fld-mfrac.num">num</a> : omml list, <a href="#fld-mfrac.den">den</a> : omml list}
    | <a href="#con-mrad">MRad</a> of {<a href="#fld-mrad.deg">deg</a> : omml list option, <a href="#fld-mrad.base">base</a> : omml list}
    | <a href="#con-mnary">MNary</a> of {<a href="#fld-mnary.chr">chr</a> : string, <a href="#fld-mnary.limloc">limLoc</a> : string option, <a href="#fld-mnary.sub">sub</a> : omml list option, <a href="#fld-mnary.sup">sup</a> : omml list option, <a href="#fld-mnary.base">base</a> : omml list}
    | <a href="#con-msub">MSub</a> of {<a href="#fld-msub.base">base</a> : omml list, <a href="#fld-msub.sub">sub</a> : omml list}
    | <a href="#con-msup">MSup</a> of {<a href="#fld-msup.base">base</a> : omml list, <a href="#fld-msup.sup">sup</a> : omml list}
    | <a href="#con-msubsup">MSubSup</a> of {<a href="#fld-msubsup.base">base</a> : omml list, <a href="#fld-msubsup.sub">sub</a> : omml list, <a href="#fld-msubsup.sup">sup</a> : omml list}
    | <a href="#con-mpre">MPre</a> of {<a href="#fld-mpre.sub">sub</a> : omml list, <a href="#fld-mpre.sup">sup</a> : omml list, <a href="#fld-mpre.base">base</a> : omml list}
    | <a href="#con-mdelim">MDelim</a> of {<a href="#fld-mdelim.begchr">begChr</a> : string, <a href="#fld-mdelim.sepchr">sepChr</a> : string, <a href="#fld-mdelim.endchr">endChr</a> : string, <a href="#fld-mdelim.items">items</a> : omml list list}
    | <a href="#con-mmatrix">MMatrix</a> of omml list list list
    | <a href="#con-meqarr">MEqArr</a> of omml list list
    | <a href="#con-mfunc">MFunc</a> of {<a href="#fld-mfunc.name">name</a> : omml list, <a href="#fld-mfunc.base">base</a> : omml list}
    | <a href="#con-macc">MAcc</a> of {<a href="#fld-macc.chr">chr</a> : string, <a href="#fld-macc.base">base</a> : omml list}
    | <a href="#con-mbar">MBar</a> of {<a href="#fld-mbar.pos">pos</a> : string, <a href="#fld-mbar.base">base</a> : omml list}
    | <a href="#con-mbox">MBox</a> of omml list
    | <a href="#con-mborderbox">MBorderBox</a> of omml list
    | <a href="#con-mgroupchr">MGroupChr</a> of {<a href="#fld-mgroupchr.chr">chr</a> : string, <a href="#fld-mgroupchr.pos">pos</a> : string option, <a href="#fld-mgroupchr.base">base</a> : omml list}
    | <a href="#con-mlimlow">MLimLow</a> of {<a href="#fld-mlimlow.base">base</a> : omml list, <a href="#fld-mlimlow.lim">lim</a> : omml list}
    | <a href="#con-mlimupp">MLimUpp</a> of {<a href="#fld-mlimupp.base">base</a> : omml list, <a href="#fld-mlimupp.lim">lim</a> : omml list}
    | <a href="#con-mphant">MPhant</a> of omml list
    | <a href="#con-mraw">MRaw</a> of Xml.element
  type <a href="#type-math_expr">math_expr</a> = {
    <a href="#fld-math_expr.isparagraph">isParagraph</a> : bool,
    <a href="#fld-math_expr.nodes">nodes</a> : omml list,
    <a href="#fld-math_expr.raw">raw</a> : Xml.element option
  }
  val <a href="#val-parseelement">parseElement</a> : Xml.element -&gt; math_expr option
  val <a href="#val-writeelement">writeElement</a> : OoxmlNs.conformance -&gt; math_expr -&gt; Xml.element
  val <a href="#val-toplaintext">toPlainText</a> : math_expr -&gt; string
  val <a href="#val-tofontmath">toFontMath</a> : math_expr -&gt; FontMath.math_ast
  val <a href="#val-fromfontmath">fromFontMath</a> : {<a href="#fld-fromfontmath.isparagraph">isParagraph</a> : bool} -&gt; FontMath.math_ast -&gt; math_expr
  val <a href="#val-fromlatex">fromLatex</a> : {<a href="#fld-fromlatex.isparagraph">isParagraph</a> : bool} -&gt; string -&gt; math_expr
  val <a href="#val-tomathml">toMathml</a> : math_expr -&gt; MathmlTypes.document
  val <a href="#val-frommathml">fromMathml</a> : MathmlTypes.document -&gt; math_expr
end
</pre>

### <a name="type-frac_type"></a>`frac_type`

```sml
datatype frac_type = BarFrac | SkewedFrac | LinearFrac | NoBarFrac
```

OMML fraction bar style (`m:type`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-barfrac"></a>`BarFrac` |  |  |
| <a name="con-skewedfrac"></a>`SkewedFrac` |  |  |
| <a name="con-linearfrac"></a>`LinearFrac` |  |  |
| <a name="con-nobarfrac"></a>`NoBarFrac` |  |  |

### <a name="type-omml"></a>`omml`

```sml
datatype omml =
    MRun of {text : string, script : string option, style : string option, normal : bool}
  | MFrac of {kind : frac_type, num : omml list, den : omml list}
  | MRad of {deg : omml list option, base : omml list}
  | MNary of {chr : string, limLoc : string option, sub : omml list option, sup : omml list option, base : omml list}
  | MSub of {base : omml list, sub : omml list}
  | MSup of {base : omml list, sup : omml list}
  | MSubSup of {base : omml list, sub : omml list, sup : omml list}
  | MPre of {sub : omml list, sup : omml list, base : omml list}
  | MDelim of {begChr : string, sepChr : string, endChr : string, items : omml list list}
  | MMatrix of omml list list list
  | MEqArr of omml list list
  | MFunc of {name : omml list, base : omml list}
  | MAcc of {chr : string, base : omml list}
  | MBar of {pos : string, base : omml list}
  | MBox of omml list
  | MBorderBox of omml list
  | MGroupChr of {chr : string, pos : string option, base : omml list}
  | MLimLow of {base : omml list, lim : omml list}
  | MLimUpp of {base : omml list, lim : omml list}
  | MPhant of omml list
  | MRaw of Xml.element
```

Full ISO/IEC 29500-1 section 22.1 OMML expression AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mrun"></a>`MRun` | `{text : string, script : string option, style : string option, normal : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrun.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrun.script"></a>`script` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrun.style"></a>`style` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrun.normal"></a>`normal` | `bool` |  |
| <a name="con-mfrac"></a>`MFrac` | `{kind : frac_type, num : omml list, den : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.kind"></a>`kind` | `frac_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.num"></a>`num` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.den"></a>`den` | `omml list` |  |
| <a name="con-mrad"></a>`MRad` | `{deg : omml list option, base : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrad.deg"></a>`deg` | `omml list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrad.base"></a>`base` | `omml list` |  |
| <a name="con-mnary"></a>`MNary` | `{chr : string, limLoc : string option, sub : omml list option, sup : omml list option, base : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mnary.chr"></a>`chr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mnary.limloc"></a>`limLoc` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mnary.sub"></a>`sub` | `omml list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mnary.sup"></a>`sup` | `omml list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mnary.base"></a>`base` | `omml list` |  |
| <a name="con-msub"></a>`MSub` | `{base : omml list, sub : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.base"></a>`base` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.sub"></a>`sub` | `omml list` |  |
| <a name="con-msup"></a>`MSup` | `{base : omml list, sup : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.base"></a>`base` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.sup"></a>`sup` | `omml list` |  |
| <a name="con-msubsup"></a>`MSubSup` | `{base : omml list, sub : omml list, sup : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.base"></a>`base` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.sub"></a>`sub` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.sup"></a>`sup` | `omml list` |  |
| <a name="con-mpre"></a>`MPre` | `{sub : omml list, sup : omml list, base : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpre.sub"></a>`sub` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpre.sup"></a>`sup` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpre.base"></a>`base` | `omml list` |  |
| <a name="con-mdelim"></a>`MDelim` | `{begChr : string, sepChr : string, endChr : string, items : omml list list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mdelim.begchr"></a>`begChr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mdelim.sepchr"></a>`sepChr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mdelim.endchr"></a>`endChr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mdelim.items"></a>`items` | `omml list list` |  |
| <a name="con-mmatrix"></a>`MMatrix` | `omml list list list` |  |
| <a name="con-meqarr"></a>`MEqArr` | `omml list list` |  |
| <a name="con-mfunc"></a>`MFunc` | `{name : omml list, base : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfunc.name"></a>`name` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfunc.base"></a>`base` | `omml list` |  |
| <a name="con-macc"></a>`MAcc` | `{chr : string, base : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-macc.chr"></a>`chr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-macc.base"></a>`base` | `omml list` |  |
| <a name="con-mbar"></a>`MBar` | `{pos : string, base : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mbar.pos"></a>`pos` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mbar.base"></a>`base` | `omml list` |  |
| <a name="con-mbox"></a>`MBox` | `omml list` |  |
| <a name="con-mborderbox"></a>`MBorderBox` | `omml list` |  |
| <a name="con-mgroupchr"></a>`MGroupChr` | `{chr : string, pos : string option, base : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mgroupchr.chr"></a>`chr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mgroupchr.pos"></a>`pos` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mgroupchr.base"></a>`base` | `omml list` |  |
| <a name="con-mlimlow"></a>`MLimLow` | `{base : omml list, lim : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlimlow.base"></a>`base` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlimlow.lim"></a>`lim` | `omml list` |  |
| <a name="con-mlimupp"></a>`MLimUpp` | `{base : omml list, lim : omml list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlimupp.base"></a>`base` | `omml list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlimupp.lim"></a>`lim` | `omml list` |  |
| <a name="con-mphant"></a>`MPhant` | `omml list` |  |
| <a name="con-mraw"></a>`MRaw` | `Xml.element` |  |

### <a name="type-math_expr"></a>`math_expr`

```sml
type math_expr = {
  isParagraph : bool,
  nodes : omml list,
  raw : Xml.element option
}
```

Top-level OMML equation (`m:oMath` inline or `m:oMathPara` display paragraph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-math_expr.isparagraph"></a>`isParagraph` | `bool` |  |
| <a name="fld-math_expr.nodes"></a>`nodes` | `omml list` |  |
| <a name="fld-math_expr.raw"></a>`raw` | `Xml.element option` |  |

### <a name="val-parseelement"></a>`parseElement`

```sml
val parseElement : Xml.element -> math_expr option
```

`parseElement el` parses an `<m:oMath>` or `<m:oMathPara>` element.

### <a name="val-writeelement"></a>`writeElement`

```sml
val writeElement : OoxmlNs.conformance -> math_expr -> Xml.element
```

`writeElement conf expr` serializes `expr` into `<m:oMath>` or `<m:oMathPara>`.

### <a name="val-toplaintext"></a>`toPlainText`

```sml
val toPlainText : math_expr -> string
```

`toPlainText expr` linearizes `expr` into readable ASCII/Unicode mathematical text.

### <a name="val-tofontmath"></a>`toFontMath`

```sml
val toFontMath : math_expr -> FontMath.math_ast
```

`toFontMath expr` converts an OMML expression into `lib/font`'s [`FontMath.math_ast`](../../font/sig/FONT_MATH.md#type-math_ast).

### <a name="val-fromfontmath"></a>`fromFontMath`

```sml
val fromFontMath : {isParagraph : bool} -> FontMath.math_ast -> math_expr
```

`fromFontMath {isParagraph} ast` converts [`FontMath.math_ast`](../../font/sig/FONT_MATH.md#type-math_ast) into OMML [`math_expr`](#type-math_expr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfontmath.isparagraph"></a>`isParagraph` | `bool` |  |

### <a name="val-fromlatex"></a>`fromLatex`

```sml
val fromLatex : {isParagraph : bool} -> string -> math_expr
```

`fromLatex {isParagraph} latex` parses LaTeX math via [`FontMath.parseLatex`](../../font/sig/FONT_MATH.md#val-parselatex) into OMML [`math_expr`](#type-math_expr).

**Example** `toPlainText (fromLatex {isParagraph = false} "\\frac{a}{b}") = "(a)/(b)"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromlatex.isparagraph"></a>`isParagraph` | `bool` |  |

### <a name="val-tomathml"></a>`toMathml`

```sml
val toMathml : math_expr -> MathmlTypes.document
```

`toMathml expr` converts ISO/IEC 29500-1 OMML `expr` into a W3C [`MathmlTypes.document`](../../mathml/sig/MATHML_TYPES.md#type-document).

### <a name="val-frommathml"></a>`fromMathml`

```sml
val fromMathml : MathmlTypes.document -> math_expr
```

`fromMathml doc` converts a W3C [`MathmlTypes.document`](../../mathml/sig/MATHML_TYPES.md#type-document) into ISO/IEC 29500-1 OMML [`math_expr`](#type-math_expr).

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_math\_sig.sml; do not edit.</sub>
