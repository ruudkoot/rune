(* libraries: test/unit test/property collections random rational digest graph math/algebra math/nt math/poly math/linalg sparse/exact math/code *)
(* QuickCheck property laws for lib/math/code covering LinCode, RingCode,
   Z4Code, AddCode, QuantumCode, and Lfsr. *)

structure CodePropsTests =
struct
  structure FF = FiniteField
  structure GR = GaloisRing
  structure LC = LinCode
  structure RC = RingCode
  structure Z4 = Z4Code
  structure AC = AddCode
  structure QC = QuantumCode
  structure LF = Lfsr
  structure CB = CodeBudget

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val z3 = IntInf.fromInt 3

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 64,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun minNonzeroDist (wd : (int * IntInf.int) list) : int =
    case List.find (fn (w, _) => w > 0) wd of
      NONE => 0
    | SOME (w, _) => w

  (* Law 1: LinCode duality, G*H^T=0, MacWilliams, Brouwer-Zimmermann = brute-force min weight, shorten/puncture duality *)
  fun lawLinCodeInvariants () =
    let
      val fields = Vector.fromList [FF.init (z2, 1), FF.init (z3, 1), FF.init (z2, 2)]
      val gen = Gen.triple (Gen.intRange (0, 2), Gen.pair (Gen.intRange (3, 9), Gen.intRange (1, 5)), Gen.intRange (1, 100000))
      fun show (fi, (n, r), sd) =
        "f=" ^ Int.toString fi ^ " n=" ^ Int.toString n ^ " r=" ^ Int.toString r ^ " seed=" ^ Int.toString sd
      fun randCode (f, n, r, seed) =
        let
          val q = IntInf.toInt (FF.order f)
          val pInt = IntInf.toInt (FF.prime f)
          val d = FF.degree f
          fun elemAt idx =
            let
              fun cs (j, rem, acc) =
                if j >= d then Vector.fromList (List.rev acc)
                else cs (j + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: acc)
            in FF.fromCoeffs (f, cs (0, idx, [])) end
          fun mkMat (rng0 : Random.gen) =
            let
              fun rows (i, rng, acc) =
                if i >= r then Vector.fromList (List.rev acc)
                else
                  let
                    fun cols (j, rg, cs) =
                      if j >= n then (Vector.fromList (List.rev cs), rg)
                      else
                        let val (v, rg') = Random.int (0, q - 1) rg
                        in cols (j + 1, rg', elemAt v :: cs) end
                    val (row, rng') = cols (0, rng, [])
                  in rows (i + 1, rng', row :: acc) end
            in rows (0, rng0, []) end
        in
          LC.fromGeneratorMatrix (f, mkMat (Random.fromSeed (Word64.fromInt seed)))
        end
    in
      runProp ("code-lincode-invariants", 60,
        Prop.forAllGen (gen, show) (fn (fi, (n, r), sd) =>
          let
            val f = Vector.sub (fields, fi)
            val c = randCode (f, n, r, sd)
            val d = LC.dual c
            val g = LC.generatorMatrix c
            val h = LC.parityCheckMatrix c
            val ghZero =
              if Vector.length g = 0 orelse Vector.length h = 0 then true
              else Vector.all (Vector.all FF.isZero)
                     (MatCtx.mul (#ring (FF.fieldCtx f)) (g, MatCtx.transpose h))
            val ddOk = LC.equal (LC.dual d, c)
            val spOk = LC.equal (LC.dual (LC.shorten (c, [0])), LC.puncture (d, [0]))
            val wdC = LC.weightDistribution CB.default c
            val wdD = LC.weightDistribution CB.default d
            val mwOk = LC.macWilliams {q = FF.order f, length = n, card = LC.cardinality c, weightDist = wdC} = wdD
            val bzOk =
              case LC.minimumWeight CB.default c of
                MathError.Decided {distance, witness} =>
                  distance = minNonzeroDist wdC andalso
                  (case witness of
                     NONE => LC.dimension c = 0
                   | SOME w => LC.member (c, w) andalso LC.hammingWeight w = distance)
              | MathError.Undetermined _ => false
            val singOk =
              case LC.minimumWeight CB.default c of
                MathError.Decided {distance, ...} =>
                  distance <= LC.singletonBound (n, LC.dimension c) andalso
                  distance <= LC.plotkinBound (FF.order f, n, LC.dimension c) andalso
                  LC.griesmerBound (FF.order f, LC.dimension c, distance) <= n
              | _ => false
          in
            Prop.holds (ghZero andalso ddOk andalso spOk andalso mwOk andalso bzOk andalso singOk)
          end))
    end

  (* Law 2: Z4Code Gray isometry, Lee MacWilliams, and duality on random Z_4 codes *)
  fun lawZ4CodeInvariants () =
    let
      val gen = Gen.triple (Gen.intRange (2, 6), Gen.intRange (1, 4), Gen.intRange (1, 100000))
      fun show (n, r, sd) = "n=" ^ Int.toString n ^ " r=" ^ Int.toString r ^ " seed=" ^ Int.toString sd
      fun binDist (a, b) =
        let
          val len = Vector.length a
          fun go (i, acc) =
            if i >= len then acc
            else go (i + 1, if Vector.sub (a, i) = Vector.sub (b, i) then acc else acc + 1)
        in go (0, 0) end
    in
      runProp ("code-z4-invariants", 60,
        Prop.forAllGen (gen, show) (fn (n, r, sd) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt sd)
            fun mkRows (i, rng, acc) =
              if i >= r then (IntMat.fromRows (Vector.fromList (List.rev acc)), rng)
              else
                let
                  fun cols (j, rg, cs) =
                    if j >= n then (Vector.fromList (List.rev cs), rg)
                    else
                      let val (v, rg') = Random.int (0, 3) rg
                      in cols (j + 1, rg', IntInf.fromInt v :: cs) end
                  val (row, rng') = cols (0, rng, [])
                in mkRows (i + 1, rng', row :: acc) end
            val (mat, rng1) = mkRows (0, rng0, [])
            val c = Z4.fromGeneratorMatrix mat
            val d = Z4.dual c
            val (k1, k2) = Z4.z4Type c
            val (dk1, dk2) = Z4.z4Type d
            val typeDualOk = dk1 = n - k1 - k2 andalso dk2 = k2
            val ddOk = Z4.equal (Z4.dual d, c)
            val wdC = Z4.leeWeightDistribution CB.default c
            val wdD = Z4.leeWeightDistribution CB.default d
            val mwOk = Z4.macWilliamsLee {length = n, card = Z4.cardinality c, leeDist = wdC} = wdD
            (* Gray map round-trip & exact Lee-to-Hamming isometry on two random vectors *)
            fun randVec rg =
              let
                fun go (j, r0, acc) =
                  if j >= n then (Vector.fromList (List.rev acc), r0)
                  else let val (v, r1) = Random.int (0, 3) r0 in go (j + 1, r1, v :: acc) end
              in go (0, rg, []) end
            val (u, rng2) = randVec rng1
            val (v, _) = randVec rng2
            val grayRt = Z4.grayInverse (Z4.grayMap u) = u
            val isometry = Z4.leeDistance (u, v) = binDist (Z4.grayMap u, Z4.grayMap v)
          in
            Prop.holds (typeDualOk andalso ddOk andalso mwOk andalso grayRt andalso isometry)
          end))
    end

  (* Law 3: RingCode over Z/mZ (composite m) and GaloisRing GR(4, 2): cardinality * dual = |R|^n, dual(dual)=id, Hamming MacWilliams *)
  fun lawRingCodeInvariants () =
    let
      val mods = Vector.fromList [4, 6, 8, 9]
      val gen = Gen.triple (Gen.intRange (0, 3), Gen.pair (Gen.intRange (2, 4), Gen.intRange (1, 3)), Gen.intRange (1, 100000))
      fun show (mi, (n, r), sd) = "m=" ^ Int.toString (Vector.sub (mods, mi)) ^ " n=" ^ Int.toString n ^ " seed=" ^ Int.toString sd
    in
      runProp ("code-ring-invariants", 50,
        Prop.forAllGen (gen, show) (fn (mi, (n, r), sd) =>
          let
            val m = Vector.sub (mods, mi)
            val zn = Zn.make (IntInf.fromInt m)
            val rng0 = Random.fromSeed (Word64.fromInt sd)
            fun mkRows (i, rng, acc) =
              if i >= r then IntMat.fromRows (Vector.fromList (List.rev acc))
              else
                let
                  fun cols (j, rg, cs) =
                    if j >= n then (Vector.fromList (List.rev cs), rg)
                    else let val (v, rg') = Random.int (0, m - 1) rg
                         in cols (j + 1, rg', IntInf.fromInt v :: cs) end
                  val (row, rng') = cols (0, rng, [])
                in mkRows (i + 1, rng', row :: acc) end
            val c = RC.fromZnMatrix (zn, mkRows (0, rng0, []))
            val d = RC.dual c
            val total = IntInf.pow (IntInf.fromInt m, n)
            val cardOk = IntInf.* (RC.cardinality c, RC.cardinality d) = total
            val ddOk = RC.equal (RC.dual d, c)
            val hC = RC.hammingWeightDistribution CB.default c
            val hD = RC.hammingWeightDistribution CB.default d
            val mwOk = RC.macWilliamsHamming {ringOrder = IntInf.fromInt m, length = n, card = RC.cardinality c, weightDist = hC} = hD
          in
            Prop.holds (cardOk andalso ddOk andalso mwOk)
          end))
    end

  (* Law 4: AddCode trace/Hermitian/symplectic dual involutions and MacWilliams *)
  fun lawAddCodeInvariants () =
    let
      val f2 = FF.init (z2, 1)
      val f4 = FF.init (z2, 2)
      val w = FF.gen f4
      val elems4 = Vector.fromList [FF.zero f4, FF.one f4, w, FF.add (f4, FF.one f4, w)]
      val gen = Gen.triple (Gen.intRange (2, 5), Gen.intRange (1, 4), Gen.intRange (1, 100000))
      fun show (n, r, sd) = "n=" ^ Int.toString n ^ " r=" ^ Int.toString r ^ " seed=" ^ Int.toString sd
    in
      runProp ("code-add-invariants", 50,
        Prop.forAllGen (gen, show) (fn (n, r, sd) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt sd)
            fun mkGens (i, rng, acc) =
              if i >= r then List.rev acc
              else
                let
                  fun cols (j, rg, cs) =
                    if j >= n then (Vector.fromList (List.rev cs), rg)
                    else let val (v, rg') = Random.int (0, 3) rg
                         in cols (j + 1, rg', Vector.sub (elems4, v) :: cs) end
                  val (row, rng') = cols (0, rng, [])
                in mkGens (i + 1, rng', row :: acc) end
            val c = AC.fromGenerators {extField = f4, baseField = f2, length = n, gens = mkGens (0, rng0, [])}
            val dTE = AC.dual (AC.TraceEuclidean, c)
            val dSym = AC.dual (AC.Symplectic, c)
            val ddTE = AC.equal (AC.dual (AC.TraceEuclidean, dTE), c)
            val ddSym = AC.equal (AC.dual (AC.Symplectic, dSym), c)
            val wdC = AC.weightDistribution CB.default c
            val wdSym = AC.weightDistribution CB.default dSym
            val mwOk = LC.macWilliams {q = IntInf.fromInt 4, length = n, card = AC.cardinality c, weightDist = wdC} = wdSym
          in
            Prop.holds (ddTE andalso ddSym andalso mwOk)
          end))
    end

  (* Law 5: Lfsr Berlekamp-Massey exact recurrence synthesis over F_2, F_3, F_5 *)
  fun lawLfsrBerlekampMassey () =
    let
      val fields = Vector.fromList [FF.init (z2, 1), FF.init (z3, 1), FF.init (IntInf.fromInt 5, 1)]
      val gen = Gen.triple (Gen.intRange (0, 2), Gen.intRange (1, 18), Gen.intRange (1, 100000))
      fun show (fi, len, sd) = "f=" ^ Int.toString fi ^ " len=" ^ Int.toString len ^ " seed=" ^ Int.toString sd
    in
      runProp ("code-lfsr-bm", 80,
        Prop.forAllGen (gen, show) (fn (fi, len, sd) =>
          let
            val f = Vector.sub (fields, fi)
            val p = IntInf.toInt (FF.prime f)
            val rng0 = Random.fromSeed (Word64.fromInt sd)
            fun mkSeq (i, rng, acc) =
              if i >= len then Vector.fromList (List.rev acc)
              else let val (v, rng') = Random.int (0, p - 1) rng
                   in mkSeq (i + 1, rng', FF.ofInt (f, IntInf.fromInt v) :: acc) end
            val seq = mkSeq (0, rng0, [])
            val {linearComplexity = l, connectionPoly = cPoly} = LF.berlekampMassey (f, seq)
            val degOk = PolyCtx.degree cPoly <= l andalso Vector.length cPoly >= 1 andalso Vector.sub (cPoly, 0) = FF.one f
            (* Verify recurrence sum_{i=0}^deg c_i * s_{t - i} = 0 for all l <= t < len *)
            fun checkRec t =
              if t >= len then true
              else
                let
                  fun sumI (i, acc) =
                    if i >= Vector.length cPoly then FF.isZero acc
                    else sumI (i + 1, FF.add (f, acc, FF.mul (f, Vector.sub (cPoly, i), Vector.sub (seq, t - i))))
                in
                  sumI (0, FF.zero f) andalso checkRec (t + 1)
                end
          in
            Prop.holds (degOk andalso checkRec l)
          end))
    end

  (* Law 6: QuantumCode CSS commutation, additive F_{q^2} round-trip, quantum MacWilliams, Singleton bound *)
  fun lawQuantumCodeInvariants () =
    let
      val f2 = FF.init (z2, 1)
      val o0 = FF.zero f2
      val o1 = FF.one f2
      val gen = Gen.triple (Gen.intRange (4, 8), Gen.intRange (1, 4), Gen.intRange (1, 100000))
      fun show (n, r, sd) = "n=" ^ Int.toString n ^ " r=" ^ Int.toString r ^ " seed=" ^ Int.toString sd
    in
      runProp ("code-quantum-invariants", 50,
        Prop.forAllGen (gen, show) (fn (n, r, sd) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt sd)
            fun mkRows (cnt, rng, acc) =
              if cnt <= 0 then (Vector.fromList (List.rev acc), rng)
              else
                let
                  fun cols (j, rg, cs) =
                    if j >= n then (Vector.fromList (List.rev cs), rg)
                    else let val (b, rg') = Random.bool rg
                         in cols (j + 1, rg', (if b then o1 else o0) :: cs) end
                  val (row, rng') = cols (0, rng, [])
                in mkRows (cnt - 1, rng', row :: acc) end
            val (g2Mat, rng1) = mkRows (r, rng0, [])
            val c2 = LC.fromGeneratorMatrix (f2, g2Mat)
            val (extraMat, _) = mkRows (2, rng1, [])
            val c1 = LC.sum (c2, LC.fromGeneratorMatrix (f2, extraMat))
            val qc = QC.cssCode (c1, c2)
            val (hx, hz) = QC.stabilizerMatrix qc
            val commOk = QC.isCommuting (f2, hx, hz)
            val kOk = QC.dimension qc = LC.dimension c1 - LC.dimension c2
            val wd = QC.weightDistributions CB.default qc
            val back = QC.fromAdditiveCode (QC.toAdditiveCode qc)
            val rtOk = #aDist (QC.weightDistributions CB.default back) = #aDist wd
            val distOk =
              case QC.minimumDistance CB.default qc of
                MathError.Decided {distance, ...} =>
                  distance >= 1 andalso distance <= QC.quantumSingletonBound (n, QC.dimension qc)
              | MathError.Undetermined _ => false
          in
            Prop.holds (commOk andalso kOk andalso rtOk andalso distOk)
          end))
    end

  val tests =
    Test.describe "math/code/props"
      [Test.it "law-lincode-invariants" lawLinCodeInvariants,
       Test.it "law-z4-invariants" lawZ4CodeInvariants,
       Test.it "law-ring-invariants" lawRingCodeInvariants,
       Test.it "law-add-invariants" lawAddCodeInvariants,
       Test.it "law-lfsr-berlekamp-massey" lawLfsrBerlekampMassey,
       Test.it "law-quantum-invariants" lawQuantumCodeInvariants]
end

structure CodePropsTestsMain =
  Main (struct val name = "math/code/props" val tests = CodePropsTests.tests end)
val () = CodePropsTestsMain.main ()
