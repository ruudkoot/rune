(* W3C SSML 1.1 parser, AST, and prosody-flattening engine over lib/xml.

   Implements: SPEECH_SSML *)
structure SpeechSsml :> SPEECH_SSML =
struct
  datatype break_strength =
      BreakNone | XWeak | Weak | Medium | Strong | XStrong

  type break_spec = {
    timeMs : int option,
    strength : break_strength option
  }

  datatype emphasis_level =
      EmphStrong | EmphModerate | EmphNone | EmphReduced

  type prosody_attrs = {
    rate : real option,
    pitchSemitones : real option,
    pitchHz : real option,
    volumeDb : real option
  }

  datatype say_as_kind =
      Characters | Digits | Cardinal | Ordinal | Date | Time | Telephone
    | SayAsOther of string

  datatype phoneme_alphabet =
      IpaAlphabet
    | XSampaAlphabet

  type voice_attrs = {
    name : string option,
    gender : string option,
    language : string option,
    age : int option
  }

  datatype node =
      TextNode of string
    | Paragraph of node list
    | Sentence of node list
    | Break of break_spec
    | Prosody of prosody_attrs * node list
    | Emphasis of emphasis_level * node list
    | SayAs of {interpretAs : say_as_kind, format : string option, text : string}
    | Phoneme of {alphabet : phoneme_alphabet, ph : string, text : string}
    | Sub of {alias : string, text : string}
    | Voice of voice_attrs * node list

  type document = {
    version : string,
    lang : string option,
    nodes : node list
  }

  type prosody_state = {
    rate : real,
    pitchSemitones : real,
    pitchHz : real option,
    volumeDb : real,
    emphasis : emphasis_level,
    voice : voice_attrs option
  }

  datatype segment =
      TextSegment of {text : string, prosody : prosody_state}
    | PhonemeSegment of {phonemes : SpeechPhoneme.phoneme list, prosody : prosody_state}
    | PauseSegment of {durationMs : int}

  val ssmlNs = "http://www.w3.org/2001/10/synthesis"

  fun failSyntax msg = SpeechError.fail (SpeechError.SsmlSyntax, msg)

  fun trimStr (s : string) : string =
    let
      val ss = Substring.full s
      val ss1 = Substring.dropl Char.isSpace ss
      val ss2 = Substring.dropr Char.isSpace ss1
    in
      Substring.string ss2
    end

  fun lowerStr (s : string) : string = String.map Char.toLower s

  fun findAttr (attrs : XmlStream.raw_attr list, target : string) : string option =
    case attrs of
      [] => NONE
    | a :: rest =>
        if #localName (#name a) = target andalso #uri (#name a) = NONE then
          SOME (#value a)
        else findAttr (rest, target)

  fun findAttrXml (attrs : XmlStream.raw_attr list, target : string) : string option =
    case attrs of
      [] => NONE
    | a :: rest =>
        if #localName (#name a) = target andalso #uri (#name a) = SOME XmlName.xmlNamespace then
          SOME (#value a)
        else findAttrXml (rest, target)

  fun parseFiniteRealStrict (s : string) : real option =
    let
      val t = trimStr s
      val n = String.size t
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
    in
      if n = 0 then NONE
      else
        let
          val (neg, i1) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val i2 = scanDigits i1
          val intCount = i2 - i1
          val (hasDot, i3, fracStart, fracCount) =
            if i2 < n andalso String.sub (t, i2) = #"." then
              let val j = scanDigits (i2 + 1)
              in (true, j, i2 + 1, j - (i2 + 1)) end
            else (false, i2, i2, 0)
        in
          if intCount + fracCount = 0 then NONE
          else
            let
              val (expOk, iEnd, expStr) =
                if i3 < n andalso (String.sub (t, i3) = #"e" orelse String.sub (t, i3) = #"E") then
                  let
                    val (eNeg, i4) =
                      if i3 + 1 < n andalso String.sub (t, i3 + 1) = #"-" then (true, i3 + 2)
                      else if i3 + 1 < n andalso String.sub (t, i3 + 1) = #"+" then (false, i3 + 2)
                      else (false, i3 + 1)
                    val i5 = scanDigits i4
                  in
                    if i5 > i4 then
                      (true, i5, "e" ^ (if eNeg then "~" else "") ^ String.substring (t, i4, i5 - i4))
                    else (false, i5, "")
                  end
                else (true, i3, "")
            in
              if not expOk orelse iEnd <> n then NONE
              else
                let
                  val intPart = if intCount > 0 then String.substring (t, i1, intCount) else "0"
                  val fracPart =
                    if hasDot andalso fracCount > 0 then "." ^ String.substring (t, fracStart, fracCount)
                    else ""
                  val norm = (if neg then "~" else "") ^ intPart ^ fracPart ^ expStr
                in
                  case Real.fromString norm of
                    SOME v => if Real.isFinite v then SOME v else NONE
                  | NONE => NONE
                end
            end
        end
    end

  fun parseNonNegIntStrict (s : string) : int option =
    let
      val t = trimStr s
      val n = String.size t
      val i0 = if n > 0 andalso String.sub (t, 0) = #"+" then 1 else 0
      fun allDig i =
        if i >= n then true
        else Char.isDigit (String.sub (t, i)) andalso allDig (i + 1)
    in
      if i0 >= n orelse not (allDig i0) then NONE
      else
        (Int.fromString (String.extract (t, i0, NONE)) handle Overflow => NONE)
    end

  fun parseBreakTimeMs (s : string) : int =
    let
      val t = lowerStr (trimStr s)
    in
      if String.isSuffix "ms" t then
        let val num = String.substring (t, 0, String.size t - 2)
        in
          case parseFiniteRealStrict num of
            SOME v => if v >= 0.0 andalso v <= 60000.0 then Real.round v
                      else failSyntax ("invalid <break time> duration: " ^ s)
          | NONE => failSyntax ("invalid <break time> value: " ^ s)
        end
      else if String.isSuffix "s" t then
        let val num = String.substring (t, 0, String.size t - 1)
        in
          case parseFiniteRealStrict num of
            SOME v => if v >= 0.0 andalso v <= 60.0 then Real.round (v * 1000.0)
                      else failSyntax ("invalid <break time> duration: " ^ s)
          | NONE => failSyntax ("invalid <break time> value: " ^ s)
        end
      else failSyntax ("<break time> must end in ms or s: " ^ s)
    end

  fun parseBreakStrength (s : string) : break_strength =
    case lowerStr (trimStr s) of
      "none" => BreakNone
    | "x-weak" => XWeak
    | "weak" => Weak
    | "medium" => Medium
    | "strong" => Strong
    | "x-strong" => XStrong
    | _ => failSyntax ("invalid <break strength>: " ^ s)

  fun parseEmphasis (s : string) : emphasis_level =
    case lowerStr (trimStr s) of
      "strong" => EmphStrong
    | "moderate" => EmphModerate
    | "none" => EmphNone
    | "reduced" => EmphReduced
    | _ => failSyntax ("invalid <emphasis level>: " ^ s)

  fun parseRate (s : string) : real =
    let val t = lowerStr (trimStr s)
    in
      case t of
        "x-slow" => 0.5
      | "slow" => 0.75
      | "medium" => 1.0
      | "default" => 1.0
      | "fast" => 1.25
      | "x-fast" => 1.6
      | _ =>
          if String.isSuffix "%" t then
            let val num = String.substring (t, 0, String.size t - 1)
            in
              case parseFiniteRealStrict num of
                SOME v => if v > 0.0 andalso v <= 1000.0 then v / 100.0
                          else failSyntax ("invalid <prosody rate>: " ^ s)
              | NONE => failSyntax ("invalid <prosody rate>: " ^ s)
            end
          else
            case parseFiniteRealStrict t of
              SOME v => if v > 0.0 andalso v <= 10.0 then v
                        else failSyntax ("invalid <prosody rate>: " ^ s)
            | NONE => failSyntax ("invalid <prosody rate>: " ^ s)
    end

  fun parsePitch (s : string) : real option * real option =
    let val t = lowerStr (trimStr s)
    in
      case t of
        "x-low" => (SOME ~6.0, NONE)
      | "low" => (SOME ~3.0, NONE)
      | "medium" => (SOME 0.0, NONE)
      | "default" => (SOME 0.0, NONE)
      | "high" => (SOME 3.0, NONE)
      | "x-high" => (SOME 6.0, NONE)
      | _ =>
          if String.isSuffix "st" t then
            let val num = String.substring (t, 0, String.size t - 2)
            in
              case parseFiniteRealStrict num of
                SOME v =>
                  if v >= ~60.0 andalso v <= 60.0 then (SOME v, NONE)
                  else failSyntax ("out-of-range <prosody pitch> semitones: " ^ s)
              | NONE => failSyntax ("invalid <prosody pitch>: " ^ s)
            end
          else if String.isSuffix "hz" t then
            let val num = String.substring (t, 0, String.size t - 2)
            in
              case parseFiniteRealStrict num of
                SOME v => if v >= 30.0 andalso v <= 1000.0 then (NONE, SOME v)
                          else failSyntax ("out-of-range <prosody pitch> Hz: " ^ s)
              | NONE => failSyntax ("invalid <prosody pitch>: " ^ s)
            end
          else if String.isSuffix "%" t then
            let val num = String.substring (t, 0, String.size t - 1)
            in
              case parseFiniteRealStrict num of
                SOME v =>
                  let val ratio = if String.isPrefix "+" t orelse String.isPrefix "-" t then 1.0 + v / 100.0
                                  else v / 100.0
                  in
                    if ratio > 0.1 andalso ratio < 10.0 then
                      (SOME (12.0 * Math.ln ratio / Math.ln 2.0), NONE)
                    else failSyntax ("invalid <prosody pitch> percentage: " ^ s)
                  end
              | NONE => failSyntax ("invalid <prosody pitch>: " ^ s)
            end
          else failSyntax ("invalid <prosody pitch>: " ^ s)
    end

  fun parseVolume (s : string) : real =
    let val t = lowerStr (trimStr s)
    in
      case t of
        "silent" => ~96.0
      | "x-soft" => ~12.0
      | "soft" => ~6.0
      | "medium" => 0.0
      | "default" => 0.0
      | "loud" => 4.0
      | "x-loud" => 8.0
      | _ =>
          if String.isSuffix "db" t then
            let val num = String.substring (t, 0, String.size t - 2)
            in
              case parseFiniteRealStrict num of
                SOME v => v
              | NONE => failSyntax ("invalid <prosody volume>: " ^ s)
            end
          else if String.isSuffix "%" t then
            let val num = String.substring (t, 0, String.size t - 1)
            in
              case parseFiniteRealStrict num of
                SOME v =>
                  if v <= 0.0 then ~96.0
                  else 20.0 * Math.log10 (v / 100.0)
              | NONE => failSyntax ("invalid <prosody volume>: " ^ s)
            end
          else
            case parseFiniteRealStrict t of
              SOME v => if v <= 0.0 then ~96.0 else 20.0 * Math.log10 (v / 100.0)
            | NONE => failSyntax ("invalid <prosody volume>: " ^ s)
    end

  fun parseSayAsKind (s : string) : say_as_kind =
    case lowerStr (trimStr s) of
      "characters" => Characters
    | "spell-out" => Characters
    | "digits" => Digits
    | "cardinal" => Cardinal
    | "number" => Cardinal
    | "ordinal" => Ordinal
    | "date" => Date
    | "time" => Time
    | "telephone" => Telephone
    | other => SayAsOther other

  fun parseAlphabet (s : string) : phoneme_alphabet =
    case lowerStr (trimStr s) of
      "ipa" => IpaAlphabet
    | "x-sampa" => XSampaAlphabet
    | "xsampa" => XSampaAlphabet
    | _ => failSyntax ("unsupported <phoneme alphabet>: " ^ s)

  fun checkElementNs (q : XmlName.qname) : string =
    case #uri q of
      NONE => #localName q
    | SOME u =>
        if u = ssmlNs then #localName q
        else failSyntax ("unexpected XML namespace in SSML: " ^ u)

  datatype open_frame =
      F_Speak of {version : string, lang : string option, children : node list}
    | F_P of node list
    | F_S of node list
    | F_Break of break_spec
    | F_Prosody of prosody_attrs * node list
    | F_Emphasis of emphasis_level * node list
    | F_SayAs of {interpretAs : say_as_kind, format : string option, textBuf : string list}
    | F_Phoneme of {alphabet : phoneme_alphabet, ph : string, textBuf : string list}
    | F_Sub of {alias : string, textBuf : string list}
    | F_Voice of voice_attrs * node list

  fun addChildToFrame (child : node, frame : open_frame) : open_frame =
    case frame of
      F_Speak {version, lang, children} =>
        F_Speak {version = version, lang = lang, children = child :: children}
    | F_P cs => F_P (child :: cs)
    | F_S cs => F_S (child :: cs)
    | F_Break _ => failSyntax "<break> element must be empty"
    | F_Prosody (a, cs) => F_Prosody (a, child :: cs)
    | F_Emphasis (lvl, cs) => F_Emphasis (lvl, child :: cs)
    | F_SayAs _ => failSyntax "<say-as> may not contain child elements"
    | F_Phoneme _ => failSyntax "<phoneme> may not contain child elements"
    | F_Sub _ => failSyntax "<sub> may not contain child elements"
    | F_Voice (v, cs) => F_Voice (v, child :: cs)

  fun addTextToFrame (txt : string, frame : open_frame) : open_frame =
    case frame of
      F_Speak {version, lang, children} =>
        F_Speak {version = version, lang = lang, children = TextNode txt :: children}
    | F_P cs => F_P (TextNode txt :: cs)
    | F_S cs => F_S (TextNode txt :: cs)
    | F_Break _ =>
        if trimStr txt = "" then frame
        else failSyntax "<break> element must be empty"
    | F_Prosody (a, cs) => F_Prosody (a, TextNode txt :: cs)
    | F_Emphasis (lvl, cs) => F_Emphasis (lvl, TextNode txt :: cs)
    | F_SayAs {interpretAs, format, textBuf} =>
        F_SayAs {interpretAs = interpretAs, format = format, textBuf = txt :: textBuf}
    | F_Phoneme {alphabet, ph, textBuf} =>
        F_Phoneme {alphabet = alphabet, ph = ph, textBuf = txt :: textBuf}
    | F_Sub {alias, textBuf} =>
        F_Sub {alias = alias, textBuf = txt :: textBuf}
    | F_Voice (v, cs) => F_Voice (v, TextNode txt :: cs)

  fun openTagFrame (lname : string, attrs : XmlStream.raw_attr list, isRoot : bool) : open_frame =
    if isRoot then
      if lname <> "speak" then failSyntax ("SSML root element must be <speak>, got <" ^ lname ^ ">")
      else
        let
          val ver = Option.getOpt (findAttr (attrs, "version"), "1.1")
          val lang =
            case findAttrXml (attrs, "lang") of
              SOME l => SOME l
            | NONE => findAttr (attrs, "lang")
        in
          F_Speak {version = ver, lang = lang, children = []}
        end
    else
      case lname of
        "speak" => failSyntax "nested <speak> element is disallowed in SSML"
      | "p" => F_P []
      | "s" => F_S []
      | "break" =>
          let
            val tm = Option.map parseBreakTimeMs (findAttr (attrs, "time"))
            val st = Option.map parseBreakStrength (findAttr (attrs, "strength"))
          in
            F_Break {timeMs = tm, strength = st}
          end
      | "prosody" =>
          let
            val rate = Option.map parseRate (findAttr (attrs, "rate"))
            val (pitchSemi, pitchHz) =
              case findAttr (attrs, "pitch") of
                NONE => (NONE, NONE)
              | SOME p => parsePitch p
            val vol = Option.map parseVolume (findAttr (attrs, "volume"))
          in
            F_Prosody ({rate = rate, pitchSemitones = pitchSemi, pitchHz = pitchHz, volumeDb = vol}, [])
          end
      | "emphasis" =>
          let
            val lvl =
              case findAttr (attrs, "level") of
                NONE => EmphModerate
              | SOME l => parseEmphasis l
          in
            F_Emphasis (lvl, [])
          end
      | "say-as" =>
          (case findAttr (attrs, "interpret-as") of
            NONE => failSyntax "<say-as> requires interpret-as attribute"
          | SOME ia =>
              F_SayAs {
                interpretAs = parseSayAsKind ia,
                format = findAttr (attrs, "format"),
                textBuf = []
              })
      | "phoneme" =>
          let
            val alph =
              case findAttr (attrs, "alphabet") of
                NONE => IpaAlphabet
              | SOME a => parseAlphabet a
            val ph =
              case findAttr (attrs, "ph") of
                NONE => failSyntax "<phoneme> requires ph attribute"
              | SOME p => p
            val () =
              case alph of
                IpaAlphabet => ignore (SpeechPhoneme.parseIpa ph)
              | XSampaAlphabet => ignore (SpeechPhoneme.parseXsampa ph)
          in
            F_Phoneme {alphabet = alph, ph = ph, textBuf = []}
          end
      | "sub" =>
          (case findAttr (attrs, "alias") of
            NONE => failSyntax "<sub> requires alias attribute"
          | SOME al => F_Sub {alias = al, textBuf = []})
      | "voice" =>
          let
            val age =
              case findAttr (attrs, "age") of
                NONE => NONE
              | SOME a =>
                  case parseNonNegIntStrict a of
                    SOME n => SOME n
                  | NONE => failSyntax ("invalid <voice age>: " ^ a)
            val lang =
              case findAttrXml (attrs, "lang") of
                SOME l => SOME l
              | NONE => findAttr (attrs, "lang")
          in
            F_Voice ({
              name = findAttr (attrs, "name"),
              gender = findAttr (attrs, "gender"),
              language = lang,
              age = age
            }, [])
          end
      | _ => failSyntax ("unsupported SSML element <" ^ lname ^ ">")

  fun closeFrame (frame : open_frame) : node =
    case frame of
      F_Speak _ => failSyntax "unexpected </speak>"
    | F_P cs => Paragraph (List.rev cs)
    | F_S cs => Sentence (List.rev cs)
    | F_Break spec => Break spec
    | F_Prosody (a, cs) => Prosody (a, List.rev cs)
    | F_Emphasis (lvl, cs) => Emphasis (lvl, List.rev cs)
    | F_SayAs {interpretAs, format, textBuf} =>
        SayAs {interpretAs = interpretAs, format = format, text = String.concat (List.rev textBuf)}
    | F_Phoneme {alphabet, ph, textBuf} =>
        Phoneme {alphabet = alphabet, ph = ph, text = String.concat (List.rev textBuf)}
    | F_Sub {alias, textBuf} =>
        Sub {alias = alias, text = String.concat (List.rev textBuf)}
    | F_Voice (v, cs) => Voice (v, List.rev cs)

  fun parseWithLimits (lim : SpeechLimits.t) (xml : string) : document =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCapInf ("ssmlBytes", #maxModelBytes lim, IntInf.fromInt (String.size xml))
      val maxInt31 =
        case Int.maxInt of
          SOME m => Int.min (m, 1073741823)
        | NONE => 1073741823
      val maxBytesCap =
        if IntInf.> (#maxModelBytes lim, IntInf.fromInt maxInt31) then maxInt31
        else IntInf.toInt (#maxModelBytes lim)
      val xmlLim : XmlConfig.limits = {
        maxInputBytes = SOME maxBytesCap,
        maxElementDepth = SOME (#maxSsmlDepth lim),
        maxEntityDepth = SOME 4,
        maxEntityExpansions = SOME 32,
        maxExpandedBytes = SOME 65536,
        maxAttributes = SOME 64,
        maxTokenBytes = SOME 65536,
        maxDtdStates = SOME 64
      }
      val cfg =
        XmlConfig.withLimits xmlLim
          (XmlConfig.withResolver XmlConfig.Deny
            (XmlConfig.withCoalesceText true XmlConfig.default))
      val reader = XmlStream.fromString cfg xml

      fun loop (stack : open_frame list, depth : int, result : document option) : document =
        case XmlStream.next reader of
          NONE =>
            (case (result, stack) of
              (SOME doc, []) => doc
            | _ => failSyntax "empty or unclosed SSML document")
        | SOME (ev, _) =>
            case ev of
              XmlStream.XmlDecl _ => loop (stack, depth, result)
            | XmlStream.Doctype _ => loop (stack, depth, result)
            | XmlStream.Comment _ => loop (stack, depth, result)
            | XmlStream.PI _ => loop (stack, depth, result)
            | XmlStream.UnexpandedEntity ent =>
                failSyntax ("disallowed XML entity reference: &" ^ ent ^ ";")
            | XmlStream.Characters {text, ...} =>
                (case stack of
                  [] =>
                    if trimStr text = "" then loop (stack, depth, result)
                    else failSyntax "unexpected character data outside <speak>"
                | top :: rest =>
                    loop (addTextToFrame (text, top) :: rest, depth, result))
            | XmlStream.StartElement {name, attributes, ...} =>
                let
                  val newDepth = depth + 1
                  val () = SpeechLimits.checkCap ("ssmlDepth", #maxSsmlDepth lim, newDepth)
                  val lname = checkElementNs name
                  val isRoot = null stack andalso not (Option.isSome result)
                  val frame = openTagFrame (lname, attributes, isRoot)
                in
                  loop (frame :: stack, newDepth, result)
                end
            | XmlStream.EndElement _ =>
                (case stack of
                  [] => failSyntax "unbalanced closing tag"
                | [F_Speak {version, lang, children}] =>
                    loop ([], depth - 1, SOME {version = version, lang = lang, nodes = List.rev children})
                | top :: parent :: rest =>
                    let
                      val closed = closeFrame top
                      val parent' = addChildToFrame (closed, parent)
                    in
                      loop (parent' :: rest, depth - 1, result)
                    end
                | _ :: [] => failSyntax "expected <speak> root frame")
    in
      loop ([], 0, NONE)
      handle XmlPos.XmlError {category = XmlPos.Limit, message, ...} =>
               SpeechError.fail (SpeechError.LimitExceeded, message)
           | XmlPos.XmlError err =>
               failSyntax (XmlPos.formatError err)
    end

  fun parse xml = parseWithLimits SpeechLimits.default xml

  fun parseSignedIntInfStrict (s : string) : IntInf.int option =
    let
      val n = String.size s
      val (neg, i0) =
        if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1)
        else if n > 0 andalso String.sub (s, 0) = #"+" then (false, 1)
        else (false, 0)
      fun allDig i =
        if i >= n then true
        else Char.isDigit (String.sub (s, i)) andalso allDig (i + 1)
    in
      if i0 >= n orelse not (allDig i0) then NONE
      else
        case IntInf.fromString (String.extract (s, i0, NONE)) of
          SOME v => SOME (if neg then IntInf.~ v else v)
        | NONE => NONE
    end

  fun sayAsToText (kind : say_as_kind, txt : string) : string =
    let
      val clean = trimStr txt
    in
      case kind of
        Characters =>
          let
            val cps = List.filter (fn cp => not (cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13)) (Utf8.explode clean)
          in
            String.concatWith " " (List.map Utf8.encode cps)
          end
      | Digits =>
          let
            val ds = List.filter Char.isDigit (String.explode clean)
          in
            String.concatWith " " (List.map (fn d =>
              SpeechG2p.numberToWords (IntInf.fromInt (Char.ord d - Char.ord #"0"))) ds)
          end
      | Cardinal =>
          (case parseSignedIntInfStrict (String.translate (fn #"," => "" | c => String.str c) clean) of
            SOME n => SpeechG2p.numberToWords n
          | NONE => SpeechG2p.normalizeSpoken clean)
      | Ordinal =>
          let
            val digits = String.implode (List.filter Char.isDigit (String.explode clean))
          in
            case IntInf.fromString digits of
              SOME n => SpeechG2p.ordinalToWords n
            | NONE => SpeechG2p.normalizeSpoken clean
          end
      | Telephone =>
          String.concatWith " " (List.map (fn c =>
            if Char.isDigit c then SpeechG2p.numberToWords (IntInf.fromInt (Char.ord c - Char.ord #"0"))
            else if c = #"-" orelse Char.isSpace c then ","
            else String.str c) (String.explode clean))
      | _ => SpeechG2p.normalizeSpoken clean
    end

  fun toPlainText (doc : document) : string =
    let
      fun walkNodes (ns : node list, acc : string list) : string list =
        List.foldl walkNode acc ns
      and walkNode (n : node, acc : string list) : string list =
        case n of
          TextNode s => s :: acc
        | Paragraph cs => " " :: walkNodes (cs, " " :: acc)
        | Sentence cs => " " :: walkNodes (cs, " " :: acc)
        | Break _ => " " :: acc
        | Prosody (_, cs) => walkNodes (cs, acc)
        | Emphasis (_, cs) => walkNodes (cs, acc)
        | SayAs {interpretAs, text, ...} => sayAsToText (interpretAs, text) :: acc
        | Phoneme {text, ph, ...} => (if trimStr text <> "" then text else ph) :: acc
        | Sub {alias, ...} => alias :: acc
        | Voice (_, cs) => walkNodes (cs, acc)
      val raw = String.concat (List.rev (walkNodes (#nodes doc, [])))
    in
      String.concatWith " " (String.tokens Char.isSpace raw)
    end

  fun escapeXmlText (s : string) : string =
    String.translate (fn #"&" => "&amp;"
                       | #"<" => "&lt;"
                       | #">" => "&gt;"
                       | #"\"" => "&quot;"
                       | c => String.str c) s

  fun breakStrengthToString (st : break_strength) : string =
    case st of
      BreakNone => "none"
    | XWeak => "x-weak"
    | Weak => "weak"
    | Medium => "medium"
    | Strong => "strong"
    | XStrong => "x-strong"

  fun emphasisToString (e : emphasis_level) : string =
    case e of
      EmphStrong => "strong"
    | EmphModerate => "moderate"
    | EmphNone => "none"
    | EmphReduced => "reduced"

  fun sayAsKindToString (k : say_as_kind) : string =
    case k of
      Characters => "characters"
    | Digits => "digits"
    | Cardinal => "cardinal"
    | Ordinal => "ordinal"
    | Date => "date"
    | Time => "time"
    | Telephone => "telephone"
    | SayAsOther s => s

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then "0.00"
    else if Real.== (x, 0.0) then "0.00"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun fmtIntAscii (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun nodeToXml (n : node) : string =
    case n of
      TextNode s => escapeXmlText s
    | Paragraph cs => "<p>" ^ String.concat (List.map nodeToXml cs) ^ "</p>"
    | Sentence cs => "<s>" ^ String.concat (List.map nodeToXml cs) ^ "</s>"
    | Break {timeMs, strength} =>
        let
          val a1 = case timeMs of SOME ms => " time=\"" ^ fmtIntAscii (Int.max (0, ms)) ^ "ms\"" | NONE => ""
          val a2 = case strength of SOME s => " strength=\"" ^ breakStrengthToString s ^ "\"" | NONE => ""
        in
          "<break" ^ a1 ^ a2 ^ "/>"
        end
    | Prosody ({rate, pitchSemitones, pitchHz, volumeDb}, cs) =>
        let
          val a1 = case rate of SOME r => " rate=\"" ^ fmtReal r ^ "\"" | NONE => ""
          val a2 =
            case (pitchSemitones, pitchHz) of
              (SOME st, _) => " pitch=\"" ^ fmtReal st ^ "st\""
            | (_, SOME hz) => " pitch=\"" ^ fmtReal hz ^ "Hz\""
            | _ => ""
          val a3 = case volumeDb of SOME db => " volume=\"" ^ fmtReal db ^ "dB\"" | NONE => ""
        in
          "<prosody" ^ a1 ^ a2 ^ a3 ^ ">" ^ String.concat (List.map nodeToXml cs) ^ "</prosody>"
        end
    | Emphasis (lvl, cs) =>
        "<emphasis level=\"" ^ emphasisToString lvl ^ "\">" ^ String.concat (List.map nodeToXml cs) ^ "</emphasis>"
    | SayAs {interpretAs, format, text} =>
        let
          val fAttr = case format of SOME f => " format=\"" ^ escapeXmlText f ^ "\"" | NONE => ""
        in
          "<say-as interpret-as=\"" ^ escapeXmlText (sayAsKindToString interpretAs) ^ "\"" ^ fAttr ^ ">"
          ^ escapeXmlText text ^ "</say-as>"
        end
    | Phoneme {alphabet, ph, text} =>
        let
          val alph = case alphabet of IpaAlphabet => "ipa" | XSampaAlphabet => "x-sampa"
        in
          "<phoneme alphabet=\"" ^ alph ^ "\" ph=\"" ^ escapeXmlText ph ^ "\">" ^ escapeXmlText text ^ "</phoneme>"
        end
    | Sub {alias, text} =>
        "<sub alias=\"" ^ escapeXmlText alias ^ "\">" ^ escapeXmlText text ^ "</sub>"
    | Voice ({name, gender, language, age}, cs) =>
        let
          val a1 = case name of SOME s => " name=\"" ^ escapeXmlText s ^ "\"" | NONE => ""
          val a2 = case gender of SOME s => " gender=\"" ^ escapeXmlText s ^ "\"" | NONE => ""
          val a3 = case language of SOME s => " xml:lang=\"" ^ escapeXmlText s ^ "\"" | NONE => ""
          val a4 = case age of SOME n => " age=\"" ^ fmtIntAscii (Int.max (0, n)) ^ "\"" | NONE => ""
        in
          "<voice" ^ a1 ^ a2 ^ a3 ^ a4 ^ ">" ^ String.concat (List.map nodeToXml cs) ^ "</voice>"
        end

  fun toXml (doc : document) : string =
    let
      val lAttr = case #lang doc of SOME l => " xml:lang=\"" ^ escapeXmlText l ^ "\"" | NONE => ""
    in
      "<speak version=\"" ^ escapeXmlText (#version doc) ^ "\"" ^ lAttr ^ ">"
      ^ String.concat (List.map nodeToXml (#nodes doc))
      ^ "</speak>"
    end

  fun strengthToMs (st : break_strength) : int =
    case st of
      BreakNone => 0
    | XWeak => 80
    | Weak => 160
    | Medium => 300
    | Strong => 550
    | XStrong => 850

  fun mergeProsody (p : prosody_state, attrs : prosody_attrs) : prosody_state =
    {
      rate =
        case #rate attrs of
          SOME r => pRate (#rate p * r)
        | NONE => #rate p,
      pitchSemitones =
        case #pitchSemitones attrs of
          SOME st => #pitchSemitones p + st
        | NONE => #pitchSemitones p,
      pitchHz =
        case #pitchHz attrs of
          SOME hz => SOME hz
        | NONE => #pitchHz p,
      volumeDb =
        case #volumeDb attrs of
          SOME db => #volumeDb p + db
        | NONE => #volumeDb p,
      emphasis = #emphasis p,
      voice = #voice p
    }
  and pRate r = Real.max (0.2, Real.min (5.0, r))

  fun flatten (doc : document) : segment list =
    let
      val initProsody : prosody_state = {
        rate = 1.0,
        pitchSemitones = 0.0,
        pitchHz = NONE,
        volumeDb = 0.0,
        emphasis = EmphNone,
        voice = NONE
      }

      fun walkList (ns : node list, st : prosody_state, acc : segment list) : segment list =
        List.foldl (fn (n, a) => walk (n, st, a)) acc ns

      and walk (n : node, st : prosody_state, acc : segment list) : segment list =
        case n of
          TextNode txt =>
            if trimStr txt = "" then acc
            else TextSegment {text = txt, prosody = st} :: acc
        | Paragraph cs =>
            let val acc1 = walkList (cs, st, acc)
            in PauseSegment {durationMs = 350} :: acc1 end
        | Sentence cs =>
            let val acc1 = walkList (cs, st, acc)
            in PauseSegment {durationMs = 180} :: acc1 end
        | Break {timeMs, strength} =>
            let
              val ms =
                case timeMs of
                  SOME t => t
                | NONE =>
                    case strength of
                      SOME s => strengthToMs s
                    | NONE => 300
            in
              PauseSegment {durationMs = ms} :: acc
            end
        | Prosody (attrs, cs) =>
            walkList (cs, mergeProsody (st, attrs), acc)
        | Emphasis (lvl, cs) =>
            let
              val (rateMul, pitchDelta, volDelta) =
                case lvl of
                  EmphStrong => (0.90, 2.5, 3.0)
                | EmphModerate => (0.95, 1.5, 1.5)
                | EmphReduced => (1.05, ~1.0, ~2.0)
                | EmphNone => (1.0, 0.0, 0.0)
              val st' : prosody_state = {
                rate = pRate (#rate st * rateMul),
                pitchSemitones = #pitchSemitones st + pitchDelta,
                pitchHz = #pitchHz st,
                volumeDb = #volumeDb st + volDelta,
                emphasis = lvl,
                voice = #voice st
              }
            in
              walkList (cs, st', acc)
            end
        | SayAs {interpretAs, text, ...} =>
            let val expanded = sayAsToText (interpretAs, text)
            in
              if trimStr expanded = "" then acc
              else TextSegment {text = expanded, prosody = st} :: acc
            end
        | Phoneme {alphabet, ph, ...} =>
            let
              val ps =
                case alphabet of
                  IpaAlphabet => SpeechPhoneme.parseIpa ph
                | XSampaAlphabet => SpeechPhoneme.parseXsampa ph
            in
              PhonemeSegment {phonemes = ps, prosody = st} :: acc
            end
        | Sub {alias, ...} =>
            if trimStr alias = "" then acc
            else TextSegment {text = alias, prosody = st} :: acc
        | Voice (v, cs) =>
            let
              val st' : prosody_state = {
                rate = #rate st,
                pitchSemitones = #pitchSemitones st,
                pitchHz = #pitchHz st,
                volumeDb = #volumeDb st,
                emphasis = #emphasis st,
                voice = SOME v
              }
            in
              walkList (cs, st', acc)
            end
    in
      List.rev (walkList (#nodes doc, initProsody, []))
    end
end
