(* W3C RDF Dataset Canonicalization 1.0 (RDFC-1.0 / URDNA2015, W3C REC 2024)
   and exact blank-node graph/dataset isomorphism.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `RDF_NTRIPLES` *)
signature RDF_CANON =
sig
  (* Cryptographic hash algorithm for RDFC-1.0 (SHA-256 normative default,
     SHA-384 optional). *)
  datatype hash_alg =
      Sha256
    | Sha384

  (* Configuration for RDFC-1.0 canonicalization. *)
  type config = {
    hashAlg : hash_alg,
    limits : RdfLimits.limits
  }

  (* Result of canonicalizing an RDF dataset: canonical N-Quads string,
     deterministic `_:c14nN` blank-node mapping, and canonical dataset. *)
  type result = {
    nquads : string,
    mapping : (string * string) list,
    dataset : RdfGraph.dataset
  }

  (* Default RDFC-1.0 configuration (`Sha256`, `RdfLimits.defaults`). *)
  val defaultConfig : config

  (* `formatCanonicalTerm t` formats term `t` in canonical N-Quads syntax. *)
  val formatCanonicalTerm : RdfTerm.term -> string

  (* `formatCanonicalQuad q` formats quad `q` as a canonical N-Quads line ending in `"\n"`. *)
  val formatCanonicalQuad : RdfTerm.quad -> string

  (* `canonicalizeDataset cfg ds` runs W3C RDFC-1.0 canonicalization on dataset `ds`.

     Raises: `RdfError.Error` (`LimitExceeded`) if adversarial symmetric blank-node
     cliques exceed `#maxCanonWork (#limits cfg)`. *)
  val canonicalizeDataset : config -> RdfGraph.dataset -> result

  (* `canonicalNQuads ds` returns the canonical SHA-256 N-Quads string of `ds`. *)
  val canonicalNQuads : RdfGraph.dataset -> string

  (* `canonicalGraph g` runs RDFC-1.0 on single graph `g` (as default graph). *)
  val canonicalGraph : config -> RdfGraph.graph -> result

  (* `datasetHash cfg ds` returns the lowercase hex digest of `canonicalNQuads ds`. *)
  val datasetHash : config -> RdfGraph.dataset -> string

  (* `datasetIsomorphic (d1, d2)` returns `true` iff `d1` and `d2` are isomorphic
     under a bijection of blank node identifiers (RDF 1.1 Concepts section 3.6). *)
  val datasetIsomorphic : RdfGraph.dataset * RdfGraph.dataset -> bool

  (* `graphIsomorphic (g1, g2)` returns `true` iff `g1` and `g2` are blank-node isomorphic. *)
  val graphIsomorphic : RdfGraph.graph * RdfGraph.graph -> bool
end
