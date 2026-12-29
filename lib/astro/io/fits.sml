(* Pure-SML FITS 4.0 container reader, validator, writer, tile-compression
   engine (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`), `.fits.gz`
   wrapper, `CHECKSUM`/`DATASUM` verifier, and lossless surgical HDU editor.

   Implements: FITS *)
structure Fits :> FITS =
struct
  datatype card_value =
      ValLogical of bool
    | ValInt of IntInf.int
    | ValReal of real
    | ValComplex of Complex.t
    | ValString of string
    | ValEmpty

  datatype card =
      KeyCard of {
        keyword : string,
        value : card_value,
        comment : string option
      }
    | CommentCard of string
    | HistoryCard of string
    | BlankCard of string

  type header = {
    cards : card list,
    rawBytes : Word8Vector.vector option
  }

  datatype tile_compression =
      TileNoCompress
    | TileGzip1
    | TileGzip2
    | TileRice1 of {blockSize : int, bytePix : int}
    | TilePlio1
    | TileHcompress1 of {scale : real, smooth : bool}

  datatype tile_quantize =
      QuantNone
    | QuantSubtractiveDither1 of {qLevel : real, seed : int}
    | QuantSubtractiveDither2 of {qLevel : real, seed : int}

  type tile_config = {
    compression : tile_compression,
    tileShape : int list option,
    quantize : tile_quantize
  }

  datatype hdu_kind =
      Primary
    | ImageExt
    | AsciiTableExt
    | BinTableExt
    | CompressedImageExt
    | CompressedTableExt
    | UnknownExt of string

  type hdu_summary = {
    index : int,
    kind : hdu_kind,
    extname : string option,
    extver : int option,
    header : header,
    headerOffset : IntInf.int,
    headerBytes : IntInf.int,
    dataOffset : IntInf.int,
    dataBytes : IntInf.int,
    paddedDataBytes : IntInf.int
  }

  datatype hdu_data =
      NoData
    | ImageData of FitsArray.t
    | TableData of FitsTable.t
    | RawData of Word8Vector.vector

  type hdu = {
    kind : hdu_kind,
    header : header,
    data : hdu_data
  }

  type document = hdu vector

  type read_options = {
    limits : AstroLimits.t,
    strict : bool,
    verifyChecksums : bool,
    autoGunzip : bool,
    decompressTiles : bool
  }

  type write_options = {
    writeChecksums : bool,
    gzipOutput : bool
  }

  val blockBytes = 2880
  val cardBytes = 80
  val cardsPerBlock = 36

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  val emptyHeader : header = {cards = [], rawBytes = NONE}

  val defaultReadOptions : read_options = {
    limits = AstroLimits.default,
    strict = false,
    verifyChecksums = false,
    autoGunzip = true,
    decompressTiles = true
  }

  val defaultWriteOptions : write_options = {
    writeChecksums = false,
    gzipOutput = false
  }

  (* ---- String & Number Helpers ---- *)

  fun trimRightSpaces s =
    Ascii.trimRightWith (fn c => c = #" ") s

  fun trimLeftSpaces s =
    Ascii.trimLeftWith (fn c => c = #" ") s

  fun trimSpaces s =
    trimLeftSpaces (trimRightSpaces s)

  fun padSpaces (n : int) : string =
    if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")

  fun padRightSpaces (w : int, s : string) : string =
    let
      val len = String.size s
    in
      if len >= w then s else s ^ padSpaces (w - len)
    end

  fun padLeftSpaces (w : int, s : string) : string =
    let
      val len = String.size s
    in
      if len >= w then s else padSpaces (w - len) ^ s
    end

  fun normKeyword (k : string) : string =
    let
      val t = Ascii.toUpper (Ascii.trim k)
    in
      if Ascii.startsWith {prefix = "HIERARCH ", text = t} then
        let
          val rest = String.extract (t, 9, NONE)
          val toks = String.tokens Ascii.isSpace rest
        in
          "HIERARCH " ^ String.concatWith " " toks
        end
      else
        t
    end

  fun isValidStandardKeyword (k : string) : bool =
    let
      val n = String.size k
      fun okChar c =
        (c >= #"A" andalso c <= #"Z")
        orelse (c >= #"0" andalso c <= #"9")
        orelse c = #"-"
        orelse c = #"_"
    in
      n >= 1 andalso n <= 8 andalso CharVector.all okChar k
    end

  fun intInfFitsInt (n : IntInf.int) : bool =
    let
      val loOk = case Int.minInt of NONE => true | SOME m => IntInf.<= (Int.toLarge m, n)
      val hiOk = case Int.maxInt of NONE => true | SOME m => IntInf.<= (n, Int.toLarge m)
    in
      loOk andalso hiOk
    end

  fun intInfFitsInt64 (n : IntInf.int) : bool =
    let
      val loOk = case Int64.minInt of NONE => true | SOME m => IntInf.<= (Int64.toLarge m, n)
      val hiOk = case Int64.maxInt of NONE => true | SOME m => IntInf.<= (n, Int64.toLarge m)
    in
      loOk andalso hiOk
    end

  fun smlNumToFits (s : string) : string =
    String.map (fn #"~" => #"-" | #"e" => #"E" | c => c) s

  fun parseFitsIntInf (s : string) : IntInf.int option =
    let
      val t = trimSpaces s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if start >= n then NONE
          else
            let
              fun loop (i, acc : IntInf.int) =
                if i >= n then
                  SOME (if neg then IntInf.~ acc else acc)
                else
                  let
                    val c = String.sub (t, i)
                  in
                    if c >= #"0" andalso c <= #"9" then
                      loop (i + 1, IntInf.+ (IntInf.* (acc, 10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
                    else NONE
                  end
            in
              loop (start, 0)
            end
        end
    end

  fun parseFitsReal (s : string) : real option =
    let
      val t = trimSpaces s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          fun isDig c = c >= #"0" andalso c <= #"9"
          fun scanDigs i = if i < n andalso isDig (String.sub (t, i)) then scanDigs (i + 1) else i
          val (neg, i0) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val i1 = scanDigs i0
          val intDigs = i1 - i0
          val (hasDot, i2, fracDigs) =
            if i1 < n andalso String.sub (t, i1) = #"." then
              let val j = scanDigs (i1 + 1) in (true, j, j - (i1 + 1)) end
            else (false, i1, 0)
        in
          if intDigs = 0 andalso fracDigs = 0 then NONE
          else
            let
              val intPart = if intDigs = 0 then "0" else String.substring (t, i0, intDigs)
              val fracPart =
                if hasDot then
                  if fracDigs = 0 then ".0" else "." ^ String.substring (t, i1 + 1, fracDigs)
                else ""
              val expOpt =
                if i2 = n then SOME ""
                else
                  let val ec = String.sub (t, i2) in
                    if ec = #"e" orelse ec = #"E" orelse ec = #"d" orelse ec = #"D" then
                      let
                        val (eNeg, e0) =
                          if i2 + 1 < n andalso String.sub (t, i2 + 1) = #"-" then (true, i2 + 2)
                          else if i2 + 1 < n andalso String.sub (t, i2 + 1) = #"+" then (false, i2 + 2)
                          else (false, i2 + 1)
                        val e1 = scanDigs e0
                      in
                        if e1 > e0 andalso e1 = n then
                          SOME ("e" ^ (if eNeg then "~" else "") ^ String.substring (t, e0, e1 - e0))
                        else NONE
                      end
                    else NONE
                  end
            in
              case expOpt of
                NONE => NONE
              | SOME expPart =>
                  let
                    val sml = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
                  in
                    case Real.fromString sml of
                      SOME r => if Real.isFinite r then SOME r else NONE
                    | NONE => NONE
                  end
            end
        end
    end

  fun formatFitsReal (x : real) : string =
    if not (Real.isFinite x) then
      fail (AstroError.InvalidArgument, "Fits.header", "non-finite real in FITS header")
    else
      let
        val raw = smlNumToFits (Real.fmt (StringCvt.GEN (SOME 15)) x)
        val hasDotOrExp =
          CharVector.exists (fn c => c = #"." orelse c = #"E") raw
      in
        if hasDotOrExp then raw else raw ^ ".0"
      end

  (* ---- FITS 32-Bit 1's-Complement Checksum & DATASUM ---- *)

  val allOnes32 : Word32.word = Word32.notb 0w0

  fun sum1c (a : Word32.word, b : Word32.word) : Word32.word =
    let
      val s = Word32.+ (a, b)
    in
      if Word32.< (s, a) then Word32.+ (s, 0w1) else s
    end

  fun addDatasumBytes (init : Word32.word, v : Word8Vector.vector, off : int, len : int) : Word32.word =
    let
      val stop = off + len
      fun loop (i, acc : Word32.word) =
        if i + 4 <= stop then
          let
            val w = Binary.getU32BE (v, i)
          in
            loop (i + 4, sum1c (acc, w))
          end
        else if i < stop then
          let
            fun bAt k =
              if i + k < stop then Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + k)))
              else 0w0
            val w =
              Word32.orb (
                Word32.orb (Word32.<< (bAt 0, 0w24), Word32.<< (bAt 1, 0w16)),
                Word32.orb (Word32.<< (bAt 2, 0w8), bAt 3))
          in
            sum1c (acc, w)
          end
        else
          acc
    in
      loop (off, init)
    end

  fun datasum (v : Word8Vector.vector) : Word32.word =
    addDatasumBytes (0w0, v, 0, Word8Vector.length v)

  fun datasumSourceRange (src : ByteSource.source, offset : IntInf.int, length : IntInf.int) : Word32.word =
    let
      val chunkMax : IntInf.int = 65536
      fun loop (pos : IntInf.int, rem : IntInf.int, acc : Word32.word) =
        if rem <= 0 then acc
        else
          let
            val take = IntInf.toInt (if rem < chunkMax then rem else chunkMax)
            val v = ByteSource.readExact (src, pos, take)
            val acc' = addDatasumBytes (acc, v, 0, Word8Vector.length v)
          in
            loop (IntInf.+ (pos, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take), acc')
          end
    in
      loop (offset, length, 0w0)
    end

  fun encodeChecksum (w : Word32.word) : string =
    let
      fun isExcluded c =
        (c >= 0x3A andalso c <= 0x40) orelse (c >= 0x5B andalso c <= 0x60)
      val ch = Array.array (16, 0)
      fun fillByte col =
        if col >= 4 then ()
        else
          let
            val shift = Word.fromInt (24 - 8 * col)
            val byteVal = Word32.toInt (Word32.andb (Word32.>> (w, shift), 0wxFF))
            val q = byteVal div 4 + 0x30
            val r = byteVal mod 4
            fun adjustPair (i0, i1) =
              let
                fun loop () =
                  let
                    val c0 = Array.sub (ch, i0)
                    val c1 = Array.sub (ch, i1)
                  in
                    if isExcluded c0 orelse isExcluded c1 then (
                      Array.update (ch, i0, c0 + 1);
                      Array.update (ch, i1, c1 - 1);
                      loop ()
                    ) else ()
                  end
              in
                loop ()
              end
          in
            Array.update (ch, col, q + r);
            Array.update (ch, col + 4, q);
            Array.update (ch, col + 8, q);
            Array.update (ch, col + 12, q);
            adjustPair (col, col + 4);
            adjustPair (col + 8, col + 12);
            fillByte (col + 1)
          end
      val () = fillByte 0
    in
      CharVector.tabulate (16, fn i =>
        let
          val srcIdx = if i = 0 then 15 else i - 1
        in
          Char.chr (Array.sub (ch, srcIdx))
        end)
    end

  (* ---- Header Operations ---- *)

  fun headerFromCards (cards : card list) : header =
    {cards = cards, rawBytes = NONE}

  fun headerCards (hdr : header) : card list =
    #cards hdr

  fun getCard (hdr : header, key : string) : (card_value * string option) option =
    let
      val target = normKeyword key
      fun search [] = NONE
        | search (KeyCard {keyword, value, comment} :: rest) =
            if normKeyword keyword = target then SOME (value, comment)
            else search rest
        | search (_ :: rest) = search rest
    in
      search (#cards hdr)
    end

  fun getString (hdr : header, key : string) : string option =
    case getCard (hdr, key) of
      SOME (ValString s, _) => SOME (trimRightSpaces s)
    | _ => NONE

  fun getInt (hdr : header, key : string) : int option =
    case getCard (hdr, key) of
      SOME (ValInt n, _) => if intInfFitsInt n then SOME (IntInf.toInt n) else NONE
    | _ => NONE

  fun getInt64 (hdr : header, key : string) : Int64.int option =
    case getCard (hdr, key) of
      SOME (ValInt n, _) => if intInfFitsInt64 n then SOME (Int64.fromLarge n) else NONE
    | _ => NONE

  fun getReal (hdr : header, key : string) : real option =
    case getCard (hdr, key) of
      SOME (ValReal r, _) => SOME r
    | SOME (ValInt n, _) => SOME (Real.fromLargeInt n)
    | _ => NONE

  fun getBool (hdr : header, key : string) : bool option =
    case getCard (hdr, key) of
      SOME (ValLogical b, _) => SOME b
    | _ => NONE

  fun setCard (hdr : header, key : string, value : card_value, comment : string option) : header =
    let
      val nk = normKeyword key
      val newCard = KeyCard {keyword = nk, value = value, comment = comment}
      fun replace ([], replaced) =
            if replaced then [] else [newCard]
        | replace ((c as KeyCard {keyword, ...}) :: rest, replaced) =
            if not replaced andalso normKeyword keyword = nk then
              newCard :: replace (rest, true)
            else
              c :: replace (rest, replaced)
        | replace (c :: rest, replaced) =
            c :: replace (rest, replaced)
    in
      {cards = replace (#cards hdr, false), rawBytes = NONE}
    end

  fun addComment (hdr : header, text : string) : header =
    {cards = #cards hdr @ [CommentCard text], rawBytes = NONE}

  fun addHistory (hdr : header, text : string) : header =
    {cards = #cards hdr @ [HistoryCard text], rawBytes = NONE}

  fun removeCard (hdr : header, key : string) : header =
    let
      val nk = normKeyword key
      fun keep c =
        case c of
          KeyCard {keyword, ...} => normKeyword keyword <> nk
        | _ => true
    in
      {cards = List.filter keep (#cards hdr), rawBytes = NONE}
    end

  (* ---- 80-Byte Header Parsing ---- *)

  fun parseQuotedString (ctx : string, strict : bool, rest : string) : string * string option =
    let
      val n = String.size rest
      fun skipSpaces i =
        if i < n andalso String.sub (rest, i) = #" " then skipSpaces (i + 1)
        else i
      val q0 = skipSpaces 0
    in
      if q0 >= n orelse String.sub (rest, q0) <> #"'" then
        fail (AstroError.FormatError, ctx, "expected opening quote in FITS string")
      else
        let
          val buf = CharBuf.new 64
          fun scan i =
            if i >= n then
              if strict then
                fail (AstroError.FormatError, ctx, "unterminated FITS string literal")
              else
                (CharBuf.toString buf, NONE)
            else
              let
                val c = String.sub (rest, i)
              in
                if c = #"'" then
                  if i + 1 < n andalso String.sub (rest, i + 1) = #"'" then (
                    CharBuf.pushChar (buf, #"'");
                    scan (i + 2)
                  ) else
                    let
                      val after = skipSpaces (i + 1)
                      val cmt =
                        if after < n andalso String.sub (rest, after) = #"/" then
                          let
                            val rawC = String.extract (rest, after + 1, NONE)
                            val cTrim = trimRightSpaces rawC
                            val cTrim' =
                              if String.size cTrim > 0 andalso String.sub (cTrim, 0) = #" " then
                                String.extract (cTrim, 1, NONE)
                              else cTrim
                          in
                            if cTrim' = "" then NONE else SOME cTrim'
                          end
                        else if strict andalso after < n then
                          fail (AstroError.FormatError, ctx, "unexpected trailing characters after FITS string")
                        else NONE
                    in
                      (CharBuf.toString buf, cmt)
                    end
                else (
                  CharBuf.pushChar (buf, c);
                  scan (i + 1)
                )
              end
        in
          scan (q0 + 1)
        end
    end

  fun splitValueAndComment (rest : string) : string * string option =
    let
      val n = String.size rest
      fun findSlash (i, inParen) =
        if i >= n then (rest, NONE)
        else
          let
            val c = String.sub (rest, i)
          in
            if c = #"(" then findSlash (i + 1, true)
            else if c = #")" then findSlash (i + 1, false)
            else if not inParen andalso c = #"/" then
              let
                val vPart = String.substring (rest, 0, i)
                val cRaw = trimRightSpaces (String.extract (rest, i + 1, NONE))
                val cClean =
                  if String.size cRaw > 0 andalso String.sub (cRaw, 0) = #" " then
                    String.extract (cRaw, 1, NONE)
                  else cRaw
              in
                (vPart, if cClean = "" then NONE else SOME cClean)
              end
            else
              findSlash (i + 1, inParen)
          end
    in
      findSlash (0, false)
    end

  fun parseValueAndComment (ctx : string, strict : bool, rest : string) : card_value * string option =
    let
      val trimmed = trimLeftSpaces rest
    in
      if trimmed = "" then (ValEmpty, NONE)
      else if String.sub (trimmed, 0) = #"'" then
        let
          val (s, cmt) = parseQuotedString (ctx, strict, trimmed)
        in
          (ValString s, cmt)
        end
      else
        let
          val (vPart, cmt) = splitValueAndComment trimmed
          val vt = trimSpaces vPart
        in
          if vt = "" then (ValEmpty, cmt)
          else if vt = "T" then (ValLogical true, cmt)
          else if vt = "F" then (ValLogical false, cmt)
          else if String.sub (vt, 0) = #"(" then
            let
              val len = String.size vt
            in
              if len < 3 orelse String.sub (vt, len - 1) <> #")" then
                fail (AstroError.FormatError, ctx, "malformed complex FITS card value: " ^ vt)
              else
                let
                  val inner = String.substring (vt, 1, len - 2)
                in
                  case String.fields (fn c => c = #",") inner of
                    [reStr, imStr] =>
                      (case (parseFitsReal reStr, parseFitsReal imStr) of
                         (SOME re, SOME im) => (ValComplex (Complex.rect (re, im)), cmt)
                       | _ => fail (AstroError.FormatError, ctx, "invalid complex components: " ^ vt))
                  | _ => fail (AstroError.FormatError, ctx, "expected (re, im) complex value: " ^ vt)
                end
            end
          else
            case parseFitsIntInf vt of
              SOME iv => (ValInt iv, cmt)
            | NONE =>
                (case parseFitsReal vt of
                   SOME rv => (ValReal rv, cmt)
                 | NONE =>
                     if strict then
                       fail (AstroError.FormatError, ctx, "unrecognized FITS card value: " ^ vt)
                     else
                       (ValString vt, cmt))
        end
    end

  fun endsWithAmpersand (s : string) : bool =
    let
      val t = trimRightSpaces s
      val n = String.size t
    in
      n > 0 andalso String.sub (t, n - 1) = #"&"
    end

  fun stripTrailingAmpersand (s : string) : string =
    let
      val t = trimRightSpaces s
      val n = String.size t
    in
      String.substring (t, 0, n - 1)
    end

  fun parseHeaderBlockFromSource (ctx : string, opts : read_options, src : ByteSource.source, startOff : IntInf.int)
      : header * IntInf.int =
    let
      val lim = #limits opts
      val strict = #strict opts
      val srcSize = ByteSource.size src
      val maxCards = #maxHeaderCards lim
      val maxBytes = #maxFileBytes lim
      val rawBuf = ByteBuf.new 2880
      val cardCountRef = ref 0
      val cardsRevRef : card list ref = ref []
      val pendingContRef : (string * string list * string option) option ref = ref NONE

      fun flushPending () =
        case !pendingContRef of
          NONE => ()
        | SOME (kw, segsRev, cmtOpt) => (
            cardsRevRef := KeyCard {
              keyword = kw,
              value = ValString (trimRightSpaces (String.concat (List.rev segsRev))),
              comment = cmtOpt
            } :: (!cardsRevRef);
            pendingContRef := NONE
          )

      fun pushCard c = (
        flushPending ();
        cardsRevRef := c :: (!cardsRevRef)
      )

      fun checkCardChars (line : string) =
        if not strict then ()
        else
          let
            fun ok i =
              if i >= cardBytes then ()
              else
                let
                  val ord = Char.ord (String.sub (line, i))
                in
                  if ord < 32 orelse ord > 126 then
                    fail (AstroError.FormatError, ctx, "non-printable ASCII byte in FITS header card")
                  else ok (i + 1)
                end
          in
            ok 0
          end

      fun processCard (line : string) : bool =
        let
          val () = checkCardChars line
          val kwRaw = String.substring (line, 0, 8)
          val kwTrim = trimRightSpaces kwRaw
          val eqSep = String.substring (line, 8, 2)
        in
          if kwTrim = "END" andalso eqSep = "  " then (
            if strict andalso trimRightSpaces (String.extract (line, 3, NONE)) <> "" then
              fail (AstroError.FormatError, ctx, "END card contains non-blank trailing characters")
            else ();
            flushPending ();
            true
          ) else (
            cardCountRef := !cardCountRef + 1;
            if !cardCountRef > maxCards then
              fail (AstroError.LimitExceeded, ctx, "FITS header card count exceeds limits.maxHeaderCards")
            else ();
            if kwRaw = "        " then
              pushCard (BlankCard (trimRightSpaces (String.extract (line, 8, NONE))))
            else if kwRaw = "COMMENT " then
              pushCard (CommentCard (trimRightSpaces (String.extract (line, 8, NONE))))
            else if kwRaw = "HISTORY " then
              pushCard (HistoryCard (trimRightSpaces (String.extract (line, 8, NONE))))
            else if kwRaw = "CONTINUE" andalso eqSep = "  " then
              (case !pendingContRef of
                 SOME (pKw, segsRev, pCmt) =>
                   let
                     val (seg, segCmt) = parseQuotedString (ctx, strict, trimLeftSpaces (String.extract (line, 10, NONE)))
                     val combinedCmt = case pCmt of SOME _ => pCmt | NONE => segCmt
                   in
                     if endsWithAmpersand seg then
                       pendingContRef := SOME (pKw, stripTrailingAmpersand seg :: segsRev, combinedCmt)
                     else (
                       pendingContRef := NONE;
                       cardsRevRef := KeyCard {
                         keyword = pKw,
                         value = ValString (trimRightSpaces (String.concat (List.rev (trimRightSpaces seg :: segsRev)))),
                         comment = combinedCmt
                       } :: (!cardsRevRef)
                     )
                   end
               | NONE =>
                   pushCard (CommentCard ("CONTINUE " ^ trimRightSpaces (String.extract (line, 10, NONE)))))
            else if Ascii.startsWith {prefix = "HIERARCH ", text = Ascii.toUpper line} then
              let
                val rest = String.extract (line, 9, NONE)
                val n = String.size rest
                fun findEq i =
                  if i >= n then NONE
                  else if String.sub (rest, i) = #"=" then SOME i
                  else findEq (i + 1)
              in
                case findEq 0 of
                  SOME eqPos =>
                    let
                      val hKey = normKeyword ("HIERARCH " ^ String.substring (rest, 0, eqPos))
                      val (v, cmt) = parseValueAndComment (ctx, strict, String.extract (rest, eqPos + 1, NONE))
                    in
                      case v of
                        ValString s =>
                          if endsWithAmpersand s then (
                            flushPending ();
                            pendingContRef := SOME (hKey, [stripTrailingAmpersand s], cmt)
                          ) else
                            pushCard (KeyCard {keyword = hKey, value = ValString (trimRightSpaces s), comment = cmt})
                      | _ => pushCard (KeyCard {keyword = hKey, value = v, comment = cmt})
                    end
                | NONE =>
                    pushCard (KeyCard {keyword = normKeyword (trimRightSpaces line), value = ValEmpty, comment = NONE})
              end
            else if eqSep = "= " then
              let
                val kwUp = Ascii.toUpper kwTrim
                val () =
                  if strict andalso not (isValidStandardKeyword kwUp) then
                    fail (AstroError.FormatError, ctx, "invalid FITS keyword: " ^ kwUp)
                  else ()
                val (v, cmt) = parseValueAndComment (ctx, strict, String.extract (line, 10, NONE))
              in
                case v of
                  ValString s =>
                    if endsWithAmpersand s then (
                      flushPending ();
                      pendingContRef := SOME (kwUp, [stripTrailingAmpersand s], cmt)
                    ) else
                      pushCard (KeyCard {keyword = kwUp, value = ValString (trimRightSpaces s), comment = cmt})
                | _ => pushCard (KeyCard {keyword = kwUp, value = v, comment = cmt})
              end
            else
              let
                val kwUp = Ascii.toUpper kwTrim
              in
                if kwUp = "COMMENT" then
                  pushCard (CommentCard (trimRightSpaces (String.extract (line, 8, NONE))))
                else if kwUp = "HISTORY" then
                  pushCard (HistoryCard (trimRightSpaces (String.extract (line, 8, NONE))))
                else if trimRightSpaces (String.extract (line, 8, NONE)) = "" then
                  pushCard (KeyCard {keyword = kwUp, value = ValEmpty, comment = NONE})
                else if strict then
                  fail (AstroError.FormatError, ctx, "malformed FITS card without '= ' indicator: " ^ kwUp)
                else
                  let
                    val tail = trimRightSpaces (String.extract (line, 8, NONE))
                  in
                    pushCard (KeyCard {keyword = kwUp, value = ValEmpty, comment = SOME tail})
                  end
              end;
            false
          )
        end

      fun readBlocks (pos : IntInf.int) =
        let
          val hdrSoFar = IntInf.- (pos, startOff)
          val () =
            if hdrSoFar + IntInf.fromInt blockBytes > maxBytes then
              fail (AstroError.LimitExceeded, ctx, "FITS header exceeds limits.maxFileBytes")
            else if IntInf.+ (pos, IntInf.fromInt blockBytes) > srcSize then
              fail (AstroError.FormatError, ctx, "unexpected EOF while reading FITS header block")
            else ()
          val blk = ByteSource.readExact (src, pos, blockBytes)
          val () = ByteBuf.pushBytes (rawBuf, blk)
          fun scanCards (cIdx, foundEnd) =
            if cIdx >= cardsPerBlock then foundEnd
            else
              let
                val off = cIdx * cardBytes
                val line = Byte.unpackStringVec (Word8VectorSlice.slice (blk, off, SOME cardBytes))
              in
                if foundEnd then (
                  if strict andalso trimRightSpaces line <> "" then
                    fail (AstroError.FormatError, ctx, "non-blank card after END in header block")
                  else ();
                  scanCards (cIdx + 1, true)
                ) else
                  let
                    val isEnd = processCard line
                  in
                    scanCards (cIdx + 1, isEnd)
                  end
              end
          val nextPos = IntInf.+ (pos, IntInf.fromInt blockBytes)
        in
          if scanCards (0, false) then nextPos
          else readBlocks nextPos
        end
      val endPos = readBlocks startOff
      val hdr : header = {
        cards = List.rev (!cardsRevRef),
        rawBytes = SOME (ByteBuf.toVector rawBuf)
      }
    in
      (hdr, endPos)
    end

  (* ---- 80-Byte Header Formatting ---- *)

  fun escapeFitsQuotes (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 4)
      fun loop i =
        if i >= n then ()
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"'" then (CharBuf.pushChar (buf, #"'"); CharBuf.pushChar (buf, #"'"))
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun fitCard80 (s : string) : string =
    let
      val n = String.size s
    in
      if n = cardBytes then s
      else if n < cardBytes then padRightSpaces (cardBytes, s)
      else String.substring (s, 0, cardBytes)
    end

  fun formatCommentSuffix (maxTotal : int, prefixLen : int, comment : string option) : string =
    case comment of
      NONE => ""
    | SOME c =>
        if c = "" then ""
        else
          let
            val avail = maxTotal - prefixLen
          in
            if avail <= 3 then ""
            else
              let
                val full = " / " ^ c
              in
                if String.size full <= avail then full
                else String.substring (full, 0, avail)
              end
          end

  fun emitStringCards (prefix : string, s : string, comment : string option, accRev : string list) : string list =
    let
      val ctx = "Fits.header"
      val escaped = escapeFitsQuotes s
      val pLen = String.size prefix
      val maxFirstContent = cardBytes - pLen - 2 (* opening ' and closing ' *)
    in
      if maxFirstContent < 0 then
        fail (AstroError.InvalidArgument, ctx, "FITS header card prefix exceeds 80-byte card limit")
      else if String.size escaped <= maxFirstContent then
        let
          val minInner = 8
          val padded =
            if String.size escaped < minInner andalso String.size prefix + 2 + minInner <= cardBytes then
              padRightSpaces (minInner, escaped)
            else escaped
          val base = prefix ^ "'" ^ padded ^ "'"
          val cmt = formatCommentSuffix (cardBytes, String.size base, comment)
        in
          fitCard80 (base ^ cmt) :: accRev
        end
      else if maxFirstContent < 1 then
        fail (AstroError.InvalidArgument, ctx, "FITS header card keyword too long for CONTINUE string")
      else
        (* Split across CONTINUE cards, never splitting an escaped '' pair *)
        let
          fun takeSafeChunk (str : string, maxChars : int) : string * string =
            let
              val len = String.size str
            in
              if maxChars <= 0 then ("", str)
              else if len <= maxChars then (str, "")
              else
                let
                  (* Check we don't split an odd trailing run of quotes in escaped string *)
                  fun countQuotesAtEnd (i, cnt) =
                    if i < 0 orelse String.sub (str, i) <> #"'" then cnt
                    else countQuotesAtEnd (i - 1, cnt + 1)
                  val cut =
                    if countQuotesAtEnd (maxChars - 1, 0) mod 2 = 1 then maxChars - 1
                    else maxChars
                in
                  (String.substring (str, 0, cut), String.extract (str, cut, NONE))
                end
            end
          val firstCap = maxFirstContent - 1 (* leave 1 char for '&' *)
          val (c0, rest0) = takeSafeChunk (escaped, firstCap)
          val firstLine = fitCard80 (prefix ^ "'" ^ c0 ^ "&'")
          fun contLoop (rem : string, acc : string list) =
            let
              val contPrefix = "CONTINUE  "
              val maxCont = cardBytes - String.size contPrefix - 2
            in
              if String.size rem <= maxCont then
                let
                  val base = contPrefix ^ "'" ^ rem ^ "'"
                  val cmt = formatCommentSuffix (cardBytes, String.size base, comment)
                in
                  fitCard80 (base ^ cmt) :: acc
                end
              else
                let
                  val (ck, rem') = takeSafeChunk (rem, maxCont - 1)
                in
                  contLoop (rem', fitCard80 (contPrefix ^ "'" ^ ck ^ "&'") :: acc)
                end
            end
        in
          contLoop (rest0, firstLine :: accRev)
        end
    end

  fun emitCommentaryCards (tag8 : string, text : string, accRev : string list) : string list =
    let
      val n = String.size text
      val chunkMax = cardBytes - 8 (* 72 *)
    in
      if n <= chunkMax then
        fitCard80 (tag8 ^ text) :: accRev
      else
        let
          fun loop (pos, acc) =
            if pos >= n then acc
            else
              let
                val take = Int.min (chunkMax, n - pos)
              in
                loop (pos + take, fitCard80 (tag8 ^ String.substring (text, pos, take)) :: acc)
              end
        in
          loop (0, accRev)
        end
    end

  fun formatCardLines (c : card, accRev : string list) : string list =
    case c of
      CommentCard s => emitCommentaryCards ("COMMENT ", s, accRev)
    | HistoryCard s => emitCommentaryCards ("HISTORY ", s, accRev)
    | BlankCard s => emitCommentaryCards ("        ", s, accRev)
    | KeyCard {keyword, value, comment} =>
        let
          val ctx = "Fits.header"
          val nk = normKeyword keyword
          val isHierarch = Ascii.startsWith {prefix = "HIERARCH ", text = nk}
          fun chooseHierarchPrefix (valMinLen : int) : string =
            if String.size nk + 3 + valMinLen <= cardBytes then nk ^ " = "
            else if String.size nk + 2 + valMinLen <= cardBytes then nk ^ "= "
            else if String.size nk + 1 + valMinLen <= cardBytes then nk ^ "="
            else fail (AstroError.InvalidArgument, ctx, "HIERARCH card exceeds 80-byte FITS card limit")
          val () =
            if not isHierarch andalso not (isValidStandardKeyword nk) then
              fail (AstroError.InvalidArgument, ctx, "invalid FITS keyword: " ^ nk)
            else ()
          fun emitCheckedValue (prefix : string, vStr : string) =
            let
              val base = prefix ^ vStr
            in
              if String.size base > cardBytes then
                fail (AstroError.InvalidArgument, ctx, "FITS header card exceeds 80-byte card limit")
              else
                let
                  val cmt = formatCommentSuffix (cardBytes, String.size base, comment)
                in
                  fitCard80 (base ^ cmt) :: accRev
                end
            end
        in
          case value of
            ValString s =>
              let
                val prefix =
                  if isHierarch then chooseHierarchPrefix 3 (* at least "'&'" *)
                  else padRightSpaces (8, nk) ^ "= "
              in
                emitStringCards (prefix, s, comment, accRev)
              end
          | ValLogical b =>
              let
                val vStr = if isHierarch then (if b then "T" else "F")
                           else padLeftSpaces (20, if b then "T" else "F")
                val prefix = if isHierarch then chooseHierarchPrefix (String.size vStr) else padRightSpaces (8, nk) ^ "= "
              in
                emitCheckedValue (prefix, vStr)
              end
          | ValInt iv =>
              let
                val raw = smlNumToFits (IntInf.toString iv)
                val vStr = if isHierarch then raw else padLeftSpaces (20, raw)
                val prefix = if isHierarch then chooseHierarchPrefix (String.size vStr) else padRightSpaces (8, nk) ^ "= "
              in
                emitCheckedValue (prefix, vStr)
              end
          | ValReal r =>
              let
                val raw = formatFitsReal r
                val vStr = if isHierarch then raw else padLeftSpaces (20, raw)
                val prefix = if isHierarch then chooseHierarchPrefix (String.size vStr) else padRightSpaces (8, nk) ^ "= "
              in
                emitCheckedValue (prefix, vStr)
              end
          | ValComplex z =>
              let
                val raw = "(" ^ formatFitsReal (#re z) ^ ", " ^ formatFitsReal (#im z) ^ ")"
                val vStr = if isHierarch then raw else padLeftSpaces (20, raw)
                val prefix = if isHierarch then chooseHierarchPrefix (String.size vStr) else padRightSpaces (8, nk) ^ "= "
              in
                emitCheckedValue (prefix, vStr)
              end
          | ValEmpty =>
              let
                val prefix = if isHierarch then chooseHierarchPrefix 0 else padRightSpaces (8, nk) ^ "= "
              in
                emitCheckedValue (prefix, "")
              end
        end

  fun serializeHeaderBytes (hdr : header) : Word8Vector.vector =
    case #rawBytes hdr of
      SOME v => v
    | NONE =>
        let
          val linesRev = List.foldl (fn (c, acc) => formatCardLines (c, acc)) [] (#cards hdr)
          val withEndRev = fitCard80 "END" :: linesRev
          val lines = List.rev withEndRev
          val nCards = List.length lines
          val rem = nCards mod cardsPerBlock
          val padCards = if rem = 0 then 0 else cardsPerBlock - rem
          val buf = ByteBuf.new ((nCards + padCards) * cardBytes)
          val () = List.app (fn ln => ByteBuf.pushString (buf, ln)) lines
          val blank80 = padSpaces cardBytes
          fun pushPad k =
            if k <= 0 then ()
            else (ByteBuf.pushString (buf, blank80); pushPad (k - 1))
        in
          pushPad padCards;
          ByteBuf.toVector buf
        end

  (* ---- Transparent GZIP Handling ---- *)

  fun resolveSource (opts : read_options) (src : ByteSource.source) : ByteSource.source =
    let
      val ctx = "Fits.resolveSource"
      val lim = #limits opts
      val () = AstroLimits.validate lim
      val sz = ByteSource.size src
    in
      if not (#autoGunzip opts) orelse sz < IntInf.fromInt 2 then src
      else
        let
          val magic = ByteSource.readExact (src, 0, 2)
        in
          if Word8Vector.sub (magic, 0) = 0wx1F andalso Word8Vector.sub (magic, 1) = 0wx8B then
            let
              val maxFile = #maxFileBytes lim
              val maxFileInt =
                if intInfFitsInt maxFile then IntInf.toInt maxFile
                else valOf Int.maxInt
              val buf = ByteBuf.newBounded {initial = 4096, maxBytes = maxFileInt}
              val inf = Gzip.newInflater {maxOutput = SOME maxFile}
              val chunkMax : IntInf.int = 65536
              fun pump (pos : IntInf.int) =
                if pos >= sz then ()
                else
                  let
                    val rem = IntInf.- (sz, pos)
                    val take = IntInf.toInt (if rem < chunkMax then rem else chunkMax)
                    val chunk = ByteSource.readExact (src, pos, take)
                    val {consumed, ...} =
                      Gzip.inflateInto (inf, Word8VectorSlice.full chunk, fn outSl =>
                        ByteBuf.pushSlice (buf, outSl))
                  in
                    if consumed = 0 andalso take > 0 then ()
                    else pump (IntInf.+ (pos, IntInf.fromInt consumed))
                  end
            in
              (pump 0;
               Gzip.finishInflate inf;
               ByteSource.fromBytes (ByteBuf.toVector buf))
              handle Deflate.CompressError {code, message, ...} =>
                if code = "OUTPUT-LIMIT" then
                  fail (AstroError.LimitExceeded, ctx, "gzipped FITS exceeds limits.maxFileBytes")
                else
                  fail (AstroError.FormatError, ctx, "invalid gzip FITS stream: " ^ message)
                   | ByteBuf.CapacityExceeded =>
                fail (AstroError.LimitExceeded, ctx, "gzipped FITS exceeds limits.maxFileBytes")
            end
          else
            src
        end
    end

  (* ---- Checksum Verification ---- *)

  fun verifyHduChecksums (ctx : string, src : ByteSource.source, s : hdu_summary) : unit =
    let
      val hdr = #header s
      val dsumOpt =
        case getCard (hdr, "DATASUM") of
          NONE => NONE
        | SOME (ValString str, _) =>
            (case parseFitsIntInf str of
               SOME n =>
                 if n < 0 orelse IntInf.> (n, IntInf.fromLarge 4294967295) then
                   fail (AstroError.ChecksumMismatch, ctx, "DATASUM value out of 32-bit unsigned range")
                 else SOME (Word32.fromLargeInt n)
             | NONE => fail (AstroError.ChecksumMismatch, ctx, "invalid DATASUM string: " ^ str))
        | SOME (ValInt n, _) =>
            if n < 0 orelse IntInf.> (n, IntInf.fromLarge 4294967295) then
              fail (AstroError.ChecksumMismatch, ctx, "DATASUM integer out of 32-bit range")
            else SOME (Word32.fromLargeInt n)
        | SOME _ => fail (AstroError.ChecksumMismatch, ctx, "malformed DATASUM card")
      val hasChecksum = isSome (getCard (hdr, "CHECKSUM"))
    in
      case dsumOpt of
        NONE => ()
      | SOME expected =>
          let
            val actual = datasumSourceRange (src, #dataOffset s, #paddedDataBytes s)
          in
            if actual <> expected then
              fail (AstroError.ChecksumMismatch, ctx,
                    "DATASUM mismatch on HDU " ^ Int.toString (#index s))
            else ()
          end;
      if hasChecksum then
        let
          val totalLen = IntInf.+ (#headerBytes s, #paddedDataBytes s)
          val sum = datasumSourceRange (src, #headerOffset s, totalLen)
        in
          if sum <> allOnes32 then
            fail (AstroError.ChecksumMismatch, ctx,
                  "CHECKSUM mismatch on HDU " ^ Int.toString (#index s))
          else ()
        end
      else ()
    end

  (* ---- HDU Directory Inspection (O(1) Payload Memory) ---- *)

  fun requireIntInf (ctx : string, hdr : header, key : string) : IntInf.int =
    case getCard (hdr, key) of
      SOME (ValInt n, _) => n
    | _ => fail (AstroError.FormatError, ctx, "missing or invalid integer keyword " ^ key)

  fun readNaxisShape (ctx : string, lim : AstroLimits.t, hdr : header, prefix : string) : int list * IntInf.int =
    let
      val naxisInf = requireIntInf (ctx, hdr, prefix ^ "NAXIS")
      val () =
        if naxisInf < 0 then
          fail (AstroError.FormatError, ctx, prefix ^ "NAXIS must be >= 0")
        else if naxisInf > IntInf.fromInt (#maxAxes lim) then
          fail (AstroError.LimitExceeded, ctx, prefix ^ "NAXIS exceeds limits.maxAxes")
        else ()
      val naxis = IntInf.toInt naxisInf
      fun loop (k, accDims, accProd : IntInf.int) =
        if k > naxis then
          if naxis = 0 then ([], 0)
          else (List.rev accDims, accProd)
        else
          let
            val dInf = requireIntInf (ctx, hdr, prefix ^ "NAXIS" ^ Int.toString k)
            val () =
              if dInf < 0 then
                fail (AstroError.FormatError, ctx, prefix ^ "NAXIS" ^ Int.toString k ^ " must be >= 0")
              else if not (intInfFitsInt dInf) then
                fail (AstroError.LimitExceeded, ctx, prefix ^ "NAXIS" ^ Int.toString k ^ " overflows Int.int")
              else ()
          in
            loop (k + 1, IntInf.toInt dInf :: accDims, IntInf.* (accProd, dInf))
          end
    in
      loop (1, [], 1)
    end

  fun parseBitpix (ctx : string, hdr : header, key : string) : FitsArray.bitpix =
    let
      val bpInf = requireIntInf (ctx, hdr, key)
    in
      if not (intInfFitsInt bpInf) then
        fail (AstroError.UnsupportedFeature, ctx, key ^ " value unsupported")
      else
        case FitsArray.bitpixFromInt (IntInf.toInt bpInf) of
          SOME bp => bp
        | NONE => fail (AstroError.UnsupportedFeature, ctx, "unsupported " ^ key ^ ": " ^ IntInf.toString bpInf)
    end

  fun computeHduPayloadBytes (ctx : string, lim : AstroLimits.t, strict : bool, isPrimary : bool, hdr : header)
      : hdu_kind * IntInf.int =
    let
      val kind =
        if isPrimary then (
          case getBool (hdr, "SIMPLE") of
            SOME true => Primary
          | SOME false =>
              if strict then fail (AstroError.FormatError, ctx, "SIMPLE = F in Primary HDU")
              else Primary
          | NONE => fail (AstroError.FormatError, ctx, "Primary HDU missing SIMPLE keyword")
        ) else (
          case getString (hdr, "XTENSION") of
            NONE => fail (AstroError.FormatError, ctx, "Extension HDU missing XTENSION keyword")
          | SOME xtRaw =>
              let
                val xt = Ascii.toUpper (trimSpaces xtRaw)
              in
                if xt = "IMAGE" then ImageExt
                else if xt = "TABLE" then AsciiTableExt
                else if xt = "BINTABLE" then
                  if getBool (hdr, "ZIMAGE") = SOME true then CompressedImageExt
                  else if getBool (hdr, "ZTABLE") = SOME true then CompressedTableExt
                  else BinTableExt
                else UnknownExt xt
              end
        )
      val bp = parseBitpix (ctx, hdr, "BITPIX")
      val (dims, elemProd) = readNaxisShape (ctx, lim, hdr, "")
      val pcount =
        case getCard (hdr, "PCOUNT") of
          NONE => 0
        | SOME (ValInt n, _) =>
            if n < 0 then fail (AstroError.FormatError, ctx, "negative PCOUNT") else n
        | SOME _ => fail (AstroError.FormatError, ctx, "invalid PCOUNT")
      val gcount =
        case getCard (hdr, "GCOUNT") of
          NONE => 1
        | SOME (ValInt n, _) =>
            if n < 0 then fail (AstroError.FormatError, ctx, "negative GCOUNT") else n
        | SOME _ => fail (AstroError.FormatError, ctx, "invalid GCOUNT")
      val dataBytes : IntInf.int =
        case kind of
          AsciiTableExt =>
            (case dims of
               [rowBytes, nrows] =>
                 let
                   val () =
                     if bp <> FitsArray.U8 then
                       fail (AstroError.FormatError, ctx, "TABLE requires BITPIX = 8")
                     else ()
                 in
                   IntInf.* (IntInf.fromInt rowBytes, IntInf.fromInt nrows)
                 end
             | _ => fail (AstroError.FormatError, ctx, "TABLE requires NAXIS = 2"))
        | BinTableExt =>
            (case dims of
               [rowBytes, nrows] =>
                 let
                   val () =
                     if bp <> FitsArray.U8 then
                       fail (AstroError.FormatError, ctx, "BINTABLE requires BITPIX = 8")
                     else ()
                 in
                   IntInf.+ (IntInf.* (IntInf.fromInt rowBytes, IntInf.fromInt nrows), pcount)
                 end
             | _ => fail (AstroError.FormatError, ctx, "BINTABLE requires NAXIS = 2"))
        | CompressedImageExt =>
            (case dims of
               [rowBytes, nrows] => IntInf.+ (IntInf.* (IntInf.fromInt rowBytes, IntInf.fromInt nrows), pcount)
             | _ => fail (AstroError.FormatError, ctx, "ZIMAGE BINTABLE requires NAXIS = 2"))
        | CompressedTableExt =>
            (case dims of
               [rowBytes, nrows] => IntInf.+ (IntInf.* (IntInf.fromInt rowBytes, IntInf.fromInt nrows), pcount)
             | _ => fail (AstroError.FormatError, ctx, "ZTABLE BINTABLE requires NAXIS = 2"))
        | _ =>
            let
              val elemBytes = IntInf.fromInt (FitsArray.bytesPerElement bp)
              val rawElems =
                if List.null dims then 0
                else if getBool (hdr, "GROUPS") = SOME true andalso List.hd dims = 0 then
                  let
                    val tailProd = List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) 1 (List.tl dims)
                  in
                    IntInf.* (gcount, IntInf.+ (pcount, tailProd))
                  end
                else
                  IntInf.* (gcount, IntInf.+ (pcount, elemProd))
            in
              IntInf.* (elemBytes, rawElems)
            end
    in
      (kind, dataBytes)
    end

  fun padToBlock (n : IntInf.int) : IntInf.int =
    if n <= 0 then 0
    else
      let
        val b = IntInf.fromInt blockBytes
      in
        IntInf.* (IntInf.div (IntInf.+ (n, IntInf.- (b, 1)), b), b)
      end

  fun inspectResolvedSource (opts : read_options) (src : ByteSource.source) : hdu_summary vector =
    let
      val ctx = "Fits.inspectSource"
      val lim = #limits opts
      val srcSize = ByteSource.size src
      val maxHdus = #maxHdus lim
      val () =
        if srcSize = 0 then
          fail (AstroError.FormatError, ctx, "empty FITS source")
        else ()
      fun scan (idx : int, pos : IntInf.int, acc : hdu_summary list) : hdu_summary list =
        if pos >= srcSize then List.rev acc
        else if idx >= maxHdus then
          fail (AstroError.LimitExceeded, ctx, "HDU count exceeds limits.maxHdus")
        else
          let
            val (hdr, dataOff) = parseHeaderBlockFromSource (ctx, opts, src, pos)
            val hdrBytes = IntInf.- (dataOff, pos)
            val (kind, dataBytes) = computeHduPayloadBytes (ctx, lim, #strict opts, idx = 0, hdr)
            val paddedData = padToBlock dataBytes
            val nextPos = IntInf.+ (dataOff, paddedData)
            val () =
              if IntInf.+ (dataOff, dataBytes) > srcSize then
                fail (AstroError.FormatError, ctx, "truncated HDU payload in HDU " ^ Int.toString idx)
              else if #strict opts andalso nextPos > srcSize then
                fail (AstroError.FormatError, ctx, "unpadded FITS data block in HDU " ^ Int.toString idx)
              else ()
            val extname = getString (hdr, "EXTNAME")
            val extver = getInt (hdr, "EXTVER")
            val summary : hdu_summary = {
              index = idx,
              kind = kind,
              extname = extname,
              extver = extver,
              header = hdr,
              headerOffset = pos,
              headerBytes = hdrBytes,
              dataOffset = dataOff,
              dataBytes = dataBytes,
              paddedDataBytes = if nextPos > srcSize then IntInf.- (srcSize, dataOff) else paddedData
            }
            val () =
              if #verifyChecksums opts then verifyHduChecksums (ctx, src, summary) else ()
          in
            scan (idx + 1, nextPos, summary :: acc)
          end
    in
      Vector.fromList (scan (0, 0, []))
    end

  fun inspectSource (opts : read_options) (src : ByteSource.source) : hdu_summary vector =
    let
      val rSrc = resolveSource opts src
    in
      inspectResolvedSource opts rSrc
    end

  (* ---- Scaling & Table Column Metadata Helpers ---- *)

  fun scalingFromHeader (hdr : header) : FitsArray.scaling =
    let
      val ctx = "Fits.scalingFromHeader"
      val bscale = getOpt (getReal (hdr, "BSCALE"), 1.0)
      val bzero = getOpt (getReal (hdr, "BZERO"), 0.0)
      val () =
        if not (Real.isFinite bscale) orelse not (Real.isFinite bzero) then
          fail (AstroError.FormatError, ctx, "non-finite BSCALE or BZERO in FITS header")
        else ()
    in
      {
        bscale = bscale,
        bzero = bzero,
        blank = getInt64 (hdr, "BLANK")
      }
    end

  fun parseTdim (ctx : string, s : string) : int list =
    let
      val t = trimSpaces s
      val n = String.size t
    in
      if n < 3 orelse String.sub (t, 0) <> #"(" orelse String.sub (t, n - 1) <> #")" then
        fail (AstroError.FormatError, ctx, "invalid TDIM format: " ^ t)
      else
        let
          val inner = String.substring (t, 1, n - 2)
          val parts = String.fields (fn c => c = #",") inner
        in
          List.map (fn p =>
            case parseFitsIntInf p of
              SOME d =>
                if d <= 0 orelse not (intInfFitsInt d) then
                  fail (AstroError.FormatError, ctx, "invalid TDIM dimension: " ^ p)
                else IntInf.toInt d
            | NONE => fail (AstroError.FormatError, ctx, "non-integer TDIM dimension: " ^ p)) parts
        end
    end

  fun binElemByteSize (ct : FitsTable.col_type) : int =
    case ct of
      FitsTable.ColLogical => 1
    | FitsTable.ColBit => 1
    | FitsTable.ColByte => 1
    | FitsTable.ColInt16 => 2
    | FitsTable.ColInt32 => 4
    | FitsTable.ColInt64 => 8
    | FitsTable.ColAscii => 1
    | FitsTable.ColFloat32 => 4
    | FitsTable.ColFloat64 => 8
    | FitsTable.ColComplex32 => 8
    | FitsTable.ColComplex64 => 16

  fun binFieldByteSizeInf (ct : FitsTable.col_type, rep : FitsTable.repeat) : IntInf.int =
    case rep of
      FitsTable.Fixed r =>
        if ct = FitsTable.ColBit then IntInf.div (IntInf.+ (IntInf.fromInt r, 7), 8)
        else IntInf.* (IntInf.fromInt r, IntInf.fromInt (binElemByteSize ct))
    | FitsTable.VarArray32 _ => 8
    | FitsTable.VarArray64 _ => 16

  fun binFieldByteSize (ct : FitsTable.col_type, rep : FitsTable.repeat) : int =
    IntInf.toInt (binFieldByteSizeInf (ct, rep))

  fun readBinTableSpecs (ctx : string, lim : AstroLimits.t, hdr : header)
      : int * int * IntInf.int * IntInf.int * FitsTable.column_spec list =
    let
      val naxis1Inf = requireIntInf (ctx, hdr, "NAXIS1")
      val () =
        if naxis1Inf < 0 then
          fail (AstroError.FormatError, ctx, "negative NAXIS1")
        else if not (intInfFitsInt naxis1Inf) then
          fail (AstroError.LimitExceeded, ctx, "NAXIS1 overflows Int.int")
        else ()
      val naxis1 = IntInf.toInt naxis1Inf
      val naxis2Inf = requireIntInf (ctx, hdr, "NAXIS2")
      val () =
        if naxis2Inf < 0 then
          fail (AstroError.FormatError, ctx, "negative NAXIS2")
        else if naxis2Inf > IntInf.fromInt (#maxTableRows lim) then
          fail (AstroError.LimitExceeded, ctx, "NAXIS2 exceeds limits.maxTableRows")
        else if not (intInfFitsInt naxis2Inf) then
          fail (AstroError.LimitExceeded, ctx, "NAXIS2 overflows Int.int")
        else ()
      val nrows = IntInf.toInt naxis2Inf
      val tfieldsInf = requireIntInf (ctx, hdr, "TFIELDS")
      val () =
        if tfieldsInf < 0 then
          fail (AstroError.FormatError, ctx, "negative TFIELDS")
        else if tfieldsInf > IntInf.fromInt (#maxTableCols lim) then
          fail (AstroError.LimitExceeded, ctx, "TFIELDS exceeds limits.maxTableCols")
        else if not (intInfFitsInt tfieldsInf) then
          fail (AstroError.LimitExceeded, ctx, "TFIELDS overflows Int.int")
        else ()
      val ncols = IntInf.toInt tfieldsInf
      val pcount =
        case getCard (hdr, "PCOUNT") of
          NONE => 0
        | SOME (ValInt n, _) => n
        | _ => fail (AstroError.FormatError, ctx, "invalid PCOUNT")
      val mainBytes = IntInf.* (IntInf.fromInt naxis1, IntInf.fromInt nrows)
      val theap =
        case getCard (hdr, "THEAP") of
          NONE => mainBytes
        | SOME (ValInt n, _) => n
        | _ => fail (AstroError.FormatError, ctx, "invalid THEAP")
      val () =
        if theap < mainBytes then
          fail (AstroError.FormatError, ctx, "THEAP precedes end of main BINTABLE")
        else ()
      val gap = IntInf.- (theap, mainBytes)
      val () =
        if gap > pcount then
          fail (AstroError.FormatError, ctx, "THEAP exceeds NAXIS1*NAXIS2 + PCOUNT")
        else ()
      val heapBytes = IntInf.- (pcount, gap)
      val () =
        if heapBytes > #maxHeapBytes lim then
          fail (AstroError.LimitExceeded, ctx, "BINTABLE VLA heap exceeds limits.maxHeapBytes")
        else ()
      fun buildSpec (colNum, accSpecs, accRowBytesInf : IntInf.int) =
        if colNum > ncols then (List.rev accSpecs, accRowBytesInf)
        else
          let
            val kStr = Int.toString colNum
            val tformStr =
              case getString (hdr, "TFORM" ^ kStr) of
                SOME s => s
              | NONE => fail (AstroError.FormatError, ctx, "missing TFORM" ^ kStr)
            val (ct, rep) = FitsTable.parseTform tformStr
            val name = getOpt (getString (hdr, "TTYPE" ^ kStr), "COL" ^ kStr)
            val unit = getString (hdr, "TUNIT" ^ kStr)
            val tdim = Option.map (fn s => parseTdim (ctx, s)) (getString (hdr, "TDIM" ^ kStr))
            val tscale = getReal (hdr, "TSCAL" ^ kStr)
            val tzero = getReal (hdr, "TZERO" ^ kStr)
            val tnull = getInt64 (hdr, "TNULL" ^ kStr)
            val tdisp = getString (hdr, "TDISP" ^ kStr)
            val comment =
              case getCard (hdr, "TTYPE" ^ kStr) of
                SOME (_, cmt) => cmt
              | NONE => NONE
            val sp : FitsTable.column_spec = {
              name = name,
              colType = ct,
              repeat = rep,
              tdim = tdim,
              unit = unit,
              tscale = tscale,
              tzero = tzero,
              tnull = tnull,
              tdisp = tdisp,
              comment = comment
            }
          in
            buildSpec (colNum + 1, sp :: accSpecs, IntInf.+ (accRowBytesInf, binFieldByteSizeInf (ct, rep)))
          end
      val (specs, expectedRowBytesInf) = buildSpec (1, [], 0)
      val () =
        if expectedRowBytesInf <> naxis1Inf then
          fail (AstroError.FormatError, ctx,
                "BINTABLE NAXIS1 (" ^ IntInf.toString naxis1Inf ^ ") does not match sum of TFORM sizes (" ^
                IntInf.toString expectedRowBytesInf ^ ")")
        else ()
    in
      (naxis1, nrows, theap, heapBytes, specs)
    end

  fun decodeBinCellSlice (ctx : string, ct : FitsTable.col_type, count : int, bytes : Word8Vector.vector, off : int)
      : FitsTable.cell =
    case ct of
      FitsTable.ColLogical =>
        if count = 1 andalso Word8Vector.sub (bytes, off) = 0w0 then
          FitsTable.NullCell
        else
          FitsTable.LogicalCell (Vector.tabulate (count, fn k =>
            Word8Vector.sub (bytes, off + k) = Word8.fromInt (Char.ord #"T")))
    | FitsTable.ColBit =>
        FitsTable.BitCell (Vector.tabulate (count, fn k =>
          let
            val b = Word8.toInt (Word8Vector.sub (bytes, off + k div 8))
            val bitIdx = 7 - (k mod 8)
            val mask = Int.fromLarge (IntInf.<< (1, Word.fromInt bitIdx))
          in
            (b div mask) mod 2 = 1
          end))
    | FitsTable.ColByte =>
        FitsTable.ByteCell (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, off, SOME count)))
    | FitsTable.ColInt16 =>
        FitsTable.Int16Cell (Vector.tabulate (count, fn k => Binary.getI16BE (bytes, off + k * 2)))
    | FitsTable.ColInt32 =>
        FitsTable.Int32Cell (Vector.tabulate (count, fn k => Binary.getI32BE (bytes, off + k * 4)))
    | FitsTable.ColInt64 =>
        FitsTable.Int64Cell (Vector.tabulate (count, fn k =>
          Int64.fromLarge (Binary.getI64BE (bytes, off + k * 8))))
    | FitsTable.ColAscii =>
        FitsTable.AsciiCell (Byte.unpackStringVec (Word8VectorSlice.slice (bytes, off, SOME count)))
    | FitsTable.ColFloat32 =>
        FitsTable.Float32Cell (Vector.tabulate (count, fn k => BinaryFloat.getF32BE (bytes, off + k * 4)))
    | FitsTable.ColFloat64 =>
        FitsTable.Float64Cell (Vector.tabulate (count, fn k => BinaryFloat.getF64BE (bytes, off + k * 8)))
    | FitsTable.ColComplex32 =>
        FitsTable.Complex32Cell (Vector.tabulate (count, fn k =>
          Complex.rect (BinaryFloat.getF32BE (bytes, off + k * 8),
                        BinaryFloat.getF32BE (bytes, off + k * 8 + 4))))
    | FitsTable.ColComplex64 =>
        FitsTable.Complex64Cell (Vector.tabulate (count, fn k =>
          Complex.rect (BinaryFloat.getF64BE (bytes, off + k * 16),
                        BinaryFloat.getF64BE (bytes, off + k * 16 + 8))))

  fun readBinTableFromSource (lim : AstroLimits.t, src : ByteSource.source, s : hdu_summary) : FitsTable.t =
    let
      val ctx = "Fits.readBinTable"
      val (rowBytes, nrows, theap, heapBytes, specs) = readBinTableSpecs (ctx, lim, #header s)
      val mainBytesInf = IntInf.* (IntInf.fromInt rowBytes, IntInf.fromInt nrows)
      val () =
        if IntInf.+ (mainBytesInf, heapBytes) > #maxFileBytes lim then
          fail (AstroError.LimitExceeded, ctx, "BINTABLE total size exceeds limits.maxFileBytes")
        else if mainBytesInf > IntInf.fromInt Word8Vector.maxLen
                orelse heapBytes > IntInf.fromInt Word8Vector.maxLen then
          fail (AstroError.LimitExceeded, ctx, "BINTABLE buffer exceeds Word8Vector.maxLen")
        else ()
      val mainBuf =
        if mainBytesInf = 0 then Word8Vector.fromList []
        else ByteSource.readExact (src, #dataOffset s, IntInf.toInt mainBytesInf)
      val heapBuf =
        if heapBytes = 0 then Word8Vector.fromList []
        else ByteSource.readExact (src, IntInf.+ (#dataOffset s, theap), IntInf.toInt heapBytes)
      val heapLen = Word8Vector.length heapBuf
      val vlaBudgetRef : IntInf.int ref = ref 0
      fun chargeVlaBudget (ct : FitsTable.col_type, countInf : IntInf.int, byteLenInf : IntInf.int) =
        let
          val costInf = if ct = FitsTable.ColBit then countInf else byteLenInf
          val next = IntInf.+ (!vlaBudgetRef, costInf)
        in
          if countInf > #maxElements lim then
            fail (AstroError.LimitExceeded, ctx, "VLA cell element count exceeds limits.maxElements")
          else if next > #maxHeapBytes lim orelse next > #maxFileBytes lim then
            fail (AstroError.LimitExceeded, ctx, "materialized BINTABLE VLA data exceeds limits")
          else
            vlaBudgetRef := next
        end
      fun decodeCol (spec : FitsTable.column_spec, colOff : int) : FitsTable.column * int =
        let
          val ct = #colType spec
          val rep = #repeat spec
          val fSize = binFieldByteSize (ct, rep)
          val cells =
            Vector.tabulate (nrows, fn r =>
              let
                val rowOff = r * rowBytes + colOff
              in
                case rep of
                  FitsTable.Fixed count =>
                    decodeBinCellSlice (ctx, ct, count, mainBuf, rowOff)
                | FitsTable.VarArray32 _ =>
                    let
                      val countInf = Int32.toLarge (Binary.getI32BE (mainBuf, rowOff))
                      val offInf = Int32.toLarge (Binary.getI32BE (mainBuf, rowOff + 4))
                    in
                      if countInf = 0 then
                        decodeBinCellSlice (ctx, ct, 0, heapBuf, 0)
                      else if countInf < 0 orelse offInf < 0 then
                        fail (AstroError.FormatError, ctx, "negative VLA P-descriptor count or offset")
                      else
                        let
                          val elemBytesInf =
                            if ct = FitsTable.ColBit then 1 else IntInf.fromInt (binElemByteSize ct)
                          val byteLenInf =
                            if ct = FitsTable.ColBit then IntInf.div (IntInf.+ (countInf, 7), 8)
                            else IntInf.* (countInf, elemBytesInf)
                        in
                          if IntInf.+ (offInf, byteLenInf) > IntInf.fromInt heapLen then
                            fail (AstroError.FormatError, ctx, "VLA P-descriptor exceeds BINTABLE heap bounds")
                          else if not (intInfFitsInt countInf) then
                            fail (AstroError.LimitExceeded, ctx, "VLA P-descriptor element count overflows Int.int")
                          else (
                            chargeVlaBudget (ct, countInf, byteLenInf);
                            decodeBinCellSlice (ctx, ct, IntInf.toInt countInf, heapBuf, IntInf.toInt offInf)
                          )
                        end
                    end
                | FitsTable.VarArray64 _ =>
                    let
                      val countInf = Binary.getI64BE (mainBuf, rowOff)
                      val offInf = Binary.getI64BE (mainBuf, rowOff + 8)
                    in
                      if countInf = 0 then
                        decodeBinCellSlice (ctx, ct, 0, heapBuf, 0)
                      else if countInf < 0 orelse offInf < 0 then
                        fail (AstroError.FormatError, ctx, "negative VLA Q-descriptor count or offset")
                      else
                        let
                          val elemBytesInf =
                            if ct = FitsTable.ColBit then 1 else IntInf.fromInt (binElemByteSize ct)
                          val byteLenInf =
                            if ct = FitsTable.ColBit then IntInf.div (IntInf.+ (countInf, 7), 8)
                            else IntInf.* (countInf, elemBytesInf)
                        in
                          if IntInf.+ (offInf, byteLenInf) > IntInf.fromInt heapLen then
                            fail (AstroError.FormatError, ctx, "VLA Q-descriptor exceeds BINTABLE heap bounds")
                          else if not (intInfFitsInt countInf) orelse not (intInfFitsInt offInf) then
                            fail (AstroError.LimitExceeded, ctx, "VLA Q-descriptor overflows Int.int")
                          else (
                            chargeVlaBudget (ct, countInf, byteLenInf);
                            decodeBinCellSlice (ctx, ct, IntInf.toInt countInf, heapBuf, IntInf.toInt offInf)
                          )
                        end
                    end
              end)
        in
          ({spec = spec, cells = cells}, colOff + fSize)
        end
      fun buildCols ([], _, acc) = List.rev acc
        | buildCols (sp :: sps, off, acc) =
            let
              val (col, nextOff) = decodeCol (sp, off)
            in
              buildCols (sps, nextOff, col :: acc)
            end
    in
      FitsTable.fromColumns (buildCols (specs, 0, []))
    end

  (* ---- ASCII TABLE Decoding ---- *)

  fun parseAsciiTform (ctx : string, text : string) : FitsTable.col_type * int =
    let
      val t = Ascii.toUpper (trimSpaces text)
      val n = String.size t
      val () =
        if n < 2 then fail (AstroError.FormatError, ctx, "invalid ASCII TABLE TFORM: " ^ text)
        else ()
      val code = String.sub (t, 0)
      val rest = String.extract (t, 1, NONE)
      val (wStr, decStrOpt) =
        case String.fields (fn c => c = #".") rest of
          [w] => (w, NONE)
        | [w, d] => (w, SOME d)
        | _ => fail (AstroError.FormatError, ctx, "invalid ASCII TABLE TFORM: " ^ text)
      val w =
        case parseFitsIntInf wStr of
          SOME iv =>
            if iv <= 0 orelse not (intInfFitsInt iv) then
              fail (AstroError.FormatError, ctx, "invalid width in ASCII TABLE TFORM: " ^ text)
            else IntInf.toInt iv
        | NONE => fail (AstroError.FormatError, ctx, "invalid width in ASCII TABLE TFORM: " ^ text)
      val () =
        case decStrOpt of
          NONE => ()
        | SOME d =>
            if code = #"A" orelse code = #"I" then
              fail (AstroError.FormatError, ctx, "decimal precision not allowed in ASCII TABLE TFORM: " ^ text)
            else
              (case parseFitsIntInf d of
                 SOME dv =>
                   if dv < 0 then
                     fail (AstroError.FormatError, ctx, "negative precision in ASCII TABLE TFORM: " ^ text)
                   else ()
               | NONE => fail (AstroError.FormatError, ctx, "invalid precision in ASCII TABLE TFORM: " ^ text))
      val ct =
        case code of
          #"A" => FitsTable.ColAscii
        | #"I" => if w > 10 then FitsTable.ColInt64 else FitsTable.ColInt32
        | #"F" => FitsTable.ColFloat64
        | #"E" => FitsTable.ColFloat64
        | #"D" => FitsTable.ColFloat64
        | _ => fail (AstroError.UnsupportedFeature, ctx, "unsupported ASCII TABLE TFORM: " ^ text)
    in
      (ct, w)
    end

  fun readAsciiTableSpecs (ctx : string, lim : AstroLimits.t, hdr : header)
      : int * int * (FitsTable.column_spec * int * int * string option) list =
    let
      val rowBytesInf = requireIntInf (ctx, hdr, "NAXIS1")
      val () =
        if rowBytesInf < 0 then
          fail (AstroError.FormatError, ctx, "negative TABLE NAXIS1")
        else if not (intInfFitsInt rowBytesInf) then
          fail (AstroError.LimitExceeded, ctx, "TABLE NAXIS1 overflows Int.int")
        else ()
      val rowBytes = IntInf.toInt rowBytesInf
      val nrowsInf = requireIntInf (ctx, hdr, "NAXIS2")
      val () =
        if nrowsInf < 0 then
          fail (AstroError.FormatError, ctx, "negative TABLE NAXIS2")
        else if nrowsInf > IntInf.fromInt (#maxTableRows lim) then
          fail (AstroError.LimitExceeded, ctx, "TABLE NAXIS2 exceeds limits.maxTableRows")
        else if not (intInfFitsInt nrowsInf) then
          fail (AstroError.LimitExceeded, ctx, "TABLE NAXIS2 overflows Int.int")
        else ()
      val nrows = IntInf.toInt nrowsInf
      val tfieldsInf = requireIntInf (ctx, hdr, "TFIELDS")
      val () =
        if tfieldsInf < 0 then fail (AstroError.FormatError, ctx, "negative TFIELDS")
        else if tfieldsInf > IntInf.fromInt (#maxTableCols lim) then
          fail (AstroError.LimitExceeded, ctx, "TABLE TFIELDS exceeds limits.maxTableCols")
        else if not (intInfFitsInt tfieldsInf) then
          fail (AstroError.LimitExceeded, ctx, "TABLE TFIELDS overflows Int.int")
        else ()
      val ncols = IntInf.toInt tfieldsInf
      fun build colNum =
        if colNum > ncols then []
        else
          let
            val kStr = Int.toString colNum
            val tformStr =
              case getString (hdr, "TFORM" ^ kStr) of
                SOME s => s
              | NONE => fail (AstroError.FormatError, ctx, "missing TFORM" ^ kStr)
            val tbcolInf = requireIntInf (ctx, hdr, "TBCOL" ^ kStr)
            val (ct, w) = parseAsciiTform (ctx, tformStr)
            val () =
              if tbcolInf < 1
                 orelse IntInf.+ (IntInf.- (tbcolInf, 1), IntInf.fromInt w) > rowBytesInf
              then
                fail (AstroError.FormatError, ctx, "TBCOL" ^ kStr ^ " + width exceeds NAXIS1")
              else ()
            val tbcol = IntInf.toInt tbcolInf
            val tnullStr = getString (hdr, "TNULL" ^ kStr)
            val tnullInt =
              case tnullStr of
                SOME s =>
                  (case parseFitsIntInf s of
                     SOME iv => if intInfFitsInt64 iv then SOME (Int64.fromLarge iv) else NONE
                   | NONE => NONE)
              | NONE => NONE
            val rep =
              if ct = FitsTable.ColAscii then FitsTable.Fixed w
              else FitsTable.Fixed 1
            val sp : FitsTable.column_spec = {
              name = getOpt (getString (hdr, "TTYPE" ^ kStr), "COL" ^ kStr),
              colType = ct,
              repeat = rep,
              tdim = NONE,
              unit = getString (hdr, "TUNIT" ^ kStr),
              tscale = getReal (hdr, "TSCAL" ^ kStr),
              tzero = getReal (hdr, "TZERO" ^ kStr),
              tnull = tnullInt,
              tdisp = getString (hdr, "TDISP" ^ kStr),
              comment = NONE
            }
          in
            (sp, tbcol - 1, w, tnullStr) :: build (colNum + 1)
          end
    in
      (rowBytes, nrows, build 1)
    end

  fun readAsciiTableFromSource (lim : AstroLimits.t, src : ByteSource.source, s : hdu_summary) : FitsTable.t =
    let
      val ctx = "Fits.readAsciiTable"
      val (rowBytes, nrows, colInfos) = readAsciiTableSpecs (ctx, lim, #header s)
      val totalInf = IntInf.* (IntInf.fromInt rowBytes, IntInf.fromInt nrows)
      val () =
        if totalInf > #maxFileBytes lim then
          fail (AstroError.LimitExceeded, ctx, "ASCII TABLE exceeds limits.maxFileBytes")
        else if totalInf > IntInf.fromInt Word8Vector.maxLen then
          fail (AstroError.LimitExceeded, ctx, "ASCII TABLE exceeds Word8Vector.maxLen")
        else ()
      val raw =
        if totalInf = 0 then Word8Vector.fromList []
        else ByteSource.readExact (src, #dataOffset s, IntInf.toInt totalInf)
      val cols =
        List.map (fn (sp, colOff, width, tnullOpt) =>
          let
            val ct = #colType sp
            val tnullTrim = Option.map trimSpaces tnullOpt
            val cells =
              Vector.tabulate (nrows, fn r =>
                let
                  val fieldRaw = Byte.unpackStringVec (Word8VectorSlice.slice (raw, r * rowBytes + colOff, SOME width))
                  val fieldTrim = trimSpaces fieldRaw
                  val isNull =
                    case tnullTrim of
                      SOME tn => fieldTrim = tn
                    | NONE => false
                in
                  if ct = FitsTable.ColAscii then
                    if isNull then FitsTable.NullCell else FitsTable.AsciiCell fieldRaw
                  else if isNull orelse fieldTrim = "" then
                    FitsTable.NullCell
                  else
                    case ct of
                      FitsTable.ColInt32 =>
                        (case parseFitsIntInf fieldTrim of
                           SOME iv =>
                             let
                               val v32 = Int32.fromLarge iv
                                 handle Overflow =>
                                   fail (AstroError.FormatError, ctx, "int32 overflow in ASCII TABLE: " ^ fieldTrim)
                             in
                               FitsTable.Int32Cell (Vector.fromList [v32])
                             end
                         | NONE => fail (AstroError.FormatError, ctx, "invalid integer in ASCII TABLE: " ^ fieldTrim))
                    | FitsTable.ColInt64 =>
                        (case parseFitsIntInf fieldTrim of
                           SOME iv =>
                             let
                               val v64 = Int64.fromLarge iv
                                 handle Overflow =>
                                   fail (AstroError.FormatError, ctx, "int64 overflow in ASCII TABLE: " ^ fieldTrim)
                             in
                               FitsTable.Int64Cell (Vector.fromList [v64])
                             end
                         | NONE => fail (AstroError.FormatError, ctx, "invalid integer in ASCII TABLE: " ^ fieldTrim))
                    | FitsTable.ColFloat64 =>
                        (case parseFitsReal fieldTrim of
                           SOME rv => FitsTable.Float64Cell (Vector.fromList [rv])
                         | NONE => fail (AstroError.FormatError, ctx, "invalid real in ASCII TABLE: " ^ fieldTrim))
                    | _ => FitsTable.NullCell
                end)
          in
            {spec = sp, cells = cells}
          end) colInfos
    in
      FitsTable.fromColumns cols
    end

  (* ---- ZIMAGE Decoding & Encoding ---- *)

  fun parseZParams (ctx : string, hdr : header) : (string * card_value) list =
    let
      fun loop k =
        if k > 64 then []
        else
          case getString (hdr, "ZNAME" ^ Int.toString k) of
            NONE => []
          | SOME nm =>
              let
                val v =
                  case getCard (hdr, "ZVAL" ^ Int.toString k) of
                    SOME (cv, _) => cv
                  | NONE => ValEmpty
              in
                (Ascii.toUpper (trimSpaces nm), v) :: loop (k + 1)
              end
    in
      loop 1
    end

  fun zparamInt (ctx : string, params : (string * card_value) list, name : string, defaultVal : int) : int =
    case List.find (fn (k, _) => k = name) params of
      SOME (_, ValInt n) =>
        if intInfFitsInt n then IntInf.toInt n
        else fail (AstroError.FormatError, ctx, "ZVAL parameter " ^ name ^ " overflows Int.int")
    | SOME (_, ValReal r) =>
        if Real.isFinite r andalso Real.abs r <= 2147483647.0 then Real.round r
        else fail (AstroError.FormatError, ctx, "ZVAL parameter " ^ name ^ " out of integer range")
    | _ => defaultVal

  fun zparamReal (params : (string * card_value) list, name : string, defaultVal : real) : real =
    case List.find (fn (k, _) => k = name) params of
      SOME (_, ValReal r) => r
    | SOME (_, ValInt n) => Real.fromLargeInt n
    | _ => defaultVal

  fun zparamBool (params : (string * card_value) list, name : string, defaultVal : bool) : bool =
    case List.find (fn (k, _) => k = name) params of
      SOME (_, ValLogical b) => b
    | SOME (_, ValInt n) => n <> 0
    | _ => defaultVal

  fun compressionFromHeader (ctx : string, hdr : header, zbp : FitsArray.bitpix) : FitsTile.compression =
    let
      val zcmp = Ascii.toUpper (trimSpaces (getOpt (getString (hdr, "ZCMPTYPE"), "GZIP_1")))
      val params = parseZParams (ctx, hdr)
    in
      if zcmp = "NOCOMPRESS" then FitsTile.NoCompress
      else if zcmp = "GZIP_1" then FitsTile.Gzip1
      else if zcmp = "GZIP_2" then FitsTile.Gzip2
      else if zcmp = "RICE_1" then
        let
          val bsz = zparamInt (ctx, params, "BLOCKSIZE", 32)
          val defBp = case zbp of FitsArray.U8 => 1 | FitsArray.I16 => 2 | _ => 4
          val bpix = zparamInt (ctx, params, "BYTEPIX", defBp)
        in
          FitsTile.Rice1 {blockSize = bsz, bytePix = bpix}
        end
      else if zcmp = "PLIO_1" then FitsTile.Plio1
      else if zcmp = "HCOMPRESS_1" then
        let
          val sc = zparamReal (params, "SCALE", 0.0)
          val sm = zparamBool (params, "SMOOTH", false)
        in
          FitsTile.Hcompress1 {scale = sc, smooth = sm}
        end
      else
        fail (AstroError.UnsupportedFeature, ctx, "unsupported ZCMPTYPE: " ^ zcmp)
    end

  fun quantizeFromHeader (ctx : string, hdr : header) : FitsTile.quantize =
    let
      val zq = Ascii.toUpper (trimSpaces (getOpt (getString (hdr, "ZQUANTIZ"), "NONE")))
      val seed = getOpt (getInt (hdr, "ZDITHER0"), 1)
      val qLevel = getOpt (getReal (hdr, "ZQUANT"), 4.0)
    in
      if zq = "NONE" orelse zq = "" then FitsTile.QNone
      else if zq = "SUBTRACTIVE_DITHER_1" then FitsTile.QSubDither1 {qLevel = qLevel, seed = seed}
      else if zq = "SUBTRACTIVE_DITHER_2" then FitsTile.QSubDither2 {qLevel = qLevel, seed = seed}
      else fail (AstroError.UnsupportedFeature, ctx, "unsupported ZQUANTIZ: " ^ zq)
    end

  fun readZtileShape (ctx : string, hdr : header, zdims : int list) : int list =
    let
      fun loop (k, ds) =
        case ds of
          [] => []
        | d :: rest =>
            let
              val defT = if k = 1 then d else 1
              val key = "ZTILE" ^ Int.toString k
              val tVal =
                case getCard (hdr, key) of
                  NONE => defT
                | SOME (ValInt n, _) =>
                    if n <= 0 then
                      fail (AstroError.FormatError, ctx, key ^ " must be > 0")
                    else if n >= IntInf.fromInt d then d
                    else IntInf.toInt n
                | SOME _ =>
                    fail (AstroError.FormatError, ctx, key ^ " must be a positive integer")
            in
              tVal :: loop (k + 1, rest)
            end
    in
      loop (1, zdims)
    end

  (* Compute linear FITS-order strides (in elements) for dims [d0, d1, ...] *)
  fun elemStrides (dims : int list) : int list =
    let
      fun loop ([], _, acc) = List.rev acc
        | loop (d :: ds, s, acc) = loop (ds, s * d, s :: acc)
    in
      loop (dims, 1, [])
    end

  fun tileGridDims (zdims : int list, tshape : int list) : int list =
    ListPair.map (fn (d, t) => if d = 0 then 0 else (d + t - 1) div t) (zdims, tshape)

  fun unflattenIdx (lin : int, dims : int list) : int list =
    let
      fun loop ([], _) = []
        | loop (d :: ds, rem) =
            if d <= 0 then 0 :: loop (ds, 0)
            else (rem mod d) :: loop (ds, rem div d)
    in
      loop (dims, lin)
    end

  fun copyTileRect {
    elemBytes : int,
    imgBytes : Word8Array.array,
    imgDims : int list,
    tileBytes : Word8Vector.vector,
    tileOrigin : int list,
    tileDims : int list,
    toImg : bool,
    imgVecOpt : Word8Vector.vector option,
    tileArrOpt : Word8Array.array option
  } : unit =
    let
      val imgStrides = elemStrides imgDims
      val tileStrides = elemStrides tileDims
    in
      case (imgDims, tileDims, tileOrigin, imgStrides, tileStrides) of
        ([], _, _, _, _) => ()
      | (_ :: _, nxTile :: restTileD, x0 :: restOrig, _ :: restImgS, _ :: restTileS) =>
          let
            val rowCopyBytes = nxTile * elemBytes
            fun recCopy ([], [], [], [], iOff, tOff) =
                  if toImg then
                    let
                      fun bLoop b =
                        if b >= rowCopyBytes then ()
                        else (
                          Word8Array.update (imgBytes, iOff + b, Word8Vector.sub (tileBytes, tOff + b));
                          bLoop (b + 1)
                        )
                    in
                      bLoop 0
                    end
                  else
                    let
                      val iv = valOf imgVecOpt
                      val ta = valOf tileArrOpt
                      fun bLoop b =
                        if b >= rowCopyBytes then ()
                        else (
                          Word8Array.update (ta, tOff + b, Word8Vector.sub (iv, iOff + b));
                          bLoop (b + 1)
                        )
                    in
                      bLoop 0
                    end
              | recCopy (d :: ds, o0 :: os, is :: iss, ts :: tss, iOff, tOff) =
                  let
                    fun kLoop k =
                      if k >= d then ()
                      else (
                        recCopy (ds, os, iss, tss, iOff + (o0 + k) * is * elemBytes, tOff + k * ts * elemBytes);
                        kLoop (k + 1)
                      )
                  in
                    kLoop 0
                  end
              | recCopy _ = ()
          in
            recCopy (restTileD, restOrig, restImgS, restTileS, x0 * elemBytes, 0)
          end
      | _ => ()
    end

  fun cellToRawBytes (ctx : string, c : FitsTable.cell) : Word8Vector.vector =
    case c of
      FitsTable.NullCell => Word8Vector.fromList []
    | FitsTable.ByteCell v => v
    | FitsTable.Int16Cell v =>
        let
          val n = Vector.length v
          val arr = Word8Array.array (n * 2, 0w0)
          fun loop i = if i >= n then () else (Binary.setI16BE (arr, i * 2, Vector.sub (v, i)); loop (i + 1))
        in
          loop 0;
          Word8Array.vector arr
        end
    | FitsTable.Int32Cell v =>
        let
          val n = Vector.length v
          val arr = Word8Array.array (n * 4, 0w0)
          fun loop i = if i >= n then () else (Binary.setI32BE (arr, i * 4, Vector.sub (v, i)); loop (i + 1))
        in
          loop 0;
          Word8Array.vector arr
        end
    | _ => fail (AstroError.FormatError, ctx, "unexpected cell type in ZIMAGE compressed data column")

  fun decodeZimage (lim : AstroLimits.t, src : ByteSource.source, s : hdu_summary) : FitsArray.t =
    let
      val ctx = "Fits.decodeZimage"
      val hdr = #header s
      val zbp = parseBitpix (ctx, hdr, "ZBITPIX")
      val (zdims, zElemsInf) = readNaxisShape (ctx, lim, hdr, "Z")
      val () =
        if zElemsInf > #maxElements lim then
          fail (AstroError.LimitExceeded, ctx, "ZIMAGE element count exceeds limits.maxElements")
        else ()
      val elemBytes = FitsArray.bytesPerElement zbp
      val totalBytesInf = IntInf.* (zElemsInf, IntInf.fromInt elemBytes)
      val () =
        if totalBytesInf > #maxFileBytes lim then
          fail (AstroError.LimitExceeded, ctx, "ZIMAGE uncompressed size exceeds limits.maxFileBytes")
        else if totalBytesInf > IntInf.fromInt Word8Array.maxLen then
          fail (AstroError.LimitExceeded, ctx, "ZIMAGE uncompressed size exceeds Word8Array.maxLen")
        else ()
      val sc = scalingFromHeader hdr
    in
      if List.null zdims orelse zElemsInf = 0 then
        FitsArray.withScaling (sc, FitsArray.empty zbp)
      else
        let
          val tshape = readZtileShape (ctx, hdr, zdims)
          (* Check maxTileBytes BEFORE reading table / decompressing *)
          val tileMaxBytesInf =
            IntInf.* (List.foldl (fn (d, a) => IntInf.* (a, IntInf.fromInt d)) 1 tshape, IntInf.fromInt elemBytes)
          val () =
            if tileMaxBytesInf > IntInf.fromInt (#maxTileBytes lim) then
              fail (AstroError.LimitExceeded, ctx, "ZIMAGE tile size exceeds limits.maxTileBytes")
            else ()
          val comp = compressionFromHeader (ctx, hdr, zbp)
          val quant = quantizeFromHeader (ctx, hdr)
          val tbl = readBinTableFromSource (lim, src, s)
          val tgrid = tileGridDims (zdims, tshape)
          val expectedTilesInf = List.foldl (fn (d, a) => IntInf.* (IntInf.fromInt d, a)) 1 tgrid
          val () =
            if IntInf.fromInt (FitsTable.nrows tbl) <> expectedTilesInf then
              fail (AstroError.FormatError, ctx,
                    "ZIMAGE BINTABLE row count (" ^ Int.toString (FitsTable.nrows tbl) ^
                    ") does not match tile count (" ^ IntInf.toString expectedTilesInf ^ ")")
            else ()
          val expectedTiles = IntInf.toInt expectedTilesInf
          val compColOpt =
            Option.map (fn _ => FitsTable.getColumn (tbl, "COMPRESSED_DATA")) (FitsTable.columnIndex (tbl, "COMPRESSED_DATA"))
          val uncompColOpt =
            Option.map (fn _ => FitsTable.getColumn (tbl, "UNCOMPRESSED_DATA")) (FitsTable.columnIndex (tbl, "UNCOMPRESSED_DATA"))
          val gzipColOpt =
            Option.map (fn _ => FitsTable.getColumn (tbl, "GZIP_COMPRESSED_DATA")) (FitsTable.columnIndex (tbl, "GZIP_COMPRESSED_DATA"))
          val zscaleColOpt =
            Option.map (fn _ => FitsTable.getReals (tbl, "ZSCALE")) (FitsTable.columnIndex (tbl, "ZSCALE"))
          val zzeroColOpt =
            Option.map (fn _ => FitsTable.getReals (tbl, "ZZERO")) (FitsTable.columnIndex (tbl, "ZZERO"))
          val zblankColOpt =
            Option.map (fn _ => FitsTable.getInt64s (tbl, "ZBLANK")) (FitsTable.columnIndex (tbl, "ZBLANK"))
          val hdrZscale = getReal (hdr, "ZSCALE")
          val hdrZzero = getReal (hdr, "ZZERO")
          fun zblankFromInt64 (x : Int64.int) : Int32.int =
            Int32.fromLarge (Int64.toLarge x)
            handle Overflow => fail (AstroError.FormatError, ctx, "ZBLANK value out of 32-bit signed range")
          val hdrZblank =
            case getCard (hdr, "ZBLANK") of
              NONE => NONE
            | SOME (ValInt n, _) =>
                SOME (Int32.fromLarge n
                      handle Overflow => fail (AstroError.FormatError, ctx, "ZBLANK header value out of 32-bit signed range"))
            | SOME _ => fail (AstroError.FormatError, ctx, "ZBLANK header value must be an integer")
          val outArr = Word8Array.array (IntInf.toInt totalBytesInf, 0w0)
          fun tileLoop ti =
            if ti >= expectedTiles then ()
            else
              let
                val tc = unflattenIdx (ti, tgrid)
                val origin = ListPair.map (fn (c, ts) => c * ts) (tc, tshape)
                val tdims = ListPair.map (fn (d, (o0, ts)) => Int.min (ts, d - o0)) (zdims, ListPair.zip (origin, tshape))
                val cVec = Option.map (fn v => cellToRawBytes (ctx, Vector.sub (v, ti))) compColOpt
                val uVec = Option.map (fn v => cellToRawBytes (ctx, Vector.sub (v, ti))) uncompColOpt
                val gVec = Option.map (fn v => cellToRawBytes (ctx, Vector.sub (v, ti))) gzipColOpt
                val zs = case zscaleColOpt of SOME v => Vector.sub (v, ti) | NONE => hdrZscale
                val zz = case zzeroColOpt of SOME v => Vector.sub (v, ti) | NONE => hdrZzero
                val zb =
                  case zblankColOpt of
                    SOME v =>
                      (case Vector.sub (v, ti) of
                         SOME b64 => SOME (zblankFromInt64 b64)
                       | NONE => hdrZblank)
                  | NONE => hdrZblank
                val tileLe = FitsTile.decodeTile lim {
                  compression = comp,
                  quantize = quant,
                  tileIndex = ti,
                  zbitpix = zbp,
                  tileDims = tdims,
                  compressed = cVec,
                  uncompressed = uVec,
                  gzipCompressed = gVec,
                  zscale = zs,
                  zzero = zz,
                  zblank = zb
                }
              in
                copyTileRect {
                  elemBytes = elemBytes,
                  imgBytes = outArr,
                  imgDims = zdims,
                  tileBytes = tileLe,
                  tileOrigin = origin,
                  tileDims = tdims,
                  toImg = true,
                  imgVecOpt = NONE,
                  tileArrOpt = NONE
                };
                tileLoop (ti + 1)
              end
        in
          tileLoop 0;
          FitsArray.fromNativeBytes {
            bitpix = zbp,
            shape = zdims,
            scaling = sc,
            bytes = Word8Array.vector outArr
          }
        end
    end

  (* ---- Reading Full HDUs & Documents ---- *)

  fun readImageFromSource (lim : AstroLimits.t, src : ByteSource.source, s : hdu_summary) : hdu_data =
    let
      val ctx = "Fits.readImage"
      val hdr = #header s
      val bp = parseBitpix (ctx, hdr, "BITPIX")
      val (dims, elemsInf) = readNaxisShape (ctx, lim, hdr, "")
      val sc = scalingFromHeader hdr
    in
      if List.null dims orelse elemsInf = 0 then NoData
      else
        let
          val elemBytes = IntInf.fromInt (FitsArray.bytesPerElement bp)
          val rawBytesInf = IntInf.* (elemsInf, elemBytes)
          val () =
            if elemsInf > #maxElements lim then
              fail (AstroError.LimitExceeded, ctx, "IMAGE element count exceeds limits.maxElements")
            else if rawBytesInf > #maxFileBytes lim then
              fail (AstroError.LimitExceeded, ctx, "IMAGE byte size exceeds limits.maxFileBytes")
            else if rawBytesInf > IntInf.fromInt Word8Vector.maxLen then
              fail (AstroError.LimitExceeded, ctx, "IMAGE byte size exceeds Word8Vector.maxLen")
            else ()
          val rawBe = ByteSource.readExact (src, #dataOffset s, IntInf.toInt rawBytesInf)
          val arr = FitsArray.fromBigEndianBytes lim {
            bitpix = bp,
            shape = dims,
            scaling = sc,
            bytes = rawBe
          }
        in
          ImageData arr
        end
    end

  fun readHduFromResolved (opts : read_options) (src : ByteSource.source, s : hdu_summary) : hdu =
    let
      val ctx = "Fits.readHduFromSource"
      val lim = #limits opts
      val data =
        case #kind s of
          Primary => readImageFromSource (lim, src, s)
        | ImageExt => readImageFromSource (lim, src, s)
        | AsciiTableExt => TableData (readAsciiTableFromSource (lim, src, s))
        | BinTableExt => TableData (readBinTableFromSource (lim, src, s))
        | CompressedImageExt =>
            if #decompressTiles opts then
              ImageData (decodeZimage (lim, src, s))
            else
              TableData (readBinTableFromSource (lim, src, s))
        | CompressedTableExt =>
            TableData (readBinTableFromSource (lim, src, s))
        | UnknownExt _ =>
            let
              val db = #dataBytes s
            in
              if db = 0 then NoData
              else if db > #maxFileBytes lim then
                fail (AstroError.LimitExceeded, ctx, "raw HDU data exceeds limits.maxFileBytes")
              else if db > IntInf.fromInt Word8Vector.maxLen then
                fail (AstroError.LimitExceeded, ctx, "raw HDU data exceeds Word8Vector.maxLen")
              else
                RawData (ByteSource.readExact (src, #dataOffset s, IntInf.toInt db))
            end
    in
      {
        kind = #kind s,
        header = #header s,
        data = data
      }
    end

  fun readHduFromSource (opts : read_options) (src : ByteSource.source, s : hdu_summary) : hdu =
    let
      val rSrc = resolveSource opts src
      val () = if #verifyChecksums opts then verifyHduChecksums ("Fits.readHduFromSource", rSrc, s) else ()
    in
      readHduFromResolved opts (rSrc, s)
    end

  fun readSource (opts : read_options) (src : ByteSource.source) : document =
    let
      val rSrc = resolveSource opts src
      val summaries = inspectResolvedSource opts rSrc
    in
      Vector.map (fn s => readHduFromResolved opts (rSrc, s)) summaries
    end

  fun readBytes (opts : read_options) (bytes : Word8Vector.vector) : document =
    let
      val lim = #limits opts
      val () = AstroLimits.validate lim
      val () =
        if IntInf.fromInt (Word8Vector.length bytes) > #maxFileBytes lim then
          fail (AstroError.LimitExceeded, "Fits.readBytes", "input bytes exceed limits.maxFileBytes")
        else ()
    in
      readSource opts (ByteSource.fromBytes bytes)
    end

  fun readFile (opts : read_options) (path : string) : document =
    let
      val src =
        ByteSource.fromFile path
        handle IO.Io {name, function, ...} =>
          fail (AstroError.IoError, "Fits.readFile", "failed to open '" ^ name ^ "' (" ^ function ^ ")")
      val doc = readSource opts src
        handle e => (ByteSource.close src; raise e)
    in
      ByteSource.close src;
      doc
    end

  (* ---- HDU Builders & Queries ---- *)

  fun stripStructuralCards (hdr : header, extraDrop : string list) : card list =
    let
      val drops =
        ["SIMPLE", "XTENSION", "BITPIX", "NAXIS", "PCOUNT", "GCOUNT",
         "THEAP", "TFIELDS", "GROUPS", "EXTEND", "CHECKSUM", "DATASUM", "END"] @ extraDrop
      fun isNaxisN k =
        (Ascii.startsWith {prefix = "NAXIS", text = k} andalso String.size k > 5
         andalso CharVector.all Ascii.isDigit (String.extract (k, 5, NONE)))
      fun isZKey k =
        List.exists (fn p =>
          Ascii.startsWith {prefix = p, text = k}
          andalso String.size k > String.size p
          andalso CharVector.all Ascii.isDigit (String.extract (k, String.size p, NONE)))
          ["ZNAXIS", "ZTILE", "ZNAME", "ZVAL"]
      fun isTableColKey k =
        List.exists (fn p =>
          Ascii.startsWith {prefix = p, text = k}
          andalso String.size k > String.size p
          andalso CharVector.all Ascii.isDigit (String.extract (k, String.size p, NONE)))
          ["TTYPE", "TFORM", "TUNIT", "TDIM", "TSCAL", "TZERO", "TNULL", "TDISP", "TBCOL"]
      fun keep c =
        case c of
          KeyCard {keyword, ...} =>
            let
              val k = normKeyword keyword
            in
              not (List.exists (fn d => d = k) drops)
              andalso not (isNaxisN k)
              andalso not (isTableColKey k)
              andalso not (isZKey k)
            end
        | _ => true
    in
      List.filter keep (#cards hdr)
    end

  fun imageHeaderCards (isPrimary : bool, extname : string option, userHdr : header, arrOpt : FitsArray.t option) : card list =
    let
      val (bpInt, shp, sc) =
        case arrOpt of
          NONE => (8, [], FitsArray.unitScaling)
        | SOME arr => (FitsArray.bitpixToInt (FitsArray.bitpixOf arr), FitsArray.shape arr, FitsArray.scalingOf arr)
      val headCards =
        (if isPrimary then [KeyCard {keyword = "SIMPLE", value = ValLogical true, comment = SOME "Conforms to FITS 4.0"}]
         else [KeyCard {keyword = "XTENSION", value = ValString "IMAGE", comment = SOME "Image extension"}])
        @ [KeyCard {keyword = "BITPIX", value = ValInt (IntInf.fromInt bpInt), comment = NONE},
           KeyCard {keyword = "NAXIS", value = ValInt (IntInf.fromInt (List.length shp)), comment = NONE}]
        @ ListPair.map (fn (k, d) =>
            KeyCard {keyword = "NAXIS" ^ Int.toString k, value = ValInt (IntInf.fromInt d), comment = NONE})
            (List.tabulate (List.length shp, fn i => i + 1), shp)
        @ (if isPrimary then [KeyCard {keyword = "EXTEND", value = ValLogical true, comment = NONE}]
           else [KeyCard {keyword = "PCOUNT", value = ValInt 0, comment = NONE},
                 KeyCard {keyword = "GCOUNT", value = ValInt 1, comment = NONE}])
        @ (case extname of
             SOME nm => [KeyCard {keyword = "EXTNAME", value = ValString nm, comment = NONE}]
           | NONE => [])
      val scDrop = ["BSCALE", "BZERO", "BLANK"]
      val extDrop = case extname of SOME _ => ["EXTNAME"] | NONE => []
      val userCards = stripStructuralCards (userHdr, scDrop @ extDrop)
      val scCards =
        (if Real.!= (#bscale sc, 1.0) then [KeyCard {keyword = "BSCALE", value = ValReal (#bscale sc), comment = NONE}] else [])
        @ (if Real.!= (#bzero sc, 0.0) then [KeyCard {keyword = "BZERO", value = ValReal (#bzero sc), comment = NONE}] else [])
        @ (case #blank sc of SOME b => [KeyCard {keyword = "BLANK", value = ValInt (Int64.toLarge b), comment = NONE}] | NONE => [])
    in
      headCards @ scCards @ userCards
    end

  fun primaryHdu (hdr : header, arrOpt : FitsArray.t option) : hdu =
    let
      val cards = imageHeaderCards (true, NONE, hdr, arrOpt)
      val data =
        case arrOpt of
          NONE => NoData
        | SOME a => if FitsArray.length a = 0 then NoData else ImageData a
    in
      {kind = Primary, header = headerFromCards cards, data = data}
    end

  fun imageHdu (extname : string option, hdr : header, arr : FitsArray.t) : hdu =
    let
      val cards = imageHeaderCards (false, extname, hdr, SOME arr)
      val data = if FitsArray.length arr = 0 then NoData else ImageData arr
    in
      {kind = ImageExt, header = headerFromCards cards, data = data}
    end

  fun binTableHeaderCards (extname : string option, userHdr : header, nrows : int, rowBytes : int, heapBytes : IntInf.int, specs : FitsTable.column_spec list, extraCards : card list) : card list =
    let
      val headCards =
        [KeyCard {keyword = "XTENSION", value = ValString "BINTABLE", comment = SOME "Binary table extension"},
         KeyCard {keyword = "BITPIX", value = ValInt 8, comment = NONE},
         KeyCard {keyword = "NAXIS", value = ValInt 2, comment = NONE},
         KeyCard {keyword = "NAXIS1", value = ValInt (IntInf.fromInt rowBytes), comment = NONE},
         KeyCard {keyword = "NAXIS2", value = ValInt (IntInf.fromInt nrows), comment = NONE},
         KeyCard {keyword = "PCOUNT", value = ValInt heapBytes, comment = NONE},
         KeyCard {keyword = "GCOUNT", value = ValInt 1, comment = NONE},
         KeyCard {keyword = "TFIELDS", value = ValInt (IntInf.fromInt (List.length specs)), comment = NONE}]
        @ (case extname of
             SOME nm => [KeyCard {keyword = "EXTNAME", value = ValString nm, comment = NONE}]
           | NONE => [])
      fun colCards (_, []) = []
        | colCards (k, (sp : FitsTable.column_spec) :: rest) =
            let
              val ks = Int.toString k
              val c0 =
                [KeyCard {keyword = "TTYPE" ^ ks, value = ValString (#name sp), comment = #comment sp},
                 KeyCard {keyword = "TFORM" ^ ks, value = ValString (FitsTable.formatTform (#colType sp, #repeat sp)), comment = NONE}]
              val cUnit = case #unit sp of SOME u => [KeyCard {keyword = "TUNIT" ^ ks, value = ValString u, comment = NONE}] | NONE => []
              val cDim =
                case #tdim sp of
                  SOME ds => [KeyCard {keyword = "TDIM" ^ ks, value = ValString ("(" ^ String.concatWith "," (List.map Int.toString ds) ^ ")"), comment = NONE}]
                | NONE => []
              val cSc = case #tscale sp of SOME s => [KeyCard {keyword = "TSCAL" ^ ks, value = ValReal s, comment = NONE}] | NONE => []
              val cZr = case #tzero sp of SOME z => [KeyCard {keyword = "TZERO" ^ ks, value = ValReal z, comment = NONE}] | NONE => []
              val cNl = case #tnull sp of SOME n => [KeyCard {keyword = "TNULL" ^ ks, value = ValInt (Int64.toLarge n), comment = NONE}] | NONE => []
              val cDp = case #tdisp sp of SOME d => [KeyCard {keyword = "TDISP" ^ ks, value = ValString d, comment = NONE}] | NONE => []
            in
              c0 @ cUnit @ cDim @ cSc @ cZr @ cNl @ cDp @ colCards (k + 1, rest)
            end
      val extDrop = case extname of SOME _ => ["EXTNAME"] | NONE => []
      val userCards = stripStructuralCards (userHdr, extDrop)
    in
      headCards @ colCards (1, specs) @ extraCards @ userCards
    end

  fun encodeBinCellBytes (ctx : string, ct : FitsTable.col_type, tnullOpt : Int64.int option, count : int, c : FitsTable.cell) : Word8Vector.vector =
    let
      fun checkLen actual =
        if actual = count then ()
        else fail (AstroError.InvalidArgument, ctx,
                   "BINTABLE cell length (" ^ Int.toString actual ^ ") does not match column repeat (" ^ Int.toString count ^ ")")
    in
    case (ct, c) of
      (FitsTable.ColLogical, FitsTable.NullCell) => Word8Vector.tabulate (count, fn _ => 0w0)
    | (FitsTable.ColLogical, FitsTable.LogicalCell v) =>
        (checkLen (Vector.length v);
         Word8Vector.tabulate (count, fn k =>
           if Vector.sub (v, k) then Word8.fromInt (Char.ord #"T")
           else Word8.fromInt (Char.ord #"F")))
    | (FitsTable.ColBit, FitsTable.BitCell v) =>
        let
          val () = checkLen (Vector.length v)
          val nbytes = (count + 7) div 8
          val arr = Word8Array.array (nbytes, 0w0)
          fun setBit k =
            if k >= count then ()
            else (
              if Vector.sub (v, k) then
                let
                  val bi = k div 8
                  val cur = Word8.toInt (Word8Array.sub (arr, bi))
                  val mask = Int.fromLarge (IntInf.<< (1, Word.fromInt (7 - (k mod 8))))
                in
                  Word8Array.update (arr, bi, Word8.fromInt (cur + mask))
                end
              else ();
              setBit (k + 1)
            )
        in
          setBit 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColByte, FitsTable.ByteCell v) =>
        (checkLen (Word8Vector.length v); v)
    | (FitsTable.ColInt16, FitsTable.Int16Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 2, 0w0)
          fun loop k = if k >= count then () else (Binary.setI16BE (arr, k * 2, Vector.sub (v, k)); loop (k + 1))
        in
          loop 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColInt32, FitsTable.Int32Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 4, 0w0)
          fun loop k = if k >= count then () else (Binary.setI32BE (arr, k * 4, Vector.sub (v, k)); loop (k + 1))
        in
          loop 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColInt64, FitsTable.Int64Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 8, 0w0)
          fun loop k = if k >= count then () else (Binary.setI64BE (arr, k * 8, Int64.toLarge (Vector.sub (v, k))); loop (k + 1))
        in
          loop 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColAscii, FitsTable.AsciiCell s) =>
        let
          val slen = String.size s
        in
          Word8Vector.tabulate (count, fn k =>
            if k < slen then Word8.fromInt (Char.ord (String.sub (s, k))) else 0w32)
        end
    | (FitsTable.ColFloat32, FitsTable.Float32Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 4, 0w0)
          fun loop k = if k >= count then () else (BinaryFloat.setF32BE (arr, k * 4, Vector.sub (v, k)); loop (k + 1))
        in
          loop 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColFloat64, FitsTable.Float64Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 8, 0w0)
          fun loop k = if k >= count then () else (BinaryFloat.setF64BE (arr, k * 8, Vector.sub (v, k)); loop (k + 1))
        in
          loop 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColComplex32, FitsTable.Complex32Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 8, 0w0)
          fun loop k =
            if k >= count then ()
            else
              let
                val z = Vector.sub (v, k)
              in
                BinaryFloat.setF32BE (arr, k * 8, #re z);
                BinaryFloat.setF32BE (arr, k * 8 + 4, #im z);
                loop (k + 1)
              end
        in
          loop 0;
          Word8Array.vector arr
        end
    | (FitsTable.ColComplex64, FitsTable.Complex64Cell v) =>
        let
          val () = checkLen (Vector.length v)
          val arr = Word8Array.array (count * 16, 0w0)
          fun loop k =
            if k >= count then ()
            else
              let
                val z = Vector.sub (v, k)
              in
                BinaryFloat.setF64BE (arr, k * 16, #re z);
                BinaryFloat.setF64BE (arr, k * 16 + 8, #im z);
                loop (k + 1)
              end
        in
          loop 0;
          Word8Array.vector arr
        end
    | (_, FitsTable.NullCell) =>
        let
          val nanV = 0.0 / 0.0
        in
          case ct of
            FitsTable.ColFloat32 =>
              let
                val arr = Word8Array.array (count * 4, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF32BE (arr, k * 4, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColFloat64 =>
              let
                val arr = Word8Array.array (count * 8, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF64BE (arr, k * 8, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColComplex32 =>
              let
                val arr = Word8Array.array (count * 8, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF32BE (arr, k * 8, nanV); BinaryFloat.setF32BE (arr, k * 8 + 4, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColComplex64 =>
              let
                val arr = Word8Array.array (count * 16, 0w0)
                fun lp k = if k >= count then () else (BinaryFloat.setF64BE (arr, k * 16, nanV); BinaryFloat.setF64BE (arr, k * 16 + 8, nanV); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColByte =>
              let val b = case tnullOpt of SOME tn => Word8.fromLargeInt (Int64.toLarge tn) | NONE => 0w0
              in Word8Vector.tabulate (count, fn _ => b) end
          | FitsTable.ColInt16 =>
              let
                val v = case tnullOpt of SOME tn => (Int64.toInt tn handle Overflow => 0) | NONE => 0
                val arr = Word8Array.array (count * 2, 0w0)
                fun lp k = if k >= count then () else (Binary.setI16BE (arr, k * 2, v); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColInt32 =>
              let
                val v = case tnullOpt of SOME tn => (Int32.fromLarge (Int64.toLarge tn) handle Overflow => 0) | NONE => 0
                val arr = Word8Array.array (count * 4, 0w0)
                fun lp k = if k >= count then () else (Binary.setI32BE (arr, k * 4, v); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | FitsTable.ColInt64 =>
              let
                val v = case tnullOpt of SOME tn => Int64.toLarge tn | NONE => 0
                val arr = Word8Array.array (count * 8, 0w0)
                fun lp k = if k >= count then () else (Binary.setI64BE (arr, k * 8, v); lp (k + 1))
              in lp 0; Word8Array.vector arr end
          | _ =>
              let
                val nbytes = if ct = FitsTable.ColBit then (count + 7) div 8 else count * binElemByteSize ct
              in
                Word8Vector.tabulate (nbytes, fn _ => 0w0)
              end
        end
    | _ => fail (AstroError.InvalidArgument, ctx, "BINTABLE cell/column type mismatch")
    end

  fun cellElementCount (c : FitsTable.cell) : int =
    case c of
      FitsTable.NullCell => 0
    | FitsTable.LogicalCell v => Vector.length v
    | FitsTable.BitCell v => Vector.length v
    | FitsTable.ByteCell v => Word8Vector.length v
    | FitsTable.Int16Cell v => Vector.length v
    | FitsTable.Int32Cell v => Vector.length v
    | FitsTable.Int64Cell v => Vector.length v
    | FitsTable.AsciiCell s => String.size s
    | FitsTable.Float32Cell v => Vector.length v
    | FitsTable.Float64Cell v => Vector.length v
    | FitsTable.Complex32Cell v => Vector.length v
    | FitsTable.Complex64Cell v => Vector.length v

  fun binTableLayout (tbl : FitsTable.t) : int * IntInf.int * FitsTable.column_spec list =
    let
      val specs0 = FitsTable.schema tbl
      val nrows = FitsTable.nrows tbl
      val specs =
        List.map (fn (sp : FitsTable.column_spec) =>
          case #repeat sp of
            FitsTable.Fixed _ => sp
          | FitsTable.VarArray32 m =>
              let
                val colVec = FitsTable.getColumn (tbl, #name sp)
                fun maxLoop (r, cur) =
                  if r >= nrows then cur
                  else maxLoop (r + 1, Int.max (cur, cellElementCount (Vector.sub (colVec, r))))
                val mx = Int.max (m, maxLoop (0, 0))
              in
                {
                  name = #name sp,
                  colType = #colType sp,
                  repeat = FitsTable.VarArray32 mx,
                  tdim = #tdim sp,
                  unit = #unit sp,
                  tscale = #tscale sp,
                  tzero = #tzero sp,
                  tnull = #tnull sp,
                  tdisp = #tdisp sp,
                  comment = #comment sp
                }
              end
          | FitsTable.VarArray64 m =>
              let
                val colVec = FitsTable.getColumn (tbl, #name sp)
                fun maxLoop (r, cur) =
                  if r >= nrows then cur
                  else maxLoop (r + 1, Int.max (cur, cellElementCount (Vector.sub (colVec, r))))
                val mx = Int.max (m, maxLoop (0, 0))
              in
                {
                  name = #name sp,
                  colType = #colType sp,
                  repeat = FitsTable.VarArray64 mx,
                  tdim = #tdim sp,
                  unit = #unit sp,
                  tscale = #tscale sp,
                  tzero = #tzero sp,
                  tnull = #tnull sp,
                  tdisp = #tdisp sp,
                  comment = #comment sp
                }
              end) specs0
      val rowBytes = List.foldl (fn (sp, acc) => acc + binFieldByteSize (#colType sp, #repeat sp)) 0 specs
      fun calcHeap ([], acc) = acc
        | calcHeap (sp :: rest, acc) =
            case #repeat sp of
              FitsTable.Fixed _ => calcHeap (rest, acc)
            | _ =>
                let
                  val colVec = FitsTable.getColumn (tbl, #name sp)
                  val ct = #colType sp
                  fun sumR (r, s : IntInf.int) =
                    if r >= nrows then s
                    else
                      let
                        val cnt = cellElementCount (Vector.sub (colVec, r))
                        val b =
                          if ct = FitsTable.ColBit then (cnt + 7) div 8
                          else cnt * binElemByteSize ct
                      in
                        sumR (r + 1, IntInf.+ (s, IntInf.fromInt b))
                      end
                in
                  calcHeap (rest, sumR (0, acc))
                end
      val heapBytes = calcHeap (specs, 0)
    in
      (rowBytes, heapBytes, specs)
    end

  fun binTableHdu (extname : string option, hdr : header, tbl : FitsTable.t) : hdu =
    let
      val (rowBytes, heapBytes, specs) = binTableLayout tbl
      val cards = binTableHeaderCards (extname, hdr, FitsTable.nrows tbl, rowBytes, heapBytes, specs, [])
    in
      {kind = BinTableExt, header = headerFromCards cards, data = TableData tbl}
    end

  fun asciiColSpecAndFormat (sp : FitsTable.column_spec, cells : FitsTable.cell vector) : FitsTable.column_spec * int * string =
    let
      val ctx = "Fits.asciiTableHdu"
      val ct = #colType sp
      fun requireScalar () =
        case #repeat sp of
          FitsTable.Fixed 1 => ()
        | _ => fail (AstroError.InvalidArgument, ctx, "ASCII TABLE numeric columns must be scalar (Fixed 1)")
      val (tform, w, ct') =
        case ct of
          FitsTable.ColAscii =>
            let
              val r =
                case #repeat sp of
                  FitsTable.Fixed n => n
                | _ => fail (AstroError.InvalidArgument, ctx, "ASCII TABLE does not support VLA columns")
              val mx = Vector.foldl (fn (c, acc) => Int.max (acc, cellElementCount c)) (Int.max (1, r)) cells
            in
              ("A" ^ Int.toString mx, mx, FitsTable.ColAscii)
            end
        | FitsTable.ColByte => (requireScalar (); ("I6", 6, FitsTable.ColInt32))
        | FitsTable.ColInt16 => (requireScalar (); ("I8", 8, FitsTable.ColInt32))
        | FitsTable.ColInt32 => (requireScalar (); ("I12", 12, FitsTable.ColInt32))
        | FitsTable.ColInt64 => (requireScalar (); ("I21", 21, FitsTable.ColInt64))
        | FitsTable.ColFloat32 => (requireScalar (); ("E15.7", 15, FitsTable.ColFloat64))
        | FitsTable.ColFloat64 => (requireScalar (); ("D24.16", 24, FitsTable.ColFloat64))
        | _ => fail (AstroError.InvalidArgument, ctx, "unsupported column type for ASCII TABLE")
      val sp' : FitsTable.column_spec = {
        name = #name sp,
        colType = ct',
        repeat = FitsTable.Fixed (if ct' = FitsTable.ColAscii then w else 1),
        tdim = NONE,
        unit = #unit sp,
        tscale = #tscale sp,
        tzero = #tzero sp,
        tnull = #tnull sp,
        tdisp = #tdisp sp,
        comment = #comment sp
      }
    in
      (sp', w, tform)
    end

  fun asciiTableHdu (extname : string option, hdr : header, tbl : FitsTable.t) : hdu =
    let
      val specs0 = FitsTable.schema tbl
      val nrows = FitsTable.nrows tbl
      fun buildMeta ([], _, acc) = List.rev acc
        | buildMeta (sp :: rest, colStart, acc) =
            let
              val cells = FitsTable.getColumn (tbl, #name sp)
              val (sp', w, tf) = asciiColSpecAndFormat (sp, cells)
            in
              buildMeta (rest, colStart + w + 1, (sp', colStart, w, tf) :: acc)
            end
      val meta = buildMeta (specs0, 1, [])
      val rowBytes =
        case List.rev meta of
          [] => 0
        | (_, cStart, w, _) :: _ => cStart - 1 + w
      val headCards =
        [KeyCard {keyword = "XTENSION", value = ValString "TABLE", comment = SOME "ASCII table extension"},
         KeyCard {keyword = "BITPIX", value = ValInt 8, comment = NONE},
         KeyCard {keyword = "NAXIS", value = ValInt 2, comment = NONE},
         KeyCard {keyword = "NAXIS1", value = ValInt (IntInf.fromInt rowBytes), comment = NONE},
         KeyCard {keyword = "NAXIS2", value = ValInt (IntInf.fromInt nrows), comment = NONE},
         KeyCard {keyword = "PCOUNT", value = ValInt 0, comment = NONE},
         KeyCard {keyword = "GCOUNT", value = ValInt 1, comment = NONE},
         KeyCard {keyword = "TFIELDS", value = ValInt (IntInf.fromInt (List.length meta)), comment = NONE}]
        @ (case extname of
             SOME nm => [KeyCard {keyword = "EXTNAME", value = ValString nm, comment = NONE}]
           | NONE => [])
      fun colCards (_, []) = []
        | colCards (k, (sp : FitsTable.column_spec, tbcol, _, tform) :: rest) =
            let
              val ks = Int.toString k
              val c0 =
                [KeyCard {keyword = "TTYPE" ^ ks, value = ValString (#name sp), comment = #comment sp},
                 KeyCard {keyword = "TBCOL" ^ ks, value = ValInt (IntInf.fromInt tbcol), comment = NONE},
                 KeyCard {keyword = "TFORM" ^ ks, value = ValString tform, comment = NONE}]
              val cU = case #unit sp of SOME u => [KeyCard {keyword = "TUNIT" ^ ks, value = ValString u, comment = NONE}] | NONE => []
              val cS = case #tscale sp of SOME s => [KeyCard {keyword = "TSCAL" ^ ks, value = ValReal s, comment = NONE}] | NONE => []
              val cZ = case #tzero sp of SOME z => [KeyCard {keyword = "TZERO" ^ ks, value = ValReal z, comment = NONE}] | NONE => []
              val cN = case #tnull sp of SOME n => [KeyCard {keyword = "TNULL" ^ ks, value = ValString (smlNumToFits (Int64.toString n)), comment = NONE}] | NONE => []
            in
              c0 @ cU @ cS @ cZ @ cN @ colCards (k + 1, rest)
            end
      val extDrop = case extname of SOME _ => ["EXTNAME"] | NONE => []
      val userCards = stripStructuralCards (hdr, extDrop)
      val allCards = headCards @ colCards (1, meta) @ userCards
    in
      {kind = AsciiTableExt, header = headerFromCards allCards, data = TableData tbl}
    end

  fun mapCompression (c : tile_compression) : FitsTile.compression =
    case c of
      TileNoCompress => FitsTile.NoCompress
    | TileGzip1 => FitsTile.Gzip1
    | TileGzip2 => FitsTile.Gzip2
    | TileRice1 r => FitsTile.Rice1 r
    | TilePlio1 => FitsTile.Plio1
    | TileHcompress1 h => FitsTile.Hcompress1 h

  fun mapQuantize (q : tile_quantize) : FitsTile.quantize =
    case q of
      QuantNone => FitsTile.QNone
    | QuantSubtractiveDither1 x => FitsTile.QSubDither1 x
    | QuantSubtractiveDither2 x => FitsTile.QSubDither2 x

  fun compressedImageHdu (extname : string option, hdr : header, cfg : tile_config, arr : FitsArray.t) : hdu =
    let
      val ctx = "Fits.compressedImageHdu"
      val bp = FitsArray.bitpixOf arr
      val dims = FitsArray.shape arr
      val sc = FitsArray.scalingOf arr
      val compact = FitsArray.toCompact arr
      val imgBytes = #bytes (FitsArray.rawDescriptor compact)
      val elemBytes = FitsArray.bytesPerElement bp
      val tshape =
        case dims of
          [] => []
        | d0 :: ds =>
            case #tileShape cfg of
              NONE => d0 :: List.map (fn _ => 1) ds
            | SOME ts =>
                if List.length ts <> List.length dims then
                  fail (AstroError.InvalidArgument, ctx, "tileShape rank does not match array rank")
                else
                  ListPair.map (fn (d, t) =>
                    if t <= 0 then fail (AstroError.InvalidArgument, ctx, "tileShape dimensions must be > 0")
                    else Int.min (d, t)) (dims, ts)
      val tgrid = tileGridDims (dims, tshape)
      val ntiles =
        if List.null dims orelse FitsArray.length compact = 0 then 0
        else List.foldl (fn (d, a) => d * a) 1 tgrid
      val tileComp = mapCompression (#compression cfg)
      val tileQuant = mapQuantize (#quantize cfg)
      val compDyn = DynArray.new (Int.max (1, ntiles), FitsTable.NullCell)
      val uncompDyn = DynArray.new (Int.max (1, ntiles), FitsTable.NullCell)
      val zscaleDyn = DynArray.new (Int.max (1, ntiles), FitsTable.NullCell)
      val zzeroDyn = DynArray.new (Int.max (1, ntiles), FitsTable.NullCell)
      val zblankDyn = DynArray.new (Int.max (1, ntiles), FitsTable.NullCell)
      val anyUncompRef = ref false
      val anyQuantRef = ref false
      fun tileLoop ti =
        if ti >= ntiles then ()
        else
          let
            val tc = unflattenIdx (ti, tgrid)
            val origin = ListPair.map (fn (c, ts) => c * ts) (tc, tshape)
            val tdims = ListPair.map (fn (d, (o0, ts)) => Int.min (ts, d - o0)) (dims, ListPair.zip (origin, tshape))
            val tElems = List.foldl (fn (d, a) => d * a) 1 tdims
            val tileArr = Word8Array.array (tElems * elemBytes, 0w0)
            val () = copyTileRect {
              elemBytes = elemBytes,
              imgBytes = tileArr,
              imgDims = dims,
              tileBytes = Word8Vector.fromList [],
              tileOrigin = origin,
              tileDims = tdims,
              toImg = false,
              imgVecOpt = SOME imgBytes,
              tileArrOpt = SOME tileArr
            }
            val res = FitsTile.encodeTile {
              compression = tileComp,
              quantize = tileQuant,
              tileIndex = ti,
              zbitpix = bp,
              tileDims = tdims,
              leBytes = Word8Array.vector tileArr
            }
          in
            if #isUncompressed res then (
              anyUncompRef := true;
              DynArray.push (compDyn, FitsTable.ByteCell (Word8Vector.fromList []));
              DynArray.push (uncompDyn, FitsTable.ByteCell (#compressed res))
            ) else (
              DynArray.push (compDyn, FitsTable.ByteCell (#compressed res));
              DynArray.push (uncompDyn, FitsTable.ByteCell (Word8Vector.fromList []))
            );
            (case (#zscale res, #zzero res, #zblank res) of
               (SOME zs, SOME zz, SOME zb) => (
                 anyQuantRef := true;
                 DynArray.push (zscaleDyn, FitsTable.Float64Cell (Vector.fromList [zs]));
                 DynArray.push (zzeroDyn, FitsTable.Float64Cell (Vector.fromList [zz]));
                 DynArray.push (zblankDyn, FitsTable.Int32Cell (Vector.fromList [zb]))
               )
             | _ => (
                 DynArray.push (zscaleDyn, FitsTable.Float64Cell (Vector.fromList [1.0]));
                 DynArray.push (zzeroDyn, FitsTable.Float64Cell (Vector.fromList [0.0]));
                 DynArray.push (zblankDyn, FitsTable.Int32Cell (Vector.fromList [0]))
               ));
            tileLoop (ti + 1)
          end
      val () = tileLoop 0
      fun mkSpec (nm, ct, rep) : FitsTable.column_spec = {
        name = nm,
        colType = ct,
        repeat = rep,
        tdim = NONE,
        unit = NONE,
        tscale = NONE,
        tzero = NONE,
        tnull = NONE,
        tdisp = NONE,
        comment = NONE
      }
      val compCol : FitsTable.column = {
        spec = mkSpec ("COMPRESSED_DATA", FitsTable.ColByte, FitsTable.VarArray32 0),
        cells = DynArray.toVector compDyn
      }
      val uncompCols =
        if !anyUncompRef then
          [{spec = mkSpec ("UNCOMPRESSED_DATA", FitsTable.ColByte, FitsTable.VarArray32 0),
            cells = DynArray.toVector uncompDyn}]
        else []
      val quantCols =
        if !anyQuantRef then
          [{spec = mkSpec ("ZSCALE", FitsTable.ColFloat64, FitsTable.Fixed 1),
            cells = DynArray.toVector zscaleDyn},
           {spec = mkSpec ("ZZERO", FitsTable.ColFloat64, FitsTable.Fixed 1),
            cells = DynArray.toVector zzeroDyn},
           {spec = mkSpec ("ZBLANK", FitsTable.ColInt32, FitsTable.Fixed 1),
            cells = DynArray.toVector zblankDyn}]
        else []
      val tbl = FitsTable.fromColumns (compCol :: (uncompCols @ quantCols))
      val (rowBytes, heapBytes, specs) = binTableLayout tbl
      val zcmpName =
        case #compression cfg of
          TileNoCompress => "NOCOMPRESS"
        | TileGzip1 => "GZIP_1"
        | TileGzip2 => "GZIP_2"
        | TileRice1 _ => "RICE_1"
        | TilePlio1 => "PLIO_1"
        | TileHcompress1 _ => "HCOMPRESS_1"
      val zParamCards =
        case #compression cfg of
          TileRice1 {blockSize, bytePix} =>
            let
              val effBp =
                if bp = FitsArray.F32 orelse bp = FitsArray.F64 orelse bp = FitsArray.I32 then 4
                else if bp = FitsArray.U8 then 1
                else if bytePix = 4 then 4
                else 2
            in
              [KeyCard {keyword = "ZNAME1", value = ValString "BLOCKSIZE", comment = NONE},
               KeyCard {keyword = "ZVAL1", value = ValInt (IntInf.fromInt blockSize), comment = NONE},
               KeyCard {keyword = "ZNAME2", value = ValString "BYTEPIX", comment = NONE},
               KeyCard {keyword = "ZVAL2", value = ValInt (IntInf.fromInt effBp), comment = NONE}]
            end
        | TileHcompress1 {scale, smooth} =>
            [KeyCard {keyword = "ZNAME1", value = ValString "SCALE", comment = NONE},
             KeyCard {keyword = "ZVAL1", value = ValReal scale, comment = NONE},
             KeyCard {keyword = "ZNAME2", value = ValString "SMOOTH", comment = NONE},
             KeyCard {keyword = "ZVAL2", value = ValInt (if smooth then 1 else 0), comment = NONE}]
        | _ => []
      val zqCards =
        if not (!anyQuantRef) then
          [KeyCard {keyword = "ZQUANTIZ", value = ValString "NONE", comment = NONE}]
        else
          case #quantize cfg of
            QuantNone =>
              [KeyCard {keyword = "ZQUANTIZ", value = ValString "NONE", comment = NONE}]
          | QuantSubtractiveDither1 {qLevel, seed} =>
              [KeyCard {keyword = "ZQUANTIZ", value = ValString "SUBTRACTIVE_DITHER_1", comment = NONE},
               KeyCard {keyword = "ZQUANT", value = ValReal qLevel, comment = NONE},
               KeyCard {keyword = "ZDITHER0", value = ValInt (IntInf.fromInt seed), comment = NONE}]
          | QuantSubtractiveDither2 {qLevel, seed} =>
              [KeyCard {keyword = "ZQUANTIZ", value = ValString "SUBTRACTIVE_DITHER_2", comment = NONE},
               KeyCard {keyword = "ZQUANT", value = ValReal qLevel, comment = NONE},
               KeyCard {keyword = "ZDITHER0", value = ValInt (IntInf.fromInt seed), comment = NONE}]
      val zHeadCards =
        [KeyCard {keyword = "ZIMAGE", value = ValLogical true, comment = SOME "Tile-compressed image"},
         KeyCard {keyword = "ZBITPIX", value = ValInt (IntInf.fromInt (FitsArray.bitpixToInt bp)), comment = NONE},
         KeyCard {keyword = "ZNAXIS", value = ValInt (IntInf.fromInt (List.length dims)), comment = NONE}]
        @ ListPair.map (fn (k, d) =>
            KeyCard {keyword = "ZNAXIS" ^ Int.toString k, value = ValInt (IntInf.fromInt d), comment = NONE})
            (List.tabulate (List.length dims, fn i => i + 1), dims)
        @ ListPair.map (fn (k, t) =>
            KeyCard {keyword = "ZTILE" ^ Int.toString k, value = ValInt (IntInf.fromInt t), comment = NONE})
            (List.tabulate (List.length tshape, fn i => i + 1), tshape)
        @ [KeyCard {keyword = "ZCMPTYPE", value = ValString zcmpName, comment = NONE}]
        @ zParamCards
        @ zqCards
        @ (if Real.!= (#bscale sc, 1.0) then [KeyCard {keyword = "BSCALE", value = ValReal (#bscale sc), comment = NONE}] else [])
        @ (if Real.!= (#bzero sc, 0.0) then [KeyCard {keyword = "BZERO", value = ValReal (#bzero sc), comment = NONE}] else [])
        @ (case #blank sc of SOME b => [KeyCard {keyword = "BLANK", value = ValInt (Int64.toLarge b), comment = NONE}] | NONE => [])
      val dropKeys = ["ZIMAGE", "ZBITPIX", "ZNAXIS", "ZCMPTYPE", "ZQUANTIZ", "ZQUANT", "ZDITHER0", "BSCALE", "BZERO", "BLANK"]
      val cleanHdr = List.foldl (fn (k, h) => removeCard (h, k)) hdr dropKeys
      val cards = binTableHeaderCards (extname, cleanHdr, FitsTable.nrows tbl, rowBytes, heapBytes, specs, zHeadCards)
    in
      {kind = CompressedImageExt, header = headerFromCards cards, data = TableData tbl}
    end

  fun findHdu (doc : document, extname : string) : (int * hdu) option =
    let
      val target = Ascii.toUpper (trimSpaces extname)
      val n = Vector.length doc
      fun loop i =
        if i >= n then NONE
        else
          let
            val h = Vector.sub (doc, i)
          in
            case getString (#header h, "EXTNAME") of
              SOME nm =>
                if Ascii.toUpper (trimSpaces nm) = target then SOME (i, h)
                else loop (i + 1)
            | NONE => loop (i + 1)
          end
    in
      loop 0
    end

  fun findHduVersion (doc : document, extname : string, extver : int) : (int * hdu) option =
    let
      val target = Ascii.toUpper (trimSpaces extname)
      val n = Vector.length doc
      fun loop i =
        if i >= n then NONE
        else
          let
            val h = Vector.sub (doc, i)
          in
            case (getString (#header h, "EXTNAME"), getInt (#header h, "EXTVER")) of
              (SOME nm, SOME v) =>
                if Ascii.toUpper (trimSpaces nm) = target andalso v = extver then SOME (i, h)
                else loop (i + 1)
            | _ => loop (i + 1)
          end
    in
      loop 0
    end

  (* ---- Encoding HDU Payloads & Writing Documents ---- *)

  fun encodeBinTableBytes (tbl : FitsTable.t) : Word8Vector.vector =
    let
      val ctx = "Fits.encodeBinTableBytes"
      val (rowBytes, heapBytes, specs) = binTableLayout tbl
      val nrows = FitsTable.nrows tbl
      val mainSize = nrows * rowBytes
      val mainArr = Word8Array.array (mainSize, 0w0)
      val heapBuf = ByteBuf.new (Int.max (16, IntInf.toInt heapBytes))
      fun writeRowCol (r, colOff, sp : FitsTable.column_spec, colVec : FitsTable.cell vector) =
        let
          val ct = #colType sp
          val rep = #repeat sp
          val dstOff = r * rowBytes + colOff
          val cell = Vector.sub (colVec, r)
        in
          case rep of
            FitsTable.Fixed count =>
              let
                val b = encodeBinCellBytes (ctx, ct, #tnull sp, count, cell)
              in
                Word8Array.copyVec {src = b, dst = mainArr, di = dstOff}
              end
          | FitsTable.VarArray32 _ =>
              let
                val cnt = cellElementCount cell
                val heapOff = ByteBuf.length heapBuf
                val b = encodeBinCellBytes (ctx, ct, #tnull sp, cnt, cell)
              in
                ByteBuf.pushBytes (heapBuf, b);
                Binary.setI32BE (mainArr, dstOff, Int32.fromInt cnt);
                Binary.setI32BE (mainArr, dstOff + 4, Int32.fromInt heapOff)
              end
          | FitsTable.VarArray64 _ =>
              let
                val cnt = cellElementCount cell
                val heapOff = ByteBuf.length heapBuf
                val b = encodeBinCellBytes (ctx, ct, #tnull sp, cnt, cell)
              in
                ByteBuf.pushBytes (heapBuf, b);
                Binary.setI64BE (mainArr, dstOff, IntInf.fromInt cnt);
                Binary.setI64BE (mainArr, dstOff + 8, IntInf.fromInt heapOff)
              end
        end
      fun colLoop ([], _) = ()
        | colLoop (sp :: rest, colOff) =
            let
              val colVec = FitsTable.getColumn (tbl, #name sp)
              fun rLoop r =
                if r >= nrows then ()
                else (writeRowCol (r, colOff, sp, colVec); rLoop (r + 1))
            in
              rLoop 0;
              colLoop (rest, colOff + binFieldByteSize (#colType sp, #repeat sp))
            end
    in
      colLoop (specs, 0);
      Word8Vector.concat [Word8Array.vector mainArr, ByteBuf.toVector heapBuf]
    end

  fun encodeAsciiTableBytes (hdr : header, tbl : FitsTable.t) : Word8Vector.vector =
    let
      val ctx = "Fits.encodeAsciiTableBytes"
      val (_, nrows, colInfos) = readAsciiTableSpecs (ctx, AstroLimits.unlimited, hdr)
      val rowBytes = IntInf.toInt (requireIntInf (ctx, hdr, "NAXIS1"))
      val arr = Word8Array.array (nrows * rowBytes, 0w32)
      fun fmtFloatForWidth (width : int, isF32 : bool, x : real) : string =
        let
          val primary =
            if isF32 then smlNumToFits (Real.fmt (StringCvt.GEN (SOME 7)) x)
            else formatFitsReal x
        in
          if String.size primary <= width then primary
          else
            let
              val prec = Int.max (1, width - 8)
            in
              smlNumToFits (Real.fmt (StringCvt.SCI (SOME prec)) x)
            end
        end
      fun fmtCell (sp : FitsTable.column_spec, width : int, c : FitsTable.cell) : string =
        let
          val tnullTxt =
            case #tnull sp of
              SOME n => smlNumToFits (Int64.toString n)
            | NONE => ""
        in
          case c of
            FitsTable.NullCell => padRightSpaces (width, tnullTxt)
          | FitsTable.AsciiCell s => padRightSpaces (width, s)
          | FitsTable.ByteCell v =>
              if Word8Vector.length v = 0 then padRightSpaces (width, tnullTxt)
              else padLeftSpaces (width, Int.toString (Word8.toInt (Word8Vector.sub (v, 0))))
          | FitsTable.Int16Cell v =>
              if Vector.length v = 0 then padRightSpaces (width, tnullTxt)
              else padLeftSpaces (width, smlNumToFits (Int.toString (Vector.sub (v, 0))))
          | FitsTable.Int32Cell v =>
              if Vector.length v = 0 then padRightSpaces (width, tnullTxt)
              else padLeftSpaces (width, smlNumToFits (Int32.toString (Vector.sub (v, 0))))
          | FitsTable.Int64Cell v =>
              if Vector.length v = 0 then padRightSpaces (width, tnullTxt)
              else padLeftSpaces (width, smlNumToFits (Int64.toString (Vector.sub (v, 0))))
          | FitsTable.Float32Cell v =>
              if Vector.length v = 0 then padRightSpaces (width, tnullTxt)
              else
                let
                  val x = Vector.sub (v, 0)
                in
                  if Real.isFinite x then padLeftSpaces (width, fmtFloatForWidth (width, true, x))
                  else padRightSpaces (width, tnullTxt)
                end
          | FitsTable.Float64Cell v =>
              if Vector.length v = 0 then padRightSpaces (width, tnullTxt)
              else
                let
                  val x = Vector.sub (v, 0)
                in
                  if Real.isFinite x then padLeftSpaces (width, fmtFloatForWidth (width, false, x))
                  else padRightSpaces (width, tnullTxt)
                end
          | _ => fail (AstroError.InvalidArgument, ctx, "unsupported cell in ASCII TABLE")
        end
      fun writeCol (sp : FitsTable.column_spec, colOff : int, width : int, _) =
        let
          val colVec = FitsTable.getColumn (tbl, #name sp)
          fun rLoop r =
            if r >= nrows then ()
            else
              let
                val txt = fmtCell (sp, width, Vector.sub (colVec, r))
                val take = Int.min (width, String.size txt)
                val dstBase = r * rowBytes + colOff
                fun bLoop k =
                  if k >= take then ()
                  else (
                    Word8Array.update (arr, dstBase + k, Word8.fromInt (Char.ord (String.sub (txt, k))));
                    bLoop (k + 1)
                  )
              in
                bLoop 0;
                rLoop (r + 1)
              end
        in
          rLoop 0
        end
    in
      List.app writeCol colInfos;
      Word8Array.vector arr
    end

  fun padBlockBytes (padByte : Word8.word, v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val rem = n mod blockBytes
    in
      if n = 0 orelse rem = 0 then v
      else
        let
          val padLen = blockBytes - rem
        in
          Word8Vector.concat [v, Word8Vector.tabulate (padLen, fn _ => padByte)]
        end
    end

  fun withChecksumsHeader (hdr : header, paddedData : Word8Vector.vector) : header =
    let
      val dsum = datasum paddedData
      val dStr = Word32.fmt StringCvt.DEC dsum
      val h1 = setCard (hdr, "DATASUM", ValString dStr, SOME "Data unit checksum")
      val h2 = setCard (h1, "CHECKSUM", ValString "0000000000000000", SOME "HDU checksum")
      val hBytes = serializeHeaderBytes h2
      val hsum = datasum hBytes
      val total = sum1c (hsum, dsum)
      val cStr = encodeChecksum (Word32.notb total)
    in
      setCard (h2, "CHECKSUM", ValString cStr, SOME "HDU checksum")
    end

  fun encodeHduBytes (opts : write_options) (h : hdu) : Word8Vector.vector * Word8Vector.vector =
    let
      val ctx = "Fits.writeSink"
      val (rawData, padByte) =
        case #data h of
          NoData => (Word8Vector.fromList [], 0w0)
        | ImageData arr => (FitsArray.toBigEndianBytes arr, 0w0)
        | TableData tbl =>
            (case #kind h of
               AsciiTableExt => (encodeAsciiTableBytes (#header h, tbl), 0w32)
             | _ => (encodeBinTableBytes tbl, 0w0))
        | RawData v => (v, 0w0)
      val paddedData = padBlockBytes (padByte, rawData)
      val hdr =
        if #writeChecksums opts then withChecksumsHeader (#header h, paddedData)
        else #header h
      val hdrBytes = serializeHeaderBytes hdr
      val _ = ctx
    in
      (hdrBytes, paddedData)
    end

  fun writeSink (opts : write_options) (doc : document, sink : ByteSink.sink) : unit =
    let
      val ctx = "Fits.writeSink"
      val () =
        if Vector.length doc = 0 then
          fail (AstroError.InvalidArgument, ctx, "FITS document must contain at least a Primary HDU")
        else ()
    in
      if #gzipOutput opts then
        let
          val def = Gzip.newDeflater Deflate.Default
          fun writeGz v =
            if Word8Vector.length v = 0 then ()
            else ByteSink.writeBytes (sink, Gzip.deflateChunk (def, Word8VectorSlice.full v))
        in
          Vector.app (fn h =>
            let
              val (hb, db) = encodeHduBytes opts h
            in
              writeGz hb;
              writeGz db
            end) doc;
          ByteSink.writeBytes (sink, Gzip.finishDeflate def)
        end
      else
        Vector.app (fn h =>
          let
            val (hb, db) = encodeHduBytes opts h
          in
            ByteSink.writeBytes (sink, hb);
            ByteSink.writeBytes (sink, db)
          end) doc
    end

  fun writeBytes (opts : write_options) (doc : document) : Word8Vector.vector =
    let
      val (sink, finish) = ByteSink.toBytes ()
    in
      writeSink opts (doc, sink);
      ByteSink.close sink;
      finish ()
    end

  fun writeFile (opts : write_options) (path : string, doc : document) : unit =
    FileIo.withAtomicFile path (fn sink => writeSink opts (doc, sink))
    handle IO.Io {name, function, ...} =>
      fail (AstroError.IoError, "Fits.writeFile", "failed to write '" ^ name ^ "' (" ^ function ^ ")")

  (* ---- Lossless Surgical Header Updating ---- *)

  fun updateHeaders {opts, src, dst, transforms} : unit =
    let
      val ctx = "Fits.updateHeaders"
      val rSrc = resolveSource opts src
      val summaries = inspectResolvedSource opts rSrc
      val n = Vector.length summaries
      fun findTransform idx =
        List.foldl (fn ((i, f), acc) => if i = idx then SOME f else acc) NONE transforms
      val () = List.app (fn (i, _) =>
        if i < 0 orelse i >= n then
          fail (AstroError.OutOfRange, ctx, "transform HDU index " ^ Int.toString i ^ " out of bounds")
        else ()) transforms
      fun processOne (s : hdu_summary) =
        case findTransform (#index s) of
          NONE =>
            let
              val totalLen = IntInf.+ (#headerBytes s, #paddedDataBytes s)
            in
              ByteSink.copyRange {src = rSrc, offset = #headerOffset s, length = totalLen, dst = dst}
            end
        | SOME f =>
            let
              val hdr' = f (#header s)
              val hdrFinal =
                case getCard (hdr', "CHECKSUM") of
                  NONE => hdr'
                | SOME _ =>
                    let
                      val dsum = datasumSourceRange (rSrc, #dataOffset s, #paddedDataBytes s)
                      val dStr = Word32.fmt StringCvt.DEC dsum
                      val h1 =
                        case getCard (hdr', "DATASUM") of
                          SOME _ => setCard (hdr', "DATASUM", ValString dStr, SOME "Data unit checksum")
                        | NONE => hdr'
                      val h2 = setCard (h1, "CHECKSUM", ValString "0000000000000000", SOME "HDU checksum")
                      val hb = serializeHeaderBytes h2
                      val hsum = datasum hb
                      val cStr = encodeChecksum (Word32.notb (sum1c (hsum, dsum)))
                    in
                      setCard (h2, "CHECKSUM", ValString cStr, SOME "HDU checksum")
                    end
              val hb = serializeHeaderBytes hdrFinal
            in
              ByteSink.writeBytes (dst, hb);
              if #paddedDataBytes s > 0 then
                ByteSink.copyRange {src = rSrc, offset = #dataOffset s, length = #paddedDataBytes s, dst = dst}
              else ()
            end
    in
      Vector.app processOne summaries
    end

  (* ---- Pretty Printing ---- *)

  fun fmtCardValue (v : card_value) : string =
    case v of
      ValLogical true => "T"
    | ValLogical false => "F"
    | ValInt n => smlNumToFits (IntInf.toString n)
    | ValReal r => formatFitsReal r
    | ValComplex z => "(" ^ formatFitsReal (#re z) ^ ", " ^ formatFitsReal (#im z) ^ ")"
    | ValString s => "'" ^ escapeFitsQuotes s ^ "'"
    | ValEmpty => ""

  fun headerToPretty (hdr : header) : unit Pretty.doc =
    let
      fun fmtCard c =
        case c of
          KeyCard {keyword, value, comment} =>
            let
              val vTxt = fmtCardValue value
              val base = padRightSpaces (8, keyword) ^ " = " ^ vTxt
              val cTxt = case comment of SOME s => " / " ^ s | NONE => ""
            in
              Pretty.text (base ^ cTxt)
            end
        | CommentCard s => Pretty.text ("COMMENT " ^ s)
        | HistoryCard s => Pretty.text ("HISTORY " ^ s)
        | BlankCard s => Pretty.text ("        " ^ s)
      val docs = List.map fmtCard (#cards hdr)
      val endDoc = Pretty.text "END"
    in
      case docs of
        [] => endDoc
      | d :: ds =>
          Pretty.concat (d :: List.foldr (fn (x, acc) => Pretty.hardline :: x :: acc) [Pretty.hardline, endDoc] ds)
    end
end
