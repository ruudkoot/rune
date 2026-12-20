(* M13 capped-heap bomb-resistance proof: verifies all 16 adversarial SGML bomb
   classes are cleanly rejected with SgmlPos.SgmlError inside a hard 16 MiB VM
   heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. Billion Laughs general entity expansion bomb
     2. Parameter entity expansion bomb inside DTD
     3. Direct & mutual general/parameter entity recursion cycles
     4. SHORTREF-triggered entity expansion loop
     5. #DEFAULT entity self-recursion bomb
     6. Exponential AND-connector content model (a1 & a2 & ... & a30)
     7. Deeply nested element bomb exceeding maxElementDepth
     8. Cyclic/cascading OMITTAG DTD inference guard
     9. Recursive SUBDOC chain exceeding maxSubdocDepth
    10. CONCUR instance flood exceeding maxConcurInstances
    11. Giant literal / comment / PI token bomb exceeding maxTokenBytes
    12. Excessive attribute count flood exceeding maxAttributes
    13. Cyclic OASIS TR 9401 CATALOG chain exceeding cycle/depth guard
    14. XXE external DTD & entity fetch blocked under SgmlConfig.Deny
    15. Malformed UTF-8 & lone UTF-16 surrogate byte attacks
    16. Forbidden UNUSED non-SGML control character attack *)
