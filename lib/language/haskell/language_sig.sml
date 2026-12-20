(* The language a module of Haskell is read and checked under (the
   haskell2010 roadmap's D4, D5, D7, D8 and D10): an edition, the Report of
   Haskell 98 or of Haskell 2010, and the set of names it has, GHC 9.14.1's
   LANGUAGE names that rhc's table knows, resolved once from the command line
   and the module's header, as GHC resolves them. The edition is a base, the
   last named winning; a step turns a name on or off, at once with what GHC
   says the name implies, and the steps are replayed over the edition's own
   names in the order they are written, the command line's first, then the
   header's. rhc's features are the names it implements, and rhc's own
   options, which no pragma can name.

   Every stage asks a module's language whether it has a feature (`has`),
   the lexer and the parser of the file they read, the checker and HsLint of
   the module a binding belongs to; never a setting of the run. A unit's key
   holds each member's features in a canonical form, without the edition
   (`key`), Haskell 98's own as nothing, so that two spellings of one set
   are one key and a store of Haskell 98's keeps its keys.

   A name a command line or a pragma writes is read by `read` against the
   closed table: an edition, a name of the table or its `No` form, which rhc
   supports, accepts as inert or does not support, Safe Haskell's markers, or
   a name rhc does not know. In a module whose edition is Haskell 98 the
   header's names other than the editions are not read at all (`ofHeader`,
   D6), as the 98 Report asks of a pragma an implementation does not handle;
   the command line's steps apply to every module of the program alike. The
   library is read under its own language, whatever the program's.

   Area: Compiler and languages *)
