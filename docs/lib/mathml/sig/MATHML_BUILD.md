# signature MATHML_BUILD

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/mathml/mathml\_build\_sig.sml](../../../../lib/mathml/mathml_build_sig.sml) |

## Synopsis

```sml
signature MATHML_BUILD
structure MathmlBuild :> MATHML_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlBuild`](../str/MathmlBuild.md) | MathmlBuild: Ergonomic combinator DSL for Presentation, Content, Parallel, and MathML 4.0 intent authoring (docs/plans/lib/mathml.md, M3). | [lib/mathml/mathml\_build.sml](../../../../lib/mathml/mathml_build.sml) |

Ergonomic combinator DSL for programmatic authoring of Presentation MathML,
Content MathML, Parallel Markup (`<semantics>`), and MathML 4.0 `intent`
annotations.

## Interface

<pre>
signature MATHML_BUILD =
sig
  val <a href="#val-math">math</a> : MathmlTypes.display_mode -&gt; MathmlTypes.node list -&gt; MathmlTypes.document
  val <a href="#val-mi">mi</a> : string -&gt; MathmlTypes.node
  val <a href="#val-mn">mn</a> : string -&gt; MathmlTypes.node
  val <a href="#val-mo">mo</a> : string -&gt; MathmlTypes.node
  val <a href="#val-mtext">mtext</a> : string -&gt; MathmlTypes.node
  val <a href="#val-mspace">mspace</a> : MathmlTypes.length -&gt; MathmlTypes.node
  val <a href="#val-mrow">mrow</a> : MathmlTypes.node list -&gt; MathmlTypes.node
  val <a href="#val-mfrac">mfrac</a> : MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-msqrt">msqrt</a> : MathmlTypes.node list -&gt; MathmlTypes.node
  val <a href="#val-mroot">mroot</a> : MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-msub">msub</a> : MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-msup">msup</a> : MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-msubsup">msubsup</a> : MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-munder">munder</a> : MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-mover">mover</a> : MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-munderover">munderover</a> : MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-mfenced">mfenced</a> : {<a href="#fld-mfenced.opendelim">openDelim</a> : string, <a href="#fld-mfenced.closedelim">closeDelim</a> : string, <a href="#fld-mfenced.separators">separators</a> : string} -&gt; MathmlTypes.node list -&gt; MathmlTypes.node
  val <a href="#val-menclose">menclose</a> : MathmlTypes.enclosure_notation list -&gt; MathmlTypes.node list -&gt; MathmlTypes.node
  val <a href="#val-mtable">mtable</a> : MathmlTypes.node list list -&gt; MathmlTypes.node
  val <a href="#val-cnint">cnInt</a> : IntInf.int -&gt; MathmlTypes.node
  val <a href="#val-cnreal">cnReal</a> : real -&gt; MathmlTypes.node
  val <a href="#val-ci">ci</a> : string -&gt; MathmlTypes.node
  val <a href="#val-csymbol">csymbol</a> : {<a href="#fld-csymbol.cd">cd</a> : string, <a href="#fld-csymbol.name">name</a> : string} -&gt; MathmlTypes.node
  val <a href="#val-cbuiltin">cbuiltin</a> : string -&gt; MathmlTypes.node
  val <a href="#val-capply">capply</a> : MathmlTypes.node * MathmlTypes.node list -&gt; MathmlTypes.node
  val <a href="#val-semantics">semantics</a> : MathmlTypes.node * MathmlTypes.annotation list -&gt; MathmlTypes.node
  val <a href="#val-withintent">withIntent</a> : string -&gt; MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-witharg">withArg</a> : string -&gt; MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-withcolor">withColor</a> : string -&gt; MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-withvariant">withVariant</a> : MathmlOpDict.math_variant -&gt; MathmlTypes.node -&gt; MathmlTypes.node
end
</pre>

### <a name="val-math"></a>`math`

```sml
val math : MathmlTypes.display_mode -> MathmlTypes.node list -> MathmlTypes.document
```

`math display children` builds a `<math>` document with display mode `display`.

### <a name="val-mi"></a>`mi`

```sml
val mi : string -> MathmlTypes.node
```

`mi s` builds `<mi>s</mi>`.

### <a name="val-mn"></a>`mn`

```sml
val mn : string -> MathmlTypes.node
```

`mn s` builds `<mn>s</mn>`.

### <a name="val-mo"></a>`mo`

```sml
val mo : string -> MathmlTypes.node
```

`mo s` builds `<mo>s</mo>`.

### <a name="val-mtext"></a>`mtext`

```sml
val mtext : string -> MathmlTypes.node
```

`mtext s` builds `<mtext>s</mtext>`.

### <a name="val-mspace"></a>`mspace`

```sml
val mspace : MathmlTypes.length -> MathmlTypes.node
```

`mspace width` builds `<mspace width="..."/>`.

### <a name="val-mrow"></a>`mrow`

```sml
val mrow : MathmlTypes.node list -> MathmlTypes.node
```

`mrow children` builds `<mrow>...</mrow>`.

### <a name="val-mfrac"></a>`mfrac`

