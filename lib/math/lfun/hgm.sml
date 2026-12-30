(* Hypergeometric motives (`hgm*`): cyclotomic/gamma/alpha parameter
   representations, trace formulas, Euler factors, enumeration by degree,
   twists, and L-function construction (`lfunhgm`).

   Implements: HGM *)

structure Hgm :> HGM =
struct
  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z3 : IntInf.int = IntInf.fromInt 3

  val maxCoefsN : int = 2000000
  val maxTracePf : IntInf.int = IntInf.fromInt 2000000
  val maxCompuCells : IntInf.int = IntInf.fromInt 4000000
  val maxInitIndex : int = 10000
  val maxInitDeg : int = 2048
  val maxByDegree : int = 10
  val maxWeilCombos : int = 50000

  type t = {
    valArr : Rational.t vector,
    vbeArr : Rational.t vector,
    valNum : int vector,
    valDen : int vector,
    vbeNum : int vector,
    vbeDen : int vector,
    cycloA : int vector,
    cycloB : int vector,
    vpolga : (int * int) list,
    vpolgaArr : int vector,
    mConst : Rational.t,
    bad : IntInf.int,
    hodge : int vector,
    tt : int,
    deg : int,
    wt : int,
    offmpol : int,
    signpar : IntInf.int,
    u : IntInf.int,
    u0 : IntInf.int,
    swap : bool,
    twistDisc : IntInf.int
  }

  (* ---- Integer, rational, and modular helpers ---- *)

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, Int.rem (x, y))
    in
      go (Int.abs a, Int.abs b)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = z0 then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = z0 orelse b = z0 then z0
    else IntInf.quot (IntInf.abs (IntInf.* (a, b)), gcdInf (a, b))

  fun powIntInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (_, 0, acc) = acc
        | go (x, k, acc) =
            let
              val acc' = if Int.rem (k, 2) = 1 then IntInf.* (acc, x) else acc
              val k' = Int.quot (k, 2)
            in
              if k' = 0 then acc' else go (IntInf.* (x, x), k', acc')
            end
    in
      if e < 0 then MathError.raiseError (MathError.Domain, "Hgm.powIntInf", "negative exponent")
      else go (b, e, z1)
    end

  fun powModInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun loop (x, k, acc) =
        if k = z0 then acc
        else
          let
            val acc' = if IntInf.rem (k, z2) = z1 then IntInf.mod (IntInf.* (acc, x), m) else acc
            val k' = IntInf.quot (k, z2)
          in
            if k' = z0 then acc'
            else loop (IntInf.mod (IntInf.* (x, x), m), k', acc')
          end
    in
      if IntInf.< (e, z0) then
        MathError.raiseError (MathError.Domain, "Hgm.powModInf", "negative exponent")
      else if m = z1 then z0
      else loop (IntInf.mod (b, m), e, z1)
    end

  fun invModInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun egcd (r0, r1, t0, t1) =
        if r1 = z0 then (r0, t0)
        else
          let
            val q = IntInf.quot (r0, r1)
          in
            egcd (r1, IntInf.rem (r0, r1), t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val a0 = IntInf.mod (a, m)
      val (g, t) = egcd (m, a0, z0, z1)
    in
      if g <> z1 then
        MathError.raiseError (MathError.Domain, "Hgm.invModInf", "element not invertible modulo m")
      else IntInf.mod (t, m)
    end

  fun powRat (r : Rational.t, e : int) : Rational.t =
    if e >= 0 then Rational.pow (r, e)
    else Rational.inv (Rational.pow (r, Int.~ e))

  fun ratModInf (r : Rational.t, m : IntInf.int) : IntInf.int =
    let
      val n = Rational.num r
      val d = Rational.den r
    in
      IntInf.mod (IntInf.* (IntInf.mod (n, m), invModInf (d, m)), m)
    end

  fun valuation (a : IntInf.int, p : IntInf.int) : int * IntInf.int =
    case MathBits.valuation (a, p) of
      SOME vp => vp
    | NONE => MathError.raiseError (MathError.Domain, "Hgm.valuation", "zero value")

  fun ratVal (r : Rational.t, p : IntInf.int) : int * Rational.t =
    if Rational.isZero r then (0, Rational.zero)
    else
      let
        val (vn, n0) = valuation (Rational.num r, p)
        val (vd, d0) = valuation (Rational.den r, p)
      in
        (Int.- (vn, vd), Rational.make (n0, d0))
      end

  fun ratIsOne (r : Rational.t) : bool =
    Rational.num r = z1 andalso Rational.den r = z1

  fun centerMod (x : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val x0 = IntInf.mod (x, m)
    in
      if IntInf.> (IntInf.* (z2, x0), m) then IntInf.- (x0, m) else x0
    end

  fun ceilDiv (a : int, b : int) : int =
    Int.quot (Int.+ (a, Int.- (b, 1)), b)

  fun sortByCmp (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmp (x, y) = GREATER then y :: merge (x :: xs', ys')
            else x :: merge (xs', y :: ys')
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let
              val (l, r) = split (ys, [], [])
            in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  fun divisorsSmall (n : int) : int list =
    let
      fun go (d, acc) =
        if d > n then List.rev acc
        else if Int.rem (n, d) = 0 then go (Int.+ (d, 1), d :: acc)
        else go (Int.+ (d, 1), acc)
    in
      go (1, [])
    end

  fun moebiusSmall (n : int) : int = ArithFn.moebius (IntInf.fromInt n)

  fun eulerPhiSmall (n : int) : int =
    IntInf.toInt (ArithFn.eulerPhi (IntInf.fromInt n))

  fun ordMod (a : IntInf.int, m : IntInf.int) : int =
    let
      val a0 = IntInf.mod (a, m)
      val phi = IntInf.toInt (ArithFn.eulerPhi m)
      val divs = sortByCmp Int.compare (divisorsSmall phi)
      fun find [] = phi
        | find (d :: ds) =
            if powModInf (a0, IntInf.fromInt d, m) = z1 then d else find ds
    in
      if m = z1 then 1 else find divs
    end

  (* ---- p-adic arithmetic (relative precision model matching PARI t_PADIC) ---- *)

  type padic = {
    p : IntInf.int,
    prec : int,
    vp : int,
    u : IntInf.int
  }

  fun padicZero (p : IntInf.int, absprec : int) : padic =
    {p = p, prec = 0, vp = absprec, u = z0}

  fun padicFromRat (r : Rational.t, p : IntInf.int, prec : int) : padic =
    if Rational.isZero r then padicZero (p, prec)
    else
      let
        val (v, r0) = ratVal (r, p)
        val m = powIntInf (p, prec)
        val u = ratModInf (r0, m)
      in
        {p = p, prec = prec, vp = v, u = u}
      end

  fun padicFromInt (x : IntInf.int, p : IntInf.int, prec : int) : padic =
    padicFromRat (Rational.fromIntInf x, p, prec)

  fun padicTrunc (a : padic, newPrec : int) : padic =
    if #u a = z0 then a
    else if Int.<= (#prec a, newPrec) then a
    else
      let
        val m = powIntInf (#p a, newPrec)
      in
        {p = #p a, prec = newPrec, vp = #vp a, u = IntInf.mod (#u a, m)}
      end

  fun padicNeg (a : padic) : padic =
    if #u a = z0 then a
    else
      let
        val m = powIntInf (#p a, #prec a)
      in
        {p = #p a, prec = #prec a, vp = #vp a, u = IntInf.- (m, #u a)}
      end

  fun padicAdd (a : padic, b : padic) : padic =
    let
      val p = #p a
    in
      if #u a = z0 andalso #u b = z0 then
        padicZero (p, Int.min (#vp a, #vp b))
      else if #u a = z0 then
        let
          val absB = Int.+ (#vp b, #prec b)
        in
          if Int.<= (#vp a, #vp b) then padicZero (p, #vp a)
          else padicTrunc (b, Int.- (Int.min (absB, #vp a), #vp b))
        end
      else if #u b = z0 then
        let
          val absA = Int.+ (#vp a, #prec a)
        in
          if Int.<= (#vp b, #vp a) then padicZero (p, #vp b)
          else padicTrunc (a, Int.- (Int.min (absA, #vp b), #vp a))
        end
      else
        let
          val (x, y) = if Int.<= (#vp a, #vp b) then (a, b) else (b, a)
          val absR = Int.min (Int.+ (#vp x, #prec x), Int.+ (#vp y, #prec y))
          val diff = Int.- (#vp y, #vp x)
          val rel = Int.- (absR, #vp x)
        in
          if Int.<= (rel, 0) then padicZero (p, absR)
          else if Int.>= (diff, rel) then padicTrunc (x, rel)
          else
            let
              val m = powIntInf (p, rel)
              val s = IntInf.mod (IntInf.+ (#u x, IntInf.* (#u y, powIntInf (p, diff))), m)
            in
              if s = z0 then padicZero (p, absR)
              else
                let
                  val (v, s0) = valuation (s, p)
                  val vp' = Int.+ (#vp x, v)
                  val prec' = Int.- (absR, vp')
                  val m' = powIntInf (p, prec')
                in
                  {p = p, prec = prec', vp = vp', u = IntInf.mod (s0, m')}
                end
            end
        end
    end

  fun padicSub (a : padic, b : padic) : padic =
    padicAdd (a, padicNeg b)

  fun padicMul (a : padic, b : padic) : padic =
    let
      val p = #p a
    in
      if #u a = z0 andalso #u b = z0 then
        padicZero (p, Int.+ (#vp a, #vp b))
      else if #u a = z0 then
        padicZero (p, Int.+ (#vp a, #vp b))
      else if #u b = z0 then
        padicZero (p, Int.+ (#vp a, #vp b))
      else
        let
          val prec' = Int.min (#prec a, #prec b)
          val m = powIntInf (p, prec')
        in
          {p = p, prec = prec', vp = Int.+ (#vp a, #vp b),
           u = IntInf.mod (IntInf.* (#u a, #u b), m)}
        end
    end

  fun padicInv (a : padic) : padic =
    if #u a = z0 then
      MathError.raiseError (MathError.Domain, "Hgm.padicInv", "division by p-adic zero")
    else
      let
        val m = powIntInf (#p a, #prec a)
      in
        {p = #p a, prec = #prec a, vp = Int.~ (#vp a), u = invModInf (#u a, m)}
      end

  fun padicDiv (a : padic, b : padic) : padic =
    padicMul (a, padicInv b)

  fun padicDivInt (a : padic, n : IntInf.int) : padic =
    if n = z0 then
      MathError.raiseError (MathError.Domain, "Hgm.padicDivInt", "division by zero")
    else
      let
        val p = #p a
        val (v, n0) = valuation (n, p)
      in
        if #u a = z0 then padicZero (p, Int.- (#vp a, v))
        else
          let
            val m = powIntInf (p, #prec a)
            val u' = IntInf.mod (IntInf.* (#u a, invModInf (n0, m)), m)
          in
            {p = p, prec = #prec a, vp = Int.- (#vp a, v), u = u'}
          end
      end

  fun padicPow (a : padic, e : int) : padic =
    if e = 0 then padicFromInt (z1, #p a, #prec a)
    else if e < 0 then padicInv (padicPow (a, Int.~ e))
    else if #u a = z0 then padicZero (#p a, Int.* (#vp a, e))
    else
      let
        val m = powIntInf (#p a, #prec a)
        val u' = powModInf (#u a, IntInf.fromInt e, m)
      in
        {p = #p a, prec = #prec a, vp = Int.* (#vp a, e), u = u'}
      end

  fun padicPowInf (a : padic, e : IntInf.int) : padic =
    if e = z0 then padicFromInt (z1, #p a, #prec a)
    else if IntInf.< (e, z0) then padicInv (padicPowInf (a, IntInf.~ e))
    else if #u a = z0 then
      if #vp a = 0 then padicZero (#p a, 0)
      else padicZero (#p a, IntInf.toInt (IntInf.* (IntInf.fromInt (#vp a), e)))
    else
      let
        val m = powIntInf (#p a, #prec a)
        val u' = powModInf (#u a, e, m)
        val vpNew = if #vp a = 0 then 0 else IntInf.toInt (IntInf.* (IntInf.fromInt (#vp a), e))
      in
        {p = #p a, prec = #prec a, vp = vpNew, u = u'}
      end

  fun padicShiftVp (a : padic, delta : int) : padic =
    {p = #p a, prec = #prec a, vp = Int.+ (#vp a, delta), u = #u a}

  fun padicSetVp (a : padic, newVp : int) : padic =
    {p = #p a, prec = #prec a, vp = newVp, u = #u a}

  fun padicTeichUnit (a : padic) : padic =
    let
      val p = #p a
      val prec = #prec a
    in
      if #u a = z0 orelse #vp a <> 0 then
        MathError.raiseError (MathError.Domain, "Hgm.padicTeichUnit", "expected p-adic unit")
      else if p = z2 then
        (* Over F_2, the unique (p-1)-th root of unity in Z_2^x is +1 (NOT -1). *)
        {p = z2, prec = prec, vp = 0, u = z1}
      else
        let
          val m = powIntInf (p, prec)
          fun iter (k, x) =
            if k <= 0 then x else iter (Int.- (k, 1), powModInf (x, p, m))
          val u0 = IntInf.mod (#u a, p)
        in
          {p = p, prec = prec, vp = 0, u = iter (prec, u0)}
        end
    end

  (* Unique q-th root of a == 1 (mod p) with gcd(q, p) = 1. *)
  fun padicSqrtnOnePlusP (a : padic, q : IntInf.int) : padic =
    let
      val p = #p a
      val prec = #prec a
      val m = powIntInf (p, prec)
      val qm1 = IntInf.- (q, z1)
      fun newton (curPrec, y) =
        if curPrec >= prec then y
        else
          let
            val nextPrec = Int.min (prec, Int.* (2, curPrec))
            val mk = powIntInf (p, nextPrec)
            val yq1 = powModInf (y, qm1, mk)
            val yq = IntInf.mod (IntInf.* (yq1, y), mk)
            val diff = IntInf.mod (IntInf.- (yq, IntInf.mod (#u a, mk)), mk)
            val denom = IntInf.mod (IntInf.* (q, yq1), mk)
            val step = IntInf.mod (IntInf.* (diff, invModInf (denom, mk)), mk)
          in
            newton (nextPrec, IntInf.mod (IntInf.- (y, step), mk))
          end
      val _ = if #vp a <> 0 orelse IntInf.mod (#u a, p) <> z1 then
                MathError.raiseError (MathError.Domain, "Hgm.padicSqrtnOnePlusP", "expected 1 + p Z_p")
              else ()
    in
      {p = p, prec = prec, vp = 0, u = IntInf.mod (newton (1, z1), m)}
    end

  fun padicCenterLift (a : padic) : IntInf.int =
    if #u a = z0 then z0
    else if #vp a < 0 then
      MathError.raiseError (MathError.Domain, "Hgm.padicCenterLift", "negative valuation in integer lift")
    else
      let
        val m = powIntInf (#p a, #prec a)
        val c = centerMod (#u a, m)
      in
        IntInf.* (powIntInf (#p a, #vp a), c)
      end

  fun padicToIntMod (a : padic, dfp : int) : IntInf.int =
    if #u a = z0 then z0
    else if #vp a >= dfp then z0
    else if #vp a < 0 then
      MathError.raiseError (MathError.Domain, "Hgm.padicToIntMod", "negative valuation")
    else
      let
        val m = powIntInf (#p a, dfp)
      in
        IntInf.mod (IntInf.* (powIntInf (#p a, #vp a), #u a), m)
      end

  (* ---- Initialization and parameter conversions (Part I & V) ---- *)

  fun fracPart (r : Rational.t) : Rational.t =
    let
      val n = Rational.num r
      val d = Rational.den r
      val rem = IntInf.mod (n, d)
    in
      Rational.make (rem, d)
    end

  fun computeHodge (al : Rational.t vector, be : Rational.t vector) : int vector * int =
    let
      val r = Vector.length al
      val tagged =
        List.tabulate (r, fn i => (Vector.sub (al, i), i)) @
        List.tabulate (r, fn i =>
          (Rational.- (Rational.one, Vector.sub (be, i)), Int.+ (r, i)))
      val sorted = sortByCmp (fn ((x1, i1), (x2, i2)) =>
        case Rational.compare (x1, x2) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) tagged
      fun scanMin ([], _, tMin) = tMin
        | scanMin ((_, idx) :: rest, s, tMin) =
            if idx >= r then
              let val s' = Int.- (s, 1)
              in scanMin (rest, s', if s' < tMin then s' else tMin) end
            else
              scanMin (rest, Int.+ (s, 1), tMin)
      val tMin = scanMin (sorted, 0, 0)
      val len = Int.+ (Int.- (r, tMin), 1)
      val arr = Array.array (len, 0)
      fun fill ([], _) = ()
        | fill ((_, idx) :: rest, s) =
            if idx >= r then fill (rest, Int.- (s, 1))
            else
              let
                val pos = Int.- (s, tMin)
              in
                Array.update (arr, pos, Int.+ (Array.sub (arr, pos), 1));
                fill (rest, Int.+ (s, 1))
              end
      val () = fill (sorted, 0)
      fun trimLen k =
        if k <= 1 then k
        else if Array.sub (arr, Int.- (k, 1)) <> 0 then k
        else trimLen (Int.- (k, 1))
      val finalLen = trimLen len
    in
      (Vector.tabulate (finalLen, fn i => Array.sub (arr, i)), Int.~ tMin)
    end

  fun al2cyE (v : Rational.t vector) : int vector =
    let
      val l = Vector.length v
      val () =
        if l > maxInitDeg then
          MathError.raiseError (MathError.Budget, "Hgm.init", "motive degree exceeds supported bound")
        else ()
      val maxDenInf = Vector.foldl (fn (x, acc) =>
        let val d = Rational.den x in
          if IntInf.> (d, acc) then d else acc
        end) z1 v
      val () =
        if IntInf.> (maxDenInf, IntInf.fromInt maxInitIndex) then
          MathError.raiseError (MathError.Budget, "Hgm.init", "cyclotomic denominator exceeds supported bound")
        else ()
      val maxD = IntInf.toInt maxDenInf
    in
      if maxD = 1 then Vector.fromList [0, l]
      else
        let
          val buckets : int list array = Array.array (Int.+ (maxD, 1), [])
          val () = Vector.app (fn x =>
            let
              val d = IntInf.toInt (Rational.den x)
              val n = IntInf.toInt (IntInf.mod (Rational.num x, Rational.den x))
            in
              Array.update (buckets, d, n :: Array.sub (buckets, d))
            end) v
          val eArr = Array.array (Int.+ (maxD, 1), 0)
          fun checkDen d =
            if d > maxD then ()
            else
              let
                val nums = Array.sub (buckets, d)
              in
                if List.null nums then checkDen (Int.+ (d, 1))
                else
                  let
                    val phiD = eulerPhiSmall d
                    val cnt = List.length nums
                  in
                    if Int.rem (cnt, phiD) <> 0 then
                      MathError.raiseError (MathError.Domain, "Hgm.init", "parameters do not form a Q-motive")
                    else
                      let
                        val mult = Int.quot (cnt, phiD)
                        val expected =
                          if d = 1 then List.tabulate (mult, fn _ => 0)
                          else
                            let
                              fun buildK (k, acc) =
                                if k >= d then acc
                                else if gcdInt (k, d) = 1 then
                                  let
                                    fun rep (0, a) = a
                                      | rep (m, a) = rep (Int.- (m, 1), k :: a)
                                  in
                                    buildK (Int.+ (k, 1), rep (mult, acc))
                                  end
                                else buildK (Int.+ (k, 1), acc)
                            in
                              List.rev (buildK (1, []))
                            end
                        val sortedNums = sortByCmp Int.compare nums
                      in
                        if sortedNums = expected then
                          (Array.update (eArr, d, mult);
                           checkDen (Int.+ (d, 1)))
                        else
                          MathError.raiseError (MathError.Domain, "Hgm.init", "parameters do not form a Q-motive")
                      end
                  end
              end
          val () = checkDen 1
        in
          Array.vector eArr
        end
    end

  fun getCycloE (al : Rational.t vector, be : Rational.t vector) : int vector * int vector =
    let
      val ea = al2cyE al
      val eb = al2cyE be
      val lMin = Int.min (Vector.length ea, Vector.length eb)
      fun checkDisjoint i =
        if i >= lMin then ()
        else if Vector.sub (ea, i) <> 0 andalso Vector.sub (eb, i) <> 0 then
          MathError.raiseError (MathError.Domain, "Hgm.init", "common cyclotomic factor between A and B")
        else checkDisjoint (Int.+ (i, 1))
      val () = checkDisjoint 1
    in
      (ea, eb)
    end

  fun getVpolga (ea : int vector, eb : int vector) : int vector * (int * int) list =
    let
      val nMax = Int.- (Int.max (Vector.length ea, Vector.length eb), 1)
      val rArr = Array.array (Int.+ (nMax, 1), 0)
      fun mobiusAdd (n, coeff) =
        if coeff = 0 then ()
        else
          List.app (fn d =>
            let
              val mu = moebiusSmall d
              val q = Int.quot (n, d)
            in
              if mu <> 0 then
                Array.update (rArr, q, Int.+ (Array.sub (rArr, q), Int.* (mu, coeff)))
              else ()
            end) (divisorsSmall n)
      val () =
        let
          fun loopA i =
            if i >= Vector.length ea then ()
            else (mobiusAdd (i, Vector.sub (ea, i)); loopA (Int.+ (i, 1)))
          fun loopB i =
            if i >= Vector.length eb then ()
            else (mobiusAdd (i, Int.~ (Vector.sub (eb, i))); loopB (Int.+ (i, 1)))
        in
          loopA 1; loopB 1
        end
      fun topIdx k =
        if k <= 0 then 0
        else if Array.sub (rArr, k) <> 0 then k
        else topIdx (Int.- (k, 1))
      val top = topIdx nMax
      val vec = Vector.tabulate (Int.+ (top, 1), fn i => Array.sub (rArr, i))
      val pairs =
        List.filter (fn (_, c) => c <> 0)
          (List.tabulate (top, fn i => let val v = Int.+ (i, 1) in (v, Array.sub (rArr, v)) end))
    in
      (vec, pairs)
    end

  fun mangoldtExp (n : int) : Rational.t =
    let
      val divs = divisorsSmall n
    in
      List.foldl (fn (d, acc) =>
        let
          val mu = moebiusSmall d
          val nd = Int.quot (n, d)
        in
          if mu = 0 then acc
          else Rational.* (acc, powRat (Rational.fromInt nd, Int.* (mu, nd)))
        end) Rational.one divs
    end

  fun e2Exp (ev : int vector) : Rational.t =
    let
      fun go (n, acc) =
        if n >= Vector.length ev then acc
        else
          let
            val r = Vector.sub (ev, n)
          in
            if r = 0 then go (Int.+ (n, 1), acc)
            else go (Int.+ (n, 1), Rational.* (acc, powRat (mangoldtExp n, r)))
          end
    in
      go (1, Rational.one)
    end

  fun cycloDiscModSq (n : int) : IntInf.int =
    if n <= 2 then z1
    else
      let
        val n' = if Int.rem (n, 4) = 2 then Int.quot (n, 2) else n
        val facs = #factors (FactorInt.factorInt (IntInf.fromInt n'))
      in
        case facs of
          [(p, e)] =>
            if p = z2 then (if e = 2 then IntInf.~ z1 else z1)
            else
              let
                val s = if Int.rem (e, 2) = 1 then p else z1
              in
                if IntInf.rem (p, IntInf.fromInt 4) = z3 then IntInf.~ s else s
              end
        | _ => z1
      end

  fun discProd (ev : int vector) : IntInf.int =
    let
      fun go (i, acc) =
        if i >= Vector.length ev then acc
        else if Int.rem (Vector.sub (ev, i), 2) = 1 then
          go (Int.+ (i, 1), IntInf.* (acc, cycloDiscModSq i))
        else go (Int.+ (i, 1), acc)
    in
      go (3, z1)
    end

  fun f2vFactorback (vpolgaVec : int vector) : IntInf.int =
    let
      fun go (i, acc) =
        if i >= Vector.length vpolgaVec then acc
        else if Int.rem (Vector.sub (vpolgaVec, i), 2) <> 0 then
          go (Int.+ (i, 1), IntInf.* (acc, IntInf.fromInt i))
        else go (Int.+ (i, 1), acc)
    in
      go (1, z1)
    end

  fun removeIntersect (a : Rational.t list, b : Rational.t list) : Rational.t list * Rational.t list =
    case (a, b) of
      ([], _) => ([], b)
    | (_, []) => (a, [])
    | (x :: xs, y :: ys) =>
        (case Rational.compare (x, y) of
           LESS => let val (va, vb) = removeIntersect (xs, b) in (x :: va, vb) end
         | GREATER => let val (va, vb) = removeIntersect (a, ys) in (va, y :: vb) end
         | EQUAL => removeIntersect (xs, ys))

  fun normalizeRats (xs : Rational.t list) : Rational.t list =
    sortByCmp Rational.compare (List.map fracPart xs)

  fun addHalfNorm (xs : Rational.t vector) : Rational.t list =
    let
      val half = Rational.make (z1, z2)
    in
      normalizeRats (Vector.foldr (fn (x, acc) => Rational.+ (x, half) :: acc) [] xs)
    end

  fun pariCoreDisc (n : IntInf.int) : IntInf.int =
    if n = z0 then z0
    else
      let
        val (c, _) = ArithFn.core n
      in
        if IntInf.mod (c, IntInf.fromInt 4) = z1 then c
        else IntInf.* (IntInf.fromInt 4, c)
      end

  fun computeU (al : Rational.t vector, be : Rational.t vector,
                eb : int vector, vpolgaVec : int vector,
                deg : int, wt : int) : IntInf.int * IntInf.int =
    let
      val u0Base = f2vFactorback vpolgaVec
      val b1 = if Vector.length eb > 1 then Vector.sub (eb, 1) else 0
      val half = Rational.make (z1, z2)
      fun albe2u (alL : Rational.t list, beL : Rational.t list) : IntInf.int =
        let
          val (va, vb) = removeIntersect (alL, beL)
          val (ea, eb') = getCycloE (Vector.fromList va, Vector.fromList vb)
          val (vpg, _) = getVpolga (ea, eb')
        in
          f2vFactorback vpg
        end
      val uRaw =
        if Int.rem (deg, 2) = 1 then
          let
            val beShifted = addHalfNorm be
            val uVal = albe2u (Vector.foldr op:: [] al, beShifted)
          in
            if Int.rem (deg, 4) = 3 then IntInf.~ uVal else uVal
          end
        else if Int.rem (wt, 2) = 1 then
          if Int.rem (b1, 4) = 2 then IntInf.~ u0Base else u0Base
        else
          let
            val alShifted = normalizeRats (Vector.foldr (fn (x, acc) => Rational.+ (x, half) :: acc) [] al)
            val uVal = IntInf.* (z2, albe2u (alShifted, Vector.foldr op:: [] be))
          in
            if Int.rem (Int.+ (deg, b1), 4) = 1 then IntInf.~ uVal else uVal
          end
      val u0Val =
        let
          val v = IntInf.* (z2, u0Base)
        in
          if Int.rem (b1, 4) = 3 then IntInf.~ v else v
        end
      val uCore = pariCoreDisc uRaw
    in
      (uCore, u0Val)
    end

  fun initAb (aRaw : Rational.t list, bRaw : Rational.t list, twistDisc : IntInf.int) : t =
    let
      val lA = List.length aRaw
      val lB = List.length bRaw
      val () =
        if lA = 0 orelse lB = 0 then
          MathError.raiseError (MathError.Domain, "Hgm.init", "empty parameter list")
        else if lA <> lB then
          MathError.raiseError (MathError.DimensionMismatch, "Hgm.init", "parameter degree mismatch")
        else ()
      val a0 = normalizeRats aRaw
      val b0 = normalizeRats bRaw
      val (aList, bList, swap) =
        if Rational.isZero (List.hd a0) then
          if Rational.isZero (List.hd b0) then
            MathError.raiseError (MathError.Domain, "Hgm.init", "nonempty intersection at 0")
          else (b0, a0, true)
        else (a0, b0, false)
      val al = Vector.fromList aList
      val be = Vector.fromList bList
      val valNum = Vector.map (fn r => IntInf.toInt (Rational.num r)) al
      val valDen = Vector.map (fn r => IntInf.toInt (Rational.den r)) al
      val vbeNum = Vector.map (fn r => IntInf.toInt (Rational.num r)) be
      val vbeDen = Vector.map (fn r => IntInf.toInt (Rational.den r)) be
      val badA = Vector.foldl (fn (r, acc) => lcmInf (acc, Rational.den r)) z1 al
      val badB = Vector.foldl (fn (r, acc) => lcmInf (acc, Rational.den r)) z1 be
      val bad = lcmInf (badA, badB)
      val (hodge, tt) = computeHodge (al, be)
      val wt = Int.- (Vector.length hodge, 1)
      val (ea, eb) = getCycloE (al, be)
      val (vpolgaArr, vpolga) = getVpolga (ea, eb)
      val deg = Vector.length al
      val signpar =
        if Int.rem (wt, 2) = 1 then z1
        else discProd (if Int.rem (deg, 2) = 1 then eb else ea)
      val b1 = if Vector.length eb > 1 then Vector.sub (eb, 1) else 0
      val sumVpg = Vector.foldl op+ 0 vpolgaArr
      val offmpol = Int.div (Int.- (b1, sumVpg), 2)
      val mConst = Rational./ (e2Exp ea, e2Exp eb)
      val (u, u0) = computeU (al, be, eb, vpolgaArr, deg, wt)
    in
      {
        valArr = al,
        vbeArr = be,
        valNum = valNum,
        valDen = valDen,
        vbeNum = vbeNum,
        vbeDen = vbeDen,
        cycloA = ea,
        cycloB = eb,
        vpolga = vpolga,
        vpolgaArr = vpolgaArr,
        mConst = mConst,
        bad = bad,
        hodge = hodge,
        tt = tt,
        deg = deg,
        wt = wt,
        offmpol = offmpol,
        signpar = signpar,
        u = u,
        u0 = u0,
        swap = swap,
        twistDisc = twistDisc
      }
    end

  fun cycloToAlpha (cycA : int list, cycB : int list) : Rational.t list * Rational.t list =
    let
      fun allPrims n =
        if n <= 0 then
          MathError.raiseError (MathError.Domain, "Hgm.init", "cyclotomic index must be positive")
        else if n = 1 then [Rational.zero]
        else
          let
            fun go (k, acc) =
              if k >= n then List.rev acc
              else if gcdInt (k, n) = 1 then
                go (Int.+ (k, 1), Rational.make (IntInf.fromInt k, IntInf.fromInt n) :: acc)
              else go (Int.+ (k, 1), acc)
          in
            go (1, [])
          end
      val al = List.concat (List.map allPrims cycA)
      val be = List.concat (List.map allPrims cycB)
    in
      (al, be)
    end

  fun countToList (ev : int vector) : int list =
    let
      fun go (i, acc) =
        if i <= 0 then acc
        else
          let
            val r = Vector.sub (ev, i)
            fun rep (0, xs) = xs
              | rep (k, xs) = rep (Int.- (k, 1), i :: xs)
          in
            go (Int.- (i, 1), rep (r, acc))
          end
    in
      go (Int.- (Vector.length ev, 1), [])
    end

  fun init (cycA : int list, cycB : int list) : t =
    let
      val () =
        if List.null cycA orelse List.null cycB then
          MathError.raiseError (MathError.Domain, "Hgm.init", "cyclotomic lists must be non-empty")
        else ()
      val sA = sortByCmp Int.compare cycA
      val sB = sortByCmp Int.compare cycB
      fun checkCommon ([], _) = ()
        | checkCommon (_, []) = ()
        | checkCommon (x :: xs, y :: ys) =
            if x <= 0 orelse y <= 0 then
              MathError.raiseError (MathError.Domain, "Hgm.init", "cyclotomic index must be positive")
            else if x > maxInitIndex orelse y > maxInitIndex then
              MathError.raiseError (MathError.Budget, "Hgm.init", "cyclotomic index exceeds supported bound")
            else if x < y then checkCommon (xs, y :: ys)
            else if x > y then checkCommon (x :: xs, ys)
            else MathError.raiseError (MathError.Domain, "Hgm.init", "common cyclotomic index")
      val () = checkCommon (sA, sB)
      val () =
        let
          fun checkList [] = ()
            | checkList (x :: xs) =
                if x <= 0 then MathError.raiseError (MathError.Domain, "Hgm.init", "cyclotomic index must be positive")
                else if x > maxInitIndex then MathError.raiseError (MathError.Budget, "Hgm.init", "cyclotomic index exceeds supported bound")
                else checkList xs
          val () = checkList sA
          val () = checkList sB
          val degA = List.foldl (fn (x, acc) => Int.+ (acc, eulerPhiSmall x)) 0 sA
          val degB = List.foldl (fn (x, acc) => Int.+ (acc, eulerPhiSmall x)) 0 sB
        in
          if degA <> degB then
            MathError.raiseError (MathError.DimensionMismatch, "Hgm.init", "parameter degree mismatch")
          else if degA > maxInitDeg then
            MathError.raiseError (MathError.Budget, "Hgm.init", "motive degree exceeds supported bound")
          else ()
        end
      val (al, be) = cycloToAlpha (cycA, cycB)
    in
      initAb (al, be, z1)
    end

  fun alpha (h : t) : Rational.t vector * Rational.t vector =
    if #swap h then (#vbeArr h, #valArr h) else (#valArr h, #vbeArr h)

  fun gamma (h : t) : (int * int) list =
    if #swap h then List.map (fn (v, c) => (v, Int.~ c)) (#vpolga h)
    else #vpolga h

  fun cyclo (h : t) : int list * int list =
    if #swap h then (countToList (#cycloB h), countToList (#cycloA h))
    else (countToList (#cycloA h), countToList (#cycloB h))

  fun params (h : t) : {degree : int, weight : int, hodge : int vector, mConst : Rational.t} =
    let
      val mVal = if #swap h then Rational.inv (#mConst h) else #mConst h
    in
      {degree = #deg h, weight = #wt h, hodge = #hodge h, mConst = mVal}
    end

  fun isSymmetrical (h : t) : bool =
    if Int.rem (#deg h, 2) = 1 then false
    else
      let
        val ea = #cycloA h
        val eb = #cycloB h
        val lA = Vector.length ea
        val lB = Vector.length eb
        fun dualIdx i =
          case Int.rem (i, 4) of
            0 => i
          | 2 => Int.quot (i, 2)
          | _ => Int.* (i, 2)
        fun check i =
          if i >= lA then true
          else
            let
              val a = Vector.sub (ea, i)
            in
              if a = 0 then check (Int.+ (i, 1))
              else
                let
                  val j = dualIdx i
                in
                  if j >= lB orelse Vector.sub (eb, j) <> a then false
                  else check (Int.+ (i, 1))
                end
            end
      in
        check 1
      end

  fun twist (h : t, d : IntInf.int) : t =
    if d = z0 then
      MathError.raiseError (MathError.Domain, "Hgm.twist", "discriminant must be nonzero")
    else
      let
        val dNew = pariCoreDisc (IntInf.* (#twistDisc h, d))
      in
        {
          valArr = #valArr h,
          vbeArr = #vbeArr h,
          valNum = #valNum h,
          valDen = #valDen h,
          vbeNum = #vbeNum h,
          vbeDen = #vbeDen h,
          cycloA = #cycloA h,
          cycloB = #cycloB h,
          vpolga = #vpolga h,
          vpolgaArr = #vpolgaArr h,
          mConst = #mConst h,
          bad = #bad h,
          hodge = #hodge h,
          tt = #tt h,
          deg = #deg h,
          wt = #wt h,
          offmpol = #offmpol h,
          signpar = #signpar h,
          u = #u h,
          u0 = #u0 h,
          swap = #swap h,
          twistDisc = dNew
        }
      end

  (* ---- Enumeration by degree (Part VII) ---- *)

  fun partitionsInt (n : int) : int list list =
    let
      fun part (0, _) = [[]]
        | part (m, maxP) =
            let
              fun tryP (k, acc) =
                if k > m orelse k > maxP then acc
                else
                  let
                    val subs = List.map (fn p => k :: p) (part (Int.- (m, k), k))
                  in
                    tryP (Int.+ (k, 1), subs @ acc)
                  end
            in
              tryP (1, [])
            end
    in
      part (n, n)
    end

  fun byDegree (deg : int, weightOpt : int option) : t list =
    if deg <= 0 then
      MathError.raiseError (MathError.Domain, "Hgm.byDegree", "degree must be positive")
    else if deg > maxByDegree then
      MathError.raiseError (MathError.Budget, "Hgm.byDegree", "degree exceeds supported enumeration bound (10)")
    else
      let
        fun phiList maxTotient =
          let
            val buckets = Array.array (Int.+ (maxTotient, 1), [])
            fun scan n =
              if n > Int.* (6, maxTotient) then ()
              else
                let
                  val ph = eulerPhiSmall n
                in
                  if ph <= maxTotient then
                    Array.update (buckets, ph, n :: Array.sub (buckets, ph))
                  else ();
                  scan (Int.+ (n, 1))
                end
            val () = scan 1
          in
            Vector.tabulate (Int.+ (maxTotient, 1), fn i => List.rev (Array.sub (buckets, i)))
          end
        val wBuckets = phiList deg
        fun expandPart (pList : int list) : int list list =
          let
            fun cart [] = [[]]
              | cart (x :: xs) =
                  let
                    val opts = Vector.sub (wBuckets, x)
                    val rest = cart xs
                  in
                    List.concat (List.map (fn oVal => List.map (fn r => oVal :: r) rest) opts)
                  end
            val raw = List.map (sortByCmp Int.compare) (cart pList)
            fun dedup [] = []
              | dedup (x :: xs) = if List.exists (fn y => y = x) xs then dedup xs else x :: dedup xs
          in
            dedup raw
          end
        val parts = List.filter (fn p =>
          List.all (fn k => not (List.null (Vector.sub (wBuckets, k)))) p) (partitionsInt deg)
        val allAl = List.concat (List.map expandPart parts)
        val alVec = Vector.fromList allAl
        val nAl = Vector.length alVec
        fun disjointSorted ([], _) = true
          | disjointSorted (_, []) = true
          | disjointSorted (x :: xs, y :: ys) =
              if x < y then disjointSorted (xs, y :: ys)
              else if x > y then disjointSorted (x :: xs, ys)
              else false
        fun lastEl [] = 0
          | lastEl [x] = x
          | lastEl (_ :: xs) = lastEl xs
        val pairsRef : (int list * int list) list ref = ref []
        fun loopI i =
          if i >= nAl then ()
          else
            let
              val a = Vector.sub (alVec, i)
              val maxA = lastEl a
              val aHead = List.hd a
              fun loopJ j =
                if j >= nAl then ()
                else
                  let
                    val b = Vector.sub (alVec, j)
                    val bHead = List.hd b
                    val maxB = lastEl b
                  in
                    if disjointSorted (a, b) then
                      let
                        val pair =
                          if aHead = 1 orelse (bHead <> 1 andalso maxA > maxB) then (b, a)
                          else (a, b)
                      in
                        pairsRef := pair :: (!pairsRef)
                      end
                    else ();
                    loopJ (Int.+ (j, 1))
                  end
            in
              loopJ (Int.+ (i, 1));
              loopI (Int.+ (i, 1))
            end
        val () = loopI 0
        val pairs = List.rev (!pairsRef)
        val motives = List.map (fn (a, b) => init (a, b)) pairs
      in
        case weightOpt of
          NONE => motives
        | SOME w => List.filter (fn m => #wt m = w) motives
      end

  (* ---- p-adic Gamma precomputation & Dwork/Beukers-Cohen-Mellit trace (Part II-IV) ---- *)

  fun checkTracePf (oper : string, p : IntInf.int, f : int) : IntInf.int =
    let
      fun go (0, acc) = acc
        | go (k, acc) =
            if IntInf.> (acc, maxTracePf) then
              MathError.raiseError (MathError.Budget, oper, "prime power p^f exceeds supported bound (2000000)")
            else go (Int.- (k, 1), IntInf.* (acc, p))
      val pf = go (f, z1)
    in
      if IntInf.> (pf, maxTracePf) then
        MathError.raiseError (MathError.Budget, oper, "prime power p^f exceeds supported bound (2000000)")
      else pf
    end

  fun compu (ell : int, p : IntInf.int, dPrec : int) : padic vector vector =
    let
      val () =
        if IntInf.> (IntInf.* (IntInf.fromInt (Int.+ (ell, 1)), p), maxCompuCells) then
          MathError.raiseError (MathError.Budget, "Hgm.precompGammaP", "p-adic Gamma table exceeds memory budget")
        else ()
      val pInt = IntInf.toInt p
      val vArr = Array.array (pInt, padicFromInt (z1, p, dPrec))
      val () =
        let
          fun initI i =
            if i >= pInt then ()
            else
              (Array.update (vArr, i, padicDivInt (Array.sub (vArr, Int.- (i, 1)), IntInf.fromInt i));
               initI (Int.+ (i, 1)))
        in
          initI 2
        end
      val rows : padic vector list ref = ref [Array.vector vArr]
      val lim = Int.* (ell, pInt)
      fun step (k, s, t) =
        if k > lim then ()
        else
          let
            val vs = Array.sub (vArr, s)
            val vt = Array.sub (vArr, t)
            val nextV = padicDivInt (padicAdd (vt, vs), IntInf.fromInt (Int.+ (k, Int.- (pInt, 1))))
            val () = Array.update (vArr, s, nextV)
            val s' = Int.+ (s, 1)
            val t' = Int.+ (t, 1)
            val (sNext, rowsPush) = if s' >= pInt then (0, true) else (s', false)
            val tNext = if t' >= pInt then 0 else t'
            val () = if rowsPush then rows := Array.vector vArr :: (!rows) else ()
          in
            step (Int.+ (k, 1), sNext, tNext)
          end
    in
      step (1, 0, Int.- (pInt, 1));
      Vector.fromList (List.rev (!rows))
    end

  fun binomFact (x : padic, nMax : int) : padic vector =
    let
      val arr = Array.array (Int.+ (nMax, 1), padicFromInt (z1, #p x, #prec x))
      fun fill (i, z) =
        if i > nMax then ()
        else
          let
            val z' =
              if i = 1 then padicShiftVp (x, 1)
              else padicShiftVp (padicMul (z, padicAdd (x, padicFromInt (IntInf.fromInt (Int.- (i, 1)), #p x, #prec x))), 1)
          in
            Array.update (arr, i, z');
            fill (Int.+ (i, 1), z')
          end
    in
      fill (1, x);
      Array.vector arr
    end

  fun sumBinom (vMat : padic vector vector, x : padic, m0 : int, nMax : int, pD : IntInf.int, dfp : int) : IntInf.int =
    let
      val cVec = binomFact (x, nMax)
      fun accK (k, sumP) =
        if k > nMax then sumP
        else
          let
            val term = padicMul (Vector.sub (cVec, k), Vector.sub (Vector.sub (vMat, k), m0))
          in
            accK (Int.+ (k, 1), padicAdd (sumP, term))
          end
      val res = accK (1, Vector.sub (Vector.sub (vMat, 0), m0))
    in
      IntInf.mod (padicToIntMod (res, dfp), pD)
    end

  (* Fast f=1, dfp<=2 mod p^2 table for odd prime p. *)
  fun doprecompModP2 (p : IntInf.int) : IntInf.int vector =
    let
      val pInt = IntInf.toInt p
      val p2 = IntInf.* (p, p)
      val fArr = Array.array (pInt, z1)
      val () =
        let
          fun fill i =
            if i >= pInt then ()
            else
              (Array.update (fArr, i, IntInf.mod (IntInf.* (Array.sub (fArr, Int.- (i, 1)), IntInf.fromInt i), p2));
               fill (Int.+ (i, 1)))
        in
          fill 2
        end
      val ph = Int.quot (pInt, 2)
      val invArr = Array.array (Int.+ (ph, 1), z1)
      val () =
        let
          fun fill i =
            if i > ph then ()
            else
              (Array.update (invArr, i, invModInf (IntInf.fromInt i, p));
               fill (Int.+ (i, 1)))
        in
          fill 2
        end
      val hArr = Array.array (pInt, z0)
      val wm1 = IntInf.quot (IntInf.+ (Array.sub (fArr, Int.- (pInt, 1)), z1), p)
      val () = Array.update (hArr, Int.- (pInt, 1), wm1)
      val gStart = IntInf.mod (IntInf.- (p, wm1), p)
      val () =
        let
          fun fill (i, g) =
            if i > ph then ()
            else
              let
                val g' = IntInf.mod (IntInf.+ (g, Array.sub (invArr, i)), p)
                val c = IntInf.mod (IntInf.* (g', IntInf.fromInt i), p)
                val mirror = IntInf.mod (IntInf.- (p, IntInf.+ (c, g')), p)
              in
                Array.update (hArr, i, c);
                Array.update (hArr, Int.- (pInt, Int.+ (i, 1)), mirror);
                fill (Int.+ (i, 1), g')
              end
        in
          fill (1, gStart)
        end
      val gpv = Array.array (pInt, z1)
      val () =
        let
          fun fill r =
            if r >= pInt then ()
            else
              let
                val factor = IntInf.+ (z1, IntInf.* (p, Array.sub (hArr, r)))
                val t = IntInf.mod (IntInf.* (Array.sub (fArr, r), factor), p2)
                val v = if Int.rem (r, 2) = 1 then t else IntInf.- (p2, t)
              in
                Array.update (gpv, Int.- (Int.- (pInt, 1), r), v);
                fill (Int.+ (r, 1))
              end
        in
          fill 1
        end
    in
      Array.vector gpv
    end

  fun precompGammaP (p : IntInf.int, f : int, dfp : int) : IntInf.int vector =
    let
      val pfInf = checkTracePf ("Hgm.precompGammaP", p, f)
      val pInt = IntInf.toInt p
      val pf = IntInf.toInt pfInf
      val qInf = IntInf.- (pfInf, z1)
      val qInt = Int.- (pf, 1)
      val pD = powIntInf (p, dfp)
      val nMax = ceilDiv (Int.* (dfp, pInt), Int.- (pInt, 1))
      (* Extra p-adic digits so compu retains >= dfp digits after divisions by k + p - 1 *)
      val extraPrec = Int.+ (Int.quot (Int.* (nMax, pInt), Int.max (1, Int.- (pInt, 1))), 6)
      val vMat = compu (nMax, p, Int.+ (dfp, extraPrec))
      val iQ = if dfp <= f then IntInf.- (pD, z1) else invModInf (qInf, pD)
      val pf1 = IntInf.quot (pfInf, p)
      val vres = Array.array (pf, z1)
      fun makeX (m : IntInf.int) : padic * int =
        let
          val m0 = IntInf.rem (m, p)
          val m1 = IntInf.quot (m, p)
          val bigM = IntInf.+ (m1, IntInf.* (m0, pf1))
        in
          if bigM = z0 then (padicZero (p, dfp), 0)
          else
            let
              val (v, b0) = valuation (bigM, p)
              val xy = IntInf.mod (IntInf.* (b0, iQ), pD)
            in
              ({p = p, prec = dfp, vp = v, u = xy}, IntInf.toInt m0)
            end
        end
    in
      if p = z2 then
        if f = 1 then Array.vector vres
        else
          let
            fun fill m =
              if m >= qInt then ()
              else
                let
                  val (x, m0) = makeX (IntInf.fromInt m)
                  val s = sumBinom (vMat, x, m0, nMax, pD, dfp)
                in
                  Array.update (vres, m, s);
                  fill (Int.+ (m, 1))
                end
          in
            fill 1;
            Array.vector vres
          end
      else
        let
          val halfQ = Int.quot (qInt, 2)
          fun fill m =
            if m > halfQ then ()
            else
              let
                val (x, m0) = makeX (IntInf.fromInt m)
                val s = sumBinom (vMat, x, m0, nMax, pD, dfp)
                val sRefl = if Int.rem (m0, 2) = 0 then IntInf.mod (IntInf.- (pD, s), pD) else s
              in
                Array.update (vres, m, s);
                Array.update (vres, Int.- (qInt, m), invModInf (sRefl, pD));
                fill (Int.+ (m, 1))
              end
        in
          fill 1;
          Array.vector vres
        end
    end

  fun getL1 (h : t, pfm1 : IntInf.int, f : int) : int vector =
    let
      val pfm1Int = IntInf.toInt pfm1
      val deg = #deg h
      val arr = Array.array (pfm1Int, Int.* (f, #tt h))
      val vbeNum = #vbeNum h
      val vbeDen = #vbeDen h
      fun fill j =
        if j >= deg then ()
        else
          let
            val den = IntInf.fromInt (Vector.sub (vbeDen, j))
          in
            if IntInf.rem (pfm1, den) = z0 then
              let
                val num = IntInf.fromInt (Vector.sub (vbeNum, j))
                val tIdx = IntInf.toInt (IntInf.mod (IntInf.* (IntInf.~ (IntInf.quot (pfm1, den)), num), pfm1))
              in
                Array.update (arr, tIdx, Int.- (Array.sub (arr, tIdx), f))
              end
            else ();
            fill (Int.+ (j, 1))
          end
    in
      fill 0;
      Array.vector arr
    end

  fun getL0 (h : t, p : IntInf.int, f : int, pfm1 : IntInf.int, m : IntInf.int) : int =
    let
      val vpg = #vpolgaArr h
      val l = Vector.length vpg
      fun loopE (e, pem, sAcc) =
        if e >= f then sAcc
        else
          let
            fun loopN (n, nPem, sN) =
              if n >= l then sN
              else
                let
                  val c = Vector.sub (vpg, n)
                  val sN' =
                    if c = 0 then sN
                    else Int.+ (sN, Int.* (c, IntInf.toInt (IntInf.quot (nPem, pfm1))))
                in
                  loopN (Int.+ (n, 1), IntInf.+ (nPem, pem), sN')
                end
            val sE = loopN (1, pem, 0)
          in
            loopE (Int.+ (e, 1), IntInf.* (pem, p), Int.+ (sAcc, sE))
          end
    in
      Int.- (Int.* (#offmpol h, f), loopE (0, m, 0))
    end

  fun getTeichVec (h : t, p : IntInf.int, f : int, pfm1 : IntInf.int, dfp : int) : padic vector =
    let
      val vpg = #vpolgaArr h
      val l = Vector.length vpg
      val dummy = padicZero (p, dfp)
      val qRoot = IntInf.quot (pfm1, IntInf.- (p, z1))
      fun mkN n =
        if n < 2 orelse Vector.sub (vpg, n) = 0 then dummy
        else
          let
            val (_, n0) = valuation (IntInf.fromInt n, p)
            val n0P = padicFromInt (n0, p, dfp)
            val te = padicTeichUnit n0P
          in
            if f = 1 then te
            else padicSqrtnOnePlusP (padicDiv (n0P, te), qRoot)
          end
    in
      Vector.tabulate (l, mkN)
    end

  fun gapNPow (tPadic : padic, p : IntInf.int, f : int, pfm1 : IntInf.int,
               nInt : int, nmpe : IntInf.int, dfp : int) : padic =
    if f = 1 then padicPowInf (tPadic, nmpe)
    else
      let
        val nm0 = IntInf.mod (IntInf.~ nmpe, pfm1)
        val vr = Array.array (f, z0)
        fun extractDigits (i, cur) =
          if i >= f then ()
          else
            (Array.update (vr, i, IntInf.rem (cur, p));
             extractDigits (Int.+ (i, 1), IntInf.quot (cur, p)))
        val () = extractDigits (0, nm0)
        val vr0 = Array.sub (vr, 0)
        fun buildS (i, s) =
          if i >= f then s
          else buildS (Int.+ (i, 1), IntInf.+ (Array.sub (vr, Int.- (f, i)), IntInf.* (p, s)))
        val sExp = buildS (1, vr0)
        val numP = padicPowInf (tPadic, sExp)
        val denP = padicPowInf (padicFromInt (IntInf.fromInt nInt, p, dfp), vr0)
      in
        padicDiv (numP, denP)
      end

  fun hgmC (h : t, gpv : IntInf.int vector, teichVec : padic vector,
            p : IntInf.int, f : int, pfm1 : IntInf.int, m : IntInf.int, dfp : int) : padic =
    let
      val vpg = #vpolgaArr h
      val l = Vector.length vpg
      val pD = powIntInf (p, dfp)
      fun loopE (e, mpe, acc) =
        if e >= f then acc
        else
          let
            fun loopN (n, nmpe, accN) =
              if n >= l then accN
              else
                let
                  val c = Vector.sub (vpg, n)
                in
                  if c = 0 then loopN (Int.+ (n, 1), IntInf.mod (IntInf.+ (nmpe, mpe), pfm1), accN)
                  else
                    let
                      val gVal = Vector.sub (gpv, IntInf.toInt nmpe)
                      val z0P = {p = p, prec = dfp, vp = 0, u = IntInf.mod (gVal, pD)}
                      val z1P =
                        if n > 1 then
                          padicMul (z0P, gapNPow (Vector.sub (teichVec, n), p, f, pfm1, n, nmpe, dfp))
                        else z0P
                      val term = padicPow (z1P, c)
                    in
                      loopN (Int.+ (n, 1), IntInf.mod (IntInf.+ (nmpe, mpe), pfm1), padicMul (accN, term))
                    end
                end
            val acc' = loopN (1, mpe, acc)
          in
            loopE (Int.+ (e, 1), IntInf.mod (IntInf.* (mpe, p), pfm1), acc')
          end
    in
      loopE (0, m, padicFromInt (z1, p, dfp))
    end

  fun getDfp (h : t, p : IntInf.int, f : int) : int =
    let
      val degR = Real.fromInt (#deg h)
      val pR = BigFloat.toReal (BigFloat.ToNearestEven, BigFloat.fromIntInf p)
      val wtR = Real.fromInt (#wt h)
      val fR = Real.fromInt f
      val raw = Real.ceil (Math.ln (2.0 * degR) / Math.ln pR + fR * wtR * 0.5 + 1.0e~5)
    in
      if p = z2 then Int.+ (raw, 1) else raw
    end

  (* Computes C_m for either m = 0..pf-2 (V = NONE, returns poly coeffs mod p^dfp)
     or indices in V (SOME vList, returns exact padic values with relative prec dfp). *)
  fun hgmCallPoly (h : t, p : IntInf.int, f : int, dfp : int) : IntInf.int vector =
    let
      val pfInf = checkTracePf ("Hgm.hgmCallPoly", p, f)
      val pf = IntInf.toInt pfInf
      val pfm1 = IntInf.- (pfInf, z1)
      val pD = powIntInf (p, dfp)
      val gpv = precompGammaP (p, f, dfp)
      val vl1 = getL1 (h, pfm1, f)
      val teichVec = getTeichVec (h, p, f, pfm1, dfp)
      val l0Parity = Int.rem (Int.abs (Int.* (#offmpol h, f)), 2)
      val fTT = Int.* (f, #tt h)
      val arr = Array.array (pf, z0)
      val () = Array.update (arr, 0, IntInf.mod (powIntInf (p, fTT), pD))
      fun fill mInt =
        if mInt >= Int.- (pf, 1) then ()
        else
          let
            val m = IntInf.fromInt mInt
            val lVal = getL0 (h, p, f, pfm1, m)
            val eVal = Int.+ (lVal, Vector.sub (vl1, mInt))
          in
            if eVal < dfp then
              let
                val c0 = hgmC (h, gpv, teichVec, p, f, pfm1, m, dfp)
                val c1 = padicSetVp (c0, eVal)
                val c2 =
                  if Int.rem (Int.abs lVal, 2) <> l0Parity then padicNeg c1 else c1
              in
                Array.update (arr, mInt, padicToIntMod (c2, dfp))
              end
            else ();
            fill (Int.+ (mInt, 1))
          end
    in
      fill 1;
      Array.vector arr
    end

  fun hgmCallAtV (h : t, p : IntInf.int, f : int, dfp : int, vList : IntInf.int list) : padic list =
    let
      val pf = checkTracePf ("Hgm.hgmCallAtV", p, f)
      val pfm1 = IntInf.- (pf, z1)
      val gpv = precompGammaP (p, f, dfp)
      val vl1 = getL1 (h, pfm1, f)
      val teichVec = getTeichVec (h, p, f, pfm1, dfp)
      val l0Parity = Int.rem (Int.abs (Int.* (#offmpol h, f)), 2)
    in
      List.map (fn m =>
        let
          val mInt = IntInf.toInt m
          val lVal = getL0 (h, p, f, pfm1, m)
          val eVal = Int.+ (lVal, Vector.sub (vl1, mInt))
          val c0 = hgmC (h, gpv, teichVec, p, f, pfm1, m, dfp)
          val c1 = padicSetVp (c0, eVal)
        in
          if Int.rem (Int.abs lVal, 2) <> l0Parity then padicNeg c1 else c1
        end) vList
    end

  fun hgmCallModP2 (h : t, p : IntInf.int) : IntInf.int vector =
    let
      val _ = checkTracePf ("Hgm.hgmCallModP2", p, 1)
      val pInt = IntInf.toInt p
      val p2 = IntInf.* (p, p)
      val pfm1 = IntInf.fromInt (Int.- (pInt, 1))
      val vl1 = getL1 (h, pfm1, 1)
      val vpg = #vpolgaArr h
      val lVpg = Vector.length vpg
      val gpv = doprecompModP2 p
      val w1 = Array.array (lVpg, z1)
      val () =
        let
          fun initN n =
            if n >= lVpg then ()
            else
              let
                val c = Vector.sub (vpg, n)
              in
                if c <> 0 then
                  let
                    val (_, n0) = valuation (IntInf.fromInt n, p)
                    val base = if c < 0 then invModInf (n0, p) else IntInf.mod (n0, p)
                    val pn = IntInf.* (p, IntInf.fromInt n)
                  in
                    Array.update (w1, n, powModInf (base, pn, p2))
                  end
                else ();
                initN (Int.+ (n, 1))
              end
        in
          initN 1
        end
      val wm = Array.tabulate (lVpg, fn i => Array.sub (w1, i))
      val arr = Array.array (pInt, z0)
      val tt = #tt h
      val c0Val = if tt > 1 then z0 else if tt = 1 then p else z1
      val () = Array.update (arr, 0, c0Val)
      val l0Parity = Int.rem (Int.abs (#offmpol h), 2)
      val pfm1Int = Int.- (pInt, 1)
      fun fill mInt =
        if mInt >= pfm1Int then ()
        else
          let
            val m = IntInf.fromInt mInt
            val lVal = getL0 (h, p, 1, pfm1, m)
            val eVal = Int.+ (lVal, Vector.sub (vl1, mInt))
            val () =
              if eVal < 2 then
                let
                  fun prodN (n, nm, acc) =
                    if n >= lVpg then acc
                    else
                      let
                        val c = Vector.sub (vpg, n)
                        val nm' = Int.rem (Int.+ (nm, mInt), pfm1Int)
                      in
                        if c = 0 then prodN (Int.+ (n, 1), nm', acc)
                        else
                          let
                            val (zBase, cAbs) =
                              if c > 0 then (Vector.sub (gpv, nm), c)
                              else if nm = 0 then (z1, Int.~ c)
                              else
                                let
                                  val zRefl = Vector.sub (gpv, Int.- (pfm1Int, nm))
                                  val zRefl' = if Int.rem (nm, 2) = 0 then IntInf.- (p2, zRefl) else zRefl
                                in
                                  (zRefl', Int.~ c)
                                end
                            val z2Val =
                              if n > 1 then IntInf.mod (IntInf.* (zBase, Array.sub (wm, n)), p2)
                              else zBase
                            val zPow = powModInf (z2Val, IntInf.fromInt cAbs, p2)
                          in
                            prodN (Int.+ (n, 1), nm', IntInf.mod (IntInf.* (acc, zPow), p2))
                          end
                      end
                  val raw = prodN (1, mInt, z1)
                  val signed =
                    if Int.rem (Int.abs lVal, 2) <> l0Parity then IntInf.mod (IntInf.- (p2, raw), p2)
                    else raw
                  val finalV =
                    if eVal = 1 then IntInf.* (IntInf.rem (signed, p), p) else signed
                in
                  Array.update (arr, mInt, finalV)
                end
              else ()
            fun stepWm j =
              if j >= lVpg then ()
              else
                (if Vector.sub (vpg, j) <> 0 then
                   Array.update (wm, j, IntInf.mod (IntInf.* (Array.sub (wm, j), Array.sub (w1, j)), p2))
                 else ();
                 stepWm (Int.+ (j, 1)))
          in
            stepWm 2;
            fill (Int.+ (mInt, 1))
          end
    in
      fill 1;
      Array.vector arr
    end

  fun evalPolyMod (coeffs : IntInf.int vector, x : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (i, acc) =
        if i < 0 then acc
        else go (Int.- (i, 1), IntInf.mod (IntInf.+ (IntInf.* (acc, x), Vector.sub (coeffs, i)), m))
    in
      go (Int.- (Vector.length coeffs, 1), z0)
    end

  fun invOneMinusPf (pf : IntInf.int, dfp : int, qMod : IntInf.int) : IntInf.int =
    let
      val mTerms = ceilDiv (dfp, 1)
      fun loop (i, term, acc) =
        if i > mTerms orelse term = z0 then acc
        else loop (Int.+ (i, 1), IntInf.mod (IntInf.* (term, pf), qMod), IntInf.mod (IntInf.+ (acc, term), qMod))
    in
      loop (0, z1, z0)
    end

  fun hgmH (cCoeffs : IntInf.int vector, p : IntInf.int, f : int, dfp : int, tRat : Rational.t) : IntInf.int =
    let
      val qMod = powIntInf (p, dfp)
      val (_, tUnit) = ratVal (tRat, p)
      val zUnit = padicFromRat (tUnit, p, dfp)
      val zTeich = padicTeichUnit zUnit
      val valC = evalPolyMod (cCoeffs, #u zTeich, qMod)
      val pf = powIntInf (p, f)
      val invTerm = invOneMinusPf (pf, dfp, qMod)
      val raw = IntInf.mod (IntInf.* (valC, invTerm), qMod)
    in
      centerMod (raw, qMod)
    end

  fun hgmHModP2 (cCoeffs : IntInf.int vector, p : IntInf.int, tRat : Rational.t) : IntInf.int =
    let
      val p2 = IntInf.* (p, p)
      val tMod = ratModInf (tRat, p2)
      val wt = powModInf (tMod, p, p2)
      val valC = evalPolyMod (cCoeffs, wt, p2)
      val scaled = IntInf.mod (IntInf.* (valC, IntInf.+ (z1, p)), p2)
    in
      centerMod (scaled, p2)
    end

  (* Fake wild primes (Part IV.5): t = M * p^v0, p | BAD, a(chi) = 0. *)
  fun hgmU (h : t, p : IntInf.int, f : int, tRat : Rational.t, dfp : int) : IntInf.int =
    let
      val pfInf = checkTracePf ("Hgm.hgmU", p, f)
      val pf = IntInf.toInt pfInf
      val qm1 = Int.- (pf, 1)
      val qm1Inf = IntInf.fromInt qm1
      val pm1Inf = IntInf.- (p, z1)
      val pD = powIntInf (p, dfp)
      (* precompGammaP gives Gamma_p(m / (p^f - 1)) for 0 <= m < p^f - 1.
         Note: gkgauss(p, f, r) in hgm.c:1214 computes
         S = (p-1) * sum_{i=0}^{f-1} {r * p^i / (q-1)}, P = - prod Gamma_p({r*p^i/(q-1)}). *)
      val gpv = precompGammaP (p, f, dfp)
      val vpg = #vpolgaArr h
      val lVpg = Vector.length vpg
      val eb = #cycloB h
      val lEb = Vector.length eb
      fun multInBeta rInt =
        let
          val g = gcdInt (rInt, qm1)
          val d = Int.quot (qm1, g)
        in
          if d >= lEb then 0 else Vector.sub (eb, d)
        end
      val m0 = multInBeta 0
      fun powModSigned (x : IntInf.int, e : int) : IntInf.int =
        if e >= 0 then powModInf (x, IntInf.fromInt e, pD)
        else powModInf (invModInf (x, pD), IntInf.fromInt (Int.~ e), pD)
      fun gkgaussP (rInf : IntInf.int) : IntInf.int * IntInf.int =
        let
          fun loopI (i, rp, sNum, prodU) =
            if i >= f then (sNum, IntInf.mod (IntInf.- (pD, prodU), pD))
            else
              let
                val idxInf = IntInf.rem (rp, qm1Inf)
                val gU = Vector.sub (gpv, IntInf.toInt idxInf)
                val rpNext = IntInf.rem (IntInf.* (rp, p), qm1Inf)
              in
                loopI (Int.+ (i, 1), rpNext, IntInf.+ (sNum, idxInf), IntInf.mod (IntInf.* (prodU, gU), pD))
              end
          val (sNum, prodVal) = loopI (0, IntInf.rem (rInf, qm1Inf), z0, z1)
          val sVal = IntInf.quot (IntInf.* (pm1Inf, sNum), qm1Inf)
        in
          (sVal, prodVal)
        end
      val qCoeffs = Vector.tabulate (qm1, fn r =>
        let
          val rInf = IntInf.fromInt r
          fun loopN (n, sAcc, pAcc) =
            if n >= lVpg then (sAcc, pAcc)
            else
              let
                val c = Vector.sub (vpg, n)
              in
                if c = 0 then loopN (Int.+ (n, 1), sAcc, pAcc)
                else
                  let
                    val (sq, gU) = gkgaussP (IntInf.* (rInf, IntInf.fromInt n))
                  in
                    loopN (Int.+ (n, 1), IntInf.+ (sAcc, IntInf.* (IntInf.fromInt c, sq)),
                           IntInf.mod (IntInf.* (pAcc, powModSigned (gU, c)), pD))
                  end
              end
          val (sTot, gProd) = loopN (1, z0, z1)
          val vpPow = IntInf.toInt (IntInf.quot (sTot, pm1Inf))
          val sgnNegP = if Int.rem (Int.abs vpPow, 2) = 1 then ~1 else 1
          val m1 = multInBeta r
          val qExp = Int.+ (#tt h, Int.- (m0, m1))
          val valExp = Int.+ (vpPow, Int.* (f, qExp))
          val sgnM0 = if Int.rem (m0, 2) = 1 then ~1 else 1
          val totalSgn = Int.* (sgnNegP, sgnM0)
          val pad =
            if totalSgn < 0 then {p = p, prec = dfp, vp = valExp, u = IntInf.mod (IntInf.- (pD, gProd), pD)}
            else {p = p, prec = dfp, vp = valExp, u = gProd}
        in
          if valExp >= dfp then z0 else padicToIntMod (pad, dfp)
        end)
      val qArr = Array.array (pf, z0)
      val () = Vector.appi (fn (i, v) => Array.update (qArr, i, v)) qCoeffs
      val tArg = if p = z2 then Rational.one else Rational.* (#mConst h, tRat)
    in
      hgmH (Array.vector qArr, p, f, dfp, tArg)
    end

  (* ---- Classification, Kronecker signs, functional equation, Euler factors ---- *)

  datatype prime_class = C_OK | C_FAKE | C_BAD | C_TAME0 | C_TAME1

  fun ratModPos (r : Rational.t, p : IntInf.int) : IntInf.int * IntInf.int =
    (IntInf.mod (Rational.num r, p), IntInf.mod (Rational.den r, p))

  fun hgmCharCond (h : t, tRat : Rational.t) : IntInf.int =
    if Int.rem (#wt h, 2) = 1 then z1
    else
      let
        val tInv = Rational.inv tRat
        val u0 = Rational.* (Rational.- (Rational.one, tInv), Rational.fromIntInf (#signpar h))
        val u =
          if Int.rem (#deg h, 2) = 1 then u0
          else Rational.* (Rational.~ tInv, u0)
        val uInt = IntInf.* (Rational.num u, Rational.den u)
      in
        if uInt = z0 then z1
        else pariCoreDisc uInt
      end

  fun hgmClass (h : t, p : IntInf.int, tRat : Rational.t) : prime_class =
    if IntInf.rem (#bad h, p) = z0 then
      let
        val (vt, _) = ratVal (tRat, p)
        val (vm, _) = ratVal (#mConst h, p)
      in
        if vt <> 0 andalso Int.+ (vt, vm) = 0 then
          let
            val nc = hgmCharCond (h, tRat)
          in
            if IntInf.rem (nc, p) <> z0 then C_FAKE else C_BAD
          end
        else C_BAD
      end
    else
      let
        val (ap, bp) = ratModPos (tRat, p)
      in
        if ap = z0 orelse bp = z0 then C_TAME0
        else if ap = bp then C_TAME1
        else C_OK
      end

  fun qKrois (r : Rational.t, p : IntInf.int) : int =
    let
      val m = if p = z2 then IntInf.fromInt 8 else p
      val v = ratModInf (r, m)
    in
      ArithFn.kronecker (v, p)
    end

  fun hgmSign (h : t, p : IntInf.int, tRat : Rational.t) : int =
    if Int.rem (#wt h, 2) = 1 then 1
    else
      let
        val tInv = Rational.inv tRat
        val u = Rational.* (Rational.- (Rational.one, tInv), Rational.fromIntInf (#signpar h))
      in
        if Int.rem (#deg h, 2) = 1 then Int.~ (qKrois (u, p))
        else qKrois (Rational.* (Rational.~ tInv, u), p)
      end

  fun hgmTrace (h : t, p : IntInf.int, f : int, tRat : Rational.t, cls : prime_class) : IntInf.int =
    let
      val dfp = getDfp (h, p, f)
    in
      case cls of
        C_FAKE => hgmU (h, p, f, tRat, dfp)
      | _ =>
          if p <> z2 andalso f = 1 andalso dfp <= 2 then hgmHModP2 (hgmCallModP2 (h, p), p, tRat)
          else hgmH (hgmCallPoly (h, p, f, dfp), p, f, dfp, tRat)
    end

  (* Power series helpers over Q[x] / (x^m) for exp(-int s) and polynomial algebra *)

  fun ratPolyMulTrunc (a : Rational.t vector, b : Rational.t vector, m : int) : Rational.t vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val out = Array.array (m, Rational.zero)
      fun loopI i =
        if i >= la orelse i >= m then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun loopJ j =
              if j >= lb orelse Int.+ (i, j) >= m then ()
              else
                let
                  val idx = Int.+ (i, j)
                in
                  Array.update (out, idx, Rational.+ (Array.sub (out, idx), Rational.* (ai, Vector.sub (b, j))));
                  loopJ (Int.+ (j, 1))
                end
          in
            if not (Rational.isZero ai) then loopJ 0 else ();
            loopI (Int.+ (i, 1))
          end
    in
      loopI 0;
      Array.vector out
    end

  fun ratPolyInvTrunc (a : Rational.t vector, m : int) : Rational.t vector =
    let
      val a0Inv = Rational.inv (Vector.sub (a, 0))
      val la = Vector.length a
      val arr = Array.array (m, Rational.zero)
      val () = if m > 0 then Array.update (arr, 0, a0Inv) else ()
      fun fill k =
        if k >= m then ()
        else
          let
            fun sumJ (j, acc) =
              if j > k orelse j >= la then acc
              else sumJ (Int.+ (j, 1), Rational.+ (acc, Rational.* (Vector.sub (a, j), Array.sub (arr, Int.- (k, j)))))
            val s = sumJ (1, Rational.zero)
          in
            Array.update (arr, k, Rational.~ (Rational.* (a0Inv, s)));
            fill (Int.+ (k, 1))
          end
    in
      fill 1;
      Array.vector arr
    end

  (* exp(sum_{k=1}^{m-1} (s_k / k) * x^k) mod x^m where s[k] is stored at index k *)
  fun ratPolyExpInt (s : Rational.t vector, m : int) : Rational.t vector =
    let
      val ls = Vector.length s
      val arr = Array.array (m, Rational.zero)
      val () = if m > 0 then Array.update (arr, 0, Rational.one) else ()
      fun fill k =
        if k >= m then ()
        else
          let
            fun sumJ (j, acc) =
              if j > k orelse j >= ls then acc
              else
                let
                  val sj = Vector.sub (s, j)
                  val aj = Array.sub (arr, Int.- (k, j))
                in
                  sumJ (Int.+ (j, 1), Rational.+ (acc, Rational.* (sj, aj)))
                end
            val total = sumJ (1, Rational.zero)
          in
            Array.update (arr, k, Rational./ (total, Rational.fromInt k));
            fill (Int.+ (k, 1))
          end
    in
      fill 1;
      Array.vector arr
    end

  fun mkPowers (p : IntInf.int, d : int, wt : int) : IntInf.int vector =
    let
      val (qInit, rStep) =
        if wt = 0 then (z1, z1)
        else if Int.rem (d, 2) = 0 then let val pw = powIntInf (p, wt) in (pw, pw) end
        else if wt = 1 then (z1, p)
        else
          let
            val q0 = powIntInf (p, Int.quot (wt, 2))
            val r0 = IntInf.* (q0, q0)
          in
            (q0, if Int.rem (wt, 2) = 1 then IntInf.* (r0, p) else r0)
          end
      val len = Int.+ (Int.quot (Int.- (d, 1), 2), 1)
      val arr = Array.array (len, z1)
      fun fill (i, cur) =
        if i >= len then ()
        else (Array.update (arr, i, cur); fill (Int.+ (i, 1), IntInf.* (cur, rStep)))
    in
      fill (0, qInit);
      Array.vector arr
    end

  fun eFunEq (eVec : IntInf.int vector, p : IntInf.int, d : int, wt : int, sign : int, bLim : int) : IntInf.int vector =
    let
      val jStart = Int.max (Int.- (d, bLim), 0)
      val kMax = Int.min (d, bLim)
      val nE = Vector.length eVec
      val lHalf = Int.quot (Int.+ (d, 1), 2)
      val vp = mkPowers (p, d, wt)
      val arr = Array.array (Int.+ (kMax, 1), z0)
      fun copyLow i =
        if i >= nE orelse i > kMax then ()
        else (Array.update (arr, i, Vector.sub (eVec, i)); copyLow (Int.+ (i, 1)))
      val () = copyLow 0
      fun fillHigh j =
        if j >= lHalf then ()
        else
          let
            val k = Int.- (d, j)
          in
            if k <= kMax andalso k >= 0 then
              let
                val q0 = Vector.sub (vp, Int.- (Int.- (lHalf, 1), j))
                val qSigned = if sign < 0 then IntInf.~ q0 else q0
                val cj = if j < nE then Vector.sub (eVec, j) else z0
              in
                Array.update (arr, k, IntInf.* (qSigned, cj))
              end
            else ();
            fillHigh (Int.+ (j, 1))
          end
      val () = fillHigh jStart
    in
      Array.vector arr
    end

  fun intVecToRatVec (v : IntInf.int vector) : Rational.t vector =
    Vector.map Rational.fromIntInf v

  fun ratVecToIntVec (v : Rational.t vector) : IntInf.int vector =
    Vector.map (fn r =>
      if Rational.den r = z1 then Rational.num r
      else MathError.raiseError (MathError.Domain, "Hgm.ratVecToIntVec", "non-integral Euler coefficient")) v

  fun trimTrailingZeroRat (v : Rational.t vector) : Rational.t vector =
    let
      fun find k =
        if k <= 1 then k
        else if not (Rational.isZero (Vector.sub (v, Int.- (k, 1)))) then k
        else find (Int.- (k, 1))
      val n = find (Vector.length v)
    in
      Vector.tabulate (n, fn i => Vector.sub (v, i))
    end

  fun trimTrailingZeroInt (v : IntInf.int vector) : IntInf.int vector =
    let
      fun find k =
        if k <= 1 then k
        else if Vector.sub (v, Int.- (k, 1)) <> z0 then k
        else find (Int.- (k, 1))
      val n = find (Vector.length v)
    in
      Vector.tabulate (n, fn i => Vector.sub (v, i))
    end

  fun frobPolTrunc (h : t, tRat : Rational.t, cls : prime_class, p : IntInf.int, bLim : int) : IntInf.int vector * int =
    let
      val deg = #deg h
      val wt = #wt h
      val dEff =
        if ratIsOne tRat then
          (if Int.rem (wt, 2) = 1 then Int.- (deg, 2) else Int.- (deg, 1))
        else deg
      val q = powIntInf (p, Int.quot (wt, 2))
      val halfD = Int.quot (dEff, 2)
      val mi = Int.min (bLim, if cls = C_FAKE then dEff else halfD)
      val mLen =
        if mi = dEff andalso cls = C_TAME1 andalso Int.rem (deg, 2) = 0 then mi
        else Int.+ (mi, 1)
      val sArr = Array.array (mLen, Rational.zero)
      fun fillS f =
        if f >= mLen then ()
        else
          (Array.update (sArr, f, Rational.fromIntInf (IntInf.~ (hgmTrace (h, p, f, tRat, cls))));
           fillS (Int.+ (f, 1)))
      val () = fillS 1
      val sExp = ratPolyExpInt (Array.vector sArr, mLen)
    in
      if cls = C_FAKE orelse mi = dEff then (trimTrailingZeroInt (ratVecToIntVec sExp), 0)
      else if cls = C_TAME1 then
        let
          val signU = ArithFn.kronecker (#u h, p)
          val (e0, pFInit) =
            if Int.rem (deg, 2) = 1 then
              (eFunEq (ratVecToIntVec sExp, p, Int.- (deg, 1), wt, signU, bLim), 1)
            else
              let
                val lin = Vector.fromList [Rational.one, Rational.fromIntInf (IntInf.* (IntInf.~ (IntInf.fromInt signU), q))]
                val quo = ratPolyMulTrunc (sExp, ratPolyInvTrunc (lin, mLen), mLen)
                val efBase = eFunEq (ratVecToIntVec quo, p, Int.- (deg, 2), wt, 1, bLim)
                val ef1 =
                  if not (ratIsOne tRat) orelse Int.rem (wt, 2) = 0 then
                    let
                      val prodR = ratPolyMulTrunc (intVecToRatVec efBase, lin,
                                    Int.+ (Int.min (bLim, Int.- (deg, 1)), 1))
                    in
                      ratVecToIntVec prodR
                    end
                  else efBase
              in
                (ef1, 1)
              end
          val (eFinal, pFFinal) =
            if Int.rem (wt, 2) = 0 then
              let
                val (v, t0) = ratVal (Rational.- (tRat, Rational.one), p)
              in
                if Int.rem (Int.abs v, 2) = 0 then
                  let
                    val t0Int = IntInf.* (Rational.num t0, Rational.den t0)
                    val uDisc = pariCoreDisc (IntInf.* (t0Int, #u0 h))
                    val kro = ArithFn.kronecker (uDisc, p)
                    val lin2 = Vector.fromList [Rational.one, Rational.fromIntInf (IntInf.* (IntInf.fromInt (Int.~ kro), q))]
                    val degNow = Int.min (bLim, Vector.length e0)
                    val eMul = ratVecToIntVec (ratPolyMulTrunc (intVecToRatVec e0, lin2, Int.+ (degNow, 1)))
                  in
                    (eMul, 0)
                  end
                else (e0, pFInit)
              end
            else (e0, pFInit)
        in
          (trimTrailingZeroInt eFinal, pFFinal)
        end
      else if bLim <= halfD then
        (trimTrailingZeroInt (ratVecToIntVec sExp), 0)
      else
        let
          val sign = hgmSign (h, p, tRat)
        in
          (trimTrailingZeroInt (eFunEq (ratVecToIntVec sExp, p, deg, wt, sign, bLim)), 0)
        end
    end

  (* Tame Euler factor (Jordan): P(X)^{1/f} mod X^d in Z_p, lifted to Z. *)
  fun polySqrtnPadic (coeffs : padic vector, f : int, d : int, p : IntInf.int, prec : int) : padic vector =
    if f = 1 then coeffs
    else
      let
        (* coeffs only has nonzero entries at multiples of f; write coeffs(X) = R(X^f) *)
        val degR = Int.quot (Int.- (d, 1), f)
        val rVec = Vector.tabulate (Int.+ (degR, 1), fn j =>
          let val idx = Int.* (j, f)
          in if idx < Vector.length coeffs then Vector.sub (coeffs, idx) else padicFromInt (z0, p, prec) end)
        (* Compute S(Y) = R(Y)^{1/f} mod Y^(degR+1) via log/exp or binomial series (1 + U)^{1/f}:
           U = R - 1 has U(0) = 0 so U^(degR+1) = 0! Exact finite sum of length <= degR! *)
        val uArr = Array.tabulate (Int.+ (degR, 1), fn j =>
          if j = 0 then padicZero (p, Int.+ (prec, 10)) else Vector.sub (rVec, j))
        fun mulPoly (a : padic vector, b : padic vector) : padic vector =
          let
            val n = Int.+ (degR, 1)
            val out = Array.array (n, padicZero (p, Int.+ (prec, 10)))
            fun li i =
              if i >= n then ()
              else
                let
                  val ai = Vector.sub (a, i)
                  fun lj j =
                    if Int.+ (i, j) >= n then ()
                    else
                      let val k = Int.+ (i, j)
                      in
                        Array.update (out, k, padicAdd (Array.sub (out, k), padicMul (ai, Vector.sub (b, j))));
                        lj (Int.+ (j, 1))
                      end
                in
                  if #u ai <> z0 then lj 0 else ();
                  li (Int.+ (i, 1))
                end
          in
            li 0;
            Array.vector out
          end
        val uVec = Array.vector uArr
        val oneP = padicFromInt (z1, p, #prec (Vector.sub (rVec, 0)))
        val accArr = Array.array (Int.+ (degR, 1), padicZero (p, #prec oneP))
        val () = Array.update (accArr, 0, oneP)
        val fInf = IntInf.fromInt f
        fun loopK (k, uPow, binCoeff) =
          if k > degR then ()
          else
            let
              val uPow' = mulPoly (uPow, uVec)
              (* binCoeff_k = binCoeff_{k-1} * (1/f - (k-1)) / k = binCoeff_{k-1} * (1 - (k-1)*f) / (f * k) *)
              val numFactor = IntInf.- (z1, IntInf.* (IntInf.fromInt (Int.- (k, 1)), fInf))
              val denFactor = IntInf.* (fInf, IntInf.fromInt k)
              val bc' = padicDivInt (padicMul (binCoeff, padicFromInt (numFactor, p, #prec binCoeff)), denFactor)
              fun addTerm i =
                if i > degR then ()
                else
                  (Array.update (accArr, i,
                     padicAdd (Array.sub (accArr, i), padicMul (bc', Vector.sub (uPow', i))));
                   addTerm (Int.+ (i, 1)))
            in
              addTerm k;
              loopK (Int.+ (k, 1), uPow', bc')
            end
        val unitPoly = Vector.tabulate (Int.+ (degR, 1), fn i => if i = 0 then oneP else padicZero (p, #prec oneP))
        val () = loopK (1, unitPoly, padicFromInt (z1, p, Int.+ (prec, 10)))
      in
        Vector.tabulate (d, fn j =>
          if Int.rem (j, f) = 0 then Array.sub (accArr, Int.quot (j, f))
          else padicZero (p, #prec oneP))
      end

  fun jordanTame (h : t, t0Rat : Rational.t, m : int, p : IntInf.int) : IntInf.int vector =
    if m = 1 then
      let
        val eb = #cycloB h
        val b1 = if Vector.length eb > 1 then Vector.sub (eb, 1) else 0
        val e = Int.- (#wt h, b1)
        val c1 = IntInf.~ (powIntInf (p, Int.div (Int.+ (e, 1), 2)))
      in
        Vector.fromList [z1, c1]
      end
    else
      let
        val phim = eulerPhiSmall m
        val mInf = IntInf.fromInt m
        val f = ordMod (p, mInf)
        val d = Int.+ (phim, 1)
        val qInf = checkTracePf ("Hgm.jordanTame", p, f)
        val qm = IntInf.quot (IntInf.- (qInf, z1), mInf)
        val vList = List.filter (fn r => not (r = z0)) (List.tabulate (m, fn j =>
          if j > 0 andalso gcdInt (j, m) = 1 then IntInf.* (IntInf.fromInt j, qm) else z0))
        val dfp = getDfp (h, p, f)
        (* Extra working digits if p divides f so binomial series for P^{1/f} never loses dfp digits *)
        val (vf, _) = valuation (IntInf.fromInt f, p)
        val dfpWork = Int.+ (dfp, Int.* (Int.+ (vf, 1), Int.+ (Int.quot (phim, Int.max (1, f)), 2)))
        val cList = hgmCallAtV (h, p, f, dfpWork, vList)
        val tPadic = padicTeichUnit (padicFromRat (t0Rat, p, dfpWork))
        val pArr = Array.array (d, padicZero (p, dfpWork))
        val () = Array.update (pArr, 0, padicFromInt (z1, p, dfpWork))
        fun mulOneMinusCxf (vIdx, cVal) =
          let
            val coeff = padicMul (padicPowInf (tPadic, vIdx), cVal)
            fun decK k =
              if k < f then ()
              else
                let
                  val prev = Array.sub (pArr, Int.- (k, f))
                  val subTerm = padicMul (prev, coeff)
                in
                  Array.update (pArr, k, padicSub (Array.sub (pArr, k), subTerm));
                  decK (Int.- (k, 1))
                end
          in
            decK (Int.- (d, 1))
          end
        val () = ListPair.app mulOneMinusCxf (vList, cList)
        val sVec = polySqrtnPadic (Array.vector pArr, f, d, p, dfpWork)
      in
        trimTrailingZeroInt (Vector.map (fn pv =>
          padicCenterLift (padicTrunc (pv, dfp))) sVec)
      end

  fun mulIntVec (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val out = Array.array (Int.- (Int.+ (la, lb), 1), z0)
      fun li i =
        if i >= la then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun lj j =
              if j >= lb then ()
              else
                let val k = Int.+ (i, j)
                in
                  Array.update (out, k, IntInf.+ (Array.sub (out, k), IntInf.* (ai, Vector.sub (b, j))));
                  lj (Int.+ (j, 1))
                end
          in
            if ai <> z0 then lj 0 else ();
            li (Int.+ (i, 1))
          end
    in
      li 0;
      trimTrailingZeroInt (Array.vector out)
    end

  fun eulfacTameInit (h : t, v : int) : int vector =
    if v < 0 then #cycloB h else #cycloA h

  fun tameExpo (h : t, v : int) : int =
    if v = 0 then #deg h
    else
      let
        val wVec = eulfacTameInit (h, v)
        val lw = Vector.length wVec
        fun loop (m, eAcc) =
          if m >= lw then eAcc
          else if Vector.sub (wVec, m) <> 0 andalso Int.rem (v, m) = 0 then
            loop (Int.+ (m, 1), Int.+ (eAcc, eulerPhiSmall m))
          else loop (Int.+ (m, 1), eAcc)
      in
        Int.- (#deg h, loop (1, 0))
      end

  fun jordanTameExpo (h : t, v : int, t0Rat : Rational.t, p : IntInf.int) : IntInf.int vector * int =
    let
      val wVec = eulfacTameInit (h, v)
      val lw = Vector.length wVec
      fun loop (m, pAcc, eAcc) =
        if m >= lw then (pAcc, Int.- (#deg h, eAcc))
        else if Vector.sub (wVec, m) <> 0 andalso Int.rem (v, m) = 0 then
          loop (Int.+ (m, 1), mulIntVec (pAcc, jordanTame (h, t0Rat, m, p)), Int.+ (eAcc, eulerPhiSmall m))
        else loop (Int.+ (m, 1), pAcc, eAcc)
    in
      loop (1, Vector.fromList [z1], 0)
    end

  fun checkSingularT (oper : string, tRat : Rational.t) : unit =
    if Rational.isZero tRat orelse ratIsOne tRat then
      MathError.raiseError (MathError.Domain, oper, "t cannot be 0 or 1")
    else ()

  fun eulerFactorLimit (h : t, tRat : Rational.t, p : IntInf.int, dLim : int, raiseBad : bool) : IntInf.int vector * int =
    let
      val cls = hgmClass (h, p, tRat)
    in
      case cls of
        C_TAME0 =>
          let val (v, t0) = ratVal (tRat, p)
          in jordanTameExpo (h, v, t0, p) end
      | C_BAD =>
          if raiseBad then
            MathError.raiseError (MathError.Domain, "Hgm.eulerFactor", "wild prime requires toLFun")
          else (Vector.fromList [z1], 0)
      | _ => frobPolTrunc (h, tRat, cls, p, dLim)
    end

  fun applyTwistToEulerVec (d0 : IntInf.int, p : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
    if d0 = z1 then v
    else
      let
        val kro = ArithFn.kronecker (d0, p)
      in
        if kro = 0 then Vector.fromList [z1]
        else if kro = 1 then v
        else Vector.mapi (fn (k, c) => if Int.rem (k, 2) = 1 then IntInf.~ c else c) v
      end

  fun eulerFactor (h : t, tRat : Rational.t, p : IntInf.int) : IntPoly.t =
    let
      val () = checkSingularT ("Hgm.eulerFactor", tRat)
      val () =
        if p <= z1 orelse not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Hgm.eulerFactor", "p must be prime")
        else ()
      val tEff = if #swap h then Rational.inv tRat else tRat
      val (vec, _) = eulerFactorLimit (h, tEff, p, #deg h, true)
      val twisted = applyTwistToEulerVec (#twistDisc h, p, vec)
    in
      IntPoly.fromCoeffs twisted
    end

  fun dirInvAtF (ef : IntInf.int vector, f : int) : IntInf.int =
    let
      val invR = ratPolyInvTrunc (intVecToRatVec ef, Int.+ (f, 1))
      val c = Vector.sub (invR, f)
    in
      if Rational.den c = z1 then Rational.num c
      else MathError.raiseError (MathError.Domain, "Hgm.coef", "non-integral Dirichlet coefficient")
    end

  fun coef (h : t, tRat : Rational.t, n : IntInf.int) : IntInf.int =
    let
      val () = checkSingularT ("Hgm.coef", tRat)
      val () =
        if n <= z0 then
          MathError.raiseError (MathError.Domain, "Hgm.coef", "n must be positive")
        else ()
      val tEff = if #swap h then Rational.inv tRat else tRat
      val facs = #factors (FactorInt.factorInt n)
      val d0 = #twistDisc h
      val kroN = if d0 = z1 then 1 else ArithFn.kronecker (d0, n)
    in
      if kroN = 0 then z0
      else
        let
          val raw = List.foldl (fn ((p, f), acc) =>
            let
              val cls = hgmClass (h, p, tEff)
              val () =
                if cls = C_BAD then
                  MathError.raiseError (MathError.Domain, "Hgm.coef", "coef not available at bad prime")
                else ()
              val (ef, _) = eulerFactorLimit (h, tEff, p, f, true)
            in
              IntInf.* (acc, dirInvAtF (ef, f))
            end) z1 facs
        in
          if kroN < 0 then IntInf.~ raw else raw
        end
    end

  fun coefsWithModif (h : t, tRat : Rational.t, maxN : int, badPolys : (IntInf.int * IntInf.int vector) list) : IntInf.int vector =
    if maxN < 0 then
      MathError.raiseError (MathError.Domain, "Hgm.coefs", "maxN must be non-negative")
    else if maxN > maxCoefsN then
      MathError.raiseError (MathError.Budget, "Hgm.coefs", "maxN exceeds supported bound (2000000)")
    else if maxN = 0 then Vector.fromList []
    else
      let
        val () = checkSingularT ("Hgm.coefs", tRat)
        val arr = Array.array (Int.+ (maxN, 1), z0)
        val () = Array.update (arr, 1, z1)
        val primes = Prime.primesInRange (z2, IntInf.fromInt maxN)
        fun lookupBad p =
          case List.find (fn (bp, _) => bp = p) badPolys of
            SOME (_, poly) => SOME poly
          | NONE => NONE
        fun logP (n, p) =
          let
            fun go (cur, e) =
              if IntInf.> (cur, IntInf.fromInt n) then e
              else go (IntInf.* (cur, p), Int.+ (e, 1))
          in
            go (p, 0)
          end
        val d0 = #twistDisc h
        val () = Vector.app (fn p =>
          let
            val pInt = IntInf.toInt p
            val dMax = logP (maxN, p)
            val badOpt = lookupBad p
            val kroP =
              if d0 = z1 orelse Option.isSome badOpt then 1
              else ArithFn.kronecker (d0, p)
          in
            if kroP = 0 then ()
            else
              let
                val ef =
                  case badOpt of
                    SOME poly => poly
                  | NONE => #1 (eulerFactorLimit (h, tRat, p, dMax, false))
                val invR = ratPolyInvTrunc (intVecToRatVec ef, Int.+ (dMax, 1))
                val pPows = Array.array (Int.+ (dMax, 1), 1)
                val () =
                  let
                    fun fill k =
                      if k > dMax then ()
                      else
                        (Array.update (pPows, k, Int.* (Array.sub (pPows, Int.- (k, 1)), pInt));
                         fill (Int.+ (k, 1)))
                  in
                    fill 1
                  end
                val cPows = Vector.tabulate (Int.+ (dMax, 1), fn k =>
                  let
                    val r = Vector.sub (invR, k)
                    val base = if Rational.den r = z1 then Rational.num r else z0
                  in
                    if kroP < 0 andalso Int.rem (k, 2) = 1 then IntInf.~ base else base
                  end)
                val () =
                  let
                    fun fillK k =
                      if k > dMax then ()
                      else
                        (Array.update (arr, Array.sub (pPows, k), Vector.sub (cPows, k));
                         fillK (Int.+ (k, 1)))
                  in
                    fillK 1
                  end
                (* Multiplicative sieve: iterate k over prime powers, m = 2 .. maxN div p^k *)
                fun loopK k =
                  if k > dMax then ()
                  else
                    let
                      val pk = Array.sub (pPows, k)
                      val ck = Vector.sub (cPows, k)
                      val maxM = Int.quot (maxN, pk)
                      fun fillM m =
                        if m > maxM then ()
                        else
                          let val am = Array.sub (arr, m) in
                            if am <> z0 andalso Int.rem (m, pInt) <> 0 then
                              Array.update (arr, Int.* (m, pk), IntInf.* (am, ck))
                            else ();
                            fillM (Int.+ (m, 1))
                          end
                    in
                      if ck <> z0 then fillM 2 else ();
                      loopK (Int.+ (k, 1))
                    end
              in
                loopK 1
              end
          end) primes
      in
        Vector.tabulate (maxN, fn i => Array.sub (arr, Int.+ (i, 1)))
      end

  fun coefs (h : t, tRat : Rational.t, maxN : int) : IntInf.int vector =
    if maxN < 0 then
      MathError.raiseError (MathError.Domain, "Hgm.coefs", "maxN must be non-negative")
    else if maxN > maxCoefsN then
      MathError.raiseError (MathError.Budget, "Hgm.coefs", "maxN exceeds supported bound (2000000)")
    else if maxN = 0 then Vector.fromList []
    else
      let
        val () = checkSingularT ("Hgm.coefs", tRat)
        val tEff = if #swap h then Rational.inv tRat else tRat
      in
        coefsWithModif (h, tEff, maxN, [])
      end

  (* ---- L-function data and wild-prime solver (Parts VIII & IX) ---- *)

  fun hgmFindVga (h : t, tRat : Rational.t) : int list =
    let
      val hodge = #hodge h
      val wt = #wt h
      val wt2 = Int.div (Int.- (wt, 1), 2)
      val fl = ratIsOne tRat
      fun gaCFac (pCnt, mCnt, cShift) =
        List.tabulate (pCnt, fn _ => Int.~ cShift) @
        List.tabulate (mCnt, fn _ => Int.- (1, cShift))
      fun loopI (i, acc) =
        if i > wt2 then acc
        else
          let
            val h0 = Vector.sub (hodge, i)
            val h1 = if fl andalso Int.* (2, i) = Int.- (wt, 1) then Int.- (h0, 1) else h0
          in
            if h1 > 0 then loopI (Int.+ (i, 1), gaCFac (h1, h1, i) @ acc)
            else loopI (Int.+ (i, 1), acc)
          end
      val acc0 = loopI (0, [])
      val accFinal =
        if Int.rem (wt, 2) = 0 then
          let
            val hMid = Vector.sub (hodge, Int.+ (wt2, 1))
            val hp0 = Int.quot (hMid, 2)
            val tGe0 = Rational.compare (tRat, Rational.zero) <> LESS
            val tLe1 = Rational.compare (tRat, Rational.one) <> GREATER
            val (hp1, hm1) =
              if not fl then
                let
                  val (hp', hm') =
                    if Int.rem (hMid, 2) = 1 then
                      if tGe0 andalso tLe1 then (hp0, Int.+ (hp0, 1))
                      else (Int.+ (hp0, 1), hp0)
                    else
                      if not tLe1 then (Int.+ (hp0, 1), Int.- (hp0, 1))
                      else (hp0, hp0)
                in
                  if Int.rem (Int.abs (Int.+ (#tt h, Int.+ (wt2, 1))), 2) = 1 then (hm', hp')
                  else (hp', hm')
                end
              else
                let
                  val h' = Int.- (hMid, 1)
                  val hp' = hp0
                  val hm' = Int.- (h', hp0)
                in
                  if Int.rem (h', 2) = 1 andalso Int.rem (Int.abs (Int.+ (#tt h, Int.+ (wt2, 1))), 2) = 1
                  then (hm', hp') else (hp', hm')
                end
          in
            if hp1 > 0 orelse hm1 > 0 then gaCFac (hp1, hm1, Int.+ (wt2, 1)) @ acc0
            else acc0
          end
        else acc0
    in
      sortByCmp Int.compare accFinal
    end

  fun primeDivisorsInf (n : IntInf.int) : IntInf.int list =
    if n = z0 then []
    else List.map #1 (#factors (FactorInt.factorInt (IntInf.abs n)))

  fun hgmLfunInfty (h : t, tRat : Rational.t)
      : {vga : int list, k : int, badPrimes : IntInf.int list, condTame : IntInf.int} =
    let
      val vga = hgmFindVga (h, tRat)
      val t1 = Rational.- (tRat, Rational.one)
      val badAll = primeDivisorsInf (#bad h)
      val k = Int.+ (#wt h, 1)
      fun notInBad p = not (List.exists (fn b => b = p) badAll)
      val t1Primes =
        if Rational.isZero t1 then []
        else
          let
            val facs = #factors (FactorInt.factorInt (IntInf.abs (Rational.num t1)))
          in
            if Int.rem (k, 2) = 0 then
              List.map #1 (List.filter (fn (p, _) => notInBad p) facs)
            else
              List.map #1 (List.filter (fn (p, e) => Int.rem (e, 2) = 1 andalso notInBad p) facs)
          end
      val cond1 = List.foldl IntInf.* z1 t1Primes
      val t0Raw = primeDivisorsInf (Rational.num tRat) @ primeDivisorsInf (Rational.den tRat)
      fun dedup [] = []
        | dedup (x :: xs) = if List.exists (fn y => y = x) xs then dedup xs else x :: dedup xs
      val t0Primes = dedup (List.filter notInBad t0Raw)
      val condTame = List.foldl (fn (p, acc) =>
        let
          val (v, _) = ratVal (tRat, p)
          val e = tameExpo (h, v)
        in
          IntInf.* (powIntInf (p, e), acc)
        end) cond1 t0Primes
      val wildPrimes = List.filter (fn p => hgmClass (h, p, tRat) = C_BAD) badAll
    in
      {vga = vga, k = k, badPrimes = wildPrimes, condTame = condTame}
    end

  fun isPoleHeuristic (h : t, tRat : Rational.t, badPrimes : IntInf.int list, k : int, vga : int list) : bool =
    let
      val k2 = Int.quot (Int.- (k, 1), 2)
    in
      if Int.rem (k, 2) = 0 orelse not (List.exists (fn g => g = Int.~ k2) vga) then false
      else
        let
          val primesVec = Prime.primesInRange (z2, IntInf.fromInt 180)
          val primes = Vector.foldr op:: [] primesVec
          val first40 = if List.length primes > 40 then List.take (primes, 40) else primes
          val maxP = IntInf.toInt (List.last first40)
          val an = coefsWithModif (h, tRat, maxP, [])
          val expHalf = Real.fromInt k2
          val isDeg1 = List.length vga = 1
          val (sumAcc, cnt, allEq) = List.foldl (fn (p, (acc, c, eqAcc)) =>
            let
              val (vt, _) = ratVal (tRat, p)
              val isBad = List.exists (fn bp => bp = p) badPrimes
            in
              if vt = 0 andalso not isBad then
                let
                  val apInf = Vector.sub (an, Int.- (IntInf.toInt p, 1))
                  val eqNow = eqAcc andalso (apInf = powIntInf (p, k2))
                  val apR = BigFloat.toReal (BigFloat.ToNearestEven, BigFloat.fromIntInf apInf)
                  val pR = Real.fromInt (IntInf.toInt p)
                  val term = apR / Math.pow (pR, expHalf)
                in
                  (acc + term, Int.+ (c, 1), eqNow)
                end
              else (acc, c, eqAcc)
            end) (0.0, 0, true) first40
        in
          if cnt <= 0 then false
          else if isDeg1 then allEq
          else (sumAcc / Real.fromInt cnt) > 0.5
        end
    end

  fun isqrtInf (n : IntInf.int) : IntInf.int =
    if n <= z0 then z0
    else
      let
        fun newton x =
          let
            val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), z2)
          in
            if IntInf.>= (y, x) then x else newton y
          end
      in
        newton n
      end

  fun ceilSqrtInf (n : IntInf.int) : IntInf.int =
    if n <= z0 then z0
    else
      let val r = isqrtInf n in
        if IntInf.* (r, r) = n then r else IntInf.+ (r, z1)
      end

  (* Enumerate Weil polynomials for prime p, degree d (0..4), weight w. *)
  fun listWeilAtW (d : int, p : IntInf.int, w : int) : IntInf.int vector list =
    if d = 0 then [Vector.fromList [z1]]
    else if Int.rem (d, 2) = 1 then
      if Int.rem (w, 2) = 1 then []
      else
        let
          val subs = listWeilAtW (Int.- (d, 1), p, w)
          val pw2 = powIntInf (p, Int.quot (w, 2))
          val linMinus = Vector.fromList [z1, IntInf.~ pw2]
          val linPlus = Vector.fromList [z1, pw2]
        in
          List.map (fn s => mulIntVec (linMinus, s)) subs @
          List.map (fn s => mulIntVec (linPlus, s)) subs
        end
    else if d = 2 then
      let
        val q = powIntInf (p, w)
        val () =
          if IntInf.> (q, IntInf.fromInt 1000000) then
            MathError.raiseError (MathError.Budget, "Hgm.toLFun", "wild Weil enumeration exceeded bound")
          else ()
        val s = IntInf.toInt (isqrtInf (IntInf.* (IntInf.fromInt 4, q)))
        fun loop (a, acc) =
          if a > s then acc
          else loop (Int.+ (a, 1), Vector.fromList [z1, IntInf.fromInt a, q] :: acc)
        val mainList = loop (Int.~ s, [])
      in
        mainList @ [Vector.fromList [z1, z0, IntInf.~ q]]
      end
    else if d = 4 then
      let
        val q = powIntInf (p, w)
        val () =
          if IntInf.> (q, IntInf.fromInt 100000) then
            MathError.raiseError (MathError.Budget, "Hgm.toLFun", "wild Weil enumeration exceeded bound")
          else ()
        val q2 = IntInf.* (q, q)
        val s = IntInf.toInt (isqrtInf (IntInf.* (IntInf.fromInt 16, q)))
        val is2 = IntInf.toInt (isqrtInf (IntInf.* (IntInf.fromInt 4, q)))
        val twoQ = IntInf.* (z2, q)
        fun loopA (a, acc) =
          if a > s then acc
          else
            let
              val aInf = IntInf.fromInt a
              val mLowInf = IntInf.- (ceilSqrtInf (IntInf.* (IntInf.fromInt 4, IntInf.* (IntInf.* (aInf, aInf), q))), twoQ)
              val mHighInf = IntInf.+ (IntInf.quot (IntInf.* (aInf, aInf), IntInf.fromInt 4), twoQ)
              val aq = IntInf.* (aInf, q)
              fun loopB (bInf, bAcc) =
                if IntInf.> (bInf, mHighInf) then bAcc
                else
                  let
                    val pPos = Vector.fromList [z1, aInf, bInf, aq, q2]
                    val bAcc' =
                      if a > 0 then
                        Vector.fromList [z1, IntInf.~ aInf, bInf, IntInf.~ aq, q2] :: pPos :: bAcc
                      else pPos :: bAcc
                  in
                    loopB (IntInf.+ (bInf, z1), bAcc')
                  end
            in
              loopA (Int.+ (a, 1), loopB (mLowInf, acc))
            end
        val tmp = Vector.fromList [z1, z0, IntInf.~ q]
        fun loopIso (a, acc) =
          if a > is2 then acc
          else
            let
              val aInf = IntInf.fromInt a
              val p1 = mulIntVec (tmp, Vector.fromList [z1, aInf, q])
              val acc' =
                if a > 0 then mulIntVec (tmp, Vector.fromList [z1, IntInf.~ aInf, q]) :: p1 :: acc
                else p1 :: acc
            in
              loopIso (Int.+ (a, 1), acc')
            end
      in
        loopA (0, []) @ loopIso (0, [])
      end
    else
      MathError.raiseError (MathError.Unsupported, "Hgm.toLFun", "wild Weil enumeration supports degree <= 4")

  fun listWeilAllW (d : int, p : IntInf.int, wMax : int) : IntInf.int vector list =
    let
      val top = if d = 0 then 0 else wMax
      fun loop (w, acc) =
        if w < 0 then acc
        else loop (Int.- (w, 1), listWeilAtW (d, p, w) @ acc)
    in
      loop (top, [])
    end

  fun dirDivZ (an : IntInf.int vector, denomByPrime : (IntInf.int * IntInf.int vector) list) : IntInf.int vector =
    let
      val nMax = Vector.length an
      val nMaxInf = IntInf.fromInt nMax
      val arr = Array.tabulate (nMax, fn i => Vector.sub (an, i))
      val () = List.app (fn (p, poly) =>
        let
          val dPoly = Int.- (Vector.length poly, 1)
        in
          if dPoly <= 0 orelse IntInf.> (p, nMaxInf) then ()
          else
            let
              val pInt = IntInf.toInt p
              (* Update n = p, 2p, ... in ascending order so arr[n/p^j - 1] already holds output *)
              fun loopN n =
                if n > nMax then ()
                else
                  let
                    fun subJ (j, q, acc) =
                      if j > dPoly orelse Int.rem (q, pInt) <> 0 then acc
                      else
                        let
                          val qNext = Int.quot (q, pInt)
                          val cj = Vector.sub (poly, j)
                          val acc' =
                            if cj = z0 then acc
                            else IntInf.- (acc, IntInf.* (cj, Array.sub (arr, Int.- (qNext, 1))))
                        in
                          subJ (Int.+ (j, 1), qNext, acc')
                        end
                    val idx = Int.- (n, 1)
                    val () = Array.update (arr, idx, subJ (1, n, Array.sub (arr, idx)))
                  in
                    loopN (Int.+ (n, pInt))
                  end
            in
              loopN pInt
            end
        end) denomByPrime
    in
      Array.vector arr
    end

  fun twistGammaOdd (vga : int list, wt : int) : int list =
    let
      val sorted = sortByCmp Int.compare vga
      val arr = Array.fromList (List.map SOME sorted)
      val n = Array.length arr
      fun process (i, acc) =
        if i < 0 then sortByCmp Int.compare acc
        else
          case Array.sub (arr, i) of
            NONE => process (Int.- (i, 1), acc)
          | SOME a =>
              let val nVal = Int.+ (wt, Int.* (2, a)) in
                if nVal > 2 then
                  let
                    val b = Int.- (a, 1)
                    fun findPartner j =
                      if j < 0 then NONE
                      else
                        case Array.sub (arr, j) of
                          SOME v => if v = b then SOME j else findPartner (Int.- (j, 1))
                        | NONE => findPartner (Int.- (j, 1))
                  in
                    case findPartner (Int.- (i, 1)) of
                      SOME pj => (Array.update (arr, pj, NONE); process (Int.- (i, 1), b :: a :: acc))
                    | NONE => MathError.raiseError (MathError.Unsupported, "Hgm.toLFun", "unpaired gamma shift for odd twist")
                  end
                else if nVal = 0 then process (Int.- (i, 1), Int.+ (a, 1) :: acc)
                else if nVal = 2 then process (Int.- (i, 1), Int.- (a, 1) :: acc)
                else MathError.raiseError (MathError.Unsupported, "Hgm.toLFun", "unsupported gamma shift for odd twist")
              end
    in
      process (Int.- (n, 1), [])
    end

  (* Fast closed-form inverse Mellin evaluator for degree 1 and paired degree 2,
     falling back to SpecialBall.gammaMellinInv otherwise. *)
  fun makeMellinKernel (wp : int, vgaWork : int list) : RealBall.t -> ComplexBall.t =
    case vgaWork of
      [a0] =>
        let
          val piB = RealConst.pi wp
        in
          fn x =>
            let
              val xp = if a0 = 0 then RealBall.one else RealBall.powInt wp (x, IntInf.fromInt a0)
              val ex = RealElem.exp wp (RealBall.neg (RealBall.mul wp (piB, RealBall.sqr wp x)))
            in
              ComplexBall.fromRealBall (RealBall.mul2Exp (RealBall.mul wp (xp, ex), z1))
            end
        end
    | [a0, a1] =>
        if a1 = Int.+ (a0, 1) then
          let
            val tauB = RealConst.tau wp
          in
            fn x =>
              let
                val xp = if a0 = 0 then RealBall.one else RealBall.powInt wp (x, IntInf.fromInt a0)
                val ex = RealElem.exp wp (RealBall.neg (RealBall.mul wp (tauB, x)))
              in
                ComplexBall.fromRealBall (RealBall.mul2Exp (RealBall.mul wp (xp, ex), z1))
              end
          end
        else
          let
            val vgaCB = List.map ComplexBall.fromInt vgaWork
            val mellinK = SpecialBall.gammaMellinInvInit wp {gammaShifts = vgaCB, derivOrder = 0}
          in
            fn x => SpecialBall.gammaMellinInv wp (mellinK, ComplexBall.fromRealBall x)
          end
    | _ =>
        let
          val vgaCB = List.map ComplexBall.fromInt vgaWork
          val mellinK = SpecialBall.gammaMellinInvInit wp {gammaShifts = vgaCB, derivOrder = 0}
        in
          fn x => SpecialBall.gammaMellinInv wp (mellinK, ComplexBall.fromRealBall x)
        end

  fun isEasyVga (vgaWork : int list) : bool =
    case vgaWork of
      [_] => true
    | [a0, a1] => a1 = Int.+ (a0, 1)
    | _ => false

  fun makeCachedHgmSpec (h : t, tEff : Rational.t, k : int,
                         nCond : IntInf.int, vgaNow : int list,
                         badPols : (IntInf.int * IntInf.int vector) list,
                         epsOpt : ComplexBall.t option,
                         polesOpt : LSeries.polar_part list) : LSeries.spec =
    let
      val lastMax = ref 0
      val lastVec : ComplexBall.t vector ref = ref (Vector.fromList [])
      fun anFn (_ : int) (n : int) : ComplexBall.t vector =
        if n <= 0 then Vector.fromList []
        else if n <= !lastMax then
          Vector.tabulate (n, fn i => Vector.sub (!lastVec, i))
        else
          let
            val v = Vector.map ComplexBall.fromIntInf (coefsWithModif (h, tEff, n, badPols))
          in
            lastMax := n;
            lastVec := v;
            v
          end
      val vgaCB = List.map ComplexBall.fromInt vgaNow
    in
      {
        an = anFn,
        dualAn = NONE,
        gammaShifts = vgaCB,
        weight = k,
        conductor = RealBall.fromIntInf nCond,
        rootNumber = epsOpt,
        poles = polesOpt
      }
    end

  fun listConductors (badPrimes : IntInf.int list, achi : int list,
                      minC : IntInf.int, maxC : IntInf.int) : IntInf.int list =
    let
      fun powersUpTo (p, minE) =
        let
          val startP = powIntInf (p, minE)
          fun go (cur, acc) =
            if IntInf.> (cur, maxC) then List.rev acc
            else go (IntInf.* (cur, p), cur :: acc)
        in
          go (startP, [])
        end
      val perPrime = ListPair.map powersUpTo (badPrimes, achi)
      fun mulCands ([], acc) = acc
        | mulCands (ps :: rest, acc) =
            let
              val next = List.concat (List.map (fn a =>
                List.mapPartial (fn b =>
                  let val m = IntInf.* (a, b)
                  in if IntInf.<= (m, maxC) then SOME m else NONE end) ps) acc)
            in
              mulCands (rest, next)
            end
      val all = List.filter (fn c => IntInf.>= (c, minC)) (mulCands (perPrime, [z1]))
    in
      sortByCmp IntInf.compare all
    end

  fun toLFunBase (h : t, tRat : Rational.t) : LFun.t =
    let
      val prec = 64
      val {vga, k, badPrimes, condTame} = hgmLfunInfty (h, tRat)
      val pole = isPoleHeuristic (h, tRat, badPrimes, k, vga)
      val deg = List.length vga
      val k2 = Int.quot (Int.- (k, 1), 2)
      fun makeSpec (nCond : IntInf.int, vgaNow : int list, badPols : (IntInf.int * IntInf.int vector) list,
                    epsOpt : ComplexBall.t option, polesOpt : LSeries.polar_part list) : LSeries.spec =
        makeCachedHgmSpec (h, tRat, k, nCond, vgaNow, badPols, epsOpt, polesOpt)
      val poleLoc = ComplexBall.fromInt (Int.quot (Int.+ (k, 1), 2))
      val polesList = if pole then [{pole = poleLoc, principalPart = []}] else []
    in
      if pole andalso deg = 1 then
        let
          val badR = List.map (fn p => (p, Vector.fromList [z1, IntInf.~ (powIntInf (p, k2))])) badPrimes
        in
          LFun.create (makeSpec (z1, vga, badR, SOME ComplexBall.one, polesList))
        end
      else if List.null badPrimes then
        let
          val spec0 = makeSpec (condTame, vga, [], NONE, polesList)
          val box = {
            center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
            halfWidth = RealBall.zero,
            tMax = RealBall.zero,
            derivOrder = 0
          }
          val hL = LSeries.init prec (spec0, box)
          val rr = #value (LSeries.rootRes prec hL)
          val finalSpec : LSeries.spec = {
            an = #an spec0,
            dualAn = NONE,
            gammaShifts = #gammaShifts spec0,
            weight = k,
            conductor = #conductor spec0,
            rootNumber = SOME (#rootNumber rr),
            poles = #poles rr
          }
        in
          LFun.create finalSpec
        end
      else
        (* Search wild primes (lfunhgmwild) *)
        let
          val nc = hgmCharCond (h, tRat)
          val achi = List.map (fn p => #1 (valuation (nc, p))) badPrimes
          val (vgaWork, dWork) =
            if pole then
              let
                fun removeOne (_, []) = []
                  | removeOne (x, y :: ys) = if x = y then ys else y :: removeOne (x, ys)
              in
                (removeOne (Int.~ k2, vga), Int.- (deg, 1))
              end
            else (vga, deg)
          val vF = List.map (fn p =>
            let
              val polys = List.concat (List.tabulate (Int.+ (dWork, 1), fn j => listWeilAllW (j, p, Int.- (k, 1))))
            in
              List.map (fn poly =>
                let
                  val dF = Int.- (Vector.length poly, 1)
                  val lc = Vector.sub (poly, dF)
                  val (vLc, _) = valuation (lc, p)
                  val dSum = Int.- (Int.* (dF, k), Int.* (2, vLc))
                in
                  (poly, dF, dSum)
                end) polys
            end) badPrimes
          val totalCombos = List.foldl (fn (cands, acc) =>
            let
              val nC = IntInf.fromInt (List.length cands)
              val next = IntInf.* (acc, nC)
            in
              if IntInf.> (next, IntInf.fromInt maxWeilCombos) then
                MathError.raiseError (MathError.Budget, "Hgm.toLFun", "wild Euler factor search space exceeds budget")
              else next
            end) z1 vF
          val _ = totalCombos
          (* Enumerate combinations across badPrimes sorted by total degree *)
          fun allCombos [] = [(0, [])]
            | allCombos ((p, cands) :: rest) =
                let
                  val tails = allCombos rest
                in
                  List.concat (List.map (fn (poly, dF, dSum) =>
                    List.map (fn (tDeg, tList) => (Int.+ (dF, tDeg), (p, poly, dF, dSum) :: tList)) tails) cands)
                end
          val vM = sortByCmp (fn ((d1, _), (d2, _)) => Int.compare (d1, d2))
                     (allCombos (ListPair.zip (badPrimes, vF)))
          val badProd = List.foldl IntInf.* z1 badPrimes
          val precScan = if dWork >= 3 then 24 else 36
          val wp =
            if isEasyVga vgaWork then 48
            else if dWork >= 3 then 112
            else 64
          val t0 = RealBall.fromRational wp (Rational.make (IntInf.fromInt 11, IntInf.fromInt 10))
          val t0Inv = RealBall.inv wp t0
          val evalMellin = makeMellinKernel (wp, vgaWork)
          val t0k = ComplexBall.fromRealBall (RealBall.powInt wp (t0, IntInf.fromInt k))
          val tol = RealBall.mul2Exp (RealBall.one, IntInf.fromInt (if dWork >= 3 then ~12 else ~18))
          fun searchWindow (minZ : IntInf.int, maxZ : IntInf.int) : IntInf.int * (IntInf.int * IntInf.int vector) list * ComplexBall.t =
            let
              val zList = listConductors (badPrimes, achi, minZ, maxZ)
            in
              if List.null zList then
                if IntInf.> (maxZ, IntInf.fromInt 65536) then
                  MathError.raiseError (MathError.Domain, "Hgm.toLFun", "wild conductor search exceeded bound")
                else searchWindow (IntInf.+ (maxZ, z1), IntInf.* (maxZ, IntInf.fromInt 4))
              else
                let
                  val maxN = IntInf.* (condTame, List.last zList)
                  val maxSpec = makeSpec (maxN, vgaWork, [], SOME ComplexBall.one, [])
                  val lim = LSeries.thetaCost precScan (maxSpec, t0Inv, 0)
                  val () =
                    if lim > maxCoefsN then
                      MathError.raiseError (MathError.Budget, "Hgm.toLFun", "wild conductor search requires too many coefficients")
                    else ()
                  val an0Raw = coefsWithModif (h, tRat, lim, [])
                  val an0 =
                    if pole then
                      let
                        val wDir = Vector.tabulate (lim, fn i =>
                          let val n = IntInf.fromInt (Int.+ (i, 1))
                          in if gcdInf (n, badProd) > z1 then z0 else powIntInf (n, k2) end)
                        fun dirDivZList (a : IntInf.int vector, w : IntInf.int vector) =
                          let
                            val len = Vector.length a
                            val out = Array.array (len, z0)
                            val () = Array.update (out, 0, Vector.sub (a, 0))
                            fun loopN n =
                              if n > len then ()
                              else
                                let
                                  fun sumDiv (d, acc) =
                                    if Int.* (d, d) > n then acc
                                    else if Int.rem (n, d) = 0 then
                                      let
                                        val q = Int.quot (n, d)
                                        val t1 = if d > 1 then
                                                   IntInf.* (Vector.sub (w, Int.- (d, 1)), Array.sub (out, Int.- (q, 1)))
                                                 else z0
                                        val t2 = if q <> d andalso q > 1 then
                                                   IntInf.* (Vector.sub (w, Int.- (q, 1)), Array.sub (out, Int.- (d, 1)))
                                                 else z0
                                      in
                                        sumDiv (Int.+ (d, 1), IntInf.+ (acc, IntInf.+ (t1, t2)))
                                      end
                                    else sumDiv (Int.+ (d, 1), acc)
                                in
                                  Array.update (out, Int.- (n, 1), IntInf.- (Vector.sub (a, Int.- (n, 1)), sumDiv (1, z0)));
                                  loopN (Int.+ (n, 1))
                                end
                          in
                            loopN 2;
                            Array.vector out
                          end
                      in
                        dirDivZList (an0Raw, wDir)
                      end
                    else an0Raw
                  fun tryNs [] = NONE
                    | tryNs (zVal :: zs) =
                        let
                          val nCand = IntInf.* (condTame, zVal)
                          val vals = List.map (fn p => #1 (valuation (nCand, p))) badPrimes
                          fun okCombo ([], [], []) = true
                            | okCombo ((_, _, dF, dSum) :: rs, aVal :: vs, achiVal :: acs) =
                                if aVal < Int.- (dWork, dF) then false
                                else if aVal > 0 andalso (
                                  dWork = dF orelse
                                  (dSum = dWork andalso Int.- (dWork, dF) <> aVal) orelse
                                  (dSum = Int.- (dWork, 1) andalso aVal <> Int.- (Int.+ (Int.- (dWork, dF), achiVal), 1) andalso not (ratIsOne tRat)))
                                then false
                                else okCombo (rs, vs, acs)
                            | okCombo _ = false
                          val eligible = List.filter (fn (_, combo) => okCombo (combo, vals, achi)) vM
                        in
                          if List.null eligible then tryNs zs
                          else
                            let
                              val scaleN = RealBall.rsqrt wp (RealBall.fromIntInf nCand)
                              val baseK = RealBall.mul wp (t0, scaleN)
                              val baseKi = RealBall.mul wp (t0Inv, scaleN)
                              val candSpec = makeSpec (nCand, vgaWork, [], SOME ComplexBall.one, [])
                              val limN = Int.min (lim, LSeries.thetaCost precScan (candSpec, t0Inv, 0))
                              val vecKCache : ComplexBall.t option array = Array.array (limN, NONE)
                              val vecKiCache : ComplexBall.t option array = Array.array (limN, NONE)
                              fun getK i =
                                case Array.sub (vecKCache, i) of
                                  SOME v => v
                                | NONE =>
                                    let
                                      val v = evalMellin (RealBall.mul wp (RealBall.fromInt (Int.+ (i, 1)), baseK))
                                    in
                                      Array.update (vecKCache, i, SOME v);
                                      v
                                    end
                              fun getKi i =
                                case Array.sub (vecKiCache, i) of
                                  SOME v => v
                                | NONE =>
                                    let
                                      val v = evalMellin (RealBall.mul wp (RealBall.fromInt (Int.+ (i, 1)), baseKi))
                                    in
                                      Array.update (vecKiCache, i, SOME v);
                                      v
                                    end
                              val an0Sub = Vector.tabulate (limN, fn i => Vector.sub (an0, i))
                              fun dotWithAn (getter, anVec) =
                                let
                                  fun go (i, acc) =
                                    if i >= limN then acc
                                    else
                                      let
                                        val ai = Vector.sub (anVec, i)
                                      in
                                        if ai = z0 then go (Int.+ (i, 1), acc)
                                        else go (Int.+ (i, 1),
                                               ComplexBall.add wp (acc, ComplexBall.mul wp (getter i, ComplexBall.fromIntInf ai)))
                                      end
                                in
                                  go (0, ComplexBall.zero)
                                end
                              fun tryCombos [] = NONE
                                | tryCombos ((_, combo) :: cs) =
                                    let
                                      val pPols = List.map (fn (p, poly, _, _) => (p, poly)) combo
                                      val anMod = dirDivZ (an0Sub, pPols)
                                      val sumK = dotWithAn (getK, anMod)
                                      val sumKi = dotWithAn (getKi, anMod)
                                      val den = ComplexBall.mul wp (t0k, sumK)
                                    in
                                      if ComplexBall.containsZero den then tryCombos cs
                                      else
                                        let
                                          val eno = ComplexBall.divide wp (sumKi, den)
                                          val diff1 = RealBall.abs (RealBall.sub wp (ComplexBall.abs wp eno, RealBall.one))
                                        in
                                          if RealBall.compare (diff1, tol) = SOME LESS then
                                            let
                                              val finalPols =
                                                if pole then
                                                  List.map (fn (p, poly) =>
                                                    (p, mulIntVec (poly, Vector.fromList [z1, IntInf.~ (powIntInf (p, k2))]))) pPols
                                                else pPols
                                              val epsRounded =
                                                if RealBall.containsZero (ComplexBall.im eno) then
                                                  case RealBall.roundInt (ComplexBall.re eno) of
                                                    SOME s => ComplexBall.fromIntInf s
                                                  | NONE => eno
                                                else eno
                                              val okVerify =
                                                let
                                                  val t1 = RealBall.fromRational wp (Rational.make (IntInf.fromInt 13, IntInf.fromInt 11))
                                                  val t1Inv = RealBall.inv wp t1
                                                  val base1 = RealBall.mul wp (t1, scaleN)
                                                  val base1i = RealBall.mul wp (t1Inv, scaleN)
                                                  fun evalAt b =
                                                    let
                                                      fun go (i, acc) =
                                                        if i >= limN then acc
                                                        else
                                                          let val ai = Vector.sub (anMod, i)
                                                          in if ai = z0 then go (Int.+ (i, 1), acc)
                                                             else
                                                               let
                                                                 val kv = evalMellin (RealBall.mul wp (RealBall.fromInt (Int.+ (i, 1)), b))
                                                               in
                                                                 go (Int.+ (i, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (kv, ComplexBall.fromIntInf ai)))
                                                               end
                                                          end
                                                    in
                                                      go (0, ComplexBall.zero)
                                                    end
                                                  val s1 = evalAt base1
                                                  val s1i = evalAt base1i
                                                  val t1k = ComplexBall.fromRealBall (RealBall.powInt wp (t1, IntInf.fromInt k))
                                                  val den1 = ComplexBall.mul wp (t1k, s1)
                                                  val passT1 =
                                                    if ComplexBall.containsZero den1 then false
                                                    else
                                                      let
                                                        val eno1 = ComplexBall.divide wp (s1i, den1)
                                                        val err1 = ComplexBall.abs wp (ComplexBall.sub wp (eno1, epsRounded))
                                                      in
                                                        RealBall.compare (err1, tol) = SOME LESS
                                                      end
                                                in
                                                  if not passT1 then false
                                                  else if dWork >= 3 orelse pole then true
                                                  else
                                                    let
                                                      val box = {
                                                        center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
                                                        halfWidth = RealBall.zero,
                                                        tMax = RealBall.zero,
                                                        derivOrder = 0
                                                      }
                                                      val checkSpec = makeSpec (nCand, vga, finalPols, SOME epsRounded, [])
                                                      val checkL = LSeries.init prec (checkSpec, box)
                                                    in
                                                      LSeries.checkFeq prec (checkL, NONE) < ~18
                                                    end
                                                end
                                            in
                                              if okVerify then
                                                SOME (nCand, finalPols, epsRounded)
                                              else tryCombos cs
                                            end
                                          else tryCombos cs
                                        end
                                    end
                            in
                              case tryCombos eligible of
                                SOME ans => SOME ans
                              | NONE => tryNs zs
                            end
                        end
                in
                  case tryNs zList of
                    SOME ans => ans
                  | NONE =>
                      if IntInf.> (maxZ, IntInf.fromInt 65536) then
                        MathError.raiseError (MathError.Domain, "Hgm.toLFun", "wild conductor search exceeded bound")
                      else searchWindow (IntInf.+ (maxZ, z1), IntInf.* (maxZ, IntInf.fromInt 4))
                end
            end
          val (nFound, finalPols, epsFound) = searchWindow (z1, IntInf.fromInt 64)
        in
          if pole then
            let
              val precRes = 96
              val specPre = makeSpec (nFound, vga, finalPols, SOME epsFound, polesList)
              val box = {
                center = RealBall.fromRational precRes (Rational.make (IntInf.fromInt k, z2)),
                halfWidth = RealBall.zero,
                tMax = RealBall.zero,
                derivOrder = 0
              }
              val hL = LSeries.init precRes (specPre, box)
              val rr = #value (LSeries.rootRes precRes hL)
              val finalSpec : LSeries.spec = {
                an = #an specPre,
                dualAn = NONE,
                gammaShifts = #gammaShifts specPre,
                weight = k,
                conductor = #conductor specPre,
                rootNumber = SOME epsFound,
                poles = #poles rr
              }
            in
              LFun.create finalSpec
            end
          else
            LFun.create (makeSpec (nFound, vga, finalPols, SOME epsFound, []))
        end
    end

  fun toLFun (h : t, tRat : Rational.t) : LFun.t =
    let
      val () = checkSingularT ("Hgm.toLFun", tRat)
      val tEff = if #swap h then Rational.inv tRat else tRat
      val d0 = #twistDisc h
    in
      if d0 = z1 then toLFunBase (h, tEff)
      else
        let
          val hBase : t =
            {
              valArr = #valArr h, vbeArr = #vbeArr h,
              valNum = #valNum h, valDen = #valDen h,
              vbeNum = #vbeNum h, vbeDen = #vbeDen h,
              cycloA = #cycloA h, cycloB = #cycloB h,
              vpolga = #vpolga h, vpolgaArr = #vpolgaArr h,
              mConst = #mConst h, bad = #bad h,
              hodge = #hodge h, tt = #tt h,
              deg = #deg h, wt = #wt h,
              offmpol = #offmpol h, signpar = #signpar h,
              u = #u h, u0 = #u0 h,
              swap = #swap h, twistDisc = z1
            }
          val lBase = toLFunBase (hBase, tEff)
          val pBase = LFun.params lBase
          val nBase =
            case RealBall.roundInt (#conductor pBase) of
              SOME n => n
            | NONE => z1
          val modD = IntInf.abs d0
        in
          if gcdInf (nBase, modD) = z1 then
            let
              val g = ZnStar.init modD
              val gens = ZnStar.gens g
              val cyc = AbelianGroup.invariants (ZnStar.abelianGroup g)
              val exps = ListPair.map (fn (gen, ord) =>
                if ArithFn.kronecker (d0, gen) < 0 then IntInf.quot (ord, z2) else z0) (gens, cyc)
              val chi = ZnStar.charFromVec (g, exps)
              val (gPrim, chiPrim) = ZnStar.charToPrimitive (g, chi)
            in
              LFun.twist (lBase, gPrim, chiPrim)
            end
          else
            (* Overlapping ramification: fast Mellin-based search including primes dividing d0 *)
            let
              val prec = 64
              val {vga, k, badPrimes, condTame} = hgmLfunInfty (h, tEff)
              val twistPrimes = primeDivisorsInf modD
              val badAll = sortByCmp IntInf.compare (
                badPrimes @ List.filter (fn p => not (List.exists (fn b => b = p) badPrimes)) twistPrimes)
              val vgaTw =
                if d0 > z0 then vga
                else twistGammaOdd (vga, #wt h)
              val pole = isPoleHeuristic (h, tEff, badAll, k, vgaTw)
              val deg = List.length vgaTw
              val k2 = Int.quot (Int.- (k, 1), 2)
              val poleLoc = ComplexBall.fromInt (Int.quot (Int.+ (k, 1), 2))
              val polesList = if pole then [{pole = poleLoc, principalPart = []}] else []
              fun makeSpec (nCond, vgaNow, badPols, epsOpt, polesOpt) =
                makeCachedHgmSpec (h, tEff, k, nCond, vgaNow, badPols, epsOpt, polesOpt)
            in
              if pole andalso deg = 1 then
                let
                  val badR = List.map (fn p => (p, Vector.fromList [z1, IntInf.~ (powIntInf (p, k2))])) badAll
                in
                  LFun.create (makeSpec (z1, vgaTw, badR, SOME ComplexBall.one, polesList))
                end
              else
                let
                  val condLeft = List.foldl (fn (p, acc) =>
                    let
                      val (v0, _) = valuation (condTame, p)
                    in
                      if List.exists (fn b => b = p) badAll then IntInf.quot (acc, powIntInf (p, v0))
                      else acc
                    end) condTame badAll
                  val (vgaWork, dWork) =
                    if pole then
                      let
                        fun removeOne (_, []) = []
                          | removeOne (x, y :: ys) = if x = y then ys else y :: removeOne (x, ys)
                      in
                        (removeOne (Int.~ k2, vgaTw), Int.- (deg, 1))
                      end
                    else (vgaTw, deg)
                  val vF = List.map (fn p =>
                    List.concat (List.tabulate (Int.+ (dWork, 1), fn j => listWeilAllW (j, p, Int.- (k, 1))))) badAll
                  val totalCombos = List.foldl (fn (cands, acc) =>
                    let
                      val nC = IntInf.fromInt (List.length cands)
                      val next = IntInf.* (acc, nC)
                    in
                      if IntInf.> (next, IntInf.fromInt maxWeilCombos) then
                        MathError.raiseError (MathError.Budget, "Hgm.toLFun", "twisted wild Euler factor search space exceeds budget")
                      else next
                    end) z1 vF
                  val _ = totalCombos
                  fun allCombos [] = [(0, [])]
                    | allCombos ((p, cands) :: rest) =
                        let val tails = allCombos rest
                        in List.concat (List.map (fn poly =>
                          let val dF = Int.- (Vector.length poly, 1)
                          in List.map (fn (td, tList) => (Int.+ (dF, td), (p, poly) :: tList)) tails end) cands)
                        end
                  val vM = sortByCmp (fn ((d1, _), (d2, _)) => Int.compare (d1, d2))
                             (allCombos (ListPair.zip (badAll, vF)))
                  val zeroAchi = List.map (fn _ => 0) badAll
                  val precScan = if dWork >= 3 then 24 else 32
                  val wp =
                    if isEasyVga vgaWork then 48
                    else if dWork >= 3 then 112
                    else 64
                  val t0 = RealBall.fromRational wp (Rational.make (IntInf.fromInt 11, IntInf.fromInt 10))
                  val t0Inv = RealBall.inv wp t0
                  val evalMellin = makeMellinKernel (wp, vgaWork)
                  val t0k = ComplexBall.fromRealBall (RealBall.powInt wp (t0, IntInf.fromInt k))
                  val tol = RealBall.mul2Exp (RealBall.one, IntInf.fromInt (if dWork >= 3 then ~12 else ~16))
                  val badAllProd = List.foldl IntInf.* z1 badAll
                  fun searchTw (minZ, maxZ) =
                    let
                      val zList = listConductors (badAll, zeroAchi, minZ, maxZ)
                    in
                      if List.null zList then
                        if IntInf.> (maxZ, IntInf.fromInt 65536) then
                          MathError.raiseError (MathError.Domain, "Hgm.toLFun", "twisted conductor search failed")
                        else searchTw (IntInf.+ (maxZ, z1), IntInf.* (maxZ, IntInf.fromInt 4))
                      else
                        let
                          val maxN = IntInf.* (condLeft, List.last zList)
                          val maxSpec = makeSpec (maxN, vgaWork, [], SOME ComplexBall.one, [])
                          val lim = LSeries.thetaCost precScan (maxSpec, t0Inv, 0)
                          val () =
                            if lim > maxCoefsN then
                              MathError.raiseError (MathError.Budget, "Hgm.toLFun", "twisted conductor search requires too many coefficients")
                            else ()
                          val an0Raw = coefsWithModif (h, tEff, lim, [])
                          val an0 =
                            if not pole then an0Raw
                            else
                              let
                                val wDir = Vector.tabulate (lim, fn i =>
                                  let val n = IntInf.fromInt (Int.+ (i, 1))
                                  in if gcdInf (n, badAllProd) > z1 then z0 else powIntInf (n, k2) end)
                                val out = Array.array (lim, z0)
                                val () = Array.update (out, 0, Vector.sub (an0Raw, 0))
                                fun loopN n =
                                  if n > lim then ()
                                  else
                                    let
                                      fun sumDiv (d, acc) =
                                        if Int.* (d, d) > n then acc
                                        else if Int.rem (n, d) = 0 then
                                          let
                                            val q = Int.quot (n, d)
                                            val t1 = if d > 1 then IntInf.* (Vector.sub (wDir, Int.- (d, 1)), Array.sub (out, Int.- (q, 1))) else z0
                                            val t2 = if q <> d andalso q > 1 then IntInf.* (Vector.sub (wDir, Int.- (q, 1)), Array.sub (out, Int.- (d, 1))) else z0
                                          in sumDiv (Int.+ (d, 1), IntInf.+ (acc, IntInf.+ (t1, t2))) end
                                        else sumDiv (Int.+ (d, 1), acc)
                                    in
                                      Array.update (out, Int.- (n, 1), IntInf.- (Vector.sub (an0Raw, Int.- (n, 1)), sumDiv (1, z0)));
                                      loopN (Int.+ (n, 1))
                                    end
                              in
                                loopN 2; Array.vector out
                              end
                          fun tryNs [] = NONE
                            | tryNs (zVal :: zs) =
                                let
                                  val nCand = IntInf.* (condLeft, zVal)
                                  val scaleN = RealBall.rsqrt wp (RealBall.fromIntInf nCand)
                                  val baseK = RealBall.mul wp (t0, scaleN)
                                  val baseKi = RealBall.mul wp (t0Inv, scaleN)
                                  val candSpec = makeSpec (nCand, vgaWork, [], SOME ComplexBall.one, [])
                                  val limN = Int.min (lim, LSeries.thetaCost precScan (candSpec, t0Inv, 0))
                                  val vecKCache : ComplexBall.t option array = Array.array (limN, NONE)
                                  val vecKiCache : ComplexBall.t option array = Array.array (limN, NONE)
                                  fun getK i =
                                    case Array.sub (vecKCache, i) of
                                      SOME v => v
                                    | NONE =>
                                        let val v = evalMellin (RealBall.mul wp (RealBall.fromInt (Int.+ (i, 1)), baseK))
                                        in Array.update (vecKCache, i, SOME v); v end
                                  fun getKi i =
                                    case Array.sub (vecKiCache, i) of
                                      SOME v => v
                                    | NONE =>
                                        let val v = evalMellin (RealBall.mul wp (RealBall.fromInt (Int.+ (i, 1)), baseKi))
                                        in Array.update (vecKiCache, i, SOME v); v end
                                  val an0Sub = Vector.tabulate (limN, fn i => Vector.sub (an0, i))
                                  fun dotWithAn (getter, anVec) =
                                    let
                                      fun go (i, acc) =
                                        if i >= limN then acc
                                        else
                                          let val ai = Vector.sub (anVec, i)
                                          in if ai = z0 then go (Int.+ (i, 1), acc)
                                             else go (Int.+ (i, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (getter i, ComplexBall.fromIntInf ai)))
                                          end
                                    in go (0, ComplexBall.zero) end
                                  fun tryCombos [] = NONE
                                    | tryCombos ((_, pPols) :: cs) =
                                        let
                                          val anMod = dirDivZ (an0Sub, pPols)
                                          val sumK = dotWithAn (getK, anMod)
                                          val sumKi = dotWithAn (getKi, anMod)
                                          val den = ComplexBall.mul wp (t0k, sumK)
                                        in
                                          if ComplexBall.containsZero den then tryCombos cs
                                          else
                                            let
                                              val eno = ComplexBall.divide wp (sumKi, den)
                                              val diff1 = RealBall.abs (RealBall.sub wp (ComplexBall.abs wp eno, RealBall.one))
                                            in
                                              if RealBall.compare (diff1, tol) = SOME LESS then
                                                let
                                                  val finalPols =
                                                    if pole then
                                                      List.map (fn (p, poly) =>
                                                        (p, mulIntVec (poly, Vector.fromList [z1, IntInf.~ (powIntInf (p, k2))]))) pPols
                                                    else pPols
                                                  val epsRounded =
                                                    if RealBall.containsZero (ComplexBall.im eno) then
                                                      case RealBall.roundInt (ComplexBall.re eno) of
                                                        SOME s => ComplexBall.fromIntInf s
                                                      | NONE => eno
                                                    else eno
                                                  val t1 = RealBall.fromRational wp (Rational.make (IntInf.fromInt 13, IntInf.fromInt 11))
                                                  val t1Inv = RealBall.inv wp t1
                                                  val base1 = RealBall.mul wp (t1, scaleN)
                                                  val base1i = RealBall.mul wp (t1Inv, scaleN)
                                                  fun evalAt b =
                                                    let
                                                      fun go (i, acc) =
                                                        if i >= limN then acc
                                                        else
                                                          let val ai = Vector.sub (anMod, i)
                                                          in if ai = z0 then go (Int.+ (i, 1), acc)
                                                             else go (Int.+ (i, 1), ComplexBall.add wp (acc,
                                                               ComplexBall.mul wp (evalMellin (RealBall.mul wp (RealBall.fromInt (Int.+ (i, 1)), b)),
                                                                                   ComplexBall.fromIntInf ai)))
                                                          end
                                                    in go (0, ComplexBall.zero) end
                                                  val s1 = evalAt base1
                                                  val s1i = evalAt base1i
                                                  val den1 = ComplexBall.mul wp (ComplexBall.fromRealBall (RealBall.powInt wp (t1, IntInf.fromInt k)), s1)
                                                  val passT1 =
                                                    if ComplexBall.containsZero den1 then false
                                                    else RealBall.compare (ComplexBall.abs wp (ComplexBall.sub wp (ComplexBall.divide wp (s1i, den1), epsRounded)), tol) = SOME LESS
                                                in
                                                  if not passT1 then tryCombos cs
                                                  else if dWork >= 3 orelse pole then
                                                    if pole then
                                                      let
                                                        val precRes = 96
                                                        val box = {
                                                          center = RealBall.fromRational precRes (Rational.make (IntInf.fromInt k, z2)),
                                                          halfWidth = RealBall.zero,
                                                          tMax = RealBall.zero,
                                                          derivOrder = 0
                                                        }
                                                        val specPre = makeSpec (nCand, vgaTw, finalPols, SOME epsRounded, polesList)
                                                        val finalPoles =
                                                          #poles (#value (LSeries.rootRes precRes (LSeries.init precRes (specPre, box))))
                                                        val specDone : LSeries.spec = {
                                                          an = #an specPre,
                                                          dualAn = NONE,
                                                          gammaShifts = #gammaShifts specPre,
                                                          weight = k,
                                                          conductor = #conductor specPre,
                                                          rootNumber = SOME epsRounded,
                                                          poles = finalPoles
                                                        }
                                                      in
                                                        SOME specDone
                                                      end
                                                    else SOME (makeSpec (nCand, vgaTw, finalPols, SOME epsRounded, []))
                                                  else
                                                    let
                                                      val box = {
                                                        center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
                                                        halfWidth = RealBall.zero,
                                                        tMax = RealBall.zero,
                                                        derivOrder = 0
                                                      }
                                                      val checkSpec = makeSpec (nCand, vgaTw, finalPols, SOME epsRounded, [])
                                                    in
                                                      if LSeries.checkFeq prec (LSeries.init prec (checkSpec, box), NONE) < ~18 then SOME checkSpec
                                                      else tryCombos cs
                                                    end
                                                end
                                              else tryCombos cs
                                            end
                                        end
                                in
                                  case tryCombos vM of
                                    SOME sp => SOME sp
                                  | NONE => tryNs zs
                                end
                        in
                          case tryNs zList of
                            SOME sp => sp
                          | NONE =>
                              if IntInf.> (maxZ, IntInf.fromInt 65536) then
                                MathError.raiseError (MathError.Domain, "Hgm.toLFun", "twisted conductor search failed")
                              else searchTw (IntInf.+ (maxZ, z1), IntInf.* (maxZ, IntInf.fromInt 4))
                        end
                    end
                in
                  LFun.create (searchTw (z1, IntInf.fromInt 256))
                end
            end
        end
    end
end
