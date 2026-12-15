(* Implements: HS_LANGUAGE *)
structure HsLanguage :> HS_LANGUAGE =
struct
  datatype edition = Haskell98 | Haskell2010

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
    | NPlusKPatterns
    | NamedFieldPuns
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

  datatype step = On of feature | Off of feature | Written of bool * string

  datatype use = Supported | Inert | Unsupported

  datatype reading = Edition of edition | Steps of step list | Marker of string | NotSupported of string * string
                   | Unknown of string list

  type setting = {edition : edition, steps : step list}

  exception Refused of int * string

  fun featureName f =
    case f of
      AllowAmbiguousTypes => "AllowAmbiguousTypes"
    | BangPatterns => "BangPatterns"
    | BinaryLiterals => "BinaryLiterals"
    | BlockArguments => "BlockArguments"
    | ConstrainedClassMethods => "ConstrainedClassMethods"
    | Cpp => "Cpp"
    | CycleDefaultScc => "--cycle-default=scc"
    | DatatypeContexts => "DatatypeContexts"
    | DeriveAnyClass => "DeriveAnyClass"
    | DefaultSignatures => "DefaultSignatures"
    | DeriveFunctor => "DeriveFunctor"
    | DerivingStrategies => "DerivingStrategies"
    | DerivingVia => "DerivingVia"
    | DisambiguateRecordFields => "DisambiguateRecordFields"
    | DoAndIfThenElse => "DoAndIfThenElse"
    | DuplicateRecordFields => "DuplicateRecordFields"
    | EmptyCase => "EmptyCase"
    | EmptyDataDecls => "EmptyDataDecls"
    | EmptyDataDeriving => "EmptyDataDeriving"
    | ExistentialQuantification => "ExistentialQuantification"
    | ExplicitForAll => "ExplicitForAll"
    | FieldSelectors => "FieldSelectors"
    | FlexibleContexts => "FlexibleContexts"
    | FlexibleInstances => "FlexibleInstances"
    | ForeignFunctionInterface => "ForeignFunctionInterface"
    | FunctionalDependencies => "FunctionalDependencies"
    | GADTSyntax => "GADTSyntax"
    | GeneralizedNewtypeDeriving => "GeneralizedNewtypeDeriving"
    | HexFloatLiterals => "HexFloatLiterals"
    | HierarchicalModules => "HierarchicalModules"
    | ImplicitPrelude => "ImplicitPrelude"
    | ImportQualifiedPost => "ImportQualifiedPost"
    | InstanceSigs => "InstanceSigs"
    | KindSignatures => "KindSignatures"
    | LambdaCase => "LambdaCase"
    | LexicalNegation => "LexicalNegation"
    | LiberalTypeSynonyms => "LiberalTypeSynonyms"
    | MonoLocalBinds => "MonoLocalBinds"
    | MonomorphismRestriction => "MonomorphismRestriction"
    | MultiParamTypeClasses => "MultiParamTypeClasses"
    | MultiWayIf => "MultiWayIf"
    | MultilineStrings => "MultilineStrings"
    | NPlusKPatterns => "NPlusKPatterns"
    | NamedFieldPuns => "NamedFieldPuns"
    | NegativeLiterals => "NegativeLiterals"
    | NondecreasingIndentation => "NondecreasingIndentation"
    | NumDecimals => "NumDecimals"
    | NumericUnderscores => "NumericUnderscores"
    | OrPatterns => "OrPatterns"
    | OverlappingInstances => "OverlappingInstances"
    | OverloadedStrings => "OverloadedStrings"
    | ParallelListComp => "ParallelListComp"
    | PatternGuards => "PatternGuards"
    | PostfixOperators => "PostfixOperators"
    | QualifiedDo => "QualifiedDo"
    | RankNTypes => "RankNTypes"
    | RecordWildCards => "RecordWildCards"
    | RelaxedPolyRec => "RelaxedPolyRec"
    | ScopedTypeVariables => "ScopedTypeVariables"
    | ShebangLine => "ShebangLine"
    | StandaloneDeriving => "StandaloneDeriving"
    | StandaloneKindSignatures => "StandaloneKindSignatures"
    | StarIsType => "StarIsType"
    | Strict => "Strict"
    | StrictData => "StrictData"
    | TraditionalRecordSyntax => "TraditionalRecordSyntax"
    | TupleSections => "TupleSections"
    | TypeApplications => "TypeApplications"
    | TypeOperators => "TypeOperators"
    | TypeSynonymInstances => "TypeSynonymInstances"
    | UndecidableInstances => "UndecidableInstances"
    | UnicodeSyntax => "UnicodeSyntax"
    | ViewPatterns => "ViewPatterns"

  fun editionName Haskell98 = "Haskell98"
    | editionName Haskell2010 = "Haskell2010"

  (* by its own recursion, so that a test of a feature, which the lexer
     and parser make often, builds no closure *)
  fun member (_, []) = false
    | member (x, y :: ys) = y = x orelse member (x, ys)

  (* strings in order, by insertion: the lists here are short *)
  fun sorted xs =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) = if String.< (x, y) then x :: y :: ys else if x = y then y :: ys else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  (* every feature, in order of its name: the canonical order *)
  val all =
    let
      val fs = [AllowAmbiguousTypes, BangPatterns, BinaryLiterals, BlockArguments, ConstrainedClassMethods, Cpp,
                CycleDefaultScc, DatatypeContexts, DefaultSignatures, DeriveAnyClass, DeriveFunctor, DerivingStrategies,
                DerivingVia, DisambiguateRecordFields, DoAndIfThenElse, DuplicateRecordFields, EmptyCase,
                EmptyDataDecls, EmptyDataDeriving,
                ExistentialQuantification,
                ExplicitForAll, FieldSelectors, FlexibleContexts, FlexibleInstances,
                ForeignFunctionInterface, FunctionalDependencies, GADTSyntax, GeneralizedNewtypeDeriving,
                HexFloatLiterals, HierarchicalModules, ImplicitPrelude, ImportQualifiedPost, InstanceSigs,
                KindSignatures, LambdaCase, LexicalNegation, LiberalTypeSynonyms, MonoLocalBinds,
                MonomorphismRestriction, MultiParamTypeClasses, MultiWayIf, MultilineStrings, NPlusKPatterns,
                NamedFieldPuns, NegativeLiterals, NondecreasingIndentation, NumDecimals, NumericUnderscores, OrPatterns,
                OverlappingInstances, OverloadedStrings, ParallelListComp, PatternGuards, PostfixOperators, QualifiedDo,
                RankNTypes, RecordWildCards, RelaxedPolyRec, ScopedTypeVariables, ShebangLine, StandaloneDeriving,
                StandaloneKindSignatures, StarIsType, Strict, StrictData, TraditionalRecordSyntax, TupleSections,
                TypeApplications, TypeOperators, TypeSynonymInstances, UndecidableInstances, UnicodeSyntax,
                ViewPatterns]
      fun insert (f, []) = [f]
        | insert (f, g :: gs) = if String.< (featureName f, featureName g) then f :: g :: gs else g :: insert (f, gs)
    in
      List.foldl insert [] fs
    end

  (* ---- The closed table (D4, D7): GHC 9.14.1's 141 names of extensions,
     E5's names.tsv, each with what rhc makes of its form and its No form, the
     names GHC says it implies (impliedXFlags, the negative ones too), and
     whether GHC deprecates a form, with GHC's advice; an alias with the
     canonical name it stands for. A name track X implements becomes S. ---- *)

  datatype deprecation = OnForm | OffForm | BothForms

  type row = {name : string, canonical : string, on : use, off : use, implies : (bool * string) list,
              deprecated : (deprecation * string) option}

  val S = Supported
  val I = Inert
  val U = Unsupported
  fun row (name, on, off, implies, deprecated) : row =
    {name = name, canonical = name, on = on, off = off, implies = implies, deprecated = deprecated}
  fun alias (name, canonical, on, off, implies, deprecated) : row =
    {name = name, canonical = canonical, on = on, off = off, implies = implies, deprecated = deprecated}

  val rows : row list =
    [row ("AllowAmbiguousTypes", S, S, [], NONE),
     row ("AlternativeLayoutRule", U, U, [], NONE),
     row ("AlternativeLayoutRuleTransitional", U, U, [], NONE),
     row ("ApplicativeDo", U, U, [], NONE),
     row ("Arrows", U, U, [], NONE),
     row ("AutoDeriveTypeable", I, U, [(true, "DeriveDataTypeable")], SOME (OnForm, "")),
     row ("BangPatterns", S, S, [], NONE),
     row ("BinaryLiterals", S, S, [], NONE),
     row ("BlockArguments", S, S, [], NONE),
     row ("CApiFFI", U, U, [], NONE),
     alias ("CPP", "Cpp", S, S, [], NONE),
     row ("CUSKs", U, U, [], NONE),
     row ("ConstrainedClassMethods", S, S, [], NONE),
     row ("ConstraintKinds", U, U, [], NONE),
     row ("DataKinds", U, U, [], NONE),
     row ("DatatypeContexts", S, S, [], SOME (OnForm, "")),
     row ("DeepSubsumption", U, U, [], NONE),
     row ("DefaultSignatures", S, S, [], NONE),
     row ("DeriveAnyClass", S, S, [], NONE),
     row ("DeriveDataTypeable", U, U, [], NONE),
     row ("DeriveFoldable", U, U, [], NONE),
     row ("DeriveFunctor", S, S, [], NONE),
     row ("DeriveGeneric", U, U, [], NONE),
     row ("DeriveLift", U, U, [], NONE),
     row ("DeriveTraversable", U, U, [(true, "DeriveFunctor"), (true, "DeriveFoldable")], NONE),
     row ("DerivingStrategies", S, S, [], NONE),
     row ("DerivingVia", S, S, [(true, "DerivingStrategies")], NONE),
     row ("DisambiguateRecordFields", S, S, [], NONE),
     row ("DoAndIfThenElse", S, S, [], NONE),
     alias ("DoRec", "RecursiveDo", U, U, [], SOME (BothForms, "use RecursiveDo")),
     row ("DuplicateRecordFields", S, S, [(true, "DisambiguateRecordFields")], NONE),
     row ("EmptyCase", S, S, [], NONE),
     row ("EmptyDataDecls", S, S, [], NONE),
     row ("EmptyDataDeriving", S, S, [], NONE),
     row ("ExistentialQuantification", S, S, [(true, "ExplicitForAll")], NONE),
     row ("ExplicitForAll", S, S, [], NONE),
     row ("ExplicitLevelImports", U, U, [(false, "ImplicitStagePersistence")], NONE),
     row ("ExplicitNamespaces", U, U, [], NONE),
     row ("ExtendedDefaultRules", U, U, [], NONE),
     row ("ExtendedLiterals", U, U, [], NONE),
     row ("FieldSelectors", S, S, [], NONE),
     row ("FlexibleContexts", S, S, [], NONE),
     row ("FlexibleInstances", S, S, [(true, "TypeSynonymInstances")], NONE),
     row ("ForeignFunctionInterface", S, S, [], NONE),
     row ("FunctionalDependencies", S, S, [(true, "MultiParamTypeClasses")], NONE),
     row ("GADTSyntax", S, S, [], NONE),
     row ("GADTs", U, U, [(true, "GADTSyntax"), (true, "MonoLocalBinds")], NONE),
     row ("GHCForeignImportPrim", U, U, [], NONE),
     alias ("GeneralisedNewtypeDeriving", "GeneralizedNewtypeDeriving", S, S, [], NONE),
     row ("GeneralizedNewtypeDeriving", S, S, [], NONE),
     row ("HexFloatLiterals", S, S, [], NONE),
     row ("ImplicitParams", U, U, [], NONE),
     row ("ImplicitPrelude", S, S, [], NONE),
     row ("ImplicitStagePersistence", I, U, [], NONE),
     row ("ImportQualifiedPost", S, S, [], NONE),
     row ("ImpredicativeTypes", U, U, [(true, "RankNTypes")], NONE),
     row ("IncoherentInstances", U, U, [], NONE),
     row ("InstanceSigs", S, S, [], NONE),
     row ("InterruptibleFFI", U, U, [], NONE),
     row ("JavaScriptFFI", U, I, [(true, "InterruptibleFFI")], NONE),
     row ("KindSignatures", S, S, [], NONE),
     row ("LambdaCase", S, S, [], NONE),
     row ("LexicalNegation", S, S, [], NONE),
     row ("LiberalTypeSynonyms", S, S, [(true, "ExplicitForAll")], NONE),
     row ("LinearTypes", U, U, [(true, "MonoLocalBinds")], NONE),
     row ("ListTuplePuns", U, U, [], NONE),
     row ("MagicHash", U, U, [], NONE),
     row ("MonadComprehensions", U, U, [(true, "ParallelListComp")], NONE),
     row ("MonoLocalBinds", S, S, [], NONE),
     row ("MonomorphismRestriction", S, S, [], NONE),
     row ("MultiParamTypeClasses", S, S, [(true, "ConstrainedClassMethods")], NONE),
     row ("MultiWayIf", S, S, [], NONE),
     row ("MultilineStrings", S, S, [], NONE),
     row ("NPlusKPatterns", S, S, [], NONE),
     row ("NamedDefaults", U, U, [], NONE),
     row ("NamedFieldPuns", S, S, [], NONE),
     row ("NamedWildCards", U, U, [], NONE),
     row ("NegativeLiterals", S, S, [], NONE),
     row ("NondecreasingIndentation", S, S, [], NONE),
     row ("NullaryTypeClasses", U, U, [], SOME (BothForms, "use MultiParamTypeClasses")),
     row ("NumDecimals", S, S, [], NONE),
     row ("NumericUnderscores", S, S, [], NONE),
     row ("OrPatterns", S, S, [], NONE),
     row ("OverlappingInstances", S, S, [], SOME (BothForms, "")),
     row ("OverloadedLabels", U, U, [], NONE),
     row ("OverloadedLists", U, U, [], NONE),
     row ("OverloadedRecordDot", U, U, [], NONE),
     row ("OverloadedRecordUpdate", U, U, [], NONE),
     row ("OverloadedStrings", S, S, [], NONE),
     row ("PackageImports", U, U, [], NONE),
     row ("ParallelArrays", I, U, [(true, "ParallelListComp")], NONE),
     row ("ParallelListComp", S, S, [], NONE),
     row ("PartialTypeSignatures", U, U, [], NONE),
     row ("PatternGuards", S, S, [], NONE),
     alias ("PatternSignatures", "ScopedTypeVariables", S, S, [(true, "ExplicitForAll")],
            SOME (BothForms, "use ScopedTypeVariables")),
     row ("PatternSynonyms", U, U, [], NONE),
     row ("PolyKinds", U, U, [(true, "KindSignatures")], NONE),
     alias ("PolymorphicComponents", "RankNTypes", S, S, [(true, "ExplicitForAll")], NONE),
     row ("PostfixOperators", S, S, [], NONE),
     row ("QualifiedDo", S, S, [], NONE),
     row ("QuantifiedConstraints", U, U, [(true, "ExplicitForAll")], NONE),
     row ("QuasiQuotes", U, U, [], NONE),
     alias ("Rank2Types", "RankNTypes", S, S, [(true, "ExplicitForAll")], NONE),
     row ("RankNTypes", S, S, [(true, "ExplicitForAll")], NONE),
     row ("RebindableSyntax", U, U, [(false, "ImplicitPrelude")], NONE),
     alias ("RecordPuns", "NamedFieldPuns", S, S, [], SOME (BothForms, "use NamedFieldPuns")),
     row ("RecordWildCards", S, S, [(true, "DisambiguateRecordFields")], NONE),
     row ("RecursiveDo", U, U, [], NONE),
     row ("RelaxedLayout", U, U, [], NONE),
     row ("RelaxedPolyRec", S, I, [], SOME (OffForm, "")),
     row ("RequiredTypeArguments", U, U, [], NONE),
     row ("RoleAnnotations", U, U, [], NONE),
     row ("ScopedTypeVariables", S, S, [(true, "ExplicitForAll")], NONE),
     row ("StandaloneDeriving", S, S, [], NONE),
     row ("StandaloneKindSignatures", S, S, [(false, "CUSKs")], NONE),
     row ("StarIsType", S, S, [], NONE),
     row ("StaticPointers", U, U, [], NONE),
     row ("Strict", S, S, [(true, "StrictData")], NONE),
     row ("StrictData", S, S, [], NONE),
     row ("TemplateHaskell", U, U, [(true, "TemplateHaskellQuotes")], NONE),
     row ("TemplateHaskellQuotes", U, U, [], NONE),
     row ("TraditionalRecordSyntax", S, S, [], NONE),
     row ("TransformListComp", U, U, [], NONE),
     row ("TupleSections", S, S, [], NONE),
     row ("TypeAbstractions", U, U, [], NONE),
     row ("TypeApplications", S, S, [], NONE),
     row ("TypeData", U, U, [], NONE),
     row ("TypeFamilies", U, U, [(true, "MonoLocalBinds"), (true, "KindSignatures"), (true, "ExplicitNamespaces")],
          NONE),
     row ("TypeFamilyDependencies", U, U, [(true, "TypeFamilies")], NONE),
     row ("TypeInType", I, U, [(true, "DataKinds"), (true, "PolyKinds"), (true, "KindSignatures")],
          SOME (BothForms, "use DataKinds+PolyKinds")),
     row ("TypeOperators", S, S, [(true, "ExplicitNamespaces")], NONE),
     row ("TypeSynonymInstances", S, S, [], NONE),
     row ("UnboxedSums", U, U, [], NONE),
     row ("UnboxedTuples", U, U, [(true, "UnboxedSums")], NONE),
     row ("UndecidableInstances", S, S, [], NONE),
     row ("UndecidableSuperClasses", U, U, [], NONE),
     row ("UnicodeSyntax", S, S, [], NONE),
     row ("UnliftedDatatypes", U, U, [(true, "DataKinds"), (true, "StandaloneKindSignatures")], NONE),
     row ("UnliftedFFITypes", U, U, [], NONE),
     row ("UnliftedNewtypes", U, U, [], NONE),
     row ("ViewPatterns", S, S, [], NONE)]

  fun rowOf name = List.find (fn (r : row) => #name r = name) rows

  (* the names a canonical name implies, as GHC's table gives them *)
  fun impliedBy (canonical : string) : (bool * string) list =
    case List.find (fn (r : row) => #canonical r = canonical) rows of
      SOME r => #implies r
    | NONE => []

  (* ---- Languages ---- *)

  (* the rules of the Reports that both editions have: DatatypeContexts,
     FieldSelectors, ImplicitPrelude, StarIsType and TraditionalRecordSyntax
     are features, whose No forms rhc implements (M19), and so is
     MonomorphismRestriction (M27): every one of them is a feature (D4) *)
  val reportRules = ["DatatypeContexts", "FieldSelectors", "ImplicitPrelude", "MonomorphismRestriction", "StarIsType",
                     "TraditionalRecordSyntax"]

  (* an edition's own names: GHC's languageExtensions of the edition, but for
     what GHC adds to the Reports *)
  fun own Haskell98 = reportRules @ ["NPlusKPatterns"]
    | own Haskell2010 = reportRules @ ["DoAndIfThenElse", "EmptyDataDecls", "ForeignFunctionInterface",
                                       "HierarchicalModules", "PatternGuards", "RelaxedPolyRec", "ShebangLine"]

  type t = {edition : edition, names : string list}

  (* GHC's replay of steps (flattenExtensionFlags, setExtensionFlag'): a
     name turned on is in the set, and then each it implies, at that point,
     recursively; one turned off is out, and what it implied stays *)
  fun turn ((true, n), s) = List.foldl turn (if member (n, s) then s else n :: s) (impliedBy n)
    | turn ((false, n), s) = List.filter (fn m => m <> n) s

  fun replayed (e, steps) =
    let
      fun step (On f, s) = turn ((true, featureName f), s)
        | step (Off f, s) = turn ((false, featureName f), s)
        | step (Written w, s) = turn (w, s)
    in
      {edition = e, names = sorted (List.foldl step (own e) steps)}
    end

  (* each edition's language, resolved once: a file is read under one far
     more often than under steps of its own *)
  val haskell98 = replayed (Haskell98, [])
  val haskell2010 = replayed (Haskell2010, [])
  fun ofEdition Haskell98 = haskell98
    | ofEdition Haskell2010 = haskell2010

  fun resolve (e, []) = ofEdition e
    | resolve (e, steps) = replayed (e, steps)
  fun edition ({edition, ...} : t) = edition
  fun names ({names, ...} : t) = names
  fun has ({names, ...} : t, f) = member (featureName f, names)
  fun features t = List.filter (fn f => has (t, f)) all
  fun same (a, b) = features a = features b

  fun canonical t = String.concatWith "," (List.map featureName (features t))

  (* braced, so that the empty set is a key too, not Haskell 98's own *)
  fun key t = if same (t, ofEdition Haskell98) then "" else "{" ^ canonical t ^ "}"

  (* ---- Names ---- *)

  fun formOf name =
    case rowOf name of
      SOME r => SOME (true, r)
    | NONE =>
        if String.isPrefix "No" name then Option.map (fn r => (false, r)) (rowOf (String.extract (name, 2, NONE)))
        else NONE

  fun useOf name = Option.map (fn (on, r : row) => if on then #on r else #off r) (formOf name)

  fun replay (base, written) =
    sorted (List.foldl (fn (n, s) => case formOf n of SOME (on, r) => turn ((on, #canonical r), s) | NONE => s) base written)

  val ghcEditions = ["GHC2021", "GHC2024"]
  val markers = ["Trustworthy", "Unsafe"]

  (* the names rhc knows, as they are written *)
  fun known () =
    ["Haskell98", "Haskell2010", "Safe"] @ ghcEditions @ markers @
    List.concat (List.map (fn (r : row) => [#name r, "No" ^ #name r]) rows)

  (* the edit distance of two names, Levenshtein's *)
  fun distance (a, b) =
    let
      val n = size b
      fun row0 () = Vector.tabulate (n + 1, fn j => j)
      fun next (prev, i) =
        let
          val c = String.sub (a, i - 1)
          fun go (j, acc) =
            if j > n then Vector.fromList (List.rev acc)
            else
              let
                val left = hd acc
                val cost = if String.sub (b, j - 1) = c then 0 else 1
                val v = Int.min (Int.min (Vector.sub (prev, j) + 1, left + 1), Vector.sub (prev, j - 1) + cost)
              in
                go (j + 1, v :: acc)
              end
        in
          go (1, [i])
        end
      fun loop (prev, i) = if i > size a then prev else loop (next (prev, i), i + 1)
    in
      Vector.sub (loop (row0 (), 1), n)
    end

  (* the names rhc knows nearest `name`: written in another case, or two
     edits away at most; three at most, the nearest first *)
  fun nearest name =
    let
      val lower = String.map Char.toLower
      fun score k =
        if lower k = lower name then SOME 0
        else let val d = distance (k, name) in if d <= 2 then SOME d else NONE end
      val scored = List.mapPartial (fn k => Option.map (fn d => (d, k)) (score k)) (known ())
      fun insert (x, []) = [x]
        | insert (x as (d, k), (y as (e, l)) :: ys) =
            if d < e orelse (d = e andalso String.< (k, l)) then x :: y :: ys else y :: insert (x, ys)
    in
      List.map #2 (List.take (List.foldl insert [] scored, Int.min (3, length scored)))
    end

  fun read name =
    case name of
      "Haskell98" => Edition Haskell98
    | "Haskell2010" => Edition Haskell2010
    | "Safe" => NotSupported ("Safe Haskell's mode `Safe`", "whose checks rhc does not make")
    | _ =>
        if member (name, ghcEditions) then
          NotSupported ("the edition `" ^ name ^ "`", "which rhc does not support (it needs rank-N types, kinds and " ^
                                                      "type families: the haskell2010 roadmap's D5)")
        else if member (name, markers) then Marker name
        else
          case formOf name of
            SOME (on, r) =>
              (case (if on then #on r else #off r) of
                 Supported => Steps [Written (on, #canonical r)]
               | Inert => if on then Steps [Written (true, #canonical r)] else Steps []
               | Unsupported => NotSupported ("the extension `" ^ name ^ "`", "which rhc does not support"))
          | NONE => Unknown (nearest name)

  fun deprecation name =
    case formOf name of
      SOME (false, {name = "RelaxedPolyRec", ...}) =>
        SOME ("`NoRelaxedPolyRec` turns nothing off: a module of Haskell 2010 keeps its dependency analysis, as " ^
              "under GHC, which says \"You can't turn off RelaxedPolyRec any more\"")
    | SOME (on, {deprecated = SOME (which, advice), ...}) =>
        if which = BothForms orelse (on andalso which = OnForm) orelse (not on andalso which = OffForm) then
          SOME ("`" ^ name ^ "`, which GHC deprecates" ^ (if advice = "" then "" else ": " ^ advice))
        else NONE
    | _ => NONE

  fun refusal (name, where_) =
    let val tail = ": " ^ (if where_ = "-X" then "a command line" else "a file") ^ " that asks for it is refused (12.3)"
    in
      case read name of
        NotSupported (what, why) => SOME (what ^ ", in " ^ where_ ^ ", " ^ why ^ tail)
      | Unknown near =>
          SOME ("the language `" ^ name ^ "`, in " ^ where_ ^ ", which rhc does not know" ^ tail ^
                (case near of
                   [] => ""
                 | _ => "; rhc knows " ^ String.concatWith ", " (List.map (fn n => "`" ^ n ^ "`") near)))
      | _ => NONE
    end

  (* ---- Hints (D11) ---- *)

  datatype wants = One of string | AnyOf of string list | AllOf of string list

  fun hint (t, w) =
    let
      val (ns, conj) = case w of One n => ([n], "") | AnyOf ns => (ns, "or") | AllOf ns => (ns, "and")
      fun quoted n = "`" ^ n ^ "`"
      fun joined xs =
        case List.rev xs of
          [] => ""
        | [x] => x
        | last :: rest => String.concatWith ", " (List.rev rest) ^ " " ^ conj ^ " " ^ last
      fun supported n = n = "HierarchicalModules" orelse useOf n = SOME Supported
      val (yes, no) = List.partition supported ns
      fun switch n = if n = "HierarchicalModules" then "--dotted-names" else "-X" ^ n
      (* -XHaskell2010 where 2010 has them all and 98 not: a rule of both,
         turned off, stays off under either edition *)
      val in2010 = List.all (fn n => member (n, own Haskell2010) andalso not (member (n, own Haskell98))) yes
      val how =
        case edition t of
          Haskell98 =>
            String.concatWith " or " (List.map switch yes @ (if in2010 then ["-XHaskell2010"] else [])) ^
            " on the command line (a module of Haskell 98 reads no extension from its header)"
        | Haskell2010 =>
            String.concatWith " or "
              (List.map (fn n => if n = "HierarchicalModules" then "--dotted-names"
                                 else "{-# LANGUAGE " ^ n ^ " #-} or -X" ^ n) yes)
      val said =
        case (yes, no) of
          ([], _) => ", which rhc does not support"
        | (_, []) => ": " ^ how
        | _ => " (" ^ joined (List.map quoted no) ^ ", which rhc does not support): " ^ how
    in
      "hint: " ^ joined (List.map quoted ns) ^ " would allow it" ^ said
    end

  (* ---- A module's language ---- *)

  fun ofSetting ({edition, steps} : setting) = resolve (edition, steps)

  fun stepText (On f) = "+" ^ featureName f
    | stepText (Off f) = "-" ^ featureName f
    | stepText (Written (true, n)) = "+" ^ n
    | stepText (Written (false, n)) = "-" ^ n

  fun settingKey ({edition, steps} : setting) =
    if edition = Haskell98 andalso null steps then ""
    else String.concatWith " " (editionName edition :: List.map stepText steps)

  fun ofHeader ({edition = base, steps} : setting, names : {name : string, at : int} list) =
    let
      (* an edition rhc does not support is refused in any module: an
         edition's name is read in every one *)
      val () = case List.find (fn {name, ...} => member (name, ghcEditions)) names of
                 SOME {name, at} => raise Refused (at, valOf (refusal (name, "the module's header")))
               | NONE => ()
      val e = List.foldl (fn ({name, ...}, e) => case read name of Edition e' => e' | _ => e) base names
      fun one ({name, at}, (acc, marker, warnings)) =
        let
          val warnings = case deprecation name of SOME w => warnings @ [(at, w)] | NONE => warnings
          fun refuse () = raise Refused (at, valOf (refusal (name, "the module's header")))
        in
          case read name of
            Edition _ => (acc, marker, warnings)
          | Steps s => (acc @ s, marker, warnings)
          | Marker m =>
              (case marker of
                 SOME m' =>
                   if m' = m then (acc, marker, warnings)
                   else raise Refused (at, "Safe Haskell's `" ^ m ^ "` after `" ^ m' ^ "`, two modes that exclude " ^
                                           "each other: a combination rhc cannot support (12.3)")
               | NONE => (acc, SOME m, warnings))
          | NotSupported _ => refuse ()
          | Unknown _ => refuse ()
        end
      (* the 98 rule (D6): a module of Haskell 98 reads only the editions its
         header names, and warns of nothing *)
      val (header, _, warnings) = if e = Haskell98 then ([], NONE, []) else List.foldl one ([], NONE, []) names
    in
      {language = resolve (e, steps @ header), warnings = warnings}
    end
end
