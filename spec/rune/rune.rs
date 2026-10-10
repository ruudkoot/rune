(* ===================================================================== *)
(* runespec: the Rune layer -- the readings Rune takes where the book or  *)
(* the SML97 layer reads otherwise (docs/plans/specification.md, D12 and  *)
(* M10; docs/language.md, the Deviations table; docs/spec.md, Layers).    *)
(* A layer over spec/sml97: loaded after core.rs, modules.rs and          *)
(* programs.rs, it replaces readings and adds nothing else yet.  The      *)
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
(* The other readings Rune takes otherwise (M10, docs/plans/specification.md),
   each filed in core.rs as the sml97 reading with Rune's alternative in its
   text, to be replaced here when the Basis (M7) supplies what they need:
   - E.negation: ~ is overloaded on realint in Figure 27; Rune and the Basis
     Library extend its class to word (Word.~, two's complement), so the
     `basis overloading` entry VE0 ~ |-> realint -> realint is replaced by one
     at num (ty.overload.default_wordneg).
   - 4.11.records: the book's program context closes a flexible record at the
     end of the top-level declaration; Rune resolves a generalised row by the
     later uses of the binding (ty.record.flex_program).
   - 4.4.closed (the roadmap's 4.4.scoped): the type function of a typbind or
     datbind is closed, the 1990 Definition's sentence, which Rune and HaMLet
     keep as a restriction and the sml97 layer already follows; this layer
     declares it as Rune's own.
   - The overloading classes of Appendix E extended by the Basis Library: Int
     with Int64 and IntInf, Real with Real32, String and Char with the wide
     ones, as `basis overloading` entries (class Int >= {int, Int64.int,
     IntInf.int} ...), which reading E.scon then applies to constants
     (ty.overload.literal_intinf, lex.int64_literals, ty.overload.literal_real32,
     ty.overload.literal_wide). *)
