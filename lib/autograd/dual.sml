(* First-order dual numbers (`t`) and second-order hyper-dual numbers (`hyper`)
   for exact forward-mode scalar differentiation.

   Implements: DUAL *)
structure Dual :> DUAL =
struct
  type t = real * real

  type hyper = {primal : real, d1 : real, d2 : real, d12 : real}

  val twoOverSqrtPi = 1.12837916709551257390
  val invSqrt2 = 0.70710678118654752440
  val invSqrt2Pi = 0.39894228040143267794

  (* ---- First-Order Constructors & Accessors ---- *)

  fun const (x : real) : t = (x, 0.0)
  fun var (x : real) : t = (x, 1.0)
  fun make (x : real, dx : real) : t = (x, dx)
  fun primal ((x, _) : t) : real = x
  fun tangent ((_, dx) : t) : real = dx

  (* ---- Second-Order Hyper-Dual Constructors & Accessors ---- *)

  fun hyperConst (x : real) : hyper =
    {primal = x, d1 = 0.0, d2 = 0.0, d12 = 0.0}

  fun hyperMake (r : {primal : real, d1 : real, d2 : real, d12 : real}) : hyper = r
  fun hyperPrimal (h : hyper) : real = #primal h
  fun hyperD1 (h : hyper) : real = #d1 h
  fun hyperD2 (h : hyper) : real = #d2 h
  fun hyperD12 (h : hyper) : real = #d12 h

  (* ---- First-Order Operations ---- *)

  fun add ((x, dx) : t, (y, dy) : t) : t = (x + y, dx + dy)
  fun sub ((x, dx) : t, (y, dy) : t) : t = (x - y, dx - dy)
  fun mul ((x, dx) : t, (y, dy) : t) : t = (x * y, dx * y + x * dy)
  fun divOp ((x, dx) : t, (y, dy) : t) : t =
    let val q = x / y
    in (q, (dx - q * dy) / y) end

  fun neg ((x, dx) : t) : t = (~x, ~dx)

  fun abs ((x, dx) : t) : t =
    if Real.isNan x then (x, x)
    else if x > 0.0 then (x, dx)
    else if x < 0.0 then (~x, ~dx)
    else (0.0, 0.0)

  fun scale (c : real, (x, dx) : t) : t = (c * x, c * dx)

  fun mulTangent (df : real, dt : real) : real =
    if Real.== (dt, 0.0) andalso not (Real.isNan df) then 0.0
    else df * dt

  fun sech2Real (x : real) : real =
    let
      val e = Math.exp (~2.0 * Real.abs x)
      val d = 1.0 + e
    in
      4.0 * e / (d * d)
    end

  fun powReal ((x, dx) : t, p : real) : t =
    if Real.== (p, 0.0) then (1.0, 0.0)
    else if Real.== (p, 1.0) then (x, dx)
    else
      let
        val v = Math.pow (x, p)
        val dv =
          if Real.== (dx, 0.0) andalso Real.isFinite v then 0.0
          else p * Math.pow (x, p - 1.0) * dx
      in
        (v, dv)
      end

  fun pow ((x, dx) : t, (y, dy) : t) : t =
    if Real.== (dy, 0.0) then powReal ((x, dx), y)
    else
      let
        val v = Math.pow (x, y)
        val t1 =
          if Real.== (y, 0.0) orelse (Real.== (dx, 0.0) andalso Real.isFinite v) then 0.0
          else y * Math.pow (x, y - 1.0) * dx
        val dfdy =
          if x > 0.0 then v * Math.ln x
          else if Real.== (x, 0.0) andalso y > 0.0 then 0.0
          else v * Math.ln x
      in
        (v, t1 + dfdy * dy)
      end

  fun exp ((x, dx) : t) : t =
    let val e = Math.exp x
    in (e, e * dx) end

  fun expm1 ((x, dx) : t) : t =
    (Special.expm1 x, Math.exp x * dx)

  fun ln ((x, dx) : t) : t =
    (Math.ln x, dx / x)

  fun log1p ((x, dx) : t) : t =
    (Special.log1p x, dx / (1.0 + x))

  fun sqrt ((x, dx) : t) : t =
    let
      val s = Math.sqrt x
      val ds =
        if Real.== (dx, 0.0) andalso Real.isFinite s then 0.0
        else 0.5 * dx / s
    in
      (s, ds)
    end

  fun sin ((x, dx) : t) : t =
    (Math.sin x, Math.cos x * dx)

  fun cos ((x, dx) : t) : t =
    (Math.cos x, ~(Math.sin x) * dx)

  fun tan ((x, dx) : t) : t =
    let val c = Math.cos x
    in (Math.tan x, dx / (c * c)) end

  fun asin ((x, dx) : t) : t =
    (Math.asin x, dx / Math.sqrt ((1.0 - x) * (1.0 + x)))

  fun acos ((x, dx) : t) : t =
    (Math.acos x, ~dx / Math.sqrt ((1.0 - x) * (1.0 + x)))

  fun atan ((x, dx) : t) : t =
    (Math.atan x, dx / (1.0 + x * x))

  fun atan2 ((y, dy) : t, (x, dx) : t) : t =
    let
      val m = Real.max (Real.abs x, Real.abs y)
      val dt =
        if Real.== (m, 0.0) then
          if Real.== (dx, 0.0) andalso Real.== (dy, 0.0) then 0.0
          else (x * dy - y * dx) / 0.0
        else if not (Real.isFinite m) then
          (x * dy - y * dx) / (x * x + y * y)
        else
          let
            val xm = x / m
            val ym = y / m
            val r2 = xm * xm + ym * ym
          in
            ((xm * dy - ym * dx) / r2) / m
          end
    in
      (Math.atan2 (y, x), dt)
    end

  fun sinh ((x, dx) : t) : t =
    (Math.sinh x, Math.cosh x * dx)

  fun cosh ((x, dx) : t) : t =
    (Math.cosh x, Math.sinh x * dx)

  fun tanh ((x, dx) : t) : t =
    (Math.tanh x, sech2Real x * dx)

  fun erf ((x, dx) : t) : t =
    (Special.erf x, twoOverSqrtPi * Math.exp (~(x * x)) * dx)

  fun lgamma ((x, dx) : t) : t =
    (Special.lgamma x, Special.digamma x * dx)

  fun sigmoid ((x, dx) : t) : t =
    let
      val s = Special.expit x
      val ds = s * Special.expit (~x)
    in
      (s, ds * dx)
    end

  fun softplus ((x, dx) : t) : t =
    (Special.log1pexp x, Special.expit x * dx)

  fun gelu ((x, dx) : t) : t =
    let
      val cdf = 0.5 * Special.erfc (~x * invSqrt2)
      val pdf = invSqrt2Pi * Math.exp (~0.5 * x * x)
    in
      (x * cdf, (cdf + x * pdf) * dx)
    end

  (* ---- Second-Order Hyper-Dual Operations ---- *)

  fun hyperLift (f : real -> real * real * real) ({primal = x, d1, d2, d12} : hyper) : hyper =
    let
      val (y0, fp, fpp) = f x
    in
      {primal = y0,
       d1 = mulTangent (fp, d1),
       d2 = mulTangent (fp, d2),
       d12 = mulTangent (fp, d12) + mulTangent (fpp, d1 * d2)}
    end

  fun hyperAdd (a : hyper, b : hyper) : hyper =
    {primal = #primal a + #primal b,
     d1 = #d1 a + #d1 b,
     d2 = #d2 a + #d2 b,
     d12 = #d12 a + #d12 b}

  fun hyperSub (a : hyper, b : hyper) : hyper =
    {primal = #primal a - #primal b,
     d1 = #d1 a - #d1 b,
     d2 = #d2 a - #d2 b,
     d12 = #d12 a - #d12 b}

  fun hyperMul (a : hyper, b : hyper) : hyper =
    {primal = #primal a * #primal b,
     d1 = #d1 a * #primal b + #primal a * #d1 b,
     d2 = #d2 a * #primal b + #primal a * #d2 b,
     d12 = #d12 a * #primal b + #d1 a * #d2 b + #d2 a * #d1 b + #primal a * #d12 b}

  fun hyperDiv (a : hyper, b : hyper) : hyper =
    let
      val b0 = #primal b
      val q0 = #primal a / b0
      val q1 = (#d1 a - q0 * #d1 b) / b0
      val q2 = (#d2 a - q0 * #d2 b) / b0
      val q12 = (#d12 a - q1 * #d2 b - q2 * #d1 b - q0 * #d12 b) / b0
    in
      {primal = q0, d1 = q1, d2 = q2, d12 = q12}
    end

  fun hyperNeg (a : hyper) : hyper =
    {primal = ~(#primal a), d1 = ~(#d1 a), d2 = ~(#d2 a), d12 = ~(#d12 a)}

  fun hyperAbs (a : hyper) : hyper =
    let val x = #primal a
    in
      if Real.isNan x then {primal = x, d1 = x, d2 = x, d12 = x}
      else if x > 0.0 then a
      else if x < 0.0 then hyperNeg a
      else hyperConst 0.0
    end

  fun hyperScale (c : real, a : hyper) : hyper =
    {primal = c * #primal a, d1 = c * #d1 a, d2 = c * #d2 a, d12 = c * #d12 a}

  fun hyperPowReal (a : hyper, p : real) : hyper =
    if Real.== (p, 0.0) then hyperConst 1.0
    else if Real.== (p, 1.0) then a
    else if Real.== (p, 2.0) then
      hyperLift (fn x => (x * x, 2.0 * x, 2.0)) a
    else
      hyperLift (fn x =>
        let
          val y = Math.pow (x, p)
          val fp = p * Math.pow (x, p - 1.0)
          val fpp = p * (p - 1.0) * Math.pow (x, p - 2.0)
        in
          (y, fp, fpp)
        end) a

  fun hyperExp (a : hyper) : hyper =
    hyperLift (fn x => let val e = Math.exp x in (e, e, e) end) a

  fun hyperExpm1 (a : hyper) : hyper =
    hyperLift (fn x => let val e = Math.exp x in (Special.expm1 x, e, e) end) a

  fun hyperLn (a : hyper) : hyper =
    hyperLift (fn x =>
      let val inv = 1.0 / x
      in (Math.ln x, inv, ~(inv * inv)) end) a

  fun hyperLog1p (a : hyper) : hyper =
    hyperLift (fn x =>
      let val inv = 1.0 / (1.0 + x)
      in (Special.log1p x, inv, ~(inv * inv)) end) a

  fun hyperPow (a : hyper, b : hyper) : hyper =
    if Real.== (#d1 b, 0.0) andalso Real.== (#d2 b, 0.0) andalso Real.== (#d12 b, 0.0) then
      hyperPowReal (a, #primal b)
    else if Real.== (#primal a, 0.0) andalso #primal b > 0.0
            andalso Real.== (#d1 a, 0.0) andalso Real.== (#d2 a, 0.0) andalso Real.== (#d12 a, 0.0) then
      hyperConst 0.0
    else
      hyperExp (hyperMul (b, hyperLn a))

  fun hyperSqrt (a : hyper) : hyper =
    hyperLift (fn x =>
      let val s = Math.sqrt x
      in (s, 0.5 / s, (~0.25 / s) / x) end) a

  fun hyperSin (a : hyper) : hyper =
    hyperLift (fn x =>
      let val s = Math.sin x val c = Math.cos x
      in (s, c, ~s) end) a

  fun hyperCos (a : hyper) : hyper =
    hyperLift (fn x =>
      let val s = Math.sin x val c = Math.cos x
      in (c, ~s, ~c) end) a

  fun hyperTan (a : hyper) : hyper =
    hyperLift (fn x =>
      let
        val t = Math.tan x
        val c = Math.cos x
        val sec2 = 1.0 / (c * c)
      in
        (t, sec2, 2.0 * t * sec2)
      end) a

  fun hyperAsin (a : hyper) : hyper =
    hyperLift (fn x =>
      let
        val omx2 = (1.0 - x) * (1.0 + x)
        val d = Math.sqrt omx2
      in
        (Math.asin x, 1.0 / d, (x / omx2) / d)
      end) a

  fun hyperAcos (a : hyper) : hyper =
    hyperLift (fn x =>
      let
        val omx2 = (1.0 - x) * (1.0 + x)
        val d = Math.sqrt omx2
      in
        (Math.acos x, ~1.0 / d, (~x / omx2) / d)
      end) a

  fun hyperAtan (a : hyper) : hyper =
    hyperLift (fn x =>
      let val d = 1.0 + x * x
      in (Math.atan x, 1.0 / d, ~(2.0 * x) / (d * d)) end) a

  fun hyperAtan2 (y : hyper, x : hyper) : hyper =
    let
      val y0 = #primal y
      val y1 = #d1 y
      val y2 = #d2 y
      val y12 = #d12 y
      val x0 = #primal x
      val x1 = #d1 x
      val x2 = #d2 x
      val x12 = #d12 x
      val m = Real.max (Real.abs x0, Real.abs y0)
    in
      if Real.== (m, 0.0) orelse not (Real.isFinite m) then
        let
          val d = x0 * x0 + y0 * y0
          val num1 = x0 * y1 - y0 * x1
          val num2 = x0 * y2 - y0 * x2
          val num1_d2 = x2 * y1 + x0 * y12 - y2 * x1 - y0 * x12
          val d_d2 = 2.0 * (x0 * x2 + y0 * y2)
        in
          {primal = Math.atan2 (y0, x0),
           d1 = num1 / d,
           d2 = num2 / d,
           d12 = (num1_d2 * d - num1 * d_d2) / (d * d)}
        end
      else
        let
          val xm = x0 / m
          val ym = y0 / m
          val r2 = xm * xm + ym * ym
          val d1 = ((xm * y1 - ym * x1) / r2) / m
          val d2 = ((xm * y2 - ym * x2) / r2) / m
          val term1 = ((xm * y12 - ym * x12) / r2) / m
          val term2 = (((x2 * y1 - y2 * x1) / r2) / m) / m
          val term3 = ((2.0 * d1 * (xm * x2 + ym * y2)) / r2) / m
        in
          {primal = Math.atan2 (y0, x0),
           d1 = d1,
           d2 = d2,
           d12 = term1 + term2 - term3}
        end
    end

  fun hyperSinh (a : hyper) : hyper =
    hyperLift (fn x =>
      let val s = Math.sinh x val c = Math.cosh x
      in (s, c, s) end) a

  fun hyperCosh (a : hyper) : hyper =
    hyperLift (fn x =>
      let val s = Math.sinh x val c = Math.cosh x
      in (c, s, c) end) a

  fun hyperTanh (a : hyper) : hyper =
    hyperLift (fn x =>
      let
        val th = Math.tanh x
        val sech2 = sech2Real x
      in
        (th, sech2, ~2.0 * th * sech2)
      end) a

  fun hyperErf (a : hyper) : hyper =
    hyperLift (fn x =>
      let val fp = twoOverSqrtPi * Math.exp (~(x * x))
      in (Special.erf x, fp, ~2.0 * x * fp) end) a

  fun hyperLgamma (a : hyper) : hyper =
    hyperLift (fn x =>
      (Special.lgamma x, Special.digamma x, Special.trigamma x)) a

  fun hyperSigmoid (a : hyper) : hyper =
    hyperLift (fn x =>
      let
        val s = Special.expit x
        val ds = s * Special.expit (~x)
      in
        (s, ds, ~(Math.tanh (0.5 * x)) * ds)
      end) a

  fun hyperSoftplus (a : hyper) : hyper =
    hyperLift (fn x =>
      let val s = Special.expit x
      in (Special.log1pexp x, s, s * Special.expit (~x)) end) a

  fun hyperGelu (a : hyper) : hyper =
    hyperLift (fn x =>
      let
        val cdf = 0.5 * Special.erfc (~x * invSqrt2)
        val pdf = invSqrt2Pi * Math.exp (~0.5 * x * x)
      in
        (x * cdf, cdf + x * pdf, (2.0 - x * x) * pdf)
      end) a

  (* ---- Scalar Differentiation Drivers ---- *)

  fun deriv (f : t -> t) (x : real) : real =
    tangent (f (var x))

  fun valueAndDeriv (f : t -> t) (x : real) : real * real =
    f (var x)

  fun deriv2 (f : hyper -> hyper) (x : real) : real * real * real =
    let
      val r = f {primal = x, d1 = 1.0, d2 = 1.0, d12 = 0.0}
    in
      (#primal r, #d1 r, #d12 r)
    end

  fun mixedPartial (f : hyper * hyper -> hyper) (x : real, y : real)
    : real * real * real * real =
    let
      val r = f ({primal = x, d1 = 1.0, d2 = 0.0, d12 = 0.0},
                 {primal = y, d1 = 0.0, d2 = 1.0, d12 = 0.0})
    in
      (#primal r, #d1 r, #d2 r, #d12 r)
    end

  fun gradScalar (f : t list -> t) (xs : real list) : real list =
    let
      fun evalAt i =
        let
          fun build (_, []) = []
            | build (j, x :: rest) =
                (if i = j then var x else const x) :: build (j + 1, rest)
        in
          tangent (f (build (0, xs)))
        end
      val n = List.length xs
    in
      List.tabulate (n, evalAt)
    end
end
