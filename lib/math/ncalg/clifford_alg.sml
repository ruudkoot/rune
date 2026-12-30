(* Clifford algebras `Cl(V, Q)` (`H97`) over arbitrary runtime fields
   `'k RingCtx.field_ctx`, including full characteristic-2 quadratic form
   support (`v^2 = Q(v) * 1`, `u*v + v*u = B_Q(u, v) * 1`).

   Implements: CLIFFORD_ALG *)
structure CliffordAlg :> CLIFFORD_ALG =
struct
  structure E = MathError
  structure RC = RingCtx

  structure IMap = IntMap

  (* ---- Public types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  type 'k t = {
    ctx : 'k RC.field_ctx,
    n : int,
    dim : int,
    qMat : 'k MatCtx.mat,    (* Canonical upper-triangular quadratic form matrix A *)
    bMat : 'k MatCtx.mat     (* Symmetric polar bilinear matrix B = A + A^T *)
  }

  type 'k elt = 'k vector

  datatype parity = Even | Odd

  type 'k spinor_rep = {
    repDim : int,
    field : 'k RC.field_ctx,
    genImages : 'k MatCtx.mat vector,
    eval : 'k elt -> 'k MatCtx.mat,
    isFaithful : bool
  }

  (* ---- Bitmask and matrix helpers ---- *)

  fun pow2 (n : int) : int =
    let
      fun go (k, acc) = if k <= 0 then acc else go (k - 1, acc * 2)
    in
      go (n, 1)
    end

  fun bitAt (i : int) : word = Word.<< (0w1, Word.fromInt i)

  fun hasBit (mask : int, i : int) : bool =
    Word.andb (Word.fromInt mask, bitAt i) <> 0w0

  fun popcount (mask : int) : int =
    let
      fun go (w, acc) =
        if w = 0w0 then acc
        else go (Word.andb (w, Word.- (w, 0w1)), acc + 1)
    in
      go (Word.fromInt mask, 0)
    end

  fun highestBitAbove (mask : int, j : int, n : int) : int option =
    let
      fun loop r =
        if r <= j then NONE
        else if hasBit (mask, r) then SOME r
        else loop (r - 1)
    in
      loop (n - 1)
    end

  fun isChar2 (ctx : 'k RC.field_ctx) : bool =
    let val r = #ring ctx
    in #isZero r (#add r (#one r, #one r)) end

  fun canonicalUpperTri (ctx : 'k RC.field_ctx, mat : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val zeroK = #zero r
      val addK = #add r
      val n = Vector.length mat
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if i = j then Vector.sub (Vector.sub (mat, i), i)
          else if i < j then
            addK (Vector.sub (Vector.sub (mat, i), j), Vector.sub (Vector.sub (mat, j), i))
          else zeroK))
    end

  fun bilinearFromQuad (ctx : 'k RC.field_ctx, qMat : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val addK = #add r
      val n = Vector.length qMat
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          addK (Vector.sub (Vector.sub (qMat, i), j), Vector.sub (Vector.sub (qMat, j), i))))
    end

  (* ---- Construction and inspection ---- *)

  fun fromQuadMatrix (bdg : budget) (ctx : 'k RC.field_ctx, qMat : 'k MatCtx.mat) : 'k t =
    let
      val n = Vector.length qMat
      val () =
        Vector.app (fn row =>
          if Vector.length row <> n then
            E.raiseError (E.DimensionMismatch, "CliffordAlg.fromQuadMatrix", "quadratic matrix must be square")
          else ()) qMat
      val () =
        if n > #maxCliffordDim bdg then
          E.raiseError (E.Budget, "CliffordAlg.fromQuadMatrix",
            "vector dimension " ^ Int.toString n ^ " exceeds maxCliffordDim ("
            ^ Int.toString (#maxCliffordDim bdg) ^ ")")
        else ()
      val qUpper = canonicalUpperTri (ctx, qMat)
      val bMat = bilinearFromQuad (ctx, qUpper)
    in
      {ctx = ctx, n = n, dim = pow2 n, qMat = qUpper, bMat = bMat}
    end

  fun fromDiagonal (bdg : budget) (ctx : 'k RC.field_ctx, diag : 'k vector) : 'k t =
    let
      val n = Vector.length diag
      val zeroK = #zero (#ring ctx)
      val () =
        if n > #maxCliffordDim bdg then
          E.raiseError (E.Budget, "CliffordAlg.fromDiagonal",
            "vector dimension " ^ Int.toString n ^ " exceeds maxCliffordDim ("
            ^ Int.toString (#maxCliffordDim bdg) ^ ")")
        else ()
      val qMat =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j => if i = j then Vector.sub (diag, i) else zeroK))
    in
      fromQuadMatrix bdg (ctx, qMat)
    end

  fun fromPolarSpace (bdg : budget) (space : 'k PolarSpace.t) : 'k t =
    let
      val ctx = PolarSpace.field space
      val n = PolarSpace.dimension space
      val () =
        if n > #maxCliffordDim bdg then
          E.raiseError (E.Budget, "CliffordAlg.fromPolarSpace",
            "polar space dimension " ^ Int.toString n ^ " exceeds maxCliffordDim")
        else ()
    in
      case PolarSpace.kind space of
        PolarSpace.OrthogonalQuad =>
          fromQuadMatrix bdg (ctx, PolarSpace.quadMatrix space)
      | PolarSpace.OrthogonalSym =>
          if isChar2 ctx then
            E.raiseError (E.Domain, "CliffordAlg.fromPolarSpace",
              "symmetric bilinear form in characteristic 2 does not determine a quadratic form; use OrthogonalQuad")
          else
            let
              val r = #ring ctx
              val two = #add r (#one r, #one r)
              val half = #inv ctx two
              val b = PolarSpace.gramMatrix space
              val qMat = Vector.map (fn row => Vector.map (fn x => #mul r (half, x)) row) b
            in
              fromQuadMatrix bdg (ctx, qMat)
            end
      | _ =>
          E.raiseError (E.Domain, "CliffordAlg.fromPolarSpace",
            "Clifford algebra requires an orthogonal polar space")
    end

  fun field (cl : 'k t) : 'k RC.field_ctx = #ctx cl
  fun vectorDim (cl : 'k t) : int = #n cl
  fun dim (cl : 'k t) : int = #dim cl
  fun quadMatrix (cl : 'k t) : 'k MatCtx.mat = #qMat cl
  fun bilinearMatrix (cl : 'k t) : 'k MatCtx.mat = #bMat cl

  fun zero (cl : 'k t) : 'k elt =
    Vector.tabulate (#dim cl, fn _ => #zero (#ring (#ctx cl)))

  fun fromScalar (cl : 'k t, c : 'k) : 'k elt =
    let val zeroK = #zero (#ring (#ctx cl))
    in Vector.tabulate (#dim cl, fn i => if i = 0 then c else zeroK) end

  fun one (cl : 'k t) : 'k elt = fromScalar (cl, #one (#ring (#ctx cl)))

  fun fromVector (cl : 'k t, v : 'k vector) : 'k elt =
    let
      val n = #n cl
      val zeroK = #zero (#ring (#ctx cl))
      val () =
        if Vector.length v <> n then
          E.raiseError (E.DimensionMismatch, "CliffordAlg.fromVector", "vector length mismatch")
        else ()
      val mp =
        Vector.foldli (fn (i, c, acc) => IMap.insert (acc, Word.toInt (bitAt i), c)) IMap.empty v
    in
      Vector.tabulate (#dim cl, fn m => Option.getOpt (IMap.find (mp, m), zeroK))
    end

  fun basisElt (cl : 'k t, mask : int) : 'k elt =
    if mask < 0 orelse mask >= #dim cl then
      E.raiseError (E.Domain, "CliffordAlg.basisElt", "bitmask out of range")
    else
      let val r = #ring (#ctx cl)
      in Vector.tabulate (#dim cl, fn i => if i = mask then #one r else #zero r) end

  fun fromBitmaskTerms (cl : 'k t, terms : (int * 'k) list) : 'k elt =
    let
      val d = #dim cl
      val r = #ring (#ctx cl)
      val zeroK = #zero r
      val addK = #add r
      val mp =
        List.foldl (fn ((m, c), acc) =>
          if m < 0 orelse m >= d then
            E.raiseError (E.Domain, "CliffordAlg.fromBitmaskTerms", "bitmask out of range")
          else
            let val prev = Option.getOpt (IMap.find (acc, m), zeroK)
            in IMap.insert (acc, m, addK (prev, c)) end) IMap.empty terms
    in
      Vector.tabulate (d, fn i => Option.getOpt (IMap.find (mp, i), zeroK))
    end

  fun fromCoords (cl : 'k t, cs : 'k vector) : 'k elt =
    if Vector.length cs <> #dim cl then
      E.raiseError (E.DimensionMismatch, "CliffordAlg.fromCoords", "coordinate length mismatch")
    else cs

  fun toCoords (_ : 'k t, x : 'k elt) : 'k vector = x

  fun isZero (cl : 'k t, x : 'k elt) : bool =
    let val isZeroK = #isZero (#ring (#ctx cl))
    in Vector.all isZeroK x end

  fun equal (cl : 'k t, x : 'k elt, y : 'k elt) : bool =
    let
      val eqK = #equal (#ring (#ctx cl))
      val d = #dim cl
      fun go i =
        if i >= d then true
        else eqK (Vector.sub (x, i), Vector.sub (y, i)) andalso go (i + 1)
    in
      Vector.length x = d andalso Vector.length y = d andalso go 0
    end

  fun bladeToString (n : int, mask : int) : string =
    if mask = 0 then "1"
    else
      let
        fun collect (i, acc) =
          if i >= n then List.rev acc
          else if hasBit (mask, i) then collect (i + 1, ("e" ^ Int.toString i) :: acc)
          else collect (i + 1, acc)
      in
        String.concatWith "*" (collect (0, []))
      end

  fun toString (cl : 'k t, x : 'k elt) : string =
    let
      val r = #ring (#ctx cl)
      val isZeroK = #isZero r
      val eqK = #equal r
      val oneK = #one r
      val negOneK = #neg r oneK
      val toStrK = #toString r
      val n = #n cl
      val terms =
        Vector.foldli (fn (m, c, acc) =>
          if isZeroK c then acc
          else
            let
              val s =
                if m = 0 then toStrK c
                else if eqK (c, oneK) then bladeToString (n, m)
                else if eqK (c, negOneK) then "-" ^ bladeToString (n, m)
                else toStrK c ^ "*" ^ bladeToString (n, m)
            in
              s :: acc
            end) [] x
    in
      case List.rev terms of
        [] => "0"
      | ts => String.concatWith " + " ts
    end

  (* ---- Arithmetic (exact Chevalley blade product for arbitrary Q including char 2) ---- *)

  fun add (cl : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    let val addK = #add (#ring (#ctx cl))
    in Vector.tabulate (#dim cl, fn i => addK (Vector.sub (x, i), Vector.sub (y, i))) end

  fun sub (cl : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    let val subK = #sub (#ring (#ctx cl))
    in Vector.tabulate (#dim cl, fn i => subK (Vector.sub (x, i), Vector.sub (y, i))) end

  fun neg (cl : 'k t, x : 'k elt) : 'k elt =
    let val negK = #neg (#ring (#ctx cl))
    in Vector.map negK x end

  fun scale (cl : 'k t, c : 'k, x : 'k elt) : 'k elt =
    let val mulK = #mul (#ring (#ctx cl))
    in Vector.map (fn a => mulK (c, a)) x end

  fun addSparse (r : 'k RC.ring_ctx, mp : 'k IMap.map, m : int, c : 'k) : 'k IMap.map =
    if #isZero r c then mp
    else
      case IMap.find (mp, m) of
        NONE => IMap.insert (mp, m, c)
      | SOME prev =>
          let val s = #add r (prev, c)
          in if #isZero r s then IMap.remove (mp, m) else IMap.insert (mp, m, s) end

  (* Right-multiply basis blade `e_mask` by single generator `e_j`:
     Uses `e_r * e_j = A_{j,r} * 1 - e_j * e_r` for `r > j` and `e_j^2 = A_{j,j} * 1`. *)
  fun mulBladeByGen (cl : 'k t, mask : int, j : int) : (int * 'k) list =
    let
      val r = #ring (#ctx cl)
      val oneK = #one r
      val isZeroK = #isZero r
      val negK = #neg r
      val qMat = #qMat cl
      val n = #n cl
      fun go (m : int) : (int * 'k) list =
        case highestBitAbove (m, j, n) of
          NONE =>
            let val bitJ = bitAt j
            in
              if hasBit (m, j) then
                let val qjj = Vector.sub (Vector.sub (qMat, j), j)
                in
                  if isZeroK qjj then []
                  else [(Word.toInt (Word.xorb (Word.fromInt m, bitJ)), qjj)]
                end
              else
                [(Word.toInt (Word.orb (Word.fromInt m, bitJ)), oneK)]
            end
        | SOME hi =>
            let
              val bitHi = bitAt hi
              val mRest = Word.toInt (Word.xorb (Word.fromInt m, bitHi))
              val subTerms = go mRest
              val bjh = Vector.sub (Vector.sub (qMat, j), hi) (* A_{j, hi} = B_Q(e_j, e_hi) *)
              val shifted =
                List.map (fn (tm, tc) =>
                  (Word.toInt (Word.orb (Word.fromInt tm, bitHi)), negK tc)) subTerms
            in
              if isZeroK bjh then shifted
              else (mRest, bjh) :: shifted
            end
    in
      go mask
    end

  fun mulSparseByGen (cl : 'k t, mp : 'k IMap.map, j : int) : 'k IMap.map =
    let
      val r = #ring (#ctx cl)
      val mulK = #mul r
    in
      IMap.foldli (fn (m, c, acc) =>
        List.foldl (fn ((tm, tc), a2) =>
          addSparse (r, a2, tm, mulK (c, tc))) acc (mulBladeByGen (cl, m, j)))
        IMap.empty mp
    end

  fun mulBladeByBlade (cl : 'k t, maskA : int, maskB : int) : 'k IMap.map =
    let
      val n = #n cl
      val oneK = #one (#ring (#ctx cl))
      fun loop (j, acc) =
        if j >= n then acc
        else if hasBit (maskB, j) then loop (j + 1, mulSparseByGen (cl, acc, j))
        else loop (j + 1, acc)
    in
      loop (0, IMap.singleton (maskA, oneK))
    end

  fun mul (cl : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val d = #dim cl
      val r = #ring (#ctx cl)
      val zeroK = #zero r
      val isZeroK = #isZero r
      val mulK = #mul r
      val nzX =
        Vector.foldli (fn (i, c, acc) => if isZeroK c then acc else (i, c) :: acc) [] x
      val nzY =
        Vector.foldli (fn (j, c, acc) => if isZeroK c then acc else (j, c) :: acc) [] y
      val accMap =
        List.foldl (fn ((a, ca), mp) =>
          List.foldl (fn ((b, cb), m2) =>
            let
              val cab = mulK (ca, cb)
              val bladeProd = mulBladeByBlade (cl, a, b)
            in
              IMap.foldli (fn (k, ck, m3) =>
                addSparse (r, m3, k, mulK (cab, ck))) m2 bladeProd
            end) mp nzY) IMap.empty nzX
    in
      Vector.tabulate (d, fn k => Option.getOpt (IMap.find (accMap, k), zeroK))
    end

  fun rightMulMatrix (cl : 'k t, x : 'k elt) : 'k MatCtx.mat =
    Vector.tabulate (#dim cl, fn i => mul (cl, basisElt (cl, i), x))

  fun invOpt (cl : 'k t, x : 'k elt) : 'k elt option =
    let
      val rx = rightMulMatrix (cl, x)
      val rhs = Vector.fromList [one cl]
    in
      case MatCtx.solveOpt (#ctx cl) (rx, rhs) of
        NONE => NONE
      | SOME solMat =>
          let val invX = Vector.sub (solMat, 0)
          in
            if equal (cl, mul (cl, x, invX), one cl) then SOME invX else NONE
          end
    end

  fun pow (cl : 'k t, x : 'k elt, k : IntInf.int) : 'k elt =
    let
      val zeroI = IntInf.fromInt 0
      val twoI = IntInf.fromInt 2
      fun posPow (base, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' = if IntInf.rem (e, twoI) = IntInf.fromInt 1 then mul (cl, acc, base) else acc
            val e' = IntInf.quot (e, twoI)
          in
            if e' = zeroI then acc'
            else posPow (mul (cl, base, base), e', acc')
          end
    in
      if IntInf.< (k, zeroI) then
        case invOpt (cl, x) of
          NONE => E.raiseError (E.DivByZero, "CliffordAlg.pow", "element is not invertible")
        | SOME invX => posPow (invX, IntInf.~ k, one cl)
      else posPow (x, k, one cl)
    end

  (* ---- Z/2-grading and conjugations ---- *)

  fun evenPart (cl : 'k t, x : 'k elt) : 'k elt =
    let val zeroK = #zero (#ring (#ctx cl))
    in Vector.tabulate (#dim cl, fn m => if popcount m mod 2 = 0 then Vector.sub (x, m) else zeroK) end

  fun oddPart (cl : 'k t, x : 'k elt) : 'k elt =
    let val zeroK = #zero (#ring (#ctx cl))
    in Vector.tabulate (#dim cl, fn m => if popcount m mod 2 = 1 then Vector.sub (x, m) else zeroK) end

  fun isEven (cl : 'k t, x : 'k elt) : bool = isZero (cl, oddPart (cl, x))
  fun isOdd (cl : 'k t, x : 'k elt) : bool = isZero (cl, evenPart (cl, x))

  fun parityOpt (cl : 'k t, x : 'k elt) : parity option =
    if isZero (cl, x) then NONE
    else if isEven (cl, x) then SOME Even
    else if isOdd (cl, x) then SOME Odd
    else NONE

  fun gradePart (cl : 'k t, x : 'k elt, k : int) : 'k elt =
    let val zeroK = #zero (#ring (#ctx cl))
    in Vector.tabulate (#dim cl, fn m => if popcount m = k then Vector.sub (x, m) else zeroK) end

  fun mainInvolution (cl : 'k t, x : 'k elt) : 'k elt =
    let val negK = #neg (#ring (#ctx cl))
    in
      Vector.tabulate (#dim cl, fn m =>
        if popcount m mod 2 = 1 then negK (Vector.sub (x, m)) else Vector.sub (x, m))
    end

  (* Exact reversion `beta(e_{i_1} * ... * e_{i_k}) = e_{i_k} * ... * e_{i_1}` valid for
     arbitrary non-diagonal quadratic forms and characteristic 2. *)
  fun reverseBlade (cl : 'k t, mask : int) : 'k IMap.map =
    let
      val n = #n cl
      val oneK = #one (#ring (#ctx cl))
      fun loop (j, acc) =
        if j < 0 then acc
        else if hasBit (mask, j) then loop (j - 1, mulSparseByGen (cl, acc, j))
        else loop (j - 1, acc)
    in
      loop (n - 1, IMap.singleton (0, oneK))
    end

  fun reversion (cl : 'k t, x : 'k elt) : 'k elt =
    let
      val d = #dim cl
      val r = #ring (#ctx cl)
      val zeroK = #zero r
      val isZeroK = #isZero r
      val mulK = #mul r
      val accMap =
        Vector.foldli (fn (m, c, mp) =>
          if isZeroK c then mp
          else
            let val revB = reverseBlade (cl, m)
            in
              IMap.foldli (fn (k, ck, m2) =>
                addSparse (r, m2, k, mulK (c, ck))) mp revB
            end) IMap.empty x
    in
      Vector.tabulate (d, fn k => Option.getOpt (IMap.find (accMap, k), zeroK))
    end

  fun cliffordConjugation (cl : 'k t, x : 'k elt) : 'k elt =
    mainInvolution (cl, reversion (cl, x))

  (* ---- Even subalgebra, center, Lipschitz group, spinor norm, and representations ---- *)

  fun evenSubalgebra (cl : 'k t) : {dim : int, basis : 'k elt vector, mulTables : 'k MatCtx.mat vector} =
    let
      val d = #dim cl
      val evenMasks =
        let
          fun collect (m, acc) =
            if m >= d then Vector.fromList (List.rev acc)
            else if popcount m mod 2 = 0 then collect (m + 1, m :: acc)
            else collect (m + 1, acc)
        in
          collect (0, [])
        end
      val ed = Vector.length evenMasks
      val basis = Vector.map (fn m => basisElt (cl, m)) evenMasks
      val mulTables =
        Vector.tabulate (ed, fn j =>
          let val bj = Vector.sub (basis, j)
          in
            Vector.tabulate (ed, fn i =>
              let val prod = mul (cl, Vector.sub (basis, i), bj)
              in Vector.tabulate (ed, fn k => Vector.sub (prod, Vector.sub (evenMasks, k))) end)
          end)
    in
      {dim = ed, basis = basis, mulTables = mulTables}
    end

  fun center (cl : 'k t) : {dim : int, basis : 'k elt vector, pseudoscalarOpt : 'k elt option} =
    let
      val ctx = #ctx cl
      val r = #ring ctx
      val n = #n cl
      val d = #dim cl
      val isZeroK = #isZero r
    in
      if n = 0 then
        let val e0 = one cl
        in {dim = 1, basis = Vector.fromList [e0], pseudoscalarOpt = SOME e0} end
      else
        let
          (* x in Z(Cl) iff x * e_g - e_g * x = 0 for all g = 0 .. n-1 *)
          val triplets =
            let
              fun loopG (g, acc) =
                if g >= n then acc
                else
                  let
                    val eg = basisElt (cl, Word.toInt (bitAt g))
                    fun loopI (i, a2) =
                      if i >= d then a2
                      else
                        let
                          val bi = basisElt (cl, i)
                          val comm = sub (cl, mul (cl, bi, eg), mul (cl, eg, bi))
                          val a3 =
                            Vector.foldli (fn (k, c, a4) =>
                              if isZeroK c then a4
                              else (i, g * d + k, c) :: a4) a2 comm
                        in
                          loopI (i + 1, a3)
                        end
                  in
                    loopG (g + 1, loopI (0, acc))
                  end
            in
              loopG (0, [])
            end
          val csr = SparseExactCore.fromTriplets r {rows = d, cols = n * d, entries = triplets}
          val nullBasis = SparseExactCore.leftNullspace SparseExactCore.defaultBudget ctx csr
          val basisVec = Vector.fromList nullBasis
          val topMask = d - 1
          val pseudoOpt =
            case List.find (fn v => not (isZeroK (Vector.sub (v, topMask)))) nullBasis of
              NONE => NONE
            | SOME v =>
                let val invTop = #inv ctx (Vector.sub (v, topMask))
                in SOME (scale (cl, invTop, v)) end
        in
          {dim = Vector.length basisVec, basis = basisVec, pseudoscalarOpt = pseudoOpt}
        end
    end

  fun extractVectorOpt (cl : 'k t, y : 'k elt) : 'k vector option =
    let
      val isZeroK = #isZero (#ring (#ctx cl))
      val d = #dim cl
      val n = #n cl
      fun checkAll m =
        if m >= d then true
        else if popcount m = 1 then checkAll (m + 1)
        else isZeroK (Vector.sub (y, m)) andalso checkAll (m + 1)
    in
      if checkAll 0 then
        SOME (Vector.tabulate (n, fn i => Vector.sub (y, Word.toInt (bitAt i))))
      else NONE
    end

  fun twistedAdjointAction (cl : 'k t, x : 'k elt) : 'k MatCtx.mat option =
    case parityOpt (cl, x) of
      NONE => NONE
    | SOME _ =>
        (case invOpt (cl, x) of
           NONE => NONE
         | SOME xInv =>
             let
               val ax = mainInvolution (cl, x)
               val n = #n cl
               fun collect (i, revRows) =
                 if i >= n then SOME (Vector.fromList (List.rev revRows))
                 else
                   let
                     val ei = basisElt (cl, Word.toInt (bitAt i))
                     val img = mul (cl, mul (cl, ax, ei), xInv)
                   in
                     case extractVectorOpt (cl, img) of
                       NONE => NONE
                     | SOME row => collect (i + 1, row :: revRows)
                   end
             in
               collect (0, [])
             end)

  fun isInLipschitzGroup (cl : 'k t, x : 'k elt) : bool =
    Option.isSome (twistedAdjointAction (cl, x))

  fun spinorNorm (cl : 'k t, x : 'k elt) : 'k option =
    if not (isInLipschitzGroup (cl, x)) then NONE
    else
      let
        val prod = mul (cl, x, reversion (cl, x))
        val isZeroK = #isZero (#ring (#ctx cl))
        val d = #dim cl
        fun nonScalarZero m =
          if m >= d then true
          else isZeroK (Vector.sub (prod, m)) andalso nonScalarZero (m + 1)
      in
        if nonScalarZero 1 then SOME (Vector.sub (prod, 0)) else NONE
      end

  fun toMulTables (cl : 'k t) : 'k MatCtx.mat vector =
    Vector.tabulate (#dim cl, fn j => rightMulMatrix (cl, basisElt (cl, j)))

  fun regularMatrixRep (cl : 'k t) : 'k spinor_rep =
    let
      val n = #n cl
      val d = #dim cl
      val genImages = Vector.tabulate (n, fn i => rightMulMatrix (cl, basisElt (cl, Word.toInt (bitAt i))))
      fun evalElt (x : 'k elt) : 'k MatCtx.mat = rightMulMatrix (cl, x)
    in
      {
        repDim = d,
        field = #ctx cl,
        genImages = genImages,
        eval = evalElt,
        isFaithful = true
      }
    end

  (* Build a right-ideal representation on `I = span {seed * e_mask}` *)
  fun rightIdealRep (cl : 'k t, seeds : 'k elt list) : 'k spinor_rep =
    let
      val ctx = #ctx cl
      val r = #ring ctx
      val d = #dim cl
      val n = #n cl
      val spanned =
        List.foldl (fn (sd, acc) =>
          let
            fun loopM (m, a2) =
              if m >= d then a2
              else loopM (m + 1, mul (cl, sd, basisElt (cl, m)) :: a2)
          in
            loopM (0, acc)
          end) [] seeds
      val vs = VecSpace.fromGenerators (ctx, d, spanned)
      val repDim = VecSpace.dimension vs
      val basisVec = VecSpace.basis vs
      fun actionMat (x : 'k elt) : 'k MatCtx.mat =
        Vector.tabulate (repDim, fn i =>
          VecSpace.coordinates (vs, mul (cl, Vector.sub (basisVec, i), x)))
      val genImages =
        Vector.tabulate (n, fn i => actionMat (basisElt (cl, Word.toInt (bitAt i))))
      (* Check faithfulness: rank of linear map `x |-> actionMat(x)` equals `d` *)
      val isFaithful =
        if repDim = 0 then d = 0
        else
          let
            val flatRows =
              Vector.tabulate (d, fn k =>
                let val m = actionMat (basisElt (cl, k))
                in
                  Vector.tabulate (repDim * repDim, fn idx =>
                    Vector.sub (Vector.sub (m, idx div repDim), idx mod repDim))
                end)
          in
            MatCtx.rank ctx flatRows = d
          end
    in
      {
        repDim = repDim,
        field = ctx,
        genImages = genImages,
        eval = actionMat,
        isFaithful = isFaithful
      }
    end

  fun spinorRep (bdg : budget) (cl : 'k t) : 'k spinor_rep =
    let
      val n = #n cl
      val ctx = #ctx cl
      val () =
        if n > #maxCliffordDim bdg then
          E.raiseError (E.Budget, "CliffordAlg.spinorRep", "Clifford dimension exceeds budget")
        else ()
    in
      if n = 0 then regularMatrixRep cl
      else
        let
          val ps = PolarSpace.orthogonalQuad (ctx, #qMat cl)
          val witt = PolarSpace.wittDecomposition ps
          val hyps = #hyperbolicPairs witt
        in
          case hyps of
            [] => regularMatrixRep cl
          | _ =>
              let
                val fBlade =
                  List.foldl (fn ((_, w), acc) => mul (cl, acc, fromVector (cl, w))) (one cl) hyps
                val rep1 = rightIdealRep (cl, [fBlade])
              in
                if #isFaithful rep1 then rep1
                else
                  let
                    val uBlade =
                      List.foldl (fn ((u, _), acc) => mul (cl, acc, fromVector (cl, u))) (one cl) hyps
                    val rep2 = rightIdealRep (cl, [fBlade, uBlade])
                  in
                    if #isFaithful rep2 andalso #repDim rep2 < #dim cl then rep2
                    else regularMatrixRep cl
                  end
              end
        end
    end

  fun algebraCtx (cl : 'k t) : ('k, 'k elt) RC.algebra_ctx =
    let
      val r = #ring (#ctx cl)
      val d = #dim cl
      fun cmpElt (a : 'k elt, b : 'k elt) : order =
        let
          fun go i =
            if i >= d then EQUAL
            else
              case #compare r (Vector.sub (a, i), Vector.sub (b, i)) of
                EQUAL => go (i + 1)
              | ord => ord
        in
          go 0
        end
      val modCtx : ('k, 'k elt) RC.module_ctx = {
        name = "Cl(" ^ Int.toString (#n cl) ^ ")",
        ring = r,
        zero = zero cl,
        isZero = fn x => isZero (cl, x),
        equal = fn (x, y) => equal (cl, x, y),
        compare = cmpElt,
        toString = fn x => toString (cl, x),
        add = fn (x, y) => add (cl, x, y),
        sub = fn (x, y) => sub (cl, x, y),
        neg = fn x => neg (cl, x),
        scale = fn (c, x) => scale (cl, c, x),
        isFree = true,
        rankOpt = SOME d
      }
    in
      {
        moduleCtx = modCtx,
        oneOpt = SOME (one cl),
        mul = fn (x, y) => mul (cl, x, y),
        isAssociative = true,
        isCommutative = #n cl <= 1,
        dimOpt = SOME d
      }
    end
end
