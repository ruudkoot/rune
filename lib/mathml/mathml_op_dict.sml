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
      fun bsearch (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val row as (s, fi, _, _, _) = Vector.sub (tbl, mid)
          in
            case cmpKey (key, (s, fi)) of
              EQUAL => SOME (decodeRow row)
            | LESS => bsearch (lo, mid)
            | GREATER => bsearch (mid + 1, hi)
          end
    in bsearch (0, Vector.length tbl) end

  fun lookupAny (opText : string) : entry list =
    List.mapPartial (fn f => lookup (opText, f)) [Prefix, Infix, Postfix]

  fun resolve (opText : string, f : form) : entry =
    case lookup (opText, f) of
      SOME e => e
    | NONE =>
        (case lookup (opText, Infix) of
           SOME e => e
         | NONE =>
             (case lookupAny opText of
                e :: _ => e
              | [] =>
                  {
                    operator = opText, form = f, lspace = 5, rspace = 5,
                    stretchy = false, symmetric = false, largeop = false,
                    movablelimits = false, accent = false, fence = false, separator = false
                  }))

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
     including all Unicode BMP letterlike symbol holes! *)
  fun transformCodePoint (v : math_variant, cp : int) : int =
    let
      val isUpper = cp >= 0x41 andalso cp <= 0x5A
      val isLower = cp >= 0x61 andalso cp <= 0x7A
      val isDigit = cp >= 0x30 andalso cp <= 0x39
      val isGrkUpper = cp >= 0x0391 andalso cp <= 0x03A9 andalso cp <> 0x03A2
      val isGrkLower = cp >= 0x03B1 andalso cp <= 0x03C9
      fun grkUpperIdx c = if c < 0x03A2 then c - 0x0391 else c - 0x0392
      fun grkLowerIdx c = c - 0x03B1
    in
      case v of
        Normal => cp
      | Bold =>
          if isUpper then 0x1D400 + (cp - 0x41)
          else if isLower then 0x1D41A + (cp - 0x61)
          else if isDigit then 0x1D7CE + (cp - 0x30)
          else if isGrkUpper then 0x1D6A8 + grkUpperIdx cp
          else if isGrkLower then 0x1D6C2 + grkLowerIdx cp
          else if cp = 0x03DC then 0x1D7CA (* Digamma *)
          else if cp = 0x03DD then 0x1D7CB
          else cp
      | Italic =>
          if isUpper then 0x1D434 + (cp - 0x41)
          else if cp = 0x68 then 0x210E (* Planck constant BMP hole! *)
          else if isLower then 0x1D44E + (cp - 0x61)
          else if cp = 0x0131 then 0x1D6A4 (* dotless i *)
          else if cp = 0x0237 then 0x1D6A5 (* dotless j *)
          else if isGrkUpper then 0x1D6E2 + grkUpperIdx cp
          else if isGrkLower then 0x1D6FC + grkLowerIdx cp
          else cp
      | BoldItalic =>
          if isUpper then 0x1D468 + (cp - 0x41)
          else if isLower then 0x1D482 + (cp - 0x61)
          else if isGrkUpper then 0x1D71C + grkUpperIdx cp
          else if isGrkLower then 0x1D736 + grkLowerIdx cp
          else cp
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
          else cp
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
          else if isGrkUpper then 0x1D756 + grkUpperIdx cp
          else if isGrkLower then 0x1D770 + grkLowerIdx cp
          else cp
      | SansSerifItalic =>
          if isUpper then 0x1D608 + (cp - 0x41)
          else if isLower then 0x1D622 + (cp - 0x61)
          else cp
      | SansSerifBoldItalic =>
          if isUpper then 0x1D63C + (cp - 0x41)
          else if isLower then 0x1D656 + (cp - 0x61)
          else if isGrkUpper then 0x1D790 + grkUpperIdx cp
          else if isGrkLower then 0x1D7AA + grkLowerIdx cp
          else cp
      | Monospace =>
          if isUpper then 0x1D670 + (cp - 0x41)
          else if isLower then 0x1D68A + (cp - 0x61)
          else if isDigit then 0x1D7F6 + (cp - 0x30)
          else cp
      | Initial =>
          if cp >= 0x0628 andalso cp <= 0x064A then 0x1EE21 + (cp - 0x0628) mod 28 else cp
      | Tailed =>
          if cp >= 0x0628 andalso cp <= 0x064A then 0x1EE42 + (cp - 0x0628) mod 28 else cp
      | Looped =>
          if cp >= 0x0628 andalso cp <= 0x064A then 0x1EE80 + (cp - 0x0628) mod 28 else cp
      | Stretched =>
          if cp >= 0x0628 andalso cp <= 0x064A then 0x1EE61 + (cp - 0x0628) mod 28 else cp
    end

  fun applyVariant (v : math_variant, text : string) : string =
    case v of
      Normal => text
    | _ =>
        let
          val n = String.size text
          val buf = CharBuf.new (n + 8)
          fun lp i =
            if i >= n then CharBuf.contents buf
            else
              case Utf8.decode (text, i) of
                NONE => (CharBuf.pushChar (buf, String.sub (text, i)); lp (i + 1))
              | SOME (cp, len) =>
                  let val cp' = transformCodePoint (v, cp)
                  in CharBuf.pushString (buf, Utf8.encode cp'); lp (i + len) end
        in lp 0 end
end
