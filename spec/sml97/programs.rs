(* ===================================================================== *)
(* runespec: The Definition of Standard ML (Revised), 1997 -- Programs.   *)
(*                                                                       *)
(* spec SML97.Programs: Chapter 8, rules 187-189, in the form core.rs    *)
(* uses.  Load after core.rs and modules.rs: a program is executed by    *)
(* elaborating (Chapter 5) and evaluating (Chapter 7) each top-level     *)
(* declaration in turn.                                                  *)
(*                                                                       *)
(* Conventions of this file, beyond core.rs's:                           *)
(*   - B_STAT and B_DYN are the book's B with the subscripts STAT and    *)
(*     DYN; B_STAT^(1) its superscript (1).  |-STAT and |-DYN are the    *)
(*     turnstiles of elaboration and evaluation; |- alone is execution.  *)
(*   - `=/=>` is the book's crossed arrow: the non-elaboration of a       *)
(*     topdec, a negative premise (there is no B' with B |-STAT topdec   *)
(*     => B').                                                           *)
(*   - The state is written explicitly in these rules, as the book       *)
(*     writes it; the exception convention does not apply to them.       *)
(* ===================================================================== *)

spec SML97.Programs

(* --------------------------------------------------------------------- *)
(* 8  Programs                                                             *)
(* --------------------------------------------------------------------- *)

grammar                                           (* Chapter 8: the phrase class Program *)
  program ::= topdec ; <program>
  (* A core language program is one parsed with topdec ::= strdec and strdec ::= dec. *)

semantics programs

objects                                           (* Chapter 8: the static basis of Figure 11 and the dynamic basis of Figure 14 are renamed, and a basis is their pair *)
  StaticBasis B_STAT                              (* the Basis of the static semantics of Modules *)
  DynamicBasis B_DYN                              (* the Basis of the dynamic semantics of Modules *)
  Basis B         = B_STAT, B_DYN                 "StaticBasis x DynamicBasis"

metavars
  B_STAT : StaticBasis   B_DYN : DynamicBasis

define B_STAT of B, B_DYN of B : StaticBasis, DynamicBasis   (* projection, as 4.3 *)
  where B_STAT of (B_STAT, B_DYN) = B_STAT
    and B_DYN of (B_STAT, B_DYN) = B_DYN
define B (+) (B_STAT', B_DYN') : Basis                        (* modification: the static basis by (+) of 5.1, the dynamic one by + of 7.2 *)
  where (B_STAT, B_DYN) (+) (B_STAT', B_DYN') = (B_STAT (+) B_STAT', B_DYN + B_DYN')

(* The execution of a program: s, B |- program => B', s' reads "starting in basis B with state s, the execution of program
   results in the basis B' and the state s'".  Executing a program never results in an exception: an uncaught packet
   leaves the basis as it was and keeps the state in force when it was raised.  The book regards all programs as
   interactive: a topdec that fails to elaborate or raises an exception is skipped and the next is executed (reading
   8.interactive); the Rune layer reads a program as a batch (8.batch).  Parse errors are left to the implementation. *)

judgement s, B |- program => B', s'   "Programs"   (* the state explicit; not under the conventions *)

rule 187 "failing elaboration"
  B_STAT of B |-STAT topdec =/=>      <s, B |- program => B', s'>
  -------------------------------------------------------------------
  s, B |- topdec ; <program> => B <'>, s <'>
  comment "A failing elaboration has no effect whatever: the rest of the program runs in the same basis and state."

rule 188 "evaluation raising an exception"
  B_STAT of B |-STAT topdec => B_STAT^(1)      s, B_DYN of B |-DYN topdec => p, s'      <s', B |- program => B', s''>
  ----------------------------------------------------------------------------------------------------------------------
  s, B |- topdec ; <program> => B <'>, s' <'>
  comment "An uncaught exception nullifies the change in the static basis but not the side effects on the state made before it was raised."

rule 189 "success"
  B_STAT of B |-STAT topdec => B_STAT^(1)      s, B_DYN of B |-DYN topdec => B_DYN^(1), s'
  B' = B (+) (B_STAT^(1), B_DYN^(1))      <s', B' |- program => B'', s''>
  ----------------------------------------------------------------------------------------------------------------------
  s, B |- topdec ; <program> => B' <'>, s' <'>
  comment "Elaboration then evaluation; both results enter the basis for the rest of the program."

(* Appendix A, Figure 18: the derived form of top-level expressions. *)
derived program  exp ; <program>                            ==> val it = exp ; <program>

(* --------------------------------------------------------------------- *)
(* execution                                                               *)
(* --------------------------------------------------------------------- *)

execution
  mode s, B |- program => B', s'     : in in in out out
  (* rule 187's negative premise: the elaboration of topdec in B_STAT of B is attempted (its first derivation, as every
     |-STAT and |-DYN premise of these rules takes) and the rule applies when there is none; rules 187-189 are tried in
     order and share the elaboration, so a successful elaboration excludes 187 and a packet excludes 189 *)
  premise  B' = B (+) (B_STAT^(1), B_DYN^(1))   function

(* --------------------------------------------------------------------- *)
(* reading                                                                 *)
(* --------------------------------------------------------------------- *)

reading 8.interactive "a program is interactive: a failing top-level declaration is skipped"
  engine continue
  Chapter 8 regards every program as interactive: rules 187 and 188 skip a
  topdec that fails to elaborate or whose evaluation raises an exception and
  go on with the rest in the unchanged basis (the state as it was when the
  packet was raised), leaving to implementers how the inclusion of files
  affects the bases.  The engine runs rules 187-189 as written: a topdec
  that does not elaborate is reported on standard error as an error line and
  the next is executed; an uncaught exception is reported as the runtime
  would and the next is executed; the program's exit status is that of a
  program that ran.  The Rune layer (spec/rune/rune.rs) replaces this reading
  by 8.batch: a batch compiler reads the program as a whole, and the first
  failure ends it.

reading 8.chain "top-level declarations without a semicolon between them are one topdec"
  engine chain
  (Figure 8: topdec ::= strdec <topdec>, and a program is topdec ; <program>:
  the declarations between two semicolons form one topdec, a chain, which
  rules 87-89 elaborate member by member and rule 187 fails or passes as a
  whole; the `level` line of the parsing section makes every member a
  strdec of its own, so each still settles on its own: readings E.default
  and 4.11.records at the end of the member.)  The checks of rules 87 and
  89, tyvars B'' = {}, are side conditions after the chain's premise, so a
  type variable a member leaves free that a later member of the chain
  determines passes them, and the sum of the chain hides what a later member
  rebinds: `exception E of 'a exception E of int` is accepted (the second E
  hides the first in B''), and `functor F () = struct val id = (fn x => x)
  (fn x => x) end structure A = F () structure B = F () val _ = A.id 3 val
  _ = B.id true` fails at `B.id true` (int against bool) rather than at the
  functor, which is HaMLet's reading of both (the corpus's
  minor_topdec_sequence_tyvars and minor_functor_principal).  The other
  reading, Rune's: every top-level declaration is a topdec of its own, with
  or without a semicolon after it; the Rune layer replaces this reading by
  8.declarations.

(* ===================================================================== *)
(* Census: rules 187-189 (3 texts, 6 instances); judgements 1; grammar    *)
(* 1 phrase class, 1 production; defines 2, builtin 0; readings 2          *)
(* (8.interactive and 8.chain, which the Rune layer replaces by 8.batch   *)
(* and 8.declarations); derived forms 1.                                   *)
(* ===================================================================== *)
