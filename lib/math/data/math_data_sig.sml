(* Bounded pure-SML loader for optional external mathematical data packages
   covering both PARI/GP packages (`elldata`, `seadata`, `galdata`, `galpol`,
   `nflistdata`, `nftables`) and open public datasets for Magma-ported domains
   (Conway polynomials, GAP `smallgrp`/`transgrp`/`primgrp`/`perfgrp`, BKLC
   linear-code bounds, PALP/Kreuzer-Skarke reflexive polytopes, and LMFDB
   JSON/TSV tables) in plain-text, binary, and pre-allocation bounded `.gz`
   formats with zero hardcoded host paths.

   Area: Mathematics

   Equivalents: Magma `SmallGroupDatabase`, `TransitiveGroupDatabase`,
   `PrimitiveGroupDatabase`, `BKLC`, `ReflexivePolytopes`, `ModularCurveDatabase`;
   PARI/GP `datadir`, `elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`,
   `nftables`. *)
signature MATH_DATA =
sig
  (* ---- Parsed literal AST ---- *)

  (* Minimal AST for plain-text GP/GAP-style nested literal expressions used across external math tables. *)
  datatype datum =
      DInt of IntInf.int
    | DRat of Rational.t
    | DStr of string
    | DVec of datum vector
    | DVecSmall of int vector
    | DVar of string
    | DAdd of datum * datum
    | DSub of datum * datum
    | DMul of datum * datum
    | DPow of datum * int
    | DNeg of datum

  (* Named optional external mathematical dataset packages (PARI + Magma open formats). *)
  datatype package =
      EllData
    | SeaData
    | GalData
    | GalPol
    | NfListData
    | NfTables
    | ConwayPolys
    | SmallGroups
    | TransGroups
    | PrimGroups
    | PerfectGroups
    | BklcCodes
    | ReflexivePolytopes
    | LmfdbTables
    | CustomPkg of string

  (* Data-directory configuration passed explicitly to database-backed queries. *)
  type config = {
    dataDir : string option,    (* Explicit root containing package subdirectories. *)
    budget : MathBudget.t       (* Pre-allocation byte and parse-depth bounds. *)
  }

  (* Default configuration consulting `RUNE_MATH_DATA`, then `PARI_DATADIR`, with zero hardcoded local paths. *)
  val defaultConfig : config

  (* `resolveDataDir cfg` resolves the active data root directory, or `NONE` if unavailable. *)
  val resolveDataDir : config -> string option

  (* `packageName pkg` returns the package subdirectory name (`"elldata"`, `"conway"`, `"smallgrp"`, etc.). *)
  val packageName : package -> string

  (* `hasPackage (cfg, pkg)` returns `true` iff the package directory is present and readable. *)
  val hasPackage : config * package -> bool

  (* `parseDatum (bdg, text)` parses a single GP/GAP literal expression under `bdg`.

     Raises: `MathError.Error` with `Domain` or `Budget` on syntax or size violation. *)
  val parseDatum : MathBudget.t * string -> datum

  (* `parseTsvLines (bdg, text)` parses tab-separated non-comment lines under `bdg`.

     Raises: `MathError.Error` with `Budget` if total size exceeds `#maxDataBytes bdg`. *)
  val parseTsvLines : MathBudget.t * string -> string vector list

  (* `readPackageText (cfg, pkg, relPath)` reads raw UTF-8/ASCII text from `<dataDir>/<pkg>/<relPath>`.

     Transparently decompresses `.gz` files bounded by `#maxDataBytes (#budget cfg)` before allocation.

     Raises: `MathError.Error` with `DataMissing` if absent or `Budget` if compressed or uncompressed size exceeds budget. *)
  val readPackageText : config * package * string -> string

  (* `readPackageBytes (cfg, pkg, relPath)` reads raw bytes from `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) bounded by `#maxDataBytes`.

     Raises: `MathError.Error` with `DataMissing` or `Budget`. *)
  val readPackageBytes : config * package * string -> Word8Vector.vector

  (* `loadPackageFile (cfg, pkg, relPath)` reads and parses `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) under `cfg`.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageFile : config * package * string -> datum

  (* `loadPackageLines (cfg, pkg, relPath)` reads non-empty lines from `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) as data literals.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageLines : config * package * string -> datum list
end
