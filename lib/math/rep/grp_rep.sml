(* Abstract group representations (`H103`, Magma V2.29): unified representation
   category wrapping `MathMap.hom` from any `RingCtx.group_ctx` into `GL_n(K)`
   over arbitrary exact fields `'k RingCtx.field_ctx`.

   Supports character extraction, determinant, direct sums, Kronecker tensor
   products, contragredient duals, exterior and symmetric powers, basis change,
   restriction, induction from right coset transversals, inflation, exact
   intertwining `Hom` spaces via `ModAlg`/`SparseExactCore`, faithfulness,
   finite-field `MeatAxe` irreducibility/equivalence/decomposition, and
   general-field Maschke/Wedderburn semisimple decomposition.

   Pure SML '97 with zero primitives, zero FFI, zero top-level open, and zero
   module-level mutable state.

   Implements: GRP_REP where type 'k mod_t = 'k ModAlg.t *)

structure GrpRep :> GRP_REP where type 'k mod_t = 'k ModAlg.t =
struct
  (* ---- Types ---- *)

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

  type 'k mod_t = 'k ModAlg.t

  type ('g, 'k) t = {
    gCtx : 'g RingCtx.group_ctx,
    fCtx : 'k RingCtx.field_ctx,
    deg : int,
    gens : 'g list,
    genMats : 'k MatCtx.mat list,
    hom : ('g, 'k MatCtx.mat) MathMap.hom
  }

  type ('g, 'k) rep_hom = {
    domain : ('g, 'k) t,
    codomain : ('g, 'k) t,
    matrix : 'k MatCtx.mat
  }

  type ('g, 'k) rep_decomp = {
    summands : ('g, 'k) t list,
    basis : 'k MatCtx.mat,
    multiplicities : (int * int) list
  }

  (* ---- Internal matrix helpers ---- *)

  fun zeroVec (r : 'k RingCtx.ring_ctx) (n : int) : 'k vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun unitVec (r : 'k RingCtx.ring_ctx) (n : int, idx : int) : 'k vector =
    Vector.tabulate (n, fn i => if i = idx then #one r else #zero r)

  fun zeroMat (r : 'k RingCtx.ring_ctx) (rows : int, cols : int) : 'k MatCtx.mat =
    if rows = 0 then Vector.fromList []
    else
      let val z = zeroVec r cols in
        Vector.tabulate (rows, fn _ => z)
      end

  fun idMat (r : 'k RingCtx.ring_ctx) (n : int) : 'k MatCtx.mat =
    Vector.tabulate (n, fn i => unitVec r (n, i))

  fun scaleMat (r : 'k RingCtx.ring_ctx) (c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) m

  fun isZeroMat (r : 'k RingCtx.ring_ctx) (m : 'k MatCtx.mat) : bool =
    Vector.all (fn row => Vector.all (#isZero r) row) m

  fun matEqual (r : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    let val ra = Vector.length a in
      ra = Vector.length b andalso
      let
        fun loopR i =
          if i >= ra then true
          else
            let
              val rA = Vector.sub (a, i)
              val rB = Vector.sub (b, i)
              val ca = Vector.length rA
            in
              ca = Vector.length rB andalso
              let
                fun loopC j =
                  if j >= ca then true
                  else #equal r (Vector.sub (rA, j), Vector.sub (rB, j)) andalso loopC (j + 1)
              in
                loopC 0 andalso loopR (i + 1)
              end
            end
      in
        loopR 0
      end
    end

  fun validateInvertibleSquare (oper : string, fCtx : 'k RingCtx.field_ctx, d : int, m : 'k MatCtx.mat) : unit =
    let
      val r = Vector.length m
      val () =
        if d = 0 then
          if r = 0 then ()
          else MathError.raiseError (MathError.DimensionMismatch, oper, "expected 0x0 matrix")
        else if r <> d then
          MathError.raiseError
            (MathError.DimensionMismatch, oper,
             "expected " ^ Int.toString d ^ " rows, got " ^ Int.toString r)
        else
          let
            fun chk i =
              if i >= r then ()
              else if Vector.length (Vector.sub (m, i)) <> d then
                MathError.raiseError
                  (MathError.DimensionMismatch, oper,
                   "expected " ^ Int.toString d ^ " columns")
              else chk (i + 1)
          in
            chk 0
          end
    in
      if d = 0 then ()
      else
        case MatCtx.invOpt fCtx m of
          SOME _ => ()
        | NONE =>
            MathError.raiseError (MathError.Singular, oper, "representation matrix is singular")
    end

  fun checkSameField (oper : string, f1 : 'k RingCtx.field_ctx, f2 : 'k RingCtx.field_ctx) : unit =
    if #characteristic (#ring f1) <> #characteristic (#ring f2) then
      MathError.raiseError (MathError.RingMismatch, oper, "field characteristics differ")
    else ()

  fun makeGlHom (gCtx : 'g RingCtx.group_ctx, fCtx : 'k RingCtx.field_ctx, deg : int,
                 genMats : 'k MatCtx.mat list, evalFn : 'g -> 'k MatCtx.mat)
      : ('g, 'k MatCtx.mat) MathMap.hom =
    MathMap.makeHom {
      kind = MathMap.GroupHom,
      map = MathMap.totalMap {
        domainName = #name gCtx,
        codomainName = "GL_" ^ Int.toString deg ^ "(" ^ #name (#ring fCtx) ^ ")",
        apply = evalFn,
        preimageOpt = NONE
      },
      isInjectiveOpt = NONE,
      isSurjectiveOpt = NONE,
      kernelGensOpt = NONE,
      imageGensOpt = SOME genMats
    }

  fun checkDimBudget (bdg : budget, oper : string, dimVal : IntInf.int) : int =
    let
      val lim = IntInf.min (IntInf.fromInt (#maxAlgDim bdg), IntInf.fromInt (#maxMatrixDim (#math bdg)))
    in
      if IntInf.> (dimVal, lim) then
        MathError.raiseError
          (MathError.Budget, oper,
           "representation degree " ^ IntInf.toString dimVal ^ " exceeds budget " ^ IntInf.toString lim)
      else IntInf.toInt dimVal
    end

  (* ---- Construction and inspection ---- *)

  fun fromHom (gCtx : 'g RingCtx.group_ctx, fCtx : 'k RingCtx.field_ctx, deg : int,
               gens : 'g list, hom : ('g, 'k MatCtx.mat) MathMap.hom) : ('g, 'k) t =
    let
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "GrpRep.fromHom", "degree must be >= 0")
        else ()
      val genMats = List.map (fn g => MathMap.applyHom (hom, g)) gens
      val () = List.app (fn m => validateInvertibleSquare ("GrpRep.fromHom", fCtx, deg, m)) genMats
    in
      {gCtx = gCtx, fCtx = fCtx, deg = deg, gens = gens, genMats = genMats, hom = hom}
    end

  fun fromGenImages (gCtx : 'g RingCtx.group_ctx, fCtx : 'k RingCtx.field_ctx, deg : int,
                     pairs : ('g * 'k MatCtx.mat) list, evalFn : 'g -> 'k MatCtx.mat) : ('g, 'k) t =
    let
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "GrpRep.fromGenImages", "degree must be >= 0")
        else ()
      val r = #ring fCtx
      val gens = List.map #1 pairs
      val genMats = List.map #2 pairs
      val () =
        List.app
          (fn (g, m) =>
            (validateInvertibleSquare ("GrpRep.fromGenImages", fCtx, deg, m);
             if not (matEqual r (evalFn g, m)) then
               MathError.raiseError
                 (MathError.Domain, "GrpRep.fromGenImages",
                  "evalFn disagrees with supplied generator matrix")
             else ()))
          pairs
      val hom = makeGlHom (gCtx, fCtx, deg, genMats, evalFn)
    in
      {gCtx = gCtx, fCtx = fCtx, deg = deg, gens = gens, genMats = genMats, hom = hom}
    end

  fun trivial (gCtx : 'g RingCtx.group_ctx, fCtx : 'k RingCtx.field_ctx, gens : 'g list) : ('g, 'k) t =
    let
      val oneM = idMat (#ring fCtx) 1
      val genMats = List.map (fn _ => oneM) gens
      val hom = makeGlHom (gCtx, fCtx, 1, genMats, fn _ => oneM)
    in
      {gCtx = gCtx, fCtx = fCtx, deg = 1, gens = gens, genMats = genMats, hom = hom}
    end

  fun fromLinearChar (gCtx : 'g RingCtx.group_ctx, fCtx : 'k RingCtx.field_ctx,
                      gens : 'g list, chi : 'g -> 'k) : ('g, 'k) t =
    let
      val r = #ring fCtx
      val () =
        List.app
          (fn g =>
            if #isZero r (chi g) then
              MathError.raiseError
                (MathError.Domain, "GrpRep.fromLinearChar",
                 "linear character vanishes on a generator")
            else ())
          gens
      fun evalFn g = Vector.fromList [Vector.fromList [chi g]]
      val genMats = List.map evalFn gens
      val hom = makeGlHom (gCtx, fCtx, 1, genMats, evalFn)
    in
      {gCtx = gCtx, fCtx = fCtx, deg = 1, gens = gens, genMats = genMats, hom = hom}
    end

  fun permMatrix (r : 'k RingCtx.ring_ctx) (deg : int, p : Perm.t) : 'k MatCtx.mat =
    if Perm.degree p <> deg then
      MathError.raiseError
        (MathError.DimensionMismatch, "GrpRep.permutationRep",
         "permutation degree mismatch")
    else if deg = 0 then Vector.fromList []
    else
      Vector.tabulate (deg, fn i => unitVec r (deg, Perm.apply (p, i + 1) - 1))

  fun permutationRep (fCtx : 'k RingCtx.field_ctx, deg : int, gens : Perm.t list) : (Perm.t, 'k) t =
    let
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "GrpRep.permutationRep", "degree must be >= 0")
        else ()
      val r = #ring fCtx
      val gCtx = Perm.groupCtx deg
      fun evalFn p = permMatrix r (deg, p)
      val genMats = List.map evalFn gens
      val hom = makeGlHom (gCtx, fCtx, deg, genMats, evalFn)
    in
      {gCtx = gCtx, fCtx = fCtx, deg = deg, gens = gens, genMats = genMats, hom = hom}
    end

  fun regularRep (bdg : budget) (gCtx : 'g RingCtx.group_ctx, fCtx : 'k RingCtx.field_ctx, gens : 'g list)
      : (('g, 'k) t, 'g list) MathError.decision =
    let
      val lim = Int.min (#maxGroupOrder bdg, Int.min (#maxAlgDim bdg, #maxMatrixDim (#math bdg)))
      val idG = #identity gCtx
      val mulG = #mul gCtx
      val cmpG = #compare gCtx
      val genVec = Vector.fromList gens
      val ng = Vector.length genVec
      datatype 'a tree = Empty | Node of 'a tree * ('g * 'a) * 'a tree * int
      fun ht Empty = 0 | ht (Node (_, _, _, h)) = h
      fun mk (l, kv, r) = Node (l, kv, r, 1 + Int.max (ht l, ht r))
      fun bal (l, kv, r) =
        let val d = ht l - ht r in
          if d > 1 then
            (case l of
               Node (ll, lkv, lr, _) =>
                 if ht ll >= ht lr then mk (ll, lkv, mk (lr, kv, r))
                 else (case lr of Node (lrl, lrkv, lrr, _) => mk (mk (ll, lkv, lrl), lrkv, mk (lrr, kv, r)) | Empty => mk (l, kv, r))
             | Empty => mk (l, kv, r))
          else if d < ~1 then
            (case r of
               Node (rl, rkv, rr, _) =>
                 if ht rr >= ht rl then mk (mk (l, kv, rl), rkv, rr)
                 else (case rl of Node (rll, rlkv, rlr, _) => mk (mk (l, kv, rll), rlkv, mk (rlr, rkv, rr)) | Empty => mk (l, kv, r))
             | Empty => mk (l, kv, r))
          else mk (l, kv, r)
        end
      fun mFind (Empty, _) = NONE
        | mFind (Node (l, (k, v), r, _), x) =
            (case cmpG (x, k) of LESS => mFind (l, x) | GREATER => mFind (r, x) | EQUAL => SOME v)
      fun mIns (Empty, k, v) = Node (Empty, (k, v), Empty, 1)
        | mIns (Node (l, (k0, v0), r, _), k, v) =
            (case cmpG (k, k0) of
               LESS => bal (mIns (l, k, v), (k0, v0), r)
             | GREATER => bal (l, (k0, v0), mIns (r, k, v))
             | EQUAL => mk (l, (k, v), r))
      fun bfs (front, back, mp, eltsRev, cnt) =
        case (front, back) of
          ([], []) => SOME (Vector.fromList (List.rev eltsRev), mp)
        | ([], _) => bfs (List.rev back, [], mp, eltsRev, cnt)
        | (u :: rest, _) =>
            let
              fun tryG (gi, bk, mCur, eRev, cCur) =
                if gi >= ng then bfs (rest, bk, mCur, eRev, cCur)
                else
                  let val v = mulG (u, Vector.sub (genVec, gi)) in
                    case mFind (mCur, v) of
                      SOME _ => tryG (gi + 1, bk, mCur, eRev, cCur)
                    | NONE =>
                        if cCur >= lim then NONE
                        else tryG (gi + 1, v :: bk, mIns (mCur, v, cCur), v :: eRev, cCur + 1)
                  end
            in
              tryG (0, back, mp, eltsRev, cnt)
            end
    in
      if lim < 1 then
        MathError.Undetermined {reason = "group order exceeds budget", partial = []}
      else
        case bfs ([idG], [], mIns (Empty, idG, 0), [idG], 1) of
          NONE =>
            MathError.Undetermined
              {reason = "group order exceeds budget " ^ Int.toString lim,
               partial = idG :: gens}
        | SOME (elts, mp) =>
            let
              val n = Vector.length elts
              val r = #ring fCtx
              fun evalFn g =
                Vector.tabulate (n, fn i =>
                  let val img = mulG (Vector.sub (elts, i), g) in
                    case mFind (mp, img) of
                      SOME j => unitVec r (n, j)
                    | NONE =>
                        MathError.raiseError
                          (MathError.Domain, "GrpRep.regularRep",
                           "element does not belong to regular group")
                  end)
              val genMats = List.map evalFn gens
              val hom = makeGlHom (gCtx, fCtx, n, genMats, evalFn)
            in
              MathError.Decided {gCtx = gCtx, fCtx = fCtx, deg = n, gens = gens, genMats = genMats, hom = hom}
            end
    end

  fun groupCtx (rep : ('g, 'k) t) : 'g RingCtx.group_ctx = #gCtx rep
  fun fieldCtx (rep : ('g, 'k) t) : 'k RingCtx.field_ctx = #fCtx rep
  fun degree (rep : ('g, 'k) t) : int = #deg rep
  fun generators (rep : ('g, 'k) t) : 'g list = #gens rep
  fun genImages (rep : ('g, 'k) t) : 'k MatCtx.mat list = #genMats rep
  fun toHom (rep : ('g, 'k) t) : ('g, 'k MatCtx.mat) MathMap.hom = #hom rep
  fun eval (rep : ('g, 'k) t, g : 'g) : 'k MatCtx.mat = MathMap.applyHom (#hom rep, g)

  fun toModAlg (rep : ('g, 'k) t) : 'k mod_t =
    ModAlg.fromGroupActionMatrices (#fCtx rep, #deg rep, #genMats rep)

  fun verifyHomOn (rep : ('g, 'k) t, sample : 'g list) : bool =
    let
      val gCtx = #gCtx rep
      val r = #ring (#fCtx rep)
      val d = #deg rep
      val idOk = matEqual r (eval (rep, #identity gCtx), idMat r d)
    in
      idOk andalso
      List.all
        (fn x =>
          let val mx = eval (rep, x) in
            List.all
              (fn y =>
                let
                  val my = eval (rep, y)
                  val mxy = eval (rep, #mul gCtx (x, y))
                  val prod = if d = 0 then Vector.fromList [] else MatCtx.mul r (mx, my)
                in
                  matEqual r (mxy, prod)
                end)
              sample
          end)
        sample
    end

  (* ---- Character extraction and representation operations ---- *)

  fun traceMat (r : 'k RingCtx.ring_ctx) (m : 'k MatCtx.mat) : 'k =
    let
      val d = Vector.length m
      fun go (i, acc) =
        if i >= d then acc
        else go (i + 1, #add r (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      go (0, #zero r)
    end

  fun character (rep : ('g, 'k) t) : 'g -> 'k =
    let val r = #ring (#fCtx rep) in
      fn g => traceMat r (eval (rep, g))
    end

  fun characterOnClasses (rep : ('g, 'k) t, classReps : 'g vector) : 'k vector =
    Vector.map (character rep) classReps

  fun determinantRep (rep : ('g, 'k) t) : ('g, 'k) t =
    let
      val fCtx = #fCtx rep
      val r = #ring fCtx
      val d = #deg rep
      fun evalDet g =
        let val detVal = if d = 0 then #one r else MatCtx.det fCtx (eval (rep, g)) in
          Vector.fromList [Vector.fromList [detVal]]
        end
      val genMats = List.map evalDet (#gens rep)
      val hom = makeGlHom (#gCtx rep, fCtx, 1, genMats, evalDet)
    in
      {gCtx = #gCtx rep, fCtx = fCtx, deg = 1, gens = #gens rep, genMats = genMats, hom = hom}
    end

  fun blockDiagMat (r : 'k RingCtx.ring_ctx) (dims : int list, mats : 'k MatCtx.mat list) : 'k MatCtx.mat =
    let val totalD = List.foldl op+ 0 dims in
      if totalD = 0 then Vector.fromList []
      else
        let
          val grid = Array.tabulate (totalD, fn _ => Array.array (totalD, #zero r))
          fun place ([], [], _) = ()
            | place (d :: ds, m :: ms, off) =
                let
                  fun copyR i =
                    if i >= d then ()
                    else
                      let
                        val sRow = Vector.sub (m, i)
                        val dRow = Array.sub (grid, off + i)
                        fun copyC j =
                          if j >= d then ()
                          else (Array.update (dRow, off + j, Vector.sub (sRow, j)); copyC (j + 1))
                      in
                        copyC 0;
                        copyR (i + 1)
                      end
                  val () = copyR 0
                in
                  place (ds, ms, off + d)
                end
            | place _ = ()
          val () = place (dims, mats, 0)
        in
          Vector.tabulate (totalD, fn i => Array.vector (Array.sub (grid, i)))
        end
    end

  fun directSum (reps : ('g, 'k) t list) : ('g, 'k) t =
    case reps of
      [] => MathError.raiseError (MathError.Domain, "GrpRep.directSum", "directSum requires at least one representation")
    | r0 :: rest =>
        let
          val gCtx = #gCtx r0
          val fCtx = #fCtx r0
          val r = #ring fCtx
          val gens = #gens r0
          val ng = List.length gens
          val () =
            List.app
              (fn rep =>
                (checkSameField ("GrpRep.directSum", fCtx, #fCtx rep);
                 if List.length (#gens rep) <> ng then
                   MathError.raiseError (MathError.Domain, "GrpRep.directSum", "generator counts differ")
                 else ()))
              rest
          val dims = List.map #deg reps
          val totalD = List.foldl op+ 0 dims
          fun evalFn g = blockDiagMat r (dims, List.map (fn rep => eval (rep, g)) reps)
          val genMats = List.map evalFn gens
          val hom = makeGlHom (gCtx, fCtx, totalD, genMats, evalFn)
        in
          {gCtx = gCtx, fCtx = fCtx, deg = totalD, gens = gens, genMats = genMats, hom = hom}
        end

  fun tensorProduct (r1 : ('g, 'k) t, r2 : ('g, 'k) t) : ('g, 'k) t =
    let
      val fCtx = #fCtx r1
      val r = #ring fCtx
      val () = checkSameField ("GrpRep.tensorProduct", fCtx, #fCtx r2)
      val deg = #deg r1 * #deg r2
      fun evalFn g =
        if deg = 0 then Vector.fromList []
        else MatCtx.kronecker r (eval (r1, g), eval (r2, g))
      val gens = #gens r1
      val genMats = List.map evalFn gens
      val hom = makeGlHom (#gCtx r1, fCtx, deg, genMats, evalFn)
    in
      {gCtx = #gCtx r1, fCtx = fCtx, deg = deg, gens = gens, genMats = genMats, hom = hom}
    end

  fun dual (rep : ('g, 'k) t) : ('g, 'k) t =
    let
      val fCtx = #fCtx rep
      val d = #deg rep
      fun evalFn g =
        if d = 0 then Vector.fromList []
        else
          case MatCtx.invOpt fCtx (eval (rep, g)) of
            SOME invM => MatCtx.transpose invM
          | NONE => MathError.raiseError (MathError.Singular, "GrpRep.dual", "representation matrix is singular")
      val genMats = List.map evalFn (#gens rep)
      val hom = makeGlHom (#gCtx rep, fCtx, d, genMats, evalFn)
    in
      {gCtx = #gCtx rep, fCtx = fCtx, deg = d, gens = #gens rep, genMats = genMats, hom = hom}
    end

  fun exteriorPower (bdg : budget) (rep : ('g, 'k) t, k : int) : ('g, 'k) t =
    let
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "GrpRep.exteriorPower", "power k must be >= 0")
        else ()
      val fCtx = #fCtx rep
      val r = #ring fCtx
      val n = #deg rep
    in
      if k = 0 then trivial (#gCtx rep, fCtx, #gens rep)
      else if k > n then
        let
          fun evalFn _ = Vector.fromList []
          val genMats = List.map (fn _ => Vector.fromList []) (#gens rep)
          val hom = makeGlHom (#gCtx rep, fCtx, 0, genMats, evalFn)
        in
          {gCtx = #gCtx rep, fCtx = fCtx, deg = 0, gens = #gens rep, genMats = genMats, hom = hom}
        end
      else if k = 1 then rep
      else
        let
          val outDeg = checkDimBudget (bdg, "GrpRep.exteriorPower", Comb.binomial (IntInf.fromInt n, k))
          fun evalFn g =
            let
              val m1 = ModAlg.fromGroupActionMatrices (fCtx, n, [eval (rep, g)])
              val mk = ModAlg.exteriorPower bdg (m1, k)
            in
              List.hd (ModAlg.actionMatrices mk)
            end
          val genMats = List.map evalFn (#gens rep)
          val hom = makeGlHom (#gCtx rep, fCtx, outDeg, genMats, evalFn)
        in
          {gCtx = #gCtx rep, fCtx = fCtx, deg = outDeg, gens = #gens rep, genMats = genMats, hom = hom}
        end
    end

  fun symmetricPower (bdg : budget) (rep : ('g, 'k) t, k : int) : ('g, 'k) t =
    let
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "GrpRep.symmetricPower", "power k must be >= 0")
        else ()
      val fCtx = #fCtx rep
      val n = #deg rep
    in
      if k = 0 then trivial (#gCtx rep, fCtx, #gens rep)
      else if n = 0 then
        let
          fun evalFn _ = Vector.fromList []
          val genMats = List.map (fn _ => Vector.fromList []) (#gens rep)
          val hom = makeGlHom (#gCtx rep, fCtx, 0, genMats, evalFn)
        in
          {gCtx = #gCtx rep, fCtx = fCtx, deg = 0, gens = #gens rep, genMats = genMats, hom = hom}
        end
      else if k = 1 then rep
      else
        let
          val outDeg = checkDimBudget (bdg, "GrpRep.symmetricPower", Comb.binomial (IntInf.fromInt (n + k - 1), k))
          fun evalFn g =
            let
              val m1 = ModAlg.fromGroupActionMatrices (fCtx, n, [eval (rep, g)])
              val mk = ModAlg.symmetricPower bdg (m1, k)
            in
              List.hd (ModAlg.actionMatrices mk)
            end
          val genMats = List.map evalFn (#gens rep)
          val hom = makeGlHom (#gCtx rep, fCtx, outDeg, genMats, evalFn)
        in
          {gCtx = #gCtx rep, fCtx = fCtx, deg = outDeg, gens = #gens rep, genMats = genMats, hom = hom}
        end
    end

  fun changeBasis (rep : ('g, 'k) t, p : 'k MatCtx.mat) : ('g, 'k) t =
    let
      val fCtx = #fCtx rep
      val r = #ring fCtx
      val d = #deg rep
      val () = validateInvertibleSquare ("GrpRep.changeBasis", fCtx, d, p)
    in
      if d = 0 then rep
      else
        let
          val pInv =
            case MatCtx.invOpt fCtx p of
              SOME invM => invM
            | NONE => MathError.raiseError (MathError.Singular, "GrpRep.changeBasis", "basis matrix singular")
          fun evalFn g = MatCtx.mul r (MatCtx.mul r (p, eval (rep, g)), pInv)
          val genMats = List.map evalFn (#gens rep)
          val hom = makeGlHom (#gCtx rep, fCtx, d, genMats, evalFn)
        in
          {gCtx = #gCtx rep, fCtx = fCtx, deg = d, gens = #gens rep, genMats = genMats, hom = hom}
        end
    end

  fun restrict (rep : ('g, 'k) t, subCtx : 'h RingCtx.group_ctx, subGens : 'h list, embed : 'h -> 'g)
      : ('h, 'k) t =
    let
      fun evalFn h = eval (rep, embed h)
      val genMats = List.map evalFn subGens
      val hom = makeGlHom (subCtx, #fCtx rep, #deg rep, genMats, evalFn)
    in
      {gCtx = subCtx, fCtx = #fCtx rep, deg = #deg rep, gens = subGens, genMats = genMats, hom = hom}
    end

  fun induce (bdg : budget)
      (subRep : ('h, 'k) t,
       grpCtx : 'g RingCtx.group_ctx,
       {groupGens : 'g list, cosetReps : 'g vector, inSub : 'g -> bool, toSub : 'g -> 'h})
      : ('g, 'k) t =
    let
      val fCtx = #fCtx subRep
      val r = #ring fCtx
      val d = #deg subRep
      val m = Vector.length cosetReps
      val () =
        if m <= 0 then
          MathError.raiseError (MathError.Domain, "GrpRep.induce", "cosetReps must be non-empty")
        else ()
      val totalD = checkDimBudget (bdg, "GrpRep.induce", IntInf.* (IntInf.fromInt m, IntInf.fromInt d))
      val invReps = Vector.map (#inv grpCtx) cosetReps
      fun evalFn (g : 'g) : 'k MatCtx.mat =
        if totalD = 0 then Vector.fromList []
        else
          let
            val grid = Array.tabulate (totalD, fn _ => Array.array (totalD, #zero r))
            fun fillRow a =
              if a >= m then ()
              else
                let
                  val tag = #mul grpCtx (Vector.sub (cosetReps, a), g)
                  fun findTarget (b, foundOpt) =
                    if b >= m then foundOpt
                    else
                      let val h = #mul grpCtx (tag, Vector.sub (invReps, b)) in
                        if inSub h then
                          case foundOpt of
                            NONE => findTarget (b + 1, SOME (b, h))
                          | SOME _ =>
                              MathError.raiseError
                                (MathError.Domain, "GrpRep.induce",
                                 "cosetReps are not distinct right coset representatives")
                        else findTarget (b + 1, foundOpt)
                      end
                in
                  case findTarget (0, NONE) of
                    NONE =>
                      MathError.raiseError
                        (MathError.Domain, "GrpRep.induce",
                         "cosetReps do not form a complete right transversal")
                  | SOME (b, h) =>
                      let
                        val hMat = eval (subRep, toSub h)
                        val rowOff = a * d
                        val colOff = b * d
                        fun copyR i =
                          if i >= d then ()
                          else
                            let
                              val sRow = Vector.sub (hMat, i)
                              val dRow = Array.sub (grid, rowOff + i)
                              fun copyC j =
                                if j >= d then ()
                                else (Array.update (dRow, colOff + j, Vector.sub (sRow, j)); copyC (j + 1))
                            in
                              copyC 0;
                              copyR (i + 1)
                            end
                        val () = copyR 0
                      in
                        fillRow (a + 1)
                      end
                end
            val () = fillRow 0
          in
            Vector.tabulate (totalD, fn i => Array.vector (Array.sub (grid, i)))
          end
      val genMats = List.map evalFn groupGens
      val () = List.app (fn mat => validateInvertibleSquare ("GrpRep.induce", fCtx, totalD, mat)) genMats
      val hom = makeGlHom (grpCtx, fCtx, totalD, genMats, evalFn)
    in
      {gCtx = grpCtx, fCtx = fCtx, deg = totalD, gens = groupGens, genMats = genMats, hom = hom}
    end

  fun inflate (quotRep : ('q, 'k) t, grpCtx : 'g RingCtx.group_ctx, grpGens : 'g list, proj : 'g -> 'q)
      : ('g, 'k) t =
    let
      fun evalFn g = eval (quotRep, proj g)
      val genMats = List.map evalFn grpGens
      val hom = makeGlHom (grpCtx, #fCtx quotRep, #deg quotRep, genMats, evalFn)
    in
      {gCtx = grpCtx, fCtx = #fCtx quotRep, deg = #deg quotRep, gens = grpGens, genMats = genMats, hom = hom}
    end

  (* ---- Hom spaces, equivalence, faithfulness, and decomposition ---- *)

  fun isIntertwiner (r1 : ('g, 'k) t, r2 : ('g, 'k) t, mat : 'k MatCtx.mat) : bool =
    ModAlg.isModuleHom (toModAlg r1, toModAlg r2, mat)

  fun homSpace (bdg : budget) (r1 : ('g, 'k) t, r2 : ('g, 'k) t)
      : {dim : int, basis : 'k MatCtx.mat list, toHom : 'k vector -> ('g, 'k) rep_hom} =
    let
      val hs = ModAlg.homSpace bdg (toModAlg r1, toModAlg r2)
    in
      {
        dim = #dim hs,
        basis = #basis hs,
        toHom = fn v => {domain = r1, codomain = r2, matrix = #matrix (#toHom hs v)}
      }
    end

  fun isFaithfulOn (rep : ('g, 'k) t, elements : 'g vector) : bool =
    let
      val gCtx = #gCtx rep
      val r = #ring (#fCtx rep)
      val idM = idMat r (#deg rep)
      val n = Vector.length elements
      fun chk i =
        if i >= n then true
        else
          let val g = Vector.sub (elements, i) in
            if #isIdentity gCtx g then chk (i + 1)
            else if matEqual r (eval (rep, g), idM) then false
            else chk (i + 1)
          end
    in
      chk 0
    end

  fun isIrreducibleFinite (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (mode : MathError.rand_mode) (rng : Random.gen, rep : ('g, 'k) t)
      : bool MathError.verified * Random.gen =
    MeatAxe.isIrreducible bdg ffCtx mode (rng, toModAlg rep)

  fun isEquivalentFinite (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, r1 : ('g, 'k) t, r2 : ('g, 'k) t)
      : 'k MatCtx.mat option * Random.gen =
    MeatAxe.isIsomorphic bdg ffCtx (rng, toModAlg r1, toModAlg r2)

  (* Extract sub-representation for block [off, off + subD) of basis transformation `basis` *)
  fun extractBlockRep (orig : ('g, 'k) t, basis : 'k MatCtx.mat, basisInv : 'k MatCtx.mat,
                       off : int, subD : int) : ('g, 'k) t =
    let
      val fCtx = #fCtx orig
      val r = #ring fCtx
      val d = #deg orig
      val bBlock = Vector.tabulate (subD, fn i => Vector.sub (basis, off + i))
      val cBlock =
        Vector.tabulate (d, fn i =>
          let val row = Vector.sub (basisInv, i) in
            Vector.tabulate (subD, fn j => Vector.sub (row, off + j))
          end)
      fun evalSub g =
        if subD = 0 then Vector.fromList []
        else MatCtx.mul r (MatCtx.mul r (bBlock, eval (orig, g)), cBlock)
      val genMats = List.map evalSub (#gens orig)
      val hom = makeGlHom (#gCtx orig, fCtx, subD, genMats, evalSub)
    in
      {gCtx = #gCtx orig, fCtx = fCtx, deg = subD, gens = #gens orig, genMats = genMats, hom = hom}
    end

  fun decomposeFinite (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, rep : ('g, 'k) t)
      : ('g, 'k) rep_decomp * Random.gen =
    let
      val d = #deg rep
      val fCtx = #fCtx rep
    in
      if d = 0 then
        ({summands = [], basis = Vector.fromList [], multiplicities = []}, rng)
      else
        let
          val (dec, rng1) = MeatAxe.indecomposableSummands bdg ffCtx (rng, toModAlg rep)
          val basis = #basis dec
          val basisInv =
            case MatCtx.invOpt fCtx basis of
              SOME invM => invM
            | NONE => MathError.raiseError (MathError.Singular, "GrpRep.decomposeFinite", "decomposition basis singular")
          fun buildSummands ([], _, acc) = List.rev acc
            | buildSummands (sm :: sms, off, acc) =
                let
                  val ds = ModAlg.dim sm
                  val sRep = extractBlockRep (rep, basis, basisInv, off, ds)
                in
                  buildSummands (sms, off + ds, sRep :: acc)
                end
          val summands = buildSummands (#summands dec, 0, [])
          val sumMods = Vector.fromList (#summands dec)
          val n = Vector.length sumMods
          val used = Array.array (n, false)
          fun groupMults (i, acc, g) =
            if i >= n then (List.rev acc, g)
            else if Array.sub (used, i) then groupMults (i + 1, acc, g)
            else
              let
                val () = Array.update (used, i, true)
                val mi = Vector.sub (sumMods, i)
                fun countRest (j, cnt, gr) =
                  if j >= n then (cnt, gr)
                  else if Array.sub (used, j) then countRest (j + 1, cnt, gr)
                  else
                    let val (isoOpt, gr1) = MeatAxe.isIsomorphic bdg ffCtx (gr, mi, Vector.sub (sumMods, j)) in
                      case isoOpt of
                        SOME _ => (Array.update (used, j, true); countRest (j + 1, cnt + 1, gr1))
                      | NONE => countRest (j + 1, cnt, gr1)
                    end
                val (mult, g1) = countRest (i + 1, 1, g)
              in
                groupMults (i + 1, (i, mult) :: acc, g1)
              end
          val (mults, rng2) = groupMults (0, [], rng1)
        in
          ({summands = summands, basis = basis, multiplicities = mults}, rng2)
        end
    end

  (* ---- General-field Maschke / Wedderburn semisimple decomposition ---- *)

  fun evalPolyMat (fCtx : 'k RingCtx.field_ctx)
      (poly : 'k PolyCtx.poly, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val r = #ring fCtx
      val d = Vector.length m
      val deg = PolyCtx.degree poly
    in
      if d = 0 then Vector.fromList []
      else if deg < 0 then zeroMat r (d, d)
      else
        let
          val idM = idMat r d
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = Vector.sub (poly, i)
                val acc' = MatCtx.add r (MatCtx.mul r (acc, m), scaleMat r (ci, idM))
              in
                horner (i - 1, acc')
              end
        in
          horner (deg - 1, scaleMat r (Vector.sub (poly, deg), idM))
        end
    end

  fun polyPow (r : 'k RingCtx.ring_ctx) (p : 'k PolyCtx.poly, e : int) : 'k PolyCtx.poly =
    let
      val oneP = Vector.fromList [#one r]
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then PolyCtx.mul r (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (PolyCtx.mul r (base, base), k', acc')
          end
    in
      go (p, e, oneP)
    end

  fun rrefSubspace (fCtx : 'k RingCtx.field_ctx) (d : int, rows : 'k MatCtx.mat) : 'k ModAlg.subspace =
    if d = 0 orelse Vector.length rows = 0 then
      {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = d}
    else
      let
        val {echelon, pivots, rank, ...} = MatCtx.echelonForm fCtx rows
        val basis = Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
      in
        {basis = basis, pivots = pivots, dim = rank, ambientDim = d}
      end

  fun flattenSquare (m : 'k MatCtx.mat, q : int) : 'k vector =
    Vector.tabulate (q * q, fn idx =>
      Vector.sub (Vector.sub (m, idx div q), idx mod q))

  fun decomposeMaschke (bdg : budget)
      (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      (rep : ('g, 'k) t) : ('g, 'k) rep_decomp =
    let
      val fCtx = #fCtx rep
      val r = #ring fCtx
      val d = #deg rep

      fun splitFromEndoMat (dm : int, x : 'k MatCtx.mat) : 'k MatCtx.mat option =
        let
          val cp = MatCtx.charPoly fCtx x
          val facs = factorPoly cp
        in
          case facs of
            [] => NONE
          | [_] => NONE
          | (p1, a1) :: rest =>
              let
                val g = polyPow r (p1, a1)
                val h =
                  List.foldl
                    (fn ((pi, ai), acc) => PolyCtx.mul r (acc, polyPow r (pi, ai)))
                    (Vector.fromList [#one r])
                    rest
                val {v, ...} = PolyCtx.gcdExt fCtx (g, h)
                val f = evalPolyMat fCtx (PolyCtx.mul r (v, h), x)
                val rk = MatCtx.rank fCtx f
              in
                if rk > 0 andalso rk < dm then SOME f else NONE
              end
        end

      (* Maschke G-invariant complement of proper submodule `sub` via Hom section solve *)
      fun complementSubspace (mCur : 'k mod_t, sub : 'k ModAlg.subspace) : 'k ModAlg.subspace option =
        let
          val dm = ModAlg.dim mCur
          val {quot, projection} = ModAlg.quotient (mCur, sub)
          val q = ModAlg.dim quot
          val projMat = #matrix projection
          val hs = ModAlg.homSpace bdg (quot, mCur)
          val t = #dim hs
        in
          if t = 0 orelse q = 0 then NONE
          else
            let
              val hVec = Vector.fromList (#basis hs)
              val sysMat =
                Vector.tabulate (t, fn j =>
                  flattenSquare (MatCtx.mul r (Vector.sub (hVec, j), projMat), q))
              val target = Vector.fromList [flattenSquare (idMat r q, q)]
            in
              case MatCtx.inverseImage fCtx (sysMat, target) of
                NONE => NONE
              | SOME sol =>
                  let
                    val cRow = Vector.sub (sol, 0)
                    fun sumH (j, acc) =
                      if j >= t then acc
                      else
                        let val cj = Vector.sub (cRow, j) in
                          if #isZero r cj then sumH (j + 1, acc)
                          else sumH (j + 1, MatCtx.add r (acc, scaleMat r (cj, Vector.sub (hVec, j))))
                        end
                    val sigma = sumH (0, zeroMat r (q, dm))
                    val compSub = rrefSubspace fCtx (dm, MatCtx.image fCtx sigma)
                  in
                    if #dim compSub = q then SOME compSub else NONE
                  end
            end
        end

      (* Find an exact G-invariant direct-sum splitting (s1, s2) of `curRep`, or NONE if irreducible *)
      fun findSplit (curRep : ('g, 'k) t) : ('k ModAlg.subspace * 'k ModAlg.subspace) option =
        let
          val dm = #deg curRep
          val mCur = toModAlg curRep
        in
          if dm <= 1 then NONE
          else
            let
              val endo = ModAlg.endomorphismRing bdg mCur
              val e = #dim endo
            in
              if e <= 1 then NONE
              else
                let
                  val bVec = Vector.fromList (#basis endo)
                  fun tryEndoMat x =
                    if isZeroMat r x then NONE
                    else
                      case splitFromEndoMat (dm, x) of
                        SOME f =>
                          let
                            val s1 = rrefSubspace fCtx (dm, MatCtx.image fCtx f)
                            val s2 = rrefSubspace fCtx (dm, MatCtx.image fCtx (MatCtx.subMat r (idMat r dm, f)))
                          in
                            if #dim s1 > 0 andalso #dim s2 > 0 andalso #dim s1 + #dim s2 = dm then
                              SOME (s1, s2)
                            else NONE
                          end
                      | NONE =>
                          (* Check if x is nonzero singular (e.g., nilpotent in M_2(K)) *)
                          (case MatCtx.invOpt fCtx x of
                             SOME _ => NONE
                           | NONE =>
                               let val imSub = rrefSubspace fCtx (dm, MatCtx.image fCtx x) in
                                 if #dim imSub > 0 andalso #dim imSub < dm then
                                   (case complementSubspace (mCur, imSub) of
                                      SOME comp => SOME (imSub, comp)
                                    | NONE => NONE)
                                 else NONE
                               end)
                  (* Pass 1: basis elements, pairwise sums, differences, products, commutators *)
                  fun scanList [] = NONE
                    | scanList (x :: xs) =
                        case tryEndoMat x of
                          SOME res => SOME res
                        | NONE => scanList xs
                  val pairCands =
                    let
                      fun loopI (i, acc) =
                        if i >= e then acc
                        else
                          let
                            val bi = Vector.sub (bVec, i)
                            fun loopJ (j, a) =
                              if j >= e then a
                              else
                                let
                                  val bj = Vector.sub (bVec, j)
                                  val s = MatCtx.add r (bi, bj)
                                  val diff = MatCtx.subMat r (bi, bj)
                                  val prod = MatCtx.mul r (bi, bj)
                                  val comm = MatCtx.subMat r (prod, MatCtx.mul r (bj, bi))
                                  val c2 = MatCtx.add r (bi, scaleMat r (#fromInt r (IntInf.fromInt 2), bj))
                                in
                                  loopJ (j + 1, s :: diff :: prod :: comm :: c2 :: a)
                                end
                          in
                            loopI (i + 1, loopJ (i + 1, acc))
                          end
                    in
                      loopI (0, [])
                    end
                in
                  case scanList (#basis endo) of
                    SOME res => SOME res
                  | NONE =>
                      (case scanList pairCands of
                         SOME res => SOME res
                       | NONE =>
                           (* Pass 2: Spin kernels of irreducible factors of action elements *)
                           let
                             val gens = #genMats curRep
                             val actionCands =
                               gens @
                               (case gens of
                                  g0 :: g1 :: _ =>
                                    [MatCtx.mul r (g0, g1), MatCtx.add r (g0, g1), MatCtx.subMat r (g0, g1)]
                                | _ => [])
                             fun trySpinMat [] = NONE
                               | trySpinMat (a :: restA) =
                                   let
                                     val cp = MatCtx.charPoly fCtx a
                                     val facs = factorPoly cp
                                     fun tryFac [] = NONE
                                       | tryFac ((p, _) :: restP) =
                                           let
                                             val kerRows = MatCtx.ker fCtx (evalPolyMat fCtx (p, a))
                                             val kLen = Vector.length kerRows
                                             fun tryRow i =
                                               if i >= kLen then NONE
                                               else
                                                 let val sub = ModAlg.spinVector (mCur, Vector.sub (kerRows, i)) in
                                                   if #dim sub > 0 andalso #dim sub < dm then
                                                     (case complementSubspace (mCur, sub) of
                                                        SOME comp => SOME (sub, comp)
                                                      | NONE => tryRow (i + 1))
                                                   else tryRow (i + 1)
                                                 end
                                           in
                                             case tryRow 0 of
                                               SOME res => SOME res
                                             | NONE => tryFac restP
                                           end
                                   in
                                     case tryFac facs of
                                       SOME res => SOME res
                                     | NONE => trySpinMat restA
                                   end
                           in
                             trySpinMat actionCands
                           end)
                end
            end
        end

      fun decomposeRec (curRep : ('g, 'k) t) : ('g, 'k) t list * 'k MatCtx.mat =
        let val dm = #deg curRep in
          if dm = 0 then ([], Vector.fromList [])
          else if dm = 1 then ([curRep], idMat r 1)
          else
            case findSplit curRep of
              NONE => ([curRep], idMat r dm)
            | SOME (s1, s2) =>
                let
                  val d1 = #dim s1
                  val d2 = #dim s2
                  val b1 = #basis s1
                  val b2 = #basis s2
                  val splitB =
                    Vector.tabulate (dm, fn i =>
                      if i < d1 then Vector.sub (b1, i) else Vector.sub (b2, i - d1))
                in
                  case MatCtx.invOpt fCtx splitB of
                    NONE => ([curRep], idMat r dm)
                  | SOME splitBInv =>
                      let
                        val rep1 = extractBlockRep (curRep, splitB, splitBInv, 0, d1)
                        val rep2 = extractBlockRep (curRep, splitB, splitBInv, d1, d2)
                        val (sums1, p1) = decomposeRec rep1
                        val (sums2, p2) = decomposeRec rep2
                        val rows1 = MatCtx.mul r (p1, b1)
                        val rows2 = MatCtx.mul r (p2, b2)
                        val n1 = Vector.length rows1
                        val n2 = Vector.length rows2
                        val combB =
                          Vector.tabulate (n1 + n2, fn i =>
                            if i < n1 then Vector.sub (rows1, i) else Vector.sub (rows2, i - n1))
                      in
                        (sums1 @ sums2, combB)
                      end
                end
        end
    in
      if d = 0 then
        {summands = [], basis = Vector.fromList [], multiplicities = []}
      else
        let
          val (summands, basis) = decomposeRec rep
          val sumMods = Vector.fromList (List.map toModAlg summands)
          val n = Vector.length sumMods
          val used = Array.array (n, false)
          fun groupMults (i, acc) =
            if i >= n then List.rev acc
            else if Array.sub (used, i) then groupMults (i + 1, acc)
            else
              let
                val () = Array.update (used, i, true)
                val mi = Vector.sub (sumMods, i)
                val di = ModAlg.dim mi
                fun countRest (j, cnt) =
                  if j >= n then cnt
                  else if Array.sub (used, j) orelse ModAlg.dim (Vector.sub (sumMods, j)) <> di then
                    countRest (j + 1, cnt)
                  else
                    (* By Schur's lemma, irreducibles are isomorphic iff dim Hom > 0 *)
                    if #dim (ModAlg.homSpace bdg (mi, Vector.sub (sumMods, j))) > 0 then
                      (Array.update (used, j, true); countRest (j + 1, cnt + 1))
                    else countRest (j + 1, cnt)
              in
                groupMults (i + 1, (i, countRest (i + 1, 1)) :: acc)
              end
        in
          {summands = summands, basis = basis, multiplicities = groupMults (0, [])}
        end
    end
end
