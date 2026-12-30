(* Exact and algebraic sparse linear algebra over `Rational.t`, prime fields
   GF(p), GF(2), and open `TensorDtype.field` witnesses, delegating its exact
   sparse Markowitz LU, structured GE, scalar and block Wiedemann (including
   64-bit GF(2) bit-packing), and Dixon p-adic lifting kernels to
   `SparseExactCore`.

   Implements: SPARSE_EXACT *)
structure SparseExact :> SPARSE_EXACT =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure RC = RingCtx
  structure ME = MathError
  structure C = SparseExactCore

  type 'a lu_result = {
    rowPerm : int vector,
    colPerm : int vector,
    l : 'a M.t,
    u : 'a M.t,
    pivSign : int,
    rank : int
  }

  (* ---- Primality Check & Modular Inverse for `primeField` ---- *)

  val intInfZero : IntInf.int = IntInf.fromInt 0
  val intInfOne : IntInf.int = IntInf.fromInt 1
  val intInfTwo : IntInf.int = IntInf.fromInt 2

  fun powModInf (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun loop (b, e, acc) =
        if e = intInfZero then acc
        else
          let
            val acc' =
              if IntInf.andb (e, intInfOne) <> intInfZero then
                IntInf.mod (IntInf.* (acc, b), m)
              else acc
            val b' = IntInf.mod (IntInf.* (b, b), m)
            val e' = IntInf.~>> (e, 0w1)
          in
            loop (b', e', acc')
          end
    in
      loop (IntInf.mod (base, m), exp, intInfOne)
    end

  val smallPrimes : IntInf.int list =
    List.map IntInf.fromInt
      [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37,
       41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]

  val mrBases64 : IntInf.int list =
    List.map IntInf.fromInt [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]

  val mrBasesLarge : IntInf.int list =
    List.map IntInf.fromInt
      [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37,
       41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89,
       97, 101, 103, 107, 109, 113, 127, 131]

  fun isPrimeInf (n : IntInf.int) : bool =
    if IntInf.< (n, intInfTwo) then false
    else
      let
        fun checkSmall [] = NONE
          | checkSmall (q :: qs) =
              if n = q then SOME true
              else if IntInf.mod (n, q) = intInfZero then SOME false
              else checkSmall qs
      in
        case checkSmall smallPrimes of
          SOME res => res
        | NONE =>
            let
              fun factorTwos (d, s) =
                if IntInf.andb (d, intInfOne) = intInfZero then
                  factorTwos (IntInf.~>> (d, 0w1), s + 1)
                else (d, s)
              val nm1 = IntInf.- (n, intInfOne)
              val (d, s) = factorTwos (nm1, 0)
              fun mrWitness a =
                let
                  val aMod = IntInf.mod (a, n)
                in
                  if aMod = intInfZero then true
                  else
                    let
                      val x0 = powModInf (aMod, d, n)
                    in
                      if x0 = intInfOne orelse x0 = nm1 then true
                      else
                        let
                          fun sqLoop (r, x) =
                            if r >= s then false
                            else
                              let
                                val x' = IntInf.mod (IntInf.* (x, x), n)
                              in
                                if x' = nm1 then true
                                else if x' = intInfOne then false
                                else sqLoop (r + 1, x')
                              end
                        in
                          sqLoop (1, x0)
                        end
                    end
                end
              val bases =
                if IntInf.log2 n < 64 then mrBases64 else mrBasesLarge
            in
              List.all mrWitness bases
            end
      end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    let
      fun loop (r0, r1, s0, s1, t0, t1) =
        if r1 = intInfZero then (r0, s0, t0)
        else
          let
            val q = IntInf.div (r0, r1)
          in
            loop (r1, IntInf.- (r0, IntInf.* (q, r1)),
                  s1, IntInf.- (s0, IntInf.* (q, s1)),
                  t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
    in
      loop (a, b, intInfOne, intInfZero, intInfZero, intInfOne)
    end

  fun modInvInf (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val am = IntInf.mod (a, p)
    in
      if am = intInfZero then
        E.fail (E.SingularMatrix, ("division by zero modulo " ^ IntInf.toString p))
      else
        let
          val (g, s, _) = extGcdInf (am, p)
        in
          if g <> intInfOne then
            E.fail (E.SingularMatrix,
              ("element " ^ IntInf.toString am ^ " is not invertible modulo " ^ IntInf.toString p))
          else
            IntInf.mod (s, p)
        end
    end

  (* ---- Cached Prime-Field Witnesses & GF(2) ---- *)

  datatype 'v bst =
      BEmpty
    | BNode of {key : IntInf.int, value : 'v, left : 'v bst, right : 'v bst}

  fun bstLookup (cmp : IntInf.int * IntInf.int -> order) (t : 'v bst, k : IntInf.int) : 'v option =
    case t of
      BEmpty => NONE
    | BNode {key, value, left, right} =>
        (case cmp (k, key) of
           EQUAL => SOME value
         | LESS => bstLookup cmp (left, k)
         | GREATER => bstLookup cmp (right, k))

  fun bstInsert (cmp : IntInf.int * IntInf.int -> order) (t : 'v bst, k : IntInf.int, v : 'v) : 'v bst =
    case t of
      BEmpty => BNode {key = k, value = v, left = BEmpty, right = BEmpty}
    | BNode {key, value, left, right} =>
        (case cmp (k, key) of
           EQUAL => BNode {key = k, value = v, left = left, right = right}
         | LESS => BNode {key = key, value = value, left = bstInsert cmp (left, k, v), right = right}
         | GREATER => BNode {key = key, value = value, left = left, right = bstInsert cmp (right, k, v)})

  local
    val primeCache : (IntInf.int D.dtype) bst ref = ref BEmpty
    val idToPrime : IntInf.int bst ref = ref BEmpty
  in
    fun primeField (p : IntInf.int) : IntInf.int D.dtype =
      if IntInf.< (p, intInfTwo) orelse not (isPrimeInf p) then
        E.fail (E.InvalidOption,
          ("primeField: modulus must be a prime >= 2, got " ^ IntInf.toString p))
      else
        case bstLookup IntInf.compare (!primeCache, p) of
          SOME dt => dt
        | NONE =>
            let
              val rOps : IntInf.int D.ring_ops = {
                zero = intInfZero,
                one = intInfOne,
                add = fn (a, b) => IntInf.mod (IntInf.+ (a, b), p),
                sub = fn (a, b) => IntInf.mod (IntInf.- (a, b), p),
                mul = fn (a, b) => IntInf.mod (IntInf.* (a, b), p),
                neg = fn a =>
                  let val m = IntInf.mod (a, p)
                  in if m = intInfZero then intInfZero else IntInf.- (p, m) end,
                eq = fn (a, b) => IntInf.mod (a, p) = IntInf.mod (b, p),
                toString = fn a => IntInf.toString (IntInf.mod (a, p))
              }
              val fOps : IntInf.int D.field_ops = {
                ring = rOps,
                div = fn (a, b) => IntInf.mod (IntInf.* (a, modInvInf (b, p)), p),
                inv = fn a => modInvInf (a, p),
                isZero = fn a => IntInf.mod (a, p) = intInfZero,
                abs = NONE
              }
              val dt = D.exactField ("GF(" ^ IntInf.toString p ^ ")", fOps)
              val () = primeCache := bstInsert IntInf.compare (!primeCache, p, dt)
              val () =
                case D.id dt of
                  D.Boxed {id, ...} =>
                    idToPrime := bstInsert IntInf.compare (!idToPrime, IntInf.fromInt id, p)
                | _ => ()
            in
              dt
            end

    fun primeOfDtype (dt : 'a D.dtype) : IntInf.int option =
      case D.id dt of
        D.Boxed {id, ...} => bstLookup IntInf.compare (!idToPrime, IntInf.fromInt id)
      | _ => NONE
  end

  val gf2 : bool D.dtype =
    let
      val rOps : bool D.ring_ops = {
        zero = false,
        one = true,
        add = fn (a, b) => a <> b,
        sub = fn (a, b) => a <> b,
        mul = fn (a, b) => a andalso b,
        neg = fn a => a,
        eq = op =,
        toString = fn b => if b then "1" else "0"
      }
      val fOps : bool D.field_ops = {
        ring = rOps,
        div = fn (a, b) =>
          if b then a
          else E.fail (E.SingularMatrix, "division by zero in GF(2)"),
        inv = fn b =>
          if b then true
          else E.fail (E.SingularMatrix, "division by zero in GF(2)"),
        isZero = not,
        abs = NONE
      }
    in
      D.exactField ("GF(2)", fOps)
    end

  (* ---- Thin Adapters: TensorDtype <-> RingCtx & SparseMat <-> SparseExactCore.csr ---- *)

  fun sameId (a : D.dtype_id, b : D.dtype_id) : bool =
    case (a, b) of
      (D.Boxed x, D.Boxed y) => #id x = #id y
    | (D.Boxed _, _) => false
    | (_, D.Boxed _) => false
    | _ => a = b

  fun isGf2Dtype (dt : 'a D.dtype) : bool =
    D.id dt = D.Bool orelse sameId (D.id dt, D.id gf2)

  fun mkBoolFieldOps (dt : 'a D.dtype) : 'a D.field_ops =
    let
      fun toB (x : 'a) : bool =
        case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
          DT.Bool tb => T.item tb
        | _ => false
      fun ofB (b : bool) : 'a =
        T.item (DT.unpackExn dt (DT.Bool (T.full D.bool ([1], b))))
      val zeroV = ofB false
      val oneV = ofB true
      val rOps : 'a D.ring_ops = {
        zero = zeroV,
        one = oneV,
        add = fn (a, b) => ofB (toB a <> toB b),
        sub = fn (a, b) => ofB (toB a <> toB b),
        mul = fn (a, b) => ofB (toB a andalso toB b),
        neg = fn a => a,
        eq = fn (a, b) => toB a = toB b,
        toString = fn a => if toB a then "1" else "0"
      }
    in
      {
        ring = rOps,
        div = fn (a, b) =>
          if toB b then a
          else E.fail (E.SingularMatrix, "division by zero in GF(2)"),
        inv = fn b =>
          if toB b then oneV
          else E.fail (E.SingularMatrix, "division by zero in GF(2)"),
        isZero = fn a => not (toB a),
        abs = NONE
      }
    end

  fun requireExactField (opName : string, dt : 'a D.dtype) : 'a D.field_ops =
    let
      val id = D.id dt
    in
      if id = D.Bool then mkBoolFieldOps dt
      else if D.isExact id then
        case D.fieldOps dt of
          SOME f => f
        | NONE =>
            E.fail (E.InvalidDtype,
              (opName ^ ": dtype " ^ D.name dt ^ " has no field operations"))
      else
        E.fail (E.InvalidDtype,
          (opName ^ ": requires exact field dtype, got " ^ D.name dt))
    end

  fun checkCompatibleDtype (opName : string, dtA : 'a D.dtype, dtB : 'a D.dtype) : unit =
    if isGf2Dtype dtA andalso isGf2Dtype dtB then ()
    else if sameId (D.id dtA, D.id dtB) then ()
    else
      E.fail (E.InvalidDtype,
        (opName ^ ": dtype mismatch (" ^ D.name dtA ^ " vs " ^ D.name dtB ^ ")"))

  fun ringFromIntInf (rOps : 'a D.ring_ops, k : IntInf.int) : 'a =
    let
      val zeroV = #zero rOps
      val oneV = #one rOps
      val addF = #add rOps
      fun loop (n, pow2, acc) =
        if n = intInfZero then acc
        else
          let
            val acc' =
              if IntInf.andb (n, intInfOne) <> intInfZero then addF (acc, pow2)
              else acc
            val pow2' = addF (pow2, pow2)
            val n' = IntInf.~>> (n, 0w1)
          in
            loop (n', pow2', acc')
          end
    in
      if IntInf.< (k, intInfZero) then #neg rOps (loop (IntInf.~ k, oneV, zeroV))
      else loop (k, oneV, zeroV)
    end

  fun dtypeToFieldCtx (opName : string, dt : 'a D.dtype) : 'a RC.field_ctx =
    let
      val fOps = requireExactField (opName, dt)
      val rOps = #ring fOps
      val isZero = #isZero fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val charI =
        if isGf2Dtype dt then intInfTwo
        else
          case primeOfDtype dt of
            SOME p => p
          | NONE => intInfZero
      val cmpFn =
        case D.ordOps dt of
          SOME ord => #compare ord
        | NONE =>
            (fn (a, b) =>
               if #eq rOps (a, b) then EQUAL
               else String.compare (#toString rOps a, #toString rOps b))
      val fromIntFn : IntInf.int -> 'a =
        if isGf2Dtype dt then
          (fn k => if IntInf.andb (k, intInfOne) <> intInfZero then oneV else zeroV)
        else if D.id dt = D.Rational then
          (fn k => T.item (DT.unpackExn dt (DT.Rational (T.scalar D.rational (Rational.fromIntInf k)))))
        else
          case primeOfDtype dt of
            SOME p => (fn k => ringFromIntInf (rOps, IntInf.mod (k, p)))
          | NONE => (fn k => ringFromIntInf (rOps, k))
      fun invSafe a =
        if isZero a then
          ME.raiseError (ME.DivByZero, opName, "division by zero")
        else #inv fOps a
      fun divSafe (a, b) =
        if isZero b then
          ME.raiseError (ME.DivByZero, opName, "division by zero")
        else #div fOps (a, b)
      val fromRatFn : Rational.t -> 'a =
        if D.id dt = D.Rational then
          (fn q => T.item (DT.unpackExn dt (DT.Rational (T.scalar D.rational q))))
        else
          (fn q => divSafe (fromIntFn (Rational.num q), fromIntFn (Rational.den q)))
      val rCtx : 'a RC.ring_ctx = {
        name = D.name dt,
        isCommutative = true,
        characteristic = charI,
        zero = zeroV,
        one = oneV,
        isZero = isZero,
        equal = #eq rOps,
        compare = cmpFn,
        toString = #toString rOps,
        add = #add rOps,
        sub = #sub rOps,
        neg = #neg rOps,
        mul = #mul rOps,
        fromInt = fromIntFn,
        invOpt = fn a => if isZero a then NONE else SOME (#inv fOps a)
      }
    in
      {
        ring = rCtx,
        inv = invSafe,
        divF = divSafe,
        fromRational = fromRatFn
      }
    end

  fun defaultCoreBudget () : C.budget =
    let
      val maxFill = #maxFactorNnz L.default
    in
      {maxNnz = maxFill, maxFillFactor = maxFill, maxIters = 10000000}
    end

  fun mapMathErr (opName : string, f : unit -> 'a) : 'a =
    f ()
    handle ME.Error {kind, msg, ...} =>
      let
        val code =
          case kind of
            ME.Budget => E.FillLimitExceeded
          | ME.DimensionMismatch => E.DimensionMismatch
          | ME.Singular => E.SingularMatrix
          | ME.DivByZero => E.SingularMatrix
          | ME.Domain => E.InvalidOption
          | _ => E.InvalidOption
      in
        E.fail (code, opName ^ ": " ^ msg)
      end

  fun sparseMatToCsr (rCtx : 'a RC.ring_ctx, a : 'a M.t) : 'a C.csr =
    let
      val csr = M.toCsr a
      val m = M.rows csr
      val n = M.cols csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val vs = M.values csr
      val isZero = #isZero rCtx
      fun gatherRow (r, acc) =
        if r < 0 then acc
        else
          let
            val lo = Vector.sub (rp, r)
            val hi = Vector.sub (rp, r + 1)
            fun gatherCol (k, aAcc) =
              if k < lo then aAcc
              else
                let val v = Vector.sub (vs, k)
                in
                  if isZero v then gatherCol (k - 1, aAcc)
                  else gatherCol (k - 1, (r, Vector.sub (ci, k), v) :: aAcc)
                end
          in
            gatherRow (r - 1, gatherCol (hi - 1, acc))
          end
      val entries = gatherRow (m - 1, [])
    in
      C.fromTriplets rCtx {rows = m, cols = n, entries = entries}
    end

  fun csrToSparseMat (dt : 'a D.dtype, c : 'a C.csr) : 'a M.t =
    let
      val m = C.rows c
      val n = C.cols c
      val k = C.nnz c
    in
      if k = 0 then M.empty dt (m, n)
      else
        let
          val trips = C.toTriplets c
          val rp = Array.array (m + 1, 0)
          val ci = Array.array (k, 0)
          val vs = Array.array (k, D.zeroOf dt)
          fun fill (pos, curRow, []) =
                let
                  fun finishRow r =
                    if r > m then ()
                    else (Array.update (rp, r, pos); finishRow (r + 1))
                in
                  finishRow (curRow + 1)
                end
            | fill (pos, curRow, (r, col, v) :: rest) =
                let
                  fun advanceRow rr =
                    if rr > r then ()
                    else (Array.update (rp, rr, pos); advanceRow (rr + 1))
                in
                  advanceRow (curRow + 1);
                  Array.update (ci, pos, col);
                  Array.update (vs, pos, v);
                  fill (pos + 1, r, rest)
                end
          val () = Array.update (rp, 0, 0)
          val () = fill (0, 0, trips)
        in
          M.fromCsr dt {
            rows = m,
            cols = n,
            rowPtr = Array.vector rp,
            colIdx = Array.vector ci,
            values = Array.vector vs
          }
        end
    end

  (* ---- Markowitz Sparse LU & Direct Exact Solvers ---- *)

  fun markowitzLu (a : 'a M.t) : 'a lu_result =
    let
      val dt = M.dtype a
      val fctx = dtypeToFieldCtx ("markowitzLu", dt)
      val bdg = defaultCoreBudget ()
      val coreA = mapMathErr ("markowitzLu", fn () => sparseMatToCsr (#ring fctx, a))
      val res = mapMathErr ("markowitzLu", fn () => C.markowitzLu bdg fctx coreA)
    in
      {
        rowPerm = #rowPerm res,
        colPerm = #colPerm res,
        l = csrToSparseMat (dt, #l res),
        u = csrToSparseMat (dt, #u res),
        pivSign = #pivSign res,
        rank = #rank res
      }
    end

  fun solve (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val dtA = M.dtype a
      val dtB = T.dtype b
      val () = checkCompatibleDtype ("solve", dtA, dtB)
      val fctx = dtypeToFieldCtx ("solve", dtA)
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail (E.NotSquare,
            ("solve: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n))
        else ()
      val bdg = defaultCoreBudget ()
    in
      case T.shape b of
        [mb] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("solve: vector length " ^ Int.toString mb ^ " <> matrix dim " ^ Int.toString n))
          else if n = 0 then
            T.zeros dtB [0]
          else
            let
              val coreAT = mapMathErr ("solve", fn () => C.transpose (sparseMatToCsr (#ring fctx, a)))
              val xOpt = mapMathErr ("solve", fn () => C.solveLeft bdg fctx (coreAT, T.toVector b))
            in
              case xOpt of
                NONE => E.fail (E.SingularMatrix, "solve: matrix is singular")
              | SOME xVec => T.fromVector dtB ([n], xVec)
            end
      | [mb, k] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("solve: rhs rows " ^ Int.toString mb ^ " <> matrix dim " ^ Int.toString n))
          else if n = 0 orelse k = 0 then
            T.zeros dtB [n, k]
          else
            let
              val coreAT = mapMathErr ("solve", fn () => C.transpose (sparseMatToCsr (#ring fctx, a)))
              val bFlat = T.toVector b
              val xCols =
                Vector.tabulate (k, fn c =>
                  let
                    val bCol = Vector.tabulate (n, fn r => Vector.sub (bFlat, r * k + c))
                    val xOpt = mapMathErr ("solve", fn () => C.solveLeft bdg fctx (coreAT, bCol))
                  in
                    case xOpt of
                      NONE => E.fail (E.SingularMatrix, "solve: matrix is singular")
                    | SOME xVec => xVec
                  end)
              val xFlat = Vector.tabulate (n * k, fn idx =>
                Vector.sub (Vector.sub (xCols, idx mod k), idx div k))
            in
              T.fromVector dtB ([n, k], xFlat)
            end
      | _ =>
          E.fail (E.DimensionMismatch,
            ("solve: expected rank-1 or rank-2 right-hand side, got rank "
             ^ Int.toString (T.rank b)))
    end

  fun solveAll (a : 'a M.t, b : 'a T.t)
      : {particular : 'a T.t, nullBasis : 'a T.t list} option =
    let
      val dtA = M.dtype a
      val dtB = T.dtype b
      val () = checkCompatibleDtype ("solveAll", dtA, dtB)
      val fctx = dtypeToFieldCtx ("solveAll", dtA)
      val m = M.rows a
      val n = M.cols a
      val () =
        case T.shape b of
          [mb] =>
            if mb <> m then
              E.fail (E.DimensionMismatch,
                ("solveAll: vector length " ^ Int.toString mb ^ " <> rows " ^ Int.toString m))
            else ()
        | _ =>
            E.fail (E.DimensionMismatch,
              ("solveAll: expected 1-D vector of length " ^ Int.toString m))
      val bdg = defaultCoreBudget ()
      val coreAT = mapMathErr ("solveAll", fn () => C.transpose (sparseMatToCsr (#ring fctx, a)))
      val resOpt = mapMathErr ("solveAll", fn () => C.solveAllLeft bdg fctx (coreAT, T.toVector b))
    in
      case resOpt of
        NONE => NONE
      | SOME {particular, nullBasis} =>
          SOME {
            particular = T.fromVector dtB ([n], particular),
            nullBasis = List.map (fn v => T.fromVector dtB ([n], v)) nullBasis
          }
    end

  fun rank (a : 'a M.t) : int =
    let
      val dt = M.dtype a
      val fctx = dtypeToFieldCtx ("rank", dt)
      val bdg = defaultCoreBudget ()
    in
      if M.rows a = 0 orelse M.cols a = 0 then 0
      else
        mapMathErr ("rank", fn () => C.rank bdg fctx (sparseMatToCsr (#ring fctx, a)))
    end

  fun nullspace (a : 'a M.t) : 'a T.t list =
    let
      val dt = M.dtype a
      val fctx = dtypeToFieldCtx ("nullspace", dt)
      val n = M.cols a
      val bdg = defaultCoreBudget ()
      val vecs =
        mapMathErr ("nullspace", fn () =>
          C.rightNullspace bdg fctx (sparseMatToCsr (#ring fctx, a)))
    in
      List.map (fn v => T.fromVector dt ([n], v)) vecs
    end

  fun det (a : 'a M.t) : 'a =
    let
      val dt = M.dtype a
      val fctx = dtypeToFieldCtx ("det", dt)
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail (E.NotSquare,
            ("det: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n))
        else ()
      val bdg = defaultCoreBudget ()
    in
      mapMathErr ("det", fn () => C.det bdg fctx (sparseMatToCsr (#ring fctx, a)))
    end

  (* ---- Structured Gaussian Elimination & Wiedemann Solvers ---- *)

  fun structuredGe (a : 'a M.t) : {reduced : 'a M.t, elimOrder : int vector} =
    let
      val dt = M.dtype a
      val fctx = dtypeToFieldCtx ("structuredGe", dt)
      val bdg = defaultCoreBudget ()
      val {reduced, elimOrder} =
        mapMathErr ("structuredGe", fn () =>
          C.structuredGe bdg fctx (sparseMatToCsr (#ring fctx, a)))
    in
      {reduced = csrToSparseMat (dt, reduced), elimOrder = elimOrder}
    end

  fun wiedemannSolve {seed : Word64.word} (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val dtA = M.dtype a
      val dtB = T.dtype b
      val () = checkCompatibleDtype ("wiedemannSolve", dtA, dtB)
      val fctx = dtypeToFieldCtx ("wiedemannSolve", dtA)
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail (E.NotSquare,
            ("wiedemannSolve: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n))
        else ()
      val bdg = defaultCoreBudget ()
    in
      case T.shape b of
        [mb] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("wiedemannSolve: vector length " ^ Int.toString mb ^ " <> " ^ Int.toString n))
          else if n = 0 then
            T.zeros dtB [0]
          else
            let
              val coreAT = mapMathErr ("wiedemannSolve", fn () => C.transpose (sparseMatToCsr (#ring fctx, a)))
              val (xOpt, _) =
                mapMathErr ("wiedemannSolve", fn () =>
                  C.wiedemannSolveLeft bdg fctx (Random.fromSeed seed, coreAT, T.toVector b))
            in
              case xOpt of
                NONE => E.fail (E.SingularMatrix, "wiedemannSolve: matrix is singular")
              | SOME xVec => T.fromVector dtB ([n], xVec)
            end
      | [mb, k] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("wiedemannSolve: rhs rows " ^ Int.toString mb ^ " <> " ^ Int.toString n))
          else if n = 0 orelse k = 0 then
            T.zeros dtB [n, k]
          else
            let
              val coreAT = mapMathErr ("wiedemannSolve", fn () => C.transpose (sparseMatToCsr (#ring fctx, a)))
              val bFlat = T.toVector b
              fun solveCols (c, st, accRev) =
                if c >= k then Vector.fromList (List.rev accRev)
                else
                  let
                    val bCol = Vector.tabulate (n, fn r => Vector.sub (bFlat, r * k + c))
                    val (xOpt, st') =
                      mapMathErr ("wiedemannSolve", fn () =>
                        C.wiedemannSolveLeft bdg fctx (st, coreAT, bCol))
                  in
                    case xOpt of
                      NONE => E.fail (E.SingularMatrix, "wiedemannSolve: matrix is singular")
                    | SOME xVec => solveCols (c + 1, st', xVec :: accRev)
                  end
              val colsVec = solveCols (0, Random.fromSeed seed, [])
              val xFlat = Vector.tabulate (n * k, fn idx =>
                Vector.sub (Vector.sub (colsVec, idx mod k), idx div k))
            in
              T.fromVector dtB ([n, k], xFlat)
            end
      | _ =>
          E.fail (E.DimensionMismatch,
            ("wiedemannSolve: expected rank-1 or rank-2 right-hand side, got rank "
             ^ Int.toString (T.rank b)))
    end

  fun blockWiedemannNullspace {blockSize : int, maxBasis : int, seed : Word64.word} (a : 'a M.t)
      : 'a T.t list =
    let
      val () =
        if blockSize < 1 then
          E.fail (E.InvalidOption,
            ("blockWiedemannNullspace: blockSize must be >= 1, got " ^ Int.toString blockSize))
        else if maxBasis < 0 then
          E.fail (E.InvalidOption,
            ("blockWiedemannNullspace: maxBasis must be >= 0, got " ^ Int.toString maxBasis))
        else ()
      val dt = M.dtype a
      val fctx = dtypeToFieldCtx ("blockWiedemannNullspace", dt)
      val n = M.cols a
      val bdg = defaultCoreBudget ()
      val coreAT = mapMathErr ("blockWiedemannNullspace", fn () => C.transpose (sparseMatToCsr (#ring fctx, a)))
      val (vecs, _) =
        mapMathErr ("blockWiedemannNullspace", fn () =>
          C.blockWiedemannNullspaceLeft bdg fctx {blockSize = blockSize, maxBasis = maxBasis}
            (Random.fromSeed seed, coreAT))
    in
      List.map (fn v => T.fromVector dt ([n], v)) vecs
    end

  fun wiedemannNullspace {maxBasis : int, seed : Word64.word} (a : 'a M.t) : 'a T.t list =
    let
      val () =
        if maxBasis < 0 then
          E.fail (E.InvalidOption,
            ("wiedemannNullspace: maxBasis must be >= 0, got " ^ Int.toString maxBasis))
        else ()
      val dt = M.dtype a
      val fctx = dtypeToFieldCtx ("wiedemannNullspace", dt)
      val n = M.cols a
      val bdg = defaultCoreBudget ()
      val coreAT = mapMathErr ("wiedemannNullspace", fn () => C.transpose (sparseMatToCsr (#ring fctx, a)))
      val (vecs1, st1) =
        mapMathErr ("wiedemannNullspace", fn () =>
          C.blockWiedemannNullspaceLeft bdg fctx {blockSize = 1, maxBasis = maxBasis}
            (Random.fromSeed seed, coreAT))
      val vecs =
        if List.null vecs1 andalso maxBasis > 0 andalso M.rows a > 0 andalso n > 0 then
          #1 (mapMathErr ("wiedemannNullspace", fn () =>
                C.blockWiedemannNullspaceLeft bdg fctx {blockSize = 4, maxBasis = maxBasis}
                  (st1, coreAT)))
        else vecs1
    in
      List.map (fn v => T.fromVector dt ([n], v)) vecs
    end

  fun blockWiedemannGf2Nullspace {maxBasis : int, seed : Word64.word} (a : M.bool_t) : T.mask list =
    let
      val () =
        if maxBasis < 0 then
          E.fail (E.InvalidOption,
            ("blockWiedemannGf2Nullspace: maxBasis must be >= 0, got " ^ Int.toString maxBasis))
        else if not (isGf2Dtype (M.dtype a)) then
          E.fail (E.InvalidDtype,
            ("blockWiedemannGf2Nullspace: expected gf2 or bool matrix, got " ^ D.name (M.dtype a)))
        else ()
      val n = M.cols a
      val bdg = defaultCoreBudget ()
      val gf2Ring = #ring (#field RC.gf2FiniteFieldCtx)
      val coreAT = mapMathErr ("blockWiedemannGf2Nullspace", fn () =>
        C.transpose (sparseMatToCsr (gf2Ring, a)))
      val (vecs, _) =
        mapMathErr ("blockWiedemannGf2Nullspace", fn () =>
          C.blockWiedemannGf2Nullspace bdg {maxBasis = maxBasis}
            (Random.fromSeed seed, coreAT))
    in
      List.map (fn v => T.fromVector D.bool ([n], v)) vecs
    end

  (* ---- Dixon p-adic Lifting ---- *)

  fun dixonSolve (a : M.q_t, b : T.q_t) : T.q_t =
    let
      val () =
        if D.id (M.dtype a) <> D.Rational then
          E.fail (E.InvalidDtype, ("dixonSolve: expected rational matrix, got " ^ D.name (M.dtype a)))
        else if T.dtypeId b <> D.Rational then
          E.fail (E.InvalidDtype, ("dixonSolve: expected rational vector, got " ^ D.name (T.dtype b)))
        else ()
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail (E.NotSquare,
            ("dixonSolve: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n))
        else ()
      val bdg = defaultCoreBudget ()
    in
      case T.shape b of
        [mb] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("dixonSolve: vector length " ^ Int.toString mb ^ " <> " ^ Int.toString n))
          else if n = 0 then
            T.zeros D.rational [0]
          else
            let
              val coreAT = mapMathErr ("dixonSolve", fn () =>
                C.transpose (sparseMatToCsr (#ring RC.ratFieldCtx, a)))
              val xOpt = mapMathErr ("dixonSolve", fn () =>
                C.dixonSolveRat bdg (coreAT, T.toVector b))
            in
              case xOpt of
                NONE => E.fail (E.SingularMatrix, "dixonSolve: matrix is singular")
              | SOME xVec => T.fromVector D.rational ([n], xVec)
            end
      | [mb, k] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("dixonSolve: rhs rows " ^ Int.toString mb ^ " <> " ^ Int.toString n))
          else if n = 0 orelse k = 0 then
            T.zeros D.rational [n, k]
          else
            let
              val coreAT = mapMathErr ("dixonSolve", fn () =>
                C.transpose (sparseMatToCsr (#ring RC.ratFieldCtx, a)))
              val bFlat = T.toVector b
              val xCols =
                Vector.tabulate (k, fn c =>
                  let
                    val bCol = Vector.tabulate (n, fn r => Vector.sub (bFlat, r * k + c))
                    val xOpt = mapMathErr ("dixonSolve", fn () =>
                      C.dixonSolveRat bdg (coreAT, bCol))
                  in
                    case xOpt of
                      NONE => E.fail (E.SingularMatrix, "dixonSolve: matrix is singular")
                    | SOME xVec => xVec
                  end)
              val xFlat = Vector.tabulate (n * k, fn idx =>
                Vector.sub (Vector.sub (xCols, idx mod k), idx div k))
            in
              T.fromVector D.rational ([n, k], xFlat)
            end
      | _ =>
          E.fail (E.DimensionMismatch,
            ("dixonSolve: expected rank-1 or rank-2 right-hand side, got rank "
             ^ Int.toString (T.rank b)))
    end

  fun dixonSolveInt (a : M.z_t, b : T.z_t) : T.q_t =
    let
      val () =
        if D.id (M.dtype a) <> D.IntInf then
          E.fail (E.InvalidDtype, ("dixonSolveInt: expected intinf matrix, got " ^ D.name (M.dtype a)))
        else if T.dtypeId b <> D.IntInf then
          E.fail (E.InvalidDtype, ("dixonSolveInt: expected intinf vector, got " ^ D.name (T.dtype b)))
        else ()
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail (E.NotSquare,
            ("dixonSolveInt: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n))
        else ()
      val bdg = defaultCoreBudget ()
    in
      case T.shape b of
        [mb] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("dixonSolveInt: vector length " ^ Int.toString mb ^ " <> " ^ Int.toString n))
          else if n = 0 then
            T.zeros D.rational [0]
          else
            let
              val coreAT = mapMathErr ("dixonSolveInt", fn () =>
                C.transpose (sparseMatToCsr (RC.intRingCtx, a)))
              val xOpt = mapMathErr ("dixonSolveInt", fn () =>
                C.dixonSolveInt bdg (coreAT, T.toVector b))
            in
              case xOpt of
                NONE => E.fail (E.SingularMatrix, "dixonSolveInt: matrix is singular")
              | SOME xVec => T.fromVector D.rational ([n], xVec)
            end
      | [mb, k] =>
          if mb <> n then
            E.fail (E.DimensionMismatch,
              ("dixonSolveInt: rhs rows " ^ Int.toString mb ^ " <> " ^ Int.toString n))
          else if n = 0 orelse k = 0 then
            T.zeros D.rational [n, k]
          else
            let
              val coreAT = mapMathErr ("dixonSolveInt", fn () =>
                C.transpose (sparseMatToCsr (RC.intRingCtx, a)))
              val bFlat = T.toVector b
              val xCols =
                Vector.tabulate (k, fn c =>
                  let
                    val bCol = Vector.tabulate (n, fn r => Vector.sub (bFlat, r * k + c))
                    val xOpt = mapMathErr ("dixonSolveInt", fn () =>
                      C.dixonSolveInt bdg (coreAT, bCol))
                  in
                    case xOpt of
                      NONE => E.fail (E.SingularMatrix, "dixonSolveInt: matrix is singular")
                    | SOME xVec => xVec
                  end)
              val xFlat = Vector.tabulate (n * k, fn idx =>
                Vector.sub (Vector.sub (xCols, idx mod k), idx div k))
            in
              T.fromVector D.rational ([n, k], xFlat)
            end
      | _ =>
          E.fail (E.DimensionMismatch,
            ("dixonSolveInt: expected rank-1 or rank-2 right-hand side, got rank "
             ^ Int.toString (T.rank b)))
    end
end
