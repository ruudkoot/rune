(* Pure-SML FASTA streaming and indexed random-access reader/writer. *)

(* Implements: BIO_FASTA *)
structure BioFasta :> BIO_FASTA =
struct
  type record = {
    id : string,
    description : string option,
    seq : BioSeq.seq
  }

  type read_config = {
    alphabet : BioSeq.alphabet,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type write_config = {
    lineWidth : int option
  }

  type reader = {
    cfg : read_config,
    auto : BioBgzf.auto_reader,
    pendingHeader : string option ref,
    lineNo : int ref,
    eof : bool ref,
    closed : bool ref
  }

  type writer = {
    cfg : write_config,
    sink : ByteSink.sink,
    closed : bool ref
  }

  datatype indexed_backend =
      IdxPlain of ByteSource.source
    | IdxBgzf of BioBgzf.reader * BioBgzf.gzi_index

  type indexed = {
    cfg : read_config,
    fai : BioIndex.fai,
    byName : BioIndex.fai_entry StringMap.map,
    backend : indexed_backend,
    closed : bool ref
  }

  val defaultReadConfig : read_config = {
    alphabet = BioSeq.Dna,
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val defaultWriteConfig : write_config = {
    lineWidth = SOME 60
  }

  (* ---- Error & Limit Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, lineOpt : int option, offOpt : IntInf.int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = offOpt
    }

  fun attachLine (lineNo : int) (exn : exn) : 'a =
    case exn of
      BioError.BioError {kind, code, message, source, line = NONE, offset} =>
        BioError.fail {kind = kind, code = code, message = message, source = source, line = SOME lineNo, offset = offset}
    | BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          failBio (kind, code, message, SOME lineNo, SOME (IntInf.fromInt byteOffset))
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", SOME lineNo, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", SOME lineNo, NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", SOME lineNo, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, SOME lineNo, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access while parsing FASTA", SOME lineNo, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow while processing FASTA", SOME lineNo, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "sequence allocation exceeds vector size limit", SOME lineNo, NONE)
    | _ => raise exn

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          failBio (kind, code, message, NONE, SOME (IntInf.fromInt byteOffset))
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", NONE, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", NONE, NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", NONE, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, NONE, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access in FASTA", NONE, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in FASTA", NONE, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", NONE, NONE)
    | _ => raise exn

  val hostMaxInt : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt Word8Vector.maxLen

  val vecMaxLenInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen

  fun checkSeqByteLimit (lim : BioLimits.limits, totalBytes : IntInf.int, lineOpt : int option) : unit =
    let
      val () =
        case #maxSequenceBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (totalBytes, cap) then
              failBio (BioError.LimitExceeded, "SEQUENCE_LIMIT_EXCEEDED",
                       "FASTA sequence length (" ^ IntInf.toString totalBytes ^
                       ") exceeds maxSequenceBytes (" ^ IntInf.toString cap ^ ")",
                       lineOpt, NONE)
            else ()
      val () =
        if IntInf.> (totalBytes, hostMaxInt) orelse IntInf.> (totalBytes, vecMaxLenInf) then
          failBio (BioError.LimitExceeded, "SEQUENCE_HOST_LIMIT_EXCEEDED",
                   "FASTA sequence length (" ^ IntInf.toString totalBytes ^ ") exceeds vector capacity",
                   lineOpt, NONE)
        else ()
    in
      ()
    end

  fun isAllAsciiSpace (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else Ascii.isSpace (String.sub (s, i)) andalso go (i + 1)
    in
      go 0
    end

  fun findFirstSpace (s : string, i : int, n : int) : int option =
    if i >= n then NONE
    else if Ascii.isSpace (String.sub (s, i)) then SOME i
    else findFirstSpace (s, i + 1, n)

  fun parseHeaderLine (line : string, mode : BioError.parse_mode, lineNo : int) : string * string option =
    let
      val n = String.size line
    in
      if n = 0 orelse String.sub (line, 0) <> #">" then
        failBio (BioError.Format, "EXPECTED_FASTA_HEADER", "expected FASTA '>' header line", SOME lineNo, NONE)
      else
        let
          val body = String.extract (line, 1, NONE)
          val bodyTrimmed =
            case mode of
              BioError.Strict =>
                if body = "" orelse Ascii.isSpace (String.sub (body, 0)) then
                  failBio (BioError.Format, "EMPTY_FASTA_ID",
                           "FASTA header has empty sequence identifier", SOME lineNo, NONE)
                else body
            | BioError.Lenient =>
                let val t = Ascii.trimLeft body in
                  if t = "" then
                    failBio (BioError.Format, "EMPTY_FASTA_ID",
                             "FASTA header has empty sequence identifier", SOME lineNo, NONE)
                  else t
                end
          val bn = String.size bodyTrimmed
        in
          case findFirstSpace (bodyTrimmed, 0, bn) of
            NONE => (bodyTrimmed, NONE)
          | SOME sp =>
              let
                val id = String.substring (bodyTrimmed, 0, sp)
                val desc = Ascii.trim (String.extract (bodyTrimmed, sp + 1, NONE))
              in
                (id, if desc = "" then NONE else SOME desc)
              end
        end
    end

  (* ---- Streaming Reader ---- *)

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val auto =
        BioBgzf.openAutoReader (#limits cfg) src
        handle exn => wrapExn exn
    in
      {cfg = cfg,
       auto = auto,
       pendingHeader = ref NONE,
       lineNo = ref 0,
       eof = ref false,
       closed = ref false}
    end

  fun readNextHeader (r : reader) : string option =
    case !(#pendingHeader r) of
      SOME h => (#pendingHeader r := NONE; SOME h)
    | NONE =>
        if !(#eof r) then NONE
        else
          let
            fun loop () =
              case BioBgzf.autoReadLine (#auto r) of
                NONE => (#eof r := true; NONE)
              | SOME line =>
                  let
                    val ln = !(#lineNo r) + 1
                    val () = #lineNo r := ln
                  in
                    if line = "" then
                      case #mode (#cfg r) of
                        BioError.Lenient => loop ()
                      | BioError.Strict =>
                          failBio (BioError.Format, "EXPECTED_FASTA_HEADER",
                                   "unexpected empty line before FASTA header", SOME ln, NONE)
                    else if #mode (#cfg r) = BioError.Lenient andalso isAllAsciiSpace line then
                      loop ()
                    else if String.sub (line, 0) = #">" then
                      SOME line
                    else
                      failBio (BioError.Format, "EXPECTED_FASTA_HEADER",
                               "expected FASTA header starting with '>'", SOME ln, NONE)
                  end
          in
            loop ()
            handle exn => attachLine (!(#lineNo r)) exn
          end

  fun nextRecord (r : reader) : record option =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "FASTA reader is closed", NONE, NONE)
    else
      case readNextHeader r of
        NONE => NONE
      | SOME hdrLine =>
          let
            val hdrLineNo = !(#lineNo r)
            val (id, desc) = parseHeaderLine (hdrLine, #mode (#cfg r), hdrLineNo)
            val alpha = #alphabet (#cfg r)
            val mode = #mode (#cfg r)
            val lim = #limits (#cfg r)
            val buf = ByteBuf.new 256
            fun readSeqLines () : unit =
              case (BioBgzf.autoReadLine (#auto r)
                    handle exn => attachLine (!(#lineNo r) + 1) exn) of
                NONE => #eof r := true
              | SOME line =>
                  let
                    val ln = !(#lineNo r) + 1
                    val () = #lineNo r := ln
                  in
                    if String.size line > 0 andalso String.sub (line, 0) = #">" then
                      #pendingHeader r := SOME line
                    else if line = "" then
                      readSeqLines ()
                    else if mode = BioError.Lenient andalso isAllAsciiSpace line then
                      readSeqLines ()
                    else
                      let
                        val part =
                          (case mode of
                             BioError.Strict => BioSeq.fromString alpha line
                           | BioError.Lenient => BioSeq.fromStringLenient alpha line)
                          handle exn => attachLine ln exn
                        val partBytes = BioSeq.toBytes part
                        val newTotal = IntInf.+ (IntInf.fromInt (ByteBuf.length buf),
                                                 IntInf.fromInt (Word8Vector.length partBytes))
                        val () = checkSeqByteLimit (lim, newTotal, SOME ln)
                        val () =
                          ByteBuf.pushBytes (buf, partBytes)
                          handle exn => attachLine ln exn
                      in
                        readSeqLines ()
                      end
                  end
            val () = readSeqLines ()
            val seq =
              BioSeq.fromBytes alpha (ByteBuf.toVector buf)
              handle exn => attachLine hdrLineNo exn
          in
            SOME {id = id, description = desc, seq = seq}
          end

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       #pendingHeader r := NONE;
       BioBgzf.autoClose (#auto r)
       handle exn => wrapExn exn)

  (* ---- Streaming Writer ---- *)

  fun openWriter (cfg : write_config) (sink : ByteSink.sink) : writer =
    let
      val () =
        case #lineWidth cfg of
          NONE => ()
        | SOME w =>
            if w <= 0 then
              failBio (BioError.InvalidArgument, "INVALID_LINE_WIDTH",
                       "FASTA lineWidth must be positive, got " ^ Int.toString w, NONE, NONE)
            else ()
    in
      {cfg = cfg, sink = sink, closed = ref false}
    end

  fun writeRecord (w : writer, item : record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "FASTA writer is closed", NONE, NONE)
    else
      let
        val id = #id item
        val () =
          if id = "" orelse CharVector.exists Ascii.isSpace id then
            failBio (BioError.InvalidArgument, "INVALID_FASTA_ID",
                     "FASTA record id must be non-empty and contain no whitespace", NONE, NONE)
          else ()
        val () =
          case #description item of
            NONE => ()
          | SOME d =>
              if CharVector.exists (fn c => c = #"\n" orelse c = #"\r") d then
                failBio (BioError.InvalidArgument, "INVALID_FASTA_DESC",
                         "FASTA record description must not contain newlines", NONE, NONE)
              else ()
        val sink = #sink w
        val hdr =
          case #description item of
            NONE => ">" ^ id ^ "\n"
          | SOME d =>
              if d = "" then ">" ^ id ^ "\n"
              else ">" ^ id ^ " " ^ d ^ "\n"
        val () = ByteSink.writeString (sink, hdr)
        val seqBytes = BioSeq.toBytes (#seq item)
        val len = Word8Vector.length seqBytes
      in
        if len = 0 then ()
        else
          case #lineWidth (#cfg w) of
            NONE =>
              (ByteSink.writeBytes (sink, seqBytes);
               ByteSink.writeString (sink, "\n"))
          | SOME lw =>
              let
                fun loop pos =
                  if pos >= len then ()
                  else
                    let
                      val take = Int.min (lw, len - pos)
                      val sl = Word8VectorSlice.slice (seqBytes, pos, SOME take)
                    in
                      ByteSink.writeSlice (sink, sl);
                      ByteSink.writeString (sink, "\n");
                      loop (pos + take)
                    end
              in
                loop 0
              end
      end
      handle exn => wrapExn exn

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       (ByteSink.flush (#sink w);
        ByteSink.close (#sink w))
       handle exn => wrapExn exn)

  (* ---- Whole-Buffer Helpers ---- *)

  fun parse (cfg : read_config) (text : string) : record list =
    let
      val src = ByteSource.fromBytes (Byte.stringToBytes text)
      val r = openReader cfg src
      fun loop acc =
        case nextRecord r of
          NONE => (closeReader r; List.rev acc)
        | SOME item => loop (item :: acc)
    in
      loop []
      handle exn => (closeReader r handle _ => (); raise exn)
    end

  fun format (cfg : write_config) (recs : record list) : string =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val w = openWriter cfg sink
      val () = List.app (fn r => writeRecord (w, r)) recs
      val () = closeWriter w
    in
      Byte.bytesToString (finish ())
    end

  (* ---- Indexed .fai / .gzi Building & Random Access ---- *)

  fun sniffSourceKind (src : ByteSource.source) : BioBgzf.stream_kind =
    let
      val sz = ByteSource.size src
      val take = IntInf.toInt (IntInf.min (IntInf.fromInt 64, sz))
      val prefix0 =
        if take = 0 then Word8Vector.fromList []
        else ByteSource.readExact (src, IntInf.fromInt 0, take)
      val prefix =
        if take >= 12
           andalso Word8Vector.sub (prefix0, 0) = 0wx1F
           andalso Word8Vector.sub (prefix0, 1) = 0wx8B
           andalso Word8Vector.sub (prefix0, 2) = 0wx08
           andalso ((Word8.toInt (Word8Vector.sub (prefix0, 3)) div 4) mod 2) = 1 then
          let
            val xlen = Binary.getU16LE (prefix0, 10)
            val need = IntInf.toInt (IntInf.min (sz, IntInf.fromInt (12 + xlen)))
          in
            if need > take then ByteSource.readExact (src, IntInf.fromInt 0, need)
            else prefix0
          end
        else prefix0
    in
      BioBgzf.sniffKind prefix
    end
    handle exn => wrapExn exn

  fun buildIndex (lim : BioLimits.limits) (src : ByteSource.source)
      : {fai : BioIndex.fai, gzi : BioBgzf.gzi_index option} =
    let
      val () = BioLimits.validate lim
      val kind = sniffSourceKind src
      val () =
        case kind of
          BioBgzf.Gzip =>
            failBio (BioError.Unsupported, "NON_BGZF_GZIP_INDEX",
                     "cannot build .fai index over non-BGZF GZIP FASTA; compress with BGZF",
                     NONE, NONE)
        | _ => ()
      val auto =
        BioBgzf.openAutoReader lim src
        handle exn => wrapExn exn
      val entriesArr = DynArray.new (16, {
        name = "",
        length = Int64.fromInt 0,
        offset = IntInf.fromInt 0,
        lineBases = 0,
        lineBytes = 0
      })
      val seenNames = ref StringSet.empty
      val maxLineOpt = #maxLineBytes lim
      val maxSeqOpt = #maxSequenceBytes lim

      (* Current contig accumulation state *)
      val curName : string option ref = ref NONE
      val curOffset : IntInf.int ref = ref (IntInf.fromInt 0)
      val curLength : Int64.int ref = ref (Int64.fromInt 0)
      val curLineBases : int option ref = ref NONE
      val curLineBytes : int option ref = ref NONE
      val sawShortLast : bool ref = ref false

      fun finalizeContig () : unit =
        case !curName of
          NONE => ()
        | SOME name =>
            let
              val lb = case !curLineBases of SOME x => x | NONE => 0
              val lby = case !curLineBytes of SOME x => x | NONE => 0
            in
              DynArray.push (entriesArr, {
                name = name,
                length = !curLength,
                offset = !curOffset,
                lineBases = lb,
                lineBytes = lby
              });
              curName := NONE
            end

      (* Current line scan state *)
      val lineNo = ref 1
      val byteOff = ref (IntInf.fromInt 0)
      val atLineStart = ref true
      val inHeader = ref false
      val hdrIdDone = ref false
      val hdrBuf =
        case maxLineOpt of
          NONE => CharBuf.new 128
        | SOME m =>
            let
              val cap =
                case Int.maxInt of
                  SOME maxI => if m >= maxI then maxI else m + 1
                | NONE => m + 1
            in
              CharBuf.newBounded {initial = Int.min (128, cap), maxLen = cap}
            end
      val lineContentBytes = ref 0
      val lineTotalBytes = ref 0
      val pendingCr = ref false
      val sawInnerSpace = ref false

      fun checkLineCap (contentLen : int, ln : int, off : IntInf.int) : unit =
        case maxLineOpt of
          NONE => ()
        | SOME m =>
            if contentLen > m then
              failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                       "FASTA line exceeds maxLineBytes (" ^ Int.toString m ^ ")",
                       SOME ln, SOME off)
            else ()

      fun finishLine (endedWithLf : bool) : unit =
        let
          val ln = !lineNo
          val off = !byteOff
          val contentLen = !lineContentBytes
          val totalLen = !lineTotalBytes
          val hadStrayCr = !pendingCr andalso not endedWithLf
          (* Note: if EOF occurred right after '\r' on a sequence line, treat '\r' as EOL if no inner space *)
          val _ = hadStrayCr
        in
          if totalLen = 0 then ()
          else if !inHeader then
            let
              val () = finalizeContig ()
              val id = CharBuf.toString hdrBuf
              val () =
                if id = "" then
                  failBio (BioError.Format, "EMPTY_FASTA_ID",
                           "FASTA header has empty sequence identifier", SOME ln, SOME off)
                else if StringSet.member (!seenNames, id) then
                  failBio (BioError.Index, "DUPLICATE_CONTIG_NAME",
                           "duplicate contig name '" ^ id ^ "' in FASTA", SOME ln, SOME off)
                else
                  seenNames := StringSet.add (!seenNames, id)
            in
              curName := SOME id;
              curOffset := off;
              curLength := Int64.fromInt 0;
              curLineBases := NONE;
              curLineBytes := NONE;
              sawShortLast := false
            end
          else
            let
              val () =
                case !curName of
                  NONE =>
                    failBio (BioError.Format, "EXPECTED_FASTA_HEADER",
                             "sequence data before FASTA header", SOME ln, SOME off)
                | SOME _ => ()
              val () =
                if !sawInnerSpace then
                  failBio (BioError.Index, "WHITESPACE_IN_FASTA_LINE",
                           "internal whitespace in FASTA sequence line breaks .fai invariant",
                           SOME ln, SOME off)
                else if contentLen <= 0 then
                  failBio (BioError.Index, "EMPTY_FASTA_SEQ_LINE",
                           "empty sequence line in FASTA breaks .fai invariant",
                           SOME ln, SOME off)
                else if !sawShortLast then
                  failBio (BioError.Index, "INCONSISTENT_FASTA_LINE_LENGTH",
                           "inconsistent FASTA sequence line length for .fai index",
                           SOME ln, SOME off)
                else ()
              val nextLen =
                Int64.+ (!curLength, Int64.fromInt contentLen)
                handle Overflow =>
                  failBio (BioError.Coordinate, "SEQUENCE_LEN_OVERFLOW",
                           "FASTA sequence length overflows Int64", SOME ln, SOME off)
              val () =
                case maxSeqOpt of
                  NONE => ()
                | SOME cap =>
                    if IntInf.> (Int64.toLarge nextLen, cap) then
                      failBio (BioError.LimitExceeded, "SEQUENCE_LIMIT_EXCEEDED",
                               "FASTA sequence length exceeds maxSequenceBytes", SOME ln, SOME off)
                    else ()
              val () =
                case (!curLineBases, !curLineBytes) of
                  (NONE, NONE) =>
                    (curLineBases := SOME contentLen;
                     curLineBytes := SOME totalLen)
                | (SOME expBases, SOME expBytes) =>
                    if contentLen = expBases andalso totalLen = expBytes then ()
                    else if contentLen > expBases then
                      failBio (BioError.Index, "INCONSISTENT_FASTA_LINE_LENGTH",
                               "FASTA sequence line longer than initial line width",
                               SOME ln, SOME off)
                    else
                      sawShortLast := true
                | _ => ()
            in
              curLength := nextLen
            end;
          lineNo := ln + 1;
          atLineStart := true;
          inHeader := false;
          hdrIdDone := false;
          CharBuf.clear hdrBuf;
          lineContentBytes := 0;
          lineTotalBytes := 0;
          pendingCr := false;
          sawInnerSpace := false
        end

      fun processByte (b : Word8.word) : unit =
        let
          val c = Byte.byteToChar b
          val () = byteOff := IntInf.+ (!byteOff, IntInf.fromInt 1)
          val () = lineTotalBytes := !lineTotalBytes + 1
        in
          if !atLineStart then
            (atLineStart := false;
             if c = #"\n" then
               finishLine true
             else if c = #"\r" then
               pendingCr := true
             else if c = #">" then
               (inHeader := true; hdrIdDone := false)
             else
               (inHeader := false;
                if Ascii.isSpace c then sawInnerSpace := true else ();
                lineContentBytes := 1;
                checkLineCap (1, !lineNo, !byteOff)))
          else if c = #"\n" then
            finishLine true
          else if !inHeader then
            (if !pendingCr then
               (pendingCr := false;
                lineContentBytes := !lineContentBytes + 1)
             else ();
             if c = #"\r" then
               (pendingCr := true;
                hdrIdDone := true)
             else
               (lineContentBytes := !lineContentBytes + 1;
                checkLineCap (!lineContentBytes, !lineNo, !byteOff);
                if not (!hdrIdDone) then
                  if Ascii.isSpace c then hdrIdDone := true
                  else
                    CharBuf.pushChar (hdrBuf, c)
                    handle exn => attachLine (!lineNo) exn
                else ()))
          else
            (if !pendingCr then
               (* '\r' was followed by something other than '\n' *)
               (pendingCr := false;
                sawInnerSpace := true;
                lineContentBytes := !lineContentBytes + 1)
             else ();
             if c = #"\r" then
               pendingCr := true
             else
               (if Ascii.isSpace c then sawInnerSpace := true else ();
                lineContentBytes := !lineContentBytes + 1;
                checkLineCap (!lineContentBytes, !lineNo, !byteOff)))
        end

      fun scanChunks () : unit =
        let
          val chunk =
            BioBgzf.autoReadBytes (auto, 32768)
            handle exn => wrapExn exn
          val n = Word8Vector.length chunk
        in
          if n = 0 then ()
          else
            let
              fun loop i =
                if i >= n then ()
                else (processByte (Word8Vector.sub (chunk, i)); loop (i + 1))
            in
              loop 0;
              scanChunks ()
            end
        end

      val () = scanChunks ()
      val () = if !lineTotalBytes > 0 then finishLine false else ()
      val () = finalizeContig ()
      val gziOpt =
        case kind of
          BioBgzf.Bgzf => SOME (BioBgzf.buildGzi lim src)
        | _ => NONE
    in
      {fai = {entries = DynArray.toVector entriesArr}, gzi = gziOpt}
    end

  fun openIndexed (cfg : read_config) {source : ByteSource.source, fai : BioIndex.fai, gzi : BioBgzf.gzi_index option}
      : indexed =
    let
      val () = BioLimits.validate (#limits cfg)
      val kind = sniffSourceKind source
      val backend =
        case kind of
          BioBgzf.Gzip =>
            failBio (BioError.Unsupported, "NON_BGZF_GZIP_INDEX",
                     "cannot open indexed FASTA over non-BGZF GZIP stream", NONE, NONE)
        | BioBgzf.Bgzf =>
            (case gzi of
               NONE =>
                 failBio (BioError.Index, "MISSING_GZI_INDEX",
                          "BGZF FASTA requires a .gzi index for random access", NONE, NONE)
             | SOME g =>
                 let
                   val br =
                     BioBgzf.openReader (#limits cfg) source
                     handle exn => wrapExn exn
                 in
                   IdxBgzf (br, g)
                 end)
        | BioBgzf.Plain => IdxPlain source
      val entries = #entries fai
      val n = Vector.length entries
      fun buildMap (i, m) =
        if i >= n then m
        else
          let val e = Vector.sub (entries, i) in
            buildMap (i + 1, StringMap.insertIfAbsent (m, #name e, e))
          end
    in
      {cfg = cfg,
       fai = fai,
       byName = buildMap (0, StringMap.empty),
       backend = backend,
       closed = ref false}
    end

  fun indexOf (idx : indexed) : BioIndex.fai = #fai idx

  fun fetch (idx : indexed, region : BioCoord.region) : BioSeq.seq =
    if !(#closed idx) then
      failBio (BioError.Io, "INDEXED_CLOSED", "indexed FASTA handle is closed", NONE, NONE)
    else
      let
        val chrom = BioCoord.regionChrom region
        val span = BioCoord.regionSpan region
        val strand = BioCoord.regionStrand region
        val entry =
          case StringMap.find (#byName idx, chrom) of
            SOME e => e
          | NONE =>
              failBio (BioError.Index, "CONTIG_NOT_FOUND",
                       "contig '" ^ chrom ^ "' not found in .fai index", NONE, NONE)
        val {start, stop} = BioCoord.toZeroHalfOpen span
        val () =
          if Int64.> (stop, #length entry) then
            failBio (BioError.Coordinate, "REGION_OUT_OF_BOUNDS",
                     "region " ^ BioCoord.formatRegion region ^
                     " exceeds contig '" ^ chrom ^ "' length (" ^ Int64.toString (#length entry) ^ ")",
                     NONE, NONE)
          else ()
        val reqBases64 = Int64.- (stop, start)
        val reqBasesInf = Int64.toLarge reqBases64
        val () = checkSeqByteLimit (#limits (#cfg idx), reqBasesInf, NONE)
        val reqBases =
          Int64.toInt reqBases64
          handle Overflow =>
            failBio (BioError.LimitExceeded, "SEQUENCE_HOST_LIMIT_EXCEEDED",
                     "requested slice length overflows Int.int", NONE, NONE)
        val alpha = #alphabet (#cfg idx)
      in
        if reqBases = 0 then
          BioSeq.fromBytes alpha (Word8Vector.fromList [])
        else
          let
            val lb = #lineBases entry
            val lby = #lineBytes entry
            val () =
              if lb <= 0 orelse lby < lb orelse lby - lb > 2 then
                failBio (BioError.Index, "INVALID_FAI_ENTRY",
                         "invalid .fai entry lineBases/lineBytes for '" ^ chrom ^ "'",
                         NONE, SOME (#offset entry))
              else ()
            val lbInf = IntInf.fromInt lb
            val lbyInf = IntInf.fromInt lby
            val sInf = Int64.toLarge start
            val lastBaseInf = IntInf.- (Int64.toLarge stop, IntInf.fromInt 1)
            val startLine = IntInf.div (sInf, lbInf)
            val startCol = IntInf.mod (sInf, lbInf)
            val endLine = IntInf.div (lastBaseInf, lbInf)
            val endCol = IntInf.mod (lastBaseInf, lbInf)
            val byteStart = IntInf.+ (#offset entry, IntInf.+ (IntInf.* (startLine, lbyInf), startCol))
            val byteLast = IntInf.+ (#offset entry, IntInf.+ (IntInf.* (endLine, lbyInf), endCol))
            val rawLenInf = IntInf.+ (IntInf.- (byteLast, byteStart), IntInf.fromInt 1)
            val outBuf = ByteBuf.newBounded {initial = reqBases, maxBytes = reqBases}
            fun pushBaseByte (b : Word8.word) : unit =
              if b <> 0wx0A andalso b <> 0wx0D then
                ByteBuf.pushByte (outBuf, b)
                handle ByteBuf.CapacityExceeded =>
                  failBio (BioError.Format, "FAI_FETCH_LENGTH_MISMATCH",
                           "more non-EOL bytes than expected (" ^ Int.toString reqBases ^
                           ") for " ^ BioCoord.formatRegion region,
                           NONE, SOME byteStart)
              else ()
            val () =
              case #backend idx of
                IdxPlain src =>
                  let
                    val srcSz = ByteSource.size src handle exn => wrapExn exn
                    val () =
                      if IntInf.< (byteStart, IntInf.fromInt 0) orelse
                         IntInf.> (IntInf.+ (byteStart, rawLenInf), srcSz) then
                        failBio (BioError.Format, "FAI_FETCH_TRUNCATED",
                                 "indexed FASTA slice extends past EOF for " ^ BioCoord.formatRegion region,
                                 NONE, SOME byteStart)
                      else ()
                    fun readLoop (off : IntInf.int, rem : IntInf.int) : unit =
                      if IntInf.<= (rem, IntInf.fromInt 0) then ()
                      else
                        let
                          val take = IntInf.toInt (IntInf.min (IntInf.fromInt 65536, rem))
                          val chunk =
                            ByteSource.readExact (src, off, take)
                            handle exn => wrapExn exn
                          val n = Word8Vector.length chunk
                          fun filterPush i =
                            if i >= n then ()
                            else (pushBaseByte (Word8Vector.sub (chunk, i)); filterPush (i + 1))
                        in
                          filterPush 0;
                          readLoop (IntInf.+ (off, IntInf.fromInt take),
                                    IntInf.- (rem, IntInf.fromInt take))
                        end
                  in
                    readLoop (byteStart, rawLenInf)
                  end
              | IdxBgzf (br, gzi) =>
                  let
                    val vo =
                      BioBgzf.uncompressedToVoffset (gzi, byteStart)
                      handle exn => wrapExn exn
                    val () =
                      BioBgzf.seekVoffset (br, vo)
                      handle exn => wrapExn exn
                    fun readLoop (rem : IntInf.int) : unit =
                      if IntInf.<= (rem, IntInf.fromInt 0) then ()
                      else
                        let
                          val take = IntInf.toInt (IntInf.min (IntInf.fromInt 65536, rem))
                          val chunk =
                            BioBgzf.readExact (br, take)
                            handle exn => wrapExn exn
                          val n = Word8Vector.length chunk
                          fun filterPush i =
                            if i >= n then ()
                            else (pushBaseByte (Word8Vector.sub (chunk, i)); filterPush (i + 1))
                        in
                          filterPush 0;
                          readLoop (IntInf.- (rem, IntInf.fromInt take))
                        end
                  in
                    readLoop rawLenInf
                  end
            val () =
              if ByteBuf.length outBuf <> reqBases then
                failBio (BioError.Format, "FAI_FETCH_LENGTH_MISMATCH",
                         "expected " ^ Int.toString reqBases ^ " bases for " ^
                         BioCoord.formatRegion region ^ ", got " ^ Int.toString (ByteBuf.length outBuf),
                         NONE, SOME byteStart)
              else ()
            val rawSeq =
              (case #mode (#cfg idx) of
                 BioError.Strict => BioSeq.fromBytes alpha (ByteBuf.toVector outBuf)
               | BioError.Lenient => BioSeq.fromStringLenient alpha (Byte.bytesToString (ByteBuf.toVector outBuf)))
              handle exn => wrapExn exn
          in
            case strand of
              BioCoord.Minus => BioSeq.reverseComplement rawSeq
            | _ => rawSeq
          end
      end

  fun closeIndexed (idx : indexed) : unit =
    if !(#closed idx) then ()
    else
      (#closed idx := true;
       case #backend idx of
         IdxPlain src => (ByteSource.close src handle exn => wrapExn exn)
       | IdxBgzf (br, _) => (BioBgzf.closeReader br handle exn => wrapExn exn))

  (* ---- GA4GH Refget / SAM @SQ M5 MD5 ---- *)

  fun seqMd5 (s : BioSeq.seq) : string =
    case BioSeq.alphabetOf s of
      BioSeq.Custom =>
        let
          val bytes = BioSeq.toBytes s
          val n = Word8Vector.length bytes
          val arr = Word8Array.array (Int.min (65536, Int.max (1, n)), 0w0)
          fun loopClean (i : int, fill : int, ctx : Md5.context) : Md5.context =
            if i >= n then
              if fill > 0 then
                let val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (arr, 0, SOME fill))
                in Md5.update (ctx, vec) end
              else ctx
            else
              let
                val b = Word8Vector.sub (bytes, i)
                val c = Byte.byteToChar b
              in
                if Ascii.isSpace c then
                  loopClean (i + 1, fill, ctx)
                else
                  let
                    val uc = Byte.charToByte (Ascii.toUpperChar c)
                  in
                    Word8Array.update (arr, fill, uc);
                    if fill + 1 = Word8Array.length arr then
                      let
                        val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (arr, 0, SOME (fill + 1)))
                        val ctx' = Md5.update (ctx, vec)
                      in
                        loopClean (i + 1, 0, ctx')
                      end
                    else
                      loopClean (i + 1, fill + 1, ctx)
                  end
              end
        in
          Md5.finishHex (loopClean (0, 0, Md5.empty))
        end
    | _ => Md5.digestHex (BioSeq.toBytes s)

  fun toRefSource (idx : indexed) : BioPileup.ref_source =
    let
      val lengths = #byName idx
    in
      {
        contigLength = fn chrom =>
          Option.map #length (StringMap.find (lengths, chrom)),
        fetch = fn reg => fetch (idx, reg)
      }
    end
end
