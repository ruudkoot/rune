(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg math/group math/lie *)
(* Pillar 3 Milestone P3.M4: KacMoody (H111) & QuantumGrp (H112)
   comprehensive mathematical self-verification, Kac table, Lusztig canonical
   basis, Kashiwara crystal, and exact Quantum Yang-Baxter test suite. *)

structure LieP3M4Test =
struct
  structure Q = Rational
  structure E = MathError
  structure KM = KacMoody
  structure QG = QuantumGrp

  val bdg = LieBudget.strict16MiB
  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  fun zi n = IntInf.fromInt n
  fun zvec xs = Vector.fromList (List.map zi xs)
  fun qvec xs = Vector.fromList (List.map Q.fromInt xs)

  fun showIntInfList xs = "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"
  fun showIntInfVec v = showIntInfList (Vector.foldr op:: [] v)

  fun expectInt (label, actual, expected) =
    Expect.that
      (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
       actual = expected)

  fun expectIntInf (label, actual, expected) =
    Expect.that
      (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
       actual = expected)

  fun expectIntInfVec (label, actual, expected) =
    Expect.that
      (label ^ " (got " ^ showIntInfVec actual ^ ", expected " ^ showIntInfVec expected ^ ")",
       actual = expected)

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn E.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun mkIntMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map zvec rows))

  (* ---- 1. KacMoody (H111) Construction, Classification, Marks, and Roots ---- *)

  fun testKacMoodyClassification () =
    let
      val a2Fin = KM.fromCartan bdg (Cartan.fromNameString "A2")
      val b2Fin = KM.fromCartan bdg (Cartan.fromNameString "B2")
      val a1Aff = KM.affineFromFiniteName bdg "A1"
      val a2Aff = KM.affineFromFiniteName bdg "A2"
      val b2Aff = KM.affineFromFiniteName bdg "B2"
      val g2Aff = KM.affineFromFiniteName bdg "G2"
      val f4Aff = KM.affineFromFiniteName bdg "F4"
      val twA2 = KM.twistedAffine bdg ("A2", 2)
      val twA4 = KM.twistedAffine bdg ("A4", 2)
      val twD4 = KM.twistedAffine bdg ("D4", 3)
      val twE6 = KM.twistedAffine bdg ("E6", 2)
      val hyp23 = KM.fromGCM bdg (mkIntMat [[2, ~3], [~3, 2]])
      val hypA1 = KM.fromGCM bdg (mkIntMat [[2, ~2, 0], [~2, 2, ~1], [0, ~1, 2]])
      val nonSym = KM.fromGCM bdg (mkIntMat [[2, ~1, ~2], [~2, 2, ~1], [~1, ~2, 2]])

      fun checkAffineNull (label : string, km : KM.t) : unit =
        let
          val a = valOf (KM.kacLabelsOpt km)
          val av = valOf (KM.dualKacLabelsOpt km)
          val delta = valOf (KM.nullRootOpt km)
          val cent = valOf (KM.canonicalCentralOpt km)
          val mat = KM.gcm km
          val r = KM.rank km
          (* Verify A * a = 0 *)
          val aaZero =
            let
              fun chk i =
                if i >= r then true
                else
                  let
                    fun dot j acc =
                      if j >= r then acc
                      else dot (j + 1) (IntInf.+ (acc, IntInf.* (IntMat.sub (mat, i, j), Vector.sub (a, j))))
                  in
                    dot 0 z0 = z0 andalso chk (i + 1)
                  end
            in
              chk 0
            end
          (* Verify a^v * A = 0 *)
          val avAZero =
            let
              fun chk j =
                if j >= r then true
                else
                  let
                    fun dot i acc =
                      if i >= r then acc
                      else dot (i + 1) (IntInf.+ (acc, IntInf.* (Vector.sub (av, i), IntMat.sub (mat, i, j))))
                  in
                    dot 0 z0 = z0 andalso chk (j + 1)
                  end
            in
              chk 0
            end
        in
          Expect.that (label ^ ": AffineType", KM.kind km = KM.AffineType);
          Expect.that (label ^ ": symmetrizable", KM.isSymmetrizable km);
          Expect.that (label ^ ": A * a = 0", aaZero);
          Expect.that (label ^ ": a^v * A = 0", avAZero);
          Expect.that (label ^ ": nullRoot = kacLabels", delta = a);
          Expect.that (label ^ ": central = dualKacLabels", cent = av);
          Expect.that (label ^ ": (delta | delta) = 0", KM.innerProduct (km, delta, delta) = Q.zero)
        end
    in
      Expect.that ("A2 FiniteType", KM.kind a2Fin = KM.FiniteType);
      Expect.that ("B2 FiniteType", KM.kind b2Fin = KM.FiniteType);
      Expect.that ("A2 no kacLabels", not (Option.isSome (KM.kacLabelsOpt a2Fin)));
      Expect.that ("A2 no nullRoot", not (Option.isSome (KM.nullRootOpt a2Fin)));
      Expect.that ("B2 symmetrizer", KM.symmetrizerOpt b2Fin = SOME (zvec [2, 1]));

      checkAffineNull ("A1~", a1Aff);
      checkAffineNull ("A2~", a2Aff);
      checkAffineNull ("B2~", b2Aff);
      checkAffineNull ("G2~", g2Aff);
      checkAffineNull ("F4~", f4Aff);
      checkAffineNull ("2A2~", twA2);
      checkAffineNull ("2A4~", twA4);
      checkAffineNull ("3D4~", twD4);
      checkAffineNull ("2E6~", twE6);

      (* Exact Kac marks & dual Kac marks *)
      expectIntInfVec ("A1~ marks", valOf (KM.kacLabelsOpt a1Aff), zvec [1, 1]);
      expectIntInfVec ("A2~ marks", valOf (KM.kacLabelsOpt a2Aff), zvec [1, 1, 1]);
      expectIntInfVec ("B2~ marks", valOf (KM.kacLabelsOpt b2Aff), zvec [1, 1, 2]);
      expectIntInfVec ("B2~ dual marks", valOf (KM.dualKacLabelsOpt b2Aff), zvec [1, 1, 1]);
      expectIntInfVec ("G2~ marks", valOf (KM.kacLabelsOpt g2Aff), zvec [1, 3, 2]);
      expectIntInfVec ("G2~ dual marks", valOf (KM.dualKacLabelsOpt g2Aff), zvec [1, 1, 2]);
      expectIntInfVec ("F4~ marks", valOf (KM.kacLabelsOpt f4Aff), zvec [1, 2, 3, 4, 2]);
      expectIntInfVec ("F4~ dual marks", valOf (KM.dualKacLabelsOpt f4Aff), zvec [1, 2, 3, 2, 1]);
      expectIntInfVec ("2A2~ marks (2,1)", valOf (KM.kacLabelsOpt twA2), zvec [2, 1]);
      expectIntInfVec ("2A2~ dual marks (1,2)", valOf (KM.dualKacLabelsOpt twA2), zvec [1, 2]);
      expectIntInfVec ("2A2~ symmetrizer (1,4)", valOf (KM.symmetrizerOpt twA2), zvec [1, 4]);
      expectIntInfVec ("2A4~ marks (2,2,1)", valOf (KM.kacLabelsOpt twA4), zvec [2, 2, 1]);
      expectIntInfVec ("2A4~ dual marks (1,2,2)", valOf (KM.dualKacLabelsOpt twA4), zvec [1, 2, 2]);
      expectIntInfVec ("3D4~ marks (1,1,2)", valOf (KM.kacLabelsOpt twD4), zvec [1, 1, 2]);
      expectIntInfVec ("3D4~ dual marks (1,3,2)", valOf (KM.dualKacLabelsOpt twD4), zvec [1, 3, 2]);
      expectIntInfVec ("2E6~ marks", valOf (KM.kacLabelsOpt twE6), zvec [1, 2, 3, 2, 1]);
      expectIntInfVec ("2E6~ dual marks", valOf (KM.dualKacLabelsOpt twE6), zvec [1, 2, 3, 4, 2]);

      (* Hyperbolic and non-symmetrizable classification *)
      Expect.that ("hyp23 IndefiniteType", KM.kind hyp23 = KM.IndefiniteType);
      Expect.that ("hyp23 symmetrizable", KM.isSymmetrizable hyp23);
      Expect.that ("hypA1 IndefiniteType", KM.kind hypA1 = KM.IndefiniteType);
      Expect.that ("hypA1 symmetrizable", KM.isSymmetrizable hypA1);
      Expect.that ("nonSym IndefiniteType", KM.kind nonSym = KM.IndefiniteType);
      Expect.that ("nonSym not symmetrizable", not (KM.isSymmetrizable nonSym));
      Expect.that ("nonSym symmetrizerOpt NONE", not (Option.isSome (KM.symmetrizerOpt nonSym)));

      (* Invalid GCM errors *)
      expectMathError ("non-square GCM", E.DimensionMismatch,
        fn () => KM.fromGCM bdg (mkIntMat [[2, ~1, 0], [~1, 2, ~1]]));
      expectMathError ("bad diagonal GCM", E.Domain,
        fn () => KM.fromGCM bdg (mkIntMat [[1, ~1], [~1, 2]]));
      expectMathError ("positive off-diag GCM", E.Domain,
        fn () => KM.fromGCM bdg (mkIntMat [[2, 1], [~1, 2]]));
      expectMathError ("asymmetric zero pattern GCM", E.Domain,
        fn () => KM.fromGCM bdg (mkIntMat [[2, 0], [~1, 2]]));
      expectMathError ("innerProduct on non-symmetrizable", E.Domain,
        fn () => KM.innerProduct (nonSym, zvec [1, 0, 0], zvec [0, 1, 0]))
    end

  (* ---- 2. KacMoody Real/Imaginary Roots & Peterson / Berman-Moody Multiplicities ---- *)

  fun testKacMoodyRootsAndPeterson () =
    let
      val a1Aff = KM.affineFromFiniteName bdg "A1"
      val a2Aff = KM.affineFromFiniteName bdg "A2"
      val b2Aff = KM.affineFromFiniteName bdg "B2"
      val g2Aff = KM.affineFromFiniteName bdg "G2"
      val twA2 = KM.twistedAffine bdg ("A2", 2)
      val twD4 = KM.twistedAffine bdg ("D4", 3)
      val hyp23 = KM.fromGCM bdg (mkIntMat [[2, ~3], [~3, 2]])
      val nonSym = KM.fromGCM bdg (mkIntMat [[2, ~1, ~2], [~2, 2, ~1], [~1, ~2, 2]])

      fun mustMult (label : string, km : KM.t, v : int list) : IntInf.int =
        case KM.rootMultiplicity bdg (km, zvec v) of
          E.Decided m => m
        | E.Undetermined {reason, ...} => (Expect.that (label ^ " undecided: " ^ reason, false); z0)

      fun scaleIntList (k : int, xs : int list) : int list = List.map (fn x => k * x) xs

      (* Reflection invariance checks on hyp23 *)
      val u = zvec [2, 3]
      val v = zvec [1, 2]
      val s1u = KM.simpleReflection (hyp23, 1, u)
      val s1v = KM.simpleReflection (hyp23, 1, v)
      val () = expectIntInfVec ("s1(s1(u)) = u", KM.simpleReflection (hyp23, 1, s1u), u)
      val () = Expect.that ("(s1 u | s1 v) = (u | v)",
        KM.innerProduct (hyp23, s1u, s1v) = KM.innerProduct (hyp23, u, v))

      (* Real vs imaginary classification *)
      val () = Expect.that ("A1~ (1,0) real", KM.isRealRoot bdg (a1Aff, zvec [1, 0]))
      val () = Expect.that ("A1~ (2,1) real", KM.isRealRoot bdg (a1Aff, zvec [2, 1]))
      val () = Expect.that ("A1~ (-2,-1) real", KM.isRealRoot bdg (a1Aff, zvec [~2, ~1]))
      val () = Expect.that ("A1~ (1,1) imag", KM.isImaginaryRoot bdg (a1Aff, zvec [1, 1]))
      val () = Expect.that ("A1~ (1,1) not real", not (KM.isRealRoot bdg (a1Aff, zvec [1, 1])))
      val () = Expect.that ("A1~ (3,1) not root",
        not (KM.isRealRoot bdg (a1Aff, zvec [3, 1])) andalso not (KM.isImaginaryRoot bdg (a1Aff, zvec [3, 1])))
      val () = Expect.that ("hyp23 (1,3) real", KM.isRealRoot bdg (hyp23, zvec [1, 3]))
      val () = Expect.that ("hyp23 (1,1) imag", KM.isImaginaryRoot bdg (hyp23, zvec [1, 1]))
      val () = Expect.that ("hyp23 (2,5) imag", KM.isImaginaryRoot bdg (hyp23, zvec [2, 5]))
      val () = Expect.that ("hyp23 (1,4) not root",
        not (KM.isRealRoot bdg (hyp23, zvec [1, 4])) andalso not (KM.isImaginaryRoot bdg (hyp23, zvec [1, 4])))
      val () = Expect.that ("nonSym (1,1,1) imag", KM.isImaginaryRoot bdg (nonSym, zvec [1, 1, 1]))

      (* Untwisted affine mult(k * delta) = rank(g)! *)
      val () = List.app (fn k =>
        expectIntInf ("A1~ mult(" ^ Int.toString k ^ "*delta) = 1",
          mustMult ("A1~", a1Aff, scaleIntList (k, [1, 1])), z1)) [1, 2, 3, 4, 5, 6]
      val () = List.app (fn k =>
        expectIntInf ("A2~ mult(" ^ Int.toString k ^ "*delta) = 2",
          mustMult ("A2~", a2Aff, scaleIntList (k, [1, 1, 1])), zi 2)) [1, 2, 3, 4]
      val () = List.app (fn k =>
        expectIntInf ("B2~ mult(" ^ Int.toString k ^ "*delta) = 2",
          mustMult ("B2~", b2Aff, scaleIntList (k, [1, 1, 2])), zi 2)) [1, 2, 3]
      val () = List.app (fn k =>
        expectIntInf ("G2~ mult(" ^ Int.toString k ^ "*delta) = 2",
          mustMult ("G2~", g2Aff, scaleIntList (k, [1, 3, 2])), zi 2)) [1, 2]

      (* Twisted affines *)
      val () = List.app (fn k =>
        expectIntInf ("2A2~ mult(" ^ Int.toString k ^ "*delta) = 1",
          mustMult ("2A2~", twA2, scaleIntList (k, [2, 1])), z1)) [1, 2, 3, 4]
      (* 3D4~: dim h_0 = 2 (fixed G2), dim h_1 = 1, dim h_2 = 1 => mult(k*delta) = 1, 1, 2! *)
      val () = expectIntInf ("3D4~ mult(delta) = 1", mustMult ("3D4~", twD4, [1, 1, 2]), z1)
      val () = expectIntInf ("3D4~ mult(2*delta) = 1", mustMult ("3D4~", twD4, [2, 2, 4]), z1)
      val () = expectIntInf ("3D4~ mult(3*delta) = 2", mustMult ("3D4~", twD4, [3, 3, 6]), zi 2)

      (* Hyperbolic [[2,-3],[-3,2]] exact Kac / Fibonacci table multiplicities! *)
      val () = expectIntInf ("hyp23 mult(1,1) = 1", mustMult ("hyp23", hyp23, [1, 1]), z1)
      val () = expectIntInf ("hyp23 mult(2,2) = 1", mustMult ("hyp23", hyp23, [2, 2]), z1)
      val () = expectIntInf ("hyp23 mult(2,3) = 2", mustMult ("hyp23", hyp23, [2, 3]), zi 2)
      val () = expectIntInf ("hyp23 mult(3,3) = 3", mustMult ("hyp23", hyp23, [3, 3]), zi 3)
      val () = expectIntInf ("hyp23 mult(3,4) = 4", mustMult ("hyp23", hyp23, [3, 4]), zi 4)
      val () = expectIntInf ("hyp23 mult(4,4) = 6", mustMult ("hyp23", hyp23, [4, 4]), zi 6)
      val () = expectIntInf ("hyp23 mult(4,5) = 9", mustMult ("hyp23", hyp23, [4, 5]), zi 9)
      val () = expectIntInf ("hyp23 mult(2,5) = mult(1,1) = 1", mustMult ("hyp23", hyp23, [2, 5]), z1)
      val () = expectIntInf ("hyp23 mult(1,3) = 1 (real)", mustMult ("hyp23", hyp23, [1, 3]), z1)
      val () = expectIntInf ("hyp23 mult(1,4) = 0 (non-root)", mustMult ("hyp23", hyp23, [1, 4]), z0)

      (* Non-symmetrizable GCM Serre multiplicity *)
      val () = expectIntInf ("nonSym mult(1,1,1) = 2", mustMult ("nonSym", nonSym, [1, 1, 1]), zi 2)

      (* Enumerations up to height *)
      val () =
        case KM.realRootsUpToHeight bdg (a1Aff, 5) of
          E.Decided rs => expectInt ("A1~ real roots ht <= 5 count = 6", List.length rs, 6)
        | E.Undetermined _ => Expect.that ("A1~ realRootsUpToHeight decided", false)
      val () =
        case KM.imaginaryRootsUpToHeight bdg (a1Aff, 6) of
          E.Decided ims =>
            (expectInt ("A1~ imag roots ht <= 6 count = 3", List.length ims, 3);
             Expect.that ("all A1~ imag mult = 1", List.all (fn r => #multiplicity r = z1) ims))
        | E.Undetermined _ => Expect.that ("A1~ imaginaryRootsUpToHeight decided", false)
      val () =
        case KM.positiveRootsUpToHeight bdg (hyp23, 6) of
          E.Decided pos =>
            let
              fun findMult coords =
                case List.find (fn r => #coords r = zvec coords) pos of
                  SOME r => #multiplicity r
                | NONE => z0
            in
              expectIntInf ("posRoots hyp23 (3,3) mult = 3", findMult [3, 3], zi 3);
              expectIntInf ("posRoots hyp23 (2,3) mult = 2", findMult [2, 3], zi 2);
              expectIntInf ("posRoots hyp23 (1,3) mult = 1", findMult [1, 3], z1)
            end
        | E.Undetermined _ => Expect.that ("hyp23 positiveRootsUpToHeight decided", false)

      (* Budget check: height > maxKmHeight returns Undetermined *)
      val smallBdg = {
        math = #math bdg, maxLieDim = 32, maxRoots = 64, maxWeylOrder = 64,
        maxPbwDegree = 8, maxWeightDim = 64, maxKlLength = 8, maxKmHeight = 4
      }
    in
      case KM.rootMultiplicity smallBdg (hyp23, zvec [3, 3]) of
        E.Undetermined {partial, ...} => expectInt ("budget cap partial = 4", partial, 4)
      | E.Decided _ => Expect.that ("expected Undetermined on height > maxKmHeight", false)
    end

  (* ---- 3. KacMoody Affine Bracket & Jacobi Identity ---- *)

  fun testKacMoodyAffineBracket () =
    let
      val a1Aff = KM.affineFromFiniteName bdg "A1"
      val b2Aff = KM.affineFromFiniteName bdg "B2"
      val twA2 = KM.twistedAffine bdg ("A2", 2)

      fun addAff (x : KM.affine_elt, y : KM.affine_elt) : KM.affine_elt =
        let
          fun addVec (u, v) = Vector.tabulate (Vector.length u, fn i => Q.+ (Vector.sub (u, i), Vector.sub (v, i)))
          fun isZeroV v = Vector.foldl (fn (a, b) => b andalso Q.isZero a) true v
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge ((d1, v1) :: t1, (d2, v2) :: t2) =
                if d1 < d2 then (d1, v1) :: merge (t1, (d2, v2) :: t2)
                else if d1 > d2 then (d2, v2) :: merge ((d1, v1) :: t1, t2)
                else
                  let val s = addVec (v1, v2)
                  in if isZeroV s then merge (t1, t2) else (d1, s) :: merge (t1, t2)
                  end
        in
          {
            finitePart = merge (#finitePart x, #finitePart y),
            centralCoeff = Q.+ (#centralCoeff x, #centralCoeff y),
            derivationCoeff = Q.+ (#derivationCoeff x, #derivationCoeff y)
          }
        end

      fun isZeroAff (x : KM.affine_elt) : bool =
        List.null (#finitePart x) andalso Q.isZero (#centralCoeff x) andalso Q.isZero (#derivationCoeff x)

      fun checkJacobi (label : string, km : KM.t, x : KM.affine_elt, y : KM.affine_elt, z : KM.affine_elt) : unit =
        let
          val t1 = KM.affineBracket bdg (km, x, KM.affineBracket bdg (km, y, z))
          val t2 = KM.affineBracket bdg (km, y, KM.affineBracket bdg (km, z, x))
          val t3 = KM.affineBracket bdg (km, z, KM.affineBracket bdg (km, x, y))
          val sum = addAff (t1, addAff (t2, t3))
        in
          Expect.that (label ^ ": Jacobi identity", isZeroAff sum)
        end

      (* sl_2 basis: e = [1,0,0], f = [0,1,0], h = [0,0,1] *)
      val e1 : KM.affine_elt = {finitePart = [(1, qvec [1, 0, 0])], centralCoeff = Q.zero, derivationCoeff = Q.zero}
      val fm1 : KM.affine_elt = {finitePart = [(~1, qvec [0, 1, 0])], centralCoeff = Q.zero, derivationCoeff = Q.zero}
      val h2 : KM.affine_elt = {finitePart = [(2, qvec [0, 0, 1])], centralCoeff = Q.zero, derivationCoeff = Q.zero}
      val hm2 : KM.affine_elt = {finitePart = [(~2, qvec [0, 0, 1])], centralCoeff = Q.zero, derivationCoeff = Q.zero}
      val dElt = KM.affineDerivation a1Aff
      val cElt = KM.affineCentral a1Aff

      val brEF = KM.affineBracket bdg (a1Aff, e1, fm1)
      val brHH = KM.affineBracket bdg (a1Aff, h2, hm2)
      val brDE = KM.affineBracket bdg (a1Aff, dElt, e1)
      val brCE = KM.affineBracket bdg (a1Aff, cElt, e1)

      val mix1 : KM.affine_elt = {
        finitePart = [(~1, qvec [2, ~1, 1]), (2, qvec [0, 3, ~1])],
        centralCoeff = Q.fromInt 5,
        derivationCoeff = Q.fromInt 2
      }
      val mix2 : KM.affine_elt = {
        finitePart = [(~2, qvec [1, 1, 0]), (1, qvec [~1, 2, 3])],
        centralCoeff = Q.fromInt ~3,
        derivationCoeff = Q.fromInt ~1
      }
      val mix3 : KM.affine_elt = {
        finitePart = [(0, qvec [1, ~2, 1]), (1, qvec [3, 0, ~1])],
        centralCoeff = Q.fromInt 1,
        derivationCoeff = Q.fromInt 4
      }

      (* B2 (dim 10 = 2*4 + 2) mixed loop elements *)
      val b2x : KM.affine_elt = {
        finitePart = [(1, qvec [1, 0, 2, 0, 0, 1, 0, 0, 1, ~1]), (~1, qvec [0, 1, 0, ~1, 1, 0, 0, 0, 0, 2])],
        centralCoeff = Q.zero,
        derivationCoeff = Q.one
      }
      val b2y : KM.affine_elt = {
        finitePart = [(~1, qvec [0, 2, 0, 1, 1, 0, ~1, 0, 0, 1]), (2, qvec [1, ~1, 0, 0, 0, 0, 1, 1, 2, 0])],
        centralCoeff = Q.fromInt 2,
        derivationCoeff = Q.fromInt ~2
      }
      val b2z : KM.affine_elt = {
        finitePart = [(0, qvec [0, 1, ~1, 0, 2, 0, 0, 1, ~1, 1]), (~2, qvec [1, 0, 0, 1, 0, ~1, 1, 0, 0, 0])],
        centralCoeff = Q.fromInt ~1,
        derivationCoeff = Q.fromInt 3
      }
    in
      Expect.that ("A1~ finiteSubalgebraOpt SOME", Option.isSome (KM.finiteSubalgebraOpt bdg a1Aff));
      Expect.that ("B2~ finiteSubalgebraOpt SOME", Option.isSome (KM.finiteSubalgebraOpt bdg b2Aff));
      Expect.that ("2A2~ finiteSubalgebraOpt NONE", not (Option.isSome (KM.finiteSubalgebraOpt bdg twA2)));
      expectMathError ("affineBracket on twisted fails", E.Domain,
        fn () => KM.affineBracket bdg (twA2, KM.affineZero twA2, KM.affineZero twA2));

      (* [e t^1, f t^-1] = h t^0 + c *)
      Expect.that ("[e t^1, f t^-1] finite part = h t^0",
        #finitePart brEF = [(0, qvec [0, 0, 1])]);
      Expect.that ("[e t^1, f t^-1] central coeff = 1", #centralCoeff brEF = Q.one);
      (* [h t^2, h t^-2] = 4 c *)
      Expect.that ("[h t^2, h t^-2] finite part = 0", List.null (#finitePart brHH));
      Expect.that ("[h t^2, h t^-2] central coeff = 4", #centralCoeff brHH = Q.fromInt 4);
      (* [d, e t^1] = e t^1; [c, e t^1] = 0 *)
      Expect.that ("[d, e t^1] = e t^1", #finitePart brDE = [(1, qvec [1, 0, 0])]);
      Expect.that ("[c, e t^1] = 0", isZeroAff brCE);

      (* Skew-symmetry & Jacobi *)
      Expect.that ("A1~ skew-symmetry",
        isZeroAff (addAff (KM.affineBracket bdg (a1Aff, mix1, mix2),
                           KM.affineBracket bdg (a1Aff, mix2, mix1))));
      checkJacobi ("A1~ mixed", a1Aff, mix1, mix2, mix3);
      checkJacobi ("B2~ mixed", b2Aff, b2x, b2y, b2z)
    end

  (* ---- 4. KacMoody Weyl-Kac Character Formula ---- *)

  fun testWeylKacCharacter () =
    let
      val a2Fin = KM.fromCartan bdg (Cartan.fromNameString "A2")
      val a1Aff = KM.affineFromFiniteName bdg "A1"
      val hyp23 = KM.fromGCM bdg (mkIntMat [[2, ~3], [~3, 2]])

      fun lookupMult (wms : KM.weight_mult list, w : int list) : IntInf.int =
        case List.find (fn wm => #weight wm = zvec w) wms of
          SOME wm => #mult wm
        | NONE => z0
    in
      (* Finite A2 adjoint rep L([1, 1]): dim = 8, zero weight [1, 1] has mult = 2 *)
      (case KM.weylKacCharacter bdg (a2Fin, zvec [1, 1], 6) of
         E.Decided wms =>
           let
             val totalDim = List.foldl (fn (wm, acc) => IntInf.+ (acc, #mult wm)) z0 wms
           in
             expectIntInf ("A2 L(1,1) total dim = 8", totalDim, zi 8);
             expectIntInf ("A2 L(1,1) mult([0,0]) = 1", lookupMult (wms, [0, 0]), z1);
             expectIntInf ("A2 L(1,1) mult([1,1]) = 2", lookupMult (wms, [1, 1]), zi 2);
             expectIntInf ("A2 L(1,1) mult([2,2]) = 1", lookupMult (wms, [2, 2]), z1)
           end
       | E.Undetermined _ => Expect.that ("A2 weylKacCharacter decided", false));

      (* Affine A1~ basic representation L(Lambda_0): string function = partition numbers p(n)! *)
      (case KM.weylKacCharacter bdg (a1Aff, zvec [1, 0], 12) of
         E.Decided wms =>
           let
             val expectedPartitions = [(0, 1), (1, 1), (2, 2), (3, 3), (4, 5), (5, 7), (6, 11)]
           in
             List.app (fn (n, pn) =>
               expectIntInf ("A1~ L(Lambda_0) mult(" ^ Int.toString n ^ "*delta) = p(" ^ Int.toString n ^ ")",
                 lookupMult (wms, [n, n]), zi pn)) expectedPartitions;
             (* Also check off-diagonal Kac-Frenkel multiplicities p(k0 - (k1 - k0)^2) *)
             expectIntInf ("A1~ L(Lambda_0) mult([1,0]) = 1", lookupMult (wms, [1, 0]), z1);
             expectIntInf ("A1~ L(Lambda_0) mult([1,2]) = 1", lookupMult (wms, [1, 2]), z1);
             expectIntInf ("A1~ L(Lambda_0) mult([2,0]) = 0", lookupMult (wms, [2, 0]), z0);
             expectIntInf ("A1~ L(Lambda_0) mult([3,2]) = p(2) = 2", lookupMult (wms, [3, 2]), zi 2);
             expectIntInf ("A1~ L(Lambda_0) mult([2,3]) = p(1) = 1", lookupMult (wms, [2, 3]), z1);
             expectIntInf ("A1~ L(Lambda_0) mult([4,2]) = p(0) = 1", lookupMult (wms, [4, 2]), z1);
             expectIntInf ("A1~ L(Lambda_0) mult([4,3]) = p(3) = 3", lookupMult (wms, [4, 3]), zi 3)
           end
       | E.Undetermined _ => Expect.that ("A1~ weylKacCharacter decided", false));

      (* Hyperbolic [[2,-3],[-3,2]] integrable highest-weight module L([1, 0]) *)
      (case KM.weylKacCharacter bdg (hyp23, zvec [1, 0], 6) of
         E.Decided wms =>
           (expectIntInf ("hyp23 L(1,0) mult([0,0]) = 1", lookupMult (wms, [0, 0]), z1);
            expectIntInf ("hyp23 L(1,0) mult([1,0]) = 1", lookupMult (wms, [1, 0]), z1);
            expectIntInf ("hyp23 L(1,0) mult([0,1]) = 0", lookupMult (wms, [0, 1]), z0);
            expectIntInf ("hyp23 L(1,0) mult([1,1]) = 1", lookupMult (wms, [1, 1]), z1);
            expectIntInf ("hyp23 L(1,0) mult([2,2]) >= 1",
              if IntInf.>= (lookupMult (wms, [2, 2]), z1) then z1 else z0, z1))
       | E.Undetermined _ => Expect.that ("hyp23 weylKacCharacter decided", false));

      (* Non-dominant weight raises Domain *)
      expectMathError ("non-dominant weight", E.Domain,
        fn () => KM.weylKacCharacter bdg (a1Aff, zvec [~1, 1], 4))
    end

  (* ---- 5. QuantumGrp (H112): Scalars, Defining Relations, Serre, Braid Automorphisms ---- *)

  fun testQuantumAlgebraAndBraid () =
    let
      val qRing = #ring QG.qFieldCtx
      val qEq = #equal qRing
      val qAdd = #add qRing
      val qSub = #sub qRing
      val qMul = #mul qRing
      val qDiv = #divF QG.qFieldCtx
      val qOne = #one qRing
      val q = QG.qVar
      val qInv = #inv QG.qFieldCtx q

      (* Quantum integers, factorials, Gaussian binomial Pascal identity *)
      val qi2 = QG.qInteger (2, 1)
      val qi3 = QG.qInteger (3, 1)
      val qi2d2 = QG.qInteger (2, 2)
      val () = Expect.that ("[2]_q = q + q^-1", qEq (qi2, qAdd (q, qInv)))
      val () = Expect.that ("[3]_q = q^2 + 1 + q^-2",
        qEq (qi3, qAdd (qMul (q, q), qAdd (qOne, qMul (qInv, qInv)))))
      val () = Expect.that ("[2]_{q^2} = q^2 + q^-2",
        qEq (qi2d2, qAdd (qMul (q, q), qMul (qInv, qInv))))
      val () = Expect.that ("[5 choose 2]_q = [5]! / ([2]! [3]!)",
        qEq (QG.qBinomial (5, 2, 1),
             qDiv (QG.qFactorial (5, 1), qMul (QG.qFactorial (2, 1), QG.qFactorial (3, 1)))))

      (* Helper to verify ALL defining Chevalley-Serre relations of U_q(g) *)
      fun verifyDefiningRelations (label : string, uq : QG.t) : unit =
        let
          val r = QG.rank uq
          val cMat = RootDatum.cartanMatrix (QG.rootDatum uq) (* C_{ij} = <alpha_i, alpha_j^v> *)
          val sym = valOf (Cartan.symmetrizerOpt (RootDatum.cartan (QG.rootDatum uq)))
          val maxS = Vector.foldl (fn (x, a) => if IntInf.> (x, a) then x else a) z1 sym
          val dVec = Vector.map (fn s => IntInf.toInt (IntInf.quot (maxS, s))) sym
          fun qPow e =
            if e = 0 then qOne
            else if e > 0 then RingCtx.pow qRing (q, zi e)
            else RingCtx.pow qRing (qInv, zi (~e))
          fun mul (x, y) = QG.mul bdg (uq, x, y)
          fun powE (x, k) = if k <= 0 then QG.one uq else mul (x, powE (x, k - 1))

          fun chkI i =
            if i > r then ()
            else
              let
                val ei = QG.genE (uq, i)
                val fi = QG.genF (uq, i)
                val ki = QG.genK (uq, i)
                val kiInv = QG.genKInv (uq, i)
                val di = Vector.sub (dVec, i - 1)
                val invDiff = #inv QG.qFieldCtx (qSub (qPow di, qPow (~di)))
              in
                Expect.that (label ^ ": K_" ^ Int.toString i ^ " * K^-1 = 1",
                  QG.equal (uq, mul (ki, kiInv), QG.one uq));
                Expect.that (label ^ ": [E_i, F_i] = (K_i - K_i^-1)/(q_i - q_i^-1)",
                  QG.equal (uq, QG.sub (uq, mul (ei, fi), mul (fi, ei)),
                            QG.scale (uq, invDiff, QG.sub (uq, ki, kiInv))));
                let
                  fun chkJ j =
                    if j > r then ()
                    else
                      let
                        val ej = QG.genE (uq, j)
                        val fj = QG.genF (uq, j)
                        val aij = IntInf.toInt (IntMat.sub (cMat, j - 1, i - 1)) (* a_{ij} = C_{ji} *)
                        val qAij = qPow (di * aij)
                        val qNegAij = qPow (~(di * aij))
                      in
                        Expect.that (label ^ ": K_i E_j = q^{(a_i|a_j)} E_j K_i",
                          QG.equal (uq, mul (ki, ej), QG.scale (uq, qAij, mul (ej, ki))));
                        Expect.that (label ^ ": K_i F_j = q^{-(a_i|a_j)} F_j K_i",
                          QG.equal (uq, mul (ki, fj), QG.scale (uq, qNegAij, mul (fj, ki))));
                        if i <> j then
                          let
                            val m = 1 - aij
                            fun serreSum (xI, xJ) =
                              let
                                fun lp (s, acc) =
                                  if s > m then acc
                                  else
                                    let
                                      val sgn = if s mod 2 = 0 then qOne else #neg qRing qOne
                                      val bin = QG.qBinomial (m, s, di)
                                      val term = mul (mul (powE (xI, m - s), xJ), powE (xI, s))
                                    in
                                      lp (s + 1, QG.add (uq, acc, QG.scale (uq, qMul (sgn, bin), term)))
                                    end
                              in
                                lp (0, QG.zero uq)
                              end
                          in
                            Expect.that (label ^ ": [E_" ^ Int.toString i ^ ", F_" ^ Int.toString j ^ "] = 0",
                              QG.equal (uq, QG.sub (uq, mul (ei, fj), mul (fj, ei)), QG.zero uq));
                            Expect.that (label ^ ": E-Serre (" ^ Int.toString i ^ "," ^ Int.toString j ^ ") = 0",
                              QG.equal (uq, serreSum (ei, ej), QG.zero uq));
                            Expect.that (label ^ ": F-Serre (" ^ Int.toString i ^ "," ^ Int.toString j ^ ") = 0",
                              QG.equal (uq, serreSum (fi, fj), QG.zero uq))
                          end
                        else ();
                        chkJ (j + 1)
                      end
                in
                  chkJ 1
                end;
                chkI (i + 1)
              end
        in
          chkI 1
        end

      val uqA1 = QG.fromName bdg "A1"
      val uqA2 = QG.fromName bdg "A2"
      val uqA2Alt = QG.make bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), SOME (Vector.fromList [2, 1, 2]))
      val uqB2 = QG.fromName bdg "B2"
      val uqA3 = QG.fromName bdg "A3"
      val uqG2 = QG.fromName bdg "G2"

      fun verifyBraidRel (label : string, uq : QG.t, wLeft : int list, wRight : int list) : unit =
        let
          val r = QG.rank uq
          fun applyWord (w, x) =
            List.foldr (fn (i, cur) => QG.braidAuto bdg (uq, i, cur)) x w
          fun gensList i =
            if i > r then []
            else QG.genE (uq, i) :: QG.genF (uq, i) :: QG.genK (uq, i) :: gensList (i + 1)
        in
          List.app (fn g =>
            Expect.that (label ^ ": braid relation on " ^ QG.toString (uq, g),
              QG.equal (uq, applyWord (wLeft, g), applyWord (wRight, g)))) (gensList 1)
        end

      fun verifyBraidInverse (label : string, uq : QG.t) : unit =
        let
          val r = QG.rank uq
          fun chkI i =
            if i > r then ()
            else
              let
                fun chkJ j =
                  if j > r then ()
                  else
                    let
                      val ej = QG.genE (uq, j)
                      val fj = QG.genF (uq, j)
                      val kj = QG.genK (uq, j)
                    in
                      Expect.that (label ^ ": T_i^-1(T_i(E_j)) = E_j",
                        QG.equal (uq, QG.braidAutoInv bdg (uq, i, QG.braidAuto bdg (uq, i, ej)), ej));
                      Expect.that (label ^ ": T_i(T_i^-1(F_j)) = F_j",
                        QG.equal (uq, QG.braidAuto bdg (uq, i, QG.braidAutoInv bdg (uq, i, fj)), fj));
                      Expect.that (label ^ ": T_i^-1(T_i(K_j)) = K_j",
                        QG.equal (uq, QG.braidAutoInv bdg (uq, i, QG.braidAuto bdg (uq, i, kj)), kj));
                      chkJ (j + 1)
                    end
              in
                chkJ 1;
                chkI (i + 1)
              end
        in
          chkI 1
        end

      (* Associativity check on non-trivial PBW elements in B2 *)
      val b2x = QG.add (uqB2, QG.genF (uqB2, 2), QG.genE (uqB2, 1))
      val b2y = QG.add (uqB2, QG.dividedF (uqB2, 1, 1), QG.genK (uqB2, 2))
      val b2z = QG.add (uqB2, QG.genF (uqB2, 1), QG.genE (uqB2, 2))
      val assocL = QG.mul bdg (uqB2, QG.mul bdg (uqB2, b2x, b2y), b2z)
      val assocR = QG.mul bdg (uqB2, b2x, QG.mul bdg (uqB2, b2y, b2z))
    in
      verifyDefiningRelations ("U_q(A1)", uqA1);
      verifyDefiningRelations ("U_q(A2)", uqA2);
      verifyDefiningRelations ("U_q(A2 alt w0)", uqA2Alt);
      verifyDefiningRelations ("U_q(B2)", uqB2);
      verifyDefiningRelations ("U_q(A3)", uqA3);
      verifyDefiningRelations ("U_q(G2)", uqG2);

      Expect.that ("B2 PBW associativity (x*y)*z = x*(y*z)", QG.equal (uqB2, assocL, assocR));

      (* Braid group inverses and braid relations *)
      verifyBraidInverse ("A2", uqA2);
      verifyBraidInverse ("B2", uqB2);
      verifyBraidInverse ("G2", uqG2);
      verifyBraidRel ("A2 T1 T2 T1 = T2 T1 T2", uqA2, [1, 2, 1], [2, 1, 2]);
      verifyBraidRel ("B2 T1 T2 T1 T2 = T2 T1 T2 T1", uqB2, [1, 2, 1, 2], [2, 1, 2, 1]);

      (* Bar involution checks *)
      Expect.that ("B2 bar(bar(F_1)) = F_1",
        QG.equal (uqB2, QG.barInvolution bdg (uqB2, QG.barInvolution bdg (uqB2, QG.dividedF (uqB2, 1, 1))),
                  QG.dividedF (uqB2, 1, 1)));
      Expect.that ("B2 bar(bar(E_2)) = E_2",
        QG.equal (uqB2, QG.barInvolution bdg (uqB2, QG.barInvolution bdg (uqB2, QG.dividedE (uqB2, 2, 1))),
                  QG.dividedE (uqB2, 2, 1)));
      Expect.that ("B2 bar(x*y) = bar(x)*bar(y)",
        QG.equal (uqB2,
                  QG.barInvolution bdg (uqB2, QG.mul bdg (uqB2, b2x, b2y)),
                  QG.mul bdg (uqB2, QG.barInvolution bdg (uqB2, b2x), QG.barInvolution bdg (uqB2, b2y))));

      (* Formatting, accessors, and error handling *)
      Expect.that ("toString zero", QG.toString (uqA2, QG.zero uqA2) = "0");
      Expect.that ("toString one", QG.toString (uqA2, QG.one uqA2) = "1");
      Expect.that ("toString non-empty compound", String.size (QG.toString (uqB2, assocL)) > 0);
      expectInt ("A2 w0Word length = 3", Vector.length (QG.w0Word uqA2), 3);
      expectInt ("B2 w0Word length = 4", Vector.length (QG.w0Word uqB2), 4);
      expectInt ("G2 w0Word length = 6", Vector.length (QG.w0Word uqG2), 6);
      expectMathError ("qInteger d <= 0", E.Domain, fn () => QG.qInteger (2, 0));
      expectMathError ("qFactorial n < 0", E.Domain, fn () => QG.qFactorial (~1, 1));
      expectMathError ("qBinomial d <= 0", E.Domain, fn () => QG.qBinomial (3, 1, 0));
      expectMathError ("genE out of range", E.Domain, fn () => QG.genE (uqA2, 3));
      expectMathError ("genF out of range", E.Domain, fn () => QG.genF (uqA2, 0));
      expectMathError ("invalid w0Word", E.Domain,
        fn () => QG.make bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), SOME (Vector.fromList [1, 1, 2])));
      expectMathError ("non-semisimple extended root datum", E.Domain,
        fn () => QG.make bdg (RootDatum.extended bdg (RootDatum.fromName bdg ("A1", RootDatum.SC), 1), NONE))
    end

  (* ---- 6. Lusztig Canonical Bases in A2, B2, and G2 ---- *)

  fun testCanonicalBases () =
    let
      val uqA2 = QG.fromName bdg "A2"
      val uqB2 = QG.fromName bdg "B2"
      val uqG2 = QG.fromName bdg "G2"
      fun mulA2 (x, y) = QG.mul bdg (uqA2, x, y)
      fun mulB2 (x, y) = QG.mul bdg (uqB2, x, y)

      val f1A2 = QG.genF (uqA2, 1)
      val f2A2 = QG.genF (uqA2, 2)
      val f1SqA2 = QG.dividedF (uqA2, 0, 2)

      fun mustCan (label : string, uq : QG.t, w : int list) : QG.canonical_elt list =
        case QG.canonicalElements bdg (uq, zvec w) of
          E.Decided cs =>
            (List.app (fn ce =>
               Expect.that (label ^ ": bar-invariant", QG.isBarInvariant bdg (uq, #element ce))) cs;
             cs)
        | E.Undetermined {reason, ...} => (Expect.that (label ^ " undecided: " ^ reason, false); [])

      val canA2_11 = mustCan ("A2 (1,1)", uqA2, [1, 1])
      val canA2_21 = mustCan ("A2 (2,1)", uqA2, [2, 1])
      val canA2_22 = mustCan ("A2 (2,2)", uqA2, [2, 2])
      val canB2_11 = mustCan ("B2 (1,1)", uqB2, [1, 1])
      val canB2_12 = mustCan ("B2 (1,2)", uqB2, [1, 2])
      val canB2_22 = mustCan ("B2 (2,2)", uqB2, [2, 2])
      val canG2_11 = mustCan ("G2 (1,1)", uqG2, [1, 1])
      val canG2_21 = mustCan ("G2 (2,1)", uqG2, [2, 1])

      fun containsElt (uq, cs : QG.canonical_elt list, target : QG.elt) : bool =
        List.exists (fn ce => QG.equal (uq, #element ce, target)) cs

      (* Expected exact canonical elements in A2:
         weight (1,1): {F1 F2, F2 F1}
         weight (2,1): {F1^(2) F2, F2 F1^(2)} and F1 * (F2 F1) = F1^(2) F2 + F2 F1^(2)
         weight (2,2): P_{A2}(2,2) = 3 elements *)
      val f1f2A2 = mulA2 (f1A2, f2A2)
      val f2f1A2 = mulA2 (f2A2, f1A2)
      val f1sqf2 = mulA2 (f1SqA2, f2A2)
      val f2f1sq = mulA2 (f2A2, f1SqA2)

      (* Expected exact canonical elements in B2:
         weight (1,1): {F1 F2, F2 F1}
         weight (1,2): 3 elements including F1 F2^(2) and F2^(2) F1 *)
      val f1B2 = QG.genF (uqB2, 1)
      val f2B2 = QG.genF (uqB2, 2)
      val f2SqB2 = QG.dividedF (uqB2, 3, 2)
    in
      expectInt ("A2 (1,1) canonical dim = 2", List.length canA2_11, 2);
      Expect.that ("A2 (1,1) contains F1*F2", containsElt (uqA2, canA2_11, f1f2A2));
      Expect.that ("A2 (1,1) contains F2*F1", containsElt (uqA2, canA2_11, f2f1A2));

      expectInt ("A2 (2,1) canonical dim = 2", List.length canA2_21, 2);
      Expect.that ("A2 (2,1) contains F1^(2)*F2", containsElt (uqA2, canA2_21, f1sqf2));
      Expect.that ("A2 (2,1) contains F2*F1^(2)", containsElt (uqA2, canA2_21, f2f1sq));
      (* Positive structure constant check: F1 * (F2 F1) = 1 * (F1^(2) F2) + 1 * (F2 F1^(2)) *)
      Expect.that ("A2 F1*(F2*F1) = F1^(2)*F2 + F2*F1^(2)",
        QG.equal (uqA2, mulA2 (f1A2, f2f1A2), QG.add (uqA2, f1sqf2, f2f1sq)));

      expectInt ("A2 (2,2) canonical dim = 3", List.length canA2_22, 3);

      expectInt ("B2 (1,1) canonical dim = 2", List.length canB2_11, 2);
      Expect.that ("B2 (1,1) contains F1*F2", containsElt (uqB2, canB2_11, mulB2 (f1B2, f2B2)));
      Expect.that ("B2 (1,1) contains F2*F1", containsElt (uqB2, canB2_11, mulB2 (f2B2, f1B2)));

      expectInt ("B2 (1,2) canonical dim = 3", List.length canB2_12, 3);
      Expect.that ("B2 (1,2) contains F1*F2^(2)", containsElt (uqB2, canB2_12, mulB2 (f1B2, f2SqB2)));
      Expect.that ("B2 (1,2) contains F2^(2)*F1", containsElt (uqB2, canB2_12, mulB2 (f2SqB2, f1B2)));

      expectInt ("B2 (2,2) canonical dim = 4", List.length canB2_22, 4);

      expectInt ("G2 (1,1) canonical dim = 2", List.length canG2_11, 2);
      expectInt ("G2 (2,1) canonical dim = 3", List.length canG2_21, 3)
    end

  (* ---- 7. Highest-Weight Representations, Crystal Bases, R-Matrix & Yang-Baxter ---- *)

  fun testRepsCrystalsAndYangBaxter () =
    let
      val qRing = #ring QG.qFieldCtx
      val qEq = #equal qRing
      val qSub = #sub qRing
      val qMul = #mul qRing
      val qOne = #one qRing
      val qZero = #zero qRing
      val q = QG.qVar
      val qInv = #inv QG.qFieldCtx q

      fun matEq (a : QG.q_scalar MatCtx.mat, b : QG.q_scalar MatCtx.mat) : bool =
        let
          val n = Vector.length a
          fun row i =
            if i >= n then true
            else
              let
                val ra = Vector.sub (a, i)
                val rb = Vector.sub (b, i)
                val c = Vector.length ra
                fun col j = if j >= c then true else qEq (Vector.sub (ra, j), Vector.sub (rb, j)) andalso col (j + 1)
              in
                col 0 andalso row (i + 1)
              end
        in
          n = Vector.length b andalso row 0
        end

      fun matZero n = Vector.tabulate (n, fn _ => Vector.tabulate (n, fn _ => qZero))
      fun matId n = Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then qOne else qZero))
      fun matScale (c, m) = Vector.map (Vector.map (fn x => qMul (c, x))) m
      fun matPow (m, k) = if k <= 0 then matId (Vector.length m) else MatCtx.mul qRing (m, matPow (m, k - 1))

      (* Verify ALL quantized Chevalley-Serre matrix relations on q_rep! *)
      fun verifyRepRelations (label : string, uq : QG.t, rep : QG.q_rep) : unit =
        let
          val r = QG.rank uq
          val d = #dim rep
          val cMat = RootDatum.cartanMatrix (QG.rootDatum uq)
          val sym = valOf (Cartan.symmetrizerOpt (RootDatum.cartan (QG.rootDatum uq)))
          val maxS = Vector.foldl (fn (x, a) => if IntInf.> (x, a) then x else a) z1 sym
          val dVec = Vector.map (fn s => IntInf.toInt (IntInf.quot (maxS, s))) sym
          fun qPow e =
            if e = 0 then qOne
            else if e > 0 then RingCtx.pow qRing (q, zi e)
            else RingCtx.pow qRing (qInv, zi (~e))
          fun invDiag m =
            Vector.tabulate (d, fn i =>
              Vector.tabulate (d, fn j => if i = j then #inv QG.qFieldCtx (Vector.sub (Vector.sub (m, i), i)) else qZero))
          fun chkI i =
            if i >= r then ()
            else
              let
                val ei = Vector.sub (#eMatrices rep, i)
                val fi = Vector.sub (#fMatrices rep, i)
                val ki = Vector.sub (#kMatrices rep, i)
                val kiInv = invDiag ki
                val di = Vector.sub (dVec, i)
                val invDiff = #inv QG.qFieldCtx (qSub (qPow di, qPow (~di)))
              in
                Expect.that (label ^ ": [E_i, F_i] = (K_i - K_i^-1)/(q_i - q_i^-1)",
                  matEq (MatCtx.subMat qRing (MatCtx.mul qRing (ei, fi), MatCtx.mul qRing (fi, ei)),
                         matScale (invDiff, MatCtx.subMat qRing (ki, kiInv))));
                let
                  fun chkJ j =
                    if j >= r then ()
                    else
                      let
                        val ej = Vector.sub (#eMatrices rep, j)
                        val fj = Vector.sub (#fMatrices rep, j)
                        val aij = IntInf.toInt (IntMat.sub (cMat, j, i))
                        val qAij = qPow (di * aij)
                        val qNegAij = qPow (~(di * aij))
                      in
                        Expect.that (label ^ ": K_i E_j = q^{(a_i|a_j)} E_j K_i",
                          matEq (MatCtx.mul qRing (ki, ej), matScale (qAij, MatCtx.mul qRing (ej, ki))));
                        Expect.that (label ^ ": K_i F_j = q^{-(a_i|a_j)} F_j K_i",
                          matEq (MatCtx.mul qRing (ki, fj), matScale (qNegAij, MatCtx.mul qRing (fj, ki))));
                        if i <> j then
                          let
                            val m = 1 - aij
                            fun serreMat (xI, xJ) =
                              let
                                fun lp (s, acc) =
                                  if s > m then acc
                                  else
                                    let
                                      val sgn = if s mod 2 = 0 then qOne else #neg qRing qOne
                                      val bin = QG.qBinomial (m, s, di)
                                      val term = MatCtx.mul qRing (MatCtx.mul qRing (matPow (xI, m - s), xJ), matPow (xI, s))
                                    in
                                      lp (s + 1, MatCtx.add qRing (acc, matScale (qMul (sgn, bin), term)))
                                    end
                              in
                                lp (0, matZero d)
                              end
                          in
                            Expect.that (label ^ ": [E_i, F_j] = 0",
                              matEq (MatCtx.subMat qRing (MatCtx.mul qRing (ei, fj), MatCtx.mul qRing (fj, ei)), matZero d));
                            Expect.that (label ^ ": E-Serre matrix = 0",
                              matEq (serreMat (ei, ej), matZero d));
                            Expect.that (label ^ ": F-Serre matrix = 0",
                              matEq (serreMat (fi, fj), matZero d))
                          end
                        else ();
                        chkJ (j + 1)
                      end
                in
                  chkJ 0
                end;
                chkI (i + 1)
              end
        in
          chkI 0
        end

      (* Verify R * Delta(X) = Delta^op(X) * R for all generators X in {E_i, F_i, K_i}! *)
      fun verifyRIntertwines (label : string, uq : QG.t, rep1 : QG.q_rep, rep2 : QG.q_rep, rMat : QG.q_scalar MatCtx.mat) : unit =
        let
          val r = QG.rank uq
          val d1 = #dim rep1
          val d2 = #dim rep2
          val id1 = matId d1
          val id2 = matId d2
          fun invDiag (d, m) =
            Vector.tabulate (d, fn i =>
              Vector.tabulate (d, fn j => if i = j then #inv QG.qFieldCtx (Vector.sub (Vector.sub (m, i), i)) else qZero))
          fun chk i =
            if i >= r then ()
            else
              let
                val e1 = Vector.sub (#eMatrices rep1, i)
                val e2 = Vector.sub (#eMatrices rep2, i)
                val f1 = Vector.sub (#fMatrices rep1, i)
                val f2 = Vector.sub (#fMatrices rep2, i)
                val k1 = Vector.sub (#kMatrices rep1, i)
                val k2 = Vector.sub (#kMatrices rep2, i)
                val k1Inv = invDiag (d1, k1)
                val k2Inv = invDiag (d2, k2)
                (* Delta(E) = E (x) 1 + K (x) E; Delta^op(E) = 1 (x) E + E (x) K *)
                val delE = MatCtx.add qRing (MatCtx.kronecker qRing (e1, id2), MatCtx.kronecker qRing (k1, e2))
                val opE = MatCtx.add qRing (MatCtx.kronecker qRing (id1, e2), MatCtx.kronecker qRing (e1, k2))
                (* Delta(F) = F (x) K^-1 + 1 (x) F; Delta^op(F) = K^-1 (x) F + F (x) 1 *)
                val delF = MatCtx.add qRing (MatCtx.kronecker qRing (f1, k2Inv), MatCtx.kronecker qRing (id1, f2))
                val opF = MatCtx.add qRing (MatCtx.kronecker qRing (k1Inv, f2), MatCtx.kronecker qRing (f1, id2))
                val delK = MatCtx.kronecker qRing (k1, k2)
              in
                Expect.that (label ^ ": R * Delta(E_i) = Delta^op(E_i) * R",
                  matEq (MatCtx.mul qRing (rMat, delE), MatCtx.mul qRing (opE, rMat)));
                Expect.that (label ^ ": R * Delta(F_i) = Delta^op(F_i) * R",
                  matEq (MatCtx.mul qRing (rMat, delF), MatCtx.mul qRing (opF, rMat)));
                Expect.that (label ^ ": R * Delta(K_i) = Delta(K_i) * R",
                  matEq (MatCtx.mul qRing (rMat, delK), MatCtx.mul qRing (delK, rMat)));
                chk (i + 1)
              end
        in
          chk 0
        end

      (* Verify Kashiwara crystal axioms: f_i(a)=b <=> e_i(b)=a, and phi_i(u) - eps_i(u) = <wt(u), alpha_i^v>! *)
      fun verifyCrystalAxioms (label : string, r : int, cg : QG.crystal_graph, expectedNodes : int) : unit =
        let
          val nodes = #nodes cg
          val n = Vector.length nodes
          fun follow (isF : bool, gen : int, id : int) : int option =
            let
              val edges = if isF then #fEdges (Vector.sub (nodes, id)) else #eEdges (Vector.sub (nodes, id))
            in
              Option.map #2 (List.find (fn (g, _) => g = gen) edges)
            end
          fun stringLen (isF : bool, gen : int, id : int, acc : int) : int =
            case follow (isF, gen, id) of
              NONE => acc
            | SOME nxt => stringLen (isF, gen, nxt, acc + 1)
        in
          expectInt (label ^ ": crystal node count", n, expectedNodes);
          Vector.appi (fn (u, node) =>
            let
              fun chkGen g =
                if g > r then ()
                else
                  let
                    val () =
                      case follow (true, g, u) of
                        NONE => ()
                      | SOME v =>
                          Expect.that (label ^ ": e_i(f_i(u)) = u",
                            follow (false, g, v) = SOME u)
                    val () =
                      case follow (false, g, u) of
                        NONE => ()
                      | SOME v =>
                          Expect.that (label ^ ": f_i(e_i(u)) = u",
                            follow (true, g, v) = SOME u)
                    val phi = stringLen (true, g, u, 0)
                    val eps = stringLen (false, g, u, 0)
                    val wtG = IntInf.toInt (Vector.sub (#weight node, g - 1))
                  in
                    expectInt (label ^ ": phi - eps = <wt, a_i^v>", phi - eps, wtG);
                    chkGen (g + 1)
                  end
            in
              chkGen 1
            end) nodes
        end

      fun mustRep (label, uq, lam) =
        case QG.highestWeightRep bdg (uq, zvec lam) of
          E.Decided rep => rep
        | E.Undetermined {reason, ...} => (Expect.that (label ^ " undecided: " ^ reason, false); raise Fail reason)

      fun mustCrystal (label, uq, lam) =
        case QG.crystalBasis bdg (uq, zvec lam) of
          E.Decided cg => cg
        | E.Undetermined {reason, ...} => (Expect.that (label ^ " undecided: " ^ reason, false); raise Fail reason)

      fun mustR (label, uq, r1, r2) =
        case QG.rMatrix bdg (uq, r1, r2) of
          E.Decided m => m
        | E.Undetermined {reason, ...} => (Expect.that (label ^ " undecided: " ^ reason, false); raise Fail reason)

      val uqA1 = QG.fromName bdg "A1"
      val uqA2 = QG.fromName bdg "A2"
      val uqB2 = QG.fromName bdg "B2"
      val uqG2 = QG.fromName bdg "G2"

      (* Highest-weight representations *)
      val a1V1 = mustRep ("A1 V(1)", uqA1, [1])
      val a1V2 = mustRep ("A1 V(2)", uqA1, [2])
      val a2V10 = mustRep ("A2 V(1,0)", uqA2, [1, 0])
      val a2V01 = mustRep ("A2 V(0,1)", uqA2, [0, 1])
      val a2V11 = mustRep ("A2 V(1,1)", uqA2, [1, 1])
      val b2V10 = mustRep ("B2 V(1,0)", uqB2, [1, 0])
      val b2V01 = mustRep ("B2 V(0,1)", uqB2, [0, 1])
      val b2V02 = mustRep ("B2 V(0,2)", uqB2, [0, 2])
      val g2V10 = mustRep ("G2 V(1,0)", uqG2, [1, 0])

      (* Crystals *)
      val crysA1V2 = mustCrystal ("A1 B(2)", uqA1, [2])
      val crysA2V10 = mustCrystal ("A2 B(1,0)", uqA2, [1, 0])
      val crysA2V11 = mustCrystal ("A2 B(1,1)", uqA2, [1, 1])
      val crysB2V01 = mustCrystal ("B2 B(0,1)", uqB2, [0, 1])

      (* R-matrices *)
      val rA1 = mustR ("A1 R_{2,2}", uqA1, a1V1, a1V1)
      val rA2 = mustR ("A2 R_{3,3}", uqA2, a2V10, a2V10)
      val rB2 = mustR ("B2 R_{4,4}", uqB2, b2V01, b2V01)

      val tinyBdg = {
        math = #math bdg, maxLieDim = 16, maxRoots = 32, maxWeylOrder = 32,
        maxPbwDegree = 2, maxWeightDim = 3, maxKlLength = 4, maxKmHeight = 4
      }
    in
      expectInt ("A1 V(1) dim = 2", #dim a1V1, 2);
      expectInt ("A1 V(2) dim = 3", #dim a1V2, 3);
      expectInt ("A2 V(1,0) dim = 3", #dim a2V10, 3);
      expectInt ("A2 V(0,1) dim = 3", #dim a2V01, 3);
      expectInt ("A2 V(1,1) dim = 8", #dim a2V11, 8);
      expectInt ("B2 V(1,0) dim = 5", #dim b2V10, 5);
      expectInt ("B2 V(0,1) dim = 4", #dim b2V01, 4);
      expectInt ("B2 V(0,2) dim = 10", #dim b2V02, 10);
      expectInt ("G2 V(1,0) dim = 7", #dim g2V10, 7);

      verifyRepRelations ("A1 V(1)", uqA1, a1V1);
      verifyRepRelations ("A1 V(2)", uqA1, a1V2);
      verifyRepRelations ("A2 V(1,0)", uqA2, a2V10);
      verifyRepRelations ("A2 V(1,1)", uqA2, a2V11);
      verifyRepRelations ("B2 V(1,0)", uqB2, b2V10);
      verifyRepRelations ("B2 V(0,1)", uqB2, b2V01);
      verifyRepRelations ("B2 V(0,2)", uqB2, b2V02);
      verifyRepRelations ("G2 V(1,0)", uqG2, g2V10);

      (* Crystal basis axiom verifications *)
      verifyCrystalAxioms ("A1 B(2)", 1, crysA1V2, 3);
      verifyCrystalAxioms ("A2 B(1,0)", 2, crysA2V10, 3);
      verifyCrystalAxioms ("A2 B(1,1)", 2, crysA2V11, 8);
      verifyCrystalAxioms ("B2 B(0,1)", 2, crysB2V01, 4);

      (* Universal R-matrix intertwining R * Delta(X) = Delta^op(X) * R *)
      verifyRIntertwines ("A1 R_{2,2}", uqA1, a1V1, a1V1, rA1);
      verifyRIntertwines ("A2 R_{3,3}", uqA2, a2V10, a2V10, rA2);
      verifyRIntertwines ("B2 R_{4,4}", uqB2, b2V01, b2V01, rB2);

      (* Exact Quantum Yang-Baxter Equation R12 R13 R23 = R23 R13 R12 over Q(q)! *)
      Expect.that ("U_q(sl_2) QYBE on V(1)^3 (8x8)", QG.checkYangBaxter bdg (uqA1, a1V1, a1V1, a1V1));
      Expect.that ("U_q(sl_2) mixed QYBE on V(1)(x)V(2)(x)V(1) (12x12)",
        QG.checkYangBaxter bdg (uqA1, a1V1, a1V2, a1V1));
      Expect.that ("U_q(sl_3) QYBE on V(1,0)^3 (27x27)", QG.checkYangBaxter bdg (uqA2, a2V10, a2V10, a2V10));
      Expect.that ("U_q(sl_3) mixed QYBE on V(1,0)(x)V(0,1)(x)V(1,0) (27x27)",
        QG.checkYangBaxter bdg (uqA2, a2V10, a2V01, a2V10));
      Expect.that ("U_q(sp_4) non-simply-laced QYBE on V(0,1)^3 (64x64)",
        QG.checkYangBaxter bdg (uqB2, b2V01, b2V01, b2V01));

      (* Budget Undetermined and Domain error checks *)
      (case QG.highestWeightRep tinyBdg (uqA2, zvec [1, 1]) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("expected Undetermined on tiny maxWeightDim", false));
      (case QG.canonicalElements tinyBdg (uqA2, zvec [2, 2]) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("expected Undetermined on tiny maxPbwDegree", false));
      (case QG.rMatrix tinyBdg (uqA1, a1V1, a1V1) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("expected Undetermined on tiny rMatrix budget", false));
      expectMathError ("non-dominant lambda in highestWeightRep", E.Domain,
        fn () => QG.highestWeightRep bdg (uqA2, zvec [~1, 2]))
    end

  val tests =
    Test.describe "math/lie/p3_m4_km_qea"
      [Test.it "kac-moody-classification-marks" testKacMoodyClassification,
       Test.it "kac-moody-roots-peterson-serre" testKacMoodyRootsAndPeterson,
       Test.it "kac-moody-affine-bracket-jacobi" testKacMoodyAffineBracket,
       Test.it "kac-moody-weyl-kac-character" testWeylKacCharacter,
       Test.it "quantum-grp-relations-pbw-braid" testQuantumAlgebraAndBraid,
       Test.it "quantum-grp-canonical-bases" testCanonicalBases,
       Test.it "quantum-grp-reps-crystals-rmatrix-qybe" testRepsCrystalsAndYangBaxter]
end

structure LieP3M4TestMain =
  Main (struct val name = "math/lie/p3_m4_km_qea" val tests = LieP3M4Test.tests end)
val () = LieP3M4TestMain.main ()
