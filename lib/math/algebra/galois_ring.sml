(* Finite Galois rings `GR(p^k, r) = (Z/p^k Z)[t]/(f(t))` with Hensel-lifted
   Conway/Teichmuller defining polynomials, Newton inversion, exact Teichmuller
   lifts, Hensel-lifted Frobenius automorphisms, trace, and norm. *)

structure GaloisRing :> GALOIS_RING =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  type elt = IntInf.int vector

  type ring = {
    p : IntInf.int,
    k : int,
    pk : IntInf.int,
    deg : int,
    ord : IntInf.int,
    modPoly : IntInf.int vector,
    resField : FiniteField.field,
    frobCols : elt vector
  }

  val zeroV : elt = Vector.fromList []
  val oneV : elt = Vector.fromList [oneI]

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

  fun trimNorm (v : IntInf.int vector) : IntInf.int vector =
    let
      fun findTop i =
        if i < 0 then ~1
        else if Vector.sub (v, i) = zeroI then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then zeroV
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  fun trimMod (pk : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
    trimNorm (Vector.map (fn c => IntInf.mod (c, pk)) v)

  fun coeffAt (v : IntInf.int vector, i : int) : IntInf.int =
    if i < Vector.length v then Vector.sub (v, i) else zeroI

  fun addMod (pk : IntInf.int, a : elt, b : elt) : elt =
    let
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimNorm (Vector.tabulate (n, fn i =>
        let val s = IntInf.+ (coeffAt (a, i), coeffAt (b, i))
        in if IntInf.>= (s, pk) then IntInf.- (s, pk) else s end))
    end

  fun subMod (pk : IntInf.int, a : elt, b : elt) : elt =
    let
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimNorm (Vector.tabulate (n, fn i =>
        let val d = IntInf.- (coeffAt (a, i), coeffAt (b, i))
        in if IntInf.< (d, zeroI) then IntInf.+ (d, pk) else d end))
    end

  fun negMod (pk : IntInf.int, a : elt) : elt =
    Vector.map (fn c => if c = zeroI then zeroI else IntInf.- (pk, c)) a

  fun mulPolyMod (pk : IntInf.int, a : elt, b : elt) : elt =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then zeroV
      else
        let
          val arr = Array.array (na + nb - 1, zeroI)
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
                      Array.update (arr, idx, IntInf.+ (Array.sub (arr, idx), IntInf.* (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if ai <> zeroI then inner 0 else ();
                outer (i + 1)
              end
          val () = outer 0
          fun modAll i =
            if i >= na + nb - 1 then ()
            else (Array.update (arr, i, IntInf.mod (Array.sub (arr, i), pk)); modAll (i + 1))
          val () = modAll 0
        in
          trimNorm (Array.vector arr)
        end
    end

  (* Exact remainder modulo a MONIC polynomial `modPoly` over `Z/p^k Z`. *)
  fun remMonicMod (pk : IntInf.int, a : elt, modPoly : IntInf.int vector) : elt =
    let
      val d = Vector.length modPoly - 1
      val na = Vector.length a
    in
      if na <= d then a
      else
        let
          val rem = Array.tabulate (na, fn i => Vector.sub (a, i))
          fun step idx =
            if idx < d then ()
            else
              let
                val c = IntInf.mod (Array.sub (rem, idx), pk)
              in
                if c = zeroI then
                  (Array.update (rem, idx, zeroI); step (idx - 1))
                else
                  let
                    val shift = idx - d
                    fun subLoop j =
                      if j >= d then ()
                      else
                        let
                          val pos = shift + j
                          val v = IntInf.- (Array.sub (rem, pos), IntInf.* (c, Vector.sub (modPoly, j)))
                        in
                          Array.update (rem, pos, v);
                          subLoop (j + 1)
                        end
                  in
                    subLoop 0;
                    Array.update (rem, idx, zeroI);
                    step (idx - 1)
                  end
              end
          val () = step (na - 1)
          val out = Vector.tabulate (d, fn i => IntInf.mod (Array.sub (rem, i), pk))
        in
          trimNorm out
        end
    end

  fun mulRaw (pk : IntInf.int, modPoly : IntInf.int vector, a : elt, b : elt) : elt =
    remMonicMod (pk, mulPolyMod (pk, a, b), modPoly)

  fun invRaw (pk : IntInf.int, k : int, modPoly : IntInf.int vector, resF : FiniteField.field, a : elt) : elt option =
    let
      val a0 = FiniteField.fromCoeffs (resF, a)
    in
      if FiniteField.isZero a0 then NONE
      else
        let
          val y0 = FiniteField.toCoeffs (resF, FiniteField.inv (resF, a0))
          val twoE = Vector.fromList [IntInf.mod (twoI, pk)]
          fun newton (y, prec) =
            if prec >= k then y
            else
              let
                val ay = mulRaw (pk, modPoly, a, y)
                val factor = subMod (pk, twoE, ay)
                val y' = mulRaw (pk, modPoly, y, factor)
              in
                newton (y', prec * 2)
              end
        in
          SOME (newton (trimMod (pk, y0), 1))
        end
    end

  fun evalPolyInRing (pk : IntInf.int, modPoly : IntInf.int vector, poly : IntInf.int vector, x : elt) : elt =
    let
      val len = Vector.length poly
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Vector.sub (poly, i)
            val shifted = mulRaw (pk, modPoly, acc, x)
            val acc' = if ci = zeroI then shifted else addMod (pk, shifted, Vector.fromList [ci])
          in
            horner (i - 1, acc')
          end
    in
      if len = 0 then zeroV else horner (len - 1, zeroV)
    end

  fun polyDerivMod (pk : IntInf.int, poly : IntInf.int vector) : IntInf.int vector =
    let
      val len = Vector.length poly
    in
      if len <= 1 then zeroV
      else
        trimNorm (Vector.tabulate (len - 1, fn i =>
          IntInf.mod (IntInf.* (IntInf.fromInt (i + 1), Vector.sub (poly, i + 1)), pk)))
    end

  fun buildRing (p : IntInf.int, k : int, pk : IntInf.int, monic : IntInf.int vector, resF : FiniteField.field) : ring =
    let
      val deg = Vector.length monic - 1
      val ord = powInt (pk, deg)
      (* Compute Frobenius image w = sigma(t) via Hensel/Newton lifting of t^p mod p as root of monic(X) = 0 *)
      val w =
        if deg = 1 then
          remMonicMod (pk, Vector.fromList [zeroI, oneI], monic)
        else
          let
            val w0 =
              trimMod (pk, FiniteField.toCoeffs (resF, FiniteField.frobenius (resF, FiniteField.gen resF, 1)))
            val deriv = polyDerivMod (pk, monic)
            fun liftRoot (cur, prec) =
              if prec >= k then cur
              else
                let
                  val fv = evalPolyInRing (pk, monic, monic, cur)
                in
                  if Vector.length fv = 0 then cur
                  else
                    let
                      val dfv = evalPolyInRing (pk, monic, deriv, cur)
                      val invDf =
                        case invRaw (pk, k, monic, resF, dfv) of
                          SOME v => v
                        | NONE =>
                            MathError.raiseError
                              (MathError.Singular, "GaloisRing",
                               "non-separable modulus polynomial in Hensel lift")
                      val cur' = subMod (pk, cur, mulRaw (pk, monic, fv, invDf))
                    in
                      liftRoot (cur', prec * 2)
                    end
                end
          in
            liftRoot (w0, 1)
          end
      val cols = Array.array (deg, zeroV)
      val () = Array.update (cols, 0, oneV)
      fun fillCols j =
        if j >= deg then ()
        else
          (Array.update (cols, j, mulRaw (pk, monic, Array.sub (cols, j - 1), w));
           fillCols (j + 1))
      val () = fillCols 1
    in
      {
        p = p,
        k = k,
        pk = pk,
        deg = deg,
        ord = ord,
        modPoly = monic,
        resField = resF,
        frobCols = Array.vector cols
      }
    end

  (* ---- Public accessors and element operations ---- *)

  fun prime (r : ring) : IntInf.int = #p r
  fun precision (r : ring) : int = #k r
  fun degree (r : ring) : int = #deg r
  fun order (r : ring) : IntInf.int = #ord r
  fun modulusPoly (r : ring) : IntInf.int vector = #modPoly r
  fun residueField (r : ring) : FiniteField.field = #resField r

  fun zero (_ : ring) : elt = zeroV
  fun one (_ : ring) : elt = oneV

  fun ofInt (r : ring, n : IntInf.int) : elt =
    let val c = IntInf.mod (n, #pk r)
    in if c = zeroI then zeroV else Vector.fromList [c] end

  fun fromCoeffs (r : ring, cs : IntInf.int vector) : elt =
    remMonicMod (#pk r, trimMod (#pk r, cs), #modPoly r)

  fun toCoeffs (_ : ring, x : elt) : IntInf.int vector = x

  fun gen (r : ring) : elt =
    fromCoeffs (r, Vector.fromList [zeroI, oneI])

  fun isZero (x : elt) : bool = Vector.length x = 0

  fun reduceToResidue (r : ring, x : elt) : FiniteField.elt =
    FiniteField.fromCoeffs (#resField r, x)

  fun isUnit (r : ring, x : elt) : bool =
    not (FiniteField.isZero (reduceToResidue (r, x)))

  fun valuation (r : ring, x : elt) : int option =
    if isZero x then NONE
    else
      let
        val p = #p r
        fun valOfCoeff c =
          let
            fun go (v, acc) =
              let val (q, rem) = IntInf.quotRem (v, p)
              in if rem = zeroI then go (q, acc + 1) else acc end
          in
            go (c, 0)
          end
        val len = Vector.length x
        fun scan (i, bestOpt) =
          if i >= len then bestOpt
          else
            let val ci = Vector.sub (x, i)
            in
              if ci = zeroI then scan (i + 1, bestOpt)
              else
                let val vi = valOfCoeff ci
                in
                  case bestOpt of
                    NONE => scan (i + 1, SOME vi)
                  | SOME b => scan (i + 1, SOME (Int.min (b, vi)))
                end
            end
      in
        scan (0, NONE)
      end

  fun add (r : ring, a : elt, b : elt) : elt = addMod (#pk r, a, b)
  fun sub (r : ring, a : elt, b : elt) : elt = subMod (#pk r, a, b)
  fun neg (r : ring, a : elt) : elt = negMod (#pk r, a)
  fun mul (r : ring, a : elt, b : elt) : elt = mulRaw (#pk r, #modPoly r, a, b)

  fun invOpt (r : ring, a : elt) : elt option =
    invRaw (#pk r, #k r, #modPoly r, #resField r, a)

  fun pow (r : ring, a : elt, n : IntInf.int) : elt =
    let
      fun binPow (base, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' = if IntInf.andb (e, oneI) <> zeroI then mul (r, acc, base) else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else binPow (mul (r, base, base), e', acc')
          end
    in
      if IntInf.< (n, zeroI) then
        case invOpt (r, a) of
          NONE =>
            MathError.raiseError
              (MathError.DivByZero, "GaloisRing.pow",
               "non-unit base with negative exponent")
        | SOME invA => binPow (invA, IntInf.~ n, oneV)
      else
        binPow (a, n, oneV)
    end

  fun teichmullerLift (r : ring, y : FiniteField.elt) : elt =
    if FiniteField.isZero y then zeroV
    else
      let
        val z0 = fromCoeffs (r, FiniteField.toCoeffs (#resField r, y))
      in
        if #k r = 1 then z0
        else
          let
            val q = FiniteField.order (#resField r)
            val qm1 = IntInf.- (q, oneI)
            val qElt = ofInt (r, q)
            fun newton (z, iter) =
              if iter > #k r + 8 then z
              else
                let
                  val zqm1 = pow (r, z, qm1)
                  val zq = mul (r, zqm1, z)
                  val diff = sub (r, zq, z)
                in
                  if isZero diff then z
                  else
                    let
                      val deriv = sub (r, mul (r, qElt, zqm1), oneV)
                      val invD =
                        case invOpt (r, deriv) of
                          SOME v => v
                        | NONE =>
                            MathError.raiseError
                              (MathError.Singular, "GaloisRing.teichmullerLift",
                               "unexpected singular derivative in Teichmuller Newton lift")
                    in
                      newton (sub (r, z, mul (r, diff, invD)), iter + 1)
                    end
                end
          in
            newton (z0, 0)
          end
      end

  fun frob1 (r : ring, x : elt) : elt =
    let
      val pk = #pk r
      val deg = #deg r
      val len = Vector.length x
    in
      if len > deg then
        MathError.raiseError
          (MathError.RingMismatch, "GaloisRing.frobenius",
           "element degree exceeds Galois ring degree")
      else if len <= 1 then x
      else
        let
          val acc = Array.array (deg, zeroI)
          val cols = #frobCols r
          fun addTerm j =
            if j >= len then ()
            else
              let
                val xj = Vector.sub (x, j)
                val col = Vector.sub (cols, j)
                val clen = Vector.length col
                fun inner i =
                  if i >= clen then ()
                  else
                    (Array.update (acc, i, IntInf.+ (Array.sub (acc, i), IntInf.* (xj, Vector.sub (col, i))));
                     inner (i + 1))
              in
                if xj <> zeroI then inner 0 else ();
                addTerm (j + 1)
              end
          val () = addTerm 0
          fun modAll i =
            if i >= deg then ()
            else (Array.update (acc, i, IntInf.mod (Array.sub (acc, i), pk)); modAll (i + 1))
          val () = modAll 0
        in
          trimNorm (Array.vector acc)
        end
    end

  fun frobenius (r : ring, x : elt, e : int) : elt =
    let
      val deg = #deg r
      val () =
        if Vector.length x > deg then
          MathError.raiseError
            (MathError.RingMismatch, "GaloisRing.frobenius",
             "element degree exceeds Galois ring degree")
        else ()
      val eMod = e mod deg
      fun rep (0, cur) = cur
        | rep (m, cur) = rep (m - 1, frob1 (r, cur))
    in
      if eMod = 0 orelse Vector.length x <= 1 then x
      else rep (eMod, x)
    end

  fun trace (r : ring, x : elt) : IntInf.int =
    let
      val deg = #deg r
      fun go (j, cur, acc) =
        if j >= deg then
          if Vector.length acc = 0 then zeroI else Vector.sub (acc, 0)
        else
          go (j + 1, frob1 (r, cur), add (r, acc, cur))
    in
      go (0, x, zeroV)
    end

  fun norm (r : ring, x : elt) : IntInf.int =
    if isZero x then zeroI
    else
      let
        val deg = #deg r
        fun go (j, cur, acc) =
          if j >= deg then
            if Vector.length acc = 0 then zeroI else Vector.sub (acc, 0)
          else
            go (j + 1, frob1 (r, cur), mul (r, acc, cur))
      in
        go (0, x, oneV)
      end

  fun fromPoly (p : IntInf.int, k : int, coeffs : IntInf.int vector) : ring =
    if not (MathAlgNtInternal.isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "GaloisRing.fromPoly",
         "characteristic prime " ^ intInfToAscii p ^ " is not prime")
    else if k < 1 then
      MathError.raiseError
        (MathError.Domain, "GaloisRing.fromPoly",
         "precision exponent k must be >= 1, got " ^ Int.toString k)
    else
      let
        val pk = powInt (p, k)
        val trimmed = trimMod (pk, coeffs)
        val deg = Vector.length trimmed - 1
      in
        if deg < 1 then
          MathError.raiseError
            (MathError.NotIrreducible, "GaloisRing.fromPoly",
             "defining polynomial must have degree >= 1")
        else
          let
            val lc = Vector.sub (trimmed, deg)
            val {g, u, ...} = MathAlgNtInternal.extGcdInf (lc, pk)
          in
            if g <> oneI then
              MathError.raiseError
                (MathError.Domain, "GaloisRing.fromPoly",
                 "leading coefficient of defining polynomial must be a unit modulo p^k")
            else
              let
                val invLc = IntInf.mod (u, pk)
                val monic =
                  if lc = oneI then trimmed
                  else Vector.map (fn c => IntInf.mod (IntInf.* (c, invLc), pk)) trimmed
                val resF =
                  FiniteField.fromPoly (p, monic)
                  handle MathError.Error {kind = MathError.NotIrreducible, msg, ...} =>
                    MathError.raiseError (MathError.NotIrreducible, "GaloisRing.fromPoly", msg)
              in
                if FiniteField.degree resF <> deg then
                  MathError.raiseError
                    (MathError.NotIrreducible, "GaloisRing.fromPoly",
                     "polynomial degree drops modulo p")
                else
                  buildRing (p, k, pk, monic, resF)
              end
          end
      end

  fun init (p : IntInf.int, k : int, rDeg : int) : ring =
    if not (MathAlgNtInternal.isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "GaloisRing.init",
         "characteristic prime " ^ intInfToAscii p ^ " is not prime")
    else if k < 1 then
      MathError.raiseError
        (MathError.Domain, "GaloisRing.init",
         "precision exponent k must be >= 1, got " ^ Int.toString k)
    else if rDeg < 1 then
      MathError.raiseError
        (MathError.Domain, "GaloisRing.init",
         "degree r must be >= 1, got " ^ Int.toString rDeg)
    else
      let
        val resF = FiniteField.init (p, rDeg)
        val f0 = FiniteField.modulusPoly resF
      in
        if k = 1 then
          fromPoly (p, 1, f0)
        else
          let
            val tmpR = fromPoly (p, k, f0)
            val tau = teichmullerLift (tmpR, FiniteField.gen resF)
            (* Compute Teichmuller minimal polynomial prod_{j=0}^{rDeg-1} (X - frob^j(tau)) over Z/p^k Z *)
            fun collectConj (j, cur, acc) =
              if j >= rDeg then List.rev acc
              else collectConj (j + 1, frob1 (tmpR, cur), cur :: acc)
            val roots = collectConj (0, tau, [])
            fun mulLinear (rt : elt, poly : elt list) : elt list =
              let
                val negRt = neg (tmpR, rt)
                fun go (prev, []) = [prev]
                  | go (prev, c :: cs) = add (tmpR, prev, mul (tmpR, negRt, c)) :: go (c, cs)
              in
                go (zeroV, poly)
              end
            val polyInTmp = List.foldl mulLinear [oneV] roots
            val liftedPoly =
              Vector.fromList
                (List.map (fn c => if Vector.length c = 0 then zeroI else Vector.sub (c, 0)) polyInTmp)
          in
            fromPoly (p, k, liftedPoly)
          end
      end

  fun toString (_ : ring, varName : string, x : elt) : string =
    if isZero x then "0"
    else
      let
        val vName = if String.size varName = 0 then "t" else varName
        val len = Vector.length x
        fun fmtTerm (i, c) =
          let val cs = intInfToAscii c
          in
            if i = 0 then cs
            else if i = 1 then
              if c = oneI then vName else cs ^ "*" ^ vName
            else
              let val xp = vName ^ "^" ^ Int.toString i
              in if c = oneI then xp else cs ^ "*" ^ xp end
          end
        fun collect (i, acc) =
          if i >= len then acc
          else
            let val ci = Vector.sub (x, i)
            in
              if ci = zeroI then collect (i + 1, acc)
              else collect (i + 1, fmtTerm (i, ci) :: acc)
            end
      in
        String.concatWith " + " (collect (0, []))
      end

  fun compareElt (a : elt, b : elt) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i < 0 then EQUAL
              else
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i - 1)
                | ord => ord
          in
            go (na - 1)
          end
      | ord => ord
    end

  fun ringCtx (r : ring) : elt RingCtx.ring_ctx = {
    name = "GR(" ^ intInfToAscii (#p r) ^ "^" ^ Int.toString (#k r) ^ ", " ^ Int.toString (#deg r) ^ ")",
    isCommutative = true,
    characteristic = #pk r,
    zero = zero r,
    one = one r,
    isZero = isZero,
    equal = fn (a, b) => a = b,
    compare = compareElt,
    toString = fn x => toString (r, "t", x),
    add = fn (a, b) => add (r, a, b),
    sub = fn (a, b) => sub (r, a, b),
    neg = fn a => neg (r, a),
    mul = fn (a, b) => mul (r, a, b),
    fromInt = fn n => ofInt (r, n),
    invOpt = fn a => invOpt (r, a)
  }
end
