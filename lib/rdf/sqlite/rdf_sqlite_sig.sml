(* Persistent ACID B-tree RDF 1.1/1.2 quadstore backed by `lib/sqlite` with
   `GSPO`, `SPO`, `POS`, and `OSP` indexes, transactions, and direct SPARQL
   1.1/1.2 query/update support.

   Area: Databases

   See also: `RDF_GRAPH`, `RDF_SPARQL`, `SQLITE` *)
signature RDF_SQLITE =
sig
  (* Handle to an open SQLite-backed RDF quadstore. *)
  type store

  (* `openDb path` opens or creates a persistent SQLite RDF quadstore at `path` and initializes its indexes. *)
  val openDb : string -> store

  (* `openMemory ()` opens a private in-memory SQLite RDF quadstore. *)
  val openMemory : unit -> store

  (* `close st` closes the underlying SQLite connection. *)
  val close : store -> unit

  (* `withTransaction st f` runs `f st` inside an atomic SQLite transaction (committing on return, rolling back on raise). *)
  val withTransaction : store -> (store -> 'a) -> 'a

  (* `addQuad (st, q)` inserts quad `q` (ignoring duplicates). *)
  val addQuad : store * RdfTerm.quad -> unit

  (* `addQuads (st, qs)` inserts all quads in `qs` inside a single transaction. *)
  val addQuads : store * RdfTerm.quad list -> unit

  (* `removeQuad (st, q)` deletes quad `q` if present. *)
  val removeQuad : store * RdfTerm.quad -> unit

  (* `containsQuad (st, q)` returns `true` iff `q` is stored in `st`. *)
  val containsQuad : store * RdfTerm.quad -> bool

  (* `quadCount st` returns the total number of quads stored in `st`. *)
  val quadCount : store -> int

  (* `matchQuads st {s, p, obj, g}` queries indexed quads matching the optional pattern fields. *)
  val matchQuads : store -> {
    s : RdfTerm.term option,
    p : RdfTerm.term option,
    obj : RdfTerm.term option,
    g : RdfTerm.graph_name option
  } -> RdfTerm.quad list

  (* `loadDataset (st, ds)` imports all quads of `ds` into `st` inside one transaction. *)
  val loadDataset : store * RdfGraph.dataset -> unit

  (* `dumpDataset st` materializes all quads stored in `st` as an `RdfGraph.dataset`. *)
  val dumpDataset : store -> RdfGraph.dataset

  (* `sparqlQuery opts st q` executes SPARQL query string `q` against `st`. *)
  val sparqlQuery : RdfSparql.eval_options -> store -> string -> RdfSparql.query_result

  (* `sparqlUpdate opts st u` executes SPARQL update script `u` atomically against `st`. *)
  val sparqlUpdate : RdfSparql.eval_options -> store -> string -> unit
end
