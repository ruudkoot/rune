(* General finite-dimensional algebras (`H88`) over arbitrary runtime fields
   `'k RingCtx.field_ctx`, not required to be associative, commutative, or unital.

   Supports ideals (left, right, and two-sided via row-vector spinning),
   subalgebras, quotients with `MathMap.hom` projections, annihilators, center,
   nuclei, centroid, derivations, direct sums, tensor products, and opposites.

   Area: Mathematics

   Equivalents: Magma V2.30 `H88` (`Algebras`), `Algebra`, `sub`, `ideal`,
   `lideal`, `rideal`, `quo`, `Centre`, `Centroid`, `DerivationAlgebra`,
   `LeftNucleus`, `MidNucleus`, `RightNucleus`, `Annihilator`, `DirectSum`,
   `TensorProduct`. *)
signature GEN_ALG =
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

  (* General finite-dimensional algebra over `'k RingCtx.field_ctx`. *)
  type 'k t

  (* Algebra element represented as a coordinate row vector in the basis of `t`. *)
  type 'k elt = 'k vector

  (* Sidedness classification of an algebra ideal. *)
  datatype ideal_side =
      LeftIdeal       (* Closed under left multiplication `A * I <= I`. *)
    | RightIdeal      (* Closed under right multiplication `I * A <= I`. *)
    | TwoSidedIdeal   (* Closed under both left and right multiplication. *)

  (* Ideal of a general algebra represented by its canonical RREF row basis. *)
  type 'k ideal

  (* Result of constructing a subalgebra with its canonical basis and inclusion map. *)
  type 'k subalg_result = {
    subalg : 'k t,
    basis : 'k MatCtx.mat,
    inclusion : ('k elt, 'k elt) MathMap.hom
  }

  (* Result of constructing a quotient algebra `A / I` with projection and lift. *)
  type 'k quotient_result = {
    quot : 'k t,
    projection : ('k elt, 'k elt) MathMap.hom,
    lift : 'k elt -> 'k elt
  }

  (* ---- Construction and inspection ---- *)

  (* `fromBasisProducts bdg (ctx, products)` builds an algebra with `e_i * e_j = products[i][j]`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` on malformed tables.

     Equivalents: Magma V2.30 `Algebra`. *)
  val fromBasisProducts : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k t

  (* `fromStructureConstants bdg (ctx, dim, mulBasis)` builds an algebra where `e_i * e_j = mulBasis (i, j)`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` on invalid dimension or output length. *)
  val fromStructureConstants : budget -> 'k RingCtx.field_ctx * int * (int * int -> 'k vector) -> 'k t

  (* `fromAssocGen alg` views an `AssocAlg.gen_alg` as a general algebra. *)
  val fromAssocGen : 'k AssocAlg.gen_alg -> 'k t

  (* `toAssocGenOpt alg` converts associative `alg` to an `AssocAlg.gen_alg`, or returns `NONE` if non-associative. *)
  val toAssocGenOpt : 'k t -> 'k AssocAlg.gen_alg option

  (* `toMultilinear alg` exposes the multiplication map `A x A -> A` as a valence-3 `Multilinear.tensor`. *)
  val toMultilinear : 'k t -> 'k Multilinear.tensor

  (* `field alg` returns the base `RingCtx.field_ctx` of `alg`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `dim alg` returns the vector-space dimension `d` of `alg`.

     Equivalents: Magma V2.30 `Dimension`. *)
  val dim : 'k t -> int

  (* `basis alg` returns the standard basis vectors `#[e_0, ..., e_{d-1}]` of `alg`. *)
  val basis : 'k t -> 'k elt vector

  (* `basisProducts alg` returns the 3D table `products` with `products[i][j] = e_i * e_j`. *)
  val basisProducts : 'k t -> 'k vector vector vector

  (* `zero alg` returns the zero element of `alg`. *)
  val zero : 'k t -> 'k elt

  (* `oneOpt alg` returns `SOME 1` if `alg` has a two-sided multiplicative identity, else `NONE`. *)
  val oneOpt : 'k t -> 'k elt option

  (* `hasUnit alg` returns `true` iff `alg` has a two-sided multiplicative identity.

     Equivalents: Magma V2.30 `IsUnitary`. *)
  val hasUnit : 'k t -> bool

  (* `equal (alg, x, y)` tests element equality in `alg`. *)
  val equal : 'k t * 'k elt * 'k elt -> bool

  (* `toString (alg, x)` formats element `x` in readable ASCII basis notation. *)
  val toString : 'k t * 'k elt -> string

  (* ---- Element arithmetic and regular representations ---- *)

  (* `add (alg, x, y)` computes `x + y`. *)
  val add : 'k t * 'k elt * 'k elt -> 'k elt

  (* `sub (alg, x, y)` computes `x - y`. *)
  val sub : 'k t * 'k elt * 'k elt -> 'k elt

  (* `neg (alg, x)` computes `-x`. *)
  val neg : 'k t * 'k elt -> 'k elt

  (* `scale (alg, c, x)` computes scalar multiple `c * x`. *)
  val scale : 'k t * 'k * 'k elt -> 'k elt

  (* `mul (alg, x, y)` computes the bilinear product `x * y`. *)
  val mul : 'k t * 'k elt * 'k elt -> 'k elt

  (* `commutator (alg, x, y)` computes `[x, y] = x * y - y * x`. *)
  val commutator : 'k t * 'k elt * 'k elt -> 'k elt

  (* `associator (alg, x, y, z)` computes `(x * y) * z - x * (y * z)`. *)
  val associator : 'k t * 'k elt * 'k elt * 'k elt -> 'k elt

  (* `leftMulMatrix (alg, x)` returns the matrix `L_x` with row `j` equal to `x * e_j` (`v * L_x = x * v`).

     Equivalents: Magma V2.30 `RepresentationMatrix`. *)
  val leftMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat

  (* `rightMulMatrix (alg, x)` returns the matrix `R_x` with row `i` equal to `e_i * x` (`v * R_x = v * x`).

     Equivalents: Magma V2.30 `RepresentationMatrix`. *)
  val rightMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat

  (* `isUnit (alg, x)` returns `true` iff `alg` is unital and `x` has a two-sided inverse.

     Equivalents: Magma V2.30 `IsUnit`. *)
  val isUnit : 'k t * 'k elt -> bool

  (* `invOpt (alg, x)` returns `SOME (x^-1)` if `alg` is unital and `x` is two-sided invertible, else `NONE`. *)
  val invOpt : 'k t * 'k elt -> 'k elt option

  (* `random (rng, drawScalar, alg)` samples a random element of `alg` using scalar sampler `drawScalar`. *)
  val random : Random.gen * (Random.gen -> 'k * Random.gen) * 'k t -> 'k elt * Random.gen

  (* ---- Structural predicates ---- *)

  (* `isAssociative alg` tests `(e_i * e_j) * e_k = e_i * (e_j * e_k)` for all basis triples.

     Equivalents: Magma V2.30 `IsAssociative`. *)
  val isAssociative : 'k t -> bool

  (* `isCommutative alg` tests `e_i * e_j = e_j * e_i` for all basis pairs.

     Equivalents: Magma V2.30 `IsCommutative`. *)
  val isCommutative : 'k t -> bool

  (* `isAlternative alg` tests the left and right Moufang/alternative identities `(x*x)*y = x*(x*y)` and `(y*x)*x = y*(x*x)`. *)
  val isAlternative : 'k t -> bool

  (* `isLie alg` tests skew-symmetry (`x * x = 0`) and the Jacobi identity on basis elements. *)
  val isLie : 'k t -> bool

  (* `isJordan alg` tests commutativity and the Jordan identity `(x^2 * y) * x = x^2 * (y * x)`. *)
  val isJordan : 'k t -> bool

  (* ---- Subalgebras, ideals, quotients, and annihilators ---- *)

  (* `subalgebra bdg (alg, gens)` builds the smallest subalgebra of `alg` containing `gens`.

     Raises: `MathError.Error` with `DimensionMismatch` if any generator has wrong length.

     Equivalents: Magma V2.30 `sub`. *)
  val subalgebra : budget -> 'k t * 'k elt list -> 'k subalg_result

  (* `ideal bdg (alg, side, gens)` constructs the left, right, or two-sided ideal of `alg` generated by `gens`.

     Raises: `MathError.Error` with `DimensionMismatch` if any generator has wrong length.

     Equivalents: Magma V2.30 `ideal`, `lideal`, `rideal`. *)
  val ideal : budget -> 'k t * ideal_side * 'k elt list -> 'k ideal

  (* `idealSide id` returns the sidedness (`LeftIdeal`, `RightIdeal`, or `TwoSidedIdeal`) of `id`. *)
  val idealSide : 'k ideal -> ideal_side

  (* `idealDim id` returns the vector-space dimension of `id`. *)
  val idealDim : 'k ideal -> int

  (* `idealBasis id` returns the canonical RREF basis matrix of `id`. *)
  val idealBasis : 'k ideal -> 'k MatCtx.mat

  (* `idealSpace id` exposes `id` as a `VecSpace.t`. *)
  val idealSpace : 'k ideal -> 'k VecSpace.t

  (* `idealMember (id, x)` tests whether `x` belongs to `id`. *)
  val idealMember : 'k ideal * 'k elt -> bool

  (* `idealSum (i1, i2)` returns the ideal sum `i1 + i2`.

     Raises: `MathError.Error` with `RingMismatch` if ideals belong to different algebras. *)
  val idealSum : 'k ideal * 'k ideal -> 'k ideal

  (* `idealMeet (i1, i2)` returns the ideal intersection `i1 cap i2`.

     Raises: `MathError.Error` with `RingMismatch` if ideals belong to different algebras. *)
  val idealMeet : 'k ideal * 'k ideal -> 'k ideal

  (* `idealProduct bdg (i1, i2)` returns the product ideal `i1 * i2` spanned by `{a * b : a in i1, b in i2}`.

     Raises: `MathError.Error` with `RingMismatch` if ideals belong to different algebras. *)
  val idealProduct : budget -> 'k ideal * 'k ideal -> 'k ideal

  (* `quotient (alg, id)` constructs the quotient algebra `alg / id` for a two-sided ideal `id`.

     Raises: `MathError.Error` with `Domain` if `id` is not a two-sided ideal of `alg`.

     Equivalents: Magma V2.30 `quo`. *)
  val quotient : 'k t * 'k ideal -> 'k quotient_result

  (* `leftAnnihilator (alg, sub)` returns `{x in alg : x * sub = 0}`.

     Equivalents: Magma V2.30 `LeftAnnihilator`. *)
  val leftAnnihilator : 'k t * 'k VecSpace.t -> 'k VecSpace.t

  (* `rightAnnihilator (alg, sub)` returns `{x in alg : sub * x = 0}`.

     Equivalents: Magma V2.30 `RightAnnihilator`. *)
  val rightAnnihilator : 'k t * 'k VecSpace.t -> 'k VecSpace.t

  (* `annihilator (alg, sub)` returns the two-sided annihilator `{x in alg : x * sub = 0 and sub * x = 0}`.

     Equivalents: Magma V2.30 `Annihilator`. *)
  val annihilator : 'k t * 'k VecSpace.t -> 'k VecSpace.t

  (* ---- Center, nuclei, centroid, derivations, and algebra products ---- *)

  (* `center alg` computes the commutative and associative center `Z(alg)` of `alg`.

     Equivalents: Magma V2.30 `Centre`. *)
  val center : 'k t -> 'k subalg_result

  (* `leftNucleus alg` returns `{x in alg : (x * y) * z = x * (y * z) for all y, z}`.

     Equivalents: Magma V2.30 `LeftNucleus`. *)
  val leftNucleus : 'k t -> 'k VecSpace.t

  (* `midNucleus alg` returns `{y in alg : (x * y) * z = x * (y * z) for all x, z}`.

     Equivalents: Magma V2.30 `MidNucleus`. *)
  val midNucleus : 'k t -> 'k VecSpace.t

  (* `rightNucleus alg` returns `{z in alg : (x * y) * z = x * (y * z) for all x, y}`.

     Equivalents: Magma V2.30 `RightNucleus`. *)
  val rightNucleus : 'k t -> 'k VecSpace.t

  (* `nucleus alg` returns the intersection of the left, middle, and right nuclei of `alg`.

     Equivalents: Magma V2.30 `Nucleus`. *)
  val nucleus : 'k t -> 'k VecSpace.t

  (* `centroid alg` computes a basis of endomorphisms `C` with `(x * y) * C = (x * C) * y = x * (y * C)`.

     Equivalents: Magma V2.30 `Centroid`. *)
  val centroid : 'k t -> 'k MatCtx.mat list

  (* `derivations alg` computes a basis of derivations `D` satisfying `(x * y) * D = (x * D) * y + x * (y * D)`.

     Equivalents: Magma V2.30 `DerivationAlgebra`. *)
  val derivations : 'k t -> 'k MatCtx.mat list

  (* `directSum (a1, a2)` builds the direct sum algebra `a1 (+) a2`.

     Raises: `MathError.Error` with `RingMismatch` if fields differ.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : 'k t * 'k t -> 'k t

  (* `tensorProduct bdg (a1, a2)` builds the tensor product algebra `a1 (x) a2`.

     Raises: `MathError.Error` with `RingMismatch` or `Budget` if incompatible or oversized.

     Equivalents: Magma V2.30 `TensorProduct`. *)
  val tensorProduct : budget -> 'k t * 'k t -> 'k t

  (* `opposite alg` builds the opposite algebra `alg^op` with multiplication `x *_op y = y * x`. *)
  val opposite : 'k t -> 'k t

  (* `algebraCtx alg` exposes `alg` as a first-class `RingCtx.algebra_ctx`. *)
  val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
end
