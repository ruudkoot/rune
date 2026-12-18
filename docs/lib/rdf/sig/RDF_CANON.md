# signature RDF_CANON

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_CANON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_canon\_sig.sml](../../../../lib/rdf/rdf_canon_sig.sml) |

## Synopsis

```sml
signature RDF_CANON
structure RdfCanon :> RDF_CANON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfCanon`](../str/RdfCanon.md) | W3C RDF Dataset Canonicalization 1.0 (RDFC-1.0 / URDNA2015, W3C REC 2024) and exact graph/dataset isomorphism (docs/plans/lib/rdf.md, M3). | [lib/rdf/rdf\_canon.sml](../../../../lib/rdf/rdf_canon.sml) |

W3C RDF Dataset Canonicalization 1.0 (RDFC-1.0 / URDNA2015, W3C REC 2024)
and exact blank-node graph/dataset isomorphism.

## Interface

<pre>
signature RDF_CANON =
sig
  datatype <a href="#type-hash_alg">hash_alg</a> =
      <a href="#con-sha256">Sha256</a>
    | <a href="#con-sha384">Sha384</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.hashalg">hashAlg</a> : hash_alg,
    <a href="#fld-config.limits">limits</a> : RdfLimits.limits
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.nquads">nquads</a> : string,
    <a href="#fld-result.mapping">mapping</a> : (string * string) list,
    <a href="#fld-result.dataset">dataset</a> : RdfGraph.dataset
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-formatcanonicalterm">formatCanonicalTerm</a> : RdfTerm.term -&gt; string
  val <a href="#val-formatcanonicalquad">formatCanonicalQuad</a> : RdfTerm.quad -&gt; string
  val <a href="#val-canonicalizedataset">canonicalizeDataset</a> : config -&gt; RdfGraph.dataset -&gt; result
  val <a href="#val-canonicalnquads">canonicalNQuads</a> : RdfGraph.dataset -&gt; string
  val <a href="#val-canonicalgraph">canonicalGraph</a> : config -&gt; RdfGraph.graph -&gt; result
  val <a href="#val-datasethash">datasetHash</a> : config -&gt; RdfGraph.dataset -&gt; string
  val <a href="#val-datasetisomorphic">datasetIsomorphic</a> : RdfGraph.dataset * RdfGraph.dataset -&gt; bool
  val <a href="#val-graphisomorphic">graphIsomorphic</a> : RdfGraph.graph * RdfGraph.graph -&gt; bool
end
</pre>

### <a name="type-hash_alg"></a>`hash_alg`

```sml
datatype hash_alg =
    Sha256
  | Sha384
```

Cryptographic hash algorithm for RDFC-1.0 (SHA-256 normative default,
SHA-384 optional).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sha256"></a>`Sha256` |  |  |
| <a name="con-sha384"></a>`Sha384` |  |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  hashAlg : hash_alg,
  limits : RdfLimits.limits
}
```

Configuration for RDFC-1.0 canonicalization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.hashalg"></a>`hashAlg` | `hash_alg` |  |
| <a name="fld-config.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  nquads : string,
  mapping : (string * string) list,
  dataset : RdfGraph.dataset
}
```

Result of canonicalizing an RDF dataset: canonical N-Quads string,
deterministic `_:c14nN` blank-node mapping, and canonical dataset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.nquads"></a>`nquads` | `string` |  |
| <a name="fld-result.mapping"></a>`mapping` | `(string * string) list` |  |
| <a name="fld-result.dataset"></a>`dataset` | `RdfGraph.dataset` |  |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default RDFC-1.0 configuration ([`Sha256`](#con-sha256), [`RdfLimits.defaults`](../sig/RDF_LIMITS.md#val-defaults)).

### <a name="val-formatcanonicalterm"></a>`formatCanonicalTerm`

```sml
val formatCanonicalTerm : RdfTerm.term -> string
```

`formatCanonicalTerm t` formats term `t` in canonical N-Quads syntax.

### <a name="val-formatcanonicalquad"></a>`formatCanonicalQuad`

```sml
val formatCanonicalQuad : RdfTerm.quad -> string
```

`formatCanonicalQuad q` formats quad `q` as a canonical N-Quads line ending in `"\n"`.

### <a name="val-canonicalizedataset"></a>`canonicalizeDataset`

```sml
val canonicalizeDataset : config -> RdfGraph.dataset -> result
```

`canonicalizeDataset cfg ds` runs W3C RDFC-1.0 canonicalization on dataset `ds`.

**Raises** [`RdfError.Error`](../sig/RDF_ERROR.md#exn-error) (`LimitExceeded`) if adversarial symmetric blank-node
cliques exceed `#maxCanonWork (#limits cfg)`.

### <a name="val-canonicalnquads"></a>`canonicalNQuads`

```sml
val canonicalNQuads : RdfGraph.dataset -> string
```

`canonicalNQuads ds` returns the canonical SHA-256 N-Quads string of `ds`.

### <a name="val-canonicalgraph"></a>`canonicalGraph`

```sml
val canonicalGraph : config -> RdfGraph.graph -> result
```

`canonicalGraph g` runs RDFC-1.0 on single graph `g` (as default graph).

### <a name="val-datasethash"></a>`datasetHash`

```sml
val datasetHash : config -> RdfGraph.dataset -> string
```

`datasetHash cfg ds` returns the lowercase hex digest of `canonicalNQuads ds`.

### <a name="val-datasetisomorphic"></a>`datasetIsomorphic`

```sml
val datasetIsomorphic : RdfGraph.dataset * RdfGraph.dataset -> bool
```

`datasetIsomorphic (d1, d2)` returns `true` iff `d1` and `d2` are isomorphic
under a bijection of blank node identifiers (RDF 1.1 Concepts section 3.6).

### <a name="val-graphisomorphic"></a>`graphIsomorphic`

```sml
val graphIsomorphic : RdfGraph.graph * RdfGraph.graph -> bool
```

`graphIsomorphic (g1, g2)` returns `true` iff `g1` and `g2` are blank-node isomorphic.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md), [`RDF_NTRIPLES`](../sig/RDF_NTRIPLES.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_canon\_sig.sml; do not edit.</sub>
