(* specgrammar.sml -- the grammar of the reference parser, built at load time
   from the loaded specification (runespec M6; docs/spec.md, `parsing`):
   the bare productions of the `grammar` sections with the book's options
   expanded and the iterated phrases X1 ... Xn as helper nonterminals, the
   derived forms of the `derived` sections as productions of their class
   (specparse.sml rewrites a parse of one to the equivalent form), the
   function-clause bindings of Appendix B's Figure 21 with its note, and the
   declarations of the `parsing` sections (precedence, longest, sequence,
   level, sharing, prefer) compiled to the predicates the Earley parser takes:
   productions pruned while the chart is built, attributes of derivations
   with the predicates over them.  The terminal symbols are classes over the
   tokens, which specparse.sml matches against Rune's lexer's tokens with the
   reserved words of the `syntax` sections and the fixity environment of
   Section 2.6. *)
structure SpecGrammar =
struct
  structure R = Rules
  structure P = RsParse
  structure E = Earley

  (* ---- the shape of a production: what each symbol is for the term it yields ---- *)
  datatype shape =
      Kw of string                            (* a reserved word or symbol *)
    | Cls of string * string * string         (* an identifier class: class, decorated name, role ("", infix, nonfix, any) *)
    | Ph of string * string                   (* a phrase class: class, decorated name *)
    | Opt of shape list                       (* <...> *)
    | Vec of {cls : string, seg : shape list, sep : shape list, min : int, name : string,
              last : shape list}                (* X1 sep ... sep Xn: the segment, the separator, the bound, the helper's name, the last segment as written (longstridk) *)

  (* the layout of one expansion (one Earley production): options present or absent, the vector present or absent *)
  datatype piece =
      PKw of string
    | PCls of string * string * string
    | PPh of string * string
    | POpt of piece list option * bool        (* the pieces when present; whether a nonterminal is inside *)
    | PVec of {cls : string, name : string, present : bool}

  datatype origin =
      Bare of R.production                    (* a production of the `grammar` sections *)
    | Derived of string                       (* a derived form, by its form id cls/text *)
    | Helper of {seg : piece list, sep : piece list, nsegs : int, recursive : bool}   (* a vector helper: nsegs segments, or one and the rest *)
    | Special of string                       (* the function-clause productions and `_prim` *)

  type info = {name : string, cls : string, origin : origin, pieces : piece list,
               level : int, assoc : string, stratum : int,    (* from `precedence`: 0 when unlisted *)
               listed : bool, prefix : bool, transparent : bool,
               operand : (int * string) option}               (* a helper whose segments are operands of a form: (level, class) *)

  type parsingDecl = {kind : string, text : string, file : string}

  (* ---- the grammar built ---- *)
  val grammar : E.grammar option ref = ref NONE
  val infos : info vector ref = ref (Vector.fromList [])
  val longest : string list ref = ref []                          (* the classes declared `longest` *)
  val extraReserved : string list ref = ref []                    (* reserved words of the spec that Rune's lexer gives as identifiers *)
  val warnings : string list ref = ref []
  val derivedRead : (string * string) list ref = ref []           (* the derived forms read as productions: (class, form id) *)
  val derivedSkipped : string list ref = ref []                   (* the derived lines no production was read from *)
  val derivedContext : string list ref = ref []                   (* the derived lines marked `context`: rewritten by specparse.sml over the grammar's productions *)
  val productionsByName : (string * int list) list ref = ref []   (* loader name -> the Earley productions of its expansions *)
  val declsUsed : (string * string) list ref = ref []             (* (kind, text) of every parsing line read *)

  fun warn s = warnings := s :: !warnings

  (* ---- the identifier classes of the grammar ---- *)
  val idClasses = ["vid", "longvid", "tycon", "longtycon", "strid", "longstrid", "sigid", "funid", "lab", "tyvar", "scon"]
  (* the book's identifier classes, whose tokens specparse.sml matches against Rune's lexer; a metavariable of any other
     lexical class a `syntax` section declares (the self-specification's word, num, nl, ...; M12, selfparse.sml) is a
     terminal class too, matched by the token level of the file it describes *)
  fun isIdClassName c = List.exists (fn x => x = c) idClasses orelse (P.isMetavar c andalso not (P.isIdClass (P.classOf c)) andalso P.isLexClass (P.classOf c))
  fun isSeqClass c = c = "tyseq" orelse c = "tyvarseq"

  (* the terminal class of an identifier symbol, as specparse.sml reads it: i:CLASS:ROLE[:=] *)
  fun clsTerm (c, role, eqOk) = "i:" ^ c ^ ":" ^ role ^ (if eqOk then ":=" else "")
  fun kwTerm t = "k:" ^ t

  (* ---- reading the symbols of a form: the derived lines' texts, and the loader's syms ---- *)
  (* the index letter of X1 ... Xn: `expn`, `longstridk` *)
  fun indexed (s : string) : string option =
    if String.size s > 1 then
      let val c = String.sub (s, String.size s - 1)
          val b = String.substring (s, 0, String.size s - 1)
      in if Char.isAlpha c andalso not (Char.isUpper c) andalso P.isMetavar b
            andalso (P.isPhraseClass (P.classOf b) orelse isIdClassName (R.baseName b) orelse R.baseName b = "d")
         then SOME b else NONE
      end
    else NONE
  fun stripDigits (s : string) = R.baseName s

  (* a metavariable of the grammar: its base name is a phrase class or an identifier class *)
  fun symOf (s : string) : shape option =
    let val b = stripDigits s
    in if b = "fvalbind" then SOME (Ph ("fvalbind", s))      (* Figure 17's class, declared by its derived line, not by a grammar section *)
       else if P.isMetavar s andalso P.isPhraseClass (P.classOf s) andalso not (isIdClassName b) then SOME (Ph (P.classOf s, s))
       else if P.isMetavar s andalso (isIdClassName b orelse P.classOf s = "SCon") then SOME (Cls (b, s, ""))
       else if b = "d" then SOME (Cls ("d", s, ""))
       else (case indexed s of
               SOME base => (case symOf base of
                               SOME (Ph (c, _)) => SOME (Ph (c, s))
                             | SOME (Cls (c, _, r)) => SOME (Cls (c, s, r))
                             | _ => NONE)
             | NONE => NONE)
    end

  (* the shapes of a token list (a derived form's text or a parsing line's form), options nested *)
  fun shapesOfToks (toks : P.tok list) : shape list =
    let
      fun go ([], acc, _) = (List.rev acc, [])
        | go (P.Sym ">" :: rest, acc, depth) = if depth > 0 then (List.rev acc, rest) else go (rest, Kw ">" :: acc, depth)
        | go (P.Sym "<" :: rest, acc, depth) =
            let val (inner, rest') = go (rest, [], depth + 1) in go (rest', Opt inner :: acc, depth) end
        | go (P.Id s :: rest, acc, depth) =
            if P.isReserved s then go (rest, Kw s :: acc, depth)
            else (case symOf s of SOME sh => go (rest, sh :: acc, depth) | NONE => go (rest, Kw s :: acc, depth))
        | go (P.Sym s :: rest, acc, depth) = go (rest, Kw s :: acc, depth)
        | go (P.Num n :: rest, acc, depth) = go (rest, Kw (Int.toString n) :: acc, depth)
        | go (P.Quote _ :: rest, acc, depth) = go (rest, acc, depth)
      val (ss, _) = go (toks, [], 0)
    in ss end

  (* the shapes of the loader's symbols (base names only) *)
  fun shapesOfSyms (syms : R.sym list) : shape list =
    List.map (fn R.T "d" => Cls ("d", "d", "")
               | R.T s => Kw s
               | R.N c => if isIdClassName c then Cls (c, c, "")
                          else if P.isPhraseClass c then Ph (c, c)      (* a declared class is never an indexed name: the self-specification's anys is not any + s *)
                          else (case indexed c of SOME b => if isIdClassName b then Cls (b, c, "") else Ph (b, c) | NONE => Ph (c, c))
               | R.Opt inner => Opt (shapesOfSyms inner)) syms

  (* the lower bound of a vector from the quoted note: `n >= 2`, `k >= 2`; 1 when none *)
  fun minOfTitle (title : string) : int =
    let val toks = P.lexLine title
        fun go ((P.Sym ">=", _) :: (P.Num n, _) :: _) = n
          | go (_ :: rest) = go rest
          | go [] = 1
    in go toks end

  (* the text of a shape list, for names: base names, options in brackets *)
  fun textOf (shs : shape list) : string =
    String.concatWith " " (List.map (fn Kw s => s | Cls (_, n, _) => n | Ph (_, n) => n
                                      | Opt inner => "<" ^ textOf inner ^ ">"
                                      | Vec {seg, sep, ...} => textOf seg ^ " " ^ textOf sep ^ " ... " ^ textOf sep ^ " " ^ textOf (List.map indexSeg seg)) shs)
  and indexSeg sh = (case sh of Cls (c, n, r) => Cls (c, n ^ "n", r) | Ph (c, n) => Ph (c, n ^ "n") | x => x)
  fun baseText (shs : shape list) : string =
    String.concatWith " " (List.map (fn Kw s => s | Cls (c, _, _) => c | Ph (c, _) => c | Opt inner => "<" ^ baseText inner ^ ">"
                                      | Vec {seg, sep, last, ...} => baseText seg ^ (if List.null sep then "" else " " ^ baseText sep) ^ " ..." ^ (if List.null sep then "" else " " ^ baseText sep) ^ " " ^ baseTextN last) shs)
  (* the last segment of a vector as written: the decorated names (longstridn, longstridk) *)
  and baseTextN (shs : shape list) : string =
    String.concatWith " " (List.map (fn Kw s => s | Cls (_, n, _) => n | Ph (_, n) => n | Opt inner => "<" ^ baseTextN inner ^ ">" | Vec _ => "...") shs)

  (* ---- vectors: find X1 sep ... sep Xn in a shape list and fold it into one Vec ---- *)
  fun sameModIndex (a : shape, b : shape) : bool =
    case (a, b) of
      (Kw x, Kw y) => x = y
    | (Cls (c, _, _), Cls (c', _, _)) => c = c'
    | (Ph (c, _), Ph (c', _)) => c = c'
    | (Opt x, Opt y) => List.length x = List.length y andalso ListPair.all sameModIndex (x, y)
    | _ => false
  fun hasNt (shs : shape list) = List.exists (fn Ph _ => true | Cls _ => true | Opt inner => hasNt inner | Vec _ => true | Kw _ => false) shs
  fun isKw (Kw _) = true | isKw _ = false

  fun isIndexed (sh : shape) = (case sh of Ph (c, n) => n <> c andalso isSome (indexed n) | Cls (c, n, _) => n <> c andalso isSome (indexed n) | _ => false)
  fun foldVector (shs : shape list, min : int, owner : string) : shape list =
    let
      (* the `...` of an iterated phrase is followed by an indexed name (longstridn); the reserved word of patrow ::= ... is not *)
      fun findDots ([], _) = NONE
        | findDots (Kw "..." :: rest, i) = if List.exists isIndexed rest then SOME i else findDots (rest, i + 1)
        | findDots (_ :: rest, i) = findDots (rest, i + 1)
    in
      case findDots (shs, 0) of
        NONE => shs
      | SOME d =>
          let
            val pre = List.take (shs, d)
            val post = List.drop (shs, d + 1)
            val np = List.length pre
            (* the best split: the longest segment, then the shortest separator *)
            fun try (k, s) =
              if k < 1 then NONE
              else if s > np - k then try (k - 1, 0)
              else
                let val sep = List.drop (pre, np - s)
                    val seg1 = List.take (List.drop (pre, np - s - k), k)
                in
                  if List.all isKw sep andalso List.length post >= s + k
                     andalso ListPair.all sameModIndex (sep, List.take (post, s))
                     andalso ListPair.all sameModIndex (seg1, List.take (List.drop (post, s), k))
                     andalso hasNt seg1
                  then SOME (np - s - k, k, s)
                  else try (k, s + 1)
                end
          in
            case try (np, 0) of
              NONE => (warn ("parser: the iterated phrase of " ^ owner ^ " is not of the form X1 sep ... sep Xn"); shs)
            | SOME (i, k, s) =>
                let val seg = List.take (List.drop (pre, i), k)
                    val sep = List.drop (pre, np - s)
                    val last = List.take (List.drop (post, s), k)
                    val cls = (case List.find (fn Ph _ => true | Cls _ => true | _ => false) seg of
                                 SOME (Ph (c, _)) => c | SOME (Cls (c, _, _)) => c | _ => "")
                    val name = "@" ^ cls ^ "{" ^ baseText seg ^ "}" ^ (if List.null sep then "" else "{" ^ baseText sep ^ "}") ^ Int.toString min
                in List.take (pre, i) @ [Vec {cls = cls, seg = seg, sep = sep, min = min, name = name, last = last}] @ List.drop (post, s + k) end
          end
    end

  (* ---- the roles of identifier symbols: 2.6 ---- *)
  (* a vid between two phrases of the production's own class is the infixed operator; an op-able longvid or vid is
     nonfix unless `op` precedes it (any in a constructor or exception binding, as HaMLet reads it); every other
     identifier is of any fixity *)
  fun assignRoles (cls : string, shs : shape list, ops : int list) : shape list =
    let
      val n = List.length shs
      fun at i = List.nth (shs, i)
      fun role (i, Cls (c, nm, _)) =
            if (c = "vid" orelse c = "longvid") then
              if i > 0 andalso i < n - 1 andalso (case (at (i - 1), at (i + 1)) of (Ph (a, _), Ph (b, _)) => a = cls andalso b = cls | _ => false)
              then Cls (c, nm, "infix")
              else if List.exists (fn j => j = i) ops then (if cls = "conbind" orelse cls = "exbind" then Cls (c, nm, "any") else Cls (c, nm, "nonfix"))
              else Cls (c, nm, "any")
            else Cls (c, nm, "")
        | role (_, sh) = sh
    in List.tabulate (n, fn i => role (i, at i)) end

  (* ---- expansions: options present or absent, the vector present or absent ---- *)
  fun expansions (shs : shape list) : piece list list =
    case shs of
      [] => [[]]
    | Kw s :: rest => List.map (fn ps => PKw s :: ps) (expansions rest)
    | Cls (c, n, r) :: rest => List.map (fn ps => PCls (c, n, r) :: ps) (expansions rest)
    | Ph (c, n) :: rest => List.map (fn ps => PPh (c, n) :: ps) (expansions rest)
    | Opt inner :: rest =>
        let val hasN = hasNt inner
            val inners = expansions inner
            val rests = expansions rest
        in List.concat (List.map (fn ps => List.map (fn ips => POpt (SOME ips, hasN) :: ps) inners @ [POpt (NONE, hasN) :: ps]) rests) end
    | Vec {cls, name, min, ...} :: rest =>
        let val rests = expansions rest
        in List.concat (List.map (fn ps => (PVec {cls = cls, name = name, present = true} :: ps) ::
                                           (if min = 0 then [PVec {cls = cls, name = name, present = false} :: ps] else [])) rests) end

  fun rhsOf (cls : string, ps : piece list) : E.sym list =
    let val eqOk = cls = "exp" orelse cls = "atexp"
    in List.concat (List.map (fn PKw t => [E.T (kwTerm t)]
                               | PCls (c, _, role) => [E.T (clsTerm (c, role, eqOk))]
                               | PPh (c, _) => [E.N c]
                               | POpt (SOME inner, _) => rhsOf (cls, inner)
                               | POpt (NONE, _) => []
                               | PVec {name, present = true, ...} => [E.N name]
                               | PVec {present = false, ...} => []) ps)
    end

  fun piecesOf (shs : shape list) : piece list =     (* every option present: the layout of a helper segment *)
    List.map (fn Kw s => PKw s | Cls (c, n, r) => PCls (c, n, r) | Ph (c, n) => PPh (c, n)
               | Opt inner => POpt (SOME (piecesOf inner), hasNt inner)
               | Vec {cls, name, ...} => PVec {cls = cls, name = name, present = true}) shs

  fun firstSym ps = (case ps of [] => NONE | p :: rest => (case p of POpt (NONE, _) => firstSym rest | POpt (SOME inner, _) => (case firstSym inner of NONE => firstSym rest | x => x) | _ => SOME p))
  fun lastSym ps = firstSym (List.rev (List.map (fn POpt (SOME inner, h) => POpt (SOME (List.rev inner), h) | p => p) ps))
  fun isTerminalPiece p = (case p of PKw _ => true | PCls _ => true | _ => false)

  (* ---- the productions, collected ---- *)
  type raw = {name : string, cls : string, origin : origin, pieces : piece list, title : string}
  val raws : raw list ref = ref []
  val helpers : (string * shape list * shape list * int) list ref = ref []     (* name, seg, sep, min *)

  fun addHelper (Vec {name, seg, sep, min, ...}) =
        if List.exists (fn (n, _, _, _) => n = name) (!helpers) then () else helpers := !helpers @ [(name, seg, sep, Int.max (min, 1))]
    | addHelper (Opt inner) = List.app addHelper inner
    | addHelper _ = ()

  fun addRaw (name, cls, origin, shs : shape list, title) =
    (List.app addHelper shs;
     List.app (fn ps => raws := !raws @ [{name = name, cls = cls, origin = origin, pieces = ps, title = title}]) (expansions shs))

  (* the bare productions of the grammar sections, with `<op>` put back: an op-able identifier gives two alternatives,
     `op` before an identifier of any fixity, and the identifier alone in the role 2.6 gives it *)
  fun bareProductions () =
    List.app (fn (pr : R.production) =>
      let
        val shs = assignRoles (#cls pr, shapesOfSyms (#syms pr), #ops pr)
        val alts =
          let fun go (_, []) = [[]]
                | go (i, sh :: rest) =
                    let val rests = go (i + 1, rest) in
                      if List.exists (fn j => j = i) (#ops pr) then
                        (case sh of
                           Cls (c, n, r) => List.concat (List.map (fn rs => [Kw "op" :: Cls (c, n, "any") :: rs, Cls (c, n, r) :: rs]) rests)
                         | _ => List.map (fn rs => sh :: rs) rests)
                      else List.map (fn rs => sh :: rs) rests
                    end
          in go (0, shs) end
      in List.app (fn a => addRaw (#name pr, #cls pr, Bare pr, foldVector (a, minOfTitle (#title pr), #name pr), #title pr)) alts end) (!P.prods)

  (* the lazy layer's fun lazy (spec/ext/lazy.rs): a member of the fvalbind chain under `lazy`, its clauses Figure 21's *)
  val lazyClauseId = "fvalbind: lazy fclauses <and fvalbind>, the member of fun lazy (clauseProductions)"
  fun lazyClauseProductions () =
    (addRaw ("fvalbind/lazy fclauses", "fvalbind", Special "fvalbind/lazy fclauses", [Kw "lazy", Ph ("fclauses", "fclauses")], "");
     addRaw ("fvalbind/lazy fclauses and fvalbind", "fvalbind", Special "fvalbind/lazy fclauses and fvalbind", [Kw "lazy", Ph ("fclauses", "fclauses"), Kw "and", Ph ("fvalbind", "fvalbind")], ""))

  (* the derived forms: `derived CLASS FORM ==> EQUIVALENT "note"`, one production per form read; the multi-line
     fvalbind of Figure 17 is Appendix B's Figure 21 (below), the others whose form runs over several lines are skipped *)
  fun derivedProductions () =
    List.app (fn (d : R.derivedForm) =>
      let
        val lines = String.fields (fn c => c = #"\n") (#text d)
        val header = List.hd lines
        val toks = List.concat (List.map (fn l => List.map #1 (P.lexLine l)) lines)
        val title = (case List.find (fn P.Quote _ => true | _ => false) toks of SOME (P.Quote s) => s | _ => "")
        fun formToks (P.Id "derived" :: P.Id _ :: P.Id "context" :: rest) = formToks' (rest, [])
          | formToks (P.Id "derived" :: P.Id _ :: rest) = formToks' (rest, [])
          | formToks _ = []
        and formToks' (P.Sym "==>" :: _, acc) = List.rev acc
          | formToks' (P.Quote _ :: rest, acc) = formToks' (rest, acc)
          | formToks' (t :: rest, acc) = formToks' (rest, t :: acc)
          | formToks' ([], acc) = List.rev acc
        val ft = formToks toks
        val noArrow = not (List.exists (fn P.Sym "==>" => true | _ => false) toks)
        (* a form over several lines with alternatives (Figure 17's fvalbind, the lazy layer's) is not one production *)
        val multiLine = noArrow orelse List.exists (fn P.Sym "|" => true | _ => false) ft
        val isFvalbind = #cls d = "fvalbind" andalso List.exists (fn P.Id "atpat11" => true | _ => false) toks
        val lazyFvalbind = isFvalbind andalso (case ft of P.Id "lazy" :: _ => P.isReserved "lazy" | _ => false)
      in
        (* a form marked `context` (docs/spec.md, `derived`) is rewritten by the parser over productions the grammar has *)
        if #context d then derivedContext := !derivedContext @ [#cls d ^ "/" ^ baseText (List.filter (fn Opt [Kw "op"] => false | _ => true) (shapesOfToks ft))]
        else if lazyFvalbind andalso not (List.exists (fn (_, id) => id = lazyClauseId) (!derivedRead))
        (* the lazy layer's fun lazy: the member production fvalbind ::= lazy fclauses <and fvalbind> beside Figure 21's *)
        then (derivedRead := !derivedRead @ [("fvalbind", lazyClauseId)]; lazyClauseProductions ())
        else if isFvalbind andalso not (List.exists (fn (c, _) => c = "fvalbind") (!derivedRead))
        then derivedRead := !derivedRead @ [("fvalbind", "fvalbind: Figure 21 with its note (clauseProductions)")]
        else if multiLine orelse List.null ft then derivedSkipped := !derivedSkipped @ [#cls d ^ ": " ^ String.concatWith " " (String.tokens Char.isSpace header)]
        else
          let
            (* `<op>` written in a derived form is dropped as the loader drops it from the grammar; the identifier is of
               any fixity, as HaMLet reads the constructor bindings *)
            val shs = List.filter (fn Opt [Kw "op"] => false | _ => true) (shapesOfToks ft)
            val shs = assignRoles (#cls d, shs, [])
            val shs = foldVector (shs, minOfTitle title, "derived " ^ #cls d)
            val id = #cls d ^ "/" ^ baseText shs
          in
            (* a derived line whose form is a production of the grammar (the lazy layer's constructor forms) adds nothing *)
            if List.exists (fn (pr : R.production) => #name pr = id) (!P.prods)
            then derivedSkipped := !derivedSkipped @ [id ^ " (a form of the grammar)"]
            else (derivedRead := !derivedRead @ [(#cls d, id)]; addRaw (id, #cls d, Derived id, shs, title))
          end
      end) (!P.derived)

  (* Figure 21 with its note: fvalbind, the clauses separated by |, each clause `<op> vid atpat1 ... atpatn <: ty> = exp`,
     `atpat vid atpat <: ty> = exp` with an infixed vid, or `( atpat vid atpat ) atpat1 ... atpatn <: ty> = exp` *)
  fun clauseProductions () =
    let
      fun sp (name, cls, shs) = addRaw (name, cls, Special name, shs, "")
      val atpat = Ph ("atpat", "atpat")
    in
      sp ("fvalbind/fclauses", "fvalbind", [Ph ("fclauses", "fclauses")]);
      sp ("fvalbind/fclauses and fvalbind", "fvalbind", [Ph ("fclauses", "fclauses"), Kw "and", Ph ("fvalbind", "fvalbind")]);
      sp ("fclauses/fclause", "fclauses", [Ph ("fclause", "fclause")]);
      sp ("fclauses/fclause | fclauses", "fclauses", [Ph ("fclause", "fclause"), Kw "|", Ph ("fclauses", "fclauses")]);
      sp ("fclause/vid atpats <: ty> = exp", "fclause", [Cls ("vid", "vid", "nonfix"), Ph ("atpats1", "atpats"), Opt [Kw ":", Ph ("ty", "ty")], Kw "=", Ph ("exp", "exp")]);
      sp ("fclause/op vid atpats <: ty> = exp", "fclause", [Kw "op", Cls ("vid", "vid", "any"), Ph ("atpats1", "atpats"), Opt [Kw ":", Ph ("ty", "ty")], Kw "=", Ph ("exp", "exp")]);
      sp ("fclause/atpat vid atpat <: ty> = exp", "fclause", [atpat, Cls ("vid", "vid", "infix"), atpat, Opt [Kw ":", Ph ("ty", "ty")], Kw "=", Ph ("exp", "exp")]);
      sp ("fclause/( atpat vid atpat ) atpats <: ty> = exp", "fclause", [Kw "(", atpat, Cls ("vid", "vid", "infix"), atpat, Kw ")", Ph ("atpats0", "atpats"), Opt [Kw ":", Ph ("ty", "ty")], Kw "=", Ph ("exp", "exp")]);
      sp ("atpats1/atpat", "atpats1", [atpat]);
      sp ("atpats1/atpat atpats1", "atpats1", [atpat, Ph ("atpats1", "atpats1")]);
      sp ("atpats0/", "atpats0", []);
      sp ("atpats0/atpat atpats0", "atpats0", [atpat, Ph ("atpats0", "atpats0")])
    end

  (* Rune's primitive form `_prim "NAME" : ty`, which the prelude and the library write (docs/spec.md, Running a
     program); read as a typed expression of the lowest precedence.  Rune's `_overload kind strid [bits N | via longvid]`
     is read as a declaration the parser rejects (the library's declarations are Rune's parser's). *)
  fun primProduction () =
    (addRaw ("exp/_prim scon : ty", "exp", Special "prim", [Kw "_prim", Cls ("scon", "scon", ""), Kw ":", Ph ("ty", "ty")], "");
     addRaw ("dec/_overload vid longstrid", "dec", Special "overload", [Kw "_overload", Cls ("vid", "vid", "any"), Cls ("longstrid", "longstrid", "")], "");
     addRaw ("dec/_overload vid longstrid bits scon", "dec", Special "overload", [Kw "_overload", Cls ("vid", "vid", "any"), Cls ("longstrid", "longstrid", ""), Kw "bits", Cls ("scon", "scon", "")], "");
     addRaw ("dec/_overload vid longstrid via longvid", "dec", Special "overload", [Kw "_overload", Cls ("vid", "vid", "any"), Cls ("longstrid", "longstrid", ""), Kw "via", Cls ("longvid", "longvid", "any")], ""))

  fun helperProductions () =
    List.app (fn (name, seg, sep, min) =>
      let
        val segP = piecesOf seg
        val sepP = piecesOf sep
        fun rep k = if k <= 0 then [] else if k = 1 then segP else segP @ sepP @ rep (k - 1)
      in
        raws := !raws @ [{name = name, cls = name, origin = Helper {seg = segP, sep = sepP, nsegs = min, recursive = false}, pieces = rep min, title = ""},
                         {name = name, cls = name, origin = Helper {seg = segP, sep = sepP, nsegs = 1, recursive = true}, pieces = segP @ sepP @ [PPh (name, name)], title = ""}]
      end) (!helpers)

  (* ---- the parsing declarations ---- *)
  (* a production reference `cls/text` or, under a class, `text`: the raw productions whose class and text match *)
  fun tokTexts (s : string) = List.map (fn (t, _) => P.tokText t) (P.lexLine s)
  fun normText (s : string) = String.concatWith " " (tokTexts s)
  fun textPart (name : string) = (case String.fields (fn c => c = #"/") name of _ :: rest => String.concatWith "/" rest | [] => name)
  fun findProds (cls : string, text : string) : int list =
    let val want = normText text
        val found = Vector.foldli (fn (i, inf : info, acc) => if #cls inf = cls andalso normText (textPart (#name inf)) = want then i :: acc else acc) [] (!infos)
    in List.rev found end
  fun splitRef (toks : P.tok list) : (string * string) =
    case toks of
      P.Id s :: rest =>
        (case String.fields (fn c => c = #"/") s of
           [c] => (case rest of P.Sym "/" :: rest' => (c, String.concatWith " " (List.map P.tokText rest')) | _ => ("", String.concatWith " " (List.map P.tokText toks)))
         | c :: r => (c, String.concatWith " " (String.concatWith "/" r :: List.map P.tokText rest))
         | [] => ("", ""))
    | _ => ("", String.concatWith " " (List.map P.tokText toks))
  (* split a token list at a separator token at depth 0 of < > and ( ) *)
  fun splitAt (toks : P.tok list, isSep : P.tok -> bool) : P.tok list list =
    let fun go ([], cur, acc, _) = List.rev (List.rev cur :: acc)
          | go (t :: rest, cur, acc, d) =
              if d = 0 andalso isSep t then go (rest, [], List.rev cur :: acc, d)
              else let val d' = (case t of P.Sym "<" => d + 1 | P.Sym "(" => d + 1 | P.Sym ">" => d - 1 | P.Sym ")" => d - 1 | _ => d)
                   in go (rest, t :: cur, acc, Int.max (d', 0)) end
    in List.filter (fn l => not (List.null l)) (go (toks, [], [], 0)) end
  fun lexText s = List.map #1 (P.lexLine s)

  (* the levels, associativities and strata of `precedence CLASS forms`; recorded into the infos *)
  val levels : (int * (int * string * int)) list ref = ref []       (* production -> (level, assoc, stratum) *)
  val sequences : (string * string) list ref = ref []               (* class -> assoc *)
  val levelPrunes : (int * int list) list ref = ref []               (* production -> the productions its first child may not be *)
  val sharingProds : int list ref = ref []
  val prefers : (int * int) list ref = ref []                        (* (preferred, over) *)
  val declsRead : (string * string * string) list ref = ref []       (* kind, text, what it compiled to *)

  fun assocOf (toks : P.tok list) : P.tok list * string =
    let val n = List.length toks
    in if n >= 3 andalso List.nth (toks, n - 3) = P.Sym "(" andalso List.nth (toks, n - 1) = P.Sym ")" then
         (case List.nth (toks, n - 2) of P.Id "L" => (List.take (toks, n - 3), "L") | P.Id "R" => (List.take (toks, n - 3), "R") | _ => (toks, ""))
       else (toks, "")
    end

  fun readDecl (d : parsingDecl) =
    let
      val toks = lexText (#text d)
      fun bad why = warn ("parsing " ^ #kind d ^ " " ^ #text d ^ ": " ^ why)
      fun prodsOf (cls, text) = (case findProds (cls, text) of [] => (bad ("no production " ^ cls ^ "/" ^ text); []) | ps => ps)
    in
      declsUsed := !declsUsed @ [(#kind d, #text d)];
      case (#kind d, toks) of
        ("precedence", P.Id cls :: rest) =>
          let
            val strata = splitAt (rest, fn P.Sym ">>" => true | _ => false)
            val _ = List.foldl (fn (stratumToks, (level, stratum)) =>
                      let val forms = splitAt (stratumToks, fn P.Sym ">" => true | _ => false)
                      in (List.foldl (fn (f, level) =>
                            let val (ftoks, assoc) = assocOf f
                                val ps = prodsOf (cls, String.concatWith " " (List.map P.tokText ftoks))
                            in List.app (fn p => levels := (p, (level, assoc, stratum)) :: !levels) ps; level + 1 end) level forms, stratum + 1)
                      end) (1, 1) strata
          in () end
      | ("longest", P.Id cls :: _) => longest := cls :: !longest
      | ("sequence", _) =>
          List.app (fn part => (case assocOf part of
                                  ([P.Id cls], assoc) => sequences := (cls, assoc) :: !sequences
                                | _ => bad "expected CLASS (L|R), ..."))
                   (splitAt (toks, fn P.Sym "," => true | _ => false))
      | ("level", _) =>
          (case splitAt (toks, fn P.Id "excludes" => true | _ => false) of
             [lhs, rhs] =>
               let val ps = prodsOf (splitRef lhs)
                   val qs = List.concat (List.map (fn r => prodsOf (splitRef r)) (splitAt (rhs, fn P.Sym "," => true | _ => false)))
               in List.app (fn p => levelPrunes := (p, qs) :: !levelPrunes) ps end
           | _ => bad "expected PRODUCTION excludes PRODUCTION, ...")
      | ("sharing", _) => sharingProds := prodsOf (splitRef toks) @ !sharingProds
      | ("prefer", _) =>
          (case splitAt (toks, fn P.Id "over" => true | _ => false) of
             [a, b] => List.app (fn pa => List.app (fn pb => prefers := (pa, pb) :: !prefers) (prodsOf (splitRef b))) (prodsOf (splitRef a))
           | _ => bad "expected PRODUCTION over PRODUCTION")
      | _ => bad "unknown declaration"
    end

  (* ---- building ---- *)
  fun build () =
    let
      val () = (raws := []; helpers := []; warnings := []; derivedRead := []; derivedSkipped := []; derivedContext := []; longest := [];
                levels := []; sequences := []; levelPrunes := []; sharingProds := []; prefers := []; declsUsed := [])
      val () = bareProductions ()
      val () = derivedProductions ()
      (* the function-clause productions and the tool's forms belong to the Core grammar; a grammar without the class
         exp (the self-specification's, M12) has neither *)
      val () = if P.isPhraseClass "exp" then (clauseProductions (); primProduction ()) else ()
      val () = helperProductions ()
      (* the start symbol: program, when the Programs grammar is loaded; else topdec, strdec or dec; in a grammar with
         none of them, the class of the first production (the self-specification's file) *)
      val classes = List.foldl (fn (r : raw, acc) => if List.exists (fn c => c = #cls r) acc then acc else acc @ [#cls r]) [] (!raws)
      val start = (case List.find (fn c => List.exists (fn x => x = c) classes) ["program", "topdec", "strdec", "dec"] of
                     SOME c => c
                   | NONE => (case classes of c :: _ => c | [] => "dec"))
      val g = E.compile (List.map (fn r => (#name r, #cls r, rhsOf (#cls r, #pieces r))) (!raws), start)
      val rawV = Vector.fromList (!raws)
      val () = infos := Vector.map (fn r => {name = #name r, cls = #cls r, origin = #origin r, pieces = #pieces r, level = 0, assoc = "", stratum = 0,
                                             listed = false, prefix = false, transparent = false, operand = NONE}) rawV
      val () = productionsByName := Vector.foldri (fn (i, r : raw, acc) =>
                 case acc of (n, is) :: rest => if n = #name r then (n, i :: is) :: rest else (#name r, [i]) :: acc | [] => [(#name r, [i])]) [] rawV
      val () = List.app readDecl (List.map (fn l => {kind = #kind l, text = #text l, file = #file l}) (!P.parsing))
      val lastStratum = List.foldl (fn ((_, (_, _, s)), m) => Int.max (s, m)) 1 (!levels)
      (* the infos with the levels: a form of a class with a precedence list, a transparent injection, a prefix form *)
      val () = infos := Vector.mapi (fn (i, inf : info) =>
                 let
                   val (level, assoc, stratum) = (case List.find (fn (p, _) => p = i) (!levels) of SOME (_, l) => l | NONE => (0, "", 0))
                   val listed = isSome (List.find (fn (p, _) => p = i) (!levels))
                   val ps = #pieces inf
                   val transparent = not listed andalso (case ps of [PPh _] => true | _ => false)
                   val prefix = listed andalso (case (firstSym ps, lastSym ps) of
                                                  (SOME f, SOME (PPh (c, _))) => isTerminalPiece f andalso (c = #cls inf orelse List.exists (fn l => l = c) (!longest))
                                                | _ => false)
                   (* the `_prim` form reads as a typed expression *)
                   val (level, listed, stratum) =
                     (case #origin inf of
                        Special "prim" => (case List.find (fn (p, (_, _, _)) => #name (Vector.sub (!infos, p)) = "exp/exp : ty") (!levels) of
                                             SOME (_, (l, _, s)) => (l, true, s) | NONE => (level, listed, stratum))
                      | _ => (level, listed, stratum))
                 in {name = #name inf, cls = #cls inf, origin = #origin inf, pieces = ps, level = level, assoc = assoc, stratum = stratum,
                     listed = listed, prefix = prefix, transparent = transparent, operand = NONE}
                 end) (!infos)
      (* a helper whose segment is one phrase of the owner's class, owned by a listed n-ary form: its members are operands *)
      val () = infos := Vector.map (fn inf : info =>
                 case #origin inf of
                   Helper {seg = [PPh (c, _)], ...} =>
                     let val owner = Vector.foldli (fn (j, oi : info, acc) =>
                                       if #listed oi andalso List.exists (fn PVec {name, ...} => name = #name inf | _ => false) (#pieces oi) andalso #cls oi = c
                                       then SOME (#level oi, #cls oi) else acc) NONE (!infos)
                     in {name = #name inf, cls = #cls inf, origin = #origin inf, pieces = #pieces inf, level = 0, assoc = "", stratum = 0,
                         listed = false, prefix = false, transparent = false, operand = owner} end
                 | _ => inf) (!infos)
      val _ = lastStratum
      (* the reserved words of the spec that Rune's lexer gives as identifiers *)
      val runeWords = List.map #1 Token.reserved @ List.map #1 Token.reservedSymbolic @ ["(", ")", "[", "]", "{", "}", ",", ";", "...", "_"]
      val () = extraReserved := List.filter (fn w => not (List.exists (fn r => r = w) runeWords)) (!P.reservedWords)
    in grammar := SOME g end

  fun theGrammar () = (case !grammar of SOME g => g | NONE => (build (); valOf (!grammar)))
  fun info p = Vector.sub (!infos, p)
  fun nameOf p = #name (info p)
  fun emptyProdOf (cls : string) : int option =
    Vector.foldli (fn (i, inf : info, acc) => if #cls inf = cls andalso List.null (#pieces inf) then SOME i else acc) NONE (!infos)
  fun isSeqProd (cls : string, p : int) : bool =
    (* a sequential production of the class: a member and the rest of the class, with or without `;` between them
       (dec1 <;> dec2, and the list topdec ::= strdec <topdec>) *)
    let val inf = info p
    in #cls inf = cls andalso (case rhsOf (cls, #pieces inf) of
                                 [E.N _, E.N b] => b = cls
                               | [E.N _, E.T "k:;", E.N b] => b = cls
                               | _ => false)
    end
  fun seqHasSemi (p : int) : bool =
    List.exists (fn E.T "k:;" => true | _ => false) (rhsOf (#cls (info p), #pieces (info p)))
  fun seqAssoc (cls : string) : string option = Option.map #2 (List.find (fn (c, _) => c = cls) (!sequences))
  fun childIndex (ps : piece list) : int =      (* the number of Earley symbols *)
    List.length (rhsOf ("", ps))

  (* ---- attributes: level (bits 0-5), OPEN, ENDS, PREFIX, EMPTYSIDE ---- *)
  val OPEN = 64
  val ENDS = 128
  val PREFIX = 256
  val EMPTYSIDE = 512
  fun levelOf a = a mod 64
  fun has (a, bit) = a div bit mod 2 = 1

  fun isLongest c = List.exists (fn l => l = c) (!longest)

  (* the step function of a production: the attribute after each child *)
  fun stepFor (p : int) : int * int * E.child -> int =
    let
      val inf = info p
      val syms = rhsOf (#cls inf, #pieces inf)
      val last = List.length syms - 1
      val lastClass = (case List.rev syms of E.N c :: _ => SOME c | _ => NONE)
      val seq = isSeqProd (#cls inf, p) andalso isSome (seqAssoc (#cls inf))
      val semi = seq andalso seqHasSemi p
      val assoc = (case seqAssoc (#cls inf) of SOME a => a | NONE => "")
      val empty = emptyProdOf (#cls inf)
      fun isEmptyChild (E.NT (q, _)) = (case empty of SOME e => e = q | NONE => false)
        | isEmptyChild E.TT = false
      fun attrOf (E.NT (_, a)) = a | attrOf E.TT = 0
    in
      fn (i, acc, c) =>
        if acc = E.ANY orelse attrOf c = E.ANY then E.ANY
        else
          let val memo = (if semi andalso assoc = "R" andalso i = 0 andalso isEmptyChild c then EMPTYSIDE else 0) + acc
          in
            if i < last then memo
            else if #transparent inf then attrOf c
            else
              let val ca = attrOf c
                  (* the right spine ends in a form that extends as far right as possible (OPEN), in a construct of a
                     `longest` class (ENDS) *)
                  val openB = (case lastClass of SOME lc => isLongest lc orelse has (ca, OPEN) orelse #prefix inf | NONE => false)
                  val endsB = (case lastClass of SOME lc => isLongest lc orelse has (ca, ENDS) | NONE => false)
                  val prefixBit = if #prefix inf then PREFIX else 0
                  val emptyBit = (if semi andalso assoc = "L" andalso isEmptyChild c then EMPTYSIDE else 0) + (memo div EMPTYSIDE mod 2) * EMPTYSIDE
              in #level inf + (if openB then OPEN else 0) + (if endsB then ENDS else 0) + prefixBit + emptyBit end
          end
    end

  (* ---- the filters as predicates: `active` names the parsing kinds in force ---- *)
  type filters = {pruned : int * int * int * int * int -> bool,        (* while the chart is built *)
                  prunedCount : int * int * int * int * int -> bool,   (* while counting: the chart-time prunes and `prefer` *)
                  allow : int * int * int -> bool}

  (* the chart the count-time prunes consult (`prefer` asks whether the preferred production completed over a span) *)
  val currentChart : E.chart option ref = ref NONE

  fun filtersWith (active : string list) : filters =
    let
      fun on k = List.exists (fn a => a = k) active
      val n = Vector.length (!infos)
      (* chart-time prunes: (child index, forbidden child production) per parent; empty-span prunes: child index per parent *)
      val pruneV = Array.array (n, [] : (int * int) list)
      val emptyV = Array.array (n, [] : int list)
      fun addPrune (p, i, q) = Array.update (pruneV, p, (i, q) :: Array.sub (pruneV, p))
      fun addEmpty (p, i) = Array.update (emptyV, p, i :: Array.sub (emptyV, p))
      val allowV = Array.array (n, [] : (int * (int -> bool)) list)
      fun addAllow (p, i, f) = Array.update (allowV, p, (i, f) :: Array.sub (allowV, p))
      fun lastOf q = List.length (rhsOf (#cls (info q), #pieces (info q))) - 1
      val lastStratum = Vector.foldl (fn (oi : info, m) => Int.max (#stratum oi, m)) 0 (!infos)
      val () = Vector.appi (fn (p, inf : info) =>
        let
          val syms = rhsOf (#cls inf, #pieces inf)
          val last = List.length syms - 1
          val cls = #cls inf
          fun isOwnFirst () = (case syms of E.N c :: _ => c = cls orelse (not (isIdClassName c) andalso Vector.exists (fn oi : info => #cls oi = c andalso #transparent oi andalso (case #pieces oi of [PPh (c', _)] => c' = cls | _ => false)) (!infos)) | _ => false)
          fun isOwnLast () = (case List.rev syms of E.N c :: _ => c = cls | _ => false)
          val seqProds = List.filter (fn q => isSeqProd (cls, q)) (List.tabulate (n, fn q => q))
          fun ownProds () = List.filter (fn q => #cls (info q) = cls) (List.tabulate (n, fn q => q))
        in
          (* precedence: the operands of a listed form.  A child's level is its production's, so the level comparisons prune
             while the chart is built (the Catalan nestings of an operator chain never enter it, as M1's experiment pruned
             them by production); the attribute predicates keep OPEN, which depends on the child's descendants *)
          if on "precedence" andalso #listed inf then
            let val l = #level inf
                val a = #assoc inf
                val ownFirst = isOwnFirst () andalso (case syms of E.N c :: _ => c = cls | _ => false)
            in
              if isOwnFirst () then addAllow (p, 0, fn x => not (has (x, OPEN)) andalso (levelOf x < l orelse (a = "L" andalso levelOf x = l))) else ();
              if ownFirst then
                List.app (fn q => let val lq = #level (info q) in if lq > l orelse (lq = l andalso a <> "L") then addPrune (p, 0, q) else () end) (ownProds ())
              else ();
              if isOwnFirst () andalso isOwnLast () then
                (addAllow (p, last, fn x => (if a = "R" then levelOf x <= l else levelOf x < l) orelse (has (x, PREFIX) andalso #stratum inf = lastStratum));
                 List.app (fn q => let val lq = #level (info q)
                                       val ok = (if a = "R" then lq <= l else lq < l) orelse (#prefix (info q) andalso #stratum inf = lastStratum)
                                   in if ok then () else addPrune (p, last, q) end) (ownProds ()))
              else ()
            end
          else ();
          (case (on "precedence", #operand inf) of
             (true, SOME (l, c)) =>
               List.app (fn (i, s) => case s of
                                        E.N c' => if c' = c then
                                                    (addAllow (p, i, fn x => not (has (x, OPEN)) andalso levelOf x < l);
                                                     List.app (fn q => if #cls (info q) = c andalso #level (info q) >= l then addPrune (p, i, q) else ()) (List.tabulate (n, fn q => q)))
                                                  else ()
                                      | _ => ()) (ListPair.zip (List.tabulate (List.length syms, fn i => i), syms))
           | _ => ());
          (* longest: in `X sep M` of the class M, X does not end in an M *)
          if on "longest" andalso isLongest cls then
            (case syms of [E.N _, E.T _, E.N m] => if m = cls then addAllow (p, 0, fn x => not (has (x, ENDS))) else () | _ => ())
          else ();
          (* sequence: the association, and no empty member of a juxtaposed sequence *)
          if on "sequence" andalso isSeqProd (cls, p) then
            (case seqAssoc cls of
               SOME assoc =>
                 let val semi = seqHasSemi p
                     val recSide = if assoc = "R" then last else 0
                     val fixedSide = if assoc = "R" then 0 else last
                 in
                   List.app (fn q => addPrune (p, fixedSide, q)) seqProds;
                   if semi then () else (addEmpty (p, 0); addEmpty (p, last); addAllow (p, recSide, fn x => not (has (x, EMPTYSIDE))))
                 end
             | NONE => ())
          else ();
          (* sharing: the named production is a member of its class's sequence level, with a non-empty spec *)
          if on "sharing" andalso List.exists (fn s => s = p) (!sharingProds) then
            (List.app (fn q => case seqAssoc cls of
                                 SOME "L" => addPrune (q, lastOf q, p) | SOME "R" => addPrune (q, 0, p) | _ => ()) seqProds;
             case emptyProdOf cls of SOME e => addPrune (p, 0, e) | NONE => ())
          else ();
          (* level: the first child is none of the excluded productions *)
          if on "level" then List.app (fn (q, excluded) => if q = p then List.app (fn x => addPrune (p, 0, x)) excluded else ()) (!levelPrunes) else ()
        end) (!infos)
      fun pruned (p, i, q, k, j) =
        List.exists (fn (i', q') => i' = i andalso q' = q) (Array.sub (pruneV, p))
        orelse (k = j andalso List.exists (fn i' => i' = i) (Array.sub (emptyV, p)))
      val preferOn = on "prefer"
      fun prunedCount (p, i, q, k, j) =
        pruned (p, i, q, k, j)
        orelse (preferOn andalso List.exists (fn (a, b) => b = q andalso (case !currentChart of SOME ch => E.completed (ch, a, k, j) | NONE => false)) (!prefers))
      fun allow (p, i, a) = List.all (fn (i', f) => i' <> i orelse f a) (Array.sub (allowV, p))
    in {pruned = pruned, prunedCount = prunedCount, allow = allow} end

  val allKinds = ["precedence", "longest", "sequence", "level", "sharing", "prefer"]
  (* the kinds declared, in the order of allKinds *)
  fun declaredKinds () : string list =
    List.filter (fn k => List.exists (fn (l : R.parsingLine) => #kind l = k) (!P.parsing)) allKinds

  (* ---- the initial fixity environment: the `fixity` section and the basis entries' infix annotations ---- *)
  fun initialFixity () : (int * bool) StringMap.map =
    let
      fun directive (toks : P.tok list, m) =
        case toks of
          P.Id "infix" :: P.Num d :: ids => List.foldl (fn (P.Id s, m) => StringMap.insert (m, s, (d, false)) | (P.Sym s, m) => StringMap.insert (m, s, (d, false)) | (_, m) => m) m ids
        | P.Id "infixr" :: P.Num d :: ids => List.foldl (fn (P.Id s, m) => StringMap.insert (m, s, (d, true)) | (P.Sym s, m) => StringMap.insert (m, s, (d, true)) | (_, m) => m) m ids
        | P.Id "infix" :: ids => directive (P.Id "infix" :: P.Num 0 :: ids, m)
        | P.Id "infixr" :: ids => directive (P.Id "infixr" :: P.Num 0 :: ids, m)
        | _ => m
      val m = List.foldl (fn (l, m) => directive (lexText l, m)) StringMap.empty (!P.fixityLines)
      (* `VE0 name |-> ... infix D`: the name's fixity *)
      val m = List.foldl (fn (e : R.basisEntry, m) =>
                let val toks = lexText (#text e)
                    fun after (P.Sym "|->" :: rest) = rest | after (_ :: rest) = after rest | after [] = []
                    fun fix (P.Id "infix" :: P.Num d :: _) = SOME (d, false)
                      | fix (P.Id "infixr" :: P.Num d :: _) = SOME (d, true)
                      | fix (_ :: rest) = fix rest
                      | fix [] = NONE
                in case (#kind e, fix (after toks)) of
                     ("VE0", SOME f) => StringMap.insert (m, #name e, f)
                   | _ => m
                end) m (!P.basis)
    in m end

  fun summary () : string =
    let val g = theGrammar ()
    in Int.toString (Vector.length (#prods g)) ^ " productions over " ^ Int.toString (Vector.length (#nts g)) ^ " nonterminals (" ^
       Int.toString (List.length (!derivedRead)) ^ " derived forms read" ^
       (if List.null (!derivedContext) then "" else ", " ^ Int.toString (List.length (!derivedContext)) ^ " rewritten in context: " ^ String.concatWith "; " (!derivedContext)) ^
       (if List.null (!derivedSkipped) then "" else ", " ^ Int.toString (List.length (!derivedSkipped)) ^ " not read: " ^ String.concatWith "; " (!derivedSkipped)) ^
       "); parsing declarations " ^ Int.toString (List.length (!declsUsed))
    end
end
