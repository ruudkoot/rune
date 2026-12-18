(* W3C MathML 2.0/3.0 Presentation Markup codec for ODF delegated directly onto
   lib/mathml (docs/plans/lib/odf.md, M4; docs/plans/lib/mathml.md, M10).

   Implements: ODF_MATH *)
structure OdfMath :> ODF_MATH =
struct
  structure MT = MathmlTypes
  structure MB = MathmlBuild

  type mathml = MT.document

  fun parseDocument (doc : Xml.document) : MT.document =
    MathmlXml.parseXml MathmlLimits.defaults doc

  fun writeDocument (m : MT.document) : Xml.document =
    MathmlXml.toXml {namespaceMode = MathmlXml.DefaultNamespace} m

  fun firstNonEmptyBodyNode (xs : MT.node list) : MT.node =
    case xs of
      [one] => one
    | _ => MB.mrow xs

  fun nodeToPlainText (n : MT.node) : string =
    case n of
      MT.Mi {parts, ...} => MT.tokenText parts
    | MT.Mn {parts, ...} => MT.tokenText parts
    | MT.Mo {parts, ...} => MT.tokenText parts
    | MT.Mtext {parts, ...} => MT.tokenText parts
    | MT.Mspace _ => " "
    | MT.Ms {parts, lquote, rquote, ...} =>
        Option.getOpt (lquote, "\"") ^ MT.tokenText parts ^ Option.getOpt (rquote, "\"")
    | MT.Mrow {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Mfrac {num, den, ...} => "(" ^ nodeToPlainText num ^ ")/(" ^ nodeToPlainText den ^ ")"
    | MT.Msqrt {children, ...} => "sqrt(" ^ String.concat (List.map nodeToPlainText children) ^ ")"
    | MT.Mroot {base, index, ...} => "root(" ^ nodeToPlainText index ^ ", " ^ nodeToPlainText base ^ ")"
    | MT.Msub {base, sub, ...} => nodeToPlainText base ^ "_" ^ nodeToPlainText sub
    | MT.Msup {base, sup, ...} => nodeToPlainText base ^ "^" ^ nodeToPlainText sup
    | MT.Msubsup {base, sub, sup, ...} =>
        nodeToPlainText base ^ "_" ^ nodeToPlainText sub ^ "^" ^ nodeToPlainText sup
    | MT.Munder {base, under, ...} => nodeToPlainText base ^ "_" ^ nodeToPlainText under
    | MT.Mover {base, over, ...} => nodeToPlainText base ^ "^" ^ nodeToPlainText over
    | MT.Munderover {base, under, over, ...} =>
        nodeToPlainText base ^ "_" ^ nodeToPlainText under ^ "^" ^ nodeToPlainText over
    | MT.Mmultiscripts {base, postScripts, ...} =>
        let
          fun fmtPair (sb, sp) =
            (case sb of SOME x => "_" ^ nodeToPlainText x | NONE => "") ^
            (case sp of SOME x => "^" ^ nodeToPlainText x | NONE => "")
        in
          nodeToPlainText base ^ String.concat (List.map fmtPair postScripts)
        end
    | MT.Mfenced {openDelim, closeDelim, separators, children, ...} =>
        let
          val sep =
            if String.size separators > 0 then String.substring (separators, 0, 1) ^ " "
            else ", "
        in
          openDelim ^ String.concatWith sep (List.map nodeToPlainText children) ^ closeDelim
        end
    | MT.Menclose {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Mphantom {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Mtable {rows, ...} =>
        let
          fun fmtCell (MT.Mtd {children, ...}) = String.concat (List.map nodeToPlainText children)
          fun fmtRow (MT.Mtr {cells, ...}) = String.concatWith ", " (List.map fmtCell cells)
            | fmtRow (MT.Mlabeledtr {cells, ...}) = String.concatWith ", " (List.map fmtCell cells)
        in
          "[" ^ String.concatWith "; " (List.map fmtRow rows) ^ "]"
        end
    | MT.Mstyle {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Merror {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Mpadded {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Maction {children, selection, ...} =>
        (case children of
           [] => ""
         | _ =>
             let val idx = Int.max (0, Int.min (List.length children - 1, selection - 1))
             in nodeToPlainText (List.nth (children, idx)) end)
    | MT.Mstack {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Mlongdiv {divisor, result, stackRows, ...} =>
        String.concat (List.map nodeToPlainText (result :: divisor :: stackRows))
    | MT.Msgroup {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Msrow {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Mscarries {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Mscarry {children, ...} => String.concat (List.map nodeToPlainText children)
    | MT.Maligngroup _ => ""
    | MT.Malignmark _ => ""
    | MT.Msline _ => ""
    | MT.Semantics {body, ...} => nodeToPlainText body
    | MT.RawElem el => Xml.textContent el
    | MT.Cn {parts, ...} => String.concat parts
    | MT.Ci {name, ...} => name
    | MT.Cs {value, ...} => value
    | MT.Csymbol {name, ...} => name
    | MT.Cbuiltin {name, ...} => name
    | MT.Cshare {href, ...} => href
    | MT.Cbytes _ => ""
    | MT.Capply {operator, args, ...} =>
        nodeToPlainText operator ^ "(" ^ String.concatWith ", " (List.map nodeToPlainText args) ^ ")"
    | MT.Cbind {operator, body, ...} =>
        nodeToPlainText operator ^ "(" ^ nodeToPlainText body ^ ")"
    | MT.Cerror {operator, args, ...} =>
        nodeToPlainText operator ^ "(" ^ String.concatWith ", " (List.map nodeToPlainText args) ^ ")"
    | MT.Ccontainer {items, ...} =>
        String.concatWith ", " (List.map nodeToPlainText items)

  fun toPlainText (m : MT.document) : string =
    String.concat (List.map nodeToPlainText (#body m))

  fun toFontMath (m : MT.document) : FontMath.math_ast =
    MathmlLatex.toFontMath (firstNonEmptyBodyNode (#body m))

  fun fromFontMath (ast : FontMath.math_ast) : MT.document =
    MB.math MT.Block [MathmlLatex.fromFontMath ast]

  fun fromLatex (src : string) : MT.document =
    MathmlLatex.fromLatex {display = true} src
end
