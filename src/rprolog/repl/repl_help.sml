(* Built-in searchable documentation index for `help/0,1`, `apropos/1`, and
   `:help [TOPIC]` in the rprolog REPL (docs/plans/language/prolog-repl.md, M9). *)
structure ReplHelp =
struct
  structure WI = WamInterp

  type entry = {
    name : string,       (* primary topic key, e.g. "append/3" or ":ext" *)
    category : string,   (* section tag, e.g. "REPL", "Debugger", "ISO", "CLP(FD)" *)
    synopsis : string,   (* signature / usage summary *)
    details : string     (* concise behavioral description *)
  }

  val entries : entry list = [
    (* ---- REPL & Session Workflow ---- *)
    {name = "consult/1", category = "REPL",
     synopsis = "consult(+FileOrList)  |  [+File, ...]",
     details = "Compile and load Prolog source file(s) into the live session, replacing any previously loaded clauses from the same file. Appends .pl if omitted and supports library(Name). Use [user] to enter clauses interactively at the |: prompt."},
    {name = "reconsult/1", category = "REPL",
     synopsis = "reconsult(+FileOrList)",
     details = "Reload Prolog source file(s), replacing prior definitions from those files cleanly while preserving unrelated dynamic clauses, flags, and streams."},
    {name = "ensure_loaded/1", category = "REPL",
     synopsis = "ensure_loaded(+FileOrList)",
     details = "Load Prolog source file(s) if not already loaded in the current session."},
    {name = "use_module/1", category = "REPL",
     synopsis = "use_module(+File)  |  use_module(+File, +Imports)",
     details = "Load a Quintus/SWI module file or library(Name) and import its exported predicates and operators into the current type-in module."},
    {name = "make/0", category = "REPL",
     synopsis = "make",
     details = "Check modification timestamps of all loaded files and reload only modified ones, abolishing removed predicates and invalidating affected incremental tables."},
    {name = "listing/0", category = "REPL",
     synopsis = "listing",
     details = "Pretty-print all static and dynamic clauses defined in the current type-in module using portray_clause/1."},
    {name = "listing/1", category = "REPL",
     synopsis = "listing(+Spec)",
     details = "Pretty-print clauses matching Spec (Name, Name/Arity, or Module:Name/Arity) from both the retained static AST store and the live dynamic database."},
    {name = "portray_clause/1", category = "REPL",
     synopsis = "portray_clause(+Clause)  |  portray_clause(+Stream, +Clause)",
     details = "Write a Prolog clause formatted with SWI/ISO indentation and readable variable names (A, B, C, ...)."},
    {name = "edit/0", category = "REPL",
     synopsis = "edit  |  edit(+Spec)",
     details = "Launch $VISUAL or $EDITOR (default vi) on the source file and line of Spec (or the most recently loaded file), then automatically run make/0 upon exit."},
    {name = "module/1", category = "REPL",
     synopsis = "module(+Module)",
     details = "Set the REPL's interactive type-in module (updating the prompt to Module: ?- )."},
    {name = "pwd/0", category = "REPL",
     synopsis = "pwd",
     details = "Print the current working directory."},
    {name = "cd/0", category = "REPL",
     synopsis = "cd  |  cd(+Dir)",
     details = "Change the current working directory (to $HOME when called with no arguments)."},
    {name = "working_directory/2", category = "REPL",
     synopsis = "working_directory(-Old, +New)",
     details = "Unify Old with the current working directory atom and change to New."},
    {name = "protocol/1", category = "REPL",
     synopsis = "protocol(+File)  |  noprotocol",
     details = "Mirror all subsequent REPL prompts, input, and output (with ANSI escapes stripped) to File until noprotocol/0 is called."},
    {name = "noprotocol/0", category = "REPL",
     synopsis = "noprotocol",
     details = "Stop mirroring REPL I/O to the active protocol log file and close it."},
    {name = "break/0", category = "REPL",
     synopsis = "break",
     details = "Enter a nested REPL break level ([N] ?- ) sharing the live database, flags, and tables while preserving paused choicepoints. Press Ctrl-D or enter end_of_file. to return."},
    {name = "abort/0", category = "REPL",
     synopsis = "abort",
     details = "Abort execution cleanly, unwinding trails, solvers, and choicepoints back to the top-level ?- prompt."},
    {name = "halt/0", category = "ISO",
     synopsis = "halt  |  halt(+Status)",
     details = "Exit rprolog immediately with exit status 0 (or Status)."},
    {name = "help/0", category = "REPL",
     synopsis = "help  |  help(+Topic)",
     details = "Display the REPL overview or detailed help for Topic (predicate name, Name/Arity, :command, or category such as debugger, clpfd, flags)."},
    {name = "apropos/1", category = "REPL",
     synopsis = "apropos(+Keyword)",
     details = "Search all help entries whose name, category, synopsis, or description contains Keyword (case-insensitive)."},
    {name = "answers", category = "REPL",
     synopsis = "Single-key answer actions (when more solutions may exist)",
     details = "; / Space / n / Tab = next solution; Enter / . / c = stop; a = all remaining; f = next 5; w = write untruncated; p = print with portray; t = trace & redo; b = nested break; * = show choicepoints; h / ? = help."},

    (* ---- Optional :commands ---- *)
    {name = ":help", category = "Commands",
     synopsis = ":help [TOPIC]",
     details = "Show the REPL quick reference or detailed documentation for TOPIC."},
    {name = ":keys", category = "Commands",
     synopsis = ":keys [emacs|vi]",
     details = "Show or switch the interactive LineEdit keymap between Emacs and Vi modes."},
    {name = ":color", category = "Commands",
     synopsis = ":color [auto|always|never]",
     details = "Show or change terminal colorization policy over Rune's shared palette."},
    {name = ":ext", category = "Commands",
     synopsis = ":ext [swi|iso|+NAME|-NAME]",
     details = "Inspect or switch active Prolog extensions mid-session (e.g. :ext swi, :ext iso, :ext +clpfd, :ext -tabling)."},
    {name = ":wam", category = "Commands",
     synopsis = ":wam [Module:]Name/Arity",
     details = "Disassemble the live WAM-lite procedure for a loaded predicate using WamText."},
    {name = ":clear", category = "Commands",
     synopsis = ":clear",
     details = "Clear the terminal screen."},
    {name = ":quit", category = "Commands",
     synopsis = ":quit  |  :q",
     details = "Exit the interactive REPL cleanly."},

    (* ---- Byrd 6-Port Debugger ---- *)
    {name = "trace/0", category = "Debugger",
     synopsis = "trace  |  notrace",
     details = "Enable or disable step-by-step Byrd 6-port tracing (Call, Exit, Redo, Fail, Unify, Exception) at every visible leashed port."},
    {name = "debug/0", category = "Debugger",
     synopsis = "debug  |  nodebug",
     details = "Enable or disable debug mode (runs at speed until hitting a spy point or uncaught exception)."},
    {name = "debugging/0", category = "Debugger",
     synopsis = "debugging",
     details = "Display current debug/trace status, active spy points, visible ports, and leashed ports."},
    {name = "spy/1", category = "Debugger",
     synopsis = "spy(+Spec)  |  nospy(+Spec)  |  nospyall",
     details = "Set or remove debugger spy points on Spec (Name, Name/Arity, Module:Name/Arity, or list). nospyall/0 removes all spy points."},
    {name = "leash/1", category = "Debugger",
     synopsis = "leash(+Spec)",
     details = "Configure which Byrd ports pause for user interaction: +Port, -Port, all, full, half, loose, tight, or list."},
    {name = "visible/1", category = "Debugger",
     synopsis = "visible(+Spec)",
     details = "Configure which Byrd ports are displayed during tracing: +Port, -Port, all, or list (call, exit, redo, fail, unify, exception)."},
    {name = "debugger", category = "Debugger",
     synopsis = "Byrd 6-port single-key debugger commands",
     details = "c/Enter/Space=creep, s=skip, l=leap, u=up, f=fail, [N]r=retry, [N]g=goals/backtrace, A=alternatives, w=write, p=print, [N]d=depth, +=spy, -=nospy, L=listing, m=exception details, C=toggle module context, b=break, a=abort, n=nodebug, e=exit, h/?=help."},

    (* ---- Diagnostics & Formatting ---- *)
    {name = "time/1", category = "Diagnostics",
     synopsis = "time(:Goal)",
     details = "Execute Goal (preserving nondeterminism on backtracking) and print WAM inferences, CPU time, wall time, and LIPS."},
    {name = "statistics/0", category = "Diagnostics",
     synopsis = "statistics  |  statistics(+Key, -Value)",
     details = "Report runtime statistics: inferences, cputime, walltime, runtime, heapused, globalused, trailused, clauses, atoms, functors, tables, gc."},
    {name = "format/2", category = "Formatting",
     synopsis = "format(+Fmt, +Args)  |  format(+Out, +Fmt, +Args)",
     details = "Formatted output supporting ~w, ~q, ~k, ~p, ~a, ~s, ~d, ~D, ~f, ~e, ~E, ~g, ~G, ~r, ~R, ~c, ~i, ~n, ~N, ~~, ~t, ~|, ~+. format/3 accepts a stream or atom(A)/string(S)/codes(Cs)/chars(Cs)."},
    {name = "portray/1", category = "Formatting",
     synopsis = "user:portray(+Term)  (dynamic, multifile hook)",
     details = "User-defined hook consulted by print/1,2, write_term/3 with portray(true), format ~p, top-level answers, and debugger displays."},
    {name = "print/1", category = "Formatting",
     synopsis = "print(+Term)  |  print(+Stream, +Term)",
     details = "Print Term consulting user:portray/1 first and falling back to write_term with portray(true)."},
    {name = "print_term/2", category = "Formatting",
     synopsis = "print_term(+Term, +Options)",
     details = "Pretty-print Term with options (quoted, portray, max_depth, right_margin, output)."},

    (* ---- ISO Core ---- *)
    {name = "call/1", category = "ISO",
     synopsis = "call(:Goal)  |  call(:Closure, Arg1, ...)",
     details = "Invoke Goal dynamically with an ISO cut barrier. Higher-arity call/2..8 appends extra arguments to Closure."},
    {name = "catch/3", category = "ISO",
     synopsis = "catch(:Goal, ?Catcher, :Recovery)  |  throw(+Ball)",
     details = "Execute Goal; if an exception unifies with Catcher, unwind and execute Recovery."},
    {name = "once/1", category = "ISO",
     synopsis = "once(:Goal)",
     details = "Succeed at most once for Goal, committing to its first solution."},
    {name = "\\+/1", category = "ISO",
     synopsis = "\\+ :Goal",
     details = "Negation as failure: succeeds iff Goal fails."},
    {name = "=/2", category = "ISO",
     synopsis = "?Term1 = ?Term2  |  ?Term1 \\= ?Term2  |  unify_with_occurs_check(?T1, ?T2)",
     details = "ISO unification (respecting occurs_check flag), non-unifiability, and explicit occurs-checked unification."},
    {name = "==/2", category = "ISO",
     synopsis = "@T1 == @T2  |  \\==  |  @<  |  @=<  |  @>  |  @>=  |  compare(?Ord, @T1, @T2)",
     details = "Cycle-safe ISO 7.2.1 structural term identity and standard term order."},
    {name = "is/2", category = "ISO",
     synopsis = "-Val is +Expr  |  =:=  |  =\\=  |  <  |  =<  |  >  |  >=",
     details = "Evaluate ISO arithmetic expression Expr (arbitrary-precision IntInf integers, IEEE-754 floats, and optional rationals) and unify/compare."},
    {name = "functor/3", category = "ISO",
     synopsis = "functor(?Term, ?Name, ?Arity)  |  arg(+N, +Term, ?Arg)  |  ?Term =.. ?List",
     details = "Construct or decompose compound terms by name/arity, 1-based argument index, or univ list [Functor|Args]."},
    {name = "copy_term/2", category = "ISO",
     synopsis = "copy_term(+In, -Out)",
     details = "Create a fresh-variable copy of In preserving sharing and cyclic structure while stripping attributes."},
    {name = "findall/3", category = "ISO",
     synopsis = "findall(?Tmpl, :Goal, -Bag)  |  bagof/3  |  setof/3",
     details = "Collect all solutions of Goal into a list (bagof/setof group by free variables and support existential Var^Goal)."},
    {name = "assertz/1", category = "ISO",
     synopsis = "asserta(+Clause)  |  assertz(+Clause)  |  retract(+Clause)  |  retractall(+Head)  |  abolish(+PI)",
     details = "ISO 7.5.4 Logical Update View dynamic database operations. Active calls observe a frozen snapshot of clauses at call entry."},
    {name = "clause/2", category = "ISO",
     synopsis = "clause(+Head, ?Body)  |  current_predicate(?PI)  |  predicate_property(?Head, ?Prop)",
     details = "Inspect clauses of dynamic predicates and query predicate existence and properties."},
    {name = "sort/2", category = "ISO",
     synopsis = "sort(+List, -Sorted)  |  keysort(+Pairs, -SortedPairs)",
     details = "Sort List in standard term order removing duplicates, or stably sort Key-Value pairs by Key."},
    {name = "read_term/2", category = "ISO",
     synopsis = "read_term(-Term, +Opts)  |  write_term(+Term, +Opts)",
     details = "Full ISO term input/output with variable_names, singletons, quoted, ignore_ops, numbervars, portray, and max_depth options."},
    {name = "op/3", category = "ISO",
     synopsis = "op(+Priority, +Spec, +Name)  |  current_op(?Prio, ?Spec, ?Name)",
     details = "Define, remove (Priority = 0), or inspect prefix/infix/postfix Prolog operators (priorities 1..1200)."},
    {name = "set_prolog_flag/2", category = "ISO",
     synopsis = "set_prolog_flag(+Flag, +Value)  |  current_prolog_flag(?Flag, ?Value)",
     details = "Configure ISO flags (occurs_check, unknown, double_quotes, back_quotes, character_escapes, char_conversion, debug) and REPL flags (answer_write_options, debugger_write_options, toplevel_prompt, toplevel_print_anon, toplevel_print_factorized, toplevel_list_wfs_residual_program, toplevel_var_size, toplevel_bindings, rprolog_keys, color_term)."},
    {name = "flags", category = "ISO",
     synopsis = "ISO and REPL Prolog flags",
     details = "ISO: bounded, max_arity, integer_rounding_function, double_quotes, back_quotes, occurs_check, character_escapes, char_conversion, unknown, debug. REPL: answer_write_options, debugger_write_options, toplevel_prompt, toplevel_print_anon, toplevel_print_factorized, toplevel_list_wfs_residual_program, toplevel_var_size, toplevel_bindings, rprolog_keys, color_term, rprolog_extensions."},
    {name = "phrase/2", category = "ISO",
     synopsis = "phrase(:GRBody, ?List)  |  phrase(:GRBody, ?List, ?Rest)",
     details = "ISO/IEC TS 13211-3 Definite Clause Grammar (DCG) invocation for rules written with -->/2."},
    {name = "modules", category = "ISO",
     synopsis = "ISO 13211-2 (--modules=iso) & Quintus/SWI (--modules=quintus)",
     details = "Strict ISO uses :- module(M)/end_module(M) and :- body(M)/end_body(M) with strict M:Goal encapsulation. Quintus/SWI uses :- module(M, Exports) and :- use_module(library(L))."},

    (* ---- SWI Extensions, CLP, CHR, Tabling ---- *)
    {name = "lists", category = "Lists",
     synopsis = "library(lists)  (auto-loaded under --extensions=swi / :ext swi)",
     details = "Standard list and higher-order predicates: member/2, memberchk/2, append/2,3, length/2, reverse/2, select/3, nth0/3,4, nth1/3,4, last/2, msort/2, permutation/2, flatten/2, sum_list/2, max_list/2, min_list/2, numlist/3, maplist/2..4, include/3, exclude/3, foldl/4,5."},
    {name = "member/2", category = "Lists",
     synopsis = "member(?Elem, ?List)  |  memberchk(+Elem, +List)",
     details = "True when Elem is an element of List (backtracking through occurrences; memberchk/2 is deterministic)."},
    {name = "append/3", category = "Lists",
     synopsis = "append(?List1, ?List2, ?List1AndList2)  |  append(+ListOfLists, ?List)",
     details = "Concatenate List1 and List2 into List1AndList2 (reversible across modes)."},
    {name = "reverse/2", category = "Lists",
     synopsis = "reverse(?List1, ?List2)",
     details = "True when the elements of List2 are the elements of List1 in reverse order."},
    {name = "length/2", category = "Lists",
     synopsis = "length(?List, ?Length)",
     details = "Relate a proper list List to its non-negative integer length (generates lists on backtracking)."},
    {name = "select/3", category = "Lists",
     synopsis = "select(?Elem, ?List1, ?List2)",
     details = "True when List1 with one occurrence of Elem removed equals List2."},
    {name = "nth0/3", category = "Lists",
     synopsis = "nth0(?Index, ?List, ?Elem)  |  nth1(?Index, ?List, ?Elem)",
     details = "True when Elem is the 0-based (nth0) or 1-based (nth1) element of List. 4-arg versions also return the remainder list."},
    {name = "last/2", category = "Lists",
     synopsis = "last(?List, ?Last)",
     details = "True when Last is the final element of non-empty List."},
    {name = "msort/2", category = "Lists",
     synopsis = "msort(+List, -Sorted)",
     details = "Sort List in standard term order while retaining duplicate elements."},
    {name = "permutation/2", category = "Lists",
     synopsis = "permutation(?Xs, ?Ys)",
     details = "True when Ys is a permutation of Xs."},
    {name = "flatten/2", category = "Lists",
     synopsis = "flatten(+NestedList, -FlatList)",
     details = "Flatten arbitrarily nested lists into a single flat list."},
    {name = "sum_list/2", category = "Lists",
     synopsis = "sum_list(+List, -Sum)  |  max_list/2  |  min_list/2  |  numlist(+Low, +High, -List)",
     details = "Aggregate numeric lists by sum/max/min or generate an integer range list Low..High."},
    {name = "maplist/2", category = "Lists",
     synopsis = "maplist(:Goal, ?List1, ...)  |  include/3  |  exclude/3  |  foldl/4,5",
     details = "Higher-order list meta-predicates applying Goal across list elements."},
    {name = "swi", category = "SWI",
     synopsis = "--extensions=swi  or  :ext swi",
     details = "Enables Quintus/SWI modules plus swi-strings, swi-dicts, rationals, delimited control, attributed variables, coroutining (dif/freeze/when), CLP(B/Q/R/FD), CHR, and SLG tabling."},
    {name = "strings", category = "SWI",
     synopsis = "SWI-7 atomic strings (:ext +swi-strings)",
     details = "Double-quoted strings as atomic values with string/1, string_length/2, string_concat/3, sub_string/5, split_string/4, atom_string/2, number_string/2, term_string/2,3, string_lower/2, string_upper/2."},
    {name = "dicts", category = "SWI",
     synopsis = "SWI-7 dicts Tag{k:v, ...} (:ext +swi-dicts)",
     details = "Functional dot access D.k, is_dict/1,2, dict_create/3, dict_pairs/3, get_dict/3,5, put_dict/3,4, del_dict/4, select_dict/2,3, >:</2, :</2, b_set_dict/3, nb_set_dict/3."},
    {name = "rationals", category = "SWI",
     synopsis = "Exact rational numbers p rdiv q / p r q (:ext +rationals)",
     details = "Arbitrary-precision exact rationals via lib/rational: rational/1, rational/3, rdiv/2, divmod/4, prefer_rationals flag."},
    {name = "delimited", category = "SWI",
     synopsis = "reset(:Goal, ?Ball, -Cont)  |  shift(+Ball)  |  call_continuation(+Cont)",
     details = "Delimited continuations with forward-trail capture and replay (:ext +delimited)."},
    {name = "attvar", category = "SWI",
     synopsis = "attvar/1, put_attr/3, get_attr/3, del_attr/2, copy_term/3, dif/2, freeze/2, when/2",
     details = "SWI/hProlog attributed variables with attr_unify_hook/2 wakeups, attribute_goals//1 residual projection, and coroutining (:ext +attvar)."},
    {name = "clpfd", category = "CLP(FD)",
     synopsis = ":- use_module(library(clpfd)).  (:ext +clpfd)",
     details = "Finite-domain integer constraints over lib/fd: in/2, ins/2, #=, #\\=, #<, #=<, #>, #>=, #/\\, #\\/, #==>, #<==>, all_different/1, all_distinct/1, global_cardinality/2,3, element/3, tuples_in/2, cumulative/2, circuit/1, automaton/3, lex_chain/1, label/1, labeling/2, fd_dom/2."},
    {name = "clpb", category = "CLP(B)",
     synopsis = ":- use_module(library(clpb)).  (:ext +clpb)",
     details = "Boolean constraint solver over lib/bdd: sat/1, taut/2, sat_count/2, weighted_maximum/3, labeling/1, random_labeling/2."},
    {name = "clpq", category = "CLP(Q)",
     synopsis = ":- use_module(library(clpq)).  (:ext +clpq)",
     details = "Exact rational linear constraint solver over lib/simplex: {Constraints}, entailed/1, inf/2, sup/2, minimize/1, maximize/1, bb_inf/3,4, dump/3."},
    {name = "clpr", category = "CLP(R)",
     synopsis = ":- use_module(library(clpr)).  (:ext +clpr)",
     details = "Floating-point linear constraint solver over lib/simplex: {Constraints}, entailed/1, inf/2, sup/2, minimize/1, maximize/1, bb_inf/3,4, dump/3."},
    {name = "chr", category = "CHR",
     synopsis = ":- use_module(library(chr)).  (:ext +chr)",
     details = "Constraint Handling Rules with simplification (<=>), propagation (==>), simpagation (\\ <=>), guards (|), pragma passive, and find_chr_constraint/1 (:ext +chr)."},
    {name = "tabling", category = "Tabling",
     synopsis = ":- table P/A [as subsumptive|incremental|lattice(...)|min|max|sum]. (:ext +tabling)",
     details = "SLG tabling with variant tables, mode-directed answer subsumption, Well-Founded Semantics (tnot/1, call_residual_program/2, delays_residual_program/2), and incremental IDG maintenance."}
  ]

  fun toLower (s : string) : string =
    CharVector.map Char.toLower s

  fun containsCI (hay : string, needle : string) : bool =
    let
      val h = toLower hay
      val n = toLower needle
      val hn = String.size h
      val nn = String.size n
      fun go i =
        if i + nn > hn then false
        else if String.substring (h, i, nn) = n then true
        else go (i + 1)
    in
      nn = 0 orelse go 0
    end

  fun formatEntry (e : entry) : string =
    ReplFront.paint "help" (#name e)
    ^ "  " ^ ReplFront.paint "repl.ui" ("[" ^ #category e ^ "]") ^ "\n"
    ^ "  " ^ ReplFront.paint "strong" (#synopsis e) ^ "\n"
    ^ "  " ^ #details e ^ "\n"

  fun showOverview () : unit =
    ReplFront.out
      (ReplFront.paint "help" "rprolog Interactive Top-Level Help" ^ "\n\n" ^
       ReplFront.paint "strong" "Queries & Editing:" ^ "\n" ^
       "  Enter a Prolog goal ending in '.' (multi-line supported). Use $Var to reuse\n" ^
       "  previous top-level bindings. Tab completes predicates, files, libraries, flags.\n\n" ^
       ReplFront.paint "strong" "Answer Actions (when choicepoints remain):" ^ "\n" ^
       "  ; Space n Tab  next solution      Enter . c  stop & accept\n" ^
       "  a              all remaining      f          next 5 solutions\n" ^
       "  w / p          write / print      t          trace & redo\n" ^
       "  b              nested break       *          show choicepoints\n" ^
       "  h ?            action help\n\n" ^
       ReplFront.paint "strong" "Session Predicates:" ^ "\n" ^
       "  consult(F), [F], [user], make, listing, listing(P), edit(P), module(M)\n" ^
       "  pwd, cd(D), protocol(F), noprotocol, time(G), statistics, format(F, A)\n" ^
       "  break, abort, halt, help(Topic), apropos(Word)\n\n" ^
       ReplFront.paint "strong" "Byrd 6-Port Debugger:" ^ "\n" ^
       "  trace, notrace, debug, nodebug, debugging, spy(P), nospy(P), nospyall,\n" ^
       "  leash(Spec), visible(Spec)\n\n" ^
       ReplFront.paint "strong" "Shell :commands:" ^ "\n" ^
       "  :help [TOPIC]  :keys [emacs|vi]  :color [auto|always|never]\n" ^
       "  :ext [swi|iso|+NAME|-NAME]  :wam [M:]P/A  :clear  :quit\n\n" ^
       ReplFront.paint "repl.ui" "Try help(debugger), help(consult), help(clpfd), help(flags), or apropos(sort)." ^ "\n")

  val showGeneral = showOverview

  fun stripArity (s : string) : string =
    let
      val n = String.size s
      fun findSlash i =
        if i < 0 then NONE
        else if String.sub (s, i) = #"/" then SOME i
        else findSlash (i - 1)
    in
      case findSlash (n - 1) of
        SOME idx =>
          if idx > 0 andalso String.sub (s, idx - 1) = #"/" then
            String.substring (s, 0, idx - 1)
          else
            String.substring (s, 0, idx)
      | NONE => s
    end

  fun showTopic (rawTopic : string) : bool =
    let
      val t = toLower rawTopic
      val base = stripArity t
      val exact =
        List.filter (fn e =>
          let val en = toLower (#name e) in
            en = t orelse en = base orelse stripArity en = t orelse stripArity en = base
            orelse toLower (#category e) = t
          end) entries
    in
      case exact of
        [] =>
          let
            val partial =
              List.filter (fn e =>
                containsCI (#name e, rawTopic) orelse containsCI (#synopsis e, rawTopic)) entries
          in
            case partial of
              [] => false
            | ms =>
                (List.app (fn e => ReplFront.out (formatEntry e ^ "\n")) ms;
                 true)
          end
      | ms =>
          (List.app (fn e => ReplFront.out (formatEntry e ^ "\n")) ms;
           true)
    end

  fun apropos (keyword : string) : unit =
    let
      val matches =
        List.filter (fn e =>
          containsCI (#name e, keyword)
          orelse containsCI (#category e, keyword)
          orelse containsCI (#synopsis e, keyword)
          orelse containsCI (#details e, keyword)) entries
    in
      case matches of
        [] =>
          ReplFront.out (ReplFront.paint "repl.ui" ("% No help entries matching '" ^ keyword ^ "'") ^ "\n")
      | ms =>
          List.app (fn e =>
            ReplFront.out
              ("  " ^ ReplFront.paint "help" (#name e)
               ^ "  " ^ ReplFront.paint "repl.ui" ("[" ^ #category e ^ "]")
               ^ "  " ^ #synopsis e ^ "\n")) ms
    end

  val showApropos = apropos

  fun extractTopicString (st : PlTerm.state, t : PlTerm.term) : string option =
    let
      fun atomName aid = PlTerm.atomName (PlTerm.atoms st, aid)
      fun funName fid = atomName (#1 (PlTerm.functorInfo (PlTerm.functors st, fid)))
    in
      case PlTerm.deref t of
        PlTerm.Atom aid => SOME (atomName aid)
      | PlTerm.String s => SOME s
      | PlTerm.Str2 (fid, a1, a2) =>
          let val fnm = funName fid in
            if fnm = "/" orelse fnm = "//" then
              (case (PlTerm.deref a1, PlTerm.deref a2) of
                 (PlTerm.Atom aid, PlTerm.Int z) => SOME (atomName aid ^ fnm ^ IntInf.toString z)
               | (PlTerm.Atom aid, _) => SOME (atomName aid)
               | _ => NONE)
            else if fnm = ":" then
              extractTopicString (st, a2)
            else SOME fnm
          end
      | _ => NONE
    end

  fun handleReplOp (sess : ReplSession.session, opName : string, args : PlTerm.term list)
                   : WI.builtin_result option =
    let val st = WI.state (#vm sess) in
      case (opName, args) of
        ("help", []) => (showOverview (); SOME (WI.BuiltinOk NONE))
      | ("help", [topicT]) =>
          (case extractTopicString (st, topicT) of
             SOME topic =>
               (if showTopic topic then ()
                else ReplFront.out (ReplFront.paint "repl.ui" ("% No help available for '" ^ topic ^ "'") ^ "\n");
                SOME (WI.BuiltinOk NONE))
           | NONE => SOME WI.BuiltinFail)
      | ("help_topic", [topicT]) =>
          handleReplOp (sess, "help", [topicT])
      | ("apropos", [kwT]) =>
          (case extractTopicString (st, kwT) of
             SOME kw => (apropos kw; SOME (WI.BuiltinOk NONE))
           | NONE => SOME WI.BuiltinFail)
      | _ => NONE
    end
end
