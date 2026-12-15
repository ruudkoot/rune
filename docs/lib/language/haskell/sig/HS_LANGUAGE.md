# signature HS_LANGUAGE

[Haskell 98 front end](../README.md) &rsaquo; Languages &rsaquo; **HS_LANGUAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/language\_sig.sml](../../../../../lib/language/haskell/language_sig.sml) |

## Synopsis

```sml
signature HS_LANGUAGE
structure HsLanguage :> HS_LANGUAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HsLanguage`](../str/HsLanguage.md) |  | [lib/language/haskell/language.sml](../../../../../lib/language/haskell/language.sml) |

The language a module of Haskell is read and checked under (the
haskell2010 roadmap's D4, D5, D7, D8 and D10): an edition, the Report of
Haskell 98 or of Haskell 2010, and the set of names it has, GHC 9.14.1's
LANGUAGE names that rhc's table knows, resolved once from the command line
and the module's header, as GHC resolves them. The edition is a base, the
last named winning; a step turns a name on or off, at once with what GHC
says the name implies, and the steps are replayed over the edition's own
names in the order they are written, the command line's first, then the
header's. rhc's features are the names it implements, and rhc's own
options, which no pragma can name.

Every stage asks a module's language whether it has a feature ([`has`](#val-has)),
the lexer and the parser of the file they read, the checker and HsLint of
the module a binding belongs to; never a setting of the run. A unit's key
holds each member's features in a canonical form, without the edition
([`key`](#val-key)), Haskell 98's own as nothing, so that two spellings of one set
are one key and a store of Haskell 98's keeps its keys.

A name a command line or a pragma writes is read by [`read`](#val-read) against the
closed table: an edition, a name of the table or its `No` form, which rhc
supports, accepts as inert or does not support, Safe Haskell's markers, or
a name rhc does not know. In a module whose edition is Haskell 98 the
header's names other than the editions are not read at all ([`ofHeader`](#val-ofheader),
D6), as the 98 Report asks of a pragma an implementation does not handle;
the command line's steps apply to every module of the program alike. The
library is read under its own language, whatever the program's.

## Contents

[Names](#names) &middot;
[Hints (D11)](#hints-d11) &middot;
[A module's language](#a-modules-language)

## Interface

<pre>
signature HS_LANGUAGE =
sig
  datatype <a href="#type-edition">edition</a> =
      <a href="#con-haskell98">Haskell98</a>
    | <a href="#con-haskell2010">Haskell2010</a>
  datatype <a href="#type-feature">feature</a> =
      <a href="#con-allowambiguoustypes">AllowAmbiguousTypes</a>
    | <a href="#con-bangpatterns">BangPatterns</a>
    | <a href="#con-binaryliterals">BinaryLiterals</a>
    | <a href="#con-blockarguments">BlockArguments</a>
    | <a href="#con-constrainedclassmethods">ConstrainedClassMethods</a>
    | <a href="#con-cpp">Cpp</a>
    | <a href="#con-cycledefaultscc">CycleDefaultScc</a>
    | <a href="#con-datatypecontexts">DatatypeContexts</a>
    | <a href="#con-deriveanyclass">DeriveAnyClass</a>
    | <a href="#con-defaultsignatures">DefaultSignatures</a>
    | <a href="#con-derivefunctor">DeriveFunctor</a>
    | <a href="#con-derivingstrategies">DerivingStrategies</a>
    | <a href="#con-derivingvia">DerivingVia</a>
    | <a href="#con-disambiguaterecordfields">DisambiguateRecordFields</a>
    | <a href="#con-doandifthenelse">DoAndIfThenElse</a>
    | <a href="#con-duplicaterecordfields">DuplicateRecordFields</a>
    | <a href="#con-emptycase">EmptyCase</a>
    | <a href="#con-emptydatadecls">EmptyDataDecls</a>
    | <a href="#con-emptydataderiving">EmptyDataDeriving</a>
    | <a href="#con-existentialquantification">ExistentialQuantification</a>
    | <a href="#con-explicitforall">ExplicitForAll</a>
    | <a href="#con-fieldselectors">FieldSelectors</a>
    | <a href="#con-flexiblecontexts">FlexibleContexts</a>
    | <a href="#con-flexibleinstances">FlexibleInstances</a>
    | <a href="#con-foreignfunctioninterface">ForeignFunctionInterface</a>
    | <a href="#con-functionaldependencies">FunctionalDependencies</a>
    | <a href="#con-gadtsyntax">GADTSyntax</a>
    | <a href="#con-generalizednewtypederiving">GeneralizedNewtypeDeriving</a>
    | <a href="#con-hexfloatliterals">HexFloatLiterals</a>
    | <a href="#con-hierarchicalmodules">HierarchicalModules</a>
    | <a href="#con-implicitprelude">ImplicitPrelude</a>
    | <a href="#con-importqualifiedpost">ImportQualifiedPost</a>
    | <a href="#con-instancesigs">InstanceSigs</a>
    | <a href="#con-kindsignatures">KindSignatures</a>
    | <a href="#con-lambdacase">LambdaCase</a>
    | <a href="#con-lexicalnegation">LexicalNegation</a>
    | <a href="#con-liberaltypesynonyms">LiberalTypeSynonyms</a>
    | <a href="#con-monolocalbinds">MonoLocalBinds</a>
    | <a href="#con-monomorphismrestriction">MonomorphismRestriction</a>
    | <a href="#con-multiparamtypeclasses">MultiParamTypeClasses</a>
    | <a href="#con-multiwayif">MultiWayIf</a>
    | <a href="#con-multilinestrings">MultilineStrings</a>
    | <a href="#con-namedfieldpuns">NamedFieldPuns</a>
    | <a href="#con-npluskpatterns">NPlusKPatterns</a>
    | <a href="#con-negativeliterals">NegativeLiterals</a>
    | <a href="#con-nondecreasingindentation">NondecreasingIndentation</a>
    | <a href="#con-numdecimals">NumDecimals</a>
    | <a href="#con-numericunderscores">NumericUnderscores</a>
    | <a href="#con-orpatterns">OrPatterns</a>
    | <a href="#con-overlappinginstances">OverlappingInstances</a>
    | <a href="#con-overloadedstrings">OverloadedStrings</a>
    | <a href="#con-parallellistcomp">ParallelListComp</a>
    | <a href="#con-patternguards">PatternGuards</a>
    | <a href="#con-postfixoperators">PostfixOperators</a>
    | <a href="#con-qualifieddo">QualifiedDo</a>
    | <a href="#con-rankntypes">RankNTypes</a>
    | <a href="#con-recordwildcards">RecordWildCards</a>
    | <a href="#con-relaxedpolyrec">RelaxedPolyRec</a>
    | <a href="#con-scopedtypevariables">ScopedTypeVariables</a>
    | <a href="#con-shebangline">ShebangLine</a>
    | <a href="#con-standalonederiving">StandaloneDeriving</a>
    | <a href="#con-standalonekindsignatures">StandaloneKindSignatures</a>
    | <a href="#con-staristype">StarIsType</a>
    | <a href="#con-strict">Strict</a>
    | <a href="#con-strictdata">StrictData</a>
    | <a href="#con-traditionalrecordsyntax">TraditionalRecordSyntax</a>
    | <a href="#con-tuplesections">TupleSections</a>
    | <a href="#con-typeapplications">TypeApplications</a>
    | <a href="#con-typeoperators">TypeOperators</a>
    | <a href="#con-typesynonyminstances">TypeSynonymInstances</a>
    | <a href="#con-undecidableinstances">UndecidableInstances</a>
    | <a href="#con-unicodesyntax">UnicodeSyntax</a>
    | <a href="#con-viewpatterns">ViewPatterns</a>
  datatype <a href="#type-step">step</a> =
      <a href="#con-on">On</a> of feature
    | <a href="#con-off">Off</a> of feature
    | <a href="#con-written">Written</a> of bool * string
  type <a href="#type-t">t</a>
  val <a href="#val-ofedition">ofEdition</a> : edition -&gt; t
  val <a href="#val-resolve">resolve</a> : edition * step list -&gt; t
  val <a href="#val-edition">edition</a> : t -&gt; edition
  val <a href="#val-features">features</a> : t -&gt; feature list
  val <a href="#val-names">names</a> : t -&gt; string list
  val <a href="#val-has">has</a> : t * feature -&gt; bool
  val <a href="#val-same">same</a> : t * t -&gt; bool
  val <a href="#val-canonical">canonical</a> : t -&gt; string
  val <a href="#val-key">key</a> : t -&gt; string
  val <a href="#val-editionname">editionName</a> : edition -&gt; string
  val <a href="#val-featurename">featureName</a> : feature -&gt; string
  datatype <a href="#type-use">use</a> =
      <a href="#con-supported">Supported</a>
    | <a href="#con-inert">Inert</a>
    | <a href="#con-unsupported">Unsupported</a>
  val <a href="#val-useof">useOf</a> : string -&gt; use option
  datatype <a href="#type-reading">reading</a> =
      <a href="#con-edition">Edition</a> of edition
    | <a href="#con-steps">Steps</a> of step list
    | <a href="#con-marker">Marker</a> of string
    | <a href="#con-notsupported">NotSupported</a> of string * string
    | <a href="#con-unknown">Unknown</a> of string list
  val <a href="#val-read">read</a> : string -&gt; reading
  val <a href="#val-replay">replay</a> : string list * string list -&gt; string list
  val <a href="#val-deprecation">deprecation</a> : string -&gt; string option
  val <a href="#val-refusal">refusal</a> : string * string -&gt; string option
  datatype <a href="#type-wants">wants</a> =
      <a href="#con-one">One</a> of string
    | <a href="#con-anyof">AnyOf</a> of string list
    | <a href="#con-allof">AllOf</a> of string list
  val <a href="#val-hint">hint</a> : t * wants -&gt; string
  type <a href="#type-setting">setting</a> = {<a href="#fld-setting.edition">edition</a> : edition, <a href="#fld-setting.steps">steps</a> : step list}
  val <a href="#val-ofsetting">ofSetting</a> : setting -&gt; t
  val <a href="#val-settingkey">settingKey</a> : setting -&gt; string
  exception <a href="#exn-refused">Refused</a> of int * string
  val <a href="#val-ofheader">ofHeader</a> : setting * {<a href="#fld-ofheader.name">name</a> : string, <a href="#fld-ofheader.at">at</a> : int} list -&gt; {language : t, warnings : (int * string) list}
end
</pre>

### <a name="type-edition"></a>`edition`

```sml
datatype edition =
    Haskell98
  | Haskell2010
```

The Reports rhc reads a module by.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-haskell98"></a>`Haskell98` |  |  |
| <a name="con-haskell2010"></a>`Haskell2010` |  |  |

### <a name="type-feature"></a>`feature`

```sml
datatype feature =
    AllowAmbiguousTypes
  | BangPatterns
  | BinaryLiterals
  | BlockArguments
  | ConstrainedClassMethods
  | Cpp
  | CycleDefaultScc
  | DatatypeContexts
  | DeriveAnyClass
  | DefaultSignatures
  | DeriveFunctor
  | DerivingStrategies
  | DerivingVia
  | DisambiguateRecordFields
  | DoAndIfThenElse
  | DuplicateRecordFields
  | EmptyCase
  | EmptyDataDecls
  | EmptyDataDeriving
  | ExistentialQuantification
  | ExplicitForAll
  | FieldSelectors
  | FlexibleContexts
  | FlexibleInstances
  | ForeignFunctionInterface
  | FunctionalDependencies
  | GADTSyntax
  | GeneralizedNewtypeDeriving
  | HexFloatLiterals
  | HierarchicalModules
  | ImplicitPrelude
  | ImportQualifiedPost
  | InstanceSigs
  | KindSignatures
  | LambdaCase
  | LexicalNegation
  | LiberalTypeSynonyms
  | MonoLocalBinds
  | MonomorphismRestriction
  | MultiParamTypeClasses
  | MultiWayIf
  | MultilineStrings
  | NamedFieldPuns
  | NPlusKPatterns
  | NegativeLiterals
  | NondecreasingIndentation
  | NumDecimals
  | NumericUnderscores
  | OrPatterns
  | OverlappingInstances
  | OverloadedStrings
  | ParallelListComp
  | PatternGuards
  | PostfixOperators
  | QualifiedDo
  | RankNTypes
  | RecordWildCards
  | RelaxedPolyRec
  | ScopedTypeVariables
  | ShebangLine
  | StandaloneDeriving
  | StandaloneKindSignatures
  | StarIsType
  | Strict
  | StrictData
  | TraditionalRecordSyntax
  | TupleSections
  | TypeApplications
  | TypeOperators
  | TypeSynonymInstances
  | UndecidableInstances
  | UnicodeSyntax
  | ViewPatterns
```

A rule a stage of rhc tests, which a module's language has or not.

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
complete kind signature to decide.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-allowambiguoustypes"></a>`AllowAmbiguousTypes` |  | a context on a variable the type lacks, a method's type without its class's (M24) |
| <a name="con-bangpatterns"></a>`BangPatterns` |  | `!p`, a pattern that forces its value, and `!p = e`, a strict local binding: a prefix `!` a bang (HsToken.BANG), never the operator |
| <a name="con-binaryliterals"></a>`BinaryLiterals` |  | `0b101`, a binary integer literal, which the Report reads as `0` then `b101` |
| <a name="con-blockarguments"></a>`BlockArguments` |  | `do`, a lambda, `let`, `if` and `case` as an argument without parentheses |
| <a name="con-constrainedclassmethods"></a>`ConstrainedClassMethods` |  | a method's context constrains its class's variables (M22) |
| <a name="con-cpp"></a>`Cpp` |  | the C preprocessor's directives, read before the module is lexed (M20; HsCpp) |
| <a name="con-cycledefaultscc"></a>`CycleDefaultScc` |  | one `default` and Rule 2 for a cycle of modules: --cycle-default=scc (98's D30) |
| <a name="con-datatypecontexts"></a>`DatatypeContexts` |  | a context on `data` and `newtype` (2010's 4.2.1); its No form refuses one |
| <a name="con-deriveanyclass"></a>`DeriveAnyClass` |  | `deriving` of a class chapter 11 does not name, as an instance of no method |
| <a name="con-defaultsignatures"></a>`DefaultSignatures` |  | `default m :: t` in a class, a default method's own context |
| <a name="con-derivefunctor"></a>`DeriveFunctor` |  | `deriving Functor`, `fmap` over a type's last parameter |
| <a name="con-derivingstrategies"></a>`DerivingStrategies` |  | `deriving stock`, `anyclass` or `newtype`, and several `deriving` clauses |
| <a name="con-derivingvia"></a>`DerivingVia` |  | `deriving C via t`, an instance that is t's at the type's representation |
| <a name="con-disambiguaterecordfields"></a>`DisambiguateRecordFields` |  | a field of `C {f = e}` one of C's, and an update's fields among the fields alone |
| <a name="con-doandifthenelse"></a>`DoAndIfThenElse` |  | `then` and `else` after a semicolon (2010's 3.14) |
| <a name="con-duplicaterecordfields"></a>`DuplicateRecordFields` |  | one name for fields of several types of a module, an update told by its fields |
| <a name="con-emptycase"></a>`EmptyCase` |  | a `case` or `\case` of no alternatives, its scrutinee forced (M7's empty types) |
| <a name="con-emptydatadecls"></a>`EmptyDataDecls` |  | a data declaration without constructors (2010's 4.2.1) |
| <a name="con-emptydataderiving"></a>`EmptyDataDeriving` |  | Eq, Ord, Read and Show derived for a type without constructors |
| <a name="con-existentialquantification"></a>`ExistentialQuantification` |  | `forall a. C a => K a`: a constructor that hides types, its context on them (M25) |
| <a name="con-explicitforall"></a>`ExplicitForAll` |  | `forall a b.` heading a signature's type, `forall` a keyword in types (M24) |
| <a name="con-fieldselectors"></a>`FieldSelectors` |  | a field is a function, its selector (2010's 3.15.1); its No form keeps it a field |
| <a name="con-flexiblecontexts"></a>`FlexibleContexts` |  | a context's assertion on any types, not a variable's alone (M22) |
| <a name="con-flexibleinstances"></a>`FlexibleInstances` |  | an instance's head of any types, not a constructor at distinct variables (M22) |
| <a name="con-foreignfunctioninterface"></a>`ForeignFunctionInterface` |  | `foreign` declarations (2010's chapter 8) |
| <a name="con-functionaldependencies"></a>`FunctionalDependencies` |  | a class's functional dependencies, `\| a -> b` (M23) |
| <a name="con-gadtsyntax"></a>`GADTSyntax` |  | `data T a where { C :: t -> T a }`, a constructor by its signature, the Report's |
| <a name="con-generalizednewtypederiving"></a>`GeneralizedNewtypeDeriving` |  | a newtype's instance that is its field's type's, the dictionary cast whole |
| <a name="con-hexfloatliterals"></a>`HexFloatLiterals` |  | `0x1.8p4`, a hexadecimal floating literal, its exponent of 2 |
| <a name="con-hierarchicalmodules"></a>`HierarchicalModules` |  | a module name with dots (2010's 5.1), and --dotted-names in 98 (98's D35) |
| <a name="con-implicitprelude"></a>`ImplicitPrelude` |  | the Prelude's implicit import (2010's 5.6.1); its No form leaves it out |
| <a name="con-importqualifiedpost"></a>`ImportQualifiedPost` |  | `import M qualified`, the import `import qualified M` is |
| <a name="con-instancesigs"></a>`InstanceSigs` |  | a method's signature in an instance, the head's variables over it (M24) |
| <a name="con-kindsignatures"></a>`KindSignatures` |  | `(a :: k)` binding a declaration's type variable at the kind `k` |
| <a name="con-lambdacase"></a>`LambdaCase` |  | `\case` alternatives and `\cases`, a lambda that matches |
| <a name="con-lexicalnegation"></a>`LexicalNegation` |  | `-x` after no closing token a negation tighter than any operator; `- x` subtracts |
| <a name="con-liberaltypesynonyms"></a>`LiberalTypeSynonyms` |  | a synonym's application checked after expansion, a synonym an argument (M19g) |
| <a name="con-monolocalbinds"></a>`MonoLocalBinds` |  | a local group generalised only where its free variables are closed (M27) |
| <a name="con-monomorphismrestriction"></a>`MonomorphismRestriction` |  | Rule 1 and Rule 2 (4.5.5); its No form generalises a restricted group (M27) |
| <a name="con-multiparamtypeclasses"></a>`MultiParamTypeClasses` |  | a class of several parameters (M22) |
| <a name="con-multiwayif"></a>`MultiWayIf` |  | `if \| g1 -> e1 \| g2 -> e2`, guards as a function's, a layout context at the `\|` |
| <a name="con-multilinestrings"></a>`MultilineStrings` |  | `"""` to `"""`, a string over lines, its common indentation removed |
| <a name="con-namedfieldpuns"></a>`NamedFieldPuns` |  | `C {f}` for `C {f = f}`, in a pattern, a construction and an update |
| <a name="con-npluskpatterns"></a>`NPlusKPatterns` |  | n+k patterns (98's 3.17.2), which 2010 removes |
| <a name="con-negativeliterals"></a>`NegativeLiterals` |  | `-1` one literal where no closing token is before it, `fromInteger (-1)` |
| <a name="con-nondecreasingindentation"></a>`NondecreasingIndentation` |  | a `do` block may open at its enclosing block's column (9.3's n \> m, there n \>= m) |
| <a name="con-numdecimals"></a>`NumDecimals` |  | a floating literal of an integral value, `1e3`, an integer literal of `Num` |
| <a name="con-numericunderscores"></a>`NumericUnderscores` |  | `1_000`, underscores between a numeric literal's digits |
| <a name="con-orpatterns"></a>`OrPatterns` |  | `(p1; ...; pn)`, the first alternative that matches, none binding a variable (GHC 9.12's, judged from its guide: 9.4.7 has it not) |
| <a name="con-overlappinginstances"></a>`OverlappingInstances` |  | every instance of the module overlappable and overlapping (M22) |
| <a name="con-overloadedstrings"></a>`OverloadedStrings` |  | a string literal `fromString "..."`, of IsString's types (M22c) |
| <a name="con-parallellistcomp"></a>`ParallelListComp` |  | `[e \| qs1 \| qs2]`, the branches' bindings zipped |
| <a name="con-patternguards"></a>`PatternGuards` |  | a guard of qualifiers (2010's 3.13) |
| <a name="con-postfixoperators"></a>`PostfixOperators` |  | a left section `(e op)` is `op e`, not 3.5's `\y -> e op y` |
| <a name="con-qualifieddo"></a>`QualifiedDo` |  | `M.do`, a `do` block whose `>>=`, `>>` and `fail` are the module `M`'s |
| <a name="con-rankntypes"></a>`RankNTypes` |  | `forall` inside a type, arguments checked against polytypes (M26) |
| <a name="con-recordwildcards"></a>`RecordWildCards` |  | `C {f1 = e1, ..}`, the fields not named each the variable of its name |
| <a name="con-relaxedpolyrec"></a>`RelaxedPolyRec` |  | a signature cuts a dependency between bindings (2010's 4.5.1) |
| <a name="con-scopedtypevariables"></a>`ScopedTypeVariables` |  | a `forall`'s, a class's, an instance's variables over a body; `(p :: t)` (M24) |
| <a name="con-shebangline"></a>`ShebangLine` |  | a first line `#!`, as GHC allows one (the haskell2010 roadmap's D6), which 98 has not |
| <a name="con-standalonederiving"></a>`StandaloneDeriving` |  | `deriving instance cx => C t`, a derived instance apart from its type |
| <a name="con-standalonekindsignatures"></a>`StandaloneKindSignatures` |  | `type T :: k`, a type's kind apart from its declaration (M19g) |
| <a name="con-staristype"></a>`StarIsType` |  | `*` in a kind is the kind of types; its No form refuses it, Data.Kind's `Type` left |
| <a name="con-strict"></a>`Strict` |  | each match's outermost pattern a bang but a `~p`'s, which is `p`, and a local binding of no argument strict |
| <a name="con-strictdata"></a>`StrictData` |  | a constructor's field strict unless `~t` marks it lazy, which only it allows |
| <a name="con-traditionalrecordsyntax"></a>`TraditionalRecordSyntax` |  | records' syntax (2010's 3.15, 4.2.1); its No form refuses it |
| <a name="con-tuplesections"></a>`TupleSections` |  | `(, e)` and `(e1, , e3)`, a tuple with components missing as a function |
| <a name="con-typeapplications"></a>`TypeApplications` |  | `f @t`, a type for the next specified variable of `f`'s type (M24) |
| <a name="con-typeoperators"></a>`TypeOperators` |  | operators in types, constructors all, `a + b` and `` a `T` b ``, and declared so |
| <a name="con-typesynonyminstances"></a>`TypeSynonymInstances` |  | an instance at a type synonym, expanded (M22) |
| <a name="con-undecidableinstances"></a>`UndecidableInstances` |  | an instance's context past the Paterson conditions, a depth of 200 (M22) |
| <a name="con-unicodesyntax"></a>`UnicodeSyntax` |  | `∷`, `⇒`, `→`, `←` as `::`, `=>`, `->`, `<-`, `★` as `*` in a kind, `∀` as `forall` |
| <a name="con-viewpatterns"></a>`ViewPatterns` |  | `(e -> p)`: e applied to the value, and its result matched against p |

### <a name="type-step"></a>`step`

```sml
datatype step =
    On of feature
  | Off of feature
  | Written of bool * string
```

A step of a setting.

`On f` and `Off f` turn a feature of rhc's own options on or off;
`Written (on, n)` is the name `n` of the table, canonical, as its form
was written, its implications after it where it is turned on.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-on"></a>`On` | `feature` |  |
| <a name="con-off"></a>`Off` | `feature` |  |
| <a name="con-written"></a>`Written` | `bool * string` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

A language resolved: its edition and its set of names.

### <a name="val-ofedition"></a>`ofEdition`

```sml
val ofEdition : edition -> t
```

`ofEdition e` is the language of the edition `e`, no step after it.

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : edition * step list -> t
```

`resolve (e, steps)` is the language of the edition `e` with `steps`
replayed over its own names, the first first.

A name a step turns on is in it, with what it implies, one it turns
off is not, whatever the steps before.

### <a name="val-edition"></a>`edition`

```sml
val edition : t -> edition
```

`edition t` is the edition of `t`, which only a message names.

### <a name="val-features"></a>`features`

```sml
val features : t -> feature list
```

`features t` is the features of `t`, in canonical order.

### <a name="val-names"></a>`names`

```sml
val names : t -> string list
```

`names t` is the names of `t`, sorted.

Its features' are among them, and those of the table rhc accepts or
does not support that an implication turned on, which no stage reads.

### <a name="val-has"></a>`has`

```sml
val has : t * feature -> bool
```

`has (t, f)` is whether `t` has the feature `f`.

### <a name="val-same"></a>`same`

```sml
val same : t * t -> bool
```

`same (a, b)` is whether `a` and `b` have one set of features,
whatever their editions.

### <a name="val-canonical"></a>`canonical`

```sml
val canonical : t -> string
```

`canonical t` is the features of `t` as text: their names in order of
their names, joined by commas, without the edition.

### <a name="val-key"></a>`key`

```sml
val key : t -> string
```

`key t` is what a unit's key holds of a member under `t`.

It is nothing where `t`'s features are Haskell 98's own, and its
canonical form in braces otherwise, the empty set's among them.

### <a name="val-editionname"></a>`editionName`

```sml
val editionName : edition -> string
```

`editionName e` is the name of `e` that a pragma writes.

### <a name="val-featurename"></a>`featureName`

```sml
val featureName : feature -> string
```

`featureName f` is the name of `f` in a canonical form and in a
message: the name a pragma writes, or for rhc's own, the option that
sets it.

## Names

### <a name="type-use"></a>`use`

```sml
datatype use =
    Supported
  | Inert
  | Unsupported
```

What rhc makes of a form of a name of the table (D7).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-supported"></a>`Supported` |  | rhc implements it |
| <a name="con-inert"></a>`Inert` |  | accepted, setting nothing of its own; what it implies is a step all the same |
| <a name="con-unsupported"></a>`Unsupported` |  | known, and not implemented by rhc: an error |

### <a name="val-useof"></a>`useOf`

```sml
val useOf : string -> use option
```

`useOf name` is what rhc makes of `name` as written, a name of the
table or its `No` form.

It is NONE for an edition, a mode of Safe Haskell, or a name the table
does not have.

### <a name="type-reading"></a>`reading`

```sml
datatype reading =
    Edition of edition
  | Steps of step list
  | Marker of string
  | NotSupported of string * string
  | Unknown of string list
```

What a name written on the command line or in a pragma means.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-edition"></a>`Edition` | `edition` | an edition rhc reads by, which replaces the edition |
| <a name="con-steps"></a>`Steps` | `step list` | a name of the table or its `No` form that rhc accepts |
| <a name="con-marker"></a>`Marker` | `string` | Trustworthy or Unsafe, Safe Haskell's markers, which nothing reads |
| <a name="con-notsupported"></a>`NotSupported` | `string * string` | a name rhc knows and does not support: what it is, and why not |
| <a name="con-unknown"></a>`Unknown` | `string list` | a name rhc does not know, and the nearest it does |

### <a name="val-read"></a>`read`

```sml
val read : string -> reading
```

`read name` is what `name` means, as it is written: names are
case-sensitive.

### <a name="val-replay"></a>`replay`

```sml
val replay : string list * string list -> string list
```

`replay (base, written)` is GHC's resolution of the names `written`,
in order, over the names `base`, whatever rhc makes of them.

A name or its `No` form is its canonical name turned on, at once with
what it implies, or off, what it implied staying; an edition, a mode of
Safe Haskell or a name rhc does not know is no step. It is what
[`resolve`](#val-resolve) does over an edition's own names, and what E13's model of GHC
does, which hs/language/resolution holds to GHC's answers.

### <a name="val-deprecation"></a>`deprecation`

```sml
val deprecation : string -> string option
```

`deprecation name` is the warning GHC gives where `name` is written,
where GHC deprecates its form.

### <a name="val-refusal"></a>`refusal`

```sml
val refusal : string * string -> string option
```

`refusal (name, place)` is the message of an error at `name`, which
[`read`](#val-read) reads as not supported or unknown, written in `place`.

`place` says where it was written: the module's header, `-X`. It is
NONE where [`read`](#val-read) reads the name otherwise.

## Hints (D11)

### <a name="type-wants"></a>`wants`

```sml
datatype wants =
    One of string
  | AnyOf of string list
  | AllOf of string list
```

What would allow a construct a module's language refuses, in GHC's
three shapes: a name, any of several, all of several.

A name is the table's, or HierarchicalModules, which `--dotted-names`
and Haskell 2010 give.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-one"></a>`One` | `string` |  |
| <a name="con-anyof"></a>`AnyOf` | `string list` |  |
| <a name="con-allof"></a>`AllOf` | `string list` |  |

### <a name="val-hint"></a>`hint`

```sml
val hint : t * wants -> string
```

`hint (t, wants)` is the line a refusal adds for a construct that
`wants` would allow, in a module of `t`, which a diagnostic gives after
its first line.

It names each name, says which rhc does not support, and how to turn
the rest on: in a module of Haskell 98 by `-X` on the command line, or
the edition where Haskell 2010 has them, never by a pragma, which such a
module's header does not read (D6); in any other by a LANGUAGE pragma
or `-X`. A hint is given only where rhc refuses already, so that it
changes nothing rhc accepts.

## A module's language

### <a name="type-setting"></a>`setting`

```sml
type setting = {edition : edition, steps : step list}
```

The setting the command line gives every module of a program: an
edition and steps.

The edition is the last it names (`--language=`, `-XHaskell2010`),
haskell98 where it names none; the steps are in its order (`-X`,
`--dotted-names`, `--cycle-default=`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setting.edition"></a>`edition` | `edition` |  |
| <a name="fld-setting.steps"></a>`steps` | `step list` |  |

### <a name="val-ofsetting"></a>`ofSetting`

```sml
val ofSetting : setting -> t
```

`ofSetting s` is the language the setting `s` gives a module whose
header names nothing.

### <a name="val-settingkey"></a>`settingKey`

```sml
val settingKey : setting -> string
```

`settingKey s` is the setting `s` as text, nothing for Haskell 98
with no step: what decides how a header is read beside its text.

### <a name="exn-refused"></a>`Refused`

```sml
exception Refused of int * string
```

A name of the header refused: its offset in the module's text, and
why.

### <a name="val-ofheader"></a>`ofHeader`

```sml
val ofHeader : setting * {name : string, at : int} list -> {language : t, warnings : (int * string) list}
```

`ofHeader (s, names)` is the language of a module under the setting
`s` whose header's pragmas write `names`, and their warnings.

Each name is given with its offset in the module's text, in order. The
edition is the last the header names, else `s`'s. Where it is Haskell
98, the header's other names are dropped unread, but an edition rhc does
not support, and there is no warning; else each is read, its steps
after `s`'s, and a deprecated name is warned of at its offset.

**Raises** [`Refused`](#exn-refused) at an edition rhc does not support; and in a module
whose edition is not Haskell 98, at a name rhc does not know or does not
support, or at a second mode of Safe Haskell unlike the first; with the
name's offset and why (12.3: a request rhc cannot honour fails).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ofheader.name"></a>`name` | `string` |  |
| <a name="fld-ofheader.at"></a>`at` | `int` |  |

---

<sub>Generated by runedoc from lib/language/haskell/language\_sig.sml; do not edit.</sub>
