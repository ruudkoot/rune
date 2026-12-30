(* Smooth non-hyperelliptic genus-3 plane quartic curves `F(x, y, z) = 0` in `P^2`
   with full Dixmier-Ohno invariants, reconstruction, 28 bitangents, projective
   automorphism groups, and twists.

   Computes exact Macaulay discriminants, all 13 Dixmier-Ohno invariants of
   degrees `3` through `27` via Clebsch-Gordan differential pairings, weighted
   projective equivalence, Lercier-Ritzenthaler reconstruction, bitangent
   lines, `PGL_3` automorphisms as matrix and `PermGroup.t` representations,
   and twists.

   Area: Mathematics

   Equivalents: Magma V2.30 H136 `DixmierOhnoInvariants`,
   `DixmierOhnoInvariantsEqual`, `PlaneQuarticFromDixmierOhnoInvariants`,
   `Bitangents`, `AutomorphismGroup`, `Twists`, `Discriminant`, `IsNonsingular`. *)
signature PLANE_QUARTIC =
sig
  (* ---- Types ---- *)

  (* Ternary quartic `sum_{a+b+c=4} c_{a,b,c} * x^a * y^b * z^c` stored in canonical 15-monomial order.

     Order of monomials `(a, b, c)`: `(4,0,0), (3,1,0), (3,0,1), (2,2,0), (2,1,1),
     (2,0,2), (1,3,0), (1,2,1), (1,1,2), (1,0,3), (0,4,0), (0,3,1), (0,2,2),
     (0,1,3), (0,0,4)`. *)
  type 'a quartic = 'a vector

  (* Projective line `u*x + v*y + w*z = 0` in the dual plane `(P^2)^*`. *)
  type 'a line = 'a * 'a * 'a

  (* Full 13-tuple of Dixmier-Ohno invariants of weights `3, 6, 9, 9, 12, 12, 15, 15, 18, 18, 21, 21, 27`. *)
  type 'a dixmier_ohno = {
    i3 : 'a,   (* Degree-3 invariant `I_3` (`GL_3` weight `4`). *)
    i6 : 'a,   (* Degree-6 Clebsch catalecticant invariant `I_6` (`GL_3` weight `8`). *)
    i9 : 'a,   (* Degree-9 primary invariant `I_9` (`GL_3` weight `12`). *)
    j9 : 'a,   (* Degree-9 secondary invariant `J_9` (`GL_3` weight `12`). *)
    i12 : 'a,  (* Degree-12 primary invariant `I_12` (`GL_3` weight `16`). *)
    j12 : 'a,  (* Degree-12 secondary invariant `J_12` (`GL_3` weight `16`). *)
    i15 : 'a,  (* Degree-15 primary invariant `I_15` (`GL_3` weight `20`). *)
    j15 : 'a,  (* Degree-15 secondary invariant `J_15` (`GL_3` weight `20`). *)
    i18 : 'a,  (* Degree-18 primary invariant `I_18` (`GL_3` weight `24`). *)
    j18 : 'a,  (* Degree-18 secondary invariant `J_18` (`GL_3` weight `24`). *)
    i21 : 'a,  (* Degree-21 secondary invariant `I_21` (`GL_3` weight `28`). *)
    j21 : 'a,  (* Degree-21 secondary invariant `J_21` (`GL_3` weight `28`). *)
    i27 : 'a   (* Degree-27 discriminant invariant `I_27` (`GL_3` weight `36`). *)
  }

  (* Projective automorphism group `Aut_K(C) <= PGL_3(K)` with matrix and permutation representations. *)
  type 'a auto_group = {
    order : int,                     (* Exact order `|Aut_K(C)|` (`<= 168`). *)
    matrices : 'a MatCtx.mat list,   (* Complete list of canonicalized `3x3` matrices in `PGL_3(K)`. *)
    generators : 'a MatCtx.mat list, (* Generating set of `3x3` matrices. *)
    permGroup : PermGroup.t          (* Faithful permutation representation as a verified `PermGroup.t`. *)
  }

  (* ---- Construction, evaluation, and coordinate action ---- *)

  (* `fromCoeffs cs` validates a length-15 coefficient vector in canonical monomial order.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length cs <> 15`. *)
  val fromCoeffs : 'a vector -> 'a quartic

  (* `fromTerms ctx terms` builds a ternary quartic from `((a, b, c), coeff)` pairs with `a + b + c = 4`.

     Raises: `MathError.Error` with `Domain` if any exponent tuple is negative or does not sum to `4`. *)
  val fromTerms : 'a RingCtx.field_ctx -> ((int * int * int) * 'a) list -> 'a quartic

  (* `toMPoly ctx q` converts ternary quartic `q` to a sparse 3-variable `MPoly.mpoly` in `x, y, z`. *)
  val toMPoly : 'a RingCtx.field_ctx -> 'a quartic -> 'a MPoly.mpoly

  (* `fromMPoly ctx p` extracts a ternary quartic from homogeneous degree-4 `MPoly.mpoly` `p`.

     Raises: `MathError.Error` with `Domain` if `p` is not homogeneous of degree `4` in `3` variables. *)
  val fromMPoly : 'a RingCtx.field_ctx -> 'a MPoly.mpoly -> 'a quartic

  (* `klein ctx` returns the Klein quartic `x^3*y + y^3*z + z^3*x` over `ctx`. *)
  val klein : 'a RingCtx.field_ctx -> 'a quartic

  (* `fermat ctx` returns the Fermat quartic `x^4 + y^4 + z^4` over `ctx`. *)
  val fermat : 'a RingCtx.field_ctx -> 'a quartic

  (* `eval ctx (q, (x, y, z))` evaluates `q(x, y, z)` over `ctx`. *)
  val eval : 'a RingCtx.field_ctx -> 'a quartic * ('a * 'a * 'a) -> 'a

  (* `transform ctx (q, g)` computes the pulled-back quartic `q^g(v) = q(g * v)` for `3x3` matrix `g`.

     Raises: `MathError.Error` with `DimensionMismatch` if `g` is not `3x3`. *)
  val transform : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat -> 'a quartic

  (* ---- Smoothness, discriminant, and Dixmier-Ohno invariants ---- *)

  (* `discriminant ctx q` computes the exact degree-27 Macaulay discriminant `Res(q_x, q_y, q_z) / 4^7` of `q`.

     Equivalents: Magma V2.30 H136 `Discriminant`. *)
  val discriminant : 'a RingCtx.field_ctx -> 'a quartic -> 'a

  (* `discriminantQ q` computes the exact rational discriminant of `q` via fraction-free `IntMat.det`. *)
  val discriminantQ : Rational.t quartic -> Rational.t

  (* `isNonsingular ctx q` returns `true` iff `q = 0` defines a smooth plane quartic curve.

     Equivalents: Magma V2.30 H136 `IsNonsingular`. *)
  val isNonsingular : 'a RingCtx.field_ctx -> 'a quartic -> bool

  (* `dixmierOhnoInvariants ctx q` computes all 13 Dixmier-Ohno invariants `(I3, ..., I27)` in characteristic not `2, 3, 5, 7`.

     Raises: `MathError.Error` with `Unsupported` if `char(K)` is `2` or `3`.

     Equivalents: Magma V2.30 H136 `DixmierOhnoInvariants`. *)
  val dixmierOhnoInvariants : 'a RingCtx.field_ctx -> 'a quartic -> 'a dixmier_ohno

  (* `dixmierOhnoInvariantsQ q` computes all 13 Dixmier-Ohno invariants over `Q` using fast `discriminantQ`. *)
  val dixmierOhnoInvariantsQ : Rational.t quartic -> Rational.t dixmier_ohno

  (* `dixmierOhnoToList inv` converts `inv` to its canonical 13-element list `[I3, I6, I9, J9, I12, J12, I15, J15, I18, J18, I21, J21, I27]`. *)
  val dixmierOhnoToList : 'a dixmier_ohno -> 'a list

  (* `isIsomorphicGeometric ctx (inv1, inv2)` tests weighted projective equality of Dixmier-Ohno invariant tuples in `P(3, 6, ..., 27)`.

     Equivalents: Magma V2.30 H136 `DixmierOhnoInvariantsEqual`. *)
  val isIsomorphicGeometric : 'a RingCtx.field_ctx -> 'a dixmier_ohno * 'a dixmier_ohno -> bool

  (* `reconstructFromDixmierOhnoQ inv` reconstructs a smooth plane quartic over `Q` realizing weighted invariants `inv`, or `NONE` if not realized over `Q`.

     Equivalents: Magma V2.30 H136 `PlaneQuarticFromDixmierOhnoInvariants`. *)
  val reconstructFromDixmierOhnoQ : Rational.t dixmier_ohno -> Rational.t quartic option

  (* `reconstructFromDixmierOhnoFf (ff, inv)` reconstructs a smooth plane quartic over `F_q` realizing weighted invariants `inv`, or `NONE`.

     Equivalents: Magma V2.30 H136 `PlaneQuarticFromDixmierOhnoInvariants`. *)
  val reconstructFromDixmierOhnoFf : FiniteField.field * FiniteField.elt dixmier_ohno -> FiniteField.elt quartic option

  (* ---- Bitangents, automorphisms, and twists ---- *)

  (* `isBitangent ctx (q, ln)` returns `true` iff line `ln` is a bitangent (or hyperflex tangent) of `q`. *)
  val isBitangent : 'a RingCtx.field_ctx -> 'a quartic * 'a line -> bool

  (* `bitangentsFf (ff, q)` computes all `F_q`-rational bitangent lines of smooth quartic `q` (`28` when split in odd char, up to `7` in char `2`).

     Raises: `MathError.Error` with `Singular` if `q` is singular.

     Equivalents: Magma V2.30 H136 `Bitangents`. *)
  val bitangentsFf : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt line list

  (* `bitangentsQ q` computes all `Q`-rational bitangent lines of smooth quartic `q`.

     Raises: `MathError.Error` with `Singular` if `q` is singular.

     Equivalents: Magma V2.30 H136 `Bitangents`. *)
  val bitangentsQ : Rational.t quartic -> Rational.t line list

  (* `automorphismGroupFf (ff, q)` computes `Aut_{F_q}(C) <= PGL_3(F_q)` as matrices and a verified `PermGroup.t`.

     Raises: `MathError.Error` with `Singular` if `q` is singular.

     Equivalents: Magma V2.30 H136 `AutomorphismGroup`. *)
  val automorphismGroupFf : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt auto_group

  (* `automorphismGroupQ q` computes `Aut_Q(C) <= PGL_3(Q)` as matrices and a verified `PermGroup.t`.

     Raises: `MathError.Error` with `Singular` if `q` is singular.

     Equivalents: Magma V2.30 H136 `AutomorphismGroup`. *)
  val automorphismGroupQ : Rational.t quartic -> Rational.t auto_group

  (* `quadraticTwist ctx (q, invol, d)` returns the quadratic twist of `q` by scalar `d` along order-2 automorphism `invol`.

     Raises: `MathError.Error` with `Domain` if `invol` is not an order-2 symmetry of `q` or `d = 0`. *)
  val quadraticTwist : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat * 'a -> 'a quartic

  (* `twistsFf (ff, q)` enumerates `F_q`-twists of smooth quartic `q` constructed from conjugacy classes of `Aut_{F_q}(C)`.

     Raises: `MathError.Error` with `Singular` if `q` is singular.

     Equivalents: Magma V2.30 H136 `Twists`. *)
  val twistsFf : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt quartic list
end
