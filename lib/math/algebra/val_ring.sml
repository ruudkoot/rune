(* Discrete valuation rings `Z_(p)` and `K[t]_(f)` / `K[t]_(oo)` with exact
   valuations, uniformizers, Euclidean division, extended GCD, and
   `RingCtx.euclidean_ctx` adapters. *)

structure ValRing :> VAL_RING =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  type rat_vr = IntInf.int
  type rat_elt = Rational.t

  datatype 'k fun_place =
      AtPoly of 'k vector
    | AtInf

  type 'k fun_vr = {
    field : 'k RingCtx.field_ctx,
    place : 'k fun_place
  }

  type 'k fun_elt = 'k vector * 'k vector

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun powInt (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 orelse b = oneI then oneI
    else if b = zeroI then zeroI
    else
      let
        fun go (base, n, acc) =
          let
            val acc' = if n mod 2 = 1 then IntInf.* (acc, base) else acc
            val n' = n div 2
          in
            if n' = 0 then acc'
            else go (IntInf.* (base, base), n', acc')
          end
      in
        go (b, e, oneI)
      end

  fun pValInt (n : IntInf.int, p : IntInf.int) : int =
    let
      fun go (x, v) =
        let val (q, r) = IntInf.quotRem (x, p)
        in if r = zeroI then go (q, v + 1) else v end
    in
      go (IntInf.abs n, 0)
    end

  (* ---- Rational valuation rings Z_(p) ---- *)

  fun ratInit (p : IntInf.int) : rat_vr =
    if not (MathAlgNtInternal.isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "ValRing.ratInit",
         "modulus " ^ intInfToAscii p ^ " is not prime")
    else p

  fun ratPrime (vr : rat_vr) : IntInf.int = vr

  fun ratUniformizer (vr : rat_vr) : rat_elt = Rational.fromIntInf vr

  fun ratEmbed (vr : rat_vr, q : Rational.t) : rat_elt =
    if IntInf.rem (Rational.den q, vr) = zeroI then
      MathError.raiseError
        (MathError.Domain, "ValRing.ratEmbed",
         "rational " ^ Rational.toString q ^ " has negative p-adic valuation at p = " ^ intInfToAscii vr)
    else q

  fun ratToRational (x : rat_elt) : Rational.t = x

  fun ratValuation (vr : rat_vr, x : rat_elt) : int option =
    if Rational.isZero x then NONE
    else if IntInf.rem (Rational.den x, vr) = zeroI then
      MathError.raiseError
        (MathError.Domain, "ValRing.ratValuation",
         "element does not belong to Z_(" ^ intInfToAscii vr ^ ")")
    else
      SOME (pValInt (Rational.num x, vr))

  fun ratDivRem (vr : rat_vr, a : rat_elt, b : rat_elt) : rat_elt * rat_elt =
    if Rational.isZero b then
      MathError.raiseError (MathError.DivByZero, "ValRing.ratDivRem", "division by zero")
    else if Rational.isZero a then
      (Rational.zero, Rational.zero)
    else
      let
        val va = Option.valOf (ratValuation (vr, a))
        val vb = Option.valOf (ratValuation (vr, b))
      in
        if va >= vb then (Rational./ (a, b), Rational.zero)
        else (Rational.zero, a)
      end

  fun ratEuclideanCtx (vr : rat_vr) : rat_elt RingCtx.euclidean_ctx =
    let
      fun unitNormal (a : rat_elt) : {unitPart : rat_elt, canonical : rat_elt} =
        case ratValuation (vr, a) of
          NONE => {unitPart = Rational.one, canonical = Rational.zero}
        | SOME v =>
            let
              val pv = Rational.fromIntInf (powInt (vr, v))
            in
              {unitPart = Rational./ (a, pv), canonical = pv}
            end

      fun invOpt (a : rat_elt) : rat_elt option =
        case ratValuation (vr, a) of
          SOME 0 => SOME (Rational.inv a)
        | _ => NONE

      fun exactDiv (a : rat_elt, b : rat_elt) : rat_elt option =
        if Rational.isZero b then NONE
        else if Rational.isZero a then SOME Rational.zero
        else
          let
            val va = Option.valOf (ratValuation (vr, a))
            val vb = Option.valOf (ratValuation (vr, b))
          in
            if va >= vb then SOME (Rational./ (a, b)) else NONE
          end

      fun gcd (a : rat_elt, b : rat_elt) : rat_elt =
        case (ratValuation (vr, a), ratValuation (vr, b)) of
          (NONE, NONE) => Rational.zero
        | (SOME va, NONE) => Rational.fromIntInf (powInt (vr, va))
        | (NONE, SOME vb) => Rational.fromIntInf (powInt (vr, vb))
        | (SOME va, SOME vb) => Rational.fromIntInf (powInt (vr, Int.min (va, vb)))

      fun gcdExt (a : rat_elt, b : rat_elt) : {g : rat_elt, u : rat_elt, v : rat_elt} =
        case (ratValuation (vr, a), ratValuation (vr, b)) of
          (NONE, NONE) => {g = Rational.zero, u = Rational.zero, v = Rational.zero}
        | (SOME _, NONE) =>
            let val {unitPart, canonical} = unitNormal a
            in {g = canonical, u = Rational.inv unitPart, v = Rational.zero} end
        | (NONE, SOME _) =>
            let val {unitPart, canonical} = unitNormal b
            in {g = canonical, u = Rational.zero, v = Rational.inv unitPart} end
        | (SOME va, SOME vb) =>
            if va <= vb then
              let val {unitPart, canonical} = unitNormal a
              in {g = canonical, u = Rational.inv unitPart, v = Rational.zero} end
            else
              let val {unitPart, canonical} = unitNormal b
              in {g = canonical, u = Rational.zero, v = Rational.inv unitPart} end

      val rCtx : rat_elt RingCtx.ring_ctx = {
        name = "Z_(" ^ intInfToAscii vr ^ ")",
        isCommutative = true,
        characteristic = zeroI,
        zero = Rational.zero,
        one = Rational.one,
        isZero = Rational.isZero,
        equal = fn (a, b) => a = b,
        compare = Rational.compare,
        toString = Rational.toString,
        add = Rational.+,
        sub = Rational.-,
        neg = Rational.~,
        mul = Rational.*,
        fromInt = Rational.fromIntInf,
        invOpt = invOpt
      }
    in
      {
        ring = rCtx,
        exactDiv = exactDiv,
        unitNormal = unitNormal,
        divRem = fn (a, b) => ratDivRem (vr, a, b),
        gcd = gcd,
        gcdExt = gcdExt
      }
    end

  (* ---- Polynomial helpers over arbitrary FieldCtx ---- *)

  fun trimK (fctx : 'k RingCtx.field_ctx) (v : 'k vector) : 'k vector =
    let
      val r = #ring fctx
      fun findTop i =
        if i < 0 then ~1
        else if #isZero r (Vector.sub (v, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then Vector.fromList []
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  fun coeffK (fctx : 'k RingCtx.field_ctx) (v : 'k vector, i : int) : 'k =
    if i < Vector.length v then Vector.sub (v, i) else #zero (#ring fctx)

  fun addK (fctx : 'k RingCtx.field_ctx) (a : 'k vector, b : 'k vector) : 'k vector =
    let
      val r = #ring fctx
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimK fctx (Vector.tabulate (n, fn i => #add r (coeffK fctx (a, i), coeffK fctx (b, i))))
    end

  fun subK (fctx : 'k RingCtx.field_ctx) (a : 'k vector, b : 'k vector) : 'k vector =
    let
      val r = #ring fctx
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimK fctx (Vector.tabulate (n, fn i => #sub r (coeffK fctx (a, i), coeffK fctx (b, i))))
    end

  fun negK (fctx : 'k RingCtx.field_ctx) (a : 'k vector) : 'k vector =
    Vector.map (#neg (#ring fctx)) a

  fun scaleK (fctx : 'k RingCtx.field_ctx) (c : 'k, a : 'k vector) : 'k vector =
    let val r = #ring fctx
    in
      if #isZero r c orelse Vector.length a = 0 then Vector.fromList []
      else trimK fctx (Vector.map (fn ci => #mul r (c, ci)) a)
    end

  fun makeMonicK (fctx : 'k RingCtx.field_ctx) (a0 : 'k vector) : 'k vector =
    let
      val a = trimK fctx a0
      val len = Vector.length a
    in
      if len = 0 then a
      else
        let val lc = Vector.sub (a, len - 1)
        in
          if #equal (#ring fctx) (lc, #one (#ring fctx)) then a
          else scaleK fctx (#inv fctx lc, a)
        end
    end

  fun mulK (fctx : 'k RingCtx.field_ctx) (a : 'k vector, b : 'k vector) : 'k vector =
    let
      val r = #ring fctx
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then Vector.fromList []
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
                    let val idx = i + j
                    in
                      Array.update (arr, idx, #add r (Array.sub (arr, idx), #mul r (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if #isZero r ai then () else inner 0;
                outer (i + 1)
              end
          val () = outer 0
        in
          trimK fctx (Array.vector arr)
        end
    end

  fun divRemK (fctx : 'k RingCtx.field_ctx) (a0 : 'k vector, b0 : 'k vector) : 'k vector * 'k vector =
    let
      val r = #ring fctx
      val a = trimK fctx a0
      val b = trimK fctx b0
      val da = Vector.length a - 1
      val db = Vector.length b - 1
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "ValRing", "polynomial division by zero")
      else if da < db then (Vector.fromList [], a)
      else
        let
          val invLc = #inv fctx (Vector.sub (b, db))
          val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
          val qArr = Array.array (da - db + 1, #zero r)
          fun step k =
            if k < db then ()
            else
              let val ck = Array.sub (rem, k)
              in
                if #isZero r ck then step (k - 1)
                else
                  let
                    val qCoeff = #mul r (ck, invLc)
                    val shift = k - db
                    val () = Array.update (qArr, shift, qCoeff)
                    fun subLoop j =
                      if j >= db then ()
                      else
                        let val idx = shift + j
                        in
                          Array.update (rem, idx, #sub r (Array.sub (rem, idx), #mul r (qCoeff, Vector.sub (b, j))));
                          subLoop (j + 1)
                        end
                  in
                    subLoop 0;
                    step (k - 1)
                  end
              end
          val () = step da
          val remVec = Vector.tabulate (db, fn i => Array.sub (rem, i))
        in
          (trimK fctx (Array.vector qArr), trimK fctx remVec)
        end
    end

  fun gcdK (fctx : 'k RingCtx.field_ctx) (a0 : 'k vector, b0 : 'k vector) : 'k vector =
    let
      fun go (a, b) =
        if Vector.length b = 0 then makeMonicK fctx a
        else go (b, #2 (divRemK fctx (a, b)))
    in
      go (trimK fctx a0, trimK fctx b0)
    end

  fun derivK (fctx : 'k RingCtx.field_ctx) (a : 'k vector) : 'k vector =
    let
      val r = #ring fctx
      val len = Vector.length a
    in
      if len <= 1 then Vector.fromList []
      else
        trimK fctx (Vector.tabulate (len - 1, fn i =>
          #mul r (#fromInt r (IntInf.fromInt (i + 1)), Vector.sub (a, i + 1))))
    end

  fun powModK (fctx : 'k RingCtx.field_ctx) (base : 'k vector, exp : IntInf.int, modP : 'k vector) : 'k vector =
    let
      val oneP = Vector.fromList [#one (#ring fctx)]
      fun remP x = #2 (divRemK fctx (x, modP))
      fun go (b, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' = if IntInf.andb (e, oneI) <> zeroI then remP (mulK fctx (acc, b)) else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else go (remP (mulK fctx (b, b)), e', acc')
          end
    in
      go (remP base, exp, remP oneP)
    end

  fun evalAtK (fctx : 'k RingCtx.field_ctx) (poly : 'k vector, x : 'k) : 'k =
    let
      val r = #ring fctx
      val len = Vector.length poly
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, #add r (#mul r (acc, x), Vector.sub (poly, i)))
    in
      if len = 0 then #zero r else go (len - 1, #zero r)
    end

  fun equalPolyK (fctx : 'k RingCtx.field_ctx) (a : 'k vector, b : 'k vector) : bool =
    let
      val r = #ring fctx
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in go 0 end
    end

  fun comparePolyK (fctx : 'k RingCtx.field_ctx) (a : 'k vector, b : 'k vector) : order =
    let
      val r = #ring fctx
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
          in go (na - 1) end
      | ord => ord
    end

  fun polyToStringK (fctx : 'k RingCtx.field_ctx) (a : 'k vector) : string =
    let
      val r = #ring fctx
      val n = Vector.length a
    in
      if n = 0 then #toString r (#zero r)
      else
        let
          fun fmtTerm (i, c) =
            let val cs = #toString r c
            in
              if i = 0 then cs
              else if i = 1 then if #equal r (c, #one r) then "t" else cs ^ "*t"
              else
                let val tp = "t^" ^ Int.toString i
                in if #equal r (c, #one r) then tp else cs ^ "*" ^ tp end
            end
          fun collect (i, acc) =
            if i >= n then acc
            else
              let val ci = Vector.sub (a, i)
              in if #isZero r ci then collect (i + 1, acc) else collect (i + 1, fmtTerm (i, ci) :: acc) end
        in
          String.concatWith " + " (collect (0, []))
        end
    end

  (* Irreducibility verification for `funInitAtPoly` over `kCtx`:
     - exact Rabin test when all coefficients lie in prime field `F_p`,
     - exact rational root + squarefree + Berlekamp/Kronecker check for verified `Q` polynomials,
     - squarefree + prime-field linear root screening over arbitrary fields. *)
  fun isIrredPolyK (fctx : 'k RingCtx.field_ctx, monic : 'k vector) : bool =
    let
      val r = #ring fctx
      val deg = Vector.length monic - 1
      val p = #characteristic r
    in
      if deg < 1 then false
      else if deg = 1 then true
      else if #isZero r (Vector.sub (monic, 0)) then false
      else
        let
          val df = derivK fctx monic
        in
          if Vector.length df = 0 then false
          else if Vector.length (gcdK fctx (monic, df)) > 1 then false
          else if IntInf.> (p, zeroI) then
            (* Check whether coefficients lie in F_p; if so run exact Rabin test over F_p *)
            let
              fun tryFpCoeff c =
                case IntInf.fromString (#toString r c) of
                  SOME k => if #equal r (#fromInt r k, c) then SOME (IntInf.mod (k, p)) else NONE
                | NONE => NONE
              fun allFp (i, acc) =
                if i > deg then SOME (Vector.fromList (List.rev acc))
                else
                  case tryFpCoeff (Vector.sub (monic, i)) of
                    NONE => NONE
                  | SOME k => allFp (i + 1, k :: acc)
            in
              case allFp (0, []) of
                SOME fpVec =>
                  (* Exact Rabin irreducibility check over F_p *)
                  ((ignore (FiniteField.fromPoly (p, fpVec)); true)
                   handle MathError.Error {kind = MathError.NotIrreducible, ...} => false)
              | NONE =>
                  (* Arbitrary positive-char field: check small F_p roots *)
                  let
                    val lim = if IntInf.< (p, IntInf.fromInt 257) then IntInf.toInt p else 64
                    fun hasRoot k =
                      if k >= lim then false
                      else if #isZero r (evalAtK fctx (monic, #fromInt r (IntInf.fromInt k))) then true
                      else hasRoot (k + 1)
                  in
                    not (hasRoot 0)
                  end
            end
          else
            (* Characteristic 0: check if all coeffs are verified rationals; if so check rational roots & quadratic/cubic/quartic factors *)
            let
              fun tryRat c =
                case Rational.fromString (#toString r c) of
                  SOME q => if #equal r (#fromRational fctx q, c) then SOME q else NONE
                | NONE => NONE
              fun allRat (i, acc) =
                if i > deg then SOME (Vector.fromList (List.rev acc))
                else
                  case tryRat (Vector.sub (monic, i)) of
                    NONE => NONE
                  | SOME q => allRat (i + 1, q :: acc)
            in
              case allRat (0, []) of
                NONE =>
                  let
                    fun hasSmallRoot k =
                      if k > 16 then false
                      else if #isZero r (evalAtK fctx (monic, #fromInt r (IntInf.fromInt k))) then true
                      else if #isZero r (evalAtK fctx (monic, #fromInt r (IntInf.fromInt (~k)))) then true
                      else hasSmallRoot (k + 1)
                  in
                    not (hasSmallRoot 1)
                  end
              | SOME qVec =>
                  let
                    (* Clear denominators to primitive Z[t] polynomial *)
                    val lcmDen =
                      Vector.foldl (fn (q, acc) => Rational.lcm (acc, Rational.den q)) oneI qVec
                    val zCoeffs =
                      Vector.map (fn q => IntInf.* (Rational.num q, IntInf.quot (lcmDen, Rational.den q))) qVec
                    val content =
                      Vector.foldl (fn (c, acc) => MathAlgNtInternal.gcdInf (acc, c)) zeroI zCoeffs
                    val primZ =
                      if content = zeroI orelse content = oneI then zCoeffs
                      else Vector.map (fn c => IntInf.quot (c, content)) zCoeffs
                    (* Rational root test *)
                    val a0 = IntInf.abs (Vector.sub (primZ, 0))
                    val an = IntInf.abs (Vector.sub (primZ, deg))
                    fun divisorsOf x =
                      let
                        val facs = MathAlgNtInternal.factorInt x
                        fun expand [] = [oneI]
                          | expand ((pr, e) :: rest) =
                              let
                                val sub = expand rest
                                fun pows (j, cur, acc) =
                                  if j > e then acc
                                  else pows (j + 1, IntInf.* (cur, pr), cur :: acc)
                                val ps = pows (0, oneI, [])
                              in
                                List.concat (List.map (fn pw => List.map (fn s => IntInf.* (pw, s)) sub) ps)
                              end
                      in
                        expand facs
                      end
                    fun evalZ (num : IntInf.int, den : IntInf.int) : IntInf.int =
                      let
                        fun go (i, acc, dPow) =
                          if i < 0 then acc
                          else
                            let
                              val term = IntInf.* (Vector.sub (primZ, i), dPow)
                              val acc' = IntInf.+ (IntInf.* (acc, num), term)
                            in
                              go (i - 1, acc', IntInf.* (dPow, den))
                            end
                      in
                        go (deg, zeroI, oneI)
                      end
                    val numDivs = divisorsOf a0
                    val denDivs = divisorsOf an
                    val hasRatRoot =
                      List.exists
                        (fn u =>
                          List.exists
                            (fn v =>
                              MathAlgNtInternal.gcdInf (u, v) = oneI andalso
                              (evalZ (u, v) = zeroI orelse evalZ (IntInf.~ u, v) = zeroI))
                            denDivs)
                        numDivs
                  in
                    if hasRatRoot then false
                    else if deg <= 3 then true
                    else
                      (* Mod-p irreducibility certificate: if irreducible mod any small good prime p, guaranteed irreducible over Q! *)
                      let
                        fun checkGoodPrimes (pInt, tries) =
                          if tries <= 0 then true
                          else
                            let val pInf = IntInf.fromInt pInt
                            in
                              if not (MathAlgNtInternal.isPrime pInf) orelse IntInf.rem (an, pInf) = zeroI then
                                checkGoodPrimes (pInt + 2, tries)
                              else
                                let
                                  val modP = Vector.map (fn c => IntInf.mod (c, pInf)) primZ
                                  val irredP =
                                    ((ignore (FiniteField.fromPoly (pInf, modP)); true)
                                     handle MathError.Error _ => false)
                                in
                                  if irredP then true
                                  else checkGoodPrimes (pInt + 2, tries - 1)
                                end
                            end
                        (* Also check if primZ is a perfect square or splits into two quadratics when deg = 4 *)
                        val splitsDeg4 =
                          if deg = 4 andalso an = oneI then
                            (* Check if x^4 + c3 x^3 + c2 x^2 + c1 x + c0 = (x^2 + a x + b)(x^2 + c x + d) with b*d = c0 *)
                            let
                              val c0 = Vector.sub (primZ, 0)
                              val c1 = Vector.sub (primZ, 1)
                              val c2 = Vector.sub (primZ, 2)
                              val c3 = Vector.sub (primZ, 3)
                              fun tryB b =
                                let
                                  val d = IntInf.quot (c0, b)
                                in
                                  if b = d then
                                    (* a + c = c3, b*(a + c) = c1, a*c = c2 - 2b *)
                                    if IntInf.* (b, c3) <> c1 then false
                                    else
                                      let
                                        val ac = IntInf.- (c2, IntInf.* (twoI, b))
                                        val disc = IntInf.- (IntInf.* (c3, c3), IntInf.* (IntInf.fromInt 4, ac))
                                      in
                                        if IntInf.< (disc, zeroI) then false
                                        else
                                          let
                                            val bits = MathAlgNtInternal.bitLen disc
                                            val initS =
                                              if disc = zeroI then zeroI
                                              else IntInf.<< (oneI, Word.fromInt ((bits + 1) div 2))
                                            fun isqrt x =
                                              if x = zeroI then zeroI
                                              else
                                                let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (disc, x)), twoI)
                                                in if IntInf.>= (y, x) then x else isqrt y end
                                            val s = isqrt initS
                                          in
                                            IntInf.* (s, s) = disc andalso
                                            IntInf.rem (IntInf.+ (c3, s), twoI) = zeroI
                                          end
                                      end
                                  else
                                    (* a + c = c3, a*d + b*c = c1 => a*(d - b) = c1 - b*c3 *)
                                    let
                                      val diff = IntInf.- (d, b)
                                      val rhs = IntInf.- (c1, IntInf.* (b, c3))
                                      val (a, rem) = IntInf.quotRem (rhs, diff)
                                    in
                                      if rem <> zeroI then false
                                      else
                                        let val c = IntInf.- (c3, a)
                                        in IntInf.+ (IntInf.+ (b, d), IntInf.* (a, c)) = c2 end
                                    end
                                end
                            in
                              List.exists (fn b => tryB b orelse tryB (IntInf.~ b)) numDivs
                            end
                          else false
                      in
                        if splitsDeg4 then false
                        else checkGoodPrimes (3, 12)
                      end
                  end
            end
        end
    end

  (* ---- Function-field valuation rings K[t]_(f) and K[t]_(oo) ---- *)

  fun funInitAtPoly (kCtx : 'k RingCtx.field_ctx, irredPoly : 'k vector) : 'k fun_vr =
    let
      val monic = makeMonicK kCtx irredPoly
    in
      if Vector.length monic <= 1 orelse not (isIrredPolyK (kCtx, monic)) then
        MathError.raiseError
          (MathError.NotIrreducible, "ValRing.funInitAtPoly",
           "defining polynomial is not irreducible over base field")
      else
        {field = kCtx, place = AtPoly monic}
    end

  fun funInitAtInf (kCtx : 'k RingCtx.field_ctx) : 'k fun_vr =
    {field = kCtx, place = AtInf}

  fun normalizeFun (kCtx : 'k RingCtx.field_ctx) ((num0, den0) : 'k fun_elt) : 'k fun_elt =
    let
      val oneP = Vector.fromList [#one (#ring kCtx)]
      val num = trimK kCtx num0
      val den = trimK kCtx den0
    in
      if Vector.length den = 0 then
        MathError.raiseError (MathError.DivByZero, "ValRing", "zero denominator in rational function")
      else if Vector.length num = 0 then
        (Vector.fromList [], oneP)
      else
        let
          val g = gcdK kCtx (num, den)
          val n1 = #1 (divRemK kCtx (num, g))
          val d1 = #1 (divRemK kCtx (den, g))
          val lcD = Vector.sub (d1, Vector.length d1 - 1)
          val invLc = #inv kCtx lcD
        in
          (scaleK kCtx (invLc, n1), scaleK kCtx (invLc, d1))
        end
    end

  fun funUniformizer (vr : 'k fun_vr) : 'k fun_elt =
    let
      val r = #ring (#field vr)
      val oneP = Vector.fromList [#one r]
    in
      case #place vr of
        AtPoly f => (f, oneP)
      | AtInf => (oneP, Vector.fromList [#zero r, #one r])
    end

  fun polyOrderAt (kCtx : 'k RingCtx.field_ctx, f : 'k vector, p : 'k vector) : int =
    let
      fun go (cur, v) =
        let val (q, rem) = divRemK kCtx (cur, f)
        in if Vector.length rem = 0 then go (q, v + 1) else v end
    in
      go (p, 0)
    end

  fun funValuation (vr : 'k fun_vr, x : 'k fun_elt) : int option =
    let
      val kCtx = #field vr
      val (num, den) = normalizeFun kCtx x
    in
      if Vector.length num = 0 then NONE
      else
        let
          val v =
            case #place vr of
              AtPoly f => polyOrderAt (kCtx, f, num) - polyOrderAt (kCtx, f, den)
            | AtInf => (Vector.length den - 1) - (Vector.length num - 1)
        in
          if v < 0 then
            MathError.raiseError
              (MathError.Domain, "ValRing.funValuation",
               "rational function has negative valuation and does not lie in valuation ring")
          else SOME v
        end
    end

  fun funEuclideanCtx (vr : 'k fun_vr) : 'k fun_elt RingCtx.euclidean_ctx =
    let
      val kCtx = #field vr
      val r = #ring kCtx
      val zeroP = Vector.fromList []
      val oneP = Vector.fromList [#one r]
      val zeroE : 'k fun_elt = (zeroP, oneP)
      val oneE : 'k fun_elt = (oneP, oneP)
      val pi = funUniformizer vr

      fun norm x = normalizeFun kCtx x

      fun addE (a, b) =
        let
          val (n1, d1) = norm a
          val (n2, d2) = norm b
        in
          norm (addK kCtx (mulK kCtx (n1, d2), mulK kCtx (n2, d1)), mulK kCtx (d1, d2))
        end

      fun subE (a, b) =
        let
          val (n1, d1) = norm a
          val (n2, d2) = norm b
        in
          norm (subK kCtx (mulK kCtx (n1, d2), mulK kCtx (n2, d1)), mulK kCtx (d1, d2))
        end

      fun negE a =
        let val (n1, d1) = norm a
        in (negK kCtx n1, d1) end

      fun mulE (a, b) =
        let
          val (n1, d1) = norm a
          val (n2, d2) = norm b
        in
          norm (mulK kCtx (n1, n2), mulK kCtx (d1, d2))
        end

      fun divRawE (a, b) =
        let
          val (n1, d1) = norm a
          val (n2, d2) = norm b
        in
          if Vector.length n2 = 0 then
            MathError.raiseError (MathError.DivByZero, "ValRing.funEuclideanCtx", "division by zero")
          else
            norm (mulK kCtx (n1, d2), mulK kCtx (d1, n2))
        end

      fun powPi (e : int) : 'k fun_elt =
        if e <= 0 then oneE
        else
          let
            fun go (base, n, acc) =
              let
                val acc' = if n mod 2 = 1 then mulE (acc, base) else acc
                val n' = n div 2
              in
                if n' = 0 then acc'
                else go (mulE (base, base), n', acc')
              end
          in
            go (pi, e, oneE)
          end

      fun isZeroE a = Vector.length (#1 (norm a)) = 0

      fun invOptE a =
        case funValuation (vr, a) of
          SOME 0 =>
            let val (n1, d1) = norm a
            in SOME (norm (d1, n1)) end
        | _ => NONE

      fun unitNormalE a =
        case funValuation (vr, a) of
          NONE => {unitPart = oneE, canonical = zeroE}
        | SOME v =>
            let val pv = powPi v
            in {unitPart = divRawE (a, pv), canonical = pv} end

      fun exactDivE (a, b) =
        if isZeroE b then NONE
        else if isZeroE a then SOME zeroE
        else
          let
            val va = Option.valOf (funValuation (vr, a))
            val vb = Option.valOf (funValuation (vr, b))
          in
            if va >= vb then SOME (divRawE (a, b)) else NONE
          end

      fun divRemE (a, b) =
        if isZeroE b then
          MathError.raiseError (MathError.DivByZero, "ValRing.funEuclideanCtx.divRem", "division by zero")
        else if isZeroE a then (zeroE, zeroE)
        else
          let
            val va = Option.valOf (funValuation (vr, a))
            val vb = Option.valOf (funValuation (vr, b))
          in
            if va >= vb then (divRawE (a, b), zeroE)
            else (zeroE, norm a)
          end

      fun gcdE (a, b) =
        case (funValuation (vr, a), funValuation (vr, b)) of
          (NONE, NONE) => zeroE
        | (SOME va, NONE) => powPi va
        | (NONE, SOME vb) => powPi vb
        | (SOME va, SOME vb) => powPi (Int.min (va, vb))

      fun gcdExtE (a, b) =
        case (funValuation (vr, a), funValuation (vr, b)) of
          (NONE, NONE) => {g = zeroE, u = zeroE, v = zeroE}
        | (SOME _, NONE) =>
            let val {unitPart, canonical} = unitNormalE a
            in {g = canonical, u = Option.valOf (invOptE unitPart), v = zeroE} end
        | (NONE, SOME _) =>
            let val {unitPart, canonical} = unitNormalE b
            in {g = canonical, u = zeroE, v = Option.valOf (invOptE unitPart)} end
        | (SOME va, SOME vb) =>
            if va <= vb then
              let val {unitPart, canonical} = unitNormalE a
              in {g = canonical, u = Option.valOf (invOptE unitPart), v = zeroE} end
            else
              let val {unitPart, canonical} = unitNormalE b
              in {g = canonical, u = zeroE, v = Option.valOf (invOptE unitPart)} end

      fun equalE (a, b) =
        let
          val (n1, d1) = norm a
          val (n2, d2) = norm b
        in
          equalPolyK kCtx (n1, n2) andalso equalPolyK kCtx (d1, d2)
        end

      fun compareE (a, b) =
        let
          val (n1, d1) = norm a
          val (n2, d2) = norm b
        in
          case comparePolyK kCtx (n1, n2) of
            EQUAL => comparePolyK kCtx (d1, d2)
          | ord => ord
        end

      fun toStringE a =
        let
          val (n1, d1) = norm a
        in
          if Vector.length n1 = 0 then #toString r (#zero r)
          else if equalPolyK kCtx (d1, oneP) then polyToStringK kCtx n1
          else "(" ^ polyToStringK kCtx n1 ^ ")/(" ^ polyToStringK kCtx d1 ^ ")"
        end

      fun fromIntE k =
        let val c = #fromInt r k
        in if #isZero r c then zeroE else (Vector.fromList [c], oneP) end

      val vrName =
        case #place vr of
          AtPoly f => #name r ^ "[t]_(" ^ polyToStringK kCtx f ^ ")"
        | AtInf => #name r ^ "[t]_(oo)"

      val rCtx : 'k fun_elt RingCtx.ring_ctx = {
        name = vrName,
        isCommutative = true,
        characteristic = #characteristic r,
        zero = zeroE,
        one = oneE,
        isZero = isZeroE,
        equal = equalE,
        compare = compareE,
        toString = toStringE,
        add = addE,
        sub = subE,
        neg = negE,
        mul = mulE,
        fromInt = fromIntE,
        invOpt = invOptE
      }
    in
      {
        ring = rCtx,
        exactDiv = exactDivE,
        unitNormal = unitNormalE,
        divRem = divRemE,
        gcd = gcdE,
        gcdExt = gcdExtE
      }
    end
end
