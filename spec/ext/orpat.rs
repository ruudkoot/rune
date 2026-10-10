(* ===================================================================== *)
(* runespec extension OrPat: or-patterns, ( pat1 | ... | patn ), n >= 2,  *)
(* the extension of branch xc2 (--or-patterns; docs/language.md there,    *)
(* row pat.or: "a parenthesized pattern of alternatives, nested anywhere a *)
(* pattern is, matches what one of them matches, trying them in order;    *)
(* every alternative binds the same variables, at the same types").       *)
(* A layer over spec/sml97/core.rs (docs/spec.md, Layers): it adds a      *)
(* production to atpat, a phrase class for the alternatives, two static   *)
(* and five dynamic rules, two readings and an execution entry, and       *)
(* changes nothing of the book's file:                                    *)
(*   bin/runespec spec/sml97/core.rs spec/ext/orpat.rs --check-spec     *)
(* The programs tests/spec/ext/orpat/pat.or_*.sml wait for the reference  *)
(* parser of M6 (spec/ext/README.md).                                     *)
(* ===================================================================== *)

spec OrPat extends SML97

grammar
  atpat   ::= ( pat | orpat )                     "or-pattern (n >= 2 alternatives)"
  orpat   ::= pat < | orpat>                      "the alternatives, in order"
  (* ( pat1 | ... | patn ) is ( pat1 | pat2 | ... | patn ) read right-nested: the first alternative, then the rest as an
     orpat; the bar inside the parentheses is a terminal of the production, as it is inside the option of match *)

semantics static

judgement C |- orpat => (VE, tau)    "Or-pattern Alternatives"

rule O1 "or-pattern"
  C |- pat => (VE, tau)      C |- orpat => (VE, tau)
  ----------------------------------------------------
  C |- ( pat | orpat ) => (VE, tau)
  comment "The first alternative and the rest elaborate to the same VE (the same variables at the same types, as finite maps whatever the order they are written in) and the same type tau; an alternative that binds other variables, or the same at another type, fails to elaborate (reading OrPat.variables)."

rule O2 "alternatives" : orpat
  C |- pat => (VE, tau)      <C |- orpat => (VE, tau)>
  ----------------------------------------------------
  C |- pat < | orpat> => (VE, tau)
  comment "Each alternative as rule O1's first; the last stands alone."

semantics dynamic

judgement E, v |- orpat => VE/FAIL   under state   "Or-pattern Alternatives"

rule O3 "or-pattern, the first alternative matches"
  E, v |- pat => VE
  ----------------------------------------
  E, v |- ( pat | orpat ) => VE
  comment "The first alternative that matches binds (reading OrPat.order), as rule 109 takes the first match rule."

rule O4 "or-pattern, the first alternative fails"
  E, v |- pat => FAIL      E, v |- orpat => VE/FAIL
  ----------------------------------------------------
  E, v |- ( pat | orpat ) => VE/FAIL
  comment "As rule 111: the rest decides; FAIL when no alternative matches."

rule O5 "alternatives, this one matches" : orpat
  E, v |- pat => VE
  ----------------------------------------
  E, v |- pat < | orpat> => VE

rule O6 "the last alternative fails" : orpat
  E, v |- pat => FAIL
  ----------------------------------------
  E, v |- pat => FAIL
  comment "As rule 110."

rule O7 "an alternative fails, the rest decides" : orpat
  E, v |- pat => FAIL      E, v |- orpat => VE/FAIL
  ----------------------------------------------------
  E, v |- pat | orpat => VE/FAIL
  comment "As rule 111."

execution
  tail rule O3, O4, O5, O6, O7     (* the alternative's result is the conclusion's, as rules 109-111's and 143's are *)

reading OrPat.order "the first alternative that matches binds"
  The alternatives are tried in the order written and the first that matches
  binds the variables (rules O3-O7); `fun either ((0, y) | (y, _)) = y` gives
  5 for (0, 5) and 6 for (6, 0).  Rune compiles a match with or-patterns as a
  decision tree in which each alternative is a way to the rule's body, which
  is not copied; the order of the alternatives is kept.

reading OrPat.variables "every alternative binds the same variables at the same types"
  Rules O1 and O2 require the VE of every alternative to be the same finite
  map: the same identifiers (whatever the order they are bound in: {x, y} in
  one alternative and {y, x} in another agree), each at the same type, with
  the status v.  An or-pattern whose alternatives bind different variables,
  or one variable at two types, is rejected (the premise's VE does not unify;
  Rune: "alternatives of an or-pattern bind different variables").  The
  warnings of 4.11 extend as Rune reports them (tests/spec/ext/orpat/
  pat.or_warnings.cwarn): a match is exhaustive when the alternatives of its
  rules together cover the type (`fun covered (R | G | B) = 0` is exhaustive,
  `fun partial (R | G) = 1` is not, missing case B), and a rule is redundant
  when none of its alternatives matches a value no earlier rule matches
  (`redundant (G | R)` after `redundant (R | G)`); restriction 4.11.match's
  implementation (specexhaust.sml) gains the or-pattern as a row of
  alternatives at M6, with the parser that produces the phrase.

(* What else must change: the parser (M6: Rune's parser on this branch rejects a bar in a pattern; the xc2 branch accepts
   it under --or-patterns), fromast.sml's phrase for the production (atpat/( pat | orpat ) with the alternatives
   right-nested as orpat/pat <| orpat>), and the pattern matrix of specexhaust.sml (an alternatives row).  No rule of
   core.rs is edited: the or-pattern is an atpat, so rules 40-45 and 140-149 see it through rules 40 and 143. *)
