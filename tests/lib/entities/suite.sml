(* libraries: test/unit *)
(* Entities: unit tests for W3C xml-entity-names (3e) lookup, multi-scalar
   entities, combining-mark XML DTD spacing and offline catalog resolution. *)
structure EntitiesSuite =
struct
  val check = Expect.that

  fun basicLookup () =
    (check ("edition", Entities.version = "3e-20230307");
     check ("htmlmathml count", Vector.length Entities.entries = 2125);
     check ("w3call superset", Vector.length (Entities.setEntries Entities.W3cAll) >= 2230);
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
            andalso Entities.lookup "tdot" = SOME "\226\131\155"
            andalso Entities.lookupIn (Entities.W3cAll, "tdot") = SOME " \226\131\155");
     check ("unknown", Entities.lookup "doesNotExist" = NONE))

  fun setsAndCatalog () =
    (check ("xhtml1-lat1",
            Entities.lookupIn (Entities.Xhtml1Lat1, "eacute") = SOME "\195\169"
            andalso Entities.lookupIn (Entities.Xhtml1Lat1, "alpha") = NONE);
     check ("xhtml1-symbol",
            Entities.lookupIn (Entities.Xhtml1Symbol, "alpha") = SOME "\206\177"
            andalso Entities.lookupIn (Entities.Xhtml1Symbol, "nbsp") = NONE);
     check ("xhtml1-special",
            Entities.lookupIn (Entities.Xhtml1Special, "mdash") = SOME "\226\128\148");
     check ("catalog public id",
            Entities.resolveCatalog {publicId = SOME "-//W3C//ENTITIES HTML MathML Set//EN//XML", systemId = ""}
            = SOME Entities.HtmlMathMl
            andalso Entities.resolveCatalog {publicId = SOME "-//W3C//ENTITIES   Latin 1 for XHTML//EN", systemId = ""}
            = SOME Entities.Xhtml1Lat1);
     check ("catalog system id",
            Entities.resolveCatalog {publicId = NONE, systemId = "http://www.w3.org/2003/entities/2007/w3centities-f.ent"}
            = SOME Entities.W3cAll
            andalso Entities.resolveCatalog {publicId = NONE, systemId = "http://www.w3.org/TR/xhtml1/DTD/xhtml-lat1.ent"}
            = SOME Entities.Xhtml1Lat1
            andalso Entities.resolveCatalog {publicId = NONE, systemId = "http://example.org/custom.ent"} = NONE))

  val tests =
    Test.describe "entities/suite"
      [Test.it "basic-lookup" basicLookup,
       Test.it "sets-and-catalog" setsAndCatalog]
end

structure EntitiesSuiteMain = Main (struct val name = "entities/suite" val tests = EntitiesSuite.tests end)
val () = EntitiesSuiteMain.main ()
