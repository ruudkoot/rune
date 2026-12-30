(* MathmlIntent: W3C MathML 4.0 intent & arg parser, $ref binding validator,
   and ClearSpeak / SimpleSpeak speech synthesis (docs/plans/lib/mathml.md, M6).

   Implements: MATHML_INTENT *)
structure MathmlIntent :> MATHML_INTENT =
struct
  datatype intent_expr =
      Concept of {name : string, properties : string list}
    | Literal of string
    | ArgRef of {name : string, properties : string list}
    | Apply of {head : intent_expr, args : intent_expr list, properties : string list}

  datatype speech_style = SimpleSpeak | ClearSpeak

  fun fail msg = MathmlError.fail (MathmlError.IntentError, "MML-INTENT", msg)

  fun isIdentChar c =
    Char.isAlphaNum c orelse c = #"-" orelse c = #"_" orelse c = #"." orelse Char.ord c >= 128

  fun parseWith (lim : MathmlLimits.limits) (src : string) : intent_expr =
    let
      val n = String.size src
      val maxD = #maxIntentDepth lim
      val maxN = Int.max (#maxNodes lim, 1)
      val nodeCount = ref 0
      fun tickNode () =
        (nodeCount := !nodeCount + 1;
         if !nodeCount > maxN then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-INTENT-NODES", "intent expression exceeds maxNodes")
         else ())

      fun skipWs i =
        if i < n andalso Char.isSpace (String.sub (src, i)) then skipWs (i + 1) else i

      fun readIdent i =
        let
          fun lp j = if j < n andalso isIdentChar (String.sub (src, j)) then lp (j + 1) else j
          val e = lp i
        in
          if e = i then fail ("expected identifier at offset " ^ Int.toString i)
          else (String.substring (src, i, e - i), e)
        end

      fun readProps (i, acc) =
        let val j = skipWs i
        in
          if j < n andalso (String.sub (src, j) = #":" orelse String.sub (src, j) = #"@") then
            let
              val () = tickNode ()
              val (p, k) = readIdent (j + 1)
            in readProps (k, p :: acc) end
          else (List.rev acc, j)
        end

      fun parseExpr (depth, i0) : intent_expr * int =
        if depth > maxD then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-INTENT-DEPTH", "intent expression nesting exceeds maxIntentDepth")
        else
          let
            val () = tickNode ()
            val i = skipWs i0
            val () = if i >= n then fail "unexpected end of intent expression" else ()
            val c = String.sub (src, i)
            val (atom, p1) =
              if c = #"$" then
                let
                  val (nm, j) = readIdent (i + 1)
                  val (props, k) = readProps (j, [])
                in (ArgRef {name = nm, properties = props}, k) end
              else if c = #"'" then
                let
                  fun scanLit j =
                    if j >= n then fail "unterminated intent literal"
                    else if String.sub (src, j) = #"'" then j
                    else scanLit (j + 1)
                  val e = scanLit (i + 1)
                in (Literal (String.substring (src, i + 1, e - i - 1)), e + 1) end
              else if c = #"(" then
                fail "unexpected '(' without application head in intent"
              else
                let
                  val (nm, j) = readIdent i
                  val (props, k) = readProps (j, [])
                in
                  if nm = "" then fail "empty concept name"
                  else (Concept {name = nm, properties = props}, k)
                end

            fun parseCalls (callDepth, cur, pos) =
              let val j = skipWs pos
              in
                if j < n andalso String.sub (src, j) = #"(" then
                  if callDepth >= maxD then
                    MathmlError.fail (MathmlError.LimitExceeded, "MML-INTENT-DEPTH", "intent expression nesting exceeds maxIntentDepth")
                  else
                    let
                      val () = tickNode ()
                      val j1 = skipWs (j + 1)
                      fun readArgs (k, acc) =
                        let val k0 = skipWs k
                        in
                          if k0 >= n then fail "unterminated '(' in intent application"
                          else if String.sub (src, k0) = #")" then
                            fail ("unexpected ')' after ',' in intent at offset " ^ Int.toString k0)
                          else
                            let
                              val (arg, k1) = parseExpr (callDepth + 1, k0)
                              val k2 = skipWs k1
                            in
                              if k2 < n andalso String.sub (src, k2) = #"," then readArgs (k2 + 1, arg :: acc)
                              else if k2 < n andalso String.sub (src, k2) = #")" then (List.rev (arg :: acc), k2 + 1)
                              else fail ("expected ',' or ')' in intent at offset " ^ Int.toString k2)
                            end
                        end
                      val (args, afterParen) =
                        if j1 < n andalso String.sub (src, j1) = #")" then ([], j1 + 1)
                        else readArgs (j1, [])
                      val (props, afterProps) = readProps (afterParen, [])
                    in parseCalls (callDepth + 1, Apply {head = cur, args = args, properties = props}, afterProps) end
                else (cur, j)
              end
          in parseCalls (depth, atom, p1) end

      val (expr, endPos) = parseExpr (0, 0)
      val tail = skipWs endPos
    in
      if tail < n then fail ("unexpected trailing characters in intent at offset " ^ Int.toString tail)
      else expr
    end

  fun parse s = parseWith MathmlLimits.defaults s

  fun fmtProps [] = ""
    | fmtProps ps = String.concat (List.map (fn p => ":" ^ p) ps)

  fun toString expr =
    case expr of
      Concept {name, properties} => name ^ fmtProps properties
    | Literal s => "'" ^ s ^ "'"
    | ArgRef {name, properties} => "$" ^ name ^ fmtProps properties
    | Apply {head, args, properties} =>
        toString head ^ "(" ^ String.concatWith ", " (List.map toString args) ^ ")" ^ fmtProps properties

  fun referencedArgs expr =
    case expr of
      ArgRef {name, ...} => [name]
    | Apply {head, args, ...} => referencedArgs head @ List.concat (List.map referencedArgs args)
    | _ => []

  fun bvarChildren (MathmlTypes.Bvar {var, degree, ...}) : MathmlTypes.node list =
    case degree of SOME dg => [var, dg] | NONE => [var]

  fun qualChildren (q : MathmlTypes.content_qualifier) : MathmlTypes.node list =
    case q of
      MathmlTypes.QualBvar bv => bvarChildren bv
    | MathmlTypes.QualLowlimit x => [x]
    | MathmlTypes.QualUplimit x => [x]
    | MathmlTypes.QualDegree x => [x]
    | MathmlTypes.QualLogbase x => [x]
    | MathmlTypes.QualCondition x => [x]
    | MathmlTypes.QualDomainOfApp x => [x]
    | MathmlTypes.QualMomentAbout x => [x]
    | MathmlTypes.QualInterval (a, b) => [a, b]

  fun directChildren (n : MathmlTypes.node) : MathmlTypes.node list =
    case n of
      MathmlTypes.Mrow {children, ...} => children
    | MathmlTypes.Mfrac {num, den, ...} => [num, den]
    | MathmlTypes.Msqrt {children, ...} => children
    | MathmlTypes.Mroot {base, index, ...} => [base, index]
    | MathmlTypes.Mstyle {children, ...} => children
    | MathmlTypes.Merror {children, ...} => children
    | MathmlTypes.Mpadded {children, ...} => children
    | MathmlTypes.Mphantom {children, ...} => children
    | MathmlTypes.Mfenced {children, ...} => children
    | MathmlTypes.Menclose {children, ...} => children
    | MathmlTypes.Msub {base, sub, ...} => [base, sub]
    | MathmlTypes.Msup {base, sup, ...} => [base, sup]
    | MathmlTypes.Msubsup {base, sub, sup, ...} => [base, sub, sup]
    | MathmlTypes.Munder {base, under, ...} => [base, under]
    | MathmlTypes.Mover {base, over, ...} => [base, over]
    | MathmlTypes.Munderover {base, under, over, ...} => [base, under, over]
    | MathmlTypes.Mmultiscripts {base, postScripts, preScripts, ...} =>
        let
          fun optL NONE = [] | optL (SOME x) = [x]
          fun flat ps = List.concat (List.map (fn (a, b) => optL a @ optL b) ps)
        in base :: flat postScripts @ flat preScripts end
    | MathmlTypes.Mtable {rows, ...} =>
        List.concat (List.map (fn MathmlTypes.Mtr {cells, ...} => List.concat (List.map (fn MathmlTypes.Mtd {children, ...} => children) cells)
                                | MathmlTypes.Mlabeledtr {label = MathmlTypes.Mtd {children = lc, ...}, cells, ...} =>
                                    lc @ List.concat (List.map (fn MathmlTypes.Mtd {children, ...} => children) cells)) rows)
    | MathmlTypes.Mstack {children, ...} => children
    | MathmlTypes.Mlongdiv {divisor, result, stackRows, ...} => divisor :: result :: stackRows
    | MathmlTypes.Msgroup {children, ...} => children
    | MathmlTypes.Msrow {children, ...} => children
    | MathmlTypes.Mscarries {children, ...} => children
    | MathmlTypes.Mscarry {children, ...} => children
    | MathmlTypes.Maction {children, ...} => children
    | MathmlTypes.Capply {operator = f, qualifiers, args, ...} =>
        f :: List.concat (List.map qualChildren qualifiers) @ args
    | MathmlTypes.Cbind {operator = f, bvars, qualifiers, body, ...} =>
        f :: List.concat (List.map bvarChildren bvars) @ List.concat (List.map qualChildren qualifiers) @ [body]
    | MathmlTypes.Cerror {operator = f, args, ...} => f :: args
    | MathmlTypes.Ccontainer {qualifiers, items, ...} =>
        List.concat (List.map qualChildren qualifiers) @ items
    | MathmlTypes.Semantics {body, ...} => [body]
    | _ => []

  fun collectDeclaredArgsWith (maxD : int) (root : MathmlTypes.node) : (string * MathmlTypes.node) list =
    let
      val acc = ref ([] : (string * MathmlTypes.node) list)
      fun walk (d, n) =
        if d > maxD then ()
        else
          let val a = MathmlTypes.attrsOf n
          in
            (case #arg a of SOME nm => acc := (nm, n) :: !acc | NONE => ());
            (* Per MathML 4 section 5.1.3: stop descending into a child that defines its own intent scope *)
            if Option.isSome (#intent a) then ()
            else List.app (fn c => walk (d + 1, c)) (directChildren n)
          end
      val () = List.app (fn c => walk (1, c)) (directChildren root)
    in List.rev (!acc) end

  fun collectDeclaredArgs (root : MathmlTypes.node) : (string * MathmlTypes.node) list =
    collectDeclaredArgsWith (#maxDepth MathmlLimits.defaults) root

  fun validateNode (lim : MathmlLimits.limits) (root : MathmlTypes.node) : string list =
    let
      val errs = ref ([] : string list)
      val maxD = #maxDepth lim
      fun checkIntentStr (s : string, decls : (string * MathmlTypes.node) list) =
        (let
           val expr = parseWith lim s
           val refs = referencedArgs expr
         in
           List.app (fn r =>
             if List.exists (fn (nm, _) => nm = r) decls then ()
             else errs := ("unresolved intent argument reference $" ^ r) :: !errs) refs
         end handle MathmlError.Error {message, ...} => errs := message :: !errs)

      fun checkCell (d, MathmlTypes.Mtd {attrs, children, ...}) =
        (case #intent attrs of
           SOME s =>
             let val decls = List.concat (List.map (fn c =>
                   let val ca = MathmlTypes.attrsOf c
                       val self = case #arg ca of SOME nm => [(nm, c)] | NONE => []
                       val sub = if Option.isSome (#intent ca) then [] else collectDeclaredArgsWith maxD c
                   in self @ sub end) children)
             in checkIntentStr (s, decls) end
         | NONE => ();
         List.app (fn c => walk (d + 1, c)) children)

      and walk (d, n) =
        if d > maxD then
          errs := "MathML nesting depth exceeds maxDepth during intent validation" :: !errs
        else
          let val a = MathmlTypes.attrsOf n
          in
            (case #intent a of
               NONE => ()
             | SOME s => checkIntentStr (s, collectDeclaredArgsWith maxD n));
            case n of
              MathmlTypes.Mtable {rows, ...} =>
                List.app (fn r =>
                  case r of
                    MathmlTypes.Mtr {attrs = ra, cells} =>
                      (case #intent ra of
                         SOME s =>
                           let val kids = List.concat (List.map (fn MathmlTypes.Mtd {children, ...} => children) cells)
                               val decls = List.concat (List.map (fn c =>
                                 let val ca = MathmlTypes.attrsOf c
                                     val self = case #arg ca of SOME nm => [(nm, c)] | NONE => []
                                     val sub = if Option.isSome (#intent ca) then [] else collectDeclaredArgsWith maxD c
                                 in self @ sub end) kids)
                           in checkIntentStr (s, decls) end
                       | NONE => ();
                       List.app (fn c => checkCell (d + 1, c)) cells)
                  | MathmlTypes.Mlabeledtr {attrs = ra, label, cells} =>
                      (case #intent ra of
                         SOME s =>
                           let val allCells = label :: cells
                               val kids = List.concat (List.map (fn MathmlTypes.Mtd {children, ...} => children) allCells)
                               val decls = List.concat (List.map (fn c =>
                                 let val ca = MathmlTypes.attrsOf c
                                     val self = case #arg ca of SOME nm => [(nm, c)] | NONE => []
                                     val sub = if Option.isSome (#intent ca) then [] else collectDeclaredArgsWith maxD c
                                 in self @ sub end) kids)
                           in checkIntentStr (s, decls) end
                       | NONE => ();
                       checkCell (d + 1, label);
                       List.app (fn c => checkCell (d + 1, c)) cells)) rows
            | _ => List.app (fn c => walk (d + 1, c)) (directChildren n)
          end
      val () = walk (0, root)
    in List.rev (!errs) end

  (* ---- ClearSpeak / SimpleSpeak Accessible Speech Synthesis ---- *)

  fun speakConcept (s : string) : string =
    String.translate (fn #"-" => " " | #"_" => " " | c => String.str c) s

  fun speakOp (s : string) : string =
    case s of
      "+" => "plus"
    | "-" => "minus"
    | "\226\136\146" => "minus" (* U+2212 *)
    | "*" => "times"
    | "\195\151" => "times" (* U+00D7 *)
    | "\194\183" => "times" (* U+00B7 *)
    | "\226\139\133" => "times" (* U+22C5 *)
    | "/" => "divided by"
    | "\195\183" => "divided by" (* U+00F7 *)
    | "=" => "equals"
    | "\226\137\160" => "not equal to"
    | "<" => "less than"
    | ">" => "greater than"
    | "\226\137\164" => "less than or equal to"
    | "\226\137\165" => "greater than or equal to"
    | "\226\136\145" => "sum"
    | "\226\136\143" => "product"
    | "\226\136\171" => "integral"
    | "\226\136\158" => "infinity"
    | "\207\128" => "pi"
    | "\226\129\161" => "of"
    | "\226\129\162" => "times"
    | "\226\129\163" => ","
    | "\226\129\164" => "plus"
    | "\226\134\146" => "maps to"
    | "\226\136\136" => "in"
    | "\226\136\137" => "not in"
    | "\226\136\128" => "for all"
    | "\226\136\131" => "there exists"
    | _ => s

  fun hasProp (p : string, ps : string list) = List.exists (fn x => x = p) ps

  fun exprProps expr =
    case expr of
      Concept {properties, ...} => properties
    | ArgRef {properties, ...} => properties
    | Apply {properties, ...} => properties
    | Literal _ => []

  fun toSpeech ({style} : {style : speech_style}) (rootNode : MathmlTypes.node) : string =
    let
      val lim = MathmlLimits.defaults
      val maxD = #maxDepth lim
      val maxSteps = #maxEvalSteps lim
      val steps = ref 0

      fun sp (depth : int) (node : MathmlTypes.node) : string =
        if depth > maxD orelse !steps >= maxSteps then ""
        else
          let
            val () = steps := !steps + 1
            fun speakIntent (iDepth : int) (env : (string * MathmlTypes.node) list) (expr : intent_expr) : string =
              if iDepth > #maxIntentDepth lim orelse !steps >= maxSteps then ""
              else
                let val () = steps := !steps + 1
                in
                  case expr of
                    Literal s => s
                  | Concept {name, properties} =>
                      if hasProp ("silent", properties) then "" else speakConcept name
                  | ArgRef {name, properties} =>
                      if hasProp ("silent", properties) then ""
                      else
                        (case List.find (fn (k, _) => k = name) env of
                           SOME (_, target) => sp (depth + 1) target
                         | NONE => name)
                  | Apply {head, args, properties} =>
                      let
                        val allProps = properties @ exprProps head
                        val headName =
                          case head of
                            Concept {name, ...} => name
                          | Literal s => s
                          | _ => speakIntent (iDepth + 1) env head
                        val renderedArgs =
                          List.filter (fn s => s <> "") (List.map (speakIntent (iDepth + 1) env) args)
                      in
                        if hasProp ("silent", allProps) then String.concatWith " " renderedArgs
                        else if hasProp ("infix", allProps) then
                          (case renderedArgs of
                             [] => speakConcept headName
                           | [a] => speakConcept headName ^ " " ^ a
                           | _ => String.concatWith (" " ^ speakConcept headName ^ " ") renderedArgs)
                        else if hasProp ("postfix", allProps) then
                          if null renderedArgs then speakConcept headName
                          else String.concatWith " " renderedArgs ^ " " ^ speakConcept headName
                        else if hasProp ("prefix", allProps) then
                          if null renderedArgs then speakConcept headName
                          else speakConcept headName ^ " " ^ String.concatWith " " renderedArgs
                        else if hasProp ("function", allProps) then
                          if null renderedArgs then speakConcept headName
                          else speakConcept headName ^ " of " ^ String.concatWith " and " renderedArgs
                        else if headName = "power" andalso length renderedArgs = 2 then
                          let val b = hd renderedArgs val e = List.nth (renderedArgs, 1)
                          in
                            if e = "2" then b ^ " squared"
                            else if e = "3" then b ^ " cubed"
                            else b ^ " to the power of " ^ e
                          end
                        else if headName = "open-interval" andalso length renderedArgs = 2 then
                          "the open interval from " ^ hd renderedArgs ^ " to " ^ List.nth (renderedArgs, 1)
                        else if headName = "closed-interval" andalso length renderedArgs = 2 then
                          "the closed interval from " ^ hd renderedArgs ^ " to " ^ List.nth (renderedArgs, 1)
                        else if headName = "transpose" andalso length renderedArgs = 1 then
                          hd renderedArgs ^ " transpose"
                        else if headName = "derivative" andalso length renderedArgs = 2 then
                          "the derivative of " ^ hd renderedArgs ^ " with respect to " ^ List.nth (renderedArgs, 1)
                        else if null renderedArgs then speakConcept headName
                        else
                          case style of
                            ClearSpeak => speakConcept headName ^ " of " ^ String.concatWith " and " renderedArgs
                          | SimpleSpeak => speakConcept headName ^ " " ^ String.concatWith " " renderedArgs
                      end
                end
            val spSub = sp (depth + 1)
          in
            case #intent (MathmlTypes.attrsOf node) of
              SOME intentStr =>
                (let
                   val expr = parseWith lim intentStr
                   val env = collectDeclaredArgsWith maxD node
                 in speakIntent 0 env expr end
                 handle MathmlError.Error _ => "")
            | NONE =>
                case node of
                  MathmlTypes.Mi {parts, ...} => speakOp (MathmlTypes.tokenText parts)
                | MathmlTypes.Mn {parts, ...} => MathmlTypes.tokenText parts
                | MathmlTypes.Mo {parts, ...} => speakOp (MathmlTypes.tokenText parts)
                | MathmlTypes.Mtext {parts, ...} => MathmlTypes.tokenText parts
                | MathmlTypes.Ms {parts, ...} => "\"" ^ MathmlTypes.tokenText parts ^ "\""
                | MathmlTypes.Mspace _ => ""
                | MathmlTypes.Mrow {children, ...} =>
                    String.concatWith " " (List.filter (fn s => s <> "") (List.map spSub children))
                | MathmlTypes.Mstyle {children, ...} =>
                    String.concatWith " " (List.filter (fn s => s <> "") (List.map spSub children))
                | MathmlTypes.Mpadded {children, ...} =>
                    String.concatWith " " (List.filter (fn s => s <> "") (List.map spSub children))
                | MathmlTypes.Merror {children, ...} =>
                    "error " ^ String.concatWith " " (List.map spSub children)
                | MathmlTypes.Mphantom _ => ""
                | MathmlTypes.Mfrac {num, den, ...} =>
                    (case style of
                       ClearSpeak => "the fraction with numerator " ^ spSub num ^ " and denominator " ^ spSub den
                     | SimpleSpeak => spSub num ^ " over " ^ spSub den)
                | MathmlTypes.Msqrt {children, ...} =>
                    "square root of " ^ String.concatWith " " (List.map spSub children)
                | MathmlTypes.Mroot {base, index, ...} =>
                    let val idx = spSub index
                    in
                      if idx = "3" then "cube root of " ^ spSub base
                      else idx ^ " root of " ^ spSub base
                    end
                | MathmlTypes.Msub {base, sub, ...} => spSub base ^ " sub " ^ spSub sub
                | MathmlTypes.Msup {base, sup, ...} =>
                    let val e = spSub sup
                    in
                      if e = "2" then spSub base ^ " squared"
                      else if e = "3" then spSub base ^ " cubed"
                      else spSub base ^ " to the power of " ^ e
                    end
                | MathmlTypes.Msubsup {base, sub, sup, ...} =>
                    spSub base ^ " sub " ^ spSub sub ^ " to the power of " ^ spSub sup
                | MathmlTypes.Munder {base, under, ...} => spSub base ^ " under " ^ spSub under
                | MathmlTypes.Mover {base, over, ...} => spSub base ^ " over " ^ spSub over
                | MathmlTypes.Munderover {base, under, over, ...} =>
                    spSub base ^ " from " ^ spSub under ^ " to " ^ spSub over
                | MathmlTypes.Mmultiscripts {base, postScripts, preScripts, ...} =>
                    let
                      fun showPair (a, b) =
                        (case a of SOME x => " sub " ^ spSub x | NONE => "")
                        ^ (case b of SOME y => " sup " ^ spSub y | NONE => "")
                    in
                      (if null preScripts then "" else "prescript" ^ String.concat (List.map showPair preScripts) ^ " ")
                      ^ spSub base ^ String.concat (List.map showPair postScripts)
                    end
                | MathmlTypes.Mfenced {openDelim, closeDelim, children, ...} =>
                    openDelim ^ " " ^ String.concatWith ", " (List.map spSub children) ^ " " ^ closeDelim
                | MathmlTypes.Menclose {children, ...} =>
                    String.concatWith " " (List.map spSub children)
                | MathmlTypes.Mtable {rows, ...} =>
                    "table with " ^ Int.toString (length rows) ^ " rows"
                | MathmlTypes.Mstack {children, ...} =>
                    "stacked arithmetic " ^ String.concatWith " " (List.map spSub children)
                | MathmlTypes.Mlongdiv {divisor, result, ...} =>
                    "long division by " ^ spSub divisor ^ " quotient " ^ spSub result
                | MathmlTypes.Maction {selection, children, ...} =>
                    if selection >= 1 andalso selection <= length children then spSub (List.nth (children, selection - 1))
                    else (case children of c :: _ => spSub c | [] => "")
                | MathmlTypes.Cn {parts, ...} => String.concatWith " / " parts
                | MathmlTypes.Ci {name, ...} => name
                | MathmlTypes.Cs {value, ...} => value
                | MathmlTypes.Csymbol {name, ...} => speakConcept name
                | MathmlTypes.Cbuiltin {name, ...} => speakConcept name
                | MathmlTypes.Capply {operator = f, args, ...} =>
                    spSub f ^ " of " ^ String.concatWith " and " (List.map spSub args)
                | MathmlTypes.Cbind {operator = f, body, ...} => spSub f ^ " " ^ spSub body
                | MathmlTypes.Semantics {body, ...} => spSub body
                | _ => ""
          end
    in sp 0 rootNode end

  fun documentToSpeech opts (doc : MathmlTypes.document) : string =
    case #alttext doc of
      SOME alt => alt
    | NONE => String.concatWith " " (List.filter (fn s => s <> "") (List.map (toSpeech opts) (#body doc)))
end
