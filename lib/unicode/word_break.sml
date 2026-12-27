(* Word boundaries (UAX #29): the rules WB1 to WB999 of Unicode Standard
   Annex #29, over the properties of lib/unicode/word_break_data.sml. *)

(* Implements: WORD_BREAK *)
structure WordBreak :> WORD_BREAK =
struct
  structure D = UnicodeWordBreakData

  val version = D.version

  datatype property =
      Other
    | CR
    | LF
    | Newline
    | Extend
    | ZWJ
    | Regional_Indicator
    | Format
    | Katakana
    | Hebrew_Letter
    | ALetter
    | Single_Quote
    | Double_Quote
    | MidNumLet
    | MidLetter
    | MidNum
    | Numeric
    | ExtendNumLet
    | WSegSpace

  (* Property codes matching UnicodeWordBreakData (WB in unicode-config.json). *)
  val pOther = 0
  val pCR = 1
  val pLF = 2
  val pNewline = 3
  val pExtend = 4
  val pZWJ = 5
  val pRI = 6
  val pFormat = 7
  val pKatakana = 8
  val pHebrew = 9
  val pALetter = 10
  val pSingleQuote = 11
  val pDoubleQuote = 12
  val pMidNumLet = 13
  val pMidLetter = 14
  val pMidNum = 15
  val pNumeric = 16
  val pExtendNumLet = 17
  val pWSegSpace = 18

  val propVec : property vector = Vector.fromList [
    Other, CR, LF, Newline, Extend, ZWJ, Regional_Indicator,
    Format, Katakana, Hebrew_Letter, ALetter, Single_Quote,
    Double_Quote, MidNumLet, MidLetter, MidNum, Numeric,
    ExtendNumLet, WSegSpace
  ]

  fun lookup (v : int vector) c =
    let
      fun go (lo, hi) =
        if lo >= hi then 0
        else
          let val m = (lo + hi) div 2
          in
            if c < Vector.sub (v, 3 * m) then go (lo, m)
            else if c > Vector.sub (v, 3 * m + 1) then go (m + 1, hi)
            else Vector.sub (v, 3 * m + 2)
          end
    in
      go (0, Vector.length v div 3)
    end

  fun propCode c =
    if c < 0 orelse c > 0x10FFFF then pOther
    else if c < 0x100 then Char.ord (String.sub (D.latin1, c)) - 48
    else lookup (D.wordBreak ()) c

  fun property c = Vector.sub (propVec, propCode c)

  fun isExtPict c =
    c >= 0x80 andalso
    let
      val v = D.pictographic ()
      fun go (lo, hi) =
        if lo >= hi then false
        else
          let val m = (lo + hi) div 2
          in
            if c < Vector.sub (v, 2 * m) then go (lo, m)
            else if c > Vector.sub (v, 2 * m + 1) then go (m + 1, hi)
            else true
          end
    in
      go (0, Vector.length v div 2)
    end

  fun isIgnore p = p = pExtend orelse p = pFormat orelse p = pZWJ
  fun isParaSep p = p = pNewline orelse p = pCR orelse p = pLF
  fun isAHLetter p = p = pALetter orelse p = pHebrew
  fun isMidNumLetQ p = p = pMidNumLet orelse p = pSingleQuote

  fun next (s, i) =
    let
      val n = String.size s

      (* Next non-ignored property starting at byte offset pos. *)
      fun nextNonIgn pos =
        if pos >= n then NONE
        else
          case Utf8.decode (s, pos) of
            NONE => NONE
          | SOME (d, m) =>
              let val p = propCode d
              in if isIgnore p then nextNonIgn (pos + m) else SOME p end

      (* Scan forward from j; state:
         prevRaw: raw property of immediately preceding code point
         eff: effective property after WB4 absorption
         beforeEff: effective property before `eff` (or ~1 if none)
         riOdd: parity of consecutive non-ignored RI ending at eff *)
      fun go (j, prevRaw, eff, beforeEff, riOdd) =
        if j >= n then n
        else
          case Utf8.decode (s, j) of
            NONE => j
          | SOME (d, m) =>
              let val r = propCode d
              in
                if prevRaw = pCR andalso r = pLF then                       (* WB3 *)
                  go (j + m, r, r, eff, false)
                else if isParaSep prevRaw orelse isParaSep r then j         (* WB3a, WB3b *)
                else if prevRaw = pZWJ andalso isExtPict d then             (* WB3c *)
                  go (j + m, r, r, eff, r = pRI andalso not riOdd)
                else if prevRaw = pWSegSpace andalso r = pWSegSpace then    (* WB3d *)
                  go (j + m, r, r, eff, false)
                else if isIgnore r then                                     (* WB4 *)
                  go (j + m, r, eff, beforeEff, riOdd)
                else
                  let
                    val keep =
                      if isAHLetter eff andalso isAHLetter r then true      (* WB5 *)
                      else if isAHLetter eff
                              andalso (r = pMidLetter orelse isMidNumLetQ r)
                              andalso (case nextNonIgn (j + m) of
                                         SOME nx => isAHLetter nx
                                       | NONE => false) then true         (* WB6 *)
                      else if (eff = pMidLetter orelse isMidNumLetQ eff)
                              andalso isAHLetter r
                              andalso isAHLetter beforeEff then true        (* WB7 *)
                      else if eff = pHebrew andalso r = pSingleQuote then true (* WB7a *)
                      else if eff = pHebrew andalso r = pDoubleQuote
                              andalso (case nextNonIgn (j + m) of
                                         SOME nx => nx = pHebrew
                                       | NONE => false) then true         (* WB7b *)
                      else if eff = pDoubleQuote andalso r = pHebrew
                              andalso beforeEff = pHebrew then true         (* WB7c *)
                      else if eff = pNumeric andalso r = pNumeric then true (* WB8 *)
                      else if isAHLetter eff andalso r = pNumeric then true (* WB9 *)
                      else if eff = pNumeric andalso isAHLetter r then true (* WB10 *)
                      else if (eff = pMidNum orelse isMidNumLetQ eff)
                              andalso r = pNumeric
                              andalso beforeEff = pNumeric then true        (* WB11 *)
                      else if eff = pNumeric
                              andalso (r = pMidNum orelse isMidNumLetQ r)
                              andalso (case nextNonIgn (j + m) of
                                         SOME nx => nx = pNumeric
                                       | NONE => false) then true         (* WB12 *)
                      else if eff = pKatakana andalso r = pKatakana then true (* WB13 *)
                      else if (isAHLetter eff orelse eff = pNumeric
                               orelse eff = pKatakana orelse eff = pExtendNumLet)
                              andalso r = pExtendNumLet then true           (* WB13a *)
                      else if eff = pExtendNumLet
                              andalso (isAHLetter r orelse r = pNumeric
                                       orelse r = pKatakana) then true      (* WB13b *)
                      else if eff = pRI andalso r = pRI then riOdd          (* WB15, WB16 *)
                      else false                                            (* WB999 *)
                  in
                    if keep then
                      go (j + m, r, r, eff, eff = pRI andalso r = pRI andalso not riOdd
                                            orelse (eff <> pRI andalso r = pRI))
                    else j
                  end
              end
    in
      if i < 0 orelse i >= n then raise Subscript
      else
        case Utf8.decode (s, i) of
          NONE => i + #2 (Utf8.next (s, i))
        | SOME (c0, k0) =>
            let val p0 = propCode c0
            in go (i + k0, p0, p0, ~1, p0 = pRI) end
    end

  fun boundaries s =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then rev acc
        else let val j = next (s, i) in go (j, j :: acc) end
    in
      if n = 0 then [] else go (0, [0])
    end

  fun segments s =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then rev acc
        else let val j = next (s, i) in go (j, String.substring (s, i, j - i) :: acc) end
    in
      go (0, [])
    end

  fun hasWordContent (s, i, j) =
    let
      fun go k =
        if k >= j then false
        else
          case Utf8.decode (s, k) of
            NONE => false
          | SOME (c, m) =>
              let val p = propCode c
              in
                if p = pALetter orelse p = pHebrew orelse p = pNumeric orelse p = pKatakana then
                  true
                else
                  case CodePoint.major (CodePoint.category c) of
                    CodePoint.Letter => true
                  | CodePoint.Number => true
                  | _ => go (k + m)
              end
    in
      go i
    end

  fun words s =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then rev acc
        else
          let
            val j = next (s, i)
            val acc' =
              if hasWordContent (s, i, j) then (i, j, String.substring (s, i, j - i)) :: acc
              else acc
          in
            go (j, acc')
          end
    in
      go (0, [])
    end
end
