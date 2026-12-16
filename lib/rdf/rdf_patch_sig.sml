(* RDF Patch 1.0 (`application/rdf-patch`) streaming changeset codec, graph/dataset
   structural diff, and transactional patch application.

   Area: XML and Web

   See also: `RDF_GRAPH`, `RDF_NTRIPLES` *)
signature RDF_PATCH =
sig
  (* One RDF Patch 1.0 operation record. *)
  datatype op_item =
      Header of string * string
    | TxBegin
    | TxCommit
    | TxAbort
    | AddQuad of RdfTerm.quad
    | DelQuad of RdfTerm.quad
    | PrefixAdd of string * string
    | PrefixDel of string

  (* `parse limits s` parses an RDF Patch 1.0 document string into an operation list. *)
  val parse : RdfLimits.limits -> string -> op_item list

  (* `toString ops` formats `ops` as canonical RDF Patch 1.0 text. *)
  val toString : op_item list -> string

  (* `diffGraphs {source, target}` computes a minimal transactional patch transforming `source` into `target`. *)
  val diffGraphs : {source : RdfGraph.graph, target : RdfGraph.graph} -> op_item list

  (* `diffDatasets {source, target}` computes a minimal transactional patch transforming `source` into `target`. *)
  val diffDatasets : {source : RdfGraph.dataset, target : RdfGraph.dataset} -> op_item list

  (* `applyToDataset (ops, ds)` applies `ops` transactionally to `ds` (rolling back any `TxBegin`..`TxAbort` block). *)
  val applyToDataset : op_item list * RdfGraph.dataset -> RdfGraph.dataset

  (* `applyToGraph (ops, g)` applies `ops` to single graph `g` (ignoring named graphs). *)
  val applyToGraph : op_item list * RdfGraph.graph -> RdfGraph.graph
end
