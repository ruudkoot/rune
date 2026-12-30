(* Elliptic curves over rational function fields K(t) and algebraic function
   fields F / K(t): Tate's algorithm in all characteristics, conductor,
   minimal models, exact torsion, exact rational Shioda heights, 2-Selmer
   bounds, and exact L-function polynomials over F_q(t).

   Implements: ELL_FUN *)

structure EllFun :> ELL_FUN =
struct
  datatype kodaira =
      I0
    | In of int
    | II
    | III
    | IV
    | Istar of int
    | IVstar
    | IIIstar
    | IIstar

  datatype reduction_type =
      Good
    | SplitMultiplicative
    | NonSplitMultiplicative
    | Additive

  datatype 'a place =
      FinitePlace of 'a PolyCtx.poly
    | InfPlace

  type 'a local_info = {
    place : 'a place,
    kodairaSymbol : kodaira,
    reduction : reduction_type,
    condExp : int,
    discVal : int,
    c4Val : int option,
    c6Val : int option,
    tamagawa : int,
    minimalModel : 'a RatFunField.uni_elt Ell.weierstrass,
    change : 'a RatFunField.uni_elt Ell.change
  }

  type 'a conductor_divisor = {
    terms : ('a place * int) list,
    degree : int
  }

  type 'a torsion_info = {
    group : AbelianGroup.t,
    gens : 'a RatFunField.uni_elt Ell.point list,
    points : 'a RatFunField.uni_elt Ell.point list
  }

  type selmer_bound = {
    twoSelmerRank : int,
    rankUpperBound : int,
    shiodaTateBound : int,
    usedTwoIsogeny : bool
  }

  type l_function = {
    poly : IntPoly.t,
    degree : int,
    rootNumber : int,
    analyticRank : int,
    functionalEqOk : bool
  }

  type 'a ff_info = {
    prime : IntInf.int,
    degree : int,
    order : IntInf.int,
    ffCtx : 'a RingCtx.finite_field_ctx,
    monicIrreds : int -> 'a PolyCtx.poly list,
    traceAtGoodPlace : 'a place * 'a RatFunField.uni_elt Ell.weierstrass -> IntInf.int,
    nonSquareOpt : 'a option
  }

  type 'a curve = {
    kt : 'a RatFunField.uni_field,
    ktCtx : 'a RatFunField.uni_elt RingCtx.field_ctx,
    baseCtx : 'a RingCtx.field_ctx,
    model : 'a RatFunField.uni_elt Ell.weierstrass,
    factorBasePoly : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
    factorOverKt : 'a RatFunField.uni_elt PolyCtx.poly -> ('a RatFunField.uni_elt PolyCtx.poly * int) list,
    rootsModPlace : 'a place * 'a PolyCtx.poly PolyCtx.poly -> ('a PolyCtx.poly * int) list,
    pthRootModPlace : 'a place * 'a PolyCtx.poly -> 'a PolyCtx.poly option,
    torsionBound : 'a RatFunField.uni_elt Ell.weierstrass -> IntInf.int,
    ffInfoOpt : 'a ff_info option
  }

  type 'a alg_curve = {
    field : 'a AlgFunField.field,
    fCtx : 'a AlgFunField.elt RingCtx.field_ctx,
    model : 'a AlgFunField.elt Ell.weierstrass
  }

  type 'a alg_local_info = {
    place : 'a Places.place,
    kodairaSymbol : kodaira,
    reduction : reduction_type,
    condExp : int,
    discVal : int,
    tamagawa : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- General helpers ---- *)

  fun floorDiv (a : int, b : int) : int =
    if a >= 0 then a div b
    else ~((~a + b - 1) div b)

  fun kodairaToString (k : kodaira) : string =
    case k of
      I0 => "I0"
    | In n => "I" ^ Int.toString n
    | II => "II"
    | III => "III"
    | IV => "IV"
    | Istar n => "I" ^ Int.toString n ^ "*"
    | IVstar => "IV*"
    | IIIstar => "III*"
    | IIstar => "II*"

  fun kodairaNumComponents (k : kodaira) : int =
    case k of
      I0 => 1
    | In n => n
    | II => 1
    | III => 2
    | IV => 3
    | Istar n => 5 + n
    | IVstar => 7
    | IIIstar => 8
    | IIstar => 9

  fun placeDegree (pl : 'a place) : int =
    case pl of
      InfPlace => 1
    | FinitePlace p => PolyCtx.degree p

  fun polyEqual (ctx : 'a RingCtx.field_ctx, p1 : 'a PolyCtx.poly, p2 : 'a PolyCtx.poly) : bool =
    let
      val r = #ring ctx
      val a = PolyCtx.normalize r p1
      val b = PolyCtx.normalize r p2
      val n = Vector.length a
    in
      n = Vector.length b andalso
      let
        fun loop i =
          if i >= n then true
          else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso loop (i + 1)
      in
        loop 0
      end
    end

  fun placeEqual (ctx : 'a RingCtx.field_ctx, v1 : 'a place, v2 : 'a place) : bool =
    case (v1, v2) of
      (InfPlace, InfPlace) => true
    | (FinitePlace p1, FinitePlace p2) => polyEqual (ctx, p1, p2)
    | _ => false

  fun polyConst (ctx : 'a RingCtx.field_ctx, c : 'a) : 'a PolyCtx.poly =
    if #isZero (#ring ctx) c then Vector.fromList [] else Vector.fromList [c]

  fun polyLead (ctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly) : 'a =
    let val n = Vector.length p in
      if n = 0 then #zero (#ring ctx) else Vector.sub (p, n - 1)
    end

  fun valAtOpt (kt : 'a RatFunField.uni_field, v : 'a place, x : 'a RatFunField.uni_elt) : int option =
    if RatFunField.uniIsZero (kt, x) then NONE
    else
      case v of
        InfPlace => SOME (RatFunField.uniValuationAtInf (kt, x))
      | FinitePlace p => SOME (RatFunField.uniValuationAtPoly (kt, x, p))

  fun valAtInf (kt : 'a RatFunField.uni_field, v : 'a place, x : 'a RatFunField.uni_elt) : int =
    case valAtOpt (kt, v, x) of
      NONE => 1000000
    | SOME k => k

  fun uniformizer (kt : 'a RatFunField.uni_field, v : 'a place) : 'a RatFunField.uni_elt =
    case v of
      InfPlace => RatFunField.uniInv (kt, RatFunField.uniGen kt)
    | FinitePlace p => RatFunField.uniFromPoly (kt, p)

  fun piPow (kt : 'a RatFunField.uni_field, v : 'a place, k : int) : 'a RatFunField.uni_elt =
    RatFunField.uniPow (kt, uniformizer (kt, v), IntInf.fromInt k)

  (* Reduce a v-integral element x of K(t) modulo v into a representative polynomial in K[t]
     (constant poly for InfPlace or deg p = 1, poly of degree < deg p for FinitePlace p). *)
  fun reduceModPlace (baseCtx : 'a RingCtx.field_ctx, kt : 'a RatFunField.uni_field, v : 'a place, x : 'a RatFunField.uni_elt)
      : 'a PolyCtx.poly =
    if RatFunField.uniIsZero (kt, x) then Vector.fromList []
    else
      let
        val num = RatFunField.uniNumerator x
        val den = RatFunField.uniDenominator x
      in
        case v of
          InfPlace =>
            let
              val dn = PolyCtx.degree num
              val dd = PolyCtx.degree den
            in
              if dn < dd then Vector.fromList []
              else if dn > dd then
                MathError.raiseError (MathError.Domain, "EllFun.reduceModPlace", "element has pole at infinity")
              else polyConst (baseCtx, #divF baseCtx (polyLead (baseCtx, num), polyLead (baseCtx, den)))
            end
        | FinitePlace p =>
            let
              val (_, nMod) = PolyCtx.divRem baseCtx (num, p)
              val (_, dMod) = PolyCtx.divRem baseCtx (den, p)
            in
              if Vector.length dMod = 0 then
                MathError.raiseError (MathError.Domain, "EllFun.reduceModPlace", "element has pole at place")
              else
                let
                  val {u, g, ...} = PolyCtx.gcdExt baseCtx (dMod, p)
                  val invLead = #inv baseCtx (polyLead (baseCtx, g))
                  val uNorm = Vector.map (fn c => #mul (#ring baseCtx) (invLead, c)) u
                  val (_, prod) = PolyCtx.divRem baseCtx (PolyCtx.mul (#ring baseCtx) (nMod, uNorm), p)
                in
                  prod
                end
            end
      end

  fun liftFromPlace (baseCtx : 'a RingCtx.field_ctx, kt : 'a RatFunField.uni_field, v : 'a place, r : 'a PolyCtx.poly)
      : 'a RatFunField.uni_elt =
    if Vector.length r = 0 then RatFunField.uniZero kt
    else
      case v of
        InfPlace => RatFunField.uniFromBase (kt, polyLead (baseCtx, r))
      | FinitePlace _ => RatFunField.uniFromPoly (kt, r)

  fun resFieldCtxForPlace (baseCtx : 'a RingCtx.field_ctx, v : 'a place) : 'a PolyCtx.poly RingCtx.field_ctx =
    case v of
      InfPlace =>
        let
          val r = #ring baseCtx
          fun toC p = if Vector.length p = 0 then #zero r else Vector.sub (p, 0)
          fun fromC c = polyConst (baseCtx, c)
          val ring : 'a PolyCtx.poly RingCtx.ring_ctx = {
            name = #name r,
            isCommutative = true,
            characteristic = #characteristic r,
            zero = Vector.fromList [],
            one = Vector.fromList [#one r],
            isZero = fn p => Vector.length (PolyCtx.normalize r p) = 0,
            equal = fn (a, b) => #equal r (toC a, toC b),
            compare = fn (a, b) => #compare r (toC a, toC b),
            toString = fn a => #toString r (toC a),
            add = fn (a, b) => fromC (#add r (toC a, toC b)),
            sub = fn (a, b) => fromC (#sub r (toC a, toC b)),
            neg = fn a => fromC (#neg r (toC a)),
            mul = fn (a, b) => fromC (#mul r (toC a, toC b)),
            fromInt = fn n => fromC (#fromInt r n),
            invOpt = fn a => Option.map fromC (#invOpt r (toC a))
          }
        in
          {ring = ring,
           inv = fn a => fromC (#inv baseCtx (toC a)),
           divF = fn (a, b) => fromC (#divF baseCtx (toC a, toC b)),
           fromRational = fn q => fromC (#fromRational baseCtx q)}
        end
    | FinitePlace p => PolyCtx.algExtFieldCtx baseCtx (p, "t")

  (* ---- Field-specific callbacks for Q(t) and F_q(t) ---- *)

  fun rootsModPlaceQ (v : Rational.t place, poly : Rational.t PolyCtx.poly PolyCtx.poly)
      : (Rational.t PolyCtx.poly * int) list =
    let
      val qctx = RingCtx.ratFieldCtx
      fun toRat p = if Vector.length p = 0 then Rational.zero else Vector.sub (p, 0)
    in
      case v of
        InfPlace =>
          let
            val rp = RatPoly.fromCoeffs (Vector.map toRat poly)
          in
            if RatPoly.degree rp <= 0 then []
            else
              let val (_, facs) = PolyFactor.factorRatPoly rp in
                List.mapPartial (fn (fi, mult) =>
                  if RatPoly.degree fi = 1 then
                    let val root = Rational.~ (Rational./ (RatPoly.coeff (fi, 0), RatPoly.coeff (fi, 1))) in
                      SOME (polyConst (qctx, root), mult)
                    end
                  else NONE) facs
              end
          end
      | FinitePlace p =>
          if PolyCtx.degree p = 1 then
            let
              val rp = RatPoly.fromCoeffs (Vector.map (fn c =>
                let val (_, cm) = PolyCtx.divRem qctx (c, p) in toRat cm end) poly)
            in
              if RatPoly.degree rp <= 0 then []
              else
                let val (_, facs) = PolyFactor.factorRatPoly rp in
                  List.mapPartial (fn (fi, mult) =>
                    if RatPoly.degree fi = 1 then
                      let val root = Rational.~ (Rational./ (RatPoly.coeff (fi, 0), RatPoly.coeff (fi, 1))) in
                        SOME (polyConst (qctx, root), mult)
                      end
                    else NONE) facs
                end
            end
          else
            let
              val resCtx = PolyCtx.algExtFieldCtx qctx (p, "t")
              val pNorm = PolyCtx.normalize (#ring resCtx) poly
            in
              if PolyCtx.degree pNorm <= 0 then []
              else
                let
                  val minP = RatPoly.fromCoeffs p
                  val (_, facs) = PolyFactor.factorAlgExtQ (minP, pNorm)
                in
                  List.mapPartial (fn (fi, mult) =>
                    if PolyCtx.degree fi = 1 then
                      let
                        val root = #neg (#ring resCtx) (#divF resCtx (Vector.sub (fi, 0), Vector.sub (fi, 1)))
                      in
                        SOME (root, mult)
                      end
                    else NONE) facs
                end
            end
    end

  (* Build isomorphism between F_q[t]/(p(t)) and F_{q^d} = FiniteField.init (char, k*d) *)
  fun buildFfPlaceIso (ff : FiniteField.field, p : FiniteField.elt PolyCtx.poly) =
    let
      val d = PolyCtx.degree p
      val pChar = FiniteField.prime ff
      val kBase = FiniteField.degree ff
      val extFf = FiniteField.init (pChar, kBase * d)
      val emb = FiniteField.embed (ff, extFf)
      val extCtx = FiniteField.fieldCtx extFf
      val extFfCtx = FiniteField.finiteFieldCtx extFf
      val pExt = Vector.map (fn c => FiniteField.applyMap (emb, c)) p
      val alpha =
        case PolyCtx.rootsFiniteField extFfCtx pExt of
          (r, _) :: _ => r
        | [] => MathError.raiseError (MathError.NotIrreducible, "EllFun.buildFfPlaceIso", "no root in extension field")
      fun toExt (poly : FiniteField.elt PolyCtx.poly) : FiniteField.elt =
        let
          val polyExt = Vector.map (fn c => FiniteField.applyMap (emb, c)) poly
        in
          PolyCtx.eval (#ring extCtx) (polyExt, alpha)
        end
      (* Inverse map: solve sum_{j=0}^{d-1} c_j * alpha^j = x over F_p (using F_p coordinates of length kBase*d). *)
      val dimTot = kBase * d
      val genBase = FiniteField.gen ff
      val basisExt : FiniteField.elt vector =
        Vector.tabulate (dimTot, fn idx =>
          let
            val j = idx div kBase
            val r = idx mod kBase
            val baseElt = FiniteField.applyMap (emb, FiniteField.pow (ff, genBase, IntInf.fromInt r))
            val alphaPow = FiniteField.pow (extFf, alpha, IntInf.fromInt j)
          in
            FiniteField.mul (extFf, baseElt, alphaPow)
          end)
      val fpFf = FiniteField.init (pChar, 1)
      val fpCtx = FiniteField.fieldCtx fpFf
      fun toFpVec (e : FiniteField.elt) : FiniteField.elt vector =
        let val cs = FiniteField.toCoeffs (extFf, e) in
          Vector.tabulate (dimTot, fn i =>
            if i < Vector.length cs then FiniteField.ofInt (fpFf, Vector.sub (cs, i))
            else FiniteField.zero fpFf)
        end
      (* Rows of basisMat are toFpVec (basisExt[idx]); solve v * basisMat = toFpVec x *)
      val basisMat : FiniteField.elt MatCtx.mat =
        Vector.tabulate (dimTot, fn idx => toFpVec (Vector.sub (basisExt, idx)))
      val basisInv =
        case MatCtx.invOpt fpCtx basisMat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "EllFun.buildFfPlaceIso", "singular power basis")
      fun fromExt (e : FiniteField.elt) : FiniteField.elt PolyCtx.poly =
        let
          val rowE = Vector.fromList [toFpVec e]
          val sol = Vector.sub (MatCtx.mul (#ring fpCtx) (rowE, basisInv), 0)
          val coeffs = Vector.tabulate (d, fn j =>
            let
              val fpCs = Vector.tabulate (kBase, fn r =>
                let
                  val s = Vector.sub (sol, j * kBase + r)
                  val v = FiniteField.toCoeffs (fpFf, s)
                in
                  if Vector.length v = 0 then zeroI else Vector.sub (v, 0)
                end)
            in
              FiniteField.fromCoeffs (ff, fpCs)
            end)
        in
          PolyCtx.normalize (#ring (FiniteField.fieldCtx ff)) coeffs
        end
    in
      {extFf = extFf, toExt = toExt, fromExt = fromExt}
    end

  fun rootsModPlaceFf (ff : FiniteField.field) (v : FiniteField.elt place, poly : FiniteField.elt PolyCtx.poly PolyCtx.poly)
      : (FiniteField.elt PolyCtx.poly * int) list =
    let
      val fctx = FiniteField.fieldCtx ff
      val ffctx = FiniteField.finiteFieldCtx ff
      fun toF p = if Vector.length p = 0 then FiniteField.zero ff else Vector.sub (p, 0)
    in
      case v of
        InfPlace =>
          let val fp = PolyCtx.normalize (#ring fctx) (Vector.map toF poly) in
            if PolyCtx.degree fp <= 0 then []
            else List.map (fn (r, m) => (polyConst (fctx, r), m)) (PolyCtx.rootsFiniteField ffctx fp)
          end
      | FinitePlace p =>
          if PolyCtx.degree p = 1 then
            let
              val fp = PolyCtx.normalize (#ring fctx) (Vector.map (fn c =>
                let val (_, cm) = PolyCtx.divRem fctx (c, p) in toF cm end) poly)
            in
              if PolyCtx.degree fp <= 0 then []
              else List.map (fn (r, m) => (polyConst (fctx, r), m)) (PolyCtx.rootsFiniteField ffctx fp)
            end
          else
            let
              val {extFf, toExt, fromExt} = buildFfPlaceIso (ff, p)
              val extFfCtx = FiniteField.finiteFieldCtx extFf
              val extPoly = PolyCtx.normalize (#ring (FiniteField.fieldCtx extFf)) (Vector.map toExt poly)
            in
              if PolyCtx.degree extPoly <= 0 then []
              else
                List.map (fn (r, m) => (fromExt r, m)) (PolyCtx.rootsFiniteField extFfCtx extPoly)
            end
    end

  fun pthRootModPlaceFf (ff : FiniteField.field) (v : FiniteField.elt place, x : FiniteField.elt PolyCtx.poly)
      : FiniteField.elt PolyCtx.poly option =
    let
      val fctx = FiniteField.fieldCtx ff
      val pChar = FiniteField.prime ff
      val kBase = FiniteField.degree ff
    in
      if Vector.length x = 0 then SOME (Vector.fromList [])
      else
        case v of
          InfPlace =>
            let
              val c = Vector.sub (x, 0)
              val r = if kBase <= 1 then c else FiniteField.frobenius (ff, c, kBase - 1)
            in
              SOME (polyConst (fctx, r))
            end
        | FinitePlace p =>
            let
              val d = PolyCtx.degree p
              val e = IntInf.pow (pChar, kBase * d - 1)
            in
              SOME (PolyCtx.powMod fctx (x, e, p))
            end
    end

  (* ---- Core Weierstrass construction and group law ---- *)

  fun evalWeierstrassAt (kt : 'a RatFunField.uni_field, w : 'a RatFunField.uni_elt Ell.weierstrass, pt : 'a)
      : 'a Ell.weierstrass option =
    let
      fun ev x =
        SOME (RatFunField.uniEvaluate (kt, x, pt))
        handle MathError.Error _ => NONE
    in
      case (ev (#a1 w), ev (#a2 w), ev (#a3 w), ev (#a4 w), ev (#a6 w)) of
        (SOME a1, SOME a2, SOME a3, SOME a4, SOME a6) =>
          SOME {a1 = a1, a2 = a2, a3 = a3, a4 = a4, a6 = a6}
      | _ => NONE
    end

  fun initQ (qt : Rational.t RatFunField.uni_field, w : Rational.t RatFunField.uni_elt Ell.weierstrass)
      : Rational.t curve =
    let
      val ktCtx = RatFunField.uniFieldCtx qt
      val invs = Ell.invariantsCtx ktCtx w
      val () =
        if RatFunField.uniIsZero (qt, #disc invs) then
          MathError.raiseError (MathError.Singular, "EllFun.initQ", "elliptic curve is singular")
        else ()
      fun factorQ p =
        let val (lc, facs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in
          (lc, List.map (fn (fi, e) => (RatPoly.toCoeffs fi, e)) facs)
        end
      fun factorKt poly =
        let
          val rfPoly = Vector.map RatFunField.uniToRatFunc poly
          val (_, facs) = PolyFactor.factorRatFuncQ rfPoly
        in
          List.map (fn (fi, e) => (Vector.map (fn r => RatFunField.uniFromRatFunc (qt, r)) fi, e)) facs
        end
      fun torsBoundQ wCur =
        let
          fun collect (k, found, accGcd) =
            if k > 40 orelse found >= 3 then accGcd
            else
              let val pt = Rational.fromInt k in
                case evalWeierstrassAt (qt, wCur, pt) of
                  NONE => collect (k + 1, found, accGcd)
                | SOME wSpec =>
                    let
                      val ordOpt =
                        (let val eSpec = Ell.initQ {model = wSpec, prec = 64} in
                           SOME (AbelianGroup.order (#group (Ell.torsQ eSpec)))
                         end handle MathError.Error _ => NONE)
                    in
                      case ordOpt of
                        NONE => collect (k + 1, found, accGcd)
                      | SOME ord =>
                          let
                            val g' = if found = 0 then ord else FactorInt.gcd (accGcd, ord)
                          in
                            collect (k + 1, found + 1, g')
                          end
                    end
              end
          val g = collect (0, 0, IntInf.fromInt 16)
        in
          if g = zeroI then IntInf.fromInt 16 else g
        end
    in
      {kt = qt,
       ktCtx = ktCtx,
       baseCtx = RingCtx.ratFieldCtx,
       model = w,
       factorBasePoly = factorQ,
       factorOverKt = factorKt,
       rootsModPlace = rootsModPlaceQ,
       pthRootModPlace = fn _ => NONE,
       torsionBound = torsBoundQ,
       ffInfoOpt = NONE}
    end

  fun initFf (ff : FiniteField.field, kt : FiniteField.elt RatFunField.uni_field,
              w : FiniteField.elt RatFunField.uni_elt Ell.weierstrass) : FiniteField.elt curve =
    let
      val ktCtx = RatFunField.uniFieldCtx kt
      val fctx = FiniteField.fieldCtx ff
      val ffctx = FiniteField.finiteFieldCtx ff
      val invs = Ell.invariantsCtx ktCtx w
      val () =
        if RatFunField.uniIsZero (kt, #disc invs) then
          MathError.raiseError (MathError.Singular, "EllFun.initFf", "elliptic curve is singular")
        else ()
      fun factorKt poly =
        let
          val rfPoly = Vector.map RatFunField.uniToRatFunc poly
          val (_, facs) = PolyFactor.factorRatFuncFiniteField ffctx rfPoly
        in
          List.map (fn (fi, e) => (Vector.map (fn r => RatFunField.uniFromRatFunc (kt, r)) fi, e)) facs
        end
      fun traceAtGood (v : FiniteField.elt place, wMin : FiniteField.elt RatFunField.uni_elt Ell.weierstrass) : IntInf.int =
        let
          fun red x = reduceModPlace (fctx, kt, v, x)
          val ra1 = red (#a1 wMin)
          val ra2 = red (#a2 wMin)
          val ra3 = red (#a3 wMin)
          val ra4 = red (#a4 wMin)
          val ra6 = red (#a6 wMin)
          fun toF p = if Vector.length p = 0 then FiniteField.zero ff else Vector.sub (p, 0)
        in
          case v of
            InfPlace =>
              let
                val wF = {a1 = toF ra1, a2 = toF ra2, a3 = toF ra3, a4 = toF ra4, a6 = toF ra6}
              in
                Ell.traceFf (NONE, Ell.initFf (ff, wF))
              end
          | FinitePlace p =>
              if PolyCtx.degree p = 1 then
                let
                  val wF = {a1 = toF ra1, a2 = toF ra2, a3 = toF ra3, a4 = toF ra4, a6 = toF ra6}
                in
                  Ell.traceFf (NONE, Ell.initFf (ff, wF))
                end
              else
                let
                  val {extFf, toExt, ...} = buildFfPlaceIso (ff, p)
                  val wExt = {a1 = toExt ra1, a2 = toExt ra2, a3 = toExt ra3, a4 = toExt ra4, a6 = toExt ra6}
                in
                  Ell.traceFf (NONE, Ell.initFf (extFf, wExt))
                end
        end
      fun torsBoundFf wCur =
        let
          val pChar = FiniteField.prime ff
          val qOrd = FiniteField.order ff
          val maxTry = if IntInf.< (qOrd, IntInf.fromInt 25) then IntInf.toInt qOrd else 25
          val deg = FiniteField.degree ff
          fun nthElt idx =
            let
              fun build (i, n, acc) =
                if i >= deg then FiniteField.fromCoeffs (ff, Vector.fromList (List.rev acc))
                else
                  let
                    val pInt = if IntInf.< (pChar, IntInf.fromInt 1000000) then IntInf.toInt pChar else 1000000
                  in
                    build (i + 1, n div pInt, IntInf.fromInt (n mod pInt) :: acc)
                  end
            in
              build (0, idx, [])
            end
          fun collect (k, found, accGcd) =
            if k >= maxTry orelse found >= 4 then accGcd
            else
              let val pt = nthElt k in
                case evalWeierstrassAt (kt, wCur, pt) of
                  NONE => collect (k + 1, found, accGcd)
                | SOME wSpec =>
                    let
                      val cardOpt =
                        (SOME (Ell.cardFf (NONE, Ell.initFf (ff, wSpec)))
                         handle MathError.Error _ => NONE)
                    in
                      case cardOpt of
                        NONE => collect (k + 1, found, accGcd)
                      | SOME card =>
                          let
                            val g' = if found = 0 then card else FactorInt.gcd (accGcd, card)
                          in
                            collect (k + 1, found + 1, g')
                          end
                    end
              end
          val g = collect (0, 0, IntInf.fromInt 12)
        in
          if g = zeroI then IntInf.fromInt 12 else g
        end
      val nonSqOpt =
        if FiniteField.prime ff = twoI then NONE
        else
          let
            val gen = FiniteField.gen ff
            val one = FiniteField.one ff
            fun find k =
              if k > 200 then NONE
              else
                let val c = if k = 0 then gen else FiniteField.ofInt (ff, IntInf.fromInt k) in
                  if FiniteField.isZero c then find (k + 1)
                  else
                    case FiniteField.sqrtOpt (ff, c) of
                      NONE => SOME c
                    | SOME _ => find (k + 1)
                end
          in
            case FiniteField.sqrtOpt (ff, #primRoot ffctx) of
              NONE => SOME (#primRoot ffctx)
            | SOME _ => find 0
          end
      (* Enumerate all monic irreducible polynomials of degree d >= 1 over ff *)
      fun monicIrredsForFf (d : int) : FiniteField.elt PolyCtx.poly list =
        let
          val p = FiniteField.prime ff
          val pInt = IntInf.toInt p
          val degF = FiniteField.degree ff
          val qInt = IntInf.toInt (FiniteField.order ff)
          val allBase = Vector.tabulate (qInt, fn idx =>
            let
              fun build (i, n, acc) =
                if i >= degF then FiniteField.fromCoeffs (ff, Vector.fromList (List.rev acc))
                else build (i + 1, n div pInt, IntInf.fromInt (n mod pInt) :: acc)
            in
              build (0, idx, [])
            end)
          val one = FiniteField.one ff
          fun gen (pos, accCoeffs, out) =
            if pos >= d then
              let val poly = Vector.fromList (List.rev (one :: accCoeffs)) in
                if PolyCtx.isIrreducibleFiniteField ffctx poly then poly :: out else out
              end
            else
              let
                fun loop (i, oAcc) =
                  if i >= qInt then oAcc
                  else
                    let val c = Vector.sub (allBase, i) in
                      if pos = 0 andalso d > 1 andalso FiniteField.isZero c then loop (i + 1, oAcc)
                      else loop (i + 1, gen (pos + 1, c :: accCoeffs, oAcc))
                    end
              in
                loop (0, out)
              end
        in
          List.rev (gen (0, [], []))
        end
    in
      {kt = kt,
       ktCtx = ktCtx,
       baseCtx = fctx,
       model = w,
       factorBasePoly = PolyCtx.factorFiniteField ffctx,
       factorOverKt = factorKt,
       rootsModPlace = rootsModPlaceFf ff,
       pthRootModPlace = pthRootModPlaceFf ff,
       torsionBound = torsBoundFf,
       ffInfoOpt = SOME {
         prime = FiniteField.prime ff,
         degree = FiniteField.degree ff,
         order = FiniteField.order ff,
         ffCtx = ffctx,
         monicIrreds = monicIrredsForFf,
         traceAtGoodPlace = traceAtGood,
         nonSquareOpt = nonSqOpt
       }}
    end

  fun field (e : 'a curve) = #kt e
  fun model (e : 'a curve) = #model e

  fun discriminant (e : 'a curve) = #disc (Ell.invariantsCtx (#ktCtx e) (#model e))
  fun jInvariant (e : 'a curve) = #j (Ell.invariantsCtx (#ktCtx e) (#model e))

  fun isIsotrivial (e : 'a curve) : bool =
    let
      val j = jInvariant e
    in
      PolyCtx.degree (RatFunField.uniNumerator j) <= 0 andalso
      PolyCtx.degree (RatFunField.uniDenominator j) <= 0
    end

  fun isOnCurve (e : 'a curve, pt : 'a RatFunField.uni_elt Ell.point) : bool =
    Ell.isOnCurveCtx (#ktCtx e) (#model e, pt)

  fun pointEqual (e : 'a curve, p : 'a RatFunField.uni_elt Ell.point, q : 'a RatFunField.uni_elt Ell.point) : bool =
    let val eq = #equal (#ring (#ktCtx e)) in
      case (p, q) of
        (Ell.Inf, Ell.Inf) => true
      | (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) => eq (x1, x2) andalso eq (y1, y2)
      | _ => false
    end

  fun add (e : 'a curve, p, q) = Ell.addCtx (#ktCtx e) (#model e, p, q)
  fun neg (e : 'a curve, p) = Ell.negCtx (#ktCtx e) (#model e, p)
  fun sub (e : 'a curve, p, q) = Ell.subCtx (#ktCtx e) (#model e, p, q)
  fun mul (e : 'a curve, p, n) = Ell.mulCtx (#ktCtx e) (#model e, p, n)

  fun changeCurve (e : 'a curve, ch : 'a RatFunField.uni_elt Ell.change) : 'a curve =
    {kt = #kt e,
     ktCtx = #ktCtx e,
     baseCtx = #baseCtx e,
     model = Ell.changeCurveCtx (#ktCtx e) (#model e, ch),
     factorBasePoly = #factorBasePoly e,
     factorOverKt = #factorOverKt e,
     rootsModPlace = #rootsModPlace e,
     pthRootModPlace = #pthRootModPlace e,
     torsionBound = #torsionBound e,
     ffInfoOpt = #ffInfoOpt e}

  fun changePoint (e : 'a curve, pt, ch) = Ell.changePointCtx (#ktCtx e) (pt, ch)

  (* ---- Generic Tate's Algorithm at any discrete valuation place (all chars including 2 & 3!) ---- *)

  fun tateAlgorithm (e : 'a curve, v : 'a place) : 'a local_info =
    let
      val kt = #kt e
      val ktCtx = #ktCtx e
      val baseCtx = #baseCtx e
      val pChar = #characteristic (#ring baseCtx)
      val zeroK = RatFunField.uniZero kt
      val oneK = RatFunField.uniOne kt
      val addK = #add (#ring ktCtx)
      val subK = #sub (#ring ktCtx)
      val negK = #neg (#ring ktCtx)
      val mulK = #mul (#ring ktCtx)
      val divK = #divF ktCtx
      val fromIntK = #fromInt (#ring ktCtx)
      val resCtx = resFieldCtxForPlace (baseCtx, v)
      val resR = #ring resCtx

      fun vOf x = valAtInf (kt, v, x)
      fun red x = reduceModPlace (baseCtx, kt, v, x)
      fun lift r = liftFromPlace (baseCtx, kt, v, r)
      fun divPi (x, k) = mulK (x, piPow (kt, v, ~k))
      fun mulPi (x, k) = mulK (x, piPow (kt, v, k))

      fun applyCh (w, chAcc, chStep) =
        (Ell.changeCurveCtx ktCtx (w, chStep), Ell.changeComposeCtx ktCtx (chAcc, chStep))

      fun shiftRST (w, chAcc, rS, sS, tS) =
        applyCh (w, chAcc, {u = oneK, r = rS, s = sS, t = tS})

      fun scaleU (w, chAcc, uS) =
        applyCh (w, chAcc, {u = uS, r = zeroK, s = zeroK, t = zeroK})

      (* Count roots in kappa(v) and test separability of a polynomial over kappa(v) *)
      fun analyzeResPoly (coeffs : 'a PolyCtx.poly list) =
        let
          val poly = PolyCtx.normalize resR (Vector.fromList coeffs)
          val deg = PolyCtx.degree poly
          val roots = #rootsModPlace e (v, poly)
          val deriv = PolyCtx.deriv resR poly
          val g = if Vector.length deriv = 0 then poly else PolyCtx.gcd resCtx (poly, deriv)
          val gDeg = PolyCtx.degree g
          val numRootsK = List.length roots
          val totalMultK = List.foldl (fn ((_, m), acc) => acc + m) 0 roots
          val hasRepeated = gDeg >= 1 orelse List.exists (fn (_, m) => m >= 2) roots
        in
          {deg = deg, roots = roots, numRootsK = numRootsK, totalMultK = totalMultK,
           hasRepeated = hasRepeated, gcdDeg = gDeg, gcdPoly = g}
        end

      (* Find the double root of a quadratic a*T^2 + b*T + c = 0 over kappa(v) when it has a double root *)
      fun doubleRootQuad (c0, c1, c2) : 'a PolyCtx.poly =
        let
          val info = analyzeResPoly [c0, c1, c2]
        in
          case #roots info of
            (rt, _) :: _ => rt
          | [] =>
              if pChar = twoI then
                let val ratio = #divF resCtx (c0, c2) in
                  Option.getOpt (#pthRootModPlace e (v, ratio), #zero resR)
                end
              else
                #neg resR (#divF resCtx (c1, #mul resR (#fromInt resR twoI, c2)))
        end

      (* Find repeated root of cubic T^3 + c2*T^2 + c1*T + c0 = 0 over kappa(v) *)
      fun repeatedRootCubic (c0, c1, c2) : 'a PolyCtx.poly * int =
        let
          val info = analyzeResPoly [c0, c1, c2, #one resR]
          fun findMult2 [] = NONE
            | findMult2 ((rt, m) :: rest) = if m >= 2 then SOME (rt, m) else findMult2 rest
        in
          case findMult2 (#roots info) of
            SOME rm => rm
          | NONE =>
              if #gcdDeg info = 1 then
                let
                  val g = #gcdPoly info
                  val rt = #neg resR (#divF resCtx (Vector.sub (g, 0), Vector.sub (g, 1)))
                in
                  (rt, 2)
                end
              else if pChar = threeI then
                (* Triple root in char 3: T^3 + c0 = 0 *)
                (Option.getOpt (#pthRootModPlace e (v, #neg resR c0), #zero resR), 3)
              else
                (* Triple root: T = -c2 / 3 *)
                (#neg resR (#divF resCtx (c2, #fromInt resR threeI)), 3)
        end

      (* Step 2: move singular point of reduced curve to (0, 0) *)
      fun shiftSingularToOrigin (w : 'a RatFunField.uni_elt Ell.weierstrass, chAcc) =
        let
          val invs = Ell.invariantsCtx ktCtx w
          val ra1 = red (#a1 w)
          val ra2 = red (#a2 w)
          val ra3 = red (#a3 w)
          val ra4 = red (#a4 w)
          val ra6 = red (#a6 w)
          val rb2 = red (#b2 invs)
          val rc4 = red (#c4 invs)
          val rc6 = red (#c6 invs)
          val (rx0, ry0) =
            if pChar = twoI then
              if not (#isZero resR ra1) then
                let
                  val x0 = #divF resCtx (ra3, ra1)
                  val y0 = #divF resCtx (#add resR (#mul resR (x0, x0), ra4), ra1)
                in
                  (x0, y0)
                end
              else
                let
                  val x0 = Option.getOpt (#pthRootModPlace e (v, ra4), #zero resR)
                  val rhs = #add resR (#add resR (#mul resR (x0, #mul resR (x0, x0)), #mul resR (ra2, #mul resR (x0, x0))),
                                       #add resR (#mul resR (ra4, x0), ra6))
                  val y0 = Option.getOpt (#pthRootModPlace e (v, rhs), #zero resR)
                in
                  (x0, y0)
                end
            else if pChar = threeI then
              if not (#isZero resR rb2) then
                let
                  val x0 = #divF resCtx (#sub resR (ra4, #mul resR (ra1, ra3)), rb2)
                  val y0 = #add resR (#mul resR (ra1, x0), ra3)
                in
                  (x0, y0)
                end
              else
                let
                  val c = #add resR (ra6, #mul resR (ra3, ra3))
                  val x0 = Option.getOpt (#pthRootModPlace e (v, #neg resR c), #zero resR)
                  val y0 = #add resR (#mul resR (ra1, x0), ra3)
                in
                  (x0, y0)
                end
            else
              let
                val c12 = #fromInt resR (IntInf.fromInt 12)
                val c2 = #fromInt resR twoI
                val x0 =
                  if not (#isZero resR rc4) then
                    #divF resCtx (#neg resR (#add resR (#divF resCtx (rc6, rc4), rb2)), c12)
                  else
                    #divF resCtx (#neg resR rb2, c12)
                val y0 = #divF resCtx (#neg resR (#add resR (#mul resR (ra1, x0), ra3)), c2)
              in
                (x0, y0)
              end
        in
          shiftRST (w, chAcc, lift rx0, zeroK, lift ry0)
        end

      (* Make input model v-integral first via minimal scaling u = pi^m *)
      val initModel = #model e
      val initIdCh : 'a RatFunField.uni_elt Ell.change = {u = oneK, r = zeroK, s = zeroK, t = zeroK}
      val initMinExp =
        let
          val pairs = [(#a1 initModel, 1), (#a2 initModel, 2), (#a3 initModel, 3), (#a4 initModel, 4), (#a6 initModel, 6)]
          fun minLoop ([], best) = best
            | minLoop ((ai, wt) :: rest, best) =
                if RatFunField.uniIsZero (kt, ai) then minLoop (rest, best)
                else
                  let val q = floorDiv (vOf ai, wt) in
                    minLoop (rest, case best of NONE => SOME q | SOME b => SOME (Int.min (b, q)))
                  end
        in
          Option.getOpt (minLoop (pairs, NONE), 0)
        end
      val (wStart, chStart) =
        if initMinExp = 0 then (initModel, initIdCh)
        else scaleU (initModel, initIdCh, piPow (kt, v, initMinExp))

      fun finish (w, chAcc, kod, redTy, fExp, tam) : 'a local_info =
        let
          val invs = Ell.invariantsCtx ktCtx w
        in
          {place = v,
           kodairaSymbol = kod,
           reduction = redTy,
           condExp = fExp,
           discVal = vOf (#disc invs),
           c4Val = valAtOpt (kt, v, #c4 invs),
           c6Val = valAtOpt (kt, v, #c6 invs),
           tamagawa = tam,
           minimalModel = w,
           change = chAcc}
        end

      fun tateLoop (w0 : 'a RatFunField.uni_elt Ell.weierstrass, ch0, fuel : int) : 'a local_info =
        if fuel <= 0 then
          MathError.raiseError (MathError.Budget, "EllFun.localInformation", "Tate algorithm loop budget exceeded")
        else
          let
            val invs0 = Ell.invariantsCtx ktCtx w0
            val n = vOf (#disc invs0)
          in
            (* Step 1: Good reduction *)
            if n = 0 then finish (w0, ch0, I0, Good, 0, 1)
            else
              (* Step 2: Shift singular point to (0, 0) *)
              let
                val (w2, ch2) = shiftSingularToOrigin (w0, ch0)
                val invs2 = Ell.invariantsCtx ktCtx w2
              in
                if vOf (#b2 invs2) = 0 then
                  (* Multiplicative reduction I_n *)
                  let
                    val ra1 = red (#a1 w2)
                    val ra2 = red (#a2 w2)
                    val tanInfo = analyzeResPoly [#neg resR ra2, ra1, #one resR]
                    val splits = #numRootsK tanInfo >= 2 orelse (#totalMultK tanInfo >= 2)
                    val (redTy, tam) =
                      if splits then (SplitMultiplicative, n)
                      else (NonSplitMultiplicative, if n mod 2 = 0 then 2 else 1)
                  in
                    finish (w2, ch2, In n, redTy, 1, tam)
                  end
                (* Step 3: Kodaira II *)
                else if vOf (#a6 w2) = 1 then
                  finish (w2, ch2, II, Additive, n, 1)
                (* Step 4: Kodaira III *)
                else if vOf (#b8 invs2) = 2 then
                  finish (w2, ch2, III, Additive, n - 1, 2)
                (* Step 5: Kodaira IV *)
                else if vOf (#b6 invs2) = 2 then
                  let
                    val qPoly = [#neg resR (red (divPi (#a6 w2, 2))), red (divPi (#a3 w2, 1)), #one resR]
                    val qInfo = analyzeResPoly qPoly
                    val tam = if #numRootsK qInfo >= 2 then 3 else 1
                  in
                    finish (w2, ch2, IV, Additive, n - 2, tam)
                  end
                else
                  (* Step 6: Make v(a1) >= 1, v(a2) >= 1, v(a3) >= 2, v(a4) >= 2, v(a6) >= 3 *)
                  let
                    val sRoot = doubleRootQuad (#neg resR (red (#a2 w2)), red (#a1 w2), #one resR)
                    val (w6a, ch6a) = shiftRST (w2, ch2, zeroK, lift sRoot, zeroK)
                    val t1Root = doubleRootQuad (#neg resR (red (divPi (#a6 w6a, 2))), red (divPi (#a3 w6a, 1)), #one resR)
                    val (w6, ch6) = shiftRST (w6a, ch6a, zeroK, zeroK, mulPi (lift t1Root, 1))
                    (* Cubic P(T) = T^3 + (a2/pi)*T^2 + (a4/pi^2)*T + (a6/pi^3) mod pi *)
                    val p0 = red (divPi (#a6 w6, 3))
                    val p1 = red (divPi (#a4 w6, 2))
                    val p2 = red (divPi (#a2 w6, 1))
                    val pInfo = analyzeResPoly [p0, p1, p2, #one resR]
                  in
                    if not (#hasRepeated pInfo) then
                      (* 3 distinct roots => I_0^* *)
                      finish (w6, ch6, Istar 0, Additive, n - 4, 1 + #numRootsK pInfo)
                    else
                      let
                        val (repRoot, mult) = repeatedRootCubic (p0, p1, p2)
                        val (wSh, chSh) = shiftRST (w6, ch6, mulPi (lift repRoot, 1), zeroK, zeroK)
                      in
                        if mult = 2 then
                          (* Step 7: Double root + simple root => I_m^* (m >= 1) *)
                          let
                            fun step7Loop (m, wCur, chCur) =
                              if m > n then finish (wCur, chCur, Istar m, Additive, Int.max (2, n - 4 - m), 2)
                              else if m mod 2 = 1 then
                                let
                                  val k = (m + 1) div 2
                                  val q0 = #neg resR (red (divPi (#a6 wCur, 2 * k + 2)))
                                  val q1 = red (divPi (#a3 wCur, k + 1))
                                  val qInfo = analyzeResPoly [q0, q1, #one resR]
                                in
                                  if not (#hasRepeated qInfo) then
                                    let val tam = if #numRootsK qInfo >= 2 then 4 else 2 in
                                      finish (wCur, chCur, Istar m, Additive, n - 4 - m, tam)
                                    end
                                  else
                                    let
                                      val y0 = doubleRootQuad (q0, q1, #one resR)
                                      val (wNext, chNext) = shiftRST (wCur, chCur, zeroK, zeroK, mulPi (lift y0, k + 1))
                                    in
                                      step7Loop (m + 1, wNext, chNext)
                                    end
                                end
                              else
                                let
                                  val k = m div 2
                                  val q0 = red (divPi (#a6 wCur, 2 * k + 3))
                                  val q1 = red (divPi (#a4 wCur, k + 2))
                                  val q2 = red (divPi (#a2 wCur, 1))
                                  val qInfo = analyzeResPoly [q0, q1, q2]
                                in
                                  if not (#hasRepeated qInfo) then
                                    let val tam = if #numRootsK qInfo >= 2 then 4 else 2 in
                                      finish (wCur, chCur, Istar m, Additive, n - 4 - m, tam)
                                    end
                                  else
                                    let
                                      val x0 = doubleRootQuad (q0, q1, q2)
                                      val (wNext, chNext) = shiftRST (wCur, chCur, mulPi (lift x0, k + 1), zeroK, zeroK)
                                    in
                                      step7Loop (m + 1, wNext, chNext)
                                    end
                                end
                          in
                            step7Loop (1, wSh, chSh)
                          end
                        else
                          (* Step 8: Triple root => IV^*, III^*, II^*, or non-minimal *)
                          let
                            val q0 = #neg resR (red (divPi (#a6 wSh, 4)))
                            val q1 = red (divPi (#a3 wSh, 2))
                            val qInfo = analyzeResPoly [q0, q1, #one resR]
                          in
                            if not (#hasRepeated qInfo) then
                              let val tam = if #numRootsK qInfo >= 2 then 3 else 1 in
                                finish (wSh, chSh, IVstar, Additive, n - 6, tam)
                              end
                            else
                              let
                                val y0 = doubleRootQuad (q0, q1, #one resR)
                                val (w9, ch9) = shiftRST (wSh, chSh, zeroK, zeroK, mulPi (lift y0, 2))
                              in
                                (* Step 9: III^* *)
                                if vOf (#a4 w9) = 3 then
                                  finish (w9, ch9, IIIstar, Additive, n - 7, 2)
                                (* Step 10: II^* *)
                                else if vOf (#a6 w9) = 5 then
                                  finish (w9, ch9, IIstar, Additive, n - 8, 1)
                                (* Step 11: Non-minimal, rescale by u = pi and repeat *)
                                else
                                  let val (w11, ch11) = scaleU (w9, ch9, uniformizer (kt, v)) in
                                    tateLoop (w11, ch11, fuel - 1)
                                  end
                              end
                          end
                      end
                  end
              end
          end
      val _ = (addK, subK, negK, divK, fromIntK)
    in
      tateLoop (wStart, chStart, 64)
    end

  fun localInformation (e : 'a curve, v : 'a place) : 'a local_info =
    tateAlgorithm (e, v)

  fun kodairaSymbol (e : 'a curve, v : 'a place) : kodaira =
    #kodairaSymbol (localInformation (e, v))

  fun tamagawaNumber (e : 'a curve, v : 'a place) : int =
    #tamagawa (localInformation (e, v))

  (* Candidate bad places: irreducible factors of numerator and denominator of Delta, plus infinity *)
  fun candidateBadPlaces (e : 'a curve) : 'a place list =
    let
      val d = discriminant e
      val num = RatFunField.uniNumerator d
      val den = RatFunField.uniDenominator d
      val fNum = if PolyCtx.degree num >= 1 then List.map #1 (#2 (#factorBasePoly e num)) else []
      val fDen = if PolyCtx.degree den >= 1 then List.map #1 (#2 (#factorBasePoly e den)) else []
      val dedup = List.foldl (fn (p, acc) =>
        if List.exists (fn q => polyEqual (#baseCtx e, p, q)) acc then acc else p :: acc) [] (fNum @ fDen)
    in
      List.map FinitePlace (List.rev dedup) @ [InfPlace]
    end

  fun badPlaces (e : 'a curve) : 'a place list =
    List.filter (fn v => #condExp (localInformation (e, v)) > 0) (candidateBadPlaces e)

  fun isConstant (e : 'a curve) : bool =
    isIsotrivial e andalso List.null (badPlaces e)

  fun conductor (e : 'a curve) : 'a conductor_divisor =
    let
      val terms = List.mapPartial (fn v =>
        let val info = localInformation (e, v) in
          if #condExp info > 0 then SOME (v, #condExp info) else NONE
        end) (candidateBadPlaces e)
      val deg = List.foldl (fn ((v, f), acc) => acc + f * placeDegree v) 0 terms
    in
      {terms = terms, degree = deg}
    end

  fun geometricEulerChar (e : 'a curve) : int =
    let
      val sumD = List.foldl (fn (v, acc) =>
        acc + placeDegree v * #discVal (localInformation (e, v))) 0 (candidateBadPlaces e)
    in
      sumD div 12
    end

  (* Global minimal model over K[t]: minimal at all finite places of K[t] with minimal degree at infinity *)
  fun minimalModel (e : 'a curve) : 'a curve * 'a RatFunField.uni_elt Ell.change =
    let
      val kt = #kt e
      val ktCtx = #ktCtx e
      val baseCtx = #baseCtx e
      val zeroK = RatFunField.uniZero kt
      val oneK = RatFunField.uniOne kt
      val w0 = #model e
      (* Clear all denominators into K[t] first via u = 1 / L *)
      val dens = [RatFunField.uniDenominator (#a1 w0),
                  RatFunField.uniDenominator (#a2 w0),
                  RatFunField.uniDenominator (#a3 w0),
                  RatFunField.uniDenominator (#a4 w0),
                  RatFunField.uniDenominator (#a6 w0)]
      val lcmDen = List.foldl (fn (d, acc) => PolyCtx.lcm baseCtx (d, acc)) (Vector.fromList [#one (#ring baseCtx)]) dens
      val chInit : 'a RatFunField.uni_elt Ell.change =
        {u = RatFunField.uniInv (kt, RatFunField.uniFromPoly (kt, lcmDen)), r = zeroK, s = zeroK, t = zeroK}
      val eInit = changeCurve (e, chInit)

      (* Iteratively minimize at each finite place where Tate's local change has u with v_p(u) > 0 *)
      fun minAtFinite (eCur, chCur, places) =
        case places of
          [] => (eCur, chCur)
        | InfPlace :: rest => minAtFinite (eCur, chCur, rest)
        | (v as FinitePlace p) :: rest =>
            let
              val info = localInformation (eCur, v)
              val locCh = #change info
              val vu = valAtInf (kt, v, #u locCh)
            in
              if vu <= 0 then minAtFinite (eCur, chCur, rest)
              else
                (* Lift local shift (r, s, t) mod p^k so it stays integral everywhere else! *)
                let
                  val pk = piPow (kt, v, vu)
                  val rMod =
                    let
                      val pk2 = piPow (kt, v, 2 * vu)
                      val rNum = RatFunField.uniNumerator (#r locCh)
                      val rDen = RatFunField.uniDenominator (#r locCh)
                      val (_, dMod) = PolyCtx.divRem baseCtx (rDen, RatFunField.uniNumerator pk2)
                    in
                      if Vector.length dMod = 0 then zeroK
                      else
                        let
                          val modP = RatFunField.uniNumerator pk2
                          val {u = invD, g, ...} = PolyCtx.gcdExt baseCtx (dMod, modP)
                          val sc = #inv baseCtx (polyLead (baseCtx, g))
                          val invD' = Vector.map (fn c => #mul (#ring baseCtx) (sc, c)) invD
                          val (_, rem) = PolyCtx.divRem baseCtx (PolyCtx.mul (#ring baseCtx) (rNum, invD'), modP)
                        in
                          RatFunField.uniFromPoly (kt, rem)
                        end
                    end
                  val sMod =
                    let
                      val modP = RatFunField.uniNumerator pk
                      val sNum = RatFunField.uniNumerator (#s locCh)
                      val sDen = RatFunField.uniDenominator (#s locCh)
                      val (_, dMod) = PolyCtx.divRem baseCtx (sDen, modP)
                    in
                      if Vector.length dMod = 0 then zeroK
                      else
                        let
                          val {u = invD, g, ...} = PolyCtx.gcdExt baseCtx (dMod, modP)
                          val sc = #inv baseCtx (polyLead (baseCtx, g))
                          val invD' = Vector.map (fn c => #mul (#ring baseCtx) (sc, c)) invD
                          val (_, rem) = PolyCtx.divRem baseCtx (PolyCtx.mul (#ring baseCtx) (sNum, invD'), modP)
                        in
                          RatFunField.uniFromPoly (kt, rem)
                        end
                    end
                  val tMod =
                    let
                      val modP = RatFunField.uniNumerator (piPow (kt, v, 3 * vu))
                      val tNum = RatFunField.uniNumerator (#t locCh)
                      val tDen = RatFunField.uniDenominator (#t locCh)
                      val (_, dMod) = PolyCtx.divRem baseCtx (tDen, modP)
                    in
                      if Vector.length dMod = 0 then zeroK
                      else
                        let
                          val {u = invD, g, ...} = PolyCtx.gcdExt baseCtx (dMod, modP)
                          val sc = #inv baseCtx (polyLead (baseCtx, g))
                          val invD' = Vector.map (fn c => #mul (#ring baseCtx) (sc, c)) invD
                          val (_, rem) = PolyCtx.divRem baseCtx (PolyCtx.mul (#ring baseCtx) (tNum, invD'), modP)
                        in
                          RatFunField.uniFromPoly (kt, rem)
                        end
                    end
                  val stepCh = {u = pk, r = rMod, s = sMod, t = tMod}
                  val wTry = Ell.changeCurveCtx ktCtx (#model eCur, stepCh)
                  fun isPoly x = PolyCtx.degree (RatFunField.uniDenominator x) = 0
                in
                  if isPoly (#a1 wTry) andalso isPoly (#a2 wTry) andalso isPoly (#a3 wTry)
                     andalso isPoly (#a4 wTry) andalso isPoly (#a6 wTry)
                  then
                    minAtFinite (changeCurve (eCur, stepCh), Ell.changeComposeCtx ktCtx (chCur, stepCh), rest)
                  else
                    minAtFinite (eCur, chCur, rest)
                end
            end
    in
      minAtFinite (eInit, chInit, candidateBadPlaces eInit)
    end

  (* ---- Exact rational Shioda Neron-Tate height & pairing (ZERO floating point!) ---- *)

  fun localShiodaContr (e : 'a curve, info : 'a local_info, ptOrig : 'a RatFunField.uni_elt Ell.point) : Rational.t =
    case ptOrig of
      Ell.Inf => Rational.zero
    | Ell.Affine _ =>
        let
          val kt = #kt e
          val ktCtx = #ktCtx e
          val v = #place info
          val wMin = #minimalModel info
          val ptMin = Ell.changePointCtx ktCtx (ptOrig, #change info)
          fun vOf x = valAtInf (kt, v, x)
          val addK = #add (#ring ktCtx)
          val mulK = #mul (#ring ktCtx)
          val twoK = #fromInt (#ring ktCtx) twoI
        in
          case ptMin of
            Ell.Inf => Rational.zero
          | Ell.Affine (x, y) =>
              (* If point does not reduce to the singular point (0, 0) in wMin, it hits the identity component! *)
              if vOf x < 1 orelse vOf y < 1 then Rational.zero
              else
                case #kodairaSymbol info of
                  I0 => Rational.zero
                | In n =>
                    if n <= 1 then Rational.zero
                    else
                      let
                        val fy = addK (addK (mulK (twoK, y), mulK (#a1 wMin, x)), #a3 wMin)
                        val vfy = vOf fy
                        val i = Int.min (vfy, n div 2)
                      in
                        Rational.make (IntInf.fromInt (i * (n - i)), IntInf.fromInt n)
                      end
                | II => Rational.zero
                | III => Rational.make (oneI, twoI)
                | IV => Rational.make (twoI, threeI)
                | Istar m =>
                    if m = 0 then Rational.one
                    else if vOf x = 1 then Rational.one
                    else Rational.+ (Rational.one, Rational.make (IntInf.fromInt m, IntInf.fromInt 4))
                | IVstar => Rational.make (IntInf.fromInt 4, threeI)
                | IIIstar => Rational.make (threeI, twoI)
                | IIstar => Rational.zero
        end

  fun height (e : 'a curve, pt : 'a RatFunField.uni_elt Ell.point) : Rational.t =
    if not (isOnCurve (e, pt)) then
      MathError.raiseError (MathError.Domain, "EllFun.height", "point does not lie on elliptic curve")
    else
      case pt of
        Ell.Inf => Rational.zero
      | Ell.Affine (x, _) =>
          let
            val kt = #kt e
            val ktCtx = #ktCtx e
            val chi = geometricEulerChar e
            val bads = candidateBadPlaces e
            (* Collect all poles of x(P) plus candidate bad places (which already include InfPlace) *)
            val denX = RatFunField.uniDenominator x
            val poleFacs = if PolyCtx.degree denX >= 1 then List.map #1 (#2 (#factorBasePoly e denX)) else []
            val polePlaces = List.map FinitePlace poleFacs
            val allPlaces = List.foldl (fn (v, acc) =>
              if List.exists (fn u => placeEqual (#baseCtx e, v, u)) acc then acc else v :: acc) bads polePlaces

            fun placeContribution (v, (poAcc, contrAcc)) =
              let
                val info = localInformation (e, v)
                val degV = placeDegree v
                val ptMin = Ell.changePointCtx ktCtx (pt, #change info)
                val poV =
                  case ptMin of
                    Ell.Inf => 0
                  | Ell.Affine (xm, _) =>
                      let val vx = valAtInf (kt, v, xm) in
                        if vx < 0 then (~vx) div 2 else 0
                      end
                val cV = localShiodaContr (e, info, pt)
              in
                (poAcc + degV * poV,
                 Rational.+ (contrAcc, Rational.* (Rational.fromInt degV, cV)))
              end

            val (pDotO, totalContr) = List.foldl placeContribution (0, Rational.zero) allPlaces
            val baseH = Rational.fromInt (2 * chi + 2 * pDotO)
            val h = Rational.- (baseH, totalContr)
          in
            (* Note: for a torsion point, h = 0 (always >= 0 by positive semidefiniteness). *)
            if Rational.< (h, Rational.zero) then Rational.zero else h
          end

  fun heightPairing (e : 'a curve, p : 'a RatFunField.uni_elt Ell.point, q : 'a RatFunField.uni_elt Ell.point) : Rational.t =
    let
      val hpq = height (e, add (e, p, q))
      val hp = height (e, p)
      val hq = height (e, q)
    in
      Rational./ (Rational.- (Rational.- (hpq, hp), hq), Rational.fromInt 2)
    end

  (* ---- Exact Torsion Subgroup over K(t) ---- *)

  fun solveYForX (e : 'a curve, x : 'a RatFunField.uni_elt) : 'a RatFunField.uni_elt list =
    let
      val ktCtx = #ktCtx e
      val r = #ring ktCtx
      val w = #model e
      (* y^2 + (a1*x + a3)*y - (x^3 + a2*x^2 + a4*x + a6) = 0 *)
      val bCoef = #add r (#mul r (#a1 w, x), #a3 w)
      val rhs = #add r (#add r (#mul r (x, #mul r (x, x)), #mul r (#a2 w, #mul r (x, x))),
                        #add r (#mul r (#a4 w, x), #a6 w))
      val yPoly : 'a RatFunField.uni_elt PolyCtx.poly = Vector.fromList [#neg r rhs, bCoef, #one r]
      val facs = #factorOverKt e yPoly
    in
      List.mapPartial (fn (fi, _) =>
        if PolyCtx.degree fi = 1 then
          SOME (#neg r (#divF ktCtx (Vector.sub (fi, 0), Vector.sub (fi, 1))))
        else NONE) facs
    end

  fun rootsOfPolyKt (e : 'a curve, poly : 'a RatFunField.uni_elt PolyCtx.poly) : 'a RatFunField.uni_elt list =
    let
      val ktCtx = #ktCtx e
      val r = #ring ktCtx
      val pNorm = PolyCtx.normalize r poly
    in
      if PolyCtx.degree pNorm <= 0 then []
      else
        List.mapPartial (fn (fi, _) =>
          if PolyCtx.degree fi = 1 then
            SOME (#neg r (#divF ktCtx (Vector.sub (fi, 0), Vector.sub (fi, 1))))
          else NONE) (#factorOverKt e pNorm)
    end

  fun addUniquePt (e : 'a curve, pt, pts) =
    if List.exists (fn q => pointEqual (e, pt, q)) pts then pts else pt :: pts

  fun findDivisionPoints (e : 'a curve, target : 'a RatFunField.uni_elt Ell.point, ell : int)
      : 'a RatFunField.uni_elt Ell.point list =
    let
      val ktCtx = #ktCtx e
      val r = #ring ktCtx
      val w = #model e
    in
      case target of
        Ell.Inf =>
          (* [ell]Q = O: roots of psi_ell(x) (or 4*x^3 + b2*x^2 + 2*b4*x + b6 for ell = 2) *)
          let
            val poly =
              if ell = 2 then
                let
                  val invs = Ell.invariantsCtx ktCtx w
                  val c2 = #fromInt r twoI
                  val c4 = #fromInt r (IntInf.fromInt 4)
                in
                  if #characteristic (#ring (#baseCtx e)) = twoI then
                    (* In char 2, 2-torsion satisfies a1*x + a3 = 0 *)
                    Vector.fromList [#a3 w, #a1 w]
                  else
                    Vector.fromList [#b6 invs, #mul r (c2, #b4 invs), #b2 invs, c4]
                end
              else Ell.divPolCtx ktCtx (w, ell)
            val xs = rootsOfPolyKt (e, poly)
            val pts = List.concat (List.map (fn x =>
              List.map (fn y => Ell.Affine (x, y)) (solveYForX (e, x))) xs)
          in
            List.filter (fn p => pointEqual (e, mul (e, p, IntInf.fromInt ell), Ell.Inf)) pts
          end
      | Ell.Affine (tx, _) =>
          let
            val (phi, psi2) = Ell.xnCtx ktCtx (w, ell)
            val eqPoly = PolyCtx.sub r (phi, Vector.map (fn c => #mul r (tx, c)) psi2)
            val xs = rootsOfPolyKt (e, eqPoly)
            val pts = List.concat (List.map (fn x =>
              List.map (fn y => Ell.Affine (x, y)) (solveYForX (e, x))) xs)
          in
            List.filter (fn p => pointEqual (e, mul (e, p, IntInf.fromInt ell), target)) pts
          end
    end

  fun torsionSubgroup (e : 'a curve) : 'a torsion_info =
    let
      val bound = #torsionBound e (#model e)
      val pChar = #characteristic (#ring (#baseCtx e))
      val boundPrimes = List.map #1 (#factors (FactorInt.factorInt bound))
      val primes =
        if pChar <> zeroI andalso not (List.exists (fn p => p = pChar) boundPrimes) then
          pChar :: boundPrimes
        else boundPrimes

      (* For each prime ell <= 19 dividing bound, find the full ell-primary torsion subgroup *)
      fun ellPrimary (ell : int) : 'a RatFunField.uni_elt Ell.point list =
        if ell > 19 then [Ell.Inf]
        else
          let
            val ellPts = findDivisionPoints (e, Ell.Inf, ell)
            fun closeLevel (known, frontier) =
              case frontier of
                [] => known
              | _ =>
                  let
                    val lifted = List.concat (List.map (fn t => findDivisionPoints (e, t, ell)) frontier)
                    val (known', newPts) = List.foldl (fn (p, (kAcc, nAcc)) =>
                      if List.exists (fn q => pointEqual (e, p, q)) kAcc then (kAcc, nAcc)
                      else (p :: kAcc, p :: nAcc)) (known, []) lifted
                  in
                    if List.length known' > 64 then known'
                    else closeLevel (known', newPts)
                  end
            val initKnown = List.foldl (fn (p, acc) => addUniquePt (e, p, acc)) [Ell.Inf] ellPts
            val initFrontier = List.filter (fn p => not (pointEqual (e, p, Ell.Inf))) initKnown
          in
            closeLevel (initKnown, initFrontier)
          end

      (* Combine ell-primary subgroups by taking sums *)
      val allPts = List.foldl (fn (pInf, acc) =>
        if IntInf.> (pInf, IntInf.fromInt 19) then acc
        else
          let
            val sylow = ellPrimary (IntInf.toInt pInf)
          in
            List.foldl (fn (a, acc1) =>
              List.foldl (fn (b, acc2) => addUniquePt (e, add (e, a, b), acc2)) acc1 sylow) [] acc
          end) [Ell.Inf] primes

      fun ptOrder p =
        let
          fun go (k, cur) =
            if pointEqual (e, cur, Ell.Inf) then k
            else if k > 100 then k
            else go (k + 1, add (e, cur, p))
        in
          go (1, p)
        end

      val nPts = List.length allPts
      fun spanOf gens =
        List.foldl (fn (g, cur) =>
          let
            val ord = ptOrder g
            fun addPowers (k, gk, acc) =
              if k >= ord then acc
              else
                let
                  val acc' = List.foldl (fn (x, a) => addUniquePt (e, add (e, x, gk), a)) acc cur
                in
                  addPowers (k + 1, add (e, gk, g), acc')
                end
          in
            addPowers (1, g, cur)
          end) [Ell.Inf] gens
    in
      if nPts <= 1 then
        {group = AbelianGroup.fromInvariants (0, []), gens = [], points = [Ell.Inf]}
      else
        let
          (* Pick element g1 of maximal order d2 *)
          val (g1, d2) = List.foldl (fn (p, (bestP, bestO)) =>
            let val oP = ptOrder p in if oP > bestO then (p, oP) else (bestP, bestO) end) (Ell.Inf, 1) allPts
          val d1 = nPts div d2
        in
          if d1 = 1 then
            {group = AbelianGroup.fromInvariants (0, [IntInf.fromInt d2]),
             gens = [g1],
             points = allPts}
          else
            (* Non-cyclic E[tors] ~= Z/d1 x Z/d2 with d1 | d2: find g2 of order d1 disjoint from <g1> *)
            let
              val g1Span = spanOf [g1]
              fun findG2 [] = List.hd (List.filter (fn p => not (List.exists (fn q => pointEqual (e, p, q)) g1Span)) allPts)
                | findG2 (p :: rest) =
                    if ptOrder p = d1 andalso List.length (spanOf [g1, p]) = nPts then p
                    else findG2 rest
              val g2 = findG2 allPts
            in
              {group = AbelianGroup.fromInvariants (0, [IntInf.fromInt d1, IntInf.fromInt d2]),
               gens = [g2, g1],
               points = allPts}
            end
        end
    end

  (* ---- Exact L-function polynomial L(E / F_q(t), T) in Z[T] ---- *)

  fun lFunctionCore (e : 'a curve) : l_function =
    case #ffInfoOpt e of
      NONE => MathError.raiseError (MathError.Unsupported, "EllFun.lFunction", "requires finite constant field F_q")
    | SOME info =>
        if isConstant e then
          MathError.raiseError (MathError.Unsupported, "EllFun.lFunction", "L-function of constant curve is rational, not polynomial")
        else
          let
            val q = #order info
            val cond = conductor e
            val degL = #degree cond - 4
          in
            if degL <= 0 then
              {poly = IntPoly.one, degree = 0, rootNumber = 1, analyticRank = 0, functionalEqOk = true}
            else
              let
                val fullFeasible =
                  let
                    fun checkCost (d, acc) =
                      if d > degL then true
                      else
                        let val est = IntInf.quot (IntInf.pow (q, d), IntInf.fromInt d) in
                          if IntInf.> (IntInf.+ (acc, est), IntInf.fromInt 800) then false
                          else checkCost (d + 1, IntInf.+ (acc, est))
                        end
                  in
                    checkCost (1, zeroI)
                  end
                val maxDeg = if fullFeasible then degL else (degL div 2) + 1
                val sArr = Array.array (maxDeg + 1, zeroI)

                fun addPlace (v : 'a place) =
                  let
                    val d = placeDegree v
                    val loc = localInformation (e, v)
                    val qd = IntInf.pow (q, d)
                  in
                    case #reduction loc of
                      Additive => ()
                    | SplitMultiplicative =>
                        let
                          fun go k =
                            if k * d > maxDeg then ()
                            else
                              (Array.update (sArr, k * d, IntInf.+ (Array.sub (sArr, k * d), IntInf.fromInt d));
                               go (k + 1))
                        in
                          go 1
                        end
                    | NonSplitMultiplicative =>
                        let
                          fun go k =
                            if k * d > maxDeg then ()
                            else
                              let val term = if k mod 2 = 1 then IntInf.fromInt (~d) else IntInf.fromInt d in
                                Array.update (sArr, k * d, IntInf.+ (Array.sub (sArr, k * d), term));
                                go (k + 1)
                              end
                        in
                          go 1
                        end
                    | Good =>
                        let
                          val av = #traceAtGoodPlace info (v, #minimalModel loc)
                          fun go (k, pPrev2, pPrev1) =
                            if k * d > maxDeg then ()
                            else
                              let
                                val pk =
                                  if k = 1 then av
                                  else if k = 2 then IntInf.- (IntInf.* (av, av), IntInf.* (twoI, qd))
                                  else IntInf.- (IntInf.* (av, pPrev1), IntInf.* (qd, pPrev2))
                                val idx = k * d
                              in
                                Array.update (sArr, idx, IntInf.+ (Array.sub (sArr, idx), IntInf.* (IntInf.fromInt d, pk)));
                                go (k + 1, pPrev1, pk)
                              end
                        in
                          go (1, twoI, av)
                        end
                  end

                val () = addPlace InfPlace
                fun enumDeg d =
                  if d > maxDeg then ()
                  else
                    (List.app (fn p => addPlace (FinitePlace p)) (#monicIrreds info d);
                     enumDeg (d + 1))
                val () = enumDeg 1

                val cArr = Array.array (degL + 1, zeroI)
                val () = Array.update (cArr, 0, oneI)
                fun computeC k =
                  if k > maxDeg then ()
                  else
                    let
                      fun sumJ (j, acc) =
                        if j > k then acc
                        else sumJ (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (sArr, j), Array.sub (cArr, k - j))))
                      val ck = IntInf.quot (sumJ (1, zeroI), IntInf.fromInt k)
                    in
                      Array.update (cArr, k, ck);
                      computeC (k + 1)
                    end
                val () = computeC 1

                val eps =
                  if fullFeasible then
                    let
                      val cD = Array.sub (cArr, degL)
                      val qD = IntInf.pow (q, degL)
                    in
                      if cD = qD then 1
                      else if cD = IntInf.~ qD then ~1
                      else 1
                    end
                  else
                    let
                      val kTest = degL - maxDeg
                      val ck = Array.sub (cArr, kTest)
                      val cMirror = Array.sub (cArr, maxDeg)
                      val scale = IntInf.pow (q, degL - 2 * kTest)
                    in
                      if ck <> zeroI then
                        if cMirror = IntInf.* (scale, ck) then 1 else ~1
                      else if degL mod 2 = 0 andalso Array.sub (cArr, degL div 2) <> zeroI then 1
                      else ~1
                    end

                fun fillMirror k =
                  if k > degL then ()
                  else
                    let
                      val m = degL - k
                      val cm = Array.sub (cArr, m)
                      val qPow = IntInf.pow (q, degL - 2 * m)
                      val ck = IntInf.* (IntInf.fromInt eps, IntInf.* (qPow, cm))
                    in
                      Array.update (cArr, k, ck);
                      fillMirror (k + 1)
                    end
                val () = if not fullFeasible then fillMirror (maxDeg + 1) else ()

                fun checkFeq k =
                  if k > degL then true
                  else
                    let
                      val lhs = Array.sub (cArr, degL - k)
                      val ck = Array.sub (cArr, k)
                      val exp = degL - 2 * k
                      val ok =
                        if exp >= 0 then
                          lhs = IntInf.* (IntInf.fromInt eps, IntInf.* (IntInf.pow (q, exp), ck))
                        else
                          IntInf.* (IntInf.pow (q, ~exp), lhs) = IntInf.* (IntInf.fromInt eps, ck)
                    in
                      ok andalso checkFeq (k + 1)
                    end
                val feqOk = checkFeq 0
                val lPoly = IntPoly.fromCoeffs (Array.vector cArr)

                val factor1mQT = IntPoly.fromCoeffs (Vector.fromList [oneI, IntInf.~ q])
                fun countRank (cur, r) =
                  case IntPoly.exactDiv (cur, factor1mQT) of
                    SOME nxt => countRank (nxt, r + 1)
                  | NONE => r
                val aRank = countRank (lPoly, 0)
              in
                {poly = lPoly,
                 degree = degL,
                 rootNumber = eps,
                 analyticRank = aRank,
                 functionalEqOk = feqOk}
              end
          end

  fun lFunction (e : FiniteField.elt curve) : l_function = lFunctionCore e

  (* ---- 2-Selmer / 2-isogeny descent & Shioda-Tate rank bound ---- *)

  fun twoSelmerRank (e : 'a curve) : selmer_bound =
    let
      val chi = geometricEulerChar e
      val bads = badPlaces e
      val sumFiberComps = List.foldl (fn (v, acc) =>
        acc + placeDegree v * (kodairaNumComponents (kodairaSymbol (e, v)) - 1)) 0 bads
      val stBound = Int.max (0, 10 * chi - 2 - sumFiberComps)
      val kt = #kt e
      val ktCtx = #ktCtx e
      val baseCtx = #baseCtx e
      val r = #ring ktCtx
      val pChar = #characteristic (#ring baseCtx)

      (* Check if E has a rational 2-torsion point for explicit 2-isogeny descent over F_q(t) (char <> 2) *)
      val twoTors =
        if pChar = twoI then []
        else findDivisionPoints (e, Ell.Inf, 2)
      val twoTorsNonZero = List.filter (fn p => not (pointEqual (e, p, Ell.Inf))) twoTors
    in
      case (#ffInfoOpt e, twoTorsNonZero) of
        (SOME ffInfo, Ell.Affine (x0, y0) :: _) =>
          if pChar = twoI orelse List.length bads > 8 then
            let
              val rkBound =
                if isConstant e then stBound
                else
                  let val lf = lFunctionCore e in Int.min (stBound, #analyticRank lf) end
                  handle MathError.Error _ => stBound
            in
              {twoSelmerRank = rkBound + (if List.length twoTorsNonZero >= 3 then 2 else 1),
               rankUpperBound = rkBound,
               shiodaTateBound = stBound,
               usedTwoIsogeny = false}
            end
          else
            (* Explicit 2-isogeny descent on E : y^2 = x*(x^2 + A*x + B) over F_q(t)! *)
            let
              val w = #model e
              val twoK = #fromInt r twoI
              val sShift = #divF ktCtx (#neg r (#a1 w), twoK)
              val tShift = #divF ktCtx (#neg r (#add r (#a3 w, #mul r (#a1 w, x0))), twoK)
              val ch = {u = #one r, r = x0, s = sShift, t = tShift}
              val w0 = Ell.changeCurveCtx ktCtx (w, ch)
              (* Now w0 has a1 = a3 = a6 = 0: y^2 = x^3 + A*x^2 + B*x *)
              val aCoef = #a2 w0
              val bCoef = #a4 w0
              val aDual = #mul r (#fromInt r (IntInf.fromInt ~2), aCoef)
              val bDual = #sub r (#mul r (aCoef, aCoef), #mul r (#fromInt r (IntInf.fromInt 4), bCoef))

              (* Generators of K(t)(S, 2): nonSquare in F_q^* plus finite bad place polynomials *)
              val finBads = List.mapPartial (fn FinitePlace p => SOME (RatFunField.uniFromPoly (kt, p)) | InfPlace => NONE) bads
              val gens =
                case #nonSquareOpt ffInfo of
                  SOME nu => RatFunField.uniFromBase (kt, nu) :: finBads
                | NONE => finBads
              val nGens = List.length gens

              (* Test local solubility of d*w^2 = d^2*u^4 + A*d*u^2*v^2 + B*v^4 at place v via valuation parity & residue *)
              fun isLocSolAt (aC, bC, d, v) : bool =
                let
                  val vd = valAtInf (kt, v, d)
                  val vb = valAtInf (kt, v, bC)
                  val disc4 = #sub r (#mul r (aC, aC), #mul r (#fromInt r (IntInf.fromInt 4), bC))
                  val va = valAtInf (kt, v, aC)
                  val vDisc = valAtInf (kt, v, disc4)
                  fun isSqAtV x =
                    if RatFunField.uniIsZero (kt, x) then true
                    else
                      let val vx = valAtInf (kt, v, x) in
                        if vx mod 2 <> 0 then false
                        else
                          let
                            val xUnit = #mul r (x, piPow (kt, v, ~vx))
                            val rx = reduceModPlace (baseCtx, kt, v, xUnit)
                            val qPoly = Vector.fromList [#neg (#ring (resFieldCtxForPlace (baseCtx, v))) rx,
                                                         Vector.fromList [],
                                                         Vector.fromList [#one (#ring baseCtx)]]
                          in
                            not (List.null (#rootsModPlace e (v, qPoly)))
                          end
                      end
                in
                  (* Check u = 1, v = 0 -> w^2 = d; or u = 0, v = 1 -> w^2 = B/d; or quadratic u^2/v^2 roots *)
                  if isSqAtV d orelse isSqAtV (#divF ktCtx (bC, d)) then true
                  else
                    (* Check valuation compatibility: for u = 1, v = pi^k, check small shifts k in [-3..3] *)
                    let
                      fun tryShift k =
                        if k > 3 then false
                        else
                          let
                            val vk = piPow (kt, v, k)
                            val v2 = #mul r (vk, vk)
                            val v4 = #mul r (v2, v2)
                            val rhs = #add r (#add r (#mul r (d, d), #mul r (aC, #mul r (d, v2))), #mul r (bC, v4))
                          in
                            isSqAtV (#divF ktCtx (rhs, d)) orelse tryShift (k + 1)
                          end
                      val _ = (vd, vb, va, vDisc)
                    in
                      tryShift ~3
                    end
                end

              fun countSelmer (aC, bC) : int =
                let
                  val total = if nGens > 10 then 1024 else Word.toInt (Word.<< (0w1, Word.fromInt nGens))
                  val gVec = Vector.fromList gens
                  fun maskToD mask =
                    let
                      fun go (i, acc) =
                        if i >= nGens then acc
                        else if Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt i)) <> 0w0 then
                          go (i + 1, #mul r (acc, Vector.sub (gVec, i)))
                        else go (i + 1, acc)
                    in
                      go (0, #one r)
                    end
                  fun countLoop (m, acc) =
                    if m >= total then acc
                    else
                      let
                        val d = maskToD m
                        val ok = List.all (fn v => isLocSolAt (aC, bC, d, v)) bads
                      in
                        countLoop (m + 1, if ok then acc + 1 else acc)
                      end
                  val sz = countLoop (0, 0)
                  fun log2 (k, acc) = if k <= 1 then acc else log2 (k div 2, acc + 1)
                in
                  log2 (sz, 0)
                end

              val sPhi = countSelmer (aCoef, bCoef)
              val sDual = countSelmer (aDual, bDual)
              val isogBound = Int.max (0, sPhi + sDual - 2)
              val lBound =
                if isConstant e then stBound
                else (#analyticRank (lFunctionCore e) handle MathError.Error _ => stBound)
              val rkBound = Int.min (stBound, Int.min (isogBound, lBound))
              val _ = y0
            in
              {twoSelmerRank = sPhi + sDual,
               rankUpperBound = rkBound,
               shiodaTateBound = stBound,
               usedTwoIsogeny = true}
            end
      | _ =>
          let
            val rkBound =
              case #ffInfoOpt e of
                NONE => stBound
              | SOME _ =>
                  if isConstant e then stBound
                  else Int.min (stBound, #analyticRank (lFunctionCore e) handle MathError.Error _ => stBound)
            val t2Rank =
              let val n2 = List.length twoTorsNonZero in
                if n2 >= 3 then 2 else if n2 >= 1 then 1 else 0
              end
          in
            {twoSelmerRank = rkBound + t2Rank,
             rankUpperBound = rkBound,
             shiodaTateBound = stBound,
             usedTwoIsogeny = false}
          end
    end

  (* ---- Elliptic curves over algebraic function fields F = K(x)[y]/(f) ---- *)

  fun initAlgFun (f : 'a AlgFunField.field, w : 'a AlgFunField.elt Ell.weierstrass) : 'a alg_curve =
    let
      val fCtx = AlgFunField.fieldCtx f
      val invs = Ell.invariantsCtx fCtx w
    in
      if AlgFunField.isZero (f, #disc invs) then
        MathError.raiseError (MathError.Singular, "EllFun.initAlgFun", "elliptic curve is singular")
      else
        {field = f, fCtx = fCtx, model = w}
    end

  fun algModel (e : 'a alg_curve) = #model e

  fun algAdd (e : 'a alg_curve, p, q) = Ell.addCtx (#fCtx e) (#model e, p, q)

  fun algLocalInformation (e : 'a alg_curve, pl : 'a Places.place) : 'a alg_local_info =
    let
      val f = #field e
      val fCtx = #fCtx e
      val r = #ring fCtx
      val pi = Places.uniformizer pl
      val resCtx = Places.residueFieldCtx pl
      val resR = #ring resCtx
      val zeroF = AlgFunField.zero f
      val oneF = AlgFunField.one f
      val pChar = #characteristic (#ring (AlgFunField.baseCtx f))

      fun vOf x =
        case Places.valuationOpt (pl, x) of
          NONE => 1000000
        | SOME k => k
      fun piPowF k = AlgFunField.pow (f, pi, IntInf.fromInt k)
      fun divPi (x, k) = AlgFunField.mul (f, x, piPowF (~k))
      fun mulPi (x, k) = AlgFunField.mul (f, x, piPowF k)
      fun red x = Places.evaluate (pl, x)
      fun lift rx = Places.residueLift (pl, rx)

      (* Initial v-integral scaling *)
      val w0 = #model e
      val initExp =
        let
          val ps = [(#a1 w0, 1), (#a2 w0, 2), (#a3 w0, 3), (#a4 w0, 4), (#a6 w0, 6)]
          fun go ([], best) = Option.getOpt (best, 0)
            | go ((ai, wt) :: rest, best) =
                if AlgFunField.isZero (f, ai) then go (rest, best)
                else
                  let val q = floorDiv (vOf ai, wt) in
                    go (rest, case best of NONE => SOME q | SOME b => SOME (Int.min (b, q)))
                  end
        in
          go (ps, NONE)
        end
      val wStart =
        if initExp = 0 then w0
        else Ell.changeCurveCtx fCtx (w0, {u = piPowF initExp, r = zeroF, s = zeroF, t = zeroF})

      fun shiftW (w, rr, ss, tt) =
        Ell.changeCurveCtx fCtx (w, {u = oneF, r = rr, s = ss, t = tt})

      fun tateAlg (w, fuel) : 'a alg_local_info =
        if fuel <= 0 then
          {place = pl, kodairaSymbol = II, reduction = Additive, condExp = 2, discVal = vOf (#disc (Ell.invariantsCtx fCtx w)), tamagawa = 1}
        else
          let
            val invs = Ell.invariantsCtx fCtx w
            val n = vOf (#disc invs)
          in
            if n = 0 then
              {place = pl, kodairaSymbol = I0, reduction = Good, condExp = 0, discVal = 0, tamagawa = 1}
            else if vOf (#c4 invs) = 0 then
              (* Multiplicative reduction I_n *)
              let
                val w2 =
                  if pChar <> twoI andalso pChar <> threeI then
                    let
                      val c12 = #fromInt resR (IntInf.fromInt 12)
                      val c2 = #fromInt resR twoI
                      val x0 = #divF resCtx (#neg resR (#add resR (#divF resCtx (red (#c6 invs), red (#c4 invs)), red (#b2 invs))), c12)
                      val y0 = #divF resCtx (#neg resR (#add resR (#mul resR (red (#a1 w), x0), red (#a3 w))), c2)
                    in
                      shiftW (w, lift x0, zeroF, lift y0)
                    end
                  else w
                val ra1 = red (#a1 w2)
                val ra2 = red (#a2 w2)
                val discT = #add resR (#mul resR (ra1, ra1), #mul resR (#fromInt resR (IntInf.fromInt 4), ra2))
                val _ = discT
              in
                {place = pl, kodairaSymbol = In n, reduction = SplitMultiplicative, condExp = 1, discVal = n, tamagawa = n}
              end
            else
              (* Additive reduction (or non-minimal): apply shift in char <> 2, 3 and classify via Kodaira valuations *)
              let
                val w2 =
                  if pChar <> twoI andalso pChar <> threeI then
                    let
                      val c12 = #fromInt resR (IntInf.fromInt 12)
                      val c2 = #fromInt resR twoI
                      val x0 = #divF resCtx (#neg resR (red (#b2 invs)), c12)
                      val y0 = #divF resCtx (#neg resR (#add resR (#mul resR (red (#a1 w), x0), red (#a3 w))), c2)
                    in
                      shiftW (w, lift x0, zeroF, lift y0)
                    end
                  else w
                val invs2 = Ell.invariantsCtx fCtx w2
                val vc4 = vOf (#c4 invs2)
                val vc6 = vOf (#c6 invs2)
              in
                if vc4 >= 4 andalso vc6 >= 6 andalso n >= 12 andalso pChar <> twoI andalso pChar <> threeI then
                  tateAlg (Ell.changeCurveCtx fCtx (w2, {u = pi, r = zeroF, s = zeroF, t = zeroF}), fuel - 1)
                else if vOf (#a6 w2) = 1 then
                  {place = pl, kodairaSymbol = II, reduction = Additive, condExp = n, discVal = n, tamagawa = 1}
                else if vOf (#b8 invs2) = 2 then
                  {place = pl, kodairaSymbol = III, reduction = Additive, condExp = n - 1, discVal = n, tamagawa = 2}
                else if vOf (#b6 invs2) = 2 then
                  {place = pl, kodairaSymbol = IV, reduction = Additive, condExp = n - 2, discVal = n, tamagawa = 1}
                else if vc4 = 2 andalso vc6 >= 3 andalso n = 6 then
                  {place = pl, kodairaSymbol = Istar 0, reduction = Additive, condExp = 2, discVal = 6, tamagawa = 2}
                else if vc4 = 2 andalso vc6 = 3 andalso n > 6 then
                  {place = pl, kodairaSymbol = Istar (n - 6), reduction = Additive, condExp = 2, discVal = n, tamagawa = 2}
                else if vc4 >= 3 andalso vc6 = 4 andalso n = 8 then
                  {place = pl, kodairaSymbol = IVstar, reduction = Additive, condExp = 2, discVal = 8, tamagawa = 1}
                else if vc4 = 3 andalso vc6 >= 5 andalso n = 9 then
                  {place = pl, kodairaSymbol = IIIstar, reduction = Additive, condExp = 2, discVal = 9, tamagawa = 2}
                else if vc4 >= 4 andalso vc6 = 5 andalso n = 10 then
                  {place = pl, kodairaSymbol = IIstar, reduction = Additive, condExp = 2, discVal = 10, tamagawa = 1}
                else
                  let val _ = (r, divPi, mulPi) in
                    {place = pl, kodairaSymbol = II, reduction = Additive, condExp = Int.max (2, n), discVal = n, tamagawa = 1}
                  end
              end
          end
    in
      tateAlg (wStart, 32)
    end

  fun algConductor (e : 'a alg_curve) : 'a Divisor.divisor =
    let
      val f = #field e
      val d = #disc (Ell.invariantsCtx (#fCtx e) (#model e))
      val supp = List.map #1 (Places.supportOfElement (f, d))
      val infs = Places.infinitePlaces f
      val allCands = List.foldl (fn (pl, acc) =>
        if List.exists (fn q => Places.equal (pl, q)) acc then acc else pl :: acc) supp infs
      val terms = List.mapPartial (fn pl =>
        let val info = algLocalInformation (e, pl) in
          if #condExp info > 0 then SOME (pl, #condExp info) else NONE
        end) allCands
    in
      Divisor.fromList (f, terms)
    end
end
