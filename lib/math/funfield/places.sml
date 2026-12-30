(* Finite and infinite places of algebraic function fields, ramification and
   inertia invariants, exact valuations, uniformizers, residue class fields,
   evaluation, exact Hensel-lifted local power and Puiseux series embeddings,
   zeros, poles, and degree-`d` place enumeration over finite fields.

   Implements: PLACES *)

structure Places :> PLACES =
struct
  structure C = FunFieldCoreInternal
  structure F = AlgFunField
  structure O = FunOrder

  (* Precomputed K-basis remainder structure for residue field kappa(P) = O / P. *)
  type 'a res_info = {
    dim : int,                         (* m = [kappa(P) : K] = deg(p) * f *)
    pivDegs : int vector,              (* deg(h_{i,i}) for i = 0..n-1 *)
    offsets : int vector,              (* starting offset in length-m vector for each i *)
    oneVec : 'a vector                 (* canonical coords of 1 in kappa(P) *)
  }

  type 'a place = {
    field : 'a F.field,
    order : 'a O.order,
    pf : 'a O.prime_factor,
    isInfinite : bool,
    constDeg : int,
    degOverBase : int,
    deg : int,
    resInfo : 'a res_info
  }

  type 'a res_elt = 'a vector

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Residue class field reduction and lifting via row-HNF of P ---- *)

  fun buildResInfo (ord : 'a O.order, pf : 'a O.prime_factor) : 'a res_info =
    let
      val fld = O.field ord
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val hnf = O.idealHnf (#ideal pf)
      val n = O.degree ord
      val pivDegs = Vector.tabulate (n, fn i => Int.max (0, PolyCtx.degree (Vector.sub (Vector.sub (hnf, i), i))))
      val (offsetsList, totalDim) =
        let
          fun go (i, off, acc) =
            if i >= n then (List.rev acc, off)
            else go (i + 1, off + Vector.sub (pivDegs, i), off :: acc)
        in
          go (0, 0, [])
        end
      val offsets = Vector.fromList offsetsList
      fun redPolyVec (polyVec : 'a PolyCtx.poly vector) : 'a vector =
        let
          val cur = Array.tabulate (n, fn i => Vector.sub (polyVec, i))
          fun step i =
            if i >= n then ()
            else
              let
                val hRow = Vector.sub (hnf, i)
                val piv = Vector.sub (hRow, i)
                val ci = Array.sub (cur, i)
                val (q, rem) = PolyCtx.divRem bCtx (ci, piv)
                val () = Array.update (cur, i, rem)
                fun subJ j =
                  if j >= n then ()
                  else
                    (Array.update (cur, j,
                       PolyCtx.sub r (Array.sub (cur, j), PolyCtx.mul r (q, Vector.sub (hRow, j))));
                     subJ (j + 1))
              in
                if not (C.polyIsZero q) then subJ (i + 1) else ();
                step (i + 1)
              end
          val () = step 0
          val out = Array.array (totalDim, #zero r)
          fun copyI i =
            if i >= n then ()
            else
              let
                val d = Vector.sub (pivDegs, i)
                val off = Vector.sub (offsets, i)
                val ri = Array.sub (cur, i)
                val len = Vector.length ri
                fun copyK k =
                  if k >= d then ()
                  else
                    (if k < len then Array.update (out, off + k, Vector.sub (ri, k)) else ();
                     copyK (k + 1))
              in
                copyK 0;
                copyI (i + 1)
              end
          val () = copyI 0
        in
          Array.vector out
        end
      val oneOrderCoords = O.toOrderCoords (ord, F.one fld)
      val onePolyVec = Vector.map (fn rf =>
        if C.rfracIsZero rf then C.emptyPoly ()
        else
          let val d0 = Vector.sub (RatFunc.denominator rf, 0) in
            C.polyScale r (#inv bCtx d0, RatFunc.numerator rf)
          end) oneOrderCoords
    in
      {dim = totalDim,
       pivDegs = pivDegs,
       offsets = offsets,
       oneVec = redPolyVec onePolyVec}
    end

  fun reduceOrderPolys (pl : 'a place, polyVec : 'a PolyCtx.poly vector) : 'a res_elt =
    let
      val ord = #order pl
      val bCtx = F.baseCtx (#field pl)
      val r = #ring bCtx
      val hnf = O.idealHnf (#ideal (#pf pl))
      val n = O.degree ord
      val ri = #resInfo pl
      val pivDegs = #pivDegs ri
      val offsets = #offsets ri
      val cur = Array.tabulate (n, fn i => Vector.sub (polyVec, i))
      fun step i =
        if i >= n then ()
        else
          let
            val hRow = Vector.sub (hnf, i)
            val piv = Vector.sub (hRow, i)
            val (q, rem) = PolyCtx.divRem bCtx (Array.sub (cur, i), piv)
            val () = Array.update (cur, i, rem)
            fun subJ j =
              if j >= n then ()
              else
                (Array.update (cur, j,
                   PolyCtx.sub r (Array.sub (cur, j), PolyCtx.mul r (q, Vector.sub (hRow, j))));
                 subJ (j + 1))
          in
            if not (C.polyIsZero q) then subJ (i + 1) else ();
            step (i + 1)
          end
      val () = step 0
      val out = Array.array (#dim ri, #zero r)
      fun copyI i =
        if i >= n then ()
        else
          let
            val d = Vector.sub (pivDegs, i)
            val off = Vector.sub (offsets, i)
            val remI = Array.sub (cur, i)
            val len = Vector.length remI
            fun copyK k =
              if k >= d then ()
              else
                (if k < len then Array.update (out, off + k, Vector.sub (remI, k)) else ();
                 copyK (k + 1))
          in
            copyK 0;
            copyI (i + 1)
          end
      val () = copyI 0
    in
      Array.vector out
    end

  fun reduceStrictOrderElt (pl : 'a place, a : 'a F.elt) : 'a res_elt =
    let
      val ord = #order pl
      val bCtx = F.baseCtx (#field pl)
      val r = #ring bCtx
      val coords = O.toOrderCoords (ord, a)
      val pVec = Vector.map (fn rf =>
        if C.rfracIsZero rf then C.emptyPoly ()
        else
          let val d = RatFunc.denominator rf in
            if PolyCtx.degree d = 0 then
              C.polyScale r (#inv bCtx (Vector.sub (d, 0)), RatFunc.numerator rf)
            else
              MathError.raiseError (MathError.Domain, "Places.reduceStrictOrderElt",
                "element is not strictly integral in order")
          end) coords
    in
      reduceOrderPolys (pl, pVec)
    end

  fun residueLift (pl : 'a place, res : 'a res_elt) : 'a F.elt =
    let
      val ord = #order pl
      val bCtx = F.baseCtx (#field pl)
      val r = #ring bCtx
      val n = O.degree ord
      val ri = #resInfo pl
      val pivDegs = #pivDegs ri
      val offsets = #offsets ri
      val coords =
        Vector.tabulate (n, fn i =>
          let
            val d = Vector.sub (pivDegs, i)
            val off = Vector.sub (offsets, i)
            val p = PolyCtx.normalize r (Vector.tabulate (d, fn k => Vector.sub (res, off + k)))
          in
            C.rfracFromPoly bCtx p
          end)
    in
      O.fromOrderCoords (ord, coords)
    end

  fun makePlace (fld : 'a F.field, ord : 'a O.order, pf : 'a O.prime_factor, constDeg : int) : 'a place =
    let
      val degBase = PolyCtx.degree (#basePoly pf) * (#inertiaDeg pf)
    in
      {field = fld,
       order = ord,
       pf = pf,
       isInfinite = O.isInfinite ord,
       constDeg = constDeg,
       degOverBase = degBase,
       deg = degBase div constDeg,
       resInfo = buildResInfo (ord, pf)}
    end

  (* ---- Residue class field arithmetic ---- *)

  fun resZero (pl : 'a place) : 'a res_elt =
    let val z = #zero (#ring (F.baseCtx (#field pl))) in
      Vector.tabulate (#dim (#resInfo pl), fn _ => z)
    end

  fun resOne (pl : 'a place) : 'a res_elt = #oneVec (#resInfo pl)

  fun resIsZero (pl : 'a place, a : 'a res_elt) : bool =
    let val r = #ring (F.baseCtx (#field pl)) in
      Vector.all (#isZero r) a
    end

  fun resEqual (pl : 'a place, a : 'a res_elt, b : 'a res_elt) : bool =
    let
      val r = #ring (F.baseCtx (#field pl))
      val m = #dim (#resInfo pl)
      fun go i =
        if i >= m then true
        else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun resCompare (pl : 'a place, a : 'a res_elt, b : 'a res_elt) : order =
    let
      val r = #ring (F.baseCtx (#field pl))
      val m = #dim (#resInfo pl)
      fun go i =
        if i >= m then EQUAL
        else
          case #compare r (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  fun resAdd (pl : 'a place, a : 'a res_elt, b : 'a res_elt) : 'a res_elt =
    let val r = #ring (F.baseCtx (#field pl)) in
      Vector.tabulate (#dim (#resInfo pl), fn i => #add r (Vector.sub (a, i), Vector.sub (b, i)))
    end

  fun resSub (pl : 'a place, a : 'a res_elt, b : 'a res_elt) : 'a res_elt =
    let val r = #ring (F.baseCtx (#field pl)) in
      Vector.tabulate (#dim (#resInfo pl), fn i => #sub r (Vector.sub (a, i), Vector.sub (b, i)))
    end

  fun resNeg (pl : 'a place, a : 'a res_elt) : 'a res_elt =
    let val r = #ring (F.baseCtx (#field pl)) in Vector.map (#neg r) a end

  fun resScale (pl : 'a place, c : 'a, a : 'a res_elt) : 'a res_elt =
    let val r = #ring (F.baseCtx (#field pl)) in
      Vector.map (fn x => #mul r (c, x)) a
    end

  fun resMul (pl : 'a place, a : 'a res_elt, b : 'a res_elt) : 'a res_elt =
    let
      val fld = #field pl
      val prod = F.mul (fld, residueLift (pl, a), residueLift (pl, b))
    in
      reduceStrictOrderElt (pl, prod)
    end

  fun resMultMat (pl : 'a place, a : 'a res_elt) : 'a MatCtx.mat =
    let
      val r = #ring (F.baseCtx (#field pl))
      val m = #dim (#resInfo pl)
    in
      Vector.tabulate (m, fn i =>
        let val ei = Vector.tabulate (m, fn j => if j = i then #one r else #zero r) in
          resMul (pl, ei, a)
        end)
    end

  fun resInv (pl : 'a place, a : 'a res_elt) : 'a res_elt =
    if resIsZero (pl, a) then
      MathError.raiseError (MathError.DivByZero, "Places.residueFieldCtx.inv",
        "inversion of zero in residue class field")
    else
      let
        val bCtx = F.baseCtx (#field pl)
        val mat = resMultMat (pl, a)
      in
        case MatCtx.solveOpt bCtx (mat, Vector.fromList [resOne pl]) of
          SOME sol => Vector.sub (sol, 0)
        | NONE => MathError.raiseError (MathError.Singular, "Places.residueFieldCtx.inv",
            "zero divisor in residue class field")
      end

  fun resDivF (pl : 'a place, a : 'a res_elt, b : 'a res_elt) : 'a res_elt =
    resMul (pl, a, resInv (pl, b))

  fun residueDegree (pl : 'a place) : int = #dim (#resInfo pl)

  fun residueFromBase (pl : 'a place, c : 'a) : 'a res_elt =
    resScale (pl, c, resOne pl)

  fun residueToBaseOpt (pl : 'a place, a : 'a res_elt) : 'a option =
    let
      val bCtx = F.baseCtx (#field pl)
      val r = #ring bCtx
      val oneV = resOne pl
      val m = #dim (#resInfo pl)
      fun findNz i =
        if i >= m then ~1
        else if not (#isZero r (Vector.sub (oneV, i))) then i
        else findNz (i + 1)
      val idx = findNz 0
    in
      if idx < 0 then NONE
      else
        let
          val c = #divF bCtx (Vector.sub (a, idx), Vector.sub (oneV, idx))
        in
          if resEqual (pl, a, resScale (pl, c, oneV)) then SOME c else NONE
        end
    end

  fun residueToCoords (_ : 'a place, a : 'a res_elt) : 'a vector = a

  fun residueFromCoords (pl : 'a place, cs : 'a vector) : 'a res_elt =
    if Vector.length cs <> #dim (#resInfo pl) then
      MathError.raiseError (MathError.DimensionMismatch, "Places.residueFromCoords",
        "coordinate vector length differs from residue degree")
    else cs

  fun residueTrace (pl : 'a place, a : 'a res_elt) : 'a =
    let
      val r = #ring (F.baseCtx (#field pl))
      val m = #dim (#resInfo pl)
      val mat = resMultMat (pl, a)
      fun sumDiag (i, acc) =
        if i >= m then acc
        else sumDiag (i + 1, #add r (acc, Vector.sub (Vector.sub (mat, i), i)))
    in
      sumDiag (0, #zero r)
    end

  fun residueNorm (pl : 'a place, a : 'a res_elt) : 'a =
    MatCtx.det (F.baseCtx (#field pl)) (resMultMat (pl, a))

  fun residueMinPoly (pl : 'a place, a : 'a res_elt) : 'a PolyCtx.poly =
    MatCtx.minPoly (F.baseCtx (#field pl)) (resMultMat (pl, a))

  fun resToString (pl : 'a place, a : 'a res_elt) : string =
    let
      val r = #ring (F.baseCtx (#field pl))
      val m = #dim (#resInfo pl)
    in
      if m = 1 then
        (case residueToBaseOpt (pl, a) of
           SOME s => #toString r s
         | NONE => #toString r (Vector.sub (a, 0)))
      else "[" ^ String.concatWith ", " (List.tabulate (m, fn i => #toString r (Vector.sub (a, i)))) ^ "]"
    end

  fun residueFieldCtx (pl : 'a place) : 'a res_elt RingCtx.field_ctx =
    let
      val bCtx = F.baseCtx (#field pl)
      val r = #ring bCtx
      val ring : 'a res_elt RingCtx.ring_ctx = {
        name = "kappa(P)",
        isCommutative = true,
        characteristic = #characteristic r,
        zero = resZero pl,
        one = resOne pl,
        isZero = fn a => resIsZero (pl, a),
        equal = fn (a, b) => resEqual (pl, a, b),
        compare = fn (a, b) => resCompare (pl, a, b),
        toString = fn a => resToString (pl, a),
        add = fn (a, b) => resAdd (pl, a, b),
        sub = fn (a, b) => resSub (pl, a, b),
        neg = fn a => resNeg (pl, a),
        mul = fn (a, b) => resMul (pl, a, b),
        fromInt = fn k => residueFromBase (pl, #fromInt r k),
        invOpt = fn a => if resIsZero (pl, a) then NONE else SOME (resInv (pl, a))
      }
    in
      {ring = ring,
       inv = fn a => resInv (pl, a),
       divF = fn (a, b) => resDivF (pl, a, b),
       fromRational = fn q => residueFromBase (pl, #fromRational bCtx q)}
    end

  (* ---- Place construction, decomposition, and enumeration ---- *)

  fun infinitePlaces (fld : 'a F.field) : 'a place list =
    let
      val bCtx = F.baseCtx fld
      val ordInf = O.maximalOrderInfinite fld
      val cDeg = F.exactConstantDegree fld
      val facs = O.decomposePrime (ordInf, C.xPoly bCtx)
    in
      List.map (fn pf => makePlace (fld, ordInf, pf, cDeg)) facs
    end

  fun placesAboveWithOrder (fld : 'a F.field, ordFin : 'a O.order, cDeg : int, p0 : 'a PolyCtx.poly) : 'a place list =
    let
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val p = PolyCtx.normalize r p0
    in
      if PolyCtx.degree p < 1 then
        MathError.raiseError (MathError.Domain, "Places.placesAbove",
          "base polynomial must have degree >= 1")
      else
        let
          val (_, facs) = F.factorBasePoly (fld, p)
          val () =
            case facs of
              [(_, 1)] => ()
            | _ => MathError.raiseError (MathError.NotIrreducible, "Places.placesAbove",
                "base polynomial must be irreducible over constant field")
          val pMonic = PolyCtx.makeMonic bCtx p
          val pFacs = O.decomposePrime (ordFin, pMonic)
        in
          List.map (fn pf => makePlace (fld, ordFin, pf, cDeg)) pFacs
        end
    end

  fun placesAbove (fld : 'a F.field, p : 'a PolyCtx.poly) : 'a place list =
    placesAboveWithOrder (fld, O.maximalOrderFinite fld, F.exactConstantDegree fld, p)

  fun placesAboveLinear (fld : 'a F.field, c : 'a) : 'a place list =
    let
      val r = #ring (F.baseCtx fld)
      val lin = PolyCtx.normalize r (Vector.fromList [#neg r c, #one r])
    in
      placesAbove (fld, lin)
    end

  fun decomposition (fld : 'a F.field, polyOpt : 'a PolyCtx.poly option) : ('a place * int) list =
    let
      val pls =
        case polyOpt of
          NONE => infinitePlaces fld
        | SOME p => placesAbove (fld, p)
    in
      List.map (fn pl => (pl, #ramIndex (#pf pl))) pls
    end

  (* Enumerate all monic irreducible polynomials of exact degree k over finite field ffCtx *)
  fun enumMonicIrreds (bdg : FunFieldBudget.t, ffCtx : 'a RingCtx.finite_field_ctx, k : int) : 'a PolyCtx.poly list =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val p = #prime ffCtx
      val degExt = #degree ffCtx
      val q = #order ffCtx
      val maxBudgetInf = IntInf.fromInt (#maxPlaces bdg)
      val totalCount = C.intInfPow (q, k)
      val () =
        if IntInf.> (totalCount, IntInf.* (maxBudgetInf, IntInf.fromInt 16)) then
          FunFieldBudget.checkPlaces (bdg, "Places.placesOfDegree", #maxPlaces bdg + 1)
        else ()
      val totalInt = IntInf.toInt totalCount
      val gGen = #primRoot ffCtx
      val gBasis = Vector.tabulate (degExt, fn i => RingCtx.pow r (gGen, IntInf.fromInt i))
      fun decodeElem (idx : IntInf.int) : 'a =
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
      val allElems = Vector.tabulate (IntInf.toInt q, fn idx => decodeElem (IntInf.fromInt idx))
      val qInt = IntInf.toInt q
      fun buildPoly (code : int) : 'a PolyCtx.poly =
        let
          fun loop (i, rem, acc) =
            if i >= k then PolyCtx.normalize r (Vector.fromList (List.rev (#one r :: acc)))
            else loop (i + 1, rem div qInt, Vector.sub (allElems, rem mod qInt) :: acc)
        in
          loop (0, code, [])
        end
      fun collect (code, foundCount, acc) =
        if code >= totalInt then List.rev acc
        else
          let val poly = buildPoly code in
            if k = 1 orelse PolyCtx.isIrreducibleFiniteField ffCtx poly then
              let val nextCount = foundCount + 1 in
                FunFieldBudget.checkPlaces (bdg, "Places.placesOfDegree", nextCount);
                collect (code + 1, nextCount, poly :: acc)
              end
            else
              collect (code + 1, foundCount, acc)
          end
    in
      collect (0, 0, [])
    end

  fun placesOfDegree (fld : 'a F.field, d : int) : 'a place list =
    if d < 1 then
      MathError.raiseError (MathError.Domain, "Places.placesOfDegree",
        "place degree must be >= 1")
    else
      case F.finiteFieldOpt fld of
        NONE =>
          MathError.raiseError (MathError.Unsupported, "Places.placesOfDegree",
            "place enumeration requires a global function field over a finite field")
      | SOME ffCtx =>
          let
            val bdg = F.budget fld
            val cDeg = F.exactConstantDegree fld
            val targetBaseDeg = d * cDeg
            val n = F.degree fld
            val infPls = List.filter (fn pl => #deg pl = d) (infinitePlaces fld)
            val ordFin = O.maximalOrderFinite fld
            (* Base polynomial degree k must divide targetBaseDeg with targetBaseDeg / k <= n *)
            fun collectForK (k, acc) =
              if k > targetBaseDeg then acc
              else if targetBaseDeg mod k <> 0 orelse (targetBaseDeg div k) > n then
                collectForK (k + 1, acc)
              else
                let
                  val irreds = enumMonicIrreds (bdg, ffCtx, k)
                  val plsK =
                    List.concat (List.map (fn p =>
                      let
                        val facs = O.decomposePrime (ordFin, p)
                      in
                        List.mapPartial (fn pf =>
                          let val pl = makePlace (fld, ordFin, pf, cDeg) in
                            if #deg pl = d then SOME pl else NONE
                          end) facs
                      end) irreds)
                  val acc' = acc @ plsK
                  val () = FunFieldBudget.checkPlaces (bdg, "Places.placesOfDegree", List.length acc')
                in
                  collectForK (k + 1, acc')
                end
          in
            collectForK (1, infPls)
          end

  fun rationalPlaces (fld : 'a F.field) : 'a place list = placesOfDegree (fld, 1)

  (* ---- Place invariants and ordering ---- *)

  fun field (pl : 'a place) = #field pl
  fun order (pl : 'a place) = #order pl
  fun primeIdeal (pl : 'a place) = #ideal (#pf pl)
  fun isInfinite (pl : 'a place) = #isInfinite pl
  fun isFinite (pl : 'a place) = not (#isInfinite pl)
  fun basePoly (pl : 'a place) = #basePoly (#pf pl)
  fun degree (pl : 'a place) = #deg pl
  fun degreeOverBase (pl : 'a place) = #degOverBase pl
  fun ramificationIndex (pl : 'a place) = #ramIndex (#pf pl)
  fun inertiaDegree (pl : 'a place) = #inertiaDeg (#pf pl)
  fun uniformizer (pl : 'a place) = #uniformizer (#pf pl)

  fun equal (p1 : 'a place, p2 : 'a place) : bool =
    #isInfinite p1 = #isInfinite p2 andalso
    O.idealEqual (primeIdeal p1, primeIdeal p2)

  fun compare (p1 : 'a place, p2 : 'a place) : order =
    case (#isInfinite p1, #isInfinite p2) of
      (false, true) => LESS
    | (true, false) => GREATER
    | _ =>
        let
          val r = #ring (F.baseCtx (#field p1))
        in
          case C.polyCompare r (basePoly p1, basePoly p2) of
            EQUAL => O.idealCompare (primeIdeal p1, primeIdeal p2)
          | ord => ord
        end

  fun toString (pl : 'a place) : string =
    let
      val r = #ring (F.baseCtx (#field pl))
      val baseStr =
        if #isInfinite pl then "oo"
        else #toString (PolyCtx.polyRingCtx r) (basePoly pl)
    in
      "Place(" ^ baseStr ^ ", deg=" ^ Int.toString (#deg pl)
      ^ ", e=" ^ Int.toString (ramificationIndex pl) ^ ")"
    end

  (* ---- Valuations, zeros, poles, support ---- *)

  fun valuation (pl : 'a place, a : 'a F.elt) : int =
    O.valuationAtPrime (#pf pl, a)

  fun valuationOpt (pl : 'a place, a : 'a F.elt) : int option =
    if F.isZero (#field pl, a) then NONE
    else SOME (valuation (pl, a))

  fun supportOfElement (fld : 'a F.field, a : 'a F.elt) : ('a place * int) list =
    if F.isZero (fld, a) then
      MathError.raiseError (MathError.DivByZero, "Places.supportOfElement",
        "support of zero element is undefined")
    else
      let
        val bCtx = F.baseCtx fld
        val r = #ring bCtx
        val cDeg = F.exactConstantDegree fld
        (* 1. Infinite places *)
        val infSupport =
          List.mapPartial (fn pl =>
            let val v = valuation (pl, a) in
              if v = 0 then NONE else SOME (pl, v)
            end) (infinitePlaces fld)
        (* 2. Finite places: write a = beta / d(x) with beta in O_fin, d(x) in K[x].
           Every finite prime p(x) where v_P(a) <> 0 divides d(x) * N(beta) (no cancellations!). *)
        val ordFin = O.maximalOrderFinite fld
        val coords = O.toOrderCoords (ordFin, a)
        val (den, _) = C.clearVecDenom bCtx coords
        val beta = F.mul (fld, a, F.fromBasePoly (fld, den))
        val normBeta = F.norm (fld, beta)
        (* normBeta is in K[x] because beta is integral over K[x] *)
        val normBetaNum = RatFunc.numerator normBeta
        val prodPoly = PolyCtx.mul r (den, normBetaNum)
        val finSupport =
          if PolyCtx.degree prodPoly <= 0 then []
          else
            let
              val (_, facs) = F.factorBasePoly (fld, prodPoly)
              fun addDistinct (p, acc) =
                if List.exists (fn q => C.polyEqual r (p, q)) acc then acc else p :: acc
              val primes = List.rev (List.foldl (fn ((p, _), acc) => addDistinct (p, acc)) [] facs)
              fun forPrime p =
                let
                  val pFacs = O.decomposePrime (ordFin, p)
                in
                  List.mapPartial (fn pf =>
                    let
                      val pl = makePlace (fld, ordFin, pf, cDeg)
                      val v = valuation (pl, a)
                    in
                      if v = 0 then NONE else SOME (pl, v)
                    end) pFacs
                end
            in
              List.concat (List.map forPrime primes)
            end
        fun insertSorted (x, []) = [x]
          | insertSorted (x, y :: ys) =
              case compare (#1 x, #1 y) of
                GREATER => y :: insertSorted (x, ys)
              | _ => x :: y :: ys
      in
        List.foldl insertSorted [] (finSupport @ infSupport)
      end

  fun zeros (fld : 'a F.field, a : 'a F.elt) : ('a place * int) list =
    List.filter (fn (_, v) => v > 0) (supportOfElement (fld, a))

  fun poles (fld : 'a F.field, a : 'a F.elt) : ('a place * int) list =
    List.mapPartial (fn (pl, v) => if v < 0 then SOME (pl, ~v) else NONE) (supportOfElement (fld, a))

  (* ---- Evaluation a mod P ---- *)

  fun modelPolyElt (ord : 'a O.order, p : 'a PolyCtx.poly) : 'a F.elt =
    let
      val fld = O.field ord
      val bCtx = F.baseCtx fld
    in
      if not (O.isInfinite ord) then F.fromBasePoly (fld, p)
      else
        (* Model variable is u = 1/x *)
        let
          val invX = C.rfracInvertVar bCtx (C.rfracFromPoly bCtx p)
        in
          F.fromRatFunc (fld, invX)
        end
    end

  fun evaluateOpt (pl : 'a place, a : 'a F.elt) : 'a res_elt option =
    let
      val fld = #field pl
    in
      if F.isZero (fld, a) then SOME (resZero pl)
      else
        let val v = valuation (pl, a) in
          if v < 0 then NONE
          else if v > 0 then SOME (resZero pl)
          else
            let
              val ord = #order pl
              val bCtx = F.baseCtx fld
              val r = #ring bCtx
              val p = basePoly pl
              val coords = O.toOrderCoords (ord, a)
              val (den, _) = C.clearVecDenom bCtx coords
              val (k, d0) = C.polySplitAt bCtx (den, p)
              val beta = F.mul (fld, a, modelPolyElt (ord, den))
              val d0Res = reduceStrictOrderElt (pl, modelPolyElt (ord, d0))
            in
              if k = 0 then
                SOME (resDivF (pl, reduceStrictOrderElt (pl, beta), d0Res))
              else
                let
                  val s = k * ramificationIndex pl
                  val tauS = F.pow (fld, #antiUniformizer (#pf pl), IntInf.fromInt s)
                  val pkElt = modelPolyElt (ord, C.polyPow r (p, k))
                  val beta1 = F.mul (fld, beta, tauS)
                  val gamma1 = F.mul (fld, pkElt, tauS)
                  val numRes = reduceStrictOrderElt (pl, beta1)
                  val denRes = resMul (pl, reduceStrictOrderElt (pl, gamma1), d0Res)
                in
                  SOME (resDivF (pl, numRes, denRes))
                end
            end
        end
    end

  fun evaluate (pl : 'a place, a : 'a F.elt) : 'a res_elt =
    case evaluateOpt (pl, a) of
      SOME v => v
    | NONE => MathError.raiseError (MathError.DivByZero, "Places.evaluate",
        "element has a pole at place")

  (* ---- Exact Hensel-lifted local power series & Puiseux embeddings F -> kappa(P)((t)) ---- *)

  fun ceilLog2 (n : int) : int =
    let
      fun go (k, p2) = if p2 >= n then k else go (k + 1, p2 * 2)
    in
      go (1, 2)
    end

  fun expandAtPlace (pl : 'a place, a : 'a F.elt, prec : int) : 'a res_elt PowerSeries.ser =
    let
      val fld = #field pl
      val () = FunFieldBudget.checkSeriesPrec (F.budget fld, "Places.expandAtPlace", prec)
      val resCtx = residueFieldCtx pl
      val resR = #ring resCtx
    in
      if F.isZero (fld, a) then PowerSeries.zero prec
      else if prec = 0 then
        PowerSeries.fromCoeffs resR {valuation = valuation (pl, a), coeffs = Vector.fromList []}
      else
        let
          val ord = #order pl
          val bCtx = F.baseCtx fld
          val r = #ring bCtx
          val p = basePoly pl
          val eP = ramificationIndex pl
          val m = residueDegree pl
          val pi = uniformizer pl
          val tau = #antiUniformizer (#pf pl)
          val v = valuation (pl, a)
          val beta0 = F.mul (fld, a, F.pow (fld, pi, IntInf.fromInt (~v)))
          (* Modulus p^M in K[t] with M * eP >= prec + eP *)
          val mExp = ((prec + eP - 1) div eP) + 1
          val targetOrd = mExp * eP
          val pM = C.polyPow r (p, mExp)
          val liftSteps = ceilLog2 (targetOrd + 1) + 1

          fun modPM (x : 'a F.elt) : 'a F.elt =
            let
              val coords = O.toOrderCoords (ord, x)
              val redCoords = Vector.map (fn rf =>
                if C.rfracIsZero rf then C.rfracZero bCtx
                else
                  let
                    val d = RatFunc.denominator rf
                    val pX =
                      if PolyCtx.degree d = 0 then
                        C.polyScale r (#inv bCtx (Vector.sub (d, 0)), RatFunc.numerator rf)
                      else
                        MathError.raiseError (MathError.Domain, "Places.expandAtPlace",
                          "non-integral coordinate in mod p^M reduction")
                    val (_, rem) = PolyCtx.divRem bCtx (pX, pM)
                  in
                    C.rfracFromPoly bCtx rem
                  end) coords
            in
              O.fromOrderCoords (ord, redCoords)
            end

          fun newtonInvInOrder (x : 'a F.elt) : 'a F.elt =
            let
              val xRes = reduceStrictOrderElt (pl, x)
              val u0 = residueLift (pl, resInv (pl, xRes))
              val oneF = F.one fld
              fun step (i, u) =
                if i >= liftSteps then u
                else
                  let
                    val err = F.sub (fld, oneF, modPM (F.mul (fld, x, u)))
                    val uNext = modPM (F.add (fld, u, F.mul (fld, u, err)))
                  in
                    step (i + 1, uNext)
                  end
            in
              step (0, modPM u0)
            end

          fun reduceToOrderModPM (x : 'a F.elt) : 'a F.elt =
            let
              val coords = O.toOrderCoords (ord, x)
              val (den, _) = C.clearVecDenom bCtx coords
              val (k, d0) = C.polySplitAt bCtx (den, p)
              val beta = F.mul (fld, x, modelPolyElt (ord, den))
              (* Invert d0 mod p^M *)
              val {g = gD0, u = uD0, ...} = PolyCtx.gcdExt bCtx (d0, pM)
              val d0InvPoly =
                let val invG = #inv bCtx (Vector.sub (gD0, 0)) in
                  #2 (PolyCtx.divRem bCtx (C.polyScale r (invG, uD0), pM))
                end
              val d0InvElt = modelPolyElt (ord, d0InvPoly)
            in
              if k = 0 then
                modPM (F.mul (fld, modPM beta, d0InvElt))
              else
                let
                  val s = k * eP
                  val tauS = F.pow (fld, tau, IntInf.fromInt s)
                  val pkElt = modelPolyElt (ord, C.polyPow r (p, k))
                  val beta1 = modPM (F.mul (fld, beta, tauS))
                  val gamma1 = modPM (F.mul (fld, pkElt, tauS))
                  val gammaInv = newtonInvInOrder gamma1
                in
                  modPM (F.mul (fld, modPM (F.mul (fld, beta1, gammaInv)), d0InvElt))
                end
            end

          (* Build ring-homomorphic coefficient embedding iota : kappa(P) -> O / p^M O *)
          val iota : 'a res_elt -> 'a F.elt =
            if m = 1 then
              (fn c =>
                case residueToBaseOpt (pl, c) of
                  SOME s => F.fromBase (fld, s)
                | NONE => F.zero fld)
            else
              let
                fun evalPolyRes (poly : 'a PolyCtx.poly, z : 'a res_elt) : 'a res_elt =
                  let
                    val deg = PolyCtx.degree poly
                    fun go (i, acc) =
                      if i < 0 then acc
                      else go (i - 1, resAdd (pl, resMul (pl, acc, z), residueFromBase (pl, Vector.sub (poly, i))))
                  in
                    go (deg, resZero pl)
                  end
                fun evalPolyO (poly : 'a PolyCtx.poly, z : 'a F.elt) : 'a F.elt =
                  let
                    val deg = PolyCtx.degree poly
                    fun go (i, acc) =
                      if i < 0 then acc
                      else
                        let val next = modPM (F.add (fld, F.mul (fld, acc, z), F.fromBase (fld, Vector.sub (poly, i)))) in
                          go (i - 1, next)
                        end
                  in
                    go (deg, F.zero fld)
                  end
                fun isGoodPrim (cand : 'a res_elt) : ('a PolyCtx.poly * 'a PolyCtx.poly) option =
                  let
                    val mp = residueMinPoly (pl, cand)
                  in
                    if PolyCtx.degree mp <> m then NONE
                    else
                      let val dmp = PolyCtx.deriv r mp in
                        if resIsZero (pl, evalPolyRes (dmp, cand)) then NONE
                        else SOME (mp, dmp)
                      end
                  end
                fun findPrim () : 'a res_elt * 'a PolyCtx.poly * 'a PolyCtx.poly =
                  let
                    fun tryBasis i =
                      if i >= m then NONE
                      else
                        let val ei = Vector.tabulate (m, fn j => if j = i then #one r else #zero r) in
                          case isGoodPrim ei of
                            SOME (mp, dmp) => SOME (ei, mp, dmp)
                          | NONE => tryBasis (i + 1)
                        end
                    fun tryCombos k =
                      if k > 200 then
                        MathError.raiseError (MathError.Unsupported, "Places.expandAtPlace",
                          "residue class field is inseparable over base field")
                      else
                        let
                          val kS = #fromInt r (IntInf.fromInt k)
                          fun build (i, cPow, acc) =
                            if i >= m then acc
                            else
                              let val ei = Vector.tabulate (m, fn j => if j = i then cPow else #zero r) in
                                build (i + 1, #mul r (cPow, kS), resAdd (pl, acc, ei))
                              end
                          val cand = build (0, #one r, resZero pl)
                        in
                          case isGoodPrim cand of
                            SOME (mp, dmp) => (cand, mp, dmp)
                          | NONE => tryCombos (k + 1)
                        end
                  in
                    case tryBasis 0 of
                      SOME res => res
                    | NONE => tryCombos 1
                  end
                val (thetaBar, mp, dmp) = findPrim ()
                (* Power basis matrix B over K: row j is thetaBar^j *)
                val powMat =
                  let
                    fun build (j, cur, acc) =
                      if j >= m then Vector.fromList (List.rev acc)
                      else build (j + 1, resMul (pl, cur, thetaBar), cur :: acc)
                  in
                    build (0, resOne pl, [])
                  end
                val powMatInv =
                  case MatCtx.invOpt bCtx powMat of
                    SOME invM => invM
                  | NONE => MathError.raiseError (MathError.Singular, "Places.expandAtPlace",
                      "primitive element power matrix is singular")
                (* Coupled quadratic Newton lift of (theta, w) with M(theta) = 0 and w * M'(theta) = 1 mod P^(targetOrd) *)
                val theta0 = modPM (residueLift (pl, thetaBar))
                val w0 = modPM (residueLift (pl, resInv (pl, evalPolyRes (dmp, thetaBar))))
                val oneF = F.one fld
                fun liftLoop (i, th, w) =
                  if i >= liftSteps then th
                  else
                    let
                      val mTh = evalPolyO (mp, th)
                      val thNext = modPM (F.sub (fld, th, modPM (F.mul (fld, w, mTh))))
                      val dmTh = evalPolyO (dmp, thNext)
                      val err = F.sub (fld, oneF, modPM (F.mul (fld, dmTh, w)))
                      val wNext = modPM (F.add (fld, w, modPM (F.mul (fld, w, err))))
                    in
                      liftLoop (i + 1, thNext, wNext)
                    end
                val thetaLift = liftLoop (0, theta0, w0)
                val thetaPows =
                  let
                    fun build (j, cur, acc) =
                      if j >= m then Vector.fromList (List.rev acc)
                      else build (j + 1, modPM (F.mul (fld, cur, thetaLift)), cur :: acc)
                  in
                    build (0, oneF, [])
                  end
              in
                fn c =>
                  let
                    val pCoords = C.vecMatMul r (c, powMatInv)
                    fun sumJ (j, acc) =
                      if j >= m then acc
                      else
                        let val aj = Vector.sub (pCoords, j) in
                          if #isZero r aj then sumJ (j + 1, acc)
                          else
                            let val term = F.mul (fld, F.fromBase (fld, aj), Vector.sub (thetaPows, j)) in
                              sumJ (j + 1, modPM (F.add (fld, acc, term)))
                            end
                        end
                  in
                    sumJ (0, F.zero fld)
                  end
              end

          (* Precompute eta = pi * tau in O (unit at P) and its mod p^M inverse *)
          val eta = modPM (F.mul (fld, pi, tau))
          val etaInv = newtonInvInOrder eta
          val cur0 = reduceToOrderModPM beta0
          fun expandLoop (k, cur, acc) =
            if k >= prec then Vector.fromList (List.rev acc)
            else
              let
                val ck = reduceStrictOrderElt (pl, cur)
                val diff = modPM (F.sub (fld, cur, iota ck))
                val next =
                  if k + 1 >= prec then cur
                  else modPM (F.mul (fld, modPM (F.mul (fld, diff, tau)), etaInv))
              in
                expandLoop (k + 1, next, ck :: acc)
              end
          val coeffs = expandLoop (0, cur0, [])
        in
          PowerSeries.fromCoeffs resR {valuation = v, coeffs = coeffs}
        end
    end

  fun expandAtPlacePuiseux (pl : 'a place, a : 'a F.elt, prec : int) : 'a res_elt PuiseuxSeries.pser =
    let
      val resCtx = residueFieldCtx pl
      val resR = #ring resCtx
      val e = ramificationIndex pl
      val ps = expandAtPlace (pl, a, prec)
    in
      if e = 1 then
        PuiseuxSeries.fromPowerSeries resR ps
      else
        let
          val eInf = IntInf.fromInt e
          val v = PowerSeries.valuation ps
          val rp = PowerSeries.relPrec ps
          val absP = Rational.make (IntInf.fromInt (v + rp), eInf)
          fun collect (k, acc) =
            if k >= rp then List.rev acc
            else
              let
                val ck = PowerSeries.coeff resR (ps, v + k)
                val expQ = Rational.make (IntInf.fromInt (v + k), eInf)
              in
                if #isZero resR ck then collect (k + 1, acc)
                else collect (k + 1, (ck, expQ) :: acc)
              end
        in
          PuiseuxSeries.fromTerms resR {terms = collect (0, []), prec = absP}
        end
    end
end
