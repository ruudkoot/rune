(* Quadratic forms over finite fields `F_q` (odd char diagonalization and
   char-2 canonical form / Arf invariant), local fields `Q_p` and `R`, and
   global rational field `Q` (Hasse-Witt invariants, Witt invariants,
   Hasse-Minkowski local-global isometry, isotropy, and Witt decomposition).

   Implements: QUAD_FORM_EXT *)
structure QuadFormExt :> QUAD_FORM_EXT =
struct
  structure E = MathError
  structure RC = RingCtx
  structure Q = Rational

  type 'a diag_result = {
    transform : 'a MatCtx.mat,
    diag : 'a vector
  }

  type 'a char2_canonical = {
    transform : 'a MatCtx.mat,
    hyperbolicPairs : int,
    anisoCore : 'a MatCtx.mat,
    radicalDim : int,
    canonicalForm : 'a MatCtx.mat,
    arfInvariant : int option
  }

  type rat_diag_result = {
    transform : RatMat.t,
    diag : Q.t vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val eightI : IntInf.int = IntInf.fromInt 8

  (* ---- General helpers ---- *)

  fun squareDimMat (oper : string, m : 'a MatCtx.mat) : int =
    let
      val n = Vector.length m
      fun check i =
        if i >= n then ()
        else if Vector.length (Vector.sub (m, i)) <> n then
          E.raiseError (E.DimensionMismatch, oper, "matrix must be square")
        else check (i + 1)
      val () = check 0
      val () = MathBudget.checkMatrixDim (MathBudget.default, oper, n, n)
    in
      n
    end

  fun checkSymMat (oper : string, ctx : 'a RC.field_ctx, m : 'a MatCtx.mat) : int =
    let
      val n = squareDimMat (oper, m)
      val eq = #equal (#ring ctx)
      fun checkI i =
        if i >= n then ()
        else
          let
            fun checkJ j =
              if j >= n then ()
              else if eq (Vector.sub (Vector.sub (m, i), j), Vector.sub (Vector.sub (m, j), i)) then
                checkJ (j + 1)
              else
                E.raiseError (E.Domain, oper, "matrix must be symmetric")
          in
            checkJ (i + 1);
            checkI (i + 1)
          end
      val () = checkI 0
    in
      n
    end

  fun checkRatSym (oper : string, g : RatMat.t) : int =
    let
      val r = RatMat.rows g
      val c = RatMat.cols g
      val () =
        if r <> c then
          E.raiseError (E.DimensionMismatch, oper, "matrix must be square")
        else ()
      fun checkI i =
        if i >= r then ()
        else
          let
            fun checkJ j =
              if j >= r then ()
              else if RatMat.sub (g, i, j) = RatMat.sub (g, j, i) then checkJ (j + 1)
              else E.raiseError (E.Domain, oper, "matrix must be symmetric")
          in
            checkJ (i + 1);
            checkI (i + 1)
          end
      val () = checkI 0
    in
      r
    end

  fun checkPrimeOpt (oper : string, pOpt : IntInf.int option) : unit =
    case pOpt of
      NONE => ()
    | SOME p =>
        if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
          E.raiseError (E.Domain, oper, "place prime p must be prime")
        else ()

  fun canonicalUpperTri (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val n = Vector.length a
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if j < i then #zero r
          else if j = i then Vector.sub (Vector.sub (a, i), i)
          else #add r (Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (a, j), i))))
    end

  fun isSquareFinite (ffCtx : 'a RC.finite_field_ctx, x : 'a) : bool =
    let
      val fCtx = #field ffCtx
      val r = #ring fCtx
    in
      if #isZero r x then true
      else if #prime ffCtx = twoI then true
      else
        let
          val exp = IntInf.quot (IntInf.- (#order ffCtx, oneI), twoI)
          val leg = RC.pow r (x, exp)
        in
          #equal r (leg, #one r)
        end
    end

  (* ---- Quadratic forms over finite fields `F_q` ---- *)

  fun diagonalizeFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : 'a diag_result =
    let
      val fCtx = #field ffCtx
      val r = #ring fCtx
      val () =
        if #prime ffCtx = twoI then
          E.raiseError (E.Domain, "QuadFormExt.diagonalizeFinite",
            "odd characteristic required; use char2CanonicalFinite in characteristic 2")
        else ()
      val n = checkSymMat ("QuadFormExt.diagonalizeFinite", fCtx, mat)
    in
      if n = 0 then
        {transform = Vector.fromList [], diag = Vector.fromList []}
      else
        let
          val a = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => Vector.sub (Vector.sub (mat, i), j)))
          val p = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => if i = j then #one r else #zero r))

          fun aSub (i, j) = Array.sub (Array.sub (a, i), j)
          fun aSet (i, j, x) = Array.update (Array.sub (a, i), j, x)
          fun pSub (i, j) = Array.sub (Array.sub (p, i), j)
          fun pSet (i, j, x) = Array.update (Array.sub (p, i), j, x)

          (* Row operations on P and symmetric congruence on A: P * mat * P^T = A *)
          fun swapIdx (k, l) =
            if k = l then ()
            else
              let
                val tmpP = Array.sub (p, k)
                val () = Array.update (p, k, Array.sub (p, l))
                val () = Array.update (p, l, tmpP)
                val tmpR = Array.sub (a, k)
                val () = Array.update (a, k, Array.sub (a, l))
                val () = Array.update (a, l, tmpR)
                fun swCol i =
                  if i >= n then ()
                  else
                    let val t = aSub (i, k) in
                      aSet (i, k, aSub (i, l));
                      aSet (i, l, t);
                      swCol (i + 1)
                    end
              in
                swCol 0
              end

          (* row_j <- row_j - q * row_k symmetrically on A and on P *)
          fun elimRow (k, j, q) =
            if #isZero r q then ()
            else
              let
                val twoF = #fromInt r twoI
                fun updP c =
                  if c >= n then ()
                  else (pSet (j, c, #sub r (pSub (j, c), #mul r (q, pSub (k, c)))); updP (c + 1))
                val ajj = aSub (j, j)
                val ajk = aSub (j, k)
                val akk = aSub (k, k)
                val newAjj = #add r (#sub r (ajj, #mul r (twoF, #mul r (q, ajk))),
                                     #mul r (#mul r (q, q), akk))
                fun updA c =
                  if c >= n then ()
                  else if c = j then updA (c + 1)
                  else
                    let val v = #sub r (aSub (j, c), #mul r (q, aSub (k, c))) in
                      aSet (j, c, v);
                      aSet (c, j, v);
                      updA (c + 1)
                    end
              in
                updP 0;
                updA 0;
                aSet (j, j, newAjj)
              end

          (* Shear row_k' = row_k + row_j, row_j' = row_k - row_j when a[k,k] = a[j,j] = 0 *)
          fun shearPair (k, j) =
            let
              val twoAkj = #mul r (#fromInt r twoI, aSub (k, j))
              fun updP c =
                if c >= n then ()
                else
                  let
                    val pk = pSub (k, c)
                    val pj = pSub (j, c)
                  in
                    pSet (k, c, #add r (pk, pj));
                    pSet (j, c, #sub r (pk, pj));
                    updP (c + 1)
                  end
              val rowK = Vector.tabulate (n, fn c => aSub (k, c))
              val rowJ = Vector.tabulate (n, fn c => aSub (j, c))
              fun updA c =
                if c >= n then ()
                else if c = k orelse c = j then updA (c + 1)
                else
                  let
                    val rk = Vector.sub (rowK, c)
                    val rj = Vector.sub (rowJ, c)
                    val nk = #add r (rk, rj)
                    val nj = #sub r (rk, rj)
                  in
                    aSet (k, c, nk); aSet (c, k, nk);
                    aSet (j, c, nj); aSet (c, j, nj);
                    updA (c + 1)
                  end
            in
              updP 0;
              updA 0;
              aSet (k, k, twoAkj);
              aSet (j, j, #neg r twoAkj);
              aSet (k, j, #zero r);
              aSet (j, k, #zero r)
            end

          fun step k =
            if k >= n then ()
            else
              let val akk = aSub (k, k) in
                if not (#isZero r akk) then
                  let
                    val invA = #inv fCtx akk
                    fun elimRest j =
                      if j >= n then ()
                      else (elimRow (k, j, #mul r (aSub (j, k), invA)); elimRest (j + 1))
                  in
                    elimRest (k + 1);
                    step (k + 1)
                  end
                else
                  let
                    fun findNzDiag j =
                      if j >= n then NONE
                      else if not (#isZero r (aSub (j, j))) then SOME j
                      else findNzDiag (j + 1)
                  in
                    case findNzDiag (k + 1) of
                      SOME j => (swapIdx (k, j); step k)
                    | NONE =>
                        let
                          fun findNzOff j =
                            if j >= n then NONE
                            else if not (#isZero r (aSub (k, j))) then SOME j
                            else findNzOff (j + 1)
                        in
                          case findNzOff (k + 1) of
                            SOME j => (shearPair (k, j); step k)
                          | NONE => step (k + 1)
                        end
                  end
              end

          val () = step 0
          val trans = Vector.tabulate (n, fn i => Array.vector (Array.sub (p, i)))
          val diag = Vector.tabulate (n, fn i => aSub (i, i))
        in
          {transform = trans, diag = diag}
        end
    end

  fun char2CanonicalFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : 'a char2_canonical =
    let
      val fCtx = #field ffCtx
      val r = #ring fCtx
      val () =
        if #prime ffCtx <> twoI then
          E.raiseError (E.Domain, "QuadFormExt.char2CanonicalFinite", "characteristic 2 field required")
        else ()
      val n = squareDimMat ("QuadFormExt.char2CanonicalFinite", mat)
      val ps = PolarSpace.orthogonalQuadFinite (ffCtx, mat)
      val wd = PolarSpace.wittDecomposition ps
      val hyps = #hyperbolicPairs wd
      val aniso = #anisotropic wd
      val rad = #radical wd
      val hCount = List.length hyps
      val aDim = Vector.length aniso
      val rDim = Vector.length rad
      val hypRows = List.concat (List.map (fn (e, f) => [e, f]) hyps)
      val anisoRows = List.tabulate (aDim, fn i => Vector.sub (aniso, i))
      val radRows = List.tabulate (rDim, fn i => Vector.sub (rad, i))
      val pMat = Vector.fromList (hypRows @ anisoRows @ radRows)
      val qOrig = PolarSpace.quadMatrix ps
      val pulled =
        if n = 0 then Vector.fromList []
        else canonicalUpperTri fCtx (MatCtx.mul r (MatCtx.mul r (pMat, qOrig), MatCtx.transpose pMat))
      val aStart = 2 * hCount
      val anisoMat =
        Vector.tabulate (aDim, fn i =>
          Vector.tabulate (aDim, fn j => Vector.sub (Vector.sub (pulled, aStart + i), aStart + j)))
      val arfOpt =
        if rDim = 0 andalso (n mod 2 = 0) then
          if aDim = 0 then SOME 0
          else if aDim = 2 then SOME 1
          else NONE
        else NONE
    in
      {transform = pMat,
       hyperbolicPairs = hCount,
       anisoCore = anisoMat,
       radicalDim = rDim,
       canonicalForm = pulled,
       arfInvariant = arfOpt}
    end

  fun arfInvariantFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : int =
    let
      val () =
        if #prime ffCtx <> twoI then
          E.raiseError (E.Domain, "QuadFormExt.arfInvariantFinite", "characteristic 2 field required")
        else ()
      val n = squareDimMat ("QuadFormExt.arfInvariantFinite", mat)
      val () =
        if n mod 2 <> 0 then
          E.raiseError (E.Domain, "QuadFormExt.arfInvariantFinite", "even dimension required for Arf invariant")
        else ()
      val ps = PolarSpace.orthogonalQuadFinite (ffCtx, mat)
    in
      case PolarSpace.arfInvariantOpt ps of
        SOME a => a
      | NONE =>
          E.raiseError (E.Domain, "QuadFormExt.arfInvariantFinite", "quadratic form must be nonsingular")
    end

  fun wittIndexFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : int =
    let
      val _ = squareDimMat ("QuadFormExt.wittIndexFinite", mat)
      val ps = PolarSpace.orthogonalQuadFinite (ffCtx, mat)
    in
      PolarSpace.wittIndex ps
    end

  fun isotropicVectorFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : 'a vector option =
    let
      val _ = squareDimMat ("QuadFormExt.isotropicVectorFinite", mat)
      val ps = PolarSpace.orthogonalQuadFinite (ffCtx, mat)
      val wd = PolarSpace.wittDecomposition ps
    in
      if Vector.length (#radical wd) > 0 then
        SOME (Vector.sub (#radical wd, 0))
      else
        case #hyperbolicPairs wd of
          (e, _) :: _ => SOME e
        | [] => NONE
    end

  fun isIsometricFinite (ffCtx : 'a RC.finite_field_ctx, m1 : 'a MatCtx.mat, m2 : 'a MatCtx.mat) : bool =
    let
      val fCtx = #field ffCtx
      val r = #ring fCtx
      val n1 = squareDimMat ("QuadFormExt.isIsometricFinite", m1)
      val n2 = squareDimMat ("QuadFormExt.isIsometricFinite", m2)
    in
      if n1 <> n2 then false
      else if n1 = 0 then true
      else if #prime ffCtx = twoI then
        let
          val c1 = char2CanonicalFinite (ffCtx, m1)
          val c2 = char2CanonicalFinite (ffCtx, m2)
        in
          #radicalDim c1 = #radicalDim c2 andalso
          #hyperbolicPairs c1 = #hyperbolicPairs c2 andalso
          Vector.length (#anisoCore c1) = Vector.length (#anisoCore c2) andalso
          #arfInvariant c1 = #arfInvariant c2
        end
      else
        (* Odd char: symmetrize M -> (M + M^T) / 2 so Q(v) = v * M_sym * v^T identically *)
        let
          val twoF = #fromInt r twoI
          fun symM m =
            Vector.tabulate (n1, fn i =>
              Vector.tabulate (n1, fn j =>
                #divF fCtx (#add r (Vector.sub (Vector.sub (m, i), j),
                                    Vector.sub (Vector.sub (m, j), i)), twoF)))
          val d1 = #diag (diagonalizeFinite (ffCtx, symM m1))
          val d2 = #diag (diagonalizeFinite (ffCtx, symM m2))
          fun rankAndDet diagV =
            Vector.foldl
              (fn (x, (rk, prod)) =>
                if #isZero r x then (rk, prod)
                else (rk + 1, #mul r (prod, x)))
              (0, #one r) diagV
          val (rk1, det1) = rankAndDet d1
          val (rk2, det2) = rankAndDet d2
        in
          if rk1 <> rk2 then false
          else if rk1 = 0 then true
          else isSquareFinite (ffCtx, #mul r (det1, det2))
        end
    end

  (* ---- Local and global rational quadratic forms (`Q_p`, `R`, `Q`) ---- *)

  fun diagonalizeRat (g : RatMat.t) : rat_diag_result =
    let
      val _ = checkRatSym ("QuadFormExt.diagonalizeRat", g)
      val {transform, diag} = QuadForm.gaussRed g
    in
      (* QuadForm.gaussRed satisfies transform^T * g * transform = diag; transpose to Magma row action P * g * P^T = diag *)
      {transform = RatMat.transpose transform, diag = diag}
    end

  fun nonZeroDiag (diag : Q.t vector) : Q.t vector =
    let
      val n = Vector.length diag
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val x = Vector.sub (diag, i) in
            if Q.isZero x then collect (i + 1, acc)
            else collect (i + 1, x :: acc)
          end
    in
      collect (0, [])
    end

  fun hasseWittDiag (ds : Q.t vector, pOpt : IntInf.int option) : int =
    let
      val k = Vector.length ds
      fun outer (i, acc) =
        if i >= k then acc
        else
          let
            val ai = Vector.sub (ds, i)
            fun inner (j, s) =
              if j >= k then s
              else inner (j + 1, s * ArithFn.hilbert (ai, Vector.sub (ds, j), pOpt))
          in
            outer (i + 1, inner (i + 1, acc))
          end
    in
      outer (0, 1)
    end

  fun prodDiag (ds : Q.t vector) : Q.t =
    Vector.foldl Q.* Q.one ds

  fun hasseWittInvariant (g : RatMat.t, pOpt : IntInf.int option) : int =
    let
      val n = checkRatSym ("QuadFormExt.hasseWittInvariant", g)
      val () = checkPrimeOpt ("QuadFormExt.hasseWittInvariant", pOpt)
      val {diag, ...} = diagonalizeRat g
      val nz = nonZeroDiag diag
    in
      if Vector.length nz <> n then
        E.raiseError (E.Singular, "QuadFormExt.hasseWittInvariant", "quadratic form must be nondegenerate")
      else
        hasseWittDiag (nz, pOpt)
    end

  fun wittInvariantDiag (ds : Q.t vector, pOpt : IntInf.int option) : int =
    let
      val n = Vector.length ds
      val hw = hasseWittDiag (ds, pOpt)
      val d = prodDiag ds
      val negOne = Q.fromInt ~1
      val m8 = n mod 8
      val corr =
        if m8 = 1 orelse m8 = 2 then 1
        else if m8 = 3 orelse m8 = 4 then ArithFn.hilbert (negOne, Q.~ d, pOpt)
        else if m8 = 5 orelse m8 = 6 then ArithFn.hilbert (negOne, negOne, pOpt)
        else ArithFn.hilbert (negOne, d, pOpt)
    in
      hw * corr
    end

  fun wittInvariant (g : RatMat.t, pOpt : IntInf.int option) : int =
    let
      val n = checkRatSym ("QuadFormExt.wittInvariant", g)
      val () = checkPrimeOpt ("QuadFormExt.wittInvariant", pOpt)
      val {diag, ...} = diagonalizeRat g
      val nz = nonZeroDiag diag
    in
      if Vector.length nz <> n then
        E.raiseError (E.Singular, "QuadFormExt.wittInvariant", "quadratic form must be nondegenerate")
      else
        wittInvariantDiag (nz, pOpt)
    end

  fun sortUniqueInf (xs : IntInf.int list) : IntInf.int list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            (case IntInf.compare (x, y) of
               LESS => x :: merge (xs', y :: ys')
             | GREATER => y :: merge (x :: xs', ys')
             | EQUAL => x :: merge (xs', ys'))
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (l, r) = split (ys, [], [])
            in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  fun candidatePrimesFromDiag (ds : Q.t vector) : IntInf.int list =
    let
      fun collectOne (x : Q.t, acc : IntInf.int list) : IntInf.int list =
        if Q.isZero x then acc
        else
          let
            val nAbs = IntInf.abs (Q.num x)
            val dAbs = Q.den x
            val acc1 =
              if IntInf.> (nAbs, oneI) then
                List.foldl (fn ((p, _), a) => p :: a) acc (#factors (FactorInt.factorInt nAbs))
              else acc
            val acc2 =
              if IntInf.> (dAbs, oneI) then
                List.foldl (fn ((p, _), a) => p :: a) acc1 (#factors (FactorInt.factorInt dAbs))
              else acc1
          in
            acc2
          end
      val raw = Vector.foldl collectOne [twoI] ds
    in
      sortUniqueInf raw
    end

  fun ramifiedPrimes (g : RatMat.t) : IntInf.int list =
    let
      val n = checkRatSym ("QuadFormExt.ramifiedPrimes", g)
      val {diag, ...} = diagonalizeRat g
      val nz = nonZeroDiag diag
    in
      if Vector.length nz <> n then
        E.raiseError (E.Singular, "QuadFormExt.ramifiedPrimes", "quadratic form must be nondegenerate")
      else
        List.filter (fn p => hasseWittDiag (nz, SOME p) = ~1) (candidatePrimesFromDiag nz)
    end

  fun isRatSquare (x : Q.t) : bool =
    if Q.< (x, Q.zero) then false
    else if Q.isZero x then true
    else
      Option.isSome (MathBits.isSquare (Q.num x)) andalso
      Option.isSome (MathBits.isSquare (Q.den x))

  fun isPadicSquare (x : Q.t, p : IntInf.int) : bool =
    if Q.isZero x then true
    else
      let
        val (vn, un) = Option.valOf (MathBits.valuation (Q.num x, p))
        val (vd, ud) = Option.valOf (MathBits.valuation (Q.den x, p))
        val v = vn - vd
      in
        if v mod 2 <> 0 then false
        else if p = twoI then
          (* un / ud == 1 (mod 8) <=> un * ud == 1 (mod 8) since ud^2 == 1 (mod 8) *)
          IntInf.mod (IntInf.* (un, ud), eightI) = oneI
        else
          ArithFn.kronecker (IntInf.* (un, ud), p) = 1
      end

  fun diagSign (ds : Q.t vector) : int * int =
    Vector.foldl
      (fn (x, (pos, neg)) =>
        let val s = Q.sign x in
          if s > 0 then (pos + 1, neg)
          else if s < 0 then (pos, neg + 1)
          else (pos, neg)
        end)
      (0, 0) ds

  fun isIsometricPadic (g1 : RatMat.t, g2 : RatMat.t, pOpt : IntInf.int option) : bool =
    let
      val n1 = checkRatSym ("QuadFormExt.isIsometricPadic", g1)
      val n2 = checkRatSym ("QuadFormExt.isIsometricPadic", g2)
      val () = checkPrimeOpt ("QuadFormExt.isIsometricPadic", pOpt)
    in
      if n1 <> n2 then false
      else
        let
          val nz1 = nonZeroDiag (#diag (diagonalizeRat g1))
          val nz2 = nonZeroDiag (#diag (diagonalizeRat g2))
          val r1 = Vector.length nz1
          val r2 = Vector.length nz2
        in
          if r1 <> r2 then false
          else if r1 = 0 then true
          else
            case pOpt of
              NONE => diagSign nz1 = diagSign nz2
            | SOME p =>
                isPadicSquare (Q.* (prodDiag nz1, prodDiag nz2), p) andalso
                hasseWittDiag (nz1, SOME p) = hasseWittDiag (nz2, SOME p)
        end
    end

  fun isIsometricRat (g1 : RatMat.t, g2 : RatMat.t) : bool =
    let
      val n1 = checkRatSym ("QuadFormExt.isIsometricRat", g1)
      val n2 = checkRatSym ("QuadFormExt.isIsometricRat", g2)
    in
      if n1 <> n2 then false
      else
        let
          val nz1 = nonZeroDiag (#diag (diagonalizeRat g1))
          val nz2 = nonZeroDiag (#diag (diagonalizeRat g2))
          val r1 = Vector.length nz1
          val r2 = Vector.length nz2
        in
          if r1 <> r2 then false
          else if r1 = 0 then true
          else if diagSign nz1 <> diagSign nz2 then false
          else if not (isRatSquare (Q.* (prodDiag nz1, prodDiag nz2))) then false
          else
            let
              val ps = sortUniqueInf (candidatePrimesFromDiag nz1 @ candidatePrimesFromDiag nz2)
            in
              List.all (fn p => hasseWittDiag (nz1, SOME p) = hasseWittDiag (nz2, SOME p)) ps
            end
        end
    end

  fun isIsotropicPadicDiag (nz : Q.t vector, ambientDim : int, pOpt : IntInf.int option) : bool =
    let
      val r = Vector.length nz
    in
      if r < ambientDim then true (* Nonzero radical vector is isotropic *)
      else if r <= 1 then false
      else
        case pOpt of
          NONE =>
            let val (pos, neg) = diagSign nz in
              pos > 0 andalso neg > 0
            end
        | SOME p =>
            if r = 2 then
              let val prod = Q.* (Vector.sub (nz, 0), Vector.sub (nz, 1)) in
                isPadicSquare (Q.~ prod, p)
              end
            else if r = 3 then
              (* Nondegenerate ternary form over Q_p is isotropic iff Witt invariant w_p = +1 *)
              wittInvariantDiag (nz, SOME p) = 1
            else if r = 4 then
              (* Nondegenerate quaternary form over Q_p is anisotropic iff d in (Q_p^x)^2 and w_p = -1 *)
              not (isPadicSquare (prodDiag nz, p) andalso wittInvariantDiag (nz, SOME p) = ~1)
            else
              (* Meyer / Chevalley-Warning: every form of rank >= 5 over Q_p is isotropic *)
              true
    end

  fun isIsotropicPadic (g : RatMat.t, pOpt : IntInf.int option) : bool =
    let
      val n = checkRatSym ("QuadFormExt.isIsotropicPadic", g)
      val () = checkPrimeOpt ("QuadFormExt.isIsotropicPadic", pOpt)
      val nz = nonZeroDiag (#diag (diagonalizeRat g))
    in
      isIsotropicPadicDiag (nz, n, pOpt)
    end

  fun isIsotropicRat (g : RatMat.t) : bool =
    let
      val n = checkRatSym ("QuadFormExt.isIsotropicRat", g)
      val nz = nonZeroDiag (#diag (diagonalizeRat g))
    in
      if Vector.length nz < n then true
      else if Vector.length nz <= 1 then false
      else if not (isIsotropicPadicDiag (nz, n, NONE)) then false
      else
        let val ps = candidatePrimesFromDiag nz in
          List.all (fn p => isIsotropicPadicDiag (nz, n, SOME p)) ps
        end
    end

  fun wittDecompositionRat (g : RatMat.t) : Q.t PolarSpace.witt_decomp =
    let
      val _ = checkRatSym ("QuadFormExt.wittDecompositionRat", g)
      val ps = PolarSpace.orthogonalRat g
    in
      PolarSpace.wittDecomposition ps
    end

  fun wittIndexRat (g : RatMat.t) : int =
    List.length (#hyperbolicPairs (wittDecompositionRat g))

  fun isotropicSubspaceRat (g : RatMat.t) : Q.t VecSpace.t =
    let
      val _ = checkRatSym ("QuadFormExt.isotropicSubspaceRat", g)
      val ps = PolarSpace.orthogonalRat g
    in
      PolarSpace.maximalTotallyIsotropic ps
    end
end
