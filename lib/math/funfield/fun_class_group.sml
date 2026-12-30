(* Global function field divisor class groups `Pic^0(F / F_q)`, `L`-polynomials
   and zeta functions via place counts and functional equation, principal
   divisor testing, and `S`-unit groups with exact regulators.

   Implements: FUN_CLASS_GROUP *)

structure FunClassGroup :> FUN_CLASS_GROUP =
struct
  structure C = FunFieldCoreInternal
  structure F = AlgFunField
  structure O = FunOrder
  structure P = Places
  structure D = Divisor
  structure RR = RiemannRoch

  type 'a class_group = {
    field : 'a F.field,
    group : AbelianGroup.t,
    classNumber : IntInf.int,
    generators : 'a D.divisor vector,
    toDivisor : (AbelianGroup.elt, 'a D.divisor) MathMap.hom,
    fromDivisor : ('a D.divisor, AbelianGroup.elt) MathMap.hom
  }

  type zeta_data = {
    constFieldOrder : IntInf.int,
    genus : int,
    lPoly : IntPoly.t,
    denPoly : IntPoly.t,
    classNumber : IntInf.int
  }

  type 'a s_unit_group = {
    field : 'a F.field,
    places : 'a P.place vector,
    group : AbelianGroup.t,
    fundamentalUnits : 'a F.elt vector,
    torsionGen : 'a F.elt,
    regulator : IntInf.int,
    toElement : (AbelianGroup.elt, 'a F.elt) MathMap.hom
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  fun requireGlobalSeparable (oper : string, fld : 'a F.field) : 'a RingCtx.finite_field_ctx =
    if not (F.isSeparable fld) then
      MathError.raiseError (MathError.Unsupported, oper,
        "operation requires a separable function field")
    else
      case F.finiteFieldOpt fld of
        SOME ffCtx => ffCtx
      | NONE =>
          MathError.raiseError (MathError.Unsupported, oper,
            "operation requires a global function field over a finite field")

  (* ---- Fast Kummer-Dedekind place counting over F_q ---- *)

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

  (* Enumerate all monic irreducible polynomials of exact degree k >= 1 over F_q *)
  fun enumMonicIrreds (bdg : FunFieldBudget.t, oper : string, ffCtx : 'a RingCtx.finite_field_ctx, k : int)
        : 'a PolyCtx.poly list =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val q = #order ffCtx
      val totalCount = C.intInfPow (q, k)
      val maxBudgetInf = IntInf.fromInt (#maxPlaces bdg)
      val () =
        if IntInf.> (totalCount, IntInf.* (maxBudgetInf, IntInf.fromInt 16)) then
          FunFieldBudget.checkPlaces (bdg, oper, #maxPlaces bdg + 1)
        else ()
      val totalInt = IntInf.toInt totalCount
      val allElems = enumBaseElems ffCtx
      val qInt = Vector.length allElems
      fun buildPoly (code : int) : 'a PolyCtx.poly =
        let
          fun loop (i, rem, acc) =
            if i >= k then PolyCtx.normalize r (Vector.fromList (List.rev (#one r :: acc)))
            else loop (i + 1, rem div qInt, Vector.sub (allElems, rem mod qInt) :: acc)
        in
          loop (0, code, [])
        end
      fun hasRootInBase (poly : 'a PolyCtx.poly) : bool =
        let
          fun chk i =
            if i >= qInt then false
            else if #isZero r (PolyCtx.eval r (poly, Vector.sub (allElems, i))) then true
            else chk (i + 1)
        in
          chk 0
        end
      fun isIrred (poly : 'a PolyCtx.poly) : bool =
        if k = 1 then true
        else if k = 2 orelse k = 3 then not (hasRootInBase poly)
        else PolyCtx.isIrreducibleFiniteField ffCtx poly
      fun collect (code, foundCount, acc) =
        if code >= totalInt then List.rev acc
        else
          let val poly = buildPoly code in
            if isIrred poly then
              let val nextCount = foundCount + 1 in
                FunFieldBudget.checkPlaces (bdg, oper, nextCount);
                collect (code + 1, nextCount, poly :: acc)
              end
            else
              collect (code + 1, foundCount, acc)
          end
    in
      collect (0, 0, [])
    end

  (* Square-free radical of polynomial h over finite field extCtx of size qKappa and char pChar,
     given inverse Frobenius p-th root callback invFrob : 'e -> 'e. *)
  fun sqfRadicalOverFin
        (extCtx : 'e RingCtx.field_ctx, pChar : IntInf.int, invFrob : 'e -> 'e, h0 : 'e PolyCtx.poly)
        : 'e PolyCtx.poly =
    let
      val extR = #ring extCtx
      val pInt = IntInf.toInt pChar
      fun go (h : 'e PolyCtx.poly) : 'e PolyCtx.poly =
        let
          val hNorm = PolyCtx.normalize extR h
        in
          if PolyCtx.degree hNorm <= 0 then C.onePoly extCtx
          else
            let
              val hMonic = PolyCtx.makeMonic extCtx hNorm
              val hDeriv = PolyCtx.deriv extR hMonic
              val g = PolyCtx.gcd extCtx (hMonic, hDeriv)
            in
              if PolyCtx.degree g <= 0 then hMonic
              else
                let
                  val (w, _) = PolyCtx.divRem extCtx (hMonic, g)
                  val wMonic = PolyCtx.makeMonic extCtx w
                  fun stripW curG =
                    let val d = PolyCtx.gcd extCtx (curG, wMonic) in
                      if PolyCtx.degree d <= 0 then curG
                      else stripW (#1 (PolyCtx.divRem extCtx (curG, d)))
                    end
                  val pPart = stripW g
                in
                  if PolyCtx.degree pPart <= 0 then wMonic
                  else
                    let
                      val degP = PolyCtx.degree pPart div pInt
                      val pRoot = PolyCtx.normalize extR (Vector.tabulate (degP + 1, fn i =>
                        invFrob (Vector.sub (pPart, i * pInt))))
                    in
                      PolyCtx.mul extR (wMonic, go pRoot)
                    end
                end
            end
        end
    in
      go h0
    end

  (* Count exact number of distinct irreducible factors of degree targetDeg of h over finite field of size qKappa *)
  fun countIrredFactorsOfDeg
        (extCtx : 'e RingCtx.field_ctx,
         pChar : IntInf.int,
         qKappa : IntInf.int,
         invFrob : 'e -> 'e,
         h0 : 'e PolyCtx.poly,
         targetDeg : int) : int =
    let
      val extR = #ring extCtx
      val rad = sqfRadicalOverFin (extCtx, pChar, invFrob, h0)
      val yPoly = C.xPoly extCtx
      fun ddfLoop (degF : int, cur : 'e PolyCtx.poly, yPow : 'e PolyCtx.poly) : int =
        if PolyCtx.degree cur < targetDeg then 0
        else if degF > targetDeg then 0
        else
          let
            val yPowNext = PolyCtx.powMod extCtx (yPow, qKappa, cur)
            val diff = PolyCtx.sub extR (yPowNext, yPoly)
            val g = PolyCtx.gcd extCtx (diff, cur)
            val degG = PolyCtx.degree g
          in
            if degF = targetDeg then
              if degG <= 0 then 0 else degG div targetDeg
            else
              let
                val nextCur = if degG <= 0 then cur else #1 (PolyCtx.divRem extCtx (cur, g))
              in
                if PolyCtx.degree nextCur < targetDeg then 0
                else ddfLoop (degF + 1, nextCur, #2 (PolyCtx.divRem extCtx (yPowNext, nextCur)))
              end
          end
    in
      ddfLoop (1, rad, yPoly)
    end

  fun numberOfPlacesOfDegree (fld : 'a F.field, d : int) : IntInf.int =
    if d < 1 then
      MathError.raiseError (MathError.Domain, "FunClassGroup.numberOfPlacesOfDegree",
        "place degree must be >= 1")
    else
      let
        val ffCtx = requireGlobalSeparable ("FunClassGroup.numberOfPlacesOfDegree", fld)
        val bdg = F.budget fld
        val bCtx = F.baseCtx fld
        val r = #ring bCtx
        val pChar = #prime ffCtx
        val qBase = #order ffCtx
        val cDeg = F.exactConstantDegree fld
        val targetBaseDeg = d * cDeg
        val n = F.degree fld
        val infCount = List.length (List.filter (fn pl => P.degree pl = d) (P.infinitePlaces fld))
        val ordFin = O.maximalOrderFinite fld
        val idxPoly = O.index ordFin
        val intDef = F.integralDefiningPoly fld
        val invFrobBase = fn c => #frobenius ffCtx (c, #degree ffCtx - 1)
        fun countAbovePrime (k : int, targetF : int, p : 'a PolyCtx.poly) : int =
          let
            val (_, remIdx) = PolyCtx.divRem bCtx (idxPoly, p)
          in
            if C.polyIsZero remIdx then
              (* Prime divides index [O_fin : O_eq]: use exact Round-2 prime decomposition *)
              let val facs = O.decomposePrime (ordFin, p) in
                List.length (List.filter (fn pf => #inertiaDeg pf = targetF) facs)
              end
            else if k = 1 then
              (* Fast path: p(x) = x - a, kappa(p) = F_q directly *)
              let
                val aVal = #neg r (Vector.sub (p, 0))
                val fBar = PolyCtx.normalize r (Vector.map (fn ci => PolyCtx.eval r (ci, aVal)) intDef)
              in
                countIrredFactorsOfDeg (bCtx, pChar, qBase, invFrobBase, fBar, targetF)
              end
            else
              (* General Kummer-Dedekind over kappa(p) = F_q[x]/(p(x)) *)
              let
                val extCtx = PolyCtx.algExtFieldCtx bCtx (p, "a")
                val extR = #ring extCtx
                val qKappa = C.intInfPow (qBase, k)
                val invPExp = IntInf.quot (qKappa, pChar)
                fun invFrobExt c = PolyCtx.powMod bCtx (c, invPExp, p)
                val fBar = PolyCtx.normalize extR (Vector.map (fn ci => #2 (PolyCtx.divRem bCtx (ci, p))) intDef)
              in
                countIrredFactorsOfDeg (extCtx, pChar, qKappa, invFrobExt, fBar, targetF)
              end
          end
        fun loopK (k : int, acc : IntInf.int) : IntInf.int =
          if k > targetBaseDeg then acc
          else if targetBaseDeg mod k <> 0 orelse (targetBaseDeg div k) > n then
            loopK (k + 1, acc)
          else
            let
              val targetF = targetBaseDeg div k
              val irreds = enumMonicIrreds (bdg, "FunClassGroup.numberOfPlacesOfDegree", ffCtx, k)
              val cntK = List.foldl (fn (p, s) => s + countAbovePrime (k, targetF, p)) 0 irreds
            in
              loopK (k + 1, IntInf.+ (acc, IntInf.fromInt cntK))
            end
      in
        loopK (1, IntInf.fromInt infCount)
      end

  (* ---- Zeta function and L-polynomial ---- *)

  fun zetaFunction (fld : 'a F.field) : zeta_data =
    let
      val ffCtx = requireGlobalSeparable ("FunClassGroup.zetaFunction", fld)
      val cDeg = F.exactConstantDegree fld
      val qTilde = C.intInfPow (#order ffCtx, cDeg)
      val g = F.genus fld
      val denPoly = IntPoly.fromCoeffs (Vector.fromList [oneI, IntInf.~ (IntInf.+ (qTilde, oneI)), qTilde])
    in
      if g = 0 then
        {constFieldOrder = qTilde,
         genus = 0,
         lPoly = IntPoly.one,
         denPoly = denPoly,
         classNumber = oneI}
      else
        let
          (* Exact place counts B_1, ..., B_g *)
          val bCounts = Vector.tabulate (g, fn idx => numberOfPlacesOfDegree (fld, idx + 1))
          (* N_m = sum_{d | m} d * B_d and S_m = N_m - (1 + q_tilde^m) *)
          val sVals = Vector.tabulate (g, fn idx =>
            let
              val m = idx + 1
              fun sumDivs (d, acc) =
                if d > m then acc
                else if m mod d = 0 then
                  sumDivs (d + 1, IntInf.+ (acc, IntInf.* (IntInf.fromInt d, Vector.sub (bCounts, d - 1))))
                else sumDivs (d + 1, acc)
              val nm = sumDivs (1, zeroI)
            in
              IntInf.- (nm, IntInf.+ (oneI, C.intInfPow (qTilde, m)))
            end)
          (* Newton recurrence: k * a_k = sum_{j=1}^k S_j * a_{k - j} for 1 <= k <= g *)
          val aArr = Array.array (2 * g + 1, zeroI)
          val () = Array.update (aArr, 0, oneI)
          fun computeA k =
            if k > g then ()
            else
              let
                fun sumJ (j, acc) =
                  if j > k then acc
                  else
                    let
                      val sj = Vector.sub (sVals, j - 1)
                      val akj = Array.sub (aArr, k - j)
                    in
                      sumJ (j + 1, IntInf.+ (acc, IntInf.* (sj, akj)))
                    end
                val num = sumJ (1, zeroI)
                val (ak, rem) = IntInf.quotRem (num, IntInf.fromInt k)
              in
                if rem <> zeroI then
                  MathError.raiseError (MathError.Singular, "FunClassGroup.lPolynomial",
                    "L-polynomial Newton recurrence yielded non-integer coefficient")
                else
                  (Array.update (aArr, k, ak);
                   computeA (k + 1))
              end
          val () = computeA 1
          (* Functional equation: a_{2g - i} = q_tilde^(g - i) * a_i for 0 <= i < g *)
          fun fillSym i =
            if i >= g then ()
            else
              (Array.update (aArr, 2 * g - i, IntInf.* (C.intInfPow (qTilde, g - i), Array.sub (aArr, i)));
               fillSym (i + 1))
          val () = fillSym 0
          val lPoly = IntPoly.fromCoeffs (Array.vector aArr)
          val hF = IntPoly.eval (lPoly, oneI)
        in
          {constFieldOrder = qTilde,
           genus = g,
           lPoly = lPoly,
           denPoly = denPoly,
           classNumber = hF}
        end
    end

  fun lPolynomial (fld : 'a F.field) : IntPoly.t = #lPoly (zetaFunction fld)

  fun classNumber (fld : 'a F.field) : IntInf.int = #classNumber (zetaFunction fld)

  (* ---- Reduced arithmetic in Pic^0(F) and Pohlig-Hellman / BSGS discrete log ---- *)

  (* Canonical reduced degree-0 representative relative to positive-degree baseEff:
     D ~ reduced + shift * baseEff. When deg(baseEff) = 1, this representative is
     100% unique per divisor class in Pic^0(F)! *)
  fun reduceDeg0 (baseEff : 'a D.divisor, d : 'a D.divisor) : 'a D.divisor =
    let
      val {reduced, shift, ...} = RR.reduction (d, baseEff)
    in
      D.add (reduced, D.scale (shift, baseEff))
    end

  fun addRed (baseEff : 'a D.divisor, d1 : 'a D.divisor, d2 : 'a D.divisor) : 'a D.divisor =
    reduceDeg0 (baseEff, D.add (d1, d2))

  fun negRed (baseEff : 'a D.divisor, d : 'a D.divisor) : 'a D.divisor =
    reduceDeg0 (baseEff, D.neg d)

  fun scaleRed (fld : 'a F.field, baseEff : 'a D.divisor, k : IntInf.int, d : 'a D.divisor) : 'a D.divisor =
    let
      fun powPos (base, n, acc) =
        if n = zeroI then acc
        else
          let val acc' = if IntInf.rem (n, twoI) = oneI then addRed (baseEff, acc, base) else acc in
            if n = oneI then acc'
            else powPos (addRed (baseEff, base, base), IntInf.quot (n, twoI), acc')
          end
    in
      if k = zeroI then D.zero fld
      else if IntInf.< (k, zeroI) then powPos (negRed (baseEff, d), IntInf.~ k, D.zero fld)
      else powPos (d, k, D.zero fld)
    end

  fun isPrincipalRed (isUniqueCanon : bool, dRed : 'a D.divisor) : bool =
    if isUniqueCanon then D.isZero dRed
    else Option.isSome (RR.isPrincipalDivisor dRed)

  (* Pure immutable balanced-ish sorted array lookup for canonical reduced divisors *)
  fun sortDivPairs (pairs : ('a D.divisor * 'b) list) : ('a D.divisor * 'b) vector =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case D.compare (#1 x, #1 y) of
              GREATER => y :: merge (x :: xs, ys)
            | _ => x :: merge (xs, y :: ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort xs =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (l, r) = split (xs, [], [])
            in
              merge (msort l, msort r)
            end
    in
      Vector.fromList (msort pairs)
    end

  fun lookupDivVec (vec : ('a D.divisor * 'b) vector, target : 'a D.divisor) : 'b option =
    let
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = (lo + hi) div 2
            val (k, v) = Vector.sub (vec, mid)
          in
            case D.compare (target, k) of
              LESS => bsearch (lo, mid - 1)
            | GREATER => bsearch (mid + 1, hi)
            | EQUAL => SOME v
          end
    in
      bsearch (0, Vector.length vec - 1)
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

  (* Meet-in-the-middle BSGS for exact discrete logarithm in an elementary abelian
     p-group <B_0, ..., B_{s-1}> of order p^s inside Pic^0(F).
     Returns SOME (c_0, ..., c_{s-1}) in {0, ..., p-1}^s if target in span, else NONE. *)
  fun dlogElementaryP
        (fld : 'a F.field,
         baseEff : 'a D.divisor,
         isUniqueCanon : bool,
         p : IntInf.int,
         basisDivs : 'a D.divisor vector,
         target : 'a D.divisor) : IntInf.int vector option =
    let
      val s = Vector.length basisDivs
    in
      if s = 0 then
        if isPrincipalRed (isUniqueCanon, target) then SOME (Vector.fromList []) else NONE
      else
        let
          (* Split basis into left half (indices 0..splitIdx-1) and right half (splitIdx..s-1),
             further splitting a single generator if s = 1 (standard Shanks BSGS!). *)
          fun enumerateBox (divs : 'a D.divisor vector, bounds : int vector)
                : ('a D.divisor * int vector) list =
            let
              val m = Vector.length divs
              fun go (i, curDiv, coordsRev, acc) =
                if i >= m then (curDiv, Vector.fromList (List.rev coordsRev)) :: acc
                else
                  let
                    val b = Vector.sub (bounds, i)
                    val di = Vector.sub (divs, i)
                    fun step (k, cur, a) =
                      if k >= b then a
                      else
                        let val a' = go (i + 1, cur, k :: coordsRev, a) in
                          if k + 1 >= b then a'
                          else step (k + 1, addRed (baseEff, cur, di), a')
                        end
                  in
                    step (0, curDiv, acc)
                  end
            in
              go (0, D.zero fld, [], [])
            end
          val pInt = IntInf.toInt p
        in
          if s = 1 then
            (* Classic Shanks BSGS for cyclic group of prime order p *)
            let
              val g0 = Vector.sub (basisDivs, 0)
              val m = IntInf.toInt (ceilSqrtInf p)
              val babies =
                let
                  fun build (j, cur, acc) =
                    if j >= m then acc
                    else build (j + 1, addRed (baseEff, cur, g0), (cur, j) :: acc)
                in
                  build (0, D.zero fld, [])
                end
              val babyTbl = sortDivPairs babies
              val negMG = scaleRed (fld, baseEff, IntInf.~ (IntInf.fromInt m), g0)
              fun lookupBaby cur =
                if isUniqueCanon then lookupDivVec (babyTbl, cur)
                else
                  case List.find (fn (bd, _) => Option.isSome (RR.isPrincipalDivisor (D.sub (cur, bd)))) babies of
                    SOME (_, j) => SOME j
                  | NONE => NONE
              fun giant (i, cur) =
                if i >= m then NONE
                else
                  case lookupBaby cur of
                    SOME j =>
                      let val ans = i * m + j in
                        if ans < pInt then SOME (Vector.fromList [IntInf.fromInt ans]) else NONE
                      end
                  | NONE => giant (i + 1, addRed (baseEff, cur, negMG))
            in
              giant (0, target)
            end
          else
            (* Multi-generator meet-in-the-middle: split s generators into left s1 and right s - s1 *)
            let
              val s1 = s div 2
              val s2 = s - s1
              val leftDivs = Vector.tabulate (s1, fn i => Vector.sub (basisDivs, i))
              val rightDivs = Vector.tabulate (s2, fn i => Vector.sub (basisDivs, s1 + i))
              val leftBounds = Vector.tabulate (s1, fn _ => pInt)
              val rightBounds = Vector.tabulate (s2, fn _ => pInt)
              val leftList = enumerateBox (leftDivs, leftBounds)
              val leftTbl = sortDivPairs leftList
              val rightList = enumerateBox (rightDivs, rightBounds)
              fun lookupLeft cur =
                if isUniqueCanon then lookupDivVec (leftTbl, cur)
                else
                  case List.find (fn (ld, _) => Option.isSome (RR.isPrincipalDivisor (D.sub (cur, ld)))) leftList of
                    SOME (_, cs) => SOME cs
                  | NONE => NONE
              fun scanRight [] = NONE
                | scanRight ((rDiv, rCoords) :: rest) =
                    let
                      val rem = addRed (baseEff, target, negRed (baseEff, rDiv))
                    in
                      case lookupLeft rem of
                        SOME lCoords =>
                          SOME (Vector.tabulate (s, fn i =>
                            if i < s1 then IntInf.fromInt (Vector.sub (lCoords, i))
                            else IntInf.fromInt (Vector.sub (rCoords, i - s1))))
                      | NONE => scanRight rest
                    end
            in
              scanRight rightList
            end
        end
    end

  (* Exact Pohlig-Hellman discrete logarithm in finite abelian subgroup
     H = <G_0, ..., G_{r-1}> with ascending invariant factors d_0 | ... | d_{r-1}.
     Returns SOME (c_0, ..., c_{r-1}) with target ~ sum c_i * G_i, or NONE if target not in H. *)
  fun dlogInSubgroup
        (fld : 'a F.field,
         baseEff : 'a D.divisor,
         isUniqueCanon : bool,
         grp : AbelianGroup.t,
         genDivs : 'a D.divisor vector,
         target0 : 'a D.divisor) : AbelianGroup.elt option =
    let
      val invs = AbelianGroup.invariants grp
      val r = List.length invs
      val target = reduceDeg0 (baseEff, target0)
    in
      if r = 0 then
        if isPrincipalRed (isUniqueCanon, target) then SOME (AbelianGroup.zero grp) else NONE
      else
        let
          val invVec = Vector.fromList invs
          val expH = Vector.sub (invVec, r - 1)
          (* Necessary condition: expH * target ~ 0 *)
          val checkExp = scaleRed (fld, baseEff, expH, target)
        in
          if not (isPrincipalRed (isUniqueCanon, checkExp)) then NONE
          else
            let
              val {factors = primeFacs, ...} = FactorInt.factorInt expH
              (* Solve modulo each prime power p^e || expH using p-adic digit lifting *)
              fun solveForPrime (p : IntInf.int, eMax : int) : (IntInf.int vector * IntInf.int) option =
                let
                  val pPowMax = C.intInfPow (p, eMax)
                  val coFactor = IntInf.quot (expH, pPowMax)
                  (* Project generators and target into the p-Sylow subgroup H_p *)
                  val activeInfo =
                    let
                      fun collect (i, acc) =
                        if i >= r then List.rev acc
                        else
                          let
                            val di = Vector.sub (invVec, i)
                            fun pVal (x, v) =
                              let val (q, rem) = IntInf.quotRem (x, p) in
                                if rem = zeroI then pVal (q, v + 1) else v
                              end
                            val ei = pVal (di, 0)
                          in
                            if ei = 0 then collect (i + 1, acc)
                            else
                              let
                                val pEi = C.intInfPow (p, ei)
                                val gPi = scaleRed (fld, baseEff, IntInf.quot (di, pEi), Vector.sub (genDivs, i))
                              in
                                collect (i + 1, (i, ei, pEi, gPi) :: acc)
                              end
                          end
                    in
                      Vector.fromList (collect (0, []))
                    end
                  val numAct = Vector.length activeInfo
                  val tP = scaleRed (fld, baseEff, coFactor, target)
                  (* p-adic lifting: compute c_j = sum_{level=0}^{e_j - 1} digit_{j, level} * p^level.
                     At step s = 0..eMax-1 (from lowest p-adic digit to highest), find digits
                     using the p-torsion subgroup H_p[p] = {p^(e_j - 1) * g_{p, j}}! *)
                  (* Note: when e_j varies across generators, work top-down on the filtration
                     p^k * H_p, or lift digit-by-digit at level s = 0..eMax-1 where the
                     multiplier for the remaining target is p^(eMax - 1 - s)! *)
                  val ansArr = Array.array (numAct, zeroI)
                  (* At step k = 0..eMax-1, remaining element curRem has order dividing p^(eMax - k),
                     and lies in <p^max(0, e_j - (eMax - k)) * g_{p, j}>?
                     Specifically, let m = eMax - k. We want digits a_j in {0..p-1} for each active j
                     having e_j >= m (WAIT: careful! If e_j < m, p^(m-1) * g_{p, j} = 0!).
                     Check! Write curRem = sum_j x_j * g_{p, j} with 0 <= x_j < p^(e_j).
                     Multiply both sides by p^(m - 1):
                     p^(m - 1) * curRem = sum_{j : e_j >= m} (x_j mod p) * (p^(m - 1) * g_{p, j})?
                     NO! p^(m - 1) * g_{p, j} has order p only when e_j = m! When e_j > m, it has
                     order p^(e_j - m + 1)!
                     SO the RIGHT way to lift p-adic digits when exponents e_j differ is:
                     Write x_j = sum_{t=0}^{e_j - 1} d_{j, t} * p^t.
                     At round t = 0, 1, ..., eMax - 1:
                     Every surviving generator has remaining order p^(e_j - t).
                     Wait: if we multiply by p^(e_j - 1) we'd need ONE scalar for all j!
                     Instead: notice curRem has order p^m (with m <= eMax)!
                     Multiply curRem by p^(m - 1) to land INSIDE H_p[p] = <p^(e_j - 1) * g_{p, j}>!
                     Solve p^(m - 1) * curRem = sum_j u_j * (p^(e_j - 1) * g_{p, j}) in H_p[p]!
                     CHECK THAT!!
                     Since H_p = (+) Z/p^(e_j) Z:
                     An element y = sum x_j g_j satisfies p^(m - 1) * y = sum u_j p^(e_j - 1) g_j
                     <=> for EVERY j:
                       - if e_j < m: u_j MUST be 0 (because p^(m - 1) * g_j = 0! If u_j <> 0, NO SOLUTION!)
                       - if e_j >= m: p^(m - 1) * x_j == u_j * p^(e_j - 1) (mod p^(e_j))
                         <=> x_j == u_j * p^(e_j - m) (mod p^(e_j - m + 1))!!
                     SO subtracting sum_{j : e_j >= m} u_j * p^(e_j - m) * g_j from curRem
                     STRICTLY REDUCES the order of curRem from <= p^m to <= p^(m - 1)!!
                     IN EXACTLY eMax STEPS IT REDUCES curRem TO 0!! *)
                  val pTorsBasis = Vector.tabulate (numAct, fn idx =>
                    let val (_, ei, _, gPi) = Vector.sub (activeInfo, idx) in
                      scaleRed (fld, baseEff, C.intInfPow (p, ei - 1), gPi)
                    end)
                  fun liftLoop (m : int, curRem : 'a D.divisor) : bool =
                    if m <= 0 then isPrincipalRed (isUniqueCanon, curRem)
                    else
                      let
                        val pm1 = C.intInfPow (p, m - 1)
                        val proj = scaleRed (fld, baseEff, pm1, curRem)
                      in
                        case dlogElementaryP (fld, baseEff, isUniqueCanon, p, pTorsBasis, proj) of
                          NONE => false
                        | SOME uVec =>
                            let
                              fun updateAll (idx, remAcc) =
                                if idx >= numAct then SOME remAcc
                                else
                                  let
                                    val (_, ei, _, gPi) = Vector.sub (activeInfo, idx)
                                    val uj = Vector.sub (uVec, idx)
                                  in
                                    if uj = zeroI then updateAll (idx + 1, remAcc)
                                    else if ei < m then NONE
                                    else
                                      let
                                        val delta = IntInf.* (uj, C.intInfPow (p, ei - m))
                                        val subDiv = scaleRed (fld, baseEff, delta, gPi)
                                      in
                                        Array.update (ansArr, idx, IntInf.+ (Array.sub (ansArr, idx), delta));
                                        updateAll (idx + 1, addRed (baseEff, remAcc, negRed (baseEff, subDiv)))
                                      end
                                  end
                            in
                              case updateAll (0, curRem) of
                                NONE => false
                              | SOME nextRem => liftLoop (m - 1, nextRem)
                            end
                      end
                in
                  if not (liftLoop (eMax, tP)) then NONE
                  else
                    (* Remember we solved coFactor * target == sum ans_idx * (d_i / p^e_i) * G_i.
                       Since gcd(coFactor, p^e_i) = 1, recover c_i mod p^e_i via inverse of (coFactor * d_i / p^e_i)?
                       Wait: tP = coFactor * target, and gPi = (d_i / p^e_i) * G_i!
                       Let c_i be the true coordinate of target on G_i (mod d_i).
                       Then tP = sum (coFactor * c_i) * G_i!
                       On the p-part of Z/d_i Z, let u_i = d_i / p^e_i (coprime to p!).
                       Then gPi = u_i * G_i, so:
                         coFactor * c_i == ans_idx * u_i (mod p^e_i)
                         => c_i == ans_idx * u_i * coFactor^(-1) (mod p^e_i)! *)
                    let
                      val fullMod = Array.array (r, zeroI)
                      fun fill idx =
                        if idx >= numAct then ()
                        else
                          let
                            val (i, _, pEi, _) = Vector.sub (activeInfo, idx)
                            val di = Vector.sub (invVec, i)
                            val ui = IntInf.quot (di, pEi)
                            val {u = invCof, ...} = FactorInt.gcdExt (coFactor, pEi)
                            val ci = IntInf.mod (IntInf.* (IntInf.* (Array.sub (ansArr, idx), ui), invCof), pEi)
                          in
                            Array.update (fullMod, i, ci);
                            fill (idx + 1)
                          end
                      val () = fill 0
                    in
                      SOME (Array.vector fullMod, pPowMax)
                    end
                end
              (* Combine prime-power solutions via CRT per coordinate *)
              fun collectPrimes ([], acc) = SOME (List.rev acc)
                | collectPrimes ((p, e) :: rest, acc) =
                    case solveForPrime (p, e) of
                      NONE => NONE
                    | SOME pair => collectPrimes (rest, pair :: acc)
            in
              case collectPrimes (primeFacs, []) of
                NONE => NONE
              | SOME modSolutions =>
                  let
                    fun crtCoord (i : int) : IntInf.int =
                      let
                        val di = Vector.sub (invVec, i)
                        fun combine ((vec, pPow), (curVal, curMod)) =
                          let
                            val mPart = FactorInt.gcd (di, pPow)
                          in
                            if mPart = oneI then (curVal, curMod)
                            else
                              let
                                val rPart = IntInf.mod (Vector.sub (vec, i), mPart)
                                val {u, ...} = FactorInt.gcdExt (curMod, mPart)
                                val k = IntInf.mod (IntInf.* (IntInf.- (rPart, curVal), u), mPart)
                                val nextVal = IntInf.+ (curVal, IntInf.* (curMod, k))
                                val nextMod = IntInf.* (curMod, mPart)
                              in
                                (IntInf.mod (nextVal, nextMod), nextMod)
                              end
                          end
                      in
                        #1 (List.foldl combine (zeroI, oneI) modSolutions)
                      end
                    val finalCoords = Vector.tabulate (r, crtCoord)
                    val elt = AbelianGroup.fromCoords (grp, finalCoords)
                  in
                    SOME elt
                  end
            end
        end
    end

  (* Exact order of a reduced degree-0 divisor in Pic^0(F) given multiple hF of the group exponent *)
  fun exactOrderInPic0
        (fld : 'a F.field, baseEff : 'a D.divisor, isUniqueCanon : bool, hF : IntInf.int, dRed : 'a D.divisor)
        : IntInf.int =
    if isPrincipalRed (isUniqueCanon, dRed) then oneI
    else
      let
        val {factors = primeFacs, ...} = FactorInt.factorInt hF
        fun reducePrime ((p, _), curOrd) =
          let
            fun step oVal =
              if IntInf.rem (oVal, p) <> zeroI then oVal
              else
                let val cand = IntInf.quot (oVal, p) in
                  if isPrincipalRed (isUniqueCanon, scaleRed (fld, baseEff, cand, dRed)) then
                    step cand
                  else oVal
                end
          in
            step curOrd
          end
      in
        List.foldl reducePrime hF primeFacs
      end

  (* ---- Certified Class Group Pic^0(F / F_q) ---- *)

  fun makeTrivialClassGroup (fld : 'a F.field) : 'a class_group =
    let
      val grp = AbelianGroup.fromInvariants (0, [])
      val zElt = AbelianGroup.zero grp
      val toMap = MathMap.totalMap {
        domainName = "Pic^0(F) = 0",
        codomainName = "Div^0(F)",
        apply = fn _ => D.zero fld,
        preimageOpt = SOME (fn d => if D.degree d = 0 then SOME zElt else NONE)
      }
      val fromMap = MathMap.totalMap {
        domainName = "Div^0(F)",
        codomainName = "Pic^0(F) = 0",
        apply = fn d =>
          if D.degree d <> 0 then
            MathError.raiseError (MathError.Domain, "FunClassGroup.divisorClass",
              "divisor must have degree 0")
          else zElt,
        preimageOpt = SOME (fn _ => SOME (D.zero fld))
      }
    in
      {field = fld,
       group = grp,
       classNumber = oneI,
       generators = Vector.fromList [],
       toDivisor = MathMap.makeHom {
         kind = MathMap.GroupHom, map = toMap,
         isInjectiveOpt = SOME true, isSurjectiveOpt = SOME false,
         kernelGensOpt = SOME [], imageGensOpt = SOME []
       },
       fromDivisor = MathMap.makeHom {
         kind = MathMap.GroupHom, map = fromMap,
         isInjectiveOpt = SOME false, isSurjectiveOpt = SOME true,
         kernelGensOpt = NONE, imageGensOpt = SOME []
       }}
    end

  fun classGroup (fld : 'a F.field) : 'a class_group =
    let
      val _ = requireGlobalSeparable ("FunClassGroup.classGroup", fld)
      val zd = zetaFunction fld
      val hF = #classNumber zd
      val g = #genus zd
    in
      if g = 0 orelse hF = oneI then makeTrivialClassGroup fld
      else
        let
          val bdg = F.budget fld
          (* Step 1: Build base degree-1 divisor A_0 (using a rational place if one exists!) *)
          val p1 = P.placesOfDegree (fld, 1)
          val (baseDiv1, baseEff, isUniqueCanon, initDeg, initPool) =
            case p1 of
              p0 :: rest =>
                let val d0 = D.fromPlace p0 in (d0, d0, true, 1, rest) end
            | [] =>
                (* Find places of degrees d = 2, 3, ... until gcd of degrees = 1 *)
                let
                  fun collect (degCur, accPls, curGcd) =
                    if curGcd = 1 then (accPls, degCur - 1)
                    else if degCur > g + 4 then
                      MathError.raiseError (MathError.Budget, "FunClassGroup.classGroup",
                        "failed to find divisor of degree 1")
                    else
                      let
                        val pls = P.placesOfDegree (fld, degCur)
                        val nextGcd =
                          if List.null pls then curGcd
                          else IntInf.toInt (FactorInt.gcd (IntInf.fromInt curGcd, IntInf.fromInt degCur))
                      in
                        collect (degCur + 1, accPls @ pls, nextGcd)
                      end
                  val (pls, maxD) = collect (2, [], 0)
                  (* Bezout combination of places to degree 1 *)
                  fun buildDeg1 ([], _, _) =
                        MathError.raiseError (MathError.Singular, "FunClassGroup.classGroup",
                          "empty place list for degree-1 divisor")
                    | buildDeg1 (pl :: rest, curDiv, curDeg) =
                        if curDeg = 1 then curDiv
                        else if curDeg = 0 then buildDeg1 (rest, D.fromPlace pl, P.degree pl)
                        else
                          let
                            val {g = gVal, u, v} = FactorInt.gcdExt (IntInf.fromInt curDeg, IntInf.fromInt (P.degree pl))
                            val nextDiv = D.add (D.scale (IntInf.toInt u, curDiv), D.scale (IntInf.toInt v, D.fromPlace pl))
                          in
                            buildDeg1 (rest, nextDiv, IntInf.toInt gVal)
                          end
                  val d1 = buildDeg1 (pls, D.zero fld, 0)
                in
                  (d1, D.fromPlace (hd pls), false, maxD, pls)
                end

          (* Step 2: Incrementally enlarge certified subgroup H <= Pic^0(F) until |H| = h_F! *)
          fun buildFromRelations (genDivs : 'a D.divisor vector, relRows : IntInf.int vector vector) =
            let
              val k = Vector.length genDivs
              val {group = grp, project, lift} = AbelianGroup.fromRelations (k, relRows)
              val r = List.length (AbelianGroup.invariants grp)
              val canonGens = Vector.tabulate (r, fn i =>
                let
                  val ei = AbelianGroup.fromCoords (grp, Vector.tabulate (r, fn j => if j = i then oneI else zeroI))
                  val coeffs = lift ei
                  fun combine (j, acc) =
                    if j >= k then acc
                    else
                      let val cj = Vector.sub (coeffs, j) in
                        if cj = zeroI then combine (j + 1, acc)
                        else combine (j + 1, addRed (baseEff, acc, scaleRed (fld, baseEff, cj, Vector.sub (genDivs, j))))
                      end
                in
                  combine (0, D.zero fld)
                end)
            in
              (grp, project, lift, canonGens)
            end

          (* Given certified H = <genDivs> with relRows (|H| < h_F) and a new degree-0 divisor dCand:
             find exact minimal positive integer m | (h_F / |H|) such that m * dCand in H,
             along with exact h in H such that m * dCand = h. If m = 1, dCand is already in H! *)
          fun tryAddCandidate
                (genDivs : 'a D.divisor vector,
                 relRows : IntInf.int vector vector,
                 grp : AbelianGroup.t,
                 liftFn : AbelianGroup.elt -> IntInf.int vector,
                 canonGens : 'a D.divisor vector,
                 dCand0 : 'a D.divisor) =
            let
              val dCand = reduceDeg0 (baseEff, dCand0)
              val hCur = AbelianGroup.order grp
              val maxIdx = IntInf.quot (hF, hCur)
            in
              case dlogInSubgroup (fld, baseEff, isUniqueCanon, grp, canonGens, dCand) of
                SOME _ => (genDivs, relRows, grp, liftFn, canonGens) (* Already in H *)
              | NONE =>
                  let
                    (* Find exact order of dCand in Pic^0(F) and exact minimal m | gcd(ord, maxIdx) with m * dCand in H *)
                    val ordCand = exactOrderInPic0 (fld, baseEff, isUniqueCanon, hF, dCand)
                    val upperM = FactorInt.gcd (ordCand, maxIdx)
                    val {factors = mFacs, ...} = FactorInt.factorInt upperM
                    (* Reduce upperM by dividing out prime factors p whenever (curM / p) * dCand in H *)
                    fun findMinM (curM, curEltOpt) =
                      let
                        fun tryPrimes [] = (curM, curEltOpt)
                          | tryPrimes ((p, _) :: rest) =
                              if IntInf.rem (curM, p) <> zeroI then tryPrimes rest
                              else
                                let
                                  val nextM = IntInf.quot (curM, p)
                                  val scaled = scaleRed (fld, baseEff, nextM, dCand)
                                in
                                  case dlogInSubgroup (fld, baseEff, isUniqueCanon, grp, canonGens, scaled) of
                                    SOME elt => findMinM (nextM, SOME elt)
                                  | NONE => tryPrimes rest
                                end
                      in
                        tryPrimes mFacs
                      end
                    val initElt =
                      case dlogInSubgroup (fld, baseEff, isUniqueCanon, grp, canonGens,
                             scaleRed (fld, baseEff, upperM, dCand)) of
                        SOME elt => SOME elt
                      | NONE => NONE
                    val (minM, hitEltOpt) = findMinM (upperM, initElt)
                    val hitElt =
                      case hitEltOpt of
                        SOME e => e
                      | NONE =>
                          (* Fallback: ordCand * dCand = 0 is ALWAYS in H! *)
                          AbelianGroup.zero grp
                    val finalM = if Option.isSome hitEltOpt then minM else ordCand
                    val oldK = Vector.length genDivs
                    val hCoords = liftFn hitElt
                    (* New relation: -hCoords on old generators, +finalM on new generator *)
                    val newRel = Vector.tabulate (oldK + 1, fn i =>
                      if i < oldK then IntInf.~ (Vector.sub (hCoords, i)) else finalM)
                    val padOldRels = Vector.map (fn row =>
                      Vector.tabulate (oldK + 1, fn i => if i < oldK then Vector.sub (row, i) else zeroI)) relRows
                    val nextRels = Vector.tabulate (Vector.length padOldRels + 1, fn i =>
                      if i < Vector.length padOldRels then Vector.sub (padOldRels, i) else newRel)
                    val nextGenDivs = Vector.tabulate (oldK + 1, fn i =>
                      if i < oldK then Vector.sub (genDivs, i) else dCand)
                    val (nextGrp, _, nextLift, nextCanon) = buildFromRelations (nextGenDivs, nextRels)
                  in
                    (nextGenDivs, nextRels, nextGrp, nextLift, nextCanon)
                  end
            end

          val initGenDivs : 'a D.divisor vector = Vector.fromList []
          val initRelRows : IntInf.int vector vector = Vector.fromList []
          val (initGrp, _, initLift, initCanon) = buildFromRelations (initGenDivs, initRelRows)

          fun growLoop (iter, curDeg, queue, genDivs, relRows, grp, liftFn, canonGens) =
            if AbelianGroup.order grp = hF then (grp, canonGens)
            else if iter > #maxClassGroupIters bdg then
              MathError.raiseError (MathError.Budget, "FunClassGroup.classGroup",
                "class group generation exceeded iteration budget")
            else
              case queue of
                pl :: rest =>
                  let
                    val dCand = D.sub (D.fromPlace pl, D.scale (P.degree pl, baseDiv1))
                    val (g2, r2, grp2, l2, c2) =
                      tryAddCandidate (genDivs, relRows, grp, liftFn, canonGens, dCand)
                  in
                    growLoop (iter + 1, curDeg, rest, g2, r2, grp2, l2, c2)
                  end
              | [] =>
                  let val nextDeg = curDeg + 1 in
                    if nextDeg > g + 2 then
                      MathError.raiseError (MathError.Singular, "FunClassGroup.classGroup",
                        "failed to generate full Pic^0(F) from places up to degree g + 2")
                    else
                      let val nextPls = P.placesOfDegree (fld, nextDeg) in
                        growLoop (iter + 1, nextDeg, nextPls, genDivs, relRows, grp, liftFn, canonGens)
                      end
                  end

          val (finalGrp, finalCanonGens) =
            growLoop (0, initDeg, initPool, initGenDivs, initRelRows, initGrp, initLift, initCanon)
          val numCanon = Vector.length finalCanonGens

          fun toDivFn (elt : AbelianGroup.elt) : 'a D.divisor =
            let
              val cs = AbelianGroup.toCoords elt
              fun sumI (i, acc) =
                if i >= numCanon then acc
                else
                  let val ci = Vector.sub (cs, i) in
                    if ci = zeroI then sumI (i + 1, acc)
                    else sumI (i + 1, addRed (baseEff, acc, scaleRed (fld, baseEff, ci, Vector.sub (finalCanonGens, i))))
                  end
            in
              sumI (0, D.zero fld)
            end

          val smallTblOpt : ('a D.divisor * AbelianGroup.elt) vector option =
            if not isUniqueCanon orelse IntInf.> (hF, IntInf.fromInt 128) then NONE
            else
              let
                val invVec = Vector.fromList (AbelianGroup.invariants finalGrp)
                fun enumAll (i, curDiv, coordsRev, acc) =
                  if i >= numCanon then
                    (curDiv, AbelianGroup.fromCoords (finalGrp, Vector.fromList (List.rev coordsRev))) :: acc
                  else
                    let
                      val di = IntInf.toInt (Vector.sub (invVec, i))
                      val gi = Vector.sub (finalCanonGens, i)
                      fun step (k, cur, a) =
                        if k >= di then a
                        else
                          let val a' = enumAll (i + 1, cur, IntInf.fromInt k :: coordsRev, a) in
                            if k + 1 >= di then a'
                            else step (k + 1, addRed (baseEff, cur, gi), a')
                          end
                    in
                      step (0, curDiv, acc)
                    end
              in
                SOME (sortDivPairs (enumAll (0, D.zero fld, [], [])))
              end

          fun fromDivFn (d : 'a D.divisor) : AbelianGroup.elt =
            if D.degree d <> 0 then
              MathError.raiseError (MathError.Domain, "FunClassGroup.divisorClass",
                "divisor must have degree 0")
            else
              case smallTblOpt of
                SOME tbl =>
                  let val dRed = reduceDeg0 (baseEff, d) in
                    case lookupDivVec (tbl, dRed) of
                      SOME elt => elt
                    | NONE =>
                        MathError.raiseError (MathError.Singular, "FunClassGroup.divisorClass",
                          "divisor class lookup failed on certified class group table")
                  end
              | NONE =>
                  (case dlogInSubgroup (fld, baseEff, isUniqueCanon, finalGrp, finalCanonGens, d) of
                     SOME elt => elt
                   | NONE =>
                       MathError.raiseError (MathError.Singular, "FunClassGroup.divisorClass",
                         "divisor class discrete logarithm failed on certified class group"))

          val toHom = MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.totalMap {
              domainName = "Pic^0(F)",
              codomainName = "Div^0(F)",
              apply = toDivFn,
              preimageOpt = SOME (fn d => if D.degree d = 0 then SOME (fromDivFn d) else NONE)
            },
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME false,
            kernelGensOpt = SOME [],
            imageGensOpt = SOME (Vector.foldr (op ::) [] finalCanonGens)
          }

          val fromHom = MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.totalMap {
              domainName = "Div^0(F)",
              codomainName = "Pic^0(F)",
              apply = fromDivFn,
              preimageOpt = SOME (fn e => SOME (toDivFn e))
            },
            isInjectiveOpt = SOME false,
            isSurjectiveOpt = SOME true,
            kernelGensOpt = NONE,
            imageGensOpt = SOME (List.tabulate (numCanon, fn i =>
              AbelianGroup.fromCoords (finalGrp, Vector.tabulate (numCanon, fn j => if j = i then oneI else zeroI))))
          }
        in
          {field = fld,
           group = finalGrp,
           classNumber = hF,
           generators = finalCanonGens,
           toDivisor = toHom,
           fromDivisor = fromHom}
        end
    end

  fun divisorClass (cg : 'a class_group, d : 'a D.divisor) : AbelianGroup.elt =
    if D.degree d <> 0 then
      MathError.raiseError (MathError.Domain, "FunClassGroup.divisorClass",
        "divisor must have degree 0")
    else
      MathMap.applyHom (#fromDivisor cg, d)

  fun isPrincipal (_ : 'a class_group, d : 'a D.divisor) : 'a F.elt option =
    RR.isPrincipalDivisor d

  fun divisorOrder (cg : 'a class_group, d : 'a D.divisor) : IntInf.int =
    let
      val c = divisorClass (cg, d)
    in
      case AbelianGroup.elemOrderOpt (#group cg, c) of
        SOME ord => ord
      | NONE => MathError.raiseError (MathError.Singular, "FunClassGroup.divisorOrder",
          "class group element has infinite order")
    end

  (* ---- S-unit group O_{F, S}^* and exact S-regulator ---- *)

  fun dedupPlaces (pls : 'a P.place list) : 'a P.place list =
    let
      fun addP (pl, acc) =
        if List.exists (fn q => P.equal (pl, q)) acc then acc else pl :: acc
    in
      List.rev (List.foldl addP [] pls)
    end

  fun findConstantTorsionGen (fld : 'a F.field, ffCtx : 'a RingCtx.finite_field_ctx) : 'a F.elt * IntInf.int =
    let
      val cDeg = F.exactConstantDegree fld
      val qTilde = C.intInfPow (#order ffCtx, cDeg)
    in
      if cDeg = 1 then
        (F.fromBase (fld, #primRoot ffCtx), qTilde)
      else
        let
          val cf = F.exactConstantField fld
          val extFf = C.finiteFieldExtCtx (ffCtx, #minPoly cf)
          val primPoly = #primRoot extFf
          val genElt = #generator cf
          val degP = PolyCtx.degree primPoly
          fun evalAtGen (k, acc) =
            if k < 0 then acc
            else evalAtGen (k - 1, F.add (fld, F.mul (fld, acc, genElt), F.fromBase (fld, Vector.sub (primPoly, k))))
        in
          (evalAtGen (degP, F.zero fld), qTilde)
        end
    end

  fun dlogConstUnit (fld : 'a F.field, torsGen : 'a F.elt, torsOrder : IntInf.int, u : 'a F.elt) : IntInf.int option =
    if torsOrder = oneI then
      if F.equal (fld, u, F.one fld) then SOME zeroI else NONE
    else
      let
        (* Shanks BSGS in cyclic group <torsGen> of order torsOrder *)
        val m = IntInf.toInt (ceilSqrtInf torsOrder)
        fun buildBabies (j, cur, acc) =
          if j >= m then acc
          else buildBabies (j + 1, F.mul (fld, cur, torsGen), (cur, j) :: acc)
        val babies = buildBabies (0, F.one fld, [])
        val invM = F.pow (fld, torsGen, IntInf.~ (IntInf.fromInt m))
        fun giant (i, cur) =
          if i >= m then NONE
          else
            case List.find (fn (b, _) => F.equal (fld, b, cur)) babies of
              SOME (_, j) =>
                let val e = IntInf.+ (IntInf.* (IntInf.fromInt i, IntInf.fromInt m), IntInf.fromInt j) in
                  if IntInf.< (e, torsOrder) then SOME e else NONE
                end
            | NONE => giant (i + 1, F.mul (fld, cur, invM))
      in
        giant (0, u)
      end

  fun sUnitGroup (fld : 'a F.field, placesRaw : 'a P.place list) : 'a s_unit_group =
    let
      val ffCtx = requireGlobalSeparable ("FunClassGroup.sUnitGroup", fld)
      val placesList = dedupPlaces placesRaw
    in
      if List.null placesList then
        MathError.raiseError (MathError.Domain, "FunClassGroup.sUnitGroup",
          "place set S must be nonempty")
      else
        let
          val placesVec = Vector.fromList placesList
          val s = Vector.length placesVec
          val (torsGen, qTilde) = findConstantTorsionGen (fld, ffCtx)
          val torsOrder = IntInf.- (qTilde, oneI)
          val hasTorsion = IntInf.> (torsOrder, oneI)
          val grp = AbelianGroup.fromInvariants (s - 1, if hasTorsion then [torsOrder] else [])
        in
          if s = 1 then
            let
              fun toEltFn (e : AbelianGroup.elt) : 'a F.elt =
                if not hasTorsion then F.one fld
                else F.pow (fld, torsGen, Vector.sub (AbelianGroup.toCoords e, 0))
              fun preEltFn (a : 'a F.elt) : AbelianGroup.elt option =
                if F.isZero (fld, a) then NONE
                else
                  case dlogConstUnit (fld, torsGen, torsOrder, a) of
                    NONE => NONE
                  | SOME k =>
                      if not hasTorsion then SOME (AbelianGroup.zero grp)
                      else SOME (AbelianGroup.fromCoords (grp, Vector.fromList [k]))
              val toHom = MathMap.makeHom {
                kind = MathMap.GroupHom,
                map = MathMap.totalMap {
                  domainName = "O_{F,S}^*",
                  codomainName = #name (#ring (F.fieldCtx fld)),
                  apply = toEltFn,
                  preimageOpt = SOME preEltFn
                },
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME false,
                kernelGensOpt = SOME [],
                imageGensOpt = SOME (if hasTorsion then [torsGen] else [])
              }
            in
              {field = fld,
               places = placesVec,
               group = grp,
               fundamentalUnits = Vector.fromList [],
               torsionGen = torsGen,
               regulator = oneI,
               toElement = toHom}
            end
          else
            let
              val cg = classGroup fld
              val picGrp = #group cg
              val picInvs = AbelianGroup.invariants picGrp
              val kPic = List.length picInvs
              val freeRank = s - 1
              (* Basis of D_S^0 = ker(deg : Z^s -> Z) via left integer kernel of [deg(P_0), ..., deg(P_{s-1})]^T *)
              val degColMat = IntMat.fromRows (Vector.tabulate (s, fn i =>
                Vector.fromList [IntInf.fromInt (P.degree (Vector.sub (placesVec, i)))]))
              val deg0BasisMat = IntMat.kerInt degColMat
              val deg0Rows = IntMat.toRows deg0BasisMat
              (* Compute kernel of psi : Z^(s-1) -> Pic^0(F) *)
              val (prinCoeffMat, regVal) =
                if kPic = 0 then
                  (IntMat.identity freeRank, oneI)
                else
                  let
                    val imgRows = Vector.tabulate (freeRank, fn i =>
                      let
                        val bRow = Vector.sub (deg0Rows, i)
                        val terms =
                          List.tabulate (s, fn j => (Vector.sub (placesVec, j), IntInf.toInt (Vector.sub (bRow, j))))
                        val bDiv = D.fromList (fld, terms)
                      in
                        AbelianGroup.toCoords (divisorClass (cg, bDiv))
                      end)
                    val invVec = Vector.fromList picInvs
                    (* Stack imgRows (freeRank x kPic) and diag(picInvs) (kPic x kPic) *)
                    val stackRows = Vector.tabulate (freeRank + kPic, fn i =>
                      if i < freeRank then Vector.sub (imgRows, i)
                      else Vector.tabulate (kPic, fn j => if j = i - freeRank then Vector.sub (invVec, j) else zeroI))
                    val kerFull = IntMat.toRows (IntMat.kerInt (IntMat.fromRows stackRows))
                    val projRows = Vector.map (fn row => Vector.tabulate (freeRank, fn j => Vector.sub (row, j))) kerFull
                    val hnfM = IntMat.hnf (IntMat.fromRows projRows)
                    val hnfSq = IntMat.fromRows (Vector.tabulate (freeRank, fn i =>
                      Vector.sub (IntMat.toRows hnfM, i)))
                    val detM = IntInf.abs (IntMat.det hnfSq)
                  in
                    (hnfSq, detM)
                  end
              (* Valuation matrix V = prinCoeffMat * deg0BasisMat (size (s-1) x s) *)
              val valMat = IntMat.mul (prinCoeffMat, deg0BasisMat)
              val valRows = IntMat.toRows valMat
              val fundUnits = Vector.tabulate (freeRank, fn i =>
                let
                  val vRow = Vector.sub (valRows, i)
                  val terms = List.tabulate (s, fn j => (Vector.sub (placesVec, j), IntInf.toInt (Vector.sub (vRow, j))))
                  val pDiv = D.fromList (fld, terms)
                in
                  case RR.isPrincipalDivisor pDiv of
                    SOME u => u
                  | NONE => MathError.raiseError (MathError.Singular, "FunClassGroup.sUnitGroup",
                      "kernel divisor of S-unit lattice is unexpectedly non-principal")
                end)
              fun toEltFn (e : AbelianGroup.elt) : 'a F.elt =
                let
                  val cs = AbelianGroup.toCoords e
                  fun prodFree (i, acc) =
                    if i >= freeRank then acc
                    else
                      let val ci = Vector.sub (cs, i) in
                        if ci = zeroI then prodFree (i + 1, acc)
                        else prodFree (i + 1, F.mul (fld, acc, F.pow (fld, Vector.sub (fundUnits, i), ci)))
                      end
                  val freePart = prodFree (0, F.one fld)
                in
                  if not hasTorsion then freePart
                  else F.mul (fld, freePart, F.pow (fld, torsGen, Vector.sub (cs, freeRank)))
                end
              (* Exact preimage: solve e * valMat = v_S(a) over Q, check integrality, then dlog constant ratio *)
              val valMatQ = Vector.map (Vector.map Rational.fromIntInf) valRows
              fun preEltFn (a : 'a F.elt) : AbelianGroup.elt option =
                if F.isZero (fld, a) then NONE
                else
                  let
                    val supp = P.supportOfElement (fld, a)
                    val inS = List.all (fn (pl, _) =>
                      Vector.exists (fn q => P.equal (pl, q)) placesVec) supp
                  in
                    if not inS then NONE
                    else
                      let
                        val vVec = Vector.tabulate (s, fn j =>
                          Rational.fromIntInf (IntInf.fromInt (P.valuation (Vector.sub (placesVec, j), a))))
                      in
                        case MatCtx.inverseImage RingCtx.ratFieldCtx (valMatQ, Vector.fromList [vVec]) of
                          NONE => NONE
                        | SOME sol =>
                            let
                              val solRow = Vector.sub (sol, 0)
                              fun toIntOpt (qVal : Rational.t) : IntInf.int option =
                                if Rational.den qVal = oneI then SOME (Rational.num qVal) else NONE
                              fun extractFree (i, acc) =
                                if i >= freeRank then SOME (Vector.fromList (List.rev acc))
                                else
                                  case toIntOpt (Vector.sub (solRow, i)) of
                                    NONE => NONE
                                  | SOME k => extractFree (i + 1, k :: acc)
                            in
                              case extractFree (0, []) of
                                NONE => NONE
                              | SOME freeCoords =>
                                  let
                                    fun prodU (i, acc) =
                                      if i >= freeRank then acc
                                      else prodU (i + 1, F.mul (fld, acc, F.pow (fld, Vector.sub (fundUnits, i), Vector.sub (freeCoords, i))))
                                    val ratio = F.divF (fld, a, prodU (0, F.one fld))
                                  in
                                    case dlogConstUnit (fld, torsGen, torsOrder, ratio) of
                                      NONE => NONE
                                    | SOME tExp =>
                                        let
                                          val allCoords =
                                            if not hasTorsion then freeCoords
                                            else Vector.tabulate (freeRank + 1, fn i =>
                                              if i < freeRank then Vector.sub (freeCoords, i) else tExp)
                                        in
                                          SOME (AbelianGroup.fromCoords (grp, allCoords))
                                        end
                                  end
                            end
                      end
                  end
              val imgGensList =
                Vector.foldr (op ::) (if hasTorsion then [torsGen] else []) fundUnits
              val toHom = MathMap.makeHom {
                kind = MathMap.GroupHom,
                map = MathMap.totalMap {
                  domainName = "O_{F,S}^*",
                  codomainName = #name (#ring (F.fieldCtx fld)),
                  apply = toEltFn,
                  preimageOpt = SOME preEltFn
                },
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME false,
                kernelGensOpt = SOME [],
                imageGensOpt = SOME imgGensList
              }
            in
              {field = fld,
               places = placesVec,
               group = grp,
               fundamentalUnits = fundUnits,
               torsionGen = torsGen,
               regulator = regVal,
               toElement = toHom}
            end
        end
    end

  fun regulator (fld : 'a F.field, places : 'a P.place list) : IntInf.int =
    #regulator (sUnitGroup (fld, places))
end
