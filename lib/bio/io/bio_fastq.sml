(* Pure-SML FASTQ streaming reader/writer, paired-end I/O, quality detection,
   Mott trimming, and bounded-memory FastQC-style summary statistics. *)

(* Implements: BIO_FASTQ *)
structure BioFastq :> BIO_FASTQ =
struct
  type record = {
    id : string,
    description : string option,
    seq : BioSeq.seq,
    qual : BioSeq.qual
  }

  type read_config = {
    alphabet : BioSeq.alphabet,
    qualEncoding : BioSeq.qual_encoding,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type cycle_stats = {
    cycle : int,
    count : IntInf.int,
    mean : real,
    q10 : int,
    q25 : int,
    median : int,
    q75 : int,
    q90 : int
  }

  type qc_summary = {
    readCount : IntInf.int,
    totalBases : IntInf.int,
    minLength : int,
    maxLength : int,
    meanLength : real,
    gcFraction : real,
    q20Fraction : real,
    q30Fraction : real,
    perCycle : cycle_stats vector
  }

  type reader = {
    cfg : read_config,
    auto : BioBgzf.auto_reader,
    lineNo : int ref,
    eof : bool ref,
    closed : bool ref
  }

  type writer = {
    enc : BioSeq.qual_encoding,
    sink : ByteSink.sink,
    closed : bool ref
  }

  type paired_reader = {
    r1 : reader,
    r2 : reader
  }

  val defaultReadConfig : read_config = {
    alphabet = BioSeq.Dna,
    qualEncoding = BioSeq.Phred33,
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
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
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access while parsing FASTQ", SOME lineNo, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow while processing FASTQ", SOME lineNo, NONE)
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
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access in FASTQ", NONE, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in FASTQ", NONE, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", NONE, NONE)
    | _ => raise exn

  val hostMaxInt : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt Word8Vector.maxLen

  val vecMaxLenInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen

  fun checkSeqByteLimit (lim : BioLimits.limits, len : int, lineNo : int) : unit =
    let
      val lenInf = IntInf.fromInt len
      val () =
        case #maxSequenceBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (lenInf, cap) then
              failBio (BioError.LimitExceeded, "SEQUENCE_LIMIT_EXCEEDED",
                       "FASTQ sequence length (" ^ Int.toString len ^
                       ") exceeds maxSequenceBytes (" ^ IntInf.toString cap ^ ")",
                       SOME lineNo, NONE)
            else ()
      val () =
        if IntInf.> (lenInf, hostMaxInt) orelse IntInf.> (lenInf, vecMaxLenInf) then
          failBio (BioError.LimitExceeded, "SEQUENCE_HOST_LIMIT_EXCEEDED",
                   "FASTQ sequence length exceeds vector capacity", SOME lineNo, NONE)
        else ()
    in
      ()
    end

  (* ---- Quality Encoding Auto-Detection ---- *)

  fun detectQualEncoding (recs : string list) : BioSeq.qual_encoding option =
    let
      val minOrd = ref 1000
      val maxOrd = ref (~1)
      fun scanStr (s : string) : unit =
        let
          val n = String.size s
          fun loop i =
            if i >= n then ()
            else
              let val c = Char.ord (String.sub (s, i)) in
                if c < !minOrd then minOrd := c else ();
                if c > !maxOrd then maxOrd := c else ();
                loop (i + 1)
              end
        in
          loop 0
        end
      val () = List.app scanStr recs
      val lo = !minOrd
      val hi = !maxOrd
    in
      if hi < 0 then NONE
      else if lo < 33 orelse hi > 126 then NONE
      else if lo < 59 then SOME BioSeq.Phred33
      else if lo < 64 then
        if hi > 75 then SOME BioSeq.Solexa64 else NONE
      else
        if hi > 75 then SOME BioSeq.Phred64 else NONE
    end

  (* ---- Header & Line Helpers ---- *)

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
      if n = 0 orelse String.sub (line, 0) <> #"@" then
        failBio (BioError.Format, "EXPECTED_FASTQ_HEADER",
                 "expected FASTQ '@' header line", SOME lineNo, NONE)
      else
        let
          val body = String.extract (line, 1, NONE)
          val bodyTrimmed =
            case mode of
              BioError.Strict =>
                if body = "" orelse Ascii.isSpace (String.sub (body, 0)) then
                  failBio (BioError.Format, "EMPTY_FASTQ_ID",
                           "FASTQ header has empty read identifier", SOME lineNo, NONE)
                else body
            | BioError.Lenient =>
                let val t = Ascii.trimLeft body in
                  if t = "" then
                    failBio (BioError.Format, "EMPTY_FASTQ_ID",
                             "FASTQ header has empty read identifier", SOME lineNo, NONE)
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

  fun firstToken (s : string) : string =
    let
      val t = Ascii.trimLeft s
      val n = String.size t
    in
      case findFirstSpace (t, 0, n) of
        NONE => t
      | SOME sp => String.substring (t, 0, sp)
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
       lineNo = ref 0,
       eof = ref false,
       closed = ref false}
    end

  fun nextLineOpt (r : reader) : (string * int) option =
    case (BioBgzf.autoReadLine (#auto r)
          handle exn => attachLine (!(#lineNo r) + 1) exn) of
      NONE => (#eof r := true; NONE)
    | SOME line =>
        let val ln = !(#lineNo r) + 1 in
          #lineNo r := ln;
          SOME (line, ln)
        end

  fun checkRecordByteLimit (lim : BioLimits.limits, totalBytes : IntInf.int, lineNo : int) : unit =
    case #maxRecordBytes lim of
      NONE => ()
    | SOME cap =>
        if IntInf.> (totalBytes, cap) then
          failBio (BioError.LimitExceeded, "RECORD_LIMIT_EXCEEDED",
                   "FASTQ record size (" ^ IntInf.toString totalBytes ^
                   ") exceeds maxRecordBytes (" ^ IntInf.toString cap ^ ")",
                   SOME lineNo, NONE)
        else ()

  fun nextRecord (r : reader) : record option =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "FASTQ reader is closed", NONE, NONE)
    else if !(#eof r) then
      NONE
    else
      let
        val mode = #mode (#cfg r)
        val alpha = #alphabet (#cfg r)
        val enc = #qualEncoding (#cfg r)
        val lim = #limits (#cfg r)
        fun readHeader () : (string * int) option =
          case nextLineOpt r of
            NONE => NONE
          | SOME (line, ln) =>
              if mode = BioError.Lenient andalso isAllAsciiSpace line then
                readHeader ()
              else if line = "" andalso mode = BioError.Strict then
                failBio (BioError.Format, "EXPECTED_FASTQ_HEADER",
                         "unexpected empty line before FASTQ '@' header", SOME ln, NONE)
              else
                SOME (line, ln)
      in
        case readHeader () of
          NONE => NONE
        | SOME (line1, ln1) =>
            let
              val (id, desc) = parseHeaderLine (line1, mode, ln1)
              val hdrBytes = IntInf.fromInt (String.size line1)
              val () = checkRecordByteLimit (lim, hdrBytes, ln1)
            in
              case mode of
                BioError.Strict =>
                  let
                    val (line2, ln2) =
                      case nextLineOpt r of
                        NONE =>
                          failBio (BioError.Format, "TRUNCATED_FASTQ_RECORD",
                                   "truncated FASTQ record after '@' header (missing sequence)",
                                   SOME ln1, NONE)
                      | SOME x => x
                    val seq =
                      BioSeq.fromString alpha line2
                      handle exn => attachLine ln2 exn
                    val seqLen = BioSeq.length seq
                    val () = checkSeqByteLimit (lim, seqLen, ln2)
                    val (line3, ln3) =
                      case nextLineOpt r of
                        NONE =>
                          failBio (BioError.Format, "TRUNCATED_FASTQ_RECORD",
                                   "truncated FASTQ record after sequence (missing '+' line)",
                                   SOME ln2, NONE)
                      | SOME x => x
                    val () =
                      if String.size line3 = 0 orelse String.sub (line3, 0) <> #"+" then
                        failBio (BioError.Format, "EXPECTED_FASTQ_PLUS",
                                 "expected FASTQ '+' separator line", SOME ln3, NONE)
                      else if String.size line3 > 1 then
                        let
                          val plusRest = Ascii.trim (String.extract (line3, 1, NONE))
                        in
                          if plusRest <> "" andalso firstToken plusRest <> id then
                            failBio (BioError.Format, "FASTQ_PLUS_ID_MISMATCH",
                                     "FASTQ '+' line identifier '" ^ firstToken plusRest ^
                                     "' does not match header '" ^ id ^ "'",
                                     SOME ln3, NONE)
                          else ()
                        end
                      else ()
                    val (line4, ln4) =
                      case nextLineOpt r of
                        NONE =>
                          failBio (BioError.Format, "TRUNCATED_FASTQ_RECORD",
                                   "truncated FASTQ record after '+' line (missing qualities)",
                                   SOME ln3, NONE)
                      | SOME x => x
                    val () =
                      checkRecordByteLimit (lim,
                        IntInf.+ (hdrBytes,
                          IntInf.fromInt (String.size line2 + String.size line3 + String.size line4)),
                        ln4)
                    val () =
                      if String.size line4 <> seqLen then
                        failBio (BioError.Format, "FASTQ_LENGTH_MISMATCH",
                                 "FASTQ sequence length (" ^ Int.toString seqLen ^
                                 ") does not match quality length (" ^ Int.toString (String.size line4) ^ ")",
                                 SOME ln4, NONE)
                      else ()
                    val qual =
                      BioSeq.qualFromString enc line4
                      handle exn => attachLine ln4 exn
                  in
                    SOME {id = id, description = desc, seq = seq, qual = qual}
                  end
              | BioError.Lenient =>
                  let
                    val seqBuf = ByteBuf.new 128
                    val recBytes = ref hdrBytes
                    fun readSeqLines (lastLn : int) : string * int =
                      case nextLineOpt r of
                        NONE =>
                          failBio (BioError.Format, "TRUNCATED_FASTQ_RECORD",
                                   "truncated FASTQ record (missing '+' separator line)",
                                   SOME lastLn, NONE)
                      | SOME (line, ln) =>
                          if String.size line > 0 andalso String.sub (line, 0) = #"+" then
                            (recBytes := IntInf.+ (!recBytes, IntInf.fromInt (String.size line));
                             checkRecordByteLimit (lim, !recBytes, ln);
                             (line, ln))
                          else
                            let
                              val part = BioSeq.fromStringLenient alpha line
                                handle exn => attachLine ln exn
                              val partBytes = BioSeq.toBytes part
                              val newSeqLen = ByteBuf.length seqBuf + Word8Vector.length partBytes
                              val () = checkSeqByteLimit (lim, newSeqLen, ln)
                              val () = recBytes := IntInf.+ (!recBytes, IntInf.fromInt (String.size line))
                              val () = checkRecordByteLimit (lim, !recBytes, ln)
                              val () = ByteBuf.pushBytes (seqBuf, partBytes)
                                handle exn => attachLine ln exn
                            in
                              readSeqLines ln
                            end
                    val (_, ln3) = readSeqLines ln1
                    val seqLen = ByteBuf.length seqBuf
                    val seq = BioSeq.fromBytes alpha (ByteBuf.toVector seqBuf)
                      handle exn => attachLine ln1 exn
                    val qualBuf = CharBuf.new seqLen
                    fun readQualLines (lastLn : int) : int =
                      if seqLen = 0 then
                        (case nextLineOpt r of
                           NONE =>
                             failBio (BioError.Format, "TRUNCATED_FASTQ_RECORD",
                                      "truncated FASTQ record after '+' line (missing qualities)",
                                      SOME lastLn, NONE)
                         | SOME (line, ln) =>
                             let val t = Ascii.trim line in
                               if t = "" then ln
                               else
                                 failBio (BioError.Format, "FASTQ_LENGTH_MISMATCH",
                                          "FASTQ sequence length (0) does not match quality length (" ^
                                          Int.toString (String.size t) ^ ")",
                                          SOME ln, NONE)
                             end)
                      else
                        let
                          fun go (prevLn : int) : int =
                            if CharBuf.length qualBuf >= seqLen then prevLn
                            else
                              case nextLineOpt r of
                                NONE =>
                                  failBio (BioError.Format, "TRUNCATED_FASTQ_RECORD",
                                           "truncated FASTQ quality lines (expected " ^
                                           Int.toString seqLen ^ " bytes, got " ^
                                           Int.toString (CharBuf.length qualBuf) ^ ")",
                                           SOME prevLn, NONE)
                              | SOME (line, ln) =>
                                  let
                                    val t = Ascii.trim line
                                    val () = recBytes := IntInf.+ (!recBytes, IntInf.fromInt (String.size line))
                                    val () = checkRecordByteLimit (lim, !recBytes, ln)
                                    val () = CharBuf.pushString (qualBuf, t)
                                      handle exn => attachLine ln exn
                                  in
                                    go ln
                                  end
                        in
                          go lastLn
                        end
                    val ln4 = readQualLines ln3
                    val qualStr = CharBuf.toString qualBuf
                    val () =
                      if String.size qualStr <> seqLen then
                        failBio (BioError.Format, "FASTQ_LENGTH_MISMATCH",
                                 "FASTQ sequence length (" ^ Int.toString seqLen ^
                                 ") does not match quality length (" ^ Int.toString (String.size qualStr) ^ ")",
                                 SOME ln4, NONE)
                      else ()
                    val qual =
                      BioSeq.qualFromString enc qualStr
                      handle exn => attachLine ln4 exn
                  in
                    SOME {id = id, description = desc, seq = seq, qual = qual}
                  end
            end
      end

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       BioBgzf.autoClose (#auto r)
       handle exn => wrapExn exn)

  (* ---- Streaming Writer ---- *)

  fun openWriter (enc : BioSeq.qual_encoding) (sink : ByteSink.sink) : writer =
    {enc = enc, sink = sink, closed = ref false}

  fun writeRecord (w : writer, item : record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "FASTQ writer is closed", NONE, NONE)
    else
      let
        val id = #id item
        val () =
          if id = "" orelse CharVector.exists Ascii.isSpace id then
            failBio (BioError.InvalidArgument, "INVALID_FASTQ_ID",
                     "FASTQ record id must be non-empty and contain no whitespace", NONE, NONE)
          else ()
        val () =
          case #description item of
            NONE => ()
          | SOME d =>
              if CharVector.exists (fn c => c = #"\n" orelse c = #"\r") d then
                failBio (BioError.InvalidArgument, "INVALID_FASTQ_DESC",
                         "FASTQ record description must not contain newlines", NONE, NONE)
              else ()
        val seqLen = BioSeq.length (#seq item)
        val qualLen = BioSeq.qualLength (#qual item)
        val () =
          if seqLen <> qualLen then
            failBio (BioError.Format, "FASTQ_LENGTH_MISMATCH",
                     "FASTQ sequence length (" ^ Int.toString seqLen ^
                     ") does not match quality length (" ^ Int.toString qualLen ^ ")",
                     NONE, NONE)
          else ()
        val sink = #sink w
        val hdr =
          case #description item of
            NONE => "@" ^ id ^ "\n"
          | SOME d =>
              if d = "" then "@" ^ id ^ "\n"
              else "@" ^ id ^ " " ^ d ^ "\n"
        val qualStr = BioSeq.qualToString (#enc w) (#qual item)
      in
        ByteSink.writeString (sink, hdr);
        ByteSink.writeBytes (sink, BioSeq.toBytes (#seq item));
        ByteSink.writeString (sink, "\n+\n");
        ByteSink.writeString (sink, qualStr);
        ByteSink.writeString (sink, "\n")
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

  fun format (enc : BioSeq.qual_encoding) (recs : record list) : string =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val w = openWriter enc sink
      val () = List.app (fn r => writeRecord (w, r)) recs
      val () = closeWriter w
    in
      Byte.bytesToString (finish ())
    end

  (* ---- Synchronized Paired-End Reader ---- *)

  fun stripPairSuffix (id : string) : string =
    let val n = String.size id in
      if n >= 2 andalso String.sub (id, n - 2) = #"/" then
        let val last = String.sub (id, n - 1) in
          if last = #"1" orelse last = #"2" then String.substring (id, 0, n - 2)
          else id
        end
      else id
    end

  fun openPairedReader (cfg : read_config) (src1 : ByteSource.source, src2 : ByteSource.source) : paired_reader =
    let
      val r1 = openReader cfg src1
      val r2 = openReader cfg src2 handle exn => (closeReader r1 handle _ => (); raise exn)
    in
      {r1 = r1, r2 = r2}
    end

  fun nextPair (pr : paired_reader) : (record * record) option =
    case (nextRecord (#r1 pr), nextRecord (#r2 pr)) of
      (NONE, NONE) => NONE
    | (SOME _, NONE) =>
        failBio (BioError.Format, "PAIRED_EOF_MISMATCH",
                 "paired-end R2 stream ended before R1", NONE, NONE)
    | (NONE, SOME _) =>
        failBio (BioError.Format, "PAIRED_EOF_MISMATCH",
                 "paired-end R1 stream ended before R2", NONE, NONE)
    | (SOME rec1, SOME rec2) =>
        if stripPairSuffix (#id rec1) <> stripPairSuffix (#id rec2) then
          failBio (BioError.Format, "PAIRED_ID_MISMATCH",
                   "paired-end read IDs disagree: '" ^ #id rec1 ^ "' vs '" ^ #id rec2 ^ "'",
                   NONE, NONE)
        else
          SOME (rec1, rec2)

  fun closePairedReader (pr : paired_reader) : unit =
    (closeReader (#r1 pr) handle _ => ();
     closeReader (#r2 pr))

  (* ---- Quality Trimming ---- *)

  fun trimQuality {cutoff : int, minLength : int} (item : record) : record option =
    if minLength < 0 then
      failBio (BioError.InvalidArgument, "NEGATIVE_MIN_LENGTH",
               "trimQuality minLength must be >= 0, got " ^ Int.toString minLength,
               NONE, NONE)
    else if BioSeq.length (#seq item) <> BioSeq.qualLength (#qual item) then
      failBio (BioError.Format, "FASTQ_LENGTH_MISMATCH",
               "FASTQ sequence length (" ^ Int.toString (BioSeq.length (#seq item)) ^
               ") does not match quality length (" ^ Int.toString (BioSeq.qualLength (#qual item)) ^ ")",
               NONE, NONE)
    else
      let
        val (start, stop) = BioSeq.trimMott {cutoff = cutoff} (#qual item)
        val len = stop - start
      in
        if len < minLength orelse (len = 0 andalso minLength > 0) then NONE
        else
          let
            val seqSlice = BioSeq.slice (#seq item, start, len)
            val phredVec = BioSeq.qualToPhred (#qual item)
            val qualSliceVec = Word8VectorSlice.vector (Word8VectorSlice.slice (phredVec, start, SOME len))
            val newQual = BioSeq.qualFromPhred qualSliceVec
          in
            SOME {
              id = #id item,
              description = #description item,
              seq = seqSlice,
              qual = newQual
            }
          end
      end

  (* ---- Bounded-Memory FastQC Summary ---- *)

  val numPhredBins : int = 94
  val zero64 : Int64.int = Int64.fromInt 0
  val one64 : Int64.int = Int64.fromInt 1

  fun newHist () : Int64.int Array.array =
    Array.array (numPhredBins, zero64)

  fun summarizeReader (r : reader) : qc_summary =
    let
      val readCount = ref (IntInf.fromInt 0)
      val totalBases = ref (IntInf.fromInt 0)
      val gcCount = ref (IntInf.fromInt 0)
      val q20Count = ref (IntInf.fromInt 0)
      val q30Count = ref (IntInf.fromInt 0)
      val minLen = ref 0
      val maxLen = ref 0
      val dummyHist = Array.array (0, zero64)
      val cycleHists : Int64.int Array.array DynArray.t = DynArray.new (128, dummyHist)

      fun ensureCycles (len : int) : unit =
        let
          val () =
            case #maxRecordBytes (#limits (#cfg r)) of
              NONE => ()
            | SOME cap =>
                let
                  val estBytes = IntInf.* (IntInf.fromInt len, IntInf.fromInt (numPhredBins * 8))
                in
                  if IntInf.> (estBytes, cap) then
                    failBio (BioError.LimitExceeded, "QC_CYCLE_LIMIT_EXCEEDED",
                             "FASTQ read length (" ^ Int.toString len ^
                             ") per-cycle histogram budget exceeds maxRecordBytes",
                             NONE, NONE)
                  else ()
                end
          fun go () =
            if DynArray.length cycleHists >= len then ()
            else (DynArray.push (cycleHists, newHist ()); go ())
        in
          go ()
        end

      fun processRead (item : record) : unit =
        let
          val seqBytes = BioSeq.toBytes (#seq item)
          val qualBytes = BioSeq.qualToPhred (#qual item)
          val len = Word8Vector.length seqBytes
          val () =
            if len <> Word8Vector.length qualBytes then
              failBio (BioError.Format, "FASTQ_LENGTH_MISMATCH",
                       "FASTQ sequence length does not match quality length", NONE, NONE)
            else ()
          val () = ensureCycles len
          val gcInRead = ref 0
          val q20InRead = ref 0
          val q30InRead = ref 0
          fun baseLoop i =
            if i >= len then ()
            else
              let
                val b = Word8Vector.sub (seqBytes, i)
                val q = Word8.toInt (Word8Vector.sub (qualBytes, i))
                val hist = DynArray.sub (cycleHists, i)
              in
                if b = 0wx43 orelse b = 0wx47 orelse b = 0wx63 orelse b = 0wx67 then
                  gcInRead := !gcInRead + 1
                else ();
                if q >= 20 then q20InRead := !q20InRead + 1 else ();
                if q >= 30 then q30InRead := !q30InRead + 1 else ();
                Array.update (hist, q, Int64.+ (Array.sub (hist, q), one64));
                baseLoop (i + 1)
              end
          val () = baseLoop 0
        in
          if !readCount = IntInf.fromInt 0 then
            (minLen := len; maxLen := len)
          else
            (if len < !minLen then minLen := len else ();
             if len > !maxLen then maxLen := len else ());
          readCount := IntInf.+ (!readCount, IntInf.fromInt 1);
          totalBases := IntInf.+ (!totalBases, IntInf.fromInt len);
          gcCount := IntInf.+ (!gcCount, IntInf.fromInt (!gcInRead));
          q20Count := IntInf.+ (!q20Count, IntInf.fromInt (!q20InRead));
          q30Count := IntInf.+ (!q30Count, IntInf.fromInt (!q30InRead))
        end

      fun streamLoop () : unit =
        case nextRecord r of
          NONE => ()
        | SOME item => (processRead item; streamLoop ())

      val () = streamLoop ()

      fun computeCycle (idx : int) : cycle_stats =
        let
          val hist = DynArray.sub (cycleHists, idx)
          fun sumPass (q : int, cnt : Int64.int, wSum : IntInf.int) : Int64.int * IntInf.int =
            if q >= numPhredBins then (cnt, wSum)
            else
              let val c = Array.sub (hist, q) in
                if c = zero64 then sumPass (q + 1, cnt, wSum)
                else
                  sumPass (q + 1,
                           Int64.+ (cnt, c),
                           IntInf.+ (wSum, IntInf.* (Int64.toLarge c, IntInf.fromInt q)))
              end
          val (total64, wSumInf) = sumPass (0, zero64, IntInf.fromInt 0)
          val totalInf = Int64.toLarge total64
        in
          if total64 = zero64 then
            {cycle = idx + 1, count = totalInf, mean = 0.0,
             q10 = 0, q25 = 0, median = 0, q75 = 0, q90 = 0}
          else
            let
              fun targetFor (num : int, den : int) : IntInf.int =
                let
                  val t = IntInf.div (IntInf.+ (IntInf.* (totalInf, IntInf.fromInt num),
                                                IntInf.fromInt (den - 1)),
                                      IntInf.fromInt den)
                in
                  if IntInf.< (t, IntInf.fromInt 1) then IntInf.fromInt 1 else t
                end
              val t10 = targetFor (10, 100)
              val t25 = targetFor (25, 100)
              val t50 = targetFor (50, 100)
              val t75 = targetFor (75, 100)
              val t90 = targetFor (90, 100)
              fun qPass (q : int, cum : IntInf.int, v10 : int, v25 : int, v50 : int, v75 : int, v90 : int)
                  : int * int * int * int * int =
                if q >= numPhredBins then (v10, v25, v50, v75, v90)
                else
                  let
                    val c = Int64.toLarge (Array.sub (hist, q))
                    val cum' = IntInf.+ (cum, c)
                    val v10' = if v10 < 0 andalso IntInf.>= (cum', t10) then q else v10
                    val v25' = if v25 < 0 andalso IntInf.>= (cum', t25) then q else v25
                    val v50' = if v50 < 0 andalso IntInf.>= (cum', t50) then q else v50
                    val v75' = if v75 < 0 andalso IntInf.>= (cum', t75) then q else v75
                    val v90' = if v90 < 0 andalso IntInf.>= (cum', t90) then q else v90
                  in
                    qPass (q + 1, cum', v10', v25', v50', v75', v90')
                  end
              val (q10, q25, q50, q75, q90) = qPass (0, IntInf.fromInt 0, ~1, ~1, ~1, ~1, ~1)
              val mean = Real.fromLargeInt wSumInf / Real.fromLargeInt totalInf
            in
              {cycle = idx + 1, count = totalInf, mean = mean,
               q10 = q10, q25 = q25, median = q50, q75 = q75, q90 = q90}
            end
        end

      val nCycles = DynArray.length cycleHists
      val perCycle = Vector.tabulate (nCycles, computeCycle)
      val rc = !readCount
      val tb = !totalBases
      val meanLength =
        if rc = IntInf.fromInt 0 then 0.0
        else Real.fromLargeInt tb / Real.fromLargeInt rc
      val gcFraction =
        if tb = IntInf.fromInt 0 then 0.0
        else Real.fromLargeInt (!gcCount) / Real.fromLargeInt tb
      val q20Fraction =
        if tb = IntInf.fromInt 0 then 0.0
        else Real.fromLargeInt (!q20Count) / Real.fromLargeInt tb
      val q30Fraction =
        if tb = IntInf.fromInt 0 then 0.0
        else Real.fromLargeInt (!q30Count) / Real.fromLargeInt tb
    in
      {readCount = rc,
       totalBases = tb,
       minLength = !minLen,
       maxLength = !maxLen,
       meanLength = meanLength,
       gcFraction = gcFraction,
       q20Fraction = q20Fraction,
       q30Fraction = q30Fraction,
       perCycle = perCycle}
    end
end
