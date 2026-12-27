(* Resource limits and adversarial DoS bounds for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GIS_ERROR` *)
signature GIS_LIMITS =
sig
  (* Resource caps enforced across geometry codecs, overlays, buffers, and DGGS coverings. *)
  type limits = {
    maxCoords : int,
    maxRings : int,
    maxParts : int,
    maxNestingDepth : int,
    maxInputBytes : IntInf.int,
    maxGridCells : int,
    maxBufferSegments : int,
    maxOverlayNodes : int
  }

  (* Production defaults safe inside a 16 MiB fixed-heap VM while supporting large datasets.

     Example: `#maxNestingDepth GisLimits.defaults = 64 andalso #maxInputBytes GisLimits.defaults = IntInf.fromInt 4194304` *)
  val defaults : limits

  (* Tighter limits intended for untrusted network endpoints and bomb tests.

     Example: `#maxCoords GisLimits.strict < #maxCoords GisLimits.defaults` *)
  val strict : limits

  (* High-ceiling limits for trusted batch pipelines with 64-bit/arbitrary-precision byte cap. *)
  val unlimited : limits

  (* `validate lim` verifies that every cap in `lim` is positive.

     Raises: `GisError.GisError` with `InvalidConfig` if any cap is negative or zero. *)
  val validate : limits -> unit

  (* `checkInputBytes (lim, n)` checks `0 <= n <= #maxInputBytes lim`.

     Raises: `GisError.GisError` with `InvalidConfig` if `#maxInputBytes lim <= 0`,
     `InvalidInput` if `n < 0`, or `LimitExceeded` when `n` exceeds the cap. *)
  val checkInputBytes : limits * IntInf.int -> unit

  (* `checkDepth (lim, d)` checks `0 <= d <= #maxNestingDepth lim`.

     Raises: `GisError.GisError` with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`. *)
  val checkDepth : limits * int -> unit

  (* `checkCoords (lim, n)` checks `0 <= n <= #maxCoords lim`.

     Raises: `GisError.GisError` with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`. *)
  val checkCoords : limits * int -> unit

  (* `checkRings (lim, n)` checks `0 <= n <= #maxRings lim`.

     Raises: `GisError.GisError` with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`. *)
  val checkRings : limits * int -> unit

  (* `checkParts (lim, n)` checks `0 <= n <= #maxParts lim`.

     Raises: `GisError.GisError` with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`. *)
  val checkParts : limits * int -> unit
end
