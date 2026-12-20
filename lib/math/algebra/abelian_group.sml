(* Finite abelian groups (elementary divisors, canonical HNF subgroup lattice
   enumeration via prime-power Sylow decomposition and Birkhoff backtracking,
   and Pontryagin character duality). *)

structure AbelianGroup :> ABELIAN_GROUP =
struct
  type t = {
    order : IntInf.int,
    cyc : IntInf.int list
  }

  type char_elem = IntInf.int list

  type subgroup = {
    index : IntInf.int,
    hnfCols : IntInf.int vector vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val pow2_64 : IntInf.int = IntInf.<< (oneI, 0w64)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdInf (a, b)), b))

  fun extGcd (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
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

  fun powInt (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun pVal (n : IntInf.int, p : IntInf.int) : int * IntInf.int =
    let
      fun go (x, v) =
        let
          val (q, r) = IntInf.quotRem (x, p)
        in
          if r = zeroI then go (q, v + 1) else (v, x)
        end
    in
      go (n, 0)
    end

  (* ---- Integer primality & distinct prime factorization ---- *)
  local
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

    fun modPow (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
      let
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m) else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              go (b', IntInf.~>> (e, 0w1), acc')
            end
      in
        go (IntInf.mod (base, m), exp, oneI)
      end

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

    fun isPerfectSquare (n : IntInf.int) : bool =
      if IntInf.< (n, zeroI) then false
      else if n = zeroI orelse n = oneI then true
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
          IntInf.* (s, s) = n
        end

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
            else if j = 0 andalso IntInf.< (absD, n) then NONE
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
              val pVal0 = oneI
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
                      val u3 = halfMod (IntInf.+ (IntInf.* (pVal0, u2), v2))
                      val v3 = halfMod (IntInf.+ (IntInf.* (dMod, u2), IntInf.* (pVal0, v2)))
                      val q3 = IntInf.mod (IntInf.* (q2, qMod), n)
                    in
                      (u3, v3, q3)
                    end
                end
              val (uD, vD, qD) = List.foldl step (oneI, IntInf.mod (pVal0, n), qMod) bits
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
                            else stepInner (k + 1, xx', yy, qq', xx', yy)
                          end
                        else
                          stepInner (k + 1, xx', yy, qq', xxPrev, yyPrev)
                      end
                  val (_, _, _, xBack, yBack, g) = stepInner (0, x, y, q, x, y)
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
                    let
                      fun advance (0, yy) = yy
                        | advance (k, yy) = advance (k - 1, f yy)
                      val yNext = advance (r, y)
                    in
                      loop (yNext, yNext, oneI, r * 2)
                    end
                end
            in
              loop (twoI, twoI, oneI, 1)
            end
        in
          tryC oneI
        end
  in
    fun distinctPrimes (n0 : IntInf.int) : IntInf.int list =
      let
        fun stripDiv (x, d) =
          if IntInf.rem (x, d) = zeroI then stripDiv (IntInf.quot (x, d), d) else x
        fun insertUnique (p, []) = [p]
          | insertUnique (p, q :: qs) =
              case IntInf.compare (p, q) of
                LESS => p :: q :: qs
              | EQUAL => q :: qs
              | GREATER => q :: insertUnique (p, qs)
        fun trialLoop (x, d, acc) =
          if IntInf.< (x, twoI) then (x, acc)
          else if IntInf.> (IntInf.* (d, d), x) then (oneI, insertUnique (x, acc))
          else if IntInf.> (d, IntInf.fromInt 1000) then (x, acc)
          else if IntInf.rem (x, d) = zeroI then
            trialLoop (stripDiv (IntInf.quot (x, d), d), IntInf.+ (d, twoI), insertUnique (d, acc))
          else
            trialLoop (x, IntInf.+ (d, twoI), acc)
        val (x1, acc1) =
          if IntInf.rem (n0, twoI) = zeroI then
            trialLoop (stripDiv (n0, twoI), IntInf.fromInt 3, [twoI])
          else
            trialLoop (n0, IntInf.fromInt 3, [])
        fun split (x, acc) =
          if IntInf.< (x, twoI) then acc
          else if isPrime x then insertUnique (x, acc)
          else
            let
              val d = pollardRho x
              val acc' = split (d, acc)
            in
              split (IntInf.quot (x, d), acc')
            end
      in
        split (x1, acc1)
      end
  end

  (* ---- Group structure ---- *)

  fun validatePositiveList (oper : string, ds : IntInf.int list) : unit =
    List.app
      (fn d =>
        if IntInf.<= (d, zeroI) then
          MathError.raiseError
            (MathError.Domain, oper,
             "elementary divisor must be >= 1")
        else ())
      ds

  fun fromCyc (ds : IntInf.int list) : t =
    let
      val () = validatePositiveList ("AbelianGroup.fromCyc", ds)
      val arr = Array.fromList ds
      val k = Array.length arr
      fun outer i =
        if i >= k then ()
        else
          let
            fun inner j =
              if j >= k then ()
              else
                let
                  val a = Array.sub (arr, i)
                  val b = Array.sub (arr, j)
                  val g = gcdInf (a, b)
                  val l = IntInf.* (IntInf.quot (a, g), b)
                in
                  Array.update (arr, i, l);
                  Array.update (arr, j, g);
                  inner (j + 1)
                end
          in
            inner (i + 1);
            outer (i + 1)
          end
      val () = outer 0
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let
            val d = Array.sub (arr, i)
          in
            if d = oneI then collect (i - 1, acc)
            else collect (i - 1, d :: acc)
          end
      val cycNorm = collect (k - 1, [])
      val ord = List.foldl IntInf.* oneI cycNorm
    in
      {order = ord, cyc = cycNorm}
    end

  fun order (g : t) : IntInf.int = #order g
  fun cyc (g : t) : IntInf.int list = #cyc g

  (* ---- Upper-triangular HNF modulo diagonal `cyc` ---- *)

  fun hnfModId (cols : IntInf.int vector list, cycVec : IntInf.int vector) : IntInf.int vector vector =
    let
      val r = Vector.length cycVec
    in
      if r = 0 then Vector.fromList []
      else
        let
          val m = List.length cols
          val totalCols = r + m
          val mat =
            Array.tabulate (totalCols, fn j =>
              if j < r then
                Array.tabulate (r, fn i => if i = j then Vector.sub (cycVec, i) else zeroI)
              else
                let
                  val colV = List.nth (cols, j - r)
                in
                  Array.tabulate (r, fn i => IntInf.mod (Vector.sub (colV, i), Vector.sub (cycVec, i)))
                end)

          fun combineCols (pivIdx : int, otherIdx : int, maxRow : int) : unit =
            let
              val cPiv = Array.sub (mat, pivIdx)
              val cOth = Array.sub (mat, otherIdx)
              val a = Array.sub (cPiv, maxRow)
              val b = Array.sub (cOth, maxRow)
            in
              if b = zeroI then ()
              else
                let
                  val {g, u, v} = extGcd (a, b)
                  val qA = IntInf.quot (a, g)
                  val qB = IntInf.quot (b, g)
                  fun updRow i =
                    if i > maxRow then ()
                    else if i = maxRow then
                      (Array.update (cPiv, i, g);
                       Array.update (cOth, i, zeroI);
                       updRow (i + 1))
                    else
                      let
                        val di = Vector.sub (cycVec, i)
                        val xi = Array.sub (cPiv, i)
                        val yi = Array.sub (cOth, i)
                        val xi' = IntInf.mod (IntInf.+ (IntInf.* (u, xi), IntInf.* (v, yi)), di)
                        val yi' = IntInf.mod (IntInf.- (IntInf.* (qA, yi), IntInf.* (qB, xi)), di)
                      in
                        Array.update (cPiv, i, xi');
                        Array.update (cOth, i, yi');
                        updRow (i + 1)
                      end
                in
                  updRow 0
                end
            end

          fun reduceRow i =
            if i < 0 then ()
            else
              let
                fun loopPre j =
                  if j >= i then ()
                  else (combineCols (i, j, i); loopPre (j + 1))
                fun loopExtra j =
                  if j >= totalCols then ()
                  else (combineCols (i, j, i); loopExtra (j + 1))
              in
                loopPre 0;
                loopExtra r;
                reduceRow (i - 1)
              end
          val () = reduceRow (r - 1)

          fun reduceAbove j =
            if j >= r then ()
            else
              let
                val cj = Array.sub (mat, j)
                fun stepI i =
                  if i < 0 then ()
                  else
                    let
                      val ci = Array.sub (mat, i)
                      val diag = Array.sub (ci, i)
                      val v = Array.sub (cj, i)
                      val q = IntInf.div (v, diag)
                      fun subRows k =
                        if k > i then ()
                        else
                          (Array.update (cj, k, IntInf.- (Array.sub (cj, k), IntInf.* (q, Array.sub (ci, k))));
                           subRows (k + 1))
                    in
                      if q <> zeroI then subRows 0 else ();
                      stepI (i - 1)
                    end
              in
                stepI (j - 1);
                reduceAbove (j + 1)
              end
          val () = reduceAbove 1
        in
          Vector.tabulate (r, fn j => Array.vector (Array.sub (mat, j)))
        end
    end

  fun hnfIndex (hnf : IntInf.int vector vector) : IntInf.int =
    let
      val r = Vector.length hnf
      fun go (i, acc) =
        if i >= r then acc
        else go (i + 1, IntInf.* (acc, Vector.sub (Vector.sub (hnf, i), i)))
    in
      go (0, oneI)
    end

  fun identityHnf (r : int) : IntInf.int vector vector =
    Vector.tabulate (r, fn j =>
      Vector.tabulate (r, fn i => if i = j then oneI else zeroI))

  fun expandHnf (hnf : IntInf.int vector vector, origRank : int) : IntInf.int vector vector =
    let
      val k = Vector.length hnf
    in
      if k = origRank then hnf
      else
        Vector.tabulate (origRank, fn j =>
          if j < k then
            let
              val col = Vector.sub (hnf, j)
            in
              Vector.tabulate (origRank, fn i =>
                if i < k then Vector.sub (col, i) else zeroI)
            end
          else
            Vector.tabulate (origRank, fn i =>
              if i = j then oneI else zeroI))
    end

  (* ---- Subgroup lattice enumeration (Sylow + Birkhoff) ---- *)

  fun enumPSubgroups (p : IntInf.int, lVec : int vector, wMin : int, wMax : int)
      : (IntInf.int * IntInf.int vector list) list =
    let
      val l = Vector.length lVec
      val maxExp = Vector.sub (lVec, 0)
      val powTbl = Vector.tabulate (maxExp + 1, fn e => powInt (p, e))
      fun powP e = Vector.sub (powTbl, e)
      val wG = Vector.foldl (op +) 0 lVec

      (* Enumerate types M = [m_1 >= ... >= m_t >= 1] with m_i <= lVec[i-1] *)
      fun enumTypes (i : int, maxPrev : int, wCur : int, mRev : int list, acc : int list list) : int list list =
        if i >= l then
          if wCur >= wMin andalso wCur <= wMax then List.rev mRev :: acc else acc
        else
          let
            val acc0 =
              if wCur >= wMin andalso wCur <= wMax then List.rev mRev :: acc else acc
            val hi = Int.min (maxPrev, Vector.sub (lVec, i))
            fun tryM (m, a) =
              if m > hi then a
              else if wCur + m > wMax then a
              else tryM (m + 1, enumTypes (i + 1, m, wCur + m, m :: mRev, a))
          in
            tryM (1, acc0)
          end

      val types = enumTypes (0, maxExp, 0, [], [])

      fun enumForType (mList : int list, accOut : (IntInf.int * IntInf.int vector list) list)
          : (IntInf.int * IntInf.int vector list) list =
        let
          val mVec = Vector.fromList mList
          val t = Vector.length mVec
          val wM = Vector.foldl (op +) 0 mVec
          val idxP = powInt (p, wG - wM)
        in
          if t = 0 then
            (idxP, []) :: accOut
          else if l = 1 then
            (idxP, [Vector.fromList [powP (Vector.sub (lVec, 0) - Vector.sub (mVec, 0))]]) :: accOut
          else
            let
              val maxC = Vector.tabulate (t, fn i =>
                let
                  val mi = Vector.sub (mVec, i)
                  fun scan r =
                    if r >= l then r
                    else if mi > Vector.sub (lVec, r) then r
                    else scan (r + 1)
                in
                  scan 0 - 1
                end)

              val cArr = Array.array (l, 0)
              val avail = Array.array (l, true)

              fun runColSelection (outAcc : (IntInf.int * IntInf.int vector list) list) =
                let
                  (* Fill cArr[t .. l-1] with remaining available indices in ascending order *)
                  fun fillRem (pos, idx) =
                    if idx >= l then ()
                    else if Array.sub (avail, idx) then
                      (Array.update (cArr, pos, idx); fillRem (pos + 1, idx + 1))
                    else
                      fillRem (pos, idx + 1)
                  val () = fillRem (t, 0)
                  val cVec = Array.vector cArr

                  (* Collect parameter bounds maxg for (i, r) with 0 <= i < t, i < r < l *)
                  val pairs =
                    let
                      fun buildI (i, acc) =
                        if i >= t then List.rev acc
                        else
                          let
                            val mi = Vector.sub (mVec, i)
                            val ci = Vector.sub (cVec, i)
                            fun buildR (r, a) =
                              if r >= l then a
                              else
                                let
                                  val mr = if r < t then Vector.sub (mVec, r) else 0
                                  val cr = Vector.sub (cVec, r)
                                  val lcr = Vector.sub (lVec, cr)
                                  val expBound =
                                    if cr < ci then mi - mr - 1
                                    else if lcr < mi then lcr - mr
                                    else mi - mr
                                in
                                  buildR (r + 1, (i, r, powP expBound) :: a)
                                end
                          in
                            buildI (i + 1, buildR (i + 1, acc))
                          end
                    in
                      buildI (0, [])
                    end

                  val nParams = List.length pairs
                  val pairVec = Vector.fromList pairs
                  val gArr = Array.array (nParams, zeroI)

                  fun emitCurrent () : IntInf.int vector list =
                    let
                      val genMat = Array.tabulate (t, fn _ => Array.array (l, zeroI))
                      fun fillRow i =
                        if i >= t then ()
                        else
                          let
                            val row = Array.sub (genMat, i)
                            val ci = Vector.sub (cVec, i)
                            val mi = Vector.sub (mVec, i)
                          in
                            Array.update (row, ci, powP (Vector.sub (lVec, ci) - mi));
                            fillRow (i + 1)
                          end
                      val () = fillRow 0
                      fun fillParams k =
                        if k >= nParams then ()
                        else
                          let
                            val (i, r, _) = Vector.sub (pairVec, k)
                            val gVal = Array.sub (gArr, k)
                            val ci = Vector.sub (cVec, i)
                            val cr = Vector.sub (cVec, r)
                            val mi = Vector.sub (mVec, i)
                            val d = Vector.sub (lVec, cr) - mi
                            val entry =
                              if cr < ci then IntInf.* (gVal, powP (d + 1))
                              else if d > 0 then IntInf.* (gVal, powP d)
                              else gVal
                          in
                            Array.update (Array.sub (genMat, i), cr, entry);
                            fillParams (k + 1)
                          end
                      val () = fillParams 0
                    in
                      List.tabulate (t, fn i => Array.vector (Array.sub (genMat, i)))
                    end

                  fun iterParams (k : int, acc : (IntInf.int * IntInf.int vector list) list) =
                    if k >= nParams then
                      (idxP, emitCurrent ()) :: acc
                    else
                      let
                        val (_, _, lim) = Vector.sub (pairVec, k)
                        fun loopVal (v : IntInf.int, a) =
                          if IntInf.>= (v, lim) then a
                          else
                            (Array.update (gArr, k, v);
                             loopVal (IntInf.+ (v, oneI), iterParams (k + 1, a)))
                      in
                        loopVal (zeroI, acc)
                      end
                in
                  iterParams (0, outAcc)
                end

              fun chooseCols (r : int, acc) =
                if r >= t then runColSelection acc
                else
                  let
                    val startJ =
                      if r > 0 andalso Vector.sub (mVec, r - 1) = Vector.sub (mVec, r) then
                        Array.sub (cArr, r - 1) + 1
                      else 0
                    val hi = Vector.sub (maxC, r)
                    fun tryJ (j, a) =
                      if j > hi then a
                      else if Array.sub (avail, j) then
                        let
                          val () = Array.update (cArr, r, j)
                          val () = Array.update (avail, j, false)
                          val a' = chooseCols (r + 1, a)
                          val () = Array.update (avail, j, true)
                        in
                          tryJ (j + 1, a')
                        end
                      else
                        tryJ (j + 1, a)
                  in
                    tryJ (startJ, acc)
                  end
            in
              chooseCols (0, accOut)
            end
        end
    in
      List.foldl enumForType [] types
    end

  fun enumSubgroupsRaw (cycList : IntInf.int list, boundOpt : IntInf.int option, exactIndex : bool)
      : (IntInf.int * IntInf.int vector vector) list =
    case cycList of
      [] =>
        let
          val emptyHnf = Vector.fromList []
        in
          if exactIndex then
            case boundOpt of
              SOME b => if b = oneI then [(oneI, emptyHnf)] else []
            | NONE => []
          else
            [(oneI, emptyHnf)]
        end
    | d1 :: _ =>
        let
          val k = List.length cycList
          val cycVec = Vector.fromList cycList
          val primes = distinctPrimes d1
          (* Choose prime p with largest p-rank (first prime on ties) *)
          fun pRank p =
            let
              fun go ([], acc) = acc
                | go (d :: ds, acc) =
                    let val (v, _) = pVal (d, p)
                    in if v > 0 then go (ds, v :: acc) else List.rev acc end
            in
              List.rev (go (cycList, []))
            end
          val (bestP, bestL) =
            case primes of
              [] => (twoI, [])
            | p0 :: ps =>
                let
                  val l0 = pRank p0
                in
                  List.foldl
                    (fn (p, (bp, bl)) =>
                      let val lp = pRank p
                      in if List.length lp > List.length bl then (p, lp) else (bp, bl) end)
                    (p0, l0) ps
                end
          val lVec = Vector.fromList bestL
          val lLen = Vector.length lVec
          val wG = Vector.foldl (op +) 0 lVec

          val (wMin, wMax) =
            case (exactIndex, boundOpt) of
              (true, SOME b) =>
                let
                  val (vpB, _) = pVal (b, bestP)
                  val wTarget = wG - vpB
                in
                  (wTarget, wTarget)
                end
            | (false, SOME b) =>
                let
                  fun findWMin (w, pw) =
                    if w > wG then wG
                    else if IntInf.<= (pw, b) then wG - w
                    else findWMin (w, pw)
                  fun maxW (w, pw) =
                    if w >= wG then wG
                    else
                      let val pw' = IntInf.* (pw, bestP)
                      in if IntInf.> (pw', b) then w else maxW (w + 1, pw') end
                  val maxAllowedDiff = maxW (0, oneI)
                in
                  (wG - maxAllowedDiff, wG)
                end
            | _ => (0, wG)

          val pSubs =
            if wMin > wMax orelse wMax < 0 then []
            else enumPSubgroups (bestP, lVec, Int.max (0, wMin), Int.min (wG, wMax))
        in
          if List.length primes <= 1 then
            List.map
              (fn (idx, cols) => (idx, hnfModId (cols, cycVec)))
              pSubs
          else
            let
              val expoP = powInt (bestP, Vector.sub (lVec, 0))
              val cycIAll =
                List.tabulate (k, fn i =>
                  let
                    val d = Vector.sub (cycVec, i)
                    val vi = if i < lLen then Vector.sub (lVec, i) else 0
                  in
                    IntInf.quot (d, powInt (bestP, vi))
                  end)
              val cycI = List.filter (fn x => IntInf.> (x, oneI)) cycIAll
              val rI = List.length cycI
              val expoI = case cycI of [] => oneI | x :: _ => x
              val bIOpt =
                case (exactIndex, boundOpt) of
                  (true, SOME b) =>
                    let val (_, bRem) = pVal (b, bestP)
                    in SOME bRem end
                | (_, opt) => opt
              val subIList = enumSubgroupsRaw (cycI, bIOpt, exactIndex)

              fun padToK (cols : IntInf.int vector list, srcLen : int) : IntInf.int vector list =
                if srcLen = k then cols
                else
                  List.map
                    (fn c => Vector.tabulate (k, fn i => if i < srcLen then Vector.sub (c, i) else zeroI))
                    cols

              fun combine ((idxP, colsP), acc) =
                let
                  val colsPLifted =
                    List.map (Vector.map (fn x => IntInf.* (x, expoI))) (padToK (colsP, lLen))
                in
                  List.foldl
                    (fn ((idxI, hnfI), a) =>
                      let
                        val totalIdx = IntInf.* (idxP, idxI)
                        val ok =
                          case boundOpt of
                            NONE => true
                          | SOME b =>
                              if exactIndex then totalIdx = b
                              else IntInf.<= (totalIdx, b)
                      in
                        if not ok then a
                        else
                          let
                            val colsIList = List.tabulate (rI, fn j => Vector.sub (hnfI, j))
                            val colsILifted =
                              List.map (Vector.map (fn x => IntInf.* (x, expoP))) (padToK (colsIList, rI))
                            val combined = colsPLifted @ colsILifted
                          in
                            (totalIdx, hnfModId (combined, cycVec)) :: a
                          end
                      end)
                    acc subIList
                end
            in
              List.foldl combine [] pSubs
            end
        end

  fun subgroupList ({bound, exactIndex} : {bound : IntInf.int option, exactIndex : bool}) (g : t) : subgroup list =
    let
      val () = validatePositiveList ("AbelianGroup.subgroupList", #cyc g)
      val () =
        case bound of
          SOME b =>
            if IntInf.<= (b, zeroI) then
              MathError.raiseError (MathError.Domain, "AbelianGroup.subgroupList", "bound must be >= 1")
            else ()
        | NONE =>
            if exactIndex then
              MathError.raiseError (MathError.Domain, "AbelianGroup.subgroupList", "exactIndex requires SOME bound")
            else ()
      val gNorm = fromCyc (#cyc g)
      val origRank = List.length (#cyc g)
      val cyc0 = #cyc gNorm
    in
      case (exactIndex, bound) of
        (true, SOME b) =>
          if IntInf.rem (#order gNorm, b) <> zeroI then []
          else
            let
              val cycRed = List.filter (fn d => IntInf.> (d, oneI)) (List.map (fn d => gcdInf (d, b)) cyc0)
              val raw = enumSubgroupsRaw (cycRed, SOME b, true)
            in
              List.map
                (fn (idx, hnf) => {index = idx, hnfCols = expandHnf (hnf, origRank)})
                raw
            end
      | (false, SOME b) =>
          if b = oneI then
            [{index = oneI, hnfCols = identityHnf origRank}]
          else
            let
              val cycRed =
                case cyc0 of
                  [] => []
                | d1 :: _ =>
                    let
                      val ps = distinctPrimes d1
                      val bigPs = List.filter (fn p => IntInf.> (p, b)) ps
                      fun stripBig d =
                        List.foldl (fn (p, acc) => #2 (pVal (acc, p))) d bigPs
                    in
                      List.filter (fn d => IntInf.> (d, oneI)) (List.map stripBig cyc0)
                    end
              val raw = enumSubgroupsRaw (cycRed, SOME b, false)
            in
              List.map
                (fn (idx, hnf) => {index = idx, hnfCols = expandHnf (hnf, origRank)})
                raw
            end
      | _ =>
          let
            val raw = enumSubgroupsRaw (cyc0, NONE, false)
          in
            List.map
              (fn (idx, hnf) => {index = idx, hnfCols = expandHnf (hnf, origRank)})
              raw
          end
    end

  (* ---- Pontryagin dual character operations ---- *)

  fun checkCharLen (oper : string, g : t, c : char_elem) : unit =
    if List.length (#cyc g) <> List.length c then
      MathError.raiseError
        (MathError.DimensionMismatch, oper,
         "character length does not match group rank")
    else ()

  fun charMul (g : t, c1 : char_elem, c2 : char_elem) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charMul", g, c1)
      val () = checkCharLen ("AbelianGroup.charMul", g, c2)
      fun go ([], [], []) = []
        | go (d :: ds, a :: xs, b :: ys) = IntInf.mod (IntInf.+ (a, b), d) :: go (ds, xs, ys)
        | go _ = []
    in
      go (#cyc g, c1, c2)
    end

  fun charDiv (g : t, c1 : char_elem, c2 : char_elem) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charDiv", g, c1)
      val () = checkCharLen ("AbelianGroup.charDiv", g, c2)
      fun go ([], [], []) = []
        | go (d :: ds, a :: xs, b :: ys) = IntInf.mod (IntInf.- (a, b), d) :: go (ds, xs, ys)
        | go _ = []
    in
      go (#cyc g, c1, c2)
    end

  fun charConj (g : t, c : char_elem) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charConj", g, c)
      fun go ([], []) = []
        | go (d :: ds, a :: xs) = IntInf.mod (IntInf.~ a, d) :: go (ds, xs)
        | go _ = []
    in
      go (#cyc g, c)
    end

  fun charPow (g : t, c : char_elem, k : IntInf.int) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charPow", g, c)
      fun go ([], []) = []
        | go (d :: ds, a :: xs) = IntInf.mod (IntInf.* (a, k), d) :: go (ds, xs)
        | go _ = []
    in
      go (#cyc g, c)
    end

  fun charOrder (g : t, c : char_elem) : IntInf.int =
    let
      val () = checkCharLen ("AbelianGroup.charOrder", g, c)
      fun go ([], [], acc) = acc
        | go (d :: ds, a :: xs, acc) =
            let
              val a0 = IntInf.mod (a, d)
            in
              if a0 = zeroI then go (ds, xs, acc)
              else
                let
                  val g0 = gcdInf (d, a0)
                  val ordI = IntInf.quot (d, g0)
                in
                  go (ds, xs, lcmInf (acc, ordI))
                end
            end
        | go _ = oneI
    in
      go (#cyc g, c, oneI)
    end

  fun normalizeChar (g : t, c : char_elem) : IntInf.int * IntInf.int list =
    case #cyc g of
      [] => (oneI, [])
    | d1 :: _ =>
        let
          val scaled =
            ListPair.map (fn (d, a) => IntInf.* (IntInf.mod (a, d), IntInf.quot (d1, d))) (#cyc g, c)
          val gAll = List.foldl gcdInf d1 scaled
          val ord = IntInf.quot (d1, gAll)
          val reduced = List.map (fn x => IntInf.mod (IntInf.quot (x, gAll), ord)) scaled
        in
          (ord, reduced)
        end

  fun charKer (g : t, c : char_elem) : subgroup =
    let
      val () = checkCharLen ("AbelianGroup.charKer", g, c)
      val cycs = #cyc g
      val r = List.length cycs
    in
      if r = 0 then {index = oneI, hnfCols = Vector.fromList []}
      else
        let
          val (ord, aList) = normalizeChar (g, c)
          (* Compute kernel of row vector [a_0, ..., a_{r-1}, ord] via column reduction on (r+1)x(r+1) identity *)
          val rowArr = Array.fromList (aList @ [ord])
          val uCols = Array.tabulate (r + 1, fn j =>
            Array.tabulate (r + 1, fn i => if i = j then oneI else zeroI))

          (* Reduce rowArr[0..r] until only rowArr[r] = 1 is nonzero *)
          fun reduceToLast () =
            let
              fun findNonZero j =
                if j >= r then NONE
                else if Array.sub (rowArr, j) <> zeroI then SOME j
                else findNonZero (j + 1)
            in
              case findNonZero 0 of
                NONE => ()
              | SOME j =>
                  let
                    val x = Array.sub (rowArr, j)
                    val y = Array.sub (rowArr, r)
                    val {g = gg, u, v} = extGcd (x, y)
                    val qX = IntInf.quot (x, gg)
                    val qY = IntInf.quot (y, gg)
                    val colJ = Array.sub (uCols, j)
                    val colR = Array.sub (uCols, r)
                    fun upd k =
                      if k > r then ()
                      else
                        let
                          val cj = Array.sub (colJ, k)
                          val cr = Array.sub (colR, k)
                        in
                          Array.update (colJ, k, IntInf.- (IntInf.* (qY, cj), IntInf.* (qX, cr)));
                          Array.update (colR, k, IntInf.+ (IntInf.* (u, cj), IntInf.* (v, cr)));
                          upd (k + 1)
                        end
                  in
                    Array.update (rowArr, j, zeroI);
                    Array.update (rowArr, r, gg);
                    upd 0;
                    reduceToLast ()
                  end
            end
          val () = reduceToLast ()
          val kerCols =
            List.tabulate (r, fn j =>
              let val col = Array.sub (uCols, j)
              in Vector.tabulate (r, fn i => Array.sub (col, i)) end)
          val hnf = hnfModId (kerCols, Vector.fromList cycs)
        in
          {index = hnfIndex hnf, hnfCols = hnf}
        end
    end

  fun charEvalRational (g : t, c : char_elem, x : IntInf.int list) : Rational.t =
    let
      val () = checkCharLen ("AbelianGroup.charEvalRational", g, c)
      val () =
        if List.length x <> List.length (#cyc g) then
          MathError.raiseError
            (MathError.DimensionMismatch, "AbelianGroup.charEvalRational",
             "element length does not match group rank")
        else ()
    in
      case #cyc g of
        [] => Rational.zero
      | _ =>
          let
            val (ord, aList) = normalizeChar (g, c)
            val dot =
              List.foldl
                (fn ((a, xi), acc) => IntInf.+ (acc, IntInf.* (a, xi)))
                zeroI (ListPair.zip (aList, x))
            val num = IntInf.mod (dot, ord)
          in
            Rational.make (num, ord)
          end
    end

  fun charGalois (g : t, c : char_elem) : char_elem list =
    let
      val ord = charOrder (g, c)
    in
      if ord = oneI then
        [List.map (fn _ => zeroI) (#cyc g)]
      else
        let
          fun loop (k : IntInf.int, acc : char_elem list) =
            if IntInf.>= (k, ord) then List.rev acc
            else if gcdInf (k, ord) = oneI then
              loop (IntInf.+ (k, oneI), charPow (g, c, k) :: acc)
            else
              loop (IntInf.+ (k, oneI), acc)
        in
          loop (oneI, [])
        end
    end
end
