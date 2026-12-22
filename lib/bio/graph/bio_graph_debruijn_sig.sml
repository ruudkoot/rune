(* Compacted canonical de Bruijn sequence assembly graph builder over `BioSeq`
   and `lib/graph`: k-mer abundance filtering, maximal non-branching unitig
   compaction, dead-end tip & simple bubble popping, `Graph.t` export, and
   direct `BioGfa.graph` and `BioFasta.record` contig emission.

   Area: Science and engineering *)
signature BIO_GRAPH_DEBRUIJN =
sig
  (* ---- Types ---- *)

  (* Configuration for de Bruijn graph construction and cleaning. *)
  type build_config = {
    k : int,                    (* Odd k-mer size in `3..31`. *)
    minKmerCount : int,         (* Discard low-abundance error k-mers below this count. *)
    pruneTipsLen : int option,  (* Optional dead-end unitig tip removal threshold in bp. *)
    popBubbles : bool,          (* Collapse simple low-coverage parallel sequencing-error bubbles. *)
    limits : BioLimits.limits
  }

  (* Compacted unitig node with k-mer sequence and mean k-mer coverage depth. *)
  type unitig = {
    id : int,
    seq : BioSeq.seq,
    meanDepth : real
  }

  (* Immutable compacted canonical de Bruijn assembly graph. *)
  type dbg

  (* ---- Construction & Export ---- *)

  (* `defaultConfig k` returns default de Bruijn build settings for odd `k` (`minKmerCount = 2`, tip pruning and bubble popping enabled). *)
  val defaultConfig : int -> build_config

  (* `build cfg seqs` builds and compacts a canonical de Bruijn graph from `seqs`.

     Raises: `BioError.BioError` with `InvalidArgument` if `k` is even or outside `3..31`, or `LimitExceeded`. *)
  val build : build_config -> BioSeq.seq list -> dbg

  (* `kOf g` returns the k-mer length `k` of `g`. *)
  val kOf : dbg -> int

  (* `unitigs g` returns all compacted maximal unitigs in `g`. *)
  val unitigs : dbg -> unitig vector

  (* `toGraph g` exports `g` as a directed `(unitig, {overlapLen : int}) Graph.t` for `lib/graph` analysis. *)
  val toGraph : dbg -> (unitig, {overlapLen : int}) Graph.t

  (* `toGfa g` exports `g` as a valid GFA 1.0 `BioGfa.graph` with `(k - 1)M` link overlaps and `KC:i` coverage tags. *)
  val toGfa : dbg -> BioGfa.graph

  (* `toFasta g` exports all unitigs of `g` as `BioFasta.record` contigs. *)
  val toFasta : dbg -> BioFasta.record list
end
