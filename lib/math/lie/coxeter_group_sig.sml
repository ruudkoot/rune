(* Coxeter groups (`H108`) with interoperable finitely presented (`FpCoxeter`),
   root-permutation (`PermCoxeter`), and Tits matrix reflection (`MatCoxeter`)
   realizations.

   Implements Tits reduced-word normal form and exchange-condition reduction,
   Coxeter length `l(w)`, left/right descent sets, strong Bruhat order,
   parabolic subgroups and minimal coset representatives, longest element `w_0`,
   Kazhdan-Lusztig `R`- and `P`-polynomials, Poincare polynomials, and links to
   `BRAID_GROUP`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H108` (`Coxeter Groups`), `CoxeterGroup`,
   `Length`, `LongestElement`, `ReducedWord`, `LeftDescentSet`,
   `RightDescentSet`, `BruhatLessOrEqual`, `BruhatDescendants`,
   `ReflectionSubgroup`, `Transversal`, `PoincarePolynomial`, `RPolynomial`,
   `KazhdanLusztigPolynomial`, `BraidGroup`; GAP `CHEVIE`. *)
signature COXETER_GROUP =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Coxeter/Cartan system handle (`CARTAN.t`, refined via `where type`). *)
  type cartan_t

  (* Root system handle (`ROOT_SYS.t`, refined via `where type`). *)
  type root_sys

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_datum

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* Matrix group handle (`MAT_GROUP.t`, refined via `where type`). *)
  type 'k mat_grp

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type fp_grp

  (* Artin braid group handle (`BRAID_GROUP.t`, refined via `where type`). *)
  type braid_grp

  (* Braid element handle (`BRAID_GROUP.braid`, refined via `where type`). *)
  type braid_elt

  (* Coxeter generator word using 1-based simple generator indices `1..rank`. *)
  type coxeter_word = int vector

  (* Interoperable immutable realization mode for a Coxeter group. *)
  datatype realization =
      FpCoxeter    (* Finitely presented Tits reduced-word realization (supports finite and infinite groups). *)
    | PermCoxeter  (* Faithful permutation realization on the root set `{1, ..., 2*N}` (finite groups only). *)
    | MatCoxeter   (* Tits reflection representation in `GL_r` over `Q` or cyclotomic fields. *)

  (* Immutable Coxeter group parent `(W, S)`. *)
  type t

  (* Canonical Coxeter group element stored in Tits shortlex-minimal reduced word form. *)
  eqtype elt

  (* Standard parabolic subgroup `W_J = <s_j : j in gens>` of `group`. *)
  type parabolic_sub = {
    group : t,
    gens : int list,
    rank : int
  }

  (* ---- Construction and realization conversions ---- *)

  (* `fromCartan bdg (c, mode)` constructs the Coxeter group of system `c` in realization `mode`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `mode = PermCoxeter` on an infinite system.

     Equivalents: Magma V2.30 `CoxeterGroup`. *)
  val fromCartan : budget -> cartan_t * realization -> t

  (* `fromName bdg (text, mode)` parses Cartan name `text` and constructs its Coxeter group in realization `mode`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromName : budget -> string * realization -> t

  (* `fromCoxeterMatrix bdg (mat, mode)` builds the Coxeter group defined by Coxeter matrix `mat` (`0` = infinity).

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromCoxeterMatrix : budget -> IntMat.t * realization -> t

  (* `fromRootSystem bdg (rs, mode)` constructs the Weyl/Coxeter group of finite root system `rs`. *)
  val fromRootSystem : budget -> root_sys * realization -> t

  (* `fromRootDatum bdg (rd, mode)` constructs the Weyl group of root datum `rd`. *)
  val fromRootDatum : budget -> root_datum * realization -> t

  (* `realizationKind w` returns the active realization (`FpCoxeter`, `PermCoxeter`, or `MatCoxeter`). *)
  val realizationKind : t -> realization

  (* `asFpCoxeter w` views `w` in its `FpCoxeter` realization. *)
  val asFpCoxeter : t -> t

  (* `asPermCoxeter w` views finite `w` in its `PermCoxeter` realization on roots.

     Raises: `MathError.Error` with `Domain` if `w` is infinite. *)
  val asPermCoxeter : t -> t

  (* `asMatCoxeter w` views `w` in its `MatCoxeter` Tits reflection realization. *)
  val asMatCoxeter : t -> t

  (* `toPermGroupOpt w` exports finite `w` as a `PERM_GROUP.t` acting on roots, or `NONE` if infinite. *)
  val toPermGroupOpt : t -> perm_grp option

  (* `toMatGroupOpt w` exports rational-reflection `w` as a `Rational.t MAT_GROUP.t`, or `NONE` if non-rational. *)
  val toMatGroupOpt : t -> Rational.t mat_grp option

  (* `toFpGroup w` exports the Coxeter presentation `(s_i s_j)^{m_{ij}} = 1` as an `FP_GROUP.t`. *)
  val toFpGroup : t -> fp_grp

  (* `toBraidGroupOpt w` returns the Artin braid group `B_{n+1}` (`BRAID_GROUP.t`) for type `A_n`, else `NONE`.

     Equivalents: Magma V2.30 `BraidGroup`. *)
  val toBraidGroupOpt : t -> braid_grp option

  (* `liftToBraidOpt (w, x)` maps reduced word of `x` to its canonical Matsumoto positive braid lift in `B_{n+1}` for type `A_n`. *)
  val liftToBraidOpt : t * elt -> braid_elt option

  (* ---- Elements, Tits reduced words, length, and descents ---- *)

  (* `rank w` returns the number of simple reflections `|S|`. *)
  val rank : t -> int

  (* `cartan w` returns the underlying `CARTAN.t` system. *)
  val cartan : t -> cartan_t

  (* `coxeterMatrix w` returns the Coxeter matrix `M` of `w`. *)
  val coxeterMatrix : t -> IntMat.t

  (* `isFinite w` returns `true` iff `w` is a finite Coxeter group. *)
  val isFinite : t -> bool

  (* `isCrystallographic w` returns `true` iff `w` is a Weyl group. *)
  val isCrystallographic : t -> bool

  (* `orderOpt w` returns `SOME |W|` when finite, else `NONE`. *)
  val orderOpt : t -> IntInf.int option

  (* `identity w` returns the identity element `1` of `w`. *)
  val identity : t -> elt

  (* `generator (w, i)` returns the `i`-th simple reflection `s_i` (`1 <= i <= rank w`).

     Raises: `MathError.Error` with `Domain` if `i < 1` or `i > rank w`. *)
  val generator : t * int -> elt

  (* `generators w` returns `[s_1, ..., s_r]`. *)
  val generators : t -> elt list

  (* `fromWord (w, word)` reduces 1-based simple generator word `word` to canonical Tits shortlex normal form.

     Raises: `MathError.Error` with `Domain` if any entry lies outside `1..rank w`. *)
  val fromWord : t * coxeter_word -> elt

  (* `reducedWord (w, x)` returns the canonical shortlex-minimal reduced word of `x`.

     Equivalents: Magma V2.30 `ReducedWord`. *)
  val reducedWord : t * elt -> coxeter_word

  (* `toPermOpt (w, x)` returns the root permutation of `x` when `w` is finite, else `NONE`. *)
  val toPermOpt : t * elt -> Perm.t option

  (* `fromPermOpt (w, p)` converts root permutation `p` back to an element of finite `w`, or `NONE` if not in `w`. *)
  val fromPermOpt : t * Perm.t -> elt option

  (* `toMatrixOpt (w, x)` evaluates the rational Tits reflection matrix of `x` when defined over `Q`. *)
  val toMatrixOpt : t * elt -> RatMat.t option

  (* `mul (w, x, y)` multiplies `x * y` via Tits exchange reduction. *)
  val mul : t * elt * elt -> elt

  (* `inv (w, x)` computes `x^-1` (reversing the reduced word). *)
  val inv : t * elt -> elt

  (* `pow (w, x, k)` computes `x^k`. *)
  val pow : t * elt * IntInf.int -> elt

  (* `conjugate (w, x, y)` computes `y^-1 * x * y`. *)
  val conjugate : t * elt * elt -> elt

  (* `length (w, x)` returns the Coxeter length `l(x)` (length of any reduced expression).

     Equivalents: Magma V2.30 `Length`. *)
  val length : t * elt -> int

  (* `longestElementOpt w` returns `SOME w_0` for finite `w`, or `NONE` if infinite.

     Equivalents: Magma V2.30 `LongestElement`. *)
  val longestElementOpt : t -> elt option

  (* `leftDescents (w, x)` returns sorted `i in 1..rank w` with `l(s_i * x) < l(x)`.

     Equivalents: Magma V2.30 `LeftDescentSet`. *)
  val leftDescents : t * elt -> int list

  (* `rightDescents (w, x)` returns sorted `i in 1..rank w` with `l(x * s_i) < l(x)`.

     Equivalents: Magma V2.30 `RightDescentSet`. *)
  val rightDescents : t * elt -> int list

  (* `isLeftDescent (w, x, i)` returns `true` iff `l(s_i * x) < l(x)`. *)
  val isLeftDescent : t * elt * int -> bool

  (* `isRightDescent (w, x, i)` returns `true` iff `l(x * s_i) < l(x)`. *)
  val isRightDescent : t * elt * int -> bool

  (* `elements bdg w` enumerates all elements of finite `w` within `#maxWeylOrder bdg`. *)
  val elements : budget -> t -> (elt list, elt list) MathError.decision

  (* `groupCtx w` exposes `w` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : t -> elt RingCtx.group_ctx

  (* ---- Bruhat order, parabolic subgroups, and coset transversals ---- *)

  (* `bruhatLessOrEqual (w, x, y)` decides strong Bruhat order `x <= y` via the subword property.

     Equivalents: Magma V2.30 `BruhatLessOrEqual`. *)
  val bruhatLessOrEqual : t * elt * elt -> bool

  (* `bruhatCovers (w, x)` returns all immediate lower Bruhat covers `z < x` with `l(z) = l(x) - 1`. *)
  val bruhatCovers : t * elt -> elt list

  (* `bruhatDescendants bdg (w, x)` enumerates `{z in W : z <= x}` in strong Bruhat order within `#maxWeylOrder bdg`.

     Equivalents: Magma V2.30 `BruhatDescendants`. *)
  val bruhatDescendants : budget -> t * elt -> (elt list, elt list) MathError.decision

  (* `bruhatInterval bdg (w, x, y)` enumerates the closed Bruhat interval `[x, y] = {z : x <= z <= y}` within `#maxWeylOrder bdg`. *)
  val bruhatInterval : budget -> t * elt * elt -> (elt list, elt list) MathError.decision

  (* `parabolicSubgroup (w, gens)` forms the standard parabolic subgroup `W_J` for 1-based subset `gens`.

     Raises: `MathError.Error` with `Domain` if any index lies outside `1..rank w`.

     Equivalents: Magma V2.30 `ReflectionSubgroup`. *)
  val parabolicSubgroup : t * int list -> parabolic_sub

  (* `parabolicCosetDecomp (w, gens, x)` factors `x = u * v` with `u in W_J`, `v` minimal in `W_J * x`, and `l(x) = l(u) + l(v)`. *)
  val parabolicCosetDecomp : t * int list * elt -> {parabolic : elt, minimalRep : elt}

  (* `minimalCosetReps bdg (w, gens)` enumerates minimal-length right coset representatives `W^J` within `#maxWeylOrder bdg`.

     Equivalents: Magma V2.30 `Transversal`. *)
  val minimalCosetReps : budget -> t * int list -> (elt list, elt list) MathError.decision

  (* `doubleCosetReps bdg (w, gensI, gensJ)` enumerates minimal double coset representatives `W_I \ W / W_J`. *)
  val doubleCosetReps : budget -> t * int list * int list -> (elt list, elt list) MathError.decision

  (* ---- Poincare, R-, and Kazhdan-Lusztig polynomials ---- *)

  (* `poincarePolynomial w` returns the Poincare length-generating polynomial `sum_{x in W} q^{l(x)}` for finite `w`.

     Equivalents: Magma V2.30 `PoincarePolynomial`. *)
  val poincarePolynomial : t -> IntPoly.t option

  (* `rPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig `R`-polynomial `R_{x,y}(q)` in `Z[q]`.

     Equivalents: Magma V2.30 `RPolynomial`. *)
  val rPolynomial : budget -> t * elt * elt -> (IntPoly.t, int) MathError.decision

  (* `kazhdanLusztigPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig polynomial `P_{x,y}(q)` in `Z[q]`.

     Returns `Decided 0` when `not (x <= y)` and stops cleanly with `Undetermined` if `#maxKlLength bdg` is exceeded.

     Equivalents: Magma V2.30 `KazhdanLusztigPolynomial`. *)
  val kazhdanLusztigPolynomial : budget -> t * elt * elt -> (IntPoly.t, int) MathError.decision

  (* `klMu bdg (w, x, y)` returns the leading coefficient `mu(x, y)` of `P_{x,y}(q)` at degree `(l(y) - l(x) - 1) div 2`. *)
  val klMu : budget -> t * elt * elt -> (IntInf.int, int) MathError.decision

  (* `braidRelation (w, i, j)` returns the alternating braid words `(s_i s_j ..., s_j s_i ...)` of length `m_{ij}` when finite.

     Raises: `MathError.Error` with `Domain` if `i`, `j` are invalid, equal, or `m_{ij}` is infinite. *)
  val braidRelation : t * int * int -> coxeter_word * coxeter_word
end
