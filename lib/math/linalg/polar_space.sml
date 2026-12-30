(* Reflexive sesquilinear and quadratic forms (polar spaces) over arbitrary
   exact fields `'a RingCtx.field_ctx`, including characteristic-2 quadratic
   forms, Arf invariants, Witt decompositions, standard-form transforms, and
   isometry tests (Magma V2.30 Chapter `H30`).

   Implements: POLAR_SPACE *)
structure PolarSpace :> POLAR_SPACE =
struct
  structure E = MathError
  structure RC = RingCtx
  structure Q = Rational

  datatype form_kind =
      Symplectic
    | Unitary
    | OrthogonalSym
    | OrthogonalQuad

  datatype orth_type =
      Plus
    | Minus
    | Zero

  type 'a witt_decomp = {
    radical : 'a vector vector,
    hyperbolicPairs : ('a vector * 'a vector) list,
    anisotropic : 'a vector vector
  }

  type 'a t = {
    kind : form_kind,
    ctx : 'a RC.field_ctx,
    ffOpt : 'a RC.finite_field_ctx option,
    isoOracleOpt : ('a MatCtx.mat -> 'a vector option) option,
    sigma : 'a -> 'a,
    dim : int,
    gram : 'a MatCtx.mat,       (* Polar bilinear form B: for OrthogonalQuad, gram = A + A^T *)
    quad : 'a MatCtx.mat        (* Canonical upper-triangular A for OrthogonalQuad, else gram *)
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Basic vector / matrix helpers ---- *)

  fun squareDim (oper : string, m : 'a MatCtx.mat) : int =
    let
      val r = Vector.length m
      fun check i =
        if i >= r then ()
        else if Vector.length (Vector.sub (m, i)) <> r then
          E.raiseError (E.DimensionMismatch, oper, "form matrix must be square")
        else check (i + 1)
      val () = check 0
      val () = MathBudget.checkMatrixDim (MathBudget.default, oper, r, r)
    in
      r
    end

  fun zeroVec (ctx : 'a RC.field_ctx) (n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #zero (#ring ctx))

  fun isZeroVec (ctx : 'a RC.field_ctx) (v : 'a vector) : bool =
    Vector.all (#isZero (#ring ctx)) v

  fun vecAdd (ctx : 'a RC.field_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    let val addF = #add (#ring ctx) in
      Vector.tabulate (Vector.length u, fn i => addF (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun vecSub (ctx : 'a RC.field_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    let val subF = #sub (#ring ctx) in
      Vector.tabulate (Vector.length u, fn i => subF (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun vecScale (ctx : 'a RC.field_ctx) (c : 'a, v : 'a vector) : 'a vector =
    let val mulF = #mul (#ring ctx) in
      Vector.map (fn x => mulF (c, x)) v
    end

  fun vecLinComb (ctx : 'a RC.field_ctx) (n : int, cs : 'a vector, vs : 'a vector vector) : 'a vector =
    let
      val r = #ring ctx
      val k = Vector.length cs
      val acc = Array.array (n, #zero r)
      fun loop i =
        if i >= k then ()
        else
          let val ci = Vector.sub (cs, i) in
            if #isZero r ci then loop (i + 1)
            else
              let
                val row = Vector.sub (vs, i)
                fun upd j =
                  if j >= n then ()
                  else
                    (Array.update (acc, j, #add r (Array.sub (acc, j), #mul r (ci, Vector.sub (row, j))));
                     upd (j + 1))
              in
                upd 0;
                loop (i + 1)
              end
          end
      val () = loop 0
    in
      Array.vector acc
    end

  fun mapMat (f : 'a -> 'a) (m : 'a MatCtx.mat) : 'a MatCtx.mat =
    Vector.map (Vector.map f) m

  fun matEqual (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val eq = #equal (#ring ctx)
      val r = Vector.length a
    in
      r = Vector.length b andalso
      let
        fun checkR i =
          if i >= r then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val c = Vector.length ra
              fun checkC j =
                if j >= c then true
                else if eq (Vector.sub (ra, j), Vector.sub (rb, j)) then checkC (j + 1)
                else false
            in
              c = Vector.length rb andalso checkC 0 andalso checkR (i + 1)
            end
      in
        checkR 0
      end
    end

  (* Canonical upper-triangular quadratic form matrix preserving Q(v) = v * A * v^T identically *)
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

  fun polarOfQuad (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val n = Vector.length a
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          #add r (Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (a, j), i))))
    end

  fun evalSesqui (ctx : 'a RC.field_ctx) (sigma : 'a -> 'a) (mat : 'a MatCtx.mat)
      (u : 'a vector, v : 'a vector) : 'a =
    let
      val r = #ring ctx
      val n = Vector.length mat
      val sv = Vector.map sigma v
      fun loopI (i, acc) =
        if i >= n then acc
        else
          let
            val ui = Vector.sub (u, i)
          in
            if #isZero r ui then loopI (i + 1, acc)
            else
              let
                val row = Vector.sub (mat, i)
                fun loopJ (j, rowAcc) =
                  if j >= n then rowAcc
                  else
                    loopJ (j + 1, #add r (rowAcc, #mul r (Vector.sub (row, j), Vector.sub (sv, j))))
              in
                loopI (i + 1, #add r (acc, #mul r (ui, loopJ (0, #zero r))))
              end
          end
    in
      loopI (0, #zero r)
    end

  fun evalQuadMat (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat) (v : 'a vector) : 'a =
    evalSesqui ctx (fn x => x) a (v, v)

  (* ---- Finite-field number theory helpers (Tonelli-Shanks, Artin-Schreier, norm equation) ---- *)

  fun powField (ctx : 'a RC.field_ctx) (x : 'a, e : IntInf.int) : 'a =
    RC.pow (#ring ctx) (x, e)

  fun sqrtFiniteOpt (ffCtx : 'a RC.finite_field_ctx) (a : 'a) : 'a option =
    let
      val fCtx = #field ffCtx
      val r = #ring fCtx
    in
      if #isZero r a then SOME (#zero r)
      else if #prime ffCtx = twoI then
        (* Unique square root in F_{2^d}: a^(2^(d-1)) *)
        SOME (#frobenius ffCtx (a, #degree ffCtx - 1))
      else
        let
          val q = #order ffCtx
          val qm1 = IntInf.- (q, oneI)
          val half = IntInf.quot (qm1, twoI)
          val leg = powField fCtx (a, half)
        in
          if not (#equal r (leg, #one r)) then NONE
          else
            let
              fun splitTwos (t, s) =
                if IntInf.rem (t, twoI) = zeroI then splitTwos (IntInf.quot (t, twoI), s + 1)
                else (t, s)
              val (t, s) = splitTwos (qm1, 0)
            in
              if s = 1 then
                SOME (powField fCtx (a, IntInf.quot (IntInf.+ (q, oneI), IntInf.fromInt 4)))
              else
                let
                  val g = #primRoot ffCtx
                  val c0 = powField fCtx (g, t)
                  val r0 = powField fCtx (a, IntInf.quot (IntInf.+ (t, oneI), twoI))
                  val u0 = powField fCtx (a, t)
                  fun loop (m, c, rv, u) =
                    if #equal r (u, #one r) then SOME rv
                    else
                      let
                        fun findI (i, sq) =
                          if i >= m then m
                          else if #equal r (sq, #one r) then i
                          else findI (i + 1, #mul r (sq, sq))
                        val i = findI (1, #mul r (u, u))
                        val exp2 = IntInf.<< (oneI, Word.fromInt (m - i - 1))
                        val b = powField fCtx (c, exp2)
                        val b2 = #mul r (b, b)
                      in
                        loop (i, b2, #mul r (rv, b), #mul r (u, b2))
                      end
                in
                  loop (s, c0, r0, u0)
                end
            end
        end
    end

  fun traceChar2 (ffCtx : 'a RC.finite_field_ctx) (a : 'a) : 'a =
    let
      val r = #ring (#field ffCtx)
      val d = #degree ffCtx
      fun go (k, cur, acc) =
        if k >= d then acc
        else go (k + 1, #mul r (cur, cur), #add r (acc, cur))
    in
      go (0, a, #zero r)
    end

  (* Find canonical delta in F_{2^d} with Tr(delta) = 1 *)
  fun findTraceOneChar2 (ffCtx : 'a RC.finite_field_ctx) : 'a =
    let
      val r = #ring (#field ffCtx)
      val d = #degree ffCtx
    in
      if d mod 2 = 1 then #one r
      else
        let
          val g = #primRoot ffCtx
          fun tryPow (k, cur) =
            if k > d + 2 then #one r
            else if not (#isZero r (traceChar2 ffCtx cur)) then cur
            else tryPow (k + 1, #mul r (cur, g))
        in
          tryPow (1, g)
        end
    end

  (* Exact closed-form Artin-Schreier solver: given c in F_{2^d} with Tr(c) = 0,
     returns z in F_{2^d} satisfying z^2 + z = c. *)
  fun solveArtinSchreierChar2 (ffCtx : 'a RC.finite_field_ctx) (c : 'a) : 'a =
    let
      val r = #ring (#field ffCtx)
      val d = #degree ffCtx
    in
      if d <= 1 then #zero r
      else
        let
          val delta = findTraceOneChar2 ffCtx
          fun loop (j, cPow, sJ, dPow, acc) =
            if j > d - 2 then acc
            else
              let
                val term = #mul r (sJ, dPow)
                val acc' = #add r (acc, term)
                val cPow' = #mul r (cPow, cPow)
                val sJ' = #add r (sJ, cPow')
                val dPow' = #mul r (dPow, dPow)
              in
                loop (j + 1, cPow', sJ', dPow', acc')
              end
          val d2 = #mul r (delta, delta)
        in
          loop (0, c, c, d2, #zero r)
        end
    end

  (* Discrete log in cyclic subgroup <base> of prime order l using BSGS with #compare *)
  fun dlogPrimeOrder (fCtx : 'a RC.field_ctx) (base : 'a, target : 'a, l : IntInf.int) : IntInf.int =
    let
      val r = #ring fCtx
      val cmp = #compare r
      fun isqrtInf n =
        if IntInf.<= (n, zeroI) then zeroI
        else
          let
            fun go x =
              let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI) in
                if IntInf.>= (y, x) then x else go y
              end
          in
            go (IntInf.<< (oneI, Word.fromInt ((IntInf.log2 n) div 2 + 1)))
          end
      val s = isqrtInf l
      val mInf = if IntInf.< (IntInf.* (s, s), l) then IntInf.+ (s, oneI) else s
      val m =
        if IntInf.> (mInf, IntInf.fromInt (#maxIters MathBudget.default)) then
          E.raiseError (E.Budget, "PolarSpace.dlogPrimeOrder", "finite-field norm solver subgroup too large")
        else IntInf.toInt mInf
      fun buildBaby (j, cur, acc) =
        if j >= m then acc
        else buildBaby (j + 1, #mul r (cur, base), (cur, j) :: acc)
      val babyRaw = buildBaby (0, #one r, [])
      (* Merge sort by #compare *)
      fun merge ([], ys : ('a * int) list) : ('a * int) list = ys
        | merge (xs, []) = xs
        | merge ((x as (kx, _)) :: xs, (y as (ky, _)) :: ys) =
            (case cmp (kx, ky) of
               GREATER => y :: merge (x :: xs, ys)
             | _ => x :: merge (xs, y :: ys))
      fun msort ([] : ('a * int) list) : ('a * int) list = []
        | msort [x] = [x]
        | msort xs =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (a, b) = split (xs, [], [])
            in
              merge (msort a, msort b)
            end
      val sorted = Vector.fromList (msort babyRaw)
      val len = Vector.length sorted
      fun bsearch (lo, hi, key) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (kMid, jMid) = Vector.sub (sorted, mid)
          in
            case cmp (key, kMid) of
              EQUAL => SOME jMid
            | LESS => bsearch (lo, mid - 1, key)
            | GREATER => bsearch (mid + 1, hi, key)
          end
      val invBaseM = #inv fCtx (powField fCtx (base, mInf))
      fun giant (i, cur) =
        if i > m then E.raiseError (E.Domain, "PolarSpace.dlogPrimeOrder", "target not in subgroup")
        else
          case bsearch (0, len - 1, cur) of
            SOME j => IntInf.+ (IntInf.* (IntInf.fromInt i, mInf), IntInf.fromInt j)
          | NONE => giant (i + 1, #mul r (cur, invBaseM))
    in
      giant (0, target)
    end

  (* Pohlig-Hellman discrete log base^k = target in cyclic subgroup of order ord *)
  fun dlogSubgroup (fCtx : 'a RC.field_ctx) (base : 'a, target : 'a, ord : IntInf.int) : IntInf.int =
    if ord = oneI then zeroI
    else
      let
        val r = #ring fCtx
        val {factors, ...} = FactorInt.factorInt ord
        fun powInf (p, e) =
          if e <= 0 then oneI else IntInf.* (p, powInf (p, e - 1))
        fun solvePrimePow (p : IntInf.int, e : int) : IntInf.int * IntInf.int =
          let
            val pe = powInf (p, e)
            val baseP = powField fCtx (base, IntInf.quot (ord, p))
            val invBase = #inv fCtx base
            fun loop (k, xk, pk, curTarg) =
              if k >= e then xk
              else
                let
                  val exp = IntInf.quot (ord, IntInf.* (pk, p))
                  val rhs = powField fCtx (curTarg, exp)
                  val dk = dlogPrimeOrder fCtx (baseP, rhs, p)
                  val step = IntInf.* (dk, pk)
                  val curTarg' = #mul r (curTarg, powField fCtx (invBase, step))
                in
                  loop (k + 1, IntInf.+ (xk, step), IntInf.* (pk, p), curTarg')
                end
          in
            (loop (0, zeroI, oneI, target), pe)
          end
        val congruences = List.map solvePrimePow factors
        fun combine ([], curR, _) = curR
          | combine ((r2, m2) :: rest, r1, m1) =
              let
                val {u, ...} = FactorInt.gcdExt (m1, m2)
                val diff = IntInf.mod (IntInf.- (r2, r1), m2)
                val k = IntInf.mod (IntInf.* (diff, u), m2)
                val m12 = IntInf.* (m1, m2)
                val r12 = IntInf.mod (IntInf.+ (r1, IntInf.* (m1, k)), m12)
              in
                combine (rest, r12, m12)
              end
      in
        combine (congruences, zeroI, oneI)
      end

  (* Solve x * sigma(x) = a in F_{q^2} where a in F_q^* (sigma(x) = x^q) *)
  fun solveNormFinite (ffCtx : 'a RC.finite_field_ctx) (a : 'a) : 'a =
    let
      val fCtx = #field ffCtx
      val halfDeg = #degree ffCtx div 2
      val q = IntInf.pow (#prime ffCtx, halfDeg)
      val g = #primRoot ffCtx
      val h = powField fCtx (g, IntInf.+ (q, oneI))
      val k = dlogSubgroup fCtx (h, a, IntInf.- (q, oneI))
    in
      powField fCtx (g, k)
    end

  (* Exact rational square root test *)
  fun ratSqrtOpt (x : Q.t) : Q.t option =
    if Q.< (x, Q.zero) then NONE
    else if Q.isZero x then SOME Q.zero
    else
      let
        fun isqrtExact n =
          if n = zeroI then SOME zeroI
          else
            let
              fun go r =
                let val r' = IntInf.quot (IntInf.+ (r, IntInf.quot (n, r)), twoI) in
                  if IntInf.>= (r', r) then r else go r'
                end
              val s = go (IntInf.<< (oneI, Word.fromInt ((IntInf.log2 n) div 2 + 1)))
            in
              if IntInf.* (s, s) = n then SOME s else NONE
            end
      in
        case (isqrtExact (Q.num x), isqrtExact (Q.den x)) of
          (SOME sn, SOME sd) => SOME (Q.make (sn, sd))
        | _ => NONE
      end

  fun ratIsoOracle (g : Q.t MatCtx.mat) : Q.t vector option =
    let
      val n = Vector.length g
    in
      if n <= 1 then NONE
      else if n = 2 then
        let
          val d0 = Vector.sub (Vector.sub (g, 0), 0)
          val d1 = Vector.sub (Vector.sub (g, 1), 1)
          val ratio = Q.~ (Q./ (d0, d1))
        in
          case ratSqrtOpt ratio of
            SOME s => SOME (Vector.fromList [Q.one, s])
          | NONE => NONE
        end
      else
        let
          val rm = RatMat.fromRows g
          val (im, _) = RatMat.clearDenom rm
        in
          case QuadForm.solve im of
            QuadForm.Isotropic v => SOME (Vector.map Q.fromIntInf v)
          | QuadForm.LocalObstruction _ => NONE
        end
    end

  (* ---- Construction and validation ---- *)

  fun checkAlternating (oper : string, ctx : 'a RC.field_ctx, m : 'a MatCtx.mat) : int =
    let
      val n = squareDim (oper, m)
      val r = #ring ctx
      fun checkI i =
        if i >= n then ()
        else if not (#isZero r (Vector.sub (Vector.sub (m, i), i))) then
          E.raiseError (E.Domain, oper, "symplectic form must have zero diagonal")
        else
          let
            fun checkJ j =
              if j >= n then ()
              else
                let
                  val mij = Vector.sub (Vector.sub (m, i), j)
                  val mji = Vector.sub (Vector.sub (m, j), i)
                in
                  if not (#equal r (mij, #neg r mji)) then
                    E.raiseError (E.Domain, oper, "symplectic form must be skew-symmetric")
                  else checkJ (j + 1)
                end
          in
            checkJ (i + 1);
            checkI (i + 1)
          end
      val () = checkI 0
    in
      n
    end

  fun checkSymmetric (oper : string, ctx : 'a RC.field_ctx, m : 'a MatCtx.mat) : int =
    let
      val n = squareDim (oper, m)
      val r = #ring ctx
      fun checkI i =
        if i >= n then ()
        else
          let
            fun checkJ j =
              if j >= n then ()
              else
                if not (#equal r (Vector.sub (Vector.sub (m, i), j), Vector.sub (Vector.sub (m, j), i))) then
                  E.raiseError (E.Domain, oper, "symmetric form matrix is not symmetric")
                else checkJ (j + 1)
          in
            checkJ (i + 1);
            checkI (i + 1)
          end
      val () = checkI 0
    in
      n
    end

  fun checkHermitian (oper : string, ctx : 'a RC.field_ctx, sigma : 'a -> 'a, m : 'a MatCtx.mat) : int =
    let
      val n = squareDim (oper, m)
      val r = #ring ctx
      fun checkI i =
        if i >= n then ()
        else
          let
            fun checkJ j =
              if j >= n then ()
              else
                let
                  val mij = Vector.sub (Vector.sub (m, i), j)
                  val mji = Vector.sub (Vector.sub (m, j), i)
                in
                  if not (#equal r (mji, sigma mij)) then
                    E.raiseError (E.Domain, oper, "unitary form matrix is not Hermitian (M^T <> sigma(M))")
                  else checkJ (j + 1)
                end
          in
            checkJ i;
            checkI (i + 1)
          end
      val () = checkI 0
    in
      n
    end

  fun symplectic (ctx : 'a RC.field_ctx, mat : 'a MatCtx.mat) : 'a t =
    let val n = checkAlternating ("PolarSpace.symplectic", ctx, mat) in
      {kind = Symplectic, ctx = ctx, ffOpt = NONE, isoOracleOpt = NONE,
       sigma = fn x => x, dim = n, gram = mat, quad = mat}
    end

  fun unitary (ctx : 'a RC.field_ctx, sigma : 'a -> 'a, mat : 'a MatCtx.mat) : 'a t =
    let val n = checkHermitian ("PolarSpace.unitary", ctx, sigma, mat) in
      {kind = Unitary, ctx = ctx, ffOpt = NONE, isoOracleOpt = NONE,
       sigma = sigma, dim = n, gram = mat, quad = mat}
    end

  fun orthogonalSym (ctx : 'a RC.field_ctx, mat : 'a MatCtx.mat) : 'a t =
    let val n = checkSymmetric ("PolarSpace.orthogonalSym", ctx, mat) in
      {kind = OrthogonalSym, ctx = ctx, ffOpt = NONE, isoOracleOpt = NONE,
       sigma = fn x => x, dim = n, gram = mat, quad = mat}
    end

  fun orthogonalQuad (ctx : 'a RC.field_ctx, mat : 'a MatCtx.mat) : 'a t =
    let
      val n = squareDim ("PolarSpace.orthogonalQuad", mat)
      val qMat = canonicalUpperTri ctx mat
      val bMat = polarOfQuad ctx qMat
    in
      {kind = OrthogonalQuad, ctx = ctx, ffOpt = NONE, isoOracleOpt = NONE,
       sigma = fn x => x, dim = n, gram = bMat, quad = qMat}
    end

  fun symplecticFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : 'a t =
    let
      val ctx = #field ffCtx
      val n = checkAlternating ("PolarSpace.symplecticFinite", ctx, mat)
    in
      {kind = Symplectic, ctx = ctx, ffOpt = SOME ffCtx, isoOracleOpt = NONE,
       sigma = fn x => x, dim = n, gram = mat, quad = mat}
    end

  fun unitaryFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : 'a t =
    let
      val d = #degree ffCtx
      val () =
        if d mod 2 <> 0 then
          E.raiseError (E.Domain, "PolarSpace.unitaryFinite", "finite field degree must be even for unitary form")
        else ()
      val ctx = #field ffCtx
      val halfD = d div 2
      fun sigma x = #frobenius ffCtx (x, halfD)
      val n = checkHermitian ("PolarSpace.unitaryFinite", ctx, sigma, mat)
    in
      {kind = Unitary, ctx = ctx, ffOpt = SOME ffCtx, isoOracleOpt = NONE,
       sigma = sigma, dim = n, gram = mat, quad = mat}
    end

  fun orthogonalSymFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : 'a t =
    let
      val ctx = #field ffCtx
      val n = checkSymmetric ("PolarSpace.orthogonalSymFinite", ctx, mat)
    in
      {kind = OrthogonalSym, ctx = ctx, ffOpt = SOME ffCtx, isoOracleOpt = NONE,
       sigma = fn x => x, dim = n, gram = mat, quad = mat}
    end

  fun orthogonalQuadFinite (ffCtx : 'a RC.finite_field_ctx, mat : 'a MatCtx.mat) : 'a t =
    let
      val ctx = #field ffCtx
      val n = squareDim ("PolarSpace.orthogonalQuadFinite", mat)
      val qMat = canonicalUpperTri ctx mat
      val bMat = polarOfQuad ctx qMat
    in
      {kind = OrthogonalQuad, ctx = ctx, ffOpt = SOME ffCtx, isoOracleOpt = NONE,
       sigma = fn x => x, dim = n, gram = bMat, quad = qMat}
    end

  fun orthogonalRat (mat : RatMat.t) : Q.t t =
    let
      val m = RatMat.toRows mat
      val n = checkSymmetric ("PolarSpace.orthogonalRat", RC.ratFieldCtx, m)
    in
      {kind = OrthogonalSym, ctx = RC.ratFieldCtx, ffOpt = NONE,
       isoOracleOpt = SOME ratIsoOracle, sigma = fn x => x, dim = n, gram = m, quad = m}
    end

  (* ---- Inspection and form evaluation ---- *)

  fun kind (p : 'a t) : form_kind = #kind p
  fun field (p : 'a t) : 'a RC.field_ctx = #ctx p
  fun dimension (p : 'a t) : int = #dim p
  fun gramMatrix (p : 'a t) : 'a MatCtx.mat = #gram p
  fun quadMatrix (p : 'a t) : 'a MatCtx.mat = #quad p

  fun evalBilinear (p : 'a t, u : 'a vector, v : 'a vector) : 'a =
    if Vector.length u <> #dim p orelse Vector.length v <> #dim p then
      E.raiseError (E.DimensionMismatch, "PolarSpace.evalBilinear", "vector length differs from dimension")
    else
      evalSesqui (#ctx p) (#sigma p) (#gram p) (u, v)

  fun evalQuad (p : 'a t, v : 'a vector) : 'a =
    if Vector.length v <> #dim p then
      E.raiseError (E.DimensionMismatch, "PolarSpace.evalQuad", "vector length differs from dimension")
    else
      case #kind p of
        OrthogonalQuad => evalQuadMat (#ctx p) (#quad p) v
      | OrthogonalSym =>
          let
            val ctx = #ctx p
            val r = #ring ctx
          in
            if #characteristic r = twoI then
              E.raiseError (E.Domain, "PolarSpace.evalQuad",
                "quadratic form of OrthogonalSym requires char <> 2; use OrthogonalQuad in char 2")
            else
              let
                val bvv = evalSesqui ctx (fn x => x) (#gram p) (v, v)
                val twoF = #fromInt r twoI
              in
                #divF ctx (bvv, twoF)
              end
          end
      | _ => evalSesqui (#ctx p) (#sigma p) (#gram p) (v, v)

  (* ---- Radicals, orthogonality, isotropy ---- *)

  fun bilinearRadical (p : 'a t) : 'a VecSpace.t =
    let
      val ctx = #ctx p
      val n = #dim p
    in
      if n = 0 then VecSpace.zeroSpace (ctx, 0)
      else
        let
          val kMat = MatCtx.ker ctx (#gram p)
          val rows = List.tabulate (Vector.length kMat, fn i => Vector.sub (kMat, i))
        in
          VecSpace.fromGenerators (ctx, n, rows)
        end
    end

  (* Split Rad(B) for char-2 OrthogonalQuad into (radQVecs, anisoRadVecs). *)
  fun splitChar2QuadRadical (p : 'a t, rb : 'a VecSpace.t) : 'a vector list * 'a vector list =
    let
      val ctx = #ctx p
      val r = #ring ctx
      val bRows = VecSpace.basis rb
      val k = Vector.length bRows
      fun collect (i, zAcc, nzAcc) =
        if i >= k then (List.rev zAcc, List.rev nzAcc)
        else
          let
            val vi = Vector.sub (bRows, i)
            val qi = evalQuadMat ctx (#quad p) vi
          in
            if #isZero r qi then collect (i + 1, vi :: zAcc, nzAcc)
            else collect (i + 1, zAcc, (vi, qi) :: nzAcc)
          end
      val (zeros, nonzeros) = collect (0, [], [])
    in
      case nonzeros of
        [] => (zeros, [])
      | (v0, q0) :: rest =>
          (case #ffOpt p of
             SOME ffCtx =>
               let
                 val s0 = valOf (sqrtFiniteOpt ffCtx q0)
                 val u0 = vecScale ctx (#inv ctx s0, v0) (* Q(u0) = 1 *)
                 fun reduceRest ([], zAcc) = (List.rev zAcc, [u0])
                   | reduceRest ((vj, qj) :: rs, zAcc) =
                       let
                         val sj = valOf (sqrtFiniteOpt ffCtx qj)
                         val zj = vecAdd ctx (vj, vecScale ctx (sj, u0)) (* Q(zj) = 0 in char 2 *)
                       in
                         reduceRest (rs, zj :: zAcc)
                       end
               in
                 reduceRest (rest, List.rev zeros)
               end
           | NONE =>
               (* Generic char 2 field without finite_field_ctx: reduce equal Q-values (handles F_2 completely) *)
               let
                 fun elimPairs ([], kept, zAcc) = (List.rev zAcc, List.map #1 (List.rev kept))
                   | elimPairs ((vj, qj) :: rs, kept, zAcc) =
                       let
                         fun findEq [] = NONE
                           | findEq ((vk, qk) :: ks) =
                               if #equal r (qj, qk) then SOME vk else findEq ks
                       in
                         case findEq kept of
                           SOME vk => elimPairs (rs, kept, vecAdd ctx (vj, vk) :: zAcc)
                         | NONE => elimPairs (rs, (vj, qj) :: kept, zAcc)
                       end
               in
                 elimPairs (rest, [(v0, q0)], List.rev zeros)
               end)
    end

  fun radical (p : 'a t) : 'a VecSpace.t =
    let
      val rb = bilinearRadical p
      val ctx = #ctx p
      val r = #ring ctx
    in
      case #kind p of
        OrthogonalQuad =>
          if #characteristic r = twoI then
            let val (radQ, _) = splitChar2QuadRadical (p, rb) in
              VecSpace.fromGenerators (ctx, #dim p, radQ)
            end
          else rb
      | _ => rb
    end

  fun isNondegenerate (p : 'a t) : bool =
    VecSpace.dimension (bilinearRadical p) = 0

  fun isSingular (p : 'a t) : bool =
    VecSpace.dimension (radical p) > 0

  fun isSingularVec (p : 'a t, v : 'a vector) : bool =
    if Vector.length v <> #dim p then
      E.raiseError (E.DimensionMismatch, "PolarSpace.isSingularVec", "vector length differs from dimension")
    else if isZeroVec (#ctx p) v then false
    else
      case #kind p of
        OrthogonalQuad => #isZero (#ring (#ctx p)) (evalQuadMat (#ctx p) (#quad p) v)
      | _ => #isZero (#ring (#ctx p)) (evalBilinear (p, v, v))

  fun isIsotropicVec (p : 'a t, v : 'a vector) : bool =
    if Vector.length v <> #dim p then
      E.raiseError (E.DimensionMismatch, "PolarSpace.isIsotropicVec", "vector length differs from dimension")
    else if isZeroVec (#ctx p) v then false
    else
      case #kind p of
        OrthogonalQuad => #isZero (#ring (#ctx p)) (evalQuadMat (#ctx p) (#quad p) v)
      | _ => #isZero (#ring (#ctx p)) (evalBilinear (p, v, v))

  fun isTotallyIsotropic (p : 'a t, sub : 'a VecSpace.t) : bool =
    if VecSpace.degree sub <> #dim p then
      E.raiseError (E.DimensionMismatch, "PolarSpace.isTotallyIsotropic", "subspace degree differs from polar space")
    else
      let
        val b = VecSpace.basis sub
        val d = Vector.length b
        val isZ = #isZero (#ring (#ctx p))
        fun checkI i =
          if i >= d then true
          else
            let
              val bi = Vector.sub (b, i)
              fun checkJ j =
                if j >= d then true
                else if isZ (evalBilinear (p, bi, Vector.sub (b, j))) then checkJ (j + 1)
                else false
            in
              checkJ i andalso checkI (i + 1)
            end
      in
        checkI 0
      end

  fun isTotallySingular (p : 'a t, sub : 'a VecSpace.t) : bool =
    if not (isTotallyIsotropic (p, sub)) then false
    else
      case #kind p of
        OrthogonalQuad =>
          let
            val b = VecSpace.basis sub
            val isZ = #isZero (#ring (#ctx p))
          in
            Vector.all (fn v => isZ (evalQuadMat (#ctx p) (#quad p) v)) b
          end
      | _ => true

  fun orthComplement (p : 'a t, sub : 'a VecSpace.t) : 'a VecSpace.t =
    if VecSpace.degree sub <> #dim p then
      E.raiseError (E.DimensionMismatch, "PolarSpace.orthComplement", "subspace degree differs from polar space")
    else
      let
        val ctx = #ctx p
        val n = #dim p
        val d = VecSpace.dimension sub
      in
        if d = 0 then VecSpace.fullSpace (ctx, n)
        else
          let
            val bu = VecSpace.basis sub
            val sigma = #sigma p
            (* x * G * sigma(bu_j)^T = 0 -> columns of C are G * sigma(bu_j)^T *)
            val gram = #gram p
            val cMat = Vector.tabulate (n, fn i =>
              let val gi = Vector.sub (gram, i) in
                Vector.tabulate (d, fn j =>
                  let
                    val buj = Vector.sub (bu, j)
                    val r = #ring ctx
                    fun dot (l, acc) =
                      if l >= n then acc
                      else dot (l + 1, #add r (acc, #mul r (Vector.sub (gi, l), sigma (Vector.sub (buj, l)))))
                  in
                    dot (0, #zero r)
                  end)
              end)
            val kMat = MatCtx.ker ctx cMat
            val rows = List.tabulate (Vector.length kMat, fn i => Vector.sub (kMat, i))
          in
            VecSpace.fromGenerators (ctx, n, rows)
          end
      end

  (* ---- Witt Decomposition ---- *)

  (* Symplectic splitting of an alternating form on complement basis `wRows` *)
  fun splitSymplectic (p : 'a t, wRows : 'a vector list) : ('a vector * 'a vector) list =
    let
      val ctx = #ctx p
      val r = #ring ctx
      fun loop [] acc = List.rev acc
        | loop (x :: rest) acc =
            let
              fun findPartner ([], _) = NONE
                | findPartner (y :: ys, seen) =
                    let val c = evalBilinear (p, x, y) in
                      if not (#isZero r c) then SOME (y, c, List.rev seen @ ys)
                      else findPartner (ys, y :: seen)
                    end
            in
              case findPartner (rest, []) of
                NONE => loop rest acc
              | SOME (y0, c, others) =>
                  let
                    val y = vecScale ctx (#inv ctx c, y0) (* B(x, y) = 1, B(y, x) = -1 *)
                    fun project z =
                      let
                        val bzy = evalBilinear (p, z, y)
                        val bzx = evalBilinear (p, z, x)
                        (* z' = z - B(z, y)*x + B(z, x)*y *)
                        val z1 = vecSub ctx (z, vecScale ctx (bzy, x))
                      in
                        vecAdd ctx (z1, vecScale ctx (bzx, y))
                      end
                    val others' = List.map project others
                  in
                    loop others' ((x, y) :: acc)
                  end
            end
    in
      loop wRows []
    end

  (* Diagonalize Hermitian or odd-char symmetric form on nondegenerate basis `wRows` *)
  fun diagonalizeSesqui (p : 'a t, wRows : 'a vector list) : ('a vector * 'a) list =
    let
      val ctx = #ctx p
      val r = #ring ctx
      val sigma = #sigma p
      val isChar2 = (#characteristic r = twoI)
      fun findNonFixed () =
        case #ffOpt p of
          SOME ffCtx =>
            let
              val g = #primRoot ffCtx
              fun scan (k, cur) =
                if k > #degree ffCtx + 2 then g
                else if not (#equal r (cur, sigma cur)) then cur
                else scan (k + 1, #mul r (cur, g))
            in
              scan (1, g)
            end
        | NONE => #one r
      fun loop [] acc = List.rev acc
        | loop (vs : 'a vector list) acc =
            let
              fun findNzDiag ([], _) = NONE
                | findNzDiag (v :: rest, seen) =
                    let val d = evalBilinear (p, v, v) in
                      if not (#isZero r d) then SOME (v, d, List.rev seen @ rest)
                      else findNzDiag (rest, v :: seen)
                    end
            in
              case findNzDiag (vs, []) of
                SOME (u, du, rest) =>
                  let
                    val invD = #inv ctx du
                    fun proj z =
                      let val bzu = evalBilinear (p, z, u) in
                        if #isZero r bzu then z
                        else vecSub ctx (z, vecScale ctx (#mul r (bzu, invD), u))
                      end
                  in
                    loop (List.map proj rest) ((u, du) :: acc)
                  end
              | NONE =>
                  (* All remaining diagonal entries are zero; combine an off-diagonal nonzero pair *)
                  let
                    fun findPair [] = NONE
                      | findPair (v :: rest) =
                          let
                            fun scan [] = NONE
                              | scan (w :: ws) =
                                  let val c = evalBilinear (p, v, w) in
                                    if not (#isZero r c) then SOME (v, w, c)
                                    else scan ws
                                  end
                          in
                            case scan rest of
                              SOME res => SOME res
                            | NONE => findPair rest
                          end
                  in
                    case findPair vs of
                      NONE => List.rev acc (* Remaining vectors are in radical *)
                    | SOME (v, w, c) =>
                        let
                          val alpha =
                            if not isChar2 then
                              if #kind p = Unitary then #inv ctx (sigma c) else #one r
                            else
                              (* Char 2 Unitary: need alpha * sigma(c) + sigma(alpha) * c <> 0 *)
                              let val beta = findNonFixed () in
                                #mul r (beta, #inv ctx (sigma c))
                              end
                          val u = vecAdd ctx (v, vecScale ctx (alpha, w))
                          val du = evalBilinear (p, u, u)
                          val invD = #inv ctx du
                          fun vecEq (a, b) =
                            let
                              val eqF = #equal r
                              val ln = Vector.length a
                              fun go i =
                                if i >= ln then true
                                else if eqF (Vector.sub (a, i), Vector.sub (b, i)) then go (i + 1)
                                else false
                            in
                              ln = Vector.length b andalso go 0
                            end
                          fun replaceFirst [] = []
                            | replaceFirst (x :: xs) =
                                if vecEq (x, v) then xs
                                else x :: replaceFirst xs
                          val others = replaceFirst vs
                          fun proj z =
                            let val bzu = evalBilinear (p, z, u) in
                              if #isZero r bzu then z
                              else vecSub ctx (z, vecScale ctx (#mul r (bzu, invD), u))
                            end
                        in
                          loop (List.map proj others) ((u, du) :: acc)
                        end
                  end
            end
    in
      loop wRows []
    end

  (* Witt decomposition for Unitary (Hermitian) forms *)
  fun wittUnitary (p : 'a t, radRows : 'a vector vector, wRows : 'a vector list) : 'a witt_decomp =
    let
      val ctx = #ctx p
      val r = #ring ctx
      val sigma = #sigma p
      val diag0 = diagonalizeSesqui (p, wRows)
      fun pairDiag (xs : ('a vector * 'a) list, hypsRev : ('a vector * 'a vector) list, anisoRev : ('a vector * 'a) list)
          : ('a vector * 'a vector) list * ('a vector * 'a) list =
        case xs of
          [] => (List.rev hypsRev, List.rev anisoRev)
        | [(w0, d0)] => (List.rev hypsRev, List.rev ((w0, d0) :: anisoRev))
        | (w0, d0) :: rest =>
            let
              (* Find a partner (w1, d1) where d0 + x*sigma(x)*d1 = 0 *)
              fun findPartner ([], _) = NONE
                | findPartner ((wj, dj) :: ys, seen) =
                    let
                      val rhs = #neg r (#divF ctx (d0, dj)) (* need x*sigma(x) = rhs *)
                    in
                      if #equal r (rhs, #one r) then
                        SOME (wj, dj, #one r, List.rev seen @ ys)
                      else
                        case #ffOpt p of
                          SOME ffCtx =>
                            let val x = solveNormFinite ffCtx rhs in
                              SOME (wj, dj, x, List.rev seen @ ys)
                            end
                        | NONE => findPartner (ys, (wj, dj) :: seen)
                    end
            in
              case findPartner (rest, []) of
                NONE => pairDiag (rest, hypsRev, (w0, d0) :: anisoRev)
              | SOME (w1, d1, x, rem) =>
                  let
                    (* e = w0 + x * w1 has B(e, e) = d0 + x*sigma(x)*d1 = 0.
                       For f: we want B(e, f) = 1 and B(f, f) = 0.
                       B(e, w0) = d0 <> 0. Take f = a*w0 + b*w1 with b = gamma * a * x:
                       Actually pick alpha with alpha + sigma(alpha) = -1 (in char <> 2, alpha = -1/2;
                       in char 2, Tr(gamma) = 1 => gamma + sigma(gamma) = 1 => alpha = gamma!).
                       Wait: compute f = inv(d0) * (w0 + alpha * e)? Let's check!
                       Let u = inv(d0) * w0: B(e, u) = sigma(inv(d0)) * B(e, w0) = inv(d0) * d0 = 1 (d0 in K^sigma!).
                       And B(u, u) = inv(d0). Now set f = u + beta * e:
                       B(e, f) = B(e, u) + 0 = 1.
                       B(f, f) = B(u, u) + beta + sigma(beta) = inv(d0) + (beta + sigma(beta))!
                       So we just need beta + sigma(beta) = -inv(d0) in K^sigma! *)
                    val e = vecAdd ctx (w0, vecScale ctx (x, w1))
                    val invD0 = #inv ctx d0
                    val u = vecScale ctx (invD0, w0)
                    val negInvD0 = #neg r invD0
                    val beta =
                      if #characteristic r <> twoI then
                        #divF ctx (negInvD0, #fromInt r twoI)
                      else
                        (* Char 2: find c with c + sigma(c) <> 0, then beta = negInvD0 * c / (c + sigma(c)) *)
                        let
                          val c =
                            case #ffOpt p of
                              SOME ffCtx =>
                                let
                                  val g = #primRoot ffCtx
                                  fun findC (k, cur) =
                                    if not (#isZero r (#add r (cur, sigma cur))) then cur
                                    else if k > #degree ffCtx + 2 then g
                                    else findC (k + 1, #mul r (cur, g))
                                in
                                  findC (1, g)
                                end
                            | NONE => #one r
                          val trC = #add r (c, sigma c)
                        in
                          #mul r (negInvD0, #divF ctx (c, trC))
                        end
                    val f = vecAdd ctx (u, vecScale ctx (beta, e))
                  in
                    pairDiag (rem, (e, f) :: hypsRev, anisoRev)
                  end
            end
      val (hyps, anisoPairs) = pairDiag (diag0, [], [])
      (* Over finite fields, normalize single remaining 1D anisotropic vector to B(u, u) = 1 *)
      val anisoVecs =
        case (anisoPairs, #ffOpt p) of
          ([(u, du)], SOME ffCtx) =>
            let val x = solveNormFinite ffCtx (#inv ctx du) in
              Vector.fromList [vecScale ctx (x, u)]
            end
        | _ => Vector.fromList (List.map #1 anisoPairs)
    in
      {radical = radRows, hyperbolicPairs = hyps, anisotropic = anisoVecs}
    end

  (* Witt decomposition for char-2 OrthogonalQuad *)
  fun wittChar2Quad (p : 'a t) : 'a witt_decomp =
    let
      val ctx = #ctx p
      val r = #ring ctx
      val n = #dim p
      val rb = bilinearRadical p
      val (radQList, radAnisoList) = splitChar2QuadRadical (p, rb)
      val full = VecSpace.fullSpace (ctx, n)
      val comp = VecSpace.complement (full, rb)
      val wRows = List.tabulate (VecSpace.dimension comp, fn i => Vector.sub (VecSpace.basis comp, i))
      val sympPairs = splitSymplectic (p, wRows)
      fun evalQ v = evalQuadMat ctx (#quad p) v

      (* Local result type for reducing a symplectic plane *)
      (* Reduce a single symplectic plane (x, y) with B(x, y) = 1 *)
      fun reducePlane (x, y) : ('a vector * 'a vector) option * ('a vector * 'a vector * 'a) option =
        let
          val a = evalQ x
          val b = evalQ y
        in
          if #isZero r a then
            (SOME (x, vecAdd ctx (y, vecScale ctx (b, x))), NONE)
          else if #isZero r b then
            (SOME (y, vecAdd ctx (x, vecScale ctx (a, y))), NONE)
          else if #equal r (#add r (a, b), #one r) then
            let
              val e = vecAdd ctx (x, y)
              val f = vecAdd ctx (x, vecScale ctx (a, e))
            in
              (SOME (e, f), NONE)
            end
          else
            case #ffOpt p of
              SOME ffCtx =>
                let
                  val ab = #mul r (a, b)
                  val tr = traceChar2 ffCtx ab
                in
                  if #isZero r tr then
                    let
                      val z = solveArtinSchreierChar2 ffCtx ab
                      val rv = #divF ctx (z, a)
                      val e = vecAdd ctx (vecScale ctx (rv, x), y)
                      val f = vecAdd ctx (x, vecScale ctx (a, e))
                    in
                      (SOME (e, f), NONE)
                    end
                  else
                    (* Elliptic plane: normalize x' = a^(-1/2) x, y' = a^(1/2) y so Q(x') = 1, Q(y') = a*b *)
                    let
                      val sa = valOf (sqrtFiniteOpt ffCtx a)
                      val x' = vecScale ctx (#inv ctx sa, x)
                      val y' = vecScale ctx (sa, y)
                    in
                      (NONE, SOME (x', y', ab))
                    end
                end
            | NONE => (NONE, SOME (x, y, #mul r (a, b)))
        end

      fun classify ([], hypsRev, ellRev) = (List.rev hypsRev, List.rev ellRev)
        | classify (pl :: rest, hypsRev, ellRev) =
            (case reducePlane pl of
               (SOME h, _) => classify (rest, h :: hypsRev, ellRev)
             | (_, SOME e) => classify (rest, hypsRev, e :: ellRev)
             | _ => classify (rest, hypsRev, ellRev))

      val (hyps0, ell0) = classify (sympPairs, [], [])

      (* Pair up elliptic planes: two elliptic planes with equal Q(x) split into 2 hyperbolic planes! *)
      fun combineEll (ells, hypsRev) =
        case ells of
          (x1, y1, c1) :: (x2, y2, c2) :: rest =>
            let
              val qx1 = evalQ x1
              val qx2 = evalQ x2
            in
              if #equal r (qx1, qx2) then
                let
                  val qy1 = evalQ y1
                  val e1 = vecAdd ctx (x1, x2)
                  val f1 = vecAdd ctx (y1, vecScale ctx (qy1, e1))
                  val u1 = x2
                  val u2 = vecAdd ctx (y1, y2)
                in
                  case reducePlane (u1, u2) of
                    (SOME h2, _) => combineEll (rest, h2 :: (e1, f1) :: hypsRev)
                  | (_, SOME eRem) => combineEll (eRem :: rest, (e1, f1) :: hypsRev)
                  | _ => combineEll (rest, (e1, f1) :: hypsRev)
                end
              else
                let val (hRest, eRest) = combineEll ((x2, y2, c2) :: rest, hypsRev) in
                  (hRest, (x1, y1, c1) :: eRest)
                end
            end
        | _ => (List.rev hypsRev, ells)

      val (hyps1, ell1) = combineEll (ell0, List.rev hyps0)

      (* Combine remaining elliptic plane with radAniso vector r0 if Q(x) = Q(r0) *)
      val (hypsFinal, anisoList) =
        case (ell1, radAnisoList) of
          ([(x, y, _)], [r0]) =>
            if #equal r (evalQ x, evalQ r0) then
              let
                val qy = evalQ y
                val e = vecAdd ctx (x, r0)
                val f = vecAdd ctx (y, vecScale ctx (qy, e))
              in
                (hyps1 @ [(e, f)], [r0])
              end
            else (hyps1, [x, y, r0])
        | ([(x, y, c)], []) =>
            (* Normalize single elliptic plane over finite field to standard delta (Tr(delta) = 1) *)
            (case #ffOpt p of
               SOME ffCtx =>
                 let
                   val delta = findTraceOneChar2 ffCtx
                   val z = solveArtinSchreierChar2 ffCtx (#add r (c, delta))
                   val y' = vecAdd ctx (y, vecScale ctx (z, x))
                 in
                   (hyps1, [x, y'])
                 end
             | NONE => (hyps1, [x, y]))
        | (ells, radA) =>
            let val ellVecs = List.concat (List.map (fn (x, y, _) => [x, y]) ells) in
              (hyps1, ellVecs @ radA)
            end
    in
      {radical = Vector.fromList radQList,
       hyperbolicPairs = hypsFinal,
       anisotropic = Vector.fromList anisoList}
    end

  (* Find (x, y) in F_q^2 with d0*x^2 + d1*y^2 = target over odd finite field F_q *)
  fun solveBinaryQuadFinite (ffCtx : 'a RC.finite_field_ctx) (d0 : 'a, d1 : 'a, target : 'a) : 'a * 'a =
    let
      val fCtx = #field ffCtx
      val r = #ring fCtx
      val g = #primRoot ffCtx
      val invD1 = #inv fCtx d1
      fun tryX (x : 'a) : 'a option =
        let val rhs = #mul r (#sub r (target, #mul r (d0, #mul r (x, x))), invD1) in
          sqrtFiniteOpt ffCtx rhs
        end
    in
      case tryX (#zero r) of
        SOME y => (#zero r, y)
      | NONE =>
          let
            val limit = #maxIters MathBudget.default
            fun loop (step, x) =
              if step > limit then
                E.raiseError (E.Budget, "PolarSpace.solveBinaryQuadFinite", "exceeded search budget")
              else
                case tryX x of
                  SOME y => (x, y)
                | NONE => loop (step + 1, #mul r (x, g))
          in
            loop (0, #one r)
          end
    end

  (* Witt decomposition for odd-char OrthogonalSym and OrthogonalQuad *)
  fun wittOddOrthogonal (p : 'a t, radRows : 'a vector vector, wRows : 'a vector list) : 'a witt_decomp =
    let
      val ctx = #ctx p
      val r = #ring ctx
      val n = #dim p
      val twoF = #fromInt r twoI
      val diag0 = diagonalizeSesqui (p, wRows)

      fun mkHypFromPair (wi, di, wj, s) =
        (* e = wi + s*wj has B(e, e) = 0; f = (2*di)^(-1) * (wi - s*wj) has B(f, f) = 0, B(e, f) = 1 *)
        let
          val swj = vecScale ctx (s, wj)
          val e = vecAdd ctx (wi, swj)
          val f = vecScale ctx (#inv ctx (#mul r (twoF, di)), vecSub ctx (wi, swj))
        in
          (e, f)
        end

      fun extractPairs (xs : ('a vector * 'a) list, hypsRev : ('a vector * 'a vector) list)
          : ('a vector * 'a vector) list * ('a vector * 'a) list =
        let
          (* Step 1: scan all pairs (i, j) for -di/dj = s^2 *)
          fun find2D [] _ = NONE
            | find2D ((wi, di) :: rest) seenLeft =
                let
                  fun scan ([], _) = NONE
                    | scan ((wj, dj) :: ys, seenRight) =
                        let val ratio = #neg r (#divF ctx (di, dj)) in
                          if #equal r (ratio, #one r) then
                            SOME (mkHypFromPair (wi, di, wj, #one r),
                                  List.rev seenLeft @ List.rev seenRight @ ys)
                          else
                            case #ffOpt p of
                              SOME ffCtx =>
                                (case sqrtFiniteOpt ffCtx ratio of
                                   SOME s =>
                                     SOME (mkHypFromPair (wi, di, wj, s),
                                           List.rev seenLeft @ List.rev seenRight @ ys)
                                 | NONE => scan (ys, (wj, dj) :: seenRight))
                            | NONE => scan (ys, (wj, dj) :: seenRight)
                        end
                in
                  case scan (rest, []) of
                    SOME res => SOME res
                  | NONE => find2D rest ((wi, di) :: seenLeft)
                end
        in
          case find2D xs [] of
            SOME (hyp, rem) => extractPairs (rem, hyp :: hypsRev)
          | NONE =>
              (* Step 2: 3D splitting over odd finite fields *)
              (case (xs, #ffOpt p) of
                 ((w0, d0) :: (w1, d1) :: (w2, d2) :: rest, SOME ffCtx) =>
                   let
                     val (x, y) = solveBinaryQuadFinite ffCtx (d0, d1, #neg r d2)
                     val e = vecAdd ctx (vecAdd ctx (vecScale ctx (x, w0), vecScale ctx (y, w1)), w2)
                     val invD2 = #inv ctx d2
                     val inv2D2 = #inv ctx (#mul r (twoF, d2))
                     val f = vecSub ctx (vecScale ctx (invD2, w2), vecScale ctx (inv2D2, e))
                     (* u = (y*d1)*w0 - (x*d0)*w1 is orthogonal to <e, f> with B(u, u) = -d0*d1*d2 *)
                     val u = vecSub ctx (vecScale ctx (#mul r (y, d1), w0),
                                         vecScale ctx (#mul r (x, d0), w1))
                     val du = #neg r (#mul r (d0, #mul r (d1, d2)))
                   in
                     extractPairs ((u, du) :: rest, (e, f) :: hypsRev)
                   end
               | _ =>
                   (* Step 3: external isotropic oracle (e.g. QuadForm.solve over Q) *)
                   (case #isoOracleOpt p of
                      SOME oracle =>
                        let
                          val k = List.length xs
                        in
                          if k < 2 then (List.rev hypsRev, xs)
                          else
                            let
                              val xVec = Vector.fromList xs
                              val gDiag = Vector.tabulate (k, fn i =>
                                Vector.tabulate (k, fn j =>
                                  if i = j then #2 (Vector.sub (xVec, i)) else #zero r))
                            in
                              case oracle gDiag of
                                NONE => (List.rev hypsRev, xs)
                              | SOME cs =>
                                  let
                                    val wVecs = Vector.map #1 xVec
                                    val e = vecLinComb ctx (n, cs, wVecs)
                                    fun findNz i =
                                      if i >= k then ~1
                                      else if not (#isZero r (Vector.sub (cs, i))) then i
                                      else findNz (i + 1)
                                    val tIdx = findNz 0
                                    val (wt, dt) = Vector.sub (xVec, tIdx)
                                    val ctdt = evalBilinear (p, e, wt)
                                    val invC = #inv ctx ctdt
                                    val f = vecSub ctx (vecScale ctx (invC, wt),
                                      vecScale ctx (#divF ctx (dt, #mul r (twoF, #mul r (ctdt, ctdt))), e))
                                    fun collectRem (i, acc) =
                                      if i >= k then List.rev acc
                                      else if i = tIdx then collectRem (i + 1, acc)
                                      else
                                        let
                                          val wi = #1 (Vector.sub (xVec, i))
                                          val biF = evalBilinear (p, wi, f)
                                          val biE = evalBilinear (p, wi, e)
                                          val wi' = vecSub ctx (vecSub ctx (wi, vecScale ctx (biF, e)),
                                                                vecScale ctx (biE, f))
                                        in
                                          collectRem (i + 1, wi' :: acc)
                                        end
                                    val remDiag = diagonalizeSesqui (p, collectRem (0, []))
                                  in
                                    extractPairs (remDiag, (e, f) :: hypsRev)
                                  end
                            end
                        end
                    | NONE => (List.rev hypsRev, xs)))
        end

      val (hyps, anisoPairs) = extractPairs (diag0, [])
      (* Normalize 1D/2D anisotropic core over odd finite fields *)
      val targetNorm =
        case #kind p of
          OrthogonalQuad => twoF (* Q(u) = 1 <=> B(u, u) = 2 *)
        | _ => #one r            (* B(u, u) = 1 *)
      val anisoVecs =
        case (anisoPairs, #ffOpt p) of
          ([(w0, d0)], SOME ffCtx) =>
            (case sqrtFiniteOpt ffCtx (#divF ctx (targetNorm, d0)) of
               SOME s => Vector.fromList [vecScale ctx (s, w0)]
             | NONE =>
                 (* Non-square class: normalize to nu * targetNorm where nu = primRoot *)
                 let
                   val nu = #primRoot ffCtx
                   val s = valOf (sqrtFiniteOpt ffCtx (#divF ctx (#mul r (nu, targetNorm), d0)))
                 in
                   Vector.fromList [vecScale ctx (s, w0)]
                 end)
        | ([(w0, d0), (w1, d1)], SOME ffCtx) =>
            (* 2D anisotropic plane over odd F_q: represent targetNorm, then scale orthogonal partner to -nu*targetNorm *)
            let
              val (x, y) = solveBinaryQuadFinite ffCtx (d0, d1, targetNorm)
              val u0 = vecAdd ctx (vecScale ctx (x, w0), vecScale ctx (y, w1))
              val u1Raw = vecSub ctx (vecScale ctx (#mul r (y, d1), w0),
                                      vecScale ctx (#mul r (x, d0), w1))
              val d1Raw = evalBilinear (p, u1Raw, u1Raw)
              val nu = #primRoot ffCtx
              val want1 = #neg r (#mul r (nu, targetNorm))
              val u1 =
                case sqrtFiniteOpt ffCtx (#divF ctx (want1, d1Raw)) of
                  SOME s => vecScale ctx (s, u1Raw)
                | NONE => u1Raw
            in
              Vector.fromList [u0, u1]
            end
        | _ => Vector.fromList (List.map #1 anisoPairs)
    in
      {radical = radRows, hyperbolicPairs = hyps, anisotropic = anisoVecs}
    end

  fun wittDecomposition (p : 'a t) : 'a witt_decomp =
    let
      val ctx = #ctx p
      val r = #ring ctx
      val n = #dim p
    in
      if n = 0 then
        {radical = Vector.fromList [], hyperbolicPairs = [], anisotropic = Vector.fromList []}
      else
        case #kind p of
          OrthogonalQuad =>
            if #characteristic r = twoI then wittChar2Quad p
            else
              let
                val rad = bilinearRadical p
                val comp = VecSpace.complement (VecSpace.fullSpace (ctx, n), rad)
                val wRows = List.tabulate (VecSpace.dimension comp, fn i => Vector.sub (VecSpace.basis comp, i))
              in
                wittOddOrthogonal (p, VecSpace.basis rad, wRows)
              end
        | Symplectic =>
            let
              val rad = bilinearRadical p
              val comp = VecSpace.complement (VecSpace.fullSpace (ctx, n), rad)
              val wRows = List.tabulate (VecSpace.dimension comp, fn i => Vector.sub (VecSpace.basis comp, i))
            in
              {radical = VecSpace.basis rad,
               hyperbolicPairs = splitSymplectic (p, wRows),
               anisotropic = Vector.fromList []}
            end
        | Unitary =>
            let
              val rad = bilinearRadical p
              val comp = VecSpace.complement (VecSpace.fullSpace (ctx, n), rad)
              val wRows = List.tabulate (VecSpace.dimension comp, fn i => Vector.sub (VecSpace.basis comp, i))
            in
              wittUnitary (p, VecSpace.basis rad, wRows)
            end
        | OrthogonalSym =>
            if #characteristic r = twoI then
              (* Symmetric bilinear form in char 2: split alternating part + diagonal part via VecSpace *)
              let
                val rad = bilinearRadical p
                val comp = VecSpace.complement (VecSpace.fullSpace (ctx, n), rad)
                val ipComp = VecSpace.withInnerProduct (comp, #gram p)
              in
                case VecSpace.orthogonalBasis ipComp of
                  SOME orthB =>
                    {radical = VecSpace.basis rad, hyperbolicPairs = [], anisotropic = orthB}
                | NONE =>
                    let
                      val wRows = List.tabulate (VecSpace.dimension comp, fn i => Vector.sub (VecSpace.basis comp, i))
                    in
                      {radical = VecSpace.basis rad,
                       hyperbolicPairs = splitSymplectic (p, wRows),
                       anisotropic = Vector.fromList []}
                    end
              end
            else
              let
                val rad = bilinearRadical p
                val comp = VecSpace.complement (VecSpace.fullSpace (ctx, n), rad)
                val wRows = List.tabulate (VecSpace.dimension comp, fn i => Vector.sub (VecSpace.basis comp, i))
              in
                wittOddOrthogonal (p, VecSpace.basis rad, wRows)
              end
    end

  fun wittIndex (p : 'a t) : int =
    List.length (#hyperbolicPairs (wittDecomposition p))

  fun hyperbolicBasis (p : 'a t) : ('a vector * 'a vector) list =
    #hyperbolicPairs (wittDecomposition p)

  fun isIsotropic (p : 'a t) : bool =
    let val wd = wittDecomposition p in
      Vector.length (#radical wd) > 0 orelse not (List.null (#hyperbolicPairs wd))
    end

  fun maximalTotallyIsotropic (p : 'a t) : 'a VecSpace.t =
    let
      val wd = wittDecomposition p
      val radList = List.tabulate (Vector.length (#radical wd), fn i => Vector.sub (#radical wd, i))
      val eList = List.map #1 (#hyperbolicPairs wd)
    in
      VecSpace.fromGenerators (#ctx p, #dim p, radList @ eList)
    end

  fun arfInvariantOpt (p : 'a t) : int option =
    let
      val ctx = #ctx p
      val r = #ring ctx
    in
      case (#kind p, #ffOpt p) of
        (OrthogonalQuad, SOME ffCtx) =>
          if #characteristic r <> twoI then NONE
          else if not (isNondegenerate p) then NONE
          else
            let
              val wd = wittDecomposition p
              val aDim = Vector.length (#anisotropic wd)
            in
              if aDim = 0 then SOME 0
              else if aDim = 2 then SOME 1
              else NONE
            end
      | _ => NONE
    end

  fun formType (p : 'a t) : orth_type =
    case #kind p of
      OrthogonalSym =>
        let
          val wd = wittDecomposition p
          val aDim = Vector.length (#anisotropic wd)
        in
          if aDim = 0 then Plus
          else if aDim = 1 then Zero
          else if aDim = 2 then Minus
          else E.raiseError (E.Domain, "PolarSpace.formType",
            "orthogonal anisotropic core has dimension " ^ Int.toString aDim ^ " (> 2)")
        end
    | OrthogonalQuad =>
        let
          val wd = wittDecomposition p
          val aDim = Vector.length (#anisotropic wd)
        in
          if aDim = 0 then Plus
          else if aDim = 1 then Zero
          else if aDim = 2 then Minus
          else E.raiseError (E.Domain, "PolarSpace.formType",
            "orthogonal anisotropic core has dimension " ^ Int.toString aDim ^ " (> 2)")
        end
    | _ => E.raiseError (E.Domain, "PolarSpace.formType", "formType is only defined for orthogonal forms")

  fun transformForm (p : 'a t)
      : {transform : 'a MatCtx.mat, standardForm : 'a MatCtx.mat, formTypeOpt : orth_type option} =
    let
      val ctx = #ctx p
      val r = #ring ctx
      val wd = wittDecomposition p
      val es = List.map #1 (#hyperbolicPairs wd)
      val fsRev = List.rev (List.map #2 (#hyperbolicPairs wd))
      val anisoList = List.tabulate (Vector.length (#anisotropic wd), fn i => Vector.sub (#anisotropic wd, i))
      val radList = List.tabulate (Vector.length (#radical wd), fn i => Vector.sub (#radical wd, i))
      val pMat = Vector.fromList (es @ anisoList @ fsRev @ radList)
      val pSigT = MatCtx.transpose (mapMat (#sigma p) pMat)
      val stdForm =
        case #kind p of
          OrthogonalQuad =>
            canonicalUpperTri ctx (MatCtx.mul r (MatCtx.mul r (pMat, #quad p), pSigT))
        | _ =>
            MatCtx.mul r (MatCtx.mul r (pMat, #gram p), pSigT)
      val ftOpt =
        case #kind p of
          OrthogonalSym =>
            let val aDim = Vector.length (#anisotropic wd) in
              if aDim = 0 then SOME Plus
              else if aDim = 1 then SOME Zero
              else if aDim = 2 then SOME Minus
              else NONE
            end
        | OrthogonalQuad =>
            let val aDim = Vector.length (#anisotropic wd) in
              if aDim = 0 then SOME Plus
              else if aDim = 1 then SOME Zero
              else if aDim = 2 then SOME Minus
              else NONE
            end
        | _ => NONE
    in
      {transform = pMat, standardForm = stdForm, formTypeOpt = ftOpt}
    end

  fun isIsometryBetween (p1 : 'a t, p2 : 'a t, mat : 'a MatCtx.mat) : bool =
    let
      val ctx = #ctx p1
      val r = #ring ctx
      val n = #dim p1
    in
      #kind p1 = #kind p2 andalso #dim p2 = n andalso
      #characteristic r = #characteristic (#ring (#ctx p2)) andalso
      Vector.length mat = n andalso
      (n = 0 orelse Vector.all (fn row => Vector.length row = n) mat) andalso
      not (#isZero r (MatCtx.det ctx mat)) andalso
      let
        val mSigT = MatCtx.transpose (mapMat (#sigma p2) mat)
      in
        case #kind p1 of
          OrthogonalQuad =>
            let
              val pulled = canonicalUpperTri ctx (MatCtx.mul r (MatCtx.mul r (mat, #quad p2), mSigT))
            in
              matEqual ctx (pulled, #quad p1)
            end
        | _ =>
            let
              val pulled = MatCtx.mul r (MatCtx.mul r (mat, #gram p2), mSigT)
            in
              matEqual ctx (pulled, #gram p1)
            end
      end
    end

  fun isIsometry (p : 'a t, mat : 'a MatCtx.mat) : bool =
    isIsometryBetween (p, p, mat)
end
