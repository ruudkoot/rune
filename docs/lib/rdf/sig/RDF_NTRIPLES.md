# signature RDF_NTRIPLES

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_NTRIPLES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_ntriples\_sig.sml](../../../../lib/rdf/rdf_ntriples_sig.sml) |

## Synopsis

```sml
signature RDF_NTRIPLES
structure RdfNTriples :> RDF_NTRIPLES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfNTriples`](../str/RdfNTriples.md) | Streaming W3C N-Triples 1.1/1.2 and N-Quads 1.1/1.2 parser and serializer (docs/plans/lib/rdf.md, M4). | [lib/rdf/rdf\_ntriples.sml](../../../../lib/rdf/rdf_ntriples.sml) |

Constant-memory streaming W3C N-Triples 1.1/1.2 (`application/n-triples`)
and N-Quads 1.1/1.2 (`application/n-quads`) parsers and serializers.

## Contents

[Streaming Parsers (O(1) memory)](#streaming-parsers-o1-memory) &middot;
[String Parsers](#string-parsers) &middot;
[Formatting &amp; Streaming Serialization](#formatting--streaming-serialization)

## Interface

<pre>
signature RDF_NTRIPLES =
sig
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.profile">profile</a> : RdfTerm.profile,
    <a href="#fld-parse_options.generalized">generalized</a> : bool,
    <a href="#fld-parse_options.limits">limits</a> : RdfLimits.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : parse_options
  val <a href="#val-rdf11options">rdf11Options</a> : parse_options
  val <a href="#val-streamntriplesline">streamNTriplesLine</a> : parse_options -&gt; int -&gt; string -&gt; (RdfTerm.triple -&gt; unit) -&gt; unit
  val <a href="#val-streamnquadsline">streamNQuadsLine</a> : parse_options -&gt; int -&gt; string -&gt; (RdfTerm.quad -&gt; unit) -&gt; unit
  val <a href="#val-streamntriples">streamNTriples</a> : parse_options -&gt; TextIO.instream -&gt; (RdfTerm.triple -&gt; unit) -&gt; unit
  val <a href="#val-streamnquads">streamNQuads</a> : parse_options -&gt; TextIO.instream -&gt; (RdfTerm.quad -&gt; unit) -&gt; unit
  val <a href="#val-parsentriples">parseNTriples</a> : parse_options -&gt; string -&gt; RdfGraph.graph
  val <a href="#val-parsenquads">parseNQuads</a> : parse_options -&gt; string -&gt; RdfGraph.dataset
  val <a href="#val-formatterm">formatTerm</a> : RdfTerm.term -&gt; string
  val <a href="#val-formattriple">formatTriple</a> : RdfTerm.triple -&gt; string
  val <a href="#val-formatquad">formatQuad</a> : RdfTerm.quad -&gt; string
  val <a href="#val-tontriples">toNTriples</a> : RdfGraph.graph -&gt; string
  val <a href="#val-tonquads">toNQuads</a> : RdfGraph.dataset -&gt; string
  val <a href="#val-writentriples">writeNTriples</a> : TextIO.outstream -&gt; RdfGraph.graph -&gt; unit
  val <a href="#val-writenquads">writeNQuads</a> : TextIO.outstream -&gt; RdfGraph.dataset -&gt; unit
end
</pre>

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  profile : RdfTerm.profile,
  generalized : bool,
  limits : RdfLimits.limits
}
```

Options controlling N-Triples / N-Quads parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.profile"></a>`profile` | `RdfTerm.profile` |  |
| <a name="fld-parse_options.generalized"></a>`generalized` | `bool` |  |
| <a name="fld-parse_options.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : parse_options
```

Default options ([`RdfTerm.Rdf1_2`](../sig/RDF_TERM.md#con-rdf1_2), strict RDF positions, [`RdfLimits.defaults`](../sig/RDF_LIMITS.md#val-defaults)).

### <a name="val-rdf11options"></a>`rdf11Options`

```sml
val rdf11Options : parse_options
```

Strict RDF 1.1 options (rejecting RDF 1.2 triple terms and directional language tags).

## Streaming Parsers (O(1) memory)

### <a name="val-streamntriplesline"></a>`streamNTriplesLine`

```sml
val streamNTriplesLine : parse_options -> int -> string -> (RdfTerm.triple -> unit) -> unit
```

`streamNTriplesLine opts lineNo line emit` parses a single N-Triples line and invokes `emit` if a triple is present.

### <a name="val-streamnquadsline"></a>`streamNQuadsLine`

```sml
val streamNQuadsLine : parse_options -> int -> string -> (RdfTerm.quad -> unit) -> unit
```

`streamNQuadsLine opts lineNo line emit` parses a single N-Quads line and invokes `emit` if a quad is present.

### <a name="val-streamntriples"></a>`streamNTriples`

```sml
val streamNTriples : parse_options -> TextIO.instream -> (RdfTerm.triple -> unit) -> unit
```

`streamNTriples opts ins emit` streams N-Triples from [`TextIO.instream`](../../basis/sig/TEXT_IO.md#type-instream) `ins` with O(1) memory.

### <a name="val-streamnquads"></a>`streamNQuads`

```sml
val streamNQuads : parse_options -> TextIO.instream -> (RdfTerm.quad -> unit) -> unit
```

`streamNQuads opts ins emit` streams N-Quads from [`TextIO.instream`](../../basis/sig/TEXT_IO.md#type-instream) `ins` with O(1) memory.

## String Parsers

### <a name="val-parsentriples"></a>`parseNTriples`

```sml
val parseNTriples : parse_options -> string -> RdfGraph.graph
```

`parseNTriples opts s` parses N-Triples string `s` into an [`RdfGraph.graph`](../sig/RDF_GRAPH.md#type-graph).

### <a name="val-parsenquads"></a>`parseNQuads`

```sml
val parseNQuads : parse_options -> string -> RdfGraph.dataset
```

`parseNQuads opts s` parses N-Quads string `s` into an [`RdfGraph.dataset`](../sig/RDF_GRAPH.md#type-dataset).

## Formatting &amp; Streaming Serialization

### <a name="val-formatterm"></a>`formatTerm`

```sml
val formatTerm : RdfTerm.term -> string
```

`formatTerm t` serializes `t` in canonical N-Triples / N-Quads syntax.

### <a name="val-formattriple"></a>`formatTriple`

```sml
val formatTriple : RdfTerm.triple -> string
```

`formatTriple t` serializes triple `t` as one N-Triples line ending in `"\n"`.

### <a name="val-formatquad"></a>`formatQuad`

```sml
val formatQuad : RdfTerm.quad -> string
```

`formatQuad q` serializes quad `q` as one N-Quads line ending in `"\n"`.

### <a name="val-tontriples"></a>`toNTriples`

```sml
val toNTriples : RdfGraph.graph -> string
```

`toNTriples g` serializes graph `g` as deterministic N-Triples text.

### <a name="val-tonquads"></a>`toNQuads`

```sml
val toNQuads : RdfGraph.dataset -> string
```

`toNQuads ds` serializes dataset `ds` as deterministic N-Quads text.

### <a name="val-writentriples"></a>`writeNTriples`

```sml
val writeNTriples : TextIO.outstream -> RdfGraph.graph -> unit
```

`writeNTriples outs g` writes graph `g` directly to [`TextIO.outstream`](../../basis/sig/TEXT_IO.md#type-outstream) `outs`.

### <a name="val-writenquads"></a>`writeNQuads`

```sml
val writeNQuads : TextIO.outstream -> RdfGraph.dataset -> unit
```

`writeNQuads outs ds` writes dataset `ds` directly to [`TextIO.outstream`](../../basis/sig/TEXT_IO.md#type-outstream) `outs`.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md), [`RDF_CANON`](../sig/RDF_CANON.md), [`RDF_PATCH`](../sig/RDF_PATCH.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_ntriples\_sig.sml; do not edit.</sub>