```sml
val mfrac : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`mfrac (num, den)` builds `<mfrac>num den</mfrac>`.

### <a name="val-msqrt"></a>`msqrt`

```sml
val msqrt : MathmlTypes.node list -> MathmlTypes.node
```

`msqrt children` builds `<msqrt>...</msqrt>`.

### <a name="val-mroot"></a>`mroot`

```sml
val mroot : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`mroot (base, index)` builds `<mroot>base index</mroot>`.

### <a name="val-msub"></a>`msub`

```sml
val msub : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`msub (base, sub)` builds `<msub>base sub</msub>`.

### <a name="val-msup"></a>`msup`

```sml
val msup : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`msup (base, sup)` builds `<msup>base sup</msup>`.

### <a name="val-msubsup"></a>`msubsup`

```sml
val msubsup : MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`msubsup (base, sub, sup)` builds `<msubsup>base sub sup</msubsup>`.

### <a name="val-munder"></a>`munder`

```sml
val munder : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`munder (base, under)` builds `<munder>base under</munder>`.

### <a name="val-mover"></a>`mover`

```sml
val mover : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`mover (base, over)` builds `<mover>base over</mover>`.

### <a name="val-munderover"></a>`munderover`

```sml
val munderover : MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node
```

`munderover (base, under, over)` builds `<munderover>base under over</munderover>`.

### <a name="val-mfenced"></a>`mfenced`

```sml
val mfenced : {openDelim : string, closeDelim : string, separators : string} -> MathmlTypes.node list -> MathmlTypes.node
```

`mfenced {openDelim, closeDelim, separators} items` builds `<mfenced>...</mfenced>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mfenced.opendelim"></a>`openDelim` | `string` |  |
| <a name="fld-mfenced.closedelim"></a>`closeDelim` | `string` |  |
| <a name="fld-mfenced.separators"></a>`separators` | `string` |  |

### <a name="val-menclose"></a>`menclose`

```sml
val menclose : MathmlTypes.enclosure_notation list -> MathmlTypes.node list -> MathmlTypes.node
```

`menclose notations children` builds `<menclose notation="...">...</menclose>`.

### <a name="val-mtable"></a>`mtable`

```sml
val mtable : MathmlTypes.node list list -> MathmlTypes.node
```

`mtable rows` builds an `<mtable>` from a 2D list of cell nodes.

### <a name="val-cnint"></a>`cnInt`

```sml
val cnInt : IntInf.int -> MathmlTypes.node
```

`cnInt n` builds Content MathML `<cn type="integer">n</cn>`.

### <a name="val-cnreal"></a>`cnReal`

```sml
val cnReal : real -> MathmlTypes.node
```

`cnReal x` builds Content MathML `<cn>x</cn>`.

### <a name="val-ci"></a>`ci`

```sml
val ci : string -> MathmlTypes.node
```

`ci name` builds Content MathML `<ci>name</ci>`.

### <a name="val-csymbol"></a>`csymbol`

```sml
val csymbol : {cd : string, name : string} -> MathmlTypes.node
```

`csymbol {cd, name}` builds Strict Content MathML `<csymbol cd="cd">name</csymbol>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csymbol.cd"></a>`cd` | `string` |  |
| <a name="fld-csymbol.name"></a>`name` | `string` |  |

### <a name="val-cbuiltin"></a>`cbuiltin`

```sml
val cbuiltin : string -> MathmlTypes.node
```

`cbuiltin name` builds Pragmatic Content MathML `<name/>` (e.g., `"plus"`, `"sin"`, `"pi"`).

### <a name="val-capply"></a>`capply`

```sml
val capply : MathmlTypes.node * MathmlTypes.node list -> MathmlTypes.node
```

`capply (opNode, args)` builds Content MathML `<apply>opNode args...</apply>`.

### <a name="val-semantics"></a>`semantics`

```sml
val semantics : MathmlTypes.node * MathmlTypes.annotation list -> MathmlTypes.node
```

`semantics (body, annotations)` builds `<semantics>` parallel markup.

### <a name="val-withintent"></a>`withIntent`

```sml
val withIntent : string -> MathmlTypes.node -> MathmlTypes.node
```

`withIntent intent node` attaches MathML 4.0 `intent="..."` to `node`.

### <a name="val-witharg"></a>`withArg`

```sml
val withArg : string -> MathmlTypes.node -> MathmlTypes.node
```

`withArg argName node` attaches MathML 4.0 `arg="..."` to `node`.

### <a name="val-withcolor"></a>`withColor`

```sml
val withColor : string -> MathmlTypes.node -> MathmlTypes.node
```

`withColor color node` attaches `mathcolor="..."` to `node`.

### <a name="val-withvariant"></a>`withVariant`

```sml
val withVariant : MathmlOpDict.math_variant -> MathmlTypes.node -> MathmlTypes.node
```

`withVariant v node` attaches `mathvariant="..."` to `node`.

## See also

[`MATHML_TYPES`](../sig/MATHML_TYPES.md), [`MATHML_XML`](../sig/MATHML_XML.md), [`MATHML_INTENT`](../sig/MATHML_INTENT.md)

---

<sub>Generated by runedoc from lib/mathml/mathml\_build\_sig.sml; do not edit.</sub>
