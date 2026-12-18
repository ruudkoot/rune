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
  fun raisesSgml (cats : SgmlPos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle SgmlPos.SgmlError e => List.exists (fn c => #category e = c) cats

  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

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

      (* 1. Billion Laughs general entity bomb *)
      val geBomb =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)>\n" ^
        "<!ENTITY e0 \"AAAAAAAAAAAAAAAA\">\n" ^
        String.concat (List.tabulate (20, fn i =>
          "<!ENTITY e" ^ Int.toString (i + 1) ^ " \"&e" ^ Int.toString i ^ ";&e" ^ Int.toString i ^ ";\">\n")) ^
        "]><d>&e20;</d>"
      val b1 = raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg geBomb)

      (* 2. Parameter entity bomb inside DTD *)
      val peBomb =
        "<!DOCTYPE d [\n" ^
        "<!ENTITY % p0 \"AAAAAAAAAAAAAAAA\">\n" ^
        String.concat (List.tabulate (18, fn i =>
          "<!ENTITY % p" ^ Int.toString (i + 1) ^ " \"%p" ^ Int.toString i ^ ";%p" ^ Int.toString i ^ ";\">\n")) ^
        "<!ENTITY x \"%p18;\">\n<!ELEMENT d - - (#PCDATA)>]><d>&x;</d>"
      val b2 = raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg peBomb)

      (* 3. Direct & mutual entity recursion cycles *)
      val cycGe = "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY a \"&b;\"><!ENTITY b \"&a;\">]><d>&a;</d>"
      val cycPe = "<!DOCTYPE d [<!ENTITY % a \"%b;\"><!ENTITY % b \"%a;\">%a;<!ELEMENT d - - (#PCDATA)>]><d/>"
      val b3 = raisesSgml [SgmlPos.Entity] (fn () => Sgml.parseWith tightCfg cycGe)
               andalso raisesSgml [SgmlPos.Entity] (fn () => Sgml.parseWith tightCfg cycPe)

      (* 4. SHORTREF-triggered entity expansion loop *)
      val srLoop =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY star \"*\"><!SHORTREF m '*' star><!USEMAP m d>]><d>*</d>"
      val b4 = raisesSgml [SgmlPos.Entity, SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg srLoop)

      (* 5. #DEFAULT entity self-recursion bomb *)
      val defLoop =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY #DEFAULT \"&missing;\">]><d>&start;</d>"
      val b5 = raisesSgml [SgmlPos.Entity, SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg defLoop)

      (* 6. Exponential AND-connector content model bomb (a1 & a2 & ... & a30) *)
      val andBomb =
        "<!ELEMENT big - - (" ^
        String.concatWith " & " (List.tabulate (30, fn i => "a" ^ Int.toString i)) ^ ")>"
      val b6 = raisesSgml [SgmlPos.Limit] (fn () => SgmlDtd.parseDtd tightCfg andBomb)

      (* 7. Deeply nested element bomb *)
      val deepDoc =
        "<!DOCTYPE a [<!ELEMENT a - - (a?)>]>" ^
        repeatStr ("<a>", 50) ^ repeatStr ("</a>", 50)
      val b7 = raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg deepDoc)

      (* 8. Cyclic/cascading OMITTAG DTD guard *)
      val omitCyc =
        "<!DOCTYPE a [<!ELEMENT a O O (b)><!ELEMENT b O O (a)>]>unexpected-text"
      val b8 = raisesSgml [SgmlPos.Validity, SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg omitCyc)

      (* 9. Recursive SUBDOC chain exceeding maxSubdocDepth *)
      val subSelf = "<!DOCTYPE s [<!ELEMENT s - - (#PCDATA)><!ENTITY self SYSTEM \"loop.sgm\" SUBDOC>]><s >&self;</s>"
      val subCfg = SgmlConfig.withResolver (SgmlConfig.InMemory {
        byPublic = [], bySystem = [("loop.sgm", subSelf)], byEntity = []
      }) tightCfg
      val b9 = raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith subCfg subSelf)

      (* 10. CONCUR instance flood exceeding maxConcurInstances *)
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
      val b10 = raisesSgml [SgmlPos.Limit, SgmlPos.Concur] (fn () => Sgml.parseWith concurCfg concurFlood)

      (* 11. Giant comment / PI / literal token bombs *)
      val giantCom = "<!DOCTYPE d [<!ELEMENT d - - EMPTY>]><!--" ^ repeatStr ("x", 4000) ^ "--><d>"
      val giantPi = "<!DOCTYPE d [<!ELEMENT d - - EMPTY>]><?" ^ repeatStr ("p", 4000) ^ "><d>"
      val b11 = raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg giantCom)
                andalso raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg giantPi)

      (* 12. Excessive attribute count flood *)
      val attrFlood =
        "<!DOCTYPE d [<!ELEMENT d - - EMPTY>]><d " ^
        String.concat (List.tabulate (50, fn i => "a" ^ Int.toString i ^ "=\"1\" ")) ^ ">"
      val b12 = raisesSgml [SgmlPos.Limit, SgmlPos.Validity] (fn () => Sgml.parseWith (SgmlConfig.withLimits tightLim SgmlConfig.webSgml) attrFlood)

      (* 13. Cyclic OASIS TR 9401 CATALOG chain *)
      val catA = OS.FileSys.tmpName ()
      val catB = OS.FileSys.tmpName ()
      fun writeF (p, s) = let val o1 = TextIO.openOut p in TextIO.output (o1, s); TextIO.closeOut o1 end
      val () = writeF (catA, "CATALOG \"" ^ catB ^ "\"\n")
      val () = writeF (catB, "CATALOG \"" ^ catA ^ "\"\n")
      val b13 = raisesSgml [SgmlPos.Catalog] (fn () => SgmlCatalog.parseFile catA)
      val () = OS.FileSys.remove catA handle _ => ()
      val () = OS.FileSys.remove catB handle _ => ()

      (* 14. XXE external DTD & entity blocked under default Deny *)
      val xxeDtd = "<!DOCTYPE d SYSTEM \"/etc/passwd\"><d/>"
      val xxeEnt = "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY x SYSTEM \"/etc/passwd\">]><d>&x;</d>"
      val b14 = raisesSgml [SgmlPos.Entity] (fn () => Sgml.parse xxeDtd)
                andalso raisesSgml [SgmlPos.Entity] (fn () => Sgml.parse xxeEnt)

      (* 15. Malformed UTF-8 & lone UTF-16 surrogate bytes *)
      val badUtf8 = Word8Vector.fromList [0wx3C, 0wx61, 0wx3E, 0wxFF, 0wxFE, 0wx3C, 0wx2F, 0wx61, 0wx3E]
      val badU16 = Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wxD8, 0wx41, 0wx00]
      val b15 = raisesSgml [SgmlPos.Encoding] (fn () => Sgml.parseBytes SgmlConfig.webSgml badUtf8)
                andalso raisesSgml [SgmlPos.Encoding] (fn () => Sgml.parseBytes SgmlConfig.webSgml badU16)

      (* 16. Forbidden UNUSED non-SGML control character (NUL / U+0007) *)
      val badCtrl = "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)>]><d>bad\007char</d>"
      val b16 = raisesSgml [SgmlPos.Lexical] (fn () => Sgml.parse badCtrl)

      (* 17. Oversized input exceeding maxInputBytes *)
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
      val oversized = "<d>" ^ repeatStr ("a", 1024) ^ "</d>"
      val b17 = raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith capCfg oversized)

      val results = [
        ("1_ge_bomb", b1), ("2_pe_bomb", b2), ("3_entity_cycles", b3),
        ("4_shortref_loop", b4), ("5_default_loop", b5), ("6_and_model_bomb", b6),
        ("7_elem_depth", b7), ("8_omittag_cycle", b8), ("9_subdoc_depth", b9),
        ("10_concur_flood", b10), ("11_giant_tokens", b11), ("12_attr_flood", b12),
        ("13_catalog_cycle", b13), ("14_xxe_deny", b14), ("15_bad_encoding", b15),
        ("16_non_sgml_ctrl", b16), ("17_input_bytes", b17)
      ]
      val fails = List.filter (fn (_, ok) => not ok) results
      val passedCount = length results - length fails
    in
      if null fails then
        print ("PASS sgml-bomb-bound: " ^ Int.toString passedCount ^ "/" ^
               Int.toString (length results) ^ " bomb classes rejected inside 16 MiB heap\n")
      else
        (print ("FAIL sgml-bomb-bound: failed " ^
                String.concatWith ", " (List.map #1 fails) ^ "\n");
         OS.Process.exit OS.Process.failure)
    end
end

val () = SgmlBombBound.main ()
