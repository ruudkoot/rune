(* IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and
   space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and
   lossless ASCII, JSON (`lib/json`), and FITS `NUNIQ` (`Fits`) codecs.

   Area: Science and engineering *)
signature ASTRO_MOC =
sig
  (* ---- Types ---- *)

  (* Canonical Spatial MOC (`SMOC`) stored as sorted disjoint half-open order-29 HEALPix `NESTED` intervals `[lo, hi)`. *)
  type smoc

  (* Canonical Temporal MOC (`TMOC`) stored as sorted disjoint half-open order-61 microsecond-JD intervals `[lo, hi)`. *)
  type tmoc

  (* Canonical 2D Space-Time MOC (`STMOC`) pairing temporal coverage ranges with spatial `SMOC` footprints. *)
  type stmoc

  (* ---- Spatial MOC (SMOC) Construction & Set Algebra ---- *)

  (* Empty SMOC at order `0`. *)
  val emptySmoc : smoc

  (* Full-sky SMOC covering `4*pi` steradians. *)
  val fullSkySmoc : smoc

  (* `smocFromCells {maxOrder, cells}` builds a normalized SMOC from `(order, nestPix)` cell pairs. *)
  val smocFromCells : {maxOrder : int, cells : (int * Healpix.pix) vector} -> smoc

  (* `smocFromUniqs lim uniqs` builds a normalized SMOC from IVOA UNIQ cell identifiers. *)
  val smocFromUniqs : AstroError.limits -> Healpix.uniq vector -> smoc

  (* `smocFromCone {order, lon, lat, radius}` covers the spherical disc around `(lon, lat)` at resolution `order`. *)
  val smocFromCone : {order : int, lon : AstroConst.angle, lat : AstroConst.angle, radius : AstroConst.angle} -> smoc

  (* `smocFromPolygon {order, vertices}` covers the convex spherical polygon `vertices` at resolution `order`. *)
  val smocFromPolygon : {order : int, vertices : AstroConst.vec3 vector} -> smoc

  (* `smocMaxOrder m` returns the deepest HEALPix order represented in `m`. *)
  val smocMaxOrder : smoc -> int

  (* `smocSkyFraction m` returns the covered fraction of the full sphere in `[0.0, 1.0]`. *)
  val smocSkyFraction : smoc -> real

  (* `smocContains (m, {lon, lat})` tests point membership in `O(log n)` binary search. *)
  val smocContains : smoc * {lon : AstroConst.angle, lat : AstroConst.angle} -> bool

  (* `smocUnion (a, b)` returns the exact set union `a U b` in `O(n + m)`. *)
  val smocUnion : smoc * smoc -> smoc

  (* `smocIntersection (a, b)` returns the exact set intersection of `a` and `b` in `O(n + m)`. *)
  val smocIntersection : smoc * smoc -> smoc

  (* `smocDifference (a, b)` returns the exact set difference `a \ b` in `O(n + m)`. *)
  val smocDifference : smoc * smoc -> smoc

  (* `smocSymmetricDiff (a, b)` returns `(a \ b) U (b \ a)`. *)
  val smocSymmetricDiff : smoc * smoc -> smoc

  (* `smocComplement m` returns the full-sky complement of `m`. *)
  val smocComplement : smoc -> smoc

  (* `smocDegrade (newOrder, m)` degrades `m` to coarser maximum order `newOrder` (superset coverage). *)
  val smocDegrade : int * smoc -> smoc

  (* `smocToUniqs m` decomposes `m` into its minimal canonical sorted vector of IVOA UNIQ cells. *)
  val smocToUniqs : smoc -> Healpix.uniq vector

  (* ---- Temporal MOC (TMOC) & Space-Time MOC (STMOC) ---- *)

  (* Empty TMOC. *)
  val emptyTmoc : tmoc

  (* `tmocFromIntervals {order, intervals}` constructs a TMOC from `(start, stop)` TCB/JD intervals at order `0..61`. *)
  val tmocFromIntervals : {order : int, intervals : (AstroTime.t * AstroTime.t) list} -> tmoc

  (* `tmocContains (m, tm)` tests whether instant `tm` lies in `m`. *)
  val tmocContains : tmoc * AstroTime.t -> bool

  (* `tmocUnion (a, b)` returns `a U b`. *)
  val tmocUnion : tmoc * tmoc -> tmoc

  (* `tmocIntersection (a, b)` returns the set intersection of `a` and `b`. *)
  val tmocIntersection : tmoc * tmoc -> tmoc

  (* `tmocDifference (a, b)` returns `a \ b`. *)
  val tmocDifference : tmoc * tmoc -> tmoc

  (* `stmocFromPairs pairs` constructs an STMOC from `(tmoc, smoc)` space-time coverage pairs. *)
  val stmocFromPairs : (tmoc * smoc) list -> stmoc

  (* `stmocQuerySpace (st, tm)` returns the union of all spatial `smoc` footprints active at time `tm`. *)
  val stmocQuerySpace : stmoc * AstroTime.t -> smoc

  (* `stmocQueryTime (st, pt)` returns the union of all temporal `tmoc` intervals covering sky point `pt`. *)
  val stmocQueryTime : stmoc * {lon : AstroConst.angle, lat : AstroConst.angle} -> tmoc

  (* `stmocUnion (a, b)` returns the space-time union of `a` and `b`. *)
  val stmocUnion : stmoc * stmoc -> stmoc

  (* `stmocIntersection (a, b)` returns the space-time intersection of `a` and `b`. *)
  val stmocIntersection : stmoc * stmoc -> stmoc

  (* ---- IVOA MOC 2.0 Codecs (ASCII, JSON, FITS) ---- *)

  (* `smocFromAscii lim text` parses an IVOA MOC 2.0 ASCII SMOC string (e.g. `"1/1-2 4 2/12-14"`). *)
  val smocFromAscii : AstroError.limits -> string -> smoc

  (* `smocToAscii m` serializes `m` as canonical IVOA MOC 2.0 ASCII. *)
  val smocToAscii : smoc -> string

  (* `smocFromJson lim v` parses an IVOA MOC 2.0 JSON object via `lib/json`. *)
  val smocFromJson : AstroError.limits -> Json.value -> smoc

  (* `smocToJson m` serializes `m` as an IVOA MOC 2.0 `Json.value`. *)
  val smocToJson : smoc -> Json.value

  (* `smocFromFits hdu` decodes an IVOA MOC 2.0 FITS `BINTABLE` (`NUNIQ` column). *)
  val smocFromFits : Fits.hdu -> smoc

  (* `smocToFits m` encodes `m` as an IVOA MOC 2.0 FITS `BINTABLE` HDU. *)
  val smocToFits : smoc -> Fits.hdu

  (* `tmocFromAscii lim text` parses an IVOA MOC 2.0 ASCII TMOC (`"t..."`). *)
  val tmocFromAscii : AstroError.limits -> string -> tmoc

  (* `tmocToAscii m` serializes `m` as IVOA MOC 2.0 ASCII TMOC. *)
  val tmocToAscii : tmoc -> string
end
