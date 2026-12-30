(* LaTeX math parser and ISO/IEC 14496-22 section 6.3.6 OpenType MATH + Knuth
   TeXbook Appendix G layout engine with 8-state cramped style lattice, 8x8
   mu-spacing, unary +/- demotion, ssty/dtls substitutions, and seamless paired
   prose \text{...} shaping. *)

(* Implements: FONT_MATH *)
structure FontMath :> FONT_MATH =
struct
  structure Ot = FontOtTables
  structure G = Geom2d

  datatype math_style = DisplayStyle | TextStyle | ScriptStyle | ScriptScriptStyle

  datatype math_font_style =
      MathDefault
    | MathRoman
    | MathBold
    | MathItalic
    | MathSans
    | MathMono
    | MathCal
    | MathBlackboard

  datatype math_ast =
      MOrd of string
    | MOp of {text : string, limits : bool option}
    | MBin of string
    | MRel of string
    | MOpen of string
    | MClose of string
    | MPunct of string
    | MFrac of {num : math_ast, den : math_ast, barThickness : real option}
    | MSqrt of {index : math_ast option, radicand : math_ast}
    | MScript of {base : math_ast, sub : math_ast option, sup : math_ast option}
    | MAccent of {accent : string, wide : bool, body : math_ast}
    | MDelim of {left : string, right : string, body : math_ast}
    | MMatrix of {left : string, right : string, rows : math_ast list list}
    | MText of string
    | MStyled of math_font_style * math_ast
    | MSpace of real
    | MRow of math_ast list

  datatype math_prim =
      MathGlyph of {
        font : OpenType.font,
        glyphId : int,
        codepoint : int option,
        sizePt : real,
        xPt : real,
        yPt : real
      }
    | MathRule of {xPt : real, yPt : real, widthPt : real, heightPt : real}

  type math_box = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real,
    prims : math_prim list
  }

  exception MathParseError of {offset : int, message : string}

  val maxNestingDepth : int = 64
  val maxLayoutDepth : int = 128

  fun sanitizePosReal (x : real) : real =
    if Real.isFinite x andalso x > 0.0 then x else 0.0

  fun sanitizeNonNegReal (x : real) : real =
    if Real.isFinite x andalso x >= 0.0 then x else 0.0

  fun safeRoundDu (num : real, den : real) : int =
    if not (Real.isFinite num) orelse not (Real.isFinite den) orelse den <= 1.0e~12 then 0
    else
      let val q = num / den
      in
        if Real.isNan q then 0
        else if q >= 1.0e8 then 100000000
        else if q <= ~1.0e8 then ~100000000
        else Real.round q
      end

  fun u (cp : int) : string = Utf8.encode cp

  (* ---- LaTeX symbol & command lookup tables (pure 7-bit ASCII source!) ---- *)

  fun lookupOrdSymbol (cmd : string) : string option =
    case cmd of
      (* Lowercase Greek *)
      "alpha"      => SOME (u 0x03B1)
    | "beta"       => SOME (u 0x03B2)
    | "gamma"      => SOME (u 0x03B3)
    | "delta"      => SOME (u 0x03B4)
    | "epsilon"    => SOME (u 0x03F5)
    | "varepsilon" => SOME (u 0x03B5)
    | "zeta"       => SOME (u 0x03B6)
    | "eta"        => SOME (u 0x03B7)
    | "theta"      => SOME (u 0x03B8)
    | "vartheta"   => SOME (u 0x03D1)
    | "iota"       => SOME (u 0x03B9)
    | "kappa"      => SOME (u 0x03BA)
    | "lambda"     => SOME (u 0x03BB)
    | "mu"         => SOME (u 0x03BC)
    | "nu"         => SOME (u 0x03BD)
    | "xi"         => SOME (u 0x03BE)
    | "omicron"    => SOME (u 0x03BF)
    | "pi"         => SOME (u 0x03C0)
    | "varpi"      => SOME (u 0x03D6)
    | "rho"        => SOME (u 0x03C1)
    | "varrho"     => SOME (u 0x03F1)
    | "sigma"      => SOME (u 0x03C3)
    | "varsigma"   => SOME (u 0x03C2)
    | "tau"        => SOME (u 0x03C4)
    | "upsilon"    => SOME (u 0x03C5)
    | "phi"        => SOME (u 0x03D5)
    | "varphi"     => SOME (u 0x03C6)
    | "chi"        => SOME (u 0x03C7)
    | "psi"        => SOME (u 0x03C8)
    | "omega"      => SOME (u 0x03C9)
      (* Uppercase Greek *)
    | "Gamma"      => SOME (u 0x0393)
    | "Delta"      => SOME (u 0x0394)
    | "Theta"      => SOME (u 0x0398)
    | "Lambda"     => SOME (u 0x039B)
    | "Xi"         => SOME (u 0x039E)
    | "Pi"         => SOME (u 0x03A0)
    | "Sigma"      => SOME (u 0x03A3)
    | "Upsilon"    => SOME (u 0x03A5)
    | "Phi"        => SOME (u 0x03A6)
    | "Psi"        => SOME (u 0x03A8)
    | "Omega"      => SOME (u 0x03A9)
      (* Ordinary math symbols *)
    | "infty"      => SOME (u 0x221E)
    | "partial"    => SOME (u 0x2202)
    | "nabla"      => SOME (u 0x2207)
    | "forall"     => SOME (u 0x2200)
    | "exists"     => SOME (u 0x2203)
    | "emptyset"   => SOME (u 0x2205)
    | "varnothing" => SOME (u 0x2205)
    | "neg"        => SOME (u 0x00AC)
    | "lnot"       => SOME (u 0x00AC)
    | "aleph"      => SOME (u 0x2135)
    | "hbar"       => SOME (u 0x210F)
    | "ell"        => SOME (u 0x2113)
    | "wp"         => SOME (u 0x2118)
    | "Re"         => SOME (u 0x211C)
    | "Im"         => SOME (u 0x2111)
    | "angle"      => SOME (u 0x2220)
    | "prime"      => SOME (u 0x2032)
    | "ldots"      => SOME (u 0x2026)
    | "dots"       => SOME (u 0x2026)
    | "cdots"      => SOME (u 0x22EF)
    | "vdots"      => SOME (u 0x22EE)
    | "ddots"      => SOME (u 0x22F1)
    | "imath"      => SOME (u 0x0131)
    | "jmath"      => SOME (u 0x0237)
    | "degree"     => SOME (u 0x00B0)
    | "%"          => SOME "%"
    | "$"          => SOME "$"
    | "#"          => SOME "#"
    | "&"          => SOME "&"
    | "_"          => SOME "_"
    | _ => NONE

  fun lookupBinSymbol (cmd : string) : string option =
    case cmd of
      "pm"       => SOME (u 0x00B1)
    | "mp"       => SOME (u 0x2213)
    | "times"    => SOME (u 0x00D7)
    | "div"      => SOME (u 0x00F7)
    | "cdot"     => SOME (u 0x22C5)
    | "ast"      => SOME (u 0x2217)
    | "star"     => SOME (u 0x22C6)
    | "circ"     => SOME (u 0x2218)
    | "bullet"   => SOME (u 0x2219)
    | "oplus"    => SOME (u 0x2295)
    | "ominus"   => SOME (u 0x2296)
    | "otimes"   => SOME (u 0x2297)
    | "oslash"   => SOME (u 0x2298)
    | "odot"     => SOME (u 0x2299)
    | "cup"      => SOME (u 0x222A)
    | "cap"      => SOME (u 0x2229)
    | "setminus" => SOME (u 0x2216)
    | "wedge"    => SOME (u 0x2227)
    | "land"     => SOME (u 0x2227)
    | "vee"      => SOME (u 0x2228)
    | "lor"      => SOME (u 0x2228)
    | "dagger"   => SOME (u 0x2020)
    | "ddagger"  => SOME (u 0x2021)
    | _ => NONE

  fun lookupRelSymbol (cmd : string) : string option =
    case cmd of
      "le"             => SOME (u 0x2264)
    | "leq"            => SOME (u 0x2264)
    | "ge"             => SOME (u 0x2265)
    | "geq"            => SOME (u 0x2265)
    | "ne"             => SOME (u 0x2260)
    | "neq"            => SOME (u 0x2260)
    | "approx"         => SOME (u 0x2248)
    | "equiv"          => SOME (u 0x2261)
    | "cong"           => SOME (u 0x2245)
    | "simeq"          => SOME (u 0x2243)
    | "sim"            => SOME (u 0x223C)
    | "propto"         => SOME (u 0x221D)
    | "in"             => SOME (u 0x2208)
    | "notin"          => SOME (u 0x2209)
    | "ni"             => SOME (u 0x220B)
    | "subset"         => SOME (u 0x2282)
    | "supset"         => SOME (u 0x2283)
    | "subseteq"       => SOME (u 0x2286)
    | "supseteq"       => SOME (u 0x2287)
    | "prec"           => SOME (u 0x227A)
    | "succ"           => SOME (u 0x227B)
    | "preceq"         => SOME (u 0x227C)
    | "succeq"         => SOME (u 0x227D)
    | "ll"             => SOME (u 0x226A)
    | "gg"             => SOME (u 0x226B)
    | "perp"           => SOME (u 0x22A5)
    | "parallel"       => SOME (u 0x2225)
    | "mid"            => SOME (u 0x2223)
    | "models"         => SOME (u 0x22A8)
    | "vdash"          => SOME (u 0x22A2)
    | "dashv"          => SOME (u 0x22A3)
    | "to"             => SOME (u 0x2192)
    | "rightarrow"     => SOME (u 0x2192)
    | "leftarrow"      => SOME (u 0x2190)
    | "leftrightarrow" => SOME (u 0x2194)
    | "Rightarrow"     => SOME (u 0x21D2)
    | "Leftarrow"      => SOME (u 0x21D0)
    | "Leftrightarrow" => SOME (u 0x21D4)
    | "iff"            => SOME (u 0x21D4)
    | "implies"        => SOME (u 0x21D2)
    | "impliedby"      => SOME (u 0x21D0)
    | "mapsto"         => SOME (u 0x21A6)
    | "longrightarrow" => SOME (u 0x27F6)
    | "longleftarrow"  => SOME (u 0x27F5)
    | "uparrow"        => SOME (u 0x2191)
    | "downarrow"      => SOME (u 0x2193)
    | "colon"          => SOME ":"
    | _ => NONE

  (* Returns (operatorText, defaultLimitsOpt) *)
  fun lookupOpSymbol (cmd : string) : (string * bool option) option =
    case cmd of
      "sum"       => SOME (u 0x2211, NONE)
    | "prod"      => SOME (u 0x220F, NONE)
    | "coprod"    => SOME (u 0x2210, NONE)
    | "bigcup"    => SOME (u 0x22C3, NONE)
    | "bigcap"    => SOME (u 0x22C2, NONE)
    | "bigoplus"  => SOME (u 0x2A01, NONE)
    | "bigotimes" => SOME (u 0x2A02, NONE)
    | "bigvee"    => SOME (u 0x22C1, NONE)
    | "bigwedge"  => SOME (u 0x22C0, NONE)
    | "int"       => SOME (u 0x222B, SOME false)
    | "iint"      => SOME (u 0x222C, SOME false)
    | "iiint"     => SOME (u 0x222D, SOME false)
    | "oint"      => SOME (u 0x222E, SOME false)
    | "lim"       => SOME ("lim", NONE)
    | "limsup"    => SOME ("lim sup", NONE)
    | "liminf"    => SOME ("lim inf", NONE)
    | "sup"       => SOME ("sup", NONE)
    | "inf"       => SOME ("inf", NONE)
    | "max"       => SOME ("max", NONE)
    | "min"       => SOME ("min", NONE)
    | "arg"       => SOME ("arg", SOME false)
    | "det"       => SOME ("det", NONE)
    | "gcd"       => SOME ("gcd", NONE)
    | "Pr"        => SOME ("Pr", NONE)
    | "sin"       => SOME ("sin", SOME false)
    | "cos"       => SOME ("cos", SOME false)
    | "tan"       => SOME ("tan", SOME false)
    | "cot"       => SOME ("cot", SOME false)
    | "sec"       => SOME ("sec", SOME false)
    | "csc"       => SOME ("csc", SOME false)
    | "arcsin"    => SOME ("arcsin", SOME false)
    | "arccos"    => SOME ("arccos", SOME false)
    | "arctan"    => SOME ("arctan", SOME false)
    | "sinh"      => SOME ("sinh", SOME false)
    | "cosh"      => SOME ("cosh", SOME false)
    | "tanh"      => SOME ("tanh", SOME false)
    | "coth"      => SOME ("coth", SOME false)
    | "exp"       => SOME ("exp", SOME false)
    | "log"       => SOME ("log", SOME false)
    | "ln"        => SOME ("ln", SOME false)
    | "lg"        => SOME ("lg", SOME false)
    | "deg"       => SOME ("deg", SOME false)
    | "dim"       => SOME ("dim", SOME false)
    | "hom"       => SOME ("hom", SOME false)
    | "ker"       => SOME ("ker", SOME false)
    | _ => NONE

  fun lookupDelimCmd (cmd : string) : string option =
    case cmd of
      "{"         => SOME "{"
    | "}"         => SOME "}"
    | "lbrace"    => SOME "{"
    | "rbrace"    => SOME "}"
    | "|"         => SOME (u 0x2016)
    | "Vert"      => SOME (u 0x2016)
    | "lVert"     => SOME (u 0x2016)
    | "rVert"     => SOME (u 0x2016)
    | "vert"      => SOME "|"
    | "lvert"     => SOME "|"
    | "rvert"     => SOME "|"
    | "langle"    => SOME (u 0x27E8)
    | "rangle"    => SOME (u 0x27E9)
    | "lfloor"    => SOME (u 0x230A)
    | "rfloor"    => SOME (u 0x230B)
    | "lceil"     => SOME (u 0x2308)
    | "rceil"     => SOME (u 0x2309)
    | "backslash" => SOME "\\"
    | _ => NONE

  fun lookupFontCmd (cmd : string) : math_font_style option =
    case cmd of
      "mathrm"     => SOME MathRoman
    | "rm"         => SOME MathRoman
    | "mathbf"     => SOME MathBold
    | "bf"         => SOME MathBold
    | "boldsymbol" => SOME MathBold
    | "bm"         => SOME MathBold
    | "mathit"     => SOME MathItalic
    | "it"         => SOME MathItalic
    | "mathsf"     => SOME MathSans
    | "mathtt"     => SOME MathMono
    | "mathcal"    => SOME MathCal
    | "mathbb"     => SOME MathBlackboard
    | _ => NONE

  fun lookupAccentCmd (cmd : string) : (string * bool) option =
    case cmd of
      "hat"       => SOME (u 0x02C6, false)
    | "widehat"   => SOME (u 0x02C6, true)
    | "tilde"     => SOME (u 0x02DC, false)
    | "widetilde" => SOME (u 0x02DC, true)
    | "vec"       => SOME (u 0x20D7, false)
    | "bar"       => SOME (u 0x00AF, false)
    | "overline"  => SOME ("overline", true)
    | "underline" => SOME ("underline", true)
    | "dot"       => SOME (u 0x02D9, false)
    | "ddot"      => SOME (u 0x00A8, false)
    | "acute"     => SOME (u 0x00B4, false)
    | "grave"     => SOME (u 0x0060, false)
    | "check"     => SOME (u 0x02C7, false)
    | "breve"     => SOME (u 0x02D8, false)
    | _ => NONE

  fun lookupSpaceCmd (cmd : string) : real option =
    case cmd of
      ","       => SOME 3.0
    | ":"       => SOME 4.0
    | ";"       => SOME 5.0
    | "!"       => SOME ~3.0
    | " "       => SOME 4.0
    | "thinspace" => SOME 3.0
    | "medspace"  => SOME 4.0
    | "thickspace" => SOME 5.0
    | "enspace" => SOME 9.0
    | "quad"    => SOME 18.0
    | "qquad"   => SOME 36.0
    | _ => NONE

  (* ---- Recursive-descent LaTeX Math Parser ---- *)

  fun parseLatex (src : string) : math_ast =
    let
      val n = String.size src
      fun err (off, msg) = raise MathParseError {offset = off, message = msg}

      fun skipWs i =
        if i < n andalso (let val c = String.sub (src, i)
                          in c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" end)
        then skipWs (i + 1)
        else i

      (* Read \command name starting after backslash at index i *)
      fun readCmd (i : int) : string * int =
        if i >= n then err (i, "trailing backslash at end of math expression")
        else
          let val c = String.sub (src, i)
          in
            if Char.isAlpha c then
              let
                fun scan j =
                  if j < n andalso Char.isAlpha (String.sub (src, j)) then scan (j + 1)
                  else j
                val j = scan (i + 1)
              in (String.substring (src, i, j - i), j) end
            else if Char.ord c < 128 then
              (String.str c, i + 1)
            else
              let val (cp, len) = Utf8.next (src, i)
              in (Utf8.encode cp, i + len) end
          end

      (* Read raw text inside {...} preserving spaces and honoring \{ \} \$ \\ *)
      fun readRawBraced (i0 : int) : string * int =
        let
          val i = skipWs i0
        in
          if i >= n orelse String.sub (src, i) <> #"{" then
            err (i, "expected '{' for text argument")
          else
            let
              fun lp (j, depth, acc) =
                if j >= n then err (i, "unclosed '{' in text argument")
                else
                  let val c = String.sub (src, j)
                  in
                    if c = #"\\" andalso j + 1 < n then
                      let val nx = String.sub (src, j + 1)
                      in
                        if nx = #"{" orelse nx = #"}" orelse nx = #"$" orelse nx = #"%" orelse nx = #"\\" then
                          lp (j + 2, depth, String.str nx :: acc)
                        else if Char.ord nx < 128 then
                          lp (j + 2, depth, String.str nx :: "\\" :: acc)
                        else
                          let val (cp, len) = Utf8.next (src, j + 1)
                          in lp (j + 1 + len, depth, Utf8.encode cp :: "\\" :: acc) end
                      end
                    else if c = #"{" then lp (j + 1, depth + 1, "{" :: acc)
                    else if c = #"}" then
                      if depth = 0 then (String.concat (List.rev acc), j + 1)
                      else lp (j + 1, depth - 1, "}" :: acc)
                    else
                      let val (cp, len) = Utf8.next (src, j)
                      in lp (j + len, depth, Utf8.encode cp :: acc) end
                  end
            in lp (i + 1, 0, []) end
        end

      fun readDelimiter (i0 : int) : string * int =
        let val i = skipWs i0
        in
          if i >= n then err (i, "expected delimiter")
          else
            let val c = String.sub (src, i)
            in
              if c = #"." then ("", i + 1)
              else if c = #"(" orelse c = #")" orelse c = #"[" orelse c = #"]"
                      orelse c = #"|" orelse c = #"/" then
                (String.str c, i + 1)
              else if c = #"\\" then
                let val (cmd, j) = readCmd (i + 1)
                in
                  case lookupDelimCmd cmd of
                    SOME d => (d, j)
                  | NONE => err (i, "unknown delimiter \\" ^ cmd)
                end
              else err (i, "invalid delimiter '" ^ String.str c ^ "'")
            end
        end

      fun simplifyRow [] = MRow []
        | simplifyRow [x] = x
        | simplifyRow xs = MRow xs

      fun parseSeq (i0 : int, depth : int, stopAt : string) : math_ast list * int * string =
        let
          val () = if depth > maxNestingDepth then
                     err (i0, "LaTeX math nesting depth exceeds limit (" ^ Int.toString maxNestingDepth ^ ")")
                   else ()

          fun loop (i : int, acc : math_ast list) : math_ast list * int * string =
            let val i = skipWs i
            in
              if i >= n then
                if stopAt = "eof" then (List.rev acc, i, "eof")
                else err (i, "unexpected end of input while expecting " ^ stopAt)
              else
                let val c = String.sub (src, i)
                in
                  if c = #"}" then
                    if stopAt = "}" then (List.rev acc, i + 1, "}")
                    else err (i, "unexpected '}'")
                  else if c = #"]" andalso stopAt = "]" then
                    (List.rev acc, i + 1, "]")
                  else if c = #"&" andalso stopAt = "env" then
                    (List.rev acc, i + 1, "&")
                  else if c = #"\\" then
                    let val (cmd, j) = readCmd (i + 1)
                    in
                      if cmd = "\\" andalso stopAt = "env" then
                        (List.rev acc, j, "\\\\")
                      else if cmd = "right" then
                        if stopAt = "right" then (List.rev acc, j, "right")
                        else err (i, "unexpected \\right without matching \\left")
                      else if cmd = "end" then
                        if stopAt = "env" then (List.rev acc, j, "end")
                        else err (i, "unexpected \\end without matching \\begin")
                      else
                        let val (atom, j2) = parseCommandAtom (i, cmd, j, depth)
                        in
                          let val (atomWithScripts, j3) = parsePostfix (atom, j2, depth)
                          in loop (j3, atomWithScripts :: acc) end
                        end
                    end
                  else
                    let val (atom, j2) = parsePrimary (i, depth)
                        val (atomWithScripts, j3) = parsePostfix (atom, j2, depth)
                    in loop (j3, atomWithScripts :: acc) end
                end
            end
        in
          loop (i0, [])
        end

      and parseRequiredArg (i0 : int, depth : int) : math_ast * int =
        let
          val () = if depth > maxNestingDepth then
                     err (i0, "LaTeX math nesting depth exceeds limit (" ^ Int.toString maxNestingDepth ^ ")")
                   else ()
          val i = skipWs i0
        in
          if i >= n then err (i, "missing required argument")
          else if String.sub (src, i) = #"{" then
            let val (xs, j, _) = parseSeq (i + 1, depth + 1, "}")
            in (simplifyRow xs, j) end
          else if String.sub (src, i) = #"\\" then
            let val (cmd, j) = readCmd (i + 1)
            in parseCommandAtom (i, cmd, j, depth + 1) end
          else parsePrimary (i, depth + 1)
        end

      and parsePrimary (i : int, depth : int) : math_ast * int =
        let val c = String.sub (src, i)
        in
          if c = #"{" then
            let val (xs, j, _) = parseSeq (i + 1, depth + 1, "}")
            in (simplifyRow xs, j) end
          else if c = #"+" then (MBin "+", i + 1)
          else if c = #"-" then (MBin (u 0x2212), i + 1)
          else if c = #"*" then (MBin (u 0x2217), i + 1)
          else if c = #"=" orelse c = #"<" orelse c = #">" then (MRel (String.str c), i + 1)
          else if c = #"(" orelse c = #"[" then (MOpen (String.str c), i + 1)
          else if c = #")" orelse c = #"]" then (MClose (String.str c), i + 1)
          else if c = #"," orelse c = #";" then (MPunct (String.str c), i + 1)
          else if c = #":" then (MRel ":", i + 1)
          else if c = #"^" orelse c = #"_" then
            (* Script on empty base *)
            (MOrd "", i)
          else if c = #"'" then
            (MOrd (u 0x2032), i + 1)
          else
            let val (cp, len) = Utf8.next (src, i)
            in (MOrd (Utf8.encode cp), i + len) end
        end

      and parsePostfix (base0 : math_ast, i0 : int, depth : int) : math_ast * int =
        let
          fun applyLimits (base, i) =
            let val i1 = skipWs i
            in
              if i1 < n andalso String.sub (src, i1) = #"\\" then
                let val (cmd, j) = readCmd (i1 + 1)
                in
                  if cmd = "limits" then
                    (case base of
                       MOp {text, ...} => applyLimits (MOp {text = text, limits = SOME true}, j)
                     | _ => (base, j))
                  else if cmd = "nolimits" then
                    (case base of
                       MOp {text, ...} => applyLimits (MOp {text = text, limits = SOME false}, j)
                     | _ => (base, j))
                  else (base, i)
                end
              else (base, i)
            end
          val (base, i1) = applyLimits (base0, i0)
          fun collectScripts (i, subOpt, supOpt, primes) =
            let val j = skipWs i
            in
              if j < n andalso String.sub (src, j) = #"'" then
                collectScripts (j + 1, subOpt, supOpt, primes + 1)
              else if j < n andalso String.sub (src, j) = #"_" then
                (case subOpt of
                   SOME _ => err (j, "double subscript")
                 | NONE =>
                     let val (subAst, k) = parseRequiredArg (j + 1, depth + 1)
                     in collectScripts (k, SOME subAst, supOpt, primes) end)
              else if j < n andalso String.sub (src, j) = #"^" then
                (case supOpt of
                   SOME _ => err (j, "double superscript")
                 | NONE =>
                     let val (supAst, k) = parseRequiredArg (j + 1, depth + 1)
                     in collectScripts (k, subOpt, SOME supAst, primes) end)
              else (i, subOpt, supOpt, primes)
            end
          val (iEnd, subOpt, supOpt0, primes) = collectScripts (i1, NONE, NONE, 0)
          val supOpt =
            if primes = 0 then supOpt0
            else
              let
                val pAsts = List.tabulate (primes, fn _ => MOrd (u 0x2032))
              in
                case supOpt0 of
                  NONE => SOME (simplifyRow pAsts)
                | SOME s => SOME (MRow (pAsts @ [s]))
              end
        in
          case (subOpt, supOpt) of
            (NONE, NONE) => (base, iEnd)
          | _ => (MScript {base = base, sub = subOpt, sup = supOpt}, iEnd)
        end

      and parseCommandAtom (cmdOff : int, cmd : string, j : int, depth : int) : math_ast * int =
        if cmd = "frac" orelse cmd = "dfrac" orelse cmd = "tfrac" then
          let
            val (num, j1) = parseRequiredArg (j, depth + 1)
            val (den, j2) = parseRequiredArg (j1, depth + 1)
          in (MFrac {num = num, den = den, barThickness = NONE}, j2) end
        else if cmd = "binom" orelse cmd = "dbinom" orelse cmd = "tbinom" then
          let
            val (num, j1) = parseRequiredArg (j, depth + 1)
            val (den, j2) = parseRequiredArg (j1, depth + 1)
          in
            (MDelim {left = "(", right = ")",
                     body = MFrac {num = num, den = den, barThickness = SOME 0.0}}, j2)
          end
        else if cmd = "sqrt" then
          let
            val j0 = skipWs j
            val (idxOpt, j1) =
              if j0 < n andalso String.sub (src, j0) = #"[" then
                let val (xs, k, _) = parseSeq (j0 + 1, depth + 1, "]")
                in (SOME (simplifyRow xs), k) end
              else (NONE, j0)
            val (rad, j2) = parseRequiredArg (j1, depth + 1)
          in (MSqrt {index = idxOpt, radicand = rad}, j2) end
        else if cmd = "left" then
          let
            val (ld, j1) = readDelimiter j
            val (bodyList, j2, _) = parseSeq (j1, depth + 1, "right")
            val (rd, j3) = readDelimiter j2
          in (MDelim {left = ld, right = rd, body = simplifyRow bodyList}, j3) end
        else if cmd = "big" orelse cmd = "bigl" orelse cmd = "bigr"
                orelse cmd = "Big" orelse cmd = "Bigl" orelse cmd = "Bigr"
                orelse cmd = "bigg" orelse cmd = "biggl" orelse cmd = "biggr"
                orelse cmd = "Bigg" orelse cmd = "Biggl" orelse cmd = "Biggr" then
          let
            val (d, j1) = readDelimiter j
            val isOpenD =
              d = "(" orelse d = "[" orelse d = "{"
              orelse d = u 0x27E8 orelse d = u 0x230A orelse d = u 0x2308
            val isCloseD =
              d = ")" orelse d = "]" orelse d = "}"
              orelse d = u 0x27E9 orelse d = u 0x230B orelse d = u 0x2309
          in
            if isOpenD then (MOpen d, j1)
            else if isCloseD then (MClose d, j1)
            else (MOrd d, j1)
          end
        else if cmd = "text" orelse cmd = "mbox" orelse cmd = "textrm" orelse cmd = "hbox" then
          let val (txt, j1) = readRawBraced j
          in (MText txt, j1) end
        else if cmd = "operatorname" then
          let val (txt, j1) = readRawBraced j
          in (MOp {text = txt, limits = SOME false}, j1) end
        else if cmd = "begin" then
          let
            val (envName, j1) = readRawBraced j
            (* Optional column spec for array, e.g. \begin{array}{cc} *)
            val j2 =
              if envName = "array" then
                let val js = skipWs j1
                in if js < n andalso String.sub (src, js) = #"{" then #2 (readRawBraced js) else js end
              else j1
            fun parseCells (pos, curRow, allRows) =
              let val (cellItems, nextPos, term) = parseSeq (pos, depth + 1, "env")
                  val cell = simplifyRow cellItems
              in
                if term = "&" then parseCells (nextPos, cell :: curRow, allRows)
                else if term = "\\\\" then
                  parseCells (nextPos, [], List.rev (cell :: curRow) :: allRows)
                else if term = "end" then
                  let
                    val (endName, jEnd) = readRawBraced nextPos
                    val () = if endName <> envName then
                               err (nextPos, "mismatched \\end{" ^ endName ^ "} for \\begin{" ^ envName ^ "}")
                             else ()
                    val finalRows =
                      if List.null curRow andalso List.null cellItems andalso not (List.null allRows) then
                        List.rev allRows
                      else List.rev (List.rev (cell :: curRow) :: allRows)
                  in (finalRows, jEnd) end
                else err (nextPos, "unexpected terminator in environment " ^ envName)
              end
            val (rows, jEnd) = parseCells (j2, [], [])
            val (ld, rd) =
              case envName of
                "pmatrix" => ("(", ")")
              | "bmatrix" => ("[", "]")
              | "Bmatrix" => ("{", "}")
              | "vmatrix" => ("|", "|")
              | "Vmatrix" => (u 0x2016, u 0x2016)
              | "cases"   => ("{", "")
              | "matrix"  => ("", "")
              | "aligned" => ("", "")
              | "array"   => ("", "")
              | _ => err (cmdOff, "unsupported LaTeX math environment: " ^ envName)
          in
            (MMatrix {left = ld, right = rd, rows = rows}, jEnd)
          end
        else if cmd = "displaystyle" orelse cmd = "textstyle"
                orelse cmd = "scriptstyle" orelse cmd = "scriptscriptstyle" then
          (MSpace 0.0, j)
        else
          case lookupFontCmd cmd of
            SOME fs =>
              let val (arg, j1) = parseRequiredArg (j, depth + 1)
              in (MStyled (fs, arg), j1) end
          | NONE =>
              (case lookupAccentCmd cmd of
                 SOME (accStr, isWide) =>
                   let val (body, j1) = parseRequiredArg (j, depth + 1)
                   in (MAccent {accent = accStr, wide = isWide, body = body}, j1) end
               | NONE =>
                   (case lookupSpaceCmd cmd of
                      SOME mu => (MSpace mu, j)
                    | NONE =>
                        (case lookupOpSymbol cmd of
                           SOME (t, lim) => (MOp {text = t, limits = lim}, j)
                         | NONE =>
                             (case lookupBinSymbol cmd of
                                SOME s => (MBin s, j)
                              | NONE =>
                                  (case lookupRelSymbol cmd of
                                     SOME s => (MRel s, j)
                                   | NONE =>
                                       (case lookupOrdSymbol cmd of
                                          SOME s => (MOrd s, j)
                                        | NONE =>
                                            (case lookupDelimCmd cmd of
                                               SOME d =>
                                                 if cmd = "{" orelse cmd = "lbrace" orelse cmd = "langle"
                                                    orelse cmd = "lfloor" orelse cmd = "lceil"
                                                    orelse cmd = "lvert" orelse cmd = "lVert" then
                                                   (MOpen d, j)
                                                 else if cmd = "}" orelse cmd = "rbrace" orelse cmd = "rangle"
                                                         orelse cmd = "rfloor" orelse cmd = "rceil"
                                                         orelse cmd = "rvert" orelse cmd = "rVert" then
                                                   (MClose d, j)
                                                 else (MOrd d, j)
                                             | NONE => err (cmdOff, "unknown LaTeX command \\" ^ cmd))))))))

      val (items, _, _) = parseSeq (0, 0, "eof")
    in
      simplifyRow items
    end

  (* ---- Unicode Mathematical Alphanumeric Mapping ---- *)

  fun mapCodepointStyle (fs : math_font_style, cp : int) : int =
    case fs of
      MathRoman => cp
    | MathDefault =>
        if cp >= 65 andalso cp <= 90 then 0x1D434 + (cp - 65)
        else if cp >= 97 andalso cp <= 122 then
          if cp = 104 then 0x210E else 0x1D44E + (cp - 97)
        else if cp >= 0x03B1 andalso cp <= 0x03C9 then 0x1D6FC + (cp - 0x03B1)
        else if cp = 0x03F5 then 0x1D716
        else if cp = 0x03D1 then 0x1D717
        else if cp = 0x03D5 then 0x1D719
        else cp
    | MathItalic =>
        if cp >= 65 andalso cp <= 90 then 0x1D434 + (cp - 65)
        else if cp >= 97 andalso cp <= 122 then
          if cp = 104 then 0x210E else 0x1D44E + (cp - 97)
        else if cp >= 0x03B1 andalso cp <= 0x03C9 then 0x1D6FC + (cp - 0x03B1)
        else cp
    | MathBold =>
        if cp >= 65 andalso cp <= 90 then 0x1D400 + (cp - 65)
        else if cp >= 97 andalso cp <= 122 then 0x1D41A + (cp - 97)
        else if cp >= 48 andalso cp <= 57 then 0x1D7CE + (cp - 48)
        else cp
    | MathSans =>
        if cp >= 65 andalso cp <= 90 then 0x1D5A0 + (cp - 65)
        else if cp >= 97 andalso cp <= 122 then 0x1D5BA + (cp - 97)
        else if cp >= 48 andalso cp <= 57 then 0x1D7E2 + (cp - 48)
        else cp
    | MathMono =>
        if cp >= 65 andalso cp <= 90 then 0x1D670 + (cp - 65)
        else if cp >= 97 andalso cp <= 122 then 0x1D68A + (cp - 97)
        else if cp >= 48 andalso cp <= 57 then 0x1D7F6 + (cp - 48)
        else cp
    | MathCal =>
        if cp >= 65 andalso cp <= 90 then
          (case cp of
             66 => 0x212C | 69 => 0x2130 | 70 => 0x2131 | 72 => 0x210B
           | 73 => 0x2110 | 76 => 0x2112 | 77 => 0x2133 | 82 => 0x211B
           | _ => 0x1D49C + (cp - 65))
        else cp
    | MathBlackboard =>
        if cp >= 65 andalso cp <= 90 then
          (case cp of
             67 => 0x2102 | 72 => 0x210D | 78 => 0x2115 | 80 => 0x2119
           | 81 => 0x211A | 82 => 0x211D | 90 => 0x2124
           | _ => 0x1D538 + (cp - 65))
        else cp

  (* ---- TeX 8-State Cramped Style Lattice & 8x8 Atom Mu-Spacing ---- *)

  type style_state = {style : math_style, cramped : bool}

  datatype atom_class = COrd | COp | CBin | CRel | COpen | CClose | CPunct | CInner

  fun crampState (st : style_state) : style_state = {style = #style st, cramped = true}

  fun supState (st : style_state) : style_state =
    case #style st of
      DisplayStyle => {style = ScriptStyle, cramped = #cramped st}
    | TextStyle => {style = ScriptStyle, cramped = #cramped st}
    | ScriptStyle => {style = ScriptScriptStyle, cramped = #cramped st}
    | ScriptScriptStyle => {style = ScriptScriptStyle, cramped = #cramped st}

  fun subState (st : style_state) : style_state =
    case #style st of
      DisplayStyle => {style = ScriptStyle, cramped = true}
    | TextStyle => {style = ScriptStyle, cramped = true}
    | ScriptStyle => {style = ScriptScriptStyle, cramped = true}
    | ScriptScriptStyle => {style = ScriptScriptStyle, cramped = true}

  fun numState (st : style_state) : style_state =
    case #style st of
      DisplayStyle => {style = TextStyle, cramped = #cramped st}
    | TextStyle => {style = ScriptStyle, cramped = #cramped st}
    | ScriptStyle => {style = ScriptScriptStyle, cramped = #cramped st}
    | ScriptScriptStyle => {style = ScriptScriptStyle, cramped = #cramped st}

  fun denState (st : style_state) : style_state =
    case #style st of
      DisplayStyle => {style = TextStyle, cramped = true}
    | TextStyle => {style = ScriptStyle, cramped = true}
    | ScriptStyle => {style = ScriptScriptStyle, cramped = true}
    | ScriptScriptStyle => {style = ScriptScriptStyle, cramped = true}

  fun atomClassOf (ast : math_ast) : atom_class =
    case ast of
      MOrd _ => COrd
    | MOp _ => COp
    | MBin _ => CBin
    | MRel _ => CRel
    | MOpen _ => COpen
    | MClose _ => CClose
    | MPunct _ => CPunct
    | MFrac _ => CInner
    | MSqrt _ => COrd
    | MScript {base, ...} => atomClassOf base
    | MAccent _ => COrd
    | MDelim _ => CInner
    | MMatrix _ => CInner
    | MText _ => COrd
    | MStyled (_, inner) => atomClassOf inner
    | MSpace _ => COrd
    | MRow _ => COrd

  (* Exact Knuth TeXbook Ch. 18 8x8 inter-atom spacing in mu (1/18 em).
     Collapses non-script glue (med/thick/etc.) to 0 in Script/ScriptScript styles. *)
  fun interAtomMu (st : math_style, left : atom_class, right : atom_class) : real =
    let
      val isScript = (st = ScriptStyle orelse st = ScriptScriptStyle)
      val thin = 3.0
      val thinNS = if isScript then 0.0 else 3.0
      val medNS = if isScript then 0.0 else 4.0
      val thickNS = if isScript then 0.0 else 5.0
    in
      case (left, right) of
        (COrd, COp)      => thin
      | (COrd, CBin)     => medNS
      | (COrd, CRel)     => thickNS
      | (COrd, CInner)   => thinNS
      | (COp, COrd)      => thin
      | (COp, COp)       => thin
      | (COp, CRel)      => thickNS
      | (COp, CInner)    => thinNS
      | (CBin, COrd)     => medNS
      | (CBin, COp)      => medNS
      | (CBin, COpen)    => medNS
      | (CBin, CInner)   => medNS
      | (CRel, COrd)     => thickNS
      | (CRel, COp)      => thickNS
      | (CRel, COpen)    => thickNS
      | (CRel, CInner)   => thickNS
      | (CClose, COp)    => thin
      | (CClose, CBin)   => medNS
      | (CClose, CRel)   => thickNS
      | (CClose, CInner) => thinNS
      | (CPunct, COrd)   => thinNS
      | (CPunct, COp)    => thinNS
      | (CPunct, CRel)   => thinNS
      | (CPunct, COpen)  => thinNS
      | (CPunct, CClose) => thinNS
      | (CPunct, CPunct) => thinNS
      | (CPunct, CInner) => thinNS
      | (CInner, COrd)   => thinNS
      | (CInner, COp)    => thin
      | (CInner, CBin)   => medNS
      | (CInner, CRel)   => thickNS
      | (CInner, COpen)  => thinNS
      | (CInner, CPunct) => thinNS
      | (CInner, CInner) => thinNS
      | _ => 0.0
    end

  (* ---- Box & primitive manipulation helpers ---- *)

  val emptyBox : math_box = {
    widthPt = 0.0, ascentPt = 0.0, descentPt = 0.0, italicCorrPt = 0.0, prims = []
  }

  fun shiftPrim (dx : real, dy : real) (p : math_prim) : math_prim =
    case p of
      MathGlyph g =>
        MathGlyph {font = #font g, glyphId = #glyphId g, codepoint = #codepoint g,
                   sizePt = #sizePt g, xPt = #xPt g + dx, yPt = #yPt g + dy}
    | MathRule r =>
        MathRule {xPt = #xPt r + dx, yPt = #yPt r + dy, widthPt = #widthPt r, heightPt = #heightPt r}

  fun shiftPrims (dx : real, dy : real, ps : math_prim list) : math_prim list =
    List.map (shiftPrim (dx, dy)) ps

  type box_metrics = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real
  }

  (* ---- Direct GSUB single/alternate helper for ssty (1, 2) and dtls on math font ---- *)

  fun applyMathGsubFeature (font : OpenType.font, featTag : string, featVal : int, gid : int) : int =
    OpenTypeLayout.applyGlyphFeature (font, ["math", "DFLT", "latn"], NONE, featTag, featVal, gid)

  (* ---- Shared OpenType MATH glyph metrics, stretching, and box geometry ---- *)

  fun glyphMetricsPt {font : OpenType.font, mathTable : Ot.math_table option,
                      glyphId : int, sizePt : real, emptyAscDescFallback : bool} =
    let
      val safeSz = sanitizePosReal sizePt
      val fm = OpenType.metrics font
      val fUpm = Real.fromInt (Int.max (1, #unitsPerEm fm))
      val s = safeSz / fUpm
      val hm = OpenType.horizontalMetric (font, glyphId)
               handle OpenType.OpenTypeError _ => {advanceWidth = if emptyAscDescFallback then 500 else 0, lsb = 0}
      val adv = Real.fromInt (#advanceWidth hm) * s
      val (asc, desc) =
        (case #bbox (OpenTypeOutline.glyphOutline (font, glyphId)) of
           G.Box b => (Real.max (0.0, #maxY b * s), Real.max (0.0, ~(#minY b) * s))
         | G.EmptyBox =>
             if emptyAscDescFallback then
               (Real.fromInt (#ascender fm) * s * 0.72,
                Real.fromInt (Int.abs (#descender fm)) * s * 0.25)
             else (0.0, 0.0))
        handle OpenType.OpenTypeError _ =>
          if emptyAscDescFallback then
            (Real.fromInt (#ascender fm) * s * 0.72,
             Real.fromInt (Int.abs (#descender fm)) * s * 0.25)
          else (0.0, 0.0)
      val ic =
        case mathTable of
          NONE => 0.0
        | SOME mt =>
            (case Ot.mathItalicCorrection (mt, glyphId) of
               SOME v => Real.fromInt v * s
             | NONE => 0.0)
    in
      {advancePt = adv, ascentPt = asc, descentPt = desc, italicCorrPt = ic}
    end

  fun stretchGlyph {mathFont : OpenType.font, mathTable : Ot.math_table,
                    codepoint : int, glyphId : int, sizePt : real,
                    isVertical : bool, targetPt : real, centerOnAxis : bool} : math_box =
    if not (Real.isFinite sizePt) orelse sizePt <= 0.0 then emptyBox
    else
    let
      val mc = #constants mathTable
      val mMetrics = OpenType.metrics mathFont
      val upm = Real.fromInt (Int.max (1, #unitsPerEm mMetrics))
      val sc = sizePt / upm
      val safeTargetPt = sanitizeNonNegReal targetPt
      val targetDu = safeRoundDu (safeTargetPt, sc)
      val axisPt = Real.fromInt (#axisHeight mc) * sc

      fun glyphBox (gid : int, cpOpt : int option, useIc : bool) : math_box =
        let
          val gm = glyphMetricsPt {
            font = mathFont,
            mathTable = if useIc then SOME mathTable else NONE,
            glyphId = gid,
            sizePt = sizePt,
            emptyAscDescFallback = false
          }
        in
          {
            widthPt = #advancePt gm,
            ascentPt = #ascentPt gm,
            descentPt = #descentPt gm,
            italicCorrPt = #italicCorrPt gm,
            prims = [MathGlyph {font = mathFont, glyphId = gid, codepoint = cpOpt,
                                sizePt = sizePt, xPt = 0.0, yPt = 0.0}]
          }
        end

      fun centerBox (b : math_box) : math_box =
        if not centerOnAxis then b
        else
          let
            val mid = (#ascentPt b - #descentPt b) * 0.5
            val dy = axisPt - mid
          in
            {
              widthPt = #widthPt b,
              ascentPt = Real.max (0.0, #ascentPt b + dy),
              descentPt = Real.max (0.0, #descentPt b - dy),
              italicCorrPt = #italicCorrPt b,
              prims = shiftPrims (0.0, dy, #prims b)
            }
          end

      fun assemble (asm : Ot.glyph_assembly) : math_box option =
        let
          val parts = #parts asm
          val minOv = Int.max (0, #minConnectorOverlap mathTable)
          val hasExt = List.exists (fn p : Ot.glyph_part => #isExtender p) parts
          fun expandParts (repCount : int) : Ot.glyph_part list =
            List.concat (List.map (fn p =>
              if #isExtender p then List.tabulate (repCount, fn _ => p) else [p]) parts)
          fun jointBounds (prev : Ot.glyph_part, cur : Ot.glyph_part) : int * int =
            let
              val maxConn = Int.min (#endConnectorLength prev, #startConnectorLength cur)
              val ovMax = Int.max (0, Int.min (maxConn, Int.min (#fullAdvance prev, #fullAdvance cur)))
              val ovMin = Int.min (minOv, ovMax)
            in (ovMin, ovMax) end
          (* Returns (minAdv, maxAdv) across all valid joint overlaps in [ovMin, ovMax] *)
          fun advRange (ps : Ot.glyph_part list) : int * int =
            case ps of
              [] => (0, 0)
            | p0 :: pr =>
                let
                  fun go (_, [], accMin, accMax) = (accMin, accMax)
                    | go (prev : Ot.glyph_part, cur :: rest, accMin, accMax) =
                        let val (ovMin, ovMax) = jointBounds (prev, cur)
                        in
                          go (cur, rest,
                              accMin + #fullAdvance cur - ovMax,
                              accMax + #fullAdvance cur - ovMin)
                        end
                in go (p0, pr, #fullAdvance p0, #fullAdvance p0) end
          fun pickRep k =
            let val ps = expandParts k
            in
              if List.null ps then
                if k = 0 andalso hasExt then pickRep 1 else []
              else if k >= 64 orelse not hasExt then ps
              else
                let val (_, maxA) = advRange ps
                in if maxA >= targetDu then ps else pickRep (k + 1) end
            end
          val chosen = pickRep 0
          val (minAdv, maxAdv) = advRange chosen
          val totalSlack = Int.max (0, maxAdv - minAdv)
          (* Overlap interpolation factor t in [0, 1]: 0 => ovMin (maxAdv), 1 => ovMax (minAdv) *)
          val ovFrac =
            if totalSlack <= 0 orelse targetDu >= maxAdv then 0.0
            else if targetDu <= minAdv then 1.0
            else Real.fromInt (maxAdv - targetDu) / Real.fromInt totalSlack
        in
          case chosen of
            [] => NONE
          | p0 :: pr =>
              let
                fun placeParts (prev : Ot.glyph_part, ps : Ot.glyph_part list,
                                curPos : real, maxW : real, minY : real, maxY : real, acc) =
                  case ps of
                    [] =>
                      if isVertical then
                        let
                          val rawBox : math_box = {
                            widthPt = maxW,
                            ascentPt = Real.max (0.0, maxY),
                            descentPt = Real.max (0.0, ~minY),
                            italicCorrPt = Real.fromInt (#italicsCorrection asm) * sc,
                            prims = List.rev acc
                          }
                        in SOME (centerBox rawBox) end
                      else
                        let val spanPt = curPos + Real.fromInt (#fullAdvance prev) * sc
                        in
                          SOME {
                            widthPt = spanPt,
                            ascentPt = Real.max (sizePt * 0.4, maxY),
                            descentPt = Real.max (0.0, ~minY),
                            italicCorrPt = Real.fromInt (#italicsCorrection asm) * sc,
                            prims = List.rev acc
                          }
                        end
                  | cur :: rest =>
                      let
                        val (ovMin, ovMax) = jointBounds (prev, cur)
                        val ovDu = Real.fromInt ovMin + ovFrac * Real.fromInt (ovMax - ovMin)
                        val stepPt = Real.max (0.0, (Real.fromInt (#fullAdvance prev) - ovDu) * sc)
                        val nextPos = curPos + stepPt
                        val gb = glyphBox (#glyph cur, NONE, false)
                        val moved =
                          if isVertical then shiftPrims (0.0, nextPos, #prims gb)
                          else shiftPrims (nextPos, 0.0, #prims gb)
                        val nyMin = if isVertical then Real.min (minY, nextPos - #descentPt gb) else Real.min (minY, ~(#descentPt gb))
                        val nyMax = if isVertical then Real.max (maxY, nextPos + #ascentPt gb) else Real.max (maxY, #ascentPt gb)
                      in
                        placeParts (cur, rest, nextPos, Real.max (maxW, #widthPt gb), nyMin, nyMax,
                                    List.revAppend (moved, acc))
                      end
                val gb0 = glyphBox (#glyph p0, NONE, false)
              in
                placeParts (p0, pr, 0.0, #widthPt gb0, ~(#descentPt gb0), #ascentPt gb0,
                            List.rev (#prims gb0))
              end
        end
    in
      case Ot.mathConstruction (mathTable, isVertical, glyphId) of
        NONE => centerBox (glyphBox (glyphId, SOME codepoint, true))
      | SOME constr =>
          let
            fun findVar [] = NONE
              | findVar ((v : Ot.glyph_variant) :: vr) =
                  if #advanceMeasurement v >= targetDu then SOME (#variantGlyph v)
                  else findVar vr
          in
            case findVar (#variants constr) of
              SOME vGid =>
                centerBox (glyphBox (vGid, if vGid = glyphId then SOME codepoint else NONE, true))
            | NONE =>
                (case #assembly constr of
                   SOME asm =>
                     (case assemble asm of
                        SOME b => b
                      | NONE =>
                          let val lastGid =
                                case List.rev (#variants constr) of
                                  v :: _ => #variantGlyph v
                                | [] => glyphId
                          in centerBox (glyphBox (lastGid, NONE, true)) end)
                 | NONE =>
                     let val lastGid =
                           case List.rev (#variants constr) of
                             v :: _ => #variantGlyph v
                           | [] => glyphId
                     in centerBox (glyphBox (lastGid, NONE, true)) end)
          end
    end

  fun layoutFractionGeom {mathTable : Ot.math_table, unitsPerEm : int, sizePt : real,
                          display : bool, ruleThicknessPt : real option, padXPt : real,
                          numAlign : int, denAlign : int,
                          num : box_metrics, den : box_metrics} =
    let
      val safeSz = sanitizePosReal sizePt
      val safePad = sanitizeNonNegReal padXPt
      val mc = #constants mathTable
      val sc = safeSz / Real.fromInt (Int.max (1, unitsPerEm))
      val axis = Real.fromInt (#axisHeight mc) * sc
      val ruleThick =
        case ruleThicknessPt of
          SOME t => sanitizeNonNegReal t
        | NONE => Real.fromInt (#fractionRuleThickness mc) * sc
      val numShiftBase =
        Real.fromInt (if display then #fractionNumeratorDisplayStyleShiftUp mc
                      else #fractionNumeratorShiftUp mc) * sc
      val denShiftBase =
        Real.fromInt (if display then #fractionDenominatorDisplayStyleShiftDown mc
                      else #fractionDenominatorShiftDown mc) * sc
      val numGapMin =
        Real.fromInt (if display then #fractionNumDisplayStyleGapMin mc
                      else #fractionNumeratorGapMin mc) * sc
      val denGapMin =
        Real.fromInt (if display then #fractionDenomDisplayStyleGapMin mc
                      else #fractionDenominatorGapMin mc) * sc
      val numShift =
        if ruleThick > 0.0 then
          Real.max (numShiftBase, axis + ruleThick * 0.5 + numGapMin + #descentPt num)
        else
          Real.max (numShiftBase, axis + numGapMin * 0.5 + #descentPt num)
      val denShift =
        if ruleThick > 0.0 then
          Real.max (denShiftBase, denGapMin + ruleThick * 0.5 - axis + #ascentPt den)
        else
          Real.max (denShiftBase, denGapMin * 0.5 - axis + #ascentPt den)
      val contentW = Real.max (#widthPt num, #widthPt den)
      val totalW = contentW + 2.0 * safePad
      fun alignX (w, al) =
        if al < 0 then safePad
        else if al > 0 then safePad + (contentW - w)
        else safePad + (contentW - w) * 0.5
      val ruleOpt =
        if ruleThick > 0.001 then
          SOME {xPt = safePad * 0.5, yPt = axis - ruleThick * 0.5,
                widthPt = contentW + safePad, heightPt = ruleThick}
        else NONE
    in
      {
        widthPt = totalW,
        ascentPt = Real.max (axis + ruleThick * 0.5, numShift + #ascentPt num),
        descentPt = Real.max (0.0, denShift + #descentPt den),
        numX = alignX (#widthPt num, numAlign),
        numY = numShift,
        denX = alignX (#widthPt den, denAlign),
        denY = ~denShift,
        rule = ruleOpt
      }
    end

  fun layoutScriptsGeom {mathTable : Ot.math_table, unitsPerEm : int, sizePt : real,
                         cramped : bool, isPre : bool, singleChar : bool,
                         baseFirstGid : int option, baseLastGid : int option,
                         base : box_metrics, sub : box_metrics option, sup : box_metrics option} =
    let
      val safeSz = sanitizePosReal sizePt
      val mc = #constants mathTable
      val sc = safeSz / Real.fromInt (Int.max (1, unitsPerEm))
      fun cPt du = Real.fromInt du * sc
      val supShift0 = cPt (if cramped then #superscriptShiftUpCramped mc else #superscriptShiftUp mc)
      val supBotMin = cPt (#superscriptBottomMin mc)
      val supDropMax = cPt (#superscriptBaselineDropMax mc)
      val subShift0 = cPt (#subscriptShiftDown mc)
      val subTopMax = cPt (#subscriptTopMax mc)
      val subDropMin = cPt (#subscriptBaselineDropMin mc)
      val gapMin = cPt (#subSuperscriptGapMin mc)
      val supBotMaxWithSub = cPt (#superscriptBottomMaxWithSubscript mc)
      val spaceAfter = cPt (#spaceAfterScript mc)
      val baseSupShift =
        if singleChar then supShift0 else Real.max (supShift0, #ascentPt base - supDropMax)
      val baseSubShift =
        if singleChar then subShift0 else Real.max (subShift0, #descentPt base + subDropMin)
      val (supShift, subShift) =
        case (sup, sub) of
          (SOME up, NONE) => (Real.max (baseSupShift, supBotMin + #descentPt up), 0.0)
        | (NONE, SOME dn) => (0.0, Real.max (baseSubShift, #ascentPt dn - subTopMax))
        | (SOME up, SOME dn) =>
            let
              val u0 = Real.max (baseSupShift, supBotMin + #descentPt up)
              val d0 = Real.max (baseSubShift, #ascentPt dn - subTopMax)
              val gap = (u0 - #descentPt up) - (#ascentPt dn - d0)
            in
              if gap >= gapMin then (u0, d0)
              else
                let
                  val need = gapMin - gap
                  val supBot = u0 - #descentPt up
                  val raiseSup = Real.max (0.0, Real.min (need, supBotMaxWithSub - supBot))
                  val lowerSub = need - raiseSup
                in (u0 + raiseSup, d0 + lowerSub) end
            end
        | (NONE, NONE) => (0.0, 0.0)
      fun cornerKern (gidOpt, corner, yPt) =
        case gidOpt of
          NONE => 0.0
        | SOME gid =>
            if sc <= 1.0e~12 orelse not (Real.isFinite sc) then 0.0
            else Real.fromInt (Ot.mathKern (mathTable, gid, corner, safeRoundDu (yPt, sc))) * sc
      val supKern =
        case sup of
          NONE => 0.0
        | SOME up =>
            if isPre then cornerKern (baseFirstGid, Ot.KernTopLeft, supShift - #descentPt up)
            else cornerKern (baseLastGid, Ot.KernTopRight, supShift - #descentPt up)
      val subKern =
        case sub of
          NONE => 0.0
        | SOME dn =>
            if isPre then cornerKern (baseFirstGid, Ot.KernBottomLeft, #ascentPt dn - subShift)
            else cornerKern (baseLastGid, Ot.KernBottomRight, #ascentPt dn - subShift)
      val baseW = if isPre then 0.0 else #widthPt base
      val supX = if isPre then 0.0 else baseW + #italicCorrPt base + supKern
      val subX = if isPre then 0.0 else baseW + subKern
      val supW = case sup of SOME b => supX + #widthPt b | NONE => baseW
      val subW = case sub of SOME b => subX + #widthPt b | NONE => baseW
      val totalW = Real.max (baseW, Real.max (supW, subW)) + spaceAfter
      val asc = Real.max (if isPre then 0.0 else #ascentPt base,
                  case sup of SOME b => supShift + #ascentPt b | NONE => 0.0)
      val desc = Real.max (if isPre then 0.0 else #descentPt base,
                   case sub of SOME b => subShift + #descentPt b | NONE => 0.0)
    in
      {
        widthPt = totalW,
        ascentPt = asc,
        descentPt = desc,
        subX = subX,
        subY = ~subShift,
        supX = supX,
        supY = supShift
      }
    end

  fun layoutLimitsGeom {mathTable : Ot.math_table, unitsPerEm : int, sizePt : real,
                        isAccent : bool, base : box_metrics,
                        under : box_metrics option, over : box_metrics option} =
    let
      val safeSz = sanitizePosReal sizePt
      val mc = #constants mathTable
      val sc = safeSz / Real.fromInt (Int.max (1, unitsPerEm))
      fun cPt du = Real.fromInt du * sc
      val uGap = cPt (if isAccent then #overbarVerticalGap mc div 2 else #upperLimitGapMin mc)
      val uRise = cPt (if isAccent then 0 else #upperLimitBaselineRiseMin mc)
      val lGap = cPt (#lowerLimitGapMin mc)
      val lDrop = cPt (if isAccent then 0 else #lowerLimitBaselineDropMin mc)
      val icHalf = if isAccent then 0.0 else #italicCorrPt base * 0.5
      val overW = case over of SOME b => #widthPt b | NONE => 0.0
      val underW = case under of SOME b => #widthPt b | NONE => 0.0
      val maxW = Real.max (#widthPt base, Real.max (overW, underW))
      val baseX = (maxW - #widthPt base) * 0.5
      val (overX, overY, overAsc) =
        case over of
          NONE => (0.0, 0.0, #ascentPt base)
        | SOME ob =>
            let
              val shiftUp = Real.max (uRise, #ascentPt base + uGap + #descentPt ob)
              val ox = (maxW - #widthPt ob) * 0.5 + icHalf
            in (ox, shiftUp, shiftUp + #ascentPt ob) end
      val (underX, underY, underDesc) =
        case under of
          NONE => (0.0, 0.0, #descentPt base)
        | SOME ub =>
            let
              val shiftDn = Real.max (lDrop, #descentPt base + lGap + #ascentPt ub)
              val ux = (maxW - #widthPt ub) * 0.5 - icHalf
            in (ux, ~shiftDn, shiftDn + #descentPt ub) end
    in
      {
        widthPt = maxW,
        ascentPt = Real.max (#ascentPt base, overAsc),
        descentPt = Real.max (#descentPt base, underDesc),
        baseX = baseX,
        underX = underX,
        underY = underY,
        overX = overX,
        overY = overY
      }
    end

  fun layoutRadicalGeom {mathTable : Ot.math_table, unitsPerEm : int, sizePt : real,
                         display : bool, radicand : box_metrics, surd : box_metrics,
                         degree : box_metrics option, ruleOverhangPt : real} =
    let
      val safeSz = sanitizePosReal sizePt
      val safeOverhang = sanitizeNonNegReal ruleOverhangPt
      val mc = #constants mathTable
      val sc = safeSz / Real.fromInt (Int.max (1, unitsPerEm))
      fun cPt du = Real.fromInt du * sc
      val vGap = cPt (if display then #radicalDisplayStyleVerticalGap mc else #radicalVerticalGap mc)
      val ruleThick = Real.max (0.4, cPt (#radicalRuleThickness mc))
      val extraAsc = cPt (#radicalExtraAscender mc)
      val clearance = vGap + ruleThick * 0.25
      val surdTop = Real.max (#ascentPt surd, #ascentPt radicand + clearance + ruleThick)
      val surdShiftY = surdTop - #ascentPt surd
      val ruleY = surdTop - ruleThick
      val (degX, degY, degW, degAsc, degDesc) =
        case degree of
          NONE => (0.0, 0.0, 0.0, 0.0, 0.0)
        | SOME db =>
            let
              val kBefore = cPt (#radicalKernBeforeDegree mc)
              val kAfter = cPt (#radicalKernAfterDegree mc)
              val raisePct = Real.fromInt (#radicalDegreeBottomRaisePercent mc) / 100.0
              val dy = (~(#descentPt surd) + surdShiftY) + (#ascentPt surd + #descentPt surd) * raisePct
              val xShift = Real.max (0.0, kBefore + #widthPt db + kAfter)
            in
              (Real.max (0.0, kBefore), dy, xShift, dy + #ascentPt db, Real.max (0.0, #descentPt db - dy))
            end
      val radX = degW + #widthPt surd
      val ruleW = #widthPt radicand + safeOverhang
    in
      {
        widthPt = radX + ruleW,
        ascentPt = Real.max (degAsc, surdTop + extraAsc),
        descentPt = Real.max (degDesc, Real.max (#descentPt radicand, #descentPt surd - surdShiftY)),
        surdX = degW,
        surdY = surdShiftY,
        radX = radX,
        degX = degX,
        degY = degY,
        rule = {xPt = radX, yPt = ruleY, widthPt = ruleW, heightPt = ruleThick}
      }
    end

  (* ---- Layout Engine ---- *)

  fun layoutAst (book : FontBook.t,
                 cfg : {typeface : FontBook.typeface_pair, sizePt : real, style : math_style})
                (rootAst : math_ast) : math_box =
    if not (Real.isFinite (#sizePt cfg)) orelse #sizePt cfg <= 0.0 then emptyBox
    else
    let
      val baseSizePt = #sizePt cfg
      val pair = #typeface cfg
      val resolved = FontBook.resolveMath (book, pair, baseSizePt)
      val mFont = #font resolved
      val effSizePt = #effectiveSizePt resolved
    in
      if not (Real.isFinite effSizePt) orelse effSizePt <= 0.0 then emptyBox
      else
      let
      val mMetrics = OpenType.metrics mFont
      val upm = Real.fromInt (Int.max (1, #unitsPerEm mMetrics))
      val mt = Ot.readMathTable mFont
      val mc = #constants mt

      fun styleScale (st : math_style) : real =
        case st of
          DisplayStyle => 1.0
        | TextStyle => 1.0
        | ScriptStyle => Real.fromInt (Int.max (30, #scriptPercentScaleDown mc)) / 100.0
        | ScriptScriptStyle => Real.fromInt (Int.max (25, #scriptScriptPercentScaleDown mc)) / 100.0

      fun sstyLevel (st : math_style) : int =
        case st of
          DisplayStyle => 0
        | TextStyle => 0
        | ScriptStyle => 1
        | ScriptScriptStyle => 2

      fun ptScale (st : math_style) : real = effSizePt * styleScale st / upm
      fun constPt (st : math_style, du : int) : real = Real.fromInt du * ptScale st
      fun muPt (st : math_style, mu : real) : real = (effSizePt * styleScale st / 18.0) * mu

      fun glyphBoxFromGid (font : OpenType.font, gid : int, cpOpt : int option,
                           szPt : real, useMathIc : bool) : math_box =
        let
          val gm = glyphMetricsPt {
            font = font,
            mathTable = if useMathIc then SOME mt else NONE,
            glyphId = gid,
            sizePt = szPt,
            emptyAscDescFallback = false
          }
        in
          {
            widthPt = #advancePt gm,
            ascentPt = #ascentPt gm,
            descentPt = #descentPt gm,
            italicCorrPt = #italicCorrPt gm,
            prims = [MathGlyph {font = font, glyphId = gid, codepoint = cpOpt,
                                sizePt = szPt, xPt = 0.0, yPt = 0.0}]
          }
        end

      fun resolveGlyphForCp (st : math_style, fs : math_font_style, cp : int, dotless : bool)
          : OpenType.font * int * int =
        let
          val mapped = mapCodepointStyle (fs, cp)
          val (font, rawCp, baseGid) =
            case OpenType.glyphId (mFont, mapped) of
              SOME g => (mFont, mapped, g)
            | NONE =>
                (case OpenType.glyphId (mFont, cp) of
                   SOME g => (mFont, cp, g)
                 | NONE =>
                     let val fb = FontBook.resolveForCodepoint (book, FontBook.mathQuery, cp)
                         val g = case OpenType.glyphId (fb, cp) of SOME x => x | NONE => 0
                     in (fb, cp, g) end)
          val sstyGid =
            let val lv = sstyLevel st
            in if lv > 0 then applyMathGsubFeature (font, "ssty", lv, baseGid) else baseGid end
          val finalGid =
            if not dotless then sstyGid
            else
              let val g1 = applyMathGsubFeature (font, "dtls", 1, sstyGid)
              in
                if g1 <> sstyGid then g1
                else if cp = 105 then
                  (* Fallback to Unicode dotless i / math italic dotless i *)
                  (case OpenType.glyphId (font, 0x1D6A4) of
                     SOME dg => dg
                   | NONE => (case OpenType.glyphId (font, 0x0131) of SOME dg => dg | NONE => sstyGid))
                else if cp = 106 then
                  (case OpenType.glyphId (font, 0x1D6A5) of
                     SOME dg => dg
                   | NONE => (case OpenType.glyphId (font, 0x0237) of SOME dg => dg | NONE => sstyGid))
                else sstyGid
              end
        in
          (font, rawCp, finalGid)
        end

      fun layoutCodepoints (st : math_style, fs : math_font_style, s : string, dotless : bool) : math_box =
        let
          val cps = Utf8.explode s
          val szPt = effSizePt * styleScale st
          fun lp ([], x, asc, desc, lastIc, acc) =
                {widthPt = x, ascentPt = asc, descentPt = desc, italicCorrPt = lastIc, prims = List.rev acc}
            | lp (cp :: rest, x, asc, desc, _, acc) =
                let
                  val (f, rcp, gid) = resolveGlyphForCp (st, fs, cp, dotless)
                  val gb = glyphBoxFromGid (f, gid, SOME rcp, szPt, true)
                  val moved = shiftPrims (x, 0.0, #prims gb)
                in
                  lp (rest, x + #widthPt gb, Real.max (asc, #ascentPt gb),
                      Real.max (desc, #descentPt gb), #italicCorrPt gb,
                      List.revAppend (moved, acc))
                end
        in
          lp (cps, 0.0, 0.0, 0.0, 0.0, [])
        end

      (* Shape \text{...} using the paired prose font at scaled prose sizePt *)
      fun layoutProseText (st : math_style, s : string) : math_box =
        let
          val szPt = baseSizePt * styleScale st
          val opts = FontShape.defaultOptions szPt
          val shaped = FontShape.shapeRun (book, #prose pair, opts, s)
          fun lp ([], x, asc, desc, acc) =
                {widthPt = x, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0, prims = List.rev acc}
            | lp (g :: rest, x, asc, desc, acc) =
                let
                  val fm = OpenType.metrics (#font g)
                  val fUpm = Real.fromInt (Int.max (1, #unitsPerEm fm))
                  val sc = #sizePt g / fUpm
                  val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
                            handle OpenType.OpenTypeError _ =>
                              {glyphId = #glyphId g, advanceWidth = 0, lsb = 0, bbox = G.EmptyBox, contours = []}
                  val (ga, gd) =
                    case #bbox out of
                      G.Box b => (Real.max (0.0, #maxY b * sc + #yOffsetPt g),
                                  Real.max (0.0, ~(#minY b * sc + #yOffsetPt g)))
                    | G.EmptyBox => (0.0, 0.0)
                  val prim = MathGlyph {
                    font = #font g, glyphId = #glyphId g, codepoint = #codepoint g,
                    sizePt = #sizePt g, xPt = x + #xOffsetPt g, yPt = #yOffsetPt g
                  }
                in
                  lp (rest, x + #xAdvancePt g, Real.max (asc, ga), Real.max (desc, gd), prim :: acc)
                end
        in
          lp (shaped, 0.0, 0.0, 0.0, [])
        end

      (* Build extensible vertical glyph (delimiter, display operator, or radical) from MathVariants *)
      fun layoutVertStretch (st : math_style, cp : int, targetHeightPt : real, centerOnAxis : bool)
          : math_box =
        let
          val szPt = effSizePt * styleScale st
          val baseGid = case OpenType.glyphId (mFont, cp) of SOME g => g | NONE => 0
        in
          stretchGlyph {
            mathFont = mFont,
            mathTable = mt,
            codepoint = cp,
            glyphId = baseGid,
            sizePt = szPt,
            isVertical = true,
            targetPt = targetHeightPt,
            centerOnAxis = centerOnAxis
          }
        end

      fun boxMetricsOf (b : math_box) : box_metrics = {
        widthPt = #widthPt b, ascentPt = #ascentPt b,
        descentPt = #descentPt b, italicCorrPt = #italicCorrPt b
      }

      (* Main recursive layout function with depth cap against programmatic deep AST DoS *)
      fun layout (depth : int, st : style_state, fs : math_font_style, ast : math_ast) : math_box =
        if depth > maxLayoutDepth then emptyBox
        else
        let val s = #style st
        in
          case ast of
            MOrd txt =>
              if String.size txt = 0 then emptyBox
              else layoutCodepoints (s, fs, txt, false)

          | MBin txt => layoutCodepoints (s, MathRoman, txt, false)

          | MRel txt => layoutCodepoints (s, MathRoman, txt, false)

          | MOpen txt => layoutCodepoints (s, MathRoman, txt, false)

          | MClose txt => layoutCodepoints (s, MathRoman, txt, false)

          | MPunct txt => layoutCodepoints (s, MathRoman, txt, false)

          | MOp {text, limits = _} =>
              let val cps = Utf8.explode text
              in
                case cps of
                  [cp] =>
                    if s = DisplayStyle andalso cp >= 0x2200 then
                      layoutVertStretch (s, cp, constPt (s, #displayOperatorMinHeight mc), true)
                    else
                      layoutCodepoints (s, MathRoman, text, false)
                | _ =>
                    (* Multi-letter named operator like sin, cos, lim -> upright prose/roman *)
                    layoutCodepoints (s, MathRoman, text, false)
              end

          | MSpace mu =>
              let val safeMu = if Real.isFinite mu then mu else 0.0
              in {widthPt = muPt (s, safeMu), ascentPt = 0.0, descentPt = 0.0, italicCorrPt = 0.0, prims = []} end

          | MText txt => layoutProseText (s, txt)

          | MStyled (fs2, inner) => layout (depth + 1, st, fs2, inner)

          | MRow items => layoutRow (depth + 1, st, fs, items)

          | MFrac {num, den, barThickness} =>
              let
                val numBox = layout (depth + 1, numState st, fs, num)
                val denBox = layout (depth + 1, denState st, fs, den)
                val g = layoutFractionGeom {
                  mathTable = mt,
                  unitsPerEm = #unitsPerEm mMetrics,
                  sizePt = effSizePt * styleScale s,
                  display = (s = DisplayStyle),
                  ruleThicknessPt = barThickness,
                  padXPt = muPt (s, 1.5),
                  numAlign = 0,
                  denAlign = 0,
                  num = boxMetricsOf numBox,
                  den = boxMetricsOf denBox
                }
                val rulePrims = case #rule g of SOME r => [MathRule r] | NONE => []
              in
                {
                  widthPt = #widthPt g,
                  ascentPt = #ascentPt g,
                  descentPt = #descentPt g,
                  italicCorrPt = 0.0,
                  prims = shiftPrims (#numX g, #numY g, #prims numBox)
                          @ shiftPrims (#denX g, #denY g, #prims denBox)
                          @ rulePrims
                }
              end

          | MSqrt {index, radicand} =>
              let
                val radBox = layout (depth + 1, crampState st, fs, radicand)
                val isDisp = (s = DisplayStyle)
                val szPt = effSizePt * styleScale s
                val vGap =
                  constPt (s, if isDisp then #radicalDisplayStyleVerticalGap mc
                              else #radicalVerticalGap mc)
                val ruleThick = Real.max (0.4, constPt (s, #radicalRuleThickness mc))
                val innerH = #ascentPt radBox + #descentPt radBox + vGap + ruleThick * 0.25 + ruleThick
                val surdBox = layoutVertStretch (s, 0x221A, innerH, false)
                val degBoxOpt =
                  Option.map (fn idxAst => layout (depth + 1, {style = ScriptScriptStyle, cramped = false}, fs, idxAst)) index
                val g = layoutRadicalGeom {
                  mathTable = mt,
                  unitsPerEm = #unitsPerEm mMetrics,
                  sizePt = szPt,
                  display = isDisp,
                  radicand = boxMetricsOf radBox,
                  surd = boxMetricsOf surdBox,
                  degree = Option.map boxMetricsOf degBoxOpt,
                  ruleOverhangPt = muPt (s, 1.0)
                }
                val degPrims =
                  case degBoxOpt of
                    NONE => []
                  | SOME db => shiftPrims (#degX g, #degY g, #prims db)
              in
                {
                  widthPt = #widthPt g,
                  ascentPt = #ascentPt g,
                  descentPt = #descentPt g,
                  italicCorrPt = 0.0,
                  prims = degPrims
                          @ shiftPrims (#surdX g, #surdY g, #prims surdBox)
                          @ shiftPrims (#radX g, 0.0, #prims radBox)
                          @ [MathRule (#rule g)]
                }
              end

          | MScript {base, sub, sup} =>
              let
                val useLimits =
                  case base of
                    MOp {limits = SOME true, ...} => true
                  | MOp {limits = SOME false, ...} => false
                  | MOp {limits = NONE, ...} => (s = DisplayStyle)
                  | _ => false
                val baseBox = layout (depth + 1, st, fs, base)
                val supBoxOpt = Option.map (fn a => layout (depth + 1, supState st, fs, a)) sup
                val subBoxOpt = Option.map (fn a => layout (depth + 1, subState st, fs, a)) sub
                val szPt = effSizePt * styleScale s
              in
                if useLimits then
                  let
                    val g = layoutLimitsGeom {
                      mathTable = mt,
                      unitsPerEm = #unitsPerEm mMetrics,
                      sizePt = szPt,
                      isAccent = false,
                      base = boxMetricsOf baseBox,
                      under = Option.map boxMetricsOf subBoxOpt,
                      over = Option.map boxMetricsOf supBoxOpt
                    }
                    val overPrims = case supBoxOpt of SOME sb => shiftPrims (#overX g, #overY g, #prims sb) | NONE => []
                    val underPrims = case subBoxOpt of SOME sb => shiftPrims (#underX g, #underY g, #prims sb) | NONE => []
                  in
                    {
                      widthPt = #widthPt g,
                      ascentPt = #ascentPt g,
                      descentPt = #descentPt g,
                      italicCorrPt = 0.0,
                      prims = shiftPrims (#baseX g, 0.0, #prims baseBox) @ overPrims @ underPrims
                    }
                  end
                else
                  let
                    val lastBaseGid =
                      case List.rev (#prims baseBox) of
                        MathGlyph g :: _ => SOME (#glyphId g)
                      | _ => NONE
                    val g = layoutScriptsGeom {
                      mathTable = mt,
                      unitsPerEm = #unitsPerEm mMetrics,
                      sizePt = szPt,
                      cramped = #cramped st,
                      isPre = false,
                      singleChar = (List.length (#prims baseBox) = 1),
                      baseFirstGid = NONE,
                      baseLastGid = lastBaseGid,
                      base = boxMetricsOf baseBox,
                      sub = Option.map boxMetricsOf subBoxOpt,
                      sup = Option.map boxMetricsOf supBoxOpt
                    }
                    val supPrims = case supBoxOpt of SOME b => shiftPrims (#supX g, #supY g, #prims b) | NONE => []
                    val subPrims = case subBoxOpt of SOME b => shiftPrims (#subX g, #subY g, #prims b) | NONE => []
                  in
                    {
                      widthPt = #widthPt g,
                      ascentPt = #ascentPt g,
                      descentPt = #descentPt g,
                      italicCorrPt = 0.0,
                      prims = #prims baseBox @ supPrims @ subPrims
                    }
                  end
              end

          | MAccent {accent, wide, body} =>
              if accent = "overline" then
                let
                  val bBox = layout (depth + 1, crampState st, fs, body)
                  val gap = constPt (s, #overbarVerticalGap mc)
                  val thick = constPt (s, #overbarRuleThickness mc)
                  val extra = constPt (s, #overbarExtraAscender mc)
                  val barY = #ascentPt bBox + gap
                in
                  {
                    widthPt = #widthPt bBox,
                    ascentPt = barY + thick + extra,
                    descentPt = #descentPt bBox,
                    italicCorrPt = #italicCorrPt bBox,
                    prims = #prims bBox
                            @ [MathRule {xPt = 0.0, yPt = barY, widthPt = #widthPt bBox, heightPt = thick}]
                  }
                end
              else if accent = "underline" then
                let
                  val bBox = layout (depth + 1, st, fs, body)
                  val gap = constPt (s, #underbarVerticalGap mc)
                  val thick = constPt (s, #underbarRuleThickness mc)
                  val extra = constPt (s, #underbarExtraDescender mc)
                  val barY = ~(#descentPt bBox + gap + thick)
                in
                  {
                    widthPt = #widthPt bBox,
                    ascentPt = #ascentPt bBox,
                    descentPt = #descentPt bBox + gap + thick + extra,
                    italicCorrPt = #italicCorrPt bBox,
                    prims = #prims bBox
                            @ [MathRule {xPt = 0.0, yPt = barY, widthPt = #widthPt bBox, heightPt = thick}]
                  }
                end
              else
                let
                  (* Apply dtls (dotless i/j) when accenting a single i or j base *)
                  val bBox =
                    case body of
                      MOrd "i" => layoutCodepoints (s, fs, "i", true)
                    | MOrd "j" => layoutCodepoints (s, fs, "j", true)
                    | _ => layout (depth + 1, crampState st, fs, body)
                  val szPt = effSizePt * styleScale s
                  val sc = ptScale s
                  val accCp = case Utf8.explode accent of c :: _ => c | [] => 0x02C6
                  val baseAccGid = case OpenType.glyphId (mFont, accCp) of SOME g => g | NONE => 0
                  (* For wide accents, try horizontal MathVariants *)
                  val chosenAccGid =
                    if not wide then baseAccGid
                    else
                      case Ot.mathConstruction (mt, false, baseAccGid) of
                        NONE => baseAccGid
                      | SOME constr =>
                          let
                            val targetDu = safeRoundDu (#widthPt bBox, sc)
                            fun pick ([], best) = best
                              | pick ((v : Ot.glyph_variant) :: vr, best) =
                                  if #advanceMeasurement v <= targetDu then pick (vr, #variantGlyph v)
                                  else best
                          in pick (#variants constr, baseAccGid) end
                  val accBox = glyphBoxFromGid (mFont, chosenAccGid, SOME accCp, szPt, false)
                  val baseAttach =
                    case #prims bBox of
                      [MathGlyph g] =>
                        (case Ot.mathTopAccentAttachment (mt, #glyphId g) of
                           SOME v => Real.fromInt v * sc
                         | NONE => #widthPt bBox * 0.5)
                    | _ => #widthPt bBox * 0.5
                  val accAttach =
                    case Ot.mathTopAccentAttachment (mt, chosenAccGid) of
                      SOME v => Real.fromInt v * sc
                    | NONE => #widthPt accBox * 0.5
                  val accBaseH = constPt (s, #accentBaseHeight mc)
                  val shiftY = Real.max (0.0, #ascentPt bBox - accBaseH)
                  val shiftX = baseAttach - accAttach
                  val accTop = shiftY + #ascentPt accBox
                in
                  {
                    widthPt = Real.max (#widthPt bBox, shiftX + #widthPt accBox),
                    ascentPt = Real.max (#ascentPt bBox, accTop),
                    descentPt = #descentPt bBox,
                    italicCorrPt = #italicCorrPt bBox,
                    prims = #prims bBox @ shiftPrims (shiftX, shiftY, #prims accBox)
                  }
                end

          | MDelim {left, right, body} =>
              let
                val bBox = layout (depth + 1, st, fs, body)
                val axis = constPt (s, #axisHeight mc)
                val halfH = Real.max (#ascentPt bBox - axis, #descentPt bBox + axis)
                val targetH = Real.max (2.0 * halfH, constPt (s, #delimitedSubFormulaMinHeight mc) * 0.65)
                fun stretchDelim dStr =
                  case Utf8.explode dStr of
                    [] => emptyBox
                  | cp :: _ => layoutVertStretch (s, cp, targetH, true)
                val lBox = stretchDelim left
                val rBox = stretchDelim right
                val gap = muPt (s, 1.0)
                val bx = if #widthPt lBox > 0.0 then #widthPt lBox + gap else 0.0
                val rx = bx + #widthPt bBox + (if #widthPt rBox > 0.0 then gap else 0.0)
              in
                {
                  widthPt = rx + #widthPt rBox,
                  ascentPt = Real.max (#ascentPt bBox, Real.max (#ascentPt lBox, #ascentPt rBox)),
                  descentPt = Real.max (#descentPt bBox, Real.max (#descentPt lBox, #descentPt rBox)),
                  italicCorrPt = #italicCorrPt rBox,
                  prims = #prims lBox
                          @ shiftPrims (bx, 0.0, #prims bBox)
                          @ shiftPrims (rx, 0.0, #prims rBox)
                }
              end

          | MMatrix {left, right, rows} =>
              let
                val cellStyle = {style = if s = DisplayStyle then TextStyle else s, cramped = false}
                val laidRows = List.map (List.map (fn cell => layout (depth + 1, cellStyle, fs, cell))) rows
                val nCols = List.foldl (fn (r, m) => Int.max (m, List.length r)) 0 laidRows
                val colWidths = Array.array (nCols, 0.0)
                val () =
                  List.app (fn r =>
                    let
                      fun upd (_, []) = ()
                        | upd (c, b :: br) =
                            (if #widthPt b > Array.sub (colWidths, c) then
                               Array.update (colWidths, c, #widthPt b)
                             else ();
                             upd (c + 1, br))
                    in upd (0, r) end) laidRows
                val colGap = muPt (s, 12.0)
                val rowGap = constPt (s, #mathLeading mc) + effSizePt * styleScale s * 0.25
                val minRowAsc = effSizePt * styleScale s * 0.7
                val minRowDesc = effSizePt * styleScale s * 0.25
                val rowMetrics =
                  List.map (fn r =>
                    let
                      val a = List.foldl (fn (b, m) => Real.max (m, #ascentPt b)) minRowAsc r
                      val d = List.foldl (fn (b, m) => Real.max (m, #descentPt b)) minRowDesc r
                    in (a, d) end) laidRows
                val totalH =
                  let
                    fun sumR ([], acc) = acc
                      | sumR ([(a, d)], acc) = acc + a + d
                      | sumR ((a, d) :: rest, acc) = sumR (rest, acc + a + d + rowGap)
                  in sumR (rowMetrics, 0.0) end
                val totalW =
                  let
                    fun sumC (c, acc) =
                      if c >= nCols then acc
                      else sumC (c + 1, acc + Array.sub (colWidths, c) + (if c > 0 then colGap else 0.0))
                  in sumC (0, 0.0) end
                val axis = constPt (s, #axisHeight mc)
                val topY = axis + totalH * 0.5
                fun placeRows ([], _, _, acc) = List.rev acc
                  | placeRows (r :: rr, (ra, rd) :: rmr, curTop, acc) =
                      let
                        val baselineY = curTop - ra
                        fun placeCols (_, [], _, a) = a
                          | placeCols (c, b :: br, curX, a) =
                              let
                                val cw = Array.sub (colWidths, c)
                                val cx = curX + (cw - #widthPt b) * 0.5
                              in
                                placeCols (c + 1, br, curX + cw + colGap,
                                           List.revAppend (shiftPrims (cx, baselineY, #prims b), a))
                              end
                        val acc' = placeCols (0, r, 0.0, acc)
                      in
                        placeRows (rr, rmr, baselineY - rd - rowGap, acc')
                      end
                  | placeRows (_, [], _, acc) = List.rev acc
                val gridBox : math_box = {
                  widthPt = totalW,
                  ascentPt = Real.max (0.0, topY),
                  descentPt = Real.max (0.0, totalH - topY),
                  italicCorrPt = 0.0,
                  prims = placeRows (laidRows, rowMetrics, topY, [])
                }
              in
                if String.size left = 0 andalso String.size right = 0 then gridBox
                else
                  let
                    val targetH = totalH + effSizePt * styleScale s * 0.15
                    fun stretchDelim dStr =
                      case Utf8.explode dStr of
                        [] => emptyBox
                      | cp :: _ => layoutVertStretch (s, cp, targetH, true)
                    val lBox = stretchDelim left
                    val rBox = stretchDelim right
                    val gap = muPt (s, 1.5)
                    val gx = if #widthPt lBox > 0.0 then #widthPt lBox + gap else 0.0
                    val rx = gx + #widthPt gridBox + (if #widthPt rBox > 0.0 then gap else 0.0)
                  in
                    {
                      widthPt = rx + #widthPt rBox,
                      ascentPt = Real.max (#ascentPt gridBox, Real.max (#ascentPt lBox, #ascentPt rBox)),
                      descentPt = Real.max (#descentPt gridBox, Real.max (#descentPt lBox, #descentPt rBox)),
                      italicCorrPt = #italicCorrPt rBox,
                      prims = #prims lBox
                              @ shiftPrims (gx, 0.0, #prims gridBox)
                              @ shiftPrims (rx, 0.0, #prims rBox)
                    }
                  end
              end
        end

      (* Horizontal row layout with unary +/- demotion and 8x8 mu-spacing *)
      and layoutRow (depth : int, st : style_state, fs : math_font_style, items : math_ast list) : math_box =
        if depth > maxLayoutDepth then emptyBox
        else
        let
          val s = #style st
          (* Flatten nested MRow in O(n) with depth cap so unary demotion and spacing see true neighbors *)
          fun flattenAcc (_, [], acc) = acc
            | flattenAcc (d, MRow xs :: r, acc) =
                if d > maxLayoutDepth then flattenAcc (d, r, acc)
                else flattenAcc (d, r, flattenAcc (d + 1, xs, acc))
            | flattenAcc (d, x :: r, acc) = flattenAcc (d, r, x :: acc)
          val flat = List.rev (flattenAcc (0, items, []))

          fun isExplicitSpace (MSpace _) = true
            | isExplicitSpace _ = false

          (* Classify each atom, applying Knuth unary Bin -> Ord demotion ignoring explicit MSpace glue *)
          val rawClasses = Vector.fromList (List.map atomClassOf flat)
          val isSpaceVec = Vector.fromList (List.map isExplicitSpace flat)
          val n = Vector.length rawClasses
          val nextNonSpace = Array.array (n + 1, n)
          fun buildNextSp i =
            if i < 0 then ()
            else
              (Array.update (nextNonSpace, i,
                 if Vector.sub (isSpaceVec, i) then Array.sub (nextNonSpace, i + 1) else i);
               buildNextSp (i - 1))
          val () = buildNextSp (n - 1)
          val effClasses = Array.array (n, COrd)
          fun canPrecedeUnary c =
            c = CBin orelse c = COp orelse c = CRel orelse c = COpen orelse c = CPunct
          fun canFollowUnary c =
            c = CRel orelse c = CClose orelse c = CPunct
          fun resolveClasses (i, prevOpt) =
            if i >= n then ()
            else if Vector.sub (isSpaceVec, i) then
              resolveClasses (i + 1, prevOpt)
            else
              let
                val c = Vector.sub (rawClasses, i)
                val demoted =
                  if c = CBin then
                    let
                      val unaryLeft = case prevOpt of NONE => true | SOME p => canPrecedeUnary p
                      val nxtIdx = Array.sub (nextNonSpace, i + 1)
                      val unaryRight =
                        if nxtIdx >= n then true
                        else canFollowUnary (Vector.sub (rawClasses, nxtIdx))
                    in if unaryLeft orelse unaryRight then COrd else CBin end
                  else c
              in
                Array.update (effClasses, i, demoted);
                resolveClasses (i + 1, SOME demoted)
              end
          val () = resolveClasses (0, NONE)

          fun place (i, [], x, asc, desc, lastIc, _, acc) =
                {widthPt = x, ascentPt = asc, descentPt = desc, italicCorrPt = lastIc, prims = List.rev acc}
            | place (i, ast :: rest, x, asc, desc, _, prevClsOpt, acc) =
                if isExplicitSpace ast then
                  let val spBox = layout (depth + 1, st, fs, ast)
                  in place (i + 1, rest, x + #widthPt spBox, asc, desc, 0.0, prevClsOpt, acc) end
                else
                  let
                    val curCls = Array.sub (effClasses, i)
                    val glue =
                      case prevClsOpt of
                        NONE => 0.0
                      | SOME prevCls => muPt (s, interAtomMu (s, prevCls, curCls))
                    val b = layout (depth + 1, st, fs, ast)
                    val xStart = x + glue
                    val moved = shiftPrims (xStart, 0.0, #prims b)
                  in
                    place (i + 1, rest, xStart + #widthPt b,
                           Real.max (asc, #ascentPt b), Real.max (desc, #descentPt b),
                           #italicCorrPt b, SOME curCls, List.revAppend (moved, acc))
                  end
        in
          place (0, flat, 0.0, 0.0, 0.0, 0.0, NONE, [])
        end
    in
      layout (0, {style = #style cfg, cramped = false}, MathDefault, rootAst)
    end
    end

  fun typeset (book : FontBook.t,
               cfg : {typeface : FontBook.typeface_pair, sizePt : real, style : math_style})
              (latex : string) : math_box =
    layoutAst (book, cfg) (parseLatex latex)

  fun toOutlinesPt (box : math_box) : G.segment list list =
    let
      fun primContours (MathGlyph g) =
            if not (Real.isFinite (#sizePt g)) orelse #sizePt g <= 0.0
               orelse not (Real.isFinite (#xPt g)) orelse not (Real.isFinite (#yPt g)) then []
            else
              (let
                 val fm = OpenType.metrics (#font g)
                 val upm = Real.fromInt (Int.max (1, #unitsPerEm fm))
                 val s = #sizePt g / upm
                 val mat = G.mul (G.translate (#xPt g, #yPt g), G.scale (s, s))
                 val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
               in
                 List.map (List.map (fn seg => G.transformSegment (mat, seg))) (#contours out)
               end
               handle OpenType.OpenTypeError _ => [])
        | primContours (MathRule r) =
            if not (Real.isFinite (#xPt r)) orelse not (Real.isFinite (#yPt r))
               orelse not (Real.isFinite (#widthPt r)) orelse not (Real.isFinite (#heightPt r))
               orelse #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then []
            else
              let
                val x0 = #xPt r
                val y0 = #yPt r
                val x1 = x0 + #widthPt r
                val y1 = y0 + #heightPt r
              in
                [[G.SegLine (G.pt (x0, y0), G.pt (x0, y1)),
                  G.SegLine (G.pt (x0, y1), G.pt (x1, y1)),
                  G.SegLine (G.pt (x1, y1), G.pt (x1, y0)),
                  G.SegLine (G.pt (x1, y0), G.pt (x0, y0))]]
              end
    in
      List.concat (List.map primContours (#prims box))
    end
end
