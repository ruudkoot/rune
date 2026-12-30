(* W3C MathML 2.0/3.0 Presentation Markup codec for ODF delegated directly onto
   lib/mathml (docs/plans/lib/odf.md, M4; docs/plans/lib/mathml.md, M10).

   Implements: ODF_MATH *)
structure OdfMath :> ODF_MATH =
struct
  structure MT = MathmlTypes

  type mathml = MT.document

  val maxMathDepth = 256

  fun parseDocument (doc : Xml.document) : MT.document =
    MathmlXml.parseXml MathmlLimits.defaults doc

  fun writeDocument (m : MT.document) : Xml.document =
    MathmlXml.toXml {namespaceMode = MathmlXml.DefaultNamespace} m

  (* Extract non-whitespace UTF-8 separator codepoints from MathML `separators`. *)
  fun splitSeparators (s : string) : string vector =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            val (_, len) = Utf8.next (s, i)
            val tok = String.substring (s, i, len)
            val isWs = len = 1 andalso Char.isSpace (String.sub (s, i))
          in
            lp (i + len, if isWs then acc else tok :: acc)
          end
    in
      lp (0, [])
    end

  fun nodeToPlainTextAt (depth : int, n : MT.node) : string =
    if depth >= maxMathDepth then ""
    else
      let
        val d1 = depth + 1
        fun go x = nodeToPlainTextAt (d1, x)
        fun fmtPair (sb, sp) =
          (case sb of SOME x => "_" ^ go x | NONE => "") ^
          (case sp of SOME x => "^" ^ go x | NONE => "")
      in
        case n of
          MT.Mi {parts, ...} => MT.tokenText parts
        | MT.Mn {parts, ...} => MT.tokenText parts
        | MT.Mo {parts, ...} => MT.tokenText parts
        | MT.Mtext {parts, ...} => MT.tokenText parts
        | MT.Mspace _ => " "
        | MT.Ms {parts, lquote, rquote, ...} =>
            Option.getOpt (lquote, "\"") ^ MT.tokenText parts ^ Option.getOpt (rquote, "\"")
        | MT.Mrow {children, ...} => String.concat (List.map go children)
        | MT.Mfrac {num, den, ...} => "(" ^ go num ^ ")/(" ^ go den ^ ")"
        | MT.Msqrt {children, ...} => "sqrt(" ^ String.concat (List.map go children) ^ ")"
        | MT.Mroot {base, index, ...} => "root(" ^ go index ^ ", " ^ go base ^ ")"
        | MT.Msub {base, sub, ...} => go base ^ "_" ^ go sub
        | MT.Msup {base, sup, ...} => go base ^ "^" ^ go sup
        | MT.Msubsup {base, sub, sup, ...} =>
            go base ^ "_" ^ go sub ^ "^" ^ go sup
        | MT.Munder {base, under, ...} => go base ^ "_" ^ go under
        | MT.Mover {base, over, ...} => go base ^ "^" ^ go over
        | MT.Munderover {base, under, over, ...} =>
            go base ^ "_" ^ go under ^ "^" ^ go over
        | MT.Mmultiscripts {base, preScripts, postScripts, ...} =>
            String.concat (List.map fmtPair preScripts) ^
            go base ^
            String.concat (List.map fmtPair postScripts)
        | MT.Mfenced {openDelim, closeDelim, separators, children, ...} =>
            let
              val seps = splitSeparators separators
              val nSeps = Vector.length seps
              fun sepAt idx =
                if nSeps = 0 then ""
                else Vector.sub (seps, Int.min (idx, nSeps - 1)) ^ " "
              fun join (_, []) = ""
                | join (_, [x]) = go x
                | join (idx, x :: rest) = go x ^ sepAt idx ^ join (idx + 1, rest)
            in
              openDelim ^ join (0, children) ^ closeDelim
            end
        | MT.Menclose {children, ...} => String.concat (List.map go children)
        | MT.Mphantom {children, ...} => String.concat (List.map go children)
        | MT.Mtable {rows, ...} =>
            let
              fun fmtCell (MT.Mtd {children, ...}) = String.concat (List.map go children)
              fun fmtRow (MT.Mtr {cells, ...}) = String.concatWith ", " (List.map fmtCell cells)
                | fmtRow (MT.Mlabeledtr {cells, ...}) = String.concatWith ", " (List.map fmtCell cells)
            in
              "[" ^ String.concatWith "; " (List.map fmtRow rows) ^ "]"
            end
        | MT.Mstyle {children, ...} => String.concat (List.map go children)
        | MT.Merror {children, ...} => String.concat (List.map go children)
        | MT.Mpadded {children, ...} => String.concat (List.map go children)
        | MT.Maction {children, selection, ...} =>
            (case children of
               [] => ""
             | _ =>
                 let
                   val idx =
                     if selection <= 1 then 0
                     else Int.min (List.length children - 1, selection - 1)
                 in go (List.nth (children, idx)) end)
        | MT.Mstack {children, ...} => String.concat (List.map go children)
        | MT.Mlongdiv {divisor, result, stackRows, ...} =>
            String.concat (List.map go (result :: divisor :: stackRows))
        | MT.Msgroup {children, ...} => String.concat (List.map go children)
        | MT.Msrow {children, ...} => String.concat (List.map go children)
        | MT.Mscarries {children, ...} => String.concat (List.map go children)
        | MT.Mscarry {children, ...} => String.concat (List.map go children)
        | MT.Maligngroup _ => ""
        | MT.Malignmark _ => ""
        | MT.Msline _ => ""
        | MT.Semantics {body, ...} => go body
        | MT.RawElem el => Xml.textContent el
        | MT.Cn {parts, ...} => String.concat parts
        | MT.Ci {name, ...} => name
        | MT.Cs {value, ...} => value
        | MT.Csymbol {name, ...} => name
        | MT.Cbuiltin {name, ...} => name
        | MT.Cshare {href, ...} => href
        | MT.Cbytes _ => ""
        | MT.Capply {operator, args, ...} =>
            go operator ^ "(" ^ String.concatWith ", " (List.map go args) ^ ")"
        | MT.Cbind {operator, body, ...} =>
            go operator ^ "(" ^ go body ^ ")"
        | MT.Cerror {operator, args, ...} =>
            go operator ^ "(" ^ String.concatWith ", " (List.map go args) ^ ")"
        | MT.Ccontainer {items, ...} =>
            String.concatWith ", " (List.map go items)
      end

  fun toPlainText (m : MT.document) : string =
    String.concat (List.map (fn n => nodeToPlainTextAt (0, n)) (#body m))

  fun fromLatex (src : string) : MT.document =
    MathmlLatex.fromLatex {display = true} src
end
