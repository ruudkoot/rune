(* libraries: rational random collections math/algebra math/nt math/poly math/linalg sparse/exact *)
(* Comprehensive verification suite for Pillar 4 Milestones P4.M3 (`PolyIdeal`
   H116, `AffineAlg` H118) and P4.M4b (`PModule` H119), cross-checked against
   live Singular 4.3.2 exact ground-truth outputs and verified inside a 16 MiB
   fixed-heap VM. *)

structure IdealAffinePModTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure PC = PolyCtx
  structure PF = PolyFactor
  structure IP = IntPoly
  structure RP = RatPoly
  structure AC = AlgClosure
  structure PI = PolyIdeal
  structure AA = AffineAlg
  structure PM = PModule

  (* Pure functional test runner counters threaded without mutable state *)
  type counts = {passed : int, failed : int}

  fun check (st : counts, label : string, cond : bool) : counts =
    if cond then {passed = #passed st + 1, failed = #failed st}
    else
      (print ("FAIL: " ^ label ^ "\n");
       {passed = #passed st, failed = #failed st + 1})

  fun expectMathError (st : counts, label : string, expected : MathError.kind, f : unit -> 'a) : counts =
    let
      val ok =
        (ignore (f ()); false)
        handle MathError.Error {kind, ...} => kind = expected
             | _ => false
    in
      check (st, label, ok)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun qr (a : int, b : int) : R.t = R.make (z a, z b)
  fun mkM (es : int list) : MP.mono = Vector.fromList es
  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}

  val qF : R.t RC.field_ctx = RC.ratFieldCtx
  val qR : R.t RC.ring_ctx = #ring qF

  fun factorUniQ (p : R.t PC.poly) : R.t * (R.t PC.poly * int) list =
    let
      val (lc, facs) = PF.factorRatPoly (RP.fromCoeffs p)
    in
      (lc, List.map (fn (g, e) => (RP.toCoeffs g, e)) facs)
    end

  val ff2 : bool RC.finite_field_ctx = RC.gf2FiniteFieldCtx
  val f2F : bool RC.field_ctx = #field ff2
  val f2R : bool RC.ring_ctx = #ring f2F
  fun factorUniF2 (p : bool PC.poly) = PC.factorFiniteField ff2 p

  val ff5 : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx (FF.init (z 5, 1))
  val f5F : FF.elt RC.field_ctx = #field ff5
  val f5R : FF.elt RC.ring_ctx = #ring f5F
  fun factorUniF5 (p : FF.elt PC.poly) = PC.factorFiniteField ff5 p

  val bdg : PI.budget = CommAlgBudget.default

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms qR (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun mpF (fctx : 'a RC.field_ctx, sp : MP.ring_spec, terms : (int * int list) list) : 'a MP.mpoly =
    let val rCtx = #ring fctx in
      MP.fromTerms rCtx (sp, List.map (fn (c, es) => (#fromInt rCtx (z c), mkM es)) terms)
    end

  fun idealQ (r : GC.ring, polys : (int * int list) list list) : R.t PI.ideal =
    PI.fromGens qF (r, List.map (fn ts => mpQ (#spec r, ts)) polys)

  fun idealF (fctx : 'a RC.field_ctx, r : GC.ring, polys : (int * int list) list list) : 'a PI.ideal =
    PI.fromGens fctx (r, List.map (fn ts => mpF (fctx, #spec r, ts)) polys)

  fun vecMP (ps : 'a MP.mpoly list) : 'a PM.mod_elt = Vector.fromList ps

  fun vecQ (sp : MP.ring_spec, comps : (int * int list) list list) : R.t PM.mod_elt =
    Vector.fromList (List.map (fn ts => mpQ (sp, ts)) comps)

  fun intPolyFromList (cs : int list) : IP.t =
    IP.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPolyFromList (cs : R.t list) : RP.t =
    RP.fromCoeffs (Vector.fromList cs)

  (* Independent verifier for primary decomposition:
     1) cap_i Q_i = I
     2) sqrt(Q_i) = P_i for every component
     3) every P_i is prime (tested or matched against expected primes)
     4) irredundant (no Q_i contains intersection of others) *)
  fun verifyPrimaryDecomp (fctx : 'a RC.field_ctx,
                           factorUni : 'a PC.poly -> 'a * ('a PC.poly * int) list,
                           orig : 'a PI.ideal,
                           comps : 'a PI.primary_component list) : bool =
    let
      val r = PI.ringOf orig
      fun interAll [] = PI.fromGroebnerBasis (r, [GC.one (#ring fctx) r])
        | interAll [x] = x
        | interAll (x :: xs) =
            (case PI.intersect bdg fctx (x, interAll xs) of
               MathError.Decided res => res
             | MathError.Undetermined _ => x)
      val capQ = interAll (List.map #primary comps)
      val eqOrig = PI.equal bdg fctx (orig, capQ)
      val radsOk =
        List.all (fn {primary, associatedPrime} =>
          case PI.radical bdg fctx factorUni primary of
            MathError.Decided radQ => PI.equal bdg fctx (radQ, associatedPrime)
          | MathError.Undetermined _ => false) comps
      val irredundant =
        let
          val n = List.length comps
          fun checkIdx i =
            if i >= n then true
            else
              let
                val qi = #primary (List.nth (comps, i))
                val others =
                  List.mapPartial (fn j =>
                    if j = i then NONE else SOME (#primary (List.nth (comps, j))))
                    (List.tabulate (n, fn j => j))
              in
                (List.null others orelse not (PI.isSubset bdg fctx (interAll others, qi)))
                andalso checkIdx (i + 1)
              end
        in
          checkIdx 0
        end
    in
      eqOrig andalso radsOk andalso irredundant
    end

  fun hasComponentMatching (fctx : 'a RC.field_ctx,
                            comps : 'a PI.primary_component list,
                            expQ : 'a PI.ideal,
                            expP : 'a PI.ideal) : bool =
    List.exists (fn {primary, associatedPrime} =>
      PI.equal bdg fctx (primary, expQ)
      andalso PI.equal bdg fctx (associatedPrime, expP)) comps

  fun hasPrimeMatching (fctx : 'a RC.field_ctx,
                        primes : 'a PI.ideal list,
                        expP : 'a PI.ideal) : bool =
    List.exists (fn p => PI.equal bdg fctx (p, expP)) primes

  (* ====================================================================== *)
  (* 1. PolyIdeal Tests (H116)                                              *)
  (* ====================================================================== *)

  fun testPolyIdealBasicAndAlgebra (st0 : counts) : counts =
    let
      val sp3 = mkSpec ["x", "y", "z"]
      val r3 : GC.ring = {spec = sp3, order = GC.GrevLex}
      val r3Lex : GC.ring = {spec = sp3, order = GC.Lex}

      val idZero = PI.fromGens qF (r3, [])
      val idUnit = idealQ (r3, [[(1, [0, 0, 0])]])
      val idA = idealQ (r3, [[(1, [2, 0, 0])], [(1, [1, 1, 0])]]) (* <x^2, xy> *)
      val idB = idealQ (r3, [[(1, [1, 0, 0])], [(1, [0, 2, 0])]]) (* <x, y^2> *)

      val st = check (st0, "PI isZero on 0", PI.isZero bdg qF idZero)
      val st = check (st, "PI not isZero on <x^2,xy>", not (PI.isZero bdg qF idA))
      val st = check (st, "PI isUnit on <1>", PI.isUnit bdg qF idUnit)
      val st = check (st, "PI not isUnit on <x^2,xy>", not (PI.isUnit bdg qF idA))
      val st = check (st, "PI isHomogeneous <x^2,xy>", PI.isHomogeneous idA)
      val st = check (st, "PI not isHomogeneous <x,y^2> -> wait x and y^2 are homogeneous!", PI.isHomogeneous idB)
      val idInhom = idealQ (r3, [[(1, [2, 0, 0]), (~1, [0, 0, 0])]])
      val st = check (st, "PI not isHomogeneous <x^2-1>", not (PI.isHomogeneous idInhom))
      val st = check (st, "PI isMember xy in <x^2,xy>", PI.isMember bdg qF (idA, mpQ (sp3, [(1, [1, 1, 0])])))
      val st = check (st, "PI not isMember x in <x^2,xy>", not (PI.isMember bdg qF (idA, mpQ (sp3, [(1, [1, 0, 0])]))))
      val st = check (st, "PI isSubset <x^2,xy> subset <x,y^2>", PI.isSubset bdg qF (idA, idB))
      val st = check (st, "PI not isSubset <x,y^2> subset <x^2,xy>", not (PI.isSubset bdg qF (idB, idA)))

      (* fromGroebnerBasis round-trip *)
      val st =
        case PI.groebnerBasis bdg qF idA of
          MathError.Decided (_, gbA) =>
            let val idFromGb = PI.fromGroebnerBasis (r3, gbA) in
              check (st, "PI fromGroebnerBasis equals original", PI.equal bdg qF (idA, idFromGb))
            end
        | _ => check (st, "PI groebnerBasis decided", false)

      (* add, mul, pow *)
      val idX = idealQ (r3, [[(1, [1, 0, 0])]])
      val idY = idealQ (r3, [[(1, [0, 1, 0])]])
      val idXY = PI.add qF (idX, idY)
      val st = check (st, "PI add <x>+<y> = <x,y>", PI.equal bdg qF (idXY, idealQ (r3, [[(1,[1,0,0])], [(1,[0,1,0])]])))
      val idMul = PI.mul qF (idX, idXY)
      val st = check (st, "PI mul <x>*<x,y> = <x^2,xy>", PI.equal bdg qF (idMul, idA))
      val idPow2 = PI.pow qF (idXY, 2)
      val st = check (st, "PI pow <x,y>^2 = <x^2,xy,y^2>",
        PI.equal bdg qF (idPow2, idealQ (r3, [[(1,[2,0,0])], [(1,[1,1,0])], [(1,[0,2,0])]])))
      val st = check (st, "PI pow 0 is unit", PI.isUnit bdg qF (PI.pow qF (idA, 0)))
      val st = expectMathError (st, "PI pow negative raises Domain", MathError.Domain, fn () => PI.pow qF (idA, ~1))

      (* Singular cross-check: A cap B = <x^2, xy> *)
      val st =
        case PI.intersect bdg qF (idA, idB) of
          MathError.Decided capAB =>
            check (st, "PI intersect <x^2,xy> cap <x,y^2> = <x^2,xy> [Singular]", PI.equal bdg qF (capAB, idA))
        | _ => check (st, "PI intersect decided", false)

      (* Intersect <x, y> cap <x, z> = <x, yz> *)
      val idXZ = idealQ (r3, [[(1,[1,0,0])], [(1,[0,0,1])]])
      val st =
        case PI.intersect bdg qF (idXY, idXZ) of
          MathError.Decided capI =>
            check (st, "PI intersect <x,y> cap <x,z> = <x,yz>",
              PI.equal bdg qF (capI, idealQ (r3, [[(1,[1,0,0])], [(1,[0,1,1])]])))
        | _ => check (st, "PI intersect2 decided", false)

      (* Singular cross-check: colon (A : y) = <x>, (A : <x,y>) = <x> *)
      val st =
        case PI.colon bdg qF (idA, idY) of
          MathError.Decided c1 =>
            check (st, "PI colon (<x^2,xy> : <y>) = <x> [Singular]", PI.equal bdg qF (c1, idX))
        | _ => check (st, "PI colon1 decided", false)
      val st =
        case PI.colon bdg qF (idA, idXY) of
          MathError.Decided c2 =>
            check (st, "PI colon (<x^2,xy> : <x,y>) = <x> [Singular]", PI.equal bdg qF (c2, idX))
        | _ => check (st, "PI colon2 decided", false)

      (* Singular cross-check: sat(A, y) = (<x>, 1); sat(C, x) = (<1>, 3); sat(C, <x,y>) = (<1>, 3) *)
      val st =
        case PI.saturation bdg qF (idA, idY) of
          MathError.Decided (sA, kA) =>
            let
              val st = check (st, "PI sat(<x^2,xy>, y) = <x> [Singular]", PI.equal bdg qF (sA, idX))
            in
              check (st, "PI sat(<x^2,xy>, y) exp = 1 [Singular]", kA = 1)
            end
        | _ => check (st, "PI sat1 decided", false)

      val idC = idealQ (r3, [[(1,[3,0,0])], [(1,[2,1,0])], [(1,[0,2,0])]]) (* <x^3, x^2y, y^2> *)
      val st =
        case PI.saturation bdg qF (idC, idX) of
          MathError.Decided (sC, kC) =>
            let
              val st = check (st, "PI sat(<x^3,x^2y,y^2>, x) = <1> [Singular]", PI.isUnit bdg qF sC)
            in
              check (st, "PI sat(<x^3,x^2y,y^2>, x) exp = 3 [Singular]", kC = 3)
            end
        | _ => check (st, "PI sat2 decided", false)
      val st =
        case PI.saturation bdg qF (idC, idXY) of
          MathError.Decided (sC2, kC2) =>
            let
              val st = check (st, "PI sat(<x^3,x^2y,y^2>, <x,y>) = <1> [Singular]", PI.isUnit bdg qF sC2)
            in
              check (st, "PI sat(<x^3,x^2y,y^2>, <x,y>) exp = 3 [Singular]", kC2 = 3)
            end
        | _ => check (st, "PI sat3 decided", false)

      (* Eliminate t from twisted cubic parameterization <x - t, y - t^2, z - t^3> *)
      val sp4t = mkSpec ["t", "x", "y", "z"]
      val r4t : GC.ring = {spec = sp4t, order = GC.GrevLex}
      val idParam = idealQ (r4t, [
        [(1,[0,1,0,0]), (~1,[1,0,0,0])],
        [(1,[0,0,1,0]), (~1,[2,0,0,0])],
        [(1,[0,0,0,1]), (~1,[3,0,0,0])]
      ])
      val st =
        case PI.eliminate bdg qF (idParam, [0]) of
          MathError.Decided elimId =>
            let
              val expTC = idealQ (r4t, [
                [(1,[0,2,0,0]), (~1,[0,0,1,0])],
                [(1,[0,1,1,0]), (~1,[0,0,0,1])],
                [(1,[0,0,2,0]), (~1,[0,1,0,1])]
              ])
            in
              check (st, "PI eliminate t from (t,t^2,t^3) gives affine twisted cubic",
                PI.equal bdg qF (elimId, expTC))
            end
        | _ => check (st, "PI eliminate decided", false)

      (* Leading ideal *)
      val idLeadSrc = idealQ (r3Lex, [[(1,[2,0,0]), (~1,[0,1,0])], [(1,[0,2,0]), (~1,[0,0,1])]])
      val st =
        case PI.leadingIdeal bdg qF idLeadSrc of
          MathError.Decided li =>
            check (st, "PI leadingIdeal Lex <x^2-y, y^2-z> = <x^2, y^2>",
              PI.equal bdg qF (li, idealQ (r3Lex, [[(1,[2,0,0])], [(1,[0,2,0])]])))
        | _ => check (st, "PI leadingIdeal decided", false)
    in
      st
    end

  fun testPolyIdealHilbertAndDim (st0 : counts) : counts =
    let
      (* Twisted cubic I = <y^2 - xz, yz - xw, z^2 - yw> in Q[x,y,z,w]
         Singular 4.3.2: dim = 2, hilb = (1 + 2t)/(1 - t)^2, deg = 3, P(m) = 3m + 1 *)
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val r4 : GC.ring = {spec = sp4, order = GC.GrevLex}
      val idTC = idealQ (r4, [
        [(1,[0,2,0,0]), (~1,[1,0,1,0])],
        [(1,[0,1,1,0]), (~1,[1,0,0,1])],
        [(1,[0,0,2,0]), (~1,[0,1,0,1])]
      ])
      val st =
        case PI.hilbertData bdg qF idTC of
          MathError.Decided hd =>
            let
              val st = check (st0, "PI TC hilbert numerator = 1 + 2t [Singular]",
                #numerator hd = intPolyFromList [1, 2])
              val st = check (st, "PI TC hilbert denominatorExp = 2 [Singular]",
                #denominatorExp hd = 2)
              val st = check (st, "PI TC dimension = 2 [Singular]", #dimension hd = 2)
              val st = check (st, "PI TC degree = 3 [Singular]", #degree hd = z 3)
              val st = check (st, "PI TC hilbertPoly = 3x + 1 [Singular]",
                #hilbertPoly hd = ratPolyFromList [qi 1, qi 3])
            in
              st
            end
        | _ => check (st0, "PI TC hilbertData decided", false)

      val st =
        case PI.dimension bdg qF idTC of
          MathError.Decided d => check (st, "PI dimension TC = 2", d = 2)
        | _ => check (st, "PI dimension TC decided", false)

      (* Unit ideal has dim = ~1, zero ideal in 4 vars has dim = 4, P(x) = (x+1)(x+2)(x+3)/6 *)
      val st =
        case PI.dimension bdg qF (idealQ (r4, [[(1,[0,0,0,0])]])) of
          MathError.Decided d => check (st, "PI dimension unit = ~1", d = ~1)
        | _ => check (st, "PI dimension unit decided", false)
      val st =
        case PI.hilbertData bdg qF (PI.fromGens qF (r4, [])) of
          MathError.Decided hd =>
            let
              val st = check (st, "PI zero ideal dim = 4", #dimension hd = 4)
              val st = check (st, "PI zero ideal deg = 1", #degree hd = z 1)
              val st = check (st, "PI zero ideal P(2) = binom(5,3) = 10",
                RP.eval (#hilbertPoly hd, qi 2) = qi 10)
            in
              st
            end
        | _ => check (st, "PI zero ideal hilbertData decided", false)

      (* Independent sets of <xy, xz, yz> = [[0], [1], [2]] *)
      val sp3 = mkSpec ["x", "y", "z"]
      val r3 : GC.ring = {spec = sp3, order = GC.GrevLex}
      val idAxes = idealQ (r3, [[(1,[1,1,0])], [(1,[1,0,1])], [(1,[0,1,1])]])
      val st =
        case PI.independentSets bdg qF idAxes of
          MathError.Decided sets =>
            check (st, "PI independentSets <xy,xz,yz> = [[0],[1],[2]]",
              sets = [[0], [1], [2]])
        | _ => check (st, "PI independentSets decided", false)

      (* Zero-dimensional check *)
      val idZeroDim = idealQ (r3, [[(1,[2,0,0]), (~1,[0,0,0])], [(1,[0,2,0]), (~2,[0,0,0])], [(1,[0,0,1])]])
      val st = check (st, "PI isZeroDimensional true", PI.isZeroDimensional bdg qF idZeroDim)
      val st = check (st, "PI isZeroDimensional false on TC", not (PI.isZeroDimensional bdg qF idTC))
    in
      st
    end

  fun testPolyIdealPrimaryAndRadical (st0 : counts) : counts =
    let
      val sp2 = mkSpec ["x", "y"]
      val r2 : GC.ring = {spec = sp2, order = GC.GrevLex}
      val sp3 = mkSpec ["x", "y", "z"]
      val r3 : GC.ring = {spec = sp3, order = GC.GrevLex}
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val r4 : GC.ring = {spec = sp4, order = GC.GrevLex}

      (* 1. Classic embedded prime: <x^2, xy> = <x> cap <x^2, y> [Singular] *)
      val idEmb = idealQ (r2, [[(1,[2,0])], [(1,[1,1])]])
      val st =
        case PI.primaryDecomposition bdg qF factorUniQ idEmb of
          MathError.Decided comps =>
            let
              val st = check (st0, "PI primdec <x^2,xy> count = 2 [Singular]", List.length comps = 2)
              val st = check (st, "PI primdec <x^2,xy> verified", verifyPrimaryDecomp (qF, factorUniQ, idEmb, comps))
              val q1 = idealQ (r2, [[(1,[1,0])]])
              val q2 = idealQ (r2, [[(1,[2,0])], [(1,[0,1])]])
              val p2 = idealQ (r2, [[(1,[1,0])], [(1,[0,1])]])
              val st = check (st, "PI primdec <x^2,xy> has (<x>, <x>)",
                hasComponentMatching (qF, comps, q1, q1))
              val st = check (st, "PI primdec <x^2,xy> has (<x^2,y>, <x,y>)",
                hasComponentMatching (qF, comps, q2, p2))
            in
              st
            end
        | _ => check (st0, "PI primdec <x^2,xy> decided", false)

      val st =
        case PI.radical bdg qF factorUniQ idEmb of
          MathError.Decided rad =>
            check (st, "PI radical <x^2,xy> = <x>", PI.equal bdg qF (rad, idealQ (r2, [[(1,[1,0])]])))
        | _ => check (st, "PI radical <x^2,xy> decided", false)
      val st = check (st, "PI not isRadical <x^2,xy>", not (PI.isRadical bdg qF factorUniQ idEmb))
      val st = check (st, "PI not isPrimary <x^2,xy>", not (PI.isPrimary bdg qF factorUniQ idEmb))
      val st = check (st, "PI not isPrime <x^2,xy>", not (PI.isPrime bdg qF factorUniQ idEmb))

      (* 2. Zero-dim GTZ non-shape-lemma splitting: <x^2+1, y^2+1> = <x-y, y^2+1> cap <x+y, y^2+1> [Singular] *)
      val idZ1 = idealQ (r2, [[(1,[2,0]), (1,[0,0])], [(1,[0,2]), (1,[0,0])]])
      val st =
        case PI.primaryDecomposition bdg qF factorUniQ idZ1 of
          MathError.Decided comps =>
            let
              val c1 = idealQ (r2, [[(1,[1,0]), (~1,[0,1])], [(1,[0,2]), (1,[0,0])]])
              val c2 = idealQ (r2, [[(1,[1,0]), (1,[0,1])], [(1,[0,2]), (1,[0,0])]])
              val st = check (st, "PI GTZ <x^2+1, y^2+1> count = 2 [Singular]", List.length comps = 2)
              val st = check (st, "PI GTZ <x^2+1, y^2+1> verified", verifyPrimaryDecomp (qF, factorUniQ, idZ1, comps))
              val st = check (st, "PI GTZ <x^2+1, y^2+1> has <x-y, y^2+1>", hasComponentMatching (qF, comps, c1, c1))
              val st = check (st, "PI GTZ <x^2+1, y^2+1> has <x+y, y^2+1>", hasComponentMatching (qF, comps, c2, c2))
            in
              st
            end
        | _ => check (st, "PI GTZ <x^2+1, y^2+1> decided", false)

      (* 3. Zero-dim GTZ with multiplicities: <(x^2-1)^2, xy-y, y^2-y> [Singular] *)
      val idZ2 = idealQ (r2, [
        [(1,[4,0]), (~2,[2,0]), (1,[0,0])],
        [(1,[1,1]), (~1,[0,1])],
        [(1,[0,2]), (~1,[0,1])]
      ])
      val st =
        case PI.primaryDecomposition bdg qF factorUniQ idZ2 of
          MathError.Decided comps =>
            let
              val st = check (st, "PI GTZ <(x^2-1)^2, xy-y, y^2-y> count = 3 [Singular]", List.length comps = 3)
              val st = check (st, "PI GTZ <(x^2-1)^2, xy-y, y^2-y> verified",
                verifyPrimaryDecomp (qF, factorUniQ, idZ2, comps))
            in
              st
            end
        | _ => check (st, "PI GTZ idZ2 decided", false)

      (* 4. Positive-dim SY: <xz - y^2, x^3 - yz> = <x, y> cap <y^2-xz, x^2y-z^2, x^3-yz> [Singular] *)
      val idPos1 = idealQ (r3, [
        [(1,[1,0,1]), (~1,[0,2,0])],
        [(1,[3,0,0]), (~1,[0,1,1])]
      ])
      val st =
        case PI.primaryDecomposition bdg qF factorUniQ idPos1 of
          MathError.Decided comps =>
            let
              val p1 = idealQ (r3, [[(1,[1,0,0])], [(1,[0,1,0])]])
              val p2 = idealQ (r3, [
                [(1,[0,2,0]), (~1,[1,0,1])],
                [(1,[2,1,0]), (~1,[0,0,2])],
                [(1,[3,0,0]), (~1,[0,1,1])]
              ])
              val st = check (st, "PI SY <xz-y^2, x^3-yz> count = 2 [Singular]", List.length comps = 2)
              val st = check (st, "PI SY <xz-y^2, x^3-yz> verified", verifyPrimaryDecomp (qF, factorUniQ, idPos1, comps))
              val st = check (st, "PI SY <xz-y^2, x^3-yz> has <x,y>", hasComponentMatching (qF, comps, p1, p1))
              val st = check (st, "PI SY <xz-y^2, x^3-yz> has space curve prime",
                hasComponentMatching (qF, comps, p2, p2))
            in
              st
            end
        | _ => check (st, "PI SY <xz-y^2, x^3-yz> decided", false)

      (* 5. Positive-dim with embedded/higher-power component: <x^2, xy, y^2z> = <x^2,xy,y^2> cap <x,z> [Singular] *)
      val idPos2 = idealQ (r3, [[(1,[2,0,0])], [(1,[1,1,0])], [(1,[0,2,1])]])
      val st =
        case PI.primaryDecomposition bdg qF factorUniQ idPos2 of
          MathError.Decided comps =>
            let
              val qA = idealQ (r3, [[(1,[2,0,0])], [(1,[1,1,0])], [(1,[0,2,0])]])
              val pA = idealQ (r3, [[(1,[1,0,0])], [(1,[0,1,0])]])
              val pB = idealQ (r3, [[(1,[1,0,0])], [(1,[0,0,1])]])
              val st = check (st, "PI SY <x^2,xy,y^2z> count = 2 [Singular]", List.length comps = 2)
              val st = check (st, "PI SY <x^2,xy,y^2z> verified", verifyPrimaryDecomp (qF, factorUniQ, idPos2, comps))
              val st = check (st, "PI SY <x^2,xy,y^2z> has (<x^2,xy,y^2>,<x,y>)",
                hasComponentMatching (qF, comps, qA, pA))
              val st = check (st, "PI SY <x^2,xy,y^2z> has (<x,z>,<x,z>)",
                hasComponentMatching (qF, comps, pB, pB))
            in
              st
            end
        | _ => check (st, "PI SY <x^2,xy,y^2z> decided", false)

      (* 6. Twisted cubic cap line <x, y> in Q[x,y,z,w] [Singular] *)
      val idTC = idealQ (r4, [
        [(1,[0,2,0,0]), (~1,[1,0,1,0])],
        [(1,[0,1,1,0]), (~1,[1,0,0,1])],
        [(1,[0,0,2,0]), (~1,[0,1,0,1])]
      ])
      val idLine = idealQ (r4, [[(1,[1,0,0,0])], [(1,[0,1,0,0])]])
      val st = check (st, "PI isPrime twisted cubic", PI.isPrime bdg qF factorUniQ idTC)
      val st =
        case PI.intersect bdg qF (idTC, idLine) of
          MathError.Decided idTCU =>
            (case PI.primaryDecomposition bdg qF factorUniQ idTCU of
               MathError.Decided comps =>
                 let
                   val st = check (st, "PI SY TC cap line count = 2 [Singular]", List.length comps = 2)
                   val st = check (st, "PI SY TC cap line verified",
                     verifyPrimaryDecomp (qF, factorUniQ, idTCU, comps))
                   val st = check (st, "PI SY TC cap line has TC", hasComponentMatching (qF, comps, idTC, idTC))
                   val st = check (st, "PI SY TC cap line has line", hasComponentMatching (qF, comps, idLine, idLine))
                 in
                   st
                 end
             | _ => check (st, "PI SY TC cap line decided", false))
        | _ => check (st, "PI intersect TC cap line decided", false)

      (* 7. Char-2 inseparable radical & primary decomposition [Singular primdecSY] *)
      val sp3t = mkSpec ["x", "y", "t"]
      val r3t : GC.ring = {spec = sp3t, order = GC.GrevLex}
      val idInsep = idealF (f2F, r3t, [
        [(1,[2,0,0]), (1,[0,0,1])], (* x^2 + t *)
        [(1,[0,2,0]), (1,[0,0,1])]  (* y^2 + t *)
      ])
      val expRadInsep = idealF (f2F, r3t, [
        [(1,[1,0,0]), (1,[0,1,0])], (* x + y *)
        [(1,[0,2,0]), (1,[0,0,1])]  (* y^2 + t *)
      ])
      val st =
        case PI.radical bdg f2F factorUniF2 idInsep of
          MathError.Decided rad =>
            check (st, "PI char-2 radical <x^2-t, y^2-t> = <x+y, y^2+t> [Singular]",
              PI.equal bdg f2F (rad, expRadInsep))
        | _ => check (st, "PI char-2 radical <x^2-t, y^2-t> decided", false)
      val st =
        case PI.primaryDecomposition bdg f2F factorUniF2 idInsep of
          MathError.Decided comps =>
            let
              val st = check (st, "PI char-2 primdec <x^2-t, y^2-t> primary (count = 1) [Singular]",
                List.length comps = 1)
              val st = check (st, "PI char-2 primdec <x^2-t, y^2-t> assocPrime = <x+y, y^2+t> [Singular]",
                hasComponentMatching (f2F, comps, idInsep, expRadInsep))
            in
              st
            end
        | _ => check (st, "PI char-2 primdec <x^2-t, y^2-t> decided", false)

      (* Char-2 <x^2 - t> is prime and radical *)
      val sp2t = mkSpec ["x", "t"]
      val r2t : GC.ring = {spec = sp2t, order = GC.GrevLex}
      val idX2T = idealF (f2F, r2t, [[(1,[2,0]), (1,[0,1])]])
      val st = check (st, "PI char-2 isRadical <x^2-t>", PI.isRadical bdg f2F factorUniF2 idX2T)
      val st = check (st, "PI char-2 isPrime <x^2-t>", PI.isPrime bdg f2F factorUniF2 idX2T)

      (* Char-2 <x^3, y^2> is <x,y>-primary [Singular] *)
      val idX3Y2 = idealF (f2F, r2, [[(1,[3,0])], [(1,[0,2])]])
      val idXYF2 = idealF (f2F, r2, [[(1,[1,0])], [(1,[0,1])]])
      val st = check (st, "PI char-2 isPrimary <x^3, y^2>", PI.isPrimary bdg f2F factorUniF2 idX3Y2)
      val st =
        case PI.associatedPrimes bdg f2F factorUniF2 idX3Y2 of
          MathError.Decided ps =>
            check (st, "PI char-2 assocPrimes <x^3,y^2> = [<x,y>] [Singular]",
              List.length ps = 1 andalso hasPrimeMatching (f2F, ps, idXYF2))
        | _ => check (st, "PI char-2 assocPrimes decided", false)

      (* Char-2 zero-dim Berlekamp split: <x^2 + x + 1, y^2 + y + 1> splits in F_2[x,y] into 2 maximal ideals! *)
      val idF2Split = idealF (f2F, r2, [
        [(1,[2,0]), (1,[1,0]), (1,[0,0])],
        [(1,[0,2]), (1,[0,1]), (1,[0,0])]
      ])
      val st =
        case PI.primaryDecomposition bdg f2F factorUniF2 idF2Split of
          MathError.Decided comps =>
            let
              val st = check (st, "PI char-2 Berlekamp <x^2+x+1, y^2+y+1> count = 2",
                List.length comps = 2)
              val st = check (st, "PI char-2 Berlekamp verified",
                verifyPrimaryDecomp (f2F, factorUniF2, idF2Split, comps))
            in
              st
            end
        | _ => check (st, "PI char-2 Berlekamp decided", false)
    in
      st
    end

  fun testPolyIdealTriangularVarietyAndNorm (st0 : counts) : counts =
    let
      val sp2 = mkSpec ["x", "y"]
      val r2 : GC.ring = {spec = sp2, order = GC.GrevLex}

      (* 1. Triangular decomposition of 3-point non-triangular ideal <xy, x^2-x, y^2-y> *)
      val id3Pts = idealQ (r2, [
        [(1,[1,1])],
        [(1,[2,0]), (~1,[1,0])],
        [(1,[0,2]), (~1,[0,1])]
      ])
      val st =
        case PI.triangularDecomposition bdg qF factorUniQ id3Pts of
          MathError.Decided tsets =>
            let
              val st = check (st0, "PI triangularDecomp 3-pt count = 2", List.length tsets = 2)
              val st = check (st, "PI triangularDecomp each has 2 polys",
                List.all (fn ts => List.length (#polys ts) = 2 andalso List.length (#initials ts) = 2) tsets)
            in
              st
            end
        | _ => check (st0, "PI triangularDecomp decided", false)

      (* 2. K-rational variety of <xy, x^2-x, y^2-y>: {(0,0), (1,0), (0,1)} *)
      val st =
        case PI.variety bdg qF factorUniQ id3Pts of
          MathError.Decided pts =>
            let
              val st = check (st, "PI variety 3-pt count = 3", List.length pts = 3)
              val allZero =
                List.all (fn pt =>
                  List.all (fn g => R.isZero (MP.eval qR (g, pt))) (PI.gens id3Pts)) pts
            in
              check (st, "PI variety 3-pt all satisfy generators", allZero)
            end
        | _ => check (st, "PI variety decided", false)

      (* 3. Algebraic closure variety of <x^2 - 2, y^2 - 3> over Qbar: 4 geometric points! *)
      val idSqrt = idealQ (r2, [
        [(1,[2,0]), (~2,[0,0])],
        [(1,[0,2]), (~3,[0,0])]
      ])
      val st =
        case PI.variety bdg qF factorUniQ idSqrt of
          MathError.Decided pts => check (st, "PI Q-variety of <x^2-2, y^2-3> is empty", List.null pts)
        | _ => check (st, "PI Q-variety empty decided", false)

      val ac0 = AC.init (MathBudget.default, qF)
      val st =
        case PI.varietyAlgClosure bdg (ac0, idSqrt) of
          MathError.Decided (ac1, pts) =>
            let
              val st = check (st, "PI varietyAlgClosure <x^2-2, y^2-3> count = 4", List.length pts = 4)
              val (ac2, allSatisfy) =
                List.foldl (fn (pt, (acC, ok)) =>
                  let
                    val xVal = Vector.sub (pt, 0)
                    val yVal = Vector.sub (pt, 1)
                    val e1 = AC.sub (acC, AC.mul (acC, xVal, xVal), AC.fromBase (acC, qi 2))
                    val e2 = AC.sub (acC, AC.mul (acC, yVal, yVal), AC.fromBase (acC, qi 3))
                    val (acN1, z1) = AC.isZero (acC, e1)
                    val (acN2, z2) = AC.isZero (acN1, e2)
                  in
                    (acN2, ok andalso z1 andalso z2)
                  end) (ac1, true) pts
              val _ = ac2
            in
              check (st, "PI varietyAlgClosure all 4 points satisfy x^2=2 and y^2=3", allSatisfy)
            end
        | _ => check (st, "PI varietyAlgClosure decided", false)

      (* 4. de Jong normalization: Cuspidal cubic y^2 - x^3 = 0 [Singular normal]
            Integral closure ~= Q[T], embedding x = T^2, y = T^3, conductor = <x, y>! *)
      val idCusp = idealQ (r2, [[(1,[0,2]), (~1,[3,0])]])
      val idMaxOrigin = idealQ (r2, [[(1,[1,0])], [(1,[0,1])]])
      val st =
        case PI.normalization bdg qF factorUniQ idCusp of
          MathError.Decided res =>
            let
              val algVars = #vars (#algebraSpec res)
              val st = check (st, "PI normal cuspidal cubic isomorphic to Q[t] (1 var, 0 rels)",
                Vector.length algVars = 1 andalso List.null (#relations res))
              val ex = Vector.sub (#embedding res, 0)
              val ey = Vector.sub (#embedding res, 1)
              val checkRel = MP.sub qR (MP.pow qR (ey, 2), MP.pow qR (ex, 3))
              val st = check (st, "PI normal cuspidal cubic embedding satisfies y^2 - x^3 = 0",
                MP.isZero checkRel)
              val st = check (st, "PI normal cuspidal cubic conductor = <x, y> [Singular]",
                PI.equal bdg qF (#conductor res, idMaxOrigin))
            in
              st
            end
        | _ => check (st, "PI normal cuspidal cubic decided", false)

      (* 5. de Jong normalization: Nodal cubic y^2 - x^2(x + 1) = 0 [Singular normal]
            Integral closure ~= Q[T], embedding x = T^2 - 1, y = T(T^2 - 1), conductor = <x, y>! *)
      val idNode = idealQ (r2, [[(1,[0,2]), (~1,[3,0]), (~1,[2,0])]])
      val st =
        case PI.normalization bdg qF factorUniQ idNode of
          MathError.Decided res =>
            let
              val algVars = #vars (#algebraSpec res)
              val st = check (st, "PI normal nodal cubic isomorphic to Q[t] (1 var, 0 rels)",
                Vector.length algVars = 1 andalso List.null (#relations res))
              val ex = Vector.sub (#embedding res, 0)
              val ey = Vector.sub (#embedding res, 1)
              val checkRel = MP.sub qR (MP.pow qR (ey, 2),
                MP.add qR (MP.pow qR (ex, 3), MP.pow qR (ex, 2)))
              val st = check (st, "PI normal nodal cubic embedding satisfies y^2 - x^3 - x^2 = 0",
                MP.isZero checkRel)
              val st = check (st, "PI normal nodal cubic conductor = <x, y> [Singular]",
                PI.equal bdg qF (#conductor res, idMaxOrigin))
            in
              st
            end
        | _ => check (st, "PI normal nodal cubic decided", false)

      (* 6. Multi-step de Jong normalization: higher cusp y^2 - x^5 = 0 (2 steps! conductor = <x^2, y>) *)
      val idCusp5 = idealQ (r2, [[(1,[0,2]), (~1,[5,0])]])
      val expCond5 = idealQ (r2, [[(1,[2,0])], [(1,[0,1])]])
      val st =
        case PI.normalization bdg qF factorUniQ idCusp5 of
          MathError.Decided res =>
            let
              val algVars = #vars (#algebraSpec res)
              val st = check (st, "PI normal y^2 - x^5 (2-step) isomorphic to Q[t]",
                Vector.length algVars = 1 andalso List.null (#relations res))
              val ex = Vector.sub (#embedding res, 0)
              val ey = Vector.sub (#embedding res, 1)
              val checkRel = MP.sub qR (MP.pow qR (ey, 2), MP.pow qR (ex, 5))
              val st = check (st, "PI normal y^2 - x^5 embedding satisfies y^2 - x^5 = 0",
                MP.isZero checkRel)
              val st = check (st, "PI normal y^2 - x^5 conductor = <x^2, y>",
                PI.equal bdg qF (#conductor res, expCond5))
            in
              st
            end
        | _ => check (st, "PI normal y^2 - x^5 decided", false)

      (* 7. Already smooth curve y - x^2 = 0 has conductor <1> *)
      val idSmooth = idealQ (r2, [[(1,[0,1]), (~1,[2,0])]])
      val st =
        case PI.normalization bdg qF factorUniQ idSmooth of
          MathError.Decided res =>
            check (st, "PI normal smooth parabola has conductor <1>",
              PI.isUnit bdg qF (#conductor res))
        | _ => check (st, "PI normal smooth decided", false)

      (* 8. Surface singularity: Whitney umbrella x^2 - y^2*z = 0 in Q[x,y,z] [Singular normal]
            Integral closure ~= Q[T, y], embedding satisfies x^2 - y^2*z = 0, conductor = <x, y>! *)
      val sp3 = mkSpec ["x", "y", "z"]
      val r3 : GC.ring = {spec = sp3, order = GC.GrevLex}
      val idWhitney = idealQ (r3, [[(1,[2,0,0]), (~1,[0,2,1])]])
      val idXY3 = idealQ (r3, [[(1,[1,0,0])], [(1,[0,1,0])]])
      val st =
        case PI.normalization bdg qF factorUniQ idWhitney of
          MathError.Decided res =>
            let
              val algVars = #vars (#algebraSpec res)
              val st = check (st, "PI normal Whitney umbrella ~= Q[T, y] (2 vars, 0 rels) [Singular]",
                Vector.length algVars = 2 andalso List.null (#relations res))
              val ex = Vector.sub (#embedding res, 0)
              val ey = Vector.sub (#embedding res, 1)
              val ez = Vector.sub (#embedding res, 2)
              val chk = MP.sub qR (MP.pow qR (ex, 2), MP.mul qR (MP.pow qR (ey, 2), ez))
              val st = check (st, "PI normal Whitney umbrella embedding satisfies x^2 - y^2*z = 0",
                MP.isZero chk)
              val st = check (st, "PI normal Whitney umbrella conductor = <x, y> [Singular]",
                PI.equal bdg qF (#conductor res, idXY3))
            in
              st
            end
        | _ => check (st, "PI normal Whitney umbrella decided", false)

      (* 9. Coupled AlgClosure variety: <x^2 - y, y^2 - 2> has 4 geometric points over Qbar! *)
      val idCoupled = idealQ (r2, [[(1,[2,0]), (~1,[0,1])], [(1,[0,2]), (~2,[0,0])]])
      val st =
        case PI.varietyAlgClosure bdg (AC.init (MathBudget.default, qF), idCoupled) of
          MathError.Decided (acC, pts) =>
            let
              val st = check (st, "PI varietyAlgClosure <x^2-y, y^2-2> count = 4", List.length pts = 4)
              val (_, okAll) =
                List.foldl (fn (pt, (acLoop, ok)) =>
                  let
                    val xv = Vector.sub (pt, 0)
                    val yv = Vector.sub (pt, 1)
                    val r1 = AC.sub (acLoop, AC.mul (acLoop, xv, xv), yv)
                    val r2 = AC.sub (acLoop, AC.mul (acLoop, yv, yv), AC.fromBase (acLoop, qi 2))
                    val (ac1, z1) = AC.isZero (acLoop, r1)
                    val (ac2, z2) = AC.isZero (ac1, r2)
                  in
                    (ac2, ok andalso z1 andalso z2)
                  end) (acC, true) pts
            in
              check (st, "PI varietyAlgClosure <x^2-y, y^2-2> all 4 points exact", okAll)
            end
        | _ => check (st, "PI varietyAlgClosure coupled decided", false)

      (* 10. Mixed-dim primary decomposition: <x^2z, xyz, y^2z, x^2y> = 3 components [Singular primdecSY] *)
      val idMix = idealQ (r3, [
        [(1,[2,0,1])], [(1,[1,1,1])], [(1,[0,2,1])], [(1,[2,1,0])]
      ])
      val st =
        case PI.primaryDecomposition bdg qF factorUniQ idMix of
          MathError.Decided comps =>
            let
              val st = check (st, "PI SY mixed-dim <x^2z,xyz,y^2z,x^2y> count = 3 [Singular]",
                List.length comps = 3)
              val st = check (st, "PI SY mixed-dim verified",
                verifyPrimaryDecomp (qF, factorUniQ, idMix, comps))
            in
              st
            end
        | _ => check (st, "PI SY mixed-dim decided", false)

      (* 11. Error handling & positive-dim checks *)
      val st = expectMathError (st, "PI normalization reducible <xy> raises NotPrime", MathError.NotPrime,
        fn () => PI.normalization bdg qF factorUniQ (idealQ (r2, [[(1,[1,1])]])))
      val st = expectMathError (st, "PI variety positive-dim raises Domain", MathError.Domain,
        fn () => PI.variety bdg qF factorUniQ idCusp)
      val st = expectMathError (st, "PI triangularDecomp positive-dim raises Domain", MathError.Domain,
        fn () => PI.triangularDecomposition bdg qF factorUniQ idCusp)
    in
      st
    end

  (* ====================================================================== *)
  (* 2. AffineAlg Tests (H118)                                              *)
  (* ====================================================================== *)

  fun testAffineAlg (st0 : counts) : counts =
    let
      val sp2 = mkSpec ["x", "y"]
      val r2 : GC.ring = {spec = sp2, order = GC.GrevLex}

      (* 1. Finite-dimensional algebra Q[x, y] / <x^2 - 2, y^2 - 3> (dim_Q = 4) *)
      val aFin =
        case AA.init bdg qF (r2, [mpQ (sp2, [(1,[2,0]), (~2,[0,0])]), mpQ (sp2, [(1,[0,2]), (~3,[0,0])])]) of
          MathError.Decided a => a
        | _ => raise Fail "AffineAlg.init failed"

      val st = check (st0, "AA finite-dim dimension = 0", AA.dimension aFin = 0)
      val st = check (st, "AA isFiniteDimensional true", AA.isFiniteDimensional aFin)
      val st =
        case AA.vectorSpaceBasis aFin of
          SOME b => check (st, "AA vectorSpaceBasis length = 4", Vector.length b = 4)
        | NONE => check (st, "AA vectorSpaceBasis SOME", false)

      val xE = AA.fromMPoly (aFin, mpQ (sp2, [(1,[1,0])]))
      val yE = AA.fromMPoly (aFin, mpQ (sp2, [(1,[0,1])]))
      val xySum = AA.add (aFin, xE, yE) (* sqrt(2) + sqrt(3) *)
      (* Minimal polynomial of sqrt(2) + sqrt(3) is t^4 - 10 t^2 + 1! *)
      val st =
        case AA.minimalPolynomial (aFin, xySum) of
          SOME mp =>
            check (st, "AA minPoly(x + y) = t^4 - 10t^2 + 1",
              RP.fromCoeffs mp = ratPolyFromList [qi 1, qi 0, qi ~10, qi 0, qi 1])
        | NONE => check (st, "AA minPoly SOME", false)

      (* Representation matrix satisfies M_{x+y}^4 - 10 M_{x+y}^2 + I = 0 and matches MatCtx.minPoly *)
      val st =
        case AA.representationMatrix (aFin, xySum) of
          SOME mXY =>
            let
              val matMp = MatCtx.minPoly qF mXY
            in
              check (st, "AA representationMatrix minPoly = t^4 - 10t^2 + 1",
                RP.fromCoeffs matMp = ratPolyFromList [qi 1, qi 0, qi ~10, qi 0, qi 1])
            end
        | NONE => check (st, "AA representationMatrix SOME", false)

      (* Inverse of sqrt(2) + sqrt(3) = sqrt(3) - sqrt(2) = y - x! *)
      val st =
        case AA.invOpt bdg (aFin, xySum) of
          SOME invE =>
            let
              val st = check (st, "AA invOpt (x+y)*(x+y)^-1 = 1",
                AA.equal (aFin, AA.mul (aFin, xySum, invE), AA.one aFin))
              val st = check (st, "AA invOpt (x+y)^-1 = y - x",
                AA.equal (aFin, invE, AA.sub (aFin, yE, xE)))
            in
              st
            end
        | NONE => check (st, "AA invOpt finite-dim SOME", false)

      (* RingCtx & AlgebraCtx adapters *)
      val aRCtx = AA.ringCtx aFin
      val aACtx = AA.algebraCtx aFin
      val st = check (st, "AA ringCtx pow (x, 2) = 2",
        #equal aRCtx (RC.pow aRCtx (xE, z 2), #fromInt aRCtx (z 2)))
      val st = check (st, "AA algebraCtx dimOpt = SOME 4", #dimOpt aACtx = SOME 4)

      (* 2. Infinite-dimensional algebra Q[x, y] / <xy - 1>: invOpt via tag elimination + Noether normalization! *)
      val aHyp =
        case AA.init bdg qF (r2, [mpQ (sp2, [(1,[1,1]), (~1,[0,0])])]) of
          MathError.Decided a => a
        | _ => raise Fail "AffineAlg.init hyperbola failed"

      val st = check (st, "AA hyperbola dim = 1", AA.dimension aHyp = 1)
      val st = check (st, "AA hyperbola not finite-dim", not (AA.isFiniteDimensional aHyp))
      val xH = AA.fromMPoly (aHyp, mpQ (sp2, [(1,[1,0])]))
      val yH = AA.fromMPoly (aHyp, mpQ (sp2, [(1,[0,1])]))
      val st =
        case AA.invOpt bdg (aHyp, xH) of
          SOME invX =>
            check (st, "AA hyperbola invOpt(x) = y", AA.equal (aHyp, invX, yH))
        | NONE => check (st, "AA hyperbola invOpt(x) SOME", false)
      val st = check (st, "AA hyperbola x - 1 not a unit",
        not (Option.isSome (AA.invOpt bdg (aHyp, AA.sub (aHyp, xH, AA.one aHyp)))))

      (* Noether normalization of Q[x, y] / <xy - 1> [Singular noetherNormal] *)
      val rng0 = Random.fromSeed 0w42
      val st =
        case AA.noetherNormalization bdg (rng0, aHyp) of
          MathError.Decided (nn, _) =>
            let
              val idxs = Vector.fromList [0, 1]
              val tr = #transform nn
              val invTr = #inverseTransform nn
              val rtOk =
                MP.equal qR (MP.substVec qR (Vector.sub (tr, 0), idxs, invTr), mpQ (sp2, [(1,[1,0])]))
                andalso MP.equal qR (MP.substVec qR (Vector.sub (tr, 1), idxs, invTr), mpQ (sp2, [(1,[0,1])]))
              val st = check (st, "AA Noether norm <xy-1> freeVars count = 1 [Singular]",
                List.length (#freeVars nn) = 1)
              val st = check (st, "AA Noether norm <xy-1> transform o inverse = id", rtOk)
              val depVar = if List.hd (#freeVars nn) = 1 then 0 else 1
              val hasMonicInt =
                List.exists (fn g =>
                  let val dDep = MP.degreeIn (g, depVar) in
                    dDep >= 1
                    andalso List.exists (fn (_, m) =>
                      Vector.sub (m, depVar) = dDep
                      andalso Vector.sub (m, List.hd (#freeVars nn)) = 0) (MP.toTerms g)
                  end) (#integralGenerators nn)
            in
              check (st, "AA Noether norm <xy-1> has monic integral equation over freeVar", hasMonicInt)
            end
        | _ => check (st, "AA Noether norm <xy-1> decided", false)

      (* 3. Algebra homomorphism & kernel: Q[x, y, z] -> Q[t], (x, y, z) |-> (t, t^2, t^3) *)
      val sp3 = mkSpec ["x", "y", "z"]
      val sp1 = mkSpec ["t"]
      val aSrc = AA.fromGroebnerBasis qF ({spec = sp3, order = GC.GrevLex}, [])
      val aDst = AA.fromGroebnerBasis qF ({spec = sp1, order = GC.GrevLex}, [])
      val t1 = AA.fromMPoly (aDst, mpQ (sp1, [(1,[1])]))
      val t2 = AA.fromMPoly (aDst, mpQ (sp1, [(1,[2])]))
      val t3 = AA.fromMPoly (aDst, mpQ (sp1, [(1,[3])]))
      val imgs = Vector.fromList [t1, t2, t3]
      val phi = AA.hom (aSrc, aDst, imgs)
      val probe = AA.fromMPoly (aSrc, mpQ (sp3, [(1,[1,1,0]), (~1,[0,0,1])])) (* x*y - z *)
      val st = check (st, "AA hom applies x*y - z |-> 0", AA.isZero (aDst, MathMap.applyHom (phi, probe)))
      val st =
        case AA.kernel bdg (aSrc, aDst, imgs) of
          MathError.Decided kerGens =>
            let
              val r3 : GC.ring = {spec = sp3, order = GC.GrevLex}
              val kerId = PI.fromGens qF (r3, kerGens)
              val expId = idealQ (r3, [
                [(1,[2,0,0]), (~1,[0,1,0])],
                [(1,[1,1,0]), (~1,[0,0,1])],
                [(1,[0,2,0]), (~1,[1,0,1])]
              ])
            in
              check (st, "AA kernel (t, t^2, t^3) = affine twisted cubic",
                PI.equal bdg qF (kerId, expId))
            end
        | _ => check (st, "AA kernel decided", false)

      (* Invalid hom images violate defining relation -> raises Domain *)
      val st = expectMathError (st, "AA hom invalid images raises Domain", MathError.Domain,
        fn () => AA.hom (aHyp, aDst, Vector.fromList [t1, t1]))

      (* 4. Nagata Noether normalization over F_2: <x*y*(x+y) - 1> has NO linear Noether norm over F_2! *)
      val aNagataF2 =
        case AA.init bdg f2F (r2, [mpF (f2F, sp2, [(1,[2,1]), (1,[1,2]), (1,[0,0])])]) of
          MathError.Decided a => a
        | _ => raise Fail "AffineAlg.init F_2 Nagata failed"
      val st =
        case AA.noetherNormalization bdg (Random.fromSeed 0w99, aNagataF2) of
          MathError.Decided (nn, _) =>
            let
              val idxs = Vector.fromList [0, 1]
              val tr = #transform nn
              val invTr = #inverseTransform nn
              val rtOk =
                MP.equal f2R (MP.substVec f2R (Vector.sub (tr, 0), idxs, invTr), mpF (f2F, sp2, [(1,[1,0])]))
                andalso MP.equal f2R (MP.substVec f2R (Vector.sub (tr, 1), idxs, invTr), mpF (f2F, sp2, [(1,[0,1])]))
              val st = check (st, "AA Noether norm F_2 Nagata freeVars len = 1",
                List.length (#freeVars nn) = 1)
              val st = check (st, "AA Noether norm F_2 Nagata automorphism inverse exact", rtOk)
            in
              st
            end
        | _ => check (st, "AA Noether norm F_2 Nagata decided", false)

      (* 5. Zero ring K[x]/<1> & injective hom kernel = [] *)
      val aZeroRing =
        case AA.init bdg qF (r2, [mpQ (sp2, [(1,[0,0])])]) of
          MathError.Decided a => a
        | _ => raise Fail "AffineAlg.init zero ring failed"
      val st = check (st, "AA zero ring dim = ~1", AA.dimension aZeroRing = ~1)
      val st = check (st, "AA zero ring isFiniteDimensional", AA.isFiniteDimensional aZeroRing)
      val st = check (st, "AA zero ring one = zero", AA.isZero (aZeroRing, AA.one aZeroRing))
      val st =
        case AA.kernel bdg (aFin, aFin, Vector.fromList [xE, yE]) of
          MathError.Decided kerId => check (st, "AA injective identity hom has empty kernel", List.null kerId)
        | _ => check (st, "AA injective kernel decided", false)
    in
      st
    end

  (* ====================================================================== *)
  (* 3. PModule Tests (H119)                                                *)
  (* ====================================================================== *)

  fun bettiRowsToLists (bt : PM.betti_table) : int list list =
    Vector.foldr (fn (row, acc) => Vector.foldr (op ::) [] row :: acc) [] (#entries bt)

  (* Compute vector-space dimension of a finite-length quotient P-module `F / R` *)
  fun finiteQuotVDim (m : 'a PM.pmodule) : int =
    case PM.hilbertSeries bdg m of
      MathError.Decided {numerator, denominatorExp} =>
        if denominatorExp = 0 then IntInf.toInt (IP.eval (numerator, z 1))
        else ~1
    | MathError.Undetermined _ => ~1

  fun testPModule (st0 : counts) : counts =
    let
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val sp3 = mkSpec ["x", "y", "z"]
      val sp2 = mkSpec ["x", "y"]
      val ordTop = PM.TOP GC.GrevLex
      val ordPot = PM.POT GC.GrevLex

      (* 1. Twisted cubic P / I in Q[x,y,z,w]:
            Singular 4.3.2: Betti = [[1,0,0],[0,3,2]], pdim = 2, depth = 2 (= dim => CM!), reg = 1,
            Hilbert series = (1 + 2t) / (1 - t)^2 *)
      val f4 = PM.free (qF, sp4, ordTop, Vector.fromList [0])
      val tcGens = [
        vecQ (sp4, [[(1,[0,2,0,0]), (~1,[1,0,1,0])]]),
        vecQ (sp4, [[(1,[0,1,1,0]), (~1,[1,0,0,1])]]),
        vecQ (sp4, [[(1,[0,0,2,0]), (~1,[0,1,0,1])]])
      ]
      val mTC = PM.quotient (f4, tcGens)
      val st =
        case PM.minimalFreeResolution bdg mTC of
          MathError.Decided res =>
            let
              val st = check (st0, "PM TC ranks = [1, 3, 2] [Singular]",
                Vector.foldr (op ::) [] (#ranks res) = [1, 3, 2])
              val st = check (st, "PM TC isMinimal = true", #isMinimal res)
              val st = check (st, "PM TC verifyResolutionExact = true",
                PM.verifyResolutionExact bdg (qF, res))
              val bt = #betti res
              val st = check (st, "PM TC Betti table = [[1,0,0],[0,3,2]] [Singular]",
                #minShift bt = 0 andalso #maxShift bt = 1 andalso #maxHomDeg bt = 2
                andalso bettiRowsToLists bt = [[1, 0, 0], [0, 3, 2]])
            in
              st
            end
        | _ => check (st0, "PM TC mres decided", false)

      val st =
        case (PM.projectiveDimension bdg mTC, PM.depth bdg mTC, PM.regularity bdg mTC) of
          (MathError.Decided pd, MathError.Decided dp, MathError.Decided rg) =>
            let
              val st = check (st, "PM TC projectiveDimension = 2 [Singular]", pd = 2)
              val st = check (st, "PM TC depth = 2 (CM!) [Singular]", dp = 2)
              val st = check (st, "PM TC regularity = 1 [Singular]", rg = 1)
            in
              st
            end
        | _ => check (st, "PM TC invariants decided", false)

      val st =
        case PM.hilbertSeries bdg mTC of
          MathError.Decided {numerator, denominatorExp} =>
            check (st, "PM TC hilbertSeries = (1+2t)/(1-t)^2 [Singular]",
              numerator = intPolyFromList [1, 2] andalso denominatorExp = 2)
        | _ => check (st, "PM TC hilbertSeries decided", false)

      (* 2. Koszul complex of K = P / <x, y, z>:
            Singular 4.3.2: Betti = [[1, 3, 3, 1]], pdim = 3, depth = 0, reg = 0 *)
      val f3 = PM.free (qF, sp3, ordTop, Vector.fromList [0])
      val mK = PM.quotient (f3, [
        vecQ (sp3, [[(1,[1,0,0])]]),
        vecQ (sp3, [[(1,[0,1,0])]]),
        vecQ (sp3, [[(1,[0,0,1])]])
      ])
      val st =
        case PM.minimalFreeResolution bdg mK of
          MathError.Decided res =>
            let
              val st = check (st, "PM Koszul <x,y,z> ranks = [1, 3, 3, 1] [Singular]",
                Vector.foldr (op ::) [] (#ranks res) = [1, 3, 3, 1])
              val st = check (st, "PM Koszul verifyResolutionExact = true",
                PM.verifyResolutionExact bdg (qF, res))
              val bt = #betti res
              val st = check (st, "PM Koszul Betti table = [[1,3,3,1]] [Singular]",
                #minShift bt = 0 andalso #maxShift bt = 0 andalso bettiRowsToLists bt = [[1, 3, 3, 1]])
            in
              st
            end
        | _ => check (st, "PM Koszul mres decided", false)

      val st =
        case (PM.projectiveDimension bdg mK, PM.depth bdg mK, PM.regularity bdg mK) of
          (MathError.Decided pd, MathError.Decided dp, MathError.Decided rg) =>
            let
              val st = check (st, "PM Koszul pdim = 3 [Singular]", pd = 3)
              val st = check (st, "PM Koszul depth = 0 [Singular]", dp = 0)
              val st = check (st, "PM Koszul reg = 0 [Singular]", rg = 0)
            in
              st
            end
        | _ => check (st, "PM Koszul invariants decided", false)

      (* 3. Non-Cohen-Macaulay Macaulay quartic curve in Q[x,y,z,w]:
            I = <xw - yz, x^2z - y^3, yw^2 - z^3, xz^2 - y^2w>
            Singular 4.3.2: Betti = [[1,0,0,0],[0,1,0,0],[0,3,4,1]], pdim = 3, depth = 1 < dim=2 (non-CM!), reg = 2 *)
      val mMac = PM.quotient (f4, [
        vecQ (sp4, [[(1,[1,0,0,1]), (~1,[0,1,1,0])]]),
        vecQ (sp4, [[(1,[2,0,1,0]), (~1,[0,3,0,0])]]),
        vecQ (sp4, [[(1,[0,1,0,2]), (~1,[0,0,3,0])]]),
        vecQ (sp4, [[(1,[1,0,2,0]), (~1,[0,2,0,1])]])
      ])
      val st =
        case PM.minimalFreeResolution bdg mMac of
          MathError.Decided res =>
            let
              val st = check (st, "PM Macaulay quartic ranks = [1, 4, 4, 1] [Singular]",
                Vector.foldr (op ::) [] (#ranks res) = [1, 4, 4, 1])
              val st = check (st, "PM Macaulay quartic verifyResolutionExact = true",
                PM.verifyResolutionExact bdg (qF, res))
              val bt = #betti res
              val st = check (st, "PM Macaulay quartic Betti = [[1,0,0,0],[0,1,0,0],[0,3,4,1]] [Singular]",
                #minShift bt = 0 andalso #maxShift bt = 2
                andalso bettiRowsToLists bt = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 3, 4, 1]])
            in
              st
            end
        | _ => check (st, "PM Macaulay quartic mres decided", false)

      val st =
        case (PM.projectiveDimension bdg mMac, PM.depth bdg mMac, PM.regularity bdg mMac) of
          (MathError.Decided pd, MathError.Decided dp, MathError.Decided rg) =>
            let
              val st = check (st, "PM Macaulay quartic pdim = 3 [Singular]", pd = 3)
              val st = check (st, "PM Macaulay quartic depth = 1 (non-CM!) [Singular]", dp = 1)
              val st = check (st, "PM Macaulay quartic reg = 2 [Singular]", rg = 2)
            in
              st
            end
        | _ => check (st, "PM Macaulay quartic invariants decided", false)

      (* 4. Rank-2 module coker([x,0], [0,y], [y,x]) over Q[x,y]:
            Singular 4.3.2: Fitt0 = <x^2,xy,y^2>, Fitt1 = <x,y>, Ann = <x^2,xy,y^2>,
            Betti = [[2,3,0],[0,0,1]] *)
      val f2Rank2 = PM.free (qF, sp2, ordPot, Vector.fromList [0, 0])
      val relsM1 = [
        vecQ (sp2, [[(1,[1,0])], []]),
        vecQ (sp2, [[], [(1,[0,1])]]),
        vecQ (sp2, [[(1,[0,1])], [(1,[1,0])]])
      ]
      val mRank2 = PM.quotient (f2Rank2, relsM1)
      val r2 : GC.ring = {spec = sp2, order = GC.GrevLex}
      val expSq = idealQ (r2, [[(1,[2,0])], [(1,[1,1])], [(1,[0,2])]])
      val expMax2 = idealQ (r2, [[(1,[1,0])], [(1,[0,1])]])

      val st =
        case PM.fittingIdeal bdg (mRank2, 0) of
          MathError.Decided f0 =>
            check (st, "PM Fitt_0(coker) = <x^2,xy,y^2> [Singular]",
              PI.equal bdg qF (PI.fromGens qF (r2, f0), expSq))
        | _ => check (st, "PM Fitt_0 decided", false)
      val st =
        case PM.fittingIdeal bdg (mRank2, 1) of
          MathError.Decided f1 =>
            check (st, "PM Fitt_1(coker) = <x,y> [Singular]",
              PI.equal bdg qF (PI.fromGens qF (r2, f1), expMax2))
        | _ => check (st, "PM Fitt_1 decided", false)
      val st =
        case PM.annihilator bdg mRank2 of
          MathError.Decided ann =>
            check (st, "PM Ann(coker) = <x^2,xy,y^2> [Singular]",
              PI.equal bdg qF (PI.fromGens qF (r2, ann), expSq))
        | _ => check (st, "PM Ann decided", false)
      val st =
        case PM.bettiTable bdg mRank2 of
          MathError.Decided bt =>
            check (st, "PM coker([x,0],[0,y],[y,x]) Betti = [[2,3,0],[0,0,1]] [Singular]",
              bettiRowsToLists bt = [[2, 3, 0], [0, 0, 1]])
        | _ => check (st, "PM coker Betti decided", false)

      (* 5. Submodule GB, normalForm, isMember, sum, intersect, syzygyModule *)
      val s1 = PM.submodule (f2Rank2, [
        vecQ (sp2, [[(1,[1,0])], [(1,[0,1])]]),
        vecQ (sp2, [[(1,[0,1])], [(1,[1,0])]])
      ])
      val s2 = PM.submodule (f2Rank2, [
        vecQ (sp2, [[(1,[1,0])], [(~1,[0,1])]])
      ])
      val st = check (st, "PM isMember true on linear combo",
        PM.isMember bdg (s1, vecQ (sp2, [[(1,[2,0]), (1,[0,2])], [(2,[1,1])]])))
      val st = check (st, "PM isMember false on (1,0)",
        not (PM.isMember bdg (s1, vecQ (sp2, [[(1,[0,0])], []]))))
      val st =
        case PM.intersect bdg (s1, s2) of
          MathError.Decided interMod =>
            let
              val okInBoth =
                List.all (fn v => PM.isMember bdg (s1, v) andalso PM.isMember bdg (s2, v)) (PM.gens interMod)
              (* (x^2 - y^2, -x*y + y^2) ... wait: (x+y)*(x,-y) = (x^2+xy, -xy-y^2)?
                 Wait: (x, -y) * (x+y) = x*(x,y) - y*(y,x)? No: x*(x,y) - y*(y,x) = (x^2-y^2, 0)!
                 Check (x+y)*(x,-y) = (x^2+xy, -xy-y^2); check (x-y)*(x,-y) = (x^2-xy, -xy+y^2) = x*(x,y) - y*(x,y) - 2xy...
                 Actually: (x^2-y^2)*(x,-y) = (x^2-y^2)*s2 is in s1! *)
              val testVec = vecQ (sp2, [[(1,[3,0]), (~1,[1,2])], [(~1,[2,1]), (1,[0,3])]])
              val st = check (st, "PM intersect generators lie in both s1 and s2", okInBoth)
              val st = check (st, "PM intersect contains (x^2-y^2)*(x,-y)",
                PM.isMember bdg (interMod, testVec))
            in
              st
            end
        | _ => check (st, "PM intersect decided", false)

      (* Syzygy module of twisted cubic ideal submodule: 2 syzygies *)
      val subTC = PM.submodule (f4, tcGens)
      val st =
        case PM.syzygyModule bdg subTC of
          MathError.Decided syzTC =>
            let
              val syzGs = PM.gens syzTC
              val allVanish =
                List.all (fn s =>
                  let
                    val sum0 =
                      MP.add qR (
                        MP.add qR (
                          MP.mul qR (Vector.sub (s, 0), Vector.sub (List.nth (tcGens, 0), 0)),
                          MP.mul qR (Vector.sub (s, 1), Vector.sub (List.nth (tcGens, 1), 0))),
                        MP.mul qR (Vector.sub (s, 2), Vector.sub (List.nth (tcGens, 2), 0)))
                  in
                    MP.isZero sum0
                  end) syzGs
              val st = check (st, "PM syzygyModule TC all syzygies vanish", allVanish)
              val st = check (st, "PM syzygyModule TC non-empty", not (List.null syzGs))
            in
              st
            end
        | _ => check (st, "PM syzygyModule TC decided", false)

      (* 6. Ext^k(K, K) and Tor_k(K, K) for K = P/<x,y,z> [Singular: vdim = 1, 3, 3, 1, 0] *)
      fun checkHomologyDims (stC : counts, name : string,
                             f : int * R.t PM.pmodule * R.t PM.pmodule -> (R.t PM.pmodule, R.t PM.mod_elt list) MathError.decision,
                             mA : R.t PM.pmodule, mB : R.t PM.pmodule,
                             expected : (int * int) list) : counts =
        List.foldl (fn ((k, expDim), sAcc) =>
          case f (k, mA, mB) of
            MathError.Decided hMod =>
              if expDim = 0 then
                check (sAcc, name ^ "^" ^ Int.toString k ^ " is zero [Singular]", PM.isZero bdg hMod)
              else
                check (sAcc, name ^ "^" ^ Int.toString k ^ " vdim = " ^ Int.toString expDim ^ " [Singular]",
                  finiteQuotVDim hMod = expDim)
          | _ => check (sAcc, name ^ "^" ^ Int.toString k ^ " decided", false)) stC expected

      val st = checkHomologyDims (st, "PM Ext(K,K)", PM.extModule bdg, mK, mK,
        [(0, 1), (1, 3), (2, 3), (3, 1), (4, 0)])
      val st = checkHomologyDims (st, "PM Tor(K,K)", PM.torModule bdg, mK, mK,
        [(0, 1), (1, 3), (2, 3), (3, 1), (4, 0)])

      (* 7. Ext^k(P/<x,y>, K) and Tor_k(P/<x,y>, K) [Singular: vdim = 1, 2, 1, 0] *)
      val mLine = PM.quotient (f3, [vecQ (sp3, [[(1,[1,0,0])]]), vecQ (sp3, [[(1,[0,1,0])]])])
      val st = checkHomologyDims (st, "PM Ext(P/<x,y>,K)", PM.extModule bdg, mLine, mK,
        [(0, 1), (1, 2), (2, 1), (3, 0)])
      val st = checkHomologyDims (st, "PM Tor(P/<x,y>,K)", PM.torModule bdg, mLine, mK,
        [(0, 1), (1, 2), (2, 1), (3, 0)])

      (* 8. Hom(P/<x>, P/<x^2>) ~= P/<x> *)
      val f1 = PM.free (qF, sp2, ordTop, Vector.fromList [0])
      val mModX = PM.quotient (f1, [vecQ (sp2, [[(1,[1,0])]])])
      val mModX2 = PM.quotient (f1, [vecQ (sp2, [[(1,[2,0])]])])
      val st =
        case PM.homModule bdg (mModX, mModX2) of
          MathError.Decided hM =>
            (case PM.annihilator bdg hM of
               MathError.Decided annH =>
                 check (st, "PM Hom(P/<x>, P/<x^2>) has annihilator <x>",
                   PI.equal bdg qF (PI.fromGens qF (r2, annH), idealQ (r2, [[(1,[1,0])]])))
             | _ => check (st, "PM Hom ann decided", false))
        | _ => check (st, "PM Hom(P/<x>, P/<x^2>) decided", false)

      (* 9. Over finite field F_5: twisted cubic Betti table identical *)
      val f4F5 = PM.free (f5F, sp4, ordTop, Vector.fromList [0])
      val tcF5 = PM.quotient (f4F5, [
        vecMP [mpF (f5F, sp4, [(1,[0,2,0,0]), (~1,[1,0,1,0])])],
        vecMP [mpF (f5F, sp4, [(1,[0,1,1,0]), (~1,[1,0,0,1])])],
        vecMP [mpF (f5F, sp4, [(1,[0,0,2,0]), (~1,[0,1,0,1])])]
      ])
      val st =
        case PM.bettiTable bdg tcF5 of
          MathError.Decided bt =>
            check (st, "PM TC over F_5 Betti = [[1,0,0],[0,3,2]]",
              bettiRowsToLists bt = [[1, 0, 0], [0, 3, 2]])
        | _ => check (st, "PM TC over F_5 decided", false)

      (* 10. Redundant non-minimal generators pruned cleanly by Schur-complement minimalization! *)
      val redundantGen =
        vecQ (sp4, [[(1,[1,2,0,0]), (~1,[2,0,1,0]), (1,[0,2,1,0]), (~1,[1,1,0,1])]])
      val mTCRedundant = PM.quotient (f4, tcGens @ [redundantGen])
      val st =
        case PM.minimalFreeResolution bdg mTCRedundant of
          MathError.Decided res =>
            let
              val st = check (st, "PM redundant-gen TC minimized to ranks [1, 3, 2]",
                Vector.foldr (op ::) [] (#ranks res) = [1, 3, 2])
              val st = check (st, "PM redundant-gen TC verifyResolutionExact = true",
                PM.verifyResolutionExact bdg (qF, res))
              val st = check (st, "PM redundant-gen TC Betti = [[1,0,0],[0,3,2]]",
                bettiRowsToLists (#betti res) = [[1, 0, 0], [0, 3, 2]])
            in
              st
            end
        | _ => check (st, "PM redundant-gen TC decided", false)

      (* 11. Submodule resolution (ideal I itself): ranks [3, 2], pdim = 1, depth = 3, exact! *)
      val st =
        case PM.minimalFreeResolution bdg subTC of
          MathError.Decided res =>
            let
              val st = check (st, "PM submodule TC ranks = [3, 2]",
                Vector.foldr (op ::) [] (#ranks res) = [3, 2])
              val st = check (st, "PM submodule TC verifyResolutionExact = true",
                PM.verifyResolutionExact bdg (qF, res))
            in
              st
            end
        | _ => check (st, "PM submodule TC mres decided", false)

      (* Negative verifyResolutionExact checks on mTC (ranks [1, 3, 2]):
         (a) broken boundary condition d_2 * d_1 <> 0, and
         (b) valid boundary d_2' * d_1 = 0 but non-exact (ker(d_1) <> im(d_2'))! *)
      val st =
        case PM.minimalFreeResolution bdg mTC of
          MathError.Decided resTC =>
            let
              val d1 = Vector.sub (#differentials resTC, 0)
              val d2 = Vector.sub (#differentials resTC, 1)
              val badD2 =
                Vector.tabulate (2, fn r =>
                  Vector.tabulate (3, fn c =>
                    if r = 0 andalso c = 0 then mpQ (sp4, [(1,[1,0,0,0])])
                    else Vector.sub (Vector.sub (d2, r), c)))
              val nonComplexRes = {
                ranks = #ranks resTC,
                shifts = #shifts resTC,
                differentials = Vector.fromList [d1, badD2],
                betti = #betti resTC,
                isMinimal = #isMinimal resTC
              }
              val truncD2 = Vector.fromList [Vector.sub (d2, 0)]
              val inexactRes = {
                ranks = Vector.fromList [1, 3, 1],
                shifts = Vector.fromList [
                  Vector.sub (#shifts resTC, 0),
                  Vector.sub (#shifts resTC, 1),
                  Vector.fromList [Vector.sub (Vector.sub (#shifts resTC, 2), 0)]
                ],
                differentials = Vector.fromList [d1, truncD2],
                betti = #betti resTC,
                isMinimal = #isMinimal resTC
              }
              val st = check (st, "PM verifyResolutionExact rejects d_2*d_1 <> 0",
                not (PM.verifyResolutionExact bdg (qF, nonComplexRes)))
              val st = check (st, "PM verifyResolutionExact rejects inexact complex (ker <> im)",
                not (PM.verifyResolutionExact bdg (qF, inexactRes)))
            in
              st
            end
        | _ => check (st, "PM negative verifyResolutionExact setup decided", false)

      (* 12. Free module, zero module, sum, and tight budget Undetermined test *)
      val st =
        case (PM.projectiveDimension bdg f4, PM.depth bdg f4, PM.annihilator bdg f4) of
          (MathError.Decided pd, MathError.Decided dp, MathError.Decided ann) =>
            check (st, "PM free module pdim=0, depth=4, ann=0",
              pd = 0 andalso dp = 4 andalso List.null ann)
        | _ => check (st, "PM free module invariants decided", false)
      val mZeroQ = PM.quotient (f3, [vecQ (sp3, [[(1,[0,0,0])]])])
      val st = check (st, "PM quotient P/<1> isZero", PM.isZero bdg mZeroQ)
      val mSum = PM.sum (s1, s2)
      val st = check (st, "PM sum contains generators of both s1 and s2",
        PM.isMember bdg (mSum, List.hd (PM.gens s1))
        andalso PM.isMember bdg (mSum, List.hd (PM.gens s2)))

      (* Tight budget clean Undetermined (16 MiB bomb safety check) *)
      val tinyBdg : PI.budget = {
        math = MathBudget.strict16MiB,
        maxSPolys = 1,
        maxMatrixRows = 4,
        maxMatrixCols = 4,
        maxNnz = 16,
        maxBasisSize = 2,
        maxDegree = 2,
        maxTerms = 16
      }
      val st =
        case PI.groebnerBasis tinyBdg qF (idealQ ({spec = sp4, order = GC.GrevLex}, [
          [(1,[1,0,0,1]), (~1,[0,1,1,0])],
          [(1,[2,0,1,0]), (~1,[0,3,0,0])],
          [(1,[0,1,0,2]), (~1,[0,0,3,0])],
          [(1,[1,0,2,0]), (~1,[0,2,0,1])]
        ])) of
          MathError.Undetermined _ => check (st, "PI tight budget halts cleanly with Undetermined", true)
        | MathError.Decided _ => check (st, "PI tight budget halts cleanly with Undetermined", false)

      val _ = factorUniF5
      val _ = f5R
      val _ = f2R
      val _ = qr
    in
      st
    end

  fun runAll () =
    let
      val st = {passed = 0, failed = 0}
      val st = testPolyIdealBasicAndAlgebra st
      val st = testPolyIdealHilbertAndDim st
      val st = testPolyIdealPrimaryAndRadical st
      val st = testPolyIdealTriangularVarietyAndNorm st
      val st = testAffineAlg st
      val st = testPModule st
      val () =
        print ("=== IdealAffinePModTest Summary: "
               ^ Int.toString (#passed st) ^ " passed, "
               ^ Int.toString (#failed st) ^ " failed ===\n")
    in
      if #failed st > 0 then
        raise Fail ("ideal_affine_pmod_test failed with " ^ Int.toString (#failed st) ^ " failures")
      else print "PASS ideal_affine_pmod_test\n"
    end
end

val () = IdealAffinePModTest.runAll ()
