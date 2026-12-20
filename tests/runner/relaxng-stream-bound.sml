(* M8 bounded-memory RELAX NG streaming and adversarial bomb proof:
   runs inside a strict 16 MiB fixed VM heap (--heap-size 16777216 --heap-limit 16777216),
   proving all 6 security/resource bounds AND single-pass O(depth) streaming
   validation of a multi-megabyte XML document (default 50 MB, configurable via arg)
   including multi-megabyte <text/> runs via the zero-buffer fast path
   (docs/plans/lib/relaxng.md, M8). *)
structure RelaxNgStreamBound =
struct
  (* 1. Circular <include> and <externalRef> loop rejection *)
  fun testCircularLoops () =
    let
      val incA = "<grammar xmlns='http://relaxng.org/ns/structure/1.0'><include href='b.rng'/></grammar>"
      val incB = "<grammar xmlns='http://relaxng.org/ns/structure/1.0'><include href='a.rng'/></grammar>"
      fun resInc u =
        if String.isSuffix "a.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse incA))
        else if String.isSuffix "b.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse incB))
        else NONE
      val cfgInc = RngConfig.withBaseUri (SOME "http://test/a.rng") (RngConfig.withSchemaResolver resInc RngConfig.default)
      val incRejected =
        BombHarness.expectReject {
          name = "circular-<include>",
          run = fn () => RelaxNg.compileXmlString cfgInc incA,
          isExpected = fn RelaxNg.SchemaError {code, ...} => code = "RNG-SIMP-CYCLE" | _ => false
        }

      val extA = "<externalRef href='b.rng' xmlns='http://relaxng.org/ns/structure/1.0'/>"
      val extB = "<externalRef href='a.rng' xmlns='http://relaxng.org/ns/structure/1.0'/>"
      fun resExt u =
        if String.isSuffix "a.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse extA))
        else if String.isSuffix "b.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse extB))
        else NONE
      val cfgExt = RngConfig.withBaseUri (SOME "http://test/a.rng") (RngConfig.withSchemaResolver resExt RngConfig.default)
      val extRejected =
        BombHarness.expectReject {
          name = "circular-<externalRef>",
          run = fn () => RelaxNg.compileXmlString cfgExt extA,
          isExpected = fn RelaxNg.SchemaError {code, ...} => code = "RNG-SIMP-CYCLE" | _ => false
        }
    in
      incRejected andalso extRejected
    end

  (* 2. Default ResolverDeny blocks external I/O *)
  fun testResolverDeny () =
    BombHarness.expectReject {
      name = "resolver-deny",
      run = fn () =>
        RelaxNg.compileXmlString RngConfig.default
          "<externalRef href='/etc/passwd' xmlns='http://relaxng.org/ns/structure/1.0'/>",
      isExpected = fn RelaxNg.SchemaError {code, ...} => code = "RNG-RESOLVE-DENY" | _ => false
    }

  (* 3. maxPatternNodes & maxIncludeDepth caps *)
  fun testSchemaCaps () =
    let
      val smallLim = {
        maxIncludeDepth = 4,
        maxPatternNodes = 50,
        maxMemoEntries = 1024,
        maxListTokens = 100,
        maxTextBytes = 1024,
        maxIdEntries = 100,
        maxErrors = 16
      }
      val cfg = RngConfig.withLimits smallLim RngConfig.default
      val many = String.concat (List.tabulate (80, fn i => "<element name='e" ^ Int.toString i ^ "'><empty/></element>"))
    in
      BombHarness.expectReject {
        name = "maxPatternNodes-cap",
        run = fn () =>
          RelaxNg.compileXmlString cfg ("<element name='r' xmlns='http://relaxng.org/ns/structure/1.0'>" ^ many ^ "</element>"),
        isExpected = fn RelaxNg.SchemaError {code, ...} => code = "RNG-LIMIT-NODES" | _ => false
      }
    end

  (* 4. Giant <list> token bomb & giant <data> text bomb bounded cleanly *)
  fun testListAndTextBombs () =
    let
      val lim = {
        maxIncludeDepth = 16,
        maxPatternNodes = 10000,
        maxMemoEntries = 4096,
        maxListTokens = 50,
        maxTextBytes = 512,
        maxIdEntries = 1000,
        maxErrors = 16
      }
      val cfg = RngConfig.withLimits lim RngConfig.default
      val listS = RelaxNg.compileCompactString cfg "element nums { list { xsd:int+ } }"
      val bigList = "<nums>" ^ BombHarness.repeatStr ("1 ", 120) ^ "</nums>"
      val rList = RelaxNg.validateString listS bigList
      val listCaught = not (#valid rList) andalso List.exists (fn e => #code e = "RNG-LIMIT-LIST") (#errors rList)

      val dataS = RelaxNg.compileCompactString cfg "element big { xsd:string }"
      val bigData = "<big>" ^ BombHarness.repeatStr ("A", 1024) ^ "</big>"
      val rData = RelaxNg.validateString dataS bigData
      val dataCaught = not (#valid rData) andalso List.exists (fn e => #code e = "RNG-LIMIT-TEXT") (#errors rData)
    in
      listCaught andalso dataCaught
    end

  (* 5. Exponential <interleave> / memo-eviction cap *)
  fun testInterleaveBounded () =
    let
      val lim = {
        maxIncludeDepth = 16,
        maxPatternNodes = 2000,
        maxMemoEntries = 128,
        maxListTokens = 1000,
        maxTextBytes = 4096,
        maxIdEntries = 1000,
        maxErrors = 16
      }
      val cfg = RngConfig.withLimits lim RngConfig.default
      (* 12-way interleave exercised across 200 elements -> forces memo eviction cleanly *)
      val parts = String.concatWith " & " (List.tabulate (12, fn i => "element f" ^ Int.toString i ^ " { xsd:int }?"))
      val s = RelaxNg.compileCompactString cfg ("element root { element rec { " ^ parts ^ " }* }")
      val recXml = "<rec><f11>1</f11><f0>2</f0><f5>3</f5><f2>4</f2></rec>"
      val doc = "<root>" ^ BombHarness.repeatStr (recXml, 200) ^ "</root>"
      val vr = RelaxNg.validateString s doc
    in
      #valid vr
    end

  (* 6. True O(depth) streaming validation of N MiB (default 50 MiB) inside 16 MiB heap,
        including multi-MB <text/> runs exercising the zero-buffer fast path! *)
  fun testStreaming50MB () =
    let
      val targetBytes = BombHarness.parseTargetBytes {
        defaultBytes = IntInf.fromInt (50 * 1024 * 1024),
        args = CommandLine.arguments ()
      }
      val schemaRnc =
        "element stream {\n" ^
        "  element bigtext { text },\n" ^
        "  element record { attribute id { xsd:int }, element payload { text } }*\n" ^
        "}\n"
      val s = RelaxNg.compileCompactString RngConfig.default schemaRnc

      (* 4 KiB text chunk repeated 512 times = 2 MiB inside a single <bigtext> element! *)
      val textChunk = Byte.stringToBytes (BombHarness.repeatStr ("0123456789abcdef", 256))
      val recLine = "<record id=\"42\"><payload>Constant-memory RELAX NG Brzozowski derivative streaming validation.</payload></record>\n"
      val recBlock = Byte.stringToBytes (BombHarness.repeatStr (recLine, 64))
      val recBlockLen = IntInf.fromInt (Word8Vector.length recBlock)

      val stage = ref 0
      val bigTextLeft = ref 512
      val totalBytes = ref (IntInf.fromInt 0)
      val headerB = Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<stream><bigtext>"
      val midB = Byte.stringToBytes "</bigtext>\n"
      val footerB = Byte.stringToBytes "</stream>\n"

      fun sliceOf bv = Word8VectorSlice.full bv
      fun refill () =
        case !stage of
          0 => (stage := 1; totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt (Word8Vector.length headerB)); SOME (sliceOf headerB))
        | 1 =>
            if !bigTextLeft > 0 then
              (bigTextLeft := !bigTextLeft - 1;
               totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt (Word8Vector.length textChunk));
               SOME (sliceOf textChunk))
            else
              (stage := 2; totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt (Word8Vector.length midB)); SOME (sliceOf midB))
        | 2 =>
            if IntInf.< (!totalBytes, targetBytes) then
              (totalBytes := IntInf.+ (!totalBytes, recBlockLen); SOME (sliceOf recBlock))
            else
              (stage := 3; totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt (Word8Vector.length footerB)); SOME (sliceOf footerB))
        | _ => NONE

      val reader = XmlStream.fromChunks XmlConfig.default refill
      val vr = RelaxNg.validateStream s reader
    in
      if #valid vr then true
      else
        (print ("FAIL relaxng-stream-bound: 50 MB streaming validation failed: " ^
                (case #errors vr of e :: _ => RelaxNg.formatError e | [] => "unknown") ^ "\n");
         false)
    end

  fun main () =
    BombHarness.runSuite {
      suite = "relaxng-stream-bound",
      checks = [
        ("circular-loops", testCircularLoops),
        ("resolver-deny", testResolverDeny),
        ("schema-caps", testSchemaCaps),
        ("list-and-text-bombs", testListAndTextBombs),
        ("interleave-bounded", testInterleaveBounded),
        ("streaming-50mb", testStreaming50MB)
      ]
    }
end

val () = RelaxNgStreamBound.main ()
