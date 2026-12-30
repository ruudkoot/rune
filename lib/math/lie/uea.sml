(* Universal enveloping algebras `U(g)` (`H110`) with exact Poincare-Birkhoff-Witt
   (PBW) basis multiplication via commutation straightening, filtration degree,
   Hopf antipode, quadratic Casimir element, central subalgebra basis, and
   finite-dimensional highest-weight Verma quotients `L(lambda) = U(g) / I_lambda`.

   Implements: UEA where type 'k lie_alg = 'k LieAlg.t *)
structure Uea :> UEA where type 'k lie_alg = 'k LieAlg.t =
struct
  structure RC = RingCtx
  structure E = MathError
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

  type 'k lie_alg = 'k LieAlg.t
  type pbw_mono = (int * int) list

  type 'k t = {
    lie : 'k LieAlg.t,
    field : 'k RC.field_ctx,
    dim : int,
    (* sparseBrackets[j][i] = sparse terms of [x_j, x_i] for j > i *)
    sparseBrackets : (int * 'k) list vector vector
  }

  (* Canonical sorted list of (coeff, pbw_mono) pairs with nonzero coeffs and strictly ascending cmpMono. *)
  type 'k elt = ('k * pbw_mono) list

  type 'k verma_quotient = {
    highestWeight : 'k vector,
    dim : int,
    basis : pbw_mono vector,
    actionMatrices : 'k MatCtx.mat vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  (* ---- Monomial ordering, validation, and sparse combination helpers ---- *)

  fun monoDeg (m : pbw_mono) : int =
    List.foldl (fn ((_, e), acc) => acc + e) 0 m

  fun cmpMonoLex ([], []) : order = EQUAL
    | cmpMonoLex ([], _ :: _) = LESS
    | cmpMonoLex (_ :: _, []) = GREATER
    | cmpMonoLex ((i1, e1) :: r1, (i2, e2) :: r2) =
        (case Int.compare (i1, i2) of
           EQUAL =>
             (case Int.compare (e1, e2) of
                EQUAL => cmpMonoLex (r1, r2)
              | ord => ord)
         | ord => ord)

  fun cmpMono (m1 : pbw_mono, m2 : pbw_mono) : order =
    case Int.compare (monoDeg m1, monoDeg m2) of
      EQUAL => cmpMonoLex (m1, m2)
    | ord => ord

  fun validateMono (oper : string, numGens : int, m : pbw_mono) : unit =
    let
      fun lp (_, []) = ()
        | lp (prevIdx, (i, e) :: rest) =
            if i < 0 orelse i >= numGens then
              E.raiseError (E.Domain, oper,
                "PBW generator index " ^ Int.toString i ^ " out of bounds 0.." ^ Int.toString (numGens - 1))
            else if e <= 0 then
              E.raiseError (E.Domain, oper, "PBW monomial exponent must be positive")
            else if i <= prevIdx then
              E.raiseError (E.Domain, oper, "PBW monomial generator indices must be strictly ascending")
            else lp (i, rest)
    in
      lp (~1, m)
    end

  fun mergeTerms (ctx : 'k RC.field_ctx) (xs : 'k elt, ys : 'k elt) : 'k elt =
    let
      val r = #ring ctx
      val addK = #add r
      val isZ = #isZero r
      fun lp ([], bs) = bs
        | lp (a, []) = a
        | lp ((c1, m1) :: a, (c2, m2) :: b) =
            (case cmpMono (m1, m2) of
               LESS => (c1, m1) :: lp (a, (c2, m2) :: b)
             | GREATER => (c2, m2) :: lp ((c1, m1) :: a, b)
             | EQUAL =>
                 let val s = addK (c1, c2) in
                   if isZ s then lp (a, b)
                   else (s, m1) :: lp (a, b)
                 end)
    in
      lp (xs, ys)
    end

  fun scaleTerms (ctx : 'k RC.field_ctx) (c : 'k, xs : 'k elt) : 'k elt =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val mulK = #mul r
    in
      if isZ c then []
      else
        List.mapPartial (fn (a, m) =>
          let val p = mulK (c, a) in
            if isZ p then NONE else SOME (p, m)
          end) xs
    end

  fun negTerms (ctx : 'k RC.field_ctx) (xs : 'k elt) : 'k elt =
    let val negK = #neg (#ring ctx) in
      List.map (fn (c, m) => (negK c, m)) xs
    end

  (* ---- Construction and inspection ---- *)

  fun make (bdg : budget) (l : 'k lie_alg) : 'k t =
    let
      val d = LieAlg.dim l
      val () = LieBudget.checkLieDim (bdg, "Uea.make", d)
      val ctx = LieAlg.field l
      val isZ = #isZero (#ring ctx)
      val tbl = LieAlg.structureConstants l
      val sp =
        Vector.tabulate (d, fn j =>
          Vector.tabulate (j, fn i =>
            let
              val v = Vector.sub (Vector.sub (tbl, j), i)
              fun collect (k, acc) =
                if k < 0 then acc
                else
                  let val c = Vector.sub (v, k) in
                    if isZ c then collect (k - 1, acc)
                    else collect (k - 1, (k, c) :: acc)
                  end
            in
              collect (d - 1, [])
            end))
    in
      {
        lie = l,
        field = ctx,
        dim = d,
        sparseBrackets = sp
      }
    end

  fun lieAlgebra (u : 'k t) : 'k lie_alg = #lie u
  fun field (u : 'k t) : 'k RC.field_ctx = #field u
  fun numGenerators (u : 'k t) : int = #dim u

  fun zero (_ : 'k t) : 'k elt = []

  fun one (u : 'k t) : 'k elt = [(#one (#ring (#field u)), [])]

  fun fromScalar (u : 'k t, c : 'k) : 'k elt =
    if #isZero (#ring (#field u)) c then []
    else [(c, [])]

  fun generator (u : 'k t, i : int) : 'k elt =
    if i < 0 orelse i >= #dim u then
      E.raiseError (E.Domain, "Uea.generator",
        "generator index " ^ Int.toString i ^ " out of bounds")
    else
      [(#one (#ring (#field u)), [(i, 1)])]

  fun fromLieElt (u : 'k t, v : 'k vector) : 'k elt =
    let
      val d = #dim u
      val () =
        if Vector.length v <> d then
          E.raiseError (E.DimensionMismatch, "Uea.fromLieElt",
            "vector length does not match Lie algebra dimension")
        else ()
      val isZ = #isZero (#ring (#field u))
      fun lp (i, acc) =
        if i < 0 then acc
        else
          let val c = Vector.sub (v, i) in
            if isZ c then lp (i - 1, acc)
            else lp (i - 1, (c, [(i, 1)]) :: acc)
          end
    in
      lp (d - 1, [])
    end

  fun fromTerms (u : 'k t, terms : ('k * pbw_mono) list) : 'k elt =
    let
      val ctx = #field u
      val isZ = #isZero (#ring ctx)
      val d = #dim u
      val () = List.app (fn (_, m) => validateMono ("Uea.fromTerms", d, m)) terms
      val nz = List.filter (fn (c, _) => not (isZ c)) terms
      val sorted = ListSort.sort (fn ((_, m1), (_, m2)) => cmpMono (m1, m2)) nz
      val addK = #add (#ring ctx)
      fun combine ([], acc) = List.rev acc
        | combine ((c, m) :: rest, []) = combine (rest, [(c, m)])
        | combine ((c, m) :: rest, (c0, m0) :: accRest) =
            if cmpMono (m, m0) = EQUAL then
              let val s = addK (c0, c) in
                if isZ s then combine (rest, accRest)
                else combine (rest, (s, m0) :: accRest)
              end
            else combine (rest, (c, m) :: (c0, m0) :: accRest)
    in
      combine (sorted, [])
    end

  fun toTerms (x : 'k elt) : ('k * pbw_mono) list = x

  fun isZero (_ : 'k t, x : 'k elt) : bool = List.null x

  fun equal (u : 'k t, x : 'k elt, y : 'k elt) : bool =
    let
      val eqK = #equal (#ring (#field u))
      fun lp ([], []) = true
        | lp ((c1, m1) :: r1, (c2, m2) :: r2) =
            cmpMono (m1, m2) = EQUAL andalso eqK (c1, c2) andalso lp (r1, r2)
        | lp _ = false
    in
      lp (x, y)
    end

  fun filtrationDegree (x : 'k elt) : int =
    List.foldl (fn ((_, m), mx) => Int.max (monoDeg m, mx)) ~1 x

  fun monoToString (m : pbw_mono) : string =
    case m of
      [] => "1"
    | _ =>
        String.concatWith "*" (List.map (fn (i, e) =>
          if e = 1 then "x" ^ Int.toString i
          else "x" ^ Int.toString i ^ "^" ^ Int.toString e) m)

  fun toString (u : 'k t, x : 'k elt) : string =
    case x of
      [] => "0"
    | _ =>
        let
          val r = #ring (#field u)
          val eqK = #equal r
          val o1 = #one r
          val m1 = #neg r o1
          val strK = #toString r
          fun fmtTerm (c, m) =
            if List.null m then strK c
            else if eqK (c, o1) then monoToString m
            else if eqK (c, m1) then "-" ^ monoToString m
            else "(" ^ strK c ^ ")*" ^ monoToString m
        in
          String.concatWith " + " (List.map fmtTerm x)
        end

  (* ---- PBW arithmetic and exact straightening ---- *)

  fun add (u : 'k t, x : 'k elt, y : 'k elt) : 'k elt = mergeTerms (#field u) (x, y)
  fun neg (u : 'k t, x : 'k elt) : 'k elt = negTerms (#field u) x
  fun sub (u : 'k t, x : 'k elt, y : 'k elt) : 'k elt = mergeTerms (#field u) (x, negTerms (#field u) y)
  fun scale (u : 'k t, c : 'k, x : 'k elt) : 'k elt = scaleTerms (#field u) (c, x)

  (* Core PBW left-multiplication of canonical PBW monomial `m` by single generator `x_j`:
       x_j * (x_i^e * rest):
         j < i  => x_j * x_i^e * rest                        (O(1))
         j = i  => x_i^{e+1} * rest                          (O(1))
         j > i  => x_i * (x_j * x_i^{e-1} * rest) + [x_j, x_i] * (x_i^{e-1} * rest) *)
  fun mulGenLeftMono (u : 'k t, j : int, m : pbw_mono) : 'k elt =
    let
      val ctx = #field u
      val o1 = #one (#ring ctx)
    in
      case m of
        [] => [(o1, [(j, 1)])]
      | (i, e) :: rest =>
          if j < i then [(o1, (j, 1) :: m)]
          else if j = i then [(o1, (i, e + 1) :: rest)]
          else
            let
              val mTail = if e = 1 then rest else (i, e - 1) :: rest
              val r1 = mulGenLeftMono (u, j, mTail)
              val term1 =
                List.foldl (fn ((c, tm), acc) =>
                  mergeTerms ctx (acc, scaleTerms ctx (c, mulGenLeftMono (u, i, tm)))) [] r1
              val brJI = Vector.sub (Vector.sub (#sparseBrackets u, j), i)
              val term2 =
                List.foldl (fn ((k, c), acc) =>
                  mergeTerms ctx (acc, scaleTerms ctx (c, mulGenLeftMono (u, k, mTail)))) [] brJI
            in
              mergeTerms ctx (term1, term2)
            end
    end

  fun mulGenLeftElt (u : 'k t, j : int, x : 'k elt) : 'k elt =
    let val ctx = #field u in
      List.foldl (fn ((c, m), acc) =>
        mergeTerms ctx (acc, scaleTerms ctx (c, mulGenLeftMono (u, j, m)))) [] x
    end

  fun mulMonoUnbounded (u : 'k t, m1 : pbw_mono, m2 : pbw_mono) : 'k elt =
    let
      val ctx = #field u
      val o1 = #one (#ring ctx)
      (* Expand m1 into a reversed list of single generator indices so we fold right-to-left. *)
      fun expandRev ([], acc) = acc
        | expandRev ((i, e) :: rest, acc) =
            let
              fun push (k, a) = if k <= 0 then a else push (k - 1, i :: a)
            in
              expandRev (rest, push (e, acc))
            end
      val revGens = expandRev (m1, [])
    in
      List.foldl (fn (g, cur) => mulGenLeftElt (u, g, cur)) [(o1, m2)] revGens
    end

  fun mulUnbounded (u : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    if List.null x orelse List.null y then []
    else
      let
        val ctx = #field u
        val mulK = #mul (#ring ctx)
      in
        List.foldl (fn ((c1, m1), acc1) =>
          List.foldl (fn ((c2, m2), acc2) =>
            let val prod = mulMonoUnbounded (u, m1, m2) in
              mergeTerms ctx (acc2, scaleTerms ctx (mulK (c1, c2), prod))
            end) acc1 y) [] x
      end

  fun mul (bdg : budget) (u : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    if List.null x orelse List.null y then []
    else
      let
        val degRes = filtrationDegree x + filtrationDegree y
        val () = LieBudget.checkPbwDegree (bdg, "Uea.mul", degRes)
      in
        mulUnbounded (u, x, y)
      end

  fun pow (bdg : budget) (u : 'k t, x : 'k elt, k : int) : 'k elt =
    if k < 0 then
      E.raiseError (E.Domain, "Uea.pow", "exponent must be non-negative")
    else if k = 0 then one u
    else if List.null x then []
    else
      let
        val dx = filtrationDegree x
        val () = LieBudget.checkPbwDegree (bdg, "Uea.pow", dx * k)
        fun go (base, e, acc) =
          if e <= 0 then acc
          else if e mod 2 = 1 then
            go (mulUnbounded (u, base, base), e div 2, mulUnbounded (u, acc, base))
          else
            go (mulUnbounded (u, base, base), e div 2, acc)
      in
        go (x, k, one u)
      end

  fun commutator (bdg : budget) (u : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    if List.null x orelse List.null y then []
    else
      let
        val () = LieBudget.checkPbwDegree (bdg, "Uea.commutator", filtrationDegree x + filtrationDegree y)
      in
        sub (u, mulUnbounded (u, x, y), mulUnbounded (u, y, x))
      end

  (* Hopf algebra antipode: S(x_{i_1}^{e_1} ... x_{i_k}^{e_k}) = (-1)^deg * x_{i_k}^{e_k} ... x_{i_1}^{e_1}. *)
  fun antipode (u : 'k t, x : 'k elt) : 'k elt =
    let
      val ctx = #field u
      val r = #ring ctx
      val o1 = #one r
      val negK = #neg r
      fun antipodeMono (m : pbw_mono) : 'k elt =
        let
          (* Forward list of single generators [g_1, ..., g_D]:
             Folding mulGenLeftElt over [g_1, ..., g_D] starting from 1 builds g_D * ... * g_1! *)
          fun expandFwd ([], acc) = List.rev acc
            | expandFwd ((i, e) :: rest, acc) =
                let
                  fun push (k, a) = if k <= 0 then a else push (k - 1, i :: a)
                in
                  expandFwd (rest, push (e, acc))
                end
          val gens = expandFwd (m, [])
          val revProd = List.foldl (fn (g, cur) => mulGenLeftElt (u, g, cur)) [(o1, [])] gens
        in
          if monoDeg m mod 2 = 1 then negTerms ctx revProd else revProd
        end
    in
      List.foldl (fn ((c, m), acc) =>
        mergeTerms ctx (acc, scaleTerms ctx (c, antipodeMono m))) [] x
    end

  (* ---- Quadratic Casimir element & central subalgebra ---- *)

  fun casimirElement (bdg : budget) (u : 'k t) : 'k elt =
    let
      val d = #dim u
      val () =
        if d = 0 then
          E.raiseError (E.Domain, "Uea.casimirElement",
            "zero Lie algebra has no Casimir element")
        else ()
      val () = LieBudget.checkPbwDegree (bdg, "Uea.casimirElement", 2)
      val ctx = #field u
      val isZ = #isZero (#ring ctx)
      val kMat = LieStruct.killingForm (#lie u)
      val kInv =
        case MatCtx.invOpt ctx kMat of
          SOME m => m
        | NONE => E.raiseError (E.Singular, "Uea.casimirElement",
            "Killing form is degenerate; Casimir element is undefined")
      fun lp (i, j, acc) =
        if i >= d then acc
        else if j >= d then lp (i + 1, 0, acc)
        else
          let val c = Vector.sub (Vector.sub (kInv, i), j) in
            if isZ c then lp (i, j + 1, acc)
            else
              let val term = mulGenLeftMono (u, i, [(j, 1)]) in
                lp (i, j + 1, mergeTerms ctx (acc, scaleTerms ctx (c, term)))
              end
          end
    in
      lp (0, 0, [])
    end

  fun isCentral (bdg : budget) (u : 'k t, x : 'k elt) : bool =
    let
      val dx = filtrationDegree x
      val () = if dx >= 0 then LieBudget.checkPbwDegree (bdg, "Uea.isCentral", dx) else ()
      val d = #dim u
      fun chk i =
        if i >= d then true
        else
          let
            val gi = generator (u, i)
            val comm = sub (u, mulUnbounded (u, x, gi), mulUnbounded (u, gi, x))
          in
            List.null comm andalso chk (i + 1)
          end
    in
      chk 0
    end

  (* Incremental linear solver for centerBasisUpToDegree & vermaQuotient. *)
  type 'k lin_solver = {
    ctx : 'k RC.field_ctx,
    numVars : int,
    pivots : ('k vector * 'k) option Array.array
  }

  fun newLinSolver (ctx : 'k RC.field_ctx, numVars : int) : 'k lin_solver =
    {ctx = ctx, numVars = numVars, pivots = Array.array (numVars, NONE)}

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

  fun centerBasisUpToDegree (bdg : budget) (u : 'k t, maxDeg : int)
      : ('k elt list, 'k elt list) E.decision =
    if maxDeg < 0 then
      E.raiseError (E.Domain, "Uea.centerBasisUpToDegree", "maxDeg must be non-negative")
    else
      let
        val () = LieBudget.checkPbwDegree (bdg, "Uea.centerBasisUpToDegree", maxDeg)
        val ctx = #field u
        val r = #ring ctx
        val z = #zero r
        val isZ = #isZero r
        val d = #dim u
        val maxMonos = Int.min (#maxWeightDim bdg, 512)

        (* Enumerate PBW monomials degree by degree up to maxDeg within maxMonos budget *)
        fun genExactDeg (deg : int, startGen : int, limit : int) : pbw_mono list option =
          if deg = 0 then SOME [[]]
          else if startGen >= d then SOME []
          else
            let
              fun tryExp (e, acc, cnt) =
                if e > deg then SOME (List.rev acc)
                else
                  case genExactDeg (deg - e, startGen + 1, limit - cnt) of
                    NONE => NONE
                  | SOME tails =>
                      let
                        val added =
                          if e = 0 then tails
                          else List.map (fn t => (startGen, e) :: t) tails
                        val newCnt = cnt + List.length added
                      in
                        if newCnt > limit then NONE
                        else tryExp (e + 1, List.revAppend (added, acc), newCnt)
                      end
            in
              tryExp (0, [], 0)
            end

        fun collectMonos (deg, acc, cnt) =
          if deg > maxDeg then (List.rev acc, true)
          else
            case genExactDeg (deg, 0, maxMonos - cnt) of
              NONE => (List.rev acc, false)
            | SOME ms =>
                let val msSorted = ListSort.sort cmpMono ms in
                  collectMonos (deg + 1, List.revAppend (msSorted, acc), cnt + List.length msSorted)
                end

        val (monoList, reachedMax) = collectMonos (0, [], 0)
        val monos = Vector.fromList monoList
        val nMonos = Vector.length monos

        fun findMonoIdx (m : pbw_mono) : int option =
          let
            fun bs (lo, hi) =
              if lo > hi then NONE
              else
                let val mid = (lo + hi) div 2 in
                  case cmpMono (m, Vector.sub (monos, mid)) of
                    EQUAL => SOME mid
                  | LESS => bs (lo, mid - 1)
                  | GREATER => bs (mid + 1, hi)
                end
          in
            bs (0, nMonos - 1)
          end

        (* For each generator g_i and monomial M_a, compute [M_a, g_i] in span(monos).
           Note deg([M_a, g_i]) <= deg(M_a) <= maxDeg! *)
        val solver = newLinSolver (ctx, nMonos)
        fun processGen i =
          if i >= d then ()
          else
            let
              val gi = generator (u, i)
              (* Commutators [M_a, g_i] indexed by output monomial b *)
              val cols : (int * 'k) list Array.array = Array.array (nMonos, [])
              fun loopA a =
                if a >= nMonos then ()
                else
                  let
                    val ma = Vector.sub (monos, a)
                    val maElt = [(#one r, ma)]
                    val comm = sub (u, mulUnbounded (u, maElt, gi), mulGenLeftMono (u, i, ma))
                    val () =
                      List.app (fn (c, mb) =>
                        case findMonoIdx mb of
                          SOME b => Array.update (cols, b, (a, c) :: Array.sub (cols, b))
                        | NONE => ()) comm
                  in
                    loopA (a + 1)
                  end
              val () = loopA 0
              fun addOutEq b =
                if b >= nMonos then ()
                else
                  let val entries = Array.sub (cols, b) in
                    if List.null entries then addOutEq (b + 1)
                    else
                      let
                        val row = Array.array (nMonos, z)
                        val () = List.app (fn (a, c) => Array.update (row, a, c)) entries
                        val _ = solverAddEq (solver, row, z)
                      in
                        addOutEq (b + 1)
                      end
                  end
              val () = addOutEq 0
            in
              processGen (i + 1)
            end
        val () = processGen 0

        val nullVecs = solverNullspace solver
        val basisElts =
          List.map (fn v =>
            let
              fun collect (a, acc) =
                if a < 0 then acc
                else
                  let val c = Vector.sub (v, a) in
                    if isZ c then collect (a - 1, acc)
                    else collect (a - 1, (c, Vector.sub (monos, a)) :: acc)
                  end
            in
              collect (nMonos - 1, [])
            end) nullVecs
      in
        if reachedMax then E.Decided basisElts
        else
          E.Undetermined {
            reason = "PBW monomial space up to degree " ^ Int.toString maxDeg ^ " exceeded maxWeightDim budget",
            partial = basisElts
          }
      end

  (* ---- Finite-dimensional irreducible Verma quotient L(lambda) = U(g) / I_lambda ---- *)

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

  fun powScalar (ctx : 'k RC.field_ctx, a : 'k, e : int) : 'k =
    let
      val r = #ring ctx
      fun go (base, k, acc) =
        if k <= 0 then acc
        else if k mod 2 = 1 then go (#mul r (base, base), k div 2, #mul r (acc, base))
        else go (#mul r (base, base), k div 2, acc)
    in
      go (a, e, #one r)
    end

  (* Weight-space data structure for a surviving weight drop mu = lambda - sum c_i alpha_i. *)
  type 'k wt_space = {
    drop : int vector,
    offset : int,
    dim : int,
    basisMonos : pbw_mono vector,
    (* Exact reduction table: every PBW monomial of this weight -> coordinate vector of length dim *)
    redTable : (pbw_mono * 'k vector) list
  }

  fun vermaQuotient (bdg : budget) (u : 'k t, highestWeight : 'k vector)
      : ('k verma_quotient, int) E.decision =
    let
      val g = #lie u
      val ctx = #field u
      val rCtx = #ring ctx
      val z = #zero rCtx
      val o1 = #one rCtx
      val addK = #add rCtx
      val subK = #sub rCtx
      val mulK = #mul rCtx
      val isZ = #isZero rCtx
      val eqK = #equal rCtx
      val fromInt = #fromInt rCtx
      val maxDim = #maxWeightDim bdg
      val () = LieBudget.checkWeightDim (bdg, "Uea.vermaQuotient", 1)

      val rd =
        case LieAlg.rootDatumOpt g of
          SOME rd => rd
        | NONE =>
            E.raiseError (E.Domain, "Uea.vermaQuotient",
              "Verma quotient requires Lie algebra constructed in a Chevalley/triangular basis")
      val rs = RootDatum.rootSystem rd
      val rk = RootDatum.rank rd
      val hDim = RootDatum.dimension rd
      val nPos = RootDatum.numPosRoots rd
      val () =
        if Vector.length highestWeight <> hDim then
          E.raiseError (E.DimensionMismatch, "Uea.vermaQuotient",
            "highestWeight length " ^ Int.toString (Vector.length highestWeight) ^
            " does not match Cartan dimension " ^ Int.toString hDim)
        else ()

      (* Check dominant integral condition in char 0: lambda(h_{alpha_i}) in Z_{>= 0} for all simple roots i. *)
      val simpleCR = RootDatum.simpleCoroots rd
      val () =
        if #characteristic rCtx = z0 then
          let
            fun chkSimple i =
              if i >= rk then ()
              else
                let
                  fun evalCR (k, acc) =
                    if k >= hDim then acc
                    else
                      let val c = IntMat.sub (simpleCR, i, k) in
                        if c = z0 then evalCR (k + 1, acc)
                        else evalCR (k + 1, addK (acc, mulK (fromInt c, Vector.sub (highestWeight, k))))
                      end
                  val lamI = evalCR (0, z)
                  (* Check if lamI equals a non-negative integer <= maxDim + 64 *)
                  fun matchNonNeg m =
                    if m > maxDim + 64 then false
                    else if eqK (lamI, fromInt (IntInf.fromInt m)) then true
                    else matchNonNeg (m + 1)
                in
                  if matchNonNeg 0 then chkSimple (i + 1)
                  else E.raiseError (E.Domain, "Uea.vermaQuotient",
                    "highest weight is not dominant integral; irreducible quotient is infinite-dimensional")
                end
          in
            chkSimple 0
          end
        else ()

      (* Positive root simple coordinates: posSimple[a] is int vector of length rk (sum = height > 0) *)
      val posSimple =
        Vector.tabulate (nPos, fn a =>
          Vector.map (fn q => IntInf.toInt (Q.num q)) (#simpleCoords (RootSys.rootInfo (rs, a))))

      (* Evaluate a PBW element of U(g) on highest-weight vector v_lambda -> element of U(n^-). *)
      fun evalOnHw (elt : 'k elt) : 'k elt =
        let
          fun splitMono (c : 'k, m : pbw_mono) : ('k * pbw_mono) option =
            let
              fun lp ([], curC, fRev) =
                    if isZ curC then NONE else SOME (curC, List.rev fRev)
                | lp ((idx, e) :: rest, curC, fRev) =
                    if idx < nPos then lp (rest, curC, (idx, e) :: fRev)
                    else if idx < nPos + hDim then
                      let
                        val lamK = Vector.sub (highestWeight, idx - nPos)
                        val pwr = powScalar (ctx, lamK, e)
                      in
                        if isZ pwr then NONE
                        else lp (rest, mulK (curC, pwr), fRev)
                      end
                    else NONE (* Positive root e_alpha annihilates v_lambda! *)
            in
              lp (m, c, [])
            end
        in
          List.foldl (fn ((c, m), acc) =>
            case splitMono (c, m) of
              NONE => acc
            | SOME term => mergeTerms ctx (acc, [term])) [] elt
        end

      (* Compute simple-root weight drop of an f-monomial. *)
      fun monoDrop (m : pbw_mono) : int vector =
        let
          val arr = Array.array (rk, 0)
          val () =
            List.app (fn (a, e) =>
              let val sc = Vector.sub (posSimple, a) in
                Vector.appi (fn (i, ci) =>
                  if ci <> 0 then Array.update (arr, i, Array.sub (arr, i) + e * ci) else ()) sc
              end) m
        in
          Array.vector arr
        end

      (* Enumerate all PBW f-monomials whose exact simple-root weight drop equals `target`. *)
      fun monosOfDrop (target : int vector) : pbw_mono list =
        let
          fun canSub (rem : int vector, sc : int vector) : bool =
            let
              fun lp i =
                if i >= rk then true
                else Vector.sub (rem, i) >= Vector.sub (sc, i) andalso lp (i + 1)
            in
              lp 0
            end
          fun subVec (rem : int vector, sc : int vector) : int vector =
            Vector.tabulate (rk, fn i => Vector.sub (rem, i) - Vector.sub (sc, i))
          fun isZeroDrop (rem : int vector) : bool =
            Vector.all (fn x => x = 0) rem

          fun search (a : int, rem : int vector, acc : pbw_mono list) : pbw_mono list =
            if isZeroDrop rem then [] :: acc
            else if a >= nPos then acc
            else
              let
                val sc = Vector.sub (posSimple, a)
                fun tryExp (e : int, curRem : int vector, curAcc : pbw_mono list) : pbw_mono list =
                  let
                    val tails = search (a + 1, curRem, [])
                    val withA =
                      if e = 0 then tails
                      else List.map (fn t => (a, e) :: t) tails
                    val acc' = List.revAppend (withA, curAcc)
                  in
                    if canSub (curRem, sc) then
                      tryExp (e + 1, subVec (curRem, sc), acc')
                    else acc'
                  end
              in
                tryExp (0, rem, acc)
              end
        in
          ListSort.sort cmpMono (search (0, target, []))
        end

      fun lookupWtSpace (spaces : 'k wt_space list, dr : int vector) : 'k wt_space option =
        let
          fun lp [] = NONE
            | lp (ws :: rest) =
                if cmpIntVec (#drop ws, dr) = EQUAL then SOME ws
                else lp rest
        in
          lp spaces
        end

      fun lookupRed (redTable : (pbw_mono * 'k vector) list, m : pbw_mono) : 'k vector option =
        let
          fun lp [] = NONE
            | lp ((m0, v) :: rest) =
                if cmpMono (m, m0) = EQUAL then SOME v
                else lp rest
        in
          lp redTable
        end

      (* Given rows `rowsVec` (numRows x numCols), select maximal linearly independent pivot rows
         and express EVERY row as a linear combination of the selected pivot rows! *)
      fun selectBasisAndReduce (rowsVec : 'k vector vector, numCols : int)
          : int list * 'k vector vector =
        let
          val numRows = Vector.length rowsVec
          val invK = #inv ctx
          (* Track RREF pivots (col -> (rrefRow, coeffsInSelectedPivots)) *)
          val pivByCol : ('k vector * 'k vector) option Array.array = Array.array (numCols, NONE)
          val selectedRev = Array.array (1, [])
          val numSel = Array.array (1, 0)
          val rowCoords : 'k vector option Array.array = Array.array (numRows, NONE)

          (* Pass 1: find independent pivot rows *)
          fun pass1 i =
            if i >= numRows then ()
            else
              let
                val work = Array.tabulate (numCols, fn j => Vector.sub (Vector.sub (rowsVec, i), j))
                val k = Array.sub (numSel, 0)
                val comb = Array.array (numRows, z)
                fun reduce col =
                  if col >= numCols then false
                  else
                    let val c = Array.sub (work, col) in
                      if isZ c then reduce (col + 1)
                      else
                        case Array.sub (pivByCol, col) of
                          SOME (pRow, pComb) =>
                            let
                              fun elim j =
                                if j >= numCols then ()
                                else (
                                  let val pj = Vector.sub (pRow, j) in
                                    if not (isZ pj) then
                                      Array.update (work, j, subK (Array.sub (work, j), mulK (c, pj)))
                                    else ()
                                  end;
                                  elim (j + 1)
                                )
                              fun updComb t =
                                if t >= Vector.length pComb then ()
                                else (
                                  let val pt = Vector.sub (pComb, t) in
                                    if not (isZ pt) then
                                      Array.update (comb, t, addK (Array.sub (comb, t), mulK (c, pt)))
                                    else ()
                                  end;
                                  updComb (t + 1)
                                )
                            in
                              elim col;
                              updComb 0;
                              reduce (col + 1)
                            end
                        | NONE =>
                            let
                              val invC = invK c
                              val normRow =
                                Vector.tabulate (numCols, fn j =>
                                  if j < col then z
                                  else if j = col then o1
                                  else mulK (invC, Array.sub (work, j)))
                              (* New pivot row i has comb = e_k - comb_old, scaled by invC *)
                              val pComb =
                                Vector.tabulate (k + 1, fn t =>
                                  if t = k then invC
                                  else mulK (invC, #neg rCtx (Array.sub (comb, t))))
                            in
                              Array.update (pivByCol, col, SOME (normRow, pComb));
                              Array.update (selectedRev, 0, i :: Array.sub (selectedRev, 0));
                              Array.update (numSel, 0, k + 1);
                              Array.update (rowCoords, i, SOME (Vector.tabulate (k + 1, fn t => if t = k then o1 else z)));
                              true
                            end
                    end
                val added = reduce 0
                val () =
                  if not added then
                    Array.update (rowCoords, i, SOME (Vector.tabulate (k, fn t => Array.sub (comb, t))))
                  else ()
              in
                pass1 (i + 1)
              end
          val () = pass1 0
          val totalSel = Array.sub (numSel, 0)
          val selected = List.rev (Array.sub (selectedRev, 0))
          val paddedCoords =
            Vector.tabulate (numRows, fn i =>
              let val v = valOf (Array.sub (rowCoords, i)) in
                Vector.tabulate (totalSel, fn t =>
                  if t < Vector.length v then Vector.sub (v, t) else z)
              end)
        in
          (selected, paddedCoords)
        end

      (* Height 0: highest weight vector [] *)
      val zeroDrop = Vector.tabulate (rk, fn _ => 0)
      val wt0 : 'k wt_space = {
        drop = zeroDrop,
        offset = 0,
        dim = 1,
        basisMonos = Vector.fromList [[]],
        redTable = [([], Vector.fromList [o1])]
      }

      (* Build height by height until no new weight spaces survive (or budget exceeded) *)
      fun buildHeights (prevLevel : 'k wt_space list,
                        allSpacesRev : 'k wt_space list,
                        curDim : int) : ('k wt_space list * int, int) E.decision =
        if List.null prevLevel then
          E.Decided (List.rev allSpacesRev, curDim)
        else
          let
            (* Candidate weight drops at next height: drop + e_i for each drop in prevLevel, i in 0..rk-1 *)
            fun collectDrops ([], acc) = acc
              | collectDrops (ws :: rest, acc) =
                  let
                    val dr = #drop ws
                    fun addDirs (i, a) =
                      if i >= rk then a
                      else
                        let
                          val dr' = Vector.tabulate (rk, fn j => if j = i then Vector.sub (dr, j) + 1 else Vector.sub (dr, j))
                        in
                          if List.exists (fn x => cmpIntVec (x, dr') = EQUAL) a then addDirs (i + 1, a)
                          else addDirs (i + 1, dr' :: a)
                        end
                  in
                    collectDrops (rest, addDirs (0, acc))
                  end
            val candDrops = ListSort.sort cmpIntVec (collectDrops (prevLevel, []))

            fun processDrops ([], lvlAcc, allAcc, dimAcc) =
                  buildHeights (List.rev lvlAcc, allAcc, dimAcc)
              | processDrops (dr :: restDrops, lvlAcc, allAcc, dimAcc) =
                  let
                    val cands = Vector.fromList (monosOfDrop dr)
                    val nCands = Vector.length cands
                    (* For each simple i = 0..rk-1, look up target weight space dr - e_i in prevLevel *)
                    val prevTargets =
                      Vector.tabulate (rk, fn i =>
                        if Vector.sub (dr, i) = 0 then NONE
                        else
                          let
                            val drPrev =
                              Vector.tabulate (rk, fn j => if j = i then Vector.sub (dr, j) - 1 else Vector.sub (dr, j))
                          in
                            lookupWtSpace (prevLevel, drPrev)
                          end)
                    val colOffsets =
                      let
                        fun lp (i, off, acc) =
                          if i >= rk then (Vector.fromList (List.rev acc), off)
                          else
                            let val sz = case Vector.sub (prevTargets, i) of NONE => 0 | SOME ws => #dim ws in
                              lp (i + 1, off + sz, off :: acc)
                            end
                      in
                        lp (0, 0, [])
                      end
                    val (colOffVec, totalCols) = colOffsets
                  in
                    if nCands = 0 orelse totalCols = 0 then
                      processDrops (restDrops, lvlAcc, allAcc, dimAcc)
                    else
                      let
                        (* Build matrix T of e_i * m_a projected into prevLevel *)
                        val rowsVec =
                          Vector.tabulate (nCands, fn a =>
                            let
                              val ma = Vector.sub (cands, a)
                              val rowArr = Array.array (totalCols, z)
                              fun applyE i =
                                if i >= rk then ()
                                else (
                                  case Vector.sub (prevTargets, i) of
                                    NONE => ()
                                  | SOME wsPrev =>
                                      let
                                        val off = Vector.sub (colOffVec, i)
                                        val img = evalOnHw (mulGenLeftMono (u, nPos + hDim + i, ma))
                                      in
                                        List.app (fn (c, fm) =>
                                          case lookupRed (#redTable wsPrev, fm) of
                                            NONE => ()
                                          | SOME coords =>
                                              Vector.appi (fn (t, ct) =>
                                                if not (isZ ct) then
                                                  Array.update (rowArr, off + t,
                                                    addK (Array.sub (rowArr, off + t), mulK (c, ct)))
                                                else ()) coords) img
                                      end;
                                  applyE (i + 1)
                                )
                              val () = applyE 0
                            in
                              Array.vector rowArr
                            end)
                        val (selIdxs, redCoords) = selectBasisAndReduce (rowsVec, totalCols)
                        val q = List.length selIdxs
                      in
                        if q = 0 then
                          processDrops (restDrops, lvlAcc, allAcc, dimAcc)
                        else if dimAcc + q > maxDim then
                          E.Undetermined {
                            reason = "Verma quotient dimension exceeded maxWeightDim (" ^ Int.toString maxDim ^ ")",
                            partial = dimAcc + q
                          }
                        else
                          let
                            val basisMonos = Vector.fromList (List.map (fn a => Vector.sub (cands, a)) selIdxs)
                            val redTable =
                              List.tabulate (nCands, fn a => (Vector.sub (cands, a), Vector.sub (redCoords, a)))
                            val wsNew : 'k wt_space = {
                              drop = dr,
                              offset = dimAcc,
                              dim = q,
                              basisMonos = basisMonos,
                              redTable = redTable
                            }
                          in
                            processDrops (restDrops, wsNew :: lvlAcc, wsNew :: allAcc, dimAcc + q)
                          end
                      end
                  end
          in
            processDrops (candDrops, [], allSpacesRev, curDim)
          end
    in
      case buildHeights ([wt0], [wt0], 1) of
        E.Undetermined uInfo => E.Undetermined uInfo
      | E.Decided (allSpaces, totalDim) =>
          let
            val basisList =
              List.concat (List.map (fn ws => Vector.foldr op:: [] (#basisMonos ws)) allSpaces)
            val basisVec = Vector.fromList basisList
            val nGens = #dim u

            (* Build standard representation matrix A(g) for each generator g = 0 .. nGens - 1:
               column j = coordinates of g * b_j in basisVec, so [A(g1), A(g2)] = A([g1, g2])! *)
            val actionMats =
              Vector.tabulate (nGens, fn gIdx =>
                let
                  val matArr = Array.tabulate (totalDim, fn _ => Array.array (totalDim, z))
                  fun fillCol j =
                    if j >= totalDim then ()
                    else
                      let
                        val bj = Vector.sub (basisVec, j)
                        val img = evalOnHw (mulGenLeftMono (u, gIdx, bj))
                        val () =
                          List.app (fn (c, fm) =>
                            let val dr = monoDrop fm in
                              case lookupWtSpace (allSpaces, dr) of
                                NONE => ()
                              | SOME ws =>
                                  (case lookupRed (#redTable ws, fm) of
                                     NONE => ()
                                   | SOME coords =>
                                       let val off = #offset ws in
                                         Vector.appi (fn (t, ct) =>
                                           if not (isZ ct) then
                                             let val rowA = Array.sub (matArr, off + t) in
                                               Array.update (rowA, j, addK (Array.sub (rowA, j), mulK (c, ct)))
                                             end
                                           else ()) coords
                                       end)
                            end) img
                      in
                        fillCol (j + 1)
                      end
                  val () = fillCol 0
                in
                  Vector.tabulate (totalDim, fn i => Array.vector (Array.sub (matArr, i)))
                end)
          in
            E.Decided {
              highestWeight = highestWeight,
              dim = totalDim,
              basis = basisVec,
              actionMatrices = actionMats
            }
          end
    end

  fun algebraCtx (bdg : budget) (u : 'k t) : ('k, 'k elt) RC.algebra_ctx =
    let
      val ctx = #field u
      val r = #ring ctx
      val cmpK = #compare r
      fun cmpElt ([], []) = EQUAL
        | cmpElt ([], _ :: _) = LESS
        | cmpElt (_ :: _, []) = GREATER
        | cmpElt ((c1, m1) :: r1, (c2, m2) :: r2) =
            (case cmpMono (m1, m2) of
               EQUAL =>
                 (case cmpK (c1, c2) of
                    EQUAL => cmpElt (r1, r2)
                  | ord => ord)
             | ord => ord)
      val modCtx : ('k, 'k elt) RC.module_ctx = {
        name = "UEA(" ^ Int.toString (#dim u) ^ ", " ^ #name r ^ ")",
        ring = r,
        zero = zero u,
        isZero = fn x => isZero (u, x),
        equal = fn (x, y) => equal (u, x, y),
        compare = cmpElt,
        toString = fn x => toString (u, x),
        add = fn (x, y) => add (u, x, y),
        sub = fn (x, y) => sub (u, x, y),
        neg = fn x => neg (u, x),
        scale = fn (c, x) => scale (u, c, x),
        isFree = true,
        rankOpt = NONE
      }
      val isComm = LieStruct.isAbelian (#lie u)
    in
      {
        moduleCtx = modCtx,
        oneOpt = SOME (one u),
        mul = fn (x, y) => mul bdg (u, x, y),
        isAssociative = true,
        isCommutative = isComm,
        dimOpt = NONE
      }
    end
end
