(* ISO/IEC 29500-1 section 22.1 Office Math Markup Language (OMML m:)
   with bidirectional FontMath.math_ast & LaTeX bridge (docs/plans/lib/ooxml.md, M4).

   Implements: OOXML_MATH *)
structure OoxmlMath :> OOXML_MATH =
struct
  datatype frac_type = BarFrac | SkewedFrac | LinearFrac | NoBarFrac

  datatype omml =
      MRun of {text : string, script : string option, style : string option, normal : bool}
    | MFrac of {kind : frac_type, num : omml list, den : omml list}
    | MRad of {deg : omml list option, base : omml list}
    | MNary of {chr : string, limLoc : string option, sub : omml list option, sup : omml list option, base : omml list}
    | MSub of {base : omml list, sub : omml list}
    | MSup of {base : omml list, sup : omml list}
    | MSubSup of {base : omml list, sub : omml list, sup : omml list}
    | MPre of {sub : omml list, sup : omml list, base : omml list}
    | MDelim of {begChr : string, sepChr : string, endChr : string, items : omml list list}
    | MMatrix of omml list list list
    | MEqArr of omml list list
    | MFunc of {name : omml list, base : omml list}
    | MAcc of {chr : string, base : omml list}
    | MBar of {pos : string, base : omml list}
    | MBox of omml list
    | MBorderBox of omml list
    | MGroupChr of {chr : string, pos : string option, base : omml list}
    | MLimLow of {base : omml list, lim : omml list}
    | MLimUpp of {base : omml list, lim : omml list}
    | MPhant of omml list
    | MRaw of Xml.element

  type math_expr = {
    isParagraph : bool,
    nodes : omml list,
    raw : Xml.element option
  }

  fun findLoc (el : Xml.element, loc : string) =
    List.find (fn ch => #localName (#name ch) = loc) (Xml.childElements el)
  fun findLocs (el : Xml.element, loc : string) =
    List.filter (fn ch => #localName (#name ch) = loc) (Xml.childElements el)

  fun mAttr (el : Xml.element, loc : string) : string option =
    case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun propVal (el : Xml.element, prName : string, childName : string) : string option =
    Option.mapPartial (fn pr => Option.mapPartial (fn c => mAttr (c, "val")) (findLoc (pr, childName))) (findLoc (el, prName))

  fun parseNode (el : Xml.element) : omml =
    let
      fun subNodes loc =
        case findLoc (el, loc) of
          SOME c => List.map parseNode (Xml.childElements c)
        | NONE => []
      fun subNodesOpt loc =
        case findLoc (el, loc) of
          SOME c =>
            let val ns = List.map parseNode (Xml.childElements c)
            in if null ns then NONE else SOME ns end
        | NONE => NONE
    in
      case #localName (#name el) of
        "r" =>
          let
            val txt = case findLoc (el, "t") of SOME t => Xml.textContent t | NONE => ""
            val scr = propVal (el, "rPr", "scr")
            val sty = propVal (el, "rPr", "sty")
            val nor = isSome (Option.mapPartial (fn pr => findLoc (pr, "nor")) (findLoc (el, "rPr")))
          in MRun {text = txt, script = scr, style = sty, normal = nor} end
      | "f" =>
          let
            val k =
              case propVal (el, "fPr", "type") of
                SOME "skw" => SkewedFrac
              | SOME "lin" => LinearFrac
              | SOME "noBar" => NoBarFrac
              | _ => BarFrac
          in MFrac {kind = k, num = subNodes "num", den = subNodes "den"} end
      | "rad" => MRad {deg = subNodesOpt "deg", base = subNodes "e"}
      | "nary" =>
          MNary {
            chr = Option.getOpt (propVal (el, "naryPr", "chr"), "\226\136\171"), (* integral U+222B *)
            limLoc = propVal (el, "naryPr", "limLoc"),
            sub = subNodesOpt "sub",
            sup = subNodesOpt "sup",
            base = subNodes "e"
          }
      | "sSub" => MSub {base = subNodes "e", sub = subNodes "sub"}
      | "sSup" => MSup {base = subNodes "e", sup = subNodes "sup"}
      | "sSubSup" => MSubSup {base = subNodes "e", sub = subNodes "sub", sup = subNodes "sup"}
      | "sPre" => MPre {sub = subNodes "sub", sup = subNodes "sup", base = subNodes "e"}
      | "d" =>
          MDelim {
            begChr = Option.getOpt (propVal (el, "dPr", "begChr"), "("),
            sepChr = Option.getOpt (propVal (el, "dPr", "sepChr"), "|"),
            endChr = Option.getOpt (propVal (el, "dPr", "endChr"), ")"),
            items = List.map (fn c => List.map parseNode (Xml.childElements c)) (findLocs (el, "e"))
          }
      | "m" =>
          MMatrix (List.map (fn mr => List.map (fn e => List.map parseNode (Xml.childElements e)) (findLocs (mr, "e")))
                            (findLocs (el, "mr")))
      | "eqArr" =>
          MEqArr (List.map (fn e => List.map parseNode (Xml.childElements e)) (findLocs (el, "e")))
      | "func" => MFunc {name = subNodes "fName", base = subNodes "e"}
      | "acc" => MAcc {chr = Option.getOpt (propVal (el, "accPr", "chr"), "^"), base = subNodes "e"}
      | "bar" => MBar {pos = Option.getOpt (propVal (el, "barPr", "pos"), "top"), base = subNodes "e"}
      | "box" => MBox (subNodes "e")
      | "borderBox" => MBorderBox (subNodes "e")
      | "groupChr" => MGroupChr {chr = Option.getOpt (propVal (el, "groupChrPr", "chr"), "_"),
                                 pos = propVal (el, "groupChrPr", "pos"), base = subNodes "e"}
      | "limLow" => MLimLow {base = subNodes "e", lim = subNodes "lim"}
      | "limUpp" => MLimUpp {base = subNodes "e", lim = subNodes "lim"}
      | "phant" => MPhant (subNodes "e")
      | _ => MRaw el
    end

  fun parseElement (el : Xml.element) : math_expr option =
    case #localName (#name el) of
      "oMathPara" =>
        let
          val maths = findLocs (el, "oMath")
          val nodes = List.concat (List.map (fn m => List.map parseNode (Xml.childElements m)) maths)
        in SOME {isParagraph = true, nodes = nodes, raw = SOME el} end
    | "oMath" =>
        SOME {isParagraph = false, nodes = List.map parseNode (Xml.childElements el), raw = SOME el}
    | _ => NONE

  fun writeElement (conf : OoxmlNs.conformance) ({isParagraph, nodes, ...} : math_expr) : Xml.element =
    let
      val m = XmlBuild.ns {prefix = SOME "m", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsMath)}
      fun mVal (loc, v) = #node m loc [#attr m ("val", v)] []
      fun wrList ns = List.map wrNode ns
      and wrE ns = #node m "e" [] (wrList ns)
      and wrNode n =
        case n of
          MRun {text, script, style, normal} =>
            let
              val prItems =
                (if normal then [#node m "nor" [] []] else [])
                @ (case script of SOME s => [mVal ("scr", s)] | NONE => [])
                @ (case style of SOME s => [mVal ("sty", s)] | NONE => [])
              val prNode = if null prItems then [] else [#node m "rPr" [] prItems]
              val tAttrs =
                if size text > 0 andalso (String.sub (text, 0) = #" " orelse String.sub (text, size text - 1) = #" ")
                then [XmlBuild.xmlSpace true] else []
            in #node m "r" [] (prNode @ [#node m "t" tAttrs [XmlBuild.txt text]]) end
        | MFrac {kind, num, den} =>
            let
              val kStr = case kind of BarFrac => "bar" | SkewedFrac => "skw" | LinearFrac => "lin" | NoBarFrac => "noBar"
            in
              #node m "f" [] [
                #node m "fPr" [] [mVal ("type", kStr)],
                #node m "num" [] (wrList num),
                #node m "den" [] (wrList den)
              ]
            end
        | MRad {deg, base} =>
            let
              val (pr, degN) =
                case deg of
                  NONE => (#node m "radPr" [] [mVal ("degHide", "1")], #node m "deg" [] [])
                | SOME d => (#node m "radPr" [] [], #node m "deg" [] (wrList d))
            in #node m "rad" [] [pr, degN, wrE base] end
        | MNary {chr, limLoc, sub, sup, base} =>
            let
              val prChs =
                [mVal ("chr", chr)]
                @ (case limLoc of SOME ll => [mVal ("limLoc", ll)] | NONE => [])
                @ (if isSome sub then [] else [mVal ("subHide", "1")])
                @ (if isSome sup then [] else [mVal ("supHide", "1")])
            in
              #node m "nary" [] [
                #node m "naryPr" [] prChs,
                #node m "sub" [] (wrList (Option.getOpt (sub, []))),
                #node m "sup" [] (wrList (Option.getOpt (sup, []))),
                wrE base
              ]
            end
        | MSub {base, sub} => #node m "sSub" [] [wrE base, #node m "sub" [] (wrList sub)]
        | MSup {base, sup} => #node m "sSup" [] [wrE base, #node m "sup" [] (wrList sup)]
        | MSubSup {base, sub, sup} => #node m "sSubSup" [] [wrE base, #node m "sub" [] (wrList sub), #node m "sup" [] (wrList sup)]
        | MPre {sub, sup, base} => #node m "sPre" [] [#node m "sub" [] (wrList sub), #node m "sup" [] (wrList sup), wrE base]
        | MDelim {begChr, sepChr, endChr, items} =>
            #node m "d" [] (
              #node m "dPr" [] [mVal ("begChr", begChr), mVal ("sepChr", sepChr), mVal ("endChr", endChr)]
              :: List.map wrE items
            )
        | MMatrix rows =>
            #node m "m" [] (List.map (fn row => #node m "mr" [] (List.map wrE row)) rows)
        | MEqArr rows => #node m "eqArr" [] (List.map wrE rows)
        | MFunc {name, base} => #node m "func" [] [#node m "fName" [] (wrList name), wrE base]
        | MAcc {chr, base} => #node m "acc" [] [#node m "accPr" [] [mVal ("chr", chr)], wrE base]
        | MBar {pos, base} => #node m "bar" [] [#node m "barPr" [] [mVal ("pos", pos)], wrE base]
        | MBox b => #node m "box" [] [wrE b]
        | MBorderBox b => #node m "borderBox" [] [wrE b]
        | MGroupChr {chr, pos, base} =>
            #node m "groupChr" [] [
              #node m "groupChrPr" [] (mVal ("chr", chr) :: (case pos of SOME p => [mVal ("pos", p)] | NONE => [])),
              wrE base
            ]
        | MLimLow {base, lim} => #node m "limLow" [] [wrE base, #node m "lim" [] (wrList lim)]
        | MLimUpp {base, lim} => #node m "limUpp" [] [wrE base, #node m "lim" [] (wrList lim)]
        | MPhant b => #node m "phant" [] [wrE b]
        | MRaw e => Xml.Element e
      val oMathEl = #el m "oMath" [#decl m] (wrList nodes)
    in
      if isParagraph then #el m "oMathPara" [#decl m] [Xml.Element oMathEl]
      else oMathEl
    end

  fun linList ns = String.concat (List.map linNode ns)
  and linNode n =
    case n of
      MRun {text, ...} => text
    | MFrac {num, den, ...} => "(" ^ linList num ^ ")/(" ^ linList den ^ ")"
    | MRad {deg = NONE, base} => "sqrt(" ^ linList base ^ ")"
    | MRad {deg = SOME d, base} => "root[" ^ linList d ^ "](" ^ linList base ^ ")"
    | MNary {chr, sub, sup, base, ...} =>
        chr ^ (case sub of SOME s => "_" ^ linList s | NONE => "")
            ^ (case sup of SOME s => "^" ^ linList s | NONE => "")
            ^ "(" ^ linList base ^ ")"
    | MSub {base, sub} => linList base ^ "_" ^ linList sub
    | MSup {base, sup} => linList base ^ "^" ^ linList sup
    | MSubSup {base, sub, sup} => linList base ^ "_" ^ linList sub ^ "^" ^ linList sup
    | MPre {sub, sup, base} => "_" ^ linList sub ^ "^" ^ linList sup ^ linList base
    | MDelim {begChr, sepChr, endChr, items} => begChr ^ String.concatWith sepChr (List.map linList items) ^ endChr
    | MMatrix rows => "[" ^ String.concatWith "; " (List.map (fn r => String.concatWith ", " (List.map linList r)) rows) ^ "]"
    | MEqArr rows => String.concatWith "\n" (List.map linList rows)
    | MFunc {name, base} => linList name ^ "(" ^ linList base ^ ")"
    | MAcc {chr, base} => chr ^ "(" ^ linList base ^ ")"
    | MBar {base, ...} => "bar(" ^ linList base ^ ")"
    | MBox b => linList b
    | MBorderBox b => linList b
    | MGroupChr {base, ...} => linList base
    | MLimLow {base, lim} => linList base ^ "_" ^ linList lim
    | MLimUpp {base, lim} => linList base ^ "^" ^ linList lim
    | MPhant _ => ""
    | MRaw e => Xml.textContent e

  fun toPlainText ({nodes, ...} : math_expr) = linList nodes

  (* ---- Bidirectional FontMath.math_ast <-> OMML bridge ---- *)

  fun ommlListToAst ns =
    case List.map ommlToAst ns of
      [x] => x
    | xs => FontMath.MRow xs

  and ommlToAst n =
    case n of
      MRun {text, normal = true, ...} => FontMath.MText text
    | MRun {text, style = SOME "b", ...} => FontMath.MStyled (FontMath.MathBold, FontMath.MOrd text)
    | MRun {text, style = SOME "p", ...} => FontMath.MStyled (FontMath.MathRoman, FontMath.MOrd text)
    | MRun {text, ...} =>
        if text = "+" orelse text = "-" then FontMath.MBin text
        else if text = "=" orelse text = "<" orelse text = ">" then FontMath.MRel text
        else FontMath.MOrd text
    | MFrac {kind, num, den} =>
        FontMath.MFrac {
          num = ommlListToAst num,
          den = ommlListToAst den,
          barThickness = case kind of NoBarFrac => SOME 0.0 | _ => NONE
        }
    | MRad {deg, base} => FontMath.MSqrt {index = Option.map ommlListToAst deg, radicand = ommlListToAst base}
    | MNary {chr, sub, sup, base, ...} =>
        FontMath.MRow [
          FontMath.MScript {base = FontMath.MOp {text = chr, limits = NONE},
                            sub = Option.map ommlListToAst sub, sup = Option.map ommlListToAst sup},
          ommlListToAst base
        ]
    | MSub {base, sub} => FontMath.MScript {base = ommlListToAst base, sub = SOME (ommlListToAst sub), sup = NONE}
    | MSup {base, sup} => FontMath.MScript {base = ommlListToAst base, sub = NONE, sup = SOME (ommlListToAst sup)}
    | MSubSup {base, sub, sup} => FontMath.MScript {base = ommlListToAst base, sub = SOME (ommlListToAst sub), sup = SOME (ommlListToAst sup)}
    | MPre {sub, sup, base} =>
        FontMath.MRow [FontMath.MScript {base = FontMath.MOrd "", sub = SOME (ommlListToAst sub), sup = SOME (ommlListToAst sup)}, ommlListToAst base]
    | MDelim {begChr, endChr, items, ...} =>
        FontMath.MDelim {left = begChr, right = endChr, body = FontMath.MRow (List.map ommlListToAst items)}
    | MMatrix rows =>
        FontMath.MMatrix {left = "", right = "", rows = List.map (List.map ommlListToAst) rows}
    | MEqArr rows => FontMath.MMatrix {left = "", right = "", rows = List.map (fn r => [ommlListToAst r]) rows}
    | MFunc {name, base} => FontMath.MRow [ommlListToAst name, ommlListToAst base]
    | MAcc {chr, base} => FontMath.MAccent {accent = chr, wide = false, body = ommlListToAst base}
    | MBar {base, ...} => FontMath.MAccent {accent = "\226\128\190", wide = true, body = ommlListToAst base}
    | MBox b => ommlListToAst b
    | MBorderBox b => ommlListToAst b
    | MGroupChr {base, ...} => ommlListToAst base
    | MLimLow {base, lim} => FontMath.MScript {base = ommlListToAst base, sub = SOME (ommlListToAst lim), sup = NONE}
    | MLimUpp {base, lim} => FontMath.MScript {base = ommlListToAst base, sub = NONE, sup = SOME (ommlListToAst lim)}
    | MPhant _ => FontMath.MOrd ""
    | MRaw e => FontMath.MText (Xml.textContent e)

  fun toFontMath ({nodes, ...} : math_expr) = ommlListToAst nodes

  fun astToOmml (ast : FontMath.math_ast) : omml list =
    case ast of
      FontMath.MOrd s => [MRun {text = s, script = NONE, style = NONE, normal = false}]
    | FontMath.MOp {text, ...} => [MRun {text = text, script = NONE, style = SOME "p", normal = false}]
    | FontMath.MBin s => [MRun {text = s, script = NONE, style = SOME "p", normal = false}]
    | FontMath.MRel s => [MRun {text = s, script = NONE, style = SOME "p", normal = false}]
    | FontMath.MOpen s => [MRun {text = s, script = NONE, style = SOME "p", normal = false}]
    | FontMath.MClose s => [MRun {text = s, script = NONE, style = SOME "p", normal = false}]
    | FontMath.MPunct s => [MRun {text = s, script = NONE, style = SOME "p", normal = false}]
    | FontMath.MFrac {num, den, barThickness} =>
        let val k = case barThickness of SOME t => if Real.<= (t, 0.0) then NoBarFrac else BarFrac | NONE => BarFrac
        in [MFrac {kind = k, num = astToOmml num, den = astToOmml den}] end
    | FontMath.MSqrt {index, radicand} =>
        [MRad {deg = Option.map astToOmml index, base = astToOmml radicand}]
    | FontMath.MScript {base, sub = SOME sb, sup = SOME sp} =>
        [MSubSup {base = astToOmml base, sub = astToOmml sb, sup = astToOmml sp}]
    | FontMath.MScript {base, sub = SOME sb, sup = NONE} =>
        [MSub {base = astToOmml base, sub = astToOmml sb}]
    | FontMath.MScript {base, sub = NONE, sup = SOME sp} =>
        [MSup {base = astToOmml base, sup = astToOmml sp}]
    | FontMath.MScript {base, sub = NONE, sup = NONE} => astToOmml base
    | FontMath.MAccent {accent, body, ...} => [MAcc {chr = accent, base = astToOmml body}]
    | FontMath.MDelim {left, right, body} =>
        [MDelim {begChr = left, sepChr = "|", endChr = right, items = [astToOmml body]}]
    | FontMath.MMatrix {left, right, rows} =>
        let val mat = MMatrix (List.map (List.map astToOmml) rows)
        in
          if size left = 0 andalso size right = 0 then [mat]
          else [MDelim {begChr = left, sepChr = "|", endChr = right, items = [[mat]]}]
        end
    | FontMath.MText s => [MRun {text = s, script = NONE, style = SOME "p", normal = true}]
    | FontMath.MStyled (st, body) =>
        let
          val (scr, sty) =
            case st of
              FontMath.MathBold => (NONE, SOME "b")
            | FontMath.MathRoman => (NONE, SOME "p")
            | FontMath.MathItalic => (NONE, SOME "i")
            | FontMath.MathSans => (SOME "sans-serif", NONE)
            | FontMath.MathMono => (SOME "monospace", NONE)
            | FontMath.MathCal => (SOME "script", NONE)
            | FontMath.MathBlackboard => (SOME "double-struck", NONE)
            | FontMath.MathDefault => (NONE, NONE)
          fun tagRun (MRun {text, normal, ...}) = MRun {text = text, script = scr, style = sty, normal = normal}
            | tagRun other = other
        in List.map tagRun (astToOmml body) end
    | FontMath.MSpace _ => [MRun {text = " ", script = NONE, style = SOME "p", normal = true}]
    | FontMath.MRow xs => List.concat (List.map astToOmml xs)

  fun fromFontMath {isParagraph} ast : math_expr =
    {isParagraph = isParagraph, nodes = astToOmml ast, raw = NONE}

  fun fromLatex {isParagraph} latex : math_expr =
    fromFontMath {isParagraph = isParagraph} (FontMath.parseLatex latex)

  (* ---- ISO/IEC 29500-1 section 22.1 Bidirectional OMML <-> W3C MathML ---- *)

  fun ommlNodesToMathml (ns : omml list) : MathmlTypes.node =
    case List.map ommlToMathml ns of
      [single] => single
    | many => MathmlBuild.mrow many

  and ommlToMathml (n : omml) : MathmlTypes.node =
    case n of
      MRun {text, script, style, normal} =>
        let
          val baseNode =
            if normal then MathmlBuild.mtext text
            else if String.size text > 0 andalso CharVector.all (fn c => Char.isDigit c orelse c = #".") text then
              MathmlBuild.mn text
            else if Option.isSome (MathmlOpDict.lookup (text, MathmlOpDict.Infix))
                    orelse Option.isSome (MathmlOpDict.lookup (text, MathmlOpDict.Prefix)) then
              MathmlBuild.mo text
            else MathmlBuild.mi text
          val mvOpt =
            case (script, style) of
              (SOME "double-struck", _) => SOME MathmlOpDict.DoubleStruck
            | (SOME "script", _) => SOME MathmlOpDict.Script
            | (SOME "fraktur", _) => SOME MathmlOpDict.Fraktur
            | (SOME "sans-serif", _) => SOME MathmlOpDict.SansSerif
            | (SOME "monospace", _) => SOME MathmlOpDict.Monospace
            | (_, SOME "b") => SOME MathmlOpDict.Bold
            | (_, SOME "bi") => SOME MathmlOpDict.BoldItalic
            | (_, SOME "p") => SOME MathmlOpDict.Normal
            | (_, SOME "i") => SOME MathmlOpDict.Italic
            | _ => NONE
        in
          case mvOpt of
            SOME v => MathmlBuild.withVariant v baseNode
          | NONE => baseNode
        end
    | MFrac {kind, num, den} =>
        MathmlTypes.Mfrac {
          attrs = MathmlTypes.emptyAttrs,
          num = ommlNodesToMathml num, den = ommlNodesToMathml den,
          linethickness = case kind of NoBarFrac => SOME (MathmlTypes.Pt 0.0) | _ => NONE,
          numalign = NONE, denomalign = NONE,
          bevelled = (kind = SkewedFrac orelse kind = LinearFrac)
        }
    | MRad {deg = NONE, base} => MathmlBuild.msqrt [ommlNodesToMathml base]
    | MRad {deg = SOME d, base} => MathmlBuild.mroot (ommlNodesToMathml base, ommlNodesToMathml d)
    | MNary {chr, limLoc, sub, sup, base} =>
        let
          val opN = MathmlBuild.mo chr
          val isUndOvr = (limLoc = SOME "undOvr")
          val head =
            case (sub, sup, isUndOvr) of
              (SOME sb, SOME sp, true) => MathmlBuild.munderover (opN, ommlNodesToMathml sb, ommlNodesToMathml sp)
            | (SOME sb, SOME sp, false) => MathmlBuild.msubsup (opN, ommlNodesToMathml sb, ommlNodesToMathml sp)
            | (SOME sb, NONE, true) => MathmlBuild.munder (opN, ommlNodesToMathml sb)
            | (SOME sb, NONE, false) => MathmlBuild.msub (opN, ommlNodesToMathml sb)
            | (NONE, SOME sp, true) => MathmlBuild.mover (opN, ommlNodesToMathml sp)
            | (NONE, SOME sp, false) => MathmlBuild.msup (opN, ommlNodesToMathml sp)
            | (NONE, NONE, _) => opN
        in MathmlBuild.mrow [head, ommlNodesToMathml base] end
    | MSub {base, sub} => MathmlBuild.msub (ommlNodesToMathml base, ommlNodesToMathml sub)
    | MSup {base, sup} => MathmlBuild.msup (ommlNodesToMathml base, ommlNodesToMathml sup)
    | MSubSup {base, sub, sup} => MathmlBuild.msubsup (ommlNodesToMathml base, ommlNodesToMathml sub, ommlNodesToMathml sup)
    | MPre {sub, sup, base} =>
        MathmlTypes.Mmultiscripts {
          attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml base,
          postScripts = [], preScripts = [(SOME (ommlNodesToMathml sub), SOME (ommlNodesToMathml sup))]
        }
    | MDelim {begChr, sepChr, endChr, items} =>
        MathmlBuild.mfenced {openDelim = begChr, closeDelim = endChr, separators = sepChr} (List.map ommlNodesToMathml items)
    | MMatrix rows => MathmlBuild.mtable (List.map (List.map ommlNodesToMathml) rows)
    | MEqArr rows => MathmlBuild.mtable (List.map (fn r => [ommlNodesToMathml r]) rows)
    | MFunc {name, base} => MathmlBuild.mrow [ommlNodesToMathml name, MathmlBuild.mo "\226\129\161", ommlNodesToMathml base]
    | MAcc {chr, base} => MathmlTypes.Mover {attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml base, over = MathmlBuild.mo chr, accent = SOME true}
    | MBar {pos, base} =>
        if pos = "bot" then MathmlTypes.Munder {attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml base, under = MathmlBuild.mo "_", accentunder = SOME true}
        else MathmlTypes.Mover {attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml base, over = MathmlBuild.mo "\226\128\190", accent = SOME true}
    | MBox b => ommlNodesToMathml b
    | MBorderBox b => MathmlBuild.menclose [MathmlTypes.EnclBox] [ommlNodesToMathml b]
    | MGroupChr {chr, pos, base} =>
        if pos = SOME "top" then MathmlBuild.mover (ommlNodesToMathml base, MathmlBuild.mo chr)
        else MathmlBuild.munder (ommlNodesToMathml base, MathmlBuild.mo chr)
    | MLimLow {base, lim} => MathmlBuild.munder (ommlNodesToMathml base, ommlNodesToMathml lim)
    | MLimUpp {base, lim} => MathmlBuild.mover (ommlNodesToMathml base, ommlNodesToMathml lim)
    | MPhant b => MathmlTypes.Mphantom {attrs = MathmlTypes.emptyAttrs, children = [ommlNodesToMathml b]}
    | MRaw e => MathmlTypes.RawElem e

  fun toMathml ({isParagraph, nodes, ...} : math_expr) : MathmlTypes.document =
    MathmlBuild.math (if isParagraph then MathmlTypes.Block else MathmlTypes.Inline) (List.map ommlToMathml nodes)

  fun mathmlNodeToOmml (n : MathmlTypes.node) : omml list =
    case n of
      MathmlTypes.Mi {attrs, parts} =>
        let
          val (scr, sty) =
            case #mathvariant attrs of
              SOME MathmlOpDict.Bold => (NONE, SOME "b")
            | SOME MathmlOpDict.BoldItalic => (NONE, SOME "bi")
            | SOME MathmlOpDict.Normal => (NONE, SOME "p")
            | SOME MathmlOpDict.DoubleStruck => (SOME "double-struck", NONE)
            | SOME MathmlOpDict.Script => (SOME "script", NONE)
            | SOME MathmlOpDict.Fraktur => (SOME "fraktur", NONE)
            | SOME MathmlOpDict.SansSerif => (SOME "sans-serif", NONE)
            | SOME MathmlOpDict.Monospace => (SOME "monospace", NONE)
            | _ => (NONE, NONE)
        in [MRun {text = MathmlTypes.tokenText parts, script = scr, style = sty, normal = false}] end
    | MathmlTypes.Mn {parts, ...} => [MRun {text = MathmlTypes.tokenText parts, script = NONE, style = SOME "p", normal = false}]
    | MathmlTypes.Mo {parts, ...} => [MRun {text = MathmlTypes.tokenText parts, script = NONE, style = SOME "p", normal = false}]
    | MathmlTypes.Mtext {parts, ...} => [MRun {text = MathmlTypes.tokenText parts, script = NONE, style = SOME "p", normal = true}]
    | MathmlTypes.Mrow {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Mfrac {num, den, linethickness, bevelled, ...} =>
        let
          val k =
            if bevelled then SkewedFrac
            else case linethickness of
              SOME (MathmlTypes.Pt x) => if Real.<= (x, 0.0) then NoBarFrac else BarFrac
            | SOME (MathmlTypes.Unitless x) => if Real.<= (x, 0.0) then NoBarFrac else BarFrac
            | _ => BarFrac
        in [MFrac {kind = k, num = mathmlNodeToOmml num, den = mathmlNodeToOmml den}] end
    | MathmlTypes.Msqrt {children, ...} => [MRad {deg = NONE, base = List.concat (List.map mathmlNodeToOmml children)}]
    | MathmlTypes.Mroot {base, index, ...} => [MRad {deg = SOME (mathmlNodeToOmml index), base = mathmlNodeToOmml base}]
    | MathmlTypes.Msub {base, sub, ...} => [MSub {base = mathmlNodeToOmml base, sub = mathmlNodeToOmml sub}]
    | MathmlTypes.Msup {base, sup, ...} => [MSup {base = mathmlNodeToOmml base, sup = mathmlNodeToOmml sup}]
    | MathmlTypes.Msubsup {base, sub, sup, ...} => [MSubSup {base = mathmlNodeToOmml base, sub = mathmlNodeToOmml sub, sup = mathmlNodeToOmml sup}]
    | MathmlTypes.Munder {base, under, ...} => [MLimLow {base = mathmlNodeToOmml base, lim = mathmlNodeToOmml under}]
    | MathmlTypes.Mover {base, over, accent, ...} =>
        if accent = SOME true then
          [MAcc {chr = (case over of MathmlTypes.Mo {parts, ...} => MathmlTypes.tokenText parts | _ => "^"), base = mathmlNodeToOmml base}]
        else [MLimUpp {base = mathmlNodeToOmml base, lim = mathmlNodeToOmml over}]
    | MathmlTypes.Munderover {base, under, over, ...} =>
        [MSubSup {base = mathmlNodeToOmml base, sub = mathmlNodeToOmml under, sup = mathmlNodeToOmml over}]
    | MathmlTypes.Mmultiscripts {base, preScripts, postScripts, ...} =>
        (case preScripts of
           (sb, sp) :: _ =>
             [MPre {sub = Option.getOpt (Option.map mathmlNodeToOmml sb, []), sup = Option.getOpt (Option.map mathmlNodeToOmml sp, []), base = mathmlNodeToOmml base}]
         | [] =>
             (case postScripts of
                (SOME sb, SOME sp) :: _ =>
                  [MSubSup {base = mathmlNodeToOmml base, sub = mathmlNodeToOmml sb, sup = mathmlNodeToOmml sp}]
              | (SOME sb, NONE) :: _ =>
                  [MSub {base = mathmlNodeToOmml base, sub = mathmlNodeToOmml sb}]
              | (NONE, SOME sp) :: _ =>
                  [MSup {base = mathmlNodeToOmml base, sup = mathmlNodeToOmml sp}]
              | _ => mathmlNodeToOmml base))
    | MathmlTypes.Mfenced {openDelim, closeDelim, separators, children, ...} =>
        [MDelim {begChr = openDelim, sepChr = separators, endChr = closeDelim, items = List.map mathmlNodeToOmml children}]
    | MathmlTypes.Menclose {children, ...} => [MBorderBox (List.concat (List.map mathmlNodeToOmml children))]
    | MathmlTypes.Mphantom {children, ...} => [MPhant (List.concat (List.map mathmlNodeToOmml children))]
    | MathmlTypes.Mtable {rows, ...} =>
        let
          fun cellToOmml (MathmlTypes.Mtd {children, ...}) = List.concat (List.map mathmlNodeToOmml children)
          fun rowToOmml (MathmlTypes.Mtr {cells, ...}) = List.map cellToOmml cells
            | rowToOmml (MathmlTypes.Mlabeledtr {cells, ...}) = List.map cellToOmml cells
        in [MMatrix (List.map rowToOmml rows)] end
    | MathmlTypes.Mstyle {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Merror {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Mpadded {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Mspace _ => []
    | MathmlTypes.Ms {parts, lquote, rquote, ...} =>
        let
          val lq = Option.getOpt (lquote, "\"")
          val rq = Option.getOpt (rquote, "\"")
        in
          [MRun {text = lq ^ MathmlTypes.tokenText parts ^ rq, script = NONE, style = SOME "p", normal = true}]
        end
    | MathmlTypes.Mstack {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Mlongdiv {divisor, result, stackRows, ...} =>
        List.concat (List.map mathmlNodeToOmml (result :: divisor :: stackRows))
    | MathmlTypes.Msgroup {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Msrow {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Mscarries {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Mscarry {children, ...} => List.concat (List.map mathmlNodeToOmml children)
    | MathmlTypes.Maction {children, selection, ...} =>
        (case children of
           [] => []
         | _ =>
             let
               val idx = Int.max (0, Int.min (List.length children - 1, selection - 1))
             in
               mathmlNodeToOmml (List.nth (children, idx))
             end)
    | MathmlTypes.Maligngroup _ => []
    | MathmlTypes.Malignmark _ => []
    | MathmlTypes.Msline _ => []
    | MathmlTypes.RawElem _ => []
    | MathmlTypes.Semantics {body, ...} => mathmlNodeToOmml body
    | (other as MathmlTypes.Cn _) => convertContent other
    | (other as MathmlTypes.Ci _) => convertContent other
    | (other as MathmlTypes.Cs {value, ...}) => [MRun {text = value, script = NONE, style = SOME "p", normal = true}]
    | (other as MathmlTypes.Csymbol _) => convertContent other
    | (other as MathmlTypes.Capply _) => convertContent other
    | (other as MathmlTypes.Cbind _) => convertContent other
    | (other as MathmlTypes.Cshare _) => convertContent other
    | (other as MathmlTypes.Cerror _) => convertContent other
    | (other as MathmlTypes.Cbytes _) => []
    | (other as MathmlTypes.Cbuiltin _) => convertContent other
    | (other as MathmlTypes.Ccontainer _) => convertContent other

  and convertContent (node : MathmlTypes.node) : omml list =
    case MathmlContent.toPresentation MathmlLimits.defaults node of
      MathmlTypes.Cn {parts, ...} => [MRun {text = String.concat parts, script = NONE, style = SOME "p", normal = false}]
    | MathmlTypes.Ci {name, ...} => [MRun {text = name, script = NONE, style = NONE, normal = false}]
    | MathmlTypes.Cs {value, ...} => [MRun {text = value, script = NONE, style = SOME "p", normal = true}]
    | MathmlTypes.Csymbol {name, ...} => [MRun {text = name, script = NONE, style = NONE, normal = false}]
    | MathmlTypes.Capply _ => []
    | MathmlTypes.Cbind _ => []
    | MathmlTypes.Cshare {href, ...} => [MRun {text = href, script = NONE, style = NONE, normal = false}]
    | MathmlTypes.Cerror {args, ...} => List.concat (List.map mathmlNodeToOmml args)
    | MathmlTypes.Cbytes _ => []
    | MathmlTypes.Cbuiltin {name, ...} => [MRun {text = name, script = NONE, style = SOME "p", normal = false}]
    | MathmlTypes.Ccontainer {items, ...} => List.concat (List.map mathmlNodeToOmml items)
    | pres => mathmlNodeToOmml pres

  fun fromMathml (doc : MathmlTypes.document) : math_expr = {
    isParagraph = (#display doc = MathmlTypes.Block),
    nodes = List.concat (List.map mathmlNodeToOmml (#body doc)),
    raw = NONE
  }
end
