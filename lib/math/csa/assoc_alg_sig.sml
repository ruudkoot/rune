(* Finite-dimensional associative algebras over `Q`, `F_p`, or a number field
   given by multiplication tables: Wedderburn-Malcev radical and simple
   decomposition, center, subalgebras, quotients, tensor products, group
   algebras, and isomorphism testing.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `algtableinit`, `algadd`, `algsub`, `algneg`, `algmul`,
   `algsqr`, `algpow`, `alginv`, `algdivl`, `algdivr`, `algpoleval`, `algdim`,
   `algchar`, `algcharpoly`, `algnorm`, `algtrace`, `algtomatrix`, `algcenter`,
   `algradical`, `algisassociative`, `algiscommutative`, `algissimple`,
   `algissemisimple`, `algisdivision`, `algisinv`, `algisdivl`, `algisisom`,
   `algsimpledec`, `algcentralproj`, `algsubalg`, `algquotient`, `algtensor`,
   `algprimesubalg`, `alggroup`, `alggroupcenter`, `algrandom`, `alginvol`,
   `algtype`, `algmultable`. *)
signature ASSOC_ALG =
sig
  (* ---- Types ---- *)

  (* Finite-dimensional associative algebra over `Q` or `F_p` specified by left-multiplication matrices `[M_1, ..., M_d]`. *)
  type t

  (* Element represented as a coordinate vector in the algebra's basis. *)
  eqtype elt

  (* Algebra representation kind matching PARI `algtype`. *)
  datatype alg_kind =
      TableAlg    (* General multiplication-table algebra (`algtableinit`). *)
    | CyclicAlg   (* Cyclic algebra `(L/K, sigma, b)`. *)
    | QuatAlg     (* Quaternion algebra `(a, b)_K`. *)

  (* ---- Construction and inspection ---- *)

  (* `tableInit (mulTables, primeOpt)` builds an associative algebra from left-multiplication matrices over `Q` (`NONE`) or `F_p` (`SOME p`).

     Equivalents: PARI/GP `algtableinit`. *)
  val tableInit : RatMat.t vector * IntInf.int option -> t

  (* `groupAlg (group, primeOpt)` builds the group algebra `K[G]` of finite permutation group `group`.

     Equivalents: PARI/GP `alggroup`. *)
  val groupAlg : Perm.t list * IntInf.int option -> t

  (* `groupCenter (group, primeOpt)` builds the center `Z(K[G])` of the group algebra `K[G]`.

     Equivalents: PARI/GP `alggroupcenter`. *)
  val groupCenter : Perm.t list * IntInf.int option -> t

  (* `dim al` returns the dimension `d` of `al` over its base field.

     Equivalents: PARI/GP `algdim`. *)
  val dim : t -> int

  (* `char al` returns the characteristic `p` (`0` for `Q`).

     Equivalents: PARI/GP `algchar`. *)
  val char : t -> IntInf.int

  (* `algType al` returns the representation kind of `al`.

     Equivalents: PARI/GP `algtype`. *)
  val algType : t -> alg_kind

  (* `mulTable al` returns the left-multiplication matrices `[M_1, ..., M_d]`.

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

     Equivalents: PARI/GP `algisinv`, `alginv`. *)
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

  (* `toMatrix (al, x, rightMul)` returns the matrix of left (or right when `rightMul = true`) multiplication by `x`.

     Equivalents: PARI/GP `algtomatrix`. *)
  val toMatrix : t * elt * bool -> RatMat.t

  (* `charPoly (al, x)` returns the reduced/regular characteristic polynomial of `x`.

     Equivalents: PARI/GP `algcharpoly`. *)
  val charPoly : t * elt -> RatPoly.t

  (* `norm (al, x)` returns the norm `det(L_x)` of `x`.

     Equivalents: PARI/GP `algnorm`. *)
  val norm : t * elt -> Rational.t

  (* `trace (al, x)` returns the trace `Tr(L_x)` of `x`.

     Equivalents: PARI/GP `algtrace`. *)
  val trace : t * elt -> Rational.t

  (* `invol (al, x)` applies the canonical involution to `x`.

     Equivalents: PARI/GP `alginvol`. *)
  val invol : t * elt -> elt

  (* `random (rng, al, bound)` draws a random element of `al` with bounded coefficients.

     Equivalents: PARI/GP `algrandom`. *)
  val random : Random.gen * t * IntInf.int -> elt * Random.gen

  (* ---- Structural predicates, Wedderburn decomposition, and algebra constructions ---- *)

  (* `isAssociative (mulTables, primeOpt)` checks whether multiplication tables define an associative algebra.

     Equivalents: PARI/GP `algisassociative`. *)
  val isAssociative : RatMat.t vector * IntInf.int option -> bool

  (* `isCommutative al` checks whether `al` is commutative.

     Equivalents: PARI/GP `algiscommutative`. *)
  val isCommutative : t -> bool

  (* `isSimple al` checks whether `al` is a simple algebra.

     Equivalents: PARI/GP `algissimple`. *)
  val isSimple : t -> bool

  (* `isSemisimple al` checks whether the Jacobson radical of `al` is zero.

     Equivalents: PARI/GP `algissemisimple`. *)
  val isSemisimple : t -> bool

  (* `isDivision al` checks whether `al` is a division algebra.

     Equivalents: PARI/GP `algisdivision`. *)
  val isDivision : t -> bool

  (* `radical al` returns a basis matrix of the Jacobson radical `rad(al)`.

     Equivalents: PARI/GP `algradical`. *)
  val radical : t -> RatMat.t

  (* `center al` returns `(centerAlg, inclusionMat)` for the center `Z(al)`.

     Equivalents: PARI/GP `algcenter`. *)
  val center : t -> t * RatMat.t

  (* `simpleDec al` computes `(radicalBasis, [(simpleFactor, projMat)])` via Wedderburn-Malcev decomposition.

     Equivalents: PARI/GP `algsimpledec`. *)
  val simpleDec : t -> RatMat.t * (t * RatMat.t) list

  (* `centralProj (al, idempotents)` decomposes `al` along central orthogonal idempotents.

     Equivalents: PARI/GP `algcentralproj`. *)
  val centralProj : t * elt list -> (t * RatMat.t) list

  (* `subAlg (al, basisMat)` constructs the subalgebra generated by the columns of `basisMat`.

     Equivalents: PARI/GP `algsubalg`. *)
  val subAlg : t * RatMat.t -> t * RatMat.t

  (* `quotient (al, idealBasis)` constructs the quotient algebra `al / I`.

     Equivalents: PARI/GP `algquotient`. *)
  val quotient : t * RatMat.t -> t * RatMat.t

  (* `tensor (al1, al2)` constructs the tensor product algebra `al1 (x) al2`.

     Equivalents: PARI/GP `algtensor`. *)
  val tensor : t * t -> t

  (* `primeSubAlg al` computes the prime subalgebra (over `F_p` or `Q`) of `al`.

     Equivalents: PARI/GP `algprimesubalg`. *)
  val primeSubAlg : t -> t * RatMat.t

  (* `isIsom (al1, al2)` returns `SOME isoMat` if `al1` and `al2` are isomorphic algebras, else `NONE`.

     Equivalents: PARI/GP `algisisom`. *)
  val isIsom : t * t -> RatMat.t option

  (* `ringCtx al` exposes `al` as a first-class (possibly non-commutative) `RingCtx.ring_ctx`. *)
  val ringCtx : t -> elt RingCtx.ring_ctx
end
