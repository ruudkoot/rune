(* W3C MathML 2.0/3.0 Presentation Markup codec for ODF delegated onto
   lib/mathml (docs/plans/lib/odf.md, M4; docs/plans/lib/mathml.md, M10).

   Implements: ODF_MATH *)
structure OdfMath :> ODF_MATH =
struct
  structure MT = MathmlTypes
  structure MB = MathmlBuild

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

  fun toNode (m : mathml) : MT.node =
    case m of
      Mi s => MB.mi s
    | Mn s => MB.mn s
    | Mo s => MB.mo s
    | Mtext s => MB.mtext s
    | Mspace => MB.mspace (MT.Em 0.25)
    | Mrow xs => MB.mrow (List.map toNode xs)
    | Mfrac {num, den, linethickness} =>
        MT.Mfrac {
          attrs = MT.emptyAttrs, num = toNode num, den = toNode den,
          linethickness = Option.mapPartial MT.parseLength linethickness,
          numalign = NONE, denomalign = NONE, bevelled = false
        }
    | Msqrt xs => MB.msqrt (List.map toNode xs)
    | Mroot {base, index} => MB.mroot (toNode base, toNode index)
    | Msub {base, sub} => MB.msub (toNode base, toNode sub)
    | Msup {base, sup} => MB.msup (toNode base, toNode sup)
    | Msubsup {base, sub, sup} => MB.msubsup (toNode base, toNode sub, toNode sup)
    | Munder {base, under} => MB.munder (toNode base, toNode under)
    | Mover {base, over} => MB.mover (toNode base, toNode over)
    | Munderover {base, under, over} => MB.munderover (toNode base, toNode under, toNode over)
    | Mfenced {openDelim, closeDelim, separators, items} =>
        MB.mfenced {openDelim = openDelim, closeDelim = closeDelim, separators = separators} (List.map toNode items)
    | Mtable rows => MB.mtable (List.map (List.map toNode) rows)
    | Mstyle {variant, children} =>
        let
          val a =
            case Option.mapPartial MathmlOpDict.parseVariant variant of
              NONE => MT.emptyAttrs
            | SOME v => {
                id = NONE, xref = NONE, class = NONE, style = NONE, href = NONE, dir = NONE,
                mathcolor = NONE, mathbackground = NONE, mathsize = NONE, mathvariant = SOME v,
                displaystyle = NONE, scriptlevel = NONE, intent = NONE, arg = NONE, extraAttrs = []
              }
        in MT.Mstyle {attrs = a, children = List.map toNode children} end
    | MRaw el => MT.RawElem el

  fun fromNode (n : MT.node) : mathml =
    case n of
      MT.Mi {parts, ...} => Mi (MT.tokenText parts)
    | MT.Mn {parts, ...} => Mn (MT.tokenText parts)
    | MT.Mo {parts, ...} => Mo (MT.tokenText parts)
    | MT.Mtext {parts, ...} => Mtext (MT.tokenText parts)
    | MT.Mspace _ => Mspace
    | MT.Mrow {children, ...} => Mrow (List.map fromNode children)
    | MT.Mfrac {num, den, linethickness, ...} =>
        Mfrac {num = fromNode num, den = fromNode den, linethickness = Option.map MT.formatLength linethickness}
    | MT.Msqrt {children, ...} => Msqrt (List.map fromNode children)
    | MT.Mroot {base, index, ...} => Mroot {base = fromNode base, index = fromNode index}
    | MT.Msub {base, sub, ...} => Msub {base = fromNode base, sub = fromNode sub}
    | MT.Msup {base, sup, ...} => Msup {base = fromNode base, sup = fromNode sup}
    | MT.Msubsup {base, sub, sup, ...} => Msubsup {base = fromNode base, sub = fromNode sub, sup = fromNode sup}
    | MT.Munder {base, under, ...} => Munder {base = fromNode base, under = fromNode under}
    | MT.Mover {base, over, ...} => Mover {base = fromNode base, over = fromNode over}
    | MT.Munderover {base, under, over, ...} => Munderover {base = fromNode base, under = fromNode under, over = fromNode over}
    | MT.Mfenced {openDelim, closeDelim, separators, children, ...} =>
        Mfenced {openDelim = openDelim, closeDelim = closeDelim, separators = separators, items = List.map fromNode children}
    | MT.Mtable {rows, ...} =>
        let
          fun rowC (MT.Mtr {cells, ...}) = List.map (fn MT.Mtd {children = [c], ...} => fromNode c | MT.Mtd {children, ...} => Mrow (List.map fromNode children)) cells
            | rowC (MT.Mlabeledtr {cells, ...}) = List.map (fn MT.Mtd {children = [c], ...} => fromNode c | MT.Mtd {children, ...} => Mrow (List.map fromNode children)) cells
        in Mtable (List.map rowC rows) end
    | MT.Mstyle {attrs, children} =>
        Mstyle {variant = Option.map MathmlOpDict.variantToString (#mathvariant attrs), children = List.map fromNode children}
    | MT.Semantics {body, ...} => fromNode body
    | MT.RawElem el => MRaw el
    | other =>
        let val xdoc = MathmlXml.toXml {namespaceMode = MathmlXml.DefaultNamespace} (MB.math MT.Inline [other])
        in
          case Xml.childElements (#root xdoc) of
            el :: _ => MRaw el
          | [] => Mrow []
        end

  fun toMathml (m : mathml) : MT.document = MB.math MT.Block [toNode m]

  fun fromMathml (doc : MT.document) : mathml =
    case #body doc of
      [one] => fromNode one
    | many => Mrow (List.map fromNode many)

  fun parseDocument (doc : Xml.document) : mathml =
    fromMathml (MathmlXml.parseXml MathmlLimits.defaults doc)

  fun writeDocument (m : mathml) : Xml.document =
    MathmlXml.toXml {namespaceMode = MathmlXml.DefaultNamespace} (toMathml m)

  fun toPlainText (m : mathml) : string =
    case m of
      Mi s => s | Mn s => s | Mo s => s | Mtext s => s | Mspace => " "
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
        let val sep = if String.size separators > 0 then String.substring (separators, 0, 1) ^ " " else ", "
        in openDelim ^ String.concatWith sep (List.map toPlainText items) ^ closeDelim end
    | Mtable rows =>
        "[" ^ String.concatWith "; " (List.map (fn r => String.concatWith ", " (List.map toPlainText r)) rows) ^ "]"
    | Mstyle {children, ...} => String.concat (List.map toPlainText children)
    | MRaw el => Xml.textContent el

  fun toFontMath (m : mathml) : FontMath.math_ast = MathmlLatex.toFontMath (toNode m)
  fun fromFontMath (ast : FontMath.math_ast) : mathml = fromNode (MathmlLatex.fromFontMath ast)
  fun fromLatex (src : string) : mathml = fromMathml (MathmlLatex.fromLatex {display = true} src)
end
