(* High-performance genomic interval indexing (Nested Containment Lists /
   Augmented Interval Lists) and `bedtools` / Bioconductor `GenomicRanges`
   interval set algebra over type-safe 64-bit `BioCoord.region` intervals.

   Area: Science and engineering *)
signature BIO_INTERVAL =
sig
  (* ---- Types ---- *)

  (* A genomic region paired with an arbitrary payload `'a`. *)
  type 'a entry = {
    region : BioCoord.region,
    data : 'a
  }

  (* Immutable per-chromosome Nested Containment List / AIList spatial index for O(log n + k) overlap queries. *)
  type 'a index

  (* Reference genome chromosome lengths dictionary used by `complement`, `flank`, `slop`, and `tile`. *)
  type genome_sizes = (string * Int64.int) list

  (* Summary statistics produced by `jaccard`. *)
  type jaccard_stats = {
    intersectionBases : IntInf.int,
    unionBases : IntInf.int,
    jaccard : real,
    nIntersections : int
  }

  (* Per-interval coverage summary produced by `coverage`. *)
  type 'a coverage_entry = {
    region : BioCoord.region,
    data : 'a,
    overlapCount : int,
    coveredBases : Int64.int,
    length : Int64.int,
    fraction : real
  }

  (* Nearest-neighbor result produced by `closest`. *)
  type ('a, 'b) closest_hit = {
    query : 'a entry,
    target : 'b entry,
    distance : Int64.int (* `0` for overlapping/adjacent intervals; signed when requested. *)
  }

  (* ---- Spatial Indexing ---- *)

  (* `empty` is an empty interval index. *)
  val empty : 'a index

  (* `build entries` builds a per-chromosome NCList/AIList index from `entries`. *)
  val build : 'a entry list -> 'a index

  (* `size idx` returns the total number of indexed intervals. *)
  val size : 'a index -> int

  (* `chroms idx` returns the sorted list of chromosome names present in `idx`. *)
  val chroms : 'a index -> string list

  (* `query {strandAware} (idx, reg)` returns all entries in `idx` overlapping `reg` in coordinate order. *)
  val query : {strandAware : bool} -> 'a index * BioCoord.region -> 'a entry list

  (* `countOverlaps {strandAware} (idx, reg)` counts overlaps with `reg` without allocating a result list. *)
  val countOverlaps : {strandAware : bool} -> 'a index * BioCoord.region -> int

  (* `nearest {strandAware} (idx, reg)` returns the closest entry on the same chromosome and its gap distance, or `NONE`. *)
  val nearest : {strandAware : bool} -> 'a index * BioCoord.region -> ('a entry * Int64.int) option

  (* ---- bedtools / GenomicRanges Set Algebra ---- *)

  (* `sort entries` sorts `entries` deterministically by `BioCoord.compareRegion`. *)
  val sort : 'a entry list -> 'a entry list

  (* `merge {maxDistance, strandAware} regs` merges overlapping or within-`maxDistance` intervals.

     Raises: `BioError.BioError` with `InvalidArgument` if `maxDistance < 0`. *)
  val merge : {maxDistance : Int64.int, strandAware : bool} -> BioCoord.region list -> BioCoord.region list

  (* `cluster {maxDistance, strandAware} entries` assigns 1-based cluster IDs to entries within `maxDistance`. *)
  val cluster : {maxDistance : Int64.int, strandAware : bool} -> 'a entry list -> (int * 'a entry) list

  (* `intersect {strandAware, minOverlapFracA, minOverlapFracB} (a, b)` computes all overlapping region intersections. *)
  val intersect : {
    strandAware : bool,
    minOverlapFracA : real option,
    minOverlapFracB : real option
  } -> 'a entry list * 'b entry list -> {
    overlap : BioCoord.region,
    left : 'a entry,
    right : 'b entry
  } list

  (* `subtract {strandAware} (a, b)` removes every base covered by `b` from each interval of `a`. *)
  val subtract : {strandAware : bool} -> BioCoord.region list * BioCoord.region list -> BioCoord.region list

  (* `complement (sizes, regs)` returns all intervals in `sizes` not covered by `regs`. *)
  val complement : genome_sizes * BioCoord.region list -> BioCoord.region list

  (* `closest {strandAware, ignoreOverlaps} (a, b)` finds the closest `b` interval(s) for each `a`. *)
  val closest : {strandAware : bool, ignoreOverlaps : bool} -> 'a entry list * 'b entry list -> ('a, 'b) closest_hit list

  (* `window {upstream, downstream, strandAware} (a, b)` returns all `(a, b)` pairs within `(upstream, downstream)` bp. *)
  val window : {
    upstream : Int64.int,
    downstream : Int64.int,
    strandAware : bool
  } -> 'a entry list * 'b entry list -> ('a entry * 'b entry) list

  (* `coverage {strandAware} (a, b)` computes per-interval overlap counts and base-level coverage depth of `a` by `b`. *)
  val coverage : {strandAware : bool} -> 'a entry list * 'b entry list -> 'a coverage_entry list

  (* `jaccard {strandAware} (a, b)` computes exact nucleotide Jaccard similarity between two interval sets. *)
  val jaccard : {strandAware : bool} -> BioCoord.region list * BioCoord.region list -> jaccard_stats

  (* `flank {sizes, left, right, strandAware} regs` computes upstream/downstream flanking regions clamped to chromosome bounds. *)
  val flank : {
    sizes : genome_sizes,
    left : Int64.int,
    right : Int64.int,
    strandAware : bool
  } -> BioCoord.region list -> BioCoord.region list

  (* `slop {sizes, left, right, strandAware} regs` expands intervals by `(left, right)` bp clamped to `sizes`. *)
  val slop : {
    sizes : genome_sizes,
    left : Int64.int,
    right : Int64.int,
    strandAware : bool
  } -> BioCoord.region list -> BioCoord.region list

  (* `shift {sizes, delta} regs` shifts intervals by signed `delta` bp clamped to `sizes`. *)
  val shift : {sizes : genome_sizes, delta : Int64.int} -> BioCoord.region list -> BioCoord.region list

  (* `tile {windowSize, stepSize} sizes` partitions chromosomes into fixed or sliding genomic windows.

     Raises: `BioError.BioError` with `InvalidArgument` if `windowSize <= 0` or `stepSize <= 0`. *)
  val tile : {windowSize : Int64.int, stepSize : Int64.int} -> genome_sizes -> BioCoord.region list
end
