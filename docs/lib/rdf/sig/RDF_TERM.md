# signature RDF_TERM

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_TERM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_term\_sig.sml](../../../../lib/rdf/rdf_term_sig.sml) |

## Synopsis

```sml
signature RDF_TERM
structure RdfTerm :> RDF_TERM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfTerm`](../str/RdfTerm.md) | RDF 1.1 / 1.2 Terms, Triples, Quads, XSD 1.1 Datatype Validation/Equality over XdmAtomic &amp; XsdDatatypes, and Skolemization (docs/plans/lib/rdf.md, M2). | [lib/rdf/rdf\_term.sml](../../../../lib/rdf/rdf_term.sml) |

Immutable W3C RDF 1.1 and RDF 1.2 terms, triples, quads, XSD 1.1 literal
validation/value-equality over [`XdmAtomic`](../../xdm/str/XdmAtomic.md) &amp; [`XsdDatatypes`](../../xsd/str/XsdDatatypes.md), and
`.well-known/genid/` Skolemization.

## Contents

[Constructors &amp; Validation](#constructors--validation) &middot;
[XSD 1.1 &amp; RDF Datatype Semantics](#xsd-11--rdf-datatype-semantics) &middot;
[Deterministic Total Ordering](#deterministic-total-ordering) &middot;
[Skolemization (RDF 1.1 Concepts section 3.5)](#skolemization-rdf-11-concepts-section-35) &middot;
[Predicate &amp; Formatting Helpers](#predicate--formatting-helpers)

## Interface

<pre>
signature RDF_TERM =
sig
  datatype <a href="#type-profile">profile</a> =
      <a href="#con-rdf1_1">Rdf1_1</a>
    | <a href="#con-rdf1_2">Rdf1_2</a>
  datatype <a href="#type-direction">direction</a> =
      <a href="#con-ltr">Ltr</a>
    | <a href="#con-rtl">Rtl</a>
  type <a href="#type-literal">literal</a> = {
    <a href="#fld-literal.lex">lex</a> : string,
    <a href="#fld-literal.datatypeiri">datatypeIri</a> : string,
    <a href="#fld-literal.lang">lang</a> : string option,
    <a href="#fld-literal.dir">dir</a> : direction option
  }
  datatype <a href="#type-term">term</a> =
      <a href="#con-iri">Iri</a> of string
    | <a href="#con-blank">Blank</a> of string
    | <a href="#con-literal">Literal</a> of literal
    | <a href="#con-tripleterm">TripleTerm</a> of term * term * term
  type <a href="#type-triple">triple</a> = {
    <a href="#fld-triple.s">s</a> : term,
    <a href="#fld-triple.p">p</a> : term,
    <a href="#fld-triple.obj">obj</a> : term
  }
  datatype <a href="#type-graph_name">graph_name</a> =
      <a href="#con-defaultgraph">DefaultGraph</a>
    | <a href="#con-namedgraph">NamedGraph</a> of term
  type <a href="#type-quad">quad</a> = {
    <a href="#fld-quad.s">s</a> : term,
    <a href="#fld-quad.p">p</a> : term,
    <a href="#fld-quad.obj">obj</a> : term,
    <a href="#fld-quad.g">g</a> : graph_name
  }
  val <a href="#val-isvalidiri">isValidIri</a> : string -&gt; bool
  val <a href="#val-iri">iri</a> : string -&gt; term
  val <a href="#val-resolveiri">resolveIri</a> : {<a href="#fld-resolveiri.base">base</a> : string, <a href="#fld-resolveiri.refiri">refIri</a> : string} -&gt; string
  val <a href="#val-blank">blank</a> : string -&gt; term
  val <a href="#val-stringlit">stringLit</a> : string -&gt; term
  val <a href="#val-langlit">langLit</a> : string * string -&gt; term
  val <a href="#val-dirlanglit">dirLangLit</a> : string * string * direction -&gt; term
  val <a href="#val-typedlit">typedLit</a> : string * string -&gt; term
  val <a href="#val-intlit">intLit</a> : IntInf.int -&gt; term
  val <a href="#val-decimallit">decimalLit</a> : string -&gt; term
  val <a href="#val-doublelit">doubleLit</a> : real -&gt; term
  val <a href="#val-boollit">boolLit</a> : bool -&gt; term
  val <a href="#val-xmllit">xmlLit</a> : string -&gt; term
  val <a href="#val-jsonlit">jsonLit</a> : Json.value -&gt; term
  val <a href="#val-tripleterm">tripleTerm</a> : triple -&gt; term
  val <a href="#val-iswellformedtriple">isWellFormedTriple</a> : {<a href="#fld-iswellformedtriple.profile">profile</a> : profile, <a href="#fld-iswellformedtriple.generalized">generalized</a> : bool} -&gt; triple -&gt; bool
  val <a href="#val-iswellformedquad">isWellFormedQuad</a> : {<a href="#fld-iswellformedquad.profile">profile</a> : profile, <a href="#fld-iswellformedquad.generalized">generalized</a> : bool} -&gt; quad -&gt; bool
  val <a href="#val-iswelltypedliteral">isWellTypedLiteral</a> : literal -&gt; bool
  val <a href="#val-canonicalizeliteral">canonicalizeLiteral</a> : literal -&gt; literal
  val <a href="#val-literaltoatomic">literalToAtomic</a> : literal -&gt; XdmAtomic.atomic option
  val <a href="#val-literalvalueequal">literalValueEqual</a> : literal * literal -&gt; bool
  val <a href="#val-sameterm">sameTerm</a> : term * term -&gt; bool
  val <a href="#val-compareterm">compareTerm</a> : term * term -&gt; order
  val <a href="#val-comparetriple">compareTriple</a> : triple * triple -&gt; order
  val <a href="#val-comparegraphname">compareGraphName</a> : graph_name * graph_name -&gt; order
  val <a href="#val-comparequad">compareQuad</a> : quad * quad -&gt; order
  val <a href="#val-skolemizeterm">skolemizeTerm</a> : {<a href="#fld-skolemizeterm.baseorigin">baseOrigin</a> : string} -&gt; term -&gt; term
  val <a href="#val-deskolemizeterm">deskolemizeTerm</a> : {<a href="#fld-deskolemizeterm.baseorigin">baseOrigin</a> : string} -&gt; term -&gt; term
  val <a href="#val-directiontostring">directionToString</a> : direction -&gt; string
  val <a href="#val-parsedirection">parseDirection</a> : string -&gt; direction option
  val <a href="#val-isiri">isIri</a> : term -&gt; bool
  val <a href="#val-isblank">isBlank</a> : term -&gt; bool
  val <a href="#val-isliteral">isLiteral</a> : term -&gt; bool
  val <a href="#val-istripleterm">isTripleTerm</a> : term -&gt; bool
  val <a href="#val-lexicalform">lexicalForm</a> : term -&gt; string
end
</pre>

### <a name="type-profile"></a>`profile`

```sml
datatype profile =
    Rdf1_1
  | Rdf1_2
```

RDF specification version profile controlling RDF 1.2 triple terms and
directional language-tagged strings.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rdf1_1"></a>`Rdf1_1` |  |  |
| <a name="con-rdf1_2"></a>`Rdf1_2` |  |  |

### <a name="type-direction"></a>`direction`

```sml
datatype direction =
    Ltr
  | Rtl
```

Base text direction for RDF 1.2 directional language-tagged strings
(`rdf:dirLangString`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ltr"></a>`Ltr` |  |  |
| <a name="con-rtl"></a>`Rtl` |  |  |

### <a name="type-literal"></a>`literal`

```sml
type literal = {
  lex : string,
  datatypeIri : string,
  lang : string option,
  dir : direction option
}
```

An RDF 1.1 / 1.2 literal carrying lexical form, datatypeIri IRI, optional
BCP 47 language tag, and optional RDF 1.2 base direction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-literal.lex"></a>`lex` | `string` |  |
| <a name="fld-literal.datatypeiri"></a>`datatypeIri` | `string` |  |
| <a name="fld-literal.lang"></a>`lang` | `string option` |  |
| <a name="fld-literal.dir"></a>`dir` | `direction option` |  |

### <a name="type-term"></a>`term`

```sml
datatype term =
    Iri of string
  | Blank of string
  | Literal of literal
  | TripleTerm of term * term * term
```

An RDF 1.1 / 1.2 term: IRI, Blank node, Literal, or RDF 1.2 Triple Term
`TripleTerm (s, p, obj)`. Admits polymorphic equality (`=`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-iri"></a>`Iri` | `string` |  |
| <a name="con-blank"></a>`Blank` | `string` |  |
| <a name="con-literal"></a>`Literal` | `literal` |  |
| <a name="con-tripleterm"></a>`TripleTerm` | `term * term * term` |  |

### <a name="type-triple"></a>`triple`

```sml
type triple = {
  s : term,
  p : term,
  obj : term
}
```

An RDF triple `(subject, predicate, object)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-triple.s"></a>`s` | `term` |  |
| <a name="fld-triple.p"></a>`p` | `term` |  |
| <a name="fld-triple.obj"></a>`obj` | `term` |  |

### <a name="type-graph_name"></a>`graph_name`

```sml
datatype graph_name =
    DefaultGraph
  | NamedGraph of term
```

Graph label of an RDF quad: the unnamed default graph or a named graph
(IRI or Blank node).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-defaultgraph"></a>`DefaultGraph` |  |  |
| <a name="con-namedgraph"></a>`NamedGraph` | `term` |  |

### <a name="type-quad"></a>`quad`

```sml
type quad = {
  s : term,
  p : term,
  obj : term,
  g : graph_name
}
```

An RDF quad `(subject, predicate, object, graph)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad.s"></a>`s` | `term` |  |
| <a name="fld-quad.p"></a>`p` | `term` |  |
| <a name="fld-quad.obj"></a>`obj` | `term` |  |
| <a name="fld-quad.g"></a>`g` | `graph_name` |  |

## Constructors &amp; Validation

### <a name="val-isvalidiri"></a>`isValidIri`

```sml
val isValidIri : string -> bool
```

`isValidIri s` returns `true` iff `s` is a valid RFC 3987 absolute/fragment IRI with a scheme.

**Example** `RdfTerm.isValidIri "https://example.org/a#b" andalso not (RdfTerm.isValidIri "relative/path")`

### <a name="val-iri"></a>`iri`

```sml
val iri : string -> term
```

`iri s` validates `s` as an RFC 3987 IRI with a scheme and returns `Iri s`.

**Raises** [`RdfError.Error`](../sig/RDF_ERROR.md#exn-error) (`IriError`) if `s` is not a valid IRI.

### <a name="val-resolveiri"></a>`resolveIri`

```sml
val resolveIri : {base : string, refIri : string} -> string
```

`resolveIri {base, refIri}` resolves `refIri` against `base` per RFC 3986/3987.

**Raises** [`RdfError.Error`](../sig/RDF_ERROR.md#exn-error) (`IriError`) on invalid base or reference IRI.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolveiri.base"></a>`base` | `string` |  |
| <a name="fld-resolveiri.refiri"></a>`refIri` | `string` |  |

### <a name="val-blank"></a>`blank`

```sml
val blank : string -> term
```

`blank id` constructs `Blank id` after checking `id` is non-empty.

**Raises** [`RdfError.Error`](../sig/RDF_ERROR.md#exn-error) (`SyntaxError`) if `id` is empty.

### <a name="val-stringlit"></a>`stringLit`

```sml
val stringLit : string -> term
```

`stringLit s` constructs an `xsd:string` literal.

### <a name="val-langlit"></a>`langLit`

```sml
val langLit : string * string -> term
```

`langLit (s, tag)` constructs an `rdf:langString` literal after validating `tag` with [`Bcp47`](../../unicode/str/Bcp47.md).

**Raises** [`RdfError.Error`](../sig/RDF_ERROR.md#exn-error) (`LangTagError`) if `tag` is not a valid BCP 47 tag.

### <a name="val-dirlanglit"></a>`dirLangLit`

```sml
val dirLangLit : string * string * direction -> term
```

`dirLangLit (s, tag, dir)` constructs an RDF 1.2 `rdf:dirLangString` literal.

**Raises** [`RdfError.Error`](../sig/RDF_ERROR.md#exn-error) (`LangTagError`) if `tag` is not a valid BCP 47 tag.

### <a name="val-typedlit"></a>`typedLit`

```sml
val typedLit : string * string -> term
```

`typedLit (lex, datatypeIri)` constructs a typed literal with validated `datatypeIri`.

**Raises** [`RdfError.Error`](../sig/RDF_ERROR.md#exn-error) (`IriError` or `DatatypeError`) on invalid IRI or `rdf:langString`/`rdf:dirLangString` without tag.

### <a name="val-intlit"></a>`intLit`

```sml
val intLit : IntInf.int -> term
```

`intLit n` constructs an `xsd:integer` literal.

### <a name="val-decimallit"></a>`decimalLit`

```sml
val decimalLit : string -> term
```

`decimalLit s` constructs an `xsd:decimal` literal.

### <a name="val-doublelit"></a>`doubleLit`

```sml
val doubleLit : real -> term
```

`doubleLit x` constructs an `xsd:double` literal.

### <a name="val-boollit"></a>`boolLit`

```sml
val boolLit : bool -> term
```

`boolLit b` constructs an `xsd:boolean` literal.

### <a name="val-xmllit"></a>`xmlLit`

```sml
val xmlLit : string -> term
```

`xmlLit xmlFragment` constructs an `rdf:XMLLiteral` literal.

### <a name="val-jsonlit"></a>`jsonLit`

```sml
val jsonLit : Json.value -> term
```

`jsonLit v` constructs an `rdf:JSON` literal canonicalized via RFC 8785 JCS ([`Json.encodeCanonical`](../../json/sig/JSON.md#val-encodecanonical)).

### <a name="val-tripleterm"></a>`tripleTerm`

```sml
val tripleTerm : triple -> term
```

`tripleTerm {s, p, obj}` constructs an RDF 1.2 `TripleTerm (s, p, obj)`.

### <a name="val-iswellformedtriple"></a>`isWellFormedTriple`

```sml
val isWellFormedTriple : {profile : profile, generalized : bool} -> triple -> bool
```

`isWellFormedTriple {profile, generalized} t` checks whether `t` satisfies RDF 1.1/1.2 (or Generalized RDF) position rules.

**Example** `RdfTerm.isWellFormedTriple {profile = RdfTerm.Rdf1_1, generalized = false} {s = RdfTerm.Iri "http://a/s", p = RdfTerm.Iri "http://a/p", obj = RdfTerm.stringLit "hi"}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iswellformedtriple.profile"></a>`profile` | `profile` |  |
| <a name="fld-iswellformedtriple.generalized"></a>`generalized` | `bool` |  |

### <a name="val-iswellformedquad"></a>`isWellFormedQuad`

```sml
val isWellFormedQuad : {profile : profile, generalized : bool} -> quad -> bool
```

`isWellFormedQuad {profile, generalized} q` checks whether `q` satisfies RDF 1.1/1.2 (or Generalized RDF) quad rules.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iswellformedquad.profile"></a>`profile` | `profile` |  |
| <a name="fld-iswellformedquad.generalized"></a>`generalized` | `bool` |  |

## XSD 1.1 &amp; RDF Datatype Semantics

### <a name="val-iswelltypedliteral"></a>`isWellTypedLiteral`

```sml
val isWellTypedLiteral : literal -> bool
```

`isWellTypedLiteral lit` checks whether `lit` is valid in its datatype's lexical space.

Validates XSD 1.1 built-in datatypes via [`XdmAtomic`](../../xdm/str/XdmAtomic.md)/[`XsdDatatypes`](../../xsd/str/XsdDatatypes.md), plus
`rdf:JSON`, `rdf:XMLLiteral`, `rdf:langString`, and `rdf:dirLangString`.

**Example** `RdfTerm.isWellTypedLiteral {lex = "42", datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE} andalso not (RdfTerm.isWellTypedLiteral {lex = "abc", datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE})`

### <a name="val-canonicalizeliteral"></a>`canonicalizeLiteral`

```sml
val canonicalizeLiteral : literal -> literal
```

`canonicalizeLiteral lit` maps `lit` to its canonical lexical representation.

Applies [`XdmAtomic.canonicalString`](../../xdm/sig/XDM_ATOMIC.md#val-canonicalstring) for XSD 1.1 types, RFC 8785 JCS for
`rdf:JSON`, and lowercase BCP 47 tags for language-tagged strings.

### <a name="val-literaltoatomic"></a>`literalToAtomic`

```sml
val literalToAtomic : literal -> XdmAtomic.atomic option
```

`literalToAtomic lit` converts an XSD 1.1 literal into an [`XdmAtomic.atomic`](../../xdm/sig/XDM_ATOMIC.md#type-atomic), or `NONE` if not a recognized well-typed XSD datatype.

### <a name="val-literalvalueequal"></a>`literalValueEqual`

```sml
val literalValueEqual : literal * literal -> bool
```

`literalValueEqual (l1, l2)` tests exact RDF D-entailment / XSD value-space equality (including case-insensitive language tags and exact numeric comparison).

**Example** `RdfTerm.literalValueEqual ({lex = "1.0", datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE}, {lex = "01.00", datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE})`

### <a name="val-sameterm"></a>`sameTerm`

```sml
val sameTerm : term * term -> bool
```

`sameTerm (t1, t2)` implements RDF term identity (exact lexical/datatypeIri match; case-insensitive language tag comparison per RDF 1.1/1.2).

## Deterministic Total Ordering

### <a name="val-compareterm"></a>`compareTerm`

```sml
val compareTerm : term * term -> order
```

`compareTerm (t1, t2)` defines a deterministic total order on RDF terms (`Iri < Blank < Literal < TripleTerm`).

### <a name="val-comparetriple"></a>`compareTriple`

```sml
val compareTriple : triple * triple -> order
```

`compareTriple (a, b)` compares two triples lexicographically `(s, p, obj)`.

### <a name="val-comparegraphname"></a>`compareGraphName`

```sml
val compareGraphName : graph_name * graph_name -> order
```

`compareGraphName (g1, g2)` compares two graph names (`DefaultGraph < NamedGraph _`).

### <a name="val-comparequad"></a>`compareQuad`

```sml
val compareQuad : quad * quad -> order
```

`compareQuad (a, b)` compares two quads lexicographically `(g, s, p, o)`.

## Skolemization (RDF 1.1 Concepts section 3.5)

### <a name="val-skolemizeterm"></a>`skolemizeTerm`

```sml
val skolemizeTerm : {baseOrigin : string} -> term -> term
```

`skolemizeTerm {baseOrigin} t` replaces blank nodes inside `t` with `<baseOrigin>/.well-known/genid/<id>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skolemizeterm.baseorigin"></a>`baseOrigin` | `string` |  |

### <a name="val-deskolemizeterm"></a>`deskolemizeTerm`

```sml
val deskolemizeTerm : {baseOrigin : string} -> term -> term
```

`deskolemizeTerm {baseOrigin} t` converts `<baseOrigin>/.well-known/genid/<id>` IRIs back to `Blank id`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deskolemizeterm.baseorigin"></a>`baseOrigin` | `string` |  |

## Predicate &amp; Formatting Helpers

### <a name="val-directiontostring"></a>`directionToString`

```sml
val directionToString : direction -> string
```

`directionToString d` returns `"ltr"` or `"rtl"`.

### <a name="val-parsedirection"></a>`parseDirection`

```sml
val parseDirection : string -> direction option
```

`parseDirection s` parses `"ltr"` or `"rtl"` into `SOME Ltr` / `SOME Rtl`.

### <a name="val-isiri"></a>`isIri`

```sml
val isIri : term -> bool
```

`isIri t` is `true` iff `t` is `Iri _`.

### <a name="val-isblank"></a>`isBlank`

```sml
val isBlank : term -> bool
```

`isBlank t` is `true` iff `t` is `Blank _`.

### <a name="val-isliteral"></a>`isLiteral`

```sml
val isLiteral : term -> bool
```

`isLiteral t` is `true` iff `t` is `Literal _`.

### <a name="val-istripleterm"></a>`isTripleTerm`

```sml
val isTripleTerm : term -> bool
```

`isTripleTerm t` is `true` iff `t` is `TripleTerm _`.

### <a name="val-lexicalform"></a>`lexicalForm`

```sml
val lexicalForm : term -> string
```

`lexicalForm t` returns the string value of `t` (IRI string, blank id, or literal lexical form).

## See also

[`RDF_VOCAB`](../sig/RDF_VOCAB.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md), [`RDF_CANON`](../sig/RDF_CANON.md), `XDM_ATOMIC`

---

<sub>Generated by runedoc from lib/rdf/rdf\_term\_sig.sml; do not edit.</sub>
