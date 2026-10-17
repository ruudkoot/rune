(* ===================================================================== *)
(* runespec extension Lazy: lazy evaluation, the SML/NJ design (Wadler,  *)
(* Taha and MacQueen, "How to add laziness to a strict language without  *)
(* even being odd", 1998; SML/NJ's `lazy` keyword, Control.lazysml).     *)
(* A layer over spec/sml97/core.rs (docs/spec.md, Layers; the roadmap's  *)
(* D13 and M11).  The kernel is the paper's section 5: a type `tau susp` *)
(* of suspensions, the suspending form `$ atexp`, which allocates an     *)
(* unevaluated thunk in the state, and the forcing pattern `$ atpat`,    *)
(* which evaluates the thunk once and updates the cell (call-by-need).   *)
(* SML/NJ's surface, `val lazy`, `val rec lazy`, `fun lazy` and          *)
(* `datatype lazy`, is the paper's section 3: derived forms over `$`.    *)
(* The layer adds two productions, a type, a class in the state's        *)
(* codomain, five rules (two static, three dynamic), eight derived       *)
(* forms, three basis entries, two execution entries, six readings, and  *)
(* extends the exception convention of 6.7 to the pattern judgements; it *)
(* edits no rule of the book's file:                                     *)
(*   bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs spec/ext/lazy.rs --check-spec *)
(* Its programs are tests/spec/ext/lazy/lazy.*.sml, with the outputs of  *)
(* SML/NJ 110.99.9 as .expected (tests/spec/ext/lazy/README.md); the     *)
(* engine runs them at M11 (spec/ext/README.md).                         *)
(* ===================================================================== *)

spec Lazy extends SML97

(* --------------------------------------------------------------------- *)
(* 2.1  The reserved words                                                 *)
(* `lazy` is SML/NJ's keyword; `$` is the paper's suspending constructor, *)
(* a form of the layer and not an identifier (reading Lazy.kernel).       *)
(* --------------------------------------------------------------------- *)

syntax
  reserved lazy $

(* --------------------------------------------------------------------- *)
(* 2.8  The bare grammar: the two kernel forms.  Everything written with  *)
(* `lazy` is a derived form (Appendix A, below), as SML/NJ implements it. *)
(* --------------------------------------------------------------------- *)

grammar
  exp     ::= $ atexp                             "suspension"
  pat     ::= $ atpat                             "forcing pattern"
  (* $ takes one atomic phrase on either side, as a constructor does: $ f x is ($ f) x and $ Cons (x, xs) must be
     written $ (Cons (x, xs)), as in SML/NJ, whose $ is a constructor (Figure 7 of the paper, which drops the
     parentheses, is the paper's extended notation, not SML/NJ's) *)

(* --------------------------------------------------------------------- *)
(* 4.2  Semantic objects of the static semantics: the suspension type     *)
(* --------------------------------------------------------------------- *)

semantics static

objects
  Type tau      ::= tau susp                      "suspension type"      (* one line added to Figure 10: tau susp is (tau) susp, the type name applied *)

define susp : TyName                              builtin   (* the type name of the basis entry below: arity 1, equality false (reading Lazy.equality) *)

(* --------------------------------------------------------------------- *)
(* 6.2-6.3  Semantic objects of the dynamic semantics: the thunk           *)
(* A suspension is an address (Figure 12's a, so a value); its cell holds *)
(* either the value it was forced to or the thunk it was created with.    *)
(* --------------------------------------------------------------------- *)

semantics dynamic

objects
  Thunk th      ::= (atexp, E)                    "an unevaluated suspension: the body and its environment"   (* new class *)
  Mem mem         = Addr -fin-> Val | Thunk       (* the state's codomain gains Thunk: the one changed line of Figure 13 *)

metavars
  th : Thunk

(* --------------------------------------------------------------------- *)
(* 4.10  Inference rules of the static semantics                           *)
(* --------------------------------------------------------------------- *)

semantics static

rule L1 "suspension"
  C |- atexp => tau
  ------------------------------
  C |- $ atexp => tau susp
  comment "The body is elaborated but not evaluated; its type is wrapped. $ atexp is non-expansive iff atexp is (reading 4.7.suspension)."

rule L2 "forcing pattern"
  C |- atpat => (VE, tau)
  ---------------------------------------
  C |- $ atpat => (VE, tau susp)
  comment "A forcing pattern matches a suspension of the pattern's type and binds the pattern's variables to the forced value; the suspension itself is bound by a layered pattern vid as $ atpat."

(* --------------------------------------------------------------------- *)
(* 6.7  Inference rules of the dynamic semantics                           *)
(* The three rules are written with the state, as rules 99 and 148 are.   *)
(* Rule L5 evaluates a phrase while matching a pattern, which no rule of  *)
(* the book does: the pattern judgements come under the exception         *)
(* convention (the convention line below), so that a packet raised by     *)
(* the body of a suspension is the result of the match, and from there of *)
(* the match rule, the match and the application, by the extra rules the  *)
(* convention adds to rules 109-113, 124-125 and 139-149.  The state      *)
(* convention already threads s through those rules.                      *)
(* --------------------------------------------------------------------- *)

semantics dynamic

convention packets p : Pack  except rule 104 ; also over the pattern judgements atpat, patrow and pat, whose result is VE/p/FAIL under this layer   (* 6.7 extended: rule L5 evaluates; the exempt rule is the book's, restated unchanged *)

rule L3 "suspension"
  a notin Dom(mem of s)
  ---------------------------------------------------
  s, E |- $ atexp => a, s + {a |-> (atexp, E)}
  comment "A thunk is allocated at a new address and the store extended, as rule 99 allocates a reference; atexp is not evaluated. Execution: fresh a (reading 99.fresh). No rule disposes of addresses."

rule L4 "forcing pattern, evaluated suspension"
  s(a) = v      s, E, v |- atpat => VE/FAIL, s'
  ---------------------------------------------------
  s, E, a |- $ atpat => VE/FAIL, s'
  comment "The cell holds a value already (the suspension was forced before): the value is matched, as rule 148 dereferences. The lookup takes a value and not a thunk: Mem's codomain tells the two classes apart, as rule 102's (match, E', VE) is told from rule 144's (vid, v')."

rule L5 "forcing pattern, unevaluated suspension"
  s(a) = (atexp, E')      s, E' |- atexp => v, s'      s' + {a |-> v}, E, v |- atpat => VE/FAIL, s''
  ---------------------------------------------------------------------------------------------------
  s, E, a |- $ atpat => VE/FAIL, s''
  comment "The thunk is evaluated in its own environment E', the cell is updated with the value before the match (call-by-need: a later force takes rule L4, and the body runs once), and the value is matched. A packet from atexp is the result of the conclusion with the state s', in which the cell still holds the thunk (reading Lazy.raise). A force of a during the evaluation of atexp finds the thunk and evaluates it again (reading Lazy.rec)."

(* --------------------------------------------------------------------- *)
(* Appendix A  Derived forms: the paper's section 3, SML/NJ's surface      *)
(* `force exp` of the paper is written out as case exp of $ vid => vid    *)
(* (its section 4.2): force is neither a reserved word nor a value of the *)
(* basis, and a program defines fun force ($ x) = x when it wants one     *)
(* (SML/NJ's SMLofNJ.Susp.force is a library function on another type).  *)
(* Each form is read by the reference parser (docs/spec.md, `derived`):  *)
(* a one-line form is a production of its class, the fvalbind form gives *)
(* the lazy member of Figure 21 as Figure 17's gives its clauses, and a   *)
(* form marked `context` adds no production: the parser rewrites it over *)
(* productions the grammar has (val rec with lazy members; a constructor *)
(* of a lazy datatype, decided by the datatype it was declared in).       *)
(* --------------------------------------------------------------------- *)

derived valbind  lazy pat = exp <and valbind>     ==> pat = $ ( case exp of $ vid => vid ) <and valbind>   "vid new; the paper's val lazy x = e ==> val x = delay (force e): exp has a suspension type, and pat matches a suspension; under rec, a member of the val rec lazy form below"
derived fvalbind                                                                                      "m, n >= 1; vid1 ... vidn, vid', vid'' distinct and new; the paper's (fun): f x1 ... xn = delay (f_ x1 ... xn) and f_ p = force e"
     lazy <op> vid atpat11 ... atpat1n <: ty> = exp1
   | <op> vid atpat21 ... atpat2n <: ty> = exp2
   | ...
   | <op> vid atpatm1 ... atpatmn <: ty> = expm
     <and fvalbind>
   ==> <op> vid vid1 ... vidn <: ty> = $ ( vid' vid1 ... vidn )
       and vid' atpat11 ... atpat1n = case exp1 of $ vid'' => vid''
         | vid' atpat21 ... atpat2n = case exp2 of $ vid'' => vid''
         | ...
         | vid' atpatm1 ... atpatmn = case expm of $ vid'' => vid''
       <and fvalbind>
(* lazy is per member of an and-chain: fun f ... and lazy g ... delays g only (the paper's section 2.3, "fun lazy works
   better than lazy fun when only some of mutually recursive functions are lazy").  A call f a evaluates a and returns
   the suspension $ (f' a) at once; the clauses of f' run, and their patterns match, when it is forced.  The parser
   reads the member production fvalbind ::= lazy fclauses <and fvalbind> from this form, beside Figure 21's. *)
derived dec context                                                                                   "m >= 1, n >= 0; vid1' ... vidm' and vid'' new; the paper's Figure 5, with the cells read by a ref pattern"
     val tyvarseq rec lazy vid1 = exp1 and ... and lazy vidm = expm <and valbind>
   ==> local val vid1' = ref ( $ ( raise Bind ) ) and ... and vidm' = ref ( $ ( raise Bind ) )
       in val tyvarseq vid1 = $ ( case vid1' of ref ( $ vid'' ) => vid'' ) and ... and vidm = $ ( case vidm' of ref ( $ vid'' ) => vid'' ) ;
          <val tyvarseq rec valbind> ;
          val _ = ( vid1' := $ ( case exp1 of $ vid'' => vid'' ) ; ... ; vidm' := $ ( case expm of $ vid'' => vid'' ) )
       end
(* The lazy members may stand anywhere among the strict ones of the chain (valbind: the n function bindings of
   Figure 5, each a fn by restriction 2.9.rec, which the lazy members escape by this rewrite); vidi is a variable,
   as every pattern of a val rec is.  raise Bind stands for the paper's raise BlackHole: the cell is assigned before
   any vidi can be forced, so the placeholder is never evaluated (reading Lazy.rec).  The form is written over the
   productions valbind ::= rec valbind and the lazy valbind above, in context: a val whose rec chain has lazy members. *)
derived datbind  lazy tyvarseq tycon = conbind <and datbind>   ==> tyvarseq tycon' = conbind' <and datbind>   "tycon' new; conbind' is conbind with every vid renamed to a new vid'; the datatype declaration gains withtype tyvarseq tycon = tyvarseq tycon' susp, joining an existing withtype; each lazy member of the chain is so rewritten"
derived atexp context  <op> longvid               ==> ( fn vid' => $ ( longvid' vid' ) )              "longvid a constructor with `of ty` of a lazy datatype, longvid' its new name, vid' new: strict in its argument, suspended in its construction (the paper's (constructor))"
derived atexp context  <op> longvid               ==> ( $ longvid' )                                  "longvid a constructor without `of ty` of a lazy datatype, longvid' its new name"
derived pat context    <op> longvid atpat         ==> $ ( longvid' atpat )                            "longvid a constructor with `of ty` of a lazy datatype: forced when matched (the paper's (destructor), on the pattern so that it applies nested)"
derived atpat context  <op> longvid               ==> ( $ longvid' )                                  "longvid a constructor without `of ty` of a lazy datatype"
(* The datatype form is the paper's Figure 4 with the withtype of Appendix A in place of its type abbreviation: a
   datatype lazy T = C of t declares the strict twin T' = C' of t withtype T = T' susp, so that a value of type
   tyvarseq tycon is a suspension and the twin is the type of what it is forced to; nothing else of the datatype is
   lazy.  The four constructor forms are context-sensitive: which longvid is rewritten depends on the datatype it was
   declared in (the paper's section 5: SML/NJ marks the constructors as lazy in the static environment and expands
   after fixity resolution).  The parser keeps the lazy constructors in scope as it rewrites, with the scopes of
   2.6 and 3.3 (let, local, struct and a functor body end one; a structure binding, open and a functor application
   carry them) and rewrites a use where it reaches it.  A program sees neither tycon' nor longvid' (SML/NJ prints
   them as t! and shows $ in its messages; the parser names them tycon! and vid!, which no program can write).
   abstype lazy is not given, nor datatype lazy in a specification. *)

(* --------------------------------------------------------------------- *)
(* Appendices C and D  The basis: the type name and its type structure     *)
(* $ is a form of the grammar, so the type structure has no constructors; *)
(* T0 gains susp through TE0 (tynames E0).                                 *)
(* --------------------------------------------------------------------- *)

basis static
  tyname susp   : 1                               (* no equality attribute: reading Lazy.equality *)
  TE0 susp   |-> (susp, {})

basis dynamic
  TE0 susp   |-> {}

(* --------------------------------------------------------------------- *)
(* execution                                                               *)
(* --------------------------------------------------------------------- *)

execution
  premise  a notin Dom(mem of s)    fresh a       (* rule L3, as rule 99's a notin Dom(mem of s'') *)
  tail rule L4, L5                                (* the match of the forced value is the conclusion's result and state, as rule 148's is *)

(* --------------------------------------------------------------------- *)
(* reading  The choices of the layer, each named                           *)
(* --------------------------------------------------------------------- *)

reading Lazy.raise "a suspension whose body raises is not updated"
  Rule L5 updates the cell only after its body has evaluated to a value: when
  the body raises, the packet is the result of the forcing pattern (the
  exception convention, extended to the pattern judgements) with the state
  s' of the failed evaluation, in which the address still holds the thunk.
  The next force evaluates the body again and raises again (the program
  lazy.raise_again), and a body that raises the first time and not the second
  is forced to the second value.  SML/NJ's Core.force does the same; the
  other choice, a cell that memoises the packet, is not the rules'.

reading Lazy.equality "susp admits no equality"
  The type name susp has the equality attribute false (the basis entry), so
  tau susp is never an equality type and $ x = $ y is rejected, whatever tau:
  equality on suspensions would have to force them (and so run their bodies
  in an equality test) or compare addresses (and so tell apart two
  suspensions of one value).  SML/NJ rejects Nil = Nil on a lazy datatype
  with "equality type required" (its message writes the values $ Nil).  A
  lazy datatype is therefore never an equality type either, since its values
  are suspensions.

reading Lazy.rec "recursion through suspensions: val rec lazy, fun lazy, and the odd and even styles"
  A suspension is a value (an address), so Rec of 6.6 and rule 126 are
  untouched: fun lazy f is the book's fun over the wrapper vid vid1 ... vidn =
  $ (vid' vid1 ... vidn), and the clauses of vid' are tied by the same val
  rec; val rec lazy ties its knot through a reference cell assigned after the
  binding (the derived form), as the paper's Figure 5 does.  A suspension
  that is forced during the evaluation of its own body (val rec lazy x =
  case x of ...) finds its cell still holding the thunk and evaluates it
  again, without end: the rules neither detect the cycle nor raise, and
  SML/NJ loops likewise (the paper's BlackHole is the initial content of the
  cell, which the assignment replaces before x can be forced).  The value
  restriction holds for the rewritten bindings: a val rec lazy x is
  monomorphic, the cell being a ref (the paper notes the restriction could be
  lifted here; the layer does not).  The paper's title: a stream written with
  the constructors suspended at every element, datatype lazy with fun lazy
  producers, is in the even style (a finite stream holds an even number of
  constructors counting the suspensions, and no element is computed before
  it is demanded); a stream whose tail alone is a suspension, Cons of 'a *
  'a stream susp with a strict producer, is in the odd style (one element
  ahead of demand: cutoff 5 (map sqrt (countdown 4)) computes sqrt ~1).  The
  kernel forms express both; the derived forms make the even style the
  easy one, which is the paper's point.

reading Lazy.order "suspensions are forced in the order the rules match"
  Rules 109-111 try the match rules in order, rule 142 a pattern row
  component by component, and rules 144 and 146 the argument of a
  constructor once the constructor has matched: a forcing pattern forces
  its suspension when the match reaches it, and a rule that fails before
  reaching it forces nothing.  SML/NJ compiles a match to a decision tree
  and may force a suspension in another position first, or one that only a
  later rule mentions: on SML/NJ 110.99.9 the paper's cutoff 0 xs = [] |
  cutoff n Nil = [] | cutoff n (Cons (x, xs)) = ... forces xs in a call
  cutoff 0 xs, and so computes one element past the cut, which the rules do
  not (tests/out/spec/ext/lazy/lazy.take_stream.clausal.transcript).  A
  program whose output depends on the order in which the suspensions of one
  match are forced is not portable between the two; those of
  tests/spec/ext/lazy test their count before their stream.

reading Lazy.kernel "$ is a form of the layer, not an identifier"
  The kernel forms $ atexp and $ atpat are the paper's section 5 (datatype 'a
  susp = $ of 'a, "$ is a suspending data constructor") and SML/NJ's
  internal constructor (PrimTypes.susp, which its messages print as ?.susp),
  which no SML/NJ program can name: an SML/NJ program reaches a suspension
  only through datatype lazy and fun lazy, and forces it only through a
  constructor of a lazy datatype.  The layer reserves $, so that a program
  may write the kernel directly (the paper's Figure 7 without its fun $f
  form; the headroom specimen's lazy exp and lazy pat) and so that rules 144
  and 145, which test vid <> ref, need no second exception; the price is
  that $ is no longer a symbolic identifier (2.4) under the layer, as lazy
  is no longer an alphanumeric one.  A value of type tau susp is an address
  of the state and prints as one.

reading 4.7.suspension "a suspension is non-expansive when its body is"
  4.7's definition of non-expansive expressions gains the clause: $ atexp is
  non-expansive iff atexp is, as a constructor application other than ref
  (it is one in SML/NJ).  So val s = $ nil is generalised, and val s = $ (ref
  nil) is not: forcing a generalised suspension whose body allocates would
  share one cell at several types.  The derived forms' bodies are case
  expressions, hence expansive: a val lazy or val rec lazy binding is
  monomorphic unless its exp is a value.

(* What else must change (re-counted in spec/ext/README.md): the state's codomain (1 object line) and the new class
   Thunk (1 line, 1 metavars line); the type (1 object line, 1 define); 2 grammar lines; 2 static + 3 dynamic rules;
   8 derived forms; 3 basis entries (1 tyname, 2 TE0); 1 premise kind (fresh a) and 1 tail line; 6 readings; the
   exception convention extended to the three pattern judgements (1 convention line).  No rule of core.rs is edited:
   rule 148 and the match rules stand, Rec and rule 126 stand (a thunk is a value), and 4.7's nonexpansive gains a
   clause by reading.  What the engine needed at M11 (spec/notes/M11-lazy.md): the convention line expanded over
   the three pattern judgements, the class Thunk told from Val by the unifier's sorts (so that L4 takes a value and
   L5 a thunk), the nonexpansive clause, susp resolved to the type name of its basis entry (and the entries joined to
   the image's bases), and the parser's rewriting of the context-sensitive forms with the lazy constructors in scope. *)
