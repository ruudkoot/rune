(* Bounded pure-SML loader for optional external PARI/GP math data packages.

   Supports `elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, and
   `nftables` in plain-text and pre-allocation bounded `.gz` formats with zero
   hardcoded host paths. Moved out of `lib/math/algebra` into `lib/math/data` so
   all core `lib/math/*` libraries remain free of `lib/io` and `lib/compress`
   dependencies.

   Area: Mathematics

   Equivalents: PARI/GP `datadir`, `read`, `readvec`, `elldata`, `seadata`,
   `galdata`, `galpol`, `nflistdata`, `nftables`. *)
signature MATH_DATA =
sig
  (* ---- Parsed GP data literals ---- *)

  (* Minimal AST for plain-text GP literal expressions used across external math tables. *)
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

  (* Named optional external mathematical dataset packages. *)
  datatype package =
      EllData
    | SeaData
    | GalData
    | GalPol
    | NfListData
    | NfTables

  (* Data-directory configuration passed explicitly to database-backed queries. *)
  type config = {
    dataDir : string option,    (* Explicit root containing `elldata/`, `seadata/`, etc. *)
    budget : MathBudget.t       (* Pre-allocation byte and parse-depth bounds. *)
  }

  (* Default configuration consulting `RUNE_MATH_DATA`, then `PARI_DATADIR`, with zero hardcoded local paths. *)
  val defaultConfig : config

  (* `resolveDataDir cfg` resolves the active data root directory, or `NONE` if unavailable. *)
  val resolveDataDir : config -> string option

  (* `packageName pkg` returns the package subdirectory name (`"elldata"`, `"seadata"`, etc.). *)
  val packageName : package -> string

  (* `hasPackage (cfg, pkg)` returns `true` iff the package directory is present and readable. *)
  val hasPackage : config * package -> bool

  (* `parseDatum (bdg, text)` parses a single GP literal expression under `bdg`.

     Raises: `MathError.Error` with `Domain` or `Budget` on syntax or size violation. *)
  val parseDatum : MathBudget.t * string -> datum

  (* `readPackageText (cfg, pkg, relPath)` reads raw UTF-8/ASCII text from `<dataDir>/<pkg>/<relPath>`.

     Transparently decompresses `.gz` files bounded by `#maxDataBytes (#budget cfg)` before allocation.

     Raises: `MathError.Error` with `DataMissing` if absent or `Budget` if compressed or uncompressed size exceeds budget. *)
  val readPackageText : config * package * string -> string

  (* `loadPackageFile (cfg, pkg, relPath)` reads and parses `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) under `cfg`.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageFile : config * package * string -> datum

  (* `loadPackageLines (cfg, pkg, relPath)` reads non-empty lines from `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) as data literals.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageLines : config * package * string -> datum list
end
