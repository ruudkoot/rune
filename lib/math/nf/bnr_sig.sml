(* Ray class groups and computational Class Field Theory (`bnr`): conductors,
   class numbers, discriminant enumeration, Kummer & Stark class-field
   construction, Hecke L-values `L(1, chi)`, root numbers, Stark units, and
   Grunwald-Wang extensions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `bnrinit`, `bnrconductor`, `bnrconductorofchar`,
   `bnrisconductor`, `bnrclassno`, `bnrclassnolist`, `bnrdisc`, `bnrdisclist`,
   `bnrclassfield`, `bnrcompositum`, `bnrgaloisapply`, `bnrgaloismatrix`,
   `bnrisgalois`, `bnrisprincipal`, `bnrmap`, `bnrchar`, `bnrL1`,
   `bnrrootnumber`, `bnrstark`, `bnrstarkunit`, `nfgrunwaldwang`. *)
signature BNR =
sig
  (* ---- Types ---- *)

  (* Ray class group structure `Cl_m(K)` for base `Bnf.t` and modulus `m`. *)
  type t

  (* Character on the ray class group `Cl_m(K)`. *)
  type ray_char = AbelianGroup.char_elem

  (* ---- Ray class group construction and invariants ---- *)

  (* `init (baseBnf, modl, computeGens)` computes the ray class group `Cl_modl(K)`.

     Equivalents: PARI/GP `bnrinit`. *)
  val init : Bnf.t * Ideal.modulus * bool -> t

  (* `bnf r` returns the underlying `Bnf.t`. *)
  val bnf : t -> Bnf.t

  (* `modulus r` returns the defining modulus `(f, arch)`. *)
  val modulus : t -> Ideal.modulus

  (* `group r` returns the finite abelian ray class group `Cl_m(K)`.

     Equivalents: PARI/GP `.clgp`, `.no`, `.cyc`, `.gen`. *)
  val group : t -> AbelianGroup.t

  (* `classNo (baseBnf, modl, subOpt)` computes `|Cl_modl(K) / sub|` efficiently without full generators.

     Equivalents: PARI/GP `bnrclassno`. *)
  val classNo : Bnf.t * Ideal.modulus * AbelianGroup.subgroup option -> IntInf.int

  (* `classNoList (baseBnf, idealsWithBid)` computes ray class numbers for every modulus in `idealsWithBid`.

     Equivalents: PARI/GP `bnrclassnolist`. *)
  val classNoList : Bnf.t * (Ideal.t * Ideal.bid) list vector -> IntInf.int list vector

  (* `isPrincipal (r, idl)` returns ray class coordinates and optional totally-positive congruent generator.

     Equivalents: PARI/GP `bnrisprincipal`. *)
  val isPrincipal : t * Ideal.t -> {coords : IntInf.int list, generator : Nf.elt option}

  (* ---- Conductors, discriminants, Galois action, and characters ---- *)

  (* `conductor (r, subOpt)` computes the exact conductor modulus of the class field corresponding to `subOpt`.

     Equivalents: PARI/GP `bnrconductor`. *)
  val conductor : t * AbelianGroup.subgroup option -> Ideal.modulus

  (* `conductorOfChar (r, chi)` computes the exact conductor of ray class character `chi`.

     Equivalents: PARI/GP `bnrconductorofchar`. *)
  val conductorOfChar : t * ray_char -> Ideal.modulus

  (* `isConductor (r, subOpt)` returns `true` iff `modulus r` equals the exact conductor of `subOpt`.

     Equivalents: PARI/GP `bnrisconductor`. *)
  val isConductor : t * AbelianGroup.subgroup option -> bool

  (* `disc (r, subOpt)` returns `(degree, r1, absDisc)` of the class field corresponding to `subOpt`.

     Equivalents: PARI/GP `bnrdisc`. *)
  val disc : t * AbelianGroup.subgroup option -> {degree : IntInf.int, r1 : int, absDisc : IntInf.int}

  (* `discList (baseBnf, bound, archMask)` enumerates conductors and discriminants of abelian extensions of `K` with `N(f) <= bound`.

     Equivalents: PARI/GP `bnrdisclist`. *)
  val discList : Bnf.t * int * bool vector option -> {modulus : Ideal.modulus, degree : IntInf.int, absDisc : IntInf.int} list

  (* `charList (r, subgroup, valsOpt)` lists all ray class characters trivial on `subgroup` (matching `valsOpt` on extra generators).

     Equivalents: PARI/GP `bnrchar`. *)
  val charList : t * AbelianGroup.subgroup * (Nf.elt * Rational.t) list option -> ray_char list

  (* `galoisApply (r, auto, x)` applies a base-field automorphism `auto` to an ideal/ray element.

     Equivalents: PARI/GP `bnrgaloisapply`. *)
  val galoisApply : t * RatPoly.t * Ideal.t -> IntInf.int list

  (* `galoisMatrix (r, auto)` returns the integer matrix of `auto` acting on `Cl_m(K)`.

     Equivalents: PARI/GP `bnrgaloismatrix`. *)
  val galoisMatrix : t * RatPoly.t -> IntMat.t

  (* `isGalois (r, subgroup)` tests whether the class field for `subgroup` is Galois over `Q`.

     Equivalents: PARI/GP `bnrisgalois`. *)
  val isGalois : t * AbelianGroup.subgroup -> bool

  (* `map (r1, r2)` computes the canonical projection homomorphism `Cl_{m1}(K) -> Cl_{m2}(K)` (`m2 | m1`).

     Equivalents: PARI/GP `bnrmap`. *)
  val map : t * t -> IntMat.t

  (* `compositum (r1, s1, r2, s2)` computes the subgroup of the LCM ray class group giving the compositum of two abelian extensions.

     Equivalents: PARI/GP `bnrcompositum`. *)
  val compositum : t * AbelianGroup.subgroup * t * AbelianGroup.subgroup -> t * AbelianGroup.subgroup

  (* ---- Class field construction, Hecke L-values, Stark units, and Grunwald-Wang ---- *)

  (* `classField (r, subOpt)` computes relative (or absolute) defining polynomials for the abelian class field of `subOpt` via Kummer + Stark.

     Equivalents: PARI/GP `bnrclassfield`. *)
  val classField : t * AbelianGroup.subgroup option -> Nf.elt PolyCtx.poly list

  (* `l1 prec (r, subOpt)` evaluates `L(1, chi)` for all non-trivial characters trivial on `subOpt` via `LSeries`.

     Equivalents: PARI/GP `bnrL1`. *)
  val l1 : int -> t * AbelianGroup.subgroup option -> (ray_char * ComplexBall.t) list

  (* `rootNumber prec (r, chi)` computes the Artin root number `W(chi)` (`|W(chi)| = 1`) of ray class character `chi`.

     Equivalents: PARI/GP `bnrrootnumber`. *)
  val rootNumber : int -> t * ray_char -> ComplexBall.t

  (* `stark prec (r, subOpt)` computes defining polynomials of real abelian extensions of totally real `K` via Stark's conjecture.

     Equivalents: PARI/GP `bnrstark`. *)
  val stark : int -> t * AbelianGroup.subgroup option -> IntPoly.t list

  (* `starkUnit prec (r, subOpt)` computes the numerical Stark unit(s) for totally real `K` and `subOpt`.

     Equivalents: PARI/GP `bnrstarkunit`. *)
  val starkUnit : int -> t * AbelianGroup.subgroup option -> RealBall.t list

  (* `grunwaldWang {baseNf, localExps, degree}` constructs a cyclic extension of `baseNf` of given `degree` matching prescribed local degrees at finite primes.

     Equivalents: PARI/GP `nfgrunwaldwang`. *)
  val grunwaldWang : {baseNf : Nf.t, localExps : (Nf.prime_ideal * int) list, degree : int} -> Nf.elt PolyCtx.poly
end
