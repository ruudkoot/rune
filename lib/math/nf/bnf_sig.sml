(* Buchmann's subexponential class group and fundamental unit group engine
   (`bnf`), unconditional GRH-free certification (`bnfcertify`), principal ideal
   testing, S-units, norm equations, and Dedekind zeta Dirichlet coefficients.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `bnfinit`, `bnfcertify`, `bnfisprincipal`, `bnfunits`,
   `bnfisunit`, `bnfsunit`, `bnfissunit`, `bnfsignunit`, `bnfnarrow`,
   `bnfisnorm`, `bnfisintnorm`, `bnfdecodemodule`, `bnflog`, `bnflogdegree`,
   `bnflogef`, `dirzetak`; SageMath `NumberField.class_group`, `UnitGroup`. *)
signature BNF =
sig
  (* ---- Types ---- *)

  (* Class-group and unit-group data for a number field `K`, carrying explicit `grh_status`. *)
  type t

  (* Precomputed S-unit group data for a finite set of prime ideals `S`. *)
  type sunit_data

  (* ---- Initialization and unconditional certification ---- *)

  (* `init {poly, prec, tech}` computes class group, regulator, and fundamental units of `Q[x]/(poly)` via Buchmann's algorithm (tagged `AssumedGRH` until certified).

     Equivalents: PARI/GP `bnfinit`. *)
  val init : {poly : IntPoly.t, prec : int, tech : {c1 : real, c2 : real} option} -> t

  (* `certify b` proves unconditionally (without GRH) that the class group and regulator of `b` are exact, returning an `Unconditional` `Bnf.t`.

     Equivalents: PARI/GP `bnfcertify`. *)
  val certify : t -> t

  (* `status b` returns `Unconditional` if certified free of GRH, else `AssumedGRH`. *)
  val status : t -> MathError.grh_status

  (* `nf b` extracts the underlying `Nf.t`.

     Equivalents: PARI/GP `.nf`. *)
  val nf : t -> Nf.t

  (* `classGroup b` returns the finite abelian class group `Cl(K)` (`order`, `cyc`) and generator ideals.

     Equivalents: PARI/GP `.clgp`, `.no`, `.cyc`, `.gen`. *)
  val classGroup : t -> {group : AbelianGroup.t, gens : Ideal.t list}

  (* `regulator b` returns the certified regulator `R_K` of `K`.

     Equivalents: PARI/GP `.reg`. *)
  val regulator : t -> RealBall.t

  (* `torsionUnit b` returns `(w, zeta)` where `w` is the number of roots of unity in `K`.

     Equivalents: PARI/GP `.tu`. *)
  val torsionUnit : t -> int * Nf.elt

  (* `fundUnits b` returns the fundamental units `[u_1, ..., u_{r1+r2-1}]` (compact or expanded).

     Equivalents: PARI/GP `.fu`, `bnfunits`. *)
  val fundUnits : t -> Nf.elt list

  (* `sUnits (b, primes)` computes the `S`-unit group for finite prime-ideal list `primes`.

     Equivalents: PARI/GP `bnfsunit`. *)
  val sUnits : t * Nf.prime_ideal list -> sunit_data

  (* ---- Principal ideals, unit tests, narrow class group, and norm equations ---- *)

  (* `isPrincipal (b, idl)` expresses ideal `idl` in `Cl(K)` coordinates and returns `SOME alpha` with `idl = alpha * O_K` when principal.

     Equivalents: PARI/GP `bnfisprincipal`. *)
  val isPrincipal : t * Ideal.t -> {classCoords : IntInf.int list, generator : Nf.elt option}

  (* `isUnit (b, x)` expresses unit `x in O_K^*` in terms of `fundUnits b` and `torsionUnit b`, or `NONE` if `x` is not a unit.

     Equivalents: PARI/GP `bnfisunit`. *)
  val isUnit : t * Nf.elt -> IntInf.int list option

  (* `isSUnit (b, su, x)` expresses `x` in terms of `S`-units `su`, or `NONE` if `x` is not an `S`-unit.

     Equivalents: PARI/GP `bnfissunit`. *)
  val isSUnit : t * sunit_data * Nf.elt -> IntInf.int list option

  (* `signUnit b` returns the `r1`-by-`(r1+r2-1)` sign matrix of fundamental units at all real embeddings.

     Equivalents: PARI/GP `bnfsignunit`. *)
  val signUnit : t -> int vector vector

  (* `narrow b` returns the narrow class group `Cl^+(K)` and generator ideals.

     Equivalents: PARI/GP `bnfnarrow`. *)
  val narrow : t -> {group : AbelianGroup.t, gens : Ideal.t list}

  (* `isNorm (b, x, prove)` solves `N_{K/Q}(alpha) = x` in `K` (returning `obstruction = 1` when `x` is a norm).

     Equivalents: PARI/GP `bnfisnorm`. *)
  val isNorm : t * Rational.t * bool -> {solution : Nf.elt, obstruction : IntInf.int}

  (* `isIntNorm (b, n)` returns all integral elements `alpha in O_K` (up to units) with `N_{K/Q}(alpha) = n`.

     Equivalents: PARI/GP `bnfisintnorm`. *)
  val isIntNorm : t * IntInf.int -> Nf.elt list

  (* `decodeModule (k, encoded)` decodes PARI's compact module/conductor representation.

     Equivalents: PARI/GP `bnfdecodemodule`. *)
  val decodeModule : Nf.t * IntInf.int -> Ideal.modulus

  (* `logClassGroup (b, l)` computes the `l`-adic logarithmic class group `Cl_l~(K)` for prime `l`.

     Equivalents: PARI/GP `bnflog`. *)
  val logClassGroup : t * IntInf.int -> AbelianGroup.t

  (* `logDegree (k, pr, l)` computes the logarithmic degree of `pr` for prime `l`.

     Equivalents: PARI/GP `bnflogdegree`. *)
  val logDegree : Nf.t * Nf.prime_ideal * IntInf.int -> int

  (* `logEf (k, pr, l)` computes the logarithmic ramification and inertia `(e~, f~)` at `pr`.

     Equivalents: PARI/GP `bnflogef`. *)
  val logEf : Nf.t * Nf.prime_ideal * IntInf.int -> int * int

  (* `dirZetaK (k, maxN)` computes the first `maxN` Dirichlet coefficients of the Dedekind zeta function `zeta_K(s)`.

     Equivalents: PARI/GP `dirzetak`. *)
  val dirZetaK : Nf.t * int -> IntInf.int vector
end
