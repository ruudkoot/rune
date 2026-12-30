(* SciPy-compatible `.npz` sparse matrix and N-D sparse tensor archive codec
   built directly over `lib/zip` and `TensorNpy`, with zero-decompression
   header inspection and pre-allocation bomb limits.

   Implements: SPARSE_NPZ *)
structure SparseNpz :> SPARSE_NPZ =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure DS = DynSparse
  structure ST = SparseTensor

  type header = {
    format : string,
    shape : int list,
    nnz : int,
    dtypeName : string
  }

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  val minIntInf : IntInf.int =
    case Int.minInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.~ (IntInf.fromInt 1073741824)

  val maxMetaEntryBytes : IntInf.int = IntInf.fromInt 65536
  val maxHeaderProbeBytes : int = 65552

  (* ---- Error & Limit Mapping ---- *)

  fun mapZipError (Zip.ZipError {kind, entry, message, ...}) : exn =
        let
          val prefix = case entry of SOME e => "npz (" ^ e ^ "): " | NONE => "npz: "
        in
          case kind of
            Zip.OutputLimitExceeded => E.Error {code = E.LimitExceeded, message = prefix ^ message}
          | Zip.RatioLimitExceeded => E.Error {code = E.LimitExceeded, message = prefix ^ message}
          | Zip.EntryLimitExceeded => E.Error {code = E.LimitExceeded, message = prefix ^ message}
          | Zip.CodecLimitExceeded => E.Error {code = E.LimitExceeded, message = prefix ^ message}
          | _ => E.Error {code = E.InvalidFormat, message = prefix ^ message}
        end
    | mapZipError ex = ex

  fun mapTensorError (TensorError.TensorError {code, message}) : exn =
        let
          val sparseCode =
            case code of
              TensorError.LimitExceeded => E.LimitExceeded
            | TensorError.UnsupportedDtype => E.InvalidDtype
            | TensorError.DtypeMismatch => E.InvalidDtype
            | TensorError.ShapeMismatch => E.DimensionMismatch
            | TensorError.InvalidShape => E.DimensionMismatch
            | TensorError.OutOfBounds => E.IndexOutOfBounds
            | TensorError.NonFiniteInput => E.NonFiniteInput
            | _ => E.InvalidFormat
        in
          E.Error {code = sparseCode, message = message}
        end
    | mapTensorError ex = ex

  fun toTensorLimitsWithMax (lim : L.t) (maxElems : IntInf.int) : TensorError.limits =
    {
      maxRank = Int.max (3, #maxTensorRank lim),
      maxElements = maxElems,
      maxBytes = #maxFormatBytes lim,
      maxHeaderBytes = 65536,
      maxEntries = 64,
      maxEinsumOperands = 8,
      maxLapackIter = 1000
    }

  fun dataLimits (lim : L.t) : TensorError.limits =
    toTensorLimitsWithMax lim (IntInf.fromInt (#maxNnz lim))

  fun ptrLimits (lim : L.t) : TensorError.limits =
    toTensorLimitsWithMax lim (IntInf.+ (IntInf.fromInt (#maxDim lim), IntInf.fromInt 1))

  fun coordsLimits (lim : L.t) : TensorError.limits =
    toTensorLimitsWithMax lim (IntInf.* (IntInf.fromInt (#maxTensorRank lim), IntInf.fromInt (#maxNnz lim)))

  fun metaLimits (lim : L.t) : TensorError.limits =
    toTensorLimitsWithMax lim (IntInf.fromInt 64)

  fun makeZipReadOpts (lim : L.t) : Zip.read_options =
    let
      val base = Zip.defaultReadOptions
      val baseLim = #limits base
      val cap = #maxFormatBytes lim
      val zLim : Zip.limits = {
        maxEntries = SOME 64,
        maxEntryUncompressed = SOME cap,
        maxTotalUncompressed = SOME cap,
        maxCompressionRatio = #maxCompressionRatio baseLim,
        ratioMinBytes = IntInf.min (#ratioMinBytes baseLim, cap),
        maxLzmaDictBytes = #maxLzmaDictBytes baseLim,
        maxZstdWindowBytes = #maxZstdWindowBytes baseLim,
        maxExtraBytes = #maxExtraBytes baseLim,
        maxCommentBytes = #maxCommentBytes baseLim,
        allowOverlappingEntries = false,
        allowDuplicateNames = false,
        allowPrefixBytes = true,
        allowTrailingBytes = true,
        checkLocalCentralConsistency = true,
        iso21320Only = false
      }
    in
      {
        limits = zLim,
        legacyEncoding = #legacyEncoding base,
        utf8Mode = #utf8Mode base,
        codecs = #codecs base
      }
    end

  fun makeZipWriteOpts (compress : bool) : Zip.write_options =
    let
      val base = Zip.defaultWriteOptions
    in
      {
        defaultMethod = if compress then ZipFormat.Deflate else ZipFormat.Store,
        deflateLevel = #deflateLevel base,
        bzip2BlockSize = #bzip2BlockSize base,
        lzmaProps = #lzmaProps base,
        zstdOptions = #zstdOptions base,
        comment = #comment base,
        prefix = #prefix base,
        forceZip64 = #forceZip64 base,
        useDataDescriptor = #useDataDescriptor base,
        emitExtendedTimestamp = #emitExtendedTimestamp base,
        reproducible = #reproducible base,
        fixedTime = #fixedTime base,
        sortEntries = #sortEntries base,
        rngSeed = #rngSeed base,
        codecs = #codecs base
      }
    end

  (* ---- String Scalar `.npy` Codec (for `format.npy`: `|S*`, `<U*`, `>U*`) ---- *)

  val npyMagic : Word8.word list = [0wx93, 0wx4E, 0wx55, 0wx4D, 0wx50, 0wx59]

  fun parseNpyPreamble (bytes : Word8Vector.vector) : int * int =
    let
      val n = Word8Vector.length bytes
      val () =
        if n < 10 then E.fail (E.InvalidFormat, "npy: buffer shorter than 10-byte preamble")
        else ()
      fun chkM (_, []) = ()
        | chkM (i, b :: bs) =
            if Word8Vector.sub (bytes, i) = b then chkM (i + 1, bs)
            else E.fail (E.InvalidFormat, "npy: invalid magic header")
      val () = chkM (0, npyMagic)
      val maj = Word8.toInt (Word8Vector.sub (bytes, 6))
      val min = Word8.toInt (Word8Vector.sub (bytes, 7))
      val (preLen, hdrLenInf) =
        case (maj, min) of
          (1, 0) => (10, IntInf.fromInt (Binary.getU16LE (bytes, 8)))
        | (2, 0) =>
            if n < 12 then E.fail (E.InvalidFormat, "npy: truncated v2 header")
            else (12, Word32.toLargeInt (Binary.getU32LE (bytes, 8)))
        | (3, 0) =>
            if n < 12 then E.fail (E.InvalidFormat, "npy: truncated v3 header")
            else (12, Word32.toLargeInt (Binary.getU32LE (bytes, 8)))
        | _ => E.fail (E.InvalidFormat, "npy: unsupported format version")
      val () =
        if IntInf.<= (hdrLenInf, IntInf.fromInt 0) orelse IntInf.> (hdrLenInf, IntInf.fromInt 65536) then
          E.fail (E.InvalidFormat, "npy: invalid header length")
        else ()
      val hdrLen = IntInf.toInt hdrLenInf
      val () =
        if n < preLen + hdrLen then
          E.fail (E.InvalidFormat, "npy: truncated header length")
        else ()
    in
      (preLen, hdrLen)
    end

  fun parseStrictNonNegInt (s : string) : int option =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (s, i) in
            if c >= #"0" andalso c <= #"9" then
              let
                val d = Char.ord c - Char.ord #"0"
                val next = acc * 10 + d
              in
                if next > 1024 then NONE
                else loop (i + 1, next)
              end
            else NONE
          end
    in
      if n = 0 orelse n > 10 then NONE
      else loop (0, 0)
    end

  fun parseFormatStringDict (hdrStr : string) : string * string * string =
    let
      val n = String.size hdrStr
      fun skipWs i = if i < n andalso Char.isSpace (String.sub (hdrStr, i)) then skipWs (i + 1) else i
      fun parseQuoted i =
        let val j = skipWs i
        in
          if j >= n then E.fail (E.InvalidFormat, "format.npy: expected quoted string")
          else
            let
              val q = String.sub (hdrStr, j)
              val () = if q = #"'" orelse q = #"\"" then () else E.fail (E.InvalidFormat, "format.npy: expected quote")
              fun loop (k, acc) =
                if k >= n then E.fail (E.InvalidFormat, "format.npy: unterminated string")
                else
                  let val c = String.sub (hdrStr, k)
                  in
                    if c = q then (String.implode (List.rev acc), k + 1)
                    else if c = #"\\" then
                      if k + 1 < n then loop (k + 2, String.sub (hdrStr, k + 1) :: acc)
                      else E.fail (E.InvalidFormat, "format.npy: unterminated escape in string")
                    else loop (k + 1, c :: acc)
                  end
            in
              loop (j + 1, [])
            end
        end
      fun expectChar (i, ch) =
        let val j = skipWs i
        in
          if j < n andalso String.sub (hdrStr, j) = ch then j + 1
          else E.fail (E.InvalidFormat, ("format.npy: expected '" ^ String.str ch ^ "'"))
        end
      fun parseTuple i =
        let
          val j = expectChar (i, #"(")
          fun findEnd k =
            if k >= n then E.fail (E.InvalidFormat, "format.npy: unterminated shape tuple")
            else if String.sub (hdrStr, k) = #")" then k
            else findEnd (k + 1)
          val k = findEnd j
        in
          (String.concat (String.tokens Char.isSpace (String.substring (hdrStr, j, k - j))), k + 1)
        end
      fun parseBool i =
        let val j = skipWs i
        in
          if j + 4 <= n andalso String.substring (hdrStr, j, 4) = "True" then ("True", j + 4)
          else if j + 5 <= n andalso String.substring (hdrStr, j, 5) = "False" then ("False", j + 5)
          else E.fail (E.InvalidFormat, "format.npy: expected bool")
        end
      val p0 = expectChar (0, #"{")
      fun loop (pos, descrO, fortO, shpO) =
        let val p = skipWs pos
        in
          if p < n andalso String.sub (hdrStr, p) = #"}" then (p + 1, descrO, fortO, shpO)
          else
            let
              val (k, p1) = parseQuoted p
              val p2 = expectChar (p1, #":")
              val p3 = skipWs p2
              val (v, p4) =
                if p3 < n andalso (String.sub (hdrStr, p3) = #"'" orelse String.sub (hdrStr, p3) = #"\"") then
                  parseQuoted p3
                else if p3 < n andalso String.sub (hdrStr, p3) = #"(" then
                  parseTuple p3
                else parseBool p3
              val (d', f', s') =
                case k of
                  "descr" =>
                    if Option.isSome descrO then E.fail (E.InvalidFormat, "format.npy: duplicate key 'descr'")
                    else (SOME v, fortO, shpO)
                | "fortran_order" =>
                    if Option.isSome fortO then E.fail (E.InvalidFormat, "format.npy: duplicate key 'fortran_order'")
                    else (descrO, SOME v, shpO)
                | "shape" =>
                    if Option.isSome shpO then E.fail (E.InvalidFormat, "format.npy: duplicate key 'shape'")
                    else (descrO, fortO, SOME v)
                | _ => E.fail (E.InvalidFormat, ("format.npy: unexpected key '" ^ k ^ "'"))
              val p5 = skipWs p4
            in
              if p5 < n andalso String.sub (hdrStr, p5) = #"," then loop (p5 + 1, d', f', s')
              else if p5 < n andalso String.sub (hdrStr, p5) = #"}" then (p5 + 1, d', f', s')
              else E.fail (E.InvalidFormat, "format.npy: expected ',' or '}'")
            end
        end
      val (endPos, descrO, fortO, shpO) = loop (p0, NONE, NONE, NONE)
      val () =
        if skipWs endPos <> n then
          E.fail (E.InvalidFormat, "format.npy: trailing non-whitespace characters in header")
        else ()
    in
      case (descrO, fortO, shpO) of
        (SOME d, SOME f, SOME s) => (d, f, s)
      | _ => E.fail (E.InvalidFormat, "format.npy: missing required header keys")
    end

  fun decodeFormatNpy (bytes : Word8Vector.vector) : string =
    let
      val (preLen, hdrLen) = parseNpyPreamble bytes
      val hdrStr = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, preLen, SOME hdrLen)))
      val (descr, _, shpStr) = parseFormatStringDict hdrStr
      val () =
        if shpStr = "" orelse shpStr = "1," then ()
        else E.fail (E.InvalidFormat, ("format.npy: expected scalar or (1,) shape, got (" ^ shpStr ^ ")"))
      val dataOff = preLen + hdrLen
      val dataLen = Word8Vector.length bytes - dataOff
      val dn = String.size descr
      val () = if dn < 2 then E.fail (E.InvalidFormat, ("format.npy: invalid descr '" ^ descr ^ "'")) else ()
      val (endian, kindAndLen) =
        case String.sub (descr, 0) of
          #"|" => (#"|", String.extract (descr, 1, NONE))
        | #"<" => (#"<", String.extract (descr, 1, NONE))
        | #">" => (#">", String.extract (descr, 1, NONE))
        | #"=" => (#"<", String.extract (descr, 1, NONE))
        | _ => (#"|", descr)
      val () =
        if String.size kindAndLen < 2 then
          E.fail (E.InvalidFormat, ("format.npy: invalid string dtype '" ^ descr ^ "'"))
        else ()
      val kindCh = String.sub (kindAndLen, 0)
      val charCnt =
        case parseStrictNonNegInt (String.extract (kindAndLen, 1, NONE)) of
          SOME k => k
        | NONE => E.fail (E.InvalidFormat, ("format.npy: invalid string dtype '" ^ descr ^ "'"))
      fun stripTrailingNulBytes cs =
        let
          fun drop [] = []
            | drop (0w0 :: rest) = drop rest
            | drop xs = List.rev xs
        in
          String.implode (List.map (fn w => Char.chr (Word8.toInt w)) (drop (List.rev cs)))
        end
    in
      case kindCh of
        #"S" =>
          if dataLen <> charCnt then
            E.fail (E.InvalidFormat, "format.npy: |S payload length mismatch")
          else
            let
              val bs = List.tabulate (charCnt, fn i => Word8Vector.sub (bytes, dataOff + i))
            in
              stripTrailingNulBytes bs
            end
      | #"U" =>
          if dataLen <> 4 * charCnt then
            E.fail (E.InvalidFormat, "format.npy: U payload length mismatch")
          else
            let
              fun readU32 i =
                let val off = dataOff + 4 * i
                in
                  if endian = #">" then Binary.getU32BE (bytes, off)
                  else Binary.getU32LE (bytes, off)
                end
              val cps = List.tabulate (charCnt, readU32)
              fun dropTrailingZero [] = []
                | dropTrailingZero (0w0 :: rest) = dropTrailingZero rest
                | dropTrailingZero xs = List.rev xs
              val trimmed = dropTrailingZero (List.rev cps)
            in
              String.implode (List.map (fn cpW =>
                if cpW = 0w0 then
                  E.fail (E.InvalidFormat, "format.npy: embedded NUL in format string")
                else if Word32.> (cpW, 0w127) then
                  E.fail (E.InvalidFormat, "format.npy: non-ASCII format string")
                else Char.chr (Word32.toInt cpW)) trimmed)
            end
      | _ => E.fail (E.InvalidFormat, ("format.npy: expected string dtype |S or <U, got '" ^ descr ^ "'"))
    end

  fun encodeFormatNpy (fmt : string) : Word8Vector.vector =
    let
      val len = Int.max (1, String.size fmt)
      val descr = "|S" ^ Int.toString len
      val baseDict = "{'descr': '" ^ descr ^ "', 'fortran_order': False, 'shape': (), }"
      val minTotal = 10 + String.size baseDict + 1
      val pad = (64 - (minTotal mod 64)) mod 64
      val hdrLen = String.size baseDict + pad + 1
      val hdrStr = baseDict ^ CharVector.tabulate (pad, fn _ => #" ") ^ "\n"
      val pre = Word8Array.array (10, 0w0)
      val () =
        let fun setM (_, []) = () | setM (i, b :: bs) = (Word8Array.update (pre, i, b); setM (i + 1, bs))
        in setM (0, npyMagic) end
      val () = Word8Array.update (pre, 6, 0w1)
      val () = Word8Array.update (pre, 7, 0w0)
      val () = Binary.setU16LE (pre, 8, hdrLen)
      val payload = Word8Array.tabulate (len, fn i =>
        if i < String.size fmt then Word8.fromInt (Char.ord (String.sub (fmt, i))) else 0w0)
    in
      Word8Vector.concat [Word8Array.vector pre, Byte.stringToBytes hdrStr, Word8Array.vector payload]
    end

  (* ---- ZIP Archive Helpers & Zero-Decompression Header Inspection ---- *)

  fun findEntryExn (arch : Zip.archive) (name : string) : Zip.entry =
    case Zip.find (arch, name) of
      SOME e => e
    | NONE => E.fail (E.InvalidFormat, ("npz: missing required entry '" ^ name ^ "'"))

  fun readSmallEntry (lim : L.t) (arch : Zip.archive) (name : string) : Word8Vector.vector =
    let
      val e = findEntryExn arch name
      val cap = IntInf.min (maxMetaEntryBytes, #maxFormatBytes lim)
      val () =
        if IntInf.> (#uncompressedSize e, cap) then
          E.fail (E.LimitExceeded, ("npz: metadata entry '" ^ name ^ "' exceeds byte limit"))
        else ()
    in
      Zip.readEntry (arch, e)
      handle ex => raise mapZipError ex
    end

  exception GotHeaderPrefix

  fun inspectEntryNpyHeader (tlim : TensorError.limits) (arch : Zip.archive) (e : Zip.entry) : TensorNpy.header =
    let
      val totalSz = #uncompressedSize e
      val chunks = ref ([] : Word8Vector.vector list)
      val accLen = ref 0
      val () =
        (Zip.streamEntry (arch, e, fn sl =>
          let
            val n = Word8VectorSlice.length sl
            val need = Int.min (n, maxHeaderProbeBytes - !accLen)
          in
            if need > 0 then
              let
                val v = Word8VectorSlice.vector (Word8VectorSlice.subslice (sl, 0, SOME need))
              in
                chunks := v :: !chunks;
                accLen := !accLen + need
              end
            else ();
            if !accLen >= maxHeaderProbeBytes then raise GotHeaderPrefix else ()
          end)
         handle GotHeaderPrefix => ()
              | ex => raise mapZipError ex)
      val prefix = Word8Vector.concat (List.rev (!chunks))
      val pLen = Word8Vector.length prefix
      val vSrc = ByteSource.fromReader {
        size = totalSz,
        readAt = fn (off, len) =>
          if IntInf.< (off, IntInf.fromInt 0) orelse len < 0 then raise Subscript
          else if IntInf.>= (off, IntInf.fromInt pLen) then Word8Vector.fromList []
          else
            let
              val s = IntInf.toInt off
              val take = Int.min (len, pLen - s)
            in
              Word8VectorSlice.vector (Word8VectorSlice.slice (prefix, s, SOME take))
            end,
        close = fn () => ()
      }
    in
      TensorNpy.inspectSource tlim vSrc
      handle ex => raise mapTensorError ex
    end

  fun decodeInt1D (tlim : TensorError.limits) (maxAllow : IntInf.int) (bytes : Word8Vector.vector) (label : string) : int vector =
    let
      val dyn =
        TensorNpy.decode tlim bytes
        handle ex => raise mapTensorError ex
      val () =
        if DT.rank dyn <> 1 then
          E.fail (E.InvalidFormat, ("npz: '" ^ label ^ "' must be 1-D integer array"))
        else ()
      val dtId = DT.dtypeId dyn
      val () =
        if D.isInt dtId then ()
        else E.fail (E.InvalidFormat, ("npz: '" ^ label ^ "' must have integer dtype, got " ^ D.idName dtId))
      val tInf =
        DT.unpackExn D.intInf (DT.cast D.IntInf dyn)
        handle ex => raise mapTensorError ex
      val vInf = T.toVector tInf
    in
      Vector.map (fn x =>
        if IntInf.< (x, minIntInf) then
          E.fail (E.InvalidFormat, ("npz: '" ^ label ^ "' value " ^ IntInf.toString x ^ " below supported integer range"))
        else if IntInf.> (x, maxAllow) orelse IntInf.> (x, maxIntInf) then
          E.fail (E.LimitExceeded, ("npz: '" ^ label ^ "' value " ^ IntInf.toString x ^ " exceeds limit"))
        else IntInf.toInt x) vInf
    end

  fun decodeInt2D (tlim : TensorError.limits) (maxAllow : IntInf.int) (bytes : Word8Vector.vector) (label : string) : int * int * int vector =
    let
      val dyn =
        TensorNpy.decode tlim bytes
        handle ex => raise mapTensorError ex
      val (r, c) =
        case DT.shape dyn of
          [a, b] => (a, b)
        | _ => E.fail (E.InvalidFormat, ("npz: '" ^ label ^ "' must be 2-D integer array"))
      val dtId = DT.dtypeId dyn
      val () =
        if D.isInt dtId then ()
        else E.fail (E.InvalidFormat, ("npz: '" ^ label ^ "' must have integer dtype, got " ^ D.idName dtId))
      val tInf =
        DT.unpackExn D.intInf (DT.cast D.IntInf dyn)
        handle ex => raise mapTensorError ex
      val vInf = T.toVector (T.contiguous tInf)
      val v =
        Vector.map (fn x =>
          if IntInf.< (x, IntInf.fromInt 0) then
            E.fail (E.IndexOutOfBounds, ("npz: negative coordinate in '" ^ label ^ "'"))
          else if IntInf.> (x, maxAllow) orelse IntInf.> (x, maxIntInf) then
            E.fail (E.LimitExceeded, ("npz: '" ^ label ^ "' value exceeds limit"))
          else IntInf.toInt x) vInf
    in
      (r, c, v)
    end

  fun decodeShape (lim : L.t) (arch : Zip.archive) : int list =
    let
      val bytes = readSmallEntry lim arch "shape.npy"
      val v = decodeInt1D (metaLimits lim) (IntInf.fromInt (#maxDim lim)) bytes "shape.npy"
      val shp = Vector.foldr (op ::) [] v
    in
      List.app (fn d =>
        if d < 0 then E.fail (E.InvalidFormat, ("npz: negative dimension " ^ Int.toString d ^ " in shape.npy"))
        else ()) shp;
      shp
    end

  (* ---- Public `inspectHeader` ---- *)

  fun inspectHeader (lim : L.t) (bytes : Word8Vector.vector) : header =
    let
      val () = L.validate lim
      val dlim = dataLimits lim
      val plim = ptrLimits lim
      val clim = coordsLimits lim
      val mlim = metaLimits lim
      val arch =
        Zip.openBytesWith (makeZipReadOpts lim) bytes
        handle ex => raise mapZipError ex
      fun requireRank2 (shp : int list) : int * int =
        case shp of
          [r, c] => (r, c)
        | _ => E.fail (E.DimensionMismatch,
                 ("npz: 2-D sparse matrix requires 2-element shape, got rank " ^ Int.toString (List.length shp)))
      fun work () =
        let
          val fmt = decodeFormatNpy (readSmallEntry lim arch "format.npy")
          val shp = decodeShape lim arch
          val dataEntry = findEntryExn arch "data.npy"
          val dataHdr = inspectEntryNpyHeader dlim arch dataEntry
          val dataShp = #shape dataHdr
          val nnzEst =
            case fmt of
              "csr" =>
                let
                  val _ = requireRank2 shp
                  val _ = inspectEntryNpyHeader plim arch (findEntryExn arch "indptr.npy")
                  val _ = inspectEntryNpyHeader dlim arch (findEntryExn arch "indices.npy")
                in
                  case dataShp of [n] => n | _ => E.fail (E.InvalidFormat, "npz: csr data.npy must be 1-D")
                end
            | "csc" =>
                let
                  val _ = requireRank2 shp
                  val _ = inspectEntryNpyHeader plim arch (findEntryExn arch "indptr.npy")
                  val _ = inspectEntryNpyHeader dlim arch (findEntryExn arch "indices.npy")
                in
                  case dataShp of [n] => n | _ => E.fail (E.InvalidFormat, "npz: csc data.npy must be 1-D")
                end
            | "coo" =>
                let
                  val _ = requireRank2 shp
                  val _ = inspectEntryNpyHeader dlim arch (findEntryExn arch "row.npy")
                  val _ = inspectEntryNpyHeader dlim arch (findEntryExn arch "col.npy")
                in
                  case dataShp of [n] => n | _ => E.fail (E.InvalidFormat, "npz: coo data.npy must be 1-D")
                end
            | "bsr" =>
                let
                  val (nr, nc) = requireRank2 shp
                  val _ = inspectEntryNpyHeader plim arch (findEntryExn arch "indptr.npy")
                  val _ = inspectEntryNpyHeader dlim arch (findEntryExn arch "indices.npy")
                in
                  case dataShp of
                    [nb, br, bc] =>
                      let
                        val () =
                          if br <= 0 orelse bc <= 0 then
                            E.fail (E.DimensionMismatch, "npz: BSR block dimensions must be positive")
                          else if br > #maxBlockSize lim orelse bc > #maxBlockSize lim then
                            E.fail (E.LimitExceeded, "npz: BSR block size exceeds maxBlockSize")
                          else if nr mod br <> 0 orelse nc mod bc <> 0 then
                            E.fail (E.DimensionMismatch, "npz: BSR block shape does not divide matrix shape")
                          else ()
                        val prod = IntInf.* (IntInf.fromInt nb, IntInf.* (IntInf.fromInt br, IntInf.fromInt bc))
                      in
                        if IntInf.> (prod, IntInf.fromInt (#maxNnz lim)) orelse IntInf.> (prod, maxIntInf) then
                          E.fail (E.LimitExceeded, "npz: BSR nnz exceeds maxNnz")
                        else IntInf.toInt prod
                      end
                  | _ => E.fail (E.InvalidFormat, "npz: bsr data.npy must be 3-D [nblocks, br, bc]")
                end
            | "dia" =>
                let
                  val _ = requireRank2 shp
                  val _ = inspectEntryNpyHeader dlim arch (findEntryExn arch "offsets.npy")
                in
                  case dataShp of
                    [nd, l] =>
                      let
                        val prod = IntInf.* (IntInf.fromInt nd, IntInf.fromInt l)
                      in
                        if IntInf.> (prod, IntInf.fromInt (#maxNnz lim)) orelse IntInf.> (prod, maxIntInf) then
                          E.fail (E.LimitExceeded, "npz: DIA data size exceeds maxNnz")
                        else IntInf.toInt prod
                      end
                  | _ => E.fail (E.InvalidFormat, "npz: dia data.npy must be 2-D [numDiags, L]")
                end
            | "sparse_tensor_coo" =>
                let
                  val () =
                    if List.length shp > #maxTensorRank lim then
                      E.fail (E.LimitExceeded, "npz: tensor rank exceeds maxTensorRank")
                    else ()
                  val _ = inspectEntryNpyHeader clim arch (findEntryExn arch "coords.npy")
                in
                  case dataShp of [n] => n | _ => E.fail (E.InvalidFormat, "npz: sparse_tensor_coo data.npy must be 1-D")
                end
            | "sparse_tensor_csf" =>
                let
                  val () =
                    if List.length shp > #maxTensorRank lim then
                      E.fail (E.LimitExceeded, "npz: tensor rank exceeds maxTensorRank")
                    else ()
                  val _ = inspectEntryNpyHeader clim arch (findEntryExn arch "coords.npy")
                  val _ = inspectEntryNpyHeader mlim arch (findEntryExn arch "mode_order.npy")
                in
                  case dataShp of [n] => n | _ => E.fail (E.InvalidFormat, "npz: sparse_tensor_csf data.npy must be 1-D")
                end
            | other => E.fail (E.InvalidFormat, ("npz: unsupported sparse format '" ^ other ^ "'"))
          val () =
            if nnzEst > #maxNnz lim then
              E.fail (E.LimitExceeded, ("npz: nnz " ^ Int.toString nnzEst ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
            else ()
        in
          {
            format = fmt,
            shape = shp,
            nnz = nnzEst,
            dtypeName = D.idName (#dtype dataHdr)
          }
        end
    in
      (work () before Zip.close arch)
      handle ex => (Zip.close arch handle _ => (); raise ex)
    end

  (* ---- Decode Helpers ---- *)

  fun readEntryBytesChecked (lim : L.t) (arch : Zip.archive) (name : string) : Word8Vector.vector =
    let
      val e = findEntryExn arch name
      val cap = #maxFormatBytes lim
      val () =
        if IntInf.> (#uncompressedSize e, cap) then
          E.fail (E.LimitExceeded, ("npz: entry '" ^ name ^ "' uncompressed size exceeds maxFormatBytes"))
        else ()
    in
      Zip.readEntry (arch, e)
      handle ex => raise mapZipError ex
    end

  fun decodeSparseFromArchive (lim : L.t) (arch : Zip.archive) : DS.t =
    let
      val dlim = dataLimits lim
      val plim = ptrLimits lim
      val fmt = decodeFormatNpy (readSmallEntry lim arch "format.npy")
      val () =
        case fmt of
          "csr" => ()
        | "csc" => ()
        | "coo" => ()
        | "bsr" => ()
        | "dia" => ()
        | other => E.fail (E.InvalidFormat, ("npz: unsupported 2-D sparse format '" ^ other ^ "'"))
      val shp = decodeShape lim arch
      val (nrows, ncols) =
        case shp of
          [r, c] => (r, c)
        | _ => E.fail (E.DimensionMismatch, ("npz: 2-D sparse matrix requires 2-element shape, got rank " ^ Int.toString (List.length shp)))
      (* Zero-payload pre-decompression header inspection on all required arrays *)
      val () =
        case fmt of
          "csr" =>
            (ignore (inspectEntryNpyHeader plim arch (findEntryExn arch "indptr.npy"));
             ignore (inspectEntryNpyHeader dlim arch (findEntryExn arch "indices.npy")))
        | "csc" =>
            (ignore (inspectEntryNpyHeader plim arch (findEntryExn arch "indptr.npy"));
             ignore (inspectEntryNpyHeader dlim arch (findEntryExn arch "indices.npy")))
        | "coo" =>
            (ignore (inspectEntryNpyHeader dlim arch (findEntryExn arch "row.npy"));
             ignore (inspectEntryNpyHeader dlim arch (findEntryExn arch "col.npy")))
        | "bsr" =>
            (ignore (inspectEntryNpyHeader plim arch (findEntryExn arch "indptr.npy"));
             ignore (inspectEntryNpyHeader dlim arch (findEntryExn arch "indices.npy")))
        | "dia" =>
            ignore (inspectEntryNpyHeader dlim arch (findEntryExn arch "offsets.npy"))
        | _ => ()
      val dataEntry = findEntryExn arch "data.npy"
      val _ = inspectEntryNpyHeader dlim arch dataEntry
      val dataBytes = readEntryBytesChecked lim arch "data.npy"
      val dataDyn =
        TensorNpy.decode dlim dataBytes
        handle ex => raise mapTensorError ex

      fun buildTyped (dt : 'a D.dtype) (dataTen : 'a T.t) : DS.t =
        case fmt of
          "csr" =>
            let
              val indptrBytes = readEntryBytesChecked lim arch "indptr.npy"
              val indicesBytes = readEntryBytesChecked lim arch "indices.npy"
              val rp = decodeInt1D plim (IntInf.fromInt (#maxNnz lim)) indptrBytes "indptr.npy"
              val ci = decodeInt1D dlim (IntInf.fromInt (#maxDim lim)) indicesBytes "indices.npy"
              val () =
                if T.rank dataTen <> 1 then E.fail (E.InvalidFormat, "npz: csr data.npy must be 1-D")
                else ()
            in
              DS.pack (M.fromCsrWithLimits lim dt {
                rows = nrows, cols = ncols, rowPtr = rp, colIdx = ci, values = T.toVector (T.contiguous dataTen)
              })
            end
        | "csc" =>
            let
              val indptrBytes = readEntryBytesChecked lim arch "indptr.npy"
              val indicesBytes = readEntryBytesChecked lim arch "indices.npy"
              val cp = decodeInt1D plim (IntInf.fromInt (#maxNnz lim)) indptrBytes "indptr.npy"
              val ri = decodeInt1D dlim (IntInf.fromInt (#maxDim lim)) indicesBytes "indices.npy"
              val () =
                if T.rank dataTen <> 1 then E.fail (E.InvalidFormat, "npz: csc data.npy must be 1-D")
                else ()
            in
              DS.pack (M.fromCscWithLimits lim dt {
                rows = nrows, cols = ncols, colPtr = cp, rowIdx = ri, values = T.toVector (T.contiguous dataTen)
              })
            end
        | "coo" =>
            let
              val rowBytes = readEntryBytesChecked lim arch "row.npy"
              val colBytes = readEntryBytesChecked lim arch "col.npy"
              val ri = decodeInt1D dlim (IntInf.fromInt (#maxDim lim)) rowBytes "row.npy"
              val ci = decodeInt1D dlim (IntInf.fromInt (#maxDim lim)) colBytes "col.npy"
              val () =
                if T.rank dataTen <> 1 then E.fail (E.InvalidFormat, "npz: coo data.npy must be 1-D")
                else ()
            in
              DS.pack (M.fromCooWithLimits lim dt {
                rows = nrows, cols = ncols, rowIdx = ri, colIdx = ci, values = T.toVector (T.contiguous dataTen)
              })
            end
        | "bsr" =>
            let
              val indptrBytes = readEntryBytesChecked lim arch "indptr.npy"
              val indicesBytes = readEntryBytesChecked lim arch "indices.npy"
              val bp = decodeInt1D plim (IntInf.fromInt (#maxNnz lim)) indptrBytes "indptr.npy"
              val bi = decodeInt1D dlim (IntInf.fromInt (#maxDim lim)) indicesBytes "indices.npy"
              val (_, br, bc) =
                case T.shape dataTen of
                  [nb, rB, cB] => (nb, rB, cB)
                | _ => E.fail (E.InvalidFormat, "npz: bsr data.npy must have shape [nblocks, br, bc]")
            in
              DS.pack (M.fromBsrWithLimits lim dt {
                rows = nrows, cols = ncols, blockShape = (br, bc),
                blockPtr = bp, blockIdx = bi, blocks = T.contiguous dataTen
              })
            end
        | "dia" =>
            let
              val offBytes = readEntryBytesChecked lim arch "offsets.npy"
              val offs = decodeInt1D dlim (IntInf.fromInt (#maxDim lim)) offBytes "offsets.npy"
              val () =
                if T.size dataTen > #maxNnz lim then
                  E.fail (E.LimitExceeded, "npz: DIA data size exceeds maxNnz")
                else ()
            in
              DS.pack (M.fromDia dt {
                rows = nrows, cols = ncols, offsets = offs, diags = T.contiguous dataTen
              })
            end
        | other => E.fail (E.InvalidFormat, ("npz: unsupported 2-D sparse format '" ^ other ^ "'"))
    in
      case dataDyn of
        DT.F64 t => buildTyped D.f64 t
      | DT.F32 t => buildTyped D.f32 t
      | DT.F16 t => buildTyped D.f16 t
      | DT.BF16 t => buildTyped D.bf16 t
      | DT.C128 t => buildTyped D.c128 t
      | DT.C64 t => buildTyped D.c64 t
      | DT.I64 t => buildTyped D.i64 t
      | DT.I32 t => buildTyped D.i32 t
      | DT.I16 t => buildTyped D.i16 t
      | DT.I8 t => buildTyped D.i8 t
      | DT.U64 t => buildTyped D.u64 t
      | DT.U32 t => buildTyped D.u32 t
      | DT.U16 t => buildTyped D.u16 t
      | DT.U8 t => buildTyped D.u8 t
      | DT.Bool t => buildTyped D.bool t
      | _ => E.fail (E.InvalidDtype, "npz: unsupported scalar dtype in data.npy")
    end

  fun decode (lim : L.t) (bytes : Word8Vector.vector) : DS.t =
    let
      val () = L.validate lim
      val arch =
        Zip.openBytesWith (makeZipReadOpts lim) bytes
        handle ex => raise mapZipError ex
    in
      (decodeSparseFromArchive lim arch before Zip.close arch)
      handle ex => (Zip.close arch handle _ => (); raise ex)
    end

  fun readFile (lim : L.t) (path : string) : DS.t =
    let
      val () = L.validate lim
      val arch =
        Zip.openFileWith (makeZipReadOpts lim) path
        handle ex => raise mapZipError ex
    in
      (decodeSparseFromArchive lim arch before Zip.close arch)
      handle ex => (Zip.close arch handle _ => (); raise ex)
    end

  (* ---- Encoding Helpers ---- *)

  fun intVecToI64Ten (v : int vector) : Int64.int T.t =
    T.fromVector D.i64 ([Vector.length v], Vector.map Int64.fromInt v)

  fun intVecToI32OrI64Dyn (v : int vector) : DT.t =
    let
      val fitsI32 =
        Vector.foldl (fn (x, ok) => ok andalso x >= ~2147483647 andalso x <= 2147483647) true v
    in
      if fitsI32 then
        DT.pack (T.fromVector D.i32 ([Vector.length v], Vector.map Int32.fromInt v))
      else
        DT.pack (intVecToI64Ten v)
    end

  fun encodeTyped (a : 'a M.t) : (string * Word8Vector.vector) list =
    let
      val dt = M.dtype a
      val dtId = D.id dt
      val () =
        case dtId of
          D.IntInf => E.fail (E.InvalidDtype, "npz: IntInf sparse matrices cannot be encoded in .npz")
        | D.Rational => E.fail (E.InvalidDtype, "npz: Rational sparse matrices cannot be encoded in .npz")
        | D.Boxed _ => E.fail (E.InvalidDtype, "npz: boxed sparse matrices cannot be encoded in .npz")
        | _ => ()
      val aUse =
        case M.format a of
          M.Bsc _ => M.toCsc a
        | _ => a
      val (nr, nc) = M.shape aUse
      val shapeNpy =
        TensorNpy.encode (DT.pack (T.fromVector D.i64 ([2], Vector.fromList [Int64.fromInt nr, Int64.fromInt nc])))
        handle ex => raise mapTensorError ex
      fun encArr dyn =
        TensorNpy.encode dyn
        handle ex => raise mapTensorError ex
    in
      case M.format aUse of
        M.Csr =>
          [
            ("format.npy", encodeFormatNpy "csr"),
            ("shape.npy", shapeNpy),
            ("indptr.npy", encArr (intVecToI32OrI64Dyn (M.rowPtr aUse))),
            ("indices.npy", encArr (intVecToI32OrI64Dyn (M.colIdx aUse))),
            ("data.npy", encArr (DT.pack (T.fromVector dt ([M.nnz aUse], M.values aUse))))
          ]
      | M.Csc =>
          [
            ("format.npy", encodeFormatNpy "csc"),
            ("shape.npy", shapeNpy),
            ("indptr.npy", encArr (intVecToI32OrI64Dyn (M.colPtr aUse))),
            ("indices.npy", encArr (intVecToI32OrI64Dyn (M.rowIdx aUse))),
            ("data.npy", encArr (DT.pack (T.fromVector dt ([M.nnz aUse], M.values aUse))))
          ]
      | M.Coo =>
          [
            ("format.npy", encodeFormatNpy "coo"),
            ("shape.npy", shapeNpy),
            ("row.npy", encArr (intVecToI32OrI64Dyn (M.cooRows aUse))),
            ("col.npy", encArr (intVecToI32OrI64Dyn (M.cooCols aUse))),
            ("data.npy", encArr (DT.pack (T.fromVector dt ([M.nnz aUse], M.values aUse))))
          ]
      | M.Bsr _ =>
          [
            ("format.npy", encodeFormatNpy "bsr"),
            ("shape.npy", shapeNpy),
            ("indptr.npy", encArr (intVecToI32OrI64Dyn (M.blockPtr aUse))),
            ("indices.npy", encArr (intVecToI32OrI64Dyn (M.blockIdx aUse))),
            ("data.npy", encArr (DT.pack (M.blocks aUse)))
          ]
      | M.Bsc _ => E.fail (E.InvalidFormat, "internal BSC should have been converted to CSC")
      | M.Dia =>
          [
            ("format.npy", encodeFormatNpy "dia"),
            ("shape.npy", shapeNpy),
            ("offsets.npy", encArr (intVecToI32OrI64Dyn (M.diaOffsets aUse))),
            ("data.npy", encArr (DT.pack (M.diaData aUse)))
          ]
    end

  fun encodeDynParts (dyn : DS.t) : (string * Word8Vector.vector) list =
    case dyn of
      DS.F64 a => encodeTyped a
    | DS.F32 a => encodeTyped a
    | DS.F16 a => encodeTyped a
    | DS.BF16 a => encodeTyped a
    | DS.C128 a => encodeTyped a
    | DS.C64 a => encodeTyped a
    | DS.I64 a => encodeTyped a
    | DS.I32 a => encodeTyped a
    | DS.I16 a => encodeTyped a
    | DS.I8 a => encodeTyped a
    | DS.U64 a => encodeTyped a
    | DS.U32 a => encodeTyped a
    | DS.U16 a => encodeTyped a
    | DS.U8 a => encodeTyped a
    | DS.Bool a => encodeTyped a
    | DS.IntInf _ => E.fail (E.InvalidDtype, "npz: IntInf sparse matrices cannot be encoded in .npz")
    | DS.Rational _ => E.fail (E.InvalidDtype, "npz: Rational sparse matrices cannot be encoded in .npz")
    | DS.Boxed _ => E.fail (E.InvalidDtype, "npz: boxed sparse matrices cannot be encoded in .npz")

  fun mkSpecs (items : (string * Word8Vector.vector) list) : Zip.entry_spec list =
    List.map (fn (nm, data) => {header = Zip.makeEntryHeader nm, data = data}) items

  fun encode {compress : bool} (dyn : DS.t) : Word8Vector.vector =
    Zip.createBytes (makeZipWriteOpts compress) (mkSpecs (encodeDynParts dyn))
    handle ex => raise mapZipError ex

  fun writeFile {compress : bool} (path : string, dyn : DS.t) : unit =
    Zip.createFile (makeZipWriteOpts compress) path (mkSpecs (encodeDynParts dyn))
    handle ex => raise mapZipError ex

  (* ---- N-D SparseTensor `.npz` Codec ---- *)

  fun encodeTensor {compress : bool} (t : 'a ST.t) : Word8Vector.vector =
    let
      val dt = ST.dtype t
      val dtId = D.id dt
      val () =
        case dtId of
          D.IntInf => E.fail (E.InvalidDtype, "npz: IntInf sparse tensors cannot be encoded in .npz")
        | D.Rational => E.fail (E.InvalidDtype, "npz: Rational sparse tensors cannot be encoded in .npz")
        | D.Boxed _ => E.fail (E.InvalidDtype, "npz: boxed sparse tensors cannot be encoded in .npz")
        | _ => ()
      val shp = ST.shape t
      val rk = ST.rank t
      val nz = ST.nnz t
      val totalCoordsInf = IntInf.* (IntInf.fromInt rk, IntInf.fromInt nz)
      val () =
        if IntInf.> (totalCoordsInf, IntInf.fromInt Vector.maxLen) then
          E.fail (E.LimitExceeded, "npz: sparse tensor coordinate count exceeds Vector.maxLen")
        else ()
      val coordArr = Vector.fromList (ST.coords t)
      val flatCoords =
        Vector.tabulate (IntInf.toInt totalCoordsInf, fn idx =>
          let
            val ax = idx div nz
            val i = idx mod nz
          in
            Int64.fromInt (Vector.sub (Vector.sub (coordArr, ax), i))
          end)
      val coordsTen = T.fromVector D.i64 ([rk, nz], flatCoords)
      val shapeTen = T.fromVector D.i64 ([rk], Vector.fromList (List.map Int64.fromInt shp))
      val dataTen = T.fromVector dt ([nz], ST.values t)
      fun encArr dyn = TensorNpy.encode dyn handle ex => raise mapTensorError ex
      val baseItems =
        case ST.format t of
          ST.Coo =>
            [
              ("format.npy", encodeFormatNpy "sparse_tensor_coo"),
              ("shape.npy", encArr (DT.pack shapeTen)),
              ("coords.npy", encArr (DT.pack coordsTen)),
              ("data.npy", encArr (DT.pack dataTen))
            ]
        | ST.Csf modeOrder =>
            let
              val ordTen = T.fromVector D.i64 ([rk], Vector.fromList (List.map Int64.fromInt modeOrder))
            in
              [
                ("format.npy", encodeFormatNpy "sparse_tensor_csf"),
                ("shape.npy", encArr (DT.pack shapeTen)),
                ("mode_order.npy", encArr (DT.pack ordTen)),
                ("coords.npy", encArr (DT.pack coordsTen)),
                ("data.npy", encArr (DT.pack dataTen))
              ]
            end
    in
      Zip.createBytes (makeZipWriteOpts compress) (mkSpecs baseItems)
      handle ex => raise mapZipError ex
    end

  fun decodeTensor (lim : L.t) (dt : 'a D.dtype) (bytes : Word8Vector.vector) : 'a ST.t =
    let
      val () = L.validate lim
      val dlim = dataLimits lim
      val clim = coordsLimits lim
      val mlim = metaLimits lim
      val arch =
        Zip.openBytesWith (makeZipReadOpts lim) bytes
        handle ex => raise mapZipError ex
      fun work () =
        let
          val fmt = decodeFormatNpy (readSmallEntry lim arch "format.npy")
          val () =
            case fmt of
              "sparse_tensor_coo" => ()
            | "sparse_tensor_csf" => ()
            | other => E.fail (E.InvalidFormat, ("npz: expected sparse_tensor_coo/csf, got '" ^ other ^ "'"))
          val shp = decodeShape lim arch
          val rk = List.length shp
          val () =
            if rk > #maxTensorRank lim then
              E.fail (E.LimitExceeded,
                ("npz: tensor rank " ^ Int.toString rk ^ " exceeds maxTensorRank " ^ Int.toString (#maxTensorRank lim)))
            else ()
          val coordsEntry = findEntryExn arch "coords.npy"
          val _ = inspectEntryNpyHeader clim arch coordsEntry
          val dataEntry = findEntryExn arch "data.npy"
          val _ = inspectEntryNpyHeader dlim arch dataEntry
          val () =
            if fmt = "sparse_tensor_csf" then
              ignore (inspectEntryNpyHeader mlim arch (findEntryExn arch "mode_order.npy"))
            else ()
          val coordsBytes = readEntryBytesChecked lim arch "coords.npy"
          val (cRows, cCols, cFlat) = decodeInt2D clim (IntInf.fromInt (#maxDim lim)) coordsBytes "coords.npy"
          val () =
            if cRows <> rk then
              E.fail (E.DimensionMismatch,
                ("npz: coords.npy row count " ^ Int.toString cRows ^ " <> rank " ^ Int.toString rk))
            else if cCols > #maxNnz lim then
              E.fail (E.LimitExceeded, "npz: tensor nnz exceeds maxNnz")
            else ()
          val coordVecs = List.tabulate (rk, fn ax =>
            Vector.tabulate (cCols, fn i => Vector.sub (cFlat, ax * cCols + i)))
          val dataBytes = readEntryBytesChecked lim arch "data.npy"
          val dataTen =
            TensorNpy.decodeAs dlim dt dataBytes
            handle ex => raise mapTensorError ex
          val () =
            if T.rank dataTen <> 1 orelse T.size dataTen <> cCols then
              E.fail (E.DimensionMismatch, "npz: tensor data.npy length does not match coords.npy")
            else ()
          val coo = ST.fromCoordsWithLimits lim dt {
            shape = shp,
            coords = coordVecs,
            values = T.toVector (T.contiguous dataTen)
          }
        in
          case fmt of
            "sparse_tensor_coo" => coo
          | "sparse_tensor_csf" =>
              let
                val ordBytes = readSmallEntry lim arch "mode_order.npy"
                val ordVec = decodeInt1D mlim (IntInf.fromInt rk) ordBytes "mode_order.npy"
                val modeOrder = Vector.foldr (op ::) [] ordVec
              in
                ST.toCsf modeOrder coo
              end
          | other => E.fail (E.InvalidFormat, ("npz: expected sparse_tensor_coo/csf, got '" ^ other ^ "'"))
        end
    in
      (work () before Zip.close arch)
      handle ex => (Zip.close arch handle _ => (); raise ex)
    end
end
