(* MathmlLatex: Bidirectional LaTeX math <-> Presentation MathML and
   FontMath.math_ast bridge (docs/plans/lib/mathml.md, M8).

   Implements: MATHML_LATEX *)
structure MathmlLatex :> MATHML_LATEX =
struct
  structure T = MathmlTypes
  structure B = MathmlBuild
  structure FM = FontMath

  fun styleToVariant st =
    case st of
      FM.MathDefault => NONE
    | FM.MathRoman => SOME MathmlOpDict.Normal
    | FM.MathBold => SOME MathmlOpDict.Bold
    | FM.MathItalic => SOME MathmlOpDict.Italic
    | FM.MathSans => SOME MathmlOpDict.SansSerif
    | FM.MathMono => SOME MathmlOpDict.Monospace
    | FM.MathCal => SOME MathmlOpDict.Script
    | FM.MathBlackboard => SOME MathmlOpDict.DoubleStruck

  fun variantToStyle v =
    case v of
      MathmlOpDict.Normal => FM.MathRoman
    | MathmlOpDict.Bold => FM.MathBold
    | MathmlOpDict.Italic => FM.MathItalic
    | MathmlOpDict.SansSerif => FM.MathSans
    | MathmlOpDict.Monospace => FM.MathMono
    | MathmlOpDict.Script => FM.MathCal
    | MathmlOpDict.DoubleStruck => FM.MathBlackboard
    | _ => FM.MathDefault

  fun isDigitStr s =
    String.size s > 0 andalso CharVector.all (fn c => Char.isDigit c orelse c = #".") s

  fun fromFontMath (ast : FM.math_ast) : T.node =
    case ast of
      FM.MOrd s => if isDigitStr s then B.mn s else B.mi s
    | FM.MOp {text, limits} =>
        T.Mo {
          attrs = T.emptyAttrs,
          moAttrs = {
            form = SOME MathmlOpDict.Prefix, fence = NONE, separator = NONE, lspace = NONE, rspace = NONE,
            stretchy = NONE, symmetric = NONE, maxsize = NONE, minsize = NONE,
            largeop = SOME true, movablelimits = Option.map not limits, accent = NONE, linebreak = NONE
          },
          parts = [T.TokText text]
        }
    | FM.MBin s => B.mo s
    | FM.MRel s => B.mo s
    | FM.MOpen s => B.mo s
    | FM.MClose s => B.mo s
    | FM.MPunct s => B.mo s
    | FM.MFrac {num, den, barThickness} =>
        T.Mfrac {
          attrs = T.emptyAttrs, num = fromFontMath num, den = fromFontMath den,
          linethickness = Option.map T.Pt barThickness,
          numalign = NONE, denomalign = NONE, bevelled = false
        }
    | FM.MSqrt {index = NONE, radicand} => B.msqrt [fromFontMath radicand]
    | FM.MSqrt {index = SOME idx, radicand} => B.mroot (fromFontMath radicand, fromFontMath idx)
    | FM.MScript {base, sub = SOME s, sup = NONE} =>
        (case base of
           FM.MOp {limits = SOME true, ...} => B.munder (fromFontMath base, fromFontMath s)
         | _ => B.msub (fromFontMath base, fromFontMath s))
    | FM.MScript {base, sub = NONE, sup = SOME p} =>
        (case base of
           FM.MOp {limits = SOME true, ...} => B.mover (fromFontMath base, fromFontMath p)
         | _ => B.msup (fromFontMath base, fromFontMath p))
    | FM.MScript {base, sub = SOME s, sup = SOME p} =>
        (case base of
           FM.MOp {limits = SOME true, ...} => B.munderover (fromFontMath base, fromFontMath s, fromFontMath p)
         | _ => B.msubsup (fromFontMath base, fromFontMath s, fromFontMath p))
    | FM.MScript {base, sub = NONE, sup = NONE} => fromFontMath base
    | FM.MAccent {accent, body, ...} =>
        T.Mover {attrs = T.emptyAttrs, base = fromFontMath body, over = B.mo accent, accent = SOME true}
    | FM.MDelim {left, right, body} =>
        let
          val lPart = if left = "" orelse left = "." then [] else [B.mo left]
          val rPart = if right = "" orelse right = "." then [] else [B.mo right]
        in B.mrow (lPart @ [fromFontMath body] @ rPart) end
    | FM.MMatrix {left, right, rows} =>
        let
          val tbl = B.mtable (List.map (List.map fromFontMath) rows)
          val lPart = if left = "" orelse left = "." then [] else [B.mo left]
          val rPart = if right = "" orelse right = "." then [] else [B.mo right]
        in if null lPart andalso null rPart then tbl else B.mrow (lPart @ [tbl] @ rPart) end
    | FM.MText s => B.mtext s
    | FM.MStyled (st, body) =>
        (case styleToVariant st of
           SOME v => B.withVariant v (fromFontMath body)
         | NONE => fromFontMath body)
    | FM.MSpace mu => B.mspace (T.Em (mu / 18.0))
    | FM.MRow xs => B.mrow (List.map fromFontMath xs)

  fun toFontMath (node : T.node) : FM.math_ast =
    let
      fun conv n =
        case n of
          T.Mi {attrs, parts} =>
            let val base = FM.MOrd (T.tokenText parts)
            in case #mathvariant attrs of SOME v => FM.MStyled (variantToStyle v, base) | NONE => base end
        | T.Mn {parts, ...} => FM.MOrd (T.tokenText parts)
        | T.Mo {parts, moAttrs, ...} =>
            let
              val s = T.tokenText parts
              val e = MathmlOpDict.resolve (s, Option.getOpt (#form moAttrs, MathmlOpDict.Infix))
            in
              if Option.getOpt (#largeop moAttrs, #largeop e) then FM.MOp {text = s, limits = Option.map not (#movablelimits moAttrs)}
              else if Option.getOpt (#fence moAttrs, #fence e) then
                if #form e = MathmlOpDict.Prefix then FM.MOpen s else FM.MClose s
              else if Option.getOpt (#separator moAttrs, #separator e) then FM.MPunct s
              else if #lspace e >= 5 then FM.MRel s
              else FM.MBin s
            end
        | T.Mtext {parts, ...} => FM.MText (T.tokenText parts)
        | T.Ms {lquote, rquote, parts, ...} => FM.MText (Option.getOpt (lquote, "\"") ^ T.tokenText parts ^ Option.getOpt (rquote, "\""))
        | T.Mspace {width, ...} =>
            let val ems = case width of SOME l => T.lengthToPt {emPt = 1.0, exPt = 0.5, refPt = 1.0} l | NONE => 0.0
            in FM.MSpace (ems * 18.0) end
        | T.Mrow {children, ...} => FM.MRow (List.map conv children)
        | T.Mfrac {num, den, linethickness, ...} =>
            FM.MFrac {
              num = conv num, den = conv den,
              barThickness = Option.map (T.lengthToPt {emPt = 12.0, exPt = 6.0, refPt = 0.48}) linethickness
            }
        | T.Msqrt {children, ...} => FM.MSqrt {index = NONE, radicand = FM.MRow (List.map conv children)}
        | T.Mroot {base, index, ...} => FM.MSqrt {index = SOME (conv index), radicand = conv base}
        | T.Msub {base, sub, ...} => FM.MScript {base = conv base, sub = SOME (conv sub), sup = NONE}
        | T.Msup {base, sup, ...} => FM.MScript {base = conv base, sub = NONE, sup = SOME (conv sup)}
        | T.Msubsup {base, sub, sup, ...} => FM.MScript {base = conv base, sub = SOME (conv sub), sup = SOME (conv sup)}
        | T.Munder {base, under, ...} => FM.MScript {base = conv base, sub = SOME (conv under), sup = NONE}
        | T.Mover {base, over, accent, ...} =>
            if accent = SOME true then FM.MAccent {accent = (case over of T.Mo {parts, ...} => T.tokenText parts | _ => "^"), wide = false, body = conv base}
            else FM.MScript {base = conv base, sub = NONE, sup = SOME (conv over)}
        | T.Munderover {base, under, over, ...} => FM.MScript {base = conv base, sub = SOME (conv under), sup = SOME (conv over)}
        | T.Mfenced _ => conv (MathmlXml.expandMfenced n)
        | T.Mtable {rows, ...} =>
            let
              fun rowCells (T.Mtr {cells, ...}) = List.map (fn T.Mtd {children, ...} => FM.MRow (List.map conv children)) cells
                | rowCells (T.Mlabeledtr {cells, ...}) = List.map (fn T.Mtd {children, ...} => FM.MRow (List.map conv children)) cells
            in FM.MMatrix {left = "", right = "", rows = List.map rowCells rows} end
        | T.Mstyle {attrs, children} =>
            let val inner = FM.MRow (List.map conv children)
            in case #mathvariant attrs of SOME v => FM.MStyled (variantToStyle v, inner) | NONE => inner end
        | T.Mpadded {children, ...} => FM.MRow (List.map conv children)
        | T.Menclose {children, ...} => FM.MRow (List.map conv children)
        | T.Merror {children, ...} => FM.MRow (List.map conv children)
        | T.Mphantom _ => FM.MSpace 0.0
        | T.Semantics {body, ...} => conv body
        | T.Cn _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Ci _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Capply _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Cbind _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Cbuiltin _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Ccontainer _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | _ => FM.MOrd ""
    in conv node end

  fun fromLatex {display} (src : string) : T.document =
    let
      val ast =
        FM.parseLatex src
        handle FM.MathParseError {message, ...} =>
          MathmlError.fail (MathmlError.XmlError, "MML-LATEX", message)
    in
      B.math (if display then T.Block else T.Inline) [fromFontMath ast]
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

  fun nodeToLatex (node : T.node) : string =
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
    | T.Mrow {children, ...} => String.concatWith " " (List.filter (fn s => s <> "") (List.map nodeToLatex children))
    | T.Mfrac {num, den, ...} => "\\frac{" ^ nodeToLatex num ^ "}{" ^ nodeToLatex den ^ "}"
    | T.Msqrt {children, ...} => "\\sqrt{" ^ String.concatWith " " (List.map nodeToLatex children) ^ "}"
    | T.Mroot {base, index, ...} => "\\sqrt[" ^ nodeToLatex index ^ "]{" ^ nodeToLatex base ^ "}"
    | T.Msub {base, sub, ...} => nodeToLatex base ^ "_{" ^ nodeToLatex sub ^ "}"
    | T.Msup {base, sup, ...} => nodeToLatex base ^ "^{" ^ nodeToLatex sup ^ "}"
    | T.Msubsup {base, sub, sup, ...} => nodeToLatex base ^ "_{" ^ nodeToLatex sub ^ "}^{" ^ nodeToLatex sup ^ "}"
    | T.Munder {base, under, ...} =>
        let val b = nodeToLatex base
        in if String.isPrefix "\\sum" b orelse String.isPrefix "\\prod" b orelse String.isPrefix "\\lim" b then b ^ "_{" ^ nodeToLatex under ^ "}"
           else "\\underset{" ^ nodeToLatex under ^ "}{" ^ b ^ "}" end
    | T.Mover {base, over, ...} => "\\overset{" ^ nodeToLatex over ^ "}{" ^ nodeToLatex base ^ "}"
    | T.Munderover {base, under, over, ...} => nodeToLatex base ^ "_{" ^ nodeToLatex under ^ "}^{" ^ nodeToLatex over ^ "}"
    | T.Mmultiscripts {base, postScripts, preScripts, ...} =>
        let
          fun fmtP (sb, sp) =
            (case sb of SOME x => "_{" ^ nodeToLatex x ^ "}" | NONE => "")
            ^ (case sp of SOME y => "^{" ^ nodeToLatex y ^ "}" | NONE => "")
          val pre = if null preScripts then "" else "{}" ^ String.concat (List.map fmtP preScripts)
        in pre ^ nodeToLatex base ^ String.concat (List.map fmtP postScripts) end
    | T.Mfenced _ => nodeToLatex (MathmlXml.expandMfenced node)
    | T.Menclose {notations, children, ...} =>
        let val inner = String.concatWith " " (List.map nodeToLatex children)
        in
          if List.exists (fn T.EnclBox => true | T.EnclRoundedbox => true | _ => false) notations then "\\boxed{" ^ inner ^ "}"
          else if List.exists (fn T.EnclUpdiagonalstrike => true | _ => false) notations then "\\cancel{" ^ inner ^ "}"
          else inner
        end
    | T.Mphantom {children, ...} => "\\phantom{" ^ String.concatWith " " (List.map nodeToLatex children) ^ "}"
    | T.Mtable {rows, ...} =>
        let
          fun fmtCell (T.Mtd {children, ...}) = String.concatWith " " (List.map nodeToLatex children)
          fun fmtRow (T.Mtr {cells, ...}) = String.concatWith " & " (List.map fmtCell cells)
            | fmtRow (T.Mlabeledtr {cells, ...}) = String.concatWith " & " (List.map fmtCell cells)
        in "\\begin{matrix}" ^ String.concatWith " \\\\ " (List.map fmtRow rows) ^ "\\end{matrix}" end
    | T.Mstyle {children, ...} => String.concatWith " " (List.map nodeToLatex children)
    | T.Mpadded {children, ...} => String.concatWith " " (List.map nodeToLatex children)
    | T.Merror {children, ...} => String.concatWith " " (List.map nodeToLatex children)
    | T.Semantics {body, ...} => nodeToLatex body
    | T.Cn _ => nodeToLatex (MathmlContent.toPresentation MathmlLimits.defaults node)
    | T.Ci _ => nodeToLatex (MathmlContent.toPresentation MathmlLimits.defaults node)
    | T.Capply _ => nodeToLatex (MathmlContent.toPresentation MathmlLimits.defaults node)
    | T.Cbind _ => nodeToLatex (MathmlContent.toPresentation MathmlLimits.defaults node)
    | T.Cbuiltin _ => nodeToLatex (MathmlContent.toPresentation MathmlLimits.defaults node)
    | T.Ccontainer _ => nodeToLatex (MathmlContent.toPresentation MathmlLimits.defaults node)
    | _ => ""

  fun toLatex (doc : T.document) : string =
    String.concatWith " " (List.filter (fn s => s <> "") (List.map nodeToLatex (#body doc)))
end
