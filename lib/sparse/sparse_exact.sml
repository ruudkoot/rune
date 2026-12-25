(* Exact and algebraic sparse linear algebra over `Rational.t`, prime fields
   GF(p), GF(2), and open `TensorDtype.field` witnesses, including
   Markowitz-pivoted sparse LU/RREF, structured Gaussian elimination, scalar and
   block Wiedemann solvers, and Dixon p-adic lifting.

   Implements: SPARSE_EXACT *)
structure SparseExact :> SPARSE_EXACT =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure M = SparseMat

  val smGamma : Word64.word = 0wx9E3779B97F4A7C15
  val smMul1 : Word64.word = 0wxBF58476D1CE4E5B9
  val smMul2 : Word64.word = 0wx94D049BB133111EB

  fun splitMix64Next (state : Word64.word) : Word64.word * Word64.word =
    let
      val s = Word64.+ (state, smGamma)
      val z1 = Word64.* (Word64.xorb (s, Word64.>> (s, 0w30)), smMul1)
      val z2 = Word64.* (Word64.xorb (z1, Word64.>> (z1, 0w27)), smMul2)
    in
      (Word64.xorb (z2, Word64.>> (z2, 0w31)), s)
    end

  type 'a lu_result = {
    rowPerm : int vector,
    colPerm : int vector,
    l : 'a M.t,
    u : 'a M.t,
    pivSign : int,
    rank : int
  }

  (* ---- Small Helpers & Deterministic PRNG ---- *)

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
        E.fail E.SingularMatrix ("division by zero modulo " ^ IntInf.toString p)
      else
        let
          val (g, s, _) = extGcdInf (am, p)
        in
          if g <> intInfOne then
            E.fail E.SingularMatrix
              ("element " ^ IntInf.toString am ^ " is not invertible modulo " ^ IntInf.toString p)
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
    val idToPrime : (IntInf.int) bst ref = ref BEmpty
  in
    fun primeField (p : IntInf.int) : IntInf.int D.dtype =
      if IntInf.< (p, intInfTwo) orelse not (isPrimeInf p) then
        E.fail E.InvalidOption
          ("primeField: modulus must be a prime >= 2, got " ^ IntInf.toString p)
      else
        case bstLookup IntInf.compare (!primeCache, p) of
          SOME dt => dt
        | NONE =>
            let
              fun norm x = IntInf.mod (x, p)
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
          else E.fail E.SingularMatrix "division by zero in GF(2)",
        inv = fn b =>
          if b then true
          else E.fail E.SingularMatrix "division by zero in GF(2)",
        isZero = not,
        abs = NONE
      }
    in
      D.exactField ("GF(2)", fOps)
    end

  (* ---- Field Abstraction over Exact Dtypes (including TensorDtype.bool) ---- *)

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
          else E.fail E.SingularMatrix "division by zero in GF(2)",
        inv = fn b =>
          if toB b then oneV
          else E.fail E.SingularMatrix "division by zero in GF(2)",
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
            E.fail E.InvalidDtype
              (opName ^ ": dtype " ^ D.name dt ^ " has no field operations")
      else
        E.fail E.InvalidDtype
          (opName ^ ": requires exact field dtype, got " ^ D.name dt)
    end

  fun checkCompatibleDtype (opName : string, dtA : 'a D.dtype, dtB : 'a D.dtype) : unit =
    if isGf2Dtype dtA andalso isGf2Dtype dtB then ()
    else if sameId (D.id dtA, D.id dtB) then ()
    else
      E.fail E.InvalidDtype
        (opName ^ ": dtype mismatch (" ^ D.name dtA ^ " vs " ^ D.name dtB ^ ")")

  fun rationalBitLenFn (dt : 'a D.dtype) : ('a -> int) option =
    if D.id dt <> D.Rational then NONE
    else
      SOME (fn x =>
        case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
          DT.Rational tq =>
            let
              val q = T.item tq
              val numAbs = IntInf.+ (IntInf.abs (Rational.num q), intInfOne)
              val denPlus = IntInf.+ (Rational.den q, intInfOne)
            in
              IntInf.log2 numAbs + IntInf.log2 denPlus
            end
        | _ => 0)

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

  fun randomFieldVal (dt : 'a D.dtype, fOps : 'a D.field_ops, nonzero : bool, st : Word64.word)
      : 'a * Word64.word =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val (w, st1) = splitMix64Next st
    in
      if isGf2Dtype dt then
        let
          val b = if nonzero then true else (Word64.andb (w, 0w1) = 0w1)
        in
          (if b then oneV else zeroV, st1)
        end
      else
        case D.id dt of
          D.Rational =>
            let
              val (w2, st2) = splitMix64Next st1
              val numMag = IntInf.fromLarge (Word64.toLargeInt (Word64.mod (w, 0w97)))
              val denVal = IntInf.+ (intInfOne, IntInf.fromLarge (Word64.toLargeInt (Word64.mod (w2, 0w17))))
              val sign = if Word64.andb (Word64.>> (w, 0w62), 0w1) = 0w0 then 1 else ~1
              val numVal =
                if nonzero then
                  IntInf.* (IntInf.fromInt sign, IntInf.+ (intInfOne, numMag))
                else
                  IntInf.* (IntInf.fromInt sign, numMag)
              val q = Rational.make (numVal, denVal)
              val x = T.item (DT.unpackExn dt (DT.Rational (T.scalar D.rational q)))
            in
              (x, st2)
            end
        | _ =>
            (case primeOfDtype dt of
               SOME p =>
                 let
                   val (w2, st2) = splitMix64Next st1
                   val hi = Word64.toLargeInt w
                   val lo = Word64.toLargeInt w2
                   val combined = IntInf.+ (IntInf.<< (hi, 0w64), lo)
                   val v =
                     if nonzero then
                       let
                         val pm1 = IntInf.- (p, intInfOne)
                       in
                         if pm1 <= intInfZero then intInfOne
                         else IntInf.+ (intInfOne, IntInf.mod (combined, pm1))
                       end
                     else
                       IntInf.mod (combined, p)
                 in
                   (ringFromIntInf (rOps, v), st2)
                 end
             | NONE =>
                 let
                   (* General open TensorDtype.field: build k * one *)
                   val kMax = Word64.toInt (Word64.mod (w, 0w11)) + 1
                   val signNeg = Word64.andb (Word64.>> (w, 0w10), 0w1) = 0w1
                   fun buildMul (0, acc) = acc
                     | buildMul (k, acc) = buildMul (k - 1, #add rOps (acc, oneV))
                   val raw =
                     if not nonzero andalso Word64.andb (w, 0w7) = 0w0 then zeroV
                     else
                       let
                         val pos = buildMul (kMax, zeroV)
                       in
                         if signNeg then #neg rOps pos else pos
                       end
                   val res =
                     if nonzero andalso #isZero fOps raw then oneV else raw
                 in
                   (res, st1)
                 end)
    end

  fun randomFieldVec (dt : 'a D.dtype, fOps : 'a D.field_ops, n : int, nonzero : bool, st0 : Word64.word)
      : 'a array * Word64.word =
    let
      val zeroV = #zero (#ring fOps)
      val arr = Array.array (n, zeroV)
      fun loop (i, st) =
        if i >= n then st
        else
          let
            val (v, st') = randomFieldVal (dt, fOps, nonzero, st)
          in
            Array.update (arr, i, v);
            loop (i + 1, st')
          end
      val stEnd = loop (0, st0)
    in
      (arr, stEnd)
    end

  (* ---- CSR Extraction & Permutation Parity ---- *)

  type 'a csr_data = {
    nrows : int,
    ncols : int,
    rowPtr : int vector,
    colIdx : int vector,
    values : 'a vector
  }

  (* Extract canonical CSR data filtering explicit structural zeros. *)
  fun extractCleanCsr (dt : 'a D.dtype, fOps : 'a D.field_ops, a : 'a M.t)
      : int * int * (int * 'a) list array * int =
    let
      val csr = M.toCsr a
      val m = M.rows csr
      val n = M.cols csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val vals = M.values csr
      val isZero = #isZero fOps
      val rows = Array.array (m, [])
      val nnzAcc = ref 0
      fun buildRow r =
        if r >= m then ()
        else
          let
            val lo = Vector.sub (rp, r)
            val hi = Vector.sub (rp, r + 1)
            fun gather (k, acc) =
              if k < lo then acc
              else
                let
                  val v = Vector.sub (vals, k)
                in
                  if isZero v then gather (k - 1, acc)
                  else
                    (nnzAcc := !nnzAcc + 1;
                     gather (k - 1, (Vector.sub (ci, k), v) :: acc))
                end
          in
            Array.update (rows, r, gather (hi - 1, []));
            buildRow (r + 1)
          end
      val () = buildRow 0
    in
      (m, n, rows, !nnzAcc)
    end

  fun permSign (p : int vector) : int =
    let
      val n = Vector.length p
      val vis = Array.array (n, false)
      fun traceCycle (i, len) =
        if Array.sub (vis, i) then len
        else (Array.update (vis, i, true); traceCycle (Vector.sub (p, i), len + 1))
      fun loop (i, parity) =
        if i >= n then parity
        else if Array.sub (vis, i) then loop (i + 1, parity)
        else
          let
            val len = traceCycle (i, 0)
            val p' = if (len - 1) mod 2 = 1 then ~parity else parity
          in
            loop (i + 1, p')
          end
    in
      loop (0, 1)
    end

  fun invertPermVec (p : int vector) : int vector =
    let
      val n = Vector.length p
      val inv = Array.array (n, 0)
      fun loop i =
        if i >= n then ()
        else (Array.update (inv, Vector.sub (p, i), i); loop (i + 1))
      val () = loop 0
    in
      Array.vector inv
    end

  fun sortColPairsAsc (xs : (int * 'a) list) : (int * 'a) list =
    let
      val arr = Array.fromList xs
      val n = Array.length arr
      fun ins i =
        if i >= n then ()
        else
          let
            val key as (kc, _) = Array.sub (arr, i)
            fun shift j =
              if j <= 0 then Array.update (arr, 0, key)
              else
                let val prev as (pc, _) = Array.sub (arr, j - 1)
                in
                  if pc > kc then (Array.update (arr, j, prev); shift (j - 1))
                  else Array.update (arr, j, key)
                end
          in
            shift i;
            ins (i + 1)
          end
      fun mergeSort (l, r) =
        if r - l <= 24 then
          let
            fun insRange i =
              if i >= r then ()
              else
                let
                  val key as (kc, _) = Array.sub (arr, i)
                  fun shift j =
                    if j <= l then Array.update (arr, l, key)
                    else
                      let val prev as (pc, _) = Array.sub (arr, j - 1)
                      in
                        if pc > kc then (Array.update (arr, j, prev); shift (j - 1))
                        else Array.update (arr, j, key)
                      end
                in
                  shift i;
                  insRange (i + 1)
                end
          in
            insRange (l + 1)
          end
        else
          let
            val mid = l + (r - l) div 2
            val () = mergeSort (l, mid)
            val () = mergeSort (mid, r)
            val left = Vector.tabulate (mid - l, fn k => Array.sub (arr, l + k))
            val right = Vector.tabulate (r - mid, fn k => Array.sub (arr, mid + k))
            val nl = Vector.length left
            val nr = Vector.length right
            fun mrg (il, ir, dst) =
              if il >= nl andalso ir >= nr then ()
              else if il >= nl then
                (Array.update (arr, dst, Vector.sub (right, ir)); mrg (il, ir + 1, dst + 1))
              else if ir >= nr then
                (Array.update (arr, dst, Vector.sub (left, il)); mrg (il + 1, ir, dst + 1))
              else
                let
                  val a as (ac, _) = Vector.sub (left, il)
                  val b as (bc, _) = Vector.sub (right, ir)
                in
                  if ac <= bc then
                    (Array.update (arr, dst, a); mrg (il + 1, ir, dst + 1))
                  else
                    (Array.update (arr, dst, b); mrg (il, ir + 1, dst + 1))
                end
          in
            mrg (0, 0, l)
          end
    in
      if n <= 1 then xs
      else if n <= 24 then (ins 1; Array.foldr op :: [] arr)
      else (mergeSort (0, n); Array.foldr op :: [] arr)
    end

  fun rowsArrayToCsr (dt : 'a D.dtype, m : int, n : int, rows : (int * 'a) list array) : 'a M.t =
    let
      val rp = Array.array (m + 1, 0)
      fun countPass (i, acc) =
        if i >= m then (Array.update (rp, m, acc); acc)
        else
          (Array.update (rp, i, acc);
           countPass (i + 1, acc + List.length (Array.sub (rows, i))))
      val nnz = countPass (0, 0)
      val ci = Array.array (nnz, 0)
      val zeroV = D.zeroOf dt
      val vs = Array.array (nnz, zeroV)
      fun fillPass (i, pos) =
        if i >= m then ()
        else
          let
            fun emit ([], p) = p
              | emit ((c, v) :: rest, p) =
                  (Array.update (ci, p, c);
                   Array.update (vs, p, v);
                   emit (rest, p + 1))
            val pos' = emit (Array.sub (rows, i), pos)
          in
            fillPass (i + 1, pos')
          end
      val () = fillPass (0, 0)
    in
      M.fromCsr dt {
        rows = m,
        cols = n,
        rowPtr = Array.vector rp,
        colIdx = Array.vector ci,
        values = Array.vector vs
      }
    end

  (* ---- Markowitz Sparse LU Factorization ---- *)

  fun markowitzLu (a : 'a M.t) : 'a lu_result =
    let
      val dt = M.dtype a
      val fOps = requireExactField ("markowitzLu", dt)
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val divF = #div fOps
      val isZero = #isZero fOps
      val bitLenOpt = rationalBitLenFn dt
      val maxFill = #maxFactorNnz E.defaultLimits
      val (m, n, rows, initNnz) = extractCleanCsr (dt, fOps, a)
    in
      if m = 0 orelse n = 0 then
        let
          val rowPerm = Vector.tabulate (m, fn i => i)
          val colPerm = Vector.tabulate (n, fn j => j)
          val lMat = M.eye dt m
          val uMat = M.empty dt (m, n)
        in
          {rowPerm = rowPerm, colPerm = colPerm, l = lMat, u = uMat, pivSign = 1, rank = 0}
        end
      else
        let
          val rowElim = Array.array (m, false)
          val colElim = Array.array (n, false)
          val rowDeg = Array.tabulate (m, fn r => List.length (Array.sub (rows, r)))
          val colDeg = Array.array (n, 0)
          val colRows = Array.array (n, [])
          val () =
            let
              fun initCols r =
                if r >= m then ()
                else
                  let
                    fun addCol (c, _) =
                      (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                       Array.update (colRows, c, r :: Array.sub (colRows, c)))
                  in
                    List.app addCol (Array.sub (rows, r));
                    initCols (r + 1)
                  end
            in
              initCols 0
            end

          val rowBuckets = Array.array (n + 1, [])
          val deg1Rows : int list ref = ref []
          val deg1Cols : int list ref = ref []
          val minBucket = ref (n + 1)

          fun pushRowBucket (r, d) =
            if d <= 0 then ()
            else
              (if d = 1 then deg1Rows := r :: !deg1Rows else ();
               Array.update (rowBuckets, d, r :: Array.sub (rowBuckets, d));
               if d < !minBucket then minBucket := d else ())

          val () =
            let
              fun initR r =
                if r >= m then ()
                else (pushRowBucket (r, Array.sub (rowDeg, r)); initR (r + 1))
              fun initC c =
                if c >= n then ()
                else (if Array.sub (colDeg, c) = 1 then deg1Cols := c :: !deg1Cols else ();
                      initC (c + 1))
            in
              initR 0;
              initC 0
            end

          val activeNnz = ref initNnz
          val lNnz = ref m
          val uNnz = ref 0
          val lEntries = Array.array (m, [])
          val uPivotRows : (int * 'a) list array = Array.array (Int.min (m, n), [])
          val pivRowsRev : int list ref = ref []
          val pivColsRev : int list ref = ref []
          val scanStamp = Array.array (m, 0)
          val stampCounter = ref 0

          fun listRowActiveCol (c : int) : int list =
            let
              val st = !stampCounter + 1
              val () = stampCounter := st
              val raw = Array.sub (colRows, c)
              fun filterRows ([], acc) = acc
                | filterRows (r :: rs, acc) =
                    if Array.sub (rowElim, r) orelse Array.sub (scanStamp, r) = st then
                      filterRows (rs, acc)
                    else
                      let
                        fun hasC [] = false
                          | hasC ((cc, _) :: rest) =
                              if cc = c then true
                              else if cc > c then false
                              else hasC rest
                      in
                        if hasC (Array.sub (rows, r)) then
                          (Array.update (scanStamp, r, st);
                           filterRows (rs, r :: acc))
                        else
                          filterRows (rs, acc)
                      end
              val clean = filterRows (raw, [])
            in
              if List.length raw > 2 * Array.sub (colDeg, c) + 8 then
                Array.update (colRows, c, clean)
              else ();
              clean
            end

          fun minActiveColDeg () : int =
            let
              fun loop (c, best) =
                if c >= n then best
                else if Array.sub (colElim, c) then loop (c + 1, best)
                else
                  let val cd = Array.sub (colDeg, c)
                  in
                    if cd > 0 andalso cd < best then loop (c + 1, cd)
                    else loop (c + 1, best)
                  end
            in
              loop (0, m + 1)
            end

          fun popDeg1Row () : (int * int * 'a) option =
            case !deg1Rows of
              [] => NONE
            | r :: rest =>
                (deg1Rows := rest;
                 if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> 1 then
                   popDeg1Row ()
                 else
                   case Array.sub (rows, r) of
                     [(c, v)] => SOME (r, c, v)
                   | _ => popDeg1Row ())

          fun popDeg1Col () : (int * int * 'a) option =
            case !deg1Cols of
              [] => NONE
            | c :: rest =>
                (deg1Cols := rest;
                 if Array.sub (colElim, c) orelse Array.sub (colDeg, c) <> 1 then
                   popDeg1Col ()
                 else
                   case listRowActiveCol c of
                     [r] =>
                       let
                         fun findV [] = NONE
                           | findV ((cc, vv) :: xs) =
                               if cc = c then SOME (r, c, vv)
                               else if cc > c then NONE
                               else findV xs
                       in
                         findV (Array.sub (rows, r))
                       end
                   | _ => popDeg1Col ())

          fun betterCand (cost, sumDeg, r, c, v, bestOpt) =
            case bestOpt of
              NONE => SOME (cost, sumDeg, r, c, v)
            | SOME (bCost, bSum, br, bc, bv) =>
                let
                  val isBetter =
                    if IntInf.< (cost, bCost) then true
                    else if IntInf.> (cost, bCost) then false
                    else if sumDeg < bSum then true
                    else if sumDeg > bSum then false
                    else
                      (case bitLenOpt of
                         SOME bl =>
                           let
                             val blNew = bl v
                             val blOld = bl bv
                           in
                             if blNew < blOld then true
                             else if blNew > blOld then false
                             else r < br orelse (r = br andalso c < bc)
                           end
                       | NONE => r < br orelse (r = br andalso c < bc))
                in
                  if isBetter then SOME (cost, sumDeg, r, c, v) else bestOpt
                end

          fun pickPivot () : (int * int * 'a) option =
            case popDeg1Row () of
              SOME p => SOME p
            | NONE =>
                (case popDeg1Col () of
                   SOME p => SOME p
                 | NONE =>
                     let
                       val minCd = minActiveColDeg ()
                     in
                       if minCd > m then NONE
                       else
                         let
                           fun scanBuckets (d, bestOpt) =
                             if d > n then bestOpt
                             else
                               let
                                 val stopEarly =
                                   case bestOpt of
                                     NONE => false
                                   | SOME (bCost, _, _, _, _) =>
                                       IntInf.> (IntInf.* (IntInf.fromInt (d - 1), IntInf.fromInt (minCd - 1)), bCost)
                               in
                                 if stopEarly then bestOpt
                                 else
                                   let
                                     val rawList = Array.sub (rowBuckets, d)
                                     fun scanList ([], liveAcc, curBest) =
                                           (Array.update (rowBuckets, d, liveAcc);
                                            scanBuckets (d + 1, curBest))
                                       | scanList (r :: rs, liveAcc, curBest) =
                                           if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> d then
                                             scanList (rs, liveAcc, curBest)
                                           else
                                             let
                                               val rowEntries = Array.sub (rows, r)
                                               fun scanCols ([], b) = b
                                                 | scanCols ((c, v) :: cs, b) =
                                                     let
                                                       val cd = Array.sub (colDeg, c)
                                                       val cost = IntInf.* (IntInf.fromInt (d - 1), IntInf.fromInt (cd - 1))
                                                     in
                                                       scanCols (cs, betterCand (cost, d + cd, r, c, v, b))
                                                     end
                                               val b' = scanCols (rowEntries, curBest)
                                             in
                                               scanList (rs, r :: liveAcc, b')
                                             end
                                   in
                                     scanList (rawList, [], bestOpt)
                                   end
                               end
                         in
                           case scanBuckets (!minBucket, NONE) of
                             NONE => NONE
                           | SOME (_, _, r, c, v) => SOME (r, c, v)
                         end
                     end)

          (* Merge target row `rRow` with `rRow - mult * pivRow` (excluding pivCol).
             Returns `(newRow, deltaActiveNnz, newlyAddedCols, removedCols)`. *)
          fun mergeElimRow (rRow : (int * 'a) list, pivRow : (int * 'a) list,
                            pivCol : int, mult : 'a)
              : (int * 'a) list * int * int list * int list =
            let
              fun loop (xs, ys, accRev, dNnz, added, removed) =
                case (xs, ys) of
                  ([], []) => (List.rev accRev, dNnz, added, removed)
                | ((cx, vx) :: xs', []) =>
                    if cx = pivCol then
                      loop (xs', [], accRev, dNnz - 1, added, cx :: removed)
                    else
                      loop (xs', [], (cx, vx) :: accRev, dNnz, added, removed)
                | ([], (cy, vy) :: ys') =>
                    if cy = pivCol then
                      loop ([], ys', accRev, dNnz, added, removed)
                    else
                      let
                        val vNew = subF (zeroV, mulF (mult, vy))
                      in
                        if isZero vNew then loop ([], ys', accRev, dNnz, added, removed)
                        else loop ([], ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                      end
                | ((cx, vx) :: xs', (cy, vy) :: ys') =>
                    if cx < cy then
                      if cx = pivCol then
                        loop (xs', ys, accRev, dNnz - 1, added, cx :: removed)
                      else
                        loop (xs', ys, (cx, vx) :: accRev, dNnz, added, removed)
                    else if cy < cx then
                      if cy = pivCol then
                        loop (xs, ys', accRev, dNnz, added, removed)
                      else
                        let
                          val vNew = subF (zeroV, mulF (mult, vy))
                        in
                          if isZero vNew then loop (xs, ys', accRev, dNnz, added, removed)
                          else loop (xs, ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                        end
                    else (* cx = cy *)
                      if cx = pivCol then
                        loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                      else
                        let
                          val vNew = subF (vx, mulF (mult, vy))
                        in
                          if isZero vNew then
                            loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                          else
                            loop (xs', ys', (cx, vNew) :: accRev, dNnz, added, removed)
                        end
            in
              loop (rRow, pivRow, [], 0, [], [])
            end

          fun elimStep (k : int) : int =
            case pickPivot () of
              NONE => k
            | SOME (pivRow, pivCol, pivVal) =>
                let
                  val pivRowList = Array.sub (rows, pivRow)
                  val () = Array.update (uPivotRows, k, pivRowList)
                  val () = uNnz := !uNnz + List.length pivRowList
                  val () = activeNnz := !activeNnz - List.length pivRowList
                  val () = Array.update (rowElim, pivRow, true)
                  val () = Array.update (colElim, pivCol, true)
                  val () = Array.update (rowDeg, pivRow, 0)
                  val () = Array.update (rows, pivRow, [])
                  val () = pivRowsRev := pivRow :: !pivRowsRev
                  val () = pivColsRev := pivCol :: !pivColsRev
                  (* Decrement colDeg for columns in pivRow *)
                  val () = List.app (fn (c, _) =>
                    let val cd' = Array.sub (colDeg, c) - 1
                    in
                      Array.update (colDeg, c, cd');
                      if cd' = 1 andalso not (Array.sub (colElim, c)) then
                        deg1Cols := c :: !deg1Cols
                      else ()
                    end) pivRowList
                  (* Eliminate pivCol from active rows in pivCol *)
                  val targets = listRowActiveCol pivCol
                  fun findColVal ([], _) = NONE
                    | findColVal ((cc, vv) :: rest, targetC) =
                        if cc = targetC then SOME vv
                        else if cc > targetC then NONE
                        else findColVal (rest, targetC)
                  fun updateTarget r =
                    if Array.sub (rowElim, r) then ()
                    else
                      case findColVal (Array.sub (rows, r), pivCol) of
                        NONE => ()
                      | SOME entryVal =>
                          let
                            val mult = divF (entryVal, pivVal)
                            val () = Array.update (lEntries, r, (k, mult) :: Array.sub (lEntries, r))
                            val () = lNnz := !lNnz + 1
                            val (newR, dNnz, added, removed) =
                              mergeElimRow (Array.sub (rows, r), pivRowList, pivCol, mult)
                            val () = activeNnz := !activeNnz + dNnz
                            val () =
                              if !lNnz + !uNnz + !activeNnz > maxFill then
                                E.fail E.FillLimitExceeded
                                  ("Markowitz LU factor fill-in exceeded maxFactorNnz "
                                   ^ Int.toString maxFill)
                              else ()
                            val () = Array.update (rows, r, newR)
                            val newDeg = List.length newR
                            val () = Array.update (rowDeg, r, newDeg)
                            val () = pushRowBucket (r, newDeg)
                            val () = List.app (fn c =>
                              let val cd' = Array.sub (colDeg, c) + 1
                              in
                                Array.update (colDeg, c, cd');
                                Array.update (colRows, c, r :: Array.sub (colRows, c))
                              end) added
                            val () = List.app (fn c =>
                              if c = pivCol then ()
                              else
                                let val cd' = Array.sub (colDeg, c) - 1
                                in
                                  Array.update (colDeg, c, cd');
                                  if cd' = 1 andalso not (Array.sub (colElim, c)) then
                                    deg1Cols := c :: !deg1Cols
                                  else ()
                                end) removed
                          in
                            ()
                          end
                  val () = List.app updateTarget targets
                in
                  elimStep (k + 1)
                end

          val rRank = elimStep 0

          (* Build full rowPerm and colPerm *)
          fun appendRemaining (limit, elimArr, accRev) =
            let
              fun loop (i, acc) =
                if i >= limit then Vector.fromList (List.rev acc)
                else if Array.sub (elimArr, i) then loop (i + 1, acc)
                else loop (i + 1, i :: acc)
            in
              loop (0, accRev)
            end

          val rowPerm = appendRemaining (m, rowElim, !pivRowsRev)
          val colPerm = appendRemaining (n, colElim, !pivColsRev)
          val invColPerm = invertPermVec colPerm

          (* Build L (m x m CSR, unit diagonal) *)
          val lRowsArr = Array.array (m, [])
          val () =
            let
              fun buildL i =
                if i >= m then ()
                else
                  let
                    val origR = Vector.sub (rowPerm, i)
                    val multsRev = Array.sub (lEntries, origR)
                    (* multsRev has step indices k in descending order, all < i *)
                    val rowList = List.rev ((i, oneV) :: multsRev)
                  in
                    Array.update (lRowsArr, i, rowList);
                    buildL (i + 1)
                  end
            in
              buildL 0
            end
          val lMat = rowsArrayToCsr (dt, m, m, lRowsArr)

          (* Build U (m x n CSR, upper trapezoidal) *)
          val uRowsArr = Array.array (m, [])
          val () =
            let
              fun buildU k =
                if k >= rRank then ()
                else
                  let
                    val origEntries = Array.sub (uPivotRows, k)
                    val mapped = List.map (fn (c, v) => (Vector.sub (invColPerm, c), v)) origEntries
                  in
                    Array.update (uRowsArr, k, sortColPairsAsc mapped);
                    buildU (k + 1)
                  end
            in
              buildU 0
            end
          val uMat = rowsArrayToCsr (dt, m, n, uRowsArr)
          val pSign = permSign rowPerm * permSign colPerm
        in
          {rowPerm = rowPerm, colPerm = colPerm, l = lMat, u = uMat, pivSign = pSign, rank = rRank}
        end
    end

  (* Sparse forward substitution L z = bp (L unit lower-triangular m x m CSR). *)
  fun forwardSubstL (fOps : 'a D.field_ops, lMat : 'a M.t, bp : 'a array, m : int) : 'a array =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val rp = M.rowPtr lMat
      val ci = M.colIdx lMat
      val vals = M.values lMat
      val z = Array.array (m, zeroV)
      fun rowLoop i =
        if i >= m then ()
        else
          let
            val lo = Vector.sub (rp, i)
            val hi = Vector.sub (rp, i + 1)
            fun dotLoop (k, acc) =
              if k >= hi then acc
              else
                let val c = Vector.sub (ci, k)
                in
                  if c < i then
                    dotLoop (k + 1, subF (acc, mulF (Vector.sub (vals, k), Array.sub (z, c))))
                  else
                    dotLoop (k + 1, acc)
                end
          in
            Array.update (z, i, dotLoop (lo, Array.sub (bp, i)));
            rowLoop (i + 1)
          end
      val () = rowLoop 0
    in
      z
    end

  (* Sparse back substitution on upper-trapezoidal U[0..r-1, 0..n-1] for w[0..r-1]
     given free variables already filled in w[r..n-1]. *)
  fun backSubstU (fOps : 'a D.field_ops, uMat : 'a M.t, z : 'a array,
                  w : 'a array, rRank : int) : unit =
    let
      val rOps = #ring fOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val divF = #div fOps
      val rp = M.rowPtr uMat
      val ci = M.colIdx uMat
      val vals = M.values uMat
      fun rowLoop i =
        if i < 0 then ()
        else
          let
            val lo = Vector.sub (rp, i)
            val hi = Vector.sub (rp, i + 1)
            fun sumOff (k, diagOpt, acc) =
              if k >= hi then (diagOpt, acc)
              else
                let
                  val c = Vector.sub (ci, k)
                  val v = Vector.sub (vals, k)
                in
                  if c = i then sumOff (k + 1, SOME v, acc)
                  else if c > i then sumOff (k + 1, diagOpt, subF (acc, mulF (v, Array.sub (w, c))))
                  else sumOff (k + 1, diagOpt, acc)
                end
            val (diagOpt, rhsAcc) = sumOff (lo, NONE, Array.sub (z, i))
            val diagV =
              case diagOpt of
                SOME dv => dv
              | NONE => E.fail E.SingularMatrix "zero diagonal pivot in sparse U"
          in
            Array.update (w, i, divF (rhsAcc, diagV));
            rowLoop (i - 1)
          end
    in
      rowLoop (rRank - 1)
    end

  fun solveLuCol (fOps : 'a D.field_ops, lu : 'a lu_result, bCol : 'a vector, n : int) : 'a vector =
    let
      val zeroV = #zero (#ring fOps)
      val rp = #rowPerm lu
      val cp = #colPerm lu
      val bp = Array.tabulate (n, fn i => Vector.sub (bCol, Vector.sub (rp, i)))
      val z = forwardSubstL (fOps, #l lu, bp, n)
      val w = Array.array (n, zeroV)
      val () = backSubstU (fOps, #u lu, z, w, n)
      val x = Array.array (n, zeroV)
      fun unperm j =
        if j >= n then ()
        else (Array.update (x, Vector.sub (cp, j), Array.sub (w, j)); unperm (j + 1))
      val () = unperm 0
    in
      Array.vector x
    end

  fun solve (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val dtA = M.dtype a
      val dtB = T.dtype b
      val () = checkCompatibleDtype ("solve", dtA, dtB)
      val fOpsA = requireExactField ("solve", dtA)
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail E.NotSquare
            ("solve: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
        else ()
    in
      case T.shape b of
        [mb] =>
          if mb <> n then
            E.fail E.DimensionMismatch
              ("solve: vector length " ^ Int.toString mb ^ " <> matrix dim " ^ Int.toString n)
          else if n = 0 then
            T.zeros dtB [0]
          else
            let
              val lu = markowitzLu a
              val () =
                if #rank lu < n then
                  E.fail E.SingularMatrix
                    ("solve: matrix is singular (rank " ^ Int.toString (#rank lu)
                     ^ " < " ^ Int.toString n ^ ")")
                else ()
              val bVec = T.toVector b
              val xVec = solveLuCol (fOpsA, lu, bVec, n)
            in
              T.fromVector dtB ([n], xVec)
            end
      | [mb, k] =>
          if mb <> n then
            E.fail E.DimensionMismatch
              ("solve: rhs rows " ^ Int.toString mb ^ " <> matrix dim " ^ Int.toString n)
          else if n = 0 orelse k = 0 then
            T.zeros dtB [n, k]
          else
            let
              val lu = markowitzLu a
              val () =
                if #rank lu < n then
                  E.fail E.SingularMatrix
                    ("solve: matrix is singular (rank " ^ Int.toString (#rank lu)
                     ^ " < " ^ Int.toString n ^ ")")
                else ()
              val bMat = T.toVector b
              val xCols =
                Vector.tabulate (k, fn c =>
                  let
                    val bCol = Vector.tabulate (n, fn r => Vector.sub (bMat, r * k + c))
                  in
                    solveLuCol (fOpsA, lu, bCol, n)
                  end)
              val xFlat = Vector.tabulate (n * k, fn idx =>
                let
                  val r = idx div k
                  val c = idx mod k
                in
                  Vector.sub (Vector.sub (xCols, c), r)
                end)
            in
              T.fromVector dtB ([n, k], xFlat)
            end
      | _ =>
          E.fail E.DimensionMismatch
            ("solve: expected rank-1 or rank-2 right-hand side, got rank "
             ^ Int.toString (T.rank b))
    end

  fun extractNullBasisFromLu (dt : 'a D.dtype, fOps : 'a D.field_ops, lu : 'a lu_result, n : int)
      : 'a T.t list =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val rRank = #rank lu
      val cp = #colPerm lu
      val zZero = Array.array (n, zeroV)
      fun buildFree (f, accRev) =
        if f >= n then List.rev accRev
        else
          let
            val w = Array.array (n, zeroV)
            val () = Array.update (w, f, oneV)
            val () = backSubstU (fOps, #u lu, zZero, w, rRank)
            val v = Array.array (n, zeroV)
            fun unperm j =
              if j >= n then ()
              else (Array.update (v, Vector.sub (cp, j), Array.sub (w, j)); unperm (j + 1))
            val () = unperm 0
          in
            buildFree (f + 1, T.fromVector dt ([n], Array.vector v) :: accRev)
          end
    in
      buildFree (rRank, [])
    end

  fun solveAll (a : 'a M.t, b : 'a T.t)
      : {particular : 'a T.t, nullBasis : 'a T.t list} option =
    let
      val dtA = M.dtype a
      val dtB = T.dtype b
      val () = checkCompatibleDtype ("solveAll", dtA, dtB)
      val fOps = requireExactField ("solveAll", dtA)
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val isZero = #isZero fOps
      val m = M.rows a
      val n = M.cols a
      val () =
        case T.shape b of
          [mb] =>
            if mb <> m then
              E.fail E.DimensionMismatch
                ("solveAll: vector length " ^ Int.toString mb ^ " <> rows " ^ Int.toString m)
            else ()
        | _ =>
            E.fail E.DimensionMismatch
              ("solveAll: expected 1-D vector of length " ^ Int.toString m)
      val bVec = T.toVector b
      val lu = markowitzLu a
      val rRank = #rank lu
      val rp = #rowPerm lu
      val cp = #colPerm lu
      val bp = Array.tabulate (m, fn i => Vector.sub (bVec, Vector.sub (rp, i)))
      val z = forwardSubstL (fOps, #l lu, bp, m)
      fun checkConsistent i =
        if i >= m then true
        else if isZero (Array.sub (z, i)) then checkConsistent (i + 1)
        else false
    in
      if not (checkConsistent rRank) then NONE
      else
        let
          val w = Array.array (n, zeroV)
          val () = backSubstU (fOps, #u lu, z, w, rRank)
          val pArr = Array.array (n, zeroV)
          fun unperm j =
            if j >= n then ()
            else (Array.update (pArr, Vector.sub (cp, j), Array.sub (w, j)); unperm (j + 1))
          val () = unperm 0
          val partB = T.fromVector dtB ([n], Array.vector pArr)
          val nullA = extractNullBasisFromLu (dtA, fOps, lu, n)
          val nullB =
            if sameId (D.id dtA, D.id dtB) then nullA
            else List.map (fn t => T.fromVector dtB ([n], T.toVector t)) nullA
        in
          SOME {particular = partB, nullBasis = nullB}
        end
    end

  fun rank (a : 'a M.t) : int =
    let
      val dt = M.dtype a
      val _ = requireExactField ("rank", dt)
    in
      if M.rows a = 0 orelse M.cols a = 0 then 0
      else #rank (markowitzLu a)
    end

  fun nullspace (a : 'a M.t) : 'a T.t list =
    let
      val dt = M.dtype a
      val fOps = requireExactField ("nullspace", dt)
      val m = M.rows a
      val n = M.cols a
    in
      if n = 0 then []
      else if m = 0 then
        let
          val rOps = #ring fOps
          val zeroV = #zero rOps
          val oneV = #one rOps
        in
          List.tabulate (n, fn j =>
            T.fromVector dt ([n], Vector.tabulate (n, fn k => if k = j then oneV else zeroV)))
        end
      else
        extractNullBasisFromLu (dt, fOps, markowitzLu a, n)
    end

  fun det (a : 'a M.t) : 'a =
    let
      val dt = M.dtype a
      val fOps = requireExactField ("det", dt)
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail E.NotSquare
            ("det: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
        else ()
    in
      if n = 0 then oneV
      else
        let
          val lu = markowitzLu a
        in
          if #rank lu < n then zeroV
          else
            let
              val uMat = #u lu
              val rp = M.rowPtr uMat
              val ci = M.colIdx uMat
              val vals = M.values uMat
              fun diagAt i =
                let
                  val lo = Vector.sub (rp, i)
                  val hi = Vector.sub (rp, i + 1)
                  fun loop k =
                    if k >= hi then zeroV
                    else if Vector.sub (ci, k) = i then Vector.sub (vals, k)
                    else loop (k + 1)
                in
                  loop lo
                end
              fun prodLoop (i, acc) =
                if i >= n then acc
                else prodLoop (i + 1, #mul rOps (acc, diagAt i))
              val rawDet = prodLoop (0, oneV)
            in
              if #pivSign lu < 0 then #neg rOps rawDet else rawDet
            end
        end
    end

  (* ---- Structured Gaussian Elimination ---- *)

  fun structuredGe (a : 'a M.t) : {reduced : 'a M.t, elimOrder : int vector} =
    let
      val dt = M.dtype a
      val fOps = requireExactField ("structuredGe", dt)
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val divF = #div fOps
      val isZero = #isZero fOps
      val maxFill = #maxFactorNnz E.defaultLimits
      val (m, n, rows, initNnz) = extractCleanCsr (dt, fOps, a)
    in
      if m = 0 orelse n = 0 then
        {reduced = M.empty dt (m, n), elimOrder = Vector.fromList []}
      else
        let
          val rowElim = Array.array (m, false)
          val colElim = Array.array (n, false)
          val rowDeg = Array.tabulate (m, fn r => List.length (Array.sub (rows, r)))
          val colDeg = Array.array (n, 0)
          val colRows = Array.array (n, [])
          val () =
            let
              fun initR r =
                if r >= m then ()
                else
                  (List.app (fn (c, _) =>
                     (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                      Array.update (colRows, c, r :: Array.sub (colRows, c))))
                     (Array.sub (rows, r));
                   initR (r + 1))
            in
              initR 0
            end

          val deg1Rows : int list ref = ref []
          val deg1Cols : int list ref = ref []
          val deg2Rows : int list ref = ref []
          val () =
            let
              fun rLoop r =
                if r >= m then ()
                else
                  (case Array.sub (rowDeg, r) of
                     1 => deg1Rows := r :: !deg1Rows
                   | 2 => deg2Rows := r :: !deg2Rows
                   | _ => ();
                   rLoop (r + 1))
              fun cLoop c =
                if c >= n then ()
                else
                  (if Array.sub (colDeg, c) = 1 then deg1Cols := c :: !deg1Cols else ();
                   cLoop (c + 1))
            in
              rLoop 0;
              cLoop 0
            end

          val scanStamp = Array.array (m, 0)
          val stampCounter = ref 0
          val activeNnz = ref initNnz
          val elimRev : int list ref = ref []

          fun listRowActiveCol (c : int) : int list =
            let
              val st = !stampCounter + 1
              val () = stampCounter := st
              val raw = Array.sub (colRows, c)
              fun loop ([], acc) = acc
                | loop (r :: rs, acc) =
                    if Array.sub (rowElim, r) orelse Array.sub (scanStamp, r) = st then
                      loop (rs, acc)
                    else
                      let
                        fun hasC [] = false
                          | hasC ((cc, _) :: rest) =
                              if cc = c then true else if cc > c then false else hasC rest
                      in
                        if hasC (Array.sub (rows, r)) then
                          (Array.update (scanStamp, r, st); loop (rs, r :: acc))
                        else
                          loop (rs, acc)
                      end
              val clean = loop (raw, [])
            in
              if List.length raw > 2 * Array.sub (colDeg, c) + 8 then
                Array.update (colRows, c, clean)
              else ();
              clean
            end

          fun popLightPivot () : (int * int * 'a) option =
            let
              fun popR1 () =
                case !deg1Rows of
                  [] => NONE
                | r :: rs =>
                    (deg1Rows := rs;
                     if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> 1 then popR1 ()
                     else
                       case Array.sub (rows, r) of
                         [(c, v)] => SOME (r, c, v)
                       | _ => popR1 ())
              fun popC1 () =
                case !deg1Cols of
                  [] => NONE
                | c :: cs =>
                    (deg1Cols := cs;
                     if Array.sub (colElim, c) orelse Array.sub (colDeg, c) <> 1 then popC1 ()
                     else
                       case listRowActiveCol c of
                         [r] =>
                           let
                             fun fnd [] = NONE
                               | fnd ((cc, vv) :: xs) = if cc = c then SOME (r, c, vv) else fnd xs
                           in
                             fnd (Array.sub (rows, r))
                           end
                       | _ => popC1 ())
              fun popR2 () =
                case !deg2Rows of
                  [] => NONE
                | r :: rs =>
                    (deg2Rows := rs;
                     if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> 2 then popR2 ()
                     else
                       case Array.sub (rows, r) of
                         [(c1, v1), (c2, v2)] =>
                           let
                             val cd1 = Array.sub (colDeg, c1)
                             val cd2 = Array.sub (colDeg, c2)
                           in
                             (* Only accept degree-2 row when Markowitz cost <= 1 *)
                             if cd1 <= 2 andalso cd1 <= cd2 then SOME (r, c1, v1)
                             else if cd2 <= 2 then SOME (r, c2, v2)
                             else popR2 ()
                           end
                       | _ => popR2 ())
            in
              case popR1 () of
                SOME p => SOME p
              | NONE =>
                  (case popC1 () of
                     SOME p => SOME p
                   | NONE => popR2 ())
            end

          fun mergeRow (rRow, pivRow, pivCol, mult) =
            let
              fun loop (xs, ys, accRev, dNnz, added, removed) =
                case (xs, ys) of
                  ([], []) => (List.rev accRev, dNnz, added, removed)
                | ((cx, vx) :: xs', []) =>
                    if cx = pivCol then loop (xs', [], accRev, dNnz - 1, added, cx :: removed)
                    else loop (xs', [], (cx, vx) :: accRev, dNnz, added, removed)
                | ([], (cy, vy) :: ys') =>
                    if cy = pivCol then loop ([], ys', accRev, dNnz, added, removed)
                    else
                      let val vNew = subF (zeroV, mulF (mult, vy))
                      in
                        if isZero vNew then loop ([], ys', accRev, dNnz, added, removed)
                        else loop ([], ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                      end
                | ((cx, vx) :: xs', (cy, vy) :: ys') =>
                    if cx < cy then
                      if cx = pivCol then loop (xs', ys, accRev, dNnz - 1, added, cx :: removed)
                      else loop (xs', ys, (cx, vx) :: accRev, dNnz, added, removed)
                    else if cy < cx then
                      if cy = pivCol then loop (xs, ys', accRev, dNnz, added, removed)
                      else
                        let val vNew = subF (zeroV, mulF (mult, vy))
                        in
                          if isZero vNew then loop (xs, ys', accRev, dNnz, added, removed)
                          else loop (xs, ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                        end
                    else
                      if cx = pivCol then loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                      else
                        let val vNew = subF (vx, mulF (mult, vy))
                        in
                          if isZero vNew then loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                          else loop (xs', ys', (cx, vNew) :: accRev, dNnz, added, removed)
                        end
            in
              loop (rRow, pivRow, [], 0, [], [])
            end

          fun sgeLoop () =
            case popLightPivot () of
              NONE => ()
            | SOME (pivRow, pivCol, pivVal) =>
                let
                  val pivRowList = Array.sub (rows, pivRow)
                  val () = activeNnz := !activeNnz - List.length pivRowList
                  val () = Array.update (rowElim, pivRow, true)
                  val () = Array.update (colElim, pivCol, true)
                  val () = Array.update (rowDeg, pivRow, 0)
                  val () = Array.update (rows, pivRow, [])
                  val () = elimRev := pivRow :: !elimRev
                  val () = List.app (fn (c, _) =>
                    let val cd' = Array.sub (colDeg, c) - 1
                    in
                      Array.update (colDeg, c, cd');
                      if cd' = 1 andalso not (Array.sub (colElim, c)) then
                        deg1Cols := c :: !deg1Cols
                      else ()
                    end) pivRowList
                  val targets = listRowActiveCol pivCol
                  fun findColVal ([], _) = NONE
                    | findColVal ((cc, vv) :: rest, targetC) =
                        if cc = targetC then SOME vv
                        else if cc > targetC then NONE
                        else findColVal (rest, targetC)
                  fun upd r =
                    if Array.sub (rowElim, r) then ()
                    else
                      case findColVal (Array.sub (rows, r), pivCol) of
                        NONE => ()
                      | SOME ev =>
                          let
                            val mult = divF (ev, pivVal)
                            val (newR, dNnz, added, removed) =
                              mergeRow (Array.sub (rows, r), pivRowList, pivCol, mult)
                            val () = activeNnz := !activeNnz + dNnz
                            val () =
                              if !activeNnz > maxFill then
                                E.fail E.FillLimitExceeded
                                  ("structuredGe fill-in exceeded maxFactorNnz "
                                   ^ Int.toString maxFill)
                              else ()
                            val () = Array.update (rows, r, newR)
                            val nd = List.length newR
                            val () = Array.update (rowDeg, r, nd)
                            val () =
                              case nd of
                                1 => deg1Rows := r :: !deg1Rows
                              | 2 => deg2Rows := r :: !deg2Rows
                              | _ => ()
                            val () = List.app (fn c =>
                              (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                               Array.update (colRows, c, r :: Array.sub (colRows, c)))) added
                            val () = List.app (fn c =>
                              if c = pivCol then ()
                              else
                                let val cd' = Array.sub (colDeg, c) - 1
                                in
                                  Array.update (colDeg, c, cd');
                                  if cd' = 1 andalso not (Array.sub (colElim, c)) then
                                    deg1Cols := c :: !deg1Cols
                                  else ()
                                end) removed
                          in
                            ()
                          end
                  val () = List.app upd targets
                in
                  sgeLoop ()
                end

          val () = sgeLoop ()

          val kElim = List.length (!elimRev)
          val mRem = m - kElim
          val nRem = n - kElim
          val colMap = Array.array (n, ~1)
          val () =
            let
              fun assignC (c, idx) =
                if c >= n then ()
                else if Array.sub (colElim, c) then assignC (c + 1, idx)
                else (Array.update (colMap, c, idx); assignC (c + 1, idx + 1))
            in
              assignC (0, 0)
            end
          val redRows = Array.array (mRem, [])
          val () =
            let
              fun assignR (r, rr) =
                if r >= m then ()
                else if Array.sub (rowElim, r) then assignR (r + 1, rr)
                else
                  let
                    val mapped =
                      List.mapPartial (fn (c, v) =>
                        let val c' = Array.sub (colMap, c)
                        in if c' >= 0 then SOME (c', v) else NONE end)
                        (Array.sub (rows, r))
                  in
                    Array.update (redRows, rr, mapped);
                    assignR (r + 1, rr + 1)
                  end
            in
              assignR (0, 0)
            end
        in
          {
            reduced = rowsArrayToCsr (dt, mRem, nRem, redRows),
            elimOrder = Vector.fromList (List.rev (!elimRev))
          }
        end
    end

  (* ---- Dense / Sparse Vector Utilities over Field ---- *)

  fun matVecArr (fOps : 'a D.field_ops, m : int, rows : (int * 'a) list array, x : 'a array)
      : 'a array =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val addF = #add rOps
      val mulF = #mul rOps
      val y = Array.array (m, zeroV)
      fun loop i =
        if i >= m then ()
        else
          let
            fun dot ([], acc) = acc
              | dot ((c, v) :: rest, acc) =
                  dot (rest, addF (acc, mulF (v, Array.sub (x, c))))
          in
            Array.update (y, i, dot (Array.sub (rows, i), zeroV));
            loop (i + 1)
          end
      val () = loop 0
    in
      y
    end

  fun dotArr (fOps : 'a D.field_ops, n : int, u : 'a array, v : 'a array) : 'a =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val addF = #add rOps
      val mulF = #mul rOps
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, addF (acc, mulF (Array.sub (u, i), Array.sub (v, i))))
    in
      loop (0, zeroV)
    end

  fun isAllZeroArr (fOps : 'a D.field_ops, arr : 'a array) : bool =
    let
      val isZero = #isZero fOps
      val n = Array.length arr
      fun loop i =
        if i >= n then true
        else if isZero (Array.sub (arr, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun arrEqual (fOps : 'a D.field_ops, a : 'a array, b : 'a array) : bool =
    let
      val eq = #eq (#ring fOps)
      val n = Array.length a
      fun loop i =
        if i >= n then true
        else if eq (Array.sub (a, i), Array.sub (b, i)) then loop (i + 1)
        else false
    in
      Array.length b = n andalso loop 0
    end

  (* Incremental row-echelon reducer to maintain linearly independent nullspace vectors. *)
  fun tryAddEchelon (fOps : 'a D.field_ops, n : int,
                     pivots : (int * 'a array) list ref, v : 'a array) : bool =
    let
      val rOps = #ring fOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val divF = #div fOps
      val isZero = #isZero fOps
      val cur = Array.tabulate (n, fn i => Array.sub (v, i))
      fun reduce [] = ()
        | reduce ((pc, pRow) :: rest) =
            let
              val c = Array.sub (cur, pc)
            in
              if isZero c then reduce rest
              else
                let
                  val factor = divF (c, Array.sub (pRow, pc))
                  fun elim i =
                    if i >= n then ()
                    else
                      (Array.update (cur, i, subF (Array.sub (cur, i), mulF (factor, Array.sub (pRow, i))));
                       elim (i + 1))
                in
                  elim pc;
                  reduce rest
                end
            end
      val () = reduce (!pivots)
      fun firstNonZero i =
        if i >= n then NONE
        else if isZero (Array.sub (cur, i)) then firstNonZero (i + 1)
        else SOME i
      fun insertSorted (e as (pc, _), []) = [e]
        | insertSorted (e as (pc, _), (h as (hpc, _)) :: t) =
            if pc < hpc then e :: h :: t else h :: insertSorted (e, t)
    in
      case firstNonZero 0 of
        NONE => false
      | SOME pc =>
          (pivots := insertSorted ((pc, cur), !pivots); true)
    end

  (* ---- Berlekamp-Massey & Polynomial Arithmetic over Field ---- *)

  (* Returns minimal annihilating polynomial P(x) = sum_{j=0}^L p_j x^j (monic, P[L] = 1). *)
  fun berlekampMassey (fOps : 'a D.field_ops, s : 'a vector) : 'a vector =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val addF = #add rOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val divF = #div fOps
      val isZero = #isZero fOps
      val nSeq = Vector.length s
      val cArr = Array.array (nSeq + 1, zeroV)
      val bArr = Array.array (nSeq + 1, zeroV)
      val () = Array.update (cArr, 0, oneV)
      val () = Array.update (bArr, 0, oneV)
      val cDeg = ref 0
      val bDeg = ref 0
      val lLen = ref 0
      val mStep = ref 1
      val bScale = ref oneV
      fun step k =
        if k >= nSeq then ()
        else
          let
            fun discLoop (i, acc) =
              if i > !lLen then acc
              else discLoop (i + 1, addF (acc, mulF (Array.sub (cArr, i), Vector.sub (s, k - i))))
            val d = discLoop (0, zeroV)
          in
            if isZero d then
              (mStep := !mStep + 1; step (k + 1))
            else
              let
                val coeff = divF (d, !bScale)
                val tCopy = Array.tabulate (!cDeg + 1, fn i => Array.sub (cArr, i))
                val tDeg = !cDeg
                val newCDeg = Int.max (!cDeg, !bDeg + !mStep)
                fun updC i =
                  if i > !bDeg then ()
                  else
                    let
                      val idx = i + !mStep
                      val cur = Array.sub (cArr, idx)
                      val bv = Array.sub (bArr, i)
                    in
                      Array.update (cArr, idx, subF (cur, mulF (coeff, bv)));
                      updC (i + 1)
                    end
                val () = updC 0
                val () = cDeg := newCDeg
              in
                if 2 * !lLen <= k then
                  (lLen := k + 1 - !lLen;
                   let
                     fun cpB i =
                       if i > tDeg then ()
                       else (Array.update (bArr, i, Array.sub (tCopy, i)); cpB (i + 1))
                     fun clrB i =
                       if i > !bDeg then ()
                       else (Array.update (bArr, i, zeroV); clrB (i + 1))
                   in
                     clrB (tDeg + 1);
                     cpB 0;
                     bDeg := tDeg
                   end;
                   bScale := d;
                   mStep := 1)
                else
                  mStep := !mStep + 1;
                step (k + 1)
              end
          end
      val () = step 0
      val l = !lLen
    in
      Vector.tabulate (l + 1, fn j => Array.sub (cArr, l - j))
    end

  fun polyTrim (fOps : 'a D.field_ops, p : 'a vector) : 'a vector =
    let
      val isZero = #isZero fOps
      fun lastNz i =
        if i < 0 then ~1
        else if isZero (Vector.sub (p, i)) then lastNz (i - 1)
        else i
      val hi = lastNz (Vector.length p - 1)
    in
      if hi < 0 then Vector.fromList [#zero (#ring fOps)]
      else Vector.tabulate (hi + 1, fn i => Vector.sub (p, i))
    end

  fun polyMonic (fOps : 'a D.field_ops, p0 : 'a vector) : 'a vector =
    let
      val p = polyTrim (fOps, p0)
      val d = Vector.length p - 1
      val lc = Vector.sub (p, d)
    in
      if #isZero fOps lc then p
      else Vector.tabulate (d + 1, fn i => #div fOps (Vector.sub (p, i), lc))
    end

  fun polyMul (fOps : 'a D.field_ops, a0 : 'a vector, b0 : 'a vector) : 'a vector =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val addF = #add rOps
      val mulF = #mul rOps
      val a = polyTrim (fOps, a0)
      val b = polyTrim (fOps, b0)
      val na = Vector.length a
      val nb = Vector.length b
      val out = Array.array (na + nb - 1, zeroV)
      fun loopI i =
        if i >= na then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun loopJ j =
              if j >= nb then ()
              else
                (Array.update (out, i + j, addF (Array.sub (out, i + j), mulF (ai, Vector.sub (b, j))));
                 loopJ (j + 1))
          in
            loopJ 0;
            loopI (i + 1)
          end
      val () = loopI 0
    in
      polyTrim (fOps, Array.vector out)
    end

  fun polyDivMod (fOps : 'a D.field_ops, a0 : 'a vector, b0 : 'a vector) : 'a vector * 'a vector =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val divF = #div fOps
      val isZero = #isZero fOps
      val a = polyTrim (fOps, a0)
      val b = polyTrim (fOps, b0)
      val da = Vector.length a - 1
      val db = Vector.length b - 1
    in
      if db = 0 andalso isZero (Vector.sub (b, 0)) then
        E.fail E.SingularMatrix "polynomial division by zero"
      else if da < db then
        (Vector.fromList [zeroV], a)
      else
        let
          val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
          val quot = Array.array (da - db + 1, zeroV)
          val lcB = Vector.sub (b, db)
          fun loop i =
            if i < db then ()
            else
              let
                val c = Array.sub (rem, i)
              in
                if isZero c then loop (i - 1)
                else
                  let
                    val q = divF (c, lcB)
                    val shift = i - db
                    val () = Array.update (quot, shift, q)
                    fun subLoop j =
                      if j > db then ()
                      else
                        (Array.update (rem, shift + j, subF (Array.sub (rem, shift + j), mulF (q, Vector.sub (b, j))));
                         subLoop (j + 1))
                  in
                    subLoop 0;
                    loop (i - 1)
                  end
              end
          val () = loop da
        in
          (polyTrim (fOps, Array.vector quot), polyTrim (fOps, Array.vector rem))
        end
    end

  fun polyGcd (fOps : 'a D.field_ops, a0 : 'a vector, b0 : 'a vector) : 'a vector =
    let
      val isZero = #isZero fOps
      fun loop (x, y) =
        let
          val yt = polyTrim (fOps, y)
        in
          if Vector.length yt = 1 andalso isZero (Vector.sub (yt, 0)) then
            polyMonic (fOps, x)
          else
            let val (_, rem) = polyDivMod (fOps, x, yt)
            in loop (yt, rem) end
        end
    in
      loop (polyTrim (fOps, a0), polyTrim (fOps, b0))
    end

  fun polyLcm (fOps : 'a D.field_ops, a0 : 'a vector, b0 : 'a vector) : 'a vector =
    let
      val a = polyTrim (fOps, a0)
      val b = polyTrim (fOps, b0)
      val isZero = #isZero fOps
    in
      if (Vector.length a = 1 andalso isZero (Vector.sub (a, 0)))
         orelse (Vector.length b = 1 andalso isZero (Vector.sub (b, 0))) then
        Vector.fromList [#zero (#ring fOps)]
      else
        let
          val g = polyGcd (fOps, a, b)
          val (q, _) = polyDivMod (fOps, a, g)
        in
          polyMonic (fOps, polyMul (fOps, q, b))
        end
    end

  (* ---- Scalar Wiedemann Linear Solver ---- *)

  fun wiedemannSolve {seed : Word64.word} (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val dtA = M.dtype a
      val dtB = T.dtype b
      val () = checkCompatibleDtype ("wiedemannSolve", dtA, dtB)
      val fOps = requireExactField ("wiedemannSolve", dtA)
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val addF = #add rOps
      val mulF = #mul rOps
      val negF = #neg rOps
      val divF = #div fOps
      val isZero = #isZero fOps
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail E.NotSquare
            ("wiedemannSolve: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
        else ()
      val (nColsB, bColsVec) =
        case T.shape b of
          [mb] =>
            if mb <> n then
              E.fail E.DimensionMismatch
                ("wiedemannSolve: vector length " ^ Int.toString mb ^ " <> " ^ Int.toString n)
            else
              (1, Vector.fromList [T.toVector b])
        | [mb, k] =>
            if mb <> n then
              E.fail E.DimensionMismatch
                ("wiedemannSolve: rhs rows " ^ Int.toString mb ^ " <> " ^ Int.toString n)
            else
              let
                val bFlat = T.toVector b
              in
                (k, Vector.tabulate (k, fn c =>
                  Vector.tabulate (n, fn r => Vector.sub (bFlat, r * k + c))))
              end
        | _ =>
            E.fail E.DimensionMismatch
              ("wiedemannSolve: expected rank-1 or rank-2 right-hand side, got rank "
               ^ Int.toString (T.rank b))
    in
      if n = 0 orelse nColsB = 0 then
        T.zeros dtB (T.shape b)
      else
        let
          val (_, _, rows, _) = extractCleanCsr (dtA, fOps, a)
          val seqLen = 2 * n + 2
          val numProj = if isGf2Dtype dtA then 6 else 3

          fun solveSingle (rhsVec : 'a vector, st0 : Word64.word) : 'a vector * Word64.word =
            let
              val rhsArr = Array.tabulate (n, fn i => Vector.sub (rhsVec, i))
            in
              if isAllZeroArr (fOps, rhsArr) then
                (* Still ensure A is nonsingular via rank/det check *)
                let
                  val lu = markowitzLu a
                in
                  if #rank lu < n then
                    E.fail E.SingularMatrix "wiedemannSolve: matrix is singular"
                  else
                    (Vector.tabulate (n, fn _ => zeroV), st0)
                end
              else
                let
                  fun tryRound (roundIdx, st) =
                    if roundIdx >= 4 then
                      (* Final exact fallback check: distinguishes unlucky small-field from singular *)
                      let
                        val lu = markowitzLu a
                      in
                        if #rank lu < n then
                          E.fail E.SingularMatrix "wiedemannSolve: matrix is singular"
                        else
                          (solveLuCol (fOps, lu, rhsVec, n), st)
                      end
                    else
                      let
                        (* Diagonal column scaling D on rounds > 0 when field allows non-1 *)
                        val (diagScale, st1) =
                          if roundIdx = 0 orelse isGf2Dtype dtA then
                            (Array.array (n, #one rOps), st)
                          else
                            randomFieldVec (dtA, fOps, n, true, st)
                        fun applyScaledOp v =
                          if roundIdx = 0 orelse isGf2Dtype dtA then
                            matVecArr (fOps, n, rows, v)
                          else
                            let
                              val dv = Array.tabulate (n, fn i => mulF (Array.sub (diagScale, i), Array.sub (v, i)))
                            in
                              matVecArr (fOps, n, rows, dv)
                            end
                        (* Generate numProj random projections u_0 .. u_{P-1} *)
                        fun mkProjs (p, stCur, accRev) =
                          if p >= numProj then (List.rev accRev, stCur)
                          else
                            let val (u, st') = randomFieldVec (dtA, fOps, n, false, stCur)
                            in mkProjs (p + 1, st', u :: accRev) end
                        val (projs, st2) = mkProjs (0, st1, [])
                        val seqArrs = List.map (fn _ => Array.array (seqLen, zeroV)) projs
                        fun krylovLoop (k, w) =
                          if k >= seqLen then ()
                          else
                            let
                              fun recProj ([], []) = ()
                                | recProj (u :: us, sArr :: sArrs) =
                                    (Array.update (sArr, k, dotArr (fOps, n, u, w));
                                     recProj (us, sArrs))
                                | recProj _ = ()
                              val () = recProj (projs, seqArrs)
                            in
                              if k + 1 < seqLen then
                                krylovLoop (k + 1, applyScaledOp w)
                              else ()
                            end
                        val () = krylovLoop (0, rhsArr)
                        val polys = List.map (fn sArr => berlekampMassey (fOps, Array.vector sArr)) seqArrs
                        val minP =
                          case polys of
                            [] => Vector.fromList [#one rOps]
                          | p0 :: ps => List.foldl (fn (p, acc) => polyLcm (fOps, acc, p)) p0 ps
                        val deg = Vector.length minP - 1
                        val p0 = Vector.sub (minP, 0)
                      in
                        if deg <= 0 orelse isZero p0 then
                          tryRound (roundIdx + 1, st2)
                        else
                          let
                            (* Horner evaluation: y = sum_{j=1}^deg P[j] * M^{j-1} * rhs *)
                            val y = Array.tabulate (n, fn i => mulF (Vector.sub (minP, deg), Array.sub (rhsArr, i)))
                            fun horner j =
                              if j < 1 then ()
                              else
                                let
                                  val my = applyScaledOp y
                                  val pj = Vector.sub (minP, j)
                                  fun addScaled i =
                                    if i >= n then ()
                                    else
                                      (Array.update (y, i, addF (Array.sub (my, i), mulF (pj, Array.sub (rhsArr, i))));
                                       addScaled (i + 1))
                                in
                                  addScaled 0;
                                  horner (j - 1)
                                end
                            val () = horner (deg - 1)
                            val invNegP0 = divF (negF (#one rOps), p0)
                            val xCand = Array.tabulate (n, fn i =>
                              let val yv = mulF (invNegP0, Array.sub (y, i))
                              in
                                if roundIdx = 0 orelse isGf2Dtype dtA then yv
                                else mulF (Array.sub (diagScale, i), yv)
                              end)
                            val checkB = matVecArr (fOps, n, rows, xCand)
                          in
                            if arrEqual (fOps, checkB, rhsArr) then
                              (Array.vector xCand, st2)
                            else
                              tryRound (roundIdx + 1, st2)
                          end
                      end
                in
                  tryRound (0, seed)
                end
            end
        in
          case T.shape b of
            [_] =>
              let
                val (xVec, _) = solveSingle (Vector.sub (bColsVec, 0), seed)
              in
                T.fromVector dtB ([n], xVec)
              end
          | [_, k] =>
              let
                fun loopCols (c, st, accRev) =
                  if c >= k then List.rev accRev
                  else
                    let val (xc, st') = solveSingle (Vector.sub (bColsVec, c), st)
                    in loopCols (c + 1, st', xc :: accRev) end
                val colsList = loopCols (0, seed, [])
                val colsVec = Vector.fromList colsList
                val xFlat = Vector.tabulate (n * k, fn idx =>
                  Vector.sub (Vector.sub (colsVec, idx mod k), idx div k))
              in
                T.fromVector dtB ([n, k], xFlat)
              end
          | _ => T.zeros dtB (T.shape b)
        end
    end

  (* Build square n x n operator for rectangular m x n matrices:
     if m = n -> A; if m < n -> pad zero rows; if m > n -> sparse random R * A. *)
  fun buildSquareNullOp (dt : 'a D.dtype, fOps : 'a D.field_ops,
                         m : int, n : int, rows : (int * 'a) list array, st0 : Word64.word)
      : ('a array -> 'a array) * Word64.word =
    if m <= n then
      (fn x =>
         let
           val yPart = matVecArr (fOps, m, rows, x)
         in
           if m = n then yPart
           else Array.tabulate (n, fn i => if i < m then Array.sub (yPart, i) else #zero (#ring fOps))
         end,
       st0)
    else
      let
        (* Sparse random n x m projection R with up to 5 nonzeros per row *)
        val rRows = Array.array (n, [])
        val kPerRow = Int.min (5, m)
        fun mkR (i, st) =
          if i >= n then st
          else
            let
              fun pickCols (c, stC, acc) =
                if c >= kPerRow then (acc, stC)
                else
                  let
                    val (w, st1) = splitMix64Next stC
                    val colIdx = Word64.toInt (Word64.mod (w, Word64.fromInt m))
                    val (v, st2) = randomFieldVal (dt, fOps, true, st1)
                  in
                    pickCols (c + 1, st2, (colIdx, v) :: acc)
                  end
              val (rList, st') = pickCols (0, st, [])
            in
              Array.update (rRows, i, rList);
              mkR (i + 1, st')
            end
        val stEnd = mkR (0, st0)
      in
        (fn x => matVecArr (fOps, n, rRows, matVecArr (fOps, m, rows, x)), stEnd)
      end

  (* ---- Generic Sigma-Basis (Beckermann-Labahn Matrix Berlekamp-Massey) ---- *)

  (* Given matrix sequence S_0, ..., S_{L-1} in K^{M x N} (stored as array of M*N arrays),
     computes minimal column polynomials F_{*, c}(z) of degree <= D such that
     sum_{j=0}^D S_{k - j} F_j = 0 for D <= k < L. Returns list of (deg, coeffArrays)
     where coeffArrays[j] has length N (vector in K^N) for j = 0 .. deg. *)
  fun matrixSigmaBasis (fOps : 'a D.field_ops, mDim : int, nDim : int,
                        seqMats : 'a array array) : (int * 'a array vector) list =
    let
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val addF = #add rOps
      val subF = #sub rOps
      val mulF = #mul rOps
      val divF = #div fOps
      val isZero = #isZero fOps
      val lLen = Array.length seqMats
      val totCols = mDim + nDim
      (* Each column j in 0..totCols-1 stores F_j(z) (N x deg) and R_j(z) (M x deg).
         Represent polynomial of length lLen+1 as array of vectors (arrays of length N / M). *)
      val fPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn deg =>
          let val arr = Array.array (nDim, zeroV)
          in if deg = 0 andalso j < nDim then Array.update (arr, j, oneV) else (); arr end))
      val rPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn deg =>
          let val arr = Array.array (mDim, zeroV)
          in if deg = 0 andalso j >= nDim then Array.update (arr, j - nDim, oneV) else (); arr end))
      val sdeg = Array.tabulate (totCols, fn j => if j < nDim then 0 else 1)
      val fDeg = Array.tabulate (totCols, fn j => if j < nDim then 0 else ~1)
      val rDeg = Array.tabulate (totCols, fn j => if j < nDim then ~1 else 0)
      val delta = Array.tabulate (totCols, fn _ => Array.array (mDim, zeroV))

      fun mulMatVec (mat : 'a array, vec : 'a array, acc : 'a array) : unit =
        let
          fun rLoop r =
            if r >= mDim then ()
            else
              let
                val base = r * nDim
                fun cLoop (c, s) =
                  if c >= nDim then s
                  else cLoop (c + 1, addF (s, mulF (Array.sub (mat, base + c), Array.sub (vec, c))))
              in
                Array.update (acc, r, cLoop (0, Array.sub (acc, r)));
                rLoop (r + 1)
              end
        in
          rLoop 0
        end

      fun stepSigma sigma =
        if sigma >= lLen then ()
        else
          let
            (* 1. Compute discrepancy delta[j] = sum_{t=0..min(fDeg[j], sigma)} S[sigma-t]*F_j[t] - R_j[sigma] *)
            fun compDelta j =
              if j >= totCols then ()
              else
                let
                  val dj = Array.sub (delta, j)
                  fun zeroD r =
                    if r >= mDim then () else (Array.update (dj, r, zeroV); zeroD (r + 1))
                  val () = zeroD 0
                  val dMax = Int.min (Array.sub (fDeg, j), sigma)
                  val fj = Array.sub (fPoly, j)
                  fun sumT t =
                    if t > dMax then ()
                    else (mulMatVec (Array.sub (seqMats, sigma - t), Array.sub (fj, t), dj);
                          sumT (t + 1))
                  val () = sumT 0
                  val () =
                    if sigma <= Array.sub (rDeg, j) then
                      let
                        val rjs = Array.sub (Array.sub (rPoly, j), sigma)
                        fun subR r =
                          if r >= mDim then ()
                          else (Array.update (dj, r, subF (Array.sub (dj, r), Array.sub (rjs, r)));
                                subR (r + 1))
                      in
                        subR 0
                      end
                    else ()
                in
                  compDelta (j + 1)
                end
            val () = compDelta 0

            (* 2. Row-by-row elimination of discrepancy *)
            fun elimRow r =
              if r >= mDim then ()
              else
                let
                  fun findPivot (j, bestOpt) =
                    if j >= totCols then bestOpt
                    else
                      let
                        val dj = Array.sub (delta, j)
                        val v = Array.sub (dj, r)
                      in
                        if isZero v then findPivot (j + 1, bestOpt)
                        else
                          let val sd = Array.sub (sdeg, j)
                          in
                            case bestOpt of
                              NONE => findPivot (j + 1, SOME (j, sd, v))
                            | SOME (_, bsd, _) =>
                                if sd < bsd then findPivot (j + 1, SOME (j, sd, v))
                                else findPivot (j + 1, bestOpt)
                          end
                      end
                in
                  case findPivot (0, NONE) of
                    NONE => elimRow (r + 1)
                  | SOME (jStar, _, pivV) =>
                      let
                        val fjStar = Array.sub (fPoly, jStar)
                        val rjStar = Array.sub (rPoly, jStar)
                        val djStar = Array.sub (delta, jStar)
                        val fdStar = Array.sub (fDeg, jStar)
                        val rdStar = Array.sub (rDeg, jStar)
                        fun updCol j =
                          if j >= totCols then ()
                          else if j = jStar then updCol (j + 1)
                          else
                            let
                              val dj = Array.sub (delta, j)
                              val v = Array.sub (dj, r)
                            in
                              if isZero v then updCol (j + 1)
                              else
                                let
                                  val mult = divF (v, pivV)
                                  val fj = Array.sub (fPoly, j)
                                  val rj = Array.sub (rPoly, j)
                                  fun axpyArr (src, dst, len) =
                                    let
                                      fun kLoop k =
                                        if k >= len then ()
                                        else
                                          (Array.update (dst, k, subF (Array.sub (dst, k), mulF (mult, Array.sub (src, k))));
                                           kLoop (k + 1))
                                    in
                                      kLoop 0
                                    end
                                  fun updF t =
                                    if t > fdStar then ()
                                    else (axpyArr (Array.sub (fjStar, t), Array.sub (fj, t), nDim);
                                          updF (t + 1))
                                  fun updR t =
                                    if t > rdStar then ()
                                    else (axpyArr (Array.sub (rjStar, t), Array.sub (rj, t), mDim);
                                          updR (t + 1))
                                  val () = updF 0
                                  val () = updR 0
                                  val () =
                                    if fdStar > Array.sub (fDeg, j) then
                                      Array.update (fDeg, j, fdStar)
                                    else ()
                                  val () =
                                    if rdStar > Array.sub (rDeg, j) then
                                      Array.update (rDeg, j, rdStar)
                                    else ()
                                  val () = axpyArr (djStar, dj, mDim)
                                in
                                  updCol (j + 1)
                                end
                            end
                        val () = updCol 0
                        (* Multiply column jStar by z *)
                        val () =
                          let
                            fun shiftArr (polyArr, curD, dim) =
                              let
                                fun sLoop t =
                                  if t < 1 then ()
                                  else
                                    (Array.copy {src = Array.sub (polyArr, t - 1),
                                                 dst = Array.sub (polyArr, t), di = 0};
                                     sLoop (t - 1))
                                val zArr = Array.sub (polyArr, 0)
                                fun clr k =
                                  if k >= dim then () else (Array.update (zArr, k, zeroV); clr (k + 1))
                              in
                                if curD >= 0 then
                                  (sLoop (Int.min (curD + 1, lLen)); clr 0)
                                else ()
                              end
                          in
                            shiftArr (fjStar, fdStar, nDim);
                            shiftArr (rjStar, rdStar, mDim);
                            if fdStar >= 0 then Array.update (fDeg, jStar, Int.min (fdStar + 1, lLen)) else ();
                            if rdStar >= 0 then Array.update (rDeg, jStar, Int.min (rdStar + 1, lLen)) else ();
                            Array.update (sdeg, jStar, Array.sub (sdeg, jStar) + 1);
                            let
                              fun clrD rr =
                                if rr >= mDim then ()
                                else (Array.update (djStar, rr, zeroV); clrD (rr + 1))
                            in
                              clrD 0
                            end
                          end
                      in
                        elimRow (r + 1)
                      end
                end
            val () = elimRow 0
          in
            stepSigma (sigma + 1)
          end

      val () = stepSigma 0
      val maxValidDeg = (lLen - 1) div 2 + 2
      fun collect (j, acc) =
        if j >= totCols then List.rev acc
        else
          let
            val sd = Array.sub (sdeg, j)
            val fd = Array.sub (fDeg, j)
          in
            if fd >= 0 andalso sd < lLen andalso sd <= maxValidDeg then
              let
                val fj = Array.sub (fPoly, j)
                val vecs = Vector.tabulate (sd + 1, fn t =>
                  if t <= fd then Array.tabulate (nDim, fn c => Array.sub (Array.sub (fj, t), c))
                  else Array.array (nDim, zeroV))
              in
                collect (j + 1, (sd, vecs) :: acc)
              end
            else
              collect (j + 1, acc)
          end
    in
      collect (0, [])
    end

  fun blockWiedemannNullspace {blockSize : int, maxBasis : int, seed : Word64.word} (a : 'a M.t)
      : 'a T.t list =
    let
      val () =
        if blockSize < 1 then
          E.fail E.InvalidOption
            ("blockWiedemannNullspace: blockSize must be >= 1, got " ^ Int.toString blockSize)
        else if maxBasis < 0 then
          E.fail E.InvalidOption
            ("blockWiedemannNullspace: maxBasis must be >= 0, got " ^ Int.toString maxBasis)
        else ()
      val dt = M.dtype a
      val fOps = requireExactField ("blockWiedemannNullspace", dt)
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val addF = #add rOps
      val mulF = #mul rOps
      val m = M.rows a
      val n = M.cols a
    in
      if maxBasis = 0 orelse n = 0 then []
      else if m = 0 then
        let
          val take = Int.min (maxBasis, n)
        in
          List.tabulate (take, fn j =>
            T.fromVector dt ([n], Vector.tabulate (n, fn k => if k = j then oneV else zeroV)))
        end
      else
        let
          val (_, _, rows, _) = extractCleanCsr (dt, fOps, a)
          val mBlk = blockSize
          val nBlk = blockSize
          val lSeq = (n + mBlk - 1) div mBlk + (n + nBlk - 1) div nBlk + 6
          val pivots : (int * 'a array) list ref = ref []
          val basisRev : 'a T.t list ref = ref []
          val basisCount = ref 0

          fun checkAndRecord (w : 'a array) : bool =
            if !basisCount >= maxBasis then false
            else if isAllZeroArr (fOps, w) then false
            else if not (isAllZeroArr (fOps, matVecArr (fOps, m, rows, w))) then false
            else if tryAddEchelon (fOps, n, pivots, w) then
              (basisRev := T.fromVector dt ([n], Array.vector w) :: !basisRev;
               basisCount := !basisCount + 1;
               true)
            else false

          fun runRound (roundIdx, noProgressRounds, st) =
            if !basisCount >= maxBasis orelse noProgressRounds >= 2 orelse roundIdx >= 16 then
              ()
            else
              let
                val countBefore = !basisCount
                val (opMul, st1) = buildSquareNullOp (dt, fOps, m, n, rows, st)
                (* Random X (n x mBlk) and Y (n x nBlk) stored as column arrays *)
                fun mkBlock (numCols, stB) =
                  let
                    val cols = Array.array (numCols, Array.array (0, zeroV))
                    fun loop (c, stC) =
                      if c >= numCols then stC
                      else
                        let val (colArr, stC') = randomFieldVec (dt, fOps, n, false, stC)
                        in Array.update (cols, c, colArr); loop (c + 1, stC') end
                    val stOut = loop (0, stB)
                  in
                    (cols, stOut)
                  end
                val (xCols, st2) = mkBlock (mBlk, st1)
                val (yCols, st3) = mkBlock (nBlk, st2)
                (* Check if any column of Y is already in ker(A) *)
                val () =
                  let
                    fun chkY c =
                      if c >= nBlk then ()
                      else (ignore (checkAndRecord (Array.sub (yCols, c))); chkY (c + 1))
                  in
                    chkY 0
                  end
                (* Z = B * Y, then iterate S_k = X^T * Z, Z <- B * Z *)
                val zCols = Array.tabulate (nBlk, fn c => opMul (Array.sub (yCols, c)))
                val seqMats = Array.tabulate (lSeq, fn _ => Array.array (mBlk * nBlk, zeroV))
                fun genSeq k =
                  if k >= lSeq then ()
                  else
                    let
                      val sk = Array.sub (seqMats, k)
                      fun fillR r =
                        if r >= mBlk then ()
                        else
                          let
                            val xr = Array.sub (xCols, r)
                            val base = r * nBlk
                            fun fillC c =
                              if c >= nBlk then ()
                              else
                                (Array.update (sk, base + c, dotArr (fOps, n, xr, Array.sub (zCols, c)));
                                 fillC (c + 1))
                          in
                            fillC 0;
                            fillR (r + 1)
                          end
                      val () = fillR 0
                    in
                      if k + 1 < lSeq then
                        let
                          fun advC c =
                            if c >= nBlk then ()
                            else (Array.update (zCols, c, opMul (Array.sub (zCols, c))); advC (c + 1))
                        in
                          advC 0;
                          genSeq (k + 1)
                        end
                      else ()
                    end
                val () = genSeq 0
                val polyCols = matrixSigmaBasis (fOps, mBlk, nBlk, seqMats)
                fun yLinComb (fVec : 'a array) : 'a array =
                  let
                    val out = Array.array (n, zeroV)
                    fun cLoop c =
                      if c >= nBlk then ()
                      else
                        let
                          val fc = Array.sub (fVec, c)
                        in
                          if #isZero fOps fc then cLoop (c + 1)
                          else
                            let
                              val yc = Array.sub (yCols, c)
                              fun rLoop i =
                                if i >= n then ()
                                else
                                  (Array.update (out, i, addF (Array.sub (out, i), mulF (fc, Array.sub (yc, i))));
                                   rLoop (i + 1))
                            in
                              rLoop 0;
                              cLoop (c + 1)
                            end
                        end
                    val () = cLoop 0
                  in
                    out
                  end
                fun evalPoly (d, coeffs) =
                  if !basisCount >= maxBasis then ()
                  else
                    let
                      fun horner (j, w) =
                        if j > d then w
                        else
                          let
                            val bw = opMul w
                            val yfj = yLinComb (Vector.sub (coeffs, j))
                            val nextW = Array.tabulate (n, fn i => addF (Array.sub (bw, i), Array.sub (yfj, i)))
                          in
                            horner (j + 1, nextW)
                          end
                      val w0 = horner (1, yLinComb (Vector.sub (coeffs, 0)))
                      fun tryChain (steps, w) =
                        if steps > d + 1 orelse isAllZeroArr (fOps, w) then ()
                        else if checkAndRecord w then ()
                        else tryChain (steps + 1, opMul w)
                    in
                      tryChain (0, w0)
                    end
                val () = List.app evalPoly polyCols
                val madeProgress = !basisCount > countBefore
                val npr = if madeProgress then 0 else noProgressRounds + 1
              in
                runRound (roundIdx + 1, npr, st3)
              end
          val () = runRound (0, 0, seed)
          val () =
            if !basisCount < maxBasis andalso m <= 64 andalso n <= 64 then
              (* Small-matrix safeguard if small field / rank-deficient residual still has missing vectors *)
              ((let
                  val foundNow = !basisCount
                  val lu = markowitzLu a
                  val trueNullity = n - #rank lu
                in
                  if foundNow < Int.min (maxBasis, trueNullity) then
                    let
                      val extras = extractNullBasisFromLu (dt, fOps, lu, n)
                      fun addExtras [] = ()
                        | addExtras (t :: ts) =
                            if !basisCount >= maxBasis then ()
                            else (ignore (checkAndRecord (Array.tabulate (n, fn i => Vector.sub (T.toVector t, i))));
                                  addExtras ts)
                    in
                      addExtras extras
                    end
                  else ()
                end)
               handle E.SparseError {code = E.FillLimitExceeded, ...} => ())
            else ()
        in
          List.rev (!basisRev)
        end
    end

  (* ---- Scalar Wiedemann Nullspace ---- *)

  fun wiedemannNullspace {maxBasis : int, seed : Word64.word} (a : 'a M.t) : 'a T.t list =
    let
      val () =
        if maxBasis < 0 then
          E.fail E.InvalidOption
            ("wiedemannNullspace: maxBasis must be >= 0, got " ^ Int.toString maxBasis)
        else ()
      val dt = M.dtype a
      val fOps = requireExactField ("wiedemannNullspace", dt)
      val rOps = #ring fOps
      val zeroV = #zero rOps
      val oneV = #one rOps
      val addF = #add rOps
      val mulF = #mul rOps
      val isZero = #isZero fOps
      val m = M.rows a
      val n = M.cols a
    in
      if maxBasis = 0 orelse n = 0 then []
      else if m = 0 then
        let val take = Int.min (maxBasis, n)
        in
          List.tabulate (take, fn j =>
            T.fromVector dt ([n], Vector.tabulate (n, fn k => if k = j then oneV else zeroV)))
        end
      else
        let
          val (_, _, rows, _) = extractCleanCsr (dt, fOps, a)
          val pivots : (int * 'a array) list ref = ref []
          val basisRev : 'a T.t list ref = ref []
          val basisCount = ref 0
          val seqLen = 2 * n + 2
          val numProj = if isGf2Dtype dt then 6 else 3

          fun checkAndRecord (w : 'a array) : bool =
            if !basisCount >= maxBasis then false
            else if isAllZeroArr (fOps, w) then false
            else if not (isAllZeroArr (fOps, matVecArr (fOps, m, rows, w))) then false
            else if tryAddEchelon (fOps, n, pivots, w) then
              (basisRev := T.fromVector dt ([n], Array.vector w) :: !basisRev;
               basisCount := !basisCount + 1;
               true)
            else false

          fun runRound (roundIdx, noProgressRounds, st) =
            if !basisCount >= maxBasis orelse noProgressRounds >= 2 orelse roundIdx >= 2 * maxBasis + 4 then
              ()
            else
              let
                val countBefore = !basisCount
                val (opMul, st1) = buildSquareNullOp (dt, fOps, m, n, rows, st)
                val (v0, st2) = randomFieldVec (dt, fOps, n, false, st1)
                val () = ignore (checkAndRecord v0)
                fun mkProjs (p, stCur, accRev) =
                  if p >= numProj then (List.rev accRev, stCur)
                  else
                    let val (u, st') = randomFieldVec (dt, fOps, n, false, stCur)
                    in mkProjs (p + 1, st', u :: accRev) end
                val (projs, st3) = mkProjs (0, st2, [])
                val seqArrs = List.map (fn _ => Array.array (seqLen, zeroV)) projs
                fun krylovLoop (k, w) =
                  if k >= seqLen then ()
                  else
                    let
                      fun recProj ([], []) = ()
                        | recProj (u :: us, sArr :: sArrs) =
                            (Array.update (sArr, k, dotArr (fOps, n, u, w));
                             recProj (us, sArrs))
                        | recProj _ = ()
                      val () = recProj (projs, seqArrs)
                    in
                      if k + 1 < seqLen then krylovLoop (k + 1, opMul w) else ()
                    end
                val () = krylovLoop (0, v0)
                val polys = List.map (fn sArr => berlekampMassey (fOps, Array.vector sArr)) seqArrs
                val minP =
                  case polys of
                    [] => Vector.fromList [oneV]
                  | p0 :: ps => List.foldl (fn (p, acc) => polyLcm (fOps, acc, p)) p0 ps
                val deg = Vector.length minP - 1
                fun lowestNz r =
                  if r > deg then r
                  else if isZero (Vector.sub (minP, r)) then lowestNz (r + 1)
                  else r
                val rPow = lowestNz 0
                val () =
                  if rPow >= 1 andalso rPow <= deg then
                    let
                      val y = Array.tabulate (n, fn i => mulF (Vector.sub (minP, deg), Array.sub (v0, i)))
                      fun horner (j, cur) =
                        if j < rPow then cur
                        else
                          let
                            val bCur = opMul cur
                            val pj = Vector.sub (minP, j)
                            val next = Array.tabulate (n, fn i =>
                              addF (Array.sub (bCur, i), mulF (pj, Array.sub (v0, i))))
                          in
                            horner (j - 1, next)
                          end
                      val y0 = horner (deg - 1, y)
                      fun walkChain (t, cur) =
                        if t > rPow orelse isAllZeroArr (fOps, cur) then ()
                        else if checkAndRecord cur then ()
                        else walkChain (t + 1, opMul cur)
                    in
                      walkChain (0, y0)
                    end
                  else ()
                val npr = if !basisCount > countBefore then 0 else noProgressRounds + 1
              in
                runRound (roundIdx + 1, npr, st3)
              end
          val () = runRound (0, 0, seed)
          val () =
            if !basisCount < maxBasis then
              let
                val extras = blockWiedemannNullspace {blockSize = 4, maxBasis = maxBasis, seed = Word64.+ (seed, 0w1337)} a
                fun addE [] = ()
                  | addE (t :: ts) =
                      if !basisCount >= maxBasis then ()
                      else
                        (ignore (checkAndRecord (Array.tabulate (n, fn i => Vector.sub (T.toVector t, i))));
                         addE ts)
              in
                addE extras
              end
            else ()
        in
          List.rev (!basisRev)
        end
    end

  (* ---- 64-Wide Word64 Bit-Packed GF(2) Block Wiedemann ---- *)

  fun gf2ExtractCleanRows (a : M.bool_t) : int * int * int list array =
    let
      val dt = M.dtype a
      val () =
        if isGf2Dtype dt then ()
        else
          E.fail E.InvalidDtype
            ("blockWiedemannGf2Nullspace: expected gf2 or bool matrix, got " ^ D.name dt)
      val csr = M.toCsr a
      val m = M.rows csr
      val n = M.cols csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val vals = M.values csr
      val rows = Array.array (m, [])
      fun loopR r =
        if r >= m then ()
        else
          let
            val lo = Vector.sub (rp, r)
            val hi = Vector.sub (rp, r + 1)
            fun gather (k, acc) =
              if k < lo then acc
              else if Vector.sub (vals, k) then gather (k - 1, Vector.sub (ci, k) :: acc)
              else gather (k - 1, acc)
          in
            Array.update (rows, r, gather (hi - 1, []));
            loopR (r + 1)
          end
      val () = loopR 0
    in
      (m, n, rows)
    end

  fun gf2Bit64 (k : int) : Word64.word =
    Word64.<< (0w1, Word.fromInt k)

  fun gf2MatBlockMul (rows : int list array, m : int, src : Word64.word array) : Word64.word array =
    let
      val dst = Array.array (m, 0w0)
      fun loop i =
        if i >= m then ()
        else
          let
            fun xorCols ([], acc) = acc
              | xorCols (c :: cs, acc) = xorCols (cs, Word64.xorb (acc, Array.sub (src, c)))
          in
            Array.update (dst, i, xorCols (Array.sub (rows, i), 0w0));
            loop (i + 1)
          end
      val () = loop 0
    in
      dst
    end

  fun gf2MatVec (rows : int list array, m : int, v : bool array) : bool =
    let
      fun loop i =
        if i >= m then true
        else
          let
            fun parity ([], acc) = acc
              | parity (c :: cs, acc) =
                  parity (cs, if Array.sub (v, c) then not acc else acc)
          in
            if parity (Array.sub (rows, i), false) then false
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun gf2TryAddEchelon (n : int, pivots : (int * Word64.word array) list ref, v : bool array) : bool =
    let
      val nWords = (n + 63) div 64
      val cur = Array.array (nWords, 0w0)
      val () =
        let
          fun pack i =
            if i >= n then ()
            else
              (if Array.sub (v, i) then
                 let val wIdx = i div 64 val bIdx = i mod 64
                 in Array.update (cur, wIdx, Word64.orb (Array.sub (cur, wIdx), gf2Bit64 bIdx)) end
               else ();
               pack (i + 1))
        in
          pack 0
        end
      fun getBit (arr, i) =
        Word64.andb (Array.sub (arr, i div 64), gf2Bit64 (i mod 64)) <> 0w0
      fun reduce [] = ()
        | reduce ((pc, pRow) :: rest) =
            if not (getBit (cur, pc)) then reduce rest
            else
              let
                val wStart = pc div 64
                fun xorW w =
                  if w >= nWords then ()
                  else (Array.update (cur, w, Word64.xorb (Array.sub (cur, w), Array.sub (pRow, w)));
                        xorW (w + 1))
              in
                xorW wStart;
                reduce rest
              end
      val () = reduce (!pivots)
      fun firstSetBit w =
        if w >= nWords then NONE
        else
          let val vW = Array.sub (cur, w)
          in
            if vW = 0w0 then firstSetBit (w + 1)
            else
              let
                fun scanB b =
                  if b >= 64 then firstSetBit (w + 1)
                  else if Word64.andb (vW, gf2Bit64 b) <> 0w0 then
                    let val idx = w * 64 + b
                    in if idx < n then SOME idx else NONE end
                  else scanB (b + 1)
              in
                scanB 0
              end
          end
      fun insertSorted (e as (pc, _), []) = [e]
        | insertSorted (e as (pc, _), (h as (hpc, _)) :: t) =
            if pc < hpc then e :: h :: t else h :: insertSorted (e, t)
    in
      case firstSetBit 0 of
        NONE => false
      | SOME pc => (pivots := insertSorted ((pc, cur), !pivots); true)
    end

  (* 64 x 64 bit-packed Sigma-Basis over GF(2):
     seqMats[k] is a 64-element Word64 array where seqMats[k][r] holds row r (bits 0..63). *)
  fun gf2SigmaBasis64 (seqMats : Word64.word array array) : (int * Word64.word array) list =
    let
      val lLen = Array.length seqMats
      val totCols = 128
      (* fPoly[j][t] is a 64-bit word (bit c = row c of col j at z^t)
         rPoly[j][t] is a 64-bit word (bit r = row r of col j at z^t) *)
      val fPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn t =>
          if t = 0 andalso j < 64 then gf2Bit64 j else 0w0))
      val rPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn t =>
          if t = 0 andalso j >= 64 then gf2Bit64 (j - 64) else 0w0))
      val sdeg = Array.tabulate (totCols, fn j => if j < 64 then 0 else 1)
      val fDeg = Array.tabulate (totCols, fn j => if j < 64 then 0 else ~1)
      val rDeg = Array.tabulate (totCols, fn j => if j < 64 then ~1 else 0)
      val delta = Array.array (totCols, 0w0)

      fun parity64 (w : Word64.word) : Word64.word =
        let
          val w1 = Word64.xorb (w, Word64.>> (w, 0w32))
          val w2 = Word64.xorb (w1, Word64.>> (w1, 0w16))
          val w3 = Word64.xorb (w2, Word64.>> (w2, 0w8))
          val w4 = Word64.xorb (w3, Word64.>> (w3, 0w4))
          val w5 = Word64.xorb (w4, Word64.>> (w4, 0w2))
          val w6 = Word64.xorb (w5, Word64.>> (w5, 0w1))
        in
          Word64.andb (w6, 0w1)
        end

      fun matVec64 (sMat : Word64.word array, v : Word64.word) : Word64.word =
        if v = 0w0 then 0w0
        else
          let
            fun rLoop (r, acc) =
              if r >= 64 then acc
              else
                let val p = parity64 (Word64.andb (Array.sub (sMat, r), v))
                in rLoop (r + 1, Word64.orb (acc, Word64.<< (p, Word.fromInt r))) end
          in
            rLoop (0, 0w0)
          end

      fun stepSigma sigma =
        if sigma >= lLen then ()
        else
          let
            fun compD j =
              if j >= totCols then ()
              else
                let
                  val dMax = Int.min (Array.sub (fDeg, j), sigma)
                  val fj = Array.sub (fPoly, j)
                  fun sumT (t, acc) =
                    if t > dMax then acc
                    else sumT (t + 1, Word64.xorb (acc, matVec64 (Array.sub (seqMats, sigma - t), Array.sub (fj, t))))
                  val sAcc = sumT (0, 0w0)
                  val dVal =
                    if sigma <= Array.sub (rDeg, j) then
                      Word64.xorb (sAcc, Array.sub (Array.sub (rPoly, j), sigma))
                    else sAcc
                in
                  Array.update (delta, j, dVal);
                  compD (j + 1)
                end
            val () = compD 0

            fun elimRow r =
              if r >= 64 then ()
              else
                let
                  val mask = gf2Bit64 r
                  fun findPiv (j, bestOpt) =
                    if j >= totCols then bestOpt
                    else if Word64.andb (Array.sub (delta, j), mask) = 0w0 then findPiv (j + 1, bestOpt)
                    else
                      let val sd = Array.sub (sdeg, j)
                      in
                        case bestOpt of
                          NONE => findPiv (j + 1, SOME (j, sd))
                        | SOME (_, bsd) =>
                            if sd < bsd then findPiv (j + 1, SOME (j, sd))
                            else findPiv (j + 1, bestOpt)
                      end
                in
                  case findPiv (0, NONE) of
                    NONE => elimRow (r + 1)
                  | SOME (jStar, _) =>
                      let
                        val fjStar = Array.sub (fPoly, jStar)
                        val rjStar = Array.sub (rPoly, jStar)
                        val djStar = Array.sub (delta, jStar)
                        val fdStar = Array.sub (fDeg, jStar)
                        val rdStar = Array.sub (rDeg, jStar)
                        fun updCol j =
                          if j >= totCols then ()
                          else if j = jStar orelse Word64.andb (Array.sub (delta, j), mask) = 0w0 then
                            updCol (j + 1)
                          else
                            let
                              val fj = Array.sub (fPoly, j)
                              val rj = Array.sub (rPoly, j)
                              fun xorArr (src, dst, maxT) =
                                let
                                  fun tLoop t =
                                    if t > maxT then ()
                                    else (Array.update (dst, t, Word64.xorb (Array.sub (dst, t), Array.sub (src, t)));
                                          tLoop (t + 1))
                                in
                                  tLoop 0
                                end
                            in
                              xorArr (fjStar, fj, fdStar);
                              xorArr (rjStar, rj, rdStar);
                              if fdStar > Array.sub (fDeg, j) then Array.update (fDeg, j, fdStar) else ();
                              if rdStar > Array.sub (rDeg, j) then Array.update (rDeg, j, rdStar) else ();
                              Array.update (delta, j, Word64.xorb (Array.sub (delta, j), djStar));
                              updCol (j + 1)
                            end
                        val () = updCol 0
                        fun shiftZ (arr, curD) =
                          if curD < 0 then ()
                          else
                            let
                              fun sLoop t =
                                if t < 1 then ()
                                else (Array.update (arr, t, Array.sub (arr, t - 1)); sLoop (t - 1))
                            in
                              sLoop (Int.min (curD + 1, lLen));
                              Array.update (arr, 0, 0w0)
                            end
                      in
                        shiftZ (fjStar, fdStar);
                        shiftZ (rjStar, rdStar);
                        if fdStar >= 0 then Array.update (fDeg, jStar, Int.min (fdStar + 1, lLen)) else ();
                        if rdStar >= 0 then Array.update (rDeg, jStar, Int.min (rdStar + 1, lLen)) else ();
                        Array.update (sdeg, jStar, Array.sub (sdeg, jStar) + 1);
                        Array.update (delta, jStar, 0w0);
                        elimRow (r + 1)
                      end
                end
            val () = elimRow 0
          in
            stepSigma (sigma + 1)
          end

      val () = stepSigma 0
      val maxValid = (lLen - 1) div 2 + 2
      fun collect (j, acc) =
        if j >= totCols then List.rev acc
        else
          let
            val sd = Array.sub (sdeg, j)
            val fd = Array.sub (fDeg, j)
          in
            if fd >= 0 andalso sd < lLen andalso sd <= maxValid then
              let
                val fj = Array.sub (fPoly, j)
                val coeffWords = Array.tabulate (sd + 1, fn t =>
                  if t <= fd then Array.sub (fj, t) else 0w0)
              in
                collect (j + 1, (sd, coeffWords) :: acc)
              end
            else
              collect (j + 1, acc)
          end
    in
      collect (0, [])
    end

  fun blockWiedemannGf2Nullspace {maxBasis : int, seed : Word64.word} (a : M.bool_t) : T.mask list =
    let
      val () =
        if maxBasis < 0 then
          E.fail E.InvalidOption
            ("blockWiedemannGf2Nullspace: maxBasis must be >= 0, got " ^ Int.toString maxBasis)
        else ()
      val (m, n, rows) = gf2ExtractCleanRows a
    in
      if maxBasis = 0 orelse n = 0 then []
      else if m = 0 then
        let val take = Int.min (maxBasis, n)
        in
          List.tabulate (take, fn j =>
            T.fromVector D.bool ([n], Vector.tabulate (n, fn k => k = j)))
        end
      else
        let
          val lSeq = 2 * ((n + 63) div 64) + 6
          val pivots : (int * Word64.word array) list ref = ref []
          val basisRev : T.mask list ref = ref []
          val basisCount = ref 0

          fun checkAndRecordArr (vBool : bool array) : bool =
            if !basisCount >= maxBasis then false
            else
              let
                fun anyTrue i =
                  if i >= n then false else if Array.sub (vBool, i) then true else anyTrue (i + 1)
              in
                if not (anyTrue 0) then false
                else if not (gf2MatVec (rows, m, vBool)) then false
                else if gf2TryAddEchelon (n, pivots, vBool) then
                  (basisRev := T.fromVector D.bool ([n], Array.vector vBool) :: !basisRev;
                   basisCount := !basisCount + 1;
                   true)
                else false
              end

          fun mkGf2Op (st0 : Word64.word) : (Word64.word array -> Word64.word array) * Word64.word =
            if m <= n then
              (fn x =>
                 let val yPart = gf2MatBlockMul (rows, m, x)
                 in
                   if m = n then yPart
                   else Array.tabulate (n, fn i => if i < m then Array.sub (yPart, i) else 0w0)
                 end,
               st0)
            else
              let
                val rRows = Array.array (n, [])
                val kPer = Int.min (6, m)
                fun mkR (i, st) =
                  if i >= n then st
                  else
                    let
                      fun pk (c, stC, acc) =
                        if c >= kPer then (acc, stC)
                        else
                          let val (w, st1) = splitMix64Next stC
                          in pk (c + 1, st1, Word64.toInt (Word64.mod (w, Word64.fromInt m)) :: acc) end
                      val (cols, st') = pk (0, st, [])
                    in
                      Array.update (rRows, i, cols);
                      mkR (i + 1, st')
                    end
                val stEnd = mkR (0, st0)
              in
                (fn x => gf2MatBlockMul (rRows, n, gf2MatBlockMul (rows, m, x)), stEnd)
              end

          fun mkRandBlock64 (st0 : Word64.word) : Word64.word array * Word64.word =
            let
              val arr = Array.array (n, 0w0)
              fun loop (i, st) =
                if i >= n then st
                else
                  let val (w, st') = splitMix64Next st
                  in Array.update (arr, i, w); loop (i + 1, st') end
              val stEnd = loop (0, st0)
            in
              (arr, stEnd)
            end

          fun extractColFromBlock64 (blk : Word64.word array, col : int) : bool array =
            let val mask = gf2Bit64 col
            in Array.tabulate (n, fn i => Word64.andb (Array.sub (blk, i), mask) <> 0w0) end

          fun mulBlockByMat64 (blk : Word64.word array, matCols : Word64.word array) : Word64.word array =
            (* Each row of result is bitwise inner product of blk[i] with matCols[0..63] *)
            let
              val out = Array.array (n, 0w0)
              fun iLoop i =
                if i >= n then ()
                else
                  let
                    val xi = Array.sub (blk, i)
                  in
                    if xi = 0w0 then iLoop (i + 1)
                    else
                      let
                        fun cLoop (c, acc) =
                          if c >= 64 then acc
                          else if Word64.andb (xi, Array.sub (matCols, c)) <> 0w0 then
                            (* Wait: matCols[c] is bit-vector for column c of M_t, we need parity! *)
                            let
                              val v = Word64.andb (xi, Array.sub (matCols, c))
                              val v1 = Word64.xorb (v, Word64.>> (v, 0w32))
                              val v2 = Word64.xorb (v1, Word64.>> (v1, 0w16))
                              val v3 = Word64.xorb (v2, Word64.>> (v2, 0w8))
                              val v4 = Word64.xorb (v3, Word64.>> (v3, 0w4))
                              val v5 = Word64.xorb (v4, Word64.>> (v4, 0w2))
                              val v6 = Word64.xorb (v5, Word64.>> (v5, 0w1))
                              val bit = Word64.andb (v6, 0w1)
                            in
                              cLoop (c + 1, Word64.orb (acc, Word64.<< (bit, Word.fromInt c)))
                            end
                          else cLoop (c + 1, acc)
                      in
                        Array.update (out, i, cLoop (0, 0w0));
                        iLoop (i + 1)
                      end
                  end
              val () = iLoop 0
            in
              out
            end

          fun runRound (roundIdx, noProgressRounds, st) =
            if !basisCount >= maxBasis orelse noProgressRounds >= 2 orelse roundIdx >= 8 then ()
            else
              let
                val countBefore = !basisCount
                val (opMul, st1) = mkGf2Op st
                val (xBlk, st2) = mkRandBlock64 st1
                val (yBlk, st3) = mkRandBlock64 st2
                (* Check columns of yBlk directly *)
                val () =
                  let
                    fun chk c =
                      if c >= 64 orelse !basisCount >= maxBasis then ()
                      else (ignore (checkAndRecordArr (extractColFromBlock64 (yBlk, c))); chk (c + 1))
                  in
                    chk 0
                  end
                (* S_k = X^T * B^k * (B * Y) *)
                val seqMats = Array.tabulate (lSeq, fn _ => Array.array (64, 0w0))
                fun genSeq (k, zBlk) =
                  if k >= lSeq then ()
                  else
                    let
                      val sk = Array.sub (seqMats, k)
                      fun iLoop i =
                        if i >= n then ()
                        else
                          let
                            val xi = Array.sub (xBlk, i)
                            val zi = Array.sub (zBlk, i)
                            fun rLoop r =
                              if r >= 64 then ()
                              else
                                (if Word64.andb (xi, gf2Bit64 r) <> 0w0 then
                                   Array.update (sk, r, Word64.xorb (Array.sub (sk, r), zi))
                                 else ();
                                 rLoop (r + 1))
                          in
                            if xi <> 0w0 andalso zi <> 0w0 then rLoop 0 else ();
                            iLoop (i + 1)
                          end
                      val () = iLoop 0
                    in
                      if k + 1 < lSeq then genSeq (k + 1, opMul zBlk) else ()
                    end
                val () = genSeq (0, opMul yBlk)
                val polyCols = gf2SigmaBasis64 seqMats
                (* Process polyCols in batches of up to 64 columns simultaneously via Horner *)
                fun evalBatch [] = ()
                  | evalBatch batch =
                      let
                        val batchVec = Vector.fromList batch
                        val nb = Vector.length batchVec
                        val maxD = Vector.foldl (fn ((d, _), mx) => Int.max (d, mx)) 0 batchVec
                        (* Evaluate batch via Horner: w_t = B * w_{t-1} + Y * M_t *)
                        (* Note each column c in batchVec might have degree d_c <= maxD;
                           pad lower-degree columns with leading 0s so all finish at t = d_c!
                           Actually, evaluating per-degree group or padding trailing/leading:
                           Even cleaner: group columns by degree d, OR for each column c at step t:
                           column c starts at t = maxD - d_c! *)
                        fun evalColGroup ([]) = ()
                          | evalColGroup (grp as ((d0, _) :: _)) =
                              let
                                val gVec = Vector.fromList grp
                                val ng = Vector.length gVec
                                fun mkM t = Array.tabulate (64, fn c =>
                                  if c < ng then
                                    let val (_, cw) = Vector.sub (gVec, c)
                                    in Array.sub (cw, t) end
                                  else 0w0)
                                fun horner (t, wBlk) =
                                  if t > d0 then wBlk
                                  else
                                    let
                                      val bw = opMul wBlk
                                      val ym = mulBlockByMat64 (yBlk, mkM t)
                                      val nxt = Array.tabulate (n, fn i =>
                                        Word64.xorb (Array.sub (bw, i), Array.sub (ym, i)))
                                    in
                                      horner (t + 1, nxt)
                                    end
                                val wFin = horner (1, mulBlockByMat64 (yBlk, mkM 0))
                                fun recordCols (step, curBlk) =
                                  if step > d0 + 1 orelse !basisCount >= maxBasis then ()
                                  else
                                    let
                                      fun chk c =
                                        if c >= ng orelse !basisCount >= maxBasis then ()
                                        else (ignore (checkAndRecordArr (extractColFromBlock64 (curBlk, c)));
                                              chk (c + 1))
                                      val () = chk 0
                                    in
                                      if !basisCount < maxBasis andalso step <= d0 then
                                        recordCols (step + 1, opMul curBlk)
                                      else ()
                                    end
                              in
                                recordCols (0, wFin)
                              end
                        (* Group by degree *)
                        fun groupByDeg ([], grps) = grps
                          | groupByDeg ((p as (d, _)) :: rest, grps) =
                              let
                                val (same, diff) = List.partition (fn (dd, _) => dd = d) rest
                              in
                                groupByDeg (diff, (p :: same) :: grps)
                              end
                        fun takeUpTo64 [] = ()
                          | takeUpTo64 xs =
                              let
                                fun split64 (0, acc, r) = (List.rev acc, r)
                                  | split64 (_, acc, []) = (List.rev acc, [])
                                  | split64 (k, acc, y :: ys) = split64 (k - 1, y :: acc, ys)
                                val (chunk, rest) = split64 (64, [], xs)
                              in
                                evalColGroup chunk;
                                takeUpTo64 rest
                              end
                      in
                        List.app takeUpTo64 (groupByDeg (batch, []))
                      end
                val () = evalBatch polyCols
                val npr = if !basisCount > countBefore then 0 else noProgressRounds + 1
              in
                runRound (roundIdx + 1, npr, st3)
              end
          val () = runRound (0, 0, seed)
          val () =
            if !basisCount < maxBasis andalso m <= 64 andalso n <= 64 then
              ((let
                  val dtA = M.dtype a
                  val fOpsA = requireExactField ("blockWiedemannGf2Nullspace", dtA)
                  val lu = markowitzLu a
                  val trueNullity = n - #rank lu
                in
                  if !basisCount < Int.min (maxBasis, trueNullity) then
                    let
                      val extras = extractNullBasisFromLu (dtA, fOpsA, lu, n)
                      fun addE [] = ()
                        | addE (t :: ts) =
                            if !basisCount >= maxBasis then ()
                            else
                              let
                                val tv = T.toVector t
                                val arr = Array.tabulate (n, fn i => Vector.sub (tv, i))
                              in
                                ignore (checkAndRecordArr arr);
                                addE ts
                              end
                    in
                      addE extras
                    end
                  else ()
                end)
               handle E.SparseError {code = E.FillLimitExceeded, ...} => ())
            else ()
        in
          List.rev (!basisRev)
        end
    end

  (* ---- Dixon p-adic Lifting for Exact Rational / Integer Systems ---- *)

  (* Rational reconstruction given residue `a in [0, M-1]`, modulus `M`,
     and optional unbalanced numerator bound `uBoundOpt`. *)
  fun rationalReconstruct (a : IntInf.int, mMod : IntInf.int, uBoundOpt : IntInf.int option)
      : Rational.t option =
    let
      val aPos = IntInf.mod (a, mMod)
    in
      if aPos = intInfZero then SOME Rational.zero
      else
        let
          val useUnbal =
            case uBoundOpt of
              SOME ub => (fn r => IntInf.<= (r, ub))
            | NONE => (fn r => IntInf.< (IntInf.* (intInfTwo, IntInf.* (r, r)), mMod))
          fun loop (r0, r1, t0, t1) =
            if useUnbal r1 then (r1, t1)
            else if r1 = intInfZero then (r1, t1)
            else
              let
                val q = IntInf.div (r0, r1)
              in
                loop (r1, IntInf.- (r0, IntInf.* (q, r1)),
                      t1, IntInf.- (t0, IntInf.* (q, t1)))
              end
          val (rFin, tFin) = loop (mMod, aPos, intInfZero, intInfOne)
        in
          if tFin = intInfZero then NONE
          else
            let
              val (num, den) =
                if IntInf.< (tFin, intInfZero) then (IntInf.~ rFin, IntInf.~ tFin)
                else (rFin, tFin)
            in
              if Rational.gcd (IntInf.abs num, den) <> intInfOne then NONE
              else if IntInf.>= (IntInf.* (intInfTwo, IntInf.* (IntInf.abs num, den)), mMod) then NONE
              else SOME (Rational.make (num, den))
            end
        end
    end

  val dixonSeedPrimes : IntInf.int list =
    List.map IntInf.fromInt
      [1073741789, 1073741783, 1073741741, 1073741723, 1073741719, 1073741717,
       1073741689, 1073741671, 1073741663, 1073741651]

  fun nextDixonPrime (idx : int) : IntInf.int =
    if idx < List.length dixonSeedPrimes then
      List.nth (dixonSeedPrimes, idx)
    else
      let
        val start = IntInf.- (IntInf.fromInt 1073741651, IntInf.fromInt (2 * (idx - 9)))
        fun search p = if isPrimeInf p then p else search (IntInf.- (p, intInfTwo))
      in
        search start
      end

  fun clearRowDenominators (m : int, n : int, qRows : (int * Rational.t) list array,
                            qBCols : Rational.t vector vector)
      : (int * IntInf.int) list array * IntInf.int vector vector =
    let
      val nCols = Vector.length qBCols
      val zRows = Array.array (m, [])
      val rowLcms = Array.array (m, intInfOne)
      fun computeRowLcm r =
        if r >= m then ()
        else
          let
            val l1 = List.foldl (fn ((_, q), acc) => Rational.lcm (acc, Rational.den q))
                       intInfOne (Array.sub (qRows, r))
            fun foldB (c, acc) =
              if c >= nCols then acc
              else foldB (c + 1, Rational.lcm (acc, Rational.den (Vector.sub (Vector.sub (qBCols, c), r))))
            val lFull = foldB (0, l1)
            val scaledRow = List.map (fn (c, q) =>
              let val scale = IntInf.div (lFull, Rational.den q)
              in (c, IntInf.* (Rational.num q, scale)) end) (Array.sub (qRows, r))
          in
            Array.update (rowLcms, r, lFull);
            Array.update (zRows, r, scaledRow);
            computeRowLcm (r + 1)
          end
      val () = computeRowLcm 0
      val zBCols = Vector.tabulate (nCols, fn c =>
        let val col = Vector.sub (qBCols, c)
        in
          Vector.tabulate (m, fn r =>
            let
              val q = Vector.sub (col, r)
              val lFull = Array.sub (rowLcms, r)
            in
              IntInf.* (Rational.num q, IntInf.div (lFull, Rational.den q))
            end)
        end)
    in
      (zRows, zBCols)
    end

  fun dixonSolveCore (n : int, zRows : (int * IntInf.int) list array,
                      zBCols : IntInf.int vector vector,
                      qCheckMatOpt : Rational.t M.t option) : Rational.t vector vector =
    let
      val nCols = Vector.length zBCols
      val maxFill = #maxFactorNnz E.defaultLimits

      (* Compute Hadamard bounds: B_v = ceil(prod_i ||A_i||_2), B_u = ceil(prod_i sqrt(||A_i||_2^2 + ||b_i||_2^2)) *)
      val rowNormSqA = Array.tabulate (n, fn i =>
        List.foldl (fn ((_, v), acc) => IntInf.+ (acc, IntInf.* (v, v)))
          intInfZero (Array.sub (zRows, i)))

      fun intCeilSqrt (x : IntInf.int) : IntInf.int =
        if x <= intInfZero then intInfOne
        else
          let
            val k = IntInf.log2 x
            val s0 = IntInf.<< (intInfOne, Word.fromInt (k div 2 + 1))
            fun newton s =
              let val s' = IntInf.div (IntInf.+ (s, IntInf.div (x, s)), intInfTwo)
              in if IntInf.>= (s', s) then s else newton s' end
            val root = newton s0
          in
            if IntInf.< (IntInf.* (root, root), x) then IntInf.+ (root, intInfOne) else root
          end

      val bDenom = Array.foldl (fn (nsq, acc) =>
        IntInf.* (acc, intCeilSqrt (IntInf.max (intInfOne, nsq)))) intInfOne rowNormSqA

      fun hadamardNumForCol (bVec : IntInf.int vector) : IntInf.int =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else
              let
                val bi = Vector.sub (bVec, i)
                val nsq = IntInf.+ (Array.sub (rowNormSqA, i), IntInf.* (bi, bi))
              in
                loop (i + 1, IntInf.* (acc, intCeilSqrt (IntInf.max (intInfOne, nsq))))
              end
        in
          loop (0, intInfOne)
        end

      fun zMatVec (x : IntInf.int array) : IntInf.int array =
        Array.tabulate (n, fn i =>
          List.foldl (fn ((c, v), acc) => IntInf.+ (acc, IntInf.* (v, Array.sub (x, c))))
            intInfZero (Array.sub (zRows, i)))

      fun verifySolution (xQ : Rational.t vector, bZ : IntInf.int vector) : bool =
        let
          val dCommon = Vector.foldl (fn (q, acc) => Rational.lcm (acc, Rational.den q)) intInfOne xQ
          val xScaled = Array.tabulate (n, fn j =>
            let val q = Vector.sub (xQ, j)
            in IntInf.* (Rational.num q, IntInf.div (dCommon, Rational.den q)) end)
          val ax = zMatVec xScaled
          fun chk i =
            if i >= n then true
            else if Array.sub (ax, i) = IntInf.* (dCommon, Vector.sub (bZ, i)) then chk (i + 1)
            else false
        in
          chk 0
        end

      fun tryPrime (primeIdx : int) : Rational.t vector vector =
        let
          val p = nextDixonPrime primeIdx
          val pf = primeField p
          (* Build sparse matrix A mod p *)
          val modRows = Array.tabulate (n, fn i =>
            List.mapPartial (fn (c, v) =>
              let val m = IntInf.mod (v, p)
              in if m = intInfZero then NONE else SOME (c, m) end)
              (Array.sub (zRows, i)))
          val aMod = rowsArrayToCsr (pf, n, n, modRows)
          val lu = markowitzLu aMod
        in
          if #rank lu < n then
            if primeIdx >= 3 then
              (* Verify exact singularity over Rational.t *)
              let
                val qMat =
                  case qCheckMatOpt of
                    SOME qm => qm
                  | NONE =>
                      let
                        val qRows = Array.tabulate (n, fn i =>
                          List.map (fn (c, v) => (c, Rational.fromIntInf v)) (Array.sub (zRows, i)))
                      in
                        rowsArrayToCsr (D.rational, n, n, qRows)
                      end
                val qLu = markowitzLu qMat
              in
                if #rank qLu < n then
                  E.fail E.SingularMatrix "dixonSolve: matrix is singular"
                else
                  tryPrime (primeIdx + 1)
              end
            else
              tryPrime (primeIdx + 1)
          else
            let
              val fOpsP = requireExactField ("dixonSolve", pf)
              fun solveCol (bZ : IntInf.int vector) : Rational.t vector option =
                if Vector.foldl (fn (v, acc) => acc andalso v = intInfZero) true bZ then
                  SOME (Vector.tabulate (n, fn _ => Rational.zero))
                else
                  let
                    val bNum = hadamardNumForCol bZ
                    val targetM = IntInf.* (intInfTwo, IntInf.* (bNum, bDenom))
                    fun countSteps (mAcc, k) =
                      if IntInf.> (mAcc, targetM) then k
                      else countSteps (IntInf.* (mAcc, p), k + 1)
                    val kMax = Int.max (1, countSteps (intInfOne, 0))
                    val xLift = Array.array (n, intInfZero)
                    val rVec = Array.tabulate (n, fn i => Vector.sub (bZ, i))

                    fun tryReconstruct (mCur : IntInf.int, uBoundOpt : IntInf.int option)
                        : Rational.t vector option =
                      let
                        val out = Array.array (n, Rational.zero)
                        fun loop j =
                          if j >= n then SOME (Array.vector out)
                          else
                            case rationalReconstruct (Array.sub (xLift, j), mCur, uBoundOpt) of
                              NONE => NONE
                            | SOME q => (Array.update (out, j, q); loop (j + 1))
                      in
                        case loop 0 of
                          NONE => NONE
                        | SOME xQ => if verifySolution (xQ, bZ) then SOME xQ else NONE
                      end

                    fun liftStep (step : int, pPow : IntInf.int, nextCheckpoint : int) : Rational.t vector option =
                      if step >= kMax then
                        tryReconstruct (pPow, SOME bNum)
                      else
                        let
                          val cVec = Vector.tabulate (n, fn i => IntInf.mod (Array.sub (rVec, i), p))
                          val dVec = solveLuCol (fOpsP, lu, cVec, n)
                          val dArr = Array.tabulate (n, fn i => Vector.sub (dVec, i))
                          val () =
                            let
                              fun updX j =
                                if j >= n then ()
                                else (Array.update (xLift, j,
                                        IntInf.+ (Array.sub (xLift, j), IntInf.* (pPow, Array.sub (dArr, j))));
                                      updX (j + 1))
                            in
                              updX 0
                            end
                          val pPow' = IntInf.* (pPow, p)
                          val ad = zMatVec dArr
                          val allZeroR = ref true
                          val () =
                            let
                              fun updR i =
                                if i >= n then ()
                                else
                                  let
                                    val diff = IntInf.- (Array.sub (rVec, i), Array.sub (ad, i))
                                    val nxt = IntInf.quot (diff, p)
                                  in
                                    if nxt <> intInfZero then allZeroR := false else ();
                                    Array.update (rVec, i, nxt);
                                    updR (i + 1)
                                  end
                            in
                              updR 0
                            end
                          val step' = step + 1
                        in
                          if !allZeroR then
                            let
                              val xQ = Vector.tabulate (n, fn j => Rational.fromIntInf (Array.sub (xLift, j)))
                            in
                              if verifySolution (xQ, bZ) then SOME xQ
                              else tryReconstruct (pPow', SOME bNum)
                            end
                          else if step' = nextCheckpoint andalso step' < kMax then
                            (case tryReconstruct (pPow', NONE) of
                               SOME xQ => SOME xQ
                             | NONE => liftStep (step', pPow', Int.min (kMax, nextCheckpoint * 2)))
                          else
                            liftStep (step', pPow', nextCheckpoint)
                        end
                  in
                    liftStep (0, intInfOne, Int.min (kMax, 4))
                  end

              fun solveAllCols (c, accRev) =
                if c >= nCols then SOME (Vector.fromList (List.rev accRev))
                else
                  case solveCol (Vector.sub (zBCols, c)) of
                    NONE => NONE
                  | SOME xQ => solveAllCols (c + 1, xQ :: accRev)
            in
              case solveAllCols (0, []) of
                SOME cols => cols
              | NONE =>
                  if primeIdx >= 8 then
                    E.fail E.SingularMatrix "dixonSolve: failed exact verification after prime retries"
                  else
                    tryPrime (primeIdx + 1)
            end
        end
    in
      if n = 0 orelse nCols = 0 then Vector.tabulate (nCols, fn _ => Vector.fromList [])
      else
        let val _ = maxFill
        in tryPrime 0 end
    end

  fun dixonSolve (a : M.q_t, b : T.q_t) : T.q_t =
    let
      val () =
        if D.id (M.dtype a) <> D.Rational then
          E.fail E.InvalidDtype ("dixonSolve: expected rational matrix, got " ^ D.name (M.dtype a))
        else if T.dtypeId b <> D.Rational then
          E.fail E.InvalidDtype ("dixonSolve: expected rational vector, got " ^ D.name (T.dtype b))
        else ()
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail E.NotSquare
            ("dixonSolve: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
        else ()
      val fOpsQ = requireExactField ("dixonSolve", D.rational)
    in
      case T.shape b of
        [mb] =>
          if mb <> n then
            E.fail E.DimensionMismatch
              ("dixonSolve: vector length " ^ Int.toString mb ^ " <> " ^ Int.toString n)
          else if n = 0 then
            T.zeros D.rational [0]
          else
            let
              val (_, _, qRows, _) = extractCleanCsr (D.rational, fOpsQ, a)
              val (zRows, zBCols) = clearRowDenominators (n, n, qRows, Vector.fromList [T.toVector b])
              val xCols = dixonSolveCore (n, zRows, zBCols, SOME a)
            in
              T.fromVector D.rational ([n], Vector.sub (xCols, 0))
            end
      | [mb, k] =>
          if mb <> n then
            E.fail E.DimensionMismatch
              ("dixonSolve: rhs rows " ^ Int.toString mb ^ " <> " ^ Int.toString n)
          else if n = 0 orelse k = 0 then
            T.zeros D.rational [n, k]
          else
            let
              val (_, _, qRows, _) = extractCleanCsr (D.rational, fOpsQ, a)
              val bFlat = T.toVector b
              val qBCols = Vector.tabulate (k, fn c =>
                Vector.tabulate (n, fn r => Vector.sub (bFlat, r * k + c)))
              val (zRows, zBCols) = clearRowDenominators (n, n, qRows, qBCols)
              val xCols = dixonSolveCore (n, zRows, zBCols, SOME a)
              val xFlat = Vector.tabulate (n * k, fn idx =>
                Vector.sub (Vector.sub (xCols, idx mod k), idx div k))
            in
              T.fromVector D.rational ([n, k], xFlat)
            end
      | _ =>
          E.fail E.DimensionMismatch
            ("dixonSolve: expected rank-1 or rank-2 right-hand side, got rank "
             ^ Int.toString (T.rank b))
    end

  fun dixonSolveInt (a : M.z_t, b : T.z_t) : T.q_t =
    let
      val () =
        if D.id (M.dtype a) <> D.IntInf then
          E.fail E.InvalidDtype ("dixonSolveInt: expected intinf matrix, got " ^ D.name (M.dtype a))
        else if T.dtypeId b <> D.IntInf then
          E.fail E.InvalidDtype ("dixonSolveInt: expected intinf vector, got " ^ D.name (T.dtype b))
        else ()
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail E.NotSquare
            ("dixonSolveInt: expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
        else ()
      fun extractZCsr () =
        let
          val csr = M.toCsr a
          val rp = M.rowPtr csr
          val ci = M.colIdx csr
          val vals = M.values csr
          val zRows = Array.array (n, [])
          fun loop r =
            if r >= n then ()
            else
              let
                val lo = Vector.sub (rp, r)
                val hi = Vector.sub (rp, r + 1)
                fun gather (k, acc) =
                  if k < lo then acc
                  else
                    let val v = Vector.sub (vals, k)
                    in
                      if v = intInfZero then gather (k - 1, acc)
                      else gather (k - 1, (Vector.sub (ci, k), v) :: acc)
                    end
              in
                Array.update (zRows, r, gather (hi - 1, []));
                loop (r + 1)
              end
          val () = loop 0
        in
          zRows
        end
    in
      case T.shape b of
        [mb] =>
          if mb <> n then
            E.fail E.DimensionMismatch
              ("dixonSolveInt: vector length " ^ Int.toString mb ^ " <> " ^ Int.toString n)
          else if n = 0 then
            T.zeros D.rational [0]
          else
            let
              val zRows = extractZCsr ()
              val xCols = dixonSolveCore (n, zRows, Vector.fromList [T.toVector b], NONE)
            in
              T.fromVector D.rational ([n], Vector.sub (xCols, 0))
            end
      | [mb, k] =>
          if mb <> n then
            E.fail E.DimensionMismatch
              ("dixonSolveInt: rhs rows " ^ Int.toString mb ^ " <> " ^ Int.toString n)
          else if n = 0 orelse k = 0 then
            T.zeros D.rational [n, k]
          else
            let
              val zRows = extractZCsr ()
              val bFlat = T.toVector b
              val zBCols = Vector.tabulate (k, fn c =>
                Vector.tabulate (n, fn r => Vector.sub (bFlat, r * k + c)))
              val xCols = dixonSolveCore (n, zRows, zBCols, NONE)
              val xFlat = Vector.tabulate (n * k, fn idx =>
                Vector.sub (Vector.sub (xCols, idx mod k), idx div k))
            in
              T.fromVector D.rational ([n, k], xFlat)
            end
      | _ =>
          E.fail E.DimensionMismatch
            ("dixonSolveInt: expected rank-1 or rank-2 right-hand side, got rank "
             ^ Int.toString (T.rank b))
    end
end