signature HS_LANGUAGE =
sig
  (* The Reports rhc reads a module by. *)
  datatype edition =
      Haskell98
    | Haskell2010

  (* A rule a stage of rhc tests, which a module's language has or not.

     Haskell 2010's are on in its edition, Haskell 98's n+k patterns in
     Haskell 98's, and the Reports' rules that GHC names (DatatypeContexts,
     FieldSelectors, ImplicitPrelude, TraditionalRecordSyntax,
     MonomorphismRestriction, and StarIsType, the kind of types as `*`)
     in both, so that only their `No` forms change a module; the setting
     of a cycle, its one `default`, is
     rhc's own option, set from the command line alone (the roadmap's D8),
     and a cycle's modules agree on it. The extensions (the roadmap's M19,
     M21, M22, M23, M24 and M27) are off unless a module asks for them;
     turning on MultiParamTypeClasses turns on ConstrainedClassMethods,
     FunctionalDependencies MultiParamTypeClasses and so
     ConstrainedClassMethods, FlexibleInstances TypeSynonymInstances,
     ScopedTypeVariables and LiberalTypeSynonyms ExplicitForAll,
     RecordWildCards and DuplicateRecordFields DisambiguateRecordFields, and
     Strict StrictData, as GHC's implications do. TypeOperators implies
     ExplicitNamespaces, a name rhc does not support, which stands in the
     set as no feature: its `type` in an import or export list is refused
     where it is written (the roadmap's C4). StandaloneKindSignatures'
     NoCUSKs changes nothing, as rhc has no kind polymorphism for a
     complete kind signature to decide. *)
  datatype feature =
      AllowAmbiguousTypes        (* a context on a variable the type lacks, a method's type without its class's (M24) *)
    | BangPatterns               (* `!p`, a pattern that forces its value, and `!p = e`, a strict local binding: a
                                    prefix `!` a bang (HsToken.BANG), never the operator *)
    | BinaryLiterals             (* `0b101`, a binary integer literal, which the Report reads as `0` then `b101` *)
    | BlockArguments             (* `do`, a lambda, `let`, `if` and `case` as an argument without parentheses *)
    | ConstrainedClassMethods    (* a method's context constrains its class's variables (M22) *)
    | Cpp                        (* the C preprocessor's directives, read before the module is lexed (M20; HsCpp) *)
    | CycleDefaultScc            (* one `default` and Rule 2 for a cycle of modules: --cycle-default=scc (98's D30) *)
    | DatatypeContexts           (* a context on `data` and `newtype` (2010's 4.2.1); its No form refuses one *)
    | DeriveAnyClass             (* `deriving` of a class chapter 11 does not name, as an instance of no method *)
    | DefaultSignatures          (* `default m :: t` in a class, a default method's own context *)
    | DeriveFunctor              (* `deriving Functor`, `fmap` over a type's last parameter *)
    | DerivingStrategies         (* `deriving stock`, `anyclass` or `newtype`, and several `deriving` clauses *)
    | DerivingVia                (* `deriving C via t`, an instance that is t's at the type's representation *)
    | DisambiguateRecordFields   (* a field of `C {f = e}` one of C's, and an update's fields among the fields alone *)
    | DoAndIfThenElse            (* `then` and `else` after a semicolon (2010's 3.14) *)
    | DuplicateRecordFields      (* one name for fields of several types of a module, an update told by its fields *)
    | EmptyCase                  (* a `case` or `\case` of no alternatives, its scrutinee forced (M7's empty types) *)
    | EmptyDataDecls             (* a data declaration without constructors (2010's 4.2.1) *)
    | EmptyDataDeriving          (* Eq, Ord, Read and Show derived for a type without constructors *)
    | ExistentialQuantification  (* `forall a. C a => K a`: a constructor that hides types, its context on them (M25) *)
    | ExplicitForAll             (* `forall a b.` heading a signature's type, `forall` a keyword in types (M24) *)
    | FieldSelectors             (* a field is a function, its selector (2010's 3.15.1); its No form keeps it a field *)
    | FlexibleContexts           (* a context's assertion on any types, not a variable's alone (M22) *)
    | FlexibleInstances          (* an instance's head of any types, not a constructor at distinct variables (M22) *)
    | ForeignFunctionInterface   (* `foreign` declarations (2010's chapter 8) *)
    | FunctionalDependencies     (* a class's functional dependencies, `| a -> b` (M23) *)
    | GADTSyntax                 (* `data T a where { C :: t -> T a }`, a constructor by its signature, the Report's *)
    | GeneralizedNewtypeDeriving (* a newtype's instance that is its field's type's, the dictionary cast whole *)
    | HexFloatLiterals           (* `0x1.8p4`, a hexadecimal floating literal, its exponent of 2 *)
    | HierarchicalModules        (* a module name with dots (2010's 5.1), and --dotted-names in 98 (98's D35) *)
    | ImplicitPrelude            (* the Prelude's implicit import (2010's 5.6.1); its No form leaves it out *)
    | ImportQualifiedPost        (* `import M qualified`, the import `import qualified M` is *)
    | InstanceSigs               (* a method's signature in an instance, the head's variables over it (M24) *)
    | KindSignatures             (* `(a :: k)` binding a declaration's type variable at the kind `k` *)
    | LambdaCase                 (* `\case` alternatives and `\cases`, a lambda that matches *)
    | LexicalNegation            (* `-x` after no closing token a negation tighter than any operator; `- x` subtracts *)
    | LiberalTypeSynonyms        (* a synonym's application checked after expansion, a synonym an argument (M19g) *)
    | MonoLocalBinds             (* a local group generalised only where its free variables are closed (M27) *)
    | MonomorphismRestriction    (* Rule 1 and Rule 2 (4.5.5); its No form generalises a restricted group (M27) *)
    | MultiParamTypeClasses      (* a class of several parameters (M22) *)
    | MultiWayIf                 (* `if | g1 -> e1 | g2 -> e2`, guards as a function's, a layout context at the `|` *)
    | MultilineStrings           (* `"""` to `"""`, a string over lines, its common indentation removed *)
    | NamedFieldPuns             (* `C {f}` for `C {f = f}`, in a pattern, a construction and an update *)
    | NPlusKPatterns             (* n+k patterns (98's 3.17.2), which 2010 removes *)
    | NegativeLiterals           (* `-1` one literal where no closing token is before it, `fromInteger (-1)` *)
    | NondecreasingIndentation   (* a `do` block may open at its enclosing block's column (9.3's n > m, there n >= m) *)
    | NumDecimals                (* a floating literal of an integral value, `1e3`, an integer literal of `Num` *)
    | NumericUnderscores         (* `1_000`, underscores between a numeric literal's digits *)
    | OrPatterns                 (* `(p1; ...; pn)`, the first alternative that matches, none binding a variable
                                    (GHC 9.12's, judged from its guide: 9.4.7 has it not) *)
    | OverlappingInstances       (* every instance of the module overlappable and overlapping (M22) *)
    | OverloadedStrings          (* a string literal `fromString "..."`, of IsString's types (M22c) *)
    | ParallelListComp           (* `[e | qs1 | qs2]`, the branches' bindings zipped *)
    | PatternGuards              (* a guard of qualifiers (2010's 3.13) *)
    | PostfixOperators           (* a left section `(e op)` is `op e`, not 3.5's `\y -> e op y` *)
    | QualifiedDo                (* `M.do`, a `do` block whose `>>=`, `>>` and `fail` are the module `M`'s *)
    | RankNTypes                 (* `forall` inside a type, arguments checked against polytypes (M26) *)
    | RecordWildCards            (* `C {f1 = e1, ..}`, the fields not named each the variable of its name *)
    | RelaxedPolyRec             (* a signature cuts a dependency between bindings (2010's 4.5.1) *)
    | ScopedTypeVariables        (* a `forall`'s, a class's, an instance's variables over a body; `(p :: t)` (M24) *)
    | ShebangLine                (* a first line `#!`, as GHC allows one (the haskell2010 roadmap's D6), which 98 has not *)
    | StandaloneDeriving         (* `deriving instance cx => C t`, a derived instance apart from its type *)
    | StandaloneKindSignatures   (* `type T :: k`, a type's kind apart from its declaration (M19g) *)
    | StarIsType                 (* `*` in a kind is the kind of types; its No form refuses it, Data.Kind's `Type` left *)
    | Strict                     (* each match's outermost pattern a bang but a `~p`'s, which is `p`, and a local
                                    binding of no argument strict *)
    | StrictData                 (* a constructor's field strict unless `~t` marks it lazy, which only it allows *)
    | TraditionalRecordSyntax    (* records' syntax (2010's 3.15, 4.2.1); its No form refuses it *)
    | TupleSections              (* `(, e)` and `(e1, , e3)`, a tuple with components missing as a function *)
    | TypeApplications           (* `f @t`, a type for the next specified variable of `f`'s type (M24) *)
    | TypeOperators              (* operators in types, constructors all, `a + b` and `` a `T` b ``, and declared so *)
    | TypeSynonymInstances       (* an instance at a type synonym, expanded (M22) *)
    | UndecidableInstances       (* an instance's context past the Paterson conditions, a depth of 200 (M22) *)
    | UnicodeSyntax              (* Unicode symbols for `::`, `=>`, `->`, `<-`, `*` in a kind, and `forall` *)
    | ViewPatterns               (* `(e -> p)`: e applied to the value, and its result matched against p *)

  (* A step of a setting.

     `On f` and `Off f` turn a feature of rhc's own options on or off;
     `Written (on, n)` is the name `n` of the table, canonical, as its form
     was written, its implications after it where it is turned on. *)
  datatype step =
      On of feature
    | Off of feature
    | Written of bool * string

  (* A language resolved: its edition and its set of names. *)
  type t

  (* `ofEdition e` is the language of the edition `e`, no step after it. *)
  val ofEdition : edition -> t

  (* `resolve (e, steps)` is the language of the edition `e` with `steps`
     replayed over its own names, the first first.

     A name a step turns on is in it, with what it implies, one it turns
     off is not, whatever the steps before. *)
  val resolve : edition * step list -> t

  (* `edition t` is the edition of `t`, which only a message names. *)
  val edition : t -> edition

  (* `features t` is the features of `t`, in canonical order. *)
  val features : t -> feature list

  (* `names t` is the names of `t`, sorted.

     Its features' are among them, and those of the table rhc accepts or
     does not support that an implication turned on, which no stage reads. *)
  val names : t -> string list

  (* `has (t, f)` is whether `t` has the feature `f`. *)
  val has : t * feature -> bool

  (* `same (a, b)` is whether `a` and `b` have one set of features,
     whatever their editions. *)
  val same : t * t -> bool

  (* `canonical t` is the features of `t` as text: their names in order of
     their names, joined by commas, without the edition. *)
  val canonical : t -> string

  (* `key t` is what a unit's key holds of a member under `t`.

     It is nothing where `t`'s features are Haskell 98's own, and its
     canonical form in braces otherwise, the empty set's among them. *)
  val key : t -> string

  (* `editionName e` is the name of `e` that a pragma writes. *)
  val editionName : edition -> string

  (* `featureName f` is the name of `f` in a canonical form and in a
     message: the name a pragma writes, or for rhc's own, the option that
     sets it. *)
  val featureName : feature -> string

  (* ---- Names ---- *)

  (* What rhc makes of a form of a name of the table (D7). *)
  datatype use =
      Supported     (* rhc implements it *)
    | Inert         (* accepted, setting nothing of its own; what it implies is a step all the same *)
    | Unsupported   (* known, and not implemented by rhc: an error *)

  (* `useOf name` is what rhc makes of `name` as written, a name of the
     table or its `No` form.

     It is NONE for an edition, a mode of Safe Haskell, or a name the table
     does not have. *)
  val useOf : string -> use option

  (* What a name written on the command line or in a pragma means. *)
  datatype reading =
      Edition of edition              (* an edition rhc reads by, which replaces the edition *)
    | Steps of step list              (* a name of the table or its `No` form that rhc accepts *)
    | Marker of string                (* Trustworthy or Unsafe, Safe Haskell's markers, which nothing reads *)
    | NotSupported of string * string (* a name rhc knows and does not support: what it is, and why not *)
    | Unknown of string list          (* a name rhc does not know, and the nearest it does *)

  (* `read name` is what `name` means, as it is written: names are
     case-sensitive. *)
  val read : string -> reading

  (* `replay (base, written)` is GHC's resolution of the names `written`,
     in order, over the names `base`, whatever rhc makes of them.

     A name or its `No` form is its canonical name turned on, at once with
     what it implies, or off, what it implied staying; an edition, a mode of
     Safe Haskell or a name rhc does not know is no step. It is what
     `resolve` does over an edition's own names, and what E13's model of GHC
     does, which hs/language/resolution holds to GHC's answers. *)
  val replay : string list * string list -> string list

  (* `deprecation name` is the warning GHC gives where `name` is written,
     where GHC deprecates its form. *)
  val deprecation : string -> string option

  (* `refusal (name, place)` is the message of an error at `name`, which
     `read` reads as not supported or unknown, written in `place`.

     `place` says where it was written: the module's header, `-X`. It is
     NONE where `read` reads the name otherwise. *)
  val refusal : string * string -> string option

  (* ---- Hints (D11) ---- *)

  (* What would allow a construct a module's language refuses, in GHC's
     three shapes: a name, any of several, all of several.

     A name is the table's, or HierarchicalModules, which `--dotted-names`
     and Haskell 2010 give. *)
  datatype wants =
      One of string
    | AnyOf of string list
    | AllOf of string list

  (* `hint (t, wants)` is the line a refusal adds for a construct that
     `wants` would allow, in a module of `t`, which a diagnostic gives after
     its first line.

     It names each name, says which rhc does not support, and how to turn
     the rest on: in a module of Haskell 98 by `-X` on the command line, or
     the edition where Haskell 2010 has them, never by a pragma, which such a
     module's header does not read (D6); in any other by a LANGUAGE pragma
     or `-X`. A hint is given only where rhc refuses already, so that it
     changes nothing rhc accepts. *)
  val hint : t * wants -> string

  (* ---- A module's language ---- *)

  (* The setting the command line gives every module of a program: an
     edition and steps.

     The edition is the last it names (`--language=`, `-XHaskell2010`),
     haskell98 where it names none; the steps are in its order (`-X`,
     `--dotted-names`, `--cycle-default=`). *)
  type setting = {edition : edition, steps : step list}

  (* `ofSetting s` is the language the setting `s` gives a module whose
     header names nothing. *)
  val ofSetting : setting -> t

  (* `settingKey s` is the setting `s` as text, nothing for Haskell 98
     with no step: what decides how a header is read beside its text. *)
  val settingKey : setting -> string

  (* A name of the header refused: its offset in the module's text, and
     why. *)
  exception Refused of int * string

  (* `ofHeader (s, names)` is the language of a module under the setting
     `s` whose header's pragmas write `names`, and their warnings.

     Each name is given with its offset in the module's text, in order. The
     edition is the last the header names, else `s`'s. Where it is Haskell
     98, the header's other names are dropped unread, but an edition rhc does
     not support, and there is no warning; else each is read, its steps
     after `s`'s, and a deprecated name is warned of at its offset.

     Raises: `Refused` at an edition rhc does not support; and in a module
     whose edition is not Haskell 98, at a name rhc does not know or does not
     support, or at a second mode of Safe Haskell unlike the first; with the
     name's offset and why (12.3: a request rhc cannot honour fails). *)
  val ofHeader : setting * {name : string, at : int} list -> {language : t, warnings : (int * string) list}
end
