(* Dedicated cyclotomic number fields `Q(zeta_m)` with dense and sparse
   arithmetic, conductor minimization, complex conjugation, Galois automorphisms,
   certified complex embeddings, real subfields, and `Nf` / `RingCtx` bridges.

   Implements: CYC_FIELD *)

structure CycField :> CYC_FIELD =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  (* ---- Types ---- *)

  type field = {
    m : int,
    cond : int,
    deg : int,
    polyInt : IntPoly.t,
    polyRat : RatPoly.t
  }

  datatype elt = Elt of RatPoly.t

  type real_subfield = {
    poly : IntPoly.t,
    nf : Nf.t,
    generator : elt,
    embed : (Nf.elt, elt) MathMap.hom
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Integer helpers ---- *)

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun powInt (b : int, e : int) : int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then acc * base else acc in
            if k = 1 then acc' else go (base * base, k div 2, acc')
          end
    in
      go (b, e, 1)
    end

  fun powModInt (b : int, e : int, m : int) : int =
    if m = 1 then 0
    else
      let
        fun go (base, k, acc) =
          if k <= 0 then acc
          else
            let val acc' = if k mod 2 = 1 then (acc * base) mod m else acc in
              if k = 1 then acc' else go ((base * base) mod m, k div 2, acc')
            end
      in
        go (b mod m, e, 1)
      end

  fun invModInt (a : int, m : int) : int =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.fromInt (a mod m), IntInf.fromInt m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.Domain, "CycField.invModInt",
          "residue is not coprime to cyclotomic order")
      else IntInf.toInt (IntInf.mod (u, IntInf.fromInt m))
    end

  fun crtTwo (a1 : int, m1 : int, a2 : int, m2 : int) : int =
    let
      val inv1 = invModInt (m1, m2)
      val diff = (a2 - a1) mod m2
      val k = (diff * inv1) mod m2
    in
      (a1 + m1 * k) mod (m1 * m2)
    end

  (* ---- Field construction and inspection ---- *)

  fun init (m : int) : field =
    if m < 1 then
      MathError.raiseError (MathError.Domain, "CycField.init",
        "cyclotomic order must be >= 1")
    else
      let
        val cond = if m mod 4 = 2 then m div 2 else m
        val polyInt = SpecialPoly.cyclo m
        val polyRat = RatPoly.fromIntPoly polyInt
        val deg = IntPoly.degree polyInt
      in
        {m = m, cond = cond, deg = deg, polyInt = polyInt, polyRat = polyRat}
      end

  fun order (cf : field) : int = #m cf
  fun fieldConductor (cf : field) : int = #cond cf
  fun degree (cf : field) : int = #deg cf
  fun cycloPoly (cf : field) : IntPoly.t = #polyInt cf

  (* ---- Element reduction, construction, and conversions ---- *)

  fun reducePoly (cf : field, p : RatPoly.t) : elt =
    Elt (#2 (RatPoly.divRem (p, #polyRat cf)))

  fun zero (_ : field) : elt = Elt RatPoly.zero
  fun one (cf : field) : elt = reducePoly (cf, RatPoly.one)

  fun fromInt (cf : field, n : IntInf.int) : elt =
    reducePoly (cf, RatPoly.const (R.fromIntInf n))

  fun fromRat (cf : field, q : R.t) : elt =
    reducePoly (cf, RatPoly.const q)

  fun fromPoly (cf : field, p : RatPoly.t) : elt = reducePoly (cf, p)

  fun toPoly (Elt p : elt) : RatPoly.t = p

  fun isZero (Elt p : elt) : bool = RatPoly.isZero p

  fun equal (Elt a : elt, Elt b : elt) : bool = a = b

  fun compare (Elt a : elt, Elt b : elt) : order =
    let
      val da = RatPoly.degree a
      val db = RatPoly.degree b
    in
      case Int.compare (da, db) of
        EQUAL =>
          let
            fun cmp i =
              if i < 0 then EQUAL
              else
                case R.compare (RatPoly.coeff (a, i), RatPoly.coeff (b, i)) of
                  EQUAL => cmp (i - 1)
                | ord => ord
          in
            cmp da
          end
      | ord => ord
    end

  fun add (cf : field, Elt a : elt, Elt b : elt) : elt =
    reducePoly (cf, RatPoly.add (a, b))

  fun sub (cf : field, Elt a : elt, Elt b : elt) : elt =
    reducePoly (cf, RatPoly.sub (a, b))

  fun neg (_ : field, Elt a : elt) : elt = Elt (RatPoly.neg a)

  fun scale (cf : field, q : R.t, Elt a : elt) : elt =
    if R.isZero q then Elt RatPoly.zero
    else reducePoly (cf, RatPoly.scale (q, a))

  fun mul (cf : field, Elt a : elt, Elt b : elt) : elt =
    reducePoly (cf, RatPoly.mul (a, b))

  fun inv (cf : field, Elt a : elt) : elt =
    if RatPoly.isZero a then
      MathError.raiseError (MathError.DivByZero, "CycField.inv",
        "cannot invert zero in cyclotomic field")
    else
      let
        val {g, u, ...} = RatPoly.gcdExt (a, #polyRat cf)
      in
        if RatPoly.degree g <> 0 then
          MathError.raiseError (MathError.DivByZero, "CycField.inv",
            "element is not invertible modulo cyclotomic polynomial")
        else
          let
            val invLead = R.inv (RatPoly.lead g)
          in
            reducePoly (cf, RatPoly.scale (invLead, u))
          end
      end

  fun divF (cf : field, a : elt, b : elt) : elt =
    mul (cf, a, inv (cf, b))

  fun pow (cf : field, a : elt, e : IntInf.int) : elt =
    let
      fun go (base : elt, k : IntInf.int, acc : elt) : elt =
        if IntInf.<= (k, zeroI) then acc
        else
          let
            val acc' = if IntInf.andb (k, oneI) <> zeroI then mul (cf, acc, base) else acc
            val half = IntInf.~>> (k, 0w1)
          in
            if IntInf.<= (half, zeroI) then acc'
            else go (mul (cf, base, base), half, acc')
          end
    in
      if e = zeroI then one cf
      else if IntInf.< (e, zeroI) then go (inv (cf, a), IntInf.~ e, one cf)
      else go (a, e, one cf)
    end

  fun zeta (cf : field) : elt = reducePoly (cf, RatPoly.x)

  fun zetaPow (cf : field, k : int) : elt =
    let
      val r = k mod (#m cf)
    in
      if r = 0 then one cf
      else if r < #deg cf then
        Elt (RatPoly.fromCoeffs (Vector.tabulate (r + 1, fn i => if i = r then R.one else R.zero)))
      else
        pow (cf, zeta cf, IntInf.fromInt r)
    end

  fun fromSparse (cf : field, terms : (int * R.t) list) : elt =
    List.foldl (fn ((k, c), acc) =>
      if R.isZero c then acc
      else add (cf, acc, scale (cf, c, zetaPow (cf, k)))) (zero cf) terms

  fun toSparse (Elt p : elt) : (int * R.t) list =
    let
      val d = RatPoly.degree p
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val c = RatPoly.coeff (p, i) in
            if R.isZero c then go (i - 1, acc)
            else go (i - 1, (i, c) :: acc)
          end
    in
      if d < 0 then [] else go (d, [])
    end

  fun toString (cf : field, Elt p : elt) : string =
    RatPoly.toString ("zeta_" ^ Int.toString (#m cf), p)

  (* ---- Galois automorphisms, conjugation, and conductor minimization ---- *)

  fun evalPolyAtElt (cf : field, p : RatPoly.t, z : elt) : elt =
    let
      val d = RatPoly.degree p
      fun horner (i, acc) =
        if i < 0 then acc
        else horner (i - 1, add (cf, mul (cf, acc, z), fromRat (cf, RatPoly.coeff (p, i))))
    in
      if d < 0 then zero cf else horner (d, zero cf)
    end

  fun galoisAut (cf : field, k : int) : elt -> elt =
    let
      val m = #m cf
      val r = k mod m
      val () =
        if gcdInt (r, m) <> 1 then
          MathError.raiseError (MathError.Domain, "CycField.galoisAut",
            "automorphism exponent must be coprime to cyclotomic order")
        else ()
      val img = zetaPow (cf, r)
    in
      fn Elt p => evalPolyAtElt (cf, p, img)
    end

  fun galoisAutHom (cf : field, k : int) : (elt, elt) MathMap.hom =
    let
      val m = #m cf
      val r = k mod m
      val () =
        if gcdInt (r, m) <> 1 then
          MathError.raiseError (MathError.Domain, "CycField.galoisAutHom",
            "automorphism exponent must be coprime to cyclotomic order")
        else ()
      val rInv = invModInt (r, m)
      val fwd = galoisAut (cf, r)
      val bwd = galoisAut (cf, rInv)
      val domName = "Q(zeta_" ^ Int.toString m ^ ")"
    in
      MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.totalMap {
          domainName = domName,
          codomainName = domName,
          apply = fwd,
          preimageOpt = SOME (fn y => SOME (bwd y))
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [zero cf],
        imageGensOpt = SOME [one cf, zeta cf]
      }
    end

  fun galoisGroupExps (cf : field) : int list =
    let
      val m = #m cf
      fun go (k, acc) =
        if k > m then List.rev acc
        else if gcdInt (k, m) = 1 then go (k + 1, k :: acc)
        else go (k + 1, acc)
    in
      go (1, [])
    end

  fun complexConjugate (cf : field, a : elt) : elt =
    if #m cf <= 2 then a
    else galoisAut (cf, #m cf - 1) a

  fun isReal (cf : field, a : elt) : bool =
    equal (a, complexConjugate (cf, a))

  fun isRational (_ : field, Elt p : elt) : bool =
    RatPoly.degree p <= 0

  fun toRationalOpt (_ : field, Elt p : elt) : R.t option =
    if RatPoly.degree p <= 0 then SOME (RatPoly.coeff (p, 0)) else NONE

  fun conductor (cf : field, a : elt) : int =
    if isRational (cf, a) then 1
    else
      let
        val m = #m cf
        val m0 = #cond cf
      in
        if m0 <= 1 then 1
        else
          let
            val facs = #factors (FactorInt.factorInt (IntInf.fromInt m0))
            fun liftExp (r : int, pe : int) : int =
              let
                val rest = m0 div pe
                val base = if rest = 1 then r mod pe else crtTwo (r mod pe, pe, 1, rest)
              in
                if m mod 4 = 2 andalso base mod 2 = 0 then base + m0 else base
              end
            fun fixes (r : int, pe : int) : bool =
              let val k = liftExp (r, pe) in
                equal (galoisAut (cf, k) a, a)
              end
            fun minPrimePower (pInf : IntInf.int, e : int) : int =
              let
                val p = IntInf.toInt pInf
                val pe = powInt (p, e)
              in
                if p = 2 then
                  let
                    fun descend (curExp : int) : int =
                      if curExp <= 2 then
                        if fixes (pe - 1, pe) then 1 else 4
                      else
                        let
                          val r = powModInt (5, powInt (2, curExp - 3), pe)
                        in
                          if fixes (r, pe) then descend (curExp - 1)
                          else powInt (2, curExp)
                        end
                  in
                    if e <= 2 then
                      if fixes (3, 4) then 1 else 4
                    else descend e
                  end
                else
                  let
                    fun descend (curExp : int) : int =
                      if curExp <= 1 then
                        let
                          val prim =
                            case ZnStar.primRoot (IntInf.fromInt pe) of
                              SOME g => IntInf.toInt g
                            | NONE => MathError.raiseError (MathError.Domain, "CycField.conductor",
                                        "odd prime power must have primitive root")
                        in
                          if fixes (prim, pe) then 1 else p
                        end
                      else
                        let
                          val r = (1 + powInt (p, curExp - 1)) mod pe
                        in
                          if fixes (r, pe) then descend (curExp - 1)
                          else powInt (p, curExp)
                        end
                  in
                    descend e
                  end
              end
          in
            List.foldl (fn (pe, acc) => acc * minPrimePower pe) 1 facs
          end
      end

  (* ---- Embeddings and conductor lowering ---- *)

  fun coordsOfElt (cf : field, Elt p : elt) : R.t vector =
    Vector.tabulate (#deg cf, fn i => RatPoly.coeff (p, i))

  fun embedGenerator (src : field, dst : field) : elt =
    let
      val m1 = #m src
      val m2 = #m dst
    in
      if m2 mod m1 = 0 then
        zetaPow (dst, m2 div m1)
      else if m1 mod 4 = 2 andalso m2 mod (m1 div 2) = 0 then
        let
          val k = m1 div 2
          val half = (k + 1) div 2
          val step = m2 div k
        in
          neg (dst, zetaPow (dst, half * step))
        end
      else
        MathError.raiseError (MathError.Domain, "CycField.embedInHigher",
          "source cyclotomic conductor does not divide target cyclotomic order")
    end

  fun embedElem (src : field, dst : field, Elt p : elt) : elt =
    evalPolyAtElt (dst, p, embedGenerator (src, dst))

  fun embedInHigher (src : field, dst : field) : (elt, elt) MathMap.hom =
    let
      val zImg = embedGenerator (src, dst)
      val d1 = #deg src
      val d2 = #deg dst
      val basisMat = RatMat.fromRows (Vector.tabulate (d1, fn i =>
        coordsOfElt (dst, pow (dst, zImg, IntInf.fromInt i))))
      fun applyFn (Elt p : elt) : elt = evalPolyAtElt (dst, p, zImg)
      fun preimageFn (y : elt) : elt option =
        let
          val yRow = RatMat.fromRows (Vector.fromList [coordsOfElt (dst, y)])
        in
          case RatMat.inverseImage (basisMat, yRow) of
            NONE => NONE
          | SOME sol =>
              let val row = Vector.sub (RatMat.toRows sol, 0) in
                SOME (fromPoly (src, RatPoly.fromCoeffs row))
              end
        end
      val srcName = "Q(zeta_" ^ Int.toString (#m src) ^ ")"
      val dstName = "Q(zeta_" ^ Int.toString (#m dst) ^ ")"
    in
      MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.totalMap {
          domainName = srcName,
          codomainName = dstName,
          apply = applyFn,
          preimageOpt = SOME preimageFn
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME (d1 = d2),
        kernelGensOpt = SOME [zero src],
        imageGensOpt = SOME [one dst, zImg]
      }
    end

  fun minimizeConductor (cf : field, a : elt) : field * elt =
    let
      val f = conductor (cf, a)
      val cfMin = init f
      val emb = embedInHigher (cfMin, cf)
    in
      case MathMap.preimageHom (emb, a) of
        SOME aMin => (cfMin, aMin)
      | NONE => MathError.raiseError (MathError.Domain, "CycField.minimizeConductor",
                  "internal conductor projection failure")
    end

  (* ---- Linear algebra: multiplication matrix, trace, norm, charPoly, minPoly ---- *)

  fun mulMatrix (cf : field, a : elt) : RatMat.t =
    let
      val d = #deg cf
    in
      RatMat.fromRows (Vector.tabulate (d, fn i =>
        coordsOfElt (cf, mul (cf, a, zetaPow (cf, i)))))
    end

  fun trace (cf : field, a : elt) : R.t =
    let
      val m = mulMatrix (cf, a)
      val d = #deg cf
      fun go (i, acc) =
        if i >= d then acc
        else go (i + 1, R.+ (acc, RatMat.sub (m, i, i)))
    in
      go (0, R.zero)
    end

  fun norm (cf : field, a : elt) : R.t =
    RatMat.det (mulMatrix (cf, a))

  fun charPoly (cf : field, a : elt) : RatPoly.t =
    RatMat.charPoly (mulMatrix (cf, a))

  fun minPoly (cf : field, a : elt) : RatPoly.t =
    RatMat.minPoly (mulMatrix (cf, a))

  (* ---- Maximal totally real subfield ---- *)

  fun realSubfield (cf : field, prec : int) : real_subfield =
    let
      val eta = add (cf, zeta cf, zetaPow (cf, ~1))
      val mpRat = minPoly (cf, eta)
      val (mpInt, den) = RatPoly.clearDenom mpRat
      val () =
        if den <> oneI then
          MathError.raiseError (MathError.Domain, "CycField.realSubfield",
            "zeta + zeta^-1 minimal polynomial must be integral")
        else ()
      val nfPlus = Nf.init {poly = mpInt, prec = prec, partialMaxOrder = false}
      val dPlus = Nf.degree nfPlus
      val basisMat = RatMat.fromRows (Vector.tabulate (dPlus, fn i =>
        coordsOfElt (cf, pow (cf, eta, IntInf.fromInt i))))
      fun applyFn (x : Nf.elt) : elt =
        evalPolyAtElt (cf, Nf.basisToAlg (nfPlus, x), eta)
      fun preimageFn (y : elt) : Nf.elt option =
        let
          val yRow = RatMat.fromRows (Vector.fromList [coordsOfElt (cf, y)])
        in
          case RatMat.inverseImage (basisMat, yRow) of
            NONE => NONE
          | SOME sol =>
              let val row = Vector.sub (RatMat.toRows sol, 0) in
                SOME (Nf.algToBasis (nfPlus, RatPoly.fromCoeffs row))
              end
        end
      val emb = MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.totalMap {
          domainName = "Q(zeta_" ^ Int.toString (#m cf) ^ ")^+",
          codomainName = "Q(zeta_" ^ Int.toString (#m cf) ^ ")",
          apply = applyFn,
          preimageOpt = SOME preimageFn
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME (dPlus = #deg cf),
        kernelGensOpt = SOME [Nf.zero nfPlus],
        imageGensOpt = SOME [one cf, eta]
      }
    in
      {poly = mpInt, nf = nfPlus, generator = eta, embed = emb}
    end

  (* ---- Certified complex embeddings via RealElem.sinCosPi ---- *)

  fun complexEmbedding (prec : int) (cf : field, k : int, Elt p : elt) : CB.t =
    let
      val m = #m cf
      val r = k mod m
      val () =
        if gcdInt (r, m) <> 1 then
          MathError.raiseError (MathError.Domain, "CycField.complexEmbedding",
            "embedding index must be coprime to cyclotomic order")
        else ()
      val angle = R.make (IntInf.fromInt (2 * r), IntInf.fromInt m)
      val (s, c) = RealElem.sinCosPi prec (RB.fromRational prec angle)
      val zkBall = CB.rect (c, s)
      val d = RatPoly.degree p
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = CB.fromRational prec (RatPoly.coeff (p, i))
          in
            horner (i - 1, CB.add prec (CB.mul prec (acc, zkBall), ci))
          end
    in
      if d < 0 then CB.zero else horner (d, CB.zero)
    end

  fun allComplexEmbeddings (prec : int) (cf : field, a : elt) : (int * CB.t) list =
    List.map (fn k => (k, complexEmbedding prec (cf, k, a))) (galoisGroupExps cf)

  (* ---- Bridge to Nf.t and RingCtx.field_ctx ---- *)

  fun toNf (cf : field, prec : int) : {nf : Nf.t, iso : (elt, Nf.elt) MathMap.iso} =
    let
      val nf = Nf.init {poly = #polyInt cf, prec = prec, partialMaxOrder = false}
      val cycName = "Q(zeta_" ^ Int.toString (#m cf) ^ ")"
      val nfName = "Nf(Phi_" ^ Int.toString (#m cf) ^ ")"
      fun fwd (Elt p : elt) : Nf.elt = Nf.algToBasis (nf, p)
      fun bwd (x : Nf.elt) : elt = fromPoly (cf, Nf.basisToAlg (nf, x))
      val fwdHom = MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.totalMap {
          domainName = cycName,
          codomainName = nfName,
          apply = fwd,
          preimageOpt = SOME (fn x => SOME (bwd x))
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [zero cf],
        imageGensOpt = SOME [Nf.one nf, Nf.algToBasis (nf, RatPoly.x)]
      }
      val bwdHom = MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.totalMap {
          domainName = nfName,
          codomainName = cycName,
          apply = bwd,
          preimageOpt = SOME (fn a => SOME (fwd a))
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [Nf.zero nf],
        imageGensOpt = SOME [one cf, zeta cf]
      }
    in
      {nf = nf, iso = MathMap.makeIso (fwdHom, bwdHom)}
    end

  fun fieldCtx (cf : field) : elt RingCtx.field_ctx =
    let
      val ring : elt RingCtx.ring_ctx = {
        name = "Q(zeta_" ^ Int.toString (#m cf) ^ ")",
        isCommutative = true,
        characteristic = zeroI,
        zero = zero cf,
        one = one cf,
        isZero = isZero,
        equal = equal,
        compare = compare,
        toString = fn a => toString (cf, a),
        add = fn (a, b) => add (cf, a, b),
        sub = fn (a, b) => sub (cf, a, b),
        neg = fn a => neg (cf, a),
        mul = fn (a, b) => mul (cf, a, b),
        fromInt = fn n => fromInt (cf, n),
        invOpt = fn a => if isZero a then NONE else SOME (inv (cf, a))
      }
    in
      {
        ring = ring,
        inv = fn a => inv (cf, a),
        divF = fn (a, b) => divF (cf, a, b),
        fromRational = fn q => fromRat (cf, q)
      }
    end
end
