(* MathmlLatex: Pure bidirectional LaTeX math <-> Presentation MathML converter
   with no graphics or font dependency (docs/plans/lib/mathml.md, M8).

   Implements: MATHML_LATEX *)
structure MathmlLatex :> MATHML_LATEX =
struct
  structure T = MathmlTypes
  structure B = MathmlBuild

  val maxNestingDepth = 64

  fun u (cp : int) : string = Utf8.encode cp

  fun isDigitStr s =
    String.size s > 0 andalso CharVector.all (fn c => Char.isDigit c orelse c = #".") s

  fun mkOrdNode s =
    if isDigitStr s then B.mn s else B.mi s

  fun mkLargeOp (text : string, limitsOpt : bool option) : T.node =
    T.Mo {
      attrs = T.emptyAttrs,
      moAttrs = {
        form = SOME MathmlOpDict.Prefix, fence = NONE, separator = NONE, lspace = NONE, rspace = NONE,
        stretchy = NONE, symmetric = NONE, maxsize = NONE, minsize = NONE,
        largeop = SOME true, movablelimits = Option.map not limitsOpt, accent = NONE, linebreak = NONE
      },
      parts = [T.TokText text]
    }

  fun isForcedLimitsNode (n : T.node) : bool =
    case n of
      T.Mo {moAttrs = {largeop = SOME true, movablelimits = SOME false, ...}, ...} => true
    | _ => false

  fun lookupOrdSymbol (cmd : string) : string option =
    case cmd of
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

  fun lookupFontCmd (cmd : string) : MathmlOpDict.math_variant option =
    case cmd of
      "mathrm"     => SOME MathmlOpDict.Normal
    | "rm"         => SOME MathmlOpDict.Normal
    | "mathbf"     => SOME MathmlOpDict.Bold
    | "bf"         => SOME MathmlOpDict.Bold
    | "boldsymbol" => SOME MathmlOpDict.Bold
    | "bm"         => SOME MathmlOpDict.Bold
    | "mathit"     => SOME MathmlOpDict.Italic
    | "it"         => SOME MathmlOpDict.Italic
    | "mathsf"     => SOME MathmlOpDict.SansSerif
    | "mathtt"     => SOME MathmlOpDict.Monospace
    | "mathcal"    => SOME MathmlOpDict.Script
    | "mathfrak"   => SOME MathmlOpDict.Fraktur
    | "mathbb"     => SOME MathmlOpDict.DoubleStruck
    | _ => NONE

  fun lookupAccentCmd (cmd : string) : (string * bool) option =
    case cmd of
      "hat"       => SOME (u 0x02C6, false)
    | "widehat"   => SOME (u 0x02C6, true)
    | "tilde"     => SOME (u 0x02DC, false)
    | "widetilde" => SOME (u 0x02DC, true)
    | "vec"       => SOME (u 0x20D7, false)
    | "bar"       => SOME (u 0x00AF, false)
    | "overline"  => SOME (u 0x00AF, true)
    | "dot"       => SOME (u 0x02D9, false)
    | "ddot"      => SOME (u 0x00A8, false)
    | "acute"     => SOME (u 0x00B4, false)
    | "grave"     => SOME (u 0x0060, false)
    | "check"     => SOME (u 0x02C7, false)
    | "breve"     => SOME (u 0x02D8, false)
    | _ => NONE

  fun lookupSpaceCmd (cmd : string) : real option =
    case cmd of
      ","          => SOME 3.0
    | ":"          => SOME 4.0
    | ";"          => SOME 5.0
    | "!"          => SOME ~3.0
    | " "          => SOME 4.0
    | "thinspace"  => SOME 3.0
    | "medspace"   => SOME 4.0
    | "thickspace" => SOME 5.0
    | "enspace"    => SOME 9.0
    | "quad"       => SOME 18.0
    | "qquad"      => SOME 36.0
    | _ => NONE

  fun fromLatex {display} (src : string) : T.document =
    let
      val n = String.size src
      val maxNodes = #maxNodes MathmlLimits.defaults
      val maxCells = #maxTableCells MathmlLimits.defaults
      val nodeCount = ref 0
      val cellCount = ref 0
      fun err (_, msg) = MathmlError.fail (MathmlError.XmlError, "MML-LATEX", msg)
      fun tickNode () =
        (nodeCount := !nodeCount + 1;
         if !nodeCount > maxNodes then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-LATEX-NODES", "LaTeX math node count exceeds maxNodes")
         else ())
      fun tickCell () =
        (cellCount := !cellCount + 1;
         if !cellCount > maxCells then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-LATEX-CELLS", "LaTeX matrix cell count exceeds maxTableCells")
         else ())

      fun skipWs i =
        if i < n andalso (let val c = String.sub (src, i)
                          in c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" end)
        then skipWs (i + 1)
        else i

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
            else
              (String.str c, i + 1)
          end

      fun readRawBraced (i0 : int) : string * int =
        let val i = skipWs i0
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
                        else
                          lp (j + 2, depth, String.str nx :: "\\" :: acc)
                      end
                    else if c = #"{" then
                      if depth >= maxNestingDepth then
                        err (j, "brace nesting depth exceeds limit (" ^ Int.toString maxNestingDepth ^ ")")
                      else lp (j + 1, depth + 1, "{" :: acc)
                    else if c = #"}" then
                      if depth = 0 then (String.concat (List.rev acc), j + 1)
                      else lp (j + 1, depth - 1, "}" :: acc)
                    else
                      case Utf8.decode (src, j) of
                        SOME (cp, len) => lp (j + len, depth, Utf8.encode cp :: acc)
                      | NONE => lp (j + 1, depth, String.str c :: acc)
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

      fun simplifyRow [] = B.mrow []
        | simplifyRow [x] = x
        | simplifyRow xs = B.mrow xs

      fun parseSeq (i0 : int, depth : int, stopAt : string) : T.node list * int * string =
        let
          val () = if depth > maxNestingDepth then
                     err (i0, "LaTeX math nesting depth exceeds limit (" ^ Int.toString maxNestingDepth ^ ")")
                   else ()

          fun loop (i : int, acc : T.node list) : T.node list * int * string =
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
                        let
                          val (atom, j2) = parseCommandAtom (i, cmd, j, depth)
                          val (atomWithScripts, j3) = parsePostfix (atom, j2, depth)
                        in loop (j3, atomWithScripts :: acc) end
                    end
                  else
                    let
                      val (atom, j2) = parsePrimary (i, depth)
                      val (atomWithScripts, j3) = parsePostfix (atom, j2, depth)
                    in loop (j3, atomWithScripts :: acc) end
                end
            end
        in
          loop (i0, [])
        end

      and parseRequiredArg (i0 : int, depth : int) : T.node * int =
        let
          val () = if depth > maxNestingDepth then
                     err (i0, "LaTeX math nesting depth exceeds limit (" ^ Int.toString maxNestingDepth ^ ")")
                   else ()
          val i = skipWs i0
        in
          if i >= n then err (i, "missing required argument")
          else
            let val c = String.sub (src, i)
            in
              if c = #"{" then
                let val (xs, j, _) = parseSeq (i + 1, depth + 1, "}")
                in (simplifyRow xs, j) end
              else if c = #"\\" then
                let val (cmd, j) = readCmd (i + 1)
                in parseCommandAtom (i, cmd, j, depth + 1) end
              else if c = #"}" orelse c = #"]" orelse c = #"&" orelse c = #"^" orelse c = #"_" then
                err (i, "unexpected '" ^ String.str c ^ "' where argument expected")
              else parsePrimary (i, depth + 1)
            end
        end

      and parsePrimary (i : int, depth : int) : T.node * int =
        let
          val () = tickNode ()
          val c = String.sub (src, i)
        in
          if c = #"{" then
            let val (xs, j, _) = parseSeq (i + 1, depth + 1, "}")
            in (simplifyRow xs, j) end
          else if c = #"+" then (B.mo "+", i + 1)
          else if c = #"-" then (B.mo (u 0x2212), i + 1)
          else if c = #"*" then (B.mo (u 0x2217), i + 1)
          else if c = #"=" orelse c = #"<" orelse c = #">" then (B.mo (String.str c), i + 1)
          else if c = #"(" orelse c = #"[" orelse c = #")" orelse c = #"]"
                  orelse c = #"," orelse c = #";" orelse c = #":" then
            (B.mo (String.str c), i + 1)
          else if c = #"^" orelse c = #"_" then (B.mi "", i)
          else if c = #"'" then (B.mi (u 0x2032), i + 1)
          else
            case Utf8.decode (src, i) of
              SOME (cp, len) => (mkOrdNode (Utf8.encode cp), i + len)
            | NONE => (mkOrdNode (String.str c), i + 1)
        end

      and parsePostfix (base0 : T.node, i0 : int, depth : int) : T.node * int =
        let
          fun setLimits (base, limVal) =
            case base of
              T.Mo {attrs, moAttrs = {form, fence, separator, lspace, rspace, stretchy, symmetric, maxsize, minsize, largeop = SOME true, accent, linebreak, ...}, parts} =>
                T.Mo {
                  attrs = attrs,
                  moAttrs = {
                    form = form, fence = fence, separator = separator, lspace = lspace, rspace = rspace,
                    stretchy = stretchy, symmetric = symmetric, maxsize = maxsize, minsize = minsize,
                    largeop = SOME true, movablelimits = SOME (not limVal), accent = accent, linebreak = linebreak
                  },
                  parts = parts
                }
            | _ => base

          fun applyLimits (base, i) =
            let val i1 = skipWs i
            in
              if i1 < n andalso String.sub (src, i1) = #"\\" then
                let val (cmd, j) = readCmd (i1 + 1)
                in
                  if cmd = "limits" then applyLimits (setLimits (base, true), j)
                  else if cmd = "nolimits" then applyLimits (setLimits (base, false), j)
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
                     let val (subNode, k) = parseRequiredArg (j + 1, depth + 1)
                     in collectScripts (k, SOME subNode, supOpt, primes) end)
              else if j < n andalso String.sub (src, j) = #"^" then
                (case supOpt of
                   SOME _ => err (j, "double superscript")
                 | NONE =>
                     let val (supNode, k) = parseRequiredArg (j + 1, depth + 1)
                     in collectScripts (k, subOpt, SOME supNode, primes) end)
              else (i, subOpt, supOpt, primes)
            end

          val (iEnd, subOpt, supOpt0, primes) = collectScripts (i1, NONE, NONE, 0)
          val supOpt =
            if primes = 0 then supOpt0
            else
              let val pNodes = List.tabulate (primes, fn _ => B.mi (u 0x2032))
              in
                case supOpt0 of
                  NONE => SOME (simplifyRow pNodes)
                | SOME s => SOME (B.mrow (pNodes @ [s]))
              end
          val overUnder = isForcedLimitsNode base
        in
          case (subOpt, supOpt) of
            (NONE, NONE) => (base, iEnd)
          | (SOME sb, NONE) => (if overUnder then B.munder (base, sb) else B.msub (base, sb), iEnd)
          | (NONE, SOME sp) => (if overUnder then B.mover (base, sp) else B.msup (base, sp), iEnd)
          | (SOME sb, SOME sp) => (if overUnder then B.munderover (base, sb, sp) else B.msubsup (base, sb, sp), iEnd)
        end

      and parseCommandAtom (cmdOff : int, cmd : string, j : int, depth : int) : T.node * int =
        let val () = tickNode ()
        in
        if cmd = "frac" orelse cmd = "dfrac" orelse cmd = "tfrac" then
          let
            val (num, j1) = parseRequiredArg (j, depth + 1)
            val (den, j2) = parseRequiredArg (j1, depth + 1)
          in (B.mfrac (num, den), j2) end
        else if cmd = "binom" orelse cmd = "dbinom" orelse cmd = "tbinom" then
          let
            val (num, j1) = parseRequiredArg (j, depth + 1)
            val (den, j2) = parseRequiredArg (j1, depth + 1)
            val frac = T.Mfrac {
              attrs = T.emptyAttrs, num = num, den = den,
              linethickness = SOME (T.Pt 0.0),
              numalign = NONE, denomalign = NONE, bevelled = false
            }
          in (B.mrow [B.mo "(", frac, B.mo ")"], j2) end
        else if cmd = "sqrt" then
          let
            val j0 = skipWs j
            val (idxOpt, j1) =
              if j0 < n andalso String.sub (src, j0) = #"[" then
                let val (xs, k, _) = parseSeq (j0 + 1, depth + 1, "]")
                in (SOME (simplifyRow xs), k) end
              else (NONE, j0)
            val (rad, j2) = parseRequiredArg (j1, depth + 1)
          in
            case idxOpt of
              NONE => (B.msqrt [rad], j2)
            | SOME idx => (B.mroot (rad, idx), j2)
          end
        else if cmd = "left" then
          let
            val (ld, j1) = readDelimiter j
            val (bodyList, j2, _) = parseSeq (j1, depth + 1, "right")
            val (rd, j3) = readDelimiter j2
            val lPart = if ld = "" then [] else [B.mo ld]
            val rPart = if rd = "" then [] else [B.mo rd]
          in (B.mrow (lPart @ [simplifyRow bodyList] @ rPart), j3) end
        else if cmd = "big" orelse cmd = "bigl" orelse cmd = "bigr"
                orelse cmd = "Big" orelse cmd = "Bigl" orelse cmd = "Bigr"
                orelse cmd = "bigg" orelse cmd = "biggl" orelse cmd = "biggr"
                orelse cmd = "Bigg" orelse cmd = "Biggl" orelse cmd = "Biggr" then
          let val (d, j1) = readDelimiter j
          in
            if d = "(" orelse d = "[" orelse d = "{" orelse d = ")" orelse d = "]" orelse d = "}"
               orelse d = u 0x27E8 orelse d = u 0x230A orelse d = u 0x2308
               orelse d = u 0x27E9 orelse d = u 0x230B orelse d = u 0x2309 then
              (B.mo d, j1)
            else (mkOrdNode d, j1)
          end
        else if cmd = "text" orelse cmd = "mbox" orelse cmd = "textrm" orelse cmd = "hbox" then
          let val (txt, j1) = readRawBraced j
          in (B.mtext txt, j1) end
        else if cmd = "operatorname" then
          let val (txt, j1) = readRawBraced j
          in (mkLargeOp (txt, SOME false), j1) end
        else if cmd = "begin" then
          let
            val (envName, j1) = readRawBraced j
            val j2 =
              if envName = "array" then
                let val js = skipWs j1
                in if js < n andalso String.sub (src, js) = #"{" then #2 (readRawBraced js) else js end
              else j1
            fun parseCells (pos, curRow, allRows) =
              let
                val () = tickCell ()
                val (cellItems, nextPos, term) = parseSeq (pos, depth + 1, "env")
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
            val tbl = B.mtable rows
            val lPart = if ld = "" then [] else [B.mo ld]
            val rPart = if rd = "" then [] else [B.mo rd]
          in
            (if null lPart andalso null rPart then tbl else B.mrow (lPart @ [tbl] @ rPart), jEnd)
          end
        else if cmd = "underline" then
          let val (body, j1) = parseRequiredArg (j, depth + 1)
          in (T.Munder {attrs = T.emptyAttrs, base = body, under = B.mo "_", accentunder = SOME true}, j1) end
        else if cmd = "displaystyle" orelse cmd = "textstyle"
                orelse cmd = "scriptstyle" orelse cmd = "scriptscriptstyle" then
          (B.mspace (T.Em 0.0), j)
        else
          case lookupFontCmd cmd of
            SOME v =>
              let val (arg, j1) = parseRequiredArg (j, depth + 1)
              in (B.withVariant v arg, j1) end
          | NONE =>
              (case lookupAccentCmd cmd of
                 SOME (accStr, _) =>
                   let val (body, j1) = parseRequiredArg (j, depth + 1)
                   in (T.Mover {attrs = T.emptyAttrs, base = body, over = B.mo accStr, accent = SOME true}, j1) end
               | NONE =>
                   (case lookupSpaceCmd cmd of
                      SOME mu => (B.mspace (T.Em (mu / 18.0)), j)
                    | NONE =>
                        (case lookupOpSymbol cmd of
                           SOME (t, lim) => (mkLargeOp (t, lim), j)
                         | NONE =>
                             (case lookupBinSymbol cmd of
                                SOME s => (B.mo s, j)
                              | NONE =>
                                  (case lookupRelSymbol cmd of
                                     SOME s => (B.mo s, j)
                                   | NONE =>
                                       (case lookupOrdSymbol cmd of
                                          SOME s => (mkOrdNode s, j)
                                        | NONE =>
                                            (case lookupDelimCmd cmd of
                                               SOME d =>
                                                 if cmd = "{" orelse cmd = "lbrace" orelse cmd = "langle"
                                                    orelse cmd = "lfloor" orelse cmd = "lceil"
                                                    orelse cmd = "lvert" orelse cmd = "lVert"
                                                    orelse cmd = "}" orelse cmd = "rbrace" orelse cmd = "rangle"
                                                    orelse cmd = "rfloor" orelse cmd = "rceil"
                                                    orelse cmd = "rvert" orelse cmd = "rVert" then
                                                   (B.mo d, j)
                                                 else (mkOrdNode d, j)
                                             | NONE => err (cmdOff, "unknown LaTeX command \\" ^ cmd))))))))
        end

      val (items, _, _) = parseSeq (0, 0, "eof")
    in
      B.math (if display then T.Block else T.Inline) [simplifyRow items]
    end

  fun unicodeToLatex (s : string) : string =
    case s of
      "\206\177" => "\\alpha" | "\206\178" => "\\beta" | "\206\179" => "\\gamma"
    | "\206\180" => "\\delta" | "\206\181" => "\\varepsilon" | "\207\181" => "\\epsilon"
    | "\206\182" => "\\zeta" | "\206\183" => "\\eta" | "\206\184" => "\\theta"
    | "\206\187" => "\\lambda" | "\206\188" => "\\mu" | "\206\189" => "\\nu"
    | "\206\190" => "\\xi" | "\207\128" => "\\pi" | "\207\129" => "\\rho"
    | "\207\131" => "\\sigma" | "\207\132" => "\\tau" | "\207\134" => "\\varphi"
    | "\207\149" => "\\phi" | "\207\135" => "\\chi" | "\207\136" => "\\psi" | "\207\137" => "\\omega"
    | "\206\147" => "\\Gamma" | "\206\148" => "\\Delta" | "\206\152" => "\\Theta"
    | "\206\155" => "\\Lambda" | "\206\158" => "\\Xi" | "\206\160" => "\\Pi"
    | "\206\163" => "\\Sigma" | "\206\166" => "\\Phi" | "\206\168" => "\\Psi" | "\206\169" => "\\Omega"
    | "\226\136\158" => "\\infty" | "\226\136\146" => "-" | "\195\151" => "\\times"
    | "\195\183" => "\\div" | "\194\177" => "\\pm" | "\226\136\147" => "\\mp"
    | "\226\139\133" => "\\cdot" | "\226\137\160" => "\\neq" | "\226\137\164" => "\\leq"
    | "\226\137\165" => "\\geq" | "\226\137\136" => "\\approx" | "\226\137\161" => "\\equiv"
    | "\226\136\145" => "\\sum" | "\226\136\143" => "\\prod" | "\226\136\171" => "\\int"
    | "\226\136\130" => "\\partial" | "\226\136\135" => "\\nabla"
    | "\226\136\128" => "\\forall" | "\226\136\131" => "\\exists"
    | "\226\136\136" => "\\in" | "\226\136\137" => "\\notin"
    | "\226\136\170" => "\\cup" | "\226\136\169" => "\\cap"
    | "\226\138\130" => "\\subset" | "\226\138\134" => "\\subseteq"
    | "\226\134\146" => "\\to" | "\226\135\146" => "\\Rightarrow" | "\226\135\148" => "\\Leftrightarrow"
    | "\226\129\161" => "" | "\226\129\162" => " " | "\226\129\163" => ","
    | "\226\133\134" => "\\,d" | "\226\133\135" => "e" | "\226\133\136" => "i"
    | _ => s

  fun nodeToLatex (root : T.node) : string =
    let
      val maxD = #maxDepth MathmlLimits.defaults
      fun go (d : int) (node : T.node) : string =
        if d > maxD then ""
        else
          let val sub = go (d + 1)
          in
            case node of
              T.Mi {attrs, parts} =>
                let val core = unicodeToLatex (T.tokenText parts)
                in
                  case #mathvariant attrs of
                    SOME MathmlOpDict.Bold => "\\mathbf{" ^ core ^ "}"
                  | SOME MathmlOpDict.DoubleStruck => "\\mathbb{" ^ core ^ "}"
                  | SOME MathmlOpDict.Script => "\\mathcal{" ^ core ^ "}"
                  | SOME MathmlOpDict.Fraktur => "\\mathfrak{" ^ core ^ "}"
                  | SOME MathmlOpDict.SansSerif => "\\mathsf{" ^ core ^ "}"
                  | SOME MathmlOpDict.Monospace => "\\mathtt{" ^ core ^ "}"
                  | SOME MathmlOpDict.Normal => if String.size core > 1 then "\\operatorname{" ^ core ^ "}" else "\\mathrm{" ^ core ^ "}"
                  | _ => core
                end
            | T.Mn {parts, ...} => T.tokenText parts
            | T.Mo {parts, ...} => unicodeToLatex (T.tokenText parts)
            | T.Mtext {parts, ...} => "\\text{" ^ T.tokenText parts ^ "}"
            | T.Mspace _ => "\\,"
            | T.Ms {parts, ...} => "\\text{\"" ^ T.tokenText parts ^ "\"}"
            | T.Mrow {children, ...} => String.concatWith " " (List.filter (fn s => s <> "") (List.map sub children))
            | T.Mfrac {num, den, ...} => "\\frac{" ^ sub num ^ "}{" ^ sub den ^ "}"
            | T.Msqrt {children, ...} => "\\sqrt{" ^ String.concatWith " " (List.map sub children) ^ "}"
            | T.Mroot {base, index, ...} => "\\sqrt[" ^ sub index ^ "]{" ^ sub base ^ "}"
            | T.Msub {base, sub = sb, ...} => sub base ^ "_{" ^ sub sb ^ "}"
            | T.Msup {base, sup, ...} => sub base ^ "^{" ^ sub sup ^ "}"
            | T.Msubsup {base, sub = sb, sup, ...} => sub base ^ "_{" ^ sub sb ^ "}^{" ^ sub sup ^ "}"
            | T.Munder {base, under, ...} =>
                let val b = sub base
                in if String.isPrefix "\\sum" b orelse String.isPrefix "\\prod" b orelse String.isPrefix "\\lim" b then b ^ "_{" ^ sub under ^ "}"
                   else "\\underset{" ^ sub under ^ "}{" ^ b ^ "}" end
            | T.Mover {base, over, ...} => "\\overset{" ^ sub over ^ "}{" ^ sub base ^ "}"
            | T.Munderover {base, under, over, ...} => sub base ^ "_{" ^ sub under ^ "}^{" ^ sub over ^ "}"
            | T.Mmultiscripts {base, postScripts, preScripts, ...} =>
                let
                  fun fmtP (sb, sp) =
                    (case sb of SOME x => "_{" ^ sub x ^ "}" | NONE => "")
                    ^ (case sp of SOME y => "^{" ^ sub y ^ "}" | NONE => "")
                  val pre = if null preScripts then "" else "{}" ^ String.concat (List.map fmtP preScripts)
                in pre ^ sub base ^ String.concat (List.map fmtP postScripts) end
            | T.Mfenced _ => sub (MathmlXml.expandMfenced node)
            | T.Menclose {notations, children, ...} =>
                let val inner = String.concatWith " " (List.map sub children)
                in
                  if List.exists (fn T.EnclBox => true | T.EnclRoundedbox => true | _ => false) notations then "\\boxed{" ^ inner ^ "}"
                  else if List.exists (fn T.EnclUpdiagonalstrike => true | _ => false) notations then "\\cancel{" ^ inner ^ "}"
                  else inner
                end
            | T.Mphantom {children, ...} => "\\phantom{" ^ String.concatWith " " (List.map sub children) ^ "}"
            | T.Mtable {rows, ...} =>
                let
                  fun fmtCell (T.Mtd {children, ...}) = String.concatWith " " (List.map sub children)
                  fun fmtRow (T.Mtr {cells, ...}) = String.concatWith " & " (List.map fmtCell cells)
                    | fmtRow (T.Mlabeledtr {cells, ...}) = String.concatWith " & " (List.map fmtCell cells)
                in "\\begin{matrix}" ^ String.concatWith " \\\\ " (List.map fmtRow rows) ^ "\\end{matrix}" end
            | T.Mstyle {children, ...} => String.concatWith " " (List.map sub children)
            | T.Mpadded {children, ...} => String.concatWith " " (List.map sub children)
            | T.Merror {children, ...} => String.concatWith " " (List.map sub children)
            | T.Semantics {body, ...} => sub body
            | T.Cn _ => sub (MathmlContent.toPresentation MathmlLimits.defaults node)
            | T.Ci _ => sub (MathmlContent.toPresentation MathmlLimits.defaults node)
            | T.Csymbol _ => sub (MathmlContent.toPresentation MathmlLimits.defaults node)
            | T.Capply _ => sub (MathmlContent.toPresentation MathmlLimits.defaults node)
            | T.Cbind _ => sub (MathmlContent.toPresentation MathmlLimits.defaults node)
            | T.Cbuiltin _ => sub (MathmlContent.toPresentation MathmlLimits.defaults node)
            | T.Ccontainer _ => sub (MathmlContent.toPresentation MathmlLimits.defaults node)
            | _ => ""
          end
    in go 0 root end

  fun toLatex (doc : T.document) : string =
    String.concatWith " " (List.filter (fn s => s <> "") (List.map nodeToLatex (#body doc)))
end
