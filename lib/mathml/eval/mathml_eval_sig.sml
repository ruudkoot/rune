(* Symbolic and certified multi-domain Content MathML evaluator bridging
   `lib/rational` (`Rational`), `lib/math/float` (`Complex`), `lib/math/realinf`
   (`RealBall` arbitrary-precision ball arithmetic), and boolean logic, plus
   symbolic differentiation and algebraic simplification.

   Area: XML and Web

   See also: `MATHML_CONTENT`, `MATHML_TYPES`, `RATIONAL`, `REAL_BALL` *)
signature MATHML_EVAL =
sig
  (* Evaluation result spanning exact integers/rationals, IEEE reals/complex, certified `RealBall`, vectors, matrices, sets, and booleans. *)
  datatype value =
      VBool of bool
    | VInt of IntInf.int
    | VRat of Rational.t
    | VReal of real
    | VComplex of Complex.t
    | VBall of RealBall.t
    | VVector of value list
    | VMatrix of value list list
    | VSet of value list

  (* Evaluation configuration: variable environment, ball precision in bits (`0` = exact/IEEE mode, `> 0` = certified `RealBall` mode), and step cap. *)
  type eval_config = {
    env : (string * value) list,
    precisionBits : int,
    limits : MathmlLimits.limits
  }

  (* Default evaluation configuration (empty environment, exact/IEEE mode, `MathmlLimits.defaults`). *)
  val defaultConfig : eval_config

  (* `eval cfg node` evaluates a Strict or Pragmatic Content MathML expression under `cfg`.

     Raises: `MathmlError.Error` (`EvalError` or `LimitExceeded`) on unbound variables, domain errors, or step-budget breach. *)
  val eval : eval_config -> MathmlTypes.node -> value

  (* `evalBall {env, precisionBits, limits} node` evaluates `node` directly into a certified `RealBall.t` enclosure at `precisionBits` bits of precision. *)
  val evalBall : {env : (string * RealBall.t) list, precisionBits : int, limits : MathmlLimits.limits} -> MathmlTypes.node -> RealBall.t

  (* `toReal v` projects numeric `v` (`VInt`, `VRat`, `VReal`, `VBall`) to an IEEE `real` approximation. *)
  val toReal : value -> real option

  (* `diff {var} node` computes the symbolic derivative `d/d(var)` of Content MathML expression `node`. *)
  val diff : {var : string} -> MathmlTypes.node -> MathmlTypes.node

  (* `simplify node` applies algebraic identities and constant folding to Content MathML expression `node`. *)
  val simplify : MathmlTypes.node -> MathmlTypes.node
end
