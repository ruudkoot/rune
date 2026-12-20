(* ISO/IEC 13211-1 Clause 9, TC2, and opt-in rational arithmetic evaluator
   over `PlTerm.term` values (docs/plans/language/prolog.md, M11 and M17).

   Evaluates arbitrary-precision integer (`IntInf.int`), IEEE-754 binary64
   floating-point (`real`), and optional exact rational (`Rational.t`)
   expressions, throwing exact ISO 7.12 `error(ErrorTerm, ImpDef)` terms via
   `IsoError`. Numeric comparisons compare integers, rationals, and finite
   floats without precision loss via `Rational.fromRealExact`.

   Area: Compiler and languages *)
signature PL_ARITH =
sig
  (* ---- Types and exceptions ---- *)

  (* Evaluated numeric result of an arithmetic expression. *)
  datatype arith_val =
      AInt of IntInf.int   (* arbitrary-precision integer *)
    | AFloat of real       (* finite IEEE-754 binary64 floating-point number *)
    | ARat of Rational.t   (* exact canonical rational (under `rationals` mode) *)

  (* Arithmetic evaluator configuration controlling strict ISO versus rational mode. *)
  type config = {
    rationals : bool,        (* enable `Rat` literals and `rdiv`/`numerator`/`denominator`/`rational`/`rationalize` *)
    preferRationals : bool   (* keep exact rationals for `/` and negative integer exponents *)
  }

  (* Raised on any ISO arithmetic or numeric error, carrying the ISO
     `error(ErrorTerm, ImpDef)` term. *)
  exception IsoError of PlTerm.term

  (* ---- Configurations ---- *)

  (* Strict ISO/IEC 13211-1 (TC1/TC2/TC3) configuration with rational extensions disabled. *)
  val strictIsoConfig : config

  (* SWI-Prolog rational arithmetic configuration with exact rational division enabled. *)
  val rationalConfig : config

  (* ---- Evaluation and conversion ---- *)

  (* `toTerm v` converts an evaluated arithmetic value `v` back to a `PlTerm.term`.

     Integral `ARat` values normalize to `PlTerm.Int`; non-integral rationals
     become `PlTerm.Rat`. *)
  val toTerm : arith_val -> PlTerm.term

  (* `eval (st, cfg, term)` evaluates `term` as an ISO arithmetic expression under `cfg`.

     Raises: `IsoError` on instantiation, type, domain, or evaluation errors. *)
  val eval : PlTerm.state * config * PlTerm.term -> arith_val

  (* `evalToTerm (st, cfg, term)` evaluates `term` and converts the result to a `PlTerm.term`.

     Raises: `IsoError` on instantiation, type, domain, or evaluation errors. *)
  val evalToTerm : PlTerm.state * config * PlTerm.term -> PlTerm.term

  (* ---- Exact numeric comparison ---- *)

  (* `compareVals (a, b)` compares two evaluated numeric values exactly in mathematical order.

     Compares large `IntInf.int` and `Rational.t` values against finite `real`
     values without rounding loss via `Rational.fromRealExact`. *)
  val compareVals : arith_val * arith_val -> order

  (* `compare (st, cfg, t1, t2)` evaluates `t1` and `t2` and returns their exact numeric order.

     Raises: `IsoError` if either expression fails to evaluate. *)
  val compare : PlTerm.state * config * PlTerm.term * PlTerm.term -> order

  (* `eq (st, cfg, t1, t2)` is `true` iff `t1 =:= t2` numerically under `cfg`.

     Raises: `IsoError` if either expression fails to evaluate. *)
  val eq : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool

  (* `neq (st, cfg, t1, t2)` is `true` iff `t1 =\= t2` numerically under `cfg`.

     Raises: `IsoError` if either expression fails to evaluate. *)
  val neq : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool

  (* `lt (st, cfg, t1, t2)` is `true` iff `t1 < t2` numerically under `cfg`.

     Raises: `IsoError` if either expression fails to evaluate. *)
  val lt : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool

  (* `le (st, cfg, t1, t2)` is `true` iff `t1 =< t2` numerically under `cfg`.

     Raises: `IsoError` if either expression fails to evaluate. *)
  val le : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool

  (* `gt (st, cfg, t1, t2)` is `true` iff `t1 > t2` numerically under `cfg`.

     Raises: `IsoError` if either expression fails to evaluate. *)
  val gt : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool

  (* `ge (st, cfg, t1, t2)` is `true` iff `t1 >= t2` numerically under `cfg`.

     Raises: `IsoError` if either expression fails to evaluate. *)
  val ge : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool
end
