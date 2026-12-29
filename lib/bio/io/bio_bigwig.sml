(* Pure-SML UCSC Binary Indexed (`bbi`) BigWig (`.bw`) and BigBed (`.bb`)
   reader and writer supporting little- and big-endian files, B+-tree
   chromosome dictionaries, R-tree 2D spatial indexes, multi-resolution zoom
   levels, and ZLIB-compressed data blocks over `ByteSource` / `ByteSink`. *)

(* Implements: BIO_BIGWIG *)
structure BioBigWig :> BIO_BIGWIG =
struct
  datatype file_kind =
      BigWig
    | BigBed

  type chrom_info = {
    name : string,
    id : int,
    size : Int64.int
  }

  type zoom_level = {
    reductionLevel : int,
    dataOffset : IntInf.int,
    indexOffset : IntInf.int
  }

  type summary = {
    region : BioCoord.region,
    validCount : Int64.int,
    minVal : real,
    maxVal : real,
    sumData : real,
    sumSquares : real,
    mean : real
  }

  type header = {
    kind : file_kind,
    version : int,
    chroms : chrom_info vector,
    zoomLevels : zoom_level vector,
    definedFieldCount : int,
    fieldCount : int,
    autoSql : string option,
    totalSummary : {
      basesCovered : Int64.int,
      minVal : real,
      maxVal : real,
      sumData : real,
      sumSquares : real
    }
  }

  type wig_interval = {
    region : BioCoord.region,
    value : real
  }

  type bigbed_record = {
    region : BioCoord.region,
    rest : string
  }

  type write_config = {
    chromSizes : BioInterval.genome_sizes,
    blockSize : int,
    itemsPerSlot : int,
    zoomLevels : int list,
    compress : bool,
    autoSql : string option
  }

  type reader = {
    limits : BioLimits.limits,
    source : ByteSource.source,
    fileSize : IntInf.int,
    order : Binary.order,
    header : header,
    fullDataOffset : IntInf.int,
    fullIndexOffset : IntInf.int,
    uncompressBufSize : IntInf.int,
    chromByName : chrom_info StringMap.map,
    chromById : chrom_info IntMap.map,
    closed : bool ref
  }

  structure IntInfSet = OrdSetFn (
    struct
      type ord_key = IntInf.int
      val compare = IntInf.compare
    end
  )

  (* ---- Constants & Magic Numbers ---- *)

  val bigWigMagic : Word32.word = 0wx888FFC26
  val bigBedMagic : Word32.word = 0wx8789F2EB
  val bptMagic : Word32.word = 0wx78CA8C91
  val rtreeMagic : Word32.word = 0wx2468ACE0

  val zeroInf : IntInf.int = IntInf.fromInt 0
  val zero64 : Int64.int = Int64.fromInt 0
  val maxU32Inf : IntInf.int = IntInf.fromLarge (Word32.toLargeInt (0wxFFFFFFFF : Word32.word))
  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823
  val maxVecInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen

  (* ---- Error Helpers ---- *)

  fun failKind (kind : BioError.kind, code : string, msg : string, off : IntInf.int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = off
    }

  fun failFormat (code : string, msg : string) : 'a =
    failKind (BioError.Format, code, msg, NONE)

  fun failFormatAt (code : string, msg : string, off : IntInf.int) : 'a =
    failKind (BioError.Format, code, msg, SOME off)

  fun failLimit (code : string, msg : string) : 'a =
    failKind (BioError.LimitExceeded, code, msg, NONE)

  fun failArg (code : string, msg : string) : 'a =
    failKind (BioError.InvalidArgument, code, msg, NONE)

  fun failCoord (code : string, msg : string) : 'a =
    failKind (BioError.Coordinate, code, msg, NONE)

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" then BioError.LimitExceeded
            else if code = "ZLIB-ADLER" orelse code = "ADLER-MISMATCH" orelse code = "CRC-MISMATCH" then
              BioError.Checksum
            else BioError.Codec
        in
          failKind (kind, "ZLIB_" ^ code, message, SOME (IntInf.fromInt byteOffset))
        end
    | ByteSink.CapacityExceeded =>
        failLimit ("SINK_CAPACITY_EXCEEDED", "BigWig/BigBed output sink capacity exceeded")
    | ByteBuf.CapacityExceeded =>
        failLimit ("BUFFER_CAPACITY_EXCEEDED", "BigWig/BigBed buffer capacity exceeded")
    | IO.Io {name, function, ...} =>
        BioError.fail {
          kind = BioError.Io,
          code = "IO_ERROR",
          message = "I/O failure in " ^ function ^ " on " ^ name,
          source = SOME name,
          line = NONE,
          offset = NONE
        }
    | Subscript =>
        failFormat ("TRUNCATED_BBI", "out-of-bounds access while decoding BigWig/BigBed")
    | Domain =>
        failFormat ("INVALID_BBI_DOMAIN", "invalid domain argument while processing BigWig/BigBed")
    | Size =>
        failLimit ("SIZE_EXCEEDED", "vector or string allocation limit exceeded")
    | Overflow =>
        failCoord ("COORD_OVERFLOW", "integer overflow while processing BigWig/BigBed")
    | _ => raise exn

  (* ---- Numeric & Safe Conversion Helpers ---- *)

  fun u32ToInt64 (w : Word32.word) : Int64.int =
    Int64.fromLarge (Word32.toLargeInt w)

  fun u32ToInf (w : Word32.word) : IntInf.int =
    Word32.toLargeInt w

  fun u32ToIntStrict (w : Word32.word, label : string) : int =
    case Binary.u32ToInt w of
      SOME n => n
    | NONE => failLimit ("INT_RANGE_EXCEEDED", label ^ " exceeds host Int.maxInt")

  fun infToIntStrict (n : IntInf.int, label : string) : int =
    if IntInf.< (n, zeroInf) then
      failFormat ("NEGATIVE_SIZE", label ^ " must be non-negative")
    else if IntInf.> (n, maxIntInf) orelse IntInf.> (n, maxVecInf) then
      failLimit ("ALLOCATION_TOO_LARGE", label ^ " exceeds host allocation limit")
    else
      IntInf.toInt n

  fun infToInt64Strict (n : IntInf.int, label : string) : Int64.int =
    if IntInf.< (n, zeroInf) then
      failCoord ("NEGATIVE_COORD", label ^ " must be non-negative")
    else
      (Int64.fromLarge n
       handle Overflow => failCoord ("COORD_OVERFLOW", label ^ " overflows Int64"))

  fun int64ToReal (x : Int64.int) : real =
    Real.fromLargeInt (Int64.toLarge x)

  fun int64ToU32Word (x : Int64.int, label : string) : Word32.word =
    let val inf = Int64.toLarge x in
      if IntInf.< (inf, zeroInf) orelse IntInf.> (inf, maxU32Inf) then
        failCoord ("U32_COORD_OUT_OF_RANGE",
                   label ^ " (" ^ Int64.toString x ^ ") exceeds BBI 32-bit coordinate range")
      else
        Word32.fromLargeInt inf
    end

  fun intToU32Word (n : int, label : string) : Word32.word =
    let val inf = IntInf.fromInt n in
      if n < 0 orelse IntInf.> (inf, maxU32Inf) then
        failArg ("U32_OUT_OF_RANGE", label ^ " (" ^ Int.toString n ^ ") out of 32-bit unsigned range")
      else
        Word32.fromLargeInt inf
    end

  fun checkRecordCap (lim : BioLimits.limits, byteLen : IntInf.int, label : string) : unit =
    if IntInf.< (byteLen, zeroInf) then
      failFormat ("NEGATIVE_LENGTH", label ^ " has negative length")
    else
      case #maxRecordBytes lim of
        NONE => ()
      | SOME m =>
          if IntInf.> (byteLen, m) then
            failLimit ("RECORD_LIMIT_EXCEEDED",
                       label ^ " (" ^ IntInf.toString byteLen ^
                       " bytes) exceeds maxRecordBytes (" ^ IntInf.toString m ^ ")")
          else ()

  fun checkHeaderCap (lim : BioLimits.limits, byteLen : IntInf.int, label : string) : unit =
    if IntInf.< (byteLen, zeroInf) then
      failFormat ("NEGATIVE_LENGTH", label ^ " has negative length")
    else
      case #maxHeaderBytes lim of
        NONE => ()
      | SOME m =>
          if IntInf.> (byteLen, m) then
            failLimit ("HEADER_LIMIT_EXCEEDED",
                       label ^ " (" ^ IntInf.toString byteLen ^
                       " bytes) exceeds maxHeaderBytes (" ^ IntInf.toString m ^ ")")
          else ()

  fun readChecked (src : ByteSource.source, fileSize : IntInf.int,
                   off : IntInf.int, len : int, label : string) : Word8Vector.vector =
    if IntInf.< (off, zeroInf) orelse len < 0 then
      failFormatAt ("INVALID_OFFSET", "negative offset or length reading " ^ label, off)
    else if IntInf.> (IntInf.+ (off, IntInf.fromInt len), fileSize) then
      failFormatAt ("TRUNCATED_BBI",
                    "truncated BBI while reading " ^ label ^ " (" ^ Int.toString len ^ " bytes)",
                    off)
    else
      ByteSource.readExact (src, off, len)

  fun readCheckedInf (lim : BioLimits.limits, src : ByteSource.source, fileSize : IntInf.int,
                      off : IntInf.int, lenInf : IntInf.int, label : string) : Word8Vector.vector =
    let
      val () = checkRecordCap (lim, lenInf, label)
      val len = infToIntStrict (lenInf, label)
    in
      readChecked (src, fileSize, off, len, label)
    end

  fun extractCStr (v : Word8Vector.vector, off : int, maxLen : int) : string =
    let
      fun findEnd i =
        if i >= maxLen then maxLen
        else if Word8.toInt (Word8Vector.sub (v, off + i)) = 0 then i
        else findEnd (i + 1)
      val slen = findEnd 0
    in
      Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME slen)))
    end

  fun readAutoSql (lim : BioLimits.limits, src : ByteSource.source,
                   fileSize : IntInf.int, off : IntInf.int) : string option =
    if off = zeroInf then NONE
    else if IntInf.< (off, IntInf.fromInt 64) orelse IntInf.>= (off, fileSize) then
      failFormatAt ("INVALID_AUTOSQL_OFFSET", "autoSqlOffset out of file bounds", off)
    else
      let
        val maxCap =
          case #maxHeaderBytes lim of
            SOME m => m
          | NONE => maxVecInf
        val cb = CharBuf.new 256
        val chunkSz = 256
        fun loop (curOff : IntInf.int, totalRead : IntInf.int) : string option =
          if IntInf.>= (curOff, fileSize) then
            failFormatAt ("UNTERMINATED_AUTOSQL", "autoSql string missing NUL terminator", off)
          else
            let
              val rem = IntInf.- (fileSize, curOff)
              val take =
                if IntInf.< (rem, IntInf.fromInt chunkSz) then IntInf.toInt rem
                else chunkSz
              val bytes = ByteSource.readExact (src, curOff, take)
              fun scan i =
                if i >= take then
                  let val nextTotal = IntInf.+ (totalRead, IntInf.fromInt take) in
                    if IntInf.> (nextTotal, maxCap) then
                      failLimit ("AUTOSQL_LIMIT_EXCEEDED", "autoSql string exceeds maxHeaderBytes")
                    else
                      loop (IntInf.+ (curOff, IntInf.fromInt take), nextTotal)
                  end
                else
                  let val b = Word8Vector.sub (bytes, i) in
                    if b = (0wx00 : Word8.word) then
                      let val s = CharBuf.toString cb in
                        if s = "" then NONE else SOME s
                      end
                    else
                      let val nextTotal = IntInf.+ (totalRead, IntInf.fromInt (i + 1)) in
                        if IntInf.> (nextTotal, maxCap) then
                          failLimit ("AUTOSQL_LIMIT_EXCEEDED", "autoSql string exceeds maxHeaderBytes")
                        else
                          (CharBuf.pushChar (cb, Char.chr (Word8.toInt b));
                           scan (i + 1))
                      end
                  end
            in
              scan 0
            end
      in
        loop (off, zeroInf)
      end

  (* ---- B+-Tree Chromosome Dictionary Reader ---- *)

  fun readChromTree (lim : BioLimits.limits, src : ByteSource.source,
                     fileSize : IntInf.int, ord : Binary.order,
                     chromTreeOffset : IntInf.int) : chrom_info vector =
    if IntInf.< (chromTreeOffset, IntInf.fromInt 64)
       orelse IntInf.> (IntInf.+ (chromTreeOffset, IntInf.fromInt 32), fileSize) then
      failFormatAt ("INVALID_CHROM_TREE_OFFSET", "invalid chromTreeOffset in BBI header", chromTreeOffset)
    else
      let
        val hdr = readChecked (src, fileSize, chromTreeOffset, 32, "B+-tree header")
        val magic = Binary.getU32 ord (hdr, 0)
        val () =
          if magic <> bptMagic then
            failFormatAt ("BAD_BTREE_MAGIC", "invalid B+-tree magic (expected 0x78CA8C91)", chromTreeOffset)
          else ()
        val _ = Binary.getU32 ord (hdr, 4) (* blockSize *)
        val keySizeW = Binary.getU32 ord (hdr, 8)
        val valSizeW = Binary.getU32 ord (hdr, 12)
        val itemCount = Binary.getU64 ord (hdr, 16)
        val keySize = u32ToIntStrict (keySizeW, "B+-tree keySize")
        val valSize = u32ToIntStrict (valSizeW, "B+-tree valSize")
        val () =
          if keySize <= 0 then
            failFormatAt ("INVALID_BTREE_KEYSIZE", "B+-tree keySize must be positive", chromTreeOffset)
          else if valSize <> 8 then
            failFormatAt ("INVALID_BTREE_VALSIZE",
                          "B+-tree valSize must be 8, got " ^ Int.toString valSize,
                          chromTreeOffset)
          else ()
        val () = checkHeaderCap (lim, IntInf.fromInt keySize, "B+-tree keySize")
        val () =
          case #maxIndexBins lim of
            SOME m =>
              if IntInf.> (itemCount, IntInf.fromInt m) then
                failLimit ("CHROM_COUNT_LIMIT",
                           "B+-tree chromosome count exceeds maxIndexBins")
              else ()
          | NONE => ()
        val entrySize = IntInf.+ (IntInf.fromInt keySize, IntInf.fromInt 8)
        val () =
          if IntInf.> (IntInf.* (itemCount, entrySize), fileSize) then
            failFormatAt ("INVALID_BTREE_ITEM_COUNT",
                          "B+-tree itemCount exceeds file bounds",
                          chromTreeOffset)
          else ()
        val maxDepthOpt = #maxTreeDepth lim
        val maxItemsOpt = #maxIndexBins lim
        val visited = ref IntInfSet.empty
        val nodesSeen = ref 0
        val collectedRev = ref ([] : chrom_info list)
        val collectedCount = ref zeroInf

        fun visit (nodeOff : IntInf.int, depth : int) : unit =
          let
            val () =
              case maxDepthOpt of
                SOME md =>
                  if depth > md then
                    failLimit ("TREE_DEPTH_EXCEEDED",
                               "B+-tree depth (" ^ Int.toString depth ^
                               ") exceeds maxTreeDepth (" ^ Int.toString md ^ ")")
                  else ()
              | NONE => ()
            val () =
              if IntInfSet.member (!visited, nodeOff) then
                failFormatAt ("CYCLIC_BTREE", "cyclic node pointer detected in B+-tree", nodeOff)
              else
                visited := IntInfSet.add (!visited, nodeOff)
            val () = nodesSeen := !nodesSeen + 1
            val () =
              case maxItemsOpt of
                SOME mi =>
                  if !nodesSeen > mi then
                    failLimit ("BTREE_NODE_LIMIT", "B+-tree visited nodes exceed maxIndexBins")
                  else ()
              | NONE => ()
            val nodeHdr = readChecked (src, fileSize, nodeOff, 4, "B+-tree node header")
            val isLeaf = Binary.getU8 (nodeHdr, 0) <> 0
            val count = Binary.getU16 ord (nodeHdr, 2)
            val () =
              case maxItemsOpt of
                SOME mi =>
                  if count > mi then
                    failLimit ("BTREE_COUNT_LIMIT", "B+-tree node entry count exceeds maxIndexBins")
                  else if IntInf.> (IntInf.+ (!collectedCount, IntInf.fromInt count), IntInf.fromInt mi) andalso isLeaf then
                    failLimit ("CHROM_COUNT_LIMIT", "B+-tree leaf items exceed maxIndexBins")
                  else ()
              | NONE => ()
            val payloadBytesInf = IntInf.* (IntInf.fromInt count, entrySize)
            val () = checkHeaderCap (lim, payloadBytesInf, "B+-tree node payload")
            val payloadBytes = infToIntStrict (payloadBytesInf, "B+-tree node payload")
            val payload = readChecked (src, fileSize, IntInf.+ (nodeOff, IntInf.fromInt 4),
                                       payloadBytes, "B+-tree node entries")
            val stride = keySize + 8
          in
            if isLeaf then
              let
                fun step i =
                  if i >= count then ()
                  else
                    let
                      val base = i * stride
                      val name = extractCStr (payload, base, keySize)
                      val idW = Binary.getU32 ord (payload, base + keySize)
                      val szW = Binary.getU32 ord (payload, base + keySize + 4)
                      val () =
                        if name = "" then
                          failFormatAt ("EMPTY_CHROM_NAME", "empty chromosome name in B+-tree leaf", nodeOff)
                        else ()
                      val cid = u32ToIntStrict (idW, "chromId")
                      val csz = u32ToInt64 szW
                    in
                      collectedRev := {name = name, id = cid, size = csz} :: !collectedRev;
                      collectedCount := IntInf.+ (!collectedCount, IntInf.fromInt 1);
                      step (i + 1)
                    end
              in
                step 0
              end
            else
              let
                fun step i =
                  if i >= count then ()
                  else
                    let
                      val base = i * stride
                      val childOff = Binary.getU64 ord (payload, base + keySize)
                    in
                      visit (childOff, depth + 1);
                      step (i + 1)
                    end
              in
                step 0
              end
          end

        val rootOff = IntInf.+ (chromTreeOffset, IntInf.fromInt 32)
        val () = visit (rootOff, 0)
        val () =
          if !collectedCount <> itemCount then
            failFormatAt ("BTREE_COUNT_MISMATCH",
                          "B+-tree itemCount mismatch (header " ^ IntInf.toString itemCount ^
                          ", found " ^ IntInf.toString (!collectedCount) ^ ")",
                          chromTreeOffset)
          else ()
        fun cmpChrom (a : chrom_info, b : chrom_info) : order =
          case Int.compare (#id a, #id b) of
            EQUAL => String.compare (#name a, #name b)
          | ord => ord
      in
        VectorSort.sort cmpChrom (Vector.fromList (List.rev (!collectedRev)))
      end

  (* ---- R-Tree 2D Spatial Index Traversal ---- *)

  type rtree_leaf = {
    dataOffset : IntInf.int,
    dataSize : IntInf.int
  }

  fun boxOverlaps (qChrom : Word32.word, qStart : Int64.int, qStop : Int64.int,
                   sC : Word32.word, sB : Int64.int,
                   eC : Word32.word, eB : Int64.int) : bool =
    if qStart = qStop then
      let
        val afterStart =
          Word32.> (qChrom, sC) orelse (qChrom = sC andalso Int64.>= (qStart, sB))
        val beforeEnd =
          Word32.< (qChrom, eC) orelse (qChrom = eC andalso Int64.<= (qStart, eB))
      in
        afterStart andalso beforeEnd
      end
    else
      let
        val afterStart =
          Word32.> (qChrom, sC) orelse (qChrom = sC andalso Int64.> (qStop, sB))
        val beforeEnd =
          Word32.< (qChrom, eC) orelse (qChrom = eC andalso Int64.< (qStart, eB))
      in
        afterStart andalso beforeEnd
      end

  fun queryRTree (lim : BioLimits.limits, src : ByteSource.source,
                  fileSize : IntInf.int, ord : Binary.order,
                  indexOffset : IntInf.int,
                  qChromId : int, qStart : Int64.int, qStop : Int64.int) : rtree_leaf list =
    if IntInf.< (indexOffset, IntInf.fromInt 64)
       orelse IntInf.> (IntInf.+ (indexOffset, IntInf.fromInt 48), fileSize) then
      failFormatAt ("INVALID_RTREE_OFFSET", "invalid R-tree indexOffset", indexOffset)
    else
      let
        val hdr = readChecked (src, fileSize, indexOffset, 48, "R-tree header")
        val magic = Binary.getU32 ord (hdr, 0)
        val () =
          if magic <> rtreeMagic then
            failFormatAt ("BAD_RTREE_MAGIC", "invalid R-tree magic (expected 0x2468ACE0)", indexOffset)
          else ()
        val itemCount = Binary.getU64 ord (hdr, 8)
      in
        if itemCount = zeroInf then []
        else
          let
            val qChromW = intToU32Word (qChromId, "query chromId")
            val maxDepthOpt = #maxTreeDepth lim
            val maxBinsOpt = #maxIndexBins lim
            val visited = ref IntInfSet.empty
            val nodesSeen = ref 0
            val leavesRev = ref ([] : rtree_leaf list)

            fun visit (nodeOff : IntInf.int, depth : int) : unit =
              let
                val () =
                  case maxDepthOpt of
                    SOME md =>
                      if depth > md then
                        failLimit ("RTREE_DEPTH_EXCEEDED",
                                   "R-tree depth (" ^ Int.toString depth ^
                                   ") exceeds maxTreeDepth (" ^ Int.toString md ^ ")")
                      else ()
                  | NONE => ()
                val () =
                  if IntInfSet.member (!visited, nodeOff) then
                    failFormatAt ("CYCLIC_RTREE", "cyclic node pointer detected in R-tree", nodeOff)
                  else
                    visited := IntInfSet.add (!visited, nodeOff)
                val () = nodesSeen := !nodesSeen + 1
                val () =
                  case maxBinsOpt of
                    SOME mb =>
                      if !nodesSeen > mb then
                        failLimit ("RTREE_NODE_LIMIT", "R-tree visited nodes exceed maxIndexBins")
                      else ()
                  | NONE => ()
                val nodeHdr = readChecked (src, fileSize, nodeOff, 4, "R-tree node header")
                val isLeaf = Binary.getU8 (nodeHdr, 0) <> 0
                val count = Binary.getU16 ord (nodeHdr, 2)
                val () =
                  case maxBinsOpt of
                    SOME mb =>
                      if count > mb then
                        failLimit ("RTREE_COUNT_LIMIT", "R-tree node entry count exceeds maxIndexBins")
                      else ()
                  | NONE => ()
                val entryBytes = if isLeaf then 32 else 24
                val payloadInf = IntInf.* (IntInf.fromInt count, IntInf.fromInt entryBytes)
                val payload = readCheckedInf (lim, src, fileSize, IntInf.+ (nodeOff, IntInf.fromInt 4),
                                              payloadInf, "R-tree node entries")
              in
                if isLeaf then
                  let
                    fun step i =
                      if i >= count then ()
                      else
                        let
                          val base = i * 32
                          val sC = Binary.getU32 ord (payload, base)
                          val sB = u32ToInt64 (Binary.getU32 ord (payload, base + 4))
                          val eC = Binary.getU32 ord (payload, base + 8)
                          val eB = u32ToInt64 (Binary.getU32 ord (payload, base + 12))
                        in
                          if boxOverlaps (qChromW, qStart, qStop, sC, sB, eC, eB) then
                            let
                              val dataOff = Binary.getU64 ord (payload, base + 16)
                              val dataSz = Binary.getU64 ord (payload, base + 24)
                            in
                              checkRecordCap (lim, dataSz, "R-tree leaf dataSize");
                              leavesRev := {dataOffset = dataOff, dataSize = dataSz} :: !leavesRev
                            end
                          else ();
                          step (i + 1)
                        end
                  in
                    step 0
                  end
                else
                  let
                    fun step i =
                      if i >= count then ()
                      else
                        let
                          val base = i * 24
                          val sC = Binary.getU32 ord (payload, base)
                          val sB = u32ToInt64 (Binary.getU32 ord (payload, base + 4))
                          val eC = Binary.getU32 ord (payload, base + 8)
                          val eB = u32ToInt64 (Binary.getU32 ord (payload, base + 12))
                        in
                          if boxOverlaps (qChromW, qStart, qStop, sC, sB, eC, eB) then
                            let val childOff = Binary.getU64 ord (payload, base + 16) in
                              visit (childOff, depth + 1)
                            end
                          else ();
                          step (i + 1)
                        end
                  in
                    step 0
                  end
              end

            val rootOff = IntInf.+ (indexOffset, IntInf.fromInt 48)
            val () = visit (rootOff, 0)
            val leaves = VectorSort.sort
              (fn (a : rtree_leaf, b : rtree_leaf) => IntInf.compare (#dataOffset a, #dataOffset b))
              (Vector.fromList (!leavesRev))
          in
            Vector.foldr (op ::) [] leaves
          end
      end

  (* ---- Block Reading & Decompression ---- *)

  fun readDataBlock (r : reader, leaf : rtree_leaf) : Word8Vector.vector =
    let
      val raw = readCheckedInf (#limits r, #source r, #fileSize r,
                                #dataOffset leaf, #dataSize leaf, "BBI data block")
    in
      if #uncompressBufSize r = zeroInf then raw
      else
        let
          val out = Zlib.decompressWith (#maxRecordBytes (#limits r)) raw
          val () = checkRecordCap (#limits r, IntInf.fromInt (Word8Vector.length out), "decompressed BBI block")
        in
          out
        end
    end

  (* ---- Public Reader API ---- *)

  fun openReader (lim : BioLimits.limits) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate lim
      val fileSize = ByteSource.size src
      val () =
        if IntInf.< (fileSize, IntInf.fromInt 64) then
          failFormat ("TRUNCATED_BBI_HEADER", "BBI file shorter than 64-byte common header")
        else ()
      val hdr = ByteSource.readExact (src, zeroInf, 64)
      val magicLE = Binary.getU32LE (hdr, 0)
      val magicBE = Binary.getU32BE (hdr, 0)
      val (kind, ord) =
        if magicLE = bigWigMagic then (BigWig, Binary.LittleEndian)
        else if magicBE = bigWigMagic then (BigWig, Binary.BigEndian)
        else if magicLE = bigBedMagic then (BigBed, Binary.LittleEndian)
        else if magicBE = bigBedMagic then (BigBed, Binary.BigEndian)
        else failFormat ("BAD_BBI_MAGIC", "unrecognized BigWig/BigBed magic number")
      val version = Binary.getU16 ord (hdr, 4)
      val () =
        if version < 1 orelse version > 4 then
          failKind (BioError.Unsupported, "UNSUPPORTED_BBI_VERSION",
                    "unsupported BBI version: " ^ Int.toString version, SOME (IntInf.fromInt 4))
        else ()
      val zoomCount = Binary.getU16 ord (hdr, 6)
      val () =
        case #maxBigWigZoomLevels lim of
          SOME maxZooms =>
            if zoomCount > maxZooms then
              failLimit ("BIGWIG_ZOOM_LIMIT",
                         "BBI zoomLevels (" ^ Int.toString zoomCount ^
                         ") exceeds maxBigWigZoomLevels (" ^ Int.toString maxZooms ^ ")")
            else ()
        | NONE => ()
      val chromTreeOffset = Binary.getU64 ord (hdr, 8)
      val fullDataOffset = Binary.getU64 ord (hdr, 16)
      val fullIndexOffset = Binary.getU64 ord (hdr, 24)
      val fieldCount = Binary.getU16 ord (hdr, 32)
      val definedFieldCount = Binary.getU16 ord (hdr, 34)
      val autoSqlOffset = Binary.getU64 ord (hdr, 36)
      val totalSummaryOffset = Binary.getU64 ord (hdr, 44)
      val uncompressBufSize = u32ToInf (Binary.getU32 ord (hdr, 52))
      val () =
        if IntInf.> (uncompressBufSize, zeroInf) then
          checkRecordCap (lim, uncompressBufSize, "BBI uncompressBufSize")
        else ()

      val zoomBytes = zoomCount * 24
      val zoomBuf =
        if zoomCount = 0 then Word8Vector.fromList []
        else readChecked (src, fileSize, IntInf.fromInt 64, zoomBytes, "zoom headers")
      val zoomLevels =
        Vector.tabulate (zoomCount, fn i =>
          let
            val off = i * 24
            val redW = Binary.getU32 ord (zoomBuf, off)
            val red = u32ToIntStrict (redW, "zoom reductionLevel")
            val dOff = Binary.getU64 ord (zoomBuf, off + 8)
            val iOff = Binary.getU64 ord (zoomBuf, off + 16)
          in
            {reductionLevel = red, dataOffset = dOff, indexOffset = iOff}
          end)

      val autoSql = readAutoSql (lim, src, fileSize, autoSqlOffset)

      val totalSummary =
        if totalSummaryOffset = zeroInf then
          {basesCovered = zero64, minVal = 0.0, maxVal = 0.0, sumData = 0.0, sumSquares = 0.0}
        else
          let
            val tsBuf = readChecked (src, fileSize, totalSummaryOffset, 40, "totalSummary")
            val basesCov = infToInt64Strict (Binary.getU64 ord (tsBuf, 0), "totalSummary.basesCovered")
            val minV = BinaryFloat.getF64 ord (tsBuf, 8)
            val maxV = BinaryFloat.getF64 ord (tsBuf, 16)
            val sumD = BinaryFloat.getF64 ord (tsBuf, 24)
            val sumSq = BinaryFloat.getF64 ord (tsBuf, 32)
          in
            {basesCovered = basesCov, minVal = minV, maxVal = maxV, sumData = sumD, sumSquares = sumSq}
          end

      val chroms = readChromTree (lim, src, fileSize, ord, chromTreeOffset)
      (* Validate full R-tree header and root node header *)
      val () =
        if IntInf.< (fullIndexOffset, IntInf.fromInt 64)
           orelse IntInf.> (IntInf.+ (fullIndexOffset, IntInf.fromInt 48), fileSize) then
          failFormatAt ("INVALID_RTREE_OFFSET", "invalid fullIndexOffset in BBI header", fullIndexOffset)
        else
          let
            val rtHdr = readChecked (src, fileSize, fullIndexOffset, 48, "R-tree header")
            val rtMagic = Binary.getU32 ord (rtHdr, 0)
            val () =
              if rtMagic <> rtreeMagic then
                failFormatAt ("BAD_RTREE_MAGIC", "invalid R-tree magic (expected 0x2468ACE0)", fullIndexOffset)
              else ()
            val rtCount = Binary.getU64 ord (rtHdr, 8)
            val rootOff = IntInf.+ (fullIndexOffset, IntInf.fromInt 48)
          in
            if rtCount > zeroInf then
              ignore (readChecked (src, fileSize, rootOff, 4, "R-tree root node header"))
            else ()
          end
      val chromByName =
        Vector.foldl (fn (ci : chrom_info, m) => StringMap.insert (m, #name ci, ci))
                     StringMap.empty chroms
      val chromById =
        Vector.foldl (fn (ci : chrom_info, m) => IntMap.insert (m, #id ci, ci))
                     IntMap.empty chroms

      val headerVal : header = {
        kind = kind,
        version = version,
        chroms = chroms,
        zoomLevels = zoomLevels,
        definedFieldCount = definedFieldCount,
        fieldCount = fieldCount,
        autoSql = autoSql,
        totalSummary = totalSummary
      }
    in
      {limits = lim,
       source = src,
       fileSize = fileSize,
       order = ord,
       header = headerVal,
       fullDataOffset = fullDataOffset,
       fullIndexOffset = fullIndexOffset,
       uncompressBufSize = uncompressBufSize,
       chromByName = chromByName,
       chromById = chromById,
       closed = ref false}
    end
    handle exn => wrapExn exn

  fun headerOf (r : reader) : header = #header r

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       ByteSource.close (#source r))
      handle exn => wrapExn exn

  fun ensureOpen (r : reader) : unit =
    if !(#closed r) then
      failKind (BioError.Io, "READER_CLOSED", "BigWig/BigBed reader is closed", NONE)
    else ()

  fun decodeWigBlock (r : reader, targetChromId : int, targetChrom : string,
                      qStart : Int64.int, qStop : Int64.int,
                      block : Word8Vector.vector,
                      emit : wig_interval -> unit) : unit =
    let
      val ord = #order r
      val blen = Word8Vector.length block
      fun loop pos =
        if pos >= blen then ()
        else if pos + 24 > blen then
          failFormat ("TRUNCATED_WIG_SECTION", "truncated BigWig section header in data block")
        else
          let
            val cid = u32ToIntStrict (Binary.getU32 ord (block, pos), "section chromId")
            val secStart = u32ToInt64 (Binary.getU32 ord (block, pos + 4))
            val _ = u32ToInt64 (Binary.getU32 ord (block, pos + 8)) (* chromEnd *)
            val itemStep = u32ToInt64 (Binary.getU32 ord (block, pos + 12))
            val itemSpan = u32ToInt64 (Binary.getU32 ord (block, pos + 16))
            val secType = Binary.getU8 (block, pos + 20)
            val itemCount = Binary.getU16 ord (block, pos + 22)
            val itemBytes =
              case secType of
                1 => 12
              | 2 => 8
              | 3 => 4
              | _ => failFormat ("INVALID_WIG_SECTION_TYPE",
                                 "unknown BigWig section type: " ^ Int.toString secType)
            val dataOff = pos + 24
            val nextPos = dataOff + itemCount * itemBytes
            val () =
              if nextPos > blen then
                failFormat ("TRUNCATED_WIG_ITEMS", "BigWig section items exceed data block length")
              else ()
          in
            if cid = targetChromId then
              let
                fun emitIfOverlaps (s : Int64.int, e : Int64.int, v : real) : unit =
                  let
                    val sp = BioCoord.fromZeroHalfOpen {start = s, stop = e}
                  in
                    if BioCoord.spanOverlaps (sp, BioCoord.fromZeroHalfOpen {start = qStart, stop = qStop}) then
                      emit {
                        region = BioCoord.makeRegion {
                          chrom = targetChrom,
                          span = sp,
                          strand = BioCoord.Unstranded
                        },
                        value = v
                      }
                    else ()
                  end
                fun scan i =
                  if i >= itemCount then ()
                  else
                    let val off = dataOff + i * itemBytes in
                      case secType of
                        1 =>
                          let
                            val s = u32ToInt64 (Binary.getU32 ord (block, off))
                            val e = u32ToInt64 (Binary.getU32 ord (block, off + 4))
                            val v = BinaryFloat.getF32 ord (block, off + 8)
                          in
                            emitIfOverlaps (s, e, v);
                            scan (i + 1)
                          end
                      | 2 =>
                          let
                            val s = u32ToInt64 (Binary.getU32 ord (block, off))
                            val e = Int64.+ (s, itemSpan)
                            val v = BinaryFloat.getF32 ord (block, off + 4)
                          in
                            emitIfOverlaps (s, e, v);
                            scan (i + 1)
                          end
                      | _ =>
                          let
                            val s = Int64.+ (secStart, Int64.* (Int64.fromInt i, itemStep))
                            val e = Int64.+ (s, itemSpan)
                            val v = BinaryFloat.getF32 ord (block, off)
                          in
                            emitIfOverlaps (s, e, v);
                            scan (i + 1)
                          end
                    end
              in
                scan 0
              end
            else ();
            loop nextPos
          end
    in
      loop 0
    end

  fun queryWig (r : reader, region : BioCoord.region) : wig_interval list =
    let
      val () = ensureOpen r
      val () =
        case #kind (#header r) of
          BigWig => ()
        | BigBed => failFormat ("NOT_A_BIGWIG", "queryWig called on a BigBed file")
      val chrom = BioCoord.regionChrom region
      val {start = qStart, stop = qStop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan region)
    in
      case StringMap.find (#chromByName r, chrom) of
        NONE => []
      | SOME ci =>
          let
            val leaves = queryRTree (#limits r, #source r, #fileSize r, #order r,
                                     #fullIndexOffset r, #id ci, qStart, qStop)
            val hitsRev = ref ([] : wig_interval list)
            fun emit iv = hitsRev := iv :: !hitsRev
            fun processLeaf leaf =
              let val block = readDataBlock (r, leaf) in
                decodeWigBlock (r, #id ci, chrom, qStart, qStop, block, emit)
              end
            val () = List.app processLeaf leaves
            val sorted = VectorSort.sort
              (fn (a : wig_interval, b : wig_interval) => BioCoord.compareRegion (#region a, #region b))
              (Vector.fromList (!hitsRev))
          in
            Vector.foldr (op ::) [] sorted
          end
    end
    handle exn => wrapExn exn

  fun queryBigBed (r : reader, region : BioCoord.region) : bigbed_record list =
    let
      val () = ensureOpen r
      val () =
        case #kind (#header r) of
          BigBed => ()
        | BigWig => failFormat ("NOT_A_BIGBED", "queryBigBed called on a BigWig file")
      val chrom = BioCoord.regionChrom region
      val {start = qStart, stop = qStop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan region)
      val qSpan = BioCoord.fromZeroHalfOpen {start = qStart, stop = qStop}
    in
      case StringMap.find (#chromByName r, chrom) of
        NONE => []
      | SOME ci =>
          let
            val ord = #order r
            val targetId = #id ci
            val leaves = queryRTree (#limits r, #source r, #fileSize r, ord,
                                     #fullIndexOffset r, targetId, qStart, qStop)
            val hitsRev = ref ([] : bigbed_record list)
            fun decodeBlock block =
              let
                val blen = Word8Vector.length block
                fun findZero pos =
                  if pos >= blen then
                    failFormat ("UNTERMINATED_BIGBED_REST", "BigBed record missing NUL terminator")
                  else if Word8Vector.sub (block, pos) = (0wx00 : Word8.word) then pos
                  else findZero (pos + 1)
                fun loop pos =
                  if pos >= blen then ()
                  else if pos + 13 > blen then
                    failFormat ("TRUNCATED_BIGBED_RECORD", "truncated BigBed record in data block")
                  else
                    let
                      val cid = u32ToIntStrict (Binary.getU32 ord (block, pos), "BigBed chromId")
                      val s = u32ToInt64 (Binary.getU32 ord (block, pos + 4))
                      val e = u32ToInt64 (Binary.getU32 ord (block, pos + 8))
                      val nulPos = findZero (pos + 12)
                    in
                      if cid = targetId then
                        let
                          val sp = BioCoord.fromZeroHalfOpen {start = s, stop = e}
                        in
                          if BioCoord.spanOverlaps (sp, qSpan) then
                            let
                              val rest =
                                Byte.bytesToString
                                  (Word8VectorSlice.vector
                                     (Word8VectorSlice.slice (block, pos + 12, SOME (nulPos - (pos + 12)))))
                              val reg = BioCoord.makeRegion {
                                chrom = chrom,
                                span = sp,
                                strand = BioCoord.Unstranded
                              }
                            in
                              hitsRev := {region = reg, rest = rest} :: !hitsRev
                            end
                          else ()
                        end
                      else ();
                      loop (nulPos + 1)
                    end
              in
                loop 0
              end
            val () = List.app (fn leaf => decodeBlock (readDataBlock (r, leaf))) leaves
            val sorted = VectorSort.sort
              (fn (a : bigbed_record, b : bigbed_record) => BioCoord.compareRegion (#region a, #region b))
              (Vector.fromList (!hitsRev))
          in
            Vector.foldr (op ::) [] sorted
          end
    end
    handle exn => wrapExn exn

  (* ---- Zoom-Aware Bin Summarization ---- *)

  fun queryWigBins {region : BioCoord.region, bins : int} (r : reader) : summary vector =
    let
      val () = ensureOpen r
      val () =
        case #kind (#header r) of
          BigWig => ()
        | BigBed => failFormat ("NOT_A_BIGWIG", "queryWigBins called on a BigBed file")
      val () =
        if bins <= 0 then
          failArg ("INVALID_BIN_COUNT", "queryWigBins bins must be > 0, got " ^ Int.toString bins)
        else ()
      val () =
        case #maxIndexBins (#limits r) of
          SOME mb =>
            if bins > mb then
              failLimit ("BIN_COUNT_LIMIT", "queryWigBins bins exceeds maxIndexBins")
            else ()
        | NONE => ()
      val chrom = BioCoord.regionChrom region
      val {start = qStart, stop = qStop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan region)
      val regLen = Int64.- (qStop, qStart)
      val regLenInf = Int64.toLarge regLen
      val binsInf = IntInf.fromInt bins

      fun binBound (i : int) : Int64.int =
        Int64.+ (qStart,
                 Int64.fromLarge (IntInf.div (IntInf.* (IntInf.fromInt i, regLenInf), binsInf)))

      val binStarts = Array.tabulate (bins, binBound)
      val binStops = Array.tabulate (bins, fn i => binBound (i + 1))

      fun emptySummary (i : int) : summary =
        let
          val reg = BioCoord.makeRegion {
            chrom = chrom,
            span = BioCoord.fromZeroHalfOpen {start = Array.sub (binStarts, i),
                                              stop = Array.sub (binStops, i)},
            strand = BioCoord.Unstranded
          }
        in
          {region = reg,
           validCount = zero64,
           minVal = 0.0,
           maxVal = 0.0,
           sumData = 0.0,
           sumSquares = 0.0,
           mean = 0.0}
        end
    in
      if regLen = zero64 then
        Vector.tabulate (bins, emptySummary)
      else
        case StringMap.find (#chromByName r, chrom) of
          NONE => Vector.tabulate (bins, emptySummary)
        | SOME ci =>
            let
              val hasDataArr = Array.array (bins, false)
              val validArr = Array.array (bins, zero64)
              val minArr = Array.array (bins, 0.0)
              val maxArr = Array.array (bins, 0.0)
              val sumArr = Array.array (bins, 0.0)
              val sumSqArr = Array.array (bins, 0.0)

              fun firstOverlappingBin (pos : Int64.int) : int =
                let
                  val relInf = Int64.toLarge (Int64.- (pos, qStart))
                  val estInf = IntInf.div (IntInf.* (relInf, binsInf), regLenInf)
                  val est =
                    if IntInf.< (estInf, zeroInf) then 0
                    else if IntInf.>= (estInf, binsInf) then bins - 1
                    else IntInf.toInt estInf
                  fun stepDown idx =
                    if idx > 0 andalso Int64.> (Array.sub (binStops, idx - 1), pos) then
                      stepDown (idx - 1)
                    else idx
                  fun stepUp idx =
                    if idx < bins andalso Int64.<= (Array.sub (binStops, idx), pos) then
                      stepUp (idx + 1)
                    else idx
                in
                  stepUp (stepDown est)
                end

              fun addSpanStats (iStart : Int64.int, iStop : Int64.int,
                                cntFn : Int64.int -> Int64.int,
                                sumFn : Int64.int -> real,
                                sumSqFn : Int64.int -> real,
                                mn : real, mx : real) : unit =
                let
                  val s0 = Int64.max (iStart, qStart)
                  val e0 = Int64.min (iStop, qStop)
                in
                  if Int64.< (s0, e0) then
                    let
                      val i0 = firstOverlappingBin s0
                      fun walk i =
                        if i >= bins then ()
                        else
                          let
                            val bs = Array.sub (binStarts, i)
                            val be = Array.sub (binStops, i)
                          in
                            if Int64.>= (bs, e0) then ()
                            else
                              let
                                val ovS = Int64.max (s0, bs)
                                val ovE = Int64.min (e0, be)
                                val ovLen = Int64.- (ovE, ovS)
                              in
                                if Int64.> (ovLen, zero64) then
                                  let
                                    val cAdd = cntFn ovLen
                                    val sAdd = sumFn ovLen
                                    val sqAdd = sumSqFn ovLen
                                  in
                                    if Int64.> (cAdd, zero64) then
                                      (if Array.sub (hasDataArr, i) then
                                         (Array.update (minArr, i, Real.min (Array.sub (minArr, i), mn));
                                          Array.update (maxArr, i, Real.max (Array.sub (maxArr, i), mx)))
                                       else
                                         (Array.update (hasDataArr, i, true);
                                          Array.update (minArr, i, mn);
                                          Array.update (maxArr, i, mx));
                                       Array.update (validArr, i, Int64.+ (Array.sub (validArr, i), cAdd));
                                       Array.update (sumArr, i, Array.sub (sumArr, i) + sAdd);
                                       Array.update (sumSqArr, i, Array.sub (sumSqArr, i) + sqAdd))
                                    else ()
                                  end
                                else ();
                                walk (i + 1)
                              end
                          end
                    in
                      walk i0
                    end
                  else ()
                end

              val binWidthInf = IntInf.div (regLenInf, binsInf)
              val bestZoomOpt =
                Vector.foldl
                  (fn (z : zoom_level, best : zoom_level option) =>
                     if #reductionLevel z > 0 andalso IntInf.<= (IntInf.fromInt (#reductionLevel z), binWidthInf) then
                       case best of
                         NONE => SOME z
                       | SOME b => if #reductionLevel z > #reductionLevel b then SOME z else best
                     else best)
                  NONE
                  (#zoomLevels (#header r))

              val () =
                case bestZoomOpt of
                  SOME z =>
                    let
                      val ord = #order r
                      val targetId = #id ci
                      val leaves = queryRTree (#limits r, #source r, #fileSize r, ord,
                                               #indexOffset z, targetId, qStart, qStop)
                      fun processZoomBlock block =
                        let
                          val blen = Word8Vector.length block
                          val () =
                            if blen mod 32 <> 0 then
                              failFormat ("INVALID_ZOOM_BLOCK", "zoom block size is not a multiple of 32 bytes")
                            else ()
                          fun loop pos =
                            if pos >= blen then ()
                            else
                              let
                                val cid = u32ToIntStrict (Binary.getU32 ord (block, pos), "zoom chromId")
                              in
                                if cid = targetId then
                                  let
                                    val zs = u32ToInt64 (Binary.getU32 ord (block, pos + 4))
                                    val ze = u32ToInt64 (Binary.getU32 ord (block, pos + 8))
                                    val zValid = u32ToInt64 (Binary.getU32 ord (block, pos + 12))
                                    val zMin = BinaryFloat.getF32 ord (block, pos + 16)
                                    val zMax = BinaryFloat.getF32 ord (block, pos + 20)
                                    val zSum = BinaryFloat.getF32 ord (block, pos + 24)
                                    val zSumSq = BinaryFloat.getF32 ord (block, pos + 28)
                                    val zLen = Int64.- (ze, zs)
                                  in
                                    if Int64.> (zLen, zero64) andalso Int64.> (zValid, zero64) then
                                      let
                                        val zLenR = int64ToReal zLen
                                        val zValR = int64ToReal zValid
                                      in
                                        addSpanStats (
                                          zs, ze,
                                          fn ov =>
                                            if ov = zLen then zValid
                                            else if zValid = zLen then ov
                                            else
                                              let
                                                val est = Int64.fromLarge
                                                  (Real.toLargeInt IEEEReal.TO_NEAREST
                                                     ((int64ToReal ov / zLenR) * zValR))
                                              in
                                                Int64.max (Int64.fromInt 1, Int64.min (zValid, est))
                                              end,
                                          fn ov => if ov = zLen then zSum else zSum * (int64ToReal ov / zLenR),
                                          fn ov => if ov = zLen then zSumSq else zSumSq * (int64ToReal ov / zLenR),
                                          zMin, zMax)
                                      end
                                    else ()
                                  end
                                else ();
                                loop (pos + 32)
                              end
                        in
                          loop 0
                        end
                    in
                      List.app (fn leaf => processZoomBlock (readDataBlock (r, leaf))) leaves
                    end
                | NONE =>
                    let
                      val leaves = queryRTree (#limits r, #source r, #fileSize r, #order r,
                                               #fullIndexOffset r, #id ci, qStart, qStop)
                      fun addInterval ({region = ireg, value = v} : wig_interval) : unit =
                        let
                          val {start = s, stop = e} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan ireg)
                        in
                          addSpanStats (
                            s, e,
                            fn ov => ov,
                            fn ov => int64ToReal ov * v,
                            fn ov => int64ToReal ov * v * v,
                            v, v)
                        end
                    in
                      List.app (fn leaf =>
                        decodeWigBlock (r, #id ci, chrom, qStart, qStop,
                                        readDataBlock (r, leaf), addInterval))
                        leaves
                    end
            in
              Vector.tabulate (bins, fn i =>
                let
                  val reg = BioCoord.makeRegion {
                    chrom = chrom,
                    span = BioCoord.fromZeroHalfOpen {start = Array.sub (binStarts, i),
                                                      stop = Array.sub (binStops, i)},
                    strand = BioCoord.Unstranded
                  }
                  val vc = Array.sub (validArr, i)
                in
                  if Array.sub (hasDataArr, i) andalso Int64.> (vc, zero64) then
                    let val sd = Array.sub (sumArr, i) in
                      {region = reg,
                       validCount = vc,
                       minVal = Array.sub (minArr, i),
                       maxVal = Array.sub (maxArr, i),
                       sumData = sd,
                       sumSquares = Array.sub (sumSqArr, i),
                       mean = sd / int64ToReal vc}
                    end
                  else
                    {region = reg,
                     validCount = zero64,
                     minVal = 0.0,
                     maxVal = 0.0,
                     sumData = 0.0,
                     sumSquares = 0.0,
                     mean = 0.0}
                end)
            end
    end
    handle exn => wrapExn exn

  (* ---- Writer Implementation ---- *)

  fun defaultWriteConfig (chromSizes : BioInterval.genome_sizes) : write_config = {
    chromSizes = chromSizes,
    blockSize = 256,
    itemsPerSlot = 1024,
    zoomLevels = [],
    compress = true,
    autoSql = NONE
  }

  type leaf_block_info = {
    startChromIx : Word32.word,
    startBase : Word32.word,
    endChromIx : Word32.word,
    endBase : Word32.word,
    dataOffset : IntInf.int,
    dataSize : IntInf.int
  }

  datatype rtree_node =
      RLeaf of leaf_block_info vector
    | RInternal of {
        startChromIx : Word32.word,
        startBase : Word32.word,
        endChromIx : Word32.word,
        endBase : Word32.word,
        children : rtree_node vector
      }

  datatype bpt_node =
      BptLeaf of chrom_info vector
    | BptInternal of {
        minKey : string,
        children : bpt_node vector
      }

  fun validateSeekable (sink : ByteSink.sink) : unit =
    if not (ByteSink.isSeekable sink) then
      failKind (BioError.Unsupported, "NON_SEEKABLE_SINK",
                "BigWig/BigBed writer requires a seekable ByteSink", NONE)
    else ()

  fun containsNul (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then false
        else String.sub (s, i) = #"\000" orelse go (i + 1)
    in
      go 0
    end

  fun validateConfigAndChroms (cfg : write_config)
      : chrom_info vector * chrom_info StringMap.map * Int64.int =
    let
      val () =
        if #blockSize cfg < 2 orelse #blockSize cfg > 65535 then
          failArg ("INVALID_BLOCK_SIZE", "BigWig/BigBed blockSize must be in 2..65535")
        else if #itemsPerSlot cfg <= 0 orelse #itemsPerSlot cfg > 65535 then
          failArg ("INVALID_ITEMS_PER_SLOT", "BigWig/BigBed itemsPerSlot must be in 1..65535")
        else ()
      val () =
        List.app (fn z =>
          if z <= 0 then
            failArg ("INVALID_ZOOM_LEVEL", "zoomLevels reduction factor must be > 0")
          else ())
          (#zoomLevels cfg)
      val seenRef = ref StringSet.empty
      val pairs =
        List.map (fn (name, sz) =>
          if name = "" orelse containsNul name then
            failArg ("EMPTY_CHROM_NAME", "chromSizes contains empty or NUL-bearing chromosome name")
          else if Int64.<= (sz, zero64) then
            failArg ("INVALID_CHROM_SIZE",
                     "chromosome '" ^ name ^ "' size must be > 0, got " ^ Int64.toString sz)
          else if IntInf.> (Int64.toLarge sz, maxU32Inf) then
            failCoord ("CHROM_SIZE_TOO_LARGE",
                       "chromosome '" ^ name ^ "' size exceeds BBI 32-bit limit")
          else if StringSet.member (!seenRef, name) then
            failArg ("DUPLICATE_CHROM", "duplicate chromosome '" ^ name ^ "' in chromSizes")
          else
            (seenRef := StringSet.add (!seenRef, name); (name, sz)))
          (#chromSizes cfg)
      val sortedPairs = VectorSort.sort
        (fn ((a, _), (b, _)) => String.compare (a, b))
        (Vector.fromList pairs)
      val chromVec = Vector.mapi (fn (idx, (name, sz)) => {name = name, id = idx, size = sz}) sortedPairs
      val chromMap = Vector.foldl (fn (ci : chrom_info, m) => StringMap.insert (m, #name ci, ci))
                                  StringMap.empty chromVec
      val maxSz = Vector.foldl (fn (ci : chrom_info, mx) => Int64.max (#size ci, mx)) zero64 chromVec
    in
      (chromVec, chromMap, maxSz)
    end

  fun bptMinKey (BptLeaf v) = #name (Vector.sub (v, 0))
    | bptMinKey (BptInternal {minKey, ...}) = minKey

  fun chunkVector (v : 'a vector, maxChunk : int) : 'a vector list =
    let
      val n = Vector.length v
      fun loop (off : int, acc : 'a vector list) =
        if off >= n then List.rev acc
        else
          let
            val take = Int.min (maxChunk, n - off)
            val sub = Vector.tabulate (take, fn i => Vector.sub (v, off + i))
          in
            loop (off + take, sub :: acc)
          end
    in
      if n = 0 then [] else loop (0, [])
    end

  fun writeFixedKey (buf : ByteBuf.t, key : string, keySize : int) : unit =
    let
      val n = Int.min (String.size key, keySize)
    in
      ByteBuf.pushString (buf, String.substring (key, 0, n));
      if keySize > n then ByteBuf.pushZeros (buf, keySize - n) else ()
    end

  fun writeBPlusTree (sink : ByteSink.sink, chroms : chrom_info vector, blockSize : int) : IntInf.int =
    let
      val bptOffset = ByteSink.position sink
      val itemCount = Vector.length chroms
      val keySize = Vector.foldl (fn (ci : chrom_info, mx) => Int.max (String.size (#name ci), mx)) 1 chroms
      val bptBlock = Int.max (2, blockSize)
      val hdr = ByteBuf.new 32
      val () = (
        ByteBuf.pushU32LE (hdr, bptMagic);
        ByteBuf.pushU32LE (hdr, intToU32Word (bptBlock, "bpt blockSize"));
        ByteBuf.pushU32LE (hdr, intToU32Word (keySize, "bpt keySize"));
        ByteBuf.pushU32LE (hdr, 0w8 : Word32.word);
        ByteBuf.pushU64LE (hdr, IntInf.fromInt itemCount);
        ByteBuf.pushU64LE (hdr, zeroInf)
      )
      val () = ByteSink.writeBytes (sink, ByteBuf.toVector hdr)
    in
      if itemCount = 0 then
        let
          val emptyLeaf = ByteBuf.new 4
        in
          ByteBuf.pushIntByte (emptyLeaf, 1);
          ByteBuf.pushIntByte (emptyLeaf, 0);
          ByteBuf.pushU16LE (emptyLeaf, 0);
          ByteSink.writeBytes (sink, ByteBuf.toVector emptyLeaf);
          bptOffset
        end
      else
        let
          val leafNodes = List.map BptLeaf (chunkVector (chroms, bptBlock))
          fun buildLevels (nodes : bpt_node list) : bpt_node =
            case nodes of
              [single] => single
            | _ =>
                let
                  val groups = chunkVector (Vector.fromList nodes, bptBlock)
                  val parents = List.map (fn ch =>
                    BptInternal {minKey = bptMinKey (Vector.sub (ch, 0)), children = ch}) groups
                in
                  buildLevels parents
                end
          val root = buildLevels leafNodes
          fun nodeByteSize (BptLeaf v) = IntInf.fromInt (4 + Vector.length v * (keySize + 8))
            | nodeByteSize (BptInternal {children, ...}) = IntInf.fromInt (4 + Vector.length children * (keySize + 8))

          (* Assign offsets in level-order BFS *)
          val startOff = IntInf.+ (bptOffset, IntInf.fromInt 32)
          fun bfs (q : bpt_node Queue.t, curOff : IntInf.int,
                   accRev : (bpt_node * IntInf.int) list) : (bpt_node * IntInf.int) list =
            case Queue.dequeue q of
              NONE => List.rev accRev
            | SOME (node, q1) =>
                let
                  val q2 =
                    case node of
                      BptLeaf _ => q1
                    | BptInternal {children, ...} =>
                        Vector.foldl (fn (c, qq) => Queue.enqueue (qq, c)) q1 children
                  val nextOff = IntInf.+ (curOff, nodeByteSize node)
                in
                  bfs (q2, nextOff, (node, curOff) :: accRev)
                end
          val ordered = bfs (Queue.enqueue (Queue.empty, root), startOff, [])

          (* Build a sequential child-offset cursor since BFS visits children in order *)
          val offsetVec = Vector.fromList (List.map #2 ordered)
          val childCursor = ref 1
          fun nextChildOffset () =
            let val idx = !childCursor in
              childCursor := idx + 1;
              Vector.sub (offsetVec, idx)
            end
          fun emitNode (BptLeaf v, _) =
                let
                  val buf = ByteBuf.new (4 + Vector.length v * (keySize + 8))
                in
                  ByteBuf.pushIntByte (buf, 1);
                  ByteBuf.pushIntByte (buf, 0);
                  ByteBuf.pushU16LE (buf, Vector.length v);
                  Vector.app (fn ci => (
                    writeFixedKey (buf, #name ci, keySize);
                    ByteBuf.pushU32LE (buf, intToU32Word (#id ci, "chromId"));
                    ByteBuf.pushU32LE (buf, int64ToU32Word (#size ci, "chromSize"))
                  )) v;
                  ByteSink.writeBytes (sink, ByteBuf.toVector buf)
                end
            | emitNode (BptInternal {children, ...}, _) =
                let
                  val buf = ByteBuf.new (4 + Vector.length children * (keySize + 8))
                in
                  ByteBuf.pushIntByte (buf, 0);
                  ByteBuf.pushIntByte (buf, 0);
                  ByteBuf.pushU16LE (buf, Vector.length children);
                  Vector.app (fn c => (
                    writeFixedKey (buf, bptMinKey c, keySize);
                    ByteBuf.pushU64LE (buf, nextChildOffset ())
                  )) children;
                  ByteSink.writeBytes (sink, ByteBuf.toVector buf)
                end
        in
          List.app emitNode ordered;
          bptOffset
        end
    end

  fun posLess ((c1, b1), (c2, b2)) =
    Word32.< (c1, c2) orelse (c1 = c2 andalso Word32.< (b1, b2))

  fun posGreater ((c1, b1), (c2, b2)) =
    Word32.> (c1, c2) orelse (c1 = c2 andalso Word32.> (b1, b2))

  fun rnodeBounds (RLeaf v) =
        let
          val b0 = Vector.sub (v, 0)
        in
          Vector.foldl
            (fn (lb : leaf_block_info, (sC, sB, eC, eB)) =>
               let
                 val (sC', sB') =
                   if posLess ((#startChromIx lb, #startBase lb), (sC, sB)) then
                     (#startChromIx lb, #startBase lb)
                   else (sC, sB)
                 val (eC', eB') =
                   if posGreater ((#endChromIx lb, #endBase lb), (eC, eB)) then
                     (#endChromIx lb, #endBase lb)
                   else (eC, eB)
               in
                 (sC', sB', eC', eB')
               end)
            (#startChromIx b0, #startBase b0, #endChromIx b0, #endBase b0)
            v
        end
    | rnodeBounds (RInternal {startChromIx, startBase, endChromIx, endBase, ...}) =
        (startChromIx, startBase, endChromIx, endBase)

  fun writeRTree (sink : ByteSink.sink, leaves : leaf_block_info vector,
                  blockSize : int, itemsPerSlot : int, endFileOffset : IntInf.int) : IntInf.int =
    let
      val rtreeOff = ByteSink.position sink
      val itemCount = Vector.length leaves
      val hdr = ByteBuf.new 48
    in
      if itemCount = 0 then
        (ByteBuf.pushU32LE (hdr, rtreeMagic);
         ByteBuf.pushU32LE (hdr, intToU32Word (blockSize, "rtree blockSize"));
         ByteBuf.pushU64LE (hdr, zeroInf);
         ByteBuf.pushU32LE (hdr, 0w0 : Word32.word);
         ByteBuf.pushU32LE (hdr, 0w0 : Word32.word);
         ByteBuf.pushU32LE (hdr, 0w0 : Word32.word);
         ByteBuf.pushU32LE (hdr, 0w0 : Word32.word);
         ByteBuf.pushU64LE (hdr, endFileOffset);
         ByteBuf.pushU32LE (hdr, intToU32Word (itemsPerSlot, "itemsPerSlot"));
         ByteBuf.pushU32LE (hdr, 0w0 : Word32.word);
         ByteSink.writeBytes (sink, ByteBuf.toVector hdr);
         let val emptyLeaf = ByteBuf.new 4 in
           ByteBuf.pushIntByte (emptyLeaf, 1);
           ByteBuf.pushIntByte (emptyLeaf, 0);
           ByteBuf.pushU16LE (emptyLeaf, 0);
           ByteSink.writeBytes (sink, ByteBuf.toVector emptyLeaf)
         end;
         rtreeOff)
      else
        let
          val leafNodes = List.map RLeaf (chunkVector (leaves, blockSize))
          fun buildLevels (nodes : rtree_node list) : rtree_node =
            case nodes of
              [single] => single
            | _ =>
                let
                  val groups = chunkVector (Vector.fromList nodes, blockSize)
                  val parents = List.map (fn ch =>
                    let
                      val (sC0, sB0, eC0, eB0) = rnodeBounds (Vector.sub (ch, 0))
                      val (sC, sB, eC, eB) = Vector.foldl
                        (fn (n, (sc, sb, ec, eb)) =>
                           let
                             val (nsC, nsB, neC, neB) = rnodeBounds n
                             val (sc', sb') = if posLess ((nsC, nsB), (sc, sb)) then (nsC, nsB) else (sc, sb)
                             val (ec', eb') = if posGreater ((neC, neB), (ec, eb)) then (neC, neB) else (ec, eb)
                           in
                             (sc', sb', ec', eb')
                           end)
                        (sC0, sB0, eC0, eB0)
                        ch
                    in
                      RInternal {startChromIx = sC, startBase = sB,
                                 endChromIx = eC, endBase = eB, children = ch}
                    end) groups
                in
                  buildLevels parents
                end
          val root = buildLevels leafNodes
          val (rsC, rsB, reC, reB) = rnodeBounds root
          val () = (
            ByteBuf.pushU32LE (hdr, rtreeMagic);
            ByteBuf.pushU32LE (hdr, intToU32Word (blockSize, "rtree blockSize"));
            ByteBuf.pushU64LE (hdr, IntInf.fromInt itemCount);
            ByteBuf.pushU32LE (hdr, rsC);
            ByteBuf.pushU32LE (hdr, rsB);
            ByteBuf.pushU32LE (hdr, reC);
            ByteBuf.pushU32LE (hdr, reB);
            ByteBuf.pushU64LE (hdr, endFileOffset);
            ByteBuf.pushU32LE (hdr, intToU32Word (itemsPerSlot, "itemsPerSlot"));
            ByteBuf.pushU32LE (hdr, 0w0 : Word32.word);
            ByteSink.writeBytes (sink, ByteBuf.toVector hdr)
          )

          fun nodeByteSize (RLeaf v) = IntInf.fromInt (4 + Vector.length v * 32)
            | nodeByteSize (RInternal {children, ...}) = IntInf.fromInt (4 + Vector.length children * 24)

          val startOff = IntInf.+ (rtreeOff, IntInf.fromInt 48)
          fun bfs (q : rtree_node Queue.t, curOff : IntInf.int,
                   accRev : (rtree_node * IntInf.int) list) : (rtree_node * IntInf.int) list =
            case Queue.dequeue q of
              NONE => List.rev accRev
            | SOME (node, q1) =>
                let
                  val q2 =
                    case node of
                      RLeaf _ => q1
                    | RInternal {children, ...} =>
                        Vector.foldl (fn (c, qq) => Queue.enqueue (qq, c)) q1 children
                  val nextOff = IntInf.+ (curOff, nodeByteSize node)
                in
                  bfs (q2, nextOff, (node, curOff) :: accRev)
                end
          val ordered = bfs (Queue.enqueue (Queue.empty, root), startOff, [])
          val offsetVec = Vector.fromList (List.map #2 ordered)
          val childCursor = ref 1
          fun nextChildOffset () =
            let val idx = !childCursor in
              childCursor := idx + 1;
              Vector.sub (offsetVec, idx)
            end
          fun emitNode (RLeaf v, _) =
                let
                  val buf = ByteBuf.new (4 + Vector.length v * 32)
                in
                  ByteBuf.pushIntByte (buf, 1);
                  ByteBuf.pushIntByte (buf, 0);
                  ByteBuf.pushU16LE (buf, Vector.length v);
                  Vector.app (fn lb => (
                    ByteBuf.pushU32LE (buf, #startChromIx lb);
                    ByteBuf.pushU32LE (buf, #startBase lb);
                    ByteBuf.pushU32LE (buf, #endChromIx lb);
                    ByteBuf.pushU32LE (buf, #endBase lb);
                    ByteBuf.pushU64LE (buf, #dataOffset lb);
                    ByteBuf.pushU64LE (buf, #dataSize lb)
                  )) v;
                  ByteSink.writeBytes (sink, ByteBuf.toVector buf)
                end
            | emitNode (RInternal {children, ...}, _) =
                let
                  val buf = ByteBuf.new (4 + Vector.length children * 24)
                in
                  ByteBuf.pushIntByte (buf, 0);
                  ByteBuf.pushIntByte (buf, 0);
                  ByteBuf.pushU16LE (buf, Vector.length children);
                  Vector.app (fn c =>
                    let val (sC, sB, eC, eB) = rnodeBounds c in
                      ByteBuf.pushU32LE (buf, sC);
                      ByteBuf.pushU32LE (buf, sB);
                      ByteBuf.pushU32LE (buf, eC);
                      ByteBuf.pushU32LE (buf, eB);
                      ByteBuf.pushU64LE (buf, nextChildOffset ())
                    end) children;
                  ByteSink.writeBytes (sink, ByteBuf.toVector buf)
                end
        in
          List.app emitNode ordered;
          rtreeOff
        end
    end

  fun writeTotalSummary (sink : ByteSink.sink, basesCovered : Int64.int,
                         minVal : real, maxVal : real, sumData : real, sumSquares : real) : IntInf.int =
    let
      val off = ByteSink.position sink
      val buf = ByteBuf.new 40
    in
      ByteBuf.pushU64LE (buf, Int64.toLarge basesCovered);
      ByteBuf.pushF64LE (buf, minVal);
      ByteBuf.pushF64LE (buf, maxVal);
      ByteBuf.pushF64LE (buf, sumData);
      ByteBuf.pushF64LE (buf, sumSquares);
      ByteSink.writeBytes (sink, ByteBuf.toVector buf);
      off
    end

  fun writeAutoSql (sink : ByteSink.sink, autoSql : string option) : IntInf.int =
    case autoSql of
      NONE => zeroInf
    | SOME s =>
        let
          val () =
            if containsNul s then
              failArg ("INVALID_AUTOSQL", "autoSql schema must not contain NUL bytes")
            else ()
          val off = ByteSink.position sink
          val buf = ByteBuf.new (String.size s + 1)
        in
          ByteBuf.pushString (buf, s);
          ByteBuf.pushByte (buf, 0wx00 : Word8.word);
          ByteSink.writeBytes (sink, ByteBuf.toVector buf);
          off
        end

  fun patchCommonHeader (sink : ByteSink.sink,
                         magic : Word32.word,
                         zoomCount : int,
                         chromTreeOffset : IntInf.int,
                         fullDataOffset : IntInf.int,
                         fullIndexOffset : IntInf.int,
                         fieldCount : int,
                         definedFieldCount : int,
                         autoSqlOffset : IntInf.int,
                         totalSummaryOffset : IntInf.int,
                         uncompressBufSize : int) : unit =
    let
      val buf = ByteBuf.new 64
    in
      ByteBuf.pushU32LE (buf, magic);
      ByteBuf.pushU16LE (buf, 4);
      ByteBuf.pushU16LE (buf, zoomCount);
      ByteBuf.pushU64LE (buf, chromTreeOffset);
      ByteBuf.pushU64LE (buf, fullDataOffset);
      ByteBuf.pushU64LE (buf, fullIndexOffset);
      ByteBuf.pushU16LE (buf, fieldCount);
      ByteBuf.pushU16LE (buf, definedFieldCount);
      ByteBuf.pushU64LE (buf, autoSqlOffset);
      ByteBuf.pushU64LE (buf, totalSummaryOffset);
      ByteBuf.pushU32LE (buf, intToU32Word (uncompressBufSize, "uncompressBufSize"));
      ByteBuf.pushU64LE (buf, zeroInf);
      ByteSink.patchAt (sink, zeroInf, ByteBuf.toSlice buf)
    end

  (* ---- Zoom Reduction Computation ---- *)

  type zoom_rec = {
    chromId : int,
    start : Int64.int,
    stop : Int64.int,
    validCount : Int64.int,
    minVal : real,
    maxVal : real,
    sumData : real,
    sumSquares : real
  }

  type wig_checked = {
    chromId : int,
    start : Int64.int,
    stop : Int64.int,
    value : real
  }

  fun computeAutoZooms (maxChromSize : Int64.int) : int list =
    let
      fun loop (r : Int64.int, depth : int, acc : int list) =
        if depth >= 10 then List.rev acc
        else if depth > 0 andalso Int64.> (r, maxChromSize) then List.rev acc
        else
          let
            val ri =
              (case Int64.toInt r of
                 n => if n <= 0 then ~1 else n)
              handle Overflow => ~1
          in
            if ri <= 0 then List.rev acc
            else loop (Int64.* (r, Int64.fromInt 4), depth + 1, ri :: acc)
          end
    in
      loop (Int64.fromInt 40, 0, [])
    end

  fun buildZoomRecords (items : wig_checked vector, chromSizesArr : Int64.int vector,
                        redLevel : int) : zoom_rec list =
    let
      val r64 = Int64.fromInt redLevel
      val n = Vector.length items
      val acc = ref ([] : zoom_rec list)
      val curActive = ref false
      val curCid = ref 0
      val curStart = ref zero64
      val curStop = ref zero64
      val curValid = ref zero64
      val curMin = ref 0.0
      val curMax = ref 0.0
      val curSum = ref 0.0
      val curSumSq = ref 0.0

      fun flushCur () =
        if !curActive andalso Int64.> (!curValid, zero64) then
          (acc := {
             chromId = !curCid,
             start = !curStart,
             stop = !curStop,
             validCount = !curValid,
             minVal = !curMin,
             maxVal = !curMax,
             sumData = !curSum,
             sumSquares = !curSumSq
           } :: !acc;
           curActive := false)
        else curActive := false

      fun addPiece (cid : int, wStart : Int64.int, wStop : Int64.int,
                    bases : Int64.int, v : real) : unit =
        let
          val bReal = int64ToReal bases
        in
          if !curActive andalso !curCid = cid andalso !curStart = wStart then
            (curValid := Int64.+ (!curValid, bases);
             curMin := Real.min (!curMin, v);
             curMax := Real.max (!curMax, v);
             curSum := !curSum + bReal * v;
             curSumSq := !curSumSq + bReal * v * v)
          else
            (flushCur ();
             curActive := true;
             curCid := cid;
             curStart := wStart;
             curStop := wStop;
             curValid := bases;
             curMin := v;
             curMax := v;
             curSum := bReal * v;
             curSumSq := bReal * v * v)
        end

      fun processItem i =
        if i >= n then ()
        else
          let
            val it = Vector.sub (items, i)
            val cid = #chromId it
            val cSize = Vector.sub (chromSizesArr, cid)
            val s = #start it
            val e = #stop it
            val v = #value it
            fun walkWin pos =
              if Int64.>= (pos, e) then ()
              else
                let
                  val wIdx = Int64.div (pos, r64)
                  val wStart = Int64.* (wIdx, r64)
                  val wStop = Int64.min (cSize, Int64.+ (wStart, r64))
                  val segEnd = Int64.min (e, wStop)
                  val bases = Int64.- (segEnd, pos)
                in
                  if Int64.> (bases, zero64) then
                    addPiece (cid, wStart, wStop, bases, v)
                  else ();
                  walkWin segEnd
                end
          in
            if Int64.< (s, e) then walkWin s else ();
            processItem (i + 1)
          end
    in
      processItem 0;
      flushCur ();
      List.rev (!acc)
    end

  fun writeBigWig (cfg : write_config) (intervals : wig_interval list, sink : ByteSink.sink) : unit =
    let
      val () = validateSeekable sink
      val (chromVec, chromMap, maxChromSize) = validateConfigAndChroms cfg
      val chromSizesArr = Vector.map #size chromVec

      (* Validate sorted non-overlapping BigWig intervals on known chromosomes *)
      val checkedRev = ref ([] : wig_checked list)
      val basesCov = ref zero64
      val hasAnyVal = ref false
      val minV = ref 0.0
      val maxV = ref 0.0
      val sumD = ref 0.0
      val sumSq = ref 0.0

      fun validateLoop ([], _) = ()
        | validateLoop ({region, value} :: rest, prevOpt) =
            let
              val chrom = BioCoord.regionChrom region
              val ci =
                case StringMap.find (chromMap, chrom) of
                  SOME c => c
                | NONE => failArg ("UNKNOWN_CHROM", "BigWig interval on unknown chromosome '" ^ chrom ^ "'")
              val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan region)
              val () =
                if Int64.> (stop, #size ci) then
                  failCoord ("INTERVAL_OUT_OF_BOUNDS",
                             "BigWig interval [" ^ Int64.toString start ^ ", " ^ Int64.toString stop ^
                             ") exceeds chromosome '" ^ chrom ^ "' size " ^ Int64.toString (#size ci))
                else if not (Real.isFinite value) then
                  failArg ("NON_FINITE_VALUE", "BigWig interval value must be finite")
                else ()
              val cid = #id ci
              val () =
                case prevOpt of
                  NONE => ()
                | SOME (pCid, pStop) =>
                    if cid < pCid then
                      failArg ("UNSORTED_INTERVALS",
                               "BigWig intervals must be sorted by chromosome name")
                    else if cid = pCid andalso Int64.< (start, pStop) then
                      failArg ("OVERLAPPING_OR_UNSORTED_INTERVALS",
                               "BigWig intervals must be sorted and non-overlapping on '" ^ chrom ^ "'")
                    else ()
              val len = Int64.- (stop, start)
              val lenR = int64ToReal len
            in
              if Int64.> (len, zero64) then
                (basesCov := Int64.+ (!basesCov, len);
                 if !hasAnyVal then
                   (minV := Real.min (!minV, value);
                    maxV := Real.max (!maxV, value))
                 else
                   (hasAnyVal := true;
                    minV := value;
                    maxV := value);
                 sumD := !sumD + lenR * value;
                 sumSq := !sumSq + lenR * value * value)
              else ();
              checkedRev := {chromId = cid, start = start, stop = stop, value = value} :: !checkedRev;
              validateLoop (rest, SOME (cid, stop))
            end

      val () = validateLoop (intervals, NONE)
      val checkedVec = Vector.fromList (List.rev (!checkedRev))
      val nItems = Vector.length checkedVec

      val zoomFactors =
        if nItems = 0 then []
        else if null (#zoomLevels cfg) then computeAutoZooms maxChromSize
        else
          let
            val sortedZ = VectorSort.sortUnique Int.compare (Vector.fromList (#zoomLevels cfg))
          in
            Vector.foldr (op ::) [] sortedZ
          end
      val zoomCount = List.length zoomFactors

      (* Write placeholder 64-byte common header + zoom headers *)
      val () = ByteSink.writeBytes (sink, Word8Vector.tabulate (64 + zoomCount * 24, fn _ => 0wx00 : Word8.word))

      val autoSqlOff = writeAutoSql (sink, #autoSql cfg)
      val totalSumOff = writeTotalSummary (sink, !basesCov, !minV, !maxV, !sumD, !sumSq)
      val chromTreeOff = writeBPlusTree (sink, chromVec, #blockSize cfg)

      (* Group BigWig intervals into per-chrom chunks of <= itemsPerSlot and write blocks *)
      val maxUncomp = ref 0
      fun emitPayload (raw : Word8Vector.vector) : Word8Vector.vector =
        if #compress cfg then
          (maxUncomp := Int.max (!maxUncomp, Word8Vector.length raw);
           Zlib.compress Deflate.Default raw)
        else raw

      val fullDataOff = ByteSink.position sink
      fun splitChromChunks (i : int, curStart : int, curCid : int, acc : (int * int) list) =
        if i >= nItems then
          if i > curStart then List.rev ((curStart, i - curStart) :: acc)
          else List.rev acc
        else
          let val cid = #chromId (Vector.sub (checkedVec, i)) in
            if cid <> curCid orelse (i - curStart) >= #itemsPerSlot cfg then
              splitChromChunks (i + 1, i, cid, (curStart, i - curStart) :: acc)
            else
              splitChromChunks (i + 1, curStart, curCid, acc)
          end
      val blocksPlan =
        if nItems = 0 then []
        else splitChromChunks (0, 0, #chromId (Vector.sub (checkedVec, 0)), [])
      val nBlocks = List.length blocksPlan
      val () =
        let val cntBuf = ByteBuf.new 8 in
          ByteBuf.pushU64LE (cntBuf, IntInf.fromInt nBlocks);
          ByteSink.writeBytes (sink, ByteBuf.toVector cntBuf)
        end

      val fullLeaves = Vector.fromList (List.map (fn (off, cnt) =>
        let
          val first = Vector.sub (checkedVec, off)
          val last = Vector.sub (checkedVec, off + cnt - 1)
          val cidW = intToU32Word (#chromId first, "chromId")
          val sBase = #start first
          val eBase = #stop last
          val buf = ByteBuf.new (24 + cnt * 12)
          val () = (
            ByteBuf.pushU32LE (buf, cidW);
            ByteBuf.pushU32LE (buf, int64ToU32Word (sBase, "section start"));
            ByteBuf.pushU32LE (buf, int64ToU32Word (eBase, "section end"));
            ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
            ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
            ByteBuf.pushIntByte (buf, 1); (* type 1 = bedGraph *)
            ByteBuf.pushIntByte (buf, 0);
            ByteBuf.pushU16LE (buf, cnt)
          )
          fun pushItems k =
            if k >= cnt then ()
            else
              let val it = Vector.sub (checkedVec, off + k) in
                ByteBuf.pushU32LE (buf, int64ToU32Word (#start it, "item start"));
                ByteBuf.pushU32LE (buf, int64ToU32Word (#stop it, "item stop"));
                ByteBuf.pushF32LE (buf, #value it);
                pushItems (k + 1)
              end
          val () = pushItems 0
          val payload = emitPayload (ByteBuf.toVector buf)
          val dataOff = ByteSink.position sink
          val () = ByteSink.writeBytes (sink, payload)
        in
          {startChromIx = cidW,
           startBase = int64ToU32Word (sBase, "leaf start"),
           endChromIx = cidW,
           endBase = int64ToU32Word (eBase, "leaf end"),
           dataOffset = dataOff,
           dataSize = IntInf.fromInt (Word8Vector.length payload)}
        end) blocksPlan)

      val fullDataEnd = ByteSink.position sink
      val fullIndexOff = writeRTree (sink, fullLeaves, #blockSize cfg, #itemsPerSlot cfg, fullDataEnd)

      (* Write zoom levels and patch zoom headers *)
      fun writeZoom (zIdx : int, factor : int) : unit =
        let
          val zRecs = Vector.fromList (buildZoomRecords (checkedVec, chromSizesArr, factor))
          val nz = Vector.length zRecs
          val zDataOff = ByteSink.position sink
          val () =
            let val cntBuf = ByteBuf.new 4 in
              ByteBuf.pushU32LE (cntBuf, intToU32Word (nz, "zoomCount"));
              ByteSink.writeBytes (sink, ByteBuf.toVector cntBuf)
            end
          val zChunks = chunkVector (zRecs, #itemsPerSlot cfg)
          val zLeaves = Vector.fromList (List.map (fn ch =>
            let
              val m = Vector.length ch
              val r0 = Vector.sub (ch, 0)
              val rLast = Vector.sub (ch, m - 1)
              val buf = ByteBuf.new (m * 32)
              val () = Vector.app (fn zr : zoom_rec => (
                ByteBuf.pushU32LE (buf, intToU32Word (#chromId zr, "zoom chromId"));
                ByteBuf.pushU32LE (buf, int64ToU32Word (#start zr, "zoom start"));
                ByteBuf.pushU32LE (buf, int64ToU32Word (#stop zr, "zoom stop"));
                ByteBuf.pushU32LE (buf, int64ToU32Word (#validCount zr, "zoom validCount"));
                ByteBuf.pushF32LE (buf, #minVal zr);
                ByteBuf.pushF32LE (buf, #maxVal zr);
                ByteBuf.pushF32LE (buf, #sumData zr);
                ByteBuf.pushF32LE (buf, #sumSquares zr)
              )) ch
              val payload = emitPayload (ByteBuf.toVector buf)
              val dOff = ByteSink.position sink
              val () = ByteSink.writeBytes (sink, payload)
            in
              {startChromIx = intToU32Word (#chromId r0, "zoom sC"),
               startBase = int64ToU32Word (#start r0, "zoom sB"),
               endChromIx = intToU32Word (#chromId rLast, "zoom eC"),
               endBase = int64ToU32Word (#stop rLast, "zoom eB"),
               dataOffset = dOff,
               dataSize = IntInf.fromInt (Word8Vector.length payload)}
            end) zChunks)
          val zDataEnd = ByteSink.position sink
          val zIndexOff = writeRTree (sink, zLeaves, #blockSize cfg, #itemsPerSlot cfg, zDataEnd)
          val zHdrBuf = ByteBuf.new 24
          val () = (
            ByteBuf.pushU32LE (zHdrBuf, intToU32Word (factor, "reductionLevel"));
            ByteBuf.pushU32LE (zHdrBuf, 0w0 : Word32.word);
            ByteBuf.pushU64LE (zHdrBuf, zDataOff);
            ByteBuf.pushU64LE (zHdrBuf, zIndexOff)
          )
        in
          ByteSink.patchAt (sink, IntInf.fromInt (64 + zIdx * 24), ByteBuf.toSlice zHdrBuf)
        end

      fun writeAllZooms (_, []) = ()
        | writeAllZooms (idx, f :: fs) = (writeZoom (idx, f); writeAllZooms (idx + 1, fs))
      val () = writeAllZooms (0, zoomFactors)

      val () = patchCommonHeader (
        sink, bigWigMagic, zoomCount, chromTreeOff, fullDataOff, fullIndexOff,
        0, 0, autoSqlOff, totalSumOff, if #compress cfg then !maxUncomp else 0)
    in
      ByteSink.flush sink
    end
    handle exn => wrapExn exn

  type bb_checked = {
    chromId : int,
    start : Int64.int,
    stop : Int64.int,
    rest : string
  }

  fun writeBigBed (cfg : write_config)
                  {definedFieldCount : int,
                   fieldCount : int,
                   records : bigbed_record list,
                   sink : ByteSink.sink} : unit =
    let
      val () = validateSeekable sink
      val () =
        if definedFieldCount < 3 orelse fieldCount < definedFieldCount then
          failArg ("INVALID_BIGBED_FIELDS",
                   "BigBed requires 3 <= definedFieldCount <= fieldCount")
        else ()
      val (chromVec, chromMap, _) = validateConfigAndChroms cfg

      val checkedVec = VectorSort.sort
        (fn (a : bb_checked, b : bb_checked) =>
           case Int.compare (#chromId a, #chromId b) of
             EQUAL =>
               (case Int64.compare (#start a, #start b) of
                  EQUAL => Int64.compare (#stop a, #stop b)
                | ord => ord)
           | ord => ord)
        (Vector.fromList (List.map (fn {region, rest} =>
          let
            val chrom = BioCoord.regionChrom region
            val ci =
              case StringMap.find (chromMap, chrom) of
                SOME c => c
              | NONE => failArg ("UNKNOWN_CHROM", "BigBed record on unknown chromosome '" ^ chrom ^ "'")
            val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan region)
            val () =
              if containsNul rest then
                failArg ("INVALID_BIGBED_REST", "BigBed rest field must not contain NUL bytes")
              else if Int64.> (stop, #size ci) then
                failCoord ("RECORD_OUT_OF_BOUNDS",
                           "BigBed record [" ^ Int64.toString start ^ ", " ^ Int64.toString stop ^
                           ") exceeds chromosome '" ^ chrom ^ "' size " ^ Int64.toString (#size ci))
              else ()
          in
            {chromId = #id ci, start = start, stop = stop, rest = rest}
          end) records))

      val nRecs = Vector.length checkedVec

      (* Compute total bases covered by union of intervals *)
      val basesCovered =
        if nRecs = 0 then zero64
        else
          let
            val r0 = Vector.sub (checkedVec, 0)
            fun walk (i : int, curCid : int, curS : Int64.int, curE : Int64.int, total : Int64.int) =
              if i >= nRecs then Int64.+ (total, Int64.- (curE, curS))
              else
                let val r = Vector.sub (checkedVec, i) in
                  if #chromId r = curCid andalso Int64.<= (#start r, curE) then
                    walk (i + 1, curCid, curS, Int64.max (curE, #stop r), total)
                  else
                    walk (i + 1, #chromId r, #start r, #stop r, Int64.+ (total, Int64.- (curE, curS)))
                end
          in
            walk (1, #chromId r0, #start r0, #stop r0, zero64)
          end

      (* Write placeholder 64-byte header *)
      val () = ByteSink.writeBytes (sink, Word8Vector.tabulate (64, fn _ => 0wx00 : Word8.word))

      val autoSqlOff = writeAutoSql (sink, #autoSql cfg)
      val totalSumOff = writeTotalSummary (sink, basesCovered, 0.0, 0.0, 0.0, 0.0)
      val chromTreeOff = writeBPlusTree (sink, chromVec, #blockSize cfg)

      val maxUncomp = ref 0
      fun emitPayload (raw : Word8Vector.vector) : Word8Vector.vector =
        if #compress cfg then
          (maxUncomp := Int.max (!maxUncomp, Word8Vector.length raw);
           Zlib.compress Deflate.Default raw)
        else raw

      val fullDataOff = ByteSink.position sink
      val () =
        let val cntBuf = ByteBuf.new 8 in
          ByteBuf.pushU64LE (cntBuf, IntInf.fromInt nRecs);
          ByteSink.writeBytes (sink, ByteBuf.toVector cntBuf)
        end

      val chunks = chunkVector (checkedVec, #itemsPerSlot cfg)
      val fullLeaves = Vector.fromList (List.map (fn ch =>
        let
          val m = Vector.length ch
          val first = Vector.sub (ch, 0)
          val maxEndRef = ref (#chromId first, #stop first)
          val buf = ByteBuf.new (m * 32)
          val () = Vector.app (fn r : bb_checked => (
            let val (ec, eb) = !maxEndRef in
              if #chromId r > ec orelse (#chromId r = ec andalso Int64.> (#stop r, eb)) then
                maxEndRef := (#chromId r, #stop r)
              else ()
            end;
            ByteBuf.pushU32LE (buf, intToU32Word (#chromId r, "BigBed chromId"));
            ByteBuf.pushU32LE (buf, int64ToU32Word (#start r, "BigBed start"));
            ByteBuf.pushU32LE (buf, int64ToU32Word (#stop r, "BigBed stop"));
            ByteBuf.pushString (buf, #rest r);
            ByteBuf.pushByte (buf, 0wx00 : Word8.word)
          )) ch
          val (maxCid, maxStop) = !maxEndRef
          val payload = emitPayload (ByteBuf.toVector buf)
          val dataOff = ByteSink.position sink
          val () = ByteSink.writeBytes (sink, payload)
        in
          {startChromIx = intToU32Word (#chromId first, "BigBed sC"),
           startBase = int64ToU32Word (#start first, "BigBed sB"),
           endChromIx = intToU32Word (maxCid, "BigBed eC"),
           endBase = int64ToU32Word (maxStop, "BigBed eB"),
           dataOffset = dataOff,
           dataSize = IntInf.fromInt (Word8Vector.length payload)}
        end) chunks)

      val fullDataEnd = ByteSink.position sink
      val fullIndexOff = writeRTree (sink, fullLeaves, #blockSize cfg, #itemsPerSlot cfg, fullDataEnd)

      val () = patchCommonHeader (
        sink, bigBedMagic, 0, chromTreeOff, fullDataOff, fullIndexOff,
        fieldCount, definedFieldCount, autoSqlOff, totalSumOff,
        if #compress cfg then !maxUncomp else 0)
    in
      ByteSink.flush sink
    end
    handle exn => wrapExn exn
end
