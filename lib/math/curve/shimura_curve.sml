(* Arithmetic Fuchsian groups and Shimura curves `X_0^D(N)` from indefinite
   rational quaternion orders via John Voight's algorithm: Eichler hyperbolic
   area, elliptic cycle counts, genus, certified `RealBall` embeddings into
   `SL_2(R)` and `SU(1, 1)`, Dirichlet fundamental domains, side-pairing
   generators, and finite presentations in `FpGroup.t` (Magma V2.30 H143).

   Implements: SHIMURA_CURVE *)

structure ShimuraCurve :> SHIMURA_CURVE =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure RE = RealElem
  structure RC = RealConst
  structure QA = QuatAlg

  (* ---- Public Types ---- *)

  type t = {
    alg : QA.quat_q,
    ord : QA.order_q,
    disc : IntInf.int,
    level : IntInf.int
  }

  type sl2_ball = {
    a : RB.t,
    b : RB.t,
    c : RB.t,
    d : RB.t
  }

  type su11_ball = {
    alpha : CB.t,
    beta : CB.t
  }

  type side_pairing = {
    index : int,
    quat : QA.elt_q,
    matrix : sl2_ball,
    su11 : su11_ball,
    startDisc : CB.t,
    endDisc : CB.t,
    startH : CB.t,
    endH : CB.t,
    pairedIndex : int,
    isOrderTwo : bool
  }

  type vertex_cycle = {
    vertices : int list,
    angleSum : RB.t,
    ellipticOrder : int,
    relator : int vector
  }

  type signature_data = {
    genus : int,
    e2 : int,
    e3 : int,
    ellipticOrders : int list,
    areaOverPi : R.t,
    areaBall : RB.t
  }

  type fundamental_domain = {
    curve : t,
    prec : int,
    basepoint : CB.t,
    verticesDisc : CB.t vector,
    verticesH : CB.t vector,
    sides : side_pairing vector,
    angles : RB.t vector,
    vertexCycles : vertex_cycle list,
    gaussBonnetArea : RB.t,
    expectedArea : RB.t,
    areaCertified : bool,
    presentation : FpGroup.t
  }

  (* ---- Integer helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun powInt (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  (* ---- Construction and exact Eichler invariants ---- *)

  fun init (alg : QA.quat_q, ord : QA.order_q) : t =
    let
      val () =
        if QA.isDefiniteQ alg then
          MathError.raiseError (MathError.Domain, "ShimuraCurve.init",
            "quaternion algebra must be indefinite")
        else ()
      val disc = QA.discriminantQ alg
      val () =
        if disc <= oneI then
          MathError.raiseError (MathError.Domain, "ShimuraCurve.init",
            "quaternion algebra must be a division algebra (D > 1)")
        else ()
      val () =
        if QA.paramsQ (QA.orderAlgQ ord) <> QA.paramsQ alg then
          MathError.raiseError (MathError.RingMismatch, "ShimuraCurve.init",
            "order does not belong to the given quaternion algebra")
        else ()
      val () =
        if not (QA.isEichlerOrderQ ord) then
          MathError.raiseError (MathError.Domain, "ShimuraCurve.init",
            "order must be an Eichler order")
        else ()
      val level = QA.orderLevelQ ord
    in
      {alg = alg, ord = ord, disc = disc, level = level}
    end

  fun fromDiscLevel (disc : IntInf.int, level : IntInf.int) : t =
    let
      val () =
        if IntInf.<= (disc, oneI) orelse IntInf.< (level, oneI) then
          MathError.raiseError (MathError.Domain, "ShimuraCurve.fromDiscLevel",
            "require disc > 1 and level >= 1")
        else ()
      val () =
        if FactorInt.gcd (disc, level) <> oneI then
          MathError.raiseError (MathError.Domain, "ShimuraCurve.fromDiscLevel",
            "disc and level must be coprime")
        else ()
      val {factors, ...} = FactorInt.factorInt disc
      val () =
        if List.exists (fn (_, e) => e <> 1) factors orelse List.length factors mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "ShimuraCurve.fromDiscLevel",
            "indefinite discriminant must be squarefree with an even number of prime factors")
        else ()
      val primes = List.map #1 factors
      val alg = QA.fromDiscQ (primes, false)
      val oMax = QA.maximalOrderQ alg
      val ord = if level = oneI then oMax else QA.eichlerOrderQ (oMax, level)
    in
      {alg = alg, ord = ord, disc = disc, level = level}
    end

  fun algebra (sc : t) : QA.quat_q = #alg sc
  fun order (sc : t) : QA.order_q = #ord sc
  fun discriminant (sc : t) : IntInf.int = #disc sc
  fun level (sc : t) : IntInf.int = #level sc

  fun eichlerAreaOverPi (sc : t) : R.t =
    let
      val {factors = dFacs, ...} = FactorInt.factorInt (#disc sc)
      val phiD = List.foldl (fn ((p, _), acc) => IntInf.* (acc, IntInf.- (p, oneI))) oneI dFacs
      val psiN =
        if #level sc = oneI then oneI
        else
          let val {factors = nFacs, ...} = FactorInt.factorInt (#level sc) in
            List.foldl (fn ((p, e), acc) =>
              IntInf.* (acc, IntInf.* (IntInf.+ (p, oneI), powInt (p, e - 1)))) oneI nFacs
          end
    in
      R.make (IntInf.* (phiD, psiN), threeI)
    end

  fun eichlerArea (prec : int, sc : t) : RB.t =
    RB.mul prec (RB.fromRational prec (eichlerAreaOverPi sc), RC.pi prec)

  fun ellipticCounts (sc : t) : {e2 : int, e3 : int} =
    let
      val {factors = dFacs, ...} = FactorInt.factorInt (#disc sc)
      val {factors = nFacs, ...} =
        if #level sc = oneI then {sign = 1, factors = [], provenance = MathError.Proven}
        else FactorInt.factorInt (#level sc)
      val e2D = List.foldl (fn ((p, _), acc) =>
        acc * (1 - ArithFn.kronecker (z ~4, p))) 1 dFacs
      val e2N = List.foldl (fn ((p, e), acc) =>
        let
          val localC =
            if p = twoI then (if e = 1 then 1 else 0)
            else 1 + ArithFn.kronecker (z ~4, p)
        in
          acc * localC
        end) 1 nFacs
      val e3D = List.foldl (fn ((p, _), acc) =>
        acc * (1 - ArithFn.kronecker (z ~3, p))) 1 dFacs
      val e3N = List.foldl (fn ((p, e), acc) =>
        let
          val localC =
            if p = threeI then (if e = 1 then 1 else 0)
            else 1 + ArithFn.kronecker (z ~3, p)
        in
          acc * localC
        end) 1 nFacs
    in
      {e2 = e2D * e2N, e3 = e3D * e3N}
    end

  fun genus (sc : t) : int =
    let
      val areaPi = eichlerAreaOverPi sc
      val {e2, e3} = ellipticCounts sc
      val gRat = R.- (R.- (R.+ (R.one, R./ (areaPi, R.fromInt 4)),
                           R.make (z e2, fourI)),
                      R.make (z e3, threeI))
    in
      IntInf.toInt (R.num gRat)
    end

  fun curveSignature (prec : int, sc : t) : signature_data =
    let
      val {e2, e3} = ellipticCounts sc
      val areaPi = eichlerAreaOverPi sc
      val ords = List.tabulate (e2, fn _ => 2) @ List.tabulate (e3, fn _ => 3)
    in
      {
        genus = genus sc,
        e2 = e2,
        e3 = e3,
        ellipticOrders = ords,
        areaOverPi = areaPi,
        areaBall = eichlerArea (prec, sc)
      }
    end

  (* ---- Certified SL_2(R) and SU(1, 1) embeddings ---- *)

  fun embedSL2 (prec : int, sc : t, q : QA.elt_q) : sl2_ball =
    let
      val () =
        if prec < 16 then
          MathError.raiseError (MathError.Precision, "ShimuraCurve.embedSL2", "prec must be >= 16")
        else ()
      val (aParam, bParam) = QA.paramsQ (#alg sc)
      val (x0, x1, x2, x3) = QA.toCoordsQ q
      val b0 = RB.fromRational prec x0
      val b1 = RB.fromRational prec x1
      val b2 = RB.fromRational prec x2
      val b3 = RB.fromRational prec x3
    in
      if R.> (aParam, R.zero) then
        let
          val sqA = RB.sqrt prec (RB.fromRational prec aParam)
          val bP = RB.fromRational prec bParam
          val x1s = RB.mul prec (b1, sqA)
          val x3s = RB.mul prec (b3, sqA)
          val m00 = RB.add prec (b0, x1s)
          val m11 = RB.sub prec (b0, x1s)
          val m01 = RB.mul prec (bP, RB.add prec (b2, x3s))
          val m10 = RB.sub prec (b2, x3s)
        in
          {a = m00, b = m01, c = m10, d = m11}
        end
      else
        (* a < 0 and b > 0: swap roles of i and j *)
        let
          val sqB = RB.sqrt prec (RB.fromRational prec bParam)
          val aP = RB.fromRational prec aParam
          val x2s = RB.mul prec (b2, sqB)
          val x3s = RB.mul prec (b3, sqB)
          val m00 = RB.add prec (b0, x2s)
          val m11 = RB.sub prec (b0, x2s)
          val m01 = RB.mul prec (aP, RB.sub prec (b1, x3s))
          val m10 = RB.add prec (b1, x3s)
        in
          {a = m00, b = m01, c = m10, d = m11}
        end
    end

  fun actH (prec : int, m : sl2_ball, zz : CB.t) : CB.t =
    let
      val ca = CB.fromRealBall (#a m)
      val cb = CB.fromRealBall (#b m)
      val cc = CB.fromRealBall (#c m)
      val cd = CB.fromRealBall (#d m)
      val num = CB.add prec (CB.mul prec (ca, zz), cb)
      val den = CB.add prec (CB.mul prec (cc, zz), cd)
    in
      CB.divide prec (num, den)
    end

  fun toUnitDisc (prec : int, p0 : CB.t, zz : CB.t) : CB.t =
    CB.divide prec (CB.sub prec (zz, p0), CB.sub prec (zz, CB.conj p0))

  fun fromUnitDisc (prec : int, p0 : CB.t, w : CB.t) : CB.t =
    CB.divide prec (CB.sub prec (p0, CB.mul prec (CB.conj p0, w)),
                    CB.sub prec (CB.one, w))

  (* Cayley conjugation SL_2(R) -> SU(1, 1) sending p0 in H to 0 in D *)
  fun sl2ToSu11 (prec : int, p0 : CB.t, m : sl2_ball) : su11_ball =
    let
      val y0 = CB.im p0
      val p0Bar = CB.conj p0
      val denom = CB.rect (RB.zero, RB.mul2Exp (y0, oneI)) (* 2*i*y0 *)
      val ca = CB.fromRealBall (#a m)
      val cb = CB.fromRealBall (#b m)
      val cc = CB.fromRealBall (#c m)
      val cd = CB.fromRealBall (#d m)
      val p0AbsSq = CB.fromRealBall (CB.absSq prec p0)
      (* alpha = (c*|p0|^2 - a*conj(p0) + d*p0 - b) / (2*i*y0) *)
      val aNum = CB.sub prec (
                   CB.add prec (
                     CB.sub prec (CB.mul prec (cc, p0AbsSq), CB.mul prec (ca, p0Bar)),
                     CB.mul prec (cd, p0)),
                   cb)
      val alpha = CB.divide prec (aNum, denom)
      (* beta = (-c*p0^2 + (a - d)*p0 + b) / (2*i*y0) *)
      val bNum = CB.add prec (
                   CB.sub prec (
                     CB.mul prec (CB.sub prec (ca, cd), p0),
                     CB.mul prec (cc, CB.sqr prec p0)),
                   cb)
      val beta = CB.divide prec (bNum, denom)
    in
      {alpha = alpha, beta = beta}
    end

  fun actD (prec : int, s : su11_ball, w : CB.t) : CB.t =
    let
      val num = CB.add prec (CB.mul prec (#alpha s, w), #beta s)
      val den = CB.add prec (CB.mul prec (CB.conj (#beta s), w), CB.conj (#alpha s))
    in
      CB.divide prec (num, den)
    end

  (* Canonical sign choice for g in O^1 / {+/- 1} *)
  fun canonQuat (q : QA.elt_q) : QA.elt_q =
    let
      val (x0, x1, x2, x3) = QA.toCoordsQ q
      fun firstNonzero [] = 1
        | firstNonzero (r :: rs) =
            if R.isZero r then firstNonzero rs else R.sign r
    in
      if firstNonzero [x0, x1, x2, x3] < 0 then
        QA.fromCoordsQ (R.~ x0, R.~ x1, R.~ x2, R.~ x3)
      else q
    end

  fun isIdentityPsl (q : QA.elt_q) : bool =
    let val (x0, x1, x2, x3) = QA.toCoordsQ (canonQuat q) in
      x0 = R.one andalso R.isZero x1 andalso R.isZero x2 andalso R.isZero x3
    end

  (* ---- Voight's Normalized Dirichlet Fundamental Domain Algorithm ---- *)

  datatype edge_kind =
      BoundaryArc
    | Geodesic of {
        quat : QA.elt_q,
        matrix : sl2_ball,
        su11 : su11_ball,
        center : CB.t,
        radius : RB.t,
        radiusSq : RB.t
      }

  type poly_edge = {
    vStart : CB.t,
    vEnd : CB.t,
    kind : edge_kind
  }

  fun makeGeodesic (prec : int, sc : t, p0 : CB.t, q : QA.elt_q) : edge_kind option =
    let
      val mat = embedSL2 (prec, sc, q)
      val su = sl2ToSu11 (prec, p0, mat)
      val bAbsSq = CB.absSq prec (#beta su)
    in
      if not (RB.provablyGt (bAbsSq, RB.mul2Exp (RB.one, z ~40))) then NONE
      else
        let
          (* Isometric circle |conj(beta)*w + conj(alpha)| = 1:
             center = -conj(alpha)/conj(beta), radius = 1 / |beta| *)
          val center = CB.neg (CB.divide prec (CB.conj (#alpha su), CB.conj (#beta su)))
          val radSq = RB.inv prec bAbsSq
          val rad = RB.sqrt prec radSq
        in
          SOME (Geodesic {
            quat = q,
            matrix = mat,
            su11 = su,
            center = center,
            radius = rad,
            radiusSq = radSq
          })
        end
    end

  (* Signed distance-squared from isometric circle: > 0 means strictly outside (keep),
     < 0 means strictly inside isometric circle (cut away) *)
  fun circleSignedVal (prec : int, center : CB.t, radSq : RB.t, w : CB.t) : RB.t =
    RB.sub prec (CB.absSq prec (CB.sub prec (w, center)), radSq)

  (* Exact intersection of two isometric circles I1, I2 strictly inside unit disc D *)
  fun intersectCirclesInDisc (prec : int, c1 : CB.t, r1 : RB.t, r1Sq : RB.t,
                              c2 : CB.t, r2 : RB.t, r2Sq : RB.t) : CB.t option =
    let
      val d = CB.sub prec (c2, c1)
      val dSq = CB.absSq prec d
      val dist = RB.sqrt prec dSq
      val sumR = RB.add prec (r1, r2)
      val diffR = RB.abs (RB.sub prec (r1, r2))
    in
      if not (RB.provablyGt (dist, diffR) andalso RB.provablyLt (dist, sumR)) then NONE
      else
        let
          val a = RB.divide prec (RB.add prec (RB.sub prec (r1Sq, r2Sq), dSq),
                                  RB.mul2Exp (dist, oneI))
          val hSq = RB.sub prec (r1Sq, RB.sqr prec a)
        in
          if not (RB.provablyGt (hSq, RB.zero)) then NONE
          else
            let
              val h = RB.sqrt prec hSq
              val base = CB.add prec (c1, CB.scale prec (RB.divide prec (a, dist), d))
              val perp = CB.scale prec (RB.divide prec (h, dist), CB.mulI d)
              val p1 = CB.add prec (base, perp)
              val p2 = CB.sub prec (base, perp)
              val n1 = CB.absSq prec p1
              val n2 = CB.absSq prec p2
            in
              if RB.provablyLt (n1, RB.one) then SOME p1
              else if RB.provablyLt (n2, RB.one) then SOME p2
              else
                (* Fallback: pick the one with smaller midpoint modulus *)
                if RB.toReal n1 <= RB.toReal n2 then SOME p1 else SOME p2
            end
        end
    end

  (* Intersection of isometric circle (c, r) orthogonal to unit circle with unit circle |w|=1:
     w = c * (1 +/- i*r) / |c|^2. Pick the point lying on CCW boundary arc [vStart, vEnd]. *)
  fun intersectCircleBoundary (prec : int, c : CB.t, r : RB.t,
                               vStart : CB.t, vEnd : CB.t) : CB.t =
    let
      val cAbsSq = CB.absSq prec c
      val w1 = CB.scale prec (RB.inv prec cAbsSq,
                              CB.mul prec (c, CB.rect (RB.one, r)))
      val w2 = CB.scale prec (RB.inv prec cAbsSq,
                              CB.mul prec (c, CB.rect (RB.one, RB.neg r)))
      (* Check which of w1, w2 lies CCW between arg(vStart) and arg(vEnd) *)
      val pi2 = 2.0 * 3.141592653589793
      fun normAngle a =
        if a < 0.0 then normAngle (a + pi2)
        else if a >= pi2 then normAngle (a - pi2)
        else a
      fun ang z = normAngle (RB.toReal (CB.arg prec z))
      val a0 = ang vStart
      val a1 = ang vEnd
      val span = normAngle (a1 - a0)
      val d1 = normAngle (ang w1 - a0)
      val d2 = normAngle (ang w2 - a0)
    in
      if d1 <= span + 1.0e~6 andalso (d2 > span + 1.0e~6 orelse d1 <= d2) then w1
      else w2
    end

  fun intersectEdgeWithCircle (prec : int, edge : poly_edge,
                               c : CB.t, r : RB.t, rSq : RB.t) : CB.t option =
    case #kind edge of
      BoundaryArc => SOME (intersectCircleBoundary (prec, c, r, #vStart edge, #vEnd edge))
    | Geodesic g => intersectCirclesInDisc (prec, #center g, #radius g, #radiusSq g, c, r, rSq)

  fun ballClose (prec : int, z1 : CB.t, z2 : CB.t) : bool =
    let
      val d = CB.abs prec (CB.sub prec (z1, z2))
      val tol = RB.mul2Exp (RB.one, z (~(prec div 3)))
    in
      RB.toReal d < RB.toReal tol
    end

  (* Clip current counterclockwise hyperbolic polygon against exterior half-plane of gamma *)
  fun clipPolygon (prec : int, edges : poly_edge list, gKind : edge_kind) : poly_edge list * bool =
    case gKind of
      BoundaryArc => (edges, false)
    | Geodesic g =>
        let
          val c = #center g
          val r = #radius g
          val rSq = #radiusSq g
          val eps = RB.toReal (RB.mul2Exp (RB.one, z (~(prec div 2))))
          (* Classify each vertex: +1 strictly outside (keep), 0 on circle, ~1 strictly inside (cut) *)
          fun classify w =
            let val sv = RB.toReal (circleSignedVal (prec, c, rSq, w)) in
              if sv < ~eps then ~1
              else if sv > eps then 1
              else 0
            end
          val verts = List.map #vStart edges
          val signs = List.map classify verts
          val hasNeg = List.exists (fn s => s < 0) signs
          val hasPos = List.exists (fn s => s > 0) signs
        in
          if not hasNeg orelse not hasPos then (edges, false)
          else
            (* Walk edges; collect surviving segments and entry/exit intersection vertices *)
            let
              val n = List.length edges
              val edgeVec = Vector.fromList edges
              val signVec = Vector.fromList signs
              (* Find an edge whose start is >= 0 and previous start is < 0 (or first >= 0) *)
              fun findStart i =
                if i >= n then 0
                else
                  let
                    val sCur = Vector.sub (signVec, i)
                    val sPrev = Vector.sub (signVec, (i + n - 1) mod n)
                  in
                    if sCur >= 0 andalso sPrev < 0 then i else findStart (i + 1)
                  end
              val startIdx = findStart 0
              (* Walk around starting from startIdx; we know startIdx is at or right after exit point *)
              fun build (step, outEdges, enterPtOpt, exitPtOpt) =
                if step >= n then (List.rev outEdges, enterPtOpt, exitPtOpt)
                else
                  let
                    val idx = (startIdx + step) mod n
                    val e = Vector.sub (edgeVec, idx)
                    val s0 = Vector.sub (signVec, idx)
                    val s1 = Vector.sub (signVec, (idx + 1) mod n)
                  in
                    if s0 >= 0 andalso s1 >= 0 then
                      build (step + 1, e :: outEdges, enterPtOpt, exitPtOpt)
                    else if s0 >= 0 andalso s1 < 0 then
                      (* Entering the cut-away region *)
                      let
                        val pt =
                          if s0 = 0 then #vStart e
                          else
                            (case intersectEdgeWithCircle (prec, e, c, r, rSq) of
                              SOME p => p
                            | NONE => #vStart e)
                        val out' =
                          if ballClose (prec, #vStart e, pt) then outEdges
                          else {vStart = #vStart e, vEnd = pt, kind = #kind e} :: outEdges
                      in
                        build (step + 1, out', SOME pt, exitPtOpt)
                      end
                    else if s0 < 0 andalso s1 >= 0 then
                      (* Exiting the cut-away region *)
                      let
                        val pt =
                          if s1 = 0 then #vEnd e
                          else
                            (case intersectEdgeWithCircle (prec, e, c, r, rSq) of
                              SOME p => p
                            | NONE => #vEnd e)
                        val newG =
                          case enterPtOpt of
                            SOME ep =>
                              if ballClose (prec, ep, pt) then outEdges
                              else {vStart = ep, vEnd = pt, kind = gKind} :: outEdges
                          | NONE => outEdges
                        val out' =
                          if ballClose (prec, pt, #vEnd e) then newG
                          else {vStart = pt, vEnd = #vEnd e, kind = #kind e} :: newG
                      in
                        build (step + 1, out', NONE, SOME pt)
                      end
                    else
                      (* Completely inside cut-away region: drop *)
                      build (step + 1, outEdges, enterPtOpt, exitPtOpt)
                  end
              val (rawEdges, enterRem, _) = build (0, [], NONE, NONE)
              (* Handle wrap-around if exit occurred at step = 0 before enter *)
              val finalEdges =
                case (enterRem, rawEdges) of
                  (SOME ep, firstE :: _) =>
                    if ballClose (prec, ep, #vStart firstE) then rawEdges
                    else rawEdges @ [{vStart = ep, vEnd = #vStart firstE, kind = gKind}]
                | _ => rawEdges
            in
              if List.length finalEdges < 3 then (edges, false)
              else (finalEdges, true)
            end
        end

  (* Initial full unit disc represented by 4 CCW quarter boundary arcs *)
  fun initialDiscPolygon () : poly_edge list =
    let
      val e0 = CB.one
      val e1 = CB.i
      val e2 = CB.neg CB.one
      val e3 = CB.neg CB.i
    in
      [
        {vStart = e0, vEnd = e1, kind = BoundaryArc},
        {vStart = e1, vEnd = e2, kind = BoundaryArc},
        {vStart = e2, vEnd = e3, kind = BoundaryArc},
        {vStart = e3, vEnd = e0, kind = BoundaryArc}
      ]
    end

  fun hasBoundaryEdge (edges : poly_edge list) : bool =
    List.exists (fn e => case #kind e of BoundaryArc => true | Geodesic _ => false) edges

  (* Interior hyperbolic angle at vertex between prevEdge and curEdge *)
  fun vertexAngle (prec : int, prevEdge : poly_edge, curEdge : poly_edge) : RB.t =
    case (#kind prevEdge, #kind curEdge) of
      (Geodesic g1, Geodesic g2) =>
        let
          val v = #vStart curEdge
          val n1 = CB.scale prec (RB.inv prec (#radius g1), CB.sub prec (v, #center g1))
          val n2 = CB.scale prec (RB.inv prec (#radius g2), CB.sub prec (v, #center g2))
          val dot = RB.add prec (RB.mul prec (CB.re n1, CB.re n2),
                                 RB.mul prec (CB.im n1, CB.im n2))
          val negDot = RB.neg dot
          (* Clamp slightly if ball grazes +/- 1 *)
          val clamped =
            if RB.toReal negDot > 1.0 then RB.one
            else if RB.toReal negDot < ~1.0 then RB.negOne
            else negDot
        in
          RE.acos prec clamped
        end
    | _ => RB.zero

  fun polygonAnglesAndArea (prec : int, edges : poly_edge list) : RB.t vector * RB.t =
    let
      val n = List.length edges
      val ev = Vector.fromList edges
      val angs = Vector.tabulate (n, fn i =>
        vertexAngle (prec, Vector.sub (ev, (i + n - 1) mod n), Vector.sub (ev, i)))
      val sumAng = Vector.foldl (fn (a, acc) => RB.add prec (acc, a)) RB.zero angs
      val area = RB.sub prec (RB.mul prec (RB.fromInt (n - 2), RC.pi prec), sumAng)
    in
      (angs, area)
    end

  (* Enumerate short norm-1 elements in O_{D,N}^1 using majorant Gram matrix + Fincke-Pohst *)
  fun enumerateShortUnits (prec : int, sc : t, p0 : CB.t,
                           normBound : IntInf.int, maxVecs : int) : QA.elt_q list =
    let
      val alg = #alg sc
      val basis = QA.orderBasisQ (#ord sc)
      val x0 = CB.re p0
      val y0 = CB.im p0
      val sqY = RB.sqrt prec y0
      val invSqY = RB.inv prec sqY
      (* Conjugate SL_2(R) basis matrices so p0 |-> i:
         C_SL = [[y0^(-1/2), -x0*y0^(-1/2)], [0, y0^(1/2)]] *)
      fun conjToI (m : sl2_ball) : RB.t * RB.t * RB.t * RB.t =
        let
          val a = #a m and b = #b m and c = #c m and d = #d m
          (* C * M * C^-1:
             m00' = a - c*x0
             m01' = (a*x0 + b - c*x0^2 - d*x0) / y0
             m10' = c * y0
             m11' = c*x0 + d *)
          val cx0 = RB.mul prec (c, x0)
          val m00 = RB.sub prec (a, cx0)
          val m11 = RB.add prec (cx0, d)
          val m10 = RB.mul prec (c, y0)
          val m01 = RB.divide prec (
                      RB.sub prec (RB.add prec (RB.mul prec (a, x0), b),
                                   RB.mul prec (m11, x0)),
                      y0)
        in
          (m00, m01, m10, m11)
        end
      val mats = Vector.tabulate (4, fn k => conjToI (embedSL2 (prec, sc, Vector.sub (basis, k))))
      val scaleG = 1000.0
      fun frobDot (i, j) =
        let
          val (a1, b1, c1, d1) = Vector.sub (mats, i)
          val (a2, b2, c2, d2) = Vector.sub (mats, j)
          val s = RB.add prec (RB.add prec (RB.mul prec (a1, a2), RB.mul prec (b1, b2)),
                               RB.add prec (RB.mul prec (c1, c2), RB.mul prec (d1, d2)))
          val rVal = RB.toReal s * scaleG
          val rounded = IntInf.fromInt (Real.round rVal)
        in
          if i = j then IntInf.+ (rounded, oneI) else rounded
        end
      val gram = IntMat.tabulate (4, 4, frobDot)
      val {vectors, ...} = Lattice.qfMinim {
        gram = gram,
        boundOpt = SOME (IntInf.* (normBound, z 1000)),
        maxVecsOpt = SOME maxVecs
      }
      fun vecToQuat v =
        let
          fun term k = QA.scaleQ (alg, R.fromIntInf (Vector.sub (v, k)), Vector.sub (basis, k))
        in
          QA.addQ (alg, QA.addQ (alg, term 0, term 1), QA.addQ (alg, term 2, term 3))
        end
      fun collect ([], acc) = acc
        | collect (v :: vs, acc) =
            let
              val q = vecToQuat v
              val nrd = QA.normQ (alg, q)
            in
              if nrd = R.one then
                let
                  val qc = canonQuat q
                in
                  if isIdentityPsl qc then collect (vs, acc)
                  else
                    let
                      val qInv = canonQuat (QA.conjugateQ (alg, qc))
                      val acc1 = if List.exists (fn x => x = qc) acc then acc else qc :: acc
                      val acc2 = if List.exists (fn x => x = qInv) acc1 then acc1 else qInv :: acc1
                    in
                      collect (vs, acc2)
                    end
                end
              else collect (vs, acc)
            end
    in
      collect (vectors, [])
    end

  fun betaMagSq (prec : int, sc : t, p0 : CB.t, q : QA.elt_q) : real =
    let
      val su = sl2ToSu11 (prec, p0, embedSL2 (prec, sc, q))
    in
      RB.toReal (CB.absSq prec (#beta su))
    end

  fun sortByBeta (prec : int, sc : t, p0 : CB.t, qs : QA.elt_q list) : QA.elt_q list =
    let
      val keyed = List.map (fn q => (betaMagSq (prec, sc, p0, q), q)) qs
      fun ins (x as (k, _), []) = [x]
        | ins (x as (k, _), (y as (l, _)) :: ys) =
            if k <= l then x :: y :: ys else y :: ins (x, ys)
    in
      List.map #2 (List.foldl ins [] keyed)
    end

  fun dedupQuats (qs : QA.elt_q list) : QA.elt_q list =
    List.foldl (fn (q, acc) =>
      let val qc = canonQuat q in
        if isIdentityPsl qc orelse List.exists (fn x => x = qc) acc then acc
        else qc :: acc
      end) [] qs

  fun clipAll (prec : int, sc : t, p0 : CB.t, edges : poly_edge list, qs : QA.elt_q list) : poly_edge list * bool =
    List.foldl (fn (q, (es, ch)) =>
      case makeGeodesic (prec, sc, p0, q) of
        NONE => (es, ch)
      | SOME gk =>
          let val (es', ch') = clipPolygon (prec, es, gk)
          in (es', ch orelse ch') end) (edges, false) qs

  fun extractSideQuats (edges : poly_edge list) : QA.elt_q list =
    List.mapPartial (fn e =>
      case #kind e of
        Geodesic g => SOME (#quat g)
      | BoundaryArc => NONE) edges

  (* Given finalized geodesic polygon edges, compute side pairings, vertex cycles, and FpGroup *)
  fun buildDomainResult (prec : int, sc : t, p0 : CB.t, edges : poly_edge list,
                         expectedArea : RB.t) : fundamental_domain =
    let
      val alg = #alg sc
      val n = List.length edges
      val edgeVec = Vector.fromList edges
      val (angles, gbArea) = polygonAnglesAndArea (prec, edges)
      val areaDiff = RB.abs (RB.sub prec (gbArea, expectedArea))
      val areaTol = RB.mul2Exp (RB.one, z ~20)
      val areaOk = (not (hasBoundaryEdge edges)) andalso RB.provablyLt (areaDiff, areaTol)

      val sideGeods = Vector.tabulate (n, fn i =>
        case #kind (Vector.sub (edgeVec, i)) of
          Geodesic g => g
        | BoundaryArc =>
            MathError.raiseError (MathError.Budget, "ShimuraCurve.fundamentalDomain",
              "polygon failed to close inside unit disc"))

      (* Find paired side index for each side i: the side whose quaternion equals conj(q_i) mod +/-1 *)
      fun findPaired i =
        let
          val qInv = canonQuat (QA.conjugateQ (alg, #quat (Vector.sub (sideGeods, i))))
          fun search j =
            if j >= n then i
            else if canonQuat (#quat (Vector.sub (sideGeods, j))) = qInv then j
            else search (j + 1)
        in
          search 0
        end

      val pairedIdx = Vector.tabulate (n, findPaired)
      val sides = Vector.tabulate (n, fn i =>
        let
          val e = Vector.sub (edgeVec, i)
          val g = Vector.sub (sideGeods, i)
          val pIdx = Vector.sub (pairedIdx, i)
          val q = #quat g
          val isOrd2 = R.isZero (QA.traceQ (alg, q))
        in
          {
            index = i,
            quat = q,
            matrix = #matrix g,
            su11 = #su11 g,
            startDisc = #vStart e,
            endDisc = #vEnd e,
            startH = fromUnitDisc (prec, p0, #vStart e),
            endH = fromUnitDisc (prec, p0, #vEnd e),
            pairedIndex = pIdx,
            isOrderTwo = isOrd2
          }
        end)

      val vertsDisc = Vector.tabulate (n, fn i => #vStart (Vector.sub (edgeVec, i)))
      val vertsH = Vector.tabulate (n, fn i => fromUnitDisc (prec, p0, Vector.sub (vertsDisc, i)))

      (* Assign 1-based FpGroup generator numbers to side pairs:
         for paired sides (i, j) with i < j: side i gets +gen, side j gets -gen;
         for order-2 self-paired side (i = j): side i gets +gen and adds relator [gen, gen] *)
      val (genLabels, numGens, ord2Rels) =
        let
          val arr = Array.array (n, 0)
          fun assign (i, nextGen, rels) =
            if i >= n then (Array.vector arr, nextGen - 1, List.rev rels)
            else if Array.sub (arr, i) <> 0 then assign (i + 1, nextGen, rels)
            else
              let val j = Vector.sub (pairedIdx, i) in
                if i = j then (
                  Array.update (arr, i, nextGen);
                  assign (i + 1, nextGen + 1, Vector.fromList [nextGen, nextGen] :: rels)
                ) else (
                  Array.update (arr, i, nextGen);
                  Array.update (arr, j, ~nextGen);
                  assign (i + 1, nextGen + 1, rels)
                )
              end
        in
          assign (0, 1, [])
        end

      (* Trace Poincare vertex cycles:
         For vertex v_i, the incoming edge is (i-1 mod n) and outgoing edge is i.
         Side pairing gamma_i maps side i onto side paired(i) (reversing orientation!):
         so gamma_i(v_i) = end of side paired(i) = v_{(paired(i) + 1) mod n}! *)
      fun nextVertex (vIdx : int) : int * int =
        let
          val pSide = Vector.sub (pairedIdx, vIdx)
          val gLab = Vector.sub (genLabels, vIdx)
          val vNext = (pSide + 1) mod n
        in
          (vNext, gLab)
        end

      val vertexCycles =
        let
          val visited = Array.array (n, false)
          val twoPi = RC.tau prec
          fun traceAll (startV, acc) =
            if startV >= n then List.rev acc
            else if Array.sub (visited, startV) then traceAll (startV + 1, acc)
            else
              let
                fun walk (cur, vs, letters, angAcc, guard) =
                  if guard > n + 2 then (List.rev vs, letters, angAcc)
                  else
                    let
                      val () = Array.update (visited, cur, true)
                      val ang' = RB.add prec (angAcc, Vector.sub (angles, cur))
                      val (nxt, lab) = nextVertex cur
                    in
                      if nxt = startV then
                        (List.rev (cur :: vs), lab :: letters, ang')
                      else
                        walk (nxt, cur :: vs, lab :: letters, ang', guard + 1)
                    end
                val (vs, letters, angSum) = walk (startV, [], [], RB.zero, 0)
                val ratio = RB.toReal (RB.divide prec (twoPi, angSum))
                val ordM = Int.max (1, Real.round ratio)
                fun repeatWord (k, a) = if k <= 0 then a else repeatWord (k - 1, a @ letters)
                val rel = Vector.fromList (repeatWord (ordM, []))
                val cyc : vertex_cycle = {
                  vertices = vs,
                  angleSum = angSum,
                  ellipticOrder = ordM,
                  relator = rel
                }
              in
                traceAll (startV + 1, cyc :: acc)
              end
        in
          traceAll (0, [])
        end

      val allRelators = ord2Rels @ List.map #relator vertexCycles
      val pres = FpGroup.fromRelators (numGens, allRelators)
    in
      {
        curve = sc,
        prec = prec,
        basepoint = p0,
        verticesDisc = vertsDisc,
        verticesH = vertsH,
        sides = sides,
        angles = angles,
        vertexCycles = vertexCycles,
        gaussBonnetArea = gbArea,
        expectedArea = expectedArea,
        areaCertified = areaOk,
        presentation = pres
      }
    end

  fun fundamentalDomain (prec : int, sc : t) : fundamental_domain =
    let
      val () =
        if prec < 32 then
          MathError.raiseError (MathError.Precision, "ShimuraCurve.fundamentalDomain",
            "prec must be >= 32")
        else ()
      val alg = #alg sc
      val workPrec = Int.max (prec + 32, 96)
      val expArea = eichlerArea (workPrec, sc)
      val expAreaReal = RB.toReal expArea
      (* Slightly generic basepoint in H avoiding elliptic fixed points *)
      val p0 = CB.fromRationalPair workPrec (R.make (z 13, z 97), R.make (z 101, z 89))

      (* Progressive Voight search: increase norm bound + generate side products & inverses
         until polygon closes AND Gauss-Bonnet area matches Eichler area *)
      fun areaMatches edges =
        if hasBoundaryEdge edges then false
        else
          let
            val (_, gb) = polygonAnglesAndArea (workPrec, edges)
            val diff = Real.abs (RB.toReal gb - expAreaReal)
          in
            diff < 1.0e~6
          end

      fun normalizeLoop (edges, iter) =
        if iter >= 16 orelse areaMatches edges then edges
        else
          let
            val sideQs = extractSideQuats edges
            (* Collect inverses and pairwise products of side-pairings *)
            val invs = List.map (fn q => canonQuat (QA.conjugateQ (alg, q))) sideQs
            val prods =
              List.concat (List.map (fn q1 =>
                List.map (fn q2 => canonQuat (QA.mulQ (alg, q1, q2))) sideQs) sideQs)
            val cands = sortByBeta (workPrec, sc, p0, dedupQuats (invs @ prods))
            val (edges', changed) = clipAll (workPrec, sc, p0, edges, cands)
          in
            if not changed then edges'
            else normalizeLoop (edges', iter + 1)
          end

      fun searchStages (edges, []) = edges
        | searchStages (edges, (bound, maxV) :: rest) =
            if areaMatches edges then edges
            else
              let
                val rawUnits = enumerateShortUnits (workPrec, sc, p0, z bound, maxV)
                val sorted = sortByBeta (workPrec, sc, p0, rawUnits)
                val (clipped, _) = clipAll (workPrec, sc, p0, edges, sorted)
                val normd = normalizeLoop (clipped, 0)
              in
                if areaMatches normd then normd
                else searchStages (normd, rest)
              end

      val stages = [(12, 400), (30, 1200), (70, 3000), (160, 6000)]
      val finalEdges = searchStages (initialDiscPolygon (), stages)
      (* Final side-pairing closure check *)
      val closedEdges = normalizeLoop (finalEdges, 0)
    in
      buildDomainResult (workPrec, sc, p0, closedEdges, expArea)
    end

  (* Ford / Dirichlet reduction of z in H into fundamental domain fd *)
  fun reducePoint (fd : fundamental_domain, zInit : CB.t) : {
    reduced : CB.t,
    element : QA.elt_q,
    word : int vector
  } =
    let
      val prec = #prec fd
      val alg = #alg (#curve fd)
      val p0 = #basepoint fd
      val sides = #sides fd
      val nSides = Vector.length sides
      val w0 = toUnitDisc (prec, p0, zInit)
      val maxSteps = 200
      fun loop (wCur, qAcc, wordAcc, step) =
        if step >= maxSteps then
          {reduced = fromUnitDisc (prec, p0, wCur), element = qAcc, word = Vector.fromList (List.rev wordAcc)}
        else
          let
            val curDist = RB.toReal (CB.absSq prec wCur)
            (* Find side-pairing gamma moving wCur strictly closer to 0 in D *)
            fun findBest (i, bestOpt) =
              if i >= nSides then bestOpt
              else
                let
                  val sd = Vector.sub (sides, i)
                  val wNext = actD (prec, #su11 sd, wCur)
                  val dNext = RB.toReal (CB.absSq prec wNext)
                in
                  if dNext < curDist - 1.0e~12 then
                    case bestOpt of
                      NONE => findBest (i + 1, SOME (dNext, i, wNext, #quat sd))
                    | SOME (dBest, _, _, _) =>
                        if dNext < dBest then findBest (i + 1, SOME (dNext, i, wNext, #quat sd))
                        else findBest (i + 1, bestOpt)
                  else findBest (i + 1, bestOpt)
                end
          in
            case findBest (0, NONE) of
              NONE =>
                {reduced = fromUnitDisc (prec, p0, wCur), element = qAcc, word = Vector.fromList (List.rev wordAcc)}
            | SOME (_, sideIdx, wNext, qStep) =>
                loop (wNext, QA.mulQ (alg, qStep, qAcc), (sideIdx + 1) :: wordAcc, step + 1)
          end
    in
      loop (w0, QA.oneQ alg, [], 0)
    end

  fun presentation (fd : fundamental_domain) : FpGroup.t = #presentation fd
end
