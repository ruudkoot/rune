(* W3C RDF 1.1 Semantics (Simple, RDF, RDFS, D-Entailment over XSD 1.1) and
   W3C OWL 2 RL / RDF Rules (OWL 2 Profiles section 4.3) fixpoint reasoner.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `RDF_SHACL` *)
signature RDF_REASON =
sig
  (* Entailment regime for materialization and entailment checking. *)
  datatype regime =
      Simple
    | Rdf
    | Rdfs
    | DEntailment
    | Owl2Rl

  (* Reasoning configuration with explicit fixpoint iteration and triple limits. *)
  type config = {
    regime : regime,
    limits : RdfLimits.limits
  }

  (* Result of fixpoint materialization. *)
  type result = {
    graph : RdfGraph.graph,
    consistent : bool,
    inconsistencies : string list,
    iterations : int
  }

  (* `materialize cfg g` computes the deductive closure of `g` under `#regime cfg`.

     Raises: `RdfError.Error` (`LimitExceeded`) if closure exceeds `#maxReasonIterations` or `#maxInferredTriples`. *)
  val materialize : config -> RdfGraph.graph -> result

  (* `isConsistent cfg g` returns `true` iff `g` has no detected semantic inconsistencies under `#regime cfg`. *)
  val isConsistent : config -> RdfGraph.graph -> bool

  (* `entails cfg {premise, conclusion}` checks whether `premise` entails `conclusion` under `#regime cfg` (including blank-node homomorphism matching). *)
  val entails : config -> {premise : RdfGraph.graph, conclusion : RdfGraph.graph} -> bool
end
