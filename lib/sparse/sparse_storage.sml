(* Internal value storage abstraction, algebraic traits, Rademacher PRNG helper,
   and IntInf-safe limit validation for `lib/sparse`. *)
structure SparseStorage =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits

  datatype 'a storage =
      SReal64 of RealVector.vector
    | SC128 of RealVector.vector
    | SBytes of Word8Vector.vector
    | SBoxed of 'a vector

  datatype 'a mut_storage =
      MReal64 of RealArray.array
    | MC128 of RealArray.array
    | MBytes of Word8Array.array
    | MBoxed of 'a array

  type 'a alg_ops = {
    zero : 'a,
    one : 'a,
    add : 'a * 'a -> 'a,
    sub : 'a * 'a -> 'a,
    mul : 'a * 'a -> 'a,
    neg : 'a -> 'a,
    conj : 'a -> 'a,
    eq : 'a * 'a -> bool,
    isZero : 'a -> bool,
    isFinite : 'a -> bool,
    absReal : 'a -> real,
    toString : 'a -> string
  }

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun sameId (a : D.dtype_id, b : D.dtype_id) : bool =
    case (a, b) of
      (D.Boxed x, D.Boxed y) => #id x = #id y
    | (D.Boxed _, _) => false
    | (_, D.Boxed _) => false
    | _ => a = b

  fun checkSameDtype (dt1 : 'a D.dtype, dt2 : 'b D.dtype) : unit =
    if sameId (D.id dt1, D.id dt2) then ()
    else E.fail (E.InvalidDtype,
      ("dtype mismatch: " ^ D.name dt1 ^ " vs " ^ D.name dt2))

  fun hypot (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val bb = Real.abs b
    in
      if not (Real.isFinite aa) orelse not (Real.isFinite bb) then
        if Real.isNan aa orelse Real.isNan bb then Real.posInf - Real.posInf
        else Real.posInf
      else if aa < bb then
        if Real.== (bb, 0.0) then 0.0
        else let val r = aa / bb in bb * Math.sqrt (1.0 + r * r) end
      else
        if Real.== (aa, 0.0) then 0.0
        else let val r = bb / aa in aa * Math.sqrt (1.0 + r * r) end
    end

  (* ---- IntInf-Safe Limit Validation ---- *)

  fun validateDim (lim : L.t) (name : string) (d : int) : unit =
    let
      val () = L.validate lim
    in
      if d < 0 then
        E.fail (E.DimensionMismatch, ("negative " ^ name ^ ": " ^ Int.toString d))
      else if d > #maxDim lim then
        E.fail (E.LimitExceeded,
          (name ^ " " ^ Int.toString d ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
      else ()
    end

  fun validateShape (lim : L.t) (nrows : int, ncols : int) : unit =
    (validateDim lim "rows" nrows;
     validateDim lim "cols" ncols)

  fun validateNnz (lim : L.t) (n : int) : unit =
    let
      val () = L.validate lim
    in
      if n < 0 then
        E.fail (E.InvalidFormat, ("negative nnz: " ^ Int.toString n))
      else if n > #maxNnz lim then
        E.fail (E.LimitExceeded,
          ("nnz " ^ Int.toString n ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
      else ()
    end

  fun validateNnzInf (lim : L.t) (n : IntInf.int) : int =
    let
      val () = L.validate lim
    in
      if n < IntInf.fromInt 0 then
        E.fail (E.InvalidFormat, ("negative nnz: " ^ IntInf.toString n))
      else if IntInf.> (n, IntInf.fromInt (#maxNnz lim)) orelse IntInf.> (n, maxIntInf) then
        E.fail (E.LimitExceeded,
          ("nnz " ^ IntInf.toString n ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
      else
        IntInf.toInt n
    end

  fun validateBlockSize (lim : L.t) (br : int, bc : int) : unit =
    let
      val () = L.validate lim
    in
      if br <= 0 orelse bc <= 0 then
        E.fail (E.InvalidOption,
          ("blockShape must be positive, got (" ^ Int.toString br ^ ", " ^ Int.toString bc ^ ")"))
      else if br > #maxBlockSize lim orelse bc > #maxBlockSize lim then
        E.fail (E.LimitExceeded,
          ("blockShape (" ^ Int.toString br ^ ", " ^ Int.toString bc
           ^ ") exceeds maxBlockSize " ^ Int.toString (#maxBlockSize lim)))
      else ()
    end

  fun elemBytesForId (id : D.dtype_id) : int =
    case D.itemSize id of
      SOME b => b
    | NONE => 8

  fun validateDenseBytes (lim : L.t) (dt : 'a D.dtype) (nrows : int, ncols : int) : int =
    let
      val () = validateShape lim (nrows, ncols)
      val count = IntInf.* (IntInf.fromInt nrows, IntInf.fromInt ncols)
      val bytes = IntInf.* (count, IntInf.fromInt (elemBytesForId (D.id dt)))
    in
      if IntInf.> (bytes, #maxDenseBytes lim) then
        E.fail (E.LimitExceeded,
          ("dense materialization of " ^ IntInf.toString bytes
           ^ " bytes exceeds maxDenseBytes " ^ IntInf.toString (#maxDenseBytes lim)))
      else if IntInf.> (count, maxIntInf) then
        E.fail (E.LimitExceeded, "dense element count exceeds int range")
      else
        IntInf.toInt count
    end

  fun validateFiniteTol (tol : real) : unit =
    if not (Real.isFinite tol) orelse tol < 0.0 then
      E.fail (E.InvalidOption, ("tolerance must be finite and non-negative, got " ^ Real.toString tol))
    else ()

  (* ---- Rademacher PRNG Helper ---- *)

  fun rademacher (g : Random.gen) : real * Random.gen =
    let
      val (b, g') = Random.bool g
    in
      (if b then ~1.0 else 1.0, g')
    end

  (* ---- Storage Length, Allocation & Bulk Conversions ---- *)

  fun itemBytes (dt : 'a D.dtype) : int =
    case D.itemSize (D.id dt) of
      SOME s => s
    | NONE => 0

  fun length (dt : 'a D.dtype) (st : 'a storage) : int =
    case st of
      SReal64 rv => RealVector.length rv
    | SC128 rv => RealVector.length rv div 2
    | SBytes bv =>
        let
          val sz = itemBytes dt
        in
          if sz = 0 then 0 else Word8Vector.length bv div sz
        end
    | SBoxed v => Vector.length v

  fun empty (dt : 'a D.dtype) : 'a storage =
    case D.id dt of
      D.F64 => SReal64 (RealVector.fromList [])
    | D.C128 => SC128 (RealVector.fromList [])
    | id =>
        if D.isUnboxed id then SBytes (Word8Vector.fromList [])
        else SBoxed (Vector.fromList [])

  fun fromVector (dt : 'a D.dtype) (v : 'a vector) : 'a storage =
    let
      val n = Vector.length v
    in
      if n = 0 then empty dt
      else
        case D.id dt of
          D.F64 =>
            let
              val t = T.fromVector dt ([n], v)
            in
              case DT.pack t of
                DT.F64 tf => SReal64 (T.toRealVector tf)
              | _ => E.fail (E.InvalidDtype, "internal F64 pack mismatch")
            end
        | D.C128 =>
            let
              val t = T.fromVector dt ([n], v)
            in
              case DT.pack t of
                DT.C128 tc =>
                  let
                    val cv = T.toVector tc
                    val arr = RealArray.array (2 * n, 0.0)
                    fun loop i =
                      if i >= n then ()
                      else
                        let
                          val {re, im} = Vector.sub (cv, i)
                        in
                          RealArray.update (arr, 2 * i, re);
                          RealArray.update (arr, 2 * i + 1, im);
                          loop (i + 1)
                        end
                    val () = loop 0
                  in
                    SC128 (RealArray.vector arr)
                  end
              | _ => E.fail (E.InvalidDtype, "internal C128 pack mismatch")
            end
        | id =>
            if D.isUnboxed id then
              SBytes (T.toCompactBytes (T.fromVector dt ([n], v)))
            else
              SBoxed v
    end

  fun fromList (dt : 'a D.dtype) (xs : 'a list) : 'a storage =
    fromVector dt (Vector.fromList xs)

  fun fromRealVector (rv : RealVector.vector) : real storage = SReal64 rv

  fun toRealVector (dt : 'a D.dtype) (st : 'a storage) : RealVector.vector =
    case (D.id dt, st) of
      (D.F64, SReal64 rv) => rv
    | _ => E.fail (E.InvalidDtype, ("expected float64 storage, got " ^ D.name dt))

  fun toC128Vector (rv : RealVector.vector) : D.complex128 vector =
    let
      val n = RealVector.length rv div 2
    in
      Vector.tabulate (n, fn i =>
        {re = RealVector.sub (rv, 2 * i), im = RealVector.sub (rv, 2 * i + 1)})
    end

  fun toVector (dt : 'a D.dtype) (st : 'a storage) : 'a vector =
    let
      val n = length dt st
    in
      if n = 0 then Vector.fromList []
      else
        case st of
          SReal64 rv =>
            T.toVector (DT.unpackExn dt (DT.F64 (T.fromRealVector ([n], rv))))
        | SC128 rv =>
            let
              val cv = toC128Vector rv
              val tc = T.fromVector D.c128 ([n], cv)
            in
              T.toVector (DT.unpackExn dt (DT.C128 tc))
            end
        | SBytes bv =>
            T.toVector (T.fromBytes dt {shape = [n], order = T.COrder, bytes = bv})
        | SBoxed v => v
    end

  fun toTensor1D (dt : 'a D.dtype) (st : 'a storage) : 'a T.t =
    let
      val n = length dt st
    in
      if n = 0 then T.zeros dt [0]
      else
        case st of
          SReal64 rv =>
            DT.unpackExn dt (DT.F64 (T.fromRealVector ([n], rv)))
        | SC128 rv =>
            let
              val cv = toC128Vector rv
              val tc = T.fromVector D.c128 ([n], cv)
            in
              DT.unpackExn dt (DT.C128 tc)
            end
        | SBytes bv =>
            T.fromBytes dt {shape = [n], order = T.COrder, bytes = bv}
        | SBoxed v =>
            T.fromVector dt ([n], v)
    end

  fun fromTensorFlat (t : 'a T.t) : 'a storage =
    let
      val dt = T.dtype t
      val n = T.size t
    in
      if n = 0 then empty dt
      else
        case D.id dt of
          D.F64 =>
            (case DT.pack t of
               DT.F64 tf => SReal64 (T.toRealVector tf)
             | _ => E.fail (E.InvalidDtype, "internal F64 pack mismatch"))
        | D.C128 =>
            (case DT.pack t of
               DT.C128 tc =>
                 let
                   val cv = T.toVector tc
                   val arr = RealArray.array (2 * n, 0.0)
                   fun loop i =
                     if i >= n then ()
                     else
                       let
                         val {re, im} = Vector.sub (cv, i)
                       in
                         RealArray.update (arr, 2 * i, re);
                         RealArray.update (arr, 2 * i + 1, im);
                         loop (i + 1)
                       end
                   val () = loop 0
                 in
                   SC128 (RealArray.vector arr)
                 end
             | _ => E.fail (E.InvalidDtype, "internal C128 pack mismatch"))
        | id =>
            if D.isUnboxed id then SBytes (T.toCompactBytes t)
            else SBoxed (T.toVector t)
    end

  fun sub (dt : 'a D.dtype) (st : 'a storage, i : int) : 'a =
    case st of
      SReal64 rv =>
        let
          val r = RealVector.sub (rv, i)
          val t = T.fromRealVector ([1], RealVector.tabulate (1, fn _ => r))
        in
          T.item (DT.unpackExn dt (DT.F64 t))
        end
    | SC128 rv =>
        let
          val z = {re = RealVector.sub (rv, 2 * i), im = RealVector.sub (rv, 2 * i + 1)}
          val t = T.fromVector D.c128 ([1], Vector.fromList [z])
        in
          T.item (DT.unpackExn dt (DT.C128 t))
        end
    | SBytes bv =>
        let
          val sz = itemBytes dt
          val slice = Word8Vector.tabulate (sz, fn k => Word8Vector.sub (bv, i * sz + k))
        in
          T.item (T.fromBytes dt {shape = [1], order = T.COrder, bytes = slice})
        end
    | SBoxed v => Vector.sub (v, i)

  fun sliceIndices (dt : 'a D.dtype) (st : 'a storage, idxs : int list) : 'a storage =
    let
      val k = List.length idxs
    in
      if k = 0 then empty dt
      else
        case st of
          SReal64 rv =>
            let
              val arr = RealArray.array (k, 0.0)
              fun loop (_, []) = ()
                | loop (p, idx :: rest) =
                    (RealArray.update (arr, p, RealVector.sub (rv, idx)); loop (p + 1, rest))
              val () = loop (0, idxs)
            in
              SReal64 (RealArray.vector arr)
            end
        | SC128 rv =>
            let
              val arr = RealArray.array (2 * k, 0.0)
              fun loop (_, []) = ()
                | loop (p, idx :: rest) =
                    (RealArray.update (arr, 2 * p, RealVector.sub (rv, 2 * idx));
                     RealArray.update (arr, 2 * p + 1, RealVector.sub (rv, 2 * idx + 1));
                     loop (p + 1, rest))
              val () = loop (0, idxs)
            in
              SC128 (RealArray.vector arr)
            end
        | SBytes bv =>
            let
              val sz = itemBytes dt
              val arr = Word8Array.array (k * sz, 0w0)
              fun loop (_, []) = ()
                | loop (p, idx :: rest) =
                    let
                      val srcOff = idx * sz
                      val dstOff = p * sz
                      fun cp j =
                        if j >= sz then ()
                        else (Word8Array.update (arr, dstOff + j, Word8Vector.sub (bv, srcOff + j));
                              cp (j + 1))
                    in
                      cp 0;
                      loop (p + 1, rest)
                    end
              val () = loop (0, idxs)
            in
              SBytes (Word8Array.vector arr)
            end
        | SBoxed v =>
            SBoxed (Vector.fromList (List.map (fn idx => Vector.sub (v, idx)) idxs))
    end

  fun sliceRange (dt : 'a D.dtype) (st : 'a storage, lo : int, hi : int) : 'a storage =
    let
      val k = hi - lo
    in
      if k <= 0 then empty dt
      else
        case st of
          SReal64 rv =>
            SReal64 (RealVector.tabulate (k, fn j => RealVector.sub (rv, lo + j)))
        | SC128 rv =>
            SC128 (RealVector.tabulate (2 * k, fn j => RealVector.sub (rv, 2 * lo + j)))
        | SBytes bv =>
            let
              val sz = itemBytes dt
            in
              SBytes (Word8Vector.tabulate (k * sz, fn j => Word8Vector.sub (bv, lo * sz + j)))
            end
        | SBoxed v =>
            SBoxed (Vector.tabulate (k, fn j => Vector.sub (v, lo + j)))
    end

  fun checkedIntMul (label : string, a : int, b : int) : int =
    let
      val prod = IntInf.* (IntInf.fromInt a, IntInf.fromInt b)
    in
      if IntInf.> (prod, maxIntInf) then
        E.fail (E.LimitExceeded, (label ^ " allocation size exceeds int range"))
      else IntInf.toInt prod
    end

  fun concat (dt : 'a D.dtype) (sts : 'a storage list) : 'a storage =
    let
      val totalInf =
        List.foldl (fn (s, acc) => IntInf.+ (acc, IntInf.fromInt (length dt s)))
          (IntInf.fromInt 0) sts
      val total =
        if IntInf.> (totalInf, maxIntInf) then
          E.fail (E.LimitExceeded, "concat storage length exceeds int range")
        else IntInf.toInt totalInf
    in
      if total = 0 then empty dt
      else
        case D.id dt of
          D.F64 =>
            let
              val arr = RealArray.array (total, 0.0)
              fun loop ([], _) = ()
                | loop (SReal64 rv :: rest, pos) =
                    let
                      val n = RealVector.length rv
                      fun cp i =
                        if i >= n then ()
                        else (RealArray.update (arr, pos + i, RealVector.sub (rv, i)); cp (i + 1))
                    in
                      cp 0;
                      loop (rest, pos + n)
                    end
                | loop _ = E.fail (E.InvalidDtype, "storage mismatch in concat")
              val () = loop (sts, 0)
            in
              SReal64 (RealArray.vector arr)
            end
        | D.C128 =>
            let
              val total2 = checkedIntMul ("concat C128", total, 2)
              val arr = RealArray.array (total2, 0.0)
              fun loop ([], _) = ()
                | loop (SC128 rv :: rest, pos) =
                    let
                      val n2 = RealVector.length rv
                      fun cp i =
                        if i >= n2 then ()
                        else (RealArray.update (arr, pos + i, RealVector.sub (rv, i)); cp (i + 1))
                    in
                      cp 0;
                      loop (rest, pos + n2)
                    end
                | loop _ = E.fail (E.InvalidDtype, "storage mismatch in concat")
              val () = loop (sts, 0)
            in
              SC128 (RealArray.vector arr)
            end
        | id =>
            if D.isUnboxed id then
              let
                val sz = itemBytes dt
                val totalBytes = checkedIntMul ("concat bytes", total, sz)
                val arr = Word8Array.array (totalBytes, 0w0)
                fun loop ([], _) = ()
                  | loop (SBytes bv :: rest, pos) =
                      let
                        val nb = Word8Vector.length bv
                        val () = Word8Array.copyVec {src = bv, dst = arr, di = pos}
                      in
                        loop (rest, pos + nb)
                      end
                  | loop _ = E.fail (E.InvalidDtype, "storage mismatch in concat")
                val () = loop (sts, 0)
              in
                SBytes (Word8Array.vector arr)
              end
            else
              let
                val vecs =
                  List.map
                    (fn SBoxed v => v
                      | _ => E.fail (E.InvalidDtype, "storage mismatch in concat"))
                    sts
              in
                SBoxed (Vector.concat vecs)
              end
    end

  (* ---- Mutable Storage Operations ---- *)

  fun mutAlloc (dt : 'a D.dtype) (n : int, fill : 'a) : 'a mut_storage =
    case D.id dt of
      D.F64 =>
        let
          val t = T.fromVector dt ([1], Vector.fromList [fill])
          val r = case DT.pack t of DT.F64 tf => T.item tf | _ => 0.0
        in
          MReal64 (RealArray.array (n, r))
        end
    | D.C128 =>
        let
          val n2 = checkedIntMul ("mutAlloc C128", n, 2)
          val t = T.fromVector dt ([1], Vector.fromList [fill])
          val {re, im} = case DT.pack t of DT.C128 tc => T.item tc | _ => {re = 0.0, im = 0.0}
          val arr = RealArray.array (n2, 0.0)
          fun loop i =
            if i >= n then ()
            else (RealArray.update (arr, 2 * i, re);
                  RealArray.update (arr, 2 * i + 1, im);
                  loop (i + 1))
          val () = loop 0
        in
          MC128 arr
        end
    | id =>
        if D.isUnboxed id then
          let
            val sz = itemBytes dt
            val nBytes = checkedIntMul ("mutAlloc bytes", n, sz)
            val oneBytes = T.toCompactBytes (T.fromVector dt ([1], Vector.fromList [fill]))
            val arr = Word8Array.array (nBytes, 0w0)
            fun isAllZero j =
              if j >= sz then true
              else Word8Vector.sub (oneBytes, j) = 0w0 andalso isAllZero (j + 1)
          in
            if isAllZero 0 then MBytes arr
            else
              let
                fun loop i =
                  if i >= n then ()
                  else (Word8Array.copyVec {src = oneBytes, dst = arr, di = i * sz}; loop (i + 1))
              in
                loop 0;
                MBytes arr
              end
          end
        else
          MBoxed (Array.array (n, fill))

  fun mutZero (dt : 'a D.dtype) (n : int) : 'a mut_storage =
    case D.id dt of
      D.F64 => MReal64 (RealArray.array (n, 0.0))
    | D.C128 => MC128 (RealArray.array (checkedIntMul ("mutZero C128", n, 2), 0.0))
    | id =>
        if D.isUnboxed id then
          MBytes (Word8Array.array (checkedIntMul ("mutZero bytes", n, itemBytes dt), 0w0))
        else
          MBoxed (Array.array (n, D.zeroOf dt))

  fun mutLength (dt : 'a D.dtype) (ms : 'a mut_storage) : int =
    case ms of
      MReal64 a => RealArray.length a
    | MC128 a => RealArray.length a div 2
    | MBytes a =>
        let
          val sz = itemBytes dt
        in
          if sz = 0 then 0 else Word8Array.length a div sz
        end
    | MBoxed a => Array.length a

  fun mutFreeze (ms : 'a mut_storage) : 'a storage =
    case ms of
      MReal64 a => SReal64 (RealArray.vector a)
    | MC128 a => SC128 (RealArray.vector a)
    | MBytes a => SBytes (Word8Array.vector a)
    | MBoxed a => SBoxed (Array.vector a)

  fun mutThaw (dt : 'a D.dtype) (st : 'a storage) : 'a mut_storage =
    case st of
      SReal64 rv =>
        let
          val a = RealArray.array (RealVector.length rv, 0.0)
          val () = RealArray.copyVec {src = rv, dst = a, di = 0}
        in
          MReal64 a
        end
    | SC128 rv =>
        let
          val a = RealArray.array (RealVector.length rv, 0.0)
          val () = RealArray.copyVec {src = rv, dst = a, di = 0}
        in
          MC128 a
        end
    | SBytes bv =>
        let
          val a = Word8Array.array (Word8Vector.length bv, 0w0)
          val () = Word8Array.copyVec {src = bv, dst = a, di = 0}
        in
          MBytes a
        end
    | SBoxed v =>
        let
          val n = Vector.length v
          val a = Array.array (n, D.zeroOf dt)
          val () = Array.copyVec {src = v, dst = a, di = 0}
        in
          MBoxed a
        end

  fun mutCopyAt (dt : 'a D.dtype) (src : 'a storage, srcIdx : int, dst : 'a mut_storage, dstIdx : int) : unit =
    case (src, dst) of
      (SReal64 rv, MReal64 a) => RealArray.update (a, dstIdx, RealVector.sub (rv, srcIdx))
    | (SC128 rv, MC128 a) =>
        (RealArray.update (a, 2 * dstIdx, RealVector.sub (rv, 2 * srcIdx));
         RealArray.update (a, 2 * dstIdx + 1, RealVector.sub (rv, 2 * srcIdx + 1)))
    | (SBytes bv, MBytes a) =>
        let
          val sz = itemBytes dt
          val sOff = srcIdx * sz
          val dOff = dstIdx * sz
          fun loop j =
            if j >= sz then ()
            else (Word8Array.update (a, dOff + j, Word8Vector.sub (bv, sOff + j)); loop (j + 1))
        in
          loop 0
        end
    | (SBoxed v, MBoxed a) => Array.update (a, dstIdx, Vector.sub (v, srcIdx))
    | _ => E.fail (E.InvalidDtype, "storage mismatch in mutCopyAt")

  (* ---- Elementwise Inspection (Zero, Finite, Magnitude, Conjugation) ---- *)

  fun boolAlgOps (dt : 'a D.dtype) : 'a alg_ops =
    let
      val z = D.zeroOf dt
      val o1 = T.item (DT.unpackExn dt (DT.Bool (T.full D.bool ([1], true))))
      fun toB x =
        case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
          DT.Bool tb => T.item tb
        | _ => false
      fun ofB b = if b then o1 else z
    in
      {
        zero = z,
        one = o1,
        add = fn (a, b) => ofB (toB a orelse toB b),
        sub = fn (a, b) => ofB (toB a <> toB b),
        mul = fn (a, b) => ofB (toB a andalso toB b),
        neg = fn a => a,
        conj = fn a => a,
        eq = fn (a, b) => toB a = toB b,
        isZero = fn a => not (toB a),
        isFinite = fn _ => true,
        absReal = fn a => if toB a then 1.0 else 0.0,
        toString = D.formatElem dt
      }
    end

  fun mkRingAlgOps (dt : 'a D.dtype) (r : 'a D.ring_ops) : 'a alg_ops =
    let
      val id = D.id dt
      val fOpt = D.fieldOps dt
      val isZeroFn =
        case fOpt of
          SOME f => #isZero f
        | NONE => (fn x => #eq r (x, #zero r))
      val conjFn : 'a -> 'a =
        case id of
          D.C128 =>
            (fn x =>
              let
                val t = T.fromVector dt ([1], Vector.fromList [x])
              in
                T.item (T.conj t)
              end)
        | D.C64 =>
            (fn x =>
              let
                val t = T.fromVector dt ([1], Vector.fromList [x])
              in
                T.item (T.conj t)
              end)
        | _ => (fn x => x)
      val isFiniteFn : 'a -> bool =
        case id of
          D.F64 =>
            (fn x =>
              case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
                DT.F64 tf => Real.isFinite (T.item tf)
              | _ => true)
        | D.F32 =>
            (fn x =>
              case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
                DT.F32 tf => Real.isFinite (Real32.toLarge (T.item tf))
              | _ => true)
        | D.F16 =>
            (fn x =>
              case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
                DT.F16 tf => D.Float16.isFinite (T.item tf)
              | _ => true)
        | D.BF16 =>
            (fn x =>
              case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
                DT.BF16 tf => D.BFloat16.isFinite (T.item tf)
              | _ => true)
        | D.C128 =>
            (fn x =>
              case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
                DT.C128 tc =>
                  let val {re, im} = T.item tc
                  in Real.isFinite re andalso Real.isFinite im end
              | _ => true)
        | D.C64 =>
            (fn x =>
              case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
                DT.C64 tc =>
                  let val {re, im} = T.item tc
                  in Real.isFinite (Real32.toLarge re) andalso Real.isFinite (Real32.toLarge im) end
              | _ => true)
        | _ => (fn _ => true)
      val absFn : 'a -> real =
        case fOpt of
          SOME f =>
            (case #abs f of
               SOME ab => ab
             | NONE => (fn x => if #isZero f x then 0.0 else 1.0))
        | NONE =>
            if D.isInt id then
              (fn x =>
                let
                  val t = T.fromVector dt ([1], Vector.fromList [x])
                  val f = T.cast D.f64 t
                in
                  case DT.pack f of
                    DT.F64 tf => Real.abs (T.item tf)
                  | _ => 0.0
                end)
            else
              (fn x => if #eq r (x, #zero r) then 0.0 else 1.0)
    in
      {
        zero = #zero r,
        one = #one r,
        add = #add r,
        sub = #sub r,
        mul = #mul r,
        neg = #neg r,
        conj = conjFn,
        eq = #eq r,
        isZero = isZeroFn,
        isFinite = isFiniteFn,
        absReal = absFn,
        toString = #toString r
      }
    end

  fun algOps (dt : 'a D.dtype) : 'a alg_ops =
    case D.ringOps dt of
      SOME r => mkRingAlgOps dt r
    | NONE =>
        if D.id dt = D.Bool then boolAlgOps dt
        else
          let
            val z = D.zeroOf dt
            val eqFn =
              case D.ordOps dt of
                SOME ord => #eq ord
              | NONE => (fn _ => false)
          in
            {
              zero = z,
              one = z,
              add = fn _ => E.fail (E.InvalidDtype, ("dtype " ^ D.name dt ^ " has no ring addition")),
              sub = fn _ => E.fail (E.InvalidDtype, ("dtype " ^ D.name dt ^ " has no ring subtraction")),
              mul = fn _ => E.fail (E.InvalidDtype, ("dtype " ^ D.name dt ^ " has no ring multiplication")),
              neg = fn _ => E.fail (E.InvalidDtype, ("dtype " ^ D.name dt ^ " has no ring negation")),
              conj = fn x => x,
              eq = eqFn,
              isZero = fn x => eqFn (x, z),
              isFinite = fn _ => true,
              absReal = fn x => if eqFn (x, z) then 0.0 else 1.0,
              toString = D.formatElem dt
            }
          end

  fun makeIsZeroAt (dt : 'a D.dtype) : 'a storage * int -> bool =
    case D.id dt of
      D.F64 =>
        (fn (SReal64 rv, i) => Real.== (RealVector.sub (rv, i), 0.0)
          | _ => E.fail (E.InvalidDtype, "storage mismatch in isZeroAt"))
    | D.C128 =>
        (fn (SC128 rv, i) =>
            Real.== (RealVector.sub (rv, 2 * i), 0.0)
            andalso Real.== (RealVector.sub (rv, 2 * i + 1), 0.0)
          | _ => E.fail (E.InvalidDtype, "storage mismatch in isZeroAt"))
    | id =>
        if D.isUnboxed id then
          (fn (SBytes bv, i) =>
              (case id of
                 D.F32 => Real.== (BinaryFloat.getF32LE (bv, i * 4), 0.0)
               | D.F16 =>
                   let val f = D.Float16.fromBits (Word16.fromInt (Binary.getU16LE (bv, i * 2)))
                   in Real.== (D.Float16.toReal f, 0.0) end
               | D.BF16 =>
                   let val f = D.BFloat16.fromBits (Word16.fromInt (Binary.getU16LE (bv, i * 2)))
                   in Real.== (D.BFloat16.toReal f, 0.0) end
               | D.C64 =>
                   Real.== (BinaryFloat.getF32LE (bv, i * 8), 0.0)
                   andalso Real.== (BinaryFloat.getF32LE (bv, i * 8 + 4), 0.0)
               | D.I64 => Binary.getI64LE (bv, i * 8) = IntInf.fromInt 0
               | D.I32 => Binary.getI32LE (bv, i * 4) = Int32.fromInt 0
               | D.I16 => Binary.getI16LE (bv, i * 2) = 0
               | D.I8 => Binary.getI8 (bv, i) = 0
               | D.U64 => Binary.getU64LE (bv, i * 8) = IntInf.fromInt 0
               | D.U32 => Binary.getU32LE (bv, i * 4) = Word32.fromInt 0
               | D.U16 => Binary.getU16LE (bv, i * 2) = 0
               | D.U8 => Binary.getU8 (bv, i) = 0
               | D.Bool => Word8Vector.sub (bv, i) = 0w0
               | _ => false)
            | _ => E.fail (E.InvalidDtype, "storage mismatch in isZeroAt"))
        else
          let
            val isZ = #isZero (algOps dt)
          in
            fn (SBoxed v, i) => isZ (Vector.sub (v, i))
             | _ => E.fail (E.InvalidDtype, "storage mismatch in isZeroAt")
          end

  fun isZeroAt (dt : 'a D.dtype) (st : 'a storage, i : int) : bool =
    makeIsZeroAt dt (st, i)

  fun makeAbsRealAt (dt : 'a D.dtype) : 'a storage * int -> real =
    case D.id dt of
      D.F64 =>
        (fn (SReal64 rv, i) => Real.abs (RealVector.sub (rv, i))
          | _ => E.fail (E.InvalidDtype, "storage mismatch in absRealAt"))
    | D.C128 =>
        (fn (SC128 rv, i) =>
            hypot (RealVector.sub (rv, 2 * i), RealVector.sub (rv, 2 * i + 1))
          | _ => E.fail (E.InvalidDtype, "storage mismatch in absRealAt"))
    | id =>
        if D.isUnboxed id then
          (fn (SBytes bv, i) =>
              (case id of
                 D.F32 => Real.abs (BinaryFloat.getF32LE (bv, i * 4))
               | D.F16 =>
                   Real.abs (D.Float16.toReal (D.Float16.fromBits (Word16.fromInt (Binary.getU16LE (bv, i * 2)))))
               | D.BF16 =>
                   Real.abs (D.BFloat16.toReal (D.BFloat16.fromBits (Word16.fromInt (Binary.getU16LE (bv, i * 2)))))
               | D.C64 =>
                   hypot (BinaryFloat.getF32LE (bv, i * 8), BinaryFloat.getF32LE (bv, i * 8 + 4))
               | D.I64 => Real.fromLargeInt (IntInf.abs (Binary.getI64LE (bv, i * 8)))
               | D.I32 => Real.fromLargeInt (IntInf.abs (Int32.toLarge (Binary.getI32LE (bv, i * 4))))
               | D.I16 => Real.fromInt (Int.abs (Binary.getI16LE (bv, i * 2)))
               | D.I8 => Real.fromInt (Int.abs (Binary.getI8 (bv, i)))
               | D.U64 => Real.fromLargeInt (Binary.getU64LE (bv, i * 8))
               | D.U32 => Real.fromLargeInt (Word32.toLargeInt (Binary.getU32LE (bv, i * 4)))
               | D.U16 => Real.fromInt (Binary.getU16LE (bv, i * 2))
               | D.U8 => Real.fromInt (Binary.getU8 (bv, i))
               | D.Bool => if Word8Vector.sub (bv, i) = 0w0 then 0.0 else 1.0
               | _ => 0.0)
            | _ => E.fail (E.InvalidDtype, "storage mismatch in absRealAt"))
        else
          let
            val absR = #absReal (algOps dt)
          in
            fn (SBoxed v, i) => absR (Vector.sub (v, i))
             | _ => E.fail (E.InvalidDtype, "storage mismatch in absRealAt")
          end

  fun absRealAt (dt : 'a D.dtype) (st : 'a storage, i : int) : real =
    makeAbsRealAt dt (st, i)

  fun makeIntInfAtOpt (dt : 'a D.dtype) : ('a storage * int -> IntInf.int) option =
    case D.id dt of
      D.I64 => SOME (fn (SBytes bv, i) => Binary.getI64LE (bv, i * 8) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.I32 => SOME (fn (SBytes bv, i) => Int32.toLarge (Binary.getI32LE (bv, i * 4)) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.I16 => SOME (fn (SBytes bv, i) => IntInf.fromInt (Binary.getI16LE (bv, i * 2)) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.I8 => SOME (fn (SBytes bv, i) => IntInf.fromInt (Binary.getI8 (bv, i)) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.U64 => SOME (fn (SBytes bv, i) => Binary.getU64LE (bv, i * 8) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.U32 => SOME (fn (SBytes bv, i) => Word32.toLargeInt (Binary.getU32LE (bv, i * 4)) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.U16 => SOME (fn (SBytes bv, i) => IntInf.fromInt (Binary.getU16LE (bv, i * 2)) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.U8 => SOME (fn (SBytes bv, i) => IntInf.fromInt (Binary.getU8 (bv, i)) | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | D.IntInf =>
        SOME (fn (st, i) =>
          case DT.pack (T.fromVector dt ([1], Vector.fromList [sub dt (st, i)])) of
            DT.IntInf ti => T.item ti
          | _ => E.fail (E.InvalidDtype, "storage mismatch"))
    | _ => NONE

  fun isFiniteAt (dt : 'a D.dtype) (st : 'a storage, i : int) : bool =
    case (D.id dt, st) of
      (D.F64, SReal64 rv) => Real.isFinite (RealVector.sub (rv, i))
    | (D.C128, SC128 rv) =>
        Real.isFinite (RealVector.sub (rv, 2 * i))
        andalso Real.isFinite (RealVector.sub (rv, 2 * i + 1))
    | (id, SBytes bv) =>
        (case id of
           D.F32 => Real.isFinite (BinaryFloat.getF32LE (bv, i * 4))
         | D.F16 =>
             D.Float16.isFinite (D.Float16.fromBits (Word16.fromInt (Binary.getU16LE (bv, i * 2))))
         | D.BF16 =>
             D.BFloat16.isFinite (D.BFloat16.fromBits (Word16.fromInt (Binary.getU16LE (bv, i * 2))))
         | D.C64 =>
             Real.isFinite (BinaryFloat.getF32LE (bv, i * 8))
             andalso Real.isFinite (BinaryFloat.getF32LE (bv, i * 8 + 4))
         | _ => true)
    | _ => true

  fun checkFiniteStorage (dt : 'a D.dtype) (st : 'a storage) : unit =
    let
      val n = length dt st
      fun loop i =
        if i >= n then ()
        else if isFiniteAt dt (st, i) then loop (i + 1)
        else E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in sparse data")
    in
      loop 0
    end

  fun checkFiniteRealVec (rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
        else E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in float64 vector")
    in
      loop 0
    end

  fun checkFiniteTensor (t : 'a T.t) : unit =
    let
      val dt = T.dtype t
      val id = D.id dt
    in
      if D.isFloat id orelse D.isComplex id then
        checkFiniteStorage dt (fromTensorFlat (T.contiguous t))
      else ()
    end

  fun conjStorage (dt : 'a D.dtype) (st : 'a storage) : 'a storage =
    case (D.id dt, st) of
      (D.C128, SC128 rv) =>
        let
          val n2 = RealVector.length rv
        in
          SC128 (RealVector.tabulate (n2, fn k =>
            if k mod 2 = 0 then RealVector.sub (rv, k) else ~ (RealVector.sub (rv, k))))
        end
    | (D.C64, SBytes bv) =>
        let
          val n = Word8Vector.length bv div 8
          val arr = Word8Array.array (n * 8, 0w0)
          val () = Word8Array.copyVec {src = bv, dst = arr, di = 0}
          fun loop i =
            if i >= n then ()
            else
              let
                val im = BinaryFloat.getF32LE (bv, i * 8 + 4)
              in
                BinaryFloat.setF32LE (arr, i * 8 + 4, ~im);
                loop (i + 1)
              end
          val () = loop 0
        in
          SBytes (Word8Array.vector arr)
        end
    | _ => st

  fun negStorage (dt : 'a D.dtype) (st : 'a storage) : 'a storage =
    let
      val n = length dt st
    in
      if n = 0 then st
      else
        case st of
          SReal64 rv => SReal64 (RealVector.map Real.~ rv)
        | SC128 rv => SC128 (RealVector.map Real.~ rv)
        | _ =>
            let
              val t = toTensor1D dt st
            in
              fromTensorFlat (T.neg t)
              handle TensorError.TensorError {message, ...} =>
                E.fail (E.InvalidDtype, message)
            end
    end

  fun scaleStorage (dt : 'a D.dtype) (alpha : 'a, st : 'a storage) : 'a storage =
    let
      val n = length dt st
    in
      if n = 0 then st
      else
        case (D.id dt, st) of
          (D.F64, SReal64 rv) =>
            let
              val a =
                case DT.pack (T.fromVector dt ([1], Vector.fromList [alpha])) of
                  DT.F64 tf => T.item tf
                | _ => 0.0
            in
              SReal64 (RealVector.map (fn x => a * x) rv)
            end
        | (D.C128, SC128 rv) =>
            let
              val {re = ar, im = ai} =
                case DT.pack (T.fromVector dt ([1], Vector.fromList [alpha])) of
                  DT.C128 tc => T.item tc
                | _ => {re = 0.0, im = 0.0}
              val out = RealArray.array (RealVector.length rv, 0.0)
              fun loop i =
                if i >= n then ()
                else
                  let
                    val br = RealVector.sub (rv, 2 * i)
                    val bi = RealVector.sub (rv, 2 * i + 1)
                  in
                    RealArray.update (out, 2 * i, ar * br - ai * bi);
                    RealArray.update (out, 2 * i + 1, ar * bi + ai * br);
                    loop (i + 1)
                  end
              val () = loop 0
            in
              SC128 (RealArray.vector out)
            end
        | (D.Bool, SBytes _) =>
            let
              val b =
                case DT.pack (T.fromVector dt ([1], Vector.fromList [alpha])) of
                  DT.Bool tb => T.item tb
                | _ => false
            in
              if b then st
              else SBytes (Word8Vector.tabulate (n, fn _ => 0w0))
            end
        | _ =>
            let
              val t = toTensor1D dt st
              val s = T.scalar dt alpha
            in
              fromTensorFlat (T.mul (s, t))
              handle TensorError.TensorError {message, ...} =>
                E.fail (E.InvalidDtype, message)
            end
    end

  fun castStorage (srcDt : 'a D.dtype) (dstDt : 'b D.dtype) (st : 'a storage) : 'b storage =
    if sameId (D.id srcDt, D.id dstDt) then
      let
        val n = length srcDt st
      in
        if n = 0 then empty dstDt
        else
          fromTensorFlat (DT.unpackExn dstDt (DT.pack (toTensor1D srcDt st)))
          handle TensorError.TensorError {message, ...} =>
            E.fail (E.InvalidDtype, message)
      end
    else
      let
        val n = length srcDt st
      in
        if n = 0 then empty dstDt
        else
          fromTensorFlat (T.cast dstDt (toTensor1D srcDt st))
          handle TensorError.TensorError {message, ...} =>
            E.fail (E.InvalidDtype, message)
      end

  fun storageAdd (dt : 'a D.dtype) (stA : 'a storage, iA : int, stB : 'a storage, iB : int) : 'a =
    let
      val ops = algOps dt
    in
      #add ops (sub dt (stA, iA), sub dt (stB, iB))
    end

  fun unwrapF64Val (dt : 'a D.dtype) (x : 'a) : real =
    case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
      DT.F64 tf => T.item tf
    | _ => E.fail (E.InvalidDtype, ("expected float64, got " ^ D.name dt))

  fun wrapF64Val (dt : 'a D.dtype) (r : real) : 'a =
    T.item (DT.unpackExn dt (DT.F64 (T.fromRealVector ([1], RealVector.fromList [r]))))

  fun unwrapC128Val (dt : 'a D.dtype) (x : 'a) : D.complex128 =
    case DT.pack (T.fromVector dt ([1], Vector.fromList [x])) of
      DT.C128 tc => T.item tc
    | _ => E.fail (E.InvalidDtype, ("expected complex128, got " ^ D.name dt))

  fun wrapC128Val (dt : 'a D.dtype) (z : D.complex128) : 'a =
    T.item (DT.unpackExn dt (DT.C128 (T.fromVector D.c128 ([1], Vector.fromList [z]))))

  fun unwrapF64Store (dt : 'a D.dtype) (st : 'a storage) : RealVector.vector =
    case (D.id dt, st) of
      (D.F64, SReal64 rv) => rv
    | _ => E.fail (E.InvalidDtype, ("expected float64 storage, got " ^ D.name dt))

  fun unwrapC128Store (dt : 'a D.dtype) (st : 'a storage) : RealVector.vector =
    case (D.id dt, st) of
      (D.C128, SC128 rv) => rv
    | _ => E.fail (E.InvalidDtype, ("expected complex128 storage, got " ^ D.name dt))

  (* ---- Strict Scientific Text Scalar Parsers & Range Validators ---- *)

  val minI64Inf : IntInf.int = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w63))
  val maxI64Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w63), IntInf.fromInt 1)
  val maxI64W64 : Word64.word = Word64.fromLargeInt maxI64Inf
  val minI32Inf : IntInf.int = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w31))
  val maxI32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w31), IntInf.fromInt 1)
  val maxU32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)
  val maxU64Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 1)

  fun isNonFiniteRealToken (tok : string) : bool =
    let
      val lower = String.map Char.toLower tok
    in
      lower = "nan" orelse lower = "+nan" orelse lower = "-nan"
      orelse lower = "inf" orelse lower = "+inf" orelse lower = "-inf"
      orelse lower = "infinity" orelse lower = "+infinity" orelse lower = "-infinity"
    end

  (* Strict scientific float parser working around Basis Real.scan rejecting
     trailing-dot forms ("1.e5", "1.") and ignoring trailing garbage ("1.5abc"). *)
  fun parseStrictReal (label : string) (allowD : bool) (allowFortranMissingE : bool) (tok : string) : real =
    let
      val n = String.size tok
      val () = if n = 0 then E.fail (E.InvalidFormat, ("empty " ^ label ^ " real token")) else ()
      val () =
        if isNonFiniteRealToken tok then
          E.fail (E.NonFiniteInput, ("non-finite value in " ^ label ^ " input: '" ^ tok ^ "'"))
        else ()
      fun failBad () =
        E.fail (E.InvalidFormat, ("invalid real token in " ^ label ^ " input: '" ^ tok ^ "'"))
      fun scanDigits (i : int) : int =
        if i < n andalso Char.isDigit (String.sub (tok, i)) then scanDigits (i + 1)
        else i
      val (isNeg, p0) =
        case String.sub (tok, 0) of
          #"-" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      val intEnd = scanDigits p0
      val (fracStart, fracEnd, pAfterMant) =
        if intEnd < n andalso String.sub (tok, intEnd) = #"." then
          let val fe = scanDigits (intEnd + 1)
          in (intEnd + 1, fe, fe) end
        else (intEnd, intEnd, intEnd)
      val hasMantDigits = (intEnd > p0) orelse (fracEnd > fracStart)
      val () = if not hasMantDigits then failBad () else ()
      val (expSignOpt, expStart, expEnd) =
        if pAfterMant >= n then (NONE, n, n)
        else
          let
            val c = String.sub (tok, pAfterMant)
          in
            if c = #"e" orelse c = #"E" orelse (allowD andalso (c = #"d" orelse c = #"D")) then
              let
                val p1 = pAfterMant + 1
                val (eNeg, p2) =
                  if p1 < n andalso String.sub (tok, p1) = #"-" then (true, p1 + 1)
                  else if p1 < n andalso String.sub (tok, p1) = #"+" then (false, p1 + 1)
                  else (false, p1)
                val ee = scanDigits p2
              in
                if ee <= p2 then failBad ()
                else (SOME eNeg, p2, ee)
              end
            else if allowFortranMissingE andalso (c = #"+" orelse c = #"-") then
              let
                val eNeg = (c = #"-")
                val p2 = pAfterMant + 1
                val ee = scanDigits p2
              in
                if ee <= p2 then failBad ()
                else (SOME eNeg, p2, ee)
              end
            else failBad ()
          end
      val () = if expEnd <> n then failBad () else ()
      val signStr = if isNeg then "-" else ""
      val intStr = if intEnd > p0 then String.substring (tok, p0, intEnd - p0) else "0"
      val fracStr = if fracEnd > fracStart then String.substring (tok, fracStart, fracEnd - fracStart) else "0"
      val expStr =
        case expSignOpt of
          NONE => ""
        | SOME eNeg =>
            "e" ^ (if eNeg then "-" else "") ^ String.substring (tok, expStart, expEnd - expStart)
      val norm = signStr ^ intStr ^ "." ^ fracStr ^ expStr
    in
      case Real.scan Substring.getc (Substring.full norm) of
        SOME (r, rem) =>
          if not (Substring.isEmpty rem) then failBad ()
          else if Real.isFinite r then r
          else E.fail (E.NonFiniteInput, ("non-finite value in " ^ label ^ " input: '" ^ tok ^ "'"))
      | NONE => failBad ()
    end

  fun parseStrictSignedIntInf (label : string) (tok : string) : IntInf.int =
    let
      val n = String.size tok
      val () = if n = 0 then E.fail (E.InvalidFormat, ("empty " ^ label ^ " integer token")) else ()
      val (isNeg, start) =
        case String.sub (tok, 0) of
          #"-" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      val () =
        if start >= n then
          E.fail (E.InvalidFormat, ("invalid integer token in " ^ label ^ " input: '" ^ tok ^ "'"))
        else ()
      fun chk i =
        if i >= n then ()
        else if Char.isDigit (String.sub (tok, i)) then chk (i + 1)
        else E.fail (E.InvalidFormat, ("invalid integer token in " ^ label ^ " input: '" ^ tok ^ "'"))
      val () = chk start
    in
      case IntInf.fromString (String.extract (tok, start, NONE)) of
        SOME v => if isNeg then IntInf.~ v else v
      | NONE => E.fail (E.InvalidFormat, ("invalid integer token in " ^ label ^ " input: '" ^ tok ^ "'"))
    end

  fun checkIntRangeForDtype (dt : 'a D.dtype) (tok : string) (z : IntInf.int) : unit =
    let
      val (lo, hi) =
        case D.id dt of
          D.I8 => (IntInf.fromInt ~128, IntInf.fromInt 127)
        | D.I16 => (IntInf.fromInt ~32768, IntInf.fromInt 32767)
        | D.I32 => (minI32Inf, maxI32Inf)
        | D.I64 => (minI64Inf, maxI64Inf)
        | D.U8 => (IntInf.fromInt 0, IntInf.fromInt 255)
        | D.U16 => (IntInf.fromInt 0, IntInf.fromInt 65535)
        | D.U32 => (IntInf.fromInt 0, maxU32Inf)
        | D.U64 => (IntInf.fromInt 0, maxU64Inf)
        | _ => (z, z)
    in
      if IntInf.< (z, lo) orelse IntInf.> (z, hi) then
        E.fail (E.InvalidFormat, ("integer out of range for " ^ D.name dt ^ ": '" ^ tok ^ "'"))
      else ()
    end
end
