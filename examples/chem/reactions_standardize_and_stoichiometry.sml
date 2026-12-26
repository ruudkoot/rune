(* Standalone Rune-only example: molecular standardization, tautomer
   canonicalization, Bemis-Murcko scaffolds, BRICS/RECAP fragmentation,
   SMIRKS reaction execution, RXN/RDfile round-trip, and exact Rational.t
   stoichiometry balancing. *)
structure ReactionsStandardizeAndStoichiometryExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("reactions_standardize_and_stoichiometry: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun run () : unit =
    let
      (* Standardization: metal disconnection, nitro normalization, salt stripping, uncharging *)
      val raw = ChemSmiles.parseUnsanitized ChemLimits.defaults "[Na]OC(=O)c1ccc(N(=O)=O)cc1.O"
      val std = ChemStandardize.standardize raw
      val stdSm = ChemSmiles.toCanonicalSmiles std
      val () = need (stdSm = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C(O)c1ccc([N+](=O)[O-])cc1"),
                     "standardize mismatch: " ^ stdSm)

      (* Tautomers, Bemis-Murcko scaffold, BRICS, and RECAP *)
      val pyridinol = ChemSmiles.parse "Oc1ccccn1"
      val tauts = ChemStandardize.enumerateTautomers {maxTautomers = 16} pyridinol
      val canonTaut = ChemStandardize.canonicalTautomer pyridinol
      val () = need (List.length tauts >= 2
                     andalso ChemSmiles.toCanonicalSmiles canonTaut
                             = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=c1cccc[nH]1"),
                     "canonical tautomer mismatch")
      val asp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val scaffold = ChemStandardize.murckoScaffold asp
      val generic = ChemStandardize.murckoGeneric asp
      val brics = ChemStandardize.bricsDecomposeWith ChemSmiles.toCanonicalSmiles asp
      val recap = ChemStandardize.recapDecomposeWith ChemSmiles.toCanonicalSmiles asp
      val () = need (ChemSmiles.toCanonicalSmiles scaffold = "c1ccccc1"
                     andalso ChemSmiles.toCanonicalSmiles generic = "C1CCCCC1"
                     andalso not (List.null brics) andalso not (List.null recap),
                     "scaffold or decomposition check failed")

      (* SMIRKS amide-coupling reaction & RXN/RDfile round-trip *)
      val amideRxn = ChemReactionIo.parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]"
      val acid = ChemSmiles.parse "CC(=O)O"
      val amine = ChemSmiles.parse "CN"
      val prodSets = ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 16} amideRxn [acid, amine]
      val () = need (List.length prodSets = 1 andalso List.length (hd prodSets) = 1,
                     "expected single amide product")
      val amideProd = hd (hd prodSets)
      val amideSm = ChemSmiles.toCanonicalSmiles amideProd
      val () = need (amideSm = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)NC"),
                     "unexpected amide product: " ^ amideSm)

      val rxnV2 = ChemReactionIo.toRxnV2000 amideRxn
      val rxnV3 = ChemReactionIo.toRxnV3000 amideRxn
      val parsedV2 = ChemReactionIo.parseRxn rxnV2
      val parsedV3 = ChemReactionIo.parseRxn rxnV3
      val rdRound = ChemReactionIo.parseRdfile (ChemReactionIo.toRdfile [amideRxn])
      val () = need (List.length (ChemReaction.reactants parsedV2) = 2
                     andalso List.length (ChemReaction.products parsedV3) = 1
                     andalso List.length rdRound = 1,
                     "RXN/RDfile round-trip failed")

      (* Exact Rational.t stoichiometry balancing + limiting reagent + atom economy *)
      (* Propane combustion: C3H8 + 5 O2 -> 3 CO2 + 4 H2O *)
      val comb = ChemReaction.balanceEquation {
        reactants = [[(6, 3), (1, 8)], [(8, 2)]],
        products = [[(6, 1), (8, 2)], [(1, 2), (8, 1)]],
        reactantCharges = [0, 0],
        productCharges = [0, 0]
      }
      val () = need (
        #reactantCoeffs comb = [IntInf.fromInt 1, IntInf.fromInt 5]
        andalso #productCoeffs comb = [IntInf.fromInt 3, IntInf.fromInt 4],
        "propane combustion balance failed")

      (* Permanganate / Fe2+ redox in acidic solution:
         MnO4- + 5 Fe2+ + 8 H+ -> Mn2+ + 5 Fe3+ + 4 H2O *)
      val redox = ChemReaction.balanceEquation {
        reactants = [[(25, 1), (8, 4)], [(26, 1)], [(1, 1)]],
        products = [[(25, 1)], [(26, 1)], [(1, 2), (8, 1)]],
        reactantCharges = [~1, 2, 1],
        productCharges = [2, 3, 0]
      }
      val () = need (
        #reactantCoeffs redox = [IntInf.fromInt 1, IntInf.fromInt 5, IntInf.fromInt 8]
        andalso #productCoeffs redox = [IntInf.fromInt 1, IntInf.fromInt 5, IntInf.fromInt 4],
        "redox stoichiometry balance failed")

      val lim = ChemReaction.limitingReagent {
        stoichCoeffs = #reactantCoeffs comb,
        molesAvailable = [Rational.make (IntInf.fromInt 3, IntInf.fromInt 2), Rational.fromInt 6]
      }
      val () = need (#limitingIndex lim = 1, "expected O2 as limiting reagent")

      val addRxn = ChemReactionIo.parseSmirks "C=C.O>>CCO"
      val massInfo = ChemReaction.reactionMassSummary addRxn
      val () = need (Real.abs (#atomEconomy massInfo - 100.0) < 1.0e~6,
                     "expected 100% atom economy for hydration")
    in
      print "Chem Example 2: Reactions, Standardization & Exact Stoichiometry\n";
      print ("  standardized: " ^ stdSm ^ " canonicalTautomer=" ^ ChemSmiles.toCanonicalSmiles canonTaut ^ "\n");
      print ("  scaffold=" ^ ChemSmiles.toCanonicalSmiles scaffold
             ^ " bricsFragments=" ^ Int.toString (List.length brics)
             ^ " recapFragments=" ^ Int.toString (List.length recap) ^ "\n");
      print ("  amideCoupling: product=" ^ amideSm
             ^ " atomEconomy(C=C+H2O)=" ^ fmt2 (#atomEconomy massInfo) ^ "%\n");
      print ("  stoichiometry: redoxMnO4Coeffs=["
             ^ String.concatWith "," (List.map IntInf.toString (#reactantCoeffs redox))
             ^ "] -> ["
             ^ String.concatWith "," (List.map IntInf.toString (#productCoeffs redox))
             ^ "] extent=" ^ Rational.toString (#reactionExtent lim) ^ "\n")
    end
end

val () = ReactionsStandardizeAndStoichiometryExample.run ()
