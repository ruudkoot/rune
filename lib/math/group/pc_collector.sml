(* Collection-From-The-Left (CFTL) collector and consistency verifier for
   finite power-conjugate presentations (Magma V2.30 Chapter `H70`).

   Implements: PC_COLLECTOR *)
structure PcCollector :> PC_COLLECTOR =
struct
  structure E = MathError

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type exp_vec = int vector
  type gen_power = int * int
  type word = gen_power list

  type presentation = {
    relOrders : int vector,
    powers : word vector,
    conjugates : (int * int * word) list
  }

  type t = {
    n : int,
    relOrders : int vector,
    powers : word vector,
    conj : word vector vector,
    trivialConj : bool vector vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Internal validation and conversion helpers ---- *)

  fun expVecToWord (v : exp_vec) : word =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val e = Vector.sub (v, i)
          in
            if e = 0 then go (i - 1, acc)
            else go (i - 1, (i, e) :: acc)
          end
    in
      go (n - 1, [])
    end

  fun isIdentityVec (v : exp_vec) : bool =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then true
        else Vector.sub (v, i) = 0 andalso go (i + 1)
    in
      go 0
    end

  fun checkExpVec (oper : string, col : t, v : exp_vec) : unit =
    let
      val n = #n col
      val p = #relOrders col
      val () =
        if Vector.length v <> n then
          E.raiseError
            (E.DimensionMismatch, oper,
             "exponent vector length " ^ Int.toString (Vector.length v)
             ^ " does not match generator count " ^ Int.toString n)
        else ()
      fun go i =
        if i >= n then ()
        else
          let
            val e = Vector.sub (v, i)
            val pi = Vector.sub (p, i)
          in
            if e < 0 orelse e >= pi then
              E.raiseError
                (E.Domain, oper,
                 "exponent " ^ Int.toString e ^ " at index " ^ Int.toString i
                 ^ " outside range 0.." ^ Int.toString (pi - 1))
            else
              go (i + 1)
          end
    in
      go 0
    end

  fun cleanPositiveWord (w : word) : word =
    let
      fun go ([], acc) = List.rev acc
        | go ((g, e) :: rest, acc) =
            if e = 0 then go (rest, acc)
            else
              case acc of
                (g0, e0) :: accRest =>
                  if g0 = g then go (rest, (g0, e0 + e) :: accRest)
                  else go (rest, (g, e) :: acc)
              | [] => go (rest, [(g, e)])
    in
      go (w, [])
    end

  fun isTrivialConjWord (j : int, w : word) : bool =
    case w of
      [(g, 1)] => g = j
    | _ => false

  (* ---- Core CFTL engine over positive syllable words ---- *)

  fun collectPosInternal
      (oper : string,
       maxSteps : int,
       n : int,
       relOrders : int vector,
       powers : word vector,
       conj : word vector vector,
       trivialConj : bool vector vector,
       initEv : int vector option,
       initStack : (word * int) list) : exp_vec =
    let
      val ev =
        case initEv of
          NONE => Array.array (n, 0)
        | SOME v => Array.tabulate (n, fn i => Vector.sub (v, i))

      fun allZeroAfter g =
        let
          fun go j =
            if j >= n then true
            else Array.sub (ev, j) = 0 andalso go (j + 1)
        in
          go (g + 1)
        end

      fun allCommuteAfter g =
        let
          fun go j =
            if j >= n then true
            else if Array.sub (ev, j) = 0 then go (j + 1)
            else Vector.sub (Vector.sub (trivialConj, j), g) andalso go (j + 1)
        in
          go (g + 1)
        end

      fun pushTail (g : int, stk : (word * int) list) : (word * int) list =
        let
          fun go (j, acc) =
            if j <= g then acc
            else
              let
                val ej = Array.sub (ev, j)
              in
                if ej = 0 then go (j - 1, acc)
                else
                  let
                    val () = Array.update (ev, j, 0)
                    val wjg = Vector.sub (Vector.sub (conj, j), g)
                  in
                    if List.null wjg then go (j - 1, acc)
                    else go (j - 1, (wjg, ej) :: acc)
                  end
              end
        in
          go (n - 1, stk)
        end

      fun loop (steps : int, stack : (word * int) list) : exp_vec =
        if steps > maxSteps then
          E.raiseError
            (E.Budget, oper,
             "CFTL collection exceeded step budget (" ^ Int.toString maxSteps ^ ")")
        else
          case stack of
            [] => Vector.tabulate (n, fn i => Array.sub (ev, i))
          | ([], _) :: rest => loop (steps, rest)
          | (_, 0) :: rest => loop (steps, rest)
          | (w, rep) :: rest =>
              if rep > 1 then
                loop (steps, (w, 1) :: (w, rep - 1) :: rest)
              else
                case w of
                  [] => loop (steps, rest)
                | (g, e) :: wRest =>
                    if e <= 0 then
                      loop (steps, (wRest, 1) :: rest)
                    else
                      let
                        val nextStack =
                          if List.null wRest then rest else (wRest, 1) :: rest
                        val pg = Vector.sub (relOrders, g)
                        val cur = Array.sub (ev, g)
                      in
                        if allZeroAfter g then
                          let
                            val tot = cur + e
                          in
                            if tot < pg then
                              (Array.update (ev, g, tot);
                               loop (steps + 1, nextStack))
                            else
                              let
                                val q = tot div pg
                                val r = tot mod pg
                                val () = Array.update (ev, g, r)
                                val pw = Vector.sub (powers, g)
                                val stk' =
                                  if List.null pw then nextStack
                                  else (pw, q) :: nextStack
                              in
                                loop (steps + 1, stk')
                              end
                          end
                        else if cur + e < pg andalso allCommuteAfter g then
                          (Array.update (ev, g, cur + e);
                           loop (steps + 1, nextStack))
                        else
                          let
                            val stk1 =
                              if e > 1 then ([(g, e - 1)], 1) :: nextStack
                              else nextStack
                            val stk2 = pushTail (g, stk1)
                            val nxt = cur + 1
                          in
                            if nxt < pg then
                              (Array.update (ev, g, nxt);
                               loop (steps + 1, stk2))
                            else
                              let
                                val () = Array.update (ev, g, 0)
                                val pw = Vector.sub (powers, g)
                                val stk3 =
                                  if List.null pw then stk2
                                  else (pw, 1) :: stk2
                              in
                                loop (steps + 1, stk3)
                              end
                          end
                      end
    in
      loop (0, initStack)
    end

  fun collectPos (bdg : budget, oper : string, col : t, initEv : exp_vec option, w : word) : exp_vec =
    let
      val maxSteps = #maxIters (#math bdg)
      val () =
        if maxSteps < 0 then
          E.raiseError (E.Budget, oper, "negative maxIters budget")
        else ()
    in
      collectPosInternal
        (oper, maxSteps, #n col, #relOrders col, #powers col, #conj col,
         #trivialConj col, initEv, if List.null w then [] else [(w, 1)])
    end

  (* Top-down inversion using only positive exponents: finds x with x * a = 1. *)
  fun invInternal
      (oper : string,
       maxSteps : int,
       n : int,
       relOrders : int vector,
       powers : word vector,
       conj : word vector vector,
       trivialConj : bool vector vector,
       a : exp_vec) : exp_vec =
    let
      fun collectOne w =
        collectPosInternal
          (oper, maxSteps, n, relOrders, powers, conj, trivialConj,
           NONE, if List.null w then [] else [(w, 1)])

      fun go (k : int, r : exp_vec, acc : word) : exp_vec =
        if k >= n then
          collectOne acc
        else
          let
            val e = Vector.sub (r, k)
          in
            if e = 0 then
              go (k + 1, r, acc)
            else
              let
                val pk = Vector.sub (relOrders, k)
                val d = pk - e
                val r' = collectOne ((k, d) :: expVecToWord r)
              in
                go (k + 1, r', (k, d) :: acc)
              end
          end
    in
      go (0, a, [])
    end

  (* ---- Presentation construction ---- *)

  fun init (pres : presentation) : t =
    let
      val relOrders = #relOrders pres
      val rawPowers = #powers pres
      val rawConjs = #conjugates pres
      val n = Vector.length relOrders

      val () =
        if Vector.length rawPowers <> n then
          E.raiseError
            (E.Domain, "PcCollector.init",
             "powers vector length " ^ Int.toString (Vector.length rawPowers)
             ^ " does not match relOrders length " ^ Int.toString n)
        else ()

      val () =
        let
          fun checkOrder i =
            if i >= n then ()
            else
              let
                val pi = Vector.sub (relOrders, i)
              in
                if pi < 2 then
                  E.raiseError
                    (E.Domain, "PcCollector.init",
                     "relative order at index " ^ Int.toString i
                     ^ " must be >= 2, got " ^ Int.toString pi)
                else
                  checkOrder (i + 1)
              end
        in
          checkOrder 0
        end

      fun checkUpperWord (operMsg : string, lower : int, w : word) : bool =
        let
          fun go ([], hasNeg) = hasNeg
            | go ((g, e) :: rest, hasNeg) =
                if g <= lower orelse g >= n then
                  E.raiseError
                    (E.Domain, "PcCollector.init",
                     operMsg ^ " references generator " ^ Int.toString g
                     ^ " outside (" ^ Int.toString lower ^ ", " ^ Int.toString n ^ ")")
                else
                  go (rest, hasNeg orelse e < 0)
        in
          go (w, false)
        end

      val powersHasNeg =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val hn =
                  checkUpperWord
                    ("power relation for g_" ^ Int.toString i, i, Vector.sub (rawPowers, i))
              in
                go (i + 1, acc orelse hn)
              end
        in
          go (0, false)
        end

      (* Store raw conjugate table conjArr[j][i] for 0 <= i < j < n *)
      val conjArr : word option array array =
        Array.tabulate (n, fn j => Array.array (j, NONE))

      val conjsHasNeg =
        let
          fun go ([], acc) = acc
            | go ((j, i, w) :: rest, acc) =
                if i < 0 orelse j <= i orelse j >= n then
                  E.raiseError
                    (E.Domain, "PcCollector.init",
                     "conjugate indices (" ^ Int.toString j ^ ", " ^ Int.toString i
                     ^ ") must satisfy 0 <= i < j < " ^ Int.toString n)
                else
                  let
                    val row = Array.sub (conjArr, j)
                    val () =
                      case Array.sub (row, i) of
                        SOME _ =>
                          E.raiseError
                            (E.Domain, "PcCollector.init",
                             "duplicate conjugate relation for (" ^ Int.toString j
                             ^ ", " ^ Int.toString i ^ ")")
                      | NONE => ()
                    val hn =
                      checkUpperWord
                        ("conjugate relation (" ^ Int.toString j ^ ", " ^ Int.toString i ^ ")",
                         i, w)
                    val () = Array.update (row, i, SOME w)
                  in
                    go (rest, acc orelse hn)
                  end
        in
          go (rawConjs, false)
        end

      fun rawConjWord (j, i) =
        case Array.sub (Array.sub (conjArr, j), i) of
          SOME w => w
        | NONE => [(j, 1)]
    in
      if not (powersHasNeg orelse conjsHasNeg) then
        let
          val powersVec =
            Vector.tabulate (n, fn i => cleanPositiveWord (Vector.sub (rawPowers, i)))
          val conjVec =
            Vector.tabulate (n, fn j =>
              Vector.tabulate (j, fn i => cleanPositiveWord (rawConjWord (j, i))))
          val trivVec =
            Vector.tabulate (n, fn j =>
              Vector.tabulate (j, fn i =>
                isTrivialConjWord (j, Vector.sub (Vector.sub (conjVec, j), i))))
        in
          {
            n = n,
            relOrders = relOrders,
            powers = powersVec,
            conj = conjVec,
            trivialConj = trivVec
          }
        end
      else
        (* Resolve negative exponents bottom-up from i = n - 1 down to 0. *)
        let
          val initSteps = 1000000
          val powArr = Array.array (n, ([] : word))
          val cArr = Array.tabulate (n, fn j => Array.tabulate (j, fn _ => ([] : word)))
          val tArr = Array.tabulate (n, fn j => Array.tabulate (j, fn _ => false))
          val invGenArr = Array.array (n, ([] : word))

          fun expandNeg (w : word) : word =
            let
              fun repeatWord (_, 0, acc) = acc
                | repeatWord (rw, k, acc) = repeatWord (rw, k - 1, rw @ acc)
              fun go ([], acc) = acc
                | go ((g, e) :: rest, acc) =
                    if e = 0 then go (rest, acc)
                    else if e > 0 then go (rest, (g, e) :: acc)
                    else
                      let
                        val invW = Array.sub (invGenArr, g)
                        val posE = ~e
                      in
                        go (rest, repeatWord (List.rev invW, posE, acc))
                      end
            in
              cleanPositiveWord (List.rev (go (w, [])))
            end

          fun resolveFrom i =
            if i < 0 then ()
            else
              let
                val pw = expandNeg (Vector.sub (rawPowers, i))
                val () = Array.update (powArr, i, pw)
                fun fillConjs j =
                  if j >= n then ()
                  else
                    let
                      val cw = expandNeg (rawConjWord (j, i))
                      val () = Array.update (Array.sub (cArr, j), i, cw)
                      val () = Array.update (Array.sub (tArr, j), i, isTrivialConjWord (j, cw))
                    in
                      fillConjs (j + 1)
                    end
                val () = fillConjs (i + 1)
                val pVecSnap = Vector.tabulate (n, fn k => Array.sub (powArr, k))
                val cVecSnap =
                  Vector.tabulate (n, fn r =>
                    Vector.tabulate (r, fn c => Array.sub (Array.sub (cArr, r), c)))
                val tVecSnap =
                  Vector.tabulate (n, fn r =>
                    Vector.tabulate (r, fn c => Array.sub (Array.sub (tArr, r), c)))
                val gi = Vector.tabulate (n, fn k => if k = i then 1 else 0)
                val invGi =
                  invInternal
                    ("PcCollector.init", initSteps, n, relOrders,
                     pVecSnap, cVecSnap, tVecSnap, gi)
                val () = Array.update (invGenArr, i, expVecToWord invGi)
              in
                resolveFrom (i - 1)
              end

          val () = resolveFrom (n - 1)
          val powersVec = Vector.tabulate (n, fn k => Array.sub (powArr, k))
          val conjVec =
            Vector.tabulate (n, fn r =>
              Vector.tabulate (r, fn c => Array.sub (Array.sub (cArr, r), c)))
          val trivVec =
            Vector.tabulate (n, fn r =>
              Vector.tabulate (r, fn c => Array.sub (Array.sub (tArr, r), c)))
        in
          {
            n = n,
            relOrders = relOrders,
            powers = powersVec,
            conj = conjVec,
            trivialConj = trivVec
          }
        end
    end

  (* ---- Inspection ---- *)

  fun numGens (col : t) : int = #n col

  fun relOrders (col : t) : int vector = #relOrders col

  fun order (col : t) : IntInf.int =
    Vector.foldl (fn (p, acc) => IntInf.* (acc, IntInf.fromInt p)) oneI (#relOrders col)

  fun identity (col : t) : exp_vec =
    Vector.tabulate (#n col, fn _ => 0)

  fun generator (col : t, i : int) : exp_vec =
    if i < 0 orelse i >= #n col then
      E.raiseError
        (E.Domain, "PcCollector.generator",
         "generator index " ^ Int.toString i ^ " out of range 0.." ^ Int.toString (#n col - 1))
    else
      Vector.tabulate (#n col, fn k => if k = i then 1 else 0)

  fun genPowerVec (col : t, i : int, e : int) : exp_vec =
    Vector.tabulate (#n col, fn k => if k = i then e else 0)

  (* ---- Collection and element arithmetic ---- *)

  fun mul (bdg : budget) (col : t, a : exp_vec, b : exp_vec) : exp_vec =
    let
      val () = checkExpVec ("PcCollector.mul", col, a)
      val () = checkExpVec ("PcCollector.mul", col, b)
      val wb = expVecToWord b
    in
      if List.null wb then a
      else collectPos (bdg, "PcCollector.mul", col, SOME a, wb)
    end

  fun inv (bdg : budget) (col : t, a : exp_vec) : exp_vec =
    let
      val () = checkExpVec ("PcCollector.inv", col, a)
      val maxSteps = #maxIters (#math bdg)
      val () =
        if maxSteps < 0 then
          E.raiseError (E.Budget, "PcCollector.inv", "negative maxIters budget")
        else ()
    in
      if isIdentityVec a then a
      else
        invInternal
          ("PcCollector.inv", maxSteps, #n col, #relOrders col,
           #powers col, #conj col, #trivialConj col, a)
    end

  fun pow (bdg : budget) (col : t, a : exp_vec, k : IntInf.int) : exp_vec =
    let
      val () = checkExpVec ("PcCollector.pow", col, a)
      val twoI = IntInf.fromInt 2
      fun go (base : exp_vec, exp : IntInf.int, acc : exp_vec) : exp_vec =
        if exp = zeroI then acc
        else
          let
            val (q, r) = IntInf.quotRem (exp, twoI)
            val acc' = if r = oneI then mul bdg (col, acc, base) else acc
          in
            if q = zeroI then acc'
            else go (mul bdg (col, base, base), q, acc')
          end
    in
      if k = zeroI orelse isIdentityVec a then identity col
      else if IntInf.< (k, zeroI) then
        go (inv bdg (col, a), IntInf.~ k, identity col)
      else
        go (a, k, identity col)
    end

  fun collectWord (bdg : budget) (col : t, w : word) : exp_vec =
    let
      val n = #n col
      val () =
        List.app (fn (g, _) =>
          if g < 0 orelse g >= n then
            E.raiseError
              (E.Domain, "PcCollector.collectWord",
               "generator index " ^ Int.toString g ^ " out of range 0.." ^ Int.toString (n - 1))
          else ()) w
      val invCache : word option array = Array.array (n, NONE)
      fun getInvWord g =
        case Array.sub (invCache, g) of
          SOME iw => iw
        | NONE =>
            let
              val iw = expVecToWord (inv bdg (col, generator (col, g)))
              val () = Array.update (invCache, g, SOME iw)
            in
              iw
            end
      fun hasNeg [] = false
        | hasNeg ((_, e) :: rest) = e < 0 orelse hasNeg rest
    in
      if not (hasNeg w) then
        collectPos (bdg, "PcCollector.collectWord", col, NONE, w)
      else
        (* Build positive stack items, using pow for large magnitudes. *)
        let
          val maxSteps = #maxIters (#math bdg)
          fun buildStack ([], acc) = List.rev acc
            | buildStack ((g, e) :: rest, acc) =
                if e = 0 then buildStack (rest, acc)
                else if e > 0 then
                  let
                    val pg = Vector.sub (#relOrders col, g)
                  in
                    if e >= 2 * pg then
                      let
                        val pw = expVecToWord (pow bdg (col, generator (col, g), IntInf.fromInt e))
                      in
                        if List.null pw then buildStack (rest, acc)
                        else buildStack (rest, (pw, 1) :: acc)
                      end
                    else
                      buildStack (rest, ([(g, e)], 1) :: acc)
                  end
                else
                  let
                    val pg = Vector.sub (#relOrders col, g)
                    val magInf = IntInf.~ (IntInf.fromInt e)
                  in
                    if IntInf.>= (magInf, IntInf.fromInt (2 * pg)) then
                      let
                        val pw = expVecToWord (pow bdg (col, generator (col, g), IntInf.fromInt e))
                      in
                        if List.null pw then buildStack (rest, acc)
                        else buildStack (rest, (pw, 1) :: acc)
                      end
                    else
                      let
                        val iw = getInvWord g
                        val rep = IntInf.toInt magInf
                      in
                        if List.null iw then buildStack (rest, acc)
                        else buildStack (rest, (iw, rep) :: acc)
                      end
                  end
          val stk = buildStack (w, [])
        in
          collectPosInternal
            ("PcCollector.collectWord", maxSteps, n, #relOrders col,
             #powers col, #conj col, #trivialConj col, NONE, stk)
        end
    end

  fun conjugate (bdg : budget) (col : t, x : exp_vec, y : exp_vec) : exp_vec =
    let
      val () = checkExpVec ("PcCollector.conjugate", col, x)
      val () = checkExpVec ("PcCollector.conjugate", col, y)
      val yInv = inv bdg (col, y)
    in
      mul bdg (col, mul bdg (col, yInv, x), y)
    end

  fun commutator (bdg : budget) (col : t, x : exp_vec, y : exp_vec) : exp_vec =
    let
      val () = checkExpVec ("PcCollector.commutator", col, x)
      val () = checkExpVec ("PcCollector.commutator", col, y)
      val xInv = inv bdg (col, x)
      val yInv = inv bdg (col, y)
      val xy = mul bdg (col, x, y)
    in
      mul bdg (col, mul bdg (col, xInv, yInv), xy)
    end

  fun depth (v : exp_vec) : int =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then n
        else if Vector.sub (v, i) <> 0 then i
        else go (i + 1)
    in
      go 0
    end

  fun leadingExp (v : exp_vec) : int =
    let
      val d = depth v
    in
      if d >= Vector.length v then 0 else Vector.sub (v, d)
    end

  (* ---- Newman-Vaughan-Lee consistency verification ---- *)

  fun isConsistent (bdg : budget) (col : t) : bool =
    let
      val n = #n col
      val p = #relOrders col
      val powers = #powers col

      fun colW w = collectPos (bdg, "PcCollector.isConsistent", col, NONE, w)
      fun mulV (a, b) = mul bdg (col, a, b)

      (* Test 1: (g_k * g_j) * g_i = g_k * (g_j * g_i) for 0 <= i < j < k < n *)
      fun checkTriples (i, j, k) =
        if i >= n - 2 then true
        else if j >= n - 1 then checkTriples (i + 1, i + 2, i + 3)
        else if k >= n then checkTriples (i, j + 1, j + 2)
        else
          let
            val gi = generator (col, i)
            val gk = generator (col, k)
            val kj = colW [(k, 1), (j, 1)]
            val ji = colW [(j, 1), (i, 1)]
            val lhs = mulV (kj, gi)
            val rhs = mulV (gk, ji)
          in
            lhs = rhs andalso checkTriples (i, j, k + 1)
          end

      (* Test 2: (g_j^{p_j}) * g_i = g_j^{p_j - 1} * (g_j * g_i) for 0 <= i < j < n *)
      (* Test 3: g_j * (g_i^{p_i}) = (g_j * g_i) * g_i^{p_i - 1} for 0 <= i < j < n *)
      fun checkPairs (i, j) =
        if i >= n - 1 then true
        else if j >= n then checkPairs (i + 1, i + 2)
        else
          let
            val gi = generator (col, i)
            val gj = generator (col, j)
            val pi = Vector.sub (p, i)
            val pj = Vector.sub (p, j)
            val ji = colW [(j, 1), (i, 1)]

            (* Test 2 *)
            val powJ = colW (Vector.sub (powers, j))
            val lhs2 = mulV (powJ, gi)
            val rhs2 = mulV (genPowerVec (col, j, pj - 1), ji)

            (* Test 3 *)
            val powI = colW (Vector.sub (powers, i))
            val lhs3 = mulV (gj, powI)
            val rhs3 = mulV (ji, genPowerVec (col, i, pi - 1))
          in
            lhs2 = rhs2 andalso lhs3 = rhs3 andalso checkPairs (i, j + 1)
          end

      (* Test 4: (g_i^{p_i}) * g_i = g_i * (g_i^{p_i}) for 0 <= i < n *)
      fun checkPowers i =
        if i >= n then true
        else
          let
            val gi = generator (col, i)
            val powI = colW (Vector.sub (powers, i))
            val lhs4 = mulV (powI, gi)
            val rhs4 = mulV (gi, powI)
          in
            lhs4 = rhs4 andalso checkPowers (i + 1)
          end
    in
      checkPowers 0 andalso checkPairs (0, 1) andalso checkTriples (0, 1, 2)
    end

  (* ---- Exact multiplicative element order ---- *)

  fun trialFactorInt (m : int) : int list =
    let
      fun strip (x, d, acc) =
        if x mod d = 0 then strip (x div d, d, d :: acc)
        else (x, acc)
      fun go (x, d, acc) =
        if d * d > x then
          if x > 1 then x :: acc else acc
        else if x mod d = 0 then
          let
            val (x', acc') = strip (x, d, acc)
          in
            go (x', if d = 2 then 3 else d + 2, acc')
          end
        else
          go (x, if d = 2 then 3 else d + 2, acc)
    in
      go (m, 2, [])
    end

  fun elemOrder (bdg : budget) (col : t, a : exp_vec) : IntInf.int =
    let
      val () = checkExpVec ("PcCollector.elemOrder", col, a)
      val n = #n col
    in
      if isIdentityVec a then oneI
      else
        let
          val d = depth a
          val p = #relOrders col
          fun gatherPrimes (i, bound, primes) =
            if i >= n then (bound, primes)
            else
              let
                val pi = Vector.sub (p, i)
                val ps = trialFactorInt pi
              in
                gatherPrimes (i + 1, IntInf.* (bound, IntInf.fromInt pi), ps @ primes)
              end
          val (bound, allPrimes) = gatherPrimes (d, oneI, [])
          val () =
            if not (isIdentityVec (pow bdg (col, a, bound))) then
              E.raiseError
                (E.Domain, "PcCollector.elemOrder",
                 "element does not satisfy Lagrange bound (presentation is inconsistent)")
            else ()
          fun reduceOrder ([], curOrd) = curOrd
            | reduceOrder (q :: rest, curOrd) =
                let
                  val qInf = IntInf.fromInt q
                in
                  if IntInf.rem (curOrd, qInf) = zeroI then
                    let
                      val cand = IntInf.quot (curOrd, qInf)
                    in
                      if isIdentityVec (pow bdg (col, a, cand)) then
                        reduceOrder (rest, cand)
                      else
                        reduceOrder (rest, curOrd)
                    end
                  else
                    reduceOrder (rest, curOrd)
                end
        in
          reduceOrder (allPrimes, bound)
        end
    end
end
