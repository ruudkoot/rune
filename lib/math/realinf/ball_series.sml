(* Truncated power series (automatic differentiation jets) and dense polynomials
   over RealBall.t and ComplexBall.t (docs/plans/lib/realinf.md, Section 6 & D8). *)

structure BallSeries :> BALL_SERIES =
struct
  type real_series = RealBall.t vector
  type complex_series = ComplexBall.t vector

  val maxSeriesDegree : int = 65536
  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  fun checkPrec (prec : int) : unit =
    ignore (BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero))

  fun checkOrder (n : int) : unit =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "BallSeries", "truncation order must be non-negative")
    else if Int.> (n, maxSeriesDegree) then
      MathError.raiseError (MathError.Budget, "BallSeries",
        "degree exceeds maxSeriesDegree: " ^ Int.toString n)
    else ()

  fun guardBits (prec : int, n : int) : int =
    let
      val lgP = IntInf.log2 (IntInf.fromInt (Int.max (2, prec)))
      val lgN = IntInf.log2 (IntInf.fromInt (Int.max (2, n)))
    in
      Int.max (32, Int.+ (Int.* (2, Int.+ (lgP, 8)), Int.* (2, lgN)))
    end

  fun workPrec (prec : int, n : int) : int =
    Int.min (BigFloat.maxPrecBits, Int.+ (prec, guardBits (prec, n)))

  type 'a ring_ops = {
    zero : 'a,
    one : 'a,
    indet : 'a,
    fromInt : int -> 'a,
    isZero : 'a -> bool,
    containsZero : 'a -> bool,
    isFinite : 'a -> bool,
    neg : 'a -> 'a,
    add : int -> 'a * 'a -> 'a,
    sub : int -> 'a * 'a -> 'a,
    mul : int -> 'a * 'a -> 'a,
    divide : int -> 'a * 'a -> 'a,
    inv : int -> 'a -> 'a,
    mul2Exp : 'a * IntInf.int -> 'a,
    topExp : 'a -> IntInf.int option,
    sqrt : int -> 'a -> 'a,
    rsqrt : int -> 'a -> 'a,
    elemExp : int -> 'a -> 'a,
    elemLn : int -> 'a -> 'a,
    elemSinCos : int -> 'a -> 'a * 'a,
    elemAtan : int -> 'a -> 'a
  }

  fun realTopExp (x : RealBall.t) : IntInf.int option =
    if not (RealBall.isFinite x) then NONE
    else
      case Mag.toManExp (Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)) of
        NONE => NONE
      | SOME {exp, ...} => SOME exp

  fun complexTopExp (z : ComplexBall.t) : IntInf.int option =
    if not (ComplexBall.isFinite z) then NONE
    else
      case (realTopExp (ComplexBall.re z), realTopExp (ComplexBall.im z)) of
        (NONE, NONE) => NONE
      | (SOME e, NONE) => SOME e
      | (NONE, SOME e) => SOME e
      | (SOME e1, SOME e2) => SOME (IntInf.max (e1, e2))

  val realOps : RealBall.t ring_ops = {
    zero = RealBall.zero,
    one = RealBall.one,
    indet = RealBall.indeterminate,
    fromInt = RealBall.fromInt,
    isZero = RealBall.isZero,
    containsZero = RealBall.containsZero,
    isFinite = RealBall.isFinite,
    neg = RealBall.neg,
    add = RealBall.add,
    sub = RealBall.sub,
    mul = RealBall.mul,
    divide = RealBall.divide,
    inv = RealBall.inv,
    mul2Exp = RealBall.mul2Exp,
    topExp = realTopExp,
    sqrt = RealBall.sqrt,
    rsqrt = RealBall.rsqrt,
    elemExp = RealElem.exp,
    elemLn = RealElem.ln,
    elemSinCos = RealElem.sinCos,
    elemAtan = RealElem.atan
  }

  val complexOps : ComplexBall.t ring_ops = {
    zero = ComplexBall.zero,
    one = ComplexBall.one,
    indet = ComplexBall.indeterminate,
    fromInt = ComplexBall.fromInt,
    isZero = ComplexBall.isZero,
    containsZero = ComplexBall.containsZero,
    isFinite = ComplexBall.isFinite,
    neg = ComplexBall.neg,
    add = ComplexBall.add,
    sub = ComplexBall.sub,
    mul = ComplexBall.mul,
    divide = ComplexBall.divide,
    inv = ComplexBall.inv,
    mul2Exp = ComplexBall.mul2Exp,
    topExp = complexTopExp,
    sqrt = ComplexBall.sqrt,
    rsqrt = ComplexBall.rsqrt,
    elemExp = ComplexElem.exp,
    elemLn = ComplexElem.ln,
    elemSinCos = ComplexElem.sinCos,
    elemAtan = ComplexElem.atan
  }

  (* ---- Generic vector/series primitives ---- *)

  fun emptyVec () : 'a vector = Vector.fromList []

  fun constVec (c : 'a) : 'a vector = Vector.fromList [c]

  fun varVec (ops : 'a ring_ops) (x0 : 'a) : 'a vector = Vector.fromList [x0, #one ops]

  fun coeffVec (ops : 'a ring_ops) (s : 'a vector, k : int) : 'a =
    if Int.< (k, 0) then
      MathError.raiseError (MathError.Domain, "BallSeries.coeff", "coefficient index must be non-negative")
    else if Int.>= (k, Vector.length s) then #zero ops
    else Vector.sub (s, k)

  fun truncateVec (n : int, s : 'a vector) : 'a vector =
    let
      val () = checkOrder n
      val len = Vector.length s
    in
      if Int.>= (n, len) then s
      else Vector.tabulate (n, fn i => Vector.sub (s, i))
    end

  fun padVec (ops : 'a ring_ops) (n : int, s : 'a vector) : 'a vector =
    Vector.tabulate (n, fn i => if Int.< (i, Vector.length s) then Vector.sub (s, i) else #zero ops)

  fun indetVec (ops : 'a ring_ops) (n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #indet ops)

  fun roundVec (ops : 'a ring_ops) (prec : int, s : 'a vector) : 'a vector =
    Vector.map (fn x => #add ops prec (x, #zero ops)) s

  fun addVec (ops : 'a ring_ops) (prec : int) (a : 'a vector, b : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val la = Vector.length a
      val lb = Vector.length b
      val n = Int.max (la, lb)
    in
      Vector.tabulate (n, fn i =>
        if Int.< (i, la) andalso Int.< (i, lb) then
          #add ops prec (Vector.sub (a, i), Vector.sub (b, i))
        else if Int.< (i, la) then
          #add ops prec (Vector.sub (a, i), #zero ops)
        else
          #add ops prec (#zero ops, Vector.sub (b, i)))
    end

  fun subVec (ops : 'a ring_ops) (prec : int) (a : 'a vector, b : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val la = Vector.length a
      val lb = Vector.length b
      val n = Int.max (la, lb)
    in
      Vector.tabulate (n, fn i =>
        if Int.< (i, la) andalso Int.< (i, lb) then
          #sub ops prec (Vector.sub (a, i), Vector.sub (b, i))
        else if Int.< (i, la) then
          #add ops prec (Vector.sub (a, i), #zero ops)
        else
          #neg ops (#add ops prec (Vector.sub (b, i), #zero ops)))
    end

  fun negVec (ops : 'a ring_ops) (a : 'a vector) : 'a vector =
    Vector.map (#neg ops) a

  fun scaleVec (ops : 'a ring_ops) (prec : int) (c : 'a, a : 'a vector) : 'a vector =
    let val () = checkPrec prec
    in Vector.map (fn x => #mul ops prec (c, x)) a end

  fun sliceVec (ops : 'a ring_ops) (s : 'a vector, lo : int, hi : int) : 'a vector =
    if Int.<= (hi, lo) then emptyVec ()
    else Vector.tabulate (Int.- (hi, lo), fn i => coeffVec ops (s, Int.+ (lo, i)))

  fun concatVec (a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      Vector.tabulate (Int.+ (la, lb), fn i =>
        if Int.< (i, la) then Vector.sub (a, i) else Vector.sub (b, Int.- (i, la)))
    end

  (* ---- Schoolbook & scale-safe Karatsuba series multiplication ---- *)

  fun mulSchoolbook (ops : 'a ring_ops) (wp : int, outLen : int, a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Int.min (outLen, Vector.length a)
      val lb = Int.min (outLen, Vector.length b)
      val arr = Array.array (outLen, #zero ops)
      fun outer i =
        if Int.>= (i, la) then ()
        else
          let
            val ai = Vector.sub (a, i)
            val jMax = Int.min (lb, Int.- (outLen, i))
            fun inner j =
              if Int.>= (j, jMax) then ()
              else
                let
                  val k = Int.+ (i, j)
                  val prod = #mul ops wp (ai, Vector.sub (b, j))
                in
                  Array.update (arr, k, #add ops wp (Array.sub (arr, k), prod));
                  inner (Int.+ (j, 1))
                end
          in
            if not (#isZero ops ai) then inner 0 else ();
            outer (Int.+ (i, 1))
          end
    in
      outer 0;
      Vector.tabulate (outLen, fn i => Array.sub (arr, i))
    end

  fun expSpread (ops : 'a ring_ops) (v : 'a vector, len : int) : IntInf.int option =
    let
      fun loop (i, mn, mx) =
        if Int.>= (i, len) then
          (case (mn, mx) of
             (SOME a, SOME b) => SOME (IntInf.- (b, a))
           | _ => SOME z0)
        else
          let val x = Vector.sub (v, i)
          in
            if not (#isFinite ops x) then NONE
            else
              case #topExp ops x of
                NONE => loop (Int.+ (i, 1), mn, mx)
              | SOME e =>
                  let
                    val mn' = case mn of NONE => SOME e | SOME m => SOME (IntInf.min (m, e))
                    val mx' = case mx of NONE => SOME e | SOME m => SOME (IntInf.max (m, e))
                  in
                    loop (Int.+ (i, 1), mn', mx')
                  end
          end
    in
      loop (0, NONE, NONE)
    end

  fun mulKaratsuba (ops : 'a ring_ops) (wp : int, outLen : int, a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Int.min (outLen, Vector.length a)
      val lb = Int.min (outLen, Vector.length b)
    in
      if la = 0 orelse lb = 0 orelse outLen = 0 then emptyVec ()
      else if Int.< (la, 32) orelse Int.< (lb, 32) then
        mulSchoolbook ops (wp, outLen, a, b)
      else
        let
          val m = Int.quot (Int.max (la, lb), 2)
          val a0 = sliceVec ops (a, 0, Int.min (la, m))
          val a1 = sliceVec ops (a, m, la)
          val b0 = sliceVec ops (b, 0, Int.min (lb, m))
          val b1 = sliceVec ops (b, m, lb)
          val z0v = mulKaratsuba ops (wp, outLen, a0, b0)
          val z1Len = Int.max (0, Int.- (outLen, m))
          val z2Len = Int.max (0, Int.- (outLen, Int.* (2, m)))
          val z2v = mulKaratsuba ops (wp, Int.max (z2Len, z1Len), a1, b1)
          val aSum = addVec ops wp (a0, a1)
          val bSum = addVec ops wp (b0, b1)
          val z1Raw = mulKaratsuba ops (wp, z1Len, aSum, bSum)
          val z1v = subVec ops wp (subVec ops wp (z1Raw, truncateVec (z1Len, z0v)),
                                   truncateVec (z1Len, z2v))
          val res = Array.array (outLen, #zero ops)
          fun addInto (src : 'a vector, offset : int) : unit =
            let
              val slen = Int.min (Vector.length src, Int.- (outLen, offset))
              fun loop i =
                if Int.>= (i, slen) then ()
                else
                  let val idx = Int.+ (offset, i)
                  in
                    Array.update (res, idx, #add ops wp (Array.sub (res, idx), Vector.sub (src, i)));
                    loop (Int.+ (i, 1))
                  end
            in
              if Int.> (slen, 0) then loop 0 else ()
            end
        in
          addInto (z0v, 0);
          addInto (z1v, m);
          addInto (z2v, Int.* (2, m));
          Vector.tabulate (outLen, fn i => Array.sub (res, i))
        end
    end

  fun mulCore (ops : 'a ring_ops) (wp : int, n : int, a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Int.min (n, Vector.length a)
      val lb = Int.min (n, Vector.length b)
    in
      if n = 0 orelse la = 0 orelse lb = 0 then emptyVec ()
      else
        let
          val outLen = Int.min (n, Int.- (Int.+ (la, lb), 1))
        in
          if Int.< (la, 32) orelse Int.< (lb, 32) then
            mulSchoolbook ops (wp, outLen, a, b)
          else
            case (expSpread ops (a, la), expSpread ops (b, lb)) of
              (SOME sA, SOME sB) =>
                if IntInf.compare (IntInf.max (sA, sB), IntInf.fromInt 32) <> GREATER then
                  mulKaratsuba ops (wp, outLen, truncateVec (la, a), truncateVec (lb, b))
                else
                  (* Try linear slope rescaling x -> 2^slope * x for decaying series. *)
                  let
                    fun estSlope (v, len) =
                      case (#topExp ops (Vector.sub (v, 0)), #topExp ops (Vector.sub (v, Int.- (len, 1)))) of
                        (SOME e0, SOME eL) =>
                          IntInf.quot (IntInf.- (eL, e0), IntInf.fromInt (Int.max (1, Int.- (len, 1))))
                      | _ => z0
                    val slopeA = estSlope (a, la)
                    val slopeB = estSlope (b, lb)
                    val slope = IntInf.quot (IntInf.+ (slopeA, slopeB), IntInf.fromInt 2)
                    val aSc = Vector.tabulate (la, fn i =>
                                #mul2Exp ops (Vector.sub (a, i), IntInf.* (IntInf.~ slope, IntInf.fromInt i)))
                    val bSc = Vector.tabulate (lb, fn i =>
                                #mul2Exp ops (Vector.sub (b, i), IntInf.* (IntInf.~ slope, IntInf.fromInt i)))
                  in
                    case (expSpread ops (aSc, la), expSpread ops (bSc, lb)) of
                      (SOME sA', SOME sB') =>
                        if IntInf.compare (IntInf.max (sA', sB'), IntInf.fromInt 48) <> GREATER then
                          let
                            val pSc = mulKaratsuba ops (wp, outLen, aSc, bSc)
                          in
                            Vector.tabulate (Vector.length pSc, fn k =>
                              #mul2Exp ops (Vector.sub (pSc, k), IntInf.* (slope, IntInf.fromInt k)))
                          end
                        else
                          mulSchoolbook ops (wp, outLen, a, b)
                    | _ => mulSchoolbook ops (wp, outLen, a, b)
                  end
            | _ => mulSchoolbook ops (wp, outLen, a, b)
        end
    end

  fun mulVec (ops : 'a ring_ops) (prec : int) (n : int, a : 'a vector, b : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
      val wp = workPrec (prec, n)
      val res = mulCore ops (wp, n, a, b)
    in
      roundVec ops (prec, res)
    end

  (* ---- Derivative & Antiderivative ---- *)

  fun derivVec (ops : 'a ring_ops) (prec : int) (a : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val len = Vector.length a
    in
      if Int.<= (len, 1) then emptyVec ()
      else
        Vector.tabulate (Int.- (len, 1), fn k =>
          #mul ops prec (#fromInt ops (Int.+ (k, 1)), Vector.sub (a, Int.+ (k, 1))))
    end

  fun integralVec (ops : 'a ring_ops) (prec : int) (a : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val len = Vector.length a
    in
      if len = 0 then emptyVec ()
      else
        Vector.tabulate (Int.+ (len, 1), fn k =>
          if k = 0 then #zero ops
          else #divide ops prec (Vector.sub (a, Int.- (k, 1)), #fromInt ops k))
    end

  (* ---- High-half Newton Inversion & Division ---- *)

  fun invCore (ops : 'a ring_ops) (wp : int, n : int, a : 'a vector) : 'a vector =
    if n = 0 then emptyVec ()
    else
      let
        val a0 = coeffVec ops (a, 0)
      in
        if #containsZero ops a0 orelse not (#isFinite ops a0) then indetVec ops n
        else
          let
            val g0 = constVec (#inv ops wp a0)
            fun loop (k, g) =
              if Int.>= (k, n) then truncateVec (n, g)
              else
                let
                  val k' = Int.min (n, Int.* (2, k))
                  val ag = mulCore ops (wp, k', a, g)
                  val hi = sliceVec ops (ag, k, k')
                  val delta = negVec ops (mulCore ops (wp, Int.- (k', k), g, hi))
                  val deltaPadded = padVec ops (Int.- (k', k), delta)
                in
                  loop (k', concatVec (g, deltaPadded))
                end
          in
            loop (1, g0)
          end
      end

  fun invVec (ops : 'a ring_ops) (prec : int) (n : int, a : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
      val wp = workPrec (prec, n)
    in
      roundVec ops (prec, invCore ops (wp, n, a))
    end

  fun divideVec (ops : 'a ring_ops) (prec : int) (n : int, a : 'a vector, b : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
    in
      if n = 0 then emptyVec ()
      else
        let
          val b0 = coeffVec ops (b, 0)
        in
          if #containsZero ops b0 orelse not (#isFinite ops b0) then indetVec ops n
          else if Vector.length a = 0 then emptyVec ()
          else
            let
              val wp = workPrec (prec, n)
              val invB = invCore ops (wp, n, b)
              val prod = mulCore ops (wp, n, a, invB)
            in
              roundVec ops (prec, padVec ops (n, prod))
            end
        end
    end

  (* ---- Polynomial Evaluation (Horner & Paterson-Stockmeyer) ---- *)

  fun evalCore (ops : 'a ring_ops) (wp : int, p : 'a vector, x : 'a) : 'a =
    let
      val len = Vector.length p
    in
      if len = 0 then if #isFinite ops x then #zero ops else #indet ops
      else if len = 1 then if #isFinite ops x then Vector.sub (p, 0) else #indet ops
      else if not (#isFinite ops x) then #indet ops
      else if #isZero ops x then Vector.sub (p, 0)
      else if Int.< (len, 16) then
        let
          fun horner (i, acc) =
            if Int.< (i, 0) then acc
            else horner (Int.- (i, 1), #add ops wp (#mul ops wp (acc, x), Vector.sub (p, i)))
        in
          horner (Int.- (len, 2), Vector.sub (p, Int.- (len, 1)))
        end
      else
        let
          val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt len)))
          val numBlocks = Int.quot (Int.+ (len, Int.- (m, 1)), m)
          val xPow = Array.array (Int.+ (m, 1), #one ops)
          fun fill i =
            if Int.> (i, m) then ()
            else
              (Array.update (xPow, i,
                 if i = 1 then x else #mul ops wp (Array.sub (xPow, Int.- (i, 1)), x));
               fill (Int.+ (i, 1)))
          val () = fill 1
          val xm = Array.sub (xPow, m)
          fun evalBlock (b, acc) =
            if Int.< (b, 0) then acc
            else
              let
                val j0 = Int.* (b, m)
                val j1 = Int.min (Int.- (len, 1), Int.+ (j0, Int.- (m, 1)))
                fun sumTerms (j, s) =
                  if Int.> (j, j1) then s
                  else
                    let val term = #mul ops wp (Vector.sub (p, j), Array.sub (xPow, Int.- (j, j0)))
                    in sumTerms (Int.+ (j, 1), #add ops wp (s, term)) end
                val bSum = sumTerms (j0, #zero ops)
                val nextAcc =
                  if b = Int.- (numBlocks, 1) then bSum
                  else #add ops wp (#mul ops wp (acc, xm), bSum)
              in
                evalBlock (Int.- (b, 1), nextAcc)
              end
        in
          evalBlock (Int.- (numBlocks, 1), #zero ops)
        end
    end

  fun evalVec (ops : 'a ring_ops) (prec : int) (p : 'a vector, x : 'a) : 'a =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, Vector.length p)
      val v = evalCore ops (wp, p, x)
    in
      #add ops prec (v, #zero ops)
    end

  fun evalDerivVec (ops : 'a ring_ops) (prec : int) (p : 'a vector, x : 'a) : 'a * 'a =
    let
      val () = checkPrec prec
      val len = Vector.length p
    in
      if len = 0 then
        if #isFinite ops x then (#zero ops, #zero ops) else (#indet ops, #indet ops)
      else if len = 1 then
        if #isFinite ops x then (#add ops prec (Vector.sub (p, 0), #zero ops), #zero ops)
        else (#indet ops, #indet ops)
      else if not (#isFinite ops x) then (#indet ops, #indet ops)
      else
        let
          val wp = workPrec (prec, len)
        in
          if Int.< (len, 32) then
            let
              fun horner (i, v, d) =
                if Int.< (i, 0) then (v, d)
                else
                  let
                    val d' = #add ops wp (#mul ops wp (d, x), v)
                    val v' = #add ops wp (#mul ops wp (v, x), Vector.sub (p, i))
                  in
                    horner (Int.- (i, 1), v', d')
                  end
              val (v, d) = horner (Int.- (len, 2), Vector.sub (p, Int.- (len, 1)), #zero ops)
            in
              (#add ops prec (v, #zero ops), #add ops prec (d, #zero ops))
            end
          else
            let
              val dp = derivVec ops wp p
              val v = evalCore ops (wp, p, x)
              val d = evalCore ops (wp, dp, x)
            in
              (#add ops prec (v, #zero ops), #add ops prec (d, #zero ops))
            end
        end
    end

  (* ---- Composition (Brent-Kung / Horner) & Reversion (Newton) ---- *)

  fun composeCore (ops : 'a ring_ops) (wp : int, n : int, f : 'a vector, g : 'a vector) : 'a vector =
    if n = 0 orelse Vector.length f = 0 then emptyVec ()
    else if Vector.length f = 1 then constVec (Vector.sub (f, 0))
    else
      let
        val gTrunc = truncateVec (n, g)
        val g0 = coeffVec ops (gTrunc, 0)
        val fLen =
          if #isZero ops g0 then Int.min (n, Vector.length f)
          else Vector.length f
      in
        if Vector.length gTrunc = 0 then constVec (Vector.sub (f, 0))
        else if Int.< (fLen, 16) then
          let
            fun horner (i, acc) =
              if Int.< (i, 0) then padVec ops (n, acc)
              else
                let
                  val prod = mulCore ops (wp, n, acc, gTrunc)
                  val sum = addVec ops wp (constVec (Vector.sub (f, i)), prod)
                in
                  horner (Int.- (i, 1), sum)
                end
          in
            horner (Int.- (fLen, 2), constVec (Vector.sub (f, Int.- (fLen, 1))))
          end
        else
          let
            val m = Int.max (2, Real.ceil (Math.sqrt (Real.fromInt fLen)))
            val numBlocks = Int.quot (Int.+ (fLen, Int.- (m, 1)), m)
            val gPow = Array.array (Int.+ (m, 1), constVec (#one ops))
            fun fill i =
              if Int.> (i, m) then ()
              else
                (Array.update (gPow, i,
                   if i = 1 then gTrunc
                   else mulCore ops (wp, n, Array.sub (gPow, Int.- (i, 1)), gTrunc));
                 fill (Int.+ (i, 1)))
            val () = fill 1
            val gm = Array.sub (gPow, m)
            fun evalBlock (b, acc) =
              if Int.< (b, 0) then padVec ops (n, acc)
              else
                let
                  val j0 = Int.* (b, m)
                  val j1 = Int.min (Int.- (fLen, 1), Int.+ (j0, Int.- (m, 1)))
                  fun sumTerms (j, s) =
                    if Int.> (j, j1) then s
                    else
                      let
                        val term = scaleVec ops wp (Vector.sub (f, j), Array.sub (gPow, Int.- (j, j0)))
                      in
                        sumTerms (Int.+ (j, 1), addVec ops wp (s, term))
                      end
                  val bSum = sumTerms (j0, emptyVec ())
                  val nextAcc =
                    if b = Int.- (numBlocks, 1) then bSum
                    else addVec ops wp (mulCore ops (wp, n, acc, gm), bSum)
                in
                  evalBlock (Int.- (b, 1), nextAcc)
                end
          in
            evalBlock (Int.- (numBlocks, 1), emptyVec ())
          end
      end

  fun composeVec (ops : 'a ring_ops) (prec : int) (n : int, f : 'a vector, g : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
      val wp = workPrec (prec, Int.max (n, Vector.length f))
    in
      roundVec ops (prec, composeCore ops (wp, n, f, g))
    end

  fun revertVec (ops : 'a ring_ops) (prec : int) (n : int, f : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
    in
      if n = 0 then emptyVec ()
      else
        let
          val f0 = coeffVec ops (f, 0)
          val f1 = coeffVec ops (f, 1)
        in
          if not (#isZero ops f0) orelse #containsZero ops f1 orelse
             not (#isFinite ops f1) then
            indetVec ops n
          else if n = 1 then
            constVec (#zero ops)
          else if n = 2 then
            Vector.fromList [#zero ops, #inv ops prec f1]
          else
            let
              val wp = workPrec (prec, n)
              val r0 = Vector.fromList [#zero ops, #inv ops wp f1]
              val xPoly = Vector.fromList [#zero ops, #one ops]
              val df = derivVec ops wp (truncateVec (n, f))
              fun loop (k, r) =
                if Int.>= (k, n) then truncateVec (n, r)
                else
                  let
                    val k' = Int.min (n, Int.* (2, k))
                    val fr = composeCore ops (wp, k', truncateVec (k', f), r)
                    val diff = subVec ops wp (fr, xPoly)
                    val hi = sliceVec ops (diff, k, k')
                    val dfr = composeCore ops (wp, Int.- (k', k), truncateVec (Int.- (k', k), df), r)
                    val invDfr = invCore ops (wp, Int.- (k', k), dfr)
                    val delta = negVec ops (mulCore ops (wp, Int.- (k', k), hi, invDfr))
                    val deltaPadded = padVec ops (Int.- (k', k), delta)
                  in
                    loop (k', concatVec (r, deltaPadded))
                  end
              val res = loop (2, r0)
            in
              roundVec ops (prec, res)
            end
        end
    end

  (* ---- Sqrt, Ln, Exp, SinCos, Atan ---- *)

  fun sqrtCore (ops : 'a ring_ops) (wp : int, n : int, a : 'a vector) : 'a vector =
    if n = 0 then emptyVec ()
    else
      let
        val a0 = coeffVec ops (a, 0)
      in
        if #isZero ops a0 then
          (* Check for leading exact zeros x^(2m) * u(x) up to degree 2n - 1. *)
          let
            val aLen = Vector.length a
            val scanLim = Int.min (aLen, Int.* (2, n))
            fun findFirst i =
              if Int.>= (i, scanLim) then NONE
              else if #isZero ops (Vector.sub (a, i)) then findFirst (Int.+ (i, 1))
              else SOME i
          in
            case findFirst 0 of
              NONE => Vector.tabulate (n, fn _ => #zero ops)
            | SOME k =>
                let
                  val ak = Vector.sub (a, k)
                in
                  if Int.rem (k, 2) = 1 orelse
                     #containsZero ops ak orelse
                     not (#isFinite ops ak) orelse
                     not (#isFinite ops (#rsqrt ops wp ak)) then
                    indetVec ops n
                  else
                    let
                      val m = Int.quot (k, 2)
                      val remN = Int.- (n, m)
                      val shifted = sliceVec ops (a, k, Int.min (aLen, Int.+ (k, remN)))
                      val subRoot = sqrtCore ops (wp, remN, shifted)
                    in
                      if Vector.length subRoot > 0 andalso not (#isFinite ops (Vector.sub (subRoot, 0))) then
                        indetVec ops n
                      else
                        Vector.tabulate (n, fn i =>
                          if Int.< (i, m) then #zero ops else coeffVec ops (subRoot, Int.- (i, m)))
                    end
                end
          end
        else if #containsZero ops a0 orelse not (#isFinite ops a0) then
          indetVec ops n
        else if n = 1 then
          constVec (#sqrt ops wp a0)
        else
          let
            val r0v = #rsqrt ops wp a0
          in
            if not (#isFinite ops r0v) then indetVec ops n
            else
              let
                val r0 = constVec r0v
                fun loop (k, r) =
                  if Int.>= (k, n) then truncateVec (n, r)
                  else
                    let
                      val k' = Int.min (n, Int.* (2, k))
                      val r2 = mulCore ops (wp, k', r, r)
                      val ar2 = mulCore ops (wp, k', a, r2)
                      val hi = sliceVec ops (ar2, k, k')
                      val halfNeg = scaleVec ops wp (#neg ops (#mul2Exp ops (#one ops, IntInf.~ z1)),
                                      mulCore ops (wp, Int.- (k', k), r, hi))
                      val deltaPadded = padVec ops (Int.- (k', k), halfNeg)
                    in
                      loop (k', concatVec (r, deltaPadded))
                    end
                val rInv = loop (1, r0)
                val prod = padVec ops (n, mulCore ops (wp, n, a, rInv))
                val s0 = #sqrt ops wp a0
              in
                Vector.tabulate (n, fn i => if i = 0 then s0 else Vector.sub (prod, i))
              end
          end
      end

  fun sqrtVec (ops : 'a ring_ops) (prec : int) (n : int, a : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
      val wp = workPrec (prec, n)
      val res = sqrtCore ops (wp, n, a)
    in
      roundVec ops (prec, res)
    end

  fun lnCore (ops : 'a ring_ops) (wp : int, n : int, a : 'a vector) : 'a vector =
    if n = 0 then emptyVec ()
    else
      let
        val a0 = coeffVec ops (a, 0)
        val ln0 = #elemLn ops wp a0
      in
        if not (#isFinite ops ln0) then indetVec ops n
        else if n = 1 then constVec ln0
        else
          let
            val aTrunc = truncateVec (n, a)
            val da = derivVec ops wp aTrunc
            val invA = invCore ops (wp, Int.- (n, 1), aTrunc)
            val q = padVec ops (Int.- (n, 1), mulCore ops (wp, Int.- (n, 1), da, invA))
            val intQ = integralVec ops wp q
          in
            Vector.tabulate (n, fn i => if i = 0 then ln0 else coeffVec ops (intQ, i))
          end
      end

  fun lnVec (ops : 'a ring_ops) (prec : int) (n : int, a : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
      val wp = workPrec (prec, n)
    in
      roundVec ops (prec, lnCore ops (wp, n, a))
    end

  (* Compute exp(a_tilde) mod x^n where a_tilde(0) = 0. *)
  fun expZeroConstCore (ops : 'a ring_ops) (wp : int, n : int, aTilde : 'a vector) : 'a vector =
    if n = 0 then emptyVec ()
    else if n = 1 then constVec (#one ops)
    else
      let
        val nDirect = Int.min (n, 64)
        val arr = Array.array (nDirect, #zero ops)
        val () = Array.update (arr, 0, #one ops)
        val aTrunc = truncateVec (n, aTilde)
        val aLen = Vector.length aTrunc
        (* k * f_k = sum_{j=1}^min(k, aLen-1) j * a_j * f_{k-j} *)
        fun fillDirect k =
          if Int.>= (k, nDirect) then ()
          else
            let
              val jMax = Int.min (k, Int.- (aLen, 1))
              fun sumJ (j, acc) =
                if Int.> (j, jMax) then acc
                else
                  let
                    val aj = Vector.sub (aTrunc, j)
                    val term =
                      if #isZero ops aj then #zero ops
                      else #mul ops wp (#mul ops wp (#fromInt ops j, aj),
                                       Array.sub (arr, Int.- (k, j)))
                  in
                    sumJ (Int.+ (j, 1), #add ops wp (acc, term))
                  end
              val s = sumJ (1, #zero ops)
            in
              Array.update (arr, k, #divide ops wp (s, #fromInt ops k));
              fillDirect (Int.+ (k, 1))
            end
        val () = fillDirect 1
        val f0 = Vector.tabulate (nDirect, fn i => Array.sub (arr, i))
        fun newton (k, f) =
          if Int.>= (k, n) then truncateVec (n, f)
          else
            let
              val k' = Int.min (n, Int.* (2, k))
              val lnF = lnCore ops (wp, k', f)
              val diff = subVec ops wp (truncateVec (k', aTrunc), lnF)
              val hi = sliceVec ops (diff, k, k')
              val delta = padVec ops (Int.- (k', k), mulCore ops (wp, Int.- (k', k), f, hi))
            in
              newton (k', concatVec (f, delta))
            end
      in
        newton (nDirect, f0)
      end

  fun expVec (ops : 'a ring_ops) (prec : int) (n : int, a : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
    in
      if n = 0 then emptyVec ()
      else
        let
          val wp = workPrec (prec, n)
          val a0 = coeffVec ops (a, 0)
          val e0 = #elemExp ops prec a0
        in
          if not (#isFinite ops e0) then indetVec ops n
          else if n = 1 then constVec e0
          else
            let
              val aTilde = Vector.tabulate (Int.min (n, Vector.length a), fn i =>
                             if i = 0 then #zero ops else Vector.sub (a, i))
              val f = expZeroConstCore ops (wp, n, aTilde)
              val scaled = scaleVec ops prec (#elemExp ops wp a0, f)
            in
              Vector.tabulate (n, fn i => if i = 0 then e0 else Vector.sub (scaled, i))
            end
        end
    end

  (* Direct coupled recurrence for (sin(aTilde), cos(aTilde)) mod x^n with aTilde(0) = 0. *)
  fun sinCosZeroConstRec (ops : 'a ring_ops) (wp : int, n : int, aTilde : 'a vector) : 'a vector * 'a vector =
    let
      val sArr = Array.array (n, #zero ops)
      val cArr = Array.array (n, #zero ops)
      val () = Array.update (cArr, 0, #one ops)
      val aLen = Vector.length aTilde
      fun fill k =
        if Int.>= (k, n) then ()
        else
          let
            val jMax = Int.min (k, Int.- (aLen, 1))
            fun sumJ (j, accS, accC) =
              if Int.> (j, jMax) then (accS, accC)
              else
                let
                  val aj = Vector.sub (aTilde, j)
                in
                  if #isZero ops aj then sumJ (Int.+ (j, 1), accS, accC)
                  else
                    let
                      val jaj = #mul ops wp (#fromInt ops j, aj)
                      val ts = #mul ops wp (jaj, Array.sub (cArr, Int.- (k, j)))
                      val tc = #mul ops wp (jaj, Array.sub (sArr, Int.- (k, j)))
                    in
                      sumJ (Int.+ (j, 1), #add ops wp (accS, ts), #sub ops wp (accC, tc))
                    end
                end
            val (ss, cc) = sumJ (1, #zero ops, #zero ops)
            val kB = #fromInt ops k
          in
            Array.update (sArr, k, #divide ops wp (ss, kB));
            Array.update (cArr, k, #divide ops wp (cc, kB));
            fill (Int.+ (k, 1))
          end
    in
      fill 1;
      (Vector.tabulate (n, fn i => Array.sub (sArr, i)),
       Vector.tabulate (n, fn i => Array.sub (cArr, i)))
    end

  fun sinCosReal (prec : int) (n : int, a : real_series) : real_series * real_series =
    let
      val () = checkPrec prec
      val () = checkOrder n
    in
      if n = 0 then (emptyVec (), emptyVec ())
      else
        let
          val a0 = coeffVec realOps (a, 0)
          val (s0, c0) = RealElem.sinCos prec a0
        in
          if not (RealBall.isFinite s0) orelse not (RealBall.isFinite c0) then
            (indetVec realOps n, indetVec realOps n)
          else if n = 1 then
            (constVec s0, constVec c0)
          else
            let
              val wp = workPrec (prec, n)
              val aTilde = Vector.tabulate (Int.min (n, Vector.length a), fn i =>
                             if i = 0 then RealBall.zero else Vector.sub (a, i))
              val (sTilde, cTilde) =
                if Int.<= (n, 64) then sinCosZeroConstRec realOps (wp, n, aTilde)
                else
                  let
                    val ia = Vector.map (fn r => ComplexBall.rect (RealBall.zero, r)) aTilde
                    val eia = expZeroConstCore complexOps (wp, n, ia)
                  in
                    (Vector.map ComplexBall.im eia, Vector.map ComplexBall.re eia)
                  end
              val (sw0, cw0) = RealElem.sinCos wp a0
              val sinOut =
                addVec realOps prec (scaleVec realOps wp (sw0, cTilde), scaleVec realOps wp (cw0, sTilde))
              val cosOut =
                subVec realOps prec (scaleVec realOps wp (cw0, cTilde), scaleVec realOps wp (sw0, sTilde))
            in
              (Vector.tabulate (n, fn i => if i = 0 then s0 else Vector.sub (sinOut, i)),
               Vector.tabulate (n, fn i => if i = 0 then c0 else Vector.sub (cosOut, i)))
            end
        end
    end

  fun sinCosComplex (prec : int) (n : int, a : complex_series) : complex_series * complex_series =
    let
      val () = checkPrec prec
      val () = checkOrder n
    in
      if n = 0 then (emptyVec (), emptyVec ())
      else
        let
          val a0 = coeffVec complexOps (a, 0)
          val (s0, c0) = ComplexElem.sinCos prec a0
        in
          if not (ComplexBall.isFinite s0) orelse not (ComplexBall.isFinite c0) then
            (indetVec complexOps n, indetVec complexOps n)
          else if n = 1 then
            (constVec s0, constVec c0)
          else
            let
              val wp = workPrec (prec, n)
              val aTilde = Vector.tabulate (Int.min (n, Vector.length a), fn i =>
                             if i = 0 then ComplexBall.zero else Vector.sub (a, i))
              val (sTilde, cTilde) =
                if Int.<= (n, 64) then sinCosZeroConstRec complexOps (wp, n, aTilde)
                else
                  let
                    val ia = Vector.map ComplexBall.mulI aTilde
                    val ep = expZeroConstCore complexOps (wp, n, ia)
                    val em = invCore complexOps (wp, n, ep)
                    val cT = Vector.map (fn x => ComplexBall.mul2Exp (x, IntInf.~ z1)) (addVec complexOps wp (ep, em))
                    val sT = Vector.map (fn x => ComplexBall.divI (ComplexBall.mul2Exp (x, IntInf.~ z1)))
                               (subVec complexOps wp (ep, em))
                  in
                    (sT, cT)
                  end
              val (sw0, cw0) = ComplexElem.sinCos wp a0
              val sinOut =
                addVec complexOps prec (scaleVec complexOps wp (sw0, cTilde), scaleVec complexOps wp (cw0, sTilde))
              val cosOut =
                subVec complexOps prec (scaleVec complexOps wp (cw0, cTilde), scaleVec complexOps wp (sw0, sTilde))
            in
              (Vector.tabulate (n, fn i => if i = 0 then s0 else Vector.sub (sinOut, i)),
               Vector.tabulate (n, fn i => if i = 0 then c0 else Vector.sub (cosOut, i)))
            end
        end
    end

  fun atanVec (ops : 'a ring_ops) (prec : int) (n : int, a : 'a vector) : 'a vector =
    let
      val () = checkPrec prec
      val () = checkOrder n
    in
      if n = 0 then emptyVec ()
      else
        let
          val a0 = coeffVec ops (a, 0)
          val at0 = #elemAtan ops prec a0
        in
          if not (#isFinite ops at0) then indetVec ops n
          else if n = 1 then constVec at0
          else
            let
              val wp = workPrec (prec, n)
              val aTrunc = truncateVec (n, a)
              val a2 = mulCore ops (wp, Int.- (n, 1), aTrunc, aTrunc)
              val den = addVec ops wp (constVec (#one ops), a2)
            in
              if #containsZero ops (coeffVec ops (den, 0)) then indetVec ops n
              else
                let
                  val da = derivVec ops wp aTrunc
                  val invDen = invCore ops (wp, Int.- (n, 1), den)
                  val q = padVec ops (Int.- (n, 1), mulCore ops (wp, Int.- (n, 1), da, invDen))
                  val intQ = integralVec ops prec q
                in
                  Vector.tabulate (n, fn i => if i = 0 then at0 else coeffVec ops (intQ, i))
                end
            end
        end
    end

  (* ---- Exported real series operations ---- *)

  val realZero : real_series = emptyVec ()
  fun realConst (c : RealBall.t) : real_series = constVec c
  fun realVar (x0 : RealBall.t) : real_series = varVec realOps x0
  fun realFromList (cs : RealBall.t list) : real_series = Vector.fromList cs
  fun realToList (s : real_series) : RealBall.t list = Vector.foldr (op ::) [] s
  fun realLength (s : real_series) : int = Vector.length s
  fun realCoeff (sk : real_series * int) : RealBall.t = coeffVec realOps sk
  fun realTruncate (ns : int * real_series) : real_series = truncateVec ns
  fun realAdd (prec : int) (ab : real_series * real_series) : real_series = addVec realOps prec ab
  fun realSub (prec : int) (ab : real_series * real_series) : real_series = subVec realOps prec ab
  fun realNeg (a : real_series) : real_series = negVec realOps a
  fun realScale (prec : int) (ca : RealBall.t * real_series) : real_series = scaleVec realOps prec ca
  fun realMul (prec : int) (nab : int * real_series * real_series) : real_series = mulVec realOps prec nab
  fun realInv (prec : int) (na : int * real_series) : real_series = invVec realOps prec na
  fun realDivide (prec : int) (nab : int * real_series * real_series) : real_series = divideVec realOps prec nab
  fun realDeriv (prec : int) (a : real_series) : real_series = derivVec realOps prec a
  fun realIntegral (prec : int) (a : real_series) : real_series = integralVec realOps prec a
  fun realCompose (prec : int) (nfg : int * real_series * real_series) : real_series = composeVec realOps prec nfg
  fun realRevert (prec : int) (nf : int * real_series) : real_series = revertVec realOps prec nf
  fun realSqrt (prec : int) (na : int * real_series) : real_series = sqrtVec realOps prec na
  fun realExp (prec : int) (na : int * real_series) : real_series = expVec realOps prec na
  fun realLn (prec : int) (na : int * real_series) : real_series = lnVec realOps prec na
  fun realSinCos (prec : int) (na : int * real_series) : real_series * real_series = sinCosReal prec na
  fun realAtan (prec : int) (na : int * real_series) : real_series = atanVec realOps prec na
  fun realEval (prec : int) (px : real_series * RealBall.t) : RealBall.t = evalVec realOps prec px
  fun realEvalDeriv (prec : int) (px : real_series * RealBall.t) : RealBall.t * RealBall.t =
    evalDerivVec realOps prec px

  (* ---- Exported complex series operations ---- *)

  val complexZero : complex_series = emptyVec ()
  fun complexConst (c : ComplexBall.t) : complex_series = constVec c
  fun complexVar (z0 : ComplexBall.t) : complex_series = varVec complexOps z0
  fun complexFromList (cs : ComplexBall.t list) : complex_series = Vector.fromList cs
  fun complexToList (s : complex_series) : ComplexBall.t list = Vector.foldr (op ::) [] s
  fun complexLength (s : complex_series) : int = Vector.length s
  fun complexCoeff (sk : complex_series * int) : ComplexBall.t = coeffVec complexOps sk
  fun complexTruncate (ns : int * complex_series) : complex_series = truncateVec ns
  fun complexAdd (prec : int) (ab : complex_series * complex_series) : complex_series = addVec complexOps prec ab
  fun complexSub (prec : int) (ab : complex_series * complex_series) : complex_series = subVec complexOps prec ab
  fun complexNeg (a : complex_series) : complex_series = negVec complexOps a
  fun complexScale (prec : int) (ca : ComplexBall.t * complex_series) : complex_series = scaleVec complexOps prec ca
  fun complexMul (prec : int) (nab : int * complex_series * complex_series) : complex_series = mulVec complexOps prec nab
  fun complexInv (prec : int) (na : int * complex_series) : complex_series = invVec complexOps prec na
  fun complexDivide (prec : int) (nab : int * complex_series * complex_series) : complex_series =
    divideVec complexOps prec nab
  fun complexDeriv (prec : int) (a : complex_series) : complex_series = derivVec complexOps prec a
  fun complexIntegral (prec : int) (a : complex_series) : complex_series = integralVec complexOps prec a
  fun complexCompose (prec : int) (nfg : int * complex_series * complex_series) : complex_series =
    composeVec complexOps prec nfg
  fun complexRevert (prec : int) (nf : int * complex_series) : complex_series = revertVec complexOps prec nf
  fun complexSqrt (prec : int) (na : int * complex_series) : complex_series = sqrtVec complexOps prec na
  fun complexExp (prec : int) (na : int * complex_series) : complex_series = expVec complexOps prec na
  fun complexLn (prec : int) (na : int * complex_series) : complex_series = lnVec complexOps prec na
  fun complexSinCos (prec : int) (na : int * complex_series) : complex_series * complex_series = sinCosComplex prec na
  fun complexAtan (prec : int) (na : int * complex_series) : complex_series = atanVec complexOps prec na
  fun complexEval (prec : int) (pz : complex_series * ComplexBall.t) : ComplexBall.t = evalVec complexOps prec pz
  fun complexEvalDeriv (prec : int) (pz : complex_series * ComplexBall.t) : ComplexBall.t * ComplexBall.t =
    evalDerivVec complexOps prec pz
end
