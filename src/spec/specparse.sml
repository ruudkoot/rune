(* specparse.sml -- the reference parser of the specification (runespec M6,
   docs/plans/specification.md D5; docs/spec.md, `parsing` and Running a
   program): an Earley parse of a program under the grammar specgrammar.sml
   builds from the loaded spec, one tree after the filters the `parsing`
   sections declare, and from that tree the phrase terms of the rules with
   their positions, the derived forms of Appendix A rewritten to the bare
   phrases as fromast.sml rewrites them (its term builders are reused), the
   infixed applications of Section 2.6 resolved after parsing over the flat
   operator sequences with the scoped fixity environment, the syntactic
   restrictions of 2.9 and 3.5 checked, and the explicit type variables
   implicitly scoped as 4.6 says.

   The token level is Rune's lexer (src/frontend/lexer.sml): Section 2.2's
   special constants, comments and escapes, with the lexical errors of
   tests/spec/kinds.txt; the reserved words come from the spec's `syntax`
   sections, so a word a layer reserves (`lazy`) is a terminal here though
   Rune's lexer gives it as an identifier.  The terminal classes of the
   grammar (an identifier that is infixed, one that is not, a label, a
   digit) are decided here against the fixity environment at each token,
   computed in one pass over the tokens with the scopes of 2.6 and 3.3
   (let, local, struct, sig and abstype end a scope).

   --parse-report prints, for a program, the number of trees under the
   grammar and after each declared filter, which filters applied, and which
   of the eighteen known ambiguities (spec/notes/M6-parser.md) its tree
   exhibits; a program with more than one tree after every filter is an
   error naming the first token at which two of its trees differ. *)
