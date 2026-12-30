(* libraries: test/unit *)
(* Entities: unit tests for W3C xml-entity-names (3e) lookup, multi-scalar
   entities, combining-mark XML DTD spacing and offline catalog resolution. *)
structure EntitiesSuite =
struct
  val check = Expect.that

  fun basicLookup () =
    (check ("edition", Entities.version = "3e-20230307");
     check ("htmlmathml count", Vector.length Entities.entries = 2125);
     check ("w3call exact count", Vector.length (Entities.setEntries Entities.W3cAll) = 2237);
     check ("xml five",
            Entities.lookup "amp" = SOME "&"
            andalso Entities.lookup "lt" = SOME "<"
            andalso Entities.lookup "gt" = SOME ">"
            andalso Entities.lookup "quot" = SOME "\""
            andalso Entities.lookup "apos" = SOME "'");
     check ("latin and greek",
            Entities.lookup "nbsp" = SOME "\194\160"
            andalso Entities.lookup "copy" = SOME "\194\169"
            andalso Entities.lookup "alpha" = SOME "\206\177"
            andalso Entities.lookup "mdash" = SOME "\226\128\148");
     check ("two-scalar entities",
            Entities.lookup "fjlig" = SOME "fj"
            andalso Entities.lookup "bne" = SOME "=\226\131\165"
            andalso Entities.lookup "ThickSpace" = SOME "\226\129\159\226\128\138");
     check ("combining marks bare vs xml dtd",
            Entities.lookup "DotDot" = SOME "\226\131\156"
            andalso Entities.lookupIn (Entities.HtmlMathMl, "DotDot") = SOME " \226\131\156"
            andalso Entities.lookup "DownBreve" = SOME "\204\145"
            andalso Entities.lookupIn (Entities.HtmlMathMl, "DownBreve") = SOME " \204\145"
            andalso Entities.lookup "TripleDot" = SOME "\226\131\155"
            andalso Entities.lookupIn (Entities.W3cAll, "TripleDot") = SOME " \226\131\155"
            andalso Entities.lookup "tdot" = SOME "\226\131\155"
            andalso Entities.lookupIn (Entities.W3cAll, "tdot") = SOME " \226\131\155");
     check ("unknown", Entities.lookup "doesNotExist" = NONE))

  fun allSetsConsistent () =
    let
      val allSets =
        [Entities.HtmlMathMl, Entities.W3cAll,
         Entities.Xhtml1Lat1, Entities.Xhtml1Symbol, Entities.Xhtml1Special,
         Entities.IsoLat1, Entities.IsoLat2, Entities.IsoNum, Entities.IsoPub,
         Entities.IsoTech, Entities.IsoDia, Entities.IsoBox,
         Entities.IsoGrk1, Entities.IsoGrk2, Entities.IsoGrk3, Entities.IsoGrk4,
         Entities.IsoCyr1, Entities.IsoCyr2,
         Entities.IsoAmsA, Entities.IsoAmsB, Entities.IsoAmsC,
         Entities.IsoAmsN, Entities.IsoAmsO, Entities.IsoAmsR,
         Entities.MmlExtra, Entities.MmlAlias]
      fun checkVec (tag, v, lookupFn) =
        let
          val n = Vector.length v
          fun go i =
            if i >= n then true
            else
              let
                val (k, expected) = Vector.sub (v, i)
                val sortedOk =
                  if i = 0 then true
                  else
                    let val (prev, _) = Vector.sub (v, i - 1)
                    in String.compare (prev, k) = LESS end
              in
                sortedOk andalso lookupFn k = SOME expected andalso go (i + 1)
              end
        in
          check (tag ^ " non-empty and consistent", n > 0 andalso go 0)
        end
    in
      checkVec ("entries", Entities.entries, Entities.lookup);
      List.app
        (fn s =>
          let
            val v1 = Entities.setEntries s
            val v2 = Entities.setEntries s
          in
            checkVec ("set", v1, fn k => Entities.lookupIn (s, k));
            check ("setEntries cache stable", v1 = v2)
          end)
        allSets
    end

  fun setsAndCatalog () =
    (check ("xhtml1-lat1",
            Vector.length (Entities.setEntries Entities.Xhtml1Lat1) = 96
            andalso Entities.lookupIn (Entities.Xhtml1Lat1, "eacute") = SOME "\195\169"
            andalso Entities.lookupIn (Entities.Xhtml1Lat1, "alpha") = NONE);
     check ("xhtml1-symbol",
            Vector.length (Entities.setEntries Entities.Xhtml1Symbol) = 124
            andalso Entities.lookupIn (Entities.Xhtml1Symbol, "alpha") = SOME "\206\177"
            andalso Entities.lookupIn (Entities.Xhtml1Symbol, "nbsp") = NONE);
     check ("xhtml1-special",
            Vector.length (Entities.setEntries Entities.Xhtml1Special) = 31
            andalso Entities.lookupIn (Entities.Xhtml1Special, "mdash") = SOME "\226\128\148");
     check ("catalog public id",
            Entities.resolveCatalog {publicId = SOME "-//W3C//ENTITIES HTML MathML Set//EN//XML", systemId = ""}
            = SOME Entities.HtmlMathMl
            andalso Entities.resolveCatalog {publicId = SOME "-//W3C//ENTITIES   Latin 1 for XHTML//EN", systemId = ""}
            = SOME Entities.Xhtml1Lat1
            andalso Entities.resolveCatalog {publicId = SOME "-//W3C//ENTITIES Special for XHTML//EN//XML", systemId = ""}
            = SOME Entities.Xhtml1Special);
     check ("catalog iso 8879 and 9573-13 public ids",
            Entities.resolveCatalog {publicId = SOME "ISO 8879:1986//ENTITIES Added Latin 1//EN", systemId = ""}
            = SOME Entities.IsoLat1
            andalso Entities.resolveCatalog {publicId = SOME "ISO 8879:1986//ENTITIES Added Latin 1//EN//XML", systemId = ""}
            = SOME Entities.IsoLat1
            andalso Entities.resolveCatalog {publicId = SOME "ISO 8879-1986//ENTITIES Publishing//EN", systemId = ""}
            = SOME Entities.IsoPub
            andalso Entities.resolveCatalog {publicId = SOME "ISO 8879:1986//ENTITIES Greek Letters//EN", systemId = ""}
            = SOME Entities.IsoGrk1
            andalso Entities.resolveCatalog {publicId = SOME "ISO 8879:1986//ENTITIES Russian Cyrillic//EN", systemId = ""}
            = SOME Entities.IsoCyr1
            andalso Entities.resolveCatalog {publicId = SOME "ISO 8879:1986//ENTITIES Added Math Symbols: Relations//EN//XML", systemId = ""}
            = SOME Entities.IsoAmsR
            andalso Entities.resolveCatalog {publicId = SOME "ISO 9573-13:1991//ENTITIES General Technical//EN//XML", systemId = ""}
            = SOME Entities.IsoTech
            andalso Entities.resolveCatalog {publicId = SOME "ISO 9573-13:1991//ENTITIES Added Math Symbols: Binary Operators//EN", systemId = ""}
            = SOME Entities.IsoAmsB
            andalso Entities.resolveCatalog {publicId = SOME "-//Example//ENTITIES Added Latin 1//EN", systemId = ""}
            = NONE);
     check ("catalog system id and fallback",
            Entities.resolveCatalog {publicId = NONE, systemId = "http://www.w3.org/2003/entities/2007/w3centities-f.ent"}
            = SOME Entities.W3cAll
            andalso Entities.resolveCatalog {publicId = NONE, systemId = "http://www.w3.org/TR/xhtml1/DTD/xhtml-lat1.ent"}
            = SOME Entities.Xhtml1Lat1
            andalso Entities.resolveCatalog {publicId = SOME "-//Unknown//ENTITIES Custom//EN", systemId = "https://www.w3.org/2003/entities/2007/isolat2.ent"}
            = SOME Entities.IsoLat2
            andalso Entities.resolveCatalog {publicId = NONE, systemId = "http://example.org/custom.ent"} = NONE))

  val tests =
    Test.describe "entities/suite"
      [Test.it "basic-lookup" basicLookup,
       Test.it "all-sets-consistent" allSetsConsistent,
       Test.it "sets-and-catalog" setsAndCatalog]
end

structure EntitiesSuiteMain = Main (struct val name = "entities/suite" val tests = EntitiesSuite.tests end)
val () = EntitiesSuiteMain.main ()
