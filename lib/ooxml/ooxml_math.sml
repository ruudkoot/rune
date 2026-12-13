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
end
