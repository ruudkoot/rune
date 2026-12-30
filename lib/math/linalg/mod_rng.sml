(* Free and finitely generated `R`-modules over Euclidean domains
   `'a RingCtx.euclidean_ctx` (including `Z` and `K[x]`) and free modules over
   general unital rings `'a RingCtx.ring_ctx` (Magma V2.30 `H59`-`H60`).

   Implements: MOD_RNG *)
structure ModRng :> MOD_RNG =
struct
  structure E = MathError
  structure RC = RingCtx

  type 'a t = {
    ctx : 'a RC.euclidean_ctx,
    deg : int,
    genHnf : 'a MatCtx.mat,       (* rS x deg canonical nonzero row-HNF rows of S <= R^deg *)
    genPivs : int vector,         (* strictly increasing pivot columns of genHnf *)
    relHnf : 'a MatCtx.mat,       (* rQ x deg canonical nonzero row-HNF rows of Q <= S *)
    relPivs : int vector          (* strictly increasing pivot columns of relHnf *)
  }

  type 'a mod_hom = {
    src : 'a t,
    dst : 'a t,
    genImages : 'a MatCtx.mat     (* rS(src) x deg(dst) matrix sending row i of genHnf(src) to row i *)
  }

  type 'a hom_module = {
    domain : 'a t,
    codomain : 'a t,
    module : 'a t,
    toHom : 'a vector -> 'a mod_hom,
    basisHoms : 'a mod_hom list
  }

  type 'a ring_mod = {
    ring : 'a RC.ring_ctx,
    rank : int
  }

  (* ---- Internal ring / vector / HNF helpers ---- *)

  fun checkSameRing (oper : string, r1 : 'a RC.ring_ctx, r2 : 'a RC.ring_ctx) : unit =
    if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
      E.raiseError (E.RingMismatch, oper,
        "modules over incompatible rings " ^ #name r1 ^ " and " ^ #name r2)
    else ()

  fun zeroVec (r : 'a RC.ring_ctx) (n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun idMat (r : 'a RC.ring_ctx) (n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then #one r else #zero r))

  fun vecEqual (r : 'a RC.ring_ctx) (u : 'a vector, v : 'a vector) : bool =
    let
      val eq = #equal r
      val n = Vector.length u
      fun go i =
        if i >= n then true
        else if eq (Vector.sub (u, i), Vector.sub (v, i)) then go (i + 1)
        else false
    in
      n = Vector.length v andalso go 0
    end

  fun matEqual (r : 'a RC.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val m = Vector.length a
      fun go i =
        if i >= m then true
        else if vecEqual r (Vector.sub (a, i), Vector.sub (b, i)) then go (i + 1)
        else false
    in
      m = Vector.length b andalso go 0
    end

  fun vecAdd (r : 'a RC.ring_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    Vector.tabulate (Vector.length u, fn i => #add r (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecSub (r : 'a RC.ring_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    Vector.tabulate (Vector.length u, fn i => #sub r (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecNeg (r : 'a RC.ring_ctx) (u : 'a vector) : 'a vector =
    Vector.map (#neg r) u

  fun vecScale (r : 'a RC.ring_ctx) (c : 'a, u : 'a vector) : 'a vector =
    Vector.map (fn x => #mul r (c, x)) u

  fun vecCompare (r : 'a RC.ring_ctx) (u : 'a vector, v : 'a vector) : order =
    let
      val n = Vector.length u
      val m = Vector.length v
      val k = Int.min (n, m)
      fun go i =
        if i >= k then Int.compare (n, m)
        else
          case #compare r (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  fun linComb (r : 'a RC.ring_ctx) (deg : int, cs : 'a vector, rows : 'a vector vector) : 'a vector =
    let
      val k = Vector.length cs
      val acc = Array.array (deg, #zero r)
      fun addRow i =
        if i >= k then ()
        else
          let val ci = Vector.sub (cs, i) in
            if #isZero r ci then addRow (i + 1)
            else
              let
                val row = Vector.sub (rows, i)
                fun upd j =
                  if j >= deg then ()
                  else
                    (Array.update (acc, j, #add r (Array.sub (acc, j), #mul r (ci, Vector.sub (row, j))));
                     upd (j + 1))
              in
                upd 0;
                addRow (i + 1)
              end
          end
      val () = addRow 0
    in
      Array.vector acc
    end

  fun hnfNonZero (ctx : 'a RC.euclidean_ctx) (deg : int, rows : 'a vector list) : 'a MatCtx.mat * int vector =
    let
      val r = #ring ctx
    in
      case rows of
        [] => (Vector.fromList [], Vector.fromList [])
      | _ =>
          if deg = 0 then (Vector.fromList [], Vector.fromList [])
          else
            let
              val {h, ...} = MatCtx.hnfEuclidean ctx (Vector.fromList rows)
              val m = Vector.length h
              fun firstNz (row, j) =
                if j >= deg then ~1
                else if not (#isZero r (Vector.sub (row, j))) then j
                else firstNz (row, j + 1)
              fun collect (i, rAcc, pAcc) =
                if i >= m then (Vector.fromList (List.rev rAcc), Vector.fromList (List.rev pAcc))
                else
                  let
                    val row = Vector.sub (h, i)
                    val piv = firstNz (row, 0)
                  in
                    if piv < 0 then collect (i + 1, rAcc, pAcc)
                    else collect (i + 1, row :: rAcc, piv :: pAcc)
                  end
            in
              collect (0, [], [])
            end
    end

  (* Exact membership and coordinate extraction in row-HNF lattice *)
  fun hnfCoordsOpt (ctx : 'a RC.euclidean_ctx)
      (deg : int, hnf : 'a MatCtx.mat, pivs : int vector, v : 'a vector) : 'a vector option =
    if Vector.length v <> deg then NONE
    else
      let
        val r = #ring ctx
        val nRows = Vector.length hnf
        val work = Array.tabulate (deg, fn j => Vector.sub (v, j))
        val coeffs = Array.array (nRows, #zero r)
        fun checkZeroRange (lo, hi) =
          if lo >= hi then true
          else if #isZero r (Array.sub (work, lo)) then checkZeroRange (lo + 1, hi)
          else false
        fun step (i, prevCol) =
          if i >= nRows then
            if checkZeroRange (prevCol, deg) then SOME (Array.vector coeffs)
            else NONE
          else
            let
              val p = Vector.sub (pivs, i)
            in
              if not (checkZeroRange (prevCol, p)) then NONE
              else
                let
                  val hRow = Vector.sub (hnf, i)
                  val pivVal = Vector.sub (hRow, p)
                  val wVal = Array.sub (work, p)
                in
                  case #exactDiv ctx (wVal, pivVal) of
                    NONE => NONE
                  | SOME c =>
                      let
                        val () = Array.update (coeffs, i, c)
                        fun subCols j =
                          if j >= deg then ()
                          else
                            (Array.update (work, j,
                               #sub r (Array.sub (work, j), #mul r (c, Vector.sub (hRow, j))));
                             subCols (j + 1))
                        val () = if #isZero r c then () else subCols p
                      in
                        step (i + 1, p + 1)
                      end
                end
            end
      in
        step (0, 0)
      end

  fun reduceModHnf (ctx : 'a RC.euclidean_ctx)
      (deg : int, hnf : 'a MatCtx.mat, pivs : int vector, v : 'a vector) : 'a vector =
    let
      val r = #ring ctx
      val nRows = Vector.length hnf
      val work = Array.tabulate (deg, fn j => Vector.sub (v, j))
      fun step i =
        if i >= nRows then ()
        else
          let
            val p = Vector.sub (pivs, i)
            val wVal = Array.sub (work, p)
          in
            if #isZero r wVal then step (i + 1)
            else
              let
                val hRow = Vector.sub (hnf, i)
                val (q, _) = #divRem ctx (wVal, Vector.sub (hRow, p))
                fun subCols j =
                  if j >= deg then ()
                  else
                    (Array.update (work, j,
                       #sub r (Array.sub (work, j), #mul r (q, Vector.sub (hRow, j))));
                     subCols (j + 1))
              in
                if #isZero r q then () else subCols p;
                step (i + 1)
              end
          end
      val () = step 0
    in
      Array.vector work
    end

  (* Exact left R-kernel of m x n matrix A over Euclidean domain via row HNF:
     t * A = h => bottom rows of t corresponding to zero rows of h span ker_R(A). *)
  fun leftKerEuclidean (ctx : 'a RC.euclidean_ctx) (m : int, n : int, a : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring ctx
    in
      if m = 0 then Vector.fromList []
      else if n = 0 then idMat r m
      else
        let
          val {h, t} = MatCtx.hnfEuclidean ctx a
          fun isZeroRow row = Vector.all (#isZero r) row
          fun collect (i, acc) =
            if i >= m then Vector.fromList (List.rev acc)
            else if isZeroRow (Vector.sub (h, i)) then collect (i + 1, Vector.sub (t, i) :: acc)
            else collect (i + 1, acc)
        in
          collect (0, [])
        end
    end

  (* Inverse of unimodular m x m matrix V over Euclidean domain via HNF: t * V = I *)
  fun invUnimodular (ctx : 'a RC.euclidean_ctx) (vMat : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val m = Vector.length vMat
    in
      if m = 0 then Vector.fromList []
      else
        let
          val {t, ...} = MatCtx.hnfEuclidean ctx vMat
        in
          t
        end
    end

  fun isUnit (r : 'a RC.ring_ctx) (x : 'a) : bool =
    not (#isZero r x) andalso Option.isSome (#invOpt r x)

  (* Compute Smith presentation of M = S / Q:
     Returns (vMat, bPrime, diagFactors) where:
     - bPrime = V^-1 * B_S has rS rows (new basis of S),
     - Q is generated by d_i * bPrime_i for i = 0 .. rS - 1 (with d_i = 0 for free summands). *)
  fun smithData (m : 'a t) : {
    vMat : 'a MatCtx.mat,
    bPrime : 'a MatCtx.mat,
    diag : 'a vector
  } =
    let
      val ctx = #ctx m
      val r = #ring ctx
      val rS = Vector.length (#genHnf m)
      val rQ = Vector.length (#relHnf m)
    in
      if rS = 0 then
        {vMat = Vector.fromList [], bPrime = Vector.fromList [], diag = Vector.fromList []}
      else if rQ = 0 then
        {vMat = idMat r rS, bPrime = #genHnf m, diag = Vector.tabulate (rS, fn _ => #zero r)}
      else
        let
          (* Express each row of relHnf in genHnf: B_Q = A * B_S (rQ x rS) *)
          val aMat = Vector.tabulate (rQ, fn i =>
            case hnfCoordsOpt ctx (#deg m, #genHnf m, #genPivs m, Vector.sub (#relHnf m, i)) of
              SOME cs => cs
            | NONE => E.raiseError (E.Domain, "ModRng.smithData", "relation not in generator submodule"))
          val {v, d, ...} = MatCtx.snfEuclidean ctx aMat
          val vInv = invUnimodular ctx v
          val bPrime = MatCtx.mul r (vInv, #genHnf m)
          val dLen = Vector.length d
          val fullDiag = Vector.tabulate (rS, fn i =>
            if i < dLen then Vector.sub (d, i) else #zero r)
        in
          {vMat = v, bPrime = bPrime, diag = fullDiag}
        end
    end

  (* ---- Construction over Euclidean domains and Z ---- *)

  fun free (ctx : 'a RC.euclidean_ctx, n : int) : 'a t =
    if n < 0 then E.raiseError (E.Domain, "ModRng.free", "rank must be >= 0")
    else
      let
        val () = MathBudget.checkMatrixDim (MathBudget.default, "ModRng.free", n, n)
        val r = #ring ctx
      in
        {ctx = ctx, deg = n, genHnf = idMat r n,
         genPivs = Vector.tabulate (n, fn i => i),
         relHnf = Vector.fromList [], relPivs = Vector.fromList []}
      end

  fun freeZ (n : int) : IntInf.int t = free (RC.intEuclideanCtx, n)

  fun fromGenerators (ctx : 'a RC.euclidean_ctx, n : int, gens : 'a vector list) : 'a t =
    if n < 0 then E.raiseError (E.Domain, "ModRng.fromGenerators", "ambient degree must be >= 0")
    else
      let
        val () = MathBudget.checkMatrixDim (MathBudget.default, "ModRng.fromGenerators", n, n)
        val () = List.app (fn g =>
          if Vector.length g <> n then
            E.raiseError (E.DimensionMismatch, "ModRng.fromGenerators", "generator length differs from degree")
          else ()) gens
        val (gh, gp) = hnfNonZero ctx (n, gens)
      in
        {ctx = ctx, deg = n, genHnf = gh, genPivs = gp,
         relHnf = Vector.fromList [], relPivs = Vector.fromList []}
      end

  fun fromIntMat (m : IntMat.t) : IntInf.int t =
    let
      val c = IntMat.cols m
      val rows = IntMat.toRows m
      val genList = List.tabulate (Vector.length rows, fn i => Vector.sub (rows, i))
    in
      fromGenerators (RC.intEuclideanCtx, c, genList)
    end

  fun fromRelations (ctx : 'a RC.euclidean_ctx, n : int, rels : 'a vector list) : 'a t =
    if n < 0 then E.raiseError (E.Domain, "ModRng.fromRelations", "ambient degree must be >= 0")
    else
      let
        val () = MathBudget.checkMatrixDim (MathBudget.default, "ModRng.fromRelations", n, n)
        val () = List.app (fn rel =>
          if Vector.length rel <> n then
            E.raiseError (E.DimensionMismatch, "ModRng.fromRelations", "relation length differs from degree")
          else ()) rels
        val r = #ring ctx
        val (rh, rp) = hnfNonZero ctx (n, rels)
      in
        {ctx = ctx, deg = n, genHnf = idMat r n,
         genPivs = Vector.tabulate (n, fn i => i),
         relHnf = rh, relPivs = rp}
      end

  fun fromIntRelations (n : int, relMat : IntMat.t) : IntInf.int t =
    if IntMat.cols relMat <> n then
      E.raiseError (E.DimensionMismatch, "ModRng.fromIntRelations", "relation matrix column count differs from n")
    else
      let
        val rows = IntMat.toRows relMat
        val relList = List.tabulate (Vector.length rows, fn i => Vector.sub (rows, i))
      in
        fromRelations (RC.intEuclideanCtx, n, relList)
      end

  (* ---- Inspection, invariants, and element operations ---- *)

  fun euclideanCtx (m : 'a t) : 'a RC.euclidean_ctx = #ctx m
  fun degree (m : 'a t) : int = #deg m
  fun generatorMatrix (m : 'a t) : 'a MatCtx.mat = #genHnf m
  fun relationMatrix (m : 'a t) : 'a MatCtx.mat = #relHnf m

  fun invariantFactors (m : 'a t) : 'a list =
    let
      val r = #ring (#ctx m)
      val {diag, ...} = smithData m
      val k = Vector.length diag
      fun collect (i, acc) =
        if i >= k then List.rev acc
        else
          let val di = Vector.sub (diag, i) in
            if #isZero r di orelse isUnit r di then collect (i + 1, acc)
            else collect (i + 1, di :: acc)
          end
    in
      collect (0, [])
    end

  fun elementaryDivisorsWith (factorFn : 'a -> ('a * int) list) (m : 'a t) : ('a * int) list =
    List.concat (List.map factorFn (invariantFactors m))

  fun elementaryDivisorsZ (m : IntInf.int t) : (IntInf.int * int) list =
    let
      val raw = elementaryDivisorsWith (fn d => #factors (FactorInt.factorInt d)) m
      fun cmpPair ((p1, e1), (p2, e2)) =
        case IntInf.compare (p1, p2) of
          EQUAL => Int.compare (e1, e2)
        | ord => ord
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            (case cmpPair (x, y) of
               GREATER => y :: merge (x :: xs, ys)
             | _ => x :: merge (xs, y :: ys))
      fun msort [] = []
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
    in
      msort raw
    end

  fun freeRank (m : 'a t) : int =
    let
      val r = #ring (#ctx m)
      val {diag, ...} = smithData m
      val k = Vector.length diag
      fun count (i, acc) =
        if i >= k then acc
        else if #isZero r (Vector.sub (diag, i)) then count (i + 1, acc + 1)
        else count (i + 1, acc)
    in
      count (0, 0)
    end

  fun isFree (m : 'a t) : bool = List.null (invariantFactors m)

  fun isZero (m : 'a t) : bool =
    freeRank m = 0 andalso List.null (invariantFactors m)

  fun toAbelianGroup (m : IntInf.int t) : AbelianGroup.t =
    AbelianGroup.fromInvariants (freeRank m, invariantFactors m)

  fun equal (m1 : 'a t, m2 : 'a t) : bool =
    let
      val r = #ring (#ctx m1)
      val () = checkSameRing ("ModRng.equal", r, #ring (#ctx m2))
    in
      #deg m1 = #deg m2 andalso
      matEqual r (#genHnf m1, #genHnf m2) andalso
      matEqual r (#relHnf m1, #relHnf m2)
    end

  fun zero (m : 'a t) : 'a vector = zeroVec (#ring (#ctx m)) (#deg m)

  fun member (m : 'a t, v : 'a vector) : bool =
    Option.isSome (hnfCoordsOpt (#ctx m) (#deg m, #genHnf m, #genPivs m, v))

  fun reduce (m : 'a t, v : 'a vector) : 'a vector =
    if not (member (m, v)) then
      E.raiseError (E.Domain, "ModRng.reduce", "element does not belong to module")
    else
      reduceModHnf (#ctx m) (#deg m, #relHnf m, #relPivs m, v)

  fun equalElem (m : 'a t, u : 'a vector, v : 'a vector) : bool =
    let
      val r = #ring (#ctx m)
    in
      member (m, u) andalso member (m, v) andalso
      Option.isSome (hnfCoordsOpt (#ctx m) (#deg m, #relHnf m, #relPivs m, vecSub r (u, v)))
    end

  fun coordinatesOpt (m : 'a t, v : 'a vector) : 'a vector option =
    let
      val ctx = #ctx m
      val r = #ring ctx
    in
      case hnfCoordsOpt ctx (#deg m, #genHnf m, #genPivs m, v) of
        NONE => NONE
      | SOME cS =>
          let
            val {vMat, diag, ...} = smithData m
            val rS = Vector.length diag
            val cPrime =
              if rS = 0 then Vector.fromList []
              else linComb r (rS, cS, vMat)
            fun collect (i, torsAcc, freeAcc) =
              if i >= rS then Vector.fromList (List.rev torsAcc @ List.rev freeAcc)
              else
                let
                  val di = Vector.sub (diag, i)
                  val ci = Vector.sub (cPrime, i)
                in
                  if #isZero r di then collect (i + 1, torsAcc, ci :: freeAcc)
                  else if isUnit r di then collect (i + 1, torsAcc, freeAcc)
                  else
                    let val (_, rem) = #divRem ctx (ci, di) in
                      collect (i + 1, rem :: torsAcc, freeAcc)
                    end
                end
          in
            SOME (collect (0, [], []))
          end
    end

  fun coordinates (m : 'a t, v : 'a vector) : 'a vector =
    case coordinatesOpt (m, v) of
      SOME c => c
    | NONE => E.raiseError (E.Domain, "ModRng.coordinates", "element does not belong to module")

  fun toModuleCtx (m : 'a t) : ('a, 'a vector) RC.module_ctx =
    let
      val ctx = #ctx m
      val r = #ring ctx
      val invs = invariantFactors m
      val fRk = freeRank m
      val freeFlag = List.null invs
    in
      {
        name = "ModRng(" ^ #name r ^ ")",
        ring = r,
        zero = zero m,
        isZero = fn v => equalElem (m, v, zero m),
        equal = fn (u, v) => equalElem (m, u, v),
        compare = fn (u, v) => vecCompare r (reduce (m, u), reduce (m, v)),
        toString = fn v =>
          let val rv = reduce (m, v) in
            "[" ^ String.concatWith ", "
              (List.tabulate (Vector.length rv, fn i => #toString r (Vector.sub (rv, i)))) ^ "]"
          end,
        add = fn (u, v) => reduce (m, vecAdd r (u, v)),
        sub = fn (u, v) => reduce (m, vecSub r (u, v)),
        neg = fn u => reduce (m, vecNeg r u),
        scale = fn (c, u) => reduce (m, vecScale r (c, u)),
        isFree = freeFlag,
        rankOpt = if freeFlag then SOME fRk else NONE
      }
    end

  (* ---- Submodules, torsion, sums, meets, quotients, direct sums ---- *)

  fun submodule (m : 'a t, gens : 'a vector list) : 'a t =
    let
      val () = List.app (fn g =>
        if not (member (m, g)) then
          E.raiseError (E.Domain, "ModRng.submodule", "generator does not belong to parent module")
        else ()) gens
      val relRows = List.tabulate (Vector.length (#relHnf m), fn i => Vector.sub (#relHnf m, i))
      val (gh, gp) = hnfNonZero (#ctx m) (#deg m, relRows @ gens)
    in
      {ctx = #ctx m, deg = #deg m, genHnf = gh, genPivs = gp,
       relHnf = #relHnf m, relPivs = #relPivs m}
    end

  fun isSubmodule (sub : 'a t, m : 'a t) : bool =
    let
      val r = #ring (#ctx m)
      val () = checkSameRing ("ModRng.isSubmodule", #ring (#ctx sub), r)
    in
      #deg sub = #deg m andalso
      matEqual r (#relHnf sub, #relHnf m) andalso
      Vector.all (fn row => member (m, row)) (#genHnf sub)
    end

  fun torsionSubmodule (m : 'a t) : 'a t =
    let
      val r = #ring (#ctx m)
      val {bPrime, diag, ...} = smithData m
      val rS = Vector.length diag
      fun collect (i, acc) =
        if i >= rS then List.rev acc
        else if #isZero r (Vector.sub (diag, i)) then collect (i + 1, acc)
        else collect (i + 1, Vector.sub (bPrime, i) :: acc)
      val torsGens = collect (0, [])
    in
      submodule (m, torsGens)
    end

  fun sum (m1 : 'a t, m2 : 'a t) : 'a t =
    let
      val r = #ring (#ctx m1)
      val () = checkSameRing ("ModRng.sum", r, #ring (#ctx m2))
    in
      if #deg m1 <> #deg m2 then
        E.raiseError (E.DimensionMismatch, "ModRng.sum", "module degrees differ")
      else if not (matEqual r (#relHnf m1, #relHnf m2)) then
        E.raiseError (E.Domain, "ModRng.sum", "modules have different ambient relation lattices")
      else
        let
          val g1 = List.tabulate (Vector.length (#genHnf m1), fn i => Vector.sub (#genHnf m1, i))
          val g2 = List.tabulate (Vector.length (#genHnf m2), fn i => Vector.sub (#genHnf m2, i))
          val (gh, gp) = hnfNonZero (#ctx m1) (#deg m1, g1 @ g2)
        in
          {ctx = #ctx m1, deg = #deg m1, genHnf = gh, genPivs = gp,
           relHnf = #relHnf m1, relPivs = #relPivs m1}
        end
    end

  fun meet (m1 : 'a t, m2 : 'a t) : 'a t =
    let
      val ctx = #ctx m1
      val r = #ring ctx
      val () = checkSameRing ("ModRng.meet", r, #ring (#ctx m2))
    in
      if #deg m1 <> #deg m2 then
        E.raiseError (E.DimensionMismatch, "ModRng.meet", "module degrees differ")
      else if not (matEqual r (#relHnf m1, #relHnf m2)) then
        E.raiseError (E.Domain, "ModRng.meet", "modules have different ambient relation lattices")
      else
        let
          val r1 = Vector.length (#genHnf m1)
          val r2 = Vector.length (#genHnf m2)
          val deg = #deg m1
          val relRows = List.tabulate (Vector.length (#relHnf m1), fn i => Vector.sub (#relHnf m1, i))
        in
          if r1 = 0 orelse r2 = 0 then
            let val (gh, gp) = hnfNonZero ctx (deg, relRows) in
              {ctx = ctx, deg = deg, genHnf = gh, genPivs = gp,
               relHnf = #relHnf m1, relPivs = #relPivs m1}
            end
          else
            let
              val stacked = Vector.concat [#genHnf m1, #genHnf m2]
              val ker = leftKerEuclidean ctx (r1 + r2, deg, stacked)
              val interRows = List.tabulate (Vector.length ker, fn i =>
                let
                  val kRow = Vector.sub (ker, i)
                  val uPart = Vector.tabulate (r1, fn j => Vector.sub (kRow, j))
                in
                  linComb r (deg, uPart, #genHnf m1)
                end)
              val (gh, gp) = hnfNonZero ctx (deg, relRows @ interRows)
            in
              {ctx = ctx, deg = deg, genHnf = gh, genPivs = gp,
               relHnf = #relHnf m1, relPivs = #relPivs m1}
            end
        end
    end

  fun homFromImages (src : 'a t, dst : 'a t, genImages : 'a vector list) : 'a mod_hom =
    let
      val ctx = #ctx src
      val r = #ring ctx
      val () = checkSameRing ("ModRng.homFromImages", r, #ring (#ctx dst))
      val rS = Vector.length (#genHnf src)
    in
      if List.length genImages <> rS then
        E.raiseError (E.DimensionMismatch, "ModRng.homFromImages",
          "number of images differs from generator count of source module")
      else
        let
          val () = List.app (fn img =>
            if not (member (dst, img)) then
              E.raiseError (E.Domain, "ModRng.homFromImages", "generator image does not belong to codomain")
            else ()) genImages
          val imgMat = Vector.fromList (List.map (fn img => reduce (dst, img)) genImages)
          (* Validate that every relation row in src maps into relHnf(dst) *)
          val rQ = Vector.length (#relHnf src)
          fun checkRel i =
            if i >= rQ then ()
            else
              let
                val relRow = Vector.sub (#relHnf src, i)
                val cs =
                  case hnfCoordsOpt ctx (#deg src, #genHnf src, #genPivs src, relRow) of
                    SOME c => c
                  | NONE => E.raiseError (E.Domain, "ModRng.homFromImages", "internal source relation error")
                val mapped = linComb r (#deg dst, cs, imgMat)
              in
                if not (Option.isSome (hnfCoordsOpt (#ctx dst) (#deg dst, #relHnf dst, #relPivs dst, mapped))) then
                  E.raiseError (E.Domain, "ModRng.homFromImages", "map does not preserve source module relations")
                else checkRel (i + 1)
              end
          val () = checkRel 0
        in
          {src = src, dst = dst, genImages = imgMat}
        end
    end

  fun homFromMatrix (src : 'a t, dst : 'a t, mat : 'a MatCtx.mat) : 'a mod_hom =
    let
      val r = #ring (#ctx src)
      val () = checkSameRing ("ModRng.homFromMatrix", r, #ring (#ctx dst))
      val n1 = #deg src
      val n2 = #deg dst
    in
      if Vector.length mat <> n1 then
        E.raiseError (E.DimensionMismatch, "ModRng.homFromMatrix", "matrix row count differs from source degree")
      else if n1 > 0 andalso not (Vector.all (fn row => Vector.length row = n2) mat) then
        E.raiseError (E.DimensionMismatch, "ModRng.homFromMatrix", "matrix column count differs from codomain degree")
      else
        let
          val imgs = List.tabulate (Vector.length (#genHnf src), fn i =>
            linComb r (n2, Vector.sub (#genHnf src, i), mat))
        in
          homFromImages (src, dst, imgs)
        end
    end

  fun applyHom (h : 'a mod_hom, v : 'a vector) : 'a vector =
    let
      val src = #src h
      val dst = #dst h
      val ctx = #ctx src
      val r = #ring ctx
    in
      case hnfCoordsOpt ctx (#deg src, #genHnf src, #genPivs src, v) of
        NONE => E.raiseError (E.Domain, "ModRng.applyHom", "vector does not belong to domain module")
      | SOME cs =>
          reduce (dst, linComb r (#deg dst, cs, #genImages h))
    end

  fun composeHom (h1 : 'a mod_hom, h2 : 'a mod_hom) : 'a mod_hom =
    if not (equal (#dst h1, #src h2)) then
      E.raiseError (E.Domain, "ModRng.composeHom", "codomain of first homomorphism differs from domain of second")
    else
      let
        val src = #src h1
        val imgs = List.tabulate (Vector.length (#genHnf src), fn i =>
          applyHom (h2, Vector.sub (#genImages h1, i)))
      in
        homFromImages (src, #dst h2, imgs)
      end

  fun quotient (m : 'a t, sub : 'a t) : {quot : 'a t, projection : 'a mod_hom} =
    if not (isSubmodule (sub, m)) then
      E.raiseError (E.Domain, "ModRng.quotient", "second argument is not a submodule of first")
    else
      let
        val qMod = {
          ctx = #ctx m, deg = #deg m,
          genHnf = #genHnf m, genPivs = #genPivs m,
          relHnf = #genHnf sub, relPivs = #genPivs sub
        }
        val genList = List.tabulate (Vector.length (#genHnf m), fn i => Vector.sub (#genHnf m, i))
        val proj = homFromImages (m, qMod, genList)
      in
        {quot = qMod, projection = proj}
      end

  fun directSum (m1 : 'a t, m2 : 'a t) : {
    module : 'a t,
    inj1 : 'a mod_hom,
    inj2 : 'a mod_hom,
    proj1 : 'a mod_hom,
    proj2 : 'a mod_hom
  } =
    let
      val ctx = #ctx m1
      val r = #ring ctx
      val () = checkSameRing ("ModRng.directSum", r, #ring (#ctx m2))
      val n1 = #deg m1
      val n2 = #deg m2
      val tot = n1 + n2
      fun padLeft v = Vector.tabulate (tot, fn j => if j < n1 then Vector.sub (v, j) else #zero r)
      fun padRight v = Vector.tabulate (tot, fn j => if j >= n1 then Vector.sub (v, j - n1) else #zero r)
      fun takeLeft v = Vector.tabulate (n1, fn j => Vector.sub (v, j))
      fun takeRight v = Vector.tabulate (n2, fn j => Vector.sub (v, n1 + j))
      val g1 = List.tabulate (Vector.length (#genHnf m1), fn i => padLeft (Vector.sub (#genHnf m1, i)))
      val g2 = List.tabulate (Vector.length (#genHnf m2), fn i => padRight (Vector.sub (#genHnf m2, i)))
      val q1 = List.tabulate (Vector.length (#relHnf m1), fn i => padLeft (Vector.sub (#relHnf m1, i)))
      val q2 = List.tabulate (Vector.length (#relHnf m2), fn i => padRight (Vector.sub (#relHnf m2, i)))
      val (gh, gp) = hnfNonZero ctx (tot, g1 @ g2)
      val (rh, rp) = hnfNonZero ctx (tot, q1 @ q2)
      val sumMod = {ctx = ctx, deg = tot, genHnf = gh, genPivs = gp, relHnf = rh, relPivs = rp}
      val inj1 = homFromImages (m1, sumMod, g1)
      val inj2 = homFromImages (m2, sumMod, g2)
      val proj1 = homFromImages (sumMod, m1, List.tabulate (Vector.length gh, fn i => takeLeft (Vector.sub (gh, i))))
      val proj2 = homFromImages (sumMod, m2, List.tabulate (Vector.length gh, fn i => takeRight (Vector.sub (gh, i))))
    in
      {module = sumMod, inj1 = inj1, inj2 = inj2, proj1 = proj1, proj2 = proj2}
    end

  fun image (h : 'a mod_hom) : 'a t =
    let
      val dst = #dst h
      val imgs = List.tabulate (Vector.length (#genImages h), fn i => Vector.sub (#genImages h, i))
    in
      submodule (dst, imgs)
    end

  fun kernel (h : 'a mod_hom) : 'a t =
    let
      val src = #src h
      val dst = #dst h
      val ctx = #ctx src
      val r = #ring ctx
      val rS = Vector.length (#genHnf src)
      val rQd = Vector.length (#relHnf dst)
      val n2 = #deg dst
    in
      if rS = 0 then submodule (src, [])
      else
        let
          (* Find all (c, w) with c * F + w * B_{Q_dst} = 0 => c * F in Q_dst *)
          val stacked = Vector.concat [#genImages h, #relHnf dst]
          val kerMat = leftKerEuclidean ctx (rS + rQd, n2, stacked)
          val kerGens = List.tabulate (Vector.length kerMat, fn i =>
            let
              val kRow = Vector.sub (kerMat, i)
              val cPart = Vector.tabulate (rS, fn j => Vector.sub (kRow, j))
            in
              linComb r (#deg src, cPart, #genHnf src)
            end)
        in
          submodule (src, kerGens)
        end
    end

  fun toMathHom (h : 'a mod_hom) : ('a vector, 'a vector) MathMap.hom =
    let
      val src = #src h
      val dst = #dst h
      val kerMod = kernel h
      val imgMod = image h
      val map = MathMap.partialMap {
        domainName = "ModRng(" ^ #name (#ring (#ctx src)) ^ ")",
        codomainName = "ModRng(" ^ #name (#ring (#ctx dst)) ^ ")",
        applyOpt = fn v => if member (src, v) then SOME (applyHom (h, v)) else NONE,
        preimageOpt = NONE
      }
      val kerGens = List.tabulate (Vector.length (#genHnf kerMod), fn i => Vector.sub (#genHnf kerMod, i))
      val imgGens = List.tabulate (Vector.length (#genHnf imgMod), fn i => Vector.sub (#genHnf imgMod, i))
    in
      MathMap.makeHom {
        kind = MathMap.ModuleHom,
        map = map,
        isInjectiveOpt = SOME (isZero kerMod),
        isSurjectiveOpt = SOME (equal (imgMod, dst)),
        kernelGensOpt = SOME kerGens,
        imageGensOpt = SOME imgGens
      }
    end

  (* Exact Hom_R(m1, m2) via Smith decompositions of m1 and m2 *)
  fun homSpace (m1 : 'a t, m2 : 'a t) : 'a hom_module =
    let
      val ctx = #ctx m1
      val r = #ring ctx
      val () = checkSameRing ("ModRng.homSpace", r, #ring (#ctx m2))
      val sd1 = smithData m1
      val sd2 = smithData m2
      val rS1 = Vector.length (#diag sd1)
      val rS2 = Vector.length (#diag sd2)
      (* Non-unit summands (index, modulus) where modulus = 0 for free *)
      fun collectSummands (diag, bPrime) =
        let
          val len = Vector.length diag
          fun go (i, acc) =
            if i >= len then List.rev acc
            else
              let val d = Vector.sub (diag, i) in
                if isUnit r d then go (i + 1, acc)
                else go (i + 1, (i, d, Vector.sub (bPrime, i)) :: acc)
              end
        in
          go (0, [])
        end
      val sum1 = collectSummands (#diag sd1, #bPrime sd1)
      val sum2 = collectSummands (#diag sd2, #bPrime sd2)
      val vMat1 = #vMat sd1 (* row k of B_S1 expressed in B'_1 is row k of vMat1 *)
      (* Build elementary hom sending B'_1[iIdx] |-> targetVec and all other B'_1[l] |-> 0 *)
      fun mkBasisHom (iIdx : int, targetVec : 'a vector) : 'a mod_hom =
        let
          val imgs = List.tabulate (rS1, fn rowIdx =>
            let val coeff = Vector.sub (Vector.sub (vMat1, rowIdx), iIdx) in
              vecScale r (coeff, targetVec)
            end)
        in
          homFromImages (m1, m2, imgs)
        end
      val pairs =
        List.foldr (fn ((iIdx, a, _), acc) =>
          List.foldr (fn ((_, b, g2), acc2) =>
            if #isZero r a andalso #isZero r b then
              (#zero r, mkBasisHom (iIdx, g2)) :: acc2
            else if #isZero r a then
              (b, mkBasisHom (iIdx, g2)) :: acc2
            else if #isZero r b then
              acc2
            else
              let val g = #gcd ctx (a, b) in
                if isUnit r g then acc2
                else
                  let
                    val mult =
                      case #exactDiv ctx (b, g) of
                        SOME q => q
                      | NONE => E.raiseError (E.Domain, "ModRng.homSpace", "exactDiv by gcd failed")
                  in
                    (g, mkBasisHom (iIdx, vecScale r (mult, g2))) :: acc2
                  end
              end) acc sum2) [] sum1
      val l = List.length pairs
      val rels =
        let
          fun buildRels (_, [], acc) = List.rev acc
            | buildRels (idx, (rel, _) :: rest, acc) =
                if #isZero r rel then buildRels (idx + 1, rest, acc)
                else
                  let val row = Vector.tabulate (l, fn j => if j = idx then rel else #zero r) in
                    buildRels (idx + 1, rest, row :: acc)
                  end
        in
          buildRels (0, pairs, [])
        end
      val homMod = fromRelations (ctx, l, rels)
      val basisHoms = List.map #2 pairs
      val basisArr = Vector.fromList basisHoms
      fun toHom (vec : 'a vector) : 'a mod_hom =
        if Vector.length vec <> l then
          E.raiseError (E.DimensionMismatch, "ModRng.homSpace.toHom", "vector length mismatch")
        else
          let
            val imgs = List.tabulate (rS1, fn rowIdx =>
              let
                fun sumImgs (k, acc) =
                  if k >= l then acc
                  else
                    let val ck = Vector.sub (vec, k) in
                      if #isZero r ck then sumImgs (k + 1, acc)
                      else
                        let val hk = Vector.sub (basisArr, k) in
                          sumImgs (k + 1, vecAdd r (acc, vecScale r (ck, Vector.sub (#genImages hk, rowIdx))))
                        end
                    end
              in
                sumImgs (0, zero m2)
              end)
          in
            homFromImages (m1, m2, imgs)
          end
    in
      {domain = m1, codomain = m2, module = homMod, toHom = toHom, basisHoms = basisHoms}
    end

  (* ---- Free modules over general rings (`RingCtx.ring_ctx`) ---- *)

  fun freeOverRing (ring : 'a RC.ring_ctx, n : int) : 'a ring_mod =
    if n < 0 then E.raiseError (E.Domain, "ModRng.freeOverRing", "rank must be >= 0")
    else {ring = ring, rank = n}

  fun ringModRank (m : 'a ring_mod) : int = #rank m

  fun ringModCtx (m : 'a ring_mod) : ('a, 'a vector) RC.module_ctx =
    let
      val r = #ring m
      val n = #rank m
      val z = zeroVec r n
    in
      {
        name = "FreeMod(" ^ #name r ^ "^" ^ Int.toString n ^ ")",
        ring = r,
        zero = z,
        isZero = fn v => Vector.length v = n andalso Vector.all (#isZero r) v,
        equal = vecEqual r,
        compare = vecCompare r,
        toString = fn v =>
          "[" ^ String.concatWith ", "
            (List.tabulate (Vector.length v, fn i => #toString r (Vector.sub (v, i)))) ^ "]",
        add = vecAdd r,
        sub = vecSub r,
        neg = vecNeg r,
        scale = vecScale r,
        isFree = true,
        rankOpt = SOME n
      }
    end

  fun ringDirectSum (m1 : 'a ring_mod, m2 : 'a ring_mod) : 'a ring_mod =
    let
      val () = checkSameRing ("ModRng.ringDirectSum", #ring m1, #ring m2)
    in
      {ring = #ring m1, rank = #rank m1 + #rank m2}
    end

  fun ringHomFromMatrix (src : 'a ring_mod, dst : 'a ring_mod, mat : 'a MatCtx.mat)
      : ('a vector, 'a vector) MathMap.hom =
    let
      val r = #ring src
      val () = checkSameRing ("ModRng.ringHomFromMatrix", r, #ring dst)
      val n1 = #rank src
      val n2 = #rank dst
    in
      if Vector.length mat <> n1 then
        E.raiseError (E.DimensionMismatch, "ModRng.ringHomFromMatrix", "matrix row count differs from source rank")
      else if n1 > 0 andalso not (Vector.all (fn row => Vector.length row = n2) mat) then
        E.raiseError (E.DimensionMismatch, "ModRng.ringHomFromMatrix", "matrix column count differs from codomain rank")
      else
        let
          val map = MathMap.partialMap {
            domainName = "FreeMod(" ^ #name r ^ "^" ^ Int.toString n1 ^ ")",
            codomainName = "FreeMod(" ^ #name r ^ "^" ^ Int.toString n2 ^ ")",
            applyOpt = fn v => if Vector.length v = n1 then SOME (linComb r (n2, v, mat)) else NONE,
            preimageOpt = NONE
          }
        in
          MathMap.makeHom {
            kind = MathMap.ModuleHom,
            map = map,
            isInjectiveOpt = NONE,
            isSurjectiveOpt = NONE,
            kernelGensOpt = NONE,
            imageGensOpt = NONE
          }
        end
    end
end
