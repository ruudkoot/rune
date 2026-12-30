(* Ring of symmetric functions over any commutative `RingCtx.ring_ctx` in all
   five classical bases (`Schur`, `Elem`, `Homog`, `Power`, `Mono`), with exact
   basis transitions (Kostka, Jacobi-Trudi, Murnaghan-Nakayama), Hall inner
   product, Littlewood-Richardson rule, skew Schur functions, plethysm,
   Frobenius characteristic map, and polynomial evaluation.

   Area: Mathematics

   Equivalents: Magma V2.30 `SymmetricFunctionAlgebra`, `Schur`, `Elementary`,
   `Homogeneous`, `PowerSum`, `Monomial`, `InnerProduct`, `Plethysm`, `Omega`,
   `SkewSchur`, `FrobeniusImage`, `LittlewoodRichardsonTensor`. *)
signature SYM_FN =
sig
  (* ---- Types ---- *)

  (* Integer partition represented as a weakly decreasing list of positive parts (`[]` for degree 0). *)
  type partition = int list

  (* Classical basis of the ring of symmetric functions. *)
  datatype basis =
      Schur  (* Schur basis `s_lambda`. *)
    | Elem   (* Elementary symmetric basis `e_lambda`. *)
    | Homog  (* Complete homogeneous basis `h_lambda`. *)
    | Power  (* Power-sum basis `p_lambda`. *)
    | Mono   (* Monomial symmetric basis `m_lambda`. *)

  (* Immutable sparse symmetric function over coefficient type `'a`, tagged with its current basis. *)
  type 'a t

  (* ---- Construction and inspection ---- *)

  (* `zero b` returns the zero symmetric function in basis `b`. *)
  val zero : basis -> 'a t

  (* `one ctx b` returns the multiplicative identity `1` (partition `[]` with coefficient `#one ctx`) in basis `b`. *)
  val one : 'a RingCtx.ring_ctx -> basis -> 'a t

  (* `const ctx (b, c)` returns the degree-0 symmetric function `c * 1` in basis `b`. *)
  val const : 'a RingCtx.ring_ctx -> basis * 'a -> 'a t

  (* `basisElem ctx (b, lambda)` returns the single basis element indexed by valid partition `lambda` in basis `b`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not a valid weakly decreasing positive partition. *)
  val basisElem : 'a RingCtx.ring_ctx -> basis * partition -> 'a t

  (* `fromTerms ctx (b, terms)` builds a canonical symmetric function in basis `b` by combining duplicate partitions and dropping zeros.

     Raises: `MathError.Error` with `Domain` if any partition key is invalid. *)
  val fromTerms : 'a RingCtx.ring_ctx -> basis * (partition * 'a) list -> 'a t

  (* `toTerms f` returns all non-zero `(partition, coeff)` terms of `f` in canonical degree-then-reverse-lexicographic order. *)
  val toTerms : 'a t -> (partition * 'a) list

  (* `basisOf f` returns the basis in which `f` is currently represented. *)
  val basisOf : 'a t -> basis

  (* `isZero f` returns `true` iff `f` has no non-zero terms. *)
  val isZero : 'a t -> bool

  (* `degree f` returns the maximum partition weight among non-zero terms of `f`, or `~1` if `f` is zero. *)
  val degree : 'a t -> int

  (* `isHomogeneous f` returns `true` iff all non-zero terms of `f` have the same degree (always `true` for zero). *)
  val isHomogeneous : 'a t -> bool

  (* `coeff ctx (f, lambda)` returns the coefficient of `lambda` in `f`'s current basis (`#zero ctx` if absent).

     Raises: `MathError.Error` with `Domain` if `lambda` is not a valid partition. *)
  val coeff : 'a RingCtx.ring_ctx -> 'a t * partition -> 'a

  (* `equal ctx (f, g)` tests mathematical equality of `f` and `g` (converting bases if needed).

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative. *)
  val equal : 'a RingCtx.ring_ctx -> 'a t * 'a t -> bool

  (* `toString ctx f` formats `f` in readable ASCII notation using basis prefix `s`, `e`, `h`, `p`, or `m`. *)
  val toString : 'a RingCtx.ring_ctx -> 'a t -> string

  (* ---- Arithmetic and fundamental involution ---- *)

  (* `add ctx (f, g)` computes `f + g` in `basisOf f` (coercing `g` to `basisOf f` when bases differ).

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `DivByZero` if coercion to `Power` requires non-invertible denominators. *)
  val add : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t

  (* `sub ctx (f, g)` computes `f - g` in `basisOf f` (coercing `g` to `basisOf f` when bases differ).

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `DivByZero` if coercion to `Power` requires non-invertible denominators. *)
  val sub : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t

  (* `neg ctx f` computes `-f` in `basisOf f`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a t -> 'a t

  (* `scale ctx (c, f)` computes `c * f` in `basisOf f`. *)
  val scale : 'a RingCtx.ring_ctx -> 'a * 'a t -> 'a t

  (* `mul ctx (f, g)` computes the product `f * g` in `basisOf f` (using multiplicative concatenation in `Elem`/`Homog`/`Power` and Littlewood-Richardson in `Schur`).

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `DivByZero`/`Budget` on impossible conversions or oversized degree. *)
  val mul : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t

  (* `pow ctx (f, n)` computes `f^n` (`n >= 0`) in `basisOf f` by binary exponentiation.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `ctx` is non-commutative. *)
  val pow : 'a RingCtx.ring_ctx -> 'a t * int -> 'a t

  (* `omega ctx f` applies the involution `omega` (`e_k <-> h_k`, `s_lambda <-> s_{lambda'}`) preserving `basisOf f`.

     Maps `p_lambda` to `(-1)^{|lambda| - length lambda} p_lambda` and is a ring automorphism with `omega (omega f) = f`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative.

     Equivalents: Magma V2.30 `Omega`. *)
  val omega : 'a RingCtx.ring_ctx -> 'a t -> 'a t

  (* ---- Exact basis transitions ---- *)

  (* `toBasis ctx b f` converts `f` exactly into basis `b`.

     Conversions among `Schur`, `Elem`, `Homog`, `Mono`, and from `Power` work over any commutative ring; conversion into `Power` requires invertible centralizer orders `z_mu`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, `DivByZero` if converting to `Power` needs non-invertible `z_mu`, or `Budget` if degree exceeds budget. *)
  val toBasis : 'a RingCtx.ring_ctx -> basis -> 'a t -> 'a t

  (* `toSchur ctx f` converts `f` exactly into the Schur basis `s_lambda`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

     Equivalents: Magma V2.30 `Schur` coercion. *)
  val toSchur : 'a RingCtx.ring_ctx -> 'a t -> 'a t

  (* `toElem ctx f` converts `f` exactly into the elementary symmetric basis `e_lambda`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

     Equivalents: Magma V2.30 `Elementary` coercion. *)
  val toElem : 'a RingCtx.ring_ctx -> 'a t -> 'a t

  (* `toHomog ctx f` converts `f` exactly into the complete homogeneous basis `h_lambda`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

     Equivalents: Magma V2.30 `Homogeneous` coercion. *)
  val toHomog : 'a RingCtx.ring_ctx -> 'a t -> 'a t

  (* `toPower ctx f` converts `f` exactly into the power-sum basis `p_lambda` via Murnaghan-Nakayama characters.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, `DivByZero` if a required `z_mu` is not invertible in `ctx`, or `Budget` if degree exceeds budget.

     Equivalents: Magma V2.30 `PowerSum` coercion. *)
  val toPower : 'a RingCtx.ring_ctx -> 'a t -> 'a t

  (* `toMono ctx f` converts `f` exactly into the monomial symmetric basis `m_lambda`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

     Equivalents: Magma V2.30 `Monomial` coercion. *)
  val toMono : 'a RingCtx.ring_ctx -> 'a t -> 'a t

  (* ---- Combinatorial coefficients, Hall inner product, skew Schur, plethysm, and maps ---- *)

  (* `kostka (lambda, mu)` computes the exact Kostka number `K_{lambda, mu}`, the number of SSYTs of shape `lambda` and content `mu`.

     Raises: `MathError.Error` with `Domain` if `lambda` or `mu` is not a valid partition.

     Equivalents: Magma V2.30 `KostkaNumber`. *)
  val kostka : partition * partition -> IntInf.int

  (* `characterValue (lambda, mu)` computes the irreducible `S_n`-character value `chi^lambda(mu)` via the Murnaghan-Nakayama rule.

     Returns `0` when `sum lambda <> sum mu`.

     Raises: `MathError.Error` with `Domain` if `lambda` or `mu` is not a valid partition.

     Equivalents: Magma V2.30 `SymmetricCharacterValue`. *)
  val characterValue : partition * partition -> IntInf.int

  (* `zCentralizer mu` computes the centralizer order `z_mu = prod_k k^{m_k} * m_k!` of a permutation of cycle type `mu`.

     Raises: `MathError.Error` with `Domain` if `mu` is not a valid partition. *)
  val zCentralizer : partition -> IntInf.int

  (* `lrCoeff (lambda, mu, nu)` computes the Littlewood-Richardson coefficient `c^lambda_{mu, nu}` (`s_mu * s_nu = sum c^lambda_{mu, nu} s_lambda`).

     Raises: `MathError.Error` with `Domain` if any argument is not a valid partition.

     Equivalents: Magma V2.30 `LittlewoodRichardsonTensor`. *)
  val lrCoeff : partition * partition * partition -> IntInf.int

  (* `skewSchur ctx (lambda, mu)` computes the skew Schur function `s_{lambda / mu} = sum_nu c^lambda_{mu, nu} s_nu` in the Schur basis.

     Returns zero if `mu` is not contained in `lambda`.

     Raises: `MathError.Error` with `Domain` if `lambda` or `mu` is not a valid partition, or `ctx` is non-commutative.

     Equivalents: Magma V2.30 `SkewSchur`. *)
  val skewSchur : 'a RingCtx.ring_ctx -> partition * partition -> 'a t

  (* `innerProduct ctx (f, g)` computes the Hall inner product `<f, g>` where `<s_lambda, s_mu> = delta_{lambda, mu}` and `<h_lambda, m_mu> = delta_{lambda, mu}`.

     Works over any commutative ring without divisions.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

     Equivalents: Magma V2.30 `InnerProduct`. *)
  val innerProduct : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a

  (* `plethysm ctx (f, g)` computes the plethysm `f[g]` in `basisOf f` via power-sum Adams operations `p_k[p_m] = p_{km}`.

     Works directly over fields of characteristic 0 (or large prime) and over characteristic-0 integral rings via exact lifting through `Q`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, `DivByZero` if required denominators are not invertible, or `Budget` if output degree exceeds budget.

     Equivalents: Magma V2.30 `Plethysm`. *)
  val plethysm : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t

  (* `frobeniusChar ctx (n, classFn)` computes the Frobenius characteristic `ch(classFn) = sum_{mu |- n} (classFn mu / z_mu) p_mu` in the Schur basis.

     Works over characteristic-0 fields and over characteristic-0 integral rings when `classFn` is a virtual character.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `ctx` is non-commutative, `DivByZero` if non-invertible denominators remain, or `Budget` if `n` exceeds budget.

     Equivalents: Magma V2.30 `FrobeniusImage`. *)
  val frobeniusChar : 'a RingCtx.ring_ctx -> int * (partition -> 'a) -> 'a t

  (* `evalPolynomial ctx (f, spec)` evaluates `f` as a concrete multivariate polynomial in the variables named by `spec`.

     Raises: `MathError.Error` with `Domain` if `ctx` is non-commutative, or `Budget` if expansion exceeds budget.

     Equivalents: Magma V2.30 `Polynomial`. *)
  val evalPolynomial : 'a RingCtx.ring_ctx -> 'a t * MPoly.ring_spec -> 'a MPoly.mpoly
end
