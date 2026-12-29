(* Pure Standard ML '97 Google Draco (`.drc` bitstream v2.2 and glTF 2.0
   `KHR_draco_mesh_compression`) decoder and encoder supporting EdgeBreaker
   and sequential connectivity, rANS 8/16-bit entropy coding, octahedral normals,
   quantization, Delta/Parallelogram/Multi-Parallelogram/TexCoord prediction,
   and KD-tree point clouds. *)

(* Implements: MESH_DRACO *)
structure MeshDraco :> MESH_DRACO =
struct
  datatype geometry_kind =
      DracoPointCloud
    | DracoTriMesh

  datatype encoding_method =
      MethodSequential
    | MethodEdgeBreaker
    | MethodKdTree

  datatype prediction_scheme =
      PredNone
    | PredDifference
    | PredParallelogram
    | PredMultiParallelogram
    | PredConstrainedMultiParallelogram
    | PredTexCoordsPortable
    | PredGeometricNormal

  datatype attr_kind =
      AttrPosition
    | AttrNormal
    | AttrColor
    | AttrTexCoord
    | AttrGeneric

  type draco_attribute = {
    uniqueId : int,
    kind : attr_kind,
    components : int,
    normalized : bool,
    data : Mesh.custom_attr
  }

  type draco_header = {
    majorVersion : int,
    minorVersion : int,
    geometryKind : geometry_kind,
    method : encoding_method,
    hasMetadata : bool
  }

  type draco_payload = {
    header : draco_header,
    vertexCount : int,
    indices : int vector option,
    attributes : draco_attribute vector
  }

  type encode_options = {
    method : encoding_method,
    useValenceEdgeBreaker : bool,
    positionBits : int,
    normalBits : int,
    texcoordBits : int,
    colorBits : int,
    genericBits : int,
    octahedralNormals : bool,
    prediction : prediction_scheme
  }

  val defaultEncodeOptions : encode_options = {
    method = MethodEdgeBreaker,
    useValenceEdgeBreaker = true,
    positionBits = 14,
    normalBits = 10,
    texcoordBits = 12,
    colorBits = 8,
    genericBits = 12,
    octahedralNormals = true,
    prediction = PredConstrainedMultiParallelogram
  }

  (* ---- Error helpers ---- *)

  fun failComp (code, msg) = MeshError.fail (MeshError.Compression, code, msg)
  fun failFmt (code, msg) = MeshError.fail (MeshError.Format, code, msg)
  fun failUnsup (code, msg) = MeshError.fail (MeshError.Unsupported, code, msg)
  fun failLim (code, msg) = MeshError.fail (MeshError.LimitExceeded, code, msg)

  (* ---- Bounds-checked byte cursor ---- *)

  type cursor = {
    bytes : Word8Vector.vector,
    pos : int ref,
    len : int
  }

  fun makeCursor (v : Word8Vector.vector) : cursor =
    {bytes = v, pos = ref 0, len = Word8Vector.length v}

  fun remaining (c : cursor) : int = #len c - !(#pos c)

  fun ensureBytes (c : cursor, n : int, code : string) : unit =
    if n < 0 orelse n > remaining c then
      failComp (code, "unexpected end of Draco bitstream")
    else ()

  fun readU8 (c : cursor) : int =
    let
      val p = !(#pos c)
    in
      if p >= #len c then failComp ("DRACO_EOF_U8", "unexpected EOF reading uint8")
      else ( (#pos c) := p + 1; Word8.toInt (Word8Vector.sub (#bytes c, p)) )
    end

  fun readI8 (c : cursor) : int =
    let val b = readU8 c
    in if b >= 128 then b - 256 else b end

  fun readU16LE (c : cursor) : int =
    let
      val () = ensureBytes (c, 2, "DRACO_EOF_U16")
      val p = !(#pos c)
      val v = Binary.getU16LE (#bytes c, p)
    in
      (#pos c) := p + 2;
      v
    end

  fun readU32LE (c : cursor) : Word32.word =
    let
      val () = ensureBytes (c, 4, "DRACO_EOF_U32")
      val p = !(#pos c)
      val v = Binary.getU32LE (#bytes c, p)
    in
      (#pos c) := p + 4;
      v
    end

  fun readF32LE (c : cursor) : real =
    let
      val () = ensureBytes (c, 4, "DRACO_EOF_F32")
      val p = !(#pos c)
      val v = BinaryFloat.getF32LE (#bytes c, p)
    in
      (#pos c) := p + 4;
      v
    end

  fun readBytesVec (c : cursor, limits : MeshIoLimits.limits, n : int) : Word8Vector.vector =
    if n < 0 then failComp ("DRACO_NEG_LEN", "negative byte slice length")
    else
      let
        val () = MeshIoLimits.checkBufferBytes (limits, IntInf.fromInt n)
        val () = ensureBytes (c, n, "DRACO_EOF_BYTES")
        val p = !(#pos c)
        val sl = Word8VectorSlice.slice (#bytes c, p, SOME n)
      in
        (#pos c) := p + n;
        Word8VectorSlice.vector sl
      end

  fun readVarUint64 (c : cursor) : IntInf.int =
    let
      fun loop (shift, acc : IntInf.int, count) =
        if count >= 10 then
          failComp ("DRACO_VARINT_OVERFLOW", "varint64 exceeds 10 bytes")
        else
          let
            val b = readU8 c
            val low = IntInf.fromInt (b mod 128)
            val acc' = IntInf.+ (acc, IntInf.<< (low, shift))
          in
            if b >= 128 then loop (Word.+ (shift, 0w7), acc', count + 1)
            else acc'
          end
    in
      loop (0w0, IntInf.fromInt 0, 0)
    end

  fun readVarUint32 (c : cursor) : int =
    let
      val v = readVarUint64 c
      val maxU31 = IntInf.fromInt (valOf Int.maxInt)
    in
      if v < IntInf.fromInt 0 orelse v > IntInf.fromLarge 4294967295 then
        failComp ("DRACO_VARINT32_RANGE", "varint32 out of 32-bit range")
      else if v > maxU31 then
        failLim ("DRACO_VARINT32_INT", "varint32 exceeds SML int range")
      else
        IntInf.toInt v
    end

  fun pushVarUint32 (buf : ByteBuf.t, n : int) : unit =
    if n < 0 then failFmt ("DRACO_NEG_VARINT", "negative varint32 encode")
    else Leb128.pushUnsigned (buf, IntInf.fromInt n)

  fun pushVarUint64 (buf : ByteBuf.t, n : IntInf.int) : unit =
    if n < IntInf.fromInt 0 then failFmt ("DRACO_NEG_VARINT64", "negative varint64 encode")
    else Leb128.pushUnsigned (buf, n)

  (* ---- Numeric / bit helpers ---- *)

  fun clampInt (x, lo, hi) = if x < lo then lo else if x > hi then hi else x

  fun bitWidth (n : int) : int =
    let
      fun loop (v, b) = if v <= 0 then b else loop (v div 2, b + 1)
    in
      if n <= 0 then 0 else loop (n, 0)
    end

  fun pow2Int (b : int) : int =
    IntInf.toInt (IntInf.<< (IntInf.fromInt 1, Word.fromInt b))

  fun zigzagInt (d : int) : int =
    if d >= 0 then d * 2 else (~d) * 2 - 1

  fun unzigzagInt (z : int) : int =
    if z mod 2 = 0 then z div 2 else ~((z div 2) + 1)

  (* ---- Header inspection ---- *)

  fun inspectHeader (bytes : Word8Vector.vector) : draco_header =
    if Word8Vector.length bytes < 10 then
      failFmt ("DRACO_HDR_SHORT", "Draco bitstream shorter than 10-byte header")
    else
      let
        val okMagic =
          Word8Vector.sub (bytes, 0) = 0wx44 andalso (* 'D' *)
          Word8Vector.sub (bytes, 1) = 0wx52 andalso (* 'R' *)
          Word8Vector.sub (bytes, 2) = 0wx41 andalso (* 'A' *)
          Word8Vector.sub (bytes, 3) = 0wx43 andalso (* 'C' *)
          Word8Vector.sub (bytes, 4) = 0wx4F         (* 'O' *)
      in
        if not okMagic then
          failFmt ("DRACO_HDR_MAGIC", "missing DRACO magic bytes")
        else
          let
            val maj = Word8.toInt (Word8Vector.sub (bytes, 5))
            val min = Word8.toInt (Word8Vector.sub (bytes, 6))
            val encType = Word8.toInt (Word8Vector.sub (bytes, 7))
            val encMethod = Word8.toInt (Word8Vector.sub (bytes, 8))
            val flags = Word8Vector.sub (bytes, 9)
            val () =
              if maj <> 2 orelse min < 1 orelse min > 3 then
                failUnsup ("DRACO_VERSION",
                  "unsupported Draco version " ^ Int.toString maj ^ "." ^ Int.toString min)
              else ()
            val geomKind =
              case encType of
                0 => DracoPointCloud
              | 1 => DracoTriMesh
              | _ => failUnsup ("DRACO_GEOM_KIND", "unsupported Draco geometry kind " ^ Int.toString encType)
            val method =
              case (geomKind, encMethod) of
                (DracoPointCloud, 0) => MethodSequential
              | (DracoPointCloud, 1) => MethodKdTree
              | (DracoTriMesh, 0) => MethodSequential
              | (DracoTriMesh, 1) => MethodEdgeBreaker
              | _ => failUnsup ("DRACO_METHOD", "unsupported Draco encoding method " ^ Int.toString encMethod)
            val hasMeta = Word8.andb (flags, 0wx80) <> 0w0
          in
            {
              majorVersion = maj,
              minorVersion = min,
              geometryKind = geomKind,
              method = method,
              hasMetadata = hasMeta
            }
          end
      end

  fun writeHeader (buf : ByteBuf.t, kind : geometry_kind, method : encoding_method, hasMeta : bool) : unit =
    let
      val _ = ByteBuf.pushString (buf, "DRACO")
      val _ = ByteBuf.pushIntByte (buf, 2)
      val _ = ByteBuf.pushIntByte (buf, 2)
      val gkByte = case kind of DracoPointCloud => 0 | DracoTriMesh => 1
      val emByte =
        case (kind, method) of
          (DracoPointCloud, MethodSequential) => 0
        | (DracoPointCloud, MethodKdTree) => 1
        | (DracoPointCloud, MethodEdgeBreaker) => 1
        | (DracoTriMesh, MethodSequential) => 0
        | (DracoTriMesh, MethodEdgeBreaker) => 1
        | (DracoTriMesh, MethodKdTree) =>
            failUnsup ("DRACO_MESH_KDTREE", "MethodKdTree is only supported for point clouds")
      val flags = if hasMeta then 0wx80 else 0wx00
    in
      ByteBuf.pushIntByte (buf, gkByte);
      ByteBuf.pushIntByte (buf, emByte);
      ByteBuf.pushByte (buf, flags)
    end

  fun skipMetadata (c : cursor, limits : MeshIoLimits.limits, depth : int) : unit =
    let
      val () = MeshIoLimits.checkSceneDepth (limits, depth)
      val nEntries = readVarUint32 c
      val () =
        if nEntries < 0 orelse nEntries > #maxSceneNodes (MeshIoLimits.core limits) then
          failLim ("DRACO_META_ENTRIES", "Draco metadata entry count exceeds limit")
        else if nEntries > remaining c then
          failComp ("DRACO_META_EOF", "Draco metadata truncated")
        else ()
      fun skipEntries i =
        if i >= nEntries then ()
        else
          let
            val kLen = readVarUint32 c
            val _ = readBytesVec (c, limits, kLen)
            val vLen = readVarUint32 c
            val _ = readBytesVec (c, limits, vLen)
          in
            skipEntries (i + 1)
          end
      val () = skipEntries 0
      val nSub = readVarUint32 c
      val () =
        if nSub < 0 orelse nSub > #maxSceneNodes (MeshIoLimits.core limits) then
          failLim ("DRACO_META_SUB", "Draco sub-metadata count exceeds limit")
        else if nSub > remaining c then
          failComp ("DRACO_META_EOF", "Draco sub-metadata truncated")
        else ()
      fun skipSubs i =
        if i >= nSub then ()
        else
          let
            val nameLen = readVarUint32 c
            val _ = readBytesVec (c, limits, nameLen)
          in
            skipMetadata (c, limits, depth + 1);
            skipSubs (i + 1)
          end
    in
      skipSubs 0
    end

  (* ---- rANS 1-bit Binary Entropy Coder ---- *)

  val kRansBitBase = 4096

  fun ransEncodeBits (bitsWithProb : (int * int) list) : Word8Vector.vector =
    let
      val arr = Vector.fromList bitsWithProb
      val n = Vector.length arr
      val outRev = ByteBuf.new (n div 4 + 16)
      val state = ref kRansBitBase
      fun step i =
        if i < 0 then ()
        else
          let
            val (bit, p0raw) = Vector.sub (arr, i)
            val p0 = clampInt (p0raw, 1, 255)
            val p1 = 256 - p0
            val p = if bit = 0 then p0 else p1
            val xMax = kRansBitBase * p
            fun renorm () =
              if !state >= xMax then
                (ByteBuf.pushIntByte (outRev, !state mod 256);
                 state := !state div 256;
                 renorm ())
              else ()
            val () = renorm ()
            val s = !state
            val q = s div p
            val r = s mod p
            val s' =
              if bit = 1 then q * 256 + r
              else q * 256 + r + p1
          in
            state := s';
            step (i - 1)
          end
      val () = step (n - 1)
      val x = !state - kRansBitBase
      val () =
        if x < 64 then
          ByteBuf.pushIntByte (outRev, x)
        else if x < 16384 then
          (ByteBuf.pushIntByte (outRev, x mod 256);
           ByteBuf.pushIntByte (outRev, (x div 256) + 64))
        else if x < 4194304 then
          (ByteBuf.pushIntByte (outRev, x mod 256);
           ByteBuf.pushIntByte (outRev, (x div 256) mod 256);
           ByteBuf.pushIntByte (outRev, (x div 65536) + 128))
        else
          (ByteBuf.pushIntByte (outRev, x mod 256);
           ByteBuf.pushIntByte (outRev, (x div 256) mod 256);
           ByteBuf.pushIntByte (outRev, (x div 65536) mod 256);
           ByteBuf.pushIntByte (outRev, (x div 16777216) + 192))
    in
      ByteBuf.toVector outRev
    end

  type rans_bit_dec = {
    buf : Word8Vector.vector,
    off : int ref,
    state : int ref
  }

  fun makeRansBitDecoder (buf : Word8Vector.vector) : rans_bit_dec =
    let
      val len = Word8Vector.length buf
    in
      if len < 1 then
        failComp ("DRACO_RANS_BIT_EMPTY", "empty binary rANS buffer")
      else
        let
          val top = Word8.toInt (Word8Vector.sub (buf, len - 1))
          val tag = top div 64
          val xTop = top mod 64
          val nBytes = tag + 1
        in
          if len < nBytes then
            failComp ("DRACO_RANS_BIT_HDR", "truncated binary rANS header")
          else
            let
              val x =
                case nBytes of
                  1 => xTop
                | 2 => xTop * 256 + Word8.toInt (Word8Vector.sub (buf, len - 2))
                | 3 => (xTop * 256 + Word8.toInt (Word8Vector.sub (buf, len - 2))) * 256
                       + Word8.toInt (Word8Vector.sub (buf, len - 3))
                | _ => ((xTop * 256 + Word8.toInt (Word8Vector.sub (buf, len - 2))) * 256
                       + Word8.toInt (Word8Vector.sub (buf, len - 3))) * 256
                       + Word8.toInt (Word8Vector.sub (buf, len - 4))
            in
              {buf = buf, off = ref (len - nBytes), state = ref (x + kRansBitBase)}
            end
        end
    end

  fun ransDecodeBit (d : rans_bit_dec, p0raw : int) : int =
    let
      val p0 = clampInt (p0raw, 1, 255)
      val p1 = 256 - p0
      val s = !(#state d)
      val q = s div 256
      val r = s mod 256
      val (bit, s1) =
        if r < p1 then (1, q * p1 + r)
        else (0, q * p0 + (r - p1))
      fun renorm cur =
        if cur < kRansBitBase then
          let
            val p = !(#off d)
          in
            if p <= 0 then
              failComp ("DRACO_RANS_BIT_EOF", "truncated binary rANS payload")
            else
              let
                val b = Word8.toInt (Word8Vector.sub (#buf d, p - 1))
              in
                (#off d) := p - 1;
                renorm (cur * 256 + b)
              end
          end
        else cur
    in
      (#state d) := renorm s1;
      bit
    end

  (* ---- rANS 8-bit / 16-bit Multi-Symbol Entropy Coder ---- *)

  fun ransEncodeSymbolsRaw (syms : int vector, maxSym : int, precisionBits : int) : Word8Vector.vector =
    let
      val n = Vector.length syms
      val alpSize = maxSym + 1
      val prec = pow2Int precisionBits
      val counts = Array.array (alpSize, 0)
      val () = Vector.app (fn s => Array.update (counts, s, Array.sub (counts, s) + 1)) syms
      (* Normalize non-zero frequencies to sum exactly to prec *)
      val probs = Array.array (alpSize, 0)
      val activeSyms = ref ([] : int list)
      val () =
        let
          fun collect (s, acc) =
            if s < 0 then acc
            else if Array.sub (counts, s) > 0 then collect (s - 1, s :: acc)
            else collect (s - 1, acc)
        in
          activeSyms := collect (alpSize - 1, [])
        end
      val () =
        if n = 0 then ()
        else
          let
            val total = Real.fromInt n
            val precReal = Real.fromInt prec
            val sumP = ref 0
            val bestSym = ref 0
            val bestCount = ref ~1
            val () =
              List.app (fn s =>
                let
                  val c = Array.sub (counts, s)
                  val p = Int.max (1, Real.round (Real.fromInt c * precReal / total))
                in
                  Array.update (probs, s, p);
                  sumP := !sumP + p;
                  if c > !bestCount then (bestCount := c; bestSym := s) else ()
                end) (!activeSyms)
            (* Adjust largest frequency so sum == prec *)
            fun fixSum () =
              if !sumP = prec then ()
              else if !sumP < prec then
                let val bs = !bestSym
                in Array.update (probs, bs, Array.sub (probs, bs) + (prec - !sumP)); sumP := prec end
              else
                let
                  val excess = !sumP - prec
                  fun subExcess (rem, []) = rem
                    | subExcess (rem, s :: rest) =
                        if rem <= 0 then 0
                        else
                          let
                            val p = Array.sub (probs, s)
                            val take = Int.min (rem, p - 1)
                          in
                            if take > 0 then Array.update (probs, s, p - take) else ();
                            subExcess (rem - take, rest)
                          end
                  val _ = subExcess (excess, !activeSyms)
                in
                  sumP := prec
                end
          in
            fixSum ()
          end
      val cum = Array.array (alpSize, 0)
      val () =
        let
          fun buildCum (s, acc) =
            if s >= alpSize then ()
            else (Array.update (cum, s, acc); buildCum (s + 1, acc + Array.sub (probs, s)))
        in
          buildCum (0, 0)
        end
      val outBuf = ByteBuf.new (n + 64)
      val () = ByteBuf.pushIntByte (outBuf, precisionBits)
      val () = pushVarUint32 (outBuf, alpSize)
      (* Run-length encode probabilities: 0 => skip run count, >0 => count *)
      val () =
        let
          fun writeProbs s =
            if s >= alpSize then ()
            else
              let val p = Array.sub (probs, s)
              in
                if p = 0 then
                  let
                    fun countZeros (k, run) =
                      if k >= alpSize orelse Array.sub (probs, k) <> 0 then (k, run)
                      else countZeros (k + 1, run + 1)
                    val (nextS, run) = countZeros (s, 0)
                  in
                    pushVarUint32 (outBuf, 0);
                    pushVarUint32 (outBuf, run);
                    writeProbs nextS
                  end
                else
                  (pushVarUint32 (outBuf, p); writeProbs (s + 1))
              end
        in
          writeProbs 0
        end
      (* Encode symbols backwards using Word64 rANS *)
      val prec64 = Word64.fromInt prec
      val lBase = Word64.* (prec64, 0w256)
      val xStep = Word64.* (Word64.div (lBase, prec64), 0w256)
      val revBuf = ByteBuf.new (n + 16)
      val state = ref lBase
      val () =
        let
          fun encLoop i =
            if i < 0 then ()
            else
              let
                val s = Vector.sub (syms, i)
                val p = Word64.fromInt (Array.sub (probs, s))
                val c = Word64.fromInt (Array.sub (cum, s))
                val xMax = Word64.* (xStep, p)
                fun renorm () =
                  if Word64.>= (!state, xMax) then
                    (ByteBuf.pushIntByte (revBuf, Word64.toInt (Word64.andb (!state, 0wxFF)));
                     state := Word64.>> (!state, 0w8);
                     renorm ())
                  else ()
                val () = renorm ()
                val st = !state
                val q = Word64.div (st, p)
                val r = Word64.mod (st, p)
              in
                state := Word64.+ (Word64.* (q, prec64), Word64.+ (c, r));
                encLoop (i - 1)
              end
        in
          encLoop (n - 1)
        end
      (* Flush 8-byte LE final state *)
      val () = ByteBuf.pushU64LEW (revBuf, !state)
      val rVec = ByteBuf.toVector revBuf
      val () = pushVarUint32 (outBuf, Word8Vector.length rVec)
      val () = ByteBuf.pushBytes (outBuf, rVec)
    in
      ByteBuf.toVector outBuf
    end

  fun ransDecodeSymbolsRaw (c : cursor, limits : MeshIoLimits.limits, numSymbols : int) : int vector =
    if numSymbols = 0 then Vector.fromList []
    else
      let
        val () = MeshIoLimits.checkDracoSymbols (limits, numSymbols)
        val precisionBits = readU8 c
        val () =
          if precisionBits < 1 orelse precisionBits > 16 then
            failComp ("DRACO_RANS_PREC", "invalid rANS precision bits " ^ Int.toString precisionBits)
          else ()
        val prec = pow2Int precisionBits
        val alpSize = readVarUint32 c
        val () =
          if alpSize < 1 orelse alpSize > 65536 orelse alpSize > #maxDracoSymbols limits then
            failLim ("DRACO_RANS_ALP", "rANS alphabet size exceeds bounds")
          else ()
        val probs = Array.array (alpSize, 0)
        val () =
          let
            fun readProbs (s, sumP) =
              if s >= alpSize then
                if sumP <> prec then
                  failComp ("DRACO_RANS_SUM", "rANS symbol probability sum mismatch")
                else ()
              else
                let val p = readVarUint32 c
                in
                  if p = 0 then
                    let val run = readVarUint32 c
                    in
                      if run < 1 orelse s + run > alpSize then
                        failComp ("DRACO_RANS_RUN", "invalid rANS zero-run length")
                      else
                        readProbs (s + run, sumP)
                    end
                  else if p < 0 orelse sumP + p > prec then
                    failComp ("DRACO_RANS_PROB", "invalid rANS probability entry")
                  else
                    (Array.update (probs, s, p); readProbs (s + 1, sumP + p))
                end
          in
            readProbs (0, 0)
          end
        val lutSym = Array.array (prec, 0)
        val lutProb = Array.array (prec, 1)
        val lutCum = Array.array (prec, 0)
        val () =
          let
            fun build (s, cumAcc) =
              if s >= alpSize then ()
              else
                let
                  val p = Array.sub (probs, s)
                  fun fill k =
                    if k >= p then ()
                    else
                      (Array.update (lutSym, cumAcc + k, s);
                       Array.update (lutProb, cumAcc + k, p);
                       Array.update (lutCum, cumAcc + k, cumAcc);
                       fill (k + 1))
                in
                  if p > 0 then fill 0 else ();
                  build (s + 1, cumAcc + p)
                end
          in
            build (0, 0)
          end
        val bufLen = readVarUint32 c
        val () =
          if bufLen < 8 then
            failComp ("DRACO_RANS_BUF_SHORT", "truncated rANS payload buffer")
          else ()
        val buf = readBytesVec (c, limits, bufLen)
        val off = ref (bufLen - 8)
        val state = ref (Binary.getU64LEW (buf, !off))
        val lBase = Word64.* (Word64.fromInt prec, 0w256)
        val mask = Word64.fromInt (prec - 1)
        val out = Array.array (numSymbols, 0)
        fun decLoop i =
          if i >= numSymbols then ()
          else
            let
              val st = !state
              val slot = Word64.toInt (Word64.andb (st, mask))
              val sym = Array.sub (lutSym, slot)
              val p = Word64.fromInt (Array.sub (lutProb, slot))
              val cum = Word64.fromInt (Array.sub (lutCum, slot))
              val q = Word64.>> (st, Word.fromInt precisionBits)
              val s1 = Word64.+ (Word64.* (q, p), Word64.- (Word64.fromInt slot, cum))
              fun renorm cur =
                if Word64.< (cur, lBase) then
                  let val pOff = !off
                  in
                    if pOff <= 0 then
                      failComp ("DRACO_RANS_EOF", "rANS symbol buffer underrun")
                    else
                      let
                        val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (buf, pOff - 1)))
                      in
                        off := pOff - 1;
                        renorm (Word64.orb (Word64.<< (cur, 0w8), b))
                      end
                  end
                else cur
            in
              state := renorm s1;
              Array.update (out, i, sym);
              decLoop (i + 1)
            end
        val () = decLoop 0
      in
        Array.vector out
      end

  fun encodeSymbols (buf : ByteBuf.t, syms : int vector) : unit =
    let
      val n = Vector.length syms
    in
      if n = 0 then
        ByteBuf.pushIntByte (buf, 1)
      else
        let
          val maxSym = Vector.foldl (fn (s, m) => if s > m then s else m) 0 syms
        in
          if maxSym <= 255 then
            (* Scheme 1: Raw rANS (8/12-bit precision) *)
            let
              val () = ByteBuf.pushIntByte (buf, 1)
              val r = ransEncodeSymbolsRaw (syms, maxSym, 12)
            in
              ByteBuf.pushBytes (buf, r)
            end
          else
            (* Scheme 0: Tagged bit-length rANS + raw L_i bit payload *)
            let
              val () = ByteBuf.pushIntByte (buf, 0)
              val bitLens = Vector.map bitWidth syms
              val maxLen = Vector.foldl (fn (l, m) => if l > m then l else m) 0 bitLens
              val rLens = ransEncodeSymbolsRaw (bitLens, maxLen, 12)
              val () = ByteBuf.pushBytes (buf, rLens)
              val bw = BitWriter.new (BitReader.LsbFirst, n * 2 + 8)
              fun writeVals i =
                if i >= n then ()
                else
                  let
                    val s = Vector.sub (syms, i)
                    val l = Vector.sub (bitLens, i)
                  in
                    if l > 0 then BitWriter.writeBits (bw, l, Word32.fromInt s) else ();
                    writeVals (i + 1)
                  end
              val () = writeVals 0
              val rawBits = BitWriter.finish bw
            in
              pushVarUint32 (buf, Word8Vector.length rawBits);
              ByteBuf.pushBytes (buf, rawBits)
            end
        end
    end

  fun decodeSymbols (c : cursor, limits : MeshIoLimits.limits, numSymbols : int) : int vector =
    let
      val () = MeshIoLimits.checkDracoSymbols (limits, numSymbols)
    in
      if numSymbols = 0 then
        let val _ = readU8 c in Vector.fromList [] end
      else
        let
          val scheme = readU8 c
        in
          case scheme of
            1 => ransDecodeSymbolsRaw (c, limits, numSymbols)
          | 0 =>
              let
                val bitLens = ransDecodeSymbolsRaw (c, limits, numSymbols)
                val bitsByteLen = readVarUint32 c
                val bitsBytes = readBytesVec (c, limits, bitsByteLen)
                val br = BitReader.fromVector (BitReader.LsbFirst, bitsBytes)
                val out = Array.array (numSymbols, 0)
                fun readVals i =
                  if i >= numSymbols then ()
                  else
                    let
                      val l = Vector.sub (bitLens, i)
                    in
                      if l < 0 orelse l > 30 then
                        failComp ("DRACO_TAG_LEN", "invalid tagged symbol bit length " ^ Int.toString l)
                      else
                        let
                          val v =
                            if l = 0 then 0
                            else
                              Word32.toInt (BitReader.readBits (br, l))
                              handle BitReader.BitEof =>
                                failComp ("DRACO_TAG_EOF", "truncated tagged symbol bit payload")
                        in
                          Array.update (out, i, v);
                          readVals (i + 1)
                        end
                    end
                val () = readVals 0
              in
                Array.vector out
              end
          | _ => failUnsup ("DRACO_SYM_SCHEME", "unsupported symbol encoding scheme " ^ Int.toString scheme)
        end
    end

  (* ---- Corner-Table Utilities ---- *)

  fun buildCornerTable (numVerts : int, indices : int vector) : int array =
    let
      val nIdx = Vector.length indices
      val opp = Array.array (nIdx, ~1)
      (* Store list of corners per directed edge in bucket array *)
      val buckets : (int * int * int) list Array.array =
        Array.array (Int.max (17, nIdx), [])
      val nBuckets = Array.length buckets
      val nBucketsW = Word.fromInt nBuckets
      fun bucketOf (u, v) =
        Word.toInt (Word.mod (
          Word.+ (Word.* (Word.fromInt u, 0w73856093), Word.* (Word.fromInt v, 0w19349663)),
          nBucketsW))
      fun insertCorner (u, v, c) =
        let val b = bucketOf (u, v)
        in Array.update (buckets, b, (u, v, c) :: Array.sub (buckets, b)) end
      fun takeCorner (u, v) =
        let
          val b = bucketOf (u, v)
          fun findAndRemove ([], _) = NONE
            | findAndRemove ((x, y, c) :: rest, acc) =
                if x = u andalso y = v then
                  (Array.update (buckets, b, List.revAppend (acc, rest)); SOME c)
                else
                  findAndRemove (rest, (x, y, c) :: acc)
        in
          findAndRemove (Array.sub (buckets, b), [])
        end
      val nTris = nIdx div 3
      fun registerFace f =
        if f >= nTris then ()
        else
          let
            val c0 = f * 3
            val c1 = c0 + 1
            val c2 = c0 + 2
            val v0 = Vector.sub (indices, c0)
            val v1 = Vector.sub (indices, c1)
            val v2 = Vector.sub (indices, c2)
            (* Corner c0 is opposite edge (v1 -> v2), c1 opp (v2 -> v0), c2 opp (v0 -> v1) *)
            fun link (u, v, c) =
              case takeCorner (v, u) of
                SOME cOpp =>
                  if Array.sub (opp, cOpp) = ~1 andalso Array.sub (opp, c) = ~1 then
                    (Array.update (opp, c, cOpp); Array.update (opp, cOpp, c))
                  else ()
              | NONE => insertCorner (u, v, c)
          in
            if v0 <> v1 andalso v1 <> v2 andalso v2 <> v0 then
              (link (v1, v2, c0); link (v2, v0, c1); link (v0, v1, c2))
            else ();
            registerFace (f + 1)
          end
      val () = registerFace 0
      val _ = ignore numVerts
    in
      opp
    end

  fun cornerNext c = (c div 3) * 3 + ((c + 1) mod 3)
  fun cornerPrev c = (c div 3) * 3 + ((c + 2) mod 3)

  (* ---- EdgeBreaker Connectivity Encoder & Decoder ---- *)
  (* Symbol IDs: 0=C, 1=L, 2=R, 3=S, 4=E *)

  fun encodeEdgeBreakerConnectivity (buf : ByteBuf.t, useValence : bool,
                                     numVerts : int, indices : int vector)
      : int * int vector * int vector =
    let
      val nIdx = Vector.length indices
      val numFaces = nIdx div 3
    in
      if numFaces = 0 orelse numVerts = 0 then
        (ByteBuf.pushIntByte (buf, if useValence then 2 else 0);
         pushVarUint32 (buf, 0);
         pushVarUint32 (buf, 0);
         ByteBuf.pushIntByte (buf, 0);
         pushVarUint32 (buf, 0);
         pushVarUint32 (buf, 0);
         (0, Vector.fromList [], Vector.fromList []))
      else
        let
          val opp = buildCornerTable (numVerts, indices)
          val faceVisited = Array.array (numFaces, false)
          val vertMap = Array.array (numVerts, ~1)
          val encToOrig = DynArray.new (numVerts, 0)
          val outTris = DynArray.new (nIdx, 0)
          val nextEncVert = ref 0

          fun allocEncVert origV =
            let
              val ev = !nextEncVert
            in
              nextEncVert := ev + 1;
              DynArray.push (encToOrig, origV);
              Array.update (vertMap, origV, ev);
              ev
            end

          (* Active boundary loops represented by doubly-linked half-edge nodes *)
          (* For each node: (va, vb, faceCorner, prevNode, nextNode, active) *)
          val nodeVa = DynArray.new (numFaces + 16, 0)
          val nodeVb = DynArray.new (numFaces + 16, 0)
          val nodePrev = DynArray.new (numFaces + 16, ~1)
          val nodeNext = DynArray.new (numFaces + 16, ~1)
          val nodeAlive = DynArray.new (numFaces + 16, false)
          val nodeOrigCorner = DynArray.new (numFaces + 16, ~1)

          fun newNode (va, vb, origC) =
            let val id = DynArray.length nodeVa
            in
              DynArray.push (nodeVa, va);
              DynArray.push (nodeVb, vb);
              DynArray.push (nodePrev, ~1);
              DynArray.push (nodeNext, ~1);
              DynArray.push (nodeAlive, true);
              DynArray.push (nodeOrigCorner, origC);
              id
            end

          fun linkNodes (a, b) =
            (DynArray.update (nodeNext, a, b); DynArray.update (nodePrev, b, a))

          val symbols = DynArray.new (numFaces, 0)
          val valences = DynArray.new (numFaces, 0)
          val boundaryBits = DynArray.new (numFaces, (0, 128))
          val startFaces = DynArray.new (16, (0, 0, 0, 0, 0, 0))
          (* startFaces tuple: (flag0, v0, flag1, v1, flag2, v2) where flag=1 means new, 0 means existing *)
          val splitEvents = DynArray.new (16, (0, 0))
          (* (splitNodeSymIdx, mergeOffset) *)

          val vertDeg = Array.array (numVerts, 0)
          val () =
            let
              fun countDeg i =
                if i >= nIdx then ()
                else (let val v = Vector.sub (indices, i)
                      in Array.update (vertDeg, v, Array.sub (vertDeg, v) + 1) end;
                      countDeg (i + 1))
            in
              countDeg 0
            end

          fun emitTri (a, b, c) =
            (DynArray.push (outTris, a);
             DynArray.push (outTris, b);
             DynArray.push (outTris, c))

          fun traverseComponent seedF =
            let
              val c0 = seedF * 3
              val c1 = c0 + 1
              val c2 = c0 + 2
              val ov0 = Vector.sub (indices, c0)
              val ov1 = Vector.sub (indices, c1)
              val ov2 = Vector.sub (indices, c2)
              fun getEv ov =
                let val existing = Array.sub (vertMap, ov)
                in if existing >= 0 then (0, existing) else (1, allocEncVert ov) end
              val (f0, ev0) = getEv ov0
              val (f1, ev1) = getEv ov1
              val (f2, ev2) = getEv ov2
              val () = Array.update (faceVisited, seedF, true)
              val () = emitTri (ev0, ev1, ev2)
              val () = DynArray.push (startFaces, (f0, ev0, f1, ev1, f2, ev2))
              (* Active loop edges: (ev0->ev1, opp=c2), (ev1->ev2, opp=c0), (ev2->ev0, opp=c1) *)
              val e0 = newNode (ev0, ev1, c2)
              val e1 = newNode (ev1, ev2, c0)
              val e2 = newNode (ev2, ev0, c1)
              val () = (linkNodes (e0, e1); linkNodes (e1, e2); linkNodes (e2, e0))
              val stack = ref [e0]

              fun findVertexOnLoop (startNode, targetEv) =
                let
                  fun walk (cur, steps) =
                    if cur < 0 orelse steps > numFaces * 3 + 16 then ~1
                    else if DynArray.sub (nodeAlive, cur) andalso DynArray.sub (nodeVa, cur) = targetEv then
                      cur
                    else
                      let val nx = DynArray.sub (nodeNext, cur)
                      in if nx < 0 orelse nx = startNode then ~1 else walk (nx, steps + 1) end
                in
                  walk (startNode, 0)
                end

              fun stepStack () =
                case !stack of
                  [] => ()
                | gate :: rest =>
                    if not (DynArray.sub (nodeAlive, gate)) then
                      (stack := rest; stepStack ())
                    else
                      let
                        val origC = DynArray.sub (nodeOrigCorner, gate)
                        val cOpp = if origC >= 0 then Array.sub (opp, origC) else ~1
                        val canCross =
                          cOpp >= 0 andalso not (Array.sub (faceVisited, cOpp div 3))
                      in
                        if not canCross then
                          let
                            val () = DynArray.push (boundaryBits, (1, 128))
                            val pv = DynArray.sub (nodePrev, gate)
                            val nx = DynArray.sub (nodeNext, gate)
                            val () = DynArray.update (nodeAlive, gate, false)
                          in
                            if pv = gate orelse nx = gate orelse pv < 0 orelse nx < 0 then
                              (stack := rest; stepStack ())
                            else if pv = nx then
                              (DynArray.update (nodeAlive, pv, false);
                               stack := rest;
                               stepStack ())
                            else
                              (linkNodes (pv, nx);
                               stack := nx :: rest;
                               stepStack ())
                          end
                        else
                          let
                            val () = DynArray.push (boundaryBits, (0, 128))
                            val fNew = cOpp div 3
                            val () = Array.update (faceVisited, fNew, true)
                            (* Entering across edge (va -> vb) of gate, so new tri has (vb, va, vApex) *)
                            val va = DynArray.sub (nodeVa, gate)
                            val vb = DynArray.sub (nodeVb, gate)
                            val ovApex = Vector.sub (indices, cOpp)
                            val cLeft = cornerPrev cOpp (* opp to (vb -> vApex) *)
                            val cRight = cornerNext cOpp (* opp to (vApex -> va) *)
                            val pv = DynArray.sub (nodePrev, gate)
                            val nx = DynArray.sub (nodeNext, gate)
                            val existingApex = Array.sub (vertMap, ovApex)
                            val valBucket = Int.min (7, Array.sub (vertDeg, ovApex))
                            val () = DynArray.push (valences, valBucket)
                          in
                            if existingApex < 0 then
                              (* C: new vertex *)
                              let
                                val evApex = allocEncVert ovApex
                                val () = DynArray.push (symbols, 0)
                                val () = emitTri (vb, va, evApex)
                                val nLeft = newNode (va, evApex, cRight)
                                val nRight = newNode (evApex, vb, cLeft)
                              in
                                DynArray.update (nodeAlive, gate, false);
                                linkNodes (pv, nLeft);
                                linkNodes (nLeft, nRight);
                                linkNodes (nRight, nx);
                                stack := nRight :: rest;
                                stepStack ()
                              end
                            else
                              let
                                val evApex = existingApex
                                val leftMatch =
                                  pv >= 0 andalso DynArray.sub (nodeAlive, pv)
                                  andalso DynArray.sub (nodeVa, pv) = evApex
                                val rightMatch =
                                  nx >= 0 andalso DynArray.sub (nodeAlive, nx)
                                  andalso DynArray.sub (nodeVb, nx) = evApex
                              in
                                if leftMatch andalso rightMatch andalso pv <> gate andalso nx <> gate then
                                  (* E: closes 3-edge loop *)
                                  let
                                    val () = DynArray.push (symbols, 4)
                                    val () = emitTri (vb, va, evApex)
                                    val ppv = DynArray.sub (nodePrev, pv)
                                    val nnx = DynArray.sub (nodeNext, nx)
                                  in
                                    DynArray.update (nodeAlive, gate, false);
                                    DynArray.update (nodeAlive, pv, false);
                                    DynArray.update (nodeAlive, nx, false);
                                    if ppv = nx orelse pv = nnx then
                                      stack := rest
                                    else
                                      (linkNodes (ppv, nnx); stack := nnx :: rest);
                                    stepStack ()
                                  end
                                else if leftMatch andalso pv <> gate then
                                  (* R: merges with left neighbor pv (evApex -> va) *)
                                  let
                                    val () = DynArray.push (symbols, 2)
                                    val () = emitTri (vb, va, evApex)
                                    val ppv = DynArray.sub (nodePrev, pv)
                                    val nRight = newNode (evApex, vb, cLeft)
                                  in
                                    DynArray.update (nodeAlive, gate, false);
                                    DynArray.update (nodeAlive, pv, false);
                                    linkNodes (ppv, nRight);
                                    linkNodes (nRight, nx);
                                    stack := nRight :: rest;
                                    stepStack ()
                                  end
                                else if rightMatch andalso nx <> gate then
                                  (* L: merges with right neighbor nx (vb -> evApex) *)
                                  let
                                    val () = DynArray.push (symbols, 1)
                                    val () = emitTri (vb, va, evApex)
                                    val nnx = DynArray.sub (nodeNext, nx)
                                    val nLeft = newNode (va, evApex, cRight)
                                  in
                                    DynArray.update (nodeAlive, gate, false);
                                    DynArray.update (nodeAlive, nx, false);
                                    linkNodes (pv, nLeft);
                                    linkNodes (nLeft, nnx);
                                    stack := nLeft :: rest;
                                    stepStack ()
                                  end
                                else
                                  (* S: split/merge event; look for evApex on current loop *)
                                  let
                                    val hit = findVertexOnLoop (nx, evApex)
                                  in
                                    if hit >= 0 andalso hit <> gate then
                                      let
                                        (* Count steps from nx to hit for deterministic split offset *)
                                        fun countOffset (cur, acc) =
                                          if cur = hit then acc
                                          else countOffset (DynArray.sub (nodeNext, cur), acc + 1)
                                        val offset = countOffset (nx, 0)
                                        val () = DynArray.push (symbols, 3)
                                        val () = DynArray.push (splitEvents, (0, offset))
                                        val () = emitTri (vb, va, evApex)
                                        val hitPrev = DynArray.sub (nodePrev, hit)
                                        val nLeft = newNode (va, evApex, cRight)
                                        val nRight = newNode (evApex, vb, cLeft)
                                      in
                                        DynArray.update (nodeAlive, gate, false);
                                        (* Left loop: pv -> nLeft -> hit ... hitPrev -> pv *)
                                        linkNodes (pv, nLeft);
                                        linkNodes (nLeft, hit);
                                        (* Wait: nLeft ends at evApex = Va(hit), and hitPrev ends at evApex? *)
                                        (* Yes! hitPrev goes ? -> evApex, while pv ends at va, and nx starts at vb! *)
                                        (* So Right loop: nRight (evApex->vb) -> nx ... hitPrev (ends at evApex) -> nRight *)
                                        (* Left loop: nLeft (va->evApex) -> hit (starts at evApex) ... pv (ends at va) -> nLeft *)
                                        linkNodes (hitPrev, nRight);
                                        linkNodes (nRight, nx);
                                        stack := nRight :: nLeft :: rest;
                                        stepStack ()
                                      end
                                    else
                                      (* Genus merge or pinch vertex: record evApex directly as split fallback *)
                                      let
                                        val () = DynArray.push (symbols, 3)
                                        val () = DynArray.push (splitEvents, (1, evApex))
                                        val () = emitTri (vb, va, evApex)
                                        val nLeft = newNode (va, evApex, cRight)
                                        val nRight = newNode (evApex, vb, cLeft)
                                      in
                                        DynArray.update (nodeAlive, gate, false);
                                        linkNodes (pv, nLeft);
                                        linkNodes (nLeft, nRight);
                                        linkNodes (nRight, nx);
                                        stack := nRight :: rest;
                                        stepStack ()
                                      end
                                  end
                              end
                          end
                      end
            in
              stepStack ()
            end

          fun loopComps f =
            if f >= numFaces then ()
            else
              (if not (Array.sub (faceVisited, f)) then traverseComponent f else ();
               loopComps (f + 1))
          val () = loopComps 0

          val numEncVerts = !nextEncVert
          val nSyms = DynArray.length symbols
          val nSplits = DynArray.length splitEvents
          val nStart = DynArray.length startFaces
          val nBnd = DynArray.length boundaryBits

          (* Serialize connectivity *)
          val () = ByteBuf.pushIntByte (buf, if useValence then 2 else 0)
          val () = pushVarUint32 (buf, numEncVerts)
          val () = pushVarUint32 (buf, numFaces)
          val () = ByteBuf.pushIntByte (buf, 1) (* num_attribute_data *)
          val () = pushVarUint32 (buf, nSyms)
          val () = pushVarUint32 (buf, nSplits)

          (* Start-face configurations *)
          val () = pushVarUint32 (buf, nStart)
          val () =
            let
              fun writeStarts i =
                if i >= nStart then ()
                else
                  let
                    val (f0, v0, f1, v1, f2, v2) = DynArray.sub (startFaces, i)
                    val mask = f0 + f1 * 2 + f2 * 4
                  in
                    ByteBuf.pushIntByte (buf, mask);
                    if f0 = 0 then pushVarUint32 (buf, v0) else ();
                    if f1 = 0 then pushVarUint32 (buf, v1) else ();
                    if f2 = 0 then pushVarUint32 (buf, v2) else ();
                    writeStarts (i + 1)
                  end
            in
              writeStarts 0
            end

          (* Split events *)
          val () =
            let
              fun writeSplits i =
                if i >= nSplits then ()
                else
                  let val (kind, val1) = DynArray.sub (splitEvents, i)
                  in
                    ByteBuf.pushIntByte (buf, kind);
                    pushVarUint32 (buf, val1);
                    writeSplits (i + 1)
                  end
            in
              writeSplits 0
            end

          (* Boundary bit stream *)
          val () = pushVarUint32 (buf, nBnd)
          val bndBytes = ransEncodeBits (DynArray.toList boundaryBits)
          val () = pushVarUint32 (buf, Word8Vector.length bndBytes)
          val () = ByteBuf.pushBytes (buf, bndBytes)

          (* CLERS symbols *)
          val () =
            if useValence then
              let
                val symVec = DynArray.toVector symbols
              in
                encodeSymbols (buf, symVec)
              end
            else
              let
                val bits = ref ([] : (int * int) list)
                fun addSym s =
                  case s of
                    0 => bits := (0, 128) :: (!bits) (* C: 0 *)
                  | 1 => bits := (0, 128) :: (0, 128) :: (1, 128) :: (!bits) (* L: 1 0 0 *)
                  | 2 => bits := (1, 128) :: (0, 128) :: (1, 128) :: (!bits) (* R: 1 0 1 *)
                  | 3 => bits := (0, 128) :: (1, 128) :: (1, 128) :: (!bits) (* S: 1 1 0 *)
                  | _ => bits := (1, 128) :: (1, 128) :: (1, 128) :: (!bits) (* E: 1 1 1 *)
                fun loopS i =
                  if i >= nSyms then ()
                  else (addSym (DynArray.sub (symbols, i)); loopS (i + 1))
                val () = loopS 0
                val symBytes = ransEncodeBits (List.rev (!bits))
              in
                pushVarUint32 (buf, Word8Vector.length symBytes);
                ByteBuf.pushBytes (buf, symBytes)
              end
        in
          (numEncVerts, DynArray.toVector outTris, DynArray.toVector encToOrig)
        end
    end

  fun decodeEdgeBreakerConnectivity (c : cursor, limits : MeshIoLimits.limits)
      : int * int vector =
    let
      val travType = readU8 c
      val () =
        if travType <> 0 andalso travType <> 2 then
          failUnsup ("DRACO_EB_TRAV", "unsupported EdgeBreaker traversal type " ^ Int.toString travType)
        else ()
      val numEncVerts = readVarUint32 c
      val () = MeshIoLimits.checkVertices (limits, numEncVerts)
      val numFaces = readVarUint32 c
      val () = MeshIoLimits.checkTriangles (limits, numFaces)
      val numAttrData = readU8 c
      val () =
        if numAttrData < 0 orelse numAttrData > #maxAttributes (MeshIoLimits.core limits) then
          failLim ("DRACO_EB_ATTRS", "EdgeBreaker attribute data count exceeds limit")
        else ()
      val numSyms = readVarUint32 c
      val () = MeshIoLimits.checkDracoSymbols (limits, numSyms)
      val numSplits = readVarUint32 c
      val () = MeshIoLimits.checkDracoSymbols (limits, numSplits)
    in
      if numFaces = 0 then
        (numEncVerts, Vector.fromList [])
      else
        let
          val nStart = readVarUint32 c
          val () = MeshIoLimits.checkTriangles (limits, nStart)
          val () =
            if nStart > numFaces then
              failComp ("DRACO_EB_STARTS_GT_FACES", "EdgeBreaker start face count exceeds numFaces")
            else if nStart > remaining c then
              failComp ("DRACO_EB_STARTS_EOF", "truncated EdgeBreaker start face table")
            else if IntInf.+ (IntInf.fromInt nStart, IntInf.fromInt numSyms) <> IntInf.fromInt numFaces then
              failComp ("DRACO_EB_FACE_SUM", "EdgeBreaker nStart + numSyms does not match numFaces")
            else if IntInf.> (IntInf.* (IntInf.fromInt numSplits, IntInf.fromInt 2), IntInf.fromInt (remaining c)) then
              failComp ("DRACO_EB_SPLITS_EOF", "truncated EdgeBreaker split event table")
            else if IntInf.> (IntInf.* (IntInf.fromInt numFaces, IntInf.fromInt 3), IntInf.fromInt Array.maxLen) then
              failLim ("DRACO_EB_ARRAY_MAX", "EdgeBreaker triangle index count exceeds array capacity")
            else ()
          val startFaces = Array.tabulate (nStart, fn _ =>
            let
              val mask = readU8 c
              val f0 = mask mod 2
              val f1 = (mask div 2) mod 2
              val f2 = (mask div 4) mod 2
              val v0 = if f0 = 0 then readVarUint32 c else ~1
              val v1 = if f1 = 0 then readVarUint32 c else ~1
              val v2 = if f2 = 0 then readVarUint32 c else ~1
            in
              (f0, v0, f1, v1, f2, v2)
            end)
          val splitEvents = Array.tabulate (numSplits, fn _ =>
            let
              val k = readU8 c
              val v = readVarUint32 c
            in
              (k, v)
            end)
          val nBnd = readVarUint32 c
          val () = MeshIoLimits.checkDracoSymbols (limits, nBnd)
          val bndLen = readVarUint32 c
          val bndBuf = readBytesVec (c, limits, bndLen)
          val bndDec = makeRansBitDecoder bndBuf

          val symVec =
            if travType = 2 then
              decodeSymbols (c, limits, numSyms)
            else
              let
                val symLen = readVarUint32 c
                val symBuf = readBytesVec (c, limits, symLen)
                val symDec = makeRansBitDecoder symBuf
                val out = Array.array (numSyms, 0)
                fun readSym i =
                  if i >= numSyms then ()
                  else
                    let
                      val b0 = ransDecodeBit (symDec, 128)
                      val s =
                        if b0 = 0 then 0
                        else
                          let
                            val b1 = ransDecodeBit (symDec, 128)
                            val b2 = ransDecodeBit (symDec, 128)
                          in
                            case (b1, b2) of
                              (0, 0) => 1
                            | (0, 1) => 2
                            | (1, 0) => 3
                            | _ => 4
                          end
                    in
                      Array.update (out, i, s);
                      readSym (i + 1)
                    end
                val () = readSym 0
              in
                Array.vector out
              end

          val maxOutTris = numFaces * 3
          val outTris = DynArray.new (maxOutTris, 0)
          val nodeVa = DynArray.new (numFaces + 16, 0)
          val nodeVb = DynArray.new (numFaces + 16, 0)
          val nodePrev = DynArray.new (numFaces + 16, ~1)
          val nodeNext = DynArray.new (numFaces + 16, ~1)
          val nodeAlive = DynArray.new (numFaces + 16, false)

          fun newNode (va, vb) =
            let val id = DynArray.length nodeVa
            in
              DynArray.push (nodeVa, va);
              DynArray.push (nodeVb, vb);
              DynArray.push (nodePrev, ~1);
              DynArray.push (nodeNext, ~1);
              DynArray.push (nodeAlive, true);
              id
            end

          fun linkNodes (a, b) =
            if a < 0 orelse b < 0 orelse a >= DynArray.length nodeNext orelse b >= DynArray.length nodePrev then
              failComp ("DRACO_EB_LINK", "corrupted EdgeBreaker boundary loop link")
            else
              (DynArray.update (nodeNext, a, b); DynArray.update (nodePrev, b, a))

          val nextV = ref 0
          val symIdx = ref 0
          val splitIdx = ref 0
          val bndIdx = ref 0

          fun nextAllocV () =
            let val v = !nextV
            in
              if v >= numEncVerts then
                failComp ("DRACO_EB_VERT_OOB", "EdgeBreaker exceeded numEncodedVertices")
              else (nextV := v + 1; v)
            end

          fun emitTri (a, b, cv) =
            if DynArray.length outTris >= maxOutTris then
              failComp ("DRACO_EB_TOO_MANY_FACES", "EdgeBreaker emitted more triangles than numFaces")
            else if a < 0 orelse a >= numEncVerts orelse b < 0 orelse b >= numEncVerts orelse cv < 0 orelse cv >= numEncVerts then
              failComp ("DRACO_EB_IDX_OOB", "EdgeBreaker decoded out-of-range vertex index")
            else
              (DynArray.push (outTris, a);
               DynArray.push (outTris, b);
               DynArray.push (outTris, cv))

          fun decodeComponent compIdx =
            let
              val (f0, ev0Raw, f1, ev1Raw, f2, ev2Raw) = Array.sub (startFaces, compIdx)
              val v0 = if f0 = 1 then nextAllocV () else ev0Raw
              val v1 = if f1 = 1 then nextAllocV () else ev1Raw
              val v2 = if f2 = 1 then nextAllocV () else ev2Raw
              val () = emitTri (v0, v1, v2)
              val e0 = newNode (v0, v1)
              val e1 = newNode (v1, v2)
              val e2 = newNode (v2, v0)
              val () = (linkNodes (e0, e1); linkNodes (e1, e2); linkNodes (e2, e0))
              val stack = ref [e0]

              fun stepStack () =
                case !stack of
                  [] => ()
                | gate :: rest =>
                    if gate < 0 orelse not (DynArray.sub (nodeAlive, gate)) then
                      (stack := rest; stepStack ())
                    else if !bndIdx >= nBnd then
                      failComp ("DRACO_EB_BND_EOF", "EdgeBreaker boundary stream exhausted")
                    else
                      let
                        val isBnd = ransDecodeBit (bndDec, 128)
                        val () = bndIdx := !bndIdx + 1
                      in
                        if isBnd = 1 then
                          let
                            val pv = DynArray.sub (nodePrev, gate)
                            val nx = DynArray.sub (nodeNext, gate)
                            val () = DynArray.update (nodeAlive, gate, false)
                          in
                            if pv = gate orelse nx = gate orelse pv < 0 orelse nx < 0 then
                              (stack := rest; stepStack ())
                            else if pv = nx then
                              (DynArray.update (nodeAlive, pv, false);
                               stack := rest;
                               stepStack ())
                            else
                              (linkNodes (pv, nx);
                               stack := nx :: rest;
                               stepStack ())
                          end
                        else if !symIdx >= numSyms then
                          failComp ("DRACO_EB_SYM_EOF", "EdgeBreaker symbol stream exhausted")
                        else
                          let
                            val sym = Vector.sub (symVec, !symIdx)
                            val () = symIdx := !symIdx + 1
                            val va = DynArray.sub (nodeVa, gate)
                            val vb = DynArray.sub (nodeVb, gate)
                            val pv = DynArray.sub (nodePrev, gate)
                            val nx = DynArray.sub (nodeNext, gate)
                          in
                            case sym of
                              0 => (* C *)
                                if pv < 0 orelse nx < 0 then
                                  failComp ("DRACO_EB_BAD_C", "invalid EdgeBreaker C symbol boundary")
                                else
                                  let
                                    val vApex = nextAllocV ()
                                    val () = emitTri (vb, va, vApex)
                                    val nLeft = newNode (va, vApex)
                                    val nRight = newNode (vApex, vb)
                                  in
                                    DynArray.update (nodeAlive, gate, false);
                                    linkNodes (pv, nLeft);
                                    linkNodes (nLeft, nRight);
                                    linkNodes (nRight, nx);
                                    stack := nRight :: rest;
                                    stepStack ()
                                  end
                            | 1 => (* L *)
                                if pv < 0 orelse nx < 0 orelse nx = gate orelse not (DynArray.sub (nodeAlive, nx)) then
                                  failComp ("DRACO_EB_BAD_L", "invalid EdgeBreaker L symbol")
                                else
                                  let
                                    val vApex = DynArray.sub (nodeVb, nx)
                                    val () = emitTri (vb, va, vApex)
                                    val nnx = DynArray.sub (nodeNext, nx)
                                    val () = if nnx < 0 then failComp ("DRACO_EB_BAD_L", "broken EdgeBreaker L loop") else ()
                                    val nLeft = newNode (va, vApex)
                                  in
                                    DynArray.update (nodeAlive, gate, false);
                                    DynArray.update (nodeAlive, nx, false);
                                    linkNodes (pv, nLeft);
                                    linkNodes (nLeft, nnx);
                                    stack := nLeft :: rest;
                                    stepStack ()
                                  end
                            | 2 => (* R *)
                                if pv < 0 orelse nx < 0 orelse pv = gate orelse not (DynArray.sub (nodeAlive, pv)) then
                                  failComp ("DRACO_EB_BAD_R", "invalid EdgeBreaker R symbol")
                                else
                                  let
                                    val vApex = DynArray.sub (nodeVa, pv)
                                    val () = emitTri (vb, va, vApex)
                                    val ppv = DynArray.sub (nodePrev, pv)
                                    val () = if ppv < 0 then failComp ("DRACO_EB_BAD_R", "broken EdgeBreaker R loop") else ()
                                    val nRight = newNode (vApex, vb)
                                  in
                                    DynArray.update (nodeAlive, gate, false);
                                    DynArray.update (nodeAlive, pv, false);
                                    linkNodes (ppv, nRight);
                                    linkNodes (nRight, nx);
                                    stack := nRight :: rest;
                                    stepStack ()
                                  end
                            | 3 => (* S *)
                                if !splitIdx >= numSplits then
                                  failComp ("DRACO_EB_SPLIT_EOF", "EdgeBreaker split event exhausted")
                                else if pv < 0 orelse nx < 0 then
                                  failComp ("DRACO_EB_SPLIT_LOOP", "broken EdgeBreaker S loop")
                                else
                                  let
                                    val (kind, arg) = Array.sub (splitEvents, !splitIdx)
                                    val () = splitIdx := !splitIdx + 1
                                  in
                                    if kind = 0 then
                                      if arg < 0 orelse arg > numFaces * 3 + 16 then
                                        failComp ("DRACO_EB_SPLIT_OOB", "EdgeBreaker split offset out of range")
                                      else
                                        let
                                          fun walk (cur, rem) =
                                            if cur < 0 then failComp ("DRACO_EB_SPLIT_LOOP", "broken loop on split")
                                            else if rem <= 0 then cur
                                            else walk (DynArray.sub (nodeNext, cur), rem - 1)
                                          val hit = walk (nx, arg)
                                          val () =
                                            if hit < 0 orelse hit = gate orelse not (DynArray.sub (nodeAlive, hit)) then
                                              failComp ("DRACO_EB_SPLIT_HIT", "invalid EdgeBreaker split target")
                                            else ()
                                          val hitPrev = DynArray.sub (nodePrev, hit)
                                          val () =
                                            if hitPrev < 0 then
                                              failComp ("DRACO_EB_SPLIT_LOOP", "broken loop on split target")
                                            else ()
                                          val vApex = DynArray.sub (nodeVa, hit)
                                          val () = emitTri (vb, va, vApex)
                                          val nLeft = newNode (va, vApex)
                                          val nRight = newNode (vApex, vb)
                                        in
                                          DynArray.update (nodeAlive, gate, false);
                                          linkNodes (pv, nLeft);
                                          linkNodes (nLeft, hit);
                                          linkNodes (hitPrev, nRight);
                                          linkNodes (nRight, nx);
                                          stack := nRight :: nLeft :: rest;
                                          stepStack ()
                                        end
                                    else
                                      let
                                        val vApex = arg
                                        val () = emitTri (vb, va, vApex)
                                        val nLeft = newNode (va, vApex)
                                        val nRight = newNode (vApex, vb)
                                      in
                                        DynArray.update (nodeAlive, gate, false);
                                        linkNodes (pv, nLeft);
                                        linkNodes (nLeft, nRight);
                                        linkNodes (nRight, nx);
                                        stack := nRight :: rest;
                                        stepStack ()
                                      end
                                  end
                            | _ => (* E *)
                                if pv < 0 orelse nx < 0 orelse pv = gate orelse nx = gate
                                   orelse not (DynArray.sub (nodeAlive, pv))
                                   orelse not (DynArray.sub (nodeAlive, nx))
                                then
                                  failComp ("DRACO_EB_BAD_E", "invalid EdgeBreaker E symbol")
                                else
                                  let
                                    val vApex = DynArray.sub (nodeVa, pv)
                                    val () = emitTri (vb, va, vApex)
                                    val ppv = DynArray.sub (nodePrev, pv)
                                    val nnx = DynArray.sub (nodeNext, nx)
                                  in
                                    DynArray.update (nodeAlive, gate, false);
                                    DynArray.update (nodeAlive, pv, false);
                                    DynArray.update (nodeAlive, nx, false);
                                    if ppv = nx orelse pv = nnx orelse ppv < 0 orelse nnx < 0 then
                                      stack := rest
                                    else
                                      (linkNodes (ppv, nnx); stack := nnx :: rest);
                                    stepStack ()
                                  end
                          end
                      end
            in
              stepStack ()
            end

          fun loopStarts i =
            if i >= nStart then ()
            else (decodeComponent i; loopStarts (i + 1))
          val () = loopStarts 0
          val tris = DynArray.toVector outTris
        in
          if Vector.length tris <> numFaces * 3 then
            failComp ("DRACO_EB_COUNT", "decoded face count does not match header")
          else
            (numEncVerts, tris)
        end
    end

  (* ---- Sequential Connectivity ---- *)

  fun encodeSequentialConnectivity (buf : ByteBuf.t, numVerts : int, indices : int vector) : unit =
    let
      val nIdx = Vector.length indices
      val numFaces = nIdx div 3
    in
      pushVarUint32 (buf, numFaces);
      pushVarUint32 (buf, numVerts);
      ByteBuf.pushIntByte (buf, 0); (* compressed indices *)
      let
        val deltas = Array.array (nIdx, 0)
        fun loop (i, lastV) =
          if i >= nIdx then ()
          else
            let
              val v = Vector.sub (indices, i)
              val zz = zigzagInt (v - lastV)
            in
              Array.update (deltas, i, zz);
              loop (i + 1, v)
            end
        val () = loop (0, 0)
      in
        encodeSymbols (buf, Array.vector deltas)
      end
    end

  fun decodeSequentialConnectivity (c : cursor, limits : MeshIoLimits.limits) : int * int vector =
    let
      val numFaces = readVarUint32 c
      val () = MeshIoLimits.checkTriangles (limits, numFaces)
      val numVerts = readVarUint32 c
      val () = MeshIoLimits.checkVertices (limits, numVerts)
      val method = readU8 c
    in
      if numFaces = 0 then (numVerts, Vector.fromList [])
      else
        let
          val nIdxInf = IntInf.* (IntInf.fromInt numFaces, IntInf.fromInt 3)
          val () =
            if IntInf.> (nIdxInf, IntInf.fromInt Array.maxLen) then
              failLim ("DRACO_SEQ_ARRAY_MAX", "sequential index count exceeds array capacity")
            else ()
          val nIdx = IntInf.toInt nIdxInf
        in
          case method of
            0 =>
              let
                val deltas = decodeSymbols (c, limits, nIdx)
                val out = Array.array (nIdx, 0)
                fun loop (i, lastV) =
                  if i >= nIdx then ()
                  else
                    let
                      val v =
                        lastV + unzigzagInt (Vector.sub (deltas, i))
                        handle Overflow =>
                          failComp ("DRACO_SEQ_IDX_OVERFLOW", "sequential index delta overflow")
                    in
                      if v < 0 orelse v >= numVerts then
                        failComp ("DRACO_SEQ_IDX_OOB", "sequential index out of range")
                      else
                        (Array.update (out, i, v); loop (i + 1, v))
                    end
                val () = loop (0, 0)
              in
                (numVerts, Array.vector out)
              end
          | 1 =>
              let
                val bytesPerIdx =
                  if numVerts < 256 then 1
                  else if numVerts < 65536 then 2
                  else if numVerts < 16777216 then 3
                  else 4
                val need = IntInf.* (IntInf.fromInt nIdx, IntInf.fromInt bytesPerIdx)
                val () =
                  if need > IntInf.fromInt (remaining c) then
                    failComp ("DRACO_SEQ_UNCOMP_EOF", "truncated uncompressed sequential index buffer")
                  else ()
                val out = Array.array (nIdx, 0)
                fun readIdx () =
                  case bytesPerIdx of
                    1 => readU8 c
                  | 2 => readU16LE c
                  | 3 =>
                      let
                        val b0 = readU8 c
                        val b1 = readU8 c
                        val b2 = readU8 c
                      in
                        b0 + b1 * 256 + b2 * 65536
                      end
                  | _ => Word32.toInt (readU32LE c)
                fun loop i =
                  if i >= nIdx then ()
                  else
                    let val v = readIdx ()
                    in
                      if v < 0 orelse v >= numVerts then
                        failComp ("DRACO_SEQ_IDX_OOB", "uncompressed index out of range")
                      else
                        (Array.update (out, i, v); loop (i + 1))
                    end
                val () = loop 0
              in
                (numVerts, Array.vector out)
              end
          | _ => failUnsup ("DRACO_SEQ_METHOD", "unsupported sequential index method " ^ Int.toString method)
        end
    end

  (* ---- Quantization & Octahedral Normal Transforms ---- *)

  fun quantizeReals (vals : RealVector.vector, numVerts : int, comps : int, bits : int)
      : int array * real vector * real =
    let
      val maxQ = pow2Int bits - 1
      val maxQReal = Real.fromInt maxQ
      val minArr = Array.array (comps, 0.0)
      val maxArr = Array.array (comps, 0.0)
      val () =
        if numVerts > 0 then
          let
            fun initC k =
              if k >= comps then ()
              else
                let val v0 = RealVector.sub (vals, k)
                in Array.update (minArr, k, v0); Array.update (maxArr, k, v0); initC (k + 1) end
            val () = initC 0
            fun scanV i =
              if i >= numVerts then ()
              else
                let
                  fun scanC k =
                    if k >= comps then ()
                    else
                      let
                        val v = RealVector.sub (vals, i * comps + k)
                      in
                        if v < Array.sub (minArr, k) then Array.update (minArr, k, v) else ();
                        if v > Array.sub (maxArr, k) then Array.update (maxArr, k, v) else ();
                        scanC (k + 1)
                      end
                in
                  scanC 0; scanV (i + 1)
                end
            val () = scanV 1
          in () end
        else ()
      val maxDiff =
        let
          fun loop (k, mx) =
            if k >= comps then mx
            else
              let val d = Array.sub (maxArr, k) - Array.sub (minArr, k)
              in loop (k + 1, if d > mx then d else mx) end
        in
          loop (0, 0.0)
        end
      val range = if maxDiff <= 0.0 orelse not (Real.isFinite maxDiff) then 1.0 else maxDiff
      val qOut = Array.array (numVerts * comps, 0)
      val () =
        let
          fun qLoop i =
            if i >= numVerts * comps then ()
            else
              let
                val k = i mod comps
                val mn = Array.sub (minArr, k)
                val v = RealVector.sub (vals, i)
                val q = clampInt (Real.round ((v - mn) * maxQReal / range), 0, maxQ)
              in
                Array.update (qOut, i, q);
                qLoop (i + 1)
              end
        in
          qLoop 0
        end
    in
      (qOut, Array.vector minArr, range)
    end

  fun dequantizeReals (qVals : int array, numVerts : int, comps : int,
                       mins : real vector, range : real, bits : int) : RealVector.vector =
    let
      val maxQ = Real.fromInt (pow2Int bits - 1)
      val out = RealArray.array (numVerts * comps, 0.0)
      fun loop i =
        if i >= numVerts * comps then ()
        else
          let
            val k = i mod comps
            val mn = Vector.sub (mins, k)
            val r = mn + (Real.fromInt (Array.sub (qVals, i)) / maxQ) * range
          in
            if not (Real.isFinite r) then
              MeshError.fail (MeshError.Degenerate, "DRACO_NONFINITE",
                "dequantized Draco attribute value is non-finite")
            else ();
            RealArray.update (out, i, r);
            loop (i + 1)
          end
      val () = loop 0
    in
      RealArray.vector out
    end

  fun octQuantizeOne (nx : real, ny : real, nz : real, bits : int) : int * int =
    let
      val maxVal = pow2Int bits - 2
      val maxReal = Real.fromInt maxVal
      val (ux, uy, uz) =
        if not (Real.isFinite nx andalso Real.isFinite ny andalso Real.isFinite nz) then
          (0.0, 0.0, 1.0)
        else
          let val len = Math.sqrt (nx * nx + ny * ny + nz * nz)
          in if Real.isFinite len andalso len > 0.0 then (nx / len, ny / len, nz / len) else (0.0, 0.0, 1.0) end
      val l1 = Real.abs ux + Real.abs uy + Real.abs uz
      val ox0 = if l1 > 0.0 then ux / l1 else 0.0
      val oy0 = if l1 > 0.0 then uy / l1 else 0.0
      val (ox, oy) =
        if uz < 0.0 then
          ((1.0 - Real.abs oy0) * (if ox0 >= 0.0 then 1.0 else ~1.0),
           (1.0 - Real.abs ox0) * (if oy0 >= 0.0 then 1.0 else ~1.0))
        else (ox0, oy0)
      val s0 = clampInt (Real.round ((ox * 0.5 + 0.5) * maxReal), 0, maxVal)
      val t0 = clampInt (Real.round ((oy * 0.5 + 0.5) * maxReal), 0, maxVal)
      (* Canonicalize diamond boundary *)
      val center = maxVal div 2
      val (s1, t1) =
        if (s0 = 0 orelse s0 = maxVal) andalso (t0 = 0 orelse t0 = maxVal) then (0, 0)
        else if s0 = maxVal andalso t0 < center then (0, t0)
        else if s0 = maxVal andalso t0 > center then (0, maxVal - t0)
        else if t0 = maxVal andalso s0 < center then (s0, 0)
        else if t0 = maxVal andalso s0 > center then (maxVal - s0, 0)
        else (s0, t0)
    in
      (s1, t1)
    end

  fun octDequantizeOne (sRaw : int, tRaw : int, bits : int) : real * real * real =
    let
      val maxVal = pow2Int bits - 2
      val maxReal = Real.fromInt maxVal
      val s = clampInt (sRaw, 0, maxVal)
      val t = clampInt (tRaw, 0, maxVal)
      val ox0 = (Real.fromInt s / maxReal) * 2.0 - 1.0
      val oy0 = (Real.fromInt t / maxReal) * 2.0 - 1.0
      val oz = 1.0 - Real.abs ox0 - Real.abs oy0
      val (ox, oy) =
        if oz < 0.0 then
          ((1.0 - Real.abs oy0) * (if ox0 >= 0.0 then 1.0 else ~1.0),
           (1.0 - Real.abs ox0) * (if oy0 >= 0.0 then 1.0 else ~1.0))
        else (ox0, oy0)
      val len = Math.sqrt (ox * ox + oy * oy + oz * oz)
    in
      if Real.isFinite len andalso len > 0.0 then (ox / len, oy / len, oz / len) else (0.0, 0.0, 1.0)
    end

  (* ---- Prediction Schemes ---- *)

  fun predToByte p =
    case p of
      PredNone => 255
    | PredDifference => 0
    | PredParallelogram => 1
    | PredMultiParallelogram => 2
    | PredConstrainedMultiParallelogram => 3
    | PredTexCoordsPortable => 4
    | PredGeometricNormal => 5

  fun byteToPred b =
    case b of
      255 => PredNone
    | 0 => PredDifference
    | 1 => PredParallelogram
    | 2 => PredMultiParallelogram
    | 3 => PredConstrainedMultiParallelogram
    | 4 => PredTexCoordsPortable
    | 5 => PredGeometricNormal
    | _ => failUnsup ("DRACO_PRED_SCHEME", "unsupported Draco prediction scheme " ^ Int.toString b)

  (* Build per-vertex incoming parallelogram tuples (a, b, d) ordered by first visit of v *)
  fun computeParallelograms (numVerts : int, indicesOpt : int vector option) : (int * int * int) list array =
    let
      val para = Array.array (numVerts, [] : (int * int * int) list)
    in
      case indicesOpt of
        NONE => para
      | SOME indices =>
          let
            val nIdx = Vector.length indices
            val nTris = nIdx div 3
            val opp = buildCornerTable (numVerts, indices)
            fun addTri f =
              if f >= nTris then ()
              else
                let
                  val c0 = f * 3
                  val c1 = c0 + 1
                  val c2 = c0 + 2
                  val v0 = Vector.sub (indices, c0)
                  val v1 = Vector.sub (indices, c1)
                  val v2 = Vector.sub (indices, c2)
                  fun tryCorner (c, va, vb, vc) =
                    if vc > va andalso vc > vb then
                      let val oc = Array.sub (opp, c)
                      in
                        if oc >= 0 then
                          let val vd = Vector.sub (indices, oc)
                          in
                            if vd < vc then
                              let val cur = Array.sub (para, vc)
                              in
                                if List.length cur < 4 then
                                  Array.update (para, vc, (va, vb, vd) :: cur)
                                else ()
                              end
                            else ()
                          end
                        else ()
                      end
                    else ()
                in
                  tryCorner (c0, v1, v2, v0);
                  tryCorner (c1, v2, v0, v1);
                  tryCorner (c2, v0, v1, v2);
                  addTri (f + 1)
                end
            val () = addTri 0
          in
            para
          end
    end

  fun computeGeometricNormals (numVerts : int, posOpt : RealVector.vector option,
                               indicesOpt : int vector option) : RealVector.vector option =
    case (posOpt, indicesOpt) of
      (SOME pos, SOME idxs) =>
        let
          val acc = RealArray.array (numVerts * 3, 0.0)
          val nTris = Vector.length idxs div 3
          fun accum f =
            if f >= nTris then ()
            else
              let
                val i0 = Vector.sub (idxs, f * 3)
                val i1 = Vector.sub (idxs, f * 3 + 1)
                val i2 = Vector.sub (idxs, f * 3 + 2)
                val x0 = RealVector.sub (pos, i0 * 3)
                val y0 = RealVector.sub (pos, i0 * 3 + 1)
                val z0 = RealVector.sub (pos, i0 * 3 + 2)
                val ux = RealVector.sub (pos, i1 * 3) - x0
                val uy = RealVector.sub (pos, i1 * 3 + 1) - y0
                val uz = RealVector.sub (pos, i1 * 3 + 2) - z0
                val vx = RealVector.sub (pos, i2 * 3) - x0
                val vy = RealVector.sub (pos, i2 * 3 + 1) - y0
                val vz = RealVector.sub (pos, i2 * 3 + 2) - z0
                val nx = uy * vz - uz * vy
                val ny = uz * vx - ux * vz
                val nz = ux * vy - uy * vx
                fun addV idx =
                  (RealArray.update (acc, idx * 3, RealArray.sub (acc, idx * 3) + nx);
                   RealArray.update (acc, idx * 3 + 1, RealArray.sub (acc, idx * 3 + 1) + ny);
                   RealArray.update (acc, idx * 3 + 2, RealArray.sub (acc, idx * 3 + 2) + nz))
              in
                addV i0; addV i1; addV i2;
                accum (f + 1)
              end
          val () = accum 0
          fun normV v =
            if v >= numVerts then ()
            else
              let
                val x = RealArray.sub (acc, v * 3)
                val y = RealArray.sub (acc, v * 3 + 1)
                val z = RealArray.sub (acc, v * 3 + 2)
                val len = Math.sqrt (x * x + y * y + z * z)
              in
                if len > 1.0e~12 then
                  (RealArray.update (acc, v * 3, x / len);
                   RealArray.update (acc, v * 3 + 1, y / len);
                   RealArray.update (acc, v * 3 + 2, z / len))
                else
                  (RealArray.update (acc, v * 3, 0.0);
                   RealArray.update (acc, v * 3 + 1, 0.0);
                   RealArray.update (acc, v * 3 + 2, 1.0));
                normV (v + 1)
              end
          val () = normV 0
        in
          SOME (RealArray.vector acc)
        end
    | _ => NONE

  fun texCoordPredict (posVec : RealVector.vector, qUv : int array, a : int, b : int, v : int, d : int, flip : int)
      : int * int =
    let
      val ax = RealVector.sub (posVec, a * 3)
      val ay = RealVector.sub (posVec, a * 3 + 1)
      val az = RealVector.sub (posVec, a * 3 + 2)
      val bx = RealVector.sub (posVec, b * 3)
      val by = RealVector.sub (posVec, b * 3 + 1)
      val bz = RealVector.sub (posVec, b * 3 + 2)
      val cx = RealVector.sub (posVec, v * 3)
      val cy = RealVector.sub (posVec, v * 3 + 1)
      val cz = RealVector.sub (posVec, v * 3 + 2)
      val dx = RealVector.sub (posVec, d * 3)
      val dy = RealVector.sub (posVec, d * 3 + 1)
      val dz = RealVector.sub (posVec, d * 3 + 2)
      val ex = bx - ax
      val ey = by - ay
      val ez = bz - az
      val eLenSq = ex * ex + ey * ey + ez * ez
      val uva0 = Array.sub (qUv, a * 2)
      val uva1 = Array.sub (qUv, a * 2 + 1)
      val uvb0 = Array.sub (qUv, b * 2)
      val uvb1 = Array.sub (qUv, b * 2 + 1)
    in
      if eLenSq <= 1.0e~20 then
        (uva0, uva1)
      else
        let
          (* Triangle (a, b, d) gives reference plane normal *)
          val adx = dx - ax
          val ady = dy - ay
          val adz = dz - az
          val nx = ey * adz - ez * ady
          val ny = ez * adx - ex * adz
          val nz = ex * ady - ey * adx
          (* Orthogonal vector in plane of (a,b,d) perpendicular to e = b - a *)
          val px = ny * ez - nz * ey
          val py = nz * ex - nx * ez
          val pz = nx * ey - ny * ex
          val pLenSq = px * px + py * py + pz * pz
          val acx = cx - ax
          val acy = cy - ay
          val acz = cz - az
          val s = (acx * ex + acy * ey + acz * ez) / eLenSq
          val t =
            if pLenSq > 1.0e~20 then
              (acx * px + acy * py + acz * pz) / Math.sqrt (pLenSq * eLenSq)
            else 0.0
          val du = Real.fromInt (uvb0 - uva0)
          val dv = Real.fromInt (uvb1 - uva1)
          val sign = if flip = 1 then ~1.0 else 1.0
          val pu = Real.fromInt uva0 + s * du - sign * t * dv
          val pv = Real.fromInt uva1 + s * dv + sign * t * du
          val ru =
            if Real.isFinite pu then
              Real.round pu handle Overflow => failComp ("DRACO_PRED_TC_OVERFLOW", "texcoord prediction overflow")
                                 | Domain => failComp ("DRACO_PRED_TC_OVERFLOW", "texcoord prediction non-finite")
            else failComp ("DRACO_PRED_TC_OVERFLOW", "texcoord prediction non-finite")
          val rv =
            if Real.isFinite pv then
              Real.round pv handle Overflow => failComp ("DRACO_PRED_TC_OVERFLOW", "texcoord prediction overflow")
                                 | Domain => failComp ("DRACO_PRED_TC_OVERFLOW", "texcoord prediction non-finite")
            else failComp ("DRACO_PRED_TC_OVERFLOW", "texcoord prediction non-finite")
        in
          (ru, rv)
        end
    end

  fun paraAt (para : (int * int * int) list array, v : int) : (int * int * int) list =
    if v >= 0 andalso v < Array.length para then Array.sub (para, v) else []

  fun encodeIntAttrWithPred (buf : ByteBuf.t, qVals : int array, numVerts : int, comps : int,
                             pred : prediction_scheme, para : (int * int * int) list array,
                             posOpt : RealVector.vector option, geomNormalsOpt : RealVector.vector option,
                             octBitsOpt : int option) : unit =
    let
      val totalSyms = numVerts * comps
      val residuals = Array.array (totalSyms, 0)
      val auxBits = ref ([] : (int * int) list)
      val effectivePred =
        case pred of
          PredTexCoordsPortable =>
            if comps = 2 andalso isSome posOpt then PredTexCoordsPortable else PredDifference
        | PredGeometricNormal =>
            if comps = 2 andalso isSome geomNormalsOpt andalso isSome octBitsOpt then PredGeometricNormal
            else PredDifference
        | _ => pred

      val () = ByteBuf.pushIntByte (buf, predToByte effectivePred)

      fun predictAt v =
        case effectivePred of
          PredNone =>
            let
              fun cLoop k =
                if k >= comps then ()
                else
                  let val idx = v * comps + k
                  in Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx))); cLoop (k + 1) end
            in cLoop 0 end
        | PredDifference =>
            let
              fun cLoop k =
                if k >= comps then ()
                else
                  let
                    val idx = v * comps + k
                    val p = if v = 0 then 0 else Array.sub (qVals, (v - 1) * comps + k)
                    val r = Array.sub (qVals, idx) - p
                  in
                    Array.update (residuals, idx, zigzagInt r);
                    cLoop (k + 1)
                  end
            in cLoop 0 end
        | PredParallelogram =>
            (case paraAt (para, v) of
               (a, b, d) :: _ =>
                 let
                   fun cLoop k =
                     if k >= comps then ()
                     else
                       let
                         val idx = v * comps + k
                         val p = Array.sub (qVals, a * comps + k) + Array.sub (qVals, b * comps + k)
                                 - Array.sub (qVals, d * comps + k)
                       in
                         Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx) - p));
                         cLoop (k + 1)
                       end
                 in cLoop 0 end
             | [] =>
                 let
                   fun cLoop k =
                     if k >= comps then ()
                     else
                       let
                         val idx = v * comps + k
                         val p = if v = 0 then 0 else Array.sub (qVals, (v - 1) * comps + k)
                       in
                         Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx) - p));
                         cLoop (k + 1)
                       end
                 in cLoop 0 end)
        | PredMultiParallelogram =>
            let val plist = paraAt (para, v)
            in
              if null plist then
                let
                  fun cLoop k =
                    if k >= comps then ()
                    else
                      let
                        val idx = v * comps + k
                        val p = if v = 0 then 0 else Array.sub (qVals, (v - 1) * comps + k)
                      in
                        Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx) - p));
                        cLoop (k + 1)
                      end
                in cLoop 0 end
              else
                let
                  val cnt = List.length plist
                  fun cLoop k =
                    if k >= comps then ()
                    else
                      let
                        val idx = v * comps + k
                        val sum = List.foldl (fn ((a, b, d), acc) =>
                          acc + Array.sub (qVals, a * comps + k) + Array.sub (qVals, b * comps + k)
                              - Array.sub (qVals, d * comps + k)) 0 plist
                        val p = sum div cnt
                      in
                        Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx) - p));
                        cLoop (k + 1)
                      end
                in cLoop 0 end
            end
        | PredConstrainedMultiParallelogram =>
            let val plist = paraAt (para, v)
            in
              if null plist then
                let
                  fun cLoop k =
                    if k >= comps then ()
                    else
                      let
                        val idx = v * comps + k
                        val p = if v = 0 then 0 else Array.sub (qVals, (v - 1) * comps + k)
                      in
                        Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx) - p));
                        cLoop (k + 1)
                      end
                in cLoop 0 end
              else
                let
                  (* Select parallelograms that agree closely with actual value *)
                  val chosen = ref ([] : (int * int * int) list)
                  val () =
                    List.app (fn tri as (a, b, d) =>
                      let
                        val p0 = Array.sub (qVals, a * comps) + Array.sub (qVals, b * comps)
                                 - Array.sub (qVals, d * comps)
                        val deltaPrev =
                          if v = 0 then 1000000
                          else Int.abs (Array.sub (qVals, v * comps) - Array.sub (qVals, (v - 1) * comps))
                        val useIt = Int.abs (Array.sub (qVals, v * comps) - p0) <= deltaPrev
                      in
                        auxBits := (if useIt then 1 else 0, 128) :: (!auxBits);
                        if useIt then chosen := tri :: (!chosen) else ()
                      end) plist
                  val used = !chosen
                in
                  if null used then
                    let
                      fun cLoop k =
                        if k >= comps then ()
                        else
                          let
                            val idx = v * comps + k
                            val p = if v = 0 then 0 else Array.sub (qVals, (v - 1) * comps + k)
                          in
                            Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx) - p));
                            cLoop (k + 1)
                          end
                    in cLoop 0 end
                  else
                    let
                      val cnt = List.length used
                      fun cLoop k =
                        if k >= comps then ()
                        else
                          let
                            val idx = v * comps + k
                            val sum = List.foldl (fn ((a, b, d), acc) =>
                              acc + Array.sub (qVals, a * comps + k) + Array.sub (qVals, b * comps + k)
                                  - Array.sub (qVals, d * comps + k)) 0 used
                            val p = sum div cnt
                          in
                            Array.update (residuals, idx, zigzagInt (Array.sub (qVals, idx) - p));
                            cLoop (k + 1)
                          end
                    in cLoop 0 end
                end
            end
        | PredTexCoordsPortable =>
            (case (posOpt, paraAt (para, v)) of
               (SOME posVec, (a, b, d) :: _) =>
                 let
                   val u0 = Array.sub (qVals, v * 2)
                   val u1 = Array.sub (qVals, v * 2 + 1)
                   val (p0a, p0b) = texCoordPredict (posVec, qVals, a, b, v, d, 0)
                   val (p1a, p1b) = texCoordPredict (posVec, qVals, a, b, v, d, 1)
                   val err0 = Int.abs (u0 - p0a) + Int.abs (u1 - p0b)
                   val err1 = Int.abs (u0 - p1a) + Int.abs (u1 - p1b)
                   val flip = if err1 < err0 then 1 else 0
                   val (pu, pv) = if flip = 1 then (p1a, p1b) else (p0a, p0b)
                 in
                   auxBits := (flip, 128) :: (!auxBits);
                   Array.update (residuals, v * 2, zigzagInt (u0 - pu));
                   Array.update (residuals, v * 2 + 1, zigzagInt (u1 - pv))
                 end
             | _ =>
                 let
                   val p0 = if v = 0 then 0 else Array.sub (qVals, (v - 1) * 2)
                   val p1 = if v = 0 then 0 else Array.sub (qVals, (v - 1) * 2 + 1)
                 in
                   Array.update (residuals, v * 2, zigzagInt (Array.sub (qVals, v * 2) - p0));
                   Array.update (residuals, v * 2 + 1, zigzagInt (Array.sub (qVals, v * 2 + 1) - p1))
                 end)
        | PredGeometricNormal =>
            (case (geomNormalsOpt, octBitsOpt) of
               (SOME gn, SOME obits) =>
                 let
                   val nx = RealVector.sub (gn, v * 3)
                   val ny = RealVector.sub (gn, v * 3 + 1)
                   val nz = RealVector.sub (gn, v * 3 + 2)
                   val (ps, pt) = octQuantizeOne (nx, ny, nz, obits)
                 in
                   Array.update (residuals, v * 2, zigzagInt (Array.sub (qVals, v * 2) - ps));
                   Array.update (residuals, v * 2 + 1, zigzagInt (Array.sub (qVals, v * 2 + 1) - pt))
                 end
             | _ => ())

      fun loopV v =
        if v >= numVerts then ()
        else (predictAt v; loopV (v + 1))
      val () = loopV 0
      val bitList = List.rev (!auxBits)
      val () = pushVarUint32 (buf, List.length bitList)
      val () =
        if null bitList then ()
        else
          let val bb = ransEncodeBits bitList
          in pushVarUint32 (buf, Word8Vector.length bb); ByteBuf.pushBytes (buf, bb) end
    in
      encodeSymbols (buf, Array.vector residuals)
    end

  fun decodeIntAttrWithPred (c : cursor, limits : MeshIoLimits.limits,
                             numVerts : int, comps : int,
                             para : (int * int * int) list array,
                             posOpt : RealVector.vector option, geomNormalsOpt : RealVector.vector option,
                             octBitsOpt : int option) : int array =
    let
      val pred = byteToPred (readU8 c)
      val nAux = readVarUint32 c
      val () = MeshIoLimits.checkDracoSymbols (limits, nAux)
      val auxDecOpt =
        if nAux = 0 then NONE
        else
          let
            val bLen = readVarUint32 c
            val bVec = readBytesVec (c, limits, bLen)
          in
            SOME (makeRansBitDecoder bVec)
          end
      val auxUsed = ref 0
      fun nextAuxBit () =
        case auxDecOpt of
          NONE => failComp ("DRACO_PRED_AUX_EOF", "missing prediction auxiliary bits")
        | SOME dec =>
            if !auxUsed >= nAux then
              failComp ("DRACO_PRED_AUX_EOF", "prediction auxiliary bit stream exhausted")
            else
              (auxUsed := !auxUsed + 1; ransDecodeBit (dec, 128))

      val totalSymsInf = IntInf.* (IntInf.fromInt numVerts, IntInf.fromInt comps)
      val () =
        if IntInf.> (totalSymsInf, IntInf.fromInt Array.maxLen) then
          failLim ("DRACO_ATTR_ARRAY_MAX", "Draco attribute symbol count exceeds array capacity")
        else ()
      val totalSyms = IntInf.toInt totalSymsInf
      val resVec = decodeSymbols (c, limits, totalSyms)
      val qOut = Array.array (totalSyms, 0)
      fun safeAdd (a : int, b : int) : int =
        a + b handle Overflow => failComp ("DRACO_PRED_OVERFLOW", "Draco prediction integer overflow")
      fun safeParaPred (a : int, b : int, d : int, k : int) : int =
        (Array.sub (qOut, a * comps + k) + Array.sub (qOut, b * comps + k) - Array.sub (qOut, d * comps + k))
        handle Overflow => failComp ("DRACO_PRED_OVERFLOW", "Draco parallelogram prediction integer overflow")

      fun reconstruct v =
        case pred of
          PredNone =>
            let
              fun cLoop k =
                if k >= comps then ()
                else
                  let val idx = v * comps + k
                  in Array.update (qOut, idx, unzigzagInt (Vector.sub (resVec, idx))); cLoop (k + 1) end
            in cLoop 0 end
        | PredDifference =>
            let
              fun cLoop k =
                if k >= comps then ()
                else
                  let
                    val idx = v * comps + k
                    val p = if v = 0 then 0 else Array.sub (qOut, (v - 1) * comps + k)
                  in
                    Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                    cLoop (k + 1)
                  end
            in cLoop 0 end
        | PredParallelogram =>
            (case paraAt (para, v) of
               (a, b, d) :: _ =>
                 let
                   fun cLoop k =
                     if k >= comps then ()
                     else
                       let
                         val idx = v * comps + k
                         val p = safeParaPred (a, b, d, k)
                       in
                         Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                         cLoop (k + 1)
                       end
                 in cLoop 0 end
             | [] =>
                 let
                   fun cLoop k =
                     if k >= comps then ()
                     else
                       let
                         val idx = v * comps + k
                         val p = if v = 0 then 0 else Array.sub (qOut, (v - 1) * comps + k)
                       in
                         Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                         cLoop (k + 1)
                       end
                 in cLoop 0 end)
        | PredMultiParallelogram =>
            let val plist = paraAt (para, v)
            in
              if null plist then
                let
                  fun cLoop k =
                    if k >= comps then ()
                    else
                      let
                        val idx = v * comps + k
                        val p = if v = 0 then 0 else Array.sub (qOut, (v - 1) * comps + k)
                      in
                        Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                        cLoop (k + 1)
                      end
                in cLoop 0 end
              else
                let
                  val cnt = List.length plist
                  fun cLoop k =
                    if k >= comps then ()
                    else
                      let
                        val idx = v * comps + k
                        val sum = List.foldl (fn ((a, b, d), acc) =>
                          safeAdd (acc, safeParaPred (a, b, d, k))) 0 plist
                        val p = sum div cnt
                      in
                        Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                        cLoop (k + 1)
                      end
                in cLoop 0 end
            end
        | PredConstrainedMultiParallelogram =>
            let val plist = paraAt (para, v)
            in
              if null plist then
                let
                  fun cLoop k =
                    if k >= comps then ()
                    else
                      let
                        val idx = v * comps + k
                        val p = if v = 0 then 0 else Array.sub (qOut, (v - 1) * comps + k)
                      in
                        Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                        cLoop (k + 1)
                      end
                in cLoop 0 end
              else
                let
                  val used = List.filter (fn _ => nextAuxBit () = 1) plist
                in
                  if null used then
                    let
                      fun cLoop k =
                        if k >= comps then ()
                        else
                          let
                            val idx = v * comps + k
                            val p = if v = 0 then 0 else Array.sub (qOut, (v - 1) * comps + k)
                          in
                            Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                            cLoop (k + 1)
                          end
                    in cLoop 0 end
                  else
                    let
                      val cnt = List.length used
                      fun cLoop k =
                        if k >= comps then ()
                        else
                          let
                            val idx = v * comps + k
                            val sum = List.foldl (fn ((a, b, d), acc) =>
                              safeAdd (acc, safeParaPred (a, b, d, k))) 0 used
                            val p = sum div cnt
                          in
                            Array.update (qOut, idx, safeAdd (p, unzigzagInt (Vector.sub (resVec, idx))));
                            cLoop (k + 1)
                          end
                    in cLoop 0 end
                end
            end
        | PredTexCoordsPortable =>
            if comps <> 2 then
              failComp ("DRACO_PRED_TC_COMPS", "PredTexCoordsPortable requires 2 components")
            else
              (case (posOpt, paraAt (para, v)) of
                 (SOME posVec, (a, b, d) :: _) =>
                   let
                     val flip = nextAuxBit ()
                     val (pu, pv) = texCoordPredict (posVec, qOut, a, b, v, d, flip)
                   in
                     Array.update (qOut, v * 2, safeAdd (pu, unzigzagInt (Vector.sub (resVec, v * 2))));
                     Array.update (qOut, v * 2 + 1, safeAdd (pv, unzigzagInt (Vector.sub (resVec, v * 2 + 1))))
                   end
               | _ =>
                   let
                     val p0 = if v = 0 then 0 else Array.sub (qOut, (v - 1) * 2)
                     val p1 = if v = 0 then 0 else Array.sub (qOut, (v - 1) * 2 + 1)
                   in
                     Array.update (qOut, v * 2, safeAdd (p0, unzigzagInt (Vector.sub (resVec, v * 2))));
                     Array.update (qOut, v * 2 + 1, safeAdd (p1, unzigzagInt (Vector.sub (resVec, v * 2 + 1))))
                   end)
        | PredGeometricNormal =>
            if comps <> 2 then
              failComp ("DRACO_PRED_GN_COMPS", "PredGeometricNormal requires 2 components")
            else
              (case (geomNormalsOpt, octBitsOpt) of
                 (SOME gn, SOME obits) =>
                   let
                     val nx = RealVector.sub (gn, v * 3)
                     val ny = RealVector.sub (gn, v * 3 + 1)
                     val nz = RealVector.sub (gn, v * 3 + 2)
                     val (ps, pt) = octQuantizeOne (nx, ny, nz, obits)
                   in
                     Array.update (qOut, v * 2, safeAdd (ps, unzigzagInt (Vector.sub (resVec, v * 2))));
                     Array.update (qOut, v * 2 + 1, safeAdd (pt, unzigzagInt (Vector.sub (resVec, v * 2 + 1))))
                   end
               | _ =>
                   failComp ("DRACO_PRED_GN_MISSING", "PredGeometricNormal requires decoded positions and octahedral bits"))

      fun loopV v =
        if v >= numVerts then ()
        else (reconstruct v; loopV (v + 1))
      val () = loopV 0
    in
      qOut
    end

  (* ---- Integer KD-Tree Point-Cloud Encoder & Decoder ---- *)

  fun encodeKdTreePositions (buf : ByteBuf.t, qPos : int array, numPoints : int, bits : int) : int vector =
    let
      val perm = Array.tabulate (numPoints, fn i => i)
      val bw = BitWriter.new (BitReader.LsbFirst, numPoints * 4 + 16)
      fun swap (i, j) =
        if i = j then ()
        else
          let val ti = Array.sub (perm, i)
          in Array.update (perm, i, Array.sub (perm, j)); Array.update (perm, j, ti) end

      fun split (lo, hi, axis, bitPos) =
        let val n = hi - lo
        in
          if n <= 0 orelse bitPos < 0 then ()
          else if n = 1 then
            let
              val v = Array.sub (perm, lo)
              fun writeRem c =
                if c >= 3 then ()
                else
                  let
                    val nb = if c >= axis then bitPos + 1 else bitPos
                    val coord = Array.sub (qPos, v * 3 + c)
                  in
                    if nb > 0 then
                      BitWriter.writeBits (bw, nb, Word32.fromInt coord)
                    else ();
                    writeRem (c + 1)
                  end
            in
              writeRem 0
            end
          else
            let
              val bitMask = Word32.<< (0w1, Word.fromInt bitPos)
              fun part (i, j) =
                if i > j then i
                else
                  let
                    val vi = Array.sub (perm, i)
                    val ci = Word32.fromInt (Array.sub (qPos, vi * 3 + axis))
                  in
                    if Word32.andb (ci, bitMask) = 0w0 then part (i + 1, j)
                    else (swap (i, j); part (i, j - 1))
                  end
              val mid = part (lo, hi - 1)
              val nLeft = mid - lo
              val nBits = bitWidth n
              val () = BitWriter.writeBits (bw, nBits, Word32.fromInt nLeft)
              val nextAxis = (axis + 1) mod 3
              val nextBit = if nextAxis = 0 then bitPos - 1 else bitPos
            in
              split (lo, mid, nextAxis, nextBit);
              split (mid, hi, nextAxis, nextBit)
            end
        end
      val () = split (0, numPoints, 0, bits - 1)
      val raw = BitWriter.finish bw
      val () = pushVarUint32 (buf, Word8Vector.length raw)
      val () = ByteBuf.pushBytes (buf, raw)
    in
      Array.vector perm
    end

  fun decodeKdTreePositions (c : cursor, limits : MeshIoLimits.limits, numPoints : int, bits : int) : int array =
    let
      val rawLen = readVarUint32 c
      val raw = readBytesVec (c, limits, rawLen)
      val () =
        if numPoints > 0 andalso bits > 0 andalso rawLen = 0 then
          failComp ("DRACO_KD_EOF", "empty KD-tree bitstream for non-empty point cloud")
        else if IntInf.> (IntInf.* (IntInf.fromInt numPoints, IntInf.fromInt 3), IntInf.fromInt Array.maxLen) then
          failLim ("DRACO_KD_ARRAY_MAX", "KD-tree point count exceeds array capacity")
        else ()
      val br = BitReader.fromVector (BitReader.LsbFirst, raw)
      val qOut = Array.array (numPoints * 3, 0)

      fun fillPoint (idx, x, y, z) =
        (Array.update (qOut, idx * 3, x);
         Array.update (qOut, idx * 3 + 1, y);
         Array.update (qOut, idx * 3 + 2, z))

      fun unsplit (lo, hi, axis, bitPos, px, py, pz) =
        let val n = hi - lo
        in
          if n <= 0 then ()
          else if bitPos < 0 then
            let
              fun fillAll i =
                if i >= hi then ()
                else (fillPoint (i, px, py, pz); fillAll (i + 1))
            in
              fillAll lo
            end
          else if n = 1 then
            let
              fun readRem k =
                let
                  val nb = if k >= axis then bitPos + 1 else bitPos
                in
                  if nb <= 0 then 0
                  else
                    Word32.toInt (BitReader.readBits (br, nb))
                    handle BitReader.BitEof =>
                      failComp ("DRACO_KD_EOF", "truncated KD-tree leaf bits")
                end
              val rx = px + readRem 0
              val ry = py + readRem 1
              val rz = pz + readRem 2
            in
              fillPoint (lo, rx, ry, rz)
            end
          else
            let
              val nBits = bitWidth n
              val nLeft =
                Word32.toInt (BitReader.readBits (br, nBits))
                handle BitReader.BitEof =>
                  failComp ("DRACO_KD_EOF", "truncated KD-tree bitstream")
              val () =
                if nLeft < 0 orelse nLeft > n then
                  failComp ("DRACO_KD_SPLIT", "invalid KD-tree partition count")
                else ()
              val mid = lo + nLeft
              val addVal = pow2Int bitPos
              val (rx, ry, rz) =
                case axis of
                  0 => (px + addVal, py, pz)
                | 1 => (px, py + addVal, pz)
                | _ => (px, py, pz + addVal)
              val nextAxis = (axis + 1) mod 3
              val nextBit = if nextAxis = 0 then bitPos - 1 else bitPos
            in
              unsplit (lo, mid, nextAxis, nextBit, px, py, pz);
              unsplit (mid, hi, nextAxis, nextBit, rx, ry, rz)
            end
        end
      val () = unsplit (0, numPoints, 0, bits - 1, 0, 0, 0)
    in
      qOut
    end

  (* ---- Attribute metadata helpers ---- *)

  fun attrKindToByte k =
    case k of
      AttrPosition => 0
    | AttrNormal => 1
    | AttrColor => 2
    | AttrTexCoord => 3
    | AttrGeneric => 4

  fun byteToAttrKind b =
    case b of
      0 => AttrPosition
    | 1 => AttrNormal
    | 2 => AttrColor
    | 3 => AttrTexCoord
    | 4 => AttrGeneric
    | _ => failUnsup ("DRACO_ATTR_KIND", "unsupported Draco attribute kind " ^ Int.toString b)

  (* Transform tags: 0 = NONE, 1 = QUANTIZATION, 2 = OCTAHEDRON, 3 = INT_RAW *)
  (* DataType tags: 5 = INT32, 9 = FLOAT32 *)

  fun permuteReals (v : RealVector.vector, comps : int, perm : int vector) : RealVector.vector =
    let
      val n = Vector.length perm
      val out = RealArray.array (n * comps, 0.0)
      fun loop i =
        if i >= n then ()
        else
          let
            val srcV = Vector.sub (perm, i)
            fun copyC k =
              if k >= comps then ()
              else (RealArray.update (out, i * comps + k, RealVector.sub (v, srcV * comps + k));
                    copyC (k + 1))
          in
            copyC 0; loop (i + 1)
          end
      val () = loop 0
    in
      RealArray.vector out
    end

  fun permuteInts (v : int vector, comps : int, perm : int vector) : int vector =
    let
      val n = Vector.length perm
      val out = Array.array (n * comps, 0)
      fun loop i =
        if i >= n then ()
        else
          let
            val srcV = Vector.sub (perm, i)
            fun copyC k =
              if k >= comps then ()
              else (Array.update (out, i * comps + k, Vector.sub (v, srcV * comps + k));
                    copyC (k + 1))
          in
            copyC 0; loop (i + 1)
          end
      val () = loop 0
    in
      Array.vector out
    end

  (* ---- Attribute Encoding & Decoding ---- *)

  fun encodeSingleAttr (buf : ByteBuf.t, uid : int, kind : attr_kind, comps : int,
                        normalized : bool, bits : int, octNormals : bool,
                        pred : prediction_scheme, para : (int * int * int) list array,
                        posOpt : RealVector.vector option, geomNormalsOpt : RealVector.vector option,
                        numVerts : int, payload : Mesh.custom_attr) : RealVector.vector option =
    let
      val () = ByteBuf.pushIntByte (buf, attrKindToByte kind)
      val () = ByteBuf.pushIntByte (buf, case payload of Mesh.CustomInt _ => 5 | Mesh.CustomReal _ => 9)
      val () = ByteBuf.pushIntByte (buf, comps)
      val () = ByteBuf.pushIntByte (buf, if normalized then 1 else 0)
      val () = pushVarUint32 (buf, uid)
    in
      case payload of
        Mesh.CustomInt {data, ...} =>
          let
            val () = ByteBuf.pushIntByte (buf, 3) (* INT_RAW *)
            val arr = Array.tabulate (Vector.length data, fn i => Vector.sub (data, i))
            val () = encodeIntAttrWithPred (buf, arr, numVerts, comps, pred, para, posOpt, NONE, NONE)
          in
            NONE
          end
      | Mesh.CustomReal {data, ...} =>
          if kind = AttrNormal andalso octNormals andalso comps = 3 andalso bits >= 2 then
            let
              val () = ByteBuf.pushIntByte (buf, 2) (* OCTAHEDRON *)
              val qBits = clampInt (bits, 2, 16)
              val () = ByteBuf.pushIntByte (buf, qBits)
              val qArr = Array.array (numVerts * 2, 0)
              fun fillOct i =
                if i >= numVerts then ()
                else
                  let
                    val nx = RealVector.sub (data, i * 3)
                    val ny = RealVector.sub (data, i * 3 + 1)
                    val nz = RealVector.sub (data, i * 3 + 2)
                    val (s, t) = octQuantizeOne (nx, ny, nz, qBits)
                  in
                    Array.update (qArr, i * 2, s);
                    Array.update (qArr, i * 2 + 1, t);
                    fillOct (i + 1)
                  end
              val () = fillOct 0
              val effectivePred =
                if pred = PredGeometricNormal andalso isSome geomNormalsOpt then PredGeometricNormal
                else if pred = PredGeometricNormal then PredDifference
                else pred
              val () = encodeIntAttrWithPred (buf, qArr, numVerts, 2, effectivePred, para, posOpt, geomNormalsOpt, SOME qBits)
            in
              NONE
            end
          else if bits >= 1 then
            let
              val qBits = clampInt (bits, 1, 24)
              val () = ByteBuf.pushIntByte (buf, 1) (* QUANTIZATION *)
              val () = ByteBuf.pushIntByte (buf, qBits)
              val (qArr, mins, range) = quantizeReals (data, numVerts, comps, qBits)
              val () = Vector.app (fn mn => ByteBuf.pushF32LE (buf, mn)) mins
              val () = ByteBuf.pushF32LE (buf, range)
              val effectivePred =
                if pred = PredGeometricNormal then PredDifference
                else if pred = PredTexCoordsPortable andalso comps <> 2 then PredDifference
                else pred
              val () = encodeIntAttrWithPred (buf, qArr, numVerts, comps, effectivePred, para, posOpt, NONE, NONE)
              val dequant = dequantizeReals (qArr, numVerts, comps, mins, range, qBits)
            in
              SOME dequant
            end
          else
            let
              val () = ByteBuf.pushIntByte (buf, 0) (* NONE / raw float32 *)
              val len = RealVector.length data
              fun writeF i =
                if i >= len then ()
                else (ByteBuf.pushF32LE (buf, RealVector.sub (data, i)); writeF (i + 1))
            in
              writeF 0;
              SOME data
            end
    end

  fun decodeSingleAttr (c : cursor, limits : MeshIoLimits.limits, numVerts : int,
                        para : (int * int * int) list array,
                        posOpt : RealVector.vector option, geomNormalsOpt : RealVector.vector option)
      : draco_attribute * RealVector.vector option =
    let
      val kind = byteToAttrKind (readU8 c)
      val dataType = readU8 c
      val comps = readU8 c
      val () =
        if comps < 1 orelse comps > 16 then
          failFmt ("DRACO_ATTR_COMPS", "invalid Draco attribute components " ^ Int.toString comps)
        else if kind = AttrPosition andalso comps <> 3 then
          failComp ("DRACO_POS_COMPS", "AttrPosition must have 3 components, got " ^ Int.toString comps)
        else ()
      val normByte = readU8 c
      val normalized = normByte <> 0
      val uid = readVarUint32 c
      val xform = readU8 c
      fun readFiniteF32 () =
        let val x = readF32LE c
        in
          if Real.isFinite x then x
          else MeshError.fail (MeshError.Degenerate, "DRACO_NONFINITE",
                 "non-finite float32 in Draco bitstream")
        end
      val (payload, realOpt) =
        case xform of
          0 => (* raw float32 *)
            let
              val countInf = IntInf.* (IntInf.fromInt numVerts, IntInf.fromInt comps)
              val need = IntInf.* (countInf, IntInf.fromInt 4)
              val () = MeshIoLimits.checkBufferBytes (limits, need)
              val () =
                if IntInf.> (countInf, IntInf.fromInt Array.maxLen) then
                  failLim ("DRACO_ATTR_ARRAY_MAX", "Draco attribute exceeds array capacity")
                else if IntInf.> (need, IntInf.fromInt (remaining c)) then
                  failComp ("DRACO_ATTR_F32_EOF", "truncated raw float32 attribute")
                else ()
              val count = IntInf.toInt countInf
              val arr = RealArray.array (count, 0.0)
              fun readF i =
                if i >= count then ()
                else (RealArray.update (arr, i, readFiniteF32 ()); readF (i + 1))
              val () = readF 0
              val rv = RealArray.vector arr
            in
              (Mesh.CustomReal {components = comps, data = rv}, SOME rv)
            end
        | 1 => (* QUANTIZATION *)
            let
              val qBits = readU8 c
              val () =
                if qBits < 1 orelse qBits > 30 then
                  failComp ("DRACO_QBITS", "invalid quantization bits " ^ Int.toString qBits)
                else ()
              val mins = Vector.tabulate (comps, fn _ => readFiniteF32 ())
              val range = readFiniteF32 ()
              val () =
                if range < 0.0 then
                  failComp ("DRACO_NEG_RANGE", "negative quantization range in Draco bitstream")
                else ()
              val qArr = decodeIntAttrWithPred (c, limits, numVerts, comps, para, posOpt, NONE, NONE)
              val rv = dequantizeReals (qArr, numVerts, comps, mins, range, qBits)
            in
              (Mesh.CustomReal {components = comps, data = rv}, SOME rv)
            end
        | 2 => (* OCTAHEDRON *)
            let
              val () =
                if comps <> 3 then
                  failComp ("DRACO_OCT_COMPS", "octahedral attribute transform requires 3 components")
                else ()
              val qBits = readU8 c
              val () =
                if qBits < 2 orelse qBits > 30 then
                  failComp ("DRACO_OCT_QBITS", "invalid octahedral bits " ^ Int.toString qBits)
                else ()
              val qArr = decodeIntAttrWithPred (c, limits, numVerts, 2, para, posOpt, geomNormalsOpt, SOME qBits)
              val out = RealArray.array (numVerts * 3, 0.0)
              fun decOct i =
                if i >= numVerts then ()
                else
                  let
                    val s = Array.sub (qArr, i * 2)
                    val t = Array.sub (qArr, i * 2 + 1)
                    val (nx, ny, nz) = octDequantizeOne (s, t, qBits)
                  in
                    RealArray.update (out, i * 3, nx);
                    RealArray.update (out, i * 3 + 1, ny);
                    RealArray.update (out, i * 3 + 2, nz);
                    decOct (i + 1)
                  end
              val () = decOct 0
              val rv = RealArray.vector out
            in
              (Mesh.CustomReal {components = 3, data = rv}, SOME rv)
            end
        | 3 => (* INT_RAW *)
            let
              val _ = dataType
              val arr = decodeIntAttrWithPred (c, limits, numVerts, comps, para, posOpt, NONE, NONE)
              val iv = Array.vector arr
            in
              (Mesh.CustomInt {components = comps, data = iv}, NONE)
            end
        | _ => failUnsup ("DRACO_ATTR_XFORM", "unsupported attribute transform " ^ Int.toString xform)
    in
      ({
        uniqueId = uid,
        kind = kind,
        components = comps,
        normalized = normalized,
        data = payload
      }, realOpt)
    end

  (* ---- Public Decode Functions ---- *)

  fun decodePayload (limits : MeshIoLimits.limits) (bytes : Word8Vector.vector) : draco_payload =
    let
      val () = MeshIoLimits.validate limits
      val () = MeshIoLimits.checkBufferBytes (limits, IntInf.fromInt (Word8Vector.length bytes))
      val hdr = inspectHeader bytes
      val c = makeCursor bytes
      val () = (#pos c) := 10
      val () = if #hasMetadata hdr then skipMetadata (c, limits, 0) else ()
    in
      case (#geometryKind hdr, #method hdr) of
        (DracoTriMesh, MethodEdgeBreaker) =>
          let
            val (numVerts, indices) = decodeEdgeBreakerConnectivity (c, limits)
            val nDecs = readU8 c
            val () =
              if nDecs < 0 orelse nDecs > #maxAttributes (MeshIoLimits.core limits) then
                failLim ("DRACO_NUM_ATTRS", "attribute count exceeds maxAttributes")
              else ()
            val para = computeParallelograms (numVerts, SOME indices)
            val posOpt = ref (NONE : RealVector.vector option)
            val geomNormalsOpt = ref (NONE : RealVector.vector option)
            val attrs = Vector.tabulate (nDecs, fn _ =>
              let
                val (attr, realOpt) =
                  decodeSingleAttr (c, limits, numVerts, para, !posOpt, !geomNormalsOpt)
              in
                (case (#kind attr, realOpt) of
                   (AttrPosition, SOME pv) =>
                     if #components attr = 3 then
                       (posOpt := SOME pv;
                        geomNormalsOpt := computeGeometricNormals (numVerts, SOME pv, SOME indices))
                     else
                       failComp ("DRACO_POS_COMPS", "AttrPosition must have 3 components")
                 | _ => ());
                attr
              end)
          in
            {
              header = hdr,
              vertexCount = numVerts,
              indices = SOME indices,
              attributes = attrs
            }
          end
      | (DracoTriMesh, MethodSequential) =>
          let
            val (numVerts, indices) = decodeSequentialConnectivity (c, limits)
            val nDecs = readU8 c
            val () =
              if nDecs < 0 orelse nDecs > #maxAttributes (MeshIoLimits.core limits) then
                failLim ("DRACO_NUM_ATTRS", "attribute count exceeds maxAttributes")
              else ()
            val para = computeParallelograms (numVerts, SOME indices)
            val posOpt = ref (NONE : RealVector.vector option)
            val geomNormalsOpt = ref (NONE : RealVector.vector option)
            val attrs = Vector.tabulate (nDecs, fn _ =>
              let
                val (attr, realOpt) =
                  decodeSingleAttr (c, limits, numVerts, para, !posOpt, !geomNormalsOpt)
              in
                (case (#kind attr, realOpt) of
                   (AttrPosition, SOME pv) =>
                     if #components attr = 3 then
                       (posOpt := SOME pv;
                        geomNormalsOpt := computeGeometricNormals (numVerts, SOME pv, SOME indices))
                     else
                       failComp ("DRACO_POS_COMPS", "AttrPosition must have 3 components")
                 | _ => ());
                attr
              end)
          in
            {
              header = hdr,
              vertexCount = numVerts,
              indices = SOME indices,
              attributes = attrs
            }
          end
      | (DracoPointCloud, MethodSequential) =>
          let
            val numVerts = readVarUint32 c
            val () = MeshIoLimits.checkVertices (limits, numVerts)
            val nDecs = readU8 c
            val () =
              if nDecs < 0 orelse nDecs > #maxAttributes (MeshIoLimits.core limits) then
                failLim ("DRACO_NUM_ATTRS", "attribute count exceeds maxAttributes")
              else ()
            val emptyPara = Array.array (0, [])
            val posOpt = ref (NONE : RealVector.vector option)
            val attrs = Vector.tabulate (nDecs, fn _ =>
              let
                val (attr, realOpt) =
                  decodeSingleAttr (c, limits, numVerts, emptyPara, !posOpt, NONE)
              in
                (case (#kind attr, realOpt) of
                   (AttrPosition, SOME pv) => posOpt := SOME pv
                 | _ => ());
                attr
              end)
          in
            {
              header = hdr,
              vertexCount = numVerts,
              indices = NONE,
              attributes = attrs
            }
          end
      | (DracoPointCloud, MethodKdTree) =>
          let
            val numVerts = readVarUint32 c
            val () = MeshIoLimits.checkVertices (limits, numVerts)
            val nDecs = readU8 c
            val () =
              if nDecs < 1 orelse nDecs > #maxAttributes (MeshIoLimits.core limits) then
                failLim ("DRACO_NUM_ATTRS", "attribute count out of range for KD-tree")
              else ()
            (* First attribute is KD-tree quantized positions *)
            val kind0 = byteToAttrKind (readU8 c)
            val _ = readU8 c (* dataType *)
            val comps0 = readU8 c
            val norm0 = readU8 c <> 0
            val uid0 = readVarUint32 c
            val _ = readU8 c (* xform = 1 *)
            val qBits = readU8 c
            val () =
              if kind0 <> AttrPosition orelse comps0 <> 3 orelse qBits < 1 orelse qBits > 30 then
                failFmt ("DRACO_KD_POS_META", "invalid KD-tree position attribute metadata")
              else ()
            fun readFiniteF32 () =
              let val x = readF32LE c
              in
                if Real.isFinite x then x
                else MeshError.fail (MeshError.Degenerate, "DRACO_NONFINITE",
                       "non-finite float32 in Draco KD-tree header")
              end
            val mins = Vector.tabulate (3, fn _ => readFiniteF32 ())
            val range = readFiniteF32 ()
            val () =
              if range < 0.0 then
                failComp ("DRACO_NEG_RANGE", "negative quantization range in Draco KD-tree")
              else ()
            val qPos = decodeKdTreePositions (c, limits, numVerts, qBits)
            val posVec = dequantizeReals (qPos, numVerts, 3, mins, range, qBits)
            val attr0 : draco_attribute = {
              uniqueId = uid0,
              kind = AttrPosition,
              components = 3,
              normalized = norm0,
              data = Mesh.CustomReal {components = 3, data = posVec}
            }
            val emptyPara = Array.array (0, [])
            val attrs = Vector.tabulate (nDecs, fn i =>
              if i = 0 then attr0
              else #1 (decodeSingleAttr (c, limits, numVerts, emptyPara, SOME posVec, NONE)))
          in
            {
              header = hdr,
              vertexCount = numVerts,
              indices = NONE,
              attributes = attrs
            }
          end
      | _ => failUnsup ("DRACO_BAD_COMBO", "unsupported geometry kind / encoding method combination")
    end

  fun payloadToRealVec (attr : draco_attribute) : RealVector.vector option =
    case #data attr of
      Mesh.CustomReal {data, ...} => SOME data
    | Mesh.CustomInt _ => NONE

  fun normalizeVec3s (ns : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length ns div 3
      val out = RealArray.array (n * 3, 0.0)
      fun loop i =
        if i >= n then ()
        else
          let
            val x = RealVector.sub (ns, i * 3)
            val y = RealVector.sub (ns, i * 3 + 1)
            val z = RealVector.sub (ns, i * 3 + 2)
            val l = Math.sqrt (x * x + y * y + z * z)
          in
            if l > 1.0e~12 then
              (RealArray.update (out, i * 3, x / l);
               RealArray.update (out, i * 3 + 1, y / l);
               RealArray.update (out, i * 3 + 2, z / l))
            else
              (RealArray.update (out, i * 3, 0.0);
               RealArray.update (out, i * 3 + 1, 0.0);
               RealArray.update (out, i * 3 + 2, 1.0));
            loop (i + 1)
          end
      val () = loop 0
    in
      RealArray.vector out
    end

  fun decodeMesh (limits : MeshIoLimits.limits) (bytes : Word8Vector.vector) : Mesh.t =
    let
      val p = decodePayload limits bytes
      val indices =
        case #indices p of
          SOME idxs => idxs
        | NONE => failFmt ("DRACO_NOT_TRIMESH", "Draco bitstream is a point cloud, expected triangle mesh")
      val posOpt = ref (NONE : RealVector.vector option)
      val normOpt = ref (NONE : RealVector.vector option)
      val uv0Opt = ref (NONE : RealVector.vector option)
      val uv1Opt = ref (NONE : RealVector.vector option)
      val colOpt = ref (NONE : RealVector.vector option)
      val customV = ref ([] : (string * Mesh.custom_attr) list)
      val () = Vector.app (fn a =>
        case #kind a of
          AttrPosition =>
            if not (isSome (!posOpt)) andalso #components a = 3 then
              posOpt := payloadToRealVec a
            else ()
        | AttrNormal =>
            if not (isSome (!normOpt)) andalso #components a = 3 then
              normOpt := Option.map normalizeVec3s (payloadToRealVec a)
            else ()
        | AttrTexCoord =>
            if #components a = 2 then
              if not (isSome (!uv0Opt)) then uv0Opt := payloadToRealVec a
              else if not (isSome (!uv1Opt)) then uv1Opt := payloadToRealVec a
              else ()
            else ()
        | AttrColor =>
            if not (isSome (!colOpt)) then
              (case payloadToRealVec a of
                 SOME v =>
                   if #components a = 4 then colOpt := SOME v
                   else if #components a = 3 then
                     let
                       val nv = #vertexCount p
                       val out = RealArray.array (nv * 4, 1.0)
                       fun expand i =
                         if i >= nv then ()
                         else
                           (RealArray.update (out, i * 4, RealVector.sub (v, i * 3));
                            RealArray.update (out, i * 4 + 1, RealVector.sub (v, i * 3 + 1));
                            RealArray.update (out, i * 4 + 2, RealVector.sub (v, i * 3 + 2));
                            expand (i + 1))
                       val () = expand 0
                     in
                       colOpt := SOME (RealArray.vector out)
                     end
                   else ()
               | NONE => ())
            else ()
        | AttrGeneric =>
            customV := ("_DRACO_ATTR_" ^ Int.toString (#uniqueId a), #data a) :: (!customV)) (#attributes p)
      val positions =
        case !posOpt of
          SOME pv => pv
        | NONE => failFmt ("DRACO_NO_POS", "Draco mesh contains no position attribute")
    in
      Mesh.fromRaw {
        name = NONE,
        positions = positions,
        indices = indices,
        normals = !normOpt,
        tangents = NONE,
        texcoords0 = !uv0Opt,
        texcoords1 = !uv1Opt,
        colors = !colOpt,
        joints = NONE,
        weights = NONE,
        materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = List.rev (!customV),
        customFaceAttrs = []
      }
    end

  fun decodePointCloud (limits : MeshIoLimits.limits) (bytes : Word8Vector.vector) : MeshPointCloud.t =
    let
      val p = decodePayload limits bytes
      val posOpt = ref (NONE : RealVector.vector option)
      val normOpt = ref (NONE : RealVector.vector option)
      val colOpt = ref (NONE : RealVector.vector option)
      val customA = ref ([] : (string * Mesh.custom_attr) list)
      val () = Vector.app (fn a =>
        case #kind a of
          AttrPosition =>
            if not (isSome (!posOpt)) andalso #components a = 3 then
              posOpt := payloadToRealVec a
            else ()
        | AttrNormal =>
            if not (isSome (!normOpt)) andalso #components a = 3 then
              normOpt := Option.map normalizeVec3s (payloadToRealVec a)
            else ()
        | AttrColor =>
            if not (isSome (!colOpt)) then
              (case payloadToRealVec a of
                 SOME v =>
                   if #components a = 4 then colOpt := SOME v
                   else if #components a = 3 then
                     let
                       val nv = #vertexCount p
                       val out = RealArray.array (nv * 4, 1.0)
                       fun expand i =
                         if i >= nv then ()
                         else
                           (RealArray.update (out, i * 4, RealVector.sub (v, i * 3));
                            RealArray.update (out, i * 4 + 1, RealVector.sub (v, i * 3 + 1));
                            RealArray.update (out, i * 4 + 2, RealVector.sub (v, i * 3 + 2));
                            expand (i + 1))
                       val () = expand 0
                     in
                       colOpt := SOME (RealArray.vector out)
                     end
                   else ()
               | NONE => ())
            else ()
        | AttrTexCoord =>
            customA := ("_DRACO_ATTR_" ^ Int.toString (#uniqueId a), #data a) :: (!customA)
        | AttrGeneric =>
            customA := ("_DRACO_ATTR_" ^ Int.toString (#uniqueId a), #data a) :: (!customA)) (#attributes p)
      val positions =
        case !posOpt of
          SOME pv => pv
        | NONE => failFmt ("DRACO_NO_POS", "Draco point cloud contains no position attribute")
    in
      MeshPointCloud.fromRaw {
        positions = positions,
        normals = !normOpt,
        colors = !colOpt,
        intensities = NONE,
        customAttrs = List.rev (!customA)
      }
    end

  (* ---- Public Encode Functions ---- *)

  fun encodeMesh (opts : encode_options) (m : Mesh.t) : {bytes : Word8Vector.vector, attrIds : (string * int) list} =
    let
      val raw = Mesh.toRaw m
      val origVerts = Mesh.vertexCount m
      val method =
        case #method opts of
          MethodEdgeBreaker => MethodEdgeBreaker
        | MethodSequential => MethodSequential
        | MethodKdTree => failUnsup ("DRACO_MESH_KDTREE", "MethodKdTree is not valid for triangle meshes")
      val buf = ByteBuf.new (origVerts * 12 + 256)
      val () = writeHeader (buf, DracoTriMesh, method, false)

      val (numEncVerts, encIndices, permOpt) =
        case method of
          MethodEdgeBreaker =>
            let
              val (nv, tris, perm) =
                encodeEdgeBreakerConnectivity (buf, #useValenceEdgeBreaker opts, origVerts, #indices raw)
            in
              (nv, tris, SOME perm)
            end
        | _ =>
            let
              val () = encodeSequentialConnectivity (buf, origVerts, #indices raw)
            in
              (origVerts, #indices raw, NONE)
            end

      fun remapReal (rv : RealVector.vector, comps : int) : RealVector.vector =
        case permOpt of
          NONE => rv
        | SOME perm => permuteReals (rv, comps, perm)

      fun remapInt (iv : int vector, comps : int) : int vector =
        case permOpt of
          NONE => iv
        | SOME perm => permuteInts (iv, comps, perm)

      (* Build list of attributes to encode, POSITION always first *)
      val attrPlan = ref ([] : (string * int * attr_kind * int * bool * int * Mesh.custom_attr) list)
      val nextUid = ref 0
      fun allocUid () = let val u = !nextUid in nextUid := u + 1; u end
      fun addRealAttr (name, kind, comps, norm, bits, rv) =
        attrPlan := (name, allocUid (), kind, comps, norm, bits,
                     Mesh.CustomReal {components = comps, data = remapReal (rv, comps)}) :: (!attrPlan)
      fun addIntAttr (name, kind, comps, norm, iv) =
        attrPlan := (name, allocUid (), kind, comps, norm, 0,
                     Mesh.CustomInt {components = comps, data = remapInt (iv, comps)}) :: (!attrPlan)

      val () = addRealAttr ("POSITION", AttrPosition, 3, false, #positionBits opts, #positions raw)
      val () = Option.app (fn ns => addRealAttr ("NORMAL", AttrNormal, 3, true, #normalBits opts, ns)) (#normals raw)
      val () = Option.app (fn uvs => addRealAttr ("TEXCOORD_0", AttrTexCoord, 2, false, #texcoordBits opts, uvs)) (#texcoords0 raw)
      val () = Option.app (fn uvs => addRealAttr ("TEXCOORD_1", AttrTexCoord, 2, false, #texcoordBits opts, uvs)) (#texcoords1 raw)
      val () = Option.app (fn cols => addRealAttr ("COLOR_0", AttrColor, 4, true, #colorBits opts, cols)) (#colors raw)
      val () = Option.app (fn js => addIntAttr ("JOINTS_0", AttrGeneric, 4, false, js)) (#joints raw)
      val () = Option.app (fn ws => addRealAttr ("WEIGHTS_0", AttrGeneric, 4, false, #genericBits opts, ws)) (#weights raw)
      val () = List.app (fn (k, ca) =>
        case ca of
          Mesh.CustomReal {components, data} =>
            addRealAttr (k, AttrGeneric, components, false, #genericBits opts, data)
        | Mesh.CustomInt {components, data} =>
            addIntAttr (k, AttrGeneric, components, false, data)) (#customVertexAttrs raw)

      val attrsOrdered = List.rev (!attrPlan)
      val () = ByteBuf.pushIntByte (buf, List.length attrsOrdered)
      val para = computeParallelograms (numEncVerts, SOME encIndices)
      val posDequantOpt = ref (NONE : RealVector.vector option)
      val geomNormalsOpt = ref (NONE : RealVector.vector option)

      val () = List.app (fn (_, uid, kind, comps, norm, bits, payload) =>
        let
          val dqOpt = encodeSingleAttr (
            buf, uid, kind, comps, norm, bits, #octahedralNormals opts,
            #prediction opts, para, !posDequantOpt, !geomNormalsOpt, numEncVerts, payload)
        in
          case (kind, dqOpt) of
            (AttrPosition, SOME pv) =>
              (posDequantOpt := SOME pv;
               geomNormalsOpt := computeGeometricNormals (numEncVerts, SOME pv, SOME encIndices))
          | _ => ()
        end) attrsOrdered

      val attrIds = List.map (fn (name, uid, _, _, _, _, _) => (name, uid)) attrsOrdered
    in
      {bytes = ByteBuf.toVector buf, attrIds = attrIds}
    end

  fun encodePointCloud (opts : encode_options) (pc : MeshPointCloud.t) : Word8Vector.vector =
    let
      val raw = MeshPointCloud.toRaw pc
      val numPoints = MeshPointCloud.pointCount pc
      val method =
        case #method opts of
          MethodSequential => MethodSequential
        | MethodKdTree => MethodKdTree
        | MethodEdgeBreaker => MethodKdTree
      val buf = ByteBuf.new (numPoints * 12 + 128)
      val () = writeHeader (buf, DracoPointCloud, method, false)
    in
      case method of
        MethodKdTree =>
          let
            val () = pushVarUint32 (buf, numPoints)
            val posBits = clampInt (#positionBits opts, 1, 24)
            val (qPos, mins, range) = quantizeReals (#positions raw, numPoints, 3, posBits)
            val nAttrs =
              1
              + (if isSome (#normals raw) then 1 else 0)
              + (if isSome (#colors raw) then 1 else 0)
              + List.length (#customAttrs raw)
            val () = ByteBuf.pushIntByte (buf, nAttrs)
            (* Attribute 0: KD-tree positions *)
            val () = ByteBuf.pushIntByte (buf, attrKindToByte AttrPosition)
            val () = ByteBuf.pushIntByte (buf, 9) (* FLOAT32 *)
            val () = ByteBuf.pushIntByte (buf, 3)
            val () = ByteBuf.pushIntByte (buf, 0)
            val () = pushVarUint32 (buf, 0) (* uniqueId *)
            val () = ByteBuf.pushIntByte (buf, 1) (* QUANTIZATION *)
            val () = ByteBuf.pushIntByte (buf, posBits)
            val () = Vector.app (fn mn => ByteBuf.pushF32LE (buf, mn)) mins
            val () = ByteBuf.pushF32LE (buf, range)
            val perm = encodeKdTreePositions (buf, qPos, numPoints, posBits)
            val permPos = permuteReals (#positions raw, 3, perm)
            val emptyPara = Array.array (0, [])
            val uid = ref 1
            fun nextUid () = let val u = !uid in uid := u + 1; u end
            val () = Option.app (fn ns =>
              ignore (encodeSingleAttr (
                buf, nextUid (), AttrNormal, 3, true, #normalBits opts,
                #octahedralNormals opts, PredDifference, emptyPara,
                SOME permPos, NONE, numPoints,
                Mesh.CustomReal {components = 3, data = permuteReals (ns, 3, perm)}))) (#normals raw)
            val () = Option.app (fn cols =>
              ignore (encodeSingleAttr (
                buf, nextUid (), AttrColor, 4, true, #colorBits opts,
                false, PredDifference, emptyPara,
                SOME permPos, NONE, numPoints,
                Mesh.CustomReal {components = 4, data = permuteReals (cols, 4, perm)}))) (#colors raw)
            val () = List.app (fn (_, ca) =>
              case ca of
                Mesh.CustomReal {components, data} =>
                  ignore (encodeSingleAttr (
                    buf, nextUid (), AttrGeneric, components, false, #genericBits opts,
                    false, PredDifference, emptyPara, SOME permPos, NONE, numPoints,
                    Mesh.CustomReal {components = components, data = permuteReals (data, components, perm)}))
              | Mesh.CustomInt {components, data} =>
                  ignore (encodeSingleAttr (
                    buf, nextUid (), AttrGeneric, components, false, 0,
                    false, PredDifference, emptyPara, SOME permPos, NONE, numPoints,
                    Mesh.CustomInt {components = components, data = permuteInts (data, components, perm)})))
              (#customAttrs raw)
          in
            ByteBuf.toVector buf
          end
      | _ =>
          let
            val () = pushVarUint32 (buf, numPoints)
            val nAttrs =
              1
              + (if isSome (#normals raw) then 1 else 0)
              + (if isSome (#colors raw) then 1 else 0)
              + List.length (#customAttrs raw)
            val () = ByteBuf.pushIntByte (buf, nAttrs)
            val emptyPara = Array.array (0, [])
            val uid = ref 0
            fun nextUid () = let val u = !uid in uid := u + 1; u end
            val posDq = encodeSingleAttr (
              buf, nextUid (), AttrPosition, 3, false, #positionBits opts,
              false, PredDifference, emptyPara, NONE, NONE, numPoints,
              Mesh.CustomReal {components = 3, data = #positions raw})
            val () = Option.app (fn ns =>
              ignore (encodeSingleAttr (
                buf, nextUid (), AttrNormal, 3, true, #normalBits opts,
                #octahedralNormals opts, PredDifference, emptyPara,
                posDq, NONE, numPoints,
                Mesh.CustomReal {components = 3, data = ns}))) (#normals raw)
            val () = Option.app (fn cols =>
              ignore (encodeSingleAttr (
                buf, nextUid (), AttrColor, 4, true, #colorBits opts,
                false, PredDifference, emptyPara,
                posDq, NONE, numPoints,
                Mesh.CustomReal {components = 4, data = cols}))) (#colors raw)
            val () = List.app (fn (_, ca) =>
              ignore (encodeSingleAttr (
                buf, nextUid (), AttrGeneric,
                case ca of Mesh.CustomReal {components, ...} => components | Mesh.CustomInt {components, ...} => components,
                false, #genericBits opts, false, PredDifference, emptyPara, posDq, NONE, numPoints, ca)))
              (#customAttrs raw)
          in
            ByteBuf.toVector buf
          end
    end

  (* ---- File I/O ---- *)

  fun readFileBounded (limits : MeshIoLimits.limits, path : string) : Word8Vector.vector =
    let
      val () = MeshIoLimits.validate limits
      val ins =
        BinIO.openIn path
        handle IO.Io {name, cause, ...} =>
          MeshError.fail (MeshError.IoError, "DRACO_IO_OPEN",
            "cannot open Draco file '" ^ name ^ "': " ^ exnMessage cause)
      val buf = ByteBuf.new 4096
      val total = ref (IntInf.fromInt 0)
      fun readLoop () =
        let
          val chunk = BinIO.inputN (ins, 65536)
          val n = Word8Vector.length chunk
        in
          if n = 0 then ()
          else
            let
              val nextTotal = IntInf.+ (!total, IntInf.fromInt n)
              val () =
                MeshIoLimits.checkBufferBytes (limits, nextTotal)
                handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
            in
              total := nextTotal;
              ByteBuf.pushBytes (buf, chunk);
              readLoop ()
            end
        end
      val () =
        (readLoop (); BinIO.closeIn ins)
        handle MeshError.MeshError e => (BinIO.closeIn ins handle _ => (); raise MeshError.MeshError e)
             | IO.Io {name, cause, ...} =>
                 (BinIO.closeIn ins handle _ => ();
                  MeshError.fail (MeshError.IoError, "DRACO_IO_READ",
                    "error reading Draco file '" ^ name ^ "': " ^ exnMessage cause))
    in
      ByteBuf.toVector buf
    end

  fun readMeshFile limits path =
    decodeMesh limits (readFileBounded (limits, path))

  fun writeMeshFile opts path m =
    let
      val {bytes, ...} = encodeMesh opts m
      val outs =
        BinIO.openOut path
        handle IO.Io {name, cause, ...} =>
          MeshError.fail (MeshError.IoError, "DRACO_IO_CREATE",
            "cannot create Draco file '" ^ name ^ "': " ^ exnMessage cause)
    in
      (BinIO.output (outs, bytes); BinIO.closeOut outs)
      handle IO.Io {name, cause, ...} =>
        (BinIO.closeOut outs handle _ => ();
         MeshError.fail (MeshError.IoError, "DRACO_IO_WRITE",
           "error writing Draco file '" ^ name ^ "': " ^ exnMessage cause))
    end
end
