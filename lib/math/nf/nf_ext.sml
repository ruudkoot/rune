(* Magma V2.30 parity extensions for number fields, quadratic fields, S-unit
   groups, class field theory abelian extensions, and Dirichlet/Hecke character
   groups (`H36`-`H37`, `H39`, `H41`, `H43`).

   Implements: NF_EXT *)

structure NfExt :> NF_EXT =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  (* ---- Public types ---- *)

  type compositum_entry = {
    poly : IntPoly.t,
    field : Nf.t,
    emb1 : (Nf.elt, Nf.elt) MathMap.hom,
    emb2 : (Nf.elt, Nf.elt) MathMap.hom
  }

  type relative_tower = {
    rnf : Rnf.t,
    base : Nf.t,
    absolute : Nf.t,
    relDegree : int,
    absDegree : int,
    baseEmbed : (Nf.elt, Nf.elt) MathMap.hom,
    absToRel : Nf.elt -> Rnf.rel_elt,
    relToAbs : Rnf.rel_elt -> Nf.elt
  }

  type quad_cf = {
    disc : IntInf.int,
    preperiod : IntInf.int list,
    period : IntInf.int list,
    periodLength : int
  }

  type quad_fund_unit = {
    disc : IntInf.int,
    a : IntInf.int,
    b : IntInf.int,
    norm : int,
    nfElt : Nf.elt,
    quadElt : QuadField.quad_elt
  }

  type sunit_group = {
    bnf : Bnf.t,
    primes : Nf.prime_ideal list,
    group : AbelianGroup.t,
    torsionOrder : int,
    torsionGen : Nf.elt,
    freeGens : Nf.elt list,
    toCoords : Nf.elt -> IntInf.int vector option,
    fromCoords : IntInf.int vector -> Nf.elt,
    hom : (AbelianGroup.elt, Nf.elt) MathMap.hom
  }

  type abelian_ext = {
    bnr : Bnr.t,
    subgroup : AbelianGroup.subgroup,
    galoisGroup : AbelianGroup.t,
    conductor : Ideal.modulus,
    degree : IntInf.int,
    disc : {degree : IntInf.int, r1 : int, absDisc : IntInf.int},
    artinMap : Ideal.t -> AbelianGroup.elt
  }

  type dirichlet_group = ZnStar.group
  type dirichlet_char = ZnStar.dchar

  type hecke_group = {
    bnr : Bnr.t,
    group : AbelianGroup.t
  }

  type hecke_char = Bnr.ray_char

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val fourI : IntInf.int = IntInf.fromInt 4

  (* ---- Field embeddings, automorphisms, composita, and relative towers (H36) ---- *)

  fun evalRatPolyInNf (k : Nf.t, p : RatPoly.t, img : Nf.elt) : Nf.elt =
    let
      val d = RatPoly.degree p
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Nf.algToBasis (k, RatPoly.const (RatPoly.coeff (p, i)))
          in
            horner (i - 1, Nf.eltAdd (k, Nf.eltMul (k, acc, img), ci))
          end
    in
      if d < 0 then Nf.zero k else horner (d, Nf.zero k)
    end

  fun buildEmbeddingHom (k1 : Nf.t, k2 : Nf.t, thetaImgPoly : RatPoly.t)
        : (Nf.elt, Nf.elt) MathMap.hom =
    let
      val d1 = Nf.degree k1
      val d2 = Nf.degree k2
      val thetaImg = Nf.algToBasis (k2, thetaImgPoly)
      fun applyFn (x : Nf.elt) : Nf.elt =
        evalRatPolyInNf (k2, Nf.basisToAlg (k1, x), thetaImg)
      val basisImgMat = RatMat.fromRows (Vector.tabulate (d1, fn i =>
        let
          val ei = Nf.fromCoords (Vector.tabulate (d1, fn j => if i = j then R.one else R.zero))
        in
          Nf.toCoords (applyFn ei)
        end))
      fun preimageFn (y : Nf.elt) : Nf.elt option =
        let
          val yRow = RatMat.fromRows (Vector.fromList [Nf.toCoords y])
        in
          case RatMat.inverseImage (basisImgMat, yRow) of
            NONE => NONE
          | SOME sol => SOME (Nf.fromCoords (Vector.sub (RatMat.toRows sol, 0)))
        end
    in
      MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.totalMap {
          domainName = "Nf(" ^ IntPoly.toString ("x", Nf.pol k1) ^ ")",
          codomainName = "Nf(" ^ IntPoly.toString ("x", Nf.pol k2) ^ ")",
          apply = applyFn,
          preimageOpt = SOME preimageFn
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME (d1 = d2),
        kernelGensOpt = SOME [Nf.zero k1],
        imageGensOpt = SOME [Nf.one k2, thetaImg]
      }
    end

  fun embeddings (k1 : Nf.t, k2 : Nf.t) : (Nf.elt, Nf.elt) MathMap.hom list =
    List.map (fn p => buildEmbeddingHom (k1, k2, p)) (Nf.isIncl (k1, k2))

  fun automorphisms (k : Nf.t) : (Nf.elt, Nf.elt) MathMap.iso list =
    let
      val autos = Nf.galoisConj k
      val theta = Nf.algToBasis (k, RatPoly.x)
      val homs = List.map (fn p => (p, buildEmbeddingHom (k, k, p))) autos
      fun findInv (h : (Nf.elt, Nf.elt) MathMap.hom) : (Nf.elt, Nf.elt) MathMap.hom =
        let val imgTheta = MathMap.applyHom (h, theta) in
          case List.find (fn (_, h2) => MathMap.applyHom (h2, imgTheta) = theta) homs of
            SOME (_, invH) => invH
          | NONE => MathError.raiseError (MathError.Domain, "NfExt.automorphisms",
                      "failed to locate inverse field automorphism")
        end
    in
      List.map (fn (_, h) => MathMap.makeIso (h, findInv h)) homs
    end

  fun isSubfield (k1 : Nf.t, k2 : Nf.t) : (Nf.elt, Nf.elt) MathMap.hom option =
    case embeddings (k1, k2) of
      [] => NONE
    | h :: _ => SOME h

  fun isIsomorphic (k1 : Nf.t, k2 : Nf.t) : (Nf.elt, Nf.elt) MathMap.iso option =
    if Nf.degree k1 <> Nf.degree k2 then NONE
    else
      case Nf.isIsom (k1, k2) of
        [] => NONE
      | fwdPoly :: _ =>
          let
            val fwd = buildEmbeddingHom (k1, k2, fwdPoly)
            val theta2 = Nf.algToBasis (k2, RatPoly.x)
            val bwdTheta1 =
              case MathMap.preimageHom (fwd, theta2) of
                SOME x1 => Nf.basisToAlg (k1, x1)
              | NONE => MathError.raiseError (MathError.Domain, "NfExt.isIsomorphic",
                          "isomorphism inverse preimage failed")
            val bwd = buildEmbeddingHom (k2, k1, bwdTheta1)
          in
            SOME (MathMap.makeIso (fwd, bwd))
          end

  fun compositum (k1 : Nf.t, k2 : Nf.t, prec : int) : compositum_entry list =
    let
      val raw = Nf.compositum (Nf.pol k1, Nf.pol k2)
    in
      List.map (fn {poly, emb1, emb2, ...} =>
        let
          val field = Nf.init {poly = poly, prec = prec, partialMaxOrder = false}
          val h1 = buildEmbeddingHom (k1, field, emb1)
          val h2 = buildEmbeddingHom (k2, field, emb2)
        in
          {poly = poly, field = field, emb1 = h1, emb2 = h2}
        end) raw
    end

  fun relativeTower (base : Nf.t, relPoly : Nf.elt PolyCtx.poly) : relative_tower =
    let
      val rnf = Rnf.init (base, relPoly)
      val absNf = Rnf.absNf rnf
      val degBase = Nf.degree base
      val degAbs = Nf.degree absNf
      val degRel = degAbs div degBase
      val baseEmb = MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.totalMap {
          domainName = "Nf(" ^ IntPoly.toString ("x", Nf.pol base) ^ ")",
          codomainName = "Nf(" ^ IntPoly.toString ("x", Nf.pol absNf) ^ ")",
          apply = fn x => Rnf.eltRelToAbs (rnf, Rnf.eltUp (rnf, x)),
          preimageOpt = SOME (fn y => Rnf.eltDown (rnf, Rnf.eltAbsToRel (rnf, y)))
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME (degRel = 1),
        kernelGensOpt = SOME [Nf.zero base],
        imageGensOpt = NONE
      }
    in
      {
        rnf = rnf,
        base = base,
        absolute = absNf,
        relDegree = degRel,
        absDegree = degAbs,
        baseEmbed = baseEmb,
        absToRel = fn x => Rnf.eltAbsToRel (rnf, x),
        relToAbs = fn y => Rnf.eltRelToAbs (rnf, y)
      }
    end

  (* ---- Quadratic continued fractions, fundamental units, and norm equations (H37) ---- *)

  fun checkPosQuadDisc (oper : string, d : IntInf.int) : unit =
    let val m4 = IntInf.mod (d, fourI) in
      if IntInf.<= (d, zeroI) orelse (m4 <> zeroI andalso m4 <> oneI) orelse
         Option.isSome (MathBits.isSquare d) then
        MathError.raiseError (MathError.Domain, oper,
          "expected positive non-square quadratic discriminant congruent to 0 or 1 mod 4")
      else ()
    end

  fun quadContinuedFraction (d : IntInf.int) : quad_cf =
    let
      val () = checkPosQuadDisc ("NfExt.quadContinuedFraction", d)
      val b = IntInf.mod (d, twoI)
      val s = #1 (MathBits.sqrtInt d)
      fun findState (_, [], _) = NONE
        | findState (target : IntInf.int * IntInf.int, (st, idx) :: rest, _) =
            if st = target then SOME idx else findState (target, rest, ())
      fun loop (pK : IntInf.int, qK : IntInf.int, step : int,
                seen : ((IntInf.int * IntInf.int) * int) list,
                aRev : IntInf.int list) : quad_cf =
        case findState ((pK, qK), seen, ()) of
          SOME startIdx =>
            let
              val allA = List.rev aRev
              val pre = List.take (allA, startIdx)
              val per = List.drop (allA, startIdx)
            in
              {disc = d, preperiod = pre, period = per, periodLength = List.length per}
            end
        | NONE =>
            let
              val aK = IntInf.div (IntInf.+ (pK, s), qK)
              val pNext = IntInf.- (IntInf.* (aK, qK), pK)
              val qNext = IntInf.quot (IntInf.- (d, IntInf.* (pNext, pNext)), qK)
            in
              loop (pNext, qNext, step + 1, ((pK, qK), step) :: seen, aK :: aRev)
            end
    in
      loop (b, twoI, 0, [], [])
    end

  fun quadFundamentalUnit (d : IntInf.int, prec : int) : quad_fund_unit =
    let
      val () = checkPosQuadDisc ("NfExt.quadFundamentalUnit", d)
      val b = IntInf.mod (d, twoI)
      val s = #1 (MathBits.sqrtInt d)
      fun loop (pK : IntInf.int, qK : IntInf.int,
                pPrev2 : IntInf.int, pPrev1 : IntInf.int,
                qPrev2 : IntInf.int, qPrev1 : IntInf.int,
                step : int) : IntInf.int * IntInf.int * int =
        let
          val aK = IntInf.div (IntInf.+ (pK, s), qK)
          val pConv = IntInf.+ (IntInf.* (aK, pPrev1), pPrev2)
          val qConv = IntInf.+ (IntInf.* (aK, qPrev1), qPrev2)
          val pNext = IntInf.- (IntInf.* (aK, qK), pK)
          val qNext = IntInf.quot (IntInf.- (d, IntInf.* (pNext, pNext)), qK)
        in
          if qNext = twoI then
            let
              val aCoord = IntInf.- (pConv, IntInf.* (b, qConv))
              val bCoord = qConv
              val nm = if step mod 2 = 0 then ~1 else 1
            in
              (aCoord, bCoord, nm)
            end
          else
            loop (pNext, qNext, pPrev1, pConv, qPrev1, qConv, step + 1)
        end
      val (aCoord, bCoord, nm) = loop (b, twoI, zeroI, oneI, oneI, zeroI, 0)
      val poly = QuadField.poly d
      val k = Nf.init {poly = poly, prec = prec, partialMaxOrder = false}
      val eltPoly = RatPoly.fromCoeffs (Vector.fromList [R.fromIntInf aCoord, R.fromIntInf bCoord])
      val nfElt = Nf.algToBasis (k, eltPoly)
    in
      {
        disc = d,
        a = aCoord,
        b = bCoord,
        norm = nm,
        nfElt = nfElt,
        quadElt = QuadField.unit d
      }
    end

  fun quadNormEquation (d : IntInf.int, m : IntInf.int, prec : int)
        : {field : Nf.t, solutions : Nf.elt list} =
    if d = oneI orelse not (ArithFn.isFundamental d) then
      MathError.raiseError (MathError.Domain, "NfExt.quadNormEquation",
        "discriminant must be a fundamental quadratic discriminant (d <> 1)")
    else
      let
        val poly = QuadField.poly d
        val bnf = Bnf.certify (Bnf.init {poly = poly, prec = prec, tech = NONE})
        val k = Bnf.nf bnf
        val sols = Bnf.isIntNorm (bnf, m)
      in
        {field = k, solutions = sols}
      end

  (* ---- S-Unit Groups (H39 ext) ---- *)

  fun solveUpperColHnf (h : IntMat.t, rhs : IntInf.int vector) : IntInf.int vector option =
    let
      val n = IntMat.rows h
    in
      if n = 0 then SOME (Vector.fromList [])
      else
        let
          val arr = Array.array (n, zeroI)
          fun backSub i =
            if i < 0 then true
            else
              let
                fun sumRight (j, acc) =
                  if j >= n then acc
                  else sumRight (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (h, i, j), Array.sub (arr, j))))
                val rem = IntInf.- (Vector.sub (rhs, i), sumRight (i + 1, zeroI))
                val diag = IntMat.sub (h, i, i)
              in
                if diag = zeroI then false
                else
                  let val (q, r) = IntInf.quotRem (rem, diag) in
                    if r <> zeroI then false
                    else (Array.update (arr, i, q); backSub (i - 1))
                  end
              end
        in
          if backSub (n - 1) then SOME (Vector.tabulate (n, fn i => Array.sub (arr, i)))
          else NONE
        end
    end

  fun sUnitGroup (bnf : Bnf.t, primes : Nf.prime_ideal list) : sunit_group =
    let
      val k = Bnf.nf bnf
      val kLen = List.length primes
      fun hasDup [] = false
        | hasDup (p :: ps) = List.exists (fn q => q = p) ps orelse hasDup ps
      val () =
        if hasDup primes then
          MathError.raiseError (MathError.Domain, "NfExt.sUnitGroup",
            "prime ideal list must not contain duplicates")
        else ()
      val (w, tuGen) = Bnf.torsionUnit bnf
      val fus = Bnf.fundUnits bnf
      val {group = clGrp, ...} = Bnf.classGroup bnf
      val cyc = AbelianGroup.invariants clGrp
      val sLen = List.length cyc
      val (hnfS, sGens) =
        if kLen = 0 then (IntMat.zero (0, 0), [])
        else
          let
            val hnf =
              if sLen = 0 then IntMat.identity kLen
              else
                let
                  val coordsList = List.map (fn pr =>
                    #classCoords (Bnf.isPrincipal (bnf, Ideal.fromPrime (k, pr)))) primes
                  val mat = IntMat.tabulate (sLen, kLen + sLen, fn (i, j) =>
                    if j < kLen then List.nth (List.nth (coordsList, j), i)
                    else if j - kLen = i then List.nth (cyc, i)
                    else zeroI)
                  val ker = IntMat.rightKerInt mat
                  val proj = IntMat.tabulate (kLen, IntMat.cols ker, fn (i, j) => IntMat.sub (ker, i, j))
                in
                  IntMat.colHnf proj
                end
            val prIdls = Vector.fromList (List.map (fn pr => Ideal.fromPrime (k, pr)) primes)
            val gens = List.tabulate (kLen, fn colIdx =>
              let
                fun mulCol (i, acc) =
                  if i >= kLen then acc
                  else
                    let val e = IntMat.sub (hnf, i, colIdx) in
                      if e = zeroI then mulCol (i + 1, acc)
                      else mulCol (i + 1, Ideal.mul (k, acc, Ideal.pow (k, Vector.sub (prIdls, i), e)))
                    end
                val idl = mulCol (0, Ideal.fromInt (k, oneI))
              in
                case #generator (Bnf.isPrincipal (bnf, idl)) of
                  SOME g => g
                | NONE => MathError.raiseError (MathError.Singular, "NfExt.sUnitGroup",
                            "S-unit kernel ideal failed to be principal")
              end)
          in
            (hnf, gens)
          end
      val freeGens = fus @ sGens
      val freeRank = List.length freeGens
      val hasTors = w > 1
      val grp = AbelianGroup.fromInvariants (freeRank, if hasTors then [IntInf.fromInt w] else [])
      val totalLen = freeRank + (if hasTors then 1 else 0)
      val freeVec = Vector.fromList freeGens
      val sGensVec = Vector.fromList sGens

      fun fromCoordsFn (cs : IntInf.int vector) : Nf.elt =
        if Vector.length cs <> totalLen then
          MathError.raiseError (MathError.DimensionMismatch, "NfExt.sUnitGroup.fromCoords",
            "coordinate vector length does not match S-unit group rank")
        else
          let
            fun mulFree (i, acc) =
              if i >= freeRank then acc
              else
                let val e = Vector.sub (cs, i) in
                  if e = zeroI then mulFree (i + 1, acc)
                  else mulFree (i + 1, Nf.eltMul (k, acc, Nf.eltPow (k, Vector.sub (freeVec, i), e)))
                end
            val baseProd = mulFree (0, Nf.one k)
          in
            if hasTors then
              let val eT = IntInf.mod (Vector.sub (cs, freeRank), IntInf.fromInt w) in
                if eT = zeroI then baseProd
                else Nf.eltMul (k, baseProd, Nf.eltPow (k, tuGen, eT))
              end
            else baseProd
          end

      fun isZeroElt (x : Nf.elt) : bool = Vector.all R.isZero (Nf.toCoords x)

      fun toCoordsFn (x : Nf.elt) : IntInf.int vector option =
        if isZeroElt x then NONE
        else
          let
            val sResultOpt =
              if kLen = 0 then SOME ([], x)
              else
                let
                  val vList = List.map (fn pr =>
                    case Nf.eltVal (k, x, pr) of
                      SOME v => IntInf.fromInt v
                    | NONE => zeroI) primes
                  val targetIdl = List.foldl (fn ((pr, v), acc) =>
                    if v = zeroI then acc
                    else Ideal.mul (k, acc, Ideal.pow (k, Ideal.fromPrime (k, pr), v)))
                    (Ideal.fromInt (k, oneI)) (ListPair.zip (primes, vList))
                in
                  if Ideal.hnf (k, [x]) <> targetIdl then NONE
                  else
                    case solveUpperColHnf (hnfS, Vector.fromList vList) of
                      NONE => NONE
                    | SOME aVec =>
                        let
                          fun remS (j, acc) =
                            if j >= kLen then acc
                            else
                              let val aj = Vector.sub (aVec, j) in
                                if aj = zeroI then remS (j + 1, acc)
                                else remS (j + 1, Nf.eltMul (k, acc,
                                  Nf.eltPow (k, Vector.sub (sGensVec, j), IntInf.~ aj)))
                              end
                          val sList = List.tabulate (kLen, fn j => Vector.sub (aVec, j))
                        in
                          SOME (sList, remS (0, x))
                        end
                end
          in
            case sResultOpt of
              NONE => NONE
            | SOME (sExps, uPart) =>
                (case Bnf.isUnit (bnf, uPart) of
                   NONE => NONE
                 | SOME uAll =>
                     let
                       val rFu = List.length fus
                       val fuExps = List.take (uAll, rFu)
                       val tExp = List.nth (uAll, rFu)
                     in
                       if hasTors then SOME (Vector.fromList (fuExps @ sExps @ [tExp]))
                       else SOME (Vector.fromList (fuExps @ sExps))
                     end)
          end

      val mapHom = MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = "U_{K,S}",
          codomainName = "K^*",
          apply = fn gElt => fromCoordsFn (AbelianGroup.toCoords gElt),
          preimageOpt = SOME (fn x => Option.map (fn cs => AbelianGroup.fromCoords (grp, cs)) (toCoordsFn x))
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME false,
        kernelGensOpt = SOME [AbelianGroup.zero grp],
        imageGensOpt = SOME (if hasTors then tuGen :: freeGens else freeGens)
      }
    in
      {
        bnf = bnf,
        primes = primes,
        group = grp,
        torsionOrder = w,
        torsionGen = tuGen,
        freeGens = freeGens,
        toCoords = toCoordsFn,
        fromCoords = fromCoordsFn,
        hom = mapHom
      }
    end

  (* ---- Class Field Theory Abelian Extensions (H41) ---- *)

  fun abelianExtension (bnr : Bnr.t, subOpt : AbelianGroup.subgroup option) : abelian_ext =
    let
      val rayGrp = Bnr.group bnr
      val invs = AbelianGroup.invariants rayGrp
      val m = List.length invs
      val sub : AbelianGroup.subgroup =
        case subOpt of
          SOME s => s
        | NONE =>
            {
              index = SOME (AbelianGroup.order rayGrp),
              hnfRows = Vector.tabulate (m, fn i =>
                Vector.tabulate (m, fn j => if i = j then List.nth (invs, i) else zeroI))
            }
      val diagRels = Vector.tabulate (m, fn i =>
        Vector.tabulate (m, fn j => if i = j then List.nth (invs, i) else zeroI))
      val allRels = Vector.concat [diagRels, #hnfRows sub]
      val {group = galGrp, project, ...} =
        if m = 0 then
          let val g0 = AbelianGroup.fromInvariants (0, []) in
            {group = g0, project = fn _ => AbelianGroup.zero g0, lift = fn _ => Vector.fromList []}
          end
        else AbelianGroup.fromRelations (m, allRels)
      val cond = Bnr.conductor (bnr, SOME sub)
      val discInfo = Bnr.disc (bnr, SOME sub)
      fun artinMapFn (idl : Ideal.t) : AbelianGroup.elt =
        let val {coords, ...} = Bnr.isPrincipal (bnr, idl) in
          project (Vector.fromList coords)
        end
    in
      {
        bnr = bnr,
        subgroup = sub,
        galoisGroup = galGrp,
        conductor = cond,
        degree = AbelianGroup.order galGrp,
        disc = discInfo,
        artinMap = artinMapFn
      }
    end

  fun abelianDefiningPolys (ext : abelian_ext) : Nf.elt PolyCtx.poly list =
    Bnr.classField (#bnr ext, SOME (#subgroup ext))

  (* ---- Dirichlet and Finite-Order Hecke Characters (H43) ---- *)

  fun dirichletGroup (n : IntInf.int) : dirichlet_group = ZnStar.init n

  fun dirichletFromConrey (g : dirichlet_group, m : IntInf.int) : dirichlet_char =
    ZnStar.conreyChar (g, m)

  fun enumerateExps (invs : IntInf.int list) : IntInf.int list list =
    case invs of
      [] => [[]]
    | d :: ds =>
        let
          val dInt = IntInf.toInt d
          val tail = enumerateExps ds
        in
          List.concat (List.tabulate (dInt, fn k =>
            List.map (fn rest => IntInf.fromInt k :: rest) tail))
        end

  fun dirichletElements (g : dirichlet_group) : dirichlet_char list =
    let
      val invs = AbelianGroup.invariants (ZnStar.abelianGroup g)
    in
      List.map (fn exps => ZnStar.charFromVec (g, exps)) (enumerateExps invs)
    end

  fun dirichletConductor (g : dirichlet_group, chi : dirichlet_char) : IntInf.int =
    ZnStar.charConductor (g, chi)

  fun dirichletOrder (g : dirichlet_group, chi : dirichlet_char) : IntInf.int =
    ZnStar.charOrder (g, chi)

  fun dirichletIsPrimitive (g : dirichlet_group, chi : dirichlet_char) : bool =
    ZnStar.charConductor (g, chi) = ZnStar.modulus g

  fun dirichletEval (prec : int) (g : dirichlet_group, chi : dirichlet_char, a : IntInf.int) : CB.t =
    ZnStar.charEval prec (g, chi, a)

  fun dirichletEvalRat (g : dirichlet_group, chi : dirichlet_char, a : IntInf.int) : R.t option =
    if FactorInt.gcd (a, ZnStar.modulus g) <> oneI then NONE
    else SOME (ZnStar.charEvalRat (g, chi, a))

  fun heckeGroup (bnf : Bnf.t, modl : Ideal.modulus) : hecke_group =
    let val bnr = Bnr.init (bnf, modl, true) in
      {bnr = bnr, group = Bnr.group bnr}
    end

  fun heckeElements (hg : hecke_group) : hecke_char list =
    enumerateExps (AbelianGroup.invariants (#group hg))

  fun heckeConductor (hg : hecke_group, chi : hecke_char) : Ideal.modulus =
    Bnr.conductorOfChar (#bnr hg, chi)

  fun heckeOrder (hg : hecke_group, chi : hecke_char) : IntInf.int =
    AbelianGroup.charOrder (#group hg, chi)

  fun heckeMul (hg : hecke_group, c1 : hecke_char, c2 : hecke_char) : hecke_char =
    AbelianGroup.charMul (#group hg, c1, c2)

  fun heckeConj (hg : hecke_group, c : hecke_char) : hecke_char =
    AbelianGroup.charConj (#group hg, c)

  fun heckeEvalRat (hg : hecke_group, chi : hecke_char, idl : Ideal.t) : R.t option =
    let
      val bnr = #bnr hg
      val k = Bnf.nf (Bnr.bnf bnr)
      val (fMod, _) = Bnr.modulus bnr
      val (numI, denI) = Ideal.numDen (k, idl)
      val oneIdl = Ideal.fromInt (k, oneI)
    in
      if Ideal.add (k, numI, fMod) <> oneIdl orelse Ideal.add (k, denI, fMod) <> oneIdl then
        NONE
      else
        let
          val {coords, ...} = Bnr.isPrincipal (bnr, idl)
        in
          SOME (AbelianGroup.charEvalRational (#group hg, chi, coords))
        end
    end

  fun heckeEval (prec : int) (hg : hecke_group, chi : hecke_char, idl : Ideal.t) : CB.t =
    case heckeEvalRat (hg, chi, idl) of
      NONE => CB.zero
    | SOME r =>
        let
          val twoR = R.* (R.fromInt 2, r)
          val (s, c) = RealElem.sinCosPi prec (RB.fromRational prec twoR)
        in
          CB.rect (c, s)
        end

  fun heckeRootNumber (prec : int) (hg : hecke_group, chi : hecke_char) : CB.t =
    Bnr.rootNumber prec (#bnr hg, chi)
end
