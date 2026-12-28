(* MathmlOpDict: W3C MathML 3.0 / MathML Core Operator Dictionary, namedspace
   resolution, and complete Unicode Mathematical Alphanumeric & Arabic
   mathvariant transforms (docs/plans/lib/mathml.md, M2).

   Implements: MATHML_OP_DICT *)
structure MathmlOpDict :> MATHML_OP_DICT =
struct
  datatype form = Prefix | Infix | Postfix

  datatype math_variant =
      Normal | Bold | Italic | BoldItalic | DoubleStruck | BoldFraktur
    | Script | BoldScript | Fraktur | SansSerif | BoldSansSerif
    | SansSerifItalic | SansSerifBoldItalic | Monospace
    | Initial | Tailed | Looped | Stretched

  type entry = {
    operator : string,
    form : form,
    lspace : int,
    rspace : int,
    stretchy : bool,
    symmetric : bool,
    largeop : bool,
    movablelimits : bool,
    accent : bool,
    fence : bool,
    separator : bool
  }

  fun formToInt Prefix = 0 | formToInt Infix = 1 | formToInt Postfix = 2
  fun intToForm 0 = Prefix | intToForm 1 = Infix | intToForm _ = Postfix

  fun decodeRow (opS, fInt, ls, rs, fl) : entry =
    let val w = Word.fromInt fl
    in
      {
        operator = opS,
        form = intToForm fInt,
        lspace = ls,
        rspace = rs,
        stretchy = Word.andb (w, 0w1) <> 0w0,
        symmetric = Word.andb (w, 0w2) <> 0w0,
        largeop = Word.andb (w, 0w4) <> 0w0,
        movablelimits = Word.andb (w, 0w8) <> 0w0,
        accent = Word.andb (w, 0w16) <> 0w0,
        fence = Word.andb (w, 0w32) <> 0w0,
        separator = Word.andb (w, 0w64) <> 0w0
      }
    end

  fun cmpKey ((a, fa), (b, fb)) =
    case String.compare (a, b) of
      EQUAL => Int.compare (fa, fb)
    | ord => ord

  fun lookup (opText : string, f : form) : entry option =
    let
      val tbl = MathmlOpDictData.entries
      val key = (opText, formToInt f)
      fun cmpRow ((s, fi, _, _, _), k) = cmpKey ((s, fi), k)
    in
      Option.map (fn i => decodeRow (Vector.sub (tbl, i)))
        (BinarySearch.find cmpRow (tbl, key))
    end

  fun lookupAny (opText : string) : entry list =
    List.mapPartial (fn f => lookup (opText, f)) [Prefix, Infix, Postfix]

  fun resolve (opText : string, f : form) : entry =
    case lookup (opText, f) of
      SOME e => e
    | NONE =>
        (* W3C MathML 3.0 section 3.2.5.7.2 & MathML Core section 3.2.4.1 fallback order:
           infix, then postfix, then prefix, then default entry (lspace = 5, rspace = 5). *)
        (case lookup (opText, Infix) of
           SOME e => e
         | NONE =>
             (case lookup (opText, Postfix) of
                SOME e => e
              | NONE =>
                  (case lookup (opText, Prefix) of
                     SOME e => e
                   | NONE =>
                       {
                         operator = opText, form = f, lspace = 5, rspace = 5,
                         stretchy = false, symmetric = false, largeop = false,
                         movablelimits = false, accent = false, fence = false, separator = false
                       })))

  fun inferForm {index : int, count : int} : form =
    if count <= 1 then Infix
    else if index = 0 then Prefix
    else if index = count - 1 then Postfix
    else Infix

  fun mathspaceEm (n : int) : real = Real.fromInt n / 18.0

  fun namedSpaceEm (s : string) : real option =
    case s of
      "veryverythinmathspace" => SOME (1.0 / 18.0)
    | "verythinmathspace" => SOME (2.0 / 18.0)
    | "thinmathspace" => SOME (3.0 / 18.0)
    | "mediummathspace" => SOME (4.0 / 18.0)
    | "thickmathspace" => SOME (5.0 / 18.0)
    | "verythickmathspace" => SOME (6.0 / 18.0)
    | "veryverythickmathspace" => SOME (7.0 / 18.0)
    | "negativeveryverythinmathspace" => SOME (~1.0 / 18.0)
    | "negativeverythinmathspace" => SOME (~2.0 / 18.0)
    | "negativethinmathspace" => SOME (~3.0 / 18.0)
    | "negativemediummathspace" => SOME (~4.0 / 18.0)
    | "negativethickmathspace" => SOME (~5.0 / 18.0)
    | "negativeverythickmathspace" => SOME (~6.0 / 18.0)
    | "negativeveryverythickmathspace" => SOME (~7.0 / 18.0)
    | _ => NONE

  fun parseVariant s =
    case s of
      "normal" => SOME Normal
    | "bold" => SOME Bold
    | "italic" => SOME Italic
    | "bold-italic" => SOME BoldItalic
    | "double-struck" => SOME DoubleStruck
    | "bold-fraktur" => SOME BoldFraktur
    | "script" => SOME Script
    | "bold-script" => SOME BoldScript
    | "fraktur" => SOME Fraktur
    | "sans-serif" => SOME SansSerif
    | "bold-sans-serif" => SOME BoldSansSerif
    | "sans-serif-italic" => SOME SansSerifItalic
    | "sans-serif-bold-italic" => SOME SansSerifBoldItalic
    | "monospace" => SOME Monospace
    | "initial" => SOME Initial
    | "tailed" => SOME Tailed
    | "looped" => SOME Looped
    | "stretched" => SOME Stretched
    | _ => NONE

  fun variantToString v =
    case v of
      Normal => "normal" | Bold => "bold" | Italic => "italic"
    | BoldItalic => "bold-italic" | DoubleStruck => "double-struck"
    | BoldFraktur => "bold-fraktur" | Script => "script"
    | BoldScript => "bold-script" | Fraktur => "fraktur"
    | SansSerif => "sans-serif" | BoldSansSerif => "bold-sans-serif"
    | SansSerifItalic => "sans-serif-italic"
    | SansSerifBoldItalic => "sans-serif-bold-italic"
    | Monospace => "monospace" | Initial => "initial"
    | Tailed => "tailed" | Looped => "looped" | Stretched => "stretched"

  (* Exact Unicode UTR #25 / MathML Core Mathematical Alphanumeric Symbols mapping
     including all Unicode BMP letterlike symbol holes, Greek symbols, and
     Arabic Mathematical Alphabetic Symbols (U+1EE00..U+1EEFF). *)
  fun mapGreek (base : int, cp : int) : int option =
    if cp >= 0x0391 andalso cp <= 0x03A9 andalso cp <> 0x03A2 then
      SOME (base + (cp - 0x0391))
    else if cp = 0x03F4 then SOME (base + 17) (* Capital Theta Symbol *)
    else if cp = 0x2207 then SOME (base + 25) (* Nabla *)
    else if cp >= 0x03B1 andalso cp <= 0x03C9 then
      SOME (base + 26 + (cp - 0x03B1))
    else if cp = 0x2202 then SOME (base + 51) (* Partial Differential *)
    else if cp = 0x03F5 then SOME (base + 52) (* Epsilon Symbol *)
    else if cp = 0x03D1 then SOME (base + 53) (* Theta Symbol *)
    else if cp = 0x03F0 then SOME (base + 54) (* Kappa Symbol *)
    else if cp = 0x03D5 then SOME (base + 55) (* Phi Symbol *)
    else if cp = 0x03F1 then SOME (base + 56) (* Rho Symbol *)
    else if cp = 0x03D6 then SOME (base + 57) (* Pi Symbol *)
    else NONE

  fun mapArabicInitial (cp : int) : int =
    case cp of
      0x0628 => 0x1EE21 | 0x062A => 0x1EE35 | 0x062B => 0x1EE36 | 0x062C => 0x1EE22
    | 0x062D => 0x1EE27 | 0x062E => 0x1EE37 | 0x0633 => 0x1EE2E | 0x0634 => 0x1EE34
    | 0x0635 => 0x1EE31 | 0x0636 => 0x1EE39 | 0x0639 => 0x1EE2F | 0x063A => 0x1EE3B
    | 0x0641 => 0x1EE30 | 0x0642 => 0x1EE32 | 0x0643 => 0x1EE2A | 0x0644 => 0x1EE2B
    | 0x0645 => 0x1EE2C | 0x0646 => 0x1EE2D | 0x0647 => 0x1EE24 | 0x064A => 0x1EE29
    | _ => cp

  fun mapArabicTailed (cp : int) : int =
    case cp of
      0x062C => 0x1EE42 | 0x062D => 0x1EE47 | 0x062E => 0x1EE57 | 0x0633 => 0x1EE4E
    | 0x0634 => 0x1EE54 | 0x0635 => 0x1EE51 | 0x0636 => 0x1EE59 | 0x0639 => 0x1EE4F
    | 0x063A => 0x1EE5B | 0x0642 => 0x1EE52 | 0x0644 => 0x1EE4B | 0x0646 => 0x1EE4D
    | 0x064A => 0x1EE49 | 0x066F => 0x1EE5F | 0x06BA => 0x1EE5D
    | _ => cp

  fun mapArabicLooped (cp : int) : int =
    case cp of
      0x0627 => 0x1EE80 | 0x0628 => 0x1EE81 | 0x062A => 0x1EE95 | 0x062B => 0x1EE96
    | 0x062C => 0x1EE82 | 0x062D => 0x1EE87 | 0x062E => 0x1EE97 | 0x062F => 0x1EE83
    | 0x0630 => 0x1EE98 | 0x0631 => 0x1EE93 | 0x0632 => 0x1EE86 | 0x0633 => 0x1EE8E
    | 0x0634 => 0x1EE94 | 0x0635 => 0x1EE91 | 0x0636 => 0x1EE99 | 0x0637 => 0x1EE88
    | 0x0638 => 0x1EE9A | 0x0639 => 0x1EE8F | 0x063A => 0x1EE9B | 0x0641 => 0x1EE90
    | 0x0642 => 0x1EE92 | 0x0644 => 0x1EE8B | 0x0645 => 0x1EE8C | 0x0646 => 0x1EE8D
    | 0x0647 => 0x1EE84 | 0x0648 => 0x1EE85 | 0x064A => 0x1EE89
    | _ => cp

  fun mapArabicStretched (cp : int) : int =
    case cp of
      0x0628 => 0x1EE61 | 0x062A => 0x1EE75 | 0x062B => 0x1EE76 | 0x062C => 0x1EE62
    | 0x062D => 0x1EE67 | 0x062E => 0x1EE77 | 0x0633 => 0x1EE6E | 0x0634 => 0x1EE74
    | 0x0635 => 0x1EE71 | 0x0636 => 0x1EE79 | 0x0637 => 0x1EE68 | 0x0638 => 0x1EE7A
    | 0x0639 => 0x1EE6F | 0x063A => 0x1EE7B | 0x0641 => 0x1EE70 | 0x0642 => 0x1EE72
    | 0x0643 => 0x1EE6A | 0x0645 => 0x1EE6C | 0x0646 => 0x1EE6D | 0x0647 => 0x1EE64
    | 0x064A => 0x1EE69 | 0x066E => 0x1EE7C | 0x06A1 => 0x1EE7E
    | _ => cp

  fun mapArabicDoubleStruck (cp : int) : int =
    case cp of
      0x0628 => 0x1EEA1 | 0x062A => 0x1EEB5 | 0x062B => 0x1EEB6 | 0x062C => 0x1EEA2
    | 0x062D => 0x1EEA7 | 0x062E => 0x1EEB7 | 0x062F => 0x1EEA3 | 0x0630 => 0x1EEB8
    | 0x0631 => 0x1EEB3 | 0x0632 => 0x1EEA6 | 0x0633 => 0x1EEAE | 0x0634 => 0x1EEB4
    | 0x0635 => 0x1EEB1 | 0x0636 => 0x1EEB9 | 0x0637 => 0x1EEA8 | 0x0638 => 0x1EEBA
    | 0x0639 => 0x1EEAF | 0x063A => 0x1EEBB | 0x0641 => 0x1EEB0 | 0x0642 => 0x1EEB2
    | 0x0644 => 0x1EEAB | 0x0645 => 0x1EEAC | 0x0646 => 0x1EEAD | 0x0648 => 0x1EEA5
    | 0x064A => 0x1EEA9
    | _ => cp

  fun transformCodePoint (v : math_variant, cp : int) : int =
    let
      val isUpper = cp >= 0x41 andalso cp <= 0x5A
      val isLower = cp >= 0x61 andalso cp <= 0x7A
      val isDigit = cp >= 0x30 andalso cp <= 0x39
    in
      case v of
        Normal => cp
      | Bold =>
          if isUpper then 0x1D400 + (cp - 0x41)
          else if isLower then 0x1D41A + (cp - 0x61)
          else if isDigit then 0x1D7CE + (cp - 0x30)
          else if cp = 0x03DC then 0x1D7CA (* Digamma *)
          else if cp = 0x03DD then 0x1D7CB
          else Option.getOpt (mapGreek (0x1D6A8, cp), cp)
      | Italic =>
          if isUpper then 0x1D434 + (cp - 0x41)
          else if cp = 0x68 then 0x210E (* Planck constant BMP hole! *)
          else if isLower then 0x1D44E + (cp - 0x61)
          else if cp = 0x0131 then 0x1D6A4 (* dotless i *)
          else if cp = 0x0237 then 0x1D6A5 (* dotless j *)
          else Option.getOpt (mapGreek (0x1D6E2, cp), cp)
      | BoldItalic =>
          if isUpper then 0x1D468 + (cp - 0x41)
          else if isLower then 0x1D482 + (cp - 0x61)
          else Option.getOpt (mapGreek (0x1D71C, cp), cp)
      | Script =>
          if cp = 0x42 then 0x212C (* B *)
          else if cp = 0x45 then 0x2130 (* E *)
          else if cp = 0x46 then 0x2131 (* F *)
          else if cp = 0x48 then 0x210B (* H *)
          else if cp = 0x49 then 0x2110 (* I *)
          else if cp = 0x4C then 0x2112 (* L *)
          else if cp = 0x4D then 0x2133 (* M *)
          else if cp = 0x52 then 0x211B (* R *)
          else if isUpper then 0x1D49C + (cp - 0x41)
          else if cp = 0x65 then 0x212F (* e *)
          else if cp = 0x67 then 0x210A (* g *)
          else if cp = 0x6F then 0x2134 (* o *)
          else if isLower then 0x1D4B6 + (cp - 0x61)
          else cp
      | BoldScript =>
          if isUpper then 0x1D4D0 + (cp - 0x41)
          else if isLower then 0x1D4EA + (cp - 0x61)
          else cp
      | Fraktur =>
          if cp = 0x43 then 0x212D (* C *)
          else if cp = 0x48 then 0x210C (* H *)
          else if cp = 0x49 then 0x2111 (* I *)
          else if cp = 0x52 then 0x211C (* R *)
          else if cp = 0x5A then 0x2128 (* Z *)
          else if isUpper then 0x1D504 + (cp - 0x41)
          else if isLower then 0x1D51E + (cp - 0x61)
          else cp
      | DoubleStruck =>
          if cp = 0x43 then 0x2102 (* C *)
          else if cp = 0x48 then 0x210D (* H *)
          else if cp = 0x4E then 0x2115 (* N *)
          else if cp = 0x50 then 0x2119 (* P *)
          else if cp = 0x51 then 0x211A (* Q *)
          else if cp = 0x52 then 0x211D (* R *)
          else if cp = 0x5A then 0x2124 (* Z *)
          else if isUpper then 0x1D538 + (cp - 0x41)
          else if isLower then 0x1D552 + (cp - 0x61)
          else if isDigit then 0x1D7D8 + (cp - 0x30)
          else mapArabicDoubleStruck cp
      | BoldFraktur =>
          if isUpper then 0x1D56C + (cp - 0x41)
          else if isLower then 0x1D586 + (cp - 0x61)
          else cp
      | SansSerif =>
          if isUpper then 0x1D5A0 + (cp - 0x41)
          else if isLower then 0x1D5BA + (cp - 0x61)
          else if isDigit then 0x1D7E2 + (cp - 0x30)
          else cp
      | BoldSansSerif =>
          if isUpper then 0x1D5D4 + (cp - 0x41)
          else if isLower then 0x1D5EE + (cp - 0x61)
          else if isDigit then 0x1D7EC + (cp - 0x30)
          else Option.getOpt (mapGreek (0x1D756, cp), cp)
      | SansSerifItalic =>
          if isUpper then 0x1D608 + (cp - 0x41)
          else if isLower then 0x1D622 + (cp - 0x61)
          else cp
      | SansSerifBoldItalic =>
          if isUpper then 0x1D63C + (cp - 0x41)
          else if isLower then 0x1D656 + (cp - 0x61)
          else Option.getOpt (mapGreek (0x1D790, cp), cp)
      | Monospace =>
          if isUpper then 0x1D670 + (cp - 0x41)
          else if isLower then 0x1D68A + (cp - 0x61)
          else if isDigit then 0x1D7F6 + (cp - 0x30)
          else cp
      | Initial => mapArabicInitial cp
      | Tailed => mapArabicTailed cp
      | Looped => mapArabicLooped cp
      | Stretched => mapArabicStretched cp
    end

  fun applyVariant (v : math_variant, text : string) : string =
    case v of
      Normal => text
    | _ =>
        let
          val n = String.size text
          val buf = CharBuf.new (n + 8)
          fun lp i =
            if i >= n then CharBuf.toString buf
            else
              case Utf8.decode (text, i) of
                NONE => (CharBuf.pushChar (buf, String.sub (text, i)); lp (i + 1))
              | SOME (cp, len) =>
                  let val cp' = transformCodePoint (v, cp)
                  in CharBuf.pushString (buf, Utf8.encode cp'); lp (i + len) end
        in lp 0 end
end
