(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `NlpDoc.t`, `Tokenizer.encoding`, and `NlpParse.tree`, plus
   Wadler-Lindig formatters for `NlpEval.classification_report`.

   Implements: NLP_REPL *)
structure NlpRepl :> NLP_REPL =
struct
  val maxTokens : int ref = ref 24
  val ascii : bool ref = ref false
  val showSpans : bool ref = ref true

  fun fmtFixed (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5e~12 then 0.0
              else x
      val s = Real.fmt (StringCvt.FIX (SOME dec)) y
    in
      String.map (fn c => if c = #"~" then #"-" else c) s
    end

  fun sanitizeText (s : string) : string =
    let
      val clean =
        String.translate (fn c =>
          if c = #"\n" orelse c = #"\r" orelse c = #"\t" then " "
          else String.str c) s
    in
      if Utf8.isValid clean then clean
      else Utf8.implode (Utf8.explode clean)
    end

  fun truncateText (maxChars : int) (s : string) : string =
    let
      val clean = sanitizeText s
      val cps = Utf8.explode clean
    in
      if List.length cps <= maxChars then clean
      else Utf8.implode (List.take (cps, maxChars)) ^ "..."
    end

  fun padDisplayRight (width : int, s : string) : string =
    let val w = DisplayWidth.columns s
    in
      if w >= width then s
      else s ^ String.implode (List.tabulate (width - w, fn _ => #" "))
    end

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  fun prettyDoc (doc : NlpDoc.t) : unit Pretty.doc =
    let
      val useAscii = !ascii
      val sep = if useAscii then " | " else " \194\183 "
      val bullet = if useAscii then "* " else "\226\148\156\226\148\128 "
      val tailBullet = if useAscii then "` " else "\226\148\148\226\148\128 "
      val toks = NlpDoc.tokens doc
      val sents = NlpDoc.sentences doc
      val ents = NlpDoc.entities doc
      val nToks = Vector.length toks
      val nSents = Vector.length sents
      val nEnts = Vector.length ents
      val langPart =
        case NlpDoc.language doc of
          SOME l => "lang=" ^ sanitizeText l ^ sep
        | NONE => ""
      val header =
        Pretty.text (
          "Doc: " ^ langPart
          ^ Int.toString nToks ^ " tokens"
          ^ sep ^ Int.toString nSents ^ " sentences"
          ^ sep ^ Int.toString nEnts ^ " entities")
      val raw = NlpDoc.text doc
      val textLine =
        if raw = "" then []
        else [Pretty.text ("Text: \"" ^ truncateText 72 raw ^ "\"")]
      val limit = Int.max (0, !maxTokens)
      val showN = Int.min (nToks, limit)
      val spansOn = !showSpans
      fun fmtTok i =
        let
          val tok = Vector.sub (toks, i)
          val sp = #span tok
          val spanPart =
            if spansOn then
              " [" ^ Int.toString (#startByte sp) ^ ".." ^ Int.toString (#endByte sp) ^ ")"
            else ""
          val posPart =
            case (#upos tok, #xpos tok) of
              (SOME u, _) => " upos=" ^ sanitizeText u
            | (NONE, SOME x) => " xpos=" ^ sanitizeText x
            | (NONE, NONE) => ""
          val lemmaPart =
            case #lemma tok of
              SOME l => " lemma=" ^ sanitizeText l
            | NONE => ""
          val depPart =
            case (#head tok, #deprel tok) of
              (SOME h, SOME r) => " dep=" ^ Int.toString h ^ ":" ^ sanitizeText r
            | (SOME h, NONE) => " dep=" ^ Int.toString h
            | (NONE, SOME r) => " dep=" ^ sanitizeText r
            | (NONE, NONE) => ""
          val prefix = if i = showN - 1 andalso showN = nToks then tailBullet else bullet
        in
          Pretty.text (
            prefix ^ padDisplayRight (3, Int.toString (#id tok))
            ^ " \"" ^ truncateText 24 (#form tok) ^ "\""
            ^ spanPart ^ posPart ^ lemmaPart ^ depPart)
        end
      val tokLines =
        if showN = 0 then []
        else
          let val rows = List.tabulate (showN, fmtTok)
          in
            if nToks > showN then
              rows @ [Pretty.text (tailBullet ^ "... (" ^ Int.toString (nToks - showN) ^ " more tokens)")]
            else rows
          end
      val entLines =
        if nEnts = 0 then []
        else
          let
            val entLim = Int.min (nEnts, Int.max (1, limit))
            fun fmtEnt i =
              let
                val e = Vector.sub (ents, i)
                val sp = #span e
                val spStr =
                  if spansOn then
                    " [" ^ Int.toString (#startByte sp) ^ ".." ^ Int.toString (#endByte sp) ^ ")"
                  else ""
              in
                sanitizeText (#label e)
                ^ "[" ^ Int.toString (#startToken e) ^ ".." ^ Int.toString (#endToken e) ^ ")"
                ^ spStr
              end
            val parts = List.tabulate (entLim, fmtEnt)
            val more =
              if nEnts > entLim then ", ... (+" ^ Int.toString (nEnts - entLim) ^ ")"
              else ""
          in
            [Pretty.text ("Entities: " ^ String.concatWith ", " parts ^ more)]
          end
      val propPairs = NlpDoc.props doc
      val propLines =
        if List.null propPairs then []
        else
          [Pretty.text (
             "Props: " ^ String.concatWith ", "
               (List.map (fn (k, v) => sanitizeText k ^ "=" ^ truncateText 32 v) propPairs))]
    in
      Pretty.group (joinLines (header :: textLine @ tokLines @ entLines @ propLines))
    end

  fun prettyEncoding (enc : Tokenizer.encoding) : unit Pretty.doc =
    let
      val useAscii = !ascii
      val sep = if useAscii then " | " else " \194\183 "
      val bullet = if useAscii then "* " else "\226\148\156\226\148\128 "
      val tailBullet = if useAscii then "` " else "\226\148\148\226\148\128 "
      val n = Tokenizer.encodingLength enc
      val idVec = Tokenizer.ids enc
      val tokVec = Tokenizer.tokens enc
      val offVec = Tokenizer.offsets enc
      val tidVec = Tokenizer.typeIds enc
      val maskVec = Tokenizer.attentionMask enc
      val specVec = Tokenizer.specialTokensMask enc
      val nOver = List.length (Tokenizer.overflowing enc)
      val overPart =
        if nOver = 0 then ""
        else sep ^ Int.toString nOver ^ " overflowing"
      val header =
        Pretty.text ("Encoding: " ^ Int.toString n ^ " tokens" ^ overPart)
      val limit = Int.max (0, !maxTokens)
      val showN = Int.min (n, limit)
      val spansOn = !showSpans
      fun fmtTok i =
        let
          val id = Vector.sub (idVec, i)
          val tok = Vector.sub (tokVec, i)
          val sp = Vector.sub (offVec, i)
          val tid = Vector.sub (tidVec, i)
          val m = Vector.sub (maskVec, i)
          val s = Vector.sub (specVec, i)
          val spanPart =
            if spansOn then
              " [" ^ Int.toString (#startByte sp) ^ ".." ^ Int.toString (#endByte sp) ^ ")"
            else ""
          val specPart = if s <> 0 then " [special]" else ""
          val prefix = if i = showN - 1 andalso showN = n then tailBullet else bullet
        in
          Pretty.text (
            prefix ^ padDisplayRight (3, Int.toString i)
            ^ " id=" ^ padDisplayRight (6, Int.toString id)
            ^ " \"" ^ truncateText 24 tok ^ "\""
            ^ spanPart ^ " type=" ^ Int.toString tid ^ " mask=" ^ Int.toString m ^ specPart)
        end
      val rows = List.tabulate (showN, fmtTok)
      val tokLines =
        if n > showN then
          rows @ [Pretty.text (tailBullet ^ "... (" ^ Int.toString (n - showN) ^ " more tokens)")]
        else rows
    in
      Pretty.group (joinLines (header :: tokLines))
    end

  fun prettyParseTree (tr : NlpParse.tree) : unit Pretty.doc =
    let
      val useAscii = !ascii
      val midBranch = if useAscii then "|- " else "\226\148\156\226\148\128 "
      val lastBranch = if useAscii then "`- " else "\226\148\148\226\148\128 "
      val midCont = if useAscii then "|  " else "\226\148\130  "
      val lastCont = "   "
      val nodeLimit = Int.max (16, Int.max (0, !maxTokens) * 4)
      val visited = ref 0
      val linesRev = ref ([] : unit Pretty.doc list)

      fun push s = linesRev := Pretty.text s :: !linesRev

      fun walk (prefix : string, isRoot : bool, isLast : bool, depth : int, node : NlpParse.tree) : unit =
        if !visited >= nodeLimit then ()
        else
          let
            val _ = visited := !visited + 1
            val branch =
              if isRoot then ""
              else if isLast then lastBranch
              else midBranch
            val childPrefix =
              if isRoot then ""
              else prefix ^ (if isLast then lastCont else midCont)
          in
            case node of
              NlpParse.Leaf (pos, word) =>
                push (prefix ^ branch ^ sanitizeText pos ^ " \"" ^ truncateText 32 word ^ "\"")
            | NlpParse.Node (lbl, children) =>
                (push (prefix ^ branch ^ sanitizeText lbl);
                 if depth >= 32 andalso not (List.null children) then
                   push (childPrefix ^ lastBranch ^ "...")
                 else
                   let
                     val nc = List.length children
                     fun iter (_, []) = ()
                       | iter (idx, c :: cs) =
                           if !visited >= nodeLimit then
                             push (childPrefix ^ lastBranch ^ "... (truncated)")
                           else
                             (walk (childPrefix, false, idx + 1 = nc, depth + 1, c);
                              iter (idx + 1, cs))
                   in
                     iter (0, children)
                   end)
          end
    in
      walk ("", true, true, 0, tr);
      Pretty.group (joinLines (List.rev (!linesRev)))
    end

  fun prettyEval (rep : NlpEval.classification_report) : unit Pretty.doc =
    let
      val useAscii = !ascii
      val sep = if useAscii then " | " else " \194\183 "
      val bullet = if useAscii then "* " else "\226\148\156\226\148\128 "
      val tailBullet = if useAscii then "` " else "\226\148\148\226\148\128 "
      val header =
        Pretty.text (
          "Eval: acc=" ^ fmtFixed 4 (#accuracy rep)
          ^ sep ^ "macroF1=" ^ fmtFixed 4 (#macroF1 rep)
          ^ sep ^ "microF1=" ^ fmtFixed 4 (#microF1 rep)
          ^ sep ^ "weightedF1=" ^ fmtFixed 4 (#weightedF1 rep)
          ^ sep ^ "kappa=" ^ fmtFixed 4 (#kappa rep))
      val clsList = #perClass rep
      val nCls = List.length clsList
      val limit = Int.max (1, !maxTokens)
      val showN = Int.min (nCls, limit)
      fun fmtCls i =
        let
          val c : NlpEval.class_metrics = List.nth (clsList, i)
          val prefix = if i = showN - 1 andalso showN = nCls then tailBullet else bullet
        in
          Pretty.text (
            prefix ^ padDisplayRight (12, truncateText 12 (#label c))
            ^ " P=" ^ fmtFixed 4 (#precision c)
            ^ " R=" ^ fmtFixed 4 (#recall c)
            ^ " F1=" ^ fmtFixed 4 (#f1 c)
            ^ " (n=" ^ Int.toString (#support c) ^ ")")
        end
      val clsLines =
        if showN = 0 then []
        else
          let val rows = List.tabulate (showN, fmtCls)
          in
            if nCls > showN then
              rows @ [Pretty.text (tailBullet ^ "... (" ^ Int.toString (nCls - showN) ^ " more classes)")]
            else rows
          end
      val mat = #confusion rep
      val nMat = Vector.length mat
      val matLines =
        if nMat = 0 orelse nMat > 12 then []
        else
          let
            val rowDocs =
              List.tabulate (nMat, fn r =>
                let
                  val row = Vector.sub (mat, r)
                  val lbl =
                    if r < Vector.length (#labels rep) then
                      padDisplayRight (10, truncateText 10 (Vector.sub (#labels rep, r)))
                    else padDisplayRight (10, Int.toString r)
                  val cells =
                    List.tabulate (Vector.length row, fn c => Int.toString (Vector.sub (row, c)))
                in
                  Pretty.text ("  " ^ lbl ^ " [" ^ String.concatWith ", " cells ^ "]")
                end)
          in
            Pretty.text ("Confusion (" ^ Int.toString nMat ^ "x" ^ Int.toString nMat ^ "):") :: rowDocs
          end
    in
      Pretty.group (joinLines (header :: clsLines @ matLines))
    end

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun docToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    let
      val width = Int.max (40, !Compiler.lineLength)
      val pieces = Pretty.layout width doc
      fun spaces n =
        if n <= 0 then ""
        else CharVector.tabulate (n, fn _ => #" ")
      fun loop ([], acc) =
            Compiler.PrettyBlock (0, true, [], List.rev acc)
        | loop (p :: ps, acc) =
            case p of
              Pretty.Text s => loop (ps, textNode s :: acc)
            | Pretty.Newline ind =>
                let
                  val acc' = Compiler.PrettyLineBreak :: acc
                  val acc'' =
                    if ind > 0 then Compiler.PrettyString (spaces ind) :: acc'
                    else acc'
                in
                  loop (ps, acc'')
                end
            | Pretty.Begin () => loop (ps, acc)
            | Pretty.End => loop (ps, acc)
    in
      loop (pieces, [])
    end

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun ppDoc (d : int) () (doc : NlpDoc.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyDoc doc)

  fun ppEncoding (d : int) () (enc : Tokenizer.encoding) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyEncoding enc)

  fun ppParseTree (d : int) () (tr : NlpParse.tree) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyParseTree tr)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter ppDoc;
     Compiler.addPrettyPrinter ppEncoding;
     Compiler.addPrettyPrinter ppParseTree)

  val () = installPrinters ()
end
