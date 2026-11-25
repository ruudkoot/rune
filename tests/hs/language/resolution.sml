(* The resolution of language settings held to GHC's (the haskell2010
   roadmap's D5, M5): HsLanguage.replay, GHC's replay of the names written
   over an edition's names, against E13's 18 captures of GHC 9.4.7's `:show
   language` (results/E13/showlang.tsv; the nineteenth, -fglasgow-exts, is a
   flag rhc does not read), each a command line and the modifiers GHC shows
   against the edition it names last: a name GHC turned on beside it, `+`,
   or off, `-`. GHC 9.4.7's editions are as its own tables give them
   (results/E5/probes/api/tables-947.txt), GHC2021 the default; the
   implications are rhc's table's, GHC 9.14.1's. *)
structure HsResolutionTests =
struct
  val editions =
    [("Haskell98",
      ["ImplicitPrelude", "StarIsType", "CUSKs", "MonomorphismRestriction", "NPlusKPatterns", "DatatypeContexts",
       "TraditionalRecordSyntax", "FieldSelectors", "NondecreasingIndentation", "DeepSubsumption"]),
     ("Haskell2010",
      ["ImplicitPrelude", "StarIsType", "CUSKs", "MonomorphismRestriction", "DatatypeContexts",
       "TraditionalRecordSyntax", "EmptyDataDecls", "ForeignFunctionInterface", "PatternGuards", "DoAndIfThenElse",
       "FieldSelectors", "RelaxedPolyRec", "DeepSubsumption"]),
     ("GHC2021",
      ["ImplicitPrelude", "StarIsType", "MonomorphismRestriction", "TraditionalRecordSyntax", "EmptyDataDecls",
       "ForeignFunctionInterface", "PatternGuards", "DoAndIfThenElse", "FieldSelectors", "RelaxedPolyRec",
       "BangPatterns", "BinaryLiterals", "ConstrainedClassMethods", "ConstraintKinds", "DeriveDataTypeable",
       "DeriveFoldable", "DeriveFunctor", "DeriveGeneric", "DeriveLift", "DeriveTraversable", "EmptyCase",
       "EmptyDataDeriving", "ExistentialQuantification", "ExplicitForAll", "FlexibleContexts", "FlexibleInstances",
       "GADTSyntax", "GeneralizedNewtypeDeriving", "HexFloatLiterals", "ImportQualifiedPost", "InstanceSigs",
       "KindSignatures", "MultiParamTypeClasses", "NamedFieldPuns", "NamedWildCards", "NumericUnderscores",
       "PolyKinds", "PostfixOperators", "RankNTypes", "ScopedTypeVariables", "StandaloneDeriving",
       "StandaloneKindSignatures", "TupleSections", "TypeApplications", "TypeOperators", "TypeSynonymInstances"])]

  (* each capture: its flags, the edition GHC shows, and its modifiers *)
  val captures =
    [("-", "GHC2021", ""),
     ("-XHaskell2010", "Haskell2010", ""),
     ("-XHaskell2010 -XGADTs", "Haskell2010", "+GADTSyntax +GADTs +MonoLocalBinds"),
     ("-XHaskell2010 -XGADTs -XNoGADTs", "Haskell2010", "+GADTSyntax +MonoLocalBinds"),
     ("-XHaskell2010 -XGADTs -XNoMonoLocalBinds", "Haskell2010", "+GADTSyntax +GADTs"),
     ("-XHaskell2010 -XImpredicativeTypes", "Haskell2010", "+ExplicitForAll +ImpredicativeTypes +RankNTypes"),
     ("-XHaskell2010 -XRebindableSyntax", "Haskell2010", "+RebindableSyntax -ImplicitPrelude"),
     ("-XHaskell2010 -XTypeInType", "Haskell2010", "+DataKinds +KindSignatures +PolyKinds +TypeInType"),
     ("-XHaskell2010 -XDerivingVia", "Haskell2010", "+DerivingStrategies +DerivingVia"),
     ("-XHaskell2010 -XDeriveTraversable", "Haskell2010", "+DeriveFoldable +DeriveFunctor +DeriveTraversable"),
     ("-XHaskell2010 -XUnboxedTuples", "Haskell2010", "+UnboxedSums +UnboxedTuples"),
     ("-XHaskell2010 -XTemplateHaskell", "Haskell2010", "+TemplateHaskell +TemplateHaskellQuotes"),
     ("-XHaskell2010 -XStandaloneKindSignatures", "Haskell2010", "+StandaloneKindSignatures -CUSKs"),
     ("-XHaskell2010 -XUnliftedDatatypes", "Haskell2010",
      "+DataKinds +StandaloneKindSignatures +UnliftedDatatypes -CUSKs"),
     ("-XHaskell2010 -XAutoDeriveTypeable", "Haskell2010", "+AutoDeriveTypeable +DeriveDataTypeable"),
     ("-XHaskell2010 -XSafe", "Haskell2010", ""),
     ("-XHaskell98", "Haskell98", ""),
     ("-XGHC2021 -XNoTypeOperators -XTypeOperators", "GHC2021", "+ExplicitNamespaces")]

  fun member (x, xs) = List.exists (fn y => y = x) xs

  (* the modifiers a set shows against an edition's: what is on beside it,
     `+`, each in order, then what is off, `-` *)
  fun modifiers (base, set) =
    let
      fun sorted xs = List.foldl (fn (x, acc) => let val (a, b) = List.partition (fn y => String.< (y, x)) acc
                                                 in a @ [x] @ b end) [] xs
      val on = sorted (List.filter (fn n => not (member (n, base))) set)
      val off = sorted (List.filter (fn n => not (member (n, set))) base)
    in
      String.concatWith " " (List.map (fn n => "+" ^ n) on @ List.map (fn n => "-" ^ n) off)
    end

  fun one (flags, edition, expected) () =
    let
      val words = if flags = "-" then [] else String.tokens Char.isSpace flags
      val names = List.map (fn w => String.extract (w, 2, NONE)) words
      (* the edition the command line names last, GHC2021 where none *)
      fun isEdition n = isSome (List.find (fn (k, _) => k = n) editions)
      val base = List.foldl (fn (n, e) => if isEdition n then n else e) "GHC2021" names
      val set = #2 (valOf (List.find (fn (k, _) => k = base) editions))
      val got = modifiers (set, HsLanguage.replay (set, names))
    in
      Expect.that (flags ^ ": the edition " ^ base ^ " where GHC shows " ^ edition, base = edition);
      Expect.that (flags ^ ": " ^ got ^ " where GHC shows " ^ expected, got = expected)
    end
end

structure HsResolutionTestMain = Main (struct
  val name = "hs-resolution"
  val tests = Test.describe "hs-resolution"
                (List.map (fn c as (flags, _, _) => Test.it flags (HsResolutionTests.one c)) HsResolutionTests.captures)
end)
val () = HsResolutionTestMain.main ()
