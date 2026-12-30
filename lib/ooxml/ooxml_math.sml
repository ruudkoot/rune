(* ISO/IEC 29500-1 section 22.1 Office Math Markup Language (OMML m:)
   with W3C MathML and LaTeX bridge (docs/plans/lib/ooxml.md, M4).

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

  fun propBool (el : Xml.element, prName : string, childName : string) : bool =
    case Option.mapPartial (fn pr => findLoc (pr, childName)) (findLoc (el, prName)) of
      NONE => false
    | SOME c =>
        (case mAttr (c, "val") of
           NONE => true
         | SOME s => Option.getOpt (OoxmlUnit.parseOnOff s, true))

  val maxMathDepth = 128

  fun isPrChild (ch : Xml.element) : bool =
    let val loc = #localName (#name ch)
    in loc = "argPr" orelse loc = "ctrlPr" orelse loc = "oMathParaPr" end

  fun mathChildElems (el : Xml.element) : Xml.element list =
    List.filter (fn ch => not (isPrChild ch)) (Xml.childElements el)

  fun parseNodeD (depth : int) (el : Xml.element) : omml =
    if depth <= 0 then MRaw el
    else
    let
      fun subNodes loc =
        case findLoc (el, loc) of
          SOME c => List.map (parseNodeD (depth - 1)) (mathChildElems c)
        | NONE => []
      fun subNodesOpt loc =
        case findLoc (el, loc) of
          SOME c =>
            let val ns = List.map (parseNodeD (depth - 1)) (mathChildElems c)
            in if null ns then NONE else SOME ns end
        | NONE => NONE
    in
      case #localName (#name el) of
        "r" =>
          let
            val txt = case findLoc (el, "t") of SOME t => Xml.textContent t | NONE => ""
            val scr = propVal (el, "rPr", "scr")
            val sty = propVal (el, "rPr", "sty")
            val nor = propBool (el, "rPr", "nor")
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
      | "rad" =>
          let val deg = if propBool (el, "radPr", "degHide") then NONE else subNodesOpt "deg"
          in MRad {deg = deg, base = subNodes "e"} end
      | "nary" =>
          MNary {
            chr = Option.getOpt (propVal (el, "naryPr", "chr"), "\226\136\171"), (* integral U+222B *)
            limLoc = propVal (el, "naryPr", "limLoc"),
            sub = if propBool (el, "naryPr", "subHide") then NONE else subNodesOpt "sub",
            sup = if propBool (el, "naryPr", "supHide") then NONE else subNodesOpt "sup",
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
            items = List.map (fn c => List.map (parseNodeD (depth - 1)) (mathChildElems c)) (findLocs (el, "e"))
          }
      | "m" =>
          MMatrix (List.map (fn mr => List.map (fn e => List.map (parseNodeD (depth - 1)) (mathChildElems e)) (findLocs (mr, "e")))
                            (findLocs (el, "mr")))
      | "eqArr" =>
          MEqArr (List.map (fn e => List.map (parseNodeD (depth - 1)) (mathChildElems e)) (findLocs (el, "e")))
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
          val nodes = List.concat (List.map (fn m => List.map (parseNodeD maxMathDepth) (mathChildElems m)) maths)
        in SOME {isParagraph = true, nodes = nodes, raw = SOME el} end
    | "oMath" =>
        SOME {isParagraph = false, nodes = List.map (parseNodeD maxMathDepth) (mathChildElems el), raw = SOME el}
    | _ => NONE

  fun writeElement (conf : OoxmlNs.conformance) ({isParagraph, nodes, ...} : math_expr) : Xml.element =
    let
      val m = XmlBuild.ns {prefix = SOME "m", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsMath)}
      val onStr = OoxmlUnit.formatOnOff conf true
      fun mVal (loc, v) = #node m loc [#attr m ("val", v)] []
      fun wrList (depth : int) ns =
        if depth <= 0 then [] else List.map (wrNode (depth - 1)) ns
      and wrE (depth : int) ns = #node m "e" [] (wrList depth ns)
      and wrNode (depth : int) n =
        if depth <= 0 then #node m "r" [] [#node m "t" [] []]
        else
        case n of
          MRun {text, script, style, normal} =>
            let
              val prItems =
                (if normal then [#node m "nor" [] []] else [])
                @ (case script of SOME s => [mVal ("scr", s)] | NONE => [])
                @ (case style of SOME s => [mVal ("sty", s)] | NONE => [])
              val prNode = if null prItems then [] else [#node m "rPr" [] prItems]
              val tAttrs =
                if size text > 0 andalso (Char.isSpace (String.sub (text, 0)) orelse Char.isSpace (String.sub (text, size text - 1)))
                then [XmlBuild.xmlSpace true] else []
            in #node m "r" [] (prNode @ [#node m "t" tAttrs [XmlBuild.txt text]]) end
        | MFrac {kind, num, den} =>
            let
              val kStr = case kind of BarFrac => "bar" | SkewedFrac => "skw" | LinearFrac => "lin" | NoBarFrac => "noBar"
            in
              #node m "f" [] [
                #node m "fPr" [] [mVal ("type", kStr)],
                #node m "num" [] (wrList depth num),
                #node m "den" [] (wrList depth den)
              ]
            end
        | MRad {deg, base} =>
            let
              val (pr, degN) =
                case deg of
                  NONE => (#node m "radPr" [] [mVal ("degHide", onStr)], #node m "deg" [] [])
                | SOME d => (#node m "radPr" [] [], #node m "deg" [] (wrList depth d))
            in #node m "rad" [] [pr, degN, wrE depth base] end
        | MNary {chr, limLoc, sub, sup, base} =>
            let
              val prChs =
                [mVal ("chr", chr)]
                @ (case limLoc of SOME ll => [mVal ("limLoc", ll)] | NONE => [])
                @ (if isSome sub then [] else [mVal ("subHide", onStr)])
                @ (if isSome sup then [] else [mVal ("supHide", onStr)])
            in
              #node m "nary" [] [
                #node m "naryPr" [] prChs,
                #node m "sub" [] (wrList depth (Option.getOpt (sub, []))),
                #node m "sup" [] (wrList depth (Option.getOpt (sup, []))),
                wrE depth base
              ]
            end
        | MSub {base, sub} => #node m "sSub" [] [wrE depth base, #node m "sub" [] (wrList depth sub)]
        | MSup {base, sup} => #node m "sSup" [] [wrE depth base, #node m "sup" [] (wrList depth sup)]
        | MSubSup {base, sub, sup} => #node m "sSubSup" [] [wrE depth base, #node m "sub" [] (wrList depth sub), #node m "sup" [] (wrList depth sup)]
        | MPre {sub, sup, base} => #node m "sPre" [] [#node m "sub" [] (wrList depth sub), #node m "sup" [] (wrList depth sup), wrE depth base]
        | MDelim {begChr, sepChr, endChr, items} =>
            #node m "d" [] (
              #node m "dPr" [] [mVal ("begChr", begChr), mVal ("sepChr", sepChr), mVal ("endChr", endChr)]
              :: List.map (wrE depth) items
            )
        | MMatrix rows =>
            #node m "m" [] (List.map (fn row => #node m "mr" [] (List.map (wrE depth) row)) rows)
        | MEqArr rows => #node m "eqArr" [] (List.map (wrE depth) rows)
        | MFunc {name, base} => #node m "func" [] [#node m "fName" [] (wrList depth name), wrE depth base]
        | MAcc {chr, base} => #node m "acc" [] [#node m "accPr" [] [mVal ("chr", chr)], wrE depth base]
        | MBar {pos, base} => #node m "bar" [] [#node m "barPr" [] [mVal ("pos", pos)], wrE depth base]
        | MBox b => #node m "box" [] [wrE depth b]
        | MBorderBox b => #node m "borderBox" [] [wrE depth b]
        | MGroupChr {chr, pos, base} =>
            #node m "groupChr" [] [
              #node m "groupChrPr" [] (mVal ("chr", chr) :: (case pos of SOME p => [mVal ("pos", p)] | NONE => [])),
              wrE depth base
            ]
        | MLimLow {base, lim} => #node m "limLow" [] [wrE depth base, #node m "lim" [] (wrList depth lim)]
        | MLimUpp {base, lim} => #node m "limUpp" [] [wrE depth base, #node m "lim" [] (wrList depth lim)]
        | MPhant b => #node m "phant" [] [wrE depth b]
        | MRaw e => Xml.Element e
    in
      if isParagraph then
        #el m "oMathPara" [#decl m] [#node m "oMath" [] (wrList maxMathDepth nodes)]
      else
        #el m "oMath" [#decl m] (wrList maxMathDepth nodes)
    end

  fun linList (depth : int) ns =
    if depth <= 0 then "" else String.concat (List.map (linNode (depth - 1)) ns)
  and linNode (depth : int) n =
    if depth <= 0 then ""
    else
    case n of
      MRun {text, ...} => text
    | MFrac {num, den, ...} => "(" ^ linList depth num ^ ")/(" ^ linList depth den ^ ")"
    | MRad {deg = NONE, base} => "sqrt(" ^ linList depth base ^ ")"
    | MRad {deg = SOME d, base} => "root[" ^ linList depth d ^ "](" ^ linList depth base ^ ")"
    | MNary {chr, sub, sup, base, ...} =>
        chr ^ (case sub of SOME s => "_" ^ linList depth s | NONE => "")
            ^ (case sup of SOME s => "^" ^ linList depth s | NONE => "")
            ^ "(" ^ linList depth base ^ ")"
    | MSub {base, sub} => linList depth base ^ "_" ^ linList depth sub
    | MSup {base, sup} => linList depth base ^ "^" ^ linList depth sup
    | MSubSup {base, sub, sup} => linList depth base ^ "_" ^ linList depth sub ^ "^" ^ linList depth sup
    | MPre {sub, sup, base} => "_" ^ linList depth sub ^ "^" ^ linList depth sup ^ linList depth base
    | MDelim {begChr, sepChr, endChr, items} => begChr ^ String.concatWith sepChr (List.map (linList depth) items) ^ endChr
    | MMatrix rows => "[" ^ String.concatWith "; " (List.map (fn r => String.concatWith ", " (List.map (linList depth) r)) rows) ^ "]"
    | MEqArr rows => String.concatWith "\n" (List.map (linList depth) rows)
    | MFunc {name, base} => linList depth name ^ "(" ^ linList depth base ^ ")"
    | MAcc {chr, base} => chr ^ "(" ^ linList depth base ^ ")"
    | MBar {base, ...} => "bar(" ^ linList depth base ^ ")"
    | MBox b => linList depth b
    | MBorderBox b => linList depth b
    | MGroupChr {base, ...} => linList depth base
    | MLimLow {base, lim} => linList depth base ^ "_" ^ linList depth lim
    | MLimUpp {base, lim} => linList depth base ^ "^" ^ linList depth lim
    | MPhant _ => ""
    | MRaw e => Xml.textContent e

  fun toPlainText ({nodes, ...} : math_expr) = linList maxMathDepth nodes

  (* ---- ISO/IEC 29500-1 section 22.1 Bidirectional OMML <-> W3C MathML ---- *)

  fun ommlNodesToMathml (depth : int) (ns : omml list) : MathmlTypes.node =
    if depth <= 0 then MathmlBuild.mrow []
    else
      case List.map (ommlToMathml (depth - 1)) ns of
        [single] => single
      | many => MathmlBuild.mrow many

  and ommlToMathml (depth : int) (n : omml) : MathmlTypes.node =
    if depth <= 0 then MathmlBuild.mrow []
    else
    case n of
      MRun {text, script, style, normal} =>
        let
          val baseNode =
            if normal then MathmlBuild.mtext text
            else if String.size text > 0
                    andalso CharVector.exists Char.isDigit text
                    andalso CharVector.all (fn c => Char.isDigit c orelse c = #".") text then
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
          num = ommlNodesToMathml depth num, den = ommlNodesToMathml depth den,
          linethickness = case kind of NoBarFrac => SOME (MathmlTypes.Pt 0.0) | _ => NONE,
          numalign = NONE, denomalign = NONE,
          bevelled = (kind = SkewedFrac orelse kind = LinearFrac)
        }
    | MRad {deg = NONE, base} => MathmlBuild.msqrt [ommlNodesToMathml depth base]
    | MRad {deg = SOME d, base} => MathmlBuild.mroot (ommlNodesToMathml depth base, ommlNodesToMathml depth d)
    | MNary {chr, limLoc, sub, sup, base} =>
        let
          val opN = MathmlBuild.mo chr
          val isUndOvr = (limLoc = SOME "undOvr")
          val head =
            case (sub, sup, isUndOvr) of
              (SOME sb, SOME sp, true) => MathmlBuild.munderover (opN, ommlNodesToMathml depth sb, ommlNodesToMathml depth sp)
            | (SOME sb, SOME sp, false) => MathmlBuild.msubsup (opN, ommlNodesToMathml depth sb, ommlNodesToMathml depth sp)
            | (SOME sb, NONE, true) => MathmlBuild.munder (opN, ommlNodesToMathml depth sb)
            | (SOME sb, NONE, false) => MathmlBuild.msub (opN, ommlNodesToMathml depth sb)
            | (NONE, SOME sp, true) => MathmlBuild.mover (opN, ommlNodesToMathml depth sp)
            | (NONE, SOME sp, false) => MathmlBuild.msup (opN, ommlNodesToMathml depth sp)
            | (NONE, NONE, _) => opN
        in MathmlBuild.mrow [head, ommlNodesToMathml depth base] end
    | MSub {base, sub} => MathmlBuild.msub (ommlNodesToMathml depth base, ommlNodesToMathml depth sub)
    | MSup {base, sup} => MathmlBuild.msup (ommlNodesToMathml depth base, ommlNodesToMathml depth sup)
    | MSubSup {base, sub, sup} => MathmlBuild.msubsup (ommlNodesToMathml depth base, ommlNodesToMathml depth sub, ommlNodesToMathml depth sup)
    | MPre {sub, sup, base} =>
        MathmlTypes.Mmultiscripts {
          attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml depth base,
          postScripts = [], preScripts = [(SOME (ommlNodesToMathml depth sub), SOME (ommlNodesToMathml depth sup))]
        }
    | MDelim {begChr, sepChr, endChr, items} =>
        MathmlBuild.mfenced {openDelim = begChr, closeDelim = endChr, separators = sepChr} (List.map (ommlNodesToMathml depth) items)
    | MMatrix rows => MathmlBuild.mtable (List.map (List.map (ommlNodesToMathml depth)) rows)
    | MEqArr rows => MathmlBuild.mtable (List.map (fn r => [ommlNodesToMathml depth r]) rows)
    | MFunc {name, base} => MathmlBuild.mrow [ommlNodesToMathml depth name, MathmlBuild.mo "\226\129\161", ommlNodesToMathml depth base]
    | MAcc {chr, base} => MathmlTypes.Mover {attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml depth base, over = MathmlBuild.mo chr, accent = SOME true}
    | MBar {pos, base} =>
        if pos = "bot" then MathmlTypes.Munder {attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml depth base, under = MathmlBuild.mo "_", accentunder = SOME true}
        else MathmlTypes.Mover {attrs = MathmlTypes.emptyAttrs, base = ommlNodesToMathml depth base, over = MathmlBuild.mo "\226\128\190", accent = SOME true}
    | MBox b => ommlNodesToMathml depth b
    | MBorderBox b => MathmlBuild.menclose [MathmlTypes.EnclBox] [ommlNodesToMathml depth b]
    | MGroupChr {chr, pos, base} =>
        if pos = SOME "top" then MathmlBuild.mover (ommlNodesToMathml depth base, MathmlBuild.mo chr)
        else MathmlBuild.munder (ommlNodesToMathml depth base, MathmlBuild.mo chr)
    | MLimLow {base, lim} => MathmlBuild.munder (ommlNodesToMathml depth base, ommlNodesToMathml depth lim)
    | MLimUpp {base, lim} => MathmlBuild.mover (ommlNodesToMathml depth base, ommlNodesToMathml depth lim)
    | MPhant b => MathmlTypes.Mphantom {attrs = MathmlTypes.emptyAttrs, children = [ommlNodesToMathml depth b]}
    | MRaw e => MathmlTypes.RawElem e

  fun toMathml ({isParagraph, nodes, ...} : math_expr) : MathmlTypes.document =
    MathmlBuild.math (if isParagraph then MathmlTypes.Block else MathmlTypes.Inline) (List.map (ommlToMathml maxMathDepth) nodes)

  fun mathmlNodeToOmml (depth : int) (n : MathmlTypes.node) : omml list =
    if depth <= 0 then []
    else
    let val d1 = depth - 1
    in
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
    | MathmlTypes.Mrow {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Mfrac {num, den, linethickness, bevelled, ...} =>
        let
          val k =
            if bevelled then SkewedFrac
            else case linethickness of
              SOME (MathmlTypes.Pt x) => if Real.<= (x, 0.0) then NoBarFrac else BarFrac
            | SOME (MathmlTypes.Unitless x) => if Real.<= (x, 0.0) then NoBarFrac else BarFrac
            | _ => BarFrac
        in [MFrac {kind = k, num = mathmlNodeToOmml d1 num, den = mathmlNodeToOmml d1 den}] end
    | MathmlTypes.Msqrt {children, ...} => [MRad {deg = NONE, base = List.concat (List.map (mathmlNodeToOmml d1) children)}]
    | MathmlTypes.Mroot {base, index, ...} => [MRad {deg = SOME (mathmlNodeToOmml d1 index), base = mathmlNodeToOmml d1 base}]
    | MathmlTypes.Msub {base, sub, ...} => [MSub {base = mathmlNodeToOmml d1 base, sub = mathmlNodeToOmml d1 sub}]
    | MathmlTypes.Msup {base, sup, ...} => [MSup {base = mathmlNodeToOmml d1 base, sup = mathmlNodeToOmml d1 sup}]
    | MathmlTypes.Msubsup {base, sub, sup, ...} => [MSubSup {base = mathmlNodeToOmml d1 base, sub = mathmlNodeToOmml d1 sub, sup = mathmlNodeToOmml d1 sup}]
    | MathmlTypes.Munder {base, under, ...} => [MLimLow {base = mathmlNodeToOmml d1 base, lim = mathmlNodeToOmml d1 under}]
    | MathmlTypes.Mover {base, over, accent, ...} =>
        if accent = SOME true then
          [MAcc {chr = (case over of MathmlTypes.Mo {parts, ...} => MathmlTypes.tokenText parts | _ => "^"), base = mathmlNodeToOmml d1 base}]
        else [MLimUpp {base = mathmlNodeToOmml d1 base, lim = mathmlNodeToOmml d1 over}]
    | MathmlTypes.Munderover {base, under, over, ...} =>
        [MSubSup {base = mathmlNodeToOmml d1 base, sub = mathmlNodeToOmml d1 under, sup = mathmlNodeToOmml d1 over}]
    | MathmlTypes.Mmultiscripts {base, preScripts, postScripts, ...} =>
        (case preScripts of
           (sb, sp) :: _ =>
             [MPre {sub = Option.getOpt (Option.map (mathmlNodeToOmml d1) sb, []), sup = Option.getOpt (Option.map (mathmlNodeToOmml d1) sp, []), base = mathmlNodeToOmml d1 base}]
         | [] =>
             (case postScripts of
                (SOME sb, SOME sp) :: _ =>
                  [MSubSup {base = mathmlNodeToOmml d1 base, sub = mathmlNodeToOmml d1 sb, sup = mathmlNodeToOmml d1 sp}]
              | (SOME sb, NONE) :: _ =>
                  [MSub {base = mathmlNodeToOmml d1 base, sub = mathmlNodeToOmml d1 sb}]
              | (NONE, SOME sp) :: _ =>
                  [MSup {base = mathmlNodeToOmml d1 base, sup = mathmlNodeToOmml d1 sp}]
              | _ => mathmlNodeToOmml d1 base))
    | MathmlTypes.Mfenced {openDelim, closeDelim, separators, children, ...} =>
        [MDelim {begChr = openDelim, sepChr = separators, endChr = closeDelim, items = List.map (mathmlNodeToOmml d1) children}]
    | MathmlTypes.Menclose {children, ...} => [MBorderBox (List.concat (List.map (mathmlNodeToOmml d1) children))]
    | MathmlTypes.Mphantom {children, ...} => [MPhant (List.concat (List.map (mathmlNodeToOmml d1) children))]
    | MathmlTypes.Mtable {rows, ...} =>
        let
          fun cellToOmml (MathmlTypes.Mtd {children, ...}) = List.concat (List.map (mathmlNodeToOmml d1) children)
          fun rowToOmml (MathmlTypes.Mtr {cells, ...}) = List.map cellToOmml cells
            | rowToOmml (MathmlTypes.Mlabeledtr {cells, ...}) = List.map cellToOmml cells
        in [MMatrix (List.map rowToOmml rows)] end
    | MathmlTypes.Mstyle {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Merror {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Mpadded {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Mspace _ => []
    | MathmlTypes.Ms {parts, lquote, rquote, ...} =>
        let
          val lq = Option.getOpt (lquote, "\"")
          val rq = Option.getOpt (rquote, "\"")
        in
          [MRun {text = lq ^ MathmlTypes.tokenText parts ^ rq, script = NONE, style = SOME "p", normal = true}]
        end
    | MathmlTypes.Mstack {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Mlongdiv {divisor, result, stackRows, ...} =>
        List.concat (List.map (mathmlNodeToOmml d1) (result :: divisor :: stackRows))
    | MathmlTypes.Msgroup {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Msrow {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Mscarries {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Mscarry {children, ...} => List.concat (List.map (mathmlNodeToOmml d1) children)
    | MathmlTypes.Maction {children, selection, ...} =>
        (case children of
           [] => []
         | _ =>
             let
               val idx = if selection <= 1 then 0 else Int.min (List.length children - 1, selection - 1)
             in
               mathmlNodeToOmml d1 (List.nth (children, idx))
             end)
    | MathmlTypes.Maligngroup _ => []
    | MathmlTypes.Malignmark _ => []
    | MathmlTypes.Msline _ => []
    | MathmlTypes.RawElem _ => []
    | MathmlTypes.Semantics {body, ...} => mathmlNodeToOmml d1 body
    | (other as MathmlTypes.Cn _) => convertContent d1 other
    | (other as MathmlTypes.Ci _) => convertContent d1 other
    | (other as MathmlTypes.Cs {value, ...}) => [MRun {text = value, script = NONE, style = SOME "p", normal = true}]
    | (other as MathmlTypes.Csymbol _) => convertContent d1 other
    | (other as MathmlTypes.Capply _) => convertContent d1 other
    | (other as MathmlTypes.Cbind _) => convertContent d1 other
    | (other as MathmlTypes.Cshare _) => convertContent d1 other
    | (other as MathmlTypes.Cerror _) => convertContent d1 other
    | (other as MathmlTypes.Cbytes _) => []
    | (other as MathmlTypes.Cbuiltin _) => convertContent d1 other
    | (other as MathmlTypes.Ccontainer _) => convertContent d1 other
    end

  and convertContent (depth : int) (node : MathmlTypes.node) : omml list =
    if depth <= 0 then []
    else
    case MathmlContent.toPresentation MathmlLimits.defaults node of
      MathmlTypes.Cn {parts, ...} => [MRun {text = String.concat parts, script = NONE, style = SOME "p", normal = false}]
    | MathmlTypes.Ci {name, ...} => [MRun {text = name, script = NONE, style = NONE, normal = false}]
    | MathmlTypes.Cs {value, ...} => [MRun {text = value, script = NONE, style = SOME "p", normal = true}]
    | MathmlTypes.Csymbol {name, ...} => [MRun {text = name, script = NONE, style = NONE, normal = false}]
    | MathmlTypes.Capply _ => []
    | MathmlTypes.Cbind _ => []
    | MathmlTypes.Cshare {href, ...} => [MRun {text = href, script = NONE, style = NONE, normal = false}]
    | MathmlTypes.Cerror {args, ...} => List.concat (List.map (mathmlNodeToOmml (depth - 1)) args)
    | MathmlTypes.Cbytes _ => []
    | MathmlTypes.Cbuiltin {name, ...} => [MRun {text = name, script = NONE, style = SOME "p", normal = false}]
    | MathmlTypes.Ccontainer {items, ...} => List.concat (List.map (mathmlNodeToOmml (depth - 1)) items)
    | pres => mathmlNodeToOmml (depth - 1) pres

  fun fromMathml (doc : MathmlTypes.document) : math_expr = {
    isParagraph = (#display doc = MathmlTypes.Block),
    nodes = List.concat (List.map (mathmlNodeToOmml maxMathDepth) (#body doc)),
    raw = NONE
  }

  fun fromLatex {isParagraph} latex : math_expr =
    fromMathml (MathmlLatex.fromLatex {display = isParagraph} latex)
end
