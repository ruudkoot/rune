(* Wilkinson/R/lme4/survival statistical formula AST, depth- and term-bounded
   parser, contrast matrices, and polynomial/spline basis builders.

   Area: Mathematics, time, and finance *)
signature STATS_FORMULA =
sig
  (* Categorical factor contrast encoding strategy. *)
  datatype contrast_kind =
      ContrastTreatment of string option  (* Dummy coding with optional reference level name (first level when `NONE`). *)
    | ContrastSum                         (* Sum-to-zero effect coding (`contr.sum`). *)
    | ContrastHelmert                     (* Reverse Helmert orthogonal-style coding (`contr.helmert`). *)
    | ContrastPoly                        (* Orthogonal polynomial contrasts for ordered factors (`contr.poly`). *)
    | ContrastDiff                        (* Successive-difference contrasts comparing adjacent levels (`contr.sdif`). *)

  (* Parsed formula left-hand side response specification. *)
  datatype lhs =
      LhsVar of string                                                   (* Plain response variable `y`. *)
    | LhsTransform of string * string                                    (* Transformed response `f(y)`, e.g. `log(y)`. *)
    | LhsSurv of {time : string, event : string}                         (* Right-censored survival response `Surv(time, event)`. *)
    | LhsSurvInterval of {startCol : string, stopCol : string, event : string} (* Counting-process survival `Surv(start, stop, event)`. *)
    | LhsNone                                                            (* One-sided formula `~ ...` with no response. *)

  (* Parsed `lme4`-style mixed-effects random term. *)
  datatype random_term = RandomTerm of {
    intercept : bool,    (* Whether the random term includes a random intercept. *)
    slopes : string list,(* Random slope variable names. *)
    group : string list, (* Grouping factor names (`length > 1` denotes nested `g1/g2`). *)
    correlated : bool    (* `true` for correlated `|`, `false` for uncorrelated `||`. *)
  }

  (* Penalized smooth basis kind for GAM `s(...)` terms. *)
  datatype smooth_kind =
      SmoothBspline   (* B-spline / P-spline basis (`bs = "bs"` or `"ps"`). *)
    | SmoothCubic     (* Cubic regression spline basis (`bs = "cr"` or `"cs"`). *)
    | SmoothNatural   (* Natural cubic spline basis (`bs = "ns"`). *)
    | SmoothThinPlate (* Thin-plate regression spline basis (`bs = "tp"` or `"ts"`). *)

  (* Arithmetic expression AST inside `I(...)` identity terms. *)
  datatype ident_expr =
      ExprVar of string                   (* Variable reference. *)
    | ExprConst of real                   (* Numeric constant literal. *)
    | ExprNeg of ident_expr               (* Unary negation `-e`. *)
    | ExprAdd of ident_expr * ident_expr  (* Addition `e1 + e2`. *)
    | ExprSub of ident_expr * ident_expr  (* Subtraction `e1 - e2`. *)
    | ExprMul of ident_expr * ident_expr  (* Multiplication `e1 * e2`. *)
    | ExprDiv of ident_expr * ident_expr  (* Division `e1 / e2`. *)
    | ExprPow of ident_expr * ident_expr  (* Exponentiation `e1 ^ e2`. *)
    | ExprCall of string * ident_expr     (* Unary function call `f(e)`, e.g. `log(x)`. *)

  (* Single factor inside a fixed-effect product/interaction term. *)
  datatype term_factor =
      FactorVar of string                                         (* Plain variable `x`. *)
    | FactorTransform of string * string                          (* Unary transform `f(x)`. *)
    | FactorIdent of string * ident_expr                          (* Arithmetic identity expression `I(...)` with raw text. *)
    | FactorContrast of string * contrast_kind                    (* Explicit contrast specification `C(x, ...)`. *)
    | FactorPoly of {var : string, degree : int, orthogonal : bool} (* Polynomial basis `poly(x, d)`. *)
    | FactorBspline of {var : string, df : int, degree : int}     (* B-spline basis `bs(x, df=..., degree=...)`. *)
    | FactorNatSpline of {var : string, df : int}                 (* Natural spline basis `ns(x, df=...)`. *)
    | FactorSmooth of {var : string, kind : smooth_kind, df : int} (* Smooth term `s(x, k=..., bs=...)`. *)

  (* Parsed and expanded statistical formula. *)
  type formula

  (* ---- Parsing & Inspection ---- *)

  (* `parse s` parses Wilkinson formula string `s` under `StatsError.defaultLimits`.

     Raises: `StatsError.Error` with `InvalidFormula` or `LimitExceeded`.

     Example: `fixedTermNames (parse "y ~ (a + b)^2") = ["a", "b", "a:b"]` *)
  val parse : string -> formula

  (* `parseWithLimits lim s` parses `s` enforcing pre-allocation depth and term limits `lim`.

     Raises: `StatsError.Error` with `InvalidFormula` or `LimitExceeded`. *)
  val parseWithLimits : StatsError.limits -> string -> formula

  (* `toString f` renders `f` in canonical Wilkinson formula syntax.

     Example: `toString (parse "y ~ a * b - a:b") = "y ~ a + b"` *)
  val toString : formula -> string

  (* `lhsOf f` returns the parsed left-hand side response specification of `f`. *)
  val lhsOf : formula -> lhs

  (* `hasIntercept f` returns `true` iff `f` includes an intercept term.

     Example: `not (hasIntercept (parse "y ~ x - 1"))` *)
  val hasIntercept : formula -> bool

  (* `fixedTermNames f` returns the canonical fixed-effect term names in `f`. *)
  val fixedTermNames : formula -> string list

  (* `fixedTerms f` returns the structured factor lists for each expanded fixed-effect term in `f`. *)
  val fixedTerms : formula -> term_factor list list

  (* `randomTerms f` returns all `lme4`-style random-effect terms in `f`. *)
  val randomTerms : formula -> random_term list

  (* `smoothTerms f` returns all GAM smooth terms `s(...)` in `f`. *)
  val smoothTerms : formula -> {var : string, kind : smooth_kind, df : int} list

  (* `offsetVar f` returns `SOME var` when `offset(var)` is present in `f`, else `NONE`. *)
  val offsetVar : formula -> string option

  (* `contrastSpecs f` returns explicit `(var, contrast_kind)` specifications extracted from `C(...)` terms. *)
  val contrastSpecs : formula -> (string * contrast_kind) list

  (* `hasDot f` returns `true` iff `.` appears in `f` as a wildcard variable. *)
  val hasDot : formula -> bool

  (* ---- Contrasts & Basis Builders ---- *)

  (* `contrastMatrix kind k` constructs the `[k, k - 1]` contrast coding matrix for `k >= 2` levels.

     Raises: `StatsError.Error` if `k < 2`.

     Example: `Tensor.shape (contrastMatrix ContrastSum 4) = [4, 3]` *)
  val contrastMatrix : contrast_kind -> int -> Tensor.f64

  (* `polyBasis {degree, orthogonal} x` builds a `[n, degree]` polynomial basis matrix from 1-D `x`.

     Raises: `StatsError.Error` on non-finite `x`, `degree < 1`, or insufficient distinct values.

     Example: `Tensor.shape (polyBasis {degree = 2, orthogonal = true} (Tensor.fromList TensorDtype.f64 ([5], [1.0, 2.0, 3.0, 4.0, 5.0]))) = [5, 2]` *)
  val polyBasis : {degree : int, orthogonal : bool} -> Tensor.f64 -> Tensor.f64

  (* `bsplineBasis {df, degree, knots} x` builds a `[n, df]` B-spline basis matrix from 1-D `x`.

     Raises: `StatsError.Error` on non-finite `x`, invalid `df`/`degree`, or invalid `knots`. *)
  val bsplineBasis : {df : int, degree : int, knots : real vector option} -> Tensor.f64 -> Tensor.f64

  (* `naturalSplineBasis {df, knots} x` builds a `[n, df]` natural cubic spline basis matrix from 1-D `x`.

     Raises: `StatsError.Error` on non-finite `x`, `df < 1`, or invalid `knots`. *)
  val naturalSplineBasis : {df : int, knots : real vector option} -> Tensor.f64 -> Tensor.f64
end
