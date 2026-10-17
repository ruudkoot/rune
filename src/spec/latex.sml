(* latex.sml -- the document backend (docs/plans/specification.md, D9 and M8): the loaded specification typeset
   as a document in the shape of The Definition of Standard ML (Revised), over the book's own macro file
   (mac.tex, read by path, never copied: spec/doc/README.md), in the book's order (spec/doc/structure.txt): the
   grammar figures from `grammar', the object figures from `objects', the operations from `define', every rule
   section with its rules numbered as the book numbers them, the tables of Appendices A-E from `derived' and
   `basis', the readings as notes beside the rules, Rune's own commentary (the rules' `comment' fields) after
   them, and, behind the switch --book-prose, the book's comment paragraphs pulled from the sources by line.
   A layer that adds rules is a chapter of its own (Extensions); a layer that replaces readings is the Deviations
   appendix.  `runespec SPECS --latex --out DIR [--book-sources DIR] [--book-prose] [--errata]' writes DIR/spec.tex;
   the name map is spec/doc/names.txt read at run time (TexNames), the preamble spec/doc/preamble.tex and the
   macros spec/doc/own.tex are inlined.  The output is deterministic: no date, no path unless --book-sources. *)
structure Latex =
struct
  structure P = RsParse
  structure T = TexNames
  open Rules
  datatype tok = datatype P.tok
  exception Export of string
  fun fail s = raise Export s

  type options = {out : string, docDir : string, names : string, bookSources : string, bookProse : bool, errata : bool}

  (* ---------- the output ---------- *)
  val buf : string list ref = ref []
  fun emit s = buf := s :: !buf
  fun line s = emit (s ^ "\n")
  fun lines ls = List.app line ls

  fun writeFile (path : string, text : string) =
    let val out = TextIO.openOut path handle IO.Io _ => fail ("latex: cannot write " ^ path)
    in TextIO.output (out, text); TextIO.closeOut out end
  fun takeWhile f [] = [] | takeWhile f (x :: xs) = if f x then x :: takeWhile f xs else []
  fun dropWhile f [] = [] | dropWhile f (l as x :: xs) = if f x then dropWhile f xs else l
  fun lex (l : string) : tok list = List.map #1 (P.lexLine l)
  fun blex (l : string) : tok list = List.map #1 (T.bracket (P.lexLine l))
  fun nonblank (l : string) = not (List.all Char.isSpace (String.explode l))
  fun words (s : string) = String.tokens Char.isSpace s
  fun squash (s : string) = String.concatWith " " (words s)
  val esc = T.escapeText
  (* a side note of the spec (`n >= 2', `vid new'): words, the comparisons as mathematics *)
  fun noteText (s : string) : string =
    let fun go [] = []
          | go (">=" :: r) = "$\\geq$" :: go r
          | go ("<=" :: r) = "$\\leq$" :: go r
          | go (w :: r) = esc w :: go r
    in String.concatWith " " (go (words s)) end
  fun titleText (s : string) = noteText s

  (* ---------- the loaded files as items, with their file and layer ---------- *)
  type item = P.item
  val items : item list ref = ref []
  fun layerOfFile (f : string) = (case List.find (fn (f', _) => f' = f) (!P.layerOfFile) of SOME (_, l) => l | NONE => "")
  fun baseLayer () = (case !P.layers of l :: _ => #name l | [] => "")
  fun layerOfRule (r : rule) = (case List.find (fn (l, _) => l = #label r) (!P.ruleLayer) of SOME (_, ly) => ly | NONE => baseLayer ())
  fun specNameOf (f : string) = (case List.find (fn it => #kw it = "spec" andalso #file it = f) (!items) of SOME it => String.concatWith " " (List.tl (words (#header it))) | NONE => "")
  (* the items of a file, each with the semantics in force where it stands *)
  fun itemsOf (f : string) : (item * string) list =
    let val sem = ref "static"
    in List.mapPartial (fn it => (if #kw it = "semantics" then sem := (case words (#header it) of [_, s] => s | _ => "static") else ();
                                  if #file it = f then SOME (it, !sem) else NONE)) (!items) end
  fun ofKind (its : (item * string) list, kw : string) = List.filter (fn (it, _) => #kw it = kw) its
  fun bodyLines (it : item) = List.filter nonblank (#body it)

  (* the base files by their part: SML97.Core, SML97.Modules, SML97.Programs *)
  fun fileOfPart (part : string) : string option =
    List.find (fn f => String.isSuffix part (specNameOf f) andalso layerOfFile f = baseLayer ()) (!P.files)

  (* ---------- the book's labels (structure.txt, section 3) ---------- *)
  val bookLabels : (int * string) list =
    [(1, "sconexp-rule"), (2, "varexp-rule"), (4, "let-rule"), (7, "atexp-rule"), (9, "typedexp-rule"), (11, "raiseexp-rule"), (14, "mrule-rule"),
     (15, "valdec-rule"), (17, "datatypedec-rule"), (18, "datatyperepldec-rule"), (19, "abstypedec-rule"), (20, "exceptiondec-rule"),
     (25, "valbind-rule"), (26, "recvalbind-rule"), (30, "exnbind1-rule"), (31, "exnbind2-rule"), (34, "varpat-rule"), (35, "constpat-rule"),
     (39, "longlab-rule"), (43, "layeredpat-rule"), (46, "constype-rule"), (50, "generative-strexp-rule"), (52, "transparent-constraint-rule"),
     (53, "opaque-constraint-rule"), (54, "functor-application-rule"), (55, "letstrexp-rule"), (56, "dec-rule"), (61, "structure-binding-rule"),
     (62, "encapsulating-sigexp-rule"), (63, "signature-identifier-rule"), (64, "wheretype-rule"), (65, "topmost-sigexp-rule"),
     (66, "single-sigdec-rule"), (67, "sigbind-rule"), (68, "valspec-rule"), (69, "typespec-rule"), (70, "eqtypspec-rule"),
     (71, "datatypespec-rule"), (72, "datatypereplspec-rule"), (73, "exceptionspec-rule"), (75, "inclspec-rule"), (77, "seqspec-rule"),
     (78, "sharspec-rule"), (80, "typdesc-rule"), (81, "datdesc-rule"), (83, "exndesc-rule"), (84, "strdesc-rule"), (85, "singfundec-rule"),
     (86, "funbind-rule"), (87, "strdectopdec-rule"), (89, "fundectopdec-rule"), (91, "varexp-dyn-rule"), (97, "conapp-dyn-rule"),
     (99, "refapp-dyn-rule"), (100, "assapp-dyn-rule"), (102, "closapp-dyn-rule"), (103, "closapp-dyn-rule1"), (104, "handlexp-dyn-rule1"),
     (105, "handlexp-dyn-rule2"), (106, "handlexp-dyn-rule3"), (108, "fnexp-dyn-rule"), (130, "exnbind-dyn-rule1"), (134, "sconpat-dyn-rule2"),
     (137, "exconapat-dyn-rule2"), (141, "longlab-dyn-rule1"), (142, "longlab-dyn-rule2"), (145, "conpat-dyn-rule2"), (147, "exconpat-dyn-rule2"),
     (154, "functor-application-dyn-rule"), (172, "structurespec-dyn-rule"), (175, "seqspec-dyn-rule"), (187, "fail-elab-prog-rule"),
     (188, "dyn-exc-prog-rule"), (189, "success-prog-rule")]
  fun labelOf (r : rule) = (case List.find (fn (n, _) => n = #number r) bookLabels of SOME (_, l) => l | NONE => "rule-" ^ #label r)

  (* ---------- the book's layout where it departs from the spec's lines (structure.txt, section 6) ---------- *)
  (* the premise rows of a rule as cells of premise indices (1-based), where the spec's lines are not the book's rows *)
  val premiseRows : (int * int list list list) list =
    [(19, [[[1], [2]], [[3], [4]]]), (54, [[[1]], [[2]], [[3]]]), (102, [[[1, 2]], [[3]]]), (103, [[[1, 2]], [[3]]]),
     (144, [[[1, 2, 3]], [[4]]]), (146, [[[1, 2]], [[3]]]), (188, [[[1], []], [[2], [3]]]), (189, [[[1], []], [[2], [3]], [[], [4]]])]
  val premiseColumns : (int * string) list = [(15, "l"), (19, "rl"), (188, "lr"), (189, "ll")]
  (* a conclusion broken after the arrow: the column and the indent of its second row *)
  val conclusionRows : (int * (string * string)) list =
    [(27, ("c", "\\qquad\\qquad\\qquad")), (28, ("l", "\\qquad")), (29, ("c", "\\qquad\\qquad\\qquad")), (30, ("l", "\\qquad")),
     (81, ("l", "\\qquad")), (82, ("l", "\\qquad")), (83, ("l", "\\quad\\quad")), (86, ("c", "\\qquad\\qquad\\qquad")), (182, ("c", "\\qquad\\qquad\\qquad"))]

  (* ---------- Rossberg's errata at the sites the roadmap names ---------- *)
  fun replaceFirst (s : string, old : string, new : string) : string =
    let val n = String.size old
        fun go i = if i + n > String.size s then s
                   else if String.substring (s, i, n) = old then String.substring (s, 0, i) ^ new ^ String.extract (s, i + n, NONE)
                   else go (i + 1)
    in go 0 end
  fun replaceAll (s : string, old : string, new : string) : string =
    let val n = String.size old
        fun go (i, acc) = if i + n > String.size s then acc ^ String.extract (s, i, NONE)
                          else if String.substring (s, i, n) = old then go (i + n, acc ^ new)
                          else go (i + 1, acc ^ String.str (String.sub (s, i)))
    in if n = 0 then s else go (0, "") end

  (* ---------- the rule sections ---------- *)
  val bookProseOn = ref false
  val errataOn = ref false
  val bookDir = ref ""
  val liveCache : (string * string) list ref = ref []
  fun liveText (file : string) : string =
    (case List.find (fn (f, _) => f = file) (!liveCache) of
       SOME (_, t) => t
     | NONE => let val path = !bookDir ^ "/" ^ file
                   val t = T.bookLive (P.readFile path handle IO.Io _ => fail ("latex: --book-prose: cannot read " ^ path))
               in liveCache := (file, t) :: !liveCache; t end)
  (* the comment paragraphs of the rule sections (structure.txt, section 3): judgement key -> file, lines (to = 0: one paragraph) *)
  val proseTable : (string * (string * int * int)) list =
    [("static/atexp", ("statcor.tex", 657, 672)), ("static/exp", ("statcor.tex", 720, 735)), ("static/mrule", ("statcor.tex", 755, 0)),
     ("static/dec", ("statcor.tex", 868, 924)), ("static/valbind", ("statcor.tex", 947, 961)), ("static/typbind", ("statcor.tex", 976, 0)),
     ("static/datbind", ("statcor.tex", 1009, 0)), ("static/conbind", ("statcor.tex", 1038, 0)), ("static/exbind", ("statcor.tex", 1104, 1119)),
     ("static/atpat", ("statcor.tex", 1183, 1189)), ("static/patrow", ("statcor.tex", 1222, 1226)), ("static/ty", ("statcor.tex", 1325, 0)),
     ("static/tyrow", ("statcor.tex", 1339, 0)),
     ("static/strexp", ("statmod.tex", 542, 588)), ("static/sigexp", ("statmod.tex", 715, 731)), ("static/sigexp/Sig", ("statmod.tex", 747, 0)),
     ("static/spec", ("statmod.tex", 943, 964)), ("static/typdesc", ("statmod.tex", 1000, 0)), ("static/funbind", ("statmod.tex", 1292, 0)),
     ("static/topdec", ("statmod.tex", 1355, 1367)),
     ("dynamic/atexp", ("dyncor.tex", 378, 392)), ("dynamic/exprow", ("dyncor.tex", 400, 0)), ("dynamic/exp", ("dyncor.tex", 508, 536)),
     ("dynamic/match", ("dyncor.tex", 562, 0)), ("dynamic/exbind", ("dyncor.tex", 762, 767)), ("dynamic/atpat", ("dyncor.tex", 862, 874)),
     ("dynamic/patrow", ("dyncor.tex", 897, 901)), ("dynamic/pat", ("dyncor.tex", 1030, 1040)),
     ("dynamic/strexp", ("dynmod.tex", 232, 240)), ("programs/program", ("prog.tex", 104, 113))]
  val prosePulled = ref 0

  (* the readings attached to a rule number: `N.name' (several names, comma-separated); `8.x' is Chapter 8's *)
  fun readingNumbers (r : reading) : int list =
    List.mapPartial (fn part =>
      (case String.fields (fn c => c = #".") part of
         [n, rest] => if List.all Char.isDigit (String.explode n) andalso n <> "8" andalso not (List.exists Char.isDigit (String.explode rest))
                      then Int.fromString n else NONE
       | _ => NONE)) (List.map squash (String.fields (fn c => c = #",") (#name r)))
  fun readingsOfRule (n : int) = List.filter (fn rd => List.exists (fn m => m = n) (readingNumbers rd)) (!P.readings)
  fun readingsWithPrefix (pre : string) = List.filter (fn rd => List.exists (fn part => String.isPrefix pre (squash part)) (String.fields (fn c => c = #",") (#name rd))) (!P.readings)
  fun readingText (rd : reading) = esc (squash (String.concatWith " " (String.fields (fn c => c = #"\n") (#text rd))))
  fun readingPara (rd : reading) = line ("\\readingpara{" ^ esc (#name rd) ^ "}{" ^ esc (#title rd) ^ "}{" ^ readingText rd ^ "}")

  (* one rule: the \semrule call (its three arguments), from the spec's lines *)
  fun ruleTex (r : rule) : string * string * string =
    let
      val where_ = "rule " ^ #label r
      val ls = #lines r
      fun isDash l = String.isPrefix "----" (String.concat (words l))
      val premLines = List.filter nonblank (takeWhile (fn l => not (isDash l)) ls)
      val conclLines = List.filter nonblank (case dropWhile (fn l => not (isDash l)) ls of _ :: rest => rest | [] => [])
      val prems = List.concat (List.map (fn l => List.map (fn ts => T.premise (ts, where_)) (T.splitPremises (T.bracket (P.lexLine l)))) premLines)
      val perLine = List.map (fn l => List.length (T.splitPremises (T.bracket (P.lexLine l)))) premLines
      (* the rows: the spec's lines, or the book's regrouping *)
      fun nth i = List.nth (prems, i - 1)
      val rows : string list list =
        (case List.find (fn (n, _) => n = #number r) premiseRows of
           SOME (_, cells) => List.map (fn row => List.map (fn cell => String.concatWith "\\qquad" (List.map nth cell)) row) cells
         | NONE => let fun split ([], _) = [] | split (k :: ks, ps) = [String.concatWith "\\qquad" (List.take (ps, k))] :: split (ks, List.drop (ps, k))
                   in split (perLine, prems) end)
      val col = (case List.find (fn (n, _) => n = #number r) premiseColumns of SOME (_, c) => c | NONE => "c")
      val premTex = (case rows of
                       [] => ""
                     | [[one]] => one
                     | _ => "\\begin{array}{" ^ col ^ "}" ^ String.concatWith "\\\\ " (List.map (fn row => String.concatWith " & " row) rows) ^ "\\end{array}")
      val conclToks = List.concat (List.map (fn l => List.map #1 (T.bracket (P.lexLine l))) [String.concatWith " " conclLines])
      val concl0 = T.judgement (conclToks, where_)
      val concl =
        if List.length conclLines >= 2 then
          let val (c, indent) = (case List.find (fn (n, _) => n = #number r) conclusionRows of SOME (_, x) => x | NONE => ("l", "\\qquad"))
              (* the break is after the arrow of the judgement, the last \ra of the text *)
              val key = "\\ra"
              fun lastKey (i, found) =
                if i + 3 > String.size concl0 then found
                else lastKey (i + 1, if String.substring (concl0, i, 3) = key andalso (i + 3 = String.size concl0 orelse not (Char.isAlpha (String.sub (concl0, i + 3)))) then SOME i else found)
          in case lastKey (0, NONE) of
               SOME i => "\\begin{array}{" ^ c ^ "}" ^ String.substring (concl0, 0, i + 3) ^ "\\\\ " ^ indent ^ String.extract (concl0, i + 3, NONE) ^ "\\end{array}"
             | NONE => concl0
          end
        else concl0
      (* the errata (Rossberg's list) as marked changes *)
      val (premTex, concl) =
        if not (!errataOn) then (premTex, concl)
        else if #number r = 182 then (replaceFirst (premTex, "\\langle\\B\\ts", "\\langle\\erratum{\\IB}{\\B}\\ts"), replaceFirst (concl, "\\B\\ts", "\\erratum{\\IB}{\\B}\\ts"))
        else if #number r >= 184 andalso #number r <= 186 then (premTex, replaceFirst (concl, "\\B'\\langle'\\rangle", "\\erratum{\\B'\\langle'\\rangle}{\\B'\\langle +\\ \\B''\\rangle}"))
        else (premTex, concl)
    in (labelOf r, premTex, concl) end

  fun ruleBlock (r : rule) =
    let
      val (label, prems, concl) = ruleTex r
      val rds = readingsOfRule (#number r)
      val _ = if #number r > 0 then line ("\\setcounter{equation}{" ^ Int.toString (#number r - 1) ^ "}")
              else line ("\\renewcommand{\\theequation}{" ^ esc (#label r) ^ "}")
      val _ = line ("% rule " ^ #label r ^ (if #name r = "" then "" else " \"" ^ #name r ^ "\""))
      val _ = (case rds of
                 [] => line ("\\semrule{" ^ label ^ "}{" ^ prems ^ "}{" ^ concl ^ "}")
               | rd :: _ => line ("\\semrulenoted{" ^ label ^ "}{" ^ prems ^ "}{" ^ concl ^ "}{Reading " ^ esc (#name rd) ^ "}{" ^ esc (#title rd) ^ "}"))
      val _ = if #comment r = "" then () else line ("\\runenote{" ^ esc (#comment r) ^ "}")
      val _ = List.app readingPara rds
      val _ = if !errataOn andalso (#number r = 87 orelse #number r = 89)
              then line "\\erratumnote{Rossberg's list, Section 5.7: the side conditions on free type variables in rules 87 and 89 do not have the effect that obviously was intended (the roadmap's reading 87.free states what the oracle does).}"
              else ()
    in () end

  (* a rule section: \rulesec{title}{judgement}, the rules of the judgement declared by `layer', then the book's comments *)
  fun ruleSection (j : jdecl, header : string, layer : string, prevTitle : string) =
    let
      val jtoks = (case lex header of Id "judgement" :: r => r | r => r)
      val jtoks = List.filter (fn Quote _ => false | _ => true) (takeWhile (fn t => t <> Id "under") jtoks)
      val box = T.judgement (jtoks, "judgement " ^ header)
      val title = if #title j = prevTitle then "" else esc (#title j)
      val rs = List.filter (fn r => #key (#concl r) = #key j andalso #inst r = 0 andalso layerOfRule r = layer) (!P.rules)
    in
      if List.null rs then ()
      else (line ("\\rulesec{" ^ title ^ "}{" ^ box ^ "}");
            List.app ruleBlock rs;
            if !bookProseOn then
              (case List.find (fn (k, _) => k = #key j) proseTable of
                 SOME (_, (file, from, to)) => (prosePulled := !prosePulled + 1;
                                                (* a conditional, not a macro argument: the book's comments use \verb *)
                                                line ("\\ifbookprose % the book's comments, " ^ file ^ ":" ^ Int.toString from ^ (if to = 0 then "" else "-" ^ Int.toString to));
                                                line (T.pullLines (liveText file, from, to));
                                                line "\\fi")
               | NONE => ())
            else ())
    end

  (* the rule sections of a file and a semantics: the judgement items paired with the loaded declarations, in order *)
  fun ruleSections (file : string, sem : string, layer : string) =
    let
      val jitems = List.map #1 (List.filter (fn (it, s) => #kw it = "judgement" andalso s = sem) (itemsOf file))
      val js = List.filter (fn j => #file j = file andalso #sem j = sem) (!P.judgs)
      val prev = ref ""
    in
      ListPair.app (fn (j, it) => (ruleSection (j, #header it, layer, !prev); prev := #title j)) (js, jitems)
    end

  (* ---------- the grammar figures ---------- *)
  type alt = tok list * string                        (* the symbols, the quoted name *)
  type prodGroup = string * alt list                  (* a phrase class and its alternatives *)
  fun grammarGroups (its : item list) : prodGroup list =
    let
      val groups : prodGroup list ref = ref []
      fun addAlts (cls, alts) = groups := List.map (fn (c, as') => if c = cls then (c, as' @ alts) else (c, as')) (!groups)
      fun has cls = List.exists (fn (c, _) => c = cls) (!groups)
      fun alts (toks : tok list) : alt list =
        let fun go ([], cur, acc, _) = List.rev (List.rev cur :: acc)
              | go (Sym "|" :: rest, cur, acc, 0) = go (rest, [], List.rev cur :: acc, 0)
              | go ((t as Sym "<opt") :: rest, cur, acc, d) = go (rest, t :: cur, acc, d + 1)
              | go ((t as Sym "<<opt") :: rest, cur, acc, d) = go (rest, t :: cur, acc, d + 1)
              | go ((t as Sym ">opt") :: rest, cur, acc, d) = go (rest, t :: cur, acc, Int.max (0, d - 1))
              | go ((t as Sym ">>opt") :: rest, cur, acc, d) = go (rest, t :: cur, acc, Int.max (0, d - 1))
              | go ((t as Sym "(") :: rest, cur, acc, d) = go (rest, t :: cur, acc, d + 1)
              | go ((t as Sym ")") :: rest, cur, acc, d) = go (rest, t :: cur, acc, Int.max (0, d - 1))
              | go (t :: rest, cur, acc, d) = go (rest, t :: cur, acc, d)
            fun split ts = let val q = List.find (fn Quote _ => true | _ => false) ts
                           in (List.filter (fn Quote _ => false | _ => true) ts, case q of SOME (Quote s) => s | _ => "") end
        in List.map split (go (toks, [], [], 0)) end
      val cur = ref ""
    in
      List.app (fn it => List.app (fn l =>
        case blex l of
          [] => ()
        | Id c :: Sym "::" :: Sym "=" :: rest => (cur := c; if has c then () else groups := !groups @ [(c, [])]; addAlts (c, alts rest))
        | Sym "|" :: rest => addAlts (!cur, alts rest)
        | _ => ()) (bodyLines it)) its;
      !groups
    end
  fun classMacro (c : string) = #1 (T.decorate (T.phraseKinds, c, "grammar"))
  fun altRow (first : bool, cls : string, (toks, name) : alt) =
    let (* a multi-line right-hand side (the fvalbind block of the full grammar) is a tabular of its lines *)
        fun splitNl ([], cur, acc) = List.rev (List.rev cur :: acc)
          | splitNl (Sym "@nl" :: r, cur, acc) = splitNl (r, [], List.rev cur :: acc)
          | splitNl (t :: r, cur, acc) = splitNl (r, t :: cur, acc)
        val ls = List.filter (fn l => not (List.null l)) (splitNl (toks, [], []))
        val rhs = (case ls of
                     [one] => T.phraseText (one, "grammar " ^ cls)
                   | _ => "\\begin{tabular}[t]{@{}l@{}}" ^ String.concatWith "\\\\ " (List.map (fn l => T.phraseText (l, "grammar " ^ cls)) ls) ^ "\\end{tabular}")
    in line ((if first then "\\production{" ^ classMacro cls ^ "}{" else "\\alt{") ^ rhs ^ "}{" ^ titleText name ^ "}") end
  val smallFigures = ref false      (* the appendix figures, whose rows are long, in \small *)
  fun grammarFigure (groups : prodGroup list, wanted : string list, caption : string, extra : string -> alt list, placement : string) =
    let val chosen = List.filter (fn (c, _) => List.exists (fn w => w = c) wanted) groups
    in
      line (if !smallFigures then "\\begin{specfigure}\\small" else "\\begin{specfigure}"); line "\\begin{grammarfig}";
      List.app (fn (i, (c, alts)) =>
        (if i > 0 then line "\\grammargap" else ();
         List.app (fn (k, a) => altRow (k = 0, c, a)) (ListPair.zip (List.tabulate (List.length alts, fn k => k), alts));
         List.app (fn a => altRow (List.null alts, c, a)) (extra c)))
        (ListPair.zip (List.tabulate (List.length chosen, fn i => i), chosen));
      line "\\end{grammarfig}"; line ("\\speccaption{" ^ caption ^ "}"); line "\\end{specfigure}"
    end
  (* the phrase classes and their descriptions (Figures 2 and 5): the judgement titles in lower case *)
  fun classFigure (groups : prodGroup list, file : string, caption : string, gapsAfter : string list) =
    let
      fun pclass c = (case List.find (fn e => #kind e = "pclassname" andalso String.map Char.toLower (#name e) = c) (!T.entries) of SOME e => #latex e | NONE => esc c)
      fun descr c = (case List.find (fn j => #cls j = c andalso #sem j = "static" andalso #file j = file) (!P.judgs) of
                       SOME j => SOME (String.map Char.toLower (#title j)) | NONE => NONE)
      val rows = List.mapPartial (fn (c, _) => case descr c of SOME d => SOME (c, pclass c, d) | NONE => NONE) groups
    in
      line "\\begin{specfigure}"; line "\\makeatletter{}"; line "\\tabskip\\@centering";
      line "\\halign to\\textwidth{#\\hfil\\tabskip1em&#\\hfil\\tabskip\\@centering\\cr";
      List.app (fn (c, p, d) => (line (p ^ " & " ^ esc d ^ "\\cr"); if List.exists (fn g => g = c) gapsAfter then line "\\noalign{\\vspace{2mm}}" else ())) rows;
      line "}"; line "\\makeatother"; line ("\\speccaption{" ^ caption ^ "}"); line "\\end{specfigure}"
    end

  (* ---------- the object figures ---------- *)
  fun objectRows (its : item list, where_ : string) : string list =
    let
      fun render toks = T.objRender (T.figureKinds, false, toks, where_)
      fun splitAlts (toks : tok list) : (tok list * string) list =
        let fun go ([], cur, acc, _) = List.rev (List.rev cur :: acc)
              | go (Sym "|" :: rest, cur, acc, 0) = go (rest, [], List.rev cur :: acc, 0)
              | go ((t as Sym "(") :: rest, cur, acc, d) = go (rest, t :: cur, acc, d + 1)
              | go ((t as Sym ")") :: rest, cur, acc, d) = go (rest, t :: cur, acc, Int.max (0, d - 1))
              | go (t :: rest, cur, acc, d) = go (rest, t :: cur, acc, d)
            fun split ts = (List.filter (fn Quote _ => false | _ => true) ts, case List.find (fn Quote _ => true | _ => false) ts of SOME (Quote s) => s | _ => "")
        in List.map split (go (toks, [], [], 0)) end
      fun isConstAlt (ts, _) = (case ts of [Id n] => String.isPrefix "#" n | [Sym _] => true | _ => false)
      fun constAlt (ts, _) = (case ts of [Sym "="] => "\\boxml{=}" | [Sym ":="] => "\\boxml{:=}" | _ => render ts)
      fun rowsOf (l : string) : string list =
        (case lex l of
           [] => []
         | [Id cls] => ["& & \\{" ^ render [Id cls] ^ "\\} &"]
         | Id cls :: Id m :: Sym "::" :: Sym "=" :: rest =>
             let val alts = splitAlts rest
             in if List.all isConstAlt alts then [render [Id m] ^ " & \\in & " ^ render [Id cls] ^ " = \\{" ^ String.concatWith "," (List.map constAlt alts) ^ "\\} &"]
                else List.map (fn (i, (ts, name)) =>
                                 (if i = 0 then render [Id m] ^ " & \\in & " ^ render [Id cls] ^ " ::= " else "& & \\mid\\ ") ^ render ts ^ " & \\mbox{" ^ titleText name ^ "}")
                              (ListPair.zip (List.tabulate (List.length alts, fn i => i), alts))
             end
         | Id cls :: Id m :: Sym "=" :: rest =>
             let val defn = (case rest of
                               [Id a, Sym ",", Id b] => render [Id a] ^ "\\times" ^ render [Id b]
                             | [Id a, Sym ",", Id b, Sym ",", Id c] => render [Id a] ^ "\\times" ^ render [Id b] ^ "\\times" ^ render [Id c]
                             | [Id a, Sym ",", Id b, Sym ",", Id c, Sym ",", Id d] => render [Id a] ^ "\\times" ^ render [Id b] ^ "\\times" ^ render [Id c] ^ "\\times" ^ render [Id d]
                             | _ => render rest)
                 val lhs = (case rest of
                              Id _ :: Sym "," :: _ => render [Id m] ^ "\\ {\\rm or}\\ (" ^ render rest ^ ")"
                            | _ => render [Id m])
                 fun classOfMeta (Id a) = (case T.find (["metavar"], P.baseName a) of SOME _ => (let val c = P.classOf a in if c = "" then NONE else SOME c end) | NONE => NONE)
                   | classOfMeta _ = NONE
                 (* a tuple of metavariables is the product of their classes (Env = SE, TE, VE) *)
                 val defn = (case rest of
                               Id _ :: Sym "," :: _ =>
                                 let val ms = List.filter (fn Id _ => true | _ => false) rest
                                     val cs = List.map classOfMeta ms
                                 in if List.all isSome cs then String.concatWith "\\times" (List.map (fn c => render [Id (valOf c)]) cs) else defn end
                             | _ => defn)
             in [lhs ^ " & \\in & " ^ render [Id cls] ^ " = " ^ defn ^ " &"] end
         | Id cls :: Sym "=" :: rest => ["& & " ^ render [Id cls] ^ " = " ^ render rest ^ " &"]
         | Id cls :: Id m :: Id "with" :: rest => [render [Id m] ^ " & \\in & " ^ render [Id cls] ^ " & \\mbox{with " ^ T.objRender (T.figureKinds, true, rest, where_) ^ "}"]
         | Id cls :: Id m :: rest => [render [Id m] ^ " & \\in & " ^ render [Id cls] ^ " & " ^ (if List.null rest then "" else "\\mbox{" ^ T.objRender (T.figureKinds, true, rest, where_) ^ "}")]
         | _ => [])
    in List.concat (List.map (fn it => List.concat (List.map rowsOf (bodyLines it))) its) end

  fun objectFigure (rows : string list, caption : string) =
    if List.null rows then ()
    else (line "\\begin{specfigure}"; line "\\begin{objectfig}{rcll}";
          List.app (fn r => line (r ^ "\\\\")) rows;
          line "\\end{objectfig}"; line ("\\speccaption{" ^ caption ^ "}"); line "\\end{specfigure}")

  (* the simple and the compound objects of a file's semantics: the book's split of Figures 9/10 and 12/13 *)
  val simpleClasses = ["TyVar", "TyName", "IdStatus", "Addr", "ExName", "BasVal", "SVal", "FAIL"]
  fun objectItems (file, sem) = List.map #1 (List.filter (fn (it, s) => #kw it = "objects" andalso s = sem) (itemsOf file))
  fun splitSimple (its : item list) : item list * item list =
    let fun isSimple l = (case lex l of Id c :: _ => List.exists (fn s => s = c) simpleClasses | _ => false)
        fun part (it : item) = ({kw = #kw it, header = #header it, file = #file it, body = List.filter isSimple (bodyLines it)},
                                {kw = #kw it, header = #header it, file = #file it, body = List.filter (fn l => not (isSimple l)) (bodyLines it)})
        val ps = List.map part its
    in (List.map #1 ps, List.map #2 ps) end

  (* ---------- the defines ---------- *)
  fun defineHead (it : item) : string =
    let val toks = List.filter (fn Id "builtin" => false | _ => true) (case lex (#header it) of Id "define" :: r => r | r => r)
    in T.objRender (T.defineKinds, true, toks, "define " ^ squash (#header it)) end
  fun defineBlock (it : item) =
    let
      val builtin = List.exists (fn Id "builtin" => true | _ => false) (lex (#header it))
      val body = bodyLines it
      (* a clause as inline mathematics in a ragged paragraph, so that a long one breaks at a relation or a comma *)
      fun math s = if s = "" then "" else "$" ^ s ^ "$"
      fun bodyLine l =
        (case lex l of
           Id w :: rest => if w = "where" orelse w = "and" then "\\hspace*{1.5em}{\\rm " ^ w ^ "}\\ " ^ math (T.objRender (T.defineKinds, true, rest, "define")) else "\\hspace*{3.5em}" ^ math (T.objRender (T.defineKinds, true, Id w :: rest, "define"))
         | toks => "\\hspace*{3.5em}" ^ math (T.objRender (T.defineKinds, true, toks, "define")))
    in
      line ("{\\raggedright\\noindent " ^ math (defineHead it) ^ (if builtin then "\\quad{\\small\\rm (builtin: defined in prose by the book, implemented by the engine)}" else "") ^
            String.concat (List.map (fn l => "\\\\ " ^ bodyLine l) body) ^ "\\par}\\medskip")
    end
  (* the defines of the dynamic semantics among a Core or Modules file's: by the objects their heads name *)
  fun isDynamicDefine (it : item) =
    let val h = squash (#header it)
        val first = (case words h of _ :: w :: _ => w | _ => "")
    in List.exists (fn p => String.isPrefix p first) ["val(", "APPLY", "Match", "Rec", "reduced", "VE +", "v/", "Inter", "VE |>"]
       orelse String.isSubstring " FAIL" h orelse String.isSubstring "/p" h orelse String.isSubstring "|>" h orelse String.isSubstring " IB" h
    end
  fun defineSection (its : item list, title : string) =
    if List.null its then ()
    else (line ("\\subsection{" ^ title ^ "}");
          line "The operations the rules use, as the specification declares them: each head with its result sort, then the clauses of its definition (`where', `and'); an operation marked builtin is defined in prose by the book and implemented by the engine.";
          List.app defineBlock its)

  (* ---------- restrictions and readings ---------- *)
  fun restrictionList (pre : string, title : string) =
    let val rs = List.filter (fn r => String.isPrefix pre (#name r)) (!P.restrictions)
    in if List.null rs then ()
       else (line ("\\subsection{" ^ title ^ "}"); line "\\begin{itemize}";
             List.app (fn r => line ("\\item \\textbf{" ^ esc (#name r) ^ "}\\ " ^ esc (#text r) ^ (if #warning r then " (a warning: the program is still compiled and run)" else ""))) rs;
             line "\\end{itemize}")
    end
  fun readingList (rds : reading list) = List.app readingPara rds

  (* ---------- the derived forms (Appendix A) ---------- *)
  type derivedItem = {cls : string, lhs : tok list list, rhs : tok list list, note : string, file : string}
  fun derivedItems (its : item list) : derivedItem list =
    List.map (fn it =>
      let val htoks = blex (#header it)
          val (cls, rest) = (case htoks of Id "derived" :: Id c :: Id "context" :: r => (c, r) | Id "derived" :: Id c :: r => (c, r) | _ => ("", htoks))
          val note = (case List.find (fn Quote _ => true | _ => false) rest of SOME (Quote s) => s | _ => "")
          val rest = List.filter (fn Quote _ => false | _ => true) rest
          fun splitArrow ts = let fun go ([], acc) = NONE | go (Sym "==>" :: r, acc) = SOME (List.rev acc, r) | go (t :: r, acc) = go (r, t :: acc) in go (ts, []) end
      in
        case splitArrow rest of
          SOME (l, r) => {cls = cls, lhs = [l], rhs = [r], note = note, file = #file it}
        | NONE =>
            let val body = List.map blex (bodyLines it)
                fun go ([], l, r, inRhs) = (List.rev l, List.rev r)
                  | go (ts :: more, l, r, inRhs) =
                      (case ts of
                         Sym "==>" :: rest => go (more, l, rest :: r, true)
                       | _ => (case splitArrow ts of
                                 SOME (a, b) => go (more, a :: l, b :: r, true)
                               | NONE => if inRhs then go (more, l, ts :: r, inRhs) else go (more, ts :: l, r, inRhs)))
                val (l, r) = go (body, if List.null rest then [] else [rest], [], false)
            in {cls = cls, lhs = l, rhs = r, note = note, file = #file it} end
      end) its
  fun cell (ls : tok list list, cls : string) : string =
    (case ls of
       [one] => T.phraseText (one, "derived " ^ cls)
     | _ => "\\begin{tabular}[t]{@{}l@{}}" ^ String.concatWith "\\\\ " (List.map (fn l => T.phraseText (l, "derived " ^ cls)) ls) ^ "\\end{tabular}")
  fun derivedFigure (ds : derivedItem list, groups : (string * string) list, caption : string) =
    let val chosen = List.filter (fn (c, _) => List.exists (fn d => #cls d = c) ds) groups
    in
      if List.null chosen then ()
      else (line "\\begin{specfigure}\\small"; line "\\begin{tabular}{|l|l|l}";
            line "\\multicolumn{1}{c}{Derived Form} & \\multicolumn{1}{c}{Equivalent Form} & \\multicolumn{1}{c}{}\\\\";
            List.app (fn (c, title) =>
              (line "\\multicolumn{3}{c}{}\\\\";
               line ("\\multicolumn{2}{l}{{\\bf " ^ title ^ "} " ^ classMacro c ^ "}\\\\");
               line "\\cline{1-2}";
               List.app (fn d => line (cell (#lhs d, c) ^ " & " ^ cell (#rhs d, c) ^ " & " ^ (if #note d = "" then "" else "(" ^ noteText (#note d) ^ ")") ^ "\\\\ \\cline{1-2}"))
                        (List.filter (fn d => #cls d = c) ds))) chosen;
            line "\\end{tabular}"; line ("\\speccaption{" ^ caption ^ "}"); line "\\end{specfigure}")
    end
  val derivedGroups : (string * string) list =
    [("atexp", "Atomic Expressions"), ("exp", "Expressions"), ("atpat", "Atomic Patterns"), ("patrow", "Pattern Rows"), ("ty", "Type Expressions"),
     ("fvalbind", "Function-value Bindings"), ("dec", "Declarations"), ("valbind", "Value Bindings"), ("datbind", "Datatype Bindings"), ("pat", "Patterns"),
     ("strbind", "Structure Bindings"), ("strexp", "Structure Expressions"), ("funbind", "Functor Bindings"), ("program", "Programs"),
     ("spec", "Specifications"), ("sigexp", "Signature Expressions")]
  fun groupsFor (classes : string list) = List.filter (fn (c, _) => List.exists (fn x => x = c) classes) derivedGroups

  (* ---------- the initial basis (Appendices C, D, E) ---------- *)
  type basisLine = {kind : string, name : string, value : tok list, fixity : string, text : string}
  fun basisLines (it : item) : basisLine list =
    List.mapPartial (fn l =>
      let val toks = lex l
          fun mk (k, n, v, f) = SOME {kind = k, name = n, value = v, fixity = f, text = squash l}
      in case toks of
           [] => NONE
         | Id "tyname" :: Id n :: Sym ":" :: Num k :: rest => mk ("tyname", n, [Num k], if List.exists (fn Id "equality" => true | _ => false) rest then "equality" else "")
         | Id "APPLY" :: _ => mk ("APPLY", "", toks, "")
         | Id "class" :: n :: rel :: rest => mk ("class", P.tokText n, rel :: rest, "")
         | Id "default" :: rest => mk ("default", "", rest, "")
         | Id env :: n :: Sym "|->" :: rest =>
             let fun split ([], acc) = (List.rev acc, "")
                   | split (Id "infix" :: Num k :: _, acc) = (List.rev acc, "infix " ^ Int.toString k)
                   | split (Id "infixr" :: Num k :: _, acc) = (List.rev acc, "infixr " ^ Int.toString k)
                   | split (t :: r, acc) = split (r, t :: acc)
                 val (v, f) = split (rest, [])
             in mk (env, P.tokText n, v, f) end
         | n :: Sym "=" :: rest => mk ("=", P.tokText n, rest, "")
         | _ => NONE
      end) (bodyLines it)
  fun basisTex (toks, where_) = T.basisToks (toks, where_)
  (* a pair ( A , B ) split at its top-level comma *)
  fun splitPair (toks : tok list) : (tok list * tok list) option =
    (case toks of
       Sym "(" :: _ =>
         let val inner = List.take (List.tl toks, List.length toks - 2) handle Subscript => []
             fun go ([], cur, d) = NONE
               | go (Sym "," :: r, cur, 0) = SOME (List.rev cur, r)
               | go (t :: r, cur, d) = go (r, t :: cur, case t of Sym "(" => d + 1 | Sym "{" => d + 1 | Sym ")" => d - 1 | Sym "}" => d - 1 | _ => d)
         in if List.last toks = Sym ")" then go (inner, [], 0) else NONE end
     | _ => NONE)
  fun teFigure (ls : basisLine list, caption : string, static : bool) =
    let val es = List.filter (fn l => #kind l = "TE0") ls
    in if List.null es then ()
       else (line "\\begin{specfigure}"; line "\\begin{center}"; line "\\begin{tabular}{|rll|}"; line "\\hline";
             if static then line "$\\tycon$ & $\\mapsto\\ (\\ \\typefcn$, & $\\{\\vid_1\\mapsto(\\tych_1,\\is_1),\\ldots,\\vid_n\\mapsto(\\tych_n,\\is_n)\\}\\ )\\quad (n\\geq0)$\\\\"
             else line "$\\tycon$ & $\\mapsto$ & $\\{\\vid_1\\mapsto(\\V_1,\\is_1),\\ldots,\\vid_n\\mapsto(\\V_n,\\is_n)\\}\\quad (n\\geq0)$\\\\";
             line "\\hline";
             List.app (fn e =>
               (case (static, splitPair (#value e)) of
                  (true, SOME (a, b)) => line (T.basisName (#name e) ^ " & $\\mapsto\\ (\\ " ^ basisTex (a, "basis") ^ "$, & $" ^ basisTex (b, "basis") ^ "\\ )$\\\\")
                | _ => line (T.basisName (#name e) ^ " & $\\mapsto$ & $" ^ basisTex (#value e, "basis") ^ "$\\\\"))) es;
             line "\\hline"; line "\\end{tabular}"; line "\\end{center}"; line ("\\speccaption{" ^ caption ^ "}"); line "\\end{specfigure}")
    end
  (* NONFIX and INFIX columns (Figures 25 and 27) *)
  fun veFigure (ls : basisLine list, caption : string, head : string, valueOf : basisLine -> string) =
    let
      val es = List.filter (fn l => #kind l = "VE0") ls
      val nonfixes = List.filter (fn e => #fixity e = "") es
      val infixes = List.filter (fn e => #fixity e <> "") es
      fun row e = T.basisName (#name e) ^ " & $\\mapsto\\ " ^ valueOf e ^ "$"
      val left = List.map row nonfixes
      val precs = List.foldl (fn (e, acc) => if List.exists (fn f => f = #fixity e) acc then acc else acc @ [#fixity e]) [] infixes
      fun precRow f = (case words f of
                         ["infixr", k] => "\\multicolumn{2}{l|}{Precedence " ^ k ^ ", right associative :}"
                       | [_, k] => "\\multicolumn{2}{l|}{Precedence " ^ k ^ ", left associative :}"
                       | _ => "")
      val right = List.concat (List.map (fn f => precRow f :: List.map row (List.filter (fn e => #fixity e = f) infixes)) precs)
      val n = Int.max (List.length left, List.length right)
      fun pad (l, k) = if List.length l >= k then l else l @ List.tabulate (k - List.length l, fn _ => "&")
    in
      if List.null es then ()
      else (line "\\begin{specfigure}"; line "\\begin{center}"; line "\\begin{tabular}{|rl|rl|}";
            line "\\multicolumn{2}{c}{NONFIX}&     \\multicolumn{2}{c}{INFIX}\\\\"; line "\\hline";
            line (head ^ " & " ^ head ^ "\\\\"); line "\\hline";
            ListPair.app (fn (a, b) => line (a ^ " & " ^ b ^ "\\\\")) (pad (left, n), pad (right, n));
            line "\\hline"; line "\\end{tabular}"; line "\\end{center}"; line ("\\speccaption{" ^ caption ^ "}"); line "\\end{specfigure}")
    end
  fun displayLines (ls : basisLine list) =
    List.app (fn e =>
      case #kind e of
        "=" => line ("\\[" ^ T.basisName (#name e) ^ " = " ^ basisTex (#value e, "basis") ^ "\\]")
      | "APPLY" => line ("\\[" ^ basisTex (#value e, "basis") ^ "\\]")
      | _ => ()) ls
  fun tynameTable (ls : basisLine list) =
    let val ts = List.filter (fn l => #kind l = "tyname") ls
    in if List.null ts then ()
       else (line "\\begin{center}\\begin{tabular}{lll}"; line "type name & arity & equality\\\\ \\hline";
             List.app (fn t => line (T.basisName (#name t) ^ " & " ^ basisTex (#value t, "basis") ^ " & " ^ (if #fixity t = "equality" then "admits equality" else "no") ^ "\\\\")) ts;
             line "\\end{tabular}\\end{center}")
    end

  (* ---------- the layers: the composer's table ---------- *)
  fun composerTable (ls : P.layer list) =
    let val rows = List.concat (List.map (fn l => List.map (fn (kind, old, new) => (#name l, kind, old, new)) (!(#log l))) ls)
    in if List.null rows then ()
       else (line "\\begin{center}\\small\\begin{tabular}{|l|l|p{0.33\\textwidth}|p{0.33\\textwidth}|}"; line "\\hline";
             line "Layer & Replaces & Reading or rule & With\\\\ \\hline";
             List.app (fn (l, k, old, new) => line (esc l ^ " & " ^ esc k ^ " & " ^ esc old ^ " & " ^ esc new ^ "\\\\")) rows;
             line "\\hline\\end{tabular}\\end{center}")
    end
  fun layerAddsRules (l : P.layer) = List.exists (fn (kind, what, _) => kind = "adds" andalso (String.isPrefix "rule " what orelse String.isPrefix "production " what orelse String.isPrefix "objects " what)) (!(#log l))

  (* a layer's chapter: its syntax, grammar, objects, defines, rules, derived forms, basis entries and readings *)
  fun layerChapter (l : P.layer) =
    let
      val files = !(#files l)
      val its = List.concat (List.map itemsOf files)
      fun kind k = List.map #1 (ofKind (its, k))
      val reserved = List.concat (List.map (fn it => List.concat (List.map (fn ln => case lex ln of Id "reserved" :: r => List.map P.tokText r | _ => []) (bodyLines it))) (kind "syntax"))
      val groups = grammarGroups (kind "grammar")
      val objStatic = List.map #1 (List.filter (fn (it, s) => #kw it = "objects" andalso s = "static") its)
      val objDynamic = List.map #1 (List.filter (fn (it, s) => #kw it = "objects" andalso s = "dynamic") its)
      val rs = List.filter (fn r => #inst r = 0 andalso layerOfRule r = #name l) (!P.rules)
      val keys = List.foldl (fn (r, acc) => if List.exists (fn k => k = #key (#concl r)) acc then acc else acc @ [#key (#concl r)]) [] rs
      val ds = derivedItems (kind "derived")
      val bs = List.concat (List.map basisLines (kind "basis"))
      val rds = List.filter (fn rd => #layer rd = #name l) (!P.readings)
    in
      line ("\\subsection{The layer " ^ esc (#name l) ^ "}");
      line ("The layer " ^ esc (#name l) ^ " (" ^ esc (String.concatWith ", " files) ^ ") extends " ^ esc (#base l) ^ ": what follows is what it adds, numbered by its own labels; nothing of the files before it is edited.");
      if List.null reserved then () else line ("\\paragraph{Reserved words.} " ^ String.concatWith "\\quad " (List.map T.ml reserved));
      if List.null groups then () else grammarFigure (groups, List.map #1 groups, "Grammar: the productions of " ^ esc (#name l), fn _ => [], "h");
      objectFigure (objectRows (objStatic, "objects of " ^ #name l), "Semantic objects (static) of " ^ esc (#name l));
      objectFigure (objectRows (objDynamic, "objects of " ^ #name l), "Semantic objects (dynamic) of " ^ esc (#name l));
      defineSection (kind "define", "Operations");
      line "\\renewcommand{\\theequation}{\\arabic{equation}}";
      List.app (fn key =>
        (case List.find (fn j => #key j = key) (!P.judgs) of
           SOME j =>
             let val jit = List.find (fn (it, s) => #kw it = "judgement" andalso s = #sem j andalso #file it = #file j andalso
                                                      (case lex (#header it) of toks => List.exists (fn t => t = Id (#cls j)) toks)) (List.concat (List.map itemsOf (!P.files)))
                 val header = (case jit of SOME (it, _) => #header it | NONE => "")
             in if header = "" then () else ruleSection (j, header, #name l, "") end
         | NONE => ())) keys;
      line "\\renewcommand{\\theequation}{\\arabic{equation}}";
      derivedFigure (ds, groupsFor (List.map #cls ds), "Derived forms of " ^ esc (#name l));
      if List.null bs then () else (line "\\paragraph{The initial basis.}"; tynameTable bs; teFigure (List.filter (fn b => #text b <> "") bs, "The type environment entries of " ^ esc (#name l), true); displayLines bs);
      if List.null rds then () else (line "\\paragraph{Readings.}"; readingList rds);
      line "\\paragraph{What the layer adds and replaces.}"; composerTable [l]
    end

  (* ---------- the document ---------- *)
  fun readDoc (docDir : string, name : string) : string =
    P.readFile (docDir ^ name) handle IO.Io _ => fail ("latex: cannot read " ^ docDir ^ name ^ " (the backend's files are under spec/doc)")

  fun export (opts : options) : string =
    let
      val _ = buf := []
      val _ = T.load (#names opts)
      val _ = items := List.concat (List.map (fn f => P.sections (f, P.readFile f)) (!P.files))
      val _ = bookProseOn := #bookProse opts
      val _ = errataOn := #errata opts
      val _ = bookDir := #bookSources opts
      val _ = prosePulled := 0
      val _ = liveCache := []
      val _ = if #bookProse opts andalso #bookSources opts = "" then fail "latex: --book-prose needs the book's sources: --book-sources DIR or RUNESPEC_BOOK_SOURCES" else ()
      val _ = if #bookProse opts andalso String.isSubstring "spec/generated" (#out opts) then fail "latex: --book-prose writes the book's text, which is not committed: choose another --out than spec/generated" else ()
      val preamble = readDoc (#docDir opts, "preamble.tex")
      val own = readDoc (#docDir opts, "own.tex")
      val core = fileOfPart "Core"
      val modules = fileOfPart "Modules"
      val programs = fileOfPart "Programs"
      val base = baseLayer ()
      val extLayers = List.filter (fn l => #base l <> "" andalso layerAddsRules l) (!P.layers)
      val devLayers = List.filter (fn l => #base l <> "" andalso not (layerAddsRules l)) (!P.layers)
      val ruleCount = ref 0
      fun countRules () = ruleCount := List.length (List.filter (fn r => #inst r = 0) (!P.rules))
      (* ---- front matter ---- *)
      val _ = lines ["% spec.tex -- generated by runespec --latex from " ^ String.concatWith " " (!P.files) ^ "; do not edit.",
                     "% The formal content is that of The Definition of Standard ML (Revised), Milner, Tofte, Harper and MacQueen,",
                     "% MIT Press 1997, whose LaTeX sources (CC BY-NC-SA 3.0) are read by path and never copied: mac.tex is",
                     "% \\input from \\BookSources (the --book-sources option, the environment variable RUNESPEC_BOOK_SOURCES,",
                     "% or TEXINPUTS).  The commentary marked Rune's is Rune's own.",
                     if #bookProse opts then "% BOOK PROSE INCLUDED (--book-prose): this file reproduces the book's comment paragraphs and is a derived work under the book's licence; it is not to be committed." else "% Without --book-prose: no text of the book's prose is in this file."]
      val _ = if #bookSources opts <> "" andalso not (#bookProse opts) then lines ["\\ifdefined\\BookSources\\else\\def\\BookSources{" ^ #bookSources opts ^ "}\\fi"]
              else if #bookSources opts <> "" then lines ["\\ifdefined\\BookSources\\else\\def\\BookSources{" ^ #bookSources opts ^ "}\\fi"] else ()
      val _ = emit (replaceFirst (preamble, "\\input{own}", "% own.tex, inlined:\n" ^ own))
      val _ = if #bookProse opts then line "\\bookprosetrue   % --book-prose: the book's comment paragraphs are printed (\\bookprosefalse hides them)" else ()
      val _ = lines ["\\setcounter{tocdepth}{1}", "\\title{The Definition of Standard ML (Revised)\\\\[6pt]\\large as runespec specifies it}", "\\author{}", "\\date{}",
                     "\\begin{document}", "\\maketitle", "\\thispagestyle{empty}", "\\vfill", "\\noindent\\small",
                     "The formal content of this document -- the grammar, the semantic objects, the inference rules with their numbering, the tables of the appendices -- is that of \\emph{The Definition of Standard ML (Revised)} by Robin Milner, Mads Tofte, Robert Harper and David MacQueen (The MIT Press, 1997), as the runespec specification files write it (" ^ esc (String.concatWith ", " (!P.files)) ^ "). It is typeset over the book's own macro file, which stays in the book's sources under their licence (Creative Commons Attribution-NonCommercial-ShareAlike 3.0) and is read by path.",
                     "",
                     "The commentary -- the notes after the rules, the readings beside them, the lists of restrictions as the specification states them, and the chapters' framing text -- is Rune's own and not the book's. " ^
                     (if #bookProse opts then "This copy also reproduces the book's comment paragraphs after each rule section (the switch \\texttt{--book-prose}); it is a derived work under the book's licence."
                      else "No prose of the book is reproduced here (the switch \\texttt{--book-prose} is off)."),
                     "\\normalsize", "\\clearpage", "\\tableofcontents", "\\clearpage"]
      (* ---- 1 ---- *)
      val _ = lines ["\\section{Introduction}",
                     "This document is the specification of Standard ML as the files of \\texttt{spec/} write it, in the shape of the book: Chapters 2 and 3 are the syntax of the Core and of Modules (the \\texttt{syntax} and \\texttt{grammar} sections), Chapters 4 to 7 the static and dynamic semantics (the \\texttt{objects}, \\texttt{define}, \\texttt{judgement} and \\texttt{rule} sections, under the two semantics), Chapter 8 the programs, and Appendices A to E the derived forms, the full grammar, the initial bases and overloading (the \\texttt{derived}, \\texttt{fixity} and \\texttt{basis} sections). A rule is printed as the specification writes it, with the book's number; what the book leaves open is a \\emph{reading}, printed as a note hung off the rule's number and in full after it, never inside the rule; a rule's own note is Rune's. The \\texttt{execution} sections (modes and premise kinds) are never typeset."]
      (* ---- 2 Syntax of the Core ---- *)
      fun syntaxChapter (file : string, title : string, figureCaption : string) =
        let
          val its = itemsOf file
          val syn = List.map #1 (ofKind (its, "syntax"))
          val reserved = List.concat (List.map (fn it => List.concat (List.map (fn l => case lex l of Id "reserved" :: r => List.map P.tokText r | _ => []) (bodyLines it))) syn)
          val classes = List.concat (List.map (fn it => List.mapPartial (fn l => case lex l of Id "class" :: Id m :: Sym ":" :: Id c :: rest => SOME (m, c, rest) | _ => NONE) (bodyLines it)) syn)
          val sconLine = List.concat (List.map (fn it => List.mapPartial (fn l => case lex l of Id "scon" :: Sym "::" :: Sym "=" :: rest => SOME rest | _ => NONE) (bodyLines it)) syn)
        in
          line ("\\section{" ^ title ^ "}");
          line "\\subsection{Reserved Words}";
          line "The reserved words of the specification's \\texttt{syntax} section; none may be used as an identifier.";
          line ("\\begin{center}" ^ String.concatWith "\\quad " (List.map T.ml reserved) ^ "\\end{center}");
          if List.null sconLine then ()
          else (line "\\subsection{Special constants}";
                line ("\\[\\scon ::= " ^ String.concatWith "\\mid " (List.map (fn Id w => "\\mbox{\\rm " ^ w ^ "}" | t => esc (P.tokText t)) (List.filter (fn Sym "|" => false | _ => true) (List.hd sconLine))) ^ "\\]");
                readingList (readingsWithPrefix "int.") ; readingList (readingsWithPrefix "E.scon"));
          line "\\subsection{Identifiers}";
          line "\\begin{specfigure}\\begin{center}\\begin{tabular}{lll}";
          List.app (fn (m, c, rest) =>
            let val long = List.exists (fn (m', _, _) => m' = "long" ^ m) classes
                val remark = if long then "long" else ""
                val remark = (case rest of Id "subset" :: Id c' :: _ => "$\\subseteq$ " ^ #1 (T.decorate (T.figureKinds, c', "syntax")) | _ => remark)
            in if String.isPrefix "long" m then () else line ("$" ^ #1 (T.decorate (T.phraseKinds, m, "syntax")) ^ "$ & " ^ #1 (T.decorate (T.figureKinds, c, "syntax")) ^ " & " ^ remark ^ "\\\\") end) classes;
          line ("\\end{tabular}\\end{center}\\speccaption{" ^ figureCaption ^ "}\\end{specfigure}");
          line "A class marked long has the long form $\\strid_1.\\cdots.\\strid_k.x$ ($k\\geq 1$) as well."
        end
      val _ = (case core of
                 SOME f =>
                   let val groups = grammarGroups (List.map #1 (ofKind (itemsOf f, "grammar")))
                   in
                     syntaxChapter (f, "Syntax of the Core", "Identifiers");
                     line "\\subsection{Infixed operators}";
                     line "The initial infix status (Appendix C), as the \\texttt{fixity} section gives it; a directive's scope is the ensuing text, not beyond an enclosing \\texttt{let} or \\texttt{local}, and the default precedence is 0.";
                     line ("\\begin{center}" ^ String.concatWith "\\quad " (List.map (fn l => T.ml (squash l)) (!P.fixityLines)) ^ "\\end{center}");
                     line "\\subsection{Derived Forms}";
                     line "The derived forms are in Appendix~A; every phrase of a derived form is replaced by its equivalent form before the rules apply.";
                     line "\\subsection{Grammar}";
                     line "The phrase classes of the Core and their grammar, as the \\texttt{grammar} section writes them: the options $\\langle\\ \\rangle$ are the book's, and the right column names each production as the rules name it. A sequence $x$seq is a single $x$, the empty sequence, or $(x_1, \\ldots, x_n)$ with $n\\geq 1$ (the convention of Section 2.8), which the specification writes as productions of \\tyseq\\ and \\tyvarseq.";
                     classFigure (groups, f, "Core Phrase Classes", ["mrule", "exbind", "pat"]);
                     grammarFigure (groups, ["atpat", "patrow", "pat", "ty", "tyrow"], "Grammar: Patterns and Type expressions", fn _ => [], "h");
                     grammarFigure (groups, ["atexp", "exprow", "exp", "match", "mrule", "dec", "valbind", "typbind", "datbind", "conbind", "exbind"], "Grammar: Expressions, Matches, Declarations and Bindings", fn _ => [], "t");
                     restrictionList ("2.9.", "Syntactic Restrictions")
                   end
               | NONE => ())
      (* ---- 3 Syntax of Modules ---- *)
      val _ = (case modules of
                 SOME f =>
                   let val groups = grammarGroups (List.map #1 (ofKind (itemsOf f, "grammar")))
                   in
                     syntaxChapter (f, "Syntax of Modules", "Identifiers of Modules");
                     line "\\subsection{Grammar for Modules}";
                     classFigure (groups, f, "Modules Phrase Classes", ["strbind", "strdesc"]);
                     grammarFigure (groups, ["strexp", "strdec", "strbind", "sigexp", "sigdec", "sigbind"], "Grammar: Structure and Signature Expressions", fn _ => [], "h");
                     grammarFigure (groups, ["spec", "valdesc", "typdesc", "datdesc", "condesc", "exdesc", "strdesc"], "Grammar: Specifications", fn _ => [], "t");
                     grammarFigure (groups, ["fundec", "funbind", "topdec"], "Grammar: Functors and Top-level Declarations", fn _ => [], "h");
                     (case List.find (fn r => #name r = "3.4.topdec") (!P.restrictions) of SOME r => line ("\\noindent{\\em Restriction:} " ^ esc (#text r)) | NONE => ());
                     restrictionList ("3.5.", "Syntactic Restrictions")
                   end
               | NONE => ())
      (* ---- 4 Static Semantics for the Core ---- *)
      fun semanticsChapter (file : string, sem : string, title : string, simpleCaption : string, compoundCaption : string, defineTitle : string, defineFilter : item -> bool, rulesTitle : string, extra : unit -> unit) =
        let
          val (simple, compound) = splitSimple (objectItems (file, sem))
        in
          line ("\\section{" ^ title ^ "}");
          if List.null (List.concat (List.map bodyLines simple)) then ()
          else (line "\\subsection{Simple Objects}"; objectFigure (objectRows (simple, "objects " ^ sem), simpleCaption));
          line "\\subsection{Compound Objects}"; objectFigure (objectRows (compound, "objects " ^ sem), compoundCaption);
          defineSection (List.filter defineFilter (List.map #1 (ofKind (itemsOf file, "define"))), defineTitle);
          extra ();
          line ("\\subsection{" ^ rulesTitle ^ "}");
          ruleSections (file, sem, base)
        end
      val _ = (case core of
                 SOME f => (semanticsChapter (f, "static", "Static Semantics for the Core", "Simple Semantic Objects", "Compound Semantic Objects", "Operations on the static objects (Sections 4.2--4.9)",
                                              fn it => not (isDynamicDefine it), "Inference Rules",
                                              fn () => (line "\\subsection{Readings of Sections 4.4--4.9}"; readingList (readingsWithPrefix "4.4."); readingList (readingsWithPrefix "4.7.")));
                            restrictionList ("4.11.", "Further Restrictions");
                            readingList (readingsWithPrefix "4.11."))
               | NONE => ())
      (* ---- 5 Static Semantics for Modules ---- *)
      val _ = (case modules of
                 SOME f => semanticsChapter (f, "static", "Static Semantics for Modules", "", "Further Compound Semantic Objects", "Operations on the Modules objects (Sections 5.1--5.6)",
                                             fn it => not (isDynamicDefine it), "Inference Rules",
                                             fn () => readingList (readingsWithPrefix "5."))
               | NONE => ())
      (* ---- 6 Dynamic Semantics for the Core ---- *)
      val _ = (case core of
                 SOME f => semanticsChapter (f, "dynamic", "Dynamic Semantics for the Core", "Simple Semantic Objects", "Compound Semantic Objects", "Operations on the dynamic objects (Sections 6.3--6.6)",
                                             isDynamicDefine, "Inference Rules",
                                             fn () => (line "\\subsection{The conventions of Section 6.7}";
                                                       line "The rules are written without the state and the packets, as the book writes them; the two conventions the specification declares restore them: the state convention threads the state $\\s$ left to right through the premises of a rule written without it, and the exception convention adds, for each premise whose result is not a packet, a rule whose conclusion is that premise's packet with its state. The conventions as declared:";
                                                       line "\\begin{itemize}";
                                                       List.app (fn c => line ("\\item " ^ T.ml (squash c))) (!P.conventions);
                                                       line "\\end{itemize}"))
               | NONE => ())
      (* ---- 7 Dynamic Semantics for Modules ---- *)
      val _ = (case modules of
                 SOME f => semanticsChapter (f, "dynamic", "Dynamic Semantics for Modules", "", "Compound Semantic Objects", "Operations on the dynamic Modules objects (Section 7.2)",
                                             isDynamicDefine, "Inference Rules", fn () => ())
               | NONE => ())
      (* ---- 8 Programs ---- *)
      val _ = (case programs of
                 SOME f =>
                   let val its = itemsOf f
                       val groups = grammarGroups (List.map #1 (ofKind (its, "grammar")))
                   in
                     line "\\section{Programs}";
                     line "The phrase class Program of programs is defined as follows";
                     List.app (fn (c, alts) => line ("\\[" ^ classMacro c ^ " ::= " ^ String.concatWith "\\ \\mid\\ " (List.map (fn (ts, _) => "\\mbox{" ^ T.phraseText (ts, "grammar program") ^ "}") alts) ^ "\\]")) groups;
                     line "The basis of a program is the pair of a static basis (Chapter 5) and a dynamic basis (Chapter 7), as the \\texttt{objects} section of the Programs file renames them:";
                     objectFigure (objectRows (List.map #1 (ofKind (its, "objects")), "objects programs"), "The basis of programs");
                     defineSection (List.map #1 (ofKind (its, "define")), "Operations on the basis of programs");
                     line "A sentence $\\s,\\B\\ts\\program\\ra\\B',\\s'$ reads: starting in the basis $\\B$ with the state $\\s$ the execution of $\\program$ results in the basis $\\B'$ and the state $\\s'$; $\\tsstat$ is elaboration (Chapter 5), $\\tsdyn$ evaluation (Chapter 7), and $\\ldots\\tsstat\\topdec\\not\\ra$ the non-elaboration of a top-level declaration. Executing a program never results in an exception, and the exception convention does not apply to these rules.";
                     ruleSections (f, "programs", base);
                     line "\\subsection*{Readings of Chapter 8}";
                     readingList (readingsWithPrefix "8.")
                   end
               | NONE => ())
      (* ---- Extensions ---- *)
      val _ = if List.null extLayers then ()
              else (line "\\section{Extensions}";
                    line "The layers loaded over the book's files that add grammar, objects and rules, each in a section of its own, in the order they were loaded (the composer reports what each adds; a layer may replace a reading but never edits a rule of an earlier layer).";
                    List.app layerChapter extLayers)
      (* ---- Appendices ---- *)
      val _ = line "\\appendix"
      val baseFiles = List.filter (fn f => layerOfFile f = base) (!P.files)
      val baseItems = List.concat (List.map itemsOf baseFiles)
      val ds = derivedItems (List.map #1 (ofKind (baseItems, "derived")))
      val _ = (line "\\section{Appendix: Derived Forms}";
               line "Each row is a \\texttt{derived} line of the specification: the derived form on the left, the equivalent form on the right, the side condition beside them. A phrase of the left column is replaced by the right one before the rules apply, repeatedly, until the phrase is in the bare language; the multi-line forms break where the specification breaks them.";
               derivedFigure (ds, groupsFor ["atexp", "exp"], "Derived forms of Expressions");
               derivedFigure (ds, groupsFor ["atpat", "patrow", "ty"], "Derived forms of Patterns and Type Expressions");
               derivedFigure (ds, groupsFor ["fvalbind", "dec"], "Derived forms of Function-value Bindings and Declarations");
               derivedFigure (ds, groupsFor ["strbind", "strexp", "funbind", "program"], "Derived forms of Functors, Structure Bindings and Programs");
               derivedFigure (ds, groupsFor ["spec", "sigexp"], "Derived forms of Specifications and Signature Expressions"))
      (* the full grammar: the bare productions with the derived forms as further alternatives; appexp and infexp are the book's own classes *)
      val _ = (case core of
                 SOME f =>
                   let
                     val groups = grammarGroups (List.map #1 (ofKind (itemsOf f, "grammar")))
                     fun derivedAlts c = List.map (fn d => (List.concat (#lhs d), if #note d = "" then "derived form" else #note d)) (List.filter (fn d => #cls d = c andalso List.length (#lhs d) = 1) ds)
                     val fullExp = List.map (fn (c, alts) => if c = "exp" then (c, ([Id "infexp"], "") :: List.drop (alts, 3)) else (c, alts)) groups
                     val appInf = [("appexp", [([Id "atexp"], ""), ([Id "appexp", Id "atexp"], "application")]),
                                   ("infexp", [([Id "appexp"], ""), ([Id "infexp1", Id "vid", Id "infexp2"], "infixed application")])]
                     val fullExp = List.concat (List.map (fn (c, alts) => if c = "exp" then appInf @ [(c, alts)] else [(c, alts)]) fullExp)
                     val fvalbind = List.map (fn d => ("fvalbind", [(List.concat (List.map (fn l => l @ [Sym "@nl"]) (#lhs d)), "see Appendix A")])) (List.filter (fn d => #cls d = "fvalbind") ds)
                     val fullDec = List.concat (List.map (fn (c, alts) => if c = "valbind" then [(c, alts)] @ fvalbind else [(c, alts)]) fullExp)
                     val parsing = List.filter (fn it => #kw it = "parsing") (!items)
                   in
                     smallFigures := true;
                     line "\\section{Appendix: Full Grammar}";
                     line "The full grammar is the bare grammar of Chapters 2 and 3 with the derived forms of Appendix~A as further alternatives (the right column says so), and with the two classes the book adds for the precedence of application and infixing, \\appexpc\\ and \\infexpc. The precedence of the derived forms is the book's: \\texttt{andalso} binds tighter than \\texttt{orelse}, both tighter than \\texttt{if}, \\texttt{while}, \\texttt{case}, \\texttt{fn}, \\texttt{raise} and \\texttt{handle}; a type constraint binds tighter than any of them; infixed application binds tighter than a constraint; and \\texttt{*} in a type expression binds tighter than \\texttt{->}. A \\texttt{parsing} section of the specification, where one is loaded, follows the figures.";
                     grammarFigure (fullDec, ["atexp", "exprow", "appexp", "infexp", "exp", "match", "mrule"], "Grammar: Expressions and Matches", derivedAlts, "h");
                     grammarFigure (fullDec, ["dec", "valbind", "fvalbind", "typbind", "datbind", "conbind", "exbind"], "Grammar: Declarations and Bindings", derivedAlts, "h");
                     grammarFigure (fullDec, ["atpat", "patrow", "pat"], "Grammar: Patterns", derivedAlts, "h");
                     grammarFigure (fullDec, ["ty", "tyrow"], "Grammar: Type expressions", derivedAlts, "h");
                     (case modules of
                        SOME m =>
                          let val mg = grammarGroups (List.map #1 (ofKind (itemsOf m, "grammar")))
                          in grammarFigure (mg, ["strexp", "strdec", "strbind", "sigexp", "sigdec", "sigbind"], "Grammar: Structure and Signature Expressions (full)", derivedAlts, "h");
                             grammarFigure (mg, ["spec", "valdesc", "typdesc", "datdesc", "condesc", "exdesc", "strdesc"], "Grammar: Specifications (full)", derivedAlts, "h");
                             grammarFigure (mg, ["fundec", "funbind", "topdec"], "Grammar: Functors and Top-level Declarations (full)", derivedAlts, "h")
                          end
                      | NONE => ());
                     if List.null parsing then ()
                     else (line "\\subsection*{The parsing section}"; line "\\begin{verbatim}";
                           List.app (fn it => List.app (fn l => line (squash l)) (#header it :: bodyLines it)) parsing; line "\\end{verbatim}");
                     smallFigures := false
                   end
               | NONE => ())
      (* Appendix C: the initial static basis *)
      val basisItems = List.filter (fn it => #kw it = "basis") (List.map #1 baseItems)
      fun basisOf (sem : string) = List.filter (fn it => (case words (#header it) of _ :: s :: _ => s = sem | _ => false)) basisItems
      val _ = (case basisOf "static" of
                 [] => ()
               | first :: more =>
                   let val ls = basisLines first
                   in
                     line "\\section{Appendix: The Initial Static Basis}";
                     line "The components of the initial basis are indicated by the subscript 0. The initial static basis is $\\B_0 = \\T_0,\\F_0,\\G_0,\\E_0$, where";
                     displayLines (List.filter (fn l => #kind l = "=") ls);
                     line "The members of $\\T_0$ are type names, not type constructors; type-constructor identifiers stand also for the type names bound to them in $\\TE_0$. Their arities and equality attributes:";
                     tynameTable ls;
                     line "$\\E_0 = (\\SE_0,\\TE_0,\\VE_0)$, where $\\TE_0$ and $\\VE_0$ are shown in the figures; in type schemes $\\ty_1\\ast\\ty_2$ stands for $\\{\\mbox{\\tt 1}\\mapsto\\ty_1,\\mbox{\\tt 2}\\mapsto\\ty_2\\}$.";
                     teFigure (ls, "Static $\\TE_0$", true);
                     veFigure (ls, "Static $\\VE_0$", "$\\vid$ & $\\mapsto\\ (\\tych,\\is)$", fn e => basisTex (#value e, "basis"));
                     List.app (fn it =>
                       let val ls' = basisLines it
                       in line "\\subsection*{Further entries of the static basis}";
                          line "The entries the specification adds beyond the book's $\\B_0$ (the part of the Basis Library the prelude assumes):";
                          tynameTable ls'; teFigure (ls', "Static $\\TE_0$, further entries", true);
                          veFigure (ls', "Static $\\VE_0$, further entries", "$\\vid$ & $\\mapsto\\ (\\tych,\\is)$", fn e => basisTex (#value e, "basis"))
                       end) more
                   end)
      (* Appendix D: the initial dynamic basis *)
      val _ = (case basisOf "dynamic" of
                 [] => ()
               | first :: more =>
                   let val ls = basisLines first
                       val ve = List.filter (fn l => #kind l = "VE0") ls
                   in
                     line "\\section{Appendix: The Initial Dynamic Basis}";
                     line "The initial dynamic basis is $\\B_0 = \\F_0,\\G_0,\\E_0$, where";
                     displayLines (List.filter (fn l => #kind l = "=" andalso (#name l = "F0" orelse #name l = "G0" orelse #name l = "SE0")) ls);
                     line "$\\E_0 = (\\SE_0,\\TE_0,\\VE_0)$, $\\TE_0$ is shown in the figure, and";
                     line ("\\[\\VE_0 = \\{" ^ String.concatWith ",\\," (List.map (fn e => T.basisName (#name e) ^ "\\mapsto" ^ basisTex (#value e, "basis")) ve) ^ "\\}\\]");
                     teFigure (ls, "Dynamic $\\TE_0$", false);
                     line "The basic values, the basic exceptions and the initial state:";
                     displayLines (List.filter (fn l => #kind l = "=" andalso not (#name l = "F0" orelse #name l = "G0" orelse #name l = "SE0")) ls);
                     line "The meaning of the basic values (Section 6.4), as \\APPLY\\ gives it:";
                     displayLines (List.filter (fn l => #kind l = "APPLY") ls);
                     List.app (fn it =>
                       let val ls' = basisLines it
                           val ve' = List.filter (fn l => #kind l = "VE0") ls'
                       in line "\\subsection*{Further entries of the dynamic basis}";
                          if List.null ve' then () else line ("\\[\\VE_0 \\supseteq \\{" ^ String.concatWith ",\\," (List.map (fn e => T.basisName (#name e) ^ "\\mapsto" ^ basisTex (#value e, "basis")) ve') ^ "\\}\\]");
                          teFigure (ls', "Dynamic $\\TE_0$, further entries", false)
                       end) more
                   end)
      (* Appendix E: overloading *)
      val _ = (case basisOf "overloading" of
                 [] => ()
               | its =>
                   let val ls = List.concat (List.map basisLines its)
                       val classes = List.filter (fn l => #kind l = "class") ls
                       val defaults = List.filter (fn l => #kind l = "default") ls
                       fun valueOf (e : basisLine) =
                         let val v = basisTex (#value e, "basis")
                         in if !errataOn andalso List.exists (fn n => n = #name e) ["<", ">", "<=", ">="] andalso String.isSuffix "\\BOOL" v
                            then String.substring (v, 0, String.size v - 5) ^ "\\erratum{\\NUMTEXT}{\\BOOL}" else v
                         end
                   in
                     line "\\section{Overloading}";
                     line "Certain subsets of $\\T_0$ are the overloading classes; the five set with $\\supseteq$ are basic (a library may extend them), the others composite:";
                     line "\\begin{center}\\begin{tabular}{lll}";
                     List.app (fn c => line (T.basisName (#name c) ^ " & $" ^ (case #value c of rel :: _ => (case rel of Sym ">=" => "\\supseteq" | _ => "=") | [] => "") ^ "$ & $" ^ basisTex (List.drop (#value c, 1), "basis") ^ "$\\\\")) classes;
                     line "\\end{tabular}\\end{center}";
                     List.app (fn d => line ("The default types of the classes: " ^ String.concatWith ", " (let fun pairs (Id c :: Id t :: r) = (T.basisName c ^ " $\\mapsto$ " ^ T.basisName t) :: pairs r | pairs _ = [] in pairs (#value d) end) ^ ".")) defaults;
                     readingList (readingsWithPrefix "E.");
                     line "\\subsection{Overloaded value identifiers}";
                     line "Overloaded identifiers all have identifier status $\\isv$; each may assume one of the types its entry gives, with the type name placeholders ranging over the class named.";
                     veFigure (ls, "Overloaded identifiers", "$\\var$ & $\\mapsto\\ \\hbox{set of monotypes}$", valueOf);
                     line "Their meaning (the Basis Library's, outside the book):";
                     displayLines (List.filter (fn l => #kind l = "APPLY") ls)
                   end)
      (* Deviations: the layers that replace readings *)
      val _ = if List.null devLayers then ()
              else (line "\\section{Deviations}";
                    line "The layers that replace readings of the book's files without adding rules, as the composer reports them (the table \\texttt{--layers} prints), with the readings in full.";
                    List.app (fn l => (line ("\\subsection{The layer " ^ esc (#name l) ^ "}");
                                       line ("Files: " ^ esc (String.concatWith ", " (!(#files l))) ^ "; extends " ^ esc (#base l) ^ ".");
                                       composerTable [l];
                                       readingList (List.filter (fn rd => #layer rd = #name l) (!P.readings)))) devLayers)
      val _ = line "\\end{document}"
      val text = String.concat (List.rev (!buf))
      val _ = (OS.FileSys.mkDir (#out opts) handle OS.SysErr _ => ())
      val path = #out opts ^ "/spec.tex"
      val _ = writeFile (path, text)
      val _ = countRules ()
    in
      "latex: wrote " ^ path ^ " (" ^ Int.toString (!ruleCount) ^ " rules, " ^ Int.toString (List.length (!P.judgs)) ^ " judgements, " ^
      Int.toString (List.length extLayers) ^ " extension layer(s), " ^ Int.toString (List.length devLayers) ^ " deviation layer(s)" ^
      (if #bookProse opts then "; book prose: " ^ Int.toString (!prosePulled) ^ " comment blocks pulled from " ^ #bookSources opts else "") ^
      (if #errata opts then "; errata marked" else "") ^ ")"
    end
end
