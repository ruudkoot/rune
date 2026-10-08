(* spec-parse: count the parses of SML programs under the Definition's
   grammar (Grammar.productions) with the named filters applied cumulatively
   and one at a time left out.  Usage: spec-parse [-trees] file.sml ...
   One line per file (see README.md for the columns). *)
structure Main =
struct
  open Token

  val g = Earley.compile Grammar.productions
  val prods = #prods g
  fun nameOf p = #name (Vector.sub (prods, p))
  val nprods = Vector.length prods

  (* ---- Lexing: Rune's lexer, with a `;` appended when the file does not
     end in one (the batch reading of Chapter 8's program ::= topdec ;). ---- *)
  datatype lexed = Lexed of Source.file * Lexer.item vector | LexError of string
  fun lex (path : string) : lexed =
    let
      val file = Source.readFile path
      val toks = Lexer.tokenize file
      val items = List.filter (fn (t, _) => t <> EOF) (Vector.foldr (op ::) [] toks)
      val items = case List.rev items of
                    (SEMI, _) :: _ => items
                  | [] => [(SEMI, {file = path, start = 0, stop = 0})]
                  | (_, sp) :: _ => items @ [(SEMI, sp)]
    in Lexed (file, Vector.fromList items) end
    handle Error.CompileError (sp, msg) => LexError (Source.describe sp ^ ": " ^ msg)
         | IO.Io _ => LexError ("cannot read " ^ path)

  (* ---- The fixity environment at each token: the initial basis plus every
     directive earlier in the file, scoping ignored. ---- *)
  val initialFixity : (int * bool) StringMap.map =
    List.foldl (fn ((n, p, r), m) => StringMap.insert (m, n, (p, r))) StringMap.empty
      [("*", 7, false), ("/", 7, false), ("div", 7, false), ("mod", 7, false),
       ("+", 6, false), ("-", 6, false), ("^", 6, false),
       ("::", 5, true), ("@", 5, true),
       ("=", 4, false), ("<>", 4, false), (">", 4, false), (">=", 4, false), ("<", 4, false), ("<=", 4, false),
       (":=", 3, false), ("o", 3, false), ("before", 0, false)]

  fun fixities (toks : Lexer.item vector) : int -> string -> (int * bool) option =
    let
      val n = Vector.length toks
      fun tok i = if i < n then #1 (Vector.sub (toks, i)) else EOF
      val envs = Grow.new initialFixity
      val () = Grow.push (envs, initialFixity)
      val vers = Array.array (n + 1, 0)
      fun ids (j, acc) = case tok j of ID s => ids (j + 1, s :: acc) | _ => (j, List.rev acc)
      fun go (i, cur) =
        if i > n then () else
        (Array.update (vers, i, cur);
         case tok i of
           INFIX => directive (i, cur, false)
         | INFIXR => directive (i, cur, true)
         | NONFIX =>
             let val (_, names) = ids (i + 1, [])
                 val env = List.foldl (fn (s, m) => if StringMap.member (m, s) then StringMap.remove (m, s) else m)
                                      (Grow.sub (envs, cur)) names
             in Grow.push (envs, env); go (i + 1, Grow.length envs - 1) end
         | _ => go (i + 1, cur))
      and directive (i, cur, right) =
        let
          val (prec, j) = case tok (i + 1) of INT d => if d >= 0 andalso d <= 9 then (IntInf.toInt d, i + 2) else (0, i + 1) | _ => (0, i + 1)
          val (_, names) = ids (j, [])
          val env = List.foldl (fn (s, m) => StringMap.insert (m, s, (prec, right))) (Grow.sub (envs, cur)) names
        in Grow.push (envs, env); go (i + 1, Grow.length envs - 1) end
      val () = go (0, 0)
    in fn pos => fn name => StringMap.find (Grow.sub (envs, Array.sub (vers, Int.min (pos, n))), name) end

  (* ---- A stage: the chart and counts under a set of filters. ---- *)
  val stepV = Vector.map (fn p => Grammar.stepFor (#name p)) prods
  fun stepFor p =
    let val f = Vector.sub (stepV, p)
    in fn (i, acc, c) => f (i, acc, case c of Earley.NT (q, a) => Grammar.NT (nameOf q, a) | Earley.TT c => Grammar.TT c) end

  type stage = {count : int, chart : Earley.chart, cfg : Earley.config, counter : int * int -> Earley.vec, root : int option, vec : Earley.vec}

  fun stage (toks : Lexer.item vector, fix, filters : Grammar.filter list) : stage =
    let
      val n = Vector.length toks
      val fixityOn = List.exists #fixity filters
      val matches = Classes.matches (fixityOn, fix)
      val pruneV = Array.array (nprods, [] : (int * int) list)
      val () = List.app (fn f => List.app (fn (parent, i, kids) =>
                 let val p = #prodId g parent in
                   Array.update (pruneV, p, List.map (fn k => (i, #prodId g k)) kids @ Array.sub (pruneV, p))
                 end) (#prune f)) filters
      val emptyV = Array.array (nprods, [] : int list)
      val () = List.app (fn f => List.app (fn (parent, i) =>
                 let val p = #prodId g parent in Array.update (emptyV, p, i :: Array.sub (emptyV, p)) end) (#pruneEmpty f)) filters
      fun pruned (p, i, q, k, j) =
        List.exists (fn (i', q') => i' = i andalso q' = q) (Array.sub (pruneV, p))
        orelse (k = j andalso List.exists (fn i' => i' = i) (Array.sub (emptyV, p)))
      val disabledV = Array.array (nprods, false)
      val () = List.app (fn f => List.app (fn d => Array.update (disabledV, #prodId g d, true)) (#disable f)) filters
      val attrV = Array.array (nprods, [] : (int * (int * int -> bool)) list)
      val () = List.app (fn f => List.app (fn (parent, i, pred) =>
                 let val p = #prodId g parent in Array.update (attrV, p, (i, pred) :: Array.sub (attrV, p)) end) (#attr f)) filters
      fun allow (p, i, acc, a) = List.all (fn (i', pred) => i' <> i orelse pred (acc, a)) (Array.sub (attrV, p))
      val chart = Earley.parse (g, n, fn (cls, pos) => matches (cls, #1 (Vector.sub (toks, pos)), pos), pruned,
                                fn q => Array.sub (disabledV, q))
      val cfg : Earley.config = {step = stepFor, allow = allow, pruned = pruned,
                                 opClassAt = fn pos => Classes.opClass fix (#1 (Vector.sub (toks, pos)), pos)}
      val counter = Earley.counter (g, chart, cfg)
      val root = Earley.rootItem (g, chart)
      val vec = case root of NONE => [] | SOME i => counter (n, i)
    in {count = Earley.total vec, chart = chart, cfg = cfg, counter = counter, root = root, vec = vec} end

  (* The nth derivation (0 or 1) of a stage, as a tree over production names. *)
  datatype tree = Node of string * int * int * tree list | Leaf of int
  fun convert (Earley.Node (p, s, e, kids)) = Node (nameOf p, s, e, List.map convert kids)
    | convert (Earley.Leaf i) = Leaf i
  fun derivation (toks, st : stage, nth) : Earley.tree option =
    case #root st of
      NONE => NONE
    | SOME i =>
        let
          val n = Vector.length toks
          val deriv = Earley.derivation (g, #chart st, #cfg st, #counter st)
          fun pick ([], _) = NONE
            | pick ((a, c) :: rest, k) = if k < c orelse c = Earley.INF then SOME (a, k) else pick (rest, k - c)
        in
          case pick (#vec st, nth) of
            NONE => NONE
          | SOME (a, k) => (case deriv (n, i, a, k) of [t] => SOME t | ts => SOME (Earley.Node (0, 0, n, ts)))
        end

  (* ---- The detectors for A2 section 4.3's known ambiguities. ---- *)
  fun exists f t = f t orelse (case t of Node (_, _, _, kids) => List.exists (exists f) kids | Leaf _ => false)
  fun isNode names (Node (p, _, _, _)) = List.exists (fn x => x = p) names | isNode _ _ = false
  fun kids (Node (_, _, _, ks)) = ks | kids _ = []
  fun nth (t, i) = List.nth (kids t, i) handle Subscript => Leaf ~1
  fun last t = case kids t of [] => Leaf ~1 | ks => List.last ks
  val seqs = ["dec.seq", "dec.seqsemi", "strdec.seq", "strdec.seqsemi", "spec.seq", "spec.seqsemi"]
  val strseqs = ["strdec.seq", "strdec.seqsemi"]
  fun lastMember t = if isNode strseqs t then lastMember (last t) else t
  fun endsWithMatch t =
    isNode ["exp.case", "exp.fn", "exp.handle", "match.one", "match.bar"] t
    orelse (isNode ["exp.raise", "exp.if", "exp.while", "exp.andalso", "exp.orelse", "mrule"] t andalso endsWithMatch (last t))
  fun spineHasOperator t =
    isNode ["exp.andalso", "exp.orelse", "exp.typed", "exp.handle"] t
    orelse (isNode ["exp.raise", "exp.if", "exp.while", "exp.case", "exp.fn", "match.one", "match.bar", "mrule"] t
            andalso spineHasOperator (last t))
  fun onlyCore t =
    case t of
      Node (p, _, _, ks) => not (p = "strdec.structure" orelse p = "strdec.local") andalso List.all onlyCore ks
    | Leaf _ => true
  fun isStrTopdec t = isNode ["topdec.strdec", "topdec.strdec.seq"] t
  val detectors : (string * (tree -> bool)) list = [
    ("A2", exists (fn t => isNode ["dec.seq", "dec.seqsemi"] t andalso isNode ["dec.seq", "dec.seqsemi"] (nth (t, 0)))),
    ("A3", exists (isNode ["strdec.seq", "strdec.seqsemi", "spec.seq", "spec.seqsemi"])),
    ("A4", exists (fn t => isNode strseqs t andalso isNode ["strdec.dec"] (last t) andalso isNode ["strdec.dec"] (lastMember (nth (t, 0))))),
    ("A5", exists (fn t => isNode ["strdec.local"] t andalso onlyCore (nth (t, 1)) andalso onlyCore (nth (t, 3)))),
    ("A6", exists (fn t => isNode ["spec.sharing", "spec.sharingstr"] t andalso isNode ["spec.seq", "spec.seqsemi"] (nth (t, 0)))),
    ("A7", exists (fn t => isNode ["topdec.strdec.seq"] t andalso isStrTopdec (nth (t, 1)))),
    ("A8", exists (fn t => isNode ["program.topdec.more"] t andalso isStrTopdec (nth (t, 0)) andalso isStrTopdec (nth (nth (t, 2), 0)))),
    ("A9", exists (fn t => isNode ["fclauses.bar"] t andalso endsWithMatch (last (nth (t, 0))))),
    ("A10", exists (isNode ["sigexp.whereand"])),
    ("A11", exists (fn t => isNode ["exp.andalso", "exp.orelse"] t andalso isNode ["exp.raise", "exp.if", "exp.while", "exp.case", "exp.fn"] (nth (t, 2))
                            andalso spineHasOperator (last (nth (t, 2))))),
    ("A12", exists (fn t => isNode ["pat.typed"] t andalso isNode ["pat.infix"] (nth (t, 0)))),
    ("A13", exists (isNode ["fclause.infix", "fclause.infix.ty", "fclause.pinfix", "fclause.pinfix.ty"])),
    ("A14", exists (fn t => isNode ["fclauses.bar"] t andalso exists (isNode ["fclause.prefix.ty", "fclause.opprefix.ty", "fclause.infix.ty", "fclause.pinfix.ty"]) t)),
    ("A15", exists (isNode ["exp.case"])),
    ("A16", exists (isNode ["pat.layered", "pat.layered.ty", "patrow.var.as", "patrow.var.as.more", "patrow.var.ty.as", "patrow.var.ty.as.more"])),
    ("A17", exists (fn t => isNode ["conbind.plain", "conbind.of", "exnb.plain", "exnb.of", "exnb.eq"] t andalso isNode ["opvid.op"] (nth (t, 0)))),
    ("A18", exists (isNode ["program.exp", "program.exp.more"]))]

  (* ---- Output ---- *)
  fun showTree (file, toks) t =
    let
      fun tokText i = Token.toString (#1 (Vector.sub (toks, i)))
      fun go (indent, Node (p, s, e, ks)) = (print (indent ^ p ^ " [" ^ Int.toString s ^ "," ^ Int.toString e ^ ")\n"); List.app (fn k => go (indent ^ "  ", k)) ks)
        | go (indent, Leaf i) = print (indent ^ "'" ^ tokText i ^ "'\n")
    in go ("", t) end

  fun position (file : Source.file, toks, i) =
    let val (t, sp : Source.span) = Vector.sub (toks, Int.min (i, Vector.length toks - 1))
        val (l, c) = Source.lineCol (file, #start sp)
    in Int.toString l ^ ":" ^ Int.toString c ^ " `" ^ Token.toString t ^ "`" end

  val filters = Grammar.filters
  fun prefixes [] = [[]] | prefixes (x :: xs) = [] :: List.map (fn p => x :: p) (prefixes xs)

  fun backTree (Node (p, s, e, ks)) = Earley.Node (#prodId g p, s, e, List.map backTree ks)
    | backTree (Leaf i) = Earley.Leaf i

  (* -filters F-a,F-b: one stage under exactly those filters, with its
     count, the first difference and (with -trees) the derivations. *)
  fun runOnly (showTrees, names, path) =
    case lex path of
      LexError msg => print (path ^ " lexer-rejects " ^ msg ^ "\n")
    | Lexed (file, toks) =>
        let
          val fs = List.filter (fn f => List.exists (fn n => n = #name f) names) filters
          val st = stage (toks, fixities toks, fs)
          val () = print (path ^ " " ^ String.concatWith "," (List.map #name fs) ^ " " ^ Earley.showC (#count st) ^ "\n")
          val t0 = Option.map convert (derivation (toks, st, 0))
          val t1 = if #count st >= 2 then Option.map convert (derivation (toks, st, 1)) else NONE
        in
          case (t0, t1) of
            (SOME a, SOME b) =>
              (case Earley.diff (g, backTree a, backTree b) of
                 SOME (pos, p1, p2, parent) =>
                   print ("  differ at token " ^ Int.toString pos ^ " (" ^ position (file, toks, pos) ^ "): " ^ p1 ^ " vs " ^ p2 ^ " under " ^ parent ^ "\n")
               | NONE => ();
               if showTrees then (showTree (file, toks) a; print "----\n"; showTree (file, toks) b) else ())
          | (SOME a, NONE) => if showTrees then showTree (file, toks) a else ()
          | _ => ()
        end

  fun run (showTrees, path) =
    let
      val timer = Timer.startRealTimer ()
      val () = print path
    in
      case lex path of
        LexError msg => print (" lexer-rejects " ^ msg ^ "\n")
      | Lexed (file, toks) =>
          if Vector.exists (fn (t, _) => t = PRIM orelse t = OVERLOAD) toks then
            print (" n/a Rune-extension (_prim or _overload)\n")
          else
          let
            val n = Vector.length toks
            val fix = fixities toks
            val cumulative = List.map (fn fs => stage (toks, fix, fs)) (prefixes filters)
            val final = List.last cumulative
            val leaveOneOut = List.map (fn f => #count (stage (toks, fix, List.filter (fn f' => #name f' <> #name f) filters))) filters
            val () = print (" " ^ Int.toString n)
            val () = List.app (fn st => print (" " ^ Earley.showC (#count st))) cumulative
            val () = print " |"
            val () = List.app (fn c => print (" " ^ Earley.showC c)) leaveOneOut
            val () = print " |"
            val t0 = Option.map convert (derivation (toks, final, 0))
            val () = case t0 of
                       NONE => print " -"
                     | SOME t => List.app (fn (code, d) => if d t then print (" " ^ code) else ()) detectors
            val c = #count final
            val () = if c = Earley.INF then print " cycle"
                     else if c = 0 then
                       let val k = Earley.furthest (#chart (List.hd cumulative))
                       in print (" no-parse-at " ^ Int.toString k ^ "=" ^ position (file, toks, k)) end
                     else ()
            val secs = Time.toReal (Timer.checkRealTimer timer)
            val () = print (" | " ^ Real.fmt (StringCvt.FIX (SOME 2)) secs ^ "s\n")
            val () =
              if c >= 2 orelse (c = Earley.INF andalso false) then
                case (t0, Option.map convert (derivation (toks, final, 1))) of
                  (SOME a, SOME b) =>
                    (case Earley.diff (g, backTree a, backTree b) of
                       SOME (pos, p1, p2, parent) =>
                         print ("  differ at token " ^ Int.toString pos ^ " (" ^ position (file, toks, pos) ^ "): " ^ p1 ^ " vs " ^ p2 ^ " under " ^ parent ^ "\n")
                     | NONE => print "  derivations 0 and 1 are identical (bug)\n";
                     if showTrees then (showTree (file, toks) a; print "----\n"; showTree (file, toks) b) else ())
                | _ => ()
              else if showTrees then (case t0 of SOME t => showTree (file, toks) t | NONE => ())
              else ()
          in () end
    end

  fun main () =
    let
      val args = CommandLine.arguments ()
      val showTrees = List.exists (fn a => a = "-trees") args
      val () = Earley.trace := List.exists (fn a => a = "-trace") args
      fun only ("-filters" :: spec :: _) = SOME (String.tokens (fn c => c = #",") spec)
        | only (_ :: rest) = only rest
        | only [] = NONE
      fun files ("-filters" :: _ :: rest) = files rest
        | files ("-trees" :: rest) = files rest
        | files ("-trace" :: rest) = files rest
        | files (f :: rest) = f :: files rest
        | files [] = []
      val files = files args
    in
      case only args of
        SOME names => List.app (fn f => runOnly (showTrees, names, f)) files
      | NONE =>
    let
      val () = print ("# spec-parse: name tokens raw " ^ String.concatWith " " (List.map #name filters)
                      ^ " | leave-one-out: " ^ String.concatWith " " (List.map #name filters) ^ " | exhibits | seconds\n")
      val () = print ("# grammar: " ^ Int.toString nprods ^ " productions over " ^ Int.toString (Vector.length (#nts g)) ^ " nonterminals\n")
      val timer = Timer.startRealTimer ()
      val () = List.app (fn f => run (showTrees, f)) files
    in print ("# total " ^ Real.fmt (StringCvt.FIX (SOME 2)) (Time.toReal (Timer.checkRealTimer timer)) ^ "s for " ^ Int.toString (List.length files) ^ " files\n") end
    end
end

val () = Main.main ()
