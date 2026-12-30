(* Unboxed `Word8Vector`-backed strided N-dimensional FITS array container
   (`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`, unsigned conventions,
   O(1) slicing, scoped mutable buffer, robust image statistics, and zero-copy
   raw byte descriptor for future `lib/tensor` handoff).

   Implements: FITS_ARRAY *)
structure FitsArray :> FITS_ARRAY =
struct
  datatype bitpix =
      U8
    | I16
    | I32
    | I64
    | F32
    | F64

  type scaling = {
    bscale : real,
    bzero : real,
    blank : Int64.int option
  }

  type t = {
    bitpix : bitpix,
    shape : int list,
    stridesBytes : int list,
    offsetBytes : int,
    length : int,
    scaling : scaling,
    bytes : Word8Vector.vector
  }

  type stats = {
    validCount : int,
    nanOrBlankCount : int,
    minVal : real,
    maxVal : real,
    mean : real,
    stdDev : real,
    median : real,
    madStd : real
  }

  val unitScaling : scaling = {bscale = 1.0, bzero = 0.0, blank = NONE}
  val u16Scaling : scaling = {bscale = 1.0, bzero = 32768.0, blank = NONE}
  val u32Scaling : scaling = {bscale = 1.0, bzero = 2147483648.0, blank = NONE}

  val nanReal : real = Real.posInf - Real.posInf

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  fun bitpixToInt bp =
    case bp of
      U8 => 8
    | I16 => 16
    | I32 => 32
    | I64 => 64
    | F32 => ~32
    | F64 => ~64

  fun bitpixFromInt n =
    case n of
      8 => SOME U8
    | 16 => SOME I16
    | 32 => SOME I32
    | 64 => SOME I64
    | ~32 => SOME F32
    | ~64 => SOME F64
    | _ => NONE

  fun bytesPerElement bp =
    case bp of
      U8 => 1
    | I16 => 2
    | I32 => 4
    | I64 => 8
    | F32 => 4
    | F64 => 8

  fun validateScaling (ctx, sc : scaling) =
    if not (Real.isFinite (#bscale sc)) orelse not (Real.isFinite (#bzero sc)) then
      fail (AstroError.InvalidArgument, ctx, "bscale and bzero must be finite")
    else ()

  fun intInfFitsInt (n : IntInf.int) : bool =
    let
      val loOk =
        case Int.minInt of
          NONE => true
        | SOME m => IntInf.<= (Int.toLarge m, n)
      val hiOk =
        case Int.maxInt of
          NONE => true
        | SOME m => IntInf.<= (n, Int.toLarge m)
    in
      loOk andalso hiOk
    end

  fun computeCompactLayout (code, ctx, bp, shp) : int list * IntInf.int * IntInf.int =
    let
      val elemBytes = IntInf.fromInt (bytesPerElement bp)
      fun loop ([], _, accStrides, accElems) =
            (List.rev accStrides, accElems, IntInf.* (accElems, elemBytes))
        | loop (d :: ds, strideInf, accStrides, accElems) =
            if d < 0 then
              fail (AstroError.InvalidArgument, ctx, "shape dimensions must be non-negative")
            else if not (intInfFitsInt strideInf) then
              fail (code, ctx, "axis byte stride overflows Int.int")
            else
              let
                val s = IntInf.toInt strideInf
                val dInf = IntInf.fromInt d
                val nextStride = IntInf.* (strideInf, dInf)
                val nextElems = IntInf.* (accElems, dInf)
              in
                loop (ds, nextStride, s :: accStrides, nextElems)
              end
    in
      case shp of
        [] => ([], IntInf.fromInt 0, IntInf.fromInt 0)
      | _ => loop (shp, elemBytes, [], IntInf.fromInt 1)
    end

  fun swap64 (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val () =
        if n mod 8 <> 0 then
          fail (AstroError.FormatError, "FitsArray.swap64", "byte length is not a multiple of 8")
        else ()
      val arr = Word8Array.array (n, 0w0)
      fun loop i =
        if i >= n then ()
        else (
          Word8Array.update (arr, i,     Word8Vector.sub (v, i + 7));
          Word8Array.update (arr, i + 1, Word8Vector.sub (v, i + 6));
          Word8Array.update (arr, i + 2, Word8Vector.sub (v, i + 5));
          Word8Array.update (arr, i + 3, Word8Vector.sub (v, i + 4));
          Word8Array.update (arr, i + 4, Word8Vector.sub (v, i + 3));
          Word8Array.update (arr, i + 5, Word8Vector.sub (v, i + 2));
          Word8Array.update (arr, i + 6, Word8Vector.sub (v, i + 1));
          Word8Array.update (arr, i + 7, Word8Vector.sub (v, i));
          loop (i + 8)
        )
    in
      loop 0;
      Word8Array.vector arr
    end

  fun convertEndian (bp : bitpix, v : Word8Vector.vector) : Word8Vector.vector =
    case bp of
      U8 => v
    | I16 => Binary.swap16 v
    | I32 => Binary.swap32 v
    | F32 => Binary.swap32 v
    | I64 => swap64 v
    | F64 => swap64 v

  fun bitpixOf (a : t) = #bitpix a
  fun scalingOf (a : t) = #scaling a
  fun shape (a : t) = #shape a
  fun rank (a : t) = List.length (#shape a)
  fun length (a : t) = #length a
  fun stridesBytes (a : t) = #stridesBytes a

  fun isCompact (a : t) : bool =
    if #offsetBytes a <> 0 then false
    else if #length a = 0 then
      Word8Vector.length (#bytes a) = 0
    else
      let
        val (compactStrides, _, totalBytesInf) =
          computeCompactLayout (AstroError.InvalidArgument, "FitsArray.isCompact", #bitpix a, #shape a)
        fun eqList ([], []) = true
          | eqList (x :: xs, y :: ys) = x = y andalso eqList (xs, ys)
          | eqList _ = false
      in
        eqList (#stridesBytes a, compactStrides)
        andalso IntInf.fromInt (Word8Vector.length (#bytes a)) = totalBytesInf
      end

  fun empty (bp : bitpix) : t = {
    bitpix = bp,
    shape = [],
    stridesBytes = [],
    offsetBytes = 0,
    length = 0,
    scaling = unitScaling,
    bytes = Word8Vector.fromList []
  }

  fun fromNativeBytes {bitpix = bp, shape = shp, scaling = sc, bytes = v} : t =
    let
      val ctx = "FitsArray.fromNativeBytes"
      val () = validateScaling (ctx, sc)
      val (strides, elemsInf, totalBytesInf) =
        computeCompactLayout (AstroError.InvalidArgument, ctx, bp, shp)
      val () =
        if not (intInfFitsInt elemsInf) then
          fail (AstroError.LimitExceeded, ctx, "element count overflows Int.int")
        else if IntInf.fromInt (Word8Vector.length v) <> totalBytesInf then
          fail (AstroError.InvalidArgument, ctx, "byte buffer length does not match bitpix and shape")
        else ()
    in
      {
        bitpix = bp,
        shape = shp,
        stridesBytes = strides,
        offsetBytes = 0,
        length = IntInf.toInt elemsInf,
        scaling = sc,
        bytes = v
      }
    end

  fun fromBigEndianBytes (lim : AstroLimits.t) {bitpix = bp, shape = shp, scaling = sc, bytes = v} : t =
    let
      val ctx = "FitsArray.fromBigEndianBytes"
      val () = AstroLimits.validate lim
      val () = validateScaling (ctx, sc)
      val r = List.length shp
      val () =
        if r > #maxAxes lim then
          fail (AstroError.LimitExceeded, ctx, "NAXIS rank exceeds limits.maxAxes")
        else ()
      fun checkDims ([], accElems) = accElems
        | checkDims (d :: ds, accElems) =
            if d < 0 then
              fail (AstroError.FormatError, ctx, "negative FITS axis dimension")
            else
              let
                val nextElems = IntInf.* (accElems, IntInf.fromInt d)
              in
                if nextElems > #maxElements lim then
                  fail (AstroError.LimitExceeded, ctx, "total element count exceeds limits.maxElements")
                else checkDims (ds, nextElems)
              end
      val elemsInf =
        case shp of
          [] => IntInf.fromInt 0
        | _ => checkDims (shp, IntInf.fromInt 1)
      val elemBytes = bytesPerElement bp
      val totalBytesInf = IntInf.* (elemsInf, IntInf.fromInt elemBytes)
      val () =
        if totalBytesInf > #maxFileBytes lim then
          fail (AstroError.LimitExceeded, ctx, "array byte size exceeds limits.maxFileBytes")
        else if totalBytesInf > IntInf.fromInt Word8Vector.maxLen then
          fail (AstroError.LimitExceeded, ctx, "array byte size exceeds Word8Vector.maxLen")
        else if not (intInfFitsInt elemsInf) then
          fail (AstroError.LimitExceeded, ctx, "element count overflows Int.int")
        else if IntInf.fromInt (Word8Vector.length v) <> totalBytesInf then
          fail (AstroError.FormatError, ctx, "wire byte length does not match bitpix and shape")
        else ()
      val (strides, _, _) = computeCompactLayout (AstroError.LimitExceeded, ctx, bp, shp)
      val nativeBytes = convertEndian (bp, v)
    in
      {
        bitpix = bp,
        shape = shp,
        stridesBytes = strides,
        offsetBytes = 0,
        length = IntInf.toInt elemsInf,
        scaling = sc,
        bytes = nativeBytes
      }
    end

  fun rawDescriptor (a : t) = {
    bitpix = #bitpix a,
    shape = #shape a,
    stridesBytes = #stridesBytes a,
    offsetBytes = #offsetBytes a,
    bytes = #bytes a
  }

  (* ---- Low-level Native Element Readers & Writers ---- *)

  fun readRawInt64At (bp : bitpix, bytes : Word8Vector.vector, off : int) : Int64.int =
    case bp of
      U8 => Int64.fromInt (Word8.toInt (Word8Vector.sub (bytes, off)))
    | I16 => Int64.fromInt (Binary.getI16LE (bytes, off))
    | I32 => Int64.fromLarge (Int32.toLarge (Binary.getI32LE (bytes, off)))
    | I64 => Int64.fromLarge (Binary.getI64LE (bytes, off))
    | F32 => fail (AstroError.InvalidArgument, "FitsArray.getRawInt64", "float F32 array has no raw integer value")
    | F64 => fail (AstroError.InvalidArgument, "FitsArray.getRawInt64", "float F64 array has no raw integer value")

  fun readPhysicalAt (bp : bitpix, sc : scaling, bytes : Word8Vector.vector, off : int) : real option =
    case bp of
      U8 =>
        let
          val raw = Int64.fromInt (Word8.toInt (Word8Vector.sub (bytes, off)))
        in
          case #blank sc of
            SOME b => if b = raw then NONE else SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
          | NONE => SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
        end
    | I16 =>
        let
          val raw = Int64.fromInt (Binary.getI16LE (bytes, off))
        in
          case #blank sc of
            SOME b => if b = raw then NONE else SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
          | NONE => SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
        end
    | I32 =>
        let
          val raw = Int64.fromLarge (Int32.toLarge (Binary.getI32LE (bytes, off)))
        in
          case #blank sc of
            SOME b => if b = raw then NONE else SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
          | NONE => SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
        end
    | I64 =>
        let
          val raw = Int64.fromLarge (Binary.getI64LE (bytes, off))
        in
          case #blank sc of
            SOME b => if b = raw then NONE else SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
          | NONE => SOME (#bzero sc + #bscale sc * Real.fromLargeInt (Int64.toLarge raw))
        end
    | F32 =>
        let
          val v = BinaryFloat.getF32LE (bytes, off)
        in
          if Real.isNan v then NONE
          else
            let val phys = #bzero sc + #bscale sc * v
            in if Real.isNan phys then NONE else SOME phys end
        end
    | F64 =>
        let
          val v = BinaryFloat.getF64LE (bytes, off)
        in
          if Real.isNan v then NONE
          else
            let val phys = #bzero sc + #bscale sc * v
            in if Real.isNan phys then NONE else SOME phys end
        end

  fun readPhysicalRealAt (bp : bitpix, sc : scaling, bytes : Word8Vector.vector, off : int) : real =
    case readPhysicalAt (bp, sc, bytes, off) of
      SOME v => v
    | NONE => nanReal

  fun resolveOffset (ctx, shp : int list, strides : int list, baseOff : int, idx : int list) : int =
    let
      fun loop ([], [], [], off) = off
        | loop (d :: ds, s :: ss, i :: is, off) =
            if i < 0 orelse i >= d then
              fail (AstroError.OutOfRange, ctx, "coordinate index out of bounds")
            else
              loop (ds, ss, is, off + i * s)
        | loop _ =
            fail (AstroError.InvalidArgument, ctx, "coordinate rank mismatch")
    in
      loop (shp, strides, idx, baseOff)
    end

  fun getRawInt64 (a : t, idx : int list) : Int64.int =
    let
      val off = resolveOffset ("FitsArray.getRawInt64", #shape a, #stridesBytes a, #offsetBytes a, idx)
    in
      readRawInt64At (#bitpix a, #bytes a, off)
    end

  fun getPhysical (a : t, idx : int list) : real option =
    let
      val off = resolveOffset ("FitsArray.getPhysical", #shape a, #stridesBytes a, #offsetBytes a, idx)
    in
      readPhysicalAt (#bitpix a, #scaling a, #bytes a, off)
    end

  fun getPhysical2d (a : t, x : int, y : int) : real =
    case (#shape a, #stridesBytes a) of
      ([nx, ny], [s0, s1]) =>
        if x < 0 orelse x >= nx orelse y < 0 orelse y >= ny then
          fail (AstroError.OutOfRange, "FitsArray.getPhysical2d", "2D coordinate out of bounds")
        else
          readPhysicalRealAt (#bitpix a, #scaling a, #bytes a, #offsetBytes a + x * s0 + y * s1)
    | _ =>
        fail (AstroError.InvalidArgument, "FitsArray.getPhysical2d", "array must have rank 2")

  fun slice (a : t, ranges : (int * int * int) list) : t =
    let
      val ctx = "FitsArray.slice"
      fun loop ([], [], [], off, revShp, revStrides, elemsInf) =
            if not (intInfFitsInt elemsInf) then
              fail (AstroError.LimitExceeded, ctx, "sliced element count overflows Int.int")
            else
              {
                bitpix = #bitpix a,
                shape = List.rev revShp,
                stridesBytes = List.rev revStrides,
                offsetBytes = off,
                length = IntInf.toInt elemsInf,
                scaling = #scaling a,
                bytes = #bytes a
              }
        | loop (d :: ds, s :: ss, (start, stop, step) :: rs, off, revShp, revStrides, elemsInf) =
            if step = 0 then
              fail (AstroError.InvalidArgument, ctx, "slice step must be non-zero")
            else if step > 0 then
              if start < 0 orelse stop > d orelse start > stop then
                fail (AstroError.OutOfRange, ctx, "positive-step slice bounds out of range")
              else
                let
                  val stepInf = IntInf.fromInt step
                  val newDimInf =
                    if stop <= start then IntInf.fromInt 0
                    else IntInf.div (IntInf.+ (IntInf.- (IntInf.fromInt stop, IntInf.fromInt start),
                                               IntInf.- (stepInf, IntInf.fromInt 1)),
                                     stepInf)
                  val newDim = IntInf.toInt newDimInf
                  val newOffInf =
                    if newDim = 0 then IntInf.fromInt off
                    else IntInf.+ (IntInf.fromInt off, IntInf.* (IntInf.fromInt start, IntInf.fromInt s))
                  val newOff =
                    if intInfFitsInt newOffInf then IntInf.toInt newOffInf
                    else fail (AstroError.LimitExceeded, ctx, "sliced byte offset overflows Int.int")
                  val newStrideInf = IntInf.* (IntInf.fromInt s, stepInf)
                  val newStride =
                    if intInfFitsInt newStrideInf then IntInf.toInt newStrideInf
                    else if newDim <= 1 then s
                    else fail (AstroError.LimitExceeded, ctx, "sliced byte stride overflows Int.int")
                in
                  loop (ds, ss, rs, newOff, newDim :: revShp, newStride :: revStrides,
                        IntInf.* (elemsInf, newDimInf))
                end
            else
              let
                val stepInf = IntInf.fromInt step
                val negStepInf = IntInf.~ stepInf
              in
                if start = stop andalso start >= 0 andalso start <= d then
                  let
                    val newStrideInf = IntInf.* (IntInf.fromInt s, stepInf)
                    val newStride = if intInfFitsInt newStrideInf then IntInf.toInt newStrideInf else 0
                  in
                    loop (ds, ss, rs, off, 0 :: revShp, newStride :: revStrides, IntInf.fromInt 0)
                  end
                else if start < 0 orelse start >= d orelse stop < ~1 orelse stop > start then
                  fail (AstroError.OutOfRange, ctx, "negative-step slice bounds out of range")
                else
                  let
                    val newDimInf =
                      IntInf.div (IntInf.+ (IntInf.- (IntInf.fromInt start, IntInf.fromInt stop),
                                            IntInf.- (negStepInf, IntInf.fromInt 1)),
                                  negStepInf)
                    val newDim = IntInf.toInt newDimInf
                    val newOffInf = IntInf.+ (IntInf.fromInt off, IntInf.* (IntInf.fromInt start, IntInf.fromInt s))
                    val newOff =
                      if intInfFitsInt newOffInf then IntInf.toInt newOffInf
                      else fail (AstroError.LimitExceeded, ctx, "sliced byte offset overflows Int.int")
                    val newStrideInf = IntInf.* (IntInf.fromInt s, stepInf)
                    val newStride =
                      if intInfFitsInt newStrideInf then IntInf.toInt newStrideInf
                      else if newDim <= 1 then s
                      else fail (AstroError.LimitExceeded, ctx, "sliced byte stride overflows Int.int")
                  in
                    loop (ds, ss, rs, newOff, newDim :: revShp, newStride :: revStrides,
                          IntInf.* (elemsInf, newDimInf))
                  end
              end
        | loop _ =
            fail (AstroError.InvalidArgument, ctx, "slice range count does not match array rank")
    in
      case #shape a of
        [] =>
          (case ranges of
             [] => a
           | _ => fail (AstroError.InvalidArgument, ctx, "slice range count does not match rank 0"))
      | _ => loop (#shape a, #stridesBytes a, ranges, #offsetBytes a, [], [], IntInf.fromInt 1)
    end

  fun extractPlane2d (a : t, higherIdx : int list) : t =
    let
      val ctx = "FitsArray.extractPlane2d"
    in
      case (#shape a, #stridesBytes a) of
        (nx :: ny :: ds, sx :: sy :: ss) =>
          let
            val off = resolveOffset (ctx, ds, ss, #offsetBytes a, higherIdx)
            val elemsInf = IntInf.* (IntInf.fromInt nx, IntInf.fromInt ny)
            val () =
              if not (intInfFitsInt elemsInf) then
                fail (AstroError.LimitExceeded, ctx, "plane element count overflows Int.int")
              else ()
          in
            {
              bitpix = #bitpix a,
              shape = [nx, ny],
              stridesBytes = [sx, sy],
              offsetBytes = off,
              length = IntInf.toInt elemsInf,
              scaling = #scaling a,
              bytes = #bytes a
            }
          end
      | _ =>
          fail (AstroError.InvalidArgument, ctx, "extractPlane2d requires rank >= 2")
    end

  fun withScaling (sc : scaling, a : t) : t =
    let
      val () = validateScaling ("FitsArray.withScaling", sc)
    in
      {
        bitpix = #bitpix a,
        shape = #shape a,
        stridesBytes = #stridesBytes a,
        offsetBytes = #offsetBytes a,
        length = #length a,
        scaling = sc,
        bytes = #bytes a
      }
    end

  (* Iterate over elements in FITS order [NAXIS1, NAXIS2, ...] invoking f (linearIdx, byteOff). *)
  fun forEachOffset (a : t) (f : int * int -> unit) : unit =
    let
      val n = #length a
    in
      if n = 0 then ()
      else if isCompact a then
        let
          val elemBytes = bytesPerElement (#bitpix a)
          fun loop (i, off) =
            if i >= n then ()
            else (f (i, off); loop (i + 1, off + elemBytes))
        in
          loop (0, 0)
        end
      else
        let
          val linRef = ref 0
          (* Outer axes are at the tail of shape/strides in FITS order; recurse from outermost to innermost. *)
          val revShp = List.rev (#shape a)
          val revStrides = List.rev (#stridesBytes a)
          fun walk ([], [], off) =
                let
                  val i = !linRef
                in
                  f (i, off);
                  linRef := i + 1
                end
            | walk ([d], [s], off) =
                let
                  fun inner (k, curOff) =
                    if k >= d then ()
                    else
                      let
                        val i = !linRef
                      in
                        f (i, curOff);
                        linRef := i + 1;
                        inner (k + 1, curOff + s)
                      end
                in
                  inner (0, off)
                end
            | walk (d :: ds, s :: ss, off) =
                let
                  fun outer (k, curOff) =
                    if k >= d then ()
                    else (walk (ds, ss, curOff); outer (k + 1, curOff + s))
                in
                  outer (0, off)
                end
            | walk _ = ()
        in
          walk (revShp, revStrides, #offsetBytes a)
        end
    end

  fun toCompact (a : t) : t =
    if isCompact a then a
    else if #length a = 0 then
      let
        val (strides, _, _) =
          computeCompactLayout (AstroError.InvalidArgument, "FitsArray.toCompact", #bitpix a, #shape a)
      in
        {
          bitpix = #bitpix a,
          shape = #shape a,
          stridesBytes = strides,
          offsetBytes = 0,
          length = 0,
          scaling = #scaling a,
          bytes = Word8Vector.fromList []
        }
      end
    else
      let
        val ctx = "FitsArray.toCompact"
        val elemBytes = bytesPerElement (#bitpix a)
        val (strides, _, totalBytesInf) =
          computeCompactLayout (AstroError.InvalidArgument, ctx, #bitpix a, #shape a)
        val () =
          if totalBytesInf > IntInf.fromInt Word8Array.maxLen then
            fail (AstroError.LimitExceeded, ctx, "compact array byte size exceeds Word8Array.maxLen")
          else ()
        val totalBytes = IntInf.toInt totalBytesInf
        val dst = Word8Array.array (totalBytes, 0w0)
        val src = #bytes a
        fun copyOne (linIdx, srcOff) =
          let
            val dstOff = linIdx * elemBytes
            fun bLoop k =
              if k >= elemBytes then ()
              else (
                Word8Array.update (dst, dstOff + k, Word8Vector.sub (src, srcOff + k));
                bLoop (k + 1)
              )
          in
            bLoop 0
          end
      in
        forEachOffset a copyOne;
        {
          bitpix = #bitpix a,
          shape = #shape a,
          stridesBytes = strides,
          offsetBytes = 0,
          length = #length a,
          scaling = #scaling a,
          bytes = Word8Array.vector dst
        }
      end

  fun toBigEndianBytes (a : t) : Word8Vector.vector =
    let
      val c = toCompact a
    in
      convertEndian (#bitpix c, #bytes c)
    end

  fun toPhysicalReals (a : t) : real vector =
    let
      val n = #length a
      val bp = #bitpix a
      val sc = #scaling a
      val src = #bytes a
      val arr = Array.array (n, 0.0)
    in
      forEachOffset a (fn (i, off) =>
        Array.update (arr, i, readPhysicalRealAt (bp, sc, src, off)));
      Array.vector arr
    end

  (* ---- Statistics & Percentiles ---- *)

  fun collectFiniteSamples (a : t) =
    let
      val n = #length a
      val bp = #bitpix a
      val sc = #scaling a
      val src = #bytes a
      val vals = Array.array (n, 0.0)
      val validRef = ref 0
      val badRef = ref 0
      fun visit (_, off) =
        case readPhysicalAt (bp, sc, src, off) of
          NONE => badRef := !badRef + 1
        | SOME v =>
            if not (Real.isFinite v) then
              badRef := !badRef + 1
            else
              let
                val k = !validRef
              in
                Array.update (vals, k, v);
                validRef := k + 1
              end
    in
      forEachOffset a visit;
      {
        vals = vals,
        validCount = !validRef,
        nanOrBlankCount = !badRef
      }
    end

  fun sliceSummary (arr : real array, lo : int, hi : int) =
    let
      val k = hi - lo
    in
      if k <= 0 then
        {min = nanReal, max = nanReal, mean = nanReal, stdDev = nanReal, median = nanReal, mad = nanReal}
      else if k = 1 then
        let val x0 = Array.sub (arr, lo)
        in {min = x0, max = x0, mean = x0, stdDev = 0.0, median = x0, mad = 0.0} end
      else
        let
          val v = Vector.tabulate (k, fn i => Array.sub (arr, lo + i))
          val st = Stats.summarize v
          val popVar = #variance st * Real.fromInt (k - 1) / Real.fromInt k
          val popSd = Math.sqrt (Real.max (0.0, popVar))
        in
          {min = #min st, max = #max st, mean = #mean st, stdDev = popSd, median = #median st, mad = #mad st}
        end
    end

  fun computeStats (a : t) : stats =
    let
      val s = collectFiniteSamples a
      val k = #validCount s
    in
      if k = 0 then {
        validCount = 0,
        nanOrBlankCount = #nanOrBlankCount s,
        minVal = nanReal,
        maxVal = nanReal,
        mean = nanReal,
        stdDev = nanReal,
        median = nanReal,
        madStd = nanReal
      }
      else
        let
          val st = sliceSummary (#vals s, 0, k)
        in
          {
            validCount = k,
            nanOrBlankCount = #nanOrBlankCount s,
            minVal = #min st,
            maxVal = #max st,
            mean = #mean st,
            stdDev = #stdDev st,
            median = #median st,
            madStd = 1.4826 * #mad st
          }
        end
    end

  fun sigmaClipStats {sigmaLow, sigmaHigh, maxIters} (a : t) =
    let
      val ctx = "FitsArray.sigmaClipStats"
      val () =
        if not (Real.isFinite sigmaLow) orelse sigmaLow <= 0.0
           orelse not (Real.isFinite sigmaHigh) orelse sigmaHigh <= 0.0
           orelse maxIters < 0
        then
          fail (AstroError.InvalidArgument, ctx, "sigma thresholds must be positive and maxIters >= 0")
        else ()
      val s = collectFiniteSamples a
      val k = #validCount s
    in
      if k = 0 then
        {mean = nanReal, median = nanReal, stdDev = nanReal, count = 0}
      else
        let
          val vals = #vals s
          val () = ArraySort.sortSlice Real.compare (vals, 0, k)
          fun advanceLo (i, hi, thresh) =
            if i >= hi then hi
            else if Array.sub (vals, i) < thresh then advanceLo (i + 1, hi, thresh)
            else i
          fun retreatHi (lo, j, thresh) =
            if j <= lo then lo
            else if Array.sub (vals, j - 1) > thresh then retreatHi (lo, j - 1, thresh)
            else j
          fun sortedSliceStats (lo : int, hi : int) : {mean : real, median : real, stdDev : real} =
            let
              val m = hi - lo
              val med =
                if m mod 2 = 1 then Array.sub (vals, lo + m div 2)
                else 0.5 * Array.sub (vals, lo + m div 2 - 1) + 0.5 * Array.sub (vals, lo + m div 2)
              val maxAbs = Real.max (Real.abs (Array.sub (vals, lo)), Real.abs (Array.sub (vals, hi - 1)))
            in
              if Real.== (maxAbs, 0.0) then
                {mean = 0.0, median = med, stdDev = 0.0}
              else
                let
                  val (devScale, invDevScale) =
                    if maxAbs > 1.0e150 then (1.3407807929942597e154, 7.458340731200207e~155)
                    else (1.0, 1.0)
                  fun welford (i, cnt, meanAcc, m2Acc) =
                    if i >= hi then (meanAcc, m2Acc)
                    else
                      let
                        val x = Array.sub (vals, i) * invDevScale
                        val cnt' = cnt + 1
                        val delta = x - meanAcc
                        val mean' = meanAcc + delta / Real.fromInt cnt'
                        val delta2 = x - mean'
                      in
                        welford (i + 1, cnt', mean', m2Acc + delta * delta2)
                      end
                  val (mScaled, m2Scaled) = welford (lo, 0, 0.0, 0.0)
                  val mean = mScaled * devScale
                  val sd =
                    if m <= 1 then 0.0
                    else Math.sqrt (Real.max (0.0, m2Scaled / Real.fromInt (m - 1))) * devScale
                in
                  {mean = mean, median = med, stdDev = sd}
                end
            end
          fun iterate (iter, lo, hi) =
            if lo >= hi then
              {mean = nanReal, median = nanReal, stdDev = nanReal, count = 0}
            else
              let
                val st = sortedSliceStats (lo, hi)
                val med = #median st
                val mn = #mean st
                val sd = #stdDev st
              in
                if iter >= maxIters orelse sd <= 0.0 then
                  {mean = mn, median = med, stdDev = sd, count = hi - lo}
                else
                  let
                    val loThresh = med - sigmaLow * sd
                    val hiThresh = med + sigmaHigh * sd
                    val lo' = advanceLo (lo, hi, loThresh)
                    val hi' = retreatHi (lo', hi, hiThresh)
                  in
                    if lo' = lo andalso hi' = hi then
                      {mean = mn, median = med, stdDev = sd, count = hi - lo}
                    else
                      iterate (iter + 1, lo', hi')
                  end
              end
        in
          iterate (0, 0, k)
        end
    end

  fun percentiles (ps : real list, a : t) : real list =
    let
      val ctx = "FitsArray.percentiles"
      fun checkP p =
        if not (Real.isFinite p) orelse p < 0.0 orelse p > 100.0 then
          fail (AstroError.InvalidArgument, ctx, "percentile must be finite and in [0.0, 100.0]")
        else ()
      val () = List.app checkP ps
    in
      case ps of
        [] => []
      | _ =>
          let
            val s = collectFiniteSamples a
            val k = #validCount s
          in
            if k = 0 then
              List.map (fn _ => nanReal) ps
            else
              let
                val v = Vector.tabulate (k, fn i => Array.sub (#vals s, i))
                val probs = Vector.fromList (List.map (fn p => p / 100.0) ps)
                val qv = Stats.quantiles Stats.R7 (v, probs)
              in
                Vector.foldr op:: [] qv
              end
          end
    end

  (* ---- Native-Endian Mutable Writers & Buffer ---- *)

  fun clampToInt64 (ctx, lo : IntInf.int, hi : IntInf.int, r : real) : Int64.int =
    if not (Real.isFinite r) then
      fail (AstroError.InvalidArgument, ctx, "cannot convert non-finite real to integer BITPIX")
    else
      let
        val loReal = Real.fromLargeInt lo
        val hiReal = Real.fromLargeInt hi
      in
        if r <= loReal then Int64.fromLarge lo
        else if r >= hiReal then Int64.fromLarge hi
        else
          let
            val rounded = Real.toLargeInt IEEEReal.TO_NEAREST r
            val clamped =
              if IntInf.< (rounded, lo) then lo
              else if IntInf.> (rounded, hi) then hi
              else rounded
          in
            Int64.fromLarge clamped
          end
      end

  val minI8Inf = IntInf.fromInt 0
  val maxI8Inf = IntInf.fromInt 255
  val minI16Inf = IntInf.fromInt ~32768
  val maxI16Inf = IntInf.fromInt 32767
  val minI32Inf = IntInf.fromInt ~2147483648
  val maxI32Inf = IntInf.fromInt 2147483647
  val minI64Inf = Int64.toLarge (valOf Int64.minInt)
  val maxI64Inf = Int64.toLarge (valOf Int64.maxInt)

  fun writeRawInt64At (bp : bitpix, arr : Word8Array.array, off : int, v : Int64.int) : unit =
    case bp of
      U8 =>
        let
          val iv = Int64.toInt v handle Overflow => ~1
        in
          if iv < 0 orelse iv > 255 then
            fail (AstroError.OutOfRange, "FitsArray.Buffer.setRawInt64", "U8 value must be in 0..255")
          else
            Word8Array.update (arr, off, Word8.fromInt iv)
        end
    | I16 =>
        let
          val iv = Int64.toInt v handle Overflow => 40000
        in
          if iv < ~32768 orelse iv > 32767 then
            fail (AstroError.OutOfRange, "FitsArray.Buffer.setRawInt64", "I16 value must be in ~32768..32767")
          else
            Binary.setI16LE (arr, off, iv)
        end
    | I32 =>
        let
          val v32 = Int32.fromLarge (Int64.toLarge v)
            handle Overflow =>
              fail (AstroError.OutOfRange, "FitsArray.Buffer.setRawInt64", "I32 value out of range")
        in
          Binary.setI32LE (arr, off, v32)
        end
    | I64 => Binary.setI64LE (arr, off, Int64.toLarge v)
    | F32 => fail (AstroError.InvalidArgument, "FitsArray.Buffer.setRawInt64", "cannot write integer to F32 buffer")
    | F64 => fail (AstroError.InvalidArgument, "FitsArray.Buffer.setRawInt64", "cannot write integer to F64 buffer")

  fun writeRawRealAt (bp : bitpix, arr : Word8Array.array, off : int, v : real) : unit =
    case bp of
      F32 => BinaryFloat.setF32LE (arr, off, v)
    | F64 => BinaryFloat.setF64LE (arr, off, v)
    | _ => fail (AstroError.InvalidArgument, "FitsArray.Buffer.setRawReal", "cannot write raw real to integer buffer")

  fun writePhysicalAt (ctx, bp : bitpix, sc : scaling, arr : Word8Array.array, off : int, v : real) : unit =
    let
      val bscale = #bscale sc
      val bzero = #bzero sc
      val () =
        if Real.== (bscale, 0.0) then
          fail (AstroError.InvalidArgument, ctx, "bscale must be non-zero for physical writes")
        else ()
    in
      case bp of
        F32 =>
          let
            val raw = if Real.isNan v then v else (v - bzero) / bscale
          in
            BinaryFloat.setF32LE (arr, off, raw)
          end
      | F64 =>
          let
            val raw = if Real.isNan v then v else (v - bzero) / bscale
          in
            BinaryFloat.setF64LE (arr, off, raw)
          end
      | U8 =>
          if not (Real.isFinite v) then
            (case #blank sc of
               SOME b => writeRawInt64At (U8, arr, off, b)
             | NONE => fail (AstroError.InvalidArgument, ctx, "non-finite value for integer BITPIX without BLANK"))
          else
            let
              val r = (v - bzero) / bscale
              val q = clampToInt64 (ctx, minI8Inf, maxI8Inf, r)
            in
              Word8Array.update (arr, off, Word8.fromInt (Int64.toInt q))
            end
      | I16 =>
          if not (Real.isFinite v) then
            (case #blank sc of
               SOME b => writeRawInt64At (I16, arr, off, b)
             | NONE => fail (AstroError.InvalidArgument, ctx, "non-finite value for integer BITPIX without BLANK"))
          else
            let
              val r = (v - bzero) / bscale
              val q = clampToInt64 (ctx, minI16Inf, maxI16Inf, r)
            in
              Binary.setI16LE (arr, off, Int64.toInt q)
            end
      | I32 =>
          if not (Real.isFinite v) then
            (case #blank sc of
               SOME b => writeRawInt64At (I32, arr, off, b)
             | NONE => fail (AstroError.InvalidArgument, ctx, "non-finite value for integer BITPIX without BLANK"))
          else
            let
              val r = (v - bzero) / bscale
              val q = clampToInt64 (ctx, minI32Inf, maxI32Inf, r)
            in
              Binary.setI32LE (arr, off, Int32.fromLarge (Int64.toLarge q))
            end
      | I64 =>
          if not (Real.isFinite v) then
            (case #blank sc of
               SOME b => writeRawInt64At (I64, arr, off, b)
             | NONE => fail (AstroError.InvalidArgument, ctx, "non-finite value for integer BITPIX without BLANK"))
          else
            let
              val r = (v - bzero) / bscale
              val q = clampToInt64 (ctx, minI64Inf, maxI64Inf, r)
            in
              Binary.setI64LE (arr, off, Int64.toLarge q)
            end
    end

  structure Buffer =
  struct
    type buffer = {
      bitpix : bitpix,
      shape : int list,
      stridesBytes : int list,
      length : int,
      scaling : scaling,
      arr : Word8Array.array
    }

    fun create {bitpix = bp, shape = shp, scaling = sc} : buffer =
      let
        val ctx = "FitsArray.Buffer.create"
        val () = validateScaling (ctx, sc)
        val (strides, elemsInf, totalBytesInf) =
          computeCompactLayout (AstroError.InvalidArgument, ctx, bp, shp)
        val () =
          if totalBytesInf > IntInf.fromInt Word8Array.maxLen then
            fail (AstroError.LimitExceeded, ctx, "buffer byte size exceeds Word8Array.maxLen")
          else if not (intInfFitsInt elemsInf) then
            fail (AstroError.LimitExceeded, ctx, "element count overflows Int.int")
          else ()
        val totalBytes = IntInf.toInt totalBytesInf
      in
        {
          bitpix = bp,
          shape = shp,
          stridesBytes = strides,
          length = IntInf.toInt elemsInf,
          scaling = sc,
          arr = Word8Array.array (totalBytes, 0w0)
        }
      end

    fun setPhysical2d (b : buffer, x : int, y : int, v : real) : unit =
      case (#shape b, #stridesBytes b) of
        ([nx, ny], [s0, s1]) =>
          if x < 0 orelse x >= nx orelse y < 0 orelse y >= ny then
            fail (AstroError.OutOfRange, "FitsArray.Buffer.setPhysical2d", "2D coordinate out of bounds")
          else
            writePhysicalAt ("FitsArray.Buffer.setPhysical2d", #bitpix b, #scaling b,
                             #arr b, x * s0 + y * s1, v)
      | _ =>
          fail (AstroError.InvalidArgument, "FitsArray.Buffer.setPhysical2d", "buffer must have rank 2")

    fun setRawInt64 (b : buffer, idx : int list, v : Int64.int) : unit =
      let
        val off = resolveOffset ("FitsArray.Buffer.setRawInt64", #shape b, #stridesBytes b, 0, idx)
      in
        writeRawInt64At (#bitpix b, #arr b, off, v)
      end

    fun setRawReal (b : buffer, idx : int list, v : real) : unit =
      let
        val off = resolveOffset ("FitsArray.Buffer.setRawReal", #shape b, #stridesBytes b, 0, idx)
      in
        writeRawRealAt (#bitpix b, #arr b, off, v)
      end

    fun snapshot (b : buffer) : t = {
      bitpix = #bitpix b,
      shape = #shape b,
      stridesBytes = #stridesBytes b,
      offsetBytes = 0,
      length = #length b,
      scaling = #scaling b,
      bytes = Word8Array.vector (#arr b)
    }

    fun withBuffer spec f : t =
      let
        val buf = create spec
      in
        f buf;
        snapshot buf
      end
  end

  fun fromReals2d {width = w, height = h, bitpix = bp} (f : int * int -> real) : t =
    let
      val ctx = "FitsArray.fromReals2d"
      val () =
        if w < 0 orelse h < 0 then
          fail (AstroError.InvalidArgument, ctx, "width and height must be non-negative")
        else ()
    in
      Buffer.withBuffer {bitpix = bp, shape = [w, h], scaling = unitScaling} (fn buf =>
        let
          fun loopY y =
            if y >= h then ()
            else
              let
                fun loopX x =
                  if x >= w then ()
                  else (Buffer.setPhysical2d (buf, x, y, f (x, y)); loopX (x + 1))
              in
                loopX 0;
                loopY (y + 1)
              end
        in
          loopY 0
        end)
    end

  fun fromRealVector {shape = shp, bitpix = bp} (v : real vector) : t =
    let
      val ctx = "FitsArray.fromRealVector"
      val (strides, elemsInf, totalBytesInf) =
        computeCompactLayout (AstroError.InvalidArgument, ctx, bp, shp)
      val n = Vector.length v
      val () =
        if IntInf.fromInt n <> elemsInf then
          fail (AstroError.InvalidArgument, ctx, "real vector length does not match shape product")
        else if totalBytesInf > IntInf.fromInt Word8Array.maxLen then
          fail (AstroError.LimitExceeded, ctx, "array byte size exceeds Word8Array.maxLen")
        else ()
      val totalBytes = IntInf.toInt totalBytesInf
      val arr = Word8Array.array (totalBytes, 0w0)
      val elemBytes = bytesPerElement bp
      fun fill i =
        if i >= n then ()
        else (
          writePhysicalAt (ctx, bp, unitScaling, arr, i * elemBytes, Vector.sub (v, i));
          fill (i + 1)
        )
    in
      fill 0;
      {
        bitpix = bp,
        shape = shp,
        stridesBytes = strides,
        offsetBytes = 0,
        length = n,
        scaling = unitScaling,
        bytes = Word8Array.vector arr
      }
    end
end
