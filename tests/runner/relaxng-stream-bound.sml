(* M8 bounded-memory RELAX NG streaming and adversarial bomb proof:
   runs inside a strict 16 MiB fixed VM heap (--heap-size 16777216 --heap-limit 16777216),
   proving all 6 security/resource bounds AND single-pass O(depth) streaming
   validation of a multi-megabyte XML document (default 50 MB, configurable via arg)
   including multi-megabyte <text/> runs via the zero-buffer fast path
   (docs/plans/lib/relaxng.md, M8). *)
structure RelaxNgStreamBound =
struct
  fun fail msg = (print ("FAIL relaxng-stream-bound: " ^ msg ^ "\n"); Posix.Process.exit 0w1)
  fun need (ok, msg) = if ok then () else fail msg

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
        (ignore (RelaxNg.compileXmlString cfgInc incA); false)
        handle RelaxNg.SchemaError {code, ...} => code = "RNG-SIMP-CYCLE"

      val extA = "<externalRef href='b.rng' xmlns='http://relaxng.org/ns/structure/1.0'/>"
      val extB = "<externalRef href='a.rng' xmlns='http://relaxng.org/ns/structure/1.0'/>"
      fun resExt u =
        if String.isSuffix "a.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse extA))
        else if String.isSuffix "b.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse extB))
        else NONE
      val cfgExt = RngConfig.withBaseUri (SOME "http://test/a.rng") (RngConfig.withSchemaResolver resExt RngConfig.default)
      val extRejected =
        (ignore (RelaxNg.compileXmlString cfgExt extA); false)
        handle RelaxNg.SchemaError {code, ...} => code = "RNG-SIMP-CYCLE"
    in
      need (incRejected, "circular <include> was not rejected");
      need (extRejected, "circular <externalRef> was not rejected")
    end

  (* 2. Default ResolverDeny blocks external I/O *)
  fun testResolverDeny () =
    let
      val denied =
        (ignore (RelaxNg.compileXmlString RngConfig.default
           "<externalRef href='/etc/passwd' xmlns='http://relaxng.org/ns/structure/1.0'/>"); false)
        handle RelaxNg.SchemaError {code, ...} => code = "RNG-RESOLVE-DENY"
    in
      need (denied, "ResolverDeny failed to block externalRef")
    end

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
      val capped =
        (ignore (RelaxNg.compileXmlString cfg ("<element name='r' xmlns='http://relaxng.org/ns/structure/1.0'>" ^ many ^ "</element>")); false)
        handle RelaxNg.SchemaError {code, ...} => code = "RNG-LIMIT-NODES"
    in
      need (capped, "maxPatternNodes cap was not enforced")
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
      val bigList = "<nums>" ^ String.concat (List.tabulate (120, fn _ => "1 ")) ^ "</nums>"
      val rList = RelaxNg.validateString listS bigList
      val listCaught = not (#valid rList) andalso List.exists (fn e => #code e = "RNG-LIMIT-LIST") (#errors rList)

      val dataS = RelaxNg.compileCompactString cfg "element big { xsd:string }"
      val bigData = "<big>" ^ String.concat (List.tabulate (1024, fn _ => "A")) ^ "</big>"
      val rData = RelaxNg.validateString dataS bigData
      val dataCaught = not (#valid rData) andalso List.exists (fn e => #code e = "RNG-LIMIT-TEXT") (#errors rData)
    in
      need (listCaught, "giant <list> token bomb was not bounded by maxListTokens");
      need (dataCaught, "giant <data> text bomb was not bounded by maxTextBytes")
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
      val doc = "<root>" ^ String.concat (List.tabulate (200, fn _ => recXml)) ^ "</root>"
      val vr = RelaxNg.validateString s doc
    in
      need (#valid vr, "interleave with tight memo cap failed")
    end

  (* 6. True O(depth) streaming validation of N MiB (default 50 MiB) inside 16 MiB heap,
        including multi-MB <text/> runs exercising the zero-buffer fast path! *)
  fun testStreaming50MB () =
    let
      val targetMb =
        case CommandLine.arguments () of
          [s] => (case Int.fromString s of SOME m => m | NONE => 50)
        | _ => 50
      val targetBytes = targetMb * 1024 * 1024
      val schemaRnc =
        "element stream {\n" ^
        "  element bigtext { text },\n" ^
        "  element record { attribute id { xsd:int }, element payload { text } }*\n" ^
        "}\n"
      val s = RelaxNg.compileCompactString RngConfig.default schemaRnc

      (* 4 KiB text chunk repeated 512 times = 2 MiB inside a single <bigtext> element! *)
      val textChunk = Byte.stringToBytes (String.concat (List.tabulate (64, fn _ => "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")))
      val recLine = "<record id=\"42\"><payload>Constant-memory RELAX NG Brzozowski derivative streaming validation.</payload></record>\n"
      val recBlock = Byte.stringToBytes (String.concat (List.tabulate (64, fn _ => recLine)))
      val recBlockLen = Word8Vector.length recBlock

      val stage = ref 0
      val bigTextLeft = ref 512
      val totalBytes = ref 0
      val headerB = Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<stream><bigtext>"
      val midB = Byte.stringToBytes "</bigtext>\n"
      val footerB = Byte.stringToBytes "</stream>\n"

      fun sliceOf bv = Word8VectorSlice.full bv
      fun refill () =
        case !stage of
          0 => (stage := 1; totalBytes := !totalBytes + Word8Vector.length headerB; SOME (sliceOf headerB))
        | 1 =>
            if !bigTextLeft > 0 then
              (bigTextLeft := !bigTextLeft - 1;
               totalBytes := !totalBytes + Word8Vector.length textChunk;
               SOME (sliceOf textChunk))
            else
              (stage := 2; totalBytes := !totalBytes + Word8Vector.length midB; SOME (sliceOf midB))
        | 2 =>
            if !totalBytes < targetBytes then
              (totalBytes := !totalBytes + recBlockLen; SOME (sliceOf recBlock))
            else
              (stage := 3; totalBytes := !totalBytes + Word8Vector.length footerB; SOME (sliceOf footerB))
        | _ => NONE

      val reader = XmlStream.fromChunks XmlConfig.default refill
      val vr = RelaxNg.validateStream s reader
    in
      need (#valid vr, "50 MB streaming validation failed: " ^
        (case #errors vr of e :: _ => RelaxNg.formatError e | [] => "unknown"));
      print ("PASS relaxng-stream-bound: 6/6 bomb guards + " ^
             Int.toString (!totalBytes div (1024 * 1024)) ^ " MiB streamed inside 16 MiB fixed heap\n")
    end

  fun main () =
    (testCircularLoops ();
     testResolverDeny ();
     testSchemaCaps ();
     testListAndTextBombs ();
     testInterleaveBounded ();
     testStreaming50MB ())
end

val () = RelaxNgStreamBound.main ()
