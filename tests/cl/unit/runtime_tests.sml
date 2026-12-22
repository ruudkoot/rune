(* libraries: test/unit collections binary unicode digest rational math/float random bdd *)
(* Unit tests for Milestone M7: ClVal, ClNum, ClEqual, ClSpecial, ClControl,
   ClArray, ClHashtab, ClSubtype, ClClosRt, ClPathname, ClStream, ClPrims,
   and ClSupport (docs/plans/language/lisp.md). *)
structure ClRuntimeTest =
struct
  structure V = ClVal
  structure N = ClNum
  structure E = ClEqual
  structure Sp = ClSpecial
  structure C = ClControl
  structure A = ClArray
  structure H = ClHashtab
  structure Sub = ClSubtype
  structure Clos = ClClosRt
  structure P = ClPathname
  structure Strm = ClStream
  structure Pr = ClPrims
  structure Sup = ClSupport

  val check = Expect.that

  fun assertNumOk (label : string, r : 'a N.num_res) : 'a =
    case r of
      N.NumOk x => x
    | N.NumErr (_, msg) => raise Fail (label ^ ": unexpected NumErr: " ^ msg)

  fun numErrEq (a : N.num_err, b : N.num_err) : bool =
    case (a, b) of
      (N.ErrType, N.ErrType) => true
    | (N.ErrTypeOf _, N.ErrType) => true
    | (N.ErrType, N.ErrTypeOf _) => true
    | (N.ErrTypeOf (_, t1), N.ErrTypeOf (_, t2)) => t1 = t2
    | (N.ErrDivZero, N.ErrDivZero) => true
    | (N.ErrDomain, N.ErrDomain) => true
    | (N.ErrOverflow, N.ErrOverflow) => true
    | (N.ErrProgram, N.ErrProgram) => true
    | _ => false

  fun assertNumErr (label : string, expectedErr : N.num_err, r : 'a N.num_res) : unit =
    case r of
      N.NumErr (e, _) => check (label ^ " expected NumErr", numErrEq (e, expectedErr))
    | N.NumOk _ => Expect.fail (label ^ ": expected NumErr, got NumOk")

  fun nearReal (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun testVal () : unit =
    let
      val () = Sup.rt_init ()
      val bigPos = IntInf.+ (V.fixMax, IntInf.fromInt 1)
      val bigNeg = IntInf.- (V.fixMin, IntInf.fromInt 1)
      val vMax = V.intInfToVal V.fixMax
      val vMin = V.intInfToVal V.fixMin
      val vBigP = V.intInfToVal bigPos
      val vBigN = V.intInfToVal bigNeg
      val () = check ("fixnumWidth = 63", V.fixnumWidth = 63)
      val () = check ("fitsFixnum fixMax", V.fitsFixnum V.fixMax)
      val () = check ("fitsFixnum fixMin", V.fitsFixnum V.fixMin)
      val () = check ("not fitsFixnum fixMax+1", not (V.fitsFixnum bigPos))
      val () = check ("not fitsFixnum fixMin-1", not (V.fitsFixnum bigNeg))
      val () = case vMax of V.Fixnum _ => () | _ => Expect.fail "fixMax should stay Fixnum"
      val () = case vMin of V.Fixnum _ => () | _ => Expect.fail "fixMin should stay Fixnum"
      val () = case vBigP of V.Bignum z => check ("bigPos match", IntInf.compare (z, bigPos) = EQUAL) | _ => Expect.fail "fixMax+1 must promote to Bignum"
      val () = case vBigN of V.Bignum z => check ("bigNeg match", IntInf.compare (z, bigNeg) = EQUAL) | _ => Expect.fail "fixMin-1 must promote to Bignum"

      val qInt = Rational.make (IntInf.fromInt 8, IntInf.fromInt 2)
      val qFrac = Rational.make (IntInf.fromInt 3, IntInf.fromInt 4)
      val () = case V.ratToVal qInt of V.Fixnum 4 => () | _ => Expect.fail "integral ratio collapses to Fixnum"
      val () = case V.ratToVal qFrac of V.Rat _ => () | _ => Expect.fail "non-integral ratio stays Rat"

      (* Single-float binary32 precision loss test: 1.0 + 1e-10 rounds back to 1.0 in binary32 *)
      val s1 = V.realToSingle (1.0 + 1.0e~10)
      val () = check ("binary32 rounds 1 + 1e-10 to 1.0", Real.== (s1, 1.0))

      (* Complex collapse per CLHS §12.1.5.5 *)
      val () =
        case V.makeComplex (V.Fix 5, V.Fix 0) of
          V.Fixnum 5 => ()
        | _ => Expect.fail "complex(5, 0) must collapse to Fixnum 5"
      val () =
        case V.makeComplex (V.DoubleFloat 5.0, V.DoubleFloat 0.0) of
          V.Complex _ => ()
        | _ => Expect.fail "complex(5.0d0, 0.0d0) must remain Complex"

      (* Canonical NIL / T resolution *)
      val () = check ("NIL resolves to nilSym",
        case V.resolveSym V.Nil of SOME s => ClSym.isNil s | NONE => false)
      val () = check ("T resolves to tSym",
        case V.resolveSym V.tVal of SOME s => ClSym.isT s | NONE => false)
      val () = check ("not isTruthy Nil", not (V.isTruthy V.Nil))
      val () = check ("isTruthy tVal", V.isTruthy V.tVal)

      (* listToSml handles proper, dotted, cyclic *)
      val lst = V.smlToList [V.Fixnum 1, V.Fixnum 2, V.Fixnum 3]
      val () = check ("proper list len 3",
        case V.listToSml lst of SOME [V.Fixnum 1, V.Fixnum 2, V.Fixnum 3] => true | _ => false)
      val dotted = V.cons (V.Fixnum 1, V.Fixnum 2)
      val () = check ("dotted list returns NONE", not (isSome (V.listToSml dotted)))
      val cycTail = ref V.Nil
      val cyc = V.Cons (ref (V.Fixnum 9), cycTail)
      val () = cycTail := cyc
      val () = check ("cyclic list returns NONE", not (isSome (V.listToSml cyc)))

      (* Lazy objId survives GC cleanly *)
      val p1 = V.cons (V.Fixnum 10, V.Fixnum 20)
      val p2 = V.cons (V.Fixnum 10, V.Fixnum 20)
      val id1a = V.objId p1
      val id2a = V.objId p2
      val () = Runtime.collect ()
      val id1b = V.objId p1
      val id2b = V.objId p2
      val () = check ("objId survives GC p1", id1a = id1b)
      val () = check ("objId survives GC p2", id2a = id2b)
      val () = check ("objId monotonic", id1a < id2a)
    in
      ()
    end

  fun testNum () : unit =
    let
      val fMax = V.Fixnum (IntInf.toInt V.fixMax)
      val big = assertNumOk ("fixMax + 1", N.add [fMax, V.Fixnum 1])
      val () = check ("fixMax + 1 is Bignum", N.isBignum big)
      val back = assertNumOk ("bignum - 1", N.sub [big, V.Fixnum 1])
      val () = check ("bignum - 1 demotes to Fixnum", N.isFixnum back)

      (* Exact ratio arithmetic and simplification *)
      val r1 = assertNumOk ("1/3", N.divNums [V.Fixnum 1, V.Fixnum 3])
      val r2 = assertNumOk ("2/3", N.divNums [V.Fixnum 2, V.Fixnum 3])
      val sumR = assertNumOk ("1/3 + 2/3", N.add [r1, r2])
      val () = check ("1/3 + 2/3 = 1 Fixnum", E.eql (sumR, V.Fixnum 1))
      val () = assertNumErr ("div by zero", N.ErrDivZero, N.divNums [V.Fixnum 1, V.Fixnum 0])

      (* Float contagion *)
      val sf = assertNumOk ("1 + 0.5f0", N.add [V.Fixnum 1, V.SFloat 0.5])
      val () = check ("Fix + SFloat -> SFloat", N.isSingleFloat sf)
      val df = assertNumOk ("0.5f0 + 0.25d0", N.add [sf, V.DFloat 0.25])
      val () = check ("SFloat + DFloat -> DFloat", N.isDoubleFloat df)

      (* Rounding: floor, ceiling, truncate, round (ties to even), f* *)
      val (qf, rf) = assertNumOk ("floor -7 3", N.floor (V.Fixnum ~7, V.Fixnum 3))
      val () = check ("floor(-7,3) = (-3, 2)", E.eql (qf, V.Fixnum ~3) andalso E.eql (rf, V.Fixnum 2))
      val (qc, rc) = assertNumOk ("ceiling 7 3", N.ceiling (V.Fixnum 7, V.Fixnum 3))
      val () = check ("ceiling(7,3) = (3, -2)", E.eql (qc, V.Fixnum 3) andalso E.eql (rc, V.Fixnum ~2))
      val (qt, rt) = assertNumOk ("truncate -7 3", N.truncate (V.Fixnum ~7, V.Fixnum 3))
      val () = check ("truncate(-7,3) = (-2, -1)", E.eql (qt, V.Fixnum ~2) andalso E.eql (rt, V.Fixnum ~1))
      val (qr1, _) = assertNumOk ("round 5 2", N.round (V.Fixnum 5, V.Fixnum 2))
      val (qr2, _) = assertNumOk ("round 7 2", N.round (V.Fixnum 7, V.Fixnum 2))
      val () = check ("round(5/2) = 2 (ties to even)", E.eql (qr1, V.Fixnum 2))
      val () = check ("round(7/2) = 4 (ties to even)", E.eql (qr2, V.Fixnum 4))
      val (qff, _) = assertNumOk ("ffloor -7 3", N.ffloor (V.Fixnum ~7, V.Fixnum 3))
      val (qfc, _) = assertNumOk ("fceiling 7 3", N.fceiling (V.Fixnum 7, V.Fixnum 3))
      val (qft, _) = assertNumOk ("ftruncate -7 3", N.ftruncate (V.Fixnum ~7, V.Fixnum 3))
      val (qfr, _) = assertNumOk ("fround 5 2", N.fround (V.Fixnum 5, V.Fixnum 2))
      val () = check ("f* return floats",
        N.isFloat qff andalso N.isFloat qfc andalso N.isFloat qft andalso N.isFloat qfr)

      (* gcd, lcm, isqrt, numerator, denominator *)
      val g = assertNumOk ("gcd", N.gcd [V.Fixnum ~12, V.Fixnum 18, V.Fixnum 24])
      val l = assertNumOk ("lcm", N.lcm [V.Fixnum 4, V.Fixnum 6, V.Fixnum 10])
      val sq = assertNumOk ("isqrt 99", N.isqrt (V.Fixnum 99))
      val () = check ("gcd = 6", E.eql (g, V.Fixnum 6))
      val () = check ("lcm = 60", E.eql (l, V.Fixnum 60))
      val () = check ("isqrt 99 = 9", E.eql (sq, V.Fixnum 9))
      val numQ = assertNumOk ("numerator", N.numerator r2)
      val denQ = assertNumOk ("denominator", N.denominator r2)
      val () = check ("num(2/3)=2, den(2/3)=3", E.eql (numQ, V.Fixnum 2) andalso E.eql (denQ, V.Fixnum 3))

      (* Complex & CLHS §12.1.5.3 branch cuts *)
      val sqrtM1 = assertNumOk ("sqrt -1", N.sqrt (V.Fixnum ~1))
      val () = check ("sqrt(-1) = #C(0 1)",
        case sqrtM1 of
          V.Complex (re, im) =>
            (case (V.realToVal re, V.realToVal im) of
               (V.SFloat xr, V.SFloat xi) => nearReal (xr, 0.0, 1.0e~6) andalso nearReal (xi, 1.0, 1.0e~6)
             | _ => false)
        | _ => false)
      val ac2 = assertNumOk ("acos 2.0d0", N.acos (V.DFloat 2.0))
      val () = check ("acos(2.0d0) is Complex with imag > 0",
        case ac2 of
          V.Complex (_, im) =>
            (case V.realToVal im of V.DFloat xi => xi > 0.0 | _ => false)
        | _ => false)
      val as2 = assertNumOk ("asin 2.0d0", N.asin (V.DFloat 2.0))
      val () = check ("asin(2.0d0) is Complex with imag < 0",
        case as2 of
          V.Complex (_, im) =>
            (case V.realToVal im of V.DFloat xi => xi < 0.0 | _ => false)
        | _ => false)
      val ash1 = assertNumOk ("asinh 1.0d0", N.asinh (V.DFloat 1.0))
      val ach2 = assertNumOk ("acosh 2.0d0", N.acosh (V.DFloat 2.0))
      val athHalf = assertNumOk ("atanh 0.5d0", N.atanh (V.DFloat 0.5))
      val ath2 = assertNumOk ("atanh 2.0d0", N.atanh (V.DFloat 2.0))
      val () = check ("asinh(1) ~ 0.88137", case ash1 of V.DFloat x => nearReal (x, 0.881373587, 1.0e~6) | _ => false)
      val () = check ("acosh(2) ~ 1.31696", case ach2 of V.DFloat x => nearReal (x, 1.316957896, 1.0e~6) | _ => false)
      val () = check ("atanh(0.5) ~ 0.549306", case athHalf of V.DFloat x => nearReal (x, 0.549306144, 1.0e~6) | _ => false)
      val () = check ("atanh(2.0d0) is Complex", N.isComplex ath2)

      (* CLHS §12.2 expt with zero power preserves base float/complex contagion *)
      val ex00 = assertNumOk ("expt 0 0", N.expt (V.Fixnum 0, V.Fixnum 0))
      val exD0 = assertNumOk ("expt 0.0d0 0", N.expt (V.DFloat 0.0, V.Fixnum 0))
      val exS0 = assertNumOk ("expt 0.0f0 0", N.expt (V.SFloat 0.0, V.Fixnum 0))
      val exCD0 = assertNumOk ("expt #C(0.0d0 0.0d0) 0",
        N.expt (V.Complex (V.DoubleFloat 0.0, V.DoubleFloat 0.0), V.Fixnum 0))
      val exCS0 = assertNumOk ("expt #C(0.0f0 0.0f0) 0",
        N.expt (V.Complex (V.SingleFloat 0.0, V.SingleFloat 0.0), V.Fixnum 0))
      val () = check ("expt 0 0 = 1 (Fixnum)", E.eql (ex00, V.Fixnum 1))
      val () = check ("expt 0.0d0 0 = 1.0d0 (DFloat)", E.eql (exD0, V.DFloat 1.0))
      val () = check ("expt 0.0f0 0 = 1.0f0 (SFloat)", E.eql (exS0, V.SFloat 1.0))
      val () = check ("expt #C(0.0d0 0.0d0) 0 = #C(1.0d0 0.0d0)",
        E.eql (exCD0, V.Complex (V.DoubleFloat 1.0, V.DoubleFloat 0.0)))
      val () = check ("expt #C(0.0f0 0.0f0) 0 = #C(1.0f0 0.0f0)",
        E.eql (exCS0, V.Complex (V.SingleFloat 1.0, V.SingleFloat 0.0)))

      (* Bitwise: all 16 BOOLE ops + ash + ldb/dpb *)
      val () =
        List.app (fn (code, expected) =>
          let val got = assertNumOk ("boole " ^ Int.toString code, N.boole (code, V.Fixnum 10, V.Fixnum 12)) in
            check ("boole " ^ Int.toString code, E.eql (got, V.Fixnum expected))
          end)
          [(0, 0), (1, ~1), (2, 10), (3, 12), (4, ~11), (5, ~13),
           (6, 8), (7, 14), (8, 6), (9, ~7), (10, ~9), (11, ~15),
           (12, 4), (13, 2), (14, ~3), (15, ~5)]
      val shBig = assertNumOk ("ash 1 70", N.ash (V.Fixnum 1, V.Fixnum 70))
      val () = check ("ash 1 70 is Bignum", N.isBignum shBig)
      val shBack = assertNumOk ("ash back -70", N.ash (shBig, V.Fixnum ~70))
      val () = check ("ash back = 1", E.eql (shBack, V.Fixnum 1))
      val ldbV = assertNumOk ("ldb (4,4) 0xAB", N.ldb (4, 4, V.Fixnum 0xAB))
      val () = check ("ldb = 0xA", E.eql (ldbV, V.Fixnum 10))
      val dpbV = assertNumOk ("dpb 5 (4,4) 0xAB", N.dpb (V.Fixnum 5, 4, 4, V.Fixnum 0xAB))
      val () = check ("dpb = 0x5B", E.eql (dpbV, V.Fixnum 0x5B))

      (* Float inspection & deterministic random *)
      val (m, e, sg) = assertNumOk ("decode-float 4.0d0", N.decodeFloat (V.DFloat 4.0))
      val sc = assertNumOk ("scale-float", N.scaleFloat (m, e))
      val () = check ("scale-float reconstructs sign*4.0",
        E.eql (assertNumOk ("mul", N.mul [sg, sc]), V.DFloat 4.0))
      val rs1 = assertNumOk ("make-random-state", N.makeRandomState (SOME V.tVal))
      val rs2 = assertNumOk ("copy random-state", N.makeRandomState (SOME rs1))
      val rA = assertNumOk ("random rs1", N.random (V.Fixnum 100000, SOME rs1))
      val rB = assertNumOk ("random rs2", N.random (V.Fixnum 100000, SOME rs2))
      val () = check ("copied random-states yield identical draws", E.eql (rA, rB))
    in
      ()
    end

  fun testEqual () : unit =
    let
      val c1 = V.cons (V.makeString "Abc", V.Fixnum 1)
      val c2 = V.cons (V.makeString "Abc", V.Fixnum 1)
      val c3 = V.cons (V.makeString "aBC", V.DFloat 1.0)
      val () = check ("not eq distinct cons", not (E.eq (c1, c2)))
      val () = check ("not eql distinct cons", not (E.eql (c1, c2)))
      val () = check ("equal matching cons", E.equal (c1, c2))
      val () = check ("not equal case/num mismatch", not (E.equal (c1, c3)))
      val () = check ("equalp case+num mismatch", E.equalp (c1, c3))
      val () = check ("equal hash consistent", E.sxhash c1 = E.sxhash c2)

      (* Signed zero in eql vs = *)
      val p0 = V.DFloat 0.0
      val m0 = V.DFloat (~0.0)
      val () = check ("eql(0.0, -0.0) is false", not (E.eql (p0, m0)))
      val () = check ("numEq(0.0, -0.0) is true", assertNumOk ("= 0 -0", N.numEq [p0, m0]))
      val () = check ("equalp(0.0, -0.0) is true", E.equalp (p0, m0))

      (* Cyclic EQUAL and EQUALP *)
      val tA = ref V.Nil
      val gA = V.Cons (ref (V.Fixnum 7), tA)
      val () = tA := gA
      val tB = ref V.Nil
      val gB = V.Cons (ref (V.Fixnum 7), tB)
      val () = tB := gB
      val () = check ("cyclic equal true", E.equal (gA, gB))
      val () = check ("cyclic equalp true", E.equalp (gA, gB))

      (* B37: Word32-safe hashing & HashTableFn pair cycle set *)
      val () = check ("B37 eqlHash Char >= 0", E.eqlHash (V.Char 65) >= 0)
      val () = check ("B37 sxhash empty string deterministic",
        E.sxhash (V.makeString "") = E.sxhash (V.makeString ""))
      val () = check ("B37 sxhash empty bitvec deterministic",
        E.sxhash (V.Arr (A.makeBitVector [true, false])) =
        E.sxhash (V.Arr (A.makeBitVector [true, false])))
      val deepL = List.foldr (fn (i, acc) => V.cons (V.Fixnum i, acc)) V.Nil (List.tabulate (120, fn i => i))
      val deepR = List.foldr (fn (i, acc) => V.cons (V.Fixnum i, acc)) V.Nil (List.tabulate (120, fn i => i))
      val () = check ("B37/HashTableFn deep equal", E.equal (deepL, deepR))
    in
      ()
    end

  fun testSpecial () : unit =
    let
      val sVal = V.internCl "*RT-TEST-SPECIAL*"
      val cell = case sVal of V.Sym c => c | _ => raise Fail "expected sym"
      val r = ClSym.cellValRef cell
      val () = r := V.Fixnum 10
      val mk = Sp.pushBindings [(cell, V.Fixnum 20)]
      val () = check ("inside pushBindings = 20", E.eql (!r, V.Fixnum 20))
      val res = Sp.progv ([cell], [V.Fixnum 30], fn () => !r)
      val () = check ("inside progv = 30", E.eql (res, V.Fixnum 30))
      val () = check ("after progv = 20", E.eql (!r, V.Fixnum 20))
      val () = Sp.unwindTo mk
      val () = check ("after unwindTo = 10", E.eql (!r, V.Fixnum 10))
      val tCell = case V.tVal of V.Sym tc => tc | _ => raise Fail "t"
      val constRejected =
        (ignore (Sp.pushBinding (tCell, V.Fixnum 1)); false)
        handle Sp.ConstantBinding _ => true
      val () = check ("constant binding rejected", constRejected)
    in
      ()
    end

  fun testControl () : unit =
    let
      val () = C.reset ()
      (* MV *)
      val p = C.setValues3 (V.Fixnum 1, V.Fixnum 2, V.Fixnum 3)
      val snap = C.saveMV p
      val _ = C.setValues0 ()
      val () = check ("setValues0 clears count to 0", !(C.mvCount) = 0)
      val restP = C.restoreMV snap
      val vs = C.getValuesList restP
      val () = check ("restoreMV recovers 1,2,3",
        List.length vs = 3 andalso E.eql (List.nth (vs, 0), V.Fixnum 1) andalso E.eql (List.nth (vs, 2), V.Fixnum 3))

      (* Extent expiry *)
      val (tok, alive) = C.enterExtent ()
      val () = alive := false
      val expiredCaught =
        (C.exitExtent (tok, alive, V.Fixnum 9); false)
        handle C.ClCondition _ => true
      val () = check ("expired exit raises ClCondition", expiredCaught)

      (* Non-unwinding handler-bind + cerror + CONTINUE restart *)
      val cond = C.makeSimpleCondition ("SIMPLE-ERROR", "recoverable", [])
      val recovered =
        C.withHandlerBind (
          [{condType = V.internCl "SIMPLE-ERROR",
            handler = V.Fun1 (fn c =>
              (ignore (C.invokeRestart (V.internCl "CONTINUE", []));
               ignore c;
               V.Nil))}],
          fn () => C.cerror ("Keep going", cond))
      val () = check ("cerror resumed cleanly via CONTINUE", E.eq (recovered, V.Nil))

      (* Catch/Throw *)
      val tag = V.internKw "DONE"
      val (cTok, saved) = C.pushCatch tag
      val thrown =
        (C.throwTo (tag, V.Fixnum 42); V.Nil)
        handle C.ClThrow (tk, v) => if tk = cTok then v else raise Fail "wrong catch tok"
      val () = C.popCatch saved
      val () = check ("catch/throw value = 42", E.eql (thrown, V.Fixnum 42))
    in
      ()
    end

  fun testArrayAndHashtab () : unit =
    let
      val b1 = A.makeBitVector [true, false, true, false]
      val b2 = A.makeBitVector [true, true, false, false]
      val bx = A.bitOp (8, b1, b2, A.BitFresh) (* XOR: 0,1,1,0 *)
      val () = check ("bit-xor[1] = 1", E.eql (A.aref (bx, [1]), V.Fixnum 1))
      val () = check ("bit-xor[0] = 0", E.eql (A.aref (bx, [0]), V.Fixnum 0))
      val bn = A.bitNot (b1, A.BitFresh)
      val () = check ("bit-not[0] = 0", E.eql (A.aref (bn, [0]), V.Fixnum 0))

      val adj = A.makeArray {
        dims = [2], elemType = V.ElemT, initialElement = SOME (V.Fixnum 0),
        initialContents = NONE, fillPtr = SOME 0, adjustable = true,
        displacedTo = NONE, displacedOffset = 0
      }
      val _ = A.vectorPushExtend (V.Fixnum 11, adj, SOME 2)
      val _ = A.vectorPushExtend (V.Fixnum 22, adj, SOME 2)
      val _ = A.vectorPushExtend (V.Fixnum 33, adj, SOME 2)
      val () = check ("fill-pointer extended to 3", A.fillPointer adj = 3)
      val popped = A.vectorPop adj
      val () = check ("vector-pop = 33", E.eql (popped, V.Fixnum 33))

      (* Displaced array + DF/U8 packed *)
      val dfa = A.makeArray {
        dims = [4], elemType = V.ElemDFloat, initialElement = SOME (V.DFloat 1.25),
        initialContents = NONE, fillPtr = NONE, adjustable = false,
        displacedTo = NONE, displacedOffset = 0
      }
      val disp = A.makeArray {
        dims = [2], elemType = V.ElemDFloat, initialElement = NONE,
        initialContents = NONE, fillPtr = NONE, adjustable = false,
        displacedTo = SOME dfa, displacedOffset = 2
      }
      val _ = A.aset (dfa, [3], V.DFloat 9.5)
      val () = check ("displaced DFloat sees update", E.eql (A.aref (disp, [1]), V.DFloat 9.5))

      (* GC-safe hash tables in all 4 modes *)
      val ht = H.makeHashTable {test = V.HtEqual, size = 4, rehashSize = 2.0, rehashSizeVal = NONE, rehashThreshold = 0.75}
      val keys = List.tabulate (25, fn i => V.cons (V.makeString ("k" ^ Int.toString i), V.Fixnum i))
      val () = List.app (fn (i, k) => ignore (H.puthash (ht, k, V.Fixnum (i * 10))))
                 (List.tabulate (25, fn i => (i, List.nth (keys, i))))
      val () = Runtime.collect ()
      val () = List.app (fn (i, k) =>
        let val (v, found) = H.gethash (ht, V.cons (V.makeString ("k" ^ Int.toString i), V.Fixnum i), V.Nil) in
          check ("equal hash found after GC + rehash", found andalso E.eql (v, V.Fixnum (i * 10)))
        end) (List.tabulate (25, fn i => (i, List.nth (keys, i))))
    in
      ()
    end

  fun testSubtypeAndClosRt () : unit =
    let
      val () = check ("typep(42, FIXNUM)", Sub.typep (V.Fixnum 42, V.internCl "FIXNUM"))
      val () = check ("typep(42, (INTEGER 0 100))",
        Sub.typep (V.Fixnum 42, V.smlToList [V.internCl "INTEGER", V.Fixnum 0, V.Fixnum 100]))
      val () = check ("subtypep(FIXNUM, INTEGER) = (true, true)",
        Sub.subtypep (V.internCl "FIXNUM", V.internCl "INTEGER") = (true, true))
      val () = check ("subtypep(FIXNUM, STRING) = (false, true)",
        Sub.subtypep (V.internCl "FIXNUM", V.internCl "STRING") = (false, true))
      val () = check ("subtypep(NULL, LIST) = (true, true)",
        Sub.subtypep (V.internCl "NULL", V.internCl "LIST") = (true, true))
      val coerced = Sub.coerce (V.Fixnum 3, V.internCl "DOUBLE-FLOAT")
      val () = check ("coerce(3, DOUBLE-FLOAT) = 3.0d0", E.eql (coerced, V.DFloat 3.0))

      (* CLOS ClassWrapper obsolete migration + PIC4 *)
      val gs = ClSym.newGensymState ()
      val sA = ClSym.gensym (gs, ClSym.GensymPrefix "SA")
      val sB = ClSym.gensym (gs, ClSym.GensymPrefix "SB")
      val migrated = ref false
      val w2 = Clos.makeWrapper {classObj = V.Nil, className = sB, slotNames = [sA, sB], updateFn = NONE}
      val w1 = Clos.makeWrapper {
        classObj = V.Nil, className = sA, slotNames = [sA],
        updateFn = SOME (fn V.ClClosInstance r =>
          (migrated := true;
           #wrapper r := w2;
           #slots r := Array.fromList [Array.sub (!(#slots r), 0), V.Fixnum 99]))
      }
      val inst = Clos.makeInstance (w1, Array.fromList [V.Fixnum 12], NONE)
      val () = Clos.markObsolete w1
      val gotB = Clos.slotValue (inst, sB)
      val () = check ("obsolete instance lazily migrated", !migrated andalso E.eql (gotB, V.Fixnum 99))

      (* PIC4 hit/miss/evict *)
      val resolveCount = ref 0
      val pic = Clos.makePic4 (1, fn _ => (resolveCount := !resolveCount + 1; V.Fun1 (fn x => x)))
      val ws = List.tabulate (5, fn i =>
        let val w = Clos.makeWrapper {classObj = V.Nil, className = sA, slotNames = [], updateFn = NONE} in
          Clos.makeInstance (w, Array.fromList [], NONE)
        end)
      val _ = Clos.dispatchPic41 (pic, V.Clos (List.nth (ws, 0)))
      val _ = Clos.dispatchPic41 (pic, V.Clos (List.nth (ws, 0)))
      val () = check ("PIC4 second call hits cache", !resolveCount = 1)
      val () = List.app (fn inst => ignore (Clos.dispatchPic41 (pic, V.Clos inst))) ws
      val () = check ("PIC4 resolves all 5 distinct wrappers", !resolveCount >= 5)

      (* Cross-arity PIC4 eviction: 1-arg calls must not leave stale keysN *)
      val pic2 = Clos.makePic4 (2, fn args =>
        if Vector.length args = 1 then V.Fun1 (fn a => a)
        else V.Fun2 (fn (a, _) => a))
      val _ = List.app (fn inst => ignore (Clos.dispatchPic41 (pic2, V.Clos inst))) ws
      val got2 = Clos.dispatchPic42 (pic2, V.Fixnum 123, V.Fixnum 456)
      val got2c = Clos.dispatchPic42 (pic2, V.Clos (List.nth (ws, 0)), V.Clos (List.nth (ws, 1)))
      val () = check ("PIC4 cross-arity after eviction returns expected arg",
        E.eql (got2, V.Fixnum 123) andalso
        (case got2c of V.Clos _ => true | _ => false))
    in
      ()
    end

  fun testPathStreamPrimsAndHooks () : unit =
    let
      val p = P.parseNamestring "/tmp/hello.lisp"
      val () = check ("fileNamestring", P.fileNamestring p = "hello.lisp")
      val pw = P.parseNamestring "/tmp/*.lisp"
      val () = check ("wildPathnameP", P.wildPathnameP pw)
      val () = check ("pathnameMatchP", P.pathnameMatchP (p, pw))

      (* String, synonym, broadcast, concatenated, two-way, echo streams *)
      val sout = Strm.makeStringOutputStream ()
      val sinp = Strm.makeStringInputStream ("abc\ndef", 0, NONE)
      val _ = Strm.writeLine ("hi", sout)
      val () = check ("string stream out", Strm.getOutputStreamString sout = "hi\n")
      val () = check ("readLine 1", Strm.readLine sinp = SOME ("abc", false))
      val () = check ("readLine 2 EOF missing nl", Strm.readLine sinp = SOME ("def", true))

      val b1 = Strm.makeStringOutputStream ()
      val b2 = Strm.makeStringOutputStream ()
      val bc = Strm.makeBroadcastStream [b1, b2]
      val () = Strm.writeString ("xy", bc)
      val () = check ("broadcast reaches both",
        Strm.getOutputStreamString b1 = "xy" andalso Strm.getOutputStreamString b2 = "xy")

      val c1 = Strm.makeStringInputStream ("12", 0, NONE)
      val c2 = Strm.makeStringInputStream ("34", 0, NONE)
      val cc = Strm.makeConcatenatedStream [c1, c2]
      val () = check ("concatenated reads across streams",
        Strm.readLine cc = SOME ("1234", true))

      val ei = Strm.makeStringInputStream ("z", 0, NONE)
      val eo = Strm.makeStringOutputStream ()
      val echo = Strm.makeEchoStream (ei, eo)
      val _ = Strm.readChar echo
      val () = check ("echo mirrors input to output", Strm.getOutputStreamString eo = "z")

      val tw = Strm.makeTwoWayStream (Strm.makeStringInputStream ("q", 0, NONE), eo)
      val () = check ("two-way input+output", Strm.inputStreamP tw andalso Strm.outputStreamP tw)

      val synSym = case V.internCl "*STANDARD-OUTPUT*" of V.Sym c => c | _ => raise Fail "sym"
      val syn = Strm.makeSynonymStream synSym
      val () = check ("synonym outputStreamP", Strm.outputStreamP syn)

      (* B2: ClStream UTF-8 decoder rejects overlongs, surrogates, >U+10FFFF, and bad continuations *)
      val badUtf8Path = OS.FileSys.tmpName ()
      val () =
        let
          val badBytes = Word8Vector.fromList
            [0wxC0, 0wxAF, 0wxED, 0wxA0, 0wx80, 0wxF4, 0wx90, 0wx80, 0wx80, 0wxE2, 0wx41]
          val os = BinIO.openOut badUtf8Path
        in
          (BinIO.output (os, badBytes); BinIO.closeOut os)
          handle e => (BinIO.closeOut os handle _ => (); raise e)
        end
      val badUtf8Ok =
        (case Strm.openFileStreamOpts {
                path = badUtf8Path,
                dir = V.StreamIn,
                elemBits = 8,
                signedP = false,
                elemCharP = true,
                ifExists = "ERROR",
                ifDoesNotExist = "ERROR",
                externalFormat = "UTF-8"
              } of
           NONE => false
         | SOME fs =>
             let
               fun rdAll acc =
                 case Strm.readChar fs of
                   NONE => List.rev acc
                 | SOME c => rdAll (c :: acc)
               val cps = rdAll [] before ignore (Strm.closeStream (fs, false))
             in
               not (List.null cps)
               andalso List.last cps = 65
               andalso List.all (fn c => c = Utf8.replacement) (List.take (cps, List.length cps - 1))
             end)
        handle _ => false
      val () = (OS.FileSys.remove badUtf8Path handle _ => ())
      val () = check ("B2 ClStream rejects invalid UTF-8 and preserves trailing ASCII", badUtf8Ok)

      (* Prims + reverse hooks *)
      val () = check ("hasPrim +", Pr.hasPrim "+")
      val sumP = Pr.callPrim ("+", [V.Fixnum 10, V.Fixnum 20, V.Fixnum 12])
      val () = check ("prim + = 42", E.eql (sumP, V.Fixnum 42))
      val () =
        List.app (fn (nm, f) =>
          let val raised = (ignore (f ()); false) handle C.ClCondition _ => true in
            check ("reverse stub " ^ nm ^ " signals ClCondition", raised)
          end)
          [("rt_eval", fn () => Sup.rt_eval (V.Fixnum 1)),
           ("rt_load", fn () => Sup.rt_load (Vector.fromList [V.makeString "x.lisp"])),
           ("rt_compile", fn () => Sup.rt_compile (Vector.fromList [V.Nil])),
           ("rt_compile_file", fn () => Sup.rt_compile_file (Vector.fromList [V.makeString "x.lisp"])),
           ("rt_macroexpand", fn () => Sup.rt_macroexpand (Vector.fromList [V.Nil])),
           ("rt_read_eval", fn () => Sup.rt_read_eval (V.Fixnum 1))]
    in
      ()
    end
end

structure ClRuntimeTestMain = Main (struct
  val name = "cl-runtime"
  val tests = Test.describe "cl-runtime" [
    Test.it "cl-val" ClRuntimeTest.testVal,
    Test.it "cl-num" ClRuntimeTest.testNum,
    Test.it "cl-equal" ClRuntimeTest.testEqual,
    Test.it "cl-special" ClRuntimeTest.testSpecial,
    Test.it "cl-control" ClRuntimeTest.testControl,
    Test.it "cl-array-and-hashtab" ClRuntimeTest.testArrayAndHashtab,
    Test.it "cl-subtype-and-clos-rt" ClRuntimeTest.testSubtypeAndClosRt,
    Test.it "cl-path-stream-prims-hooks" ClRuntimeTest.testPathStreamPrimsAndHooks
  ]
end)
val () = ClRuntimeTestMain.main ()
