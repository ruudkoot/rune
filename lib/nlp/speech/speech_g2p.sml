(* Grapheme-to-phoneme conversion (CMUdict + NRL/Elovitz English LTS rules)
   and spoken-form text normalization.

   Implements: SPEECH_G2P *)
structure SpeechG2p :> SPEECH_G2P =
struct
  type lexicon = SpeechPhoneme.phoneme list StringMap.map

  val emptyLexicon : lexicon = StringMap.empty

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cell = ref NONE
    in
      fn () =>
        case !cell of
          SOME v => v
        | NONE => let val v = build () in cell := SOME v; v end
    end

  fun cleanWordKey (w : string) : string =
    String.map Char.toUpper w

  fun stripVariantTag (w : string) : string * bool =
    let
      val n = String.size w
    in
      if n >= 4 andalso String.sub (w, n - 1) = #")" then
        let
          fun findOpen i =
            if i < 0 then NONE
            else if String.sub (w, i) = #"(" then SOME i
            else if Char.isDigit (String.sub (w, i)) then findOpen (i - 1)
            else NONE
        in
          case findOpen (n - 2) of
            SOME idx =>
              if idx > 0 andalso idx < n - 2 then
                (String.substring (w, 0, idx), true)
              else (w, false)
          | NONE => (w, false)
        end
      else (w, false)
    end

  val defaultLexicon : unit -> lexicon =
    once (fn () =>
      let
        val entries = SpeechG2pData.loadExceptions ()
      in
        List.foldl (fn ((word, arpaStr), m) =>
          StringMap.insert (m, cleanWordKey word, SpeechPhoneme.parseArpaString arpaStr))
          StringMap.empty entries
      end)

  fun stripBom (s : string) : string =
    if String.size s >= 3
       andalso String.sub (s, 0) = #"\239"
       andalso String.sub (s, 1) = #"\187"
       andalso String.sub (s, 2) = #"\191"
    then String.extract (s, 3, NONE)
    else s

  fun loadCmudictString (text : string) : lexicon =
    let
      val () = SpeechLimits.checkCapInf ("cmudictBytes", #maxModelBytes SpeechLimits.default,
        IntInf.fromInt (String.size text))
      val lines = String.fields (fn c => c = #"\n" orelse c = #"\r") (stripBom text)
      fun stripInlineComment (toks : string list) : string list =
        case toks of
          [] => []
        | t :: rest =>
            if String.isPrefix "#" t orelse String.isPrefix ";;;" t then []
            else t :: stripInlineComment rest

      fun step (line : string, m : lexicon) : lexicon =
        let
          val trimmed =
            let
              val ss = Substring.full line
              val ss1 = Substring.dropl Char.isSpace ss
              val ss2 = Substring.dropr Char.isSpace ss1
            in
              Substring.string ss2
            end
        in
          if trimmed = "" orelse String.isPrefix ";;;" trimmed orelse String.isPrefix "#" trimmed then m
          else
            case String.tokens Char.isSpace trimmed of
              [] => m
            | rawWord :: rest =>
                let
                  val arpaToks = stripInlineComment rest
                in
                  if null arpaToks then m
                  else
                    let
                      val (baseWord, isVariant) = stripVariantTag rawWord
                      val key = cleanWordKey baseWord
                    in
                      if isVariant andalso Option.isSome (StringMap.find (m, key)) then m
                      else StringMap.insert (m, key, SpeechPhoneme.parseArpa arpaToks)
                    end
                end
        end
    in
      List.foldl step StringMap.empty lines
    end

  fun loadCmudict (path : string) : lexicon =
    let
      val text =
        FileIo.readTextBounded (#maxModelBytes SpeechLimits.default, path)
        handle FileIo.FileTooLarge _ =>
                 SpeechError.fail (SpeechError.LimitExceeded, "CMUdict file exceeds maxModelBytes: " ^ path)
             | IO.Io {name, ...} =>
                 SpeechError.fail (SpeechError.ModelFormat, "failed to read CMUdict file: " ^ name)
    in
      loadCmudictString text
    end

  fun mergeLexicons (base : lexicon, extra : lexicon) : lexicon =
    StringMap.foldli (fn (k, v, m) => StringMap.insert (m, k, v)) base extra

  fun lookupLexicon (lex : lexicon) (word : string) : SpeechPhoneme.phoneme list option =
    StringMap.find (lex, cleanWordKey word)

  (* ---- NRL / Elovitz (1976) Letter-to-Sound Rule Matcher ---- *)

  fun isVowelChar (c : char) : bool =
    c = #"A" orelse c = #"E" orelse c = #"I" orelse c = #"O" orelse c = #"U" orelse c = #"Y"

  fun isConsChar (c : char) : bool =
    c >= #"A" andalso c <= #"Z" andalso not (isVowelChar c)

  fun isVoicedChar (c : char) : bool =
    c = #"B" orelse c = #"D" orelse c = #"G" orelse c = #"J" orelse c = #"L"
    orelse c = #"M" orelse c = #"N" orelse c = #"R" orelse c = #"V" orelse c = #"W" orelse c = #"Z"

  fun isFrontVowel (c : char) : bool =
    c = #"E" orelse c = #"I" orelse c = #"Y"

  val rulesTable : (SpeechG2pData.rule list) Array.array =
    let
      val arr = Array.array (26, [])
      val () =
        List.app (fn (ch, rs) =>
          let val idx = Char.ord ch - Char.ord #"A"
          in
            if idx >= 0 andalso idx < 26 then Array.update (arr, idx, rs) else ()
          end) (SpeechG2pData.loadRules ())
    in
      arr
    end

  fun matchRight (w : string, pos : int, pat : string, pi : int) : bool =
    let
      val wn = String.size w
      val pn = String.size pat
    in
      if pi >= pn then true
      else
        let val pc = String.sub (pat, pi)
        in
          case pc of
            #"#" => (* 1+ vowels *)
              if pos < wn andalso isVowelChar (String.sub (w, pos)) then
                let
                  fun tryEnd k =
                    if matchRight (w, k, pat, pi + 1) then true
                    else if k < wn andalso isVowelChar (String.sub (w, k)) then tryEnd (k + 1)
                    else false
                in
                  tryEnd (pos + 1)
                end
              else false
          | #"*" => (* 1+ consonants *)
              if pos < wn andalso isConsChar (String.sub (w, pos)) then
                let
                  fun tryEnd k =
                    if matchRight (w, k, pat, pi + 1) then true
                    else if k < wn andalso isConsChar (String.sub (w, k)) then tryEnd (k + 1)
                    else false
                in
                  tryEnd (pos + 1)
                end
              else false
          | #":" => (* 0+ consonants *)
              let
                fun tryEnd k =
                  if matchRight (w, k, pat, pi + 1) then true
                  else if k < wn andalso isConsChar (String.sub (w, k)) then tryEnd (k + 1)
                  else false
              in
                tryEnd pos
              end
          | #"^" => (* 1 consonant *)
              pos < wn andalso isConsChar (String.sub (w, pos)) andalso matchRight (w, pos + 1, pat, pi + 1)
          | #"+" => (* front vowel E/I/Y *)
              pos < wn andalso isFrontVowel (String.sub (w, pos)) andalso matchRight (w, pos + 1, pat, pi + 1)
          | #"." => (* voiced consonant *)
              pos < wn andalso isVoicedChar (String.sub (w, pos)) andalso matchRight (w, pos + 1, pat, pi + 1)
          | #"$" => (* 1 consonant followed by E or I *)
              pos + 1 < wn andalso isConsChar (String.sub (w, pos))
              andalso (String.sub (w, pos + 1) = #"E" orelse String.sub (w, pos + 1) = #"I")
              andalso matchRight (w, pos + 2, pat, pi + 1)
          | #"@" => (* T S R D L Z N J TH CH SH *)
              (if pos + 1 < wn andalso
                  (String.substring (w, pos, 2) = "TH"
                   orelse String.substring (w, pos, 2) = "CH"
                   orelse String.substring (w, pos, 2) = "SH")
                  andalso matchRight (w, pos + 2, pat, pi + 1)
               then true
               else if pos < wn then
                 let val c = String.sub (w, pos)
                 in
                   (c = #"T" orelse c = #"S" orelse c = #"R" orelse c = #"D"
                    orelse c = #"L" orelse c = #"Z" orelse c = #"N" orelse c = #"J")
                   andalso matchRight (w, pos + 1, pat, pi + 1)
                 end
               else false)
          | #"&" => (* sibilant S C G Z X J CH SH *)
              (if pos + 1 < wn andalso
                  (String.substring (w, pos, 2) = "CH" orelse String.substring (w, pos, 2) = "SH")
                  andalso matchRight (w, pos + 2, pat, pi + 1)
               then true
               else if pos < wn then
                 let val c = String.sub (w, pos)
                 in
                   (c = #"S" orelse c = #"C" orelse c = #"G" orelse c = #"Z"
                    orelse c = #"X" orelse c = #"J")
                   andalso matchRight (w, pos + 1, pat, pi + 1)
                 end
               else false)
          | #"%" => (* suffix ER E ES ED ING ELY *)
              let
                fun trySuf s =
                  let val sl = String.size s
                  in
                    pos + sl <= wn andalso String.substring (w, pos, sl) = s
                    andalso matchRight (w, pos + sl, pat, pi + 1)
                  end
              in
                trySuf "ING" orelse trySuf "ELY" orelse trySuf "ER"
                orelse trySuf "ES" orelse trySuf "ED" orelse trySuf "E"
              end
          | _ =>
              pos < wn andalso String.sub (w, pos) = pc andalso matchRight (w, pos + 1, pat, pi + 1)
        end
    end

  fun matchLeft (w : string, pos : int, pat : string, pi : int) : bool =
    if pi < 0 then true
    else
      let val pc = String.sub (pat, pi)
      in
        case pc of
          #"#" => (* 1+ vowels leftward *)
            if pos >= 0 andalso isVowelChar (String.sub (w, pos)) then
              let
                fun tryStart k =
                  if matchLeft (w, k, pat, pi - 1) then true
                  else if k >= 0 andalso isVowelChar (String.sub (w, k)) then tryStart (k - 1)
                  else false
              in
                tryStart (pos - 1)
              end
            else false
        | #"*" => (* 1+ consonants leftward *)
            if pos >= 0 andalso isConsChar (String.sub (w, pos)) then
              let
                fun tryStart k =
                  if matchLeft (w, k, pat, pi - 1) then true
                  else if k >= 0 andalso isConsChar (String.sub (w, k)) then tryStart (k - 1)
                  else false
              in
                tryStart (pos - 1)
              end
            else false
        | #":" => (* 0+ consonants leftward *)
            let
              fun tryStart k =
                if matchLeft (w, k, pat, pi - 1) then true
                else if k >= 0 andalso isConsChar (String.sub (w, k)) then tryStart (k - 1)
                else false
            in
              tryStart pos
            end
        | #"^" =>
            pos >= 0 andalso isConsChar (String.sub (w, pos)) andalso matchLeft (w, pos - 1, pat, pi - 1)
        | #"+" =>
            pos >= 0 andalso isFrontVowel (String.sub (w, pos)) andalso matchLeft (w, pos - 1, pat, pi - 1)
        | #"." =>
            pos >= 0 andalso isVoicedChar (String.sub (w, pos)) andalso matchLeft (w, pos - 1, pat, pi - 1)
        | #"&" =>
            (if pos >= 1 andalso
                (String.substring (w, pos - 1, 2) = "CH" orelse String.substring (w, pos - 1, 2) = "SH")
                andalso matchLeft (w, pos - 2, pat, pi - 1)
             then true
             else if pos >= 0 then
               let val c = String.sub (w, pos)
               in
                 (c = #"S" orelse c = #"C" orelse c = #"G" orelse c = #"Z"
                  orelse c = #"X" orelse c = #"J")
                 andalso matchLeft (w, pos - 1, pat, pi - 1)
               end
             else false)
        | #"@" =>
            (if pos >= 1 andalso
                (String.substring (w, pos - 1, 2) = "TH"
                 orelse String.substring (w, pos - 1, 2) = "CH"
                 orelse String.substring (w, pos - 1, 2) = "SH")
                andalso matchLeft (w, pos - 2, pat, pi - 1)
             then true
             else if pos >= 0 then
               let val c = String.sub (w, pos)
               in
                 (c = #"T" orelse c = #"S" orelse c = #"R" orelse c = #"D"
                  orelse c = #"L" orelse c = #"Z" orelse c = #"N" orelse c = #"J")
                 andalso matchLeft (w, pos - 1, pat, pi - 1)
               end
             else false)
        | _ =>
            pos >= 0 andalso String.sub (w, pos) = pc andalso matchLeft (w, pos - 1, pat, pi - 1)
      end

  fun hasQuantifier (pat : string) : bool =
    CharVector.exists (fn c => c = #"#" orelse c = #"*" orelse c = #":") pat

  fun matchRightMemo (w : string, pos0 : int, pat : string) : bool =
    let
      val wn = String.size w
      val pn = String.size pat
    in
      if pn = 0 then true
      else if wn <= 24 orelse not (hasQuantifier pat) then matchRight (w, pos0, pat, 0)
      else
        let
          val cols = pn + 1
          val failed = Array.array ((wn + 1) * cols, false)
          fun go (pos : int, pi : int) : bool =
            if pi >= pn then true
            else if pos < 0 orelse pos > wn then false
            else
              let val idx = pos * cols + pi
              in
                if Array.sub (failed, idx) then false
                else
                  let
                    val pc = String.sub (pat, pi)
                    val ok =
                      case pc of
                        #"#" =>
                          if pos < wn andalso isVowelChar (String.sub (w, pos)) then
                            let
                              fun tryEnd k =
                                if go (k, pi + 1) then true
                                else if k < wn andalso isVowelChar (String.sub (w, k)) then tryEnd (k + 1)
                                else false
                            in tryEnd (pos + 1) end
                          else false
                      | #"*" =>
                          if pos < wn andalso isConsChar (String.sub (w, pos)) then
                            let
                              fun tryEnd k =
                                if go (k, pi + 1) then true
                                else if k < wn andalso isConsChar (String.sub (w, k)) then tryEnd (k + 1)
                                else false
                            in tryEnd (pos + 1) end
                          else false
                      | #":" =>
                          let
                            fun tryEnd k =
                              if go (k, pi + 1) then true
                              else if k < wn andalso isConsChar (String.sub (w, k)) then tryEnd (k + 1)
                              else false
                          in tryEnd pos end
                      | #"^" =>
                          pos < wn andalso isConsChar (String.sub (w, pos)) andalso go (pos + 1, pi + 1)
                      | #"+" =>
                          pos < wn andalso isFrontVowel (String.sub (w, pos)) andalso go (pos + 1, pi + 1)
                      | #"." =>
                          pos < wn andalso isVoicedChar (String.sub (w, pos)) andalso go (pos + 1, pi + 1)
                      | #"$" =>
                          pos + 1 < wn andalso isConsChar (String.sub (w, pos))
                          andalso (String.sub (w, pos + 1) = #"E" orelse String.sub (w, pos + 1) = #"I")
                          andalso go (pos + 2, pi + 1)
                      | #"@" =>
                          (if pos + 1 < wn andalso
                              (String.substring (w, pos, 2) = "TH"
                               orelse String.substring (w, pos, 2) = "CH"
                               orelse String.substring (w, pos, 2) = "SH")
                              andalso go (pos + 2, pi + 1)
                           then true
                           else if pos < wn then
                             let val c = String.sub (w, pos)
                             in
                               (c = #"T" orelse c = #"S" orelse c = #"R" orelse c = #"D"
                                orelse c = #"L" orelse c = #"Z" orelse c = #"N" orelse c = #"J")
                               andalso go (pos + 1, pi + 1)
                             end
                           else false)
                      | #"&" =>
                          (if pos + 1 < wn andalso
                              (String.substring (w, pos, 2) = "CH" orelse String.substring (w, pos, 2) = "SH")
                              andalso go (pos + 2, pi + 1)
                           then true
                           else if pos < wn then
                             let val c = String.sub (w, pos)
                             in
                               (c = #"S" orelse c = #"C" orelse c = #"G" orelse c = #"Z"
                                orelse c = #"X" orelse c = #"J")
                               andalso go (pos + 1, pi + 1)
                             end
                           else false)
                      | #"%" =>
                          let
                            fun trySuf s =
                              let val sl = String.size s
                              in
                                pos + sl <= wn andalso String.substring (w, pos, sl) = s
                                andalso go (pos + sl, pi + 1)
                              end
                          in
                            trySuf "ING" orelse trySuf "ELY" orelse trySuf "ER"
                            orelse trySuf "ES" orelse trySuf "ED" orelse trySuf "E"
                          end
                      | _ =>
                          pos < wn andalso String.sub (w, pos) = pc andalso go (pos + 1, pi + 1)
                  in
                    if not ok then Array.update (failed, idx, true) else ();
                    ok
                  end
              end
        in
          go (pos0, 0)
        end
    end

  fun matchLeftMemo (w : string, pos0 : int, pat : string) : bool =
    let
      val wn = String.size w
      val pn = String.size pat
    in
      if pn = 0 then true
      else if wn <= 24 orelse not (hasQuantifier pat) then matchLeft (w, pos0, pat, pn - 1)
      else
        let
          val cols = pn + 1
          val failed = Array.array ((wn + 1) * cols, false)
          fun go (pos : int, pi : int) : bool =
            if pi < 0 then true
            else if pos < ~1 orelse pos >= wn then false
            else
              let val idx = (pos + 1) * cols + pi
              in
                if Array.sub (failed, idx) then false
                else
                  let
                    val pc = String.sub (pat, pi)
                    val ok =
                      case pc of
                        #"#" =>
                          if pos >= 0 andalso isVowelChar (String.sub (w, pos)) then
                            let
                              fun tryStart k =
                                if go (k, pi - 1) then true
                                else if k >= 0 andalso isVowelChar (String.sub (w, k)) then tryStart (k - 1)
                                else false
                            in tryStart (pos - 1) end
                          else false
                      | #"*" =>
                          if pos >= 0 andalso isConsChar (String.sub (w, pos)) then
                            let
                              fun tryStart k =
                                if go (k, pi - 1) then true
                                else if k >= 0 andalso isConsChar (String.sub (w, k)) then tryStart (k - 1)
                                else false
                            in tryStart (pos - 1) end
                          else false
                      | #":" =>
                          let
                            fun tryStart k =
                              if go (k, pi - 1) then true
                              else if k >= 0 andalso isConsChar (String.sub (w, k)) then tryStart (k - 1)
                              else false
                          in tryStart pos end
                      | #"^" =>
                          pos >= 0 andalso isConsChar (String.sub (w, pos)) andalso go (pos - 1, pi - 1)
                      | #"+" =>
                          pos >= 0 andalso isFrontVowel (String.sub (w, pos)) andalso go (pos - 1, pi - 1)
                      | #"." =>
                          pos >= 0 andalso isVoicedChar (String.sub (w, pos)) andalso go (pos - 1, pi - 1)
                      | #"&" =>
                          (if pos >= 1 andalso
                              (String.substring (w, pos - 1, 2) = "CH" orelse String.substring (w, pos - 1, 2) = "SH")
                              andalso go (pos - 2, pi - 1)
                           then true
                           else if pos >= 0 then
                             let val c = String.sub (w, pos)
                             in
                               (c = #"S" orelse c = #"C" orelse c = #"G" orelse c = #"Z"
                                orelse c = #"X" orelse c = #"J")
                               andalso go (pos - 1, pi - 1)
                             end
                           else false)
                      | #"@" =>
                          (if pos >= 1 andalso
                              (String.substring (w, pos - 1, 2) = "TH"
                               orelse String.substring (w, pos - 1, 2) = "CH"
                               orelse String.substring (w, pos - 1, 2) = "SH")
                              andalso go (pos - 2, pi - 1)
                           then true
                           else if pos >= 0 then
                             let val c = String.sub (w, pos)
                             in
                               (c = #"T" orelse c = #"S" orelse c = #"R" orelse c = #"D"
                                orelse c = #"L" orelse c = #"Z" orelse c = #"N" orelse c = #"J")
                               andalso go (pos - 1, pi - 1)
                             end
                           else false)
                      | _ =>
                          pos >= 0 andalso String.sub (w, pos) = pc andalso go (pos - 1, pi - 1)
                  in
                    if not ok then Array.update (failed, idx, true) else ();
                    ok
                  end
              end
        in
          go (pos0, pn - 1)
        end
    end

  fun nrlPredictArpa (upper : string) : string list =
    let
      val w = " " ^ upper ^ " "
      val wn = String.size w
      fun step (i : int, accRev : string list) : string list =
        if i >= wn - 1 then List.rev accRev
        else
          let
            val ch = String.sub (w, i)
            val idx = Char.ord ch - Char.ord #"A"
          in
            if idx < 0 orelse idx >= 26 then
              step (i + 1, accRev)
            else
              let
                val rules = Array.sub (rulesTable, idx)
                fun findRule [] = (1, [])
                  | findRule ((left, mid, right, out) :: rest) =
                      let val ml = String.size mid
                      in
                        if i + ml <= wn - 1
                           andalso String.substring (w, i, ml) = mid
                           andalso matchRightMemo (w, i + ml, right)
                           andalso matchLeftMemo (w, i - 1, left)
                        then (ml, out)
                        else findRule rest
                      end
                val (adv, out) = findRule rules
              in
                step (i + Int.max (1, adv), List.revAppend (out, accRev))
              end
          end

      val raw = step (1, [])
      (* Keep at most one primary stress for multi-syllable LTS words. *)
      fun normalizeStress (syms : string list, seenPrimary : bool) : string list =
        case syms of
          [] => []
        | s :: rest =>
            let val sl = String.size s
            in
              if sl >= 2 andalso String.sub (s, sl - 1) = #"1" then
                if seenPrimary then
                  (String.substring (s, 0, sl - 1) ^ "0") :: normalizeStress (rest, true)
                else
                  s :: normalizeStress (rest, true)
              else
                s :: normalizeStress (rest, seenPrimary)
            end
    in
      normalizeStress (raw, false)
    end

  fun stripOuterPunct (s : string) : string =
    let
      fun isNotWordChar c = not (Char.isAlphaNum c orelse c = #"'")
      val ss = Substring.full s
      val ss1 = Substring.dropl isNotWordChar ss
      val ss2 = Substring.dropr isNotWordChar ss1
    in
      Substring.string ss2
    end

  fun cleanAlphaWord (s : string) : string =
    let
      val ss = Substring.full s
      fun ok c = Char.isAlpha c orelse c = #"'"
      val ss1 = Substring.dropl (fn c => not (ok c)) ss
      val ss2 = Substring.dropr (fn c => not (ok c)) ss1
    in
      String.map Char.toUpper (Substring.string ss2)
    end

  fun wordToPhonemes (lex : lexicon) (word : string) : SpeechPhoneme.phoneme list =
    let
      val key = cleanAlphaWord word
    in
      if key = "" then []
      else
        case StringMap.find (lex, key) of
          SOME ps => ps
        | NONE =>
            (* Check possessive/contracted 'S or plural -S / past -ED / -ING over base word. *)
            if String.isSuffix "'S" key andalso String.size key > 2 then
              let
                val base = String.substring (key, 0, String.size key - 2)
                val basePs = wordToPhonemes lex base
              in
                case List.rev basePs of
                  [] => SpeechPhoneme.parseArpa (nrlPredictArpa key)
                | last :: _ =>
                    let
                      val f = #features last
                      val suf =
                        if #strident f then ["IH0", "Z"]
                        else if #voiced f then ["Z"]
                        else ["S"]
                    in
                      basePs @ SpeechPhoneme.parseArpa suf
                    end
              end
            else if String.isSuffix "S" key andalso String.size key > 3 then
              let val base = String.substring (key, 0, String.size key - 1)
              in
                case StringMap.find (lex, base) of
                  SOME basePs =>
                    (case List.rev basePs of
                      [] => SpeechPhoneme.parseArpa (nrlPredictArpa key)
                    | last :: _ =>
                        let
                          val f = #features last
                          val suf =
                            if #strident f then ["IH0", "Z"]
                            else if #voiced f then ["Z"]
                            else ["S"]
                        in
                          basePs @ SpeechPhoneme.parseArpa suf
                        end)
                | NONE => SpeechPhoneme.parseArpa (nrlPredictArpa key)
              end
            else
              SpeechPhoneme.parseArpa (nrlPredictArpa key)
    end

  (* ---- Spoken-Form Text Normalization ---- *)

  val onesWords = Vector.fromList [
    "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
    "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
    "seventeen", "eighteen", "nineteen"
  ]

  val tensWords = Vector.fromList [
    "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"
  ]

  val ordOnesWords = Vector.fromList [
    "zeroth", "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth",
    "tenth", "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth",
    "seventeenth", "eighteenth", "nineteenth"
  ]

  val ordTensWords = Vector.fromList [
    "", "", "twentieth", "thirtieth", "fortieth", "fiftieth", "sixtieth", "seventieth", "eightieth", "ninetieth"
  ]

  fun under1000 (n : int) : string list =
    if n <= 0 orelse n >= 1000 then []
    else if n < 20 then [Vector.sub (onesWords, n)]
    else if n < 100 then
      let
        val t = Vector.sub (tensWords, n div 10)
        val r = n mod 10
      in
        if r = 0 then [t] else [t, Vector.sub (onesWords, r)]
      end
    else
      let
        val h = Vector.sub (onesWords, n div 100)
        val r = n mod 100
      in
        h :: "hundred" :: under1000 r
      end

  fun allDigits (s : string) : bool =
    s <> "" andalso CharVector.all Char.isDigit s

  fun digitsAsWords (s : string) : string =
    String.concatWith " " (List.map (fn c =>
      let val d = Char.ord c - Char.ord #"0"
      in
        if d >= 0 andalso d <= 9 then Vector.sub (onesWords, d)
        else "zero"
      end) (String.explode s))

  val shortScaleNames : string vector = Vector.fromList [
    "", "thousand", "million", "billion", "trillion",
    "quadrillion", "quintillion", "sextillion", "septillion",
    "octillion", "nonillion", "decillion"
  ]

  val maxNamedNumber : IntInf.int =
    let
      val k = Vector.length shortScaleNames
      fun pow1000 (0, acc) = acc
        | pow1000 (m, acc) = pow1000 (m - 1, IntInf.* (acc, 1000))
    in
      pow1000 (k, 1)
    end

  fun numberToWords (n : IntInf.int) : string =
    if n = 0 then "zero"
    else if n < 0 then "minus " ^ numberToWords (IntInf.~ n)
    else if n >= maxNamedNumber then
      digitsAsWords (IntInf.toString n)
    else
      let
        fun splitChunks (rem : IntInf.int, idx : int, acc : string list) : string list =
          if rem = 0 then acc
          else
            let
              val chunk = IntInf.toInt (IntInf.mod (rem, 1000))
              val rem' = IntInf.div (rem, 1000)
              val acc' =
                if chunk = 0 then acc
                else
                  let
                    val words = under1000 chunk
                    val scaleName = Vector.sub (shortScaleNames, idx)
                    val part = if scaleName = "" then words else words @ [scaleName]
                  in
                    part @ acc
                  end
            in
              splitChunks (rem', idx + 1, acc')
            end
      in
        String.concatWith " " (splitChunks (n, 0, []))
      end

  fun ordinalToWords (n : IntInf.int) : string =
    if n = 0 then "zeroth"
    else if n < 0 then "minus " ^ ordinalToWords (IntInf.~ n)
    else if n >= maxNamedNumber then
      let
        val s = IntInf.toString n
        val len = String.size s
        val prefixDigits = String.substring (s, 0, len - 1)
        val lastDigit = Char.ord (String.sub (s, len - 1)) - Char.ord #"0"
        val lastOrd =
          if lastDigit >= 0 andalso lastDigit <= 9 then Vector.sub (ordOnesWords, lastDigit)
          else "zeroth"
      in
        if prefixDigits = "" then lastOrd
        else digitsAsWords prefixDigits ^ " " ^ lastOrd
      end
    else
      let
        val rem100 = IntInf.toInt (IntInf.mod (n, 100))
        val prefix = IntInf.- (n, IntInf.fromInt rem100)
        val tailWords =
          if rem100 = 0 then []
          else if rem100 < 20 then [Vector.sub (ordOnesWords, rem100)]
          else if rem100 mod 10 = 0 then [Vector.sub (ordTensWords, rem100 div 10)]
          else [Vector.sub (tensWords, rem100 div 10), Vector.sub (ordOnesWords, rem100 mod 10)]
      in
        if prefix = 0 then String.concatWith " " tailWords
        else if rem100 = 0 then numberToWords n ^ "th"
        else numberToWords prefix ^ " " ^ String.concatWith " " tailWords
      end

  fun parseUnsignedIntInf (s : string) : IntInf.int option =
    if allDigits s then IntInf.fromString s else NONE

  fun yearToWords (n : int) : string =
    if n = 2000 then "two thousand"
    else if n > 2000 andalso n < 2010 then "two thousand " ^ numberToWords (IntInf.fromInt (n - 2000))
    else if n mod 100 = 0 then numberToWords (IntInf.fromInt (n div 100)) ^ " hundred"
    else if n mod 100 < 10 then
      numberToWords (IntInf.fromInt (n div 100)) ^ " oh " ^ numberToWords (IntInf.fromInt (n mod 100))
    else
      numberToWords (IntInf.fromInt (n div 100)) ^ " " ^ numberToWords (IntInf.fromInt (n mod 100))

  val abbrevTable : string StringMap.map =
    StringMap.fromList [
      ("dr.", "doctor"),
      ("mr.", "mister"),
      ("mrs.", "missus"),
      ("ms.", "miz"),
      ("prof.", "professor"),
      ("jr.", "junior"),
      ("sr.", "senior"),
      ("st.", "saint"),
      ("ave.", "avenue"),
      ("blvd.", "boulevard"),
      ("vs.", "versus"),
      ("etc.", "et cetera"),
      ("e.g.", "for example"),
      ("i.e.", "that is"),
      ("inc.", "incorporated"),
      ("ltd.", "limited")
    ]

  fun splitTrailingPunct (tok : string) : string * string =
    let
      val n = String.size tok
      fun isTrail c =
        c = #"." orelse c = #"," orelse c = #"!" orelse c = #"?"
        orelse c = #";" orelse c = #":" orelse c = #")" orelse c = #"]" orelse c = #"\""
      fun walk i =
        if i <= 0 then 0
        else if isTrail (String.sub (tok, i - 1)) then walk (i - 1)
        else i
      val cut = walk n
    in
      (String.substring (tok, 0, cut), String.extract (tok, cut, NONE))
    end

  fun splitLeadingPunct (tok : string) : string * string =
    let
      val n = String.size tok
      fun isLead c = c = #"(" orelse c = #"[" orelse c = #"\""
      fun walk i =
        if i >= n then n
        else if isLead (String.sub (tok, i)) then walk (i + 1)
        else i
      val cut = walk 0
    in
      (String.substring (tok, 0, cut), String.extract (tok, cut, NONE))
    end

  fun hasBadCommas (s : string) : bool =
    String.isPrefix "," s orelse String.isSuffix "," s orelse String.isSubstring ",," s

  fun expandCurrency (sym : string, body : string) : string option =
    if hasBadCommas body then NONE
    else
    let
      val (unitSg, unitPl, subSg, subPl) =
        if sym = "$" then ("dollar", "dollars", "cent", "cents")
        else ("unit", "units", "cent", "cents")
      val clean = String.translate (fn #"," => "" | c => String.str c) body
    in
      case String.fields (fn c => c = #".") clean of
        [wholeStr] =>
          (case parseUnsignedIntInf wholeStr of
            SOME w => SOME (numberToWords w ^ " " ^ (if w = 1 then unitSg else unitPl))
          | NONE => NONE)
      | [wholeStr, fracStr] =>
          (case (parseUnsignedIntInf wholeStr, parseUnsignedIntInf fracStr) of
            (SOME w, SOME f) =>
              let
                val wPart = numberToWords w ^ " " ^ (if w = 1 then unitSg else unitPl)
                val fNorm =
                  if String.size fracStr = 1 then IntInf.* (f, 10)
                  else if String.size fracStr > 2 then
                    valOf (parseUnsignedIntInf (String.substring (fracStr, 0, 2)))
                  else f
              in
                if fNorm = 0 then SOME wPart
                else if w = 0 then SOME (numberToWords fNorm ^ " " ^ (if fNorm = 1 then subSg else subPl))
                else SOME (wPart ^ " and " ^ numberToWords fNorm ^ " " ^ (if fNorm = 1 then subSg else subPl))
              end
          | _ => NONE)
      | _ => NONE
    end

  fun expandTime (core : string) : string option =
    case String.fields (fn c => c = #":") core of
      [hStr, mStr] =>
        if String.size hStr >= 1 andalso String.size hStr <= 2 andalso allDigits hStr
           andalso String.size mStr = 2 andalso allDigits mStr
        then
          let
            val h = valOf (Int.fromString hStr)
            val m = valOf (Int.fromString mStr)
          in
            if h >= 0 andalso h <= 23 andalso m >= 0 andalso m <= 59 then
              let
                val hw = numberToWords (IntInf.fromInt h)
              in
                if m = 0 then SOME (hw ^ " o'clock")
                else if m < 10 then SOME (hw ^ " oh " ^ numberToWords (IntInf.fromInt m))
                else SOME (hw ^ " " ^ numberToWords (IntInf.fromInt m))
              end
            else NONE
          end
        else NONE
    | _ => NONE

  fun expandOrdinal (core : string) : string option =
    let
      val lower = String.map Char.toLower core
      val n = String.size lower
    in
      if n >= 3 then
        let
          val numStr = String.substring (lower, 0, n - 2)
          val suf = String.substring (lower, n - 2, 2)
        in
          if (suf = "st" orelse suf = "nd" orelse suf = "rd" orelse suf = "th") andalso allDigits numStr then
            Option.map ordinalToWords (parseUnsignedIntInf numStr)
          else NONE
        end
      else NONE
    end

  fun expandNumberOrDecimal (core : string) : string option =
    let
      val (isNeg, body) =
        if String.isPrefix "-" core andalso String.size core > 1 then
          (true, String.extract (core, 1, NONE))
        else (false, core)
      val prefix = if isNeg then "minus " else ""
      val noCommas = String.translate (fn #"," => "" | c => String.str c) body
      val hasComma = noCommas <> body
    in
      if hasComma andalso hasBadCommas body then NONE
      else
      case String.fields (fn c => c = #".") noCommas of
        [wholeStr] =>
          (case parseUnsignedIntInf wholeStr of
            SOME w =>
              if not isNeg andalso not hasComma andalso String.size wholeStr = 4
                 andalso w >= 1900 andalso w <= 2099
              then SOME (yearToWords (IntInf.toInt w))
              else SOME (prefix ^ numberToWords w)
          | NONE => NONE)
      | [wholeStr, fracStr] =>
          if allDigits wholeStr andalso allDigits fracStr then
            let val w = valOf (parseUnsignedIntInf wholeStr)
            in SOME (prefix ^ numberToWords w ^ " point " ^ digitsAsWords fracStr) end
          else NONE
      | _ => NONE
    end

  fun normalizeToken (tok : string) : string =
    let
      val lowerFull = String.map Char.toLower tok
    in
      case StringMap.find (abbrevTable, lowerFull) of
        SOME expanded => expanded
      | NONE =>
          let
            val (lead, rest0) = splitLeadingPunct tok
            val (core, trail) = splitTrailingPunct rest0
          in
            if core = "" then tok
            else
              let
                val coreLower = String.map Char.toLower core
                val expanded =
                  case StringMap.find (abbrevTable, coreLower) of
                    SOME e => e
                  | NONE =>
                      if String.isPrefix "$" core andalso String.size core > 1 then
                        (case expandCurrency ("$", String.extract (core, 1, NONE)) of
                          SOME e => e
                        | NONE => core)
                      else if String.isSuffix "%" core andalso String.size core > 1 then
                        (case expandNumberOrDecimal (String.substring (core, 0, String.size core - 1)) of
                          SOME e => e ^ " percent"
                        | NONE => core)
                      else
                        case expandTime core of
                          SOME e => e
                        | NONE =>
                            case expandOrdinal core of
                              SOME e => e
                            | NONE =>
                                case expandNumberOrDecimal core of
                                  SOME e => e
                                | NONE => core
              in
                lead ^ expanded ^ trail
              end
          end
    end

  fun normalizeSpoken (text : string) : string =
    let
      val words = String.tokens Char.isSpace text
    in
      String.concatWith " " (List.map normalizeToken words)
    end

  (* ---- Text to Phonemes ---- *)

  fun hasPausePunct (tok : string) : bool =
    let
      val n = String.size tok
    in
      if n = 0 then false
      else
        let val c = String.sub (tok, n - 1)
        in c = #"." orelse c = #"," orelse c = #"!" orelse c = #"?" orelse c = #";" orelse c = #":" end
    end

  fun textToPhonemes (lex : lexicon) (text : string) : SpeechPhoneme.phoneme list =
    let
      val norm = normalizeSpoken text
      val rawToks = String.tokens Char.isSpace norm
      val sil = valOf (SpeechPhoneme.lookupIpa "_")
      fun step (tok : string, accRev : SpeechPhoneme.phoneme list) : SpeechPhoneme.phoneme list =
        let
          val ps = wordToPhonemes lex tok
          val acc' = List.revAppend (ps, accRev)
        in
          if hasPausePunct tok andalso not (null ps) then sil :: acc'
          else acc'
        end
    in
      List.rev (List.foldl step [] rawToks)
    end

  fun wordToIpa lex word = SpeechPhoneme.toIpaString (wordToPhonemes lex word)

  fun textToIpa (lex : lexicon) (text : string) : string =
    let
      val norm = normalizeSpoken text
      val toks = String.tokens Char.isSpace norm
      val parts = List.mapPartial (fn tok =>
        let val ps = wordToPhonemes lex tok
        in if null ps then NONE else SOME (SpeechPhoneme.toIpaString ps) end) toks
    in
      String.concatWith " " parts
    end
end
