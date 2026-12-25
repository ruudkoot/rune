(* Consolidated pure-lookup hooks for optional external PARI/GP mathematical
   data packages (`seadata`, `elldata`, `galdata`, `galpol`, `nflistdata`,
   `nftables`), bridging `MathData` (`lib/math/data`) to pure
   `lib/math/{poly,nf,curve}`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `datadir`, `seadata`, `elldata`, `galdata`, `galpol`,
   `nflistdata`, `nftables`. *)
signature MATH_TABLES =
sig
  (* ---- Hook types (structurally identical to pure hooks in `SpecialPoly`, `Galois`, `NfTables`, `Ell`, `EllDb`) ---- *)

  (* Pure `seadata` lookup hook mapping prime level `ell` to coefficient rows of `Phi_ell(X, Y)`. *)
  type sea_hook = int -> IntInf.int vector vector option

  (* Decoded `elldata` curve record `(name, [a1, a2, a3, a4, a6], [(x, y), ...])`. *)
  type ell_entry_raw = {
    name : string,
    model : Rational.t list,
    generators : (Rational.t * Rational.t) list
  }

  (* Pure `elldata` lookup hook mapping conductor `N` to Cremona curve records. *)
  type ell_hook = int -> ell_entry_raw list option

  (* Pure `galdata` / `galpol` lookup hook for `Galois`. *)
  type gal_hook = {
    readBytes : string -> Word8Vector.vector option,
    readNames : int -> string vector option,
    readPolText : int * int * string -> string option
  }

  (* Pure `nflistdata` / `nftables` lookup hook for `NfTables`. *)
  type nf_hook = {
    readA5Bucket : int * int -> (IntInf.int * IntInf.int vector) list option,
    readQtExprs : int * int * IntInf.int -> IntInf.int vector list option,
    readNfTable : string -> (IntInf.int vector * IntInf.int) list option
  }

  (* ---- Hook constructors ---- *)

  (* `seaHook cfg` returns a bounded `seadata` lookup hook backed by `cfg`. *)
  val seaHook : MathData.config -> sea_hook

  (* `ellHook cfg` returns a bounded `elldata` lookup hook backed by `cfg`. *)
  val ellHook : MathData.config -> ell_hook

  (* `galHook cfg` returns a bounded `galdata`/`galpol` lookup hook backed by `cfg`. *)
  val galHook : MathData.config -> gal_hook

  (* `nfHook cfg` returns a bounded `nflistdata`/`nftables` lookup hook backed by `cfg`. *)
  val nfHook : MathData.config -> nf_hook
end
