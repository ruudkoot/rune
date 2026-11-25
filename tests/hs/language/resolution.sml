(* The resolution of language settings held to GHC's (the haskell2010
   roadmap's D5, M5): HsLanguage.replay, GHC's replay of the names written
   over an edition's names, against E13's 18 captures of GHC 9.4.7's `:show
   language` (results/E13/showlang.tsv; the nineteenth, -fglasgow-exts, is a
   flag rhc does not read), each a command line and the modifiers GHC shows
   against the edition it names last: a name GHC turned on beside it, `+`,
   or off, `-`. GHC 9.4.7's editions are as its own tables give them
   (results/E5/probes/api/tables-947.txt), GHC2021 the default; the
   implications are rhc's table's, GHC 9.14.1's. And E5's probes of
   resolution: each probe file's header read by HsHeader after the probe's
   flags, the names of RELEVANT it turns on held to GHC's. *)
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

  (* E5's probes whose answer is their resolution alone: the flags, the
     file whose header follows them, and the edition and the names of
     RELEVANT on that E13's model gave, which agreed with GHC 9.4.7 on every
     one (results/E13/predictions.tsv; the probes of CPP, Safe Haskell, -f
     flags, literate files, two modules and E5's P18 are not of resolution
     alone, and P09g names GHC2024, which GHC 9.4.7 lacks) *)
  val relevant =
    ["TupleSections", "MonoLocalBinds", "GADTs", "GADTSyntax", "ExplicitNamespaces", "TypeOperators",
     "ImplicitPrelude", "RebindableSyntax", "ExplicitForAll", "RankNTypes", "GeneralizedNewtypeDeriving",
     "NPlusKPatterns", "NondecreasingIndentation", "DatatypeContexts", "Cpp", "MagicHash", "StaticPointers",
     "TemplateHaskellQuotes", "UnboxedTuples", "UnboxedSums", "LambdaCase", "BangPatterns", "OverloadedStrings",
     "NamedWildCards", "ForeignFunctionInterface"]

  val probes =
    [("P01a", "-", "tsec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P01b", "-XHaskell2010", "tsec.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P01c", "-XHaskell98", "tsec.hs", "Haskell98",
      ["DatatypeContexts", "ImplicitPrelude", "NPlusKPatterns", "NondecreasingIndentation"]),
     ("P02a", "-XTupleSections -XHaskell2010", "tsec.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P02b", "-XNoTupleSections -XGHC2021", "tsec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TypeOperators"]),
     ("P02c", "-XHaskell2010 -XGHC2021", "tsec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P02d", "-XGHC2021 -XHaskell2010", "tsec.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P02e", "-XTupleSections -XNoTupleSections", "tsec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TypeOperators"]),
     ("P02f", "-XNoTupleSections -XTupleSections", "tsec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P03a", "-XTupleSections", "tsec_p_h2010.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P03b", "-XTupleSections", "tsec_p_no.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TypeOperators"]),
     ("P03c", "-XNoTupleSections", "tsec_p_ghc2021.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TypeOperators"]),
     ("P03d", "-XGHC2021", "tsec_p_h2010.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P03e", "-", "tsec_p_ghc2021_h2010.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P03f", "-", "tsec_p_h2010_ghc2021.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P04a", "-XHaskell2010", "mlb.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P04b", "-XHaskell2010 -XGADTs", "mlb.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GADTSyntax", "GADTs", "ImplicitPrelude", "MonoLocalBinds"]),
     ("P04c", "-XHaskell2010 -XGADTs -XNoMonoLocalBinds", "mlb.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GADTSyntax", "GADTs", "ImplicitPrelude"]),
     ("P04d", "-XHaskell2010 -XNoMonoLocalBinds -XGADTs", "mlb.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GADTSyntax", "GADTs", "ImplicitPrelude", "MonoLocalBinds"]),
     ("P04e", "-XHaskell2010 -XGADTs -XNoGADTs", "mlb.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GADTSyntax", "ImplicitPrelude", "MonoLocalBinds"]),
     ("P04f", "-XHaskell2010 -XTypeFamilies", "mlb.hs", "Haskell2010",
      ["DatatypeContexts", "ExplicitNamespaces", "ForeignFunctionInterface", "ImplicitPrelude", "MonoLocalBinds"]),
     ("P04g", "-XHaskell2010", "mlb_p_gadts_no.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GADTSyntax", "GADTs", "ImplicitPrelude"]),
     ("P04h", "-XHaskell2010", "mlb_p_no_gadts.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GADTSyntax", "GADTs", "ImplicitPrelude", "MonoLocalBinds"]),
     ("P04i", "-XGHC2021 -XNoMonoLocalBinds -XGADTs -XHaskell2010", "mlb.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GADTSyntax", "GADTs", "ImplicitPrelude", "MonoLocalBinds"]),
     ("P05a", "-", "expns.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P05b", "-XTypeOperators", "expns.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ExplicitNamespaces", "ForeignFunctionInterface", "GADTSyntax",
       "GeneralizedNewtypeDeriving", "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections",
       "TypeOperators"]),
     ("P05c", "-XExplicitNamespaces", "expns.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ExplicitNamespaces", "ForeignFunctionInterface", "GADTSyntax",
       "GeneralizedNewtypeDeriving", "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections",
       "TypeOperators"]),
     ("P06a", "-XHaskell2010 -XRebindableSyntax", "rebind.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "RebindableSyntax"]),
     ("P06b", "-XHaskell2010 -XRebindableSyntax -XImplicitPrelude", "rebind.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "RebindableSyntax"]),
     ("P06c", "-XHaskell2010 -XImplicitPrelude -XRebindableSyntax", "rebind.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "RebindableSyntax"]),
     ("P06d", "-XImplicitPrelude", "rebind_p.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "NamedWildCards", "RankNTypes", "RebindableSyntax", "TupleSections", "TypeOperators"]),
     ("P07a", "-XHaskell2010", "forall.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P07b", "-XHaskell2010 -XImpredicativeTypes", "forall.hs", "Haskell2010",
      ["DatatypeContexts", "ExplicitForAll", "ForeignFunctionInterface", "ImplicitPrelude", "RankNTypes"]),
     ("P07c", "-XNoExplicitForAll", "forall.hs", "GHC2021",
      ["BangPatterns", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving", "ImplicitPrelude",
       "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P07d", "-XHaskell2010 -XRankNTypes -XNoExplicitForAll", "rank2.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "RankNTypes"]),
     ("P07e", "-XHaskell2010 -XRank2Types", "rank2.hs", "Haskell2010",
      ["DatatypeContexts", "ExplicitForAll", "ForeignFunctionInterface", "ImplicitPrelude", "RankNTypes"]),
     ("P07f", "-XHaskell2010 -XPolymorphicComponents", "rank2.hs", "Haskell2010",
      ["DatatypeContexts", "ExplicitForAll", "ForeignFunctionInterface", "ImplicitPrelude", "RankNTypes"]),
     ("P07g", "-XHaskell2010 -XGeneralisedNewtypeDeriving", "gnd.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "GeneralizedNewtypeDeriving", "ImplicitPrelude"]),
     ("P07h", "-XHaskell2010 -XGeneralisedNewtypeDeriving -XNoGeneralizedNewtypeDeriving", "gnd.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P08a", "-", "dep_DoRec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08b", "-", "dep_RecordPuns.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08c", "-", "dep_PatternSignatures.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08d", "-", "dep_NoDoRec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08e", "-", "dep_Rank2Types.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08f", "-", "dep_PolymorphicComponents.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08g", "-", "dep_GeneralisedNewtypeDeriving.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08h", "-", "dep_NullaryTypeClasses.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08i", "-", "dep_TypeInType.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08j", "-", "dep_NoRelaxedPolyRec.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08k", "-", "dep_DatatypeContexts.hs", "GHC2021",
      ["BangPatterns", "DatatypeContexts", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax",
       "GeneralizedNewtypeDeriving", "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections",
       "TypeOperators"]),
     ("P08l", "-", "dep_AutoDeriveTypeable.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08m", "-", "dep_OverlappingInstances.hs", "GHC2021",
      ["BangPatterns", "ExplicitForAll", "ForeignFunctionInterface", "GADTSyntax", "GeneralizedNewtypeDeriving",
       "ImplicitPrelude", "NamedWildCards", "RankNTypes", "TupleSections", "TypeOperators"]),
     ("P08n", "-XHaskell2010 -XDatatypeContexts", "plain.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P08o", "-XHaskell2010", "plain.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P09j", "-XHaskell2010", "tsec_lower.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P10a", "-XHaskell2010", "tsec_after_module.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P10b", "-XHaskell2010", "tsec_after_comments.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P10c", "-XHaskell2010", "tsec_in_comment.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P10d", "-XHaskell2010", "tsec_shebang.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P10e", "-XHaskell2010", "tsec_typo.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P10f", "-XHaskell2010", "tsec_multi.hs", "Haskell2010",
      ["BangPatterns", "DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "LambdaCase",
       "TupleSections"]),
     ("P11a", "-XHaskell2010", "tsec_opt.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P11b", "-XHaskell2010", "tsec_options.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P11c", "-XHaskell2010", "tsec_lang_opt.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P11d", "-XHaskell2010", "tsec_opt_lang.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TupleSections"]),
     ("P14a", "-XHaskell2010", "magic.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P14b", "-XHaskell2010 -XMagicHash", "magic.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "MagicHash"]),
     ("P14c", "-XHaskell2010", "static.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P14d", "-XHaskell2010 -XStaticPointers", "static.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "StaticPointers"]),
     ("P14e", "-XHaskell2010", "listcomp_e.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P14f", "-XHaskell2010", "thq_listcomp.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "TemplateHaskellQuotes"]),
     ("P14g", "-XHaskell2010", "unboxed_section.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P14h", "-XHaskell2010 -XUnboxedTuples", "unboxed_section.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "UnboxedSums", "UnboxedTuples"]),
     ("P14i", "-XHaskell2010 -XUnboxedSums", "unboxed_section.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude", "UnboxedSums"]),
     ("P14j", "-XHaskell2010", "th_dollar.hs", "Haskell2010",
      ["DatatypeContexts", "ForeignFunctionInterface", "ImplicitPrelude"]),
     ("P11e", "-", "opt_h98.hs", "Haskell98",
      ["DatatypeContexts", "ImplicitPrelude", "NPlusKPatterns", "NondecreasingIndentation"])]

  fun readFile path =
    let val i = TextIO.openIn path
    in TextIO.inputAll i before TextIO.closeIn i end

  fun probe (id, flags, file, edition, expected) () =
    let
      val root = getOpt (OS.Process.getEnv "RUNE_TEST_ROOT", ".")
      val text = readFile (root ^ "/tests/hs/language/probes/" ^ file)
      val given = if flags = "-" then [] else String.tokens Char.isSpace flags
      val written = List.map (fn w => String.extract (w, 2, NONE)) given @ List.map #name (HsHeader.languages text)
      fun isEdition n = isSome (List.find (fn (k, _) => k = n) editions)
      val base = List.foldl (fn (n, e) => if isEdition n then n else e) "GHC2021" written
      val set = HsLanguage.replay (#2 (valOf (List.find (fn (k, _) => k = base) editions)), written)
      val got = List.filter (fn n => member (n, set)) relevant
      val want = List.filter (fn n => member (n, expected)) relevant
    in
      Expect.that (id ^ ": the edition " ^ base ^ " where GHC's is " ^ edition, base = edition);
      Expect.that (id ^ ": " ^ String.concatWith "," got ^ " where GHC's are " ^ String.concatWith "," want, got = want)
    end
end

structure HsResolutionTestMain = Main (struct
  val name = "hs-resolution"
  val tests = Test.describe "hs-resolution"
                (List.map (fn c as (flags, _, _) => Test.it flags (HsResolutionTests.one c)) HsResolutionTests.captures
                 @ List.map (fn p as (id, _, _, _, _) => Test.it id (HsResolutionTests.probe p))
                     HsResolutionTests.probes)
end)
val () = HsResolutionTestMain.main ()
