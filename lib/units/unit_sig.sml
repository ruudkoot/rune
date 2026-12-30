(* Physical unit values with exact symbolic and empirical conversion factors.

   Supports `(Rational.t * pi^p)` and measured conversion factors, SI/IEC
   prefixes, compound unit terms, affine offset scales, logarithmic scales,
   and UCUM special non-linear scale transforms.

   Area: Science and engineering *)
signature UNIT =
sig
  (* Exact symbolic or empirical linear scale factor relative to coherent base units. *)
  datatype factor =
      ExactFactor of {
        rat : Rational.t,   (* Exact rational multiplier (> 0). *)
        piExp : Rational.t  (* Exact rational exponent of `pi` (e.g., `1` for `deg = pi/180 rad`). *)
      }
    | MeasuredFactor of {
        value : real,       (* Empirically determined positive scale factor in base units. *)
        stdUnc : real       (* Non-negative 1-sigma standard uncertainty in base units. *)
      }

  (* Metric SI (10^n) or IEC binary (2^n) scaling prefix. *)
  type prefix = {
    name : string,          (* Full lowercase English name (e.g., `"kilo"`, `"kibi"`). *)
    symbol : string,        (* Canonical ASCII symbol (e.g., `"k"`, `"u"`, `"Ki"`). *)
    unicodeSymbol : string, (* UTF-8 display symbol (e.g., `"k"`, Greek mu, `"Ki"`). *)
    ucumCode : string,      (* UCUM case-sensitive prefix code (e.g., `"k"`, `"u"`, `"Ki"`). *)
    base : int,             (* `10` for SI prefixes or `2` for IEC binary prefixes. *)
    exponent : int          (* Integer power of `base` (`~30..30` for SI, `10..80` for IEC). *)
  }

  (* Scale transformation kind linking a unit's numeric value to coherent linear base units. *)
  datatype scale =
      ScaleLinear                                                      (* Proportional linear scale `x_base = factor * x`. *)
    | ScaleAffine of {offset : factor}                                 (* Affine offset scale `x_base = factor * x + offset` (e.g., `degC`, `degF`). *)
    | ScaleLog of {base : real, refFactor : factor, multiplier : real} (* Logarithmic scale `x_base = ref * base^(x / multiplier)` (e.g., `dB`, `dBm`, `Np`). *)
    | ScaleSpecial of {
        id : string,                                                   (* Canonical special-scale identifier (e.g., `"ucum:pH"`, `"ucum:degRe"`). *)
        name : string,                                                 (* Human-readable description of the non-linear transform. *)
        toLinear : real -> real,                                       (* Forward map from special scale reading to linear base units. *)
        fromLinear : real -> real                                      (* Inverse map from linear base units to special scale reading. *)
      }

  (* Single symbolic factor inside a compound unit expression. *)
  type term = {
    symbol : string,
    prefix : prefix option,
    exp : Rational.t
  }

  (* Immutable physical unit value carrying dimension, symbolic factor, scale, and display terms. *)
  type t

  (* ---- Factor Algebra ---- *)

  (* Exact unity factor (`1 * pi^0`). *)
  val factorOne : factor

  (* `factorFromInt n` creates an exact positive integer factor; raises `UnitError.Error` (`InvalidArgument`) if `n <= 0`. *)
  val factorFromInt : int -> factor

  (* `factorFromRational q` creates an exact positive rational factor; raises `UnitError.Error` (`InvalidArgument`) if `q <= 0`. *)
  val factorFromRational : Rational.t -> factor

  (* `factorFromPi (rat, piExp)` creates exact symbolic factor `rat * pi^piExp`. *)
  val factorFromPi : Rational.t * Rational.t -> factor

  (* `factorMeasured (value, stdUnc)` creates an empirical conversion factor with 1-sigma uncertainty `stdUnc >= 0`. *)
  val factorMeasured : real * real -> factor

  (* `factorMul (a, b)` multiplies two conversion factors, preserving exactness whenever both operands are exact. *)
  val factorMul : factor * factor -> factor

  (* `factorDiv (a, b)` divides factor `a` by `b`, cancelling exact rational and `pi` powers whenever possible. *)
  val factorDiv : factor * factor -> factor

  (* `factorInv a` computes `1 / a`. *)
  val factorInv : factor -> factor

  (* `factorPow (a, n)` raises factor `a` to integer power `n`. *)
  val factorPow : factor * int -> factor

  (* `factorPowRat (a, q)` raises factor `a` to rational power `q`, preserving exactness when exact roots exist. *)
  val factorPowRat : factor * Rational.t -> factor

  (* `factorToReal a` evaluates `a` as an IEEE-754 binary64 `real`. *)
  val factorToReal : factor -> real

  (* `factorToRationalOpt a` returns `SOME q` iff `a` is an exact rational with `piExp = 0`. *)
  val factorToRationalOpt : factor -> Rational.t option

  (* `factorStdUnc a` returns the 1-sigma standard uncertainty of `a` (`0.0` for exact factors). *)
  val factorStdUnc : factor -> real

  (* `factorIsExact a` returns `true` iff `a` is an `ExactFactor`. *)
  val factorIsExact : factor -> bool

  (* ---- Prefix Catalog ---- *)

  (* All 24 official 2022 SI decimal prefixes (`quecto` `10^-30` through `quetta` `10^30`). *)
  val siPrefixes : prefix list

  (* All 8 official IEC 80000-13 binary prefixes (`kibi` `2^10` through `yobi` `2^80`). *)
  val iecPrefixes : prefix list

  (* `prefixFactor p` returns the exact `Rational.t` multiplier of prefix `p`. *)
  val prefixFactor : prefix -> Rational.t

  (* `lookupPrefix s` looks up an SI or IEC prefix by symbol, Unicode symbol, UCUM code, or name. *)
  val lookupPrefix : string -> prefix option

  (* ---- Unit Constructors & Modifiers ---- *)

  (* Dimensionless unity unit (`1`). *)
  val dimensionless : t

  (* `baseUnit {name, symbol, dim}` creates a coherent linear base unit with factor `1` for `dim`. *)
  val baseUnit : {name : string, symbol : string, dim : Dimension.t} -> t

  (* `derived {name, symbol, factor, dim}` creates a linear derived unit `symbol = factor * base(dim)`. *)
  val derived : {name : string, symbol : string, factor : factor, dim : Dimension.t} -> t

  (* `withPrefix (p, u)` applies SI or IEC prefix `p` to linear unit `u`; raises `UnitError.Error` (`AffineScaleError` or `LogScaleError`) on non-linear units. *)
  val withPrefix : prefix * t -> t

  (* `withAffine {name, symbol, factor, offset, dim}` creates an affine offset unit such as `degC` or `degF`. *)
  val withAffine : {name : string, symbol : string, factor : factor, offset : factor, dim : Dimension.t} -> t

  (* `withLog {name, symbol, base, refFactor, multiplier, dim}` creates a logarithmic unit such as `dB`, `dBm`, or `Np`. *)
  val withLog : {
    name : string,
    symbol : string,
    base : real,
    refFactor : factor,
    multiplier : real,
    dim : Dimension.t
  } -> t

  (* `withSpecial {name, symbol, id, dim, toLinear, fromLinear}` creates a UCUM-style non-linear special unit. *)
  val withSpecial : {
    name : string,
    symbol : string,
    id : string,
    dim : Dimension.t,
    toLinear : real -> real,
    fromLinear : real -> real
  } -> t

  (* `withKind (k, u)` retags the quantity kind of `u` to `k`. *)
  val withKind : Dimension.quantity_kind * t -> t

  (* `stripKind u` resets the quantity kind of `u` to `Dimension.KindPlain`. *)
  val stripKind : t -> t

  (* `deltaOf u` returns the linear relative/delta unit corresponding to affine unit `u` (identity on linear units). *)
  val deltaOf : t -> t

  (* ---- Compound Unit Algebra ---- *)

  (* `mul (a, b)` multiplies linear units `a` and `b`; raises `UnitError.Error` on affine/log/special operands. *)
  val mul : t * t -> t

  (* `divOp (a, b)` divides linear unit `a` by `b`; raises `UnitError.Error` on affine/log/special operands. *)
  val divOp : t * t -> t

  (* `inv u` returns `1 / u` for linear unit `u`. *)
  val inv : t -> t

  (* `pow (u, n)` raises linear unit `u` to integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (u, q)` raises linear unit `u` to exact rational power `q`. *)
  val powRat : t * Rational.t -> t

  (* `powRatWith lim (u, q)` raises linear unit `u` to exact rational power `q` enforcing `lim`. *)
  val powRatWith : UnitLimits.t -> t * Rational.t -> t

  (* ---- Inspection & Comparison ---- *)

  (* `name u` returns the human-readable name of `u`. *)
  val name : t -> string

  (* `symbol u` returns the canonical ASCII symbol of `u`. *)
  val symbol : t -> string

  (* `dimension u` returns the physical `Dimension.t` of `u`. *)
  val dimension : t -> Dimension.t

  (* `kind u` returns the ISO 80000 `Dimension.quantity_kind` of `u`. *)
  val kind : t -> Dimension.quantity_kind

  (* `factor u` returns the linear conversion factor of `u` relative to coherent base units. *)
  val factor : t -> factor

  (* `scale u` returns the scale transformation descriptor of `u`. *)
  val scale : t -> scale

  (* `terms u` returns the symbolic factor breakdown of `u`. *)
  val terms : t -> term list

  (* `isLinear u` returns `true` iff `scale u = ScaleLinear`. *)
  val isLinear : t -> bool

  (* `isAffine u` returns `true` iff `scale u` is `ScaleAffine`. *)
  val isAffine : t -> bool

  (* `isLog u` returns `true` iff `scale u` is `ScaleLog`. *)
  val isLog : t -> bool

  (* `isSpecial u` returns `true` iff `scale u` is `ScaleSpecial`. *)
  val isSpecial : t -> bool

  (* `isDimensionless u` returns `true` iff `Dimension.isDimensionless (dimension u)`. *)
  val isDimensionless : t -> bool

  (* `isCompatible (a, b)` tests whether `a` and `b` are convertible under `Dimension.StrictKinds`. *)
  val isCompatible : t * t -> bool

  (* `isCompatibleWith policy (a, b)` tests whether `a` and `b` are convertible under `policy`. *)
  val isCompatibleWith : Dimension.kind_policy -> t * t -> bool

  (* `sameUnit (a, b)` tests whether `a` and `b` have identical dimension, factor, scale, and terms. *)
  val sameUnit : t * t -> bool

  (* `sameMagnitude (a, b)` tests whether `a` and `b` represent the same physical unit scale (ignoring display aliases). *)
  val sameMagnitude : t * t -> bool

  (* `compare (a, b)` gives a deterministic total order on `Unit.t`. *)
  val compare : t * t -> order
end
