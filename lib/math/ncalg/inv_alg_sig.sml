(* Brooksbank-Wilson algebras with involution (`H96`): `*`-algebras, adjoint
   algebras of bilinear/quadratic forms, Taft `*`-invariant Wedderburn
   decompositions, simple `*`-algebra classification, and isometry groups.

   Classifies finite-field simple `*`-algebras into symplectic, orthogonal,
   unitary, and exchange types and computes generators of isometry and
   pseudo-isometry groups preserving systems of reflexive forms.

   Area: Mathematics

   Equivalents: Magma V2.30 `H96` (`Algebras with Involution`), `StarAlgebra`,
   `AdjointAlgebra`, `TaftDecomposition`, `RecogniseStarAlgebra`,
   `SimpleParameters`, `IsometryGroup`, `PseudoIsometryGroup`, `Star`. *)
signature INV_ALG =
sig
  (* ---- Types ---- *)

  (* Explicit algebra resource budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Brooksbank-Wilson classification of finite-dimensional simple `*`-algebras. *)
  datatype star_simple_type =
      SymplecticStar    (* Simple algebra with involution adjoint to a symplectic form. *)
    | OrthogonalStar    (* Simple algebra with involution adjoint to an orthogonal form. *)
    | UnitaryStar       (* Simple algebra with involution of second kind (unitary/Hermitian form). *)
    | ExchangeStar      (* Direct sum `S (+) S^op` with exchange involution `(a, b)* = (b, a)`. *)

  (* Origin of the involution attached to a `*`-algebra. *)
  datatype star_kind =
      TransposeStar        (* Matrix transpose involution `X |-> X^T`. *)
    | AdjointFormStar      (* Adjoint involution `(X, Y)* = (Y, X)` on a system of forms. *)
    | GroupInvolutionStar  (* Group algebra involution `g |-> g^-1`. *)
    | ExplicitStar         (* General linear anti-automorphism `S` with `S^2 = I`. *)

  (* Associative algebra equipped with a validated order-2 anti-automorphism `*`. *)
  type 'k t

  (* Element of a `*`-algebra `'k t`. *)
  type 'k elt

  (* Simple `*`-algebra direct summand produced by Brooksbank-Wilson / Taft decomposition. *)
  type 'k simple_star_factor = {
    factor : 'k t,
    starType : star_simple_type,
    dim : int,
    idempotent : 'k elt,
    formOpt : 'k MatCtx.mat option,
    fieldInvolutionOpt : ('k -> 'k) option
  }

  (* Taft `*`-invariant Wedderburn decomposition `A = S (+) J(A)` with `S* = S` and `J(A)* = J(A)`. *)
  type 'k taft_decomp = {
    radicalBasis : 'k elt vector,
    semisimpleSubalg : 'k t,
    simpleSummands : 'k simple_star_factor list,
    isRecognised : bool
  }

  (* Generators of the isometry or pseudo-isometry group of a system of forms in `GL(n, q)`. *)
  type 'k isometry_group = {
    degree : int,
    generators : 'k MatCtx.mat list,
    forms : 'k MatCtx.mat list,
    isPseudoIsometry : bool
  }

  (* ---- Construction and verification ---- *)

  (* `fromMulTablesAndStar (ctx, mulTables, starMat)` validates an associative `*`-algebra with involution matrix `starMat`.

     Requires `starMat^2 = I` and `(x * y)* = y* * x*`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if non-associative or `starMat` is not a valid involution.

     Equivalents: Magma V2.30 `StarAlgebra`. *)
  val fromMulTablesAndStar : 'k RingCtx.field_ctx * 'k MatCtx.mat vector * 'k MatCtx.mat -> 'k t

  (* `fromMatrixGensAndStar bdg (ctx, deg, gens, starFn)` spins the unital `*`-subalgebra of `M_deg(K)` closed under `starFn`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` if `starFn` fails anti-involution laws.

     Equivalents: Magma V2.30 `StarAlgebra`. *)
  val fromMatrixGensAndStar :
      budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list * ('k MatCtx.mat -> 'k MatCtx.mat) -> 'k t

  (* `adjointAlgebra bdg (ctx, forms)` computes the Brooksbank-Wilson adjoint `*`-algebra of reflexive bilinear forms `forms`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` if `forms` is empty or inconsistent.

     Equivalents: Magma V2.30 `AdjointAlgebra`. *)
  val adjointAlgebra : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat list -> 'k t

  (* `adjointOfPolarSpace bdg space` builds the adjoint `*`-algebra of a non-degenerate `PolarSpace.t`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val adjointOfPolarSpace : budget -> 'k PolarSpace.t -> 'k t

  (* `fromGroupInvolution bdg (ctx, gCtx, elems)` builds the group `*`-algebra `(K[G], g |-> g^-1)` on finite `elems`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromGroupInvolution : budget -> 'k RingCtx.field_ctx * 'g RingCtx.group_ctx * 'g vector -> 'k t

  (* `verifyInvolution alg` checks `star (star x) = x` and `star (x * y) = star y * star x` across the entire basis of `alg`. *)
  val verifyInvolution : 'k t -> bool

  (* `field alg` returns the base `RingCtx.field_ctx`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `dim alg` returns the dimension of `alg`. *)
  val dim : 'k t -> int

  (* `degreeOpt alg` returns `SOME n` if `alg` carries an ambient matrix degree `n`, else `NONE`. *)
  val degreeOpt : 'k t -> int option

  (* `starKind alg` returns the `star_kind` origin of the involution on `alg`. *)
  val starKind : 'k t -> star_kind

  (* `basis alg` returns the canonical basis elements of `alg`. *)
  val basis : 'k t -> 'k elt vector

  (* `zero alg` returns `0` in `alg`. *)
  val zero : 'k t -> 'k elt

  (* `oneOpt alg` returns `SOME 1` if `alg` is unital, else `NONE`. *)
  val oneOpt : 'k t -> 'k elt option

  (* `fromCoords (alg, cs)` constructs an element from basis coordinates `cs`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length cs <> dim alg`. *)
  val fromCoords : 'k t * 'k vector -> 'k elt

  (* `toCoords (alg, x)` extracts basis coordinates of `x`. *)
  val toCoords : 'k t * 'k elt -> 'k vector

  (* `toMatrixOpt (alg, x)` returns the ambient matrix representation of `x` when available. *)
  val toMatrixOpt : 'k t * 'k elt -> 'k MatCtx.mat option

  (* ---- Arithmetic and involution subspaces ---- *)

  (* `add (alg, x, y)` computes `x + y`. *)
  val add : 'k t * 'k elt * 'k elt -> 'k elt

  (* `sub (alg, x, y)` computes `x - y`. *)
  val sub : 'k t * 'k elt * 'k elt -> 'k elt

  (* `neg (alg, x)` computes `-x`. *)
  val neg : 'k t * 'k elt -> 'k elt

  (* `scale (alg, c, x)` computes `c * x`. *)
  val scale : 'k t * 'k * 'k elt -> 'k elt

  (* `mul (alg, x, y)` computes `x * y`. *)
  val mul : 'k t * 'k elt * 'k elt -> 'k elt

  (* `star (alg, x)` applies the involution `x |-> x*`.

     Equivalents: Magma V2.30 `Star`. *)
  val star : 'k t * 'k elt -> 'k elt

  (* `isSymmetric (alg, x)` returns `true` iff `x* = x`. *)
  val isSymmetric : 'k t * 'k elt -> bool

  (* `isSkewSymmetric (alg, x)` returns `true` iff `x* = -x`. *)
  val isSkewSymmetric : 'k t * 'k elt -> bool

  (* `isUnitaryElt (alg, x)` returns `true` iff `alg` is unital and `x * x* = 1` and `x* * x = 1`. *)
  val isUnitaryElt : 'k t * 'k elt -> bool

  (* `symmetricSpace alg` returns a basis of the symmetric subspace `{x in alg : x* = x}`. *)
  val symmetricSpace : 'k t -> 'k VecSpace.t

  (* `skewSymmetricSpace alg` returns a basis of the skew-symmetric Lie subspace `{x in alg : x* = -x}`. *)
  val skewSymmetricSpace : 'k t -> 'k VecSpace.t

  (* ---- Taft decomposition, simple classification, and isometry groups ---- *)

  (* `jacobsonRadical bdg alg` computes the `*`-invariant Jacobson radical `J(alg)`. *)
  val jacobsonRadical : budget -> 'k t -> 'k elt vector

  (* `isSimpleStar bdg alg` returns `true` iff `alg` has no proper nonzero `*`-invariant two-sided ideal. *)
  val isSimpleStar : budget -> 'k t -> bool

  (* `taftDecomposition bdg factorPoly alg` computes a `*`-invariant Taft-Wedderburn decomposition over general fields (char `<> 2`).

     Raises: `MathError.Error` with `Unsupported` if `char(K) = 2` and no `*`-invariant complement exists.

     Equivalents: Magma V2.30 `TaftDecomposition`. *)
  val taftDecomposition :
      budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t -> 'k taft_decomp

  (* `taftDecompositionFinite bdg ffCtx (rng, alg)` computes the Taft decomposition and simple `*`-types over finite field `ffCtx`.

     Equivalents: Magma V2.30 `TaftDecomposition`, `RecogniseStarAlgebra`. *)
  val taftDecompositionFinite :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k t -> 'k taft_decomp * Random.gen

  (* `classifySimpleStar bdg ffCtx (rng, alg)` classifies a simple finite-field `*`-algebra as symplectic, orthogonal, unitary, or exchange.

     Raises: `MathError.Error` with `Domain` if `alg` is not `*`-simple.

     Equivalents: Magma V2.30 `SimpleParameters`, `RecogniseStarAlgebra`. *)
  val classifySimpleStar :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k t -> star_simple_type * Random.gen

  (* `isometryGroup bdg ffCtx (rng, forms)` computes generators of the common isometry group `{g in GL(n, q) : g * F_i * g^T = F_i}`.

     Equivalents: Magma V2.30 `IsometryGroup`. *)
  val isometryGroup :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k isometry_group * Random.gen

  (* `pseudoIsometryGroup bdg ffCtx (rng, forms)` computes generators of the pseudo-isometry group normalizing the form span.

     Equivalents: Magma V2.30 `PseudoIsometryGroup`. *)
  val pseudoIsometryGroup :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k isometry_group * Random.gen

  (* `isIsometryOfForms ctx (forms, g)` checks that invertible `g` satisfies `g * F_i * g^T = F_i` for every `F_i` in `forms`. *)
  val isIsometryOfForms : 'k RingCtx.field_ctx -> 'k MatCtx.mat list * 'k MatCtx.mat -> bool
end
