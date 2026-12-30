(* Typed Magma V2.30 Coxeter group compatibility facade (`H108`: `MagmaGrpCox`),
   wrapping `COXETER_GROUP` across `FpCoxeter`, `PermCoxeter`, and `MatCoxeter`
   realizations, Bruhat order, Kazhdan-Lusztig polynomials, and braids.

   Area: Mathematics

   Equivalents: Magma V2.30 `H108` (`Coxeter Groups`), `CoxeterGroup`, `Rank`,
   `Order`, `IsFinite`, `Identity`, `Generators`, `Length`, `LongestElement`,
   `ReducedWord`, `LeftDescentSet`, `RightDescentSet`, `BruhatLessOrEqual`,
   `BruhatDescendants`, `ReflectionSubgroup`, `Transversal`,
   `PoincarePolynomial`, `RPolynomial`, `KazhdanLusztigPolynomial`,
   `BraidGroup`. *)
signature MAGMA_GRP_COX =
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

  (* Coxeter group handle (`COXETER_GROUP.t`, refined via `where type`). *)
  type grp

  (* Canonical Coxeter group element (`COXETER_GROUP.elt`, refined via `where type`). *)
  eqtype elt

  (* Artin braid group handle (`BRAID_GROUP.t`, refined via `where type`). *)
  type braid_grp

  (* Parabolic subgroup descriptor matching `COXETER_GROUP.parabolic_sub`. *)
  type parabolic_sub = {
    group : grp,
    gens : int list,
    rank : int
  }

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction and realizations ---- *)

  (* `CoxeterGroup bdg name` constructs the Coxeter group for `name` in default permutation/FP realization.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `CoxeterGroup`. *)
  val CoxeterGroup : budget -> string -> grp

  (* `CoxeterGroupFp bdg name` constructs the Coxeter group for `name` in `FpCoxeter` realization. *)
  val CoxeterGroupFp : budget -> string -> grp

  (* `CoxeterGroupPerm bdg name` constructs finite Coxeter group `name` in `PermCoxeter` root-permutation realization. *)
  val CoxeterGroupPerm : budget -> string -> grp

  (* `CoxeterGroupMat bdg name` constructs the Coxeter group for `name` in `MatCoxeter` Tits reflection realization. *)
  val CoxeterGroupMat : budget -> string -> grp

  (* `CoxeterGroupFromMatrix bdg mat` builds the Coxeter group from Coxeter matrix `mat`. *)
  val CoxeterGroupFromMatrix : budget -> IntMat.t -> grp

  (* `Rank w` returns the number of simple reflections of `w`. *)
  val Rank : grp -> int

  (* `IsFinite w` tests whether `w` is finite. *)
  val IsFinite : grp -> bool

  (* `Order w` returns `|w|` for finite `w`.

     Raises: `MathError.Error` with `Domain` if `w` is infinite. *)
  val Order : grp -> IntInf.int

  (* `Identity w` returns the identity element `1` of `w`. *)
  val Identity : grp -> elt

  (* `Generators w` returns `[s_1, ..., s_r]`. *)
  val Generators : grp -> elt list

  (* `FromWord (w, word)` constructs the canonical element for 1-based Coxeter word `word`. *)
  val FromWord : grp * int vector -> elt

  (* `ReducedWord (w, x)` returns the canonical shortlex-minimal 1-based reduced word of `x`. *)
  val ReducedWord : grp * elt -> int vector

  (* `Mul (w, x, y)` multiplies `x * y` in `w`. *)
  val Mul : grp * elt * elt -> elt

  (* `Inv (w, x)` computes `x^-1` in `w`. *)
  val Inv : grp * elt -> elt

  (* `Length (w, x)` returns the Coxeter length `l(x)`. *)
  val Length : grp * elt -> int

  (* `LongestElement w` returns the longest element `w_0` of finite `w`.

     Raises: `MathError.Error` with `Domain` if `w` is infinite. *)
  val LongestElement : grp -> elt

  (* `LeftDescentSet (w, x)` returns sorted 1-based left descents of `x`. *)
  val LeftDescentSet : grp * elt -> int list

  (* `RightDescentSet (w, x)` returns sorted 1-based right descents of `x`. *)
  val RightDescentSet : grp * elt -> int list

  (* ---- Bruhat order, parabolics, Kazhdan-Lusztig polynomials, and braids ---- *)

  (* `BruhatLessOrEqual (w, x, y)` decides strong Bruhat order `x <= y`. *)
  val BruhatLessOrEqual : grp * elt * elt -> bool

  (* `BruhatDescendants bdg (w, x)` enumerates `{z : z <= x}` in strong Bruhat order. *)
  val BruhatDescendants : budget -> grp * elt -> (elt list, elt list) MathError.decision

  (* `ReflectionSubgroup (w, gens)` constructs standard parabolic subgroup `W_J`. *)
  val ReflectionSubgroup : grp * int list -> parabolic_sub

  (* `Transversal bdg (w, gens)` enumerates minimal right coset representatives `W^J`. *)
  val Transversal : budget -> grp * int list -> (elt list, elt list) MathError.decision

  (* `PoincarePolynomial w` returns the Poincare polynomial of finite `w`.

     Raises: `MathError.Error` with `Domain` if `w` is infinite. *)
  val PoincarePolynomial : grp -> IntPoly.t

  (* `RPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig `R`-polynomial `R_{x,y}(q)`. *)
  val RPolynomial : budget -> grp * elt * elt -> (IntPoly.t, int) MathError.decision

  (* `KazhdanLusztigPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig polynomial `P_{x,y}(q)`. *)
  val KazhdanLusztigPolynomial : budget -> grp * elt * elt -> (IntPoly.t, int) MathError.decision

  (* `BraidGroup w` returns `SOME B_{n+1}` for type `A_n`, or `NONE` otherwise. *)
  val BraidGroup : grp -> braid_grp option
end
