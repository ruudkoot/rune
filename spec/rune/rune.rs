(* ===================================================================== *)
(* runespec: the Rune layer -- the readings Rune takes where the book or  *)
(* the SML97 layer reads otherwise (docs/plans/specification.md, D12 and  *)
(* M10; docs/language.md, the Deviations table; docs/spec.md, Layers).    *)
(* A layer over spec/sml97: loaded after core.rs, modules.rs and          *)
(* programs.rs, it replaces readings and adds the basis entries of the    *)
(* types Rune's compiler knows (Int64.int, Word64.word).  The             *)
(* oracle of tests/spec/oracle-runespec.sh runs                           *)
(*   bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs spec/rune/rune.rs PROG.sml --oracle *)
(* and `--layers` prints what this file replaces; nothing in the sml97    *)
(* files changes.  A reading's leading lines `engine WORD`, `section`,    *)
(* `programs` and `book` are the form the engine takes, the book's        *)
(* section, the programs that show the reading and (for a reading this   *)
(* layer adds) the book's own position (docs/spec.md, `reading`);         *)
(* `--deviations` writes docs/generated/spec/deviations.md from them, the  *)
(* table scripts/check-docs.sh holds docs/language.md to (M10;            *)
(* spec/notes/M10-deviations.md names every reading with its source).     *)
(* ===================================================================== *)

spec Rune extends SML97

(* --------------------------------------------------------------------- *)
(* Chapter 8: a program is a batch                                         *)
(* --------------------------------------------------------------------- *)

reading 8.batch replaces 8.interactive "a batch program is elaborated as a whole before any of it runs; the first failing top-level declaration rejects it"
  engine stop
  section Chapter 8
  programs defects/minor_program_semicolon, defects/minor_infix_after_failure, defects/minor_datbind_free_tyvar
  Chapter 8 regards every program as interactive (reading 8.interactive of
  programs.rs: rules 187 and 188 skip a topdec that fails to elaborate or
  whose evaluation raises an exception and go on with the rest).  A batch
  compiler reads the program as a whole: every top-level declaration is
  elaborated before any is evaluated, so a program one of whose declarations
  fails to elaborate is rejected (exit 2 with the error) and prints nothing,
  whatever came before the failure (`val () = print "one\n"; val bad = true
  + 1;` prints nothing: the corpus's minor_program_semicolon), and an uncaught
  exception terminates the program with the state then in force (exit 1).
  This is Rune's behaviour (docs/language.md, the Programs row of the
  deviations) and HaMLet's in batch mode, and what the oracle compares
  against.  Rules 187-189 still run from their text: the driver elaborates
  the topdecs first by rules 87-89 and hands the Programs rules the
  derivation of each |-STAT premise it already has (specmain.sml, the memo),
  and the engine stops when a packet reaches rule 188 instead of continuing
  with the recursive premise.  The infix directives of a rejected program
  are of no consequence, since nothing after a rejection runs (Section 8's
  item in the corpus, minor_infix_after_failure, where the sml97 layer keeps
  them in force).

reading 8.declarations replaces 8.chain "every top-level declaration is a topdec of its own, with or without a semicolon after it"
  engine single
  section Chapter 8 (Figure 8)
  programs defects/minor_functor_principal, defects/minor_topdec_sequence_tyvars, defects/pedantic_rule187_extension
  (Figure 8 chains the declarations between two semicolons into one topdec,
  reading 8.chain of the sml97 layer, HaMLet's reading too: rules 87-89
  check tyvars B'' = {} on the chain once its later members have run, and
  rule 187 fails the chain as a whole.)  Rune's parser reads a program as
  a list of declarations in which the semicolon is optional and binds
  nothing: each declaration is elaborated as a top-level declaration of its
  own, and its free type variables are checked when it ends (rule 87;
  Rune's `checkClosed` after every declaration), before any later
  declaration can determine them.  So `functor F () = struct val id = (fn
  x => x) (fn x => x) end` is rejected at the functor (toplevel-free-tyvar,
  reading 87.free) whatever follows, where the chain reading fails at the
  second application (the corpus's minor_functor_principal, Rossberg's
  principality item); `exception E of 'a exception E of int` is rejected
  at the first E (and, before any rule, by reading 2.9.exn-tyvars); and in
  `val w = ~ 0w1 val s = "yes";` a failing `val w` leaves `val s` its own
  topdec (pedantic_rule187_extension, which prints yes under the layer's
  E.negation either way).  The engine keeps every member of a chain a
  program-level topdec under this reading (specmain.sml, chains) and nests
  the chain under the book's.

(* --------------------------------------------------------------------- *)
(* Rule 126: a val rec rebinds a constructor                              *)
(* --------------------------------------------------------------------- *)

reading 126.rebind "a val rec whose pattern is a constructor rebinds it as a variable"
  engine variable
  section rule 126 (rule 26)
  programs dec.fun.clauses_astra-function-clause-constructor-shadow, exp.fn_astra-constructor-scope, defects/minor_valrec_constructor
  (Rule 126 as written evaluates the valbind in E, the environment before
  the binding, so a vid that is a constructor in E keeps that status in the
  patterns and `fun A ...` with A a constructor in scope raises Bind; the
  sml97 layer reads it so, as HaMLet does.)  Rune reads the patterns of a
  val rec as binding their identifiers as variables, as C + VE does in rule
  26 statically: the valbind is evaluated in E + {vid |-> ((), v)} for every
  vid its patterns bind, so rule 135 binds A and rule 136 does not apply;
  Rec VE then ties the closures.  The programs
  dec.fun.clauses_astra-function-clause-constructor-shadow and
  exp.fn_astra-constructor-scope of tests/lang pass under this reading and
  fail by rule 126 as written (Rossberg, Section 4.10, the item on rule 26:
  "most implementations do not implement the 'correct' dynamic semantics").

(* --------------------------------------------------------------------- *)
(* 2.2: the width of int and word                                          *)
(* --------------------------------------------------------------------- *)

reading int.width "int and word are 63 bits wide"
  engine 63
  section 2.2 (Appendix E.1)
  programs basis.int_ops, lex.int_literals, lex.word_literals, rt.overflow_checked
  Restated from the sml97 layer, which already takes Rune's width as its
  default: an int is in [~2^62, 2^62 - 1], an operation whose result is
  outside the range raises Overflow, and a word is in [0, 2^63 - 1] with
  arithmetic modulo 2^63; runespec computes them as IntInf whatever the
  width of the host's int.  HaMLet's width is its host's (SML/NJ's 63-bit
  or 31-bit int, MLton's 64), so a differential run on literals at the
  edge of the range compares against this reading, not the book's.

(* --------------------------------------------------------------------- *)
(* Appendix E: the Basis Library extends the overloading classes          *)
(* --------------------------------------------------------------------- *)

reading E.classes "the library may extend an overloading class"
  engine extend
  section Appendix E.1
  programs basis.time_arithmetic, ty.overload.literal_intinf, ty.overload.literal_real32, lex.int64_literals
  book Appendix E.1 fixes the classes Int, Real, Word, String and Char to the book's types (Int = {int}), as HaMLet's StaticLibrary does; an integer constant is of type int alone
  (Appendix E.1 fixes the classes Int, Real, Word, String and Char to the
  book's types; the Basis Library has more types of each kind.)  Rune's
  library declares `_overload kind Strid [bits | via f]` (docs/language.md,
  `_overload`): the type Strid.kind joins the basic class of its kind, and
  the composite classes follow; the overloaded identifiers of Figure 27 are
  then overloaded at it too, with the structure's own values as their
  meaning (the library binds + at Int8.int to Int8.+ by its own code).  The
  constants of the type: `bits N` says a constant of the kind at the type is
  checked against N bits at the end of the top-level declaration (reading
  E.scon; Rune's compile-time check), `via f` that the constant's text is
  read by the library's function f : string -> Strid.kind where the
  declaration is evaluated (IntInf, Real32 and the wide types).  Int64.int
  and Word64.word, which Rune's compiler knows without a declaration, are
  the entries below: 64 bits.  The oracle extends the engine's class table
  where the declaration stands, between the top-level declarations before
  and after it; a program may not declare one (`--allow-prim` is the
  library's).

(* --------------------------------------------------------------------- *)
(* Appendix E: where overloading is resolved                               *)
(* --------------------------------------------------------------------- *)

reading E.topdec replaces E.default "overloading is resolved at the end of the top-level declaration"
  engine topdec
  section Appendix E
  programs defects/minor_strdec_overload_context, defects/minor_local_overload_context, ty.overload.default_int
  (Appendix E bounds the context above: no larger than the smallest
  enclosing structure-level declaration; it names no lower bound, and
  Rossberg's item asks for one.  The sml97 layer's E.default takes HaMLet's
  bound, the innermost value declaration the overloaded identifier or
  constant occurs in: `fun double x = x + x` fixes + at int when the
  declaration ends, so `val y = double 2.0` after it fails wherever the two
  stand.)  Rune resolves an overloaded identifier or constant by everything
  in the enclosing top-level declaration and defaults what is still open
  when it ends: the structure declaration `structure X = struct fun double x
  = x + x val y = double 2.0 end` and the `local` of the two corpus programs
  are accepted, + at real; at top level the two declarations are two
  top-level declarations (the `level` line of the parsing section, HaMLet's
  and Rune's reading of Figure 8), so there `fun double` ends before `val y`
  and both oracles reject.  The default types are E.default's.  The engine
  defaults the overloaded variables of the declaration's environment and of
  the constants it typed when the top-level declaration settles
  (specmain.sml, settle), and nowhere earlier.

(* --------------------------------------------------------------------- *)
(* Figure 27: ~ at word                                                    *)
(* --------------------------------------------------------------------- *)

reading E.negation replaces E.negation "~ is overloaded on num"
  section Figure 27
  programs ty.overload.default_wordneg, defects/pedantic_rule187_extension
  Figure 27 types ~ at realint; Rune and the Basis Library extend it to word
  (Word.~, two's complement: 0 - w modulo 2^63), so the entry below replaces
  the sml97 layer's VE0 ~ |-> realint -> realint by one at num
  (ty.overload.default_wordneg).  HaMLet does the same (StaticLibrary.sml
  gives ~ the scheme num -> num), against Figure 27: this is a reading
  against the book, not against HaMLet.

(* --------------------------------------------------------------------- *)
(* 4.11: flexible records are closed by the program                        *)
(* --------------------------------------------------------------------- *)

reading 4.11.program replaces 4.11.records "flexible records are closed by the end of the program; a generalised one is resolved by its uses"
  engine program
  section 4.11, item 1
  programs ty.record.flex_program, ty.record.flex_resolved, err.flex_unresolved, defects/minor_flexrecord_context
  (4.11 item 1 asks the program context to determine the domain of a
  flexible record's row and leaves the extent of the context open; Rossberg
  asks that it reach at least the innermost value declaration.  The sml97
  layer's 4.11.records closes a row at the end of the top-level declaration,
  HaMLet's and Rossberg's lower bound.)  Rune's context is the program: the
  labels of a flexible record pattern (`{a, ...}`) or selector (`#a`) must
  be determined by the end of the program, so a row left open by a top-level
  declaration (`val g = ref (fn {x = (), ...} => ())`) is closed by a later
  one and is not a free type variable of the basis for rules 87 and 89; a
  row still open when the program ends is an error at the pattern row
  ("unresolved flexible record", err.flex_unresolved).  A flexible record
  generalised by rule 15 (`fun getX r = #x r`) is resolved by any of its
  uses: the uses share one label set, fixed by the first use a closed record
  determines (`getX {x = 1, y = 2}` then `getX {x = "s"}` is a record label
  mismatch), and the types of the labels a use did not mention are that
  use's own (`getX {x = 1, y = 2}` and `getX {x = "s", y = 3.0}` are both
  accepted: ty.record.flex_program).  The engine generalises an open row with
  its group, a variable of its own that the instances of the row share and
  that the first closing use binds to the label set (specunify.sml, the row
  groups; Rune's flexgroup, src/elab/types.sml); the end of the program
  checks every row rule 38 left open.

(* --------------------------------------------------------------------- *)
(* 4.4 and 2.9: the type variables of a type, datatype or exception        *)
(* binding                                                                 *)
(* --------------------------------------------------------------------- *)

reading 4.4.scoped replaces 4.4.closed "a typbind or datbind may mention a type variable scoped by an enclosing value declaration"
  engine scoped
  section 4.4 (2.9, 4.6)
  programs dec.datatype_free-tyvar, ty.tyvar.explicit_scoping, err.tyvar_unbound_type, defects/minor_datbind_free_tyvar
  (The 1990 Definition required the type function of a typbind or datbind
  to be closed; the 1997 revision deleted the sentence, and Rossberg's
  Section 2.9 item restores it as a syntactic restriction over the tyvarseq
  alone, which HaMLet checks and the sml97 layer's restriction 4.4.closed
  states: `type t = 'a list` is rejected, and so is `datatype box = Box of
  'a` inside `fun 'a wrap (x : 'a) = ...`.)  Rune admits as well a type
  variable implicitly scoped at an enclosing value declaration (4.6), the
  way rule 20 admits `exception E of 'a` there: the datatype's type function
  is closed under the scoped variable, which is a parameter of the enclosing
  function's type (dec.datatype_free-tyvar, ty.tyvar.explicit_scoping).  The
  top-level case is rejected under both forms (err.tyvar_unbound_type,
  minor_datbind_free_tyvar).

reading 2.9.exn-tyvars "the type variables of an exception binding are scoped by an enclosing value declaration, or the binding is rejected"
  engine bound
  section 2.9 (rule 20, rule 87)
  programs defects/minor_topdec_sequence_tyvars, ty.tyvar.explicit_scoping
  book rule 20 admits a free type variable in an exception binding (exception E of 'a) and rule 87 rejects the declaration at top level as a free type variable of the basis; HaMLet reads a chain of declarations without a semicolon as one strdec and checks rule 87 once, so a second `exception E of int` hides the first and the pair is accepted
  Rune checks the type variables of an exbind as it checks a datbind's
  (4.4.scoped): a variable not scoped by an enclosing value declaration is
  an unbound type variable, rejected where the binding stands (kind
  unbound-tyvar), before any rule applies and whether or not a later
  declaration hides the exception (the corpus's
  minor_topdec_sequence_tyvars: `exception E of 'a exception E of int` is
  rejected at the first E; the sml97 layer rejects it by rule 87 at the end
  of the first topdec of the chain, kind toplevel-free-tyvar, and HaMLet
  accepts the pair).  Inside a function with a scoped 'a, `exception Boxed
  of 'a` is admitted as rule 20 admits it (ty.tyvar.explicit_scoping).

(* --------------------------------------------------------------------- *)
(* 4.11: two exception constructors are the same when their names are     *)
(* --------------------------------------------------------------------- *)

reading 4.11.exn-names replaces 4.11.exn-syntactic "an exception constructor pattern is known by its exception name: an alias is redundant after the original"
  engine names
  section 4.11, item 2
  programs defects/minor_warnings_exception_alias
  (4.11 item 2 asks that the rules of every match be irredundant; Rossberg's
  item notes that equality of exception constructors is not syntactic (they
  may be aliased) and asks the book to say that only syntactic equivalence
  counts: the sml97 layer's 4.11.exn-syntactic compares exception
  constructor patterns by their long identifiers, as HaMLet does.)  Rune
  compares them by the exception they denote: `exception F = E` gives F the
  exception name of E (rule 21, dynamically rule 139), so in `case e of E =>
  1 | F => 2 | _ => 0` the rule over F matches nothing the rule over E did
  not and is reported redundant ("redundant match rule" at F; the corpus's
  minor_warnings_exception_alias, which the book's wording asks for).  The
  static objects carry no exception names, so the engine keeps the aliases
  a program declares (an exbind vid = longvid, rule 31) and compares
  constructors by their root (specexhaust.sml); an alias through a functor
  parameter or a signature is not followed.

(* What Rune's compiler has built in beside the book's B0 (src/elab/env.sml, the initial environment), which lib/basis
   assumes before it declares anything: the type constructors array and vector, the types `_prim "int64"`, `_prim
   "word64"`, `_prim "bytearray"` and `_prim "realarray"` (the parser names them _int64, _word64, _bytearray and
   _realarray), the values ! and <>, and the exceptions of General, which core.rs's second basis block holds with
   option and order for the Core prelude.  An array admits equality whatever its elements, as a reference does. *)
basis static
  tyname array     : 1 equality
  tyname vector    : 1 equality
  tyname int64     : 0 equality
  tyname word64    : 0 equality
  tyname bytearray : 0 equality
  tyname realarray : 0 equality
  TE0 array      |-> (array, {})
  TE0 vector     |-> (vector, {})
  TE0 _int64     |-> (int64, {})
  TE0 _word64    |-> (word64, {})
  TE0 _bytearray |-> (bytearray, {})
  TE0 _realarray |-> (realarray, {})
  VE0 !   |-> (forall 'a. 'a ref -> 'a, #v)
  VE0 <>  |-> (forall ''a. ''a * ''a -> bool, #v)        infix 4

basis dynamic
  TE0 array      |-> {}
  TE0 vector     |-> {}
  TE0 _int64     |-> {}
  TE0 _word64    |-> {}
  TE0 _bytearray |-> {}
  TE0 _realarray |-> {}
  VE0 !   |-> (!, #v)
  VE0 <>  |-> (<>, #v)
  APPLY(!, a) = s(a)                                                          (* the contents of the address: reading 101.state *)
  APPLY(<>, {1 |-> v1, 2 |-> v2}) = false   if v1 and v2 are identical values
  APPLY(<>, {1 |-> v1, 2 |-> v2}) = true    otherwise

basis overloading                                 (* Appendix E extended: the compiler's own 64-bit types; the library adds the rest by _overload *)
  class Int     >= {int, int64}
  class Word    >= {word, word64}
  VE0 ~      |-> num -> num                                                   (* reading E.negation *)
  VE0 /      |-> Real * Real -> Real             infix 7                      (* the class Real, which Real32.real joins (reading E.classes); the book's `real` is its one member *)
  APPLY(~, v) = -v                                                            (* two's complement at word *)