structure SgmlBombBound =
struct
  fun raisesSgml (name : string) (cats : SgmlPos.error_category list) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn SgmlPos.SgmlError e => List.exists (fn c => #category e = c) cats | _ => false
    }

  fun main () =
    let
      val tightLim : SgmlConfig.limits = {
        maxInputBytes = SOME 65536,
        maxElementDepth = SOME 32,
        maxEntityDepth = SOME 16,
        maxEntityExpansions = SOME 500,
        maxExpandedBytes = SOME 4096,
        maxAttributes = SOME 32,
        maxTokenBytes = SOME 2048,
        maxDtdStates = SOME 128,
        maxSubdocDepth = SOME 4,
        maxConcurInstances = SOME 2,
        maxCatalogDepth = SOME 8
      }
      val tightCfg = SgmlConfig.withLimits tightLim SgmlConfig.default

      val geBomb =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)>\n" ^
        "<!ENTITY e0 \"AAAAAAAAAAAAAAAA\">\n" ^
        String.concat (List.tabulate (20, fn i =>
          "<!ENTITY e" ^ Int.toString (i + 1) ^ " \"&e" ^ Int.toString i ^ ";&e" ^ Int.toString i ^ ";\">\n")) ^
        "]><d>&e20;</d>"

      val peBomb =
        "<!DOCTYPE d [\n" ^
        "<!ENTITY % p0 \"AAAAAAAAAAAAAAAA\">\n" ^
        String.concat (List.tabulate (18, fn i =>
          "<!ENTITY % p" ^ Int.toString (i + 1) ^ " \"%p" ^ Int.toString i ^ ";%p" ^ Int.toString i ^ ";\">\n")) ^
        "<!ENTITY x \"%p18;\">\n<!ELEMENT d - - (#PCDATA)>]><d>&x;</d>"

      val cycGe = "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY a \"&b;\"><!ENTITY b \"&a;\">]><d>&a;</d>"
      val cycPe = "<!DOCTYPE d [<!ENTITY % a \"%b;\"><!ENTITY % b \"%a;\">%a;<!ELEMENT d - - (#PCDATA)>]><d/>"
      val srLoop =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY star \"*\"><!SHORTREF m '*' star><!USEMAP m d>]><d>*</d>"
      val defLoop =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY #DEFAULT \"&missing;\">]><d>&start;</d>"
      val andBomb =
        "<!ELEMENT big - - (" ^
        String.concatWith " & " (List.tabulate (30, fn i => "a" ^ Int.toString i)) ^ ")>"
      val deepDoc =
        "<!DOCTYPE a [<!ELEMENT a - - (a?)>]>" ^
        BombHarness.repeatStr ("<a>", 50) ^ BombHarness.repeatStr ("</a>", 50)
      val omitCyc =
        "<!DOCTYPE a [<!ELEMENT a O O (b)><!ELEMENT b O O (a)>]>unexpected-text"

      val subSelf = "<!DOCTYPE s [<!ELEMENT s - - (#PCDATA)><!ENTITY self SYSTEM \"loop.sgm\" SUBDOC>]><s >&self;</s>"
      val subCfg = SgmlConfig.withResolver (SgmlConfig.InMemory {
        byPublic = [], bySystem = [("loop.sgm", subSelf)], byEntity = []
      }) tightCfg

      val bf = SgmlDecl.featuresOf SgmlDecl.basic
      val cf = {
        datatag = false, omittag = false, rank = false, shorttag = #shorttag bf,
        emptynrm = false, implydef = #implydef bf,
        linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
        concur = SOME 10, subdoc = NONE, formal = false, urn = false,
        keepRsRe = false, validity = SgmlDecl.ValidityType,
        entitiesRef = SgmlDecl.EntRefAny, entitiesIntegral = false
      }
      val concurCfg = SgmlConfig.withDecl (SgmlDecl.withFeatures cf SgmlDecl.basic) tightCfg
      val concurFlood =
        "<!DOCTYPE d1 [<!ELEMENT d1 - - EMPTY>]>" ^
        "<!DOCTYPE d2 [<!ELEMENT d2 - - EMPTY>]>" ^
        "<!DOCTYPE d3 [<!ELEMENT d3 - - EMPTY>]><(d1)d1>"

      val giantCom = "<!DOCTYPE d [<!ELEMENT d - - EMPTY>]><!--" ^ BombHarness.repeatStr ("x", 4000) ^ "--><d>"
      val giantPi = "<!DOCTYPE d [<!ELEMENT d - - EMPTY>]><?" ^ BombHarness.repeatStr ("p", 4000) ^ "><d>"
      val attrFlood =
        "<!DOCTYPE d [<!ELEMENT d - - EMPTY>]><d " ^
        String.concat (List.tabulate (50, fn i => "a" ^ Int.toString i ^ "=\"1\" ")) ^ ">"

      fun testCatalogCycle () =
        let
          val catA = OS.FileSys.tmpName ()
          val catB = OS.FileSys.tmpName ()
          fun writeF (p, s) =
            let val o1 = TextIO.openOut p
            in (TextIO.output (o1, s); TextIO.closeOut o1) handle ex => (TextIO.closeOut o1; raise ex) end
          val ok =
            (writeF (catA, "CATALOG \"" ^ catB ^ "\"\n");
             writeF (catB, "CATALOG \"" ^ catA ^ "\"\n");
             raisesSgml "13_catalog_cycle" [SgmlPos.Catalog] (fn () => SgmlCatalog.parseFile catA))
            handle ex => ((OS.FileSys.remove catA handle _ => ()); (OS.FileSys.remove catB handle _ => ()); raise ex)
          val () = OS.FileSys.remove catA handle _ => ()
          val () = OS.FileSys.remove catB handle _ => ()
        in
          ok
        end

      val xxeDtd = "<!DOCTYPE d SYSTEM \"/etc/passwd\"><d/>"
      val xxeEnt = "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY x SYSTEM \"/etc/passwd\">]><d>&x;</d>"
      val badUtf8 = Word8Vector.fromList [0wx3C, 0wx61, 0wx3E, 0wxFF, 0wxFE, 0wx3C, 0wx2F, 0wx61, 0wx3E]
      val badU16 = Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wxD8, 0wx41, 0wx00]
      val badCtrl = "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)>]><d>bad\007char</d>"

      val capLim : SgmlConfig.limits = {
        maxInputBytes = SOME 512,
        maxElementDepth = SOME 32,
        maxEntityDepth = SOME 16,
        maxEntityExpansions = SOME 500,
        maxExpandedBytes = SOME 4096,
        maxAttributes = SOME 32,
        maxTokenBytes = SOME 2048,
        maxDtdStates = SOME 128,
        maxSubdocDepth = SOME 4,
        maxConcurInstances = SOME 2,
        maxCatalogDepth = SOME 8
      }
      val capCfg = SgmlConfig.withLimits capLim SgmlConfig.webSgml
      val oversized = "<d>" ^ BombHarness.repeatStr ("a", 1024) ^ "</d>"
    in
      BombHarness.runSuite {
        suite = "sgml-bomb-bound",
        checks = [
          ("1_ge_bomb", fn () => raisesSgml "1_ge_bomb" [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg geBomb)),
          ("2_pe_bomb", fn () => raisesSgml "2_pe_bomb" [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg peBomb)),
          ("3_entity_cycles", fn () =>
            raisesSgml "3_entity_cycles_ge" [SgmlPos.Entity] (fn () => Sgml.parseWith tightCfg cycGe)
            andalso raisesSgml "3_entity_cycles_pe" [SgmlPos.Entity] (fn () => Sgml.parseWith tightCfg cycPe)),
          ("4_shortref_loop", fn () => raisesSgml "4_shortref_loop" [SgmlPos.Entity, SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg srLoop)),
          ("5_default_loop", fn () => raisesSgml "5_default_loop" [SgmlPos.Entity, SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg defLoop)),
          ("6_and_model_bomb", fn () => raisesSgml "6_and_model_bomb" [SgmlPos.Limit] (fn () => SgmlDtd.parseDtd tightCfg andBomb)),
          ("7_elem_depth", fn () => raisesSgml "7_elem_depth" [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg deepDoc)),
          ("8_omittag_cycle", fn () => raisesSgml "8_omittag_cycle" [SgmlPos.Validity, SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg omitCyc)),
          ("9_subdoc_depth", fn () => raisesSgml "9_subdoc_depth" [SgmlPos.Limit] (fn () => Sgml.parseWith subCfg subSelf)),
          ("10_concur_flood", fn () => raisesSgml "10_concur_flood" [SgmlPos.Limit, SgmlPos.Concur] (fn () => Sgml.parseWith concurCfg concurFlood)),
          ("11_giant_tokens", fn () =>
            raisesSgml "11_giant_com" [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg giantCom)
            andalso raisesSgml "11_giant_pi" [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg giantPi)),
          ("12_attr_flood", fn () => raisesSgml "12_attr_flood" [SgmlPos.Limit, SgmlPos.Validity] (fn () => Sgml.parseWith (SgmlConfig.withLimits tightLim SgmlConfig.webSgml) attrFlood)),
          ("13_catalog_cycle", testCatalogCycle),
          ("14_xxe_deny", fn () =>
            raisesSgml "14_xxe_dtd" [SgmlPos.Entity] (fn () => Sgml.parse xxeDtd)
            andalso raisesSgml "14_xxe_ent" [SgmlPos.Entity] (fn () => Sgml.parse xxeEnt)),
          ("15_bad_encoding", fn () =>
            raisesSgml "15_bad_utf8" [SgmlPos.Encoding] (fn () => Sgml.parseBytes SgmlConfig.webSgml badUtf8)
            andalso raisesSgml "15_bad_u16" [SgmlPos.Encoding] (fn () => Sgml.parseBytes SgmlConfig.webSgml badU16)),
          ("16_non_sgml_ctrl", fn () => raisesSgml "16_non_sgml_ctrl" [SgmlPos.Lexical] (fn () => Sgml.parse badCtrl)),
          ("17_input_bytes", fn () => raisesSgml "17_input_bytes" [SgmlPos.Limit] (fn () => Sgml.parseWith capCfg oversized))
        ]
      }
    end
end

val () = SgmlBombBound.main ()
