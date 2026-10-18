(* rsparse.sml -- the loader for the runespec surface language (docs/spec.md):
   the sections of spec/sml97/core.rs and the files that extend it.  Several
   files may be loaded; their sections accumulate and the passes run once over
   all of them.  The files are layers (D12, docs/spec.md "Layers"): the files
   whose header is `spec X` form the base, a file `spec Y extends X` is a layer
   over the files before it.  A layer adds; it replaces a reading of a name
   already declared, or a rule whose header says `rule N replaces "name"`;
   what it added and replaced is logged per layer for --check-spec and
   --layers (the Deviations table of M10). *)
structure RsParse =
struct
  open Term Rules

  exception Parse of string
  fun fail s = raise Parse s

  (* ---------- comments ---------- *)
  fun stripComments (s : string) : string =
    let
      val n = String.size s
      fun go (i, depth, acc) =
        if i >= n then String.implode (List.rev acc)
        else if i + 1 < n andalso String.sub (s, i) = #"(" andalso String.sub (s, i + 1) = #"*" then go (i + 2, depth + 1, acc)
        else if depth > 0 andalso i + 1 < n andalso String.sub (s, i) = #"*" andalso String.sub (s, i + 1) = #")" then go (i + 2, depth - 1, acc)
        else if depth > 0 then go (i + 1, depth, if String.sub (s, i) = #"\n" then #"\n" :: acc else acc)
        else go (i + 1, depth, String.sub (s, i) :: acc)
    in go (0, 0, []) end

  (* ---------- the lexer for rule text ---------- *)
  datatype tok = Id of string | Sym of string | Num of int | Quote of string
  type ltok = tok * bool          (* token, preceded by a gap (two or more spaces / line start) *)

  fun tokText (Id s) = s | tokText (Sym s) = s | tokText (Num n) = Int.toString n | tokText (Quote s) = "\"" ^ s ^ "\""

  val syms4 = ["=/=>"]                  (* the book's crossed arrow: non-elaboration (rule 187) *)
  val syms3 = ["|->", "(+)", "...", "==>"]
  val syms2 = ["|-", "=>", "->", "|>", "<>", ">=", "<=", ":=", "<<", ">>", "::", ":>"]
  fun isIdStart c = Char.isAlpha c orelse c = #"_" orelse c = #"#" orelse c = #"'"
  fun isIdChar c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'" orelse c = #"."

  fun lexLine (s : string) : ltok list =
    let
      val n = String.size s
      fun sub i = String.sub (s, i)
      fun prefixAt (i, p) = i + String.size p <= n andalso String.substring (s, i, String.size p) = p
      fun go (i, spaces, acc) =
        if i >= n then List.rev acc
        else let val c = sub i in
          if c = #" " orelse c = #"\t" then go (i + 1, spaces + 1, acc)
          else
            let
              val gap = spaces >= 2 orelse (spaces = i)   (* line start counts as a gap *)
              fun push (t, j) = go (j, 0, (t, gap) :: acc)
            in
              if c = #"\"" then
                let fun str j = if j >= n orelse sub j = #"\"" then j else str (j + 1)
                    val j = str (i + 1)
                in push (Quote (String.substring (s, i + 1, j - i - 1)), j + 1) end
              else if Char.isDigit c then
                let fun num j = if j < n andalso Char.isDigit (sub j) then num (j + 1) else j
                    val j = num i
                in push (Num (valOf (Int.fromString (String.substring (s, i, j - i)))), j) end
              else if isIdStart c then
                let
                  fun ident j = if j < n andalso isIdChar (sub j) then ident (j + 1) else j
                  val j0 = ident (i + 1)
                  (* tau^(k) ; B_STAT^(1) ; Clos_{C,valbind} ; VE/FAIL ; v'/p/FAIL *)
                  fun ext j =
                    if prefixAt (j, "^(k)") orelse prefixAt (j, "^(1)") then ext (j + 4)
                    else if j < n andalso sub j = #"{" andalso j > 0 andalso sub (j - 1) = #"_" then
                      let fun close k = if k >= n orelse sub k = #"}" then k + 1 else close (k + 1) in ext (close j) end
                    else if j + 1 < n andalso sub j = #"/" andalso isIdStart (sub (j + 1)) then ext (ident (j + 1))
                    else j
                  val j = ext j0
                  (* a trailing dot is punctuation (strid1.....stridn.x is text, not a token) *)
                  val j = if j > i andalso sub (j - 1) = #"." andalso not (prefixAt (j - 2, "..")) then j - 1 else j
                in push (Id (String.substring (s, i, j - i)), j) end
              else
                (case List.find (fn p => prefixAt (i, p)) syms4 of
                   SOME p => push (Sym p, i + 4)
                 | NONE =>
                (case List.find (fn p => prefixAt (i, p)) syms3 of
                   SOME p => push (Sym p, i + 3)
                 | NONE =>
                   (case List.find (fn p => prefixAt (i, p)) syms2 of
                      SOME p => push (Sym p, i + 2)
                    | NONE => push (Sym (String.str c), i + 1))))
            end
        end
    in go (0, 0, []) end

  (* ---------- sections of a file ---------- *)
  type item = {kw : string, header : string, body : string list, file : string}

  fun sections (file : string, text : string) : item list =
    let
      val lines = String.fields (fn c => c = #"\n") (stripComments text)
      fun isTop l = String.size l > 0 andalso not (Char.isSpace (String.sub (l, 0)))
      fun firstWord l = (case String.tokens Char.isSpace l of w :: _ => w | [] => "")
      fun go ([], cur, acc) = List.rev (finish (cur, acc))
        | go (l :: ls, cur, acc) =
            if isTop l then go (ls, SOME {kw = firstWord l, header = l, body = [], file = file}, finish (cur, acc))
            else (case cur of
                    NONE => go (ls, cur, acc)
                  | SOME {kw, header, body, file} => go (ls, SOME {kw = kw, header = header, body = body @ [l], file = file}, acc))
      and finish (NONE, acc) = acc
        | finish (SOME it, acc) = it :: acc
    in go (lines, NONE, []) end

  (* ---------- the spec being built ---------- *)
  val classOfTbl : (string * string) list ref = ref []       (* metavariable base name -> class, from objects/syntax/grammar *)
  val metaTbl : (string * string) list ref = ref []          (* the `metavars` section: consulted first *)
  val phraseClasses : string list ref = ref []               (* atexp, exp, ... *)
  val funNames : string list ref = ref ["Dom", "Ran", "tynames", "tyvars", "arity", "Rec", "Clos", "Inter", "type", "val", "APPLY", "nonexpansive", "skeleton"]
  val constNames : string list ref = ref []                  (* Match, Bind, exn *)
  val reservedWords : string list ref = ref []
  val syntaxClasses : string list ref = ref []               (* the classes the `class` lines of the syntax sections declare: lexical classes (M12) *)
  val literalIds = ["ref", "nil", "true", "false", "it", "="]  (* identifiers of the language that rule text names *)
  val prods : production list ref = ref []
  val judgs : jdecl list ref = ref []
  val rules : rule list ref = ref []
  val readings : reading list ref = ref []
  val replaced : (string * reading * reading) list ref = ref []     (* a layer's replaced readings: the layer, the reading replaced, the one that replaces it (--deviations) *)
  val restrictions : restriction list ref = ref []
  val derived : derivedForm list ref = ref []
  val parsing : parsingLine list ref = ref []                (* the `parsing` section: what the reference parser reads beyond the grammar *)
  val defines : defineDecl list ref = ref []
  val basis : basisEntry list ref = ref []
  val conventions : string list ref = ref []
  val fixityLines : string list ref = ref []
  val modes : (string * string list) list ref = ref []
  val premTable : (term * string * bool * string) list ref = ref []   (* pattern, kind text, after, the pattern's text *)
  val recursiveTable : (term * string * string * string) list ref = ref []   (* premise pattern, metavar, policy, the pattern's text *)
  val equalityLines : string list ref = ref []                      (* execution: `equality CLASS by METHOD`, the text after the keyword; nothing reads them *)
  val stateClass = ref "State"
  val exempt : string list ref = ref []        (* convention packets ... except rule L: the rules' labels *)
  val tailDeclared : string list ref = ref []  (* execution: `tail rule L`, the rules run under the tail-call schema (D7), by label *)
  val curSem = ref "static"
  val warnings : string list ref = ref []
  val modeViolations : string list ref = ref []
  val specNames : string list ref = ref []                   (* spec headers, in load order *)
  val files : string list ref = ref []
  val textSections : (string * string) list ref = ref []     (* syntax/objects/define/derived/fixity bodies kept as text *)
  val objectSections : (string * string) list ref = ref []   (* the objects sections with the semantics each is under, in order (the prover backends) *)
  val curRule = ref ""                                       (* the rule being parsed, for the warnings *)

  (* ---------- layers (D12) ---------- *)
  (* a layer: its name (the spec header's), the layer it extends ("" for the base), its files, and its log of what it
     added and replaced: (kind, old, new) with kind "adds", "reading" or "rule"; old is the replaced item, new the item
     of the layer (for an addition, old is the item and new its file) *)
  type layer = {name : string, base : string, files : string list ref, log : (string * string * string) list ref}
  val layers : layer list ref = ref []
  val curLayer = ref ""                                      (* the layer of the item being parsed *)
  val layerOfFile : (string * string) list ref = ref []
  fun findLayer n = List.find (fn l => #name l = n) (!layers)
  fun isBase () = (case findLayer (!curLayer) of SOME l => #base l = "" | NONE => true)
  fun logLayer (kind, old, new) =
    if isBase () then () else (case findLayer (!curLayer) of SOME l => #log l := !(#log l) @ [(kind, old, new)] | NONE => ())
  fun curFile () = (case List.find (fn (_, l) => l = !curLayer) (List.rev (!layerOfFile)) of SOME (f, _) => f | NONE => "")
  fun logAdd what = logLayer ("adds", what, curFile ())
  val ruleLayer : (string * string) list ref = ref []        (* rule label -> the layer that declared it *)

  fun warn s = warnings := s :: !warnings
  fun warnRule s = warn (if !curRule = "" then s else !curRule ^ ": " ^ s)

  fun lookupClass (tbl : (string * string) list, b : string) =
    case List.find (fn (m, _) => m = b) tbl of SOME (_, c) => c | NONE => ""
  (* the class of a metavariable: `metavars` first, then the objects/syntax/grammar declarations; an undeclared name
     ending in n whose prefix is declared is the n-th of a sequence (longstridn, En, tyn) *)
  fun classOf (n : string) : string =
    let val b = baseName n
        val c = (case lookupClass (!metaTbl, b) of "" => lookupClass (!classOfTbl, b) | c => c)
    in if c <> "" then c
       else if String.size b > 1 andalso String.sub (b, String.size b - 1) = #"n" then
         let val b' = String.substring (b, 0, String.size b - 1)
         in case lookupClass (!metaTbl, b') of "" => lookupClass (!classOfTbl, b') | c' => c' end
       else ""
    end
  fun isMetavar n = classOf n <> ""
  fun isPhraseClass c = List.exists (fn p => p = c) (!phraseClasses)
  fun isIdClass c = List.exists (fn x => x = c) ["VId", "LongVId", "Lab", "TyCon", "TyVar", "StrId", "FunId", "LongTyCon", "LongStrId", "SCon", "SigId"]
  (* a lexical class: an identifier class of the book, or a class a `syntax` section declares with `class m : C` (the
     self-specification's word, num, string, sym, kw and the layout tokens; M12); its metavariable is a terminal class
     of a production, as vid or scon is *)
  fun isLexClass c = isIdClass c orelse List.exists (fn x => x = c) (!syntaxClasses)
  fun isReserved s = List.exists (fn w => w = s) (!reservedWords)
  fun isLiteral s = isReserved s orelse List.exists (fn w => w = s) literalIds orelse String.isPrefix "'" s
  (* memoised: the engine asks for the sorts of a metavariable name at every rule application (the tables are fixed once loaded) *)
  val sortsMemo : int StringMap.map ref = ref StringMap.empty
  fun sortsOfMeta (n : string) : int =          (* the id of the sort set (SpecUnify.sortId) *)
    case StringMap.find (!sortsMemo, n) of
      SOME s => s
    | NONE =>
        let val s = SpecUnify.sortId (if isVector n then ["Typevec"]
                                      else List.map (fn p => let val c = classOf p in if c = "" then p else c end) (unionParts n))
        in sortsMemo := StringMap.insert (!sortsMemo, n, s); s end

  fun declareClass (metav, cls) = (classOfTbl := (metav, cls) :: !classOfTbl; sortsMemo := StringMap.empty)
  fun declareMeta (metav, cls) = (metaTbl := (metav, cls) :: !metaTbl; sortsMemo := StringMap.empty)

  (* ---------- syntax / objects / metavars ---------- *)
  fun parseSyntax (body : string list) =
    let val inReserved = ref false     (* a `reserved` list continues over the indented lines that follow it *)
    in
      List.app (fn l =>
        let val toks = lexLine l
            fun words rest = reservedWords := List.map (fn (t, _) => tokText t) rest @ !reservedWords
            fun go ((Id "class", _) :: rest) = (inReserved := false; go rest)
              | go ((Id "reserved", _) :: rest) = (inReserved := true; words rest)
              | go ((Id m, _) :: (Sym ":", _) :: (Id c, _) :: rest) =
                  (inReserved := false; declareClass (m, c);
                   if List.exists (fn x => x = c) (!syntaxClasses) then () else syntaxClasses := c :: !syntaxClasses;
                   logAdd ("syntax " ^ m ^ " : " ^ c); go rest)
              | go (_ :: rest) = go rest
              | go [] = ()
        in
          case toks of
            [] => ()
          | (Id "class", _) :: _ => go toks
          | (Id "reserved", _) :: _ => (logAdd ("syntax " ^ String.concatWith " " (String.tokens Char.isSpace l)); go toks)
          | _ => if !inReserved andalso not (List.exists (fn (Sym "::", _) => true | (Sym ":", _) => true | _ => false) toks) then words toks else (inReserved := false; go toks)
        end) body
    end

  fun parseObjects (body : string list) =
    List.app (fn l =>
      case lexLine l of
        (Id cls, _) :: (Id m, _) :: _ =>
          if Char.isUpper (String.sub (cls, 0)) andalso m <> "with" andalso m <> "=" then (declareClass (m, cls); logAdd ("objects " ^ String.concatWith " " (String.tokens Char.isSpace l))) else ()
      | (Id cls, _) :: _ => if cls = "FAIL" then declareClass ("FAIL", "FAIL") else ()
      | _ => ()) body

  fun parseMetavars (body : string list) =
    List.app (fn l =>
      let fun go ((Id m, _) :: (Sym ":", _) :: (Id c, _) :: rest) = (declareMeta (m, c); logAdd ("metavars " ^ m ^ " : " ^ c); go rest)
            | go (_ :: rest) = go rest
            | go [] = ()
      in go (lexLine l) end) body

  fun parseDefine (it : item) =
    let
      val header = #header it
      val toks = lexLine header
      val isBuiltin = List.exists (fn (Id "builtin", _) => true | _ => false) toks
      val head = (case toks of (Id "define", _) :: rest => String.concatWith " " (List.map (fn (t, _) => tokText t) (List.filter (fn (Id "builtin", _) => false | _ => true) rest)) | _ => header)
      val _ = defines := !defines @ [{head = head, builtin = isBuiltin, text = String.concatWith "\n" (header :: #body it)}]
      val _ = logAdd ("define " ^ head)
    in
      case toks of
        (Id "define", _) :: (Id f, _) :: rest =>
          if isMetavar f then ()      (* C(longvid), T of C, sigma > tau, ... : operators on metavariables *)
          else
            let
              (* define Match, Bind : ExName builtin  -> constants *)
              fun consts ((Id g, _) :: (Sym ",", _) :: rest) = g :: consts rest
                | consts ((Id g, _) :: (Sym ":", _) :: _) = [g]
                | consts _ = []
              val cs = consts ((Id f, false) :: rest)
              val isConst = (case rest of (Sym ":", _) :: _ => true | (Sym ",", _) :: _ => true | _ => false)
                            andalso not (List.exists (fn (Sym "(", _) => true | _ => false) rest)
              val f' = if String.isPrefix "Clos_" f then "Clos_" else f
            in
              if isConst andalso not (List.null cs)
              then constNames := cs @ !constNames
              else if List.exists (fn g => g = f') (!funNames) then () else funNames := f' :: !funNames
            end
      | _ => ()
    end

  (* ---------- grammar ---------- *)
  (* an identifier Xn names the n-th X of a sequence *)
  fun nthOf (s : string) : string option =
    if String.size s > 1 andalso String.sub (s, String.size s - 1) = #"n" andalso not (isMetavar s)
    then let val p = String.substring (s, 0, String.size s - 1) in if isMetavar p then SOME (baseName p) else NONE end
    else NONE

  fun parseGrammar (body : string list) =
    let
      val cur = ref ""
      val ops : int list ref = ref []      (* the symbol indices an `<op>` preceded, for the parser *)
      fun symsOf (toks : tok list) : sym list =
        let
          fun go ([], acc, depth) = (List.rev acc, [])
            | go (Sym ">" :: rest, acc, depth) = if depth > 0 then (List.rev acc, rest) else go (rest, T ">" :: acc, depth)
            | go (Sym "<" :: rest, acc, depth) =
                let val (inner, rest') = go (rest, [], depth + 1)
                in if inner = [T "op"] then (if depth = 0 then ops := List.length acc :: !ops else (); go (rest', acc, depth))
                   else go (rest', Opt inner :: acc, depth) end
            | go (Id s :: rest, acc, depth) =
                if isMetavar s andalso (isPhraseClass (classOf s) orelse isLexClass (classOf s) orelse classOf s = "SCon")
                then go (rest, N (baseName s) :: acc, depth)
                else (case nthOf s of
                        SOME b => if isPhraseClass b orelse isLexClass (classOf b) then go (rest, N b :: acc, depth) else go (rest, T s :: acc, depth)
                      | NONE =>
                          (if Char.isAlpha (String.sub (s, 0)) andalso not (isReserved s) andalso not (isMetavar s)
                           then warn ("grammar: undeclared symbol `" ^ s ^ "` in " ^ !cur ^ " read as a terminal") else ();
                           go (rest, T s :: acc, depth)))
            | go (Sym s :: rest, acc, depth) = go (rest, T s :: acc, depth)
            | go (Num n :: rest, acc, depth) = go (rest, T (Int.toString n) :: acc, depth)
            | go (Quote _ :: rest, acc, depth) = go (rest, acc, depth)
          val (ss, _) = go (toks, [], 0)
        in ss end
      fun addAlt (toks : tok list) =
        let val () = ops := []
            val syms = symsOf toks
            val title = (case List.find (fn Quote _ => true | _ => false) toks of SOME (Quote s) => s | _ => "")
        in prods := !prods @ [{cls = !cur, syms = syms, name = prodName (!cur, syms), title = title, ops = List.rev (!ops)}];
           logAdd ("production " ^ prodName (!cur, syms)) end
      (* split a token list at top-level |: one inside an option or inside parentheses is a terminal of the production
         (`match ::= mrule < | match>`; the or-pattern `( pat | orpat )` of spec/ext/orpat.rs) *)
      fun alts (toks : tok list) : tok list list =
        let fun go ([], curT, acc, depth) = List.rev (List.rev curT :: acc)
              | go (Sym "|" :: rest, curT, acc, 0) = go (rest, [], List.rev curT :: acc, 0)
              | go ((t as Sym "<") :: rest, curT, acc, d) = go (rest, t :: curT, acc, d + 1)
              | go ((t as Sym ">") :: rest, curT, acc, d) = go (rest, t :: curT, acc, Int.max (0, d - 1))
              | go ((t as Sym "(") :: rest, curT, acc, d) = go (rest, t :: curT, acc, d + 1)
              | go ((t as Sym ")") :: rest, curT, acc, d) = go (rest, t :: curT, acc, Int.max (0, d - 1))
              | go (t :: rest, curT, acc, d) = go (rest, t :: curT, acc, d)
        in go (toks, [], [], 0) end
    in
      List.app (fn l =>
        let val toks = List.map #1 (lexLine l)
        in case toks of
             [] => ()
           | Id c :: Sym "::" :: Sym "=" :: rest => (cur := c; List.app addAlt (alts rest))
           | Sym "|" :: rest => List.app addAlt (alts rest)
           | _ => ()
        end) body
    end

  (* the grammar is parsed twice: classes must be known before productions can tell N from T *)
  fun predeclareGrammar (body : string list) =
    List.app (fn l => case List.map #1 (lexLine l) of
                        Id c :: Sym "::" :: Sym "=" :: _ => (declareClass (c, c); if isPhraseClass c then () else phraseClasses := c :: !phraseClasses)
                      | _ => ()) body

  (* ---------- the object-term parser ---------- *)
  type pstate = {toks : tok vector, pos : int ref}
  fun mk (toks : tok list) : pstate = {toks = Vector.fromList toks, pos = ref 0}
  fun peek ({toks, pos} : pstate) = if !pos < Vector.length toks then SOME (Vector.sub (toks, !pos)) else NONE
  fun peekAt ({toks, pos} : pstate, k) = if !pos + k < Vector.length toks then SOME (Vector.sub (toks, !pos + k)) else NONE
  fun adv ({pos, ...} : pstate) = pos := !pos + 1
  fun next (p : pstate) = (case peek p of SOME t => (adv p; t) | NONE => fail "unexpected end")
  fun expect (p, t : tok) = (case peek p of SOME t' => if t' = t then adv p else fail ("expected " ^ tokText t ^ " got " ^ tokText t') | NONE => fail ("expected " ^ tokText t))
  fun atEnd (p : pstate) = not (isSome (peek p))

  val injClasses = ["Env", "Type", "Val", "Basis", "Int"]
  val infixWords = ["in", "of", "union", "inter", "x", "or", "notin", "subset", "maximises", "equality", "forall", "if", "otherwise", "iff",
                    "admits", "does", "well"]   (* admits equality, does not admit equality, well-formed: the conditions of rules 64, 69, 70, 78 *)
  fun isFunName s = List.exists (fn f => f = s) (!funNames) orelse String.isPrefix "Clos_" s
  fun isConstName s = List.exists (fn f => f = s) (!constNames)

  fun startsAtom (t : tok) =
    case t of
      Id s => not (List.exists (fn w => w = s) infixWords)
    | Sym "(" => true | Sym "{" => true | Sym "[" => true | Sym ":=" => true
    | Num _ => true
    | _ => false

  fun metaTerm (s : string) = meta s

  (* injections resolved at parse time from the classes of the metavariables *)
  fun inject (t : term, cls : string) : term =
    let val empty = Map ME
        fun clsOfTerm t = (case t of Con (n, []) => if String.isPrefix "$" n then classOf (String.extract (n, 1, NONE)) else "" | _ => "")
    in
      case cls of
        "Val" => t
      | "Type" => Con ("rec", [t])
      | "Env" =>
          (case t of
             Con ("tuple", [a, b]) =>
               (case (clsOfTerm a, clsOfTerm b) of
                  ("ValEnv", "TyEnv") => Con ("Env", [empty, b, a])
                | ("TyEnv", "ValEnv") => Con ("Env", [empty, a, b])
                | _ => Con ("Env", [empty, b, a]))     (* (VE, TE) in Env *)
           | _ => (case clsOfTerm t of
                     "TyEnv" => Con ("Env", [empty, t, empty])
                   | "StrEnv" => Con ("Env", [t, empty, empty])
                   | _ => Con ("Env", [empty, empty, t])))   (* VE in Env, {} in Env *)
      | "Basis" =>
          (* (tynames E, E) in Basis, (tynames G, G) in Basis, (tynames F, F) in Basis (rules 87-89); E, G, F in Basis (184-186):
             the component of the metavariable's class is filled, the others are empty *)
          let val emptyEnv = Con ("Env", [empty, empty, empty])
              fun slots (tn, x) = (case clsOfTerm x of
                                     "SigEnv" => Con ("Basis", [tn, empty, x, emptyEnv])
                                   | "FunEnv" => Con ("Basis", [tn, x, empty, emptyEnv])
                                   | _ => Con ("Basis", [tn, empty, empty, x]))
          in case t of Con ("tuple", [tn, x]) => slots (tn, x) | _ => slots (emptySet, t) end
      | "Int" =>
          (* VI in Int, TI in Int, SI in Int, (VI, TI) in Int, {} in Int (rules 166-174) *)
          (case t of
             Con ("tuple", [a, b]) =>
               (case (clsOfTerm a, clsOfTerm b) of
                  ("TyInt", "ValInt") => Con ("Int", [empty, a, b])
                | _ => Con ("Int", [empty, b, a]))       (* (VI, TI) in Int *)
           | _ => (case clsOfTerm t of
                     "TyInt" => Con ("Int", [empty, t, empty])
                   | "StrInt" => Con ("Int", [t, empty, empty])
                   | _ => Con ("Int", [empty, empty, t])))   (* VI in Int, {} in Int *)
      | _ => fail ("unknown injection " ^ cls)
    end

  fun parseTerm (p : pstate) : term = parseSum p
  and parseSum p =
    let
      fun loop l =
        case peek p of
          SOME (Id "in") =>
            (* an injection `in Class` applies to the sum so far and may be followed by more: {} + rho in Type, (T, E) in Basis + B' *)
            (case peekAt (p, 1) of
               SOME (Id c) => if List.exists (fn x => x = c) injClasses then (adv p; adv p; loop (inject (l, c))) else l
             | _ => l)
        | SOME (Sym "+") => (adv p; loop (Con ("@+", [l, parseArrow p])))
        | SOME (Sym "(+)") => (adv p; loop (Con ("@(+)", [l, parseArrow p])))
        | SOME (Sym "\\") => (adv p; loop (Con ("@\\", [l, parseArrow p])))
        | SOME (Id "union") => (adv p; loop (Con ("@union", [l, parseArrow p])))
        | SOME (Id "inter") => (adv p; loop (Con ("@inter", [l, parseArrow p])))
        | SOME (Id "x") => (adv p; adv p; loop (Con ("@prod", [l])))    (* {vid} x Val *)
        | SOME (Sym "|>") => (adv p; loop (Con ("@cutdown", [l, parseArrow p])))
        | _ => l
    in loop (parseArrow p) end
  and parseArrow p =
    let val a = parseApp p
    in case (peek p, peekAt (p, 1), peekAt (p, 2)) of
         (SOME (Sym "->"), _, _) => (adv p; Con ("->", [a, parseArrow p]))
       | (SOME (Sym "-"), SOME (Id e), SOME (Sym "->")) => (adv p; adv p; adv p; Con ("-eff->", [a, metaTerm e, parseArrow p]))   (* an effect arrow (spec/ext/effects.rs) *)
       | _ => a
    end
  and parseApp p =
    let
      val head = parseAtom p
      fun combine (h, arg) =
        case h of
          Con ("@fun", [Str f]) => Con ("@" ^ f, [arg])
        | Con ("@fun", Str f :: extra) => Con ("@" ^ f, extra @ [arg])
        | Con ("tuple", _) => fail "tuple applied"
        | Con ("@paren", [x]) =>
            (* (T) E  or  (T)(E, (T')E') *)
            (case arg of Con ("tuple", [e, sg]) => Con ("FunSig", [x, e, sg]) | _ => Con ("Sig", [x, arg]))
        | _ =>
            if isMeta h andalso isVector (metaName h) then
              (case arg of
                 Con (n, []) => if String.isPrefix "$" n andalso classOf (metaName arg) = "TyName" then Con ("con", [h, arg]) else Con ("@tyapp", [h, arg])
               | _ => Con ("@tyapp", [h, arg]))
            else fail ("cannot apply " ^ toString h ^ " to " ^ toString arg)
      fun loop h =
        case peek p of
          SOME (Id "of") =>
            (case h of
               Con (n, []) => (adv p; loop (Con ("@of", [Str (String.extract (n, 1, NONE)), parseApp p])))
             | _ => fail "of")
        | SOME (Sym "{") =>
            (* a postfix substitution on a metavariable: E'{T' := T''} (spec/ext/applicative.rs) *)
            if isMeta h andalso not (isVector (metaName h)) then
              (adv p; let val a = parseTerm p
                          val _ = (case next p of Sym ":=" => () | Sym "/" => () | t => fail ("substitution: " ^ tokText t))
                          val b = parseTerm p
                      in expect (p, Sym "}"); loop (Con ("@subst", [h, a, b])) end)
            else h
        | SOME (Sym "[") =>
            (* a postfix index on a metavariable: T' [funid, tynames E] *)
            if isMeta h andalso not (isVector (metaName h)) then
              (adv p; let fun items acc = let val t = parseTerm p in case peek p of SOME (Sym ",") => (adv p; items (t :: acc)) | _ => (expect (p, Sym "]"); List.rev (t :: acc)) end
                      in loop (Con ("@index", h :: items [])) end)
            else h
        | SOME (Id s) =>
            if isConstName s andalso isMeta h andalso not (isVector (metaName h)) andalso (classOf (metaName h) = "Type" orelse classOf (metaName h) = "TyVar")
            then (adv p; loop (Con ("con", [Con ("tys", [h]), Con ("@" ^ s, [])])))    (* a declared type name applied postfix: tau susp (spec/ext/lazy.rs) *)
            else if startsAtom (Id s) then
              (case h of
                 Str f => Con (f, [parseApp p])
               | _ => if not (isMeta h andalso not (isVector (metaName h))) then loop (combine (h, parseAtom p)) else h)
            else h
        | SOME t =>
            if startsAtom t then
              (case h of
                 Str f => Con (f, [parseApp p])          (* a constructor word applied to what follows: applicative (T)(E, (T') E') *)
               | _ => if not (isMeta h andalso not (isVector (metaName h))) then loop (combine (h, parseAtom p)) else h)
            else h
        | NONE => h
      val r = loop head
    in
      case r of Con ("@paren", [x]) => x | Con ("@fun", [Str f]) => Con ("@" ^ f, []) | _ => r
    end
  and parseAtom p : term =
    case next p of
      Num n => ofInt n
    | Sym "(" =>
        let
          fun items acc = let val t = parseTerm p
                              val t = (case peek p of SOME (Sym ":") => (adv p; Con (":", [t, parseTerm p])) | _ => t)   (* (strid : I, ...) *)
                          in case peek p of SOME (Sym ",") => (adv p; items (t :: acc)) | _ => (expect (p, Sym ")"); List.rev (t :: acc)) end
        in case peek p of
             SOME (Sym ")") => (adv p; Map ME)     (* () *)
           | _ => (case items [] of [t] => (case peek p of
                                             SOME tk => if startsAtom tk andalso isMeta t andalso classOf (metaName t) = "TyNameSet" then Con ("@paren", [t]) else t
                                           | NONE => t)
                               | ts => Con ("tuple", ts))
        end
    | Sym "{" =>
        (case peek p of
           SOME (Sym "}") => (adv p; Map ME)
         | _ =>
           let val k = parseTerm p
           in case peek p of
                SOME (Sym "|->") =>
                  let fun entries (k, acc) =
                        (case (k, peek p) of
                           (Con ("@ellipsis", []), SOME (Sym ",")) => (adv p; entries (parseTerm p, acc @ [k, k]))   (* {t1 |-> t, ..., tn |-> t} (rule 78) *)
                         | _ =>
                        let val _ = expect (p, Sym "|->")
                            val v = parseTerm p
                            val acc = acc @ [k, v]
                        in case peek p of
                             SOME (Sym ",") => (adv p; entries (parseTerm p, acc))
                           | _ => (expect (p, Sym "}"); Con ("@map", acc))
                        end)
                  in entries (k, []) end
              | SOME (Sym ",") => let fun more acc = (case peek p of SOME (Sym ",") => (adv p; more (acc @ [parseTerm p])) | _ => (expect (p, Sym "}"); Con ("@set", acc)))
                                  in more [k] end
              | _ => (expect (p, Sym "}"); Con ("@set", [k]))
           end)
    | Sym "[" => let val t = parseTerm p in expect (p, Sym "]"); Con ("Pack", [t]) end
    | Sym ":=" => Con (":=", [])
    | Sym "=" => Str "="                       (* the identifier = of the initial basis *)
    | Sym "::" => Str "::"
    | Sym "..." => Con ("@ellipsis", [])       (* E1 + ... + En *)
    | Id "Lambda" =>
        let val vec = parseAtom p
            val _ = expect (p, Sym ".")
            val body = parseArrow p
        in Con ("Lambda", [vec, body]) end
    | Id "forall" =>
        let val vec = parseAtom p
            val _ = expect (p, Sym ".")
            val body = parseArrow p
        in Con ("forall", [vec, body]) end
    | Id s =>
        if String.isPrefix "#" s then Con (String.extract (s, 1, NONE), [])
        else if s = "FAIL" then Con ("FAIL", [])
        else if isConstName s then Con ("@" ^ s, [])
        else if isFunName s then
          let val base = if String.isPrefix "Clos_" s then "Clos_" else s
              val extra = if String.isPrefix "Clos_{" s then
                            let val inner = String.substring (s, 6, String.size s - 7)
                            in List.map (fn x => metaTerm x) (String.fields (fn c => c = #",") inner) end
                          else []
          in case peek p of
               SOME (Sym "(") => (adv p; let fun args acc = let val t = parseTerm p in case peek p of SOME (Sym ",") => (adv p; args (acc @ [t])) | _ => (expect (p, Sym ")"); acc @ [t]) end
                                         in Con ("@" ^ base, extra @ args []) end)
             | _ => Con ("@fun", Str base :: extra)
          end
        else if isMetavar s then
          (* X1 ... Xk -> the vector X^(k) *)
          (case (peek p, peekAt (p, 1)) of
             (SOME (Sym "..."), SOME (Id s2)) =>
               (* X1 ... Xk: the same base name with an index letter *)
               if String.isPrefix (baseName s) s2 andalso String.size s2 = String.size (baseName s) + 1 andalso Char.isAlpha (String.sub (s2, String.size s2 - 1))
               then (adv p; adv p; metaTerm (baseName s ^ "^(k)")) else metaTerm s
           | _ =>
             (case peek p of
                SOME (Sym "(") =>
                  (adv p; let val arg = parseTerm p in expect (p, Sym ")");
                          let val cls = (case arg of Con (n, []) => if String.isPrefix "$" n then classOf (String.extract (n, 1, NONE)) else "" | Str _ => "VId" | _ => "")
                          in if classOf s = "Realisation" then Con ("@realise", [metaTerm s, arg])   (* phi(E): a realisation applied (5.2) *)
                             else Con ("@lookup", [Str cls, metaTerm s, arg]) end end)
              | _ => metaTerm s))
        else (if isLiteral s then () else warnRule ("undeclared identifier `" ^ s ^ "` read as a literal");
              Str s)
    | t => fail ("unexpected token " ^ tokText t)

  (* a side condition *)
  fun parseCond (p : pstate) : term =
    let
      fun one () =
        case peek p of
          SOME (Id "forall") =>
            let val _ = adv p
                val pat = parseAtom p
                val _ = expect (p, Id "in")
                val set = parseSum p
                val _ = expect (p, Sym ",")
                val c = parseCond p
            in Con ("@forall", [pat, set, c]) end
        | _ =>
          let val l = parseTerm p
          in case peek p of
               SOME (Sym "=") => (adv p; Con ("@=", [l, parseTerm p]))
             | SOME (Sym "<>") => (adv p; Con ("@<>", [l, parseTerm p]))
             | SOME (Id "notin") => (adv p; Con ("@notin", [l, parseTerm p]))
             | SOME (Id "subset") => (adv p; Con ("@subset", [l, parseTerm p]))
             | SOME (Sym ">") => (adv p; Con ("@>", [l, parseTerm p]))
             | SOME (Sym ">=") =>
                 (adv p;
                  let val r = parseTerm p
                  in case peek p of
                       SOME (Sym "<") => (adv p; Con ("@>=<", [l, r, parseTerm p]))
                     | SOME (Sym ",") => (adv p; let val e = parseTerm p val _ = expect (p, Sym ">") val e'' = parseTerm p
                                                in Con ("@funsiginst", [l, r, e, e'']) end)
                     | _ => Con ("@>=", [l, r])
                  end)
             | SOME (Id "maximises") => (adv p; expect (p, Id "equality"); Con ("@maximises", [l]))
             | SOME (Id "in") => (adv p; Con ("@in", [l, parseTerm p]))                       (* t in {t1, ..., tn} (rule 78) *)
             | SOME (Id "admits") =>
                 (* X admits equality <, if Y does> and <, if some Yi does> (rules 64, 70, 78) *)
                 (adv p; expect (p, Id "equality");
                  case (peek p, peekAt (p, 1)) of
                    (SOME (Sym ","), SOME (Id "if")) =>
                      let val _ = (adv p; adv p)
                          val some = (case peek p of SOME (Id "some") => (adv p; true) | _ => false)
                          val y = (case peek p of
                                     SOME (Id s) =>
                                       if some andalso String.size s > 1 andalso String.sub (s, String.size s - 1) = #"i"
                                          andalso isMetavar (String.substring (s, 0, String.size s - 1))
                                       then (adv p; metaTerm (baseName (String.substring (s, 0, String.size s - 1)) ^ "^(k)"))   (* some ti: the vector *)
                                       else parseTerm p
                                   | _ => parseTerm p)
                          val _ = expect (p, Id "does")
                          val y = if some then Con ("@some", [y]) else y
                      in Con ("@implies", [Con ("@admits", [y]), Con ("@admits", [l])]) end
                  | _ => Con ("@admits", [l]))
             | SOME (Id "does") =>                                                            (* X does not admit equality (rule 69) *)
                 (adv p; expect (p, Id "not"); expect (p, Id "admit"); expect (p, Id "equality"); Con ("@not", [Con ("@admits", [l])]))
             | SOME (Id "well") =>                                                            (* phi(E) well-formed (rule 64) *)
                 (adv p; expect (p, Sym "-"); expect (p, Id "formed"); Con ("@wellformed", [l]))
             | _ => l
          end
      val c = one ()
    in case peek p of
         SOME (Id "or") => (adv p; Con ("@or", [c, parseCond p]))
       | SOME (Sym "...") => (adv p; Con ("@iterate", [c, parseCond p]))    (* C(longstrid1) = E1 ... C(longstridn) = En *)
       | _ => c
    end

  fun parseTermOf (toks : tok list) : term =
    let val p = mk toks val t = parseTerm p
    in if atEnd p then t else fail ("trailing tokens after " ^ toString t ^ ": " ^ String.concatWith " " (List.map tokText toks)) end

  fun splitTopAny (toks : tok list, seps : tok list) : tok list list =
    let fun go ([], cur, acc, _) = List.rev (List.rev cur :: acc)
          | go (t :: rest, cur, acc, d) =
              if List.exists (fn s => s = t) seps andalso d = 0 then go (rest, [], List.rev cur :: acc, d)
              else let val d' = (case t of Sym "(" => d + 1 | Sym "{" => d + 1 | Sym "[" => d + 1 | Sym ")" => d - 1 | Sym "}" => d - 1 | Sym "]" => d - 1 | _ => d)
                   in go (rest, t :: cur, acc, d') end
    in List.filter (fn l => not (List.null l)) (go (toks, [], [], 0)) end
  fun splitTop (toks, sep) = splitTopAny (toks, [sep])
  fun splitTopKeep (toks : tok list, sep : tok) : tok list list =
    let fun go ([], cur, acc, _) = List.rev (List.rev cur :: acc)
          | go (t :: rest, cur, acc, d) =
              if t = sep andalso d = 0 then go (rest, [], List.rev cur :: acc, d)
              else let val d' = (case t of Sym "(" => d + 1 | Sym "{" => d + 1 | Sym "[" => d + 1 | Sym ")" => d - 1 | Sym "}" => d - 1 | Sym "]" => d - 1 | _ => d)
                   in go (rest, t :: cur, acc, d') end
    in go (toks, [], [], 0) end
  val outSeps = [Sym ",", Sym "!"]     (* the outputs of a judgement: tau, eps or tau ! eps (spec/ext/effects.rs) *)

  (* ---------- phrases: match the tokens of a phrase against the productions ---------- *)
  fun matchProd (syms : sym list, toks : tok list) : term list option =
    let
      val pendingWarns : string list ref = ref []
      fun go ([], [], args) = SOME (List.rev args)
        | go ([], _, _) = NONE
        | go (T ":" :: N "ty" :: ss, ts, args) =
            (* 6.1, 7.1: in the dynamic semantics a `: ty` is omitted (rule 176's vid <and valdesc>); the slot is a wildcard *)
            if !curSem = "dynamic" andalso (case ts of Sym ":" :: _ => false | _ => true) then go (ss, ts, metaTerm "ty" :: args)
            else (case ts of t :: ts' => if tokText t = ":" then go (N "ty" :: ss, ts', args) else NONE | [] => NONE)
        | go (T s :: ss, t :: ts, args) = if tokText t = s then go (ss, ts, args) else NONE
        | go (T _ :: _, [], _) = NONE
        | go (N c :: ss, Id s :: ts, args) =
            if isMetavar s andalso classOf s = c then go (ss, ts, metaTerm s :: args)
            else if isMetavar s andalso baseName s = c then go (ss, ts, metaTerm s :: args)
            else if isMetavar s andalso (c = "long" ^ baseName s) then go (ss, ts, metaTerm s :: args)   (* vid for longvid *)
            else if (case nthOf s of SOME b => b = c | NONE => false) then go (ss, ts, metaTerm s :: args)   (* longstridn *)
            else if isLexClass (classOf c) andalso not (isMetavar s) andalso not (isFunName s)
            then (if isLiteral s then () else pendingWarns := ("undeclared identifier `" ^ s ^ "` read as a literal " ^ c) :: !pendingWarns; go (ss, ts, Str s :: args))
            else NONE
        | go (N c :: ss, t :: ts, args) = (case t of Num n => if isLexClass (classOf c) then go (ss, ts, ofInt n :: args) else NONE | _ => NONE)
        | go (N _ :: _, [], _) = NONE
        | go (Opt inner :: ss, ts, args) =
            (* present: match inner then the rest; absent: skip *)
            (case goInner (inner, ts) of
               SOME (iargs, rest) =>
                 (case go (ss, rest, if hasNonterm (Opt inner) then Con ("<>", iargs) :: args else args) of
                    SOME r => SOME r
                  | NONE => go (ss, ts, if hasNonterm (Opt inner) then Con ("<>", []) :: args else args))
             | NONE => go (ss, ts, if hasNonterm (Opt inner) then Con ("<>", []) :: args else args))
      and goInner (inner, ts) =
        (* match inner symbols against a prefix of ts; try the longest prefix first *)
        let fun try k = if k < 0 then NONE
                        else (case go (inner, List.take (ts, k), []) of
                                SOME iargs => SOME (iargs, List.drop (ts, k))
                              | NONE => try (k - 1))
        in try (List.length ts) end
      val r = go (syms, toks, [])
      val _ = (case r of SOME _ => List.app warnRule (List.rev (!pendingWarns)) | NONE => ())
    in r end

  fun phraseTerm (cls : string, toks : tok list) : term option =
    let
      val cands = List.filter (fn pr => #cls pr = cls) (!prods)
      fun try [] = NONE
        | try ((pr : production) :: rest) = (case matchProd (#syms pr, toks) of SOME args => SOME (Con (#name pr, args)) | NONE => try rest)
    in try cands end

  (* ---------- judgements ---------- *)
  fun judgKey (sem, cls) = sem ^ "/" ^ cls

  fun parseJudgDecl (it : item) =
    let
      val header = #header it
      val toks = List.map #1 (lexLine header)
      val toks = List.filter (fn Quote _ => false | _ => true) toks
      val toks = (case toks of Id "judgement" :: r => r | _ => toks)
      (* split off "under ..." *)
      fun split ([], acc) = (List.rev acc, [])
        | split (Id "under" :: rest, acc) = (List.rev acc, rest)
        | split (t :: rest, acc) = split (rest, t :: acc)
      val (main, under) = split (toks, [])
      val st = List.exists (fn Id "state" => true | _ => false) under
      val pk = List.exists (fn Id "packets" => true | _ => false) under
      val (l, r) = (case splitTop (main, Sym "|-") of [l, r] => (l, r) | [r] => ([], r) | _ => fail "judgement")
      val l = if List.null main orelse List.hd main = Sym "|-" then [] else l
      val ins = List.map parseTermOf (splitTop (l, Sym ","))
      val (ph, outs) = (case splitTop (r, Sym "=>") of [ph, ou] => (ph, ou) | _ => fail ("judgement outputs: " ^ header))
      val cls = (case ph of [Id c] => baseName c | _ => fail "judgement phrase")
      val outs = List.map parseTermOf (splitTopAny (outs, outSeps))
      val title = (case List.find (fn (Quote _, _) => true | _ => false) (lexLine header) of SOME (Quote s, _) => s | _ => "")
      val key0 = judgKey (!curSem, cls)
      (* a second judgement of the same phrase class (sigexp => E and sigexp => Sigma) is keyed by its output class *)
      val key = if List.exists (fn j => #key j = key0) (!judgs)
                then key0 ^ "/" ^ (case outs of Con (n, []) :: _ => classOf (String.extract (n, 1, NONE)) | _ => "2") ^ (if List.length outs > 1 then Int.toString (List.length outs) else "")
                else key0
    in
      judgs := !judgs @ [{sem = !curSem, cls = cls, ins = ins, outs = outs, state = st, packets = pk, title = title, key = key, file = #file it}];
      logAdd ("judgement " ^ key)
    end

  fun findJudg key = List.find (fn j => #key j = key) (!judgs)

  (* shape compatibility of a declared output with a rule's output pattern *)
  fun headOk (cls : string, h : string) : bool =
    let fun rejects l = not (List.exists (fn x => x = h) l)
    in case cls of
         "Type" => rejects ["@map", "@set", "@+", "Map", "Env", "Pack", "@Rec", "@Clos", "@Clos_", "Basis", "tuple", "Sig"]
       | "TypeScheme" => rejects ["@map", "@set", "@+", "Map", "Env", "Pack", "@Rec", "@Clos", "@Clos_", "Basis", "tuple", "Sig"]
       | "ValEnv" => rejects ["con", "->", "rec", "tyvar", "Env", "Pack", "Basis", "Sig", "tuple"]
       | "DValEnv" => rejects ["con", "->", "rec", "tyvar", "Env", "Pack", "Basis", "Sig", "tuple"]
       | "TyEnv" => rejects ["con", "->", "rec", "tyvar", "Env", "Pack", "Basis", "Sig", "tuple"]
       | "StrEnv" => rejects ["con", "->", "rec", "tyvar", "Env", "Pack", "Basis", "Sig", "tuple"]
       | "FunEnv" => rejects ["con", "->", "rec", "tyvar", "Env", "Pack", "Basis", "Sig", "tuple"]
       | "Record" => rejects ["con", "->", "rec", "tyvar", "Env", "Pack", "Basis", "Sig", "tuple"]
       | "RowType" => rejects ["con", "->", "rec", "tyvar", "Env", "Pack", "Basis", "Sig", "tuple"]
       | "Env" => rejects ["@map", "@set", "Map", "con", "->", "rec", "tyvar", "Pack", "Basis", "Sig", "tuple"]
       | "DEnv" => rejects ["@map", "@set", "Map", "con", "->", "rec", "tyvar", "Pack", "Basis", "Sig", "tuple"]
       | "FAIL" => h = "FAIL"
       | "Pack" => h = "Pack" orelse String.isPrefix "$" h
       | _ => true
    end
  (* subsumption of object classes (Section 4.2/6.3: TyVar <= Type <= TypeScheme, TyName <= TypeFcn, ExName <= ExVal <= Val, ...) *)
  fun subClass (c, c') =
    c = c' orelse c = "" orelse c' = "" orelse c' = "Val" orelse c = "Val" orelse
    List.exists (fn p => p = (c, c')) [("TyVar", "Type"), ("TyVar", "TypeScheme"), ("Type", "TypeScheme"), ("TyName", "TypeFcn"),
                                       ("ExName", "ExVal"), ("Record", "RowType"), ("RowType", "Record"),
                                       ("StaticBasis", "Basis"), ("DynamicBasis", "Basis")]   (* Chapter 8 renames the two Basis classes *)
  fun actualHead (t : term) = (case t of Con (h, _) => h | Map _ => "Map" | Str _ => "Str" | Int _ => "Int" | _ => "?")
  fun shapeSorts (n : string) = SpecUnify.sortNames (sortsOfMeta (if isVector n then baseName n else n))   (* a vector's elements, for the shape check *)
  fun shapeOk (decl : term, actual : term) : bool =
    case (decl, actual) of
      (_, Con ("@realise", [_, x])) => shapeOk (decl, x)       (* phi(E) has the class of E (5.2) *)
    | (Con ("tuple", ds), Con ("tuple", as_)) => List.length ds = List.length as_ andalso ListPair.all shapeOk (ds, as_)
    | (Con ("tuple", _), Con (n, [])) => String.isPrefix "$" n andalso (let val cs = shapeSorts (String.extract (n, 1, NONE)) in List.exists (fn c => c = "Val" orelse c = "" orelse c = "Pack") cs end)
    | (Con ("tuple", _), _) => false
    | (Con (n, []), _) =>
        if String.isPrefix "$" n then
          let val cs = shapeSorts (String.extract (n, 1, NONE))
          in case actual of
               Con (m, []) =>
                 if String.isPrefix "$" m then
                   let val cs' = shapeSorts (String.extract (m, 1, NONE))
                   in List.exists (fn c => List.exists (fn c' => subClass (c, c') orelse subClass (c', c)) cs') cs end
                 else List.exists (fn c => headOk (c, m)) cs
             | Con ("@map", k :: _) =>
                 (* a map keyed by a vid/tycon/strid is an environment, never a record value *)
                 let val kc = (case k of Con (m, []) => if String.isPrefix "$" m then classOf (String.extract (m, 1, NONE)) else "" | _ => "")
                     val envKey = List.exists (fn x => x = kc) ["VId", "TyCon", "StrId", "FunId", "SigId"]
                 in List.exists (fn c => headOk (c, "@map") andalso not (envKey andalso (c = "Val" orelse c = "Record" orelse c = "Pack"))) cs end
             | _ => List.exists (fn c => headOk (c, actualHead actual)) cs
          end
        else true
    | _ => true

  (* an explicit state: the metavariable of the State class, or a modification of one (s' + {a |-> v}) *)
  fun isStateTerm t =
    (isMeta t andalso classOf (metaName t) = !stateClass) orelse
    (case t of Con ("@+", [l, _]) => isStateTerm l | _ => false)

  (* parse the tokens of a judgement (premise or conclusion); isConcl: the phrase must be a production *)
  fun parseJudgC (sem0 : string, toks : tok list, isConcl : bool, family : bool, clsHint : string) : jcall =
    let
      val (l, r) = (case splitTop (toks, Sym "|-") of [l, r] => (l, r) | [r] => ([], r) | _ => fail "judgement: |-")
      val l = if (case toks of Sym "|-" :: _ => true | _ => false) then [] else l
      (* Chapter 8: |-STAT is elaboration, |-DYN evaluation, whatever semantics the rule is under *)
      val (sem, r) = (case r of Id "STAT" :: r' => ("static", r') | Id "DYN" :: r' => ("dynamic", r') | _ => (sem0, r))
      (* a negative premise: B |-STAT topdec =/=> (rule 187): the judgement of the phrase's class, no outputs *)
      val neg = (case List.rev r of Sym "=/=>" :: _ => true | _ => false)
      val r = if neg then List.take (r, List.length r - 1) @ [Sym "=>"] else r
      val insT = List.map parseTermOf (splitTop (l, Sym ","))
      (* split at the last => *)
      val parts = splitTopKeep (r, Sym "=>")
      fun joinArrow [] = [] | joinArrow [x] = x | joinArrow (x :: xs) = x @ [Sym "=>"] @ joinArrow xs
      val (phT, outT) = (case List.rev parts of
                           ou :: ph :: more => (joinArrow (List.rev (ph :: more)), ou)
                         | _ => fail "judgement: =>")
      val outsT = List.map parseTermOf (splitTopAny (outT, outSeps))
      val nIn = List.length insT
      (* a judgement with n > 1 outputs may write them as one n-tuple (rule 28 vs 128) *)
      fun unpackOuts (j : jdecl, outs) =
        (case outs of
           [Con ("tuple", xs)] => if List.length (#outs j) > 1 andalso List.length xs = List.length (#outs j) then xs
                                  else if #state j andalso List.length (#outs j) > 1 andalso List.length xs = List.length (#outs j) + 1 then xs else outs
         | [Con ("tuple", xs), st] => if List.length (#outs j) > 1 andalso List.length xs = List.length (#outs j) then xs @ [st] else outs
         | _ => outs)
      (* a bare metavariable phrase in a premise names the judgement of its own class *)
      val bareCls = (case phT of
                       [Id s] => if not isConcl andalso isMetavar s andalso isPhraseClass (baseName s) then baseName s
                                 else if family andalso String.size s > 1 andalso isMetavar (String.substring (s, 0, String.size s - 1)) then baseName (String.substring (s, 0, String.size s - 1))
                                 else ""
                     | _ => "")
      val clsHint = if clsHint = "" then bareCls else clsHint
      val cands =
        List.mapPartial (fn j =>
          if #sem j <> sem orelse (clsHint <> "" andalso #cls j <> clsHint) then NONE
          else
            let
              val outsT = unpackOuts (j, outsT)
              val nOut = List.length outsT
              val explicit = #state j andalso nIn = List.length (#ins j) + 1 andalso nOut = List.length (#outs j) + 1
                             andalso (case insT of x :: _ => isStateTerm x | _ => false)
              val implicit = nIn = List.length (#ins j) andalso (nOut = List.length (#outs j) orelse (neg andalso nOut = 0))
            in
              if not (explicit orelse implicit) then NONE
              else
                let
                  val ins' = if explicit then List.tl insT else insT
                  val outs' = if explicit then List.take (outsT, nOut - 1) else outsT
                  val st = if explicit then SOME (List.hd insT, List.last outsT) else NONE
                  val phrase =
                    (case phT of
                       [Id s] => if (isMetavar s andalso baseName s = #cls j) andalso not isConcl then SOME (metaTerm s)
                                 else if family andalso isMetavar (String.substring (s, 0, String.size s - 1)) andalso baseName (String.substring (s, 0, String.size s - 1)) = #cls j then SOME (metaTerm (baseName s ^ "^(k)"))
                                 else phraseTerm (#cls j, phT)
                     | _ => phraseTerm (#cls j, phT))
                in
                  case phrase of
                    NONE => NONE
                  | SOME ph =>
                      if (neg orelse ListPair.all shapeOk (#outs j, outs')) andalso ListPair.all shapeOk (#ins j, ins')
                      then SOME {key = #key j, ins = ins', phrase = ph, outs = outs', st = st, neg = neg, code = ref NONE} else NONE
                end
            end) (!judgs)
      (* a conclusion whose phrase is a bare metavariable (rule 65, a coercion between two judgements of one class) *)
      val cands = if List.null cands andalso isConcl andalso (case phT of [Id s] => isMetavar s | _ => false)
                  then List.mapPartial (fn j =>
                         (case phT of
                            [Id s] => if #sem j = sem andalso baseName s = #cls j andalso List.length insT = List.length (#ins j) andalso List.length outsT = List.length (#outs j)
                                         andalso ListPair.all shapeOk (#outs j, outsT) andalso ListPair.all shapeOk (#ins j, insT)
                                      then SOME {key = #key j, ins = insT, phrase = metaTerm s, outs = outsT, st = NONE, neg = false, code = ref NONE} else NONE
                          | _ => NONE)) (!judgs)
                  else cands
    in
      case cands of
        [c] => c
      | [] => fail ("no judgement matches: " ^ String.concatWith " " (List.map tokText toks))
      | cs => fail ("ambiguous judgement (" ^ String.concatWith ", " (List.map (fn c => #key c ^ " phrase=" ^ toString (#phrase c)) cs) ^ "): " ^ String.concatWith " " (List.map tokText toks))
    end

  fun parseJudg (sem, toks, isConcl, family) = parseJudgC (sem, toks, isConcl, family, "")

  (* ---------- rules ---------- *)
  (* option expansion over a token list with gap flags: first = present/absent for <...>, second for <<...>> *)
  fun expandOptions (toks : ltok list, first : bool, second : bool) : ltok list =
    let
      (* is there a matching close for the option opening at i? *)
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
               SOME (inner, after) => if second then go (after, List.rev (setGap (go (inner, []), g)) @ acc) else go (after, acc)
             | NONE => go (rest, (Sym "<<", g) :: acc))
        | go ((Sym "<", g) :: rest, acc) =
            (case findClose (rest, "<", ">") of
               SOME (inner, after) =>
                 if inner = [(Id "'", false)] then (if first then (case acc of (Id s, g') :: acc' => go (after, (Id (s ^ "'"), g') :: acc') | _ => go (after, acc)) else go (after, acc))
                 else if first then go (after, List.rev (setGap (go (inner, []), g)) @ acc) else go (after, acc)
             | NONE => go (rest, (Sym "<", g) :: acc))
        | go (t :: rest, acc) = go (rest, t :: acc)
      and setGap ([], _) = []
        | setGap ((t, g') :: rest, g) = (t, g orelse g') :: rest
    in go (toks, []) end

  fun hasOption (toks : ltok list, s) = List.exists (fn (t, _) => t = Sym s) toks

  (* split premises at gaps; glue "(1 <= i <= k)" to the previous premise; glue "..." between two side conditions
     into one iterated condition (rules 22 and 121) *)
  fun splitPrems (toks : ltok list) : (tok list * bool) list =   (* tokens, isFamily *)
    let
      fun go ([], cur, acc) = List.rev (if List.null cur then acc else (List.rev cur, false) :: acc)
        | go ((t, g) :: rest, cur, acc) =
            if g andalso not (List.null cur) then go (rest, [t], (List.rev cur, false) :: acc) else go (rest, t :: cur, acc)
      val ps = go (toks, [], [])
      fun isFamilyMarker ts = (case ts of [Sym "(", Num 1, Sym "<=", Id "i", Sym "<=", Id "k", Sym ")"] => true | _ => false)
      (* a side condition indexed `, i = 1..n` is a family too: E(longtyconi) = (ti, VEi), i = 1..n (rule 78) *)
      fun indexed (ts : tok list) : (tok list * bool) =
        let val n = List.length ts
            val marker = [Sym ",", Id "i", Sym "=", Num 1, Sym ".", Sym ".", Id "n"]
        in if n > 7 andalso List.drop (ts, n - 7) = marker then (List.take (ts, n - 7), true) else (ts, false) end
      val ps = List.map (fn (ts, f) => let val (ts', f') = indexed ts in (ts', f orelse f') end) ps
      fun glue [] = []
        | glue ((p, f) :: (q, fq) :: rest) = if isFamilyMarker q then (p, true) :: glue rest else (p, f) :: glue ((q, fq) :: rest)
        | glue [x] = [x]
      fun dots [] = []
        | dots ((p, f) :: ([Sym "..."], _) :: (q, _) :: rest) = dots ((p @ [Sym "..."] @ q, f) :: rest)
        | dots (x :: rest) = x :: dots rest
    in dots (glue ps) end

  (* the tail-call schema (D7; engine.sml, runTail): a dynamic rule whose last premise is a judgement whose outputs,
     written without an operation, are the conclusion's outputs, and whose state passes through (the convention's
     threading, or the same metavariable on both sides); the engine then calls the premise in tail position.  The text
     declares the rules (`tail rule N` in execution); the shape is the check --check-spec reports. *)
  fun noOps (t : term) : bool =
    case t of
      Con (f, xs) => not (String.isPrefix "@" f) andalso List.all noOps xs
    | Map kvs => mapAll (fn (k, v) => noOps k andalso noOps v) kvs
    | _ => true
  fun tailShape (sem : string, prems : prem list, c : jcall) : bool =
    sem = "dynamic" andalso
    (case List.rev prems of
       PJ {call, recursive = NONE, ...} :: _ =>
         not (#neg call) andalso #outs call = #outs c andalso not (List.null (#outs c)) andalso List.all noOps (#outs c) andalso
         (case (#st call, #st c) of
            (NONE, NONE) => true
          | (SOME (_, s1), SOME (_, s2)) => s1 = s2 andalso isMeta s2
          | _ => false) andalso
         (case (findJudg (#key call), findJudg (#key c)) of
            (SOME jc, SOME j) => #state jc = #state j orelse (not (#state jc) andalso #state j)
          | _ => false)
     | _ => false)
  fun tailShapeOf (r : rule) : bool = tailShape (#sem r, #prems r, #concl r)

  (* the premise-kind table of the execution section *)
  fun matchPattern (pat : term, t : term) : bool =
    case (pat, t) of
      (Con (n, []), Con (m, [])) =>
        if String.isPrefix "$" n then
          (* a pattern metavariable matches any term, and a metavariable of its own class (T of C is not T of B) *)
          not (String.isPrefix "$" m) orelse
          (let val (cn, cm) = (classOf (String.extract (n, 1, NONE)), classOf (String.extract (m, 1, NONE))) in cn = "" orelse cm = "" orelse cn = cm end)
        else t = pat
    | (Con (n, []), _) => if String.isPrefix "$" n then true else t = pat
    | (Con (f, xs), Con (g, ys)) => f = g andalso List.length xs = List.length ys andalso ListPair.all matchPattern (xs, ys)
    | (Str a, Str b) => a = b
    | (Int a, Int b) => a = b
    | (Map ME, Map ME) => true
    | _ => false

  fun specificity (pat : term) : int =     (* the constructor nodes of a pattern; metavariables are wildcards *)
    case pat of
      Con (n, []) => if String.isPrefix "$" n then 0 else 1
    | Con (_, xs) => 1 + List.foldl (fn (x, a) => a + specificity x) 0 xs
    | Map kvs => 1 + mapFoldl (fn ((k, v), a) => a + specificity k + specificity v) 0 kvs
    | _ => 1
  fun tableKind (cond : term) : (string * bool) option =
    (* the most specific matching entry wins, the first on a tie: `v = {} in Val` must not catch `T inter (T of B) = {}` *)
    let val best = List.foldl (fn ((pat, k, after, _), best) =>
                                 if matchPattern (pat, cond) then
                                   (case best of
                                      SOME (sp, _, _) => if specificity pat > sp then SOME (specificity pat, k, after) else best
                                    | NONE => SOME (specificity pat, k, after))
                                 else best) NONE (!premTable)
    in case best of SOME (_, k, after) => SOME (k, after) | NONE => NONE end

  fun familySubst (toks : tok list) : tok list =
    List.map (fn Id s => if String.size s > 1 andalso String.sub (s, String.size s - 1) = #"i" andalso isMetavar (String.substring (s, 0, String.size s - 1))
                         then Id (baseName (String.substring (s, 0, String.size s - 1)) ^ "^(k)") else Id s
               | t => t) toks

  fun parseRuleInstance (number, label, name, inst, sem, premLines : string list, conclLine : string, comment, lines, first, second, clsHint, file) : rule =
    let
      val premToks = List.concat (List.map (fn l => expandOptions (lexLine l, first, second)) premLines)
      val conclToks = List.map #1 (expandOptions (lexLine conclLine, first, second))
      val concl = parseJudgC (sem, conclToks, true, false, clsHint)
      val prems =
        List.map (fn (toks, fam) =>
          let val text = String.concatWith " " (List.map tokText toks)
          in
            if List.exists (fn t => t = Sym "|-") toks then
              let val toks' = if fam then familySubst toks else toks
                  val call = parseJudg (sem, toks', false, fam)
              in
                if fam then PFam {call = call, text = text}
                else
                  let (* a premise is recursive when one of its output metavariables occurs in its inputs (rules 17, 26) *)
                      val inMetas = List.concat (List.map metasOf (#ins call))
                      val outMetas = List.concat (List.map metasOf (#outs call))
                      val recVar = List.find (fn v => List.exists (fn x => x = v) inMetas) outMetas
                      val policy = (case recVar of
                                      NONE => NONE
                                    | SOME v => (case List.find (fn (pat, v', _, _) => v' = v andalso matchPattern (pat, Con ("J", #ins call @ [#phrase call] @ #outs call))) (!recursiveTable) of
                                                   SOME (_, _, pol, _) => SOME (v, pol)
                                                 | NONE => SOME (v, "equal")))
                  in PJ {call = call, after = false, text = text, recursive = policy} end
              end
            else
              let val p = mk (if fam then familySubst toks else toks)
                  val cond = parseCond p
                  val _ = if atEnd p then () else fail ("trailing tokens in side condition: " ^ text)
                  val (kindText, after) = (case tableKind cond of SOME x => x | NONE => ("infer", false))
                  val kind = (case String.tokens Char.isSpace kindText of
                                ["generator"] => KGen
                              | ["fresh", v] => KFresh v
                              | ["function"] => KDelayed   (* direction decided by the mode analysis *)
                              | ["lookup"] => KDelayed
                              | ["check"] => KCheck
                              | _ => KDelayed)   (* unlisted: inferred by the mode analysis *)
              in PS {cond = cond, kind = kind, after = after, text = text} end
          end) (splitPrems premToks)
    in
      {number = number, label = label, name = name, inst = inst, sem = sem, prems = prems, concl = concl, comment = comment,
       lines = lines, exempt = List.exists (fn l => l = label) (!exempt), outFresh = [], tail = false, file = file, info = ref NONE}
    end

  val droppedRules = ref 0
  fun parseRule (it : item) =
    let
      val header = #header it
      val body = #body it
      val htoks = lexLine header
      (* the label: the tokens after `rule` up to the name or the class hint: 15, 54a, L1 *)
      fun labelToks ((Quote _, _) :: _) = []
        | labelToks ((Sym ":", _) :: _) = []
        | labelToks ((Id "replaces", _) :: _) = []
        | labelToks ((t, _) :: rest) = tokText t :: labelToks rest
        | labelToks [] = []
      val label = (case htoks of (Id "rule", _) :: rest => String.concat (labelToks rest) | _ => fail ("rule header: " ^ header))
      (* a layer replaces a rule of the same label only when its header says so: `rule N replaces "name"` (D12) *)
      val replaces = List.exists (fn (Id "replaces", _) => true | _ => false) htoks
      val earlier = (case List.find (fn (l, _) => l = label) (!ruleLayer) of SOME (_, ly) => if ly <> !curLayer then SOME ly else NONE | NONE => NONE)
      val _ = (case (replaces, earlier) of
                 (true, NONE) => fail ("rule " ^ label ^ " replaces a rule that no earlier layer declares")
               | (false, SOME ly) => fail ("rule " ^ label ^ " is already a rule of layer " ^ ly ^ "; a layer writes `rule " ^ label ^ " replaces \"name\"` to replace it")
               | _ => ())
      val _ = (case (replaces, earlier) of
                 (true, SOME ly) =>
                   let val old = List.filter (fn r => #label r = label andalso #inst r = 0) (!rules)
                       val oldName = (case old of r :: _ => #name r | [] => "")
                       val newName = (case List.find (fn (Quote _, _) => true | _ => false) htoks of SOME (Quote s, _) => s | _ => "")
                   in rules := List.filter (fn r => #label r <> label) (!rules);
                      tailDeclared := List.filter (fn l => l <> label) (!tailDeclared);
                      ruleLayer := List.filter (fn (l, _) => l <> label) (!ruleLayer);
                      logLayer ("rule", "rule " ^ label ^ " \"" ^ oldName ^ "\" (" ^ ly ^ ")", "rule " ^ label ^ " \"" ^ newName ^ "\"")
                   end
               | _ => ())
      val _ = if isSome earlier orelse List.exists (fn (l, _) => l = label) (!ruleLayer) then () else ruleLayer := (label, !curLayer) :: !ruleLayer
      val number = (case Int.fromString label of SOME n => if List.all Char.isDigit (String.explode label) then n else 0 | NONE => 0)
      val _ = curRule := "rule " ^ label
      val name = (case List.find (fn (Quote _, _) => true | _ => false) htoks of SOME (Quote s, _) => s | _ => "")
      val clsHint = (case List.rev (List.map #1 htoks) of Id c :: Sym ":" :: _ => c | _ => "")
      val body = List.filter (fn l => String.size (String.concat (String.tokens Char.isSpace l)) > 0) body
      fun isDash l = String.isPrefix "--" (String.concat (String.tokens Char.isSpace l))
      fun isComment l = String.isPrefix "comment" (String.concat (String.tokens Char.isSpace l))
      val (premLines, rest) = let fun go ([], acc) = (List.rev acc, []) | go (l :: ls, acc) = if isDash l then (List.rev acc, ls) else go (ls, l :: acc) in go (body, []) end
      val (conclLines, commentLines) = let fun go ([], acc) = (List.rev acc, []) | go (l :: ls, acc) = if isComment l then (List.rev acc, l :: ls) else go (ls, l :: acc) in go (rest, []) end
      val conclLine = String.concatWith " " conclLines
      val comment = String.concatWith " " (List.map (fn l => String.concatWith " " (String.tokens Char.isSpace l)) commentLines)
      val comment = (case lexLine (String.concatWith " " commentLines) of (Id "comment", _) :: (Quote s, _) :: _ => s | _ => comment)
      val allToks = List.concat (List.map lexLine (premLines @ [conclLine]))
      val hasFirst = hasOption (allToks, "<")
      val hasSecond = hasOption (allToks, "<<")
      val combos = (case (hasFirst, hasSecond) of
                      (false, false) => [(false, false)]
                    | (true, false) => [(false, false), (true, false)]
                    | (false, true) => [(false, false), (false, true)]
                    | (true, true) => [(false, false), (true, false), (false, true), (true, true)])
      val lines = premLines @ ["----"] @ conclLines
      (* the instance with every option present names the judgement of all instances of the rule: with the options absent,
         `vid` alone is a conbind, a condesc, an exdesc and (dynamically) a valdesc (rules 29, 30, 82, 83, 129, 176, 179, 180) *)
      val clsHint =
        if clsHint <> "" orelse List.length combos = 1 then clsHint
        else let val saved = !warnings
                 val (f, s) = List.last combos
                 val probe = (SOME (parseRuleInstance (number, label, name, 0, !curSem, premLines, conclLine, comment, lines, f, s, "", #file it))
                              handle Parse _ => NONE)
                 val _ = warnings := saved
             in case probe of SOME r => (case findJudg (#key (#concl r)) of SOME j => #cls j | NONE => "") | NONE => "" end
      val insts = List.map (fn ((f, s), i) => parseRuleInstance (number, label, name, i, !curSem, premLines, conclLine, comment, lines, f, s, clsHint, #file it)
                                              handle Parse m => fail ("rule " ^ label ^ " instance " ^ Int.toString i ^ ": " ^ m))
                           (ListPair.zip (combos, List.tabulate (List.length combos, fn i => i)))
    in rules := !rules @ insts; curRule := "";
       if replaces then () else logAdd ("rule " ^ label ^ (if name = "" then "" else " \"" ^ name ^ "\"")) end
    handle Parse m =>
      if String.isSubstring " replaces a rule " m orelse String.isSubstring "is already a rule of layer" m then raise Parse m   (* the composer's errors stop the load *)
      else (droppedRules := !droppedRules + 1; curRule := ""; warn ("rule dropped: " ^ m))

  (* ---------- execution ---------- *)
  fun parseExecution (body : string list) =
    List.app (fn l =>
      let val toks = lexLine l
      in case toks of
           (Id "mode", _) :: rest =>
             let val ts = List.map #1 rest
                 val (j, m) = (case splitTop (ts, Sym ":") of [j, m] => (j, m) | _ => ([], []))
             in modes := !modes @ [(String.concatWith " " (List.map tokText j), List.map tokText m)] end
         | (Id "premise", _) :: rest =>
             (* the kind is the text after the last gap *)
             let
               val kindWords = ["generator", "fresh", "function", "check", "lookup", "recursive"]
               fun split ([], cur) = (List.rev cur, [])
                 | split ((t, g) :: r, cur) =
                     if (case t of Id w => List.exists (fn k => k = w) kindWords | _ => false) andalso not (List.null cur)
                     then (List.rev cur, t :: List.map #1 r) else split (r, t :: cur)
               val (pattern, kindToks) = split (rest, [])
               val kindText = String.concatWith " " (List.map tokText kindToks)
               val _ = if List.null kindToks then warn ("execution: premise without a kind word (generator, fresh, function, check, lookup, recursive): " ^ String.concatWith " " (String.tokens Char.isSpace l)) else ()
             in
               if List.exists (fn t => t = Sym "|-") pattern then
                 (case kindToks of
                    Id "recursive" :: Id v :: more =>
                      let val call = parseJudg (if List.exists (fn Id "C" => true | _ => false) pattern then "static" else "dynamic", pattern, false, false)
                          val pol = String.concatWith " " (List.map tokText more)
                      in recursiveTable := !recursiveTable @ [(Con ("J", #ins call @ [#phrase call] @ #outs call), v, pol, String.concatWith " " (List.map tokText pattern))];
                         logAdd ("execution premise " ^ String.concatWith " " (String.tokens Char.isSpace l)) end
                  | _ => warn ("execution: unknown judgement-premise annotation: " ^ l))
               else
                 let val text = String.concatWith " " (List.map tokText pattern)
                     val pattern = List.concat (List.map (fn (ts, f) => if f then familySubst ts else ts) (splitPrems (List.map (fn t => (t, false)) pattern)))
                     val cond = parseCond (mk pattern)
                     val after = String.isSuffix "after" kindText orelse String.isSubstring ", after" kindText
                     val kind = String.concatWith " " (List.filter (fn w => w <> "after" andalso w <> ",") (String.tokens (fn c => Char.isSpace c orelse c = #",") kindText))
                 in premTable := !premTable @ [(cond, kind, after, text)]; logAdd ("execution premise " ^ String.concatWith " " (String.tokens Char.isSpace l)) end
             end
         | (Id "equality", _) :: rest => equalityLines := !equalityLines @ [String.concatWith " " (List.map (fn (t, _) => tokText t) rest)]
         | (Id "tail", _) :: (Id "rule", _) :: rest =>
             (* the rules by label: 93, or 54a and L3 of an extension *)
             let fun go ((Num n, _) :: (Id suffix, _) :: r) = (Int.toString n ^ suffix) :: go r   (* 54a lexes as 54 then a *)
                   | go ((Num n, _) :: r) = Int.toString n :: go r
                   | go ((Id l, _) :: r) = l :: go r
                   | go ((Sym ",", _) :: r) = go r
                   | go _ = []
             in case go rest of
                  [] => warn ("execution: tail rule without a label: " ^ l)
                | ls => (tailDeclared := !tailDeclared @ ls; logAdd ("execution tail rule " ^ String.concatWith ", " ls))
             end
         | [] => ()
         | _ => warn ("execution: unknown line: " ^ l)
      end handle Parse m => warn ("execution: " ^ m ^ " in: " ^ l)) body

  (* the conventions the engine expands are `state` and `packets` (6.7); `effect` (spec/ext/effects.rs) is recorded and
     not expanded; any other kind is a warning *)
  fun parseConvention (header : string) =
    (conventions := !conventions @ [header];
     logAdd ("convention " ^ String.concatWith " " (String.tokens Char.isSpace header));
     case lexLine header of
       (Id "convention", _) :: (Id "state", _) :: (Id s, _) :: (Sym ":", _) :: (Id c, _) :: _ => stateClass := c
     | (Id "convention", _) :: (Id "packets", _) :: rest =>
         let fun go ((Id "rule", _) :: (Num n, _) :: (Id suffix, _) :: r) = (Int.toString n ^ suffix) :: go r
               | go ((Id "rule", _) :: (Num n, _) :: r) = Int.toString n :: go r
               | go ((Id "rule", _) :: (Id l, _) :: r) = l :: go r
               | go ((Sym ";", _) :: _) = []
               | go (_ :: r) = go r
               | go [] = []
             (* `; also over the ... judgements X, Y and Z`: a layer extends the convention to judgements declared without
                it (spec/ext/lazy.rs: the pattern judgements, since rule L5 evaluates while matching); the phrase classes
                named after the `;` are the judgements of the current semantics, which gain the packet p in their result *)
             fun also [] = []
               | also ((Sym ";", _) :: r) = List.mapPartial (fn (Id c, _) => if isPhraseClass c then SOME c else NONE | _ => NONE) r
               | also (_ :: r) = also r
             val extra = also rest
             val sem = !curSem
             fun addPacket (outs : term list) : term list =
               List.map (fn t => case t of
                                   Con (n, []) => if String.isPrefix "$" n andalso not (List.exists (fn p => p = "p") (unionParts n))
                                                  then (case List.rev (unionParts (String.extract (n, 1, NONE))) of
                                                          "FAIL" :: rest => Con ("$" ^ String.concatWith "/" (List.rev rest @ ["p", "FAIL"]), [])
                                                        | parts => Con ("$" ^ String.concatWith "/" (List.rev parts @ ["p"]), []))
                                                  else t
                                 | _ => t) outs
         in exempt := go rest;
            List.app (fn c =>
              if List.exists (fn j => #sem j = sem andalso #cls j = c) (!judgs) then
                (judgs := List.map (fn j => if #sem j = sem andalso #cls j = c andalso not (#packets j)
                                            then {sem = #sem j, cls = #cls j, ins = #ins j, outs = addPacket (#outs j), state = #state j, packets = true,
                                                  title = #title j, key = #key j, file = #file j}
                                            else j) (!judgs);
                 logAdd ("convention packets over " ^ sem ^ "/" ^ c))
              else warn ("convention packets: no judgement of the class " ^ c ^ " in the " ^ sem ^ " semantics")) extra
         end
     | (Id "convention", _) :: (Id "effect", _) :: _ => ()
     | (Id "convention", _) :: (Id kind, _) :: _ => warn ("convention of an unknown kind `" ^ kind ^ "` (state, packets, effect): " ^ String.concatWith " " (String.tokens Char.isSpace header))
     | _ => warn ("convention without a kind: " ^ String.concatWith " " (String.tokens Char.isSpace header)))

  (* ---------- restriction / reading / derived ---------- *)
  fun quoted (s : string) : string =
    (case String.fields (fn c => c = #"\"") s of _ :: q :: _ => q | _ => "")

  fun parseRestriction (it : item) =
    let val words = String.tokens Char.isSpace (#header it)
        val name = (case words of _ :: n :: _ => n | _ => "")
        val warning = (case words of _ :: _ :: w :: _ => w = "warning" | _ => false)
        val text = String.concatWith " " (String.tokens Char.isSpace (quoted (String.concatWith " " (#header it :: #body it))))
    in restrictions := !restrictions @ [{name = name, warning = warning, text = text}]; logAdd ("restriction " ^ name) end

  (* `reading NAME "title"`, or `reading NAME replaces OLD "title"` in a layer; a layer's reading of a name an earlier layer
     declared replaces it (D12).  A first body line `engine WORD` is the form the engine takes (docs/spec.md, `reading`). *)
  fun parseReading (it : item) =
    let val h = #header it
        fun quoteAt i = if i >= String.size h then i else if String.sub (h, i) = #"\"" then i else quoteAt (i + 1)
        val words = List.tl (String.tokens Char.isSpace (String.substring (h, 0, quoteAt 0)))
        val (nameWords, old) = (let fun go ([], acc) = (List.rev acc, NONE)
                                      | go ("replaces" :: rest, acc) = (List.rev acc, SOME (String.concatWith " " rest))
                                      | go (w :: rest, acc) = go (rest, w :: acc)
                                in go (words, []) end)
        val name = String.concatWith " " nameWords
        val title = quoted h
        val body = List.filter (fn l => String.size (String.concat (String.tokens Char.isSpace l)) > 0) (#body it)
        (* the leading lines `engine WORD`, `section TEXT`, `programs NAMES` and `book TEXT`, in any order, before the prose
           (docs/spec.md, `reading`): the engine's form, the book's section or rule, the programs that show the reading
           (the Deviations table of M10, --deviations), and, for a reading a layer adds, the book's own position *)
        fun heads (ls, acc as (e, sc, pr, bk)) =
          (case ls of
             l :: rest =>
               (case String.tokens Char.isSpace l of
                  ["engine", w] => heads (rest, (w, sc, pr, bk))
                | "section" :: ws => heads (rest, (e, String.concatWith " " ws, pr, bk))
                | "programs" :: ws => heads (rest, (e, sc, String.concatWith " " ws, bk))
                | "book" :: ws => heads (rest, (e, sc, pr, String.concatWith " " ws))
                | _ => (acc, ls))
           | [] => (acc, ls))
        val ((engine, section, programs, book), body) = heads (body, ("", "", "", ""))
        fun show (r : reading) = #name r ^ " \"" ^ #title r ^ "\"" ^ (if #engine r = "" then "" else " (engine " ^ #engine r ^ ")")
        val new = {name = name, title = title, text = String.concatWith "\n" body, engine = engine,
                   section = section, programs = programs, book = book, layer = !curLayer}
        val oldName = (case old of SOME oldN => oldN | NONE => name)
        val existing = List.find (fn r => #name r = oldName) (!readings)
    in
      case (old, existing) of
        (SOME oldN, NONE) => fail ("reading " ^ name ^ " replaces " ^ oldN ^ ", which no earlier layer declares")
      | (_, SOME r) =>
          if #layer r = !curLayer then fail ("reading " ^ oldName ^ " is declared twice in layer " ^ !curLayer)
          else (readings := List.map (fn r' => if #name r' = oldName then new else r') (!readings);
                replaced := !replaced @ [(!curLayer, r, new)];
                logLayer ("reading", show r ^ " (" ^ #layer r ^ ")", show new))
      | (NONE, NONE) => (readings := !readings @ [new]; logAdd ("reading " ^ show new))
    end
  (* the engine word of the reading in force whose name begins with a prefix ("8." for 8.interactive / 8.batch) *)
  fun engineWord (prefix : string) : string =
    (case List.find (fn r => String.isPrefix prefix (#name r) andalso #engine r <> "") (!readings) of SOME r => #engine r | NONE => "")
  (* the engine word of the reading in force among several names (E.default, which the Rune layer replaces by E.topdec) *)
  fun engineWordOf (names : string list) : string =
    (case List.find (fn r => List.exists (fn n => n = #name r) names andalso #engine r <> "") (!readings) of SOME r => #engine r | NONE => "")

  (* `derived CLASS FORM ==> EQUIVALENT "note"`, or `derived CLASS context FORM ==> ...` for a form the reference parser
     rewrites in context over productions the grammar has (spec/ext/lazy.rs: val rec with lazy members, the constructors
     of a lazy datatype), which adds no production (specgrammar.sml) *)
  fun parseDerived (it : item) =
    let val words = String.tokens Char.isSpace (#header it)
        val cls = (case words of _ :: c :: _ => c | _ => "")
        val context = (case words of _ :: _ :: "context" :: _ => true | _ => false)
    in derived := !derived @ [{cls = cls, text = String.concatWith "\n" (#header it :: #body it), context = context}];
       logAdd ("derived " ^ String.concatWith " " (String.tokens Char.isSpace (#header it))) end

  (* the `parsing` section (docs/spec.md): one declaration per line, `KIND TEXT`, a line that begins with none of the
     kind words continuing the line before it; the reference parser reads the text (specgrammar.sml) *)
  val parsingKinds = ["precedence", "longest", "sequence", "level", "sharing", "prefer"]
  fun parseParsing (it : item) =
    let
      fun words l = String.tokens Char.isSpace l
      fun add (l : string) =
        case words l of
          [] => ()
        | w :: rest =>
            if List.exists (fn k => k = w) parsingKinds then
              (parsing := !parsing @ [{kind = w, text = String.concatWith " " rest, file = #file it}];
               logAdd ("parsing " ^ w ^ " " ^ String.concatWith " " rest))
            else (case List.rev (!parsing) of
                    last :: earlier => parsing := List.rev ({kind = #kind last, text = #text last ^ " " ^ String.concatWith " " (w :: rest), file = #file last} :: earlier)
                  | [] => warn ("parsing: a line without a kind word (" ^ String.concatWith ", " parsingKinds ^ "): " ^ String.concatWith " " (w :: rest)))
    in List.app add (#body it) end

  (* ---------- the basis section: the initial bases in the book's notation ---------- *)
  (* types and type schemes as Appendix C writes them: 'a, ''a, ty1 * ty2, ty -> ty, ty tycon, (ty, ty) tycon, {}, {lab : ty, ...};
     maps {vid |-> (sigma, is), ...}; tuples; Lambda (). {}; forall 'a. ty *)
  val tyKeywords = ["infix", "infixr", "if", "otherwise", "and", "or", "the"]
  fun parseTyScheme (p : pstate) : term =
    case peek p of
      SOME (Id "forall") => (adv p; let val vs = tyvarsUntilDot p in Con ("forall", [Con ("tyvars", vs), parseTy p]) end)
    | SOME (Id "Lambda") => (adv p; let val vs = tyvarsUntilDot p in Con ("Lambda", [Con ("tys", vs), parseTy p]) end)
    | _ => parseTy p
  and tyvarsUntilDot p =
    let fun go acc = case next p of
              Sym "." => List.rev acc
            | Id s => go (Con ("tyvar", [Str s]) :: acc)
            | Sym "(" => go acc | Sym ")" => go acc | Sym "," => go acc
            | t => fail ("type scheme: unexpected " ^ tokText t)
    in go [] end
  and parseTy p = let val a = parseTyProd p in case peek p of SOME (Sym "->") => (adv p; Con ("->", [a, parseTy p])) | _ => a end
  and parseTyProd p =
    let val a = parseTyApp p
        fun more acc = case peek p of SOME (Sym "*") => (adv p; more (parseTyApp p :: acc)) | _ => List.rev acc
        val xs = more [a]
    in case xs of [x] => x | _ => Con ("rec", [mapOf (ListPair.zip (List.tabulate (List.length xs, fn i => ofInt (i + 1)), xs))]) end
  and parseTyApp p =
    let val a = parseTyAtom p
        fun post t = case peek p of
              SOME (Id s) => if String.isPrefix "'" s orelse String.isPrefix "#" s orelse List.exists (fn k => k = s) tyKeywords then t
                             else (adv p; post (Con ("con", [Con ("tys", [t]), Str s])))
            | _ => t
    in post a end
  and parseTyAtom p =
    case next p of
      Id s => if String.isPrefix "'" s then Con ("tyvar", [Str s])
              else if String.isPrefix "#" s then Con (String.extract (s, 1, NONE), [])
              else Str s
    | Sym "=" => Str "=" | Sym "::" => Str "::" | Sym ":=" => Con (":=", []) | Sym "~" => Str "~" | Sym "!" => Str "!" | Sym "<>" => Str "<>"
    | Sym "+" => Str "+" | Sym "-" => Str "-" | Sym "*" => Str "*" | Sym "/" => Str "/"
    | Sym "<" => Str "<" | Sym ">" => Str ">" | Sym "<=" => Str "<=" | Sym ">=" => Str ">="
    | Num n => ofInt n
    | Sym "{" =>
        (case peek p of
           SOME (Sym "}") => (adv p; Map ME)
         | _ =>
           let val k = parseTyAtom p
           in case peek p of
                SOME (Sym ":") =>        (* a record type *)
                  let fun fields (k, acc) = let val _ = expect (p, Sym ":") val v = parseTyScheme p val acc = (k, v) :: acc
                                            in case peek p of SOME (Sym ",") => (adv p; fields (parseTyAtom p, acc)) | _ => (expect (p, Sym "}"); Con ("rec", [mapOf (List.rev acc)])) end
                  in fields (k, []) end
              | SOME (Sym "|->") =>      (* a finite map *)
                  let fun entries (k, acc) = let val _ = expect (p, Sym "|->") val v = parseTyScheme p val acc = (k, v) :: acc
                                             in case peek p of SOME (Sym ",") => (adv p; entries (parseTyAtom p, acc)) | _ => (expect (p, Sym "}"); mapOf (List.rev acc)) end
                  in entries (k, []) end
              | SOME (Sym ",") =>        (* a set *)
                  let fun more acc = case peek p of SOME (Sym ",") => (adv p; more (parseTyAtom p :: acc)) | _ => (expect (p, Sym "}"); setOf (List.rev acc))
                  in more [k] end
              | _ => (expect (p, Sym "}"); setOf [k])
           end)
    | Sym "(" =>
        (case peek p of
           SOME (Sym ")") => (adv p; Con ("tys", []))
         | _ =>
           let fun items acc = let val t = parseTyScheme p in case peek p of SOME (Sym ",") => (adv p; items (t :: acc)) | _ => (expect (p, Sym ")"); List.rev (t :: acc)) end
               val ts = items []
           in case (ts, peek p) of
                (_, SOME (Id s)) => if String.isPrefix "'" s orelse String.isPrefix "#" s orelse List.exists (fn k => k = s) tyKeywords then (case ts of [t] => t | _ => Con ("tuple", ts))
                                    else (adv p; Con ("con", [Con ("tys", ts), Str s]))
              | ([t], _) => t
              | _ => Con ("tuple", ts)
           end)
    | t => fail ("basis: unexpected " ^ tokText t)

  fun parseBasis (it : item) =
    let
      val sem = (case String.tokens Char.isSpace (#header it) of _ :: s :: _ => s | _ => "")
      fun entry (kind, name, value, text) = (basis := !basis @ [{sem = sem, kind = kind, name = name, value = value, text = text}];
                                             logAdd ("basis " ^ sem ^ " " ^ kind ^ (if name = "" then "" else " " ^ name)))
      fun tryParse (f : unit -> term) : term option = SOME (f ()) handle Parse _ => NONE
      fun line (l : string) =
        let val toks = List.map #1 (lexLine l)
            val text = String.concatWith " " (String.tokens Char.isSpace l)
        in
          case toks of
            [] => ()
          | Id "tyname" :: Id n :: Sym ":" :: Num k :: rest =>
              entry ("tyname", n, SOME (Con ("tyname", [Str n, ofInt k, Str (if List.exists (fn Id "equality" => true | _ => false) rest then "equality" else "")])), text)
          | Id "APPLY" :: Sym "(" :: b :: Sym "," :: rest =>
              let val (argToks, _) = (case splitTopKeep (rest, Sym "=") of a :: r => (a, r) | _ => (rest, []))
                  val argToks = (case List.rev argToks of Sym ")" :: r => List.rev r | _ => argToks)
                  val arg = tryParse (fn () => let val p = mk argToks val t = parseTyScheme p in t end)
              in entry ("APPLY", tokText b, arg, text) end
          | Id "class" :: n :: rel :: rest =>
              (* class Int >= {int} ; class Num = Word union Real union Int *)
              let val names = List.mapPartial (fn Id x => if x = "union" then NONE else SOME (Str x) | _ => NONE) rest
              in entry ("class", tokText n, SOME (Con ("class", [Str (tokText rel), setOf names])), text) end
          | Id "default" :: rest =>
              let fun pairs (Id c :: Id t :: r) = (Str c, Str t) :: pairs r | pairs _ = []
              in entry ("default", "", SOME (mapOf (pairs rest)), text) end
          | Id env :: n :: Sym "|->" :: rest =>
              let val p = mk rest
                  val v = tryParse (fn () => parseTyScheme p)
                  val fix = (case peek p of SOME (Id "infix") => "infix" | SOME (Id "infixr") => "infixr" | _ => "")
              in entry (env, tokText n, v, text ^ (if fix = "" then "" else "")) end
          | n :: Sym "=" :: rest =>
              let val v = tryParse (fn () => let val p = mk rest in parseTyScheme p end)
              in entry ("=", tokText n, v, text) end
          | _ => warn ("basis: unread line: " ^ text)
        end
    in List.app line (#body it) end

  (* ---------- mode analysis: which metavariables are determined where ---------- *)
  fun analyse (r : rule) : rule =
    let
      val det : string list ref = ref []
      (* a sequence X1 ... Xn of the phrase determines the vector X^(k) and conversely (rules 22, 78) *)
      fun add1 m = if List.exists (fn x => x = m) (!det) then () else det := m :: !det
      fun addSeq m =
        if isVector m then (add1 (baseName m ^ "1"); add1 (baseName m ^ "n"))
        else if String.size m > 1 andalso (String.isSuffix "1" m orelse String.isSuffix "n" m) andalso not (String.isSuffix "^(k)" m) then
          let val b = String.substring (m, 0, String.size m - 1)
          in if List.exists (fn x => x = b ^ "1") (!det) andalso List.exists (fn x => x = b ^ "n") (!det) then add1 (b ^ "^(k)") else () end
        else ()
      fun add ms = List.app (fn m => (add1 m; addSeq m)) ms
      fun known ms = List.all (fn m => List.exists (fn x => x = m) (!det)) ms
      fun unknown ms = List.filter (fn m => not (List.exists (fn x => x = m) (!det))) ms
      val rn = "rule " ^ #label r ^ "." ^ Int.toString (#inst r)
      fun viol s = modeViolations := (rn ^ ": " ^ s) :: !modeViolations
      val c = #concl r
      val _ = add (List.concat (List.map metasOf (#ins c)))
      val _ = add (metasOf (#phrase c))
      val _ = (case #st c of SOME (s, _) => add (metasOf s) | NONE => ())
      (* vectors determine their length k *)
      fun addVec ms = List.app (fn m => if isVector m then add ["k"] else ()) ms
      val _ = addVec (!det)
      fun condKind (cond, kind, text) : kind =
        case cond of
          Con ("@>", [sigma, tau]) =>
            (if known (metasOf sigma) then () else viol ("generator `" ^ text ^ "`: " ^ String.concatWith "," (unknown (metasOf sigma)) ^ " not determined");
             add (metasOf tau); addVec (metasOf tau); KGen)
        | Con ("@forall", [pat, set, _]) =>
            if known (metasOf set) then KCheck
            else (viol ("check `" ^ text ^ "` on undetermined " ^ String.concatWith "," (unknown (metasOf set)) ^ "; delayed"); KDelayed)
        | Con ("@iterate", [a, b]) => (condKind (a, kind, text); condKind (b, kind, text); KDelayed)   (* an iterated family: each member as the first *)
        | Con ("@=", [l, rr]) =>
            (case kind of
               KFresh v => (add [v]; kind)
             | KCheck => if known (metasOf cond) then KCheck else (viol ("check `" ^ text ^ "` on undetermined " ^ String.concatWith "," (unknown (metasOf cond)) ^ "; delayed"); KDelayed)
             | _ =>
               if known (metasOf rr) then (add (metasOf l); addVec (metasOf l); KFun true)
               else if known (metasOf l) then (add (metasOf rr); addVec (metasOf rr); KFun false)
               else (viol ("side condition `" ^ text ^ "`: neither side determined (" ^ String.concatWith "," (unknown (metasOf cond)) ^ "); delayed"); KDelayed))
        | Con ("@notin", [x, s]) =>
            (case kind of
               KFresh v => (add [v]; kind)
             | _ => if known (metasOf cond) then KCheck else (viol ("check `" ^ text ^ "` on undetermined " ^ String.concatWith "," (unknown (metasOf cond)) ^ "; delayed"); KDelayed))
        | Con ("@>=<", [sg, e', e]) => (add (metasOf e'); KFun true)
        | Con ("@funsiginst", [phi, r, e, e'']) => (add (metasOf r); add (metasOf e''); KFun true)
        | Con ("@in", [x, s]) =>
            (case kind of
               KGen => (if known (metasOf s) then () else viol ("generator `" ^ text ^ "`: " ^ String.concatWith "," (unknown (metasOf s)) ^ " not determined");
                        add (metasOf x); KGen)       (* t in {t1, ..., tn}: t is chosen (rule 78) *)
             | _ => if known (metasOf cond) then KCheck else (viol ("check `" ^ text ^ "` on undetermined " ^ String.concatWith "," (unknown (metasOf cond)) ^ "; delayed"); KDelayed))
        | _ => if known (metasOf cond) then KCheck
               else (viol ("check `" ^ text ^ "` on undetermined " ^ String.concatWith "," (unknown (metasOf cond)) ^ "; delayed"); KDelayed)
      fun doPrem (p : prem) : prem =
        case p of
          PJ {call, after, recursive, text} =>
            let
              val ins = List.concat (List.map metasOf (#ins call)) @ metasOf (#phrase call) @ (case #st call of SOME (s, _) => metasOf s | NONE => [])
              val recVar = (case recursive of SOME (v, _) => [v] | NONE => [])
              val u = List.filter (fn m => not (List.exists (fn v => v = m) recVar)) (unknown ins)
              val _ = if List.null u then () else viol ("premise `" ^ text ^ "`: input metavariable(s) " ^ String.concatWith ", " u ^ " not yet determined")
              val outs = List.concat (List.map metasOf (#outs call)) @ (case #st call of SOME (_, s') => metasOf s' | NONE => [])
            in add outs; addVec outs; p end
        | PFam {call, text} =>
            let val ins = List.concat (List.map metasOf (#ins call))
                val _ = if known ins then () else viol ("family premise `" ^ text ^ "`: inputs not determined")
            in add (List.concat (List.map metasOf (#outs call))); p end
        | PS {cond, kind, after, text} => PS {cond = cond, kind = condKind (cond, kind, text), after = after, text = text}
      val isAfter = (fn PJ {after, ...} => after | PS {after, ...} => after | _ => false)
      val (now, later) = List.partition (fn p => not (isAfter p)) (#prems r)
      val prems' = List.map doPrem now @ List.map doPrem later
      val outs = List.concat (List.map metasOf (#outs c)) @ (case #st c of SOME (_, s') => metasOf s' | NONE => [])
      val fresh = unknown outs
    in
      {number = #number r, label = #label r, name = #name r, inst = #inst r, sem = #sem r, prems = prems', concl = c, comment = #comment r,
       lines = #lines r, exempt = #exempt r, outFresh = fresh,
       tail = List.exists (fn l => l = #label r) (!tailDeclared) andalso tailShape (#sem r, prems', c), file = #file r, info = ref NONE}
    end

  (* ---------- the files ---------- *)
  fun readFile (path : string) : string =
    let val ins = TextIO.openIn path
        val text = TextIO.inputAll ins
        val _ = TextIO.closeIn ins
    in text end

  fun loadFiles (paths : string list) =
    let
      val items = List.concat (List.map (fn p => (files := !files @ [p]; sections (p, readFile p))) paths)
      fun bodyText (it : item) = String.concatWith "\n" (#header it :: #body it)
      val keywords = ["spec", "syntax", "grammar", "objects", "metavars", "define", "semantics", "judgement", "convention",
                      "rule", "derived", "fixity", "execution", "reading", "restriction", "basis", "parsing"]
      val _ = List.app (fn it => if List.exists (fn k => k = #kw it) keywords then ()
                                 else warn ("unknown section keyword `" ^ #kw it ^ "` in " ^ #file it ^ ": " ^ String.concatWith " " (String.tokens Char.isSpace (#header it)))) items
      (* the layers (D12): a file's `spec X` header makes it a file of the base layer, named by X up to its first dot
         (SML97.Core, SML97.Modules and SML97.Programs are the base SML97); `spec Y extends X` opens the layer Y over
         the layer X, which must be loaded before it.  A file without a header belongs to the layer of the file before it. *)
      val _ = List.app (fn path =>
                let val hdr = List.find (fn it => #kw it = "spec" andalso #file it = path) items
                    val words = (case hdr of SOME it => List.tl (String.tokens Char.isSpace (#header it)) | NONE => [])
                    val _ = (case hdr of SOME it => specNames := !specNames @ [String.concatWith " " words] | NONE => ())
                    val (name, base) =
                      (case words of
                         [n] => (let fun dot i = if i >= String.size n orelse String.sub (n, i) = #"." then i else dot (i + 1)
                                 in String.substring (n, 0, dot 0) end, "")
                       | [n, "extends", b] => (n, b)
                       | [] => (case !layers of [] => ("base", "") | ls => (#name (List.last ls), ""))
                       | _ => fail ("spec header of " ^ path ^ ": `spec NAME` or `spec NAME extends NAME`"))
                in
                  layerOfFile := !layerOfFile @ [(path, name)];
                  case findLayer name of
                    SOME l => #files l := !(#files l) @ [path]
                  | NONE =>
                      (if base = "" orelse isSome (findLayer base) then ()
                       else fail ("layer " ^ name ^ " (" ^ path ^ ") extends " ^ base ^ ", which no file before it declares");
                       layers := !layers @ [{name = name, base = base, files = ref [path], log = ref []}])
                end) paths
      fun layerOf (it : item) = (case List.find (fn (f, _) => f = #file it) (!layerOfFile) of SOME (_, l) => l | NONE => "")
      (* every pass sets the layer of the item it reads, for the log *)
      val items = items
      fun each (f : item -> unit) = List.app (fn it => (curLayer := layerOf it; f it)) items
      (* pass 1: classes *)
      val _ = each (fn it => case #kw it of
                                   "spec" => ()
                                 | "syntax" => parseSyntax (#body it)
                                 | "grammar" => predeclareGrammar (#body it)
                                 | "objects" => parseObjects (#body it)
                                 | "metavars" => parseMetavars (#body it)
                                 | _ => ())
      val _ = if isMetavar "k" then () else declareClass ("k", "nat")
      val _ = if isMetavar "i" then () else declareClass ("i", "nat")
      (* pass 2: grammar, defines and the sections kept as text *)
      val _ = curSem := "static"
      val _ = each (fn it =>
                case #kw it of
                  "semantics" => curSem := (case String.tokens Char.isSpace (#header it) of [_, s] => s | _ => "static")
                | "grammar" => (parseGrammar (#body it); textSections := ("grammar", bodyText it) :: !textSections)
                | "define" => (parseDefine it; textSections := ("define", bodyText it) :: !textSections)
                | "syntax" => textSections := ("syntax", bodyText it) :: !textSections
                | "objects" => (textSections := ("objects", bodyText it) :: !textSections; objectSections := !objectSections @ [(!curSem, bodyText it)])
                | "derived" => (parseDerived it; textSections := ("derived", bodyText it) :: !textSections)
                | "parsing" => (parseParsing it; textSections := ("parsing", bodyText it) :: !textSections)
                | "fixity" => (fixityLines := !fixityLines @ List.filter (fn l => String.size (String.concat (String.tokens Char.isSpace l)) > 0) (#body it); textSections := ("fixity", bodyText it) :: !textSections)
                | "restriction" => parseRestriction it
                | "basis" => (parseBasis it handle Parse m => warn ("basis: " ^ m))
                | _ => ())
      (* pass 3: semantics / judgements / conventions / execution (before rules: the kind table) *)
      val _ = curSem := "static"
      val _ = each (fn it =>
                case #kw it of
                  "semantics" => curSem := (case String.tokens Char.isSpace (#header it) of [_, s] => s | _ => "static")
                | "judgement" => (parseJudgDecl it handle Parse m => warn ("judgement `" ^ #header it ^ "`: " ^ m))
                | "convention" => parseConvention (#header it)
                | "execution" => parseExecution (#body it)
                | "reading" => parseReading it
                | _ => ())
      (* pass 4: rules; then the composition is complete and the mode analysis runs over it *)
      val _ = curSem := "static"
      val _ = each (fn it =>
                case #kw it of
                  "semantics" => curSem := (case String.tokens Char.isSpace (#header it) of [_, s] => s | _ => "static")
                | "rule" => parseRule it
                | _ => ())
      val _ = curLayer := ""
      val _ = rules := List.map analyse (!rules)
      val _ = SpecUnify.phraseClasses := List.filter (fn c => c <> "tyseq" andalso c <> "tyvarseq") (!phraseClasses)
      val _ = SpecUnify.rebuildCheckers ()      (* the sort sets interned while parsing now know the phrase classes *)
    in () end

  fun load (path : string) = loadFiles [path]

  fun rulesFor (key : string) : rule list = List.filter (fn r => #key (#concl r) = key) (!rules)

  (* the loader's state as before any file was read, so that a second specification can be loaded in one run: the
     self-parse of M12 (selfparse.sml) loads spec/runespec/runespec.rs for its grammar, then the files it checks *)
  fun reset () =
    (classOfTbl := []; metaTbl := []; phraseClasses := [];
     funNames := ["Dom", "Ran", "tynames", "tyvars", "arity", "Rec", "Clos", "Inter", "type", "val", "APPLY", "nonexpansive", "skeleton"];
     constNames := []; reservedWords := []; syntaxClasses := []; prods := []; judgs := []; rules := []; readings := []; replaced := [];
     restrictions := []; derived := []; parsing := []; defines := []; basis := []; conventions := []; fixityLines := [];
     modes := []; premTable := []; recursiveTable := []; equalityLines := []; stateClass := "State"; exempt := [];
     tailDeclared := []; curSem := "static"; warnings := []; modeViolations := []; specNames := []; files := [];
     textSections := []; curRule := ""; layers := []; curLayer := ""; layerOfFile := []; ruleLayer := [];
     droppedRules := 0; sortsMemo := StringMap.empty)
end
