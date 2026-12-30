(* Lower convex hull Newton polygons, vertices, faces, slopes, primitive inner
   normals, face polynomials, `p`-adic Newton polygons, and full Newton-Puiseux
   branch and place expansions for plane algebraic curves `f(x, y) = 0`.

   Implements: NEWTON_POLY *)

structure NewtonPoly :> NEWTON_POLY =
struct
  type point = Rational.t * Rational.t

  type face = {
    left : point,
    right : point,
    slope : Rational.t,
    normal : IntInf.int * IntInf.int,
    offset : Rational.t,
    points : point list
  }

  type polygon = {
    allPts : point list,
    verts : point list,
    faceList : face list
  }

  type 'k puiseux_branch = {
    series : 'k AlgClosure.elt PuiseuxSeries.pser,
    ramification : int,
    multiplicity : int,
    characteristicExps : Rational.t list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y)) in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun gcdInt (a : int, b : int) : int =
    let fun go (x, y) = if y = 0 then x else go (y, x mod y) in
      go (Int.abs a, Int.abs b)
    end

  fun lcmInt (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0 else Int.abs ((a div gcdInt (a, b)) * b)

  fun cmpPoint ((x1, y1) : point, (x2, y2) : point) : order =
    case Rational.compare (x1, x2) of
      EQUAL => Rational.compare (y1, y2)
    | ord => ord

  fun sortUniqPoints (pts : point list) : point list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) = let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmpPoint (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | EQUAL => merge (a :: as0, bs0)
            | LESS => a :: merge (as0, b :: bs0)
      fun msort [] = []
        | msort [a] = [a]
        | msort xs = let val (l, r) = split xs in merge (msort l, msort r) end
    in
      msort pts
    end

  (* Cross product (p2 - p1) x (p3 - p1) *)
  fun cross ((x1, y1) : point, (x2, y2) : point, (x3, y3) : point) : Rational.t =
    Rational.- (
      Rational.* (Rational.- (x2, x1), Rational.- (y3, y1)),
      Rational.* (Rational.- (y2, y1), Rational.- (x3, x1)))

  fun buildFace (allPts : point list, left as (x1, y1) : point, right as (x2, y2) : point) : face =
    let
      val slope = Rational./ (Rational.- (y2, y1), Rational.- (x2, x1))
      (* slope = sNum / sDen (sDen > 0). Inner normal (a, b) with b > 0 satisfies a/b = -slope => a = -sNum, b = sDen *)
      val sNum = Rational.num slope
      val sDen = Rational.den slope
      val a0 = IntInf.~ sNum
      val b0 = sDen
      val g = gcdInf (a0, b0)
      val a = IntInf.quot (a0, g)
      val b = IntInf.quot (b0, g)
      val aRat = Rational.fromIntInf a
      val bRat = Rational.fromIntInf b
      val offset = Rational.+ (Rational.* (aRat, x1), Rational.* (bRat, y1))
      val onEdge =
        List.filter (fn (x, y) =>
          Rational.>= (x, x1) andalso Rational.<= (x, x2)
          andalso Rational.+ (Rational.* (aRat, x), Rational.* (bRat, y)) = offset) allPts
    in
      {
        left = left,
        right = right,
        slope = slope,
        normal = (a, b),
        offset = offset,
        points = onEdge
      }
    end

  fun fromPoints (pts0 : point list) : polygon =
    let
      val sorted = sortUniqPoints pts0
      (* Keep minimum y for each distinct x *)
      fun minYPerX ([], acc) = List.rev acc
        | minYPerX (p :: rest, []) = minYPerX (rest, [p])
        | minYPerX ((p as (x, _)) :: rest, (prev as (px, _)) :: acc) =
            if x = px then minYPerX (rest, prev :: acc)
            else minYPerX (rest, p :: prev :: acc)
      val lowerCandidates = minYPerX (sorted, [])
      (* Andrew's monotone chain for strict lower convex hull *)
      fun push (p, hull) =
        case hull of
          b :: a :: rest =>
            if Rational.<= (cross (a, b, p), Rational.zero) then push (p, a :: rest)
            else p :: hull
        | _ => p :: hull
      val verts = List.rev (List.foldl push [] lowerCandidates)
      fun toFaces [] = []
        | toFaces [_] = []
        | toFaces (a :: b :: rest) = buildFace (sorted, a, b) :: toFaces (b :: rest)
    in
      {allPts = sorted, verts = verts, faceList = toFaces verts}
    end

  fun fromIntPoints (pts : (int * int) list) : polygon =
    fromPoints (List.map (fn (x, y) =>
      (Rational.fromIntInf (IntInf.fromInt x), Rational.fromIntInf (IntInf.fromInt y))) pts)

  fun fromUnivarValuations (pairs : (int * Rational.t) list) : polygon =
    fromPoints (List.map (fn (i, v) => (Rational.fromIntInf (IntInf.fromInt i), v)) pairs)

  fun pAdicVal (n0 : IntInf.int, p : IntInf.int) : int =
    let
      fun go (n, k) =
        let val (q, r) = IntInf.quotRem (n, p) in
          if r = zeroI then go (q, k + 1) else k
        end
    in
      go (IntInf.abs n0, 0)
    end

  fun fromIntPolyAtPrime (poly : IntPoly.t, p : IntInf.int) : polygon =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "NewtonPoly.fromIntPolyAtPrime", "modulus is not prime")
    else
      let
        val cs = IntPoly.toCoeffs poly
        val len = Vector.length cs
        fun collect (i, acc) =
          if i >= len then acc
          else
            let val ci = Vector.sub (cs, i) in
              if ci = zeroI then collect (i + 1, acc)
              else collect (i + 1, (i, Rational.fromIntInf (IntInf.fromInt (pAdicVal (ci, p)))) :: acc)
            end
      in
        fromUnivarValuations (collect (0, []))
      end

  fun checkBivarIndices (oper : string, poly : 'a MPoly.mpoly, xVar : int, yVar : int) : unit =
    let
      val n = Vector.length (#vars (MPoly.spec poly))
    in
      if xVar < 0 orelse xVar >= n orelse yVar < 0 orelse yVar >= n then
        MathError.raiseError (MathError.Domain, oper, "variable index out of bounds")
      else if xVar = yVar then
        MathError.raiseError (MathError.Domain, oper, "xVar and yVar must be distinct")
      else ()
    end

  fun fromBivariate (_ : 'a RingCtx.ring_ctx)
        {poly : 'a MPoly.mpoly, xVar : int, yVar : int} : polygon =
    let
      val () = checkBivarIndices ("NewtonPoly.fromBivariate", poly, xVar, yVar)
      val pts =
        List.map (fn (_, m) => (Vector.sub (m, yVar), Vector.sub (m, xVar))) (MPoly.toTerms poly)
    in
      fromIntPoints pts
    end

  fun fromPuiseuxPoly (_ : 'a RingCtx.ring_ctx) (poly : 'a PuiseuxSeries.pser PolyCtx.poly) : polygon =
    let
      val len = Vector.length poly
      fun collect (i, acc) =
        if i >= len then acc
        else
          let val ai = Vector.sub (poly, i) in
            if PuiseuxSeries.isZero ai then collect (i + 1, acc)
            else collect (i + 1, (i, PuiseuxSeries.valuation ai) :: acc)
          end
    in
      fromUnivarValuations (collect (0, []))
    end

  (* ---- Inspection and face polynomials ---- *)

  fun allPoints (p : polygon) : point list = #allPts p
  fun vertices (p : polygon) : point list = #verts p
  fun faces (p : polygon) : face list = #faceList p
  fun lowerFaces (p : polygon) : face list =
    List.filter (fn f => Rational.< (#slope f, Rational.zero)) (#faceList p)
  fun slopes (p : polygon) : Rational.t list = List.map #slope (#faceList p)

  fun facePoly (r : 'a RingCtx.ring_ctx)
        {poly : 'a MPoly.mpoly, xVar : int, yVar : int, face : face} : 'a PolyCtx.poly =
    let
      val () = checkBivarIndices ("NewtonPoly.facePoly", poly, xVar, yVar)
      val (x1, y1) = #left face
      val (x2, _) = #right face
      val (aInf, bInf) = #normal face
      val offset = #offset face
    in
      if not (Rational.isInt x1) orelse not (Rational.isInt x2) orelse not (Rational.isInt y1) then
        MathError.raiseError (MathError.Domain, "NewtonPoly.facePoly",
          "bivariate face endpoints must have integer coordinates")
      else
        let
          val i0 = IntInf.toInt (Rational.num x1)
          val i1 = IntInf.toInt (Rational.num x2)
          val b = IntInf.toInt bInf
          val deg = (i1 - i0) div b
          val aRat = Rational.fromIntInf aInf
          val bRat = Rational.fromIntInf bInf
          val arr = Array.array (deg + 1, #zero r)
          val () =
            List.app (fn (c, m) =>
              let
                val iy = Vector.sub (m, yVar)
                val ix = Vector.sub (m, xVar)
                val yRat = Rational.fromIntInf (IntInf.fromInt iy)
                val xRat = Rational.fromIntInf (IntInf.fromInt ix)
                val valOn = Rational.+ (Rational.* (aRat, yRat), Rational.* (bRat, xRat))
              in
                if iy >= i0 andalso iy <= i1 andalso valOn = offset
                   andalso (iy - i0) mod b = 0
                then
                  let val k = (iy - i0) div b in
                    Array.update (arr, k, #add r (Array.sub (arr, k), c))
                  end
                else ()
              end) (MPoly.toTerms poly)
        in
          PolyCtx.normalize r (Array.vector arr)
        end
    end

  fun facePolyPuiseux (r : 'a RingCtx.ring_ctx)
        (poly : 'a PuiseuxSeries.pser PolyCtx.poly, face : face) : 'a PolyCtx.poly =
    let
      val (x1, y1) = #left face
      val (x2, _) = #right face
      val (_, bInf) = #normal face
      val slope = #slope face
    in
      if not (Rational.isInt x1) orelse not (Rational.isInt x2) then
        MathError.raiseError (MathError.Domain, "NewtonPoly.facePolyPuiseux",
          "face degree endpoints must be integers")
      else
        let
          val i0 = IntInf.toInt (Rational.num x1)
          val i1 = IntInf.toInt (Rational.num x2)
          val b = IntInf.toInt bInf
          val deg = (i1 - i0) div b
          val lenP = Vector.length poly
          val arr = Array.array (deg + 1, #zero r)
          fun fill k =
            if k > deg then ()
            else
              let
                val idx = i0 + k * b
              in
                if idx >= 0 andalso idx < lenP then
                  let
                    val ai = Vector.sub (poly, idx)
                    val targetV = Rational.+ (y1, Rational.* (slope, Rational.fromIntInf (IntInf.fromInt (k * b))))
                  in
                    if not (PuiseuxSeries.isZero ai) andalso Rational.< (targetV, PuiseuxSeries.absPrec ai) then
                      Array.update (arr, k, PuiseuxSeries.coeff r (ai, targetV))
                    else ()
                  end
                else ();
                fill (k + 1)
              end
        in
          fill 0;
          PolyCtx.normalize r (Array.vector arr)
        end
    end

  (* ---- Plane-curve Puiseux branch & place expansions ---- *)

  fun characteristicExponents (r : 'a RingCtx.ring_ctx) (s : 'a PuiseuxSeries.pser) : Rational.t list =
    let
      val terms = PuiseuxSeries.toTerms r s
      fun scan ([], _, acc) = List.rev acc
        | scan ((_, q) :: rest, curDen, acc) =
            let
              val d = IntInf.toInt (Rational.den q)
              val nextDen = lcmInt (curDen, d)
            in
              if nextDen > curDen then scan (rest, nextDen, q :: acc)
              else scan (rest, curDen, acc)
            end
    in
      scan (terms, 1, [])
    end

  fun makeAcRingCtx (ac : 'k AlgClosure.closure) : 'k AlgClosure.elt RingCtx.ring_ctx =
    let
      val baseR = #ring (AlgClosure.baseField ac)
    in
      {
        name = "Kbar",
        isCommutative = true,
        characteristic = #characteristic baseR,
        zero = AlgClosure.zero ac,
        one = AlgClosure.one ac,
        isZero = fn a => #2 (AlgClosure.isZero (ac, a)),
        equal = fn (a, b) => #2 (AlgClosure.equal (ac, a, b)),
        compare = fn (a, b) => String.compare (AlgClosure.toString (ac, a), AlgClosure.toString (ac, b)),
        toString = fn a => AlgClosure.toString (ac, a),
        add = fn (a, b) => AlgClosure.add (ac, a, b),
        sub = fn (a, b) => AlgClosure.sub (ac, a, b),
        neg = fn a => AlgClosure.neg (ac, a),
        mul = fn (a, b) => AlgClosure.mul (ac, a, b),
        fromInt = fn k => AlgClosure.fromBase (ac, #fromInt baseR k),
        invOpt = fn a =>
          if #2 (AlgClosure.isZero (ac, a)) then NONE
          else
            case AlgClosure.inv (ac, a) of
              AlgClosure.Resolved (_, v) => SOME v
            | AlgClosure.Split ((_, v) :: _) => SOME v
            | AlgClosure.Split [] => NONE
      }
    end

  fun puiseuxExpansions (ac0 : 'k AlgClosure.closure,
                         {poly : 'k MPoly.mpoly, xVar : int, yVar : int,
                          precTerms : int, onlyOrigin : bool})
        : 'k AlgClosure.closure * 'k puiseux_branch list =
    let
      val () = checkBivarIndices ("NewtonPoly.puiseuxExpansions", poly, xVar, yVar)
      val () =
        if precTerms < 1 then
          MathError.raiseError (MathError.Domain, "NewtonPoly.puiseuxExpansions",
            "precTerms must be >= 1")
        else ()
      val baseF = AlgClosure.baseField ac0
      val baseR = #ring baseF
      val () =
        if #characteristic baseR <> zeroI then
          MathError.raiseError (MathError.Unsupported, "NewtonPoly.puiseuxExpansions",
            "Newton-Puiseux branch expansion requires characteristic 0")
        else ()
      val () =
        if MPoly.isZero poly then
          MathError.raiseError (MathError.Domain, "NewtonPoly.puiseuxExpansions",
            "curve polynomial must be nonzero")
        else ()
      val sp = MPoly.spec poly
      val n = Vector.length (#vars sp)
      (* Ensure only xVar and yVar appear *)
      val () =
        List.app (fn (_, m) =>
          let
            fun chk i =
              if i >= n then ()
              else if i <> xVar andalso i <> yVar andalso Vector.sub (m, i) > 0 then
                MathError.raiseError (MathError.Domain, "NewtonPoly.puiseuxExpansions",
                  "polynomial must depend only on xVar and yVar")
              else chk (i + 1)
          in
            chk 0
          end) (MPoly.toTerms poly)
      val degY = MPoly.degreeIn (poly, yVar)
    in
      if degY <= 0 then (ac0, [])
      else
        let
          (* Strip x-content and compute Yun square-free decomposition in y over K[x, y] *)
          val dy0 = MPoly.deriv baseR (poly, yVar)
          val g0 = MPoly.gcdField baseF (poly, dy0)
          val w0 = Option.valOf (MPoly.exactDivField baseF (poly, g0))
          fun sqfLoop (curW, curC, mult, acc) =
            if MPoly.degreeIn (curW, yVar) <= 0 then List.rev acc
            else
              let
                val yG = MPoly.gcdField baseF (curW, curC)
                val zPart = Option.valOf (MPoly.exactDivField baseF (curW, yG))
                val nextC = Option.valOf (MPoly.exactDivField baseF (curC, yG))
                val acc' =
                  if MPoly.degreeIn (zPart, yVar) > 0 then (zPart, mult) :: acc else acc
              in
                sqfLoop (yG, nextC, mult + 1, acc')
              end
          val sqfParts = sqfLoop (w0, g0, 1, [])

          fun mpolyToPuiseuxPoly (ac : 'k AlgClosure.closure, f : 'k MPoly.mpoly, workPrec : Rational.t)
                : 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly =
            let
              val acR = makeAcRingCtx ac
              val df = MPoly.degreeIn (f, yVar)
              val buckets = Array.array (df + 1, [])
              val () =
                List.app (fn (c, m) =>
                  let
                    val iy = Vector.sub (m, yVar)
                    val ix = Vector.sub (m, xVar)
                    val qx = Rational.fromIntInf (IntInf.fromInt ix)
                  in
                    Array.update (buckets, iy, (AlgClosure.fromBase (ac, c), qx) :: Array.sub (buckets, iy))
                  end) (MPoly.toTerms f)
            in
              Vector.tabulate (df + 1, fn i =>
                PuiseuxSeries.fromTerms acR {terms = Array.sub (buckets, i), prec = workPrec})
            end

          fun solvePart ((fComp, mult), (curAc, acc)) =
            let
              val df = MPoly.degreeIn (fComp, yVar)
              val dx = Int.max (0, MPoly.degreeIn (fComp, xVar))
              val workPrec = Rational.fromIntInf (IntInf.fromInt (precTerms * (df + 3) + dx + 8))
              val fPuis = mpolyToPuiseuxPoly (curAc, fComp, workPrec)
              val (acNext, rawRoots) = PuiseuxSeries.puiseuxRoots (curAc, fPuis, precTerms)
              val acR = makeAcRingCtx acNext
              val filtered =
                if onlyOrigin then
                  List.filter (fn (s, _) =>
                    PuiseuxSeries.isZero s orelse Rational.> (PuiseuxSeries.valuation s, Rational.zero))
                    rawRoots
                else rawRoots
              val branches =
                List.map (fn (s, mInner) =>
                  {
                    series = s,
                    ramification = PuiseuxSeries.ramification s,
                    multiplicity = mult * mInner,
                    characteristicExps = characteristicExponents acR s
                  }) filtered
            in
              (acNext, List.revAppend (branches, acc))
            end

          val (acOut, revBranches) = List.foldl solvePart (ac0, []) sqfParts
        in
          (acOut, List.rev revBranches)
        end
    end

  fun puiseuxPlaces (ac0 : 'k AlgClosure.closure,
                     args : {poly : 'k MPoly.mpoly, xVar : int, yVar : int,
                             precTerms : int, onlyOrigin : bool})
        : 'k AlgClosure.closure * 'k puiseux_branch list =
    let
      val (ac1, branches) = puiseuxExpansions (ac0, args)
      (* Group Galois-conjugate Puiseux series: y2(x) = y1(w * x^{1/e}) where w^e = 1 *)
      fun areConjugate (ac : 'k AlgClosure.closure, b1 : 'k puiseux_branch, b2 : 'k puiseux_branch)
            : 'k AlgClosure.closure * bool =
        if #ramification b1 <> #ramification b2 orelse #multiplicity b1 <> #multiplicity b2 then
          (ac, false)
        else if #characteristicExps b1 <> #characteristicExps b2 then
          (ac, false)
        else
          let
            val e = #ramification b1
            val acR = makeAcRingCtx ac
            val t1 = PuiseuxSeries.toTerms acR (#series b1)
            val t2 = PuiseuxSeries.toTerms acR (#series b2)
          in
            if e = 1 then
              (ac, PuiseuxSeries.equal acR (#series b1, #series b2))
            else
              (* Find roots of z^e - 1 in AlgClosure and test if any w satisfies c2_m = w^m * c1_m *)
              let
                val cycVec =
                  Vector.tabulate (e + 1, fn i =>
                    if i = 0 then AlgClosure.neg (ac, AlgClosure.one ac)
                    else if i = e then AlgClosure.one ac
                    else AlgClosure.zero ac)
                val (ac2, wRoots) = AlgClosure.roots (ac, cycVec)
                val minPrec = Rational.min (PuiseuxSeries.absPrec (#series b1),
                                            PuiseuxSeries.absPrec (#series b2))
                val acR2 = makeAcRingCtx ac2
                fun powAc (w, m) =
                  let
                    val mMod = ((m mod e) + e) mod e
                    fun go (k, acc) = if k <= 0 then acc else go (k - 1, AlgClosure.mul (ac2, acc, w))
                  in
                    go (mMod, AlgClosure.one ac2)
                  end
                fun matchesW (w : 'k AlgClosure.elt) : bool =
                  let
                    fun shiftTerm (c, q) =
                      let
                        val num = IntInf.toInt (Rational.num q)
                        val den = IntInf.toInt (Rational.den q)
                        val m = num * (e div den)
                      in
                        (AlgClosure.mul (ac2, c, powAc (w, m)), q)
                      end
                    val shifted = PuiseuxSeries.fromTerms acR2 {
                      terms = List.map shiftTerm t1,
                      prec = minPrec
                    }
                  in
                    PuiseuxSeries.equal acR2 (shifted, #series b2)
                  end
              in
                (ac2, List.exists (fn (w, _) => matchesW w) wRoots)
              end
          end

      fun dedup ([], ac, acc) = (ac, List.rev acc)
        | dedup (b :: rest, ac, acc) =
            let
              fun existsConj ([], acC) = (acC, false)
                | existsConj (p :: ps, acC) =
                    let val (acN, hit) = areConjugate (acC, p, b) in
                      if hit then (acN, true) else existsConj (ps, acN)
                    end
              val (acNext, dup) = existsConj (acc, ac)
            in
              if dup then dedup (rest, acNext, acc)
              else dedup (rest, acNext, b :: acc)
            end
    in
      dedup (branches, ac1, [])
    end
end