structure SpecParse =
struct
  open Term
  structure E = Earley
  structure G = SpecGrammar
  structure F = FromAst
  structure P = RsParse

  exception Syntax of int * string          (* no parse: the offset and the message, a rejection of the whole file *)
  exception Rejected = F.Rejected            (* a topdec the front end rejects (2.9, 3.5): offset, message *)

  (* ---- the fixity environment of Section 2.6 ---- *)
  type fixenv = {list : (string * (int * bool) option) list, table : (int * bool) option StringMap.map}
  val emptyEnv : fixenv = {list = [], table = StringMap.empty}
  fun extend ({list, table} : fixenv, directives : (string * (int * bool) option) list) : fixenv =
    {list = directives @ list, table = List.foldr (fn ((n, f), t) => StringMap.insert (t, n, f)) table directives}
  fun lookupFix ({table, ...} : fixenv, name) : (int * bool) option =
    (case StringMap.find (table, name) of SOME f => f | NONE => NONE)
  fun afterLocal (env0 : fixenv, env1 : fixenv, env2 : fixenv) : fixenv =
    extend (env0, List.take (#list env2, List.length (#list env2) - List.length (#list env1)))
  fun initialFixity () : fixenv =
    extend (emptyEnv, List.rev (StringMap.foldli (fn (n, f, acc) => (n, SOME f) :: acc) [] (G.initialFixity ())))

  (* ---- the tokens of a file: Rune's lexer, with `;` appended when the file does not end in one (Chapter 8) ---- *)
  type toks = (Token.token * Source.span) vector
  fun lex (file : Source.file) : toks =
    let
      val items = List.filter (fn (t, _) => t <> Token.EOF) (Vector.foldr (op ::) [] (Lexer.tokenize file))
      val n = String.size (#text file)
      val items = (case List.rev items of
                     (Token.SEMI, _) :: _ => items
                   | _ => items @ [(Token.SEMI, {file = #name file, start = n, stop = n})])
    in Vector.fromList items end

  (* the environment at each token (2.6: a directive's scope is the ensuing text, not beyond the let or local it
     occurs in; 3.3: nor beyond a struct; Rune: nor beyond sig or abstype), and the environment after the file *)
  fun fixities (toks : toks, initial : fixenv) : (int -> string -> (int * bool) option) * fixenv =
    let
      open Token
      val n = Vector.length toks
      fun tok i = if i < n then #1 (Vector.sub (toks, i)) else EOF
      val envs = Grow.new initial
      val () = Grow.push (envs, initial)
      val vers = Array.array (n + 1, 0)
      fun push env = (Grow.push (envs, env); Grow.length envs - 1)
      fun ids (j, acc) = (case tok j of ID s => ids (j + 1, s :: acc) | EQUALS => ids (j + 1, "=" :: acc) | _ => List.rev acc)
      (* the scopes open: the opener, the environment at it, and for local the environment at its `in` *)
      fun go (i, cur, stack) =
        if i > n then cur else
        (Array.update (vers, i, cur);
         case tok i of
           INFIX => go (i + 1, directive (i, cur, false), stack)
         | INFIXR => go (i + 1, directive (i, cur, true), stack)
         | NONFIX => go (i + 1, push (extend (Grow.sub (envs, cur), List.map (fn s => (s, NONE)) (ids (i + 1, [])))), stack)
         | LET => go (i + 1, cur, (LET, cur, ~1) :: stack)
         | LOCAL => go (i + 1, cur, (LOCAL, cur, ~1) :: stack)
         | STRUCT => go (i + 1, cur, (STRUCT, cur, ~1) :: stack)
         | SIG => go (i + 1, cur, (SIG, cur, ~1) :: stack)
         | ABSTYPE => go (i + 1, cur, (ABSTYPE, cur, ~1) :: stack)
         | IN => (case stack of (LOCAL, open', ~1) :: rest => go (i + 1, cur, (LOCAL, open', cur) :: rest) | _ => go (i + 1, cur, stack))
         | END => (case stack of
                     (LOCAL, open', atIn) :: rest =>
                       if atIn < 0 then go (i + 1, open', rest)
                       else go (i + 1, push (afterLocal (Grow.sub (envs, open'), Grow.sub (envs, atIn), Grow.sub (envs, cur))), rest)
                   | (_, open', _) :: rest => go (i + 1, open', rest)
                   | [] => go (i + 1, cur, stack))
         | _ => go (i + 1, cur, stack))
      and directive (i, cur, right) =
        let val (prec, j) = (case tok (i + 1) of INT d => if IntInf.>= (d, IntInf.fromInt 0) andalso IntInf.<= (d, IntInf.fromInt 9) then (IntInf.toInt d, i + 2) else (0, i + 1) | _ => (0, i + 1))
        in push (extend (Grow.sub (envs, cur), List.map (fn s => (s, SOME (prec, right))) (ids (j, [])))) end
      val last = go (0, 0, [])
    in (fn pos => fn name => lookupFix (Grow.sub (envs, Array.sub (vers, Int.min (pos, n))), name), Grow.sub (envs, last)) end

  (* ---- the terminal classes against the tokens ---- *)
  fun isExtra s = List.exists (fn w => w = s) (!G.extraReserved)
  fun isAlphaId s = s <> "" andalso Char.isAlpha (String.sub (s, 0))
  fun matcher (toks : toks, fix : int -> string -> (int * bool) option) : string * int -> bool =
    let
      open Token
      fun tok i = #1 (Vector.sub (toks, i))
      fun roleOk (s, role, i) =
        case role of
          "infix" => isSome (fix i s)
        | "nonfix" => not (isSome (fix i s))
        | _ => true
      fun idMatch (c, role, eqOk, t, i) =
        case (c, t) of
          ("vid", ID s) => not (isExtra s) andalso roleOk (s, role, i)
        | ("vid", EQUALS) => eqOk andalso roleOk ("=", role, i)
        | ("longvid", ID s) => not (isExtra s) andalso roleOk (s, role, i)
        | ("longvid", EQUALS) => eqOk andalso roleOk ("=", role, i)
        | ("longvid", LONGID _) => role <> "infix"
        | ("tycon", ID s) => s <> "*" andalso not (isExtra s)
        | ("longtycon", ID s) => s <> "*" andalso not (isExtra s)
        | ("longtycon", LONGID (_, s)) => s <> "*"
        | ("strid", ID s) => isAlphaId s andalso not (isExtra s)
        | ("sigid", ID s) => isAlphaId s andalso not (isExtra s)
        | ("funid", ID s) => isAlphaId s andalso not (isExtra s)
        | ("longstrid", ID s) => isAlphaId s andalso not (isExtra s)
        | ("longstrid", LONGID (_, s)) => isAlphaId s
        | ("lab", ID s) => not (isExtra s)
        | ("lab", INT i) => IntInf.> (i, IntInf.fromInt 0)
        | ("tyvar", TYVAR _) => true
        | ("scon", INT _) => true | ("scon", WORD _) => true | ("scon", REAL _) => true
        | ("scon", STRING _) => true | ("scon", WIDESTRING _) => true | ("scon", CHAR _) => true
        | ("d", INT i) => IntInf.>= (i, IntInf.fromInt 0) andalso IntInf.<= (i, IntInf.fromInt 9)
        | _ => false
      (* the matcher of a terminal class, built once per class string: the chart asks for every (class, token) pair *)
      fun matcherOf (cls : string) : int -> bool =
        case String.sub (cls, 0) of
          #"k" => let val text = String.extract (cls, 2, NONE)
                  (* a symbol the book writes in the grammar but does not reserve, the star of a tuple type, is an identifier token *)
                  in fn i => (case tok i of
                                ID s => s = text
                              | LONGID _ => false | TYVAR _ => false | INT _ => false | WORD _ => false | REAL _ => false
                              | STRING _ => false | WIDESTRING _ => false | CHAR _ => false
                              | t => Token.toString t = text)
                  end
        | _ => (case String.fields (fn c => c = #":") cls of
                  ["i", c, role] => (fn i => idMatch (c, role, false, tok i, i))
                | ["i", c, role, "="] => (fn i => idMatch (c, role, true, tok i, i))
                | _ => (fn _ => false))
      val cache : (int -> bool) StringMap.map ref = ref StringMap.empty
    in
      fn (cls, i) =>
        (case StringMap.find (!cache, cls) of
           SOME f => f i
         | NONE => let val f = matcherOf cls in cache := StringMap.insert (!cache, cls, f); f i end)
    end

  (* ---- one parse: the chart under the filters, the count, the tree ---- *)
  type parse = {toks : toks, fix : int -> string -> (int * bool) option, chart : E.chart, cfg : E.config,
                count : int * int -> E.vec, root : int option, vec : E.vec, n : int}

  val stepV : (int * int * E.child -> int) vector option ref = ref NONE
  fun steps () =
    case !stepV of
      SOME v => v
    | NONE => let val g = G.theGrammar ()
                  val v = Vector.tabulate (Vector.length (#prods g), G.stepFor)
              in stepV := SOME v; v end

  fun parseWith (toks : toks, fix, active : string list) : parse =
    let
      val g = G.theGrammar ()
      val n = Vector.length toks
      val {pruned, prunedCount, allow} = G.filtersWith active
      val matches = matcher (toks, fix)
      val chart = E.parse (g, n, matches, pruned, fn _ => false)
      val () = G.currentChart := SOME chart
      val sv = steps ()
      val cfg : E.config = {step = fn p => Vector.sub (sv, p), allow = allow, pruned = prunedCount}
      val count = E.counter (g, chart, cfg)
      val root = E.rootItem (g, chart)
      val vec = (case root of NONE => [] | SOME i => count (n, i))
    in {toks = toks, fix = fix, chart = chart, cfg = cfg, count = count, root = root, vec = vec, n = n} end

  fun countOf (p : parse) = E.total (#vec p)
  fun treeOf (p : parse, nth : int) : E.tree option =
    (case #root p of
       NONE => NONE
     | SOME i => (G.currentChart := SOME (#chart p); E.nthTree (G.theGrammar (), #chart p, #cfg p, #count p, i, #vec p, nth)))

  (* ---- positions ---- *)
  val curToks : toks ref = ref (Vector.fromList [])
  val curFile : Source.file option ref = ref NONE
  val lastTree : E.tree option ref = ref NONE          (* the tree of the last parse (exhibits, below) *)
  fun tokAt i = #1 (Vector.sub (!curToks, i))
  fun spanAt i = #2 (Vector.sub (!curToks, i))
  fun offsetAt i = if i < Vector.length (!curToks) then #start (spanAt i) else (case !curFile of SOME f => String.size (#text f) | NONE => 0)
  fun posOfTree (E.Node (_, s, _, _)) = offsetAt s
    | posOfTree (E.Leaf i) = offsetAt i
  fun spanOfPos (p : int) : Source.span = {file = (case !curFile of SOME f => #name f | NONE => ""), start = p, stop = p}

  (* ---- the slots of a node: its children by the pieces of its production ---- *)
  datatype slot =
      SId of string * string * int               (* class, decorated name, token *)
    | SPh of string * string * E.tree            (* class, decorated name, subtree *)
    | SOpt of slot list option                   (* an option with a nonterminal inside *)
    | SVec of string * slot list list            (* a vector: its class and its elements, each a segment's slots *)

  fun prodOf (E.Node (p, _, _, _)) = p
    | prodOf (E.Leaf _) = ~1
  fun nameOf (t : E.tree) = (case t of E.Node (p, _, _, _) => G.nameOf p | E.Leaf i => "token " ^ Token.toString (tokAt i))
  fun kidsOf (E.Node (_, _, _, ks)) = ks
    | kidsOf (E.Leaf _) = []

  fun slotsOf (pieces : G.piece list, kids : E.tree list) : slot list * E.tree list =
    case pieces of
      [] => ([], kids)
    | G.PKw _ :: rest => slotsOf (rest, List.tl kids)
    | G.PCls (c, n, _) :: rest =>
        let val i = (case List.hd kids of E.Leaf i => i | E.Node (_, s, _, _) => s)
            val (ss, k') = slotsOf (rest, List.tl kids)
        in (SId (c, n, i) :: ss, k') end
    | G.PPh (c, n) :: rest => let val (ss, k') = slotsOf (rest, List.tl kids) in (SPh (c, n, List.hd kids) :: ss, k') end
    | G.POpt (SOME inner, hasNt) :: rest =>
        let val (is, k') = slotsOf (inner, kids)
            val (ss, k'') = slotsOf (rest, k')
        in ((if hasNt then [SOpt (SOME is)] else []) @ ss, k'') end
    | G.POpt (NONE, hasNt) :: rest => let val (ss, k') = slotsOf (rest, kids) in ((if hasNt then [SOpt NONE] else []) @ ss, k') end
    | G.PVec {cls, present = true, ...} :: rest =>
        let val (ss, k') = slotsOf (rest, List.tl kids) in (SVec (cls, elementsOf (List.hd kids)) :: ss, k') end
    | G.PVec {cls, present = false, ...} :: rest => let val (ss, k') = slotsOf (rest, kids) in (SVec (cls, []) :: ss, k') end
  and elementsOf (t : E.tree) : slot list list =
    case t of
      E.Node (p, _, _, kids) =>
        (case #origin (G.info p) of
           G.Helper {seg, sep, nsegs, recursive} =>
             let fun segs (k, kids) =
                   if k = 0 then ([], kids)
                   else let val (ss, k1) = slotsOf (seg, kids)
                            val (_, k2) = if k = 1 andalso not recursive then ([], k1) else slotsOf (sep, k1)
                            val (more, k3) = segs (k - 1, k2)
                        in (ss :: more, k3) end
                 val (elems, rest) = segs (nsegs, kids)
             in if recursive then elems @ elementsOf (List.hd rest) else elems end
         | _ => [])
    | E.Leaf _ => []
  fun slots (t : E.tree) : slot list = (case t of E.Node (p, _, _, kids) => #1 (slotsOf (#pieces (G.info p), kids)) | E.Leaf _ => [])
  fun slotNamed (ss : slot list, name : string) : slot option =
    List.find (fn SId (_, n, _) => n = name | SPh (_, n, _) => n = name | _ => false) ss
  fun phrase (ss, name) = (case slotNamed (ss, name) of SOME (SPh (_, _, t)) => t | _ => raise Fail ("no phrase " ^ name))
  fun ident (ss, name) = (case slotNamed (ss, name) of SOME (SId (_, _, i)) => i | _ => raise Fail ("no identifier " ^ name))
  fun optSlot (ss : slot list, k : int) : slot list option option =    (* the k-th option: none such, absent, or present with its slots *)
    let fun go ([], _) = NONE | go (SOpt opt :: rest, j) = if j = 0 then SOME opt else go (rest, j - 1) | go (_ :: rest, j) = go (rest, j)
    in go (ss, k) end
  fun vecSlot (ss : slot list) : slot list list = (case List.find (fn SVec _ => true | _ => false) ss of SOME (SVec (_, es)) => es | _ => [])

  (* ---- identifiers and constants as terms ---- *)
  fun idTerm (c : string, i : int) : term =
    let open Token in
      case (c, tokAt i) of
        (_, ID s) => Str s
      | (_, EQUALS) => Str "="
      | (_, LONGID (path, s)) => Con ("long", List.map Str path @ [Str s])
      | ("lab", INT n) => Int n
      | ("tyvar", TYVAR s) => Con ("tyvar", [Str s])
      | ("d", INT n) => Int n
      | ("scon", t) => scon (t, i)
      | (_, t) => raise Fail ("identifier of class " ^ c ^ ": " ^ Token.toString t)
    end
  (* Section 2.2 as fromast.sml converts a constant: its kind and value, positioned at it; the range it must fit is the
     type's, checked at the end of the top-level declaration (reading E.classes, specmain.sml); a constant with a code
     point above 255 (the kinds wstring and wchar) can only be of a wide type *)
  and scon (t, i) : term =
    let open Token in
      withPos (offsetAt i,
        case t of
          INT n => Con ("scon", [Str "int", Int n])
        | WORD w => Con ("scon", [Str "word", Int w])
        | REAL r => Con ("scon", [Str "real", Str r])
        | STRING s => Con ("scon", [Str "string", Str s])
        | WIDESTRING cs => Con ("scon", [Str "wstring", Con ("codes", List.map ofInt cs)])
        | CHAR c => if c > 255 then Con ("scon", [Str "wchar", ofInt c]) else Con ("scon", [Str "char", ofInt c])
        | _ => raise Fail "scon")
    end
  fun labName (i : int) : string = (case tokAt i of Token.ID s => s | Token.INT n => IntInf.toString n | t => Token.toString t)
  fun vidName (i : int) : string = (case tokAt i of Token.ID s => s | Token.EQUALS => "=" | Token.LONGID (_, s) => s | t => Token.toString t)
  fun isLong (i : int) = (case tokAt i of Token.LONGID _ => true | _ => false)

  (* ---- the classes whose terms carry a position (fromast.sml's `at`) ---- *)
  val posClasses = ["exp", "pat", "ty", "typbind", "datbind", "conbind", "exbind", "mrule", "match", "strexp", "sigexp",
                    "valdesc", "typdesc", "datdesc", "condesc", "exdesc", "strdesc", "strbind", "sigbind", "funbind", "sigdec", "fundec", "topdec"]
  fun isSeqName (name : string) = String.isSubstring " <;> " name
  fun positioned (p : int) : bool =
    let val inf = G.info p val cls = #cls inf in
      List.exists (fn c => c = cls) posClasses
      orelse ((cls = "dec" orelse cls = "strdec" orelse cls = "spec") andalso not (isSeqName (#name inf)) andalso not (List.null (#pieces inf) andalso not (String.isPrefix "dec/infix" (#name inf))))
    end
  fun isExpTerm t = (case stripPos' t of Con (c, _) => String.isPrefix "exp/" c | _ => false)
  and isPatTerm t = (case stripPos' t of Con (c, _) => String.isPrefix "pat/" c | _ => false)
  and stripPos' t = (case t of Con ("@pos", [_, x]) => stripPos' x | _ => t)
  fun isPositioned t = (case t of Con ("@pos", _) => true | _ => false)

  (* the primitives the program names (_prim "NAME" : ty), fromast.sml's list *)
  val primsUsed = F.primsUsed
  (* the fixity environment of the parse in progress, for the fixity pass *)
  val curFix : (int -> string -> (int * bool) option) ref = ref (fn _ => fn _ => NONE)
  (* the signatures declared so far: sigid -> its spec term (the sharing of structures, Figure 19) *)
  val sigTable : (string * term) list ref = ref []

  (* ---- the lazy layer (spec/ext/lazy.rs): the constructors of the lazy datatypes in scope ---- *)
  (* The four constructor forms of the layer are rewritten in context: a use of a constructor declared by datatype lazy
     becomes the suspending function `(fn x => $ (C' x))` or `($ C')` in an expression and the forcing pattern `$ (C' p)`
     or `($ C')` in a pattern, C' the constructor of the strict twin.  The parser keeps the lazy constructors in scope
     as it converts the tree, in textual order, with the scopes of 2.6 and 3.3: a let, a local and a struct end one, a
     structure binding carries the body's under its name, open brings a structure's in, a functor's are those its body
     declares, carried by its applications; a strict datatype or exception declaration of the same name shadows one.
     The table is filled at the rewrite, like sigTable, rather than by the elaboration of the datatype, because the
     uses inside a functor body or a let are converted before the declaration is elaborated.  The twins are named
     tycon! and vid!, which no program can write (SML/NJ prints t!). *)
  datatype lenv = LEnv of {cons : (string * (string * bool)) list,     (* vid -> (its twin, whether it takes an argument); twin "" when shadowed *)
                           strs : (string * lenv) list}                (* strid -> the structure's *)
  val lazyNone = LEnv {cons = [], strs = []}
  val lazyEnv : lenv ref = ref lazyNone                 (* in scope, newest first *)
  val lazyFunctors : (string * lenv) list ref = ref []  (* funid -> what its body declares *)
  val lazyResult : lenv ref = ref lazyNone              (* what the structure expression converted last declares *)
  val lazyPending : (term * string * string * int * (string * string * bool) list) list ref = ref []   (* the lazy members of the datbind being converted: tyvarseq, tycon, twin, position, constructors *)
  fun lazyCons (LEnv {cons, ...}) = cons
  fun lazyStrs (LEnv {strs, ...}) = strs
  fun lazyTwin (n : string) = n ^ "!"
  fun lazyAddCon (vid, twin, hasArg) = lazyEnv := LEnv {cons = (vid, (twin, hasArg)) :: lazyCons (!lazyEnv), strs = lazyStrs (!lazyEnv)}
  fun lazyShadow (vid : string) = if List.exists (fn (v, _) => v = vid) (lazyCons (!lazyEnv)) then lazyAddCon (vid, "", false) else ()
  fun lazyAddStr (strid, env) = lazyEnv := LEnv {cons = lazyCons (!lazyEnv), strs = (strid, env) :: lazyStrs (!lazyEnv)}
  fun lazyOpen (LEnv {cons, strs}) = lazyEnv := LEnv {cons = cons @ lazyCons (!lazyEnv), strs = strs @ lazyStrs (!lazyEnv)}
  (* the entries added since `since` *)
  fun lazyAdded (since : lenv) : lenv =
    let val LEnv {cons, strs} = !lazyEnv
    in LEnv {cons = List.take (cons, List.length cons - List.length (lazyCons since)), strs = List.take (strs, List.length strs - List.length (lazyStrs since))} end
  (* run f in a scope of its own: what it declares is dropped afterwards and returned *)
  fun lazyScoped (f : unit -> 'a) : 'a * lenv =
    let val saved = !lazyEnv
        val r = f () handle ex => (lazyEnv := saved; raise ex)
        val added = lazyAdded saved
    in lazyEnv := saved; (r, added) end
  (* local d1 in d2 end: d1's declarations are in scope for d2 and dropped after; d2's stay *)
  fun lazyLocal (f1 : unit -> 'a, f2 : unit -> 'b) : 'a * 'b =
    let val saved = !lazyEnv
        val a = f1 () handle ex => (lazyEnv := saved; raise ex)
        val mark = !lazyEnv
        val b = f2 () handle ex => (lazyEnv := saved; raise ex)
        val added = lazyAdded mark
    in lazyEnv := saved; lazyOpen added; (a, b) end
  fun lazyStr (env : lenv, path : string list) : lenv option =
    case path of
      [] => SOME env
    | x :: rest => (case List.find (fn (n, _) => n = x) (lazyStrs env) of SOME (_, e) => lazyStr (e, rest) | NONE => NONE)
  fun idParts (id : term) : string list * string =
    case deref id of
      Str v => ([], v)
    | Con ("long", parts) => (case List.rev (List.map Pretty.id parts) of v :: rp => (List.rev rp, v) | [] => ([], ""))
    | _ => ([], "")
  fun lazyLookup (id : term) : (string * bool) option =
    let val (path, vid) = idParts id
    in case lazyStr (!lazyEnv, path) of
         SOME env => (case List.find (fn (n, _) => n = vid) (lazyCons env) of SOME (_, (twin, hasArg)) => if twin = "" then NONE else SOME (twin, hasArg) | NONE => NONE)
       | NONE => NONE
    end
  fun lazyFunctor (funid : string) : lenv = (case List.find (fn (f, _) => f = funid) (!lazyFunctors) of SOME (_, e) => e | NONE => lazyNone)
  (* the identifier of the twin: the same path, the last component renamed *)
  fun lazyTwinId (id : term, twin : string) : term =
    (case deref id of Con ("long", parts) => Con ("long", List.take (parts, List.length parts - 1) @ [Str twin]) | _ => Str twin)
  (* the suspension $ atexp and the forcing pattern $ atpat of the kernel, as terms *)
  fun suspExp (pos, a : term) : term = withPos (pos, Con ("exp/$ atexp", [a]))
  fun forcePat (pos, a : term) : term = withPos (pos, Con ("pat/$ atpat", [a]))
  (* case exp of $ vid => vid, the paper's force (its section 4.2), vid new *)
  fun forceExp (pos, e : term) : term =
    let val v = F.freshName "%force" in F.caseOf (spanOfPos pos, e, [(forcePat (pos, F.atpatOf (F.varPat v)), F.varExp v)]) end
  (* the four constructor forms *)
  fun lazyConExp (pos, id, twin, hasArg) : term =
    let val id' = lazyTwinId (id, twin)
        val c = withPos (pos, F.expOf (F.con ("atexp/longvid", [id'])))
    in if hasArg then
         let val x = F.freshName "%arg"
         in F.atexpOf (F.fnMatch (spanOfPos pos, [(withPos (pos, F.varPat x), suspExp (pos, F.atexpOf (withPos (pos, F.app (c, F.varExp x)))))])) end
       else F.atexpOf (suspExp (pos, F.con ("atexp/longvid", [id'])))
    end
  fun lazyConPat (pos, id, twin, atpat : term) : term = forcePat (pos, F.atpatOf (withPos (pos, F.con ("pat/longvid atpat", [lazyTwinId (id, twin), atpat]))))
  fun lazyConAtpat (pos, id, twin) : term = F.atpatOf (forcePat (pos, F.con ("atpat/longvid", [lazyTwinId (id, twin)])))
  (* the type tyvarseq twin susp of the withtype a lazy datatype gains *)
  fun suspTy (tvs : term, twin : string, bpos : int) : term =
    let val args = (case deref tvs of Con ("tys", vs) => List.map (fn v => withPos (bpos, F.con ("ty/tyvar", [v]))) vs | _ => [])
        val inner = withPos (bpos, F.con ("ty/tyseq longtycon", [Con ("tys", args), Str twin]))
    in withPos (bpos, F.con ("ty/tyseq longtycon", [Con ("tys", [inner]), Str "susp"])) end
  (* the conbind with every constructor renamed to its twin, and the constructors *)
  fun renameConbind (cb : term) : term * (string * string * bool) list =
    case cb of
      Con ("@pos", [p, x]) => let val (x', cs) = renameConbind x in (Con ("@pos", [p, x']), cs) end
    | Con ("conbind/vid <of ty> <| conbind>", [v, oty, oo]) =>
        let val vid = Pretty.id v
            val hasArg = (case deref oty of Con ("<>", [_]) => true | _ => false)
            val (oo', cs) = (case oo of Con ("<>", [r]) => let val (r', cs) = renameConbind r in (Con ("<>", [r']), cs) end | _ => (oo, []))
        in (Con ("conbind/vid <of ty> <| conbind>", [Str (lazyTwin vid), oty, oo']), (vid, lazyTwin vid, hasArg) :: cs) end
    | _ => (cb, [])
  fun typbindChain (entries : (term * string * term * int) list, rest : term) : term =
    List.foldr (fn ((tvs, tc, ty, bpos), acc) => withPos (bpos, F.con ("typbind/tyvarseq tycon = ty <and typbind>", [tvs, Str tc, ty, (case stripPos' acc of Con ("<>", []) => F.none | _ => F.some acc)]))) rest entries

  (* ---- Section 2.9 and 3.5 over the terms, with fromast.sml's wording ---- *)
  fun reject (pos, msg) = raise Rejected (pos, msg)
  fun checkLabels (pos, labels : string list) = (case F.dupOf labels of SOME l => reject (pos, "duplicate record label " ^ l) | NONE => ())
  fun posOr (t, dflt) = (case posOf t of SOME p => p | NONE => dflt)

  (* the variables a pattern binds, with their positions *)
  fun patVars (p : term) : (string * int) list =
    let val pos = posOr (p, 0) in
      case deref p of
        Con ("pat/atpat", [a]) => atpatVars (a, pos)
      | Con ("pat/longvid atpat", [_, a]) => atpatVars (a, pos)
      | Con ("pat/pat : ty", [p', _]) => patVars p'
      | Con ("pat/vid <: ty> as pat", [v, _, p']) => (case deref v of Str s => (s, pos) :: patVars p' | _ => patVars p')
      | Con ("pat/$ atpat", [a]) => atpatVars (a, pos)
      | _ => []
    end
  and atpatVars (a : term, pos : int) : (string * int) list =
    case deref a of
      Con ("atpat/longvid", [v]) => (case deref v of Str s => if List.exists (fn r => r = s) F.reservedVids then [] else [(s, pos)] | _ => [])
    | Con ("atpat/{ <patrow> }", [oo]) => (case deref oo of Con ("<>", [r]) => rowVars r | _ => [])
    | Con ("atpat/( pat )", [p]) => patVars p
    | Con ("atpat/( pat | orpat )", [p, _]) => patVars p
    | _ => []
  and rowVars (r : term) : (string * int) list =
    case deref r of
      Con ("patrow/lab = pat <, patrow>", [_, p, oo]) => patVars p @ (case deref oo of Con ("<>", [r']) => rowVars r' | _ => [])
    | _ => []

  (* restriction 2.9.reserved over a valbind; 2.9.bindings is checked over the derivation, where identifier status is known
     (specexhaust.sml, duplicateBinding) *)
  fun checkValBinds (pos, binds : (term * term) list) =
    let val vars = List.concat (List.map (fn (p, _) => patVars p) binds)
    in List.app (fn (v, vpos) => if List.exists (fn r => r = v) F.reservedVids then reject (vpos, "'" ^ v ^ "' cannot be rebound") else ()) vars end

  (* the type variables of a type term *)
  fun tyTyvars (t : term) : string list =
    case deref t of
      Con ("tyvar", [Str v]) => [v]
      | Con ("ty/tyvar", [v]) => tyTyvars v
    | Con ("tys", ts) => List.concat (List.map tyTyvars ts)
    | Con ("<>", ts) => List.concat (List.map tyTyvars ts)
    | Con (c, args) => if String.isPrefix "ty/" c orelse String.isPrefix "tyrow/" c orelse c = "tys" then List.concat (List.map tyTyvars args) else List.concat (List.map tyTyvars args)
    | _ => []
  fun checkTyvarseq (pos, tvs : string list) = (case F.dupOf tvs of SOME v => reject (pos, "duplicate type variable " ^ v) | NONE => ())
  (* restriction 4.4.closed in the sml97 layer's form (the tyvarseq alone) or the Rune layer's 4.4.scoped (a scoped variable
     too); reading 2.9.exn-tyvars for an exbind (fromast.sml has the readings' flags) *)
  fun checkClosed (tvs : string list, t : term) =
    List.app (fn v => if List.exists (fn w => w = v) tvs orelse (!F.closedScoped andalso F.inScope v) then () else reject (posOr (t, 0), "unbound type variable " ^ v)) (tyTyvars t)
  fun checkExbindTyvars (t : term) =
    if !F.exnTyvarsBound then List.app (fn v => if F.inScope v then () else reject (posOr (t, 0), "unbound type variable " ^ v)) (tyTyvars t) else ()
  fun tyvarNames (tvs : term) : string list = (case deref tvs of Con ("tys", vs) => List.map (fn v => (case deref v of Con ("tyvar", [Str s]) => s | _ => "")) vs | _ => [])

  (* the bindings of a typbind / datbind / exbind chain *)
  fun typbinds (t : term) : (string list * string * term * int) list =
    case deref t of
      Con ("typbind/tyvarseq tycon = ty <and typbind>", [tvs, tc, ty, oo]) =>
        (tyvarNames tvs, Pretty.id tc, ty, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => typbinds r | _ => [])
    | _ => []
  fun conbinds (t : term) : (string * term option * int) list =
    case deref t of
      Con ("conbind/vid <of ty> <| conbind>", [v, oty, oo]) =>
        (Pretty.id v, (case deref oty of Con ("<>", [ty]) => SOME ty | _ => NONE), posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => conbinds r | _ => [])
    | Con ("condesc/vid <of ty> <| condesc>", [v, oty, oo]) =>
        (Pretty.id v, (case deref oty of Con ("<>", [ty]) => SOME ty | _ => NONE), posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => conbinds r | _ => [])
    | _ => []
  fun datbinds (t : term) : (string list * string * (string * term option * int) list * int) list =
    case deref t of
      Con ("datbind/tyvarseq tycon = conbind <and datbind>", [tvs, tc, cb, oo]) =>
        (tyvarNames tvs, Pretty.id tc, conbinds cb, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => datbinds r | _ => [])
    | Con ("datdesc/tyvarseq tycon = condesc <and datdesc>", [tvs, tc, cb, oo]) =>
        (tyvarNames tvs, Pretty.id tc, conbinds cb, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => datbinds r | _ => [])
    | _ => []
  fun exbinds (t : term) : (string * int) list =
    case deref t of
      Con ("exbind/vid <of ty> <and exbind>", [v, _, oo]) => (Pretty.id v, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => exbinds r | _ => [])
    | Con ("exbind/vid = longvid <and exbind>", [v, _, oo]) => (Pretty.id v, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => exbinds r | _ => [])
    | _ => []
  fun exbindTys (t : term) : term list =       (* the `of ty` types of an exbind chain *)
    case deref t of
      Con ("exbind/vid <of ty> <and exbind>", [_, ot, oo]) => (case deref ot of Con ("<>", [ty]) => [ty] | _ => []) @ (case deref oo of Con ("<>", [r]) => exbindTys r | _ => [])
    | Con ("exbind/vid = longvid <and exbind>", [_, _, oo]) => (case deref oo of Con ("<>", [r]) => exbindTys r | _ => [])
    | _ => []

  fun checkTypbinds (pos, tbs) =
    (List.app (fn (tvs, _, ty, bpos) => (checkTyvarseq (bpos, tvs); checkClosed (tvs, ty))) tbs;
     case F.dupOf (List.map #2 tbs) of SOME t => reject (pos, "duplicate type constructor '" ^ t ^ "'") | NONE => ())
  fun checkDatbinds (pos, dbs) =
    let
      val cons = List.concat (List.map (fn (_, _, cs, _) => List.map (fn (c, _, cpos) => (c, cpos)) cs) dbs)
      val _ = List.app (fn (tvs, _, cs, bpos) => (checkTyvarseq (bpos, tvs); List.app (fn (_, SOME ty, _) => checkClosed (tvs, ty) | _ => ()) cs)) dbs
      val _ = List.app (fn (c, cpos) => if List.exists (fn r => r = c) F.reservedVids orelse c = "it" then reject (cpos, "'" ^ c ^ "' cannot be rebound") else ()) cons
      val _ = (case F.dupOf (List.map #2 dbs) of SOME t => reject (pos, "duplicate type constructor '" ^ t ^ "'") | NONE => ())
    in case F.dupOf (List.map #1 cons) of SOME c => reject (pos, "duplicate constructor '" ^ c ^ "'") | NONE => () end
  fun checkExbinds (pos, ebs) =
    let val _ = List.app (fn (n, epos) => if List.exists (fn r => r = n) F.reservedVids orelse n = "it" then reject (epos, "'" ^ n ^ "' cannot be rebound") else ()) ebs
    in case F.dupOf (List.map #1 ebs) of SOME n => reject (pos, "duplicate exception constructor '" ^ n ^ "'") | NONE => () end

  (* the note of Appendix A: datbind' is datbind with every tyseq_i tycon_i replaced by ty_i {tyseq_i / tyvarseq_i} *)
  fun expandWithtype (db : term, tbs : (string list * string * term * int) list) : term =
    let
      fun substTy (pairs : (string * term) list, t : term) : term =
        case t of
          Con ("@pos", [p, x]) => (case deref x of Con ("ty/tyvar", [Con ("tyvar", [Str v])]) => (case List.find (fn (w, _) => w = v) pairs of SOME (_, t') => t' | NONE => t)
                                                 | _ => Con ("@pos", [p, substTy (pairs, x)]))
        | Con ("ty/tyvar", [Con ("tyvar", [Str v])]) => (case List.find (fn (w, _) => w = v) pairs of SOME (_, t') => t' | NONE => t)
        | Con (c, args) => Con (c, List.map (fn a => substTy (pairs, a)) args)
        | _ => t
      fun expand (t : term) : term =
        case t of
          Con ("@pos", [p, x]) =>
            (case x of
               Con ("ty/tyseq longtycon", [Con ("tys", args), Str name]) =>
                 (case List.find (fn (_, n, _, _) => n = name) tbs of
                    SOME (tvs, _, ty, _) =>
                      if List.length tvs = List.length args then expand (substTy (ListPair.zip (tvs, List.map expand args), ty))
                      else reject (posOr (t, 0), "type " ^ name ^ " has " ^ Int.toString (List.length tvs) ^ " parameter(s) but got " ^ Int.toString (List.length args))
                  | NONE => Con ("@pos", [p, expand x]))
             | _ => Con ("@pos", [p, expand x]))
        | Con ("ty/tyseq longtycon", [Con ("tys", args), id]) => Con ("ty/tyseq longtycon", [Con ("tys", List.map expand args), id])
        | Con (c, args) => Con (c, List.map expand args)
        | _ => t
      fun go (t : term) : term =
        case t of
          Con ("@pos", [p, x]) => Con ("@pos", [p, go x])
        | Con ("datbind/tyvarseq tycon = conbind <and datbind>", [tvs, tc, cb, oo]) => Con ("datbind/tyvarseq tycon = conbind <and datbind>", [tvs, tc, go cb, go oo])
        | Con ("conbind/vid <of ty> <| conbind>", [v, oty, oo]) => Con ("conbind/vid <of ty> <| conbind>", [v, (case oty of Con ("<>", [ty]) => Con ("<>", [expand ty]) | _ => oty), go oo])
        | Con ("<>", [x]) => Con ("<>", [go x])
        | _ => t
    in go db end

  (* ---- Section 4.6: the explicit type variables occurring unguarded in a value declaration, over the parse tree ---- *)
  fun tyvarsIn (t : E.tree) : string list =
    case t of
      E.Leaf i => (case tokAt i of Token.TYVAR s => [s] | _ => [])
    | E.Node (p, _, _, kids) =>
        let val name = G.nameOf p in
          if String.isPrefix "dec/val " name orelse String.isPrefix "dec/fun " name orelse String.isPrefix "dec/type " name
             orelse String.isPrefix "dec/datatype " name orelse String.isPrefix "dec/open " name orelse String.isPrefix "dec/infix" name
             orelse String.isPrefix "dec/nonfix" name then []
          else if String.isPrefix "dec/abstype " name then
            (* the declarations only, not the datatype binding *)
            (case List.rev (List.filter (fn E.Node (q, _, _, _) => #cls (G.info q) = "dec" | _ => false) kids) of k :: _ => tyvarsIn k | [] => [])
          else List.concat (List.map tyvarsIn kids)
        end

  (* the scoped type variables of a value declaration (4.6): the explicit ones, then those occurring unguarded that are not in scope *)
  fun withScope (tvs : string list, occurring : string list, pos : int, f : string list -> term) : term =
    let
      val _ = (case List.find F.inScope tvs of SOME v => reject (pos, "explicit type variable " ^ v ^ " is already in scope") | NONE => ())
      val _ = (case F.dupOf tvs of SOME v => reject (pos, "duplicate type variable " ^ v) | NONE => ())
      val tvs' = tvs @ F.implicitTyvars (occurring, tvs)
      val saved = !F.scope
      val _ = F.scope := tvs' @ saved
      val r = f tvs' handle ex => (F.scope := saved; raise ex)
    in F.scope := saved; r end

  (* ---- the fixity pass of Section 2.6: precedence climbing over the flat operator sequence ---- *)
  datatype 'a item = Operand of 'a | Oper of string * int * (int * bool)    (* name, token, (precedence, right) *)
  fun resolveInfix (items : 'a item list, binop : string * int * 'a * 'a -> 'a) : 'a =
    let
      fun precOf (p, _) = p
      fun climb (lhs, minPrec, rest) =
        case rest of
          Oper (s, i, fx) :: rest' =>
            if precOf fx < minPrec then (lhs, rest)
            else
              (case rest' of
                 Operand rhs :: rest'' =>
                   let
                     fun loop (rhs, rest) =
                       case rest of
                         Oper (s2, i2, fx2) :: _ =>
                           let val p2 = precOf fx2 and p1 = precOf fx in
                             if p2 > p1 orelse (p2 = p1 andalso #2 fx2 andalso #2 fx) then
                               let val (rhs', rest') = climb (rhs, if p2 > p1 then p1 + 1 else p1, rest) in loop (rhs', rest') end
                             else if p2 = p1 andalso #2 fx2 <> #2 fx then
                               raise Syntax (offsetAt i2, "infix operators '" ^ s ^ "' and '" ^ s2 ^ "' of the same precedence associate differently (Section 2.6)")
                             else (rhs, rest)
                           end
                       | _ => (rhs, rest)
                     val (rhs', rest3) = loop (rhs, rest'')
                   in climb (binop (s, i, lhs, rhs'), minPrec, rest3) end
               | _ => raise Fail "resolveInfix: operator without a right operand")
        | Operand _ :: _ => raise Fail "resolveInfix: adjacent operands"
        | [] => (lhs, [])
    in
      case items of
        Operand a :: rest => (case climb (a, 0, rest) of (r, []) => r | _ => raise Fail "resolveInfix: leftover items")
      | _ => raise Fail "resolveInfix: no operand"
    end

  (* ---- the terms ---- *)
  val none = F.none
  val some = F.some
  fun con (c, args) = Con (c, args)

  (* the derived forms and the special productions are rewritten by name; the names are the loader's and this module's *)
  fun isInfixProd (name : string) = name = "exp/exp vid exp" orelse name = "pat/pat vid pat"
  fun isParenNode (E.Node (q, _, _, _)) = (case G.nameOf q of "atexp/( exp )" => true | "atpat/( pat )" => true | "ty/( ty )" => true | _ => false)
    | isParenNode _ = false

  fun termOf (t : E.tree) : term =
    case t of
      E.Leaf i => raise Fail ("termOf: a token " ^ Token.toString (tokAt i))
    | E.Node (p, s, e, kids) =>
        let
          val inf = G.info p
          val name = #name inf
          val cls = #cls inf
          val pos = offsetAt s
          val ss = slots t
          fun at x = withPos (pos, x)
          val isParen = isParenNode
          (* the position a term gets, as fromast.sml places Rune's: AsIs (a parenthesised phrase is its phrase, with that phrase's
             position); Once, at the node; Twice, at the node around a term already positioned there (fromast.sml's `exp` wraps
             what `exp'` built with `caseOf` or `fnMatch`); At f, the position of another term (an application is positioned at
             its function, a match rule at its pattern); IfNot, at the node unless positioned already *)
          datatype wrap = AsIs | Once | Twice | At of term | IfNot
          val raw0 = Con ("", [])
          fun startTok (E.Node (_, s, _, _)) = s | startTok (E.Leaf i) = i
          fun endTok (E.Node (_, _, e, _)) = e | endTok (E.Leaf i) = i + 1
          val (raw, wrap) =
            case #origin inf of
              G.Bare _ =>
                if isInfixProd name then (infixTerm t, AsIs)
                (* an atomic phrase whose derived form is an expression or a pattern (# lab, a list, a sequence, a tuple) stands
                   for it: the injection is not applied twice; parentheses group and are not phrases of Rune's AST *)
                else if name = "exp/atexp" then
                  (case ss of
                     [SPh (_, _, k)] => let val c = termOf k in if isParen k then (c, AsIs) else if isExpTerm c then (c, Once) else (con (name, [c]), Once) end
                   | _ => (bareTerm (name, cls, pos, ss), Once))
                else if name = "pat/atpat" then
                  (case ss of
                     [SPh (_, _, k)] => let val c = termOf k in if isParen k then (c, AsIs) else if isPatTerm c then (c, IfNot) else (con (name, [c]), IfNot) end
                   | _ => (bareTerm (name, cls, pos, ss), IfNot))
                else if name = "atexp/( exp )" orelse name = "atpat/( pat )" orelse name = "ty/( ty )" then
                  (case ss of [SPh (_, _, k)] => (termOf k, AsIs) | _ => (bareTerm (name, cls, pos, ss), IfNot))
                else if cls = "tyseq" orelse cls = "tyvarseq" then (Con ("tys", List.concat (List.map (fn SPh (_, _, k) => [termOf k] | SId (c, _, i) => [idTerm (c, i)] | SVec (_, es) => List.map elemTerm es | _ => []) ss)), AsIs)
                else if name = "exp/exp atexp" then
                  let val r = bareTerm (name, cls, pos, ss) in (r, At (case r of Con (_, f :: _) => f | _ => r)) end
                else if name = "exp/fn match" then (bareTerm (name, cls, pos, ss), Twice)
                else if name = "mrule/pat => exp" then
                  let val r = bareTerm (name, cls, pos, ss) in (r, At (case r of Con (_, pt :: _) => pt | _ => r)) end
                else if name = "match/mrule <| match>" then
                  let val r = bareTerm (name, cls, pos, ss) in (r, At (case r of Con (_, mr :: _) => mr | _ => r)) end
                else if cls = "exp" then (bareTerm (name, cls, pos, ss), Once)
                else if name = "fundec/functor funbind" then
                  let val r = bareTerm (name, cls, pos, ss) in (r, At (case r of Con (_, f :: _) => f | _ => r)) end
                (* Rune's parser spans a where type clause from its `type` and a sharing specification from `sharing` *)
                else if name = "sigexp/sigexp where type tyvarseq longtycon = ty" then
                  (bareTerm (name, cls, pos, ss), At (withPos (offsetAt (endTok (List.hd kids) + 1), raw0)))
                else if name = F.sharingProd then
                  (bareTerm (name, cls, pos, ss), At (withPos (offsetAt (endTok (List.hd kids)), raw0)))
                else (bareTerm (name, cls, pos, ss), IfNot)
            | G.Derived id =>
                (derivedTerm (id, cls, t, pos, ss),
                 if cls = "exp" then Once
                 (* the derived forms that are sequences of specifications: Rune's parser gives the members, fromast.sml joins them without a position *)
                 else if id = "spec/include sigid ... sigidn" orelse id = "spec/type tyvarseq tycon = ty and ... and tyvarseqn tyconn = tyn" then AsIs
                 else IfNot)
            | G.Special "prim" =>
                let val nm = (case tokAt (ident (ss, "scon")) of Token.STRING s => s | _ => reject (pos, "expected string literal after _prim"))
                    val _ = F.primForms := !F.primForms + 1
                    val _ = if List.exists (fn n => n = nm) (!primsUsed) then () else primsUsed := nm :: !primsUsed
                in (con ("exp/exp : ty", [at (F.expOf (con ("atexp/longvid", [Str ("_prim:" ^ nm)]))), termOf (phrase (ss, "ty"))]), Once) end
            | G.Special "overload" => reject (pos, "not supported by the oracle: _overload in a program (the library's declarations are)")
            | G.Special sp => raise Fail ("termOf: the production " ^ sp ^ " outside its form")
            | G.Helper _ => raise Fail "termOf: a helper"
        in
          case wrap of
            AsIs => raw
          | Once => at raw
          | Twice => at (at raw)
          | At f => withPos (posOr (f, pos), raw)
          | IfNot => if positioned p andalso not (isPositioned raw) then at raw else raw
        end

  (* the args of a bare production: one per identifier, phrase, option with a nonterminal, or vector *)
  and argsOf (ss : slot list) : term list =
    List.concat (List.map (fn SId (c, _, i) => [idTerm (c, i)]
                            (* an atomic argument built from an expression or a pattern: a parenthesised phrase is that phrase (Rune's AST has no
                               parentheses), a derived form is positioned at the argument as fromast.sml's exp and pat position every phrase *)
                            | SPh ("atexp", _, k) => [let val t = termOf k in if isExpTerm t then F.atexpOf (if isParenNode k then t else withPos (posOfTree k, t)) else t end]
                            | SPh ("atpat", _, k) => [let val t = termOf k in if isPatTerm t then F.atpatOf (if isParenNode k then t else withPos (posOfTree k, t)) else t end]
                            | SPh (_, _, k) => [termOf k]
                            | SOpt NONE => [none]
                            | SOpt (SOME inner) => [Con ("<>", argsOf inner)]
                            | SVec (_, es) => [Con ("seq", List.map elemTerm es)]) ss)
  and elemTerm (e : slot list) : term = (case argsOf e of [x] => x | xs => Con ("tuple", xs))

  and bareTerm (name, cls, pos, ss) : term =
    if String.isPrefix "dec/infix" name orelse String.isPrefix "dec/nonfix" name then withPos (pos, con ("dec/", []))    (* 2.6: directives are omitted from the rules *)
    else if name = "dec/val tyvarseq valbind" then valDec (pos, ss)
    else
      let val args = argsFor (name, ss)
          val raw = con (name, args)
      in
        (* the restrictions of 2.9 and 3.5 and the scoping of 4.6, as fromast.sml checks them *)
        case name of
          "atexp/{ <exprow> }" => (checkLabels (pos, rowLabels (List.hd args)); raw)
        | "atpat/{ <patrow> }" => (checkLabels (pos, rowLabels (List.hd args)); raw)
        | "ty/{ <tyrow> }" => (checkLabels (pos, rowLabels (List.hd args)); raw)
        | "dec/type typbind" => (checkTypbinds (pos, typbinds (List.hd args)); raw)
        | "dec/datatype datbind" => lazyDatatype (pos, List.hd args, [], NONE, raw)
        | "dec/abstype datbind with dec end" =>
            (if List.null (!lazyPending) then () else (lazyPending := []; reject (pos, "not supported by the oracle: abstype lazy (spec/ext/lazy.rs gives no such form)"));
             checkDatbinds (pos, datbinds (List.hd args)); raw)
        | "dec/exception exbind" =>
            (checkExbinds (pos, exbinds (List.hd args)); List.app checkExbindTyvars (exbindTys (List.hd args));
             List.app (fn (n, _) => lazyShadow n) (exbinds (List.hd args)); raw)
        (* the constructor forms of the lazy layer, rewritten where a lazy constructor is used *)
        | "atexp/longvid" => (case lazyLookup (List.hd args) of SOME (twin, hasArg) => lazyConExp (pos, List.hd args, twin, hasArg) | NONE => raw)
        | "atpat/longvid" => (case lazyLookup (List.hd args) of SOME (twin, _) => lazyConAtpat (pos, List.hd args, twin) | NONE => raw)
        | "pat/longvid atpat" => (case args of [id, a] => (case lazyLookup id of SOME (twin, _) => lazyConPat (pos, id, twin, a) | NONE => raw) | _ => raw)
        | "dec/open longstrid ... longstridn" =>
            (List.app (fn id => case lazyStr (!lazyEnv, (case idParts id of (path, s) => path @ [s])) of SOME env => lazyOpen env | NONE => ()) (case args of [Con ("seq", ids)] => ids | _ => []); raw)
        | "spec/val valdesc" =>
            let val ds = valdescs (List.hd args)
            in checkReserved (ds, false); checkDupSpec (pos, "value", List.map #1 ds); raw end
        | "spec/type typdesc" => (checkTypdescs (pos, typdescs (List.hd args)); raw)
        | "spec/eqtype typdesc" => (checkTypdescs (pos, typdescs (List.hd args)); raw)
        | "spec/datatype datdesc" => (checkDatdescs (pos, datbinds (List.hd args)); raw)
        | "spec/exception exdesc" =>
            let val ds = exdescs (List.hd args)
            in checkReserved (ds, true); checkDupSpec (pos, "exception", List.map #1 ds); raw end
        | "spec/structure strdesc" => (checkDupSpec (pos, "structure", strdescNames (List.hd args)); raw)
        | "strdec/structure strbind" => (checkDupBind (pos, "structure", bindNames (List.hd args)); raw)
        | "sigdec/signature sigbind" => (checkDupBind (pos, "signature", bindNames (List.hd args)); raw)
        | "fundec/functor funbind" => (checkDupBind (pos, "functor", bindNames (List.hd args)); raw)
        | "sigexp/sigexp where type tyvarseq longtycon = ty" =>
            (case args of [_, tvs, _, ty] => (checkTyvarseq (pos, tyvarNames tvs); checkClosed (tyvarNames tvs, ty); raw) | _ => raw)
        | _ => raw
      end

  (* the arguments of a bare production, with the scopes of the lazy constructors (above) where the form opens one *)
  and argsFor (name : string, ss : slot list) : term list =
    case name of
      "atexp/let dec in exp end" => #1 (lazyScoped (fn () => argsOf ss))
    | "strexp/let strdec in strexp end" => #1 (lazyScoped (fn () => argsOf ss))
    | "dec/local dec in dec end" => (case ss of [SPh (_, _, a), SPh (_, _, b)] => let val (x, y) = lazyLocal (fn () => termOf a, fn () => termOf b) in [x, y] end | _ => argsOf ss)
    | "strdec/local strdec in strdec end" => (case ss of [SPh (_, _, a), SPh (_, _, b)] => let val (x, y) = lazyLocal (fn () => termOf a, fn () => termOf b) in [x, y] end | _ => argsOf ss)
    | "strexp/struct strdec end" => let val (args, env) = lazyScoped (fn () => argsOf ss) in lazyResult := env; args end
    | "strexp/longstrid" => let val args = argsOf ss in lazyResult := (case args of [id] => (case lazyStr (!lazyEnv, (case idParts id of (path, s) => path @ [s])) of SOME e => e | NONE => lazyNone) | _ => lazyNone); args end
    | "strexp/funid ( strexp )" => let val args = argsOf ss in lazyResult := (case args of [f, _] => lazyFunctor (Pretty.id f) | _ => lazyNone); args end
    | "strbind/strid = strexp <and strbind>" =>
        (case ss of
           SId (_, _, i) :: SPh (_, _, se) :: rest =>
             let val seT = termOf se
                 val _ = lazyAddStr (vidName i, !lazyResult)
             in Str (vidName i) :: seT :: argsOf rest end
         | _ => argsOf ss)
    | "funbind/funid ( strid : sigexp ) = strexp <and funbind>" =>
        (case ss of
           SId (_, _, f) :: SId (_, _, st) :: SPh (_, _, sg) :: SPh (_, _, se) :: rest =>
             let val sgT = termOf sg
                 val (seT, _) = lazyScoped (fn () => termOf se)
                 val _ = lazyFunctors := (vidName f, !lazyResult) :: !lazyFunctors
             in Str (vidName f) :: Str (vidName st) :: sgT :: seT :: argsOf rest end
         | _ => argsOf ss)
    | _ => argsOf ss

  (* datatype datbind <withtype typbind> whose datbind has lazy members (the layer's datbind form, which left them in
     lazyPending): each member tyvarseq tycon = conbind became tyvarseq tycon! = conbind! and the declaration gains
     withtype tyvarseq tycon = tyvarseq tycon! susp, expanded as Appendix A expands a withtype; the constructors come
     into scope after the declaration *)
  and lazyDatatype (pos, db : term, tbs0 : (string list * string * term * int) list, tb0 : term option, plain : term) : term =
    let val pend = !lazyPending
        val _ = lazyPending := []
        (* the constructors of the strict members shadow lazy ones of their names *)
        val _ = List.app (fn (_, tc, cs, _) => if List.exists (fn (_, t, _, _, _) => lazyTwin t = tc) pend then () else List.app (fn (c, _, _) => lazyShadow c) cs) (datbinds db)
    in
      if List.null pend then (checkDatbinds (pos, datbinds db); plain)
      else
        let val lazyTbs = List.map (fn (tvs, tc, twin, bpos, _) => (tvs, tc, suspTy (tvs, twin, bpos), bpos)) pend
            val tbs = tbs0 @ List.map (fn (tvs, tc, ty, bpos) => (tyvarNames tvs, tc, ty, bpos)) lazyTbs
            val tb = typbindChain (lazyTbs, (case tb0 of SOME t => t | NONE => none))
            val dbs = datbinds db
            val _ = (checkDatbinds (pos, dbs); checkTypbinds (pos, tbs);
                     case F.dupOf (List.map #2 dbs @ List.map #2 tbs) of SOME t => reject (pos, "duplicate type constructor '" ^ t ^ "'") | NONE => ())
            val d = con ("dec/dec <;> dec", [withPos (pos, con ("dec/datatype datbind", [expandWithtype (db, tbs)])), withPos (pos, con ("dec/type typbind", [tb]))])
            val _ = List.app (fn (_, _, _, _, cons) => List.app lazyAddCon cons) pend
        in d end
    end

  and rowLabels (t : term) : string list =
    case deref t of
      Con ("<>", [r]) => rowLabels r
    | Con (c, l :: _ :: rest) =>
        if String.isPrefix "exprow/" c orelse String.isPrefix "patrow/" c orelse String.isPrefix "tyrow/" c
        then Pretty.id l :: (case rest of [oo] => rowLabels oo | _ => []) else []
    | _ => []
  and valdescs (t : term) = (case deref t of Con ("valdesc/vid : ty <and valdesc>", [v, _, oo]) => (Pretty.id v, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => valdescs r | _ => []) | _ => [])
  and exdescs (t : term) = (case deref t of Con ("exdesc/vid <of ty> <and exdesc>", [v, _, oo]) => (Pretty.id v, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => exdescs r | _ => []) | _ => [])
  and typdescs (t : term) = (case deref t of Con ("typdesc/tyvarseq tycon <and typdesc>", [tvs, tc, oo]) => (tyvarNames tvs, Pretty.id tc, posOr (t, 0)) :: (case deref oo of Con ("<>", [r]) => typdescs r | _ => []) | _ => [])
  and strdescNames (t : term) = (case deref t of Con ("strdesc/strid : sigexp <and strdesc>", [s, _, oo]) => Pretty.id s :: (case deref oo of Con ("<>", [r]) => strdescNames r | _ => []) | _ => [])
  and bindNames (t : term) = (case deref t of Con (c, s :: rest) => if String.isPrefix "strbind/" c orelse String.isPrefix "sigbind/" c orelse String.isPrefix "funbind/" c then Pretty.id s :: (case List.rev rest of oo :: _ => (case deref oo of Con ("<>", [r]) => bindNames r | _ => []) | [] => []) else [] | _ => [])
  and checkReserved (names : (string * int) list, withIt : bool) =
    List.app (fn (n, npos) => if List.exists (fn r => r = n) F.reservedVids orelse (withIt andalso n = "it") then reject (npos, "'" ^ n ^ "' cannot be rebound") else ()) names
  and checkDupSpec (pos, what, names : string list) = (case F.dupOf names of SOME n => reject (pos, "duplicate specification of " ^ what ^ " '" ^ n ^ "'") | NONE => ())
  and checkDupBind (pos, what, names : string list) = (case F.dupOf names of SOME n => reject (pos, "duplicate " ^ what ^ " '" ^ n ^ "' in the binding") | NONE => ())
  and checkTypdescs (pos, ds) = (List.app (fn (tvs, _, dpos) => checkTyvarseq (dpos, tvs)) ds; checkDupSpec (pos, "type", List.map #2 ds))
  and checkDatdescs (pos, dbs) =
    let val cons = List.concat (List.map (fn (_, _, cs, _) => List.map (fn (c, _, cpos) => (c, cpos)) cs) dbs)
        val _ = List.app (fn (tvs, _, cs, bpos) => (checkTyvarseq (bpos, tvs); List.app (fn (_, SOME ty, _) => checkClosed (tvs, ty) | _ => ()) cs)) dbs
        val _ = checkReserved (cons, true)
        val _ = checkDupSpec (pos, "type", List.map #2 dbs)
    in case F.dupOf (List.map #1 cons) of SOME c => reject (pos, "duplicate constructor '" ^ c ^ "'") | NONE => () end

  (* val tyvarseq valbind: the restrictions on the bindings, then the scoping of 4.6 around the conversion; the valbind is built as
     written, `rec` where the text has it (Rune's parser hoists a `rec` inside an and-chain into a local declaration) *)
  and valDec (pos, ss) : term =
    let
      val tvsT = termOf (phrase (ss, "tyvarseq"))
      val tvs = tyvarNames tvsT
      val vbTree = phrase (ss, "valbind")
      val occurring = tyvarsIn vbTree
    in
      withScope (tvs, occurring, pos, fn tvs' =>
        let
          val binds : (term * term) list ref = ref []
          (* the lazy members of a rec chain (the layer's val rec lazy): variable, expression, position; taken out of the chain *)
          val lazyRecs : (string * term * int) list ref = ref []
          fun isFn e = (case stripPos' e of Con ("exp/fn match", _) => true | Con ("exp/exp : ty", [e', _]) => isFn e' | _ => false)
          fun restOf (ss, isRec) = (case optSlot (ss, 0) of SOME (SOME inner) => valbind (phrase (inner, "valbind"), isRec) | _ => NONE)
          and valbind (t : E.tree, isRec : bool) : term option =
            let val ss = slots t in
              case nameOf t of
                "valbind/rec valbind" => (case valbind (phrase (ss, "valbind"), true) of SOME vb => SOME (con ("valbind/rec valbind", [vb])) | NONE => NONE)
              | "valbind/lazy pat = exp <and valbind>" =>
                  (* val lazy pat = exp ==> pat = $ (case exp of $ vid => vid); under rec, a member of the val rec lazy form *)
                  let val p = termOf (phrase (ss, "pat"))
                      val e = termOf (phrase (ss, "exp"))
                      val _ = binds := !binds @ [(p, e)]
                      val ppos = posOr (p, pos)
                  in
                    if isRec then
                      (case patVars p of
                         [(v, _)] => (case stripPos' p of Con ("pat/atpat", [a]) => (case stripPos' a of Con ("atpat/longvid", _) => () | _ => reject (ppos, "the pattern of a val rec lazy must be a variable"))
                                                       | _ => reject (ppos, "the pattern of a val rec lazy must be a variable");
                                      lazyRecs := !lazyRecs @ [(v, e, ppos)])
                       | _ => reject (ppos, "the pattern of a val rec lazy must be a variable");
                       restOf (ss, isRec))
                    else
                      let val rest = (case restOf (ss, isRec) of SOME r => some r | NONE => none)
                      in SOME (con ("valbind/pat = exp <and valbind>", [p, suspExp (posOr (e, pos), F.atexpOf (forceExp (posOr (e, pos), e))), rest])) end
                  end
              | _ =>
                  let val p = termOf (phrase (ss, "pat"))
                      val e = termOf (phrase (ss, "exp"))
                      val _ = if isRec andalso not (isFn e) then reject (posOr (e, pos), "val rec right-hand side must be a function expression") else ()
                      val _ = binds := !binds @ [(p, e)]
                      val rest = (case restOf (ss, isRec) of SOME r => some r | NONE => none)
                  in SOME (con ("valbind/pat = exp <and valbind>", [p, e, rest])) end
            end
          val vb = valbind (vbTree, false)
          val _ = checkValBinds (pos, !binds)
          val sp = spanOfPos pos
          fun valOf' (tvs, vbT) = withPos (pos, con ("dec/val tyvarseq valbind", [F.tyvarseq tvs, vbT]))
          fun decSeq [] = withPos (pos, con ("dec/", []))
            | decSeq [d] = d
            | decSeq (d :: ds) = con ("dec/dec <;> dec", [d, decSeq ds])
        in
          case (vb, !lazyRecs) of
            (SOME vbT, []) => con ("dec/val tyvarseq valbind", [F.tyvarseq tvs', vbT])
          | (_, recs) =>
              (* val tyvarseq rec lazy vid1 = exp1 and ... <and valbind> ==> local val vid1' = ref ($ (raise Bind)) and ... in
                 val tyvarseq vid1 = $ (case vid1' of ref ($ vid'') => vid'') and ... ; <val tyvarseq rec valbind> ;
                 val _ = (vid1' := $ (case exp1 of $ vid'' => vid'') ; ...) end  (the paper's Figure 5) *)
              let val cells = List.map (fn (v, e, vpos) => (v, F.freshName "%cell", e, vpos)) recs
                  val placeholder = suspExp (pos, F.atexpOf (withPos (pos, con ("exp/raise exp", [F.varExp "Bind"]))))
                  val cellDec = valOf' ([], F.valbindOf (List.map (fn (_, c, _, vpos) => (withPos (vpos, F.varPat c), withPos (vpos, F.app (F.varExp "ref", placeholder)))) cells))
                  fun readCell (c, vpos) =
                    let val v = F.freshName "%force"
                    in suspExp (vpos, F.atexpOf (F.caseOf (spanOfPos vpos, F.varExp c, [(withPos (vpos, con ("pat/longvid atpat", [Str "ref", F.atpatOf (forcePat (vpos, F.atpatOf (F.varPat v)))])), F.varExp v)]))) end
                  val vidDec = valOf' (tvs', F.valbindOf (List.map (fn (v, c, _, vpos) => (withPos (vpos, F.varPat v), readCell (c, vpos))) cells))
                  val recDec = (case vb of SOME vbT => [valOf' (tvs', vbT)] | NONE => [])
                  val assigns = List.map (fn (_, c, e, vpos) => withPos (vpos, F.app (F.varExp ":=", F.tupleExp [F.varExp c, suspExp (vpos, F.atexpOf (forceExp (vpos, e)))]))) cells
                  val assignDec = valOf' ([], F.valbindOf [(withPos (pos, F.wild), seqOf (sp, assigns))])
              in withPos (pos, con ("dec/local dec in dec end", [cellDec, decSeq (vidDec :: recDec @ [assignDec])])) end
        end)
    end

  (* an infixed application or construction: the chain flattened, resolved by precedence, built as 2.6 says *)
  and infixTerm (t : E.tree) : term =
    let
      val isExp = String.isPrefix "exp/" (nameOf t)
      fun items (t : E.tree) : term item list =
        if isInfixProd (nameOf t) then
          (case slots t of
             [SPh (_, _, l), SId (_, _, i), SPh (_, _, r)] =>
               let val name = vidName i
                   val fx = (case (!curFix) i name of SOME f => f | NONE => (0, false))
               in items l @ [Oper (name, i, fx), Operand (termOf r)] end
           | _ => raise Fail "infixTerm: shape")
        else [Operand (termOf t)]
      fun binop (s, i, l, r) =
        let val opPos = offsetAt i
            val lpos = posOr (l, opPos)
        in
          if isExp then
            let val f = (case lazyLookup (Str s) of SOME (twin, hasArg) => withPos (opPos, F.expOf (lazyConExp (opPos, Str s, twin, hasArg)))
                                                   | NONE => withPos (opPos, F.expOf (con ("atexp/longvid", [Str s]))))
            in withPos (lpos, con ("exp/exp atexp", [f, F.atexpOf (F.tupleExp [l, r])])) end
          else (case lazyLookup (Str s) of
                  SOME (twin, _) => lazyConPat (lpos, Str s, twin, F.atpatOf (F.tuplePat [l, r]))
                | NONE => withPos (lpos, con ("pat/longvid atpat", [Str s, F.atpatOf (F.tuplePat [l, r])])))
        end
    in resolveInfix (items t, binop) end

  (* ---- the derived forms: the rewriting of fromast.sml over the form's parts ---- *)
  and derivedTerm (id : string, cls : string, t : E.tree, pos : int, ss : slot list) : term =
    let
      val sp = spanOfPos pos
      fun ph name = termOf (phrase (ss, name))
      fun optTerm k = (case optSlot (ss, k) of SOME (SOME inner) => SOME inner | _ => NONE)
      fun vecTerms () = List.map (fn e => (case argsOf e of [x] => x | xs => Con ("tuple", xs))) (vecSlot ss)
    in
      case id of
        "atexp/( )" => F.atexpOf (F.recordExp [])
      | "atexp/( exp , ... , expn )" => F.atexpOf (F.tupleExp (vecTerms ()))
      | "atexp/# lab" => let val x = F.freshName "sel" in F.fnMatch (sp, [(F.recordPat ([(labName (ident (ss, "lab")), F.varPat x)], true), F.varExp x)]) end
      | "exp/case exp of match" => F.caseOf (sp, ph "exp", mrulesOf (phrase (ss, "match")))
      | "exp/if exp then exp else exp" => F.caseOf (sp, ph "exp1", [(F.varPat "true", ph "exp2"), (F.varPat "false", ph "exp3")])
      | "exp/exp orelse exp" => F.caseOf (sp, ph "exp1", [(F.varPat "true", F.varExp "true"), (F.varPat "false", ph "exp2")])
      | "exp/exp andalso exp" => F.caseOf (sp, ph "exp1", [(F.varPat "true", ph "exp2"), (F.varPat "false", F.varExp "false")])
      | "atexp/( exp ; ... ; expn ; exp )" => seqOf (sp, vecTerms () @ [ph "exp"])
      | "exp/( exp ; ... ; expn ; exp )" => seqOf (sp, vecTerms () @ [ph "exp"])
      | "atexp/let dec in exp ; ... ; expn end" =>
          let val (d, es) = #1 (lazyScoped (fn () => let val d = ph "dec" in (d, vecTerms ()) end))
          in con ("atexp/let dec in exp end", [d, withPos (pos, seqOf (sp, es))]) end
      | "exp/while exp do exp" =>
          let val v = F.freshName "while"
              val unitE = F.recordExp []
              val callV = F.app (F.varExp v, unitE)
              val body = F.caseOf (sp, ph "exp1", [(F.varPat "true", F.caseOf (sp, ph "exp2", [(F.wild, callV)])), (F.varPat "false", unitE)])
              val fnV = F.fnMatch (sp, [(F.recordPat ([], false), body)])
              val d = con ("dec/val tyvarseq valbind", [F.tyvarseq [], con ("valbind/rec valbind", [con ("valbind/pat = exp <and valbind>", [F.varPat v, fnV, none])])])
          in F.expOf (con ("atexp/let dec in exp end", [withPos (pos, d), callV])) end
      | "atexp/[ exp , ... , expn ]" => listExp (vecTerms ())
      | "exp/[ exp , ... , expn ]" => listExp (vecTerms ())
      | "atpat/( )" => F.recordPat ([], false)
      | "atpat/( pat , ... , patn )" => F.tuplePat (vecTerms ())
      | "atpat/[ pat , ... , patn ]" =>
          List.foldr (fn (p, acc) => con ("pat/longvid atpat", [Str "::", F.atpatOf (F.tuplePat [p, acc])])) (F.varPat "nil") (vecTerms ())
      | "patrow/vid <: ty> <as pat> <, patrow>" =>
          let val i = ident (ss, "vid")
              val v = vidName i
              val vpos = offsetAt i
              val tyO = Option.map (fn inner => termOf (phrase (inner, "ty"))) (optTerm 0)
              val patO = Option.map (fn inner => termOf (phrase (inner, "pat"))) (optTerm 1)
              val rest = Option.map (fn inner => termOf (phrase (inner, "patrow"))) (optTerm 2)
              val p = (case (tyO, patO) of
                         (_, SOME p) => withPos (vpos, con ("pat/vid <: ty> as pat", [Str v, (case tyO of SOME ty => some ty | NONE => none), p]))
                       | (SOME ty, NONE) => withPos (vpos, con ("pat/pat : ty", [withPos (vpos, F.varPat v), ty]))
                       | (NONE, NONE) => withPos (vpos, F.varPat v))
          in con ("patrow/lab = pat <, patrow>", [Str v, p, (case rest of SOME r => some r | NONE => none)]) end
      | "ty/ty * ... * tyn" =>
          let val ts = vecTerms ()
              fun row [] = raise Fail "tyrow"
                | row [(l, t)] = con ("tyrow/lab : ty <, tyrow>", [F.lab l, t, none])
                | row ((l, t) :: rest) = con ("tyrow/lab : ty <, tyrow>", [F.lab l, t, some (row rest)])
          in con ("ty/{ <tyrow> }", [some (row (ListPair.zip (List.tabulate (List.length ts, fn i => Int.toString (i + 1)), ts)))]) end
      | "dec/fun tyvarseq fvalbind" => funDec (pos, ss)
      | "dec/datatype datbind withtype typbind" =>
          let val db = ph "datbind" val tb = ph "typbind"
              val dbs = datbinds db val tbs = typbinds tb
              val _ = (checkDatbinds (pos, dbs); checkTypbinds (pos, tbs);
                       case F.dupOf (List.map #2 dbs @ List.map #2 tbs) of SOME t => reject (pos, "duplicate type constructor '" ^ t ^ "'") | NONE => ())
              val plain = con ("dec/dec <;> dec", [withPos (pos, con ("dec/datatype datbind", [expandWithtype (db, tbs)])), withPos (pos, con ("dec/type typbind", [tb]))])
          in lazyDatatype (pos, db, tbs, SOME tb, plain) end
      (* the lazy layer: datbind ::= lazy tyvarseq tycon = conbind <and datbind> ==> tyvarseq tycon! = conbind! <and datbind>, the
         member left in lazyPending for the declaration (lazyDatatype), which gains the withtype and brings the constructors into scope *)
      | "datbind/lazy tyvarseq tycon = conbind <and datbind>" =>
          let val tvs = ph "tyvarseq"
              val tc = vidName (ident (ss, "tycon"))
              val bpos = posOfTree (phrase (ss, "tyvarseq"))
              val (cb, cons) = renameConbind (ph "conbind")
              val _ = lazyPending := !lazyPending @ [(tvs, tc, lazyTwin tc, bpos, cons)]
              val rest = (case optTerm 0 of SOME inner => some (termOf (phrase (inner, "datbind"))) | NONE => none)
          in con ("datbind/tyvarseq tycon = conbind <and datbind>", [tvs, Str (lazyTwin tc), cb, rest]) end
      | "dec/abstype datbind withtype typbind with dec end" =>
          let val db = ph "datbind" val tb = ph "typbind" val d = ph "dec"
              val dbs = datbinds db val tbs = typbinds tb
              val _ = (checkDatbinds (pos, dbs); checkTypbinds (pos, tbs))
          in con ("dec/abstype datbind with dec end", [expandWithtype (db, tbs), con ("dec/dec <;> dec", [withPos (pos, con ("dec/type typbind", [tb])), d])]) end
      (* Modules, Figures 18 and 19 *)
      | "strbind/strid : sigexp = strexp <and strbind>" => strbindAscribed (ss, "strexp/strexp : sigexp", pos)
      | "strbind/strid :> sigexp = strexp <and strbind>" => strbindAscribed (ss, "strexp/strexp :> sigexp", pos)
      | "strexp/funid ( strdec )" =>
          let val d = phrase (ss, "strdec")
              (* an empty strdec is spanned from the parenthesis before it (Rune's parser) *)
              val dpos = (case d of E.Node (_, s, e, _) => if s = e then offsetAt (s - 1) else offsetAt s | _ => posOfTree d)
              val (dT, _) = lazyScoped (fn () => termOf d)
              val _ = lazyResult := lazyFunctor (vidName (ident (ss, "funid")))
          in con ("strexp/funid ( strexp )", [Str (vidName (ident (ss, "funid"))), withPos (dpos, con ("strexp/struct strdec end", [dT]))]) end
      | "funbind/funid ( strid : sigexp ) : sigexp = strexp <and funbind>" => funbindAscribed (ss, "strexp/strexp : sigexp", pos)
      | "funbind/funid ( strid : sigexp ) :> sigexp = strexp <and funbind>" => funbindAscribed (ss, "strexp/strexp :> sigexp", pos)
      | "funbind/funid ( spec ) <: sigexp> = strexp <and funbind>" => funbindSpec (ss, "strexp/strexp : sigexp", pos)
      | "funbind/funid ( spec ) <:> sigexp> = strexp <and funbind>" => funbindSpec (ss, "strexp/strexp :> sigexp", pos)
      | "spec/type tyvarseq tycon = ty" =>
          let val tvs = ph "tyvarseq" val tc = Str (vidName (ident (ss, "tycon"))) val ty = ph "ty"
              val bpos = posOfTree (phrase (ss, "tyvarseq"))
              val _ = (checkTyvarseq (bpos, tyvarNames tvs); checkClosed (tyvarNames tvs, ty))
              val td = withPos (bpos, con ("spec/type typdesc", [withPos (bpos, con ("typdesc/tyvarseq tycon <and typdesc>", [tvs, tc, none]))]))
          in withPos (bpos, con ("spec/include sigexp", [withPos (bpos, con (F.whereProd, [withPos (bpos, con ("sigexp/sig spec end", [td])), tvs, tc, ty]))])) end
      | "spec/type tyvarseq tycon = ty and ... and tyvarseqn tyconn = tyn" =>
          let val es = vecSlot ss
              val specs = List.map (fn e => (case argsOf e of [tvs, tc, ty] =>
                                               let val epos = (case e of SPh (_, _, k) :: _ => posOfTree k | _ => pos)
                                                   val _ = (checkTyvarseq (epos, tyvarNames tvs); checkClosed (tyvarNames tvs, ty))
                                                   val td = withPos (epos, con ("spec/type typdesc", [withPos (epos, con ("typdesc/tyvarseq tycon <and typdesc>", [tvs, tc, none]))]))
                                               in withPos (epos, con ("spec/include sigexp", [withPos (epos, con (F.whereProd, [withPos (epos, con ("sigexp/sig spec end", [td])), tvs, tc, ty]))])) end
                                             | _ => raise Fail "type ... and ...")) es
          in specSeq specs end
      | "spec/include sigid ... sigidn" =>
          specSeq (List.map (fn (j, e) => (case e of [SId (_, _, i)] => withPos (if j = 0 then pos else offsetAt i, con ("spec/include sigexp", [withPos (offsetAt i, con ("sigexp/sigid", [Str (vidName i)]))])) | _ => raise Fail "include"))
                     (ListPair.zip (List.tabulate (List.length (vecSlot ss), fn j => j), vecSlot ss)))
      | "spec/spec sharing longstrid = ... = longstridk" =>
          let val specT = termOf (phrase (ss, "spec"))
              val spos = (case phrase (ss, "spec") of E.Node (_, _, e, _) => offsetAt e | _ => pos)
          in sharingStructures (spos, specT, vecSlot ss) end
      | "sigexp/sigexp where type tyvarseq longtycon = ty and type ... and type tyvarseqn longtyconn = tyn" =>
          List.foldl (fn (e, acc) =>
                        (case argsOf e of
                           [tvs, id, ty] =>
                             let val epos = (case e of SPh (_, _, E.Node (_, s, _, _)) :: _ => offsetAt (s - 1) | _ => pos)
                             in checkTyvarseq (epos, tyvarNames tvs); checkClosed (tyvarNames tvs, ty); withPos (epos, con (F.whereProd, [acc, tvs, id, ty])) end
                         | _ => raise Fail "where type"))
                     (ph "sigexp") (vecSlot ss)
      | _ => reject (pos, "not supported by the oracle: the derived form " ^ id ^ " has no rewriting in the parser")
    end

  and mrulesOf (t : E.tree) : (term * term) list =
    let val ss = slots t
        val mss = slots (phrase (ss, "mrule"))
        val p = termOf (phrase (mss, "pat"))
        val e = termOf (phrase (mss, "exp"))
        val rest = (case optSlot (ss, 0) of SOME (SOME inner) => mrulesOf (phrase (inner, "match")) | _ => [])
    in (p, e) :: rest end
  and seqOf (sp, es : term list) : term =
    (case es of
       [] => raise Fail "empty sequence"
     | [e] => e
     | e :: rest => F.caseOf (sp, e, [(F.wild, seqOf (sp, rest))]))
  and listExp (es : term list) : term =
    List.foldr (fn (e, acc) => F.app (F.varExp "::", F.tupleExp [e, acc])) (F.varExp "nil") es
  and specSeq (specs : term list) : term =
    List.foldl (fn (x, acc) => (case stripPos' acc of Con ("spec/", []) => x | _ => con ("spec/spec <;> spec", [acc, x]))) (con ("spec/", [])) specs

  (* the structure bindings with an ascription: strid = strexp : sigexp, the ascription at the signature *)
  and strbindAscribed (ss, prod, pos) : term =
    let val sg = phrase (ss, "sigexp") val se = phrase (ss, "strexp")
        val seT = termOf se
        val _ = lazyAddStr (vidName (ident (ss, "strid")), !lazyResult)
        val body = withPos (pos, con (prod, [seT, termOf sg]))
        val rest = (case optSlot (ss, 0) of SOME (SOME inner) => some (termOf (phrase (inner, "strbind"))) | _ => none)
    in con ("strbind/strid = strexp <and strbind>", [Str (vidName (ident (ss, "strid"))), body, rest]) end
  and funbindAscribed (ss, prod, pos) : term =
    let val sgs = List.filter (fn SPh (_, _, _) => true | _ => false) ss
        val (sg1, sg2, se) = (case List.mapPartial (fn SPh (c, n, k) => SOME (c, n, k) | _ => NONE) ss of
                                 [("sigexp", _, a), ("sigexp", _, b), ("strexp", _, c)] => (a, b, c)
                               | _ => raise Fail "funbind")
        val sg1T = termOf sg1
        val (seT, _) = lazyScoped (fn () => termOf se)
        val _ = lazyFunctors := (vidName (ident (ss, "funid")), !lazyResult) :: !lazyFunctors
        val body = withPos (pos, con (prod, [seT, termOf sg2]))
        val rest = (case optSlot (ss, 0) of SOME (SOME inner) => some (termOf (phrase (inner, "funbind"))) | _ => none)
    in con ("funbind/funid ( strid : sigexp ) = strexp <and funbind>",
            [Str (vidName (ident (ss, "funid"))), Str (vidName (ident (ss, "strid"))), sg1T, body, rest])
    end
  (* funid ( spec ) <: sigexp> = strexp ==> funid ( strid : sig spec end ) = let open strid in strexp <: sigexp> end, strid new *)
  and funbindSpec (ss, prod, pos) : term =
    let val specT = phrase (ss, "spec") val se = phrase (ss, "strexp")
        val x = F.freshName "%arg"
        val spos = (case specT of E.Node (_, s, e, _) => if s = e then offsetAt (s - 1) else offsetAt s | _ => posOfTree specT)
        val sigT = withPos (spos, con ("sigexp/sig spec end", [termOf specT]))
        val (seT, _) = lazyScoped (fn () => termOf se)
        val _ = lazyFunctors := (vidName (ident (ss, "funid")), !lazyResult) :: !lazyFunctors
        val body = (case optSlot (ss, 0) of
                      SOME (SOME inner) => withPos (pos, con (prod, [seT, termOf (phrase (inner, "sigexp"))]))
                    | _ => seT)
        val openX = withPos (spos, con ("strdec/dec", [withPos (spos, con ("dec/open longstrid ... longstridn", [Con ("seq", [Str x])]))]))
        val rest = (case optSlot (ss, 1) of SOME (SOME inner) => some (termOf (phrase (inner, "funbind"))) | _ => none)
    in con ("funbind/funid ( strid : sigexp ) = strexp <and funbind>",
            [Str (vidName (ident (ss, "funid"))), Str x, sigT, withPos (posOfTree se, con ("strexp/let strdec in strexp end", [openX, body])), rest])
    end

  (* Figure 19: spec sharing longstrid1 = ... = longstridk ==> spec sharing type longstridi.longtycon = longstridj.longtycon for every
     longtycon specified in both (i < j), the signature identifiers resolved through the table *)
  and sharingStructures (pos, specT : term, elems : slot list list) : term =
    let
      val paths = List.map (fn e => (case e of [SId (_, _, i)] => (case tokAt i of Token.LONGID (p, s) => p @ [s] | Token.ID s => [s] | _ => []) | _ => [])) elems
      fun tycons path = tyconsOfSpec (structSpec (specT, path))
      fun pairs [] = []
        | pairs (p :: ps) = List.map (fn q => (p, q)) ps @ pairs ps
      val eqs = List.concat (List.map (fn (p, q) =>
                  let val tq = tycons q
                  in List.mapPartial (fn tc => if List.exists (fn x => x = tc) tq then SOME (p @ tc, q @ tc) else NONE) (tycons p) end) (pairs paths))
      fun pathId (path : string list) : term = (case List.rev path of [n] => Str n | n :: rev => Con ("long", List.map Str (List.rev rev) @ [Str n]) | [] => raise Fail "path")
    in List.foldl (fn ((a, b), acc) => withPos (pos, con (F.sharingProd, [acc, Con ("seq", [pathId a, pathId b])]))) specT eqs end
  (* the type constructors a specification term specifies, as paths *)
  and specsOfSigexp (sg : term) : term =
    case stripPos' sg of
      Con ("sigexp/sig spec end", [s]) => s
    | Con ("sigexp/sigid", [n]) => (case List.find (fn (m, _) => m = Pretty.id n) (!sigTable) of SOME (_, s) => s | NONE => con ("spec/", []))
    | Con (c, sg' :: _) => if c = F.whereProd then specsOfSigexp sg' else con ("spec/", [])
    | _ => con ("spec/", [])
  and tyconsOfSpec (s : term) : string list list =
    case stripPos' s of
      Con ("spec/type typdesc", [d]) => List.map (fn (_, n, _) => [n]) (typdescs d)
    | Con ("spec/eqtype typdesc", [d]) => List.map (fn (_, n, _) => [n]) (typdescs d)
    | Con ("spec/datatype datdesc", [d]) => List.map (fn (_, n, _, _) => [n]) (datbinds d)
    | Con ("spec/datatype tycon = datatype longtycon", [n, _]) => [[Pretty.id n]]
    | Con ("spec/structure strdesc", [d]) => List.concat (List.map (fn (n, sg) => List.map (fn p => n :: p) (tyconsOfSpec (specsOfSigexp sg))) (strdescs d))
    | Con ("spec/include sigexp", [sg]) => tyconsOfSpec (specsOfSigexp sg)
    | Con ("spec/spec <;> spec", [a, b]) => tyconsOfSpec a @ tyconsOfSpec b
    | Con (c, s' :: _) => if c = F.sharingProd then tyconsOfSpec s' else []
    | _ => []
  and strdescs (t : term) : (string * term) list =
    (case deref t of Con ("strdesc/strid : sigexp <and strdesc>", [s, sg, oo]) => (Pretty.id s, sg) :: (case deref oo of Con ("<>", [r]) => strdescs r | _ => []) | _ => [])
  and structSpec (s : term, path : string list) : term =
    case path of
      [] => s
    | x :: rest =>
        let fun find (t : term) : term option =
              case stripPos' t of
                Con ("spec/structure strdesc", [d]) => (case List.find (fn (n, _) => n = x) (strdescs d) of SOME (_, sg) => SOME (structSpec (specsOfSigexp sg, rest)) | NONE => NONE)
              | Con ("spec/include sigexp", [sg]) => find (specsOfSigexp sg)
              | Con ("spec/spec <;> spec", [a, b]) => (case find b of SOME r => SOME r | NONE => find a)
              | Con (c, s' :: _) => if c = F.sharingProd then find s' else NONE
              | _ => NONE
        in case find s of SOME r => r | NONE => con ("spec/", []) end

  (* ---- fun tyvarseq fvalbind ==> val tyvarseq rec fvalbind, Figure 17 as fromast.sml's fundef over the clauses ---- *)
  and funDec (pos, ss) : term =
    let
      val tvs = tyvarNames (termOf (phrase (ss, "tyvarseq")))
      val fvTree = phrase (ss, "fvalbind")
      val occurring = tyvarsIn fvTree
      val members = fvalbindMembers fvTree
      val _ = List.app (fn (name, _, cs, _) => if List.exists (fn r => r = name) F.reservedVids then reject (#2 (List.hd cs), "'" ^ name ^ "' cannot be rebound") else ()) members
      val _ = (case F.dupOf (List.map #1 members) of SOME v => reject (pos, "duplicate function name '" ^ v ^ "'") | NONE => ())
      (* a lazy member (the layer's fun lazy): f x1 ... xn <: ty> = $ (f! x1 ... xn) and the clauses of f!, each body e as
         case e of $ v => v; the paper's (fun), delay (f_ x1 ... xn) and force e *)
      fun defs (name, mpos, clauses, false) = [fundef (name, mpos, clauses, fn (_, e) => e)]
        | defs (name, mpos, clauses, true) =
            let val twin = lazyTwin name
                val n = (case clauses of (_, _, pats, _, _) :: _ => List.length pats | [] => 0)
                val resty = (case clauses of (_, _, _, SOME t, _) :: _ => SOME (termOf t) | _ => NONE)
                val xs = List.tabulate (n, fn _ => F.freshName "%arg")
                val call = List.foldl (fn (x, acc) => withPos (mpos, F.app (acc, F.varExp x))) (withPos (mpos, F.varExp twin)) xs
                val body = suspExp (mpos, F.atexpOf call)
                val body = (case resty of SOME t => withPos (mpos, con ("exp/exp : ty", [body, t])) | NONE => body)
                val wrapper = List.foldr (fn (x, acc) => F.fnMatch (spanOfPos mpos, [(withPos (mpos, F.varPat x), acc)])) body xs
                (* the forced clauses carry no `: ty`: ty is the wrapper's, the suspension's type *)
                val forced = List.map (fn (n, cpos, pats, _, e) => (n, cpos, pats, NONE, e)) clauses
            in [(withPos (mpos, F.varPat name), wrapper), fundef (twin, mpos, forced, fn (bpos, e) => forceExp (bpos, e))] end
    in
      withScope (tvs, occurring, pos, fn tvs' =>
        con ("dec/val tyvarseq valbind", [F.tyvarseq tvs', con ("valbind/rec valbind", [F.valbindOf (List.concat (List.map defs members))])]))
    end
  (* the members of an fvalbind: (name, position of the member, clauses, under lazy), a clause (name, position, pats, result type, body) *)
  and fvalbindMembers (t : E.tree) : (string * int * (string * int * E.tree list * E.tree option * E.tree) list * bool) list =
    let val ss = slots t
        val cls = clausesOf (phrase (ss, "fclauses"))
        val (name, cpos, _, _, _) = List.hd cls
        val arity = List.length (#3 (List.hd cls))
        val _ = List.app (fn (n, p, pats, _, _) =>
                  if n <> name then raise Syntax (p, "clauses of '" ^ name ^ "' and '" ^ n ^ "' mixed in one function definition")
                  else if List.length pats <> arity then raise Syntax (p, "clauses of '" ^ name ^ "' have different numbers of arguments")
                  else ()) cls
        val lazy = String.isPrefix "fvalbind/lazy " (nameOf t)
        val rest = (case nameOf t of "fvalbind/fclauses and fvalbind" => fvalbindMembers (phrase (ss, "fvalbind"))
                                    | "fvalbind/lazy fclauses and fvalbind" => fvalbindMembers (phrase (ss, "fvalbind"))
                                    | _ => [])
    in (name, cpos, cls, lazy) :: rest end
  and clausesOf (t : E.tree) : (string * int * E.tree list * E.tree option * E.tree) list =
    let val ss = slots t
        val c = clauseOf (phrase (ss, "fclause"))
    in c :: (case nameOf t of "fclauses/fclause | fclauses" => clausesOf (phrase (ss, "fclauses")) | _ => []) end
  and clauseOf (t : E.tree) : string * int * E.tree list * E.tree option * E.tree =
    let
      val ss = slots t
      val cpos = posOfTree t
      val i = ident (ss, "vid")
      val ty = (case optSlot (ss, 0) of SOME (SOME inner) => SOME (phrase (inner, "ty")) | _ => NONE)
      val body = phrase (ss, "exp")
      val atpats = List.mapPartial (fn SPh ("atpat", _, k) => SOME k | _ => NONE) ss
      fun atpatsOf (k : E.tree) : E.tree list = List.mapPartial (fn SPh ("atpat", _, a) => SOME a | SPh ("atpats1", _, r) => NONE | _ => NONE) (slots k) @ (case List.find (fn SPh (c, _, _) => c = "atpats1" orelse c = "atpats0" | _ => false) (slots k) of SOME (SPh (_, _, r)) => atpatsOf r | _ => [])
      val rest = (case List.find (fn SPh (c, _, _) => c = "atpats1" orelse c = "atpats0" | _ => false) ss of SOME (SPh (_, _, r)) => atpatsOf r | _ => [])
      (* an infixed clause head's two patterns are one tuple pattern (Rune's parser): at its first pattern, or at the parenthesis *)
      val s = (case t of E.Node (_, s, _, _) => s | E.Leaf i => i)
      val firstPat = (case atpats of E.Node (_, s', _, _) :: _ => s' | _ => s)
    in
      case nameOf t of
        "fclause/atpat vid atpat <: ty> = exp" => (vidName i, cpos, [E.Node (~1, firstPat, 0, atpats)], ty, body)
      | "fclause/( atpat vid atpat ) atpats <: ty> = exp" => (vidName i, cpos, E.Node (~1, s, 0, atpats) :: rest, ty, body)
      | _ => (vidName i, cpos, rest, ty, body)
    end
  (* Fig. 17 as fromast.sml's fundef: the fn at the member's position, each clause's tuple at its first pattern; an infixed clause
     head's two patterns are one tuple pattern (Rune's parser), at the first of them, or at the parenthesis *)
  and fundef (name, mpos, clauses, wrapBody : int * term -> term) : term * term =
    let
      val n = (case clauses of (_, _, pats, _, _) :: _ => List.length pats | [] => 0)
      val sp = spanOfPos mpos
      fun patTerm (E.Node (~1, s, _, [a, b])) = withPos (offsetAt s, F.tuplePat [patOfAtpat a, patOfAtpat b])
        | patTerm k = patOfAtpat k
      fun patsOf (_, _, pats, _, _) = List.map patTerm pats
      fun body (_, cpos, _, resty, e) = (case resty of SOME t => con ("exp/exp : ty", [wrapBody (cpos, termOf e), termOf t]) | NONE => wrapBody (cpos, termOf e))
      fun clausePat pats = (case pats of p :: _ => withPos (posOr (p, mpos), F.tuplePat pats) | [] => F.tuplePat [])
      val e =
        if n = 1 then F.fnMatch (sp, List.map (fn c => (List.hd (patsOf c), body c)) clauses)
        else
          let val xs = List.tabulate (n, fn _ => F.freshName "arg")
              val scrut = F.tupleExp (List.map F.varExp xs)
              val rules = List.map (fn c => (clausePat (patsOf c), body c)) clauses
          in List.foldr (fn (x, acc) => F.fnMatch (sp, [(F.varPat x, acc)])) (F.caseOf (sp, scrut, rules)) xs end
    in (withPos (mpos, F.varPat name), e) end
  (* an atomic pattern tree as a pat term, positioned at it (Rune's parser: an atpat is a pat) *)
  and patOfAtpat (a : E.tree) : term =
    let val t = termOf a
    in if isPatTerm t then (if isPositioned t then t else withPos (posOfTree a, t)) else withPos (posOfTree a, con ("pat/atpat", [t])) end

  (* ---- the program: Chapter 8's topdecs, each converted on demand (the driver catches a rejection per topdec).
     A topdec of the book is a chain, strdec <topdec> (Figure 8), and the members of a chain are the declarations
     between two semicolons: each member is converted as a topdec of its own (every member settles on its own: readings
     E.default and 4.11.records at the end of the top-level declaration, as HaMLet and Rune read it under the `level`
     line of the parsing section) and flagged when it continues the chain of the member before it, so that the driver
     nests the chain back as the book's one topdec: rule 187 then fails the chain as a whole when a member does not
     elaborate (the corpus's pedantic_rule187_extension), and rule 188 discards the chain's effect when one raises. ---- *)
  datatype topdecTree = TopStr of E.tree | TopSig of E.tree | TopFun of E.tree | TopExp of E.tree   (* a strdec, sigdec, fundec, or `exp ;` (Figure 18) *)
  fun topdecsOf (t : E.tree) : (bool * topdecTree) list =       (* each with whether it continues the chain before it *)
    let val ss = slots t
        fun rest cls = (case optSlot (ss, 0) of SOME (SOME inner) => topdecsOf (phrase (inner, cls)) | _ => [])
        fun isEmpty (E.Node (_, s, e, _)) = s = e | isEmpty _ = false
        fun continuing ds = (case ds of (_, d) :: more => (true, d) :: more | [] => [])
    in
      case nameOf t of
        "program/topdec ; <program>" => topdecsOf (phrase (ss, "topdec")) @ rest "program"
      | "program/exp ; <program>" => (false, TopExp (phrase (ss, "exp"))) :: rest "program"
      | "topdec/strdec <topdec>" => let val sd = phrase (ss, "strdec") in if isEmpty sd then rest "topdec" else (false, TopStr sd) :: continuing (rest "topdec") end
      | "topdec/sigdec <topdec>" => (false, TopSig (phrase (ss, "sigdec"))) :: continuing (rest "topdec")
      | "topdec/fundec <topdec>" => (false, TopFun (phrase (ss, "fundec"))) :: continuing (rest "topdec")
      | _ => raise Fail ("topdecsOf: " ^ nameOf t)
    end

  fun topdecTerm (td : topdecTree) : term =
    (F.scope := [];
     case td of
       TopStr t => let val r = termOf t in withPos (posOr (r, posOfTree t), con ("topdec/strdec <topdec>", [r, none])) end
     | TopFun t => let val r = termOf t in withPos (posOr (r, posOfTree t), con ("topdec/fundec <topdec>", [r, none])) end
     | TopSig t =>
         let val r = termOf t
             (* the signatures of a sigdec join the table after the declaration (rule 67) *)
             val _ = (case stripPos' r of
                        Con ("sigdec/signature sigbind", [bs]) =>
                          let fun binds b = (case deref b of Con ("sigbind/sigid = sigexp <and sigbind>", [n, sg, oo]) => (Pretty.id n, sg) :: (case deref oo of Con ("<>", [r']) => binds r' | _ => []) | _ => [])
                          in List.app (fn (n, sg) => sigTable := (n, specsOfSigexp sg) :: !sigTable) (binds bs) end
                      | _ => ())
         in withPos (posOr (r, posOfTree t), con ("topdec/sigdec <topdec>", [r, none])) end
     | TopExp e =>
         let val et = termOf e
             val epos = posOr (et, posOfTree e)
             val d = withPos (epos, con ("dec/val tyvarseq valbind", [F.tyvarseq [], con ("valbind/pat = exp <and valbind>", [withPos (epos, F.varPat "it"), et, none])]))
         in withPos (epos, con ("topdec/strdec <topdec>", [withPos (epos, con ("strdec/dec", [d])), none])) end)

  (* ---- the parse of a file ---- *)
  val activeAll = G.allKinds

  (* the first token at which two trees of an ambiguous parse differ, as an error *)
  fun ambiguity (p : parse) : int * string =
    let val g = G.theGrammar ()
        val t0 = treeOf (p, 0) val t1 = treeOf (p, 1)
    in
      case (t0, t1) of
        (SOME a, SOME b) =>
          (case E.diff (g, a, b) of
             SOME (i, p1, p2, parent) => (offsetAt i, "syntax error: the program has " ^ E.showC (countOf p) ^ " parse trees after every filter; two of them differ at '" ^ Token.toString (tokAt (Int.min (i, #n p - 1))) ^ "': " ^ p1 ^ " against " ^ p2 ^ " under " ^ parent)
           | NONE => (0, "syntax error: ambiguous parse (the trees compare equal)"))
      | _ => (0, "syntax error: ambiguous parse")
    end

  (* the tokens, the fixity environments, the parse with every filter; the tree, or a syntax error *)
  fun parseTree (file : Source.file, fix0 : fixenv) : E.tree * toks * (int -> string -> (int * bool) option) * fixenv =
    let
      val toks = lex file
      val (fix, fixAfter) = fixities (toks, fix0)
      val () = (curToks := toks; curFile := SOME file; curFix := fix)
      val p = parseWith (toks, fix, activeAll)
      val c = countOf p
    in
      if c = 0 then
        let val k = E.furthest (#chart p)
            val tok = if k < #n p then Token.toString (tokAt k) else "<eof>"
        in raise Syntax (offsetAt k, "syntax error: unexpected '" ^ tok ^ "'") end
      else if c <> 1 then let val (pos, msg) = ambiguity p in raise Syntax (pos, msg) end
      else (case treeOf (p, 0) of SOME t => (lastTree := SOME t; (t, toks, fix, fixAfter)) | NONE => raise Syntax (0, "syntax error: no tree"))
    end

  (* parse a file: the topdecs as thunks (each may raise Rejected), each flagged when it continues the chain of the
     one before it (topdecsOf), and the fixity environment after the file *)
  fun parseFile (file : Source.file, fix0 : fixenv) : (bool * (unit -> term)) list * fixenv =
    let
      val (tree, toks, fix, fixAfter) = parseTree (file, fix0)
      val tds = topdecsOf tree
    in (List.map (fn (cont, td) => (cont, fn () => (curToks := toks; curFile := SOME file; curFix := fix; topdecTerm td))) tds, fixAfter) end

  (* ---- --parse-report: the counts under the grammar and after each declared filter; the known ambiguities ---- *)
  val cases : (string * string * string) list = [
    ("A1", "the empty declaration and dec1 <;> dec2 give infinitely many trees (also strdec, spec, topdec)", "sequence"),
    ("A2", "dec1 dec2 dec3 associates two ways", "sequence"),
    ("A3", "the same for strdec and spec sequences", "sequence"),
    ("A4", "dec1 dec2 at structure level: one dec or two strdecs", "level"),
    ("A5", "local dec in dec end as dec or as strdec", "level"),
    ("A6", "the scope of a sharing specification", "sharing"),
    ("A7", "strdec1 strdec2 as one topdec or two", "level"),
    ("A8", "dec1; dec2; at program level (restriction 3.4.topdec)", "level"),
    ("A9", "fun f x = case e of z => e2 | f y = e3 needs unbounded lookahead", "none: one tree for a general parser"),
    ("A10", "where type ... and type ... is LALR(2)", "none: one tree for a general parser"),
    ("A11", "a andalso if b then c else d orelse e", "precedence (a prefix form as the right operand)"),
    ("A12", "no infpat/apppat: x : t ++ y, layered beside infix", "precedence (Figure 22's order)"),
    ("A13", "fvalbind's infix clauses are only in a note", "the grammar (Figure 21's note as productions)"),
    ("A14", "fvalbind requires the same <: ty> in every clause", "the grammar (<: ty> per clause)"),
    ("A15", "derived forms mix atomic and non-atomic classes", "not a parsing matter"),
    ("A16", "layered pattern vid <: ty> as pat beside the pattern row", "none: the two never accept the same text"),
    ("A17", "op is vague for conbind/exbind", "the grammar (<op> optional, any fixity)"),
    ("A18", "exp ; is val it = exp at top level only", "the grammar (Figure 18's program row)")]

  fun exists f (t : E.tree) = f t orelse (case t of E.Node (_, _, _, ks) => List.exists (exists f) ks | E.Leaf _ => false)
  fun isNode names t = (case t of E.Node (p, _, _, _) => List.exists (fn x => x = G.nameOf p) names | _ => false)
  fun isPrefixNode prefix t = (case t of E.Node (p, _, _, _) => String.isPrefix prefix (G.nameOf p) | _ => false)
  fun nth (t, i) = List.nth (kidsOf t, i) handle Subscript => E.Leaf ~1
  fun last t = (case kidsOf t of [] => E.Leaf ~1 | ks => List.last ks)
  fun phraseKids t = List.filter (fn E.Node _ => true | _ => false) (kidsOf t)
  fun isSeqNode cls t = (case t of E.Node (p, _, _, _) => #cls (G.info p) = cls andalso isSeqName (G.nameOf p) | _ => false)
  fun endsWithMatch t =
    isNode ["exp/case exp of match", "exp/fn match", "exp/exp handle match"] t orelse isPrefixNode "match/" t
    orelse ((isNode ["exp/raise exp", "exp/if exp then exp else exp", "exp/while exp do exp", "exp/exp andalso exp", "exp/exp orelse exp"] t orelse isPrefixNode "mrule/" t) andalso endsWithMatch (last t))
  fun spineHasOperator t =
    isNode ["exp/exp andalso exp", "exp/exp orelse exp", "exp/exp : ty", "exp/exp handle match"] t
    orelse ((isNode ["exp/raise exp", "exp/if exp then exp else exp", "exp/while exp do exp", "exp/case exp of match", "exp/fn match"] t orelse isPrefixNode "match/" t orelse isPrefixNode "mrule/" t) andalso spineHasOperator (last t))
  fun onlyCore t = (case t of E.Node (p, _, _, ks) => not (isNode ["strdec/structure strbind", "strdec/local strdec in strdec end"] t) andalso List.all onlyCore ks | E.Leaf _ => true)
  fun isStrTopdec t = isNode ["topdec/strdec <topdec>"] t
  fun lastMember t = if isSeqNode "strdec" t then lastMember (List.last (phraseKids t)) else t
  fun firstMember t = if isSeqNode "strdec" t then firstMember (List.hd (phraseKids t)) else t
  val detectors : (string * (E.tree -> bool)) list = [
    ("A1", fn _ => true),
    ("A2", exists (fn t => isSeqNode "dec" t andalso List.exists (isSeqNode "dec") (phraseKids t))),
    ("A3", exists (fn t => isSeqNode "strdec" t orelse isSeqNode "spec" t)),
    ("A4", exists (fn t => isSeqNode "strdec" t andalso (case phraseKids t of [a, b] => isNode ["strdec/dec"] (lastMember a) andalso isNode ["strdec/dec"] (firstMember b) | _ => false))),
    ("A5", exists (fn t => isNode ["strdec/local strdec in strdec end"] t andalso List.all onlyCore (phraseKids t))),
    ("A6", exists (fn t => isNode [F.sharingProd, "spec/spec sharing longstrid = ... = longstridk"] t andalso isSeqNode "spec" (List.hd (phraseKids t)))),
    ("A7", exists (fn t => isStrTopdec t andalso (case phraseKids t of [_, next] => isStrTopdec next | _ => false))),
    ("A8", exists (fn t => isNode ["program/topdec ; <program>"] t andalso (case phraseKids t of [td, next] => isStrTopdec td andalso (case phraseKids next of td2 :: _ => isStrTopdec td2 | _ => false) | _ => false))),
    ("A9", exists (fn t => isNode ["fclauses/fclause | fclauses"] t andalso endsWithMatch (last (List.hd (phraseKids t))))),
    ("A10", exists (fn t => isPrefixNode "sigexp/sigexp where type" t andalso String.isSubstring "and type" (nameOf t))),
    ("A11", exists (fn t => isNode ["exp/exp andalso exp", "exp/exp orelse exp"] t andalso (case phraseKids t of [_, r] => isNode ["exp/raise exp", "exp/if exp then exp else exp", "exp/while exp do exp", "exp/case exp of match", "exp/fn match"] r andalso spineHasOperator (last r) | _ => false))),
    ("A12", exists (fn t => isNode ["pat/pat : ty"] t andalso isNode ["pat/pat vid pat"] (List.hd (phraseKids t)))),
    ("A13", exists (isNode ["fclause/atpat vid atpat <: ty> = exp", "fclause/( atpat vid atpat ) atpats <: ty> = exp"])),
    ("A14", exists (fn t => isNode ["fclauses/fclause | fclauses"] t andalso exists (fn c => isPrefixNode "fclause/" c andalso (case c of E.Node (p, _, _, ks) => List.exists (fn E.Leaf i => (case tokAt i of Token.COLON => true | _ => false) | _ => false) ks | _ => false)) t)),
    ("A15", exists (isNode ["exp/case exp of match"])),
    ("A16", exists (fn t => isNode ["pat/vid <: ty> as pat"] t orelse (isNode ["patrow/vid <: ty> <as pat> <, patrow>"] t andalso (case t of E.Node (_, _, _, ks) => List.exists (fn E.Leaf i => (case tokAt i of Token.AS => true | _ => false) | _ => false) ks | _ => false)))),
    ("A17", exists (fn t => (isPrefixNode "conbind/" t orelse isPrefixNode "exbind/" t) andalso (case t of E.Node (_, _, _, E.Leaf i :: _) => (case tokAt i of Token.OP => true | _ => false) | _ => false))),
    ("A18", exists (isNode ["program/exp ; <program>"]))]

  fun report (file : Source.file, fix0 : fixenv, print : string -> unit) : bool =
    let
      val toks = lex file
      val (fix, _) = fixities (toks, fix0)
      val () = (curToks := toks; curFile := SOME file; curFix := fix)
      val kinds = G.declaredKinds ()
      val () = print (#name file ^ ": " ^ Int.toString (Vector.length toks) ^ " tokens; " ^ G.summary () ^ "\n")
      fun stage (active, label) =
        let val p = parseWith (toks, fix, active) in (p, countOf p, label) end
      val raw = stage ([], "the grammar with 2.6's fixity classes")
      val (final, _) =
        List.foldl (fn (k, (prev as (_, cprev, _), active)) =>
                      let val active' = active @ [k]
                          val st as (_, c, _) = stage (active', "+ " ^ k)
                          val applied = c <> cprev
                      in print ("  " ^ (if List.null active then "" else "") ^ "+ " ^ k ^ ": " ^ E.showC c ^ (if applied then "  (applied)" else "") ^ "\n"); (st, active') end)
                   ((print ("  grammar: " ^ E.showC (#2 raw) ^ "\n"); raw), []) kinds
      val (p, c, _) = final
      val () = print ("  trees after every filter: " ^ E.showC c ^ "\n")
      val ok =
        if c = 0 then
          let val k = E.furthest (#chart p)
          in print ("  no parse: the chart stops at token " ^ Int.toString k ^ " (" ^ Errors.position (offsetAt k) ^ ")\n"); false end
        else if c <> 1 then
          let val (pos, msg) = ambiguity p in print ("  " ^ Errors.position pos ^ ": " ^ msg ^ "\n"); false end
        else true
      val () =
        case (if c >= 1 then treeOf (p, 0) else NONE) of
          NONE => ()
        | SOME t => List.app (fn (code, d) => if d t then
                                (case List.find (fn (c', _, _) => c' = code) cases of
                                   SOME (_, what, by) => print ("  " ^ code ^ " " ^ what ^ " -> " ^ by ^ "\n")
                                 | NONE => ())
                              else ()) detectors
    in ok end

  (* the cases of Appendix B the last parsed program exhibits (--parse-compare prints them; tests/spec/parse-compare.sh
     collects them into tests/spec/appendix-b-exhibits.txt, which --deviations reads for docs/generated/spec/appendix-b.md) *)
  fun exhibits () : string list =
    (case !lastTree of
       SOME t => List.mapPartial (fn (code, d) => if d t then SOME code else NONE) detectors
     | NONE => [])
end
