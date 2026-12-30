(* Shared Microsoft RIFF/RIFX and EBU Tech 3306 RF64/ds64 chunked container
   codec and LIST/INFO metadata (docs/plans/lib/audio.md, M1).

   Implements: RIFF *)
structure Riff :> RIFF =
struct
  datatype container_kind = Riff32 | Rifx32 | Rf64
  datatype parse_mode = Strict | Lenient

  type limits = {
    mode : parse_mode,
    maxFileBytes : int,
    maxChunkBytes : int,
    maxChunks : int,
    maxDepth : int
  }

  type chunk_view = {
    fourcc : string,
    offset : int,
    length : int,
    size64 : IntInf.int
  }

  type raw_chunk = {
    fourcc : string,
    data : Word8Vector.vector
  }

  type ds64 = {
    riffSize : IntInf.int,
    dataSize : IntInf.int,
    sampleCount : IntInf.int,
    table : (string * IntInf.int) list
  }

  type header_info = {
    kind : container_kind,
    formType : string,
    declaredSize : IntInf.int,
    ds64 : ds64 option
  }

  type document = {
    kind : container_kind,
    formType : string,
    ds64 : ds64 option,
    chunks : raw_chunk list
  }

  type info = {
    name : string option,
    artist : string option,
    product : string option,
    created : string option,
    comment : string option,
    genre : string option,
    software : string option,
    copyright : string option,
    engineer : string option,
    technician : string option,
    source : string option,
    subject : string option,
    keywords : string option,
    medium : string option,
    track : string option,
    commissioned : string option,
    extra : (string * string) list
  }

  datatype error_code =
      InvalidHeader
    | InvalidChunk
    | InvalidDs64
    | InvalidFourcc
    | TruncatedData
    | LimitExceeded

  exception RiffError of {code : error_code, offset : int option, message : string}

  fun fail (code, offOpt, msg) = raise RiffError {code = code, offset = offOpt, message = msg}

  val defaultLimits : limits = {
    mode = Lenient,
    maxFileBytes = 268435456,  (* 256 MiB *)
    maxChunkBytes = 268435456, (* 256 MiB *)
    maxChunks = 4096,
    maxDepth = 16
  }

  val strictLimits : limits = {
    mode = Strict,
    maxFileBytes = 268435456,
    maxChunkBytes = 268435456,
    maxChunks = 4096,
    maxDepth = 16
  }

  val emptyInfo : info = {
    name = NONE, artist = NONE, product = NONE, created = NONE,
    comment = NONE, genre = NONE, software = NONE, copyright = NONE,
    engineer = NONE, technician = NONE, source = NONE, subject = NONE,
    keywords = NONE, medium = NONE, track = NONE, commissioned = NONE,
    extra = []
  }

  fun byteOrder Rifx32 = Binary.BigEndian
    | byteOrder _ = Binary.LittleEndian

  val maxU32 : Word32.word = 0wxFFFFFFFF
  val zeroInf : IntInf.int = IntInf.fromInt 0
  val maxU32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)
  val twoPow64Inf : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)

  fun validateLimits (lim : limits) : unit =
    if #maxFileBytes lim < 0 then
      fail (LimitExceeded, NONE, "maxFileBytes must be non-negative")
    else if #maxChunkBytes lim < 0 then
      fail (LimitExceeded, NONE, "maxChunkBytes must be non-negative")
    else if #maxChunks lim < 0 then
      fail (LimitExceeded, NONE, "maxChunks must be non-negative")
    else if #maxDepth lim < 0 then
      fail (LimitExceeded, NONE, "maxDepth must be non-negative")
    else ()

  fun isContainerTag (tag : string) : bool =
    tag = "LIST" orelse tag = "RIFF" orelse tag = "RIFX" orelse tag = "RF64" orelse tag = "BW64"

  fun containerOrder (parentOrd : Binary.order, tag : string) : Binary.order =
    case tag of
      "RIFX" => Binary.BigEndian
    | "RIFF" => Binary.LittleEndian
    | "RF64" => Binary.LittleEndian
    | "BW64" => Binary.LittleEndian
    | _ => parentOrd

  fun checkU64Inf (label : string, x : IntInf.int) : unit =
    if IntInf.< (x, zeroInf) orelse IntInf.>= (x, twoPow64Inf) then
      fail (InvalidDs64, NONE, label ^ " out of unsigned 64-bit range")
    else ()

  fun subVec (v, s, len) =
    if len <= 0 then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun checkFourcc tag =
    if String.size tag <> 4 then
      fail (InvalidFourcc, NONE, "FourCC tag must be exactly 4 bytes: " ^ tag)
    else ()

  fun parseDs64 (v : Word8Vector.vector) : ds64 =
    let
      val n = Word8Vector.length v
      val () = if n < 28 then fail (InvalidDs64, NONE, "ds64 chunk shorter than 28 bytes") else ()
      val riffSize = Binary.getU64LE (v, 0)
      val dataSize = Binary.getU64LE (v, 8)
      val sampleCount = Binary.getU64LE (v, 16)
      val tblCnt =
        case Binary.u32ToInt (Binary.getU32LE (v, 24)) of
          SOME k => k
        | NONE => fail (InvalidDs64, SOME 24, "ds64 table count overflow")
      val () =
        if tblCnt > 4096 orelse tblCnt > (n - 28) div 12 then
          fail (InvalidDs64, SOME 28, "ds64 table exceeds chunk length")
        else ()
      val tbl =
        List.tabulate (tblCnt, fn i =>
          let val o1 = 28 + i * 12
          in (Binary.fourcc (v, o1), Binary.getU64LE (v, o1 + 4)) end)
    in
      {riffSize = riffSize, dataSize = dataSize, sampleCount = sampleCount, table = tbl}
    end

  fun encodeDs64 ({riffSize, dataSize, sampleCount, table} : ds64) : raw_chunk =
    let
      val tblLen = length table
      val () = (
        checkU64Inf ("ds64 riffSize", riffSize);
        checkU64Inf ("ds64 dataSize", dataSize);
        checkU64Inf ("ds64 sampleCount", sampleCount);
        if tblLen > 4096 then
          fail (InvalidDs64, NONE, "ds64 table exceeds 4096 entries")
        else ()
      )
      val buf = ByteBuf.new (28 + tblLen * 12)
      val () = (
        ByteBuf.pushU64LE (buf, riffSize);
        ByteBuf.pushU64LE (buf, dataSize);
        ByteBuf.pushU64LE (buf, sampleCount);
        ByteBuf.pushU32LE (buf, Word32.fromInt tblLen);
        List.app (fn (tag, sz) =>
          (checkFourcc tag;
           checkU64Inf ("ds64 table size for '" ^ tag ^ "'", sz);
           ByteBuf.pushString (buf, tag);
           ByteBuf.pushU64LE (buf, sz))) table
      )
    in {fourcc = "ds64", data = ByteBuf.toVector buf} end

  fun inspectHeader (v : Word8Vector.vector) : header_info =
    let
      val n = Word8Vector.length v
      val () = if n < 12 then fail (TruncatedData, SOME 0, "RIFF header shorter than 12 bytes") else ()
      val magic = Binary.fourcc (v, 0)
      val kind =
        case magic of
          "RIFF" => Riff32
        | "RIFX" => Rifx32
        | "RF64" => Rf64
        | "BW64" => Rf64
        | _ => fail (InvalidHeader, SOME 0, "unrecognized RIFF magic '" ^ magic ^ "'")
      val ord = byteOrder kind
      val rawSizeW = Binary.getU32 ord (v, 4)
      val formType = Binary.fourcc (v, 8)
    in
      case kind of
        Rf64 =>
          if n < 20 then fail (InvalidDs64, SOME 12, "RF64 stream missing ds64 chunk")
          else
            let
              val cTag = Binary.fourcc (v, 12)
              val () = if cTag <> "ds64" then fail (InvalidDs64, SOME 12, "RF64 first chunk must be ds64, got '" ^ cTag ^ "'") else ()
              val cSzInf = Word32.toLargeInt (Binary.getU32LE (v, 16))
              val cSz =
                if IntInf.> (cSzInf, IntInf.fromInt (n - 20)) then
                  fail (TruncatedData, SOME 16, "truncated ds64 chunk")
                else
                  IntInf.toInt cSzInf
              val d = parseDs64 (subVec (v, 20, cSz))
              val effSize = if rawSizeW = maxU32 then #riffSize d else Word32.toLargeInt rawSizeW
            in {kind = Rf64, formType = formType, declaredSize = effSize, ds64 = SOME d} end
      | _ =>
          {kind = kind, formType = formType, declaredSize = Word32.toLargeInt rawSizeW, ds64 = NONE}
    end

  fun lookupDs64Size (dsOpt : ds64 option, tag : string, rawW : Word32.word) : IntInf.int =
    if rawW <> maxU32 then Word32.toLargeInt rawW
    else
      case dsOpt of
        NONE => Word32.toLargeInt rawW
      | SOME d =>
          if tag = "data" then #dataSize d
          else
            case List.find (fn (t, _) => t = tag) (#table d) of
              SOME (_, s) => s
            | NONE => Word32.toLargeInt rawW

  fun validateContainers
      (lim : limits, v : Word8Vector.vector, countRef : int ref,
       initStack : (int * int * Binary.order * int) list) : unit =
    let
      val strict = #mode lim = Strict
      val maxC = #maxChunks lim
      val maxFInf = IntInf.fromInt (#maxFileBytes lim)
      val maxD = #maxDepth lim
      fun processStack [] = ()
        | processStack ((startOff, endOff, ord, depth) :: restStack) =
            if depth > maxD then
              fail (LimitExceeded, SOME startOff,
                "RIFF/LIST nesting depth " ^ Int.toString depth
                ^ " exceeds maxDepth " ^ Int.toString maxD)
            else if endOff - startOff < 4 then
              if strict then
                fail (TruncatedData, SOME startOff, "nested RIFF/LIST container payload shorter than 4 bytes")
              else
                processStack restStack
            else
              let
                fun scanSub (off, pending) =
                  if off >= endOff then processStack pending
                  else if endOff - off < 8 then
                    if strict then
                      fail (TruncatedData, SOME off, "truncated nested RIFF/LIST sub-chunk header")
                    else
                      processStack pending
                  else if !countRef >= maxC then
                    fail (LimitExceeded, SOME off, "RIFF chunk count exceeds maxChunks")
                  else
                    let
                      val () = countRef := !countRef + 1
                      val tag = Binary.fourcc (v, off)
                      val szInf = Word32.toLargeInt (Binary.getU32 ord (v, off + 4))
                      val () =
                        if IntInf.> (szInf, maxFInf) then
                          fail (LimitExceeded, SOME (off + 4),
                            "nested RIFF chunk '" ^ tag ^ "' size exceeds maxFileBytes")
                        else ()
                      val sz = IntInf.toInt szInf
                      val bodyOff = off + 8
                      val rem = endOff - bodyOff
                      val () =
                        if strict andalso sz > rem then
                          fail (TruncatedData, SOME (off + 4),
                            "nested RIFF chunk '" ^ tag ^ "' extends past container end")
                        else ()
                      val avail = Int.min (sz, Int.max (0, rem))
                      val nextOff =
                        if sz mod 2 = 1 then
                          if bodyOff + avail < endOff then bodyOff + avail + 1
                          else if strict andalso bodyOff + sz = endOff then
                            fail (InvalidChunk, SOME (bodyOff + avail),
                              "missing alignment pad byte after odd-sized nested chunk '" ^ tag ^ "'")
                          else bodyOff + avail
                        else bodyOff + avail
                      val pending' =
                        if isContainerTag tag then
                          (bodyOff, bodyOff + avail, containerOrder (ord, tag), depth + 1) :: pending
                        else
                          pending
                    in
                      scanSub (nextOff, pending')
                    end
              in
                scanSub (startOff + 4, restStack)
              end
    in
      processStack initStack
    end

  fun scanChunks (lim : limits) (v : Word8Vector.vector) : header_info * chunk_view list =
    let
      val () = validateLimits lim
      val n = Word8Vector.length v
      val () = if n > #maxFileBytes lim then fail (LimitExceeded, SOME 0, "RIFF input exceeds maxFileBytes") else ()
      val hdr = inspectHeader v
      val ord = byteOrder (#kind hdr)
      val strict = #mode lim = Strict
      val () =
        if strict andalso IntInf.< (#declaredSize hdr, IntInf.fromInt 4) then
          fail (InvalidHeader, SOME 4, "RIFF container declared size smaller than 4-byte form type")
        else ()
      val declEnd64 = IntInf.+ (IntInf.fromInt 8, #declaredSize hdr)
      val n64 = IntInf.fromInt n
      val () =
        if strict andalso IntInf.> (declEnd64, n64) then
          fail (TruncatedData, SOME 4, "RIFF container declared size exceeds input length")
        else ()
      val stop =
        if IntInf.<= (declEnd64, n64) andalso IntInf.>= (declEnd64, IntInf.fromInt 12) then
          IntInf.toInt declEnd64
        else n
      val maxC = #maxChunks lim
      val maxFInf = IntInf.fromInt (#maxFileBytes lim)
      val countRef = ref 0

      fun walk (off, acc) =
        if off >= stop then List.rev acc
        else if stop - off < 8 then
          if strict then fail (TruncatedData, SOME off, "truncated RIFF chunk header")
          else List.rev acc
        else if !countRef >= maxC then
          fail (LimitExceeded, SOME off, "RIFF chunk count exceeds maxChunks")
        else
          let
            val () = countRef := !countRef + 1
            val tag = Binary.fourcc (v, off)
            val rawW = Binary.getU32 ord (v, off + 4)
            val sz64 = lookupDs64Size (#ds64 hdr, tag, rawW)
            val bodyOff = off + 8
            val rem = stop - bodyOff
            val szIntOpt =
              if IntInf.<= (sz64, maxFInf) then SOME (IntInf.toInt sz64)
              else NONE
            val () =
              case szIntOpt of
                NONE => fail (LimitExceeded, SOME (off + 4), "RIFF chunk '" ^ tag ^ "' size exceeds maxFileBytes")
              | SOME k =>
                  if strict andalso k > rem then
                    fail (TruncatedData, SOME (off + 4), "RIFF chunk '" ^ tag ^ "' extends past container end")
                  else ()
            val szInt = Option.valOf szIntOpt
            val avail = Int.min (szInt, Int.max (0, rem))
            val needsPad = (szInt mod 2) = 1
            val nextOff =
              if needsPad then
                if bodyOff + avail < stop then bodyOff + avail + 1
                else if strict andalso bodyOff + szInt = stop then
                  fail (InvalidChunk, SOME (bodyOff + avail), "missing alignment pad byte after odd-sized chunk '" ^ tag ^ "'")
                else bodyOff + avail
              else bodyOff + avail
            val () =
              if isContainerTag tag then
                validateContainers (lim, v, countRef, [(bodyOff, bodyOff + avail, containerOrder (ord, tag), 1)])
              else ()
            val view : chunk_view = {fourcc = tag, offset = bodyOff, length = avail, size64 = sz64}
          in
            walk (nextOff, view :: acc)
          end

      val views = walk (12, [])
    in
      (hdr, views)
    end

  fun parse (lim : limits) (v : Word8Vector.vector) : document =
    let
      val (hdr, views) = scanChunks lim v
      val maxCB = #maxChunkBytes lim
      val chunks =
        List.mapPartial (fn {fourcc, offset, length, ...} =>
          if #kind hdr = Rf64 andalso offset = 20 andalso fourcc = "ds64" then NONE
          else if length > maxCB then
            fail (LimitExceeded, SOME offset, "RIFF chunk '" ^ fourcc ^ "' exceeds maxChunkBytes")
          else SOME {fourcc = fourcc, data = subVec (v, offset, length)}) views
    in
      {kind = #kind hdr, formType = #formType hdr, ds64 = #ds64 hdr, chunks = chunks}
    end

  fun pushChunk (ord : Binary.order) (buf : ByteBuf.t, {fourcc, data} : raw_chunk) : unit =
    let
      val () = checkFourcc fourcc
      val len = Word8Vector.length data
      val () =
        if IntInf.> (IntInf.fromInt len, maxU32Inf) then
          fail (LimitExceeded, NONE, "RIFF chunk '" ^ fourcc ^ "' exceeds 32-bit size limit")
        else ()
    in
      ByteBuf.pushString (buf, fourcc);
      ByteBuf.pushU32 ord (buf, Word32.fromInt len);
      ByteBuf.pushBytes (buf, data);
      if len mod 2 = 1 then ByteBuf.pushByte (buf, 0wx00) else ()
    end

  fun encodeChunk (ord : Binary.order) (c : raw_chunk) : Word8Vector.vector =
    let val buf = ByteBuf.new (Word8Vector.length (#data c) + 9)
        val () = pushChunk ord (buf, c)
    in ByteBuf.toVector buf end

  fun encode ({kind, formType, ds64, chunks} : document) : Word8Vector.vector =
    let
      val () = checkFourcc formType
      val ord = byteOrder kind
      val magic = case kind of Riff32 => "RIFF" | Rifx32 => "RIFX" | Rf64 => "RF64"
      val buf = ByteBuf.new 256
      val () = (
        ByteBuf.pushString (buf, magic);
        ByteBuf.pushU32 ord (buf, 0w0);
        ByteBuf.pushString (buf, formType)
      )
      val ds64OffOpt =
        case kind of
          Rf64 =>
            let
              val d0 =
                case ds64 of
                  SOME d => d
                | NONE => {riffSize = zeroInf, dataSize = zeroInf, sampleCount = zeroInf, table = []}
              val pos = ByteBuf.length buf + 8
              val () = pushChunk ord (buf, encodeDs64 d0)
            in SOME (pos, d0) end
        | _ => NONE
      val dataSizeRef = ref zeroInf
      val () = List.app (fn c =>
        (if #fourcc c = "data" then dataSizeRef := IntInf.fromInt (Word8Vector.length (#data c)) else ();
         pushChunk ord (buf, c))) chunks
      val totalPayload = ByteBuf.length buf - 8
      val () =
        case ds64OffOpt of
          SOME (pos, d0) =>
            let
              val effRiff = if IntInf.> (#riffSize d0, zeroInf) then #riffSize d0 else IntInf.fromInt totalPayload
              val effData = if IntInf.> (#dataSize d0, zeroInf) then #dataSize d0 else !dataSizeRef
            in
              ByteBuf.setU32LE (buf, 4, maxU32);
              ByteBuf.setU64LE (buf, pos, effRiff);
              ByteBuf.setU64LE (buf, pos + 8, effData)
            end
        | NONE =>
            let
              val () =
                if IntInf.> (IntInf.fromInt totalPayload, maxU32Inf) then
                  fail (LimitExceeded, NONE, "RIFF32/RIFX32 container exceeds 32-bit size limit")
                else ()
            in
              case ord of
                Binary.LittleEndian => ByteBuf.setU32LE (buf, 4, Word32.fromInt totalPayload)
              | Binary.BigEndian => ByteBuf.setU32BE (buf, 4, Word32.fromInt totalPayload)
            end
    in
      ByteBuf.toVector buf
    end

  fun parseListChunks (lim : limits) (ord : Binary.order) (v : Word8Vector.vector) : string * raw_chunk list =
    let
      val () = validateLimits lim
      val () =
        if #maxDepth lim < 1 then
          fail (LimitExceeded, SOME 0, "LIST nesting depth 1 exceeds maxDepth 0")
        else ()
      val n = Word8Vector.length v
      val () =
        if n > #maxFileBytes lim then
          fail (LimitExceeded, SOME 0, "LIST payload exceeds maxFileBytes")
        else ()
      val () = if n < 4 then fail (TruncatedData, SOME 0, "LIST payload shorter than 4 bytes") else ()
      val ltype = Binary.fourcc (v, 0)
      val strict = #mode lim = Strict
      val maxC = #maxChunks lim
      val maxCB = #maxChunkBytes lim
      val countRef = ref 0
      fun lp (off, acc) =
        if off >= n then List.rev acc
        else if n - off < 8 then
          if strict then fail (TruncatedData, SOME off, "truncated LIST sub-chunk header")
          else List.rev acc
        else if !countRef >= maxC then
          fail (LimitExceeded, SOME off, "LIST sub-chunk count exceeds maxChunks")
        else
          let
            val () = countRef := !countRef + 1
            val tag = Binary.fourcc (v, off)
            val sz =
              case Binary.u32ToInt (Binary.getU32 ord (v, off + 4)) of
                SOME k =>
                  if k > maxCB then fail (LimitExceeded, SOME (off + 4), "LIST sub-chunk exceeds maxChunkBytes")
                  else k
              | NONE => fail (LimitExceeded, SOME (off + 4), "LIST sub-chunk length overflow")
            val bodyOff = off + 8
            val rem = n - bodyOff
            val () = if strict andalso sz > rem then fail (TruncatedData, SOME (off + 4), "truncated LIST sub-chunk '" ^ tag ^ "'") else ()
            val avail = Int.min (sz, Int.max (0, rem))
            val nextOff =
              if sz mod 2 = 1 then
                if bodyOff + avail < n then bodyOff + avail + 1
                else if strict andalso bodyOff + sz = n then
                  fail (InvalidChunk, SOME (bodyOff + avail), "missing alignment pad byte after odd-sized LIST sub-chunk '" ^ tag ^ "'")
                else bodyOff + avail
              else bodyOff + avail
            val () =
              if isContainerTag tag then
                validateContainers (lim, v, countRef, [(bodyOff, bodyOff + avail, containerOrder (ord, tag), 2)])
              else ()
          in lp (nextOff, {fourcc = tag, data = subVec (v, bodyOff, avail)} :: acc) end
    in (ltype, lp (4, [])) end

  fun encodeListChunk (ord : Binary.order) (listType : string, subChunks : raw_chunk list) : raw_chunk =
    let
      val () = checkFourcc listType
      val buf = ByteBuf.new 128
      val () = ByteBuf.pushString (buf, listType)
      val () = List.app (fn c => pushChunk ord (buf, c)) subChunks
      val () =
        if IntInf.> (IntInf.fromInt (ByteBuf.length buf), maxU32Inf) then
          fail (LimitExceeded, NONE, "LIST chunk payload exceeds 32-bit size limit")
        else ()
    in {fourcc = "LIST", data = ByteBuf.toVector buf} end

  fun decodeTextBytes (raw : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length raw
      fun trimNull i = if i > 0 andalso Word8Vector.sub (raw, i - 1) = 0wx00 then trimNull (i - 1) else i
      val trimmed = subVec (raw, 0, trimNull n)
    in
      Encoding.decodeBytes (Encoding.Utf8, trimmed)
      handle Encoding.EncodingError _ =>
        (Encoding.decodeBytesWith (Encoding.Windows1252, Encoding.Replace, trimmed)
         handle _ => Byte.bytesToString trimmed)
    end

  fun parseInfo (v : Word8Vector.vector) : info =
    let
      val (ltype, subs) = parseListChunks defaultLimits Binary.LittleEndian v
      val () = if ltype <> "INFO" then fail (InvalidChunk, SOME 0, "expected LIST type 'INFO', got '" ^ ltype ^ "'") else ()
      val name = ref (NONE : string option)
      val artist = ref (NONE : string option)
      val product = ref (NONE : string option)
      val created = ref (NONE : string option)
      val comment = ref (NONE : string option)
      val genre = ref (NONE : string option)
      val software = ref (NONE : string option)
      val copyright = ref (NONE : string option)
      val engineer = ref (NONE : string option)
      val technician = ref (NONE : string option)
      val source = ref (NONE : string option)
      val subject = ref (NONE : string option)
      val keywords = ref (NONE : string option)
      val medium = ref (NONE : string option)
      val track = ref (NONE : string option)
      val commissioned = ref (NONE : string option)
      val extraRev = ref ([] : (string * string) list)
      val () = List.app (fn {fourcc, data} =>
        let val s = decodeTextBytes data
        in
          case fourcc of
            "INAM" => name := SOME s
          | "IART" => artist := SOME s
          | "IPRD" => product := SOME s
          | "ICRD" => created := SOME s
          | "ICMT" => comment := SOME s
          | "IGNR" => genre := SOME s
          | "ISFT" => software := SOME s
          | "ICOP" => copyright := SOME s
          | "IENG" => engineer := SOME s
          | "ITCH" => technician := SOME s
          | "ISRC" => source := SOME s
          | "ISBJ" => subject := SOME s
          | "IKEY" => keywords := SOME s
          | "IMED" => medium := SOME s
          | "ITRK" => track := SOME s
          | "IPRT" => track := SOME s
          | "ICMS" => commissioned := SOME s
          | _ => extraRev := (fourcc, s) :: !extraRev
        end) subs
    in
      {name = !name, artist = !artist, product = !product, created = !created,
       comment = !comment, genre = !genre, software = !software, copyright = !copyright,
       engineer = !engineer, technician = !technician, source = !source, subject = !subject,
       keywords = !keywords, medium = !medium, track = !track, commissioned = !commissioned,
       extra = List.rev (!extraRev)}
    end

  fun encodeInfo (i : info) : raw_chunk option =
    let
      fun opt (k, NONE) = [] | opt (k, SOME s) = [(k, s)]
      val pairs =
        opt ("INAM", #name i)
        @ opt ("IART", #artist i)
        @ opt ("IPRD", #product i)
        @ opt ("ICRD", #created i)
        @ opt ("ICMT", #comment i)
        @ opt ("IGNR", #genre i)
        @ opt ("ISFT", #software i)
        @ opt ("ICOP", #copyright i)
        @ opt ("IENG", #engineer i)
        @ opt ("ITCH", #technician i)
        @ opt ("ISRC", #source i)
        @ opt ("ISBJ", #subject i)
        @ opt ("IKEY", #keywords i)
        @ opt ("IMED", #medium i)
        @ opt ("ITRK", #track i)
        @ opt ("ICMS", #commissioned i)
        @ #extra i
    in
      if null pairs then NONE
      else
        let
          val subs = List.map (fn (k, s) => {fourcc = k, data = Byte.stringToBytes (s ^ "\000")}) pairs
        in SOME (encodeListChunk Binary.LittleEndian ("INFO", subs)) end
    end

  fun findChunk (tag, cs) = List.find (fn {fourcc, ...} => fourcc = tag) cs
  fun findChunks (tag, cs) = List.filter (fn {fourcc, ...} => fourcc = tag) cs

  fun replaceChunk (c, []) = [c]
    | replaceChunk (c, x :: xs) =
        if #fourcc x = #fourcc c then c :: xs
        else x :: replaceChunk (c, xs)

  fun removeChunks (tag, cs) = List.filter (fn {fourcc, ...} => fourcc <> tag) cs
  fun appendChunk (c, cs) = cs @ [c]
end
