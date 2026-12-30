(* Generic finitely generated modules over Dedekind domains via row-convention
   pseudomatrices `(M, [I_1, ..., I_r])`: Cohen's pseudomatrix row HNF and
   ascending SNF, Steinitz classes, elementary divisors, submodules, sums,
   intersections, quotients, `Hom` spaces, and `MathMap.hom` module maps.

   Implements: MOD_DED *)

structure ModDed :> MOD_DED =
struct
  structure R = Rational

  (* ---- Types ---- *)

  type ('a, 'i) domain = {
    dedekind : ('a, 'i) RingCtx.dedekind_ctx,
    field : 'a RingCtx.field_ctx,
    idealZero : 'i,
    idealOne : 'i,
    idealIsZero : 'i -> bool,
    idealEqual : 'i * 'i -> bool,
    idealInv : 'i -> 'i,
    idealDiv : 'i * 'i -> 'i,
    idealIntersect : 'i * 'i -> 'i,
    idealAddToOne : 'i * 'i -> 'a * 'a,
    idealCoprime : 'i * 'i -> 'a,
    idealContains : 'i * 'a -> bool,
    reduceModIdeal : 'a * 'i -> 'a * 'a,
    idealCompareSize : 'i * 'i -> order,
    idealToString : 'i -> string
  }

  type ('a, 'i) pseudo_mat = {
    rows : 'a vector vector,
    ideals : 'i vector
  }

  type ('a, 'i) snf_result = {
    invariantFactors : 'i list,
    allDivisors : 'i list,
    freeIdeals : 'i list,
    basisRows : 'a vector vector,
    basisIdeals : 'i vector,
    torsionMultipliers : 'i option vector
  }

  type ('a, 'i) t = {
    dom : ('a, 'i) domain,
    deg : int,
    genPm : ('a, 'i) pseudo_mat,
    relPm : ('a, 'i) pseudo_mat
  }

  type ('a, 'i) mod_hom = {
    src : ('a, 'i) t,
    dst : ('a, 'i) t,
    applyFn : 'a vector -> 'a vector
  }

  type ('a, 'i) hom_module = {
    domain : ('a, 'i) t,
    codomain : ('a, 'i) t,
    module : ('a, 'i) t,
    toHom : 'a vector -> ('a, 'i) mod_hom,
    basisHoms : ('a, 'i) mod_hom list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Built-in Nf / Bnf Dedekind domain adapters ---- *)

  fun nfIsIntegral (x : Nf.elt) : bool =
    Vector.all (fn c => R.den c = oneI) (Nf.toCoords x)

  fun nfIsZeroElt (x : Nf.elt) : bool =
    Vector.all R.isZero (Nf.toCoords x)

  fun nfIsZeroIdl (idl : Ideal.t) : bool =
    let val (h, _) = Ideal.toMatrix idl in
      IntMat.rows h = 0 orelse IntMat.sub (h, 0, 0) = zeroI
    end

  fun nfFromIntElt (k : Nf.t, n : IntInf.int) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const (R.fromIntInf n))

  fun nfReduceModIdeal (k : Nf.t, a : Nf.elt, mIdl : Ideal.t) : Nf.elt * Nf.elt =
    if nfIsZeroElt a then (Nf.zero k, Nf.zero k)
    else if nfIsZeroIdl mIdl then (Nf.zero k, a)
    else
      let
        val (hM, den) = Ideal.toMatrix mIdl
        val aScaled = if den = oneI then a else Nf.eltMul (k, a, nfFromIntElt (k, den))
        val rScaled = Nf.eltReduce (k, aScaled, hM)
        val rMod = if den = oneI then rScaled else Nf.eltDiv (k, rScaled, nfFromIntElt (k, den))
        val q = Nf.eltSub (k, a, rMod)
      in
        (q, rMod)
      end

  fun makeNfDedekindCtx (k : Nf.t, isPrincFn : Ideal.t -> Nf.elt option)
        : (Nf.elt, Ideal.t) RingCtx.dedekind_ctx =
    let
      val fctx = Nf.fieldCtx k
      val rctx = #ring fctx
      val domCtx : Nf.elt RingCtx.integral_domain_ctx = {
        ring = rctx,
        exactDiv = fn (a, b) =>
          if nfIsZeroElt b then NONE
          else
            let val q = Nf.eltDiv (k, a, b) in
              if nfIsIntegral q then SOME q else NONE
            end,
        unitNormal = fn a => {unitPart = Nf.one k, canonical = a}
      }
      val zeroIdl = Ideal.fromInt (k, zeroI)
    in
      {
        domain = domCtx,
        idealFromGens = fn xs =>
          let val nonZero = List.filter (fn x => not (nfIsZeroElt x)) xs in
            if List.null nonZero then zeroIdl else Ideal.hnf (k, nonZero)
          end,
        idealAdd = fn (i1, i2) =>
          if nfIsZeroIdl i1 then i2
          else if nfIsZeroIdl i2 then i1
          else Ideal.add (k, i1, i2),
        idealMul = fn (i1, i2) =>
          if nfIsZeroIdl i1 orelse nfIsZeroIdl i2 then zeroIdl
          else Ideal.mul (k, i1, i2),
        idealFactor = fn idl =>
          if nfIsZeroIdl idl then []
          else List.map (fn (pr, e) => (Ideal.fromPrime (k, pr), e)) (Ideal.factor (k, idl)),
        isPrincipal = isPrincFn
      }
    end

  fun nfBasicIsPrincipal (k : Nf.t) (idl : Ideal.t) : Nf.elt option =
    if nfIsZeroIdl idl then SOME (Nf.zero k)
    else
      let
        val oneIdl = Ideal.fromInt (k, oneI)
      in
        if idl = oneIdl then SOME (Nf.one k)
        else
          let
            val (redIdl, factor) = Ideal.red (k, idl, NONE)
          in
            if redIdl = oneIdl then SOME (Nf.eltDiv (k, Nf.one k, factor))
            else
              let
                val cand = Nf.eltDiv (k, Ideal.min (k, redIdl, NONE), factor)
              in
                if Ideal.hnf (k, [cand]) = idl then SOME cand else NONE
              end
          end
      end

  fun nfDedekindCtx (k : Nf.t) : (Nf.elt, Ideal.t) RingCtx.dedekind_ctx =
    makeNfDedekindCtx (k, nfBasicIsPrincipal k)

  fun bnfDedekindCtx (b : Bnf.t) : (Nf.elt, Ideal.t) RingCtx.dedekind_ctx =
    let val k = Bnf.nf b in
      makeNfDedekindCtx (k, fn idl =>
        if nfIsZeroIdl idl then SOME (Nf.zero k)
        else #generator (Bnf.isPrincipal (b, idl)))
    end

  fun makeNfDomain (k : Nf.t, dctx : (Nf.elt, Ideal.t) RingCtx.dedekind_ctx)
        : (Nf.elt, Ideal.t) domain =
    let
      val zeroIdl = Ideal.fromInt (k, zeroI)
      val oneIdl = Ideal.fromInt (k, oneI)
    in
      {
        dedekind = dctx,
        field = Nf.fieldCtx k,
        idealZero = zeroIdl,
        idealOne = oneIdl,
        idealIsZero = nfIsZeroIdl,
        idealEqual = fn (a, b) => a = b,
        idealInv = fn idl => Ideal.inv (k, idl),
        idealDiv = fn (a, b) =>
          if nfIsZeroIdl a then zeroIdl else Ideal.divI (k, a, b),
        idealIntersect = fn (a, b) =>
          if nfIsZeroIdl a orelse nfIsZeroIdl b then zeroIdl
          else Ideal.intersect (k, a, b),
        idealAddToOne = fn (a, b) =>
          (case Ideal.addToOne (k, [a, b]) of
             [u, v] => (u, v)
           | _ => MathError.raiseError (MathError.Domain, "ModDed.idealAddToOne",
                    "ideals are not coprime")),
        idealCoprime = fn (i, j) => Ideal.coprime (k, i, j),
        idealContains = fn (idl, x) =>
          if nfIsZeroElt x then true
          else if nfIsZeroIdl idl then false
          else Ideal.add (k, idl, Ideal.hnf (k, [x])) = idl,
        reduceModIdeal = fn (a, mIdl) => nfReduceModIdeal (k, a, mIdl),
        idealCompareSize = fn (a, b) =>
          R.compare (Ideal.norm (k, a), Ideal.norm (k, b)),
        idealToString = fn idl =>
          if nfIsZeroIdl idl then "(0)"
          else "Ideal(N=" ^ R.toString (Ideal.norm (k, idl)) ^ ")"
      }
    end

  fun nfDomain (k : Nf.t) : (Nf.elt, Ideal.t) domain =
    makeNfDomain (k, nfDedekindCtx k)

  fun bnfDomain (b : Bnf.t) : (Nf.elt, Ideal.t) domain =
    makeNfDomain (Bnf.nf b, bnfDedekindCtx b)

  (* ---- Generic field and pseudomatrix vector helpers ---- *)

  fun validatePseudoMat (oper : string, pm : ('a, 'i) pseudo_mat) : int * int =
    let
      val rs = #rows pm
      val idls = #ideals pm
      val r = Vector.length rs
      val m = Vector.length idls
      val () =
        if r <> m then
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "pseudomatrix row count does not match ideals vector length")
        else ()
    in
      if r = 0 then (0, 0)
      else
        let
          val n = Vector.length (Vector.sub (rs, 0))
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (rs, i)) <> n then
              MathError.raiseError (MathError.DimensionMismatch, oper,
                "pseudomatrix rows have inconsistent lengths")
            else check (i + 1)
          val () = check 1
        in
          (r, n)
        end
    end

  fun validatePseudoMatWithDeg (oper : string, deg : int, pm : ('a, 'i) pseudo_mat) : int =
    let
      val rs = #rows pm
      val idls = #ideals pm
      val r = Vector.length rs
      val () =
        if r <> Vector.length idls then
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "pseudomatrix row count does not match ideals vector length")
        else ()
      fun check i =
        if i >= r then ()
        else if Vector.length (Vector.sub (rs, i)) <> deg then
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "pseudomatrix row length does not match ambient module degree")
        else check (i + 1)
      val () = check 0
    in
      r
    end

  fun emptyPseudoMat () : ('a, 'i) pseudo_mat =
    {rows = Vector.fromList [], ideals = Vector.fromList []}

  fun idealIsIntegral (dom : ('a, 'i) domain, idl : 'i) : bool =
    if #idealIsZero dom idl then true
    else #idealEqual dom (#idealAdd (#dedekind dom) (idl, #idealOne dom), #idealOne dom)

  fun idealDivides (dom : ('a, 'i) domain, dSmall : 'i, dBig : 'i) : bool =
    (* dSmall | dBig iff dBig <= dSmall iff dSmall + dBig = dSmall *)
    if #idealIsZero dom dSmall then #idealIsZero dom dBig
    else if #idealIsZero dom dBig then true
    else #idealEqual dom (#idealAdd (#dedekind dom) (dSmall, dBig), dSmall)

  (* ---- Cohen's Pseudomatrix Row HNF ---- *)

  fun pseudoHnf (dom : ('a, 'i) domain, pm : ('a, 'i) pseudo_mat) : ('a, 'i) pseudo_mat =
    let
      val (r, n) = validatePseudoMat ("ModDed.pseudoHnf", pm)
      val fctx = #field dom
      val rctx = #ring fctx
      val dctx = #dedekind dom
      val isZeroA = #isZero rctx
      val addA = #add rctx
      val subA = #sub rctx
      val mulA = #mul rctx
      val invA = #inv fctx
      val oneA = #one rctx
      val zeroA = #zero rctx
      val idealAdd = #idealAdd dctx
      val idealMul = #idealMul dctx
      val idealFromGens = #idealFromGens dctx
      val idealDiv = #idealDiv dom
      val idealEqual = #idealEqual dom
      val idealIsZero = #idealIsZero dom

      fun isRowNonZero (i : int) : bool =
        not (idealIsZero (Vector.sub (#ideals pm, i))) andalso
        not (Vector.all isZeroA (Vector.sub (#rows pm, i)))

      val activeIdx =
        let
          fun collect (i, acc) =
            if i >= r then List.rev acc
            else if isRowNonZero i then collect (i + 1, i :: acc)
            else collect (i + 1, acc)
        in
          collect (0, [])
        end
      val rAct = List.length activeIdx
    in
      if rAct = 0 orelse n = 0 then emptyPseudoMat ()
      else
        let
          val actVec = Vector.fromList activeIdx
          val rowArr = Array.tabulate (rAct, fn i =>
            let val src = Vector.sub (actVec, i) in
              Array.tabulate (n, fn j => Vector.sub (Vector.sub (#rows pm, src), j))
            end)
          val idlArr = Array.tabulate (rAct, fn i =>
            Vector.sub (#ideals pm, Vector.sub (actVec, i)))

          fun swapRows (i1 : int, i2 : int) : unit =
            if i1 = i2 then ()
            else
              let
                val v1 = Array.sub (rowArr, i1)
                val v2 = Array.sub (rowArr, i2)
                val id1 = Array.sub (idlArr, i1)
                val id2 = Array.sub (idlArr, i2)
              in
                Array.update (rowArr, i1, v2);
                Array.update (rowArr, i2, v1);
                Array.update (idlArr, i1, id2);
                Array.update (idlArr, i2, id1)
              end

          fun scaleRow (i : int, s : 'a) : unit =
            let
              val invS = invA s
              val v = Array.sub (rowArr, i)
              fun upd j =
                if j >= n then ()
                else (Array.update (v, j, mulA (Array.sub (v, j), invS)); upd (j + 1))
            in
              upd 0;
              Array.update (idlArr, i, idealMul (Array.sub (idlArr, i), idealFromGens [s]))
            end

          fun combinePivot (pivRow : int, otherRow : int, col : int) : unit =
            let
              val v1 = Array.sub (rowArr, pivRow)
              val v2 = Array.sub (rowArr, otherRow)
              val a2 = Array.sub (v2, col)
            in
              if isZeroA a2 then ()
              else
                let
                  val () = if #equal rctx (a2, oneA) then () else scaleRow (otherRow, a2)
                  val id1 = Array.sub (idlArr, pivRow)
                  val id2 = Array.sub (idlArr, otherRow)
                  val idSum = idealAdd (id1, id2)
                in
                  if idealEqual (idSum, id1) then
                    let
                      fun upd j =
                        if j >= n then ()
                        else (Array.update (v2, j, subA (Array.sub (v2, j), Array.sub (v1, j)));
                              upd (j + 1))
                    in
                      upd 0;
                      Array.update (v2, col, zeroA)
                    end
                  else if idealEqual (idSum, id2) then
                    let
                      fun upd j =
                        if j >= n then ()
                        else
                          let
                            val x1 = Array.sub (v1, j)
                            val x2 = Array.sub (v2, j)
                          in
                            Array.update (v1, j, x2);
                            Array.update (v2, j, subA (x1, x2));
                            upd (j + 1)
                          end
                    in
                      upd 0;
                      Array.update (v2, col, zeroA);
                      Array.update (idlArr, pivRow, id2);
                      Array.update (idlArr, otherRow, id1)
                    end
                  else
                    let
                      val aId1 = idealDiv (id1, idSum)
                      val aId2 = idealDiv (id2, idSum)
                      val (u, v) = #idealAddToOne dom (aId1, aId2)
                      val newId2 = idealDiv (idealMul (id1, id2), idSum)
                      fun upd j =
                        if j >= n then ()
                        else
                          let
                            val x1 = Array.sub (v1, j)
                            val x2 = Array.sub (v2, j)
                            val nx1 = addA (mulA (u, x1), mulA (v, x2))
                            val nx2 = subA (x2, x1)
                          in
                            Array.update (v1, j, nx1);
                            Array.update (v2, j, nx2);
                            upd (j + 1)
                          end
                    in
                      upd 0;
                      Array.update (v1, col, oneA);
                      Array.update (v2, col, zeroA);
                      Array.update (idlArr, pivRow, idSum);
                      Array.update (idlArr, otherRow, newId2)
                    end
                end
            end

          fun reduceAboveRow (pivRow : int, aboveRow : int, col : int) : unit =
            let
              val vPiv = Array.sub (rowArr, pivRow)
              val vAbove = Array.sub (rowArr, aboveRow)
              val b = Array.sub (vAbove, col)
            in
              if isZeroA b then ()
              else
                let
                  val mIdl = idealDiv (Array.sub (idlArr, pivRow), Array.sub (idlArr, aboveRow))
                  val (q, rMod) = #reduceModIdeal dom (b, mIdl)
                in
                  if isZeroA q then ()
                  else
                    let
                      fun upd j =
                        if j >= n then ()
                        else
                          (Array.update (vAbove, j, subA (Array.sub (vAbove, j),
                             mulA (q, Array.sub (vPiv, j))));
                           upd (j + 1))
                    in
                      upd 0;
                      Array.update (vAbove, col, rMod)
                    end
                end
            end

          fun findPivot (col : int, startRow : int) : int option =
            let
              fun scan (i : int, bestOpt : (int * 'i) option) =
                if i >= rAct then Option.map #1 bestOpt
                else
                  let val a = Array.sub (Array.sub (rowArr, i), col) in
                    if isZeroA a orelse idealIsZero (Array.sub (idlArr, i)) then
                      scan (i + 1, bestOpt)
                    else
                      let val prodIdl = idealMul (Array.sub (idlArr, i), idealFromGens [a]) in
                        case bestOpt of
                          NONE => scan (i + 1, SOME (i, prodIdl))
                        | SOME (_, bestIdl) =>
                            if #idealCompareSize dom (prodIdl, bestIdl) = LESS then
                              scan (i + 1, SOME (i, prodIdl))
                            else scan (i + 1, bestOpt)
                      end
                  end
            in
              scan (startRow, NONE)
            end

          fun sweep (col : int, pivRow : int) : int =
            if col >= n orelse pivRow >= rAct then pivRow
            else
              case findPivot (col, pivRow) of
                NONE => sweep (col + 1, pivRow)
              | SOME p0 =>
                  let
                    val () = swapRows (p0, pivRow)
                    val piv = Array.sub (Array.sub (rowArr, pivRow), col)
                    val () =
                      if #equal rctx (piv, oneA) then ()
                      else (scaleRow (pivRow, piv); Array.update (Array.sub (rowArr, pivRow), col, oneA))
                    fun elimBelow i =
                      if i >= rAct then ()
                      else (combinePivot (pivRow, i, col); elimBelow (i + 1))
                    val () = elimBelow (pivRow + 1)
                    fun redAbove i =
                      if i >= pivRow then ()
                      else (reduceAboveRow (pivRow, i, col); redAbove (i + 1))
                    val () = redAbove 0
                  in
                    sweep (col + 1, pivRow + 1)
                  end

          val rankOut = sweep (0, 0)
          val outRows = Vector.tabulate (rankOut, fn i =>
            let val arr = Array.sub (rowArr, i) in
              Vector.tabulate (n, fn j => Array.sub (arr, j))
            end)
          val outIdls = Vector.tabulate (rankOut, fn i => Array.sub (idlArr, i))
        in
          {rows = outRows, ideals = outIdls}
        end
    end

  (* ---- Coordinate solving against a row-HNF pseudomatrix ---- *)

  fun pivotColOfRow (dom : ('a, 'i) domain, row : 'a vector) : int option =
    let
      val n = Vector.length row
      val isZeroA = #isZero (#ring (#field dom))
      fun scan j =
        if j >= n then NONE
        else if not (isZeroA (Vector.sub (row, j))) then SOME j
        else scan (j + 1)
    in
      scan 0
    end

  fun solveInRowHnfField (dom : ('a, 'i) domain, deg : int, pmHnf : ('a, 'i) pseudo_mat, v : 'a vector)
        : 'a vector option =
    (* Expresses v in K-span of rows of row-HNF pmHnf: v = sum c_i * row_i *)
    let
      val rctx = #ring (#field dom)
      val isZeroA = #isZero rctx
      val subA = #sub rctx
      val mulA = #mul rctx
      val k = Vector.length (#rows pmHnf)
    in
      if Vector.length v <> deg then NONE
      else
        let
          val rem = Array.tabulate (deg, fn j => Vector.sub (v, j))
          val cs = Array.array (k, #zero rctx)
          fun step i =
            if i >= k then true
            else
              let val row = Vector.sub (#rows pmHnf, i) in
                case pivotColOfRow (dom, row) of
                  NONE => false
                | SOME pCol =>
                    let
                      val c = Array.sub (rem, pCol)
                      val () = Array.update (cs, i, c)
                      val () =
                        if isZeroA c then ()
                        else
                          let
                            fun upd j =
                              if j >= deg then ()
                              else
                                (Array.update (rem, j, subA (Array.sub (rem, j),
                                   mulA (c, Vector.sub (row, j))));
                                 upd (j + 1))
                          in
                            upd pCol
                          end
                    in
                      step (i + 1)
                    end
              end
          val ok = step 0
          val allRemZero =
            let
              fun chk j =
                if j >= deg then true
                else if isZeroA (Array.sub (rem, j)) then chk (j + 1)
                else false
            in
              chk 0
            end
        in
          if ok andalso allRemZero then
            SOME (Vector.tabulate (k, fn i => Array.sub (cs, i)))
          else NONE
        end
    end

  fun memberInRowHnf (dom : ('a, 'i) domain, deg : int, pmHnf : ('a, 'i) pseudo_mat, v : 'a vector) : bool =
    case solveInRowHnfField (dom, deg, pmHnf, v) of
      NONE => false
    | SOME cs =>
        let
          val k = Vector.length cs
          fun chk i =
            if i >= k then true
            else if #idealContains dom (Vector.sub (#ideals pmHnf, i), Vector.sub (cs, i)) then
              chk (i + 1)
            else false
        in
          chk 0
        end

  fun pseudoMatSubset (dom : ('a, 'i) domain, deg : int, subPm : ('a, 'i) pseudo_mat,
                       supHnf : ('a, 'i) pseudo_mat) : bool =
    let
      val r = Vector.length (#rows subPm)
      val dctx = #dedekind dom
      val isZeroA = #isZero (#ring (#field dom))
      fun checkRow i =
        if i >= r then true
        else
          let
            val row = Vector.sub (#rows subPm, i)
            val idlI = Vector.sub (#ideals subPm, i)
          in
            if #idealIsZero dom idlI orelse Vector.all isZeroA row then checkRow (i + 1)
            else
              case solveInRowHnfField (dom, deg, supHnf, row) of
                NONE => false
              | SOME cs =>
                  let
                    val k = Vector.length cs
                    fun checkCoord j =
                      if j >= k then true
                      else
                        let val c = Vector.sub (cs, j) in
                          if isZeroA c then checkCoord (j + 1)
                          else
                            let
                              val termIdl = #idealMul dctx (idlI, #idealFromGens dctx [c])
                              val targetIdl = Vector.sub (#ideals supHnf, j)
                            in
                              if idealDivides (dom, targetIdl, termIdl) then checkCoord (j + 1)
                              else false
                            end
                        end
                  in
                    if checkCoord 0 then checkRow (i + 1) else false
                  end
          end
    in
      checkRow 0
    end

  fun pseudoMatEqual (dom : ('a, 'i) domain, deg : int, pm1 : ('a, 'i) pseudo_mat,
                      pm2 : ('a, 'i) pseudo_mat) : bool =
    pseudoMatSubset (dom, deg, pm1, pm2) andalso pseudoMatSubset (dom, deg, pm2, pm1)

  (* ---- Steinitz Normal Form (Cohen Algorithm 1.2.19) ---- *)

  fun steinitzForm (dom : ('a, 'i) domain, pm : ('a, 'i) pseudo_mat) : ('a, 'i) pseudo_mat * 'i =
    let
      val h = pseudoHnf (dom, pm)
      val k = Vector.length (#rows h)
      val fctx = #field dom
      val rctx = #ring fctx
      val dctx = #dedekind dom
      val addA = #add rctx
      val mulA = #mul rctx
      val negA = #neg rctx
      val divA = #divF fctx
      val idealMul = #idealMul dctx
      val idealFromGens = #idealFromGens dctx
      val idealOne = #idealOne dom
    in
      if k = 0 then (h, idealOne)
      else if k = 1 then (h, Vector.sub (#ideals h, 0))
      else
        let
          val n = Vector.length (Vector.sub (#rows h, 0))
          val rowsArr = Array.tabulate (k, fn i => Vector.sub (#rows h, i))
          val idlsArr = Array.tabulate (k, fn i => Vector.sub (#ideals h, i))
          fun linComb (c1 : 'a, v1 : 'a vector, c2 : 'a, v2 : 'a vector) : 'a vector =
            Vector.tabulate (n, fn j =>
              addA (mulA (c1, Vector.sub (v1, j)), mulA (c2, Vector.sub (v2, j))))
          fun reducePair i =
            if i >= k - 1 then ()
            else
              let
                val id1 = Array.sub (idlsArr, i)
                val id2 = Array.sub (idlsArr, i + 1)
                val u = Array.sub (rowsArr, i)
                val v = Array.sub (rowsArr, i + 1)
                val alpha = #idealCoprime dom (id1, idealOne)
                val aInt = idealMul (id1, idealFromGens [alpha])
                val beta = #idealCoprime dom (id2, aInt)
                val bInt = idealMul (id2, idealFromGens [beta])
                val (x, y) = #idealAddToOne dom (aInt, bInt)
                val u' = linComb (divA (x, alpha), u, divA (y, beta), v)
                val v' = linComb (negA beta, u, alpha, v)
              in
                Array.update (rowsArr, i, u');
                Array.update (rowsArr, i + 1, v');
                Array.update (idlsArr, i, idealOne);
                Array.update (idlsArr, i + 1, idealMul (id1, id2));
                reducePair (i + 1)
              end
          val () = reducePair 0
          val outRows = Vector.tabulate (k, fn i => Array.sub (rowsArr, i))
          val outIdls = Vector.tabulate (k, fn i => Array.sub (idlsArr, i))
          val steinitzIdl = Array.sub (idlsArr, k - 1)
        in
          ({rows = outRows, ideals = outIdls}, steinitzIdl)
        end
    end

  (* ---- Cohen's Ascending Pseudomatrix SNF (Algorithm 1.7.3) ---- *)

  fun pseudoSnf (dom : ('a, 'i) domain, ambient : ('a, 'i) pseudo_mat, sub : ('a, 'i) pseudo_mat)
        : ('a, 'i) snf_result =
    let
      val (rAmb, nAmb) = validatePseudoMat ("ModDed.pseudoSnf", ambient)
      val (rSub, nSub) = validatePseudoMat ("ModDed.pseudoSnf", sub)
      val deg = if rAmb > 0 then nAmb else nSub
      val () =
        if rAmb > 0 andalso rSub > 0 andalso nAmb <> nSub then
          MathError.raiseError (MathError.DimensionMismatch, "ModDed.pseudoSnf",
            "ambient and submodule dimensions differ")
        else ()
      val mHnf = pseudoHnf (dom, ambient)
      val nHnf = pseudoHnf (dom, sub)
      val m = Vector.length (#rows mHnf)
      val r = Vector.length (#rows nHnf)
      val () =
        if not (pseudoMatSubset (dom, deg, nHnf, mHnf)) then
          MathError.raiseError (MathError.Domain, "ModDed.pseudoSnf",
            "submodule is not contained in ambient module")
        else ()
      val fctx = #field dom
      val rctx = #ring fctx
      val dctx = #dedekind dom
      val isZeroA = #isZero rctx
      val addA = #add rctx
      val subA = #sub rctx
      val mulA = #mul rctx
      val negA = #neg rctx
      val invA = #inv fctx
      val oneA = #one rctx
      val zeroA = #zero rctx
      val idealAdd = #idealAdd dctx
      val idealMul = #idealMul dctx
      val idealFromGens = #idealFromGens dctx
      val idealDiv = #idealDiv dom
      val idealIntersect = #idealIntersect dom
      val idealEqual = #idealEqual dom
      val idealOne = #idealOne dom
    in
      if m = 0 then
        {
          invariantFactors = [],
          allDivisors = [],
          freeIdeals = [],
          basisRows = Vector.fromList [],
          basisIdeals = Vector.fromList [],
          torsionMultipliers = Vector.fromList []
        }
      else if r = 0 then
        {
          invariantFactors = [],
          allDivisors = [],
          freeIdeals = List.tabulate (m, fn j => Vector.sub (#ideals mHnf, j)),
          basisRows = #rows mHnf,
          basisIdeals = #ideals mHnf,
          torsionMultipliers = Vector.tabulate (m, fn _ => NONE)
        }
      else
        let
          (* Express each row of nHnf in mHnf basis *)
          val cMat = Array.tabulate (r, fn i =>
            case solveInRowHnfField (dom, deg, mHnf, Vector.sub (#rows nHnf, i)) of
              SOME cs => Array.tabulate (m, fn j => Vector.sub (cs, j))
            | NONE => MathError.raiseError (MathError.Domain, "ModDed.pseudoSnf",
                        "submodule row outside ambient span"))
          val aIdl = Array.tabulate (r, fn i => Vector.sub (#ideals nHnf, i))
          val bIdl = Array.tabulate (m, fn j => Vector.sub (#ideals mHnf, j))
          val vBas = Array.tabulate (m, fn j =>
            Array.tabulate (deg, fn col => Vector.sub (Vector.sub (#rows mHnf, j), col)))

          fun swapRows (i1 : int, i2 : int) : unit =
            if i1 = i2 then ()
            else
              let
                val r1 = Array.sub (cMat, i1)
                val r2 = Array.sub (cMat, i2)
                val id1 = Array.sub (aIdl, i1)
                val id2 = Array.sub (aIdl, i2)
              in
                Array.update (cMat, i1, r2);
                Array.update (cMat, i2, r1);
                Array.update (aIdl, i1, id2);
                Array.update (aIdl, i2, id1)
              end

          fun swapCols (j1 : int, j2 : int) : unit =
            if j1 = j2 then ()
            else
              let
                fun sw i =
                  if i >= r then ()
                  else
                    let
                      val row = Array.sub (cMat, i)
                      val t = Array.sub (row, j1)
                    in
                      Array.update (row, j1, Array.sub (row, j2));
                      Array.update (row, j2, t);
                      sw (i + 1)
                    end
                val () = sw 0
                val id1 = Array.sub (bIdl, j1)
                val id2 = Array.sub (bIdl, j2)
                val v1 = Array.sub (vBas, j1)
                val v2 = Array.sub (vBas, j2)
              in
                Array.update (bIdl, j1, id2);
                Array.update (bIdl, j2, id1);
                Array.update (vBas, j1, v2);
                Array.update (vBas, j2, v1)
              end

          fun scaleRow (i : int, s : 'a) : unit =
            if #equal rctx (s, oneA) then ()
            else
              let
                val invS = invA s
                val row = Array.sub (cMat, i)
                fun upd j =
                  if j >= m then ()
                  else (Array.update (row, j, mulA (Array.sub (row, j), invS)); upd (j + 1))
              in
                upd 0;
                Array.update (aIdl, i, idealMul (Array.sub (aIdl, i), idealFromGens [s]))
              end

          fun scaleCol (j : int, s : 'a) : unit =
            if #equal rctx (s, oneA) then ()
            else
              let
                val invS = invA s
                fun updC i =
                  if i >= r then ()
                  else
                    let val row = Array.sub (cMat, i) in
                      Array.update (row, j, mulA (Array.sub (row, j), invS));
                      updC (i + 1)
                    end
                val v = Array.sub (vBas, j)
                fun updV d =
                  if d >= deg then ()
                  else (Array.update (v, d, mulA (Array.sub (v, d), s)); updV (d + 1))
              in
                updC 0;
                updV 0;
                Array.update (bIdl, j, idealDiv (Array.sub (bIdl, j), idealFromGens [s]))
              end

          fun elimRowAtCol (pivRow : int, otherRow : int, col : int) : unit =
            let
              val r1 = Array.sub (cMat, pivRow)
              val r2 = Array.sub (cMat, otherRow)
              val a2 = Array.sub (r2, col)
            in
              if isZeroA a2 then ()
              else
                let
                  val () = scaleRow (otherRow, a2)
                  val id1 = Array.sub (aIdl, pivRow)
                  val id2 = Array.sub (aIdl, otherRow)
                  val idSum = idealAdd (id1, id2)
                in
                  if idealEqual (idSum, id1) then
                    let
                      fun upd j =
                        if j >= m then ()
                        else (Array.update (r2, j, subA (Array.sub (r2, j), Array.sub (r1, j)));
                              upd (j + 1))
                    in
                      upd 0; Array.update (r2, col, zeroA)
                    end
                  else if idealEqual (idSum, id2) then
                    let
                      fun upd j =
                        if j >= m then ()
                        else
                          let val x1 = Array.sub (r1, j) val x2 = Array.sub (r2, j) in
                            Array.update (r1, j, x2);
                            Array.update (r2, j, subA (x1, x2));
                            upd (j + 1)
                          end
                    in
                      upd 0; Array.update (r2, col, zeroA);
                      Array.update (aIdl, pivRow, id2);
                      Array.update (aIdl, otherRow, id1)
                    end
                  else
                    let
                      val (u, v) = #idealAddToOne dom (idealDiv (id1, idSum), idealDiv (id2, idSum))
                      val newId2 = idealDiv (idealMul (id1, id2), idSum)
                      fun upd j =
                        if j >= m then ()
                        else
                          let val x1 = Array.sub (r1, j) val x2 = Array.sub (r2, j) in
                            Array.update (r1, j, addA (mulA (u, x1), mulA (v, x2)));
                            Array.update (r2, j, subA (x2, x1));
                            upd (j + 1)
                          end
                    in
                      upd 0;
                      Array.update (r1, col, oneA);
                      Array.update (r2, col, zeroA);
                      Array.update (aIdl, pivRow, idSum);
                      Array.update (aIdl, otherRow, newId2)
                    end
                end
            end

          fun elimColAtRow (pivCol : int, otherCol : int, row : int) : unit =
            let
              val a2 = Array.sub (Array.sub (cMat, row), otherCol)
            in
              if isZeroA a2 then ()
              else
                let
                  val () = scaleCol (otherCol, a2)
                  val b1 = Array.sub (bIdl, pivCol)
                  val b2 = Array.sub (bIdl, otherCol)
                  val pInter = idealIntersect (b1, b2)
                  val sSum = idealAdd (b1, b2)
                  val v1 = Array.sub (vBas, pivCol)
                  val v2 = Array.sub (vBas, otherCol)
                in
                  if idealEqual (pInter, b1) then
                    (* b1 <= b2: col2 <- col2 - col1, v1 <- v1 + v2 *)
                    let
                      fun updC i =
                        if i >= r then ()
                        else
                          let val rw = Array.sub (cMat, i) in
                            Array.update (rw, otherCol, subA (Array.sub (rw, otherCol), Array.sub (rw, pivCol)));
                            updC (i + 1)
                          end
                      fun updV d =
                        if d >= deg then ()
                        else (Array.update (v1, d, addA (Array.sub (v1, d), Array.sub (v2, d)));
                              updV (d + 1))
                    in
                      updC 0;
                      Array.update (Array.sub (cMat, row), otherCol, zeroA);
                      updV 0
                    end
                  else if idealEqual (pInter, b2) then
                    (* b2 <= b1: swap cols, then col2 <- col2 - col1 *)
                    let
                      val () = swapCols (pivCol, otherCol)
                      val v1' = Array.sub (vBas, pivCol)
                      val v2' = Array.sub (vBas, otherCol)
                      fun updC i =
                        if i >= r then ()
                        else
                          let val rw = Array.sub (cMat, i) in
                            Array.update (rw, otherCol, subA (Array.sub (rw, otherCol), Array.sub (rw, pivCol)));
                            updC (i + 1)
                          end
                      fun updV d =
                        if d >= deg then ()
                        else (Array.update (v1', d, addA (Array.sub (v1', d), Array.sub (v2', d)));
                              updV (d + 1))
                    in
                      updC 0;
                      Array.update (Array.sub (cMat, row), otherCol, zeroA);
                      updV 0
                    end
                  else
                    let
                      val i1 = idealDiv (pInter, b1)
                      val i2 = idealDiv (pInter, b2)
                      val (u, v) = #idealAddToOne dom (i1, i2)
                      fun updC i =
                        if i >= r then ()
                        else
                          let
                            val rw = Array.sub (cMat, i)
                            val x1 = Array.sub (rw, pivCol)
                            val x2 = Array.sub (rw, otherCol)
                          in
                            Array.update (rw, pivCol, addA (mulA (u, x1), mulA (v, x2)));
                            Array.update (rw, otherCol, subA (x2, x1));
                            updC (i + 1)
                          end
                      fun updV d =
                        if d >= deg then ()
                        else
                          let
                            val x1 = Array.sub (v1, d)
                            val x2 = Array.sub (v2, d)
                          in
                            Array.update (v1, d, addA (x1, x2));
                            Array.update (v2, d, addA (mulA (negA v, x1), mulA (u, x2)));
                            updV (d + 1)
                          end
                    in
                      updC 0;
                      Array.update (Array.sub (cMat, row), pivCol, oneA);
                      Array.update (Array.sub (cMat, row), otherCol, zeroA);
                      updV 0;
                      Array.update (bIdl, pivCol, pInter);
                      Array.update (bIdl, otherCol, sSum)
                    end
                end
            end

          (* Stage 1: Diagonalize C into [I_r | 0] *)
          fun findBestPivot (k : int) : int * int =
            let
              fun scan (i, j, best) =
                if i >= r then
                  (case best of
                     SOME (bi, bj, _) => (bi, bj)
                   | NONE => MathError.raiseError (MathError.Singular, "ModDed.pseudoSnf",
                               "unexpected zero submatrix in full-rank submodule"))
                else if j >= m then scan (i + 1, k, best)
                else
                  let val c = Array.sub (Array.sub (cMat, i), j) in
                    if isZeroA c then scan (i, j + 1, best)
                    else
                      let
                        val q = idealDiv (idealMul (Array.sub (aIdl, i), idealFromGens [c]),
                                          Array.sub (bIdl, j))
                      in
                        case best of
                          NONE => scan (i, j + 1, SOME (i, j, q))
                        | SOME (_, _, bq) =>
                            if #idealCompareSize dom (q, bq) = LESS then
                              scan (i, j + 1, SOME (i, j, q))
                            else scan (i, j + 1, best)
                      end
                  end
            in
              scan (k, k, NONE)
            end

          fun rowColClean (k : int) : bool =
            let
              fun chkCol i =
                if i >= r then true
                else if isZeroA (Array.sub (Array.sub (cMat, i), k)) then chkCol (i + 1)
                else false
              fun chkRow j =
                if j >= m then true
                else if isZeroA (Array.sub (Array.sub (cMat, k), j)) then chkRow (j + 1)
                else false
            in
              chkCol (k + 1) andalso chkRow (k + 1)
            end

          fun diagLoop (k : int) : unit =
            if k >= r then ()
            else
              let
                val (pi, pj) = findBestPivot k
                val () = swapRows (k, pi)
                val () = swapCols (k, pj)
                val () = scaleRow (k, Array.sub (Array.sub (cMat, k), k))
                val () = Array.update (Array.sub (cMat, k), k, oneA)
                fun clearCross (iter : int) : unit =
                  if rowColClean k then ()
                  else if iter > 500 then
                    MathError.raiseError (MathError.Budget, "ModDed.pseudoSnf",
                      "diagonalization exceeded iteration budget")
                  else
                    let
                      fun doRows i =
                        if i >= r then ()
                        else (elimRowAtCol (k, i, k); doRows (i + 1))
                      fun doCols j =
                        if j >= m then ()
                        else (elimColAtRow (k, j, k); doCols (j + 1))
                    in
                      doRows (k + 1);
                      doCols (k + 1);
                      clearCross (iter + 1)
                    end
                val () = clearCross 0
              in
                diagLoop (k + 1)
              end

          val () = diagLoop 0

          (* Stage 2: Enforce ascending divisibility Q_0 | Q_1 | ... | Q_{r-1} *)
          fun enforcePair (i : int, j : int) : unit =
            let
              val qi = idealDiv (Array.sub (aIdl, i), Array.sub (bIdl, i))
              val qj = idealDiv (Array.sub (aIdl, j), Array.sub (bIdl, j))
            in
              if idealDivides (dom, qi, qj) then ()
              else if idealDivides (dom, qj, qi) then
                (swapRows (i, j); swapCols (i, j))
              else
                let
                  val ratio = idealDiv (Array.sub (bIdl, j), Array.sub (bIdl, i))
                  val qProd = idealMul (qi, qj)
                  val alpha = #idealCoprime dom (ratio, qProd)
                  (* Basis change: V'[j] = alpha * V[i] + V[j], C'[j, i] = -alpha *)
                  val vi = Array.sub (vBas, i)
                  val vj = Array.sub (vBas, j)
                  fun updV d =
                    if d >= deg then ()
                    else (Array.update (vj, d, addA (Array.sub (vj, d), mulA (alpha, Array.sub (vi, d))));
                          updV (d + 1))
                  val () = updV 0
                  val () = Array.update (Array.sub (cMat, j), i, negA alpha)
                  val () = elimRowAtCol (i, j, i)
                  val () = elimColAtRow (i, j, i)
                  (* Re-normalize diagonal entries to 1 *)
                  val () = scaleRow (i, Array.sub (Array.sub (cMat, i), i))
                  val () = Array.update (Array.sub (cMat, i), i, oneA)
                  val () = scaleRow (j, Array.sub (Array.sub (cMat, j), j))
                  val () = Array.update (Array.sub (cMat, j), j, oneA)
                in
                  ()
                end
            end

          fun sortDivChain (i : int) : unit =
            if i >= r - 1 then ()
            else
              let
                fun inner j =
                  if j >= r then ()
                  else (enforcePair (i, j); inner (j + 1))
              in
                inner (i + 1);
                sortDivChain (i + 1)
              end

          val () = sortDivChain 0

          val allDivs = List.tabulate (r, fn i =>
            idealDiv (Array.sub (aIdl, i), Array.sub (bIdl, i)))
          val invFacs = List.filter (fn q => not (idealEqual (q, idealOne))) allDivs
          val freeIdls = List.tabulate (m - r, fn k => Array.sub (bIdl, r + k))
          val basisRowsOut = Vector.tabulate (m, fn j =>
            let val v = Array.sub (vBas, j) in
              Vector.tabulate (deg, fn d => Array.sub (v, d))
            end)
          val basisIdlsOut = Vector.tabulate (m, fn j => Array.sub (bIdl, j))
          val torsMultsOut = Vector.tabulate (m, fn j =>
            if j < r then SOME (List.nth (allDivs, j)) else NONE)
        in
          {
            invariantFactors = invFacs,
            allDivisors = allDivs,
            freeIdeals = freeIdls,
            basisRows = basisRowsOut,
            basisIdeals = basisIdlsOut,
            torsionMultipliers = torsMultsOut
          }
        end
    end

  (* ---- Module constructors and inspection ---- *)

  fun free (dom : ('a, 'i) domain, n : int) : ('a, 'i) t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "ModDed.free", "module rank must be >= 0")
    else
      let
        val rctx = #ring (#field dom)
        val rows = Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j => if i = j then #one rctx else #zero rctx))
        val idls = Vector.tabulate (n, fn _ => #idealOne dom)
      in
        {dom = dom, deg = n, genPm = {rows = rows, ideals = idls}, relPm = emptyPseudoMat ()}
      end

  fun fromPseudoMat (dom : ('a, 'i) domain, pm : ('a, 'i) pseudo_mat) : ('a, 'i) t =
    let
      val (_, n) = validatePseudoMat ("ModDed.fromPseudoMat", pm)
      val h = pseudoHnf (dom, pm)
    in
      {dom = dom, deg = n, genPm = h, relPm = emptyPseudoMat ()}
    end

  fun fromQuotient (dom : ('a, 'i) domain, ambient : ('a, 'i) pseudo_mat,
                    rels : ('a, 'i) pseudo_mat) : ('a, 'i) t =
    let
      val (rA, nA) = validatePseudoMat ("ModDed.fromQuotient", ambient)
      val (rR, nR) = validatePseudoMat ("ModDed.fromQuotient", rels)
      val deg = if rA > 0 then nA else nR
      val () =
        if rA > 0 andalso rR > 0 andalso nA <> nR then
          MathError.raiseError (MathError.DimensionMismatch, "ModDed.fromQuotient",
            "ambient and relation pseudomatrix dimensions differ")
        else ()
      val genH = pseudoHnf (dom, ambient)
      val relH = pseudoHnf (dom, rels)
      val () =
        if not (pseudoMatSubset (dom, deg, relH, genH)) then
          MathError.raiseError (MathError.Domain, "ModDed.fromQuotient",
            "relation submodule is not contained in ambient module")
        else ()
    in
      {dom = dom, deg = deg, genPm = genH, relPm = relH}
    end

  fun domainOf (m : ('a, 'i) t) : ('a, 'i) domain = #dom m
  fun degree (m : ('a, 'i) t) : int = #deg m
  fun generatorPseudoMat (m : ('a, 'i) t) : ('a, 'i) pseudo_mat = #genPm m
  fun relationPseudoMat (m : ('a, 'i) t) : ('a, 'i) pseudo_mat = #relPm m

  fun snf (m : ('a, 'i) t) : ('a, 'i) snf_result =
    pseudoSnf (#dom m, #genPm m, #relPm m)

  fun invariantFactors (m : ('a, 'i) t) : 'i list =
    #invariantFactors (snf m)

  fun elementaryDivisors (m : ('a, 'i) t) : ('i * int) list =
    let
      val factorFn = #idealFactor (#dedekind (#dom m))
    in
      List.concat (List.map factorFn (invariantFactors m))
    end

  fun steinitzClass (m : ('a, 'i) t) : 'i =
    let
      val dom = #dom m
      val freeIdls = #freeIdeals (snf m)
    in
      List.foldl (fn (idl, acc) => #idealMul (#dedekind dom) (acc, idl)) (#idealOne dom) freeIdls
    end

  fun rank (m : ('a, 'i) t) : int =
    Vector.length (#rows (#genPm m)) - Vector.length (#rows (#relPm m))

  fun isFree (m : ('a, 'i) t) : bool =
    let
      val s = snf m
    in
      List.null (#invariantFactors s) andalso
      (List.null (#freeIdeals s) orelse
       Option.isSome (#isPrincipal (#dedekind (#dom m)) (steinitzClass m)))
    end

  fun isZero (m : ('a, 'i) t) : bool =
    rank m = 0 andalso List.null (invariantFactors m)

  fun equal (m1 : ('a, 'i) t, m2 : ('a, 'i) t) : bool =
    #deg m1 = #deg m2 andalso
    pseudoMatEqual (#dom m1, #deg m1, #genPm m1, #genPm m2) andalso
    pseudoMatEqual (#dom m1, #deg m1, #relPm m1, #relPm m2)

  fun member (m : ('a, 'i) t, v : 'a vector) : bool =
    memberInRowHnf (#dom m, #deg m, #genPm m, v)

  fun equalElem (m : ('a, 'i) t, u : 'a vector, v : 'a vector) : bool =
    member (m, u) andalso member (m, v) andalso
    let
      val subA = #sub (#ring (#field (#dom m)))
      val diff = Vector.tabulate (#deg m, fn i => subA (Vector.sub (u, i), Vector.sub (v, i)))
    in
      memberInRowHnf (#dom m, #deg m, #relPm m, diff)
    end

  (* ---- Submodules, sums, intersections, and quotients ---- *)

  fun stackPseudoMats (p1 : ('a, 'i) pseudo_mat, p2 : ('a, 'i) pseudo_mat) : ('a, 'i) pseudo_mat =
    {
      rows = Vector.concat [#rows p1, #rows p2],
      ideals = Vector.concat [#ideals p1, #ideals p2]
    }

  fun submodule (m : ('a, 'i) t, pm : ('a, 'i) pseudo_mat) : ('a, 'i) t =
    let
      val dom = #dom m
      val deg = #deg m
      val _ = validatePseudoMatWithDeg ("ModDed.submodule", deg, pm)
      val () =
        if not (pseudoMatSubset (dom, deg, pm, #genPm m)) then
          MathError.raiseError (MathError.Domain, "ModDed.submodule",
            "submodule generators lie outside ambient module")
        else ()
      val genH = pseudoHnf (dom, stackPseudoMats (pm, #relPm m))
    in
      {dom = dom, deg = deg, genPm = genH, relPm = #relPm m}
    end

  fun isSubmodule (sub : ('a, 'i) t, m : ('a, 'i) t) : bool =
    #deg sub = #deg m andalso
    pseudoMatEqual (#dom m, #deg m, #relPm sub, #relPm m) andalso
    pseudoMatSubset (#dom m, #deg m, #genPm sub, #genPm m)

  fun sum (m1 : ('a, 'i) t, m2 : ('a, 'i) t) : ('a, 'i) t =
    let
      val dom = #dom m1
      val deg = #deg m1
      val () =
        if deg <> #deg m2 then
          MathError.raiseError (MathError.DimensionMismatch, "ModDed.sum",
            "module ambient dimensions differ")
        else if not (pseudoMatEqual (dom, deg, #relPm m1, #relPm m2)) then
          MathError.raiseError (MathError.Domain, "ModDed.sum",
            "modules do not share a common relation lattice")
        else ()
      val genH = pseudoHnf (dom, stackPseudoMats (#genPm m1, #genPm m2))
    in
      {dom = dom, deg = deg, genPm = genH, relPm = #relPm m1}
    end

  fun intersectPseudoMats (dom : ('a, 'i) domain, deg : int,
                           p1 : ('a, 'i) pseudo_mat, p2 : ('a, 'i) pseudo_mat)
        : ('a, 'i) pseudo_mat =
    let
      val r1 = Vector.length (#rows p1)
      val r2 = Vector.length (#rows p2)
      val zeroA = #zero (#ring (#field dom))
      val isZeroA = #isZero (#ring (#field dom))
    in
      if r1 = 0 orelse r2 = 0 orelse deg = 0 then emptyPseudoMat ()
      else
        let
          (* Block pseudomatrix [U, U; V, 0] of width 2*deg *)
          val topRows = Vector.tabulate (r1, fn i =>
            let val u = Vector.sub (#rows p1, i) in
              Vector.tabulate (2 * deg, fn j =>
                if j < deg then Vector.sub (u, j) else Vector.sub (u, j - deg))
            end)
          val botRows = Vector.tabulate (r2, fn i =>
            let val v = Vector.sub (#rows p2, i) in
              Vector.tabulate (2 * deg, fn j =>
                if j < deg then Vector.sub (v, j) else zeroA)
            end)
          val blkPm = {
            rows = Vector.concat [topRows, botRows],
            ideals = Vector.concat [#ideals p1, #ideals p2]
          }
          val hBlk = pseudoHnf (dom, blkPm)
          val rk = Vector.length (#rows hBlk)
          fun collect (i, rsAcc, idAcc) =
            if i >= rk then
              {rows = Vector.fromList (List.rev rsAcc), ideals = Vector.fromList (List.rev idAcc)}
            else
              let
                val rw = Vector.sub (#rows hBlk, i)
                fun firstHalfZero j =
                  if j >= deg then true
                  else if isZeroA (Vector.sub (rw, j)) then firstHalfZero (j + 1)
                  else false
              in
                if firstHalfZero 0 then
                  let
                    val slice = Vector.tabulate (deg, fn j => Vector.sub (rw, deg + j))
                  in
                    collect (i + 1, slice :: rsAcc, Vector.sub (#ideals hBlk, i) :: idAcc)
                  end
                else collect (i + 1, rsAcc, idAcc)
              end
        in
          pseudoHnf (dom, collect (0, [], []))
        end
    end

  fun intersect (m1 : ('a, 'i) t, m2 : ('a, 'i) t) : ('a, 'i) t =
    let
      val dom = #dom m1
      val deg = #deg m1
      val () =
        if deg <> #deg m2 then
          MathError.raiseError (MathError.DimensionMismatch, "ModDed.intersect",
            "module ambient dimensions differ")
        else if not (pseudoMatEqual (dom, deg, #relPm m1, #relPm m2)) then
          MathError.raiseError (MathError.Domain, "ModDed.intersect",
            "modules do not share a common relation lattice")
        else ()
      val interGen = intersectPseudoMats (dom, deg, #genPm m1, #genPm m2)
      val genH = pseudoHnf (dom, stackPseudoMats (interGen, #relPm m1))
    in
      {dom = dom, deg = deg, genPm = genH, relPm = #relPm m1}
    end

  fun quotient (m : ('a, 'i) t, sub : ('a, 'i) t) : {quot : ('a, 'i) t, projection : ('a, 'i) mod_hom} =
    let
      val () =
        if not (isSubmodule (sub, m)) then
          MathError.raiseError (MathError.Domain, "ModDed.quotient",
            "second argument is not a submodule of the first")
        else ()
      val qMod = {dom = #dom m, deg = #deg m, genPm = #genPm m, relPm = #genPm sub}
      val proj = {src = m, dst = qMod, applyFn = fn v => v}
    in
      {quot = qMod, projection = proj}
    end

  (* ---- Module homomorphisms, kernel, image, and Hom_R(M_1, M_2) ---- *)

  fun vecMatMul (dom : ('a, 'i) domain, v : 'a vector, mat : 'a vector vector, outDeg : int)
        : 'a vector =
    let
      val rctx = #ring (#field dom)
      val addA = #add rctx
      val mulA = #mul rctx
      val zeroA = #zero rctx
      val inDeg = Vector.length v
    in
      Vector.tabulate (outDeg, fn j =>
        let
          fun go (i, acc) =
            if i >= inDeg then acc
            else go (i + 1, addA (acc, mulA (Vector.sub (v, i), Vector.sub (Vector.sub (mat, i), j))))
        in
          go (0, zeroA)
        end)
    end

  fun homFromMatrix (src : ('a, 'i) t, dst : ('a, 'i) t, mat : 'a vector vector) : ('a, 'i) mod_hom =
    let
      val dom = #dom src
      val n1 = #deg src
      val n2 = #deg dst
      val () =
        if Vector.length mat <> n1 then
          MathError.raiseError (MathError.DimensionMismatch, "ModDed.homFromMatrix",
            "matrix row count does not match source module ambient degree")
        else ()
      val () = Vector.app (fn row =>
        if Vector.length row <> n2 then
          MathError.raiseError (MathError.DimensionMismatch, "ModDed.homFromMatrix",
            "matrix column count does not match target module ambient degree")
        else ()) mat
      fun mapPm (pm : ('a, 'i) pseudo_mat) : ('a, 'i) pseudo_mat =
        {
          rows = Vector.map (fn rw => vecMatMul (dom, rw, mat, n2)) (#rows pm),
          ideals = #ideals pm
        }
      val () =
        if not (pseudoMatSubset (dom, n2, mapPm (#genPm src), #genPm dst)) then
          MathError.raiseError (MathError.Domain, "ModDed.homFromMatrix",
            "matrix does not map source generators into codomain")
        else if not (pseudoMatSubset (dom, n2, mapPm (#relPm src), #relPm dst)) then
          MathError.raiseError (MathError.Domain, "ModDed.homFromMatrix",
            "matrix does not preserve source relations")
        else ()
    in
      {src = src, dst = dst, applyFn = fn v => vecMatMul (dom, v, mat, n2)}
    end

  fun applyHom (h : ('a, 'i) mod_hom, v : 'a vector) : 'a vector =
    if not (member (#src h, v)) then
      MathError.raiseError (MathError.Domain, "ModDed.applyHom",
        "vector does not belong to homomorphism domain")
    else #applyFn h v

  fun composeHom (h1 : ('a, 'i) mod_hom, h2 : ('a, 'i) mod_hom) : ('a, 'i) mod_hom =
    if not (equal (#dst h1, #src h2)) then
      MathError.raiseError (MathError.Domain, "ModDed.composeHom",
        "codomain of first homomorphism does not match domain of second")
    else
      {src = #src h1, dst = #dst h2, applyFn = fn v => #applyFn h2 (#applyFn h1 v)}

  fun toMathHom (h : ('a, 'i) mod_hom) : ('a vector, 'a vector) MathMap.hom =
    let
      val src = #src h
      val dst = #dst h
      val domName = "ModDed(deg=" ^ Int.toString (#deg src) ^ ")"
      val codName = "ModDed(deg=" ^ Int.toString (#deg dst) ^ ")"
    in
      MathMap.makeHom {
        kind = MathMap.ModuleHom,
        map = MathMap.partialMap {
          domainName = domName,
          codomainName = codName,
          applyOpt = fn v => if member (src, v) then SOME (#applyFn h v) else NONE,
          preimageOpt = NONE
        },
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = NONE
      }
    end

  fun image (h : ('a, 'i) mod_hom) : ('a, 'i) t =
    let
      val src = #src h
      val dst = #dst h
      val imgPm = {
        rows = Vector.map (#applyFn h) (#rows (#genPm src)),
        ideals = #ideals (#genPm src)
      }
    in
      submodule (dst, imgPm)
    end

  fun kernel (h : ('a, 'i) mod_hom) : ('a, 'i) t =
    (* ker(h) = {v in S_1 : h(v) in Q_2} via block pseudomatrix row HNF [h(S_1), S_1; Q_2, 0] *)
    let
      val src = #src h
      val dst = #dst h
      val dom = #dom src
      val n1 = #deg src
      val n2 = #deg dst
      val zeroA = #zero (#ring (#field dom))
      val isZeroA = #isZero (#ring (#field dom))
      val s1 = #genPm src
      val q2 = #relPm dst
      val r1 = Vector.length (#rows s1)
      val r2 = Vector.length (#rows q2)
      val topRows = Vector.tabulate (r1, fn i =>
        let
          val u = Vector.sub (#rows s1, i)
          val hu = #applyFn h u
        in
          Vector.tabulate (n2 + n1, fn j =>
            if j < n2 then Vector.sub (hu, j) else Vector.sub (u, j - n2))
        end)
      val botRows = Vector.tabulate (r2, fn i =>
        let val q = Vector.sub (#rows q2, i) in
          Vector.tabulate (n2 + n1, fn j =>
            if j < n2 then Vector.sub (q, j) else zeroA)
        end)
      val blk = {
        rows = Vector.concat [topRows, botRows],
        ideals = Vector.concat [#ideals s1, #ideals q2]
      }
      val hBlk = pseudoHnf (dom, blk)
      val rk = Vector.length (#rows hBlk)
      fun collect (i, rsAcc, idAcc) =
        if i >= rk then
          {rows = Vector.fromList (List.rev rsAcc), ideals = Vector.fromList (List.rev idAcc)}
        else
          let
            val rw = Vector.sub (#rows hBlk, i)
            fun imgZero j =
              if j >= n2 then true
              else if isZeroA (Vector.sub (rw, j)) then imgZero (j + 1)
              else false
          in
            if imgZero 0 then
              collect (i + 1,
                Vector.tabulate (n1, fn j => Vector.sub (rw, n2 + j)) :: rsAcc,
                Vector.sub (#ideals hBlk, i) :: idAcc)
            else collect (i + 1, rsAcc, idAcc)
          end
      val kerPm = collect (0, [], [])
    in
      submodule (src, kerPm)
    end

  fun homSpace (m1 : ('a, 'i) t, m2 : ('a, 'i) t) : ('a, 'i) hom_module =
    let
      val dom = #dom m1
      val fctx = #field dom
      val rctx = #ring fctx
      val dctx = #dedekind dom
      val addA = #add rctx
      val mulA = #mul rctx
      val zeroA = #zero rctx
      val oneA = #one rctx
      val idealAdd = #idealAdd dctx
      val idealMul = #idealMul dctx
      val idealDiv = #idealDiv dom
      val idealInv = #idealInv dom
      val idealEqual = #idealEqual dom
      val idealOne = #idealOne dom

      val s1 = snf m1
      val s2 = snf m2
      val k1 = Vector.length (#basisRows s1)
      val k2 = Vector.length (#basisRows s2)
      val n1 = #deg m1
      val n2 = #deg m2

      (* Active (non-trivial) summand indices in m1 and m2 *)
      fun isActive (s : ('a, 'i) snf_result, idx : int) : bool =
        case Vector.sub (#torsionMultipliers s, idx) of
          NONE => true
        | SOME d => not (idealEqual (d, idealOne))
      val act1 = List.filter (fn j => isActive (s1, j)) (List.tabulate (k1, fn j => j))
      val act2 = List.filter (fn k => isActive (s2, k)) (List.tabulate (k2, fn k => k))

      (* Build list of nonzero Hom summands: (j, k, genIdeal, relIdealOpt) *)
      val pairs : (int * int * 'i * 'i option) list =
        List.concat (List.map (fn j =>
          let
            val b1 = Vector.sub (#basisIdeals s1, j)
            val b1Inv = idealInv b1
            val t1Opt = Vector.sub (#torsionMultipliers s1, j)
          in
            List.mapPartial (fn k =>
              let
                val b2 = Vector.sub (#basisIdeals s2, k)
                val b1InvB2 = idealMul (b1Inv, b2)
                val t2Opt = Vector.sub (#torsionMultipliers s2, k)
              in
                case (t1Opt, t2Opt) of
                  (NONE, NONE) => SOME (j, k, b1InvB2, NONE)
                | (NONE, SOME d2) => SOME (j, k, b1InvB2, SOME (idealMul (d2, b1InvB2)))
                | (SOME _, NONE) => NONE
                | (SOME d1, SOME d2) =>
                    let
                      val dSum = idealAdd (d1, d2)
                      val genIdl = idealDiv (idealMul (b1InvB2, d2), dSum)
                      val relIdl = idealMul (d2, b1InvB2)
                    in
                      if idealEqual (genIdl, relIdl) then NONE
                      else SOME (j, k, genIdl, SOME relIdl)
                    end
              end) act2
          end) act1)

      val numPairs = List.length pairs
      val pairVec = Vector.fromList pairs

      (* Build Dedekind module Hom_R(M_1, M_2) in K^numPairs *)
      fun unitVec (len : int, idx : int) : 'a vector =
        Vector.tabulate (len, fn i => if i = idx then oneA else zeroA)

      val homGenPm : ('a, 'i) pseudo_mat = {
        rows = Vector.tabulate (numPairs, fn p => unitVec (numPairs, p)),
        ideals = Vector.tabulate (numPairs, fn p => #3 (Vector.sub (pairVec, p)))
      }
      val relEntries =
        let
          fun collect (p, rsAcc, idAcc) =
            if p >= numPairs then
              {rows = Vector.fromList (List.rev rsAcc), ideals = Vector.fromList (List.rev idAcc)}
            else
              case #4 (Vector.sub (pairVec, p)) of
                NONE => collect (p + 1, rsAcc, idAcc)
              | SOME rIdl => collect (p + 1, unitVec (numPairs, p) :: rsAcc, rIdl :: idAcc)
        in
          collect (0, [], [])
        end
      val homMod =
        if numPairs = 0 then free (dom, 0)
        else fromQuotient (dom, homGenPm, relEntries)

      (* Express any v in S_1 in the Smith basis #basisRows s1 via MatCtx.inverseImage *)
      val s1BasisMat = #basisRows s1
      fun coordsInSnf1 (v : 'a vector) : 'a vector =
        if k1 = 0 then Vector.fromList []
        else
          case MatCtx.inverseImage fctx (s1BasisMat, Vector.fromList [v]) of
            SOME sol => Vector.sub (sol, 0)
          | NONE => MathError.raiseError (MathError.Domain, "ModDed.homSpace.toHom",
                      "element lies outside source module span")

      fun toHomFn (cVec : 'a vector) : ('a, 'i) mod_hom =
        let
          val () =
            if not (member (homMod, cVec)) then
              MathError.raiseError (MathError.Domain, "ModDed.homSpace.toHom",
                "coordinate vector does not belong to Hom module")
            else ()
          fun applyFn (v : 'a vector) : 'a vector =
            let
              val aCoords = coordsInSnf1 v
              val accArr = Array.array (n2, zeroA)
              fun addPair p =
                if p >= numPairs then ()
                else
                  let
                    val (j, k, _, _) = Vector.sub (pairVec, p)
                    val coeff = mulA (Vector.sub (cVec, p), Vector.sub (aCoords, j))
                    val targetRow = Vector.sub (#basisRows s2, k)
                    fun upd d =
                      if d >= n2 then ()
                      else
                        (Array.update (accArr, d, addA (Array.sub (accArr, d),
                           mulA (coeff, Vector.sub (targetRow, d))));
                         upd (d + 1))
                  in
                    if #isZero rctx coeff then () else upd 0;
                    addPair (p + 1)
                  end
              val () = addPair 0
            in
              Vector.tabulate (n2, fn d => Array.sub (accArr, d))
            end
        in
          {src = m1, dst = m2, applyFn = applyFn}
        end

      (* Generate concrete homomorphisms spanning each pair ideal *)
      val basisHoms =
        List.tabulate (numPairs, fn p =>
          let
            val (_, _, genIdl, _) = Vector.sub (pairVec, p)
            (* beta * genIdl^-1 <= R => beta in genIdl *)
            val elemInGen = #idealCoprime dom (idealInv genIdl, idealOne)
            val cVec = Vector.tabulate (numPairs, fn i => if i = p then elemInGen else zeroA)
          in
            toHomFn cVec
          end)
    in
      {
        domain = m1,
        codomain = m2,
        module = homMod,
        toHom = toHomFn,
        basisHoms = basisHoms
      }
    end
end
