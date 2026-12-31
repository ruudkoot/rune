(* The names of a program (the haskell98 roadmap's M12): each group of
   RhcGraph's, dependencies first, solved for its exports and scopes by
   HsModules at the least fixpoint (D29's A; the haskell2010 roadmap's D8),
   each of its modules renamed by HsRename, and then resolved by HsFixity,
   with the fixities of every entity of the program, which their modules
   declare, read after names and with no iteration. Instances are not
   names: every one a module declares is visible to the whole program, and
   `--dump-names` lists them.

   `rhc --dump-names FILE...` prints what this finds, sorted, a line each:

     EXPORT    module, entity              what a module exports
     FIX       entity, associativity, precedence
     INSTANCE  module, class, type, written or derived
     ERROR     module:line:column, message

   where an entity is its space (`v` a value, `t` a type or class), the
   identity of its module and its name, and a built-in type has no module:
   `t ()`. The library's own errors, which a compile does not show (the 8
   names that do not resolve as printed, until M17's overlay), are among
   the ERROR lines. *)
structure RhcNames =
struct
  (* many lines, so into the block of stdOut: print would write each *)
  fun print s = TextIO.output (TextIO.stdOut, s)

  structure A = HsAst
  structure M = StringMap
  structure Mo = HsModules
  structure G = RhcGraph

  type result = {modules : (G.node * A.module) list, exports : Mo.entity list M.map, diags : G.diag list,
                 types : HsInfer.env option, evidence : HsEvidence.table,
                 derived : (string * string * A.decl list) list}

  fun spaceText Mo.Value = "v"
    | spaceText Mo.Type = "t"

  fun entityText ({space, home, name} : Mo.entity) = spaceText space ^ home ^ " " ^ name

  (* What the groups of a graph leave for the groups after them: the
     tables of every module's entities and fixities, whether a file is the
     library's, and what names and the checker have found so far. *)
  type state = {defs : Mo.def M.map, fixities : (A.fixity * int) M.map,
                library : bool M.map, exports : Mo.entity list M.map, scopes : Mo.scope M.map, diags : G.diag list,
                modules : (G.node * A.module) list, derived : (string * string * A.decl list) list,
                evidence : HsEvidence.table, types : HsInfer.env}

  (* the entities of rhc's modules of primitives `leaves` *)
  fun leafEntities leaves =
    List.concat
      (List.map (fn (l, names) => List.map (fn n => {space = Mo.Value, home = RhcLibrary.identity l, name = n}) names)
         leaves)

  (* rhc's modules of primitives that a module of `nodes` imports *)
  fun leavesOf (nodes : G.node list) =
    List.filter (fn (l, _) => List.exists (fn (n : G.node) => List.exists (fn (_, t) => t = RhcLibrary.identity l) (#imports n))
                                nodes)
      (RhcLibrary.leaves ())

  (* `extend (s, nodes)` is `s` with the entities and fixities of `nodes`,
     which follow its groups *)
  fun extend (s : state, nodes : G.node list) : state =
    let
      val defs = List.concat (List.map (fn (n : G.node) => Mo.defs (#id n, #language n, #ast n)) nodes)
      val defTable = List.foldl (fn (d : Mo.def, t) => M.insert (t, Mo.key (#entity d), d)) (#defs s) defs
      (* a fixity of a name the module defines as a type alone, a type
         operator's (TypeOperators), is the type's: an entity's key *)
      fun owner k =
        if M.member (defTable, k) orelse not (String.isPrefix "v" k) then k
        else let val t = "t" ^ String.extract (k, 1, NONE) in if M.member (defTable, t) then t else k end
    in
      {defs = defTable,
       fixities = List.foldl (fn ((k, f), t) => M.insert (t, owner k, f)) (#fixities s)
                    (List.concat (List.map (fn (n : G.node) => HsRename.topFixities (#id n, #ast n)) nodes)),
       library = List.foldl (fn (n : G.node, t) => M.insert (t, #file n, #library n)) (#library s) nodes,
       exports = #exports s, scopes = #scopes s, diags = #diags s, modules = #modules s, derived = #derived s,
       evidence = #evidence s, types = #types s}
    end

  (* `install (s, ifaces)` is `s` with modules present by their interfaces
     (HsModIface, M21) and not their source: their exports, definitions and
     fixities, and their parts of the checker's environment, so that a unit
     is named and checked against them *)
  fun install (s : state, ifaces : HsModIface.t list) : state =
    List.foldl
      (fn ({id, exports, defs, fixities, checked} : HsModIface.t, s : state) =>
         {defs = List.foldl (fn (d : Mo.def, t) => M.insert (t, Mo.key (#entity d), d)) (#defs s) defs,
          fixities = List.foldl (fn ((k, f), t) => M.insert (t, k, f)) (#fixities s) fixities,
          library = #library s, exports = M.insert (#exports s, id, exports), scopes = #scopes s, diags = #diags s,
          modules = #modules s, derived = #derived s, evidence = #evidence s, types = HsInfer.extend (#types s, checked)})
      s ifaces

  (* the state before any group: rhc's modules of primitives `leaves`,
     which no file holds, and nothing found *)
  fun initial leaves : state =
    let
      val leafDefs = List.map (fn e => {entity = e, sort = Mo.Var, parent = NONE, arity = 0, span = HsSource.noSpan})
                       (leafEntities leaves)
    in
      {defs = List.foldl (fn (d : Mo.def, t) => M.insert (t, Mo.key (#entity d), d)) M.empty leafDefs,
       fixities = M.empty, library = M.empty,
       exports = List.foldl (fn ((l, names), m) =>
                               M.insert (m, RhcLibrary.identity l,
                                         List.map (fn n => {space = Mo.Value, home = RhcLibrary.identity l, name = n}) names))
                   M.empty leaves,
       scopes = M.empty, diags = [], modules = [], derived = [], evidence = HsEvidence.empty (),
       types = HsInfer.initial {primitives = List.map Mo.key (leafEntities leaves)}}
    end

  (* The first number a program's fresh type variables and kinds take, past
     any the library's checking takes, so that they are numbered alike
     whether the library was checked now or taken from bin/rhc's
     snapshot (RhcDriver), or its groups by interface (RhcIface) *)
  val unitCounters = 100000000

  (* The first number a group of the program's fresh variables take: past
     unitCounters, a range of its own, a million wide, by the hash of its
     modules' identities, so that no two dictionaries of a program have
     one name but where two groups' hashes meet (one in 2^28), and so that
     a group is numbered alike whatever the session checked before it: a
     unit taken from the store, numbered in another session after other
     units, and one checked now, as a build without the store checks it.
     Going on from where the group before it ended, as the program's
     groups did, made a unit made after one taken other Core than a build
     without the store makes (build-cache-issues.md, issue 30) *)
  fun programSlot (members : G.node list) : int =
    let
      (* a hash of the identities, sized so unitCounters + 50000 * n stays
         within 31-bit and 32-bit signed int (`B41`) *)
      val p = IntInf.fromInt 19471
      val k31 = IntInf.fromInt 31
      val n =
        IntInf.toInt
          (CharVector.foldl
             (fn (c, h) => IntInf.mod (IntInf.+ (IntInf.* (h, k31), IntInf.fromInt (Char.ord c)), p))
             (IntInf.fromInt 0)
             (String.concatWith "+" (List.map #id members)))
    in
      unitCounters + 50000 * n
    end

  (* The first number a unit of the library's fresh variables take: a range
     of its own, a million wide, by the place of its first module among the
     library's files, so that each of its units is numbered alike whether
     the snapshot's compile checks them all or a whole program the ones it
     reaches; and the names of dictionaries apart *)
  val libraryOrder : string list option ref = ref NONE
  fun librarySlot (members : G.node list) =
    let
      val order =
        case !libraryOrder of
          SOME o_ => o_
        | NONE => let val o_ = List.map #1 (G.libraryFiles ()) in libraryOrder := SOME o_; o_ end
      fun index (name, i, []) = i
        | index (name, i, x :: xs) = if x = name then i else index (name, i + 1, xs)
      val least = List.foldl (fn (n : G.node, m) => Int.min (index (#name n, 0, order), m)) (length order) members
    in
      1000000 * (1 + least)
    end

  (* `ofCycle (members, f)`: whether the group `members` has the feature
     `f` of a cycle's own (the haskell2010 roadmap's D8, D10: its one
     default, --cycle-default=scc), and the error where its modules differ
     on it, said at the first module's header (E13's combination C2) *)
  fun ofCycle (members : G.node list, f : HsLanguage.feature) : bool * (HsSource.span * string) list =
    let
      val ons = List.map (fn (n : G.node) => HsLanguage.has (#language n, f)) members
      val on = List.all (fn b => b) ons
    in
      if on orelse List.all not ons then (on, [])
      else
        (false,
         [(G.headerSpan (#ast (hd members)),
           "the modules of a cycle, " ^ String.concatWith ", " (List.map #name members) ^ ", differ on " ^
           HsLanguage.featureName f ^ ", which is the cycle's setting: a combination rhc cannot support (12.3)")])
    end

  (* `groups (s, gs, check)`: each group of `gs` solved for its exports
     and scopes, its modules renamed and resolved, and with `check`, each
     group checked too, its types, classes and instances (HsInfer, M13),
     each binding under its module's language, a cycle's default by its
     modules' agreement (ofCycle) *)
  fun groups (s : state, gs : G.node list list, check : bool) : state =
    let
      val defTable = #defs s
      fun defOf k = M.find (defTable, k)
      val fixTable = #fixities s
      fun isLibrary (span : HsSource.span) = getOpt (M.find (#library s, #file span), false)
      val exports = ref (#exports s)
      val scopes = ref (#scopes s)
      fun exportsOf id = getOpt (M.find (!exports, id), [])
      val diags = ref (#diags s)
      fun add errs = diags := !diags @ List.map (fn (sp, msg) => {span = sp, msg = msg, library = isLibrary sp}) errs
      val out = ref (#modules s)
      val derivedOut = ref (#derived s)
      val evidence = #evidence s
      val types = ref (#types s)
      (* the entity the Prelude exports under a name; Ix's Ix too, and
         Data.String's IsString and fromString (M22c); and PreludeRuntime's
         primitives of a data type's tags, by which an enumeration's
         instances are derived (D42), read as entities no program can
         shadow *)
      fun prelude (space, name) =
        let
          val sp = if space = "t" then Mo.Type else Mo.Value
          fun exported from = List.find (fn (e : Mo.entity) => #space e = sp andalso #name e = name) (exportsOf from)
        in
          if space = "v" andalso (name = "con_tag" orelse name = "tag_con") then
            let val found = Option.map Mo.key (exported (RhcLibrary.identity "PreludeRuntime"))
            in Option.app (HsUsage.read o HsUsage.Entity) found; found end
          else
            let
              val from =
                if List.exists (fn n => n = name) ["Ix", "range", "index", "inRange", "rangeSize"]
                then RhcLibrary.identity (RhcLibrary.roleModule "Ix")
                else if name = "IsString" orelse name = "fromString"   (* OverloadedStrings' (M22c) *)
                then RhcLibrary.identity "Data.String"
                else RhcLibrary.identity (RhcLibrary.roleModule "Prelude")
            in
              HsUsage.read (HsUsage.Standard {space = space, name = name});
              Option.map Mo.key (exported from)
            end
        end
      (* the fields of each constructor declared with fields, by its key
         (RecordWildCards' `C {..}`): of the modules named before, by their
         trees, and of those present by their interfaces, by the checker's
         part of them *)
      val recordFields : string list M.map ref =
        ref (List.foldl (fn ((n : G.node, m), t) =>
                           List.foldl (fn ((k, fs), t) => M.insert (t, k, fs)) t (Mo.recordFields (#id n, #language n, m)))
               M.empty (#modules s))
      val partsRead : unit M.map ref = ref M.empty
      fun fieldsOf k =
        case M.find (!recordFields, k) of
          SOME fs => SOME fs
        | NONE =>
            let
              val home = case CharVector.findi (fn (_, c) => c = #"\t") k of SOME (i, _) => String.substring (k, 1, i - 1) | NONE => ""
              fun after key = case CharVector.findi (fn (_, c) => c = #"\t") key of SOME (i, _) => String.extract (key, i + 1, NONE) | NONE => key
            in
              if home = "" orelse M.member (!partsRead, home) then NONE
              else
                (partsRead := M.insert (!partsRead, home, ());
                 List.app (fn (ck, {fields, ...}) =>
                             if List.exists (fn f => f <> "") fields then recordFields := M.insert (!recordFields, ck, List.map after fields)
                             else ())
                   (#cons (HsInfer.part (!types, home)));
                 M.find (!recordFields, k))
            end
      fun group members =
        let
          val units = List.map (fn (n : G.node) => {id = #id n, name = #name n, language = #language n, ast = #ast n,
                                                     imports = #imports n}) members
          val () = List.app (fn (n : G.node) =>
                               List.app (fn (k, fs) => recordFields := M.insert (!recordFields, k, fs))
                                 (Mo.recordFields (#id n, #language n, #ast n)))
                     members
          val (scc, cerrs) = ofCycle (members, HsLanguage.CycleDefaultScc)
          val () = add cerrs
          val solved = Mo.solve {group = units, exportsOf = exportsOf, defOf = defOf}
          val () = exports := M.foldli (fn (id, es, m) => M.insert (m, id, es)) (!exports) (#exports solved)
          val () = scopes := M.foldli (fn (id, sc, m) => M.insert (m, id, sc)) (!scopes) (#scopes solved)
          val () = add (#errors solved)
          (* what the Prelude exports, where the module's language leaves
             out its implicit import, which it imports with no name
             (RhcGraph; NoImplicitPrelude): the renamer hints at
             ImplicitPrelude of a name not in scope of these (D11) *)
          fun withheld (n : G.node) =
            let
              val A.Module (_, {imports = written, ...}) = #ast n
              fun prelude (A.Import (_, {module = A.Name (_, {name, ...}), ...})) = name = "Prelude"
            in
              if HsLanguage.has (#language n, HsLanguage.ImplicitPrelude) orelse List.exists prelude written then []
              else case List.find (prelude o #1) (#imports n) of SOME (_, id) => exportsOf id | NONE => []
            end
          fun one (n : G.node) =
            let
              val scope = getOpt (M.find (#scopes solved, #id n), M.empty)
              val r = HsRename.rename {id = #id n, scope = scope, defOf = defOf, language = #language n, fieldsOf = fieldsOf,
                                       withheld = withheld n}
                        (#ast n)
              val () = add (#errors r)
              (* a type operator's too, its own or a constructor's of its
                 name, which shares it (TypeOperators) *)
              fun fixityOf ({qual, name} : A.qname) =
                if qual = "" then
                  if name = ":" then SOME (A.Infixr, 5) else M.find (#localFixities r, name)
                else
                  case M.find (fixTable, Mo.key {space = Mo.Value, home = qual, name = name}) of
                    SOME f => SOME f
                  | NONE => M.find (fixTable, Mo.key {space = Mo.Type, home = qual, name = name})
              val (m, errs) = HsFixity.resolve {fixityOf = fixityOf} (#module r)
            in
              add errs;
              out := (n, m) :: !out
            end
          val () = List.app one members
          (* a program whose names or fixity fail is not checked further *)
          val failed = List.exists (fn d => not (#library d)) (!diags)
        in
          case (check, failed) of
            (false, _) => ()
          | (_, true) => ()
          | (true, false) =>
              let
                val () = if List.all #library members then HsInfer.numberFrom (librarySlot members)
                         else HsInfer.numberFrom (programSlot members)
                val resolved = List.filter (fn (n, _) => List.exists (fn (m : G.node) => #id m = #id n) members) (!out)
                (* 5.4: an instance in scope where imports reach it *)
                val () = HsInfer.setReaches RhcGraph.reaches
                (* 8.4.2: a newtype's constructor in scope where a foreign
                   declaration passes it, by the renamer's scopes *)
                val () = HsInfer.setInScope (fn (m, k) =>
                                               case M.find (!scopes, m) of
                                                 SOME sc => M.foldli (fn (_, es, found) => found orelse List.exists (fn e => Mo.key e = k) es)
                                                              false sc
                                               | NONE => true)
                val {env, errors, derived} =
                  HsInfer.check {env = !types, cycleDefault = if scc then HsInfer.PerGroup else HsInfer.PerModule,
                                 prelude = prelude, evidence = evidence, fixity = fn k => M.find (fixTable, k),
                                 (* 4.3.4's standard classes: the program's library's (D20) *)
                                 standard = fn cls => String.isPrefix ("t" ^ RhcLibrary.name () ^ ":") cls,
                                 unit = List.map (fn (n : G.node, m) => {id = #id n, ast = m, library = #library n,
                                                                         language = #language n})
                                          resolved}
              in
                types := env;
                derivedOut := !derivedOut @ derived;
                add errors
              end
        end
    in
      List.app group gs;
      {defs = defTable, fixities = fixTable, library = #library s, exports = !exports,
       scopes = !scopes, diags = !diags, modules = !out, derived = !derivedOut, evidence = evidence, types = !types}
    end

  (* the result of a state, for a check (`checked`) or not *)
  fun result (s : state, checked : bool) : result =
    {modules = List.rev (#modules s), exports = #exports s, diags = #diags s,
     types = if checked then SOME (#types s) else NONE, evidence = #evidence s, derived = #derived s}

  (* `run (g, check)`: with `check`, each group is checked too, its types,
     classes and instances (HsInfer, M13), under its modules' languages *)
  fun run (g : G.graph, check : bool) : result =
    let val nodes = List.concat (#groups g)
    in result (groups (extend (initial (leavesOf nodes), nodes), #groups g, check), check) end

  (* ---- --dump-names ---- *)

  fun fixText (f, p : IntInf.int) =
    (case f of A.Infix => "infix" | A.Infixl => "infixl" | A.Infixr => "infixr") ^ "\t" ^ IntInf.toString p

  (* the type constructor at the head of an instance's type *)
  fun headOf (A.T (_, x)) =
    case x of
      A.TCon (A.Name (_, q)) => SOME q
    | A.TApp (f, _) => headOf f
    | A.TParen t => headOf t
    | A.TSig (t, _) => headOf t
    | A.TList _ => SOME {qual = "", name = "[]"}
    | A.TTuple ts => SOME {qual = "", name = "(" ^ CharVector.tabulate (length ts - 1, fn _ => #",") ^ ")"}
    | A.TFun _ => SOME {qual = "", name = "(->)"}
    | A.TVar _ => NONE
    | A.TForall _ => NONE
    | A.TSeq _ => NONE

  fun typeText ({qual, name} : A.qname) = "t" ^ qual ^ " " ^ name

  fun instances (n : G.node, A.Module (_, {decls, ...})) =
    let
      fun line (cls : A.qname, ty, how) = "INSTANCE\t" ^ #id n ^ "\t" ^ typeText cls ^ "\t" ^ ty ^ "\t" ^ how
      fun heads ts = List.map (fn t => case headOf t of SOME q => typeText q | NONE => "?") ts
      (* a derived instance's types: those its class is given before the
         data type's (MultiParamTypeClasses), then the data type's *)
      fun clauses (tq, ds) =
        List.concat (List.map (fn A.Deriv (_, _, _, cs) =>
                                 List.map (fn (A.Name (_, c), us) => line (c, String.concatWith " " (heads us @ [typeText tq]), "derived"))
                                   cs)
                       ds)
      fun one (A.D (_, x)) =
        case x of
          A.DInstance (_, _, A.Name (_, cls), ts, _) => [line (cls, String.concatWith " " (heads ts), "written")]
        | A.DData (_, A.Name (_, tq), _, _, ds) => clauses (tq, ds)
        | A.DNewtype (_, A.Name (_, tq), _, _, ds) => clauses (tq, ds)
        | A.DDeriving (_, _, A.Name (_, cls), us, t) => [line (cls, String.concatWith " " (heads (us @ [t])), "derived")]
        | _ => []
    in
      List.concat (List.map one decls)
    end

  (* strings in order, by merging *)
  fun sort xs = ListSort.sort String.compare xs

  fun where_ (span : HsSource.span) =
    case G.textOf (#file span) of
      SOME t =>
        let val {line, column} = HsSource.position (t, #start span)
        in Int.toString line ^ ":" ^ Int.toString column end
    | NONE => "0:0"

  fun dump (g : G.graph, r : result) =
    let
      val nodes = List.concat (#groups g)
      val idOfFile = List.foldl (fn (n : G.node, s) => M.insert (s, #file n, #id n)) M.empty nodes
      val exportLines =
        List.concat (List.map (fn (id, es) => List.map (fn e => "EXPORT\t" ^ id ^ "\t" ^ entityText e) es)
                       (M.toList (#exports r)))
      val fixLines =
        List.concat
          (List.map (fn (n : G.node) =>
                       let
                         val A.Module (_, {decls, ...}) = #ast n
                         fun prec p = case p of SOME (A.Lit (_, A.LInt (v, _))) => v | _ => IntInf.fromInt 9
                         fun ops (f, p, qs) =
                           List.map (fn A.VarOp (A.Name (_, {name, ...})) => "FIX\tv" ^ #id n ^ " " ^ name ^ "\t" ^ fixText (f, prec p)
                                      | A.ConOp (A.Name (_, {name, ...})) => "FIX\tv" ^ #id n ^ " " ^ name ^ "\t" ^ fixText (f, prec p))
                             qs
                         fun one (A.D (_, x)) =
                           case x of
                             A.DFixity (f, p, qs) => ops (f, p, qs)
                           | A.DClass (_, _, _, SOME body) =>
                               List.concat (List.map (fn A.D (_, A.DFixity (f, p, qs)) => ops (f, p, qs) | _ => []) body)
                           | _ => []
                       in
                         List.concat (List.map one decls)
                       end)
             nodes)
      val instanceLines = List.concat (List.map instances (#modules r))
      val errorLines =
        List.map (fn {span, msg, ...} : G.diag =>
                    "ERROR\t" ^ getOpt (M.find (idOfFile, #file span), #file span) ^ ":" ^ where_ span ^ "\t" ^ msg)
          (#diags g @ #diags r)
      val sorted = sort (exportLines @ fixLines @ instanceLines @ errorLines)
    in
      List.app (fn l => print (l ^ "\n")) sorted
    end

  (* ---- --dump-types ---- *)

  (* the type of each top-level value of the program's modules, a line each, sorted *)
  fun dumpTypes (g : G.graph, r : result) =
    case #types r of
      NONE => ()
    | SOME env =>
        let
          val lines =
            List.concat
              (List.map (fn (n : G.node, _) =>
                           if #library n then []
                           else
                             List.mapPartial
                               (fn {entity, sort, ...} : Mo.def =>
                                  case (sort, HsInfer.valueScheme (env, Mo.key entity)) of
                                    (Mo.Var, SOME s) => SOME ("TYPE\t" ^ #id n ^ "\t" ^ #name entity ^ "\t" ^ HsTypes.showScheme s)
                                  | _ => NONE)
                               (Mo.defs (#id n, #language n, #ast n)))
                 (#modules r))
          val idOfFile = List.foldl (fn (n : G.node, s) => M.insert (s, #file n, #id n)) M.empty (List.concat (#groups g))
          val programIds = List.mapPartial (fn (n : G.node, _) => if #library n then NONE else SOME (#id n)) (#modules r)
          val insts =
            List.mapPartial
              (fn {cls = c, head = args, home, ctx, vars, derived, ...} : HsClasses.instance =>
                 if not (List.exists (fn m => m = home) programIds) then NONE
                 else
                   let
                     val names = List.tabulate (vars, fn k => HsTypes.TCon (str (Char.chr (97 + k))))
                     fun named t = HsTypes.substGen (names, t)
                     val shown = List.map (HsTypes.showPred o HsTypes.mapPred named) ctx
                     val head = HsTypes.showPred {cls = c, tys = List.map named args}
                   in
                     SOME ("INSTANCE\t" ^ home ^ "\t" ^
                           (case shown of [] => "" | [c] => c ^ " => " | cs => "(" ^ String.concatWith ", " cs ^ ") => ") ^
                           head ^ "\t" ^ (if derived then "derived" else "written"))
                   end)
              (HsClasses.instances (HsInfer.classes env))
          val errs =
            List.map (fn {span, msg, ...} : G.diag =>
                        "LIBRARY-ERROR\t" ^ getOpt (M.find (idOfFile, #file span), #file span) ^ ":" ^ where_ span ^ "\t" ^ msg)
              (List.filter (fn d => #library d) (#diags r))
        in
          List.app (fn l => print (l ^ "\n")) (sort lines @ sort insts @ sort errs)
        end

  (* ---- --dump-evidence ---- *)

  (* every evidence record of the program's modules, its node first, a
     line each, in the order of the nodes' keys; the library's left out *)
  fun dumpEvidence (g : G.graph, r : result) =
    let
      val libraryFiles = List.mapPartial (fn (n : G.node) => if #library n then SOME (#file n) else NONE) (List.concat (#groups g))
      fun ofLibrary key = List.exists (fn f => String.isSubstring ("@" ^ f ^ ":") key) libraryFiles
    in
      List.app (fn (k, rs) => if ofLibrary k then ()
                              else List.app (fn rec_ => print (k ^ "\t" ^ HsEvidence.showRecord rec_ ^ "\n")) rs)
        (HsEvidence.all (#evidence r))
    end

  (* ---- --dump-derived ---- *)

  (* the derived instances of the program's modules, as HsDerive made
     them, each printed as an instance declaration *)
  fun dumpDerived (g : G.graph, r : result) =
    let val programIds = List.mapPartial (fn (n : G.node, _) => if #library n then NONE else SOME (#id n)) (#modules r)
    in
      List.app (fn (h, id, ds) =>
                  if List.exists (fn m => m = h) programIds then
                    (print ("-- " ^ h ^ ": instance " ^ HsClasses.showInstance id ^ "\n");
                     List.app (fn d => print (HsPrint.decl d ^ "\n")) ds)
                  else ())
        (#derived r)
    end

  (* ---- --dump-binders ---- *)

  (* every occurrence of a local name of the program's own modules, which
     HsRename makes x#k: a pattern's a binding site (BIND), an expression's
     or an operator's a use (USE), with its renamed name and its file and
     bytes start-end, in order. D55's renaming relation edits a program by
     these (tests/runner/hsmeta.sml) *)
  fun dumpBinders (g : G.graph, r : result) =
    List.app
      (fn ((n : G.node), m) =>
         if #library n then ()
         else
           List.app
             (fn l =>
                case String.tokens Char.isSpace l of
                  kind :: name :: at :: _ =>
                    if String.isSubstring "#" name andalso String.isPrefix "@" at then
                      print ((if String.isPrefix "E" kind orelse String.isSuffix "Op" kind then "USE" else "BIND") ^ "\t" ^ name
                             ^ "\t" ^ #file n ^ ":" ^ String.extract (at, 1, NONE) ^ "\n")
                    else ()
                | _ => ())
             (String.fields (fn c => c = #"\n") (HsDump.module {spans = true} m)))
      (#modules r)
end
