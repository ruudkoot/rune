# signature MATHML_CONTENT

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_CONTENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/mathml/mathml\_content\_sig.sml](../../../../lib/mathml/mathml_content_sig.sml) |

## Synopsis

```sml
signature MATHML_CONTENT
structure MathmlContent :> MATHML_CONTENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlContent`](../str/MathmlContent.md) | MathmlContent: OpenMath 2.0 CD registry, cycle-safe \<share\> expansion, MathML 3.0 section 4.6 Pragmatic \<-\> Strict rewrites, W3C ctop Content -\> Presentation renderer, and Presentation -\> Content lifter (docs/plans/lib/mathml.md, M4). | [lib/mathml/mathml\_content.sml](../../../../lib/mathml/mathml_content.sml) |

W3C MathML 3.0 Chapter 4 Content MathML engine: OpenMath 2.0 Content
Dictionary registry, cycle-safe `<share>` expansion, normative section 4.6
Pragmatic-to-Strict ([`toStrict`](#val-tostrict)) and Strict-to-Pragmatic ([`fromStrict`](#val-fromstrict))
rewrites, W3C `ctop` Content-to-Presentation rendering ([`toPresentation`](#val-topresentation)),
and algebraic Presentation-to-Content lifting.

## Interface

<pre>
signature MATHML_CONTENT =
sig
  val <a href="#val-openmathsymbol">openMathSymbol</a> : string -&gt; (string * string) option
  val <a href="#val-pragmaticname">pragmaticName</a> : string * string -&gt; string option
  val <a href="#val-expandshares">expandShares</a> : MathmlLimits.limits -&gt; MathmlTypes.document -&gt; MathmlTypes.document
  val <a href="#val-tostrict">toStrict</a> : MathmlLimits.limits -&gt; MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-documenttostrict">documentToStrict</a> : MathmlLimits.limits -&gt; MathmlTypes.document -&gt; MathmlTypes.document
  val <a href="#val-fromstrict">fromStrict</a> : MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-topresentation">toPresentation</a> : MathmlLimits.limits -&gt; MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-documenttopresentation">documentToPresentation</a> : MathmlLimits.limits -&gt; MathmlTypes.document -&gt; MathmlTypes.document
  val <a href="#val-liftfrompresentation">liftFromPresentation</a> : MathmlTypes.node -&gt; MathmlTypes.node option
end
</pre>

### <a name="val-openmathsymbol"></a>`openMathSymbol`

```sml
val openMathSymbol : string -> (string * string) option
```

`openMathSymbol pragmaticName` returns the normative OpenMath 2.0 `(cd, name)` pair for MathML 3.0 Pragmatic element `pragmaticName`.

**Example** `MathmlContent.openMathSymbol "plus" = SOME ("arith1", "plus")`

### <a name="val-pragmaticname"></a>`pragmaticName`

```sml
val pragmaticName : string * string -> string option
```

`pragmaticName (cd, name)` maps an OpenMath 2.0 `(cd, name)` pair back to its MathML 3.0 Pragmatic element name, if one exists.

**Example** `MathmlContent.pragmaticName ("transc1", "sin") = SOME "sin"`

### <a name="val-expandshares"></a>`expandShares`

```sml
val expandShares : MathmlLimits.limits -> MathmlTypes.document -> MathmlTypes.document
```

`expandShares limits doc` resolves all `<share href="#id"/>` references in `doc` with cycle detection and `maxShareExpansions` cap.

**Raises** [`MathmlError.Error`](../sig/MATHML_ERROR.md#exn-error) (`ShareCycle`, `ContentError`, or `LimitExceeded`) on cycles, dangling targets, or exponential DAG bombs.

### <a name="val-tostrict"></a>`toStrict`

```sml
val toStrict : MathmlLimits.limits -> MathmlTypes.node -> MathmlTypes.node
```

`toStrict limits node` applies the normative MathML 3.0 section 4.6 Pragmatic-to-Strict rewrite to `node`.

### <a name="val-documenttostrict"></a>`documentToStrict`

```sml
val documentToStrict : MathmlLimits.limits -> MathmlTypes.document -> MathmlTypes.document
```

`documentToStrict limits doc` expands `<share>` references and rewrites every Content MathML node in `doc` to Strict Content MathML.

### <a name="val-fromstrict"></a>`fromStrict`

```sml
val fromStrict : MathmlTypes.node -> MathmlTypes.node
```

`fromStrict node` converts Strict Content MathML (`<csymbol cd="...">`, `<bind>`, etc.) back to idiomatic Pragmatic Content MathML where applicable.

### <a name="val-topresentation"></a>`toPresentation`

```sml
val toPresentation : MathmlLimits.limits -> MathmlTypes.node -> MathmlTypes.node
```

`toPresentation limits node` renders a Strict or Pragmatic Content MathML node into Presentation MathML following W3C `ctop` rules.

### <a name="val-documenttopresentation"></a>`documentToPresentation`

```sml
val documentToPresentation : MathmlLimits.limits -> MathmlTypes.document -> MathmlTypes.document
```

`documentToPresentation limits doc` converts every Content MathML root expression in `doc` to Presentation MathML.

### <a name="val-liftfrompresentation"></a>`liftFromPresentation`

```sml
val liftFromPresentation : MathmlTypes.node -> MathmlTypes.node option
```

`liftFromPresentation node` lifts common algebraic Presentation MathML (`<mi>`, `<mn>`, `<mfrac>`, `<msup>`, `<msqrt>`, `<mroot>`, infix `+ - * = < >`) into Content MathML.

## See also

[`MATHML_TYPES`](../sig/MATHML_TYPES.md), [`MATHML_EVAL`](../sig/MATHML_EVAL.md), [`MATHML_XML`](../sig/MATHML_XML.md)

---

<sub>Generated by runedoc from lib/mathml/mathml\_content\_sig.sml; do not edit.</sub>
