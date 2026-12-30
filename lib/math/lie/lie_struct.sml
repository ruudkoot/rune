(* de Graaf structure theory of finite-dimensional Lie algebras (`H110`):
   Jacobi validation, derived/central series, Killing form, solvable radical,
   nilradical, Cartan subalgebras, root space decomposition, Chevalley bases,
   Levi decomposition, semisimple/reductive classification, Jordan-Chevalley
   decomposition, Jacobson-Morozov `sl_2`-triples, weighted Dynkin diagrams,
   and Dynkin-Kostant / Bala-Carter nilpotent orbits.

   Implements: LIE_STRUCT where type cartan_name = Cartan.cartan_name and type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t *)
structure LieStruct :>
  LIE_STRUCT
    where type cartan_name = Cartan.cartan_name
    and type root_datum = RootDatum.t
    and type 'k lie_alg = 'k LieAlg.t =
struct
  structure RC = RingCtx
  structure E = MathError
  structure VS = VecSpace
  structure MM = MathMap
  structure Q = Rational

  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  type cartan_name = Cartan.cartan_name
  type root_datum = RootDatum.t
  type 'k lie_alg = 'k LieAlg.t
  type 'k elt = 'k vector

  type 'k root_space = {
    root : 'k vector,
    basis : 'k elt list
  }

  type 'k root_decomp = {
    cartanBasis : 'k elt list,
    rootSpaces : 'k root_space list,
    isSplit : bool
  }

  type 'k chevalley_basis = {
    posRootVecs : 'k elt vector,
    negRootVecs : 'k elt vector,
    cartanVecs : 'k elt vector,
    rootDatum : root_datum
  }

  type 'k levi_decomp = {
    radicalBasis : 'k MatCtx.mat,
    leviBasis : 'k MatCtx.mat,
    leviSubalg : 'k lie_alg,
    radicalSubalg : 'k lie_alg
  }

  type 'k sl2_triple = {
    e : 'k elt,
    h : 'k elt,
    f : 'k elt
  }

  type 'k nilpotent_orbit = {
    weightedDynkin : int vector,
    balaCarterLabel : string,
    triple : 'k sl2_triple,
    orbitDim : int,
    partitionOpt : int list option
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  (* ---- Vector, matrix, and linear-solver helpers ---- *)

  fun zeroVec (ctx : 'k RC.field_ctx, n : int) : 'k vector =
    let val z = #zero (#ring ctx) in
      Vector.tabulate (n, fn _ => z)
    end

  fun basisVec (ctx : 'k RC.field_ctx, n : int, idx : int) : 'k vector =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
    in
      Vector.tabulate (n, fn j => if j = idx then o1 else z)
    end

  fun vecIsZero (ctx : 'k RC.field_ctx) (v : 'k vector) : bool =
    Vector.all (#isZero (#ring ctx)) v

  fun vecEqual (ctx : 'k RC.field_ctx) (u : 'k vector, v : 'k vector) : bool =
    let
      val n = Vector.length u
      val eqK = #equal (#ring ctx)
      fun lp i =
        if i >= n then true
        else if eqK (Vector.sub (u, i), Vector.sub (v, i)) then lp (i + 1)
        else false
    in
      n = Vector.length v andalso lp 0
    end

  fun vecAdd (ctx : 'k RC.field_ctx) (u : 'k vector, v : 'k vector) : 'k vector =
    let val addK = #add (#ring ctx) in
      Vector.tabulate (Vector.length u, fn i => addK (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun vecSub (ctx : 'k RC.field_ctx) (u : 'k vector, v : 'k vector) : 'k vector =
    let val subK = #sub (#ring ctx) in
      Vector.tabulate (Vector.length u, fn i => subK (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun vecScale (ctx : 'k RC.field_ctx) (c : 'k, u : 'k vector) : 'k vector =
    let val mulK = #mul (#ring ctx) in
      Vector.map (fn x => mulK (c, x)) u
    end

  fun vecNeg (ctx : 'k RC.field_ctx) (u : 'k vector) : 'k vector =
    Vector.map (#neg (#ring ctx)) u

  fun matIdentity (ctx : 'k RC.field_ctx, n : int) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
    in
      Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then o1 else z))
    end

  fun matZero (ctx : 'k RC.field_ctx, rows : int, cols : int) : 'k MatCtx.mat =
    let val row = zeroVec (ctx, cols) in
      Vector.tabulate (rows, fn _ => row)
    end

  fun matNeg (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    Vector.map (vecNeg ctx) m

  fun matScale (ctx : 'k RC.field_ctx, c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    Vector.map (fn row => vecScale ctx (c, row)) m

  fun matIsZero (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat) : bool =
    Vector.all (vecIsZero ctx) m

  fun rowMulMat (ctx : 'k RC.field_ctx, v : 'k vector, m : 'k MatCtx.mat) : 'k vector =
    let
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val rows = Vector.length m
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (m, 0))
      val out = Array.array (cols, z)
      fun lp i =
        if i >= rows then ()
        else
          let val vi = Vector.sub (v, i) in
            if isZ vi then lp (i + 1)
            else
              let val mRow = Vector.sub (m, i) in
                Vector.appi (fn (j, mij) =>
                  if not (isZ mij) then
                    Array.update (out, j, addK (Array.sub (out, j), mulK (vi, mij)))
                  else ()) mRow;
                lp (i + 1)
              end
          end
      val () = lp 0
    in
      Array.vector out
    end

  fun matTraceProd (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, b : 'k MatCtx.mat) : 'k =
    let
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val n = Vector.length a
      fun lpI (i, acc) =
        if i >= n then acc
        else
          let
            val rowA = Vector.sub (a, i)
            fun lpJ (j, accJ) =
              if j >= n then accJ
              else
                let val aij = Vector.sub (rowA, j) in
                  if isZ aij then lpJ (j + 1, accJ)
                  else
                    let val bji = Vector.sub (Vector.sub (b, j), i) in
                      if isZ bji then lpJ (j + 1, accJ)
                      else lpJ (j + 1, addK (accJ, mulK (aij, bji)))
                    end
                end
          in
            lpI (i + 1, lpJ (0, acc))
          end
    in
      lpI (0, z)
    end

  fun matPow (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, e : int) : 'k MatCtx.mat =
    let
      val n = Vector.length a
      val r = #ring ctx
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then
          go (MatCtx.mul r (base, base), exp div 2, MatCtx.mul r (acc, base))
        else
          go (MatCtx.mul r (base, base), exp div 2, acc)
    in
      go (a, e, matIdentity (ctx, n))
    end

  fun isNilpotentMat (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat) : bool =
    let
      val n = Vector.length a
    in
      if n = 0 then true
      else
        let
          val r = #ring ctx
          (* Repeatedly square until power >= n or zero! *)
          fun lp (m, pwr) =
            if matIsZero (ctx, m) then true
            else if pwr >= n then false
            else lp (MatCtx.mul r (m, m), pwr * 2)
        in
          lp (a, 1)
        end
    end

  (* Fitting-0 component ker(A^n) via repeated squaring until rank stabilizes! *)
  fun fittingZeroSpace (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat) : 'k VS.t =
    let
      val n = Vector.length a
    in
      if n = 0 then VS.zeroSpace (ctx, 0)
      else
        let
          val r = #ring ctx
          fun stabilize (m, rk, pwr) =
            if rk = 0 orelse pwr >= n then m
            else
              let
                val m2 = MatCtx.mul r (m, m)
                val rk2 = MatCtx.rank ctx m2
              in
                if rk2 = rk then m
                else stabilize (m2, rk2, pwr * 2)
              end
          val stableM = stabilize (a, MatCtx.rank ctx a, 1)
          val kerMat = MatCtx.ker ctx stableM
        in
          VS.fromGenerators (ctx, n, Vector.foldr op:: [] kerMat)
        end
    end

  (* Evaluate univariate polynomial p(x) at square matrix A using Horner's scheme. *)
  fun polyEvalMat (ctx : 'k RC.field_ctx, p : 'k PolyCtx.poly, a : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val n = Vector.length a
      val d = PolyCtx.degree p
      val r = #ring ctx
      val idN = matIdentity (ctx, n)
    in
      if d < 0 then matZero (ctx, n, n)
      else
        let
          fun horner (k, acc) =
            if k < 0 then acc
            else
              let
                val c = Vector.sub (p, k)
                val term = matScale (ctx, c, idN)
                val acc' = MatCtx.add r (MatCtx.mul r (acc, a), term)
              in
                horner (k - 1, acc')
              end
        in
          horner (d - 1, matScale (ctx, Vector.sub (p, d), idN))
        end
    end

  (* Incremental Gaussian elimination solver (handles homogeneous and inhomogeneous systems). *)
  type 'k lin_solver = {
    ctx : 'k RC.field_ctx,
    numVars : int,
    pivots : ('k vector * 'k) option Array.array
  }

  fun newLinSolver (ctx : 'k RC.field_ctx, numVars : int) : 'k lin_solver =
    {
      ctx = ctx,
      numVars = numVars,
      pivots = Array.array (numVars, NONE)
    }

  fun solverAddEq (s : 'k lin_solver, rowArr : 'k Array.array, rhsVal : 'k) : bool =
    let
      val ctx = #ctx s
      val r = #ring ctx
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      val n = #numVars s
      val pivs = #pivots s

      fun reduce (col, curRhs) =
        if col >= n then isZ curRhs
        else
          let val c = Array.sub (rowArr, col) in
            if isZ c then reduce (col + 1, curRhs)
            else
              case Array.sub (pivs, col) of
                SOME (pRow, pRhs) =>
                  let
                    fun elim j =
                      if j >= n then ()
                      else
                        let val pj = Vector.sub (pRow, j) in
                          if not (isZ pj) then
                            Array.update (rowArr, j, subK (Array.sub (rowArr, j), mulK (c, pj)))
                          else ();
                          elim (j + 1)
                        end
                    val () = elim col
                  in
                    reduce (col + 1, subK (curRhs, mulK (c, pRhs)))
                  end
              | NONE =>
                  let
                    val invC = invK c
                    val normRow =
                      Vector.tabulate (n, fn j =>
                        if j < col then #zero r
                        else if j = col then #one r
                        else mulK (invC, Array.sub (rowArr, j)))
                    val () = Array.update (pivs, col, SOME (normRow, mulK (invC, curRhs)))
                  in
                    true
                  end
          end
    in
      reduce (0, rhsVal)
    end

  fun solverOneSolution (s : 'k lin_solver) : 'k vector =
    let
      val ctx = #ctx s
      val r = #ring ctx
      val z = #zero r
      val subK = #sub r
      val mulK = #mul r
      val isZ = #isZero r
      val n = #numVars s
      val pivs = #pivots s
      val v = Array.array (n, z)
      fun backSub col =
        if col < 0 then ()
        else (
          case Array.sub (pivs, col) of
            NONE => ()
          | SOME (pRow, pRhs) =>
              let
                fun sumJ (j, acc) =
                  if j >= n then acc
                  else
                    let
                      val pj = Vector.sub (pRow, j)
                      val vj = Array.sub (v, j)
                    in
                      if isZ pj orelse isZ vj then sumJ (j + 1, acc)
                      else sumJ (j + 1, subK (acc, mulK (pj, vj)))
                    end
              in
                Array.update (v, col, sumJ (col + 1, pRhs))
              end;
          backSub (col - 1)
        )
      val () = backSub (n - 1)
    in
      Array.vector v
    end

  fun solverNullspace (s : 'k lin_solver) : 'k vector list =
    let
      val ctx = #ctx s
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val subK = #sub r
      val mulK = #mul r
      val isZ = #isZero r
      val n = #numVars s
      val pivs = #pivots s
      fun freeCols (j, acc) =
        if j < 0 then acc
        else
          case Array.sub (pivs, j) of
            NONE => freeCols (j - 1, j :: acc)
          | SOME _ => freeCols (j - 1, acc)
      fun mkVec fCol =
        let
          val v = Array.array (n, z)
          val () = Array.update (v, fCol, o1)
          fun backSub col =
            if col < 0 then ()
            else (
              case Array.sub (pivs, col) of
                NONE => ()
              | SOME (pRow, _) =>
                  let
                    fun sumJ (j, acc) =
                      if j >= n then acc
                      else
                        let
                          val pj = Vector.sub (pRow, j)
                          val vj = Array.sub (v, j)
                        in
                          if isZ pj orelse isZ vj then sumJ (j + 1, acc)
                          else sumJ (j + 1, subK (acc, mulK (pj, vj)))
                        end
                  in
                    Array.update (v, col, sumJ (col + 1, z))
                  end;
              backSub (col - 1)
            )
          val () = backSub (n - 1)
        in
          Array.vector v
        end
    in
      List.map mkVec (freeCols (n - 1, []))
    end

  (* ---- Certified polynomial root finding over arbitrary `'k RingCtx.field_ctx` ---- *)

  fun trimStr (s : string) : string =
    let
      val n = String.size s
      fun skipL i = if i < n andalso Char.isSpace (String.sub (s, i)) then skipL (i + 1) else i
      fun skipR i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then skipR (i - 1) else i
      val l = skipL 0
      val r = skipR n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun parseIntInfAscii (s : string) : IntInf.int option =
    let
      val t = trimStr s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"~" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if start >= n then NONE
          else
            let
              val ten = IntInf.fromInt 10
              fun lp (i, acc) =
                if i >= n then SOME (if neg then IntInf.~ acc else acc)
                else
                  let val ch = String.sub (t, i) in
                    if Char.isDigit ch then
                      lp (i + 1, IntInf.+ (IntInf.* (acc, ten), IntInf.fromInt (Char.ord ch - Char.ord #"0")))
                    else NONE
                  end
            in
              lp (start, z0)
            end
        end
    end

  fun parseRatAscii (s : string) : Q.t option =
    let
      val t = trimStr s
      val n = String.size t
      fun findSlash i =
        if i >= n then NONE
        else if String.sub (t, i) = #"/" then SOME i
        else findSlash (i + 1)
    in
      case findSlash 0 of
        NONE =>
          (case parseIntInfAscii t of
             SOME a => SOME (Q.fromIntInf a)
           | NONE => NONE)
      | SOME idx =>
          (case (parseIntInfAscii (String.substring (t, 0, idx)),
                 parseIntInfAscii (String.substring (t, idx + 1, n - idx - 1))) of
             (SOME a, SOME b) =>
               if b = z0 then NONE else SOME (Q.make (a, b))
           | _ => NONE)
    end

  (* Certified lift of x in 'k to Rational.t: parses toString and verifies via fromRational! *)
  fun liftToRatOpt (ctx : 'k RC.field_ctx, x : 'k) : Q.t option =
    let val r = #ring ctx in
      if #characteristic r <> z0 then NONE
      else
        case parseRatAscii (#toString r x) of
          SOME q => if #equal r (x, #fromRational ctx q) then SOME q else NONE
        | NONE => NONE
    end

  (* Certified lift of x in 'k (char p > 0) to IntInf.int in [0, p): verifies via fromInt! *)
  fun liftToFpOpt (ctx : 'k RC.field_ctx, x : 'k) : IntInf.int option =
    let
      val r = #ring ctx
      val p = #characteristic r
    in
      if p = z0 then NONE
      else
        case parseIntInfAscii (#toString r x) of
          SOME a =>
            let val a' = IntInf.mod (a, p) in
              if #equal r (x, #fromInt r a') then SOME a' else NONE
            end
        | NONE => NONE
    end

  fun liftPolyToRatOpt (ctx : 'k RC.field_ctx, p : 'k PolyCtx.poly) : RatPoly.t option =
    let
      val n = Vector.length p
      fun lp (i, acc) =
        if i >= n then SOME (RatPoly.fromCoeffs (Vector.fromList (List.rev acc)))
        else
          case liftToRatOpt (ctx, Vector.sub (p, i)) of
            SOME q => lp (i + 1, q :: acc)
          | NONE => NONE
    in
      lp (0, [])
    end

  fun liftPolyToIntOpt (ctx : 'k RC.field_ctx, p : 'k PolyCtx.poly) : IntPoly.t option =
    let
      val n = Vector.length p
      fun lp (i, acc) =
        if i >= n then SOME (IntPoly.fromCoeffs (Vector.fromList (List.rev acc)))
        else
          case liftToFpOpt (ctx, Vector.sub (p, i)) of
            SOME a => lp (i + 1, a :: acc)
          | NONE => NONE
    in
      lp (0, [])
    end

  (* Find all linear roots (root, multiplicity) of nonzero polynomial p in K[x] and check if p splits completely. *)
  fun splitLinearRoots (ctx : 'k RC.field_ctx, p0 : 'k PolyCtx.poly) : ('k * int) list * bool =
    let
      val r = #ring ctx
      val p = PolyCtx.makeMonic ctx p0
      val deg = PolyCtx.degree p
      val ch = #characteristic r
      val eqK = #equal r
      val negK = #neg r
      val isZ = #isZero r
      val o1 = #one r
      val z = #zero r
    in
      if deg <= 0 then ([], true)
      else if deg = 1 then
        ([(negK (Vector.sub (p, 0)), 1)], true)
      else
        let
          (* Extract linear factor (x - root)^m repeatedly from poly q. *)
          fun divideOutRoot (q : 'k PolyCtx.poly, rt : 'k) : 'k PolyCtx.poly * int =
            let
              val lin = Vector.fromList [negK rt, o1]
              fun lp (cur, mult) =
                if PolyCtx.degree cur < 1 then (cur, mult)
                else if isZ (PolyCtx.eval r (cur, rt)) then
                  let val (quot, _) = PolyCtx.divRem ctx (cur, lin) in
                    lp (quot, mult + 1)
                  end
                else (cur, mult)
            in
              lp (q, 0)
            end

          (* Divide out small integer roots 0, +-1, ..., +-8 immediately before heavy factoring! *)
          fun peelSmallInts (q, k, acc) =
            if PolyCtx.degree q <= 1 orelse k > 8 then (q, acc)
            else
              let
                val pk = #fromInt r (IntInf.fromInt k)
                val (q1, m1) = divideOutRoot (q, pk)
                val acc1 = if m1 > 0 then (pk, m1) :: acc else acc
                val nk = #fromInt r (IntInf.fromInt (~k))
                val (q2, m2) = if k = 0 then (q1, 0) else divideOutRoot (q1, nk)
                val acc2 = if m2 > 0 then (nk, m2) :: acc1 else acc1
              in
                peelSmallInts (q2, k + 1, acc2)
              end
          val (p1, initRoots) =
            if ch = z0 then peelSmallInts (p, 0, [])
            else
              let val (p0', m0) = divideOutRoot (p, z) in
                (p0', if m0 > 0 then [(z, m0)] else [])
              end
        in
          if PolyCtx.degree p1 <= 0 then (initRoots, true)
          else if PolyCtx.degree p1 = 1 then
            ((negK (Vector.sub (p1, 0)), 1) :: initRoots, true)
          else if ch = z0 then
            (case liftPolyToRatOpt (ctx, p1) of
               SOME rp =>
                 let
                   val (_, facs) = PolyFactor.factorRatPoly rp
                   fun collect ([], acc, allLin) = (acc, allLin)
                     | collect ((f, mult) :: rest, acc, allLin) =
                         if RatPoly.degree f = 1 then
                           let val rt = #fromRational ctx (Q.~ (RatPoly.coeff (f, 0))) in
                             collect (rest, (rt, mult) :: acc, allLin)
                           end
                         else collect (rest, acc, false)
                   val (rts, allLin) = collect (facs, initRoots, true)
                 in
                   (rts, allLin)
                 end
             | NONE =>
                 (* Generic char-0 fallback: test small rational roots *)
                 let
                   fun tryCands ([], cur, acc) = (acc, PolyCtx.degree cur = 0)
                     | tryCands (c :: cs, cur, acc) =
                         if PolyCtx.degree cur <= 0 then (acc, true)
                         else if PolyCtx.degree cur = 1 then
                           ((negK (Vector.sub (cur, 0)), 1) :: acc, true)
                         else
                           let val (cur', m) = divideOutRoot (cur, c) in
                             tryCands (cs, cur', if m > 0 then (c, m) :: acc else acc)
                           end
                   val smallInts =
                     List.tabulate (41, fn i => #fromInt r (IntInf.fromInt (i - 20)))
                 in
                   tryCands (smallInts, p1, initRoots)
                 end)
          else
            (* Prime characteristic p > 0 *)
            (case liftPolyToIntOpt (ctx, p1) of
               SOME ip =>
                 let
                   val fpRoots = PolyCtx.rootsModPrime (ch, ip)
                   fun applyRts ([], cur, acc) = (acc, PolyCtx.degree cur = 0)
                     | applyRts (rtInt :: rest, cur, acc) =
                         let
                           val rt = #fromInt r rtInt
                           val (cur', m) = divideOutRoot (cur, rt)
                         in
                           applyRts (rest, cur', if m > 0 then (rt, m) :: acc else acc)
                         end
                 in
                   applyRts (fpRoots, p1, initRoots)
                 end
             | NONE =>
                 (* Small prime brute-force fallback over prime subfield *)
                 if IntInf.<= (ch, IntInf.fromInt 257) then
                   let
                     val pInt = IntInf.toInt ch
                     fun lp (k, cur, acc) =
                       if PolyCtx.degree cur <= 0 then (acc, true)
                       else if PolyCtx.degree cur = 1 then
                         ((negK (Vector.sub (cur, 0)), 1) :: acc, true)
                       else if k >= pInt then (acc, false)
                       else
                         let
                           val rt = #fromInt r (IntInf.fromInt k)
                           val (cur', m) = divideOutRoot (cur, rt)
                         in
                           lp (k + 1, cur', if m > 0 then (rt, m) :: acc else acc)
                         end
                   in
                     lp (1, p1, initRoots)
                   end
                 else (initRoots, false))
        end
    end

  (* ---- 1. Jacobi check, series, Killing form, radicals, predicates ---- *)

  fun isLieAlgebra (ctx : 'k RC.field_ctx, table : 'k vector vector vector) : bool =
    let
      val d = Vector.length table
      val r = #ring ctx
      val isZ = #isZero r
      val addK = #add r
      val mulK = #mul r
      val z = #zero r
      fun chkShape i =
        if i >= d then true
        else
          let val row = Vector.sub (table, i) in
            Vector.length row = d andalso
            let
              fun chkCol j =
                if j >= d then true
                else Vector.length (Vector.sub (row, j)) = d andalso chkCol (j + 1)
            in
              chkCol 0 andalso chkShape (i + 1)
            end
          end
    in
      if not (chkShape 0) then false
      else
        let
          fun chkSkew i =
            if i >= d then true
            else
              vecIsZero ctx (Vector.sub (Vector.sub (table, i), i)) andalso
              let
                fun chkPair j =
                  if j >= d then true
                  else
                    let
                      val vij = Vector.sub (Vector.sub (table, i), j)
                      val vji = Vector.sub (Vector.sub (table, j), i)
                      fun chkK k =
                        if k >= d then true
                        else isZ (addK (Vector.sub (vij, k), Vector.sub (vji, k))) andalso chkK (k + 1)
                    in
                      chkK 0 andalso chkPair (j + 1)
                    end
              in
                chkPair (i + 1) andalso chkSkew (i + 1)
              end
        in
          if not (chkSkew 0) then false
          else
            let
              fun vecToSp v =
                let
                  fun lp (k, acc) =
                    if k < 0 then acc
                    else
                      let val c = Vector.sub (v, k) in
                        if isZ c then lp (k - 1, acc) else lp (k - 1, (k, c) :: acc)
                      end
                in
                  lp (d - 1, [])
                end
              val spPair =
                Vector.tabulate (d, fn i =>
                  Vector.tabulate (d, fn j => vecToSp (Vector.sub (Vector.sub (table, i), j))))
              val acc = Array.array (d, z)
              fun addBr (sp, m) =
                List.app (fn (u, c) =>
                  let val spUM = Vector.sub (Vector.sub (spPair, u), m) in
                    List.app (fn (t, v) =>
                      Array.update (acc, t, addK (Array.sub (acc, t), mulK (c, v)))) spUM
                  end) sp
              fun chkJac (i, j, k) =
                if i >= d then true
                else if j >= d then chkJac (i + 1, i + 2, i + 3)
                else if k >= d then chkJac (i, j + 1, j + 2)
                else
                  let
                    val sij = Vector.sub (Vector.sub (spPair, i), j)
                    val sjk = Vector.sub (Vector.sub (spPair, j), k)
                    val ski = Vector.sub (Vector.sub (spPair, k), i)
                  in
                    if List.null sij andalso List.null sjk andalso List.null ski then
                      chkJac (i, j, k + 1)
                    else
                      let
                        fun clear t = if t >= d then () else (Array.update (acc, t, z); clear (t + 1))
                        val () = clear 0
                        val () = addBr (sij, k)
                        val () = addBr (sjk, i)
                        val () = addBr (ski, j)
                        fun ok t = if t >= d then true else isZ (Array.sub (acc, t)) andalso ok (t + 1)
                      in
                        ok 0 andalso chkJac (i, j, k + 1)
                      end
                  end
            in
              chkJac (0, 1, 2)
            end
        end
    end

  fun bracketSubspaces (l : 'k lie_alg, u : 'k VS.t, v : 'k VS.t) : 'k VS.t =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val r = #ring ctx
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      val bu = VS.basis u
      val bv = VS.basis v
      val nu = Vector.length bu
      val nv = Vector.length bv
      val pivs : 'k vector option Array.array = Array.array (d, NONE)
      val kept = Array.array (1, [])
      val cnt = Array.array (1, 0)
      fun tryAdd (vec : 'k vector) : unit =
        let
          val work = Array.tabulate (d, fn j => Vector.sub (vec, j))
          fun red col =
            if col >= d then ()
            else
              let val c = Array.sub (work, col) in
                if isZ c then red (col + 1)
                else
                  case Array.sub (pivs, col) of
                    SOME pRow =>
                      let
                        fun elim j =
                          if j >= d then ()
                          else (
                            let val pj = Vector.sub (pRow, j) in
                              if not (isZ pj) then
                                Array.update (work, j, subK (Array.sub (work, j), mulK (c, pj)))
                              else ()
                            end;
                            elim (j + 1)
                          )
                      in
                        elim col;
                        red (col + 1)
                      end
                  | NONE =>
                      let
                        val invC = invK c
                        val normRow =
                          Vector.tabulate (d, fn j =>
                            if j < col then #zero r
                            else if j = col then #one r
                            else mulK (invC, Array.sub (work, j)))
                      in
                        Array.update (pivs, col, SOME normRow);
                        Array.update (kept, 0, vec :: Array.sub (kept, 0));
                        Array.update (cnt, 0, Array.sub (cnt, 0) + 1)
                      end
              end
        in
          red 0
        end
      fun lp (i, j) =
        if Array.sub (cnt, 0) >= d orelse i >= nu then ()
        else if j >= nv then lp (i + 1, 0)
        else (
          let val br = LieAlg.bracket (l, Vector.sub (bu, i), Vector.sub (bv, j)) in
            if not (vecIsZero ctx br) then tryAdd br else ()
          end;
          lp (i, j + 1)
        )
      val () = lp (0, 0)
    in
      VS.fromGenerators (ctx, d, List.rev (Array.sub (kept, 0)))
    end

  fun derivedSeries (l : 'k lie_alg) : 'k VS.t list =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val full = VS.fullSpace (ctx, d)
      fun lp (cur, acc) =
        let
          val next = bracketSubspaces (l, cur, cur)
        in
          if VS.dimension next = VS.dimension cur then List.rev (cur :: acc)
          else lp (next, cur :: acc)
        end
    in
      lp (full, [])
    end

  fun lowerCentralSeries (l : 'k lie_alg) : 'k VS.t list =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val full = VS.fullSpace (ctx, d)
      fun lp (cur, acc) =
        let
          val next = bracketSubspaces (l, full, cur)
        in
          if VS.dimension next = VS.dimension cur then List.rev (cur :: acc)
          else lp (next, cur :: acc)
        end
    in
      lp (full, [])
    end

  fun upperCentralSeries (l : 'k lie_alg) : 'k VS.t list =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val z0Space = VS.zeroSpace (ctx, d)
      val adBasis = Vector.tabulate (d, fn j => LieAlg.adjointMatrix (l, basisVec (ctx, d, j)))

      (* Z_{k+1} = {x in L : [x, e_j] in Z_k for all j} *)
      fun nextTerm (zk : 'k VS.t) : 'k VS.t =
        if VS.dimension zk = d then zk
        else if VS.dimension zk = 0 then LieAlg.idealSpace (LieAlg.center l)
        else
          let
            val annCols = MatCtx.rightKer ctx (VS.basisMatrix zk)
            val numAnn = if Vector.length annCols = 0 then 0 else Vector.length (Vector.sub (annCols, 0))
            val solver = newLinSolver (ctx, d)
            fun addForJ j =
              if j >= d then ()
              else
                let
                  val adJ = Vector.sub (adBasis, j)
                  fun addAnn t =
                    if t >= numAnn then ()
                    else
                      let
                        val row =
                          Array.tabulate (d, fn i =>
                            let
                              val adRow = Vector.sub (adJ, i)
                              fun dot (k, acc) =
                                if k >= d then acc
                                else
                                  let
                                    val a = Vector.sub (adRow, k)
                                    val b = Vector.sub (Vector.sub (annCols, k), t)
                                  in
                                    if isZ a orelse isZ b then dot (k + 1, acc)
                                    else dot (k + 1, addK (acc, mulK (a, b)))
                                  end
                            in
                              dot (0, z)
                            end)
                        val nz =
                          let
                            fun chk i = if i >= d then false else if not (isZ (Array.sub (row, i))) then true else chk (i + 1)
                          in
                            chk 0
                          end
                        val _ = if nz then solverAddEq (solver, row, z) else true
                      in
                        addAnn (t + 1)
                      end
                in
                  addAnn 0;
                  addForJ (j + 1)
                end
            val () = addForJ 0
          in
            VS.fromGenerators (ctx, d, solverNullspace solver)
          end

      fun lp (cur, acc) =
        let val nxt = nextTerm cur in
          if VS.dimension nxt = VS.dimension cur then List.rev (cur :: acc)
          else lp (nxt, cur :: acc)
        end
    in
      lp (z0Space, [])
    end

  fun isAbelian (l : 'k lie_alg) : bool =
    let
      val ctx = LieAlg.field l
      val tbl = LieAlg.structureConstants l
      val d = LieAlg.dim l
      fun lp (i, j) =
        if i >= d then true
        else if j >= d then lp (i + 1, i + 2)
        else vecIsZero ctx (Vector.sub (Vector.sub (tbl, i), j)) andalso lp (i, j + 1)
    in
      lp (0, 1)
    end

  fun isSolvable (l : 'k lie_alg) : bool =
    VS.dimension (List.last (derivedSeries l)) = 0

  fun isNilpotent (l : 'k lie_alg) : bool =
    VS.dimension (List.last (lowerCentralSeries l)) = 0

  fun killingForm (l : 'k lie_alg) : 'k MatCtx.mat =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val ads = Vector.tabulate (d, fn i => LieAlg.adjointMatrix (l, basisVec (ctx, d, i)))
      val arr = Array.tabulate (d, fn _ => Array.array (d, #zero (#ring ctx)))
      fun fill (i, j) =
        if i >= d then ()
        else if j >= d then fill (i + 1, i + 1)
        else
          let val tr = matTraceProd (ctx, Vector.sub (ads, i), Vector.sub (ads, j)) in
            Array.update (Array.sub (arr, i), j, tr);
            if i <> j then Array.update (Array.sub (arr, j), i, tr) else ();
            fill (i, j + 1)
          end
      val () = fill (0, 0)
    in
      Vector.tabulate (d, fn i => Array.vector (Array.sub (arr, i)))
    end

  fun killingEval (l : 'k lie_alg, x : 'k elt, y : 'k elt) : 'k =
    let
      val ctx = LieAlg.field l
      val adX = LieAlg.adjointMatrix (l, x)
      val adY = LieAlg.adjointMatrix (l, y)
    in
      matTraceProd (ctx, adX, adY)
    end

  fun defaultBudgetFor (l : 'k lie_alg) : budget =
    let
      val b = LieBudget.default
      val d = LieAlg.dim l
    in
      {
        math = #math b,
        maxLieDim = Int.max (d + 16, #maxLieDim b),
        maxRoots = #maxRoots b,
        maxWeylOrder = #maxWeylOrder b,
        maxPbwDegree = #maxPbwDegree b,
        maxWeightDim = #maxWeightDim b,
        maxKlLength = #maxKlLength b,
        maxKmHeight = #maxKmHeight b
      }
    end

  (* Build subalgebra structure for a subspace already known to be a Lie subalgebra. *)
  fun subalgFromClosedSpace (l : 'k lie_alg, sp : 'k VS.t) : 'k lie_alg =
    let
      val ctx = LieAlg.field l
      val k = VS.dimension sp
      val bVecs = VS.basis sp
      val tbl =
        Vector.tabulate (k, fn i =>
          Vector.tabulate (k, fn j =>
            if i = j then zeroVec (ctx, k)
            else VS.coordinates (sp, LieAlg.bracket (l, Vector.sub (bVecs, i), Vector.sub (bVecs, j)))))
    in
      LieAlg.fromStructureConstants (defaultBudgetFor l) (ctx, tbl)
    end

  (* Largest L-invariant subspace contained inside subspace U <= L. *)
  fun largestIdealIn (l : 'k lie_alg, u : 'k VS.t) : 'k VS.t =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val r = #ring ctx
      val z = #zero r
      val addK = #add r
      val mulK = #mul r
      val isZ = #isZero r
      val adBasis = Vector.tabulate (d, fn j => LieAlg.adjointMatrix (l, basisVec (ctx, d, j)))
      fun shrink cur =
        let val s = VS.dimension cur in
          if s = 0 then cur
          else
            let
              val annCols = MatCtx.rightKer ctx (VS.basisMatrix cur)
              val numAnn = if Vector.length annCols = 0 then 0 else Vector.length (Vector.sub (annCols, 0))
              val bCur = VS.basis cur
              val solver = newLinSolver (ctx, s)
              fun addJ j =
                if j >= d then ()
                else
                  let
                    val adJ = Vector.sub (adBasis, j)
                    fun addAnn t =
                      if t >= numAnn then ()
                      else
                        let
                          val row =
                            Array.tabulate (s, fn a =>
                              let val img = rowMulMat (ctx, Vector.sub (bCur, a), adJ) in
                                let
                                  fun dot (k, acc) =
                                    if k >= d then acc
                                    else
                                      let
                                        val c1 = Vector.sub (img, k)
                                        val c2 = Vector.sub (Vector.sub (annCols, k), t)
                                      in
                                        if isZ c1 orelse isZ c2 then dot (k + 1, acc)
                                        else dot (k + 1, addK (acc, mulK (c1, c2)))
                                      end
                                in
                                  dot (0, z)
                                end
                              end)
                          val nz =
                            let fun chk a = if a >= s then false else if not (isZ (Array.sub (row, a))) then true else chk (a + 1)
                            in chk 0 end
                          val _ = if nz then solverAddEq (solver, row, z) else true
                        in
                          addAnn (t + 1)
                        end
                  in
                    addAnn 0;
                    addJ (j + 1)
                  end
              val () = addJ 0
              val solCoords = solverNullspace solver
              val nxt = VS.fromGenerators (ctx, d, List.map (fn c => VS.fromCoordinates (cur, c)) solCoords)
            in
              if VS.dimension nxt = s then cur
              else shrink nxt
            end
        end
    in
      shrink u
    end

  (* Spin an invariant subspace of a list of d x d matrices M_i generated by a single row vector v. *)
  fun spinModule (ctx : 'k RC.field_ctx, d : int, mats : 'k MatCtx.mat vector, seed : 'k vector) : 'k VS.t =
    let
      val nMats = Vector.length mats
      val r = #ring ctx
      val isZ = #isZero r
      val subK = #sub r
      val mulK = #mul r
      val invK = #inv ctx
      val pivs : 'k vector option Array.array = Array.array (d, NONE)
      fun tryAdd (v : 'k vector) : bool =
        let
          val work = Array.tabulate (d, fn j => Vector.sub (v, j))
          fun red col =
            if col >= d then false
            else
              let val c = Array.sub (work, col) in
                if isZ c then red (col + 1)
                else
                  case Array.sub (pivs, col) of
                    SOME pRow =>
                      let
                        fun elim j =
                          if j >= d then ()
                          else
                            let val pj = Vector.sub (pRow, j) in
                              if not (isZ pj) then
                                Array.update (work, j, subK (Array.sub (work, j), mulK (c, pj)))
                              else ();
                              elim (j + 1)
                            end
                      in
                        elim col;
                        red (col + 1)
                      end
                  | NONE =>
                      let
                        val invC = invK c
                        val normRow =
                          Vector.tabulate (d, fn j =>
                            if j < col then #zero r
                            else if j = col then #one r
                            else mulK (invC, Array.sub (work, j)))
                      in
                        Array.update (pivs, col, SOME normRow);
                        true
                      end
              end
        in
          red 0
        end
      val _ = tryAdd seed
      fun bfs ([], basis) = basis
        | bfs (v :: q, basis) =
            let
              fun applyAll (i, added) =
                if i >= nMats then added
                else
                  let val img = rowMulMat (ctx, v, Vector.sub (mats, i)) in
                    if tryAdd img then applyAll (i + 1, img :: added)
                    else applyAll (i + 1, added)
                  end
              val added = applyAll (0, [])
            in
              bfs (q @ List.rev added, v :: basis)
            end
    in
      VS.fromGenerators (ctx, d, bfs ([seed], []))
    end

  (* Norton / MeatAxe proper-ideal finder for centerless perfect Lie algebras (works in char 0 & char p).
     Returns SOME I for a proper nonzero ideal 0 < I < L, or NONE when proven simple! *)
  fun findProperIdealOpt (l : 'k lie_alg) : 'k VS.t option =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val r = #ring ctx
      val bdg = defaultBudgetFor l
    in
      if d <= 1 then NONE
      else
        let
          (* 1. Derived subalgebra L' *)
          val full = VS.fullSpace (ctx, d)
          val derived = bracketSubspaces (l, full, full)
        in
          if VS.dimension derived > 0 andalso VS.dimension derived < d then SOME derived
          else if VS.dimension derived = 0 then
            (* Abelian of dim >= 2: any 1D subspace is a proper ideal *)
            SOME (VS.fromGenerators (ctx, d, [basisVec (ctx, d, 0)]))
          else
            (* 2. Center Z(L) *)
            let val zSpace = LieAlg.idealSpace (LieAlg.center l) in
              if VS.dimension zSpace > 0 andalso VS.dimension zSpace < d then SOME zSpace
              else
                (* 3. Killing radical ker(kappa) *)
                let
                  val kMat = killingForm l
                  val kKer = MatCtx.ker ctx kMat
                  val kRad = VS.fromGenerators (ctx, d, Vector.foldr op:: [] kKer)
                in
                  if VS.dimension kRad > 0 andalso VS.dimension kRad < d then SOME kRad
                  else
                    (* 4. Fast check for split semisimple Chevalley algebras with rootDatumOpt *)
                    let
                      val fastChevOpt =
                        if #characteristic r = z0 andalso VS.dimension kRad = 0 then
                          case LieAlg.rootDatumOpt l of
                            SOME rd =>
                              if RootDatum.isSemisimple rd andalso RootDatum.isSplit rd then
                                if Cartan.isIrreducible (RootDatum.cartan rd) then SOME NONE
                                else
                                  let
                                    val ads0 = Vector.tabulate (d, fn i => LieAlg.adjointMatrix (l, basisVec (ctx, d, i)))
                                    val sp0 = spinModule (ctx, d, ads0, basisVec (ctx, d, 0))
                                  in
                                    if VS.dimension sp0 > 0 andalso VS.dimension sp0 < d then SOME (SOME sp0)
                                    else NONE
                                  end
                              else NONE
                          | NONE => NONE
                        else NONE
                    in
                      case fastChevOpt of
                        SOME res => res
                      | NONE =>
                          (* 5. Norton's Irreducibility Test on adjoint matrices {ad_{e_i}} using minPoly *)
                          let
                            val ads = Vector.tabulate (d, fn i => LieAlg.adjointMatrix (l, basisVec (ctx, d, i)))
                            val adsT = Vector.map MatCtx.transpose ads
                            fun testMat (m : 'k MatCtx.mat) : (bool * 'k VS.t option) =
                              let
                                val mp = MatCtx.minPoly ctx m
                                val (rts, _) = splitLinearRoots (ctx, mp)
                                fun tryEigen [] = (false, NONE)
                                  | tryEigen ((rt, _) :: rest) =
                                      let
                                        val bMat = MatCtx.subMat r (m, matScale (ctx, rt, matIdentity (ctx, d)))
                                        val kerRows = MatCtx.ker ctx bMat
                                        val nullDim = Vector.length kerRows
                                      in
                                        if nullDim = 0 orelse nullDim = d then tryEigen rest
                                        else
                                          let
                                            fun testKer i =
                                              if i >= nullDim then NONE
                                              else
                                                let val sp = spinModule (ctx, d, ads, Vector.sub (kerRows, i)) in
                                                  if VS.dimension sp > 0 andalso VS.dimension sp < d then SOME sp
                                                  else testKer (i + 1)
                                                end
                                          in
                                            case testKer 0 of
                                              SOME sp => (false, SOME sp)
                                            | NONE =>
                                                let
                                                  val kerTRows = MatCtx.ker ctx (MatCtx.transpose bMat)
                                                  fun testDual i =
                                                    if i >= Vector.length kerTRows then NONE
                                                    else
                                                      let val uDual = spinModule (ctx, d, adsT, Vector.sub (kerTRows, i)) in
                                                        if VS.dimension uDual > 0 andalso VS.dimension uDual < d then
                                                          let
                                                            val ortho = MatCtx.ker ctx (MatCtx.transpose (VS.basisMatrix uDual))
                                                            val sp = VS.fromGenerators (ctx, d, Vector.foldr op:: [] ortho)
                                                          in
                                                            if VS.dimension sp > 0 andalso VS.dimension sp < d then SOME sp
                                                            else testDual (i + 1)
                                                          end
                                                        else testDual (i + 1)
                                                      end
                                                in
                                                  case testDual 0 of
                                                    SOME sp => (false, SOME sp)
                                                  | NONE =>
                                                      if nullDim = 1 then (true, NONE)
                                                      else tryEigen rest
                                                end
                                          end
                                      end
                              in
                                tryEigen rts
                              end

                            val cands1 = List.tabulate (d, fn i => Vector.sub (ads, i))
                            fun scan [] = (false, NONE)
                              | scan (m :: ms) =
                                  (case testMat m of
                                     (true, NONE) => (true, NONE)
                                   | (_, SOME sp) => (false, SOME sp)
                                   | (false, NONE) => scan ms)
                          in
                            case scan cands1 of
                              (true, NONE) => NONE
                            | (_, SOME sp) => SOME sp
                            | (false, NONE) =>
                                (* 6. Centroid C(L) fallback for small-dim non-split algebras, plus random Norton probes *)
                                let
                                  fun tryCentroid () =
                                    if d > 24 then NONE
                                    else
                                      let
                                        val cent = GenAlg.centroid (LieAlg.toGenAlg l)
                                        fun checkCent [] = NONE
                                          | checkCent (t :: ts) =
                                              let
                                                val kerT = MatCtx.ker ctx t
                                                val kSp = VS.fromGenerators (ctx, d, Vector.foldr op:: [] kerT)
                                              in
                                                if VS.dimension kSp > 0 andalso VS.dimension kSp < d then SOME kSp
                                                else
                                                  let
                                                    val mp = MatCtx.minPoly ctx t
                                                    val (rts, _) = splitLinearRoots (ctx, mp)
                                                    fun tryRoots [] = checkCent ts
                                                      | tryRoots ((rt, _) :: rs) =
                                                          let
                                                            val shifted = MatCtx.subMat r (t, matScale (ctx, rt, matIdentity (ctx, d)))
                                                            val sp = VS.fromGenerators (ctx, d, Vector.foldr op:: [] (MatCtx.ker ctx shifted))
                                                          in
                                                            if VS.dimension sp > 0 andalso VS.dimension sp < d then SOME sp
                                                            else tryRoots rs
                                                          end
                                                  in
                                                    tryRoots rts
                                                  end
                                              end
                                      in
                                        checkCent cent
                                      end
                                in
                                  case tryCentroid () of
                                    SOME sp => SOME sp
                                  | NONE =>
                                      let
                                        fun buildCombos (rng, k, acc) =
                                          if k <= 0 then acc
                                          else
                                            let
                                              val (i1, r1) = Random.int (0, d - 1) rng
                                              val (i2, r2) = Random.int (0, d - 1) r1
                                              val (i3, r3) = Random.int (0, d - 1) r2
                                              val (c1, r4) = Random.int (1, 5) r3
                                              val (c2, r5) = Random.int (1, 5) r4
                                              val m1 = MatCtx.mul r (Vector.sub (ads, i1), Vector.sub (ads, i2))
                                              val m2 = matScale (ctx, #fromInt r (IntInf.fromInt c1), m1)
                                              val m3 = matScale (ctx, #fromInt r (IntInf.fromInt c2), Vector.sub (ads, i3))
                                              val m = MatCtx.add r (m2, m3)
                                            in
                                              buildCombos (r5, k - 1, m :: acc)
                                            end
                                        val extra = buildCombos (Random.fromSeed 0w1337, 8, [])
                                      in
                                        #2 (scan extra)
                                      end
                                end
                          end
                    end
                end
            end
        end
    end

  fun solvableRadical (l : 'k lie_alg) : 'k VS.t =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val ch = #characteristic (#ring ctx)
    in
      if d = 0 then VS.zeroSpace (ctx, 0)
      else if isSolvable l then VS.fullSpace (ctx, d)
      else if ch = z0 then
        (* Characteristic 0: Cartan's criterion Rad(L) = [L, L]^{perp_kappa} *)
        let
          val full = VS.fullSpace (ctx, d)
          val derived = bracketSubspaces (l, full, full)
          val kMat = killingForm l
          val dMat = VS.basisMatrix derived
          (* Solve x * K * dMat^T = 0 *)
          val prod = MatCtx.mul (#ring ctx) (kMat, MatCtx.transpose dMat)
          val kerRows = MatCtx.ker ctx prod
        in
          VS.fromGenerators (ctx, d, Vector.foldr op:: [] kerRows)
        end
      else
        (* Prime characteristic p > 0: exact recursive ideal decomposition *)
        let
          val kMat = killingForm l
          val kKer = MatCtx.ker ctx kMat
        in
          if Vector.length kKer = 0 then VS.zeroSpace (ctx, d)
          else
            let
              val zId = LieAlg.center l
              val zDim = LieAlg.idealDim zId
            in
              if zDim > 0 then
                let
                  val qRes = LieAlg.quotient (l, zId)
                  val qRad = solvableRadical (#quot qRes)
                  val lifted = List.map (#lift qRes) (Vector.foldr op:: [] (VS.basis qRad))
                in
                  VS.sum (LieAlg.idealSpace zId, VS.fromGenerators (ctx, d, lifted))
                end
              else
                case findProperIdealOpt l of
                  NONE => VS.zeroSpace (ctx, d) (* Simple non-abelian! *)
                | SOME idSp =>
                    let
                      val subAlg = subalgFromClosedSpace (l, idSp)
                    in
                      if isSolvable subAlg then
                        let
                          val bdg = defaultBudgetFor l
                          val idObj = LieAlg.ideal bdg (l, Vector.foldr op:: [] (VS.basis idSp))
                          val qRes = LieAlg.quotient (l, idObj)
                          val qRad = solvableRadical (#quot qRes)
                          val lifted = List.map (#lift qRes) (Vector.foldr op:: [] (VS.basis qRad))
                        in
                          VS.sum (idSp, VS.fromGenerators (ctx, d, lifted))
                        end
                      else
                        let
                          val subRad = solvableRadical subAlg
                          val liftedSubRad =
                            VS.fromGenerators (ctx, d,
                              List.map (fn c => VS.fromCoordinates (idSp, c))
                                       (Vector.foldr op:: [] (VS.basis subRad)))
                          val invSubRad = largestIdealIn (l, liftedSubRad)
                        in
                          if VS.dimension invSubRad > 0 then
                            let
                              val bdg = defaultBudgetFor l
                              val idObj = LieAlg.ideal bdg (l, Vector.foldr op:: [] (VS.basis invSubRad))
                              val qRes = LieAlg.quotient (l, idObj)
                              val qRad = solvableRadical (#quot qRes)
                              val lifted = List.map (#lift qRes) (Vector.foldr op:: [] (VS.basis qRad))
                            in
                              VS.sum (invSubRad, VS.fromGenerators (ctx, d, lifted))
                            end
                          else
                            (* idSp cap Rad(L) = 0, so Rad(L) <= Centralizer_L(idSp) with strictly smaller dim! *)
                            let
                              val centRes = LieAlg.centralizer (l, idSp)
                              val cRad = solvableRadical (#subalg centRes)
                              val liftedCRad =
                                VS.fromGenerators (ctx, d,
                                  List.map (fn c => MM.applyHom (#inclusion centRes, c))
                                           (Vector.foldr op:: [] (VS.basis cRad)))
                            in
                              largestIdealIn (l, liftedCRad)
                            end
                        end
                    end
            end
        end
    end

  (* Nilradical via de Graaf Proposition 2.6.4:
     Nil(R) = {x in R : ad_x|_R in J(Env(ad_R|_R))}, then largest L-invariant subspace. *)
  fun nilradical (l : 'k lie_alg) : 'k VS.t =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val r = #ring ctx
      val ch = #characteristic r
      val radSp = solvableRadical l
      val rDim = VS.dimension radSp
    in
      if rDim = 0 then VS.zeroSpace (ctx, d)
      else
        let
          val radAlg = subalgFromClosedSpace (l, radSp)
        in
          if isNilpotent radAlg then radSp
          else
            let
              (* Build associative enveloping algebra E <= End(R) generated by {ad_i|_R} *)
              val r2 = rDim * rDim
              fun matFlat m =
                Vector.tabulate (r2, fn idx => Vector.sub (Vector.sub (m, idx div rDim), idx mod rDim))
              val genAds = Vector.tabulate (rDim, fn i => LieAlg.adjointMatrix (radAlg, basisVec (ctx, rDim, i)))
              (* Spin associative span under matrix multiplication *)
              val isZ = #isZero r
              val subK = #sub r
              val mulK = #mul r
              val invK = #inv ctx
              val pivs : 'k vector option Array.array = Array.array (r2, NONE)
              fun tryAddFlat (v : 'k vector) : bool =
                let
                  val work = Array.tabulate (r2, fn j => Vector.sub (v, j))
                  fun red col =
                    if col >= r2 then false
                    else
                      let val c = Array.sub (work, col) in
                        if isZ c then red (col + 1)
                        else
                          case Array.sub (pivs, col) of
                            SOME pRow =>
                              let
                                fun elim j =
                                  if j >= r2 then ()
                                  else
                                    let val pj = Vector.sub (pRow, j) in
                                      if not (isZ pj) then
                                        Array.update (work, j, subK (Array.sub (work, j), mulK (c, pj)))
                                      else ();
                                      elim (j + 1)
                                    end
                              in
                                elim col;
                                red (col + 1)
                              end
                          | NONE =>
                              let
                                val invC = invK c
                                val normRow =
                                  Vector.tabulate (r2, fn j =>
                                    if j < col then #zero r
                                    else if j = col then #one r
                                    else mulK (invC, Array.sub (work, j)))
                              in
                                Array.update (pivs, col, SOME normRow);
                                true
                              end
                      end
                in
                  red 0
                end
              fun seedEnv (i, q) =
                if i >= rDim then List.rev q
                else
                  let val m = Vector.sub (genAds, i) in
                    if tryAddFlat (matFlat m) then seedEnv (i + 1, m :: q)
                    else seedEnv (i + 1, q)
                  end
              fun spinEnv ([], basis) = List.rev basis
                | spinEnv (m :: q, basis) =
                    let
                      val cur = m :: basis
                      fun mulGens (i, added) =
                        if i >= rDim then added
                        else
                          let
                            val g = Vector.sub (genAds, i)
                            val p1 = MatCtx.mul r (m, g)
                            val a1 = if tryAddFlat (matFlat p1) then p1 :: added else added
                            val p2 = MatCtx.mul r (g, m)
                            val a2 = if tryAddFlat (matFlat p2) then p2 :: a1 else a1
                          in
                            mulGens (i + 1, a2)
                          end
                      val added = mulGens (0, [])
                    in
                      spinEnv (q @ List.rev added, cur)
                    end
              val envBasis = Vector.fromList (spinEnv (seedEnv (0, []), []))
              val eDim = Vector.length envBasis

              (* Solve tr_R(ad_x * B_k) = 0 for all B_k in envBasis (exact in char 0, upper bound in char p) *)
              val solver = newLinSolver (ctx, rDim)
              fun addTraceEq k =
                if k >= eDim then ()
                else
                  let
                    val bk = Vector.sub (envBasis, k)
                    val row = Array.tabulate (rDim, fn i => matTraceProd (ctx, Vector.sub (genAds, i), bk))
                    val _ = solverAddEq (solver, row, #zero r)
                  in
                    addTraceEq (k + 1)
                  end
              val () = addTraceEq 0
              val candCoords = solverNullspace solver
              val candSp =
                VS.fromGenerators (ctx, d,
                  List.map (fn c => VS.fromCoordinates (radSp, c)) candCoords)
            in
              if ch = z0 then
                candSp
              else
                (* In char p, refine if candSp is not yet nilpotent *)
                let
                  val candInv = largestIdealIn (l, candSp)
                  val candAlg = subalgFromClosedSpace (l, candInv)
                in
                  if isNilpotent candAlg then candInv
                  else
                    (* Keep subspace of elements whose generated L-ideal is nilpotent *)
                    let
                      val bdg = defaultBudgetFor l
                      val bVecs = VS.basis candInv
                      val good =
                        List.filter (fn v =>
                          let
                            val idObj = LieAlg.ideal bdg (l, [v])
                            val idAlg = subalgFromClosedSpace (l, LieAlg.idealSpace idObj)
                          in
                            isNilpotent idAlg
                          end) (Vector.foldr op:: [] bVecs)
                    in
                      if List.null good then LieAlg.idealSpace (LieAlg.center l)
                      else LieAlg.idealSpace (LieAlg.ideal bdg (l, good))
                    end
                end
            end
        end
    end

  fun isSemisimple (l : 'k lie_alg) : bool =
    let val d = LieAlg.dim l in
      if d = 0 then false
      else if #characteristic (#ring (LieAlg.field l)) = z0 then
        MatCtx.rank (LieAlg.field l) (killingForm l) = d
      else
        VS.dimension (solvableRadical l) = 0
    end

  fun isReductive (l : 'k lie_alg) : bool =
    let
      val d = LieAlg.dim l
    in
      if d = 0 then true
      else
        let
          val rad = solvableRadical l
          val zId = LieAlg.center l
          val zSp = LieAlg.idealSpace zId
        in
          if not (VS.equal (rad, zSp)) then false
          else if VS.dimension zSp = d then true
          else isSemisimple (#quot (LieAlg.quotient (l, zId)))
        end
    end

  fun isSimple (l : 'k lie_alg) : bool =
    let val d = LieAlg.dim l in
      if d <= 1 orelse isAbelian l then false
      else
        case findProperIdealOpt l of
          NONE => true
        | SOME _ => false
    end

  (* ---- 2. Cartan subalgebras (de Graaf Algorithm 3.2.1) ---- *)

  fun isCartanSubalgebra (l : 'k lie_alg, h : 'k VS.t) : bool =
    let
      val k = VS.dimension h
    in
      if k = 0 then LieAlg.dim l = 0
      else
        let
          val bVecs = VS.basis h
          (* Check closed under bracket *)
          fun isClosed (i, j) =
            if i >= k then true
            else if j >= k then isClosed (i + 1, i + 2)
            else
              VS.member (h, LieAlg.bracket (l, Vector.sub (bVecs, i), Vector.sub (bVecs, j)))
              andalso isClosed (i, j + 1)
        in
          isClosed (0, 1)
          andalso isNilpotent (subalgFromClosedSpace (l, h))
          andalso LieAlg.dim (#subalg (LieAlg.normalizer (l, h))) = k
        end
    end

  (* Find an element y in H whose ad_y|_H is NOT nilpotent (guaranteed to exist when H is not nilpotent). *)
  fun findNonNilpotentIn (l : 'k lie_alg, h : 'k VS.t, rngOpt : Random.gen option)
      : ('k elt * Random.gen option) option =
    let
      val ctx = LieAlg.field l
      val r = #ring ctx
      val k = VS.dimension h
      val hAlg = subalgFromClosedSpace (l, h)
      fun isNonNilp coordV = not (isNilpotentMat (ctx, LieAlg.adjointMatrix (hAlg, coordV)))
      (* 1. Try basis elements of H *)
      fun tryBasis i =
        if i >= k then NONE
        else
          let val ei = basisVec (ctx, k, i) in
            if isNonNilp ei then SOME (VS.fromCoordinates (h, ei), rngOpt)
            else tryBasis (i + 1)
          end
      (* 2. Try pairwise combinations e_i + c * e_j *)
      fun tryPairs (i, j, c) =
        if i >= k then NONE
        else if j >= k then tryPairs (i + 1, i + 2, 1)
        else if c > 3 then tryPairs (i, j + 1, 1)
        else
          let
            val v = vecAdd ctx (basisVec (ctx, k, i),
                                vecScale ctx (#fromInt r (IntInf.fromInt c), basisVec (ctx, k, j)))
          in
            if isNonNilp v then SOME (VS.fromCoordinates (h, v), rngOpt)
            else tryPairs (i, j, c + 1)
          end
    in
      case tryBasis 0 of
        SOME res => SOME res
      | NONE =>
          (case tryPairs (0, 1, 1) of
             SOME res => SOME res
           | NONE =>
               case rngOpt of
                 NONE => NONE
               | SOME rng0 =>
                   let
                     val ch = #characteristic r
                     val hi = if ch = z0 then 11 else Int.min (11, IntInf.toInt ch - 1)
                     fun tryRand (tries, rng) =
                       if tries <= 0 then NONE
                       else
                         let
                           fun drawVec (i, g, acc) =
                             if i >= k then (Vector.fromList (List.rev acc), g)
                             else
                               let val (c, g') = Random.int (0, hi) g in
                                 drawVec (i + 1, g', #fromInt r (IntInf.fromInt c) :: acc)
                               end
                           val (cv, rng') = drawVec (0, rng, [])
                         in
                           if not (vecIsZero ctx cv) andalso isNonNilp cv then
                             SOME (VS.fromCoordinates (h, cv), SOME rng')
                           else tryRand (tries - 1, rng')
                         end
                   in
                     tryRand (32, rng0)
                   end)
    end

  fun cartanSubalgebraCore (bdg : budget, l : 'k lie_alg, rngOpt : Random.gen option)
      : 'k VS.t * Random.gen option =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val () = LieBudget.checkLieDim (bdg, "LieStruct.cartanSubalgebra", d)
      val r = #ring ctx
      val ch = #characteristic r
    in
      if d = 0 then (VS.zeroSpace (ctx, 0), rngOpt)
      else if isNilpotent l then (VS.fullSpace (ctx, d), rngOpt)
      else
        (* Fast path for Chevalley Lie algebras: check canonical Cartan <h_0..h_{hDim-1}> first! *)
        let
          val fastOpt =
            case LieAlg.rootDatumOpt l of
              NONE => NONE
            | SOME rd =>
                let
                  val nPos = RootDatum.numPosRoots rd
                  val hDim = RootDatum.dimension rd
                  val hGens = List.tabulate (hDim, fn i => basisVec (ctx, d, nPos + i))
                  val hSp = VS.fromGenerators (ctx, d, hGens)
                in
                  if isCartanSubalgebra (l, hSp) then SOME hSp else NONE
                end
        in
          case fastOpt of
            SOME hSp => (hSp, rngOpt)
          | NONE =>
              (* Iterative Fitting-0 refinement (de Graaf Algorithm 3.2.1) *)
              let
                val maxLambda =
                  if ch = z0 then d + 2
                  else Int.min (d + 2, IntInf.toInt ch - 1)
                fun refine (curX : 'k elt, curH : 'k VS.t, rngCur : Random.gen option) =
                  let val hDim = VS.dimension curH in
                    if isNilpotent (subalgFromClosedSpace (l, curH)) then
                      (curH, rngCur)
                    else
                      case findNonNilpotentIn (l, curH, rngCur) of
                        NONE =>
                          E.raiseError (E.Unsupported, "LieStruct.cartanSubalgebra",
                            "base field is too small to find a regular element")
                      | SOME (y, rng1) =>
                          let
                            fun tryLambdas (lam : int) =
                              if lam > maxLambda then NONE
                              else
                                let
                                  val candX =
                                    vecAdd ctx (curX, vecScale ctx (#fromInt r (IntInf.fromInt lam), y))
                                  val candH = fittingZeroSpace (ctx, LieAlg.adjointMatrix (l, candX))
                                in
                                  if VS.dimension candH < hDim then SOME (candX, candH)
                                  else tryLambdas (lam + 1)
                                end
                          in
                            case tryLambdas 1 of
                              SOME (nx, nh) => refine (nx, nh, rng1)
                            | NONE =>
                                (* Try swapping curX -> y directly if curX = 0 or random search *)
                                let val hy = fittingZeroSpace (ctx, LieAlg.adjointMatrix (l, y)) in
                                  if VS.dimension hy < hDim then refine (y, hy, rng1)
                                  else
                                    case rng1 of
                                      NONE =>
                                        E.raiseError (E.Unsupported, "LieStruct.cartanSubalgebraDet",
                                          "base field is too small for deterministic regular-element search")
                                    | SOME rngG =>
                                        let
                                          val hi = if ch = z0 then 17 else Int.min (17, IntInf.toInt ch - 1)
                                          fun tryRandom (tries, g) =
                                            if tries <= 0 then
                                              E.raiseError (E.Unsupported, "LieStruct.cartanSubalgebra",
                                                "failed to find regular element over small base field")
                                            else
                                              let
                                                fun drawH (i, g0, acc) =
                                                  if i >= hDim then (Vector.fromList (List.rev acc), g0)
                                                  else
                                                    let val (c, g1) = Random.int (0, hi) g0 in
                                                      drawH (i + 1, g1, #fromInt r (IntInf.fromInt c) :: acc)
                                                    end
                                                val (hc, g') = drawH (0, g, [])
                                                val candX = VS.fromCoordinates (curH, hc)
                                                val candH = fittingZeroSpace (ctx, LieAlg.adjointMatrix (l, candX))
                                              in
                                                if VS.dimension candH < hDim then
                                                  refine (candX, candH, SOME g')
                                                else tryRandom (tries - 1, g')
                                              end
                                        in
                                          tryRandom (40, rngG)
                                        end
                                end
                          end
                  end
              in
                refine (LieAlg.zero l, VS.fullSpace (ctx, d), rngOpt)
              end
        end
    end

  fun cartanSubalgebra (bdg : budget) (rng : Random.gen, l : 'k lie_alg) : 'k VS.t * Random.gen =
    let val (h, rngOpt) = cartanSubalgebraCore (bdg, l, SOME rng) in
      (h, Option.getOpt (rngOpt, rng))
    end

  fun cartanSubalgebraDet (bdg : budget) (l : 'k lie_alg) : 'k VS.t =
    #1 (cartanSubalgebraCore (bdg, l, NONE))

  fun isSplitCartan (l : 'k lie_alg, h : 'k VS.t) : bool =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
    in
      if VS.degree h <> d orelse not (isCartanSubalgebra (l, h)) then false
      else
        let
          val bVecs = VS.basis h
          val r = Vector.length bVecs
          fun chk i =
            if i >= r then true
            else
              let
                val adH = LieAlg.adjointMatrix (l, Vector.sub (bVecs, i))
                val cp = MatCtx.charPoly ctx adH
                val (_, splits) = splitLinearRoots (ctx, cp)
              in
                splits andalso chk (i + 1)
              end
        in
          chk 0
        end
    end

  (* ---- 3. Root space decomposition ---- *)

  fun restrictMatToSubspace (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat, sp : 'k VS.t) : 'k MatCtx.mat =
    let
      val bVecs = VS.basis sp
      val k = Vector.length bVecs
    in
      Vector.tabulate (k, fn i =>
        VS.coordinates (sp, rowMulMat (ctx, Vector.sub (bVecs, i), m)))
    end

  fun rootSpaceDecomposition (bdg : budget) (l : 'k lie_alg, h : 'k VS.t) : 'k root_decomp =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val () = LieBudget.checkLieDim (bdg, "LieStruct.rootSpaceDecomposition", d)
      val () =
        if VS.degree h <> d orelse not (isCartanSubalgebra (l, h)) then
          E.raiseError (E.Domain, "LieStruct.rootSpaceDecomposition",
            "supplied subspace is not a Cartan subalgebra of the Lie algebra")
        else ()
      val r = #ring ctx
      val hBasis = VS.basis h
      val rankH = Vector.length hBasis
      (* Left-action matrices M_i = -ad_{h_i} so that v * M_i = [h_i, v] = alpha(h_i) * v! *)
      val leftMats =
        Vector.tabulate (rankH, fn i => matNeg (ctx, LieAlg.adjointMatrix (l, Vector.sub (hBasis, i))))

      (* Iteratively refine subspaces by eigenvalues of M_0, ..., M_{rankH - 1} *)
      fun refineStep (idx : int, spaces : ('k list * 'k VS.t) list) : ('k list * 'k VS.t) list =
        if idx >= rankH then spaces
        else
          let
            val mI = Vector.sub (leftMats, idx)
            fun splitOne (wRev : 'k list, sp : 'k VS.t) : ('k list * 'k VS.t) list =
              let val mDim = VS.dimension sp in
                if mDim = 0 then []
                else if mDim = 1 then
                  (* Fast O(d) 1D eigenvalue extraction *)
                  let
                    val b0 = Vector.sub (VS.basis sp, 0)
                    val img = rowMulMat (ctx, b0, mI)
                    val coord = Vector.sub (VS.coordinates (sp, img), 0)
                  in
                    [(coord :: wRev, sp)]
                  end
                else
                  let
                    val resMat = restrictMatToSubspace (ctx, mI, sp)
                    val cp = MatCtx.charPoly ctx resMat
                    val (rts, splits) = splitLinearRoots (ctx, cp)
                    val () =
                      if not splits then
                        E.raiseError (E.Domain, "LieStruct.rootSpaceDecomposition",
                          "Cartan subalgebra is not split over the base field")
                      else ()
                    val idM = matIdentity (ctx, mDim)
                    fun mkPiece (rt, mult) =
                      let
                        val shifted = MatCtx.subMat r (resMat, matScale (ctx, rt, idM))
                        val ker1 = MatCtx.ker ctx shifted
                        val subSp =
                          if Vector.length ker1 = mult then
                            VS.fromGenerators (ctx, d,
                              List.map (fn c => VS.fromCoordinates (sp, c))
                                       (Vector.foldr op:: [] ker1))
                          else
                            let
                              val genKer = MatCtx.ker ctx (matPow (ctx, shifted, mult))
                            in
                              VS.fromGenerators (ctx, d,
                                List.map (fn c => VS.fromCoordinates (sp, c))
                                         (Vector.foldr op:: [] genKer))
                            end
                      in
                        (rt :: wRev, subSp)
                      end
                  in
                    List.map mkPiece rts
                  end
              end
            val nextSpaces = List.concat (List.map splitOne spaces)
          in
            refineStep (idx + 1, nextSpaces)
          end

      val allSpaces = refineStep (0, [([], VS.fullSpace (ctx, d))])
      val rootSpaces =
        List.mapPartial (fn (wRev, sp) =>
          let val w = Vector.fromList (List.rev wRev) in
            if vecIsZero ctx w then NONE
            else SOME {root = w, basis = Vector.foldr op:: [] (VS.basis sp)}
          end) allSpaces
    in
      {
        cartanBasis = Vector.foldr op:: [] hBasis,
        rootSpaces = rootSpaces,
        isSplit = true
      }
    end

  (* ---- 4. Root system extraction, classification, and canonical Chevalley basis ---- *)

  (* Find all Cartan-matrix isomorphisms pi : 0..r-1 -> 0..r-1 with c1[pi(i), pi(j)] = c2[i, j]. *)
  fun findCartanPermOpt (c1 : IntMat.t, c2 : IntMat.t) : int vector option =
    let
      val r = IntMat.rows c1
    in
      if r <> IntMat.rows c2 then NONE
      else if r = 0 then SOME (Vector.fromList [])
      else
        let
          fun vSig (m, i) =
            let
              val pairs =
                List.tabulate (r, fn j =>
                  (IntInf.toInt (IntMat.sub (m, i, j)), IntInf.toInt (IntMat.sub (m, j, i))))
              fun cmpP ((a1, b1), (a2, b2)) =
                case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord
            in
              ListSort.sort cmpP pairs
            end
          val s1 = Vector.tabulate (r, fn i => vSig (c1, i))
          val s2 = Vector.tabulate (r, fn i => vSig (c2, i))
          fun search (pos, assigned, used) =
            if pos >= r then SOME (Vector.fromList (List.rev assigned))
            else
              let
                val aVec = Vector.fromList (List.rev assigned)
                val targetSig = Vector.sub (s2, pos)
                fun tryCand cand =
                  if cand >= r then NONE
                  else if Vector.sub (used, cand) orelse Vector.sub (s1, cand) <> targetSig then
                    tryCand (cand + 1)
                  else
                    let
                      fun chk k =
                        if k >= pos then true
                        else
                          let val prev = Vector.sub (aVec, k) in
                            IntMat.sub (c1, prev, cand) = IntMat.sub (c2, k, pos)
                            andalso IntMat.sub (c1, cand, prev) = IntMat.sub (c2, pos, k)
                            andalso chk (k + 1)
                          end
                    in
                      if chk 0 then
                        let
                          val used' = Vector.tabulate (r, fn k => k = cand orelse Vector.sub (used, k))
                        in
                          case search (pos + 1, cand :: assigned, used') of
                            SOME res => SOME res
                          | NONE => tryCand (cand + 1)
                        end
                      else tryCand (cand + 1)
                    end
              in
                tryCand 0
              end
        in
          search (0, [], Vector.tabulate (r, fn _ => false))
        end
    end

  fun evalWeightOn (ctx : 'k RC.field_ctx, hSpace : 'k VS.t, alpha : 'k vector, hElt : 'k elt) : 'k =
    let
      val coords = VS.coordinates (hSpace, hElt)
      val r = #ring ctx
      val addK = #add r
      val mulK = #mul r
      val n = Vector.length alpha
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, addK (acc, mulK (Vector.sub (alpha, i), Vector.sub (coords, i))))
    in
      lp (0, #zero r)
    end

  fun chevalleyBasis (bdg : budget) (l : 'k lie_alg, h : 'k VS.t) : 'k chevalley_basis =
    let
      val ctx = LieAlg.field l
      val r = #ring ctx
      val ch = #characteristic r
      val isZ = #isZero r
      val fromInt = #fromInt r
      val () =
        if not (isReductive l) then
          E.raiseError (E.Domain, "LieStruct.chevalleyBasis",
            "Lie algebra must be reductive for Chevalley basis construction")
        else if ch = IntInf.fromInt 2 orelse ch = IntInf.fromInt 3 then
          E.raiseError (E.Unsupported, "LieStruct.chevalleyBasis",
            "Chevalley basis construction is unsupported in characteristic 2 or 3")
        else ()
      val rdc = rootSpaceDecomposition bdg (l, h)
      val rSpaces = Vector.fromList (#rootSpaces rdc)
      val numAllRoots = Vector.length rSpaces
      val hDim = VS.dimension h
    in
      if numAllRoots = 0 then
        (* Pure toral/abelian algebra *)
        {
          posRootVecs = Vector.fromList [],
          negRootVecs = Vector.fromList [],
          cartanVecs = VS.basis h,
          rootDatum = RootDatum.toral hDim
        }
      else
        let
          (* Verify every root space is 1-dimensional *)
          val () =
            Vector.app (fn rs =>
              if List.length (#basis rs) <> 1 then
                E.raiseError (E.Domain, "LieStruct.chevalleyBasis",
                  "root space dimension is not 1; algebra is not split classical reductive")
              else ()) rSpaces

          val rootVecs = Vector.map #root rSpaces
          val rootElts = Vector.map (fn rs => List.hd (#basis rs)) rSpaces

          fun findRoot (w : 'k vector) : int option =
            let
              fun lp i =
                if i >= numAllRoots then NONE
                else if vecEqual ctx (Vector.sub (rootVecs, i), w) then SOME i
                else lp (i + 1)
            in
              lp 0
            end

          (* Match each root alpha to -alpha and compute coroot h_alpha = (2 / alpha([x_a, x_{-a}])) * [x_a, x_{-a}] *)
          val negIdx =
            Vector.tabulate (numAllRoots, fn i =>
              case findRoot (vecNeg ctx (Vector.sub (rootVecs, i))) of
                SOME j => j
              | NONE => E.raiseError (E.Domain, "LieStruct.chevalleyBasis",
                  "root system is not symmetric under negation"))

          val twoK = fromInt z2
          val corootsH =
            Vector.tabulate (numAllRoots, fn i =>
              let
                val j = Vector.sub (negIdx, i)
                val t = LieAlg.bracket (l, Vector.sub (rootElts, i), Vector.sub (rootElts, j))
                val valAlpha = evalWeightOn (ctx, h, Vector.sub (rootVecs, i), t)
              in
                if isZ valAlpha then
                  E.raiseError (E.Unsupported, "LieStruct.chevalleyBasis",
                    "degenerate root-coroot pairing (characteristic divides Killing scalar)")
                else
                  vecScale ctx (#divF ctx (twoK, valAlpha), t)
              end)

          (* Compute exact integer Cartan pairing <beta, alpha^v> = p - q via root strings!
             Cross-check against beta(h_alpha) mod char. *)
          fun rootStringPQ (aIdx : int, bIdx : int) : int * int =
            let
              val a = Vector.sub (rootVecs, aIdx)
              val b = Vector.sub (rootVecs, bIdx)
              fun walkDown (cur, p) =
                let val nxt = vecSub ctx (cur, a) in
                  if vecIsZero ctx nxt then
                    (* b - (p+1)*a = 0 means b = (p+1)*a, so b = a and string is -a, 0, a *)
                    walkDown (nxt, p + 1)
                  else
                    case findRoot nxt of
                      SOME _ => walkDown (nxt, p + 1)
                    | NONE => p
                end
              fun walkUp (cur, q) =
                let val nxt = vecAdd ctx (cur, a) in
                  if vecIsZero ctx nxt then walkUp (nxt, q + 1)
                  else
                    case findRoot nxt of
                      SOME _ => walkUp (nxt, q + 1)
                    | NONE => q
                end
            in
              if aIdx = bIdx then (2, 0)
              else if bIdx = Vector.sub (negIdx, aIdx) then (0, 2)
              else (walkDown (b, 0), walkUp (b, 0))
            end

          (* Pairing matrix P[b, a] = <root_b, root_a^v> in Z *)
          val pairing =
            Vector.tabulate (numAllRoots, fn bIdx =>
              Vector.tabulate (numAllRoots, fn aIdx =>
                let
                  val (p, q) = rootStringPQ (aIdx, bIdx)
                  val pqDiff = p - q
                  val directVal = evalWeightOn (ctx, h, Vector.sub (rootVecs, bIdx), Vector.sub (corootsH, aIdx))
                in
                  if #equal r (directVal, fromInt (IntInf.fromInt pqDiff)) then pqDiff
                  else
                    (* Fallback: match directVal against {-3..3} *)
                    let
                      fun findInt k =
                        if k > 3 then pqDiff
                        else if #equal r (directVal, fromInt (IntInf.fromInt k)) then k
                        else findInt (k + 1)
                    in
                      findInt ~3
                    end
                end))

          (* Partition roots into Phi+ and Phi- purely using lexicographic sign on integral pairing vector P[i]! *)
          fun isPosRoot (i : int) : bool =
            let
              val row = Vector.sub (pairing, i)
              fun lp j =
                if j >= numAllRoots then false
                else
                  let val v = Vector.sub (row, j) in
                    if v > 0 then true
                    else if v < 0 then false
                    else lp (j + 1)
                  end
            in
              lp 0
            end

          val posIdxs =
            let
              fun lp (i, acc) =
                if i >= numAllRoots then List.rev acc
                else if isPosRoot i then lp (i + 1, i :: acc)
                else lp (i + 1, acc)
            in
              lp (0, [])
            end

          (* Simple roots = positive roots not expressible as alpha + beta with alpha, beta in Phi+ *)
          val isPosArr = Array.tabulate (numAllRoots, isPosRoot)
          val rawSimple =
            List.filter (fn k =>
              let val rk = Vector.sub (rootVecs, k) in
                not (List.exists (fn i =>
                  if i = k then false
                  else
                    case findRoot (vecSub ctx (rk, Vector.sub (rootVecs, i))) of
                      SOME j => Array.sub (isPosArr, j)
                    | NONE => false) posIdxs)
              end) posIdxs
          val ssRank = List.length rawSimple
          val rawSimpleVec = Vector.fromList rawSimple

          (* Build Cartan matrix C[i, j] = <alpha_i, alpha_j^v> and identify canonical Cartan type *)
          val rawCMat =
            IntMat.tabulate (ssRank, ssRank, fn (i, j) =>
              IntInf.fromInt (Vector.sub (Vector.sub (pairing, Vector.sub (rawSimpleVec, i)),
                                          Vector.sub (rawSimpleVec, j))))
          val cart = Cartan.fromCartanMatrix rawCMat
          val cname = Cartan.canonicalizeName (Cartan.name cart)
          val () =
            if List.null cname orelse not (Cartan.isFinite cart) then
              E.raiseError (E.Domain, "LieStruct.chevalleyBasis",
                "extracted Cartan matrix is not of finite type")
            else ()
          val rdBase = RootDatum.fromName bdg (Cartan.formatName cname, RootDatum.SC)
          val toralDim = hDim - ssRank
          val rd =
            if toralDim > 0 then RootDatum.extended bdg (rdBase, toralDim)
            else rdBase
          val canonCMat = RootDatum.cartanMatrix rd

          (* Reorder simple roots to match canonical Dynkin ordering of rd! *)
          val perm =
            case findCartanPermOpt (rawCMat, canonCMat) of
              SOME p => p
            | NONE => E.raiseError (E.Domain, "LieStruct.chevalleyBasis",
                "failed to align extracted simple roots with canonical Cartan matrix")
          val orderedSimple = Vector.tabulate (ssRank, fn i => Vector.sub (rawSimpleVec, Vector.sub (perm, i)))

          (* Now construct exact Chevalley basis vectors matching RootSys.lieConstantN! *)
          val rs = RootDatum.rootSystem rd
          val nPos = RootSys.numPosRoots rs
          val posArr = Array.array (nPos, LieAlg.zero l)
          val negArr = Array.array (nPos, LieAlg.zero l)

          (* Simple roots i = 0 .. ssRank - 1 *)
          val hSimpleArr =
            Vector.tabulate (ssRank, fn i =>
              let
                val aIdx = Vector.sub (orderedSimple, i)
                val negAIdx = Vector.sub (negIdx, aIdx)
                val eI = Vector.sub (rootElts, aIdx)
                val fRaw = Vector.sub (rootElts, negAIdx)
                val t = LieAlg.bracket (l, eI, fRaw)
                val valA = evalWeightOn (ctx, h, Vector.sub (rootVecs, aIdx), t)
                val sc = #divF ctx (twoK, valA)
                val fI = vecScale ctx (sc, fRaw)
                val hI = LieAlg.bracket (l, eI, fI)
                val () = Array.update (posArr, i, eI)
                val () = Array.update (negArr, i, fI)
              in
                hI
              end)

          (* Non-simple positive roots k = ssRank .. nPos - 1 via extraspecial pairs! *)
          val extraPairs = RootSys.extraspecialPairs rs
          fun buildNonSimple k =
            if k >= nPos then ()
            else
              let
                val (r1, s1) = Vector.sub (extraPairs, k - ssRank)
                val nRS = RootSys.lieConstantN (rs, r1, s1)
                val nK = fromInt nRS
                val () =
                  if isZ nK then
                    E.raiseError (E.Unsupported, "LieStruct.chevalleyBasis",
                      "Chevalley structure constant vanishes modulo field characteristic")
                  else ()
                val invN = #inv ctx nK
                val eK = vecScale ctx (invN, LieAlg.bracket (l, Array.sub (posArr, r1), Array.sub (posArr, s1)))
                val fK = vecScale ctx (#neg r invN, LieAlg.bracket (l, Array.sub (negArr, r1), Array.sub (negArr, s1)))
                val () = Array.update (posArr, k, eK)
                val () = Array.update (negArr, k, fK)
              in
                buildNonSimple (k + 1)
              end
          val () = buildNonSimple ssRank

          (* Append center basis vectors if reductive with central torus *)
          val zBasis =
            if toralDim > 0 then VS.basis (LieAlg.idealSpace (LieAlg.center l))
            else Vector.fromList []
          val cartanVecs = Vector.concat [hSimpleArr, zBasis]
        in
          {
            posRootVecs = Array.vector posArr,
            negRootVecs = Array.vector negArr,
            cartanVecs = cartanVecs,
            rootDatum = rd
          }
        end
    end

  fun findSplitCartan (bdg : budget, l : 'k lie_alg) : 'k VS.t =
    let
      val h =
        (cartanSubalgebraDet bdg l
         handle E.Error _ => #1 (cartanSubalgebra bdg (Random.fromSeed 0w20261230, l)))
    in
      if isSplitCartan (l, h) then h
      else
        (* Try a few randomized Cartan searches to see if a split Cartan can be found *)
        let
          fun lp (tries, rng) =
            if tries <= 0 then
              E.raiseError (E.Domain, "LieStruct.semisimpleType",
                "Lie algebra is not split over the base field")
            else
              let val (hc, rng') = cartanSubalgebra bdg (rng, l) in
                if isSplitCartan (l, hc) then hc
                else lp (tries - 1, rng')
              end
        in
          lp (8, Random.fromSeed 0w99991)
        end
    end

  fun semisimpleType (bdg : budget) (l : 'k lie_alg) : cartan_name =
    if LieAlg.dim l = 0 then
      E.raiseError (E.Domain, "LieStruct.semisimpleType", "zero Lie algebra is not semisimple")
    else if not (isSemisimple l) then
      E.raiseError (E.Domain, "LieStruct.semisimpleType", "Lie algebra is not semisimple")
    else
      case LieAlg.rootDatumOpt l of
        SOME rd =>
          if RootDatum.isSemisimple rd andalso RootDatum.isSplit rd then
            Cartan.canonicalizeName (RootDatum.cartanName rd)
          else
            let
              val h = findSplitCartan (bdg, l)
              val cb = chevalleyBasis bdg (l, h)
            in
              Cartan.canonicalizeName (RootDatum.cartanName (#rootDatum cb))
            end
      | NONE =>
          let
            val h = findSplitCartan (bdg, l)
            val cb = chevalleyBasis bdg (l, h)
          in
            Cartan.canonicalizeName (RootDatum.cartanName (#rootDatum cb))
          end

  fun reductiveType (bdg : budget) (l : 'k lie_alg)
      : {semisimple : cartan_name, toralDim : int, rootDatumOpt : root_datum option} =
    if not (isReductive l) then
      E.raiseError (E.Domain, "LieStruct.reductiveType", "Lie algebra is not reductive")
    else
      let
        val d = LieAlg.dim l
        val zId = LieAlg.center l
        val tDim = LieAlg.idealDim zId
      in
        if tDim = d then
          {semisimple = [], toralDim = tDim, rootDatumOpt = SOME (RootDatum.toral tDim)}
        else if tDim = 0 then
          let
            val ssName = semisimpleType bdg l
            val rdOpt =
              case LieAlg.rootDatumOpt l of
                SOME rd => SOME rd
              | NONE => SOME (RootDatum.fromName bdg (Cartan.formatName ssName, RootDatum.SC))
          in
            {semisimple = ssName, toralDim = 0, rootDatumOpt = rdOpt}
          end
        else
          let
            val qAlg = #quot (LieAlg.quotient (l, zId))
            val ssName = semisimpleType bdg qAlg
            val rdOpt =
              case LieAlg.rootDatumOpt l of
                SOME rd => SOME rd
              | NONE =>
                  let val rdBase = RootDatum.fromName bdg (Cartan.formatName ssName, RootDatum.SC) in
                    SOME (RootDatum.extended bdg (rdBase, tDim))
                  end
          in
            {semisimple = ssName, toralDim = tDim, rootDatumOpt = rdOpt}
          end
      end

  fun directSumDecomposition (bdg : budget) (l : 'k lie_alg) : 'k lie_alg list =
    if not (isReductive l) then
      E.raiseError (E.Domain, "LieStruct.directSumDecomposition",
        "Lie algebra must be semisimple or reductive")
    else
      let
        val ctx = LieAlg.field l
        val d = LieAlg.dim l
        val zId = LieAlg.center l
        val tDim = LieAlg.idealDim zId
        val toralPieces = List.tabulate (tDim, fn _ => LieAlg.abelian (ctx, 1))
        fun splitSemisimple (s : 'k lie_alg) : 'k lie_alg list =
          if LieAlg.dim s = 0 then []
          else if isSimple s then [s]
          else
            case findProperIdealOpt s of
              NONE => [s]
            | SOME idSp =>
                let
                  val s1 = subalgFromClosedSpace (s, idSp)
                  val s2Res = LieAlg.centralizer (s, idSp)
                  val s2 = #subalg s2Res
                in
                  if LieAlg.dim s1 + LieAlg.dim s2 = LieAlg.dim s andalso LieAlg.dim s2 > 0 then
                    splitSemisimple s1 @ splitSemisimple s2
                  else
                    (* Fallback: split via quotient *)
                    let
                      val idObj = LieAlg.ideal bdg (s, Vector.foldr op:: [] (VS.basis idSp))
                      val qRes = LieAlg.quotient (s, idObj)
                    in
                      splitSemisimple s1 @ splitSemisimple (#quot qRes)
                    end
                end
      in
        if tDim = d then toralPieces
        else if tDim = 0 then splitSemisimple l
        else
          let val qAlg = #quot (LieAlg.quotient (l, zId)) in
            splitSemisimple qAlg @ toralPieces
          end
      end

  (* ---- 5. Levi decomposition (de Graaf Algorithm 4.4.1 / Whitehead linear lifting) ---- *)

  fun leviDecomposition (bdg : budget) (l : 'k lie_alg) : 'k levi_decomp =
    let
      val ctx = LieAlg.field l
      val d = LieAlg.dim l
      val () = LieBudget.checkLieDim (bdg, "LieStruct.leviDecomposition", d)
      val radSp = solvableRadical l
      val rDim = VS.dimension radSp
    in
      if rDim = 0 then
        {
          radicalBasis = matZero (ctx, 0, d),
          leviBasis = matIdentity (ctx, d),
          leviSubalg = l,
          radicalSubalg = LieAlg.abelian (ctx, 0)
        }
      else if rDim = d then
        {
          radicalBasis = matIdentity (ctx, d),
          leviBasis = matZero (ctx, 0, d),
          leviSubalg = LieAlg.abelian (ctx, 0),
          radicalSubalg = l
        }
      else
        let
          (* Recursive helper returning a basis of a Levi subalgebra S in L *)
          fun findLeviSpace (alg : 'k lie_alg, rSp : 'k VS.t) : 'k VS.t =
            let
              val aDim = LieAlg.dim alg
              val rD = VS.dimension rSp
            in
              if rD = 0 then VS.fullSpace (ctx, aDim)
              else if rD = aDim then VS.zeroSpace (ctx, aDim)
              else
                let
                  val rDerived = bracketSubspaces (alg, rSp, rSp)
                  val rdDim = VS.dimension rDerived
                in
                  if rdDim > 0 then
                    (* Non-abelian radical: reduce modulo [R, R] and lift back! *)
                    let
                      val rdId = LieAlg.ideal bdg (alg, Vector.foldr op:: [] (VS.basis rDerived))
                      val qRes = LieAlg.quotient (alg, rdId)
                      val qAlg = #quot qRes
                      val qRad = solvableRadical qAlg
                      val qLeviSp = findLeviSpace (qAlg, qRad)
                      val liftedGens =
                        List.map (#lift qRes) (Vector.foldr op:: [] (VS.basis qLeviSp))
                        @ Vector.foldr op:: [] (VS.basis rDerived)
                      val mSp = VS.fromGenerators (ctx, aDim, liftedGens)
                      val mSub = subalgFromClosedSpace (alg, mSp)
                      val mRad = solvableRadical mSub
                      val mLeviSp = findLeviSpace (mSub, mRad)
                    in
                      VS.fromGenerators (ctx, aDim,
                        List.map (fn c => VS.fromCoordinates (mSp, c))
                                 (Vector.foldr op:: [] (VS.basis mLeviSp)))
                    end
                  else
                    (* Abelian radical R: solve Whitehead 2-cocycle linear system directly! *)
                    let
                      val rId = LieAlg.ideal bdg (alg, Vector.foldr op:: [] (VS.basis rSp))
                      val qRes = LieAlg.quotient (alg, rId)
                      val qAlg = #quot qRes
                      val sDim = LieAlg.dim qAlg
                      val qTbl = LieAlg.structureConstants qAlg
                      val rBasis = VS.basis rSp
                      val uBasis = Vector.tabulate (sDim, fn i => #lift qRes (basisVec (ctx, sDim, i)))
                      val rCtx = #ring ctx
                      val z = #zero rCtx
                      val addK = #add rCtx
                      val subK = #sub rCtx
                      val negK = #neg rCtx
                      val isZ = #isZero rCtx

                      (* rho[i][a][b] = coord b of [u_i, v_a] in R *)
                      val rho =
                        Vector.tabulate (sDim, fn i =>
                          Vector.tabulate (rD, fn a =>
                            VS.coordinates (rSp, LieAlg.bracket (alg, Vector.sub (uBasis, i), Vector.sub (rBasis, a)))))

                      (* Unknowns W_{i, a} at index i * rD + a (total sDim * rD unknowns):
                         sum_a rho[i][a][b] W_{j,a} - sum_a rho[j][a][b] W_{i,a} - sum_k c_{i,j}^k W_{k,b} = -gamma(i,j)_b *)
                      val nVars = sDim * rD
                      val solver = newLinSolver (ctx, nVars)
                      val consistent = Array.array (1, true)
                      val rowBuf = Array.array (nVars, z)
                      fun clearBuf u = if u >= nVars then () else (Array.update (rowBuf, u, z); clearBuf (u + 1))

                      fun loopIJ (i, j) =
                        if not (Array.sub (consistent, 0)) orelse i >= sDim then ()
                        else if j >= sDim then loopIJ (i + 1, i + 2)
                        else
                          let
                            val brIJ = LieAlg.bracket (alg, Vector.sub (uBasis, i), Vector.sub (uBasis, j))
                            val cij = Vector.sub (Vector.sub (qTbl, i), j)
                            val liftBr =
                              let
                                fun sumK (k, acc) =
                                  if k >= sDim then acc
                                  else
                                    let val ck = Vector.sub (cij, k) in
                                      if isZ ck then sumK (k + 1, acc)
                                      else sumK (k + 1, vecAdd ctx (acc, vecScale ctx (ck, Vector.sub (uBasis, k))))
                                    end
                              in
                                sumK (0, zeroVec (ctx, aDim))
                              end
                            val gammaCoords = VS.coordinates (rSp, vecSub ctx (brIJ, liftBr))
                            fun loopB b =
                              if not (Array.sub (consistent, 0)) orelse b >= rD then ()
                              else
                                let
                                  val () = clearBuf 0
                                  fun addA a =
                                    if a >= rD then ()
                                    else
                                      let
                                        val rIA = Vector.sub (Vector.sub (Vector.sub (rho, i), a), b)
                                        val () =
                                          if not (isZ rIA) then
                                            let val idx = j * rD + a in
                                              Array.update (rowBuf, idx, addK (Array.sub (rowBuf, idx), rIA))
                                            end
                                          else ()
                                        val rJA = Vector.sub (Vector.sub (Vector.sub (rho, j), a), b)
                                        val () =
                                          if not (isZ rJA) then
                                            let val idx = i * rD + a in
                                              Array.update (rowBuf, idx, subK (Array.sub (rowBuf, idx), rJA))
                                            end
                                          else ()
                                      in
                                        addA (a + 1)
                                      end
                                  val () = addA 0
                                  fun addKTerm k =
                                    if k >= sDim then ()
                                    else
                                      let val ck = Vector.sub (cij, k) in
                                        if not (isZ ck) then
                                          let val idx = k * rD + b in
                                            Array.update (rowBuf, idx, subK (Array.sub (rowBuf, idx), ck))
                                          end
                                        else ();
                                        addKTerm (k + 1)
                                      end
                                  val () = addKTerm 0
                                  val rhs = negK (Vector.sub (gammaCoords, b))
                                  val ok = solverAddEq (solver, Array.tabulate (nVars, fn u => Array.sub (rowBuf, u)), rhs)
                                  val () = if not ok then Array.update (consistent, 0, false) else ()
                                in
                                  loopB (b + 1)
                                end
                            val () = loopB 0
                          in
                            loopIJ (i, j + 1)
                          end
                      val () = loopIJ (0, 1)
                    in
                      if not (Array.sub (consistent, 0)) then
                        E.raiseError (E.Unsupported, "LieStruct.leviDecomposition",
                          "Lie algebra admits no Levi complement over this field")
                      else
                        let
                          val sol = solverOneSolution solver
                          val leviVecs =
                            List.tabulate (sDim, fn i =>
                              let
                                val wCoords = Vector.tabulate (rD, fn a => Vector.sub (sol, i * rD + a))
                              in
                                vecAdd ctx (Vector.sub (uBasis, i), VS.fromCoordinates (rSp, wCoords))
                              end)
                        in
                          VS.fromGenerators (ctx, aDim, leviVecs)
                        end
                    end
                end
            end

          val leviSp = findLeviSpace (l, radSp)
        in
          {
            radicalBasis = VS.basisMatrix radSp,
            leviBasis = VS.basisMatrix leviSp,
            leviSubalg = subalgFromClosedSpace (l, leviSp),
            radicalSubalg = subalgFromClosedSpace (l, radSp)
          }
        end
    end

  (* ---- 6. Abstract Jordan-Chevalley decomposition (Newton-Hensel on minimal polynomial) ---- *)

  fun jordanDecomposition (l : 'k lie_alg, x : 'k elt) : {semisimple : 'k elt, nilpotent : 'k elt} =
    let
      val ctx = LieAlg.field l
      val r = #ring ctx
      val d = LieAlg.dim l
      val () =
        if #characteristic r <> z0 then
          E.raiseError (E.Unsupported, "LieStruct.jordanDecomposition",
            "Jordan-Chevalley decomposition requires characteristic 0")
        else if not (isSemisimple l) then
          E.raiseError (E.Domain, "LieStruct.jordanDecomposition",
            "Jordan-Chevalley decomposition requires a semisimple Lie algebra")
        else if Vector.length x <> d then
          E.raiseError (E.DimensionMismatch, "LieStruct.jordanDecomposition",
            "element length does not match Lie algebra dimension")
        else ()
    in
      if vecIsZero ctx x then {semisimple = x, nilpotent = x}
      else
        let
          val adX = LieAlg.adjointMatrix (l, x)
          val m = MatCtx.minPoly ctx adX
          val dm = PolyCtx.deriv r m
          val g = PolyCtx.gcd ctx (m, dm)
        in
          if PolyCtx.degree g = 0 then
            (* Minimal polynomial is already square-free: x is semisimple! *)
            {semisimple = x, nilpotent = LieAlg.zero l}
          else
            let
              (* f = square-free part of m; compute P(t) with f(P(t)) = 0 mod m and P(t) = t mod f
                 via quadratic Newton iteration P_{k+1} = P_k - f(P_k) * f'(P_k)^-1 mod m. *)
              val (f, _) = PolyCtx.divRem ctx (m, g)
              val f' = PolyCtx.deriv r f
              fun polyMod (a, md) = #2 (PolyCtx.divRem ctx (a, md))
              fun polyCompMod (a, b, md) =
                let
                  val da = PolyCtx.degree a
                in
                  if da < 0 then Vector.fromList []
                  else
                    let
                      fun horner (k, acc) =
                        if k < 0 then acc
                        else
                          let
                            val cPoly = Vector.fromList [Vector.sub (a, k)]
                            val acc' = PolyCtx.add r (polyMod (PolyCtx.mul r (acc, b), md), cPoly)
                          in
                            horner (k - 1, acc')
                          end
                    in
                      horner (da - 1, Vector.fromList [Vector.sub (a, da)])
                    end
                end
              fun newton (pCur, stepsLeft) =
                let
                  val fp = polyCompMod (f, pCur, m)
                in
                  if PolyCtx.degree fp < 0 orelse stepsLeft <= 0 then pCur
                  else
                    let
                      val dfp = polyCompMod (f', pCur, m)
                      val {u, ...} = PolyCtx.gcdExt ctx (dfp, m)
                      val delta = polyMod (PolyCtx.mul r (fp, u), m)
                      val pNext = polyMod (PolyCtx.sub r (pCur, delta), m)
                    in
                      newton (pNext, stepsLeft - 1)
                    end
                end
              val tPoly = Vector.fromList [#zero r, #one r]
              val sPoly = newton (tPoly, 16)
              val sMat = polyEvalMat (ctx, sPoly, adX)

              (* Recover unique x_s in L with ad_{x_s} = sMat (injective since Z(L) = 0!) *)
              val ads = Vector.tabulate (d, fn i => LieAlg.adjointMatrix (l, basisVec (ctx, d, i)))
              val solver = newLinSolver (ctx, d)
              fun addEqs (a, b) =
                if a >= d then ()
                else if b >= d then addEqs (a + 1, 0)
                else
                  let
                    val row = Array.tabulate (d, fn i => Vector.sub (Vector.sub (Vector.sub (ads, i), a), b))
                    val rhs = Vector.sub (Vector.sub (sMat, a), b)
                    val _ = solverAddEq (solver, row, rhs)
                  in
                    addEqs (a, b + 1)
                  end
              val () = addEqs (0, 0)
              val xs = solverOneSolution solver
              val xn = LieAlg.sub (l, x, xs)
            in
              {semisimple = xs, nilpotent = xn}
            end
        end
    end

  (* ---- 7. Jacobson-Morozov sl_2-triple (Kostant / Bourbaki Ch. VIII sec 11.2) ---- *)

  fun sl2Triple (bdg : budget) (l : 'k lie_alg, e : 'k elt) : 'k sl2_triple =
    let
      val ctx = LieAlg.field l
      val r = #ring ctx
      val d = LieAlg.dim l
      val () = LieBudget.checkLieDim (bdg, "LieStruct.sl2Triple", d)
      val () =
        if #characteristic r <> z0 then
          E.raiseError (E.Unsupported, "LieStruct.sl2Triple",
            "Jacobson-Morozov theorem requires characteristic 0")
        else if not (isSemisimple l) then
          E.raiseError (E.Domain, "LieStruct.sl2Triple",
            "Lie algebra must be semisimple")
        else if Vector.length e <> d then
          E.raiseError (E.DimensionMismatch, "LieStruct.sl2Triple",
            "element length does not match Lie algebra dimension")
        else if vecIsZero ctx e then
          E.raiseError (E.Domain, "LieStruct.sl2Triple",
            "element e must be nonzero nilpotent")
        else ()
      val adE = LieAlg.adjointMatrix (l, e)
      val () =
        if not (isNilpotentMat (ctx, adE)) then
          E.raiseError (E.Domain, "LieStruct.sl2Triple",
            "element e is not ad-nilpotent")
        else ()

      (* Step 1: Solve y * (ad_e)^2 = -2 * e so that h = [e, y] satisfies [h, e] = 2 * e! *)
      val adE2 = MatCtx.mul r (adE, adE)
      val mTwoE = vecScale ctx (#fromInt r (IntInf.fromInt ~2), e)
      val y =
        case MatCtx.inverseImage ctx (adE2, Vector.fromList [mTwoE]) of
          NONE => E.raiseError (E.Domain, "LieStruct.sl2Triple",
            "failed to solve Jacobson-Morozov equation [[e, y], e] = 2e")
        | SOME solMat => Vector.sub (solMat, 0)
      val h = LieAlg.bracket (l, e, y)

      (* Step 2: Solve unique f with f * (ad_h - 2I) = 0 (i.e. [h, f] = -2f) and f * ad_e = -h (i.e. [e, f] = h)! *)
      val adH = LieAlg.adjointMatrix (l, h)
      val adHm2 = MatCtx.subMat r (adH, matScale (ctx, #fromInt r z2, matIdentity (ctx, d)))
      val negH = vecNeg ctx h
      val solver = newLinSolver (ctx, d)
      val z = #zero r
      fun addCols col =
        if col >= d then ()
        else
          let
            val row1 = Array.tabulate (d, fn i => Vector.sub (Vector.sub (adHm2, i), col))
            val _ = solverAddEq (solver, row1, z)
            val row2 = Array.tabulate (d, fn i => Vector.sub (Vector.sub (adE, i), col))
            val _ = solverAddEq (solver, row2, Vector.sub (negH, col))
          in
            addCols (col + 1)
          end
      val () = addCols 0
      val f = solverOneSolution solver
    in
      {e = e, h = h, f = f}
    end

  (* ---- 8. Weighted Dynkin diagrams & Bala-Carter nilpotent orbits ---- *)

  (* Reflect coweight w_i = alpha_i(h) into dominant chamber under dual Weyl reflections
     w_i <- w_i - w_j * C[i, j] until all w_i >= 0! *)
  fun dominantCoweight (cmat : IntMat.t, wInit : int vector) : int vector =
    let
      val r = IntMat.rows cmat
      val arr = Array.tabulate (r, fn i => Vector.sub (wInit, i))
      fun findNeg i =
        if i >= r then NONE
        else if Array.sub (arr, i) < 0 then SOME i
        else findNeg (i + 1)
      fun lp steps =
        if steps > 10000 then Array.vector arr
        else
          case findNeg 0 of
            NONE => Array.vector arr
          | SOME j =>
              let val wj = Array.sub (arr, j) in
                let
                  fun upd i =
                    if i >= r then ()
                    else (
                      Array.update (arr, i, Array.sub (arr, i) - wj * IntInf.toInt (IntMat.sub (cmat, i, j)));
                      upd (i + 1)
                    )
                in
                  upd 0;
                  lp (steps + 1)
                end
              end
    in
      lp 0
    end

  (* Extract Jordan partition from weighted Dynkin diagram for classical irreducible types A, B, C, D. *)
  fun classicalPartitionOpt (cname : cartan_name, wdd : int vector) : int list option =
    let
      fun peelSl2Weights (ms : int list) : int list =
        let
          val sorted = ListSort.sort (fn (a, b) => Int.compare (b, a)) ms
          fun removeOnce (_, []) = []
            | removeOnce (x, y :: ys) = if x = y then ys else y :: removeOnce (x, ys)
          fun removeChain (m, cur, list) =
            if cur < ~m then list
            else removeChain (m, cur - 2, removeOnce (cur, list))
          fun lp ([], parts) = ListSort.sort (fn (a, b) => Int.compare (b, a)) parts
            | lp (top :: rest, parts) =
                let val next = removeChain (top, top - 2, rest) in
                  lp (next, (top + 1) :: parts)
                end
        in
          lp (sorted, [])
        end
    in
      case cname of
        [cp] =>
          let val r = #rank cp in
            case #family cp of
              Cartan.A =>
                (* t_0 = (1/(r+1)) * sum_{k=0}^{r-1} (r - k) * w_k, t_{k+1} = t_k - w_k *)
                let
                  fun sumNum (k, acc) =
                    if k >= r then acc
                    else sumNum (k + 1, acc + (r - k) * Vector.sub (wdd, k))
                  val num = sumNum (0, 0)
                  val den = r + 1
                in
                  if num mod den <> 0 then NONE
                  else
                    let
                      fun build (k, tk, acc) =
                        if k >= r then List.rev (tk :: acc)
                        else build (k + 1, tk - Vector.sub (wdd, k), tk :: acc)
                    in
                      SOME (peelSl2Weights (build (0, num div den, [])))
                    end
                end
            | Cartan.B =>
                (* B_r: alpha_{r-1} short => eps_{r-1} = w_{r-1}, eps_k = w_k + eps_{k+1}; weights = 0, +-eps_k *)
                let
                  fun build (k, prev, acc) =
                    if k < 0 then 0 :: acc
                    else
                      let val ek = Vector.sub (wdd, k) + prev in
                        build (k - 1, ek, ek :: (~ek) :: acc)
                      end
                in
                  SOME (peelSl2Weights (build (r - 1, 0, [])))
                end
            | Cartan.C =>
                (* C_r: alpha_{r-1} long => eps_{r-1} = w_{r-1}/2, eps_k = w_k + eps_{k+1}; weights = +-eps_k *)
                let
                  val wLast = Vector.sub (wdd, r - 1)
                in
                  if wLast mod 2 <> 0 then NONE
                  else
                    let
                      val eLast = wLast div 2
                      fun build (k, prev, acc) =
                        if k < 0 then acc
                        else
                          let val ek = Vector.sub (wdd, k) + prev in
                            build (k - 1, ek, ek :: (~ek) :: acc)
                          end
                    in
                      SOME (peelSl2Weights (build (r - 2, eLast, [eLast, ~eLast])))
                    end
                end
            | Cartan.D =>
                (* D_r (r >= 4): eps_{r-1} = (w_{r-1} - w_{r-2})/2, eps_{r-2} = (w_{r-1} + w_{r-2})/2, eps_k = w_k + eps_{k+1} *)
                if r < 4 then NONE
                else
                  let
                    val wa = Vector.sub (wdd, r - 2)
                    val wb = Vector.sub (wdd, r - 1)
                  in
                    if (wa + wb) mod 2 <> 0 then NONE
                    else
                      let
                        val er1 = (wb - wa) div 2
                        val er2 = (wb + wa) div 2
                        fun build (k, prev, acc) =
                          if k < 0 then acc
                          else
                            let val ek = Vector.sub (wdd, k) + prev in
                              build (k - 1, ek, ek :: (~ek) :: acc)
                            end
                      in
                        SOME (peelSl2Weights (build (r - 3, er2, [er2, ~er2, er1, ~er1])))
                      end
                  end
            | _ => NONE
          end
      | _ => NONE
    end

  fun cmpIntVec (u : int vector, v : int vector) : order =
    let
      val n = Vector.length u
      fun lp i =
        if i >= n then EQUAL
        else
          case Int.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => lp (i + 1)
          | ord => ord
    in
      case Int.compare (n, Vector.length v) of
        EQUAL => lp 0
      | ord => ord
    end

  (* Bala-Carter / Dynkin-Kostant classification of all nilpotent orbits of split char-0 semisimple L.
     Enumerates all standard Levi subsets J <= Delta and distinguished parabolic subsets S <= J
     satisfying dim(m_0) = dim(m_2), deduplicates by dominant weighted Dynkin diagram, and constructs
     explicit verified Jacobson-Morozov sl_2-triples {e, h, f} in L for every orbit! *)
  fun nilpotentOrbits (bdg : budget) (l : 'k lie_alg) : 'k nilpotent_orbit list =
    let
      val ctx = LieAlg.field l
      val rCtx = #ring ctx
      val d = LieAlg.dim l
      val () = LieBudget.checkLieDim (bdg, "LieStruct.nilpotentOrbits", d)
      val () =
        if #characteristic rCtx <> z0 then
          E.raiseError (E.Unsupported, "LieStruct.nilpotentOrbits",
            "nilpotent orbit classification requires characteristic 0")
        else if not (isSemisimple l) then
          E.raiseError (E.Domain, "LieStruct.nilpotentOrbits",
            "Lie algebra must be semisimple")
        else ()

      val hSp = findSplitCartan (bdg, l)
      val cb = chevalleyBasis bdg (l, hSp)
      val rd = #rootDatum cb
      val rs = RootDatum.rootSystem rd
      val rk = RootSys.rank rs
      val () =
        if rk > 10 then
          E.raiseError (E.Budget, "LieStruct.nilpotentOrbits",
            "rank exceeds Bala-Carter enumeration budget")
        else ()
      val cmat = RootDatum.cartanMatrix rd
      val cname = Cartan.canonicalizeName (RootDatum.cartanName rd)
      val nPos = RootSys.numPosRoots rs
      val posVecs = #posRootVecs cb
      val negVecs = #negRootVecs cb
      val hVecs = #cartanVecs cb

      (* Simple-root integer coordinates of all positive roots *)
      val posSimpleCoords =
        Vector.tabulate (nPos, fn idx =>
          Vector.map (fn q => IntInf.toInt (Q.num q)) (#simpleCoords (RootSys.rootInfo (rs, idx))))

      (* Determine whether each simple root is short when the component is non-simply-laced *)
      val hasShortLong = not (Cartan.isSimplyLaced (RootSys.cartan rs))
      val isShortSimple =
        Vector.tabulate (rk, fn i => hasShortLong andalso RootSys.isShortRoot (rs, i))

      (* Format standard Bala-Carter label for Levi J and zero-subset S <= J *)
      fun formatBalaCarter (jList : int list, sList : int list) : string =
        if List.null jList then "0"
        else
          let
            val jVec = Vector.fromList jList
            val k = Vector.length jVec
            val subCMat =
              IntMat.tabulate (k, k, fn (a, b) =>
                IntMat.sub (cmat, Vector.sub (jVec, a), Vector.sub (jVec, b)))
            val subCart = Cartan.fromCartanMatrix subCMat
            (* Connected components of J so we can annotate short components with "~" and a_m! *)
            val visited = Array.array (k, false)
            val sSet = Array.tabulate (rk, fn i => List.exists (fn x => x = i) sList)
            fun getComp start =
              let
                fun bfs ([], acc) = ListSort.sort Int.compare acc
                  | bfs (u :: q, acc) =
                      let
                        fun scan (v, qA) =
                          if v >= k then qA
                          else if Array.sub (visited, v) then scan (v + 1, qA)
                          else if IntMat.sub (subCMat, u, v) <> z0 then
                            (Array.update (visited, v, true); scan (v + 1, v :: qA))
                          else scan (v + 1, qA)
                        val q' = scan (0, q)
                      in
                        bfs (q', u :: acc)
                      end
                val () = Array.update (visited, start, true)
              in
                bfs ([start], [])
              end
            fun collectComps (u, acc) =
              if u >= k then List.rev acc
              else if Array.sub (visited, u) then collectComps (u + 1, acc)
              else collectComps (u + 1, getComp u :: acc)
            val comps = collectComps (0, [])
            fun labelComp (comp : int list) : string =
              let
                val cVec = Vector.fromList comp
                val ck = Vector.length cVec
                val cM = IntMat.tabulate (ck, ck, fn (a, b) =>
                  IntMat.sub (subCMat, Vector.sub (cVec, a), Vector.sub (cVec, b)))
                val baseName = Cartan.formatName (Cartan.canonicalizeName (Cartan.name (Cartan.fromCartanMatrix cM)))
                val allShort = List.all (fn a => Vector.sub (isShortSimple, Vector.sub (jVec, a))) comp
                val prefix = if allShort then "~" else ""
                val numZero =
                  List.length (List.filter (fn a => Array.sub (sSet, Vector.sub (jVec, a))) comp)
                val suffix = if numZero = 0 then "" else "(a" ^ Int.toString numZero ^ ")"
              in
                prefix ^ baseName ^ suffix
              end
            val _ = subCart
          in
            String.concatWith "+" (List.map labelComp comps)
          end

      (* Compute orbit dimension from dominant WDD: dim(g) - dim(g_0) - dim(g_1). *)
      fun orbitDimFromWdd (wdd : int vector) : int =
        let
          fun countRoots (idx, zCnt, oneCnt) =
            if idx >= nPos then (zCnt, oneCnt)
            else
              let
                val sc = Vector.sub (posSimpleCoords, idx)
                fun dot (i, acc) =
                  if i >= rk then acc
                  else dot (i + 1, acc + Vector.sub (sc, i) * Vector.sub (wdd, i))
                val v = dot (0, 0)
              in
                if v = 0 then countRoots (idx + 1, zCnt + 2, oneCnt)
                else if v = 1 then countRoots (idx + 1, zCnt, oneCnt + 1)
                else countRoots (idx + 1, zCnt, oneCnt)
              end
          val (zRoots, oneRoots) = countRoots (0, 0, 0)
        in
          d - (rk + zRoots) - oneRoots
        end

      (* Construct exact sl_2-triple {e, h, f} for a distinguished pair (J, S) with h in h_J. *)
      fun constructDistinguishedTriple (jList : int list, sList : int list)
          : 'k sl2_triple * int vector =
        let
          val jVec = Vector.fromList jList
          val k = Vector.length jVec
          val inJ = Array.tabulate (rk, fn i => List.exists (fn x => x = i) jList)
          val inS = Array.tabulate (rk, fn i => List.exists (fn x => x = i) sList)

          (* Solve C_J * c^T = target_J where target_a = 0 if jVec[a] in S else 2.
             Note: alpha_i(sum_b c_b h_{j_b}) = sum_b C[i, j_b] * c_b! *)
          val cSubRat =
            RatMat.fromIntMat (IntMat.tabulate (k, k, fn (a, b) =>
              IntMat.sub (cmat, Vector.sub (jVec, a), Vector.sub (jVec, b))))
          val rhsCol =
            RatMat.fromRows (Vector.tabulate (k, fn a =>
              Vector.fromList [Q.fromInt (if Array.sub (inS, Vector.sub (jVec, a)) then 0 else 2)]))
          val cSolMat = valOf (RatMat.solveRightOpt (cSubRat, rhsCol))
          val cRat = Vector.tabulate (k, fn a => RatMat.sub (cSolMat, a, 0))

          (* Build h = sum_a cRat[a] * h_{jVec[a]} in L *)
          val hElt =
            let
              fun lp (a, acc) =
                if a >= k then acc
                else
                  let
                    val ca = #fromRational ctx (Vector.sub (cRat, a))
                    val ha = Vector.sub (hVecs, Vector.sub (jVec, a))
                  in
                    lp (a + 1, vecAdd ctx (acc, vecScale ctx (ca, ha)))
                  end
            in
              lp (0, LieAlg.zero l)
            end

          (* Compute w_i = alpha_i(h) = sum_b C[i, j_b] * c_b in Z and reflect to dominant WDD! *)
          val rawW =
            Vector.tabulate (rk, fn i =>
              let
                fun lp (b, acc) =
                  if b >= k then IntInf.toInt (Q.num acc)
                  else
                    let val term = Q.* (Q.fromIntInf (IntMat.sub (cmat, i, Vector.sub (jVec, b))),
                                        Vector.sub (cRat, b)) in
                      lp (b + 1, Q.+ (acc, term))
                    end
              in
                lp (0, Q.zero)
              end)
          val wdd = dominantCoweight (cmat, rawW)

          (* Collect positive roots of Levi Phi_J^+ of degree 0 and degree 2 *)
          fun rootDegInJ (idx : int) : int option =
            let
              val sc = Vector.sub (posSimpleCoords, idx)
              fun lp (i, degAcc) =
                if i >= rk then SOME degAcc
                else
                  let val ci = Vector.sub (sc, i) in
                    if ci > 0 andalso not (Array.sub (inJ, i)) then NONE
                    else if ci > 0 andalso not (Array.sub (inS, i)) then lp (i + 1, degAcc + 2 * ci)
                    else lp (i + 1, degAcc)
                  end
            in
              lp (0, 0)
            end

          val (deg0Pos, deg2Pos) =
            let
              fun lp (idx, zAcc, twoAcc) =
                if idx >= nPos then (List.rev zAcc, List.rev twoAcc)
                else
                  case rootDegInJ idx of
                    SOME 0 => lp (idx + 1, idx :: zAcc, twoAcc)
                  | SOME 2 => lp (idx + 1, zAcc, idx :: twoAcc)
                  | _ => lp (idx + 1, zAcc, twoAcc)
            in
              lp (0, [], [])
            end

          val deg2Vec = Vector.fromList deg2Pos
          val m2Dim = Vector.length deg2Vec
          val m0Basis =
            Vector.fromList (
              List.map (fn a => Vector.sub (hVecs, Vector.sub (jVec, a))) (List.tabulate (k, fn a => a))
              @ List.map (fn idx => Vector.sub (posVecs, idx)) deg0Pos
              @ List.map (fn idx => Vector.sub (negVecs, idx)) deg0Pos)
          val m2Basis = Vector.map (fn idx => Vector.sub (posVecs, idx)) deg2Vec
          val m2Space = VS.fromGenerators (ctx, d, Vector.foldr op:: [] m2Basis)
          val mNeg2Basis = Vector.map (fn idx => Vector.sub (negVecs, idx)) deg2Vec

          (* Find generic e in m_2 such that ad_e : m_0 -> m_2 is bijective (rank = m2Dim) *)
          fun buildE (coeffs : int list) : 'k elt =
            let
              fun lp ([], _, acc) = acc
                | lp (c :: cs, i, acc) =
                    if c = 0 then lp (cs, i + 1, acc)
                    else
                      lp (cs, i + 1,
                          vecAdd ctx (acc, vecScale ctx (#fromInt rCtx (IntInf.fromInt c),
                                                         Vector.sub (m2Basis, i))))
            in
              lp (coeffs, 0, LieAlg.zero l)
            end

          fun isBijectiveOnM0 (eCand : 'k elt) : bool =
            let
              val mat =
                Vector.tabulate (Vector.length m0Basis, fn i =>
                  VS.coordinates (m2Space, LieAlg.bracket (l, eCand, Vector.sub (m0Basis, i))))
            in
              MatCtx.rank ctx mat = m2Dim
            end

          fun findGoodE (tries : int, rng : Random.gen) : 'k elt =
            if tries = 0 then
              let val eAll1 = buildE (List.tabulate (m2Dim, fn _ => 1)) in
                if isBijectiveOnM0 eAll1 then eAll1
                else findGoodE (1, rng)
              end
            else if tries > 64 then
              E.raiseError (E.Domain, "LieStruct.nilpotentOrbits",
                "failed to find generic distinguished nilpotent element")
            else
              let
                val hi = if tries < 10 then 3 else 7
                fun draw (i, g, acc) =
                  if i >= m2Dim then (List.rev acc, g)
                  else
                    let val (c, g') = Random.int (~hi, hi) g in
                      draw (i + 1, g', (if c = 0 then 1 else c) :: acc)
                    end
                val (cs, rng') = draw (0, rng, [])
                val eCand = buildE cs
              in
                if isBijectiveOnM0 eCand then eCand
                else findGoodE (tries + 1, rng')
              end

          val eElt =
            if List.null sList then buildE (List.tabulate (m2Dim, fn _ => 1))
            else findGoodE (0, Random.fromSeed 0w2026)

          (* Solve unique f = sum_a x_a * f_{deg2[a]} in m_{-2} satisfying [e, f] = h! *)
          val solver = newLinSolver (ctx, m2Dim)
          val brCols =
            Vector.tabulate (m2Dim, fn a => LieAlg.bracket (l, eElt, Vector.sub (mNeg2Basis, a)))
          fun addCoordEq coord =
            if coord >= d then ()
            else
              let
                val row = Array.tabulate (m2Dim, fn a => Vector.sub (Vector.sub (brCols, a), coord))
                val _ = solverAddEq (solver, row, Vector.sub (hElt, coord))
              in
                addCoordEq (coord + 1)
              end
          val () = addCoordEq 0
          val fCoords = solverOneSolution solver
          val fElt =
            let
              fun lp (a, acc) =
                if a >= m2Dim then acc
                else
                  let val c = Vector.sub (fCoords, a) in
                    if #isZero rCtx c then lp (a + 1, acc)
                    else lp (a + 1, vecAdd ctx (acc, vecScale ctx (c, Vector.sub (mNeg2Basis, a))))
                  end
            in
              lp (0, LieAlg.zero l)
            end
        in
          ({e = eElt, h = hElt, f = fElt}, wdd)
        end

      (* Purely combinatorial check: is parabolic (J, S) distinguished (dim m_0 = dim m_2)?
         And compute its dominant WDD in microseconds BEFORE constructing (e, h, f)! *)
      fun checkDistinguishedWdd (jList : int list, sList : int list) : int vector option =
        let
          val k = List.length jList
          val inJ = Array.tabulate (rk, fn i => List.exists (fn x => x = i) jList)
          val inS = Array.tabulate (rk, fn i => List.exists (fn x => x = i) sList)
          fun countDegs (idx, d0, d2) =
            if idx >= nPos then (d0, d2)
            else
              let
                val sc = Vector.sub (posSimpleCoords, idx)
                fun lp (i, degAcc, ok) =
                  if not ok orelse i >= rk then (ok, degAcc)
                  else
                    let val ci = Vector.sub (sc, i) in
                      if ci > 0 andalso not (Array.sub (inJ, i)) then (false, 0)
                      else if ci > 0 andalso not (Array.sub (inS, i)) then lp (i + 1, degAcc + 2 * ci, true)
                      else lp (i + 1, degAcc, true)
                    end
                val (ok, degVal) = lp (0, 0, true)
              in
                if not ok then countDegs (idx + 1, d0, d2)
                else if degVal = 0 then countDegs (idx + 1, d0 + 1, d2)
                else if degVal = 2 then countDegs (idx + 1, d0, d2 + 1)
                else countDegs (idx + 1, d0, d2)
              end
          val (zPos, twoPos) = countDegs (0, 0, 0)
        in
          if k + 2 * zPos <> twoPos then NONE
          else
            let
              val jVec = Vector.fromList jList
              val cSubRat =
                RatMat.fromIntMat (IntMat.tabulate (k, k, fn (a, b) =>
                  IntMat.sub (cmat, Vector.sub (jVec, a), Vector.sub (jVec, b))))
              val rhsCol =
                RatMat.fromRows (Vector.tabulate (k, fn a =>
                  Vector.fromList [Q.fromInt (if Array.sub (inS, Vector.sub (jVec, a)) then 0 else 2)]))
              val cSolMat = valOf (RatMat.solveRightOpt (cSubRat, rhsCol))
              val rawW =
                Vector.tabulate (rk, fn i =>
                  let
                    fun lp (b, acc) =
                      if b >= k then IntInf.toInt (Q.num acc)
                      else
                        let val term = Q.* (Q.fromIntInf (IntMat.sub (cmat, i, Vector.sub (jVec, b))),
                                            RatMat.sub (cSolMat, b, 0)) in
                          lp (b + 1, Q.+ (acc, term))
                        end
                  in
                    lp (0, Q.zero)
                  end)
            in
              SOME (dominantCoweight (cmat, rawW))
            end
        end

      (* Enumerate all pairs (J, S) with S <= J <= {0..rk-1}, deduplicating by dominant WDD. *)
      fun enumerateSubsets (i : int, jAcc : int list, sAcc : int list,
                            found : (int vector * int list * int list) list)
          : (int vector * int list * int list) list =
        if i >= rk then
          let
            val jL = List.rev jAcc
            val sL = List.rev sAcc
          in
            if List.null jL then found
            else
              case checkDistinguishedWdd (jL, sL) of
                NONE => found
              | SOME wdd =>
                  if List.exists (fn (w, _, _) => cmpIntVec (w, wdd) = EQUAL) found then found
                  else (wdd, jL, sL) :: found
          end
        else
          (* 3 choices for node i: not in J; in J \ S (label 2); in S <= J (label 0) *)
          let
            val f1 = enumerateSubsets (i + 1, jAcc, sAcc, found)
            val f2 = enumerateSubsets (i + 1, i :: jAcc, sAcc, f1)
            val f3 = enumerateSubsets (i + 1, i :: jAcc, i :: sAcc, f2)
          in
            f3
          end

      val distinguished = enumerateSubsets (0, [], [], [])

      (* Build zero orbit + all nonzero orbits *)
      val zeroWdd = Vector.tabulate (rk, fn _ => 0)
      val zeroOrbit : 'k nilpotent_orbit = {
        weightedDynkin = zeroWdd,
        balaCarterLabel = "0",
        triple = {e = LieAlg.zero l, h = LieAlg.zero l, f = LieAlg.zero l},
        orbitDim = 0,
        partitionOpt = classicalPartitionOpt (cname, zeroWdd)
      }

      val nonzeroOrbits =
        List.map (fn (_, jL, sL) =>
          let
            val (tr, wdd) = constructDistinguishedTriple (jL, sL)
          in
            {
              weightedDynkin = wdd,
              balaCarterLabel = formatBalaCarter (jL, sL),
              triple = tr,
              orbitDim = orbitDimFromWdd wdd,
              partitionOpt = classicalPartitionOpt (cname, wdd)
            }
          end) distinguished

      fun cmpOrbit (o1 : 'k nilpotent_orbit, o2 : 'k nilpotent_orbit) : order =
        case Int.compare (#orbitDim o1, #orbitDim o2) of
          EQUAL => cmpIntVec (#weightedDynkin o1, #weightedDynkin o2)
        | ord => ord
    in
      ListSort.sort cmpOrbit (zeroOrbit :: nonzeroOrbits)
    end

  fun weightedDynkinDiagram (bdg : budget) (l : 'k lie_alg, e : 'k elt) : int vector =
    let
      val ctx = LieAlg.field l
      val rCtx = #ring ctx
      val d = LieAlg.dim l
      val () = LieBudget.checkLieDim (bdg, "LieStruct.weightedDynkinDiagram", d)
      val () =
        if #characteristic rCtx <> z0 then
          E.raiseError (E.Unsupported, "LieStruct.weightedDynkinDiagram",
            "weighted Dynkin diagram requires characteristic 0")
        else if not (isSemisimple l) then
          E.raiseError (E.Domain, "LieStruct.weightedDynkinDiagram",
            "Lie algebra must be semisimple")
        else if Vector.length e <> d then
          E.raiseError (E.DimensionMismatch, "LieStruct.weightedDynkinDiagram",
            "element length does not match Lie algebra dimension")
        else ()
      val adE = LieAlg.adjointMatrix (l, e)
      val () =
        if not (isNilpotentMat (ctx, adE)) then
          E.raiseError (E.Domain, "LieStruct.weightedDynkinDiagram",
            "element e is not ad-nilpotent")
        else ()
    in
      if vecIsZero ctx e then
        let val h0 = findSplitCartan (bdg, l) in
          Vector.tabulate (VS.dimension h0, fn _ => 0)
        end
      else
        let
          val {h, ...} = sl2Triple bdg (l, e)
          val h0 = findSplitCartan (bdg, l)
          (* Find a split Cartan subalgebra H containing h *)
          val hContaining =
            if VS.member (h0, h) then h0
            else
              let
                val centRes = LieAlg.centralizer (l, VS.fromGenerators (ctx, d, [h]))
                val mAlg = #subalg centRes
                val hm =
                  (cartanSubalgebraDet bdg mAlg
                   handle E.Error _ => #1 (cartanSubalgebra bdg (Random.fromSeed 0w777, mAlg)))
                val hLifted =
                  VS.fromGenerators (ctx, d,
                    List.map (fn c => MM.applyHom (#inclusion centRes, c))
                             (Vector.foldr op:: [] (VS.basis hm)))
              in
                if isSplitCartan (l, hLifted) then hLifted
                else h0
              end
        in
          if VS.member (hContaining, h) then
            let
              val cb = chevalleyBasis bdg (l, hContaining)
              val rd = #rootDatum cb
              val cmat = RootDatum.cartanMatrix rd
              val rk = RootDatum.rank rd
              val posVecs = #posRootVecs cb
              (* Evaluate simple root alpha_i(h) directly via [h, e_i] = alpha_i(h) * e_i! *)
              val rawW =
                Vector.tabulate (rk, fn i =>
                  let
                    val ei = Vector.sub (posVecs, i)
                    val br = LieAlg.bracket (l, h, ei)
                    val kVal =
                      let
                        fun findNz j =
                          if j >= d then #zero rCtx
                          else
                            let val eij = Vector.sub (ei, j) in
                              if #isZero rCtx eij then findNz (j + 1)
                              else #divF ctx (Vector.sub (br, j), eij)
                            end
                      in
                        findNz 0
                      end
                  in
                    case liftToRatOpt (ctx, kVal) of
                      SOME q => IntInf.toInt (Q.num q)
                    | NONE => 0
                  end)
            in
              dominantCoweight (cmat, rawW)
            end
          else
            (* Fallback when Z_L(h) picked a non-split Cartan: match via ad_h integer eigenvalue multiset
               against nilpotentOrbits! *)
            let
              val adH = LieAlg.adjointMatrix (l, h)
              val (rts, _) = splitLinearRoots (ctx, MatCtx.charPoly ctx adH)
              fun eigenSig (m : 'k MatCtx.mat) : (int * int) list =
                let
                  val (rs, _) = splitLinearRoots (ctx, MatCtx.charPoly ctx m)
                  val ints =
                    List.map (fn (rt, mult) =>
                      (case liftToRatOpt (ctx, rt) of SOME q => IntInf.toInt (Q.num q) | NONE => 0, mult)) rs
                in
                  ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) ints
                end
              val _ = rts
              val targetSig = eigenSig adH
              val orbs = nilpotentOrbits bdg l
              fun matchOrb ([] : 'k nilpotent_orbit list) = E.raiseError (E.Domain, "LieStruct.weightedDynkinDiagram",
                    "failed to match nilpotent element to a weighted Dynkin diagram")
                | matchOrb ((orb : 'k nilpotent_orbit) :: rest) =
                    if eigenSig (LieAlg.adjointMatrix (l, #h (#triple orb))) = targetSig then
                      #weightedDynkin orb
                    else matchOrb rest
            in
              matchOrb orbs
            end
        end
    end
end
