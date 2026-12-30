(* libraries: test/unit rational math/algebra math/nt math/poly math/linalg *)
(* M13 black-box acceptance tests for lib/math/linalg Part 1:
   IntMat, RatMat, MatCtx, and MatFn. *)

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

  (* Generic MatCtx and PolyCtx helpers *)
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
        fn () => intMatShow (IntMat.pow (sq, z 4)))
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
      end
    end

  fun testIntMatHnfSnfKerQz () =
    let
      val aSq = intMatFromList [[2, 4, 6], [0, 3, 9], [4, 2, 1]]
      val aRect = intMatFromList [[6, 10, 15, 2], [4, 8, 12, 6], [2, 4, 6, 8]]
      val aSkew = intMatFromList [[1, 1000, 1000000], [0, 1, 1000]]
      val {h = hSq, u = uSq} = IntMat.hnfWithTransform aSq
      val {h = hRect, u = uRect} = IntMat.hnfWithTransform aRect
      val hOnly = IntMat.hnf aSq
      val hm = IntMat.hnfMod (aSq, IntInf.* (z 3, IntInf.abs (IntMat.det aSq)))
      val hmi = IntMat.hnfModId (aSq, z 12)
      val hmiRef = IntMat.hnf (IntMat.concatBlocks (Vector.fromList [Vector.fromList [aSq, IntMat.scale (z 12, IntMat.identity 3)]]))

      val {u = su, v = sv, d = sd} = IntMat.snfWithTransforms aRect
      val prodSnf = IntMat.mul (su, IntMat.mul (aRect, sv))
      val dOnly = IntMat.snf aRect

      val k = IntMat.kerInt aRect
      val kSkew = IntMat.kerInt aSkew
      val qzMat = intMatFromList [[2, 4], [4, 10]]
      val qzDiag6 = intMatFromList [[6, 0], [0, 1]]
      val qz0 = IntMat.matrixQz (qzMat, z 0)
      val qz2 = IntMat.matrixQz (qzDiag6, z 2)
      val qz3 = IntMat.matrixQz (qzDiag6, z 3)
      val qzM1 = IntMat.matrixQz (qzMat, z ~1)
      val qzM2 = IntMat.matrixQz (qzMat, z ~2)
    in
      (* HNF *)
      Expect.eq (fn x => x) ("intmat-hnf-au=h-sq",
        intMatShow hSq, fn () => intMatShow (IntMat.mul (aSq, uSq)));
      Expect.eq IntInf.toString ("intmat-hnf-u-unimod-sq", z 1, fn () => IntInf.abs (IntMat.det uSq));
      Expect.eq (fn x => x) ("intmat-hnf-matches-withTransform",
        intMatShow hSq, fn () => intMatShow hOnly);
      Expect.eq (fn x => x) ("intmat-hnfMod-matches-hnf",
        intMatShow hSq, fn () => intMatShow hm);
      Expect.eq (fn x => x) ("intmat-hnfModId-matches-hnf",
        intMatShow hmiRef, fn () => intMatShow hmi);
      Expect.eq (fn x => x) ("intmat-hnf-au=h-rect",
        intMatShow hRect, fn () => intMatShow (IntMat.mul (aRect, uRect)));
      Expect.eq IntInf.toString ("intmat-hnf-u-unimod-rect", z 1, fn () => IntInf.abs (IntMat.det uRect));
      Expect.that ("intmat-hnf-sq-upper-tri",
        IntMat.sub (hSq, 1, 0) = z 0 andalso IntMat.sub (hSq, 2, 0) = z 0 andalso IntMat.sub (hSq, 2, 1) = z 0 andalso
        IntMat.sub (hSq, 0, 0) > z 0 andalso IntMat.sub (hSq, 1, 1) > z 0 andalso IntMat.sub (hSq, 2, 2) > z 0 andalso
        IntMat.sub (hSq, 0, 1) >= z 0 andalso IntMat.sub (hSq, 0, 1) < IntMat.sub (hSq, 0, 0) andalso
        IntMat.sub (hSq, 0, 2) >= z 0 andalso IntMat.sub (hSq, 0, 2) < IntMat.sub (hSq, 0, 0) andalso
        IntMat.sub (hSq, 1, 2) >= z 0 andalso IntMat.sub (hSq, 1, 2) < IntMat.sub (hSq, 1, 1));

      (* SNF *)
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-snf-matches", sd, fn () => dOnly);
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
      Expect.that ("intmat-snf-divisibility",
        let
          val d0 = Vector.sub (sd, 0)
          val d1 = Vector.sub (sd, 1)
          val d2 = Vector.sub (sd, 2)
        in
          d0 >= z 0 andalso d1 >= z 0 andalso d2 >= z 0 andalso
          (d1 = z 0 orelse IntInf.rem (d0, d1) = z 0) andalso
          (d2 = z 0 orelse IntInf.rem (d1, d2) = z 0)
        end);
      Expect.eq Int.toString ("intmat-snfRank", 2, fn () => IntMat.snfRank (sd, NONE));
      Expect.eq Int.toString ("intmat-snfRank-with-opt", 2, fn () => IntMat.snfRank (sd, SOME 3));

      (* kerInt: A * ker = 0, primitive Z-basis (SNF = all 1s), LLL-reduced short basis *)
      Expect.eq Int.toString ("intmat-kerInt-cols", 4 - IntMat.rank aRect, fn () => IntMat.cols k);
      Expect.eq (fn x => x) ("intmat-kerInt-zero",
        intMatShow (IntMat.zero (3, IntMat.cols k)),
        fn () => intMatShow (IntMat.mul (aRect, k)));
      Expect.equal (fn (x, y) => x = y, infVecShow) ("intmat-kerInt-primitive-snf1",
        Vector.fromList [z 1], fn () => IntMat.snf k);
      Expect.eq (fn x => x) ("intmat-kerInt-skew-zero",
        intMatShow (IntMat.zero (2, 1)),
        fn () => intMatShow (IntMat.mul (aSkew, kSkew)));
      Expect.that ("intmat-kerInt-skew-primitive-short",
        IntInf.abs (IntMat.sub (kSkew, 0, 0)) = z 0 andalso
        IntInf.abs (IntMat.sub (kSkew, 1, 0)) = z 1000 andalso
        IntInf.abs (IntMat.sub (kSkew, 2, 0)) = z 1);

      (* matrixQz *)
      Expect.eq IntInf.toString ("intmat-matrixQz-0-det", z 1, fn () => IntInf.abs (IntMat.det qz0));
      Expect.that ("intmat-matrixQz-2-odd-det", IntInf.rem (IntMat.det qz2, z 2) <> z 0);
      Expect.that ("intmat-matrixQz-3-coprime3-det", IntInf.rem (IntMat.det qz3, z 3) <> z 0);
      Expect.eq IntInf.toString ("intmat-matrixQz--1-det", z 4, fn () => IntInf.abs (IntMat.det qzM1));
      Expect.eq IntInf.toString ("intmat-matrixQz--2-det", z 1, fn () => IntInf.abs (IntMat.det qzM2))
    end

  (* ---- 2. RatMat ---- *)
  fun testRatMat () =
    let
      val h4 = RatMat.hilbert 4
      val h5 = RatMat.hilbert 5
      val (im4, den4) = RatMat.clearDenom h4
      val h4Re = RatMat.scale (R.make (z 1, den4), RatMat.fromIntMat im4)
      (* 18x18 Dixon lifting test *)
      val n18 = 18
      val l18 = IntMat.tabulate (n18, n18, fn (i, j) =>
        if i = j then z 1 else if i > j then z (((i + j) mod 3) - 1) else z 0)
      val u18 = IntMat.tabulate (n18, n18, fn (i, j) =>
        if i = j then z 2 else if i < j then z (((i * 2 + j) mod 3) - 1) else z 0)
      val a18 = RatMat.fromIntMat (IntMat.mul (l18, u18))
      val x18 = RatMat.fromRows (Vector.tabulate (n18, fn i =>
        Vector.fromList [q (i + 1, 3), q (n18 - i, 5)]))
      val b18 = RatMat.mul (a18, x18)

      val aRect = ratMatFromList [[q (1, 2), R.one, q (3, 2), R.zero],
                                  [R.one, R.fromInt 2, R.fromInt 3, R.one],
                                  [q (3, 2), R.fromInt 3, q (9, 2), R.one]]
      val bOk = ratMatFromList [[R.one], [R.fromInt 2], [R.fromInt 3]]
      val bBad = ratMatFromList [[R.one], [R.fromInt 2], [R.fromInt 4]]
      val bMat = ratMatFromList [[R.one, R.zero], [R.zero, R.zero], [R.zero, R.one]]

      val aFrob = ratMatFromList
        [[R.fromInt 2, R.one, R.zero, R.zero],
         [R.zero, R.fromInt 2, R.zero, R.zero],
         [R.zero, R.zero, R.fromInt 2, R.zero],
         [R.zero, R.zero, R.zero, R.fromInt 3]]
      val hess = RatMat.hessenberg aFrob
      val {form = fForm, basis = fBasis, invariantFactors = invF} = RatMat.frobenius aFrob
      val rm1 = ratMatFromList [[R.one, q (1, 2)], [q (1, 3), R.fromInt 2]]
      val rm2 = ratMatFromList [[q (1, 2), R.zero], [q (2, 3), R.fromInt ~1]]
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
      (case RatMat.invOpt h5 of
         NONE => Expect.fail "ratmat-invOpt-hilbert5"
       | SOME h5Inv =>
           Expect.eq (fn x => x) ("ratmat-hilbert5-inv",
             ratMatShow (RatMat.identity 5),
             fn () => ratMatShow (RatMat.mul (h5, h5Inv))));
      (case RatMat.solveOpt (a18, b18) of
         NONE => Expect.fail "ratmat-solveOpt-18x18"
       | SOME sol =>
           Expect.eq (fn x => x) ("ratmat-solveOpt-18x18-dixon", ratMatShow x18, fn () => ratMatShow sol));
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
        Expect.that ("ratmat-solveOpt-sing-NONE", RatMat.solveOpt (sing, RatMat.identity 2) = NONE)
      end;

      (* inverseImage, ker, image, imageCompl, intersect, supplement, rank *)
      (case RatMat.inverseImage (aRect, bOk) of
         NONE => Expect.fail "ratmat-inverseImage-ok"
       | SOME x =>
           Expect.eq (fn s => s) ("ratmat-inverseImage-verify",
             ratMatShow bOk, fn () => ratMatShow (RatMat.mul (aRect, x))));
      Expect.that ("ratmat-inverseImage-bad-NONE", RatMat.inverseImage (aRect, bBad) = NONE);
      let
        val rk = RatMat.rank aRect
        val k = RatMat.ker aRect
        val im = RatMat.image aRect
        val comp = RatMat.imageCompl aRect
        val inter = RatMat.intersect (aRect, bMat)
        val supp = RatMat.supplement im
      in
        Expect.eq Int.toString ("ratmat-rank", 2, fn () => rk);
        Expect.eq Int.toString ("ratmat-ker-cols", 2, fn () => RatMat.cols k);
        Expect.eq (fn x => x) ("ratmat-ker-zero",
          ratMatShow (RatMat.fromIntMat (IntMat.zero (3, 2))),
          fn () => ratMatShow (RatMat.mul (aRect, k)));
        Expect.eq Int.toString ("ratmat-image-cols", 2, fn () => RatMat.cols im);
        Expect.eq Int.toString ("ratmat-image-rank", 2, fn () => RatMat.rank im);
        Expect.that ("ratmat-image-spans-A", RatMat.inverseImage (im, aRect) <> NONE);
        Expect.eq Int.toString ("ratmat-imageCompl-len", 1, fn () => Vector.length comp);
        Expect.eq Int.toString ("ratmat-intersect-cols", 1, fn () => RatMat.cols inter);
        Expect.that ("ratmat-intersect-in-A", RatMat.inverseImage (aRect, inter) <> NONE);
        Expect.that ("ratmat-intersect-in-B", RatMat.inverseImage (bMat, inter) <> NONE);
        Expect.eq Int.toString ("ratmat-supplement-rows", 3, fn () => RatMat.rows supp);
        Expect.eq Int.toString ("ratmat-supplement-cols", 3, fn () => RatMat.cols supp);
        Expect.that ("ratmat-supplement-invertible", not (R.isZero (RatMat.det supp)))
      end;

      (* hessenberg, charPoly, minPoly, frobenius *)
      Expect.that ("ratmat-hessenberg-subdiag",
        R.isZero (RatMat.sub (hess, 2, 0)) andalso R.isZero (RatMat.sub (hess, 3, 0)) andalso
        R.isZero (RatMat.sub (hess, 3, 1)));
      Expect.that ("ratmat-hessenberg-charPoly", RatMat.charPoly hess = RatMat.charPoly aFrob);
      Expect.eq (fn x => x) ("ratmat-frobenius-AB=BF",
        ratMatShow (RatMat.mul (aFrob, fBasis)),
        fn () => ratMatShow (RatMat.mul (fBasis, fForm)));
      Expect.that ("ratmat-frobenius-basis-inv", not (R.isZero (RatMat.det fBasis)));
      Expect.eq (fn x => x) ("ratmat-cayley-hamilton",
        ratMatShow (RatMat.fromIntMat (IntMat.zero (4, 4))),
        fn () => ratMatShow (evalRatPolyAtMat (RatMat.charPoly aFrob, aFrob)));
      Expect.eq (fn x => x) ("ratmat-minPoly-annih",
        ratMatShow (RatMat.fromIntMat (IntMat.zero (4, 4))),
        fn () => ratMatShow (evalRatPolyAtMat (RatMat.minPoly aFrob, aFrob)));
      Expect.eq Int.toString ("ratmat-frobenius-invFactors-count", 2, fn () => List.length invF);
      Expect.that ("ratmat-frobenius-invFactors-div",
        let
          val p0 = List.nth (invF, 0)
          val p1 = List.nth (invF, 1)
          val (_, remP) = RatPoly.divRem (p0, p1)
        in
          RatPoly.isZero remP andalso p0 = RatMat.minPoly aFrob
        end)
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

  fun testMatCtxField (tag : string, fctx : 'a RingCtx.field_ctx) : unit =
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
      val rhs = Vector.fromList [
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
      (* 2 invariant factors [(x-1)^2, x-1] over every field *)
      val matFrob2 = Vector.fromList [
        Vector.fromList [one, one, zero],
        Vector.fromList [zero, one, zero],
        Vector.fromList [zero, zero, one]
      ]
      val bSub = Vector.fromList [
        Vector.fromList [one, zero],
        Vector.fromList [zero, zero],
        Vector.fromList [zero, one]
      ]
      val kerVec = MatCtx.ker fctx matRect
      val imVec = MatCtx.image fctx matRect
      val inter = MatCtx.intersect fctx (imVec, bSub)
      val supp = MatCtx.supplement fctx (Vector.fromList [
        Vector.fromList [one],
        Vector.fromList [one],
        Vector.fromList [zero]
      ])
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
          Expect.that (subTag ^ "-frobenius-AB=BF",
            ctxEqMat rctx (MatCtx.mul rctx (a, fBasis), MatCtx.mul rctx (fBasis, fForm)));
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
      (case MatCtx.invOpt fctx matInv of
         NONE => Expect.fail (tag ^ "-invOpt-NONE")
       | SOME inv =>
           Expect.that (tag ^ "-invOpt-ok",
             ctxEqMat rctx (MatCtx.mul rctx (matInv, inv), ctxIdMat rctx 3)));
      (case MatCtx.solveOpt fctx (matInv, rhs) of
         NONE => Expect.fail (tag ^ "-solveOpt-NONE")
       | SOME sol =>
           Expect.that (tag ^ "-solveOpt-ok",
             ctxEqMat rctx (MatCtx.mul rctx (matInv, sol), rhs)));
      (case MatCtx.inverseImage fctx (matInv, rhs) of
         NONE => Expect.fail (tag ^ "-inverseImage-NONE")
       | SOME sol =>
           Expect.that (tag ^ "-inverseImage-ok",
             ctxEqMat rctx (MatCtx.mul rctx (matInv, sol), rhs)));
      Expect.eq Int.toString (tag ^ "-ker-cols", 3 - MatCtx.rank fctx matRect,
        fn () => if Vector.length kerVec = 0 then 0 else Vector.length (Vector.sub (kerVec, 0)));
      Expect.that (tag ^ "-ker-annih",
        Vector.length kerVec = 0 orelse Vector.length (Vector.sub (kerVec, 0)) = 0 orelse
        ctxIsZeroMat rctx (MatCtx.mul rctx (matRect, kerVec)));
      Expect.eq Int.toString (tag ^ "-image-rank", MatCtx.rank fctx matRect,
        fn () => MatCtx.rank fctx imVec);
      Expect.that (tag ^ "-intersect-in-both",
        (Vector.length inter = 0 orelse Vector.length (Vector.sub (inter, 0)) = 0) orelse
        (Option.isSome (MatCtx.inverseImage fctx (imVec, inter)) andalso
         Option.isSome (MatCtx.inverseImage fctx (bSub, inter))));
      Expect.that (tag ^ "-supplement-inv", not (#isZero rctx (MatCtx.det fctx supp)));
      checkFrob (tag ^ "-frob1", matFrob1, NONE);
      checkFrob (tag ^ "-frob2", matFrob2, SOME 2)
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
      val rhs = Vector.fromList [Vector.fromList [(1, 0)], Vector.fromList [(0, 1)]]
      val rhsBad = Vector.fromList [Vector.fromList [(1, 0)], Vector.fromList [(0, 0)]]
    in
      Expect.that ("F9-det-sing-0", #isZero rctx (MatCtx.det f9FieldCtx sing));
      Expect.that ("F9-invOpt-sing-NONE", MatCtx.invOpt f9FieldCtx sing = NONE);
      Expect.that ("F9-solveOpt-sing-NONE", MatCtx.solveOpt f9FieldCtx (sing, rhs) = NONE);
      Expect.that ("F9-inverseImage-bad-NONE", MatCtx.inverseImage f9FieldCtx (sing, rhsBad) = NONE);
      (case MatCtx.invOpt f9FieldCtx a of
         NONE => Expect.fail "F9-invOpt-nonsing"
       | SOME invA =>
           Expect.that ("F9-invOpt-verify",
             ctxEqMat rctx (MatCtx.mul rctx (a, invA), ctxIdMat rctx 2)))
    end

  fun testMatCtxModBasics () =
    let
      val am = intMatFromList [[1, 2, 3], [4, 5, 6], [7, 8, 10]]
      val aInvMod = intMatFromList [[2, 1], [5, 3]]
      val aInvMod15 = intMatFromList [[2, 1], [1, 2]] (* det = 3, gcd(3, 15) = 3 *)
      val aUnit15Ok = intMatFromList [[2, 1], [1, 4]] (* det = 7, gcd(7, 15) = 1 *)
      val aNonInv12 = intMatFromList [[2, 1], [4, 5]] (* det = 6, gcd(6, 12) = 6 *)
      val aMod = intMatFromList [[2, 4, 6], [3, 6, 9]]
      val aHowell = intMatFromList [[2, 0], [3, 0]] (* 8 * [2, 3] = [4, 0] mod 12 *)
      val h12 = MatCtx.modHnf (aMod, z 12)
      val h15 = MatCtx.modHnf (aMod, z 15)
      val hHowell = MatCtx.modHnf (aHowell, z 12)
      val im12 = MatCtx.imageMod (aMod, z 12)
      val k12 = MatCtx.kerMod (aMod, z 12)
      val k15 = MatCtx.kerMod (aMod, z 15)
      val prodK12 = IntMat.mul (aMod, k12)
      val prodK15 = IntMat.mul (aMod, k15)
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

      (* Howell normal form (modHnf) and imageMod invariants *)
      Expect.that ("matctx-modHnf-12-range", allEntriesMod (h12, z 12));
      Expect.that ("matctx-modHnf-15-range", allEntriesMod (h15, z 15));
      Expect.that ("matctx-modHnf-12-upper-tri", IntMat.sub (h12, 1, 0) = z 0);
      Expect.that ("matctx-modHnf-12-spans-A",
        List.all (fn col =>
          MatCtx.solveMod (h12, Vector.fromList [z 12, z 12], col, false) <> NONE)
          (vecToList (IntMat.toCols aMod)));
      Expect.that ("matctx-A-spans-modHnf-12",
        List.all (fn col =>
          MatCtx.solveMod (aMod, Vector.fromList [z 12, z 12], col, false) <> NONE)
          (vecToList (IntMat.toCols h12)));
      (* Upper-triangular Howell property: 8*[2, 3] = [4, 0] mod 12 must appear in pivot of row 0 *)
      Expect.that ("matctx-modHnf-howell-property",
        allEntriesMod (hHowell, z 12) andalso
        IntMat.cols hHowell = 2 andalso
        IntMat.sub (hHowell, 1, 0) = z 0 andalso
        IntMat.sub (hHowell, 0, 0) = z 4 andalso
        IntMat.sub (hHowell, 1, 1) = z 3 andalso
        IntMat.sub (hHowell, 0, 1) = z 2);
      Expect.that ("matctx-imageMod-cols-le", IntMat.cols im12 <= IntMat.cols aMod);
      Expect.that ("matctx-imageMod-12-spans-A",
        List.all (fn col =>
          MatCtx.solveMod (im12, Vector.fromList [z 12, z 12], col, false) <> NONE)
          (vecToList (IntMat.toCols aMod)));

      (* kerMod invariants *)
      Expect.that ("matctx-kerMod-annih-12", allZeroMod (prodK12, z 12));
      Expect.that ("matctx-kerMod-annih-15", allZeroMod (prodK15, z 15));
      Expect.that ("matctx-kerMod-12-spans-0-0-4",
        MatCtx.solveMod (k12, Vector.fromList [z 12, z 12, z 12], Vector.fromList [z 0, z 0, z 4], false) <> NONE);
      Expect.that ("matctx-kerMod-12-spans-6-3-0",
        MatCtx.solveMod (k12, Vector.fromList [z 12, z 12, z 12], Vector.fromList [z 6, z 3, z 0], false) <> NONE);
      Expect.that ("matctx-kerMod-15-spans-0-0-5",
        MatCtx.solveMod (k15, Vector.fromList [z 15, z 15, z 15], Vector.fromList [z 0, z 0, z 5], false) <> NONE);

      (* matReduce *)
      Expect.that ("matctx-matReduce",
        MatCtx.matReduce Int.compare [(3, z 2), (1, z 5), (3, z ~2), (2, z 4), (1, z 1)]
        = [(1, z 6), (2, z 4)])
    end

  fun testMatCtxSolveMod () =
    let
      val aMod = intMatFromList [[2, 4, 6], [3, 6, 9]]
      val bMod = Vector.fromList [z 4, z 6]
      val bBad = Vector.fromList [z 4, z 5]
      val d12 = Vector.fromList [z 12, z 12]
      val d15 = Vector.fromList [z 15, z 15]
      val dPerRow = Vector.fromList [z 12, z 15]
    in
      (* Single modulus m = 12, allFlag = true *)
      (case MatCtx.solveMod (aMod, d12, bMod, true) of
         NONE => Expect.fail "matctx-solveMod-12-all"
       | SOME (x0, kb) =>
           let
             val ax = IntMat.mul (aMod, IntMat.fromCols (Vector.fromList [x0]))
             val y = Vector.fromList (List.tabulate (IntMat.cols kb, fn i => z (i + 1)))
             val x1 = IntMat.add (IntMat.fromCols (Vector.fromList [x0]),
                                  IntMat.mul (kb, IntMat.fromCols (Vector.fromList [y])))
             val ax1 = IntMat.mul (aMod, x1)
           in
             Expect.that ("matctx-solveMod-12-rhs",
               IntInf.mod (IntMat.sub (ax, 0, 0), z 12) = z 4 andalso
               IntInf.mod (IntMat.sub (ax, 1, 0), z 12) = z 6);
             Expect.that ("matctx-solveMod-12-affine",
               IntInf.mod (IntMat.sub (ax1, 0, 0), z 12) = z 4 andalso
               IntInf.mod (IntMat.sub (ax1, 1, 0), z 12) = z 6)
           end);
      (* Single modulus m = 15, allFlag = false *)
      (case MatCtx.solveMod (aMod, d15, bMod, false) of
         NONE => Expect.fail "matctx-solveMod-15-single"
       | SOME (x0, kb) =>
           let val ax = IntMat.mul (aMod, IntMat.fromCols (Vector.fromList [x0]))
           in
             Expect.that ("matctx-solveMod-15-rhs",
               IntInf.mod (IntMat.sub (ax, 0, 0), z 15) = z 4 andalso
               IntInf.mod (IntMat.sub (ax, 1, 0), z 15) = z 6);
             Expect.eq Int.toString ("matctx-solveMod-15-allFalse-empty-ker", 0,
               fn () => IntMat.cols kb)
           end);
      (* Per-row modulus vector [12, 15], allFlag = true *)
      (case MatCtx.solveMod (aMod, dPerRow, bMod, true) of
         NONE => Expect.fail "matctx-solveMod-perRow-12-15"
       | SOME (x0, kb) =>
           let
             val ax = IntMat.mul (aMod, IntMat.fromCols (Vector.fromList [x0]))
             val ak = IntMat.mul (aMod, kb)
           in
             Expect.that ("matctx-solveMod-perRow-rhs",
               IntInf.mod (IntMat.sub (ax, 0, 0), z 12) = z 4 andalso
               IntInf.mod (IntMat.sub (ax, 1, 0), z 15) = z 6);
             Expect.that ("matctx-solveMod-perRow-ker",
               List.all (fn j =>
                 IntInf.mod (IntMat.sub (ak, 0, j), z 12) = z 0 andalso
                 IntInf.mod (IntMat.sub (ak, 1, j), z 15) = z 0)
                 (List.tabulate (IntMat.cols ak, fn j => j)))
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
      expectMathError ("err-intmat-pow-neg", MathError.Domain, fn () => IntMat.pow (sq, z ~1));
      expectMathError ("err-intmat-pascal-neg", MathError.Domain, fn () => IntMat.pascal (~1, NONE));
      expectMathError ("err-intmat-id-budget-oversized", MathError.Budget, fn () => IntMat.identity 600);

      expectMathError ("err-ratmat-ragged", MathError.DimensionMismatch,
        fn () => RatMat.fromRows (Vector.fromList [Vector.fromList [R.one], Vector.fromList [R.one, R.zero]]));
      expectMathError ("err-ratmat-add-dim", MathError.DimensionMismatch,
        fn () => RatMat.add (rsq, rr23));
      expectDomainOrDim ("err-ratmat-det-rect", fn () => RatMat.det rr23);

      expectMathError ("err-matfn-add-dim", MathError.DimensionMismatch,
        fn () => ZMat.add (z2, z3));
      expectMathError ("err-matfn-mul-dim", MathError.DimensionMismatch,
        fn () => ZMat.mul (z2, z3));

      expectDomainOrDim ("err-matctx-q-det-rect",
        fn () => MatCtx.det qctx (RatMat.toRows rr23));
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
      (* IntMat edge cases: 0x0, 0x3, 3x0, 1x1 negative, wide rank-deficient SNF, tall matrixQz *)
      val m00 = IntMat.zero (0, 0)
      val m03 = IntMat.zero (0, 3)
      val m30 = IntMat.zero (3, 0)
      val mNeg1 = intMatFromList [[~5]]
      val {h = hNeg1, u = uNeg1} = IntMat.hnfWithTransform mNeg1
      val {u = suNeg1, v = svNeg1, d = sdNeg1} = IntMat.snfWithTransforms mNeg1
      val mWideRankDef = intMatFromList [[2, 4, 6, 8, 10], [0, 0, 0, 0, 0]]
      val snfWide = IntMat.snf mWideRankDef
      val {d = snfWideFull, ...} = IntMat.snfWithTransforms mWideRankDef
      val mTall = intMatFromList [[2, 0], [0, 6], [0, 0]]
      val qzTall2 = IntMat.matrixQz (mTall, z 2)
      val qzTall0 = IntMat.matrixQz (mTall, z 0)

      (* RatMat solveDixon k = 0 on 18x18 nonsingular and singular *)
      val n18 = 18
      val id18 = RatMat.identity n18
      val sing18 = RatMat.fromIntMat (IntMat.tabulate (n18, n18, fn (i, j) =>
        if i = j andalso i < n18 - 1 then z 1 else z 0))
      val rhs18Zero = RatMat.fromIntMat (IntMat.zero (n18, 0))
      val wideZeroQ = RatMat.fromIntMat (IntMat.zero (2, 10))
      val kerWideQ = RatMat.ker wideZeroQ

      (* MatCtx solveMod m = 0 with uniform modulus dl = 1, d = 1 edge cases, large matReduce *)
      val m03Z = IntMat.zero (0, 3)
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
      Expect.eq Int.toString ("reg-intmat-0x3-ker-cols", 3, fn () => IntMat.cols (IntMat.kerInt m03));
      Expect.eq Int.toString ("reg-intmat-3x0-ker-cols", 0, fn () => IntMat.cols (IntMat.kerInt m30));
      Expect.eq IntInf.toString ("reg-intmat-1x1-neg-hnf", z 5, fn () => IntMat.sub (hNeg1, 0, 0));
      Expect.eq (fn x => x) ("reg-intmat-1x1-neg-hnf-au=h",
        intMatShow hNeg1, fn () => intMatShow (IntMat.mul (mNeg1, uNeg1)));
      Expect.equal (fn (a, b) => a = b, infVecShow) ("reg-intmat-1x1-neg-snf",
        Vector.fromList [z 5], fn () => sdNeg1);
      Expect.eq IntInf.toString ("reg-intmat-1x1-neg-snf-uav", z 5,
        fn () => IntMat.sub (IntMat.mul (suNeg1, IntMat.mul (mNeg1, svNeg1)), 0, 0));
      Expect.equal (fn (a, b) => a = b, infVecShow) ("reg-intmat-wide-rankdef-snf",
        snfWideFull, fn () => snfWide);
      Expect.equal (fn (a, b) => a = b, infVecShow) ("reg-intmat-wide-rankdef-snf-val",
        Vector.fromList [z 0, z 2], fn () => snfWide);
      Expect.eq (fn x => x) ("reg-intmat-tall-matrixQz-2",
        intMatShow (intMatFromList [[1, 0], [0, 3], [0, 0]]),
        fn () => intMatShow qzTall2);
      Expect.eq (fn x => x) ("reg-intmat-tall-matrixQz-0",
        intMatShow (intMatFromList [[1, 0], [0, 1], [0, 0]]),
        fn () => intMatShow qzTall0);

      (case RatMat.solveOpt (id18, rhs18Zero) of
         NONE => Expect.fail "reg-ratmat-dixon-k0-nonsing"
       | SOME s =>
           Expect.that ("reg-ratmat-dixon-k0-nonsing-dims",
             RatMat.rows s = n18 andalso RatMat.cols s = 0));
      Expect.that ("reg-ratmat-dixon-k0-sing-NONE",
        RatMat.solveOpt (sing18, rhs18Zero) = NONE);
      Expect.eq Int.toString ("reg-ratmat-ker-wide-10", 10, fn () => RatMat.cols kerWideQ);

      (case MatCtx.solveMod (m03Z, dUnif, emptyB, true) of
         NONE => Expect.fail "reg-matctx-solveMod-m0-dl1-all"
       | SOME (x0, kb) =>
           Expect.that ("reg-matctx-solveMod-m0-dl1-all-ok",
             Vector.length x0 = 3 andalso IntMat.rows kb = 3 andalso IntMat.cols kb = 3));
      (case MatCtx.solveMod (m03Z, dUnif, emptyB, false) of
         NONE => Expect.fail "reg-matctx-solveMod-m0-dl1-one"
       | SOME (x0, kb) =>
           Expect.that ("reg-matctx-solveMod-m0-dl1-one-ok",
             Vector.length x0 = 3 andalso IntMat.rows kb = 3 andalso IntMat.cols kb = 0));
      expectMathError ("reg-matctx-solveMod-m0-dl1-bad-d", MathError.Domain,
        fn () => MatCtx.solveMod (m03Z, Vector.fromList [z 0], emptyB, false));
      Expect.eq IntInf.toString ("reg-matctx-detMod-d1", z 0, fn () => MatCtx.detMod (sq2, z 1));
      Expect.that ("reg-matctx-invMod-d1", MatCtx.invMod (sq2, z 1) = SOME (IntMat.zero (2, 2)));
      Expect.eq Int.toString ("reg-matctx-modHnf-d1-cols", 0, fn () => IntMat.cols (MatCtx.modHnf (sq2, z 1)));
      Expect.eq Int.toString ("reg-matctx-kerMod-d1-cols", 0, fn () => IntMat.cols (MatCtx.kerMod (sq2, z 1)));
      Expect.that ("reg-matctx-matReduce-large",
        reducedBig = [(2, z 5), (7, z 7)])
    end

  val tests =
    Test.describe "math/linalg/linalg_part1"
      [Test.it "int-mat-basics" testIntMatBasics,
       Test.it "int-mat-det-adj-perm-poly" testIntMatDetAdjPermPoly,
       Test.it "int-mat-hnf-snf-ker-qz" testIntMatHnfSnfKerQz,
       Test.it "rat-mat" testRatMat,
       Test.it "matfn" testMatFn,
       Test.it "matctx-q" (fn () => testMatCtxField ("Q", RingCtx.ratFieldCtx)),
       Test.it "matctx-f2" (fn () => testMatCtxField ("F2", mkFpFieldCtx (z 2))),
       Test.it "matctx-f5" (fn () => testMatCtxField ("F5", mkFpFieldCtx (z 5))),
       Test.it "matctx-f9" (fn () => (testMatCtxField ("F9", f9FieldCtx); testMatCtxF9Specific ())),
       Test.it "matctx-mod-basics" testMatCtxModBasics,
       Test.it "matctx-solvemod" testMatCtxSolveMod,
       Test.it "errors" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure LinalgPart1TestMain =
  Main (struct val name = "math/linalg/linalg_part1" val tests = LinalgPart1Test.tests end)
val () = LinalgPart1TestMain.main ()
