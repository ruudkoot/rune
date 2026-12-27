(* Implements: ASN1_STREAM *)
structure Asn1Stream :> ASN1_STREAM =
struct
  datatype length_form =
      Definite of int
    | Indefinite

  datatype event =
      StartConstructed of {tag : Asn1Tag.tag, length : length_form}
    | EndConstructed of {tag : Asn1Tag.tag}
    | Primitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector}
    | PrimitiveChunk of {tag : Asn1Tag.tag, bytes : Word8Vector.vector, final : bool}
    | PemStart of {label : string, headers : (string * string) list}
    | PemEnd of {label : string}

  val primStreamThreshold = 16384
  val zero = IntInf.fromInt 0
  val thirtyOne = IntInf.fromInt 31
  val base128 = IntInf.fromInt 128

  type frame = {
    tag : Asn1Tag.tag,
    endOffset : int option, (* SOME endByte for definite, NONE for indefinite *)
    children : int
  }

  datatype state =
      ExpectTag
    | ReadHighTag of {
        startOff : int,
        cls : Asn1Tag.tag_class,
        constructed : bool,
        acc : IntInf.int,
        octets : int
      }
    | ReadLenFirst of {startOff : int, tag : Asn1Tag.tag}
    | ReadLenLong of {
        startOff : int,
        tag : Asn1Tag.tag,
        totalOctets : int,
        readOctets : int,
        acc : IntInf.int
      }
    | ReadEocSecond of {startOff : int}
    | ReadPrimSmall of {
        startOff : int,
        tag : Asn1Tag.tag,
        totalLen : int,
        remaining : int,
        chunksRev : Word8Vector.vector list
      }
    | ReadPrimLarge of {
        startOff : int,
        tag : Asn1Tag.tag,
        remaining : int,
        accChunksRev : Word8Vector.vector list,
        accBytes : int
      }

  type push_decoder = {
    cfg : Asn1Config.config,
    multiTop : bool,
    offset : int,
    topCount : int,
    frames : frame list,
    state : state
  }

  fun fail (cfg, cat, code, msg, off) =
    raise Asn1Pos.Asn1Error {
      category = cat,
      code = code,
      message = msg,
      span = Asn1Pos.byteSpan (Asn1Config.sourceNameOf cfg, off, 1),
      context = NONE
    }

  fun isDer cfg = Asn1Config.ruleOf cfg = Asn1Config.Der
  fun isCer cfg = Asn1Config.ruleOf cfg = Asn1Config.Cer

  fun decodeClass b =
    case Word8.toInt (Word8.>> (b, 0w6)) of
        0 => Asn1Tag.Universal
      | 1 => Asn1Tag.Application
      | 2 => Asn1Tag.Context
      | _ => Asn1Tag.Private

  fun checkInputLimit (cfg, off) =
    case #maxInputBytes (Asn1Config.limitsOf cfg) of
        SOME lim =>
          if off > lim then
            fail (cfg, Asn1Pos.Limit, "E_MAX_INPUT", "input size exceeds maxInputBytes", off)
          else ()
      | NONE => ()

  fun checkDepthLimit (cfg, depth, off) =
    case #maxDepth (Asn1Config.limitsOf cfg) of
        SOME lim =>
          if depth > lim then
            fail (cfg, Asn1Pos.Limit, "E_MAX_DEPTH", "nesting depth exceeds maxDepth", off)
          else ()
      | NONE => ()

  fun checkChildrenLimit (cfg, cnt, off) =
    case #maxChildren (Asn1Config.limitsOf cfg) of
        SOME lim =>
          if cnt > lim then
            fail (cfg, Asn1Pos.Limit, "E_MAX_CHILDREN", "container children exceed maxChildren", off)
          else ()
      | NONE => ()

  fun checkLengthLimit (cfg, len, off) =
    case #maxLengthBytes (Asn1Config.limitsOf cfg) of
        SOME lim =>
          if len > lim then
            fail (cfg, Asn1Pos.Limit, "E_MAX_LENGTH", "TLV content length exceeds maxLengthBytes", off)
          else ()
      | NONE => ()

  fun closeDefiniteFrames (cfg, off, frames, evsRev) =
    case frames of
        ({tag, endOffset = SOME eo, ...} :: rest) =>
          if off = eo then
            let
              val ev = (EndConstructed {tag = tag}, Asn1Pos.byteSpan (Asn1Config.sourceNameOf cfg, off, 0))
            in
              closeDefiniteFrames (cfg, off, rest, ev :: evsRev)
            end
          else if off > eo then
            fail (cfg, Asn1Pos.Length, "E_CHILD_OVERRUN", "child TLV overruns enclosing definite length", off)
          else (frames, evsRev)
      | _ => (frames, evsRev)

  fun bumpParentChild (cfg, frames, off) =
    case frames of
        [] => []
      | ({tag, endOffset, children} :: rest) =>
          let
            val c' = children + 1
            val () = checkChildrenLimit (cfg, c', off)
          in
            {tag = tag, endOffset = endOffset, children = c'} :: rest
          end

  fun checkFitsEnclosing (cfg, frames, contentEnd, off) =
    case frames of
        ({endOffset = SOME eo, ...} :: _) =>
          if contentEnd > eo then
            fail (cfg, Asn1Pos.Length, "E_CHILD_OVERRUN", "TLV length exceeds enclosing container boundary", off)
          else ()
      | _ => ()

  fun makePush (cfg, multiTop) : push_decoder = {
    cfg = cfg,
    multiTop = multiTop,
    offset = 0,
    topCount = 0,
    frames = [],
    state = ExpectTag
  }

  fun pushDecoder cfg = makePush (cfg, Asn1Config.trailingOf cfg = Asn1Config.AllowTrailing)

  fun startDefiniteValue (cfg, multiTop, startOff, tag, len, curOff, topCount, frames, evsRev) =
    let
      val () = checkLengthLimit (cfg, len, startOff)
      val contentEnd = curOff + len
      val () = checkFitsEnclosing (cfg, frames, contentEnd, startOff)
      val frames' = bumpParentChild (cfg, frames, startOff)
      val topCount' = if null frames then topCount + 1 else topCount
      val sp = Asn1Pos.byteSpan (Asn1Config.sourceNameOf cfg, startOff, curOff - startOff + len)
    in
      if #constructed tag then
        let
          val () =
            if isCer cfg then
              fail (cfg, Asn1Pos.Canonical, "E_CER_DEF_CONSTRUCTED",
                    "CER requires indefinite length on constructed encodings", startOff)
            else ()
          val () = checkDepthLimit (cfg, length frames' + 1, startOff)
          val ev = (StartConstructed {tag = tag, length = Definite len}, sp)
          val f : frame = {tag = tag, endOffset = SOME contentEnd, children = 0}
          val (frames'', evsRev') = closeDefiniteFrames (cfg, curOff, f :: frames', ev :: evsRev)
        in
          ({cfg = cfg, multiTop = multiTop, offset = curOff, topCount = topCount',
            frames = frames'', state = ExpectTag}, evsRev')
        end
      else if len = 0 then
        let
          val ev = (Primitive {tag = tag, bytes = Word8Vector.fromList []}, sp)
          val (frames'', evsRev') = closeDefiniteFrames (cfg, curOff, frames', ev :: evsRev)
        in
          ({cfg = cfg, multiTop = multiTop, offset = curOff, topCount = topCount',
            frames = frames'', state = ExpectTag}, evsRev')
        end
      else if len <= primStreamThreshold then
        ({cfg = cfg, multiTop = multiTop, offset = curOff, topCount = topCount',
          frames = frames',
          state = ReadPrimSmall {startOff = startOff, tag = tag, totalLen = len,
                                 remaining = len, chunksRev = []}}, evsRev)
      else
        ({cfg = cfg, multiTop = multiTop, offset = curOff, topCount = topCount',
          frames = frames',
          state = ReadPrimLarge {startOff = startOff, tag = tag, remaining = len,
                                 accChunksRev = [], accBytes = 0}}, evsRev)
    end

  fun feed (d0 : push_decoder, slice : Word8VectorSlice.slice) =
    let
      val (vec, base, slen) = Word8VectorSlice.base slice
      val endIdx = base + slen
      fun step (d as {cfg, multiTop, offset, topCount, frames, state} : push_decoder, i, evsRev) =
        if i >= endIdx then (List.rev evsRev, d)
        else
          case state of
              ReadPrimSmall {startOff, tag, totalLen, remaining, chunksRev} =>
                let
                  val take = Int.min (remaining, endIdx - i)
                  val piece = Asn1Util.sliceBytes (vec, i, take)
                  val off' = offset + take
                  val () = checkInputLimit (cfg, off')
                  val rem' = remaining - take
                  val chunks' = piece :: chunksRev
                in
                  if rem' = 0 then
                    let
                      val full =
                        case chunks' of
                            [one] => one
                          | _ => Word8Vector.concat (List.rev chunks')
                      val sp = Asn1Pos.byteSpan (Asn1Config.sourceNameOf cfg, startOff, off' - startOff)
                      val ev = (Primitive {tag = tag, bytes = full}, sp)
                      val (frames', evsRev') = closeDefiniteFrames (cfg, off', frames, ev :: evsRev)
                    in
                      step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                             frames = frames', state = ExpectTag}, i + take, evsRev')
                    end
                  else
                    step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                           frames = frames,
                           state = ReadPrimSmall {startOff = startOff, tag = tag, totalLen = totalLen,
                                                  remaining = rem', chunksRev = chunks'}},
                          i + take, evsRev)
                end
            | ReadPrimLarge {startOff, tag, remaining, accChunksRev, accBytes} =>
                let
                  val avail = endIdx - i
                  val room = primStreamThreshold - accBytes
                  val take = Int.min (remaining, Int.min (avail, Int.max (1, room)))
                  val piece = Asn1Util.sliceBytes (vec, i, take)
                  val off' = offset + take
                  val () = checkInputLimit (cfg, off')
                  val rem' = remaining - take
                  val accB' = accBytes + take
                  val chunks' = piece :: accChunksRev
                in
                  if rem' = 0 orelse accB' >= primStreamThreshold then
                    let
                      val chunkVec =
                        case chunks' of
                            [one] => one
                          | _ => Word8Vector.concat (List.rev chunks')
                      val isFin = rem' = 0
                      val sp = Asn1Pos.byteSpan (Asn1Config.sourceNameOf cfg, startOff, off' - startOff)
                      val ev = (PrimitiveChunk {tag = tag, bytes = chunkVec, final = isFin}, sp)
                    in
                      if isFin then
                        let
                          val (frames', evsRev') = closeDefiniteFrames (cfg, off', frames, ev :: evsRev)
                        in
                          step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                 frames = frames', state = ExpectTag}, i + take, evsRev')
                        end
                      else
                        step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                               frames = frames,
                               state = ReadPrimLarge {startOff = startOff, tag = tag, remaining = rem',
                                                      accChunksRev = [], accBytes = 0}},
                              i + take, ev :: evsRev)
                    end
                  else
                    step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                           frames = frames,
                           state = ReadPrimLarge {startOff = startOff, tag = tag, remaining = rem',
                                                  accChunksRev = chunks', accBytes = accB'}},
                          i + take, evsRev)
                end
            | _ =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val off' = offset + 1
                  val () = checkInputLimit (cfg, off')
                in
                  case state of
                      ExpectTag =>
                        if null frames andalso topCount > 0 andalso not multiTop then
                          fail (cfg, Asn1Pos.Content, "E_TRAILING_BYTES",
                                "trailing bytes after top-level ASN.1 value", offset)
                        else if b = 0wx00 then
                          (case frames of
                               ({endOffset = NONE, ...} :: _) =>
                                 step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                        frames = frames, state = ReadEocSecond {startOff = offset}},
                                       i + 1, evsRev)
                             | _ =>
                                 (* Tag UNIVERSAL 0 is reserved for EOC in BER/DER/CER. *)
                                 fail (cfg, Asn1Pos.Indefinite, "E_UNEXPECTED_EOC",
                                       "unexpected EOC (0x00) outside indefinite-length container", offset))
                        else if b = 0wx20 then
                          fail (cfg, Asn1Pos.Tag, "E_TAG_ZERO",
                                "UNIVERSAL 0 constructed tag is reserved and forbidden", offset)
                        else
                          let
                            val () = checkFitsEnclosing (cfg, frames, off', offset)
                            val cls = decodeClass b
                            val constructed = Word8.andb (b, 0wx20) <> 0wx00
                            val low = Word8.toInt (Word8.andb (b, 0wx1F))
                          in
                            if low < 31 then
                              let val tag : Asn1Tag.tag = {tagClass = cls, constructed = constructed,
                                                           number = IntInf.fromInt low}
                              in
                                step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                       frames = frames, state = ReadLenFirst {startOff = offset, tag = tag}},
                                      i + 1, evsRev)
                              end
                            else
                              step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                     frames = frames,
                                     state = ReadHighTag {startOff = offset, cls = cls,
                                                          constructed = constructed, acc = zero, octets = 0}},
                                    i + 1, evsRev)
                          end
                    | ReadEocSecond {startOff} =>
                        if b <> 0wx00 then
                          fail (cfg, Asn1Pos.Indefinite, "E_BAD_EOC",
                                "malformed EOC marker (expected 0x00 0x00)", offset)
                        else
                          (case frames of
                               ({tag, endOffset = NONE, ...} :: rest) =>
                                 let
                                   val sp = Asn1Pos.byteSpan (Asn1Config.sourceNameOf cfg, startOff, 2)
                                   val ev = (EndConstructed {tag = tag}, sp)
                                   val (frames', evsRev') = closeDefiniteFrames (cfg, off', rest, ev :: evsRev)
                                 in
                                   step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                          frames = frames', state = ExpectTag}, i + 1, evsRev')
                                 end
                             | _ => fail (cfg, Asn1Pos.Indefinite, "E_UNEXPECTED_EOC",
                                          "unexpected EOC outside indefinite container", startOff))
                    | ReadHighTag {startOff, cls, constructed, acc, octets} =>
                        let
                          val () = checkFitsEnclosing (cfg, frames, off', offset)
                          val () =
                            if octets = 0 andalso b = 0wx80 then
                              fail (cfg, Asn1Pos.Tag, "E_TAG_NONMIN",
                                    "non-minimal high-tag-number with leading 0x80", offset)
                            else if octets >= 16 then
                              fail (cfg, Asn1Pos.Limit, "E_TAG_HUGE",
                                    "high-tag-number exceeds 16 octets", offset)
                            else ()
                          val v = Word8.toInt (Word8.andb (b, 0wx7F))
                          val acc' = IntInf.+ (IntInf.* (acc, base128), IntInf.fromInt v)
                        in
                          if Word8.andb (b, 0wx80) <> 0wx00 then
                            step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                   frames = frames,
                                   state = ReadHighTag {startOff = startOff, cls = cls,
                                                        constructed = constructed, acc = acc',
                                                        octets = octets + 1}}, i + 1, evsRev)
                          else if IntInf.< (acc', thirtyOne) then
                            fail (cfg, Asn1Pos.Tag, "E_TAG_NONMIN",
                                  "tag number < 31 encoded in long form", startOff)
                          else
                            let val tag : Asn1Tag.tag = {tagClass = cls, constructed = constructed, number = acc'}
                            in
                              step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                     frames = frames, state = ReadLenFirst {startOff = startOff, tag = tag}},
                                    i + 1, evsRev)
                            end
                        end
                    | ReadLenFirst {startOff, tag} =>
                        let val () = checkFitsEnclosing (cfg, frames, off', offset)
                        in
                        if b = 0wxFF then
                          fail (cfg, Asn1Pos.Length, "E_LEN_RESERVED",
                                "reserved length octet 0xFF is forbidden", offset)
                        else if b = 0wx80 then
                          let
                            val () =
                              if isDer cfg then
                                fail (cfg, Asn1Pos.Canonical, "E_DER_INDEF",
                                      "indefinite length (0x80) is forbidden in DER", offset)
                              else if not (#constructed tag) then
                                fail (cfg, Asn1Pos.Indefinite, "E_PRIM_INDEF",
                                      "indefinite length is forbidden on primitive encodings", offset)
                              else ()
                            val () = checkFitsEnclosing (cfg, frames, off' + 2, startOff)
                            val frames' = bumpParentChild (cfg, frames, startOff)
                            val topCount' = if null frames then topCount + 1 else topCount
                            val () = checkDepthLimit (cfg, length frames' + 1, startOff)
                            val sp = Asn1Pos.byteSpan (Asn1Config.sourceNameOf cfg, startOff, off' - startOff)
                            val ev = (StartConstructed {tag = tag, length = Indefinite}, sp)
                            val f : frame = {tag = tag, endOffset = NONE, children = 0}
                          in
                            step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount',
                                   frames = f :: frames', state = ExpectTag}, i + 1, ev :: evsRev)
                          end
                        else if Word8.andb (b, 0wx80) = 0wx00 then
                          let
                            val len = Word8.toInt b
                            val (d', evsRev') =
                              startDefiniteValue (cfg, multiTop, startOff, tag, len, off', topCount, frames, evsRev)
                          in
                            step (d', i + 1, evsRev')
                          end
                        else
                          let
                            val nOcts = Word8.toInt (Word8.andb (b, 0wx7F))
                            val () =
                              if nOcts > 8 then
                                fail (cfg, Asn1Pos.Limit, "E_LEN_OVERFLOW",
                                      "length field exceeds 8 octets", offset)
                              else ()
                          in
                            step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                   frames = frames,
                                   state = ReadLenLong {startOff = startOff, tag = tag,
                                                        totalOctets = nOcts, readOctets = 0, acc = zero}},
                                  i + 1, evsRev)
                          end
                        end
                    | ReadLenLong {startOff, tag, totalOctets, readOctets, acc} =>
                        let
                          val () = checkFitsEnclosing (cfg, frames, off', offset)
                          val () =
                            if readOctets = 0 andalso b = 0wx00 andalso (isDer cfg orelse isCer cfg) then
                              fail (cfg, Asn1Pos.Canonical, "E_LEN_NONMIN",
                                    "non-minimal long length with leading 0x00", offset)
                            else ()
                          val acc' = IntInf.+ (IntInf.* (acc, IntInf.fromInt 256), IntInf.fromInt (Word8.toInt b))
                          val ro' = readOctets + 1
                        in
                          if ro' < totalOctets then
                            step ({cfg = cfg, multiTop = multiTop, offset = off', topCount = topCount,
                                   frames = frames,
                                   state = ReadLenLong {startOff = startOff, tag = tag,
                                                        totalOctets = totalOctets, readOctets = ro', acc = acc'}},
                                  i + 1, evsRev)
                          else
                            let
                              val () =
                                if IntInf.< (acc', IntInf.fromInt 128) andalso (isDer cfg orelse isCer cfg) then
                                  fail (cfg, Asn1Pos.Canonical, "E_LEN_NONMIN",
                                        "length < 128 encoded in long form", startOff)
                                else ()
                              val maxAllowedInt = IntInf.fromInt 1073741823
                              val () =
                                if IntInf.> (acc', maxAllowedInt) then
                                  fail (cfg, Asn1Pos.Limit, "E_MAX_LENGTH",
                                        "claimed TLV length exceeds supported integer bound", startOff)
                                else ()
                              val len = IntInf.toInt acc'
                              val (d', evsRev') =
                                startDefiniteValue (cfg, multiTop, startOff, tag, len, off', topCount, frames, evsRev)
                            in
                              step (d', i + 1, evsRev')
                            end
                        end
                    | ReadPrimSmall _ => (List.rev evsRev, d)
                    | ReadPrimLarge _ => (List.rev evsRev, d)
                end
    in
      step (d0, base, [])
    end

  fun finishPush ({cfg, offset, topCount, frames, state, ...} : push_decoder) =
    case state of
        ExpectTag =>
          if not (null frames) then
            fail (cfg, Asn1Pos.Length, "E_UNCLOSED_CONTAINER",
                  "unexpected EOF inside open constructed ASN.1 container", offset)
          else if topCount = 0 then
            fail (cfg, Asn1Pos.Content, "E_EMPTY_INPUT", "empty ASN.1 input", offset)
          else []
      | _ =>
          fail (cfg, Asn1Pos.Content, "E_TRUNCATED", "unexpected EOF mid-TLV", offset)

  (* ---- Pull Reader ---- *)

  type pem_block_state = {
    label : string,
    startSpan : Asn1Pos.span,
    headersRev : (string * string) list,
    emittedStart : bool,
    seenBody : bool,
    seenPad : bool,
    prevLineLen : int option,
    dec : push_decoder,
    carry : string
  }

  datatype reader_src =
      ByteSource of {
        pb : PullBuf.t,
        dec : push_decoder ref,
        finished : bool ref
      }
    | PemSource of {
        cfg : Asn1Config.config,
        ins : TextIO.instream,
        lineNo : int ref,
        bytesRead : int ref,
        blocksSeen : int ref,
        inBlock : pem_block_state option ref,
        eof : bool ref
      }

  type reader = {
    src : reader_src,
    queue : (event * Asn1Pos.span) list ref
  }

  fun fromChunks cfg nextChunk : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (Asn1Config.limitsOf cfg))
      val pb = PullBuf.fromChunks {nextChunk = nextChunk, maxBytes = maxB}
    in
      {src = ByteSource {pb = pb, dec = ref (makePush (cfg, true)), finished = ref false},
       queue = ref []}
    end

  fun fromBytes cfg bv : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (Asn1Config.limitsOf cfg))
      val sent = ref false
      val multi = Asn1Config.trailingOf cfg = Asn1Config.AllowTrailing
      fun nextC () =
        if !sent then NONE
        else (sent := true; if Word8Vector.length bv = 0 then NONE else SOME (Word8VectorSlice.full bv))
      val pb = PullBuf.fromChunks {nextChunk = nextC, maxBytes = maxB}
    in
      {src = ByteSource {pb = pb, dec = ref (makePush (cfg, multi)), finished = ref false},
       queue = ref []}
    end

  fun fromBinStream cfg ins : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (Asn1Config.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = maxB}
    in
      {src = ByteSource {pb = pb, dec = ref (makePush (cfg, true)), finished = ref false},
       queue = ref []}
    end

  fun stripCrLf s =
    let
      val n = size s
      val n1 = if n > 0 andalso String.sub (s, n - 1) = #"\n" then n - 1 else n
      val n2 = if n1 > 0 andalso String.sub (s, n1 - 1) = #"\r" then n1 - 1 else n1
    in
      String.substring (s, 0, n2)
    end

  fun parseBeginLine line =
    if Ascii.startsWith {prefix = "-----BEGIN ", text = line}
       andalso Ascii.endsWith {suffix = "-----", text = line}
       andalso size line > 16
    then SOME (String.substring (line, 11, size line - 16))
    else NONE

  fun parseEndLine line =
    if Ascii.startsWith {prefix = "-----END ", text = line}
       andalso Ascii.endsWith {suffix = "-----", text = line}
       andalso size line > 14
    then SOME (String.substring (line, 9, size line - 14))
    else NONE

  fun fromPemStream cfg ins : reader = {
    src = PemSource {cfg = cfg, ins = ins, lineNo = ref 0, bytesRead = ref 0, blocksSeen = ref 0,
                     inBlock = ref NONE, eof = ref false},
    queue = ref []
  }

  fun pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue) =
    if !eof then ()
    else
      case TextIO.inputLine ins of
          NONE =>
            (eof := true;
             case !inBlock of
                 NONE => ()
               | SOME {label, ...} =>
                   fail (cfg, Asn1Pos.Pem, "E_PEM_UNCLOSED",
                         "unterminated PEM block '" ^ label ^ "'", 0))
        | SOME rawLine =>
            let
              val () = lineNo := !lineNo + 1
              val () = bytesRead := !bytesRead + size rawLine
              val () = checkInputLimit (cfg, !bytesRead)
              val line = stripCrLf rawLine
              val trimmed = Ascii.trim line
              val strictPem = Asn1Config.pemModeOf cfg = Asn1Config.PemStrict
              val pos : Asn1Pos.pos = {byteOffset = IntInf.fromInt (!bytesRead), bitOffset = 0, line = !lineNo, column = 1}
              val sp : Asn1Pos.span = {source = Asn1Config.sourceNameOf cfg, startPos = pos, endPos = pos}
            in
              case !inBlock of
                  NONE =>
                    (case parseBeginLine trimmed of
                         NONE => pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue)
                       | SOME label =>
                           let
                             val () =
                               if strictPem andalso trimmed <> line then
                                 fail (cfg, Asn1Pos.Pem, "E_PEM_WS",
                                       "strict RFC 7468 forbids whitespace around BEGIN line", !bytesRead)
                               else ()
                             val () = Asn1Util.pemValidateLabel (label, !lineNo)
                             val () = blocksSeen := !blocksSeen + 1
                             val () =
                               case #maxPemBlocks (Asn1Config.limitsOf cfg) of
                                   SOME lim =>
                                     if !blocksSeen > lim then
                                       fail (cfg, Asn1Pos.Limit, "E_MAX_PEM_BLOCKS",
                                             "PEM block count exceeds maxPemBlocks", !bytesRead)
                                     else ()
                                 | NONE => ()
                             val dec = makePush (cfg, false)
                           in
                             if strictPem then
                               (inBlock := SOME {
                                  label = label, startSpan = sp, headersRev = [],
                                  emittedStart = true, seenBody = false, seenPad = false,
                                  prevLineLen = NONE, dec = dec, carry = ""
                                };
                                queue := [(PemStart {label = label, headers = []}, sp)])
                             else
                               (inBlock := SOME {
                                  label = label, startSpan = sp, headersRev = [],
                                  emittedStart = false, seenBody = false, seenPad = false,
                                  prevLineLen = NONE, dec = dec, carry = ""
                                };
                                pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue))
                           end)
                | SOME {label, startSpan, headersRev, emittedStart, seenBody, seenPad, prevLineLen, dec, carry} =>
                    let
                      fun emitStartPrefix () =
                        if emittedStart then []
                        else [(PemStart {label = label, headers = List.rev headersRev}, startSpan)]
                    in
                      case parseEndLine trimmed of
                          SOME endLbl =>
                            let
                              val () =
                                if strictPem andalso trimmed <> line then
                                  fail (cfg, Asn1Pos.Pem, "E_PEM_WS",
                                        "strict RFC 7468 forbids whitespace around END line", !bytesRead)
                                else if endLbl <> label then
                                  fail (cfg, Asn1Pos.Pem, "E_PEM_LABEL_MISMATCH",
                                        "mismatched PEM END label '" ^ endLbl ^ "' (expected '" ^ label ^ "')", !bytesRead)
                                else ()
                              val () =
                                if strictPem then
                                  case prevLineLen of
                                      SOME plen =>
                                        if plen > 64 then
                                          fail (cfg, Asn1Pos.Pem, "E_PEM_LINE_WIDTH",
                                                "strict RFC 7468 final Base64 line exceeds 64 chars", !bytesRead)
                                        else ()
                                    | NONE => ()
                                else ()
                              val (evs1, dec1) =
                                if carry = "" then ([], dec)
                                else
                                  case Base64.decodeWith Base64.standardStrict carry of
                                      NONE => fail (cfg, Asn1Pos.Pem, "E_PEM_B64",
                                                    "invalid Base64 in PEM block '" ^ label ^ "'", !bytesRead)
                                    | SOME bv => feed (dec, Word8VectorSlice.full bv)
                              val evs2 = finishPush dec1
                              val () = inBlock := NONE
                              val () = queue := emitStartPrefix () @ evs1 @ evs2 @ [(PemEnd {label = label}, sp)]
                            in () end
                        | NONE =>
                            if trimmed = "" then
                              if strictPem then
                                fail (cfg, Asn1Pos.Pem, "E_PEM_BLANK",
                                      "blank line inside strict RFC 7468 PEM body", !bytesRead)
                              else
                                (inBlock := SOME {
                                   label = label, startSpan = startSpan, headersRev = headersRev,
                                   emittedStart = emittedStart, seenBody = true, seenPad = seenPad,
                                   prevLineLen = prevLineLen, dec = dec, carry = carry
                                 };
                                 pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue))
                            else if not seenBody andalso String.isSubstring ":" trimmed then
                              if strictPem then
                                fail (cfg, Asn1Pos.Pem, "E_PEM_HEADER",
                                      "strict RFC 7468 forbids legacy encapsulation headers", !bytesRead)
                              else
                                (case Asn1Util.pemParseHeaderLine trimmed of
                                     SOME kv =>
                                       (inBlock := SOME {
                                          label = label, startSpan = startSpan, headersRev = kv :: headersRev,
                                          emittedStart = emittedStart, seenBody = false, seenPad = seenPad,
                                          prevLineLen = prevLineLen, dec = dec, carry = carry
                                        };
                                        pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue))
                                   | NONE =>
                                       fail (cfg, Asn1Pos.Pem, "E_PEM_HEADER",
                                             "malformed PEM header line", !bytesRead))
                            else
                              let
                                val () =
                                  if strictPem andalso trimmed <> line then
                                    fail (cfg, Asn1Pos.Pem, "E_PEM_WS",
                                          "strict RFC 7468 forbids whitespace on Base64 line", !bytesRead)
                                  else ()
                                val () =
                                  if seenPad then
                                    fail (cfg, Asn1Pos.Pem, "E_PEM_PAD",
                                          "unexpected Base64 data after '=' padding", !bytesRead)
                                  else ()
                                val () =
                                  if strictPem then
                                    case prevLineLen of
                                        SOME plen =>
                                          if plen <> 64 then
                                            fail (cfg, Asn1Pos.Pem, "E_PEM_LINE_WIDTH",
                                                  "strict RFC 7468 non-final Base64 line must be 64 chars", !bytesRead)
                                          else ()
                                      | NONE => ()
                                  else ()
                                val combined = carry ^ trimmed
                                val n = size combined
                                val fullGroups = (n div 4) * 4
                                val toDec = String.substring (combined, 0, fullGroups)
                                val rem = String.substring (combined, fullGroups, n - fullGroups)
                                val lineHasPad = String.isSubstring "=" toDec
                                val () =
                                  if lineHasPad andalso rem <> "" then
                                    fail (cfg, Asn1Pos.Pem, "E_PEM_PAD",
                                          "unexpected trailing Base64 characters after '=' padding", !bytesRead)
                                  else ()
                                val startEvs = emitStartPrefix ()
                              in
                                if fullGroups = 0 then
                                  let
                                    val () = inBlock := SOME {
                                      label = label, startSpan = startSpan, headersRev = headersRev,
                                      emittedStart = true, seenBody = true, seenPad = seenPad,
                                      prevLineLen = SOME (size trimmed), dec = dec, carry = rem
                                    }
                                  in
                                    if null startEvs then
                                      pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue)
                                    else queue := startEvs
                                  end
                                else
                                  case Base64.decodeWith Base64.standardStrict toDec of
                                      NONE =>
                                        fail (cfg, Asn1Pos.Pem, "E_PEM_B64",
                                              "invalid Base64 line in PEM block '" ^ label ^ "'", !bytesRead)
                                    | SOME bv =>
                                        let
                                          val (evs, dec') = feed (dec, Word8VectorSlice.full bv)
                                          val () = inBlock := SOME {
                                            label = label, startSpan = startSpan, headersRev = headersRev,
                                            emittedStart = true, seenBody = true, seenPad = lineHasPad,
                                            prevLineLen = SOME (size trimmed), dec = dec', carry = rem
                                          }
                                          val allEvs = startEvs @ evs
                                        in
                                          if null allEvs then
                                            pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue)
                                          else queue := allEvs
                                        end
                              end
                    end
            end

  fun next (r as {src, queue} : reader) =
    case !queue of
        ev :: rest => (queue := rest; SOME ev)
      | [] =>
          (case src of
               ByteSource {pb, dec, finished} =>
                 if !finished then NONE
                 else
                   let
                     val chunk =
                       (PullBuf.takeUpTo (pb, 16384))
                       handle PullBuf.StreamLimitExceeded _ =>
                         fail (#cfg (!dec), Asn1Pos.Limit, "E_MAX_INPUT",
                               "input size exceeds maxInputBytes", #offset (!dec))
                   in
                     if Word8Vector.length chunk = 0 then
                       let
                         val () = finished := true
                         val evs =
                           if #topCount (!dec) = 0 andalso #multiTop (!dec) andalso #offset (!dec) = 0 then []
                           else finishPush (!dec)
                       in
                         case evs of
                             [] => NONE
                           | ev :: rest => (queue := rest; SOME ev)
                       end
                     else
                       let
                         val (evs, dec') = feed (!dec, Word8VectorSlice.full chunk)
                         val () = dec := dec'
                       in
                         case evs of
                             [] => next r
                           | ev :: rest => (queue := rest; SOME ev)
                       end
                   end
             | PemSource {cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof} =>
                 (pumpPem (cfg, ins, lineNo, bytesRead, blocksSeen, inBlock, eof, queue);
                  case !queue of
                      ev :: rest => (queue := rest; SOME ev)
                    | [] => NONE))

  fun fold f init r =
    let
      fun loop acc =
        case next r of
            NONE => acc
          | SOME (ev, sp) => loop (f (ev, sp, acc))
    in
      loop init
    end

  fun app f r =
    let
      fun loop () =
        case next r of
            NONE => ()
          | SOME (ev, sp) => (f (ev, sp); loop ())
    in
      loop ()
    end

  fun toList r = List.rev (fold (fn (ev, sp, acc) => (ev, sp) :: acc) [] r)

  (* ---- Symmetric Streaming Writer ---- *)

  datatype writer_frame =
      WIndef of Asn1Tag.tag
    | WDef of {tag : Asn1Tag.tag, buf : ByteBuf.t}

  type writer = {
    cfg : Asn1Config.config,
    sink : Word8Vector.vector -> unit,
    stack : writer_frame list ref,
    primAcc : {tag : Asn1Tag.tag, buf : ByteBuf.t} option ref
  }

  fun writerToSink cfg sink : writer = {
    cfg = cfg,
    sink = sink,
    stack = ref [],
    primAcc = ref NONE
  }

  fun writerToBinStream cfg outs =
    writerToSink cfg (fn v => BinIO.output (outs, v))

  fun emitBytes ({sink, stack, ...} : writer, v) =
    case !stack of
        WDef {buf, ...} :: _ => ByteBuf.pushBytes (buf, v)
      | _ => sink v

  fun isCerChunkableTag (t : Asn1Tag.tag) =
    #tagClass t = Asn1Tag.Universal
    andalso (t = Asn1Tag.octetStringTag
             orelse t = Asn1Tag.bitStringTag
             orelse t = Asn1Tag.objectDescriptorTag
             orelse t = Asn1Tag.utf8StringTag
             orelse t = Asn1Tag.numericStringTag
             orelse t = Asn1Tag.printableStringTag
             orelse t = Asn1Tag.ia5StringTag
             orelse t = Asn1Tag.visibleStringTag
             orelse t = Asn1Tag.bmpStringTag
             orelse t = Asn1Tag.universalStringTag
             orelse t = Asn1Tag.teletexStringTag
             orelse t = Asn1Tag.videotexStringTag
             orelse t = Asn1Tag.graphicStringTag
             orelse t = Asn1Tag.generalStringTag)

  fun emitCerChunkedPrimitive (w, tag : Asn1Tag.tag, bytes) =
    let
      val n = Word8Vector.length bytes
    in
      if n <= 1000 orelse not (isCerChunkableTag tag) then
        let
          val b = ByteBuf.new (n + 16)
          val () = ByteBuf.pushBytes (b, Asn1Tag.encodeTag tag)
          val () = Asn1Util.pushDefiniteLength (b, n)
          val () = ByteBuf.pushBytes (b, bytes)
        in
          emitBytes (w, ByteBuf.toVector b)
        end
      else
        let
          val isBitStr = Asn1Tag.sameIdentity (tag, Asn1Tag.bitStringTag)
          val cTag : Asn1Tag.tag = {tagClass = #tagClass tag, constructed = true, number = #number tag}
          (* ITU-T X.690 s8.23.3 & s9.2: inner segments use UNIVERSAL 3 for BIT STRING
             and UNIVERSAL 4 (OCTET STRING) for OCTET STRING and all restricted character strings. *)
          val pTag : Asn1Tag.tag = if isBitStr then Asn1Tag.bitStringTag else Asn1Tag.octetStringTag
          val () = emitBytes (w, Asn1Tag.encodeTag cTag)
          val () = emitBytes (w, Word8Vector.fromList [0wx80])
          val unused = if isBitStr andalso n > 0 then Word8Vector.sub (bytes, 0) else 0wx00
          val startOff = if isBitStr then 1 else 0
          val payloadLen = n - startOff
          val chunkCap = if isBitStr then 999 else 1000
          fun loop off =
            if off >= payloadLen then ()
            else
              let
                val take = Int.min (chunkCap, payloadLen - off)
                val isLast = off + take >= payloadLen
                val seg = ByteBuf.new (take + 16)
                val () = ByteBuf.pushBytes (seg, Asn1Tag.encodeTag pTag)
                val segLen = if isBitStr then take + 1 else take
                val () = Asn1Util.pushDefiniteLength (seg, segLen)
                val () = if isBitStr then ByteBuf.pushByte (seg, if isLast then unused else 0wx00) else ()
                val () = ByteBuf.pushSlice (seg, Word8VectorSlice.slice (bytes, startOff + off, SOME take))
                val () = emitBytes (w, ByteBuf.toVector seg)
              in
                loop (off + take)
              end
          val () = loop 0
          val () = emitBytes (w, Word8Vector.fromList [0wx00, 0wx00])
        in () end
    end

  fun emitPrimitiveComplete (w as {cfg, ...} : writer, tag : Asn1Tag.tag, bytes) =
    let
      val () =
        if #constructed tag then
          fail (cfg, Asn1Pos.Serialization, "E_PRIM_CONSTR",
                "Primitive event must have constructed = false", 0)
        else ()
    in
      if Asn1Config.ruleOf cfg = Asn1Config.Cer then
        emitCerChunkedPrimitive (w, tag, bytes)
      else
        let
          val b = ByteBuf.new (Word8Vector.length bytes + 16)
          val () = ByteBuf.pushBytes (b, Asn1Tag.encodeTag tag)
          val () = Asn1Util.pushDefiniteLength (b, Word8Vector.length bytes)
          val () = ByteBuf.pushBytes (b, bytes)
        in
          emitBytes (w, ByteBuf.toVector b)
        end
    end

  fun writeEvent (w as {cfg, stack, primAcc, ...} : writer, ev) =
    case ev of
        PrimitiveChunk {tag, bytes, final} =>
          let
            val () =
              if #constructed tag then
                fail (cfg, Asn1Pos.Serialization, "E_PRIM_CONSTR",
                      "PrimitiveChunk event must have constructed = false", 0)
              else ()
          in
            case !primAcc of
                NONE =>
                  if final then emitPrimitiveComplete (w, tag, bytes)
                  else
                    let val b = ByteBuf.new (Int.max (64, Word8Vector.length bytes))
                    in
                      ByteBuf.pushBytes (b, bytes);
                      primAcc := SOME {tag = tag, buf = b}
                    end
              | SOME {tag = openTag, buf} =>
                  if not (Asn1Tag.sameIdentity (openTag, tag)) then
                    fail (cfg, Asn1Pos.Serialization, "E_CHUNK_TAG_MISMATCH",
                          "PrimitiveChunk tag does not match open primitive", 0)
                  else
                    (ByteBuf.pushBytes (buf, bytes);
                     if final then
                       let val full = ByteBuf.toVector buf
                       in
                         primAcc := NONE;
                         emitPrimitiveComplete (w, openTag, full)
                       end
                     else ())
          end
      | _ =>
          let
            val () =
              if isSome (!primAcc) then
                fail (cfg, Asn1Pos.Serialization, "E_UNCLOSED_CHUNK",
                      "non-chunk event received while PrimitiveChunk is unclosed", 0)
              else ()
          in
            case ev of
                StartConstructed {tag, length, ...} =>
                  let
                    val cTag : Asn1Tag.tag = {tagClass = #tagClass tag, constructed = true, number = #number tag}
                    val useIndef =
                      case Asn1Config.ruleOf cfg of
                          Asn1Config.Cer => true
                        | Asn1Config.Der => false
                        | _ => (case length of Indefinite => true | Definite _ => false)
                  in
                    if useIndef then
                      (emitBytes (w, Asn1Tag.encodeTag cTag);
                       emitBytes (w, Word8Vector.fromList [0wx80]);
                       stack := WIndef cTag :: !stack)
                    else
                      stack := WDef {tag = cTag, buf = ByteBuf.new 64} :: !stack
                  end
              | EndConstructed {tag = endTag} =>
                  (case !stack of
                       [] => fail (cfg, Asn1Pos.Serialization, "E_UNBALANCED_END", "EndConstructed without matching StartConstructed", 0)
                     | WIndef openTag :: rest =>
                         if not (Asn1Tag.sameIdentity (openTag, endTag)) then
                           fail (cfg, Asn1Pos.Serialization, "E_END_TAG_MISMATCH", "EndConstructed tag does not match StartConstructed", 0)
                         else
                           (stack := rest;
                            emitBytes (w, Word8Vector.fromList [0wx00, 0wx00]))
                     | WDef {tag, buf} :: rest =>
                         if not (Asn1Tag.sameIdentity (tag, endTag)) then
                           fail (cfg, Asn1Pos.Serialization, "E_END_TAG_MISMATCH", "EndConstructed tag does not match StartConstructed", 0)
                         else
                           let
                             val () = stack := rest
                             val body = ByteBuf.toVector buf
                             val hdr = ByteBuf.new 16
                             val () = ByteBuf.pushBytes (hdr, Asn1Tag.encodeTag tag)
                             val () = Asn1Util.pushDefiniteLength (hdr, Word8Vector.length body)
                           in
                             emitBytes (w, ByteBuf.toVector hdr);
                             emitBytes (w, body)
                           end)
              | Primitive {tag, bytes, ...} => emitPrimitiveComplete (w, tag, bytes)
              | PrimitiveChunk _ => ()
              | PemStart _ => ()
              | PemEnd _ => ()
          end

  fun finishWriter ({cfg, stack, primAcc, ...} : writer) =
    if isSome (!primAcc) then
      fail (cfg, Asn1Pos.Serialization, "E_UNCLOSED_WRITER", "unclosed PrimitiveChunk in writer", 0)
    else if null (!stack) then ()
    else fail (cfg, Asn1Pos.Serialization, "E_UNCLOSED_WRITER", "unclosed constructed container in writer", 0)
end
