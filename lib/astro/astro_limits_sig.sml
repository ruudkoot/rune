(* Unified pre-allocation DoS resource limits shared across `lib/astro`,
   `lib/astro/io`, `lib/astro/ephem`, `lib/astro/healpix`, `lib/astro/plot`,
   and `lib/astro/relation`.

   Area: Science and engineering

   Equivalents: Astropy `astropy.io.fits` resource guards; CFITSIO/ERFA bounded
   allocation policies.

   See also: `ASTRO_ERROR` *)
signature ASTRO_LIMITS =
sig
  (* Bounded DoS limits enforced before bulk allocation across all parsers and solvers. *)
  type t = {
    maxFileBytes : IntInf.int,     (* Maximum total byte length read into memory (`default: 512 MiB`). *)
    maxHeaderCards : int,          (* Maximum 80-byte FITS header cards per HDU (`default: 65536`). *)
    maxHdus : int,                 (* Maximum HDUs inspected or loaded per FITS file (`default: 4096`). *)
    maxAxes : int,                 (* Maximum FITS array rank `NAXIS` (`default: 16`). *)
    maxElements : IntInf.int,      (* Maximum array elements materialized in one `FitsArray.t` (`default: 67108864`). *)
    maxHeapBytes : IntInf.int,     (* Maximum FITS `BINTABLE` VLA heap bytes (`default: 128 MiB`). *)
    maxTileBytes : int,            (* Maximum uncompressed single FITS tile byte size (`default: 32 MiB`). *)
    maxTableRows : int,            (* Maximum rows materialized in one `FitsTable.t` or VOTable (`default: 2000000`). *)
    maxTableCols : int,            (* Maximum columns in one FITS or VOTable (`default: 2048`). *)
    maxSpkSegments : int,          (* Maximum SPK/DAF segments indexed per kernel (`default: 16384`). *)
    maxMocRanges : int,            (* Maximum disjoint intervals in one `AstroMoc` (`default: 2000000`). *)
    maxSources : int,              (* Maximum detected sources or plate-solve catalog stars (`default: 500000`). *)
    maxXmlDepth : int              (* Maximum nesting depth for VOTable / OMM XML parsing (`default: 128`). *)
  }

  (* Production default limits suitable for observatory images, catalogs, and JPL kernels. *)
  val default : t

  (* Tight limits suitable for untrusted network or multi-tenant file inspection (`16 MiB` caps). *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale reductions. *)
  val unlimited : t

  (* `validate lim` raises `AstroError.Error` (`InvalidArgument`) if any bound in `lim` is non-positive.

     Raises: `AstroError.Error` when any field in `lim` is `<= 0`. *)
  val validate : t -> unit
end
