(* libraries: test/unit test/property rational math/algebra math/nt math/poly math/linalg math/ncalg math/nf math/csa *)
(* QuickCheck property laws for lib/math/csa:
   1. AssocAlg associativity (x*y)*z = x*(y*z) and dim(center) <= dim(A).
   2. CsAlg trace linearity, reduced norm multiplicativity nrd(a*b) = nrd(a)*nrd(b), and a*inv(a) = 1.
   3. CsAlg charPoly Cayley-Hamilton P_a(a) = 0.
   4. CsAlg Hilbert reciprocity sum_v inv_v(A) === 0 (mod 1). *)
structure CsaPropsTests =
struct
  structure R = Rational

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 12
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intPolyDesc (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  fun ratMat (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map R.fromInt r)) rows))

  fun modPos (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, p) in
      if IntInf.< (r, z 0) then IntInf.+ (r, p) else r
    end

  fun assocEltEq (al : AssocAlg.t, x : AssocAlg.elt, y : AssocAlg.elt) : bool =
    let
      val p = AssocAlg.char al
      val vx = AssocAlg.toCoords x
      val vy = AssocAlg.toCoords y
      val d = AssocAlg.dim al
    in
      if Vector.length vx <> d orelse Vector.length vy <> d then false
      else if p = z 0 then vx = vy
      else
        let
          fun ratMod (r : R.t) : IntInf.int =
            let
              val num = modPos (R.num r, p)
              val den = modPos (R.den r, p)
              fun invP a = IntInf.pow (a, IntInf.toInt (IntInf.- (p, z 2)))
            in
              if den = z 1 then num else modPos (IntInf.* (num, invP den), p)
            end
          fun go i =
            if i >= d then true
            else if ratMod (Vector.sub (vx, i)) = ratMod (Vector.sub (vy, i)) then go (i + 1)
            else false
        in
          go 0
        end
    end

  (* Build finite associative algebras once *)
  val assocAlgs : AssocAlg.t vector =
    let
      val s3 =
        let
          val id = Perm.identity 3
          val g1 = Perm.fromImages (Vector.fromList [2, 3, 1])
          val g2 = Perm.fromImages (Vector.fromList [3, 1, 2])
          val s0 = Perm.fromImages (Vector.fromList [2, 1, 3])
          val s1 = Perm.fromImages (Vector.fromList [1, 3, 2])
          val s2 = Perm.fromImages (Vector.fromList [3, 2, 1])
        in
          [id, g1, g2, s0, s1, s2]
        end
      val c3 = [
        Perm.identity 3,
        Perm.fromImages (Vector.fromList [2, 3, 1]),
        Perm.fromImages (Vector.fromList [3, 1, 2])
      ]
      (* Dual numbers Q[x]/(x^2) *)
      val dualAlg = AssocAlg.tableInit (Vector.fromList [
        ratMat [[1, 0], [0, 1]],
        ratMat [[0, 0], [1, 0]]
      ], NONE)
    in
      Vector.fromList [
        AssocAlg.groupAlg (s3, NONE),
        AssocAlg.groupAlg (s3, SOME (z 5)),
        AssocAlg.groupAlg (c3, NONE),
        AssocAlg.groupCenter (s3, NONE),
        dualAlg
      ]
    end

  (* Law 1: AssocAlg associativity (x*y)*z = x*(y*z) and dim(center) <= dim(A) *)
  fun lawAssocAlgAssocAndCenter () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length assocAlgs - 1),
                            Gen.pair (Gen.intRange (1, 10000), Gen.intRange (1, 10000)),
                            Gen.intRange (1, 10000))
      fun show (ai, (sx, sy), sz) =
        "ai=" ^ Int.toString ai ^ " sx=" ^ Int.toString sx ^
        " sy=" ^ Int.toString sy ^ " sz=" ^ Int.toString sz
      fun mkAssocElt (al, seed) =
        let
          val d = AssocAlg.dim al
          val v = Vector.tabulate (d, fn i =>
            R.fromInt (((seed * (i + 5) + i * 29 + 7) mod 9) - 4))
        in
          AssocAlg.fromCoords v
        end
    in
      runProp ("csa-assoc-alg", 60,
        Prop.forAllGen (gen, show) (fn (ai, (sx, sy), sz) =>
          let
            val al = Vector.sub (assocAlgs, ai)
            val x = mkAssocElt (al, sx)
            val y = mkAssocElt (al, sy)
            val zElt = mkAssocElt (al, sz)
            val lhs = AssocAlg.mul (al, AssocAlg.mul (al, x, y), zElt)
            val rhs = AssocAlg.mul (al, x, AssocAlg.mul (al, y, zElt))
            val assocOk = assocEltEq (al, lhs, rhs)
            val distOk = assocEltEq (al,
              AssocAlg.mul (al, x, AssocAlg.add (al, y, zElt)),
              AssocAlg.add (al, AssocAlg.mul (al, x, y), AssocAlg.mul (al, x, zElt)))
            val (cAlg, _) = AssocAlg.center al
            val centerOk = AssocAlg.dim cAlg <= AssocAlg.dim al andalso AssocAlg.isCommutative cAlg
          in
            Prop.holds (assocOk andalso distOk andalso centerOk)
          end))
    end

  (* Pre-init CsAlg instances *)
  val kQ : Nf.t = Nf.init {poly = intPolyDesc [1, 0], prec = 64, partialMaxOrder = false}
  val kSqrt5 : Nf.t = Nf.init {poly = intPolyDesc [1, 0, ~5], prec = 64, partialMaxOrder = false}

  fun nfInt (k : Nf.t, n : int) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const (R.fromInt n))

  val csAlgs : CsAlg.t vector = Vector.fromList [
    CsAlg.initQuaternion {center = kQ, a = nfInt (kQ, ~1), b = nfInt (kQ, ~1), maxOrder = true},
    CsAlg.initQuaternion {center = kQ, a = nfInt (kQ, 2), b = nfInt (kQ, 3), maxOrder = true},
    CsAlg.initQuaternion {center = kQ, a = nfInt (kQ, 1), b = nfInt (kQ, 1), maxOrder = true},
    CsAlg.initQuaternion {center = kSqrt5, a = nfInt (kSqrt5, ~1), b = nfInt (kSqrt5, ~1), maxOrder = true}
  ]

  fun mkCsElt (a : CsAlg.t, seed : int) : CsAlg.elt =
    let
      val dimQ = RatMat.rows (CsAlg.basis a)
      val cs = Vector.tabulate (dimQ, fn i =>
        let
          val num = ((seed * (i + 3) + i * 23 + 11) mod 7) - 3
          val den = ((seed + i * 7) mod 2) + 1
        in
          q (num, den)
        end)
    in
      CsAlg.basisToAlg (a, cs)
    end

  (* Law 2: CsAlg trace linearity, reduced norm multiplicativity, and a * inv(a) = 1 *)
  fun lawCsAlgTraceNormInv () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length csAlgs - 1),
                            Gen.pair (Gen.intRange (1, 10000), Gen.intRange (1, 10000)),
                            Gen.pair (Gen.intRange (~4, 4), Gen.intRange (1, 3)))
      fun show (ai, (sa, sb), (cn, cd)) =
        "ai=" ^ Int.toString ai ^ " sa=" ^ Int.toString sa ^ " sb=" ^ Int.toString sb ^
        " c=" ^ Int.toString cn ^ "/" ^ Int.toString cd
    in
      runProp ("csa-csalg-trace-norm-inv", 50,
        Prop.forAllGen (gen, show) (fn (ai, (sa, sb), (cn, cd)) =>
          let
            val al = Vector.sub (csAlgs, ai)
            val k = CsAlg.centerNf al
            val a = mkCsElt (al, sa)
            val b = mkCsElt (al, sb)
            val cElt = Nf.algToBasis (k, RatPoly.const (q (cn, cd)))
            val cEmb = CsAlg.eltFromNf (al, cElt)
            val trAddOk =
              CsAlg.trace (al, CsAlg.add (al, a, b)) =
              Nf.eltAdd (k, CsAlg.trace (al, a), CsAlg.trace (al, b))
            val trScaleOk =
              CsAlg.trace (al, CsAlg.mul (al, cEmb, a)) =
              Nf.eltMul (k, cElt, CsAlg.trace (al, a))
            val nrdA = CsAlg.norm (al, a)
            val nrdB = CsAlg.norm (al, b)
            val nrdMulOk =
              CsAlg.norm (al, CsAlg.mul (al, a, b)) = Nf.eltMul (k, nrdA, nrdB)
            val invOk =
              if nrdA = Nf.zero k then CsAlg.invOpt (al, a) = NONE
              else
                case CsAlg.invOpt (al, a) of
                  NONE => false
                | SOME aInv =>
                    CsAlg.mul (al, a, aInv) = CsAlg.one al andalso
                    CsAlg.mul (al, aInv, a) = CsAlg.one al
          in
            Prop.holds (trAddOk andalso trScaleOk andalso nrdMulOk andalso invOk)
          end))
    end

  fun evalAlgPoly (al : CsAlg.t, p : Nf.elt PolyCtx.poly, x : CsAlg.elt) : CsAlg.elt =
    let
      val n = Vector.length p
      fun loop (i, acc) =
        if i < 0 then acc
        else
          let val ci = CsAlg.eltFromNf (al, Vector.sub (p, i)) in
            loop (i - 1, CsAlg.add (al, CsAlg.mul (al, acc, x), ci))
          end
    in
      loop (n - 1, CsAlg.zero al)
    end

  (* Law 3: CsAlg charPoly Cayley-Hamilton P_a(a) = 0 *)
  fun lawCsAlgCayleyHamilton () =
    let
      val gen = Gen.pair (Gen.intRange (0, Vector.length csAlgs - 1), Gen.intRange (1, 10000))
      fun show (ai, s) = "ai=" ^ Int.toString ai ^ " seed=" ^ Int.toString s
    in
      runProp ("csa-csalg-cayley-hamilton", 50,
        Prop.forAllGen (gen, show) (fn (ai, s) =>
          let
            val al = Vector.sub (csAlgs, ai)
            val a = mkCsElt (al, s)
            val cp = CsAlg.charPoly (al, a)
            val degOk = Vector.length cp - 1 = CsAlg.degree al
            val evalOk = evalAlgPoly (al, cp, a) = CsAlg.zero al
          in
            Prop.holds (degOk andalso evalOk)
          end))
    end

  (* Law 4: Hilbert reciprocity sum_v inv_v(A) === 0 (mod 1) *)
  fun lawCsAlgHilbertReciprocity () =
    let
      val gen = Gen.pair (Gen.intRange (~9, 9), Gen.intRange (~9, 9))
      fun show (a, b) = "a=" ^ Int.toString a ^ " b=" ^ Int.toString b
      fun checkRecip alg =
        let
          val hf = CsAlg.hasseFinite alg
          val hi = CsAlg.hasseInf alg
          val sumFin = List.foldl (fn ((_, h), acc) => R.+ (acc, h)) R.zero hf
          val sumReal = Vector.foldl (fn (h, acc) => R.+ (acc, h)) R.zero hi
          val total = R.+ (sumFin, sumReal)
          val deg = CsAlg.degree alg
          val gIdx = CsAlg.index (alg, NONE)
        in
          R.isInt total andalso gIdx >= 1 andalso (deg mod gIdx = 0)
        end
    in
      runProp ("csa-hilbert-reciprocity", 25,
        Prop.forAllGen (gen, show) (fn (aRaw, bRaw) =>
          let
            val a = if aRaw = 0 then 1 else aRaw
            val b = if bRaw = 0 then ~1 else bRaw
            val alg = CsAlg.initQuaternion {
              center = kQ,
              a = nfInt (kQ, a),
              b = nfInt (kQ, b),
              maxOrder = true
            }
          in
            Prop.holds (checkRecip alg)
          end))
    end

  (* Law 5: AssocAlg.invol anti-homomorphism & central norm in char 2, char 0, and relative quaternion *)
  val involAlgs : AssocAlg.t vector =
    let
      val mat2NonStd = Vector.fromList [
        ratMat [[1,0,0,0],[0,1,0,0],[0,0,0,0],[0,0,0,0]],
        ratMat [[0,0,1,0],[0,0,0,1],[0,0,0,0],[0,0,0,0]],
        ratMat [[0,0,0,0],[0,0,0,0],[1,0,0,0],[0,1,0,0]],
        ratMat [[0,0,0,0],[0,0,0,0],[0,0,1,0],[0,0,0,1]]
      ]
      val h11 = AssocAlg.tableInit (Vector.fromList [
        ratMat [[1,0,0,0],[0,1,0,0],[0,0,1,0],[0,0,0,1]],
        ratMat [[0,~1,0,0],[1,0,0,0],[0,0,0,~1],[0,0,1,0]],
        ratMat [[0,0,~1,0],[0,0,0,1],[1,0,0,0],[0,~1,0,0]],
        ratMat [[0,0,0,~1],[0,0,~1,0],[0,1,0,0],[1,0,0,0]]
      ], NONE)
      val m2F2 = AssocAlg.tableInit (mat2NonStd, SOME (z 2))
      val sqrt2 = AssocAlg.tableInit (Vector.fromList [
        ratMat [[1,0],[0,1]],
        ratMat [[0,2],[1,0]]
      ], NONE)
    in
      Vector.fromList [h11, m2F2, AssocAlg.tensor (sqrt2, h11)]
    end

  fun lawAssocAlgInvol () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length involAlgs - 1),
                            Gen.intRange (1, 10000),
                            Gen.intRange (1, 10000))
      fun show (ai, sx, sy) =
        "ai=" ^ Int.toString ai ^ " sx=" ^ Int.toString sx ^ " sy=" ^ Int.toString sy
      fun mkElt (al, seed) =
        let
          val d = AssocAlg.dim al
          val p = AssocAlg.char al
          val v = Vector.tabulate (d, fn i =>
            let val raw = (seed * (i + 7) + i * 19 + 3) mod 7 - 3 in
              if p = z 0 then R.fromInt raw
              else R.fromIntInf (modPos (z raw, p))
            end)
        in
          AssocAlg.fromCoords v
        end
    in
      runProp ("csa-assoc-alg-invol", 50,
        Prop.forAllGen (gen, show) (fn (ai, sx, sy) =>
          let
            val al = Vector.sub (involAlgs, ai)
            val x = mkElt (al, sx)
            val y = mkElt (al, sy)
            val ix = AssocAlg.invol (al, x)
            val iy = AssocAlg.invol (al, y)
            val invol2Ok = assocEltEq (al, AssocAlg.invol (al, ix), x)
            val antiHomOk = assocEltEq (al,
              AssocAlg.invol (al, AssocAlg.mul (al, x, y)),
              AssocAlg.mul (al, iy, ix))
            val nrm = AssocAlg.mul (al, x, ix)
            val centralOk = assocEltEq (al, AssocAlg.mul (al, nrm, y), AssocAlg.mul (al, y, nrm))
          in
            Prop.holds (invol2Ok andalso antiHomOk andalso centralOk)
          end))
    end

  val tests =
    Test.describe "math/csa/props"
      [Test.it "law-assoc-alg-assoc-and-center" lawAssocAlgAssocAndCenter,
       Test.it "law-csalg-trace-norm-inv" lawCsAlgTraceNormInv,
       Test.it "law-csalg-cayley-hamilton" lawCsAlgCayleyHamilton,
       Test.it "law-csalg-hilbert-reciprocity" lawCsAlgHilbertReciprocity,
       Test.it "law-assoc-alg-invol" lawAssocAlgInvol]
end

structure CsaPropsTestsMain =
  Main (struct val name = "math/csa/props" val tests = CsaPropsTests.tests end)
val () = CsaPropsTestsMain.main ()
