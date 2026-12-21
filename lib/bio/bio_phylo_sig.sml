(* Phylogenetic tree data model, Newick (including NHX and BEAST/FigTree
   extended comments) and NEXUS (`TAXA`, `TREES`, `CHARACTERS`, `DATA`,
   `DISTANCES`) codecs, and exact tree algebra: rooting, midpoint rooting,
   O(1) Euler-tour LCA, patristic distances, splits, Robinson-Foulds distance,
   pruning, ladderization, and consensus trees.

   Area: Science and engineering *)
signature BIO_PHYLO =
sig
  (* ---- Types ---- *)

  (* Key-value metadata parsed from NHX (`[&&NHX:k=v]`) or BEAST (`[&k=v,...]`) node comments. *)
  type node_meta = (string * string) list

  (* Immutable phylogenetic tree node with optional label, branch length, support value, and metadata. *)
  datatype node = Node of {
    id : int,
    name : string option,
    branchLength : real option,
    support : real option,
    meta : node_meta,
    children : node list
  }

  (* Named phylogenetic tree distinguishing rooted vs unrooted interpretation. *)
  type tree = {
    name : string option,
    rooted : bool,
    root : node
  }

  (* Parsed NEXUS file containing taxa, trees, optional alignment matrix, and optional distance matrix. *)
  type nexus_doc = {
    taxa : string vector,
    trees : tree list,
    characters : BioMsa.msa option,
    distances : {labels : string vector, matrix : LinAlg.mat} option
  }

  (* Bipartition / clade split over a canonical leaf ordering. *)
  type split = {
    taxa : string vector,
    sideA : bool vector,
    branchLength : real option
  }

  (* Robinson-Foulds and branch-score tree comparison metrics. *)
  type rf_distance = {
    rf : int,              (* Unweighted symmetric difference of non-trivial splits. *)
    maxRf : int,           (* Maximum possible RF for the shared leaf set. *)
    normalizedRf : real,   (* `rf / maxRf` in `[0.0, 1.0]`. *)
    weightedRf : real      (* Sum of absolute branch-length differences across all splits. *)
  }

  (* Consensus tree rule across a bootstrap or posterior tree collection. *)
  datatype consensus_rule =
      StrictConsensus        (* Splits present in 100% of trees. *)
    | MajorityRule           (* Splits present in `> 50%` of trees. *)
    | ExtendedMajorityRule   (* Greedy compatible splits down to any frequency. *)
    | ThresholdConsensus of real (* Splits with frequency `>= p` in `(0.5, 1.0]`. *)

  (* Precomputed O(1) lowest-common-ancestor lookup index for a tree. *)
  type lca_index

  (* ---- Newick & NEXUS Codecs ---- *)

  (* `parseNewick lim text` parses a single Newick tree (supporting quoted names, branch lengths, support labels, NHX, and BEAST comments).

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseNewick : BioLimits.limits -> string -> tree

  (* `parseNewickMany lim text` parses one or more semicolon-terminated Newick trees from `text`. *)
  val parseNewickMany : BioLimits.limits -> string -> tree list

  (* `formatNewick {includeMeta, precision} t` serializes `t` into canonical Newick syntax. *)
  val formatNewick : {includeMeta : bool, precision : int} -> tree -> string

  (* `parseNexus lim text` parses a `#NEXUS` file (`TAXA`, `TREES` + `TRANSLATE`, `CHARACTERS`/`DATA`, `DISTANCES`).

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseNexus : BioLimits.limits -> string -> nexus_doc

  (* `formatNexus doc` serializes `doc` into valid `#NEXUS` format. *)
  val formatNexus : nexus_doc -> string

  (* ---- Tree Queries, Rooting & Manipulation ---- *)

  (* `leafNames t` returns all tip/leaf labels in left-to-right pre-order. *)
  val leafNames : tree -> string list

  (* `nodeCount t` returns total nodes (internal + leaves) in `t`. *)
  val nodeCount : tree -> int

  (* `totalBranchLength t` returns the sum of all branch lengths in `t`. *)
  val totalBranchLength : tree -> real

  (* `buildLca t` preprocesses `t` for O(1) lowest-common-ancestor queries. *)
  val buildLca : tree -> lca_index

  (* `lca (idx, leafA, leafB)` returns the node ID of the lowest common ancestor of `leafA` and `leafB`.

     Raises: `BioError.BioError` with `InvalidArgument` if either leaf is absent. *)
  val lca : lca_index * string * string -> int

  (* `patristicDistance (t, leafA, leafB)` computes the branch-length path distance between `leafA` and `leafB`. *)
  val patristicDistance : tree * string * string -> real

  (* `patristicMatrix t` computes the full symmetric pairwise patristic distance matrix over `leafNames t`. *)
  val patristicMatrix : tree -> {labels : string vector, matrix : LinAlg.mat}

  (* `rerootOutgroup (t, outgroupLeaf)` reroots `t` on the branch leading to `outgroupLeaf`. *)
  val rerootOutgroup : tree * string -> tree

  (* `rerootMidpoint t` reroots `t` at the midpoint of its longest tip-to-tip path. *)
  val rerootMidpoint : tree -> tree

  (* `pruneLeaves (t, keepLeaves)` induces the minimal subtree connecting `keepLeaves`, suppressing degree-2 nodes and summing collapsed branch lengths. *)
  val pruneLeaves : tree * string list -> tree

  (* `extractClade (t, nodeId)` extracts the rooted subtree descending from `nodeId`. *)
  val extractClade : tree * int -> tree

  (* `ladderize {ascending} t` reorders sibling subtrees by descending or ascending clade leaf count. *)
  val ladderize : {ascending : bool} -> tree -> tree

  (* ---- Splits, Robinson-Foulds & Consensus ---- *)

  (* `splits t` extracts all canonical bipartitions (unrooted) or clades (rooted) of `t`. *)
  val splits : tree -> split list

  (* `robinsonFoulds (t1, t2)` computes unweighted, normalized, and weighted Robinson-Foulds distance between trees over identical leaf sets.

     Raises: `BioError.BioError` with `InvalidArgument` if leaf sets differ. *)
  val robinsonFoulds : tree * tree -> rf_distance

  (* `consensus rule trees` computes the strict, majority-rule, extended majority-rule, or threshold consensus tree with split support values.

     Raises: `BioError.BioError` with `InvalidArgument` if `trees` is empty or leaf sets differ. *)
  val consensus : consensus_rule -> tree list -> tree
end
