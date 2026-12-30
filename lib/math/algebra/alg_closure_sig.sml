(* Constructive algebraic closure `Kbar` of an exact field `K` using immutable
   D5 / Steel lazy triangular splitting systems with zero hidden mutable state.

   All operations that may discover zero-divisors or adjoin new algebraic roots
   thread the updated immutable closure state `'k closure` explicitly.

   Area: Mathematics

   Equivalents: Magma `AlgebraicClosure`, `Roots`, `Simplify`, `Prune`,
   `MinimalPolynomial`, `Conjugates`; SageMath `QQbar`. *)
signature ALG_CLOSURE =
sig
  (* ---- Types ---- *)

  (* Immutable algebraic closure state over base field elements `'k`. *)
  type 'k closure

  (* Element of an algebraic closure represented modulo the active triangular ideal. *)
  type 'k elt

  (* Outcome of an operation that may split a reducible modulus into factor branches. *)
  datatype ('k, 'a) split_result =
      Resolved of 'k closure * 'a               (* Unique canonical result in updated closure. *)
    | Split of ('k closure * 'a) list           (* Reducible modulus split into disjoint branches. *)

  (* ---- Construction and root adjunction ---- *)

  (* `init (bdg, baseCtx)` initializes an empty algebraic closure over exact field `baseCtx` guarded by `bdg`.

     Equivalents: Magma `AlgebraicClosure(K)`. *)
  val init : MathBudget.t * 'k RingCtx.field_ctx -> 'k closure

  (* `baseField ac` returns the underlying base `RingCtx.field_ctx`. *)
  val baseField : 'k closure -> 'k RingCtx.field_ctx

  (* `numVars ac` returns the number of adjoined algebraic generators in `ac`. *)
  val numVars : 'k closure -> int

  (* `fromBase (ac, c)` embeds base field element `c` into `ac`. *)
  val fromBase : 'k closure * 'k -> 'k elt

  (* `zero ac` returns `0` in `ac`. *)
  val zero : 'k closure -> 'k elt

  (* `one ac` returns `1` in `ac`. *)
  val one : 'k closure -> 'k elt

  (* `adjoinRoot (ac, poly)` adjoins a formal root `alpha` of non-constant monic `poly` (ascending coefficients over `ac`).

     Raises: `MathError.Error` with `Domain` or `Budget` if `poly` is constant or exceeds budget. *)
  val adjoinRoot : 'k closure * 'k elt vector -> 'k closure * 'k elt

  (* `roots (ac, poly)` splits `poly` completely over `ac`, returning `(ac', [(root, multiplicity)])`.

     Equivalents: Magma `Roots` over `FldAC`. *)
  val roots : 'k closure * 'k elt vector -> 'k closure * ('k elt * int) list

  (* ---- Arithmetic, simplification, and exact predicates ---- *)

  (* `add (ac, a, b)` computes `a + b` modulo the triangular basis of `ac`. *)
  val add : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `sub (ac, a, b)` computes `a - b` modulo the triangular basis of `ac`. *)
  val sub : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `neg (ac, a)` computes `-a` in `ac`. *)
  val neg : 'k closure * 'k elt -> 'k elt

  (* `mul (ac, a, b)` computes `a * b` modulo the triangular basis of `ac`. *)
  val mul : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `isZero (ac, a)` decides exact zero-equivalence of `a` (triggering lazy D5 simplification when needed). *)
  val isZero : 'k closure * 'k elt -> 'k closure * bool

  (* `equal (ac, a, b)` decides exact equality `a = b` in `ac`. *)
  val equal : 'k closure * 'k elt * 'k elt -> 'k closure * bool

  (* `inv (ac, a)` computes `a^-1` in `ac` (simplifying/splitting if `a` shares a factor with a defining modulus).

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val inv : 'k closure * 'k elt -> ('k, 'k elt) split_result

  (* `simplify ac` reduces the active triangular ideal to an irreducible absolute-field basis.

     Equivalents: Magma `Simplify`. *)
  val simplify : 'k closure -> 'k closure

  (* `prune ac` eliminates unused algebraic generators from `ac`.

     Equivalents: Magma `Prune`. *)
  val prune : 'k closure -> 'k closure

  (* `minPoly (ac, a)` computes the monic minimal polynomial of `a` over `baseField ac` (ascending coefficients).

     Equivalents: Magma `MinimalPolynomial`. *)
  val minPoly : 'k closure * 'k elt -> 'k closure * 'k vector

  (* `absDegree (ac, a)` returns the degree `[K(a) : K]`.

     Equivalents: Magma `AbsoluteDegree`. *)
  val absDegree : 'k closure * 'k elt -> 'k closure * int

  (* `conjugates (ac, a)` returns all Galois conjugates of `a` over `baseField ac` inside an updated closure.

     Equivalents: Magma `Conjugates`. *)
  val conjugates : 'k closure * 'k elt -> 'k closure * 'k elt list

  (* `toString (ac, a)` formats `a` in canonical ASCII notation. *)
  val toString : 'k closure * 'k elt -> string
end
