(* Timed speech transcripts, SubRip (.srt) and WebVTT (.vtt) subtitle codecs,
   JSON serialization, forced word-timing alignment, and WER/CER evaluation.

   Implements: SPEECH_TRANSCRIPT *)
structure SpeechTranscript :> SPEECH_TRANSCRIPT =
struct
  type word_timing = {
    word : string,
    startSec : real,
    endSec : real,
    confidence : real option
  }

  type segment = {
    id : int,
    startSec : real,
    endSec : real,
    text : string,
    speaker : string option,
    confidence : real option,
    words : word_timing list
  }

  type t = {
    language : string option,
    durationSec : real,
    segments : segment list
  }

  fun failDecode (msg : string) : 'a =
    SpeechError.fail (SpeechError.Decode, msg)

  val empty : t = {
    language = NONE,
    durationSec = 0.0,
    segments = []
  }

  (* ---- String & Validation Helpers ---- *)

  fun isSpaceChar (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    let
      val ss = Substring.full s
      val ss1 = Substring.dropl isSpaceChar ss
      val ss2 = Substring.dropr isSpaceChar ss1
    in
      Substring.string ss2
    end

  fun stripBom (s : string) : string =
    if String.size s >= 3
       andalso String.sub (s, 0) = #"\239"
       andalso String.sub (s, 1) = #"\187"
       andalso String.sub (s, 2) = #"\191"
    then String.extract (s, 3, NONE)
    else s

  fun normalizeNewlines (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" then (
              CharBuf.pushChar (buf, #"\n");
              if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then loop (i + 2)
              else loop (i + 1)
            ) else (
              CharBuf.pushChar (buf, c);
              loop (i + 1)
            )
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun splitLines (s : string) : string list =
    String.fields (fn c => c = #"\n") (normalizeNewlines (stripBom s))

  fun validateFiniteNonNeg (label : string, x : real) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      failDecode (label ^ " must be finite and non-negative")
    else ()

  fun validateConfOpt (label : string, cOpt : real option) : unit =
    case cOpt of
      NONE => ()
    | SOME c =>
        if not (Real.isFinite c) orelse c < 0.0 orelse c > 1.0 then
          failDecode (label ^ " confidence must lie in [0.0, 1.0]")
        else ()

  fun validateWordTiming (w : word_timing) : unit =
    (validateFiniteNonNeg ("word startSec", #startSec w);
     validateFiniteNonNeg ("word endSec", #endSec w);
     if #endSec w < #startSec w then
       failDecode ("word endSec precedes startSec for \"" ^ #word w ^ "\"")
     else ();
     validateConfOpt ("word", #confidence w))

  fun validateSegment (s : segment) : unit =
    (if #id s < 0 then failDecode "segment id must be non-negative" else ();
     validateFiniteNonNeg ("segment startSec", #startSec s);
     validateFiniteNonNeg ("segment endSec", #endSec s);
     if #endSec s < #startSec s then
       failDecode ("segment endSec precedes startSec at id " ^ Int.toString (#id s))
     else ();
     validateConfOpt ("segment", #confidence s);
     List.app validateWordTiming (#words s))

  fun fromSegmentsWithDuration ({language, durationSec, segments} :
      {language : string option, durationSec : real, segments : segment list}) : t =
    (validateFiniteNonNeg ("durationSec", durationSec);
     List.app validateSegment segments;
     {language = language, durationSec = durationSec, segments = segments})

  fun fromSegments ({language, segments} : {language : string option, segments : segment list}) : t =
    let
      val () = List.app validateSegment segments
      val maxEnd = List.foldl (fn (s : segment, acc) => Real.max (acc, #endSec s)) 0.0 segments
    in
      {language = language, durationSec = maxEnd, segments = segments}
    end

  fun segments (tr : t) : segment list = #segments tr
  fun language (tr : t) : string option = #language tr
  fun withLanguage (lang : string option) (tr : t) : t =
    {language = lang, durationSec = #durationSec tr, segments = #segments tr}
  fun durationSec (tr : t) : real = #durationSec tr

  fun fullText (tr : t) : string =
    let
      val parts =
        List.mapPartial (fn (s : segment) =>
          let val txt = trim (#text s)
          in if txt = "" then NONE else SOME txt end) (#segments tr)
    in
      String.concatWith " " parts
    end

  fun wordTimings (tr : t) : word_timing list =
    List.concat (List.map #words (#segments tr))

  (* ---- Timestamp Parsing & Formatting ---- *)

  fun parseExactDigits (s : string, minLen : int, maxLen : int) : int option =
    let
      val n = String.size s
      fun allDigits i =
        if i >= n then true
        else Char.isDigit (String.sub (s, i)) andalso allDigits (i + 1)
    in
      if n < minLen orelse n > maxLen orelse not (allDigits 0) then NONE
      else (Int.fromString s handle Overflow => NONE)
    end

  fun parseMillisPart (s : string) : int option =
    let
      val n = String.size s
    in
      if n <> 3 then NONE
      else parseExactDigits (s, 3, 3)
    end

  fun parseTimestamp (allowShortVtt : bool, raw : string) : real =
    let
      val s = trim raw
      val sepIdx =
        let
          val n = String.size s
          fun find i =
            if i >= n then NONE
            else
              let val c = String.sub (s, i)
              in if c = #"," orelse c = #"." then SOME (i, c) else find (i + 1) end
        in
          find 0
        end
    in
      case sepIdx of
        NONE => failDecode ("missing millisecond separator in timestamp: " ^ raw)
      | SOME (idx, sepChar) =>
          let
            val () =
              if allowShortVtt andalso sepChar <> #"." then
                failDecode ("WebVTT timestamp must use '.' millisecond separator: " ^ raw)
              else if not allowShortVtt andalso sepChar <> #"," andalso sepChar <> #"." then
                failDecode ("invalid SRT timestamp separator: " ^ raw)
              else ()
            val hmsStr = String.substring (s, 0, idx)
            val msStr = String.extract (s, idx + 1, NONE)
            val ms =
              case parseMillisPart msStr of
                SOME v => v
              | NONE => failDecode ("invalid millisecond field in timestamp: " ^ raw)
            val parts = String.fields (fn c => c = #":") hmsStr
          in
            case parts of
              [hhStr, mmStr, ssStr] =>
                (case (parseExactDigits (hhStr, 1, 6), parseExactDigits (mmStr, 2, 2), parseExactDigits (ssStr, 2, 2)) of
                  (SOME hh, SOME mm, SOME ss) =>
                    if mm >= 60 orelse ss >= 60 then
                      failDecode ("minutes/seconds out of range in timestamp: " ^ raw)
                    else
                      Real.fromInt hh * 3600.0 + Real.fromInt (mm * 60 + ss) + Real.fromInt ms / 1000.0
                | _ => failDecode ("invalid HH:MM:SS fields in timestamp: " ^ raw))
            | [mmStr, ssStr] =>
                if not allowShortVtt then
                  failDecode ("SRT timestamp requires HH:MM:SS,mmm: " ^ raw)
                else
                  (case (parseExactDigits (mmStr, 2, 2), parseExactDigits (ssStr, 2, 2)) of
                    (SOME mm, SOME ss) =>
                      if mm >= 60 orelse ss >= 60 then
                        failDecode ("minutes/seconds out of range in timestamp: " ^ raw)
                      else
                        Real.fromInt (mm * 60 + ss) + Real.fromInt ms / 1000.0
                  | _ => failDecode ("invalid MM:SS fields in timestamp: " ^ raw))
            | _ => failDecode ("invalid timestamp format: " ^ raw)
          end
    end

  fun pad2 (n : int) : string =
    if n < 10 then "0" ^ Int.toString n else Int.toString n

  fun pad3 (n : int) : string =
    if n < 10 then "00" ^ Int.toString n
    else if n < 100 then "0" ^ Int.toString n
    else Int.toString n

  fun formatTimestamp (sep : string, sec : real) : string =
    let
      val () = validateFiniteNonNeg ("timestamp", sec)
      val scaled = sec * 1000.0
      val () =
        if not (Real.isFinite scaled) then failDecode "timestamp overflow"
        else ()
      val totalMs = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST scaled)
      val ms = IntInf.toInt (IntInf.mod (totalMs, 1000))
      val totalSec = IntInf.div (totalMs, 1000)
      val ss = IntInf.toInt (IntInf.mod (totalSec, 60))
      val totalMin = IntInf.div (totalSec, 60)
      val mm = IntInf.toInt (IntInf.mod (totalMin, 60))
      val hhInf = IntInf.div (totalMin, 60)
      val hhStr =
        if IntInf.< (hhInf, IntInf.fromInt 10) then "0" ^ IntInf.toString hhInf
        else IntInf.toString hhInf
    in
      hhStr ^ ":" ^ pad2 mm ^ ":" ^ pad2 ss ^ sep ^ pad3 ms
    end

  fun findArrow (line : string) : (string * string) option =
    let
      val n = String.size line
      fun search i =
        if i + 3 > n then NONE
        else if String.substring (line, i, 3) = "-->" then
          SOME (String.substring (line, 0, i), String.extract (line, i + 3, NONE))
        else search (i + 1)
    in
      search 0
    end

  fun readBoundedText (lim : SpeechLimits.t, label : string, path : string) : string =
    let
      val () = SpeechLimits.validate lim
    in
      FileIo.readTextBounded (#maxModelBytes lim, path)
      handle FileIo.FileTooLarge _ =>
               SpeechError.fail (SpeechError.LimitExceeded, label ^ " file exceeds maxModelBytes: " ^ path)
           | IO.Io {name, ...} =>
               failDecode ("failed to read " ^ label ^ " file: " ^ name)
    end

  (* ---- SubRip (.srt) Codec ---- *)

  fun groupBlocks (lines : string list) : string list list =
    let
      fun loop ([], cur, acc) =
            let val acc' = if null cur then acc else List.rev cur :: acc
            in List.rev acc' end
        | loop (ln :: rest, cur, acc) =
            if trim ln = "" then
              if null cur then loop (rest, [], acc)
              else loop (rest, [], List.rev cur :: acc)
            else
              loop (rest, ln :: cur, acc)
    in
      loop (lines, [], [])
    end

  fun fromSrtStringWithLimits (lim : SpeechLimits.t) (raw : string) : t =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCapInf ("srtBytes", #maxModelBytes lim, IntInf.fromInt (String.size raw))
      val blocks = groupBlocks (splitLines raw)
      val () = SpeechLimits.checkCap ("srtSegments", #maxDecodeTokens lim, List.length blocks)

      fun parseBlock (blk : string list, idx : int) : segment =
        let
          val (timingLine, textLines) =
            case blk of
              [] => failDecode "empty SRT block"
            | [ln] =>
                if Option.isSome (findArrow ln) then (ln, [])
                else failDecode ("SRT cue missing timing line: " ^ ln)
            | l1 :: l2 :: rest =>
                if Option.isSome (findArrow l1) then (l1, l2 :: rest)
                else
                  case parseExactDigits (trim l1, 1, 12) of
                    SOME _ =>
                      if Option.isSome (findArrow l2) then (l2, rest)
                      else failDecode ("SRT cue missing timing line after index: " ^ l2)
                  | NONE => failDecode ("invalid SRT cue index: " ^ l1)
          val (lhs, rhsRaw) =
            case findArrow timingLine of
              SOME pair => pair
            | NONE => failDecode ("invalid SRT timing line: " ^ timingLine)
          val rhsParts = String.tokens isSpaceChar rhsRaw
          val rhs =
            case rhsParts of
              t :: _ => t
            | [] => failDecode ("missing end timestamp in SRT timing line: " ^ timingLine)
          val startSec = parseTimestamp (false, lhs)
          val endSec = parseTimestamp (false, rhs)
          val () =
            if endSec < startSec then
              failDecode ("SRT cue end timestamp precedes start timestamp: " ^ timingLine)
            else ()
          val cueText = String.concatWith "\n" textLines
        in
          {
            id = idx,
            startSec = startSec,
            endSec = endSec,
            text = cueText,
            speaker = NONE,
            confidence = NONE,
            words = []
          }
        end

      val segs =
        let
          fun mapIdx (_, [], acc) = List.rev acc
            | mapIdx (i, b :: bs, acc) = mapIdx (i + 1, bs, parseBlock (b, i) :: acc)
        in
          mapIdx (0, blocks, [])
        end
    in
      fromSegments {language = NONE, segments = segs}
    end

  fun fromSrtString s = fromSrtStringWithLimits SpeechLimits.default s

  fun fromSrtFile path =
    fromSrtString (readBoundedText (SpeechLimits.default, "SRT", path))

  fun sanitizeCueText (txt : string) : string =
    let
      val lines = String.fields (fn c => c = #"\n") (normalizeNewlines txt)
      val nonBlank = List.filter (fn ln => trim ln <> "") lines
    in
      String.concatWith "\n" nonBlank
    end

  fun toSrtString (tr : t) : string =
    let
      fun renderSeg (idx : int, s : segment) : string =
        Int.toString (idx + 1) ^ "\n"
        ^ formatTimestamp (",", #startSec s) ^ " --> " ^ formatTimestamp (",", #endSec s) ^ "\n"
        ^ sanitizeCueText (#text s) ^ "\n"
      fun loop (_, [], acc) = String.concatWith "\n" (List.rev acc)
        | loop (i, s :: rest, acc) = loop (i + 1, rest, renderSeg (i, s) :: acc)
    in
      loop (0, #segments tr, [])
    end

  (* ---- WebVTT (.vtt) Codec ---- *)

  fun lowerAscii (s : string) : string = String.map Char.toLower s

  fun isHeaderLine (ln : string) : bool =
    let val t = trim ln
    in
      t = "WEBVTT"
      orelse String.isPrefix "WEBVTT " t
      orelse String.isPrefix "WEBVTT\t" t
    end

  fun isNoteOrMetaBlock (firstLine : string) : bool =
    let val t = trim firstLine
    in
      t = "NOTE" orelse String.isPrefix "NOTE " t orelse String.isPrefix "NOTE\t" t
      orelse t = "STYLE" orelse String.isPrefix "STYLE " t orelse String.isPrefix "STYLE\t" t
      orelse t = "REGION" orelse String.isPrefix "REGION " t orelse String.isPrefix "REGION\t" t
    end

  fun stripVttCloseTag (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then ()
        else if i + 4 <= n andalso String.substring (s, i, 4) = "</v>" then
          loop (i + 4)
        else (
          CharBuf.pushChar (buf, String.sub (s, i));
          loop (i + 1)
        )
    in
      loop 0;
      CharBuf.toString buf
    end

  fun extractVttVoice (payload : string) : string option * string =
    let
      val trimmed = trim payload
      val n = String.size trimmed
    in
      if n >= 3 andalso (String.isPrefix "<v " trimmed orelse String.isPrefix "<v." trimmed) then
        let
          fun findGt i =
            if i >= n then NONE
            else if String.sub (trimmed, i) = #">" then SOME i
            else findGt (i + 1)
        in
          case findGt 2 of
            NONE => (NONE, payload)
          | SOME gtIdx =>
              let
                val tagInner = String.substring (trimmed, 2, gtIdx - 2)
                (* Skip optional ".class1.class2" before first whitespace *)
                val spkOpt =
                  let
                    val tn = String.size tagInner
                    fun findSp i =
                      if i >= tn then NONE
                      else if isSpaceChar (String.sub (tagInner, i)) then SOME i
                      else findSp (i + 1)
                  in
                    case findSp 0 of
                      NONE =>
                        if String.isPrefix "." tagInner then NONE
                        else let val s = trim tagInner in if s = "" then NONE else SOME s end
                    | SOME sp =>
                        let val s = trim (String.extract (tagInner, sp + 1, NONE))
                        in if s = "" then NONE else SOME s end
                  end
                val after = String.extract (trimmed, gtIdx + 1, NONE)
                val cleaned = stripVttCloseTag after
              in
                (spkOpt, cleaned)
              end
        end
      else
        (NONE, payload)
    end

  fun fromVttStringWithLimits (lim : SpeechLimits.t) (raw : string) : t =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCapInf ("vttBytes", #maxModelBytes lim, IntInf.fromInt (String.size raw))
      val lines = splitLines raw
      val (headerBlk, bodyLines) =
        let
          fun splitHdr ([], cur) = (List.rev cur, [])
            | splitHdr (ln :: rest, cur) =
                if trim ln = "" then (List.rev cur, rest)
                else splitHdr (rest, ln :: cur)
        in
          splitHdr (lines, [])
        end
      val langOpt =
        case headerBlk of
          [] => failDecode "empty WebVTT input (missing WEBVTT header)"
        | h0 :: meta =>
            if not (isHeaderLine h0) then
              failDecode ("WebVTT must begin with WEBVTT header, got: " ^ h0)
            else
              let
                fun findLang [] = NONE
                  | findLang (m :: ms) =
                      let
                        val lm = lowerAscii (trim m)
                      in
                        if String.isPrefix "language:" lm then
                          let val v = trim (String.extract (trim m, 9, NONE))
                          in if v = "" then findLang ms else SOME v end
                        else findLang ms
                      end
              in
                findLang meta
              end

      val blocks = groupBlocks bodyLines
      val cueBlocks = List.filter (fn blk =>
        case blk of
          [] => false
        | l0 :: _ => not (isNoteOrMetaBlock l0)) blocks
      val () = SpeechLimits.checkCap ("vttSegments", #maxDecodeTokens lim, List.length cueBlocks)

      fun parseCue (blk : string list, idx : int) : segment =
        let
          val (timingLine, textLines) =
            case blk of
              [] => failDecode "empty WebVTT cue"
            | [ln] =>
                if Option.isSome (findArrow ln) then (ln, [])
                else failDecode ("WebVTT cue missing timing line: " ^ ln)
            | l1 :: l2 :: rest =>
                if Option.isSome (findArrow l1) then (l1, l2 :: rest)
                else if Option.isSome (findArrow l2) then (l2, rest)
                else failDecode ("WebVTT cue missing '-->' timing line: " ^ l1)
          val (lhs, rhsRaw) =
            case findArrow timingLine of
              SOME pair => pair
            | NONE => failDecode ("invalid WebVTT timing line: " ^ timingLine)
          val rhsParts = String.tokens isSpaceChar rhsRaw
          val rhs =
            case rhsParts of
              t :: _ => t
            | [] => failDecode ("missing end timestamp in WebVTT timing line: " ^ timingLine)
          val startSec = parseTimestamp (true, lhs)
          val endSec = parseTimestamp (true, rhs)
          val () =
            if endSec < startSec then
              failDecode ("WebVTT cue end timestamp precedes start timestamp: " ^ timingLine)
            else ()
          val rawText = String.concatWith "\n" textLines
          val (spkOpt, cleanText) = extractVttVoice rawText
        in
          {
            id = idx,
            startSec = startSec,
            endSec = endSec,
            text = cleanText,
            speaker = spkOpt,
            confidence = NONE,
            words = []
          }
        end

      val segs =
        let
          fun mapIdx (_, [], acc) = List.rev acc
            | mapIdx (i, b :: bs, acc) = mapIdx (i + 1, bs, parseCue (b, i) :: acc)
        in
          mapIdx (0, cueBlocks, [])
        end
    in
      fromSegments {language = langOpt, segments = segs}
    end

  fun fromVttString s = fromVttStringWithLimits SpeechLimits.default s

  fun fromVttFile path =
    fromVttString (readBoundedText (SpeechLimits.default, "WebVTT", path))

  fun sanitizeInline (bad : char -> bool, s : string) : string =
    String.translate (fn c => if bad c then " " else String.str c) s

  fun toVttString (tr : t) : string =
    let
      val hdr =
        case #language tr of
          NONE => "WEBVTT\n"
        | SOME lang =>
            "WEBVTT\nLanguage: " ^ trim (sanitizeInline (fn c => c = #"\n" orelse c = #"\r", lang)) ^ "\n"
      fun renderSeg (s : segment) : string =
        let
          val txt = sanitizeCueText (#text s)
          val body =
            case #speaker s of
              NONE => txt
            | SOME spk =>
                let val spkSafe = trim (sanitizeInline (fn c => c = #"\n" orelse c = #"\r" orelse c = #">", spk))
                in if spkSafe = "" then txt else "<v " ^ spkSafe ^ ">" ^ txt ^ "</v>" end
        in
          formatTimestamp (".", #startSec s) ^ " --> " ^ formatTimestamp (".", #endSec s) ^ "\n"
          ^ body ^ "\n"
        end
      val cues = List.map renderSeg (#segments tr)
    in
      if null cues then hdr
      else hdr ^ "\n" ^ String.concatWith "\n" cues
    end

  (* ---- Self-Contained Bounded RFC 8259 JSON Codec ---- *)

  datatype json =
      JNull
    | JBool of bool
    | JNum of real
    | JStr of string
    | JArr of json list
    | JObj of (string * json) list

  fun hexVal (c : char) : int option =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (10 + Char.ord c - Char.ord #"a")
    else if c >= #"A" andalso c <= #"F" then SOME (10 + Char.ord c - Char.ord #"A")
    else NONE

  fun parseJsonWithLimits (lim : SpeechLimits.t) (s : string) : json =
    let
      val n = String.size s
      val maxDepth = #maxSsmlDepth lim

      fun skipWs i =
        if i < n andalso isSpaceChar (String.sub (s, i)) then skipWs (i + 1) else i

      fun parseHex4 i =
        if i + 4 > n then failDecode "truncated \\uXXXX escape in JSON"
        else
          case (hexVal (String.sub (s, i)), hexVal (String.sub (s, i + 1)),
                hexVal (String.sub (s, i + 2)), hexVal (String.sub (s, i + 3))) of
            (SOME a, SOME b, SOME c, SOME d) => ((a * 16 + b) * 16 + c) * 16 + d
          | _ => failDecode "invalid hex digit in JSON \\uXXXX escape"

      fun parseStr i =
        let
          val buf = CharBuf.new 32
          fun loop j =
            if j >= n then failDecode "unterminated JSON string"
            else
              let val c = String.sub (s, j)
              in
                if c = #"\"" then (CharBuf.toString buf, j + 1)
                else if Char.ord c < 32 then failDecode "unescaped control char in JSON string"
                else if c = #"\\" then
                  if j + 1 >= n then failDecode "truncated JSON escape"
                  else
                    case String.sub (s, j + 1) of
                      #"\"" => (CharBuf.pushChar (buf, #"\""); loop (j + 2))
                    | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (j + 2))
                    | #"/"  => (CharBuf.pushChar (buf, #"/"); loop (j + 2))
                    | #"b"  => (CharBuf.pushChar (buf, #"\b"); loop (j + 2))
                    | #"f"  => (CharBuf.pushChar (buf, #"\f"); loop (j + 2))
                    | #"n"  => (CharBuf.pushChar (buf, #"\n"); loop (j + 2))
                    | #"r"  => (CharBuf.pushChar (buf, #"\r"); loop (j + 2))
                    | #"t"  => (CharBuf.pushChar (buf, #"\t"); loop (j + 2))
                    | #"u"  =>
                        let val u1 = parseHex4 (j + 2)
                        in
                          if u1 >= 0xD800 andalso u1 <= 0xDBFF then
                            if j + 12 <= n andalso String.sub (s, j + 6) = #"\\" andalso String.sub (s, j + 7) = #"u" then
                              let val u2 = parseHex4 (j + 8)
                              in
                                if u2 >= 0xDC00 andalso u2 <= 0xDFFF then
                                  let
                                    val cp = 0x10000 + (u1 - 0xD800) * 1024 + (u2 - 0xDC00)
                                  in
                                    CharBuf.pushString (buf, Utf8.encode cp);
                                    loop (j + 12)
                                  end
                                else failDecode "invalid low surrogate in JSON string"
                              end
                            else failDecode "unpaired high surrogate in JSON string"
                          else if u1 >= 0xDC00 andalso u1 <= 0xDFFF then
                            failDecode "unexpected low surrogate in JSON string"
                          else (
                            CharBuf.pushString (buf, Utf8.encode u1);
                            loop (j + 6)
                          )
                        end
                    | other => failDecode ("invalid JSON escape \\" ^ String.str other)
                else (
                  CharBuf.pushChar (buf, c);
                  loop (j + 1)
                )
              end
        in
          loop (i + 1)
        end

      fun parseNum i =
        let
          fun scanDigits j =
            if j < n andalso Char.isDigit (String.sub (s, j)) then scanDigits (j + 1) else j
          val i1 = if i < n andalso String.sub (s, i) = #"-" then i + 1 else i
          val i2 =
            if i1 >= n then failDecode "invalid JSON number"
            else if String.sub (s, i1) = #"0" then
              if i1 + 1 < n andalso Char.isDigit (String.sub (s, i1 + 1)) then
                failDecode "leading zero in JSON number"
              else i1 + 1
            else if Char.isDigit (String.sub (s, i1)) then scanDigits (i1 + 1)
            else failDecode "invalid JSON number"
          val i3 =
            if i2 < n andalso String.sub (s, i2) = #"." then
              let val j = scanDigits (i2 + 1)
              in
                if j = i2 + 1 then failDecode "missing fractional digits in JSON number"
                else j
              end
            else i2
          val i4 =
            if i3 < n andalso (String.sub (s, i3) = #"e" orelse String.sub (s, i3) = #"E") then
              let
                val j0 =
                  if i3 + 1 < n andalso (String.sub (s, i3 + 1) = #"+" orelse String.sub (s, i3 + 1) = #"-")
                  then i3 + 2
                  else i3 + 1
                val j1 = scanDigits j0
              in
                if j1 = j0 then failDecode "missing exponent digits in JSON number"
                else j1
              end
            else i3
          val tok = String.substring (s, i, i4 - i)
          val normTok =
            String.translate (fn #"-" => "~" | c => String.str c) tok
        in
          case Real.fromString normTok of
            SOME v =>
              if Real.isFinite v then (JNum v, i4)
              else failDecode ("non-finite JSON number: " ^ tok)
          | NONE => failDecode ("invalid JSON number: " ^ tok)
        end

      fun parseVal (depth : int, i0 : int) : json * int =
        let
          val () = SpeechLimits.checkCap ("jsonDepth", maxDepth, depth)
          val i = skipWs i0
        in
          if i >= n then failDecode "unexpected end of JSON input"
          else
            case String.sub (s, i) of
              #"\"" => let val (str, j) = parseStr i in (JStr str, j) end
            | #"{" => parseObj (depth + 1, i + 1)
            | #"[" => parseArr (depth + 1, i + 1)
            | #"t" =>
                if i + 4 <= n andalso String.substring (s, i, 4) = "true" then (JBool true, i + 4)
                else failDecode "invalid JSON literal starting with 't'"
            | #"f" =>
                if i + 5 <= n andalso String.substring (s, i, 5) = "false" then (JBool false, i + 5)
                else failDecode "invalid JSON literal starting with 'f'"
            | #"n" =>
                if i + 4 <= n andalso String.substring (s, i, 4) = "null" then (JNull, i + 4)
                else failDecode "invalid JSON literal starting with 'n'"
            | c =>
                if c = #"-" orelse Char.isDigit c then parseNum i
                else failDecode ("unexpected JSON character: " ^ String.str c)
        end

      and parseArr (depth : int, i0 : int) : json * int =
        let
          val i1 = skipWs i0
        in
          if i1 < n andalso String.sub (s, i1) = #"]" then (JArr [], i1 + 1)
          else
            let
              fun loop (pos, acc) =
                let
                  val (v, pos1) = parseVal (depth, pos)
                  val pos2 = skipWs pos1
                in
                  if pos2 >= n then failDecode "unterminated JSON array"
                  else
                    case String.sub (s, pos2) of
                      #"," => loop (pos2 + 1, v :: acc)
                    | #"]" => (JArr (List.rev (v :: acc)), pos2 + 1)
                    | _ => failDecode "expected ',' or ']' in JSON array"
                end
            in
              loop (i1, [])
            end
        end

      and parseObj (depth : int, i0 : int) : json * int =
        let
          val i1 = skipWs i0
        in
          if i1 < n andalso String.sub (s, i1) = #"}" then (JObj [], i1 + 1)
          else
            let
              fun loop (pos, acc) =
                let
                  val p0 = skipWs pos
                  val () =
                    if p0 >= n orelse String.sub (s, p0) <> #"\"" then
                      failDecode "expected string key in JSON object"
                    else ()
                  val (k, p1) = parseStr p0
                  val p2 = skipWs p1
                  val () =
                    if p2 >= n orelse String.sub (s, p2) <> #":" then
                      failDecode "expected ':' after key in JSON object"
                    else ()
                  val (v, p3) = parseVal (depth, p2 + 1)
                  val p4 = skipWs p3
                in
                  if p4 >= n then failDecode "unterminated JSON object"
                  else
                    case String.sub (s, p4) of
                      #"," => loop (p4 + 1, (k, v) :: acc)
                    | #"}" => (JObj (List.rev ((k, v) :: acc)), p4 + 1)
                    | _ => failDecode "expected ',' or '}' in JSON object"
                end
            in
              loop (i1, [])
            end
        end

      val (root, endPos) = parseVal (1, 0)
      val tailPos = skipWs endPos
    in
      if tailPos <> n then failDecode "trailing characters after JSON value"
      else root
    end

  fun escapeJsonStr (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 8)
      val hexDigits = "0123456789abcdef"
      fun hexDigit d = String.sub (hexDigits, d)
      fun loop i =
        if i >= n then ()
        else
          let
            val c = String.sub (s, i)
            val code = Char.ord c
          in
            case c of
              #"\"" => CharBuf.pushString (buf, "\\\"")
            | #"\\" => CharBuf.pushString (buf, "\\\\")
            | #"\b" => CharBuf.pushString (buf, "\\b")
            | #"\f" => CharBuf.pushString (buf, "\\f")
            | #"\n" => CharBuf.pushString (buf, "\\n")
            | #"\r" => CharBuf.pushString (buf, "\\r")
            | #"\t" => CharBuf.pushString (buf, "\\t")
            | _ =>
                if code < 32 then (
                  CharBuf.pushString (buf, "\\u00");
                  CharBuf.pushChar (buf, hexDigit (code div 16));
                  CharBuf.pushChar (buf, hexDigit (code mod 16))
                ) else
                  CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in
      CharBuf.pushChar (buf, #"\"");
      loop 0;
      CharBuf.pushChar (buf, #"\"");
      CharBuf.toString buf
    end

  fun objField (fields : (string * json) list, key : string) : json option =
    case fields of
      [] => NONE
    | (k, v) :: rest => if k = key then SOME v else objField (rest, key)

  fun reqNum (fields : (string * json) list, key : string) : real =
    case objField (fields, key) of
      SOME (JNum v) => v
    | _ => failDecode ("missing or non-numeric JSON field: " ^ key)

  fun reqStr (fields : (string * json) list, key : string) : string =
    case objField (fields, key) of
      SOME (JStr v) => v
    | _ => failDecode ("missing or non-string JSON field: " ^ key)

  fun optStr (fields : (string * json) list, key : string) : string option =
    case objField (fields, key) of
      NONE => NONE
    | SOME JNull => NONE
    | SOME (JStr v) => SOME v
    | SOME _ => failDecode ("expected string or null for JSON field: " ^ key)

  fun optNum (fields : (string * json) list, key : string) : real option =
    case objField (fields, key) of
      NONE => NONE
    | SOME JNull => NONE
    | SOME (JNum v) => SOME v
    | SOME _ => failDecode ("expected number or null for JSON field: " ^ key)

  fun parseWordJson (j : json) : word_timing =
    case j of
      JObj fs =>
        {
          word = reqStr (fs, "word"),
          startSec = reqNum (fs, "start"),
          endSec = reqNum (fs, "end"),
          confidence = optNum (fs, "confidence")
        }
    | _ => failDecode "expected JSON object for word timing"

  fun parseSegJson (lim : SpeechLimits.t, idx : int, j : json) : segment =
    case j of
      JObj fs =>
        let
          val segId =
            case objField (fs, "id") of
              NONE => idx
            | SOME (JNum v) =>
                if not (Real.isFinite v) orelse v < 0.0 orelse Real.abs (v - Real.realRound v) > 1.0e~9 then
                  failDecode "segment id in JSON must be a non-negative integer"
                else
                  (Real.round v handle Overflow => failDecode "segment id overflow in JSON")
            | SOME _ => failDecode "expected numeric segment id in JSON"
          val ws =
            case objField (fs, "words") of
              NONE => []
            | SOME JNull => []
            | SOME (JArr xs) =>
                (SpeechLimits.checkCap ("jsonWordCount", #maxDecodeTokens lim, List.length xs);
                 List.map parseWordJson xs)
            | SOME _ => failDecode "expected array for segment words in JSON"
        in
          {
            id = segId,
            startSec = reqNum (fs, "start"),
            endSec = reqNum (fs, "end"),
            text = reqStr (fs, "text"),
            speaker = optStr (fs, "speaker"),
            confidence = optNum (fs, "confidence"),
            words = ws
          }
        end
    | _ => failDecode "expected JSON object for segment"

  fun fromJsonStringWithLimits (lim : SpeechLimits.t) (raw : string) : t =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCapInf ("jsonBytes", #maxModelBytes lim, IntInf.fromInt (String.size raw))
      val root = parseJsonWithLimits lim raw
    in
      case root of
        JObj fs =>
          let
            val lang = optStr (fs, "language")
            val durOpt = optNum (fs, "duration")
            val segs =
              case objField (fs, "segments") of
                SOME (JArr xs) =>
                  let
                    val () = SpeechLimits.checkCap ("jsonSegments", #maxDecodeTokens lim, List.length xs)
                    fun mapSeg (_, [], acc) = List.rev acc
                      | mapSeg (i, x :: rest, acc) = mapSeg (i + 1, rest, parseSegJson (lim, i, x) :: acc)
                  in
                    mapSeg (0, xs, [])
                  end
              | NONE =>
                  (case optStr (fs, "text") of
                    SOME txt =>
                      if trim txt = "" then []
                      else [{
                        id = 0,
                        startSec = 0.0,
                        endSec = Option.getOpt (durOpt, 0.0),
                        text = txt,
                        speaker = NONE,
                        confidence = NONE,
                        words = []
                      }]
                  | NONE => failDecode "JSON transcript must contain 'segments' array")
              | SOME _ => failDecode "expected array for 'segments' in JSON transcript"
          in
            case durOpt of
              SOME d => fromSegmentsWithDuration {language = lang, durationSec = d, segments = segs}
            | NONE => fromSegments {language = lang, segments = segs}
          end
      | _ => failDecode "JSON transcript root must be an object"
    end

  fun fromJsonString s = fromJsonStringWithLimits SpeechLimits.default s

  fun fmtReal3 (x : real) : string =
    if not (Real.isFinite x) then "0.000"
    else if Real.== (x, 0.0) then "0.000"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun wordToJson (w : word_timing) : string =
    let
      val base =
        "{\"word\":" ^ escapeJsonStr (#word w)
        ^ ",\"start\":" ^ fmtReal3 (#startSec w)
        ^ ",\"end\":" ^ fmtReal3 (#endSec w)
    in
      case #confidence w of
        NONE => base ^ "}"
      | SOME c => base ^ ",\"confidence\":" ^ fmtReal3 c ^ "}"
    end

  fun segToJson (s : segment) : string =
    let
      val spkPart =
        case #speaker s of
          NONE => ""
        | SOME spk => ",\"speaker\":" ^ escapeJsonStr spk
      val confPart =
        case #confidence s of
          NONE => ""
        | SOME c => ",\"confidence\":" ^ fmtReal3 c
      val wordsPart =
        if null (#words s) then ""
        else ",\"words\":[" ^ String.concatWith "," (List.map wordToJson (#words s)) ^ "]"
    in
      "{\"id\":" ^ Int.toString (#id s)
      ^ ",\"start\":" ^ fmtReal3 (#startSec s)
      ^ ",\"end\":" ^ fmtReal3 (#endSec s)
      ^ ",\"text\":" ^ escapeJsonStr (#text s)
      ^ spkPart ^ confPart ^ wordsPart ^ "}"
    end

  fun toJsonString (tr : t) : string =
    let
      val langPart =
        case #language tr of
          NONE => ""
        | SOME l => ",\"language\":" ^ escapeJsonStr l
      val segsJson = String.concatWith "," (List.map segToJson (#segments tr))
    in
      "{\"text\":" ^ escapeJsonStr (fullText tr)
      ^ langPart
      ^ ",\"duration\":" ^ fmtReal3 (#durationSec tr)
      ^ ",\"segments\":[" ^ segsJson ^ "]}"
    end

  (* ---- Forced Alignment & Segment Manipulation ---- *)

  fun extractWords (text : string) : string list =
    let
      val wb = NlpSegment.wordBreakWords text
    in
      if Vector.length wb > 0 then
        List.tabulate (Vector.length wb, fn i => #form (Vector.sub (wb, i)))
      else
        String.tokens isSpaceChar text
    end

  fun alignSegmentWords (seg : segment) : word_timing list =
    let
      val () = validateSegment seg
    in
    if not (null (#words seg)) then #words seg
    else
      let
        val ws = extractWords (#text seg)
      in
        if null ws then []
        else
          let
            val weights = List.map (fn w => Int.max (1, Utf8.size w)) ws
            val totalW = Real.fromInt (List.foldl op + 0 weights)
            val s0 = #startSec seg
            val dur = #endSec seg - s0
            fun build ([], _, _, acc) = List.rev acc
              | build ([w], _, curT, acc) =
                  List.rev ({word = w, startSec = curT, endSec = #endSec seg, confidence = #confidence seg} :: acc)
              | build (w :: wr, wt :: wtr, curT, acc) =
                  let
                    val nextT = curT + dur * (Real.fromInt wt / totalW)
                  in
                    build (wr, wtr, nextT,
                           {word = w, startSec = curT, endSec = nextT, confidence = #confidence seg} :: acc)
                  end
              | build _ = []
          in
            build (ws, weights, s0, [])
          end
      end
    end

  fun alignWords (tr : t) : t =
    let
      val segs' = List.map (fn s =>
        {
          id = #id s,
          startSec = #startSec s,
          endSec = #endSec s,
          text = #text s,
          speaker = #speaker s,
          confidence = #confidence s,
          words = alignSegmentWords s
        }) (#segments tr)
    in
      {language = #language tr, durationSec = #durationSec tr, segments = segs'}
    end

  fun sliceTime ({startSec, endSec} : {startSec : real, endSec : real}) (tr : t) : t =
    let
      val () = validateFiniteNonNeg ("slice startSec", startSec)
      val () = validateFiniteNonNeg ("slice endSec", endSec)
      val () = if endSec < startSec then failDecode "sliceTime endSec < startSec" else ()

      fun clipWord (w : word_timing) : word_timing option =
        if #endSec w <= startSec orelse #startSec w >= endSec then NONE
        else SOME {
          word = #word w,
          startSec = Real.max (startSec, #startSec w),
          endSec = Real.min (endSec, #endSec w),
          confidence = #confidence w
        }

      fun clipSeg (s : segment) : segment option =
        if #endSec s <= startSec orelse #startSec s >= endSec then NONE
        else SOME {
          id = #id s,
          startSec = Real.max (startSec, #startSec s),
          endSec = Real.min (endSec, #endSec s),
          text = #text s,
          speaker = #speaker s,
          confidence = #confidence s,
          words = List.mapPartial clipWord (#words s)
        }
    in
      fromSegments {language = #language tr, segments = List.mapPartial clipSeg (#segments tr)}
    end

  fun shiftTime (deltaSec : real) (tr : t) : t =
    let
      val () =
        if not (Real.isFinite deltaSec) then failDecode "shiftTime deltaSec must be finite"
        else ()
      fun shiftWord (w : word_timing) : word_timing =
        let
          val s' = #startSec w + deltaSec
          val e' = #endSec w + deltaSec
          val () =
            if not (Real.isFinite s') orelse not (Real.isFinite e') orelse s' < 0.0 orelse e' < 0.0 then
              failDecode "shiftTime produced invalid word timestamp"
            else ()
        in
          {word = #word w, startSec = s', endSec = e', confidence = #confidence w}
        end
      fun shiftSeg (s : segment) : segment =
        let
          val s' = #startSec s + deltaSec
          val e' = #endSec s + deltaSec
          val () =
            if not (Real.isFinite s') orelse not (Real.isFinite e') orelse s' < 0.0 orelse e' < 0.0 then
              failDecode "shiftTime produced invalid segment timestamp"
            else ()
        in
          {
            id = #id s,
            startSec = s',
            endSec = e',
            text = #text s,
            speaker = #speaker s,
            confidence = #confidence s,
            words = List.map shiftWord (#words s)
          }
        end
      val segs' = List.map shiftSeg (#segments tr)
      val durRaw = #durationSec tr + deltaSec
      val () = if not (Real.isFinite durRaw) then failDecode "shiftTime produced non-finite duration" else ()
      val dur' = Real.max (0.0, durRaw)
    in
      {language = #language tr, durationSec = dur', segments = segs'}
    end

  fun mergeAdjacent ({maxGapSec, sameSpeakerOnly} : {maxGapSec : real, sameSpeakerOnly : bool}) (tr : t) : t =
    let
      val () = validateFiniteNonNeg ("maxGapSec", maxGapSec)
      fun canMerge (endA : real, spkA : string option, b : segment) : bool =
        #startSec b - endA <= maxGapSec + 1.0e~9
        andalso (not sameSpeakerOnly orelse spkA = #speaker b)
      fun startRun (s : segment) =
        let
          val t = trim (#text s)
          val textsRev = if t = "" then [] else [t]
          val (cSum, cCnt) =
            case #confidence s of
              SOME c => (c, 1)
            | NONE => (0.0, 0)
        in
          (#startSec s, #endSec s, #speaker s, cSum, cCnt, List.rev (#words s), textsRev)
        end
      fun step (next : segment, acc) =
        case acc of
          [] => [startRun next]
        | (s0, e0, spk0, cSum, cCnt, wordsRev, textsRev) :: rest =>
            if canMerge (e0, spk0, next) then
              let
                val t = trim (#text next)
                val textsRev' = if t = "" then textsRev else t :: textsRev
                val (cSum', cCnt') =
                  case #confidence next of
                    SOME c => (cSum + c, cCnt + 1)
                  | NONE => (cSum, cCnt)
              in
                (Real.min (s0, #startSec next),
                 Real.max (e0, #endSec next),
                 spk0,
                 cSum',
                 cCnt',
                 List.revAppend (#words next, wordsRev),
                 textsRev') :: rest
              end
            else
              startRun next :: acc
      val mergedRuns = List.rev (List.foldl step [] (#segments tr))
      fun finish (_, [], acc) = List.rev acc
        | finish (i, (s0, e0, spk, cSum, cCnt, wordsRev, textsRev) :: rest, acc) =
            let
              val seg : segment = {
                id = i,
                startSec = s0,
                endSec = e0,
                text = String.concatWith " " (List.rev textsRev),
                speaker = spk,
                confidence = if cCnt > 0 then SOME (cSum / Real.fromInt cCnt) else NONE,
                words = List.rev wordsRev
              }
            in
              finish (i + 1, rest, seg :: acc)
            end
      val segs' = finish (0, mergedRuns, [])
    in
      fromSegmentsWithDuration {
        language = #language tr,
        durationSec = #durationSec tr,
        segments = segs'
      }
    end

  (* ---- WER / CER Evaluation ---- *)

  fun evaluateWerText ({reference, hypothesis} : {reference : string, hypothesis : t}) : NlpEval.error_rate_result =
    NlpEval.wer {
      ref = extractWords reference,
      hyp = extractWords (fullText hypothesis)
    }

  fun evaluateWer ({reference, hypothesis} : {reference : t, hypothesis : t}) : NlpEval.error_rate_result =
    evaluateWerText {reference = fullText reference, hypothesis = hypothesis}

  fun evaluateCerText ({reference, hypothesis} : {reference : string, hypothesis : t}) : NlpEval.error_rate_result =
    NlpEval.cer {
      ref = reference,
      hyp = fullText hypothesis
    }

  fun evaluateCer ({reference, hypothesis} : {reference : t, hypothesis : t}) : NlpEval.error_rate_result =
    evaluateCerText {reference = fullText reference, hypothesis = hypothesis}
end
