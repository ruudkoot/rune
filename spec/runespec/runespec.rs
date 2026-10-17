(* ===================================================================== *)
(* runespec: the runespec language, specified in runespec (M12, D14 of   *)
(* docs/plans/specification.md; docs/spec.md, "The language specified in *)
(* itself").                                                             *)
(*                                                                       *)
(* spec RuneSpec: the lexical classes of a .rs file and the grammar of a *)
(* specification as the hand-written loader src/spec/rsparse.sml accepts *)
(* them, line by line; the objects of a loaded specification; the mode   *)
(* analysis of the loader as the inference rules of a static semantics   *)
(* over a rule's body, S |- body => K, F; and the search of the engine   *)
(* src/spec/engine.sml as a dynamic semantics over goals, S, J, ins |-   *)
(* phrase => outs.  The text is what the loader does: each section's     *)
(* comment cites the lines it transcribes.                               *)
(*                                                                       *)
(*   bin/runespec spec/runespec/runespec.rs --check-spec                 *)
(*   bin/runespec spec/runespec/runespec.rs --self-parse FILE.rs ...     *)
(*                                                                       *)
(* The second parses the files with the parser M6's generator builds     *)
(* from the grammar below and compares the result with the loader's      *)
(* (src/spec/selfparse.sml; make check-spec runs it over every spec file *)
(* in the tree).  What the self-specification leaves out is listed in    *)
(* spec/notes/M12-self.md: the term language inside a premise (a premise *)
(* is a sequence of tokens here, as the loader reads it before its term  *)
(* parser), the engine's data structures and the builtins.               *)
(*                                                                       *)
(* Conventions of this file, beyond core.rs's:                           *)
(*   - A class of the grammar is named for what the loader calls it,     *)
(*     with `sec` for a section (rulesec, definesec): a section keyword  *)
(*     is a terminal and cannot name a class.                            *)
(*   - The layout tokens (indent, nl, gap, dashes) are lexical classes;  *)
(*     a rule's body is one line of them (the syntax section says how).  *)
(*   - A premise or a term is a sequence of tokens with balanced          *)
(*     brackets; the options <...> of a rule's text are bracket groups,  *)
(*     which the loader expands into instances before it reads the       *)
(*     premises (rsparse.sml:879).  The rules of the mode system and of  *)
(*     the search are over the premises of an instance.                   *)
(* ===================================================================== *)

spec RuneSpec

(* --------------------------------------------------------------------- *)
(* The lexical classes (rsparse.sml:18 stripComments, :41 lexLine, :95    *)
(* sections; the layout of a rule's body, :1073-1081 parseRule).          *)
(* Comments (* ... *) nest and are removed first, newlines kept.  A line   *)
(* is lexed into words, numbers, strings and symbols: a word starts with  *)
(* a letter, a prime, an underbar or #, continues with letters, digits,   *)
(* primes, underbars and dots (a trailing dot is punctuation), and takes  *)
(* the decorations ^(k), ^(1), _{...} and /X (v'/p/FAIL is one word); a   *)
(* number is digits; a string is "..." to the end of the line at the      *)
(* latest; a symbol is =/=>, |->, (+), ..., ==>, |-, =>, ->, |>, <>, >=,  *)
(* <=, :=, <<, >>, ::, :> or any single character.  A reserved word or    *)
(* symbol of the lines below is a keyword wherever it occurs; any other   *)
(* word is a `word`, any other symbol a `sym`.  The layout: a line that   *)
(* begins in column 0 opens a section and the indented lines after it are *)
(* its body (blank lines are nothing); a body line is `indent`, its       *)
(* tokens and `nl`.  In the body of a rule the lines before the line of   *)
(* dashes are the premise lines, one line of tokens in which two or more  *)
(* spaces between two tokens, and the start of a line, are the token      *)
(* `gap` (rsparse.sml:52); the line of dashes is the one token `dashes`;  *)
(* the lines after it up to the first that begins with `comment` are the  *)
(* conclusion, joined into one line, and the comment lines are joined     *)
(* into one; the body ends with one `nl`.  `any` is any token but a       *)
(* layout token: the lines the loader keeps as text.                      *)
(* --------------------------------------------------------------------- *)

syntax
  reserved spec extends syntax grammar objects metavars define semantics judgement convention rule derived fixity parsing
           execution reading restriction basis
  reserved class reserved builtin under state packets replaces comment engine section programs book context warning except
           mode premise equality tail generator fresh function check lookup recursive after
           precedence longest sequence level sharing prefer tyname default
           notin subset in admits maximises does not admit well formed forall if some or
  reserved ( ) [ ] { } , : | = < > << >> |- => =/=> ! <> >=
  class word   : Word                             (* an identifier or a metavariable with its decorations, not reserved *)
  class num    : Num                              (* a number *)
  class string : String                           (* a quoted string *)
  class sym    : Symbol                           (* a symbol that is not reserved: ; . _ # |-> (+) ... -> |> <= := :: :> ~ * + - / \ ^ $ % & ? @ ` *)
  class kw     : Keyword                          (* a reserved word of the first two lines, where a line of text holds one *)
  class any    : Any                              (* any token but a layout token *)
  class lt     : Less                             (* the symbol < as a token, and gt the symbol >: a production cannot name either alone, since the loader reads < ... > in a production as an option (rsparse.sml:299) *)
  class gt     : Greater
  class inj    : Injection                        (* the five words after `in` that inject: Env, Type, Val, Basis, Int (rsparse.sml:345) *)
  class bar    : Bar                              (* the symbol | as a token: a production cannot name it alone, since it separates the alternatives (rsparse.sml:299) *)
  class turn   : Turn                             (* the words STAT and DYN: the subscript of a turnstile, read by their position after |- (rsparse.sml:802); a phrase does not begin with them *)
  class indent : Indent                           (* the start of an indented line *)
  class nl     : Newline                          (* the end of a line *)
  class gap    : Gap                              (* two or more spaces between two tokens of a premise line, or its start *)
  class dashes : Dashes                           (* a line whose text begins with -- : the line between premises and conclusion *)

(* --------------------------------------------------------------------- *)
(* The grammar of a specification: the file (rsparse.sml:1443 loadFiles,  *)
(* the header :1460), the sections (:95), each section's line forms as    *)
(* the loader reads them.  A production's symbols are the classes above   *)
(* and the reserved words and symbols; the right column names the form.   *)
(* --------------------------------------------------------------------- *)

grammar
  (* the file: the header, then sections in any order and number (rsparse.sml:1443: the four passes run over all of them) *)
  file         ::= header sections                               "a specification file"
  header       ::= spec word nl                                  "a file of the base layer, named by the header up to its first dot"
                 | spec word extends word nl                     "a layer over the layer named, which must be loaded before it"
  sections     ::= | section sections
  section      ::= syntaxsec | grammarsec | objectssec | metavarssec | definesec | semanticssec | judgementsec | conventionsec
                 | rulesec | derivedsec | fixitysec | parsingsec | executionsec | readingsec | restrictionsec | basissec

  (* syntax (rsparse.sml:200 parseSyntax): `class m : C` declares the metavariable m of the lexical class C; `reserved`
     is followed by the reserved words and symbols and continues over the lines after it that hold no colon; every other
     line is text for the reader, scanned for `name : Class` pairs as a class line is (the loader reads every pair of a
     line; the grammar names the first) *)
  syntaxsec    ::= syntax nl slines
  slines       ::= | sline slines
  sline        ::= indent class word : word anys nl              "a lexical class"
                 | indent reserved anys nl                       "reserved words and symbols"
                 | indent anys nl                                "text, or the rest of a reserved list"

  (* grammar (rsparse.sml:275 parseGrammar, :330 predeclareGrammar): `class ::= alternatives`, the further alternatives
     on lines beginning with a bar; a quoted string at the end of an alternative is its name; an empty alternative is the
     empty production; a bar inside an option or inside parentheses is a terminal.  A declared metavariable of a phrase
     class or a lexical class is a nonterminal, and so is X1 or Xn for the class X; a reserved word, a symbol or a number
     is a terminal; an alphabetic word that is neither is a terminal with the warning `grammar: undeclared symbol`.  The
     option <op> is dropped (the rules are written without op, 2.6).  The classes are collected in a pass before the
     productions, so a class may be used before its line. *)
  grammarsec   ::= grammar nl glines
  glines       ::= | gline glines
  gline        ::= indent cls :: = alts nl                       "a production"
                 | indent bar alts nl                            "further alternatives of the production before"
  cls          ::= word | kw                                     "a class name; a keyword of this file names a class of the book's (spec)"
  alts         ::= syms < | alts>
  syms         ::= | symb syms
  symb         ::= word | num | string | sym | kw | , | : | = | => | |- | =/=> | ! | <> | >= | > | << | >> | [ | ] | { | }
                 | lt osyms gt                                   "an option"
                 | ( osyms )                                     "parentheses, terminals of the production"
  osyms        ::= | osymb osyms
  osymb        ::= symb
                 | bar                                           "inside an option or parentheses a bar is a terminal"

  (* objects (rsparse.sml:223 parseObjects): `Class metavariable` and then the definition, text for the reader; the
     metavariable is declared when the class is capitalised and the second word is not `with` or `=`; `FAIL` alone
     declares the constant *)
  objectssec   ::= objects nl olines
  olines       ::= | oline olines
  oline        ::= indent word word anys nl                      "a class and its metavariable, then its definition"
                 | indent word nl                                "a constant: FAIL"
                 | indent anys nl                                "text"

  (* metavars (rsparse.sml:231 parseMetavars): every `name : Class` pair on a line declares the metavariable, consulted
     before the declarations of objects, syntax and grammar *)
  metavarssec  ::= metavars nl mlines
  mlines       ::= | mline mlines
  mline        ::= indent pairs nl
  pairs        ::= | word : word pairs

  (* define (rsparse.sml:238 parseDefine): the head is the signature, `builtin` on the head line where it applies; the
     body lines (`where`, `and`, the clauses) are read by the interpreter of define bodies (defines.sml), not by the
     loader, which keeps them as text.  A head whose first word is a metavariable declares nothing; `define Name, Name :
     Class` with no parenthesis declares constants; any other first word is an operation's name. *)
  definesec    ::= define anys nl dlines                         "an operation, with the book's definition under it"
                 | define anys builtin nl dlines                 "an operation the engine implements"
  dlines       ::= | indent anys nl dlines                       "the lines of a body, kept as text"

  (* semantics (rsparse.sml:1540): `semantics static`, `semantics dynamic` or `semantics programs`, a section without a
     body that sets the semantics of the judgements and rules after it; programs is a reserved word of the reading heads *)
  semanticssec ::= semantics word nl
                 | semantics programs nl

  (* judgement (rsparse.sml:706 parseJudgDecl): the inputs left of |-, one phrase class, =>, the outputs separated by
     commas or by !, then `under state`, `under state, packets` or nothing, and the title in quotes; a second form for
     one class is keyed by the class of its output *)
  judgementsec ::= judgement judg <under convs> <string> nl
  convs        ::= state | packets | state , packets

  (* convention (rsparse.sml:1163 parseConvention): `state s : State` names the class of an explicit state in a rule;
     `packets p : Pack` with the labels after `except rule` the rules the exception convention exempts (the loader takes
     every `rule L` before a semicolon), and after a `;` the phrase classes named are judgements of the current
     semantics the convention extends to, the other words prose; `effect`, or any other kind, is recorded as text (and an
     unknown kind is a warning) *)
  conventionsec ::= convention state word : word anys nl         "the state convention"
                 | convention packets word : word nl             "the exception convention"
                 | convention packets word : word except rule labels nl   "the exception convention with its exempt rules"
                 | convention packets word : word except rule labels ; anys nl   "extended to the judgements named after the semicolon (spec/ext/lazy.rs)"
                 | convention word anys nl                       "a convention the engine does not expand"
  labels       ::= label <, labels>
  label        ::= num | num word | word                         "a rule's number, or a label of an extension: 54a, L1, O3"

  (* rule (rsparse.sml:1037 parseRule, :991 parseRuleInstance, :909 splitPrems): the header is `rule LABEL "name"`, with
     `: class` at its end where the text alone is another rule's (rule 3 against 45), or `rule LABEL replaces "name"` in
     a layer that replaces the rule; the body is the premises, a line of dashes, the conclusion, and `comment "..."`.
     The premises are separated by gaps, and a premise never breaks across lines (the line start is a gap); the
     instances of a rule are the combinations of its options present and absent (:1083), the option brackets being
     bracket groups of the tokens here *)
  rulesec      ::= rhead body nl
  rhead        ::= rule label <string> <: cls> nl                "a rule: its label, its name, the class hint"
                 | rule label replaces string nl                 "a rule that replaces the earlier rule of its label (Layers)"
  body         ::= premises dashes judg note                     "the premises, the dashes, the conclusion, the note"
  note         ::= | comment string
  premises     ::= | prem | prem gap premises
                 | lt premises gt                                "an option enclosing premises (rules 3, 28, 80): present or absent together"
                 | lt premises gt gap premises
                 | << premises >>                                "the second option (rule 29)"
                 | << premises >> gap premises
  prem         ::= judg                                          "a judgement premise: it contains |-"
                 | judg gap (1 <= i <= k)                        "an indexed family (rule 46): the marker after a gap"
                 | cond                                          "a side condition"
                 | cond , i = 1..n                               "an indexed family of side conditions (rule 78)"
                 | cond gap ... gap cond                         "an iterated family (rules 22, 121): a lone ... between two"
                 | (1 <= i <= k)                                 "never a premise of its own (parsing: level)"
                 | ...                                           "never a premise of its own (parsing: level)"

  (* a judgement, in a premise, a conclusion or a declaration (rsparse.sml:796 parseJudgC): the inputs are the terms
     left of |-, split at the top-level commas; |-STAT and |-DYN select the semantics (Chapter 8); the phrase is what
     stands before the last top-level =>, the outputs the terms after it, split at commas or at !; a premise ending in
     =/=> is negated and has no outputs (rule 187); an explicit state is a first input and a last output *)
  judg         ::= <inputs> |- <turn> <phrase> => outputs
                 | <inputs> |- <turn> phrase =/=>               "a negated premise"
  inputs       ::= term <, inputs>
  outputs      ::= term <, outputs>
                 | term ! outputs                                "the second output of spec/ext/effects.rs"
  phrase       ::= patom <phrase>
  patom        ::= pitem
                 | bar                                           "a bar is an item of a phrase: mrule < | match>"
  pitem        ::= word | num | sym | kw | , | : | = | => | ! | <> | >= | >
                 | ( items ) | [ items ] | { items } | lt items gt | << items >>

  (* a term (rsparse.sml:402 parseTerm): a sequence of tokens with balanced brackets, none of the reserved words and none
     of the relation symbols at the top level, so that a comma, a turnstile, an arrow or a relation ends it; `in` followed
     by a word is an injection into the class named (Env, Type, Val, Basis, Int: rsparse.sml:361), and more may follow
     it ((tynames E, E) in Basis + B') *)
  term         ::= tatoms
                 | tatoms in inj                                 "an injection"
                 | tatoms in inj tatoms
  tatoms       ::= tatom <tatoms>
  tatom        ::= word | num | sym | ( items ) | [ items ] | { items } | lt items gt | << items >>
  items        ::= | item items
  item         ::= iitem
                 | bar
  iitem        ::= word | num | string | sym | kw | , | : | = | => | |- | =/=> | ! | <> | >=
                 | ( items ) | [ items ] | { items } | lt items gt | << items >>

  (* a side condition (rsparse.sml:572 parseCond): a term, or two terms under a relation; the forms the mode analysis
     tells apart (:1380 condKind) are productions *)
  cond         ::= term                                          "a condition on the objects named: admits equality, well-formed, ..."
                 | term = term                                   "an equation"
                 | term <> term
                 | term notin term
                 | term subset term
                 | term > term                                   "instantiation sigma > tau (a generator) or enrichment"
                 | term >= term                                  "signature instantiation"
                 | term >= term lt term                          "signature matching (5.6): lt is the symbol <"
                 | term >= term , term > term                    "functor signature instantiation (rule 54)"
                 | term in term                                  "membership: t in {t1, ..., tn} (rule 78)"
                 | term admits equality
                 | term admits equality , if term does
                 | term admits equality , if some word does
                 | term does not admit equality
                 | term well - formed
                 | term maximises equality
                 | forall tatom in term , cond
                 | cond or cond
                 | cond ... cond                                 "an iterated family written on one line (the execution table)"

  (* derived (rsparse.sml:1263 parseDerived): `derived CLASS FORM ==> EQUIVALENT "note"`, the form over several indented
     lines where Figure 17's is, or `derived CLASS context FORM ==> ...` for a form the reference parser rewrites in
     context (spec/ext/lazy.rs); the loader keeps the class, the mark and the text, the reference parser reads the form *)
  derivedsec   ::= derived cls anys nl dlines
                 | derived cls context anys nl dlines            "a form rewritten in context, over productions the grammar has"

  (* fixity (rsparse.sml:1491): one directive per line, kept as text for the reference parser *)
  fixitysec    ::= fixity nl dlines

  (* parsing (rsparse.sml:1232 parseParsing): `KIND TEXT` with one of the six kind words, a line that begins with none of
     them continuing the line before; the reference parser reads the text (specgrammar.sml:414) *)
  parsingsec   ::= parsing nl plines
  plines       ::= | pline plines
  pline        ::= indent pkind anys nl                          "a declaration"
                 | indent anys nl                                "the continuation of the line before"
  pkind        ::= precedence | longest | sequence | level | sharing | prefer

  (* execution (rsparse.sml:1109 parseExecution): `mode` lines, counted and printed; `premise PATTERN KIND` with a side
     condition's kind generator, fresh X, function, check or lookup, each with `, after` where it runs last, or a
     judgement pattern with `recursive X [by POLICY]`; `equality CLASS by METHOD`, skipped; `tail rule L, ...` by label *)
  executionsec ::= execution nl elines
  elines       ::= | eline elines
  eline        ::= indent mode judg : modes nl                   "the modes of a judgement, for the reader"
                 | indent premise prem ekind nl                  "the kind of the side conditions that match the pattern"
                 | indent premise judg recursive word anys nl    "a recursive judgement premise: the output and its policy"
                 | indent equality anys nl                       "how equations of a class are solved: the engine's"
                 | indent tail rule labels nl                    "the rules run under the tail-call schema"
  modes        ::= | word modes | in modes                        "in and out"
  ekind        ::= skind <, after>
  skind        ::= generator | fresh word | function | check | lookup

  (* reading (rsparse.sml:1216 parseReading): `reading NAME "title"`, or `reading NAME replaces OLD "title"` in a layer,
     the name the words before the quote; the leading body lines `engine WORD`, `section TEXT`, `programs NAMES` and
     `book TEXT`, in any order, are the form the engine takes, the book's section, the programs that show the reading
     and the book's own position; the rest is prose *)
  readingsec   ::= reading rtoks string nl rlines
                 | reading rtoks replaces rtoks string nl rlines "a reading that replaces another's (Layers)"
  rtoks        ::= | rtok rtoks
  rtok         ::= word | num | sym | kw | ,
  rlines       ::= dlines                                        "the prose"
                 | rline rlines                                  "a head line, then the rest"
  rline        ::= indent engine word nl                         "the form the engine takes"
                 | indent section anys nl                        "the book's section or rule"
                 | indent programs anys nl                       "the programs that show the reading"
                 | indent book anys nl                           "the book's own position, for a reading a layer adds"

  (* restriction (rsparse.sml:1183 parseRestriction): `restriction NAME [warning] "text"`, the text continuing over
     indented lines *)
  restrictionsec ::= restriction rtoks string nl dlines
                 | restriction rtoks warning string nl dlines    "reported without rejecting the program"

  (* basis (rsparse.sml:1318 parseBasis): `basis static`, `basis dynamic` or `basis overloading`; the line kinds, in the
     order the loader tries them; any other line is the warning `basis: unread line`.  The values are in the type
     notation of Appendix C, read by a type parser of its own (:1251), text here. *)
  basissec     ::= basis word nl blines
  blines       ::= | bline blines
  bline        ::= indent tyname word : num nl                   "a type name and its arity"
                 | indent tyname word : num equality nl          "one that admits equality"
                 | indent word ( any , items ) = anys nl         "APPLY(b, arg) = text: b any token (=, <, *), read when the word is APPLY"
                 | indent class word >= anys nl                  "a basic overloading class and its type names"
                 | indent class word = anys nl                   "a composite overloading class"
                 | indent default anys nl                        "the defaults of the classes"
                 | indent word any |-> anys nl                   "ENV name |-> value [infix D | infixr D]"
                 | indent any = anys nl                          "NAME = value: T0, F0, s0, BasVal"

  (* the lines the loader keeps as text *)
  anys         ::= | any anys

(* --------------------------------------------------------------------- *)
(* The grammar's own ambiguities (specgrammar.sml:414 readDecl compiles   *)
(* the lines; M6's six kinds).  Where a line reads both as a structured   *)
(* line and as a line of text, the structured line is the loader's        *)
(* reading; the family markers are glued to the premise before them and   *)
(* never premises of their own; an equation keeps its ellipsis; `in`      *)
(* before a class name is an injection; `or` nests to the right.          *)
(* --------------------------------------------------------------------- *)

parsing
  prefer sline/indent class word : word anys nl  over sline/indent anys nl
  prefer sline/indent reserved anys nl  over sline/indent anys nl
  prefer oline/indent word word anys nl  over oline/indent anys nl
  prefer oline/indent word nl  over oline/indent anys nl
  prefer definesec/define anys builtin nl dlines  over definesec/define anys nl dlines
  prefer readingsec/reading rtoks replaces rtoks string nl rlines  over readingsec/reading rtoks string nl rlines
  prefer rlines/rline rlines  over rlines/dlines
  prefer derivedsec/derived cls context anys nl dlines  over derivedsec/derived cls anys nl dlines
  prefer restrictionsec/restriction rtoks warning string nl dlines  over restrictionsec/restriction rtoks string nl dlines
  prefer pline/indent pkind anys nl  over pline/indent anys nl
  prefer bline/indent word any |-> anys nl  over bline/indent any = anys nl
  (* the gap splitting (rsparse.sml:909): (1 <= i <= k) after a gap is the marker of the premise before it, and a lone ...
     between two side conditions joins them; neither is a premise of its own *)
  level premises/prem gap premises  excludes prem/(1 <= i <= k), prem/...
  level premises/prem  excludes prem/(1 <= i <= k), prem/...
  (* an option enclosing a premise is a group of premises, not a bracketed condition *)
  prefer premises/lt premises gt  over premises/prem
  prefer premises/lt premises gt gap premises  over premises/prem gap premises
  prefer premises/<< premises >>  over premises/prem
  prefer premises/<< premises >> gap premises  over premises/prem gap premises
  prefer prem/(1 <= i <= k)  over prem/cond
  prefer prem/...  over prem/cond
  (* an equation whose right side holds an ellipsis, tyseq = ty1 ... tyk, is one condition *)
  prefer cond/term = term  over cond/cond ... cond
  (* `in` followed by one of the five injection classes is the injection, as the term parser reads it (rsparse.sml:409) *)
  prefer cond/term  over cond/term in term
  (* `COND or COND` nests to the right (rsparse.sml:628) *)
  precedence cond  cond or cond (R)

(* --------------------------------------------------------------------- *)
(* The objects: a loaded specification as the mode analysis sees it       *)
(* (rules.sml: jdecl, prem, rule, kind; rsparse.sml:131 the tables).      *)
(* --------------------------------------------------------------------- *)

semantics static

objects
  Spec S          = Judgs, Table, Tails             (* a loaded specification: its judgement forms (rsparse.sml judgs), its premise table (premTable, recursiveTable) and the rules declared tail (tailDeclared) *)
  Judg J          = Terms, Cls, Terms, bool, bool   (* a judgement form: the inputs, the phrase class, the outputs, under state, under packets (rules.sml jdecl) *)
  Name X                                            (* the name of a metavariable, with its decorations *)
  Names D         = Fin Name                        (* the metavariables determined at a point of a rule *)
  Kind kind       ::= #judgement | rec X | #negated | #family                               "a judgement premise, by its text: plain, recursive over X, negated, a family"
                    | #generator | new X | #function | #function' | #check | #delayed        "a side condition, by the dataflow and the table (rules.sml kind): fresh is `new X`"
  Kinds K         = Prem -fin-> Kind                (* the kinds of a rule's premises *)
  Entry e         ::= #generator | new X | #function | #check | #lookup | #infer             "an entry of the premise table; #infer when no pattern matches"
  Tail tl         ::= #tail                         (* the tail shape (rsparse.sml:939 tailShape) *)
  Object A                                          (* a semantic object of the loaded specification, or a term of its rules *)

metavars
  S : Spec   J : Judg   X : Name   D : Names   F : Names   kind : Kind   K : Kinds   e : Entry   tl : Tail   A : Object
  R : Rule   theta : Subst   v : Object   ins : Objects   outs : Objects   s : State   p : Pack
  i : nat   k : nat   n : nat

(* The operations on the objects: what the loader computes from a rule's text (rsparse.sml), each builtin here. *)
define rec X : Kind                               builtin   (* the kind of a judgement premise recursive over its output X; written as an operation since a tuple among the outputs would be read as several outputs (rsparse.sml:817) *)
define new X : Kind                               builtin   (* the kind of a side condition satisfied by a fresh X, and the table's entry `fresh X` *)
define judge(S, judg) : Judg                      builtin   (* the judgement form of S the conclusion judg names: its semantics, the class of its phrase (a production of the class matches the phrase, or the rule's class hint names it, or the phrase is a bare metavariable of the class), the counts of its inputs and outputs and their shapes (rsparse.sml:796 parseJudgC); undefined when none matches or two do, and the rule is dropped with the warning `rule dropped` *)
define names A : Names                            builtin   (* the metavariables occurring in A, by name (rules.sml metasOf); a vector X^(k) determines its k, and X1 with Xn the vector (rsparse.sml:1362) *)
define Ins judg : Terms                           builtin   (* the inputs of a judgement: the terms left of |-, an explicit state among them *)
define Outs judg : Terms                          builtin   (* the outputs: the terms right of =>, an explicit state among them *)
define Ph judg : Terms                            builtin   (* the phrase *)
define negated judg : bool                        builtin   (* the judgement is written with =/=> *)
define table(S, cond) : Entry                     builtin   (* the kind the premise table of S gives cond: the most specific pattern that matches it, the first on a tie, a pattern metavariable matching only a metavariable of its own class; #infer when none (rsparse.sml:955 matchPattern, :976 tableKind) *)
define after(S, cond) : bool                      builtin   (* the matching entry says `, after` *)
define policy(S, judg, X) : Policy                builtin   (* the policy of the `recursive X by POLICY` entry whose pattern matches judg; `equal` when none (rsparse.sml:1003) *)
define ordered(S, premises) : Premises            builtin   (* the premises not marked after, in their order, then those marked after (rsparse.sml:1424) *)
define last premises : Prem                       builtin   (* the last premise *)
define plain A : bool                             builtin   (* A is written without an operation of the book (rsparse.sml:934 noOps) *)
define passes(judg', judg) : bool                 builtin   (* the state passes through from the premise judg' to the conclusion judg: both implicit, or both explicit with the same output state, and the called judgement under the state convention if the caller is, or under none (rsparse.sml:939) *)
define dynamic J : bool                           builtin   (* J is a judgement of the dynamic semantics *)
define shape cond : Shape                         builtin   (* the relation of a side condition: #instantiation for >, #equation, #notin, #membership, #matching, #functor, #forall, #iterated; #other for the rest *)

(* --------------------------------------------------------------------- *)
(* The mode analysis (rsparse.sml:1357 analyse): starting from the        *)
(* conclusion's inputs and phrase as determined, the premises in order,   *)
(* the after ones last; a judgement premise needs its inputs determined   *)
(* and determines its outputs; a side condition's kind follows from its   *)
(* shape, the table's entry and what is determined where it stands; an    *)
(* output of the conclusion nothing determines is fresh (reading           *)
(* 2.instantiate).  A rule's result is the kinds of its premises, K, and  *)
(* its fresh outputs, F.                                                   *)
(* --------------------------------------------------------------------- *)

judgement S |- body => K, F              "Rules"
judgement S |- body => tl                "The tail shape"
judgement S, D |- premises => K, D'      "Premise lists"
judgement S, D |- prem => kind, D'       "Premises"
judgement S, D |- judg => D'             "Judgement premises"
judgement S, D, e |- cond => kind, D'    "Side conditions"

rule M1 "a rule"
  J = judge(S, judg)      D = names(Ins judg) union names(Ph judg)      premises' = ordered(S, premises)
  S, D |- premises' => K, D'      F = names(Outs judg) \ D'
  ------------------------------------------------------------------------------------------------------
  S |- premises dashes judg note => K, F
  comment "The conclusion names the judgement (undefined: the rule is dropped) and determines its inputs, its phrase and an explicit state; the premises run in order with the after ones last; an output no premise determines is a fresh variable (rsparse.sml:1429, reading 2.instantiate: rules 11, 32, 34, 38)."

rule M2 "no premises"
  -----------------------------
  S, D |- => {}, D

rule M3 "the premises in order"
  S, D |- prem => kind, D'      S, D' |- premises => K, D''
  ------------------------------------------------------------
  S, D |- prem gap premises => {prem |-> kind} + K, D''
  comment "What a premise determines is determined for the premises after it (rsparse.sml:1410 doPrem)."

rule M4 "the last premise"
  S, D |- prem => kind, D'
  ---------------------------------------
  S, D |- prem => {prem |-> kind}, D'

rule M5 "a judgement premise"
  negated judg = false      names(Outs judg) inter names(Ins judg) = {}      S, D |- judg => D'
  ---------------------------------------------------------------------------------------------
  S, D |- judg => #judgement, D'

rule M6 "a recursive judgement premise"
  X in names(Outs judg)      X in names(Ins judg)      names(Ins judg) \ {X} subset D      D' = D union names(Outs judg)
  ------------------------------------------------------------------------------------------------------------------------
  S, D |- judg => rec X, D'
  comment "An output metavariable occurs among the inputs (rules 17, 26, 71): the engine runs the premise with a skeleton of X as that input and agrees the output with it afterwards by the policy of the table's recursive entry, `equal` when none (rsparse.sml:1003, :1412)."

rule M7 "a negated judgement premise"
  negated judg = true      names(Ins judg) subset D
  ----------------------------------------------------
  S, D |- judg => #negated, D
  comment "Rule 187's =/=>: the inputs must be determined; there are no outputs (rsparse.sml:802)."

rule M8 "an indexed family"
  S, D |- judg => D'
  --------------------------------------------------
  S, D |- judg gap (1 <= i <= k) => #family, D'
  comment "Rule 46: the inputs must be determined, the outputs are the vectors of the members' (rsparse.sml:1419)."

rule M9 "a judgement premise's dataflow"
  names(Ins judg) subset D      D' = D union names(Outs judg)
  ---------------------------------------------------------------
  S, D |- judg => D'
  comment "An input not yet determined is the warning `input metavariable(s) ... not yet determined` (rsparse.sml:1415); the outputs, and an explicit output state, are determined after it."

rule M10 "a side condition"
  e = table(S, cond)      S, D, e |- cond => kind, D'
  ------------------------------------------------------
  S, D |- cond => kind, D'
  comment "The premise table's entry for the condition, then its shape and the dataflow decide the kind (rsparse.sml:1380 condKind); a `function`, `check` or `lookup` entry is listed for the reader, the dataflow decides."

rule M11 "instantiation and enrichment are generators"
  names(term) subset D      D' = D union names(term')
  ----------------------------------------------------
  S, D, e |- term > term' => #generator, D'
  comment "sigma > tau (reading 2.instantiate): sigma must be determined (else the warning `generator ... not determined`), the metavariables of tau are determined by it, as fresh unification variables the later premises solve; E > E'' of rule 54 reads the same (rsparse.sml:1382)."

rule M12 "a membership the table marks generator chooses the member"
  names(term') subset D      D' = D union names(term)
  ----------------------------------------------------
  S, D, #generator |- term in term' => #generator, D'
  comment "t in {t1, ..., tn} of rule 78 (reading 78.choice): the set must be determined, t is chosen (rsparse.sml:1400)."

rule M13 "an equation the table marks fresh determines the name"
  D' = D union {X}
  ----------------------------------------------------
  S, D, new X |- term = term' => new X, D'
  comment "The premise is satisfied by the next name of X's class (readings 17.fresh, 99.fresh, 130.fresh); rsparse.sml:1388."

rule M14 "an equation the table marks check, on determined objects"
  names(term) union names(term') subset D
  -------------------------------------------
  S, D, #check |- term = term' => #check, D

rule M15 "an equation the table marks check, on undetermined objects, is delayed"
  names(term) union names(term') \ D <> {}
  --------------------------------------------
  S, D, #check |- term = term' => #delayed, D
  comment "The warning `check ... on undetermined ...; delayed` (rsparse.sml:1389): the condition is evaluated once its objects are determined, at the latest at the end of the top-level declaration."

rule M16 "an equation whose right side is determined is a function from it"
  e in {#generator, #function, #lookup, #infer}      names(term') subset D      D' = D union names(term)
  ----------------------------------------------------------------------------------------------------------
  S, D, e |- term = term' => #function, D'
  comment "The right side is evaluated and unified with the left, which it determines (rsparse.sml:1391); a `lookup` entry says the equation fails the rule when the lookup is undefined."

rule M17 "an equation whose left side alone is determined is a function from it"
  e in {#generator, #function, #lookup, #infer}      names(term') \ D <> {}      names(term) subset D      D' = D union names(term')
  -------------------------------------------------------------------------------------------------------------------------------------
  S, D, e |- term = term' => #function', D'
  comment "function(rev) in the census: the left side is evaluated and unified with the right (rsparse.sml:1392)."

rule M18 "an equation with neither side determined is delayed"
  e in {#generator, #function, #lookup, #infer}      names(term') \ D <> {}      names(term) \ D <> {}
  ----------------------------------------------------------------------------------------------------------
  S, D, e |- term = term' => #delayed, D
  comment "The warning `side condition ...: neither side determined; delayed` (rsparse.sml:1393)."

rule M19 "a notin the table marks fresh determines the name"
  D' = D union {X}
  --------------------------------------------------------
  S, D, new X |- term notin term' => new X, D'
  comment "a notin Dom(mem of s), en notin ens of s (rules 99, 130): the name is new (rsparse.sml:1396)."

rule M20 "a notin on determined objects is a check"
  e in {#generator, #function, #check, #lookup, #infer}      names(term) union names(term') subset D
  ----------------------------------------------------------------------------------------------------
  S, D, e |- term notin term' => #check, D

rule M21 "a notin on undetermined objects is delayed"
  e in {#generator, #function, #check, #lookup, #infer}      names(term) union names(term') \ D <> {}
  ----------------------------------------------------------------------------------------------------
  S, D, e |- term notin term' => #delayed, D

rule M22 "signature matching determines the matched environment"
  D' = D union names(term')
  -----------------------------------------------------------
  S, D, e |- term >= term' lt term'' => #function, D'
  comment "Sigma >= E' < E (5.6, rule 52): E' is computed from Sigma and E (rsparse.sml:1398, reading 5.6.match)."

rule M23 "functor signature instantiation determines the instance"
  D' = D union names(term') union names(term''')
  ---------------------------------------------------------------------
  S, D, e |- term >= term' , term'' > term''' => #function, D'
  comment "Phi >= (E, (T') E'), E > E'' of rule 54 (rsparse.sml:1399)."

rule M24 "a forall over a determined set is a check"
  names(term) subset D
  ----------------------------------------------------------
  S, D, e |- forall tatom in term , cond => #check, D

rule M25 "a forall over an undetermined set is delayed"
  names(term) \ D <> {}
  ----------------------------------------------------------
  S, D, e |- forall tatom in term , cond => #delayed, D
  comment "rsparse.sml:1384: the set alone decides; the body is evaluated for each member."

rule M26 "an iterated family: each member as the first"
  S, D, e |- cond => kind, D'      S, D', e |- cond' => kind', D''
  -----------------------------------------------------------------
  S, D, e |- cond ... cond' => #delayed, D''
  comment "C(longstrid1) = E1 ... C(longstridn) = En (rules 22, 121): what the members determine is determined; the family runs as one delayed condition over the vector (rsparse.sml:1386)."

rule M27 "any other condition on determined objects is a check"
  shape cond notin {#instantiation, #equation, #notin, #matching, #functor, #forall, #iterated}      shape cond <> #membership or e <> #generator
  names(cond) subset D
  ------------------------------------------------------------------------------------------------------------------------------------------
  S, D, e |- cond => #check, D
  comment "t admits equality, TE maximises equality, phi(E) well-formed, X subset Y, X <> Y, COND or COND, t in T not marked generator (rsparse.sml:1407)."

rule M28 "any other condition on undetermined objects is delayed"
  shape cond notin {#instantiation, #equation, #notin, #matching, #functor, #forall, #iterated}      shape cond <> #membership or e <> #generator
  names(cond) \ D <> {}
  ------------------------------------------------------------------------------------------------------------------------------------------
  S, D, e |- cond => #delayed, D
  comment "The warning `check ... on undetermined ...; delayed` (rsparse.sml:1408)."

rule T1 "the tail shape"
  S |- premises dashes judg note => K, F      J = judge(S, judg)      dynamic J = true      judg' = last premises
  K(judg') = #judgement      Outs judg' = Outs judg      Outs judg <> ()      plain(Outs judg)      passes(judg', judg)
  ------------------------------------------------------------------------------------------------------------------
  S |- premises dashes judg note => #tail
  comment "A dynamic rule whose last premise is a judgement premise, not recursive and not negated, whose outputs are exactly the conclusion's, written without an operation, and whose state passes through (rsparse.sml:939 tailShape): the engine runs it under the tail-call schema when the execution table declares it (`tail rule L`, reading engine.tail); --check-spec reports the declared rules against those of the shape."

(* --------------------------------------------------------------------- *)
(* The search (engine.sml:835 solve1, :890 runGroup, :970 runShared,     *)
(* :1023 deliver): a goal of a judgement is derived by a rule whose        *)
(* conclusion unifies with it, the rules in rule order, the premises left *)
(* to right, under the state convention and the exception convention of   *)
(* the loaded specification.  The objects of the dynamic semantics are    *)
(* the engine's: a rule as loaded and the environment of its application. *)
(* --------------------------------------------------------------------- *)

semantics dynamic

objects
  Rule R          = Judg, Body, Kinds               (* a rule as loaded: its judgement, its premises and conclusion, the kinds of its premises (rules.sml rule; engine.sml:72 infoOf) *)
  Subst theta     = Name -fin-> Object              (* the environment of a rule application: its metavariables bound to objects or to unification variables (engine.sml:99 env); theta(A) is A with its metavariables replaced *)
  State s                                           (* the state of the loaded specification, the memory and the exception names, threaded by the state convention *)
  Pack p                                            (* a packet of the loaded specification: an exception raised, which the exception convention returns *)

define rules(S, J) : Rules                        builtin   (* the rules of the judgement J of S in rule order, those whose conclusion's phrase can match the goal's (engine.sml:578 rulesForGoal, reading engine.index) *)
define unify(R, ins, phrase) : Subst              builtin   (* the environment in which the conclusion of R unifies with the goal, its phrase first and then its inputs (engine.sml:843); undefined when they do not unify, and R is not a member of the group *)
define Prems R : Premises                         builtin   (* the premises of R *)
define Concl R : Prem                             builtin   (* the conclusion of R *)
define Kinds R : Kinds                            builtin   (* the kinds of the premises of R, as the mode analysis gives them (S |- body => K, F) *)
define extend(theta, A, v) : Subst                builtin   (* theta extended by unifying the terms A, the output patterns of a premise, with the objects v delivered to it (engine.sml:1047); undefined when they do not unify, and the member fails *)
define instantiate(theta, term, term') : Subst    builtin   (* reading 2.instantiate: the bound variables of the scheme term become fresh unification variables and the instance is unified with term' (builtins.sml instantiate) *)
define next(S, X) : Object                        builtin   (* the next name of X's class: the three counters of the engine (readings 17.fresh, 99.fresh, 130.fresh) *)
define holds(theta, cond) : bool                  builtin   (* the condition evaluated on the objects theta gives its terms, the book's operations by their implementations (engine.sml:302 evalCondK) *)
define defer(theta, cond) : Subst                 builtin   (* theta with cond pending: it is evaluated when its objects are determined, at the latest at the end of the top-level declaration (engine.sml:1108 resolvePending; reading engine.pending) *)
define agree(A, v, policy) : bool                 builtin   (* the output of a recursive premise agrees with its skeleton: unified for `equal`, the type names agreed for `by tynames` (engine.sml:1052; modules.sml agreeTyNames) *)

judgement S, J, ins |- phrase => outs                  under state, packets   "Goals"
judgement S, R, theta |- premises => theta'            under state, packets   "The premises of a rule"
judgement S, R, theta |- prem => theta'                under state, packets   "A premise"
judgement S, R, theta, kind |- judg => theta'          under state, packets   "A judgement premise"
judgement S, R, theta, kind |- cond => theta'          under state            "A side condition"

(* The conventions of 6.7, as the engine expands them for every rule of a judgement under them (engine.sml:766
   advanceSides, :1069 the packets): the state of the loaded specification threads through the premises of these rules,
   written without it, left to right, and a goal whose outputs are a packet aborts the premises after it and is the
   result of the rule, except in the rules the loaded specification exempts (`convention packets ... except rule L`). *)
convention state s : State
convention packets p : Pack

rule E1 "a goal"
  R in rules(S, J)      theta = unify(R, ins, phrase)      premises' = ordered(S, Prems R)
  S, R, theta |- premises' => theta'      outs = theta'(Outs(Concl R))
  ----------------------------------------------------------------------------------------
  S, J, ins |- phrase => outs
  comment "The rules of J whose conclusion unifies with the goal are its members, started in rule order (engine.sml:843); each runs its premises left to right, the after ones last, and the outputs are the conclusion's in the environment the premises leave. The static search backtracks over the members and the choice points inside them (reading engine.order); the dynamic semantics takes the first derivation (reading engine.first); members at the same judgement premise share its derivation (reading engine.share)."

rule E2 "no premises"
  ---------------------------
  S, R, theta |- => theta

rule E3 "the premises in order"
  S, R, theta |- prem => theta'      S, R, theta' |- premises => theta''
  -------------------------------------------------------------------------
  S, R, theta |- prem gap premises => theta''

rule E4 "the last premise"
  S, R, theta |- prem => theta'
  -------------------------------
  S, R, theta |- prem => theta'

rule E5 "a judgement premise, by its kind"
  K = Kinds R      kind = K(judg)      S, R, theta, kind |- judg => theta'
  --------------------------------------------------------------------------
  S, R, theta |- judg => theta'

rule E6 "a side condition, by its kind"
  K = Kinds R      kind = K(cond)      S, R, theta, kind |- cond => theta'
  --------------------------------------------------------------------------
  S, R, theta |- cond => theta'

rule E7 "a judgement premise is a goal"
  J' = judge(S, judg)      ins' = theta(Ins judg)      phrase' = theta(Ph judg)      S, J', ins' |- phrase' => outs'
  theta' = extend(theta, Outs judg, outs')
  ----------------------------------------------------------------------------------------------------------------
  S, R, theta, #judgement |- judg => theta'
  comment "The premise's inputs and phrase in the environment are the goal; its outputs are unified with the premise's output patterns (engine.sml:970 runShared, :1023 deliver); a goal of the dynamic semantics takes its first derivation and is not re-entered when a later premise fails (reading engine.first)."

rule E8 "a recursive judgement premise"
  J' = judge(S, judg)      theta1 = theta + {X |-> skeleton(theta(Ph judg))}      ins' = theta1(Ins judg)      phrase' = theta(Ph judg)
  S, J', ins' |- phrase' => outs'      theta' = extend(theta, Outs judg, outs')      agree(theta'(X), theta1(X), policy(S, judg, X))
  ------------------------------------------------------------------------------------------------------------------------------------
  S, R, theta, rec X |- judg => theta'
  comment "Rules 17, 26 and 71: the input occurrence of X is a skeleton of the phrase (the type structures of a datbind with fresh names, the variables of a valbind with fresh types: builtins.sml skeleton), the output must agree with it (engine.sml:977, :1052)."

rule E9 "a negated judgement premise holds when its judgement has no derivation"
  J' = judge(S, judg)      ins' = theta(Ins judg)      phrase' = theta(Ph judg)      S, J', ins' |- phrase' =/=>
  --------------------------------------------------------------------------------------------------------------
  S, R, theta, #negated |- judg => theta
  comment "Rule 187: the elaboration is attempted, its first derivation, and the rule applies when there is none (engine.sml:993 negate)."

rule E10 "an indexed family: each member in turn"
  J' = judge(S, judg)      ins' = theta(Ins judg)      phrase^(k) = theta(Ph judg)      S, J', ins' |- phrasei => outsi  (1 <= i <= k)
  theta' = extend(theta, Outs judg, outs^(k))
  -----------------------------------------------------------------------------------------------------------------------------------
  S, R, theta, #family |- judg => theta'
  comment "Rule 46: the phrases of the vector are solved in order with the same inputs; the vector of the results is the premise's output (engine.sml:902)."

rule E11 "a generator instantiates"
  theta' = instantiate(theta, term, term')
  --------------------------------------------------
  S, R, theta, #generator |- term > term' => theta'
  comment "sigma > tau: the bound variables of sigma become fresh unification variables, the instance is unified with tau, and the later premises solve them (reading 2.instantiate; engine.sml:500 runSide)."

rule E12 "a membership generator chooses a member"
  v in theta(term')      theta' = extend(theta, term, v)
  -------------------------------------------------------
  S, R, theta, #generator |- term in term' => theta'
  comment "Rule 78: the members in order, the first that the remaining premises accept (reading 78.choice)."

rule E13 "a fresh name"
  v = next(S, X)      theta' = theta + {X |-> v}
  --------------------------------------------------
  S, R, theta, new X |- cond => theta'

rule E14 "a function computes the left side from the right"
  v = theta(term')      theta' = extend(theta, term, v)
  ------------------------------------------------------
  S, R, theta, #function |- term = term' => theta'
  comment "The right side is evaluated, the book's operations by their implementations, and unified with the left; a lookup that is undefined fails the member (engine.sml:346 evalCondK1)."

rule E15 "a function computes the right side from the left"
  v = theta(term)      theta' = extend(theta, term', v)
  ------------------------------------------------------
  S, R, theta, #function' |- term = term' => theta'

rule E16 "a check"
  holds(theta, cond)
  ------------------------------------------
  S, R, theta, #check |- cond => theta
  comment "Evaluated where it stands; false fails the member, with the explanation the trace prints (engine.sml:626 explain)."

rule E17 "a delayed condition is pending"
  ------------------------------------------------------
  S, R, theta, #delayed |- cond => defer(theta, cond)
  comment "Kept on the pending list and evaluated when its objects are determined; a condition still pending at the end of the top-level declaration is tried then, and one that is false or still undetermined rejects the declaration (engine.sml:1108 resolvePending; reading engine.pending)."

(* --------------------------------------------------------------------- *)
(* execution: the modes of the judgements above, for the reader; the      *)
(* generators of the search (which rule, which member, which output       *)
(* metavariable), and the rules of this file that run under the tail-call *)
(* schema.                                                                 *)
(* --------------------------------------------------------------------- *)

execution
  mode S |- body => K, F                     : in in out out
  mode S |- body => tl                       : in in out
  mode S, D |- premises => K, D'             : in in in out out
  mode S, D |- prem => kind, D'              : in in in out out
  mode S, D |- judg => D'                    : in in in out
  mode S, D, e |- cond => kind, D'           : in in in in out out
  mode S, J, ins |- phrase => outs           : in in in in out
  mode S, R, theta |- premises => theta'     : in in in in out
  mode S, R, theta |- prem => theta'         : in in in in out
  mode S, R, theta, kind |- judg => theta'   : in in in in in out
  mode S, R, theta, kind |- cond => theta'   : in in in in in out
  premise  J = judge(S, judg)                lookup      (* undefined: the rule is dropped (rsparse.sml:1104) *)
  premise  X in names(Outs judg)             generator   (* rule M6: X ranges over the outputs that occur among the inputs *)
  premise  R in rules(S, J)                  generator   (* rule E1: the rules in rule order (reading engine.order) *)
  premise  theta = unify(R, ins, phrase)     lookup      (* undefined when the conclusion does not unify: the rule is not a member *)
  premise  v in theta(term')                 generator   (* rule E12: the members in order *)
  tail rule E3, E4, E5, E6                   (* the last premise's environment is the conclusion's *)

(* --------------------------------------------------------------------- *)
(* reading: what the engine does beside the rules (docs/spec.md, "What is *)
(* not in the language"), each named and attached to the rule it decides. *)
(* --------------------------------------------------------------------- *)

reading engine.order "the rules of a judgement are tried in rule order, the static search backtracking over a trail"
  engine backtrack
  Rule E1's generator R in rules(S, J) yields the rules in the order of
  the text (engine.sml:843); the static search returns to its choice
  points on failure, undoing the bindings made since (specunify.sml, the
  trail), so that a rule whose premises fail yields to the next rule.

reading engine.first "the dynamic semantics takes the first derivation"
  engine first
  A goal of the dynamic semantics (and a |-STAT or |-DYN premise of the
  Programs rules) takes its first derivation and does not return to the
  choice points inside it when a later premise fails (engine.sml:867
  solveFirst): the trail above its entry is dropped, and a loop runs in
  bounded space with the tail-call schema.

reading engine.share "premise-prefix sharing"
  engine share
  The members of a group whose next premise is the same judgement call
  share one derivation of it (engine.sml:890 runGroup, :970 runShared):
  rules 102 and 103, or 109 and 111, evaluate their common prefix once,
  and the result is delivered to every member whose output pattern
  accepts it, in rule order (:1023 deliver).  Nothing in a rule's text
  says this; it changes nothing a derivation shows.

reading engine.tail "the tail-call schema"
  engine tail
  A rule the execution table declares `tail rule L` that is of the tail
  shape (S |- body => #tail, rule T1) runs its last premise in tail
  position (engine.sml:945 runTail): the group of members waiting for the
  result becomes a frame of the continuation, dropped when every result
  the judgement can give passes through it unchanged (:703 frameDead), so
  that a loop of a million iterations runs in bounded space (D7).  A
  declared rule not of the shape is not run so, and --check-spec says so.

reading engine.index "the rules of a judgement are indexed by the constructor of their conclusion's phrase"
  engine index
  rules(S, J) tries only the rules whose conclusion's phrase can match the
  goal's, in rule order (engine.sml:578 rulesForGoal; a rule whose phrase
  is a bare metavariable, rule 65, is in every group), and the members of
  a shared premise are filtered by the head of the delivered value before
  any unification (:1032): the same members as unifying every conclusion
  would start, in the same order.

reading engine.pending "delayed side conditions are evaluated at the end of the top-level declaration"
  engine pending
  A condition the mode analysis marks delayed (rules M15, M18, M21, M25,
  M28) is kept pending when its objects are not determined where it stands
  (rule E17); the engine tries the pending list when a top-level
  declaration has elaborated, before the readings E.default and
  4.11.records settle it, and a condition that is false or still
  undetermined then rejects the declaration (engine.sml:1108
  resolvePending, specmain.sml settle).

(* ===================================================================== *)
(* Census (printed by `bin/runespec spec/runespec/runespec.rs --check-spec`; *)
(* spec/notes/M12-self.md has the numbers): the grammar's productions;   *)
(* the rules of the mode system M1-M28 and T1 (static), of the search    *)
(* E1-E17 (dynamic); 6 static and 5 dynamic judgements; 25 defines, all  *)
(* builtin; 2 conventions; 6 readings; 17 parsing lines; 0 loader        *)
(* warnings, 0 mode warnings, 0 undetermined outputs.                     *)
(* ===================================================================== *)
