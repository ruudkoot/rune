(* libraries: test/unit unicode json *)
(* Dialects (strict RFC 8259, JSONC, JSON5), duplicate-key policies, NDJSON,
   RFC 7464 JSON Text Sequences, BOM handling, and JsonPos caret diagnostics. *)
structure JsonDialectsTest =
struct
  val check = Expect.that

  fun raisesCat (cat : JsonPos.error_category, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle JsonPos.JsonError e => #category e = cat
         | _ => false

  fun testStrictRejections () =
    (check ("strict rejects // comment",
            raisesCat (JsonPos.DialectError, fn () => Json.parse "// hi\n1"));
     check ("strict rejects /* */ comment",
            raisesCat (JsonPos.DialectError, fn () => Json.parse "/* hi */ 1"));
     check ("strict rejects array trailing comma",
            raisesCat (JsonPos.Syntax, fn () => Json.parse "[1, 2,]"));
     check ("strict rejects object trailing comma",
            raisesCat (JsonPos.Syntax, fn () => Json.parse "{\"a\": 1,}"));
     check ("strict rejects single quote",
            raisesCat (JsonPos.DialectError, fn () => Json.parse "'hello'"));
     check ("strict rejects UTF-8 BOM",
            raisesCat (JsonPos.Utf8, fn () => Json.parse "\239\187\191{}"));
     check ("strict rejects leading plus",
            raisesCat (JsonPos.Lexical, fn () => Json.parse "+1"));
     check ("strict rejects leading dot",
            raisesCat (JsonPos.Lexical, fn () => Json.parse ".5"));
     check ("strict rejects hex integer",
            raisesCat (JsonPos.Lexical, fn () => Json.parse "0x10"));
     check ("strict rejects NaN",
            raisesCat (JsonPos.Lexical, fn () => Json.parse "NaN"));
     check ("strict rejects Infinity",
            raisesCat (JsonPos.Lexical, fn () => Json.parse "Infinity"));
     check ("strict rejects lone high surrogate",
            raisesCat (JsonPos.Utf8, fn () => Json.parse "\"\\uD800\""));
     check ("strict rejects lone low surrogate",
            raisesCat (JsonPos.Utf8, fn () => Json.parse "\"\\uDC00\"")))

  fun testJsonc () =
    let
      val src =
        "\239\187\191// top comment\n"
        ^ "{\n"
        ^ "  /* block\n"
        ^ "     comment */\n"
        ^ "  \"target\": \"ES2022\", // inline\n"
        ^ "  \"libs\": [\"DOM\", \"ES2022\",],\n"
        ^ "}\n// eof comment"
      val v = Json.parseWith JsonConfig.jsonc src
      val cfgComments = JsonConfig.withReportComments true JsonConfig.jsonc
      val evs = JsonStream.toList (JsonStream.fromString cfgComments src)
      val commentCount =
        List.length (List.filter (fn (JsonStream.Comment _, _) => true | _ => false) evs)
    in
      check ("jsonc parses comments, BOM & trailing commas",
             Json.getField ("target", v) = SOME (Json.String "ES2022")
             andalso Json.getField ("libs", v) = SOME (Json.Array [Json.String "DOM", Json.String "ES2022"]));
      check ("jsonc reports 4 comment events when enabled", commentCount = 4);
      check ("jsonc still rejects single quotes",
             raisesCat (JsonPos.DialectError, fn () => Json.parseWith JsonConfig.jsonc "'hi'"));
      check ("jsonc rejects double trailing comma",
             raisesCat (JsonPos.Syntax, fn () => Json.parseWith JsonConfig.jsonc "[1,,]"));
      check ("jsonc rejects unterminated block comment",
             raisesCat (JsonPos.Lexical, fn () => Json.parseWith JsonConfig.jsonc "/* oops"))
    end

  fun testJson5 () =
    let
      val src =
        "{\n"
        ^ "  unquoted: 'and you can quote me on that',\n"
        ^ "  singleQuotes: 'I can use \"double quotes\" here',\n"
        ^ "  lineBreaks: \"Look, Mom! \\\nNo \\\\n's!\",\n"
        ^ "  hexadecimal: 0xdecaf,\n"
        ^ "  negHex: -0x10,\n"
        ^ "  leadingDecimalPoint: .8675309,\n"
        ^ "  trailingDecimalPoint: 8675309.,\n"
        ^ "  positiveSign: +1,\n"
        ^ "  inf: Infinity,\n"
        ^ "  negInf: -Infinity,\n"
        ^ "  notANum: NaN,\n"
        ^ "  hexEsc: '\\x41\\v\\0',\n"
        ^ "  true: 'keyword key',\n"
        ^ "  $id_1: 42,\n"
        ^ "}\n"
      val v = Json.parseWith JsonConfig.json5 src
    in
      check ("json5 unquoted key & single quote",
             Json.getField ("unquoted", v) = SOME (Json.String "and you can quote me on that"));
      check ("json5 line continuation",
             Json.getField ("lineBreaks", v) = SOME (Json.String "Look, Mom! No \\n's!"));
      check ("json5 hex & decimal equalNumber",
             case Json.getField ("hexadecimal", v) of
               SOME (Json.Number s) => Json.equalNumber (s, "912559")
             | _ => false);
      check ("json5 negative hex equalNumber",
             case Json.getField ("negHex", v) of
               SOME (Json.Number s) => Json.equalNumber (s, "-16")
             | _ => false);
      check ("json5 leading & trailing decimal points",
             case (Json.getField ("leadingDecimalPoint", v), Json.getField ("trailingDecimalPoint", v)) of
               (SOME (Json.Number a), SOME (Json.Number b)) =>
                 Json.equalNumber (a, "0.8675309") andalso Json.equalNumber (b, "8675309")
             | _ => false);
      check ("json5 positive sign +1 = 1",
             case Json.getField ("positiveSign", v) of
               SOME (Json.Number s) => Json.equalNumber (s, "1")
             | _ => false);
      check ("json5 Infinity & NaN",
             Json.getField ("inf", v) = SOME (Json.Number "Infinity")
             andalso Json.getField ("negInf", v) = SOME (Json.Number "-Infinity")
             andalso Json.getField ("notANum", v) = SOME (Json.Number "NaN"));
      check ("json5 \\x41 \\v \\0 escapes",
             Json.getField ("hexEsc", v) = SOME (Json.String "A\011\000"));
      check ("json5 keyword & $ identifier keys",
             Json.getField ("true", v) = SOME (Json.String "keyword key")
             andalso Json.getField ("$id_1", v) = SOME (Json.Number "42"));
      check ("json5 rejects octal escape \\01",
             raisesCat (JsonPos.Lexical, fn () => Json.parseWith JsonConfig.json5 "'\\01'"));
      check ("json5 rejects lone dot",
             raisesCat (JsonPos.Lexical, fn () => Json.parseWith JsonConfig.json5 "."))
    end

  fun testDuplicateKeyPolicies () =
    let
      val src = "{\"a\": 1, \"b\": 2, \"a\": 3}"
      val vAll = Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.PreserveAll JsonConfig.rfc8259) src
      val vFirst = Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.KeepFirst JsonConfig.rfc8259) src
      val vLast = Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.KeepLast JsonConfig.rfc8259) src
    in
      check ("PreserveAll keeps both",
             vAll = Json.Object [("a", Json.Number "1"), ("b", Json.Number "2"), ("a", Json.Number "3")]);
      check ("KeepFirst keeps first",
             vFirst = Json.Object [("a", Json.Number "1"), ("b", Json.Number "2")]);
      check ("KeepLast keeps last",
             vLast = Json.Object [("b", Json.Number "2"), ("a", Json.Number "3")]);
      check ("RejectDuplicate raises DuplicateKey",
             raisesCat (JsonPos.DuplicateKey, fn () =>
               Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate JsonConfig.rfc8259) src))
    end

  fun testNdjsonAndRfc7464 () =
    let
      val vs = [Json.Object [("id", Json.int 1)], Json.Array [Json.Bool true, Json.Null], Json.String "ok"]
      val nd = Json.encodeLines vs
      val parsedNd = Json.parseLines JsonConfig.rfc8259 ("\n" ^ nd ^ "\n")
      val seq = Json.encodeSeq vs
      val parsedSeq = Json.parseSeq JsonConfig.rfc8259 seq
    in
      check ("NDJSON round-trip", ListPair.allEq Json.equal (vs, parsedNd));
      check ("empty NDJSON -> []", Json.parseLines JsonConfig.rfc8259 "  \n\n " = []);
      check ("RFC 7464 round-trip", ListPair.allEq Json.equal (vs, parsedSeq));
      check ("empty RFC 7464 -> []", Json.parseSeq JsonConfig.rfc8259 "" = []);
      check ("RFC 7464 rejects missing RS 0x1E",
             raisesCat (JsonPos.Syntax, fn () => Json.parseSeq JsonConfig.rfc8259 "123\n"))
    end

  fun testDiagnostics () =
    let
      val src = "{\n  \"a\": [1, 2,]\n}\n"
      val cfg = JsonConfig.withSourceName (SOME "cfg.json") JsonConfig.rfc8259
      val diag =
        (ignore (Json.parseWith cfg src); "")
        handle JsonPos.JsonError e => JsonPos.formatErrorWithSource (src, e)
    in
      check ("caret diagnostic names file and line 2",
             String.isSubstring "cfg.json:2:14:" diag
             andalso String.isSubstring "2 |   \"a\": [1, 2,]" diag
             andalso String.isSubstring "^" diag);
      check ("defaultEmit matches compactEmit and Json.encode",
             let val v = Json.Object [("a", Json.int 1), ("b", Json.Array [Json.Bool true, Json.String "hi"])]
             in JsonConfig.defaultEmit = JsonConfig.compactEmit
                andalso Json.encodeWith JsonConfig.defaultEmit v = Json.encode v end)
    end

  fun testAuditRegressions () =
    let
      (* Lexer: strict RFC 8259 rejects $, _, \, true1; NDJSON rejects true1 *)
      val dollarErrSpanOk =
        (ignore (Json.parse "$"); false)
        handle JsonPos.JsonError e =>
          #category e = JsonPos.Lexical
          andalso #code e = "E_UNEXPECTED_CHAR"
          andalso IntInf.toInt (#byteOffset (#startPos (#span e))) = 0
          andalso IntInf.toInt (#byteOffset (#endPos (#span e))) = 1
      (* JSON5: \u0074rue valid as key, invalid as value; maxStringBytes enforced on unquoted ident *)
      val smallCfg =
        JsonConfig.withLimits
          {maxDepth = SOME 64, maxStringBytes = SOME 16, maxNumberBytes = SOME 64,
           maxArrayItems = SOME 64, maxObjectMembers = SOME 64, maxInputBytes = SOME 4096,
           maxPatchCopyNodes = SOME 64}
          JsonConfig.json5
      val negInputCfg =
        JsonConfig.withLimits
          {maxDepth = SOME 64, maxStringBytes = SOME 64, maxNumberBytes = SOME 64,
           maxArrayItems = SOME 64, maxObjectMembers = SOME 64, maxInputBytes = SOME ~1,
           maxPatchCopyNodes = SOME 64}
          JsonConfig.rfc8259
      val bigIdentJson5 = "{" ^ CharVector.tabulate (40, fn _ => #"a") ^ ": 1}"
      (* Large-object duplicate policies O(N log N) *)
      val nKeys = 1200
      val bigObjUnique =
        "{" ^ String.concatWith "," (List.tabulate (nKeys, fn i => "\"k" ^ Int.toString i ^ "\":" ^ Int.toString i)) ^ "}"
      val bigObjDup =
        "{" ^ String.concatWith "," (List.tabulate (nKeys, fn i => "\"k" ^ Int.toString i ^ "\":" ^ Int.toString i))
        ^ ",\"k0\":9999}"
      val vUnique = Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate JsonConfig.rfc8259) bigObjUnique
      val vKeepFirst = Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.KeepFirst JsonConfig.rfc8259) bigObjDup
      val vKeepLast = Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.KeepLast JsonConfig.rfc8259) bigObjDup
      (* Negative indent safety *)
      val negEmit : JsonConfig.emit_config = {
        indent = SOME ~3, width = 80, sortKeys = false, asciiOnly = false,
        canonical = false, trailingComma = false, lineEnding = "\n"
      }
      val sampleVal = Json.Object [("a", Json.Array [Json.int 1, Json.Bool true])]
      (* Numbers: leading-zero rejection, compareNumber transitivity, -0.0 sign bit, 768+ digit mantissa *)
      val sMid = "1.00000000000000011102230246251565404236316680908203125"
      val sAbove = sMid ^ CharVector.tabulate (1500, fn _ => #"0") ^ "1"
    in
      check ("strict rejects $ with exact 1-byte E_UNEXPECTED_CHAR span", dollarErrSpanOk);
      check ("strict rejects _ and \\ as Lexical",
             raisesCat (JsonPos.Lexical, fn () => Json.parse "_")
             andalso raisesCat (JsonPos.Lexical, fn () => Json.parse "\\"));
      check ("strict and NDJSON reject true1 / null0",
             raisesCat (JsonPos.Lexical, fn () => Json.parse "true1")
             andalso raisesCat (JsonPos.Lexical, fn () => Json.parseLines JsonConfig.rfc8259 "true1")
             andalso raisesCat (JsonPos.Lexical, fn () => Json.parseLines JsonConfig.rfc8259 "null0"));
      check ("JSON5 accepts escaped keyword as key and rejects as value",
             Json.getField ("true", Json.parseWith JsonConfig.json5 "{\\u0074rue: 1}") = SOME (Json.Number "1")
             andalso raisesCat (JsonPos.Syntax, fn () => Json.parseWith JsonConfig.json5 "[\\u0074rue]")
             andalso raisesCat (JsonPos.Syntax, fn () => Json.parseWith JsonConfig.json5 "[\\u006eull]")
             andalso raisesCat (JsonPos.Syntax, fn () => Json.parseWith JsonConfig.json5 "[\\u0049nfinity]"));
      check ("JSON5 unquoted identifier enforces maxStringBytes",
             raisesCat (JsonPos.Limit, fn () => Json.parseWith smallCfg bigIdentJson5));
      check ("negative maxInputBytes raises Limit cleanly",
             raisesCat (JsonPos.Limit, fn () => Json.parseWith negInputCfg "1"));
      check ("O(N log N) duplicate-key policies on 1200-key object",
             List.length (Json.keys vUnique) = nKeys
             andalso raisesCat (JsonPos.DuplicateKey, fn () =>
               Json.parseWith (JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate JsonConfig.rfc8259) bigObjDup)
             andalso Json.getField ("k0", vKeepFirst) = SOME (Json.Number "0")
             andalso Json.getField ("k0", vKeepLast) = SOME (Json.Number "9999")
             andalso List.last (Json.keys vKeepLast) = "k0");
      check ("negative indent does not loop or crash",
             Json.equal (Json.parse (Json.encodeIndented ~2 sampleVal), sampleVal)
             andalso Json.equal (Json.parse (Json.encodeWith negEmit sampleVal), sampleVal)
             andalso Json.equal (Json.parse (Json.prettyWith negEmit 20 sampleVal), sampleVal));
      check ("leading-zero decimals rejected by equalNumber/toReal/encodeCanonical",
             not (Json.equalNumber ("01", "1"))
             andalso not (Json.equalNumber ("-01", "-1"))
             andalso not (Option.isSome (Json.toReal (Json.Number "01")))
             andalso raisesCat (JsonPos.Canonical, fn () => Json.encodeCanonical (Json.Number "01")));
      check ("compareNumber is strictly transitive across valid and invalid lexemes",
             Json.compareNumber ("2", "10") = LESS
             andalso Json.compareNumber ("10", "15x") = LESS
             andalso Json.compareNumber ("2", "15x") = LESS
             andalso Json.compareNumber ("15x", "2") = GREATER);
      check ("toReal preserves -0.0 sign bit while JCS emits 0",
             (case (Json.toReal (Json.Number "-0.0"), Json.toReal (Json.Number "-1e-400"), Json.toReal (Json.Number "0.0")) of
                (SOME negZ, SOME negU, SOME posZ) =>
                  Real.== (negZ, 0.0) andalso Real.signBit negZ
                  andalso Real.== (negU, 0.0) andalso Real.signBit negU
                  andalso Real.== (posZ, 0.0) andalso not (Real.signBit posZ)
              | _ => false)
             andalso Json.encodeCanonical (Json.Number "-0.0") = "0"
             andalso Json.encodeCanonical (Json.Number "-1e-400") = "0");
      check ("768-digit sticky truncation matches exact binary64 rounding",
             Json.encodeCanonical (Json.Number sMid) = "1"
             andalso Json.encodeCanonical (Json.Number sAbove) = "1.0000000000000002")
    end

  val tests =
    Test.describe "json/dialects"
      [Test.it "strict-rejections" testStrictRejections,
       Test.it "jsonc" testJsonc,
       Test.it "json5" testJson5,
       Test.it "duplicate-key-policies" testDuplicateKeyPolicies,
       Test.it "ndjson-and-rfc7464" testNdjsonAndRfc7464,
       Test.it "caret-diagnostics" testDiagnostics,
       Test.it "audit-regressions" testAuditRegressions]
end

structure JsonDialectsTestMain = Main (struct val name = "json/dialects" val tests = JsonDialectsTest.tests end)
val () = JsonDialectsTestMain.main ()
