(* Typed Magma V2.30 affine algebra facade (`H118`: `AlgAff`), wrapping
   `AFFINE_ALG` quotients `K[x]/I`, Noether normalization, finite-dimensional
   vector-space bases, representation matrices, and homomorphisms.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H118 (`RngMPolRes` / `AlgAff`). *)
signature MAGMA_ALG_AFF =
sig
  (* Affine commutative algebra handle `K[x_1, ..., x_n] / I`. *)
  type 'a alg_aff

  (* Element of an affine algebra in canonical normal form. *)
  type 'a alg_aff_elt

  (* `AffineAlgebra (bdg, fctx, r, rels)` constructs `K[x] / <rels>`.

     Equivalents: Magma V2.30 `quo<P | I>`. *)
  val AffineAlgebra :
      MathBudget.t * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list
      -> ('a alg_aff, 'a MPoly.mpoly list) MathError.decision

  (* `Elt (A, p)` projects polynomial `p` into affine algebra `A`. *)
  val Elt : 'a alg_aff * 'a MPoly.mpoly -> 'a alg_aff_elt

  (* `NormalForm x` extracts the canonical normal-form polynomial representative of `x`.

     Equivalents: Magma V2.30 `NormalForm`. *)
  val NormalForm : 'a alg_aff_elt -> 'a MPoly.mpoly

  (* `Dimension A` returns the Krull dimension of `A`.

     Equivalents: Magma V2.30 `Dimension`. *)
  val Dimension : 'a alg_aff -> int

  (* `IsFiniteDimensional A` tests whether `dim_K A < oo`.

     Equivalents: Magma V2.30 `IsFiniteDimensional`. *)
  val IsFiniteDimensional : 'a alg_aff -> bool

  (* `VectorSpaceBasis A` returns a `K`-basis of finite-dimensional `A`, or `NONE`.

     Equivalents: Magma V2.30 `VectorSpace`. *)
  val VectorSpaceBasis : 'a alg_aff -> 'a alg_aff_elt vector option

  (* `RepresentationMatrix (A, x)` returns the multiplication matrix of `x` on finite-dimensional `A`, or `NONE`.

     Equivalents: Magma V2.30 `RepresentationMatrix`. *)
  val RepresentationMatrix : 'a alg_aff * 'a alg_aff_elt -> 'a MatCtx.mat option

  (* `MinimalPolynomial (A, x)` computes the minimal polynomial of `x` in finite-dimensional `A`, or `NONE`.

     Equivalents: Magma V2.30 `MinimalPolynomial`. *)
  val MinimalPolynomial : 'a alg_aff * 'a alg_aff_elt -> 'a PolyCtx.poly option

  (* `NoetherNormalisation (bdg, rng, A)` computes a Noether normalization change of variables for `A`.

     Equivalents: Magma V2.30 `NoetherNormalisation`. *)
  val NoetherNormalisation :
      MathBudget.t * Random.gen * 'a alg_aff
      -> ({freeVars : int list, transform : 'a MPoly.mpoly vector} * Random.gen,
          'a MPoly.mpoly list) MathError.decision

  (* `Hom (src, dst, images)` constructs an affine algebra homomorphism `src -> dst`.

     Equivalents: Magma V2.30 `hom<src -> dst | images>`. *)
  val Hom : 'a alg_aff * 'a alg_aff * 'a alg_aff_elt vector -> ('a alg_aff_elt, 'a alg_aff_elt) MathMap.hom
end
