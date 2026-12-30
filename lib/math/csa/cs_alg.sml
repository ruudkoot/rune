(* Central simple, cyclic, and quaternion algebras over number fields:
   cyclic and quaternion construction, Grunwald-Wang construction from local
   Hasse invariants, Round-2/Friedrichs maximal orders, local Hasse invariants
   and Schur index, Albert-Brauer-Hasse-Noether splitting, Skolem-Noether
   conjugation, Eichler orders, residue matrix reductions (`modPr*`), and
   lattice/order transporter arithmetic (`lat*`).

   Implements: CS_ALG *)

structure CsAlg :> CS_ALG =
struct
  (* ---- Types ---- *)

  datatype elt = Elt of Nf.elt PolyCtx.poly vector

  datatype lattice = Lat of {hnf : IntMat.t, denom : IntInf.int}

  datatype place =
      FinitePlace of Nf.prime_ideal
    | RealPlace of int

  type modpr = {
    pr : Nf.prime_ideal,
    kModPr : Nf.modpr,
    ff : FiniteField.field,
    isoFromStd : FiniteField.morphism,
    d : int,
    dimQ : int,
    (* Basis of O_A / pr*O_A over F_q: indices in O_A or lifts in O_A *)
    fqBasisLifts : elt vector,
    (* F_p-map from O_A (mod p) coords (len dimQ) to F_q^{d^2} coords (len d^2 * f) *)
    redMatFp : IntInf.int MatCtx.mat,
    (* Split isomorphism R -> M_d(F_q): images of the d^2 F_q-basis elements *)
    isoImgs : FiniteField.elt vector vector vector,
    (* Inverse map M_d(F_q) -> F_q^{d^2} coords: d^2 x d^2 matrix over F_q *)
    invIsoMat : FiniteField.elt MatCtx.mat
  }

  type quat_info = {
    a : Nf.elt,
    b : Nf.elt,
    iElt : elt,
    jElt : elt,
    kElt : elt
  }

  type t = {
    center : Nf.t,
    rnf : Rnf.t,
    relPoly : Nf.elt PolyCtx.poly,
    aut : Nf.elt PolyCtx.poly,
    autPows : Nf.elt PolyCtx.poly vector,
    bElem : Nf.elt,
    deg : int,
    nCenter : int,
    dimQ : int,
    maxOrderComputed : bool,
    basisMat : RatMat.t,
    invBasisMat : RatMat.t,
    discVal : IntInf.int,
    mulTableOA : IntMat.t vector,
    hasseFin : (Nf.prime_ideal * Rational.t) list,
    hasseInfVec : Rational.t vector,
    schurIdx : int,
    ramifiedList : place list,
    ramPrimesL : Nf.prime_ideal list,
    quatInfo : quat_info option,
    prec : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Input dimension & budget validation helpers ---- *)

  fun checkAlgBudget (oper : string, n : int, d : int) : unit =
    if n <= 0 orelse d <= 0 then
      MathError.raiseError (MathError.Domain, oper, "degree must be positive")
    else
      let
        val nInf = IntInf.fromInt n
        val dInf = IntInf.fromInt d
        val dimInf = IntInf.* (nInf, IntInf.* (dInf, dInf))
        val limInf = IntInf.fromInt (#maxMatrixDim MathBudget.default)
      in
        if IntInf.> (dimInf, limInf) then
          MathError.raiseError (MathError.Budget, oper,
            "algebra Q-dimension " ^ IntInf.toString dimInf ^
            " exceeds matrix budget " ^ IntInf.toString limInf)
        else ()
      end

  fun checkNfDim (oper : string, n : int, x : Nf.elt) : unit =
    if Vector.length (Nf.toCoords x) <> n then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "number field element degree mismatch")
    else ()

  fun checkEltDim (oper : string, alg : t, Elt vec : elt) : unit =
    let
      val d = #deg alg
      val n = #nCenter alg
    in
      if Vector.length vec <> d then
        MathError.raiseError (MathError.DimensionMismatch, oper, "element degree mismatch")
      else
        Vector.app (fn pj =>
          Vector.app (fn c =>
            if Vector.length (Nf.toCoords c) <> n then
              MathError.raiseError (MathError.DimensionMismatch, oper,
                "element center degree mismatch")
            else ()) pj) vec
    end

  fun checkLatDim (oper : string, dimQ : int, Lat {hnf, ...} : lattice) : unit =
    if IntMat.rows hnf <> dimQ orelse IntMat.cols hnf <> dimQ then
      MathError.raiseError (MathError.DimensionMismatch, oper, "lattice dimension mismatch")
    else ()

  fun checkModPr (oper : string, alg : t, mp : modpr) : unit =
    if #d mp <> #deg alg orelse #dimQ mp <> #dimQ alg then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "modpr algebra dimension mismatch")
    else ()

  (* ---- Integer, rational, and small utility helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base : IntInf.int, k : int, acc : IntInf.int) : IntInf.int =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x : IntInf.int, y : IntInf.int) : IntInf.int =
        if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  fun extGcdInf (a : IntInf.int, b : IntInf.int)
        : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let val (q, r2) = IntInf.quotRem (r0, r1) in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} =
        go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun invMod (oper : string, a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val x = modPos (a, m)
      val {g, u, ...} = extGcdInf (x, m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, oper, "element not invertible modulo modulus")
      else modPos (u, m)
    end

  fun modPowInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        fun go (base : IntInf.int, exp : IntInf.int, acc : IntInf.int) : IntInf.int =
          if exp <= zeroI then acc
          else
            let
              val acc' = if IntInf.rem (exp, twoI) = oneI then modPos (IntInf.* (acc, base), m) else acc
            in
              if exp = oneI then acc'
              else go (modPos (IntInf.* (base, base), m), IntInf.quot (exp, twoI), acc')
            end
      in
        go (modPos (b, m), e, oneI)
      end

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun lcmInt (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0
    else (Int.abs a div gcdInt (a, b)) * Int.abs b

  fun ratToFp (oper : string, p : IntInf.int, r : Rational.t) : IntInf.int =
    let
      val n = modPos (Rational.num r, p)
      val d = modPos (Rational.den r, p)
    in
      if d = zeroI then
        MathError.raiseError (MathError.DivByZero, oper, "denominator divisible by prime")
      else if d = oneI then n
      else modPos (IntInf.* (n, invMod (oper, d, p)), p)
    end

  fun mkFpFieldCtx (p : IntInf.int) : IntInf.int RingCtx.field_ctx =
    let
      val ring : IntInf.int RingCtx.ring_ctx = {
        name = "F_" ^ IntInf.toString p,
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => modPos (x, p) = zeroI,
        equal = fn (a, b) => modPos (IntInf.- (a, b), p) = zeroI,
        compare = fn (a, b) => IntInf.compare (modPos (a, p), modPos (b, p)),
        toString = IntInf.toString,
        add = fn (a, b) => modPos (IntInf.+ (a, b), p),
        sub = fn (a, b) => modPos (IntInf.- (a, b), p),
        neg = fn a => modPos (IntInf.~ a, p),
        mul = fn (a, b) => modPos (IntInf.* (a, b), p),
        fromInt = fn a => modPos (a, p),
        invOpt = fn a =>
          let val x = modPos (a, p) in
            if x = zeroI then NONE else SOME (invMod ("CsAlg.Fp", x, p))
          end
      }
    in
      {
        ring = ring,
        inv = fn a => invMod ("CsAlg.Fp.inv", a, p),
        divF = fn (a, b) => modPos (IntInf.* (a, invMod ("CsAlg.Fp.divF", b, p)), p),
        fromRational = fn r => ratToFp ("CsAlg.Fp.fromRational", p, r)
      }
    end

  fun intToNf (k : Nf.t, v : IntInf.int) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const (Rational.fromIntInf v))

  fun ratToNf (k : Nf.t, r : Rational.t) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const r)

  fun nfVal (k : Nf.t, x : Nf.elt, pr : Nf.prime_ideal) : int =
    case Nf.eltVal (k, x, pr) of
      SOME v => v
    | NONE => MathError.raiseError (MathError.Domain, "CsAlg.nfVal", "valuation of zero")

  fun findUniformizer (k : Nf.t, pr : Nf.prime_ideal) : Nf.elt =
    let
      val p = #p pr
      val pElt = intToNf (k, p)
      val gElt = #gen pr
    in
      if nfVal (k, gElt, pr) = 1 then gElt
      else
        let val cand = Nf.eltAdd (k, pElt, gElt) in
          if nfVal (k, cand, pr) = 1 then cand
          else
            let
              val (_, twoB) = Ideal.twoElt (k, Ideal.fromPrime (k, pr))
            in
              if nfVal (k, twoB, pr) = 1 then twoB
              else Nf.eltAdd (k, pElt, twoB)
            end
        end
    end

  fun isSamePrime (k : Nf.t, p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : bool =
    #p p1 = #p p2 andalso #e p1 = #e p2 andalso #f p1 = #f p2 andalso
    Ideal.fromPrime (k, p1) = Ideal.fromPrime (k, p2)

  fun cmpPrime (k : Nf.t, p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : order =
    case IntInf.compare (#p p1, #p p2) of
      EQUAL =>
        (case Int.compare (#f p1, #f p2) of
           EQUAL =>
             (case Int.compare (#e p1, #e p2) of
                EQUAL =>
                  let
                    val (h1, _) = Ideal.toMatrix (Ideal.fromPrime (k, p1))
                    val (h2, _) = Ideal.toMatrix (Ideal.fromPrime (k, p2))
                    val n = IntMat.rows h1
                    fun cmpEntries (i, j) =
                      if i >= n then EQUAL
                      else if j >= n then cmpEntries (i + 1, 0)
                      else
                        case IntInf.compare (IntMat.sub (h1, i, j), IntMat.sub (h2, i, j)) of
                          EQUAL => cmpEntries (i, j + 1)
                        | ord => ord
                  in
                    cmpEntries (0, 0)
                  end
              | ord => ord)
         | ord => ord)
    | ord => ord

  (* ---- Polynomials over K = Nf.t and cyclic algebra arithmetic ---- *)

  fun kPolyNormalize (k : Nf.t, p : Nf.elt vector) : Nf.elt PolyCtx.poly =
    PolyCtx.normalize (#ring (Nf.fieldCtx k)) p

  fun kPolyAdd (k : Nf.t, a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    PolyCtx.add (#ring (Nf.fieldCtx k)) (a, b)

  fun kPolySub (k : Nf.t, a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    PolyCtx.sub (#ring (Nf.fieldCtx k)) (a, b)

  fun kPolyMulMod (k : Nf.t, a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly,
                   modP : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    let
      val fctx = Nf.fieldCtx k
      val prod = PolyCtx.mul (#ring fctx) (a, b)
      val (_, rem) = PolyCtx.divRem fctx (prod, modP)
    in
      rem
    end

  fun kPolyRem (k : Nf.t, a : Nf.elt PolyCtx.poly, modP : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    let
      val fctx = Nf.fieldCtx k
      val (_, rem) = PolyCtx.divRem fctx (a, modP)
    in
      rem
    end

  fun kPolySubstMod (k : Nf.t, f : Nf.elt PolyCtx.poly, g : Nf.elt PolyCtx.poly,
                     modP : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    let
      val fctx = Nf.fieldCtx k
      val rCtx = #ring fctx
      val n = Vector.length f
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Vector.fromList [Vector.sub (f, i)]
            val cPoly = PolyCtx.normalize rCtx ci
            val mulAcc = kPolyMulMod (k, acc, g, modP)
          in
            go (i - 1, kPolyAdd (k, mulAcc, cPoly))
          end
    in
      go (n - 1, Vector.fromList [])
    end

  fun makeMonicKPoly (k : Nf.t, p : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    let
      val fctx = Nf.fieldCtx k
      val pNorm = kPolyNormalize (k, p)
      val deg = PolyCtx.degree pNorm
    in
      if deg < 1 then
        MathError.raiseError (MathError.Domain, "CsAlg", "relative polynomial must have degree >= 1")
      else
        let
          val lc = Vector.sub (pNorm, deg)
          val lcInv = #inv fctx lc
        in
          Vector.map (fn c => Nf.eltMul (k, c, lcInv)) pNorm
        end
    end

  fun buildAutPows (k : Nf.t, relPoly : Nf.elt PolyCtx.poly,
                    autPoly : Nf.elt PolyCtx.poly, d : int) : Nf.elt PolyCtx.poly vector =
    let
      val yPoly = kPolyRem (k, kPolyNormalize (k, Vector.fromList [Nf.zero k, Nf.one k]), relPoly)
      val arr = Array.array (d + 1, yPoly)
      val s1 = kPolyRem (k, autPoly, relPoly)
      fun fill i =
        if i > d then ()
        else
          let
            val prev = Array.sub (arr, i - 1)
            val next = if i = 1 then s1 else kPolySubstMod (k, prev, s1, relPoly)
          in
            Array.update (arr, i, next);
            fill (i + 1)
          end
    in
      fill 1;
      Vector.tabulate (d + 1, fn i => Array.sub (arr, i))
    end

  fun eltZeroRaw (d : int) : elt =
    Elt (Vector.tabulate (d, fn _ => Vector.fromList []))

  fun eltOneRaw (k : Nf.t, d : int) : elt =
    Elt (Vector.tabulate (d, fn j =>
      if j = 0 then Vector.fromList [Nf.one k] else Vector.fromList []))

  fun eltAddRaw (k : Nf.t, d : int, Elt x : elt, Elt y : elt) : elt =
    Elt (Vector.tabulate (d, fn j => kPolyAdd (k, Vector.sub (x, j), Vector.sub (y, j))))

  fun eltSubRaw (k : Nf.t, d : int, Elt x : elt, Elt y : elt) : elt =
    Elt (Vector.tabulate (d, fn j => kPolySub (k, Vector.sub (x, j), Vector.sub (y, j))))

  fun eltNegRaw (k : Nf.t, d : int, Elt x : elt) : elt =
    let val rCtx = #ring (Nf.fieldCtx k) in
      Elt (Vector.tabulate (d, fn j => PolyCtx.neg rCtx (Vector.sub (x, j))))
    end

  fun eltScaleNfRaw (k : Nf.t, d : int, c : Nf.elt, Elt x : elt) : elt =
    let val rCtx = #ring (Nf.fieldCtx k) in
      Elt (Vector.tabulate (d, fn j =>
        PolyCtx.normalize rCtx (Vector.map (fn a => Nf.eltMul (k, c, a)) (Vector.sub (x, j)))))
    end

  fun eltMulRaw (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                 bElem : Nf.elt, d : int, Elt x : elt, Elt y : elt) : elt =
    let
      val rCtx = #ring (Nf.fieldCtx k)
      val acc = Array.array (d, Vector.fromList [])
      fun addSlot (slot : int, term : Nf.elt PolyCtx.poly) : unit =
        Array.update (acc, slot, kPolyAdd (k, Array.sub (acc, slot), term))
      fun loopI i =
        if i >= d then ()
        else
          let
            val xi = Vector.sub (x, i)
          in
            if Vector.length xi = 0 then loopI (i + 1)
            else
              let
                fun loopJ j =
                  if j >= d then ()
                  else
                    let
                      val yj = Vector.sub (y, j)
                    in
                      if Vector.length yj = 0 then loopJ (j + 1)
                      else
                        let
                          val sigXi =
                            if j = 0 then xi
                            else kPolySubstMod (k, xi, Vector.sub (autPows, j), relPoly)
                          val prod = kPolyMulMod (k, sigXi, yj, relPoly)
                          val ij = i + j
                        in
                          if ij < d then addSlot (ij, prod)
                          else
                            let
                              val scaled = PolyCtx.normalize rCtx
                                (Vector.map (fn c => Nf.eltMul (k, bElem, c)) prod)
                            in
                              addSlot (ij - d, scaled)
                            end;
                          loopJ (j + 1)
                        end
                    end
              in
                loopJ 0;
                loopI (i + 1)
              end
          end
    in
      loopI 0;
      Elt (Array.vector acc)
    end

  (* Right L-linear representation of x in M_d(L):
     (M_{r, j}(x)) where x * u^j = sum_r u^r M_{r, j}(x) *)
  fun regLMatRaw (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                  bElem : Nf.elt, d : int, Elt x : elt) : Nf.elt PolyCtx.poly MatCtx.mat =
    let
      val rCtx = #ring (Nf.fieldCtx k)
    in
      Vector.tabulate (d, fn r =>
        Vector.tabulate (d, fn j =>
          if r >= j then
            let val xr = Vector.sub (x, r - j) in
              if j = 0 orelse Vector.length xr = 0 then xr
              else kPolySubstMod (k, xr, Vector.sub (autPows, j), relPoly)
            end
          else
            let
              val xr = Vector.sub (x, r - j + d)
              val sx =
                if j = 0 orelse Vector.length xr = 0 then xr
                else kPolySubstMod (k, xr, Vector.sub (autPows, j), relPoly)
            in
              PolyCtx.normalize rCtx (Vector.map (fn c => Nf.eltMul (k, bElem, c)) sx)
            end))
    end

  fun mkLFieldCtx (k : Nf.t, relPoly : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly RingCtx.field_ctx =
    let
      val fctxK = Nf.fieldCtx k
      val rCtxK = #ring fctxK
      val degL = PolyCtx.degree relPoly
      fun eqL (a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : bool =
        Vector.length (kPolySub (k, a, b)) = 0
      fun cmpL (a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : order =
        let
          val la = Vector.length a
          val lb = Vector.length b
        in
          case Int.compare (la, lb) of
            EQUAL =>
              let
                fun go i =
                  if i >= la then EQUAL
                  else
                    case #compare rCtxK (Vector.sub (a, i), Vector.sub (b, i)) of
                      EQUAL => go (i + 1)
                    | ord => ord
              in
                go 0
              end
          | ord => ord
        end
      fun invL (a : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
        let
          val aRed = kPolyRem (k, a, relPoly)
        in
          if Vector.length aRed = 0 then
            MathError.raiseError (MathError.DivByZero, "CsAlg.LField.inv", "division by zero in L")
          else
            let
              val {g, u, ...} = PolyCtx.gcdExt fctxK (aRed, relPoly)
              val gd = PolyCtx.degree g
            in
              if gd <> 0 then
                MathError.raiseError (MathError.DivByZero, "CsAlg.LField.inv", "non-invertible element in L")
              else
                let
                  val g0Inv = #inv fctxK (Vector.sub (g, 0))
                in
                  kPolyRem (k, PolyCtx.normalize rCtxK (Vector.map (fn c => Nf.eltMul (k, c, g0Inv)) u), relPoly)
                end
            end
        end
      val oneL = Vector.fromList [Nf.one k]
      val ringL : Nf.elt PolyCtx.poly RingCtx.ring_ctx = {
        name = "L",
        isCommutative = true,
        characteristic = zeroI,
        zero = Vector.fromList [],
        one = oneL,
        isZero = fn a => Vector.length a = 0,
        equal = eqL,
        compare = cmpL,
        toString = fn a => "L_elt(" ^ Int.toString degL ^ ")",
        add = fn (a, b) => kPolyAdd (k, a, b),
        sub = fn (a, b) => kPolySub (k, a, b),
        neg = fn a => PolyCtx.neg rCtxK a,
        mul = fn (a, b) => kPolyMulMod (k, a, b, relPoly),
        fromInt = fn n => PolyCtx.normalize rCtxK (Vector.fromList [intToNf (k, n)]),
        invOpt = fn a =>
          let val aRed = kPolyRem (k, a, relPoly) in
            if Vector.length aRed = 0 then NONE else SOME (invL aRed)
          end
      }
    in
      {
        ring = ringL,
        inv = invL,
        divF = fn (a, b) => kPolyMulMod (k, a, invL b, relPoly),
        fromRational = fn r => PolyCtx.normalize rCtxK (Vector.fromList [ratToNf (k, r)])
      }
    end

  fun lPolyToK (k : Nf.t, x : Nf.elt PolyCtx.poly) : Nf.elt =
    if Vector.length x = 0 then Nf.zero k else Vector.sub (x, 0)

  fun lTraceToK (k : Nf.t, autPows : Nf.elt PolyCtx.poly vector, relPoly : Nf.elt PolyCtx.poly,
                 d : int, x : Nf.elt PolyCtx.poly) : Nf.elt =
    let
      fun sumAuto (j, acc) =
        if j >= d then lPolyToK (k, acc)
        else
          let
            val sx = if j = 0 then x else kPolySubstMod (k, x, Vector.sub (autPows, j), relPoly)
          in
            sumAuto (j + 1, kPolyAdd (k, acc, sx))
          end
    in
      sumAuto (0, Vector.fromList [])
    end

  fun reducedTraceRaw (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                       d : int, Elt x : elt) : Nf.elt =
    lTraceToK (k, autPows, relPoly, d, Vector.sub (x, 0))

  fun reducedNormRaw (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                      bElem : Nf.elt, d : int, x : elt) : Nf.elt =
    let
      val lCtx = mkLFieldCtx (k, relPoly)
      val m = regLMatRaw (k, relPoly, autPows, bElem, d, x)
    in
      lPolyToK (k, MatCtx.det lCtx m)
    end

  fun reducedCharPolyRaw (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                          bElem : Nf.elt, d : int, x : elt) : Nf.elt PolyCtx.poly =
    let
      val lCtx = mkLFieldCtx (k, relPoly)
      val m = regLMatRaw (k, relPoly, autPows, bElem, d, x)
      val cpL = MatCtx.charPoly lCtx m
      val rCtxK = #ring (Nf.fieldCtx k)
    in
      PolyCtx.normalize rCtxK (Vector.map (fn c => lPolyToK (k, c)) cpL)
    end

  fun invEltRaw (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                 bElem : Nf.elt, d : int, x : elt) : elt option =
    let
      val lCtx = mkLFieldCtx (k, relPoly)
      val m = regLMatRaw (k, relPoly, autPows, bElem, d, x)
      val rhs = Vector.tabulate (d, fn i =>
        Vector.fromList [if i = 0 then Vector.fromList [Nf.one k] else Vector.fromList []])
    in
      case MatCtx.solveRightOpt lCtx (m, rhs) of
        NONE => NONE
      | SOME solMat =>
          SOME (Elt (Vector.tabulate (d, fn i => Vector.sub (Vector.sub (solMat, i), 0))))
    end

  (* ---- Natural Q-basis coordinate conversions ---- *)

  fun eltToNatCoords (k : Nf.t, d : int, n : int, Elt vec : elt) : Rational.t vector =
    let
      val dimQ = n * d * d
      val arr = Array.array (dimQ, Rational.zero)
      fun fillJ j =
        if j >= d then ()
        else
          let
            val pj = Vector.sub (vec, j)
            val lenP = Int.min (d, Vector.length pj)
            fun fillM m =
              if m >= lenP then ()
              else
                let
                  val cs = Nf.toCoords (Vector.sub (pj, m))
                  val base = (j * d + m) * n
                  fun fillR r =
                    if r >= n then ()
                    else (Array.update (arr, base + r, Vector.sub (cs, r)); fillR (r + 1))
                in
                  fillR 0;
                  fillM (m + 1)
                end
          in
            fillM 0;
            fillJ (j + 1)
          end
    in
      fillJ 0;
      Array.vector arr
    end

  fun natCoordsToElt (k : Nf.t, d : int, n : int, cs : Rational.t vector) : elt =
    let
      val rCtx = #ring (Nf.fieldCtx k)
    in
      Elt (Vector.tabulate (d, fn j =>
        PolyCtx.normalize rCtx (Vector.tabulate (d, fn m =>
          let
            val base = (j * d + m) * n
          in
            Nf.fromCoords (Vector.tabulate (n, fn r => Vector.sub (cs, base + r)))
          end))))
    end

  (* ---- Rational / Integer matrix & lattice utilities ---- *)

  fun ratMatVecMul (m : RatMat.t, v : Rational.t vector) : Rational.t vector =
    let
      val r = RatMat.rows m
      val c = RatMat.cols m
    in
      Vector.tabulate (r, fn i =>
        let
          fun loop (j, acc) =
            if j >= c then acc
            else loop (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (m, i, j), Vector.sub (v, j))))
        in
          loop (0, Rational.zero)
        end)
    end

  fun intMatVecMul (m : IntMat.t, v : IntInf.int vector) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (r, fn i =>
        let
          fun loop (j, acc) =
            if j >= c then acc
            else loop (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (m, i, j), Vector.sub (v, j))))
        in
          loop (0, zeroI)
        end)
    end

  fun ratMatFromCols (r : int, cols : Rational.t vector vector) : RatMat.t =
    let val c = Vector.length cols in
      if r = 0 then
        RatMat.transpose (RatMat.fromRows (Vector.tabulate (c, fn _ => Vector.fromList [])))
      else if c = 0 then
        RatMat.fromRows (Vector.tabulate (r, fn _ => Vector.fromList []))
      else
        RatMat.fromRows (Vector.tabulate (r, fn i =>
          Vector.tabulate (c, fn j => Vector.sub (Vector.sub (cols, j), i))))
    end

  fun matIsZeroCtx (fctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat) : bool =
    let val iz = #isZero (#ring fctx) in
      Vector.all (Vector.all iz) m
    end

  (* Solve a * X = b over fctx (right-action adapter over left-action MatCtx.inverseImage). *)
  fun inverseImageRightCtx (fctx : 'a RingCtx.field_ctx)
        (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : 'a MatCtx.mat option =
    let
      val rA = Vector.length a
      val cA = if rA = 0 then 0 else Vector.length (Vector.sub (a, 0))
      val rB = Vector.length b
      val cB = if rB = 0 then 0 else Vector.length (Vector.sub (b, 0))
      val z = #zero (#ring fctx)
    in
      if rA = 0 andalso rB = 0 then
        SOME (Vector.tabulate (cA, fn _ => Vector.tabulate (cB, fn _ => z)))
      else if cB = 0 then
        SOME (Vector.tabulate (cA, fn _ => Vector.fromList []))
      else if cA = 0 then
        if matIsZeroCtx (fctx, b) then SOME (Vector.fromList [])
        else NONE
      else
        Option.map MatCtx.transpose
          (MatCtx.inverseImage fctx (MatCtx.transpose a, MatCtx.transpose b))
    end

  (* Solve a * X = b over Q (right-action adapter over left-action RatMat.inverseImage). *)
  fun ratInverseImageRight (a : RatMat.t, b : RatMat.t) : RatMat.t option =
    Option.map RatMat.transpose (RatMat.inverseImage (RatMat.transpose a, RatMat.transpose b))

  (* Extend linearly independent columns of a to a square invertible rational matrix. *)
  fun ratSupplementCols (a : RatMat.t) : RatMat.t =
    RatMat.transpose (RatMat.supplement (RatMat.transpose a))

  (* LLL reduction on a column-basis integer matrix: returns unimodular U reducing bCols * U. *)
  fun colLll (delta : Rational.t, bCols : IntMat.t) : IntMat.t =
    IntMat.transpose (Lattice.lll {delta = delta, removeDeps = false} (IntMat.transpose bCols))

  fun normalizeLat (hnfM : IntMat.t, denom : IntInf.int) : lattice =
    let
      val r = IntMat.rows hnfM
      val c = IntMat.cols hnfM
      val g0 =
        let
          fun loop (i, j, g) =
            if g = oneI then oneI
            else if i >= r then g
            else if j >= c then loop (i + 1, 0, g)
            else loop (i, j + 1, gcdInf (g, IntMat.sub (hnfM, i, j)))
        in
          loop (0, 0, IntInf.abs denom)
        end
      val g = if g0 <= zeroI then oneI else g0
      val dOut = IntInf.quot (IntInf.abs denom, g)
      val hOut =
        if g = oneI then hnfM
        else IntMat.tabulate (r, c, fn (i, j) => IntInf.quot (IntMat.sub (hnfM, i, j), g))
    in
      Lat {hnf = hOut, denom = dOut}
    end

  fun canonicalLatFromRatMat (oper : string, dimQ : int, mat : RatMat.t) : lattice =
    let
      val (intM, denom) = RatMat.clearDenom mat
    in
      if IntMat.rows intM <> dimQ then
        MathError.raiseError (MathError.DimensionMismatch, oper, "lattice matrix row count mismatch")
      else if IntMat.cols intM < dimQ orelse IntMat.rank intM < dimQ then
        MathError.raiseError (MathError.Domain, oper, "lattice generators must have full rank")
      else
        let
          val h = IntMat.colHnf intM
        in
          if IntMat.rows h <> dimQ orelse IntMat.cols h <> dimQ then
            MathError.raiseError (MathError.Domain, oper, "lattice HNF did not produce full-rank square matrix")
          else
            normalizeLat (h, denom)
        end
    end

  (* Given left-mul tables [L_0, ..., L_{dimQ-1}] in some Q-basis and two full-rank
     lattices (H1, d1), (H2, d2) in that same Q-basis:
     left = true  => {x : x * L2 <= L1} (uses R_{v_j})
     left = false => {x : L2 * x <= L1} (uses L_{v_j}) *)
  fun computeTransporterInBasis (dimQ : int,
                                 leftMulMats : RatMat.t vector,
                                 Lat {hnf = h1, denom = d1} : lattice,
                                 Lat {hnf = h2, denom = d2} : lattice,
                                 isLeft : bool) : lattice =
    let
      val h1Rat = RatMat.fromIntMat h1
      val h1Inv =
        case RatMat.invOpt h1Rat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.transporter", "singular lattice matrix")
      (* Right-multiplication matrix R_b in the basis: col k of R_b is e_k * b = L_{e_k} * b *)
      fun mulMatOfCol (colVec : Rational.t vector) : RatMat.t =
        if not isLeft then
          (* L_v = sum_i v_i * L_i *)
          let
            val acc = Array.tabulate (dimQ, fn _ => Array.array (dimQ, Rational.zero))
            fun addBasis i =
              if i >= dimQ then ()
              else
                let val vi = Vector.sub (colVec, i) in
                  if Rational.isZero vi then addBasis (i + 1)
                  else
                    let val li = Vector.sub (leftMulMats, i) in
                      let
                        fun rr r =
                          if r >= dimQ then ()
                          else
                            let
                              val rowArr = Array.sub (acc, r)
                              fun cc c =
                                if c >= dimQ then ()
                                else (Array.update (rowArr, c, Rational.+ (Array.sub (rowArr, c),
                                        Rational.* (vi, RatMat.sub (li, r, c)))); cc (c + 1))
                            in
                              cc 0; rr (r + 1)
                            end
                      in
                        rr 0; addBasis (i + 1)
                      end
                    end
                end
          in
            addBasis 0;
            RatMat.fromRows (Vector.tabulate (dimQ, fn r => Array.vector (Array.sub (acc, r))))
          end
        else
          (* R_v: column k is L_k * v *)
          let
            val cols = Vector.tabulate (dimQ, fn k =>
              ratMatVecMul (Vector.sub (leftMulMats, k), colVec))
          in
            ratMatFromCols (dimQ, cols)
          end
      val scaleD = Rational.make (d1, d2)
      (* Incremental column HNF of [ (H1^-1 * M_j)^T ] *)
      val mList = List.tabulate (dimQ, fn j =>
        let
          val vj = Vector.tabulate (dimQ, fn r => Rational.fromIntInf (IntMat.sub (h2, r, j)))
          val mv = mulMatOfCol vj
          val prod = RatMat.scale (scaleD, RatMat.mul (h1Inv, mv))
        in
          RatMat.transpose prod
        end)
      val bigDenom = List.foldl (fn (m, acc) =>
        let val (_, d) = RatMat.clearDenom m in lcmInf (acc, d) end) oneI mList
      fun toScaledInt (m : RatMat.t) : IntMat.t =
        let val sRat = Rational.fromIntInf bigDenom in
          IntMat.tabulate (dimQ, dimQ, fn (r, c) =>
            Rational.num (Rational.* (sRat, RatMat.sub (m, r, c))))
        end
      val hLambda =
        case mList of
          [] => IntMat.identity dimQ
        | m0 :: rest =>
            let
              val hInit = IntMat.colHnf (toScaledInt m0)
            in
              List.foldl (fn (mj, hCur) =>
                let
                  val mInt = toScaledInt mj
                  val curC = IntMat.cols hCur
                  val combined = IntMat.tabulate (dimQ, curC + dimQ, fn (r, c) =>
                    if c < curC then IntMat.sub (hCur, r, c)
                    else IntMat.sub (mInt, r, c - curC))
                in
                  IntMat.colHnf combined
                end) hInit rest
            end
      val hLamTInv =
        case RatMat.invOpt (RatMat.transpose (RatMat.fromIntMat hLambda)) of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.transporter", "singular dual lattice")
      val dualMat = RatMat.scale (Rational.fromIntInf bigDenom, hLamTInv)
    in
      canonicalLatFromRatMat ("CsAlg.transporter", dimQ, dualMat)
    end

  fun latToRatMat (Lat {hnf, denom} : lattice) : RatMat.t =
    RatMat.scale (Rational.make (oneI, denom), RatMat.fromIntMat hnf)

  fun mulTablesFromRatBasis (k : Nf.t, relPoly : Nf.elt PolyCtx.poly,
                             autPows : Nf.elt PolyCtx.poly vector,
                             bElem : Nf.elt, d : int, n : int,
                             basisMat : RatMat.t) : RatMat.t vector =
    let
      val dimQ = n * d * d
      val invB =
        case RatMat.invOpt basisMat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.mulTables", "singular basis matrix")
      val bCols = Vector.tabulate (dimQ, fn j =>
        Vector.tabulate (dimQ, fn i => RatMat.sub (basisMat, i, j)))
      val bElts = Vector.map (fn v => natCoordsToElt (k, d, n, v)) bCols
    in
      Vector.tabulate (dimQ, fn i =>
        let
          val ei = Vector.sub (bElts, i)
          val cols = Vector.tabulate (dimQ, fn j =>
            let
              val prod = eltMulRaw (k, relPoly, autPows, bElem, d, ei, Vector.sub (bElts, j))
              val natP = eltToNatCoords (k, d, n, prod)
            in
              ratMatVecMul (invB, natP)
            end)
        in
          ratMatFromCols (dimQ, cols)
        end)
    end

  fun traceGramDet (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                    bElem : Nf.elt, d : int, n : int, basisMat : RatMat.t) : IntInf.int =
    let
      val dimQ = n * d * d
      val dInf = IntInf.fromInt d
      val bCols = Vector.tabulate (dimQ, fn j =>
        Vector.tabulate (dimQ, fn i => RatMat.sub (basisMat, i, j)))
      val bElts = Vector.map (fn v => natCoordsToElt (k, d, n, v)) bCols
      val gMat = RatMat.fromRows (Vector.tabulate (dimQ, fn i =>
        let val ei = Vector.sub (bElts, i) in
          Vector.tabulate (dimQ, fn j =>
            if j < i then Rational.zero
            else
              let
                val prod = eltMulRaw (k, relPoly, autPows, bElem, d, ei, Vector.sub (bElts, j))
                val trd = reducedTraceRaw (k, relPoly, autPows, d, prod)
                val trQ = Rational.* (Rational.fromIntInf dInf, Nf.eltTrace (k, trd))
              in
                trQ
              end)
        end))
      val symG = RatMat.fromRows (Vector.tabulate (dimQ, fn i =>
        Vector.tabulate (dimQ, fn j =>
          if i <= j then RatMat.sub (gMat, i, j)
          else RatMat.sub (gMat, j, i))))
      val detQ = RatMat.det symG
    in
      if Rational.den detQ <> oneI then
        MathError.raiseError (MathError.Domain, "CsAlg.disc", "non-integral order discriminant")
      else Rational.num detQ
    end

  (* ---- Local Hasse invariants ---- *)

  fun hasseRealVecRaw (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, bElem : Nf.elt,
                       d : int) : Rational.t vector =
    let
      val (r1, _) = Nf.sign k
    in
      if r1 = 0 orelse d mod 2 = 1 then
        Vector.tabulate (r1, fn _ => Rational.zero)
      else
        let
          val sturm = Nf.polSturm (k, relPoly, NONE)
          val sgnVec = Nf.eltSign (k, bElem)
          val half = Rational.make (oneI, twoI)
        in
          Vector.tabulate (r1, fn idx =>
            if Vector.sub (sturm, idx) > 0 then Rational.zero
            else if Vector.sub (sgnVec, idx) < 0 then half
            else Rational.zero)
        end
    end

  fun residueFieldFromNfModPr (k : Nf.t, pr : Nf.prime_ideal, mp : Nf.modpr) : FiniteField.field =
    let
      val p = #p pr
      val f = #f pr
    in
      if f = 1 then FiniteField.init (p, 1)
      else
        let
          val ffTmp = FiniteField.init (p, f)
          val tElt = FiniteField.fromCoeffs (ffTmp, Vector.fromList [zeroI, oneI])
          val genK = Nf.modPrLift (k, tElt, mp)
          val genFPow = Nf.eltPowModPr (k, genK, IntInf.fromInt f, mp)
          val remFF = Nf.modPr (k, genFPow, mp)
          val remCs = FiniteField.toCoeffs (ffTmp, remFF)
          val modCoeffs = Vector.tabulate (f + 1, fn i =>
            if i = f then oneI
            else
              let val ci = if i < Vector.length remCs then Vector.sub (remCs, i) else zeroI in
                modPos (IntInf.~ ci, p)
              end)
        in
          FiniteField.fromPoly (p, modCoeffs)
        end
    end

  fun hasseUnramifiedFinite (k : Nf.t, rnf : Rnf.t, relPoly : Nf.elt PolyCtx.poly,
                             autPows : Nf.elt PolyCtx.poly vector, bElem : Nf.elt,
                             d : int, pr : Nf.prime_ideal, prL : Nf.prime_ideal, fRel : int) : Rational.t =
    let
      val vb = nfVal (k, bElem, pr)
    in
      if fRel <= 1 orelse vb mod fRel = 0 then Rational.zero
      else
        let
          val absL = Rnf.absNf rnf
          val mpL = Nf.modPrInit (absL, prL)
          val p = #p pr
          val qK = powInf (p, #f pr)
          (* Pick generator of residue field O_L / prL *)
          val ffL = residueFieldFromNfModPr (absL, prL, mpL)
          val genL = Nf.modPrLift (absL, FiniteField.gen ffL, mpL)
          val genPow = Nf.eltPowModPr (absL, genL, qK, mpL)
          val targetFF = Nf.modPr (absL, genPow, mpL)
          val genRel = Rnf.basisToAlg (rnf, Rnf.eltAbsToRel (rnf, genL))
          val step = d div fRel
          fun testPower (t : int) : int =
            if t >= fRel then
              MathError.raiseError (MathError.Domain, "CsAlg.hasse",
                "failed to identify Frobenius automorphism at unramified prime")
            else if gcdInt (t, fRel) <> 1 then testPower (t + 1)
            else
              let
                val kPow = step * t
                val sigGenRel = kPolySubstMod (k, genRel, Vector.sub (autPows, kPow), relPoly)
                val sigGenAbs = Rnf.eltRelToAbs (rnf, Rnf.algToBasis (rnf, sigGenRel))
                val imgFF = Nf.modPr (absL, sigGenAbs, mpL)
              in
                if imgFF = targetFF then kPow
                else testPower (t + 1)
              end
          val kFrob = testPower 1
          val num = (kFrob * vb) mod d
          val numPos = if num < 0 then num + d else num
        in
          Rational.make (IntInf.fromInt numPos, IntInf.fromInt d)
        end
    end

  fun hasseFiniteRaw (k : Nf.t, rnf : Rnf.t, relPoly : Nf.elt PolyCtx.poly,
                      autPows : Nf.elt PolyCtx.poly vector, bElem : Nf.elt,
                      d : int, ramPrimesL : Nf.prime_ideal list,
                      pr : Nf.prime_ideal) : Rational.t =
    if d = 1 then Rational.zero
    else if d = 2 then
      let
        val c1 = if Vector.length relPoly > 1 then Vector.sub (relPoly, 1) else Nf.zero k
        val c0 = if Vector.length relPoly > 0 then Vector.sub (relPoly, 0) else Nf.zero k
        val four = intToNf (k, IntInf.fromInt 4)
        val discP = Nf.eltSub (k, Nf.eltMul (k, c1, c1), Nf.eltMul (k, four, c0))
        val sym = Nf.hilbert (k, discP, bElem, SOME pr)
      in
        if sym = ~1 then Rational.make (oneI, twoI) else Rational.zero
      end
    else
      let
        val dec = Rnf.idealPrimeDec (rnf, pr)
        val (prL, eRel, fRel) = List.hd dec
      in
        if eRel = 1 then
          hasseUnramifiedFinite (k, rnf, relPoly, autPows, bElem, d, pr, prL, fRel)
        else
          (* Ramified prime in L/K: local CRT + Hilbert reciprocity via unramified primes *)
          let
            val dInf = IntInf.fromInt d
            val bCoords = Nf.toCoords bElem
            val bDen = Vector.foldl (fn (r, acc) => lcmInf (acc, Rational.den r)) oneI bCoords
            val sPow = powInf (bDen, d)
            val b0 = Nf.eltMul (k, bElem, intToNf (k, sPow))
            val v0 = nfVal (k, b0, pr)
            val allRam =
              if List.exists (fn q => isSamePrime (k, q, pr)) ramPrimesL then ramPrimesL
              else pr :: ramPrimesL
            val congs = List.map (fn q =>
              let
                val vqD = nfVal (k, intToNf (k, dInf), q)
                val cq = 2 * vqD + 1
              in
                if isSamePrime (k, q, pr) then (q, v0 + cq, b0)
                else (q, cq, Nf.one k)
              end) allRam
            val (r1, _) = Nf.sign k
            val posSignsOpt = if r1 = 0 then NONE else SOME (Vector.tabulate (r1, fn _ => 1))
            val bPrime = Ideal.chinese (k, congs, posSignsOpt)
            val bPrimeFacs = Ideal.factor (k, Ideal.hnf (k, [bPrime]))
            val sumOthers = List.foldl (fn ((q, _), acc) =>
              if List.exists (fn rQ => isSamePrime (k, q, rQ)) allRam then acc
              else
                let
                  val decQ = Rnf.idealPrimeDec (rnf, q)
                  val (qL, _, fQ) = List.hd decQ
                  val hQ = hasseUnramifiedFinite (k, rnf, relPoly, autPows, bPrime, d, q, qL, fQ)
                in
                  Rational.+ (acc, hQ)
                end) Rational.zero bPrimeFacs
            val negSum = Rational.~ sumOthers
            val nNum = Rational.num negSum
            val nDen = Rational.den negSum
            val remNum = modPos (nNum, nDen)
          in
            Rational.make (remNum, nDen)
          end
      end

  (* ---- Round-2 / Friedrichs Maximal Order over Z ---- *)

  fun buildSublatInBasis (dimQ : int, subCols : IntInf.int vector list, p : IntInf.int) : lattice =
    let
      val pCols = List.tabulate (dimQ, fn j =>
        Vector.tabulate (dimQ, fn i => if i = j then p else zeroI))
      val allMat = IntMat.fromCols (Vector.fromList (pCols @ subCols))
      val h = IntMat.colHnf allMat
    in
      Lat {hnf = h, denom = oneI}
    end

  fun pMaximizeOrder (k : Nf.t, relPoly : Nf.elt PolyCtx.poly, autPows : Nf.elt PolyCtx.poly vector,
                      bElem : Nf.elt, d : int, n : int,
                      initBasis : RatMat.t, targetDiscAbs : IntInf.int option)
        : RatMat.t * IntInf.int =
    let
      val dimQ = n * d * d
      fun stepOrder (curBasis : RatMat.t, p : IntInf.int) : RatMat.t =
        let
          val mulMats = mulTablesFromRatBasis (k, relPoly, autPows, bElem, d, n, curBasis)
          val alFp = AssocAlg.tableInit (mulMats, SOME p)
          val radMat = AssocAlg.radical alFp
          val radRows = RatMat.rows radMat
          val radIntCols = List.tabulate (radRows, fn j =>
            Vector.tabulate (dimQ, fn i =>
              modPos (Rational.num (RatMat.sub (radMat, j, i)), p)))
          val radLat = buildSublatInBasis (dimQ, radIntCols, p)
          fun tryEnlarge (candLat : lattice) : RatMat.t option =
            let
              val candMat = latToRatMat candLat
              val idxQ = Rational.den (RatMat.det candMat)
            in
              if IntInf.> (idxQ, oneI) then
                let
                  val rawBasis = RatMat.mul (curBasis, candMat)
                  val Lat {hnf = hNew, denom = denNew} =
                    canonicalLatFromRatMat ("CsAlg.maxOrder", dimQ, rawBasis)
                in
                  SOME (RatMat.scale (Rational.make (oneI, denNew), RatMat.fromIntMat hNew))
                end
              else NONE
            end
          val oL = computeTransporterInBasis (dimQ, mulMats, radLat, radLat, true)
        in
          case tryEnlarge oL of
            SOME nb => stepOrder (nb, p)
          | NONE =>
              let val oR = computeTransporterInBasis (dimQ, mulMats, radLat, radLat, false) in
                case tryEnlarge oR of
                  SOME nb => stepOrder (nb, p)
                | NONE =>
                    let
                      val (_, simpFactors) = AssocAlg.simpleDec alFp
                      val fpCtx = mkFpFieldCtx p
                      fun tryFactors [] = curBasis
                        | tryFactors ((_, projMat) :: rest) =
                            let
                              val rowsP = RatMat.rows projMat
                              val projFp = Vector.tabulate (rowsP, fn r =>
                                Vector.tabulate (dimQ, fn c =>
                                  ratToFp ("CsAlg.maxOrder", p, RatMat.sub (projMat, r, c))))
                              val kerFp = MatCtx.rightKer fpCtx projFp
                              val kerCols =
                                if Vector.length kerFp = 0 then 0
                                else Vector.length (Vector.sub (kerFp, 0))
                              val mCols = List.tabulate (kerCols, fn j =>
                                Vector.tabulate (dimQ, fn i =>
                                  Vector.sub (Vector.sub (kerFp, i), j)))
                              val mLat = buildSublatInBasis (dimQ, mCols, p)
                              val mOL = computeTransporterInBasis (dimQ, mulMats, mLat, mLat, true)
                            in
                              case tryEnlarge mOL of
                                SOME nb => stepOrder (nb, p)
                              | NONE =>
                                  let val mOR = computeTransporterInBasis (dimQ, mulMats, mLat, mLat, false) in
                                    case tryEnlarge mOR of
                                      SOME nb => stepOrder (nb, p)
                                    | NONE => tryFactors rest
                                  end
                            end
                    in
                      tryFactors simpFactors
                    end
              end
        end
      val d0 = traceGramDet (k, relPoly, autPows, bElem, d, n, initBasis)
      val d0Abs = IntInf.abs d0
      val primesToCheck =
        case targetDiscAbs of
          SOME dMaxAbs =>
            let
              val (q, rem) = IntInf.quotRem (d0Abs, dMaxAbs)
            in
              if rem = zeroI andalso q = oneI then []
              else if rem = zeroI then
                List.map #1 (#factors (FactorInt.factorInt q))
              else
                List.map #1 (#factors (FactorInt.factorInt d0Abs))
            end
        | NONE =>
            List.map #1 (List.filter (fn (_, e) => e >= 2) (#factors (FactorInt.factorInt d0Abs)))
      val finalBasisRaw = List.foldl (fn (p, curB) =>
        case targetDiscAbs of
          SOME dMaxAbs =>
            let
              val curD = IntInf.abs (traceGramDet (k, relPoly, autPows, bElem, d, n, curB))
            in
              if IntInf.rem (curD, IntInf.* (p, p)) <> zeroI orelse curD = dMaxAbs then curB
              else stepOrder (curB, p)
            end
        | NONE => stepOrder (curB, p)) initBasis primesToCheck
      (* Canonicalize HNF of finalBasisRaw *)
      val Lat {hnf = hFinal, denom = denFinal} = canonicalLatFromRatMat ("CsAlg.maxOrder", dimQ, finalBasisRaw)
      val finalBasis = RatMat.scale (Rational.make (oneI, denFinal), RatMat.fromIntMat hFinal)
      val finalDisc = traceGramDet (k, relPoly, autPows, bElem, d, n, finalBasis)
    in
      (finalBasis, finalDisc)
    end

  fun buildStartingOrder (k : Nf.t, rnf : Rnf.t, relPoly : Nf.elt PolyCtx.poly,
                          bElem : Nf.elt, d : int, n : int) : RatMat.t =
    let
      val dimQ = n * d * d
      val absL = Rnf.absNf rnf
      val nd = n * d
      val oLBasisRel = Vector.tabulate (nd, fn t =>
        let
          val absElt = Nf.fromCoords (Vector.tabulate (nd, fn i =>
            if i = t then Rational.one else Rational.zero))
          val relElt = Rnf.eltAbsToRel (rnf, absElt)
        in
          Rnf.basisToAlg (rnf, relElt)
        end)
      val bCoords = Nf.toCoords bElem
      val bDen = Vector.foldl (fn (r, acc) => lcmInf (acc, Rational.den r)) oneI bCoords
      val sU =
        if bDen = oneI then oneI
        else
          let val facs = #factors (FactorInt.factorInt bDen) in
            List.foldl (fn ((p, e), acc) =>
              IntInf.* (acc, powInf (p, (e + d - 1) div d))) oneI facs
          end
      val cols = Vector.tabulate (dimQ, fn colIdx =>
        let
          val j = colIdx div nd
          val t = colIdx mod nd
          val sPow = powInf (sU, j)
          val omegaT = Vector.sub (oLBasisRel, t)
          val rCtx = #ring (Nf.fieldCtx k)
          val scaledOmega = PolyCtx.normalize rCtx
            (Vector.map (fn c => Nf.eltMul (k, intToNf (k, sPow), c)) omegaT)
          val elt = Elt (Vector.tabulate (d, fn slot =>
            if slot = j then scaledOmega else Vector.fromList []))
        in
          eltToNatCoords (k, d, n, elt)
        end)
      val Lat {hnf, denom} = canonicalLatFromRatMat ("CsAlg.startOrder", dimQ, ratMatFromCols (dimQ, cols))
    in
      RatMat.scale (Rational.make (oneI, denom), RatMat.fromIntMat hnf)
    end

  (* ---- Core Algebra Builder ---- *)

  fun finalizeAlg (center : Nf.t, rnf : Rnf.t, relPoly : Nf.elt PolyCtx.poly,
                   autPoly : Nf.elt PolyCtx.poly, bElem : Nf.elt,
                   maxOrder : bool, quatInfo : quat_info option, prec : int) : t =
    let
      val d = PolyCtx.degree relPoly
      val n = Nf.degree center
      val dimQ = n * d * d
      val autPows = buildAutPows (center, relPoly, autPoly, d)
      val ramPrimesL =
        if d = 1 then []
        else
          let
            val (discLIdl, _) = Rnf.disc (center, relPoly)
          in
            List.map #1 (Ideal.factor (center, discLIdl))
          end
      val candFinPrimes =
        if d = 1 then []
        else
          let
            val bFacs = Ideal.factor (center, Ideal.hnf (center, [bElem]))
            fun addUnique (pr, acc) =
              if List.exists (fn q => isSamePrime (center, q, pr)) acc then acc else pr :: acc
            val merged = List.foldl (fn ((pr, _), acc) => addUnique (pr, acc))
              ramPrimesL bFacs
          in
            List.rev merged
          end
      val hasseFinRaw = List.mapPartial (fn pr =>
        let val h = hasseFiniteRaw (center, rnf, relPoly, autPows, bElem, d, ramPrimesL, pr) in
          if Rational.isZero h then NONE else SOME (pr, h)
        end) candFinPrimes
      val hasseFin =
        let
          fun ins ((pr, h), []) = [(pr, h)]
            | ins ((pr, h), (pr2, h2) :: rest) =
                if cmpPrime (center, pr, pr2) <> GREATER then (pr, h) :: (pr2, h2) :: rest
                else (pr2, h2) :: ins ((pr, h), rest)
        in
          List.foldl ins [] hasseFinRaw
        end
      val (r1, _) = Nf.sign center
      val hasseInfVec = hasseRealVecRaw (center, relPoly, bElem, d)
      val schurIdx =
        let
          val iFin = List.foldl (fn ((_, h), acc) =>
            lcmInt (acc, IntInf.toInt (Rational.den h))) 1 hasseFin
        in
          Vector.foldl (fn (h, acc) =>
            lcmInt (acc, IntInf.toInt (Rational.den h))) iFin hasseInfVec
        end
      val ramifiedList =
        let
          fun collectReal (i, acc) =
            if i >= r1 then List.rev acc
            else if not (Rational.isZero (Vector.sub (hasseInfVec, i))) then
              collectReal (i + 1, RealPlace i :: acc)
            else collectReal (i + 1, acc)
          val reals = collectReal (0, [])
          val fins = List.map (fn (pr, _) => FinitePlace pr) hasseFin
        in
          reals @ fins
        end
      val targetDiscAbs =
        let
          val dKAbs = IntInf.abs (Nf.fieldDisc center)
          val base = IntInf.* (powInf (dKAbs, d * d), powInf (IntInf.fromInt d, dimQ))
        in
          List.foldl (fn ((pr, h), acc) =>
            let
              val mPr = IntInf.toInt (Rational.den h)
              val exp = d * d - (d * d) div mPr
              val nPr = powInf (#p pr, #f pr)
            in
              IntInf.* (acc, powInf (nPr, exp))
            end) base hasseFin
        end
      val startBasis =
        if d = 1 then RatMat.identity n
        else buildStartingOrder (center, rnf, relPoly, bElem, d, n)
      val (basisMat, discVal) =
        if not maxOrder then
          (startBasis, traceGramDet (center, relPoly, autPows, bElem, d, n, startBasis))
        else if d = 1 then
          (RatMat.identity n, Nf.fieldDisc center)
        else
          pMaximizeOrder (center, relPoly, autPows, bElem, d, n, startBasis, SOME targetDiscAbs)
      val invBasisMat =
        case RatMat.invOpt basisMat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg", "singular basis matrix")
      val mulRatOA = mulTablesFromRatBasis (center, relPoly, autPows, bElem, d, n, basisMat)
      val mulTableOA = Vector.map (fn m =>
        let val (intM, den) = RatMat.clearDenom m in
          if den <> oneI then
            MathError.raiseError (MathError.Domain, "CsAlg", "order multiplication table is not integral")
          else intM
        end) mulRatOA
    in
      {
        center = center,
        rnf = rnf,
        relPoly = relPoly,
        aut = autPoly,
        autPows = autPows,
        bElem = bElem,
        deg = d,
        nCenter = n,
        dimQ = dimQ,
        maxOrderComputed = maxOrder,
        basisMat = basisMat,
        invBasisMat = invBasisMat,
        discVal = discVal,
        mulTableOA = mulTableOA,
        hasseFin = hasseFin,
        hasseInfVec = hasseInfVec,
        schurIdx = schurIdx,
        ramifiedList = ramifiedList,
        ramPrimesL = ramPrimesL,
        quatInfo = quatInfo,
        prec = prec
      }
    end

  (* ---- Public Construction: initCyclic, initQuaternion, initFromHasse, newPrec ---- *)

  fun initCyclic {center : Nf.t, relPoly : Nf.elt PolyCtx.poly, aut : Nf.elt PolyCtx.poly,
                  b : Nf.elt, maxOrder : bool} : t =
    let
      val nCenter = Nf.degree center
      val () = Vector.app (fn c => checkNfDim ("CsAlg.initCyclic", nCenter, c)) relPoly
      val () = Vector.app (fn c => checkNfDim ("CsAlg.initCyclic", nCenter, c)) aut
      val () = checkNfDim ("CsAlg.initCyclic", nCenter, b)
      val monicRel = makeMonicKPoly (center, relPoly)
      val d = PolyCtx.degree monicRel
      val () = checkAlgBudget ("CsAlg.initCyclic", nCenter, d)
      val () =
        if b = Nf.zero center then
          MathError.raiseError (MathError.Domain, "CsAlg.initCyclic", "b must be nonzero")
        else ()
      val rnf = Rnf.init (center, monicRel)
      val autRed = kPolyRem (center, aut, monicRel)
      val () =
        if Vector.length (kPolyRem (center, kPolySubstMod (center, monicRel, autRed, monicRel), monicRel)) <> 0 then
          MathError.raiseError (MathError.Domain, "CsAlg.initCyclic", "aut is not a field automorphism of L/K")
        else ()
      val autPows = buildAutPows (center, monicRel, autRed, d)
      val yPoly = kPolyRem (center, kPolyNormalize (center, Vector.fromList [Nf.zero center, Nf.one center]), monicRel)
      val () =
        if Vector.sub (autPows, d) <> yPoly then
          MathError.raiseError (MathError.Domain, "CsAlg.initCyclic", "aut^d != identity")
        else
          let
            fun chk j =
              if j >= d then ()
              else if Vector.sub (autPows, j) = yPoly then
                MathError.raiseError (MathError.Domain, "CsAlg.initCyclic", "aut does not generate cyclic group of order d")
              else chk (j + 1)
          in
            chk 1
          end
      val quatInfo =
        if d <> 2 then NONE
        else
          let
            val c1 = if Vector.length monicRel > 1 then Vector.sub (monicRel, 1) else Nf.zero center
            val c0 = if Vector.length monicRel > 0 then Vector.sub (monicRel, 0) else Nf.zero center
            val four = intToNf (center, IntInf.fromInt 4)
            val two = intToNf (center, twoI)
            val alpha = Nf.eltSub (center, Nf.eltMul (center, c1, c1), Nf.eltMul (center, four, c0))
            val iPoly = kPolyNormalize (center, Vector.fromList [c1, two])
            val iElt = Elt (Vector.fromList [iPoly, Vector.fromList []])
            val jElt = Elt (Vector.fromList [Vector.fromList [], Vector.fromList [Nf.one center]])
            val kElt = eltMulRaw (center, monicRel, autPows, b, 2, iElt, jElt)
          in
            SOME {a = alpha, b = b, iElt = iElt, jElt = jElt, kElt = kElt}
          end
    in
      finalizeAlg (center, rnf, monicRel, autRed, b, maxOrder, quatInfo, 128)
    end

  fun initQuaternion {center : Nf.t, a : Nf.elt, b : Nf.elt, maxOrder : bool} : t =
    let
      val nCenter = Nf.degree center
      val () = checkAlgBudget ("CsAlg.initQuaternion", nCenter, 2)
      val () = checkNfDim ("CsAlg.initQuaternion", nCenter, a)
      val () = checkNfDim ("CsAlg.initQuaternion", nCenter, b)
      val z = Nf.zero center
      val o1 = Nf.one center
      val () =
        if a = z orelse b = z then
          MathError.raiseError (MathError.Domain, "CsAlg.initQuaternion", "quaternion parameters must be nonzero")
        else ()
    in
      case Nf.eltIsSquare (center, a) of
        NONE =>
          let
            val relPoly = Vector.fromList [Nf.eltSub (center, z, a), z, o1]
            val aut = Vector.fromList [z, Nf.eltSub (center, z, o1)]
            val rnf = Rnf.init (center, relPoly)
            val iElt = Elt (Vector.fromList [Vector.fromList [z, o1], Vector.fromList []])
            val jElt = Elt (Vector.fromList [Vector.fromList [], Vector.fromList [o1]])
            val kElt = Elt (Vector.fromList [Vector.fromList [], Vector.fromList [z, Nf.eltSub (center, z, o1)]])
            val qInfo = SOME {a = a, b = b, iElt = iElt, jElt = jElt, kElt = kElt}
          in
            finalizeAlg (center, rnf, relPoly, aut, b, maxOrder, qInfo, 128)
          end
      | SOME s =>
          (case Nf.eltIsSquare (center, b) of
             NONE =>
               let
                 val relPoly = Vector.fromList [Nf.eltSub (center, z, b), z, o1]
                 val aut = Vector.fromList [z, Nf.eltSub (center, z, o1)]
                 val rnf = Rnf.init (center, relPoly)
                 val iElt = Elt (Vector.fromList [Vector.fromList [], Vector.fromList [s]])
                 val jElt = Elt (Vector.fromList [Vector.fromList [z, o1], Vector.fromList []])
                 val kElt = Elt (Vector.fromList [Vector.fromList [], Vector.fromList [z, s]])
                 val qInfo = SOME {a = a, b = b, iElt = iElt, jElt = jElt, kElt = kElt}
               in
                 finalizeAlg (center, rnf, relPoly, aut, o1, maxOrder, qInfo, 128)
               end
           | SOME t =>
               let
                 fun findNonSq (cand : int) : Nf.elt =
                   let val e = intToNf (center, IntInf.fromInt cand) in
                     if e = z orelse Option.isSome (Nf.eltIsSquare (center, e)) then
                       findNonSq (if cand < 0 then ~cand + 1 else cand + 1)
                     else e
                   end
                 val d0 = findNonSq (~1)
                 val relPoly = Vector.fromList [Nf.eltSub (center, z, d0), z, o1]
                 val aut = Vector.fromList [z, Nf.eltSub (center, z, o1)]
                 val rnf = Rnf.init (center, relPoly)
                 val two = intToNf (center, twoI)
                 val tSqOverD0 = Nf.eltDiv (center, b, d0)
                 val c1 = Nf.eltDiv (center, Nf.eltAdd (center, o1, tSqOverD0), two)
                 val c2 = Nf.eltDiv (center, Nf.eltSub (center, o1, tSqOverD0), two)
                 val iElt = Elt (Vector.fromList [Vector.fromList [], Vector.fromList [s]])
                 val jElt = Elt (Vector.fromList [Vector.fromList [z, c1], Vector.fromList [z, c2]])
                 val autPows = buildAutPows (center, relPoly, aut, 2)
                 val kElt = eltMulRaw (center, relPoly, autPows, o1, 2, iElt, jElt)
                 val _ = t
                 val qInfo = SOME {a = a, b = b, iElt = iElt, jElt = jElt, kElt = kElt}
               in
                 finalizeAlg (center, rnf, relPoly, aut, o1, maxOrder, qInfo, 128)
               end)
    end

  (* ---- Cyclotomic subfield E / Q of degree d inside Q(zeta_q) ---- *)

  fun findPrimRootModP (q : int) : int =
    let
      val qInf = IntInf.fromInt q
      val pm1 = IntInf.fromInt (q - 1)
      val facs = List.map #1 (#factors (FactorInt.factorInt pm1))
      fun isPrim g =
        List.all (fn f =>
          modPowInf (IntInf.fromInt g, IntInf.quot (pm1, f), qInf) <> oneI) facs
      fun go g = if isPrim g then g else go (g + 1)
    in
      go 2
    end

  fun cyclotomicSubfield (d : int, q : int) : RatPoly.t * RatPoly.t =
    let
      val m = (q - 1) div d
      val g = findPrimRootModP q
      (* Power table g^e mod q *)
      val gPows = Array.array (q - 1, 1)
      fun fillGP i =
        if i >= q - 1 then ()
        else (Array.update (gPows, i, (Array.sub (gPows, i - 1) * g) mod q); fillGP (i + 1))
      val () = fillGP 1
      (* Represent element of Q[z]/(Phi_q(z)) by vector of len q, with z^q = 1,
         normalized by subtracting z^0 coeff from coeffs 1..q-1 *)
      fun normCyc (v : IntInf.int vector) : IntInf.int vector =
        let val c0 = Vector.sub (v, 0) in
          Vector.tabulate (q - 1, fn i => IntInf.- (Vector.sub (v, i + 1), c0))
        end
      fun mulCyc (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
        let
          val res = Array.array (q, zeroI)
          fun loopI i =
            if i >= q then ()
            else
              let val ai = Vector.sub (a, i) in
                if ai = zeroI then loopI (i + 1)
                else
                  let
                    fun loopJ j =
                      if j >= q then ()
                      else
                        let
                          val bj = Vector.sub (b, j)
                          val ij = (i + j) mod q
                        in
                          Array.update (res, ij, IntInf.+ (Array.sub (res, ij), IntInf.* (ai, bj)));
                          loopJ (j + 1)
                        end
                  in
                    loopJ 0; loopI (i + 1)
                  end
              end
        in
          loopI 0;
          Array.vector res
        end
      fun mkPeriod (cosetIdx : int) : IntInf.int vector =
        let
          val arr = Array.array (q, zeroI)
          fun loop j =
            if j >= m then ()
            else
              let val exp = Array.sub (gPows, (cosetIdx + d * j) mod (q - 1)) in
                Array.update (arr, exp, oneI);
                loop (j + 1)
              end
        in
          loop 0;
          Array.vector arr
        end
      val eta0 = mkPeriod 0
      val eta1 = mkPeriod 1
      val eta0Pows = Array.array (d + 1, Vector.tabulate (q, fn i => if i = 0 then oneI else zeroI))
      fun fillEP i =
        if i > d then ()
        else (Array.update (eta0Pows, i, mulCyc (Array.sub (eta0Pows, i - 1), eta0)); fillEP (i + 1))
      val () = fillEP 1
      val lhsCols = Vector.tabulate (d, fn j =>
        Vector.map Rational.fromIntInf (normCyc (Array.sub (eta0Pows, j))))
      val lhsMat = ratMatFromCols (q - 1, lhsCols)
      val rhsPoly = ratMatFromCols (q - 1, Vector.fromList [
        Vector.map (fn x => Rational.fromIntInf (IntInf.~ x)) (normCyc (Array.sub (eta0Pows, d)))
      ])
      val polyCoeffs =
        case ratInverseImageRight (lhsMat, rhsPoly) of
          SOME sol => Vector.tabulate (d + 1, fn i => if i = d then Rational.one else RatMat.sub (sol, i, 0))
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.cyclotomicSubfield", "failed minimal poly solve")
      val rhsAut = ratMatFromCols (q - 1, Vector.fromList [
        Vector.map Rational.fromIntInf (normCyc eta1)
      ])
      val autCoeffs =
        case ratInverseImageRight (lhsMat, rhsAut) of
          SOME sol => Vector.tabulate (d, fn i => RatMat.sub (sol, i, 0))
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.cyclotomicSubfield", "failed automorphism solve")
    in
      (RatPoly.fromCoeffs polyCoeffs, RatPoly.fromCoeffs autCoeffs)
    end

  fun ratPolyToKPoly (k : Nf.t, p : RatPoly.t) : Nf.elt PolyCtx.poly =
    let
      val rCtx = #ring (Nf.fieldCtx k)
      val deg = RatPoly.degree p
    in
      if deg < 0 then Vector.fromList []
      else PolyCtx.normalize rCtx (Vector.tabulate (deg + 1, fn i => ratToNf (k, RatPoly.coeff (p, i))))
    end

  (* ---- Ray class group helper for initFromHasse ---- *)

  type ray_helper = {
    bnf : Bnf.t,
    k : Nf.t,
    mIdl : Ideal.t,
    bid : Ideal.bid,
    clGensCop : Ideal.t list,
    clCyc : IntInf.int list,
    bidCyc : IntInf.int list,
    units : Nf.elt list,
    unitLogs : IntInf.int list list,
    snfU : IntMat.t,
    cyc : IntInf.int list
  }

  fun convertNfElt (kFrom : Nf.t, kTo : Nf.t, x : Nf.elt) : Nf.elt =
    Nf.algToBasis (kTo, Nf.basisToAlg (kFrom, x))

  fun convertIdeal (kFrom : Nf.t, kTo : Nf.t, idl : Ideal.t) : Ideal.t =
    let
      val (h, den) = Ideal.toMatrix idl
      val n = Nf.degree kFrom
      val gens = List.tabulate (IntMat.cols h, fn j =>
        let
          val colElt = Nf.fromCoords (Vector.tabulate (n, fn i =>
            Rational.make (IntMat.sub (h, i, j), den)))
        in
          convertNfElt (kFrom, kTo, colElt)
        end)
    in
      Ideal.hnf (kTo, gens)
    end

  fun convertPrime (kFrom : Nf.t, kTo : Nf.t, pr : Nf.prime_ideal) : Nf.prime_ideal =
    let
      val dec = Ideal.primeDec (kTo, #p pr, NONE)
      val idlTarget = convertIdeal (kFrom, kTo, Ideal.fromPrime (kFrom, pr))
    in
      case List.find (fn q => Ideal.fromPrime (kTo, q) = idlTarget) dec of
        SOME q => q
      | NONE => MathError.raiseError (MathError.Domain, "CsAlg.convertPrime", "prime mismatch across bases")
    end

  fun principalGenChecked (b : Bnf.t, k : Nf.t, idl : Ideal.t) : Nf.elt option =
    let
      val oneIdl = Ideal.fromInt (k, oneI)
      fun tryRedLoop (steps : int, curIdl : Ideal.t, accGam : Nf.elt) : Nf.elt option =
        if curIdl = oneIdl then SOME (Nf.eltDiv (k, Nf.one k, accGam))
        else if steps <= 0 then NONE
        else
          let
            val (nextIdl, gamma) = Ideal.red (k, curIdl, NONE)
            val nextGam = Nf.eltMul (k, accGam, gamma)
          in
            if nextIdl = oneIdl then SOME (Nf.eltDiv (k, Nf.one k, nextGam))
            else if nextIdl = curIdl then
              (case #generator (Bnf.isPrincipal (b, nextIdl)) of
                 SOME gr =>
                   if Ideal.hnf (k, [gr]) = nextIdl then SOME (Nf.eltDiv (k, gr, nextGam))
                   else NONE
               | NONE => NONE)
            else tryRedLoop (steps - 1, nextIdl, nextGam)
          end
      fun byPrimeFactors (tIdl : Ideal.t) : Nf.elt option =
        if tIdl = oneIdl then SOME (Nf.one k)
        else
          let
            val (numI, denI) = Ideal.numDen (k, tIdl)
            fun prodFacs (fIdl : Ideal.t) : Nf.elt option =
              if fIdl = oneIdl then SOME (Nf.one k)
              else
                let val facs = Ideal.factor (k, fIdl) in
                  List.foldl (fn ((pr, e), accOpt) =>
                    case accOpt of
                      NONE => NONE
                    | SOME acc =>
                        let
                          val pIdl = Ideal.fromPrime (k, pr)
                          val gOpt =
                            case tryRedLoop (4, pIdl, Nf.one k) of
                              SOME gp => SOME gp
                            | NONE =>
                                (case #generator (Bnf.isPrincipal (b, pIdl)) of
                                   SOME gp => if Ideal.hnf (k, [gp]) = pIdl then SOME gp else NONE
                                 | NONE => NONE)
                        in
                          case gOpt of
                            NONE => NONE
                          | SOME gp => SOME (Nf.eltMul (k, acc, Nf.eltPow (k, gp, IntInf.fromInt e)))
                        end) (SOME (Nf.one k)) facs
                end
          in
            case (prodFacs numI, prodFacs denI) of
              (SOME gn, SOME gd) =>
                let val g = Nf.eltDiv (k, gn, gd) in
                  if Ideal.hnf (k, [g]) = tIdl then SOME g else NONE
                end
            | _ => NONE
          end
    in
      case #generator (Bnf.isPrincipal (b, idl)) of
        NONE =>
          (case tryRedLoop (4, idl, Nf.one k) of
             SOME g => SOME g
           | NONE => byPrimeFactors idl)
      | SOME a =>
          if Ideal.hnf (k, [a]) = idl then SOME a
          else
            case tryRedLoop (4, idl, Nf.one k) of
              SOME g => SOME g
            | NONE =>
                (case byPrimeFactors idl of
                   SOME g => SOME g
                 | NONE => SOME a)
    end

  fun initRayHelperWithMaskMod (bnf : Bnf.t, mIdl : Ideal.t, archMask : bool vector,
                                modDOpt : IntInf.int option) : ray_helper =
    let
      val k = Bnf.nf bnf
      val bid = Ideal.star (k, (mIdl, archMask))
      val bidGrp = Ideal.bidGroup bid
      val bidCycRaw = AbelianGroup.invariants bidGrp
      val bidCyc =
        case modDOpt of
          NONE => bidCycRaw
        | SOME dInf => List.map (fn c => gcdInf (c, dInf)) bidCycRaw
      val bidLen = List.length bidCyc
      val {group = clGrp, gens = clGens} = Bnf.classGroup bnf
      val clCyc = AbelianGroup.invariants clGrp
      val s = List.length clCyc
      val clGensCop = List.map (fn g =>
        let val cop = Ideal.coprime (k, g, mIdl) in
          Ideal.mul (k, Ideal.hnf (k, [cop]), g)
        end) clGens
      val clRelLogs = ListPair.map (fn (di, gi) =>
        let
          val gPow = Ideal.pow (k, gi, di)
          val alpha =
            case principalGenChecked (bnf, k, gPow) of
              SOME a => a
            | NONE => MathError.raiseError (MathError.Singular, "CsAlg.initRayHelper",
                "class group relation ideal is not principal")
        in
          Ideal.log (k, alpha, bid)
        end) (clCyc, clGensCop)
      val (_, tuGen) = Bnf.torsionUnit bnf
      val fus = Bnf.fundUnits bnf
      fun isGenuineUnit (u : Nf.elt) : bool =
        let val nm = Nf.eltNorm (k, u) in
          Rational.den nm = oneI andalso IntInf.abs (Rational.num nm) = oneI
        end
      val units = List.filter isGenuineUnit (tuGen :: fus)
      val unitLogs = List.map (fn u => Ideal.log (k, u, bid)) units
      val uLen = List.length units
      val totalRows = s + bidLen
      val totalCols = s + bidLen + uLen
    in
      if totalRows = 0 then
        {
          bnf = bnf, k = k, mIdl = mIdl, bid = bid,
          clGensCop = clGensCop, clCyc = clCyc, bidCyc = bidCyc,
          units = units, unitLogs = unitLogs,
          snfU = IntMat.zero (0, 0), cyc = []
        }
      else
        let
          val relMat = IntMat.tabulate (totalRows, totalCols, fn (row, col) =>
            if col < s then
              if row = col then List.nth (clCyc, col)
              else if row >= s then IntInf.~ (List.nth (List.nth (clRelLogs, col), row - s))
              else zeroI
            else if col < s + bidLen then
              if row = col then List.nth (bidCyc, col - s) else zeroI
            else
              if row < s then zeroI
              else List.nth (List.nth (unitLogs, col - s - bidLen), row - s))
          val {u = snfU, d = snfD, ...} = IntMat.snfWithTransforms relMat
          val keepPairs =
            let
              fun collect (i, acc) =
                if i >= Vector.length snfD then List.rev acc
                else
                  let val di = Vector.sub (snfD, i) in
                    if IntInf.> (di, oneI) then collect (i + 1, (i, di) :: acc)
                    else collect (i + 1, acc)
                  end
            in
              collect (0, [])
            end
          val cycOut = List.map #2 keepPairs
          val keepRows = Vector.fromList (List.map #1 keepPairs)
          val uCols = IntMat.cols snfU
          val snfUOut = IntMat.tabulate (Vector.length keepRows, uCols, fn (r, c) =>
            IntMat.sub (snfU, Vector.sub (keepRows, r), c))
        in
          {
            bnf = bnf, k = k, mIdl = mIdl, bid = bid,
            clGensCop = clGensCop, clCyc = clCyc, bidCyc = bidCyc,
            units = units, unitLogs = unitLogs,
            snfU = snfUOut, cyc = cycOut
          }
        end
    end

  fun initRayHelperWithMask (bnf : Bnf.t, mIdl : Ideal.t, archMask : bool vector) : ray_helper =
    initRayHelperWithMaskMod (bnf, mIdl, archMask, NONE)

  fun initRayHelper (bnf : Bnf.t, mIdl : Ideal.t) : ray_helper =
    let val (r1, _) = Nf.sign (Bnf.nf bnf) in
      initRayHelperWithMaskMod (bnf, mIdl, Vector.tabulate (r1, fn _ => true), NONE)
    end

  fun rayHelperCoords (rh : ray_helper, idl : Ideal.t) : IntInf.int vector =
    let
      val cyc = #cyc rh
      val t = List.length cyc
    in
      if t = 0 then Vector.fromList []
      else
        let
          val b = #bnf rh
          val k = #k rh
          val {classCoords, ...} = Bnf.isPrincipal (b, idl)
          val jIdl = ListPair.foldl (fn (gi, ei, acc) =>
            if ei = zeroI then acc
            else Ideal.mul (k, acc, Ideal.pow (k, gi, IntInf.~ ei))) idl (#clGensCop rh, classCoords)
          val beta =
            case principalGenChecked (b, k, jIdl) of
              SOME a => a
            | NONE => MathError.raiseError (MathError.Singular, "CsAlg.rayCoords", "failed principal adjust")
          val bLog = Ideal.log (k, beta, #bid rh)
          val v = Vector.fromList (classCoords @ bLog)
          val vLen = Vector.length v
          val uMat = #snfU rh
        in
          Vector.tabulate (t, fn rowIdx =>
            let
              val di = List.nth (cyc, rowIdx)
              fun dot (j, acc) =
                if j >= vLen then modPos (acc, di)
                else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (uMat, rowIdx, j), Vector.sub (v, j))))
            in
              dot (0, zeroI)
            end)
        end
    end

  (* Solve A * x = b over Z (via HNF with transform) *)
  fun solveIntLinearSystem (aMat : IntMat.t, rhs : IntInf.int vector) : IntInf.int vector option =
    let
      val m = IntMat.rows aMat
      val n = IntMat.cols aMat
    in
      if m = 0 then SOME (Vector.tabulate (n, fn _ => zeroI))
      else if n = 0 then
        if Vector.all (fn x => x = zeroI) rhs then SOME (Vector.fromList []) else NONE
      else
        let
          val {h, u} = IntMat.colHnfWithTransform aMat
          val cH = IntMat.cols h
          (* Solve h * y = rhs by forward/back substitution on upper-triangular H *)
          val yArr = Array.array (cH, zeroI)
          val rem = Array.tabulate (m, fn i => Vector.sub (rhs, i))
          fun solveCols (j : int, rLim : int) : bool =
            if j < 0 then
              let
                fun chk i = if i < 0 then true else if Array.sub (rem, i) <> zeroI then false else chk (i - 1)
              in
                chk rLim
              end
            else
              let
                fun findPiv i =
                  if i < 0 then ~1
                  else if IntMat.sub (h, i, j) <> zeroI then i
                  else findPiv (i - 1)
                val piv = findPiv rLim
              in
                if piv < 0 then solveCols (j - 1, rLim)
                else
                  let
                    fun chkTail i =
                      if i <= piv then true
                      else if Array.sub (rem, i) <> zeroI then false
                      else chkTail (i - 1)
                  in
                    if not (chkTail rLim) then false
                    else
                      let
                        val d = IntMat.sub (h, piv, j)
                        val (q, rRem) = IntInf.quotRem (Array.sub (rem, piv), d)
                        val qAdj =
                          if rRem = zeroI then q
                          else q
                      in
                        if rRem <> zeroI then false
                        else
                          let
                            fun subCol i =
                              if i > piv then ()
                              else (Array.update (rem, i, IntInf.- (Array.sub (rem, i),
                                      IntInf.* (qAdj, IntMat.sub (h, i, j)))); subCol (i + 1))
                          in
                            Array.update (yArr, j, qAdj);
                            subCol 0;
                            solveCols (j - 1, piv - 1)
                          end
                      end
                  end
              end
        in
          if solveCols (cH - 1, m - 1) then
            SOME (intMatVecMul (u, Array.vector yArr))
          else NONE
        end
    end

  (* Given ideal J coprime to mIdl, targetSigns at real places, and predicate allowedPrime : Nf.prime_ideal -> bool,
     find b in O_K with (b) = J * prod r_i^{c_i}, b = 1 mod mIdl, sign(b) = targetSigns *)
  fun findPrincipalWithSigns (rh : ray_helper, jIdl : Ideal.t, targetSigns : int vector,
                              allowedPrime : Nf.prime_ideal -> bool) : Nf.elt =
    let
      val k = #k rh
      val bnf = #bnf rh
      val mIdl = #mIdl rh
      val mNorm = Rational.num (Ideal.norm (k, mIdl))
      val bid = #bid rh
      val bidCyc = #bidCyc rh
      val bidLen = List.length bidCyc
      val cyc = #cyc rh
      val t = List.length cyc
      val (r1, _) = Nf.sign k
      (* Construct element s0 = 1 mod mIdl with targetSigns *)
      val s0 =
        let
          val mFacs = if mNorm = oneI then [] else Ideal.factor (k, mIdl)
          val congs = List.map (fn (pr, e) => (pr, e, Nf.one k)) mFacs
        in
          if List.null congs andalso r1 = 0 then Nf.one k
          else Ideal.chinese (k, congs, if r1 = 0 then NONE else SOME targetSigns)
        end
      val logTarget = Ideal.log (k, s0, bid)
      val targetRay =
        if t = 0 then Vector.fromList []
        else
          let
            val jCoords = rayHelperCoords (rh, jIdl)
            val s0Log = logTarget
            val s0Ray =
              let
                val sLen = List.length (#clCyc rh)
                val v = Vector.fromList (List.tabulate (sLen, fn _ => zeroI) @ s0Log)
                val vLen = Vector.length v
                val uMat = #snfU rh
              in
                Vector.tabulate (t, fn rowIdx =>
                  let
                    val di = List.nth (cyc, rowIdx)
                    fun dot (j, acc) =
                      if j >= vLen then modPos (acc, di)
                      else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (uMat, rowIdx, j), Vector.sub (v, j))))
                  in
                    dot (0, zeroI)
                  end)
              end
          in
            Vector.tabulate (t, fn i =>
              modPos (IntInf.- (Vector.sub (s0Ray, i), Vector.sub (jCoords, i)), List.nth (cyc, i)))
          end
      fun solveExps (primes : Nf.prime_ideal list, pCoords : IntInf.int vector list)
            : (Nf.prime_ideal * IntInf.int) list option =
        if t = 0 then SOME []
        else if Vector.all (fn x => x = zeroI) targetRay then SOME []
        else if List.null pCoords then NONE
        else
          let
            val nP = List.length pCoords
            val mat = IntMat.tabulate (t, nP + t, fn (row, col) =>
              if col < nP then Vector.sub (List.nth (pCoords, col), row)
              else if col - nP = row then List.nth (cyc, row)
              else zeroI)
          in
            case solveIntLinearSystem (mat, targetRay) of
              NONE => NONE
            | SOME sol =>
                let
                  val expCyc = List.foldl lcmInf oneI cyc
                  val pairs = ListPair.map (fn (pr, i) =>
                    let
                      val ci = modPos (Vector.sub (sol, i), expCyc)
                    in
                      (pr, ci)
                    end) (primes, List.tabulate (nP, fn i => i))
                in
                  SOME pairs
                end
          end
      fun buildFullIdl (pairs : (Nf.prime_ideal * IntInf.int) list) : Ideal.t =
        List.foldl (fn ((pr, ci), acc) =>
          if ci = zeroI then acc
          else Ideal.mul (k, acc, Ideal.pow (k, Ideal.fromPrime (k, pr), ci))) jIdl pairs
      fun searchPrimes (pInt : int, prs : Nf.prime_ideal list, pCs : IntInf.int vector list) : Ideal.t =
        if pInt > 100000 then
          MathError.raiseError (MathError.Budget, "CsAlg.findPrincipal",
            "prime search budget exceeded while solving ray class relation")
        else
          let val p = IntInf.fromInt pInt in
            if not (Prime.isPrime p) orelse IntInf.rem (mNorm, p) = zeroI then
              searchPrimes (pInt + 1, prs, pCs)
            else
              let
                val dec = Ideal.primeDec (k, p, NONE)
                val good = List.filter (fn pr =>
                  Ideal.valAt (k, jIdl, pr) = 0 andalso allowedPrime pr) dec
              in
                if List.null good then searchPrimes (pInt + 1, prs, pCs)
                else
                  let
                    val newCs = List.map (fn pr => rayHelperCoords (rh, Ideal.fromPrime (k, pr))) good
                    val prs' = prs @ good
                    val pCs' = pCs @ newCs
                  in
                    case solveExps (prs', pCs') of
                      SOME pairs => buildFullIdl pairs
                    | NONE => searchPrimes (pInt + 1, prs', pCs')
                  end
              end
          end
      val fullIdl =
        case solveExps ([], []) of
          SOME pairs => buildFullIdl pairs
        | NONE => searchPrimes (2, [], [])
      val alpha =
        case principalGenChecked (bnf, k, fullIdl) of
          SOME a => a
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.findPrincipal", "combined ideal not principal")
      val alphaLog = Ideal.log (k, alpha, bid)
    in
      if bidLen = 0 then alpha
      else
        let
          val rhs = Vector.fromList (ListPair.map (fn (tL, aL) => IntInf.- (tL, aL)) (logTarget, alphaLog))
          val uLogs = #unitLogs rh
          val nU = List.length uLogs
          val uMat = IntMat.tabulate (bidLen, nU + bidLen, fn (row, col) =>
            if col < nU then List.nth (List.nth (uLogs, col), row)
            else if col - nU = row then List.nth (bidCyc, row)
            else zeroI)
          val sol =
            case solveIntLinearSystem (uMat, rhs) of
              SOME s => s
            | NONE => MathError.raiseError (MathError.Singular, "CsAlg.findPrincipal", "unit adjustment failed")
          val expBid = List.foldl lcmInf oneI bidCyc
          val unitElt = ListPair.foldl (fn (u, i, acc) =>
            let val ei = modPos (Vector.sub (sol, i), expBid) in
              if ei = zeroI then acc
              else Nf.eltMul (k, acc, Nf.eltPow (k, u, ei))
            end) (Nf.one k) (#units rh, List.tabulate (nU, fn i => i))
        in
          Nf.eltMul (k, alpha, unitElt)
        end
    end

  fun initFromHasse {center : Nf.t, degree : int, finiteHasse : (Nf.prime_ideal * int) list,
                     realHasse : int vector, maxOrder : bool} : t =
    let
      val d = degree
      val nCenter = Nf.degree center
      val () =
        if d < 1 then
          MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse", "degree must be >= 1")
        else ()
      val () = checkAlgBudget ("CsAlg.initFromHasse", nCenter, d)
      val () = List.app (fn (pr, _) => checkNfDim ("CsAlg.initFromHasse", nCenter, #gen pr)) finiteHasse
      val (r1, _) = Nf.sign center
      val rHasseNorm =
        if Vector.length realHasse = 0 then Vector.tabulate (r1, fn _ => 0)
        else if Vector.length realHasse <> r1 then
          MathError.raiseError (MathError.DimensionMismatch, "CsAlg.initFromHasse",
            "realHasse length must equal r1 or 0")
        else
          Vector.map (fn h =>
            let val hm = h mod d in
              if d mod 2 = 1 then
                if hm <> 0 then
                  MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                    "real Hasse invariant must be 0 for odd degree")
                else 0
              else if hm <> 0 andalso hm <> d div 2 then
                MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                  "real Hasse invariant must be 0 or d/2 mod d")
              else hm
            end) realHasse
      (* Merge/normalize finiteHasse *)
      val finClean =
        let
          fun insert ((pr, h), acc) =
            let val hm = h mod d in
              let
                fun merge [] = if hm = 0 then [] else [(pr, hm)]
                  | merge ((pr2, h2) :: rest) =
                      if isSamePrime (center, pr, pr2) then
                        let val s = (hm + h2) mod d in
                          if s = 0 then rest else (pr2, s) :: rest
                        end
                      else (pr2, h2) :: merge rest
              in
                merge acc
              end
            end
        in
          List.foldl insert [] finiteHasse
        end
      val sumAll =
        let
          val sFin = List.foldl (fn ((_, h), acc) => (acc + h) mod d) 0 finClean
          val sReal = Vector.foldl (fn (h, acc) => (acc + h) mod d) 0 rHasseNorm
        in
          (sFin + sReal) mod d
        end
      val () =
        if sumAll <> 0 then
          MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
            "sum of local Hasse invariants must be 0 mod 1")
        else ()
      val dKAbs = IntInf.abs (Nf.fieldDisc center)
      fun splitFin (prs : (Nf.prime_ideal * int) list) : bool =
        List.null prs andalso Vector.all (fn h => h = 0) rHasseNorm
    in
      if d = 1 then
        let
          val yMinus1 = Vector.fromList [Nf.eltSub (center, Nf.zero center, Nf.one center), Nf.one center]
          val yAut = Vector.fromList [Nf.zero center, Nf.one center]
        in
          initCyclic {center = center, relPoly = yMinus1, aut = yAut, b = Nf.one center, maxOrder = maxOrder}
        end
      else if splitFin finClean then
        (* Globally split M_d(K): pick prime q = 1 (mod d), q nmid d_K *)
        let
          fun findQ (q : int) : int =
            if Prime.isPrime (IntInf.fromInt q) andalso IntInf.rem (dKAbs, IntInf.fromInt q) <> zeroI then q
            else findQ (q + d)
          val q = findQ (1 + d)
          val (polQ, autQ) = cyclotomicSubfield (d, q)
        in
          initCyclic {center = center, relPoly = ratPolyToKPoly (center, polQ),
                      aut = ratPolyToKPoly (center, autQ), b = Nf.one center, maxOrder = maxOrder}
        end
      else if d = 2 then
        (* Degree 2: direct quaternion (a, b)_K *)
        let
          val sFin = List.map #1 finClean
          val twoPrimes = Ideal.primeDec (center, twoI, NONE)
          val aCongs = List.map (fn pr =>
            if #p pr <> twoI then
              let
                val mp = Nf.modPrInit (center, pr)
                val ff = residueFieldFromNfModPr (center, pr, mp)
                val {gen = gFF, ...} = FiniteField.primRoot ff
                val uLift = Nf.modPrLift (center, gFF, mp)
              in
                (pr, 1, uLift)
              end
            else
              let
                val mp = Nf.modPrInit (center, pr)
                val ff = residueFieldFromNfModPr (center, pr, mp)
                val fDeg = #f pr
                val e2 = #e pr
                val four = intToNf (center, IntInf.fromInt 4)
                val pi = findUniformizer (center, pr)
                fun findC (idx : int) : Nf.elt =
                  if idx >= fDeg then Nf.one center
                  else
                    let
                      val basisFF = FiniteField.fromCoeffs (ff, Vector.tabulate (idx + 1, fn j =>
                        if j = idx then oneI else zeroI))
                      val cLift = Nf.modPrLift (center, basisFF, mp)
                      val cand = Nf.eltAdd (center, Nf.one center, Nf.eltMul (center, four, cLift))
                    in
                      if Nf.hilbert (center, cand, pi, SOME pr) = ~1 then cand
                      else findC (idx + 1)
                    end
                val a2Val = findC 0
              in
                (pr, 2 * e2 + 1, a2Val)
              end) sFin
          val aSigns = Vector.tabulate (r1, fn i => if Vector.sub (rHasseNorm, i) = 1 then ~1 else 1)
          fun buildNonSqA (extra : (Nf.prime_ideal * int * Nf.elt) list) : Nf.elt =
            let val cand = Ideal.chinese (center, aCongs @ extra, if r1 = 0 then NONE else SOME aSigns) in
              if cand <> Nf.zero center andalso not (Option.isSome (Nf.eltIsSquare (center, cand))) then cand
              else
                let
                  fun nextAux pInt =
                    let val p = IntInf.fromInt pInt in
                      if not (Prime.isPrime p) orelse p = twoI then nextAux (pInt + 1)
                      else
                        let val prs = Ideal.primeDec (center, p, NONE) in
                          case List.find (fn q => not (List.exists (fn s => isSamePrime (center, q, s)) sFin)) prs of
                            NONE => nextAux (pInt + 1)
                          | SOME q =>
                              let
                                val mp = Nf.modPrInit (center, q)
                                val ffQ = residueFieldFromNfModPr (center, q, mp)
                                val {gen = gFF, ...} = FiniteField.primRoot ffQ
                              in
                                buildNonSqA ((q, 1, Nf.modPrLift (center, gFF, mp)) :: extra)
                              end
                        end
                    end
                in
                  nextAux 3
                end
            end
          val aElt = buildNonSqA []
          val aFacs = List.map #1 (Ideal.factor (center, Ideal.hnf (center, [aElt])))
          val allBad =
            let
              fun addU (pr, acc) =
                if List.exists (fn q => isSamePrime (center, q, pr)) acc then acc else pr :: acc
            in
              List.foldl addU (List.foldl addU sFin twoPrimes) aFacs
            end
          val bCongs = List.map (fn pr =>
            let val e2 = if #p pr = twoI then 2 * #e pr + 2 else 2 in
              if List.exists (fn s => isSamePrime (center, s, pr)) sFin then
                let val pi = findUniformizer (center, pr) in
                  if Nf.hilbert (center, aElt, pi, SOME pr) = ~1 then (pr, e2, pi)
                  else
                    let
                      val mp = Nf.modPrInit (center, pr)
                      val ffPr = residueFieldFromNfModPr (center, pr, mp)
                      val {gen = gFF, ...} = FiniteField.primRoot ffPr
                      val u = Nf.modPrLift (center, gFF, mp)
                    in
                      if Nf.hilbert (center, aElt, u, SOME pr) = ~1 then (pr, e2, u)
                      else (pr, e2, Nf.eltMul (center, u, pi))
                    end
                end
              else (pr, e2, Nf.one center)
            end) allBad
          val b0 = Ideal.chinese (center, bCongs, if r1 = 0 then NONE else SOME aSigns)
          val b0Facs = Ideal.factor (center, Ideal.hnf (center, [b0]))
          val extraBad = List.mapPartial (fn (q, v) =>
            if List.exists (fn r => isSamePrime (center, r, q)) sFin then NONE
            else if v mod 2 <> 0 andalso Nf.hilbert (center, aElt, b0, SOME q) = ~1 then SOME q
            else NONE) b0Facs
          val bElt =
            if List.null extraBad then b0
            else
              let
                val bnfK = Bnf.init {poly = Nf.pol center, prec = 128, tech = NONE}
                val kBnf = Bnf.nf bnfK
                val jIdl = List.foldl (fn (q, acc) => Ideal.mul (center, acc, Ideal.fromPrime (center, q)))
                  (Ideal.fromInt (center, oneI)) extraBad
                val mIdl = List.foldl (fn ((pr, e, _), acc) =>
                  Ideal.mul (center, acc, Ideal.pow (center, Ideal.fromPrime (center, pr), IntInf.fromInt e)))
                  (Ideal.fromInt (center, oneI)) bCongs
                val rh = initRayHelperWithMaskMod (bnfK, convertIdeal (center, kBnf, mIdl),
                  Vector.tabulate (r1, fn _ => true), SOME twoI)
                val posSigns = Vector.tabulate (r1, fn _ => 1)
                val aEltBnf = convertNfElt (center, kBnf, aElt)
                val cBnf = findPrincipalWithSigns (rh, convertIdeal (center, kBnf, jIdl), posSigns, fn pr =>
                  Nf.isLocalPower (kBnf, pr, aEltBnf, 2))
                val c = convertNfElt (kBnf, center, cBnf)
              in
                Nf.eltDiv (center, b0, c)
              end
        in
          initQuaternion {center = center, a = aElt, b = bElt, maxOrder = maxOrder}
        end
      else
        (* General degree d >= 3: try cyclotomic E subset Q(zeta_q) first, else prime-power/Kummer *)
        let
          val sFin = List.map #1 finClean
          val hasInfRam = Vector.exists (fn h => h <> 0) rHasseNorm
          fun ordModDeg (degTarget : int, base : IntInf.int, q : int) : int =
            let
              val qInf = IntInf.fromInt q
              val mExp = IntInf.fromInt ((q - 1) div degTarget)
              val x = modPowInf (base, mExp, qInf)
              fun go (kPow, cur) =
                if cur = oneI then kPow
                else go (kPow + 1, modPos (IntInf.* (cur, x), qInf))
            in
              go (1, x)
            end
          fun checkQFor (degTarget : int, reqs : (Nf.prime_ideal * int) list, needInf : bool, q : int) : bool =
            if not (Prime.isPrime (IntInf.fromInt q)) then false
            else if IntInf.rem (dKAbs, IntInf.fromInt q) = zeroI then false
            else if needInf andalso ((q - 1) div degTarget) mod 2 = 0 then false
            else
              List.all (fn (pr, req) =>
                let
                  val p = #p pr
                in
                  if p = IntInf.fromInt q then false
                  else
                    let
                      val nPr = powInf (p, #f pr)
                      val fLocal = ordModDeg (degTarget, nPr, q)
                    in
                      fLocal mod req = 0
                    end
                end) reqs
          fun findCycQFor (degTarget : int, reqs : (Nf.prime_ideal * int) list, needInf : bool,
                           q : int, tries : int) : int option =
            if tries <= 0 then NONE
            else if checkQFor (degTarget, reqs, needInf, q) then SOME q
            else findCycQFor (degTarget, reqs, needInf, q + degTarget, tries - 1)
          fun buildFromL (polK : Nf.elt PolyCtx.poly, autK : Nf.elt PolyCtx.poly,
                          extraModPrimes : Nf.prime_ideal list,
                          rnfOpt : Rnf.t option) : t =
            let
              val rnf = case rnfOpt of SOME r => r | NONE => Rnf.init (center, polK)
              val autPows = buildAutPows (center, polK, autK, d)
              val bnfK = Bnf.init {poly = Nf.pol center, prec = 128, tech = NONE}
              val (discLIdl, _) = Rnf.disc (center, polK)
              val discLPrimes = List.map #1 (Ideal.factor (center, discLIdl))
              val ramPrimesAll =
                let
                  fun addU (pr, acc) =
                    if List.exists (fn q => isSamePrime (center, q, pr)) acc then acc else pr :: acc
                in
                  List.foldl addU discLPrimes extraModPrimes
                end
              (* Build local data at S_fin: unramified primes (pr, ePos, fRel) and ramified congruences *)
              val (unramFin, extraCongs) = List.foldl (fn ((pr, h), (unramAcc, cAcc)) =>
                let
                  val dec = Rnf.idealPrimeDec (rnf, pr)
                  val (prL, eRel, fRel) = List.hd dec
                in
                  if eRel = 1 then
                    let
                      (* Find kFrob such that Frob_pr = sigma^kFrob *)
                      val absL = Rnf.absNf rnf
                      val mpL = Nf.modPrInit (absL, prL)
                      val ffL = residueFieldFromNfModPr (absL, prL, mpL)
                      val genL = Nf.modPrLift (absL, FiniteField.gen ffL, mpL)
                      val qK = powInf (#p pr, #f pr)
                      val targetFF = Nf.modPr (absL, Nf.eltPowModPr (absL, genL, qK, mpL), mpL)
                      val genRel = Rnf.basisToAlg (rnf, Rnf.eltAbsToRel (rnf, genL))
                      val step = d div fRel
                      fun findT t =
                        if t >= fRel then
                          MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                            "failed to match Frobenius automorphism in splitting field")
                        else if gcdInt (t, fRel) <> 1 then findT (t + 1)
                        else
                          let
                            val kPow = step * t
                            val sigRel = kPolySubstMod (center, genRel, Vector.sub (autPows, kPow), polK)
                            val sigAbs = Rnf.eltRelToAbs (rnf, Rnf.algToBasis (rnf, sigRel))
                          in
                            if Nf.modPr (absL, sigAbs, mpL) = targetFF then t
                            else findT (t + 1)
                          end
                      val () =
                        if (h * fRel) mod d <> 0 then
                          MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                            "splitting field inertia degree does not match local Hasse index")
                        else ()
                      val tVal = findT 1
                      val tInv = IntInf.toInt (invMod ("CsAlg.initFromHasse", IntInf.fromInt tVal, IntInf.fromInt fRel))
                      val targetVal = (tInv * ((h * fRel) div d)) mod fRel
                      val ePos = if targetVal <= 0 then targetVal + fRel else targetVal
                    in
                      ((pr, ePos, fRel) :: unramAcc, cAcc)
                    end
                  else
                    (* Ramified prime in L/K: generate K_pr^x / (K_pr^x)^d (including 1-units if wild)
                       and combine via extended GCD mod d *)
                    let
                      val pi = findUniformizer (center, pr)
                      val vqD = nfVal (center, intToNf (center, IntInf.fromInt d), pr)
                      val cq = 2 * vqD + 1
                      val dInf = IntInf.fromInt d
                      val hInf = IntInf.fromInt h
                      val mpK = Nf.modPrInit (center, pr)
                      val ffPr = residueFieldFromNfModPr (center, pr, mpK)
                      val {gen = gFF, ...} = FiniteField.primRoot ffPr
                      val uLift = Nf.modPrLift (center, gFF, mpK)
                      val fDeg = #f pr
                      fun stepGen (gen : Nf.elt, curG : IntInf.int, curElem : Nf.elt)
                            : IntInf.int * Nf.elt =
                        let
                          val hGen = hasseFiniteRaw (center, rnf, polK, autPows, gen, d, discLPrimes, pr)
                          val numGen = IntInf.quot (IntInf.* (Rational.num hGen, dInf), Rational.den hGen)
                          val {g = gNew, u, v} = extGcdInf (curG, numGen)
                        in
                          if gNew = curG then (curG, curElem)
                          else
                            let
                              val uPos = modPos (u, dInf)
                              val vPos = modPos (v, dInf)
                              val p1 = if uPos = zeroI then Nf.one center else Nf.eltPow (center, curElem, uPos)
                              val p2 = if vPos = zeroI then Nf.one center else Nf.eltPow (center, gen, vPos)
                            in
                              (gNew, Nf.eltMul (center, p1, p2))
                            end
                        end
                      fun solveFromGens (gens : Nf.elt list, curG : IntInf.int, curElem : Nf.elt)
                            : Nf.elt option * IntInf.int * Nf.elt =
                        if IntInf.rem (hInf, curG) = zeroI then
                          let val mult = modPos (IntInf.quot (hInf, curG), dInf) in
                            (SOME (if mult = zeroI then Nf.one center else Nf.eltPow (center, curElem, mult)),
                             curG, curElem)
                          end
                        else
                          case gens of
                            [] => (NONE, curG, curElem)
                          | g :: rest =>
                              let val (g', e') = stepGen (g, curG, curElem) in
                                solveFromGens (rest, g', e')
                              end
                      val beta =
                        case solveFromGens ([pi, uLift], dInf, Nf.one center) of
                          (SOME bRes, _, _) => bRes
                        | (NONE, curG1, curE1) =>
                            let
                              val unitGens =
                                let
                                  fun buildK (kPow : int, piPow : Nf.elt, acc : Nf.elt list) =
                                    if kPow > 2 * vqD then List.rev acc
                                    else
                                      let
                                        fun buildJ (j : int, jAcc : Nf.elt list) =
                                          if j >= fDeg then jAcc
                                          else
                                            let
                                              val bFF = FiniteField.fromCoeffs (ffPr,
                                                Vector.tabulate (j + 1, fn s => if s = j then oneI else zeroI))
                                              val cLift = Nf.modPrLift (center, bFF, mpK)
                                              val uGen = Nf.eltAdd (center, Nf.one center, Nf.eltMul (center, cLift, piPow))
                                            in
                                              buildJ (j + 1, uGen :: jAcc)
                                            end
                                      in
                                        buildK (kPow + 1, Nf.eltMul (center, piPow, pi), buildJ (0, acc))
                                      end
                                in
                                  buildK (1, pi, [])
                                end
                            in
                              case solveFromGens (unitGens, curG1, curE1) of
                                (SOME bRes, _, _) => bRes
                              | (NONE, _, _) =>
                                  MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                                    "failed to hit local Hasse invariant at ramified prime")
                            end
                      val vBeta = nfVal (center, beta, pr)
                    in
                      (unramAcc, (pr, vBeta + cq, beta) :: cAcc)
                    end
                end) ([], []) finClean
              val mIdl0 = List.foldl (fn (q, acc) =>
                if List.exists (fn (p2, _, _) => isSamePrime (center, q, p2)) extraCongs then acc
                else
                  let val cq = 2 * nfVal (center, intToNf (center, IntInf.fromInt d), q) + 1 in
                    Ideal.mul (center, acc, Ideal.pow (center, Ideal.fromPrime (center, q), IntInf.fromInt cq))
                  end) (Ideal.fromInt (center, oneI)) ramPrimesAll
              val mIdl = List.foldl (fn ((q, e, _), acc) =>
                Ideal.mul (center, acc, Ideal.pow (center, Ideal.fromPrime (center, q), IntInf.fromInt e)))
                mIdl0 extraCongs
              val kBnf = Bnf.nf bnfK
              val archMask = Vector.tabulate (r1, fn _ => d mod 2 = 0)
              val rh = initRayHelperWithMaskMod (bnfK, convertIdeal (center, kBnf, mIdl), archMask, SOME (IntInf.fromInt d))
              val targetSigns = Vector.tabulate (r1, fn i =>
                if Vector.sub (rHasseNorm, i) <> 0 then ~1 else 1)
              (* If there are ramified congruences, fold them into bRam via Chinese remainder first *)
              val bRam =
                if List.null extraCongs then Nf.one center
                else
                  let
                    val congs = List.map (fn q =>
                      case List.find (fn (p2, _, _) => isSamePrime (center, q, p2)) extraCongs of
                        SOME c => c
                      | NONE =>
                          let val cq = 2 * nfVal (center, intToNf (center, IntInf.fromInt d), q) + 1 in
                            (q, cq, Nf.one center)
                          end) ramPrimesAll
                  in
                    Ideal.chinese (center, congs, if r1 = 0 then NONE else SOME targetSigns)
                  end
              val bRaw =
                if List.null extraCongs then
                  let
                    val jIdl = List.foldl (fn ((pr, ePos, _), acc) =>
                      Ideal.mul (center, acc,
                        Ideal.pow (center, Ideal.fromPrime (center, pr), IntInf.fromInt ePos)))
                      (Ideal.fromInt (center, oneI)) unramFin
                    val cBnf = findPrincipalWithSigns (rh, convertIdeal (center, kBnf, jIdl), targetSigns, fn pr =>
                      let val dec = Rnf.idealPrimeDec (rnf, convertPrime (kBnf, center, pr)) in
                        List.length dec = d
                      end)
                  in
                    convertNfElt (kBnf, center, cBnf)
                  end
                else
                  let
                    (* For bRaw = bRam / c, we need v_pr(bRam) - v_pr(c) === ePos (mod fRel) *)
                    val jUnram = List.foldl (fn ((pr, ePos, fRel), acc) =>
                      let
                        val vRam = nfVal (center, bRam, pr)
                        val eNeed = (vRam - ePos) mod fRel
                      in
                        if eNeed = 0 then acc
                        else Ideal.mul (center, acc,
                          Ideal.pow (center, Ideal.fromPrime (center, pr), IntInf.fromInt eNeed))
                      end) (Ideal.fromInt (center, oneI)) unramFin
                    val bRamFacs = Ideal.factor (center, Ideal.hnf (center, [bRam]))
                    val jAdj = List.foldl (fn ((q, v), acc) =>
                      if List.exists (fn r => isSamePrime (center, q, r)) ramPrimesAll orelse
                         List.exists (fn (uPr, _, _) => isSamePrime (center, q, uPr)) unramFin then acc
                      else
                        let
                          val hQ = hasseFiniteRaw (center, rnf, polK, autPows, bRam, d, discLPrimes, q)
                        in
                          if Rational.isZero hQ then acc
                          else Ideal.mul (center, acc, Ideal.pow (center, Ideal.fromPrime (center, q), IntInf.fromInt v))
                        end) jUnram bRamFacs
                    val posSigns = Vector.tabulate (r1, fn _ => 1)
                    val cBnf = findPrincipalWithSigns (rh, convertIdeal (center, kBnf, jAdj), posSigns, fn pr =>
                      List.length (Rnf.idealPrimeDec (rnf, convertPrime (kBnf, center, pr))) = d)
                    val c = convertNfElt (kBnf, center, cBnf)
                  in
                    Nf.eltDiv (center, bRam, c)
                  end
            in
              initCyclic {center = center, relPoly = polK, aut = autK, b = bRaw, maxOrder = maxOrder}
            end
          val fullReqs = List.map (fn (pr, h) => (pr, d div gcdInt (d, h))) finClean
        in
          case findCycQFor (d, fullReqs, hasInfRam, 1 + d, 400) of
            SOME q =>
              let val (polQ, autQ) = cyclotomicSubfield (d, q) in
                buildFromL (ratPolyToKPoly (center, polQ), ratPolyToKPoly (center, autQ), [], NONE)
              end
          | NONE =>
              let
                val bnfK = Bnf.init {poly = Nf.pol center, prec = 128, tech = NONE}
                val fctxK = Nf.fieldCtx center
                val rCtxK = #ring fctxK
                val dFacs = #factors (FactorInt.factorInt (IntInf.fromInt d))
                fun findAutFastModP (polK : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly option =
                  let
                    val degP = PolyCtx.degree polK
                  in
                    if degP < 2 orelse degP > 6 then NONE
                    else
                      let
                        val n = Nf.degree center
                        val tPoly = Nf.pol center
                        val tDeriv = IntPoly.deriv tPoly
                        val tCoeffs = IntPoly.toCoeffs tPoly
                        val tDCoeffs = IntPoly.toCoeffs tDeriv
                        val clearPairs = Vector.tabulate (degP + 1, fn j =>
                          RatPoly.clearDenom (Nf.basisToAlg (center, Vector.sub (polK, j))))
                        val badDen = Vector.foldl (fn ((_, d), acc) => lcmInf (acc, d)) oneI clearPairs
                        fun evalVecMod (cs : IntInf.int vector, x : IntInf.int, m : IntInf.int) : IntInf.int =
                          let
                            fun go (i, acc) =
                              if i < 0 then acc
                              else go (i - 1, modPos (IntInf.+ (IntInf.* (acc, x), Vector.sub (cs, i)), m))
                          in
                            go (Vector.length cs - 1, zeroI)
                          end
                        fun evalDerivVecMod (cs : IntInf.int vector, x : IntInf.int, m : IntInf.int) : IntInf.int =
                          let
                            fun go (i, acc) =
                              if i < 1 then acc
                              else go (i - 1, modPos (IntInf.+ (IntInf.* (acc, x),
                                     IntInf.* (IntInf.fromInt i, Vector.sub (cs, i))), m))
                          in
                            go (Vector.length cs - 1, zeroI)
                          end
                        fun evalPolKMod (x : IntInf.int, m : IntInf.int) : IntInf.int vector =
                          Vector.map (fn (ip, d) =>
                            let
                              val v = evalVecMod (IntPoly.toCoeffs ip, x, m)
                              val dInv = invMod ("CsAlg.findAutFast", d, m)
                            in
                              modPos (IntInf.* (v, dInv), m)
                            end) clearPairs
                        fun findSplittingPrime (pInt : int) : (IntInf.int * IntInf.int * IntInf.int list) option =
                          if pInt > 400 then NONE
                          else
                            let val p = IntInf.fromInt pInt in
                              if not (Prime.isPrime p) orelse
                                 IntInf.rem (dKAbs, p) = zeroI orelse
                                 IntInf.rem (badDen, p) = zeroI then
                                findSplittingPrime (pInt + 1)
                              else
                                let
                                  fun findX0s (xInt : int, acc : IntInf.int list) =
                                    if xInt >= pInt then List.rev acc
                                    else
                                      let val x = IntInf.fromInt xInt in
                                        if evalVecMod (tCoeffs, x, p) = zeroI andalso
                                           evalVecMod (tDCoeffs, x, p) <> zeroI then
                                          findX0s (xInt + 1, x :: acc)
                                        else findX0s (xInt + 1, acc)
                                      end
                                  fun tryX0s [] = findSplittingPrime (pInt + 1)
                                    | tryX0s (x0 :: rest) =
                                        let
                                          val polP = evalPolKMod (x0, p)
                                          fun findRts (yInt : int, acc : IntInf.int list) =
                                            if yInt >= pInt then List.rev acc
                                            else
                                              let val y = IntInf.fromInt yInt in
                                                if evalVecMod (polP, y, p) = zeroI andalso
                                                   evalDerivVecMod (polP, y, p) <> zeroI then
                                                  findRts (yInt + 1, y :: acc)
                                                else findRts (yInt + 1, acc)
                                              end
                                          val rts = findRts (0, [])
                                        in
                                          if List.length rts = degP then SOME (p, x0, rts)
                                          else tryX0s rest
                                        end
                                in
                                  tryX0s (findX0s (0, []))
                                end
                            end
                      in
                        case findSplittingPrime 2 of
                          NONE => NONE
                        | SOME (p, x0, r0s) =>
                            let
                              val targetM = powInf (IntInf.fromInt 10, 40 * n + 80)
                              fun liftRoot (csFn : IntInf.int -> IntInf.int vector,
                                            dCsFn : IntInf.int -> IntInf.int vector,
                                            rInit : IntInf.int) : IntInf.int * IntInf.int =
                                let
                                  fun go (rCur : IntInf.int, mCur : IntInf.int) =
                                    if IntInf.>= (mCur, targetM) then (rCur, mCur)
                                    else
                                      let
                                        val mNext = IntInf.* (mCur, mCur)
                                        val fx = evalVecMod (csFn mNext, rCur, mNext)
                                        val dfx = evalDerivVecMod (dCsFn mNext, rCur, mNext)
                                        val invDf = invMod ("CsAlg.findAutFast.lift", dfx, mNext)
                                        val rNext = modPos (IntInf.- (rCur, IntInf.* (fx, invDf)), mNext)
                                      in
                                        go (rNext, mNext)
                                      end
                                in
                                  go (rInit, p)
                                end
                              val (xMod, bigM) = liftRoot (fn _ => tCoeffs, fn _ => tCoeffs, x0)
                              val polModM = evalPolKMod (xMod, bigM)
                              val alphas = Vector.fromList (List.map (fn r0 =>
                                #1 (liftRoot (fn _ => polModM, fn _ => polModM, r0))) r0s)
                              (* Lagrange numerator factors q_j(y) = prod_{t<>j} (y - alpha_t) mod bigM *)
                              fun mulLinear (cs : IntInf.int vector, a : IntInf.int) : IntInf.int vector =
                                let val len = Vector.length cs in
                                  Vector.tabulate (len + 1, fn i =>
                                    let
                                      val hi = if i > 0 then Vector.sub (cs, i - 1) else zeroI
                                      val lo = if i < len then IntInf.* (IntInf.~ a, Vector.sub (cs, i)) else zeroI
                                    in
                                      modPos (IntInf.+ (hi, lo), bigM)
                                    end)
                                end
                              val fullProd = Vector.foldl (fn (a, acc) => mulLinear (acc, a))
                                               (Vector.fromList [oneI]) alphas
                              val qPolys = Vector.tabulate (degP, fn j =>
                                let
                                  val aj = Vector.sub (alphas, j)
                                  val arr = Array.array (degP, zeroI)
                                  fun syn (i, rem) =
                                    if i < 0 then ()
                                    else
                                      let val v = modPos (IntInf.+ (Vector.sub (fullProd, i + 1), IntInf.* (aj, rem)), bigM) in
                                        Array.update (arr, i, v);
                                        syn (i - 1, v)
                                      end
                                  val () = syn (degP - 1, zeroI)
                                  fun denProd (t, acc) =
                                    if t >= degP then acc
                                    else if t = j then denProd (t + 1, acc)
                                    else denProd (t + 1, modPos (IntInf.* (acc, IntInf.- (aj, Vector.sub (alphas, t))), bigM))
                                  val invDen = invMod ("CsAlg.findAutFast.lagr", denProd (0, oneI), bigM)
                                in
                                  Vector.tabulate (degP, fn i => modPos (IntInf.* (Array.sub (arr, i), invDen), bigM))
                                end)
                              fun recoverK (cMod : IntInf.int) : Nf.elt option =
                                let
                                  val xpows =
                                    let
                                      val arr = Array.array (n, oneI)
                                      fun fill i =
                                        if i >= n then Array.vector arr
                                        else (Array.update (arr, i, modPos (IntInf.* (Array.sub (arr, i - 1), xMod), bigM));
                                              fill (i + 1))
                                    in
                                      fill 1
                                    end
                                  val bMat = IntMat.tabulate (n + 2, n + 2, fn (row, col) =>
                                    if row = 0 then
                                      if col = 0 then bigM
                                      else if col <= n then Vector.sub (xpows, col - 1)
                                      else modPos (IntInf.~ cMod, bigM)
                                    else if col = row then oneI
                                    else zeroI)
                                  val uMat = colLll (Rational.make (threeI, IntInf.fromInt 4), bMat)
                                  val red = IntMat.mul (bMat, uMat)
                                  fun findCol col =
                                    if col >= n + 2 then NONE
                                    else if IntMat.sub (red, 0, col) = zeroI andalso
                                            IntMat.sub (red, n + 1, col) <> zeroI then
                                      let
                                        val den = IntMat.sub (red, n + 1, col)
                                        val rp = RatPoly.fromCoeffs (Vector.tabulate (n, fn i =>
                                          Rational.make (IntMat.sub (red, 1 + i, col), den)))
                                      in
                                        SOME (Nf.algToBasis (center, rp))
                                      end
                                    else findCol (col + 1)
                                in
                                  findCol 0
                                end
                              (* Generate canonical d-cycles (0, p_1, ..., p_{d-1}) with p_1 < p_{d-1} *)
                              fun genCycles () : int vector list =
                                let
                                  val rest0 = List.tabulate (degP - 1, fn i => i + 1)
                                  fun perms [] = [[]]
                                    | perms xs = List.concat (List.map (fn x =>
                                        List.map (fn p => x :: p)
                                          (perms (List.filter (fn y => y <> x) xs))) xs)
                                in
                                  List.mapPartial (fn p =>
                                    if degP = 2 orelse List.hd p < List.last p then
                                      let
                                        val cycList = 0 :: p
                                        val nextArr = Array.array (degP, 0)
                                        fun setEdges [] = ()
                                          | setEdges [lastV] = Array.update (nextArr, lastV, 0)
                                          | setEdges (a :: (b :: rest)) =
                                              (Array.update (nextArr, a, b); setEdges (b :: rest))
                                      in
                                        setEdges cycList;
                                        SOME (Array.vector nextArr)
                                      end
                                    else NONE) (perms rest0)
                                end
                              val yP = kPolyNormalize (center, Vector.fromList [Nf.zero center, Nf.one center])
                              fun tryCycle (nextVec : int vector) : Nf.elt PolyCtx.poly option =
                                let
                                  val aModCoeffs = Vector.tabulate (degP, fn k =>
                                    let
                                      fun sumJ (j, acc) =
                                        if j >= degP then acc
                                        else
                                          let
                                            val targetA = Vector.sub (alphas, Vector.sub (nextVec, j))
                                            val qjk = Vector.sub (Vector.sub (qPolys, j), k)
                                          in
                                            sumJ (j + 1, modPos (IntInf.+ (acc, IntInf.* (targetA, qjk)), bigM))
                                          end
                                    in
                                      sumJ (0, zeroI)
                                    end)
                                  fun recAll (k, acc) =
                                    if k >= degP then SOME (kPolyNormalize (center, Vector.fromList (List.rev acc)))
                                    else
                                      case recoverK (Vector.sub (aModCoeffs, k)) of
                                        NONE => NONE
                                      | SOME cK => recAll (k + 1, cK :: acc)
                                in
                                  case recAll (0, []) of
                                    NONE => NONE
                                  | SOME candAut =>
                                      if candAut = yP then NONE
                                      else
                                        let
                                          val remCheck = kPolySubstMod (center, polK, candAut, polK)
                                        in
                                          if Vector.length remCheck > 0 then NONE
                                          else
                                            let
                                              val ap = buildAutPows (center, polK, candAut, degP)
                                              val fixesK = Vector.sub (ap, degP) = yP
                                              val isGen = fixesK andalso
                                                let
                                                  fun chk j =
                                                    if j >= degP then true
                                                    else if Vector.sub (ap, j) = yP then false
                                                    else chk (j + 1)
                                                in
                                                  chk 1
                                                end
                                            in
                                              if isGen then SOME candAut else NONE
                                            end
                                        end
                                end
                              fun tryAll [] = NONE
                                | tryAll (c :: rest) =
                                    case tryCycle c of
                                      SOME a => SOME a
                                    | NONE => tryAll rest
                            in
                              tryAll (genCycles ())
                            end
                      end
                  end
                fun findAutForRelPoly (polK : Nf.elt PolyCtx.poly) : Rnf.t option * Nf.elt PolyCtx.poly =
                  case findAutFastModP polK of
                    SOME autK => (NONE, autK)
                  | NONE =>
                      let
                        val degP = PolyCtx.degree polK
                        val rnf = Rnf.init (center, polK)
                        val absL = Rnf.absNf rnf
                        val relPEmb = Vector.map (fn c => Rnf.eltRelToAbs (rnf, Rnf.eltUp (rnf, c))) polK
                        val rootsAbs = Nf.rootsPoly (absL, relPEmb)
                        val yP = kPolyNormalize (center, Vector.fromList [Nf.zero center, Nf.one center])
                        fun findKAut [] =
                              MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                                "failed to find cyclic automorphism of relative splitting field")
                          | findKAut (rtAbs :: rest) =
                              let
                                val imgRel = Rnf.basisToAlg (rnf, Rnf.eltAbsToRel (rnf, rtAbs))
                              in
                                if imgRel = yP then findKAut rest
                                else
                                  let
                                    val ap = buildAutPows (center, polK, imgRel, degP)
                                    val fixesK = Vector.sub (ap, degP) = yP
                                    val isGen = fixesK andalso
                                      let
                                        fun chk j =
                                          if j >= degP then true
                                          else if Vector.sub (ap, j) = yP then false
                                          else chk (j + 1)
                                      in
                                        chk 1
                                      end
                                  in
                                    if isGen then imgRel else findKAut rest
                                  end
                              end
                      in
                        (SOME rnf, findKAut rootsAbs)
                      end
                fun redModIdl (x : Nf.elt, mIdl : Ideal.t) : Nf.elt =
                  let
                    val (hMat, _) = Ideal.toMatrix mIdl
                    val lllU = colLll (Rational.make (threeI, IntInf.fromInt 4), hMat)
                    val bMat = IntMat.mul (hMat, lllU)
                    val n = Nf.degree center
                    val xCs = Nf.toCoords x
                  in
                    if Vector.exists (fn r => Rational.den r <> oneI) xCs then x
                    else
                      let
                        val bRat = RatMat.fromRows (Vector.tabulate (n, fn r =>
                          Vector.tabulate (n, fn c => Rational.fromIntInf (IntMat.sub (bMat, r, c)))))
                        val xCol = RatMat.fromRows (Vector.tabulate (n, fn r => Vector.fromList [Vector.sub (xCs, r)]))
                      in
                        case RatMat.solveRightOpt (bRat, xCol) of
                          NONE => x
                        | SOME sol =>
                            let
                              val qVec = Vector.tabulate (n, fn i => Rational.round (RatMat.sub (sol, i, 0)))
                            in
                              Nf.fromCoords (Vector.tabulate (n, fn i =>
                                let
                                  fun sumJ (j, acc) =
                                    if j >= n then acc
                                    else sumJ (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (bMat, i, j), Vector.sub (qVec, j))))
                                in
                                  Rational.fromIntInf (IntInf.- (Rational.num (Vector.sub (xCs, i)), sumJ (0, zeroI)))
                                end))
                            end
                      end
                  end
                fun buildQuadOverK (reqs : (Nf.prime_ideal * int) list)
                      : Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly * Rnf.t option =
                  let
                    val neg1K = Nf.eltSub (center, Nf.zero center, Nf.one center)
                    val fourK = intToNf (center, IntInf.fromInt 4)
                    val congs0 = List.map (fn (pr, _) =>
                      let
                        val mp = Nf.modPrInit (center, pr)
                        val ff = residueFieldFromNfModPr (center, pr, mp)
                      in
                        if #p pr = twoI then
                          let
                            val fDeg = #f pr
                            val gFF = FiniteField.gen ff
                            fun traceFF (x : FiniteField.elt) : FiniteField.elt =
                              let
                                fun go (j, cur, acc) =
                                  if j >= fDeg then acc
                                  else go (j + 1, FiniteField.mul (ff, cur, cur), FiniteField.add (ff, acc, cur))
                              in
                                go (0, x, FiniteField.zero ff)
                              end
                            fun pickC (j : int, cur : FiniteField.elt) : FiniteField.elt =
                              if not (FiniteField.isZero (traceFF cur)) then cur
                              else if j + 1 >= fDeg then
                                MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                                  "failed to find trace-1 residue element at 2")
                              else pickC (j + 1, FiniteField.mul (ff, cur, gFF))
                            val cFF = pickC (0, FiniteField.one ff)
                            val cLift = Nf.modPrLift (center, cFF, mp)
                            val uPr = Nf.eltSub (center, Nf.one center, Nf.eltMul (center, fourK, cLift))
                          in
                            (pr, 2 * #e pr + 1, uPr)
                          end
                        else
                          let
                            val {gen = gPrim, ...} = FiniteField.primRoot ff
                          in
                            (pr, 1, Nf.modPrLift (center, gPrim, mp))
                          end
                      end) reqs
                    val congs =
                      if not (List.null congs0) orelse hasInfRam then congs0
                      else
                        let
                          fun findOddPr (pInt : int) =
                            let val p = IntInf.fromInt pInt in
                              if not (Prime.isPrime p) then findOddPr (pInt + 1)
                              else List.hd (Ideal.primeDec (center, p, NONE))
                            end
                          val pr = findOddPr 3
                          val mp = Nf.modPrInit (center, pr)
                          val ff = residueFieldFromNfModPr (center, pr, mp)
                          val {gen = gPrim, ...} = FiniteField.primRoot ff
                        in
                          [(pr, 1, Nf.modPrLift (center, gPrim, mp))]
                        end
                    val targetSigns = Vector.tabulate (r1, fn i =>
                      if Vector.sub (rHasseNorm, i) <> 0 then ~1 else 1)
                    val mQuad = List.foldl (fn ((pr, e, _), acc) =>
                      Ideal.mul (center, acc, Ideal.pow (center, Ideal.fromPrime (center, pr), IntInf.fromInt e)))
                      (Ideal.fromInt (center, oneI)) congs
                    val uRaw = Ideal.chinese (center, congs, if r1 = 0 then NONE else SOME targetSigns)
                    val uRed = redModIdl (uRaw, mQuad)
                    val u =
                      if r1 = 0 then uRed
                      else if Nf.eltSign (center, uRed) = targetSigns then uRed
                      else uRaw
                    val pol2 = kPolyNormalize (center, Vector.fromList [
                      Nf.eltSub (center, Nf.zero center, u), Nf.zero center, Nf.one center])
                    val aut2 = kPolyNormalize (center, Vector.fromList [Nf.zero center, neg1K])
                  in
                    (pol2, aut2, NONE)
                  end
                fun buildShanksCubicOpt (reqs : (Nf.prime_ideal * int) list)
                      : (Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly * Rnf.t option) option =
                  let
                    val effReqs =
                      if not (List.null reqs) then reqs
                      else
                        let
                          fun findOdd (pInt : int) =
                            let val p = IntInf.fromInt pInt in
                              if not (Prime.isPrime p) then findOdd (pInt + 1)
                              else [(List.hd (Ideal.primeDec (center, p, NONE)), 3)]
                            end
                        in
                          findOdd 5
                        end
                    val tCongsOpt = List.foldl (fn ((pr, _), accOpt) =>
                      case accOpt of
                        NONE => NONE
                      | SOME acc =>
                          let
                            val mp = Nf.modPrInit (center, pr)
                            val ff = residueFieldFromNfModPr (center, pr, mp)
                            val ffCtx = FiniteField.finiteFieldCtx ff
                            val threeFF = FiniteField.ofInt (ff, threeI)
                            val neg1FF = FiniteField.neg (ff, FiniteField.one ff)
                            val p = #p pr
                            val fDeg = #f pr
                            fun tryT (rng : Random.gen, tries : int) : Nf.elt option =
                              if tries <= 0 then NONE
                              else
                                let
                                  fun randCoeffs (j, r, accC) =
                                    if j >= fDeg then (Vector.fromList (List.rev accC), r)
                                    else
                                      let val (w, r') = Random.word64 r in
                                        randCoeffs (j + 1, r',
                                          IntInf.mod (IntInf.fromLarge (Word64.toLargeInt w), p) :: accC)
                                      end
                                  val (cs, rng') = randCoeffs (0, rng, [])
                                  val tFF = FiniteField.fromCoeffs (ff, cs)
                                  val c1 = FiniteField.neg (ff, FiniteField.add (ff, tFF, threeFF))
                                  val c2 = FiniteField.neg (ff, tFF)
                                  val polFF = Vector.fromList [neg1FF, c1, c2, FiniteField.one ff]
                                in
                                  if PolyCtx.isIrreducibleFiniteField ffCtx polFF then
                                    SOME (Nf.modPrLift (center, tFF, mp))
                                  else tryT (rng', tries - 1)
                                end
                          in
                            case tryT (Random.fromSeed 0w31415, 64) of
                              SOME tPr => SOME ((pr, 1, tPr) :: acc)
                            | NONE => NONE
                          end) (SOME []) effReqs
                  in
                    case tCongsOpt of
                      NONE => NONE
                    | SOME tCongs =>
                        let
                          val tVal =
                            if List.null tCongs then Nf.zero center
                            else
                              let
                                val mSh = List.foldl (fn ((pr, e, _), acc) =>
                                  Ideal.mul (center, acc, Ideal.pow (center, Ideal.fromPrime (center, pr), IntInf.fromInt e)))
                                  (Ideal.fromInt (center, oneI)) tCongs
                              in
                                redModIdl (Ideal.chinese (center, tCongs, NONE), mSh)
                              end
                          val oneK = Nf.one center
                          val twoK = intToNf (center, twoI)
                          val threeK = intToNf (center, threeI)
                          val neg1K = Nf.eltSub (center, Nf.zero center, oneK)
                          val relPoly = PolyCtx.normalize rCtxK (Vector.fromList [
                            neg1K,
                            Nf.eltSub (center, Nf.zero center, Nf.eltAdd (center, tVal, threeK)),
                            Nf.eltSub (center, Nf.zero center, tVal),
                            oneK
                          ])
                          val autK = PolyCtx.normalize rCtxK (Vector.fromList [
                            Nf.eltSub (center, Nf.zero center, twoK),
                            Nf.eltSub (center, Nf.zero center, Nf.eltAdd (center, tVal, oneK)),
                            oneK
                          ])
                        in
                          SOME (relPoly, autK, NONE)
                        end
                  end
                fun grunwaldWangClean (reqs : (Nf.prime_ideal * int) list, ellInf : IntInf.int,
                                       needInf : bool, qPowInt : int) : Nf.elt PolyCtx.poly option =
                  let
                    val kBnf = Bnf.nf bnfK
                    val reqsBnf = List.map (fn (pr, dReq) => (convertPrime (center, kBnf, pr), dReq)) reqs
                    val qPow = IntInf.fromInt qPowInt
                    val archZero = Vector.tabulate (r1, fn _ => false)
                    val archMaskAll = Vector.tabulate (r1, fn _ => true)
                    val reqPrimesBnf = List.map #1 reqsBnf
                    val auxPrimes =
                      let
                        fun collect (pInt : int, acc : Ideal.t list) =
                          if pInt > 400 orelse List.length acc >= 16 then acc
                          else
                            let val p = IntInf.fromInt pInt in
                              if not (Prime.isPrime p) then collect (pInt + 1, acc)
                              else
                                let
                                  val prs = Ideal.primeDec (kBnf, p, NONE)
                                  val good = List.filter (fn pr =>
                                    not (List.exists (fn q => isSamePrime (kBnf, q, pr)) reqPrimesBnf) andalso
                                    IntInf.rem (IntInf.- (powInf (p, #f pr), oneI), qPow) = zeroI) prs
                                  val idls = List.map (fn pr => Ideal.fromPrime (kBnf, pr)) good
                                in
                                  collect (pInt + 1, acc @ idls)
                                end
                            end
                      in
                        collect (2, [])
                      end
                    fun tryModulusMask (archMask : bool vector, checkCondArch : bool, fIdl : Ideal.t)
                          : Nf.elt PolyCtx.poly option =
                      let
                        val r = Bnr.init (bnfK, (fIdl, archMask), false)
                        val grp = Bnr.group r
                        val cyc = AbelianGroup.invariants grp
                        val rRank = List.length cyc
                      in
                        if rRank = 0 orelse IntInf.rem (List.last cyc, qPow) <> zeroI then NONE
                        else
                          let
                            val locData = List.map (fn (pr, dReq) =>
                              (dReq, #coords (Bnr.isPrincipal (r, Ideal.fromPrime (kBnf, pr))))) reqsBnf
                            val cycVec = Vector.fromList cyc
                            val steps = Vector.tabulate (rRank, fn i =>
                              let val di = Vector.sub (cycVec, i) in
                                IntInf.quot (di, gcdInf (di, qPow))
                              end)
                            val maxExps = Vector.tabulate (rRank, fn i =>
                              IntInf.toInt (gcdInf (Vector.sub (cycVec, i), qPow)))
                            fun buildCand (coords : int list) : AbelianGroup.char_elem =
                              List.tabulate (rRank, fn i =>
                                IntInf.mod (IntInf.* (IntInf.fromInt (List.nth (coords, i)),
                                                      Vector.sub (steps, i)),
                                            Vector.sub (cycVec, i)))
                            val basisCands = List.tabulate (rRank, fn i =>
                              buildCand (List.tabulate (rRank, fn j => if i = j then 1 else 0)))
                            val pairCands = List.concat (List.tabulate (rRank, fn i =>
                              List.tabulate (rRank - i - 1, fn off =>
                                let val j = i + 1 + off in
                                  buildCand (List.tabulate (rRank, fn t =>
                                    if t = i orelse t = j then 1 else 0))
                                end)))
                            fun randCands (cnt : int, rng : Random.gen, acc : AbelianGroup.char_elem list) =
                              if cnt <= 0 then List.rev acc
                              else
                                let
                                  fun mk (i, g, cs) =
                                    if i >= rRank then (buildCand (List.rev cs), g)
                                    else
                                      let val (v, g') = Random.int (0, Vector.sub (maxExps, i) - 1) g in
                                        mk (i + 1, g', v :: cs)
                                      end
                                  val (c, rng') = mk (0, rng, [])
                                in
                                  randCands (cnt - 1, rng', c :: acc)
                                end
                            val cands = basisCands @ pairCands @ randCands (64, Random.fromSeed 0w779, [])
                            fun satisfiesChi (chi : AbelianGroup.char_elem) : Nf.elt PolyCtx.poly option =
                              if AbelianGroup.charOrder (grp, chi) <> qPow then NONE
                              else
                                let
                                  val locOk = List.all (fn (dReq, v) =>
                                    let
                                      val qVal = AbelianGroup.charEvalRational (grp, chi, v)
                                    in
                                      IntInf.rem (Rational.den qVal, IntInf.fromInt dReq) = zeroI
                                    end) locData
                                in
                                  if not locOk then NONE
                                  else
                                    let
                                      val hSub = AbelianGroup.charKer (grp, chi)
                                      val archOk =
                                        if not checkCondArch then true
                                        else
                                          let
                                            val (_, condArch) = Bnr.conductor (r, SOME hSub)
                                            fun chk i =
                                              if i >= r1 then true
                                              else if Vector.sub (rHasseNorm, i) <> 0 andalso
                                                      not (Vector.sub (condArch, i)) then false
                                              else chk (i + 1)
                                          in
                                            chk 0
                                          end
                                    in
                                      if not archOk then NONE
                                      else
                                        case Bnr.classField (r, SOME hSub) of
                                          [p] =>
                                            let
                                              val pConv = Vector.map (fn c => convertNfElt (kBnf, center, c)) p
                                            in
                                              SOME (makeMonicKPoly (center, pConv))
                                            end
                                        | _ => NONE
                                    end
                                end
                          in
                            let
                              fun findFirst [] = NONE
                                | findFirst (ch :: rest) =
                                    case satisfiesChi ch of
                                      SOME p => SOME p
                                    | NONE => findFirst rest
                            in
                              findFirst cands
                            end
                          end
                      end
                    val okIdl = Ideal.fromInt (kBnf, oneI)
                    val singleCands = okIdl :: auxPrimes
                    val pairPrefix = List.take (auxPrimes, Int.min (12, List.length auxPrimes))
                    val nPair = List.length pairPrefix
                    val allPairCands = List.concat (List.tabulate (nPair, fn i =>
                      List.tabulate (nPair - i - 1, fn off =>
                        Ideal.mul (kBnf, List.nth (pairPrefix, i), List.nth (pairPrefix, i + 1 + off)))))
                    fun tryList (archM, chkA, []) = NONE
                      | tryList (archM, chkA, f :: rest) =
                          case tryModulusMask (archM, chkA, f) of
                            SOME p => SOME p
                          | NONE => tryList (archM, chkA, rest)
                    val firstRes =
                      if needInf then tryList (archMaskAll, true, singleCands @ allPairCands)
                      else
                        case tryList (archZero, false, singleCands) of
                          SOME p => SOME p
                        | NONE =>
                            if ellInf = twoI andalso r1 > 0 then
                              (case tryList (archMaskAll, false, singleCands @ allPairCands) of
                                 SOME p => SOME p
                               | NONE => tryList (archZero, false, allPairCands))
                            else tryList (archZero, false, allPairCands)
                  in
                    case firstRes of
                      SOME p => SOME p
                    | NONE =>
                        if not needInf then
                          (SOME (makeMonicKPoly (center,
                            Bnr.grunwaldWang {baseNf = center, localExps = reqs, degree = qPowInt}))
                           handle MathError.Error _ => NONE)
                        else NONE
                  end
                fun buildDeg4CyclicOpt (reqs : (Nf.prime_ideal * int) list)
                      : (Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly * Rnf.t option) option =
                  let
                    val zeroK = Nf.zero center
                    val oneK = Nf.one center
                    val twoK = intToNf (center, twoI)
                    val fourK = intToNf (center, IntInf.fromInt 4)
                    fun solveDyadic (pr : Nf.prime_ideal) : (Nf.elt * Nf.elt) option =
                      let
                        val fDeg = #f pr
                        val eDeg = #e pr
                      in
                        if fDeg = 1 then SOME (oneK, oneK)
                        else if eDeg > 1 then NONE
                        else
                          let
                            val mp = Nf.modPrInit (center, pr)
                            val ff = residueFieldFromNfModPr (center, pr, mp)
                            val gFF = FiniteField.gen ff
                            fun traceFF (x : FiniteField.elt) : FiniteField.elt =
                              let
                                fun go (j, cur, acc) =
                                  if j >= fDeg then acc
                                  else go (j + 1, FiniteField.mul (ff, cur, cur), FiniteField.add (ff, acc, cur))
                              in
                                go (0, x, FiniteField.zero ff)
                              end
                            fun mMul c ((a1, b1), (a2, b2)) =
                              let
                                val a1a2 = Nf.eltMul (center, a1, a2)
                                val b1b2 = Nf.eltMul (center, b1, b2)
                                val a1b2 = Nf.eltMul (center, a1, b2)
                                val b1a2 = Nf.eltMul (center, b1, a2)
                              in
                                (Nf.eltAdd (center, a1a2, Nf.eltMul (center, c, b1b2)),
                                 Nf.eltAdd (center, Nf.eltAdd (center, a1b2, b1a2), b1b2))
                              end
                            fun mNorm c (a, b) =
                              Nf.eltSub (center, Nf.eltAdd (center, Nf.eltMul (center, a, a), Nf.eltMul (center, a, b)),
                                           Nf.eltMul (center, c, Nf.eltMul (center, b, b)))
                            fun mConj (a, b) = (Nf.eltAdd (center, a, b), Nf.eltSub (center, zeroK, b))
                            fun tryW (wFF : FiniteField.elt) : (Nf.elt * Nf.elt) option =
                              let
                                val w = Nf.modPrLift (center, wFF, mp)
                                val c = Nf.eltMul (center, w, w)
                                val wInv = Nf.eltDiv (center, oneK, w)
                                val z = (Nf.eltMul (center,
                                  Nf.eltSub (center, Nf.eltSub (center, zeroK, oneK), Nf.eltMul (center, twoK, c)), wInv), wInv)
                                val wFFInv = FiniteField.inv (ff, wFF)
                                val cFF = FiniteField.mul (ff, wFF, wFF)
                                fun kmMul ((x1, y1), (x2, y2)) =
                                  let val yy = FiniteField.mul (ff, y1, y2) in
                                    (FiniteField.add (ff, FiniteField.mul (ff, x1, x2), FiniteField.mul (ff, cFF, yy)),
                                     FiniteField.add (ff, FiniteField.add (ff, FiniteField.mul (ff, x1, y2),
                                       FiniteField.mul (ff, y1, x2)), yy))
                                  end
                                fun kmPow2 (xy, t) =
                                  if t <= 0 then xy else kmPow2 (kmMul (xy, xy), t - 1)
                                val (e0a, e0b) = kmPow2 ((wFFInv, wFFInv), 2 * fDeg - 1)
                                val eta0 = (Nf.modPrLift (center, e0a, mp), Nf.modPrLift (center, e0b, mp))
                                val eta0Sq = mMul c (eta0, eta0)
                                val nrm = mNorm c eta0Sq
                                val (ca, cb) = mConj eta0Sq
                                val (qa, qb) = mMul c (z, (Nf.eltDiv (center, ca, nrm), Nf.eltDiv (center, cb, nrm)))
                                val qaM1 = Nf.eltSub (center, qa, oneK)
                              in
                                if qaM1 <> zeroK andalso
                                   Option.getOpt (Nf.eltVal (center, qaM1, pr), 99) < eDeg then NONE
                                else
                                  let
                                    val r0FF = Nf.modPr (center, Nf.eltDiv (center, qaM1, twoK), mp)
                                    val r0 = Nf.modPrLift (center, r0FF, mp)
                                    val s0 = Nf.eltAdd (center, oneK, Nf.eltMul (center, twoK, r0))
                                    val (sQa, sQb) = (Nf.eltMul (center, s0, qa), Nf.eltMul (center, s0, qb))
                                    val okV =
                                      (Nf.eltSub (center, sQa, oneK) = zeroK orelse
                                       Option.getOpt (Nf.eltVal (center, Nf.eltSub (center, sQa, oneK), pr), 99) >= 2 * eDeg)
                                      andalso
                                      (sQb = zeroK orelse Option.getOpt (Nf.eltVal (center, sQb, pr), 99) >= 2 * eDeg)
                                  in
                                    if not okV then NONE
                                    else
                                      let val muB = Nf.modPr (center, Nf.eltDiv (center, sQb, fourK), mp) in
                                        if not (FiniteField.isZero (traceFF muB)) then SOME (w, s0)
                                        else NONE
                                      end
                                  end
                              end
                            val lim = if fDeg >= 6 then 64 else IntInf.toInt (powInf (twoI, fDeg))
                            fun searchW (j, cur) =
                              if j >= lim then NONE
                              else if not (FiniteField.isZero (traceFF cur)) then
                                case tryW cur of
                                  SOME res => SOME res
                                | NONE => searchW (j + 1, FiniteField.mul (ff, cur, gFF))
                              else searchW (j + 1, FiniteField.mul (ff, cur, gFF))
                          in
                            searchW (0, FiniteField.one ff)
                          end
                      end
                    fun isOddNonSqD (dVal : Nf.elt, pr : Nf.prime_ideal) : bool =
                      let
                        val mp = Nf.modPrInit (center, pr)
                        val ff = residueFieldFromNfModPr (center, pr, mp)
                        val dFF = Nf.modPr (center, dVal, mp)
                        val uFF = FiniteField.add (ff, FiniteField.one ff, FiniteField.mul (ff, dFF, dFF))
                        val qOrd = IntInf.- (powInf (#p pr, #f pr), oneI)
                        val expSq = IntInf.quot (qOrd, twoI)
                      in
                        not (FiniteField.isZero uFF) andalso
                        FiniteField.pow (ff, uFF, expSq) <> FiniteField.one ff
                      end
                    val neg2K = Nf.eltSub (center, zeroK, twoK)
                    fun buildCongs ([], numAcc, denAcc, zAcc) = SOME (numAcc, denAcc, zAcc)
                      | buildCongs ((pr, _) :: rest, numAcc, denAcc, zAcc) =
                          if #p pr = twoI then
                            case solveDyadic pr of
                              NONE => NONE
                            | SOME (w, s0) =>
                                let
                                  val pw = 2 * (#e pr) + 2
                                  val twoW = Nf.eltMul (center, twoK, w)
                                  val zPr = Nf.eltMul (center, Nf.eltMul (center, neg2K, w), s0)
                                in
                                  buildCongs (rest, (pr, pw, oneK) :: numAcc, (pr, pw, twoW) :: denAcc, (pr, pw, zPr) :: zAcc)
                                end
                          else
                            let
                              val mp = Nf.modPrInit (center, pr)
                              val ff = residueFieldFromNfModPr (center, pr, mp)
                              val {gen = gPrim, ...} = FiniteField.primRoot ff
                              val qOrd = IntInf.- (powInf (#p pr, #f pr), oneI)
                              val expSq = IntInf.quot (qOrd, twoI)
                              fun isSq (u : FiniteField.elt) : bool =
                                FiniteField.isZero u orelse
                                FiniteField.pow (ff, u, expSq) = FiniteField.one ff
                              fun findD (j : int, cur : FiniteField.elt) : Nf.elt =
                                let
                                  val u = FiniteField.add (ff, FiniteField.one ff, FiniteField.mul (ff, cur, cur))
                                in
                                  if not (isSq u) then Nf.modPrLift (center, cur, mp)
                                  else if j > 500 then
                                    MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                                      "failed to find non-square 1+d^2 mod pr")
                                  else findD (j + 1, FiniteField.mul (ff, cur, gPrim))
                                end
                              val dPr = findD (0, FiniteField.one ff)
                            in
                              buildCongs (rest, (pr, 1, dPr) :: numAcc, (pr, 1, oneK) :: denAcc, (pr, 1, oneK) :: zAcc)
                            end
                    val effReqs =
                      if not (List.null reqs) then reqs
                      else
                        let
                          fun findOdd (pInt : int) =
                            let val p = IntInf.fromInt pInt in
                              if not (Prime.isPrime p) then findOdd (pInt + 1)
                              else [(List.hd (Ideal.primeDec (center, p, NONE)), 4)]
                            end
                        in
                          findOdd 3
                        end
                    val (dyReqs, oddReqs) = List.partition (fn (pr, _) => #p pr = twoI) effReqs
                    fun makeFromDZ (dVal : Nf.elt, z0Val : Nf.elt) =
                      let
                        val dSq = Nf.eltMul (center, dVal, dVal)
                        val tVal = Nf.eltAdd (center, oneK, dSq)
                        val aVal = Nf.eltMul (center, tVal, z0Val)
                        val bVal = Nf.eltMul (center, aVal, z0Val)
                        val neg2a = Nf.eltSub (center, zeroK, Nf.eltMul (center, twoK, aVal))
                        val pol4 = PolyCtx.normalize rCtxK (Vector.fromList [bVal, zeroK, neg2a, zeroK, oneK])
                        val c1 = Nf.eltDiv (center, Nf.eltSub (center, zeroK, Nf.eltAdd (center, oneK, Nf.eltMul (center, twoK, dSq))), dVal)
                        val c3 = Nf.eltDiv (center, oneK, Nf.eltMul (center, z0Val, dVal))
                        val aut4 = PolyCtx.normalize rCtxK (Vector.fromList [zeroK, c1, zeroK, c3])
                      in
                        (pol4, aut4, NONE)
                      end
                    (* Fast single-dyadic shortcut: keep z0 and denD = 2*w tiny, scan small 4*pi2 perturbations for odd primes *)
                    val pureDyOpt =
                      case dyReqs of
                        [(pr2, _)] =>
                          (case solveDyadic pr2 of
                             SOME (w, s0) =>
                               let
                                 val nDeg = Nf.degree center
                                 val pi2 = if #e pr2 = 1 then oneK else findUniformizer (center, pr2)
                                 val fourPi = Nf.eltMul (center, fourK, pi2)
                                 val twoW = Nf.eltMul (center, twoK, w)
                                 fun findGoodZ0 (tInt : int) : Nf.elt option =
                                   if tInt > 16 then NONE
                                   else
                                     let
                                       val sCand = Nf.eltAdd (center, s0, Nf.eltMul (center, fourK, intToNf (center, IntInf.fromInt tInt)))
                                       val zCand = Nf.eltMul (center, Nf.eltMul (center, neg2K, w), sCand)
                                     in
                                       if List.all (fn (pr, _) => nfVal (center, zCand, pr) = 0) oddReqs then SOME zCand
                                       else findGoodZ0 (tInt + 1)
                                     end
                                 val smallPerturbs =
                                   let
                                     val basisVecs = List.tabulate (nDeg, fn i =>
                                       Nf.fromCoords (Vector.tabulate (nDeg, fn j =>
                                         if i = j then Rational.one else Rational.zero)))
                                     val negVecs = List.map (fn v => Nf.eltSub (center, zeroK, v)) basisVecs
                                     val sumVecs =
                                       if nDeg >= 2 then
                                         let val e0 = List.hd basisVecs in
                                           List.map (fn v => Nf.eltAdd (center, e0, v)) (List.tl basisVecs) @
                                           List.map (fn v => Nf.eltSub (center, e0, v)) (List.tl basisVecs)
                                         end
                                       else []
                                   in
                                     zeroK :: (basisVecs @ negVecs @ sumVecs)
                                   end
                                 fun findNumD [] = NONE
                                   | findNumD (g :: rest) =
                                       let
                                         val nCand = Nf.eltAdd (center, oneK, Nf.eltMul (center, fourPi, g))
                                         val dCand = Nf.eltDiv (center, nCand, twoW)
                                       in
                                         if List.all (fn (pr, _) => isOddNonSqD (dCand, pr)) oddReqs then SOME dCand
                                         else findNumD rest
                                       end
                               in
                                 if not (List.all (fn (pr, _) => nfVal (center, twoW, pr) = 0) oddReqs) then NONE
                                 else
                                   case (findGoodZ0 0, findNumD smallPerturbs) of
                                     (SOME z0Val, SOME dVal) => SOME (makeFromDZ (dVal, z0Val))
                                   | _ => NONE
                               end
                           | NONE => NONE)
                      | _ => NONE
                  in
                    case pureDyOpt of
                      SOME res => SOME res
                    | NONE =>
                        (case buildCongs (effReqs, [], [], []) of
                           NONE => NONE
                         | SOME (nCongs, dCongs, zCongs) =>
                             let
                               val mIdl = List.foldl (fn ((pr, pw, _), acc) =>
                                 Ideal.mul (center, acc, Ideal.pow (center, Ideal.fromPrime (center, pr), IntInf.fromInt pw)))
                                 (Ideal.fromInt (center, oneI)) zCongs
                               val numD = redModIdl (Ideal.chinese (center, nCongs, NONE), mIdl)
                               val denD = redModIdl (Ideal.chinese (center, dCongs, NONE), mIdl)
                               val dVal = Nf.eltDiv (center, numD, denD)
                               val z0Val = redModIdl (Ideal.chinese (center, zCongs, NONE), mIdl)
                             in
                               SOME (makeFromDZ (dVal, z0Val))
                             end)
                  end
                fun buildPrimaryCyclic (ellInf : IntInf.int, kExp : int)
                      : Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly * Rnf.t option =
                  let
                    val qi = IntInf.toInt (powInf (ellInf, kExp))
                    val reqs = List.mapPartial (fn (pr, h) =>
                      let val req = qi div gcdInt (qi, h) in
                        if req > 1 then SOME (pr, req) else NONE
                      end) finClean
                    val needInf = (ellInf = twoI) andalso hasInfRam
                  in
                    if qi = 2 then buildQuadOverK reqs
                    else
                      case findCycQFor (qi, reqs, needInf, 1 + qi, 400) of
                        SOME q =>
                          let val (polQ, autQ) = cyclotomicSubfield (qi, q) in
                            (ratPolyToKPoly (center, polQ), ratPolyToKPoly (center, autQ), NONE)
                          end
                      | NONE =>
                          let
                            fun fallbackGW () =
                              case grunwaldWangClean (reqs, ellInf, needInf, qi) of
                                SOME polRaw =>
                                  let val (rnfOpt, autP) = findAutForRelPoly polRaw in
                                    (polRaw, autP, rnfOpt)
                                  end
                              | NONE =>
                                  MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                                    "failed to construct cyclic splitting field over K")
                          in
                            if qi = 3 andalso not needInf then
                              (case buildShanksCubicOpt reqs of
                                 SOME res => res
                               | NONE => fallbackGW ())
                            else if qi = 4 andalso not needInf then
                              (case grunwaldWangClean (reqs, ellInf, false, 4) of
                                 SOME polRaw =>
                                   (case findAutFastModP polRaw of
                                      SOME autP => (polRaw, autP, NONE)
                                    | NONE =>
                                        (case buildDeg4CyclicOpt reqs of
                                           SOME res => res
                                         | NONE =>
                                             let val (rnfOpt, autP) = findAutForRelPoly polRaw in
                                               (polRaw, autP, rnfOpt)
                                             end))
                               | NONE =>
                                   (case buildDeg4CyclicOpt reqs of
                                      SOME res => res
                                    | NONE =>
                                        MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                                          "failed to construct cyclic degree-4 splitting field over K")))
                            else fallbackGW ()
                          end
                  end
                fun relCompositumWithAut ((p1 : Nf.elt PolyCtx.poly, a1 : Nf.elt PolyCtx.poly, d1 : int),
                                          (p2 : Nf.elt PolyCtx.poly, a2 : Nf.elt PolyCtx.poly, d2 : int))
                      : Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly * int =
                  let
                    val deg = d1 * d2
                    val xs = Vector.tabulate (deg + 1, fn i => intToNf (center, IntInf.fromInt i))
                    fun findPZ (cInt : int) =
                      if cInt > deg * deg + 10 then
                        MathError.raiseError (MathError.Domain, "CsAlg.initFromHasse",
                          "failed to find primitive element for relative compositum")
                      else
                        let
                          val cElt = intToNf (center, IntInf.fromInt cInt)
                          val cInv = #inv fctxK cElt
                          val ys = Vector.map (fn x0 =>
                            let
                              (* p2((x0 - y1) / c) has resultant proportional to prod (x0 - (y1 + c*y2)) *)
                              val arg = Vector.fromList [
                                Nf.eltMul (center, cInv, x0),
                                Nf.eltSub (center, Nf.zero center, cInv)
                              ]
                              fun evalP2 (j, acc) =
                                if j < 0 then acc
                                else
                                  let val cj = Vector.fromList [Vector.sub (p2, j)] in
                                    evalP2 (j - 1, PolyCtx.add rCtxK (PolyCtx.mul rCtxK (acc, arg), cj))
                                  end
                              val qy = evalP2 (d2, Vector.fromList [])
                            in
                              PolyCtx.resultant fctxK (p1, qy)
                            end) xs
                          val rPoly = makeMonicKPoly (center, PolyCtx.interpolate fctxK (xs, ys))
                          val g = PolyCtx.gcd fctxK (rPoly, PolyCtx.deriv rCtxK rPoly)
                        in
                          if PolyCtx.degree g = 0 then (cElt, rPoly)
                          else findPZ (cInt + 1)
                        end
                    val (cElt, pZ) = findPZ 1
                    (* Express y_1 in K[z]/(pZ) by inverting basis change z^m -> sum_{i,j} coeff * y_1^i y_2^j *)
                    val colsVec =
                      let
                        (* Element in K[y_1, y_2]/(p1, p2) as a d1 x d2 vector of Nf.elt *)
                        val initB = Array.array (deg, Nf.zero center)
                        val _ = Array.update (initB, 0, Nf.one center)
                        fun mulStep (cur : Nf.elt array) : Nf.elt array =
                          let
                            val next = Array.array (deg, Nf.zero center)
                            fun addTerm (i, j, v) =
                              if #isZero rCtxK v then ()
                              else
                                let val idx = i * d2 + j in
                                  Array.update (next, idx, Nf.eltAdd (center, Array.sub (next, idx), v))
                                end
                            fun loopI i =
                              if i >= d1 then ()
                              else
                                let
                                  fun loopJ j =
                                    if j >= d2 then ()
                                    else
                                      let val v = Array.sub (cur, i * d2 + j) in
                                        if #isZero rCtxK v then loopJ (j + 1)
                                        else
                                          let
                                            (* Multiply by y_1 *)
                                            val () =
                                              if i + 1 < d1 then addTerm (i + 1, j, v)
                                              else
                                                let
                                                  fun red1 r =
                                                    if r >= d1 then ()
                                                    else
                                                      let val pr = Vector.sub (p1, r) in
                                                        addTerm (r, j, Nf.eltSub (center, Nf.zero center, Nf.eltMul (center, v, pr)));
                                                        red1 (r + 1)
                                                      end
                                                in
                                                  red1 0
                                                end
                                            (* Multiply by cElt * y_2 *)
                                            val cv = Nf.eltMul (center, cElt, v)
                                            val () =
                                              if j + 1 < d2 then addTerm (i, j + 1, cv)
                                              else
                                                let
                                                  fun red2 r =
                                                    if r >= d2 then ()
                                                    else
                                                      let val pr = Vector.sub (p2, r) in
                                                        addTerm (i, r, Nf.eltSub (center, Nf.zero center, Nf.eltMul (center, cv, pr)));
                                                        red2 (r + 1)
                                                      end
                                                in
                                                  red2 0
                                                end
                                          in
                                            loopJ (j + 1)
                                          end
                                      end
                                in
                                  loopJ 0; loopI (i + 1)
                                end
                          in
                            loopI 0; next
                          end
                        fun buildCols (m, cur, acc) =
                          if m >= deg then Vector.fromList (List.rev acc)
                          else
                            let val vCol = Array.vector cur in
                              buildCols (m + 1, mulStep cur, vCol :: acc)
                            end
                      in
                        buildCols (0, initB, [])
                      end
                    val bMat = Vector.tabulate (deg, fn row =>
                      Vector.tabulate (deg, fn col => Vector.sub (Vector.sub (colsVec, col), row)))
                    val eY1 = Vector.tabulate (deg, fn row =>
                      Vector.fromList [if row = d2 then Nf.one center else Nf.zero center])
                    val u1Vec =
                      case MatCtx.solveRightOpt fctxK (bMat, eY1) of
                        SOME solMat => Vector.tabulate (deg, fn i => Vector.sub (Vector.sub (solMat, i), 0))
                      | NONE =>
                          MathError.raiseError (MathError.Singular, "CsAlg.initFromHasse",
                            "failed to compose cyclic splitting fields over K")
                    val u1 = kPolyNormalize (center, u1Vec)
                    val zPoly = kPolyNormalize (center, Vector.fromList [Nf.zero center, Nf.one center])
                    val u2 = PolyCtx.mul rCtxK (Vector.fromList [#inv fctxK cElt], kPolySub (center, zPoly, u1))
                    val img1 = kPolySubstMod (center, a1, u1, pZ)
                    val img2 = PolyCtx.mul rCtxK (Vector.fromList [cElt], kPolySubstMod (center, a2, u2, pZ))
                    val autZ = kPolyAdd (center, img1, img2)
                  in
                    (pZ, autZ, deg)
                  end
              in
                case dFacs of
                  [(ellInf, kExp)] =>
                    let val (polK, autK, rnfOpt) = buildPrimaryCyclic (ellInf, kExp) in
                      buildFromL (polK, autK, [], rnfOpt)
                    end
                | _ =>
                    let
                      val parts = List.map (fn (ellInf, kExp) =>
                        let
                          val qi = IntInf.toInt (powInf (ellInf, kExp))
                          val (p, a, _) = buildPrimaryCyclic (ellInf, kExp)
                        in
                          (p, a, qi)
                        end) dFacs
                      val (fullP, fullA, _) =
                        List.foldl (fn (tr, acc) => relCompositumWithAut (acc, tr))
                          (List.hd parts) (List.tl parts)
                    in
                      buildFromL (fullP, fullA, [], NONE)
                    end
              end
        end
    end

  fun newPrec (alg : t, prec : int) : t =
    let
      val () = MathBudget.checkBits (MathBudget.default, "CsAlg.newPrec", prec)
      val k' = Nf.newPrec (#center alg, prec)
      val rnf' = Rnf.init (k', #relPoly alg)
    in
      {
        center = k',
        rnf = rnf',
        relPoly = #relPoly alg,
        aut = #aut alg,
        autPows = #autPows alg,
        bElem = #bElem alg,
        deg = #deg alg,
        nCenter = #nCenter alg,
        dimQ = #dimQ alg,
        maxOrderComputed = #maxOrderComputed alg,
        basisMat = #basisMat alg,
        invBasisMat = #invBasisMat alg,
        discVal = #discVal alg,
        mulTableOA = #mulTableOA alg,
        hasseFin = #hasseFin alg,
        hasseInfVec = #hasseInfVec alg,
        schurIdx = #schurIdx alg,
        ramifiedList = #ramifiedList alg,
        ramPrimesL = #ramPrimesL alg,
        quatInfo = #quatInfo alg,
        prec = prec
      }
    end

  (* ---- Inspection, conversions, and arithmetic ---- *)

  fun centerNf (alg : t) : Nf.t = #center alg
  fun degree (alg : t) : int = #deg alg
  fun disc (alg : t) : IntInf.int = #discVal alg
  fun aut (alg : t) : Nf.elt PolyCtx.poly = #aut alg
  fun bElem (alg : t) : Nf.elt = #bElem alg
  fun basis (alg : t) : RatMat.t = #basisMat alg
  fun invBasis (alg : t) : RatMat.t = #invBasisMat alg

  fun relMulTable (alg : t) : Nf.elt vector vector vector =
    let
      val k = #center alg
      val d = #deg alg
      val d2 = d * d
      val relPoly = #relPoly alg
      val autPows = #autPows alg
      val bEl = #bElem alg
      val rCtx = #ring (Nf.fieldCtx k)
      fun basisElt (idx : int) : elt =
        let
          val j = idx div d
          val m = idx mod d
          val p = PolyCtx.normalize rCtx (Vector.tabulate (m + 1, fn r =>
            if r = m then Nf.one k else Nf.zero k))
        in
          Elt (Vector.tabulate (d, fn s => if s = j then p else Vector.fromList []))
        end
      val bElts = Vector.tabulate (d2, basisElt)
    in
      Vector.tabulate (d2, fn i =>
        let
          val ei = Vector.sub (bElts, i)
          val prods = Vector.tabulate (d2, fn c =>
            eltMulRaw (k, relPoly, autPows, bEl, d, ei, Vector.sub (bElts, c)))
        in
          Vector.tabulate (d2, fn r =>
            let
              val j = r div d
              val m = r mod d
            in
              Vector.tabulate (d2, fn c =>
                let
                  val Elt vec = Vector.sub (prods, c)
                  val pj = Vector.sub (vec, j)
                in
                  if m < Vector.length pj then Vector.sub (pj, m) else Nf.zero k
                end)
            end)
        end)
    end

  fun algToBasis (alg : t, x : elt) : Rational.t vector =
    let
      val () = checkEltDim ("CsAlg.algToBasis", alg, x)
      val natCs = eltToNatCoords (#center alg, #deg alg, #nCenter alg, x)
    in
      ratMatVecMul (#invBasisMat alg, natCs)
    end

  fun basisToAlg (alg : t, coords : Rational.t vector) : elt =
    if Vector.length coords <> #dimQ alg then
      MathError.raiseError (MathError.DimensionMismatch, "CsAlg.basisToAlg", "coordinate length mismatch")
    else
      let
        val natCs = ratMatVecMul (#basisMat alg, coords)
      in
        natCoordsToElt (#center alg, #deg alg, #nCenter alg, natCs)
      end

  fun eltFromNf (alg : t, x : Nf.elt) : elt =
    let
      val () = checkNfDim ("CsAlg.eltFromNf", #nCenter alg, x)
      val k = #center alg
      val d = #deg alg
      val rCtx = #ring (Nf.fieldCtx k)
    in
      Elt (Vector.tabulate (d, fn j =>
        if j = 0 then PolyCtx.normalize rCtx (Vector.fromList [x]) else Vector.fromList []))
    end

  fun isQuatAlg (alg : t) : (Nf.elt * Nf.elt) option =
    case #quatInfo alg of
      NONE => NONE
    | SOME qi => SOME (#a qi, #b qi)

  fun quatToBasis (alg : t, qCoords : Nf.elt vector) : Rational.t vector =
    case #quatInfo alg of
      NONE => MathError.raiseError (MathError.Domain, "CsAlg.quatToBasis", "algebra is not a quaternion algebra")
    | SOME qi =>
        if Vector.length qCoords <> 4 then
          MathError.raiseError (MathError.DimensionMismatch, "CsAlg.quatToBasis", "quaternion coordinates must have length 4")
        else
          let
            val k = #center alg
            val d = #deg alg
            val n = #nCenter alg
            val () = Vector.app (fn c => checkNfDim ("CsAlg.quatToBasis", n, c)) qCoords
            val e0 = eltFromNf (alg, Vector.sub (qCoords, 0))
            val e1 = eltScaleNfRaw (k, d, Vector.sub (qCoords, 1), #iElt qi)
            val e2 = eltScaleNfRaw (k, d, Vector.sub (qCoords, 2), #jElt qi)
            val e3 = eltScaleNfRaw (k, d, Vector.sub (qCoords, 3), #kElt qi)
            val sum01 = eltAddRaw (k, d, e0, e1)
            val sum23 = eltAddRaw (k, d, e2, e3)
          in
            algToBasis (alg, eltAddRaw (k, d, sum01, sum23))
          end

  fun basisToQuat (alg : t, coords : Rational.t vector) : Nf.elt vector =
    case #quatInfo alg of
      NONE => MathError.raiseError (MathError.Domain, "CsAlg.basisToQuat", "algebra is not a quaternion algebra")
    | SOME qi =>
        let
          val k = #center alg
          val x = basisToAlg (alg, coords)
          val relP = #relPoly alg
          val autP = #autPows alg
          val bEl = #bElem alg
          val two = intToNf (k, twoI)
          val twoA = Nf.eltMul (k, two, #a qi)
          val twoB = Nf.eltMul (k, two, #b qi)
          val negTwoAB = Nf.eltSub (k, Nf.zero k, Nf.eltMul (k, twoA, #b qi))
          fun trd (z : elt) : Nf.elt = reducedTraceRaw (k, relP, autP, 2, z)
          val c0 = Nf.eltDiv (k, trd x, two)
          val c1 = Nf.eltDiv (k, trd (eltMulRaw (k, relP, autP, bEl, 2, x, #iElt qi)), twoA)
          val c2 = Nf.eltDiv (k, trd (eltMulRaw (k, relP, autP, bEl, 2, x, #jElt qi)), twoB)
          val c3 = Nf.eltDiv (k, trd (eltMulRaw (k, relP, autP, bEl, 2, x, #kElt qi)), negTwoAB)
        in
          Vector.fromList [c0, c1, c2, c3]
        end

  fun makeIntegral (mulTables : RatMat.t vector, maxOrder : bool) : IntMat.t vector * IntInf.int =
    let
      val m = Vector.length mulTables
      val () =
        if m <= 0 then
          MathError.raiseError (MathError.Domain, "CsAlg.makeIntegral", "empty multiplication table")
        else
          (MathBudget.checkMatrixDim (MathBudget.default, "CsAlg.makeIntegral", m, m);
           Vector.app (fn mat =>
             if RatMat.rows mat <> m orelse RatMat.cols mat <> m then
               MathError.raiseError (MathError.DimensionMismatch, "CsAlg.makeIntegral",
                 "multiplication matrix dimension mismatch")
             else ()) mulTables)
      val isAssoc = AssocAlg.isAssociative (mulTables, NONE)
      val (isUnitalAssoc, stdChange, stdTables, alQOpt) =
        if not isAssoc then (false, RatMat.identity m, mulTables, NONE)
        else
          let
            val idM0 = RatMat.identity m
            val hasStdOne =
              Vector.sub (mulTables, 0) = idM0 andalso
              let
                fun chk i =
                  if i >= m then true
                  else
                    let val mi = Vector.sub (mulTables, i) in
                      let
                        fun chkR r =
                          if r >= m then true
                          else if RatMat.sub (mi, r, 0) = (if r = i then Rational.one else Rational.zero) then chkR (r + 1)
                          else false
                      in
                        if chkR 0 then chk (i + 1) else false
                      end
                    end
              in
                chk 0
              end
          in
            if hasStdOne then (true, idM0, mulTables, NONE)
            else
              let
                val alOpt =
                  SOME (AssocAlg.tableInit (mulTables, NONE))
                  handle MathError.Error {kind = MathError.Domain, ...} => NONE
              in
                case alOpt of
                  NONE => (false, idM0, mulTables, NONE)
                | SOME alQ =>
                    let
                      val oneCoords = AssocAlg.toCoords (#one (AssocAlg.ringCtx alQ))
                      val oneVec = RatMat.fromRows (Vector.tabulate (m, fn r =>
                        Vector.fromList [Vector.sub (oneCoords, r)]))
                      val bMat = ratSupplementCols oneVec
                      val invB =
                        case RatMat.invOpt bMat of
                          SOME invM => invM
                        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.makeIntegral",
                            "singular basis change matrix")
                      val bElts = Vector.tabulate (m, fn i =>
                        AssocAlg.fromCoords (Vector.tabulate (m, fn r => RatMat.sub (bMat, r, i))))
                      val newTables = Vector.tabulate (m, fn i =>
                        let
                          val ei = Vector.sub (bElts, i)
                          val cols = Vector.tabulate (m, fn j =>
                            ratMatVecMul (invB, AssocAlg.toCoords (AssocAlg.mul (alQ, ei, Vector.sub (bElts, j)))))
                        in
                          ratMatFromCols (m, cols)
                        end)
                    in
                      (true, bMat, newTables, SOME alQ)
                    end
              end
          end
      val bigD = Vector.foldl (fn (mat, acc) =>
        let val (_, d) = RatMat.clearDenom mat in lcmInf (acc, d) end) oneI stdTables
      val scaledTables =
        if bigD = oneI then
          Vector.map (fn mat => #1 (RatMat.clearDenom mat)) stdTables
        else if not isUnitalAssoc then
          Vector.map (fn mat =>
            IntMat.tabulate (m, m, fn (r, c) =>
              Rational.num (Rational.* (Rational.fromIntInf bigD, RatMat.sub (mat, r, c))))) stdTables
        else
          (* Scale e_i' = bigD * e_i for i >= 1, keeping e_0' = 1 *)
          Vector.tabulate (m, fn i =>
            let val mi = Vector.sub (stdTables, i) in
              IntMat.tabulate (m, m, fn (r, c) =>
                let
                  val entry = RatMat.sub (mi, r, c)
                  val scalePow = IntInf.* (
                    if i >= 1 then bigD else oneI,
                    if c >= 1 then bigD else oneI)
                  val factor = if r >= 1 then IntInf.quot (scalePow, bigD) else scalePow
                in
                  Rational.num (Rational.* (Rational.fromIntInf factor, entry))
                end)
            end)
    in
      if not maxOrder orelse not isUnitalAssoc then
        (scaledTables, if isUnitalAssoc then powInf (bigD, m - 1) else powInf (bigD, m))
      else
        let
          val alQ =
            case alQOpt of
              SOME a => a
            | NONE => AssocAlg.tableInit (mulTables, NONE)
        in
          if not (AssocAlg.isSemisimple alQ) then
            (scaledTables, powInf (bigD, m - 1))
          else
            let
              (* Compute maximal Z-order via Zassenhaus/Friedrichs starting at 1 + bigD*other *)
              val initBasis =
                RatMat.mul (stdChange, RatMat.fromRows (Vector.tabulate (m, fn r =>
                  Vector.tabulate (m, fn c =>
                    if r <> c then Rational.zero
                    else if r = 0 then Rational.one
                    else Rational.fromIntInf bigD))))
              fun mulMatsOfBasis (bMat : RatMat.t) : RatMat.t vector =
                let
                  val invB =
                    case RatMat.invOpt bMat of
                      SOME invM => invM
                    | NONE => MathError.raiseError (MathError.Singular, "CsAlg.makeIntegral",
                        "singular order basis matrix")
                in
                  Vector.tabulate (m, fn i =>
                    let
                      val ei = AssocAlg.fromCoords (Vector.tabulate (m, fn r => RatMat.sub (bMat, r, i)))
                      val cols = Vector.tabulate (m, fn j =>
                        let
                          val ej = AssocAlg.fromCoords (Vector.tabulate (m, fn r => RatMat.sub (bMat, r, j)))
                          val prod = AssocAlg.toCoords (AssocAlg.mul (alQ, ei, ej))
                        in
                          ratMatVecMul (invB, prod)
                        end)
                    in
                      ratMatFromCols (m, cols)
                    end)
                end
              fun gramDet (bMat : RatMat.t) : IntInf.int =
                let
                  val mms = mulMatsOfBasis bMat
                  val trs = Vector.map (fn mm =>
                    let
                      fun tr (i, acc) = if i >= m then acc else tr (i + 1, Rational.+ (acc, RatMat.sub (mm, i, i)))
                    in
                      tr (0, Rational.zero)
                    end) mms
                  val g = RatMat.fromRows (Vector.tabulate (m, fn i =>
                    let val mi = Vector.sub (mms, i) in
                      Vector.tabulate (m, fn j =>
                        let
                          fun sumK (r, acc) =
                            if r >= m then acc
                            else sumK (r + 1, Rational.+ (acc, Rational.* (RatMat.sub (mi, r, j), Vector.sub (trs, r))))
                        in
                          sumK (0, Rational.zero)
                        end)
                    end))
                in
                  Rational.num (RatMat.det g)
                end
              fun maxAtP (curB : RatMat.t, p : IntInf.int) : RatMat.t =
                let
                  val mms = mulMatsOfBasis curB
                  val alFp = AssocAlg.tableInit (mms, SOME p)
                  val radMat = AssocAlg.radical alFp
                  val radRows = RatMat.rows radMat
                  val radIntCols = List.tabulate (radRows, fn j =>
                    Vector.tabulate (m, fn i => modPos (Rational.num (RatMat.sub (radMat, j, i)), p)))
                  val radLat = buildSublatInBasis (m, radIntCols, p)
                  fun tryEnl (candLat : lattice) : RatMat.t option =
                    let
                      val candM = latToRatMat candLat
                      val idx = Rational.den (RatMat.det candM)
                    in
                      if IntInf.> (idx, oneI) then
                        let
                          val rawB = RatMat.mul (curB, candM)
                          val Lat {hnf = hNew, denom = denNew} =
                            canonicalLatFromRatMat ("CsAlg.makeIntegral", m, rawB)
                        in
                          SOME (RatMat.scale (Rational.make (oneI, denNew), RatMat.fromIntMat hNew))
                        end
                      else NONE
                    end
                  val oL = computeTransporterInBasis (m, mms, radLat, radLat, true)
                in
                  case tryEnl oL of
                    SOME nb => maxAtP (nb, p)
                  | NONE =>
                      let val oR = computeTransporterInBasis (m, mms, radLat, radLat, false) in
                        case tryEnl oR of
                          SOME nb => maxAtP (nb, p)
                        | NONE =>
                            let
                              val (_, sFacs) = AssocAlg.simpleDec alFp
                              val fpCtx = mkFpFieldCtx p
                              fun loopFac [] = curB
                                | loopFac ((_, projMat) :: rest) =
                                    let
                                      val rP = RatMat.rows projMat
                                      val projFp = Vector.tabulate (rP, fn r =>
                                        Vector.tabulate (m, fn c => ratToFp ("CsAlg.makeIntegral", p, RatMat.sub (projMat, r, c))))
                                      val kerFp = MatCtx.rightKer fpCtx projFp
                                      val kC = if Vector.length kerFp = 0 then 0 else Vector.length (Vector.sub (kerFp, 0))
                                      val mCols = List.tabulate (kC, fn j =>
                                        Vector.tabulate (m, fn i => Vector.sub (Vector.sub (kerFp, i), j)))
                                      val mLat = buildSublatInBasis (m, mCols, p)
                                    in
                                      case tryEnl (computeTransporterInBasis (m, mms, mLat, mLat, true)) of
                                        SOME nb => maxAtP (nb, p)
                                      | NONE =>
                                          (case tryEnl (computeTransporterInBasis (m, mms, mLat, mLat, false)) of
                                             SOME nb => maxAtP (nb, p)
                                           | NONE => loopFac rest)
                                    end
                            in
                              loopFac sFacs
                            end
                      end
                end
              val d0 = IntInf.abs (gramDet initBasis)
              val facs = #factors (FactorInt.factorInt d0)
              val maxB = List.foldl (fn ((p, e), curB) =>
                if e < 2 then curB else maxAtP (curB, p)) initBasis facs
              val finalMms = mulMatsOfBasis maxB
              val intMms = Vector.map (fn mat => #1 (RatMat.clearDenom mat)) finalMms
              val detRat = Rational.abs (RatMat.det maxB)
              val idxDen = Rational.den detRat
            in
              (intMms, idxDen)
            end
        end
    end

  fun zero (alg : t) : elt = eltZeroRaw (#deg alg)
  fun one (alg : t) : elt = eltOneRaw (#center alg, #deg alg)

  fun add (alg : t, x : elt, y : elt) : elt =
    (checkEltDim ("CsAlg.add", alg, x);
     checkEltDim ("CsAlg.add", alg, y);
     eltAddRaw (#center alg, #deg alg, x, y))

  fun sub (alg : t, x : elt, y : elt) : elt =
    (checkEltDim ("CsAlg.sub", alg, x);
     checkEltDim ("CsAlg.sub", alg, y);
     eltSubRaw (#center alg, #deg alg, x, y))

  fun neg (alg : t, x : elt) : elt =
    (checkEltDim ("CsAlg.neg", alg, x);
     eltNegRaw (#center alg, #deg alg, x))

  fun mul (alg : t, x : elt, y : elt) : elt =
    (checkEltDim ("CsAlg.mul", alg, x);
     checkEltDim ("CsAlg.mul", alg, y);
     eltMulRaw (#center alg, #relPoly alg, #autPows alg, #bElem alg, #deg alg, x, y))

  fun sqr (alg : t, x : elt) : elt = mul (alg, x, x)

  fun pow (alg : t, x : elt, n : IntInf.int) : elt =
    let
      val () = checkEltDim ("CsAlg.pow", alg, x)
      fun mulChecked (a, b) =
        eltMulRaw (#center alg, #relPoly alg, #autPows alg, #bElem alg, #deg alg, a, b)
      fun go (base, exp, acc) =
        if exp = zeroI then acc
        else
          let val acc' = if IntInf.rem (exp, twoI) = oneI then mulChecked (acc, base) else acc in
            if exp = oneI then acc'
            else go (mulChecked (base, base), IntInf.quot (exp, twoI), acc')
          end
    in
      if n = zeroI then one alg
      else if IntInf.< (n, zeroI) then
        case invEltRaw (#center alg, #relPoly alg, #autPows alg, #bElem alg, #deg alg, x) of
          SOME xi => go (xi, IntInf.~ n, one alg)
        | NONE => MathError.raiseError (MathError.DivByZero, "CsAlg.pow", "non-invertible element for negative exponent")
      else
        go (x, n, one alg)
    end

  fun invOpt (alg : t, x : elt) : elt option =
    (checkEltDim ("CsAlg.invOpt", alg, x);
     invEltRaw (#center alg, #relPoly alg, #autPows alg, #bElem alg, #deg alg, x))

  fun norm (alg : t, x : elt) : Nf.elt =
    (checkEltDim ("CsAlg.norm", alg, x);
     reducedNormRaw (#center alg, #relPoly alg, #autPows alg, #bElem alg, #deg alg, x))

  fun trace (alg : t, x : elt) : Nf.elt =
    (checkEltDim ("CsAlg.trace", alg, x);
     reducedTraceRaw (#center alg, #relPoly alg, #autPows alg, #deg alg, x))

  fun charPoly (alg : t, x : elt) : Nf.elt PolyCtx.poly =
    (checkEltDim ("CsAlg.charPoly", alg, x);
     reducedCharPolyRaw (#center alg, #relPoly alg, #autPows alg, #bElem alg, #deg alg, x))

  (* ---- Hasse invariants, index, ramified places ---- *)

  fun hasse (alg : t, pl : place) : Rational.t =
    case pl of
      RealPlace idx =>
        let val (r1, _) = Nf.sign (#center alg) in
          if idx < 0 orelse idx >= r1 then
            MathError.raiseError (MathError.Domain, "CsAlg.hasse", "real place index out of range")
          else Vector.sub (#hasseInfVec alg, idx)
        end
    | FinitePlace pr =>
        (checkNfDim ("CsAlg.hasse", #nCenter alg, #gen pr);
         case List.find (fn (q, _) => isSamePrime (#center alg, q, pr)) (#hasseFin alg) of
           SOME (_, h) => h
         | NONE => Rational.zero)

  fun hasseFinite (alg : t) : (Nf.prime_ideal * Rational.t) list = #hasseFin alg
  fun hasseInf (alg : t) : Rational.t vector = #hasseInfVec alg

  fun index (alg : t, plOpt : place option) : int =
    case plOpt of
      NONE => #schurIdx alg
    | SOME pl => IntInf.toInt (Rational.den (hasse (alg, pl)))

  fun isRamified (alg : t, pl : place) : bool =
    not (Rational.isZero (hasse (alg, pl)))

  fun ramifiedPlaces (alg : t) : place list = #ramifiedList alg
  fun isSplit (alg : t) : bool = #schurIdx alg = 1
  fun splittingData (alg : t) : Rnf.t * Nf.elt PolyCtx.poly * Nf.elt = (#rnf alg, #aut alg, #bElem alg)
  fun splittingField (alg : t) : Rnf.t = #rnf alg

  (* ---- Explicit Global Splitting: split : t -> (elt -> Nf.elt vector vector) option ---- *)

  fun split (alg : t) : (elt -> Nf.elt vector vector) option =
    if not (isSplit alg) then NONE
    else
      let
        val k = #center alg
        val d = #deg alg
        val relPoly = #relPoly alg
        val autPows = #autPows alg
        val bEl = #bElem alg
      in
        if d = 1 then
          SOME (fn x as Elt vec =>
            let
              val () = checkEltDim ("CsAlg.split", alg, x)
              val p0 = Vector.sub (vec, 0)
            in
              Vector.fromList [Vector.fromList [lPolyToK (k, p0)]]
            end)
        else
          let
            (* Solve N_{L/K}(gamma) = bElem *)
            val gammaL : Nf.elt PolyCtx.poly =
              if bEl = Nf.one k then
                Vector.fromList [Nf.one k]
              else if d = 2 andalso #nCenter alg = 1 then
                (* Fast Q-quaternion splitting via QuadForm.solve *)
                let
                  val c1 = if Vector.length relPoly > 1 then Vector.sub (relPoly, 1) else Nf.zero k
                  val c0 = if Vector.length relPoly > 0 then Vector.sub (relPoly, 0) else Nf.zero k
                  val four = intToNf (k, IntInf.fromInt 4)
                  val alphaQ = Vector.sub (Nf.toCoords (Nf.eltSub (k, Nf.eltMul (k, c1, c1), Nf.eltMul (k, four, c0))), 0)
                  val bQ = Vector.sub (Nf.toCoords bEl, 0)
                  val rCtxK = #ring (Nf.fieldCtx k)
                  val two = intToNf (k, twoI)
                in
                  case Nf.eltIsSquare (k, Nf.eltSub (k, Nf.eltMul (k, c1, c1), Nf.eltMul (k, four, c0))) of
                    SOME _ => Vector.fromList [Nf.one k]
                  | NONE =>
                      let
                        val aNum = Rational.num alphaQ
                        val aDen = Rational.den alphaQ
                        val bNum = Rational.num bQ
                        val bDen = Rational.den bQ
                        val qForm = IntMat.diagonal (Vector.fromList [
                          IntInf.* (aNum, bDen),
                          IntInf.* (aDen, bNum),
                          IntInf.~ (IntInf.* (aNum, bNum))
                        ])
                      in
                        case QuadForm.solve qForm of
                          QuadForm.Isotropic xyz =>
                            let
                              val xQ = Rational.fromIntInf (Vector.sub (xyz, 0))
                              val yQ = Rational.fromIntInf (Vector.sub (xyz, 1))
                              val zQ = Rational.fromIntInf (Vector.sub (xyz, 2))
                              (* (a*x^2 + b*y^2 - a*b*z^2 = 0) => N(y + z*sqrt(alpha)) = y^2 - alpha*z^2 = -alpha*x^2/b *)
                              (* sqrt(alpha) = 2*y_var + c1 *)
                              val sqrtAlpha = PolyCtx.normalize rCtxK (Vector.fromList [c1, two])
                              val lCtx = mkLFieldCtx (k, relPoly)
                              val num = PolyCtx.mul rCtxK (
                                Vector.fromList [ratToNf (k, xQ)], sqrtAlpha)
                              val den = kPolyAdd (k,
                                PolyCtx.normalize rCtxK (Vector.fromList [ratToNf (k, yQ)]),
                                PolyCtx.mul rCtxK (Vector.fromList [ratToNf (k, zQ)], sqrtAlpha))
                            in
                              #divF lCtx (num, den)
                            end
                        | QuadForm.LocalObstruction _ =>
                            let
                              val nCtx = Rnf.isNormInit (#center alg, relPoly, false)
                              val (solRel, _) = Rnf.isNorm (nCtx, bEl)
                            in
                              Rnf.basisToAlg (#rnf alg, solRel)
                            end
                        end
                end
              else
                let
                  val nCtx = Rnf.isNormInit (k, relPoly, false)
                  val (solRel, obs) = Rnf.isNorm (nCtx, bEl)
                in
                  if obs <> Nf.one k then
                    MathError.raiseError (MathError.Domain, "CsAlg.split", "failed to solve relative norm equation")
                  else Rnf.basisToAlg (#rnf alg, solRel)
                end
            (* Build matrix representation rho : A -> End_K(L) ~= M_d(K)
               where rho(a)(z) = a*z, rho(u)(z) = sigma^{-1}(gammaL * z) *)
            val sigInv = Vector.sub (autPows, d - 1)
            val rCtxK = #ring (Nf.fieldCtx k)
            fun applyRhoU (z : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
              let val gz = kPolyMulMod (k, gammaL, z, relPoly) in
                kPolySubstMod (k, gz, sigInv, relPoly)
              end
            fun polyToKCol (p : Nf.elt PolyCtx.poly) : Nf.elt vector =
              Vector.tabulate (d, fn r =>
                if r < Vector.length p then Vector.sub (p, r) else Nf.zero k)
            val yBasis = Vector.tabulate (d, fn col =>
              PolyCtx.normalize rCtxK (Vector.tabulate (col + 1, fn r =>
                if r = col then Nf.one k else Nf.zero k)))
            fun evalEltOnBasis (x as Elt vec : elt) : Nf.elt vector vector =
              let
                val () = checkEltDim ("CsAlg.split", alg, x)
                val cols = Vector.tabulate (d, fn colIdx =>
                  let
                    val z = Vector.sub (yBasis, colIdx)
                    fun loopJ (j : int, acc : Nf.elt PolyCtx.poly) =
                      if j >= d then polyToKCol acc
                      else
                        let
                          val aj = Vector.sub (vec, j)
                          val term =
                            if Vector.length aj = 0 then acc
                            else
                              let
                                (* rho(u^j * a_j)(z) = rho(u)^j(a_j * z) *)
                                val ajz = kPolyMulMod (k, aj, z, relPoly)
                                fun applyUj (0, w) = w
                                  | applyUj (t, w) = applyUj (t - 1, applyRhoU w)
                              in
                                kPolyAdd (k, acc, applyUj (j, ajz))
                              end
                        in
                          loopJ (j + 1, term)
                        end
                  in
                    loopJ (0, Vector.fromList [])
                  end)
              in
                Vector.tabulate (d, fn r =>
                  Vector.tabulate (d, fn c => Vector.sub (Vector.sub (cols, c), r)))
              end
          in
            SOME evalEltOnBasis
          end
      end

  (* ---- Skolem-Noether Conjugation: skolemNoether ---- *)

  fun skolemNoether (alg : t, subAlgEmbed : elt -> elt) : elt =
    let
      val k = #center alg
      val d = #deg alg
      val d2 = d * d
      val fctxK = Nf.fieldCtx k
      val rCtxK = #ring fctxK
      val relPoly = #relPoly alg
      val autPows = #autPows alg
      val bEl = #bElem alg
      fun basisElt (idx : int) : elt =
        let
          val j = idx div d
          val m = idx mod d
          val p = PolyCtx.normalize rCtxK (Vector.tabulate (m + 1, fn r =>
            if r = m then Nf.one k else Nf.zero k))
        in
          Elt (Vector.tabulate (d, fn s => if s = j then p else Vector.fromList []))
        end
      val kBasis = Vector.tabulate (d2, basisElt)
      fun eltToKVec (Elt vec : elt) : Nf.elt vector =
        Vector.tabulate (d2, fn idx =>
          let
            val j = idx div d
            val m = idx mod d
            val pj = Vector.sub (vec, j)
          in
            if m < Vector.length pj then Vector.sub (pj, m) else Nf.zero k
          end)
      (* Incrementally intersect kernels of phi(e_k) * u - u * e_k = 0 (at most d^2 x d^2 per step) *)
      fun intersectStep (kIdx : int, curBasis : elt vector) : elt vector =
        let val curDim = Vector.length curBasis in
          if curDim = 0 orelse kIdx >= d2 then curBasis
          else
            let
              val ek = Vector.sub (kBasis, kIdx)
              val phiEk = subAlgEmbed ek
              val () = checkEltDim ("CsAlg.skolemNoether", alg, phiEk)
              val colsDiff = Vector.tabulate (curDim, fn j =>
                let
                  val bj = Vector.sub (curBasis, j)
                  val lhs = eltMulRaw (k, relPoly, autPows, bEl, d, phiEk, bj)
                  val rhs = eltMulRaw (k, relPoly, autPows, bEl, d, bj, ek)
                in
                  eltToKVec (eltSubRaw (k, d, lhs, rhs))
                end)
              val stepMat = Vector.tabulate (d2, fn r =>
                Vector.tabulate (curDim, fn j => Vector.sub (Vector.sub (colsDiff, j), r)))
              val stepKer = MatCtx.rightKer fctxK stepMat
              val nextDim =
                if Vector.length stepKer = 0 then 0
                else Vector.length (Vector.sub (stepKer, 0))
            in
              if nextDim = 0 then Vector.fromList []
              else
                let
                  val nextBasis = Vector.tabulate (nextDim, fn c =>
                    let
                      fun comb (j, acc) =
                        if j >= curDim then acc
                        else
                          let val coeff = Vector.sub (Vector.sub (stepKer, j), c) in
                            if #isZero rCtxK coeff then comb (j + 1, acc)
                            else comb (j + 1, eltAddRaw (k, d, acc,
                              eltScaleNfRaw (k, d, coeff, Vector.sub (curBasis, j))))
                          end
                    in
                      comb (0, eltZeroRaw d)
                    end)
                in
                  intersectStep (kIdx + 1, nextBasis)
                end
            end
        end
      val kerVecs = intersectStep (0, kBasis)
      val kerCols = Vector.length kerVecs
    in
      if kerCols = 0 then
        MathError.raiseError (MathError.Domain, "CsAlg.skolemNoether",
          "no conjugating element exists (map may not be K-algebra homomorphism)")
      else
        let
          fun trySingle i =
            if i >= kerCols then NONE
            else
              let val v = Vector.sub (kerVecs, i) in
                case invOpt (alg, v) of
                  SOME _ => SOME v
                | NONE => trySingle (i + 1)
              end
          fun tryRandom (rng, tries) =
            if tries <= 0 then
              MathError.raiseError (MathError.Domain, "CsAlg.skolemNoether",
                "no invertible element found in centralizer kernel")
            else
              let
                fun comb (j, r, acc) =
                  if j >= kerCols then (acc, r)
                  else
                    let
                      val (cInt, r') = Random.int (~5, 5) r
                      val cK = intToNf (k, IntInf.fromInt cInt)
                    in
                      comb (j + 1, r', eltAddRaw (k, d, acc, eltScaleNfRaw (k, d, cK, Vector.sub (kerVecs, j))))
                    end
                val (cand, rng') = comb (0, rng, zero alg)
              in
                case invOpt (alg, cand) of
                  SOME _ => cand
                | NONE => tryRandom (rng', tries - 1)
              end
        in
          case trySingle 0 of
            SOME u => u
          | NONE => tryRandom (Random.fromSeed 0w20260401, 64)
        end
    end

  (* ---- Residue matrix algebra: modPrInit, modPr, modPrLift ---- *)

  fun modPrInit (alg : t, pr : Nf.prime_ideal) : modpr =
    let
      val k = #center alg
      val () = checkNfDim ("CsAlg.modPrInit", #nCenter alg, #gen pr)
      val () =
        if isRamified (alg, FinitePlace pr) then
          MathError.raiseError (MathError.Domain, "CsAlg.modPrInit", "algebra is ramified at prime ideal")
        else ()
      val d = #deg alg
      val dimQ = #dimQ alg
      val p = #p pr
      val f = #f pr
      val d2 = d * d
      val kModPr = Nf.modPrInit (k, pr)
      val ffK = residueFieldFromNfModPr (k, pr, kModPr)
      val ff = FiniteField.init (p, f)
      val isoFromStd = FiniteField.embed (ff, ffK)
      val ffCtx = FiniteField.finiteFieldCtx ff
      val ffField = #field ffCtx
      val ffRing = #ring ffField
      val fpCtx = mkFpFieldCtx p
      val oABasisElts = Vector.tabulate (dimQ, fn j =>
        basisToAlg (alg, Vector.tabulate (dimQ, fn i => if i = j then Rational.one else Rational.zero)))
      (* Build F_p-subspace pr * O_A / p * O_A inside F_p^dimQ *)
      val genPrElt = eltFromNf (alg, #gen pr)
      val genPrCoords = Vector.tabulate (dimQ, fn j =>
        let
          val prod = mul (alg, genPrElt, Vector.sub (oABasisElts, j))
          val cs = algToBasis (alg, prod)
        in
          Vector.map (fn r => ratToFp ("CsAlg.modPrInit", p, r)) cs
        end)
      val prSubMat = Vector.tabulate (dimQ, fn i =>
        Vector.tabulate (dimQ, fn j => Vector.sub (Vector.sub (genPrCoords, j), i)))
      val prImg = MatCtx.colSpace fpCtx prSubMat
      val prRank = if Vector.length prImg = 0 then 0 else Vector.length (Vector.sub (prImg, 0))
      val () =
        if prRank <> dimQ - d2 * f then
          MathError.raiseError (MathError.Domain, "CsAlg.modPrInit",
            "order has invalid rank modulo prime ideal")
        else ()
      (* Alpha in O_K lifting FiniteField.gen ff *)
      val alphaK = Nf.modPrLift (k, FiniteField.applyMap (isoFromStd, FiniteField.gen ff), kModPr)
      val alphaElt = eltFromNf (alg, alphaK)
      val alphaMatFp = Vector.tabulate (dimQ, fn i =>
        Vector.tabulate (dimQ, fn j =>
          let
            val prod = mul (alg, alphaElt, Vector.sub (oABasisElts, j))
            val cs = algToBasis (alg, prod)
          in
            ratToFp ("CsAlg.modPrInit", p, Vector.sub (cs, i))
          end))
      (* Greedily pick d^2 F_q-basis elements of O_A / pr * O_A *)
      fun buildFqBasis (i : int, curSpanCols : IntInf.int vector list,
                        chosenRev : int list, fColsRev : IntInf.int vector list)
            : int vector * IntInf.int vector list =
        if List.length chosenRev = d2 orelse i >= dimQ then
          (Vector.fromList (List.rev chosenRev), fColsRev)
        else
          let
            val eiVec = Vector.tabulate (dimQ, fn r => if r = i then oneI else zeroI)
            val spanMat = Vector.tabulate (dimQ, fn r =>
              Vector.fromList (List.map (fn col => Vector.sub (col, r)) curSpanCols))
            val rhs = Vector.tabulate (dimQ, fn r => Vector.fromList [Vector.sub (eiVec, r)])
            val inSpan =
              if List.null curSpanCols then false
              else Option.isSome (inverseImageRightCtx fpCtx (spanMat, rhs))
          in
            if inSpan then buildFqBasis (i + 1, curSpanCols, chosenRev, fColsRev)
            else
              let
                fun genPowers (t : int, v : IntInf.int vector, acc : IntInf.int vector list) =
                  if t >= f then List.rev acc
                  else
                    let
                      val vNext = Vector.tabulate (dimQ, fn r =>
                        let
                          val row = Vector.sub (alphaMatFp, r)
                          fun dot (c, s) =
                            if c >= dimQ then modPos (s, p)
                            else dot (c + 1, IntInf.+ (s, IntInf.* (Vector.sub (row, c), Vector.sub (v, c))))
                        in
                          dot (0, zeroI)
                        end)
                    in
                      genPowers (t + 1, vNext, v :: acc)
                    end
                val newFpCols = genPowers (0, eiVec, [])
              in
                buildFqBasis (i + 1, curSpanCols @ newFpCols, i :: chosenRev, fColsRev @ newFpCols)
              end
          end
      val initPrCols = List.tabulate (prRank, fn j =>
        Vector.tabulate (dimQ, fn r => Vector.sub (Vector.sub (prImg, r), j)))
      val (fqIdxVec, fCols) = buildFqBasis (0, initPrCols, [], [])
      val () =
        if Vector.length fqIdxVec <> d2 then
          MathError.raiseError (MathError.Singular, "CsAlg.modPrInit",
            "failed to extract F_q-basis of O_A / pr * O_A")
        else ()
      val fullCols = initPrCols @ fCols
      val fullMatFp = Vector.tabulate (dimQ, fn r =>
        Vector.fromList (List.map (fn col => Vector.sub (col, r)) fullCols))
      val invFullMatFp =
        case MatCtx.invOpt fpCtx fullMatFp of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.modPrInit", "singular basis reduction matrix")
      val redMatFp = Vector.tabulate (d2 * f, fn r => Vector.sub (invFullMatFp, prRank + r))
      fun redCoordsToFqVec (oACoords : Rational.t vector) : FiniteField.elt vector =
        let
          val vFp = Vector.map (fn r => ratToFp ("CsAlg.modPrInit", p, r)) oACoords
          val qCoords = Vector.tabulate (d2 * f, fn r =>
            let
              val row = Vector.sub (redMatFp, r)
              fun dot (c, acc) =
                if c >= dimQ then modPos (acc, p)
                else dot (c + 1, IntInf.+ (acc, IntInf.* (Vector.sub (row, c), Vector.sub (vFp, c))))
            in
              dot (0, zeroI)
            end)
        in
          Vector.tabulate (d2, fn j =>
            FiniteField.fromCoeffs (ff, Vector.tabulate (f, fn t => Vector.sub (qCoords, j * f + t))))
        end
      val fqBasisLifts = Vector.map (fn idx => Vector.sub (oABasisElts, idx)) fqIdxVec
      (* Multiplication table of R = O_A / pr * O_A over F_q *)
      val rMulMats : FiniteField.elt MatCtx.mat vector = Vector.tabulate (d2, fn i =>
        let
          val ei = Vector.sub (fqBasisLifts, i)
          val cols = Vector.tabulate (d2, fn j =>
            let val prod = mul (alg, ei, Vector.sub (fqBasisLifts, j)) in
              redCoordsToFqVec (algToBasis (alg, prod))
            end)
        in
          Vector.tabulate (d2, fn r => Vector.tabulate (d2, fn c => Vector.sub (Vector.sub (cols, c), r)))
        end)
      fun mulR (x : FiniteField.elt vector, y : FiniteField.elt vector) : FiniteField.elt vector =
        let
          val acc = Array.array (d2, FiniteField.zero ff)
          fun loopI i =
            if i >= d2 then ()
            else
              let val xi = Vector.sub (x, i) in
                if FiniteField.isZero xi then loopI (i + 1)
                else
                  let
                    val mi = Vector.sub (rMulMats, i)
                    fun loopR r =
                      if r >= d2 then ()
                      else
                        let
                          val row = Vector.sub (mi, r)
                          fun loopC (c, s) =
                            if c >= d2 then s
                            else loopC (c + 1, FiniteField.add (ff, s,
                              FiniteField.mul (ff, Vector.sub (row, c), Vector.sub (y, c))))
                          val term = FiniteField.mul (ff, xi, loopC (0, FiniteField.zero ff))
                        in
                          Array.update (acc, r, FiniteField.add (ff, Array.sub (acc, r), term));
                          loopR (r + 1)
                        end
                  in
                    loopR 0; loopI (i + 1)
                  end
              end
        in
          loopI 0;
          Array.vector acc
        end
      fun leftMatR (x : FiniteField.elt vector) : FiniteField.elt MatCtx.mat =
        Vector.tabulate (d2, fn r =>
          Vector.tabulate (d2, fn c =>
            let
              fun sumI (i, acc) =
                if i >= d2 then acc
                else
                  let
                    val xi = Vector.sub (x, i)
                    val entry = Vector.sub (Vector.sub (Vector.sub (rMulMats, i), r), c)
                  in
                    sumI (i + 1, FiniteField.add (ff, acc, FiniteField.mul (ff, xi, entry)))
                  end
            in
              sumI (0, FiniteField.zero ff)
            end))
      fun rightMatR (x : FiniteField.elt vector) : FiniteField.elt MatCtx.mat =
        Vector.tabulate (d2, fn r =>
          Vector.tabulate (d2, fn c =>
            let
              val mc = Vector.sub (rMulMats, c)
              val row = Vector.sub (mc, r)
              fun sumJ (j, acc) =
                if j >= d2 then acc
                else sumJ (j + 1, FiniteField.add (ff, acc,
                  FiniteField.mul (ff, Vector.sub (row, j), Vector.sub (x, j))))
            in
              sumJ (0, FiniteField.zero ff)
            end))
      val oneR = redCoordsToFqVec (algToBasis (alg, one alg))
      (* Split R -> M_d(F_q) *)
      val isoImgs : FiniteField.elt vector vector vector =
        if d = 1 then
          Vector.fromList [Vector.fromList [Vector.fromList [FiniteField.one ff]]]
        else
          let
            fun evalPolyR (poly : FiniteField.elt vector, x : FiniteField.elt vector) : FiniteField.elt vector =
              let
                val deg = Vector.length poly - 1
                fun go (i, acc) =
                  if i < 0 then acc
                  else
                    let
                      val ci = Vector.sub (poly, i)
                      val cOne = Vector.map (fn o1 => FiniteField.mul (ff, ci, o1)) oneR
                      val mulAcc = mulR (acc, x)
                    in
                      go (i - 1, Vector.tabulate (d2, fn j =>
                        FiniteField.add (ff, Vector.sub (mulAcc, j), Vector.sub (cOne, j))))
                    end
              in
                go (deg, Vector.tabulate (d2, fn _ => FiniteField.zero ff))
              end
            fun randElem (rng : Random.gen) : FiniteField.elt vector * Random.gen =
              let
                fun randCoeffs (t, r, acc) =
                  if t >= f then (Vector.fromList (List.rev acc), r)
                  else
                    let
                      val (w64, r') = Random.word64 r
                      val c = IntInf.mod (IntInf.fromLarge (Word64.toLargeInt w64), p)
                    in
                      randCoeffs (t + 1, r', c :: acc)
                    end
                fun loop (i, r, acc) =
                  if i >= d2 then (Vector.fromList (List.rev acc), r)
                  else
                    let val (cs, r') = randCoeffs (0, r, []) in
                      loop (i + 1, r', FiniteField.fromCoeffs (ff, cs) :: acc)
                    end
              in
                loop (0, rng, [])
              end
            (* Split R = O_A / pr * O_A -> M_d(F_q) directly via maximal subfield or minimal left ideal *)
            fun findSplit (rng : Random.gen, curY : FiniteField.elt vector option, tries : int)
                  : FiniteField.elt vector vector vector =
              if tries >= 128 then
                MathError.raiseError (MathError.Domain, "CsAlg.modPrInit",
                  "residue algebra O_A / pr * O_A failed to split as M_d(F_q) (order may not be maximal at pr)")
              else
                let
                  val (w, rng1) = randElem rng
                  val x = case curY of NONE => w | SOME y => mulR (w, y)
                  val lx = leftMatR x
                  val mx = MatCtx.minPoly ffField lx
                  val (_, facs) = PolyCtx.factorFiniteField ffCtx mx
                  val degMx = PolyCtx.degree mx
                in
                  if List.length facs = 1 andalso #2 (List.hd facs) = 1 andalso degMx = d then
                    (* Case B: irreducible poly of degree d -> maximal subfield F_{q^d} *)
                    let
                      val (extFF, _) = FiniteField.extend (ff, mx)
                      val xq =
                        let
                          fun powQ (base, e, acc) =
                            if e <= zeroI then acc
                            else
                              let val acc' = if IntInf.rem (e, twoI) = oneI then mulR (acc, base) else acc in
                                if e = oneI then acc'
                                else powQ (mulR (base, base), IntInf.quot (e, twoI), acc')
                              end
                        in
                          powQ (x, FiniteField.order ff, oneR)
                        end
                      val sys = Vector.tabulate (d2, fn r =>
                        let
                          val rowL = Vector.sub (leftMatR xq, r)
                          val rowR = Vector.sub (rightMatR x, r)
                        in
                          Vector.tabulate (d2, fn c =>
                            FiniteField.sub (ff, Vector.sub (rowL, c), Vector.sub (rowR, c)))
                        end)
                      val ker = MatCtx.rightKer ffField sys
                      val kerC = if Vector.length ker = 0 then 0 else Vector.length (Vector.sub (ker, 0))
                    in
                      if kerC = 0 then findSplit (rng1, curY, tries + 1)
                      else
                        let
                          val u0 = Vector.tabulate (d2, fn r => Vector.sub (Vector.sub (ker, r), 0))
                          fun powU (0, acc) = acc
                            | powU (t, acc) = powU (t - 1, mulR (acc, u0))
                          val u0d = powU (d, oneR)
                          fun findNZ i =
                            if i >= d2 then NONE
                            else if not (FiniteField.isZero (Vector.sub (oneR, i))) then
                              SOME (FiniteField.divF (ff, Vector.sub (u0d, i), Vector.sub (oneR, i)))
                            else findNZ (i + 1)
                          fun isScalar (lamVal : FiniteField.elt) : bool =
                            let
                              fun chk i =
                                if i >= d2 then true
                                else if FiniteField.isZero (FiniteField.sub (ff, Vector.sub (u0d, i),
                                          FiniteField.mul (ff, lamVal, Vector.sub (oneR, i)))) then chk (i + 1)
                                else false
                            in
                              not (FiniteField.isZero lamVal) andalso chk 0
                            end
                        in
                          case findNZ 0 of
                            NONE => findSplit (rng1, curY, tries + 1)
                          | SOME lam =>
                              if not (isScalar lam) then findSplit (rng1, curY, tries + 1)
                              else
                                let
                                  val {gen = primExt, groupOrderFactors} = FiniteField.primRoot extFF
                                  val emb = FiniteField.embed (ff, extFF)
                                  val lamInExt = FiniteField.applyMap (emb, lam)
                                  val qF = FiniteField.order ff
                                  val eNorm = IntInf.quot (IntInf.- (FiniteField.order extFF, oneI), IntInf.- (qF, oneI))
                                  val normPrim = FiniteField.pow (extFF, primExt, eNorm)
                                  val mxInExt = Vector.map (fn c => FiniteField.applyMap (emb, c)) mx
                                  val rootsExt = PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx extFF) mxInExt
                                in
                                  case (FiniteField.dlog (extFF, lamInExt, normPrim, SOME groupOrderFactors), rootsExt) of
                                    (SOME expK, (rootX, _) :: _) =>
                                      let
                                        val gammaExt = FiniteField.pow (extFF, primExt, expK)
                                        val basisPowX = Vector.tabulate (d, fn j =>
                                          FiniteField.pow (extFF, rootX, IntInf.fromInt j))
                                        val fpDegExt = FiniteField.degree extFF
                                        val matFP = Vector.tabulate (fpDegExt, fn r =>
                                          Vector.tabulate (d * f, fn col =>
                                            let
                                              val j = col div f
                                              val t = col mod f
                                              val alpT = FiniteField.applyMap (emb, FiniteField.fromCoeffs (ff,
                                                Vector.tabulate (t + 1, fn s => if s = t then oneI else zeroI)))
                                              val elt = FiniteField.mul (extFF, alpT, Vector.sub (basisPowX, j))
                                              val cs = FiniteField.toCoeffs (extFF, elt)
                                            in
                                              if r < Vector.length cs then Vector.sub (cs, r) else zeroI
                                            end))
                                        val rhsG = Vector.tabulate (fpDegExt, fn r =>
                                          let val cs = FiniteField.toCoeffs (extFF, gammaExt) in
                                            Vector.fromList [if r < Vector.length cs then Vector.sub (cs, r) else zeroI]
                                          end)
                                      in
                                        case MatCtx.solveRightOpt fpCtx (matFP, rhsG) of
                                          NONE => findSplit (rng1, curY, tries + 1)
                                        | SOME sol =>
                                            let
                                              val gPoly = Vector.tabulate (d, fn j =>
                                                FiniteField.fromCoeffs (ff, Vector.tabulate (f, fn t =>
                                                  Vector.sub (Vector.sub (sol, j * f + t), 0))))
                                              val {g = gg, u = uu, ...} = PolyCtx.gcdExt ffField (gPoly, mx)
                                            in
                                              if PolyCtx.degree gg <> 0 then findSplit (rng1, curY, tries + 1)
                                              else
                                                let
                                                  val g0 = Vector.sub (gg, 0)
                                                  val gPolyInv = Vector.map (fn c => FiniteField.divF (ff, c, g0)) uu
                                                  val gammaInvR = evalPolyR (gPolyInv, x)
                                                  val uUnit = mulR (u0, gammaInvR)
                                                  val xPowsR = Array.array (d, oneR)
                                                  val () =
                                                    let
                                                      fun fXP i = if i >= d then ()
                                                        else (Array.update (xPowsR, i, mulR (Array.sub (xPowsR, i - 1), x)); fXP (i + 1))
                                                    in
                                                      fXP 1
                                                    end
                                                  val uPowsR = Array.array (d, oneR)
                                                  val () =
                                                    let
                                                      fun fUP i = if i >= d then ()
                                                        else (Array.update (uPowsR, i, mulR (Array.sub (uPowsR, i - 1), uUnit)); fUP (i + 1))
                                                    in
                                                      fUP 1
                                                    end
                                                  val uxMat = Vector.tabulate (d2, fn r =>
                                                    Vector.tabulate (d2, fn col =>
                                                      let
                                                        val j = col div d
                                                        val i = col mod d
                                                        val ux = mulR (Array.sub (uPowsR, j), Array.sub (xPowsR, i))
                                                      in
                                                        Vector.sub (ux, r)
                                                      end))
                                                in
                                                  case MatCtx.invOpt ffField uxMat of
                                                    NONE => findSplit (rng1, curY, tries + 1)
                                                  | SOME invUxMat =>
                                                      let
                                                        val idM = Vector.tabulate (d, fn r => Vector.tabulate (d, fn c =>
                                                          if r = c then FiniteField.one ff else FiniteField.zero ff))
                                                        val xMatM =
                                                          let
                                                            val cols = Vector.tabulate (d, fn c =>
                                                              if c + 1 < d then
                                                                Vector.tabulate (d, fn r =>
                                                                  if r = c + 1 then FiniteField.one ff else FiniteField.zero ff)
                                                              else
                                                                Vector.tabulate (d, fn r => FiniteField.neg (ff, Vector.sub (mx, r))))
                                                          in
                                                            Vector.tabulate (d, fn r =>
                                                              Vector.tabulate (d, fn c => Vector.sub (Vector.sub (cols, c), r)))
                                                          end
                                                        val xqMatM =
                                                          let
                                                            fun matPow (m, e, acc) =
                                                              if e <= zeroI then acc
                                                              else
                                                                let val acc' = if IntInf.rem (e, twoI) = oneI then MatCtx.mul ffRing (acc, m) else acc in
                                                                  if e = oneI then acc'
                                                                  else matPow (MatCtx.mul ffRing (m, m), IntInf.quot (e, twoI), acc')
                                                                end
                                                          in
                                                            matPow (xMatM, FiniteField.order ff, idM)
                                                          end
                                                        val uMatM =
                                                          let
                                                            val xqPows = Array.array (d, idM)
                                                            fun fillXQ c =
                                                              if c >= d then ()
                                                              else (Array.update (xqPows, c, MatCtx.mul ffRing (Array.sub (xqPows, c - 1), xqMatM));
                                                                    fillXQ (c + 1))
                                                            val () = fillXQ 1
                                                          in
                                                            Vector.tabulate (d, fn r =>
                                                              Vector.tabulate (d, fn c =>
                                                                Vector.sub (Vector.sub (Array.sub (xqPows, c), r), 0)))
                                                          end
                                                        val uMatPows = Array.array (d, idM)
                                                        val xMatPows = Array.array (d, idM)
                                                        val () =
                                                          let
                                                            fun fillM i =
                                                              if i >= d then ()
                                                              else
                                                                (Array.update (uMatPows, i, MatCtx.mul ffRing (Array.sub (uMatPows, i - 1), uMatM));
                                                                 Array.update (xMatPows, i, MatCtx.mul ffRing (Array.sub (xMatPows, i - 1), xMatM));
                                                                 fillM (i + 1))
                                                          in
                                                            fillM 1
                                                          end
                                                        val uxMats = Vector.tabulate (d2, fn col =>
                                                          MatCtx.mul ffRing (Array.sub (uMatPows, col div d),
                                                                             Array.sub (xMatPows, col mod d)))
                                                        val zeroM = Vector.tabulate (d, fn _ =>
                                                          Vector.tabulate (d, fn _ => FiniteField.zero ff))
                                                      in
                                                        Vector.tabulate (d2, fn kIdx =>
                                                          let
                                                            fun sumCol (col, acc) =
                                                              if col >= d2 then acc
                                                              else
                                                                let val c = Vector.sub (Vector.sub (invUxMat, col), kIdx) in
                                                                  if FiniteField.isZero c then sumCol (col + 1, acc)
                                                                  else
                                                                    let val sc = Vector.map (Vector.map (fn v =>
                                                                          FiniteField.mul (ff, c, v))) (Vector.sub (uxMats, col))
                                                                    in
                                                                      sumCol (col + 1, MatCtx.add ffRing (acc, sc))
                                                                    end
                                                                end
                                                          in
                                                            sumCol (0, zeroM)
                                                          end)
                                                      end
                                                end
                                            end
                                      end
                                  | _ => findSplit (rng1, curY, tries + 1)
                                end
                        end
                    end
                  else
                    let
                      val (f0, mult0) = List.hd facs
                      val fPow =
                        let
                          fun pw (0, acc) = acc
                            | pw (t, acc) = pw (t - 1, PolyCtx.mul ffRing (acc, f0))
                        in
                          pw (mult0, Vector.fromList [FiniteField.one ff])
                        end
                      val (hPoly, _) = PolyCtx.divRem ffField (mx, fPow)
                      val y =
                        if PolyCtx.degree hPoly <= 0 then x
                        else evalPolyR (hPoly, x)
                      val yIdealMat = rightMatR y
                      val im = MatCtx.colSpace ffField yIdealMat
                      val imRank = if Vector.length im = 0 then 0 else Vector.length (Vector.sub (im, 0))
                    in
                      if imRank = d then
                        let
                          val idealBasis = Vector.tabulate (d, fn c =>
                            Vector.tabulate (d2, fn r => Vector.sub (Vector.sub (im, r), c)))
                          val idealMat = Vector.tabulate (d2, fn r =>
                            Vector.tabulate (d, fn c => Vector.sub (Vector.sub (idealBasis, c), r)))
                        in
                          Vector.tabulate (d2, fn kIdx =>
                            let
                              val ek = Vector.tabulate (d2, fn j => if j = kIdx then FiniteField.one ff else FiniteField.zero ff)
                              val prodCols = Vector.tabulate (d, fn c => mulR (ek, Vector.sub (idealBasis, c)))
                              val rhsMat = Vector.tabulate (d2, fn r =>
                                Vector.tabulate (d, fn c => Vector.sub (Vector.sub (prodCols, c), r)))
                            in
                              case inverseImageRightCtx ffField (idealMat, rhsMat) of
                                SOME sol => sol
                              | NONE => MathError.raiseError (MathError.Singular, "CsAlg.modPrInit", "left ideal not invariant")
                            end)
                        end
                      else if imRank > d andalso imRank < d2 then
                        findSplit (rng1, SOME y, tries + 1)
                      else
                        findSplit (rng1, curY, tries + 1)
                    end
                end
          in
            findSplit (Random.fromSeed 0w13579, NONE, 0)
          end
      (* Build inverse isomorphism matrix M_d(F_q) -> F_q^{d^2} *)
      val isoMat = Vector.tabulate (d2, fn r =>
        let
          val rr = r div d
          val cc = r mod d
        in
          Vector.tabulate (d2, fn kIdx =>
            Vector.sub (Vector.sub (Vector.sub (isoImgs, kIdx), rr), cc))
        end)
      val invIsoMat =
        case MatCtx.invOpt ffField isoMat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "CsAlg.modPrInit", "residue isomorphism is not invertible")
    in
      {
        pr = pr,
        kModPr = kModPr,
        ff = ff,
        isoFromStd = isoFromStd,
        d = d,
        dimQ = dimQ,
        fqBasisLifts = fqBasisLifts,
        redMatFp = redMatFp,
        isoImgs = isoImgs,
        invIsoMat = invIsoMat
      }
    end

  fun modPr (alg : t, x : elt, mp : modpr) : FiniteField.elt vector vector =
    let
      val () = checkModPr ("CsAlg.modPr", alg, mp)
      val pr = #pr mp
      val p = #p pr
      val f = #f pr
      val d = #d mp
      val d2 = d * d
      val ff = #ff mp
      val dimQ = #dimQ mp
      val coords = algToBasis (alg, x)
      val vFp = Vector.map (fn r => ratToFp ("CsAlg.modPr", p, r)) coords
      val qCoords = Vector.tabulate (d2 * f, fn r =>
        let
          val row = Vector.sub (#redMatFp mp, r)
          fun dot (c, acc) =
            if c >= dimQ then modPos (acc, p)
            else dot (c + 1, IntInf.+ (acc, IntInf.* (Vector.sub (row, c), Vector.sub (vFp, c))))
        in
          dot (0, zeroI)
        end)
      val rVec = Vector.tabulate (d2, fn j =>
        FiniteField.fromCoeffs (ff, Vector.tabulate (f, fn t => Vector.sub (qCoords, j * f + t))))
    in
      Vector.tabulate (d, fn r =>
        Vector.tabulate (d, fn c =>
          let
            fun sumK (kIdx, acc) =
              if kIdx >= d2 then acc
              else
                let
                  val rk = Vector.sub (rVec, kIdx)
                  val img = Vector.sub (#isoImgs mp, kIdx)
                in
                  sumK (kIdx + 1, FiniteField.add (ff, acc,
                    FiniteField.mul (ff, rk, Vector.sub (Vector.sub (img, r), c))))
                end
          in
            sumK (0, FiniteField.zero ff)
          end))
    end

  fun modPrLift (alg : t, mat : FiniteField.elt vector vector, mp : modpr) : elt =
    let
      val () = checkModPr ("CsAlg.modPrLift", alg, mp)
      val d = #d mp
      val d2 = d * d
      val ff = #ff mp
      val k = #center alg
      val () =
        if Vector.length mat <> d orelse Vector.exists (fn row => Vector.length row <> d) mat then
          MathError.raiseError (MathError.DimensionMismatch, "CsAlg.modPrLift", "matrix dimension mismatch")
        else ()
      val flatMat = Vector.tabulate (d2, fn r =>
        Vector.fromList [Vector.sub (Vector.sub (mat, r div d), r mod d)])
      val ffCtx = FiniteField.finiteFieldCtx ff
      val rVec = MatCtx.mul (#ring (#field ffCtx)) (#invIsoMat mp, flatMat)
      val basisLifts = #fqBasisLifts mp
      fun sumJ (j, acc) =
        if j >= d2 then acc
        else
          let
            val cj = Vector.sub (Vector.sub (rVec, j), 0)
          in
            if FiniteField.isZero cj then sumJ (j + 1, acc)
            else
              let
                val liftK = Nf.modPrLift (k, FiniteField.applyMap (#isoFromStd mp, cj), #kModPr mp)
                val term = eltScaleNfRaw (k, d, liftK, Vector.sub (basisLifts, j))
              in
                sumJ (j + 1, add (alg, acc, term))
              end
          end
    in
      sumJ (0, zero alg)
    end

  (* ---- Eichler Orders: eichlerBasis ---- *)

  fun eichlerBasis (alg : t, levelIdeal : Ideal.t) : lattice =
    let
      val k = #center alg
      val d = #deg alg
      val dimQ = #dimQ alg
      val () =
        if IntMat.rows (#1 (Ideal.toMatrix levelIdeal)) <> #nCenter alg then
          MathError.raiseError (MathError.DimensionMismatch, "CsAlg.eichlerBasis",
            "level ideal center degree mismatch")
        else ()
      val () =
        if Ideal.norm (k, levelIdeal) = Rational.zero then
          MathError.raiseError (MathError.Domain, "CsAlg.eichlerBasis", "level ideal must be nonzero")
        else ()
      val (numIdl, denIdl) = Ideal.numDen (k, levelIdeal)
      val () =
        if Ideal.norm (k, denIdl) <> Rational.one then
          MathError.raiseError (MathError.Domain, "CsAlg.eichlerBasis", "level ideal must be integral")
        else ()
      val facs = Ideal.factor (k, numIdl)
      val idLat = Lat {hnf = IntMat.identity dimQ, denom = oneI}
      fun eichlerAtPrimePow (pr : Nf.prime_ideal, ePow : int) : lattice =
        if isRamified (alg, FinitePlace pr) then
          MathError.raiseError (MathError.Domain, "CsAlg.eichlerBasis",
            "level ideal cannot be divisible by ramified prime")
        else if d = 1 then idLat
        else
          let
            val mp = modPrInit (alg, pr)
            val ff = #ff mp
            val p = #p pr
            val oneFF = FiniteField.one ff
            val zeroFF = FiniteField.zero ff
            fun mkUnitMat (r0, c0) =
              Vector.tabulate (d, fn r => Vector.tabulate (d, fn c =>
                if r = r0 andalso c = c0 then oneFF else zeroFF))
            (* Lift matrix units E_{r, s} mod pr^ePow *)
            val peIdeal = Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt ePow)
            val pPow = powInf (p, ePow)
            fun reduceEltModPe (x : elt) : elt =
              let
                val xCoords = algToBasis (alg, x)
                (* Reduce O_A coordinates modulo p^ePow (integer mod suffices since pe | p^ePow) *)
                val redCs = Vector.map (fn r =>
                  Rational.fromIntInf (modPos (Rational.num r, pPow))) xCoords
              in
                basisToAlg (alg, redCs)
              end
            (* Lift idempotents E_{0,0}, ..., E_{d-1, d-1} mod pr^ePow *)
            val eIdems = Array.array (d, zero alg)
            val () =
              let
                val remId = ref (one alg)
                fun liftLoop r =
                  if r >= d - 1 then Array.update (eIdems, d - 1, reduceEltModPe (!remId))
                  else
                    let
                      val eInit = modPrLift (alg, mkUnitMat (r, r), mp)
                      val eStart = reduceEltModPe (mul (alg, !remId, mul (alg, eInit, !remId)))
                      val three = eltFromNf (alg, intToNf (k, threeI))
                      val two = eltFromNf (alg, intToNf (k, twoI))
                      fun hensel (cur, kPow) =
                        if kPow >= ePow then cur
                        else
                          let
                            val cur2 = sqr (alg, cur)
                            val cur3 = mul (alg, cur2, cur)
                            val next = reduceEltModPe (sub (alg, mul (alg, three, cur2), mul (alg, two, cur3)))
                          in
                            hensel (next, 2 * kPow)
                          end
                      val eLifted = hensel (eStart, 1)
                    in
                      Array.update (eIdems, r, eLifted);
                      remId := reduceEltModPe (sub (alg, !remId, eLifted));
                      liftLoop (r + 1)
                    end
              in
                liftLoop 0
              end
            (* Lift E_{r, s} for 0 <= r, s < d *)
            val eUnits = Array.tabulate (d, fn r => Array.tabulate (d, fn s =>
              if r = s then Array.sub (eIdems, r) else zero alg))
            val () =
              let
                val e0 = Array.sub (eIdems, 0)
                val twoE0 = add (alg, e0, e0)
                fun liftOff s =
                  if s >= d then ()
                  else
                    let
                      val es = Array.sub (eIdems, s)
                      val x0s = reduceEltModPe (mul (alg, e0, mul (alg, modPrLift (alg, mkUnitMat (0, s), mp), es)))
                      val ys0 = reduceEltModPe (mul (alg, es, mul (alg, modPrLift (alg, mkUnitMat (s, 0), mp), e0)))
                      val xy = reduceEltModPe (mul (alg, x0s, ys0))
                      (* Invert xy inside e0 * O_A * e0 mod pr^ePow via z_{n+1} = z_n * (2*e0 - xy * z_n) *)
                      fun invNewton (z, kPow) =
                        if kPow >= ePow then z
                        else
                          let
                            val fac = reduceEltModPe (sub (alg, twoE0, mul (alg, xy, z)))
                            val zNext = reduceEltModPe (mul (alg, z, fac))
                          in
                            invNewton (zNext, 2 * kPow)
                          end
                      val xyInv = invNewton (e0, 1)
                      val e0s = reduceEltModPe (mul (alg, xyInv, x0s))
                    in
                      Array.update (Array.sub (eUnits, 0), s, e0s);
                      Array.update (Array.sub (eUnits, s), 0, ys0);
                      liftOff (s + 1)
                    end
                val () = liftOff 1
                fun fillRS (r, s) =
                  if r >= d then ()
                  else if s >= d then fillRS (r + 1, 1)
                  else
                    (if r <> s then
                       Array.update (Array.sub (eUnits, r), s,
                         reduceEltModPe (mul (alg, Array.sub (Array.sub (eUnits, r), 0),
                                                  Array.sub (Array.sub (eUnits, 0), s))))
                     else ();
                     fillRS (r, s + 1))
              in
                fillRS (1, 1)
              end
            (* Generators of Eichler order: peIdeal * O_A plus O_K * E_{r, s} for not (r > 0 and s = 0) *)
            val (peHnf, _) = Ideal.toMatrix peIdeal
            val n = #nCenter alg
            val peGenElts = List.tabulate (n, fn j =>
              let val gK = Nf.fromCoords (Vector.tabulate (n, fn i => Rational.fromIntInf (IntMat.sub (peHnf, i, j)))) in
                eltFromNf (alg, gK)
              end)
            val oABasis = List.tabulate (dimQ, fn j =>
              basisToAlg (alg, Vector.tabulate (dimQ, fn i => if i = j then Rational.one else Rational.zero)))
            val peOACols = List.concat (List.map (fn gK =>
              List.map (fn b => algToBasis (alg, mul (alg, gK, b))) oABasis) peGenElts)
            val okBasis = List.tabulate (n, fn j =>
              eltFromNf (alg, Nf.fromCoords (Vector.tabulate (n, fn i =>
                if i = j then Rational.one else Rational.zero))))
            val unitCols = List.concat (List.tabulate (d, fn r =>
              List.concat (List.tabulate (d, fn s =>
                if r > 0 andalso s = 0 then []
                else
                  let val ers = Array.sub (Array.sub (eUnits, r), s) in
                    List.map (fn w => algToBasis (alg, mul (alg, w, ers))) okBasis
                  end))))
            val allCols = Vector.fromList (peOACols @ unitCols)
          in
            canonicalLatFromRatMat ("CsAlg.eichlerBasis", dimQ, ratMatFromCols (dimQ, allCols))
          end
      fun interLat (Lat {hnf = h1, denom = d1}, Lat {hnf = h2, denom = d2}) : lattice =
        let
          val l = lcmInf (d1, d2)
          val m1 = IntInf.quot (l, d1)
          val m2 = IntInf.quot (l, d2)
          val a = IntMat.scale (m1, h1)
          val b = IntMat.scale (m2, h2)
          val comb = IntMat.tabulate (dimQ, 2 * dimQ, fn (r, c) =>
            if c < dimQ then IntMat.sub (a, r, c) else IntMat.sub (b, r, c - dimQ))
          val ker = IntMat.rightKerInt comb
          val uTop = IntMat.tabulate (dimQ, IntMat.cols ker, fn (r, c) => IntMat.sub (ker, r, c))
          val hInter = IntMat.colHnf (IntMat.mul (a, uTop))
        in
          normalizeLat (hInter, l)
        end
    in
      List.foldl (fn ((pr, e), acc) =>
        interLat (acc, eichlerAtPrimePow (pr, e))) idLat facs
    end

  (* ---- Lattice and Order Arithmetic (`lat*`) ---- *)

  fun latHnf (alg : t, mat : RatMat.t) : lattice =
    let
      val dimQ = #dimQ alg
    in
      if RatMat.rows mat <> dimQ then
        MathError.raiseError (MathError.DimensionMismatch, "CsAlg.latHnf", "matrix rows must equal dim_Q(A)")
      else if RatMat.cols mat = 1 then
        let
          val col0 = Vector.tabulate (dimQ, fn r => RatMat.sub (mat, r, 0))
          val x = basisToAlg (alg, col0)
          val oACols = Vector.tabulate (dimQ, fn j =>
            let
              val ej = basisToAlg (alg, Vector.tabulate (dimQ, fn i =>
                if i = j then Rational.one else Rational.zero))
            in
              algToBasis (alg, mul (alg, x, ej))
            end)
        in
          canonicalLatFromRatMat ("CsAlg.latHnf", dimQ, ratMatFromCols (dimQ, oACols))
        end
      else
        canonicalLatFromRatMat ("CsAlg.latHnf", dimQ, mat)
    end

  fun latAdd (alg : t, l1 as Lat {hnf = h1, denom = d1} : lattice,
              l2 as Lat {hnf = h2, denom = d2} : lattice) : lattice =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latAdd", dimQ, l1)
      val () = checkLatDim ("CsAlg.latAdd", dimQ, l2)
      val l = lcmInf (d1, d2)
      val m1 = IntInf.quot (l, d1)
      val m2 = IntInf.quot (l, d2)
      val comb = IntMat.tabulate (dimQ, 2 * dimQ, fn (r, c) =>
        if c < dimQ then IntInf.* (m1, IntMat.sub (h1, r, c))
        else IntInf.* (m2, IntMat.sub (h2, r, c - dimQ)))
    in
      normalizeLat (IntMat.colHnf comb, l)
    end

  fun latInter (alg : t, l1 as Lat {hnf = h1, denom = d1} : lattice,
                l2 as Lat {hnf = h2, denom = d2} : lattice) : lattice =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latInter", dimQ, l1)
      val () = checkLatDim ("CsAlg.latInter", dimQ, l2)
      val l = lcmInf (d1, d2)
      val m1 = IntInf.quot (l, d1)
      val m2 = IntInf.quot (l, d2)
      val a = IntMat.scale (m1, h1)
      val b = IntMat.scale (m2, h2)
      val comb = IntMat.tabulate (dimQ, 2 * dimQ, fn (r, c) =>
        if c < dimQ then IntMat.sub (a, r, c) else IntInf.~ (IntMat.sub (b, r, c - dimQ)))
      val ker = IntMat.rightKerInt comb
      val uTop = IntMat.tabulate (dimQ, IntMat.cols ker, fn (r, c) => IntMat.sub (ker, r, c))
      val hInter = IntMat.colHnf (IntMat.mul (a, uTop))
    in
      normalizeLat (hInter, l)
    end

  fun latMul (alg : t, l1 as Lat {hnf = h1, denom = d1} : lattice,
              l2 as Lat {hnf = h2, denom = d2} : lattice) : lattice =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latMul", dimQ, l1)
      val () = checkLatDim ("CsAlg.latMul", dimQ, l2)
      val mulTabs = #mulTableOA alg
      val denom = IntInf.* (d1, d2)
      fun mulCols (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
        let
          val acc = Array.array (dimQ, zeroI)
          fun loopI i =
            if i >= dimQ then Array.vector acc
            else
              let val ui = Vector.sub (u, i) in
                if ui = zeroI then loopI (i + 1)
                else
                  let
                    val mi = Vector.sub (mulTabs, i)
                    val mv = intMatVecMul (mi, v)
                    fun addR r =
                      if r >= dimQ then ()
                      else (Array.update (acc, r, IntInf.+ (Array.sub (acc, r), IntInf.* (ui, Vector.sub (mv, r))));
                            addR (r + 1))
                  in
                    addR 0;
                    loopI (i + 1)
                  end
              end
        in
          loopI 0
        end
      val uCols = Vector.tabulate (dimQ, fn i =>
        Vector.tabulate (dimQ, fn r => IntMat.sub (h1, r, i)))
      val vCols = Vector.tabulate (dimQ, fn j =>
        Vector.tabulate (dimQ, fn r => IntMat.sub (h2, r, j)))
      fun foldMul (i : int, hCurOpt : IntMat.t option) : IntMat.t =
        if i >= dimQ then valOf hCurOpt
        else
          let
            val ui = Vector.sub (uCols, i)
            val batch = Vector.tabulate (dimQ, fn j => mulCols (ui, Vector.sub (vCols, j)))
            val batchMat = IntMat.fromCols batch
          in
            case hCurOpt of
              NONE => foldMul (i + 1, SOME (IntMat.colHnf batchMat))
            | SOME hCur =>
                let
                  val curC = IntMat.cols hCur
                  val comb = IntMat.tabulate (dimQ, curC + dimQ, fn (r, c) =>
                    if c < curC then IntMat.sub (hCur, r, c)
                    else IntMat.sub (batchMat, r, c - curC))
                in
                  foldMul (i + 1, SOME (IntMat.colHnf comb))
                end
          end
      val hProd = foldMul (0, NONE)
    in
      normalizeLat (hProd, denom)
    end

  fun latContains (alg : t, lat as Lat {hnf = h, denom = d} : lattice, x : elt) : IntInf.int vector option =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latContains", dimQ, lat)
      val v = algToBasis (alg, x)
      val dRat = Rational.fromIntInf d
      val rhs = Array.tabulate (dimQ, fn i => Rational.* (dRat, Vector.sub (v, i)))
      val cArr = Array.array (dimQ, zeroI)
      fun backSub i =
        if i < 0 then SOME (Array.vector cArr)
        else
          let
            val rhsI = Array.sub (rhs, i)
            val hii = IntMat.sub (h, i, i)
            val ciRat = Rational./ (rhsI, Rational.fromIntInf hii)
          in
            if Rational.den ciRat <> oneI then NONE
            else
              let
                val ci = Rational.num ciRat
                fun subUp r =
                  if r >= i then ()
                  else (Array.update (rhs, r, Rational.- (Array.sub (rhs, r),
                          Rational.fromIntInf (IntInf.* (ci, IntMat.sub (h, r, i))))); subUp (r + 1))
              in
                Array.update (cArr, i, ci);
                subUp 0;
                backSub (i - 1)
              end
          end
    in
      backSub (dimQ - 1)
    end

  fun latElement (alg : t, lat as Lat {hnf = h, denom = d} : lattice, coords : IntInf.int vector) : elt =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latElement", dimQ, lat)
    in
      if Vector.length coords <> dimQ then
        MathError.raiseError (MathError.DimensionMismatch, "CsAlg.latElement", "coordinate length mismatch")
      else
        let
          val numVec = intMatVecMul (h, coords)
          val ratVec = Vector.map (fn v => Rational.make (v, d)) numVec
        in
          basisToAlg (alg, ratVec)
        end
    end

  fun latIndex (alg : t, l1 as Lat {hnf = h1, denom = d1} : lattice,
                l2 as Lat {hnf = h2, denom = d2} : lattice) : Rational.t =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latIndex", dimQ, l1)
      val () = checkLatDim ("CsAlg.latIndex", dimQ, l2)
      fun diagProd (h : IntMat.t) : IntInf.int =
        let
          fun go (i, acc) = if i >= dimQ then acc else go (i + 1, IntInf.* (acc, IntMat.sub (h, i, i)))
        in
          go (0, oneI)
        end
      val det1 = diagProd h1
      val det2 = diagProd h2
      val d1Pow = powInf (d1, dimQ)
      val d2Pow = powInf (d2, dimQ)
    in
      Rational.make (IntInf.* (det1, d2Pow), IntInf.* (det2, d1Pow))
    end

  fun latSubset (alg : t, l1 as Lat {hnf = h1, denom = d1} : lattice,
                 l2 as Lat {hnf = h2, denom = d2} : lattice) : IntInf.int option =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latSubset", dimQ, l1)
      val () = checkLatDim ("CsAlg.latSubset", dimQ, l2)
      val ratio = Rational.make (d2, d1)
      fun checkCol j =
        if j >= dimQ then true
        else
          let
            val rhs = Array.tabulate (dimQ, fn r =>
              Rational.* (ratio, Rational.fromIntInf (IntMat.sub (h1, r, j))))
            fun backSub i =
              if i < 0 then true
              else
                let
                  val ciRat = Rational./ (Array.sub (rhs, i), Rational.fromIntInf (IntMat.sub (h2, i, i)))
                in
                  if Rational.den ciRat <> oneI then false
                  else
                    let
                      val ci = Rational.num ciRat
                      fun subUp r =
                        if r >= i then ()
                        else (Array.update (rhs, r, Rational.- (Array.sub (rhs, r),
                                Rational.fromIntInf (IntInf.* (ci, IntMat.sub (h2, r, i))))); subUp (r + 1))
                    in
                      subUp 0;
                      backSub (i - 1)
                    end
                end
          in
            if backSub (dimQ - 1) then checkCol (j + 1) else false
          end
    in
      if checkCol 0 then SOME (Rational.num (latIndex (alg, l1, l2)))
      else NONE
    end

  fun latLeftTransporter (alg : t, l1 : lattice, l2 : lattice) : lattice =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latLeftTransporter", dimQ, l1)
      val () = checkLatDim ("CsAlg.latLeftTransporter", dimQ, l2)
      val mulRat = Vector.map RatMat.fromIntMat (#mulTableOA alg)
    in
      computeTransporterInBasis (dimQ, mulRat, l1, l2, true)
    end

  fun latRightTransporter (alg : t, l1 : lattice, l2 : lattice) : lattice =
    let
      val dimQ = #dimQ alg
      val () = checkLatDim ("CsAlg.latRightTransporter", dimQ, l1)
      val () = checkLatDim ("CsAlg.latRightTransporter", dimQ, l2)
      val mulRat = Vector.map RatMat.fromIntMat (#mulTableOA alg)
    in
      computeTransporterInBasis (dimQ, mulRat, l1, l2, false)
    end

  (* ---- Relative quaternion hook for `AssocAlg` over number-field centers ---- *)

  local
    fun ratMatToQMat (m : RatMat.t) : Rational.t MatCtx.mat =
      let
        val r = RatMat.rows m
        val c = RatMat.cols m
      in
        if r = 0 then Vector.fromList []
        else Vector.tabulate (r, fn i => Vector.tabulate (c, fn j => RatMat.sub (m, i, j)))
      end

    fun qMatToRatMat (r : int, c : int, m : Rational.t MatCtx.mat) : RatMat.t =
      if r = 0 then
        RatMat.transpose (RatMat.fromRows (Vector.tabulate (c, fn _ => Vector.fromList [])))
      else if c = 0 then
        RatMat.fromRows (Vector.tabulate (r, fn _ => Vector.fromList []))
      else
        RatMat.fromRows m

    fun vecToColMat (v : Rational.t vector) : Rational.t MatCtx.mat =
      Vector.tabulate (Vector.length v, fn i => Vector.fromList [Vector.sub (v, i)])

    fun colMatToVec (r : int, m : Rational.t MatCtx.mat) : Rational.t vector =
      Vector.tabulate (r, fn i => Vector.sub (Vector.sub (m, i), 0))

    fun matColsQ (r : int, m : Rational.t MatCtx.mat) : Rational.t vector vector =
      if r = 0 then Vector.fromList []
      else
        let val c = Vector.length (Vector.sub (m, 0)) in
          Vector.tabulate (c, fn j =>
            Vector.tabulate (r, fn i => Vector.sub (Vector.sub (m, i), j)))
        end

    fun colsToMatQ (r : int, cols : Rational.t vector vector) : Rational.t MatCtx.mat =
      if r = 0 then Vector.fromList []
      else
        let val c = Vector.length cols in
          Vector.tabulate (r, fn i =>
            Vector.tabulate (c, fn j => Vector.sub (Vector.sub (cols, j), i)))
        end

    fun matVecMulQ (a : Rational.t MatCtx.mat, v : Rational.t vector) : Rational.t vector =
      let val r = Vector.length a in
        if r = 0 then Vector.fromList []
        else
          let val c = Vector.length v in
            Vector.tabulate (r, fn i =>
              let
                val row = Vector.sub (a, i)
                fun loop (j, acc) =
                  if j >= c then acc
                  else loop (j + 1, Rational.+ (acc, Rational.* (Vector.sub (row, j), Vector.sub (v, j))))
              in
                loop (0, Rational.zero)
              end)
          end
      end

    fun kerSafeQ (r : int, c : int, a : Rational.t MatCtx.mat) : Rational.t MatCtx.mat * int =
      if c = 0 then (Vector.fromList [], 0)
      else if r = 0 then
        (Vector.tabulate (c, fn i =>
           Vector.tabulate (c, fn j => if i = j then Rational.one else Rational.zero)), c)
      else
        let
          val k = MatCtx.rightKer RingCtx.ratFieldCtx a
          val kCols = if Vector.length k = 0 then 0 else Vector.length (Vector.sub (k, 0))
        in
          (k, kCols)
        end

    fun assocOneElt (al : AssocAlg.t) : AssocAlg.elt =
      #one (AssocAlg.ringCtx al)

    fun assocScaleQ (c : Rational.t, x : AssocAlg.elt) : AssocAlg.elt =
      AssocAlg.fromCoords (Vector.map (fn v => Rational.* (c, v)) (AssocAlg.toCoords x))

    fun assocMinPolyQ (al : AssocAlg.t, x : AssocAlg.elt) : RatPoly.t =
      RatMat.minPoly (AssocAlg.toMatrix (al, x, false))

    fun fieldFindGenQ (al : AssocAlg.t) : AssocAlg.elt * RatPoly.t =
      let
        val d = AssocAlg.dim al
        val oneElt = assocOneElt al
        fun tryElt (x : AssocAlg.elt) : AssocAlg.elt * RatPoly.t =
          let
            val mx = assocMinPolyQ (al, x)
            val deg = RatPoly.degree mx
          in
            if deg = d then (x, mx)
            else
              let
                val fctx = RingCtx.ratFieldCtx
                fun powCols (cur, j, colsRev) =
                  if j >= deg then colsToMatQ (d, Vector.fromList (List.rev colsRev))
                  else powCols (AssocAlg.mul (al, cur, x), j + 1, AssocAlg.toCoords cur :: colsRev)
                val spanMat = powCols (oneElt, 0, [])
                fun findOutside j =
                  if j >= d then
                    MathError.raiseError (MathError.Singular, "CsAlg.relQuatHook", "field generator search failed")
                  else
                    let val ej = Vector.tabulate (d, fn i => if i = j then Rational.one else Rational.zero) in
                      case inverseImageRightCtx fctx (spanMat, vecToColMat ej) of
                        SOME _ => findOutside (j + 1)
                      | NONE => AssocAlg.fromCoords ej
                    end
                val ej = findOutside 0
                fun tryC c =
                  let
                    val xc = AssocAlg.add (al, x, assocScaleQ (Rational.fromInt c, ej))
                    val mxc = assocMinPolyQ (al, xc)
                  in
                    if RatPoly.degree mxc > deg then tryElt xc else tryC (c + 1)
                  end
              in
                tryC 1
              end
          end
      in
        tryElt oneElt
      end

    fun quaternionNormalFormZ (sAlg : AssocAlg.t) : {
          zAlg : AssocAlg.t,
          incZ : RatMat.t,
          zGen : AssocAlg.elt,
          zPoly : RatPoly.t,
          nf : Nf.t,
          thetaScale : IntInf.int,
          a : Nf.elt,
          b : Nf.elt,
          aCoordsZ : Rational.t vector,
          bCoordsZ : Rational.t vector,
          iElt : AssocAlg.elt,
          jElt : AssocAlg.elt,
          kElt : AssocAlg.elt
        } option =
      let
        val d = AssocAlg.dim sAlg
        val (zAlg, incZ) = AssocAlg.center sAlg
        val c = AssocAlg.dim zAlg
      in
        if AssocAlg.char sAlg <> zeroI orelse d <> 4 * c orelse c <= 1 then NONE
        else
          let
            val fctx = RingCtx.ratFieldCtx
            val rCtx = #ring fctx
            val (zGenInZ, zPoly) = fieldFindGenQ zAlg
            val zGenVec = matVecMulQ (ratMatToQMat incZ, AssocAlg.toCoords zGenInZ)
            val zGen = AssocAlg.fromCoords zGenVec
            val oneS = assocOneElt sAlg
            (* Build monic integer polynomial for theta = D * zGen *)
            val zPolyCs = RatPoly.toCoeffs zPoly
            val denScale = Vector.foldl (fn (r, acc) => Rational.lcm (acc, Rational.den r)) oneI zPolyCs
            val intCoeffs = Vector.tabulate (c + 1, fn k =>
              let
                val ck = RatPoly.coeff (zPoly, k)
                val powD = powInf (denScale, c - k)
              in
                Rational.num (Rational.* (ck, Rational.fromIntInf powD))
              end)
            val intPoly = IntPoly.fromCoeffs intCoeffs
            val nf = Nf.init {poly = intPoly, prec = 128, partialMaxOrder = false}
            val incZQ = ratMatToQMat incZ
            val zCols = matColsQ (d, incZQ)
            val zGenPowMat =
              let
                fun go (cur, j, colsRev) =
                  if j >= c then colsToMatQ (d, Vector.fromList (List.rev colsRev))
                  else go (AssocAlg.mul (sAlg, cur, zGen), j + 1, AssocAlg.toCoords cur :: colsRev)
              in
                go (oneS, 0, [])
              end
            (* Pure trace-0 over Z: x in S has Tr_{S/Z}(x) = 0 iff Tr(L_{z_a * x}) = 0 for all a = 0..c-1 *)
            val basisS = List.tabulate (d, fn j =>
              AssocAlg.fromCoords (Vector.tabulate (d, fn k => if k = j then Rational.one else Rational.zero)))
            val trEqs = Vector.tabulate (c, fn a =>
              let val za = AssocAlg.fromCoords (Vector.sub (zCols, a)) in
                Vector.tabulate (d, fn j => AssocAlg.trace (sAlg, AssocAlg.mul (sAlg, za, List.nth (basisS, j))))
              end)
            val (v0Mat, v0Cols) = kerSafeQ (c, d, trEqs)
          in
            if v0Cols < 3 * c then NONE
            else
              let
                val v0Vecs = matColsQ (d, v0Mat)
                fun extractZIfInZ (x : AssocAlg.elt) : Rational.t vector option =
                  case inverseImageRightCtx fctx (zGenPowMat, vecToColMat (AssocAlg.toCoords x)) of
                    SOME sol => SOME (colMatToVec (c, sol))
                  | NONE => NONE
                val pCands =
                  let
                    val singles = List.tabulate (v0Cols, fn idx => AssocAlg.fromCoords (Vector.sub (v0Vecs, idx)))
                    val v0First = AssocAlg.fromCoords (Vector.sub (v0Vecs, 0))
                    val sums = List.tabulate (v0Cols - 1, fn off =>
                      AssocAlg.add (sAlg, v0First, AssocAlg.fromCoords (Vector.sub (v0Vecs, off + 1))))
                  in
                    singles @ sums
                  end
                fun isZeroZ v =
                  Vector.foldl (fn (r, ok) => ok andalso Rational.isZero r) true v
                fun findI [] = NONE
                  | findI (cand :: rest) =
                      case extractZIfInZ (AssocAlg.sqr (sAlg, cand)) of
                        NONE => findI rest
                      | SOME aZ =>
                          if isZeroZ aZ then findI rest else SOME (cand, aZ)
              in
                case findI pCands of
                  NONE => NONE
                | SOME (iElt, aZ) =>
                    let
                      val li = ratMatToQMat (AssocAlg.toMatrix (sAlg, iElt, false))
                      val ri = ratMatToQMat (AssocAlg.toMatrix (sAlg, iElt, true))
                      val antiSys = MatCtx.add rCtx (li, ri)
                      val (antiKer, antiCols) = kerSafeQ (d, d, antiSys)
                    in
                      if antiCols < 2 * c then NONE
                      else
                        let
                          val aCols = matColsQ (d, antiKer)
                          val jCands =
                            let
                              val singles = List.tabulate (antiCols, fn idx => AssocAlg.fromCoords (Vector.sub (aCols, idx)))
                              val aFirst = AssocAlg.fromCoords (Vector.sub (aCols, 0))
                              val sums = List.tabulate (antiCols - 1, fn off =>
                                AssocAlg.add (sAlg, aFirst, AssocAlg.fromCoords (Vector.sub (aCols, off + 1))))
                            in
                              singles @ sums
                            end
                          fun findJ [] = NONE
                            | findJ (cand :: rest) =
                                case extractZIfInZ (AssocAlg.sqr (sAlg, cand)) of
                                  NONE => findJ rest
                                | SOME bZ =>
                                    if isZeroZ bZ then findJ rest else SOME (cand, bZ)
                        in
                          case findJ jCands of
                            NONE => NONE
                          | SOME (jElt, bZ) =>
                              let
                                val kElt = AssocAlg.mul (sAlg, iElt, jElt)
                                fun zVecToNf (v : Rational.t vector) : Nf.elt =
                                  let
                                    val scaledPoly = RatPoly.fromCoeffs (Vector.tabulate (c, fn k =>
                                      Rational./ (Vector.sub (v, k), Rational.fromIntInf (powInf (denScale, k)))))
                                  in
                                    Nf.algToBasis (nf, scaledPoly)
                                  end
                              in
                                SOME {
                                  zAlg = zAlg,
                                  incZ = incZ,
                                  zGen = zGen,
                                  zPoly = zPoly,
                                  nf = nf,
                                  thetaScale = denScale,
                                  a = zVecToNf aZ,
                                  b = zVecToNf bZ,
                                  aCoordsZ = aZ,
                                  bCoordsZ = bZ,
                                  iElt = iElt,
                                  jElt = jElt,
                                  kElt = kElt
                                }
                              end
                        end
                    end
              end
          end
      end

    fun ramifiedPlacesNf (nf : Nf.t, a : Nf.elt, b : Nf.elt) : int list * Nf.prime_ideal list =
      let
        val sa = Nf.eltSign (nf, a)
        val sb = Nf.eltSign (nf, b)
        val r1 = #1 (Nf.sign nf)
        fun collectReal (i, acc) =
          if i >= r1 then List.rev acc
          else if Vector.sub (sa, i) = ~1 andalso Vector.sub (sb, i) = ~1 then
            collectReal (i + 1, i :: acc)
          else collectReal (i + 1, acc)
        val realPlaces = collectReal (0, [])
        val na = Nf.eltNorm (nf, a)
        val nb = Nf.eltNorm (nf, b)
        val prodInt = IntInf.* (twoI,
          IntInf.* (IntInf.* (IntInf.abs (Rational.num na), Rational.den na),
                    IntInf.* (IntInf.abs (Rational.num nb), Rational.den nb)))
        val primes = List.map #1 (#factors (FactorInt.factorInt prodInt))
        val primeIdeals = List.concat (List.map (fn pr => Ideal.primeDec (nf, pr, NONE)) primes)
        val ramIdeals = List.filter (fn pr => Nf.hilbert (nf, a, b, SOME pr) < 0) primeIdeals
      in
        (realPlaces, ramIdeals)
      end

    fun relQuatIsDivision (sAlg : AssocAlg.t) : bool option =
      case quaternionNormalFormZ sAlg of
        NONE => NONE
      | SOME {nf, a, b, ...} =>
          let val (rPlaces, fPlaces) = ramifiedPlacesNf (nf, a, b) in
            SOME (not (null rPlaces andalso null fPlaces))
          end

    fun isoQuatZ (sAlg : AssocAlg.t, tAlg : AssocAlg.t) : RatMat.t option =
      case (quaternionNormalFormZ sAlg, quaternionNormalFormZ tAlg) of
        (SOME q1, SOME q2) =>
          let
            val isosZ = Nf.isIsom (#nf q1, #nf q2)
            val fctx = RingCtx.ratFieldCtx
            val rCtx = #ring fctx
            val d = AssocAlg.dim sAlg
            val c = AssocAlg.dim (#zAlg q1)
            val oneS = assocOneElt sAlg
            val oneT = assocOneElt tAlg
            fun evalPolyInAlg (al : AssocAlg.t, gen : AssocAlg.elt, poly : RatPoly.t) : AssocAlg.elt =
              AssocAlg.polEval (al, poly, gen)
            fun tryZIso [] = NONE
              | tryZIso (embPoly :: restIsos) =
                  let
                    val embZGen1InT =
                      let
                        val scaledEmb = RatPoly.scale (Rational.make (oneI, #thetaScale q1),
                          RatPoly.subst (embPoly, RatPoly.scale (Rational.fromIntInf (#thetaScale q2), RatPoly.x)))
                      in
                        evalPolyInAlg (tAlg, #zGen q2, scaledEmb)
                      end
                    val a1Poly = RatPoly.fromCoeffs (#aCoordsZ q1)
                    val b1Poly = RatPoly.fromCoeffs (#bCoordsZ q1)
                    val embZGen1NfPoly = RatPoly.scale (Rational.make (oneI, #thetaScale q1),
                      RatPoly.subst (embPoly, RatPoly.scale (Rational.fromIntInf (#thetaScale q2), RatPoly.x)))
                    val zGen1AsNf2 = Nf.algToBasis (#nf q2,
                      RatPoly.subst (embZGen1NfPoly, RatPoly.scale (Rational.make (oneI, #thetaScale q2), RatPoly.x)))
                    fun evalPolyNf (k : Nf.t, x : Nf.elt, p : RatPoly.t) : Nf.elt =
                      let
                        val deg = RatPoly.degree p
                        fun go (j, acc) =
                          if j < 0 then acc
                          else
                            let val cj = Nf.algToBasis (k, RatPoly.const (RatPoly.coeff (p, j))) in
                              if j = deg then go (j - 1, cj)
                              else go (j - 1, Nf.eltAdd (k, Nf.eltMul (k, acc, x), cj))
                            end
                      in
                        if deg < 0 then Nf.zero k else go (deg, Nf.zero k)
                      end
                    val a1Nf2 = evalPolyNf (#nf q2, zGen1AsNf2, a1Poly)
                    val b1Nf2 = evalPolyNf (#nf q2, zGen1AsNf2, b1Poly)
                    val (r1, f1) = ramifiedPlacesNf (#nf q2, a1Nf2, b1Nf2)
                    val (r2, f2) = ramifiedPlacesNf (#nf q2, #a q2, #b q2)
                    fun samePrimes (l1 : Nf.prime_ideal list, l2 : Nf.prime_ideal list) =
                      List.length l1 = List.length l2 andalso
                      List.all (fn p1 => List.exists (fn p2 =>
                        #p p1 = #p p2 andalso #e p1 = #e p2 andalso #f p1 = #f p2 andalso
                        Ideal.fromPrime (#nf q2, p1) = Ideal.fromPrime (#nf q2, p2)) l2) l1
                  in
                    if r1 <> r2 orelse not (samePrimes (f1, f2)) then tryZIso restIsos
                    else if null r2 andalso null f2 then
                      (* Both split as M_2(Z): let AssocAlg.isIsomWithHook handle via splitSimpleQ *)
                      NONE
                    else
                      let
                        val nf2 = #nf q2
                        val zK2 = Nf.zero nf2
                        val oK2 = Nf.one nf2
                        fun nfEltToTAlg (e : Nf.elt) : AssocAlg.elt =
                          let
                            val rp = Nf.basisToAlg (nf2, e)
                            val zGen2Poly = RatPoly.subst (rp, RatPoly.scale (Rational.fromIntInf (#thetaScale q2), RatPoly.x))
                          in
                            evalPolyInAlg (tAlg, #zGen q2, zGen2Poly)
                          end
                        fun asRatNf (e : Nf.elt) : Rational.t option =
                          let val rp = Nf.basisToAlg (nf2, e) in
                            if RatPoly.degree rp <= 0 then SOME (RatPoly.coeff (rp, 0))
                            else NONE
                          end
                        fun solveBinaryQuadNf (pCoef : Nf.elt, qCoef : Nf.elt, rCoef : Nf.elt)
                              : (Nf.elt * Nf.elt) option =
                          if rCoef = zK2 then SOME (zK2, zK2)
                          else
                            case Nf.eltIsSquare (nf2, Nf.eltDiv (nf2, rCoef, pCoef)) of
                              SOME u => SOME (u, zK2)
                            | NONE =>
                                case Nf.eltIsSquare (nf2, Nf.eltDiv (nf2, rCoef, qCoef)) of
                                  SOME v => SOME (zK2, v)
                                | NONE =>
                                    let
                                      val delta = Nf.eltDiv (nf2, Nf.eltSub (nf2, zK2, qCoef), pCoef)
                                      val rhs = Nf.eltDiv (nf2, rCoef, pCoef)
                                    in
                                      case Nf.eltIsSquare (nf2, delta) of
                                        SOME s =>
                                          let
                                            val twoK = Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt 2))
                                            val u = Nf.eltDiv (nf2, Nf.eltAdd (nf2, rhs, oK2), twoK)
                                            val v = Nf.eltDiv (nf2, Nf.eltSub (nf2, rhs, oK2), Nf.eltMul (nf2, twoK, s))
                                          in
                                            SOME (u, v)
                                          end
                                      | NONE =>
                                          let
                                            val relP = Vector.fromList [Nf.eltSub (nf2, zK2, delta), zK2, oK2]
                                            val rnf = Rnf.init (nf2, relP)
                                            val nCtx = Rnf.isNormInit (nf2, relP, false)
                                            val (solRel, obs) = Rnf.isNorm (nCtx, rhs)
                                          in
                                            if obs <> oK2 then NONE
                                            else
                                              let
                                                val pSol = Rnf.basisToAlg (rnf, solRel)
                                                val u = if Vector.length pSol > 0 then Vector.sub (pSol, 0) else zK2
                                                val v = if Vector.length pSol > 1 then Vector.sub (pSol, 1) else zK2
                                              in
                                                SOME (u, v)
                                              end
                                          end
                                    end
                        fun findX () : AssocAlg.elt option =
                          let
                            val ratio1 = Nf.eltDiv (nf2, a1Nf2, #a q2)
                            val ratio2 = Nf.eltDiv (nf2, a1Nf2, #b q2)
                            val ratio3 = Nf.eltDiv (nf2, a1Nf2, Nf.eltSub (nf2, zK2, Nf.eltMul (nf2, #a q2, #b q2)))
                            fun tryQuadQ () =
                              case (asRatNf a1Nf2, asRatNf (#a q2), asRatNf (#b q2)) of
                                (SOME a1Q, SOME a2Q, SOME b2Q) =>
                                  let
                                    val denLcm = Rational.lcm (Rational.lcm (Rational.den a2Q, Rational.den b2Q),
                                                   Rational.lcm (Rational.den (Rational.* (a2Q, b2Q)), Rational.den a1Q))
                                    val c1 = Rational.num (Rational.* (a2Q, Rational.fromIntInf denLcm))
                                    val c2 = Rational.num (Rational.* (b2Q, Rational.fromIntInf denLcm))
                                    val c3 = Rational.num (Rational.* (Rational.~ (Rational.* (a2Q, b2Q)), Rational.fromIntInf denLcm))
                                    val c4 = Rational.num (Rational.* (Rational.~ a1Q, Rational.fromIntInf denLcm))
                                  in
                                    case QuadForm.solve (IntMat.diagonal (Vector.fromList [c1, c2, c3, c4])) of
                                      QuadForm.Isotropic vec =>
                                        let val tv = Vector.sub (vec, 3) in
                                          if tv = zeroI then NONE
                                          else
                                            let
                                              val uq = Rational.make (Vector.sub (vec, 0), tv)
                                              val vq = Rational.make (Vector.sub (vec, 1), tv)
                                              val wq = Rational.make (Vector.sub (vec, 2), tv)
                                            in
                                              SOME (AssocAlg.add (tAlg, AssocAlg.add (tAlg,
                                                assocScaleQ (uq, #iElt q2),
                                                assocScaleQ (vq, #jElt q2)),
                                                assocScaleQ (wq, #kElt q2)))
                                            end
                                        end
                                    | QuadForm.LocalObstruction _ => NONE
                                  end
                              | _ => NONE
                            fun trySmall (v : int, w : int) =
                              if v > 3 then NONE
                              else if w > 3 then trySmall (v + 1, ~3)
                              else
                                let
                                  val vNf = Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt v))
                                  val wNf = Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt w))
                                  val rhsNf = Nf.eltAdd (nf2,
                                    Nf.eltSub (nf2, a1Nf2, Nf.eltMul (nf2, #b q2, Nf.eltMul (nf2, vNf, vNf))),
                                    Nf.eltMul (nf2, Nf.eltMul (nf2, #a q2, #b q2), Nf.eltMul (nf2, wNf, wNf)))
                                  val uSq = Nf.eltDiv (nf2, rhsNf, #a q2)
                                in
                                  case Nf.eltIsSquare (nf2, uSq) of
                                    SOME uNf =>
                                      SOME (AssocAlg.add (tAlg, AssocAlg.add (tAlg,
                                        AssocAlg.mul (tAlg, nfEltToTAlg uNf, #iElt q2),
                                        assocScaleQ (Rational.fromInt v, #jElt q2)),
                                        assocScaleQ (Rational.fromInt w, #kElt q2)))
                                  | NONE => trySmall (v, w + 1)
                                end
                            fun tryNormW () =
                              let
                                val ab2 = Nf.eltMul (nf2, #a q2, #b q2)
                                val delta = Nf.eltDiv (nf2, Nf.eltSub (nf2, zK2, #b q2), #a q2)
                                val okBasis = List.tabulate (c, fn i =>
                                  Nf.fromCoords (Vector.tabulate (c, fn j => if i = j then Rational.one else Rational.zero)))
                                val intWs = List.map (fn wInt => Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt wInt))) [0, 1, 2, 3, 4, 5]
                                val basisWs =
                                  okBasis @
                                  List.map (fn b => Nf.eltAdd (nf2, oK2, b)) okBasis @
                                  List.map (fn b => Nf.eltSub (nf2, oK2, b)) okBasis
                                val wCands = intWs @ basisWs
                              in
                                case Nf.eltIsSquare (nf2, delta) of
                                  SOME _ =>
                                    (case solveBinaryQuadNf (#a q2, #b q2, a1Nf2) of
                                       SOME (uNf, vNf) =>
                                         SOME (AssocAlg.add (tAlg, AssocAlg.mul (tAlg, nfEltToTAlg uNf, #iElt q2),
                                                                   AssocAlg.mul (tAlg, nfEltToTAlg vNf, #jElt q2)))
                                     | NONE => NONE)
                                | NONE =>
                                    let
                                      val relP = Vector.fromList [Nf.eltSub (nf2, zK2, delta), zK2, oK2]
                                      val rnf = Rnf.init (nf2, relP)
                                      val nCtx = Rnf.isNormInit (nf2, relP, false)
                                      fun scanW [] = NONE
                                        | scanW (wNf :: restW) =
                                            let
                                              val rTarget = Nf.eltAdd (nf2, a1Nf2, Nf.eltMul (nf2, ab2, Nf.eltMul (nf2, wNf, wNf)))
                                            in
                                              if rTarget = zK2 then
                                                SOME (AssocAlg.mul (tAlg, nfEltToTAlg wNf, #kElt q2))
                                              else
                                                let
                                                  val rhs = Nf.eltDiv (nf2, rTarget, #a q2)
                                                  val (solRel, obs) = Rnf.isNorm (nCtx, rhs)
                                                in
                                                  if obs <> oK2 then scanW restW
                                                  else
                                                    let
                                                      val pSol = Rnf.basisToAlg (rnf, solRel)
                                                      val uNf = if Vector.length pSol > 0 then Vector.sub (pSol, 0) else zK2
                                                      val vNf = if Vector.length pSol > 1 then Vector.sub (pSol, 1) else zK2
                                                    in
                                                      SOME (AssocAlg.add (tAlg, AssocAlg.add (tAlg,
                                                        AssocAlg.mul (tAlg, nfEltToTAlg uNf, #iElt q2),
                                                        AssocAlg.mul (tAlg, nfEltToTAlg vNf, #jElt q2)),
                                                        AssocAlg.mul (tAlg, nfEltToTAlg wNf, #kElt q2)))
                                                    end
                                                end
                                            end
                                    in
                                      scanW wCands
                                    end
                              end
                          in
                            case Nf.eltIsSquare (nf2, ratio1) of
                              SOME s => SOME (AssocAlg.mul (tAlg, nfEltToTAlg s, #iElt q2))
                            | NONE =>
                                case Nf.eltIsSquare (nf2, ratio2) of
                                  SOME s => SOME (AssocAlg.mul (tAlg, nfEltToTAlg s, #jElt q2))
                                | NONE =>
                                    case Nf.eltIsSquare (nf2, ratio3) of
                                      SOME s => SOME (AssocAlg.mul (tAlg, nfEltToTAlg s, #kElt q2))
                                    | NONE =>
                                        (case tryQuadQ () of
                                           SOME x => SOME x
                                         | NONE =>
                                             case trySmall (0, ~3) of
                                               SOME x => SOME x
                                             | NONE => tryNormW ())
                          end
                      in
                        case findX () of
                          NONE => tryZIso restIsos
                        | SOME xElt =>
                            let
                              val lx = ratMatToQMat (AssocAlg.toMatrix (tAlg, xElt, false))
                              val rx = ratMatToQMat (AssocAlg.toMatrix (tAlg, xElt, true))
                              val (antiKer, antiCols) = kerSafeQ (d, d, MatCtx.add rCtx (lx, rx))
                              val aCols = matColsQ (d, antiKer)
                              val y0 = AssocAlg.fromCoords (Vector.sub (aCols, 0))
                              fun nfFromZInT (y2 : AssocAlg.elt) : Nf.elt option =
                                let
                                  val zPow2 =
                                    let
                                      fun go (cur, j, colsRev) =
                                        if j >= c then colsToMatQ (d, Vector.fromList (List.rev colsRev))
                                        else go (AssocAlg.mul (tAlg, cur, #zGen q2), j + 1, AssocAlg.toCoords cur :: colsRev)
                                    in go (oneT, 0, []) end
                                in
                                  case inverseImageRightCtx fctx (zPow2, vecToColMat (AssocAlg.toCoords y2)) of
                                    NONE => NONE
                                  | SOME sol =>
                                      let
                                        val v = colMatToVec (c, sol)
                                        val scaledPoly = RatPoly.fromCoeffs (Vector.tabulate (c, fn k =>
                                          Rational./ (Vector.sub (v, k), Rational.fromIntInf (powInf (#thetaScale q2, k)))))
                                      in
                                        SOME (Nf.algToBasis (nf2, scaledPoly))
                                      end
                                end
                              fun findY () =
                                if antiCols < 2 then NONE
                                else
                                  case nfFromZInT (AssocAlg.sqr (tAlg, y0)) of
                                    NONE => NONE
                                  | SOME y0Sq =>
                                      let
                                        val ly0 = ratMatToQMat (AssocAlg.toMatrix (tAlg, y0, false))
                                        val ry0 = ratMatToQMat (AssocAlg.toMatrix (tAlg, y0, true))
                                        val orthSys = MatCtx.mul rCtx (MatCtx.add rCtx (ly0, ry0), antiKer)
                                        val (oKer, oCols) = kerSafeQ (d, antiCols, orthSys)
                                      in
                                        if oCols < 1 then NONE
                                        else
                                          let
                                            val y1Vec = matVecMulQ (antiKer, Vector.tabulate (antiCols, fn i => Vector.sub (Vector.sub (oKer, i), 0)))
                                            val y1 = AssocAlg.fromCoords y1Vec
                                          in
                                            case nfFromZInT (AssocAlg.sqr (tAlg, y1)) of
                                              NONE => NONE
                                            | SOME y1Sq =>
                                                case solveBinaryQuadNf (y0Sq, y1Sq, b1Nf2) of
                                                  SOME (aNf, bNf) =>
                                                    SOME (AssocAlg.add (tAlg, AssocAlg.mul (tAlg, nfEltToTAlg aNf, y0),
                                                                              AssocAlg.mul (tAlg, nfEltToTAlg bNf, y1)))
                                                | NONE => NONE
                                          end
                                      end
                            in
                              case findY () of
                                NONE => tryZIso restIsos
                              | SOME yElt =>
                                  let
                                    val zElt = AssocAlg.mul (tAlg, xElt, yElt)
                                    fun buildQBas (alg : AssocAlg.t, oneA : AssocAlg.elt, zG : AssocAlg.elt,
                                                   iE : AssocAlg.elt, jE : AssocAlg.elt, kE : AssocAlg.elt) =
                                      let
                                        val gens = [oneA, iE, jE, kE]
                                        val cols = List.concat (List.map (fn g =>
                                          let
                                            fun powZ (curZ, a, accRev) =
                                              if a >= c then List.rev accRev
                                              else
                                                let val pv = AssocAlg.toCoords (AssocAlg.mul (alg, curZ, g)) in
                                                  powZ (AssocAlg.mul (alg, curZ, zG), a + 1, pv :: accRev)
                                                end
                                          in
                                            powZ (oneA, 0, [])
                                          end) gens)
                                      in
                                        colsToMatQ (d, Vector.fromList cols)
                                      end
                                    val b1Mat = buildQBas (sAlg, oneS, #zGen q1, #iElt q1, #jElt q1, #kElt q1)
                                    val b2Mat = buildQBas (tAlg, oneT, embZGen1InT, xElt, yElt, zElt)
                                  in
                                    case MatCtx.invOpt fctx b1Mat of
                                      NONE => tryZIso restIsos
                                    | SOME invB1 => SOME (qMatToRatMat (d, d, MatCtx.mul rCtx (b2Mat, invB1)))
                                  end
                            end
                      end
                  end
          in
            tryZIso isosZ
          end
      | _ => NONE
  in
    val relQuatHook : AssocAlg.rel_quat_hook = {
      isDivision = relQuatIsDivision,
      isIsom = isoQuatZ
    }
  end
end
