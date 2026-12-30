(* Algebraic-geometric Goppa codes `C_L(D, G)` and differential residue codes
   `C_Omega(D, G)` over global algebraic function fields `F / F_q`, following
   Magma V2.30 Chapter `H166`.

   Implements: AG_CODE *)
structure AgCode :> AG_CODE =
struct
  structure FF = FiniteField
  structure PC = PolyCtx
  structure RF = RatFunc
  structure MC = MatCtx
  structure LC = LinCode
  structure FFB = FunFieldBudget
  structure AFF = AlgFunField
  structure PL = Places
  structure DV = Divisor
  structure RR = RiemannRoch

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  datatype kind = EvalCode | DiffCode

  type codeword = FF.elt vector

  type decode_result = {
    codeword : codeword,
    error : codeword,
    errorPositions : int list,
    locator : FF.elt AFF.elt option,
    auxDivisor : FF.elt DV.divisor option
  }

  datatype t = AG of {
    kind : kind,
    ff : FF.field,
    fld : FF.elt AFF.field,
    places : FF.elt PL.place vector,
    supportDiv : FF.elt DV.divisor,
    divisor : FF.elt DV.divisor,
    g : int,
    linCode : LC.t
  }

  (* ---- Small integer, sorting, and field compatibility helpers ---- *)

  fun intGcdExt (a : int, b : int) : int * int * int =
    if b = 0 then
      if a >= 0 then (a, 1, 0) else (~a, ~1, 0)
    else
      let
        val q = a div b
        val r = a - q * b
        val (g, x, y) = intGcdExt (b, r)
      in
        (g, y, x - q * y)
      end

  fun factorPrimePower (q : int) : (IntInf.int * int) option =
    if q < 2 then NONE
    else
      let
        fun smallestDiv d =
          if d * d > q then q
          else if q mod d = 0 then d
          else smallestDiv (if d = 2 then 3 else d + 2)
        val p = smallestDiv 2
        fun strip (rem, exp) =
          if rem = 1 then SOME (IntInf.fromInt p, exp)
          else if rem mod p = 0 then strip (rem div p, exp + 1)
          else NONE
      in
        strip (q, 0)
      end

  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split ([], l, r) = (l, r)
        | split ([x], l, r) = (x :: l, r)
        | split (x :: y :: rest, l, r) = split (rest, x :: l, y :: r)
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            (case cmp (x, y) of
               GREATER => y :: merge (x :: xs, ys)
             | _ => x :: merge (xs, y :: ys))
      fun sort [] = []
        | sort [x] = [x]
        | sort l =
            let val (a, b) = split (l, [], []) in
              merge (sort a, sort b)
            end
    in
      sort xs
    end

  fun sameFunField (ff : FF.field, f1 : FF.elt AFF.field, f2 : FF.elt AFF.field) : bool =
    if AFF.degree f1 <> AFF.degree f2 then false
    else
      let
        val bCtx = FF.fieldCtx ff
        val rfRing = #ring (RF.fieldCtx bCtx)
        val p1 = AFF.definingPoly f1
        val p2 = AFF.definingPoly f2
        val len1 = Vector.length p1
      in
        if len1 <> Vector.length p2 then false
        else
          let
            fun eqAt i =
              if i >= len1 then true
              else
                #equal rfRing (Vector.sub (p1, i), Vector.sub (p2, i))
                andalso eqAt (i + 1)
          in
            eqAt 0
          end
      end

  fun requireFieldMatch (oper : string, ff : FF.field, fld : FF.elt AFF.field) : unit =
    let
      val () =
        if not (AFF.isSeparable fld) then
          MathError.raiseError (MathError.Unsupported, oper,
            "AG codes require a separable algebraic function field over F_q(x)")
        else ()
    in
      case AFF.finiteFieldOpt fld of
        NONE =>
          MathError.raiseError (MathError.Domain, oper,
            "AG codes require a global function field over a finite field")
      | SOME ffCtx =>
          let
            val pOk = #prime ffCtx = FF.prime ff
            val dOk = #degree ffCtx = FF.degree ff
            val qOk = #order ffCtx = FF.order ff
          in
            if not (pOk andalso dOk andalso qOk) then
              MathError.raiseError (MathError.RingMismatch, oper,
                "finite field does not match the constant field of the function field")
            else
              let
                val degInf = IntInf.fromInt (FF.degree ff)
                val genE = FF.gen ff
                val powFf = FF.pow (ff, genE, degInf)
                val powCtx = RingCtx.pow (#ring (#field ffCtx)) (genE, degInf)
              in
                if powFf = powCtx then ()
                else
                  MathError.raiseError (MathError.RingMismatch, oper,
                    "finite field defining modulus differs from the function field constant field")
              end
          end
    end

  fun validatePlacesAndDivisor
      (oper : string,
       ff : FF.field,
       places : FF.elt PL.place vector,
       divisor : FF.elt DV.divisor)
      : FF.elt AFF.field * FF.elt DV.divisor =
    let
      val n = Vector.length places
      val () =
        if n < 1 then
          MathError.raiseError (MathError.Domain, oper,
            "AG code requires at least one rational evaluation place")
        else ()
      val () = MathBudget.checkMatrixDim (MathBudget.default, oper, n, n)
      val fld = DV.field divisor
      val () = requireFieldMatch (oper, ff, fld)
      fun checkPlace i =
        if i >= n then ()
        else
          let val pl = Vector.sub (places, i) in
            if not (sameFunField (ff, fld, PL.field pl)) then
              MathError.raiseError (MathError.RingMismatch, oper,
                "evaluation place belongs to a different function field")
            else if PL.degreeOverBase pl <> 1 then
              MathError.raiseError (MathError.Domain, oper,
                "every evaluation place must have degree 1 over the base finite field")
            else if DV.valuation (divisor, pl) <> 0 then
              MathError.raiseError (MathError.Domain, oper,
                "divisor support must be disjoint from the evaluation places")
            else
              checkPlace (i + 1)
          end
      val () = checkPlace 0
      val placeList = Vector.foldr (op ::) [] places
      val sortedPlaces = mergeSort PL.compare placeList
      fun checkDistinct [] = ()
        | checkDistinct [_] = ()
        | checkDistinct (p1 :: (rest as p2 :: _)) =
            if PL.equal (p1, p2) then
              MathError.raiseError (MathError.Domain, oper,
                "evaluation places must be pairwise distinct")
            else checkDistinct rest
      val () = checkDistinct sortedPlaces
      val supportDiv = DV.fromList (fld, List.map (fn p => (p, 1)) placeList)
    in
      (fld, supportDiv)
    end

  fun resToBase (oper : string, pl : FF.elt PL.place, res : FF.elt PL.res_elt) : FF.elt =
    case PL.residueToBaseOpt (pl, res) of
      SOME c => c
    | NONE =>
        MathError.raiseError (MathError.Domain, oper,
          "residue does not lie in the base finite field (place degree > 1)")

  fun evalAtPlace (oper : string, pl : FF.elt PL.place, a : FF.elt AFF.elt) : FF.elt =
    case PL.evaluateOpt (pl, a) of
      NONE =>
        MathError.raiseError (MathError.DivByZero, oper,
          "function has a pole at an evaluation place")
    | SOME res => resToBase (oper, pl, res)

  (* Precomputed affine coordinates (x(P), y(P)) when both x and y lie in O_P,
     accelerating repeated homomorphism evaluations while falling back to
     Places.evaluateOpt whenever any denominator vanishes or P is infinite. *)
  type place_eval_ctx = {
    place : FF.elt PL.place,
    xyOpt : (FF.elt * FF.elt) option
  }

  fun makePlaceEvalCtx (fld : FF.elt AFF.field, pl : FF.elt PL.place) : place_eval_ctx =
    let
      val xyOpt =
        case PL.evaluateOpt (pl, AFF.baseGen fld) of
          NONE => NONE
        | SOME rx =>
            (case PL.residueToBaseOpt (pl, rx) of
               NONE => NONE
             | SOME xv =>
                 (case PL.evaluateOpt (pl, AFF.gen fld) of
                    NONE => NONE
                  | SOME ry =>
                      (case PL.residueToBaseOpt (pl, ry) of
                         NONE => NONE
                       | SOME yv => SOME (xv, yv))))
    in
      {place = pl, xyOpt = xyOpt}
    end

  fun evalPolyHorner (ff : FF.field, p : FF.elt PC.poly, x : FF.elt) : FF.elt =
    let
      val len = Vector.length p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, FF.add (ff, FF.mul (ff, acc, x), Vector.sub (p, i)))
    in
      go (len - 1, FF.zero ff)
    end

  fun evalAtPlaceOptCtx
      (oper : string,
       ff : FF.field,
       fld : FF.elt AFF.field,
       ctx : place_eval_ctx,
       a : FF.elt AFF.elt) : FF.elt option =
    if AFF.isZero (fld, a) then SOME (FF.zero ff)
    else
      case #xyOpt ctx of
        NONE =>
          Option.map (fn r => resToBase (oper, #place ctx, r))
            (PL.evaluateOpt (#place ctx, a))
      | SOME (xv, yv) =>
          let
            val coeffs = AFF.toCoeffs (fld, a)
            val d = Vector.length coeffs
            fun loop (j, yPow, acc) =
              if j >= d then SOME acc
              else
                let
                  val rf = Vector.sub (coeffs, j)
                  val numP = RF.numerator rf
                in
                  if Vector.length numP = 0 then
                    loop (j + 1, FF.mul (ff, yPow, yv), acc)
                  else
                    let val denVal = evalPolyHorner (ff, RF.denominator rf, xv) in
                      if FF.isZero denVal then NONE
                      else
                        let
                          val numVal = evalPolyHorner (ff, numP, xv)
                          val term = FF.mul (ff, FF.divF (ff, numVal, denVal), yPow)
                        in
                          loop (j + 1, FF.mul (ff, yPow, yv), FF.add (ff, acc, term))
                        end
                    end
                end
          in
            case loop (0, FF.one ff, FF.zero ff) of
              SOME v => SOME v
            | NONE =>
                Option.map (fn r => resToBase (oper, #place ctx, r))
                  (PL.evaluateOpt (#place ctx, a))
          end

  fun evalAtPlaceCtx
      (oper : string,
       ff : FF.field,
       fld : FF.elt AFF.field,
       ctx : place_eval_ctx,
       a : FF.elt AFF.elt) : FF.elt =
    case evalAtPlaceOptCtx (oper, ff, fld, ctx, a) of
      SOME v => v
    | NONE =>
        MathError.raiseError (MathError.DivByZero, oper,
          "function has a pole at an evaluation place")

  (* ---- Evaluation and differential AG code constructors ---- *)

  fun buildEvalLinCode
      (oper : string,
       ff : FF.field,
       fld : FF.elt AFF.field,
       places : FF.elt PL.place vector,
       divisor : FF.elt DV.divisor) : LC.t =
    let
      val n = Vector.length places
      val basisVec = RR.basis divisor
      val r = Vector.length basisVec
    in
      if r = 0 then LC.zeroCode (ff, n)
      else
        let
          val evalCtxs = Vector.map (fn pl => makePlaceEvalCtx (fld, pl)) places
          val genMat =
            Vector.tabulate (r, fn a =>
              let val fa = Vector.sub (basisVec, a) in
                Vector.tabulate (n, fn i =>
                  evalAtPlaceCtx (oper, ff, fld, Vector.sub (evalCtxs, i), fa))
              end)
        in
          LC.fromGeneratorMatrix (ff, genMat)
        end
    end

  fun buildDiffLinCode
      (oper : string,
       ff : FF.field,
       fld : FF.elt AFF.field,
       places : FF.elt PL.place vector,
       supportDiv : FF.elt DV.divisor,
       divisor : FF.elt DV.divisor) : LC.t =
    let
      val n = Vector.length places
      val dSpace = RR.differentialSpace (DV.sub (divisor, supportDiv))
      val diffBasis = #basis dSpace
      val r = Vector.length diffBasis
    in
      if r = 0 then LC.zeroCode (ff, n)
      else
        let
          (* Every w in Omega(G - D) has at most a simple pole at each P_i in D
             since supp(G) cap supp(D) = empty. Compute one local simple-pole
             reference differential eta_i = pi_i^(-1) d(pi_i), its inverse
             coefficient invEta_i = pi_i / (d(pi_i)/dx), and its exact residue
             res_{P_i}(eta_i) via Divisor.residue per place P_i, then
             res_{P_i}(w) = (coeff(w) * invEta_i)(P_i) * res_{P_i}(eta_i). *)
          val evalCtxs = Vector.map (fn pl => makePlaceEvalCtx (fld, pl)) places
          val placeRefs =
            Vector.tabulate (n, fn i =>
              let
                val pl = Vector.sub (places, i)
                val pi = PL.uniformizer pl
                val dPi = AFF.derivBase (fld, pi)
              in
                if AFF.isZero (fld, dPi) then NONE
                else
                  let
                    val eta = DV.differential (fld, AFF.divF (fld, dPi, pi))
                    val rEta = resToBase (oper, pl, DV.residue (eta, pl))
                  in
                    if FF.isZero rEta then NONE
                    else SOME (AFF.divF (fld, pi, dPi), rEta)
                  end
              end)
          val resMat =
            Vector.tabulate (r, fn a =>
              let
                val wa = Vector.sub (diffBasis, a)
                val coeffWa = DV.differentialCoeff wa
              in
                Vector.tabulate (n, fn i =>
                  let
                    val pl = Vector.sub (places, i)
                    val ectx = Vector.sub (evalCtxs, i)
                  in
                    case Vector.sub (placeRefs, i) of
                      NONE => resToBase (oper, pl, DV.residue (wa, pl))
                    | SOME (invEta, rEta) =>
                        let val ratio = AFF.mul (fld, coeffWa, invEta) in
                          case evalAtPlaceOptCtx (oper, ff, fld, ectx, ratio) of
                            SOME v => FF.mul (ff, v, rEta)
                          | NONE => resToBase (oper, pl, DV.residue (wa, pl))
                        end
                  end)
              end)
        in
          LC.fromGeneratorMatrix (ff, resMat)
        end
    end

  fun evalCode {field : FF.field,
                places : FF.elt PL.place vector,
                divisor : FF.elt DV.divisor} : t =
    let
      val oper = "AgCode.evalCode"
      val (fld, supportDiv) = validatePlacesAndDivisor (oper, field, places, divisor)
      val g = AFF.genus fld
      val lc = buildEvalLinCode (oper, field, fld, places, divisor)
    in
      AG {
        kind = EvalCode,
        ff = field,
        fld = fld,
        places = places,
        supportDiv = supportDiv,
        divisor = divisor,
        g = g,
        linCode = lc
      }
    end

  fun diffCode {field : FF.field,
                places : FF.elt PL.place vector,
                divisor : FF.elt DV.divisor} : t =
    let
      val oper = "AgCode.diffCode"
      val (fld, supportDiv) = validatePlacesAndDivisor (oper, field, places, divisor)
      val g = AFF.genus fld
      val lc = buildDiffLinCode (oper, field, fld, places, supportDiv, divisor)
    in
      AG {
        kind = DiffCode,
        ff = field,
        fld = fld,
        places = places,
        supportDiv = supportDiv,
        divisor = divisor,
        g = g,
        linCode = lc
      }
    end

  fun dualCode (AG {kind, ff, fld, places, supportDiv, divisor, g, ...}) : t =
    case kind of
      EvalCode =>
        let
          val lc = buildDiffLinCode ("AgCode.dualCode", ff, fld, places, supportDiv, divisor)
        in
          AG {
            kind = DiffCode,
            ff = ff,
            fld = fld,
            places = places,
            supportDiv = supportDiv,
            divisor = divisor,
            g = g,
            linCode = lc
          }
        end
    | DiffCode =>
        let
          val lc = buildEvalLinCode ("AgCode.dualCode", ff, fld, places, divisor)
        in
          AG {
            kind = EvalCode,
            ff = ff,
            fld = fld,
            places = places,
            supportDiv = supportDiv,
            divisor = divisor,
            g = g,
            linCode = lc
          }
        end

  (* ---- Built-in classical AG code families ---- *)

  fun polyFromList (ff : FF.field, cs : FF.elt list) : FF.elt PC.poly =
    PC.normalize (#ring (FF.fieldCtx ff)) (Vector.fromList cs)

  fun hermitianSetup (oper : string, q : int, m : int)
      : FF.field * FF.elt PL.place vector * FF.elt DV.divisor =
    case factorPrimePower q of
      NONE =>
        MathError.raiseError (MathError.Domain, oper,
          "Hermitian parameter q must be a prime power >= 2")
    | SOME (p, r) =>
        let
          val qInf = IntInf.fromInt q
          val nInf = IntInf.* (qInf, IntInf.* (qInf, qInf))
          val maxDimInf = IntInf.fromInt (#maxMatrixDim MathBudget.default)
          val () =
            if IntInf.> (nInf, maxDimInf) then
              MathError.raiseError (MathError.Budget, oper,
                "Hermitian code length q^3 = " ^ IntInf.toString nInf
                ^ " exceeds matrix dimension budget")
            else ()
          val ff = FF.init (p, 2 * r)
          val ffCtx = FF.finiteFieldCtx ff
          val zeroE = FF.zero ff
          val oneE = FF.one ff
          val negOneE = FF.neg (ff, oneE)
          (* y^q + y - x^(q+1) = 0 in F_(q^2)[x][y] *)
          val c0 = PC.normalize (#ring (FF.fieldCtx ff))
            (Vector.tabulate (q + 2, fn i => if i = q + 1 then negOneE else zeroE))
          val c1 = polyFromList (ff, [oneE])
          val zeroP : FF.elt PC.poly = Vector.fromList []
          val defPoly =
            Vector.tabulate (q + 1, fn j =>
              if j = 0 then c0
              else if j = 1 then c1
              else if j = q then c1
              else zeroP)
          val fld = AFF.createFiniteFieldPoly (FFB.default, ffCtx, defPoly, {xName = "x", yName = "y"})
          val infPlaces = PL.infinitePlaces fld
          val pInf =
            case infPlaces of
              [p0] => p0
            | _ =>
                MathError.raiseError (MathError.Singular, oper,
                  "Hermitian curve must have a unique rational infinite place")
          val affPlaces =
            mergeSort PL.compare (List.filter PL.isFinite (PL.rationalPlaces fld))
          val placesVec = Vector.fromList affPlaces
          val gDiv = DV.scale (m, DV.fromPlace pInf)
        in
          (ff, placesVec, gDiv)
        end

  fun hermitianCode (q : int, m : int) : t =
    let
      val (ff, placesVec, gDiv) = hermitianSetup ("AgCode.hermitianCode", q, m)
    in
      evalCode {field = ff, places = placesVec, divisor = gDiv}
    end

  fun hermitianDualCode (q : int, m : int) : t =
    let
      val (ff, placesVec, gDiv) = hermitianSetup ("AgCode.hermitianDualCode", q, m)
    in
      diffCode {field = ff, places = placesVec, divisor = gDiv}
    end

  fun weierstrassDiscriminant
      (ff : FF.field, a1 : FF.elt, a2 : FF.elt, a3 : FF.elt, a4 : FF.elt, a6 : FF.elt) : FF.elt =
    let
      fun add (x, y) = FF.add (ff, x, y)
      fun sub (x, y) = FF.sub (ff, x, y)
      fun mul (x, y) = FF.mul (ff, x, y)
      fun ofI k = FF.ofInt (ff, IntInf.fromInt k)
      val b2 = add (mul (a1, a1), mul (ofI 4, a2))
      val b4 = add (mul (ofI 2, a4), mul (a1, a3))
      val b6 = add (mul (a3, a3), mul (ofI 4, a6))
      val b8 =
        sub
          (add
             (add (mul (mul (a1, a1), a6), mul (ofI 4, mul (a2, a6))),
              mul (a2, mul (a3, a3))),
           add (mul (a1, mul (a3, a4)), mul (a4, a4)))
      val t1 = FF.neg (ff, mul (mul (b2, b2), b8))
      val t2 = FF.neg (ff, mul (ofI 8, mul (b4, mul (b4, b4))))
      val t3 = FF.neg (ff, mul (ofI 27, mul (b6, b6)))
      val t4 = mul (ofI 9, mul (b2, mul (b4, b6)))
    in
      add (add (t1, t2), add (t3, t4))
    end

  fun ellipticCode {field : FF.field,
                    a1 : FF.elt,
                    a2 : FF.elt,
                    a3 : FF.elt,
                    a4 : FF.elt,
                    a6 : FF.elt,
                    m : int} : t =
    let
      val oper = "AgCode.ellipticCode"
      val disc = weierstrassDiscriminant (field, a1, a2, a3, a4, a6)
      val () =
        if FF.isZero disc then
          MathError.raiseError (MathError.Singular, oper,
            "Weierstrass cubic is singular (discriminant is zero)")
        else ()
      val zeroE = FF.zero field
      val oneE = FF.one field
      (* y^2 + (a1*x + a3)*y - (x^3 + a2*x^2 + a4*x + a6) = 0 *)
      val c0 = polyFromList (field, [
        FF.neg (field, a6),
        FF.neg (field, a4),
        FF.neg (field, a2),
        FF.neg (field, oneE)
      ])
      val c1 = polyFromList (field, [a3, a1])
      val c2 = polyFromList (field, [oneE])
      val defPoly = Vector.fromList [c0, c1, c2]
      val fld = AFF.createFiniteFieldPoly (FFB.default, FF.finiteFieldCtx field, defPoly, {xName = "x", yName = "y"})
      val () =
        if AFF.genus fld <> 1 then
          MathError.raiseError (MathError.Singular, oper,
            "curve does not define a smooth genus-1 elliptic function field")
        else ()
      val pInf =
        case PL.infinitePlaces fld of
          [p0] => p0
        | _ =>
            MathError.raiseError (MathError.Singular, oper,
              "elliptic curve must have a unique rational infinite place")
      val affPlaces = mergeSort PL.compare (List.filter PL.isFinite (PL.rationalPlaces fld))
      val () =
        if List.null affPlaces then
          MathError.raiseError (MathError.Domain, oper,
            "elliptic curve has no affine rational places over the base field")
        else ()
      val gDiv = DV.scale (m, DV.fromPlace pInf)
      val _ = zeroE
    in
      evalCode {field = field, places = Vector.fromList affPlaces, divisor = gDiv}
    end

  fun ellipticShortCode {field : FF.field, a : FF.elt, b : FF.elt, m : int} : t =
    let
      val z = FF.zero field
    in
      ellipticCode {field = field, a1 = z, a2 = z, a3 = z, a4 = a, a6 = b, m = m}
    end

  (* Lagrange interpolation polynomial w(x) over ff with w(xs[i]) = ys[i]. *)
  fun lagrangeInterpolate (ff : FF.field, xs : FF.elt vector, ys : FF.elt vector) : FF.elt PC.poly =
    let
      val rCtx = #ring (FF.fieldCtx ff)
      val n = Vector.length xs
      val zeroP : FF.elt PC.poly = Vector.fromList []
      val oneP = polyFromList (ff, [FF.one ff])
      fun buildTerm i =
        let
          val xi = Vector.sub (xs, i)
          val yi = Vector.sub (ys, i)
        in
          if FF.isZero yi then zeroP
          else
            let
              fun prodJ (j, numP, denE) =
                if j >= n then (numP, denE)
                else if j = i then prodJ (j + 1, numP, denE)
                else
                  let
                    val xj = Vector.sub (xs, j)
                    val lin = polyFromList (ff, [FF.neg (ff, xj), FF.one ff])
                    val diff = FF.sub (ff, xi, xj)
                  in
                    prodJ (j + 1, PC.mul rCtx (numP, lin), FF.mul (ff, denE, diff))
                  end
              val (numP, denE) = prodJ (0, oneP, FF.one ff)
              val scale = FF.divF (ff, yi, denE)
            in
              PC.mul rCtx (polyFromList (ff, [scale]), numP)
            end
        end
      fun sumI (i, acc) =
        if i >= n then acc
        else sumI (i + 1, PC.add rCtx (acc, buildTerm i))
    in
      sumI (0, zeroP)
    end

  fun rationalAgCode {field : FF.field,
                      evalPoints : FF.elt vector,
                      multipliers : FF.elt vector option,
                      dimension : int} : t =
    let
      val oper = "AgCode.rationalAgCode"
      val n = Vector.length evalPoints
      val () =
        if n < 1 then
          MathError.raiseError (MathError.Domain, oper,
            "rational AG code requires at least one evaluation point")
        else if dimension < 0 orelse dimension > n then
          MathError.raiseError (MathError.Domain, oper,
            "dimension must satisfy 0 <= dimension <= length")
        else ()
      fun checkDistinct i =
        if i >= n then ()
        else
          let
            val xi = Vector.sub (evalPoints, i)
            fun checkJ j =
              if j >= n then ()
              else if Vector.sub (evalPoints, j) = xi then
                MathError.raiseError (MathError.Domain, oper,
                  "evaluation points must be pairwise distinct")
              else checkJ (j + 1)
          in
            checkJ (i + 1);
            checkDistinct (i + 1)
          end
      val () = checkDistinct 0
      val oneE = FF.one field
      val zeroE = FF.zero field
      (* Rational function field F_q(x) modeled by y - x = 0 *)
      val defPoly = Vector.fromList [
        polyFromList (field, [zeroE, FF.neg (field, oneE)]),
        polyFromList (field, [oneE])
      ]
      val fld = AFF.createFiniteFieldPoly (FFB.default, FF.finiteFieldCtx field, defPoly, {xName = "x", yName = "y"})
      val pInf =
        case PL.infinitePlaces fld of
          [p0] => p0
        | _ =>
            MathError.raiseError (MathError.Singular, oper,
              "rational function field must have a unique infinite place")
      val placesVec =
        Vector.tabulate (n, fn i =>
          case PL.placesAboveLinear (fld, Vector.sub (evalPoints, i)) of
            [pl] => pl
          | _ =>
              MathError.raiseError (MathError.Singular, oper,
                "expected unique linear place above x - alpha"))
      val baseDiv = DV.scale (dimension - 1, DV.fromPlace pInf)
      val gDiv =
        case multipliers of
          NONE => baseDiv
        | SOME mults =>
            if Vector.length mults <> n then
              MathError.raiseError (MathError.DimensionMismatch, oper,
                "multipliers length does not match evalPoints length")
            else
              let
                fun checkNz i =
                  if i >= n then ()
                  else if FF.isZero (Vector.sub (mults, i)) then
                    MathError.raiseError (MathError.Domain, oper,
                      "GRS multipliers must all be nonzero")
                  else checkNz (i + 1)
                val () = checkNz 0
                val allOnes = Vector.all (fn c => c = oneE) mults
              in
                if allOnes then baseDiv
                else
                  let
                    val invMults = Vector.map (fn c => FF.inv (field, c)) mults
                    val wPoly = lagrangeInterpolate (field, evalPoints, invMults)
                    val wElt = AFF.fromBasePoly (fld, wPoly)
                  in
                    DV.add (baseDiv, DV.principalDivisor (fld, wElt))
                  end
              end
    in
      evalCode {field = field, places = placesVec, divisor = gDiv}
    end

  (* ---- Inspection and LinCode projection ---- *)

  fun kindOf (AG r) = #kind r
  fun field (AG r) = #ff r
  fun funField (AG r) = #fld r
  fun places (AG r) = #places r
  fun supportDivisor (AG r) = #supportDiv r
  fun divisor (AG r) = #divisor r
  fun genus (AG r) = #g r
  fun length (AG r) = LC.length (#linCode r)
  fun dimension (AG r) = LC.dimension (#linCode r)
  fun toLinCode (AG r) = #linCode r
  fun generatorMatrix (AG r) = LC.generatorMatrix (#linCode r)
  fun parityCheckMatrix (AG r) = LC.parityCheckMatrix (#linCode r)
  fun member (AG r, v) = LC.member (#linCode r, v)
  fun encode (AG r, msg) = LC.encode (#linCode r, msg)

  fun designedMinimumDistance (AG {kind, places, divisor, g, linCode, ...}) : int =
    if LC.dimension linCode = 0 then 0
    else
      let
        val n = Vector.length places
        val degG = DV.degree divisor
      in
        case kind of
          EvalCode => Int.max (1, n - degG)
        | DiffCode => Int.max (1, degG - (2 * g - 2))
      end

  fun decodingRadius (c as AG {g, ...}) : int =
    let
      val dStar = designedMinimumDistance c
    in
      Int.max (0, (dStar - 1 - g) div 2)
    end

  fun evalFunction (AG {places, ...}, f : FF.elt AFF.elt) : codeword =
    Vector.map (fn pl => evalAtPlace ("AgCode.evalFunction", pl, f)) places

  fun residueDifferential (AG {places, ...}, w : FF.elt DV.differential) : codeword =
    Vector.map (fn pl => resToBase ("AgCode.residueDifferential", pl, DV.residue (w, pl))) places

  (* ---- Skorobogatov-Vladut algebraic error-locator decoding ---- *)

  fun evalBasisAtPlaces
      (oper : string,
       ff : FF.field,
       fld : FF.elt AFF.field,
       evalCtxs : place_eval_ctx vector,
       basisVec : FF.elt AFF.elt vector) : FF.elt MC.mat =
    let
      val r = Vector.length basisVec
      val n = Vector.length evalCtxs
    in
      Vector.tabulate (r, fn a =>
        let val fa = Vector.sub (basisVec, a) in
          Vector.tabulate (n, fn i =>
            evalAtPlaceCtx (oper, ff, fld, Vector.sub (evalCtxs, i), fa))
        end)
    end

  fun combineFunction
      (fld : FF.elt AFF.field,
       coeffs : FF.elt vector,
       basisVec : FF.elt AFF.elt vector) : FF.elt AFF.elt =
    let
      val r = Vector.length basisVec
      fun loop (a, acc) =
        if a >= r then acc
        else
          let val ca = Vector.sub (coeffs, a) in
            if FF.isZero ca then loop (a + 1, acc)
            else
              loop (a + 1,
                AFF.add (fld, acc,
                  AFF.mul (fld, AFF.fromBase (fld, ca), Vector.sub (basisVec, a))))
          end
    in
      loop (0, AFF.zero fld)
    end

  fun locatorEvals (ff : FF.field, lambda : FF.elt vector, evalF : FF.elt MC.mat, n : int) : FF.elt vector =
    let
      val r = Vector.length lambda
    in
      Vector.tabulate (n, fn i =>
        let
          fun sumA (a, acc) =
            if a >= r then acc
            else
              let val la = Vector.sub (lambda, a) in
                if FF.isZero la then sumA (a + 1, acc)
                else
                  let val faI = Vector.sub (Vector.sub (evalF, a), i) in
                    if FF.isZero faI then sumA (a + 1, acc)
                    else sumA (a + 1, FF.add (ff, acc, FF.mul (ff, la, faI)))
                  end
              end
        in
          sumA (0, FF.zero ff)
        end)
    end

  fun zerosOfVec (v : FF.elt vector) : int list =
    let
      val n = Vector.length v
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else if FF.isZero (Vector.sub (v, i)) then collect (i + 1, i :: acc)
        else collect (i + 1, acc)
    in
      collect (0, [])
    end

  fun intersectSortedInts ([], _) = []
    | intersectSortedInts (_, []) = []
    | intersectSortedInts (x :: xs, y :: ys) =
        if x = y then x :: intersectSortedInts (xs, ys)
        else if x < y then intersectSortedInts (xs, y :: ys)
        else intersectSortedInts (x :: xs, ys)

  fun tryRecoverFromPositions
      (c as AG {ff, fld, linCode, ...},
       auxDiv : FF.elt DV.divisor,
       basisF : FF.elt AFF.elt vector,
       lambda : FF.elt vector,
       received : codeword,
       positions : int list) : decode_result option =
    let
      val m = List.length positions
      val n = LC.length linCode
      val red = LC.redundancy linCode
      val dStar = designedMinimumDistance c
      val maxUnique = if dStar > 0 then (dStar - 1) div 2 else 0
    in
      if m = 0 orelse m > red then NONE
      else
        let
          val fCtx = FF.fieldCtx ff
          val hMat = LC.parityCheckMatrix linCode
          val synd = LC.syndrome (linCode, received)
          val posVec = Vector.fromList positions
          (* Build m-by-red matrix B with B_{p, r} = H_{r, positions[p]} so e_J * B = synd. *)
          val bMat =
            Vector.tabulate (m, fn p =>
              let val jp = Vector.sub (posVec, p) in
                Vector.tabulate (red, fn r => Vector.sub (Vector.sub (hMat, r), jp))
              end)
        in
          if MC.rank fCtx bMat <> m then NONE
          else
            case MC.inverseImage fCtx (bMat, Vector.fromList [synd]) of
              NONE => NONE
            | SOME solMat =>
                let
                  val eJ = Vector.sub (solMat, 0)
                  val zeroE = FF.zero ff
                  fun lookupErr idx =
                    let
                      fun scan p =
                        if p >= m then zeroE
                        else if Vector.sub (posVec, p) = idx then Vector.sub (eJ, p)
                        else scan (p + 1)
                    in
                      scan 0
                    end
                  val errVec = Vector.tabulate (n, lookupErr)
                  val cw = Vector.tabulate (n, fn i =>
                    FF.sub (ff, Vector.sub (received, i), Vector.sub (errVec, i)))
                  val wt = LC.hammingWeight errVec
                in
                  if wt > maxUnique orelse not (LC.member (linCode, cw)) then NONE
                  else
                    let
                      fun collectNz (i, acc) =
                        if i >= n then List.rev acc
                        else if FF.isZero (Vector.sub (errVec, i)) then collectNz (i + 1, acc)
                        else collectNz (i + 1, i :: acc)
                      val nzPos = collectNz (0, [])
                      val locElt = combineFunction (fld, lambda, basisF)
                    in
                      SOME {
                        codeword = cw,
                        error = errVec,
                        errorPositions = nzPos,
                        locator = SOME locElt,
                        auxDivisor = SOME auxDiv
                      }
                    end
                end
        end
    end

  fun tryCandidates
      (c as AG {ff, places, ...},
       auxDiv : FF.elt DV.divisor,
       basisF : FF.elt AFF.elt vector,
       evalF : FF.elt MC.mat,
       received : codeword,
       lambdas : FF.elt vector list) : decode_result option =
    case lambdas of
      [] => NONE
    | firstLam :: restLams =>
        let
          val n = Vector.length places
          val zeroLists =
            List.map (fn lam => (lam, zerosOfVec (locatorEvals (ff, lam, evalF, n)))) lambdas
          val commonZeros =
            List.foldl (fn ((_, zs), acc) => intersectSortedInts (acc, zs))
              (#2 (hd zeroLists)) (tl zeroLists)
        in
          case tryRecoverFromPositions (c, auxDiv, basisF, firstLam, received, commonZeros) of
            SOME res => SOME res
          | NONE =>
              let
                fun tryEach [] = NONE
                  | tryEach ((lam, zs) :: xs) =
                      (case tryRecoverFromPositions (c, auxDiv, basisF, lam, received, zs) of
                         SOME res => SOME res
                       | NONE => tryEach xs)
                val _ = restLams
              in
                tryEach zeroLists
              end
        end

  fun decodeWithDivisor
      (c as AG {kind, ff, fld, places, divisor, linCode, ...},
       auxDiv : FF.elt DV.divisor,
       received : codeword) : decode_result option =
    let
      val oper = "AgCode.decodeWithDivisor"
      val n = Vector.length places
      val () =
        if Vector.length received <> n then
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "received vector length does not match AG code length")
        else if not (sameFunField (ff, fld, DV.field auxDiv)) then
          MathError.raiseError (MathError.RingMismatch, oper,
            "auxiliary divisor belongs to a different function field")
        else ()
      fun checkDisjoint i =
        if i >= n then ()
        else if DV.valuation (auxDiv, Vector.sub (places, i)) <> 0 then
          MathError.raiseError (MathError.Domain, oper,
            "auxiliary divisor support must be disjoint from the evaluation places")
        else checkDisjoint (i + 1)
      val () = checkDisjoint 0
    in
      if LC.member (linCode, received) then
        SOME {
          codeword = received,
          error = Vector.tabulate (n, fn _ => FF.zero ff),
          errorPositions = [],
          locator = NONE,
          auxDivisor = NONE
        }
      else
        let
          val fCtx = FF.fieldCtx ff
          val basisF = RR.basis auxDiv
          val r1 = Vector.length basisF
        in
          if r1 = 0 then NONE
          else
            let
              val evalCtxs = Vector.map (fn pl => makePlaceEvalCtx (fld, pl)) places
              val evalF = evalBasisAtPlaces (oper, ff, fld, evalCtxs, basisF)
            in
              case kind of
                EvalCode =>
                  let
                    val basisGF = RR.basis (DV.add (divisor, auxDiv))
                    val r2 = Vector.length basisGF
                    val evalGF = evalBasisAtPlaces (oper, ff, fld, evalCtxs, basisGF)
                    (* Solve y_i * f(P_i) - u(P_i) = 0 for (f, u) in L(F) x L(G + F), f <> 0. *)
                    val sysMat =
                      Vector.tabulate (r1 + r2, fn row =>
                        if row < r1 then
                          let val fRow = Vector.sub (evalF, row) in
                            Vector.tabulate (n, fn i =>
                              FF.mul (ff, Vector.sub (received, i), Vector.sub (fRow, i)))
                          end
                        else
                          let val uRow = Vector.sub (evalGF, row - r1) in
                            Vector.tabulate (n, fn i =>
                              FF.neg (ff, Vector.sub (uRow, i)))
                          end)
                    val kerMat = MC.ker fCtx sysMat
                    val numK = Vector.length kerMat
                    fun collectLambdas (kIdx, acc) =
                      if kIdx >= numK then List.rev acc
                      else
                        let
                          val kv = Vector.sub (kerMat, kIdx)
                          val lam = Vector.tabulate (r1, fn a => Vector.sub (kv, a))
                        in
                          if Vector.all FF.isZero lam then collectLambdas (kIdx + 1, acc)
                          else collectLambdas (kIdx + 1, lam :: acc)
                        end
                    val lambdas = collectLambdas (0, [])
                  in
                    tryCandidates (c, auxDiv, basisF, evalF, received, lambdas)
                  end
              | DiffCode =>
                  let
                    val basisGmF = RR.basis (DV.sub (divisor, auxDiv))
                    val r2 = Vector.length basisGmF
                  in
                    if r2 = 0 then NONE
                    else
                      let
                        val evalGmF = evalBasisAtPlaces (oper, ff, fld, evalCtxs, basisGmF)
                        (* Syndrome matrix S_{a, b} = sum_i y_i * f_a(P_i) * h_b(P_i). *)
                        val syndMat =
                          Vector.tabulate (r1, fn a =>
                            let val fRow = Vector.sub (evalF, a) in
                              Vector.tabulate (r2, fn b =>
                                let
                                  val hRow = Vector.sub (evalGmF, b)
                                  fun sumI (i, acc) =
                                    if i >= n then acc
                                    else
                                      let
                                        val yi = Vector.sub (received, i)
                                        val faI = Vector.sub (fRow, i)
                                        val hbI = Vector.sub (hRow, i)
                                      in
                                        if FF.isZero yi orelse FF.isZero faI orelse FF.isZero hbI then
                                          sumI (i + 1, acc)
                                        else
                                          sumI (i + 1,
                                            FF.add (ff, acc,
                                              FF.mul (ff, yi, FF.mul (ff, faI, hbI))))
                                      end
                                in
                                  sumI (0, FF.zero ff)
                                end)
                            end)
                        val kerMat = MC.ker fCtx syndMat
                        val lambdas = Vector.foldr (op ::) [] kerMat
                      in
                        tryCandidates (c, auxDiv, basisF, evalF, received, lambdas)
                      end
                  end
            end
        end
    end

  fun findAuxDivisor
      (fld : FF.elt AFF.field,
       places : FF.elt PL.place vector,
       divisor : FF.elt DV.divisor,
       minDeg : int,
       maxDeg : int) : FF.elt DV.divisor option =
    let
      val n = Vector.length places
      fun inD (pl : FF.elt PL.place) : bool =
        let
          fun scan i =
            if i >= n then false
            else if PL.equal (pl, Vector.sub (places, i)) then true
            else scan (i + 1)
        in
          scan 0
        end
      fun firstDeg1Outside xs =
        List.find (fn pl => PL.degree pl = 1 andalso not (inD pl)) xs
    in
      case List.find (fn pl => PL.degree pl = 1) (DV.support divisor) of
        SOME q => SOME (DV.scale (minDeg, DV.fromPlace q))
      | NONE =>
          (case firstDeg1Outside (PL.infinitePlaces fld) of
             SOME q => SOME (DV.scale (minDeg, DV.fromPlace q))
           | NONE =>
               (case firstDeg1Outside (PL.rationalPlaces fld) of
                  SOME q => SOME (DV.scale (minDeg, DV.fromPlace q))
                | NONE =>
                    let
                      val cand0 =
                        DV.support divisor
                        @ List.filter (fn pl => not (inD pl)) (PL.infinitePlaces fld)
                        @ PL.placesOfDegree (fld, 2)
                        @ PL.placesOfDegree (fld, 3)
                      fun trySingle [] = NONE
                        | trySingle (pl :: rest) =
                            let
                              val d = PL.degree pl
                              fun findMult t =
                                if t > maxDeg then NONE
                                else if t mod d = 0 then
                                  SOME (DV.scale (t div d, DV.fromPlace pl))
                                else findMult (t + 1)
                            in
                              case findMult minDeg of
                                SOME divF => SOME divF
                              | NONE => trySingle rest
                            end
                      fun tryPair [] = NONE
                        | tryPair (p1 :: rest) =
                            let
                              val d1 = PL.degree p1
                              fun scan2 [] = tryPair rest
                                | scan2 (p2 :: r2) =
                                    let
                                      val d2 = PL.degree p2
                                      val (g, u, v) = intGcdExt (d1, d2)
                                    in
                                      if minDeg mod g = 0 then
                                        let val mult = minDeg div g in
                                          SOME (DV.add (
                                            DV.scale (u * mult, DV.fromPlace p1),
                                            DV.scale (v * mult, DV.fromPlace p2)))
                                        end
                                      else scan2 r2
                                    end
                            in
                              scan2 rest
                            end
                    in
                      case trySingle cand0 of
                        SOME dF => SOME dF
                      | NONE => tryPair cand0
                    end))
    end

  fun decodeWithInfo (c as AG {ff, fld, places, divisor, g, linCode, ...}, received : codeword)
      : decode_result option =
    let
      val n = Vector.length places
      val () =
        if Vector.length received <> n then
          MathError.raiseError (MathError.DimensionMismatch, "AgCode.decodeWithInfo",
            "received vector length does not match AG code length")
        else ()
    in
      if LC.member (linCode, received) then
        SOME {
          codeword = received,
          error = Vector.tabulate (n, fn _ => FF.zero ff),
          errorPositions = [],
          locator = NONE,
          auxDivisor = NONE
        }
      else
        let
          val dStar = designedMinimumDistance c
          val t = decodingRadius c
        in
          if t <= 0 then NONE
          else
            let
              val minDeg = t + g
              val maxDeg = dStar - t - 1
            in
              case findAuxDivisor (fld, places, divisor, minDeg, maxDeg) of
                NONE => NONE
              | SOME auxDiv => decodeWithDivisor (c, auxDiv, received)
            end
        end
    end

  fun decode (c : t, received : codeword) : codeword option =
    Option.map #codeword (decodeWithInfo (c, received))
end
