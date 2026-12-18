(* Built-in catalog of standard logic and universal algebra signatures (with
   rich mixfix syntax and Unicode aliases), canonical axiom suites, and classic
   finite benchmark algebras.

   Area: Logic and solvers *)
signature THEORIES =
sig
  (* Propositional logic minimal signature (`not`, `and`, `or`) with `Sat.prop_encoding`. *)
  val propMinimal : {
    sign : Signature.t,
    encoding : Sat.prop_encoding
  }

  (* Propositional logic full signature (`top`, `bot`, `not`, `and`, `or`, `xor`, `implies`, `iff`, `if _ then _ else _`). *)
  val propFull : {
    sign : Signature.t,
    encoding : Sat.prop_encoding
  }

  (* First-order logic without built-in equality symbol (quantified `HoTerm.ho_sig` + `Fol` encoding). *)
  val folNoEq : {
    hoSig : HoTerm.ho_sig,
    encoding : Fol.ho_fol_encoding
  }

  (* First-order logic with built-in equality symbol (`=`) and quantifiers. *)
  val folEq : {
    hoSig : HoTerm.ho_sig,
    encoding : Fol.ho_fol_encoding
  }

  (* Mono-modal logic signature (`[] _`, `<> _`, Boolean connectives) for `K/T/D/B/K4/S4/S5`. *)
  val modalMono : {
    sign : Signature.t,
    encoding : Modal.modal_encoding
  }

  (* `modalMulti agents` builds a multi-modal mixfix signature (`[a] _`, `<a> _`) for `agents`. *)
  val modalMulti : string list -> {
    sign : Signature.t,
    encoding : Modal.modal_encoding
  }

  (* Higher-Order Logic (Church simple type theory with `o`, `i`, `=`, connectives, quantifiers). *)
  val hol : {
    hoSig : HoTerm.ho_sig,
    propSort : Signature.sort_id,
    indSort : Signature.sort_id
  }

  (* Untyped lambda calculus signature (`lam`, curried application, single universal sort `u`). *)
  val untypedLambda : {
    hoSig : HoTerm.ho_sig,
    univSort : Signature.sort_id
  }

  (* Simply-typed lambda calculus base signature with base sorts `a`, `b`, `c`. *)
  val simplyTypedLambda : {
    hoSig : HoTerm.ho_sig,
    sortA : Signature.sort_id,
    sortB : Signature.sort_id,
    sortC : Signature.sort_id
  }

  (* SKI combinatory logic first-order signature and reduction equations (`S`, `K`, `I`, `app`). *)
  val skiCombinators : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Semigroup signature (`*`, associative) and associativity axiom. *)
  val semigroup : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Monoid signature (`*`, `1`) and monoid equational axioms. *)
  val monoid : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Group signature (`*`, `inv`, `1`) and classic left-identity/left-inverse equational axioms.

     Example: `length (#axioms group) = 3` *)
  val group : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Abelian group signature (`+` marked AC1 with `0`, unary `-`) and axioms. *)
  val abelianGroup : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Unital ring signature (`+`, `-`, `*`, `0`, `1`) and ring equational axioms. *)
  val ring : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Commutative unital ring signature (`+` and `*` AC1) and axioms. *)
  val commutativeRing : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Boolean ring signature (`+` XOR, `*` AND, `0`, `1`) and Boolean-ring equational axioms. *)
  val booleanRing : {
    sign : Signature.t,
    xorSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id,
    axioms : (string * Term.equation) list
  }

  (* Bounded lattice signature (`/\`, `\/`, `0`, `1`) and lattice equational axioms. *)
  val lattice : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Heyting algebra signature (intuitionistic logic algebra) and axioms. *)
  val heytingAlgebra : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Boolean algebra signature (`/\`, `\/`, `~`, `0`, `1`) and Huntington/Robbins axioms. *)
  val booleanAlgebra : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Field signature and FOL-with-equality axioms (`x <> 0 -> x * inv(x) = 1`, non-equational variety). *)
  val field : {
    sign : Signature.t,
    folAxioms : (string * Fol.formula) list
  }

  (* Finite benchmark algebra: Klein four-group `V4` over `group`. *)
  val kleinFourGroup : UniversalAlgebra.finite_algebra

  (* Finite benchmark algebra: non-Abelian symmetric group `S3` (order 6) over `group`. *)
  val symmetricGroupS3 : UniversalAlgebra.finite_algebra

  (* Finite benchmark algebra: 2-element Boolean algebra `B2` over `booleanAlgebra`. *)
  val boolAlg2 : UniversalAlgebra.finite_algebra

  (* Finite benchmark algebra: 3-element Heyting chain `H3` (refutes Peirce's law / LEM). *)
  val heytingChain3 : UniversalAlgebra.finite_algebra

  (* `zModN n` builds the finite commutative ring `Z / nZ` for `n >= 2` over `ring`.

     Raises: `Signature.LogicError` if `n < 2`. *)
  val zModN : int -> UniversalAlgebra.finite_algebra
end
