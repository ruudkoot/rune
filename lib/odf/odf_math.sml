(* W3C MathML 2.0/3.0 Presentation Markup codec and bidirectional lib/font
   FontMath / LaTeX bridge (docs/plans/lib/odf.md, M4).

   Implements: ODF_MATH *)
structure OdfMath :> ODF_MATH =
struct
  datatype mathml =
      Mi of string
    | Mn of string
    | Mo of string
    | Mtext of string
    | Mspace
    | Mrow of mathml list
    | Mfrac of {num : mathml, den : mathml, linethickness : string option}
    | Msqrt of mathml list
    | Mroot of {base : mathml, index : mathml}
    | Msub of {base : mathml, sub : mathml}
    | Msup of {base : mathml, sup : mathml}
    | Msubsup of {base : mathml, sub : mathml, sup : mathml}
    | Munder of {base : mathml, under : mathml}
    | Mover of {base : mathml, over : mathml}
    | Munderover of {base : mathml, under : mathml, over : mathml}
    | Mfenced of {openDelim : string, closeDelim : string, separators : string, items : mathml list}
    | Mtable of mathml list list
    | Mstyle of {variant : string option, children : mathml list}
    | MRaw of Xml.element

  fun parseElem (el : Xml.element) : mathml =
    let
      val loc = #localName (#name el)
      val kids = Xml.childElements el
    in
      case loc of
        "mi" => Mi (Ascii.trim (Xml.textContent el))
      | "mn" => Mn (Ascii.trim (Xml.textContent el))
      | "mo" => Mo (Ascii.trim (Xml.textContent el))
      | "mtext" => Mtext (Xml.textContent el)
      | "mspace" => Mspace
      | "mrow" => Mrow (List.map parseElem kids)
      | "math" =>
          (case kids of
             [one] => parseElem one
           | many => Mrow (List.map parseElem many))
      | "semantics" =>
          (case kids of
             first :: _ => parseElem first
           | [] => Mrow [])
      | "mfrac" =>
          (case kids of
             [n, d] => Mfrac {num = parseElem n, den = parseElem d, linethickness = Xml.attrVal (el, "linethickness")}
           | _ => MRaw el)
      | "msqrt" => Msqrt (List.map parseElem kids)
      | "mroot" =>
          (case kids of
             [b, idx] => Mroot {base = parseElem b, index = parseElem idx}
           | _ => MRaw el)
      | "msub" => (case kids of [b, s] => Msub {base = parseElem b, sub = parseElem s} | _ => MRaw el)
      | "msup" => (case kids of [b, s] => Msup {base = parseElem b, sup = parseElem s} | _ => MRaw el)
      | "msubsup" => (case kids of [b, sub, sup] => Msubsup {base = parseElem b, sub = parseElem sub, sup = parseElem sup} | _ => MRaw el)
      | "munder" => (case kids of [b, u] => Munder {base = parseElem b, under = parseElem u} | _ => MRaw el)
      | "mover" => (case kids of [b, o0] => Mover {base = parseElem b, over = parseElem o0} | _ => MRaw el)
      | "munderover" => (case kids of [b, u, o0] => Munderover {base = parseElem b, under = parseElem u, over = parseElem o0} | _ => MRaw el)
      | "mfenced" =>
          Mfenced {
            openDelim = Option.getOpt (Xml.attrVal (el, "open"), "("),
            closeDelim = Option.getOpt (Xml.attrVal (el, "close"), ")"),
            separators = Option.getOpt (Xml.attrVal (el, "separators"), ","),
            items = List.map parseElem kids
          }
      | "mtable" =>
          let
            val rows =
              List.mapPartial (fn tr =>
                if #localName (#name tr) = "mtr" then
                  SOME (List.map (fn td =>
                    case Xml.childElements td of
                      [c] => parseElem c
                    | cs => Mrow (List.map parseElem cs)) (Xml.childElements tr))
                else NONE) kids
          in Mtable rows end
      | "mstyle" => Mstyle {variant = Xml.attrVal (el, "mathvariant"), children = List.map parseElem kids}
      | _ => MRaw el
    end

  fun parseDocument (doc : Xml.document) : mathml = parseElem (#root doc)

  fun emitNode (m : mathml) : Xml.node =
    let val mm = XmlBuild.ns {prefix = NONE, uri = OdfNs.nsMath}
    in
      case m of
        Mi s => #node mm "mi" [] [XmlBuild.txt s]
      | Mn s => #node mm "mn" [] [XmlBuild.txt s]
      | Mo s => #node mm "mo" [] [XmlBuild.txt s]
      | Mtext s => #node mm "mtext" [] [XmlBuild.txt s]
      | Mspace => #node mm "mspace" [] []
      | Mrow xs => #node mm "mrow" [] (List.map emitNode xs)
      | Mfrac {num, den, linethickness} =>
          let val lt = case linethickness of SOME v => [XmlBuild.attr ("linethickness", v)] | NONE => []
          in #node mm "mfrac" lt [emitNode num, emitNode den] end
      | Msqrt xs => #node mm "msqrt" [] (List.map emitNode xs)
      | Mroot {base, index} => #node mm "mroot" [] [emitNode base, emitNode index]
      | Msub {base, sub} => #node mm "msub" [] [emitNode base, emitNode sub]
      | Msup {base, sup} => #node mm "msup" [] [emitNode base, emitNode sup]
      | Msubsup {base, sub, sup} => #node mm "msubsup" [] [emitNode base, emitNode sub, emitNode sup]
      | Munder {base, under} => #node mm "munder" [] [emitNode base, emitNode under]
      | Mover {base, over} => #node mm "mover" [] [emitNode base, emitNode over]
      | Munderover {base, under, over} => #node mm "munderover" [] [emitNode base, emitNode under, emitNode over]
      | Mfenced {openDelim, closeDelim, separators, items} =>
          #node mm "mfenced"
            [XmlBuild.attr ("open", openDelim), XmlBuild.attr ("close", closeDelim), XmlBuild.attr ("separators", separators)]
            (List.map emitNode items)
      | Mtable rows =>
          #node mm "mtable" []
            (List.map (fn row =>
              #node mm "mtr" [] (List.map (fn cell => #node mm "mtd" [] [emitNode cell]) row)) rows)
      | Mstyle {variant, children} =>
          let val va = case variant of SOME v => [XmlBuild.attr ("mathvariant", v)] | NONE => []
          in #node mm "mstyle" va (List.map emitNode children) end
      | MRaw el => Xml.Element el
    end

  fun writeDocument (m : mathml) : Xml.document =
    let
      val mm = XmlBuild.ns {prefix = NONE, uri = OdfNs.nsMath}
      val root = #el mm "math" [#decl mm, XmlBuild.attr ("display", "block")] [emitNode m]
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end

  fun toPlainText (m : mathml) : string =
    case m of
      Mi s => s
    | Mn s => s
    | Mo s => s
    | Mtext s => s
    | Mspace => " "
    | Mrow xs => String.concat (List.map toPlainText xs)
    | Mfrac {num, den, ...} => "(" ^ toPlainText num ^ ")/(" ^ toPlainText den ^ ")"
    | Msqrt xs => "sqrt(" ^ String.concat (List.map toPlainText xs) ^ ")"
    | Mroot {base, index} => "root(" ^ toPlainText index ^ ", " ^ toPlainText base ^ ")"
    | Msub {base, sub} => toPlainText base ^ "_" ^ toPlainText sub
    | Msup {base, sup} => toPlainText base ^ "^" ^ toPlainText sup
    | Msubsup {base, sub, sup} => toPlainText base ^ "_" ^ toPlainText sub ^ "^" ^ toPlainText sup
    | Munder {base, under} => toPlainText base ^ "_" ^ toPlainText under
    | Mover {base, over} => toPlainText base ^ "^" ^ toPlainText over
    | Munderover {base, under, over} => toPlainText base ^ "_" ^ toPlainText under ^ "^" ^ toPlainText over
    | Mfenced {openDelim, closeDelim, separators, items} =>
        openDelim ^ String.concatWith separators (List.map toPlainText items) ^ closeDelim
    | Mtable rows =>
        "[" ^ String.concatWith "; " (List.map (fn r => String.concatWith ", " (List.map toPlainText r)) rows) ^ "]"
    | Mstyle {children, ...} => String.concat (List.map toPlainText children)
    | MRaw el => Xml.textContent el

  fun toFontMath (m : mathml) : FontMath.math_ast =
    case m of
      Mi s => FontMath.MOrd s
    | Mn s => FontMath.MOrd s
    | Mo s =>
        if s = "+" orelse s = "-" orelse s = "*" then FontMath.MBin s
        else if s = "=" orelse s = "<" orelse s = ">" then FontMath.MRel s
        else FontMath.MOp {text = s, limits = NONE}
    | Mtext s => FontMath.MText s
    | Mspace => FontMath.MSpace 4.0
    | Mrow [one] => toFontMath one
    | Mrow xs => FontMath.MRow (List.map toFontMath xs)
    | Mfrac {num, den, ...} => FontMath.MFrac {num = toFontMath num, den = toFontMath den, barThickness = NONE}
    | Msqrt [one] => FontMath.MSqrt {index = NONE, radicand = toFontMath one}
    | Msqrt xs => FontMath.MSqrt {index = NONE, radicand = FontMath.MRow (List.map toFontMath xs)}
    | Mroot {base, index} => FontMath.MSqrt {index = SOME (toFontMath index), radicand = toFontMath base}
    | Msub {base, sub} => FontMath.MScript {base = toFontMath base, sub = SOME (toFontMath sub), sup = NONE}
    | Msup {base, sup} => FontMath.MScript {base = toFontMath base, sub = NONE, sup = SOME (toFontMath sup)}
    | Msubsup {base, sub, sup} => FontMath.MScript {base = toFontMath base, sub = SOME (toFontMath sub), sup = SOME (toFontMath sup)}
    | Munder {base, under} => FontMath.MScript {base = toFontMath base, sub = SOME (toFontMath under), sup = NONE}
    | Mover {base, over} => FontMath.MScript {base = toFontMath base, sub = NONE, sup = SOME (toFontMath over)}
    | Munderover {base, under, over} => FontMath.MScript {base = toFontMath base, sub = SOME (toFontMath under), sup = SOME (toFontMath over)}
    | Mfenced {openDelim, closeDelim, items, ...} =>
        FontMath.MDelim {left = openDelim, right = closeDelim, body = FontMath.MRow (List.map toFontMath items)}
    | Mtable rows =>
        FontMath.MMatrix {left = "(", right = ")", rows = List.map (List.map toFontMath) rows}
    | Mstyle {variant, children} =>
        let
          val fs =
            case variant of
              SOME "bold" => FontMath.MathBold
            | SOME "italic" => FontMath.MathItalic
            | SOME "normal" => FontMath.MathRoman
            | SOME "sans-serif" => FontMath.MathSans
            | SOME "monospace" => FontMath.MathMono
            | SOME "double-struck" => FontMath.MathBlackboard
            | SOME "script" => FontMath.MathCal
            | _ => FontMath.MathDefault
        in FontMath.MStyled (fs, FontMath.MRow (List.map toFontMath children)) end
    | MRaw el => FontMath.MText (Xml.textContent el)

  fun isAllDigits (s : string) : bool =
    size s > 0 andalso CharVector.all (fn c => Char.isDigit c orelse c = #".") s

  fun fromFontMath (ast : FontMath.math_ast) : mathml =
    case ast of
      FontMath.MOrd s => if isAllDigits s then Mn s else Mi s
    | FontMath.MOp {text, ...} => Mo text
    | FontMath.MBin s => Mo s
    | FontMath.MRel s => Mo s
    | FontMath.MOpen s => Mo s
    | FontMath.MClose s => Mo s
    | FontMath.MPunct s => Mo s
    | FontMath.MFrac {num, den, ...} => Mfrac {num = fromFontMath num, den = fromFontMath den, linethickness = NONE}
    | FontMath.MSqrt {index = NONE, radicand} => Msqrt [fromFontMath radicand]
    | FontMath.MSqrt {index = SOME idx, radicand} => Mroot {base = fromFontMath radicand, index = fromFontMath idx}
    | FontMath.MScript {base, sub = SOME s, sup = NONE} => Msub {base = fromFontMath base, sub = fromFontMath s}
    | FontMath.MScript {base, sub = NONE, sup = SOME s} => Msup {base = fromFontMath base, sup = fromFontMath s}
    | FontMath.MScript {base, sub = SOME sb, sup = SOME sp} => Msubsup {base = fromFontMath base, sub = fromFontMath sb, sup = fromFontMath sp}
    | FontMath.MScript {base, sub = NONE, sup = NONE} => fromFontMath base
    | FontMath.MAccent {accent, body, ...} => Mover {base = fromFontMath body, over = Mo accent}
    | FontMath.MDelim {left, right, body} =>
        Mfenced {openDelim = left, closeDelim = right, separators = "", items = [fromFontMath body]}
    | FontMath.MMatrix {left, right, rows} =>
        let val tbl = Mtable (List.map (List.map fromFontMath) rows)
        in if left = "" andalso right = "" then tbl else Mfenced {openDelim = left, closeDelim = right, separators = "", items = [tbl]} end
    | FontMath.MText s => Mtext s
    | FontMath.MStyled (fs, body) =>
        let
          val v =
            case fs of
              FontMath.MathBold => SOME "bold"
            | FontMath.MathItalic => SOME "italic"
            | FontMath.MathRoman => SOME "normal"
            | FontMath.MathSans => SOME "sans-serif"
            | FontMath.MathMono => SOME "monospace"
            | FontMath.MathBlackboard => SOME "double-struck"
            | FontMath.MathCal => SOME "script"
            | FontMath.MathDefault => NONE
        in Mstyle {variant = v, children = [fromFontMath body]} end
    | FontMath.MSpace _ => Mspace
    | FontMath.MRow [one] => fromFontMath one
    | FontMath.MRow xs => Mrow (List.map fromFontMath xs)

  fun fromLatex (src : string) : mathml =
    fromFontMath (FontMath.parseLatex src)
end
