(* Consolidated pure-lookup hooks for external mathematical data packages
   (PARI/GP `seadata`, `elldata`, `galdata`, `galpol`, `nflistdata`, `nftables`
   plus Magma-domain open datasets for Conway polynomials, GAP group libraries,
   BKLC code tables, PALP reflexive polytopes, and LMFDB records).

   Bridges `MathData` (`lib/math/data`) to pure `lib/math/*` libraries so every
   Layer 1 mathematical library remains 100% free of `lib/io` and `lib/compress`.

   Area: Mathematics

   Equivalents: Magma `ConwayPolynomial`, `SmallGroupDatabase`,
   `TransitiveGroupDatabase`, `PrimitiveGroupDatabase`, `BKLC`,
   `ReflexivePolytopes`; PARI/GP `seadata`, `elldata`, `galdata`, `galpol`,
   `nflistdata`, `nftables`. *)
signature MATH_TABLES =
sig
  (* ---- PARI table hook types (preserved intact) ---- *)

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

  (* ---- Magma open-dataset pure hook types ---- *)

  (* Pure Conway polynomial lookup hook mapping `(p, n)` to ascending `F_p` coefficients of `C_{p,n}(t)`. *)
  type conway_hook = IntInf.int * int -> IntInf.int vector option

  (* Pure SmallGroups lookup hook mapping `(order, id)` to a PC/permutation group presentation payload. *)
  type small_group_hook = {
    countOfOrder : int -> int option,
    loadSpec : int * int -> MathData.datum option
  }

  (* Pure TransitiveGroups / PrimitiveGroups lookup hook mapping `(degree, id)` to permutation generator images. *)
  type perm_db_hook = {
    countOfDegree : int -> int option,
    loadGens : int * int -> {name : string, order : IntInf.int, gens : int vector list} option
  }

  (* Pure BKLC linear-code table hook mapping `(q, n, k)` to `(lowerDist, upperDist, generatorRowsOpt)`. *)
  type bklc_hook = IntInf.int * int * int -> {
    lowerBound : int,
    upperBound : int,
    genRowsOpt : IntInf.int vector vector option
  } option

  (* Pure PALP / Kreuzer-Skarke reflexive polytope lookup hook mapping `(dim, id)` to integer vertex rows. *)
  type polytope_hook = int * int -> IntInf.int vector vector option

  (* Pure LMFDB record lookup hook mapping `(collection, label)` to parsed TSV/key-value fields. *)
  type lmfdb_hook = string * string -> (string * string) list option

  (* ---- Hook constructors ---- *)

  (* `seaHook cfg` returns a bounded `seadata` lookup hook backed by `cfg`. *)
  val seaHook : MathData.config -> sea_hook

  (* `ellHook cfg` returns a bounded `elldata` lookup hook backed by `cfg`. *)
  val ellHook : MathData.config -> ell_hook

  (* `galHook cfg` returns a bounded `galdata`/`galpol` lookup hook backed by `cfg`. *)
  val galHook : MathData.config -> gal_hook

  (* `nfHook cfg` returns a bounded `nflistdata`/`nftables` lookup hook backed by `cfg`. *)
  val nfHook : MathData.config -> nf_hook

  (* `conwayHook cfg` returns a bounded Conway-polynomial lookup hook backed by `cfg`. *)
  val conwayHook : MathData.config -> conway_hook

  (* `smallGroupHook cfg` returns a bounded GAP-format `smallgrp` lookup hook backed by `cfg`. *)
  val smallGroupHook : MathData.config -> small_group_hook

  (* `transGroupHook cfg` returns a bounded GAP-format `transgrp` lookup hook backed by `cfg`. *)
  val transGroupHook : MathData.config -> perm_db_hook

  (* `primGroupHook cfg` returns a bounded GAP-format `primgrp` lookup hook backed by `cfg`. *)
  val primGroupHook : MathData.config -> perm_db_hook

  (* `bklcHook cfg` returns a bounded BKLC code-table lookup hook backed by `cfg`. *)
  val bklcHook : MathData.config -> bklc_hook

  (* `polytopeHook cfg` returns a bounded PALP reflexive-polytope lookup hook backed by `cfg`. *)
  val polytopeHook : MathData.config -> polytope_hook

  (* `lmfdbHook cfg` returns a bounded LMFDB table lookup hook backed by `cfg`. *)
  val lmfdbHook : MathData.config -> lmfdb_hook
end
