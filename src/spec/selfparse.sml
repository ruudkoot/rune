(* selfparse.sml -- the self-parse of runespec M12 (docs/spec.md, "The
   language specified in itself"; docs/plans/specification.md D14).
   `runespec spec/runespec/runespec.rs --self-parse FILE.rs ...` reads each
   file with the parser the generator of M6 (specgrammar.sml, earley.sml)
   builds from the grammar of the self-specification, then loads the same
   files with the hand-written loader (rsparse.sml) and compares the two on
   the structure both produce: the sections in order, each rule's label,
   name, class hint, premise texts after gap splitting and conclusion text
   (in the instance with every option present), each production's class and
   symbols, each define head, each judgement form, each execution and
   parsing line.  One line per file, `self-parse: FILE: agree` or the first
   difference, and exit status 1 on a difference.

   The token level is the loader's lexer (RsParse.lexLine) with the loader's
   layout: a line in column 0 opens a section and the indented lines after it
   are its body; a rule's body is one line of tokens in which the gaps of two
   or more spaces (and the line breaks) between the premises are tokens, the
   line of dashes is one token, and the conclusion lines and the comment
   lines are each joined; everywhere else a line is `indent`, its tokens and
   `nl`.  The terminal classes of the grammar are matched by the class the
   self-specification's `syntax` section declares for them (Word, Num,
   String, Symbol, Keyword, Indent, Newline, Gap, Dashes), as specparse.sml
   matches the book's eleven identifier classes against Rune's tokens. *)
