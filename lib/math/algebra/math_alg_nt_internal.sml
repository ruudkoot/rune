(* Internal primality testing and integer factorization helpers for
   lib/math/algebra (not exported). *)

structure MathAlgNtInternal =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val pow2_64 : IntInf.int = IntInf.<< (oneI, 0w64)

  fun bitLen (x : IntInf.int) : int =
    let
      val mask30 = IntInf.- (IntInf.<< (oneI, 0w30), oneI)
      fun smallLen (0, acc) = acc
        | smallLen (w, acc) = smallLen (w div 2, acc + 1)
      fun go (y, acc) =
        if IntInf.<= (y, mask30) then acc + smallLen (IntInf.toInt y, 0)
        else go (IntInf.~>> (y, 0w30), acc + 30)
    in
      if x = zeroI then 0 else go (IntInf.abs x, 0)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun modPow (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else if exp = zeroI then oneI
    else
      let
        fun go (b, e, acc) =
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m)
              else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else go (IntInf.mod (IntInf.* (b, b), m), e', acc')
          end
      in
        go (IntInf.mod (base, m), exp, oneI)
      end

  local
    fun factorTwos (d : IntInf.int, s : int) : IntInf.int * int =
      if IntInf.andb (d, oneI) = zeroI then factorTwos (IntInf.~>> (d, 0w1), s + 1)
      else (d, s)

    fun passesWitness (n : IntInf.int, d : IntInf.int, s : int, a : IntInf.int) : bool =
      let
        val aMod = IntInf.mod (a, n)
      in
        if aMod = zeroI then true
        else
          let
            val x0 = modPow (aMod, d, n)
            val nm1 = IntInf.- (n, oneI)
            fun sqLoop (x, r) =
              if r >= s then false
              else
                let
                  val x' = IntInf.mod (IntInf.* (x, x), n)
                in
                  if x' = nm1 then true
                  else if x' = oneI then false
                  else sqLoop (x', r + 1)
                end
          in
            if x0 = oneI orelse x0 = nm1 then true else sqLoop (x0, 1)
          end
      end

    val smallPrimes : IntInf.int list =
      List.map IntInf.fromInt
        [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41,
         43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]

    val det64Witnesses : IntInf.int list =
      [IntInf.fromInt 2, IntInf.fromInt 325, IntInf.fromInt 9375, IntInf.fromInt 28178,
       IntInf.fromInt 450775, IntInf.fromInt 9780504,
       IntInf.+ (IntInf.* (IntInf.fromInt 17952, IntInf.fromInt 100000), IntInf.fromInt 65022)]

    fun isPerfectSquareOpt (n : IntInf.int) : IntInf.int option =
      if IntInf.< (n, zeroI) then NONE
      else if n = zeroI orelse n = oneI then SOME n
      else
        let
          val bits = bitLen n
          val init = IntInf.<< (oneI, Word.fromInt ((bits + 1) div 2))
          fun newton x =
            let
              val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI)
            in
              if IntInf.>= (y, x) then x else newton y
            end
          val s = newton init
        in
          if IntInf.* (s, s) = n then SOME s else NONE
        end

    fun isPerfectSquare (n : IntInf.int) : bool =
      Option.isSome (isPerfectSquareOpt n)

    fun jacobi (a0 : IntInf.int, n0 : IntInf.int) : int =
      let
        fun go (a, n, t) =
          if a = zeroI then (if n = oneI then t else 0)
          else
            let
              fun strip2 (x, nMod8, curT) =
                if IntInf.andb (x, oneI) = zeroI then
                  let
                    val curT' = if nMod8 = 3 orelse nMod8 = 5 then ~curT else curT
                  in
                    strip2 (IntInf.~>> (x, 0w1), nMod8, curT')
                  end
                else (x, curT)
              val nMod8 = IntInf.toInt (IntInf.andb (n, IntInf.fromInt 7))
              val (a1, t1) = strip2 (a, nMod8, t)
              val aMod4 = IntInf.toInt (IntInf.andb (a1, IntInf.fromInt 3))
              val nMod4 = IntInf.toInt (IntInf.andb (n, IntInf.fromInt 3))
              val t2 = if aMod4 = 3 andalso nMod4 = 3 then ~t1 else t1
            in
              go (IntInf.mod (n, a1), a1, t2)
            end
      in
        go (IntInf.mod (a0, n0), n0, 1)
      end

    fun findSelfridgeD (n : IntInf.int) : IntInf.int option =
      let
        fun loop (absD : IntInf.int, neg : bool) =
          let
            val d = if neg then IntInf.~ absD else absD
            val j = jacobi (d, n)
          in
            if j = ~1 then SOME d
            else if j = 0 then
              if gcdInf (absD, n) = n then loop (IntInf.+ (absD, twoI), not neg)
              else NONE
            else loop (IntInf.+ (absD, twoI), not neg)
          end
      in
        loop (fiveI, false)
      end

    fun strongLucasPsp (n : IntInf.int) : bool =
      if isPerfectSquare n then false
      else
        case findSelfridgeD n of
          NONE => false
        | SOME dVal =>
            let
              val pVal = oneI
              val qVal = IntInf.quot (IntInf.- (oneI, dVal), fourI)
              val (dExp, s) = factorTwos (IntInf.+ (n, oneI), 0)
              fun halfMod x =
                let
                  val x' = if IntInf.andb (x, oneI) <> zeroI then IntInf.+ (x, n) else x
                in
                  IntInf.mod (IntInf.~>> (x', 0w1), n)
                end
              fun bitsOf (e, acc) =
                if e = zeroI then acc
                else bitsOf (IntInf.~>> (e, 0w1), (IntInf.andb (e, oneI) <> zeroI) :: acc)
              val bits =
                case bitsOf (dExp, []) of
                  _ :: rest => rest
                | [] => []
              val qMod = IntInf.mod (qVal, n)
              val dMod = IntInf.mod (dVal, n)
              fun step (bit, (u, v, qk)) =
                let
                  val u2 = IntInf.mod (IntInf.* (u, v), n)
                  val v2 = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                  val q2 = IntInf.mod (IntInf.* (qk, qk), n)
                in
                  if not bit then (u2, v2, q2)
                  else
                    let
                      val u3 = halfMod (IntInf.+ (IntInf.* (pVal, u2), v2))
                      val v3 = halfMod (IntInf.+ (IntInf.* (dMod, u2), IntInf.* (pVal, v2)))
                      val q3 = IntInf.mod (IntInf.* (q2, qMod), n)
                    in
                      (u3, v3, q3)
                    end
                end
              val (uD, vD, qD) = List.foldl step (oneI, IntInf.mod (pVal, n), qMod) bits
              fun checkV (_, _, 0) = false
                | checkV (v, qk, rem) =
                    let
                      val vNext = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                    in
                      if vNext = zeroI then true
                      else checkV (vNext, IntInf.mod (IntInf.* (qk, qk), n), rem - 1)
                    end
            in
              uD = zeroI orelse vD = zeroI orelse checkV (vD, qD, s - 1)
            end
  in
    fun isPrime (n : IntInf.int) : bool =
      if IntInf.< (n, twoI) then false
      else
        let
          fun checkSmall [] =
                if IntInf.< (n, IntInf.fromInt 10201) then true
                else
                  let
                    val (d, s) = factorTwos (IntInf.- (n, oneI), 0)
                  in
                    if IntInf.< (n, pow2_64) then
                      List.all (fn a => passesWitness (n, d, s, a)) det64Witnesses
                    else
                      List.all (fn a => passesWitness (n, d, s, a)) smallPrimes
                      andalso strongLucasPsp n
                  end
            | checkSmall (p :: ps) =
                if n = p then true
                else if IntInf.rem (n, p) = zeroI then false
                else checkSmall ps
        in
          checkSmall smallPrimes
        end

    fun pollardRho (n : IntInf.int) : IntInf.int =
      if IntInf.rem (n, twoI) = zeroI then twoI
      else
        let
          fun tryC c =
            let
              fun f x = IntInf.mod (IntInf.+ (IntInf.* (x, x), c), n)
              fun loop (x, y, q, r) =
                let
                  fun stepInner (k, xx, yy, qq, xxPrev, yyPrev) =
                    if k >= r then (xx, yy, qq, xxPrev, yyPrev, oneI)
                    else
                      let
                        val xx' = f xx
                        val diff = IntInf.abs (IntInf.- (yy, xx'))
                        val qq' = IntInf.mod (IntInf.* (qq, diff), n)
                      in
                        if (k + 1) mod 64 = 0 orelse k + 1 = r then
                          let
                            val g = gcdInf (qq', n)
                          in
                            if IntInf.> (g, oneI) then (xx', yy, qq', xxPrev, yyPrev, g)
                            else stepInner (k + 1, xx', yy, oneI, xx', yy)
                          end
                        else
                          stepInner (k + 1, xx', yy, qq', xxPrev, yyPrev)
                      end
                  val (xEnd, _, _, xBack, yBack, g) = stepInner (0, x, y, q, x, y)
                in
                  if g = n then
                    let
                      fun backtrack (xx, yy) =
                        let
                          val xx' = f xx
                          val gg = gcdInf (IntInf.abs (IntInf.- (yy, xx')), n)
                        in
                          if gg = oneI then backtrack (xx', yy) else gg
                        end
                      val g2 = backtrack (xBack, yBack)
                    in
                      if g2 = n then tryC (IntInf.+ (c, oneI)) else g2
                    end
                  else if IntInf.> (g, oneI) then g
                  else
                    loop (xEnd, xEnd, oneI, r * 2)
                end
            in
              loop (twoI, twoI, oneI, 1)
            end
        in
          tryC oneI
        end

    fun mergeFactors (a : (IntInf.int * int) list, b : (IntInf.int * int) list) : (IntInf.int * int) list =
      case (a, b) of
        ([], ys) => ys
      | (xs, []) => xs
      | ((p1, e1) :: t1, (p2, e2) :: t2) =>
          case IntInf.compare (p1, p2) of
            LESS => (p1, e1) :: mergeFactors (t1, b)
          | GREATER => (p2, e2) :: mergeFactors (a, t2)
          | EQUAL => (p1, e1 + e2) :: mergeFactors (t1, t2)

    fun factorInt (n0 : IntInf.int) : (IntInf.int * int) list =
      if IntInf.<= (n0, oneI) then []
      else
        let
          fun stripPow (x, d, e) =
            let
              val (q, r) = IntInf.quotRem (x, d)
            in
              if r = zeroI then stripPow (q, d, e + 1) else (e, x)
            end
          fun trial (x, d, acc) =
            if IntInf.< (x, twoI) then (x, List.rev acc)
            else if IntInf.> (IntInf.* (d, d), x) then (oneI, List.rev ((x, 1) :: acc))
            else if IntInf.> (d, IntInf.fromInt 5000) then (x, List.rev acc)
            else if IntInf.rem (x, d) = zeroI then
              let
                val (e, x') = stripPow (x, d, 0)
              in
                trial (x', IntInf.+ (d, twoI), (d, e) :: acc)
              end
            else
              trial (x, IntInf.+ (d, twoI), acc)
          val (x1, acc1) =
            if IntInf.rem (n0, twoI) = zeroI then
              let val (e, x') = stripPow (n0, twoI, 0)
              in trial (x', threeI, [(twoI, e)]) end
            else
              trial (n0, threeI, [])
          fun split x =
            if IntInf.< (x, twoI) then []
            else if isPrime x then [(x, 1)]
            else
              case isPerfectSquareOpt x of
                SOME s => List.map (fn (p, e) => (p, e * 2)) (split s)
              | NONE =>
                  let
                    val d = pollardRho x
                  in
                    mergeFactors (split d, split (IntInf.quot (x, d)))
                  end
        in
          mergeFactors (acc1, split x1)
        end

    fun distinctPrimes (n0 : IntInf.int) : IntInf.int list =
      List.map #1 (factorInt n0)

    fun randomBelowInf (bound : IntInf.int, g : Random.gen) : IntInf.int * Random.gen =
      if IntInf.<= (bound, oneI) then (zeroI, g)
      else
        let
          val bits = bitLen (IntInf.- (bound, oneI))
          val fullWords = bits div 64
          val remBits = bits mod 64
          val topMask : Word64.word =
            if remBits = 0 then Word64.notb 0w0
            else Word64.- (Word64.<< (0w1, Word.fromInt remBits), 0w1)
          fun drawWords (0, acc, g0) = (acc, g0)
            | drawWords (k, acc, g0) =
                let
                  val (w, g1) = Random.word64 g0
                  val acc' = IntInf.+ (IntInf.<< (acc, 0w64), IntInf.fromLarge (Word64.toLargeInt w))
                in
                  drawWords (k - 1, acc', g1)
                end
          fun attempt g0 =
            let
              val (cand, g1) =
                if remBits = 0 then drawWords (fullWords, zeroI, g0)
                else
                  let
                    val (wTop, gA) = Random.word64 g0
                    val masked = Word64.andb (wTop, topMask)
                  in
                    drawWords (fullWords, IntInf.fromLarge (Word64.toLargeInt masked), gA)
                  end
            in
              if IntInf.< (cand, bound) then (cand, g1)
              else attempt g1
            end
        in
          attempt g
        end
  end
end
