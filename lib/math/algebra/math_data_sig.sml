(* Bounded pure-SML reader for PARI/GP external mathematical data packages
   (`elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, `nftables`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `datadir`, `read`, `readvec`. *)
signature MATH_DATA =
sig
  (* ---- Parsed GP data literals ---- *)

  (* Minimal AST for plain-text GP literal expressions used across PARI's data packages. *)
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

  (* Named PARI external dataset packages. *)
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
    budget : MathBudget.t       (* Maximum file byte size and parse depth. *)
  }

  (* Default configuration checking `RUNE_MATH_DATA` and `PARI_DATADIR` when `dataDir = NONE`. *)
  val defaultConfig : config

  (* `resolveDataDir cfg` resolves the active data root directory, or `NONE` if unavailable. *)
  val resolveDataDir : config -> string option

  (* `packageName pkg` returns the PARI subdirectory name (`"elldata"`, `"seadata"`, etc.). *)
  val packageName : package -> string

  (* `hasPackage (cfg, pkg)` returns `true` iff the package directory is present and readable. *)
  val hasPackage : config * package -> bool

  (* `parseDatum (bdg, text)` parses a single GP literal expression under `bdg`.

     Raises: `MathError.Error` with `Domain` or `Budget` on syntax or size violation. *)
  val parseDatum : MathBudget.t * string -> datum

  (* `loadPackageFile (cfg, pkg, relPath)` reads and parses `<dataDir>/<pkg>/<relPath>`.

     Raises: `MathError.Error` with `DataMissing` if absent or `Budget` if oversized. *)
  val loadPackageFile : config * package * string -> datum

  (* `loadPackageLines (cfg, pkg, relPath)` reads non-empty lines from `<dataDir>/<pkg>/<relPath>` as data literals.

     Raises: `MathError.Error` with `DataMissing` or `Budget`. *)
  val loadPackageLines : config * package * string -> datum list
end
