(* libraries: test/unit test/property collections binary unicode digest rational math/float random *)
(* Unit & QuickCheck tests for Milestone M7: ScmVal, ScmNum, ScmEqual,
   ScmControl, ScmRecords, ScmPorts, ScmBytevec, ScmHashtab, ScmEnums,
   ScmPrims, and ScmSupport (docs/plans/language/scheme.md, D19-D22, M7). *)
structure ScmRuntimeTest =
struct
  structure V = ScmVal
  structure N = ScmNum
  structure E = ScmEqual
  structure C = ScmControl
  structure R = ScmRecords
  structure P = ScmPorts
  structure B = ScmBytevec
  structure H = ScmHashtab
  structure En = ScmEnums
  structure Pr = ScmPrims
  structure S = ScmSupport

  val check = Expect.that
  fun z n = IntInf.fromInt n

  (* ---- 1. ScmVal representation, tags, eq?/eqv?, and GC-safe lazy obj_id ---- *)

  fun testValAndLazyObjId () =
    let
      (* Distinct #f and '() *)
      val () = check ("#f <> '()", not (V.eq (V.Bool false, V.Nil)))
      val () = check ("#f is falsy", not (V.isTruthy (V.Bool false)))
      val () = check ("'() is truthy", V.isTruthy V.Nil)

      (* Alphabetical tag checks matching D20 flat Fix/Flo layout *)
      val () = check ("tag Big = 0", V.objTag (V.Big (z 1)) = 0)
      val () = check ("tag Bool = 1", V.objTag (V.Bool true) = 1)
      val () = check ("tag Fix = 11", V.objTag (V.Fix 42) = 11)
      val () = check ("tag Flo = 12", V.objTag (V.Flo 1.5) = 12)
      val () = check ("tag MultiVal = 14", V.objTag (V.MultiVal (Vector.fromList [])) = 14)
      val () = check ("tag Nil = 15", V.objTag V.Nil = 15)
      val () = check ("tag Pair = 16", V.objTag (V.cons (V.Fix 1, V.Nil)) = 16)
      val () = check ("tag Proc = 19", V.objTag (V.Proc (V.Proc0 (fn k => k V.Void))) = 19)
      val () = check ("tag Sym = 24", V.objTag (V.internSym "abc") = 24)
      val () = check ("tag Void = 28", V.objTag V.Void = 28)

      (* Canonical normalization *)
      val () =
        case V.intInfToVal (z 123) of
          V.Fix 123 => ()
        | _ => Expect.fail "small IntInf should demote to Fix"
      val () =
        case V.intInfToVal (IntInf.+ (V.fixMax, z 1)) of
          V.Big _ => ()
        | _ => Expect.fail "overflowing IntInf should stay Big"
      val () =
        case V.ratToVal (Rational.make (z 6, z 3)) of
          V.Fix 2 => ()
        | _ => Expect.fail "integral Rational should demote to Fix"
      val () =
        case V.makeComp (V.RFix 3, V.RFix 0) of
          V.Fix 3 => ()
        | _ => Expect.fail "exact 0 imaginary part should collapse to real"
      val () =
        case V.makeComp (V.RFix 3, V.RFlo 0.0) of
          V.Comp (_, V.RFlo _) => ()
        | _ => Expect.fail "inexact 0.0 imaginary part must preserve Comp"

      (* eqv? on signed zeros and NaNs *)
      val negZ = Real.copySign (0.0, ~1.0)
      val nanV = Real.posInf - Real.posInf
      val () = check ("eqv? +0.0 -0.0 is false", not (V.eqv (V.Flo 0.0, V.Flo negZ)))
      val () = check ("eqv? -0.0 -0.0 is true", V.eqv (V.Flo negZ, V.Flo negZ))
      val () = check ("eqv? nan nan is true", V.eqv (V.Flo nanV, V.Flo nanV))

      (* Symbol interning *)
      val s1 = V.internSym "alpha"
      val s2 = V.internSym "alpha"
      val s3 = V.internSym "beta"
      val () = check ("interned symbols are eq?", V.eq (s1, s2))
      val () = check ("distinct symbols are not eq?", not (V.eq (s1, s3)))

      (* Lazy obj_id stability across copying GC *)
      val p1 = V.cons (V.Fix 1, V.Fix 2)
      val p2 = V.cons (V.Fix 1, V.Fix 2)
      val v1 = V.Vec (Array.fromList [p1, p2], true)
      val idP1Before = V.lazyObjId p1
      val idP2Before = V.lazyObjId p2
      val idV1Before = V.lazyObjId v1
      val () = check ("distinct pairs get distinct lazy obj_ids", idP1Before <> idP2Before)
      val () = check ("monotonic obj_ids", idP1Before < idP2Before andalso idP2Before < idV1Before)
      val () = Runtime.collect ()
      val () = Runtime.collect ()
      val () = check ("lazy obj_id p1 invariant across GC", V.lazyObjId p1 = idP1Before)
      val () = check ("lazy obj_id p2 invariant across GC", V.lazyObjId p2 = idP2Before)
      val () = check ("lazy obj_id v1 invariant across GC", V.lazyObjId v1 = idV1Before)

      (* listToSml terminates on cyclic lists *)
      val cyc = V.cons (V.Fix 1, V.Nil)
      val () = case cyc of V.Pair (_, cd, _) => cd := cyc | _ => ()
      val () = check ("listToSml returns NONE on cyclic pair", not (Option.isSome (V.listToSml cyc)))
    in
      ()
    end

  (* ---- 2. ScmNum: tower, rationalize, division, branch cuts & -0.0, formatting ---- *)

  fun mustNumOk (N.NumOk v) = v
    | mustNumOk (N.NumErr (t, m)) = raise Fail ("unexpected NumErr " ^ t ^ ": " ^ m)

  fun approx (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun testNumericTower () =
    let
      (* Exact rational arithmetic and demotion *)
      val third = mustNumOk (N.div [V.Fix 1, V.Fix 3])
      val () = check ("1/3 is Rat", case third of V.Rat _ => true | _ => false)
      val sum1 = mustNumOk (N.add [third, third, third])
      val () = check ("1/3 + 1/3 + 1/3 = Fix 1", case sum1 of V.Fix 1 => true | _ => false)

      (* Exact cross-type comparisons *)
      val bigPow53 = IntInf.<< (z 1, Word.fromInt 53)
      val bigPow53Plus1 = IntInf.+ (bigPow53, z 1)
      val floPow53 = V.Flo (Rational.toReal (Rational.fromIntInf bigPow53))
      val () = check ("(= 2^53 (inexact 2^53))", mustNumOk (N.numEq [V.Big bigPow53, floPow53]))
      val () = check ("(not (= (2^53 + 1) (inexact 2^53)))", not (mustNumOk (N.numEq [V.Big bigPow53Plus1, floPow53])))

      (* rationalizeExact *)
      val r310 = V.Rat (Rational.make (z 3, z 10))
      val r110 = V.Rat (Rational.make (z 1, z 10))
      val ratRes = mustNumOk (N.rationalize (r310, r110))
      val () = check ("(rationalize 3/10 1/10) = 1/3",
        case ratRes of V.Rat q => q = Rational.make (z 1, z 3) | _ => false)
      val () = check ("(rationalize 0.3 0.1) is inexact 1/3",
        case mustNumOk (N.rationalize (V.Flo 0.3, V.Flo 0.1)) of
          V.Flo f => approx (f, 1.0 / 3.0, 1.0e~12)
        | _ => false)

      (* div / mod / div0 / mod0 / floor/ / truncate/ *)
      val (q1, r1) = mustNumOk (N.divAndMod (V.Fix ~17, V.Fix 5))
      val () = check ("div -17 5 = -4", case q1 of V.Fix ~4 => true | _ => false)
      val () = check ("mod -17 5 = 3", case r1 of V.Fix 3 => true | _ => false)
      val (q2, r2) = mustNumOk (N.div0AndMod0 (V.Fix ~17, V.Fix 5))
      val () = check ("div0 -17 5 = -3", case q2 of V.Fix ~3 => true | _ => false)
      val () = check ("mod0 -17 5 = -2", case r2 of V.Fix ~2 => true | _ => false)
      val (fq, fr) = mustNumOk (N.floorDiv (V.Fix ~17, V.Fix 5))
      val () = check ("floor/ -17 5 = (-4, 3)", case (fq, fr) of (V.Fix ~4, V.Fix 3) => true | _ => false)
      val (tq, tr) = mustNumOk (N.truncateDiv (V.Fix ~17, V.Fix 5))
      val () = check ("truncate/ -17 5 = (-3, -2)", case (tq, tr) of (V.Fix ~3, V.Fix ~2) => true | _ => false)

      (* exact-integer-sqrt *)
      val (s1, sr1) = mustNumOk (N.exactIntegerSqrt (V.Fix 17))
      val () = check ("exact-integer-sqrt 17 = (4, 1)", case (s1, sr1) of (V.Fix 4, V.Fix 1) => true | _ => false)
      val huge = IntInf.* (IntInf.<< (z 1, Word.fromInt 80), IntInf.<< (z 1, Word.fromInt 80))
      val (s2, sr2) = mustNumOk (N.exactIntegerSqrt (V.Big (IntInf.+ (huge, z 42))))
      val () = check ("exact-integer-sqrt 2^160+42",
        case (s2, sr2) of (V.Big sv, V.Fix 42) => IntInf.compare (sv, IntInf.<< (z 1, Word.fromInt 80)) = EQUAL | _ => false)

      (* R6RS 11.7.4.3 / C99 Annex G complex branch cuts with -0.0 preservation *)
      val negZ = Real.copySign (0.0, ~1.0)
      val zMinus4Neg0 = V.Comp (V.RFlo ~4.0, V.RFlo negZ)
      val sq1 = mustNumOk (N.sqrt zMinus4Neg0)
      val () =
        case sq1 of
          V.Comp (V.RFlo re, V.RFlo im) =>
            (check ("sqrt(-4 - 0.0i) re = 0.0", Real.== (re, 0.0));
             check ("sqrt(-4 - 0.0i) im = -2.0", Real.== (im, ~2.0)))
        | _ => Expect.fail "sqrt(-4 - 0.0i) expected complex"

      val zMinus1Neg0 = V.Comp (V.RFlo ~1.0, V.RFlo negZ)
      val lg1 = mustNumOk (N.log zMinus1Neg0)
      val () =
        case lg1 of
          V.Comp (V.RFlo re, V.RFlo im) =>
            (check ("log(-1 - 0.0i) re = 0.0", approx (re, 0.0, 1.0e~12));
             check ("log(-1 - 0.0i) im = -pi", approx (im, ~Math.pi, 1.0e~12)))
        | _ => Expect.fail "log(-1 - 0.0i) expected complex"

      val z2Neg0 = V.Comp (V.RFlo 2.0, V.RFlo negZ)
      val as1 = mustNumOk (N.asin z2Neg0)
      val () =
        case as1 of
          V.Comp (V.RFlo re, V.RFlo im) =>
            (check ("asin(2.0 - 0.0i) re ~ pi/2", approx (re, 0.5 * Math.pi, 1.0e~12));
             check ("asin(2.0 - 0.0i) im < 0", im < ~1.0))
        | _ => Expect.fail "asin(2.0 - 0.0i) expected complex"

      val ac1 = mustNumOk (N.acos z2Neg0)
      val () =
        case ac1 of
          V.Comp (V.RFlo re, V.RFlo im) =>
            (check ("acos(2.0 - 0.0i) re ~ 0", approx (re, 0.0, 1.0e~12));
             check ("acos(2.0 - 0.0i) im > 0", im > 1.0))
        | _ => Expect.fail "acos(2.0 - 0.0i) expected complex"

      (* Shortest float printing & string->number *)
      val () = check ("formatFloat 0.1 = 0.1", N.formatFloat 0.1 = "0.1")
      val () = check ("formatFloat -0.0 = -0.0", N.formatFloat negZ = "-0.0")
      val () = check ("formatFloat +inf.0", N.formatFloat Real.posInf = "+inf.0")
      val () = check ("formatFloat -inf.0", N.formatFloat Real.negInf = "-inf.0")
      val () = check ("string->number #e1.5 = 3/2",
        case N.stringToNumber ("#e1.5", 10) of
          SOME (V.Rat q) => q = Rational.make (z 3, z 2)
        | _ => false)
      val () = check ("string->number 1-2i",
        case N.stringToNumber ("1-2i", 10) of
          SOME (V.Comp (V.RFix 1, V.RFix ~2)) => true
        | _ => false)

      (* Regression checks: least-fixnum overflow, (+ -0.0 -0.0), expt NaN cases *)
      val leastFix = V.intInfToVal V.fixMin
      val () = check ("least-fixnum number->string does not overflow",
        case N.numberToString (leastFix, 10) of
          N.NumOk s => s = "-" ^ IntInf.toString (IntInf.~ V.fixMin)
        | N.NumErr _ => false)
      val () = check ("least-fixnum formatSimple does not overflow",
        V.formatSimple leastFix = "-" ^ IntInf.toString (IntInf.~ V.fixMin))
      val () = check ("least-fixnum sqrt returns complex without overflow",
        case N.sqrt leastFix of
          N.NumOk (V.Comp (_, V.RFlo im)) => im > 0.0
        | N.NumOk (V.Comp (_, _)) => true
        | _ => false)
      val () = check ("least-fixnum fxarithmetic-shift returns NumErr not Overflow",
        case N.fxArithmeticShift (V.Fix 1, leastFix) of N.NumErr _ => true | _ => false)
      val () = check ("(+ -0.0 -0.0) preserves -0.0 sign",
        case N.add [V.Flo negZ, V.Flo negZ] of
          N.NumOk (V.Flo r) => Real.== (r, 0.0) andalso Real.signBit r
        | _ => false)
      val () = check ("(+ -0.0) preserves -0.0 sign",
        case N.add [V.Flo negZ] of
          N.NumOk (V.Flo r) => Real.== (r, 0.0) andalso Real.signBit r
        | _ => false)
      val nanF = 0.0 / 0.0
      val () = check ("(expt 1 +nan.0) = 1.0",
        case N.expt (V.Fix 1, V.Flo nanF) of N.NumOk (V.Flo r) => Real.== (r, 1.0) | _ => false)
      val () = check ("(expt 1.0 +nan.0) = 1.0",
        case N.expt (V.Flo 1.0, V.Flo nanF) of N.NumOk (V.Flo r) => Real.== (r, 1.0) | _ => false)
      val () = check ("(expt +nan.0 0) = exact 1",
        case N.expt (V.Flo nanF, V.Fix 0) of N.NumOk (V.Fix 1) => true | _ => false)
      val () = check ("(expt 0 +nan.0) = +nan.0",
        case N.expt (V.Fix 0, V.Flo nanF) of N.NumOk (V.Flo r) => Real.isNan r | _ => false)
    in
      ()
    end

  fun testNumQuickCheck () =
    let
      fun checkProp (name : string, p : Prop.prop) : unit =
        let val res = Check.check Check.default name p in
          if Check.passed res then ()
          else raise Fail (Check.report name res)
        end

      val r1 =
        Prop.forAll (Arb.pair (Arb.intRange (~500, 500), Arb.intRange (~500, 500))) (fn (a, b) =>
          if b = 0 then Prop.holds true
          else
            case N.divAndMod (V.Fix a, V.Fix b) of
              N.NumOk (q, r) =>
                let
                  val lhs = mustNumOk (N.add [mustNumOk (N.mul [q, V.Fix b]), r])
                  val okEq = mustNumOk (N.numEq [lhs, V.Fix a])
                  val okGe = mustNumOk (N.numGe [r, V.Fix 0])
                  val absB = mustNumOk (N.abs (V.Fix b))
                  val okLt = mustNumOk (N.numLt [r, absB])
                in
                  Prop.holds (okEq andalso okGe andalso okLt)
                end
            | N.NumErr _ => Prop.holds false)
      val () = checkProp ("divAndMod identity", r1)

      val r2 =
        Prop.forAll (Arb.intRange (0, 100000)) (fn n =>
          case N.exactIntegerSqrt (V.Fix n) of
            N.NumOk (s, rem) =>
              let
                val sq = mustNumOk (N.mul [s, s])
                val s1 = mustNumOk (N.add [s, V.Fix 1])
                val sq1 = mustNumOk (N.mul [s1, s1])
                val sum = mustNumOk (N.add [sq, rem])
              in
                Prop.holds (mustNumOk (N.numEq [sum, V.Fix n])
                            andalso mustNumOk (N.numLe [sq, V.Fix n])
                            andalso mustNumOk (N.numLt [V.Fix n, sq1]))
              end
          | N.NumErr _ => Prop.holds false)
      val () = checkProp ("exact-integer-sqrt invariant", r2)
    in
      ()
    end

  (* ---- 3. ScmEqual: depth-64 fast path + Union-Find cycle termination ---- *)

  fun testCycleSafeEqual () =
    let
      (* Asymmetric cycles: #0=(1 . #0#) vs #1=(1 1 . #1#) *)
      val c1 = V.cons (V.Fix 1, V.Nil)
      val () = case c1 of V.Pair (_, cd, _) => cd := c1 | _ => ()

      val c2b = V.cons (V.Fix 1, V.Nil)
      val c2a = V.cons (V.Fix 1, c2b)
      val () = case c2b of V.Pair (_, cd, _) => cd := c2a | _ => ()
      val () = check ("equal? #0=(1 . #0#) #1=(1 1 . #1#) is true", E.equal (c1, c2a))

      val c3 = V.cons (V.Fix 2, V.Nil)
      val () = case c3 of V.Pair (_, cd, _) => cd := c3 | _ => ()
      val () = check ("equal? #0=(1 . #0#) #1=(2 . #1#) is false", not (E.equal (c1, c3)))

      (* Cyclic vectors *)
      val va = Array.fromList [V.Fix 7, V.Nil]
      val vecA = V.Vec (va, true)
      val () = Array.update (va, 1, vecA)
      val vb = Array.fromList [V.Fix 7, V.Nil]
      val vecB = V.Vec (vb, true)
      val () = Array.update (vb, 1, vecB)
      val () = check ("equal? cyclic vectors", E.equal (vecA, vecB))

      (* Deep acyclic list beyond depth 64 *)
      fun mkDeep (0, acc) = acc
        | mkDeep (k, acc) = mkDeep (k - 1, V.cons (V.Fix k, acc))
      val d1 = mkDeep (1500, V.Nil)
      val d2 = mkDeep (1500, V.Nil)
      val () = check ("equal? deep acyclic 1500-element lists", E.equal (d1, d2))
    in
      ()
    end

  (* ---- 4. ScmControl: call/cc, dynamic-wind, exceptions, parameters, delay-force ---- *)

  fun testControlAndPromises () =
    let
      val () = C.reset ()
      val log : string list ref = ref []
      fun emit s = log := s :: !log
      fun mkP0 f = V.Proc0 (fn k => (f (); k V.Void))

      (* dynamic-wind + call/cc LCA rewinding *)
      val savedK : V.scm_val option ref = ref NONE
      val () =
        C.dynamicWind (
          mkP0 (fn () => emit "b1"),
          V.Proc0 (fn kOuter =>
            C.dynamicWind (
              mkP0 (fn () => emit "b2"),
              V.Proc0 (fn kInner =>
                let val cont = C.reifyCont kInner in
                  savedK := SOME cont;
                  kInner (V.Fix 10)
                end),
              mkP0 (fn () => emit "a2"),
              kOuter)),
          mkP0 (fn () => emit "a1"),
          fn res => emit ("res=" ^ V.formatSimple res)
        )
      val () = check ("dynamic-wind normal order",
        List.rev (!log) = ["b1", "b2", "a2", "a1", "res=10"])

      val () = log := []
      val () =
        case !savedK of
          SOME (V.Cont c) => C.invokeCont (c, V.Fix 99)
        | _ => Expect.fail "missing captured continuation"
      val () = check ("re-entering captured cont rewinds b1 -> b2 -> a2 -> a1",
        List.rev (!log) = ["b1", "b2", "a2", "a1", "res=99"])

      (* with-exception-handler + raise-continuable *)
      val out1 = ref V.Void
      val () =
        C.withExnHandler (
          V.Proc1 (fn (k, v) =>
            case v of V.Fix n => k (V.Fix (n + 1)) | _ => k v),
          V.Proc0 (fn k =>
            C.raiseContinuable (V.Fix 41, fn res => k res)),
          fn r => out1 := r
        )
      val () = check ("raise-continuable resumed with 42",
        case !out1 of V.Fix 42 => true | _ => false)

      (* parameterize + call/cc snapshot *)
      val pRef = ref V.Void
      val () = C.makeParameter (V.Fix 1, SOME (V.Proc1 (fn (k, V.Fix n) => k (V.Fix (n * 10)) | (k, v) => k v)),
                                fn p => pRef := p)
      val param = !pRef
      val () = check ("parameter initial value converted 1 -> 10",
        case C.paramRef param of V.Fix 10 => true | _ => false)
      val innerVal = ref V.Void
      val () =
        C.parameterize ([(param, V.Fix 5)],
          V.Proc0 (fn k => (innerVal := C.paramRef param; k (!innerVal))),
          fn _ => ())
      val () = check ("parameterize inside saw 50",
        case !innerVal of V.Fix 50 => true | _ => false)
      val () = check ("parameterize outside restored 10",
        case C.paramRef param of V.Fix 10 => true | _ => false)

      (* M7: Multiple-value side-buffer + snapshot/restore across winders/call-cc/exceptions *)
      val () = C.reset ()
      val r0 = C.setValuesVec (Vector.fromList [])
      val () = check ("mv 0 values count=0", !(C.mvCount) = 0 andalso null (C.getValuesList r0))
      val r3 = C.setValuesVec (Vector.fromList [V.Fix 10, V.Fix 20, V.Fix 30])
      val () = check ("mv 3 values count=3",
        !(C.mvCount) = 3 andalso
        (case C.getValuesList r3 of
           [V.Fix 10, V.Fix 20, V.Fix 30] => true
         | _ => false))
      (* getValuesList resets mvCount to 1, so re-establish 3 active values before rt_mv_save *)
      val r3b = C.setValuesVec (Vector.fromList [V.Fix 10, V.Fix 20, V.Fix 30])
      val mvSnap = S.rt_mv_save r3b
      val _ = C.setValuesVec (Vector.fromList [V.Fix 999, V.Fix 888, V.Fix 777])
      val r3Restored = S.rt_mv_restore mvSnap
      val () = check ("rt_mv_save/restore recovers mvCount=3 & mvBuf",
        !(C.mvCount) = 3 andalso
        (case C.getValuesList r3Restored of
           [V.Fix 10, V.Fix 20, V.Fix 30] => true
         | _ => false))

      (* dynamic-wind: after thunk returning MV must not clobber body MV *)
      val dwGot = ref ([] : V.scm_val list)
      val () = C.reset ()
      val () =
        C.dynamicWind (
          V.Proc0 (fn k => (ignore (C.setValuesVec (Vector.fromList [V.Fix 1, V.Fix 2])); k V.Void)),
          V.Proc0 (fn k => k (C.setValuesVec (Vector.fromList [V.Fix 11, V.Fix 22, V.Fix 33]))),
          V.Proc0 (fn k => (ignore (C.setValuesVec (Vector.fromList [V.Fix 7, V.Fix 8, V.Fix 9, V.Fix 10])); k V.Void)),
          fn r => dwGot := C.getValuesList r
        )
      val () = check ("dynamic-wind preserves body multiple values across after thunk",
        case !dwGot of
          [V.Fix 11, V.Fix 22, V.Fix 33] => true
        | _ => false)

      (* call/cc: invoking continuation with multiple values unwinds winder without clobbering MV *)
      val ccGot = ref ([] : V.scm_val list)
      val () = C.reset ()
      val () =
        let
          fun kTop r = ccGot := C.getValuesList r
          val contObj = C.reifyCont kTop
        in
          C.dynamicWind (
            V.Proc0 (fn kb => kb V.Void),
            V.Proc0 (fn _ =>
              C.callVal (contObj, kTop, Vector.fromList [V.Fix 100, V.Fix 200, V.Fix 300])),
            V.Proc0 (fn ka => (ignore (C.setValuesVec (Vector.fromList [V.Fix 5, V.Fix 6])); ka V.Void)),
            kTop)
        end
      val () = check ("call/cc multi-value return survives unwinding winder",
        case !ccGot of
          [V.Fix 100, V.Fix 200, V.Fix 300] => true
        | _ => false)

      (* with-exception-handler / raise-continuable: handler MV does not leak after raise returns *)
      val exnAfterMv = ref ([] : V.scm_val list)
      val () = C.reset ()
      val () =
        C.withExnHandler (
          V.Proc1 (fn (k, v) =>
            (ignore (C.setValuesVec (Vector.fromList [V.Fix 55, V.Fix 66]));
             k (case v of V.Fix n => V.Fix (n + 1) | _ => v))),
          V.Proc0 (fn k =>
            let
              val _ = C.setValuesVec (Vector.fromList [V.Fix 1, V.Fix 2])
            in
              C.raiseContinuable (V.Fix 41, fn res =>
                (exnAfterMv := C.getValuesList (C.setValuesVec (Vector.fromList [res, V.Fix 43]));
                 k res))
            end),
          fn _ => ()
        )
      val () = check ("with-exception-handler + raise-continuable preserves MV",
        case !exnAfterMv of
          [V.Fix 42, V.Fix 43] => true
        | _ => false)

      (* Iterative delay-force across 20,000 chained promises *)
      fun mkChain 0 = V.Promise (ref (V.PromiseDone (V.Fix 777)))
        | mkChain k =
            V.Promise (ref (V.PromiseLazy (V.Proc0 (fn kc => kc (mkChain (k - 1))))))
      val prom = mkChain 20000
      val forced = ref V.Void
      val () = C.forcePromiseCps (prom, fn v => forced := v)
      val () = check ("iterative delay-force 20000 steps = 777",
        case !forced of V.Fix 777 => true | _ => false)
    in
      ()
    end

  (* ---- 5. ScmRecords, ScmPorts, ScmBytevec, ScmHashtab, ScmEnums ---- *)

  fun testSubsystems () =
    let
      (* Records: inheritance, sealed, opaque, nongenerative UID *)
      val ptRtd =
        case R.makeRtd {name = "point", parent = NONE, uid = SOME "test:point-v1",
                        sealed = false, opaque = false,
                        fields = Vector.fromList [("x", false), ("y", true)]} of
          R.RecOk r => r
        | R.RecErr m => raise Fail m
      val ptRtdDup =
        case R.makeRtd {name = "point", parent = NONE, uid = SOME "test:point-v1",
                        sealed = false, opaque = false,
                        fields = Vector.fromList [("x", false), ("y", true)]} of
          R.RecOk r => r
        | R.RecErr m => raise Fail m
      val () = check ("nongenerative RTDs with same UID are identical", R.isRtd (ptRtd, ptRtdDup))
      val () = check ("incompatible nongenerative RTD fails",
        case R.makeRtd {name = "point", parent = NONE, uid = SOME "test:point-v1",
                        sealed = true, opaque = false,
                        fields = Vector.fromList [("x", false), ("y", true)]} of
          R.RecErr _ => true
        | R.RecOk _ => false)

      val cPtRtd =
        case R.makeRtd {name = "cpoint", parent = SOME ptRtd, uid = NONE,
                        sealed = true, opaque = true,
                        fields = Vector.fromList [("color", false)]} of
          R.RecOk r => r
        | R.RecErr m => raise Fail m
      val () = check ("cannot inherit from sealed RTD",
        case R.makeRtd {name = "bad", parent = SOME cPtRtd, uid = NONE,
                        sealed = false, opaque = false, fields = Vector.fromList []} of
          R.RecErr _ => true
        | R.RecOk _ => false)
      val cpt =
        case R.makeRecordDirect (cPtRtd, [V.Fix 3, V.Fix 4, V.internSym "red"]) of
          R.RecOk r => r
        | R.RecErr m => raise Fail m
      val () = check ("opaque record? is false", not (R.isRecord cpt))
      val () = check ("parent predicate matches child", R.recordPredicate ptRtd cpt)
      val () = check ("parent accessor reads x=3",
        case R.recordAccessor (ptRtd, 0) cpt of R.RecOk (V.Fix 3) => true | _ => false)

      (* Ports: UTF-16 BOM + CRLF EOL + error modes + cycle printer *)
      val (outP, getBytes) = P.openBytevectorOutputPort (SOME (P.makeTranscoder (V.CodecUtf8, V.EolCrlf, V.ErrRaise)))
      val () =
        case P.putString (outP, Array.fromList (Utf8.explode "a\nb\n"), 0, 4) of
          P.PortOk () => ()
        | P.PortErr (_, _, m, _) => raise Fail m
      val bvOut = getBytes ()
      val bvVec =
        case bvOut of
          V.Bytevec (arr, _) => Word8Array.vector arr
        | _ => raise Fail "expected bytevector"
      val () = check ("UTF-8 CRLF output bytes", Byte.bytesToString bvVec = "a\r\nb\r\n")

      val inP = P.openBytevectorInputPort (bvVec, SOME (P.makeTranscoder (V.CodecUtf8, V.EolCrlf, V.ErrRaise)))
      val () = check ("get-line 1 = a",
        case P.getLine inP of P.PortOk (V.Str (arr, _)) => V.strToUtf8 arr = "a" | _ => false)
      val () = check ("get-line 2 = b",
        case P.getLine inP of P.PortOk (V.Str (arr, _)) => V.strToUtf8 arr = "b" | _ => false)
      val () = check ("get-line EOF",
        case P.getLine inP of P.PortOk V.Eof => true | _ => false)

      (* ErrRaise on invalid UTF-8 *)
      val badUtf8 = Word8Vector.fromList [0wxFF, 0wx80]
      val badIn = P.openBytevectorInputPort (badUtf8, SOME (P.makeTranscoder (V.CodecUtf8, V.EolNone, V.ErrRaise)))
      val () = check ("invalid UTF-8 raises &i/o-decoding under ErrRaise",
        case P.getChar badIn of
          P.PortErr (rtd, _, _, _) => R.isRtd (rtd, R.rtdIoDecoding)
        | _ => false)

      (* Cyclic write *)
      val cyc = V.cons (V.internSym "x", V.Nil)
      val () = case cyc of V.Pair (_, cd, _) => cd := cyc | _ => ()
      val () = check ("write formats cycle #0=(x . #0#)", P.formatValue P.ModeWrite cyc = "#0=(x . #0#)")

      (* Bytevectors: IEEE double & arbitrary-width sint *)
      val bv = case B.makeBytevector (16, 0) of B.BvOk x => x | B.BvErr m => raise Fail m
      val () = case B.ieeeDoubleSet (bv, 0, ~3.5, B.EndianBig) of B.BvOk () => () | B.BvErr m => raise Fail m
      val () = check ("ieee-double big-endian round-trip",
        case B.ieeeDoubleRef (bv, 0, B.EndianBig) of B.BvOk r => Real.== (r, ~3.5) | B.BvErr _ => false)
      val () = case B.sintSet (bv, 8, z ~123456, B.EndianLittle, 3) of B.BvOk () => () | B.BvErr m => raise Fail m
      val () = check ("24-bit little-endian sint round-trip",
        case B.sintRef (bv, 8, B.EndianLittle, 3) of B.BvOk z => IntInf.compare (z, IntInf.fromInt ~123456) = EQUAL | B.BvErr _ => false)

      (* Hashtables: GC invariance & string-ci-hash *)
      val ht = H.makeEqHashtable NONE
      val kPair = V.cons (V.Fix 1, V.Fix 2)
      val () = case H.hashtableSet (ht, kPair, V.Fix 99) of H.HtOk () => () | H.HtErr m => raise Fail m
      val () = Runtime.collect ()
      val () = check ("eq-hashtable lookup survives GC",
        case H.hashtableRef (ht, kPair, V.Bool false) of H.HtOk (V.Fix 99) => true | _ => false)
      val () = check ("string-ci-hash matches U+00DF and SS",
        H.stringCiHash (Array.fromList [Char.ord #"F", Char.ord #"u", 0x00DF])
        = H.stringCiHash (Array.fromList [Char.ord #"F", Char.ord #"U", Char.ord #"S", Char.ord #"S"]))

      (* Enums *)
      val eAll = En.makeEnumeration ["red", "green", "blue"]
      val ctor = case En.enumSetConstructor eAll of En.EnumOk f => f | En.EnumErr m => raise Fail m
      val eSub = case ctor ["blue", "red"] of En.EnumOk s => s | En.EnumErr m => raise Fail m
      val () = check ("enum-set->list preserves universe order",
        case En.enumSetToList eSub of En.EnumOk ["red", "blue"] => true | _ => false)

      (* ScmSupport eval stub error check *)
      val () = S.rt_init ()
      val _ = S.rt_interaction_environment ()
      val () = check ("unlinked eval.layer sets errFlag", S.rt_err_flag ())
      val () = S.rt_clear_err ()
      val () = ignore (Pr.callPrimDirect ("+", [V.Fix 10, V.Fix 20]))

      (* fxbit-set? arbitrary non-negative exact integer index *)
      val () = check ("fxbit-set? sign-extends positive fixnum past width",
        case N.fxBitSetP (V.Fix 5, V.Fix 200) of N.NumOk (V.Bool false) => true | _ => false)
      val () = check ("fxbit-set? sign-extends negative fixnum past width",
        case N.fxBitSetP (V.Fix ~1, V.Fix 200) of N.NumOk (V.Bool true) => true | _ => false)
      val () = check ("fxbit-set? sign-extends negative fixnum for Big index",
        case N.fxBitSetP (V.Fix ~5, V.Big (IntInf.<< (IntInf.fromInt 1, 0w80))) of
          N.NumOk (V.Bool true) => true
        | _ => false)
      val () = check ("fxbit-set? rejects negative index",
        case N.fxBitSetP (V.Fix 5, V.Fix ~1) of N.NumErr _ => true | _ => false)

      (* File I/O, OS, and char/env primitives in callPrimDirect *)
      val tmpTxt = V.makeStr ("/tmp/rune_scm_rt_txt_test.txt", false)
      val tmpBin = V.makeStr ("/tmp/rune_scm_rt_bin_test.bin", false)
      val () =
        (let
           val () = C.clearError ()
           val outF = Pr.callPrimDirect ("open-output-file", [tmpTxt])
           val () = check ("open-output-file succeeds", not (S.rt_err_flag ()))
           val () = check ("output-port-open? true before close",
             case Pr.callPrimDirect ("output-port-open?", [outF]) of V.Bool true => true | _ => false)
           val _ = Pr.callPrimDirect ("display", [V.makeStr ("OLDCONTENT", false), outF])
           val _ = Pr.callPrimDirect ("close-output-port", [outF])
           val () = check ("output-port-open? false after close",
             case Pr.callPrimDirect ("output-port-open?", [outF]) of V.Bool false => true | _ => false)
           val () = check ("R6RS openFileOutputPort without no-fail raises &i/o-file-already-exists",
             case P.openFileOutputPort ("/tmp/rune_scm_rt_txt_test.txt", [], V.BufBlock, SOME P.nativeTranscoder) of
               P.PortErr (rtd, _, _, _) => R.isRtd (rtd, R.rtdIoFileAlreadyExists)
             | _ => false)
           val outF2 = Pr.callPrimDirect ("open-output-file", [tmpTxt])
           val () = check ("open-output-file overwrites/truncates existing file", not (S.rt_err_flag ()))
           val _ = Pr.callPrimDirect ("write-char", [V.Char (Char.ord #"Z"), outF2])
           val _ = Pr.callPrimDirect ("close-output-port", [outF2])
           val () = check ("file-exists? true after open-output-file",
             case Pr.callPrimDirect ("file-exists?", [tmpTxt]) of V.Bool true => true | _ => false)
           val inF = Pr.callPrimDirect ("open-input-file", [tmpTxt])
           val () = check ("input-port-open? true before close",
             case Pr.callPrimDirect ("input-port-open?", [inF]) of V.Bool true => true | _ => false)
           val () = check ("char-ready? true on textual file port",
             case Pr.callPrimDirect ("char-ready?", [inF]) of V.Bool true => true | _ => false)
           val () = check ("open-input-file reads truncated Z",
             case Pr.callPrimDirect ("read-char", [inF]) of V.Char c => c = Char.ord #"Z" | _ => false)
           val () = check ("open-input-file sees EOF after Z",
             case Pr.callPrimDirect ("read-char", [inF]) of V.Eof => true | _ => false)
           val _ = Pr.callPrimDirect ("close-input-port", [inF])
           val () = check ("input-port-open? false after close",
             case Pr.callPrimDirect ("input-port-open?", [inF]) of V.Bool false => true | _ => false)

           val savedIn = !P.currentInputPort
           val savedOut = !P.currentOutputPort
           val strIn = P.openStringInputPort "Q"
           val (strOut, getStrOut) = P.openStringOutputPort ()
           val _ = Pr.callPrimDirect ("%set-current-input-port!", [strIn])
           val _ = Pr.callPrimDirect ("%set-current-output-port!", [strOut])
           val ch = Pr.callPrimDirect ("read-char", [])
           val _ = Pr.callPrimDirect ("write-char", [ch])
           val _ = Pr.callPrimDirect ("%set-current-input-port!", [savedIn])
           val _ = Pr.callPrimDirect ("%set-current-output-port!", [savedOut])
           val () = check ("%set-current-input/output-port! redirects I/O", getStrOut () = "Q")

           val tmpTr = V.makeStr ("/tmp/rune_scm_rt_tr_test.txt", false)
           val _ = Pr.callPrimDirect ("%transcript-on", [tmpTr])
           val () = check ("%transcript-on creates file",
             (not (S.rt_err_flag ()))
             andalso (case Pr.callPrimDirect ("file-exists?", [tmpTr]) of V.Bool true => true | _ => false))
           val _ = Pr.callPrimDirect ("%transcript-off", [])
           val _ = Pr.callPrimDirect ("delete-file", [tmpTr])
           val _ = Pr.callPrimDirect ("delete-file", [tmpTxt])
           val () = check ("file-exists? false after delete-file",
             case Pr.callPrimDirect ("file-exists?", [tmpTxt]) of V.Bool false => true | _ => false)

           val outB = Pr.callPrimDirect ("open-binary-output-file", [tmpBin])
           val _ = Pr.callPrimDirect ("write-u8", [V.Fix 42, outB])
           val _ = Pr.callPrimDirect ("close-output-port", [outB])
           val inB = Pr.callPrimDirect ("open-binary-input-file", [tmpBin])
           val () = check ("u8-ready? true on binary file port",
             case Pr.callPrimDirect ("u8-ready?", [inB]) of V.Bool true => true | _ => false)
           val () = check ("peek-u8 reads 42",
             case Pr.callPrimDirect ("peek-u8", [inB]) of V.Fix 42 => true | _ => false)
           val () = check ("read-u8 reads 42",
             case Pr.callPrimDirect ("read-u8", [inB]) of V.Fix 42 => true | _ => false)
           val _ = Pr.callPrimDirect ("close-input-port", [inB])
           val _ = Pr.callPrimDirect ("delete-file", [tmpBin])
         in
           ()
         end)
        handle e =>
          ((OS.FileSys.remove "/tmp/rune_scm_rt_txt_test.txt") handle _ => ();
           (OS.FileSys.remove "/tmp/rune_scm_rt_bin_test.bin") handle _ => ();
           (OS.FileSys.remove "/tmp/rune_scm_rt_tr_test.txt") handle _ => ();
           raise e)

      val () = check ("get-environment-variable missing returns #f",
        case Pr.callPrimDirect ("get-environment-variable", [V.makeStr ("__RUNE_NO_SUCH_ENV_VAR__", false)]) of
          V.Bool false => true
        | _ => false)
      val () = check ("get-environment-variables returns list",
        case V.listToSml (Pr.callPrimDirect ("get-environment-variables", [])) of
          SOME _ => true
        | NONE => false)
      val () = check ("command-line returns non-empty list",
        case V.listToSml (Pr.callPrimDirect ("command-line", [])) of
          SOME (_ :: _) => true
        | _ => false)
      val () = check ("jiffies-per-second positive",
        case Pr.callPrimDirect ("jiffies-per-second", []) of V.Fix n => n > 0 | V.Big _ => true | _ => false)
      val () = check ("current-jiffy succeeds",
        (ignore (Pr.callPrimDirect ("current-jiffy", [])); not (S.rt_err_flag ())))
      val () = check ("current-second succeeds",
        (ignore (Pr.callPrimDirect ("current-second", [])); not (S.rt_err_flag ())))
      val () = check ("char-alphabetic? and char-numeric?",
        (case Pr.callPrimDirect ("char-alphabetic?", [V.Char (Char.ord #"A")]) of V.Bool true => true | _ => false)
        andalso (case Pr.callPrimDirect ("char-numeric?", [V.Char (Char.ord #"7")]) of V.Bool true => true | _ => false))

      (* Zero global retention in objIdBuckets across write/write-shared and eq?/eqv? hashtables *)
      val sharedLeaf = V.cons (V.internSym "a", V.Nil)
      val sharedRoot = V.cons (sharedLeaf, sharedLeaf)
      val () = check ("write-shared formats shared structure with #0= / #0#",
        P.formatValue P.ModeWriteShared sharedRoot = "(#0=(a) . #0#)")
      val idBefore = V.lazyObjId (V.cons (V.Fix 101, V.Fix 102))
      val () =
        let
          val eqHt = H.makeEqHashtable NONE
          val eqvHt = H.makeEqvHashtable NONE
          fun loop i =
            if i >= 100 then ()
            else
              let
                val k = V.cons (V.Fix i, V.Vec (Array.fromList [V.Fix (i + 1)], true))
              in
                ignore (P.formatValue P.ModeWrite k);
                ignore (P.formatValue P.ModeWriteShared k);
                ignore (P.formatValue P.ModeDisplay k);
                ignore (H.hashtableSet (eqHt, k, V.Fix i));
                ignore (H.hashtableRef (eqHt, k, V.Bool false));
                ignore (H.hashtableDelete (eqHt, k));
                ignore (H.hashtableSet (eqvHt, k, V.Fix i));
                loop (i + 1)
              end
        in
          loop 0;
          ignore (H.hashtableClear (eqvHt, NONE))
        end
      val idAfter = V.lazyObjId (V.cons (V.Fix 103, V.Fix 104))
      val () = check ("write/write-shared and hashtables retain zero global objIdBuckets entries",
        idAfter = idBefore + 1)

      (* Regression B46: ScmBytevec.utf32ToString rejects/replaces scalars >= 0x80000000 without 31-bit overflow *)
      val () =
        let
          val bvHi = V.Bytevec (Word8Array.fromList [0wx80, 0wx00, 0wx00, 0wx01], true)
          val bvMax = V.Bytevec (Word8Array.fromList [0wxFF, 0wxFF, 0wxFF, 0wxFF], true)
          val bvEmoji = V.Bytevec (Word8Array.fromList [0wx00, 0wx01, 0wxF6, 0wx00], true)
          fun firstCp (B.BvOk (V.Str (arr, _))) =
                if Array.length arr = 1 then SOME (Array.sub (arr, 0)) else NONE
            | firstCp _ = NONE
        in
          check ("B46 utf32ToString high-bit BE scalar replaced with 0xFFFD",
            firstCp (B.utf32ToString (bvHi, SOME B.EndianBig, true)) = SOME 0xFFFD);
          check ("B46 utf32ToString 0xFFFFFFFF replaced with 0xFFFD",
            firstCp (B.utf32ToString (bvMax, SOME B.EndianBig, true)) = SOME 0xFFFD);
          check ("B46 utf32ToString U+1F600 decodes cleanly",
            firstCp (B.utf32ToString (bvEmoji, SOME B.EndianBig, true)) = SOME 0x1F600)
        end

      (* Regression B58: ScmHashtab FNV-1a 32-bit offset & symmetric RFix hash mask *)
      val () =
        let
          val h1 = H.stringHash (Array.fromList [Char.ord #"a", Char.ord #"b"])
          val h2 = H.symbolHash "ab"
          val eqv = H.makeEqvHashtable NONE
          val kNeg = V.makeComp (V.RFix ~42, V.RFix 1)
          val kPos = V.makeComp (V.RFix 42, V.RFix 1)
          val _ = H.hashtableSet (eqv, kNeg, V.Fix 10)
          val _ = H.hashtableSet (eqv, kPos, V.Fix 20)
        in
          check ("B58 stringHash and symbolHash match 32-bit FNV-1a and are non-negative",
            h1 = h2 andalso h1 >= 0);
          check ("B58 RFix negative complex hash roundtrips in eqv hashtable",
            (case H.hashtableRef (eqv, V.makeComp (V.RFix ~42, V.RFix 1), V.Bool false) of
               H.HtOk (V.Fix 10) => true | _ => false)
            andalso
            (case H.hashtableRef (eqv, V.makeComp (V.RFix 42, V.RFix 1), V.Bool false) of
               H.HtOk (V.Fix 20) => true | _ => false))
        end
    in
      ()
    end

  val tests =
    Test.describe "scm/unit/runtime" [
      Test.it "val-and-lazy-obj-id" testValAndLazyObjId,
      Test.it "numeric-tower-and-branch-cuts" testNumericTower,
      Test.it "numeric-quickcheck" testNumQuickCheck,
      Test.it "cycle-safe-equal" testCycleSafeEqual,
      Test.it "control-and-promises" testControlAndPromises,
      Test.it "records-ports-bytevec-hashtab-enums" testSubsystems
    ]
end

structure ScmRuntimeMain = Main (struct val name = "scm/unit/runtime" val tests = ScmRuntimeTest.tests end)
val () = ScmRuntimeMain.main ()