structure SelfParse =
struct
  structure E = Earley
  structure G = SpecGrammar
  structure P = RsParse
  structure R = Rules

  exception SelfParse of string

  (* ---- tokens ---- *)
  datatype kind = Word | Num | Str | Sym | Kw | RSym | Turn | Indent | Nl | Gap | Dashes
  val turnWords = ["STAT", "DYN"]        (* the subscripts of a turnstile, which the loader reads by position (rsparse.sml:802) *)
  type stok = {kind : kind, text : string, line : int}

  fun isLayout k = (case k of Indent => true | Nl => true | Gap => true | Dashes => true | _ => false)
  fun kindName k = (case k of Word => "Word" | Num => "Num" | Str => "String" | Sym => "Symbol" | Kw => "Keyword" | RSym => "Symbol" | Turn => "Turn"
                            | Indent => "Indent" | Nl => "Newline" | Gap => "Gap" | Dashes => "Dashes")

  fun isDash l = String.isPrefix "--" (String.concat (String.tokens Char.isSpace l))
  fun isBlank l = String.size (String.concat (String.tokens Char.isSpace l)) = 0
  fun isTop l = String.size l > 0 andalso not (Char.isSpace (String.sub (l, 0)))
  fun firstWord l = (case String.tokens Char.isSpace l of w :: _ => w | [] => "")
  fun startsWith (w, l) = firstWord l = w

  (* the lexer of the loader on one line, the tokens classified by the self-specification's reserved words *)
  fun lexLine (reserved : string list, l : string, ln : int) : (stok * bool) list =
    let fun isRes s = List.exists (fn w => w = s) reserved
    in List.map (fn (t, g) =>
         ((case t of
             P.Id s => {kind = if isRes s then Kw else if List.exists (fn w => w = s) turnWords then Turn else Word, text = s, line = ln}
           | P.Num n => {kind = Num, text = Int.toString n, line = ln}
           | P.Quote s => {kind = Str, text = s, line = ln}
           | P.Sym s => {kind = if isRes s then RSym else Sym, text = s, line = ln}), g)) (P.lexLine l)
    end

  (* the tokens of a file: the loader's sections (rsparse.sml, `sections`) with their layout *)
  fun lexFile (reserved : string list, text : string) : stok vector =
    let
      val lines = String.fields (fn c => c = #"\n") (P.stripComments text)
      val out : stok list ref = ref []
      fun emit (t : stok) = out := t :: !out
      fun layout (k, ln) = emit {kind = k, text = "", line = ln}
      fun plain (toks : (stok * bool) list) = List.app (fn (t, _) => emit t) toks
      (* a rule's body: the premise lines with their gaps, the dashes, the conclusion lines joined, the comment joined *)
      fun ruleBody (body : (int * string) list) =
        let
          val body = List.filter (fn (_, l) => not (isBlank l)) body
          val (premLines, rest) = let fun go ([], acc) = (List.rev acc, []) | go ((x as (_, l)) :: ls, acc) = if isDash l then (List.rev acc, ls) else go (ls, x :: acc) in go (body, []) end
          val (conclLines, commentLines) = let fun go ([], acc) = (List.rev acc, []) | go ((x as (_, l)) :: ls, acc) = if startsWith ("comment", l) then (List.rev acc, x :: ls) else go (ls, x :: acc) in go (rest, []) end
          val first = ref true
          val () = List.app (fn (ln, l) => List.app (fn (t, g) => (if g andalso not (!first) then layout (Gap, ln) else (); first := false; emit t)) (lexLine (reserved, l, ln))) premLines
          val () = (case rest of [] => () | _ => (case List.drop (body, List.length premLines) of (ln, _) :: _ => layout (Dashes, ln) | [] => ()))
          fun joined (ls : (int * string) list) = (case ls of [] => () | (ln, _) :: _ => plain (lexLine (reserved, String.concatWith " " (List.map #2 ls), ln)))
          val () = joined conclLines
          val () = joined commentLines
          val () = (case List.rev body of (ln, _) :: _ => layout (Nl, ln) | [] => ())
        in () end
      fun section (hdr : int * string, body : (int * string) list) =
        let val (ln, h) = hdr
            val () = (plain (lexLine (reserved, h, ln)); layout (Nl, ln))
        in if firstWord h = "rule" then ruleBody body
           else List.app (fn (ln', l) => if isBlank l then () else (layout (Indent, ln'); plain (lexLine (reserved, l, ln')); layout (Nl, ln'))) body
        end
      fun go ([], _, cur) = (case cur of SOME (h, b) => section (h, List.rev b) | NONE => ())
        | go ((ln, l) :: ls, _, cur) =
            if isTop l then ((case cur of SOME (h, b) => section (h, List.rev b) | NONE => ()); go (ls, ln, SOME ((ln, l), [])))
            else (case cur of NONE => go (ls, ln, NONE) | SOME (h, b) => go (ls, ln, SOME (h, (ln, l) :: b)))
      val () = go (List.tabulate (List.length lines, fn i => (i + 1, List.nth (lines, i))), 0, NONE)
    in Vector.fromList (List.rev (!out)) end

  fun showTok (t : stok) = (case #kind t of Indent => "<indent>" | Nl => "<newline>" | Gap => "<gap>" | Dashes => "<dashes>" | Str => "\"" ^ #text t ^ "\"" | _ => #text t)

  (* ---- the terminal classes against the tokens: by the class the syntax section declares ---- *)
  fun matcher (toks : stok vector, classOfMeta : string -> string) : string * int -> bool =
    let
      fun tok i = Vector.sub (toks, i)
      fun matcherOf (cls : string) : int -> bool =
        if String.isPrefix "k:" cls then
          let val text = String.extract (cls, 2, NONE)
          in fn i => let val t = tok i in not (isLayout (#kind t)) andalso #kind t <> Str andalso #text t = text end end
        else (case String.fields (fn c => c = #":") cls of
                "i" :: m :: _ =>
                  let val c = classOfMeta m
                  in fn i => let val t = tok i in
                       case (c, #kind t) of
                         ("Word", Word) => true | ("Num", Num) => true | ("String", Str) => true | ("Symbol", Sym) => true | ("Keyword", Kw) => true
                       | ("Indent", Indent) => true | ("Newline", Nl) => true | ("Gap", Gap) => true | ("Dashes", Dashes) => true
                       | ("Any", k) => not (isLayout k)
                       | ("Less", RSym) => #text t = "<" | ("Greater", RSym) => #text t = ">"
                       | ("Injection", Word) => List.exists (fn w => w = #text t) P.injClasses
                       | ("Bar", RSym) => #text t = "|"
                       | ("Turn", Turn) => true
                       | _ => false end
                  end
              | _ => (fn _ => false))
      val cache : (int -> bool) StringMap.map ref = ref StringMap.empty
    in
      fn (cls, i) => (case StringMap.find (!cache, cls) of
                        SOME f => f i
                      | NONE => let val f = matcherOf cls in cache := StringMap.insert (!cache, cls, f); f i end)
    end

  (* ---- one parse ---- *)
  type parse = {toks : stok vector, chart : E.chart, cfg : E.config, count : int * int -> E.vec, root : int option, vec : E.vec, n : int}

  (* the grammar's parts that depend on the loader's tables, taken while the self-specification is the loaded one *)
  type setup = {g : E.grammar, steps : (int * int * E.child -> int) vector, filters : (string list * G.filters) list,
                kinds : string list, classOfMeta : string -> string, reserved : string list}

  fun setup () : setup =
    let
      val g = G.theGrammar ()
      val steps = Vector.tabulate (Vector.length (#prods g), G.stepFor)
      val kinds = G.declaredKinds ()
      fun prefixes ([], _) = [] | prefixes (k :: ks, acc) = let val acc' = acc @ [k] in acc' :: prefixes (ks, acc') end
      val filters = List.map (fn active => (active, G.filtersWith active)) ([] :: prefixes (kinds, []))
      val metas = List.filter (fn (m, c) => P.isLexClass c) (!P.classOfTbl)
      val reserved = !P.reservedWords
    in {g = g, steps = steps, filters = filters, kinds = kinds,
        classOfMeta = fn m => (case List.find (fn (m', _) => m' = m) metas of SOME (_, c) => c | NONE => ""), reserved = reserved}
    end

  fun parseWith (s : setup, toks : stok vector, active : string list) : parse =
    let
      val g = #g s
      val n = Vector.length toks
      val {pruned, prunedCount, allow} = (case List.find (fn (a, _) => a = active) (#filters s) of SOME (_, f) => f | NONE => G.filtersWith active)
      val chart = E.parse (g, n, matcher (toks, #classOfMeta s), pruned, fn _ => false)
      val () = G.currentChart := SOME chart
      val sv = #steps s
      val cfg : E.config = {step = fn p => Vector.sub (sv, p), allow = allow, pruned = prunedCount}
      val count = E.counter (g, chart, cfg)
      val root = E.rootItem (g, chart)
      val vec = (case root of NONE => [] | SOME i => count (n, i))
    in {toks = toks, chart = chart, cfg = cfg, count = count, root = root, vec = vec, n = n} end

  fun countOf (p : parse) = E.total (#vec p)
  fun treeOf (s : setup, p : parse, nth : int) : E.tree option =
    (case #root p of
       NONE => NONE
     | SOME i => (G.currentChart := SOME (#chart p); E.nthTree (#g s, #chart p, #cfg p, #count p, i, #vec p, nth)))

  fun lineAt (toks : stok vector, i : int) = if i < Vector.length toks then #line (Vector.sub (toks, i)) else (if Vector.length toks = 0 then 0 else #line (Vector.sub (toks, Vector.length toks - 1)))

  (* ---- the tree ---- *)
  fun kidsOf (E.Node (_, _, _, ks)) = ks | kidsOf (E.Leaf _) = []
  fun nameOf (E.Node (p, _, _, _)) = G.nameOf p | nameOf (E.Leaf _) = ""
  fun clsOf (E.Node (p, _, _, _)) = #cls (G.info p) | clsOf (E.Leaf _) = ""
  fun leaves t : int list = (case t of E.Leaf i => [i] | E.Node (_, _, _, ks) => List.concat (List.map leaves ks))
  fun findAll (cls : string) (t : E.tree) : E.tree list =
    (if clsOf t = cls then [t] else []) @ List.concat (List.map (findAll cls) (kidsOf t))
  fun kidOfClass (cls : string) (t : E.tree) : E.tree option = List.find (fn k => clsOf k = cls) (kidsOf t)
  (* the spine of a right-recursive list class: the nodes of class member among the direct kids, down the class *)
  fun spine (cls : string, member : string) (t : E.tree) : E.tree list =
    List.concat (List.map (fn k => if clsOf k = member then [k] else if clsOf k = cls then spine (cls, member) k else []) (kidsOf t))

  type ctx = {toks : stok vector}
  fun tokAt ({toks} : ctx, i) = Vector.sub (toks, i)
  fun tokens (c : ctx) (t : E.tree) : stok list = List.filter (fn t => not (isLayout (#kind t))) (List.map (fn i => tokAt (c, i)) (leaves t))
  fun textOf c t = String.concatWith " " (List.map #text (tokens c t))
  fun firstLeafText c t = (case leaves t of i :: _ => #text (tokAt (c, i)) | [] => "")

  (* ---- the structures compared ---- *)
  type ruleData = {label : string, name : string, cls : string, prems : string list, concl : string}
  type judgData = {sem : string, ins : string list list, cls : string, outs : string list list, state : bool, packets : bool, title : string}
  (* the judgement forms in document order, with the lines that compose them after reading: a layer's `convention packets
     ... ; also over CLASSES` marks the judgements of those classes in its semantics as under the convention and gives
     their result the packet (rsparse.sml parseConvention, M11) *)
  datatype jevent = JDecl of judgData | JExtend of string * string list
  datatype execData = Mode of string * string list | Prem of string * string * bool | Rec of string * string * string | Equality of string | Tail of string list
  type fileData = {file : string, sections : string list, rules : ruleData list, prods : string list, defines : (string * bool) list,
                   judgs : jevent list, exec : execData list, parsing : (string * string) list}

  (* the options of a rule's text with every option present, as rsparse.sml expandOptions reads them: a matched < ... >
     or << ... >> loses its brackets, <'> primes the token before it, an unmatched bracket stays; the premise a token
     belongs to is kept beside it *)
  fun stripOptions (toks : (stok * int) list) : (stok * int) list =
    let
      fun findClose (ts, openS, closeS) =
        let fun go ([], _, _) = NONE
              | go ((x as (t : stok, _)) :: rest, depth, acc) =
                  if #kind t = RSym andalso #text t = closeS then (if depth = 0 then SOME (List.rev acc, rest) else go (rest, depth - 1, x :: acc))
                  else if #kind t = RSym andalso #text t = openS then go (rest, depth + 1, x :: acc)
                  else go (rest, depth, x :: acc)
        in go (ts, 0, []) end
      fun go ([], acc) = List.rev acc
        | go ((x as (t, k)) :: rest, acc) =
            if #kind t = RSym andalso #text t = "<<" then
              (case findClose (rest, "<<", ">>") of SOME (inner, after) => go (after, List.rev (go (inner, [])) @ acc) | NONE => go (rest, x :: acc))
            else if #kind t = RSym andalso #text t = "<" then
              (case findClose (rest, "<", ">") of
                 SOME ([(t', _)], after) =>
                   if #kind t' = Word andalso #text t' = "'" then
                     (case acc of (p, kp) :: acc' => if #kind p = Word then go (after, ({kind = Word, text = #text p ^ "'", line = #line p}, kp) :: acc') else go (after, acc)
                                | [] => go (after, acc))
                   else go (after, List.rev (go ([(t', k)], [])) @ acc)
               | SOME (inner, after) => go (after, List.rev (go (inner, [])) @ acc)
               | NONE => go (rest, x :: acc))
            else go (rest, x :: acc)
    in go (toks, []) end

  fun groupTexts (toks : (stok * int) list, n : int) : string list =
    List.tabulate (n, fn k => String.concatWith " " (List.map (fn (t, _) => #text t) (List.filter (fn (_, k') => k' = k) toks)))

  fun ruleOf (c : ctx) (t : E.tree) : ruleData =
    let
      val head = valOf (kidOfClass "rhead" t)
      val body = valOf (kidOfClass "body" t)
      val htoks = tokens c head
      val htoks = (case htoks of h :: rest => if #text h = "rule" then rest else htoks | [] => [])
      fun labelToks ((t : stok) :: rest) = if #kind t = Str orelse (#kind t = RSym andalso #text t = ":") orelse (#kind t = Kw andalso #text t = "replaces") then [] else #text t :: labelToks rest
        | labelToks [] = []
      val label = String.concat (labelToks htoks)
      val name = (case List.find (fn t => #kind t = Str) htoks of SOME t => #text t | NONE => "")
      val cls = (case List.rev htoks of (c' : stok) :: colon :: _ => if #kind colon = RSym andalso #text colon = ":" then #text c' else "" | _ => "")
      val prems = (case kidOfClass "premises" body of SOME ps => findAll "prem" ps | NONE => [])
      (* a premise's tokens: the family markers are not part of its text (rsparse.sml, splitPrems) *)
      fun premToks (p : E.tree) : stok list =
        (case nameOf p of
           "prem/judg gap ( 1 <= i <= k )" => tokens c (List.hd (kidsOf p))
         | "prem/cond , i = 1 . . n" => tokens c (List.hd (kidsOf p))
         | _ => tokens c p)
      val stream = List.concat (List.map (fn (p, k) => List.map (fn t => (t, k)) (premToks p)) (ListPair.zip (prems, List.tabulate (List.length prems, fn k => k))))
      val premTexts = groupTexts (stripOptions stream, List.length prems)
      val concl = (case kidOfClass "judg" body of
                     SOME j => String.concatWith " " (List.map (fn (t, _) => #text t) (stripOptions (List.map (fn t => (t, 0)) (tokens c j))))
                   | NONE => "")
    in {label = label, name = name, cls = cls, prems = premTexts, concl = concl} end

  (* a production's symbols as the loader classifies them (rsparse.sml, symsOf): a declared metavariable of a phrase
     class or a lexical class is a nonterminal by its base name, Xn the n-th X, anything else a terminal; <op> is dropped *)
  fun symsOf (c : ctx) (t : E.tree) : R.sym list =
    let
      fun word s =
        if P.isMetavar s andalso (P.isPhraseClass (P.classOf s) orelse P.isLexClass (P.classOf s) orelse P.classOf s = "SCon") then R.N (R.baseName s)
        else (case P.nthOf s of SOME b => if P.isPhraseClass b orelse P.isLexClass (P.classOf b) then R.N b else R.T s | NONE => R.T s)
      fun symb (t : E.tree) : R.sym list =
        (case nameOf t of
           "symb/word" => [word (textOf c t)]
         | "symb/string" => []
         | "symb/lt osyms gt" => let val inner = osyms (valOf (kidOfClass "osyms" t)) in if inner = [R.T "op"] then [] else [R.Opt inner] end
         | "symb/( osyms )" => R.T "(" :: osyms (valOf (kidOfClass "osyms" t)) @ [R.T ")"]
         | _ => [R.T (textOf c t)])
      and osyms (t : E.tree) : R.sym list =
        List.concat (List.map (fn k => if clsOf k = "symb" then symb k else if clsOf k = "osymb" then osymb k else if clsOf k = "osyms" then osyms k else []) (kidsOf t))
      and osymb (t : E.tree) : R.sym list = (case kidsOf t of [k] => if clsOf k = "symb" then symb k else [R.T (textOf c t)] | _ => [R.T (textOf c t)])
      and syms (t : E.tree) : R.sym list =
        List.concat (List.map (fn k => if clsOf k = "symb" then symb k else if clsOf k = "syms" then syms k else []) (kidsOf t))
    in syms t end

  fun prodsOf (c : ctx) (t : E.tree) : string list =
    let
      val cur = ref ""
      fun alts (t : E.tree) : E.tree list = spine ("alts", "syms") t
      fun gline (t : E.tree) =
        let val () = (case kidOfClass "cls" t of SOME k => cur := textOf c k | NONE => ())
        in case kidOfClass "alts" t of
             SOME a => List.map (fn s => R.prodName (!cur, symsOf c s)) (alts a)
           | NONE => []
        end
    in List.concat (List.map gline (findAll "gline" t)) end

  fun judgOf (c : ctx) (j : E.tree) : judgData =
    let
      fun metas (t : E.tree) : string list =
        List.foldl (fn (t : stok, acc) => if #kind t = Word andalso P.isMetavar (#text t) andalso not (List.exists (fn x => x = #text t) acc) then acc @ [#text t] else acc) [] (tokens c t)
      val ins = (case kidOfClass "inputs" j of SOME i => List.map metas (spine ("inputs", "term") i) | NONE => [])
      val outs = (case kidOfClass "outputs" j of SOME os => List.map metas (spine ("outputs", "term") os) | NONE => [])
      val cls = (case kidOfClass "phrase" j of SOME p => R.baseName (textOf c p) | NONE => "")
    in {sem = "", ins = ins, cls = cls, outs = outs, state = false, packets = false, title = ""} end

  fun judgSecOf (c : ctx) (sem : string) (t : E.tree) : judgData =
    let
      val j = judgOf c (valOf (kidOfClass "judg" t))
      val toks = tokens c t
      val afterUnder = (case List.find (fn t => #kind t = Kw andalso #text t = "under") toks of
                          SOME _ => let fun drop ((t : stok) :: rest) = if #kind t = Kw andalso #text t = "under" then rest else drop rest | drop [] = [] in drop toks end
                        | NONE => [])
      val title = (case List.find (fn t => #kind t = Str) toks of SOME t => #text t | NONE => "")
    in {sem = sem, ins = #ins j, cls = #cls j, outs = #outs j, title = title,
        state = List.exists (fn t => #kind t = Kw andalso #text t = "state") afterUnder,
        packets = List.exists (fn t => #kind t = Kw andalso #text t = "packets") afterUnder}
    end

  (* the judgement declarations and the convention extensions of a file, in document order, each under the semantics
     in force (`semantics static|dynamic|programs`, static at the start of every file: rsparse.sml loadFiles, pass 3) *)
  fun jeventsOf (c : ctx) (tree : E.tree) : jevent list =
    #2 (List.foldl (fn (sec, (sem, acc)) =>
          (case firstLeafText c sec of
             "semantics" => ((case tokens c sec of _ :: t :: _ => #text t | _ => "static"), acc)
           | "judgement" => (sem, (case kidsOf sec of [k] => acc @ [JDecl (judgSecOf c sem k)] | _ => acc))
           | "convention" =>
               (case kidsOf sec of
                  [k] => if String.isPrefix "conventionsec/convention packets word : word except rule labels ;" (nameOf k)
                         then (sem, acc @ [JExtend (sem, List.mapPartial (fn t => if #kind t = Word andalso P.isPhraseClass (#text t) then SOME (#text t) else NONE)
                                                                          (case kidOfClass "anys" k of SOME a => tokens c a | NONE => []))])
                         else (sem, acc)
                | _ => (sem, acc))
           | _ => (sem, acc))) ("static", []) (findAll "section" tree))

  (* the loader's addPacket: a result without the packet gains it, before FAIL where the result has one *)
  fun withPacket (n : string) : string =
    let val parts = R.unionParts n
    in if List.exists (fn x => x = "p") parts then n
       else (case List.rev parts of
               "FAIL" :: rest => String.concatWith "/" (List.rev rest @ ["p", "FAIL"])
             | _ => String.concatWith "/" (parts @ ["p"]))
    end
  fun applyEvents (evs : (string * jevent) list) : (string * judgData) list =
    List.foldl (fn ((f, ev), acc) =>
      (case ev of
         JDecl j => acc @ [(f, j)]
       | JExtend (sem, classes) =>
           List.map (fn (f', j : judgData) =>
                       if #sem j = sem andalso List.exists (fn c => c = #cls j) classes andalso not (#packets j)
                       then (f', {sem = #sem j, ins = #ins j, cls = #cls j, outs = List.map (List.map withPacket) (#outs j), state = #state j, packets = true, title = #title j})
                       else (f', j)) acc)) [] evs

  fun execOf (c : ctx) (t : E.tree) : execData list =
    List.mapPartial (fn e =>
      let val n = nameOf e
          fun kid cls = valOf (kidOfClass cls e)
      in
        if String.isPrefix "eline/indent mode " n then
          SOME (Mode (textOf c (kid "judg"), List.map #text (tokens c (kid "modes"))))
        else if String.isPrefix "eline/indent premise prem " n then
          let val words = List.map #text (tokens c (kid "ekind"))
              val after = (case List.rev words of "after" :: _ => true | _ => false)
              val kind = String.concatWith " " (List.filter (fn w => w <> "after" andalso w <> ",") words)
          in SOME (Prem (textOf c (kid "prem"), kind, after)) end
        else if String.isPrefix "eline/indent premise judg " n then
          (* `recursive X [by POLICY]`: X is the token after the keyword, the policy the rest *)
          let fun afterRec ((t : stok) :: rest) = if #kind t = Kw andalso #text t = "recursive" then rest else afterRec rest
                | afterRec [] = []
              val x = (case afterRec (tokens c e) of t :: _ => #text t | [] => "")
          in SOME (Rec (textOf c (kid "judg"), x, (case kidOfClass "anys" e of SOME a => textOf c a | NONE => ""))) end
        else if String.isPrefix "eline/indent equality " n then SOME (Equality (textOf c (kid "anys")))
        else if String.isPrefix "eline/indent tail " n then
          SOME (Tail (List.map (fn l => String.concat (List.map #text (tokens c l))) (spine ("labels", "label") (kid "labels"))))
        else NONE
      end) (findAll "eline" t)

  fun parsingOf (c : ctx) (t : E.tree) : (string * string) list =
    List.foldl (fn (l, acc) =>
      (case kidOfClass "pkind" l of
         SOME k => acc @ [(textOf c k, (case kidOfClass "anys" l of SOME a => textOf c a | NONE => ""))]
       | NONE => (case List.rev acc of (k, txt) :: earlier => List.rev ((k, txt ^ " " ^ textOf c l) :: earlier) | [] => acc))) [] (findAll "pline" t)

  fun dataOf (file : string, toks : stok vector, tree : E.tree) : fileData =
    let
      val c : ctx = {toks = toks}
      val sections = List.map (firstLeafText c) (findAll "section" tree)
      val sections = (case findAll "header" tree of h :: _ => firstLeafText c h :: sections | [] => sections)
      (* a define's head is its header line: the tokens before the first newline *)
      fun headerToks (t : E.tree) : stok list =
        let fun go [] = [] | go (i :: is) = let val tk = tokAt (c, i) in if #kind tk = Nl then [] else if isLayout (#kind tk) then go is else tk :: go is end
        in go (leaves t) end
      val defines = List.map (fn d =>
                      let val ts = headerToks d
                          val ts = (case ts of t :: rest => if #text t = "define" then rest else ts | [] => [])
                          val builtin = List.exists (fn t => #kind t = Kw andalso #text t = "builtin") ts
                      in (String.concatWith " " (List.map (fn t => if #kind t = Str then "\"" ^ #text t ^ "\"" else #text t) (List.filter (fn t => not (#kind t = Kw andalso #text t = "builtin")) ts)), builtin) end)
                    (findAll "definesec" tree)
    in {file = file, sections = sections,
        rules = List.map (ruleOf c) (findAll "rulesec" tree),
        prods = List.concat (List.map (prodsOf c) (findAll "grammarsec" tree)),
        defines = defines,
        judgs = jeventsOf c tree,
        exec = List.concat (List.map (execOf c) (findAll "executionsec" tree)),
        parsing = List.concat (List.map (parsingOf c) (findAll "parsingsec" tree))}
    end

  (* ---- the loader's side ---- *)
  fun loaderRules () : ruleData list =
    let
      val rs = !P.rules
      val labels = List.foldl (fn (r : R.rule, acc) => if List.exists (fn l => l = #label r) acc then acc else acc @ [#label r]) [] rs
      fun lastInst l = List.foldl (fn (r : R.rule, best) => if #label r = l then (case best of SOME b => if #inst r > #inst b then SOME r else best | NONE => SOME r) else best) NONE rs
      (* the conclusion's text: the lines after the dashes, joined, with every option present (the loader keeps the lines
         and the parsed call, not the text) *)
      fun concl (r : R.rule) =
        let val after = let fun go [] = [] | go ("----" :: rest) = rest | go (_ :: rest) = go rest in go (#lines r) end
            val toks = P.expandOptions (P.lexLine (String.concatWith " " after), true, true)
        in String.concatWith " " (List.map (fn (t, _) => P.tokText t) toks) end
      fun premText p = (case p of R.PJ {text, ...} => text | R.PFam {text, ...} => text | R.PS {text, ...} => text)
      (* the loader keeps no class hint: the class of the judgement it found stands for it, and the parser's hint, where
         the header has one, must be that class *)
      fun judgCls (r : R.rule) = (case P.findJudg (#key (#concl r)) of SOME j => #cls j | NONE => "")
    in List.map (fn l => let val r = valOf (lastInst l)
                         in {label = l, name = #name r, cls = judgCls r, prems = List.map premText (#prems r), concl = concl r} end) labels
    end

  fun loaderJudgs () : judgData list =
    List.map (fn (j : R.jdecl) => {sem = #sem j, ins = List.map R.metasOf (#ins j), cls = #cls j, outs = List.map R.metasOf (#outs j),
                                   state = #state j, packets = #packets j, title = #title j}) (!P.judgs)

  (* the loader keeps the execution lines in five tables, each in load order: the comparison is per table, the tail
     labels of every `tail rule` line joined into one list as the loader joins them *)
  fun loaderExec (kind : string) : execData list =
    (case kind of
       "mode" => List.map Mode (!P.modes)
     | "premise" => List.map (fn (_, k, after, text) => Prem (text, k, after)) (!P.premTable)
     | "recursive" => List.map (fn (_, v, pol, text) => Rec (text, v, pol)) (!P.recursiveTable)
     | "equality" => List.map Equality (!P.equalityLines)
     | _ => (case !P.tailDeclared of [] => [] | ls => [Tail ls]))
  fun execKind (e : execData) = (case e of Mode _ => "mode" | Prem _ => "premise" | Rec _ => "recursive" | Equality _ => "equality" | Tail _ => "tail")

  (* ---- the comparison ---- *)
  fun noSpaces s = String.concat (String.tokens Char.isSpace s)
  fun showList l = "[" ^ String.concatWith ", " l ^ "]"

  (* the first difference between two lists, by a key per item: its index (from 0) and the message *)
  fun firstDiff (what : string, xs : 'a list, ys : 'a list, key : 'a -> string, show : 'a -> string) : (int * string) option =
    let fun go (i, x :: xs', y :: ys') = if key x = key y then go (i + 1, xs', ys') else SOME (i, what ^ " " ^ Int.toString (i + 1) ^ ": the parser reads " ^ show x ^ ", the loader " ^ show y)
          | go (i, [], []) = NONE
          | go (i, x :: _, []) = SOME (i, what ^ " " ^ Int.toString (i + 1) ^ ": the parser reads " ^ show x ^ ", the loader has no more")
          | go (i, [], y :: _) = SOME (i, what ^ " " ^ Int.toString (i + 1) ^ ": the loader reads " ^ show y ^ ", the parser has no more")
    in go (0, xs, ys) end

  fun showRule (r : ruleData) = "rule " ^ #label r ^ " \"" ^ #name r ^ "\"" ^ (if #cls r = "" then "" else " : " ^ #cls r) ^ " premises " ^ showList (#prems r) ^ " conclusion `" ^ #concl r ^ "`"
  fun ruleKey (r : ruleData) = #label r ^ "|" ^ #name r ^ "|" ^ String.concatWith "|" (#prems r) ^ "|" ^ #concl r
  (* the parser's rules against the loader's: label, name, premises and conclusion item by item, and a class hint
     against the class of the judgement the loader found *)
  (* the loader's rule holds its premises with those marked `after` last (rsparse.sml:1424, the mode analysis rebuilds
     the rule so); the parser's text order is put in that order by the loader's flags before the comparison *)
  fun afterLast (x : ruleData, afters : string list) : ruleData =
    let val (later, now) = List.partition (fn t => List.exists (fn a => a = t) afters) (#prems x)
    in {label = #label x, name = #name x, cls = #cls x, prems = now @ later, concl = #concl x} end
  fun loaderAfters (label : string) : string list =
    (case List.find (fn r : R.rule => #label r = label) (List.rev (!P.rules)) of
       SOME r => List.mapPartial (fn R.PS {after = true, text, ...} => SOME text | R.PJ {after = true, text, ...} => SOME text | _ => NONE) (#prems r)
     | NONE => [])
  fun rulesDiff (xs : ruleData list, ys : ruleData list) : (int * string) option =
    let val xs = List.map (fn x => afterLast (x, loaderAfters (#label x))) xs in
    (case firstDiff ("rule", xs, ys, ruleKey, showRule) of
       SOME d => SOME d
     | NONE => #2 (List.foldl (fn ((x : ruleData, y : ruleData), (i, acc)) =>
                                 (i + 1,
                                  case acc of
                                    SOME _ => acc
                                  | NONE => if #cls x <> "" andalso #cls x <> #cls y
                                            then SOME (i, "rule " ^ #label x ^ ": the header names the class " ^ #cls x ^ ", the loader found the judgement of " ^ #cls y)
                                            else NONE)) (0, NONE) (ListPair.zip (xs, ys))))
    end
  fun showJudg (j : judgData) = "judgement (" ^ #sem j ^ ") " ^ showList (List.map showList (#ins j)) ^ " |- " ^ #cls j ^ " => " ^ showList (List.map showList (#outs j)) ^
                                (if #state j then " under state" else "") ^ (if #packets j then " packets" else "") ^ " \"" ^ #title j ^ "\""
  fun showExec e = (case e of
                      Mode (j, m) => "mode " ^ j ^ " : " ^ String.concatWith " " m
                    | Prem (p, k, a) => "premise " ^ p ^ " " ^ k ^ (if a then ", after" else "")
                    | Rec (p, v, pol) => "premise " ^ p ^ " recursive " ^ v ^ " " ^ pol
                    | Equality s => "equality " ^ s
                    | Tail ls => "tail rule " ^ String.concatWith ", " ls)
  fun execKey e = noSpaces (showExec e)

  (* the loader's view against the parser's over the files loaded together; the parser's items carry their file *)
  fun compare (ds : fileData list, loaderSections : (string * string list) list) : (string * string) option =
    let
      fun tagged f = List.concat (List.map (fn d => List.map (fn x => (#file d, x)) (f d)) ds)
      (* the file of the i-th item of the parser's side (the last file when the loader has more) *)
      fun fileAt (xs : (string * 'a) list, i : int) =
        if i < List.length xs then #1 (List.nth (xs, i))
        else (case List.rev xs of (f, _) :: _ => f | [] => (case ds of d :: _ => #file d | [] => ""))
      fun withFile (what, xs : (string * 'a) list, ys : 'a list, key, show) =
        (case firstDiff (what, List.map #2 xs, ys, key, show) of
           NONE => NONE
         | SOME (i, m) => SOME (fileAt (xs, i), m))
      val secs = List.foldl (fn (x, acc) => (case acc of SOME _ => acc | NONE => x)) NONE
                   (List.map (fn d => (case List.find (fn (f, _) => f = #file d) loaderSections of
                                         SOME (_, ls) => (case firstDiff ("section", #sections d, ls, fn s => s, fn s => s) of NONE => NONE | SOME (_, m) => SOME (#file d, m))
                                       | NONE => SOME (#file d, "the loader did not read the file"))) ds)
    in
      case secs of
        SOME x => SOME x
      | NONE =>
      case (let val xs = tagged #rules
            in case rulesDiff (List.map #2 xs, loaderRules ()) of NONE => NONE | SOME (i, m) => SOME (fileAt (xs, i), m) end) of
        SOME x => SOME x
      | NONE =>
      case withFile ("production", tagged #prods, List.map #name (!P.prods), fn s => s, fn s => s) of
        SOME x => SOME x
      | NONE =>
      case withFile ("define", tagged #defines, List.map (fn d => (#head d, #builtin d)) (!P.defines), fn (h, b) => noSpaces h ^ (if b then "|builtin" else ""), fn (h, b) => "define " ^ h ^ (if b then " builtin" else "")) of
        SOME x => SOME x
      | NONE =>
      case withFile ("judgement", applyEvents (tagged #judgs), loaderJudgs (), fn j => noSpaces (showJudg j), showJudg) of
        SOME x => SOME x
      | NONE =>
      case List.foldl (fn (kind, acc) =>
                         (case acc of
                            SOME _ => acc
                          | NONE =>
                              let val xs = tagged (fn d => List.filter (fn e => execKind e = kind) (#exec d))
                                  (* the tail labels of a file list are one list, as the loader joins them *)
                                  val xs = if kind = "tail" then (case xs of [] => [] | (f, _) :: _ => [(f, Tail (List.concat (List.map (fn (_, Tail ls) => ls | _ => []) xs)))]) else xs
                              in withFile ("execution " ^ kind ^ " line", xs, loaderExec kind, execKey, showExec) end))
                      NONE ["mode", "premise", "recursive", "equality", "tail"] of
        SOME x => SOME x
      | NONE =>
      withFile ("parsing line", tagged #parsing, List.map (fn l => (#kind l, #text l)) (!P.parsing), fn (k, t) => k ^ "|" ^ noSpaces t, fn (k, t) => k ^ " " ^ t)
    end

  (* ---- the known ambiguities of the self-specification's grammar, by the productions a tree exhibits ---- *)
  val cases : (string * string * string) list = [
    ("S1", "a line that reads as a structured line and as a line of text", "prefer (the structured line)"),
    ("S2", "the family marker (1 <= i <= k) as a premise of its own", "level (no premise is the marker) with prefer"),
    ("S3", "a lone ... as a premise of its own", "level (no premise is the dots) with prefer"),
    ("S4", "an equation whose right side holds an ellipsis, E1 ... En", "prefer (one condition)"),
    ("S5", "`in Class` as an injection or as the condition `t in T`", "prefer (the injection)"),
    ("S6", "`cond or cond` associates two ways", "precedence (to the right)"),
    ("S7", "`define HEAD builtin`: builtin as a word of the head", "prefer (the builtin form)"),
    ("S8", "`reading NAME replaces OLD`: replaces as a word of the name", "prefer (the replacing form)")]
  fun exhibits (toks : stok vector, t : E.tree) : string list =
    let
      fun nodes t = t :: List.concat (List.map nodes (kidsOf t))
      val all = nodes t
      fun has (pred : string -> bool) = List.exists (fn n => pred (nameOf n)) all
      fun hasWith (pred : string -> bool, inside : E.tree -> bool) = List.exists (fn n => pred (nameOf n) andalso inside n) all
      fun holds (text : string) (n : E.tree) = List.exists (fn i => #text (Vector.sub (toks, i)) = text) (leaves n)
          val structured = ["sline/indent class ", "sline/indent reserved ", "oline/indent word word ", "pline/indent pkind ", "rlines/rline ",
                        "bline/indent word any ", "derivedsec/derived cls context ", "eline/"]
    in
      List.mapPartial (fn (code, pred) => if pred () then SOME code else NONE)
        [("S1", fn () => has (fn n => List.exists (fn p => String.isPrefix p n) structured)),
         ("S2", fn () => has (fn n => n = "prem/judg gap ( 1 <= i <= k )")),
         ("S3", fn () => has (fn n => n = "prem/cond gap ... gap cond")),
         ("S4", fn () => hasWith (fn n => n = "cond/term = term", holds "...")),
         ("S5", fn () => has (fn n => n = "term/tatoms in inj" orelse n = "term/tatoms in inj tatoms")),
         ("S6", fn () => has (fn n => n = "cond/cond or cond")),
         ("S7", fn () => has (fn n => String.isPrefix "definesec/define anys builtin" n)),
         ("S8", fn () => has (fn n => String.isPrefix "readingsec/reading rtoks replaces" n))]
    end

  (* the first pair of nodes, in preorder, at which two trees differ, with the parent's name *)
  fun startOf (E.Node (_, s, _, _)) = s | startOf (E.Leaf i) = i
  fun diffNodes (t1 : E.tree, t2 : E.tree) : (E.tree * E.tree * string) option =
    let fun go (parent, a as E.Node (p1, s1, _, c1), b as E.Node (p2, s2, _, c2)) =
              if p1 <> p2 orelse s1 <> s2 then SOME (a, b, parent) else goList (G.nameOf p1, c1, c2)
          | go (parent, a as E.Leaf i, b as E.Leaf j) = if i = j then NONE else SOME (a, b, parent)
          | go (parent, a, b) = SOME (a, b, parent)
        and goList (parent, x :: xs, y :: ys) = (case go (parent, x, y) of SOME r => SOME r | NONE => goList (parent, xs, ys))
          | goList (_, [], []) = NONE
          | goList (parent, x :: _, []) = SOME (x, x, parent)
          | goList (parent, [], y :: _) = SOME (y, y, parent)
    in go ("start", t1, t2) end
  fun spanText (toks : stok vector, s : int, e : int) : string =
    let val n = Vector.length toks
        val ws = List.tabulate (Int.max (0, Int.min (e, n) - s), fn k => showTok (Vector.sub (toks, s + k)))
        val ws = if List.length ws > 12 then List.take (ws, 12) @ ["..."] else ws
    in "`" ^ String.concatWith " " ws ^ "` (" ^ Int.toString s ^ "-" ^ Int.toString e ^ ")" end

  (* ---- the run ---- *)
  fun readFile (path : string) : string =
    let val ins = TextIO.openIn path val text = TextIO.inputAll ins in TextIO.closeIn ins; text end

  fun now () = Time.toReal (Time.now ()) * 1000.0
  fun fmt1 x = Real.fmt (StringCvt.FIX (SOME 1)) x

  (* parse the files under the self-specification's grammar (loaded), then load them with the loader and compare *)
  fun run {files : string list, report : bool, count : bool, print : string -> unit, eprint : string -> unit} : bool =
    let
      val s = setup ()
      val summary = G.summary ()
      (* the tree of a file; the structures are read from it after the loader has the file's declarations (symsOf) *)
      fun parseFile (file : string) : ((stok vector * E.tree) * string) option =
        let
          val t0 = now ()
          val text = readFile file handle IO.Io _ => raise SelfParse ("cannot read " ^ file)
          val toks = lexFile (#reserved s, text)
          val n = Vector.length toks
          val () = if report then print (file ^ ": " ^ Int.toString n ^ " tokens; " ^ summary ^ "\n") else ()
          fun stage active = let val p = parseWith (s, toks, active) in (p, countOf p) end
          val final =
            if report then
              let val (p0, c0) = stage []
                  val () = print ("  grammar: " ^ E.showC c0 ^ "\n")
              in #1 (List.foldl (fn (k, ((p, c), active)) =>
                                    let val active' = active @ [k]
                                        val (p', c') = stage active'
                                    in print ("  + " ^ k ^ ": " ^ E.showC c' ^ (if c' <> c then "  (applied)" else "") ^ "\n"); ((p', c'), active') end)
                                 ((p0, c0), []) (#kinds s))
              end
            else stage (#kinds s)
          val (p, c) = final
          val () = if report then print ("  trees after every filter: " ^ E.showC c ^ "\n") else ()
          val ms = now () - t0
          val result =
            if c = 0 then
              let val k = E.furthest (#chart p)
                  val at = if k < n then showTok (Vector.sub (toks, k)) else "<end of file>"
              in SOME (NONE, "no parse: the chart stops at line " ^ Int.toString (lineAt (toks, k)) ^ " at " ^ at) end
            else if c <> 1 then
              (case (treeOf (s, p, 0), treeOf (s, p, 1)) of
                 (SOME a, SOME b) =>
                   (case diffNodes (a, b) of
                      SOME (E.Node (p1, s1, e1, _), E.Node (p2, s2, e2, _), parent) =>
                        SOME (NONE, E.showC c ^ " trees after every filter; two differ at line " ^ Int.toString (lineAt (toks, Int.min (s1, s2))) ^ ": " ^
                                    G.nameOf p1 ^ " [" ^ Int.toString p1 ^ "] over " ^ spanText (toks, s1, e1) ^ " against " ^
                                    G.nameOf p2 ^ " [" ^ Int.toString p2 ^ "] over " ^ spanText (toks, s2, e2) ^ " under " ^ parent)
                    | SOME (x, y, parent) => SOME (NONE, E.showC c ^ " trees after every filter; two differ at line " ^ Int.toString (lineAt (toks, Int.min (startOf x, startOf y))) ^ " under " ^ parent)
                    | NONE => SOME (NONE, E.showC c ^ " trees after every filter (they compare equal)"))
               | _ => SOME (NONE, E.showC c ^ " trees after every filter"))
            else (case treeOf (s, p, 0) of
                    SOME t => (if report then List.app (fn code => (case List.find (fn (c', _, _) => c' = code) cases of SOME (_, what, by) => print ("  " ^ code ^ " " ^ what ^ " -> " ^ by ^ "\n") | NONE => ())) (exhibits (toks, t)) else ();
                               SOME (SOME (toks, t), ""))
                  | NONE => SOME (NONE, "no tree"))
          val () = if count then eprint ("self-parse: " ^ file ^ ": " ^ Int.toString n ^ " tokens, " ^ E.showC c ^ " trees, " ^ fmt1 ms ^ " ms\n") else ()
        in
          case result of
            SOME (SOME d, _) => SOME (d, "")
          | SOME (NONE, m) => (print ("self-parse: " ^ file ^ ": " ^ m ^ "\n"); NONE)
          | NONE => NONE
        end
      val parsed = List.map parseFile files
    in
      if List.exists (fn r => not (isSome r)) parsed then false
      else
        let
          val trees = List.map (fn r => #1 (valOf r)) parsed
          val () = P.reset ()
          val t0 = now ()
          val () = P.loadFiles files handle P.Parse m => raise SelfParse ("the loader failed on the files: " ^ m)
          val () = if count then eprint ("self-parse: the loader: " ^ fmt1 (now () - t0) ^ " ms, " ^ Int.toString (List.length (!P.warnings)) ^ " warnings\n") else ()
          val ds = ListPair.map (fn (file, (toks, t)) => dataOf (file, toks, t)) (files, trees)
          val loaderSections = List.map (fn f => (f, List.map #kw (P.sections (f, readFile f)))) files
        in
          case compare (ds, loaderSections) of
            NONE => (List.app (fn f => print ("self-parse: " ^ f ^ ": agree\n")) files; true)
          | SOME (file, m) => (print ("self-parse: " ^ file ^ ": differ: " ^ m ^ "\n"); false)
        end
    end
    handle SelfParse m => (print ("self-parse: " ^ m ^ "\n"); false)
end
