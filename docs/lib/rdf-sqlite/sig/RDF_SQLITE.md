# signature RDF_SQLITE

[RDF SQLite Quadstore](../README.md) &rsaquo; Databases &rsaquo; **RDF_SQLITE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/rdf/sqlite/rdf\_sqlite\_sig.sml](../../../../lib/rdf/sqlite/rdf_sqlite_sig.sml) |

## Synopsis

```sml
signature RDF_SQLITE
structure RdfSqlite :> RDF_SQLITE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfSqlite`](../str/RdfSqlite.md) | Persistent ACID B-tree RDF 1.1/1.2 quadstore backed by lib/sqlite (docs/plans/lib/rdf.md, M11). | [lib/rdf/sqlite/rdf\_sqlite.sml](../../../../lib/rdf/sqlite/rdf_sqlite.sml) |

Persistent ACID B-tree RDF 1.1/1.2 quadstore backed by `lib/sqlite` with
`GSPO`, `SPO`, `POS`, and `OSP` indexes, transactions, and direct SPARQL
1\.1/1.2 query/update support.

## Interface

<pre>
signature RDF_SQLITE =
sig
  type <a href="#type-store">store</a>
  val <a href="#val-opendb">openDb</a> : string -&gt; store
  val <a href="#val-openmemory">openMemory</a> : unit -&gt; store
  val <a href="#val-close">close</a> : store -&gt; unit
  val <a href="#val-withtransaction">withTransaction</a> : store -&gt; (store -&gt; 'a) -&gt; 'a
  val <a href="#val-addquad">addQuad</a> : store * RdfTerm.quad -&gt; unit
  val <a href="#val-addquads">addQuads</a> : store * RdfTerm.quad list -&gt; unit
  val <a href="#val-removequad">removeQuad</a> : store * RdfTerm.quad -&gt; unit
  val <a href="#val-containsquad">containsQuad</a> : store * RdfTerm.quad -&gt; bool
  val <a href="#val-quadcount">quadCount</a> : store -&gt; int
  val <a href="#val-matchquads">matchQuads</a> : store -&gt; {
    <a href="#fld-matchquads.s">s</a> : RdfTerm.term option,
    <a href="#fld-matchquads.p">p</a> : RdfTerm.term option,
    <a href="#fld-matchquads.obj">obj</a> : RdfTerm.term option,
    <a href="#fld-matchquads.g">g</a> : RdfTerm.graph_name option
  } -&gt; RdfTerm.quad list
  val <a href="#val-loaddataset">loadDataset</a> : store * RdfGraph.dataset -&gt; unit
  val <a href="#val-dumpdataset">dumpDataset</a> : store -&gt; RdfGraph.dataset
  val <a href="#val-sparqlquery">sparqlQuery</a> : RdfSparql.eval_options -&gt; store -&gt; string -&gt; RdfSparql.query_result
  val <a href="#val-sparqlupdate">sparqlUpdate</a> : RdfSparql.eval_options -&gt; store -&gt; string -&gt; unit
end
</pre>

### <a name="type-store"></a>`store`

```sml
type store
```

Handle to an open SQLite-backed RDF quadstore.

### <a name="val-opendb"></a>`openDb`

```sml
val openDb : string -> store
```

`openDb path` opens or creates a persistent SQLite RDF quadstore at `path` and initializes its indexes.

### <a name="val-openmemory"></a>`openMemory`

```sml
val openMemory : unit -> store
```

`openMemory ()` opens a private in-memory SQLite RDF quadstore.

### <a name="val-close"></a>`close`

```sml
val close : store -> unit
```

`close st` closes the underlying SQLite connection.

### <a name="val-withtransaction"></a>`withTransaction`

```sml
val withTransaction : store -> (store -> 'a) -> 'a
```

`withTransaction st f` runs `f st` inside an atomic SQLite transaction (committing on return, rolling back on raise).

### <a name="val-addquad"></a>`addQuad`

```sml
val addQuad : store * RdfTerm.quad -> unit
```

`addQuad (st, q)` inserts quad `q` (ignoring duplicates).

### <a name="val-addquads"></a>`addQuads`

```sml
val addQuads : store * RdfTerm.quad list -> unit
```

`addQuads (st, qs)` inserts all quads in `qs` inside a single transaction.

### <a name="val-removequad"></a>`removeQuad`

```sml
val removeQuad : store * RdfTerm.quad -> unit
```

`removeQuad (st, q)` deletes quad `q` if present.

### <a name="val-containsquad"></a>`containsQuad`

```sml
val containsQuad : store * RdfTerm.quad -> bool
```

`containsQuad (st, q)` returns `true` iff `q` is stored in `st`.

### <a name="val-quadcount"></a>`quadCount`

```sml
val quadCount : store -> int
```

`quadCount st` returns the total number of quads stored in `st`.

### <a name="val-matchquads"></a>`matchQuads`

```sml
val matchQuads : store -> {
  s : RdfTerm.term option,
  p : RdfTerm.term option,
  obj : RdfTerm.term option,
  g : RdfTerm.graph_name option
} -> RdfTerm.quad list
```

`matchQuads st {s, p, obj, g}` queries indexed quads matching the optional pattern fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matchquads.s"></a>`s` | `RdfTerm.term option` |  |
| <a name="fld-matchquads.p"></a>`p` | `RdfTerm.term option` |  |
| <a name="fld-matchquads.obj"></a>`obj` | `RdfTerm.term option` |  |
| <a name="fld-matchquads.g"></a>`g` | `RdfTerm.graph_name option` |  |

### <a name="val-loaddataset"></a>`loadDataset`

```sml
val loadDataset : store * RdfGraph.dataset -> unit
```

`loadDataset (st, ds)` imports all quads of `ds` into `st` inside one transaction.

### <a name="val-dumpdataset"></a>`dumpDataset`

```sml
val dumpDataset : store -> RdfGraph.dataset
```

`dumpDataset st` materializes all quads stored in `st` as an [`RdfGraph.dataset`](../../rdf/sig/RDF_GRAPH.md#type-dataset).

### <a name="val-sparqlquery"></a>`sparqlQuery`

```sml
val sparqlQuery : RdfSparql.eval_options -> store -> string -> RdfSparql.query_result
```

`sparqlQuery opts st q` executes SPARQL query string `q` against `st`.

### <a name="val-sparqlupdate"></a>`sparqlUpdate`

```sml
val sparqlUpdate : RdfSparql.eval_options -> store -> string -> unit
```

`sparqlUpdate opts st u` executes SPARQL update script `u` atomically against `st`.

## See also

`RDF_GRAPH`, `RDF_SPARQL`, `SQLITE`

---

<sub>Generated by runedoc from lib/rdf/sqlite/rdf\_sqlite\_sig.sml; do not edit.</sub>
