(* defines.sml -- the interpreter of the `where` bodies of the define sections:
   the total functional sublanguage of the roadmap (docs/plans/specification.md,
   D4; the architecture's "the book's operations, with a body in a total
   functional sublanguage or builtin").  A define's body is read into clauses
   `LHS = RHS [if COND | otherwise] [where X = e ...]` with the term parser of
   rsparse.sml; an operation the engine calls (Builtins.resolve) tries the
   clauses of its name in the text's order, the first whose forms match the
   arguments and whose condition holds gives the result, and the builtin of
   the same name, where one remains, is the base case for what the text does
   not write (the componentwise modification of the tuples of 4.3 and 5.1,
   the application of a finite map, the walk of tynames).  What the
   sublanguage has: the match of an argument against a form, with the
   metavariables' classes as the conditions on class (E + VE applies to an
   Env and a ValEnv, B + E to a Basis); tuples standing for the compound
   objects of the class the head declares ((SE, TE, VE) for an Env, (T, F,
   G, E) for a Basis); the projections, map and set operations and injections
   of the term parser; the comprehensions {x |-> e ; phi} over the domain of
   the map phi applies x to; the pointwise definitions `Dom (F X) = ... and
   (F X)(x) = ...` (Rec); the local `where` bindings.  A clause the parser
   cannot read (an ellipsis, prose, an undeclared word) is kept as text and
   does not run; the census (specmain.sml) says which, and --count's
   `builtins=` is the engine's table after the text took its share. *)
structure Defines =
struct
  open Term Rules
  structure B = Builtins
  structure P = RsParse

  type bind = (string * term) list

  datatype rhs = RTerm of term | RCompr of term * term list       (* a term; {k |-> v ; conjunct and ...} *)
  type clause = {args : term list, rhs : rhs, guard : term list option, locals : (string * rhs) list, cls : string, text : string,
                 metas : (string * int * bool) list}      (* the clause's metavariables: name, sort id, of a compound class (resolved once) *)
  (* an operation's definition: clauses, or the pointwise form of a map (the domain clause and the clauses of F(x)) *)
  datatype def = Clauses of clause list | Pointwise of {args : term list, dom : rhs, key : string, points : clause list, cls : string}
  val defs : (string * def) list ref = ref []      (* an operation may have several entries, tried in the text's order *)

  (* the operations whose clauses the engine runs from the text; every other define keeps its builtin or is not an
     operation the engine calls.  The pointwise definitions run for Rec alone: the one of f + g (4.2) is the finite
     maps' primitive, which the engine keeps as the base of + *)
  val runOps = ["+", "(+)", "of", "lookup", "Rec", "Inter", "cutdown", "tyapp", "tynames", "arity"]
  val pointwiseOps = ["Rec"]

  (* the census *)
  val readClauses = ref 0                       (* clauses the parser read *)
  val keptText : (string * string) list ref = ref []     (* (define head, clause) kept as text *)
  val runClauses : (string * string) list ref = ref []   (* (operation, clause) that run *)

  (* ---- the compound objects a tuple stands for: the class and the classes of its components (Figures 10, 11, 13, 14) ---- *)
  val shapes = [("Env", ["StrEnv", "TyEnv", "ValEnv"]), ("Context", ["TyNameSet", "TyVarSet", "Env"]), ("Basis", ["TyNameSet", "FunEnv", "SigEnv", "Env"]),
                ("State", ["Mem", "ExNameSet"]), ("Int", ["StrInt", "TyInt", "ValInt"]), ("IntBasis", ["SigEnv", "Int"])]
  (* the dynamic semantics reuses the static classes under a D (Figure 13: DEnv, DValEnv, ...), and Chapter 8 renames the
     bases: one name for the shape *)
  fun normClass (cls : string) : string =
    (case cls of
       "StaticBasis" => "Basis" | "DynamicBasis" => "Basis" | "DBasis" => "Basis" | "DEnv" => "Env" | "DStrEnv" => "StrEnv" | "DTyEnv" => "TyEnv"
     | "DValEnv" => "ValEnv" | "DFunEnv" => "FunEnv" | "DSigEnv" => "SigEnv" | c => c)
  fun shapeOf (cls : string) : (string * string list) option = List.find (fn (s, _) => s = normClass cls) shapes
  (* the component classes a tuple pattern of n parts stands for: a Basis without its T is the dynamic basis (F, G, E) *)
  fun partClasses (c : string, comps : string list, n : int) : string list option =
    if List.length comps = n then SOME comps
    else if c = "Basis" andalso n = 3 andalso List.length comps = 4 then SOME (List.tl comps)
    else NONE
  (* a tuple pattern fits a compound class when its bare metavariables are of the components' classes *)
  fun tupleFits (c : string, comps : string list, ps : term list) : bool =
    (case partClasses (c, comps, List.length ps) of
       SOME cs => ListPair.all (fn (p, cls) => case p of Con (n, []) => not (String.isPrefix "$" n) orelse normClass (P.classOf (String.extract (n, 1, NONE))) = cls | _ => true) (ps, cs)
     | NONE => false)
  fun components (c : string, vs : term list, n : int) : term list option =
    if List.length vs = n then SOME vs
    else if c = "Basis" andalso n = 3 andalso List.length vs = 4 then SOME (List.tl vs)
    else NONE
  fun coerce (cls : string, t : term) : term =
    case (shapeOf cls, t) of
      (SOME (c, comps), Con ("tuple", xs)) =>
        if List.length xs = List.length comps then Con (c, xs)
        else if c = "Basis" andalso List.length xs = 3 then Con (c, emptySet :: xs)
        else t
    | _ => t

  (* ---- matching an argument against a clause's form ---- *)
  fun lookupBind (b : bind, n : string) = (case List.find (fn (m, _) => m = n) b of SOME (_, t) => SOME t | NONE => NONE)
  exception NoMatch
  (* the metavariables of the clause being run, resolved at install: the matcher reads a sort id and the compound flag
     here instead of the loader's tables at every attempt *)
  val curMetas : (string * int * bool) list ref = ref []
  fun metaInfo (name : string) : int * bool =
    (case List.find (fn (m, _, _) => m = name) (!curMetas) of
       SOME (_, sid, comp) => (sid, comp)
     | NONE => (P.sortsOfMeta name, isSome (shapeOf (P.classOf name))))
  fun resolveMetas (ts : term list) : (string * int * bool) list =
    List.map (fn m => (m, P.sortsOfMeta m, isSome (shapeOf (P.classOf m))))
             (List.foldl (fn (t, acc) => List.foldl (fn (m, a) => if List.exists (fn x => x = m) a then a else m :: a) acc (metasOf t)) [] ts)
  fun match (b : bind, pat : term, v : term) : bind =
    case pat of
      Con (n, []) =>
        if String.isPrefix "$" n then
          let val name = String.extract (n, 1, NONE)
          in case lookupBind (b, name) of
               SOME t => if equal (t, v) then b else raise NoMatch
             | NONE =>
                 (* a metavariable of the class Basis stands for a basis of Modules; Chapter 8's pair of bases, which the
                    engine's sort accepts for the rule text, is written (B_STAT, B_DYN) in a body *)
                 let val (sid, compound) = metaInfo name
                 in
                 if (case deref v of Var _ => false | _ => true) andalso SpecUnify.sortsOk (sid, v) andalso
                    (not compound orelse (case deref v of Con ("tuple", _) => false | _ => true)) then
                   (* a vector determines k *)
                   let val b' = (name, v) :: b
                   in if isVector name then (case (deref v, lookupBind (b, "k")) of (Con ("tys", xs), NONE) => ("k", ofInt (List.length xs)) :: b' | _ => b') else b' end
                 else raise NoMatch
                 end
          end
        else (case deref v of Con (m, []) => if m = n then b else raise NoMatch | _ => raise NoMatch)
    | Con ("tuple", ps) =>
        (case deref v of
           Con ("tuple", vs) => if List.length ps = List.length vs then matchList (b, ps, vs) else raise NoMatch
         | Con (c, vs) => (case List.find (fn (s, _) => s = c) shapes of
                            SOME (_, comps) => if tupleFits (c, comps, ps) then (case components (c, vs, List.length ps) of SOME vs' => matchList (b, ps, vs') | NONE => raise NoMatch) else raise NoMatch
                          | NONE => raise NoMatch)
         | _ => raise NoMatch)
    | Con ("@map", [k, x]) =>      (* {a |-> v}: a map of one entry *)
        (case deref v of Map m => (case mapList m of [(k', x')] => match (match (b, k, k'), x, x') | _ => raise NoMatch) | _ => raise NoMatch)
    | Con ("@set", [x]) =>         (* {en}: a set of one element *)
        (case deref v of Con ("set", [e]) => match (b, x, e) | Map m => (case mapList m of [(e, _)] => match (b, x, e) | _ => raise NoMatch) | _ => raise NoMatch)
    | Map ME => (case deref v of Map ME => b | Con ("set", []) => b | _ => raise NoMatch)
    | Con (f, ps) =>
        if String.isPrefix "@" f then raise NoMatch
        else (case deref v of
                Con (g, vs) => if f = g andalso List.length ps = List.length vs then matchList (b, ps, vs) else raise NoMatch
              | _ => raise NoMatch)
    | Str s => (case deref v of Str s' => if s = s' then b else raise NoMatch | _ => raise NoMatch)
    | Int i => (case deref v of Int j => if i = j then b else raise NoMatch | _ => raise NoMatch)
    | _ => raise NoMatch
  and matchList (b, [], []) = b
    | matchList (b, p :: ps, v :: vs) = matchList (match (b, p, v), ps, vs)
    | matchList _ = raise NoMatch

  (* ---- evaluation of a body term under the bindings ---- *)
  fun evalT (b : bind, t : term) : term =
    case t of
      Con (n, []) =>
        if String.isPrefix "$" n then
          (case lookupBind (b, String.extract (n, 1, NONE)) of SOME v => v | NONE => raise B.Undefined ("unbound metavariable " ^ n ^ " in a define body"))
        else if String.isPrefix "@" n then B.call (String.extract (n, 1, NONE), [])
        else t
    | Con (f, xs) =>
        if String.isPrefix "@" f then B.call (String.extract (f, 1, NONE), List.map (fn x => evalT (b, x)) xs)
        else Con (f, List.map (fn x => evalT (b, x)) xs)
    | Map m => Map (mapMapv (fn (_, v) => evalT (b, v)) m)
    | _ => t
  fun unboundMetas (b : bind, t : term) = List.filter (fn m => not (isSome (lookupBind (b, m)))) (metasOf t)

  (* a condition: NONE when it does not hold; a lookup that is undefined inside it is false, not an error *)
  fun guard (b : bind, c : term) : bind option =
    (case c of
       Con ("@=", [l, r]) =>
         if List.null (unboundMetas (b, r)) then (if equal (evalT (b, l), evalT (b, r)) then SOME b else NONE)
         else (SOME (match (b, r, evalT (b, l))) handle NoMatch => NONE)
     | Con ("@<>", [l, r]) => if equal (evalT (b, l), evalT (b, r)) then NONE else SOME b
     | Con ("@in", [x, s]) => if setMember (evalT (b, x), evalT (b, s)) then SOME b else NONE
     | Con ("@notin", [x, s]) => if setMember (evalT (b, x), evalT (b, s)) then NONE else SOME b
     | Con ("@notinprod", [x, cls, s]) =>       (* v notin Class x S: v is a pair whose first component is of the class and whose second is in S *)
         (case deref (evalT (b, x)) of
            Con ("tuple", [p, q]) =>
              let val inClass = (case cls of Str "FcnClosure" => isClosure (deref p) | Con (n, []) => SpecUnify.sortsOk (SpecUnify.sortId [n], p) | _ => false)
              in if inClass andalso setMember (q, evalT (b, s)) then NONE else SOME b end
          | _ => SOME b)
     | Con ("@or", [l, r]) => (case guard (b, l) of SOME b' => SOME b' | NONE => guard (b, r))
     | _ => if equal (evalT (b, c), B.vBool true) then SOME b else NONE)
    handle B.Undefined _ => NONE
  fun guards (b : bind, []) = SOME b
    | guards (b, c :: cs) = (case guard (b, c) of SOME b' => guards (b', cs) | NONE => NONE)

  (* a comprehension {k |-> v ; conjuncts}: the generator is the first conjunct that applies a map to the key, and the
     key ranges over that map's domain *)
  fun compr (b : bind, template : term, conjs : term list) : term =
    let
      val (kpat, vpat) = (case template of Con ("@map", [k, v]) => (k, v) | _ => raise B.Undefined "comprehension: the template is not {x |-> e}")
      val key = (case kpat of Con (n, []) => String.extract (n, 1, NONE) | _ => raise B.Undefined "comprehension: the key is not a metavariable")
      val gen = List.find (fn c => case c of Con ("@=", [Con ("@lookup", [_, _, Con (n, [])]), _]) => n = "$" ^ key | _ => false) conjs
      val dom = (case gen of
                   SOME (Con ("@=", [Con ("@lookup", [_, m, _]), _])) => setElems (B.domOf (evalT (b, m)))
                 | _ => raise B.Undefined "comprehension: no generator")
      fun one k = (case guards ((key, k) :: b, conjs) of SOME b' => SOME (k, evalT (b', vpat)) | NONE => NONE)
    in mapOf (List.mapPartial one dom) end

  fun evalRhs (b : bind, r : rhs) : term = (case r of RTerm t => evalT (b, t) | RCompr (tm, cs) => compr (b, tm, cs))
  fun withLocals (b : bind, locals : (string * rhs) list) : bind =
    List.foldl (fn ((n, r), b) => (n, evalRhs (b, r)) :: b) b locals

  (* ---- running an operation from its clauses ---- *)
  val debug = ref false
  fun runClause (c : clause, args : term list) : term option =
    let val _ = curMetas := #metas c
        val b = matchList ([], #args c, args)
    in case (case #guard c of NONE => SOME b | SOME cs => guards (b, cs)) of
         NONE => (if !debug then TextIO.output (TextIO.stdErr, "defines: guard failed: " ^ #text c ^ "\n") else (); NONE)
       | SOME b' => SOME (coerce (#cls c, evalRhs (withLocals (b', #locals c), #rhs c)))
    end
    handle NoMatch => (if !debug then TextIO.output (TextIO.stdErr, "defines: no match: " ^ #text c ^ " against " ^ String.concatWith ", " (List.map (fn a => String.substring (toString a, 0, Int.min (60, String.size (toString a)))) args) ^ "\n") else (); NONE)
  fun apply (name : string, args : term list) : term option =
    let fun go [] = NONE
          | go ((n, d) :: rest) = if n <> name then go rest else (case applyDef (d, args) of SOME v => SOME v | NONE => go rest)
    in go (!defs) end
  and applyDef (d : def, args : term list) : term option =
    case d of
      Clauses cs =>
        let fun go [] = NONE
              | go (c :: rest) = (case runClause (c, args) of SOME v => SOME v | NONE => go rest)
        in go cs end
    | Pointwise {args = pats, dom, key, points, cls} =>
        (let val _ = curMetas := (case points of c :: _ => #metas c | [] => [])
             val b = matchList ([], pats, args)
             val keys = setElems (evalRhs (b, dom))
             fun at k =
               let fun go [] = raise B.Undefined ("no clause of the pointwise definition applies to " ^ toString k)
                     | go ((c : clause) :: rest) =
                         let val b' = (key, k) :: b
                             val _ = curMetas := #metas c
                         in case (case #guard c of NONE => SOME b' | SOME cs => guards (b', cs)) of
                              NONE => go rest
                            | SOME b'' => evalRhs (withLocals (b'', #locals c), #rhs c)
                         end
               in go points end
         in SOME (coerce (cls, mapOf (List.map (fn k => (k, at k)) keys))) end
         handle NoMatch => NONE)

  (* ---- reading the bodies ---- *)
  (* the tokens of a body line; the substitution tau'{tau^(k)/alpha^(k)} is lexed as one name with a slash (the union
     names v/p of rule text), so a slash between two metavariables is split here *)
  fun toks (s : string) : P.tok list =
    List.concat (List.map (fn (t, _) =>
      case t of
        P.Id n => (case String.fields (fn c => c = #"/") n of
                     [a, b] => if P.isMetavar a andalso P.isMetavar b then [P.Id a, P.Sym "/", P.Id b] else [t]
                   | _ => [t])
      | _ => [t]) (P.lexLine s))
  (* a token at depth 0 *)
  fun hasTop (ts : P.tok list, t : P.tok) : bool =
    let fun go ([], _) = false
          | go (x :: rest, d) =
              if x = t andalso d = 0 then true
              else go (rest, case x of P.Sym "(" => d + 1 | P.Sym "{" => d + 1 | P.Sym "[" => d + 1 | P.Sym ")" => d - 1 | P.Sym "}" => d - 1 | P.Sym "]" => d - 1 | _ => d)
    in go (ts, 0) end
  fun splitFirst (ts : P.tok list, t : P.tok) : (P.tok list * P.tok list) option =
    let fun go ([], _, _) = NONE
          | go (x :: rest, d, acc) =
              if x = t andalso d = 0 then SOME (List.rev acc, rest)
              else go (rest, (case x of P.Sym "(" => d + 1 | P.Sym "{" => d + 1 | P.Sym "[" => d + 1 | P.Sym ")" => d - 1 | P.Sym "}" => d - 1 | P.Sym "]" => d - 1 | _ => d), x :: acc)
    in go (ts, 0, []) end
  (* the groups ( ... ) of a token list at depth 0, when it consists of groups only *)
  fun groups (ts : P.tok list) : P.tok list list option =
    let fun go ([], 0, [], acc) = SOME (List.rev acc)
          | go ([], _, _, _) = NONE
          | go (P.Sym "(" :: rest, 0, [], acc) = go (rest, 1, [], acc)
          | go (P.Sym ")" :: rest, 1, cur, acc) = go (rest, 0, [], List.rev cur :: acc)
          | go (x :: rest, d, cur, acc) =
              if d = 0 then NONE
              else go (rest, (case x of P.Sym "(" => d + 1 | P.Sym ")" => d - 1 | _ => d), x :: cur, acc)
    in go (ts, 0, [], []) end
  fun keyClass (key : term) : string = (case key of Con (n, []) => if String.isPrefix "$" n then P.classOf (String.extract (n, 1, NONE)) else "" | Str _ => "VId" | _ => "")

  (* a term of the body: the term parser, then the forms it does not read: (A)(k), a map applied to a key, and a tuple of such *)
  fun parseTerm (ts : P.tok list) : term =
    (case ts of
       P.Id v :: (rest as P.Sym "(" :: _) =>
         (* tau^(k) (Lambda alpha^(k). tau'): a vector applied to a type function, which the rule text writes without
            parentheses and the term parser would read as a map applied to a key *)
         if P.isMetavar v andalso isVector v then (case groups rest of SOME [inner] => Con ("@tyapp", [meta v, parseTerm inner]) | _ => P.parseTermOf ts)
         else P.parseTermOf ts
     | _ => P.parseTermOf ts)
    handle P.Parse m =>
      (case groups ts of
         SOME [a, k] => let val key = parseTerm k in Con ("@lookup", [Str (keyClass key), parseTerm a, key]) end
       | SOME [inner] =>
           if hasTop (inner, P.Sym ",") then Con ("tuple", List.map parseTerm (P.splitTop (inner, P.Sym ",")))
           else parseTerm inner
       | _ => raise P.Parse m)
  fun parseCond (ts : P.tok list) : term =
    if hasTop (ts, P.Id "x") then
      (case (splitFirst (ts, P.Id "notin"), splitFirst (ts, P.Id "x")) of
         (SOME (l, _), SOME (ls, r)) =>
           (case splitFirst (ls, P.Id "notin") of
              SOME (_, [P.Id cls]) => Con ("@notinprod", [parseTerm l, Str cls, parseTerm r])     (* the class by its name *)
            | SOME (_, s) => Con ("@notinprod", [parseTerm l, parseTerm s, parseTerm r])
            | NONE => raise P.Parse "product")
       | _ => raise P.Parse "product")
    else let val p = P.mk ts val c = P.parseCond p in if P.atEnd p then c else raise P.Parse "trailing tokens in a condition" end
  fun parseConds (ts : P.tok list) : term list = List.map parseCond (P.splitTop (ts, P.Id "and"))
  fun parseRhs (ts : P.tok list) : rhs =
    (case ts of
       P.Sym "{" :: _ =>
         if List.last ts = P.Sym "}" andalso hasTop (List.take (List.tl ts, List.length ts - 2), P.Sym ";") then
           let val inner = List.take (List.tl ts, List.length ts - 2)
           in case splitFirst (inner, P.Sym ";") of
                SOME (tm, cs) => RCompr (parseTerm ([P.Sym "{"] @ tm @ [P.Sym "}"]), parseConds cs)
              | NONE => RTerm (parseTerm ts)
           end
         else RTerm (parseTerm ts)
     | _ => RTerm (parseTerm ts))

  (* one clause: LHS = RHS [if COND | otherwise], with its locals (the `where X = e` lines) *)
  fun parseClause (main : P.tok list, localLines : P.tok list list) : (term * rhs * term list option * (string * rhs) list) option =
    let
      val (eqn, guardT) =
        (case splitFirst (main, P.Id "if") of
           SOME (l, g) => (l, SOME (parseConds g))
         | NONE => (case splitFirst (main, P.Id "otherwise") of SOME (l, _) => (l, NONE) | NONE => (main, NONE)))
      val (lhsT, rhsT) = (case splitFirst (eqn, P.Sym "=") of SOME x => x | NONE => raise P.Parse "no =")
      val _ = if hasTop (eqn, P.Id "iff") then raise P.Parse "iff" else ()
      val lhs = parseTerm lhsT
      val rhs = parseRhs rhsT
      val locals = List.map (fn l => (case splitFirst (l, P.Sym "=") of
                                        SOME ([P.Id n], e) => if P.isMetavar n then (n, parseRhs e) else raise P.Parse "local"
                                      | _ => raise P.Parse "local")) localLines
    in SOME (lhs, rhs, guardT, locals) end
    handle P.Parse _ => NONE

  (* the head: its forms and their result classes *)
  (* the head: `form, form : class, class` (a class per form, positionally, or one class for all), or `form : class, form :
     class` (each form with its class) *)
  fun parseHead (head : string) : (term option list * string list) =
    let val pieces = P.splitTop (toks head, P.Sym ",")
        fun classText c = String.concatWith "" (List.map P.tokText c)
        fun form f = SOME (parseTerm f) handle P.Parse _ => NONE
        val withColon = List.map (fn pc => splitFirst (pc, P.Sym ":")) pieces
    in
      if List.all isSome withColon then (List.map (fn SOME (f, _) => form f | NONE => NONE) withColon, List.map (fn SOME (_, c) => classText c | NONE => "") withColon)
      else
        let fun go ([], fs, cs) = (List.rev fs, cs)
              | go (pc :: rest, fs, cs) =
                  (case splitFirst (pc, P.Sym ":") of
                     SOME (f, c) => (List.rev (form f :: fs), classText c :: List.map classText rest)
                   | NONE => go (rest, form pc :: fs, cs))
        in go (pieces, [], []) end
    end
  fun opOf (t : term) : (string * term list) option =
    (case t of Con (f, xs) => if String.isPrefix "@" f then SOME (String.extract (f, 1, NONE), xs) else NONE | _ => NONE)
  fun firstMeta (t : term) : string option = (case metasOf t of m :: _ => SOME m | [] => NONE)
  (* a form of the head fits a clause's LHS: the same operation, literals equal, a tuple against a metavariable of a
     compound class, metavariables of the same class *)
  fun fits (form : term, lhs : term) : bool =
    (case (opOf form, opOf lhs) of
       (SOME (f, fas), SOME (g, las)) =>
         f = g andalso List.length fas = List.length las andalso
         ListPair.all (fn (fa, la) =>
           case (fa, la) of
             (Str a, Str b) => a = b
           | (Con (m, []), Con ("tuple", xs)) => String.isPrefix "$" m andalso (case shapeOf (P.classOf (String.extract (m, 1, NONE))) of SOME (c, comps) => tupleFits (c, comps, xs) | NONE => false)
           | (Con (m, []), Con (n, [])) => String.isPrefix "$" m andalso String.isPrefix "$" n andalso normClass (P.classOf (String.extract (m, 1, NONE))) = normClass (P.classOf (String.extract (n, 1, NONE)))
           | (Con (m, []), _) => String.isPrefix "$" m
           | _ => false) (fas, las)
     | _ => false)
  fun classFor (forms : term option list, classes : string list, lhs : term) : string =
    let val ix = (case List.find (fn (i, SOME f) => fits (f, lhs) | _ => false) (ListPair.zip (List.tabulate (List.length forms, fn i => i), forms)) of SOME (i, _) => SOME i | NONE => NONE)
    in case (classes, ix) of
         ([c], _) => c
       | (cs, SOME i) => if i < List.length cs then List.nth (cs, i)
                         else (case (opOf lhs, List.nth (forms, i)) of
                                 (SOME ("+", _), SOME f) => (case firstMeta f of SOME m => P.classOf m | NONE => "")
                               | (SOME ("(+)", _), SOME f) => (case firstMeta f of SOME m => P.classOf m | NONE => "")
                               | _ => "")
       | (_, NONE) =>
           (* no class declared: a modification has the class of its left operand (4.3, 5.1); anything else is not coerced *)
           (case opOf lhs of
              SOME ("+", _) => (case firstMeta lhs of SOME m => P.classOf m | NONE => "")
            | SOME ("(+)", _) => (case firstMeta lhs of SOME m => P.classOf m | NONE => "")
            | _ => "")
    end

  (* the body lines of a define, grouped into clauses: a line starting with `where` or `and` opens one; a further line
     with a top-level `=` whose left side is an operation is a clause of the same define (the second case of `(f + g)(a)`),
     one whose left side is a bare metavariable is a local of the open clause *)
  fun clauseLines (body : string list) : (P.tok list * P.tok list list) list =
    let
      fun go ([], cur, acc) = List.rev (finish (cur, acc))
        | go (l :: ls, cur, acc) =
            let val ts = toks l
            in case ts of
                 [] => go (ls, cur, acc)
               | P.Id "where" :: rest => open' (ls, rest, cur, acc)
               | P.Id "and" :: rest => open' (ls, rest, cur, acc)
               | _ =>
                   (case (cur, splitFirst (ts, P.Sym "=")) of
                      (SOME (main, locals), SOME ([P.Id n], _)) => if P.isMetavar n then go (ls, SOME (main, locals @ [ts]), acc) else go (ls, SOME (ts, []), finish (cur, acc))
                    | (SOME _, SOME _) => go (ls, SOME (ts, []), finish (cur, acc))
                    | (SOME (main, locals), NONE) => go (ls, SOME (main @ ts, locals), acc)      (* a continued line *)
                    | (NONE, _) => go (ls, cur, acc))
            end
      (* a `where`/`and` line whose left side is a bare metavariable is a local of the open clause (Inter's VI, SI, TI) *)
      and open' (ls, rest, cur, acc) =
        (case (cur, splitFirst (rest, P.Sym "=")) of
           (SOME (main, locals), SOME ([P.Id n], _)) => if P.isMetavar n andalso not (hasTop (main, P.Sym "=") andalso false) then go (ls, SOME (main, locals @ [rest]), acc) else go (ls, SOME (rest, []), finish (cur, acc))
         | _ => go (ls, SOME (rest, []), finish (cur, acc)))
      and finish (NONE, acc) = acc
        | finish (SOME (main, locals), acc) =
            (* an inline `where` after the clause: its locals *)
            (case splitFirst (main, P.Id "where") of
               SOME (m, l) => (m, l :: locals) :: acc
             | NONE => (main, locals) :: acc)
    in go (body, NONE, []) end

  fun rhsTerms (r : rhs) : term list = (case r of RTerm t => [t] | RCompr (tm, cs) => tm :: cs)
  fun clauseTerms (lhs : term, rhs : rhs, g : term list option, locals : (string * rhs) list) : term list =
    lhs :: rhsTerms rhs @ (case g of SOME cs => cs | NONE => []) @ List.concat (List.map (fn (_, r) => rhsTerms r) locals)
  fun install () : unit =
    let
      val w0 = !P.warnings
      val _ = P.curRule := ""
      fun quiet f = let val r = f () in if !P.warnings = w0 then r else (P.warnings := w0; NONE) end
      fun define (d : P.defineDecl) =
        let
          val lines = (case String.fields (fn c => c = #"\n") (#text d) of _ :: body => body | [] => [])
          val (forms, classes) = (case quiet (fn () => SOME (parseHead (#head d))) of SOME x => x | NONE => ([], []))
          val clauses = clauseLines lines
          fun text (main, _) = String.concatWith " " (List.map P.tokText main)
          val parsed = List.map (fn cl as (main, locals) => (cl, quiet (fn () => parseClause (main, locals)))) clauses
        in
          List.app (fn (cl, parsedOpt) =>
            (readClauses := !readClauses + 1;
             case parsedOpt of
               NONE => keptText := (#head d, text cl) :: !keptText
             | SOME (lhs, rhs, g, locals) =>
                 (case lhs of
                    Con ("@Dom", [inner]) =>
                      (case opOf inner of
                         SOME (f, fargs) => if List.exists (fn o' => o' = f) pointwiseOps then addDom (f, fargs, rhs, classFor (forms, classes, inner), text cl) else keptText := (#head d, text cl) :: !keptText
                       | NONE => keptText := (#head d, text cl) :: !keptText)
                  | Con ("@lookup", [_, inner, Con (kn, [])]) =>
                      (case opOf inner of
                         SOME (f, fargs) => if List.exists (fn o' => o' = f) pointwiseOps andalso String.isPrefix "$" kn
                                            then addPoint (f, fargs, String.extract (kn, 1, NONE), {args = fargs, rhs = rhs, guard = g, locals = locals, cls = "", text = text cl, metas = resolveMetas (clauseTerms (lhs, rhs, g, locals))})
                                            else keptText := (#head d, text cl) :: !keptText     (* a pointwise definition kept as the primitive (f + g) *)
                       | NONE => addClause (lhs, rhs, g, locals, forms, classes, #head d, text cl))
                  | _ => addClause (lhs, rhs, g, locals, forms, classes, #head d, text cl)))) parsed
        end
      and addClause (lhs0, rhs, g, locals, forms, classes, head, txt) =
        (* Inter (F, G, E): the term parser reads a prefix operation's parenthesised arguments as several; when the head's
           forms of the operation take one argument, they are one tuple *)
        let val lhs = (case opOf lhs0 of
                         SOME (f, fargs) =>
                           let val arities = List.mapPartial (fn SOME fm => (case opOf fm of SOME (f', xs) => if f' = f then SOME (List.length xs) else NONE | NONE => NONE) | NONE => NONE) forms
                           in if List.length fargs > 1 andalso not (List.null arities) andalso List.all (fn n => n = 1) arities then Con ("@" ^ f, [Con ("tuple", fargs)]) else lhs0 end
                       | NONE => lhs0)
        in
        (case opOf lhs of
           SOME (f, fargs) =>
             if List.exists (fn o' => o' = f) runOps then
               let val c = {args = fargs, rhs = rhs, guard = g, locals = locals, cls = classFor (forms, classes, lhs), text = txt, metas = resolveMetas (clauseTerms (lhs, rhs, g, locals))}
               in defs := (case List.rev (!defs) of
                             (n, Clauses cs) :: rest => if n = f then List.rev ((f, Clauses (cs @ [c])) :: rest) else !defs @ [(f, Clauses [c])]
                           | _ => !defs @ [(f, Clauses [c])]);
                  runClauses := (f, txt) :: !runClauses
               end
             else keptText := (head, txt) :: !keptText
         | NONE => keptText := (head, txt) :: !keptText)
        end
      and addDom (f, fargs, dom, cls, txt) =
        (defs := !defs @ [(f, Pointwise {args = fargs, dom = dom, key = "", points = [], cls = cls})];
         runClauses := (f, txt) :: !runClauses)
      and addPoint (f, fargs, key, c) =
        (defs := (case List.rev (!defs) of
                    (n, Pointwise p) :: rest => if n = f then List.rev ((f, Pointwise {args = #args p, dom = #dom p, key = key, points = #points p @ [c], cls = #cls p}) :: rest)
                                                else !defs @ [(f, Pointwise {args = fargs, dom = RTerm (Map ME), key = key, points = [c], cls = ""})]
                  | _ => !defs @ [(f, Pointwise {args = fargs, dom = RTerm (Map ME), key = key, points = [c], cls = ""})]);
         runClauses := (f, #text c) :: !runClauses)
    in
      defs := []; readClauses := 0; keptText := []; runClauses := [];
      List.app define (!P.defines);
      keptText := List.rev (!keptText); runClauses := List.rev (!runClauses);
      B.textTable := List.foldl (fn ((n, _), acc) => if List.exists (fn (m, _) => m = n) acc then acc else acc @ [(n, fn args => apply (n, args))]) [] (!defs)
    end

  (* the census: the operations that run from the text, with their clauses *)
  fun summary () : string list =
    List.concat (List.map (fn (n, d) =>
      let val cs = (case d of Clauses cs => List.map #text cs | Pointwise p => ("Dom (pointwise)" :: List.map #text (#points p)))
      in (n ^ ": " ^ Int.toString (List.length cs) ^ " clause(s)") :: List.map (fn c => "    " ^ c) cs end) (!defs))
end
