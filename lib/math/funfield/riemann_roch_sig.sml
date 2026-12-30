(* Hess's Riemann-Roch algorithm for algebraic function fields: computing
   Riemann-Roch spaces `L(D)` via Paulus-Hess ideal lattice reduction over
   `K[x]` and `O_{F,oo}`, explicit `MathMap.hom` embeddings `K^l(D) -> F`,
   index of speciality, gap numbers, Weierstrass places, holomorphic
   differentials, and function field automorphisms.

   Area: Mathematics

   Equivalents: Magma V2.30 H46 `RiemannRochSpace`, `Dimension`,
   `IndexOfSpeciality`, `GapNumbers`, `WeierstrassPlaces`,
   `DifferentialSpace`, `CanonicalMap`, `Automorphisms`. *)
signature RIEMANN_ROCH =
sig
  (* ---- Types ---- *)

  (* Computed Riemann-Roch space `L(D) = {f in F^* : div(f) + D >= 0} U {0}`. *)
  type 'a rr_space = {
    divisor : 'a Divisor.divisor,                       (* Input divisor `D`. *)
    dim : int,                                          (* Exact dimension `l(D) = dim_K L(D)`. *)
    basis : 'a AlgFunField.elt vector,                  (* `K`-basis of `L(D)` inside `F`. *)
    map : ('a vector, 'a AlgFunField.elt) MathMap.hom   (* Linear isomorphism `K^l(D) -> L(D) <= F` with preimage. *)
  }

  (* Space of differentials `Omega(D) = {w in Omega_F : div(w) >= D} U {0}`. *)
  type 'a diff_space = {
    divisor : 'a Divisor.divisor,                             (* Lower bound divisor `D`. *)
    dim : int,                                                (* Dimension `i(D) = dim_K Omega(D)`. *)
    basis : 'a Divisor.differential vector,                   (* `K`-basis of `Omega(D)`. *)
    map : ('a vector, 'a Divisor.differential) MathMap.hom    (* Linear map `K^i(D) -> Omega(D)`. *)
  }

  (* Function field automorphism `sigma in Aut_K(F)` given by images of `(x, y)`. *)
  type 'a field_auto = {
    field : 'a AlgFunField.field,                            (* Parent function field `F`. *)
    xImage : 'a AlgFunField.elt,                             (* Image `sigma(x) in F`. *)
    yImage : 'a AlgFunField.elt,                             (* Image `sigma(y) in F`. *)
    hom : ('a AlgFunField.elt, 'a AlgFunField.elt) MathMap.hom (* Field automorphism homomorphism. *)
  }

  (* ---- Riemann-Roch spaces and dimensions ---- *)

  (* `riemannRochSpace d` computes `L(d)` via Hess's ideal-lattice reduction over finite and infinite maximal orders.

     Raises: `MathError.Error` with `Budget` or `Unsupported` if lattice dimension exceeds budget or field is inseparable.

     Equivalents: Magma V2.30 H46 `RiemannRochSpace`. *)
  val riemannRochSpace : 'a Divisor.divisor -> 'a rr_space

  (* `dimension d` returns the exact Riemann-Roch dimension `l(d) = dim L(d)`.

     Equivalents: Magma V2.30 H46 `Dimension`. *)
  val dimension : 'a Divisor.divisor -> int

  (* `basis d` returns a `K`-basis of `L(d)` inside `F`.

     Equivalents: Magma V2.30 H46 `Basis(D)`. *)
  val basis : 'a Divisor.divisor -> 'a AlgFunField.elt vector

  (* `indexOfSpeciality d` returns `i(d) = l(K_F - d) = l(d) - deg(d) + g - 1`.

     Equivalents: Magma V2.30 H46 `IndexOfSpeciality`. *)
  val indexOfSpeciality : 'a Divisor.divisor -> int

  (* `isSpecial d` returns `true` iff `indexOfSpeciality d > 0`.

     Equivalents: Magma V2.30 H46 `IsSpecial`. *)
  val isSpecial : 'a Divisor.divisor -> bool

  (* `differentialSpace d` computes `Omega(d) = {w : div(w) >= d} U {0}` and its linear embedding.

     Equivalents: Magma V2.30 H46 `DifferentialSpace`. *)
  val differentialSpace : 'a Divisor.divisor -> 'a diff_space

  (* `holomorphicDifferentials f` computes the `g`-dimensional space `Omega(0)` of holomorphic differentials of `f`. *)
  val holomorphicDifferentials : 'a AlgFunField.field -> 'a diff_space

  (* ---- Gap numbers, Weierstrass places, and reduction ---- *)

  (* `gapNumbers p` computes the Weierstrass gap sequence `1 <= n_1 < ... < n_g <= 2*g - 1` at place `p`.

     Equivalents: Magma V2.30 H46 `GapNumbers`. *)
  val gapNumbers : 'a Places.place -> int list

  (* `weierstrassWeight p` returns the Weierstrass weight `sum (n_i - i)` of place `p`. *)
  val weierstrassWeight : 'a Places.place -> int

  (* `isWeierstrassPlace p` returns `true` iff `weierstrassWeight p > 0`. *)
  val isWeierstrassPlace : 'a Places.place -> bool

  (* `weierstrassPlaces f` computes all Weierstrass places of `f` (for `genus f >= 2`) via the Wronskian divisor of holomorphic differentials.

     Equivalents: Magma V2.30 H46 `WeierstrassPlaces`. *)
  val weierstrassPlaces : 'a AlgFunField.field -> ('a Places.place * int) list

  (* `reduction (d, baseDiv)` reduces `d` modulo principal divisors relative to `baseDiv`, returning `(effDiv, shift, witness)`.

     Equivalents: Magma V2.30 H46 `Reduction`. *)
  val reduction : 'a Divisor.divisor * 'a Divisor.divisor -> {reduced : 'a Divisor.divisor, shift : int, witness : 'a AlgFunField.elt}

  (* `isPrincipalDivisor d` tests whether degree-`0` divisor `d` is principal, returning `SOME alpha` with `div(alpha) = d` or `NONE`.

     Equivalents: Magma V2.30 H46 `IsPrincipal`. *)
  val isPrincipalDivisor : 'a Divisor.divisor -> 'a AlgFunField.elt option

  (* `isLinearlyEquivalent (d1, d2)` tests whether `d1 - d2` is principal, returning `SOME alpha` with `d1 - d2 = div(alpha)` or `NONE`.

     Equivalents: Magma V2.30 H46 `IsLinearlyEquivalent`. *)
  val isLinearlyEquivalent : 'a Divisor.divisor * 'a Divisor.divisor -> 'a AlgFunField.elt option

  (* ---- Function field automorphisms ---- *)

  (* `automorphisms f` enumerates `K`-automorphisms of global or low-genus function field `f` bounded by `AlgFunField.budget f`.

     Raises: `MathError.Error` with `Budget` or `Unsupported` when automorphism group is infinite or exceeds budget.

     Equivalents: Magma V2.30 H46 `Automorphisms`. *)
  val automorphisms : 'a AlgFunField.field -> 'a field_auto list
end
