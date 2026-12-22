(* First-order dual numbers (`t`) and second-order hyper-dual numbers (`hyper`)
   for exact forward-mode scalar differentiation.

   External equivalents: JAX jax.jvp scalar duals, Julia ForwardDiff.Dual,
   Fike & Alonso (2011) hyper-dual numbers.

   Area: Mathematics, time, and finance *)
signature DUAL =
sig
  (* First-order scalar dual number `(primal, tangent)`. *)
  type t

  (* Second-order hyper-dual scalar `(primal, d1, d2, d12)` for exact second derivatives. *)
  type hyper

  (* ---- First-Order Constructors & Accessors ---- *)

  (* `const x` constructs a constant dual number with zero tangent. *)
  val const : real -> t

  (* `var x` constructs an independent variable dual number with unit tangent `1.0`. *)
  val var : real -> t

  (* `make (x, dx)` constructs a dual number with primal `x` and tangent `dx`. *)
  val make : real * real -> t

  (* `primal d` returns the primal real value of `d`. *)
  val primal : t -> real

  (* `tangent d` returns the first-order tangent derivative of `d`. *)
  val tangent : t -> real

  (* ---- Second-Order Hyper-Dual Constructors & Accessors ---- *)

  (* `hyperConst x` constructs a constant hyper-dual number with zero derivatives. *)
  val hyperConst : real -> hyper

  (* `hyperMake {primal, d1, d2, d12}` constructs a hyper-dual number from components. *)
  val hyperMake : {primal : real, d1 : real, d2 : real, d12 : real} -> hyper

  (* `hyperPrimal h` returns the primal real value of `h`. *)
  val hyperPrimal : hyper -> real

  (* `hyperD1 h` returns the first partial component along `eps1` of `h`. *)
  val hyperD1 : hyper -> real

  (* `hyperD2 h` returns the first partial component along `eps2` of `h`. *)
  val hyperD2 : hyper -> real

  (* `hyperD12 h` returns the second-order mixed derivative component of `h`. *)
  val hyperD12 : hyper -> real

  (* ---- First-Order Arithmetic & Elementary Functions ---- *)

  (* `add (a, b)` adds dual numbers `a` and `b`. *)
  val add : t * t -> t

  (* `sub (a, b)` subtracts dual number `b` from `a`. *)
  val sub : t * t -> t

  (* `mul (a, b)` multiplies dual numbers `a` and `b`. *)
  val mul : t * t -> t

  (* `divOp (a, b)` divides dual number `a` by `b`. *)
  val divOp : t * t -> t

  (* `neg a` negates dual number `a`. *)
  val neg : t -> t

  (* `abs a` returns the absolute value of dual number `a`. *)
  val abs : t -> t

  (* `scale (c, a)` multiplies dual number `a` by constant `c`. *)
  val scale : real * t -> t

  (* `pow (a, b)` raises dual number `a` to dual exponent `b`. *)
  val pow : t * t -> t

  (* `powReal (a, p)` raises dual number `a` to constant real power `p`. *)
  val powReal : t * real -> t

  (* `exp a` evaluates `exp(a)`. *)
  val exp : t -> t

  (* `expm1 a` evaluates `exp(a) - 1` accurately near zero. *)
  val expm1 : t -> t

  (* `ln a` evaluates the natural logarithm `ln(a)`. *)
  val ln : t -> t

  (* `log1p a` evaluates `ln(1 + a)` accurately near zero. *)
  val log1p : t -> t

  (* `sqrt a` evaluates the principal square root of `a`. *)
  val sqrt : t -> t

  (* `sin a` evaluates sine of `a`. *)
  val sin : t -> t

  (* `cos a` evaluates cosine of `a`. *)
  val cos : t -> t

  (* `tan a` evaluates tangent of `a`. *)
  val tan : t -> t

  (* `asin a` evaluates arc sine of `a`. *)
  val asin : t -> t

  (* `acos a` evaluates arc cosine of `a`. *)
  val acos : t -> t

  (* `atan a` evaluates arc tangent of `a`. *)
  val atan : t -> t

  (* `atan2 (y, x)` evaluates the four-quadrant arc tangent of `(y, x)`. *)
  val atan2 : t * t -> t

  (* `sinh a` evaluates hyperbolic sine of `a`. *)
  val sinh : t -> t

  (* `cosh a` evaluates hyperbolic cosine of `a`. *)
  val cosh : t -> t

  (* `tanh a` evaluates hyperbolic tangent of `a`. *)
  val tanh : t -> t

  (* `erf a` evaluates the Gauss error function of `a`. *)
  val erf : t -> t

  (* `lgamma a` evaluates `ln |Gamma(a)|` using `Special.digamma` for the derivative. *)
  val lgamma : t -> t

  (* `sigmoid a` evaluates the logistic sigmoid `1 / (1 + exp(-a))`. *)
  val sigmoid : t -> t

  (* `softplus a` evaluates `ln(1 + exp(a))` without overflow or cancellation. *)
  val softplus : t -> t

  (* `gelu a` evaluates the exact Gaussian Error Linear Unit `a * Phi(a)`. *)
  val gelu : t -> t

  (* ---- Second-Order Hyper-Dual Operations ---- *)

  (* `hyperAdd (a, b)` adds hyper-dual numbers `a` and `b`. *)
  val hyperAdd : hyper * hyper -> hyper

  (* `hyperSub (a, b)` subtracts hyper-dual number `b` from `a`. *)
  val hyperSub : hyper * hyper -> hyper

  (* `hyperMul (a, b)` multiplies hyper-dual numbers `a` and `b`. *)
  val hyperMul : hyper * hyper -> hyper

  (* `hyperDiv (a, b)` divides hyper-dual number `a` by `b`. *)
  val hyperDiv : hyper * hyper -> hyper

  (* `hyperNeg a` negates hyper-dual number `a`. *)
  val hyperNeg : hyper -> hyper

  (* `hyperAbs a` returns the absolute value of hyper-dual number `a`. *)
  val hyperAbs : hyper -> hyper

  (* `hyperScale (c, a)` multiplies hyper-dual number `a` by constant `c`. *)
  val hyperScale : real * hyper -> hyper

  (* `hyperPow (a, b)` raises hyper-dual `a` to hyper-dual exponent `b`. *)
  val hyperPow : hyper * hyper -> hyper

  (* `hyperPowReal (a, p)` raises hyper-dual `a` to constant real power `p`. *)
  val hyperPowReal : hyper * real -> hyper

  (* `hyperExp a` evaluates `exp(a)` on hyper-dual `a`. *)
  val hyperExp : hyper -> hyper

  (* `hyperExpm1 a` evaluates `exp(a) - 1` on hyper-dual `a`. *)
  val hyperExpm1 : hyper -> hyper

  (* `hyperLn a` evaluates `ln(a)` on hyper-dual `a`. *)
  val hyperLn : hyper -> hyper

  (* `hyperLog1p a` evaluates `ln(1 + a)` on hyper-dual `a`. *)
  val hyperLog1p : hyper -> hyper

  (* `hyperSqrt a` evaluates `sqrt(a)` on hyper-dual `a`. *)
  val hyperSqrt : hyper -> hyper

  (* `hyperSin a` evaluates `sin(a)` on hyper-dual `a`. *)
  val hyperSin : hyper -> hyper

  (* `hyperCos a` evaluates `cos(a)` on hyper-dual `a`. *)
  val hyperCos : hyper -> hyper

  (* `hyperTan a` evaluates `tan(a)` on hyper-dual `a`. *)
  val hyperTan : hyper -> hyper

  (* `hyperAsin a` evaluates `asin(a)` on hyper-dual `a`. *)
  val hyperAsin : hyper -> hyper

  (* `hyperAcos a` evaluates `acos(a)` on hyper-dual `a`. *)
  val hyperAcos : hyper -> hyper

  (* `hyperAtan a` evaluates `atan(a)` on hyper-dual `a`. *)
  val hyperAtan : hyper -> hyper

  (* `hyperAtan2 (y, x)` evaluates `atan2(y, x)` on hyper-duals `y` and `x`. *)
  val hyperAtan2 : hyper * hyper -> hyper

  (* `hyperSinh a` evaluates `sinh(a)` on hyper-dual `a`. *)
  val hyperSinh : hyper -> hyper

  (* `hyperCosh a` evaluates `cosh(a)` on hyper-dual `a`. *)
  val hyperCosh : hyper -> hyper

  (* `hyperTanh a` evaluates `tanh(a)` on hyper-dual `a`. *)
  val hyperTanh : hyper -> hyper

  (* `hyperErf a` evaluates `erf(a)` on hyper-dual `a`. *)
  val hyperErf : hyper -> hyper

  (* `hyperLgamma a` evaluates `ln |Gamma(a)|` on hyper-dual `a`. *)
  val hyperLgamma : hyper -> hyper

  (* `hyperSigmoid a` evaluates `sigmoid(a)` on hyper-dual `a`. *)
  val hyperSigmoid : hyper -> hyper

  (* `hyperSoftplus a` evaluates `softplus(a)` on hyper-dual `a`. *)
  val hyperSoftplus : hyper -> hyper

  (* `hyperGelu a` evaluates exact `gelu(a)` on hyper-dual `a`. *)
  val hyperGelu : hyper -> hyper

  (* ---- Scalar Differentiation Drivers ---- *)

  (* `deriv f x` returns `f'(x)` for scalar function `f`. *)
  val deriv : (t -> t) -> real -> real

  (* `valueAndDeriv f x` returns `(f(x), f'(x))` in a single forward pass. *)
  val valueAndDeriv : (t -> t) -> real -> real * real

  (* `deriv2 f x` returns `(f(x), f'(x), f''(x))` using hyper-dual numbers. *)
  val deriv2 : (hyper -> hyper) -> real -> real * real * real

  (* `mixedPartial f (x, y)` returns `(f, df/dx, df/dy, d2f/dxdy)` at `(x, y)`. *)
  val mixedPartial : (hyper * hyper -> hyper) -> real * real -> real * real * real * real

  (* `gradScalar f xs` computes the gradient `[df/dx_0, ...]` of `f` at `xs`. *)
  val gradScalar : (t list -> t) -> real list -> real list
end
