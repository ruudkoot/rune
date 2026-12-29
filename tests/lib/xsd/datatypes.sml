(* libraries: test/unit *)
(* Unit tests for XsdDatatypes standalone W3C XSD Part 2 datatype validation,
   OASIS RELAX NG XSD parameter rules, built-in list types, context-sensitive
   QName/NOTATION/ENTITY, and exact value-space equality (relaxng.md, M1). *)
structure XsdDatatypesTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun isOk (Xsd.Ok _) = true
    | isOk (Xsd.Err _) = false

  val empty = XsdDatatypes.emptyContext

  fun testKnownAndKinds () =
    (check "datatypesUri" (XsdDatatypes.datatypesUri = "http://www.w3.org/2001/XMLSchema-datatypes");
     check "atomic known" (XsdDatatypes.isKnownType "integer" andalso XsdDatatypes.isKnownType "dateTime"
                           andalso XsdDatatypes.isKnownType "QName" andalso XsdDatatypes.isKnownType "NOTATION");
     check "list known" (XsdDatatypes.isKnownType "NMTOKENS" andalso XsdDatatypes.isKnownType "IDREFS"
                         andalso XsdDatatypes.isKnownType "ENTITIES");
     check "abstract excluded" (not (XsdDatatypes.isKnownType "anySimpleType")
                                andalso not (XsdDatatypes.isKnownType "anyAtomicType")
                                andalso not (XsdDatatypes.isKnownType "untypedAtomic"));
     check "idKindOf" (XsdDatatypes.idKindOf "ID" = XsdDatatypes.IdType
                       andalso XsdDatatypes.idKindOf "IDREF" = XsdDatatypes.IdRefType
                       andalso XsdDatatypes.idKindOf "IDREFS" = XsdDatatypes.IdRefsType
                       andalso XsdDatatypes.idKindOf "NMTOKEN" = XsdDatatypes.IdNone);
     check "contextDependent" (XsdDatatypes.isContextDependent "QName"
                               andalso XsdDatatypes.isContextDependent "NOTATION"
                               andalso XsdDatatypes.isContextDependent "ENTITY"
                               andalso XsdDatatypes.isContextDependent "ENTITIES"
                               andalso not (XsdDatatypes.isContextDependent "string")))

  fun testParamRules () =
    (check "whiteSpace rejected"
       (not (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "string",
                                             params = [("whiteSpace", "collapse")]})));
     check "enumeration rejected"
       (not (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "string",
                                             params = [("enumeration", "a")]})));
     check "minInclusive on string rejected"
       (not (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "string",
                                             params = [("minInclusive", "a")]})));
     check "totalDigits on float rejected"
       (not (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "float",
                                             params = [("totalDigits", "3")]})));
     check "fractionDigits on integer ok"
       (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "integer",
                                        params = [("fractionDigits", "0")]}));
     check "pattern ANDed"
       (let
          val cfg = {xsd1_0 = true, typeName = "string",
                     params = [("pattern", "[a-z]+"), ("pattern", "...+")],
                     context = empty}
        in
          isOk (XsdDatatypes.validate cfg "abc")
          andalso not (isOk (XsdDatatypes.validate cfg "ab"))
          andalso not (isOk (XsdDatatypes.validate cfg "123"))
        end);
     check "dup minLength ok"
       (let
          val cfg = {xsd1_0 = true, typeName = "string",
                     params = [("minLength", "1"), ("minLength", "3")],
                     context = empty}
        in
          isOk (XsdDatatypes.validate cfg "abc")
          andalso not (isOk (XsdDatatypes.validate cfg "ab"))
        end))

  fun testBuiltinLists () =
    let
      val entCtx = {namespaces = [], unparsedEntities = ["logo", "pic"], notations = []}
    in
      check "NMTOKENS non-empty"
        (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "NMTOKENS", params = [], context = empty} "")));
      check "NMTOKENS valid + length"
        (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "NMTOKENS",
                                      params = [("minLength", "2"), ("maxLength", "3")],
                                      context = empty} "  a-1  b_2  "));
      check "NMTOKENS too long"
        (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "NMTOKENS",
                                           params = [("maxLength", "2")],
                                           context = empty} "a b c")));
      check "ENTITIES valid"
        (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "ENTITIES",
                                      params = [], context = entCtx} "logo pic"));
      check "ENTITIES undeclared fails"
        (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "ENTITIES",
                                           params = [], context = entCtx} "logo missing")))
    end

  fun testContextAndEquality () =
    let
      val ctx1 = {namespaces = [(SOME "p", "urn:ns")], unparsedEntities = ["e1"], notations = []}
      val ctx2 = {namespaces = [(SOME "q", "urn:ns")], unparsedEntities = ["e1"], notations = []}
      val ctxOther = {namespaces = [(SOME "q", "urn:other")], unparsedEntities = [], notations = []}
    in
      check "ENTITY declared"
        (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "ENTITY", params = [], context = ctx1} "e1"));
      check "ENTITY undeclared"
        (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "ENTITY", params = [], context = empty} "e1")));
      check "NOTATION bound prefix"
        (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "NOTATION", params = [], context = ctx1} "p:gif"));
      check "NOTATION unbound prefix"
        (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "NOTATION", params = [], context = empty} "p:gif")));
      check "QName valueEqual across prefixes"
        (XsdDatatypes.valueEqual {xsd1_0 = true, typeName = "QName",
                                  context1 = ctx1, value1 = "p:item",
                                  context2 = ctx2, value2 = "q:item"});
      check "QName valueEqual different ns"
        (not (XsdDatatypes.valueEqual {xsd1_0 = true, typeName = "QName",
                                       context1 = ctx1, value1 = "p:item",
                                       context2 = ctxOther, value2 = "q:item"}));
      check "decimal valueEqual"
        (XsdDatatypes.valueEqual {xsd1_0 = true, typeName = "decimal",
                                  context1 = empty, value1 = "1.0",
                                  context2 = empty, value2 = "01.00"});
      check "float NaN valueEqual"
        (XsdDatatypes.valueEqual {xsd1_0 = true, typeName = "float",
                                  context1 = empty, value1 = "NaN",
                                  context2 = empty, value2 = "NaN"});
      check "NMTOKENS valueEqual"
        (XsdDatatypes.valueEqual {xsd1_0 = true, typeName = "NMTOKENS",
                                  context1 = empty, value1 = " a   b ",
                                  context2 = empty, value2 = "a b"});
      check "XSD 1.0 rejects year 0000"
        (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "date", params = [], context = empty} "0000-01-01")));
      check "XSD 1.1 accepts year 0000"
        (isOk (XsdDatatypes.validate {xsd1_0 = false, typeName = "date", params = [], context = empty} "0000-01-01"))
    end

  fun testAuditHardeningDatatypes () =
    (check "fractionDigits > 0 on integer rejected by checkParams"
       (not (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "integer",
                                             params = [("fractionDigits", "2")]})));
     check "fractionDigits > 0 on int rejected by validate"
       (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "int",
                                          params = [("fractionDigits", "1")],
                                          context = empty} "42")));
     check "huge maxLength does not raise Overflow"
       (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "string",
                                        params = [("maxLength", "99999999999999999999999999")]}) andalso
        isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "string",
                                     params = [("maxLength", "99999999999999999999999999")],
                                     context = empty} "abc"));
     check "huge minLength fails cleanly without Overflow"
       (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "string",
                                          params = [("minLength", "99999999999999999999999999")],
                                          context = empty} "abc")));
     check "NaN bound rejected by checkParams"
       (not (isOk (XsdDatatypes.checkParams {xsd1_0 = true, typeName = "double",
                                             params = [("minInclusive", "NaN")]})));
     check "inapplicable length on integer rejected by validate"
       (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "integer",
                                          params = [("length", "2")],
                                          context = empty} "42")));
     check "inapplicable minInclusive on string rejected by validate"
       (not (isOk (XsdDatatypes.validate {xsd1_0 = true, typeName = "string",
                                          params = [("minInclusive", "a")],
                                          context = empty} "b"))))

  val tests =
    Test.describe "xsd/datatypes"
      [Test.it "known types and id kinds" testKnownAndKinds,
       Test.it "OASIS param rules" testParamRules,
       Test.it "built-in list types" testBuiltinLists,
       Test.it "context and value-space equality" testContextAndEquality,
       Test.it "audit hardening datatypes" testAuditHardeningDatatypes]
end

structure XsdDatatypesTestsMain = Main (struct val name = "xsd/datatypes" val tests = XsdDatatypesTests.tests end)
val () = XsdDatatypesTestsMain.main ()
