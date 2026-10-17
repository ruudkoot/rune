(* texnames.sml -- the name map of the document backend (spec/doc/names.txt) and the typesetting of the
   specification's tokens in the book's macros (mac.tex of The Definition of Standard ML (Revised), read by
   path; own.tex for what it lacks).  A token of the rule text, of a grammar or objects line, of a derived form
   or of a basis entry becomes the LaTeX the map gives it, by the context it stands in: a phrase (keywords and
   symbols in typewriter, the metavariables italic), a semantic object (the operators and relations of 4.2-4.9),
   an object figure (the class names), the initial basis (type schemes as Appendix C writes them).  A symbol with
   no line in the map is an error naming it, except in the prose contexts (the bodies of defines, the APPLY cases),
   where a word the map lacks is set as text.  This file also reimplements spec/doc/book-live.pl, the filter that
   selects the 1997 branch of a chapter of the book's sources, for the --book-prose switch (latex.sml). *)
structure TexNames =
struct
  structure P = RsParse
  open Rules
  exception Tex of string
  fun fail s = raise Tex s

  datatype tok = datatype P.tok

  (* ---------- the map ---------- *)
  type entry = {kind : string, name : string, latex : string, where_ : string}
  val entries : entry list ref = ref []
  val mapPath = ref ""

  fun load (path : string) =
    let val text = P.readFile path handle IO.Io _ => fail ("latex: cannot read the name map " ^ path)
        val lines = String.fields (fn c => c = #"\n") text
        fun entryOf l =
          if l = "" orelse String.sub (l, 0) = #"#" then NONE
          else (case String.fields (fn c => c = #"\t") l of
                  k :: n :: lx :: rest => SOME {kind = k, name = n, latex = lx, where_ = (case rest of w :: _ => w | [] => "")}
                | _ => NONE)
    in entries := List.mapPartial entryOf lines; mapPath := path end

  fun find (kinds : string list, name : string) : entry option =
    let fun go [] = NONE
          | go (k :: ks) = (case List.find (fn e => #kind e = k andalso #name e = name) (!entries) of SOME e => SOME e | NONE => go ks)
    in go kinds end

  (* an entry set as words (`text` in the map, or one of the \hbox{$X$ ...} shapes the backend lays out itself) *)
  fun isText (e : entry) =
    (#where_ e = "text" andalso not (String.isPrefix "\\" (#latex e)) andalso not (String.isPrefix "{" (#latex e)))
    orelse String.isPrefix "\\hbox{$" (#latex e) orelse String.isPrefix "\\mbox{$" (#latex e)
  fun textOf (e : entry) = if String.isPrefix "\\" (#latex e) then #name e else #latex e

  (* the lookup orders of the contexts *)
  val phraseKinds = ["class", "idclass", "metavar", "const", "object", "idclassname", "basis"]
  val objectKinds = ["rel", "status", "metavar", "op", "const", "object", "idclass", "class", "idclassname", "pclassname", "basis", "glue", "symbol"]
  val figureKinds = ["object", "pclassname", "idclassname", "metavar", "status", "rel", "op", "const", "class", "idclass", "basis", "glue", "symbol"]
  val defineKinds = ["metavar", "status", "op", "rel", "const", "object", "idclass", "class", "idclassname", "pclassname", "basis", "glue", "symbol"]
  val basisKinds = ["basis", "const", "status", "metavar", "rel", "op", "object", "idclass", "class", "idclassname", "glue", "symbol"]

  (* ---------- decorated names ---------- *)
  (* tau' to \tau', VE1 -> \VE_{1}, taui -> \tau_{i}, atpat1n -> \atpat_{1n}, tau^(k) -> \tau^{(k)}, B_STAT^(1) -> \Bstat^{(1)},
     v'/p/FAIL -> \V'/\p/\FAIL: the map's `deco` lines.  NONE when no line of the map fits the base name. *)
  fun stripSuffix (s, suf) = if String.isSuffix suf s andalso String.size s > String.size suf then SOME (String.substring (s, 0, String.size s - String.size suf)) else NONE
  fun decorateOpt (kinds : string list, n : string) : (string * entry) option =
    case find (kinds, n) of
      SOME e => SOME (#latex e, e)
    | NONE =>
        if String.isSubstring "/" n andalso not (String.isPrefix "/" n) andalso not (String.isSuffix "/" n) then
          let val parts = List.map (fn p => decorateOpt (kinds, p)) (String.fields (fn c => c = #"/") n)
          in if List.all isSome parts then SOME (String.concatWith "/" (List.map (#1 o valOf) parts), #2 (valOf (List.hd parts))) else NONE end
        else
          let
            val (core, sup) = (case stripSuffix (n, "^(k)") of SOME c => (c, "^{(k)}")
                               | NONE => (case stripSuffix (n, "^(1)") of SOME c => (c, "^{(1)}") | NONE => (n, "")))
            fun primes (s, acc) = if String.size s > 1 andalso String.sub (s, String.size s - 1) = #"'" then primes (String.substring (s, 0, String.size s - 1), acc ^ "'") else (s, acc)
            val (core, pr) = primes (core, "")
            fun isIdx c = Char.isDigit c orelse c = #"i" orelse c = #"k" orelse c = #"m" orelse c = #"n"
            (* the shortest index suffix (1 or 2 characters) that leaves a name of the map *)
            fun try k =
              if k > 2 orelse String.size core <= k then NONE
              else let val base = String.substring (core, 0, String.size core - k)
                       val idx = String.extract (core, String.size core - k, NONE)
                   in if List.all isIdx (String.explode idx) then
                        (case find (kinds, base) of SOME e => SOME (#latex e ^ "_{" ^ idx ^ "}" ^ pr ^ sup, e) | NONE => try (k + 1))
                      else NONE
                   end
          in
            case find (kinds, core) of
              SOME e => SOME (#latex e ^ pr ^ sup, e)
            | NONE => if String.isPrefix "'" core then NONE else try 1
          end

  fun decorate (kinds, n, where_) : string * entry =
    case decorateOpt (kinds, n) of SOME x => x | NONE => fail ("latex: no line of " ^ !mapPath ^ " maps the symbol `" ^ n ^ "` (" ^ where_ ^ ")")

  (* ---------- options and premises ---------- *)
  (* the book's option brackets kept as marks: <..> -> Sym "<opt" .. Sym ">opt", <<..>> -> "<<opt" .. ">>opt", the primed option to "'opt";
     a `<` with no closing `>` is the relation \prec and a `>` not closing an option is \succ (rules 52, 53), as the loader reads them *)
  type ltok = P.ltok
  fun bracket (toks : ltok list) : ltok list =
    let
      fun findClose (ts : ltok list, openS, closeS) : (ltok list * ltok list) option =
        let fun go ([], _, _) = NONE
              | go ((t, g) :: rest, depth, acc) =
                  if t = Sym closeS then (if depth = 0 then SOME (List.rev acc, rest) else go (rest, depth - 1, (t, g) :: acc))
                  else if t = Sym openS then go (rest, depth + 1, (t, g) :: acc)
                  else go (rest, depth, (t, g) :: acc)
        in go (ts, 0, []) end
      fun go ([] : ltok list, acc) = List.rev acc
        | go ((Sym "<<", g) :: rest, acc) =
            (case findClose (rest, "<<", ">>") of
               SOME (inner, after) => go (after, (Sym ">>opt", false) :: List.rev (go (inner, [])) @ ((Sym "<<opt", g) :: acc))
             | NONE => go (rest, (Sym "<<", g) :: acc))
        | go ((Sym "<", g) :: rest, acc) =
            (case findClose (rest, "<", ">") of
               SOME (inner, after) =>
                 if inner = [(Id "'", false)] then go (after, (Sym "'opt", g) :: acc)
                 else go (after, (Sym ">opt", false) :: List.rev (go (inner, [])) @ ((Sym "<opt", g) :: acc))
             | NONE => go (rest, (Sym "<", g) :: acc))
        | go (t :: rest, acc) = go (rest, t :: acc)
    in go (toks, []) end

  fun isOptOpen t = t = Sym "<opt" orelse t = Sym "<<opt"
  fun isOptClose t = t = Sym ">opt" orelse t = Sym ">>opt"

  (* a premise line into its premises: split at the gaps (two or more spaces), `(1 <= i <= k)` glued to the premise before it *)
  fun splitPremises (toks : ltok list) : tok list list =
    let
      fun go ([], cur, acc) = List.rev (if List.null cur then acc else List.rev cur :: acc)
        | go ((t, g) :: rest, cur, acc) = if g andalso not (List.null cur) then go (rest, [t], List.rev cur :: acc) else go (rest, t :: cur, acc)
      fun isFamilyMarker ts = (case ts of [Sym "(", Num 1, Sym "<=", Id "i", Sym "<=", Id "k", Sym ")"] => true | _ => false)
      fun glue (p :: q :: rest) = if isFamilyMarker q then glue ((p @ [Id "@family"]) :: rest) else p :: glue (q :: rest)
        | glue l = l
    in glue (go (toks, [], [])) end

  (* ---------- LaTeX text ---------- *)
  fun escapeText (s : string) : string =
    String.translate (fn #"\\" => "\\textbackslash{}" | #"{" => "\\{" | #"}" => "\\}" | #"$" => "\\$" | #"&" => "\\&" | #"#" => "\\#"
                       | #"_" => "\\_" | #"%" => "\\%" | #"~" => "\\textasciitilde{}" | #"^" => "\\^{}" | #"<" => "\\textless{}"
                       | #">" => "\\textgreater{}" | #"|" => "\\textbar{}" | #"\"" => "\\char34{}" | c => String.str c) s
  (* the argument of \ml{..}: typewriter, the specials escaped *)
  fun escapeTt (s : string) : string =
    String.translate (fn #"\\" => "\\char'134{}" | #"{" => "\\char'173{}" | #"}" => "\\char'175{}" | #"$" => "\\$" | #"&" => "\\&" | #"#" => "\\#"
                       | #"_" => "\\_" | #"%" => "\\%" | #"~" => "\\char'176{}" | #"^" => "\\char'136{}" | #"\"" => "\\char'042{}" | c => String.str c) s
  fun ml s = "\\ml{" ^ escapeTt s ^ "}"

  (* ---------- the phrase context: keywords, symbols, metavariables, in an \mbox ---------- *)
  fun phraseSym (s : string) : string =
    case s of
      "<opt" => "$\\langle$" | ">opt" => "$\\rangle$" | "<<opt" => "$\\langle\\langle$" | ">>opt" => "$\\rangle\\rangle$" | "'opt" => "$\\langle'\\rangle$"
    | "{" => "\\ttlbrace" | "}" => "\\ttrbrace" | "..." => ml "..." | "->" => "\\boxml{->}"
    | _ => (case find (["keyword"], s) of SOME e => #latex e | NONE => ml s)

  (* the tokens of a phrase, each as the map sets it; `...` between two metavariables is the ellipsis of a sequence *)
  fun phraseToks (toks : tok list, where_ : string) : string list =
    let (* `...` is the wildcard of a record (alone, or before the closing brace); elsewhere the ellipsis of a sequence *)
        fun go [] = []
          | go (Sym "..." :: rest) = (case rest of Sym "}" :: _ => ml "..." | _ => "$\\cdots$") :: go rest
          | go (Id n :: rest) =
              (case find (["keyword", "symbol"], n) of
                 SOME e => #latex e :: go rest
               | NONE => let val (lx, e) = decorate (phraseKinds, n, where_)
                         in (if isText e then textOf e else "$" ^ lx ^ "$") :: go rest end)
          | go (Sym s :: rest) = phraseSym s :: go rest
          | go (Num k :: rest) = ml (Int.toString k) :: go rest
          | go (Quote q :: rest) = escapeText q :: go rest
    in go toks end
  fun phraseText (toks, where_) = String.concatWith "\\ " (phraseToks (toks, where_))
  (* a phrase of a judgement: the book's per-production macros are an \mbox of the tokens; a bare metavariable is itself *)
  fun phrase (toks : tok list, where_ : string) : string =
    case toks of
      [] => "\\mbox{}"
    | [Sym "..."] => "\\mbox{" ^ ml "..." ^ "}"
    | [Id n] => (case find (["keyword", "symbol"], n) of SOME e => "\\mbox{" ^ #latex e ^ "}" | NONE => #1 (decorate (phraseKinds, n, where_)))
    | _ => "\\mbox{" ^ phraseText (toks, where_) ^ "}"

  (* ---------- the object context: semantic objects, operators, relations, side conditions ---------- *)
  datatype piece = M of string | Tx of string

  fun isInjClass c = isSome (find (["object"], c)) andalso Char.isUpper (String.sub (c, 0))

  fun objSym (s : string, depth : int) : string =
    case s of
      "=" => "=" | "<>" => "\\neq" | ">" => "\\succ" | "<" => "\\prec" | ">=" => "\\geq" | "<=" => "\\leq" | "|->" => "\\mapsto"
    | "(+)" => "\\oplus" | "+" => "+" | "-" => "-" | "->" => "\\rightarrow" | "*" => "\\times" | "\\" => "\\setminus"
    | "{" => "\\{" | "}" => "\\}" | "(" => "(" | ")" => ")" | "," => "," | "." => "." | ";" => ";" | ":" => ":" | "/" => "/"
    | "[" => "[" | "]" => "]" | "|" => "\\mid" | "..." => (if depth > 0 then "\\ldots" else "\\cdots") | "|>" => "\\downarrow"
    | "^" => "^" | ":=" => "\\mbox{\\tt :=}" | "::" => "\\ml{::}" | "=>" => "\\ra" | "|-" => "\\ts" | "=/=>" => "\\not\\ra"
    | "<opt" => "\\langle" | ">opt" => "\\rangle" | "<<opt" => "\\langle\\langle" | ">>opt" => "\\rangle\\rangle" | "'opt" => "\\langle'\\rangle"
    | "==>" => "\\Longrightarrow" | "#" => "\\ml{\\#}" | "_" => "\\ml{\\_}" | "$" => "\\ml{\\$}" | "~" => "\\NEG" | "!" => "\\,!\\,"
    | _ => fail ("latex: the symbol `" ^ s ^ "` has no rendering")

  (* the pieces of an object expression; a word the map lacks is an error, or text when `lenient` (the prose contexts) *)
  fun objPieces (kinds : string list, lenient : bool, toks : tok list, where_ : string) : piece list =
    let
      fun ident (n, depth) : piece =
        if String.isPrefix "Clos" n then
          let val sub = String.extract (n, 4, NONE)
              val sub = if String.isPrefix "_" sub then String.extract (sub, 1, NONE) else sub
              val inner = if String.isPrefix "{" sub andalso String.isSuffix "}" sub then String.substring (sub, 1, String.size sub - 2) else sub
              val innerTex = if inner = "" then "" else render (go (List.map #1 (P.lexLine inner), depth))
          in M ("{\\rm Clos}_{" ^ innerTex ^ "}") end
        else
          (case decorateOpt (kinds, n) of
             SOME (lx, e) => if isText e then Tx (textOf e) else M lx
           | NONE => if lenient then Tx (escapeText n) else fail ("latex: no line of " ^ !mapPath ^ " maps the symbol `" ^ n ^ "` (" ^ where_ ^ ")"))
      and go ([], _) = []
        | go (Sym "-" :: Id "fin" :: Sym "->" :: r, d) = M "\\stackrel{{\\rm fin}}{\\to}" :: go (r, d)
        | go (Id "well" :: Sym "-" :: Id "formed" :: r, d) = Tx "well-formed" :: go (r, d)
        | go (Id "non" :: Sym "-" :: Id "expansive" :: r, d) = Tx "non-expansive" :: go (r, d)
        | go (Sym "|-" :: Id "STAT" :: r, d) = M "\\tsstat" :: go (r, d)
        | go (Sym "|-" :: Id "DYN" :: r, d) = M "\\tsdyn" :: go (r, d)
        | go (Sym "{" :: Sym "}" :: r, d) = M "\\emptymap" :: go (r, d)
        | go (Id "@emptyset" :: r, d) = M "\\emptyset" :: go (r, d)
        | go (Id "@family" :: r, d) = M "\\ (1\\leq i\\leq k)" :: go (r, d)
        | go (Id "in" :: (r as Id c :: _), d) = (if isInjClass c then M "\\ \\In\\ " else M "\\in") :: go (r, d)
        | go (Id "in" :: r, d) = M "\\in" :: go (r, d)
        | go (Id "of" :: r, d) = M "\\mathbin{\\rm of}" :: go (r, d)
        | go (Id n :: r, d) = ident (n, d) :: go (r, d)
        | go (Sym s :: r, d) = M (objSym (s, d)) :: go (r, if s = "{" then d + 1 else if s = "}" then Int.max (0, d - 1) else d)
        | go (Num k :: r, d) = M (Int.toString k) :: go (r, d)
        | go (Quote q :: r, d) = Tx (escapeText q) :: go (r, d)
      (* a run of mathematics is one string; letters are kept apart *)
      and render (ps : piece list) : string =
        let fun joinM (a, b) = if a <> "" andalso b <> "" andalso Char.isAlpha (String.sub (a, String.size a - 1)) andalso Char.isAlpha (String.sub (b, 0)) then a ^ " " ^ b else a ^ b
            fun math [] = "" | math (x :: xs) = joinM (x, math xs)
            val hasText = List.exists (fn Tx _ => true | _ => false) ps
            fun segs ([], cur, acc) = List.rev (if List.null cur then acc else cur :: acc)
              | segs (M x :: rest, cur, acc) = (case cur of Tx _ :: _ => segs (rest, [M x], cur :: acc) | _ => segs (rest, M x :: cur, acc))
              | segs (Tx x :: rest, cur, acc) = (case cur of M _ :: _ => segs (rest, [Tx x], cur :: acc) | _ => segs (rest, Tx x :: cur, acc))
            val ss = List.map List.rev (segs (ps, [], []))
            fun seg s = (case s of Tx _ :: _ => String.concatWith " " (List.map (fn Tx x => x | M x => x) s) | _ => "$" ^ math (List.map (fn M x => x | Tx x => x) s) ^ "$")
        in if hasText then "\\hbox{" ^ String.concatWith " " (List.map seg ss) ^ "}" else math (List.map (fn M x => x | Tx x => x) ps) end
    in go (toks, 0) end

  fun objRender (kinds, lenient, toks, where_) : string =
    let val ps = objPieces (kinds, lenient, toks, where_)
        (* a comma between words is a word *)
        fun fix (Tx a :: M "," :: rest) = Tx (a ^ ",") :: fix rest | fix (x :: rest) = x :: fix rest | fix [] = []
        val ps = fix ps
        fun joinM (a, b) = if a <> "" andalso b <> "" andalso Char.isAlpha (String.sub (a, String.size a - 1)) andalso Char.isAlpha (String.sub (b, 0)) then a ^ " " ^ b else a ^ b
        fun math [] = "" | math (x :: xs) = joinM (x, math xs)
        val hasText = List.exists (fn Tx _ => true | _ => false) ps
        fun segs ([], cur, acc) = List.rev (if List.null cur then acc else cur :: acc)
          | segs (M x :: rest, cur, acc) = (case cur of Tx _ :: _ => segs (rest, [M x], cur :: acc) | _ => segs (rest, M x :: cur, acc))
          | segs (Tx x :: rest, cur, acc) = (case cur of M _ :: _ => segs (rest, [Tx x], cur :: acc) | _ => segs (rest, Tx x :: cur, acc))
        val ss = List.map List.rev (segs (ps, [], []))
        fun seg s = (case s of Tx _ :: _ => String.concatWith " " (List.map (fn Tx x => x | M x => x) s) | _ => "$" ^ math (List.map (fn M x => x | Tx x => x) s) ^ "$")
    in if hasText then "\\hbox{" ^ String.concatWith " " (List.map seg ss) ^ "}" else math (List.map (fn M x => x | Tx x => x) ps) end

  (* a side condition: `= {}` at its end is the empty set, not the empty map *)
  fun sideCondition (toks : tok list, where_ : string) : string =
    let fun rewrite (Sym "=" :: Sym "{" :: Sym "}" :: rest) = if List.null rest orelse isOptClose (List.hd rest) then Sym "=" :: Id "@emptyset" :: rewrite rest else Sym "=" :: Sym "{" :: Sym "}" :: rewrite rest
          | rewrite (t :: rest) = t :: rewrite rest
          | rewrite [] = []
    in objRender (objectKinds, false, rewrite toks, where_) end

  (* a judgement: inputs \ts phrase \ra outputs, the options around it kept, |-STAT and |-DYN, the crossed arrow of rule 187 *)
  fun judgement (toks : tok list, where_ : string) : string =
    let
      fun takeOpen (t :: rest, acc) = if isOptOpen t then takeOpen (rest, acc @ [objSym (case t of Sym s => s | _ => "", 0)]) else (acc, t :: rest)
        | takeOpen ([], acc) = (acc, [])
      val (lead, toks) = takeOpen (toks, [])
      fun takeClose ([], acc) = (acc, [])
        | takeClose (ts, acc) = let val l = List.last ts in if isOptClose l then takeClose (List.take (ts, List.length ts - 1), objSym (case l of Sym s => s | _ => "", 0) :: acc) else (acc, ts) end
      val (trail, toks) = takeClose (toks, [])
      fun splitAt ([], _) = ([], [])
        | splitAt (t :: rest, sep) = if t = sep then ([], rest) else let val (a, b) = splitAt (rest, sep) in (t :: a, b) end
      val (l, r) = if List.exists (fn t => t = Sym "|-") toks then splitAt (toks, Sym "|-") else fail ("latex: no turnstile in the judgement " ^ String.concatWith " " (List.map P.tokText toks) ^ " (" ^ where_ ^ ")")
      val (turn, r) = (case r of Id "STAT" :: r' => ("\\tsstat", r') | Id "DYN" :: r' => ("\\tsdyn", r') | _ => ("\\ts", r))
      val neg = not (List.null r) andalso List.last r = Sym "=/=>"
      val r = if neg then List.take (r, List.length r - 1) else r
      (* the phrase ends at the last => (a match rule's own => is inside it) *)
      fun lastArrow (ts, i, found) = (case ts of [] => found | t :: rest => lastArrow (rest, i + 1, if t = Sym "=>" then SOME i else found))
      val (ph, outs) = if neg then (r, []) else (case lastArrow (r, 0, NONE) of SOME i => (List.take (r, i), List.drop (r, i + 1)) | NONE => fail ("latex: no arrow in the judgement " ^ String.concatWith " " (List.map P.tokText toks) ^ " (" ^ where_ ^ ")"))
      val ins = objRender (objectKinds, false, l, where_)
      val outsT = objRender (objectKinds, false, outs, where_)
    in
      String.concat lead ^ " " ^ ins ^ turn ^ " " ^ phrase (ph, where_) ^ (if neg then "\\not\\ra" else "\\ra " ^ outsT) ^ String.concat trail
    end

  fun isJudgement (toks : tok list) = List.exists (fn t => t = Sym "|-") toks

  fun premise (toks : tok list, where_ : string) : string =
    if isJudgement toks then
      let val fam = not (List.null toks) andalso List.last toks = Id "@family"
          val toks = if fam then List.take (toks, List.length toks - 1) else toks
      in judgement (toks, where_) ^ (if fam then "\\ (1\\leq i\\leq k)" else "") end
    else sideCondition (toks, where_)

  (* ---------- the basis context: type schemes and values as Appendix C writes them ---------- *)
  fun basisName (n : string) : string =
    (case find (["basis", "const"], n) of
       SOME e => #latex e
     | NONE => if List.all (fn c => Char.isAlphaNum c orelse c = #"_" orelse c = #"'" orelse c = #".") (String.explode n) then ml n else "\\boxml{" ^ escapeTt n ^ "}")
  fun basisToks (toks : tok list, where_ : string) : string =
    let
      fun go [] = []
        | go (Id n :: r) =
            (case n of
               "forall" => "\\forall" | "Lambda" => "\\Lambda" | "union" => "\\cup"
             | _ => (case decorateOpt (basisKinds, n) of
                       SOME (lx, e) => if isText e then "\\mbox{\\rm " ^ textOf e ^ "}" else lx
                     | NONE => "\\mbox{\\rm " ^ escapeText n ^ "}")) :: go r
        | go (Sym s :: r) =
            (case s of
               "*" => "\\ast" | "->" => "\\to" | "|->" => "\\mapsto" | "{" => "\\{" | "}" => "\\}" | ">=" => "\\supseteq"
             | "::" => "\\boxml{::}" | ":=" => "\\boxml{:=}" | "=" => "=" | "." => ".\\ " | "~" => "\\NEG" | "|" => "\\mid" | "..." => "\\ldots"
             | "<" => "<" | ">" => ">" | "<=" => "\\leq" | "+" => "+" | "-" => "-" | "/" => "/" | "[" => "[" | "]" => "]"
             | _ => objSym (s, 0)) :: go r
        | go (Num k :: r) = Int.toString k :: go r
        | go (Quote q :: r) = ("\\mbox{\\rm " ^ escapeText q ^ "}") :: go r
      fun joinM (a, b) = if a <> "" andalso b <> "" andalso Char.isAlpha (String.sub (a, String.size a - 1)) andalso Char.isAlpha (String.sub (b, 0)) then a ^ " " ^ b else a ^ b
      fun cat [] = "" | cat (x :: xs) = joinM (x, cat xs)
    in cat (go toks) end

  (* ---------- the book's sources: the 1997 branch of a chapter (book-live.pl) ---------- *)
  (* The dead branches of \replacement{flag}{old}{new} (the new one is live), \adhocreplacementl and
     \adhocreplacementtexl (four arguments, the last live), \insertion (two, the second live), \adhocinsertion
     (three, the third live), the arguments of \deletion, \adhocdeletion, \note and \ignore, and the % comments
     are blanked to spaces, newlines kept, so that every line number of the result is the source's. *)
  fun bookLive (s : string) : string =
    let
      val n = String.size s
      val out = CharArray.tabulate (n, fn i => String.sub (s, i))
      fun sub i = String.sub (s, i)
      fun blank (a, b) = let fun go i = if i >= b then () else (if sub i = #"\n" then () else CharArray.update (out, i, #" "); go (i + 1)) in go a end
      fun group i =    (* i at `{': the index after the matching `}' *)
        let fun go (j, d) =
              if j >= n then n
              else (case sub j of
                      #"\\" => go (j + 2, d)
                    | #"%" => let fun eol k = if k >= n orelse sub k = #"\n" then k else eol (k + 1) in go (eol j, d) end
                    | #"{" => go (j + 1, d + 1)
                    | #"}" => if d = 1 then j + 1 else go (j + 1, d - 1)
                    | _ => go (j + 1, d))
        in go (i, 0) end
      fun skipws i = if i < n andalso Char.isSpace (sub i) then skipws (i + 1) else i
      val macros = [("replacement", 3, 2), ("adhocreplacementl", 4, 3), ("adhocreplacementtexl", 4, 3), ("insertion", 2, 1), ("adhocinsertion", 3, 2),
                    ("deletion", 2, ~1), ("adhocdeletion", 3, ~1), ("note", 2, ~1), ("ignore", 1, ~1)]
      fun walk (a, b) =
        let fun go i =
              if i >= b then ()
              else (case sub i of
                      #"%" => let fun eol k = if k >= b orelse sub k = #"\n" then k else eol (k + 1) val j = eol i in blank (i, j); go j end
                    | #"\\" =>
                        let fun name (j, acc) = if j < b andalso Char.isAlpha (sub j) then name (j + 1, acc ^ String.str (sub j)) else (j, acc)
                            val (j, nm) = name (i + 1, "")
                        in
                          case List.find (fn (m, _, _) => m = nm) macros of
                            SOME (_, k, live) =>
                              if nm <> "" andalso skipws j < n andalso sub (skipws j) = #"{" then
                                let fun groups (p, t, acc) = if t = k then SOME (List.rev acc) else let val p = skipws p in if p < n andalso sub p = #"{" then groups (group p, t + 1, (p, group p) :: acc) else NONE end
                                in case groups (j, 0, []) of
                                     SOME gs =>
                                       (blank (i, #1 (List.hd gs));
                                        List.app (fn (t, (p0, q0)) => if t = live then (CharArray.update (out, p0, #" "); CharArray.update (out, q0 - 1, #" "); walk (p0 + 1, q0 - 1)) else blank (p0, q0))
                                                 (ListPair.zip (List.tabulate (k, fn t => t), gs));
                                        go (#2 (List.last gs)))
                                   | NONE => go (if j > i + 1 then j else i + 2)
                                end
                              else go (if j > i + 1 then j else i + 2)
                          | NONE => go (if j > i + 1 then j else i + 2)
                        end
                    | _ => go (i + 1))
        in go a end
    in walk (0, n); CharArray.vector out end

  (* lines from..to of the live text (1-based; to = 0: to the next blank line); a first line that holds \end{equation}
     starts after it (the book writes \comment on the same line in two places) *)
  fun pullLines (live : string, from : int, to : int) : string =
    let
      val lines = Vector.fromList (String.fields (fn c => c = #"\n") live)
      fun line i = if i >= 1 andalso i <= Vector.length lines then Vector.sub (lines, i - 1) else ""
      fun isBlank l = List.all Char.isSpace (String.explode l)
      fun upto i = if i > Vector.length lines orelse (i > from andalso isBlank (line i)) then i - 1 else upto (i + 1)
      val to = if to = 0 then upto from else to
      fun first l =
        let val key = "\\end{equation}"
            fun findKey i = if i + String.size key > String.size l then NONE else if String.substring (l, i, String.size key) = key then SOME i else findKey (i + 1)
        in case findKey 0 of SOME i => String.extract (l, i + String.size key, NONE) | NONE => l end
      val ls = List.tabulate (to - from + 1, fn i => let val l = line (from + i) in if i = 0 then first l else l end)
    in String.concatWith "\n" ls end
end
