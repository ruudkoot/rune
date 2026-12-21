(* Type-safe 64-bit genomic positions, spans, strands, and regions.

   Internally every coordinate is validated `Int64.int` 0-based half-open
   `[start, stop)` (supporting chromosomes larger than 2^30 bp even on 31-bit
   `int` hosts and zero-length insertion points `[p, p)`). Construction and
   extraction always require explicit naming of the coordinate convention
   (`ZeroHalfOpen` vs `OneClosed`) to prevent off-by-one format mismatches.

   Area: Science and engineering *)
signature BIO_COORD =
sig
  (* ---- Types ---- *)

  (* Genomic strand orientation. *)
  datatype strand =
      Plus       (* Forward / Watson `+` strand. *)
    | Minus      (* Reverse / Crick `-` strand. *)
    | Unstranded (* Strand unknown or inapplicable (`.`). *)

  (* Validated non-negative 0-based `Int64.int` coordinate. *)
  eqtype pos

  (* Validated 0-based half-open interval `[start, stop)` with `0 <= start <= stop`. *)
  eqtype span

  (* Named genomic region pairing contig/chromosome `chrom`, `span`, and `strand`. *)
  eqtype region

  (* ---- Position Conversions ---- *)

  (* `posFromZero p` wraps 0-based coordinate `p >= 0`.

     Raises: `BioError.BioError` with `Coordinate` if `p < 0`. *)
  val posFromZero : Int64.int -> pos

  (* `posFromOne p` converts 1-based coordinate `p >= 1` to internal 0-based `p - 1`.

     Raises: `BioError.BioError` with `Coordinate` if `p < 1`. *)
  val posFromOne : Int64.int -> pos

  (* `posToZero p` returns the 0-based `Int64.int` value of `p`. *)
  val posToZero : pos -> Int64.int

  (* `posToOne p` returns the 1-based `Int64.int` value `posToZero p + 1`. *)
  val posToOne : pos -> Int64.int

  (* ---- Span Constructors & Accessors ---- *)

  (* `fromZeroHalfOpen {start, stop}` builds a validated `[start, stop)` span.

     Raises: `BioError.BioError` with `Coordinate` if `start < 0` or `stop < start`. *)
  val fromZeroHalfOpen : {start : Int64.int, stop : Int64.int} -> span

  (* `fromOneClosed {start, stop}` converts 1-based closed `[start, stop]` into `[start - 1, stop)`.

     Raises: `BioError.BioError` with `Coordinate` if `start < 1` or `stop < start`. *)
  val fromOneClosed : {start : Int64.int, stop : Int64.int} -> span

  (* `pointZero p` creates a zero-length insertion span `[p, p)` at 0-based offset `p`.

     Raises: `BioError.BioError` with `Coordinate` if `p < 0`. *)
  val pointZero : Int64.int -> span

  (* `toZeroHalfOpen s` returns `{start, stop}` in 0-based half-open coordinates. *)
  val toZeroHalfOpen : span -> {start : Int64.int, stop : Int64.int}

  (* `toOneClosed s` returns `SOME {start, stop}` in 1-based closed coordinates, or `NONE` if `s` has zero length. *)
  val toOneClosed : span -> {start : Int64.int, stop : Int64.int} option

  (* `spanLength s` returns `stop - start >= 0`. *)
  val spanLength : span -> Int64.int

  (* `isEmptySpan s` is `true` iff `spanLength s = 0`. *)
  val isEmptySpan : span -> bool

  (* `spanOverlaps (a, b)` is `true` iff `a` and `b` share at least one base (or coincide for zero-length points). *)
  val spanOverlaps : span * span -> bool

  (* `spanContains (outer, inner)` is `true` iff `outer` encloses `inner`. *)
  val spanContains : span * span -> bool

  (* `spanDistance (a, b)` returns `0` when overlapping/adjacent or the positive gap bases between `a` and `b`. *)
  val spanDistance : span * span -> Int64.int

  (* `spanIntersect (a, b)` returns the intersection span when `a` and `b` overlap, or `NONE`. *)
  val spanIntersect : span * span -> span option

  (* `compareSpan (a, b)` compares `a` and `b` lexicographically by `(start, stop)`. *)
  val compareSpan : span * span -> order

  (* ---- Regions & Text Formatting ---- *)

  (* `makeRegion {chrom, span, strand}` constructs a validated genomic region.

     Raises: `BioError.BioError` with `Coordinate` if `chrom` is empty. *)
  val makeRegion : {chrom : string, span : span, strand : strand} -> region

  (* `regionChrom r` returns the chromosome or contig name of `r`. *)
  val regionChrom : region -> string

  (* `regionSpan r` returns the `span` of `r`. *)
  val regionSpan : region -> span

  (* `regionStrand r` returns the `strand` of `r`. *)
  val regionStrand : region -> strand

  (* `regionLength r` returns `spanLength (regionSpan r)`. *)
  val regionLength : region -> Int64.int

  (* `regionOverlaps {strandAware} (a, b)` checks whether `a` and `b` overlap on the same contig (and strand if `strandAware`). *)
  val regionOverlaps : {strandAware : bool} -> region * region -> bool

  (* `compareRegion (a, b)` orders regions by `(chrom, span, strand)`. *)
  val compareRegion : region * region -> order

  (* `parseRegion s` parses HTSlib 1-based closed region strings (`"chr1"`, `"chr1:100-200"`, `"chr1:100"`, `"chr1:100-200:+"`).

     Raises: `BioError.BioError` with `Coordinate` on malformed region syntax. *)
  val parseRegion : string -> {chrom : string, span : span option, strand : strand}

  (* `formatRegion r` formats `r` as a 1-based closed HTSlib region string (`"chr1:100-200"`). *)
  val formatRegion : region -> string

  (* `strandToChar s` maps `Plus` to #"+" , `Minus` to #"-", and `Unstranded` to #".". *)
  val strandToChar : strand -> char

  (* `strandFromChar c` parses #"+", #"-", or #"." into a `strand`.

     Raises: `BioError.BioError` with `Coordinate` on any other character. *)
  val strandFromChar : char -> strand
end
