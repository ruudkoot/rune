(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg *)
(* M13 / P0.M4a black-box acceptance tests for lib/math/linalg Part 1:
   IntMat, RatMat, MatCtx, and MatFn under global Magma/GAP row-vector conventions. *)

structure LinalgPart1Test =
struct
  structure R = Rational
  structure ZMat = MatFn (structure R = MathAlg.IntRing)
  structure QMat = MatFn (structure R = MathAlg.RatField)

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.DivByZero => "DivByZero"
    | MathError.Singular => "Singular"
    | MathError.NotPrime => "NotPrime"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Budget => "Budget"
    | _ => "Other"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": expected " ^ mathErrorKindStr expected ^ ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")")

  fun expectDomainOrDim (label : string, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = MathError.Domain orelse kind = MathError.DimensionMismatch then
        Expect.that (label ^ "-" ^ mathErrorKindStr kind, true)
      else Expect.fail (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")")

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intMatFromList (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun ratMatFromList (rows : R.t list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map Vector.fromList rows))

  fun intMatShow (m : IntMat.t) : string =
    "[" ^
    String.concatWith "; "
      (List.map
         (fn row =>
            "[" ^ String.concatWith ", " (List.map IntInf.toString (vecToList row)) ^ "]")
         (vecToList (IntMat.toRows m))) ^
    "]"

  fun ratMatShow (m : RatMat.t) : string =
    "[" ^
    String.concatWith "; "
      (List.map
         (fn row =>
            "[" ^ String.concatWith ", " (List.map R.toString (vecToList row)) ^ "]")
         (vecToList (RatMat.toRows m))) ^
    "]"

  fun infVecShow (v : IntInf.int vector) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString (vecToList v)) ^ "]"

  fun ratNumDen (r : R.t) : IntInf.int * IntInf.int =
    let
      val (im, den) = RatMat.clearDenom (ratMatFromList [[r]])
    in
      (IntMat.sub (im, 0, 0), den)
    end

  fun evalIntPolyAtMat (p : IntPoly.t, a : IntMat.t) : IntMat.t =
    let
      val n = IntMat.rows a
      val cs = IntPoly.toCoeffs p
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val c = Vector.sub (cs, i)
            val term = IntMat.scale (c, IntMat.identity n)
          in
            go (i - 1, IntMat.add (IntMat.mul (acc, a), term))
          end
    in
      go (Vector.length cs - 1, IntMat.zero (n, n))
    end

  fun evalRatPolyAtMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows a
      val cs = RatPoly.toCoeffs p
      val zeroM = RatMat.fromIntMat (IntMat.zero (n, n))
      val idM = RatMat.identity n
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val c = Vector.sub (cs, i)
            val term = RatMat.scale (c, idM)
          in
            go (i - 1, RatMat.add (RatMat.mul (acc, a), term))
          end
    in
      go (Vector.length cs - 1, zeroM)
    end

  (* ---- FieldCtx builders for F_p (F_2, F_5) and F_9 = F_3[i]/(i^2 + 1) ---- *)
  fun xgcd (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    if b = z 0 then (a, z 1, z 0)
    else
      let
        val (g, x, y) = xgcd (b, IntInf.mod (a, b))
      in
        (g, y, IntInf.- (x, IntInf.* (IntInf.quot (a, b), y)))
      end

  fun mkFpFieldCtx (p : IntInf.int) : IntInf.int RingCtx.field_ctx =
    let
      fun norm x = IntInf.mod (x, p)
      fun add (a, b) = norm (IntInf.+ (a, b))
      fun sub (a, b) = norm (IntInf.- (a, b))
      fun neg a = norm (IntInf.- (p, a))
      fun mul (a, b) = norm (IntInf.* (a, b))
      fun invOpt a =
        let
          val x = norm a
        in
          if x = z 0 then NONE
          else
            let val (g, s, _) = xgcd (x, p)
            in if g = z 1 then SOME (norm s) else NONE
            end
        end
      fun inv a =
        case invOpt a of
          SOME v => v
        | NONE => raise MathError.Error {kind = MathError.DivByZero, oper = "fpInv", msg = "zero"}
      fun divF (a, b) = mul (a, inv b)
      fun fromInt k = norm k
      fun fromRat r =
        let val (nu, de) = ratNumDen r
        in divF (fromInt nu, fromInt de)
        end
      val ring : IntInf.int RingCtx.ring_ctx = {
        add = add,
        characteristic = p,
        compare = IntInf.compare,
        equal = fn (a, b) => norm a = norm b,
        fromInt = fromInt,
        invOpt = invOpt,
        isCommutative = true,
        isZero = fn a => norm a = z 0,
        mul = mul,
        name = "F_" ^ IntInf.toString p,
        neg = neg,
        one = z 1,
        sub = sub,
        toString = IntInf.toString,
        zero = z 0
      }
    in
      {divF = divF, fromRational = fromRat, inv = inv, ring = ring}
    end

  (* F_9 = F_3[i]/(i^2 + 1); elements are (a, b) with 0 <= a, b < 3 *)
  val f9FieldCtx : (int * int) RingCtx.field_ctx =
    let
      fun m3 x = ((x mod 3) + 3) mod 3
      fun norm (a, b) = (m3 a, m3 b)
      fun add ((a1, b1), (a2, b2)) = (m3 (a1 + a2), m3 (b1 + b2))
      fun sub ((a1, b1), (a2, b2)) = (m3 (a1 - a2), m3 (b1 - b2))
      fun neg (a, b) = (m3 (~a), m3 (~b))
      fun mul ((a1, b1), (a2, b2)) = (m3 (a1 * a2 - b1 * b2), m3 (a1 * b2 + b1 * a2))
      fun invOpt (a, b) =
        let
          val (x, y) = norm (a, b)
        in
          if x = 0 andalso y = 0 then NONE
          else
            let val n = m3 (x * x + y * y) (* n in {1, 2}, and n^(-1) = n mod 3 *)
            in SOME (m3 (x * n), m3 ((~y) * n))
            end
        end
      fun inv v =
        case invOpt v of
          SOME r => r
        | NONE => raise MathError.Error {kind = MathError.DivByZero, oper = "f9Inv", msg = "zero"}
      fun divF (u, v) = mul (u, inv v)
      fun fromInt k = (IntInf.toInt (IntInf.mod (k, z 3)), 0)
      fun fromRat r =
        let val (nu, de) = ratNumDen r
        in divF (fromInt nu, fromInt de)
        end
      fun cmp ((a1, b1), (a2, b2)) =
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | ord => ord
      val ring : (int * int) RingCtx.ring_ctx = {
        add = add,
        characteristic = z 3,
        compare = cmp,
        equal = fn (u, v) => norm u = norm v,
        fromInt = fromInt,
        invOpt = invOpt,
        isCommutative = true,
        isZero = fn (a, b) => m3 a = 0 andalso m3 b = 0,
        mul = mul,
        name = "F_9",
        neg = neg,
        one = (1, 0),
        sub = sub,
        toString = fn (a, b) => "(" ^ Int.toString a ^ "+" ^ Int.toString b ^ "i)",
        zero = (0, 0)
      }
    in
      {divF = divF, fromRational = fromRat, inv = inv, ring = ring}
    end

  fun mkFpFiniteFieldCtx (p : IntInf.int, prim : IntInf.int) : IntInf.int RingCtx.finite_field_ctx =
    {field = mkFpFieldCtx p,
     prime = p,
     degree = 1,
     order = p,
     primRoot = prim,
     frobenius = fn (x, _) => IntInf.mod (x, p)}

  val f9FiniteFieldCtx : (int * int) RingCtx.finite_field_ctx =
    {field = f9FieldCtx,
     prime = z 3,
     degree = 2,
     order = z 9,
     primRoot = (1, 1),
     frobenius = fn ((a, b), k) =>
       let
         val a' = ((a mod 3) + 3) mod 3
         val b' = ((b mod 3) + 3) mod 3
       in
         if k mod 2 = 0 then (a', b') else (a', (3 - b') mod 3)
       end}

  fun mkZModRingCtx (d : IntInf.int) : IntInf.int RingCtx.ring_ctx =
    let
      fun norm x = IntInf.mod (x, d)
      fun invOpt x =
        let val (g, s, _) = xgcd (norm x, d) in
          if g = z 1 then SOME (norm s) else NONE
        end
    in
      {add = fn (a, b) => norm (IntInf.+ (a, b)),
       characteristic = d,
       compare = IntInf.compare,
       equal = fn (a, b) => norm a = norm b,
       fromInt = norm,
       invOpt = invOpt,
       isCommutative = true,
       isZero = fn a => norm a = z 0,
       mul = fn (a, b) => norm (IntInf.* (a, b)),
       name = "Z/" ^ IntInf.toString d ^ "Z",
       neg = fn a => norm (IntInf.- (d, norm a)),
       one = norm (z 1),
       sub = fn (a, b) => norm (IntInf.- (a, b)),
       toString = IntInf.toString,
       zero = z 0}
    end

  fun isRowHnfInt (h : IntMat.t) : bool =
    let
      val r = IntMat.rows h
      val c = IntMat.cols h
      fun firstNzCol i =
        let
          fun go j =
            if j >= c then NONE
            else if IntMat.sub (h, i, j) <> z 0 then SOME j
            else go (j + 1)
        in
          go 0
        end
      fun checkRows (i, prevPiv, seenZero) =
        if i >= r then true
        else
          case firstNzCol i of
            NONE => checkRows (i + 1, prevPiv, true)
          | SOME pCol =>
              if seenZero orelse pCol <= prevPiv then false
              else
                let
                  val piv = IntMat.sub (h, i, pCol)
                  val aboveOk =
                    List.all (fn k =>
                      let val v = IntMat.sub (h, k, pCol) in
                        v >= z 0 andalso v < piv
                      end) (List.tabulate (i, fn k => k))
                in
                  piv > z 0 andalso aboveOk andalso checkRows (i + 1, pCol, false)
                end
    in
      checkRows (0, ~1, false)
    end

  fun isRrefRat (e : RatMat.t, pivs : int vector, rk : int) : bool =
    let
      val m = RatMat.rows e
      val n = RatMat.cols e
    in
      Vector.length pivs = rk andalso
      rk <= m andalso rk <= n andalso
      List.all (fn i =>
        let
          val pCol = Vector.sub (pivs, i)
          val incOk = i = 0 orelse Vector.sub (pivs, i - 1) < pCol
          val beforeZero =
            List.all (fn j => R.isZero (RatMat.sub (e, i, j)))
              (List.tabulate (pCol, fn j => j))
          val colUnit =
            List.all (fn k =>
              if k = i then RatMat.sub (e, k, pCol) = R.one
              else R.isZero (RatMat.sub (e, k, pCol)))
              (List.tabulate (m, fn k => k))
        in
          incOk andalso beforeZero andalso colUnit
        end) (List.tabulate (rk, fn i => i)) andalso
      List.all (fn i =>
        List.all (fn j => R.isZero (RatMat.sub (e, i, j)))
          (List.tabulate (n, fn j => j)))
        (List.tabulate (m - rk, fn k => rk + k))
    end

  fun isRrefCtx (rctx : 'a RingCtx.ring_ctx) (e : 'a MatCtx.mat, pivs : int vector, rk : int) : bool =
    let
      val m = Vector.length e
      val n = if m = 0 then 0 else Vector.length (Vector.sub (e, 0))
    in
      Vector.length pivs = rk andalso
      rk <= m andalso rk <= n andalso
      List.all (fn i =>
        let
          val pCol = Vector.sub (pivs, i)
          val incOk = i = 0 orelse Vector.sub (pivs, i - 1) < pCol
          val beforeZero =
            List.all (fn j => #isZero rctx (Vector.sub (Vector.sub (e, i), j)))
              (List.tabulate (pCol, fn j => j))
          val colUnit =
            List.all (fn k =>
              if k = i then #equal rctx (Vector.sub (Vector.sub (e, k), pCol), #one rctx)
              else #isZero rctx (Vector.sub (Vector.sub (e, k), pCol)))
              (List.tabulate (m, fn k => k))
        in
          incOk andalso beforeZero andalso colUnit
        end) (List.tabulate (rk, fn i => i)) andalso
      List.all (fn i =>
        List.all (fn j => #isZero rctx (Vector.sub (Vector.sub (e, i), j)))
          (List.tabulate (n, fn j => j)))
        (List.tabulate (m - rk, fn k => rk + k))
    end

  (* Small exact cofactor determinant over any commutative ring_ctx (for K[x] unimodularity checks) *)
  fun ctxRingDet (rctx : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : 'a =
    let
      val n = Vector.length m
    in
      if n = 0 then #one rctx
      else if n = 1 then Vector.sub (Vector.sub (m, 0), 0)
      else if n = 2 then
        #sub rctx (#mul rctx (Vector.sub (Vector.sub (m, 0), 0), Vector.sub (Vector.sub (m, 1), 1)),
                   #mul rctx (Vector.sub (Vector.sub (m, 0), 1), Vector.sub (Vector.sub (m, 1), 0)))
      else
        let
          fun minor (skipCol : int) : 'a MatCtx.mat =
            Vector.tabulate (n - 1, fn i =>
              let val row = Vector.sub (m, i + 1) in
                Vector.tabulate (n - 1, fn j =>
                  Vector.sub (row, if j < skipCol then j else j + 1))
              end)
          fun loop (j, acc) =
            if j >= n then acc
            else
              let
                val a0j = Vector.sub (Vector.sub (m, 0), j)
                val term = #mul rctx (a0j, ctxRingDet rctx (minor j))
                val nextAcc = if j mod 2 = 0 then #add rctx (acc, term) else #sub rctx (acc, term)
              in
                loop (j + 1, nextAcc)
              end
        in
          loop (0, #zero rctx)
        end
    end

  fun buildJordanMatRat (blocks : (R.t * int) list) : RatMat.t =
    RatMat.directSum (List.map (fn (lam, e) =>
      RatMat.fromRows (Vector.tabulate (e, fn i =>
        Vector.tabulate (e, fn j =>
          if i = j then lam else if j = i + 1 then R.one else R.zero)))) blocks)

  fun buildJordanMatCtx (rctx : 'a RingCtx.ring_ctx) (blocks : ('a * int) list) : 'a MatCtx.mat =
    MatCtx.directSum rctx (List.map (fn (lam, e) =>
      Vector.tabulate (e, fn i =>
        Vector.tabulate (e, fn j =>
          if i = j then lam else if j = i + 1 then #one rctx else #zero rctx))) blocks)
  fun ctxIdMat (rctx : 'a RingCtx.ring_ctx) (n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then #one rctx else #zero rctx))

  fun ctxZeroMat (rctx : 'a RingCtx.ring_ctx) (r : int, c : int) : 'a MatCtx.mat =
    Vector.tabulate (r, fn _ => Vector.tabulate (c, fn _ => #zero rctx))

  fun ctxScaleMat (rctx : 'a RingCtx.ring_ctx) (c : 'a, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul rctx (c, x)) row) m

  fun ctxEqMat (rctx : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    Vector.length a = Vector.length b andalso
    List.all (fn i =>
      let
        val ra = Vector.sub (a, i)
        val rb = Vector.sub (b, i)
      in
        Vector.length ra = Vector.length rb andalso
        List.all (fn j => #equal rctx (Vector.sub (ra, j), Vector.sub (rb, j)))
          (List.tabulate (Vector.length ra, fn k => k))
      end)
      (List.tabulate (Vector.length a, fn k => k))

  fun ctxIsZeroMat (rctx : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    List.all (fn row => List.all (fn x => #isZero rctx x) (vecToList row)) (vecToList m)

  fun ctxPolyDeg (rctx : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly) : int =
    let
      fun go i =
        if i < 0 then ~1
        else if #isZero rctx (Vector.sub (p, i)) then go (i - 1)
        else i
    in
      go (Vector.length p - 1)
    end

  fun ctxPolyNorm (rctx : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let val d = ctxPolyDeg rctx p
    in Vector.tabulate (d + 1, fn i => Vector.sub (p, i))
    end

  fun ctxPolyEq (rctx : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly, q : 'a PolyCtx.poly) : bool =
    let
      val np = ctxPolyNorm rctx p
      val nq = ctxPolyNorm rctx q
    in
      Vector.length np = Vector.length nq andalso
      List.all (fn i => #equal rctx (Vector.sub (np, i), Vector.sub (nq, i)))
        (List.tabulate (Vector.length np, fn k => k))
    end

  fun ctxPolyMul (rctx : 'a RingCtx.ring_ctx) (a : 'a PolyCtx.poly, b : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val da = ctxPolyDeg rctx a
      val db = ctxPolyDeg rctx b
    in
      if da < 0 orelse db < 0 then Vector.fromList []
      else
        ctxPolyNorm rctx
          (Vector.tabulate (da + db + 1, fn k =>
            List.foldl
              (fn (i, acc) =>
                let val j = k - i
                in
                  if i <= da andalso j >= 0 andalso j <= db then
                    #add rctx (acc, #mul rctx (Vector.sub (a, i), Vector.sub (b, j)))
                  else acc
                end)
              (#zero rctx)
              (List.tabulate (k + 1, fn x => x))))
    end

  fun ctxPolyDivides (fctx : 'a RingCtx.field_ctx) (divisor : 'a PolyCtx.poly, dividend : 'a PolyCtx.poly) : bool =
    let
      val rctx = #ring fctx
      val dDiv = ctxPolyDeg rctx divisor
      val dEnd = ctxPolyDeg rctx dividend
    in
      if dDiv < 0 then false
      else if dEnd < 0 then true
      else
        let
          val arr = Array.tabulate (dEnd + 1, fn i => Vector.sub (dividend, i))
          val lc = Vector.sub (divisor, dDiv)
          fun step k =
            if k < dDiv then ()
            else
              let
                val ck = Array.sub (arr, k)
              in
                if #isZero rctx ck then step (k - 1)
                else
                  let
                    val factor = #divF fctx (ck, lc)
                    val shift = k - dDiv
                    fun subLoop j =
                      if j > dDiv then ()
                      else
                        let
                          val cur = Array.sub (arr, shift + j)
                          val subVal = #mul rctx (factor, Vector.sub (divisor, j))
                        in
                          Array.update (arr, shift + j, #sub rctx (cur, subVal));
                          subLoop (j + 1)
                        end
                  in
                    subLoop 0;
                    step (k - 1)
                  end
              end
          val () = step dEnd
        in
          List.all (fn i => #isZero rctx (Array.sub (arr, i)))
            (List.tabulate (dDiv, fn i => i))
        end
    end

  fun evalCtxPolyAtMat (rctx : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly, a : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val n = Vector.length a
      val idM = ctxIdMat rctx n
      val zeroM = ctxZeroMat rctx (n, n)
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val c = Vector.sub (p, i)
            val term = ctxScaleMat rctx (c, idM)
          in
            go (i - 1, MatCtx.add rctx (MatCtx.mul rctx (acc, a), term))
          end
    in
      go (Vector.length p - 1, zeroM)
    end

  (* ---- 1. IntMat ---- *)
  fun testIntMatBasics () =
    let
      val a = intMatFromList [[1, 2, 3], [4, 5, 6]]
      val b = IntMat.fromCols (Vector.fromList [Vector.fromList [z 1, z 4],
                                                Vector.fromList [z 2, z 5],
                                                Vector.fromList [z 3, z 6]])
      val t = IntMat.tabulate (2, 3, fn (i, j) => z (i * 3 + j + 1))
      val id3 = IntMat.identity 3
      val z23 = IntMat.zero (2, 3)
      val d3 = IntMat.diagonal (Vector.fromList [z 2, z ~3, z 5])
      val p3 = IntMat.pascal (3, NONE)
      val pq3 = IntMat.pascal (3, SOME (z 2))
      val pq1 = IntMat.pascal (3, SOME (z 1))
      val cp = IntPoly.fromCoeffs (Vector.fromList [z ~6, z 11, z ~6, z 1])
      val comp = IntMat.companion cp
      val blk = IntMat.concatBlocks
        (Vector.fromList
           [Vector.fromList [IntMat.identity 2, intMatFromList [[1], [2]]],
            Vector.fromList [intMatFromList [[3, 4]], intMatFromList [[5]]]])
      val sq = intMatFromList [[2, 1], [1, 3]]
      val sq2 = intMatFromList [[0, ~1], [1, 2]]
    in
      Expect.eq (fn x => x) ("intmat-fromRows-fromCols", intMatShow a, fn () => intMatShow b);
      Expect.eq (fn x => x) ("intmat-fromRows-tabulate", intMatShow a, fn () => intMatShow t);
      Expect.that ("intmat-size", IntMat.size a = (2, 3) andalso IntMat.rows a = 2 andalso IntMat.cols a = 3);
      Expect.eq IntInf.toString ("intmat-sub-1-2", z 6, fn () => IntMat.sub (a, 1, 2));
      Expect.eq Int.toString ("intmat-toCols-len", 3, fn () => Vector.length (IntMat.toCols a));
      Expect.eq Bool.toString ("intmat-isDiag-id3", true, fn () => IntMat.isDiagonal id3);
      Expect.eq Bool.toString ("intmat-isDiag-d3", true, fn () => IntMat.isDiagonal d3);
      Expect.eq Bool.toString ("intmat-isDiag-z23", false, fn () => IntMat.isDiagonal z23);
      Expect.eq Bool.toString ("intmat-isDiag-sq", false, fn () => IntMat.isDiagonal sq);
      Expect.eq IntInf.toString ("intmat-trace-d3", z 4, fn () => IntMat.trace d3);
      Expect.eq IntInf.toString ("intmat-trace-sq", z 5, fn () => IntMat.trace sq);
      Expect.eq (fn x => x) ("intmat-pascal-3",
        intMatShow (intMatFromList [[1, 0, 0, 0], [1, 1, 0, 0], [1, 2, 1, 0], [1, 3, 3, 1]]),
        fn () => intMatShow p3);
      Expect.eq (fn x => x) ("intmat-pascal-q1=none", intMatShow p3, fn () => intMatShow pq1);
      Expect.eq (fn x => x) ("intmat-pascal-q2",
        intMatShow (intMatFromList [[1, 0, 0, 0], [1, 1, 0, 0], [1, 3, 1, 0], [1, 7, 7, 1]]),
        fn () => intMatShow pq3);
      Expect.eq IntInf.toString ("intmat-pascal-q2-det", z 1, fn () => IntMat.det pq3);
      Expect.eq IntInf.toString ("intmat-companion-det", z 6, fn () => IntMat.det comp);
      Expect.eq IntInf.toString ("intmat-companion-trace", z 6, fn () => IntMat.trace comp);
      Expect.that ("intmat-companion-charPoly", IntMat.charPoly comp = cp);
      Expect.eq (fn x => x) ("intmat-concatBlocks",
        intMatShow (intMatFromList [[1, 0, 1], [0, 1, 2], [3, 4, 5]]),
        fn () => intMatShow blk);
      Expect.eq (fn x => x) ("intmat-transpose-invol",
        intMatShow a, fn () => intMatShow (IntMat.transpose (IntMat.transpose a)));
      Expect.eq (fn x => x) ("intmat-add-sub",
        intMatShow sq, fn () => intMatShow (IntMat.subMat (IntMat.add (sq, sq2), sq2)));
      Expect.eq (fn x => x) ("intmat-neg-add",
        intMatShow (IntMat.zero (2, 2)), fn () => intMatShow (IntMat.add (sq, IntMat.neg sq)));
      Expect.eq (fn x => x) ("intmat-mulDiag",
        intMatShow (IntMat.mul (a, d3)),
        fn () => intMatShow (IntMat.mulDiag (a, Vector.fromList [z 2, z ~3, z 5])));
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-mulToDiag",
        Vector.fromList [IntMat.sub (IntMat.mul (sq, sq2), 0, 0),
                         IntMat.sub (IntMat.mul (sq, sq2), 1, 1)],
        fn () => IntMat.mulToDiag (sq, sq2));
      Expect.eq (fn x => x) ("intmat-pow-0",
        intMatShow (IntMat.identity 2), fn () => intMatShow (IntMat.pow (sq, z 0)));
      Expect.eq (fn x => x) ("intmat-pow-4",
        intMatShow (IntMat.mul (IntMat.mul (sq, sq), IntMat.mul (sq, sq))),
        fn () => intMatShow (IntMat.pow (sq, z 4)));

      (* directSum and kronecker *)
      let
        val dsEmpty = IntMat.directSum []
        val dsSq = IntMat.directSum [sq, d3]
        val dsRect = IntMat.directSum [a, intMatFromList [[7, 8]]]
        val krSq = IntMat.kronecker (sq, sq2)
        val row12 = intMatFromList [[2, ~1]]
        val krRect = IntMat.kronecker (a, row12)
      in
        Expect.that ("intmat-directSum-empty", IntMat.size dsEmpty = (0, 0));
        Expect.that ("intmat-directSum-sq-size", IntMat.size dsSq = (5, 5));
        Expect.eq IntInf.toString ("intmat-directSum-sq-det",
          IntInf.* (IntMat.det sq, IntMat.det d3), fn () => IntMat.det dsSq);
        Expect.eq IntInf.toString ("intmat-directSum-sq-trace",
          IntInf.+ (IntMat.trace sq, IntMat.trace d3), fn () => IntMat.trace dsSq);
        Expect.eq IntInf.toString ("intmat-directSum-sq-offblock0", z 0, fn () => IntMat.sub (dsSq, 0, 3));
        Expect.eq IntInf.toString ("intmat-directSum-sq-block2", z ~3, fn () => IntMat.sub (dsSq, 3, 3));
        Expect.eq (fn x => x) ("intmat-directSum-rect",
          intMatShow (intMatFromList [[1, 2, 3, 0, 0], [4, 5, 6, 0, 0], [0, 0, 0, 7, 8]]),
          fn () => intMatShow dsRect);
        Expect.that ("intmat-kronecker-sq-size", IntMat.size krSq = (4, 4));
        Expect.eq IntInf.toString ("intmat-kronecker-sq-trace",
          IntInf.* (IntMat.trace sq, IntMat.trace sq2), fn () => IntMat.trace krSq);
        Expect.eq IntInf.toString ("intmat-kronecker-sq-det",
          IntInf.* (IntInf.pow (IntMat.det sq, 2), IntInf.pow (IntMat.det sq2, 2)),
          fn () => IntMat.det krSq);
        Expect.eq (fn x => x) ("intmat-kronecker-rect",
          intMatShow (intMatFromList [[2, ~1, 4, ~2, 6, ~3], [8, ~4, 10, ~5, 12, ~6]]),
          fn () => intMatShow krRect);
        Expect.eq (fn x => x) ("intmat-kronecker-transpose",
          intMatShow (IntMat.transpose krRect),
          fn () => intMatShow (IntMat.kronecker (IntMat.transpose a, IntMat.transpose row12)))
      end
    end

  fun testIntMatDetAdjPermPoly () =
    let
      val m3 = intMatFromList [[2, ~1, 3], [1, 4, ~2], [3, 1, 5]]
      val mSing = intMatFromList [[1, 2, 3], [4, 5, 6], [7, 8, 9]] (* rank 2 *)
      val mRank1 = intMatFromList [[1, 2, 3], [2, 4, 6], [3, 6, 9]] (* rank 1 <= 3-2 *)
      val m4Rank2 = intMatFromList [[1, 0, 2, 1], [0, 1, 1, 3], [1, 1, 3, 4], [2, ~1, 3, ~1]]
      (* 22x22 CRT modular det test: A = L * diag(d) * U with det(L)=1, det(U)=1 *)
      val n22 = 22
      val l22 = IntMat.tabulate (n22, n22, fn (i, j) =>
        if i = j then z 1
        else if i > j then z (((i - j) mod 3) - 1)
        else z 0)
      val u22 = IntMat.tabulate (n22, n22, fn (i, j) =>
        if i = j then z 1
        else if i < j then z (((j - i) mod 4) - 1)
        else z 0)
      val d22Vec = Vector.tabulate (n22, fn i => z (if i mod 2 = 0 then i + 2 else ~(i + 1)))
      val a22 = IntMat.mul (l22, IntMat.mulDiag (u22, d22Vec))
      val expDet22 = Vector.foldl IntInf.* (z 1) d22Vec
      val rect = intMatFromList [[1, 2, 3], [4, 5, 6]]
      val rectFullRow = intMatFromList [[1, 3, 5], [2, 4, 7]]
      val jordan = intMatFromList [[2, 1, 0], [0, 2, 0], [0, 0, 2]]
    in
      Expect.eq IntInf.toString ("intmat-det-0x0", z 1, fn () => IntMat.det (IntMat.zero (0, 0)));
      Expect.eq IntInf.toString ("intmat-det-m3", z 22, fn () => IntMat.det m3);
      Expect.eq IntInf.toString ("intmat-det-sing", z 0, fn () => IntMat.det mSing);
      Expect.eq IntInf.toString ("intmat-det-22x22-crt", expDet22, fn () => IntMat.det a22);
      expectDomainOrDim ("intmat-det-rect", fn () => IntMat.det rect);

      (* detInt *)
      Expect.eq IntInf.toString ("intmat-detInt-sing", z 0, fn () => IntMat.detInt mSing);
      Expect.that ("intmat-detInt-m3-div",
        let val di = IntMat.detInt m3 in di <> z 0 andalso IntInf.rem (di, IntMat.det m3) = z 0 end);
      Expect.that ("intmat-detInt-rectFullRow-nonzero", IntMat.detInt rectFullRow <> z 0);

      (* adjoint: regular, rank n-1, rank <= n-2 *)
      Expect.eq (fn x => x) ("intmat-adj-reg",
        intMatShow (IntMat.scale (IntMat.det m3, IntMat.identity 3)),
        fn () => intMatShow (IntMat.mul (m3, IntMat.adjoint m3)));
      Expect.eq (fn x => x) ("intmat-adj-reg-left",
        intMatShow (IntMat.scale (IntMat.det m3, IntMat.identity 3)),
        fn () => intMatShow (IntMat.mul (IntMat.adjoint m3, m3)));
      Expect.that ("intmat-adj-rank-n-1-nonzero",
        IntMat.adjoint mSing <> IntMat.zero (3, 3));
      Expect.eq (fn x => x) ("intmat-adj-rank-n-1-prod0",
        intMatShow (IntMat.zero (3, 3)),
        fn () => intMatShow (IntMat.mul (mSing, IntMat.adjoint mSing)));
      Expect.eq (fn x => x) ("intmat-adj-rank-le-n-2-zero-3x3",
        intMatShow (IntMat.zero (3, 3)),
        fn () => intMatShow (IntMat.adjoint mRank1));
      Expect.eq (fn x => x) ("intmat-adj-rank-le-n-2-zero-4x4",
        intMatShow (IntMat.zero (4, 4)),
        fn () => intMatShow (IntMat.adjoint m4Rank2));

      (* permanent *)
      Expect.eq IntInf.toString ("intmat-perm-I4", z 1, fn () => IntMat.permanent (IntMat.identity 4));
      Expect.eq IntInf.toString ("intmat-perm-J4", z 24,
        fn () => IntMat.permanent (IntMat.tabulate (4, 4, fn _ => z 1)));
      Expect.eq IntInf.toString ("intmat-perm-derange4", z 9,
        fn () => IntMat.permanent (IntMat.tabulate (4, 4, fn (i, j) => if i = j then z 0 else z 1)));
      Expect.eq IntInf.toString ("intmat-perm-derange5", z 44,
        fn () => IntMat.permanent (IntMat.tabulate (5, 5, fn (i, j) => if i = j then z 0 else z 1)));
      Expect.eq IntInf.toString ("intmat-perm-m3", z 76, fn () => IntMat.permanent m3);

      (* rank & indexRank *)
      Expect.eq Int.toString ("intmat-rank-m3", 3, fn () => IntMat.rank m3);
      Expect.eq Int.toString ("intmat-rank-mSing", 2, fn () => IntMat.rank mSing);
      Expect.eq Int.toString ("intmat-rank-mRank1", 1, fn () => IntMat.rank mRank1);
      Expect.eq Int.toString ("intmat-rank-zero", 0, fn () => IntMat.rank (IntMat.zero (3, 4)));
      let
        val (rIdx, cIdx) = IntMat.indexRank mSing
        val subM = IntMat.tabulate (Vector.length rIdx, Vector.length cIdx,
          fn (i, j) => IntMat.sub (mSing, Vector.sub (rIdx, i), Vector.sub (cIdx, j)))
      in
        Expect.eq Int.toString ("intmat-indexRank-rlen", 2, fn () => Vector.length rIdx);
        Expect.eq Int.toString ("intmat-indexRank-clen", 2, fn () => Vector.length cIdx);
        Expect.that ("intmat-indexRank-nonsing", IntMat.det subM <> z 0)
      end;

      (* charPoly & minPoly *)
      let
        val cp3 = IntMat.charPoly m3
        val mp3 = IntMat.minPoly m3
        val cpJ = IntMat.charPoly jordan
        val mpJ = IntMat.minPoly jordan
      in
        Expect.eq (fn x => x) ("intmat-cayley-hamilton-m3",
          intMatShow (IntMat.zero (3, 3)),
          fn () => intMatShow (evalIntPolyAtMat (cp3, m3)));
        Expect.eq IntInf.toString ("intmat-charPoly-const", z ~22,
          fn () => Vector.sub (IntPoly.toCoeffs cp3, 0));
        Expect.eq IntInf.toString ("intmat-charPoly-trace", z ~11,
          fn () => Vector.sub (IntPoly.toCoeffs cp3, 2));
        Expect.eq (fn x => x) ("intmat-minPoly-m3-annih",
          intMatShow (IntMat.zero (3, 3)),
          fn () => intMatShow (evalIntPolyAtMat (mp3, m3)));
        Expect.eq (fn x => x) ("intmat-minPoly-jordan-annih",
          intMatShow (IntMat.zero (3, 3)),
          fn () => intMatShow (evalIntPolyAtMat (mpJ, jordan)));
        Expect.that ("intmat-minPoly-jordan-deg2",
          IntPoly.degree mpJ = 2 andalso IntPoly.degree cpJ = 3)
      end;

      (* pfaffian *)
      let
        val skew2 = intMatFromList [[0, 7], [~7, 0]]
        val skew3 = intMatFromList [[0, 2, ~3], [~2, 0, 5], [3, ~5, 0]]
        (* 4x4 skew with (a,b,c,d,e,f) = (2, 3, ~5, 7, ~11, 13) -> pf = 2*13 - 3*(~11) + (~5)*7 = 24 *)
        val skew4 = intMatFromList
          [[0, 2, 3, ~5],
           [~2, 0, 7, ~11],
           [~3, ~7, 0, 13],
           [5, 11, ~13, 0]]
        (* 6x6 skew with zero (0,1) entry to exercise Bareiss pivoting *)
        val skew6 = intMatFromList
          [[0, 0, 1, 2, ~1, 3],
           [0, 0, ~2, 1, 4, ~1],
           [~1, 2, 0, 3, ~2, 1],
           [~2, ~1, ~3, 0, 1, 2],
           [1, ~4, 2, ~1, 0, ~3],
           [~3, 1, ~1, ~2, 3, 0]]
        val skew6Sing = intMatFromList
          [[0, 1, 2, 0, 0, 0],
           [~1, 0, 3, 0, 0, 0],
           [~2, ~3, 0, 0, 0, 0],
           [0, 0, 0, 0, 5, 0],
           [0, 0, 0, ~5, 0, 0],
           [0, 0, 0, 0, 0, 0]]
        val b6 = intMatFromList
          [[1, 1, 0, 0, 0, 0],
           [0, 2, 1, 0, 0, 0],
           [0, 0, ~1, 1, 0, 0],
           [0, 0, 0, 3, 1, 0],
           [1, 0, 0, 0, 1, 0],
           [0, 1, 0, 0, 0, 1]]
        val pf6 = IntMat.pfaffian skew6
        val cong6 = IntMat.mul (b6, IntMat.mul (skew6, IntMat.transpose b6))
      in
        Expect.eq IntInf.toString ("intmat-pfaffian-0x0", z 1, fn () => IntMat.pfaffian (IntMat.zero (0, 0)));
        Expect.eq IntInf.toString ("intmat-pfaffian-1x1", z 0, fn () => IntMat.pfaffian (IntMat.zero (1, 1)));
        Expect.eq IntInf.toString ("intmat-pfaffian-2x2", z 7, fn () => IntMat.pfaffian skew2);
        Expect.eq IntInf.toString ("intmat-pfaffian-3x3-odd", z 0, fn () => IntMat.pfaffian skew3);
        Expect.eq IntInf.toString ("intmat-pfaffian-4x4", z 24, fn () => IntMat.pfaffian skew4);
        Expect.eq IntInf.toString ("intmat-pfaffian-4x4-sq=det", IntMat.det skew4, fn () => IntInf.* (z 24, z 24));
        Expect.eq IntInf.toString ("intmat-pfaffian-6x6-sq=det", IntMat.det skew6, fn () => IntInf.* (pf6, pf6));
        Expect.eq IntInf.toString ("intmat-pfaffian-6x6-congruence",
          IntInf.* (IntMat.det b6, pf6), fn () => IntMat.pfaffian cong6);
        Expect.eq IntInf.toString ("intmat-pfaffian-6x6-sing", z 0, fn () => IntMat.pfaffian skew6Sing)
      end
    end

  fun testIntMatHnfSnfKerQz () =
    let
      val aSq = intMatFromList [[2, 4, 6], [0, 3, 9], [4, 2, 1]]
      val aRect = intMatFromList [[6, 10, 15, 2], [4, 8, 12, 6], [2, 4, 6, 8]]
      val aTall = IntMat.transpose aRect
      val aSkew = intMatFromList [[1, 1000, 1000000], [0, 1, 1000]]
      val aSkewT = IntMat.transpose aSkew

      (* Row HNF (Magma convention: T * A = H) *)
      val {h = hSq, t = tSq} = IntMat.hnfWithTransform aSq
      val {h = hRect, t = tRect} = IntMat.hnfWithTransform aRect
      val hOnly = IntMat.hnf aSq
      val hm = IntMat.hnfMod (aSq, IntInf.* (z 3, IntInf.abs (IntMat.det aSq)))
      val hmi = IntMat.hnfModId (aSq, z 12)
      val hmiRefFull = IntMat.hnf (IntMat.concatBlocks
        (Vector.fromList [Vector.fromList [aSq],
                          Vector.fromList [IntMat.scale (z 12, IntMat.identity 3)]]))
      val hmiRef = IntMat.tabulate (3, 3, fn (i, j) => IntMat.sub (hmiRefFull, i, j))

      (* Column HNF (PARI compatibility: A * U = H) *)
      val {h = chSq, u = cuSq} = IntMat.colHnfWithTransform aSq
      val {h = chRect, u = cuRect} = IntMat.colHnfWithTransform aRect
      val chOnly = IntMat.colHnf aSq

      (* Ascending SNF (Magma convention: d_1 | d_2 | ... | d_k, zeros last) *)
      val {u = su, v = sv, d = sd} = IntMat.snfWithTransforms aRect
      val prodSnf = IntMat.mul (su, IntMat.mul (aRect, sv))
      val dOnly = IntMat.snf aRect
      val edsRect = IntMat.elementaryDivisors aRect
      val diagMix = IntMat.diagonal (Vector.fromList [z 6, z 10, z 15])
      val diagZero = IntMat.diagonal (Vector.fromList [z 6, z 0, z 2])

      (* Left kerInt (rows, k * A = 0) and rightKerInt (cols, A * k = 0) *)
      val kLeft = IntMat.kerInt aTall
      val kLeftSkew = IntMat.kerInt aSkewT
      val kRight = IntMat.rightKerInt aRect
      val kRightSkew = IntMat.rightKerInt aSkew

      (* Row saturation (`saturate`) *)
      val satMat = intMatFromList [[2, 4], [4, 10]]
      val satDiag6 = intMatFromList [[6, 0], [0, 1]]
      val satRect = intMatFromList [[2, 4, 6], [0, 6, 12]]
      val sat0 = IntMat.saturate (satMat, z 0)
      val sat2 = IntMat.saturate (satDiag6, z 2)
      val sat3 = IntMat.saturate (satDiag6, z 3)
      val satM1 = IntMat.saturate (satMat, z ~1)
      val satM2 = IntMat.saturate (satMat, z ~2)
      val satRect2 = IntMat.saturate (satRect, z 2)
      val satRect0 = IntMat.saturate (satRect, z 0)
    in
      (* Row HNF *)
      Expect.eq (fn x => x) ("intmat-hnf-ta=h-sq",
        intMatShow hSq, fn () => intMatShow (IntMat.mul (tSq, aSq)));
      Expect.eq IntInf.toString ("intmat-hnf-t-unimod-sq", z 1, fn () => IntInf.abs (IntMat.det tSq));
      Expect.eq (fn x => x) ("intmat-hnf-matches-withTransform",
        intMatShow hSq, fn () => intMatShow hOnly);
      Expect.eq (fn x => x) ("intmat-hnfMod-matches-hnf",
        intMatShow hSq, fn () => intMatShow hm);
      Expect.eq (fn x => x) ("intmat-hnfModId-matches-hnf",
        intMatShow hmiRef, fn () => intMatShow hmi);
      Expect.eq (fn x => x) ("intmat-hnf-ta=h-rect",
        intMatShow hRect, fn () => intMatShow (IntMat.mul (tRect, aRect)));
      Expect.eq IntInf.toString ("intmat-hnf-t-unimod-rect", z 1, fn () => IntInf.abs (IntMat.det tRect));
      Expect.that ("intmat-hnf-sq-upper-tri-row",
        IntMat.sub (hSq, 1, 0) = z 0 andalso IntMat.sub (hSq, 2, 0) = z 0 andalso IntMat.sub (hSq, 2, 1) = z 0 andalso
        IntMat.sub (hSq, 0, 0) > z 0 andalso IntMat.sub (hSq, 1, 1) > z 0 andalso IntMat.sub (hSq, 2, 2) > z 0 andalso
        IntMat.sub (hSq, 0, 1) >= z 0 andalso IntMat.sub (hSq, 0, 1) < IntMat.sub (hSq, 1, 1) andalso
        IntMat.sub (hSq, 0, 2) >= z 0 andalso IntMat.sub (hSq, 0, 2) < IntMat.sub (hSq, 2, 2) andalso
        IntMat.sub (hSq, 1, 2) >= z 0 andalso IntMat.sub (hSq, 1, 2) < IntMat.sub (hSq, 2, 2));
      Expect.that ("intmat-hnf-rect-canonical", isRowHnfInt hRect);

      (* Column HNF *)
      Expect.eq (fn x => x) ("intmat-colHnf-au=h-sq",
        intMatShow chSq, fn () => intMatShow (IntMat.mul (aSq, cuSq)));
      Expect.eq IntInf.toString ("intmat-colHnf-u-unimod-sq", z 1, fn () => IntInf.abs (IntMat.det cuSq));
      Expect.eq (fn x => x) ("intmat-colHnf-matches-withTransform",
        intMatShow chSq, fn () => intMatShow chOnly);
      Expect.eq (fn x => x) ("intmat-colHnf-au=h-rect",
        intMatShow chRect, fn () => intMatShow (IntMat.mul (aRect, cuRect)));
      Expect.eq IntInf.toString ("intmat-colHnf-u-unimod-rect", z 1, fn () => IntInf.abs (IntMat.det cuRect));
      Expect.that ("intmat-colHnf-sq-upper-tri",
        IntMat.sub (chSq, 1, 0) = z 0 andalso IntMat.sub (chSq, 2, 0) = z 0 andalso IntMat.sub (chSq, 2, 1) = z 0 andalso
        IntMat.sub (chSq, 0, 0) > z 0 andalso IntMat.sub (chSq, 1, 1) > z 0 andalso IntMat.sub (chSq, 2, 2) > z 0 andalso
        IntMat.sub (chSq, 0, 1) >= z 0 andalso IntMat.sub (chSq, 0, 1) < IntMat.sub (chSq, 0, 0) andalso
        IntMat.sub (chSq, 0, 2) >= z 0 andalso IntMat.sub (chSq, 0, 2) < IntMat.sub (chSq, 0, 0) andalso
        IntMat.sub (chSq, 1, 2) >= z 0 andalso IntMat.sub (chSq, 1, 2) < IntMat.sub (chSq, 1, 1));

      (* Ascending SNF and elementaryDivisors *)
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-snf-matches", sd, fn () => dOnly);
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-snf-aRect-ascending",
        Vector.fromList [z 1, z 2, z 10], fn () => sd);
      Expect.eq IntInf.toString ("intmat-snf-u-unimod", z 1, fn () => IntInf.abs (IntMat.det su));
      Expect.eq IntInf.toString ("intmat-snf-v-unimod", z 1, fn () => IntInf.abs (IntMat.det sv));
      Expect.that ("intmat-snf-uav=diag",
        IntMat.rows prodSnf = 3 andalso IntMat.cols prodSnf = 4 andalso
        List.all (fn i =>
          List.all (fn j =>
            if i = j then IntMat.sub (prodSnf, i, j) = Vector.sub (sd, i)
            else IntMat.sub (prodSnf, i, j) = z 0)
            [0, 1, 2, 3])
          [0, 1, 2]);
      Expect.that ("intmat-snf-ascending-divisibility",
        let
          val d0 = Vector.sub (sd, 0)
          val d1 = Vector.sub (sd, 1)
          val d2 = Vector.sub (sd, 2)
        in
          d0 > z 0 andalso d1 > z 0 andalso d2 > z 0 andalso
          IntInf.rem (d1, d0) = z 0 andalso IntInf.rem (d2, d1) = z 0
        end);
      Expect.that ("intmat-elementaryDivisors-aRect", edsRect = [z 1, z 2, z 10]);
      Expect.that ("intmat-elementaryDivisors-diag6-10-15",
        IntMat.elementaryDivisors diagMix = [z 1, z 30, z 30]);
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-snf-diagZero",
        Vector.fromList [z 2, z 6, z 0], fn () => IntMat.snf diagZero);
      Expect.that ("intmat-elementaryDivisors-diagZero",
        IntMat.elementaryDivisors diagZero = [z 2, z 6]);
      Expect.eq Int.toString ("intmat-snfRank", 2, fn () => IntMat.snfRank (sd, NONE));
      Expect.eq Int.toString ("intmat-snfRank-with-opt", 2, fn () => IntMat.snfRank (sd, SOME 3));

      (* Left kerInt: ker * A = 0, primitive row Z-basis, LLL-reduced *)
      Expect.eq Int.toString ("intmat-kerInt-rows", 4 - IntMat.rank aTall, fn () => IntMat.rows kLeft);
      Expect.eq Int.toString ("intmat-kerInt-cols", 4, fn () => IntMat.cols kLeft);
      Expect.eq (fn x => x) ("intmat-kerInt-zero",
        intMatShow (IntMat.zero (IntMat.rows kLeft, 3)),
        fn () => intMatShow (IntMat.mul (kLeft, aTall)));
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-kerInt-primitive-snf1",
        Vector.fromList [z 1], fn () => IntMat.snf kLeft);
      Expect.eq (fn x => x) ("intmat-kerInt-skew-zero",
        intMatShow (IntMat.zero (1, 2)),
        fn () => intMatShow (IntMat.mul (kLeftSkew, aSkewT)));
      Expect.that ("intmat-kerInt-skew-primitive-short",
        IntInf.abs (IntMat.sub (kLeftSkew, 0, 0)) = z 0 andalso
        IntInf.abs (IntMat.sub (kLeftSkew, 0, 1)) = z 1000 andalso
        IntInf.abs (IntMat.sub (kLeftSkew, 0, 2)) = z 1);

      (* Right rightKerInt: A * ker = 0, primitive col Z-basis, LLL-reduced *)
      Expect.eq Int.toString ("intmat-rightKerInt-cols", 4 - IntMat.rank aRect, fn () => IntMat.cols kRight);
      Expect.eq (fn x => x) ("intmat-rightKerInt-zero",
        intMatShow (IntMat.zero (3, IntMat.cols kRight)),
        fn () => intMatShow (IntMat.mul (aRect, kRight)));
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-rightKerInt-primitive-snf1",
        Vector.fromList [z 1], fn () => IntMat.snf kRight);
      Expect.eq (fn x => x) ("intmat-rightKerInt-skew-zero",
        intMatShow (IntMat.zero (2, 1)),
        fn () => intMatShow (IntMat.mul (aSkew, kRightSkew)));
      Expect.that ("intmat-rightKerInt-skew-primitive-short",
        IntInf.abs (IntMat.sub (kRightSkew, 0, 0)) = z 0 andalso
        IntInf.abs (IntMat.sub (kRightSkew, 1, 0)) = z 1000 andalso
        IntInf.abs (IntMat.sub (kRightSkew, 2, 0)) = z 1);

      (* saturate (row-lattice saturation) *)
      Expect.eq IntInf.toString ("intmat-saturate-0-det", z 1, fn () => IntInf.abs (IntMat.det sat0));
      Expect.that ("intmat-saturate-2-odd-det", IntInf.rem (IntMat.det sat2, z 2) <> z 0);
      Expect.that ("intmat-saturate-3-coprime3-det", IntInf.rem (IntMat.det sat3, z 3) <> z 0);
      Expect.eq IntInf.toString ("intmat-saturate--1-det", z 4, fn () => IntInf.abs (IntMat.det satM1));
      Expect.eq IntInf.toString ("intmat-saturate--2-det", z 1, fn () => IntInf.abs (IntMat.det satM2));
      Expect.that ("intmat-saturate-rect-p2-eds", IntMat.elementaryDivisors satRect2 = [z 1, z 3]);
      Expect.that ("intmat-saturate-rect-p0-eds", IntMat.elementaryDivisors satRect0 = [z 1, z 1]);
      Expect.that ("intmat-saturate-rect-same-rowspace",
        RatMat.image (RatMat.fromIntMat satRect0) = RatMat.image (RatMat.fromIntMat satRect))
    end

  (* ---- 2. RatMat ---- *)
  fun testRatMat () =
    let
      val h4 = RatMat.hilbert 4
      val h5 = RatMat.hilbert 5
      val (im4, den4) = RatMat.clearDenom h4
      val h4Re = RatMat.scale (R.make (z 1, den4), RatMat.fromIntMat im4)
      (* 18x18 Dixon lifting tests: left solveOpt (X * A = B) and right solveRightOpt (A * X = B) *)
      val n18 = 18
      val l18 = IntMat.tabulate (n18, n18, fn (i, j) =>
        if i = j then z 1 else if i > j then z (((i + j) mod 3) - 1) else z 0)
      val u18 = IntMat.tabulate (n18, n18, fn (i, j) =>
        if i = j then z 2 else if i < j then z (((i * 2 + j) mod 3) - 1) else z 0)
      val a18 = RatMat.fromIntMat (IntMat.mul (l18, u18))
      val x18Right = RatMat.fromRows (Vector.tabulate (n18, fn i =>
        Vector.fromList [q (i + 1, 3), q (n18 - i, 5)]))
      val b18Right = RatMat.mul (a18, x18Right)
      val x18Left = RatMat.transpose x18Right
      val b18Left = RatMat.mul (x18Left, a18)

      (* 3x4 rank-2 matrix: row2 = row0 + row1 *)
      val aRect = ratMatFromList [[q (1, 2), R.one, q (3, 2), R.zero],
                                  [R.one, R.fromInt 2, R.fromInt 3, R.one],
                                  [q (3, 2), R.fromInt 3, q (9, 2), R.one]]
      val bLeftOk = ratMatFromList [[R.one, R.fromInt 2, R.fromInt 3, R.zero],
                                    [q (5, 2), R.fromInt 5, q (15, 2), R.fromInt 2]]
      val bLeftBad = ratMatFromList [[R.one, R.zero, R.zero, R.zero]]
      val bRowSub = ratMatFromList [[R.one, R.fromInt 2, R.fromInt 3, R.zero],
                                    [R.zero, R.one, R.zero, R.zero]]

      val aFrob = ratMatFromList
        [[R.fromInt 2, R.one, R.zero, R.zero],
         [R.zero, R.fromInt 2, R.zero, R.zero],
         [R.zero, R.zero, R.fromInt 2, R.zero],
         [R.zero, R.zero, R.zero, R.fromInt 3]]
      (* Conjugate aFrob by invertible P (det = 1) so canonical forms are nontrivial *)
      val pConj = RatMat.fromIntMat (intMatFromList
        [[1, 1, 0, 1],
         [0, 1, 1, 0],
         [0, 0, 1, 1],
         [1, 0, 0, 3]])
      val pConjInv = Option.valOf (RatMat.invOpt pConj)
      val aFrobConj = RatMat.mul (pConj, RatMat.mul (aFrob, pConjInv))

      (* Mixed matrix with irreducible x^2 + 1 and reducible (x - 2)^2 *)
      val rot2 = ratMatFromList [[R.zero, R.fromInt ~1], [R.one, R.zero]]
      val j2 = ratMatFromList [[R.fromInt 2, R.one], [R.zero, R.fromInt 2]]
      val aMixed = RatMat.mul (pConj, RatMat.mul (RatMat.directSum [rot2, j2], pConjInv))

      val hess = RatMat.hessenberg aFrobConj
      val {form = fForm, basis = fBasis, invariantFactors = invF} = RatMat.frobenius aFrobConj
      val {form = prForm, basis = prBasis, elementaryDivisors = prEds} = RatMat.primaryRationalForm aMixed
      val jOptSplit = RatMat.jordanFormOpt aFrobConj
      val jOptNonSplit = RatMat.jordanFormOpt aMixed
      val jOptEmpty = RatMat.jordanFormOpt (RatMat.identity 0)

      val rm1 = ratMatFromList [[R.one, q (1, 2)], [q (1, 3), R.fromInt 2]]
      val rm2 = ratMatFromList [[q (1, 2), R.zero], [q (2, 3), R.fromInt ~1]]
      val rSkew4 = ratMatFromList
        [[R.zero, q (1, 2), q (2, 3), q (~3, 5)],
         [q (~1, 2), R.zero, q (4, 7), q (~1, 3)],
         [q (~2, 3), q (~4, 7), R.zero, q (5, 2)],
         [q (3, 5), q (1, 3), q (~5, 2), R.zero]]
    in
      Expect.eq (fn x => x) ("ratmat-add-subMat",
        ratMatShow rm1, fn () => ratMatShow (RatMat.subMat (RatMat.add (rm1, rm2), rm2)));
      Expect.eq (fn x => x) ("ratmat-transpose-invol",
        ratMatShow rm1, fn () => ratMatShow (RatMat.transpose (RatMat.transpose rm1)));
      Expect.eq R.toString ("ratmat-toRows-entry", q (1, 3),
        fn () => Vector.sub (Vector.sub (RatMat.toRows rm1, 1), 0));
      Expect.that ("ratmat-clearDenom-pos", den4 > z 0);
      Expect.eq (fn x => x) ("ratmat-clearDenom-roundtrip", ratMatShow h4, fn () => ratMatShow h4Re);
      Expect.eq R.toString ("ratmat-det-hilbert4", q (1, 6048000), fn () => RatMat.det h4);

      (* directSum, kronecker, pfaffian *)
      let
        val dsQ = RatMat.directSum [rm1, rm2]
        val krQ = RatMat.kronecker (rm1, rm2)
        val pfQ = RatMat.pfaffian rSkew4
        val pfExp = R.+ (R.- (R.* (q (1, 2), q (5, 2)), R.* (q (2, 3), q (~1, 3))),
                         R.* (q (~3, 5), q (4, 7)))
      in
        Expect.that ("ratmat-directSum-empty", RatMat.rows (RatMat.directSum []) = 0);
        Expect.eq R.toString ("ratmat-directSum-det",
          R.* (RatMat.det rm1, RatMat.det rm2), fn () => RatMat.det dsQ);
        Expect.eq R.toString ("ratmat-kronecker-det",
          R.* (R.* (RatMat.det rm1, RatMat.det rm1), R.* (RatMat.det rm2, RatMat.det rm2)),
          fn () => RatMat.det krQ);
        Expect.eq R.toString ("ratmat-pfaffian-0x0", R.one, fn () => RatMat.pfaffian (RatMat.identity 0));
        Expect.eq R.toString ("ratmat-pfaffian-3x3-odd", R.zero,
          fn () => RatMat.pfaffian (RatMat.fromIntMat (intMatFromList [[0, 1, ~2], [~1, 0, 3], [2, ~3, 0]])));
        Expect.eq R.toString ("ratmat-pfaffian-4x4", pfExp, fn () => pfQ);
        Expect.eq R.toString ("ratmat-pfaffian-4x4-sq=det", RatMat.det rSkew4, fn () => R.* (pfQ, pfQ))
      end;

      (case RatMat.invOpt h5 of
         NONE => Expect.fail "ratmat-invOpt-hilbert5"
       | SOME h5Inv =>
           Expect.eq (fn x => x) ("ratmat-hilbert5-inv",
             ratMatShow (RatMat.identity 5),
             fn () => ratMatShow (RatMat.mul (h5, h5Inv))));
      (case RatMat.solveOpt (a18, b18Left) of
         NONE => Expect.fail "ratmat-solveOpt-18x18-left"
       | SOME sol =>
           Expect.eq (fn x => x) ("ratmat-solveOpt-18x18-dixon-left", ratMatShow x18Left, fn () => ratMatShow sol));
      (case RatMat.solveRightOpt (a18, b18Right) of
         NONE => Expect.fail "ratmat-solveRightOpt-18x18"
       | SOME sol =>
           Expect.eq (fn x => x) ("ratmat-solveRightOpt-18x18-dixon", ratMatShow x18Right, fn () => ratMatShow sol));
      (case RatMat.invOpt a18 of
         NONE => Expect.fail "ratmat-invOpt-18x18"
       | SOME a18Inv =>
           Expect.eq (fn x => x) ("ratmat-invOpt-18x18-dixon",
             ratMatShow (RatMat.identity n18),
             fn () => ratMatShow (RatMat.mul (a18, a18Inv))));
      let
        val sing = RatMat.fromIntMat (intMatFromList [[1, 2], [2, 4]])
      in
        Expect.that ("ratmat-invOpt-sing-NONE", RatMat.invOpt sing = NONE);
        Expect.that ("ratmat-solveOpt-sing-NONE", RatMat.solveOpt (sing, RatMat.identity 2) = NONE);
        Expect.that ("ratmat-solveRightOpt-sing-NONE", RatMat.solveRightOpt (sing, RatMat.identity 2) = NONE)
      end;

      (* echelonForm, inverseImage (left), ker (left), rightKer, image (row), colSpace, imageCompl, intersect, supplement *)
      let
        val {echelon, transform, pivots, rank = eRank} = RatMat.echelonForm aRect
      in
        Expect.eq (fn x => x) ("ratmat-echelonForm-TA=E",
          ratMatShow echelon, fn () => ratMatShow (RatMat.mul (transform, aRect)));
        Expect.that ("ratmat-echelonForm-T-inv", not (R.isZero (RatMat.det transform)));
        Expect.eq Int.toString ("ratmat-echelonForm-rank", 2, fn () => eRank);
        Expect.that ("ratmat-echelonForm-rref", isRrefRat (echelon, pivots, eRank))
      end;
      (case RatMat.inverseImage (aRect, bLeftOk) of
         NONE => Expect.fail "ratmat-inverseImage-ok"
       | SOME x =>
           Expect.eq (fn s => s) ("ratmat-inverseImage-verify-XA=B",
             ratMatShow bLeftOk, fn () => ratMatShow (RatMat.mul (x, aRect))));
      Expect.that ("ratmat-inverseImage-bad-NONE", RatMat.inverseImage (aRect, bLeftBad) = NONE);
      let
        val rk = RatMat.rank aRect
        val kLeft = RatMat.ker aRect
        val kRight = RatMat.rightKer aRect
        val imRow = RatMat.image aRect
        val imCol = RatMat.colSpace aRect
        val comp = RatMat.imageCompl aRect
        val inter = RatMat.intersect (aRect, bRowSub)
        val supp = RatMat.supplement imRow
      in
        Expect.eq Int.toString ("ratmat-rank", 2, fn () => rk);
        Expect.eq Int.toString ("ratmat-ker-rows", 1, fn () => RatMat.rows kLeft);
        Expect.eq Int.toString ("ratmat-ker-cols", 3, fn () => RatMat.cols kLeft);
        Expect.eq (fn x => x) ("ratmat-ker-zero-KA=0",
          ratMatShow (RatMat.fromIntMat (IntMat.zero (1, 4))),
          fn () => ratMatShow (RatMat.mul (kLeft, aRect)));
        Expect.eq Int.toString ("ratmat-rightKer-rows", 4, fn () => RatMat.rows kRight);
        Expect.eq Int.toString ("ratmat-rightKer-cols", 2, fn () => RatMat.cols kRight);
        Expect.eq (fn x => x) ("ratmat-rightKer-zero-AK=0",
          ratMatShow (RatMat.fromIntMat (IntMat.zero (3, 2))),
          fn () => ratMatShow (RatMat.mul (aRect, kRight)));
        Expect.eq Int.toString ("ratmat-image-rows", 2, fn () => RatMat.rows imRow);
        Expect.eq Int.toString ("ratmat-image-cols", 4, fn () => RatMat.cols imRow);
        Expect.eq Int.toString ("ratmat-image-rank", 2, fn () => RatMat.rank imRow);
        Expect.that ("ratmat-image-spans-A", RatMat.inverseImage (imRow, aRect) <> NONE);
        Expect.eq Int.toString ("ratmat-colSpace-rows", 3, fn () => RatMat.rows imCol);
        Expect.eq Int.toString ("ratmat-colSpace-cols", 2, fn () => RatMat.cols imCol);
        Expect.eq Int.toString ("ratmat-colSpace-rank", 2, fn () => RatMat.rank imCol);
        Expect.eq Int.toString ("ratmat-imageCompl-len", 2, fn () => Vector.length comp);
        Expect.eq Int.toString ("ratmat-intersect-rows", 1, fn () => RatMat.rows inter);
        Expect.eq Int.toString ("ratmat-intersect-cols", 4, fn () => RatMat.cols inter);
        Expect.that ("ratmat-intersect-in-A", RatMat.inverseImage (aRect, inter) <> NONE);
        Expect.that ("ratmat-intersect-in-B", RatMat.inverseImage (bRowSub, inter) <> NONE);
        Expect.eq Int.toString ("ratmat-supplement-rows", 4, fn () => RatMat.rows supp);
        Expect.eq Int.toString ("ratmat-supplement-cols", 4, fn () => RatMat.cols supp);
        Expect.that ("ratmat-supplement-invertible", not (R.isZero (RatMat.det supp)))
      end;

      (* hessenberg, charPoly, minPoly, frobenius (basis * A = form * basis) *)
      Expect.that ("ratmat-hessenberg-subdiag",
        R.isZero (RatMat.sub (hess, 2, 0)) andalso R.isZero (RatMat.sub (hess, 3, 0)) andalso
        R.isZero (RatMat.sub (hess, 3, 1)));
      Expect.that ("ratmat-hessenberg-charPoly", RatMat.charPoly hess = RatMat.charPoly aFrobConj);
      Expect.eq (fn x => x) ("ratmat-frobenius-BA=FB",
        ratMatShow (RatMat.mul (fBasis, aFrobConj)),
        fn () => ratMatShow (RatMat.mul (fForm, fBasis)));
      Expect.that ("ratmat-frobenius-basis-inv", not (R.isZero (RatMat.det fBasis)));
      Expect.eq (fn x => x) ("ratmat-cayley-hamilton",
        ratMatShow (RatMat.fromIntMat (IntMat.zero (4, 4))),
        fn () => ratMatShow (evalRatPolyAtMat (RatMat.charPoly aFrobConj, aFrobConj)));
      Expect.eq (fn x => x) ("ratmat-minPoly-annih",
        ratMatShow (RatMat.fromIntMat (IntMat.zero (4, 4))),
        fn () => ratMatShow (evalRatPolyAtMat (RatMat.minPoly aFrobConj, aFrobConj)));
      Expect.eq Int.toString ("ratmat-frobenius-invFactors-count", 2, fn () => List.length invF);
      Expect.that ("ratmat-frobenius-invFactors-div",
        let
          val p0 = List.nth (invF, 0)
          val p1 = List.nth (invF, 1)
          val (_, remP) = RatPoly.divRem (p0, p1)
        in
          RatPoly.isZero remP andalso p0 = RatMat.minPoly aFrobConj
        end);

      (* primaryRationalForm on aMixed (irreducible x^2 + 1 and (x - 2)^2) *)
      Expect.eq (fn x => x) ("ratmat-primaryRational-BA=FB",
        ratMatShow (RatMat.mul (prBasis, aMixed)),
        fn () => ratMatShow (RatMat.mul (prForm, prBasis)));
      Expect.that ("ratmat-primaryRational-basis-inv", not (R.isZero (RatMat.det prBasis)));
      Expect.eq Int.toString ("ratmat-primaryRational-ed-count", 2, fn () => List.length prEds);
      Expect.that ("ratmat-primaryRational-eds-irred-prod",
        let
          val allIrred = List.all (fn (p, e) => e >= 1 andalso PolyFactor.isIrreducibleRat p) prEds
          val prod = List.foldl (fn ((p, e), acc) => RatPoly.mul (acc, RatPoly.pow (p, e))) RatPoly.one prEds
        in
          allIrred andalso prod = RatMat.charPoly aMixed
        end);

      (* jordanFormOpt: splits over Q vs non-split over Q vs empty *)
      (case jOptSplit of
         NONE => Expect.fail "ratmat-jordanFormOpt-split-NONE"
       | SOME {form = jForm, basis = jBasis, blocks = jBlocks} =>
           (Expect.eq (fn x => x) ("ratmat-jordan-BA=JB",
              ratMatShow (RatMat.mul (jBasis, aFrobConj)),
              fn () => ratMatShow (RatMat.mul (jForm, jBasis)));
            Expect.that ("ratmat-jordan-basis-inv", not (R.isZero (RatMat.det jBasis)));
            Expect.eq (fn x => x) ("ratmat-jordan-form-structure",
              ratMatShow (buildJordanMatRat jBlocks), fn () => ratMatShow jForm);
            Expect.eq Int.toString ("ratmat-jordan-blocks-count", 3, fn () => List.length jBlocks);
            Expect.that ("ratmat-jordan-blocks-exact",
              List.exists (fn b => b = (R.fromInt 2, 2)) jBlocks andalso
              List.exists (fn b => b = (R.fromInt 2, 1)) jBlocks andalso
              List.exists (fn b => b = (R.fromInt 3, 1)) jBlocks)));
      Expect.that ("ratmat-jordanFormOpt-nonsplit-NONE", jOptNonSplit = NONE);
      Expect.that ("ratmat-jordanFormOpt-0x0-SOME",
        case jOptEmpty of
          SOME {form, basis, blocks} =>
            RatMat.rows form = 0 andalso RatMat.rows basis = 0 andalso List.null blocks
        | NONE => false)
    end

  (* ---- 3. MatFn & MatCtx (Q, F_2, F_5, F_9, Z/mZ) ---- *)
  fun testMatFn () =
    let
      val za = ZMat.fromRows (Vector.fromList [Vector.fromList [z 1, z 2], Vector.fromList [z 3, z 4]])
      val zb = ZMat.fromRows (Vector.fromList [Vector.fromList [z 2, z 0], Vector.fromList [z 1, z 5]])
      val qa = QMat.fromRows (Vector.fromList [Vector.fromList [q (1, 2), q (1, 3)],
                                               Vector.fromList [q (1, 4), q (1, 5)]])
      val qb = QMat.fromRows (Vector.fromList [Vector.fromList [R.one, R.zero],
                                               Vector.fromList [R.zero, R.fromInt 2]])
    in
      Expect.that ("matfn-int-size", ZMat.rows za = 2 andalso ZMat.cols za = 2);
      Expect.eq IntInf.toString ("matfn-int-trace", z 5, fn () => ZMat.trace za);
      Expect.eq IntInf.toString ("matfn-int-mul-sub", z 4,
        fn () => ZMat.sub (ZMat.mul (za, zb), 0, 0));
      Expect.eq IntInf.toString ("matfn-int-add-sub", z 3,
        fn () => ZMat.sub (ZMat.add (za, zb), 0, 0));
      Expect.eq IntInf.toString ("matfn-int-subMat", z ~1,
        fn () => ZMat.sub (ZMat.subMat (za, zb), 0, 0));
      Expect.eq IntInf.toString ("matfn-int-transpose", z 3,
        fn () => ZMat.sub (ZMat.transpose za, 0, 1));
      Expect.eq R.toString ("matfn-rat-trace", q (7, 10), fn () => QMat.trace qa);
      Expect.eq R.toString ("matfn-rat-add-sub", q (1, 2),
        fn () => QMat.sub (QMat.subMat (QMat.add (qa, qb), qb), 0, 0));
      Expect.eq R.toString ("matfn-rat-mul-sub", q (2, 3),
        fn () => QMat.sub (QMat.mul (qa, qb), 0, 1));
      Expect.eq R.toString ("matfn-rat-transpose", q (1, 4),
        fn () => QMat.sub (QMat.transpose qa, 0, 1));
      Expect.eq R.toString ("matfn-rat-id-trace", R.fromInt 3, fn () => QMat.trace (QMat.identity 3))
    end

  fun testMatCtxField
      (tag : string,
       fctx : 'a RingCtx.field_ctx,
       factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list,
       irredQuad : 'a MatCtx.mat) : unit =
    let
      val rctx = #ring fctx
      val zero = #zero rctx
      val one = #one rctx
      fun c n = #fromInt rctx (z n)
      val matInv = Vector.fromList [
        Vector.fromList [c 1, c 1, c 0],
        Vector.fromList [c 0, c 1, c 1],
        Vector.fromList [c 1, c 0, c 0]
      ] (* det = 1 in every field! *)
      val matInvInv = Option.valOf (MatCtx.invOpt fctx matInv)
      val rhsLeft = Vector.fromList [Vector.fromList [c 1, c 0, c 1]]
      val rhsRight = Vector.fromList [
        Vector.fromList [c 1],
        Vector.fromList [c 0],
        Vector.fromList [c 1]
      ]
      val matRect = Vector.fromList [
        Vector.fromList [c 1, c 0, c 1],
        Vector.fromList [c 0, c 1, c 1],
        Vector.fromList [c 1, c 1, c 0]
      ]
      val matFrob1 = Vector.fromList [
        Vector.fromList [zero, one, zero],
        Vector.fromList [one, one, zero],
        Vector.fromList [zero, zero, one]
      ]
      (* 2 invariant factors [(x-1)^2, x-1] over every field; conjugate by matInv *)
      val matFrob2Raw = Vector.fromList [
        Vector.fromList [one, one, zero],
        Vector.fromList [zero, one, zero],
        Vector.fromList [zero, zero, one]
      ]
      val matFrob2 = MatCtx.mul rctx (matInv, MatCtx.mul rctx (matFrob2Raw, matInvInv))
      val bSubRows = Vector.fromList [
        Vector.fromList [one, zero, zero],
        Vector.fromList [zero, zero, one]
      ]
      val kerLeft = MatCtx.ker fctx matRect
      val kerRight = MatCtx.rightKer fctx matRect
      val imRow = MatCtx.image fctx matRect
      val imCol = MatCtx.colSpace fctx matRect
      val inter = MatCtx.intersect fctx (imRow, bSubRows)
      val supp = MatCtx.supplement fctx (Vector.fromList [
        Vector.fromList [one, one, zero]
      ])
      val {echelon, transform, pivots, rank = eRank} = MatCtx.echelonForm fctx matRect

      (* 4x4 skew-symmetric matrix with pfaffian = -1 (nonzero in Q, F_2, F_5, F_9) *)
      val neg = #neg rctx
      val skew4 = Vector.fromList [
        Vector.fromList [zero, c 1, c 2, c 2],
        Vector.fromList [neg (c 1), zero, c 1, c 2],
        Vector.fromList [neg (c 2), neg (c 1), zero, c 1],
        Vector.fromList [neg (c 2), neg (c 2), neg (c 1), zero]
      ]
      val pf4 = MatCtx.pfaffian rctx skew4

      fun checkFrob (subTag : string, a : 'a MatCtx.mat, expectedCountOpt : int option) =
        let
          val cp = MatCtx.charPoly fctx a
          val mp = MatCtx.minPoly fctx a
          val {form = fForm, basis = fBasis, invariantFactors = invF} = MatCtx.frobenius fctx a
          fun checkChain [] = true
            | checkChain [_] = true
            | checkChain (p1 :: p2 :: rest) = ctxPolyDivides fctx (p2, p1) andalso checkChain (p2 :: rest)
        in
          Expect.that (subTag ^ "-cayley-hamilton",
            ctxIsZeroMat rctx (evalCtxPolyAtMat rctx (cp, a)));
          Expect.that (subTag ^ "-minPoly-annih",
            ctxIsZeroMat rctx (evalCtxPolyAtMat rctx (mp, a)));
          Expect.that (subTag ^ "-minPoly-div-charPoly", ctxPolyDivides fctx (mp, cp));
          Expect.that (subTag ^ "-frobenius-BA=FB",
            ctxEqMat rctx (MatCtx.mul rctx (fBasis, a), MatCtx.mul rctx (fForm, fBasis)));
          Expect.that (subTag ^ "-frobenius-basis-inv", not (#isZero rctx (MatCtx.det fctx fBasis)));
          Expect.that (subTag ^ "-frobenius-invFactors-nonempty", not (List.null invF));
          Expect.that (subTag ^ "-frobenius-invFactors-hd=minPoly",
            ctxPolyEq rctx (hd invF, mp));
          Expect.that (subTag ^ "-frobenius-invFactors-prod=charPoly",
            let
              val prod = List.foldl (fn (p, acc) => ctxPolyMul rctx (acc, p)) (Vector.fromList [one]) invF
            in
              ctxPolyEq rctx (prod, cp)
            end);
          Expect.that (subTag ^ "-frobenius-invFactors-div", checkChain invF);
          (case expectedCountOpt of
             NONE => ()
           | SOME cnt =>
               Expect.eq Int.toString (subTag ^ "-frobenius-invFactors-count", cnt,
                 fn () => List.length invF))
        end
    in
      Expect.that (tag ^ "-transpose-invol",
        ctxEqMat rctx (MatCtx.transpose (MatCtx.transpose matInv), matInv));
      Expect.that (tag ^ "-add-subMat",
        ctxEqMat rctx (MatCtx.subMat rctx (MatCtx.add rctx (matInv, matFrob1), matFrob1), matInv));
      Expect.that (tag ^ "-subMat-self-zero",
        ctxIsZeroMat rctx (MatCtx.subMat rctx (matInv, matInv)));
      Expect.that (tag ^ "-det-inv", #equal rctx (MatCtx.det fctx matInv, one));
      Expect.eq Int.toString (tag ^ "-rank-inv", 3, fn () => MatCtx.rank fctx matInv);

      (* directSum, kronecker, pfaffian *)
      let
        val ds = MatCtx.directSum rctx [matInv, irredQuad]
        val kr = MatCtx.kronecker rctx (irredQuad, matInv)
      in
        Expect.eq Int.toString (tag ^ "-directSum-rows", 5, fn () => Vector.length ds);
        Expect.that (tag ^ "-directSum-det",
          #equal rctx (MatCtx.det fctx ds, #mul rctx (MatCtx.det fctx matInv, MatCtx.det fctx irredQuad)));
        Expect.eq Int.toString (tag ^ "-kronecker-rows", 6, fn () => Vector.length kr);
        Expect.that (tag ^ "-pfaffian-4x4", #equal rctx (pf4, neg one));
        Expect.that (tag ^ "-pfaffian-sq=det",
          #equal rctx (#mul rctx (pf4, pf4), MatCtx.det fctx skew4))
      end;

      (case MatCtx.invOpt fctx matInv of
         NONE => Expect.fail (tag ^ "-invOpt-NONE")
       | SOME inv =>
           Expect.that (tag ^ "-invOpt-ok",
             ctxEqMat rctx (MatCtx.mul rctx (matInv, inv), ctxIdMat rctx 3)));
      (case MatCtx.solveOpt fctx (matInv, rhsLeft) of
         NONE => Expect.fail (tag ^ "-solveOpt-NONE")
       | SOME sol =>
           Expect.that (tag ^ "-solveOpt-left-ok",
             ctxEqMat rctx (MatCtx.mul rctx (sol, matInv), rhsLeft)));
      (case MatCtx.solveRightOpt fctx (matInv, rhsRight) of
         NONE => Expect.fail (tag ^ "-solveRightOpt-NONE")
       | SOME sol =>
           Expect.that (tag ^ "-solveRightOpt-ok",
             ctxEqMat rctx (MatCtx.mul rctx (matInv, sol), rhsRight)));
      (case MatCtx.inverseImage fctx (matInv, rhsLeft) of
         NONE => Expect.fail (tag ^ "-inverseImage-NONE")
       | SOME sol =>
           Expect.that (tag ^ "-inverseImage-left-ok",
             ctxEqMat rctx (MatCtx.mul rctx (sol, matInv), rhsLeft)));

      (* echelonForm *)
      Expect.that (tag ^ "-echelonForm-TA=E",
        ctxEqMat rctx (MatCtx.mul rctx (transform, matRect), echelon));
      Expect.that (tag ^ "-echelonForm-T-inv", not (#isZero rctx (MatCtx.det fctx transform)));
      Expect.eq Int.toString (tag ^ "-echelonForm-rank", MatCtx.rank fctx matRect, fn () => eRank);
      Expect.that (tag ^ "-echelonForm-rref", isRrefCtx rctx (echelon, pivots, eRank));

      (* ker (left rows), rightKer (right cols), image (row space), colSpace, intersect, supplement *)
      Expect.eq Int.toString (tag ^ "-ker-rows", 3 - MatCtx.rank fctx matRect,
        fn () => Vector.length kerLeft);
      Expect.that (tag ^ "-ker-annih-KA=0",
        Vector.length kerLeft = 0 orelse
        ctxIsZeroMat rctx (MatCtx.mul rctx (kerLeft, matRect)));
      Expect.eq Int.toString (tag ^ "-rightKer-cols", 3 - MatCtx.rank fctx matRect,
        fn () => if Vector.length kerRight = 0 then 0 else Vector.length (Vector.sub (kerRight, 0)));
      Expect.that (tag ^ "-rightKer-annih-AK=0",
        Vector.length kerRight = 0 orelse Vector.length (Vector.sub (kerRight, 0)) = 0 orelse
        ctxIsZeroMat rctx (MatCtx.mul rctx (matRect, kerRight)));
      Expect.eq Int.toString (tag ^ "-image-rank", MatCtx.rank fctx matRect,
        fn () => MatCtx.rank fctx imRow);
      Expect.that (tag ^ "-image-spans-A", Option.isSome (MatCtx.inverseImage fctx (imRow, matRect)));
      Expect.eq Int.toString (tag ^ "-colSpace-rank", MatCtx.rank fctx matRect,
        fn () => MatCtx.rank fctx imCol);
      Expect.that (tag ^ "-intersect-in-both",
        Vector.length inter = 0 orelse
        (Option.isSome (MatCtx.inverseImage fctx (imRow, inter)) andalso
         Option.isSome (MatCtx.inverseImage fctx (bSubRows, inter))));
      Expect.that (tag ^ "-supplement-inv", not (#isZero rctx (MatCtx.det fctx supp)));

      checkFrob (tag ^ "-frob1", matFrob1, NONE);
      checkFrob (tag ^ "-frob2", matFrob2, SOME 2);

      (* primaryRationalForm & jordanFormOpt *)
      let
        val {form = prForm, basis = prBasis, elementaryDivisors = prEds} =
          MatCtx.primaryRationalForm fctx factorPoly irredQuad
      in
        Expect.that (tag ^ "-primaryRational-irred-BA=FB",
          ctxEqMat rctx (MatCtx.mul rctx (prBasis, irredQuad), MatCtx.mul rctx (prForm, prBasis)));
        Expect.that (tag ^ "-primaryRational-irred-basis-inv", not (#isZero rctx (MatCtx.det fctx prBasis)));
        Expect.eq Int.toString (tag ^ "-primaryRational-irred-ed-count", 1, fn () => List.length prEds);
        Expect.that (tag ^ "-jordanFormOpt-irred-NONE",
          not (Option.isSome (MatCtx.jordanFormOpt fctx factorPoly irredQuad)))
      end;
      (case MatCtx.jordanFormOpt fctx factorPoly matFrob2 of
         NONE => Expect.fail (tag ^ "-jordanFormOpt-frob2-NONE")
       | SOME {form = jForm, basis = jBasis, blocks = jBlocks} =>
           (Expect.that (tag ^ "-jordan-BA=JB",
              ctxEqMat rctx (MatCtx.mul rctx (jBasis, matFrob2), MatCtx.mul rctx (jForm, jBasis)));
            Expect.that (tag ^ "-jordan-basis-inv", not (#isZero rctx (MatCtx.det fctx jBasis)));
            Expect.that (tag ^ "-jordan-form-structure",
              ctxEqMat rctx (jForm, buildJordanMatCtx rctx jBlocks));
            Expect.eq Int.toString (tag ^ "-jordan-blocks-count", 2, fn () => List.length jBlocks);
            Expect.that (tag ^ "-jordan-blocks-1-2-and-1-1",
              List.exists (fn (lam, e) => #equal rctx (lam, one) andalso e = 2) jBlocks andalso
              List.exists (fn (lam, e) => #equal rctx (lam, one) andalso e = 1) jBlocks)))
    end

  fun testMatCtxF9Specific () =
    let
      val rctx = #ring f9FieldCtx
      val iElem = (0, 1) (* i in F_9 with i^2 = -1 *)
      val a = Vector.fromList [
        Vector.fromList [iElem, (1, 1)],
        Vector.fromList [(2, 1), (1, 2)]
      ]
      val sing = Vector.fromList [
        Vector.fromList [iElem, (1, 0)],
        Vector.fromList [(2, 0), iElem] (* (0,1)*(0,1) - 1*2 = -1 - 2 = 0 mod 3 *)
      ]
      val rhsLeft = Vector.fromList [Vector.fromList [(1, 0), (0, 1)]]
      val rhsLeftBad = Vector.fromList [Vector.fromList [(1, 0), (0, 0)]]
      (* Rotation matrix [[0, -1], [1, 0]] splits over F_9 with eigenvalues i and -i! *)
      val rotF9 = Vector.fromList [
        Vector.fromList [(0, 0), (2, 0)],
        Vector.fromList [(1, 0), (0, 0)]
      ]
      fun factorF9 p = #2 (PolyCtx.factorFiniteField f9FiniteFieldCtx p)
    in
      Expect.that ("F9-det-sing-0", #isZero rctx (MatCtx.det f9FieldCtx sing));
      Expect.that ("F9-invOpt-sing-NONE", MatCtx.invOpt f9FieldCtx sing = NONE);
      Expect.that ("F9-solveOpt-sing-NONE", MatCtx.solveOpt f9FieldCtx (sing, rhsLeft) = NONE);
      Expect.that ("F9-inverseImage-bad-NONE", MatCtx.inverseImage f9FieldCtx (sing, rhsLeftBad) = NONE);
      (case MatCtx.invOpt f9FieldCtx a of
         NONE => Expect.fail "F9-invOpt-nonsing"
       | SOME invA =>
           Expect.that ("F9-invOpt-verify",
             ctxEqMat rctx (MatCtx.mul rctx (a, invA), ctxIdMat rctx 2)));
      (case MatCtx.jordanFormOpt f9FieldCtx factorF9 rotF9 of
         NONE => Expect.fail "F9-jordan-rot-splits"
       | SOME {form, basis, blocks} =>
           (Expect.that ("F9-jordan-rot-BA=JB",
              ctxEqMat rctx (MatCtx.mul rctx (basis, rotF9), MatCtx.mul rctx (form, basis)));
            Expect.eq Int.toString ("F9-jordan-rot-blocks", 2, fn () => List.length blocks);
            Expect.that ("F9-jordan-rot-eigs-pm-i",
              List.exists (fn (lam, e) => #equal rctx (lam, (0, 1)) andalso e = 1) blocks andalso
              List.exists (fn (lam, e) => #equal rctx (lam, (0, 2)) andalso e = 1) blocks)))
    end

  fun testMatCtxEuclidean () =
    let
      (* 1. Over Z (RingCtx.intEuclideanCtx) cross-checked against IntMat *)
      val aInt = intMatFromList [[6, 10, 15, 2], [4, 8, 12, 6], [2, 4, 6, 8]]
      val {h = hz, t = tz} = MatCtx.hnfEuclidean RingCtx.intEuclideanCtx (IntMat.toRows aInt)
      val {u = uz, v = vz, d = dz} = MatCtx.snfEuclidean RingCtx.intEuclideanCtx (IntMat.toRows aInt)

      (* 2. Over Q[x] and F_5[x]: HNF, SNF, and characteristic matrix x*I - A vs frobenius *)
      fun testPolyField (tag : string, fctx : 'a RingCtx.field_ctx) =
        let
          val rctx = #ring fctx
          val euc = PolyCtx.polyEuclideanCtx fctx
          val pRing = #ring euc
          fun c n = #fromInt rctx (z n)
          fun pFromInts xs = PolyCtx.normalize rctx (Vector.fromList (List.map c xs))
          fun isMonicPoly (p : 'a PolyCtx.poly) =
            let val d = PolyCtx.degree p in
              d >= 0 andalso #equal rctx (Vector.sub (p, d), #one rctx)
            end
          fun isUnimodPolyMat (u : 'a PolyCtx.poly MatCtx.mat) =
            let val d = ctxRingDet pRing u in
              PolyCtx.degree d = 0 andalso not (#isZero rctx (Vector.sub (d, 0)))
            end
          fun checkPolyHnf (m : int, n : int, h : 'a PolyCtx.poly MatCtx.mat) =
            let
              fun go (i, prevPiv, seenZero) =
                if i >= m then true
                else
                  let
                    val row = Vector.sub (h, i)
                    fun findPiv j =
                      if j >= n then NONE
                      else if not (#isZero pRing (Vector.sub (row, j))) then SOME j
                      else findPiv (j + 1)
                  in
                    case findPiv 0 of
                      NONE => go (i + 1, prevPiv, true)
                    | SOME pCol =>
                        if seenZero orelse pCol <= prevPiv then false
                        else
                          let
                            val piv = Vector.sub (row, pCol)
                            val dp = PolyCtx.degree piv
                            val aboveOk =
                              List.all (fn k =>
                                PolyCtx.degree (Vector.sub (Vector.sub (h, k), pCol)) < dp)
                                (List.tabulate (i, fn k => k))
                          in
                            isMonicPoly piv andalso aboveOk andalso go (i + 1, pCol, false)
                          end
                  end
            in
              go (0, ~1, false)
            end

          (* Characteristic matrix x*I - A for 4x4 matrix with 2 nontrivial invariant factors *)
          val aScalar = Vector.fromList [
            Vector.fromList [c 2, c 1, c 0, c 0],
            Vector.fromList [c 0, c 2, c 0, c 0],
            Vector.fromList [c 0, c 0, c 2, c 0],
            Vector.fromList [c 0, c 0, c 0, c 3]
          ]
          val xMinusA = Vector.tabulate (4, fn i =>
            Vector.tabulate (4, fn j =>
              let val aij = Vector.sub (Vector.sub (aScalar, i), j) in
                if i = j then PolyCtx.normalize rctx (Vector.fromList [#neg rctx aij, #one rctx])
                else PolyCtx.normalize rctx (Vector.fromList [#neg rctx aij])
              end))
          val {h = hChar, t = tChar} = MatCtx.hnfEuclidean euc xMinusA
          val {u = uChar, v = vChar, d = dChar} = MatCtx.snfEuclidean euc xMinusA
          val {invariantFactors = frobInvs, ...} = MatCtx.frobenius fctx aScalar
          val nonUnitRev =
            List.rev (List.filter (fn p => PolyCtx.degree p >= 1) (vecToList dChar))

          (* Rectangular 2x3 rank-deficient polynomial matrix *)
          val mRect = Vector.fromList [
            Vector.fromList [pFromInts [1, 1], pFromInts [~1, 0, 1], pFromInts [2, 2]],
            Vector.fromList [pFromInts [2, 2], pFromInts [~2, 0, 2], pFromInts [4, 4]]
          ]
          val {h = hRect, t = tRect} = MatCtx.hnfEuclidean euc mRect
          val {u = uRect, v = vRect, d = dRect} = MatCtx.snfEuclidean euc mRect
        in
          Expect.that (tag ^ "-hnf-char-TA=H",
            ctxEqMat pRing (MatCtx.mul pRing (tChar, xMinusA), hChar));
          Expect.that (tag ^ "-hnf-char-T-unimod", isUnimodPolyMat tChar);
          Expect.that (tag ^ "-hnf-char-shape", checkPolyHnf (4, 4, hChar));

          Expect.that (tag ^ "-snf-char-UAV=D",
            let val prod = MatCtx.mul pRing (uChar, MatCtx.mul pRing (xMinusA, vChar)) in
              List.all (fn i =>
                List.all (fn j =>
                  if i = j then #equal pRing (Vector.sub (Vector.sub (prod, i), j), Vector.sub (dChar, i))
                  else #isZero pRing (Vector.sub (Vector.sub (prod, i), j)))
                  [0, 1, 2, 3])
                [0, 1, 2, 3]
            end);
          Expect.that (tag ^ "-snf-char-U-unimod", isUnimodPolyMat uChar);
          Expect.that (tag ^ "-snf-char-V-unimod", isUnimodPolyMat vChar);
          Expect.that (tag ^ "-snf-char-ascending-div",
            List.all (fn i => isMonicPoly (Vector.sub (dChar, i))) [0, 1, 2, 3] andalso
            List.all (fn i => Option.isSome (#exactDiv euc (Vector.sub (dChar, i + 1), Vector.sub (dChar, i))))
              [0, 1, 2]);
          Expect.eq Int.toString (tag ^ "-snf-char-matches-frob-len",
            List.length frobInvs, fn () => List.length nonUnitRev);
          Expect.that (tag ^ "-snf-char-matches-frob-invs",
            ListPair.all (fn (p, qv) => ctxPolyEq rctx (p, qv)) (nonUnitRev, frobInvs));

          (* Rectangular rank-1 polynomial matrix *)
          Expect.that (tag ^ "-hnf-rect-TA=H",
            ctxEqMat pRing (MatCtx.mul pRing (tRect, mRect), hRect));
          Expect.that (tag ^ "-hnf-rect-T-unimod", isUnimodPolyMat tRect);
          Expect.that (tag ^ "-hnf-rect-shape", checkPolyHnf (2, 3, hRect));
          Expect.that (tag ^ "-snf-rect-UAV=D",
            let val prod = MatCtx.mul pRing (uRect, MatCtx.mul pRing (mRect, vRect)) in
              List.all (fn i =>
                List.all (fn j =>
                  if i = j then #equal pRing (Vector.sub (Vector.sub (prod, i), j), Vector.sub (dRect, i))
                  else #isZero pRing (Vector.sub (Vector.sub (prod, i), j)))
                  [0, 1, 2])
                [0, 1]
            end);
          Expect.that (tag ^ "-snf-rect-d0-x+1",
            ctxPolyEq rctx (Vector.sub (dRect, 0), pFromInts [1, 1]));
          Expect.that (tag ^ "-snf-rect-d1-zero", #isZero pRing (Vector.sub (dRect, 1)))
        end

      (* 3. Division-free MatCtx.pfaffian over Z/12Z (ring with zero divisors) *)
      val z12Ctx = mkZModRingCtx (z 12)
      val skew6Int = intMatFromList
        [[0, 2, 3, 4, 5, 6],
         [~2, 0, 1, 2, 3, 4],
         [~3, ~1, 0, 5, 2, 1],
         [~4, ~2, ~5, 0, 3, 2],
         [~5, ~3, ~2, ~3, 0, 7],
         [~6, ~4, ~1, ~2, ~7, 0]]
      val skew6Z12 = Vector.map (Vector.map (fn x => IntInf.mod (x, z 12))) (IntMat.toRows skew6Int)
      val pfZ12 = MatCtx.pfaffian z12Ctx skew6Z12
      val pfZ12Ref = IntInf.mod (IntMat.pfaffian skew6Int, z 12)
    in
      Expect.eq (fn x => x) ("euc-Z-hnf-TA=H",
        intMatShow (IntMat.fromRows hz),
        fn () => intMatShow (IntMat.mul (IntMat.fromRows tz, aInt)));
      Expect.eq (fn x => x) ("euc-Z-hnf-matches-IntMat",
        intMatShow (IntMat.hnf aInt), fn () => intMatShow (IntMat.fromRows hz));
      Expect.equal (fn (a, b) => a = b, infVecShow) ("euc-Z-snf-matches-IntMat",
        IntMat.snf aInt, fn () => dz);
      Expect.eq IntInf.toString ("euc-Z-snf-u-unimod", z 1,
        fn () => IntInf.abs (IntMat.det (IntMat.fromRows uz)));
      Expect.eq IntInf.toString ("euc-Z-snf-v-unimod", z 1,
        fn () => IntInf.abs (IntMat.det (IntMat.fromRows vz)));

      testPolyField ("Qx", RingCtx.ratFieldCtx);
      testPolyField ("F5x", mkFpFieldCtx (z 5));

      Expect.eq IntInf.toString ("pfaffian-Z12-zero-divisors", pfZ12Ref, fn () => pfZ12)
    end

  fun testMatCtxModBasics () =
    let
      val am = intMatFromList [[1, 2, 3], [4, 5, 6], [7, 8, 10]]
      val aInvMod = intMatFromList [[2, 1], [5, 3]]
      val aInvMod15 = intMatFromList [[2, 1], [1, 2]] (* det = 3, gcd(3, 15) = 3 *)
      val aUnit15Ok = intMatFromList [[2, 1], [1, 4]] (* det = 7, gcd(7, 15) = 1 *)
      val aNonInv12 = intMatFromList [[2, 1], [4, 5]] (* det = 6, gcd(6, 12) = 6 *)
      val aMod = intMatFromList [[2, 4, 6], [3, 6, 9]]
      val aHowell = intMatFromList [[2, 3], [0, 0]] (* 6 * [2, 3] = [0, 6] mod 12 *)
      val h12 = MatCtx.modHnf (aMod, z 12)
      val h15 = MatCtx.modHnf (aMod, z 15)
      val hHowell = MatCtx.modHnf (aHowell, z 12)
      val im12 = MatCtx.imageMod (aMod, z 12)
      val k12 = MatCtx.kerMod (aMod, z 12)
      val k15 = MatCtx.kerMod (aMod, z 15)
      val prodK12 = IntMat.mul (k12, aMod)
      val prodK15 = IntMat.mul (k15, aMod)
      fun allEntriesMod (m, d) =
        List.all (fn row => List.all (fn x => x >= z 0 andalso x < d) (vecToList row))
          (vecToList (IntMat.toRows m))
      fun allZeroMod (m, d) =
        List.all (fn row => List.all (fn x => IntInf.mod (x, d) = z 0) (vecToList row))
          (vecToList (IntMat.toRows m))
    in
      Expect.eq IntInf.toString ("matctx-detMod-12",
        IntInf.mod (IntMat.det am, z 12), fn () => MatCtx.detMod (am, z 12));
      Expect.eq IntInf.toString ("matctx-detMod-15",
        IntInf.mod (IntMat.det am, z 15), fn () => MatCtx.detMod (am, z 15));
      (case MatCtx.invMod (aInvMod, z 12) of
         NONE => Expect.fail "matctx-invMod-12"
       | SOME inv =>
           let val p = IntMat.mul (aInvMod, inv)
           in
             Expect.that ("matctx-invMod-12-verify",
               IntInf.mod (IntMat.sub (p, 0, 0), z 12) = z 1 andalso
               IntInf.mod (IntMat.sub (p, 0, 1), z 12) = z 0 andalso
               IntInf.mod (IntMat.sub (p, 1, 0), z 12) = z 0 andalso
               IntInf.mod (IntMat.sub (p, 1, 1), z 12) = z 1)
           end);
      (case MatCtx.invMod (aUnit15Ok, z 15) of
         NONE => Expect.fail "matctx-invMod-15"
       | SOME inv =>
           let val p = IntMat.mul (aUnit15Ok, inv)
           in
             Expect.that ("matctx-invMod-15-verify",
               IntInf.mod (IntMat.sub (p, 0, 0), z 15) = z 1 andalso
               IntInf.mod (IntMat.sub (p, 0, 1), z 15) = z 0 andalso
               IntInf.mod (IntMat.sub (p, 1, 0), z 15) = z 0 andalso
               IntInf.mod (IntMat.sub (p, 1, 1), z 15) = z 1)
           end);
      Expect.that ("matctx-invMod-12-nonunit-NONE", MatCtx.invMod (aNonInv12, z 12) = NONE);
      Expect.that ("matctx-invMod-15-nonunit-NONE", MatCtx.invMod (aInvMod15, z 15) = NONE);

      (* Row Howell normal form (modHnf) and imageMod invariants *)
      Expect.that ("matctx-modHnf-12-range", allEntriesMod (h12, z 12));
      Expect.that ("matctx-modHnf-15-range", allEntriesMod (h15, z 15));
      Expect.that ("matctx-modHnf-12-spans-A-rows",
        List.all (fn row =>
          MatCtx.solveMod (h12, Vector.fromList [z 12, z 12, z 12], row, false) <> NONE)
          (vecToList (IntMat.toRows aMod)));
      Expect.that ("matctx-A-spans-modHnf-12-rows",
        List.all (fn row =>
          MatCtx.solveMod (aMod, Vector.fromList [z 12, z 12, z 12], row, false) <> NONE)
          (vecToList (IntMat.toRows h12)));
      (* Row Howell property: 6*[2, 3] = [0, 6] mod 12 must appear as row 1 *)
      Expect.that ("matctx-modHnf-howell-property",
        allEntriesMod (hHowell, z 12) andalso
        IntMat.rows hHowell = 2 andalso IntMat.cols hHowell = 2 andalso
        IntMat.sub (hHowell, 0, 0) = z 2 andalso
        IntMat.sub (hHowell, 0, 1) = z 3 andalso
        IntMat.sub (hHowell, 1, 0) = z 0 andalso
        IntMat.sub (hHowell, 1, 1) = z 6);
      Expect.eq (fn x => x) ("matctx-imageMod-equals-modHnf",
        intMatShow h12, fn () => intMatShow im12);
      Expect.that ("matctx-imageMod-12-spans-A",
        List.all (fn row =>
          MatCtx.solveMod (im12, Vector.fromList [z 12, z 12, z 12], row, false) <> NONE)
          (vecToList (IntMat.toRows aMod)));

      (* Left kerMod invariants: K * A = 0 (mod d) *)
      Expect.that ("matctx-kerMod-annih-12", allZeroMod (prodK12, z 12));
      Expect.that ("matctx-kerMod-annih-15", allZeroMod (prodK15, z 15));
      Expect.that ("matctx-kerMod-12-spans-6-0",
        MatCtx.solveMod (k12, Vector.fromList [z 12, z 12], Vector.fromList [z 6, z 0], false) <> NONE);
      Expect.that ("matctx-kerMod-12-spans-0-4",
        MatCtx.solveMod (k12, Vector.fromList [z 12, z 12], Vector.fromList [z 0, z 4], false) <> NONE);
      Expect.that ("matctx-kerMod-12-spans-3-2",
        MatCtx.solveMod (k12, Vector.fromList [z 12, z 12], Vector.fromList [z 3, z 2], false) <> NONE);
      Expect.that ("matctx-kerMod-15-spans-0-5",
        MatCtx.solveMod (k15, Vector.fromList [z 15, z 15], Vector.fromList [z 0, z 5], false) <> NONE);
      Expect.that ("matctx-kerMod-15-spans-3-3",
        MatCtx.solveMod (k15, Vector.fromList [z 15, z 15], Vector.fromList [z 3, z 3], false) <> NONE);

      (* matReduce *)
      Expect.that ("matctx-matReduce",
        MatCtx.matReduce Int.compare [(3, z 2), (1, z 5), (3, z ~2), (2, z 4), (1, z 1)]
        = [(1, z 6), (2, z 4)])
    end

  fun testMatCtxSolveMod () =
    let
      (* Left solve: x * aMod = b (mod d), where aMod is 3x2, b has length 2, x has length 3 *)
      val aMod = intMatFromList [[2, 3], [4, 6], [6, 9]]
      val bMod = Vector.fromList [z 4, z 6]
      val bBad = Vector.fromList [z 4, z 5]
      val d12 = Vector.fromList [z 12, z 12]
      val d15 = Vector.fromList [z 15, z 15]
      val dPerCol = Vector.fromList [z 12, z 15]
    in
      (* Single modulus m = 12, allFlag = true *)
      (case MatCtx.solveMod (aMod, d12, bMod, true) of
         NONE => Expect.fail "matctx-solveMod-12-all"
       | SOME (x0, kb) =>
           let
             val x0Row = IntMat.fromRows (Vector.fromList [x0])
             val xa = IntMat.mul (x0Row, aMod)
             val y = IntMat.fromRows (Vector.fromList [Vector.tabulate (IntMat.rows kb, fn i => z (i + 1))])
             val x1Row = IntMat.add (x0Row, IntMat.mul (y, kb))
             val x1a = IntMat.mul (x1Row, aMod)
           in
             Expect.that ("matctx-solveMod-12-rhs",
               IntInf.mod (IntMat.sub (xa, 0, 0), z 12) = z 4 andalso
               IntInf.mod (IntMat.sub (xa, 0, 1), z 12) = z 6);
             Expect.that ("matctx-solveMod-12-affine",
               IntInf.mod (IntMat.sub (x1a, 0, 0), z 12) = z 4 andalso
               IntInf.mod (IntMat.sub (x1a, 0, 1), z 12) = z 6)
           end);
      (* Single modulus m = 15, allFlag = false *)
      (case MatCtx.solveMod (aMod, d15, bMod, false) of
         NONE => Expect.fail "matctx-solveMod-15-single"
       | SOME (x0, kb) =>
           let val xa = IntMat.mul (IntMat.fromRows (Vector.fromList [x0]), aMod)
           in
             Expect.that ("matctx-solveMod-15-rhs",
               IntInf.mod (IntMat.sub (xa, 0, 0), z 15) = z 4 andalso
               IntInf.mod (IntMat.sub (xa, 0, 1), z 15) = z 6);
             Expect.eq Int.toString ("matctx-solveMod-15-allFalse-empty-ker", 0,
               fn () => IntMat.rows kb)
           end);
      (* Per-column modulus vector [12, 15], allFlag = true *)
      (case MatCtx.solveMod (aMod, dPerCol, bMod, true) of
         NONE => Expect.fail "matctx-solveMod-perCol-12-15"
       | SOME (x0, kb) =>
           let
             val xa = IntMat.mul (IntMat.fromRows (Vector.fromList [x0]), aMod)
             val ka = IntMat.mul (kb, aMod)
           in
             Expect.that ("matctx-solveMod-perCol-rhs",
               IntInf.mod (IntMat.sub (xa, 0, 0), z 12) = z 4 andalso
               IntInf.mod (IntMat.sub (xa, 0, 1), z 15) = z 6);
             Expect.that ("matctx-solveMod-perCol-ker",
               List.all (fn i =>
                 IntInf.mod (IntMat.sub (ka, i, 0), z 12) = z 0 andalso
                 IntInf.mod (IntMat.sub (ka, i, 1), z 15) = z 0)
                 (List.tabulate (IntMat.rows ka, fn i => i)))
           end);
      (* Inconsistent -> NONE *)
      Expect.that ("matctx-solveMod-inconsistent-NONE",
        MatCtx.solveMod (aMod, d12, bBad, true) = NONE)
    end

  (* ---- 4. Error handling ---- *)
  fun testErrors () =
    let
      val sq = intMatFromList [[1, 2], [3, 4]]
      val r23 = intMatFromList [[1, 2, 3], [4, 5, 6]]
      val rsq = RatMat.fromIntMat sq
      val rr23 = RatMat.fromIntMat r23
      val qctx = RingCtx.ratFieldCtx
      val z2 = ZMat.identity 2
      val z3 = ZMat.identity 3
    in
      expectMathError ("err-intmat-ragged", MathError.DimensionMismatch,
        fn () => IntMat.fromRows (Vector.fromList [Vector.fromList [z 1, z 2], Vector.fromList [z 3]]));
      expectMathError ("err-intmat-add-dim", MathError.DimensionMismatch,
        fn () => IntMat.add (sq, r23));
      expectMathError ("err-intmat-mul-dim", MathError.DimensionMismatch,
        fn () => IntMat.mul (r23, sq));
      expectDomainOrDim ("err-intmat-det-rect", fn () => IntMat.det r23);
      expectMathError ("err-intmat-pfaffian-rect", MathError.Domain, fn () => IntMat.pfaffian r23);
      expectMathError ("err-intmat-pfaffian-nonskew", MathError.Domain, fn () => IntMat.pfaffian sq);
      expectMathError ("err-intmat-saturate-neg", MathError.Domain, fn () => IntMat.saturate (sq, z ~3));
      expectMathError ("err-intmat-saturate-composite", MathError.NotPrime, fn () => IntMat.saturate (sq, z 4));
      expectMathError ("err-intmat-pow-neg", MathError.Domain, fn () => IntMat.pow (sq, z ~1));
      expectMathError ("err-intmat-pascal-neg", MathError.Domain, fn () => IntMat.pascal (~1, NONE));
      expectMathError ("err-intmat-id-budget-oversized", MathError.Budget, fn () => IntMat.identity 600);

      expectMathError ("err-ratmat-ragged", MathError.DimensionMismatch,
        fn () => RatMat.fromRows (Vector.fromList [Vector.fromList [R.one], Vector.fromList [R.one, R.zero]]));
      expectMathError ("err-ratmat-add-dim", MathError.DimensionMismatch,
        fn () => RatMat.add (rsq, rr23));
      expectDomainOrDim ("err-ratmat-det-rect", fn () => RatMat.det rr23);
      expectMathError ("err-ratmat-pfaffian-nonskew", MathError.Domain, fn () => RatMat.pfaffian rsq);
      expectMathError ("err-ratmat-primaryRational-rect", MathError.DimensionMismatch,
        fn () => RatMat.primaryRationalForm rr23);
      expectMathError ("err-ratmat-jordan-rect", MathError.DimensionMismatch,
        fn () => RatMat.jordanFormOpt rr23);

      expectMathError ("err-matfn-add-dim", MathError.DimensionMismatch,
        fn () => ZMat.add (z2, z3));
      expectMathError ("err-matfn-mul-dim", MathError.DimensionMismatch,
        fn () => ZMat.mul (z2, z3));

      expectDomainOrDim ("err-matctx-q-det-rect",
        fn () => MatCtx.det qctx (RatMat.toRows rr23));
      expectMathError ("err-matctx-pfaffian-nonskew", MathError.Domain,
        fn () => MatCtx.pfaffian (#ring qctx) (RatMat.toRows rsq));
      expectMathError ("err-matctx-subMat-dim", MathError.DimensionMismatch,
        fn () => MatCtx.subMat (#ring qctx) (RatMat.toRows rsq, RatMat.toRows rr23));
      expectMathError ("err-matctx-detMod-d0", MathError.Domain,
        fn () => MatCtx.detMod (sq, z 0));
      expectMathError ("err-matctx-invMod-d0", MathError.Domain,
        fn () => MatCtx.invMod (sq, z 0));
      expectMathError ("err-matctx-modHnf-d0", MathError.Domain,
        fn () => MatCtx.modHnf (sq, z 0));
      expectMathError ("err-matctx-imageMod-d0", MathError.Domain,
        fn () => MatCtx.imageMod (sq, z 0));
      expectMathError ("err-matctx-kerMod-d0", MathError.Domain,
        fn () => MatCtx.kerMod (sq, z 0));
      expectMathError ("err-matctx-solveMod-d0", MathError.Domain,
        fn () => MatCtx.solveMod (sq, Vector.fromList [z 12, z 0], Vector.fromList [z 1, z 2], false))
    end

  (* ---- 5. Audit regression tests ---- *)
  fun testAuditRegressions () =
    let
      (* IntMat edge cases: 0x0, 0x3, 3x0, 1x1 negative, wide rank-deficient ascending SNF, tall saturate *)
      val m00 = IntMat.zero (0, 0)
      val m03 = IntMat.zero (0, 3)
      val m30 = IntMat.zero (3, 0)
      val mNeg1 = intMatFromList [[~5]]
      val {h = hNeg1, t = tNeg1} = IntMat.hnfWithTransform mNeg1
      val {u = suNeg1, v = svNeg1, d = sdNeg1} = IntMat.snfWithTransforms mNeg1
      val mWideRankDef = intMatFromList [[2, 4, 6, 8, 10], [0, 0, 0, 0, 0]]
      val snfWide = IntMat.snf mWideRankDef
      val {d = snfWideFull, ...} = IntMat.snfWithTransforms mWideRankDef
      val mTall = intMatFromList [[2, 0], [0, 6], [0, 0]]
      val satTall2 = IntMat.saturate (mTall, z 2)
      val satTall0 = IntMat.saturate (mTall, z 0)

      (* RatMat solveDixon k = 0 on 18x18 nonsingular and singular (both left solveOpt and right solveRightOpt) *)
      val n18 = 18
      val id18 = RatMat.identity n18
      val sing18 = RatMat.fromIntMat (IntMat.tabulate (n18, n18, fn (i, j) =>
        if i = j andalso i < n18 - 1 then z 1 else z 0))
      val rhs18ZeroRows = RatMat.fromIntMat (IntMat.zero (0, n18))
      val rhs18ZeroCols = RatMat.fromIntMat (IntMat.zero (n18, 0))
      val wideZeroQ = RatMat.fromIntMat (IntMat.zero (2, 10))
      val kerWideQ = RatMat.ker wideZeroQ
      val rightKerWideQ = RatMat.rightKer wideZeroQ

      (* MatCtx solveMod n = 0 with uniform modulus dl = 1, d = 1 edge cases, large matReduce *)
      val m30Z = IntMat.zero (3, 0)
      val emptyB = Vector.fromList []
      val dUnif = Vector.fromList [z 5]
      val sq2 = intMatFromList [[2, 1], [1, 3]]
      val bigPairs =
        List.tabulate (4000, fn i =>
          if i mod 2 = 0 then (i div 4, z 3) else (i div 4, z ~3))
        @ [(7, z 11), (2, z 5), (7, z ~4)]
      val reducedBig = MatCtx.matReduce Int.compare bigPairs
    in
      Expect.eq IntInf.toString ("reg-intmat-0x0-det", z 1, fn () => IntMat.det m00);
      Expect.eq Int.toString ("reg-intmat-0x3-rank", 0, fn () => IntMat.rank m03);
      Expect.eq Int.toString ("reg-intmat-3x0-rank", 0, fn () => IntMat.rank m30);
      Expect.eq Int.toString ("reg-intmat-0x3-ker-rows", 0, fn () => IntMat.rows (IntMat.kerInt m03));
      Expect.eq Int.toString ("reg-intmat-3x0-ker-rows", 3, fn () => IntMat.rows (IntMat.kerInt m30));
      Expect.eq Int.toString ("reg-intmat-0x3-rightKer-cols", 3, fn () => IntMat.cols (IntMat.rightKerInt m03));
      Expect.eq Int.toString ("reg-intmat-3x0-rightKer-cols", 0, fn () => IntMat.cols (IntMat.rightKerInt m30));
      Expect.eq IntInf.toString ("reg-intmat-1x1-neg-hnf", z 5, fn () => IntMat.sub (hNeg1, 0, 0));
      Expect.eq (fn x => x) ("reg-intmat-1x1-neg-hnf-ta=h",
        intMatShow hNeg1, fn () => intMatShow (IntMat.mul (tNeg1, mNeg1)));
      Expect.equal (fn (a, b) => a = b, infVecShow) ("reg-intmat-1x1-neg-snf",
        Vector.fromList [z 5], fn () => sdNeg1);
      Expect.eq IntInf.toString ("reg-intmat-1x1-neg-snf-uav", z 5,
        fn () => IntMat.sub (IntMat.mul (suNeg1, IntMat.mul (mNeg1, svNeg1)), 0, 0));
      Expect.equal (fn (a, b) => a = b, infVecShow) ("reg-intmat-wide-rankdef-snf",
        snfWideFull, fn () => snfWide);
      Expect.equal (fn (a, b) => a = b, infVecShow) ("reg-intmat-wide-rankdef-snf-val",
        Vector.fromList [z 2, z 0], fn () => snfWide);
      Expect.that ("reg-intmat-wide-rankdef-eds",
        IntMat.elementaryDivisors mWideRankDef = [z 2]);
      Expect.eq (fn x => x) ("reg-intmat-tall-saturate-2",
        intMatShow (intMatFromList [[1, 0], [0, 3]]),
        fn () => intMatShow satTall2);
      Expect.eq (fn x => x) ("reg-intmat-tall-saturate-0",
        intMatShow (intMatFromList [[1, 0], [0, 1]]),
        fn () => intMatShow satTall0);

      (case RatMat.solveOpt (id18, rhs18ZeroRows) of
         NONE => Expect.fail "reg-ratmat-dixon-left-k0-nonsing"
       | SOME s =>
           Expect.that ("reg-ratmat-dixon-left-k0-nonsing-dims",
             RatMat.rows s = 0 andalso RatMat.cols s = n18));
      Expect.that ("reg-ratmat-dixon-left-k0-sing-NONE",
        RatMat.solveOpt (sing18, rhs18ZeroRows) = NONE);
      (case RatMat.solveRightOpt (id18, rhs18ZeroCols) of
         NONE => Expect.fail "reg-ratmat-dixon-right-k0-nonsing"
       | SOME s =>
           Expect.that ("reg-ratmat-dixon-right-k0-nonsing-dims",
             RatMat.rows s = n18 andalso RatMat.cols s = 0));
      Expect.that ("reg-ratmat-dixon-right-k0-sing-NONE",
        RatMat.solveRightOpt (sing18, rhs18ZeroCols) = NONE);
      Expect.eq Int.toString ("reg-ratmat-ker-wide-2", 2, fn () => RatMat.rows kerWideQ);
      Expect.eq Int.toString ("reg-ratmat-rightKer-wide-10", 10, fn () => RatMat.cols rightKerWideQ);

      (case MatCtx.solveMod (m30Z, dUnif, emptyB, true) of
         NONE => Expect.fail "reg-matctx-solveMod-n0-dl1-all"
       | SOME (x0, kb) =>
           Expect.that ("reg-matctx-solveMod-n0-dl1-all-ok",
             Vector.length x0 = 3 andalso IntMat.rows kb = 3 andalso IntMat.cols kb = 3));
      (case MatCtx.solveMod (m30Z, dUnif, emptyB, false) of
         NONE => Expect.fail "reg-matctx-solveMod-n0-dl1-one"
       | SOME (x0, kb) =>
           Expect.that ("reg-matctx-solveMod-n0-dl1-one-ok",
             Vector.length x0 = 3 andalso IntMat.rows kb = 0 andalso IntMat.cols kb = 3));
      expectMathError ("reg-matctx-solveMod-n0-dl1-bad-d", MathError.Domain,
        fn () => MatCtx.solveMod (m30Z, Vector.fromList [z 0], emptyB, false));
      Expect.eq IntInf.toString ("reg-matctx-detMod-d1", z 0, fn () => MatCtx.detMod (sq2, z 1));
      Expect.that ("reg-matctx-invMod-d1", MatCtx.invMod (sq2, z 1) = SOME (IntMat.zero (2, 2)));
      Expect.eq Int.toString ("reg-matctx-modHnf-d1-rows", 0, fn () => IntMat.rows (MatCtx.modHnf (sq2, z 1)));
      Expect.eq Int.toString ("reg-matctx-kerMod-d1-rows", 0, fn () => IntMat.rows (MatCtx.kerMod (sq2, z 1)));
      Expect.that ("reg-matctx-matReduce-large",
        reducedBig = [(2, z 5), (7, z 7)])
    end

  fun factorQPoly (p : R.t PolyCtx.poly) : (R.t PolyCtx.poly * int) list =
    List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) (#2 (PolyFactor.factorRatPoly (RatPoly.fromCoeffs p)))

  val ff2Ctx = mkFpFiniteFieldCtx (z 2, z 1)
  val ff5Ctx = mkFpFiniteFieldCtx (z 5, z 2)

  val tests =
    Test.describe "math/linalg/linalg_part1"
      [Test.it "int-mat-basics" testIntMatBasics,
       Test.it "int-mat-det-adj-perm-poly" testIntMatDetAdjPermPoly,
       Test.it "int-mat-hnf-snf-ker-saturate" testIntMatHnfSnfKerQz,
       Test.it "rat-mat" testRatMat,
       Test.it "matfn" testMatFn,
       Test.it "matctx-q" (fn () =>
         testMatCtxField ("Q", RingCtx.ratFieldCtx, factorQPoly,
           Vector.fromList [Vector.fromList [R.zero, R.one], Vector.fromList [R.fromInt ~1, R.zero]])),
       Test.it "matctx-f2" (fn () =>
         testMatCtxField ("F2", #field ff2Ctx, fn p => #2 (PolyCtx.factorFiniteField ff2Ctx p),
           Vector.fromList [Vector.fromList [z 0, z 1], Vector.fromList [z 1, z 1]])),
       Test.it "matctx-f5" (fn () =>
         testMatCtxField ("F5", #field ff5Ctx, fn p => #2 (PolyCtx.factorFiniteField ff5Ctx p),
           Vector.fromList [Vector.fromList [z 0, z 1], Vector.fromList [z 3, z 0]])),
       Test.it "matctx-f9" (fn () =>
         (testMatCtxField ("F9", f9FieldCtx, fn p => #2 (PolyCtx.factorFiniteField f9FiniteFieldCtx p),
            Vector.fromList [Vector.fromList [(0, 0), (1, 0)], Vector.fromList [(1, 1), (0, 0)]]);
          testMatCtxF9Specific ())),
       Test.it "matctx-euclidean" testMatCtxEuclidean,
       Test.it "matctx-mod-basics" testMatCtxModBasics,
       Test.it "matctx-solvemod" testMatCtxSolveMod,
       Test.it "errors" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure LinalgPart1TestMain =
  Main (struct val name = "math/linalg/linalg_part1" val tests = LinalgPart1Test.tests end)
val () = LinalgPart1TestMain.main ()
