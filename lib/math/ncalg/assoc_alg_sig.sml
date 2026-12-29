(* Finite-dimensional associative algebras over `Q`, `F_p`, or arbitrary runtime
   `RingCtx.field_ctx` given by multiplication tables: Wedderburn-Malcev radical
   and simple decomposition, center, subalgebras, quotients, tensor products,
   group algebras, and isomorphism testing.

   Extracted from `lib/math/csa` into `lib/math/ncalg` in Pillar 0 with zero
   `lib/math/nf` dependency (relative quaternion algebras over number-field
   centers plug in via explicit pure hook `rel_quat_hook` supplied by
   `lib/math/csa`), enabling `lib/math/rep` and `lib/math/lie` to build cleanly
   on `AssocAlg` without dependency cycles.

   Area: Mathematics

   Equivalents: Magma `AssociativeAlgebra`, `JacobsonRadical`, `Centre`,
   `DirectSumDecomposition`, `WedderburnDecomposition`; PARI/GP `algtableinit`,
   `algradical`, `algsimpledec`, `algcenter`, `algsubalg`, `algquotient`,
   `algtensor`, `alggroup`, `algisisom`. *)
signature ASSOC_ALG =
sig
  (* ---- Types ---- *)

  (* Finite-dimensional associative algebra over `Q` or `F_p` specified by multiplication matrices `[M_1, ..., M_d]`. *)
  type t

  (* Element represented as a row coordinate vector in the algebra's basis. *)
  eqtype elt

  (* Generic structure-constant associative algebra over an arbitrary runtime `RingCtx.field_ctx`. *)
  type 'k gen_alg = {
    field : 'k RingCtx.field_ctx,
    dim : int,
    oneOpt : 'k vector option,
    mulTables : 'k MatCtx.mat vector
  }

  (* Algebra representation kind matching PARI `algtype`. *)
  datatype alg_kind =
      TableAlg    (* General multiplication-table algebra (`algtableinit`). *)
    | CyclicAlg   (* Cyclic algebra `(L/K, sigma, b)`. *)
    | QuatAlg     (* Quaternion algebra `(a, b)_K`. *)

  (* Optional pure hook supplied by `lib/math/csa` for relative quaternion algebras over a number-field center (`dim Z > 1`, `d = 4 * dim Z`). *)
  type rel_quat_hook = {
    isDivision : t -> bool option,
    isIsom : t * t -> RatMat.t option
  }

  (* ---- Construction and inspection ---- *)

  (* `tableInit (mulTables, primeOpt)` builds an associative algebra from multiplication matrices over `Q` (`NONE`) or `F_p` (`SOME p`).

     Equivalents: Magma `AssociativeAlgebra`; PARI/GP `algtableinit`. *)
  val tableInit : RatMat.t vector * IntInf.int option -> t

  (* `genInit (ctx, mulTables)` validates and constructs a generic associative algebra over runtime field `ctx`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if tables are malformed or non-associative.

     Equivalents: Magma `AssociativeAlgebra<K, n | ...>`. *)
  val genInit : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k gen_alg

  (* `genMul (al, x, y)` multiplies coordinate vectors `x` and `y` in generic algebra `al`. *)
  val genMul : 'k gen_alg * 'k vector * 'k vector -> 'k vector

  (* `genAlgebraCtx al` exposes generic algebra `al` as a first-class `RingCtx.algebra_ctx`. *)
  val genAlgebraCtx : 'k gen_alg -> ('k, 'k vector) RingCtx.algebra_ctx

  (* `groupAlg (group, primeOpt)` builds the group algebra `K[G]` of finite permutation group `group`.

     Equivalents: Magma `GroupAlgebra`; PARI/GP `alggroup`. *)
  val groupAlg : Perm.t list * IntInf.int option -> t

  (* `groupCenter (group, primeOpt)` builds the center `Z(K[G])` of the group algebra `K[G]`.

     Equivalents: PARI/GP `alggroupcenter`. *)
  val groupCenter : Perm.t list * IntInf.int option -> t

  (* `dim al` returns the dimension `d` of `al` over its base field.

     Equivalents: Magma `Dimension`; PARI/GP `algdim`. *)
  val dim : t -> int

  (* `char al` returns the characteristic `p` (`0` for `Q`).

     Equivalents: Magma `Characteristic`; PARI/GP `algchar`. *)
  val char : t -> IntInf.int

  (* `algType al` returns the representation kind of `al`.

     Equivalents: PARI/GP `algtype`. *)
  val algType : t -> alg_kind

  (* `mulTable al` returns the multiplication matrices `[M_1, ..., M_d]`.

     Equivalents: PARI/GP `algmultable`. *)
  val mulTable : t -> RatMat.t vector

  (* ---- Element arithmetic and linear representation ---- *)

  (* `fromCoords cs` builds an algebra element from basis coordinates. *)
  val fromCoords : Rational.t vector -> elt

  (* `toCoords x` returns basis coordinates of `x`. *)
  val toCoords : elt -> Rational.t vector

  (* `add (al, x, y)` computes `x + y`.

     Equivalents: PARI/GP `algadd`. *)
  val add : t * elt * elt -> elt

  (* `sub (al, x, y)` computes `x - y`.

     Equivalents: PARI/GP `algsub`. *)
  val sub : t * elt * elt -> elt

  (* `neg (al, x)` computes `-x`.

     Equivalents: PARI/GP `algneg`. *)
  val neg : t * elt -> elt

  (* `mul (al, x, y)` computes `x * y`.

     Equivalents: PARI/GP `algmul`. *)
  val mul : t * elt * elt -> elt

  (* `sqr (al, x)` computes `x^2`.

     Equivalents: PARI/GP `algsqr`. *)
  val sqr : t * elt -> elt

  (* `pow (al, x, n)` computes `x^n` for signed integer `n`.

     Equivalents: PARI/GP `algpow`. *)
  val pow : t * elt * IntInf.int -> elt

  (* `isInv (al, x)` returns `SOME (x^-1)` if `x` is invertible, else `NONE`.

     Equivalents: Magma `IsUnit`; PARI/GP `algisinv`, `alginv`. *)
  val isInv : t * elt -> elt option

  (* `isDivL (al, x, y)` returns `SOME z` with `x * z = y`, or `NONE` if no left quotient exists.

     Equivalents: PARI/GP `algisdivl`, `algdivl`. *)
  val isDivL : t * elt * elt -> elt option

  (* `divR (al, x, y)` returns `SOME z` with `z * y = x`, or `NONE`.

     Equivalents: PARI/GP `algdivr`. *)
  val divR : t * elt * elt -> elt option

  (* `polEval (al, poly, x)` evaluates scalar polynomial `poly(x)` in `al`.

     Equivalents: PARI/GP `algpoleval`. *)
  val polEval : t * RatPoly.t * elt -> elt

  (* `toMatrix (al, x, rightMul)` returns the matrix of multiplication by `x` (`rightMul = true` for right multiplication).

     Equivalents: Magma `RepresentationMatrix`; PARI/GP `algtomatrix`. *)
  val toMatrix : t * elt * bool -> RatMat.t

  (* `charPoly (al, x)` returns the reduced/regular characteristic polynomial of `x`.

     Equivalents: Magma `CharacteristicPolynomial`; PARI/GP `algcharpoly`. *)
  val charPoly : t * elt -> RatPoly.t

  (* `norm (al, x)` returns the norm of `x`.

     Equivalents: Magma `Norm`; PARI/GP `algnorm`. *)
  val norm : t * elt -> Rational.t

  (* `trace (al, x)` returns the trace of `x`.

     Equivalents: Magma `Trace`; PARI/GP `algtrace`. *)
  val trace : t * elt -> Rational.t

  (* `invol (al, x)` applies the canonical involution to `x`.

     Equivalents: PARI/GP `alginvol`. *)
  val invol : t * elt -> elt

  (* `random (rng, al, bound)` draws a random element of `al` with bounded coefficients.

     Equivalents: PARI/GP `algrandom`. *)
  val random : Random.gen * t * IntInf.int -> elt * Random.gen

  (* ---- Structural predicates, Wedderburn decomposition, and algebra constructions ---- *)

  (* `isAssociative (mulTables, primeOpt)` checks whether multiplication tables define an associative algebra.

     Equivalents: Magma `IsAssociative`; PARI/GP `algisassociative`. *)
  val isAssociative : RatMat.t vector * IntInf.int option -> bool

  (* `isCommutative al` checks whether `al` is commutative.

     Equivalents: Magma `IsCommutative`; PARI/GP `algiscommutative`. *)
  val isCommutative : t -> bool

  (* `isSimple al` checks whether `al` is a simple algebra.

     Equivalents: Magma `IsSimple`; PARI/GP `algissimple`. *)
  val isSimple : t -> bool

  (* `isSemisimple al` checks whether the Jacobson radical of `al` is zero.

     Equivalents: Magma `IsSemisimple`; PARI/GP `algissemisimple`. *)
  val isSemisimple : t -> bool

  (* `isDivision al` checks whether `al` is a division algebra over `Q` or `F_p` (use `isDivisionWithHook` when center is a number field of degree `> 1`).

     Equivalents: PARI/GP `algisdivision`. *)
  val isDivision : t -> bool

  (* `isDivisionWithHook hook al` tests division algebra using `hook` for relative quaternion algebras over number fields. *)
  val isDivisionWithHook : rel_quat_hook -> t -> bool

  (* `radical al` returns a row-basis matrix of the Jacobson radical `rad(al)`.

     Equivalents: Magma `JacobsonRadical`; PARI/GP `algradical`. *)
  val radical : t -> RatMat.t

  (* `center al` returns `(centerAlg, inclusionMat)` for the center `Z(al)`.

     Equivalents: Magma `Centre`; PARI/GP `algcenter`. *)
  val center : t -> t * RatMat.t

  (* `simpleDec al` computes `(radicalBasis, [(simpleFactor, projMat)])` via Wedderburn-Malcev decomposition.

     Equivalents: Magma `DirectSumDecomposition`; PARI/GP `algsimpledec`. *)
  val simpleDec : t -> RatMat.t * (t * RatMat.t) list

  (* `centralProj (al, idempotents)` decomposes `al` along central orthogonal idempotents.

     Equivalents: PARI/GP `algcentralproj`. *)
  val centralProj : t * elt list -> (t * RatMat.t) list

  (* `subAlg (al, basisMat)` constructs the subalgebra generated by the rows of `basisMat`.

     Equivalents: Magma `sub<al | ...>`; PARI/GP `algsubalg`. *)
  val subAlg : t * RatMat.t -> t * RatMat.t

  (* `quotient (al, idealBasis)` constructs the quotient algebra `al / I` (row basis `idealBasis`).

     Equivalents: Magma `quo<al | I>`; PARI/GP `algquotient`. *)
  val quotient : t * RatMat.t -> t * RatMat.t

  (* `tensor (al1, al2)` constructs the tensor product algebra `al1 (x) al2`.

     Equivalents: Magma `TensorProduct`; PARI/GP `algtensor`. *)
  val tensor : t * t -> t

  (* `primeSubAlg al` computes the prime subalgebra (over `F_p` or `Q`) of `al`.

     Equivalents: PARI/GP `algprimesubalg`. *)
  val primeSubAlg : t -> t * RatMat.t

  (* `isIsom (al1, al2)` returns `SOME isoMat` if `al1` and `al2` are isomorphic algebras, else `NONE`.

     Equivalents: Magma `IsIsomorphic`; PARI/GP `algisisom`. *)
  val isIsom : t * t -> RatMat.t option

  (* `isIsomWithHook hook (al1, al2)` tests algebra isomorphism using `hook` for relative quaternion algebras over number fields. *)
  val isIsomWithHook : rel_quat_hook -> t * t -> RatMat.t option

  (* `ringCtx al` exposes `al` as a first-class (possibly non-commutative) `RingCtx.ring_ctx`. *)
  val ringCtx : t -> elt RingCtx.ring_ctx
end
