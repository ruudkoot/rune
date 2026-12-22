(* rhc's mutants (D55; the haskell98 roadmap's *rhc's mutants*;
   docs/testing.md, rhc's mutants): bugs seeded in rhc's sources, each one
   or more exact edits of a file of rhc.plan, and the jobs of bin/rune-test
   that must fail on the rhc it builds (tests/runner/hsmutants.sml). A job
   named is one that runs: its rows are out of Planned. F's parser mutants
   (tests/runner/hssyntax.sml) are another kind, edits applied in the
   runner's own process to the parser's round trips; these build an rhc of
   their own, as Rune's do (tests/runner/compilermutantlist.sml), and are
   judged by the suites as they run: rhc's lexer, literate reader, layout and
   parser, and since M8 CoreLint, Core's interpreter and Core's text reader,
   whose jobs are hs/core's. *)
structure HsMutantList =
struct
  type mutant = {id : string, stage : string, note : string, edits : CompilerMutantList.edit list, caughtBy : string list}

  val h = "lib/language/haskell/"
  fun one (id, stage, note, file, old, new, caughtBy) : mutant =
    {id = id, stage = stage, note = note, edits = [{file = h ^ file, old = old, new = new}], caughtBy = caughtBy}
  (* one of rhc's own sources, src/rhc *)
  fun rhc (id, stage, note, file, old, new, caughtBy) : mutant =
    {id = id, stage = stage, note = note, edits = [{file = "src/rhc/" ^ file, old = old, new = new}], caughtBy = caughtBy}
  val holes = "hs/units/holes/"

  val mutants : mutant list =
    [one ("HL01", "lexer", "{- inside a block comment no longer nests: the first -} ends it (2.3)",
          "lexer.sml", "col := !col + 2; loop (depth + 1))", "col := !col + 2; loop depth)",
          ["hs/accept/lex.comment.nested"]),
     one ("HL02", "lexer", "=> is no reserved operator: a context is a varsym in a type (2.4)",
          "token.sml", "| \"~\" => SOME TILDE | \"=>\" => SOME DARROW", "| \"~\" => SOME TILDE",
          ["hs/accept/ty.ctx.many"]),
     one ("HL03", "literate", "a program line next to commentary is let through (9.4)",
          "literate.sml", "(if prev = Commentary then", "(if false then",
          ["hs/errors/register/lit.bird.adjacent.after"]),
     one ("HY01", "layout", "a block whose first lexeme is at its enclosing context's column opens, not {} (9.3, L's n > m)",
          "layout.sml", "m :: _ => if n > colOf m then openBlock () else emptyBlock ()",
          "m :: _ => if n >= colOf m then openBlock () else emptyBlock ()",
          ["hs/accept/lay.informal.empty"]),
     one ("HY02", "layout", "an explicit { opens no context of its own: layout goes on inside braces (9.3, Note 3)",
          "layout.sml", "T.LBRACE => ctx := 0 :: !ctx", "T.LBRACE => ()",
          ["hs/accept/lay.note4.allbraces", "hs/accept/mod.structure.braces"]),
     one ("HP01", "parser", "if's branches swapped (3.6)",
          "parser.sml", "mkE s (A.EIf (c, a, b))", "mkE s (A.EIf (c, b, a))",
          ["hs/roundtrip/rhc/accept/exp.if.form.hs"]),
     one ("HP02", "parser", "[e1, e2 .. e3] loses its limit (3.10)",
          "parser.sml", "mkE s (A.EEnum (e1, e2, SOME e3))", "mkE s (A.EEnum (e1, e2, NONE))",
          ["hs/roundtrip/rhc/accept/syn.exp.1_tour.hs"]),
     one ("HP03", "parser", "an as-pattern loses its variable (3.17)",
          "parser.sml", "in mkP s (A.PAs (n, p)) end", "in p end",
          ["hs/roundtrip/rhc/accept/syn.pat.1_tour.hs"]),
     one ("HP04", "parser", "prefix negation dropped (3.4)",
          "parser.sml", "operand2 (A.ENeg :: acc)", "operand2 acc",
          ["hs/roundtrip/rhc/accept/exp.neg.form_positions.hs"]),
     one ("HC01", "CoreLint", "an unbound variable passes the scope rule",
          "corelint.sml", "| NONE => breach (env, \"scope\", \"the variable \" ^ x ^ \" is not bound\"))",
          "| NONE => TEval (litTy (LInt (IntInf.fromInt 0))))",
          ["hs/core/lint-scope"]),
     one ("HC02", "CoreLint", "a Char one past Unicode's range passes the lit rule",
          "corelint.sml", "orelse c > 1114111 then breach", "orelse c > 1114112 then breach",
          ["hs/core/lint-lit"]),
     one ("HI01", "interpreter", "a thunk forced is not updated with its value: it stays a hole, and sharing is lost",
          "coreinterp.sml", "| Update (c, _, _) :: rest => (c := Value v; loop (Return v, rest, depth - 1, steps))",
          "| Update (c, _, _) :: rest => (loop (Return v, rest, depth - 1, steps))",
          ["hs/core/sharing", "hs/core/knot"]),
     one ("HT01", "Core's text", "the escape \\n of a string reads as a space",
          "coretext.sml", "| #\"n\" => (10, i + 1)", "| #\"n\" => (32, i + 1)",
          ["hs/core/text-forms", "hs/core/prims"]),
     one ("HT02", "Core's text", "a keyword is let through where a name is wanted",
          "coretext.sml", "if isKeyword w then fail (l, \"a word of the syntax where a name is wanted: \"",
          "if false then fail (l, \"a word of the syntax where a name is wanted: \"",
          ["hs/core/text-keyword"]),
     one ("HD01", "deriving", "a derived instance's context leaves out its data type's own context (4.3.3)",
          "infer.sml", "val ctx = simplify (dataCtx @ List.concat", "val ctx = simplify (List.concat",
          ["hs/types/derive/module"]),
     one ("HD02", "deriving", "a derived instance's context too wide: each parameter's, not the fields' types' (10.1)",
          "infer.sml", "else List.map (fn f => {cls = cls, tys = [f]}) fields",
          "else List.map (fn f => {cls = cls, tys = [f]}) (fields @ List.filter (fn T.TGen _ => true | _ => false) (List.concat (List.map gensOf head)))",
          ["hs/types/derive/module"]),
     (* the roadmap's seeds for types and classes (M16), in F's checker, each
        seen by HsLint's second inference or its replay, as M16's done-when
        asks (H's hs/hslint/dump jobs, which run the checker at level 2) *)
     one ("HK01", "checker", "Rule 1 off: a restricted group's constrained variables are generalised (4.5.5)",
          "infer.sml", "val restricted = isSome restrictedBy", "val restricted = false",
          ["hs/hslint/dump/restricted", "hs/hslint/dump/simple", "hs/types/defaults/module"]),
     one ("HK02", "checker", "Rule 2 by group: what a group leaves open is defaulted at its end, not the module's (4.5.5, R20)",
          "infer.sml", "      wanted := deferred @ savedW\n    end", "      (defaultAll (deferred, \" by group\"); wanted := savedW)\n    end",
          ["hs/hslint/dump/rule2", "hs/types/rule2/module"]),
     one ("HK03", "checker", "defaulting without a numeric class: an ambiguity of standard classes alone is defaulted (4.3.4, R22)",
          "infer.sml", "if not simple orelse not (List.exists numeric classes) orelse not (List.all isStandard classes) then false",
          "if not simple orelse not (List.all isStandard classes) then false",
          ["hs/hslint/dump/ambiguous"]),
     (* since M22 the checker finds a superclass's dictionary itself
        (throughSupers), not by HsClasses.superPath, which the desugarer
        alone takes now *)
     one ("HK04", "checker", "a superclass path wrong: the path to a superclass drops its steps (4.3.1)",
          "infer.sml", "case throughSupers (p, (q, ISuper (d, #cls g, s))) of", "case throughSupers (p, (q, d)) of",
          ["hs/hslint/dump/dicts"]),
     one ("HK05", "checker", "a method slot swapped: a class's methods reversed, and its dictionary's slots with them (D31)",
          "infer.sml", "methods = List.map #1 methods, kinds = kinds,", "methods = List.rev (List.map #1 methods), kinds = kinds,",
          ["hs/hslint/dump/dicts"]),
     (* an enumeration's positions are its tags since D42 (con_tag), so the
        literals are a derived Ord's of a type of fields, which
        tests/hs/types/derive's NoDefault holds *)
     one ("HD03", "deriving", "a derived Ord's constructor positions are bare literals, which the module's default types",
          "derive.sml",
          "fun tag x =\n        e (A.ESig (e (A.EParen (ecase (x, ListPair.map (fn (c, i) => alt (pany c, int i))\n" ^
          "                                             (constrs, List.tabulate (length constrs, fn i => i))))),\n" ^
          "                   NONE, intType ()))",
          "fun tag x = ecase (x, ListPair.map (fn (c, i) => alt (pany c, int i)) (constrs, List.tabulate (length constrs, fn i => i)))",
          ["hs/types/derive/module"]),
     (* D's seeds of M15 (rhc's desugaring, D34): each caught by
        tests/hs/desugar, the Report's translation run on the interpreter *)
     one ("HM01", "desugaring",
          "a match's clauses tried last first: the Report's top-to-bottom order reversed, in either order of matching (3.17.2, 4.4.3.1)",
          "match.sml",
          "      Report => report (env, occs, List.map #1 rows, failure)\n" ^
          "    | Sestoft =>\n" ^
          "        if List.exists (fn ((ps, _), _) => List.exists existential ps) rows then report (env, occs, List.map #1 rows, failure)\n" ^
          "        else sestoft (env, occs, rows, failure)",
          "      Report => report (env, occs, List.rev (List.map #1 rows), failure)\n" ^
          "    | Sestoft =>\n" ^
          "        if List.exists (fn ((ps, _), _) => List.exists existential ps) rows then report (env, occs, List.rev (List.map #1 rows), failure)\n" ^
          "        else sestoft (env, occs, List.rev rows, failure)",
          ["hs/desugar/report/order", "hs/desugar/report/guards", "hs/desugar/report/patterns"]),
     one ("HM02", "desugaring", "~p made strict: an irrefutable pattern matched at once (3.17.2's 4, 3.17.3's rule (d))",
          "match.sml", "    | A.PLazy q =>\n        if lazy q then", "    | A.PLazy q =>\n        if true then",
          ["hs/desugar/report/lazy"]),
     one ("HM03", "desugaring", "a newtype's constructor pattern forces its value (3.17.2's 5, 3.17.3's rules (k), (l))",
          "match.sml",
          "              SOME rep => C.atom (C.cast ((Core.Atom a, t), rep),\n" ^
          "                                  fn occ' => pattern (env, occ', hd ps, success, failure))",
          "              SOME rep => C.atom (C.cast ((Core.Atom a, t), rep),\n" ^
          "                                  fn occ' => C.force ((Core.Atom (#1 occ'), #2 occ'), fn (v, vt) => pattern (env, (Core.Var v, vt), hd ps, success, failure)))",
          ["hs/desugar/report/newtype"]),
     (* F's seeds of the haskell2010 roadmap's M8 (D14's C: a pattern
        guard's test in Sestoft's trees at -O2), HM04 to HM08 each caught
        by D14's oracle test, tests/hs2010/guards, the trees held to A's
        translation; HM09, A's own, by a sharing budget there *)
     one ("HM04", "desugaring", "a clause's arms after its first dropped: the guards after one a tree's test leads never tried " ^
                   "(D14's C)",
          "match.sml", "        | (tests, r) :: more => row (ps, tests, r, not (null more)) :: armRows (ps, more)",
          "        | (tests, r) :: more => [row (ps, tests, r, false)]",
          ["hs2010/guards/arms"]),
     one ("HM05", "desugaring", "an arm's test made of the variable the tree bound last, not of the guard's own (D14's C)",
          "match.sml", "                (case List.find (fn (n, _) => n = nameText v) bound of",
          "                (case List.find (fn _ => true) bound of",
          ["hs2010/guards/arms"]),
     one ("HM06", "desugaring", "a clause with a where taken as arms: its bindings made again in each, so that what one " ^
                   "guard forced the next makes again (D14's C)",
          "desugar.sml", "        if isSome w then NONE", "        if false then NONE",
          ["hs2010/guards/where"]),
     one ("HM07", "desugaring", "a run of guards with no test, an arm of its own, tried last first (D14's C)",
          "desugar.sml", "            | plain run = [arm ([], List.rev run)]", "            | plain run = [arm ([], run)]",
          ["hs2010/guards/arms"]),
     one ("HM08", "desugaring", "a clause the tree does not take apart taken as arms, their tests never made (D14's C)",
          "match.sml",
          "                          if !guardTests andalso List.all treeable ps then armRows (ps, arms) else [row (ps, [], rhs, false)]",
          "                          if !guardTests then armRows (ps, arms) else [row (ps, [], rhs, false)]",
          ["hs2010/guards/arms"]),
     one ("HM09", "desugaring", "a pattern guard's fall-through evaluated before its guard, so where the guard holds too: " ^
                   "rule (c)'s `y` bound strictly, its work done twice down a recursion (3.17.3)",
          "desugar.sml",
          "if C.mentions (f, b) then C.let_ (f, t, guards (env, want, rest, fl), (b, t)) else (b, t)",
          "if C.mentions (f, b) then C.force (guards (env, want, rest, fl), fn (g, gt) => C.let_ (f, t, C.var (g, gt), (b, t))) else (b, t)",
          ["hs2010/guards/fallthrough"]),
     (* P's seeds of M23 (the Core simplifier; D51: what stops a copy of a
        thunk), the first of P's HS01 to HS06 *)
     one ("HS01", "simplifier", "a thunk copied into a lambda: a binding used once inside a lambda is inlined there though it is no value",
          "coresimplify_simp.sml",
          "if #n oc = 1 andalso not (#arg oc) andalso (not (#lam oc) orelse B.isValue r') andalso B.tick \"inline-once\"",
          "if #n oc = 1 andalso not (#arg oc) andalso B.tick \"inline-once\"",
          ["hs/simplify/budget/share"]),
     (* D's seeds of M24 (strictness, CoreStrict; W for workers): a lazy
        argument marked strict, caught by the run of hs/simplify where -O2
        would force what -O0 does not; and no precise exceptions, caught at
        -O2 where a function that is split calls an I/O action's, the state
        token a parameter, as in rhc's runtime's Core *)
     one ("HW01", "strictness", "a lazy argument marked strict: every value parameter of a signature strict (M24)",
          "corestrict.sml", "{params = List.map (fn (x, t) => isEval t orelse mem (x, #strict d)) ps, bottom = #div d}",
          "{params = List.map (fn (x, t) => true) ps, bottom = #div d}",
          ["hs/simplify/run/strict_lazy", "hs/simplify/run/strict_order"]),
     one ("HW02", "strictness", "no precise exceptions: what an I/O action's alternatives do made strict before the action (D50, M24)",
          "corestrict.sml", "          val da = if io then none else da", "          val da = da",
          ["hs/core/vm/strict-order"]),
     (* E13's holes H1 to H9 (the haskell98 roadmap's section What a cache
        hit must satisfy), each a usage or a key of rhc's units dropped: each
        caught by its case of tests/hs/units/holes, the units' compile
        against the whole one (M21) *)
     one ("HU01", "units", "H1: a name looked up is no read: a name an import comes to give, or to clash with, is not seen (5.5.2)",
          "rename.sml", "(HsUsage.read (HsUsage.Name {within = !home, space = spaceText space, qual = qual, name = name});",
          "((); ", [holes ^ "h1-name"]),
     one ("HU02", "units", "H2: an instance looked up is no read: one absent, then present two imports away, moves no default (4.3.4)",
          "classes.sml", "(HsUsage.read (HsUsage.Instance {cls = cls, tycon = tycon}); M.find (instances, instanceId (cls, tycon)))",
          "(M.find (instances, instanceId (cls, tycon)))", [holes ^ "h2-default", holes ^ "h5-context"]),
     {id = "HU03", stage = "units",
      note = "H3: what a unit sees taken from its entry: a usage stands whatever the units before give now",
      edits = [{file = "lib/compiler/driver/sectionedstore.sml",
                old = "case List.find (fn (k, v) => current (k, v) <> v) usages of",
                new = "case List.find (fn (k, v) => false) usages of"}],
      caughtBy = [holes ^ "h1-name", holes ^ "h2-default"]},
     rhc ("HU04", "units", "H4: a unit's key without its members' texts, the default declaration's among them",
          "driver.sml", "(memberId f, #hash f)", "(memberId f, \"\")", [holes ^ "h2-default"]),
     one ("HU05", "units", "H5: an instance's fingerprint without its context: a context moved from one variable to another, " ^
                   "naming the same classes, is not seen, and a derived instance keeps the old one",
          "modiface.sml", "context (#ctx i) ^ (if #derived i", "\"\" ^ (if #derived i", [holes ^ "h5-context"]),
     one ("HU06", "units", "H6: an entity's fingerprint without its fixity",
          "modiface.sml", "fun fixOf k = fixityText (M.find (fix, k))", "fun fixOf k = \"\"", [holes ^ "h6-fixity"]),
     one ("HU07", "units", "H7: `module M` in an export list reads none of M's exports: a module that re-exports one stays as it was",
          "modules.sml", "then HsUsage.read (HsUsage.Exports target)", "then ()", [holes ^ "h7-reexport"]),
     rhc ("HU08", "units", "H8: a cycle's key over its first member alone",
          "driver.sml", "(memberId f, #hash f)) found)", "(memberId f, #hash f)) [hd found])", [holes ^ "h8-cycle"]),
     rhc ("HU09", "units", "H9: the Prelude's names the translations ask for are no reads",
          "names.sml", "HsUsage.read (HsUsage.Standard {space = space, name = name});", "();",
          ["hs/iface/usages/reads"]),
     rhc ("HU10", "units",
          "equivalent: a unit taken keeps its fingerprints without asking whether what they asked of the units before is " ^
          "what it was. Not seen by any program: the fingerprints a unit asked of another are of what its interface mentions, " ^
          "which its compile read, so a usage of it refuses the entry first wherever an answer moved (M21's fingerprint reuse)",
          "driver.sml", "if List.all (fn (k, v) => M.find (prints, k) = v) (#asked kept) then kept else printsFor (modules, prints)",
          "kept", []),
     rhc ("HU11", "units", "H8: a unit's fingerprints module by module, not by recursive group over its members: a type " ^
                   "group that spans a cycle's modules hashed apart, so a client of one of its types does not see an edit " ^
                   "of another",
          "driver.sml", "HsModIface.fingerprints Pickle.hash (mods, external)",
          "List.concat (List.map (fn i => HsModIface.fingerprints Pickle.hash ([i], external)) mods)",
          [holes ^ "h8-group"]),
     one ("HU12", "units", "a class's fingerprint without its defaults: an instance elsewhere that leaves a method out keeps " ^
                   "the class's default it was made of, or the error made where there was none (build-cache-issues.md, issue 25)",
          "modiface.sml", "fun defaultOf m = if List.exists (fn d => d = m) (#defaults c) then \" default\" else \"\"",
          "fun defaultOf m = \"\"", [holes ^ "class-default", "hs/iface/fingerprints/default"]),
     one ("HU13", "units", "H2: an instance found is read without whether the reading module's imports reach it: an import " ^
                   "on the way given or taken moves neither a default nor a refusal (5.4; build-cache-issues.md, issue 26)",
          "infer.sml", "h = \"\" orelse (HsUsage.read (HsUsage.Reaches {from = h, to = #home i}); !reaches (h, #home i))",
          "h = \"\" orelse !reaches (h, #home i)", [holes ^ "instance-chain", holes ^ "instance-chain-refused"]),
     rhc ("HU14", "units", "H8: a unit's key without whether its member is literate: the same text read literate takes the " ^
                   "plain reading's entry (build-cache-issues.md, issue 27)",
          "driver.sml", "G.keyed (#id f ^ (if HsLiterate.isLiterate (#file f) then \" literate\" else \"\"), ",
          "G.keyed (#id f, ", [holes ^ "literate"]),
     rhc ("HU15", "units", "a module's header kept without whether its text is literate: the same text read literate takes " ^
                   "the plain reading's name and imports (build-cache-issues.md, issue 27)",
          "graph.sml", "^ (if HsLiterate.isLiterate file then \" literate\" else \"\")", "^ \"\"", [holes ^ "literate"]),
     rhc ("HU16", "units", "a program's groups numbered on from where the group before them ended: a unit made after one " ^
                   "taken is other Core than a build without the store makes, and a comment makes the link compiled again " ^
                   "(build-cache-issues.md, issue 30)",
          "names.sml", "else HsInfer.numberFrom (programSlot members)", "else HsInfer.renumber unitCounters",
          [holes ^ "fresh-names"]),
     (* issue 37's A and B (build-cache-issues.md): a hit in two phases,
        and one by the units before; each a wrong hit they would make *)
     rhc ("HU17", "units",
          "equivalent: an import's digest by its exports' keys alone, not each one's parent and sort. Not seen by any " ^
          "program: what an import's list selects of a type's or class's constructors, fields and methods is an item's read " ^
          "(HsUsage.Item), which the second phase asks of the units before, and what an export list's T(..) gives of those " ^
          "in scope moves T's fingerprint, its constructors, fields or methods, which it asks too (hs/units/holes/a-methods, " ^
          "two classes' methods swapped)",
          "driver.sml", "k ^ \" \" ^ sortText sort ^ \" \" ^ (case parent of SOME p => HsModules.key p | NONE => \"\")", "k",
          []),
     rhc ("HU18", "units", "A: the digests of the modules an entry names, not whether those are the modules imported now: " ^
                   "an import that comes to name the program's own module in place of the library's keeps its scope",
          "driver.sml", "val same = not askAll andalso kept = scopes ()",
          "val same = not askAll andalso " ^
          "List.all (fn (k, v) => digestIn installed (String.extract (k, size scopePrefix, NONE)) = v) kept",
          [holes ^ "a-shadow"]),
     rhc ("HU19", "units", "A: a name's entities as they were, their fingerprints with them: an operator's fixity moved " ^
                   "where it is re-exported is not seen",
          "driver.sml", "SOME (HsUsage.Name _) => refreshed (own, fn k => M.find (prints, k)) v", "SOME (HsUsage.Name _) => v",
          [holes ^ "a-fixity"]),
     rhc ("HU20", "units", "A: a read of the units before, an instance's or a chain of imports', as it was where the scopes " ^
                   "are: an instance given or taken on the way moves no default",
          "driver.sml", "| SOME r => answerIn installed r", "| SOME r => v",
          [holes ^ "instance-chain", holes ^ "h2-default"]),
     {id = "HU22", stage = "units",
      note = "B: the digest of the units before asked before the lint's level: an entry checked at level 0 " ^
             "taken by a compile at level 2",
      edits = [{file = "lib/compiler/driver/sectionedstore.sml",
                old = "    if l < want then\n" ^
                      "      S.Refused (\"checked at a lower lint level (\" ^ Int.toString l ^ \")\")\n" ^
                      "    else\n" ^
                      "      let\n" ^
                      "        val relevantUsages =\n" ^
                      "          if b <> \"\" andalso prior () = SOME b then\n" ^
                      "            List.filter (fn (k, _) => not (String.isPrefix \"dep \" k)) usages\n" ^
                      "          else usages",
                new = "    if b <> \"\" andalso prior () = SOME b then S.Stands\n" ^
                      "    else if l < want then\n" ^
                      "      S.Refused (\"checked at a lower lint level (\" ^ Int.toString l ^ \")\")\n" ^
                      "    else\n" ^
                      "      let\n" ^
                      "        val relevantUsages = usages"}],
      caughtBy = ["hs/units/configs", "hs/units/store"]},
     rhc ("HU23", "units",
          "equivalent: the digest of the units before by their names and keys alone, not their entries. Not seen by any " ^
          "program: an entry of a key is what its compile makes of the texts its key holds after the units before it, whose " ^
          "keys the digest holds too, the same at every compile of a configuration; two entries of one key differ where " ^
          "one was checked at level 2 and the other below, by HsLint's part and the level, which no usage of a unit after " ^
          "reads",
          "driver.sml", "SOME (RhcStore.priorNext (p, (#name u, #key u, s)))",
          "SOME (RhcStore.priorNext (p, (#name u, #key u, \"\")))", []),
     {id = "HU24", stage = "units",
      note = "B: a unit before that this compile made, and has not kept, counted as the entry it was: an " ^
             "import's exports moved, the unit after it taken",
      edits = [{file = "lib/compiler/driver/sectionedstore.sml",
                old = "        val relevantUsages =\n" ^
                      "          if b <> \"\" andalso prior () = SOME b then\n" ^
                      "            List.filter (fn (k, _) => not (String.isPrefix \"dep \" k)) usages\n" ^
                      "          else usages",
                new = "        val relevantUsages =\n" ^
                      "          if b <> \"\" andalso (case prior () of SOME x => x = b | NONE => true) then []\n" ^
                      "          else usages"}],
      caughtBy = [holes ^ "a-exports", holes ^ "h1-name"]},
     one ("HU26", "units", "a value's type in its unit's interface as the checker numbered its variables, not named by " ^
                   "place: a unit that imports it, taken after the unit grew a value before it, is other Core than compiling " ^
                   "it gives (issue 40)",
          "desugar.sml", "SOME (Core.Import (x, C.canonicalTy t))", "SOME (Core.Import (x, t))",
          ["hs/units/verify-order"]),
     one ("HU27", "units", "a type's variables kept as the checker numbered them or its source wrote them, not named " ^
                   "again by place (issue 40)",
          "desugar_core.sml", "val b = \"t\" ^ Int.toString (!k) in", "val b = a in",
          ["hs/units/verify-order"]),
     one ("HU28", "units", "a type's declaration with its parameters as its source wrote them: a unit that copies it, taken " ^
                   "after the parameter was renamed, is other Core than compiling it gives (issue 40)",
          "desugar.sml", "in C.declare d; types := C.canonicalDecl d :: !types end", "in C.declare d; types := d :: !types end",
          ["hs/units/verify-order"]),
     rhc ("HU29", "units", "an instance read without the module that declares it: one moved to a module the reading " ^
                   "module's imports do not reach, the same, leaves the unit taken (issue 41)",
          "iface.sml", "id ^ \" in \" ^ home ^ \"=\" ^ getOpt (fingerprint id, \"?\")", "id ^ \"=\" ^ getOpt (fingerprint id, \"?\")",
          [holes ^ "instance-moved"]),
     (* a module's language (the haskell2010 roadmap's M4; tests/hs/language) *)
     one ("HG01", "language", "the 98 rule dropped: a module of Haskell 98 reads every name of its header, and refuses one " ^
                   "rhc does not know, which it must leave unread (the haskell2010 roadmap's D6)",
          "language.sml", "if e = Haskell98 then ([], NONE, []) else List.foldl one ([], NONE, []) names",
          "List.foldl one ([], NONE, []) names", ["hs/language/cases/npk-98rule"]),
     rhc ("HG02", "units", "a unit's key without its members' languages: a unit made under one setting is taken under " ^
                   "another of the same texts (the haskell2010 roadmap's D9)",
          "driver.sml", ", HsLanguage.key (#language f))", ", \"\")", ["hs/language/edits/p09-cmdline"]),
     rhc ("HG03", "units", "a module's text after CPP hashed by its file's stat: an edit of a file it includes leaves its " ^
                   "unit taken (the haskell2010 roadmap's M20)",
          "driver.sml", "SOME m => if String.isSuffix \" cpp\" mode then", "SOME m => if false then",
          ["hs/language/edits/p11-cpp"])]
end
