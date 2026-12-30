(* Global function field class field theory: ray divisor class groups
   `Cl_m(F)` modulo effective modulus `m`, norm groups, conductors, Artin
   reciprocity, cyclic Kummer and Artin-Schreier extensions, and explicit
   abelian extensions of global function fields.

   Implements: FUN_CFT *)

structure FunCft :> FUN_CFT =
struct
  structure C = FunFieldCoreInternal
  structure F = AlgFunField
  structure O = FunOrder
  structure P = Places
  structure D = Divisor
  structure RR = RiemannRoch
  structure CG = FunClassGroup
  structure WR = WittRing
  structure DM = DrinfeldMod

  type 'a ray_class_group = {
    field : 'a F.field,
    modulus : 'a D.divisor,
    group : AbelianGroup.t,
    finitePart : AbelianGroup.t,
    fromDivisor : ('a D.divisor, AbelianGroup.elt) MathMap.hom,
    toDivisor : (AbelianGroup.elt, 'a D.divisor) MathMap.hom
  }

  type 'a abelian_ext = {
    baseField : 'a F.field,
    modulus : 'a D.divisor,
    conductor : 'a D.divisor,
    galoisGroup : AbelianGroup.t,
    degree : int,
    exactConstDeg : int,
    genus : int,
    artinMap : ('a D.divisor, AbelianGroup.elt) MathMap.hom
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  fun requireGlobalSeparable (oper : string, fld : 'a F.field) : 'a RingCtx.finite_field_ctx =
    if not (F.isSeparable fld) then
      MathError.raiseError (MathError.Unsupported, oper,
        "class field theory requires a separable function field")
    else
      case F.finiteFieldOpt fld of
        SOME ffCtx => ffCtx
      | NONE =>
          MathError.raiseError (MathError.Unsupported, oper,
            "class field theory requires a global function field over F_q")

  fun enumBaseElems (ffCtx : 'a RingCtx.finite_field_ctx) : 'a vector =
    let
      val r = #ring (#field ffCtx)
      val p = #prime ffCtx
      val degExt = #degree ffCtx
      val q = #order ffCtx
      val gGen = #primRoot ffCtx
      val gBasis = Vector.tabulate (degExt, fn i => RingCtx.pow r (gGen, IntInf.fromInt i))
      fun decode (idx : IntInf.int) : 'a =
        let
          fun loop (i, rem, acc) =
            if i >= degExt orelse rem = zeroI then acc
            else
              let
                val (qNext, digit) = IntInf.quotRem (rem, p)
                val term = #mul r (#fromInt r digit, Vector.sub (gBasis, i))
              in
                loop (i + 1, qNext, #add r (acc, term))
              end
        in
          loop (0, idx, #zero r)
        end
    in
      Vector.tabulate (IntInf.toInt q, fn i => decode (IntInf.fromInt i))
    end

  (* Build F_p-basis and coordinate decomposition for base finite field F_q = F_{p^f} *)
  fun baseFpDecomposition (ffCtx : 'a RingCtx.finite_field_ctx)
        : {fpField : FiniteField.field,
           fpCtx : FiniteField.elt RingCtx.field_ctx,
           fqBasis : 'a vector,
           toFpCoords : 'a -> IntInf.int vector,
           toFpEltCoords : 'a -> FiniteField.elt vector} =
    let
      val r = #ring (#field ffCtx)
      val p = #prime ffCtx
      val pInt = IntInf.toInt p
      val fDeg = #degree ffCtx
      val fpField = FiniteField.init (p, 1)
      val fpCtx = FiniteField.fieldCtx fpField
      val gGen = #primRoot ffCtx
      val fqBasis = Vector.tabulate (fDeg, fn j => RingCtx.pow r (gGen, IntInf.fromInt j))
      val fpScalars = Vector.tabulate (pInt, fn i => #fromInt r (IntInf.fromInt i))
      val total = IntInf.toInt (#order ffCtx)
      fun decode (code : int) : 'a * IntInf.int vector =
        let
          fun loop (j, rem, accA, accDigs) =
            if j >= fDeg then (accA, Vector.fromList (List.rev accDigs))
            else
              let
                val d = rem mod pInt
                val term = #mul r (Vector.sub (fpScalars, d), Vector.sub (fqBasis, j))
              in
                loop (j + 1, rem div pInt, #add r (accA, term), IntInf.fromInt d :: accDigs)
              end
        in
          loop (0, code, #zero r, [])
        end
      val tbl = Vector.tabulate (total, decode)
      fun toFpCoords (c : 'a) : IntInf.int vector =
        let
          fun find i =
            if i >= total then Vector.tabulate (fDeg, fn _ => zeroI)
            else
              let val (aVal, digs) = Vector.sub (tbl, i) in
                if #equal r (c, aVal) then digs else find (i + 1)
              end
        in
          find 0
        end
      fun toFpEltCoords (c : 'a) : FiniteField.elt vector =
        Vector.map (fn k => FiniteField.ofInt (fpField, k)) (toFpCoords c)
    in
      {fpField = fpField,
       fpCtx = fpCtx,
       fqBasis = fqBasis,
       toFpCoords = toFpCoords,
       toFpEltCoords = toFpEltCoords}
    end

  fun isqrtInf (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, zeroI) then zeroI
    else if n = oneI then oneI
    else
      let
        fun loop x =
          let val xNext = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI) in
            if IntInf.>= (xNext, x) then x else loop xNext
          end
      in
        loop (IntInf.+ (IntInf.quot (n, twoI), oneI))
      end

  fun ceilSqrtInf (n : IntInf.int) : IntInf.int =
    let val r = isqrtInf n in
      if IntInf.< (IntInf.* (r, r), n) then IntInf.+ (r, oneI) else r
    end

  (* ---- Local multiplicative unit group (O_P / P^e)^* = kappa(P)^* x (1 + t*kappa(P)[t]/(t^e)) ---- *)

  type 'a local_unit_group = {
    place : 'a P.place,
    exp : int,
    resCtx : 'a P.res_elt RingCtx.field_ctx,
    pChar : IntInf.int,
    qP : IntInf.int,
    fpDim : int,                                       (* [kappa(P) : F_p] *)
    tameOrder : IntInf.int,                            (* q_P - 1 *)
    primRoot : 'a P.res_elt,                           (* generator of kappa(P)^* *)
    fpBasis : 'a P.res_elt vector,                     (* F_p-basis of kappa(P) *)
    wildSpecs : (int * int * IntInf.int) vector,       (* (k, j, p^(m_k)) for wild generators 1 + beta_j * t^k *)
    genOrders : IntInf.int list,                       (* orders of [tame (if > 1), wild_0, ...] *)
    dlogSeries : 'a P.res_elt vector -> IntInf.int vector, (* length-e coeffs -> local gen coords *)
    expSeries : IntInf.int vector -> 'a P.res_elt vector   (* local gen coords -> length-e coeffs *)
  }

  (* Truncated polynomial arithmetic in kappa(P)[t] / (t^e) *)
  fun truncMul (resR : 'a P.res_elt RingCtx.ring_ctx, e : int, a : 'a P.res_elt vector, b : 'a P.res_elt vector)
        : 'a P.res_elt vector =
    Vector.tabulate (e, fn k =>
      let
        fun sumI (i, acc) =
          if i > k then acc
          else
            let
              val ai = Vector.sub (a, i)
              val bki = Vector.sub (b, k - i)
            in
              if #isZero resR ai orelse #isZero resR bki then sumI (i + 1, acc)
              else sumI (i + 1, #add resR (acc, #mul resR (ai, bki)))
            end
      in
        sumI (0, #zero resR)
      end)

  fun truncPow (resR : 'a P.res_elt RingCtx.ring_ctx, e : int, a : 'a P.res_elt vector, n : IntInf.int)
        : 'a P.res_elt vector =
    let
      val oneV = Vector.tabulate (e, fn i => if i = 0 then #one resR else #zero resR)
      fun go (base, k, acc) =
        if k = zeroI then acc
        else
          let val acc' = if IntInf.rem (k, twoI) = oneI then truncMul (resR, e, acc, base) else acc in
            if k = oneI then acc'
            else go (truncMul (resR, e, base, base), IntInf.quot (k, twoI), acc')
          end
    in
      go (a, n, oneV)
    end

  fun truncInv (resCtx : 'a P.res_elt RingCtx.field_ctx, e : int, a : 'a P.res_elt vector)
        : 'a P.res_elt vector =
    let
      val resR = #ring resCtx
      val inv0 = #inv resCtx (Vector.sub (a, 0))
      val arr = Array.array (e, #zero resR)
      val () = Array.update (arr, 0, inv0)
      fun fill k =
        if k >= e then ()
        else
          let
            fun sumI (i, acc) =
              if i > k then acc
              else
                let val ai = Vector.sub (a, i) in
                  if #isZero resR ai then sumI (i + 1, acc)
                  else sumI (i + 1, #add resR (acc, #mul resR (ai, Array.sub (arr, k - i))))
                end
            val s = sumI (1, #zero resR)
          in
            Array.update (arr, k, #neg resR (#mul resR (inv0, s)));
            fill (k + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  fun dlogInResField
        (resCtx : 'a P.res_elt RingCtx.field_ctx,
         gen : 'a P.res_elt,
         grpOrd : IntInf.int,
         target : 'a P.res_elt) : IntInf.int =
    if grpOrd = oneI then zeroI
    else
      let
        val resR = #ring resCtx
        val {factors = primeFacs, ...} = FactorInt.factorInt grpOrd
        fun dlogPrimePow (p : IntInf.int, e : int) : IntInf.int * IntInf.int =
          let
            val pE = C.intInfPow (p, e)
            val co = IntInf.quot (grpOrd, pE)
            val gP = RingCtx.pow resR (gen, co)
            val tP = RingCtx.pow resR (target, co)
            val gSub = RingCtx.pow resR (gP, C.intInfPow (p, e - 1))
            val m = IntInf.toInt (ceilSqrtInf p)
            val babies =
              let
                fun build (j, cur, acc) =
                  if j >= m then acc
                  else build (j + 1, #mul resR (cur, gSub), (cur, j) :: acc)
              in
                build (0, #one resR, [])
              end
            val gSubInvM = #inv resCtx (RingCtx.pow resR (gSub, IntInf.fromInt m))
            fun bsgs (y : 'a P.res_elt) : IntInf.int =
              let
                fun giant (i, cur) =
                  if i >= m then
                    MathError.raiseError (MathError.Singular, "FunCft.dlogInResField",
                      "BSGS failed in finite residue field multiplicative group")
                  else
                    case List.find (fn (b, _) => #equal resR (b, cur)) babies of
                      SOME (_, j) => IntInf.+ (IntInf.* (IntInf.fromInt i, IntInf.fromInt m), IntInf.fromInt j)
                    | NONE => giant (i + 1, #mul resR (cur, gSubInvM))
              in
                giant (0, y)
              end
            val gPInv = #inv resCtx gP
            fun lift (k, pPowK, curRem, accX) =
              if k >= e then accX
              else
                let
                  val proj = RingCtx.pow resR (curRem, C.intInfPow (p, e - 1 - k))
                  val dk = bsgs proj
                  val term = IntInf.* (dk, pPowK)
                  val nextRem = #mul resR (curRem, RingCtx.pow resR (gPInv, term))
                in
                  lift (k + 1, IntInf.* (pPowK, p), nextRem, IntInf.+ (accX, term))
                end
          in
            (lift (0, oneI, tP, zeroI), pE)
          end
        val mods = List.map dlogPrimePow primeFacs
        fun combine ((rPart, mPart), (curV, curM)) =
          let
            val {u, ...} = FactorInt.gcdExt (curM, mPart)
            val k = IntInf.mod (IntInf.* (IntInf.- (rPart, curV), u), mPart)
            val nextM = IntInf.* (curM, mPart)
          in
            (IntInf.mod (IntInf.+ (curV, IntInf.* (curM, k)), nextM), nextM)
          end
      in
        #1 (List.foldl combine (zeroI, oneI) mods)
      end

  fun buildLocalUnitGroup
        (ffCtx : 'a RingCtx.finite_field_ctx,
         fpDecomp : {fpField : FiniteField.field,
                     fpCtx : FiniteField.elt RingCtx.field_ctx,
                     fqBasis : 'a vector,
                     toFpCoords : 'a -> IntInf.int vector,
                     toFpEltCoords : 'a -> FiniteField.elt vector},
         pl : 'a P.place,
         e : int) : 'a local_unit_group =
    let
      val resCtx = P.residueFieldCtx pl
      val resR = #ring resCtx
      val pChar = #prime ffCtx
      val pInt = IntInf.toInt pChar
      val baseDeg = #degree ffCtx
      val mRes = P.residueDegree pl
      val fpDim = baseDeg * mRes
      val qP = C.intInfPow (pChar, fpDim)
      val tameOrder = IntInf.- (qP, oneI)
      val hasTame = IntInf.> (tameOrder, oneI)
      (* F_p-basis of kappa(P): {fqBasis[a] * e_b} *)
      val fqBasis = #fqBasis fpDecomp
      val baseR = #ring (#field ffCtx)
      val fpBasis =
        Vector.tabulate (fpDim, fn idx =>
          let
            val b = idx div baseDeg
            val a = idx mod baseDeg
            val c = Vector.sub (fqBasis, a)
            val cs = Vector.tabulate (mRes, fn j => if j = b then c else #zero baseR)
          in
            P.residueFromCoords (pl, cs)
          end)
      fun resToFpDigits (x : 'a P.res_elt) : IntInf.int vector =
        let
          val kCoords = P.residueToCoords (pl, x)
          val parts = Vector.map (#toFpCoords fpDecomp) kCoords
        in
          Vector.tabulate (fpDim, fn idx =>
            Vector.sub (Vector.sub (parts, idx div baseDeg), idx mod baseDeg))
        end
      (* Find primitive root of kappa(P)^* *)
      val primRoot =
        if not hasTame then #one resR
        else if mRes = 1 then P.residueFromBase (pl, #primRoot ffCtx)
        else
          let
            val {factors = ordFacs, ...} = FactorInt.factorInt tameOrder
            val checkExps = List.map (fn (pr, _) => IntInf.quot (tameOrder, pr)) ordFacs
            fun isPrim (g : 'a P.res_elt) : bool =
              not (#isZero resR g) andalso
              List.all (fn ex => not (#equal resR (RingCtx.pow resR (g, ex), #one resR))) checkExps
            val baseElems = enumBaseElems ffCtx
            val qInt = Vector.length baseElems
            val total = IntInf.toInt qP
            fun search (code : int) : 'a P.res_elt =
              if code >= total then
                MathError.raiseError (MathError.Singular, "FunCft.rayResidueRing",
                  "failed to find primitive root of residue field")
              else
                let
                  fun buildCs (i, rem, acc) =
                    if i >= mRes then Vector.fromList (List.rev acc)
                    else buildCs (i + 1, rem div qInt, Vector.sub (baseElems, rem mod qInt) :: acc)
                  val cand = P.residueFromCoords (pl, buildCs (0, code, []))
                in
                  if isPrim cand then cand else search (code + 1)
                end
          in
            search qInt
          end
      (* Wild generators (k, j, p^m_k) for 1 <= k < e with p nmid k and 0 <= j < fpDim *)
      fun wildOrderFor (k : int) : IntInf.int =
        let
          fun loop (m, pPow) =
            if IntInf.>= (IntInf.* (IntInf.fromInt k, pPow), IntInf.fromInt e) then pPow
            else loop (m + 1, IntInf.* (pPow, pChar))
        in
          loop (1, pChar)
        end
      val wildSpecsList =
        let
          fun collectK (k, acc) =
            if k >= e then List.rev acc
            else if k mod pInt = 0 then collectK (k + 1, acc)
            else
              let
                val ordK = wildOrderFor k
                val js = List.tabulate (fpDim, fn j => (k, j, ordK))
              in
                collectK (k + 1, List.rev js @ acc)
              end
        in
          collectK (1, [])
        end
      val wildSpecs = Vector.fromList wildSpecsList
      val numWild = Vector.length wildSpecs
      val genOrders =
        (if hasTame then [tameOrder] else []) @ List.map #3 wildSpecsList
      val tameOffset = if hasTame then 1 else 0
      val totalGens = tameOffset + numWild
      (* Find wild index for (k, j) *)
      fun findWildIdx (kTarget : int, jTarget : int) : int =
        let
          fun go i =
            if i >= numWild then
              MathError.raiseError (MathError.Singular, "FunCft.rayResidueRing",
                "wild generator index not found")
            else
              let val (k, j, _) = Vector.sub (wildSpecs, i) in
                if k = kTarget andalso j = jTarget then i else go (i + 1)
              end
        in
          go 0
        end
      (* Inverse p^r-th power Frobenius in kappa(P) = F_{p^fpDim} *)
      fun invFrobPow (rExp : int, c : 'a P.res_elt) : 'a P.res_elt =
        let
          val m0 = (~rExp) mod fpDim
          val m = if m0 < 0 then m0 + fpDim else m0
        in
          if m = 0 then c else RingCtx.pow resR (c, C.intInfPow (pChar, m))
        end
      fun wildGenSeries (k : int, j : int) : 'a P.res_elt vector =
        let val bj = Vector.sub (fpBasis, j) in
          Vector.tabulate (e, fn idx =>
            if idx = 0 then #one resR
            else if idx = k then bj
            else #zero resR)
        end
      fun dlogSeries (s : 'a P.res_elt vector) : IntInf.int vector =
        let
          val c0 = Vector.sub (s, 0)
          val invC0 = #inv resCtx c0
          val outArr = Array.array (totalGens, zeroI)
          val () =
            if hasTame then
              Array.update (outArr, 0, dlogInResField (resCtx, primRoot, tameOrder, c0))
            else ()
          (* Normalize u(t) = c0^-1 * s(t) == 1 (mod t) *)
          val u0 = Vector.map (fn ci => #mul resR (invC0, ci)) s
          fun peel (sIdx : int, curU : 'a P.res_elt vector) : unit =
            if sIdx >= e then ()
            else
              let val cs = Vector.sub (curU, sIdx) in
                if #isZero resR cs then peel (sIdx + 1, curU)
                else
                  let
                    (* Write sIdx = k * p^r with p nmid k *)
                    fun splitP (n, rAcc) =
                      if n mod pInt = 0 then splitP (n div pInt, rAcc + 1) else (n, rAcc)
                    val (kBase, rExp) = splitP (sIdx, 0)
                    val pPowR = C.intInfPow (pChar, rExp)
                    val dElem = invFrobPow (rExp, cs)
                    val digits = resToFpDigits dElem
                    fun applyJ (j, uAcc) =
                      if j >= fpDim then uAcc
                      else
                        let val aj = Vector.sub (digits, j) in
                          if aj = zeroI then applyJ (j + 1, uAcc)
                          else
                            let
                              val wIdx = findWildIdx (kBase, j)
                              val (_, _, ordW) = Vector.sub (wildSpecs, wIdx)
                              val delta = IntInf.* (aj, pPowR)
                              val curExp = Array.sub (outArr, tameOffset + wIdx)
                              val () = Array.update (outArr, tameOffset + wIdx, IntInf.mod (IntInf.+ (curExp, delta), ordW))
                              val gSer = wildGenSeries (kBase, j)
                              val gPow = truncPow (resR, e, gSer, delta)
                              val gPowInv = truncInv (resCtx, e, gPow)
                            in
                              applyJ (j + 1, truncMul (resR, e, uAcc, gPowInv))
                            end
                        end
                    val nextU = applyJ (0, curU)
                  in
                    peel (sIdx + 1, nextU)
                  end
              end
          val () = peel (1, u0)
        in
          Array.vector outArr
        end
      fun expSeries (coords : IntInf.int vector) : 'a P.res_elt vector =
        let
          val c0 =
            if not hasTame then #one resR
            else RingCtx.pow resR (primRoot, IntInf.mod (Vector.sub (coords, 0), tameOrder))
          val initS = Vector.tabulate (e, fn i => if i = 0 then c0 else #zero resR)
          fun multW (i, acc) =
            if i >= numWild then acc
            else
              let
                val (k, j, ordW) = Vector.sub (wildSpecs, i)
                val ex = IntInf.mod (Vector.sub (coords, tameOffset + i), ordW)
              in
                if ex = zeroI then multW (i + 1, acc)
                else
                  let val gPow = truncPow (resR, e, wildGenSeries (k, j), ex) in
                    multW (i + 1, truncMul (resR, e, acc, gPow))
                  end
              end
        in
          multW (0, initS)
        end
    in
      {place = pl,
       exp = e,
       resCtx = resCtx,
       pChar = pChar,
       qP = qP,
       fpDim = fpDim,
       tameOrder = tameOrder,
       primRoot = primRoot,
       fpBasis = fpBasis,
       wildSpecs = wildSpecs,
       genOrders = genOrders,
       dlogSeries = dlogSeries,
       expSeries = expSeries}
    end

  fun expandUnitAtPlace (lug : 'a local_unit_group, a : 'a F.elt) : 'a P.res_elt vector =
    let
      val pl = #place lug
      val e = #exp lug
      val resR = #ring (#resCtx lug)
      val ser = P.expandAtPlace (pl, a, e)
    in
      Vector.tabulate (e, fn k => PowerSeries.coeff resR (ser, k))
    end

  (* ---- Ray residue ring (O_m / m)^* ---- *)

  fun rayResidueRing (fld : 'a F.field, m : 'a D.divisor) : AbelianGroup.t =
    let
      val ffCtx = requireGlobalSeparable ("FunCft.rayResidueRing", fld)
    in
      if not (D.isEffective m) then
        MathError.raiseError (MathError.Domain, "FunCft.rayResidueRing",
          "modulus divisor m must be effective")
      else
        let
          val fpDecomp = baseFpDecomposition ffCtx
          val allOrders =
            List.concat (List.map (fn (pl, e) => #genOrders (buildLocalUnitGroup (ffCtx, fpDecomp, pl, e)))
              (D.toList m))
        in
          AbelianGroup.fromInvariants (0, allOrders)
        end
    end

  (* ---- Weak approximation / CRT helpers ---- *)

  fun suppDisjoint (d1 : 'a D.divisor, d2 : 'a D.divisor) : bool =
    let val s2 = D.support d2 in
      List.all (fn p1 => not (List.exists (fn p2 => P.equal (p1, p2)) s2)) (D.support d1)
    end

  fun findAuxPlaceNotIn (fld : 'a F.field, avoid : 'a P.place list) : 'a P.place =
    let
      fun searchDeg d =
        if d > 20 then
          MathError.raiseError (MathError.Budget, "FunCft",
            "failed to find auxiliary place disjoint from modulus support")
        else
          let val pls = P.placesOfDegree (fld, d) in
            case List.find (fn pl => not (List.exists (fn a => P.equal (pl, a)) avoid)) pls of
              SOME pl => pl
            | NONE => searchDeg (d + 1)
          end
    in
      searchDeg 1
    end

  (* Given effective modulus m with local unit groups lugs and desired local expansions
     targetSeries[i] in kappa(P_i)[t]/(t^{e_i}), construct alpha in F^* matching all expansions! *)
  fun crtLiftUnit (fld : 'a F.field, m : 'a D.divisor, lugs : 'a local_unit_group list,
                   targets : 'a P.res_elt vector list) : 'a F.elt =
    if D.isZero m then F.one fld
    else
      let
        val bCtx = F.baseCtx fld
        val g = F.genus fld
        val auxQ = findAuxPlaceNotIn (fld, D.support m)
        val degQ = P.degree auxQ
        val needDeg = 2 * g + D.degree m + 1
        val nMult = (needDeg + degQ - 1) div degQ
        val rr = RR.riemannRochSpace (D.scale (nMult, D.fromPlace auxQ))
        val basisVec = #basis rr
        val dim = #dim rr
        fun flattenLocal (lug : 'a local_unit_group, ser : 'a P.res_elt vector) : 'a list =
          let
            val pl = #place lug
            val e = #exp lug
            fun collectK (k, acc) =
              if k >= e then List.rev acc
              else
                let
                  val coords = P.residueToCoords (pl, Vector.sub (ser, k))
                  val listC = Vector.foldr (op ::) [] coords
                in
                  collectK (k + 1, List.rev listC @ acc)
                end
          in
            collectK (0, [])
          end
        fun pairMap ([], []) = []
          | pairMap (x :: xs, y :: ys) = flattenLocal (x, y) @ pairMap (xs, ys)
          | pairMap _ = []
        val targetRow = Vector.fromList (pairMap (lugs, targets))
        val lhsMat = Vector.tabulate (dim, fn i =>
          let
            val bi = Vector.sub (basisVec, i)
            val sers = List.map (fn lug => expandUnitAtPlace (lug, bi)) lugs
          in
            Vector.fromList (pairMap (lugs, sers))
          end)
      in
        case MatCtx.inverseImage bCtx (lhsMat, Vector.fromList [targetRow]) of
          SOME sol => MathMap.applyHom (#map rr, Vector.sub (sol, 0))
        | NONE => MathError.raiseError (MathError.Singular, "FunCft.crtLiftUnit",
            "Riemann-Roch CRT system unexpectedly inconsistent")
      end

  (* Move divisor d to an equivalent divisor d' = d + div(gamma) coprime to m *)
  fun moveCoprimeTo (fld : 'a F.field, d : 'a D.divisor, m : 'a D.divisor) : 'a D.divisor * 'a F.elt =
    if D.isZero m orelse suppDisjoint (d, m) then (d, F.one fld)
    else
      let
        val bCtx = F.baseCtx fld
        val g = F.genus fld
        val mSupp = D.support m
        val bTerms = List.map (fn pl => (pl, D.valuation (d, pl))) mSupp
        val bDiv = D.fromList (fld, bTerms)
        val suppMDiv = D.fromList (fld, List.map (fn pl => (pl, 1)) mSupp)
        val auxQ = findAuxPlaceNotIn (fld, mSupp)
        val degQ = P.degree auxQ
        val needDeg = 2 * g - D.degree bDiv + D.degree suppMDiv + 1
        val nMult = Int.max (1, (needDeg + degQ - 1) div degQ)
        val targetDiv = D.add (D.scale (nMult, D.fromPlace auxQ), bDiv)
        val rr = RR.riemannRochSpace targetDiv
        val basisVec = #basis rr
        val dim = #dim rr
        val rhsList =
          List.concat (List.map (fn pl =>
            let val resOne = #one (#ring (P.residueFieldCtx pl)) in
              Vector.foldr (op ::) [] (P.residueToCoords (pl, resOne))
            end) mSupp)
        val rhsVec = Vector.fromList rhsList
        val lhsMat = Vector.tabulate (dim, fn i =>
          let
            val bi = Vector.sub (basisVec, i)
            val rowList =
              List.concat (List.map (fn (pl, vpD) =>
                let
                  val piPow = F.pow (fld, P.uniformizer pl, IntInf.fromInt vpD)
                  val ev = P.evaluate (pl, F.mul (fld, piPow, bi))
                in
                  Vector.foldr (op ::) [] (P.residueToCoords (pl, ev))
                end) bTerms)
          in
            Vector.fromList rowList
          end)
      in
        case MatCtx.inverseImage bCtx (lhsMat, Vector.fromList [rhsVec]) of
          SOME sol =>
            let
              val gamma = MathMap.applyHom (#map rr, Vector.sub (sol, 0))
            in
              (D.add (d, D.principalDivisor (fld, gamma)), gamma)
            end
        | NONE => MathError.raiseError (MathError.Singular, "FunCft.moveCoprimeTo",
            "weak approximation linear system unexpectedly inconsistent")
      end

  fun findConstantTorsionGen (fld : 'a F.field, ffCtx : 'a RingCtx.finite_field_ctx) : 'a F.elt * IntInf.int =
    let
      val cDeg = F.exactConstantDegree fld
      val qTilde = C.intInfPow (#order ffCtx, cDeg)
    in
      if cDeg = 1 then (F.fromBase (fld, #primRoot ffCtx), qTilde)
      else
        let
          val cf = F.exactConstantField fld
          val extFf = C.finiteFieldExtCtx (ffCtx, #minPoly cf)
          val primPoly = #primRoot extFf
          val genElt = #generator cf
          val degP = PolyCtx.degree primPoly
          fun evalAt (k, acc) =
            if k < 0 then acc
            else evalAt (k - 1, F.add (fld, F.mul (fld, acc, genElt), F.fromBase (fld, Vector.sub (primPoly, k))))
        in
          (evalAt (degP, F.zero fld), qTilde)
        end
    end

  (* ---- Ray Class Group Cl_m(F) = Z (+) Cl_m^0(F) ---- *)

  fun rayClassGroup (fld : 'a F.field, m : 'a D.divisor) : 'a ray_class_group =
    let
      val ffCtx = requireGlobalSeparable ("FunCft.rayClassGroup", fld)
    in
      if not (D.isEffective m) then
        MathError.raiseError (MathError.Domain, "FunCft.rayClassGroup",
          "modulus divisor m must be effective")
      else
        let
          val fpDecomp = baseFpDecomposition ffCtx
          val cg = CG.classGroup fld
          val picGrp = #group cg
          val picInvs = AbelianGroup.invariants picGrp
          val tPic = List.length picInvs
          val picGensRaw = #generators cg
          (* Move each Pic^0 generator to a representative coprime to m *)
          val picGens = Vector.map (fn gDiv => #1 (moveCoprimeTo (fld, gDiv, m))) picGensRaw
          (* Build a base degree-1 divisor A_1 coprime to m *)
          val baseDeg1Raw =
            case P.placesOfDegree (fld, 1) of
              p0 :: _ => D.fromPlace p0
            | [] =>
                (* Build degree-1 divisor from coprime degrees *)
                let
                  fun search (d, curDiv, curDeg) =
                    if curDeg = 1 then curDiv
                    else if d > F.genus fld + 6 then
                      MathError.raiseError (MathError.Budget, "FunCft.rayClassGroup",
                        "failed to find degree-1 divisor")
                    else
                      case P.placesOfDegree (fld, d) of
                        [] => search (d + 1, curDiv, curDeg)
                      | pl :: _ =>
                          if curDeg = 0 then search (d + 1, D.fromPlace pl, d)
                          else
                            let
                              val {g = gv, u, v} = FactorInt.gcdExt (IntInf.fromInt curDeg, IntInf.fromInt d)
                              val nxt = D.add (D.scale (IntInf.toInt u, curDiv), D.scale (IntInf.toInt v, D.fromPlace pl))
                            in
                              search (d + 1, nxt, IntInf.toInt gv)
                            end
                in
                  search (2, D.zero fld, 0)
                end
          val baseDeg1 = #1 (moveCoprimeTo (fld, baseDeg1Raw, m))
          (* Local unit groups at places of m *)
          val lugs = List.map (fn (pl, e) => buildLocalUnitGroup (ffCtx, fpDecomp, pl, e)) (D.toList m)
          val localOrders = List.concat (List.map #genOrders lugs)
          val rUnits = List.length localOrders
          fun dlogModM (a : 'a F.elt) : IntInf.int vector =
            let
              val parts = List.map (fn lug => #dlogSeries lug (expandUnitAtPlace (lug, a))) lugs
              val flat = List.concat (List.map (fn v => Vector.foldr (op ::) [] v) parts)
            in
              Vector.fromList flat
            end
          fun expModMToList (uCoords : IntInf.int vector) : 'a P.res_elt vector list =
            let
              fun go ([], _) = []
                | go (lug :: rest, off) =
                    let
                      val len = List.length (#genOrders lug)
                      val slice = Vector.tabulate (len, fn i => Vector.sub (uCoords, off + i))
                    in
                      #expSeries lug slice :: go (rest, off + len)
                    end
            in
              go (lugs, 0)
            end
          (* Build exact presentation of Cl_m^0(F) on (rUnits + tPic) generators:
             1) m_i * u_i = 0 for local unit orders
             2) Delta(zeta) = 0 for constant field generator zeta in K_tilde^*
             3) d_j * G_j' - dlog_m(alpha_j) = 0 where div(alpha_j) = d_j * G_j' *)
          val numGens0 = rUnits + tPic
          val localOrderVec = Vector.fromList localOrders
          val orderRelRows =
            List.tabulate (rUnits, fn i =>
              Vector.tabulate (numGens0, fn col =>
                if col = i then Vector.sub (localOrderVec, i) else zeroI))
          val constRelRows =
            if rUnits = 0 then []
            else
              let
                val (torsGen, _) = findConstantTorsionGen (fld, ffCtx)
                val deltaCoords = dlogModM torsGen
              in
                [Vector.tabulate (numGens0, fn col =>
                  if col < rUnits then Vector.sub (deltaCoords, col) else zeroI)]
              end
          val picInvVec = Vector.fromList picInvs
          val extRelRows =
            List.tabulate (tPic, fn j =>
              let
                val dj = Vector.sub (picInvVec, j)
                val gj = Vector.sub (picGens, j)
                val djGj = D.scale (IntInf.toInt dj, gj)
                val alphaJ =
                  case RR.isPrincipalDivisor djGj of
                    SOME a => a
                  | NONE => MathError.raiseError (MathError.Singular, "FunCft.rayClassGroup",
                      "order multiple of class group generator is not principal")
                val aCoords = dlogModM alphaJ
              in
                Vector.tabulate (numGens0, fn col =>
                  if col < rUnits then IntInf.~ (Vector.sub (aCoords, col))
                  else if col = rUnits + j then dj
                  else zeroI)
              end)
          val allRelRows = Vector.fromList (orderRelRows @ constRelRows @ extRelRows)
          val {group = finGrp, project = proj0, lift = lift0} =
            AbelianGroup.fromRelations (numGens0, allRelRows)
          val fullGrp = AbelianGroup.fromInvariants (1, AbelianGroup.invariants finGrp)
          val kFin = List.length (AbelianGroup.invariants finGrp)

          fun fromDivFn (d : 'a D.divisor) : AbelianGroup.elt =
            if not (suppDisjoint (d, m)) then
              MathError.raiseError (MathError.Domain, "FunCft.rayClassGroup.fromDivisor",
                "divisor support meets modulus divisor m")
            else
              let
                val degD = D.degree d
                val d0 = D.sub (d, D.scale (degD, baseDeg1))
                val cPic = CG.divisorClass (cg, d0)
                val cCoords = AbelianGroup.toCoords cPic
                fun sumGens (j, acc) =
                  if j >= tPic then acc
                  else
                    let val cj = IntInf.toInt (Vector.sub (cCoords, j)) in
                      if cj = 0 then sumGens (j + 1, acc)
                      else sumGens (j + 1, D.add (acc, D.scale (cj, Vector.sub (picGens, j))))
                    end
                val diffDiv = D.sub (d0, sumGens (0, D.zero fld))
                val beta =
                  case RR.isPrincipalDivisor diffDiv of
                    SOME a => a
                  | NONE => MathError.raiseError (MathError.Singular, "FunCft.rayClassGroup.fromDivisor",
                      "residual divisor after class group subtraction is not principal")
                val bCoords = dlogModM beta
                val rawVec = Vector.tabulate (numGens0, fn i =>
                  if i < rUnits then Vector.sub (bCoords, i)
                  else Vector.sub (cCoords, i - rUnits))
                val finElt = proj0 rawVec
                val finCs = AbelianGroup.toCoords finElt
              in
                AbelianGroup.fromCoords (fullGrp, Vector.tabulate (1 + kFin, fn i =>
                  if i = 0 then IntInf.fromInt degD else Vector.sub (finCs, i - 1)))
              end

          fun toDivFn (elt : AbelianGroup.elt) : 'a D.divisor =
            let
              val cs = AbelianGroup.toCoords elt
              val degD = IntInf.toInt (Vector.sub (cs, 0))
              val finElt = AbelianGroup.fromCoords (finGrp, Vector.tabulate (kFin, fn i => Vector.sub (cs, i + 1)))
              val lifted = lift0 finElt
              val uCoords = Vector.tabulate (rUnits, fn i => Vector.sub (lifted, i))
              val alphaDiv =
                if rUnits = 0 then D.zero fld
                else
                  let
                    val targetSers = expModMToList uCoords
                    val alpha = crtLiftUnit (fld, m, lugs, targetSers)
                  in
                    D.principalDivisor (fld, alpha)
                  end
              fun sumPic (j, acc) =
                if j >= tPic then acc
                else
                  let val cj = IntInf.toInt (Vector.sub (lifted, rUnits + j)) in
                    if cj = 0 then sumPic (j + 1, acc)
                    else sumPic (j + 1, D.add (acc, D.scale (cj, Vector.sub (picGens, j))))
                  end
            in
              D.add (D.scale (degD, baseDeg1), D.add (alphaDiv, sumPic (0, D.zero fld)))
            end

          val fromHom = MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.totalMap {
              domainName = "Div_m(F)",
              codomainName = "Cl_m(F)",
              apply = fromDivFn,
              preimageOpt = SOME (fn e => SOME (toDivFn e))
            },
            isInjectiveOpt = SOME false,
            isSurjectiveOpt = SOME true,
            kernelGensOpt = NONE,
            imageGensOpt = NONE
          }
          val toHom = MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.totalMap {
              domainName = "Cl_m(F)",
              codomainName = "Div_m(F)",
              apply = toDivFn,
              preimageOpt = SOME (fn d => if suppDisjoint (d, m) then SOME (fromDivFn d) else NONE)
            },
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME false,
            kernelGensOpt = SOME [],
            imageGensOpt = NONE
          }
        in
          {field = fld,
           modulus = m,
           group = fullGrp,
           finitePart = finGrp,
           fromDivisor = fromHom,
           toDivisor = toHom}
        end
    end

  (* ---- Abelian extensions, exact minimal conductor, and conductor-discriminant genus ---- *)

  fun abelianExtension (rcg : 'a ray_class_group, subgroupGens : AbelianGroup.elt list) : 'a abelian_ext =
    let
      val fld = #field rcg
      val ffCtx = requireGlobalSeparable ("FunCft.abelianExtension", fld)
      val m = #modulus rcg
      val rcgGrp = #group rcg
      val {quot = galGrp, projection = projM} = AbelianGroup.quotient (rcgGrp, subgroupGens)
    in
      if not (AbelianGroup.isFinite galGrp) then
        MathError.raiseError (MathError.Domain, "FunCft.abelianExtension",
          "subgroup does not have finite index in Cl_m(F)")
      else
        let
          val degInf = AbelianGroup.order galGrp
          val deg = IntInf.toInt degInf
          (* Exact constant field extension degree f_0 = gcd of degree coordinates of subgroupGens *)
          val f0Inf =
            List.foldl (fn (gElt, acc) =>
              FactorInt.gcd (acc, IntInf.abs (Vector.sub (AbelianGroup.toCoords gElt, 0))))
              zeroI subgroupGens
          val f0 = if f0Inf = zeroI then deg else IntInf.toInt f0Inf
          val fpDecomp = baseFpDecomposition ffCtx
          val mTerms = D.toList m
          val lugs = List.map (fn (pl, e) => buildLocalUnitGroup (ffCtx, fpDecomp, pl, e)) mTerms
          val pInt = IntInf.toInt (#prime ffCtx)
          (* Build local ray image iota(u) in Gal(E/F) for each generator at each place P_i of m *)
          fun liftSingleLocal (placeIdx : int, localSer : 'a P.res_elt vector) : AbelianGroup.elt =
            let
              fun buildTargets ([], _) = []
                | buildTargets ((lug : 'a local_unit_group) :: rest, idx) =
                    if idx = placeIdx then localSer :: buildTargets (rest, idx + 1)
                    else
                      let
                        val resR = #ring (#resCtx lug)
                        val oneS = Vector.tabulate (#exp lug, fn k => if k = 0 then #one resR else #zero resR)
                      in
                        oneS :: buildTargets (rest, idx + 1)
                      end
              val alpha = crtLiftUnit (fld, m, lugs, buildTargets (lugs, 0))
              val clElt = MathMap.applyHom (#fromDivisor rcg, D.principalDivisor (fld, alpha))
            in
              MathMap.applyHom (projM, clElt)
            end
          (* For each place P_i with exponent e_i in m, compute upper ramification subgroups
             G_i^(k) = image of U_{P_i}^(k) in Gal(E/F) for k = 0, ..., e_i - 1,
             giving exact conductor exponent f_i AND exact different contribution! *)
          fun analyzePlace (placeIdx : int, lug : 'a local_unit_group) : ('a P.place * int) option * IntInf.int =
            let
              val pl = #place lug
              val e = #exp lug
              val resR = #ring (#resCtx lug)
              val fpBasis = #fpBasis lug
              val fpDim = #fpDim lug
              val hasTame = IntInf.> (#tameOrder lug, oneI)
              (* Precompute image of tame generator (if any) and every filtration step 1 + beta_j * t^s *)
              val tameImg =
                if not hasTame then []
                else
                  let
                    val ser = Vector.tabulate (e, fn i => if i = 0 then #primRoot lug else #zero resR)
                  in
                    [liftSingleLocal (placeIdx, ser)]
                  end
              val wildLayerImgs : AbelianGroup.elt list vector =
                Vector.tabulate (e, fn s =>
                  if s = 0 then []
                  else
                    List.tabulate (fpDim, fn j =>
                      let
                        val bj = Vector.sub (fpBasis, j)
                        val ser = Vector.tabulate (e, fn i =>
                          if i = 0 then #one resR
                          else if i = s then bj
                          else #zero resR)
                      in
                        liftSingleLocal (placeIdx, ser)
                      end))
              fun gensAtLevel (k : int) : AbelianGroup.elt list =
                let
                  fun collect (s, acc) =
                    if s >= e then acc
                    else collect (s + 1, Vector.sub (wildLayerImgs, s) @ acc)
                  val wildTail = collect (Int.max (1, k), [])
                in
                  if k = 0 then tameImg @ wildTail else wildTail
                end
              val zGal = AbelianGroup.zero galGrp
              (* Find smallest f_i in 0..e such that G_i^(f_i) = 0, and sum (|G| - |G|/|G_i^(k)|) *)
              fun loopK (k, condExp, diffAcc) =
                if k >= e then (condExp, diffAcc)
                else
                  let
                    val gList = gensAtLevel k
                    val allTriv = List.all (fn x => x = zGal) gList
                  in
                    if allTriv then (condExp, diffAcc)
                    else
                      let
                        val {sub = subG, ...} = AbelianGroup.subgroup (galGrp, gList)
                        val subOrd = AbelianGroup.order subG
                        val contrib = IntInf.- (degInf, IntInf.quot (degInf, subOrd))
                      in
                        loopK (k + 1, k + 1, IntInf.+ (diffAcc, contrib))
                      end
                  end
              val (fExp, sumDiff) = loopK (0, 0, zeroI)
              val _ = pInt
            in
              (if fExp > 0 then SOME (pl, fExp) else NONE,
               IntInf.* (IntInf.fromInt (P.degree pl), sumDiff))
            end
          fun foldPlaces ([], _, condAcc, diffAcc) = (List.rev condAcc, diffAcc)
            | foldPlaces (lug :: rest, idx, condAcc, diffAcc) =
                let val (cOpt, dPart) = analyzePlace (idx, lug) in
                  foldPlaces (rest, idx + 1,
                    case cOpt of SOME c => c :: condAcc | NONE => condAcc,
                    IntInf.+ (diffAcc, dPart))
                end
          val (condTerms, degDiffInf) = foldPlaces (lugs, 0, [], zeroI)
          val condDiv = D.fromList (fld, condTerms)
          (* Riemann-Hurwitz: 2*g(E) - 2 = ([E:F]/f_0)*(2*g(F) - 2) + degDiff / f_0 *)
          val gF = F.genus fld
          val twoGMinus2 =
            IntInf.+ (IntInf.* (IntInf.quot (degInf, IntInf.fromInt f0), IntInf.fromInt (2 * gF - 2)),
                      IntInf.quot (degDiffInf, IntInf.fromInt f0))
          val gE = IntInf.toInt (IntInf.quot (IntInf.+ (twoGMinus2, twoI), twoI))

          (* Build Artin reciprocity map defined on ALL Div_f(F) coprime to minimal conductor condDiv *)
          val artinHom =
            if D.equal (condDiv, m) then
              MathMap.composeHom (#fromDivisor rcg, projM)
            else
              let
                val rcgCond = rayClassGroup (fld, condDiv)
                val condGrp = #group rcgCond
                (* Map generators of subgroupGens into Cl_cond(F) via toDivisor(rcg) -> fromDivisor(rcgCond) *)
                val subInCond = List.map (fn gElt =>
                  MathMap.applyHom (#fromDivisor rcgCond, MathMap.applyHom (#toDivisor rcg, gElt))) subgroupGens
                val {quot = galCond, projection = projCond} = AbelianGroup.quotient (condGrp, subInCond)
                (* Build exact isomorphism iso : galCond -> galGrp using canonical generators of galCond *)
                val kCond = List.length (AbelianGroup.invariants galCond)
                val isoImgs = List.tabulate (kCond, fn i =>
                  let
                    val ei = AbelianGroup.fromCoords (galCond, Vector.tabulate (kCond, fn j => if j = i then oneI else zeroI))
                    val clCondElt =
                      case MathMap.preimageHom (projCond, ei) of
                        SOME x => x
                      | NONE => AbelianGroup.zero condGrp
                    val dRep0 = MathMap.applyHom (#toDivisor rcgCond, clCondElt)
                    (* Move dRep0 coprime to m while preserving congruence mod condDiv (when condDiv > 0) *)
                    val dRep =
                      if suppDisjoint (dRep0, m) then dRep0
                      else
                        let
                          val extraPlaces = List.filter (fn pl => D.valuation (condDiv, pl) = 0) (D.support m)
                          val extraDiv = D.fromList (fld, List.map (fn pl => (pl, 1)) extraPlaces)
                          (* Move coprime to m: shift by div(gamma) with gamma == 1 mod condDiv *)
                          val bTerms = List.map (fn pl => (pl, D.valuation (dRep0, pl))) extraPlaces
                          val bDiv = D.fromList (fld, bTerms)
                          val auxQ = findAuxPlaceNotIn (fld, D.support m)
                          val degQ = P.degree auxQ
                          val needDeg = 2 * gF - D.degree bDiv + D.degree extraDiv + D.degree condDiv + 2
                          val nMult = Int.max (1, (needDeg + degQ - 1) div degQ)
                          val rr = RR.riemannRochSpace (D.add (D.scale (nMult, D.fromPlace auxQ), bDiv))
                          val condLugs = List.map (fn (pl, e) => buildLocalUnitGroup (ffCtx, fpDecomp, pl, e)) (D.toList condDiv)
                          fun rowOf (a : 'a F.elt) : 'a vector =
                            let
                              val extraCs = List.concat (List.map (fn (pl, vp) =>
                                let
                                  val ev = P.evaluate (pl, F.mul (fld, F.pow (fld, P.uniformizer pl, IntInf.fromInt vp), a))
                                in
                                  Vector.foldr (op ::) [] (P.residueToCoords (pl, ev))
                                end) bTerms)
                              val condCs = List.concat (List.map (fn lug =>
                                let
                                  val ser = expandUnitAtPlace (lug, a)
                                  val pl = #place lug
                                  val e = #exp lug
                                in
                                  List.concat (List.tabulate (e, fn k =>
                                    Vector.foldr (op ::) [] (P.residueToCoords (pl, Vector.sub (ser, k)))))
                                end) condLugs)
                            in
                              Vector.fromList (extraCs @ condCs)
                            end
                          val rhsExtra = List.concat (List.map (fn (pl, _) =>
                            Vector.foldr (op ::) [] (P.residueToCoords (pl, #one (#ring (P.residueFieldCtx pl))))) bTerms)
                          val rhsCond = List.concat (List.map (fn lug =>
                            let
                              val resR = #ring (#resCtx lug)
                              val pl = #place lug
                              val e = #exp lug
                            in
                              List.concat (List.tabulate (e, fn k =>
                                Vector.foldr (op ::) [] (P.residueToCoords (pl, if k = 0 then #one resR else #zero resR))))
                            end) condLugs)
                          val lhsM = Vector.map rowOf (#basis rr)
                          val rhsV = Vector.fromList (rhsExtra @ rhsCond)
                        in
                          case MatCtx.inverseImage (F.baseCtx fld) (lhsM, Vector.fromList [rhsV]) of
                            SOME sol => D.add (dRep0, D.principalDivisor (fld, MathMap.applyHom (#map rr, Vector.sub (sol, 0))))
                          | NONE => #1 (moveCoprimeTo (fld, dRep0, m))
                        end
                  in
                    MathMap.applyHom (projM, MathMap.applyHom (#fromDivisor rcg, dRep))
                  end)
                val isoHom = AbelianGroup.homFromImages (galCond, galGrp, isoImgs)
              in
                MathMap.composeHom (MathMap.composeHom (#fromDivisor rcgCond, projCond), isoHom)
              end
        in
          {baseField = fld,
           modulus = m,
           conductor = condDiv,
           galoisGroup = galGrp,
           degree = deg,
           exactConstDeg = f0,
           genus = gE,
           artinMap = artinHom}
        end
    end

  fun conductor (ext : 'a abelian_ext) : 'a D.divisor = #conductor ext

  fun artinMap (ext : 'a abelian_ext, d : 'a D.divisor) : AbelianGroup.elt =
    if not (suppDisjoint (d, #conductor ext)) then
      MathError.raiseError (MathError.Domain, "FunCft.artinMap",
        "divisor support meets extension conductor")
    else
      MathMap.applyHom (#artinMap ext, d)

  (* ---- Norm group N_{E/F}(Cl_{m_E}(E)) <= Cl_m(F) ---- *)

  fun normGroup (tower : 'a F.tower_ext, m : 'a D.divisor)
        : {rcg : 'a ray_class_group, normSubgroup : AbelianGroup.subgroup} =
    let
      val baseF = #baseField tower
      val ffCtx = requireGlobalSeparable ("FunCft.normGroup", baseF)
      val rcg = rayClassGroup (baseF, m)
      val grp = #group rcg
      val relDeg = #relDegree tower
      val relDegInf = IntInf.fromInt relDeg
      val mRank = AbelianGroup.freeRank grp + List.length (AbelianGroup.invariants grp)
      val relMinP = F.relMinPoly (tower, #relGen tower)
      val baseCtx = F.baseCtx baseF
      val pChar = #prime ffCtx
      (* Start with relDeg * Cl_m(F) <= N_{E/F} *)
      val initGens =
        List.tabulate (mRank, fn i =>
          AbelianGroup.fromCoords (grp, Vector.tabulate (mRank, fn j => if j = i then relDegInf else zeroI)))
      fun currentIndex (gens : AbelianGroup.elt list) : IntInf.int =
        let val {quot, ...} = AbelianGroup.quotient (grp, gens) in
          AbelianGroup.order quot
        end
      (* Compute minimal inertia degree f(Q | P) at an unramified place P coprime to m *)
      fun inertiaDegAtPlace (pl : 'a P.place) : int option =
        let
          val allInt = Vector.all (fn c => Option.isSome (P.evaluateOpt (pl, c))) relMinP
        in
          if not allInt then NONE
          else
            let
              val resCtx = P.residueFieldCtx pl
              val resR = #ring resCtx
              val hMod = PolyCtx.normalize resR (Vector.map (fn c => P.evaluate (pl, c)) relMinP)
              val hDeriv = PolyCtx.deriv resR hMod
              val g = PolyCtx.gcd resCtx (hMod, hDeriv)
            in
              if PolyCtx.degree hMod <> relDeg orelse PolyCtx.degree g > 0 then NONE
              else
                (* Find smallest degree f >= 1 of an irreducible factor of hMod over kappa(P) *)
                let
                  val qP = C.intInfPow (pChar, (#degree ffCtx) * P.residueDegree pl)
                  val yPoly = C.xPoly resCtx
                  fun findDeg (fCur, yPow) =
                    if fCur > relDeg then SOME relDeg
                    else
                      let
                        val yNext = PolyCtx.powMod resCtx (yPow, qP, hMod)
                        val gcdF = PolyCtx.gcd resCtx (PolyCtx.sub resR (yNext, yPoly), hMod)
                      in
                        if PolyCtx.degree gcdF > 0 then SOME fCur
                        else findDeg (fCur + 1, yNext)
                      end
                in
                  findDeg (1, yPoly)
                end
            end
        end
      val maxDegScan = Int.max (3, F.genus baseF + 2)
      fun scanDegrees (dCur, gens) =
        let val idx = currentIndex gens in
          if IntInf.<= (idx, relDegInf) orelse dCur > maxDegScan then (gens, idx)
          else
            let
              val pls = P.placesOfDegree (baseF, dCur)
              fun step ([], curG, curIdx) = (curG, curIdx)
                | step (pl :: rest, curG, curIdx) =
                    if IntInf.<= (curIdx, relDegInf) then (curG, curIdx)
                    else if D.valuation (m, pl) > 0 then step (rest, curG, curIdx)
                    else
                      case inertiaDegAtPlace pl of
                        NONE => step (rest, curG, curIdx)
                      | SOME fP =>
                          let
                            val img = MathMap.applyHom (#fromDivisor rcg, D.scale (fP, D.fromPlace pl))
                            val nextG = img :: curG
                            val nextIdx = currentIndex nextG
                          in
                            step (rest, nextG, nextIdx)
                          end
              val (g2, _) = step (pls, gens, idx)
            in
              scanDegrees (dCur + 1, g2)
            end
        end
      val (finalGens, finalIdx) = scanDegrees (1, initGens)
      (* Assemble canonical row-HNF subgroup descriptor *)
      val torsInvs = Vector.fromList (AbelianGroup.invariants grp)
      val rFree = AbelianGroup.freeRank grp
      val torsRows = List.tabulate (Vector.length torsInvs, fn i =>
        Vector.tabulate (mRank, fn col => if col = rFree + i then Vector.sub (torsInvs, i) else zeroI))
      val allRows = List.map AbelianGroup.toCoords finalGens @ torsRows
      val hnfMat = IntMat.hnf (IntMat.fromRows (Vector.fromList allRows))
      val nzRows =
        Vector.fromList (List.filter (fn row => Vector.exists (fn x => x <> zeroI) row)
          (Vector.foldr (op ::) [] (IntMat.toRows hnfMat)))
      val _ = baseCtx
    in
      {rcg = rcg, normSubgroup = {index = SOME finalIdx, hnfRows = nzRows}}
    end

  (* ---- Cyclic Kummer and Artin-Schreier Extensions ---- *)

  fun isRthPowerInField (fld : 'a F.field, rPrime : int, a : 'a F.elt) : bool =
    let
      val dA = D.principalDivisor (fld, a)
      val allDivR = List.all (fn (_, e) => e mod rPrime = 0) (D.toList dA)
    in
      if not allDivR then false
      else
        let
          val eDiv = D.fromList (fld, List.map (fn (pl, e) => (pl, e div rPrime)) (D.toList dA))
        in
          case RR.isPrincipalDivisor eDiv of
            NONE => false
          | SOME b =>
              let
                val ratio = F.divF (fld, a, F.pow (fld, b, IntInf.fromInt rPrime))
              in
                case F.finiteFieldOpt fld of
                  SOME ffCtx =>
                    let
                      val qTilde = C.intInfPow (#order ffCtx, F.exactConstantDegree fld)
                      val exp = IntInf.quot (IntInf.- (qTilde, oneI), IntInf.fromInt rPrime)
                    in
                      F.equal (fld, F.pow (fld, ratio, exp), F.one fld)
                    end
                | NONE =>
                    (* Over characteristic-0 base field (e.g. Q, rPrime = 2): test if t^r - c has a root in K *)
                    let
                      val bCtx = F.baseCtx fld
                      val r = #ring bCtx
                      val cs = F.toCoeffs (fld, ratio)
                      val rf0 = Vector.sub (cs, 0)
                      val isBaseConst =
                        PolyCtx.degree (RatFunc.numerator rf0) <= 0 andalso
                        PolyCtx.degree (RatFunc.denominator rf0) <= 0
                    in
                      if not isBaseConst then false
                      else
                        let
                          val cVal =
                            if C.rfracIsZero rf0 then #zero r
                            else Vector.sub (RatFunc.numerator rf0, 0)
                          val pTest = PolyCtx.normalize r (Vector.tabulate (rPrime + 1, fn i =>
                            if i = 0 then #neg r cVal
                            else if i = rPrime then #one r
                            else #zero r))
                          val (_, facs) = F.factorBasePoly (fld, pTest)
                        in
                          List.exists (fn (g, _) => PolyCtx.degree g = 1) facs
                        end
                    end
              end
        end
    end

  fun kummerExtension (fld : 'a F.field, n : int, a : 'a F.elt, genName : string) : 'a F.tower_ext =
    let
      val bCtx = F.baseCtx fld
      val pChar = #characteristic (#ring bCtx)
    in
      if n < 2 then
        MathError.raiseError (MathError.Domain, "FunCft.kummerExtension",
          "Kummer extension degree n must be >= 2")
      else if pChar <> zeroI andalso IntInf.rem (IntInf.fromInt n, pChar) = zeroI then
        MathError.raiseError (MathError.Domain, "FunCft.kummerExtension",
          "Kummer degree n must be coprime to characteristic of F")
      else if F.isZero (fld, a) then
        MathError.raiseError (MathError.Domain, "FunCft.kummerExtension",
          "Kummer radicand a must be nonzero")
      else if not (F.isSeparable fld) then
        MathError.raiseError (MathError.Unsupported, "FunCft.kummerExtension",
          "Kummer extension requires a separable base function field")
      else
        let
          (* Check F contains primitive n-th roots of unity mu_n *)
          val () =
            case F.finiteFieldOpt fld of
              SOME ffCtx =>
                let
                  val qTilde = C.intInfPow (#order ffCtx, F.exactConstantDegree fld)
                in
                  if IntInf.rem (IntInf.- (qTilde, oneI), IntInf.fromInt n) <> zeroI then
                    MathError.raiseError (MathError.Unsupported, "FunCft.kummerExtension",
                      "exact constant field does not contain primitive " ^ Int.toString n ^ "-th roots of unity")
                  else ()
                end
            | NONE =>
                if n <> 2 then
                  MathError.raiseError (MathError.Unsupported, "FunCft.kummerExtension",
                    "non-global Kummer extension with n > 2 requires verified mu_n containment")
                else ()
          val () = FunFieldBudget.checkExtensionDegree (F.budget fld, "FunCft.kummerExtension", n * F.degree fld)
          (* Capelli-Kummer irreducibility test: a not in (F^x)^r for every prime r | n *)
          val {factors = nFacs, ...} = FactorInt.factorInt (IntInf.fromInt n)
          val () =
            List.app (fn (rInf, _) =>
              if isRthPowerInField (fld, IntInf.toInt rInf, a) then
                MathError.raiseError (MathError.NotIrreducible, "FunCft.kummerExtension",
                  "Z^n - a is reducible: radicand is an " ^ IntInf.toString rInf ^ "-th power in F")
              else ()) nFacs
          val relPoly = Vector.tabulate (n + 1, fn i =>
            if i = 0 then F.neg (fld, a)
            else if i = n then F.one fld
            else F.zero fld)
        in
          F.extend (fld, relPoly, genName)
        end
    end

  fun artinSchreierExtension (fld : 'a F.field, a : 'a F.elt, genName : string) : 'a F.tower_ext =
    let
      val pChar = #characteristic (#ring (F.baseCtx fld))
    in
      if pChar = zeroI then
        MathError.raiseError (MathError.Domain, "FunCft.artinSchreierExtension",
          "Artin-Schreier extension requires positive characteristic p > 0")
      else
        let
          val w1 = WR.create (F.budget fld, #ring (F.fieldCtx fld), pChar, 1)
          val aVec = WR.fromVector (w1, Vector.fromList [a])
        in
          WR.artinSchreierWittExtension (fld, aVec, genName)
        end
    end

  (* ---- Explicit realization of abelian class fields E / F ---- *)

  (* Find a monic irreducible polynomial of exact degree m over F_q (or K_tilde) *)
  fun findIrredPolyOverFq (ffCtx : 'a RingCtx.finite_field_ctx, m : int) : 'a PolyCtx.poly =
    let
      val r = #ring (#field ffCtx)
      val elems = enumBaseElems ffCtx
      val qInt = Vector.length elems
      val total = IntInf.toInt (C.intInfPow (#order ffCtx, m))
      fun search code =
        if code >= total then
          MathError.raiseError (MathError.Budget, "FunCft.explicitAbelianField",
            "failed to find irreducible constant polynomial of degree " ^ Int.toString m)
        else
          let
            fun build (i, rem, acc) =
              if i >= m then PolyCtx.normalize r (Vector.fromList (List.rev (#one r :: acc)))
              else build (i + 1, rem div qInt, Vector.sub (elems, rem mod qInt) :: acc)
            val cand = build (0, code, [])
          in
            if PolyCtx.isIrreducibleFiniteField ffCtx cand then cand
            else search (code + 1)
          end
    in
      search 1
    end

  (* Build defining polynomial over F for a cyclic quotient chi : Div_f(F) -> Z/mZ *)
  fun cyclicDefiningPoly
        (fld : 'a F.field,
         ffCtx : 'a RingCtx.finite_field_ctx,
         condDiv : 'a D.divisor,
         m : int,
         chiFn : 'a D.divisor -> IntInf.int) : 'a F.elt PolyCtx.poly =
    let
      val mInf = IntInf.fromInt m
      val pChar = #prime ffCtx
      val pInt = IntInf.toInt pChar
      val cDeg = F.exactConstantDegree fld
      val qTilde = C.intInfPow (#order ffCtx, cDeg)
      val bCtx = F.baseCtx fld
      val fpDecomp = baseFpDecomposition ffCtx
      val condTerms = D.toList condDiv
      val condLugs = List.map (fn (pl, e) => buildLocalUnitGroup (ffCtx, fpDecomp, pl, e)) condTerms
      (* Collect unramified test places coprime to condDiv *)
      val testPlaces =
        let
          val p1 = List.filter (fn pl => D.valuation (condDiv, pl) = 0) (P.placesOfDegree (fld, 1))
          val p2 =
            if List.length p1 >= 8 then []
            else List.filter (fn pl => D.valuation (condDiv, pl) = 0) (P.placesOfDegree (fld, 2))
        in
          p1 @ p2
        end
      (* Test whether chi is a pure constant-field extension: cond = 0 and chi(P) == deg(P) * c (mod m) *)
      val isPureConst =
        D.isZero condDiv andalso
        let
          val cg = CG.classGroup fld
          val allDeg0Zero = Vector.all (fn gDiv => IntInf.mod (chiFn gDiv, mInf) = zeroI) (#generators cg)
        in
          allDeg0Zero
        end
    in
      if isPureConst then
        if cDeg = 1 then
          let val irr = findIrredPolyOverFq (ffCtx, m) in
            Vector.map (fn c => F.fromBase (fld, c)) irr
          end
        else
          let
            val cf = F.exactConstantField fld
            val extFf = C.finiteFieldExtCtx (ffCtx, #minPoly cf)
            val irr = findIrredPolyOverFq (extFf, m)
            val genElt = #generator cf
            fun evalPolyInF (p : 'a PolyCtx.poly) : 'a F.elt =
              let
                fun go (k, acc) =
                  if k < 0 then acc
                  else go (k - 1, F.add (fld, F.mul (fld, acc, genElt), F.fromBase (fld, Vector.sub (p, k))))
              in
                go (PolyCtx.degree p, F.zero fld)
              end
          in
            Vector.map evalPolyInF irr
          end
      else if IntInf.rem (IntInf.- (qTilde, oneI), mInf) = zeroI then
        (* Cyclic Kummer realization: Z^m - a with exact local exponents & Frobenius matching *)
        let
          val (torsGen, _) = findConstantTorsionGen (fld, ffCtx)
          val zetaM = F.pow (fld, torsGen, IntInf.quot (IntInf.- (qTilde, oneI), mInf))
          (* Compute exact local exponent k_P in {0..m-1} at each P in supp(condDiv) *)
          fun liftLocalTame (idx : int, lug : 'a local_unit_group) : IntInf.int =
            let
              val resR = #ring (#resCtx lug)
              val targetSers =
                List.tabulate (List.length condLugs, fn j =>
                  let
                    val lj = List.nth (condLugs, j)
                    val rj = #ring (#resCtx lj)
                  in
                    Vector.tabulate (#exp lj, fn k =>
                      if k <> 0 then #zero rj
                      else if j = idx then #primRoot lj
                      else #one rj)
                  end)
              val alpha = crtLiftUnit (fld, condDiv, condLugs, targetSers)
              val chiU = IntInf.mod (chiFn (D.principalDivisor (fld, alpha)), mInf)
              (* Determine w_P such that primRoot^((q_P - 1)/m) = zetaM^w_P in kappa(P) *)
              val zetaP = P.evaluate (#place lug, zetaM)
              val lhs = RingCtx.pow resR (#primRoot lug, IntInf.quot (#tameOrder lug, mInf))
              fun findW (w, cur) =
                if w >= m then oneI
                else if #equal resR (cur, lhs) then IntInf.fromInt w
                else findW (w + 1, #mul resR (cur, zetaP))
              val wP = findW (0, #one resR)
              val {u = wInv, ...} = FactorInt.gcdExt (wP, mInf)
            in
              IntInf.mod (IntInf.* (chiU, wInv), mInf)
            end
          val localExps = List.tabulate (List.length condLugs, fn i =>
            (#place (List.nth (condLugs, i)), IntInf.toInt (liftLocalTame (i, List.nth (condLugs, i)))))
          val d0 = D.fromList (fld, localExps)
          val degD0 = D.degree d0
          val cg = CG.classGroup fld
          val picGrp = #group cg
          val picInvs = AbelianGroup.invariants picGrp
          val kPic = List.length picInvs
          val baseDeg1 =
            case P.placesOfDegree (fld, 1) of
              p0 :: _ => D.fromPlace p0
            | [] => D.zero fld
          val b0 = D.scale (~ (degD0 div m), baseDeg1)
          val targetClass = AbelianGroup.neg (picGrp, CG.divisorClass (cg, D.add (d0, D.scale (m, b0))))
          (* Enumerate all solutions x in Pic^0(F) to m * x = targetClass *)
          val invVec = Vector.fromList picInvs
          val tCoords = AbelianGroup.toCoords targetClass
          fun solveCoord (i : int) : IntInf.int list =
            let
              val di = Vector.sub (invVec, i)
              val ti = Vector.sub (tCoords, i)
              val {g = gVal, u, ...} = FactorInt.gcdExt (mInf, di)
            in
              if IntInf.rem (ti, gVal) <> zeroI then []
              else
                let
                  val step = IntInf.quot (di, gVal)
                  val x0 = IntInf.mod (IntInf.* (IntInf.quot (ti, gVal), u), step)
                in
                  List.tabulate (IntInf.toInt gVal, fn k => IntInf.+ (x0, IntInf.* (IntInf.fromInt k, step)))
                end
            end
          fun cartesian ([]) = [[]]
            | cartesian (xs :: rest) =
                let val tails = cartesian rest in
                  List.concat (List.map (fn x => List.map (fn tl => x :: tl) tails) xs)
                end
          val solCoordsList = cartesian (List.tabulate (kPic, solveCoord))
          (* Check candidate a in F^x against Frobenius symbol at all testPlaces (up to fixed unit scale s in (Z/mZ)^x) *)
          val unitsModM = List.filter (fn s => FactorInt.gcd (IntInf.fromInt s, mInf) = oneI)
                            (List.tabulate (m - 1, fn i => i + 1))
          fun matchesArtin (aCand : 'a F.elt) : bool =
            let
              fun frobExpAt (pl : 'a P.place) : IntInf.int option =
                case P.evaluateOpt (pl, aCand) of
                  NONE => NONE
                | SOME ev =>
                    let
                      val resCtx = P.residueFieldCtx pl
                      val resR = #ring resCtx
                    in
                      if #isZero resR ev then NONE
                      else
                        let
                          val qP = C.intInfPow (pChar, (#degree ffCtx) * P.residueDegree pl)
                          val sym = RingCtx.pow resR (ev, IntInf.quot (IntInf.- (qP, oneI), mInf))
                          val zP = P.evaluate (pl, zetaM)
                          fun findE (e, cur) =
                            if e >= m then NONE
                            else if #equal resR (cur, sym) then SOME (IntInf.fromInt e)
                            else findE (e + 1, #mul resR (cur, zP))
                        in
                          findE (0, #one resR)
                        end
                    end
              val observed = List.mapPartial (fn pl =>
                case frobExpAt pl of
                  SOME fExp => SOME (fExp, IntInf.mod (chiFn (D.fromPlace pl), mInf))
                | NONE => NONE) testPlaces
            in
              not (List.null observed) andalso
              List.exists (fn s =>
                let val sInf = IntInf.fromInt s in
                  List.all (fn (fE, cE) => IntInf.mod (IntInf.* (sInf, fE), mInf) = cE) observed
                end) unitsModM
            end
          fun trySolutions [] =
                MathError.raiseError (MathError.Unsupported, "FunCft.explicitAbelianField",
                  "failed to find Kummer generator matching Artin reciprocity")
            | trySolutions (csList :: rest) =
                let
                  val xElt = AbelianGroup.fromCoords (picGrp, Vector.fromList csList)
                  val bDiv = D.add (b0, MathMap.applyHom (#toDivisor cg, xElt))
                  val fullDiv = D.add (d0, D.scale (m, bDiv))
                in
                  case RR.isPrincipalDivisor fullDiv of
                    NONE => trySolutions rest
                  | SOME a0 =>
                      let
                        fun tryScale k =
                          if k >= m then NONE
                          else
                            let
                              val aCand = F.mul (fld, a0, F.pow (fld, torsGen, IntInf.fromInt k))
                            in
                              if matchesArtin aCand then SOME aCand else tryScale (k + 1)
                            end
                      in
                        case tryScale 0 of
                          SOME aBest =>
                            Vector.tabulate (m + 1, fn i =>
                              if i = 0 then F.neg (fld, aBest)
                              else if i = m then F.one fld
                              else F.zero fld)
                        | NONE => trySolutions rest
                      end
                end
        in
          trySolutions solCoordsList
        end
      else if m = pInt then
        (* Cyclic degree-p Artin-Schreier realization via Schmid's Explicit Reciprocity Law! *)
        let
          val fpField = #fpField fpDecomp
          val fpCtx = #fpCtx fpDecomp
          val fpR = #ring fpCtx
          val fDeg = #degree ffCtx
          val fqBasis = #fqBasis fpDecomp
          val poleTerms = List.mapPartial (fn (pl, e) => if e >= 2 then SOME (pl, e - 1) else NONE) condTerms
          val dPole =
            if not (List.null poleTerms) then D.fromList (fld, poleTerms)
            else
              (* Unramified Artin-Schreier on g >= 1: allow pole of order p at a base place *)
              case P.placesOfDegree (fld, 1) of
                p0 :: _ => D.scale (pInt, D.fromPlace p0)
              | [] => D.zero fld
          val rr = RR.riemannRochSpace dPole
          val basisVec = #basis rr
          val dim = #dim rr
          val numFpVars = dim * fDeg
          val fpBasisElts = Vector.tabulate (numFpVars, fn idx =>
            let
              val bi = Vector.sub (basisVec, idx div fDeg)
              val sc = Vector.sub (fqBasis, idx mod fDeg)
            in
              F.mul (fld, F.fromBase (fld, sc), bi)
            end)
          (* Trace Tr_{kappa(P)/F_p}(x) as FiniteField.elt in F_p *)
          fun resTraceToFp (pl : 'a P.place, x : 'a P.res_elt) : FiniteField.elt =
            let
              val trK = P.residueTrace (pl, x)
              (* Trace from F_q to F_p: sum_{i=0}^{fDeg-1} trK^(p^i) *)
              val baseR = #ring (#field ffCtx)
              fun sumFrob (i, acc) =
                if i >= fDeg then acc
                else sumFrob (i + 1, #add baseR (acc, #frobenius ffCtx (trK, i)))
              val trP = sumFrob (0, #zero baseR)
              val digs = #toFpCoords fpDecomp trP
            in
              FiniteField.ofInt (fpField, Vector.sub (digs, 0))
            end
          (* Build Schmid reciprocity linear equations:
             1) Local wild equations: Tr(res_P(a * du/u)) = s * chi(iota(u))
             2) Unramified Frobenius equations: Tr(a mod Q) = s * chi(Q) *)
          val localEqs : (FiniteField.elt vector * IntInf.int) list =
            let
              fun forPlace (idx : int, lug : 'a local_unit_group) =
                let
                  val pl = #place lug
                  val e = #exp lug
                  val resCtx = #resCtx lug
                  val resR = #ring resCtx
                  val fpDim = #fpDim lug
                  val fpB = #fpBasis lug
                  val wildSpecs = #wildSpecs lug
                  val numW = Vector.length wildSpecs
                  fun forWild wIdx =
                    let
                      val (k, j, _) = Vector.sub (wildSpecs, wIdx)
                      val bj = Vector.sub (fpB, j)
                      val uSer = Vector.tabulate (e, fn i =>
                        if i = 0 then #one resR
                        else if i = k then bj
                        else #zero resR)
                      (* Lift uSer to global element and evaluate chi(iota(u)) *)
                      val targetSers = List.tabulate (List.length condLugs, fn lIdx =>
                        if lIdx = idx then uSer
                        else
                          let
                            val lj = List.nth (condLugs, lIdx)
                            val rj = #ring (#resCtx lj)
                          in
                            Vector.tabulate (#exp lj, fn i => if i = 0 then #one rj else #zero rj)
                          end)
                      val alphaU = crtLiftUnit (fld, condDiv, condLugs, targetSers)
                      val rhsChi = IntInf.mod (chiFn (D.principalDivisor (fld, alphaU)), mInf)
                      (* Compute du/u = (k * bj * t^(k-1)) / (1 + bj * t^k) in kappa(P)[[t]]/(t^(e-1)) *)
                      val duSer = Vector.tabulate (e, fn i =>
                        if i = k - 1 then #mul resR (#fromInt resR (IntInf.fromInt k), bj)
                        else #zero resR)
                      val uInv = truncInv (resCtx, e, uSer)
                      val dlogU = truncMul (resR, e, duSer, uInv)
                      val coeffCol = Vector.tabulate (numFpVars, fn vIdx =>
                        let
                          val av = Vector.sub (fpBasisElts, vIdx)
                          val va = P.valuation (pl, av)
                          val precA = Int.max (1, e - va)
                          val aSer = P.expandAtPlace (pl, av, precA)
                          (* Residue [t^(-1)] (aSer * dlogU) = sum_{r=0}^{e-2} [t^(-1 - r)] aSer * dlogU[r] *)
                          fun sumRes (r, acc) =
                            if r >= e - 1 then acc
                            else
                              let
                                val dTerm = Vector.sub (dlogU, r)
                              in
                                if #isZero resR dTerm then sumRes (r + 1, acc)
                                else
                                  let val aCoeff = PowerSeries.coeff resR (aSer, ~1 - r) in
                                    sumRes (r + 1, #add resR (acc, #mul resR (aCoeff, dTerm)))
                                  end
                              end
                        in
                          resTraceToFp (pl, sumRes (0, #zero resR))
                        end)
                    in
                      (coeffCol, IntInf.mod (IntInf.~ rhsChi, mInf))
                    end
                in
                  List.tabulate (numW, forWild)
                end
            in
              List.concat (List.tabulate (List.length condLugs, fn i => forPlace (i, List.nth (condLugs, i))))
            end
          val unramEqs : (FiniteField.elt vector * IntInf.int) list =
            List.mapPartial (fn pl =>
              if D.valuation (dPole, pl) > 0 then NONE
              else
                let
                  val rhsChi = IntInf.mod (chiFn (D.fromPlace pl), mInf)
                  val col = Vector.tabulate (numFpVars, fn vIdx =>
                    resTraceToFp (pl, P.evaluate (pl, Vector.sub (fpBasisElts, vIdx))))
                in
                  SOME (col, rhsChi)
                end) testPlaces
          val allEqs = localEqs @ unramEqs
          val numEqs = List.length allEqs
          val eqMat = Vector.tabulate (numFpVars, fn i =>
            Vector.tabulate (numEqs, fn j => Vector.sub (#1 (List.nth (allEqs, j)), i)))
          (* Try sign s in {1, ..., p - 1} for rhs = s * chi (all give the exact same extension!) *)
          fun trySign s =
            if s >= pInt then
              MathError.raiseError (MathError.Unsupported, "FunCft.explicitAbelianField",
                "Artin-Schreier Schmid reciprocity system had no solution")
            else
              let
                val rhsVec = Vector.tabulate (numEqs, fn j =>
                  FiniteField.ofInt (fpField, IntInf.mod (IntInf.* (IntInf.fromInt s, #2 (List.nth (allEqs, j))), pChar)))
              in
                case MatCtx.inverseImage fpCtx (eqMat, Vector.fromList [rhsVec]) of
                  NONE => trySign (s + 1)
                | SOME sol =>
                    let
                      val solRow = Vector.sub (sol, 0)
                      fun buildA (i, acc) =
                        if i >= numFpVars then acc
                        else
                          let
                            val ci = Vector.sub (solRow, i)
                            val cDig =
                              let val cs = FiniteField.toCoeffs (fpField, ci) in
                                if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
                              end
                          in
                            if cDig = zeroI then buildA (i + 1, acc)
                            else buildA (i + 1, F.add (fld, acc,
                              F.mul (fld, F.fromBase (fld, #fromInt (#ring bCtx) cDig), Vector.sub (fpBasisElts, i))))
                          end
                      val aSol = buildA (0, F.zero fld)
                    in
                      Vector.tabulate (pInt + 1, fn i =>
                        if i = 0 then F.neg (fld, aSol)
                        else if i = 1 then F.neg (fld, F.one fld)
                        else if i = pInt then F.one fld
                        else F.zero fld)
                    end
              end
          val _ = fpR
        in
          trySign 1
        end
      else if F.degree fld = 1 andalso cDeg = 1 then
        (* Rational base F = F_q(x) with non-Kummer non-p cyclic degree m:
           Realize as subfield of the Carlitz ray class field F_q(x)(Lambda[a]) via Gaussian periods! *)
        let
          val finCond = D.toList (D.finitePart condDiv)
          val baseR = #ring bCtx
          val modPoly = List.foldl (fn ((pl, e), acc) =>
            PolyCtx.mul baseR (acc, C.polyPow baseR (P.basePoly pl, e))) (C.onePoly bCtx) finCond
        in
          if PolyCtx.degree modPoly < 1 then
            MathError.raiseError (MathError.Unsupported, "FunCft.explicitAbelianField",
              "non-Kummer cyclic extension requires non-trivial finite conductor or constant extension")
          else
            let
              val carlitzF = DM.carlitzRayClassField (F.budget fld, ffCtx, modPoly, {xName = "x", yName = "lam"})
              val dCarl = F.degree carlitzF
            in
              if dCarl = m then
                (* Full Carlitz cyclotomic field matches degree m directly! *)
                Vector.map (fn rf => F.fromRatFunc (fld, rf)) (F.definingPoly carlitzF)
              else if dCarl mod m = 0 then
                (* Take Gaussian period sum_{b in H} C_b(lam) over kernel H <= (F_q[T]/modPoly)^* of chi *)
                let
                  val cm = DM.carlitz (ffCtx, "x")
                  val lam = F.gen carlitzF
                  val xC = F.baseGen carlitzF
                  val degM = PolyCtx.degree modPoly
                  val elems = enumBaseElems ffCtx
                  val qInt = Vector.length elems
                  val total = IntInf.toInt (C.intInfPow (#order ffCtx, degM))
                  fun evalPolyAtX (p : 'a PolyCtx.poly) : 'a F.elt =
                    let
                      fun go (k, acc) =
                        if k < 0 then acc
                        else go (k - 1, F.add (carlitzF, F.mul (carlitzF, acc, xC), F.fromBase (carlitzF, Vector.sub (p, k))))
                    in
                      go (PolyCtx.degree p, F.zero carlitzF)
                    end
                  fun evalCarlitzAtLam (bPoly : 'a PolyCtx.poly) : 'a F.elt =
                    let
                      val oreP = DM.evalPolyAction (cm, bPoly)
                      val coeffs = DM.oreToCoeffs oreP
                      val qOrd = #order ffCtx
                      fun go (i, lamPow, acc) =
                        if i >= Vector.length coeffs then acc
                        else
                          let
                            val ciRF = Vector.sub (coeffs, i)
                            val ciF = F.divF (carlitzF, evalPolyAtX (RatFunc.numerator ciRF), evalPolyAtX (RatFunc.denominator ciRF))
                            val term = F.mul (carlitzF, ciF, lamPow)
                          in
                            if i + 1 >= Vector.length coeffs then F.add (carlitzF, acc, term)
                            else go (i + 1, F.pow (carlitzF, lamPow, qOrd), F.add (carlitzF, acc, term))
                          end
                    in
                      go (0, lam, F.zero carlitzF)
                    end
                  (* Sum C_b(lam) over all b mod modPoly coprime to modPoly with chi(div_fin(b)) = 0 *)
                  fun sumKernel (code, acc) =
                    if code >= total then acc
                    else
                      let
                        fun build (i, rem, cs) =
                          if i >= degM then PolyCtx.normalize baseR (Vector.fromList (List.rev cs))
                          else build (i + 1, rem div qInt, Vector.sub (elems, rem mod qInt) :: cs)
                        val bPoly = build (0, code, [])
                      in
                        if PolyCtx.degree bPoly < 0 orelse PolyCtx.degree (PolyCtx.gcd bCtx (bPoly, modPoly)) > 0 then
                          sumKernel (code + 1, acc)
                        else
                          let
                            val bElt = F.fromBasePoly (fld, bPoly)
                            val bDiv = D.finitePart (D.principalDivisor (fld, bElt))
                          in
                            if IntInf.mod (chiFn bDiv, mInf) = zeroI then
                              sumKernel (code + 1, F.add (carlitzF, acc, evalCarlitzAtLam bPoly))
                            else
                              sumKernel (code + 1, acc)
                          end
                      end
                  val period = sumKernel (1, F.zero carlitzF)
                  val mp = F.minPoly (carlitzF, period)
                in
                  if PolyCtx.degree mp = m then
                    Vector.map (fn rf => F.fromRatFunc (fld, rf)) mp
                  else
                    MathError.raiseError (MathError.Unsupported, "FunCft.explicitAbelianField",
                      "Carlitz Gaussian period generated smaller subfield than expected")
                end
              else
                MathError.raiseError (MathError.Unsupported, "FunCft.explicitAbelianField",
                  "abelian extension degree does not divide Carlitz cyclotomic degree")
            end
        end
      else
        MathError.raiseError (MathError.Unsupported, "FunCft.explicitAbelianField",
          "non-Kummer non-Artin-Schreier cyclic realization over genus >= 1 requires constant base extension")
    end

  fun explicitAbelianField (ext : 'a abelian_ext, genName : string) : 'a F.tower_ext =
    let
      val fld = #baseField ext
      val ffCtx = requireGlobalSeparable ("FunCft.explicitAbelianField", fld)
      val deg = #degree ext
      val () = FunFieldBudget.checkExtensionDegree (F.budget fld, "FunCft.explicitAbelianField", deg * F.degree fld)
      val galGrp = #galoisGroup ext
      val invs = AbelianGroup.invariants galGrp
      val kGal = List.length invs
    in
      if deg = 1 orelse kGal = 0 then
        (* Trivial degree-1 extension *)
        let
          val trivPoly = Vector.fromList [F.neg (fld, F.one fld), F.one fld]
        in
          F.extend (fld, trivPoly, genName)
        end
      else
        let
          val condDiv = #conductor ext
          (* Decompose G into cyclic factors Z/d_i Z (split into prime powers when composite),
             build each cyclic polynomial over F, and compose the tower step-by-step! *)
          val cyclicComponents : (int * ('a D.divisor -> IntInf.int)) list =
            List.concat (List.tabulate (kGal, fn i =>
              let
                val di = List.nth (invs, i)
                val {factors = facs, ...} = FactorInt.factorInt di
              in
                List.map (fn (pr, e) =>
                  let
                    val pp = C.intInfPow (pr, e)
                    val ppInt = IntInf.toInt pp
                    fun chi d = IntInf.mod (Vector.sub (AbelianGroup.toCoords (artinMap (ext, d)), i), pp)
                  in
                    (ppInt, chi)
                  end) facs
              end))
          val relPolys = List.map (fn (m, chiFn) =>
            cyclicDefiningPoly (fld, ffCtx, condDiv, m, chiFn)) cyclicComponents
          val idHom = MathMap.identityHom (MathMap.FieldHom, #name (#ring (F.fieldCtx fld)))
          val totalSteps = List.length relPolys
          fun composeSteps ([], _, curF, curEmb, lastGen) =
                {baseField = fld,
                 extField = curF,
                 embed = curEmb,
                 relGen = lastGen,
                 relDegree = deg}
            | composeSteps (pBase :: rest, stepIdx, curF, curEmb, _) =
                let
                  val pLifted = Vector.map (fn c => MathMap.applyHom (curEmb, c)) pBase
                  val nm = if stepIdx = totalSteps - 1 then genName else genName ^ "_" ^ Int.toString stepIdx
                  val stepTower = F.extend (curF, pLifted, nm)
                  val nextEmb = MathMap.composeHom (curEmb, #embed stepTower)
                in
                  composeSteps (rest, stepIdx + 1, #extField stepTower, nextEmb, #relGen stepTower)
                end
        in
          composeSteps (relPolys, 0, fld, idHom, F.one fld)
        end
    end
end
