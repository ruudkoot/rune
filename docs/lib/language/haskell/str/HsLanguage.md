# structure HsLanguage

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **HsLanguage**

|  |  |
| --- | --- |
| Signature | [`HS_LANGUAGE`](../sig/HS_LANGUAGE.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/language/haskell/language.sml](../../../../../lib/language/haskell/language.sml) |

## Synopsis

```sml
structure HsLanguage :> HS_LANGUAGE
```

## Members

What each means is on [`HS_LANGUAGE`](../sig/HS_LANGUAGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edition`](../sig/HS_LANGUAGE.md#type-edition) | `Haskell98` &#124; `Haskell2010` |
| datatype | [`feature`](../sig/HS_LANGUAGE.md#type-feature) | `AllowAmbiguousTypes` &#124; `BangPatterns` &#124; `BinaryLiterals` &#124; `BlockArguments` &#124; `ConstrainedClassMethods` &#124; `Cpp` &#124; `CycleDefaultScc` &#124; `DatatypeContexts` &#124; `DeriveAnyClass` &#124; `DefaultSignatures` &#124; `DeriveFunctor` &#124; `DerivingStrategies` &#124; `DerivingVia` &#124; `DisambiguateRecordFields` &#124; `DoAndIfThenElse` &#124; `DuplicateRecordFields` &#124; `EmptyCase` &#124; `EmptyDataDecls` &#124; `EmptyDataDeriving` &#124; `ExistentialQuantification` &#124; `ExplicitForAll` &#124; `FieldSelectors` &#124; `FlexibleContexts` &#124; `FlexibleInstances` &#124; `ForeignFunctionInterface` &#124; `FunctionalDependencies` &#124; `GADTSyntax` &#124; `GeneralizedNewtypeDeriving` &#124; `HexFloatLiterals` &#124; `HierarchicalModules` &#124; `ImplicitPrelude` &#124; `ImportQualifiedPost` &#124; `InstanceSigs` &#124; `KindSignatures` &#124; `LambdaCase` &#124; `LexicalNegation` &#124; `LiberalTypeSynonyms` &#124; `MonoLocalBinds` &#124; `MonomorphismRestriction` &#124; `MultiParamTypeClasses` &#124; `MultiWayIf` &#124; `MultilineStrings` &#124; `NamedFieldPuns` &#124; `NPlusKPatterns` &#124; `NegativeLiterals` &#124; `NondecreasingIndentation` &#124; `NumDecimals` &#124; `NumericUnderscores` &#124; `OrPatterns` &#124; `OverlappingInstances` &#124; `OverloadedStrings` &#124; `ParallelListComp` &#124; `PatternGuards` &#124; `PostfixOperators` &#124; `QualifiedDo` &#124; `RankNTypes` &#124; `RecordWildCards` &#124; `RelaxedPolyRec` &#124; `ScopedTypeVariables` &#124; `ShebangLine` &#124; `StandaloneDeriving` &#124; `StandaloneKindSignatures` &#124; `StarIsType` &#124; `Strict` &#124; `StrictData` &#124; `TraditionalRecordSyntax` &#124; `TupleSections` &#124; `TypeApplications` &#124; `TypeOperators` &#124; `TypeSynonymInstances` &#124; `UndecidableInstances` &#124; `UnicodeSyntax` &#124; `ViewPatterns` |
| datatype | [`reading`](../sig/HS_LANGUAGE.md#type-reading) | `Edition` &#124; `Steps` &#124; `Marker` &#124; `NotSupported` &#124; `Unknown` |
| type | [`setting`](../sig/HS_LANGUAGE.md#type-setting) | `{edition : edition, steps : step list}` |
| datatype | [`step`](../sig/HS_LANGUAGE.md#type-step) | `On` &#124; `Off` &#124; `Written` |
| type | [`t`](../sig/HS_LANGUAGE.md#type-t) | *a type of its own* |
| datatype | [`use`](../sig/HS_LANGUAGE.md#type-use) | `Supported` &#124; `Inert` &#124; `Unsupported` |
| datatype | [`wants`](../sig/HS_LANGUAGE.md#type-wants) | `One` &#124; `AnyOf` &#124; `AllOf` |
| exception | [`Refused`](../sig/HS_LANGUAGE.md#exn-refused) | `of int * string` |
| val | [`canonical`](../sig/HS_LANGUAGE.md#val-canonical) | `t -> string` |
| val | [`deprecation`](../sig/HS_LANGUAGE.md#val-deprecation) | `string -> string option` |
| val | [`edition`](../sig/HS_LANGUAGE.md#val-edition) | `t -> edition` |
| val | [`editionName`](../sig/HS_LANGUAGE.md#val-editionname) | `edition -> string` |
| val | [`featureName`](../sig/HS_LANGUAGE.md#val-featurename) | `feature -> string` |
| val | [`features`](../sig/HS_LANGUAGE.md#val-features) | `t -> feature list` |
| val | [`has`](../sig/HS_LANGUAGE.md#val-has) | `t * feature -> bool` |
| val | [`hint`](../sig/HS_LANGUAGE.md#val-hint) | `t * wants -> string` |
| val | [`key`](../sig/HS_LANGUAGE.md#val-key) | `t -> string` |
| val | [`names`](../sig/HS_LANGUAGE.md#val-names) | `t -> string list` |
| val | [`ofEdition`](../sig/HS_LANGUAGE.md#val-ofedition) | `edition -> t` |
| val | [`ofHeader`](../sig/HS_LANGUAGE.md#val-ofheader) | `setting * {at : int, name : string} list -> {language : t, warnings : (int * string) list}` |
| val | [`ofSetting`](../sig/HS_LANGUAGE.md#val-ofsetting) | `setting -> t` |
| val | [`read`](../sig/HS_LANGUAGE.md#val-read) | `string -> reading` |
| val | [`refusal`](../sig/HS_LANGUAGE.md#val-refusal) | `string * string -> string option` |
| val | [`replay`](../sig/HS_LANGUAGE.md#val-replay) | `string list * string list -> string list` |
| val | [`resolve`](../sig/HS_LANGUAGE.md#val-resolve) | `edition * step list -> t` |
| val | [`same`](../sig/HS_LANGUAGE.md#val-same) | `t * t -> bool` |
| val | [`settingKey`](../sig/HS_LANGUAGE.md#val-settingkey) | `setting -> string` |
| val | [`useOf`](../sig/HS_LANGUAGE.md#val-useof) | `string -> use option` |

---

<sub>Generated by runedoc from lib/language/haskell/language.sml; do not edit.</sub>
