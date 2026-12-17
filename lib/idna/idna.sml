(* UTS #46 Revision 36 (Unicode 18.0.0), RFC 5890-5894 IDNA2008, and WHATWG
   URL Standard section 3.3 implementation (docs/plans/lib/idna.md, M4-M5). *)

(* Implements: IDNA *)
structure Idna :> IDNA =
struct
  val version = IdnaTable.version

  datatype standard =
      Uts46
    | Idna2008
    | Idna2008WithUts46Mapping

  type config = {
    standard : standard,
    useStd3AsciiRules : bool,
    checkHyphens : bool,
    checkBidi : bool,
    checkJoiners : bool,
    checkContextO : bool,
    verifyDnsLength : bool,
    transitional : bool,
    ignoreInvalidPunycode : bool,
    allowTrailingDot : bool,
    maxInputBytes : int
  }

  datatype error_code =
      InvalidUtf8
    | InputTooLong
    | EmptyDomain
    | DomainTooLong
    | EmptyLabel
    | LabelTooLong
    | NotNfc
    | HyphenIn3And4
    | LeadingHyphen
    | TrailingHyphen
    | AcePrefixDisallowed
    | LabelContainsDot
    | LeadingCombiningMark
    | DisallowedCodePoint
    | DisallowedAsciiStd3
    | PunycodeInvalid
    | PunycodeEmptyOrAscii
    | PunycodeEncodeError
    | BidiFirstChar
    | BidiRtlChar
    | BidiRtlEnd
    | BidiMixedDigits
    | BidiLtrChar
    | BidiLtrEnd
    | ContextJInvalidZwnj
    | ContextJInvalidZwj
    | ContextOInvalid
    | UnassignedCodePoint
    | RoundTripMismatch

  type error = {
    code : error_code,
    labelIndex : int,
    codePoint : int option,
    message : string
  }

  exception InvalidDomain of error list

  datatype label_kind =
      AsciiLdh
    | ALabel
    | ULabel
    | NonLdhAscii
    | InvalidLabel

  val default : config = {
    standard = Uts46,
    useStd3AsciiRules = true,
    checkHyphens = true,
    checkBidi = true,
    checkJoiners = true,
    checkContextO = false,
    verifyDnsLength = true,
    transitional = false,
    ignoreInvalidPunycode = false,
    allowTrailingDot = false,
    maxInputBytes = 4096
  }

  val uts46 = default

  val uts46Relaxed : config = {
    standard = Uts46,
    useStd3AsciiRules = false,
    checkHyphens = false,
    checkBidi = true,
    checkJoiners = true,
    checkContextO = false,
    verifyDnsLength = false,
    transitional = false,
    ignoreInvalidPunycode = false,
    allowTrailingDot = true,
    maxInputBytes = 4096
  }

  val uts46Transitional : config = {
    standard = Uts46,
    useStd3AsciiRules = true,
    checkHyphens = true,
    checkBidi = true,
    checkJoiners = true,
    checkContextO = false,
    verifyDnsLength = true,
    transitional = true,
    ignoreInvalidPunycode = false,
    allowTrailingDot = false,
    maxInputBytes = 4096
  }

  val idna2008Lookup : config = {
    standard = Idna2008,
    useStd3AsciiRules = true,
    checkHyphens = true,
    checkBidi = true,
    checkJoiners = true,
    checkContextO = false,
    verifyDnsLength = true,
    transitional = false,
    ignoreInvalidPunycode = false,
    allowTrailingDot = false,
    maxInputBytes = 4096
  }

  val idna2008Register : config = {
    standard = Idna2008,
    useStd3AsciiRules = true,
    checkHyphens = true,
    checkBidi = true,
    checkJoiners = true,
    checkContextO = true,
    verifyDnsLength = true,
    transitional = false,
    ignoreInvalidPunycode = false,
    allowTrailingDot = false,
    maxInputBytes = 4096
  }

  val dns : config = {
    standard = Uts46,
    useStd3AsciiRules = false,
    checkHyphens = true,
    checkBidi = true,
    checkJoiners = true,
    checkContextO = false,
    verifyDnsLength = true,
    transitional = false,
    ignoreInvalidPunycode = false,
    allowTrailingDot = true,
    maxInputBytes = 4096
  }

  fun withStandard v (c : config) : config =
    {standard = v, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withUseStd3AsciiRules v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = v, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withCheckHyphens v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = v,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withCheckBidi v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = v, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withCheckJoiners v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = v, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withCheckContextO v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = v,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withVerifyDnsLength v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = v, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withTransitional v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = v,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withIgnoreInvalidPunycode v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = v, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = #maxInputBytes c}

  fun withAllowTrailingDot v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = v,
     maxInputBytes = #maxInputBytes c}

  fun withMaxInputBytes v (c : config) : config =
    {standard = #standard c, useStd3AsciiRules = #useStd3AsciiRules c, checkHyphens = #checkHyphens c,
     checkBidi = #checkBidi c, checkJoiners = #checkJoiners c, checkContextO = #checkContextO c,
     verifyDnsLength = #verifyDnsLength c, transitional = #transitional c,
     ignoreInvalidPunycode = #ignoreInvalidPunycode c, allowTrailingDot = #allowTrailingDot c,
     maxInputBytes = v}

  fun errorCodeTag code =
    case code of
      InvalidUtf8 => "UTF8"
    | InputTooLong => "LIMIT"
    | EmptyDomain => "A4_1"
    | DomainTooLong => "A4_1"
    | EmptyLabel => "A4_2"
    | LabelTooLong => "A4_2"
    | NotNfc => "V1"
    | HyphenIn3And4 => "V2"
    | LeadingHyphen => "V3"
    | TrailingHyphen => "V3"
    | AcePrefixDisallowed => "V4"
    | LabelContainsDot => "V5"
    | LeadingCombiningMark => "V6"
    | DisallowedCodePoint => "V7"
    | DisallowedAsciiStd3 => "U1"
    | PunycodeInvalid => "P4"
    | PunycodeEmptyOrAscii => "P4"
    | PunycodeEncodeError => "A3"
    | BidiFirstChar => "B1"
    | BidiRtlChar => "B2"
    | BidiRtlEnd => "B3"
    | BidiMixedDigits => "B4"
    | BidiLtrChar => "B5"
    | BidiLtrEnd => "B6"
    | ContextJInvalidZwnj => "C1"
    | ContextJInvalidZwj => "C2"
    | ContextOInvalid => "CO"
    | UnassignedCodePoint => "UNASSIGNED"
    | RoundTripMismatch => "RT"

  fun hexCp cp =
    let
      val h = Int.fmt StringCvt.HEX cp
      val pad = if size h < 4 then CharVector.tabulate (4 - size h, fn _ => #"0") ^ h else h
    in
      "U+" ^ pad
    end

  fun formatError (e : error) : string =
    let
      val loc =
        if #labelIndex e < 0 then "domain"
        else "label " ^ Int.toString (#labelIndex e)
      val cpStr =
        case #codePoint e of
          NONE => ""
        | SOME cp => " (" ^ hexCp cp ^ ")"
    in
      "[" ^ errorCodeTag (#code e) ^ "] " ^ loc ^ cpStr ^ ": " ^ #message e
    end

  fun mkErr (code, idx, cpOpt, msg) : error =
    {code = code, labelIndex = idx, codePoint = cpOpt, message = msg}

  fun isLowerLdhByte (b : int) : bool =
    b = 0x2D orelse (b >= 0x30 andalso b <= 0x39) orelse (b >= 0x61 andalso b <= 0x7A)

  (* Zero-table-load fast path for clean lowercase ASCII LDH domains. *)
  fun isFastAsciiLdh (cfg : config) (s : string) : bool =
    let
      val n = String.size s
      val maxBytes = #maxInputBytes cfg
    in
      if n = 0 orelse (maxBytes > 0 andalso n > maxBytes) then false
      else
        let
          val hasTrailingDot = String.sub (s, n - 1) = #"."
          val effLen = if hasTrailingDot then n - 1 else n
        in
          if effLen = 0 orelse effLen > 253 then false
          else if hasTrailingDot andalso #verifyDnsLength cfg andalso not (#allowTrailingDot cfg) then false
          else
            let
              fun checkLabel (start : int, stop : int) : bool =
                let val len = stop - start
                in
                  if len = 0 orelse len > 63 then false
                  else if String.sub (s, start) = #"-" orelse String.sub (s, stop - 1) = #"-" then false
                  else if len >= 4 andalso String.sub (s, start + 2) = #"-" andalso String.sub (s, start + 3) = #"-" then false
                  else true
                end

              fun scan (i : int, lblStart : int) : bool =
                if i >= effLen then checkLabel (lblStart, effLen)
                else
                  let val c = String.sub (s, i)
                  in
                    if c = #"." then
                      checkLabel (lblStart, i) andalso scan (i + 1, i + 1)
                    else if isLowerLdhByte (Char.ord c) then
                      scan (i + 1, lblStart)
                    else
                      false
                  end
            in
              scan (0, 0)
            end
        end
    end

  fun startsWithXnDashDash (cps : int list) : bool =
    case cps of
      0x78 :: 0x6E :: 0x2D :: 0x2D :: _ => true
    | _ => false

  fun startsWithXnDashDashCI (cps : int list) : bool =
    case cps of
      c0 :: c1 :: 0x2D :: 0x2D :: _ =>
        (c0 = 0x78 orelse c0 = 0x58) andalso (c1 = 0x6E orelse c1 = 0x4E)
    | _ => false

  fun splitOnDot (cps : int list) : int list list =
    let
      fun go ([], cur, acc) = List.rev (List.rev cur :: acc)
        | go (0x2E :: rest, cur, acc) = go (rest, [], List.rev cur :: acc)
        | go (c :: rest, cur, acc) = go (rest, c :: cur, acc)
    in
      go (cps, [], [])
    end

  fun codesToAsciiString (cps : int list) : string =
    String.implode (List.map Char.chr cps)

  fun hasNonAscii (cps : int list) : bool =
    List.exists (fn c => c > 0x7F) cps

  (* ---- RFC 5892 Appendix A.1-A.2 CONTEXTJ ---- *)

  fun checkContextJAt (labelIndex : int) (cps : int list) : error list =
    if not (List.exists (fn c => c = 0x200C orelse c = 0x200D) cps) then []
    else
      let
        val v = Vector.fromList cps
        val m = Vector.length v

        fun hasJoinBefore j =
          if j < 0 then false
          else
            case IdnaTable.joiningType (Vector.sub (v, j)) of
              IdnaTable.JoinT => hasJoinBefore (j - 1)
            | IdnaTable.JoinL => true
            | IdnaTable.JoinD => true
            | _ => false

        fun hasJoinAfter j =
          if j >= m then false
          else
            case IdnaTable.joiningType (Vector.sub (v, j)) of
              IdnaTable.JoinT => hasJoinAfter (j + 1)
            | IdnaTable.JoinR => true
            | IdnaTable.JoinD => true
            | _ => false

        fun loop (j, acc) =
          if j >= m then List.rev acc
          else
            let val c = Vector.sub (v, j)
            in
              if c = 0x200C then
                let
                  val viramaOk = j > 0 andalso Normalize.combiningClass (Vector.sub (v, j - 1)) = 9
                  val joinOk = viramaOk orelse (hasJoinBefore (j - 1) andalso hasJoinAfter (j + 1))
                in
                  if joinOk then loop (j + 1, acc)
                  else loop (j + 1, mkErr (ContextJInvalidZwnj, labelIndex, SOME 0x200C,
                                           "invalid context for zero width non-joiner") :: acc)
                end
              else if c = 0x200D then
                let val viramaOk = j > 0 andalso Normalize.combiningClass (Vector.sub (v, j - 1)) = 9
                in
                  if viramaOk then loop (j + 1, acc)
                  else loop (j + 1, mkErr (ContextJInvalidZwj, labelIndex, SOME 0x200D,
                                           "invalid context for zero width joiner") :: acc)
                end
              else
                loop (j + 1, acc)
            end
      in
        loop (0, [])
      end

  fun checkContextJ cps = checkContextJAt 0 cps

  (* ---- RFC 5892 Appendix A.3-A.9 CONTEXTO ---- *)

  fun isContextOChar (c : int) : bool =
    c = 0x00B7 orelse c = 0x0375 orelse c = 0x05F3 orelse c = 0x05F4 orelse c = 0x30FB
    orelse (c >= 0x0660 andalso c <= 0x0669) orelse (c >= 0x06F0 andalso c <= 0x06F9)

  fun checkContextOAt (labelIndex : int) (cps : int list) : error list =
    if not (List.exists isContextOChar cps) then []
    else
      let
        val v = Vector.fromList cps
        val m = Vector.length v
        val hasArabicIndic = List.exists (fn c => c >= 0x0660 andalso c <= 0x0669) cps
        val hasExtArabicIndic = List.exists (fn c => c >= 0x06F0 andalso c <= 0x06F9) cps
        val hasJpOrHan = List.exists IdnaTable.isJapaneseOrHanScript cps

        fun loop (j, acc) =
          if j >= m then List.rev acc
          else
            let val c = Vector.sub (v, j)
            in
              if c = 0x00B7 then
                if j > 0 andalso j + 1 < m
                   andalso Vector.sub (v, j - 1) = 0x6C
                   andalso Vector.sub (v, j + 1) = 0x6C
                then loop (j + 1, acc)
                else loop (j + 1, mkErr (ContextOInvalid, labelIndex, SOME c,
                                         "middle dot requires surrounding 'l'") :: acc)
              else if c = 0x0375 then
                if j + 1 < m andalso IdnaTable.isGreekScript (Vector.sub (v, j + 1)) then
                  loop (j + 1, acc)
                else
                  loop (j + 1, mkErr (ContextOInvalid, labelIndex, SOME c,
                                      "greek keraia must precede a greek character") :: acc)
              else if c = 0x05F3 orelse c = 0x05F4 then
                if j > 0 andalso IdnaTable.isHebrewScript (Vector.sub (v, j - 1)) then
                  loop (j + 1, acc)
                else
                  loop (j + 1, mkErr (ContextOInvalid, labelIndex, SOME c,
                                      "hebrew punctuation must follow a hebrew character") :: acc)
              else if c = 0x30FB then
                if hasJpOrHan then loop (j + 1, acc)
                else loop (j + 1, mkErr (ContextOInvalid, labelIndex, SOME c,
                                         "katakana middle dot requires hiragana, katakana, or han in label") :: acc)
              else if c >= 0x0660 andalso c <= 0x0669 then
                if not hasExtArabicIndic then loop (j + 1, acc)
                else loop (j + 1, mkErr (ContextOInvalid, labelIndex, SOME c,
                                         "arabic-indic digits cannot mix with extended arabic-indic digits") :: acc)
              else if c >= 0x06F0 andalso c <= 0x06F9 then
                if not hasArabicIndic then loop (j + 1, acc)
                else loop (j + 1, mkErr (ContextOInvalid, labelIndex, SOME c,
                                         "extended arabic-indic digits cannot mix with arabic-indic digits") :: acc)
              else
                loop (j + 1, acc)
            end
      in
        loop (0, [])
      end

  fun checkContextO cps = checkContextOAt 0 cps

  (* ---- RFC 5893 Section 2 Bidi Rule ---- *)

  fun checkBidiLabel (labelIndex : int) (cps : int list) : error list =
    case cps of
      [] => []
    | firstCp :: _ =>
        let
          val v = Vector.fromList cps
          val m = Vector.length v
          val cls = Vector.tabulate (m, fn j => IdnaTable.bidiClass (Vector.sub (v, j)))
          val first = Vector.sub (cls, 0)

          fun lastNonNsm j =
            if j < 0 then NONE
            else
              case Vector.sub (cls, j) of
                IdnaTable.BidiNSM => lastNonNsm (j - 1)
              | c => SOME (j, c)

          fun rtlAllowed c =
            case c of
              IdnaTable.BidiR => true | IdnaTable.BidiAL => true | IdnaTable.BidiAN => true
            | IdnaTable.BidiEN => true | IdnaTable.BidiES => true | IdnaTable.BidiCS => true
            | IdnaTable.BidiET => true | IdnaTable.BidiON => true | IdnaTable.BidiBN => true
            | IdnaTable.BidiNSM => true | _ => false

          fun ltrAllowed c =
            case c of
              IdnaTable.BidiL => true | IdnaTable.BidiEN => true | IdnaTable.BidiES => true
            | IdnaTable.BidiCS => true | IdnaTable.BidiET => true | IdnaTable.BidiON => true
            | IdnaTable.BidiBN => true | IdnaTable.BidiNSM => true | _ => false

          fun findBad pred =
            let
              fun go j =
                if j >= m then NONE
                else if pred (Vector.sub (cls, j)) then go (j + 1)
                else SOME (Vector.sub (v, j))
            in
              go 0
            end
        in
          case first of
            IdnaTable.BidiR =>
              let
                val e2 =
                  case findBad rtlAllowed of
                    NONE => []
                  | SOME cp => [mkErr (BidiRtlChar, labelIndex, SOME cp, "disallowed character in rtl label")]
                val e3 =
                  case lastNonNsm (m - 1) of
                    SOME (_, IdnaTable.BidiR) => []
                  | SOME (_, IdnaTable.BidiAL) => []
                  | SOME (_, IdnaTable.BidiEN) => []
                  | SOME (_, IdnaTable.BidiAN) => []
                  | SOME (j, _) => [mkErr (BidiRtlEnd, labelIndex, SOME (Vector.sub (v, j)),
                                           "invalid final character in rtl label")]
                  | NONE => [mkErr (BidiRtlEnd, labelIndex, SOME firstCp, "invalid final character in rtl label")]
                val hasEN = Vector.exists (fn c => c = IdnaTable.BidiEN) cls
                val hasAN = Vector.exists (fn c => c = IdnaTable.BidiAN) cls
                val e4 =
                  if hasEN andalso hasAN then
                    [mkErr (BidiMixedDigits, labelIndex, NONE, "rtl label mixes european and arabic numbers")]
                  else []
              in
                e2 @ e3 @ e4
              end
          | IdnaTable.BidiAL =>
              let
                val e2 =
                  case findBad rtlAllowed of
                    NONE => []
                  | SOME cp => [mkErr (BidiRtlChar, labelIndex, SOME cp, "disallowed character in rtl label")]
                val e3 =
                  case lastNonNsm (m - 1) of
                    SOME (_, IdnaTable.BidiR) => []
                  | SOME (_, IdnaTable.BidiAL) => []
                  | SOME (_, IdnaTable.BidiEN) => []
                  | SOME (_, IdnaTable.BidiAN) => []
                  | SOME (j, _) => [mkErr (BidiRtlEnd, labelIndex, SOME (Vector.sub (v, j)),
                                           "invalid final character in rtl label")]
                  | NONE => [mkErr (BidiRtlEnd, labelIndex, SOME firstCp, "invalid final character in rtl label")]
                val hasEN = Vector.exists (fn c => c = IdnaTable.BidiEN) cls
                val hasAN = Vector.exists (fn c => c = IdnaTable.BidiAN) cls
                val e4 =
                  if hasEN andalso hasAN then
                    [mkErr (BidiMixedDigits, labelIndex, NONE, "rtl label mixes european and arabic numbers")]
                  else []
              in
                e2 @ e3 @ e4
              end
          | IdnaTable.BidiL =>
              let
                val e5 =
                  case findBad ltrAllowed of
                    NONE => []
                  | SOME cp => [mkErr (BidiLtrChar, labelIndex, SOME cp, "disallowed character in ltr label")]
                val e6 =
                  case lastNonNsm (m - 1) of
                    SOME (_, IdnaTable.BidiL) => []
                  | SOME (_, IdnaTable.BidiEN) => []
                  | SOME (j, _) => [mkErr (BidiLtrEnd, labelIndex, SOME (Vector.sub (v, j)),
                                           "invalid final character in ltr label")]
                  | NONE => [mkErr (BidiLtrEnd, labelIndex, SOME firstCp, "invalid final character in ltr label")]
              in
                e5 @ e6
              end
          | _ =>
              [mkErr (BidiFirstChar, labelIndex, SOME firstCp,
                      "label in bidi domain must start with L, R, or AL")]
        end

  fun checkBidiDomain (labels : int list list) : error list =
    let
      val isBidi = List.exists (List.exists IdnaTable.isBidiDomainChar) labels
    in
      if not isBidi then []
      else
        let
          fun go ([], _, acc) = List.concat (List.rev acc)
            | go (lbl :: rest, idx, acc) = go (rest, idx + 1, checkBidiLabel idx lbl :: acc)
        in
          go (labels, 0, [])
        end
    end

  (* ---- Core UTS #46 / IDNA2008 processing pipeline ---- *)

  type decoded_label = {
    index : int,
    cps : int list,
    fromPunycode : bool,
    punycodeFailed : bool
  }

  fun decodeUtf8Collect (s : string) : int list * error list =
    let
      val n = String.size s
      fun loop (i, cpsAcc, errsAcc) =
        if i >= n then (List.rev cpsAcc, List.rev errsAcc)
        else
          case Utf8.decode (s, i) of
            SOME (cp, len) => loop (i + len, cp :: cpsAcc, errsAcc)
          | NONE =>
              let val (rep, len) = Utf8.next (s, i)
              in
                loop (i + len, rep :: cpsAcc,
                      mkErr (InvalidUtf8, ~1, NONE, "ill-formed utf-8 byte sequence") :: errsAcc)
              end
    in
      loop (0, [], [])
    end

  fun mapCodePoints (transitional : bool) (cps : int list) : int list =
    let
      fun pushAll ([], acc) = acc
        | pushAll (x :: xs, acc) = pushAll (xs, x :: acc)
      fun loop ([], acc) = List.rev acc
        | loop (cp :: rest, acc) =
            if transitional andalso cp = 0x1E9E then
              loop (rest, 0x0073 :: 0x0073 :: acc)
            else
              case IdnaTable.uts46Status cp of
                IdnaTable.Valid => loop (rest, cp :: acc)
              | IdnaTable.Ignored => loop (rest, acc)
              | IdnaTable.Mapped ms => loop (rest, pushAll (ms, acc))
              | IdnaTable.Deviation ms =>
                  if transitional then loop (rest, pushAll (ms, acc))
                  else loop (rest, cp :: acc)
              | IdnaTable.Disallowed => loop (rest, cp :: acc)
    in
      loop (cps, [])
    end

  fun validateLabel (cfg : config) (isBidiDomain : bool) (lbl : decoded_label) : error list =
    if #punycodeFailed lbl then []
    else
      case #cps lbl of
        [] => []
      | cps as (firstCp :: _) =>
          let
            val idx = #index lbl
            val errs = ref ([] : error list)
            fun add e = errs := e :: !errs
            val v = Vector.fromList cps
            val len = Vector.length v
            val effTrans = if #fromPunycode lbl then false else #transitional cfg

            (* V1: label must be in NFC *)
            val () =
              if not (Normalize.isNFCList cps) then
                add (mkErr (NotNfc, idx, NONE, "label is not in normalization form c"))
              else ()

            (* V2 & V3: hyphen checks *)
            val () =
              if #checkHyphens cfg then
                (if len >= 4 andalso Vector.sub (v, 2) = 0x2D andalso Vector.sub (v, 3) = 0x2D then
                   add (mkErr (HyphenIn3And4, idx, SOME 0x2D, "hyphens in third and fourth positions"))
                 else ();
                 if firstCp = 0x2D then
                   add (mkErr (LeadingHyphen, idx, SOME 0x2D, "label starts with hyphen"))
                 else ();
                 if Vector.sub (v, len - 1) = 0x2D then
                   add (mkErr (TrailingHyphen, idx, SOME 0x2D, "label ends with hyphen"))
                 else ())
              else
                (* V4: when CheckHyphens=false, label must not start with "xn--" *)
                if startsWithXnDashDash cps then
                  add (mkErr (AcePrefixDisallowed, idx, NONE, "label begins with reserved xn-- prefix"))
                else ()

            (* V5: must not contain U+002E '.' *)
            val () =
              if List.exists (fn c => c = 0x2E) cps then
                add (mkErr (LabelContainsDot, idx, SOME 0x2E, "decoded label contains full stop"))
              else ()

            (* V6: must not begin with a combining mark (gc=M) *)
            val () =
              if CodePoint.major (CodePoint.category firstCp) = CodePoint.Mark then
                add (mkErr (LeadingCombiningMark, idx, SOME firstCp, "label begins with combining mark"))
              else ()

            (* V7 & U1: code point status *)
            val () =
              case #standard cfg of
                Uts46 =>
                  let
                    val std3 = #useStd3AsciiRules cfg
                    fun checkCp c =
                      if std3 andalso c <= 0x7F then
                        if isLowerLdhByte c then ()
                        else add (mkErr (DisallowedAsciiStd3, idx, SOME c, "disallowed ascii character under std3 rules"))
                      else
                        case IdnaTable.uts46Status c of
                          IdnaTable.Valid => ()
                        | IdnaTable.Deviation _ =>
                            if effTrans then
                              add (mkErr (DisallowedCodePoint, idx, SOME c, "deviation character disallowed in transitional mode"))
                            else ()
                        | _ =>
                            add (mkErr (DisallowedCodePoint, idx, SOME c, "disallowed code point in label"))
                  in
                    List.app checkCp cps
                  end
              | _ =>
                  let
                    fun checkCp2008 c =
                      if c <= 0x7F then
                        if isLowerLdhByte c then ()
                        else if #useStd3AsciiRules cfg then
                          add (mkErr (DisallowedAsciiStd3, idx, SOME c, "disallowed ascii character in idna2008 label"))
                        else ()
                      else
                        case IdnaTable.idna2008Category c of
                          IdnaTable.PValid => ()
                        | IdnaTable.ContextJ => ()
                        | IdnaTable.ContextO => ()
                        | IdnaTable.Unassigned =>
                            add (mkErr (UnassignedCodePoint, idx, SOME c, "unassigned code point in idna2008 label"))
                        | IdnaTable.Disallowed2008 =>
                            add (mkErr (DisallowedCodePoint, idx, SOME c, "disallowed code point in idna2008 label"))
                  in
                    List.app checkCp2008 cps
                  end

            (* C1 & C2: CONTEXTJ *)
            val () =
              if #checkJoiners cfg then
                List.app add (checkContextJAt idx cps)
              else ()

            (* CONTEXTO *)
            val () =
              if #checkContextO cfg then
                List.app add (checkContextOAt idx cps)
              else ()

            (* B1-B6: RFC 5893 Bidi Rule *)
            val () =
              if #checkBidi cfg andalso isBidiDomain then
                List.app add (checkBidiLabel idx cps)
              else ()
          in
            List.rev (!errs)
          end

  fun processCore (cfg : config) (domain : string) : decoded_label list * error list =
    let
      val maxBytes = #maxInputBytes cfg
    in
      if maxBytes > 0 andalso String.size domain > maxBytes then
        ([], [mkErr (InputTooLong, ~1, NONE, "domain exceeds maxInputBytes limit")])
      else
        let
          val (rawCps, utf8Errs) = decodeUtf8Collect domain
          val preparedCps =
            case #standard cfg of
              Idna2008 => rawCps
            | _ => Normalize.nfcList (mapCodePoints (#transitional cfg) rawCps)
          val rawLabels = splitOnDot preparedCps

          (* Phase 4a: decode all "xn--" labels first so Bidi domain check sees all decoded labels *)
          fun decodeOne (idx, cps) : decoded_label * error list =
            let
              val isAce =
                case #standard cfg of
                  Idna2008 => startsWithXnDashDashCI cps
                | _ => startsWithXnDashDash cps
            in
              if not isAce then
                ({index = idx, cps = cps, fromPunycode = false, punycodeFailed = false}, [])
              else if hasNonAscii cps then
                ({index = idx, cps = cps, fromPunycode = true, punycodeFailed = true},
                 [mkErr (PunycodeInvalid, idx, NONE, "xn-- label contains non-ascii code point")])
              else
                let
                  val suffixRaw = codesToAsciiString (List.drop (cps, 4))
                  val suffixLower = Ascii.toLower suffixRaw
                in
                  let
                    val decoded = Punycode.decodeCodesWithLimit 1024 suffixLower
                    val emptyOrAsciiErr =
                      if null decoded orelse not (hasNonAscii decoded) then
                        [mkErr (PunycodeEmptyOrAscii, idx, NONE, "decoded xn-- label is empty or all-ascii")]
                      else []
                    val rtErr =
                      case #standard cfg of
                        Uts46 => []
                      | _ =>
                          if not (null emptyOrAsciiErr) then []
                          else
                            let
                              val reenc = Punycode.encodeCodes decoded
                            in
                              if reenc = suffixLower then []
                              else [mkErr (RoundTripMismatch, idx, NONE, "a-label does not round-trip through punycode")]
                            end
                            handle Punycode.PunycodeError _ =>
                              [mkErr (RoundTripMismatch, idx, NONE, "a-label failed punycode round-trip")]
                  in
                    ({index = idx, cps = decoded, fromPunycode = true, punycodeFailed = false},
                     emptyOrAsciiErr @ rtErr)
                  end
                  handle Punycode.PunycodeError (_, msg) =>
                    let
                      val errs =
                        if #ignoreInvalidPunycode cfg then []
                        else [mkErr (PunycodeInvalid, idx, NONE, msg)]
                    in
                      ({index = idx, cps = cps, fromPunycode = true, punycodeFailed = true}, errs)
                    end
                end
            end

          fun decodeAll ([], _, lblAcc, errAcc) = (List.rev lblAcc, List.concat (List.rev errAcc))
            | decodeAll (cps :: rest, idx, lblAcc, errAcc) =
                let val (lbl, es) = decodeOne (idx, cps)
                in decodeAll (rest, idx + 1, lbl :: lblAcc, es :: errAcc) end

          val (decodedLabels, punyErrs) = decodeAll (rawLabels, 0, [], [])

          (* Phase 4b: whole-domain Bidi domain test (RFC 5893 section 1.4) *)
          val isBidiDomain =
            #checkBidi cfg
            andalso List.exists (fn l => List.exists IdnaTable.isBidiDomainChar (#cps l)) decodedLabels

          (* Phase 4c: per-label Validity Criteria *)
          val valErrs = List.concat (List.map (validateLabel cfg isBidiDomain) decodedLabels)
        in
          (decodedLabels, utf8Errs @ punyErrs @ valErrs)
        end
    end

  fun toUnicodeResult (cfg : config) (domain : string) : {unicode : string, errors : error list} =
    if isFastAsciiLdh cfg domain then
      {unicode = domain, errors = []}
    else
      let
        val (labels, errs) = processCore cfg domain
        val out =
          if null labels then domain
          else String.concatWith "." (List.map (fn l => Utf8.implode (#cps l)) labels)
      in
        {unicode = out, errors = errs}
      end

  fun toAsciiResult (cfg : config) (domain : string) : {ascii : string, errors : error list} =
    if isFastAsciiLdh cfg domain then
      {ascii = domain, errors = []}
    else
      let
        val (labels, coreErrs) = processCore cfg domain
      in
        if null labels then
          {ascii = "", errors = coreErrs}
        else
          let
            (* Step 3: Punycode-encode every label containing non-ASCII code points *)
            fun encodeLabel (lbl : decoded_label) : string * error list =
              let val cps = #cps lbl
              in
                if hasNonAscii cps then
                  ("xn--" ^ Punycode.encodeCodes cps, [])
                  handle Punycode.PunycodeError (_, msg) =>
                    (Utf8.implode cps, [mkErr (PunycodeEncodeError, #index lbl, NONE, msg)])
                else
                  let
                    val raw = codesToAsciiString cps
                  in
                    case #standard cfg of
                      Idna2008 => (Ascii.toLower raw, [])
                    | _ => (raw, [])
                  end
              end

            val encodedPairs = List.map encodeLabel labels
            val asciiLabels = List.map #1 encodedPairs
            val encErrs = List.concat (List.map #2 encodedPairs)
            val asciiOut = String.concatWith "." asciiLabels

            (* Step 4: VerifyDnsLength *)
            val lenErrs =
              if not (#verifyDnsLength cfg) then []
              else
                let
                  val numLabels = length asciiLabels
                  val hasTrailingEmpty =
                    numLabels > 1 andalso List.last asciiLabels = ""
                  val totalLen =
                    if hasTrailingEmpty then String.size asciiOut - 1
                    else String.size asciiOut
                  val domErrs =
                    if totalLen = 0 then
                      [mkErr (EmptyDomain, ~1, NONE, "empty domain name")]
                    else if totalLen > 253 then
                      [mkErr (DomainTooLong, ~1, NONE, "domain exceeds 253 octets")]
                    else []
                  fun checkLens ([], _, acc) = List.rev acc
                    | checkLens (s :: rest, idx, acc) =
                        let
                          val sl = String.size s
                          val isAllowedRoot =
                            #allowTrailingDot cfg andalso null rest andalso numLabels > 1 andalso sl = 0
                        in
                          if isAllowedRoot then
                            checkLens (rest, idx + 1, acc)
                          else if sl = 0 then
                            checkLens (rest, idx + 1,
                                       mkErr (EmptyLabel, idx, NONE, "empty dns label") :: acc)
                          else if sl > 63 then
                            checkLens (rest, idx + 1,
                                       mkErr (LabelTooLong, idx, NONE, "dns label exceeds 63 octets") :: acc)
                          else
                            checkLens (rest, idx + 1, acc)
                        end
                in
                  domErrs @ checkLens (asciiLabels, 0, [])
                end
          in
            {ascii = asciiOut, errors = coreErrs @ encErrs @ lenErrs}
          end
      end

  fun toAsciiWith cfg domain =
    let val r = toAsciiResult cfg domain
    in
      if null (#errors r) then #ascii r
      else raise InvalidDomain (#errors r)
    end

  fun toAscii domain = toAsciiWith default domain

  fun toAsciiOptWith cfg domain =
    let val r = toAsciiResult cfg domain
    in if null (#errors r) then SOME (#ascii r) else NONE end

  fun toAsciiOpt domain = toAsciiOptWith default domain

  fun toUnicodeWith cfg domain =
    let val r = toUnicodeResult cfg domain
    in
      if null (#errors r) then #unicode r
      else raise InvalidDomain (#errors r)
    end

  fun toUnicode domain = toUnicodeWith default domain

  fun toUnicodeLossyWith cfg domain = #unicode (toUnicodeResult cfg domain)
  fun toUnicodeLossy domain = toUnicodeLossyWith default domain

  fun preprocessForIdna2008 domain = toUnicodeResult default domain

  fun isValidWith cfg domain = null (#errors (toAsciiResult cfg domain))
  fun isValid domain = isValidWith default domain

  (* ---- WHATWG URL Standard section 3.3 ---- *)

  fun isForbiddenDomainCodePoint (b : int) : bool =
    b <= 0x20 orelse b = 0x23 orelse b = 0x25 orelse b = 0x2F
    orelse b = 0x3A orelse b = 0x3C orelse b = 0x3E orelse b = 0x3F
    orelse b = 0x40 orelse b = 0x5B orelse b = 0x5C orelse b = 0x5D
    orelse b = 0x5E orelse b = 0x7C orelse b = 0x7F

  fun isAllAscii (s : string) : bool =
    CharVector.all (fn c => Char.ord c < 0x80) s

  fun hasForbiddenDomainByte (s : string) : bool =
    CharVector.exists (fn c => isForbiddenDomainCodePoint (Char.ord c)) s

  fun domainToAscii {beStrict : bool} (domain : string) : string option =
    let
      val cfg = {
        standard = Uts46,
        useStd3AsciiRules = beStrict,
        checkHyphens = beStrict,
        checkBidi = true,
        checkJoiners = true,
        checkContextO = false,
        verifyDnsLength = beStrict,
        transitional = false,
        ignoreInvalidPunycode = false,
        allowTrailingDot = false,
        maxInputBytes = 4096
      }
      val r = toAsciiResult cfg domain
    in
      if null (#errors r) then
        if #ascii r = "" then NONE
        else if not beStrict andalso hasForbiddenDomainByte (#ascii r) then NONE
        else SOME (#ascii r)
      else if not beStrict andalso domain <> "" andalso isAllAscii domain
              andalso not (hasForbiddenDomainByte domain) then
        (* WHATWG URL section 3.3 web-compat fallback for non-strict ASCII domains *)
        SOME (Ascii.toLower domain)
      else
        NONE
    end

  fun domainToUnicode (domain : string) : string =
    let
      val cfg = {
        standard = Uts46,
        useStd3AsciiRules = false,
        checkHyphens = false,
        checkBidi = true,
        checkJoiners = true,
        checkContextO = false,
        verifyDnsLength = false,
        transitional = false,
        ignoreInvalidPunycode = false,
        allowTrailingDot = false,
        maxInputBytes = 4096
      }
    in
      #unicode (toUnicodeResult cfg domain)
    end

  (* ---- Comparison and label-level operations ---- *)

  fun equalDomain (a, b) =
    case (toAsciiOpt a, toAsciiOpt b) of
      (SOME x, SOME y) => x = y
    | _ => false

  fun compareDomain (a, b) =
    String.compare (toAscii a, toAscii b)

  fun splitLabels (domain : string) : string list =
    let
      val n = String.size domain
      fun loop (i, curRev, acc) =
        if i >= n then List.rev (String.concat (List.rev curRev) :: acc)
        else
          let val (cp, len) = Utf8.next (domain, i)
          in
            if cp = 0x002E orelse cp = 0x3002 orelse cp = 0xFF0E orelse cp = 0xFF61 then
              loop (i + len, [], String.concat (List.rev curRev) :: acc)
            else
              loop (i + len, String.substring (domain, i, len) :: curRev, acc)
          end
    in
      loop (0, [], [])
    end

  fun classifyLabel (label : string) : label_kind =
    let
      val n = String.size label
    in
      if n = 0 orelse CharVector.exists (fn c => c = #".") label then InvalidLabel
      else if isAllAscii label then
        let
          val lower = Ascii.toLower label
          val isLdh = CharVector.all (fn c => isLowerLdhByte (Char.ord c)) lower
          val badHyphen =
            String.sub (lower, 0) = #"-"
            orelse String.sub (lower, n - 1) = #"-"
            orelse (n >= 4 andalso String.sub (lower, 2) = #"-" andalso String.sub (lower, 3) = #"-")
        in
          if String.isPrefix "xn--" lower then
            if isValidWith idna2008Lookup label then ALabel
            else InvalidLabel
          else if not isLdh then
            NonLdhAscii
          else if n > 63 orelse badHyphen then
            InvalidLabel
          else
            AsciiLdh
        end
      else
        if isValidWith idna2008Lookup label then ULabel
        else InvalidLabel
    end

  fun isALabel label = classifyLabel label = ALabel
  fun isULabel label = classifyLabel label = ULabel
end
