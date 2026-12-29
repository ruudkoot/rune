(* First-class immutable runtime algebraic domain dictionaries (`RingCtx` v2). *)

structure RingCtx :> RING_CTX =
struct
  type 'a ring_ctx = {
    name : string,
    isCommutative : bool,
    characteristic : IntInf.int,
    zero : 'a,
    one : 'a,
    isZero : 'a -> bool,
    equal : 'a * 'a -> bool,
    compare : 'a * 'a -> order,
    toString : 'a -> string,
    add : 'a * 'a -> 'a,
    sub : 'a * 'a -> 'a,
    neg : 'a -> 'a,
    mul : 'a * 'a -> 'a,
    fromInt : IntInf.int -> 'a,
    invOpt : 'a -> 'a option
  }

  type 'a ring_caps = {
    isField : bool,
    isIntegralDomain : bool,
    isUfd : bool,
    isFinite : bool,
    orderOpt : IntInf.int option,
    exactDivOpt : ('a * 'a -> 'a option) option,
    gcdOpt : ('a * 'a -> 'a) option,
    factorOpt : ('a -> {unitPart : 'a, factors : ('a * int) list}) option,
    randomOpt : (Random.gen -> 'a * Random.gen) option
  }

  type 'a integral_domain_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a}
  }

  type 'a ufd_ctx = {
    domain : 'a integral_domain_ctx,
    gcd : 'a * 'a -> 'a,
    lcm : 'a * 'a -> 'a,
    factor : 'a -> {unitPart : 'a, factors : ('a * int) list}
  }

  type 'a pid_ctx = {
    ufd : 'a ufd_ctx,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  type 'a euclidean_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a},
    divRem : 'a * 'a -> 'a * 'a,
    gcd : 'a * 'a -> 'a,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  type ('a, 'i) dedekind_ctx = {
    domain : 'a integral_domain_ctx,
    idealFromGens : 'a list -> 'i,
    idealAdd : 'i * 'i -> 'i,
    idealMul : 'i * 'i -> 'i,
    idealFactor : 'i -> ('i * int) list,
    isPrincipal : 'i -> 'a option
  }

  type 'a field_ctx = {
    ring : 'a ring_ctx,
    inv : 'a -> 'a,
    divF : 'a * 'a -> 'a,
    fromRational : Rational.t -> 'a
  }

  type 'a ordered_field_ctx = {
    field : 'a field_ctx,
    sign : 'a -> int,
    abs : 'a -> 'a
  }

  type 'a finite_field_ctx = {
    field : 'a field_ctx,
    prime : IntInf.int,
    degree : int,
    order : IntInf.int,
    primRoot : 'a,
    frobenius : 'a * int -> 'a
  }

  type 'a valued_field_ctx = {
    field : 'a field_ctx,
    valuation : 'a -> int option,
    precision : 'a -> int option
  }

  type 'g group_ctx = {
    name : string,
    isAbelian : bool,
    identity : 'g,
    isIdentity : 'g -> bool,
    equal : 'g * 'g -> bool,
    compare : 'g * 'g -> order,
    toString : 'g -> string,
    mul : 'g * 'g -> 'g,
    inv : 'g -> 'g,
    pow : 'g * IntInf.int -> 'g,
    orderOpt : IntInf.int option,
    randomOpt : (Random.gen -> 'g * Random.gen) option
  }

  type ('r, 'm) module_ctx = {
    name : string,
    ring : 'r ring_ctx,
    zero : 'm,
    isZero : 'm -> bool,
    equal : 'm * 'm -> bool,
    compare : 'm * 'm -> order,
    toString : 'm -> string,
    add : 'm * 'm -> 'm,
    sub : 'm * 'm -> 'm,
    neg : 'm -> 'm,
    scale : 'r * 'm -> 'm,
    isFree : bool,
    rankOpt : int option
  }

  type ('r, 'a) algebra_ctx = {
    moduleCtx : ('r, 'a) module_ctx,
    oneOpt : 'a option,
    mul : 'a * 'a -> 'a,
    isAssociative : bool,
    isCommutative : bool,
    dimOpt : int option
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  val intRingCtx : IntInf.int ring_ctx = {
    name = "Z",
    isCommutative = true,
    characteristic = MathAlg.IntRing.characteristic,
    zero = MathAlg.IntRing.zero,
    one = MathAlg.IntRing.one,
    isZero = MathAlg.IntRing.isZero,
    equal = MathAlg.IntRing.equal,
    compare = MathAlg.IntRing.compare,
    toString = MathAlg.IntRing.toString,
    add = MathAlg.IntRing.add,
    sub = MathAlg.IntRing.sub,
    neg = MathAlg.IntRing.neg,
    mul = MathAlg.IntRing.mul,
    fromInt = MathAlg.IntRing.fromInt,
    invOpt = MathAlg.IntRing.invOpt
  }

  val intEuclideanCtx : IntInf.int euclidean_ctx = {
    ring = intRingCtx,
    exactDiv = MathAlg.IntRing.exactDiv,
    unitNormal = MathAlg.IntRing.unitNormal,
    divRem = MathAlg.IntRing.divRem,
    gcd = MathAlg.IntRing.gcd,
    gcdExt = MathAlg.IntRing.gcdExt
  }

  val ratRingCtx : Rational.t ring_ctx = {
    name = "Q",
    isCommutative = true,
    characteristic = MathAlg.RatField.characteristic,
    zero = MathAlg.RatField.zero,
    one = MathAlg.RatField.one,
    isZero = MathAlg.RatField.isZero,
    equal = MathAlg.RatField.equal,
    compare = MathAlg.RatField.compare,
    toString = MathAlg.RatField.toString,
    add = MathAlg.RatField.add,
    sub = MathAlg.RatField.sub,
    neg = MathAlg.RatField.neg,
    mul = MathAlg.RatField.mul,
    fromInt = MathAlg.RatField.fromInt,
    invOpt = MathAlg.RatField.invOpt
  }

  val ratFieldCtx : Rational.t field_ctx = {
    ring = ratRingCtx,
    inv = MathAlg.RatField.inv,
    divF = MathAlg.RatField.divF,
    fromRational = MathAlg.RatField.fromRational
  }

  val ratOrderedFieldCtx : Rational.t ordered_field_ctx = {
    field = ratFieldCtx,
    sign = MathAlg.RatField.sign,
    abs = MathAlg.RatField.abs
  }

  val gf2RingCtx : bool ring_ctx = {
    name = "F_2",
    isCommutative = true,
    characteristic = MathAlg.Gf2Field.characteristic,
    zero = MathAlg.Gf2Field.zero,
    one = MathAlg.Gf2Field.one,
    isZero = MathAlg.Gf2Field.isZero,
    equal = MathAlg.Gf2Field.equal,
    compare = MathAlg.Gf2Field.compare,
    toString = MathAlg.Gf2Field.toString,
    add = MathAlg.Gf2Field.add,
    sub = MathAlg.Gf2Field.sub,
    neg = MathAlg.Gf2Field.neg,
    mul = MathAlg.Gf2Field.mul,
    fromInt = MathAlg.Gf2Field.fromInt,
    invOpt = MathAlg.Gf2Field.invOpt
  }

  val gf2FieldCtx : bool field_ctx = {
    ring = gf2RingCtx,
    inv = MathAlg.Gf2Field.inv,
    divF = MathAlg.Gf2Field.divF,
    fromRational = MathAlg.Gf2Field.fromRational
  }

  val gf2FiniteFieldCtx : bool finite_field_ctx = {
    field = gf2FieldCtx,
    prime = MathAlg.Gf2Field.prime,
    degree = MathAlg.Gf2Field.degree,
    order = MathAlg.Gf2Field.order,
    primRoot = MathAlg.Gf2Field.primRoot,
    frobenius = MathAlg.Gf2Field.frobenius
  }

  fun pow (ctx : 'a ring_ctx) (a : 'a, n : IntInf.int) : 'a =
    let
      fun binPow (base, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' = if IntInf.andb (e, oneI) <> zeroI then #mul ctx (acc, base) else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else binPow (#mul ctx (base, base), e', acc')
          end
    in
      if IntInf.< (n, zeroI) then
        case #invOpt ctx a of
          NONE => MathError.raiseError (MathError.DivByZero, "RingCtx.pow", "non-unit base with negative exponent")
        | SOME invA => binPow (invA, IntInf.~ n, #one ctx)
      else
        binPow (a, n, #one ctx)
    end

  fun defaultCaps (_ : 'a ring_ctx) : 'a ring_caps = {
    isField = false,
    isIntegralDomain = false,
    isUfd = false,
    isFinite = false,
    orderOpt = NONE,
    exactDivOpt = NONE,
    gcdOpt = NONE,
    factorOpt = NONE,
    randomOpt = NONE
  }

  fun fieldCaps (fctx : 'a field_ctx) : 'a ring_caps =
    let
      val r = #ring fctx
    in
      {
        isField = true,
        isIntegralDomain = true,
        isUfd = true,
        isFinite = false,
        orderOpt = NONE,
        exactDivOpt = SOME (fn (a, b) => if #isZero r b then NONE else SOME (#divF fctx (a, b))),
        gcdOpt = SOME (fn (a, b) => if #isZero r a andalso #isZero r b then #zero r else #one r),
        factorOpt = SOME (fn a =>
          if #isZero r a then
            MathError.raiseError (MathError.Domain, "RingCtx.fieldCaps.factor", "cannot factor zero")
          else
            {unitPart = a, factors = []}),
        randomOpt = NONE
      }
    end

  fun finiteFieldCaps (ffctx : 'a finite_field_ctx) : 'a ring_caps =
    let
      val base = fieldCaps (#field ffctx)
      val r = #ring (#field ffctx)
      val q = #order ffctx
      val g = #primRoot ffctx
      fun drawElem (rng : Random.gen) : 'a * Random.gen =
        let
          val (u, rng') = MathAlgNtInternal.randomBelowInf (q, rng)
        in
          if u = zeroI then (#zero r, rng')
          else (pow r (g, IntInf.- (u, oneI)), rng')
        end
    in
      {
        isField = #isField base,
        isIntegralDomain = #isIntegralDomain base,
        isUfd = #isUfd base,
        isFinite = true,
        orderOpt = SOME q,
        exactDivOpt = #exactDivOpt base,
        gcdOpt = #gcdOpt base,
        factorOpt = #factorOpt base,
        randomOpt = SOME drawElem
      }
    end

  fun sum (ctx : 'a ring_ctx) (xs : 'a list) : 'a =
    List.foldl (fn (x, acc) => #add ctx (acc, x)) (#zero ctx) xs

  fun prod (ctx : 'a ring_ctx) (xs : 'a list) : 'a =
    List.foldl (fn (x, acc) => #mul ctx (acc, x)) (#one ctx) xs

  fun lcm (ctx : 'a euclidean_ctx) (a : 'a, b : 'a) : 'a =
    let
      val r = #ring ctx
    in
      if #isZero r a orelse #isZero r b then #zero r
      else
        let
          val g = #gcd ctx (a, b)
          val (q, _) = #divRem ctx (a, g)
          val m = #mul r (q, b)
        in
          #canonical (#unitNormal ctx m)
        end
    end

  fun euclideanToDomain (ctx : 'a euclidean_ctx) : 'a integral_domain_ctx = {
    ring = #ring ctx,
    exactDiv = #exactDiv ctx,
    unitNormal = #unitNormal ctx
  }

  fun fieldToEuclidean (fctx : 'a field_ctx) : 'a euclidean_ctx =
    let
      val r = #ring fctx
    in
      {
        ring = r,
        exactDiv = fn (a, b) => if #isZero r b then NONE else SOME (#divF fctx (a, b)),
        unitNormal = fn a =>
          if #isZero r a then {unitPart = #one r, canonical = #zero r}
          else {unitPart = a, canonical = #one r},
        divRem = fn (a, b) => (#divF fctx (a, b), #zero r),
        gcd = fn (a, b) => if #isZero r a andalso #isZero r b then #zero r else #one r,
        gcdExt = fn (a, b) =>
          if not (#isZero r a) then {g = #one r, u = #inv fctx a, v = #zero r}
          else if not (#isZero r b) then {g = #one r, u = #zero r, v = #inv fctx b}
          else {g = #zero r, u = #zero r, v = #zero r}
      }
    end

  fun ringToAlgebra (ctx : 'a ring_ctx) : ('a, 'a) algebra_ctx =
    let
      val modCtx : ('a, 'a) module_ctx = {
        name = #name ctx,
        ring = ctx,
        zero = #zero ctx,
        isZero = #isZero ctx,
        equal = #equal ctx,
        compare = #compare ctx,
        toString = #toString ctx,
        add = #add ctx,
        sub = #sub ctx,
        neg = #neg ctx,
        scale = #mul ctx,
        isFree = true,
        rankOpt = SOME 1
      }
    in
      {
        moduleCtx = modCtx,
        oneOpt = SOME (#one ctx),
        mul = #mul ctx,
        isAssociative = true,
        isCommutative = #isCommutative ctx,
        dimOpt = SOME 1
      }
    end

  fun polyQuotientRing (fctx : 'a field_ctx) (modulus : 'a vector, varName : string) : 'a vector ring_ctx =
    let
      val r = #ring fctx
      val zeroV : 'a vector = Vector.fromList []

      fun trim (v : 'a vector) : 'a vector =
        let
          fun findTop i =
            if i < 0 then ~1
            else if #isZero r (Vector.sub (v, i)) then findTop (i - 1)
            else i
          val top = findTop (Vector.length v - 1)
        in
          if top < 0 then zeroV
          else if top = Vector.length v - 1 then v
          else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
        end

      val modNorm = trim modulus
      val modLen = Vector.length modNorm
      val () =
        if modLen <= 1 then
          MathError.raiseError
            (MathError.Domain, "RingCtx.polyQuotientRing",
             "quotient modulus polynomial must have degree >= 1")
        else ()

      val vName = if String.size varName = 0 then "x" else varName

      fun coeffAt (v : 'a vector, i : int) : 'a =
        if i < Vector.length v then Vector.sub (v, i) else #zero r

      fun pAdd (a : 'a vector, b : 'a vector) : 'a vector =
        let
          val n = Int.max (Vector.length a, Vector.length b)
        in
          trim (Vector.tabulate (n, fn i => #add r (coeffAt (a, i), coeffAt (b, i))))
        end

      fun pSub (a : 'a vector, b : 'a vector) : 'a vector =
        let
          val n = Int.max (Vector.length a, Vector.length b)
        in
          trim (Vector.tabulate (n, fn i => #sub r (coeffAt (a, i), coeffAt (b, i))))
        end

      fun pNeg (a : 'a vector) : 'a vector =
        Vector.map (#neg r) a

      fun pScale (c : 'a, a : 'a vector) : 'a vector =
        if #isZero r c then zeroV
        else trim (Vector.map (fn ci => #mul r (c, ci)) a)

      fun pMulRaw (a : 'a vector, b : 'a vector) : 'a vector =
        let
          val na = Vector.length a
          val nb = Vector.length b
        in
          if na = 0 orelse nb = 0 then zeroV
          else
            let
              val arr = Array.array (na + nb - 1, #zero r)
              fun outer i =
                if i >= na then ()
                else
                  let
                    val ai = Vector.sub (a, i)
                    fun inner j =
                      if j >= nb then ()
                      else
                        let
                          val idx = i + j
                          val cur = Array.sub (arr, idx)
                        in
                          Array.update (arr, idx, #add r (cur, #mul r (ai, Vector.sub (b, j))));
                          inner (j + 1)
                        end
                  in
                    if #isZero r ai then () else inner 0;
                    outer (i + 1)
                  end
              val () = outer 0
            in
              trim (Array.vector arr)
            end
        end

      fun pDivRem (a0 : 'a vector, b0 : 'a vector) : 'a vector * 'a vector =
        let
          val a = trim a0
          val b = trim b0
          val db = Vector.length b - 1
        in
          if db < 0 then
            MathError.raiseError (MathError.DivByZero, "RingCtx.polyQuotientRing", "polynomial division by zero")
          else
            let
              val lcB = Vector.sub (b, db)
              val invLcB = #inv fctx lcB
              val da = Vector.length a - 1
            in
              if da < db then (zeroV, a)
              else
                let
                  val remArr = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
                  val qArr = Array.array (da - db + 1, #zero r)
                  fun step k =
                    if k < db then ()
                    else
                      let
                        val ck = Array.sub (remArr, k)
                      in
                        if #isZero r ck then step (k - 1)
                        else
                          let
                            val qCoeff = #mul r (ck, invLcB)
                            val shift = k - db
                            val () = Array.update (qArr, shift, qCoeff)
                            fun subLoop j =
                              if j >= db then ()
                              else
                                let
                                  val idx = shift + j
                                  val prodTerm = #mul r (qCoeff, Vector.sub (b, j))
                                in
                                  Array.update (remArr, idx, #sub r (Array.sub (remArr, idx), prodTerm));
                                  subLoop (j + 1)
                                end
                          in
                            subLoop 0;
                            step (k - 1)
                          end
                      end
                  val () = step da
                  val remVec = Vector.tabulate (db, fn i => Array.sub (remArr, i))
                in
                  (trim (Array.vector qArr), trim remVec)
                end
            end
        end

      fun pMod (a : 'a vector) : 'a vector = #2 (pDivRem (a, modNorm))

      fun pEqual (a : 'a vector, b : 'a vector) : bool =
        let
          val na = Vector.length a
        in
          na = Vector.length b andalso
          let
            fun go i =
              if i >= na then true
              else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
          in
            go 0
          end
        end

      fun pCompare (a0 : 'a vector, b0 : 'a vector) : order =
        let
          val a = pMod a0
          val b = pMod b0
          val na = Vector.length a
          val nb = Vector.length b
        in
          case Int.compare (na, nb) of
            EQUAL =>
              let
                fun go i =
                  if i < 0 then EQUAL
                  else
                    case #compare r (Vector.sub (a, i), Vector.sub (b, i)) of
                      EQUAL => go (i - 1)
                    | ord => ord
              in
                go (na - 1)
              end
          | ord => ord
        end

      fun pFromInt (k : IntInf.int) : 'a vector =
        let
          val c = #fromInt r k
        in
          if #isZero r c then zeroV else Vector.fromList [c]
        end

      fun pInvOpt (a0 : 'a vector) : 'a vector option =
        let
          val a = pMod a0
          fun xgcd (r0, r1, s0, s1) =
            if Vector.length r1 = 0 then (r0, s0)
            else
              let
                val (q, r2) = pDivRem (r0, r1)
                val s2 = pSub (s0, pMulRaw (q, s1))
              in
                xgcd (r1, r2, s1, s2)
              end
          val (g, s) = xgcd (a, modNorm, pFromInt oneI, zeroV)
        in
          if Vector.length g = 1 then
            let
              val cInv = #inv fctx (Vector.sub (g, 0))
            in
              SOME (pMod (pScale (cInv, s)))
            end
          else NONE
        end

      fun pToStringRaw (a : 'a vector) : string =
        let
          val n = Vector.length a
        in
          if n = 0 then #toString r (#zero r)
          else
            let
              fun fmtTerm (i, c) =
                let
                  val cs = #toString r c
                in
                  if i = 0 then cs
                  else if i = 1 then
                    if #equal r (c, #one r) then vName
                    else cs ^ "*" ^ vName
                  else
                    let
                      val xp = vName ^ "^" ^ Int.toString i
                    in
                      if #equal r (c, #one r) then xp
                      else cs ^ "*" ^ xp
                    end
                end
              fun collect (i, acc) =
                if i >= n then acc
                else
                  let
                    val ci = Vector.sub (a, i)
                  in
                    if #isZero r ci then collect (i + 1, acc)
                    else collect (i + 1, fmtTerm (i, ci) :: acc)
                  end
              val parts = collect (0, [])
            in
              String.concatWith " + " parts
            end
        end

      fun pToString (a0 : 'a vector) : string = pToStringRaw (pMod a0)

      val oneV = pFromInt oneI
    in
      {
        name = #name r ^ "[" ^ vName ^ "]/(" ^ pToStringRaw modNorm ^ ")",
        isCommutative = #isCommutative r,
        characteristic = #characteristic r,
        zero = zeroV,
        one = oneV,
        isZero = fn v => Vector.length (pMod v) = 0,
        equal = fn (a, b) => pEqual (pMod a, pMod b),
        compare = pCompare,
        toString = pToString,
        add = fn (a, b) => pAdd (pMod a, pMod b),
        sub = fn (a, b) => pSub (pMod a, pMod b),
        neg = fn a => pNeg (pMod a),
        mul = fn (a, b) => pMod (pMulRaw (pMod a, pMod b)),
        fromInt = pFromInt,
        invOpt = pInvOpt
      }
    end
end
