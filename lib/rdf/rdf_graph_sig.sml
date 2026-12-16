(* Indexed immutable RDF graphs (SPO/POS/OSP) and RDF datasets (default graph
   plus named graphs), pattern matching, set algebra, collision-free blank-node
   merging, and RDF collection/container utilities.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_CANON`, `RDF_SPARQL` *)
signature RDF_GRAPH =
sig
  (* Immutable indexed RDF graph (set of triples). *)
  type graph

  (* Immutable indexed RDF dataset (default graph plus named graphs). *)
  type dataset

  (* Streaming callback receiving emitted quads. *)
  type quad_sink = RdfTerm.quad -> unit

  (* ---- Graph Construction & Modification ---- *)

  (* Empty RDF graph. *)
  val empty : graph

  (* `fromTriples ts` builds a graph from triple list `ts`. *)
  val fromTriples : RdfTerm.triple list -> graph

  (* `add (t, g)` inserts triple `t` into graph `g`. *)
  val add : RdfTerm.triple * graph -> graph

  (* `addAll (ts, g)` inserts every triple in `ts` into graph `g`. *)
  val addAll : RdfTerm.triple list * graph -> graph

  (* `remove (t, g)` deletes triple `t` from graph `g`. *)
  val remove : RdfTerm.triple * graph -> graph

  (* `contains (g, t)` returns `true` iff `t` is present in `g`. *)
  val contains : graph * RdfTerm.triple -> bool

  (* `size g` returns the number of distinct triples in `g`. *)
  val size : graph -> int

  (* `isEmpty g` returns `true` iff `size g = 0`. *)
  val isEmpty : graph -> bool

  (* `triples g` returns all triples of `g` in deterministic sorted order. *)
  val triples : graph -> RdfTerm.triple list

  (* ---- Indexed Graph Pattern Matching & Queries ---- *)

  (* `match g {s, p, obj}` returns all triples matching the given optional components using SPO/POS/OSP indexes. *)
  val match : graph -> {s : RdfTerm.term option, p : RdfTerm.term option, obj : RdfTerm.term option} -> RdfTerm.triple list

  (* `subjects g` returns all distinct subjects in `g` in sorted order. *)
  val subjects : graph -> RdfTerm.term list

  (* `predicates g` returns all distinct predicates in `g` in sorted order. *)
  val predicates : graph -> RdfTerm.term list

  (* `objects g` returns all distinct objects in `g` in sorted order. *)
  val objects : graph -> RdfTerm.term list

  (* `objectsOf (g, s, p)` returns all objects `o` such that `(s, p, obj)` is in `g`. *)
  val objectsOf : graph * RdfTerm.term * RdfTerm.term -> RdfTerm.term list

  (* `objectOf (g, s, p)` returns the first object `o` such that `(s, p, obj)` is in `g`, or `NONE`. *)
  val objectOf : graph * RdfTerm.term * RdfTerm.term -> RdfTerm.term option

  (* `blankNodes g` returns all distinct blank node identifiers occurring in `g` (including inside triple terms). *)
  val blankNodes : graph -> string list

  (* ---- Graph Algebra & Skolemization ---- *)

  (* `union (g1, g2)` computes the set union of `g1` and `g2` without renaming blank nodes. *)
  val union : graph * graph -> graph

  (* `inter (g1, g2)` computes the set intersection of `g1` and `g2`. *)
  val inter : graph * graph -> graph

  (* `diff (g1, g2)` returns triples in `g1` that are not in `g2`. *)
  val diff : graph * graph -> graph

  (* `merge (g1, g2)` computes the RDF graph merge (renaming colliding blank nodes in `g2` apart from `g1`). *)
  val merge : graph * graph -> graph

  (* `skolemize {baseOrigin} g` Skolemizes every blank node in `g`. *)
  val skolemize : {baseOrigin : string} -> graph -> graph

  (* `deskolemize {baseOrigin} g` Deskolemizes every matching genid IRI in `g`. *)
  val deskolemize : {baseOrigin : string} -> graph -> graph

  (* ---- RDF Collections & Containers ---- *)

  (* `readList (g, head)` extracts an `rdf:first`/`rdf:rest`/`rdf:nil` collection starting at `head`, returning `NONE` if malformed or cyclic. *)
  val readList : graph * RdfTerm.term -> RdfTerm.term list option

  (* `buildList {freshBlank} items` constructs an `rdf:first`/`rdf:rest`/`rdf:nil` collection, returning `(headTerm, triples)`. *)
  val buildList : {freshBlank : unit -> string} -> RdfTerm.term list -> RdfTerm.term * RdfTerm.triple list

  (* `readContainer (g, node)` extracts `rdf:_1`, `rdf:_2`, ... items of an `rdf:Seq`/`rdf:Bag`/`rdf:Alt` container in numeric order. *)
  val readContainer : graph * RdfTerm.term -> RdfTerm.term list

  (* ---- RDF Datasets (Default Graph + Named Graphs) ---- *)

  (* Empty RDF dataset. *)
  val emptyDataset : dataset

  (* `fromGraph g` builds a dataset with default graph `g` and no named graphs. *)
  val fromGraph : graph -> dataset

  (* `fromQuads qs` builds a dataset from quad list `qs`. *)
  val fromQuads : RdfTerm.quad list -> dataset

  (* `defaultGraph ds` returns the default graph of `ds`. *)
  val defaultGraph : dataset -> graph

  (* `namedGraph (ds, name)` returns the named graph labeled `name`, or `NONE`. *)
  val namedGraph : dataset * RdfTerm.term -> graph option

  (* `namedGraphNames ds` returns all named graph labels in `ds` in deterministic sorted order. *)
  val namedGraphNames : dataset -> RdfTerm.term list

  (* `withDefaultGraph (g, ds)` replaces the default graph of `ds` with `g`. *)
  val withDefaultGraph : graph * dataset -> dataset

  (* `withNamedGraph (name, g, ds)` sets named graph `name` in `ds` to `g`. *)
  val withNamedGraph : RdfTerm.term * graph * dataset -> dataset

  (* `removeNamedGraph (name, ds)` deletes named graph `name` from `ds`. *)
  val removeNamedGraph : RdfTerm.term * dataset -> dataset

  (* `addQuad (q, ds)` inserts quad `q` into `ds`. *)
  val addQuad : RdfTerm.quad * dataset -> dataset

  (* `addQuads (qs, ds)` inserts all quads in `qs` into `ds`. *)
  val addQuads : RdfTerm.quad list * dataset -> dataset

  (* `removeQuad (q, ds)` deletes quad `q` from `ds`. *)
  val removeQuad : RdfTerm.quad * dataset -> dataset

  (* `containsQuad (ds, q)` returns `true` iff quad `q` is in `ds`. *)
  val containsQuad : dataset * RdfTerm.quad -> bool

  (* `quadCount ds` returns the total number of distinct quads across default and named graphs. *)
  val quadCount : dataset -> int

  (* `quads ds` returns all quads in `ds` in deterministic sorted order. *)
  val quads : dataset -> RdfTerm.quad list

  (* `matchQuads ds {s, p, obj, g}` returns all matching quads in `ds`. *)
  val matchQuads : dataset -> {
    s : RdfTerm.term option,
    p : RdfTerm.term option,
    obj : RdfTerm.term option,
    g : RdfTerm.graph_name option
  } -> RdfTerm.quad list

  (* `unionGraph ds` returns the set union of the default graph and all named graphs in `ds`. *)
  val unionGraph : dataset -> graph

  (* `mergeDatasets (d1, d2)` merges two datasets with collision-free blank-node renaming. *)
  val mergeDatasets : dataset * dataset -> dataset
end
