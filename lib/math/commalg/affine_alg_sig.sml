(* Affine commutative algebras `A = K[x_1, ..., x_n] / I` over any
   `RingCtx.field_ctx`, providing canonical normal-form arithmetic, `RingCtx`
   and `AlgebraCtx` adapters, Logar / Greuel-Pfister Noether normalization,
   finite-dimensional vector-space bases and multiplication representations,
   and `MathMap.hom` algebra homomorphisms.

   Area: Mathematics

   Equivalents: Magma `AffineAlgebra`, `NoetherNormalisation`,
   `IsFiniteDimensional`, `VectorSpace`, `RepresentationMatrix`,
   `MinimalPolynomial`, `hom`; Singular `noetherNormal`, `kbase`. *)
signature AFFINE_ALG =
sig
  (* Commutative algebra resource budget matching `COMM_ALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Affine commutative algebra handle `K[x_1, ..., x_n] / I` with reduced Groebner basis of `I`. *)
  type 'a alg

  (* Element of an affine algebra stored in canonical normal form modulo `I`. *)
  type 'a elt

  (* Linear change of coordinates witnessing Noether normalization `K[y_1, ..., y_d] -> A`. *)
  type 'a noether_norm = {
    freeVars : int list,
    transform : 'a MPoly.mpoly vector,
    inverseTransform : 'a MPoly.mpoly vector,
    integralGenerators : 'a MPoly.mpoly list
  }

  (* ---- Construction and inspection ---- *)

  (* `init bdg fctx (r, gens)` constructs the affine algebra `K[x]/<gens>` by computing the reduced Groebner basis of `<gens>`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` on invalid inputs.

     Equivalents: Magma `quo<P | I>`. *)
  val init :
      budget -> 'a RingCtx.field_ctx -> GroebnerCtx.ring * 'a MPoly.mpoly list
      -> ('a alg, 'a GroebnerCtx.poly list) MathError.decision

  (* `fromGroebnerBasis fctx (r, gb)` builds an affine algebra directly from a reduced Groebner basis `gb` in `r`. *)
  val fromGroebnerBasis : 'a RingCtx.field_ctx -> GroebnerCtx.ring * 'a GroebnerCtx.poly list -> 'a alg

  (* `spec a` returns the variable descriptor of `a`. *)
  val spec : 'a alg -> MPoly.ring_spec

  (* `definingBasis a` returns the reduced Groebner basis of the defining ideal of `a`. *)
  val definingBasis : 'a alg -> 'a GroebnerCtx.poly list

  (* ---- Element arithmetic ---- *)

  (* `zero a` returns `0` in `a`. *)
  val zero : 'a alg -> 'a elt

  (* `one a` returns `1` in `a`. *)
  val one : 'a alg -> 'a elt

  (* `fromMPoly (a, p)` reduces `p` modulo the defining ideal of `a`.

     Raises: `MathError.Error` with `RingMismatch` if spec differs from `a`. *)
  val fromMPoly : 'a alg * 'a MPoly.mpoly -> 'a elt

  (* `lift x` returns the canonical normal-form representative polynomial of `x`. *)
  val lift : 'a elt -> 'a MPoly.mpoly

  (* `add (a, x, y)` computes `x + y` in `a`. *)
  val add : 'a alg * 'a elt * 'a elt -> 'a elt

  (* `sub (a, x, y)` computes `x - y` in `a`. *)
  val sub : 'a alg * 'a elt * 'a elt -> 'a elt

  (* `neg (a, x)` computes `-x` in `a`. *)
  val neg : 'a alg * 'a elt -> 'a elt

  (* `scale (a, c, x)` computes `c * x` in `a`. *)
  val scale : 'a alg * 'a * 'a elt -> 'a elt

  (* `mul (a, x, y)` computes `x * y` reduced modulo `I`. *)
  val mul : 'a alg * 'a elt * 'a elt -> 'a elt

  (* `invOpt bdg (a, x)` computes `x^(-1)` in `a` via Groebner cofactor search, returning `NONE` if `x` is not a unit. *)
  val invOpt : budget -> 'a alg * 'a elt -> 'a elt option

  (* `equal (a, x, y)` tests exact equality `x = y` in `a`. *)
  val equal : 'a alg * 'a elt * 'a elt -> bool

  (* `isZero (a, x)` tests whether `x = 0` in `a`. *)
  val isZero : 'a alg * 'a elt -> bool

  (* `toString (a, x)` formats `x` in canonical ASCII notation. *)
  val toString : 'a alg * 'a elt -> string

  (* ---- Structural invariants, finite-dimensional representations, and Noether normalization ---- *)

  (* `dimension a` returns the Krull dimension of `a` (`~1` for the zero ring). *)
  val dimension : 'a alg -> int

  (* `isFiniteDimensional a` tests whether `dim_K a < oo` (equivalently `dimension a <= 0`).

     Equivalents: Magma `IsFiniteDimensional`. *)
  val isFiniteDimensional : 'a alg -> bool

  (* `vectorSpaceBasis a` returns the standard monomial `K`-basis of finite-dimensional `a`, or `NONE` if infinite-dimensional.

     Equivalents: Singular `kbase`. *)
  val vectorSpaceBasis : 'a alg -> 'a elt vector option

  (* `coordinates (a, x)` returns the coordinate row vector of `x` in `vectorSpaceBasis a`, or `NONE` if infinite-dimensional. *)
  val coordinates : 'a alg * 'a elt -> 'a vector option

  (* `representationMatrix (a, x)` returns the row-convention multiplication matrix of `x` on finite-dimensional `a`, or `NONE`.

     Equivalents: Magma `RepresentationMatrix`. *)
  val representationMatrix : 'a alg * 'a elt -> 'a MatCtx.mat option

  (* `minimalPolynomial (a, x)` computes the monic minimal polynomial of `x` over `K` in finite-dimensional `a`, or `NONE`.

     Equivalents: Magma `MinimalPolynomial`. *)
  val minimalPolynomial : 'a alg * 'a elt -> 'a PolyCtx.poly option

  (* `noetherNormalization bdg (rng, a)` computes a Noether normalization of `a` (Logar / Greuel-Pfister).

     Equivalents: Magma `NoetherNormalisation`; Singular `noetherNormal`. *)
  val noetherNormalization :
      budget -> Random.gen * 'a alg
      -> ('a noether_norm * Random.gen, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Algebraic contexts and homomorphisms ---- *)

  (* `ringCtx a` exposes `a` as a first-class commutative `RingCtx.ring_ctx`. *)
  val ringCtx : 'a alg -> 'a elt RingCtx.ring_ctx

  (* `algebraCtx a` exposes `a` as a first-class `RingCtx.algebra_ctx` over its base field. *)
  val algebraCtx : 'a alg -> ('a, 'a elt) RingCtx.algebra_ctx

  (* `hom (src, dst, images)` constructs an algebra homomorphism `src -> dst` mapping variable `x_i` to `images[i]`, validating that defining relations vanish.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if `images` do not satisfy the defining ideal of `src`.

     Equivalents: Magma `hom<src -> dst | images>`. *)
  val hom : 'a alg * 'a alg * 'a elt vector -> ('a elt, 'a elt) MathMap.hom

  (* `kernel bdg (src, dst, images)` computes the kernel ideal of the homomorphism `x_i |-> images[i]` in `src`.

     Equivalents: Magma `Kernel`. *)
  val kernel :
      budget -> 'a alg * 'a alg * 'a elt vector
      -> ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision
end
