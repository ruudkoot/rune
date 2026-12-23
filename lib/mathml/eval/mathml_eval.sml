(* MathmlEval: Multi-domain exact/certified Content MathML evaluator over
   Rational, Complex, RealBall (lib/math/realinf), vectors/matrices/sets/logic,
   plus symbolic differentiation and simplification (docs/plans/lib/mathml.md, M5).

   Implements: MATHML_EVAL *)
structure MathmlEval :> MATHML_EVAL =
struct
  structure T = MathmlTypes
  structure B = MathmlBuild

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

  type eval_config = {
    env : (string * value) list,
    precisionBits : int,
    limits : MathmlLimits.limits
  }

  val defaultConfig : eval_config = {
    env = [],
    precisionBits = 0,
    limits = MathmlLimits.defaults
  }

  fun fail msg = MathmlError.fail (MathmlError.EvalError, "MML-EVAL", msg)

  fun toReal v =
    case v of
      VInt n => SOME (Real.fromLargeInt n)
    | VRat r => SOME (Real.fromLargeInt (Rational.num r) / Real.fromLargeInt (Rational.den r))
    | VReal x => SOME x
    | VBall b => SOME (BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid b))
    | VComplex {re, im} => if Real.abs im < 1e~12 then SOME re else NONE
    | _ => NONE

  fun toBall (prec : int, v : value) : RealBall.t =
    case v of
      VBall b => b
    | VInt n => RealBall.fromIntInf n
    | VRat r => RealBall.fromRational prec r
    | VReal x => RealBall.fromRealExact x
    | _ => fail "expected real-valued operand for ball arithmetic"

  fun toRatOpt v =
    case v of
      VInt n => SOME (Rational.fromIntInf n)
    | VRat r => SOME r
    | _ => NONE

  fun toComplex v =
    case v of
      VComplex z => z
    | _ =>
        case toReal v of
          SOME x => Complex.fromReal x
        | NONE => fail "expected numeric operand"

  fun toBool v =
    case v of
      VBool b => b
    | _ => fail "expected boolean operand"

  fun intInfPow (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then IntInf.fromInt 1
    else if e mod 2 = 0 then let val h = intInfPow (b, e div 2) in IntInf.* (h, h) end
    else IntInf.* (b, intInfPow (b, e - 1))

  fun intInfGcd (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      val z = IntInf.fromInt 0
      fun lp (x, y) = if y = z then x else lp (y, IntInf.mod (x, y))
    in lp (IntInf.abs a, IntInf.abs b) end

  fun factorialInf (n : int) : IntInf.int =
    if n < 0 orelse n > 2000 then fail "factorial argument out of range"
    else
      let fun lp (k, acc) = if k <= 1 then acc else lp (k - 1, IntInf.* (acc, IntInf.fromInt k))
      in lp (n, IntInf.fromInt 1) end

  fun parseSmlIntInf (s : string) : IntInf.int option =
    IntInf.fromString (String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) (Ascii.trim s))

  fun parseSmlReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) (Ascii.trim s))

  fun eval (cfg : eval_config) (root : T.node) : value =
    let
      val strictRoot = MathmlContent.toStrict (#limits cfg) root
      val prec = #precisionBits cfg
      val useBall = prec > 0
      val steps = ref 0
      val maxSteps = #maxEvalSteps (#limits cfg)
      fun tick () =
        (steps := !steps + 1;
         if !steps > maxSteps then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-EVAL-STEPS", "Content MathML evaluation exceeded maxEvalSteps")
         else ())

      fun add2 (a, b) =
        if useBall then VBall (RealBall.add prec (toBall (prec, a), toBall (prec, b)))
        else
          case (a, b) of
            (VInt x, VInt y) => VInt (IntInf.+ (x, y))
          | (VComplex x, _) => VComplex (Complex.add (x, toComplex b))
          | (_, VComplex y) => VComplex (Complex.add (toComplex a, y))
          | _ =>
              (case (toRatOpt a, toRatOpt b) of
                 (SOME rx, SOME ry) => VRat (Rational.+ (rx, ry))
               | _ => VReal (Option.valOf (toReal a) + Option.valOf (toReal b)))

      fun sub2 (a, b) =
        if useBall then VBall (RealBall.sub prec (toBall (prec, a), toBall (prec, b)))
        else
          case (a, b) of
            (VInt x, VInt y) => VInt (IntInf.- (x, y))
          | (VComplex x, _) => VComplex (Complex.sub (x, toComplex b))
          | (_, VComplex y) => VComplex (Complex.sub (toComplex a, y))
          | _ =>
              (case (toRatOpt a, toRatOpt b) of
                 (SOME rx, SOME ry) => VRat (Rational.- (rx, ry))
               | _ => VReal (Option.valOf (toReal a) - Option.valOf (toReal b)))

      fun mul2 (a, b) =
        if useBall then VBall (RealBall.mul prec (toBall (prec, a), toBall (prec, b)))
        else
          case (a, b) of
            (VInt x, VInt y) => VInt (IntInf.* (x, y))
          | (VComplex x, _) => VComplex (Complex.mul (x, toComplex b))
          | (_, VComplex y) => VComplex (Complex.mul (toComplex a, y))
          | _ =>
              (case (toRatOpt a, toRatOpt b) of
                 (SOME rx, SOME ry) => VRat (Rational.* (rx, ry))
               | _ => VReal (Option.valOf (toReal a) * Option.valOf (toReal b)))

      fun div2 (a, b) =
        if useBall then VBall (RealBall.divide prec (toBall (prec, a), toBall (prec, b)))
        else
          case (a, b) of
            (VComplex x, _) => VComplex (Complex.divide (x, toComplex b))
          | (_, VComplex y) => VComplex (Complex.divide (toComplex a, y))
          | _ =>
              (case (toRatOpt a, toRatOpt b) of
                 (SOME rx, SOME ry) =>
                   (if ry = Rational.zero then fail "division by zero" else VRat (Rational./ (rx, ry)))
               | _ =>
                   let val y = Option.valOf (toReal b)
                   in if Real.== (y, 0.0) then fail "division by zero" else VReal (Option.valOf (toReal a) / y) end)

      fun pow2 (a, b) =
        if useBall then
          let val ba = toBall (prec, a) val bb = toBall (prec, b)
          in VBall (RealElem.exp prec (RealBall.mul prec (bb, RealElem.ln prec ba))) end
        else
          case (a, b) of
            (VInt x, VInt y) =>
              if IntInf.>= (y, IntInf.fromInt 0) andalso IntInf.<= (y, IntInf.fromInt 10000) then
                VInt (intInfPow (x, IntInf.toInt y))
              else VReal (Math.pow (Real.fromLargeInt x, Real.fromLargeInt y))
          | _ => VReal (Math.pow (Option.valOf (toReal a), Option.valOf (toReal b)))

      fun matDet (rows : value list list) : value =
        case rows of
          [[a]] => a
        | [[a, b], [c, d]] => sub2 (mul2 (a, d), mul2 (b, c))
        | r0 :: rest =>
            let
              fun minor (colIdx, rs) =
                List.map (fn r =>
                  let fun dropAt (_, []) = [] | dropAt (i, x :: xs) = if i = colIdx then xs else x :: dropAt (i + 1, xs)
                  in dropAt (0, r) end) rs
              fun sumCols (_, [], acc) = acc
                | sumCols (j, x :: xs, acc) =
                    let
                      val term = mul2 (x, matDet (minor (j, rest)))
                      val next = if j mod 2 = 0 then add2 (acc, term) else sub2 (acc, term)
                    in sumCols (j + 1, xs, next) end
            in sumCols (0, r0, VInt (IntInf.fromInt 0)) end
        | [] => VInt (IntInf.fromInt 1)

      fun ev (env : (string * value) list, n : T.node) : value =
        let val () = tick ()
        in
          case n of
            T.Cn {cnType = T.CnInteger, parts = [s], ...} =>
              (case parseSmlIntInf s of
                 SOME k => if useBall then VBall (RealBall.fromIntInf k) else VInt k
               | NONE => fail ("invalid integer literal: " ^ s))
          | T.Cn {parts = [s], ...} =>
              (case parseSmlReal s of
                 SOME x => if useBall then VBall (RealBall.fromRealExact x) else VReal x
               | NONE => fail ("invalid real literal: " ^ s))
          | T.Ci {name, ...} =>
              (case List.find (fn (k, _) => k = name) env of
                 SOME (_, v) => v
               | NONE => fail ("unbound variable: " ^ name))
          | T.Csymbol {cd, name, ...} =>
              (case (cd, name) of
                 (SOME "nums1", "pi") => if useBall then VBall (RealConst.pi prec) else VReal Math.pi
               | (SOME "nums1", "e") => if useBall then VBall (RealElem.exp prec RealBall.one) else VReal Math.e
               | (SOME "nums1", "i") => VComplex Complex.i
               | (SOME "logic1", "true") => VBool true
               | (SOME "logic1", "false") => VBool false
               | (SOME "set1", "emptyset") => VSet []
               | _ => fail ("cannot evaluate symbol " ^ Option.getOpt (cd, "") ^ ":" ^ name))
          | T.Semantics {body, ...} => ev (env, body)
          | T.Capply {operator = T.Csymbol {cd, name, ...}, args, ...} =>
              (case (cd, name, args) of
                 (SOME "arith1", "plus", []) => if useBall then VBall RealBall.zero else VInt (IntInf.fromInt 0)
               | (SOME "arith1", "plus", x :: xs) => List.foldl (fn (a, acc) => add2 (acc, ev (env, a))) (ev (env, x)) xs
               | (SOME "arith1", "minus", [a, b]) => sub2 (ev (env, a), ev (env, b))
               | (SOME "arith1", "unary_minus", [a]) => sub2 (VInt (IntInf.fromInt 0), ev (env, a))
               | (SOME "arith1", "times", []) => if useBall then VBall RealBall.one else VInt (IntInf.fromInt 1)
               | (SOME "arith1", "times", x :: xs) => List.foldl (fn (a, acc) => mul2 (acc, ev (env, a))) (ev (env, x)) xs
               | (SOME "arith1", "divide", [a, b]) => div2 (ev (env, a), ev (env, b))
               | (SOME "nums1", "rational", [a, b]) => div2 (ev (env, a), ev (env, b))
               | (SOME "complex1", "complex_cartesian", [a, b]) =>
                   VComplex (Complex.rect (Option.valOf (toReal (ev (env, a))), Option.valOf (toReal (ev (env, b)))))
               | (SOME "complex1", "complex_polar", [r, th]) =>
                   VComplex (Complex.polar (Option.valOf (toReal (ev (env, r))), Option.valOf (toReal (ev (env, th)))))
               | (SOME "arith1", "power", [a, b]) => pow2 (ev (env, a), ev (env, b))
               | (SOME "arith1", "root", [a, deg]) =>
                   let val va = ev (env, a) val vd = ev (env, deg)
                   in
                     if useBall then
                       if case toReal vd of SOME rv => Real.== (rv, 2.0) | NONE => false then
                         VBall (RealBall.sqrt prec (toBall (prec, va)))
                       else pow2 (va, div2 (VBall RealBall.one, vd))
                     else
                       let val x = Option.valOf (toReal va) val n = Option.valOf (toReal vd)
                       in if Real.== (n, 2.0) then VReal (Math.sqrt x) else VReal (Math.pow (x, 1.0 / n)) end
                   end
               | (SOME "arith1", "abs", [a]) =>
                   let val va = ev (env, a)
                   in
                     if useBall then VBall (RealBall.abs (toBall (prec, va)))
                     else case va of
                       VInt x => VInt (IntInf.abs x)
                     | VRat r => VRat (Rational.abs r)
                     | VComplex z => VReal (Complex.abs z)
                     | _ => VReal (Real.abs (Option.valOf (toReal va)))
                   end
               | (SOME "integer1", "factorial", [a]) =>
                   let
                     fun asInt (VInt k) = SOME k
                       | asInt (VRat r) = if Rational.den r = IntInf.fromInt 1 then SOME (Rational.num r) else NONE
                       | asInt (VReal x) = if Real.isFinite x andalso Real.== (x, Real.realRound x) then SOME (IntInf.fromInt (Real.round x)) else NONE
                       | asInt _ = NONE
                   in case asInt (ev (env, a)) of SOME k => VInt (factorialInf (IntInf.toInt k)) | NONE => fail "factorial requires integer" end
               | (SOME "arith1", "gcd", [a, b]) =>
                   let
                     fun asInt (VInt k) = SOME k
                       | asInt (VRat r) = if Rational.den r = IntInf.fromInt 1 then SOME (Rational.num r) else NONE
                       | asInt (VReal x) = if Real.isFinite x andalso Real.== (x, Real.realRound x) then SOME (IntInf.fromInt (Real.round x)) else NONE
                       | asInt _ = NONE
                   in case (asInt (ev (env, a)), asInt (ev (env, b))) of (SOME x, SOME y) => VInt (intInfGcd (x, y)) | _ => fail "gcd requires integers" end
               | (SOME "arith1", "lcm", [a, b]) =>
                   let
                     fun asInt (VInt k) = SOME k
                       | asInt (VRat r) = if Rational.den r = IntInf.fromInt 1 then SOME (Rational.num r) else NONE
                       | asInt (VReal x) = if Real.isFinite x andalso Real.== (x, Real.realRound x) then SOME (IntInf.fromInt (Real.round x)) else NONE
                       | asInt _ = NONE
                   in
                     case (asInt (ev (env, a)), asInt (ev (env, b))) of
                       (SOME x, SOME y) =>
                         let val g = intInfGcd (x, y)
                         in if g = IntInf.fromInt 0 then VInt g else VInt (IntInf.div (IntInf.abs (IntInf.* (x, y)), g)) end
                     | _ => fail "lcm requires integers"
                   end
               | (SOME "rounding1", "floor", [a]) => VInt (IntInf.fromInt (Real.floor (Option.valOf (toReal (ev (env, a))))))
               | (SOME "rounding1", "ceiling", [a]) => VInt (IntInf.fromInt (Real.ceil (Option.valOf (toReal (ev (env, a))))))
               | (SOME "minmax1", "max", x :: xs) =>
                   List.foldl (fn (a, acc) =>
                     let val va = ev (env, a)
                     in if Option.valOf (toReal va) > Option.valOf (toReal acc) then va else acc end) (ev (env, x)) xs
               | (SOME "minmax1", "min", x :: xs) =>
                   List.foldl (fn (a, acc) =>
                     let val va = ev (env, a)
                     in if Option.valOf (toReal va) < Option.valOf (toReal acc) then va else acc end) (ev (env, x)) xs
               | (SOME "transc1", "sin", [a]) =>
                   let val va = ev (env, a) in if useBall then VBall (RealElem.sin prec (toBall (prec, va))) else VReal (Math.sin (Option.valOf (toReal va))) end
               | (SOME "transc1", "cos", [a]) =>
                   let val va = ev (env, a) in if useBall then VBall (RealElem.cos prec (toBall (prec, va))) else VReal (Math.cos (Option.valOf (toReal va))) end
               | (SOME "transc1", "tan", [a]) =>
                   let val va = ev (env, a) in if useBall then VBall (RealElem.tan prec (toBall (prec, va))) else VReal (Math.tan (Option.valOf (toReal va))) end
               | (SOME "transc1", "exp", [a]) =>
                   let val va = ev (env, a) in if useBall then VBall (RealElem.exp prec (toBall (prec, va))) else VReal (Math.exp (Option.valOf (toReal va))) end
               | (SOME "transc1", "ln", [a]) =>
                   let val va = ev (env, a) in if useBall then VBall (RealElem.ln prec (toBall (prec, va))) else VReal (Math.ln (Option.valOf (toReal va))) end
               | (SOME "transc1", "log", [b, a]) =>
                   let val vb = ev (env, b) val va = ev (env, a)
                   in if useBall then VBall (RealBall.divide prec (RealElem.ln prec (toBall (prec, va)), RealElem.ln prec (toBall (prec, vb))))
                      else VReal (Math.ln (Option.valOf (toReal va)) / Math.ln (Option.valOf (toReal vb))) end
               | (SOME "transc1", "sinh", [a]) => VReal (Math.sinh (Option.valOf (toReal (ev (env, a)))))
               | (SOME "transc1", "cosh", [a]) => VReal (Math.cosh (Option.valOf (toReal (ev (env, a)))))
               | (SOME "transc1", "tanh", [a]) => VReal (Math.tanh (Option.valOf (toReal (ev (env, a)))))
               | (SOME "transc1", "arcsin", [a]) => VReal (Math.asin (Option.valOf (toReal (ev (env, a)))))
               | (SOME "transc1", "arccos", [a]) => VReal (Math.acos (Option.valOf (toReal (ev (env, a)))))
               | (SOME "transc1", "arctan", [a]) => VReal (Math.atan (Option.valOf (toReal (ev (env, a)))))
               | (SOME "relation1", "eq", [a, b]) => VBool (Real.abs (Option.valOf (toReal (ev (env, a))) - Option.valOf (toReal (ev (env, b)))) < 1e~12)
               | (SOME "relation1", "neq", [a, b]) => VBool (Real.abs (Option.valOf (toReal (ev (env, a))) - Option.valOf (toReal (ev (env, b)))) >= 1e~12)
               | (SOME "relation1", "lt", [a, b]) => VBool (Option.valOf (toReal (ev (env, a))) < Option.valOf (toReal (ev (env, b))))
               | (SOME "relation1", "leq", [a, b]) => VBool (Option.valOf (toReal (ev (env, a))) <= Option.valOf (toReal (ev (env, b))))
               | (SOME "relation1", "gt", [a, b]) => VBool (Option.valOf (toReal (ev (env, a))) > Option.valOf (toReal (ev (env, b))))
               | (SOME "relation1", "geq", [a, b]) => VBool (Option.valOf (toReal (ev (env, a))) >= Option.valOf (toReal (ev (env, b))))
               | (SOME "logic1", "and", xs) => VBool (List.all (fn x => toBool (ev (env, x))) xs)
               | (SOME "logic1", "or", xs) => VBool (List.exists (fn x => toBool (ev (env, x))) xs)
               | (SOME "logic1", "not", [x]) => VBool (not (toBool (ev (env, x))))
               | (SOME "logic1", "implies", [a, b]) => VBool (not (toBool (ev (env, a))) orelse toBool (ev (env, b)))
               | (SOME "arith1", "sum", [T.Capply {args = [loE, hiE], ...}, T.Cbind {bvars = T.Bvar {var = T.Ci {name = vn, ...}, ...} :: _, body, ...}]) =>
                   let
                     val lo = Real.round (Option.valOf (toReal (ev (env, loE))))
                     val hi = Real.round (Option.valOf (toReal (ev (env, hiE))))
                     fun lp (k, acc) =
                       if k > hi then acc
                       else
                         let val v = if useBall then VBall (RealBall.fromInt k) else VInt (IntInf.fromInt k)
                         in lp (k + 1, add2 (acc, ev ((vn, v) :: env, body))) end
                   in lp (lo, if useBall then VBall RealBall.zero else VInt (IntInf.fromInt 0)) end
               | (SOME "arith1", "product", [T.Capply {args = [loE, hiE], ...}, T.Cbind {bvars = T.Bvar {var = T.Ci {name = vn, ...}, ...} :: _, body, ...}]) =>
                   let
                     val lo = Real.round (Option.valOf (toReal (ev (env, loE))))
                     val hi = Real.round (Option.valOf (toReal (ev (env, hiE))))
                     fun lp (k, acc) =
                       if k > hi then acc
                       else
                         let val v = if useBall then VBall (RealBall.fromInt k) else VInt (IntInf.fromInt k)
                         in lp (k + 1, mul2 (acc, ev ((vn, v) :: env, body))) end
                   in lp (lo, if useBall then VBall RealBall.one else VInt (IntInf.fromInt 1)) end
               | (SOME "linalg2", "vector", xs) => VVector (List.map (fn x => ev (env, x)) xs)
               | (SOME "linalg2", "matrix", rs) =>
                   VMatrix (List.map (fn T.Capply {args = cs, ...} => List.map (fn c => ev (env, c)) cs | _ => []) rs)
               | (SOME "linalg1", "determinant", [m]) =>
                   (case ev (env, m) of VMatrix rows => matDet rows | _ => fail "determinant requires matrix")
               | (SOME "linalg1", "scalarproduct", [a, b]) =>
                   (case (ev (env, a), ev (env, b)) of
                      (VVector xs, VVector ys) =>
                        ListPair.foldl (fn (x, y, acc) => add2 (acc, mul2 (x, y))) (VInt (IntInf.fromInt 0)) (xs, ys)
                    | _ => fail "scalarproduct requires vectors")
               | (SOME "set1", "set", xs) => VSet (List.map (fn x => ev (env, x)) xs)
               | (SOME "set1", "size", [s]) =>
                   (case ev (env, s) of VSet xs => VInt (IntInf.fromInt (length xs)) | _ => fail "card requires set")
               | (SOME "s_data1", "mean", xs) =>
                   let
                     val vals = List.map (fn x => Option.valOf (toReal (ev (env, x)))) xs
                     val s = List.foldl (op +) 0.0 vals
                   in VReal (s / Real.fromInt (Int.max (1, length vals))) end
               | (SOME "piece1", "piecewise", ps) =>
                   let
                     fun pick [] = fail "no piecewise branch matched"
                       | pick (T.Capply {operator = T.Csymbol {name = "piece", ...}, args = [vE, cE], ...} :: rest) =
                           if toBool (ev (env, cE)) then ev (env, vE) else pick rest
                       | pick (T.Capply {operator = T.Csymbol {name = "otherwise", ...}, args = [vE], ...} :: _) =
                           ev (env, vE)
                       | pick (_ :: rest) = pick rest
                   in pick ps end
               | _ => fail ("unsupported Content MathML operator: " ^ Option.getOpt (cd, "") ^ ":" ^ name))
          | _ => fail "unsupported Content MathML expression in eval"
        end
    in ev (#env cfg, strictRoot) end

  fun evalBall {env, precisionBits, limits} node =
    let
      val v = eval {env = List.map (fn (k, b) => (k, VBall b)) env, precisionBits = Int.max (53, precisionBits), limits = limits} node
    in toBall (Int.max (53, precisionBits), v) end

  (* ---- Symbolic Differentiation & Algebraic Simplification ---- *)

  fun csym (cd, nm) = B.csymbol {cd = cd, name = nm}

  fun simplify (n : T.node) : T.node =
    let
      fun isZero (T.Cn {parts = ["0"], ...}) = true | isZero _ = false
      fun isOne (T.Cn {parts = ["1"], ...}) = true | isOne _ = false
    in
      case n of
        T.Capply {attrs, operator = f, qualifiers, args} =>
          let
            val sArgs = List.map simplify args
            val k = case f of T.Cbuiltin {name, ...} => name | T.Csymbol {name, ...} => name | _ => ""
          in
            case (k, sArgs) of
              ("plus", [a, b]) =>
                if isZero a then b else if isZero b then a
                else T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]}
            | ("minus", [a, b]) =>
                if isZero b then a else T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]}
            | ("times", [a, b]) =>
                if isZero a orelse isZero b then B.cnInt (IntInf.fromInt 0)
                else if isOne a then b else if isOne b then a
                else T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]}
            | ("power", [a, b]) =>
                if isZero b then B.cnInt (IntInf.fromInt 1)
                else if isOne b then a
                else T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]}
            | _ => T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = sArgs}
          end
      | other => other
    end

  fun diff {var : string} (root : T.node) : T.node =
    let
      val sn = MathmlContent.toStrict MathmlLimits.defaults root
      val z0 = B.cnInt (IntInf.fromInt 0)
      val z1 = B.cnInt (IntInf.fromInt 1)
      fun d n =
        case n of
          T.Cn _ => z0
        | T.Csymbol _ => z0
        | T.Ci {name, ...} => if name = var then z1 else z0
        | T.Capply {operator = T.Csymbol {name = "plus", ...}, args, ...} =>
            (case args of
               [] => z0
             | [a] => d a
             | a :: rest => List.foldl (fn (x, acc) => B.capply (csym ("arith1", "plus"), [acc, d x])) (d a) rest)
        | T.Capply {operator = T.Csymbol {name = "minus", ...}, args = [a, b], ...} =>
            B.capply (csym ("arith1", "minus"), [d a, d b])
        | T.Capply {operator = T.Csymbol {name = "unary_minus", ...}, args = [a], ...} =>
            B.capply (csym ("arith1", "unary_minus"), [d a])
        | T.Capply {operator = T.Csymbol {name = "times", ...}, args = [a, b], ...} =>
            B.capply (csym ("arith1", "plus"),
              [B.capply (csym ("arith1", "times"), [d a, b]),
               B.capply (csym ("arith1", "times"), [a, d b])])
        | T.Capply {operator = T.Csymbol {name = "divide", ...}, args = [a, b], ...} =>
            B.capply (csym ("arith1", "divide"),
              [B.capply (csym ("arith1", "minus"),
                 [B.capply (csym ("arith1", "times"), [d a, b]),
                  B.capply (csym ("arith1", "times"), [a, d b])]),
               B.capply (csym ("arith1", "power"), [b, B.cnInt (IntInf.fromInt 2)])])
        | T.Capply {operator = T.Csymbol {name = "power", ...}, args = [u, T.Cn {cnType = T.CnInteger, parts = [ks], ...}], ...} =>
            let val k = Option.getOpt (parseSmlIntInf ks, IntInf.fromInt 1)
            in
              B.capply (csym ("arith1", "times"),
                [B.capply (csym ("arith1", "times"), [B.cnInt k, B.capply (csym ("arith1", "power"), [u, B.cnInt (IntInf.- (k, IntInf.fromInt 1))])]),
                 d u])
            end
        | T.Capply {operator = T.Csymbol {name = "sin", ...}, args = [u], ...} =>
            B.capply (csym ("arith1", "times"), [B.capply (csym ("transc1", "cos"), [u]), d u])
        | T.Capply {operator = T.Csymbol {name = "cos", ...}, args = [u], ...} =>
            B.capply (csym ("arith1", "times"), [B.capply (csym ("arith1", "unary_minus"), [B.capply (csym ("transc1", "sin"), [u])]), d u])
        | T.Capply {operator = T.Csymbol {name = "exp", ...}, args = [u], ...} =>
            B.capply (csym ("arith1", "times"), [B.capply (csym ("transc1", "exp"), [u]), d u])
        | T.Capply {operator = T.Csymbol {name = "ln", ...}, args = [u], ...} =>
            B.capply (csym ("arith1", "divide"), [d u, u])
        | T.Semantics {body, ...} => d body
        | _ => fail "symbolic differentiation not supported for this Content MathML form"
    in simplify (d sn) end
end
