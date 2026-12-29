(* Relative number field extensions `L / K` and Dedekind pseudo-matrices:
   HNF/SNF over `O_K`, pseudo-bases, Steinitz classes, relative discriminants,
   conductors, Kummer extensions, relative norm equations, and relative ideal
   arithmetic.

   Implements: RNF *)

structure Rnf :> RNF =
struct
  (* ---- Types ---- *)

  type pseudo_mat = {
    mat : Nf.elt vector vector,
    ideals : Ideal.t vector
  }

  type rel_ideal = pseudo_mat

  datatype rel_elt = RelElt of Nf.elt vector

  type t = {
    baseNf : Nf.t,
    absNf : Nf.t,
    relPoly : Nf.elt PolyCtx.poly,
    degK : int,
    degRel : int,
    baseRoot : RatPoly.t,
    shift : int,
    yInAbs : RatPoly.t,
    thetaElt : Nf.elt,
    yElt : Nf.elt,
    matKyToAbs : RatMat.t,
    matAbsToKy : RatMat.t,
    pseudoBasis : pseudo_mat,
    hInv : Nf.elt vector vector,
    mulMatsW : Nf.elt vector vector vector,
    relDisc : Ideal.t * Nf.elt,
    relDet : Ideal.t
  }

  type norm_ctx = {
    rnf : t,
    prove : bool,
    isGalois : bool,
    bnfK : Bnf.t,
    bnfL : Bnf.t,
    basePrimes : IntInf.int list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  fun lllBallCols (prec : int) (opts : {delta : Rational.t}) (basisCols : BallLinAlg.real_mat) : IntMat.t =
    IntMat.transpose (Lattice.lllBall prec opts (BallLinAlg.realTranspose basisCols))

  fun subIndex (sub : AbelianGroup.subgroup) : IntInf.int =
    case #index sub of
      SOME idx => idx
    | NONE => MathError.raiseError (MathError.Domain, "Rnf", "subgroup must have finite index")

  (* ---- Small integer, Nf.elt, PolyCtx, and matrix helpers ---- *)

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
      fun go (r0 : IntInf.int, r1 : IntInf.int,
              s0 : IntInf.int, s1 : IntInf.int,
              t0 : IntInf.int, t1 : IntInf.int) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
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

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = extGcdInf (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "Rnf.invMod",
          "element not invertible modulo modulus")
      else IntInf.mod (u, m)
    end

  fun modPowInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        fun go (base : IntInf.int, exp : IntInf.int, acc : IntInf.int) : IntInf.int =
          if exp <= zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (exp, oneI) <> zeroI then
                  IntInf.mod (IntInf.* (acc, base), m)
                else acc
              val base' = IntInf.mod (IntInf.* (base, base), m)
            in
              go (base', IntInf.~>> (exp, 0w1), acc')
            end
      in
        go (IntInf.mod (b, m), e, oneI)
      end

  fun fromIntElt (k : Nf.t, c : IntInf.int) : Nf.elt =
    let
      val n = Nf.degree k
    in
      Nf.fromCoords (Vector.tabulate (n, fn i =>
        if i = 0 then Rational.fromIntInf c else Rational.zero))
    end

  fun fromRationalElt (k : Nf.t, q : Rational.t) : Nf.elt =
    let
      val n = Nf.degree k
    in
      Nf.fromCoords (Vector.tabulate (n, fn i =>
        if i = 0 then q else Rational.zero))
    end

  fun isZeroElt (x : Nf.elt) : bool =
    Vector.all Rational.isZero (Nf.toCoords x)

  fun negElt (k : Nf.t, x : Nf.elt) : Nf.elt =
    Nf.eltSub (k, Nf.zero k, x)

  fun isZeroIdl (idl : Ideal.t) : bool =
    let
      val (h, _) = Ideal.toMatrix idl
    in
      IntMat.rows h = 0 orelse IntMat.sub (h, 0, 0) = zeroI
    end

  fun isIntegralOneIdl (idl : Ideal.t) : bool =
    let
      val (h, den) = Ideal.toMatrix idl
    in
      den = oneI andalso IntMat.rows h > 0 andalso IntMat.isDiagonal h andalso
      IntMat.sub (h, 0, 0) = oneI
    end

  fun samePrime (k : Nf.t, p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : bool =
    #p p1 = #p p2 andalso #e p1 = #e p2 andalso #f p1 = #f p2 andalso
    Ideal.fromPrime (k, p1) = Ideal.fromPrime (k, p2)

  fun checkIdlField (oper : string, k : Nf.t, idl : Ideal.t) : unit =
    let
      val (h, _) = Ideal.toMatrix idl
    in
      if IntMat.rows h <> Nf.degree k orelse IntMat.cols h <> Nf.degree k then
        MathError.raiseError (MathError.DimensionMismatch, oper,
          "ideal dimension does not match base field degree")
      else ()
    end

  fun validatePseudoMat (oper : string, k : Nf.t, pm : pseudo_mat) : int * int =
    let
      val mat = #mat pm
      val ideals = #ideals pm
      val r = Vector.length mat
      val m = Vector.length ideals
      fun checkRow i =
        if i >= r then ()
        else if Vector.length (Vector.sub (mat, i)) <> m then
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "pseudo-matrix row length does not match ideals vector")
        else checkRow (i + 1)
      fun checkIdl j =
        if j >= m then ()
        else (checkIdlField (oper, k, Vector.sub (ideals, j)); checkIdl (j + 1))
    in
      checkRow 0;
      checkIdl 0;
      (r, m)
    end

  fun transposeEltMat (mat : Nf.elt vector vector) : Nf.elt vector vector =
    let
      val r = Vector.length mat
    in
      if r = 0 then Vector.fromList []
      else
        let
          val c = Vector.length (Vector.sub (mat, 0))
        in
          Vector.tabulate (c, fn j =>
            Vector.tabulate (r, fn i => Vector.sub (Vector.sub (mat, i), j)))
        end
    end

  fun makeMonicKPoly (k : Nf.t, p : Nf.elt PolyCtx.poly)
        : Nf.elt * Nf.elt PolyCtx.poly =
    let
      val degK = Nf.degree k
      val () = Vector.app (fn c =>
        if Vector.length (Nf.toCoords c) <> degK then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.makeMonicKPoly",
            "relative polynomial coefficient does not match base field degree")
        else ()) p
      val fctx = Nf.fieldCtx k
      val rctx = #ring fctx
      val pNorm = PolyCtx.normalize rctx p
      val d = PolyCtx.degree pNorm
    in
      if d < 0 then
        MathError.raiseError (MathError.Domain, "Rnf.makeMonicKPoly",
          "relative polynomial cannot be zero")
      else
        let
          val lc = Vector.sub (pNorm, d)
        in
          if lc = Nf.one k then (lc, pNorm)
          else
            let
              val invLc = #inv fctx lc
            in
              (lc, Vector.tabulate (d + 1, fn i =>
                if i = d then Nf.one k else Nf.eltMul (k, Vector.sub (pNorm, i), invLc)))
            end
        end
    end

  fun evalKPolyAtRat (k : Nf.t, p : Nf.elt PolyCtx.poly, x : Rational.t) : Nf.elt =
    let
      val xElt = fromRationalElt (k, x)
      val d = PolyCtx.degree p
      fun horner (i : int, acc : Nf.elt) : Nf.elt =
        if i < 0 then acc
        else horner (i - 1, Nf.eltAdd (k, Nf.eltMul (k, acc, xElt), Vector.sub (p, i)))
    in
      if d < 0 then Nf.zero k else horner (d, Nf.zero k)
    end

  fun substShiftKPoly (k : Nf.t, p : Nf.elt PolyCtx.poly, c : Nf.elt) : Nf.elt PolyCtx.poly =
    (* Computes p(y + c) in K[y] *)
    let
      val fctx = Nf.fieldCtx k
      val rctx = #ring fctx
      val pRing = PolyCtx.polyRingCtx rctx
      val arg = Vector.fromList [c, Nf.one k]
      val d = PolyCtx.degree p
      fun horner (i : int, acc : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
        if i < 0 then acc
        else
          let
            val ci = Vector.fromList [Vector.sub (p, i)]
          in
            horner (i - 1, #add pRing (#mul pRing (acc, arg), ci))
          end
    in
      if d < 0 then Vector.fromList [] else horner (d, Vector.fromList [])
    end

  fun mulKPolyMod (k : Nf.t, a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly,
                   modulus : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    let
      val fctx = Nf.fieldCtx k
      val rctx = #ring fctx
      val prod = PolyCtx.mul rctx (a, b)
    in
      #2 (PolyCtx.divRem fctx (prod, modulus))
    end

  fun padKPolyToVec (k : Nf.t, p : Nf.elt PolyCtx.poly, m : int) : Nf.elt vector =
    let
      val d = Vector.length p
      val z = Nf.zero k
    in
      Vector.tabulate (m, fn i => if i < d then Vector.sub (p, i) else z)
    end

  fun mulMatrixKPoly (k : Nf.t, p : Nf.elt PolyCtx.poly, modulus : Nf.elt PolyCtx.poly)
        : Nf.elt vector vector =
    let
      val fctx = Nf.fieldCtx k
      val rctx = #ring fctx
      val m = PolyCtx.degree modulus
      val yPoly = Vector.fromList [Nf.zero k, Nf.one k]
      val pRed = #2 (PolyCtx.divRem fctx (p, modulus))
      fun buildCols (j : int, cur : Nf.elt PolyCtx.poly, acc : Nf.elt vector list)
            : Nf.elt vector list =
        if j >= m then List.rev acc
        else
          let
            val col = padKPolyToVec (k, cur, m)
            val next =
              if j + 1 >= m then Vector.fromList []
              else #2 (PolyCtx.divRem fctx (PolyCtx.mul rctx (cur, yPoly), modulus))
          in
            buildCols (j + 1, next, col :: acc)
          end
      val cols = Vector.fromList (buildCols (0, pRed, []))
    in
      Vector.tabulate (m, fn i =>
        Vector.tabulate (m, fn j => Vector.sub (Vector.sub (cols, j), i)))
    end

  fun reduceEltModIdeal (k : Nf.t, a : Nf.elt, mIdl : Ideal.t) : Nf.elt * Nf.elt =
    (* Returns (q, r) with a = q + r, q in mIdl, r reduced modulo mIdl *)
    if isZeroElt a then (Nf.zero k, Nf.zero k)
    else if isZeroIdl mIdl then (Nf.zero k, a)
    else
      let
        val (hM, den) = Ideal.toMatrix mIdl
        val aScaled = if den = oneI then a else Nf.eltMul (k, a, fromIntElt (k, den))
        val rScaled = Nf.eltReduce (k, aScaled, hM)
        val rMod = if den = oneI then rScaled else Nf.eltDiv (k, rScaled, fromIntElt (k, den))
        val q = Nf.eltSub (k, a, rMod)
      in
        (q, rMod)
      end

  fun clearRatPolyDenom (p : RatPoly.t) : IntPoly.t * IntInf.int =
    RatPoly.clearDenom p

  fun embedRatPoly (kAbs : Nf.t, p : RatPoly.t, img : Nf.elt) : Nf.elt =
    let
      val d = RatPoly.degree p
      fun horner (i : int, acc : Nf.elt) : Nf.elt =
        if i < 0 then acc
        else
          let
            val ci = fromRationalElt (kAbs, RatPoly.coeff (p, i))
          in
            horner (i - 1, Nf.eltAdd (kAbs, Nf.eltMul (kAbs, acc, img), ci))
          end
    in
      if d < 0 then Nf.zero kAbs else horner (d, Nf.zero kAbs)
    end

  fun embedKToL (kBase : Nf.t, kAbs : Nf.t, thetaElt : Nf.elt, x : Nf.elt) : Nf.elt =
    embedRatPoly (kAbs, Nf.basisToAlg (kBase, x), thetaElt)

  fun invUnimodular (u : IntMat.t) : IntMat.t =
    let
      val n = IntMat.rows u
    in
      if n = 0 then IntMat.zero (0, 0)
      else
        case RatMat.invOpt (RatMat.fromIntMat u) of
          NONE => MathError.raiseError (MathError.Singular, "Rnf.invUnimodular",
                    "matrix is not invertible")
        | SOME invR =>
            let
              val (numM, den) = RatMat.clearDenom invR
            in
              if den = oneI then numM
              else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (numM, i, j), den))
            end
    end

  fun solveIntSystem (aMat : IntMat.t, bVec : IntInf.int vector) : IntInf.int vector option =
    let
      val r = IntMat.rows aMat
      val c = IntMat.cols aMat
    in
      if Vector.length bVec <> r then NONE
      else if r = 0 then SOME (Vector.tabulate (c, fn _ => zeroI))
      else if c = 0 then
        if Vector.all (fn x => x = zeroI) bVec then SOME (Vector.fromList []) else NONE
      else
        let
          val aug = IntMat.tabulate (r, c + 1, fn (i, j) =>
            if j < c then IntMat.sub (aMat, i, j)
            else IntInf.~ (Vector.sub (bVec, i)))
          val ker = IntMat.rightKerInt aug
          val kc = IntMat.cols ker
        in
          if kc = 0 then NONE
          else
            let
              val lastRow = Vector.tabulate (kc, fn j => IntMat.sub (ker, c, j))
              val rowMat = IntMat.fromRows (Vector.fromList [lastRow])
              val {h, u} = IntMat.colHnfWithTransform rowMat
            in
              if IntMat.cols h = 0 then NONE
              else
                let
                  val g = IntMat.sub (h, 0, IntMat.cols h - 1)
                in
                  if g <> oneI andalso g <> IntInf.~ oneI then NONE
                  else
                    let
                      val colIdx = IntMat.cols h - 1
                      val sign = if g = oneI then oneI else IntInf.~ oneI
                      val solFull = IntMat.mul (ker, u)
                    in
                      SOME (Vector.tabulate (c, fn i =>
                        IntInf.* (sign, IntMat.sub (solFull, i, colIdx))))
                    end
                end
            end
        end
    end

  (* ---- Dedekind Pseudo-Matrix HNF, HNF-mod, DetInt, SNF ---- *)

  fun nfHnf (k : Nf.t, pm : pseudo_mat) : pseudo_mat =
    let
      val (r, m) = validatePseudoMat ("Rnf.nfHnf", k, pm)
      val mat = #mat pm
      val ideals = #ideals pm
      fun isColNonZero (j : int) : bool =
        not (isZeroIdl (Vector.sub (ideals, j))) andalso
        let
          fun chk i =
            if i >= r then false
            else if not (isZeroElt (Vector.sub (Vector.sub (mat, i), j))) then true
            else chk (i + 1)
        in
          chk 0
        end
      val activeColsList =
        let
          fun collect (j, acc) =
            if j >= m then List.rev acc
            else if isColNonZero j then collect (j + 1, j :: acc)
            else collect (j + 1, acc)
        in
          collect (0, [])
        end
      val mAct = List.length activeColsList
    in
      if r = 0 orelse mAct = 0 then
        {mat = Vector.tabulate (r, fn _ => Vector.fromList []), ideals = Vector.fromList []}
      else
        let
          val activeVec = Vector.fromList activeColsList
          val colVecs = Array.tabulate (mAct, fn j =>
            let val src = Vector.sub (activeVec, j) in
              Array.tabulate (r, fn i => Vector.sub (Vector.sub (mat, i), src))
            end)
          val colIdls = Array.tabulate (mAct, fn j =>
            Vector.sub (ideals, Vector.sub (activeVec, j)))
          fun swapCols (j1 : int, j2 : int) : unit =
            if j1 = j2 then ()
            else
              let
                val v1 = Array.sub (colVecs, j1)
                val v2 = Array.sub (colVecs, j2)
                val id1 = Array.sub (colIdls, j1)
                val id2 = Array.sub (colIdls, j2)
              in
                Array.update (colVecs, j1, v2);
                Array.update (colVecs, j2, v1);
                Array.update (colIdls, j1, id2);
                Array.update (colIdls, j2, id1)
              end
          fun scaleCol (j : int, invS : Nf.elt, sIdl : Ideal.t) : unit =
            let
              val v = Array.sub (colVecs, j)
              fun upd i =
                if i >= r then ()
                else (Array.update (v, i, Nf.eltMul (k, Array.sub (v, i), invS)); upd (i + 1))
            in
              upd 0;
              Array.update (colIdls, j, Ideal.mul (k, Array.sub (colIdls, j), sIdl))
            end
          fun combinePivot (pivCol : int, otherCol : int, rowIdx : int) : unit =
            let
              val v1 = Array.sub (colVecs, pivCol)
              val v2 = Array.sub (colVecs, otherCol)
              val a2 = Array.sub (v2, rowIdx)
            in
              if isZeroElt a2 then ()
              else
                let
                  val () =
                    if a2 = Nf.one k then ()
                    else scaleCol (otherCol, Nf.eltDiv (k, Nf.one k, a2), Ideal.hnf (k, [a2]))
                  val id1 = Array.sub (colIdls, pivCol)
                  val id2 = Array.sub (colIdls, otherCol)
                  val idSum = Ideal.add (k, id1, id2)
                in
                  if idSum = id1 then
                    let
                      fun upd i =
                        if i >= r then ()
                        else (Array.update (v2, i, Nf.eltSub (k, Array.sub (v2, i), Array.sub (v1, i)));
                              upd (i + 1))
                    in
                      upd 0;
                      Array.update (v2, rowIdx, Nf.zero k)
                    end
                  else if idSum = id2 then
                    let
                      fun upd i =
                        if i >= r then ()
                        else
                          let
                            val x1 = Array.sub (v1, i)
                            val x2 = Array.sub (v2, i)
                          in
                            Array.update (v1, i, x2);
                            Array.update (v2, i, Nf.eltSub (k, x1, x2));
                            upd (i + 1)
                          end
                    in
                      upd 0;
                      Array.update (v2, rowIdx, Nf.zero k);
                      Array.update (colIdls, pivCol, id2);
                      Array.update (colIdls, otherCol, id1)
                    end
                  else
                    let
                      val aId1 = Ideal.divI (k, id1, idSum)
                      val aId2 = Ideal.divI (k, id2, idSum)
                      val (u, v) =
                        case Ideal.addToOne (k, [aId1, aId2]) of
                          [u0, v0] => (u0, v0)
                        | _ => MathError.raiseError (MathError.Singular, "Rnf.nfHnf",
                                 "addToOne returned unexpected list length")
                      val newId2 = Ideal.divI (k, Ideal.mul (k, id1, id2), idSum)
                      fun upd i =
                        if i >= r then ()
                        else
                          let
                            val x1 = Array.sub (v1, i)
                            val x2 = Array.sub (v2, i)
                            val nx1 = Nf.eltAdd (k, Nf.eltMul (k, u, x1), Nf.eltMul (k, v, x2))
                            val nx2 = Nf.eltSub (k, x2, x1)
                          in
                            Array.update (v1, i, nx1);
                            Array.update (v2, i, nx2);
                            upd (i + 1)
                          end
                    in
                      upd 0;
                      Array.update (v1, rowIdx, Nf.one k);
                      Array.update (v2, rowIdx, Nf.zero k);
                      Array.update (colIdls, pivCol, idSum);
                      Array.update (colIdls, otherCol, newId2)
                    end
                end
            end
          fun reduceRightCol (pivCol : int, rightCol : int, rowIdx : int) : unit =
            let
              val vPiv = Array.sub (colVecs, pivCol)
              val vRight = Array.sub (colVecs, rightCol)
              val b = Array.sub (vRight, rowIdx)
            in
              if isZeroElt b then ()
              else
                let
                  val mIdl = Ideal.divI (k, Array.sub (colIdls, pivCol), Array.sub (colIdls, rightCol))
                  val (q, rMod) = reduceEltModIdeal (k, b, mIdl)
                in
                  if isZeroElt q then ()
                  else
                    let
                      fun upd i =
                        if i >= r then ()
                        else
                          (Array.update (vRight, i,
                             Nf.eltSub (k, Array.sub (vRight, i),
                               Nf.eltMul (k, q, Array.sub (vPiv, i))));
                           upd (i + 1))
                    in
                      upd 0;
                      Array.update (vRight, rowIdx, rMod)
                    end
                end
            end
          fun findPivot (i : int, maxCol : int) : int option =
            let
              fun scan (j : int, bestOpt : (int * Rational.t) option) =
                if j > maxCol then Option.map #1 bestOpt
                else
                  let val a = Array.sub (Array.sub (colVecs, j), i) in
                    if isZeroElt a then scan (j + 1, bestOpt)
                    else if isZeroIdl (Array.sub (colIdls, j)) then scan (j + 1, bestOpt)
                    else
                      let
                        val nm = Ideal.norm (k, Ideal.mul (k, Array.sub (colIdls, j), Ideal.hnf (k, [a])))
                      in
                        case bestOpt of
                          NONE => scan (j + 1, SOME (j, nm))
                        | SOME (_, bestNm) =>
                            if Rational.< (nm, bestNm) then scan (j + 1, SOME (j, nm))
                            else scan (j + 1, bestOpt)
                      end
                  end
            in
              scan (0, NONE)
            end
          fun stepRow (i : int, curCol : int) : int =
            if i < 0 orelse curCol < 0 then curCol
            else
              case findPivot (i, curCol) of
                NONE => stepRow (i - 1, curCol)
              | SOME p0 =>
                  let
                    val () = swapCols (p0, curCol)
                    val piv = Array.sub (Array.sub (colVecs, curCol), i)
                    val () =
                      if piv = Nf.one k then ()
                      else
                        (scaleCol (curCol, Nf.eltDiv (k, Nf.one k, piv), Ideal.hnf (k, [piv]));
                         Array.update (Array.sub (colVecs, curCol), i, Nf.one k))
                    fun elimLeft j =
                      if j >= curCol then ()
                      else (combinePivot (curCol, j, i); elimLeft (j + 1))
                    val () = elimLeft 0
                    fun redRight c =
                      if c >= mAct then ()
                      else (reduceRightCol (curCol, c, i); redRight (c + 1))
                    val () = redRight (curCol + 1)
                  in
                    stepRow (i - 1, curCol - 1)
                  end
          val finalLeft = stepRow (r - 1, mAct - 1)
          val startCol = finalLeft + 1
          val outCols = mAct - startCol
        in
          {
            mat = Vector.tabulate (r, fn i =>
              Vector.tabulate (outCols, fn j =>
                Array.sub (Array.sub (colVecs, startCol + j), i))),
            ideals = Vector.tabulate (outCols, fn j =>
              Array.sub (colIdls, startCol + j))
          }
        end
    end

  fun nfHnfMod (k : Nf.t, pm : pseudo_mat, detIdeal : Ideal.t) : pseudo_mat =
    let
      val (r, m) = validatePseudoMat ("Rnf.nfHnfMod", k, pm)
      val () = checkIdlField ("Rnf.nfHnfMod", k, detIdeal)
    in
      if isZeroIdl detIdeal then
        MathError.raiseError (MathError.Domain, "Rnf.nfHnfMod",
          "determinant ideal multiple cannot be zero")
      else if r = 0 orelse m <= r + 1 then
        nfHnf (k, pm)
      else
        let
          (* Incremental column batching using detIdeal bound on full-rank modules *)
          val fctx = Nf.fieldCtx k
          val mat = #mat pm
          val ideals = #ideals pm
          val rankM = MatCtx.rank fctx mat
        in
          if rankM < r then nfHnf (k, pm)
          else
            let
              (* Compute scaling factor c so c * mat and c * ideals are integral *)
              val denMat = Vector.foldl (fn (row, acc) =>
                Vector.foldl (fn (e, acc2) =>
                  Vector.foldl (fn (q, acc3) => lcmInf (acc3, Rational.den q)) acc2 (Nf.toCoords e))
                  acc row) oneI mat
              val denIdl = Vector.foldl (fn (idl, acc) =>
                lcmInf (acc, #2 (Ideal.toMatrix idl))) oneI ideals
              val scaleC = lcmInf (denMat, denIdl)
              val cElt = fromIntElt (k, scaleC)
              val cIdl = Ideal.fromInt (k, scaleC)
              val c2Idl = Ideal.mul (k, cIdl, cIdl)
              val detScaled = Ideal.mul (k, Ideal.pow (k, c2Idl, IntInf.fromInt r), detIdeal)
              val (_, detScaledDen) = Ideal.toMatrix detScaled
            in
              if detScaledDen <> oneI then nfHnf (k, pm)
              else
                let
                  val scaledMat = Vector.map (Vector.map (fn e => Nf.eltMul (k, e, cElt))) mat
                  val scaledIdls = Vector.map (fn id => Ideal.mul (k, id, cIdl)) ideals
                  (* Seed with detScaled * I_r so reducing incoming columns mod detScaled is exact *)
                  val seedPm : pseudo_mat = {
                    mat = Vector.tabulate (r, fn i =>
                      Vector.tabulate (r, fn j => if i = j then Nf.one k else Nf.zero k)),
                    ideals = Vector.tabulate (r, fn _ => detScaled)
                  }
                  fun batchCols (curPm : pseudo_mat, startIdx : int) : pseudo_mat =
                    if startIdx >= m then curPm
                    else
                      let
                        val takeEnd = Int.min (m, startIdx + Int.max (r, 4))
                        val curM = Vector.length (#ideals curPm)
                        val addCnt = takeEnd - startIdx
                        val combMat = Vector.tabulate (r, fn i =>
                          let
                            val curRow = Vector.sub (#mat curPm, i)
                            val srcRow = Vector.sub (scaledMat, i)
                          in
                            Vector.tabulate (curM + addCnt, fn j =>
                              if j < curM then Vector.sub (curRow, j)
                              else #2 (reduceEltModIdeal (k, Vector.sub (srcRow, startIdx + (j - curM)), detScaled)))
                          end)
                        val combIdls = Vector.tabulate (curM + addCnt, fn j =>
                          if j < curM then Vector.sub (#ideals curPm, j)
                          else Vector.sub (scaledIdls, startIdx + (j - curM)))
                        val hStep = nfHnf (k, {mat = combMat, ideals = combIdls})
                      in
                        batchCols (hStep, takeEnd)
                      end
                  val resScaled = batchCols (seedPm, 0)
                  val invC2 = Ideal.inv (k, c2Idl)
                in
                  {
                    mat = #mat resScaled,
                    ideals = Vector.map (fn id => Ideal.mul (k, id, invC2)) (#ideals resScaled)
                  }
                end
            end
        end
    end

  fun nfDetInt (k : Nf.t, pm : pseudo_mat) : Ideal.t =
    let
      val (r, m) = validatePseudoMat ("Rnf.nfDetInt", k, pm)
      val zeroIdl = Ideal.hnf (k, [])
    in
      if r = 0 then Ideal.fromInt (k, oneI)
      else if m < r then zeroIdl
      else
        let
          val fctx = Nf.fieldCtx k
          val mat = #mat pm
          val ideals = #ideals pm
          (* Pick r linearly independent nonzero columns *)
          val activeIndices =
            let
              fun collect (j, acc) =
                if j >= m then List.rev acc
                else if isZeroIdl (Vector.sub (ideals, j)) then collect (j + 1, acc)
                else collect (j + 1, j :: acc)
            in
              collect (0, [])
            end
          val aVec = Vector.fromList activeIndices
          val na = Vector.length aVec
        in
          if na < r then zeroIdl
          else
            let
              (* Gaussian elimination on transpose to find r independent columns *)
              val permCols = Array.tabulate (na, fn j => Vector.sub (aVec, j))
              val work2 = Array.tabulate (na, fn j =>
                let val srcJ = Vector.sub (aVec, j) in
                  Array.tabulate (r, fn i => Vector.sub (Vector.sub (mat, i), srcJ))
                end)
              fun findBasis2 (row : int) : bool =
                if row >= r then true
                else
                  let
                    fun findPiv j =
                      if j >= na then ~1
                      else if not (isZeroElt (Array.sub (Array.sub (work2, j), row))) then j
                      else findPiv (j + 1)
                    val p = findPiv row
                  in
                    if p < 0 then false
                    else
                      let
                        val tmpW = Array.sub (work2, row)
                        val () = Array.update (work2, row, Array.sub (work2, p))
                        val () = Array.update (work2, p, tmpW)
                        val tmpIdx = Array.sub (permCols, row)
                        val () = Array.update (permCols, row, Array.sub (permCols, p))
                        val () = Array.update (permCols, p, tmpIdx)
                        val pivVal = Array.sub (Array.sub (work2, row), row)
                        fun elim j =
                          if j >= na then ()
                          else
                            let val v = Array.sub (Array.sub (work2, j), row) in
                              if not (isZeroElt v) then
                                let
                                  val fac = Nf.eltDiv (k, v, pivVal)
                                  fun subR i =
                                    if i >= r then ()
                                    else
                                      (Array.update (Array.sub (work2, j), i,
                                         Nf.eltSub (k, Array.sub (Array.sub (work2, j), i),
                                           Nf.eltMul (k, fac, Array.sub (Array.sub (work2, row), i))));
                                       subR (i + 1))
                                in
                                  subR row
                                end
                              else ();
                              elim (j + 1)
                            end
                      in
                        elim (row + 1);
                        findBasis2 (row + 1)
                      end
                  end
            in
              if not (findBasis2 0) then zeroIdl
              else
                let
                  val pivCols = Vector.tabulate (r, fn i => Array.sub (permCols, i))
                  val pivMat = Vector.tabulate (r, fn i =>
                    Vector.tabulate (r, fn j =>
                      Vector.sub (Vector.sub (mat, i), Vector.sub (pivCols, j))))
                  val detPiv = MatCtx.det fctx pivMat
                  val initD = List.foldl (fn (j, acc) =>
                    Ideal.mul (k, acc, Vector.sub (ideals, j)))
                    (Ideal.hnf (k, [detPiv]))
                    (List.tabulate (r, fn i => Vector.sub (pivCols, i)))
                in
                  if na = r then initD
                  else
                    let
                      val remCols = Vector.tabulate (r, fn i =>
                        Vector.tabulate (na - r, fn kIdx =>
                          Vector.sub (Vector.sub (mat, i), Array.sub (permCols, r + kIdx))))
                      val coordsOpt = MatCtx.solveRightOpt fctx (pivMat, remCols)
                    in
                      case coordsOpt of
                        NONE => initD
                      | SOME coordsMat =>
                          let
                            fun foldCol (kIdx : int, accD : Ideal.t) : Ideal.t =
                              if kIdx >= na - r then accD
                              else
                                let
                                  val cOrig = Array.sub (permCols, r + kIdx)
                                  val ic = Vector.sub (ideals, cOrig)
                                  fun foldRow (i : int, dCur : Ideal.t) : Ideal.t =
                                    if i >= r then dCur
                                    else
                                      let val xij = Vector.sub (Vector.sub (coordsMat, i), kIdx) in
                                        if isZeroElt xij then foldRow (i + 1, dCur)
                                        else
                                          let
                                            val ip = Vector.sub (ideals, Vector.sub (pivCols, i))
                                            val ratio = Ideal.divI (k, Ideal.mul (k, Ideal.hnf (k, [xij]), ic), ip)
                                            val minorIdl = Ideal.mul (k, initD, ratio)
                                          in
                                            foldRow (i + 1, Ideal.add (k, dCur, minorIdl))
                                          end
                                      end
                                in
                                  foldCol (kIdx + 1, foldRow (0, accD))
                                end
                          in
                            foldCol (0, initD)
                          end
                    end
                end
            end
        end
    end

  fun nfSnf (k : Nf.t, pm : pseudo_mat) : Ideal.t list =
    let
      val (r, _) = validatePseudoMat ("Rnf.nfSnf", k, pm)
      val h = nfHnf (k, pm)
      val rk = Vector.length (#ideals h)
    in
      if r = 0 then []
      else if rk = 0 then
        let val z = Ideal.hnf (k, []) in List.tabulate (r, fn _ => z) end
      else
        let
          val oneIdl = Ideal.fromInt (k, oneI)
          val iInit = Vector.tabulate (r, fn _ => oneIdl)
          val jInit = #ideals h
          (* First reduce the full r x rk pseudo-matrix via row pseudo-HNF to square rk x rk *)
          val (bSquareInit, iSquareInit) =
            let
              val iInv0 = Vector.map (fn id => Ideal.inv (k, id)) iInit
              val {mat = btH0, ideals = iInvH0} =
                nfHnf (k, {mat = transposeEltMat (#mat h), ideals = iInv0})
            in
              (transposeEltMat btH0, Vector.map (fn id => Ideal.inv (k, id)) iInvH0)
            end
          val dim = Vector.length iSquareInit
          fun isDiag (b : Nf.elt vector vector) : bool =
            let
              fun chk (i, j) =
                if i >= dim then true
                else if j >= dim then chk (i + 1, 0)
                else if i = j then chk (i, j + 1)
                else isZeroElt (Vector.sub (Vector.sub (b, i), j)) andalso chk (i, j + 1)
            in
              chk (0, 0)
            end
          fun altLoop (iter : int, b : Nf.elt vector vector,
                       iVec : Ideal.t vector, jVec : Ideal.t vector)
                : Ideal.t vector * Ideal.t vector =
            if isDiag b then (iVec, jVec)
            else if iter >= 256 then
              MathError.raiseError (MathError.Budget, "Rnf.nfSnf",
                "pseudo-matrix Smith normal form did not converge to diagonal")
            else
              let
                val {mat = bAfterCol, ideals = jAfterCol} =
                  nfHnf (k, {mat = b, ideals = jVec})
              in
                if isDiag bAfterCol then (iVec, jAfterCol)
                else
                  let
                    val iInv = Vector.map (fn id => Ideal.inv (k, id)) iVec
                    val {mat = btH, ideals = iInvH} =
                      nfHnf (k, {mat = transposeEltMat bAfterCol, ideals = iInv})
                    val bAfterRow = transposeEltMat btH
                    val iAfterRow = Vector.map (fn id => Ideal.inv (k, id)) iInvH
                  in
                    altLoop (iter + 1, bAfterRow, iAfterRow, jAfterCol)
                  end
              end
          val (iFinal, jFinal) = altLoop (0, bSquareInit, iSquareInit, jInit)
          val rawDs = Array.tabulate (dim, fn idx =>
            Ideal.divI (k, Vector.sub (jFinal, idx), Vector.sub (iFinal, idx)))
          (* Normalize invariant factor divisibility: d_{idx+1} | d_{idx}, i.e. d_{idx} subset d_{idx+1} *)
          fun normalizePairs () : unit =
            let
              fun loopI (i : int, ch : bool) : bool =
                if i >= dim - 1 then ch
                else
                  let
                    fun loopJ (j : int, ch2 : bool) : bool =
                      if j >= dim then ch2
                      else
                        let
                          val di = Array.sub (rawDs, i)
                          val dj = Array.sub (rawDs, j)
                          val g = Ideal.add (k, di, dj)
                        in
                          if g = dj then loopJ (j + 1, ch2)
                          else
                            let
                              val l = Ideal.intersect (k, di, dj)
                            in
                              Array.update (rawDs, i, l);
                              Array.update (rawDs, j, g);
                              loopJ (j + 1, true)
                            end
                        end
                  in
                    loopI (i + 1, loopJ (i + 1, ch))
                  end
            in
              if loopI (0, false) then normalizePairs () else ()
            end
          val () = normalizePairs ()
          val res = List.tabulate (dim, fn i => Array.sub (rawDs, i))
          val zeroIdl = Ideal.hnf (k, [])
        in
          if dim = r then res
          else List.tabulate (r - dim, fn _ => zeroIdl) @ res
        end
    end

  (* ---- Relative Equation & Extension Initialization ---- *)

  fun polyQuotFieldCtx (p : RatPoly.t) : RatPoly.t RingCtx.field_ctx =
    (* Exact field context for Q[x]/(p(x)) where p is irreducible over Q *)
    let
      val pMon = RatPoly.makeMonic p
      fun red x = #2 (RatPoly.divRem (x, pMon))
      val ring : RatPoly.t RingCtx.ring_ctx = {
        name = "Q[x]/(" ^ RatPoly.toString ("x", pMon) ^ ")",
        isCommutative = true,
        characteristic = zeroI,
        zero = RatPoly.zero,
        one = RatPoly.one,
        isZero = RatPoly.isZero,
        equal = fn (a, b) => red a = red b,
        compare = fn (a, b) =>
          let
            val da = RatPoly.degree a
            val db = RatPoly.degree b
          in
            case Int.compare (da, db) of
              EQUAL =>
                let
                  fun go i =
                    if i < 0 then EQUAL
                    else
                      case Rational.compare (RatPoly.coeff (a, i), RatPoly.coeff (b, i)) of
                        EQUAL => go (i - 1)
                      | ord => ord
                in
                  go da
                end
            | ord => ord
          end,
        toString = fn a => RatPoly.toString ("x", a),
        add = fn (a, b) => red (RatPoly.add (a, b)),
        sub = fn (a, b) => red (RatPoly.sub (a, b)),
        neg = fn a => RatPoly.neg a,
        mul = fn (a, b) => red (RatPoly.mul (a, b)),
        fromInt = fn n => RatPoly.const (Rational.fromIntInf n),
        invOpt = fn a =>
          let val aRed = red a in
            if RatPoly.isZero aRed then NONE
            else
              let val {g, u, ...} = RatPoly.gcdExt (aRed, pMon) in
                SOME (red (RatPoly.scale (Rational.inv (RatPoly.lead g), u)))
              end
          end
      }
      fun invFn a =
        case #invOpt ring a of
          SOME r => r
        | NONE => MathError.raiseError (MathError.DivByZero, "Rnf.polyQuotFieldCtx", "division by zero")
    in
      {
        ring = ring,
        inv = invFn,
        divF = fn (a, b) => red (RatPoly.mul (a, invFn b)),
        fromRational = fn q => RatPoly.const q
      }
    end

  fun equationInternal (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly)
        : {absPoly : IntPoly.t, baseRoot : RatPoly.t, shift : int, lc : IntInf.int} =
    let
      val (_, monicRel) = makeMonicKPoly (baseNf, relPoly)
      val m = PolyCtx.degree monicRel
      val n = Nf.degree baseNf
      val nm = n * m
      val () =
        if m < 1 then
          MathError.raiseError (MathError.Domain, "Rnf.equation",
            "relative polynomial must have degree >= 1")
        else ()
    in
      if n = 1 then
        let
          val ratP = RatPoly.fromCoeffs (Vector.map (fn c => Vector.sub (Nf.toCoords c, 0)) monicRel)
          val (primP, _) = clearRatPolyDenom ratP
          val lc = IntPoly.lead primP
          val absP = if lc = oneI then primP else IntPoly.toMonic primP
          val () =
            if not (PolyFactor.isIrreducibleInt absP) then
              MathError.raiseError (MathError.NotIrreducible, "Rnf.equation",
                "relative polynomial is reducible over Q")
            else ()
          val basePol = Nf.pol baseNf
          val baseRoot =
            RatPoly.const (Rational.make (IntInf.~ (IntPoly.coeff (basePol, 0)), IntPoly.coeff (basePol, 1)))
        in
          {absPoly = absP, baseRoot = baseRoot, shift = 0, lc = lc}
        end
      else
        let
          val kFctx = Nf.fieldCtx baseNf
          val gRel = PolyCtx.gcd kFctx (monicRel, PolyCtx.deriv (#ring kFctx) monicRel)
          val () =
            if PolyCtx.degree gRel > 0 then
              MathError.raiseError (MathError.NotIrreducible, "Rnf.equation",
                "relative polynomial is not squarefree over base field")
            else ()
          val pts = Vector.tabulate (nm + 1, fn i => Rational.fromInt i)
          fun normPolyForShift (s : int) : RatPoly.t =
            let
              val shiftElt =
                if s = 0 then Nf.zero baseNf
                else Nf.eltMul (baseNf, fromIntElt (baseNf, IntInf.fromInt s),
                       Nf.algToBasis (baseNf, RatPoly.x))
              val shifted =
                if s = 0 then monicRel
                else substShiftKPoly (baseNf, monicRel, negElt (baseNf, shiftElt))
              val vals = Vector.map (fn x0 =>
                Nf.eltNorm (baseNf, evalKPolyAtRat (baseNf, shifted, x0))) pts
            in
              RatPoly.interpolate (pts, vals)
            end
          fun nextShift (s : int) : int =
            if s = 0 then ~1
            else if s < 0 then ~s
            else (~s) - 1
          fun searchShift (s : int) : int * RatPoly.t =
            if Int.abs s > 200 then
              MathError.raiseError (MathError.Budget, "Rnf.equation",
                "failed to find squarefree shift for relative norm polynomial")
            else
              let
                val nmP = normPolyForShift s
                val g = RatPoly.gcd (nmP, RatPoly.deriv nmP)
              in
                if RatPoly.degree g = 0 then (s, nmP)
                else searchShift (nextShift s)
              end
          val (shiftUsed, nmPoly) = searchShift 0
          val (primP, _) = clearRatPolyDenom nmPoly
          val lc = IntPoly.lead primP
          val absPoly = if lc = oneI then primP else IntPoly.toMonic primP
          val () =
            if not (PolyFactor.isIrreducibleInt absPoly) then
              MathError.raiseError (MathError.NotIrreducible, "Rnf.equation",
                "relative polynomial is reducible over base field")
            else ()
          (* Solve for theta_K in L = Q[x]/(absPoly(x)):
             alpha_abs = lc * (y + shiftUsed * theta_K), so y = x/lc - shiftUsed * t
             is a root of T_rel(x/lc - shiftUsed * t) = 0 and T_K(t) = 0 in L[t]. *)
          val lFctx = polyQuotFieldCtx (RatPoly.fromIntPoly absPoly)
          val lRing = #ring lFctx
          val lPolyRing = PolyCtx.polyRingCtx lRing
          val tBasePoly = Vector.map (fn c => RatPoly.const (Rational.fromIntInf c))
                            (IntPoly.toCoeffs (Nf.pol baseNf))
          val xDivLc = RatPoly.scale (Rational.make (oneI, lc), RatPoly.x)
          val yArg = Vector.fromList [xDivLc, RatPoly.const (Rational.fromInt (~shiftUsed))]
          fun polyInT (c : Nf.elt) : RatPoly.t PolyCtx.poly =
            let
              val cAlg = Nf.basisToAlg (baseNf, c)
            in
              Vector.map (fn q => RatPoly.const q) (RatPoly.toCoeffs cAlg)
            end
          fun evalRelInT (i : int, acc : RatPoly.t PolyCtx.poly) : RatPoly.t PolyCtx.poly =
            if i < 0 then acc
            else
              let
                val ci = polyInT (Vector.sub (monicRel, i))
              in
                evalRelInT (i - 1, #add lPolyRing (#mul lPolyRing (acc, yArg), ci))
              end
          val relInT = evalRelInT (m, Vector.fromList [])
          val gCommon = PolyCtx.gcd lFctx (tBasePoly, relInT)
          val baseRoot =
            if PolyCtx.degree gCommon <> 1 then
              MathError.raiseError (MathError.Singular, "Rnf.equation",
                "failed to isolate base field generator in absolute field")
            else
              let
                val c0 = Vector.sub (gCommon, 0)
                val c1 = Vector.sub (gCommon, 1)
              in
                #neg lRing (#divF lFctx (c0, c1))
              end
        in
          {absPoly = absPoly, baseRoot = baseRoot, shift = shiftUsed, lc = lc}
        end
    end

  fun equation (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly)
        : {absPoly : IntPoly.t, baseRoot : RatPoly.t, shift : int} =
    let
      val {absPoly, baseRoot, shift, ...} = equationInternal (baseNf, relPoly)
    in
      {absPoly = absPoly, baseRoot = baseRoot, shift = shift}
    end

  fun solveUpperTriangularK (k : Nf.t, h : Nf.elt vector vector, b : Nf.elt vector)
        : Nf.elt vector =
    (* Solve upper-triangular h * x = b over K (with diagonal entries nonzero) *)
    let
      val m = Vector.length b
      val arr = Array.tabulate (m, fn i => Vector.sub (b, i))
      fun back i =
        if i < 0 then ()
        else
          let
            fun sumRight (j, acc) =
              if j >= m then acc
              else sumRight (j + 1, Nf.eltAdd (k, acc,
                     Nf.eltMul (k, Vector.sub (Vector.sub (h, i), j), Array.sub (arr, j))))
            val rhs = Nf.eltSub (k, Array.sub (arr, i), sumRight (i + 1, Nf.zero k))
            val diag = Vector.sub (Vector.sub (h, i), i)
          in
            Array.update (arr, i, Nf.eltDiv (k, rhs, diag));
            back (i - 1)
          end
    in
      back (m - 1);
      Array.vector arr
    end

  fun invertUpperTriangularK (k : Nf.t, h : Nf.elt vector vector) : Nf.elt vector vector =
    let
      val m = Vector.length h
      val cols = Vector.tabulate (m, fn j =>
        let
          val ej = Vector.tabulate (m, fn i => if i = j then Nf.one k else Nf.zero k)
        in
          solveUpperTriangularK (k, h, ej)
        end)
    in
      Vector.tabulate (m, fn i =>
        Vector.tabulate (m, fn j => Vector.sub (Vector.sub (cols, j), i)))
    end

  fun init (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly) : t =
    let
      val (_, monicRel) = makeMonicKPoly (baseNf, relPoly)
      val m = PolyCtx.degree monicRel
      val n = Nf.degree baseNf
      val () =
        if m < 1 then
          MathError.raiseError (MathError.Domain, "Rnf.init",
            "relative polynomial must have degree >= 1")
        else ()
      val eqRes = equationInternal (baseNf, monicRel)
      val absPol = #absPoly eqRes
      val baseRoot = #baseRoot eqRes
      val shift = #shift eqRes
      val lcScale = #lc eqRes
      (* lc = ratio between x and y + shift * theta_K *)
      val yInAbs =
        let
          val xDivLc = RatPoly.scale (Rational.make (oneI, lcScale), RatPoly.x)
        in
          RatPoly.sub (xDivLc, RatPoly.scale (Rational.fromInt shift, baseRoot))
        end
      val absNfVal = Nf.init {poly = absPol, prec = 128, partialMaxOrder = false}
      val thetaElt = Nf.algToBasis (absNfVal, baseRoot)
      val yElt = Nf.algToBasis (absNfVal, yInAbs)
      val nm = n * m
      (* Build Q-basis {w_i * y^j} in absNf O_L-coordinates *)
      val wAbs = Vector.tabulate (n, fn i =>
        let
          val wi = Nf.fromCoords (Vector.tabulate (n, fn r =>
            if r = i then Rational.one else Rational.zero))
        in
          embedKToL (baseNf, absNfVal, thetaElt, wi)
        end)
      val yPowsAbs = Array.array (m, Nf.one absNfVal)
      val () =
        let
          fun loop j =
            if j >= m then ()
            else (Array.update (yPowsAbs, j, Nf.eltMul (absNfVal, Array.sub (yPowsAbs, j - 1), yElt));
                  loop (j + 1))
        in
          if m > 1 then loop 1 else ()
        end
      val kyCols = Vector.tabulate (nm, fn colIdx =>
        let
          val j = colIdx div n
          val i = colIdx mod n
          val prod = Nf.eltMul (absNfVal, Vector.sub (wAbs, i), Array.sub (yPowsAbs, j))
        in
          Nf.toCoords prod
        end)
      val matKyToAbs = RatMat.fromRows (Vector.tabulate (nm, fn rIdx =>
        Vector.tabulate (nm, fn cIdx => Vector.sub (Vector.sub (kyCols, cIdx), rIdx))))
      val matAbsToKy =
        case RatMat.invOpt matKyToAbs of
          SOME invM => invM
        | NONE => MathError.raiseError (MathError.Singular, "Rnf.init",
                    "relative power basis failed to span absolute field")
      (* Express O_L Z-basis (columns of I_{nm}) in K[y] coordinates *)
      val olColsInKy = Vector.tabulate (nm, fn colIdx =>
        Vector.tabulate (m, fn j =>
          Nf.fromCoords (Vector.tabulate (n, fn i =>
            RatMat.sub (matAbsToKy, j * n + i, colIdx)))))
      val olMatInKy = Vector.tabulate (m, fn j =>
        Vector.tabulate (nm, fn colIdx => Vector.sub (Vector.sub (olColsInKy, colIdx), j)))
      val oneIdl = Ideal.fromInt (baseNf, oneI)
      val pb = nfHnf (baseNf, {
        mat = olMatInKy,
        ideals = Vector.tabulate (nm, fn _ => oneIdl)
      })
      val hMat = #mat pb
      val hIdls = #ideals pb
      val hInv = invertUpperTriangularK (baseNf, hMat)
      (* Relative multiplication tables in pseudo-basis coordinates (w_0, ..., w_{m-1}) *)
      fun matVecK (mat : Nf.elt vector vector, vec : Nf.elt vector) : Nf.elt vector =
        Vector.tabulate (m, fn i =>
          let
            val row = Vector.sub (mat, i)
            fun sumK (j, acc) =
              if j >= m then acc
              else sumK (j + 1, Nf.eltAdd (baseNf, acc,
                     Nf.eltMul (baseNf, Vector.sub (row, j), Vector.sub (vec, j))))
          in
            sumK (0, Nf.zero baseNf)
          end)
      fun matMulK (a : Nf.elt vector vector, b : Nf.elt vector vector) : Nf.elt vector vector =
        Vector.tabulate (m, fn i =>
          Vector.tabulate (m, fn j =>
            let
              val row = Vector.sub (a, i)
              fun sumK (l, acc) =
                if l >= m then acc
                else sumK (l + 1, Nf.eltAdd (baseNf, acc,
                       Nf.eltMul (baseNf, Vector.sub (row, l), Vector.sub (Vector.sub (b, l), j))))
            in
              sumK (0, Nf.zero baseNf)
            end))
      val mulMatsW = Vector.tabulate (m, fn j =>
        let
          val wjInKy = Vector.tabulate (m, fn i => Vector.sub (Vector.sub (hMat, i), j))
          val mKy = mulMatrixKPoly (baseNf, PolyCtx.normalize (#ring (Nf.fieldCtx baseNf)) wjInKy, monicRel)
        in
          matMulK (hInv, matMulK (mKy, hMat))
        end)
      (* Compute relative determinant and relative discriminant *)
      val relDet = Vector.foldl (fn (idl, acc) => Ideal.mul (baseNf, acc, idl)) oneIdl hIdls
      val discRelPoly = PolyCtx.disc (Nf.fieldCtx baseNf) monicRel
      val relDiscIdeal = Ideal.mul (baseNf, Ideal.hnf (baseNf, [discRelPoly]),
                           Ideal.mul (baseNf, relDet, relDet))
      (* Reduce discRelPoly modulo rational integer squares for canonical relDiscElem *)
      val relDiscElem =
        let
          val cs = Nf.toCoords discRelPoly
          val denLcm = Vector.foldl (fn (q, acc) => lcmInf (acc, Rational.den q)) oneI cs
          val numVec = Vector.map (fn q =>
            IntInf.* (Rational.num q, IntInf.quot (denLcm, Rational.den q))) cs
          val gNum = Vector.foldl (fn (x, acc) => gcdInf (acc, x)) zeroI numVec
          val absG = if gNum = zeroI then oneI else gNum
          (* Extract square part from rational factor absG / denLcm *)
          val {factors = fNum, ...} = FactorInt.factorInt absG
          val {factors = fDen, ...} = FactorInt.factorInt denLcm
          val sqNum = List.foldl (fn ((p, e), acc) =>
            IntInf.* (acc, powInf (p, e div 2))) oneI fNum
          val sqDen = List.foldl (fn ((p, e), acc) =>
            IntInf.* (acc, powInf (p, (e + 1) div 2))) oneI fDen
          val sqScale = Rational.make (IntInf.* (sqDen, sqDen), IntInf.* (sqNum, sqNum))
          val cand = Nf.eltMul (baseNf, discRelPoly, fromRationalElt (baseNf, sqScale))
        in
          cand
        end
    in
      {
        baseNf = baseNf,
        absNf = absNfVal,
        relPoly = monicRel,
        degK = n,
        degRel = m,
        baseRoot = baseRoot,
        shift = shift,
        yInAbs = yInAbs,
        thetaElt = thetaElt,
        yElt = yElt,
        matKyToAbs = matKyToAbs,
        matAbsToKy = matAbsToKy,
        pseudoBasis = pb,
        hInv = hInv,
        mulMatsW = mulMatsW,
        relDisc = (relDiscIdeal, relDiscElem),
        relDet = relDet
      }
    end

  fun baseNf (r : t) : Nf.t = #baseNf r
  fun absNf (r : t) : Nf.t = #absNf r
  fun pseudoBasis (r : t) : pseudo_mat = #pseudoBasis r

  fun disc (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly) : Ideal.t * Nf.elt =
    #relDisc (init (baseNf, relPoly))

  fun det (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly) : Ideal.t =
    #relDet (init (baseNf, relPoly))

  (* ---- Steinitz, isFree, basis, hnfBasis ---- *)

  fun steinitzOfPseudo (k : Nf.t, pb : pseudo_mat) : pseudo_mat * Ideal.t =
    let
      val (m, nCols) = validatePseudoMat ("Rnf.steinitz", k, pb)
      val oneIdl = Ideal.fromInt (k, oneI)
    in
      if m = 0 orelse nCols = 0 then (pb, oneIdl)
      else if m = 1 then
        let
          val i0 = Vector.sub (#ideals pb, 0)
          val (iRed, fac) = Ideal.red (k, i0, NONE)
          val invFac = Nf.eltDiv (k, Nf.one k, fac)
          val mat' = Vector.map (Vector.map (fn e => Nf.eltMul (k, e, invFac))) (#mat pb)
        in
          ({mat = mat', ideals = Vector.fromList [iRed]}, iRed)
        end
      else
        let
          val colVecs = Array.tabulate (nCols, fn j =>
            Array.tabulate (m, fn i => Vector.sub (Vector.sub (#mat pb, i), j)))
          val colIdls = Array.tabulate (nCols, fn j => Vector.sub (#ideals pb, j))
          fun scaleCol (j : int, s : Nf.elt) : unit =
            let
              val v = Array.sub (colVecs, j)
              fun upd i =
                if i >= m then ()
                else (Array.update (v, i, Nf.eltMul (k, Array.sub (v, i), s)); upd (i + 1))
            in
              upd 0;
              Array.update (colIdls, j, Ideal.divI (k, Array.sub (colIdls, j), Ideal.hnf (k, [s])))
            end
          (* Combine columns 0..nCols-2 sequentially into col nCols-1 *)
          fun step (i : int) : unit =
            if i >= nCols - 1 then ()
            else
              let
                val idA = Array.sub (colIdls, i)
                val idB = Array.sub (colIdls, nCols - 1)
              in
                if idA = oneIdl then step (i + 1)
                else
                  let
                    (* Make idB integral first *)
                    val (_, denB) = Ideal.toMatrix idB
                    val () =
                      if denB = oneI then ()
                      else scaleCol (nCols - 1, Nf.eltDiv (k, Nf.one k, fromIntElt (k, denB)))
                    val idBInt = Array.sub (colIdls, nCols - 1)
                    (* Make idA integral and coprime to idBInt *)
                    val cop = Ideal.coprime (k, idA, idBInt)
                    val () = scaleCol (i, Nf.eltDiv (k, Nf.one k, cop))
                    val idACop = Array.sub (colIdls, i)
                    val (u, v) =
                      case Ideal.addToOne (k, [idACop, idBInt]) of
                        [u0, v0] => (u0, v0)
                      | _ => MathError.raiseError (MathError.Singular, "Rnf.steinitz",
                               "addToOne failed on coprime ideals")
                    val v1 = Array.sub (colVecs, i)
                    val v2 = Array.sub (colVecs, nCols - 1)
                    fun upd rIdx =
                      if rIdx >= m then ()
                      else
                        let
                          val x1 = Array.sub (v1, rIdx)
                          val x2 = Array.sub (v2, rIdx)
                        in
                          Array.update (v1, rIdx, Nf.eltAdd (k, Nf.eltMul (k, u, x1), Nf.eltMul (k, v, x2)));
                          Array.update (v2, rIdx, Nf.eltSub (k, x2, x1));
                          upd (rIdx + 1)
                        end
                    val () = upd 0
                  in
                    Array.update (colIdls, i, oneIdl);
                    Array.update (colIdls, nCols - 1, Ideal.mul (k, idACop, idBInt));
                    step (i + 1)
                  end
              end
          val () = step 0
          (* Reduce final ideal via Ideal.red *)
          val lastIdl = Array.sub (colIdls, nCols - 1)
          val (redIdl, fac) = Ideal.red (k, lastIdl, NONE)
          val invFac = Nf.eltDiv (k, Nf.one k, fac)
          val () =
            let
              val vLast = Array.sub (colVecs, nCols - 1)
              fun upd i =
                if i >= m then ()
                else (Array.update (vLast, i, Nf.eltMul (k, Array.sub (vLast, i), invFac)); upd (i + 1))
            in
              upd 0;
              Array.update (colIdls, nCols - 1, redIdl)
            end
          val outPm : pseudo_mat = {
            mat = Vector.tabulate (m, fn i =>
              Vector.tabulate (nCols, fn j => Array.sub (Array.sub (colVecs, j), i))),
            ideals = Array.vector colIdls
          }
        in
          (outPm, redIdl)
        end
    end

  fun steinitz (baseBnf : Bnf.t, relPoly : Nf.elt PolyCtx.poly) : pseudo_mat * Ideal.t =
    let
      val k = Bnf.nf baseBnf
      val r = init (k, relPoly)
    in
      steinitzOfPseudo (k, #pseudoBasis r)
    end

  fun isFree (baseBnf : Bnf.t, relPoly : Nf.elt PolyCtx.poly) : bool =
    let
      val (_, stIdl) = steinitz (baseBnf, relPoly)
    in
      Option.isSome (#generator (Bnf.isPrincipal (baseBnf, stIdl)))
    end

  fun hnfBasis (baseBnf : Bnf.t, relPoly : Nf.elt PolyCtx.poly) : Nf.elt vector vector option =
    let
      val k = Bnf.nf baseBnf
      val r = init (k, relPoly)
      val m = #degRel r
      val pb = #pseudoBasis r
      val (stPm, stIdl) = steinitzOfPseudo (k, pb)
    in
      case #generator (Bnf.isPrincipal (baseBnf, stIdl)) of
        NONE => NONE
      | SOME alpha =>
          let
            (* Try preserving upper-triangular HNF directly if all diagonal ideals in pb are principal *)
            val hMat = #mat pb
            val hIdls = #ideals pb
            val diagGensOpt =
              let
                fun collect (j, acc) =
                  if j >= m then SOME (Vector.fromList (List.rev acc))
                  else
                    case #generator (Bnf.isPrincipal (baseBnf, Vector.sub (hIdls, j))) of
                      NONE => NONE
                    | SOME aj => collect (j + 1, aj :: acc)
              in
                collect (0, [])
              end
          in
            case diagGensOpt of
              SOME diagGens =>
                let
                  val cols = Array.tabulate (m, fn j =>
                    let val aj = Vector.sub (diagGens, j) in
                      Array.tabulate (m, fn i => Nf.eltMul (k, Vector.sub (Vector.sub (hMat, i), j), aj))
                    end)
                  (* Reduce entries above diagonal modulo diagonal entry * O_K *)
                  fun redCol j =
                    if j >= m then ()
                    else
                      let
                        fun redRow i =
                          if i < 0 then ()
                          else
                            let
                              val diagIdl = Ideal.hnf (k, [Array.sub (Array.sub (cols, i), i)])
                              val cur = Array.sub (Array.sub (cols, j), i)
                              val (q, _) = reduceEltModIdeal (k, cur, diagIdl)
                              val qDiv = Nf.eltDiv (k, q, Array.sub (Array.sub (cols, i), i))
                              fun subRows rIdx =
                                if rIdx > i then ()
                                else
                                  (Array.update (Array.sub (cols, j), rIdx,
                                     Nf.eltSub (k, Array.sub (Array.sub (cols, j), rIdx),
                                       Nf.eltMul (k, qDiv, Array.sub (Array.sub (cols, i), rIdx))));
                                   subRows (rIdx + 1))
                            in
                              if not (isZeroElt q) then subRows 0 else ();
                              redRow (i - 1)
                            end
                      in
                        redRow (j - 1);
                        redCol (j + 1)
                      end
                in
                  redCol 1;
                  SOME (Vector.tabulate (m, fn i =>
                    Vector.tabulate (m, fn j => Array.sub (Array.sub (cols, j), i))))
                end
            | NONE =>
                (* Use Steinitz free basis: scale last column by alpha *)
                let
                  val sMat = #mat stPm
                in
                  SOME (Vector.tabulate (m, fn i =>
                    Vector.tabulate (m, fn j =>
                      let val v = Vector.sub (Vector.sub (sMat, i), j) in
                        if j = m - 1 then Nf.eltMul (k, v, alpha) else v
                      end)))
                end
          end
    end

  fun basis (baseBnf : Bnf.t, relPoly : Nf.elt PolyCtx.poly)
        : Nf.elt PolyCtx.poly vector option =
    case hnfBasis (baseBnf, relPoly) of
      NONE => NONE
    | SOME bMat =>
        let
          val k = Bnf.nf baseBnf
          val rctx = #ring (Nf.fieldCtx k)
          val m = Vector.length bMat
        in
          SOME (Vector.tabulate (m, fn j =>
            PolyCtx.normalize rctx (Vector.tabulate (m, fn i =>
              Vector.sub (Vector.sub (bMat, i), j)))))
        end

  (* ---- Relative Dedekind criterion ---- *)

  fun dedekind (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly, pr : Nf.prime_ideal)
        : {isMaximal : bool, factor : Nf.elt PolyCtx.poly, valDisc : int} =
    let
      val () =
        if Vector.length (Nf.toCoords (#gen pr)) <> Nf.degree baseNf then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.dedekind",
            "prime ideal does not match base field")
        else ()
      val (_, monicRel) = makeMonicKPoly (baseNf, relPoly)
      val r = init (baseNf, monicRel)
      val valDisc = Ideal.valAt (baseNf, #1 (#relDisc r), pr)
      val fctx = Nf.fieldCtx baseNf
      val rctx = #ring fctx
      val pRing = PolyCtx.polyRingCtx rctx
      val mp = Nf.modPrInit (baseNf, pr)
      val facsMod = Nf.factorPolyMod (baseNf, monicRel, pr)
      val hasMult = List.exists (fn (_, e) => e > 1) facsMod
    in
      if not hasMult then
        {isMaximal = true, factor = monicRel, valDisc = valDisc}
      else
        let
          val g = List.foldl (fn ((fi, _), acc) => #mul pRing (acc, fi))
                    (Vector.fromList [Nf.one baseNf]) facsMod
          val h = List.foldl (fn ((fi, ei), acc) =>
                    if ei <= 1 then acc
                    else
                      let
                        fun pPow (k, cur) =
                          if k <= 0 then cur
                          else pPow (k - 1, #mul pRing (cur, fi))
                      in
                        #mul pRing (acc, pPow (ei - 1, Vector.fromList [Nf.one baseNf]))
                      end)
                    (Vector.fromList [Nf.one baseNf]) facsMod
          val gh = #mul pRing (g, h)
          val diff = #sub pRing (monicRel, gh)
          val invPi =
            let
              val tau = #antiUniformizer pr
              val cand =
                if isZeroElt tau then
                  Ideal.appr (baseNf, Ideal.inv (baseNf, Ideal.fromPrime (baseNf, pr)))
                else if Vector.all (fn q => Rational.den q = oneI) (Nf.toCoords tau) then
                  Nf.eltDiv (baseNf, tau, fromIntElt (baseNf, #p pr))
                else tau
            in
              if Nf.eltVal (baseNf, cand, pr) = SOME ~1 then cand
              else Ideal.appr (baseNf, Ideal.inv (baseNf, Ideal.fromPrime (baseNf, pr)))
            end
          val fScaled = Vector.map (fn c =>
            let val prod = Nf.eltMul (baseNf, c, invPi) in
              Nf.modPrLift (baseNf, Nf.modPr (baseNf, prod, mp), mp)
            end) diff
          val fNorm = PolyCtx.normalize rctx fScaled
          fun polyModPrReduce (p : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
            let
              val cs = Vector.map (fn c =>
                Nf.modPrLift (baseNf, Nf.modPr (baseNf, c, mp), mp)) p
              fun strip i =
                if i < 0 then Vector.fromList []
                else if not (isZeroElt (Vector.sub (cs, i))) then
                  Vector.tabulate (i + 1, fn j => Vector.sub (cs, j))
                else strip (i - 1)
            in
              strip (Vector.length cs - 1)
            end
          fun polyModPrSub (a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
            polyModPrReduce (#sub pRing (a, b))
          fun polyModPrMonic (a : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
            let val d = Vector.length a - 1 in
              if d < 0 then a
              else
                let val lc = Vector.sub (a, d) in
                  Vector.tabulate (d + 1, fn i =>
                    if i = d then Nf.one baseNf
                    else Nf.eltDivModPr (baseNf, Vector.sub (a, i), lc, mp))
                end
            end
          fun polyModPrRem (a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
            let
              val b0 = polyModPrMonic b
              val db = Vector.length b0 - 1
              fun loop cur =
                let val dc = Vector.length cur - 1 in
                  if dc < db then cur
                  else
                    let
                      val lc = Vector.sub (cur, dc)
                      val shift = dc - db
                      val term = Vector.tabulate (dc + 1, fn i =>
                        if i < shift then Nf.zero baseNf
                        else Nf.eltMulModPr (baseNf, lc, Vector.sub (b0, i - shift), mp))
                    in
                      loop (polyModPrSub (cur, term))
                    end
                end
            in
              loop (polyModPrReduce a)
            end
          fun polyModPrGcd (a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
            if Vector.length b = 0 then polyModPrMonic a
            else polyModPrGcd (b, polyModPrRem (a, b))
          val d1 = polyModPrGcd (g, h)
          val d2 = polyModPrGcd (d1, fNorm)
          val isMax = Vector.length d2 <= 1
        in
          {isMaximal = isMax, factor = d2, valDisc = valDisc}
        end
    end

  (* ---- Element Conversions, Arithmetic, Norm, Trace, CharPoly ---- *)

  fun algToBasis (r : t, p : Nf.elt PolyCtx.poly) : rel_elt =
    let
      val k = #baseNf r
      val fctx = Nf.fieldCtx k
      val (_, rem) = PolyCtx.divRem fctx (p, #relPoly r)
      val cVec = padKPolyToVec (k, rem, #degRel r)
      val m = #degRel r
      val hInv = #hInv r
      val bVec = Vector.tabulate (m, fn i =>
        let
          val row = Vector.sub (hInv, i)
          fun sumK (j, acc) =
            if j >= m then acc
            else sumK (j + 1, Nf.eltAdd (k, acc,
                   Nf.eltMul (k, Vector.sub (row, j), Vector.sub (cVec, j))))
        in
          sumK (0, Nf.zero k)
        end)
    in
      RelElt bVec
    end

  fun basisToAlg (r : t, RelElt bVec : rel_elt) : Nf.elt PolyCtx.poly =
    let
      val k = #baseNf r
      val rctx = #ring (Nf.fieldCtx k)
      val m = #degRel r
      val () =
        if Vector.length bVec <> m then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.basisToAlg",
            "relative element dimension mismatch")
        else ()
      val hMat = #mat (#pseudoBasis r)
      val cVec = Vector.tabulate (m, fn i =>
        let
          val row = Vector.sub (hMat, i)
          fun sumK (j, acc) =
            if j >= m then acc
            else sumK (j + 1, Nf.eltAdd (k, acc,
                   Nf.eltMul (k, Vector.sub (row, j), Vector.sub (bVec, j))))
        in
          sumK (0, Nf.zero k)
        end)
    in
      PolyCtx.normalize rctx cVec
    end

  fun eltRelToAbs (r : t, y : rel_elt) : Nf.elt =
    let
      val k = #baseNf r
      val absK = #absNf r
      val p = basisToAlg (r, y)
      val m = PolyCtx.degree p
      val yAbs = #yElt r
      val thAbs = #thetaElt r
      fun horner (i : int, acc : Nf.elt) : Nf.elt =
        if i < 0 then acc
        else
          let
            val ciAbs = embedKToL (k, absK, thAbs, Vector.sub (p, i))
          in
            horner (i - 1, Nf.eltAdd (absK, Nf.eltMul (absK, acc, yAbs), ciAbs))
          end
    in
      if m < 0 then Nf.zero absK else horner (m, Nf.zero absK)
    end

  fun eltAbsToRel (r : t, x : Nf.elt) : rel_elt =
    let
      val k = #baseNf r
      val n = #degK r
      val m = #degRel r
      val xCoords = Nf.toCoords x
      val matInv = #matAbsToKy r
      val () =
        if Vector.length xCoords <> n * m then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.eltAbsToRel",
            "element degree does not match absolute field")
        else ()
      val cVec = Vector.tabulate (m, fn j =>
        Nf.fromCoords (Vector.tabulate (n, fn i =>
          let
            val rowIdx = j * n + i
            fun dot (c, acc) =
              if c >= n * m then acc
              else dot (c + 1, Rational.+ (acc, Rational.* (RatMat.sub (matInv, rowIdx, c),
                                                            Vector.sub (xCoords, c))))
          in
            dot (0, Rational.zero)
          end)))
    in
      algToBasis (r, PolyCtx.normalize (#ring (Nf.fieldCtx k)) cVec)
    end

  fun eltUp (r : t, a : Nf.elt) : rel_elt =
    let
      val k = #baseNf r
      val () =
        if Vector.length (Nf.toCoords a) <> #degK r then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.eltUp",
            "element does not match base field degree")
        else ()
    in
      algToBasis (r, Vector.fromList [a])
    end

  fun eltDown (r : t, y : rel_elt) : Nf.elt option =
    let
      val p = basisToAlg (r, y)
      val d = PolyCtx.degree p
    in
      if d < 0 then SOME (Nf.zero (#baseNf r))
      else if d = 0 then SOME (Vector.sub (p, 0))
      else NONE
    end

  fun charPoly (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly, elem : Nf.elt PolyCtx.poly)
        : Nf.elt PolyCtx.poly =
    let
      val (_, monicRel) = makeMonicKPoly (baseNf, relPoly)
      val fctx = Nf.fieldCtx baseNf
      val mulMat = mulMatrixKPoly (baseNf, elem, monicRel)
    in
      MatCtx.charPoly fctx mulMat
    end

  fun eltNorm (r : t, y : rel_elt) : Nf.elt =
    let
      val k = #baseNf r
      val fctx = Nf.fieldCtx k
      val p = basisToAlg (r, y)
    in
      if PolyCtx.degree p < 0 then Nf.zero k
      else MatCtx.det fctx (mulMatrixKPoly (k, p, #relPoly r))
    end

  fun eltTrace (r : t, y : rel_elt) : Nf.elt =
    let
      val k = #baseNf r
      val m = #degRel r
      val p = basisToAlg (r, y)
      val mulMat = mulMatrixKPoly (k, p, #relPoly r)
      fun sumDiag (i, acc) =
        if i >= m then acc
        else sumDiag (i + 1, Nf.eltAdd (k, acc, Vector.sub (Vector.sub (mulMat, i), i)))
    in
      sumDiag (0, Nf.zero k)
    end

  (* ---- Relative Ideals ---- *)

  fun relEltMulW (r : t, RelElt a : rel_elt, RelElt b : rel_elt) : rel_elt =
    let
      val k = #baseNf r
      val m = #degRel r
      val mulMats = #mulMatsW r
      val accArr = Array.array (m, Nf.zero k)
      fun loopJ j =
        if j >= m then ()
        else
          let val aj = Vector.sub (a, j) in
            if not (isZeroElt aj) then
              let val matJ = Vector.sub (mulMats, j) in
                let
                  fun loopL l =
                    if l >= m then ()
                    else
                      let val bl = Vector.sub (b, l) in
                        if not (isZeroElt bl) then
                          let
                            val ab = Nf.eltMul (k, aj, bl)
                            fun loopI i =
                              if i >= m then ()
                              else
                                (Array.update (accArr, i,
                                   Nf.eltAdd (k, Array.sub (accArr, i),
                                     Nf.eltMul (k, ab, Vector.sub (Vector.sub (matJ, i), l))));
                                 loopI (i + 1))
                          in
                            loopI 0
                          end
                        else ();
                        loopL (l + 1)
                      end
                in
                  loopL 0
                end
              end
            else ();
            loopJ (j + 1)
          end
    in
      loopJ 0;
      RelElt (Array.vector accArr)
    end

  fun idealHnf (r : t, ridl : rel_ideal) : rel_ideal =
    let
      val k = #baseNf r
      val m = #degRel r
      val (rows, cols) = validatePseudoMat ("Rnf.idealHnf", k, ridl)
      val () =
        if rows <> m then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.idealHnf",
            "relative ideal row count must equal extension degree")
        else ()
      val pb = #pseudoBasis r
      val wIdls = #ideals pb
      val genMat = #mat ridl
      val genIdls = #ideals ridl
      (* Multiply each column g_c (ideal I_c) by every basis element w_j (ideal wIdls[j]) *)
      val totalCols = cols * m
    in
      if totalCols = 0 then
        {mat = Vector.tabulate (m, fn _ => Vector.fromList []), ideals = Vector.fromList []}
      else
        let
          val prodCols = Array.array (totalCols, Vector.tabulate (m, fn _ => Nf.zero k))
          val prodIdls = Array.array (totalCols, Ideal.fromInt (k, oneI))
          fun fill (c, j, idx) =
            if c >= cols then ()
            else if j >= m then fill (c + 1, 0, idx)
            else
              let
                val gc = RelElt (Vector.tabulate (m, fn i => Vector.sub (Vector.sub (genMat, i), c)))
                val ej = RelElt (Vector.tabulate (m, fn i => if i = j then Nf.one k else Nf.zero k))
                val RelElt pVec = relEltMulW (r, gc, ej)
                val pIdl = Ideal.mul (k, Vector.sub (genIdls, c), Vector.sub (wIdls, j))
              in
                Array.update (prodCols, idx, pVec);
                Array.update (prodIdls, idx, pIdl);
                fill (c, j + 1, idx + 1)
              end
          val () = fill (0, 0, 0)
          val outMat = Vector.tabulate (m, fn i =>
            Vector.tabulate (totalCols, fn idx => Vector.sub (Array.sub (prodCols, idx), i)))
        in
          nfHnf (k, {mat = outMat, ideals = Array.vector prodIdls})
        end
    end

  fun idealMul (r : t, i1 : rel_ideal, i2 : rel_ideal) : rel_ideal =
    let
      val k = #baseNf r
      val m = #degRel r
      val (r1, c1Raw) = validatePseudoMat ("Rnf.idealMul", k, i1)
      val (r2, c2Raw) = validatePseudoMat ("Rnf.idealMul", k, i2)
      val () =
        if r1 <> m orelse r2 <> m then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.idealMul",
            "relative ideal row count must equal extension degree")
        else ()
      fun isHnfIdeal (pm : rel_ideal) : bool =
        let
          val idls = #ideals pm
          val mat = #mat pm
        in
          Vector.length idls = m andalso
          let
            fun chk (i, j) =
              if i >= m then true
              else if j >= m then chk (i + 1, 0)
              else
                let val entry = Vector.sub (Vector.sub (mat, i), j) in
                  if i = j then entry = Nf.one k andalso chk (i, j + 1)
                  else if i > j then isZeroElt entry andalso chk (i, j + 1)
                  else chk (i, j + 1)
                end
          in
            chk (0, 0)
          end
        end
    in
      if c1Raw = 0 orelse c2Raw = 0 then
        {mat = Vector.tabulate (m, fn _ => Vector.fromList []), ideals = Vector.fromList []}
      else
        let
          val h1 = if isHnfIdeal i1 then i1 else idealHnf (r, i1)
          val h2 = if isHnfIdeal i2 then i2 else idealHnf (r, i2)
          val c1 = Vector.length (#ideals h1)
          val c2 = Vector.length (#ideals h2)
          val total = c1 * c2
        in
          if total = 0 then
            {mat = Vector.tabulate (m, fn _ => Vector.fromList []), ideals = Vector.fromList []}
          else
            let
              val m1 = #mat h1
              val id1 = #ideals h1
              val m2 = #mat h2
              val id2 = #ideals h2
              val prodCols = Array.array (total, Vector.tabulate (m, fn _ => Nf.zero k))
              val prodIdls = Array.array (total, Ideal.fromInt (k, oneI))
              fun fill (a, b, idx) =
                if a >= c1 then ()
                else if b >= c2 then fill (a + 1, 0, idx)
                else
                  let
                    val ga = RelElt (Vector.tabulate (m, fn i => Vector.sub (Vector.sub (m1, i), a)))
                    val gb = RelElt (Vector.tabulate (m, fn i => Vector.sub (Vector.sub (m2, i), b)))
                    val RelElt pVec = relEltMulW (r, ga, gb)
                    val pIdl = Ideal.mul (k, Vector.sub (id1, a), Vector.sub (id2, b))
                  in
                    Array.update (prodCols, idx, pVec);
                    Array.update (prodIdls, idx, pIdl);
                    fill (a, b + 1, idx + 1)
                  end
              val () = fill (0, 0, 0)
              val outMat = Vector.tabulate (m, fn i =>
                Vector.tabulate (total, fn idx => Vector.sub (Array.sub (prodCols, idx), i)))
            in
              nfHnf (k, {mat = outMat, ideals = Array.vector prodIdls})
            end
        end
    end

  fun idealUp (r : t, idl : Ideal.t) : rel_ideal =
    let
      val k = #baseNf r
      val () = checkIdlField ("Rnf.idealUp", k, idl)
      val m = #degRel r
      val wIdls = #ideals (#pseudoBasis r)
    in
      if isZeroIdl idl then
        {mat = Vector.tabulate (m, fn _ => Vector.fromList []), ideals = Vector.fromList []}
      else
        {
          mat = Vector.tabulate (m, fn i =>
            Vector.tabulate (m, fn j => if i = j then Nf.one k else Nf.zero k)),
          ideals = Vector.map (fn w => Ideal.mul (k, idl, w)) wIdls
        }
    end

  fun idealDown (r : t, ridl : rel_ideal) : Ideal.t =
    let
      val k = #baseNf r
      val h = idealHnf (r, ridl)
      val idls = #ideals h
    in
      if Vector.length idls < #degRel r then Ideal.hnf (k, [])
      else Vector.sub (idls, 0)
    end

  fun idealRelToAbs (r : t, ridl : rel_ideal) : Ideal.t =
    let
      val k = #baseNf r
      val absK = #absNf r
      val n = #degK r
      val m = #degRel r
      val (rows, cols) = validatePseudoMat ("Rnf.idealRelToAbs", k, ridl)
      val () =
        if rows <> m then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.idealRelToAbs",
            "relative ideal row count must equal extension degree")
        else ()
      val mat = #mat ridl
      val idls = #ideals ridl
      val thAbs = #thetaElt r
      fun collectCol (j, acc) =
        if j >= cols then acc
        else
          let
            val idj = Vector.sub (idls, j)
          in
            if isZeroIdl idj then collectCol (j + 1, acc)
            else
              let
                val gj = RelElt (Vector.tabulate (m, fn i => Vector.sub (Vector.sub (mat, i), j)))
                val gjAbs = eltRelToAbs (r, gj)
                val (hJ, denJ) = Ideal.toMatrix idj
                fun collectBasis (c, accB) =
                  if c >= n then accB
                  else
                    let
                      val bc = Nf.fromCoords (Vector.tabulate (n, fn i =>
                        Rational.make (IntMat.sub (hJ, i, c), denJ)))
                      val bcAbs = embedKToL (k, absK, thAbs, bc)
                    in
                      collectBasis (c + 1, Nf.eltMul (absK, gjAbs, bcAbs) :: accB)
                    end
              in
                collectCol (j + 1, collectBasis (0, acc))
              end
          end
      val gens = collectCol (0, [])
    in
      Ideal.hnf (absK, gens)
    end

  fun idealAbsToRel (r : t, idl : Ideal.t) : rel_ideal =
    let
      val k = #baseNf r
      val absK = #absNf r
      val nm = #degK r * #degRel r
      val m = #degRel r
      val (hIdl, den) = Ideal.toMatrix idl
      val () =
        if IntMat.rows hIdl <> nm orelse IntMat.cols hIdl <> nm then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.idealAbsToRel",
            "absolute ideal degree does not match extension degree")
        else ()
    in
      if IntMat.sub (hIdl, 0, 0) = zeroI then
        {mat = Vector.tabulate (m, fn _ => Vector.fromList []), ideals = Vector.fromList []}
      else
        let
          val colsW = Vector.tabulate (nm, fn c =>
            let
              val xAbs = Nf.fromCoords (Vector.tabulate (nm, fn i =>
                Rational.make (IntMat.sub (hIdl, i, c), den)))
              val RelElt wVec = eltAbsToRel (r, xAbs)
            in
              wVec
            end)
          val outMat = Vector.tabulate (m, fn i =>
            Vector.tabulate (nm, fn c => Vector.sub (Vector.sub (colsW, c), i)))
          val oneIdl = Ideal.fromInt (k, oneI)
        in
          nfHnf (k, {mat = outMat, ideals = Vector.tabulate (nm, fn _ => oneIdl)})
        end
    end

  fun idealNormRel (r : t, ridl : rel_ideal) : Ideal.t =
    let
      val k = #baseNf r
      val h = idealHnf (r, ridl)
      val idls = #ideals h
    in
      if Vector.length idls < #degRel r then Ideal.hnf (k, [])
      else
        let
          val prodIdl = Vector.foldl (fn (id, acc) => Ideal.mul (k, acc, id))
                          (Ideal.fromInt (k, oneI)) idls
        in
          Ideal.divI (k, prodIdl, #relDet r)
        end
    end

  fun idealNormAbs (r : t, ridl : rel_ideal) : Rational.t =
    let
      val nRel = idealNormRel (r, ridl)
    in
      if isZeroIdl nRel then Rational.zero
      else Ideal.norm (#baseNf r, nRel)
    end

  fun idealPrimeDec (r : t, pr : Nf.prime_ideal) : (Nf.prime_ideal * int * int) list =
    let
      val k = #baseNf r
      val absK = #absNf r
      val p = #p pr
      val prUpAbs = idealRelToAbs (r, idealUp (r, Ideal.fromPrime (k, pr)))
      val absPrimes = Ideal.primeDec (absK, p, NONE)
      val fK = #f pr
    in
      List.mapPartial (fn prL =>
        let val v = Ideal.valAt (absK, prUpAbs, prL) in
          if v > 0 then SOME (prL, v, (#f prL) div fK) else NONE
        end) absPrimes
    end

  fun idealFactor (r : t, ridl : rel_ideal) : (Nf.prime_ideal * int) list =
    let
      val absK = #absNf r
      val absIdl = idealRelToAbs (r, ridl)
    in
      Ideal.factor (absK, absIdl)
    end

  fun idealTwoElt (r : t, ridl : rel_ideal) : rel_elt * rel_elt =
    let
      val k = #baseNf r
      val absK = #absNf r
      val absIdl = idealRelToAbs (r, ridl)
      val (aRat, bAbs) = Ideal.twoElt (absK, absIdl)
    in
      (eltUp (r, fromRationalElt (k, aRat)), eltAbsToRel (r, bAbs))
    end

  (* ---- Galois / Abelian / Ray Class Group / Conductor / Kummer / Norm Group ---- *)

  fun kAutomorphisms (r : t) : rel_elt list =
    let
      val k = #baseNf r
      val absK = #absNf r
      val m = #degRel r
      val thAbs = #thetaElt r
      val relInL = Vector.map (fn c => embedKToL (k, absK, thAbs, c)) (#relPoly r)
      val rts = Nf.rootsPoly (absK, relInL)
    in
      List.map (fn rt => eltAbsToRel (r, rt)) rts
    end

  fun applyRelAuto (r : t, autoY : rel_elt, x : rel_elt) : rel_elt =
    let
      val p = basisToAlg (r, x)
      val d = PolyCtx.degree p
      fun horner (i : int, acc : rel_elt) : rel_elt =
        if i < 0 then acc
        else
          let
            val ci = eltUp (r, Vector.sub (p, i))
            val prod = relEltMulW (r, acc, autoY)
            val RelElt pv = prod
            val RelElt cv = ci
            val k = #baseNf r
          in
            horner (i - 1, RelElt (Vector.tabulate (#degRel r, fn idx =>
              Nf.eltAdd (k, Vector.sub (pv, idx), Vector.sub (cv, idx)))))
          end
    in
      if d < 0 then eltUp (r, Nf.zero (#baseNf r))
      else horner (d, eltUp (r, Nf.zero (#baseNf r)))
    end

  fun isAbelian (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly) : bool =
    let
      val (_, monicRel) = makeMonicKPoly (baseNf, relPoly)
      val m = PolyCtx.degree monicRel
    in
      if m < 1 then false
      else if m = 1 then PolyFactor.isIrreducibleInt (#absPoly (equation (baseNf, monicRel)))
      else
        let
          val (_, facs) = Nf.factorPoly (baseNf, monicRel)
        in
          if List.length facs <> 1 orelse #2 (List.hd facs) <> 1 then false
          else
            let
              val r = init (baseNf, monicRel)
              val autos = kAutomorphisms r
            in
              if List.length autos <> m then false
              else
                let
                  val autoVec = Vector.fromList autos
                  fun chkPair (i : int, j : int) : bool =
                    if i >= m then true
                    else if j >= m then chkPair (i + 1, i + 2)
                    else
                      let
                        val ai = Vector.sub (autoVec, i)
                        val aj = Vector.sub (autoVec, j)
                      in
                        applyRelAuto (r, ai, aj) = applyRelAuto (r, aj, ai)
                        andalso chkPair (i, j + 1)
                      end
                in
                  chkPair (0, 1)
                end
            end
        end
    end

  type ray_ctx = {
    bnf : Bnf.t,
    k : Nf.t,
    modl : Ideal.modulus,
    bid : Ideal.bid,
    clGensCop : Ideal.t list,
    clCyc : IntInf.int list,
    bidLen : int,
    snfU : IntMat.t,
    keptRows : int vector,
    cyc : IntInf.int list,
    group : AbelianGroup.t
  }

  fun initRayCtx (baseBnf : Bnf.t, modl : Ideal.modulus) : ray_ctx =
    let
      val k = Bnf.nf baseBnf
      val (fIdl, archMask) = modl
      val (r1K, _) = Nf.sign k
      val () = checkIdlField ("Rnf.initRayCtx", k, fIdl)
      val (_, denF) = Ideal.toMatrix fIdl
      val () =
        if isZeroIdl fIdl orelse denF <> oneI then
          MathError.raiseError (MathError.Domain, "Rnf.initRayCtx",
            "modulus ideal must be nonzero and integral")
        else if Vector.length archMask <> r1K then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.initRayCtx",
            "modulus archimedean mask length must equal r1")
        else ()
      val bid = Ideal.star (k, modl)
      val bidGrp = Ideal.bidGroup bid
      val bidCyc = AbelianGroup.invariants bidGrp
      val bidLen = List.length bidCyc
      val {group = clGrp, gens = clGens} = Bnf.classGroup baseBnf
      val clCyc = AbelianGroup.invariants clGrp
      val s = List.length clCyc
      val fNormOne = isIntegralOneIdl fIdl
      val clGensCop = List.map (fn g =>
        if fNormOne then g
        else
          let val cop = Ideal.coprime (k, g, fIdl) in
            Ideal.mul (k, Ideal.hnf (k, [cop]), g)
          end) clGens
      val clRelLogs = ListPair.map (fn (di, gi) =>
        let
          val gPow = Ideal.pow (k, gi, di)
          val alpha =
            case #generator (Bnf.isPrincipal (baseBnf, gPow)) of
              SOME a => a
            | NONE => Nf.one k
        in
          Ideal.log (k, alpha, bid)
        end) (clCyc, clGensCop)
      val (_, tuGen) = Bnf.torsionUnit baseBnf
      val fus = Bnf.fundUnits baseBnf
      val units = tuGen :: fus
      val unitLogs = List.map (fn u => Ideal.log (k, u, bid)) units
      val uLen = List.length units
      val totalRows = s + bidLen
      val totalCols = s + bidLen + uLen
    in
      if totalRows = 0 then
        {
          bnf = baseBnf, k = k, modl = modl, bid = bid,
          clGensCop = clGensCop, clCyc = clCyc, bidLen = bidLen,
          snfU = IntMat.zero (0, 0), keptRows = Vector.fromList [],
          cyc = [], group = AbelianGroup.fromInvariants (0, [])
        }
      else
        let
          val relMat = IntMat.tabulate (totalRows, totalCols, fn (row, col) =>
            if col < s then
              if row = col then List.nth (clCyc, col)
              else if row >= s then
                IntInf.~ (List.nth (List.nth (clRelLogs, col), row - s))
              else zeroI
            else if col < s + bidLen then
              if row = col then List.nth (bidCyc, col - s) else zeroI
            else
              if row < s then zeroI
              else List.nth (List.nth (unitLogs, col - s - bidLen), row - s))
          val hFull = IntMat.colHnf relMat
          val hCols = IntMat.cols hFull
          val hSq = IntMat.tabulate (totalRows, totalRows, fn (row, col) =>
            IntMat.sub (hFull, row, hCols - totalRows + col))
          val {u = snfU, d = snfD, ...} = IntMat.snfWithTransforms hSq
          val keptList =
            let
              fun collect (i, acc) =
                if i >= totalRows then List.rev acc
                else if IntInf.> (Vector.sub (snfD, i), oneI) then collect (i + 1, i :: acc)
                else collect (i + 1, acc)
            in
              collect (0, [])
            end
          val keptRows = Vector.fromList keptList
          val cycOut = List.map (fn i => Vector.sub (snfD, i)) keptList
        in
          {
            bnf = baseBnf, k = k, modl = modl, bid = bid,
            clGensCop = clGensCop, clCyc = clCyc, bidLen = bidLen,
            snfU = snfU, keptRows = keptRows, cyc = cycOut,
            group = AbelianGroup.fromInvariants (0, cycOut)
          }
        end
    end

  fun rayCoords (rc : ray_ctx, idl : Ideal.t) : IntInf.int vector =
    let
      val cyc = #cyc rc
      val t = List.length cyc
    in
      if t = 0 then Vector.fromList []
      else
        let
          val b = #bnf rc
          val k = #k rc
          val {classCoords, ...} = Bnf.isPrincipal (b, idl)
          val jIdl = ListPair.foldl (fn (gi, ei, acc) =>
            if ei = zeroI then acc
            else Ideal.mul (k, acc, Ideal.pow (k, gi, IntInf.~ ei))) idl (#clGensCop rc, classCoords)
          val beta =
            case #generator (Bnf.isPrincipal (b, jIdl)) of
              SOME a => a
            | NONE => MathError.raiseError (MathError.Singular, "Rnf.rayCoords",
                        "adjusted ideal failed to be principal")
          val bLog = Ideal.log (k, beta, #bid rc)
          val v = Vector.fromList (classCoords @ bLog)
          val vLen = Vector.length v
          val uMat = #snfU rc
          val kept = #keptRows rc
        in
          Vector.tabulate (t, fn rowIdx =>
            let
              val uRow = Vector.sub (kept, rowIdx)
              val di = List.nth (cyc, rowIdx)
              fun dot (j, acc) =
                if j >= vLen then IntInf.mod (acc, di)
                else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (uMat, uRow, j),
                                                          Vector.sub (v, j))))
            in
              dot (0, zeroI)
            end)
        end
    end

  fun hnfModDiag (rows : IntInf.int vector list, cyc : IntInf.int list) : AbelianGroup.subgroup =
    let
      val r = List.length cyc
    in
      if r = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
      else
        let
          val diagRows = List.tabulate (r, fn i =>
            Vector.tabulate (r, fn j => if i = j then List.nth (cyc, i) else zeroI))
          val allMat = IntMat.fromRows (Vector.fromList (rows @ diagRows))
          val h = IntMat.hnf allMat
          val hRows = Vector.tabulate (r, fn i =>
            Vector.tabulate (r, fn j => IntMat.sub (h, i, j)))
          fun prodDiag (i, acc) =
            if i >= r then acc
            else prodDiag (i + 1, IntInf.* (acc, IntMat.sub (h, i, i)))
        in
          {index = SOME (prodDiag (0, oneI)), hnfRows = hRows}
        end
    end

  fun normGroupCore (rc : ray_ctx, r : t, targetIndexOpt : IntInf.int option)
        : AbelianGroup.subgroup =
    let
      val k = #k rc
      val cyc = #cyc rc
      val t = List.length cyc
    in
      if t = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
      else
        let
          val m = #degRel r
          val mInf = IntInf.fromInt m
          val (fIdl, _) = #modl rc
          val fNormDen = Rational.num (Ideal.norm (k, fIdl))
          val dRelNorm = Rational.num (Ideal.norm (k, #1 (#relDisc r)))
          val discRelPoly = PolyCtx.disc (Nf.fieldCtx k) (#relPoly r)
          val discPolyNorm = Ideal.norm (k, Ideal.hnf (k, [discRelPoly]))
          val discPolyBad = IntInf.* (Rational.num discPolyNorm, Rational.den discPolyNorm)
          val polyDenLcm =
            Vector.foldl (fn (c, acc) =>
              Vector.foldl (fn (q, a) => lcmInf (a, Rational.den q)) acc (Nf.toCoords c))
              oneI (#relPoly r)
          val badInt = IntInf.* (IntInf.* (IntInf.* (fNormDen, dRelNorm),
                         if discPolyBad = zeroI then oneI else IntInf.abs discPolyBad),
                         IntInf.* (polyDenLcm, Nf.index k))
          val mCols = List.tabulate (t, fn j =>
            Vector.tabulate (t, fn i =>
              if i = j then IntInf.mod (mInf, List.nth (cyc, i)) else zeroI))
          val initSub = hnfModDiag (mCols, cyc)
          val absDisc = IntInf.abs (Nf.fieldDisc (#absNf r))
          val primeBound =
            let
              val bits = IntInf.log2 (IntInf.+ (absDisc, twoI))
              val raw = 8 * bits * bits + 100
            in
              Int.max (150, Int.min (800, raw))
            end
          fun primesLoop (pInt : int, curSub : AbelianGroup.subgroup, stableCount : int)
                : AbelianGroup.subgroup =
            let
              val curIdx = subIndex curSub
              val failedTarget =
                case targetIndexOpt of
                  SOME tgt => IntInf.< (curIdx, tgt)
                | NONE => false
              val aboveTarget =
                case targetIndexOpt of
                  SOME tgt => IntInf.> (curIdx, tgt)
                | NONE => false
              val hardCap = if aboveTarget then Int.max (primeBound, 3000) else primeBound
            in
              if failedTarget orelse curIdx = oneI orelse
                 (pInt > hardCap andalso stableCount >= 12) then
                curSub
              else
                let
                  val p = IntInf.fromInt pInt
                in
                  if not (Prime.isPrime p) then
                    primesLoop (pInt + 1, curSub, stableCount)
                  else
                    let
                      val prs = Ideal.primeDec (k, p, NONE)
                      val usePolyMod = IntInf.rem (badInt, p) <> zeroI
                      fun processPr (pr : Nf.prime_ideal, sub : AbelianGroup.subgroup) =
                        let
                          val prIdl = Ideal.fromPrime (k, pr)
                        in
                          if Ideal.add (k, prIdl, fIdl) <> Ideal.fromInt (k, oneI) then sub
                          else
                            let
                              val fGcd =
                                if usePolyMod then
                                  let val facs = Nf.factorPolyMod (k, #relPoly r, pr) in
                                    List.foldl (fn ((fi, _), acc) =>
                                      let val degFi = PolyCtx.degree fi in
                                        if acc = 0 then degFi
                                        else IntInf.toInt (gcdInf (IntInf.fromInt acc, IntInf.fromInt degFi))
                                      end) 0 facs
                                  end
                                else
                                  let val prsL = idealPrimeDec (r, pr) in
                                    List.foldl (fn ((_, _, fRel), acc) =>
                                      if acc = 0 then fRel
                                      else IntInf.toInt (gcdInf (IntInf.fromInt acc, IntInf.fromInt fRel)))
                                      0 prsL
                                  end
                            in
                              if fGcd = 0 then sub
                              else
                                let
                                  val prCoords = rayCoords (rc, prIdl)
                                  val fGcdInf = IntInf.fromInt fGcd
                                  val newCol = Vector.map (fn x => IntInf.* (x, fGcdInf)) prCoords
                                  val existing = Vector.foldr (op ::) [] (#hnfRows sub)
                                in
                                  hnfModDiag (newCol :: existing, cyc)
                                end
                            end
                        end
                      val nextSub = List.foldl processPr curSub prs
                      val nextStable =
                        if subIndex nextSub = curIdx then stableCount + 1 else 0
                    in
                      primesLoop (pInt + 1, nextSub, nextStable)
                    end
                end
            end
        in
          primesLoop (2, initSub, 0)
        end
    end

  fun normGroup (baseBnf : Bnf.t, modl : Ideal.modulus, relPoly : Nf.elt PolyCtx.poly)
        : AbelianGroup.subgroup =
    let
      val k = Bnf.nf baseBnf
      val r = init (k, relPoly)
      val rc = initRayCtx (baseBnf, modl)
      val ab = isAbelian (k, relPoly)
      val tgt = if ab then SOME (IntInf.fromInt (#degRel r)) else NONE
    in
      normGroupCore (rc, r, tgt)
    end

  fun conductor (baseBnf : Bnf.t, relPoly : Nf.elt PolyCtx.poly)
        : {modulus : Ideal.modulus, normSubgroup : AbelianGroup.subgroup} option =
    let
      val k = Bnf.nf baseBnf
      val (_, monicRel) = makeMonicKPoly (k, relPoly)
    in
      if not (isAbelian (k, monicRel)) then NONE
      else
        let
          val r = init (k, monicRel)
          val m = #degRel r
          val mInf = IntInf.fromInt m
          val (r1, _) = Nf.sign k
          val sturm = Nf.polSturm (k, monicRel, NONE)
          val archInit = Array.tabulate (r1, fn i => Vector.sub (sturm, i) < m)
          val dRel = #1 (#relDisc r)
          val dFacs = Ideal.factor (k, dRel)
          val prExps = List.map (fn (pr, vDisc) =>
            let
              val prsL = idealPrimeDec (r, pr)
              val eMax = List.foldl (fn ((_, eRel, _), acc) => Int.max (acc, eRel)) 1 prsL
              val maxExp =
                if eMax <= 1 then 0
                else if IntInf.rem (IntInf.fromInt eMax, #p pr) <> zeroI then 1
                else vDisc
            in
              (pr, maxExp)
            end) dFacs
          fun buildIdeal (exps : (Nf.prime_ideal * int) list) : Ideal.t =
            List.foldl (fn ((pr, e), acc) =>
              if e <= 0 then acc
              else Ideal.mul (k, acc, Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e)))
              (Ideal.fromInt (k, oneI)) exps
          fun shrinkPrime (prefix : (Nf.prime_ideal * int) list,
                           (pr, maxE) : Nf.prime_ideal * int,
                           suffix : (Nf.prime_ideal * int) list) : int =
            let
              fun tryDown (e : int) : int =
                if e <= 0 then 0
                else
                  let
                    val candIdl = buildIdeal (prefix @ ((pr, e - 1) :: suffix))
                    val rc = initRayCtx (baseBnf, (candIdl, Array.vector archInit))
                    val sub = normGroupCore (rc, r, SOME mInf)
                  in
                    if subIndex sub = mInf then tryDown (e - 1) else e
                  end
            in
              tryDown maxE
            end
          fun minimizePrimes (done : (Nf.prime_ideal * int) list,
                              todo : (Nf.prime_ideal * int) list) : (Nf.prime_ideal * int) list =
            case todo of
              [] => List.rev done
            | (pr, eMax) :: rest =>
                let
                  val eMin = shrinkPrime (List.rev done, (pr, eMax), rest)
                in
                  minimizePrimes ((pr, eMin) :: done, rest)
                end
          val minPrimes = minimizePrimes ([], prExps)
          val minIdl = buildIdeal minPrimes
          val minModl = (minIdl, Array.vector archInit)
          val finalRc = initRayCtx (baseBnf, minModl)
          val finalSub = normGroupCore (finalRc, r, SOME mInf)
        in
          SOME {modulus = minModl, normSubgroup = finalSub}
        end
    end

  (* ---- Locally cyclotomic test ---- *)

  fun isLocalCyclo (r : t) : bool =
    let
      val k = #baseNf r
      val absK = #absNf r
      val m = #degRel r
    in
      if m = 1 then true
      else
        let
          val {factors = mFacs, ...} = FactorInt.factorInt (IntInf.fromInt m)
        in
          if List.length mFacs <> 1 then false
          else if not (isAbelian (k, #relPoly r)) then false
          else
            let
              val (l, _) = List.hd mFacs
              val (r1, _) = Nf.sign k
              val sturm = Nf.polSturm (k, #relPoly r, NONE)
              val allRealUnram =
                let
                  fun chk i =
                    if i >= r1 then true
                    else Vector.sub (sturm, i) = m andalso chk (i + 1)
                in
                  chk 0
                end
            in
              if not allRealUnram then false
              else
                let
                  val dFacs = Ideal.factor (k, #1 (#relDisc r))
                  val allDivL = List.all (fn (pr, _) => #p pr = l) dFacs
                in
                  if not allDivL then false
                  else
                    let
                      val prsL = Ideal.primeDec (k, l, NONE)
                      val noArchK = Vector.tabulate (r1, fn _ => false)
                      val (r1L, _) = Nf.sign absK
                      val noArchL = Vector.tabulate (r1L, fn _ => false)
                      fun checkPrimeAtL (pr : Nf.prime_ideal) : bool =
                        let
                          val decL = idealPrimeDec (r, pr)
                        in
                          case decL of
                            [] => false
                          | (prL, eRel, fRel) :: _ =>
                              let
                                val dLoc = eRel * fRel
                              in
                                if dLoc = 1 then true
                                else
                                  let
                                    val aPow = case MathBits.valuation (IntInf.fromInt dLoc, l) of
                                                 SOME (va, _) => va
                                               | NONE => 0
                                    val nLoc = (#e pr) * (#f pr)
                                    val vNLoc = case MathBits.valuation (IntInf.fromInt nLoc, l) of
                                                  SOME (vn, _) => vn
                                                | NONE => 0
                                    val m0 = aPow + vNLoc + 2
                                    val qPowMod =
                                      if l = twoI then powInf (twoI, m0 + 2)
                                      else powInf (l, m0 + 1)
                                    val lM0 = powInf (l, m0)
                                    (* Map x in Z_l^* to Z / l^{m0} Z via 5^k or (1+l)^k *)
                                    val gBase = if l = twoI then IntInf.fromInt 5 else IntInf.+ (oneI, l)
                                    val gExp = if l = twoI then twoI else IntInf.- (l, oneI)
                                    fun phiCycInt (z : IntInf.int) : IntInf.int =
                                      let
                                        val uPart =
                                          case MathBits.valuation (z, l) of
                                            SOME (_, u) => u
                                          | NONE => oneI
                                        val w =
                                          if l = twoI then
                                            let val uMod4 = IntInf.mod (uPart, IntInf.fromInt 4) in
                                              if uMod4 = oneI then IntInf.mod (uPart, qPowMod)
                                              else IntInf.mod (IntInf.~ uPart, qPowMod)
                                            end
                                          else
                                            modPowInf (uPart, gExp, qPowMod)
                                        (* Find discrete log of w in base gBase mod qPowMod iteratively bit-by-bit *)
                                        fun dlogBit (bitIdx : int, curG : IntInf.int,
                                                     remW : IntInf.int, accE : IntInf.int) : IntInf.int =
                                          if bitIdx >= m0 then accE
                                          else
                                            let
                                              val stepMod =
                                                if l = twoI then powInf (twoI, bitIdx + 3)
                                                else powInf (l, bitIdx + 2)
                                              val remMod = IntInf.mod (remW, stepMod)
                                            in
                                              if remMod = oneI then
                                                dlogBit (bitIdx + 1, modPowInf (curG, l, qPowMod),
                                                         remW, accE)
                                              else
                                                let
                                                  val stepPow = powInf (l, bitIdx)
                                                  fun findDigit (d : int, dG : IntInf.int) =
                                                    if IntInf.mod (IntInf.* (remW, dG), stepMod) = oneI then
                                                      (d, dG)
                                                    else if d >= IntInf.toInt l then (0, oneI)
                                                    else findDigit (d + 1, IntInf.mod (IntInf.* (dG, curG), qPowMod))
                                                  val invCurG = invMod (curG, qPowMod)
                                                  val (dig, invPow) = findDigit (1, invCurG)
                                                  val nextW = IntInf.mod (IntInf.* (remW, invPow), qPowMod)
                                                  val nextAcc = IntInf.+ (accE, IntInf.* (IntInf.fromInt dig, stepPow))
                                                in
                                                  dlogBit (bitIdx + 1, modPowInf (curG, l, qPowMod),
                                                           nextW, nextAcc)
                                                end
                                            end
                                      in
                                        dlogBit (0, gBase, w, zeroI)
                                      end
                                    val mK = Int.max (4, (#e pr) * (m0 + 2) + 2)
                                    val mL = eRel * mK
                                    val prPowK = Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt mK)
                                    val bidK = Ideal.star (k, (prPowK, noArchK))
                                    val prPowL = Ideal.pow (absK, Ideal.fromPrime (absK, prL), IntInf.fromInt mL)
                                    val bidL = Ideal.star (absK, (prPowL, noArchL))
                                    val otherK = List.filter (fn q => not (samePrime (k, q, pr))) prsL
                                    val otherL = List.filter (fn q => not (samePrime (absK, q, prL)))
                                                   (Ideal.primeDec (absK, l, NONE))
                                    fun liftLocalK (x : Nf.elt) : Nf.elt =
                                      if List.null otherK then x
                                      else
                                        let
                                          val congs = (pr, mK, x) ::
                                            List.map (fn q => (q, #e q * (m0 + 3) + 2, Nf.one k)) otherK
                                        in
                                          Ideal.chinese (k, congs, NONE)
                                        end
                                    fun liftLocalL (x : Nf.elt) : Nf.elt =
                                      if List.null otherL then x
                                      else
                                        let
                                          val congs = (prL, mL, x) ::
                                            List.map (fn q => (q, #e q * (m0 + 3) + 2, Nf.one absK)) otherL
                                        in
                                          Ideal.chinese (absK, congs, NONE)
                                        end
                                    fun uniformizerOf (nf : Nf.t, pIdl : Nf.prime_ideal) : Nf.elt =
                                      let val g0 = #gen pIdl in
                                        if Nf.eltVal (nf, g0, pIdl) = SOME 1 then g0
                                        else
                                          let val (_, b0) = Ideal.twoElt (nf, Ideal.fromPrime (nf, pIdl)) in
                                            if Nf.eltVal (nf, b0, pIdl) = SOME 1 then b0
                                            else Ideal.appr (nf, Ideal.fromPrime (nf, pIdl))
                                          end
                                      end
                                    (* Subgroup image in Z / l^{m0} Z generated by phi_cyc(N(K_pr^* )) *)
                                    val piK = liftLocalK (uniformizerOf (k, pr))
                                    val gensK = piK :: List.map liftLocalK (Ideal.bidGens bidK)
                                    val kCycImgGcd = List.foldl (fn (g, acc) =>
                                      let val v = phiCycInt (Rational.num (Nf.eltNorm (k, g))) in
                                        gcdInf (acc, v)
                                      end) lM0 gensK
                                    val reqDiv = IntInf.mod (IntInf.* (kCycImgGcd, IntInf.fromInt dLoc), lM0)
                                    val piL = liftLocalL (uniformizerOf (absK, prL))
                                    val gensL = piL :: List.map liftLocalL (Ideal.bidGens bidL)
                                    val lCycImgGcd = List.foldl (fn (g, acc) =>
                                      let val v = phiCycInt (Rational.num (Nf.eltNorm (absK, g))) in
                                        gcdInf (acc, v)
                                      end) lM0 gensL
                                    (* Also verify decomposition group is cyclic when m > dLoc *)
                                  in
                                    if reqDiv = zeroI then lCycImgGcd = zeroI orelse lCycImgGcd = lM0
                                    else IntInf.rem (lCycImgGcd, reqDiv) = zeroI
                                  end
                              end
                        end
                    in
                      List.all checkPrimeAtL prsL
                    end
                end
            end
        end
    end

  (* ---- Kummer theory: rnfkummer ---- *)

  fun leftKernelModPrime (cols : IntInf.int vector list, p : IntInf.int, dim : int)
        : IntInf.int vector =
    (* Find nonzero row vector w in F_p^dim such that w * col = 0 mod p for all col in cols *)
    let
      val rows = List.map (fn col =>
        Array.tabulate (dim, fn i => IntInf.mod (Vector.sub (col, i), p))) cols
      val pivs : IntInf.int array option array = Array.array (dim, NONE)
      fun insert (row : IntInf.int array) =
        let
          fun loop c =
            if c >= dim then ()
            else
              let val v = IntInf.mod (Array.sub (row, c), p) in
                Array.update (row, c, v);
                if v = zeroI then loop (c + 1)
                else
                  case Array.sub (pivs, c) of
                    SOME pRow =>
                      let
                        fun sub j =
                          if j >= dim then ()
                          else
                            (Array.update (row, j,
                               IntInf.mod (IntInf.- (Array.sub (row, j),
                                 IntInf.* (v, Array.sub (pRow, j))), p));
                             sub (j + 1))
                      in
                        sub c;
                        loop (c + 1)
                      end
                  | NONE =>
                      let
                        val invV = invMod (v, p)
                        fun norm j =
                          if j >= dim then ()
                          else
                            (Array.update (row, j, IntInf.mod (IntInf.* (Array.sub (row, j), invV), p));
                             norm (j + 1))
                      in
                        norm c;
                        Array.update (pivs, c, SOME row)
                      end
              end
        in
          loop 0
        end
      val () = List.app insert rows
      fun backSub c =
        if c < 0 then ()
        else
          (case Array.sub (pivs, c) of
             NONE => ()
           | SOME pRow =>
               let
                 fun elim r =
                   if r >= c then ()
                   else
                     (case Array.sub (pivs, r) of
                        NONE => ()
                      | SOME rRow =>
                          let val f = Array.sub (rRow, c) in
                            if f <> zeroI then
                              let
                                fun upd j =
                                  if j >= dim then ()
                                  else
                                    (Array.update (rRow, j,
                                       IntInf.mod (IntInf.- (Array.sub (rRow, j),
                                         IntInf.* (f, Array.sub (pRow, j))), p));
                                     upd (j + 1))
                              in
                                upd c
                              end
                            else ();
                            elim (r + 1)
                          end)
               in
                 elim 0
               end;
           backSub (c - 1))
      val () = backSub (dim - 1)
      fun findFree c =
        if c >= dim then
          MathError.raiseError (MathError.Singular, "Rnf.leftKernelModPrime",
            "expected non-trivial kernel mod p")
        else
          case Array.sub (pivs, c) of
            SOME _ => findFree (c + 1)
          | NONE =>
              Vector.tabulate (dim, fn i =>
                if i = c then oneI
                else
                  case Array.sub (pivs, i) of
                    NONE => zeroI
                  | SOME pRow =>
                      let val x = Array.sub (pRow, c) in
                        if x = zeroI then zeroI else IntInf.- (p, x)
                      end)
    in
      findFree 0
    end

  fun solveLinearModPrimeWithKernel (rows : IntInf.int vector list, rhs : IntInf.int list,
                                     nVars : int, p : IntInf.int)
        : (IntInf.int vector * IntInf.int vector list) option =
    (* Solves A * x = rhs mod p over F_p, returning (particularSol, kernelBasis) if consistent *)
    let
      val pivs : IntInf.int array option array = Array.array (nVars, NONE)
      val inconsistent = ref false
      fun insert (rowVec : IntInf.int vector, rVal : IntInf.int) =
        if !inconsistent then ()
        else
          let
            val row = Array.tabulate (nVars + 1, fn j =>
              if j < nVars then IntInf.mod (Vector.sub (rowVec, j), p)
              else IntInf.mod (rVal, p))
            fun loop c =
              if c >= nVars then
                if IntInf.mod (Array.sub (row, nVars), p) <> zeroI then
                  inconsistent := true
                else ()
              else
                let val v = IntInf.mod (Array.sub (row, c), p) in
                  Array.update (row, c, v);
                  if v = zeroI then loop (c + 1)
                  else
                    case Array.sub (pivs, c) of
                      SOME pRow =>
                        let
                          fun sub j =
                            if j > nVars then ()
                            else
                              (Array.update (row, j,
                                 IntInf.mod (IntInf.- (Array.sub (row, j),
                                   IntInf.* (v, Array.sub (pRow, j))), p));
                               sub (j + 1))
                        in
                          sub c;
                          loop (c + 1)
                        end
                    | NONE =>
                        let
                          val invV = invMod (v, p)
                          fun norm j =
                            if j > nVars then ()
                            else
                              (Array.update (row, j, IntInf.mod (IntInf.* (Array.sub (row, j), invV), p));
                               norm (j + 1))
                        in
                          norm c;
                          Array.update (pivs, c, SOME row)
                        end
                end
          in
            loop 0
          end
      val () = ListPair.app insert (rows, rhs)
    in
      if !inconsistent then NONE
      else
        let
          fun backSub c =
            if c < 0 then ()
            else
              (case Array.sub (pivs, c) of
                 NONE => ()
               | SOME pRow =>
                   let
                     fun elim r =
                       if r >= c then ()
                       else
                         (case Array.sub (pivs, r) of
                            NONE => ()
                          | SOME rRow =>
                              let val f = Array.sub (rRow, c) in
                                if f <> zeroI then
                                  let
                                    fun upd j =
                                      if j > nVars then ()
                                      else
                                        (Array.update (rRow, j,
                                           IntInf.mod (IntInf.- (Array.sub (rRow, j),
                                             IntInf.* (f, Array.sub (pRow, j))), p));
                                         upd (j + 1))
                                  in
                                    upd c
                                  end
                                else ();
                                elim (r + 1)
                              end)
                   in
                     elim 0
                   end;
               backSub (c - 1))
          val () = backSub (nVars - 1)
          val part = Vector.tabulate (nVars, fn i =>
            case Array.sub (pivs, i) of
              NONE => zeroI
            | SOME pRow => Array.sub (pRow, nVars))
          val kerBasis =
            let
              fun collectFree (c, acc) =
                if c >= nVars then List.rev acc
                else
                  case Array.sub (pivs, c) of
                    SOME _ => collectFree (c + 1, acc)
                  | NONE =>
                      let
                        val kv = Vector.tabulate (nVars, fn i =>
                          if i = c then oneI
                          else
                            case Array.sub (pivs, i) of
                              NONE => zeroI
                            | SOME pRow =>
                                let val x = Array.sub (pRow, c) in
                                  if x = zeroI then zeroI else IntInf.- (p, x)
                                end)
                      in
                        collectFree (c + 1, kv :: acc)
                      end
            in
              collectFree (0, [])
            end
        in
          SOME (part, kerBasis)
        end
    end

  fun extractSUnitGens (b : Bnf.t, primes : Nf.prime_ideal list) : Nf.elt list =
    let
      val kb = Bnf.nf b
      val fus = Bnf.fundUnits b
      val (_, tu) = Bnf.torsionUnit b
      val nPr = List.length primes
    in
      if nPr = 0 then fus @ [tu]
      else
        let
          val cyc = AbelianGroup.invariants (#group (Bnf.classGroup b))
          val sLen = List.length cyc
          val prIdls = Vector.fromList (List.map (fn pr => Ideal.fromPrime (kb, pr)) primes)
          val hnfS =
            if sLen = 0 then IntMat.identity nPr
            else
              let
                val coordsList = List.map (fn pr =>
                  #classCoords (Bnf.isPrincipal (b, Ideal.fromPrime (kb, pr)))) primes
                val mat = IntMat.tabulate (sLen, nPr + sLen, fn (i, j) =>
                  if j < nPr then List.nth (List.nth (coordsList, j), i)
                  else if j - nPr = i then List.nth (cyc, i)
                  else zeroI)
                val ker = IntMat.rightKerInt mat
                val proj = IntMat.tabulate (nPr, IntMat.cols ker, fn (i, j) =>
                  IntMat.sub (ker, i, j))
              in
                IntMat.colHnf proj
              end
          val sGens = List.tabulate (nPr, fn colIdx =>
            let
              fun mulCol (i, acc) =
                if i >= nPr then acc
                else
                  let val e = IntMat.sub (hnfS, i, colIdx) in
                    if e = zeroI then mulCol (i + 1, acc)
                    else mulCol (i + 1, Ideal.mul (kb, acc,
                           Ideal.pow (kb, Vector.sub (prIdls, i), e)))
                  end
              val idl = mulCol (0, Ideal.fromInt (kb, oneI))
            in
              Option.valOf (#generator (Bnf.isPrincipal (b, idl)))
            end)
        in
          fus @ [tu] @ sGens
        end
    end

  (* ---- Relative Polynomial Reduction ---- *)

  fun evalRelT2 (prec : int, absK : Nf.t, alpha : Nf.elt) : RealBall.t =
    let
      val embs = Nf.eltEmbed prec (absK, alpha)
      val (r1, _) = Nf.sign absK
      fun sumSq (i : int, acc : RealBall.t) : RealBall.t =
        if i >= Vector.length embs then acc
        else
          let
            val nSq = ComplexBall.absSq prec (Vector.sub (embs, i))
            val term = if i < r1 then nSq else RealBall.mul prec (RealBall.fromInt 2, nSq)
          in
            sumSq (i + 1, RealBall.add prec (acc, term))
          end
    in
      sumSq (0, RealBall.zero)
    end

  fun cmpKPolyCanon (k : Nf.t, a : Nf.elt PolyCtx.poly, b : Nf.elt PolyCtx.poly) : order =
    let
      val da = PolyCtx.degree a
      val db = PolyCtx.degree b
    in
      case Int.compare (da, db) of
        LESS => LESS
      | GREATER => GREATER
      | EQUAL =>
          let
            fun cmpCoords (c1 : Rational.t vector, c2 : Rational.t vector, idx : int) : order =
              if idx >= Vector.length c1 then EQUAL
              else
                let
                  val q1 = Vector.sub (c1, idx)
                  val q2 = Vector.sub (c2, idx)
                in
                  case Rational.compare (Rational.abs q1, Rational.abs q2) of
                    EQUAL =>
                      (case Rational.compare (q1, q2) of
                         EQUAL => cmpCoords (c1, c2, idx + 1)
                       | ord => ord)
                  | ord => ord
                end
            fun go i =
              if i < 0 then EQUAL
              else
                case cmpCoords (Nf.toCoords (Vector.sub (a, i)),
                                Nf.toCoords (Vector.sub (b, i)), 0) of
                  EQUAL => go (i - 1)
                | ord => ord
          in
            go (da - 1)
          end
    end

  fun canonicalizeKPolySign (k : Nf.t, p : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    let
      val d = PolyCtx.degree p
      val pNeg = Vector.tabulate (d + 1, fn i =>
        if (d - i) mod 2 = 1 then negElt (k, Vector.sub (p, i))
        else Vector.sub (p, i))
    in
      case cmpKPolyCanon (k, pNeg, p) of
        LESS => pNeg
      | _ => p
    end

  fun lllReducedAbsBasis (absK : Nf.t) : Nf.elt list =
    let
      val nm = Nf.degree absK
      val prec = 128
      val (_, r1, r2, rootsVec) =
        (Nf.sign absK, #1 (Nf.sign absK), #2 (Nf.sign absK), Nf.roots absK)
      val zk = Nf.zk absK
      fun evalRatPoly (p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
        let
          val d = RatPoly.degree p
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let val ci = ComplexBall.fromRational prec (RatPoly.coeff (p, i)) in
                horner (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z), ci))
              end
        in
          if d < 0 then ComplexBall.zero else horner (d, ComplexBall.zero)
        end
      val sqrt2 = RealBall.sqrt prec (RealBall.fromInt 2)
      val embeds = Vector.tabulate (nm, fn j =>
        let val wj = Vector.sub (zk, j) in
          Vector.tabulate (r1 + r2, fn i => evalRatPoly (wj, Vector.sub (rootsVec, i)))
        end)
      val minkMat = BallLinAlg.realFromRows (Vector.tabulate (nm, fn row =>
        Vector.tabulate (nm, fn col =>
          let val embCol = Vector.sub (embeds, col) in
            if row < r1 then ComplexBall.re (Vector.sub (embCol, row))
            else
              let
                val pairIdx = (row - r1) div 2
                val z = Vector.sub (embCol, r1 + pairIdx)
              in
                if (row - r1) mod 2 = 0 then RealBall.mul prec (sqrt2, ComplexBall.re z)
                else RealBall.mul prec (sqrt2, ComplexBall.im z)
              end
          end)))
      val u = lllBallCols prec {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)} minkMat
    in
      List.tabulate (nm, fn j =>
        Nf.fromCoords (Vector.tabulate (nm, fn i =>
          Rational.fromIntInf (IntMat.sub (u, i, j)))))
    end

  fun polRed (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly list =
    let
      val r = init (baseNf, relPoly)
      val absK = #absNf r
      val m = #degRel r
      val fctx = Nf.fieldCtx baseNf
      val rctx = #ring fctx
      val basisElts = lllReducedAbsBasis absK
      fun minPolyRel (alpha : Nf.elt) : Nf.elt PolyCtx.poly =
        let
          val alphaRel = eltAbsToRel (r, alpha)
          val cp = charPoly (baseNf, #relPoly r, basisToAlg (r, alphaRel))
          val g = PolyCtx.gcd fctx (cp, PolyCtx.deriv rctx cp)
        in
          if PolyCtx.degree g = 0 then canonicalizeKPolySign (baseNf, cp)
          else
            let val (_, facs) = Nf.factorPoly (baseNf, cp) in
              case facs of
                (f0, _) :: _ => canonicalizeKPolySign (baseNf, f0)
              | [] => cp
            end
        end
      val raw = List.map minPolyRel basisElts
      val _ = m
      fun dedup ([], acc) = List.rev acc
        | dedup (p :: ps, acc) =
            if List.exists (fn q => q = p) acc then dedup (ps, acc)
            else dedup (ps, p :: acc)
    in
      dedup (raw, [])
    end

  fun polRedBestOrAbs (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly, exactAbs : bool)
        : Nf.elt PolyCtx.poly =
    let
      val r = init (baseNf, relPoly)
      val absK = #absNf r
      val m = #degRel r
      val nm = #degK r * m
      val fctx = Nf.fieldCtx baseNf
      val rctx = #ring fctx
      val prec = 128
    in
      if m = 1 then canonicalizeKPolySign (baseNf, #relPoly r)
      else
        let
          fun isIntegralAbsElt (x : Nf.elt) : bool =
            Vector.all Rational.isInt (Nf.toCoords x)
          val lllElts = lllReducedAbsBasis absK
          val pbElts = List.filter isIntegralAbsElt (List.tabulate (m, fn j =>
            eltRelToAbs (r, RelElt (Vector.tabulate (m, fn i =>
              if i = j then Nf.one baseNf else Nf.zero baseNf)))))
          fun tryCand (alpha : Nf.elt) : (Nf.elt PolyCtx.poly * RealBall.t) option =
            if not (isIntegralAbsElt alpha) then NONE
            else
              let
                val alphaRel = eltAbsToRel (r, alpha)
                val cp = charPoly (baseNf, #relPoly r, basisToAlg (r, alphaRel))
                val g = PolyCtx.gcd fctx (cp, PolyCtx.deriv rctx cp)
              in
                if PolyCtx.degree g <> 0 then NONE
                else SOME (canonicalizeKPolySign (baseNf, cp), evalRelT2 (prec, absK, alpha))
              end
          val lllVec = Vector.fromList lllElts
          val cands1 = List.mapPartial tryCand (lllElts @ pbElts)
          val cands2 = List.concat (List.tabulate (nm, fn i =>
            List.tabulate (nm - i - 1, fn off =>
              let
                val j = i + 1 + off
                val vi = Vector.sub (lllVec, i)
                val vj = Vector.sub (lllVec, j)
              in
                [tryCand (Nf.eltAdd (absK, vi, vj)),
                 tryCand (Nf.eltSub (absK, vi, vj))]
              end)))
          val allSmall = cands1 @ List.mapPartial (fn x => x) (List.concat cands2)
          fun better ((p1, t1), (p2, t2)) =
            case RealBall.compare (t1, t2) of
              SOME LESS => (p1, t1)
            | SOME GREATER => (p2, t2)
            | _ =>
                case cmpKPolyCanon (baseNf, p1, p2) of
                  GREATER => (p2, t2)
                | _ => (p1, t1)
          val best0 =
            case allSmall of
              c0 :: cs => List.foldl better c0 cs
            | [] =>
                if isIntegralAbsElt (#yElt r) then
                  (canonicalizeKPolySign (baseNf, #relPoly r), evalRelT2 (prec, absK, #yElt r))
                else
                  let
                    fun findIntPrim (step : int, rng : Random.gen) =
                      let
                        fun mk (i, g, acc) =
                          if i >= nm then (acc, g)
                          else
                            let val (c, g') = Random.int (~3, 3) g in
                              mk (i + 1, g', Nf.eltAdd (absK, acc,
                                Nf.eltMul (absK, fromIntElt (absK, IntInf.fromInt c), Vector.sub (lllVec, i))))
                            end
                        val (cand, rng') = mk (0, rng, Nf.zero absK)
                      in
                        case tryCand cand of
                          SOME res => res
                        | NONE =>
                            if step > 200 then
                              (canonicalizeKPolySign (baseNf, #relPoly r), evalRelT2 (prec, absK, #yElt r))
                            else findIntPrim (step + 1, rng')
                      end
                  in
                    findIntPrim (0, Random.fromSeed 0w4242)
                  end
          val bestFinal =
            if not exactAbs orelse nm > 12 then best0
            else
              let
                val t2Mat = Nf.t2Matrix absK
                val scaleBits = 36
                val scaleFactor = RealBall.fromIntInf (powInf (twoI, scaleBits))
                val gramInt = IntMat.tabulate (nm, nm, fn (i, j) =>
                  let
                    val entry = BallLinAlg.realSub (t2Mat, i, j)
                    val scaled = RealBall.mul prec (entry, scaleFactor)
                  in
                    case RealBall.roundInt scaled of
                      SOME iv => iv
                    | NONE =>
                        if RealBall.isFinite scaled then BigFloat.roundInt (RealBall.mid scaled)
                        else zeroI
                  end)
                val (_, bestT2) = best0
                val boundInt =
                  let
                    val upper = RealBall.upper prec (RealBall.mul prec (bestT2, scaleFactor))
                    val bInt = RealBall.ceil (RealBall.fromBigFloat upper)
                  in
                    IntInf.+ (Option.getOpt (bInt, IntInf.fromInt 1000000000),
                              IntInf.fromInt (nm * nm * 4))
                  end
                val minimRes = Lattice.qfMinim {gram = gramInt, boundOpt = SOME boundInt,
                                                maxVecsOpt = SOME 5000}
              in
                List.foldl (fn (v, acc) =>
                  let val alpha = Nf.fromCoords (Vector.map Rational.fromIntInf v) in
                    case tryCand alpha of
                      NONE => acc
                    | SOME c => better (c, acc)
                  end) best0 (#vectors minimRes)
              end
        in
          #1 bestFinal
        end
    end

  fun polRedBest (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    polRedBestOrAbs (baseNf, relPoly, false)

  fun polRedAbs (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly) : Nf.elt PolyCtx.poly =
    polRedBestOrAbs (baseNf, relPoly, true)

  fun kummer (baseBnf : Bnf.t, modl : Ideal.modulus, normSubgroup : AbelianGroup.subgroup)
        : Nf.elt PolyCtx.poly =
    let
      val k = Bnf.nf baseBnf
      val (r1K, _) = Nf.sign k
      val (fIdl, archMask) = modl
      val () = checkIdlField ("Rnf.kummer", k, fIdl)
      val () =
        if Vector.length archMask <> r1K then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.kummer",
            "modulus archimedean mask length must equal r1")
        else ()
      val rc = initRayCtx (baseBnf, modl)
      val cyc = #cyc rc
      val tRank = List.length cyc
      val () =
        if Vector.length (#hnfRows normSubgroup) <> tRank then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.kummer",
            "norm subgroup dimension does not match ray class group")
        else
          Vector.app (fn row =>
            if Vector.length row <> tRank then
              MathError.raiseError (MathError.DimensionMismatch, "Rnf.kummer",
                "norm subgroup row length does not match ray class group")
            else ()) (#hnfRows normSubgroup)
      val hRowsRaw = Vector.foldr (op ::) [] (#hnfRows normSubgroup)
      val normSub = hnfModDiag (hRowsRaw, cyc)
      val l = subIndex normSub
      val () =
        if IntInf.<= (l, oneI) then
          MathError.raiseError (MathError.Domain, "Rnf.kummer",
            "norm subgroup index must be a prime >= 2")
        else if not (Prime.isPrime l) then
          MathError.raiseError (MathError.NotPrime, "Rnf.kummer",
            "norm subgroup index must be prime")
        else ()
      val hRowsList = Vector.foldr (op ::) [] (#hnfRows normSub)
      val chiVec = leftKernelModPrime (hRowsList, l, tRank)
      fun chiOfIdeal (idl : Ideal.t) : IntInf.int =
        let
          val coords = rayCoords (rc, idl)
          fun dot (i, acc) =
            if i >= tRank then IntInf.mod (acc, l)
            else dot (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (chiVec, i),
                                                      Vector.sub (coords, i))))
        in
          dot (0, zeroI)
        end
      val fNorm = Rational.num (Ideal.norm (k, fIdl))
      val (wK, tuK) = Bnf.torsionUnit baseBnf
      val lInt = IntInf.toInt l
          fun collectSPrimesBase (baseB : Bnf.t, fExtra : Ideal.t) : Nf.prime_ideal list =
            let
              val kb = Bnf.nf baseB
              val fFacs = Ideal.factor (kb, fExtra)
              val lPrs = Ideal.primeDec (kb, l, NONE)
              val {gens = clGens, ...} = Bnf.classGroup baseB
              val clFacs = List.concat (List.map (fn g => Ideal.factor (kb, g)) clGens)
              val allRaw = List.map #1 fFacs @ lPrs @ List.map #1 clFacs
              fun dedup ([], acc) = List.rev acc
                | dedup (pr :: rest, acc) =
                    if List.exists (fn q => samePrime (kb, q, pr)) acc then dedup (rest, acc)
                    else dedup (rest, pr :: acc)
            in
              dedup (allRaw, [])
            end
          fun solveKummerAlpha (kk : Nf.t, zetaL : Nf.elt, gens : Nf.elt list,
                                sPrimes : Nf.prime_ideal list,
                                chiPrime : Nf.prime_ideal -> IntInf.int,
                                badNorm : IntInf.int,
                                primeDecFn : IntInf.int -> Nf.prime_ideal list,
                                maxP : int) : Nf.elt option =
            let
              val nGens = List.length gens
              val gensVec = Vector.fromList gens
              fun prodFromExps (exps : IntInf.int vector) : Nf.elt =
                Vector.foldli (fn (j, ej, acc) =>
                  if ej = zeroI then acc
                  else Nf.eltMul (kk, acc, Nf.eltPow (kk, Vector.sub (gensVec, j), ej)))
                  (Nf.one kk) exps
              fun findAlphaExps (pInt : int, rows : IntInf.int vector list,
                                 rhs : IntInf.int list) : IntInf.int vector option =
                if pInt > maxP then NONE
                else
                  let
                    val p = IntInf.fromInt pInt
                  in
                    if not (Prime.isPrime p) orelse IntInf.rem (badNorm, p) = zeroI orelse
                       IntInf.rem (p, l) <> oneI then
                      findAlphaExps (pInt + 1, rows, rhs)
                    else
                      let
                        val prs = primeDecFn p
                        fun addPr (pr : Nf.prime_ideal, (rs, bs)) =
                          if List.exists (fn q => samePrime (kk, q, pr)) sPrimes then (rs, bs)
                          else
                            let
                              val badGen = Vector.exists (fn g =>
                                Nf.eltVal (kk, g, pr) <> SOME 0) gensVec
                            in
                              if badGen then (rs, bs)
                              else
                                let
                                  val qNorm = powInf (p, #f pr)
                                  val expQ = IntInf.quot (IntInf.- (qNorm, oneI), l)
                                  val mp = Nf.modPrInit (kk, pr)
                                  val zetaPows = Array.tabulate (lInt, fn e =>
                                    Nf.modPr (kk, Nf.eltPowModPr (kk, zetaL, IntInf.fromInt e, mp), mp))
                                  fun dlogZeta (gElt : Nf.elt) : IntInf.int =
                                    let
                                      val gpFF = Nf.modPr (kk, Nf.eltPowModPr (kk, gElt, expQ, mp), mp)
                                      fun scan e =
                                        if e >= lInt then
                                          MathError.raiseError (MathError.Singular, "Rnf.kummer",
                                            "element power failed to match l-th root of unity mod prime")
                                        else if Array.sub (zetaPows, e) = gpFF then IntInf.fromInt e
                                        else scan (e + 1)
                                    in
                                      scan 0
                                    end
                                  val row = Vector.tabulate (nGens, fn j =>
                                    dlogZeta (Vector.sub (gensVec, j)))
                                  val bVal = chiPrime pr
                                in
                                  (row :: rs, bVal :: bs)
                                end
                            end
                        val (rows', rhs') = List.foldl addPr (rows, rhs) prs
                      in
                        if List.length rows' >= nGens + 4 then
                          case solveLinearModPrimeWithKernel (rows', rhs', nGens, l) of
                            NONE => NONE
                          | SOME (sol, ker) =>
                              let
                                val kerAllPowers = List.all (fn kv =>
                                  Option.isSome (Nf.eltIsPower (kk, prodFromExps kv, lInt))) ker
                                val solNonPower =
                                  not (Vector.all (fn x => x = zeroI) sol) andalso
                                  not (Option.isSome (Nf.eltIsPower (kk, prodFromExps sol, lInt)))
                              in
                                if kerAllPowers andalso solNonPower then SOME sol
                                else findAlphaExps (pInt + 1, rows', rhs')
                              end
                        else findAlphaExps (pInt + 1, rows', rhs')
                      end
                  end
            in
              case findAlphaExps (2, [], []) of
                NONE => NONE
              | SOME exps =>
                  let
                    val alpha = prodFromExps exps
                    val alphaIdl = Ideal.hnf (kk, [alpha])
                  in
                    if alphaIdl = Ideal.fromInt (kk, oneI) then SOME alpha
                    else
                      let
                        val nAlpha = Rational.num (Ideal.norm (kk, alphaIdl))
                        val idxK = Nf.index kk
                      in
                        if gcdInf (nAlpha, idxK) <> oneI then SOME alpha
                        else
                          let
                            val facs = Ideal.factor (kk, alphaIdl)
                            val adjPairs = List.mapPartial (fn (pr, v) =>
                              let
                                val q = IntInf.toInt (IntInf.div (IntInf.fromInt v, l))
                              in
                                if q = 0 then NONE else SOME (Ideal.fromPrime (kk, pr), ~q)
                              end) facs
                            val redFac =
                              case adjPairs of
                                [] => Nf.one kk
                              | _ => #2 (Ideal.red (kk, Ideal.factorBack (kk, adjPairs), NONE))
                          in
                            SOME (Nf.eltMul (kk, alpha, Nf.eltPow (kk, redFac, l)))
                          end
                      end
                  end
            end
        in
          if wK mod lInt = 0 then
            let
              val zetaL = Nf.eltPow (k, tuK, IntInf.fromInt (wK div lInt))
              val sPrimes = collectSPrimesBase (baseBnf, fIdl)
              val gens = extractSUnitGens (baseBnf, sPrimes)
              val alpha =
                case solveKummerAlpha (k, zetaL, gens, sPrimes,
                       fn pr => chiOfIdeal (Ideal.fromPrime (k, pr)),
                       IntInf.* (fNorm, l),
                       fn p => Ideal.primeDec (k, p, NONE), 10000) of
                  SOME a => a
                | NONE => MathError.raiseError (MathError.Budget, "Rnf.kummer",
                            "failed to solve Kummer generator within prime bound")
            in
              Vector.tabulate (lInt + 1, fn i =>
                if i = 0 then negElt (k, alpha)
                else if i = lInt then Nf.one k
                else Nf.zero k)
            end
          else
            (* Hecke-Kummer descent from K(zeta_l) down to K *)
            let
              val phiL = Vector.tabulate (lInt, fn _ => Nf.one k)
              val (_, facs) = Nf.factorPoly (k, phiL)
              val pCyc = #1 (List.hd facs)
              val d = PolyCtx.degree pCyc
              val rCyc = init (k, pCyc)
              val kPrime = absNf rCyc
              val gTau =
                let
                  fun isPrimRoot g0 =
                    let
                      val {factors, ...} = FactorInt.factorInt (IntInf.- (l, oneI))
                    in
                      List.all (fn (q, _) =>
                        modPowInf (g0, IntInf.quot (IntInf.- (l, oneI), q), l) <> oneI) factors
                    end
                  fun findG0 g0 =
                    if isPrimRoot g0 then g0 else findG0 (IntInf.+ (g0, oneI))
                  val g0 = findG0 twoI
                in
                  modPowInf (g0, IntInf.quot (IntInf.- (l, oneI), IntInf.fromInt d), l)
                end
              val gTauInv = invMod (gTau, l)
              val zetaInKPrime = eltRelToAbs (rCyc, algToBasis (rCyc, Vector.fromList [Nf.zero k, Nf.one k]))
              val fPrimeIdl = idealRelToAbs (rCyc, idealUp (rCyc, fIdl))
              val fPrimeNorm = Rational.num (Ideal.norm (kPrime, fPrimeIdl))
              fun tauOnKPrime (x : Nf.elt) : Nf.elt =
                let
                  val xRel = eltAbsToRel (rCyc, x)
                  val xPoly = basisToAlg (rCyc, xRel)
                  val dX = PolyCtx.degree xPoly
                  val zPowG = Nf.eltPow (kPrime, zetaInKPrime, gTau)
                  val thPrime = #thetaElt rCyc
                  fun horner (i, acc) =
                    if i < 0 then acc
                    else
                      let val ci = embedKToL (k, kPrime, thPrime, Vector.sub (xPoly, i)) in
                        horner (i - 1, Nf.eltAdd (kPrime, Nf.eltMul (kPrime, acc, zPowG), ci))
                      end
                in
                  if dX < 0 then Nf.zero kPrime else horner (dX, Nf.zero kPrime)
                end
              (* Project element into the tau-eigenspace: prod_{j=0}^{d-1} tau^j(x)^{gTau^{-j} mod l} *)
              fun projectEigen (x : Nf.elt) : Nf.elt =
                let
                  fun loop (j, curX, curExp, acc) =
                    if j >= d then acc
                    else
                      let
                        val nextAcc =
                          if curExp = zeroI then acc
                          else Nf.eltMul (kPrime, acc, Nf.eltPow (kPrime, curX, curExp))
                        val nextExp = IntInf.mod (IntInf.* (curExp, gTauInv), l)
                      in
                        loop (j + 1, tauOnKPrime curX, nextExp, nextAcc)
                      end
                in
                  loop (0, x, oneI, Nf.one kPrime)
                end
              val idxKp = Nf.index kPrime
              fun safePrimeDecKp (p : IntInf.int) : Nf.prime_ideal list =
                if IntInf.rem (idxKp, p) <> zeroI then Ideal.primeDec (kPrime, p, NONE)
                else
                  (* Factor p in K, then factor pCyc mod pr over K *)
                  let
                    val prsK = Ideal.primeDec (k, p, NONE)
                    val okKp = Ideal.fromInt (kPrime, oneI)
                    fun buildFromPr (pr : Nf.prime_ideal) : Nf.prime_ideal list =
                      let
                        val prUp = idealRelToAbs (rCyc, idealUp (rCyc, Ideal.fromPrime (k, pr)))
                        val facsMod =
                          if p = l then
                            [(Vector.fromList [negElt (k, Nf.one k), Nf.one k], lInt - 1)]
                          else Nf.factorPolyMod (k, pCyc, pr)
                      in
                        List.mapPartial (fn (fi, _) =>
                          let
                            val fiZeta = eltRelToAbs (rCyc, algToBasis (rCyc, fi))
                            val prI = Ideal.add (kPrime, prUp, Ideal.hnf (kPrime, [fiZeta]))
                          in
                            if prI = okKp then NONE
                            else Ideal.isMaximal (kPrime, prI)
                          end) facsMod
                      end
                  in
                    List.concat (List.map buildFromPr prsK)
                  end
              (* Collect units and S'-units of K' via Ideal.red and base Bnf *)
              val (r1P, r2P) = Nf.sign kPrime
              val okKp = Ideal.fromInt (kPrime, oneI)
              val rawUnits =
                let
                  val acc = ref [zetaInKPrime]
                  val () = List.app (fn u =>
                    acc := embedKToL (k, kPrime, #thetaElt rCyc, u) :: (!acc)) (Bnf.fundUnits baseBnf)
                  fun tryW w =
                    let val (redI, gm) = Ideal.red (kPrime, okKp, w) in
                      if redI = okKp then acc := gm :: (!acc) else ()
                    end
                  fun placeLoop t =
                    if t >= r1P + r2P then ()
                    else
                      let
                        val wPos = Vector.tabulate (r1P + r2P, fn i =>
                          if i = t then RealBall.fromRealExact 4.0 else RealBall.zero)
                        val wNeg = Vector.tabulate (r1P + r2P, fn i =>
                          if i = t then RealBall.fromRealExact ~4.0 else RealBall.zero)
                      in
                        tryW (SOME wPos);
                        tryW (SOME wNeg);
                        placeLoop (t + 1)
                      end
                  fun randLoop (step, rng) =
                    if step >= 12 then ()
                    else
                      let
                        fun mkW (i, g, ws) =
                          if i >= r1P + r2P then (Vector.fromList (List.rev ws), g)
                          else
                            let val (v, g') = Random.int (~4, 4) g in
                              mkW (i + 1, g', RealBall.fromRealExact (Real.fromInt v * 0.8) :: ws)
                            end
                        val (wv, rng') = mkW (0, rng, [])
                      in
                        tryW (SOME wv);
                        randLoop (step + 1, rng')
                      end
                in
                  tryW NONE;
                  placeLoop 0;
                  randLoop (0, Random.fromSeed 0w31415);
                  !acc
                end
              (* Collect S'-primes and Cl(K')[l] elements from primes dividing f_mod * l and small primes *)
              val sBasePrimes =
                let
                  val fFacs = List.map #1 (Ideal.factor (k, fIdl))
                  val lPrs = Ideal.primeDec (k, l, NONE)
                  val {gens = clGens, ...} = Bnf.classGroup baseBnf
                  val clFacs = List.concat (List.map (fn g => List.map #1 (Ideal.factor (k, g))) clGens)
                  fun dedup ([], acc) = List.rev acc
                    | dedup (pr :: rest, acc) =
                        if List.exists (fn q => samePrime (k, q, pr)) acc then dedup (rest, acc)
                        else dedup (rest, pr :: acc)
                in
                  dedup (fFacs @ lPrs @ clFacs, [])
                end
              val sRatPrimes =
                let
                  fun addU (p, acc) = if List.exists (fn q => q = p) acc then acc else p :: acc
                  val fromS = List.foldl (fn (pr, acc) => addU (#p pr, acc)) [] sBasePrimes
                in
                  List.foldl addU fromS (List.map IntInf.fromInt [2, 3, 5, 7, 11])
                end
              val sPrimesPrime = List.concat (List.map safePrimeDecKp sRatPrimes)
              val sExtraElts =
                let
                  val acc = ref []
                  val seenReds : (Ideal.t * Nf.elt) list ref = ref []
                  fun recordIdl idl =
                    let val (rIdl, gm) = Ideal.red (kPrime, idl, NONE) in
                      if rIdl = okKp then acc := gm :: (!acc)
                      else
                        case List.find (fn (ri, _) => ri = rIdl) (!seenReds) of
                          SOME (_, gm2) => acc := Nf.eltDiv (kPrime, gm, gm2) :: (!acc)
                        | NONE => seenReds := (rIdl, gm) :: (!seenReds)
                    end
                  val () = List.app (fn pr =>
                    let val prIdl = Ideal.fromPrime (kPrime, pr) in
                      recordIdl (Ideal.pow (kPrime, prIdl, l));
                      recordIdl prIdl
                    end) sPrimesPrime
                  (* Also lift S_base-units from K *)
                  val suBase = extractSUnitGens (baseBnf, sBasePrimes)
                  val () = List.app (fn u =>
                    acc := embedKToL (k, kPrime, #thetaElt rCyc, u) :: (!acc)) suBase
                in
                  !acc
                end
              fun projectDedup (xs : Nf.elt list) : Nf.elt list =
                let
                  val projected = List.map projectEigen xs
                  fun dedup ([], acc) = List.rev acc
                    | dedup (x :: rest, acc) =
                        if isZeroElt x orelse Option.isSome (Nf.eltIsPower (kPrime, x, lInt)) orelse
                           List.exists (fn y => y = x) acc then dedup (rest, acc)
                        else dedup (rest, x :: acc)
                in
                  dedup (projected, [])
                end
              val eigGens = projectDedup (rawUnits @ sExtraElts)
              fun chiPrimeFn (prPrime : Nf.prime_ideal) : IntInf.int =
                let
                  val prDown = idealDown (rCyc, idealAbsToRel (rCyc, Ideal.fromPrime (kPrime, prPrime)))
                in
                  chiOfIdeal prDown
                end
              val badNormPrime = IntInf.* (IntInf.* (fNorm, fPrimeNorm), l)
              val alphaPrime =
                case solveKummerAlpha (kPrime, zetaInKPrime, eigGens, sPrimesPrime,
                       chiPrimeFn, badNormPrime, safePrimeDecKp, 4000) of
                  SOME a => a
                | NONE =>
                    let
                      val bnfPrime = Bnf.init {poly = Nf.pol kPrime, prec = 128, tech = NONE}
                      val sPrimesExact =
                        let
                          val exactBase = collectSPrimesBase (bnfPrime, fPrimeIdl)
                          fun merge ([], acc) = List.rev acc
                            | merge (pr :: rest, acc) =
                                if List.exists (fn q => samePrime (kPrime, q, pr)) acc then
                                  merge (rest, acc)
                                else merge (rest, pr :: acc)
                        in
                          merge (sPrimesPrime @ exactBase, [])
                        end
                      val exactGens = projectDedup (extractSUnitGens (bnfPrime, sPrimesExact))
                    in
                      case solveKummerAlpha (kPrime, zetaInKPrime, exactGens, sPrimesExact,
                             chiPrimeFn, badNormPrime, safePrimeDecKp, 10000) of
                        SOME a => a
                      | NONE => MathError.raiseError (MathError.Budget, "Rnf.kummer",
                                  "failed to solve Kummer descent generator within prime bound")
                    end
              (* Compute gamma in K'^* such that tau(alphaPrime) = alphaPrime^gTau * gamma^l *)
              val alphaPowG = Nf.eltPow (kPrime, alphaPrime, gTau)
              val ratio = Nf.eltDiv (kPrime, tauOnKPrime alphaPrime, alphaPowG)
              val gamma0 =
                case Nf.eltIsPower (kPrime, ratio, lInt) of
                  SOME gm => gm
                | NONE => MathError.raiseError (MathError.Singular, "Rnf.kummer",
                            "failed to extract l-th root in Galois descent")
              (* Work in M = K'[y]/(y^l - alphaPrime) as length-l vectors over K' *)
              val gTauInt = IntInf.toInt gTau
              fun mulM (a : Nf.elt vector, b : Nf.elt vector) : Nf.elt vector =
                let
                  val arr = Array.array (lInt, Nf.zero kPrime)
                  fun loopI i =
                    if i >= lInt then ()
                    else
                      let val ai = Vector.sub (a, i) in
                        if not (isZeroElt ai) then
                          let
                            fun loopJ j =
                              if j >= lInt then ()
                              else
                                let
                                  val bj = Vector.sub (b, j)
                                  val s = i + j
                                  val (idx, prod) =
                                    if s < lInt then (s, Nf.eltMul (kPrime, ai, bj))
                                    else (s - lInt, Nf.eltMul (kPrime, alphaPrime, Nf.eltMul (kPrime, ai, bj)))
                                in
                                  Array.update (arr, idx, Nf.eltAdd (kPrime, Array.sub (arr, idx), prod));
                                  loopJ (j + 1)
                                end
                          in
                            loopJ 0
                          end
                        else ();
                        loopI (i + 1)
                      end
                in
                  loopI 0;
                  Array.vector arr
                end
              fun powM (a : Nf.elt vector, e : int) : Nf.elt vector =
                let
                  val idM = Vector.tabulate (lInt, fn i => if i = 0 then Nf.one kPrime else Nf.zero kPrime)
                  fun go (b, kExp, acc) =
                    if kExp <= 0 then acc
                    else
                      let val acc' = if kExp mod 2 = 1 then mulM (acc, b) else acc in
                        if kExp = 1 then acc' else go (mulM (b, b), kExp div 2, acc')
                      end
                in
                  go (a, e, idM)
                end
              val yVec = Vector.tabulate (lInt, fn i => if i = 1 then Nf.one kPrime else Nf.zero kPrime)
              fun makeTauTilde (gamma : Nf.elt) : Nf.elt vector -> Nf.elt vector =
                let
                  val gYg = Vector.tabulate (lInt, fn i =>
                    if i = gTauInt then gamma else Nf.zero kPrime)
                  val imgPows = Vector.tabulate (lInt, fn i => powM (gYg, i))
                in
                  fn v =>
                    let
                      val acc = Array.array (lInt, Nf.zero kPrime)
                      fun loopI i =
                        if i >= lInt then ()
                        else
                          let
                            val tVi = tauOnKPrime (Vector.sub (v, i))
                            val pVec = Vector.sub (imgPows, i)
                            fun loopJ j =
                              if j >= lInt then ()
                              else
                                (Array.update (acc, j,
                                   Nf.eltAdd (kPrime, Array.sub (acc, j),
                                     Nf.eltMul (kPrime, tVi, Vector.sub (pVec, j))));
                                 loopJ (j + 1))
                          in
                            if not (isZeroElt tVi) then loopJ 0 else ();
                            loopI (i + 1)
                          end
                    in
                      loopI 0;
                      Array.vector acc
                    end
                end
              fun applyPow (f : Nf.elt vector -> Nf.elt vector, cnt : int, x : Nf.elt vector) =
                if cnt <= 0 then x else applyPow (f, cnt - 1, f x)
              (* Adjust gamma by zeta_l^v so tauTilde^d(y) = y *)
              val gammaFixed =
                let
                  fun tryV v =
                    if v >= lInt then gamma0
                    else
                      let
                        val candG = Nf.eltMul (kPrime, gamma0,
                                      Nf.eltPow (kPrime, zetaInKPrime, IntInf.fromInt v))
                        val tt = makeTauTilde candG
                      in
                        if applyPow (tt, d, yVec) = yVec then candG
                        else tryV (v + 1)
                      end
                in
                  tryV 0
                end
              val tauTilde = makeTauTilde gammaFixed
              fun traceToL (seed : Nf.elt vector) : Nf.elt vector =
                let
                  fun loop (j, cur, acc) =
                    if j >= d then acc
                    else
                      let
                        val nextCur = tauTilde cur
                        val nextAcc = Vector.tabulate (lInt, fn i =>
                          Nf.eltAdd (kPrime, Vector.sub (acc, i), Vector.sub (cur, i)))
                      in
                        loop (j + 1, nextCur, nextAcc)
                      end
                in
                  loop (0, seed, Vector.tabulate (lInt, fn _ => Nf.zero kPrime))
                end
              val kpFctx = Nf.fieldCtx kPrime
              fun trySeed cExp =
                let
                  val zc = Nf.eltPow (kPrime, zetaInKPrime, IntInf.fromInt cExp)
                  val seed = Vector.tabulate (lInt, fn i => if i = 1 then zc else Nf.zero kPrime)
                  val eta = traceToL seed
                  val mulMat = Vector.tabulate (lInt, fn i =>
                    Vector.tabulate (lInt, fn j =>
                      let
                        val ej = Vector.tabulate (lInt, fn idx =>
                          if idx = j then Nf.one kPrime else Nf.zero kPrime)
                        val prod = mulM (eta, ej)
                      in
                        Vector.sub (prod, i)
                      end))
                  val cp = MatCtx.charPoly kpFctx mulMat
                  val cpDown = Vector.map (fn coeff =>
                    case eltDown (rCyc, eltAbsToRel (rCyc, coeff)) of
                      SOME ck => ck
                    | NONE => MathError.raiseError (MathError.Singular, "Rnf.kummer",
                                "descended polynomial coefficient did not descend to base field")) cp
                  val kFctx = Nf.fieldCtx k
                  val g = PolyCtx.gcd kFctx (cpDown, PolyCtx.deriv (#ring kFctx) cpDown)
                in
                  if PolyCtx.degree g = 0 then polRedBest (k, cpDown)
                  else if cExp + 1 < lInt then trySeed (cExp + 1)
                  else polRedBest (k, cpDown)
                end
            in
              trySeed 0
            end
    end

  (* ---- Relative norm equations: isNormInit, isNorm ---- *)

  fun isNormInit (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly, prove : bool) : norm_ctx =
    let
      val r = init (baseNf, relPoly)
      val absK = #absNf r
      val bnfK0 = Bnf.init {poly = Nf.pol baseNf, prec = 128, tech = NONE}
      val bnfL0 = Bnf.init {poly = Nf.pol absK, prec = 128, tech = NONE}
      val bnfK = if prove then Bnf.certify bnfK0 else bnfK0
      val bnfL = if prove then Bnf.certify bnfL0 else bnfL0
      val dFacs = FactorInt.factorInt (IntInf.abs (Nf.fieldDisc absK))
      val dPrimes = List.map #1 (#factors dFacs)
      val {gens = clGensL, ...} = Bnf.classGroup bnfL
      val clPrimesL = List.concat (List.map (fn g =>
        List.map (fn (pr, _) => #p pr) (Ideal.factor (absK, g))) clGensL)
      val galTest =
        let
          val m = #degRel r
        in
          List.length (kAutomorphisms r) = m
        end
      val extraSmall = if galTest andalso not prove then [] else [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31]
      fun addUnique (p : IntInf.int, acc : IntInf.int list) : IntInf.int list =
        if List.exists (fn q => q = p) acc then acc else p :: acc
      val basePrimes = List.rev (List.foldl addUnique []
        (dPrimes @ clPrimesL @ List.map IntInf.fromInt extraSmall))
    in
      {
        rnf = r,
        prove = prove,
        isGalois = galTest,
        bnfK = bnfK,
        bnfL = bnfL,
        basePrimes = basePrimes
      }
    end

  fun isNorm (ctx : norm_ctx, x : Nf.elt) : rel_elt * Nf.elt =
    let
      val r = #rnf ctx
      val k = #baseNf r
      val absK = #absNf r
      val () =
        if Vector.length (Nf.toCoords x) <> #degK r then
          MathError.raiseError (MathError.DimensionMismatch, "Rnf.isNorm",
            "element degree does not match base field")
        else ()
    in
      if isZeroElt x then (eltUp (r, Nf.zero k), Nf.one k)
      else if x = Nf.one k then (eltUp (r, Nf.one k), Nf.one k)
      else if #degRel r = 1 then (eltUp (r, x), Nf.one k)
      else
        let
          val xIdl = Ideal.hnf (k, [x])
          val (xNumIdl, xDenIdl) = Ideal.numDen (k, xIdl)
          val {factors = xNumFacs, ...} = FactorInt.factorInt (Rational.num (Ideal.norm (k, xNumIdl)))
          val {factors = xDenFacs, ...} = FactorInt.factorInt (Rational.num (Ideal.norm (k, xDenIdl)))
          fun addUnique (p : IntInf.int, acc : IntInf.int list) : IntInf.int list =
            if List.exists (fn q => q = p) acc then acc else p :: acc
          val allPrimes = List.rev (List.foldl addUnique []
            (#basePrimes ctx @ List.map #1 xNumFacs @ List.map #1 xDenFacs))
          val sK = List.concat (List.map (fn p => Ideal.primeDec (k, p, NONE)) allPrimes)
          val sL = List.concat (List.map (fn p => Ideal.primeDec (absK, p, NONE)) allPrimes)
          val bnfK = #bnfK ctx
          val bnfL = #bnfL ctx
          val suK = Bnf.sUnits (bnfK, sK)
          val (wK, _) = Bnf.torsionUnit bnfK
          val fusK = Bnf.fundUnits bnfK
          val gensK = extractSUnitGens (bnfK, sK)
          val gensL = extractSUnitGens (bnfL, sL)
          val nK = List.length gensK
          val nL = List.length gensL
          val tuIdxK = List.length fusK
          fun coordsInK (elt : Nf.elt) : IntInf.int list =
            case Bnf.isSUnit (bnfK, suK, elt) of
              SOME cs => cs
            | NONE => MathError.raiseError (MathError.Singular, "Rnf.isNorm",
                        "element failed to decompose in S_K-unit basis")
          val targetVec = Vector.fromList (coordsInK x)
          val normColsL = Vector.fromList (List.map (fn v =>
            let
              val vRel = eltAbsToRel (r, v)
              val nv = eltNorm (r, vRel)
            in
              Vector.fromList (coordsInK nv)
            end) gensL)
          val gensLVec = Vector.fromList gensL
          val totalCols = nL + 1
          val normMat = IntMat.tabulate (nK, totalCols, fn (row, col) =>
            if col < nL then Vector.sub (Vector.sub (normColsL, col), row)
            else if row = tuIdxK then IntInf.fromInt wK
            else zeroI)
          fun evalFromExps (eVec : IntInf.int vector) : Nf.elt =
            let
              fun go (j, acc) =
                if j >= nL then acc
                else
                  let val ej = Vector.sub (eVec, j) in
                    if ej = zeroI then go (j + 1, acc)
                    else go (j + 1, Nf.eltMul (absK, acc, Nf.eltPow (absK, Vector.sub (gensLVec, j), ej)))
                  end
            in
              go (0, Nf.one absK)
            end
        in
          case solveIntSystem (normMat, targetVec) of
            SOME eVec =>
              let val yAbs = evalFromExps eVec in
                (eltAbsToRel (r, yAbs), Nf.one k)
              end
          | NONE =>
              (* Reduce target modulo HNF of normMat to isolate minimal obstruction *)
              let
                val h = IntMat.colHnf normMat
                val rH = IntMat.rows h
                val cH = IntMat.cols h
                val remArr = Array.tabulate (nK, fn i => Vector.sub (targetVec, i))
                fun reduceCols j =
                  if j < 0 then ()
                  else
                    let
                      fun findPivot i =
                        if i < 0 then ~1
                        else if IntMat.sub (h, i, j) <> zeroI then i
                        else findPivot (i - 1)
                      val piv = findPivot (rH - 1)
                    in
                      if piv >= 0 then
                        let
                          val d = IntMat.sub (h, piv, j)
                          val cur = Array.sub (remArr, piv)
                          val q = IntInf.quot (cur, d)
                        in
                          if q <> zeroI then
                            let
                              fun subR i =
                                if i > piv then ()
                                else (Array.update (remArr, i,
                                        IntInf.- (Array.sub (remArr, i),
                                          IntInf.* (q, IntMat.sub (h, i, j))));
                                      subR (i + 1))
                            in
                              subR 0
                            end
                          else ()
                        end
                      else ();
                      reduceCols (j - 1)
                    end
                val () = reduceCols (cH - 1)
                val adjTarget = Vector.tabulate (nK, fn i =>
                  IntInf.- (Vector.sub (targetVec, i), Array.sub (remArr, i)))
                val yAbs =
                  case solveIntSystem (normMat, adjTarget) of
                    SOME eVec => evalFromExps eVec
                  | NONE => Nf.one absK
                val yRel = eltAbsToRel (r, yAbs)
                val obs = Nf.eltDiv (k, x, eltNorm (r, yRel))
              in
                (yRel, obs)
              end
        end
    end

  (* ---- Relative LLL ---- *)

  fun lllGram (baseNf : Nf.t, relPoly : Nf.elt PolyCtx.poly, gram : BallLinAlg.real_mat)
        : pseudo_mat =
    let
      val r = init (baseNf, relPoly)
      val m = #degRel r
      val n = #degK r
      val gRows = BallLinAlg.realRows gram
      val gCols = BallLinAlg.realCols gram
      val () =
        if (gRows = m andalso gCols = m) orelse (gRows = m * n andalso gCols = m * n) then ()
        else MathError.raiseError (MathError.DimensionMismatch, "Rnf.lllGram",
               "Gram matrix dimensions must be m x m or (m*degK) x (m*degK)")
      val pb = #pseudoBasis r
      val prec = 128
      val colVecs = Array.tabulate (m, fn j =>
        Array.tabulate (m, fn i => Vector.sub (Vector.sub (#mat pb, i), j)))
      val colIdls = Array.tabulate (m, fn j => Vector.sub (#ideals pb, j))
      (* Step 1: LLL-reduce each coefficient ideal via Ideal.red *)
      fun reduceIdeals j =
        if j >= m then ()
        else
          let
            val idj = Array.sub (colIdls, j)
            val (redIdl, fac) = Ideal.red (baseNf, idj, NONE)
            val invFac = Nf.eltDiv (baseNf, Nf.one baseNf, fac)
            val v = Array.sub (colVecs, j)
            fun scaleRow i =
              if i >= m then ()
              else (Array.update (v, i, Nf.eltMul (baseNf, Array.sub (v, i), invFac));
                    scaleRow (i + 1))
          in
            scaleRow 0;
            Array.update (colIdls, j, redIdl);
            reduceIdeals (j + 1)
          end
      val () = reduceIdeals 0
      val t2K = Nf.t2Matrix baseNf
      fun colToRealVec (j : int) : RealBall.t vector =
        let
          val v = Array.sub (colVecs, j)
        in
          if gRows = m then
            (* Map each K-entry via first embedding (or real-norm proxy) *)
            let
              val rts = Nf.roots baseNf
              val r0 = Vector.sub (rts, 0)
              val zk = Nf.zk baseNf
              fun evalRatPoly (p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
                let
                  val d = RatPoly.degree p
                  fun horner (i, acc) =
                    if i < 0 then acc
                    else horner (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z),
                           ComplexBall.fromRational prec (RatPoly.coeff (p, i))))
                in
                  if d < 0 then ComplexBall.zero else horner (d, ComplexBall.zero)
                end
            in
              Vector.tabulate (m, fn i =>
                let
                  val coords = Nf.toCoords (Array.sub (v, i))
                  fun sumTerms (l, acc) =
                    if l >= n then acc
                    else
                      let
                        val cl = RealBall.fromRational prec (Vector.sub (coords, l))
                        val wVal = ComplexBall.re (evalRatPoly (Vector.sub (zk, l), r0))
                      in
                        sumTerms (l + 1, RealBall.add prec (acc, RealBall.mul prec (cl, wVal)))
                      end
                in
                  sumTerms (0, RealBall.zero)
                end)
            end
          else
            (* Full m * n vector of Z_K-basis coordinates *)
            Vector.tabulate (m * n, fn idx =>
              let
                val i = idx div n
                val l = idx mod n
                val q = Vector.sub (Nf.toCoords (Array.sub (v, i)), l)
              in
                RealBall.fromRational prec q
              end)
        end
      val _ = t2K
      fun innerProd (v1 : RealBall.t vector, v2 : RealBall.t vector) : RealBall.t =
        let
          val dim = Vector.length v1
          fun loopI (i, acc) =
            if i >= dim then acc
            else
              let
                val v1i = Vector.sub (v1, i)
                fun loopJ (j, rowAcc) =
                  if j >= dim then rowAcc
                  else
                    loopJ (j + 1, RealBall.add prec (rowAcc,
                      RealBall.mul prec (BallLinAlg.realSub (gram, i, j), Vector.sub (v2, j))))
              in
                loopI (i + 1, RealBall.add prec (acc, RealBall.mul prec (v1i, loopJ (0, RealBall.zero))))
              end
        in
          loopI (0, RealBall.zero)
        end
      fun computeGso () : RealBall.t vector vector * RealBall.t vector =
        let
          val bStars = Array.tabulate (m, fn j => colToRealVec j)
          val mus = Array.tabulate (m, fn _ => Array.array (m, RealBall.zero))
          val bNorms = Array.array (m, RealBall.zero)
          fun step kIdx =
            if kIdx >= m then ()
            else
              let
                val cur = Array.sub (bStars, kIdx)
                val dim = Vector.length cur
                val curArr = Array.tabulate (dim, fn idx => Vector.sub (cur, idx))
                fun proj j =
                  if j >= kIdx then ()
                  else
                    let
                      val bj = Array.sub (bStars, j)
                      val normJ = Array.sub (bNorms, j)
                      val mu =
                        if RealBall.containsZero normJ then RealBall.zero
                        else RealBall.divide prec (innerProd (colToRealVec kIdx, bj), normJ)
                      val () = Array.update (Array.sub (mus, kIdx), j, mu)
                      fun subIdx idx =
                        if idx >= dim then ()
                        else
                          (Array.update (curArr, idx,
                             RealBall.sub prec (Array.sub (curArr, idx),
                               RealBall.mul prec (mu, Vector.sub (bj, idx))));
                           subIdx (idx + 1))
                    in
                      subIdx 0;
                      proj (j + 1)
                    end
                val () = proj 0
                val starVec = Array.vector curArr
              in
                Array.update (bStars, kIdx, starVec);
                Array.update (bNorms, kIdx, innerProd (starVec, starVec));
                step (kIdx + 1)
              end
        in
          step 0;
          (Vector.tabulate (m, fn i => Vector.tabulate (m, fn j => Array.sub (Array.sub (mus, i), j))),
           Array.vector bNorms)
        end
      fun approxIdealElt (mu : RealBall.t, idl : Ideal.t) : Nf.elt =
        let
          val (hM, den) = Ideal.toMatrix idl
          val muRat =
            case RealBall.roundInt (RealBall.mul prec (mu, RealBall.fromIntInf den)) of
              SOME iv => Rational.make (iv, den)
            | NONE =>
                if RealBall.isFinite mu then
                  Rational.make (BigFloat.roundInt (RealBall.mid (RealBall.mul prec (mu, RealBall.fromIntInf den))), den)
                else Rational.zero
          val muK = fromRationalElt (baseNf, muRat)
          val muScaled = if den = oneI then muK else Nf.eltMul (baseNf, muK, fromIntElt (baseNf, den))
          val remScaled = Nf.eltReduce (baseNf, muScaled, hM)
          val remK = if den = oneI then remScaled else Nf.eltDiv (baseNf, remScaled, fromIntElt (baseNf, den))
        in
          Nf.eltSub (baseNf, muK, remK)
        end
      val delta = RealBall.fromRational prec (Rational.make (IntInf.fromInt 3, IntInf.fromInt 4))
      fun lllLoop (kIdx : int, swaps : int) : unit =
        if kIdx >= m orelse swaps > 4 * m * m then ()
        else
          let
            fun sizeRed j =
              if j < 0 then ()
              else
                let
                  val (mus, _) = computeGso ()
                  val muKJ = Vector.sub (Vector.sub (mus, kIdx), j)
                  val mIdl = Ideal.divI (baseNf, Array.sub (colIdls, j), Array.sub (colIdls, kIdx))
                  val q = approxIdealElt (muKJ, mIdl)
                in
                  if not (isZeroElt q) then
                    let
                      val vk = Array.sub (colVecs, kIdx)
                      val vj = Array.sub (colVecs, j)
                      fun subR i =
                        if i >= m then ()
                        else
                          (Array.update (vk, i,
                             Nf.eltSub (baseNf, Array.sub (vk, i),
                               Nf.eltMul (baseNf, q, Array.sub (vj, i))));
                           subR (i + 1))
                    in
                      subR 0
                    end
                  else ();
                  sizeRed (j - 1)
                end
            val () = sizeRed (kIdx - 1)
            val (mus2, bNorms2) = computeGso ()
            val muK = Vector.sub (Vector.sub (mus2, kIdx), kIdx - 1)
            val bK = Vector.sub (bNorms2, kIdx)
            val bPrev = Vector.sub (bNorms2, kIdx - 1)
            val lhs = RealBall.add prec (bK, RealBall.mul prec (RealBall.sqr prec muK, bPrev))
            val rhs = RealBall.mul prec (delta, bPrev)
          in
            if RealBall.provablyLt (lhs, rhs) then
              let
                val tmpV = Array.sub (colVecs, kIdx)
                val tmpI = Array.sub (colIdls, kIdx)
              in
                Array.update (colVecs, kIdx, Array.sub (colVecs, kIdx - 1));
                Array.update (colVecs, kIdx - 1, tmpV);
                Array.update (colIdls, kIdx, Array.sub (colIdls, kIdx - 1));
                Array.update (colIdls, kIdx - 1, tmpI);
                lllLoop (Int.max (1, kIdx - 1), swaps + 1)
              end
            else
              lllLoop (kIdx + 1, swaps)
          end
      val () = if m > 1 then lllLoop (1, 0) else ()
    in
      {
        mat = Vector.tabulate (m, fn i =>
          Vector.tabulate (m, fn j => Array.sub (Array.sub (colVecs, j), i))),
        ideals = Array.vector colIdls
      }
    end
end
