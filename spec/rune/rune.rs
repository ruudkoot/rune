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
(* files changes.  A reading's first body line `engine WORD` is the form  *)
(* the engine takes (docs/spec.md, `reading`).                            *)
(* ===================================================================== *)

spec Rune extends SML97

(* --------------------------------------------------------------------- *)
(* Chapter 8: a program is a batch                                         *)
(* --------------------------------------------------------------------- *)

reading 8.batch replaces 8.interactive "a batch program stops at the first failing top-level declaration"
  engine stop
  Chapter 8 regards every program as interactive (reading 8.interactive of
  programs.rs: rules 187 and 188 skip a topdec that fails to elaborate or
  whose evaluation raises an exception and go on with the rest).  A batch
  compiler reads the program as a whole: the first topdec that fails to
  elaborate rejects the program (exit 2 with the error), and an uncaught
  exception terminates it with the state then in force (exit 1).  This is
  Rune's behaviour (docs/language.md, the Programs row of the deviations) and
  HaMLet's in batch mode, and what the oracle compares against.  Rules
  187-189 still run from their text: the engine stops when rule 187's
  negated premise holds or a packet reaches rule 188, instead of
  continuing with the recursive premise.

(* --------------------------------------------------------------------- *)
(* Rule 126: a val rec rebinds a constructor                              *)
(* --------------------------------------------------------------------- *)

reading 126.rebind "a val rec whose pattern is a constructor rebinds it as a variable"
  engine variable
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
  fail by rule 126 as written.

(* --------------------------------------------------------------------- *)
(* 2.2: the width of int and word                                          *)
(* --------------------------------------------------------------------- *)

reading int.width "int and word are 63 bits wide"
  engine 63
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
(* Figure 27: ~ at word                                                    *)
(* --------------------------------------------------------------------- *)

reading E.negation replaces E.negation "~ is overloaded on num"
  Figure 27 types ~ at realint; Rune and the Basis Library extend it to word
  (Word.~, two's complement: 0 - w modulo 2^63), so the entry below replaces
  the sml97 layer's VE0 ~ |-> realint -> realint by one at num
  (ty.overload.default_wordneg).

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

(* --------------------------------------------------------------------- *)
(* The other readings Rune takes otherwise (M10, docs/plans/specification.md),
   each filed in core.rs as the sml97 reading with Rune's alternative in its
   text, to be replaced here:
   - 4.11.records: the book's program context closes a flexible record at the
     end of the top-level declaration; Rune resolves a generalised row by the
     later uses of the binding (ty.record.flex_program).
   - 4.4.closed (the roadmap's 4.4.scoped): the type function of a typbind or
     datbind is closed, the 1990 Definition's sentence, which Rune and HaMLet
     keep as a restriction and the sml97 layer already follows; this layer
     declares it as Rune's own. *)
