(* Abstract syntax trees for Prolog terms and source files.

   Lists are represented canonically as `Atom ("[]", span)` and
   `Compound (".", [head, tail], span)`, and curly-bracketed terms as
   `Compound ("{}", [inner], span)`, keeping sugar and canonical syntax
   identical across parsing, analysis, and printing.

   Area: Compiler and languages *)
signature PL_AST =
sig
  (* A parsed Prolog term carrying its source span. *)
  datatype term =
      Var of string * PlSource.span                        (* named logic variable *)
    | Anon of PlSource.span                                (* anonymous variable `_` *)
    | Atom of string * PlSource.span                       (* atom *)
    | Int of IntInf.int * PlSource.span                    (* arbitrary-precision integer *)
    | Float of real * PlSource.span                        (* IEEE-754 binary64 float *)
    | Rat of (IntInf.int * IntInf.int) * PlSource.span     (* SWI-7 rational `(num, den)` *)
    | String of string * PlSource.span                     (* SWI-7 atomic string *)
    | Compound of string * term list * PlSource.span       (* compound term `f(t1, ..., tn)` *)
    | Dict of term * (string * term) list * PlSource.span  (* SWI-7 dict `Tag{k1:v1, ...}` *)

  (* A top-level item read from a Prolog source file. *)
  datatype program_item =
      Directive of term * PlSource.span  (* `:- Goal.` directive with unwrapped `Goal` *)
    | Clause of term * PlSource.span     (* fact, rule `H :- B.`, or DCG rule `H --> B.` *)

  (* `spanOf t` is the source span attached to term `t`. *)
  val spanOf : term -> PlSource.span

  (* `itemSpan item` is the source span attached to program item `item`. *)
  val itemSpan : program_item -> PlSource.span

  (* `mkNil sp` constructs the empty list atom `Atom ("[]", sp)`. *)
  val mkNil : PlSource.span -> term

  (* `mkCons (head, tail, sp)` constructs the canonical list cell
     `Compound (".", [head, tail], sp)`. *)
  val mkCons : term * term * PlSource.span -> term

  (* `mkList (elems, sp)` builds a proper canonical list ending in `Atom ("[]", sp)`. *)
  val mkList : term list * PlSource.span -> term

  (* `mkListTail (elems, tail, sp)` builds a canonical list with explicit `tail`. *)
  val mkListTail : term list * term * PlSource.span -> term

  (* `mkCurly (inner, sp)` constructs `Compound ("{}", [inner], sp)`. *)
  val mkCurly : term * PlSource.span -> term

  (* `asList t` decomposes a canonical list into its elements and optional tail.

     Returns `SOME (elems, NONE)` for a proper list, `SOME (elems, SOME tail)`
     for an improper list, or `NONE` if `t` is neither `[]` nor `.`/2. *)
  val asList : term -> (term list * term option) option

  (* `equal (a, b)` tests structural equality of terms `a` and `b`, ignoring
     source spans and distinguishing signed floating-point zeros. *)
  val equal : term * term -> bool

  (* `itemEqual (a, b)` tests structural equality of program items ignoring spans. *)
  val itemEqual : program_item * program_item -> bool

  (* `stripSpans t` replaces every source span in `t` with `PlSource.noSpan`. *)
  val stripSpans : term -> term
end
