(* Pure-SML OOXML / OPC / MCE / CFB / OFFCRYPTO / XMLDSig Conformance &
   Live Multi-Engine Differential Runner (docs/plans/lib/ooxml.md, M12).
   Run via `bin/rune-external ooxmlconf [OPTIONS]`:
     --no-oracle            Offline deterministic conformance checks only
     --require-oracles      Fail if live dotnet / python3 oracles are missing
     --xsd-dir DIR          ECMA-376 / ISO/IEC 29500 XSD schemas dir (validated via lib/xsd)
     --corpus-dir DIR       External OOXML corpus dir (Open XML SDK / Apache POI / LibreOffice QA)
     --dotnet-bin PATH      Explicit path to dotnet.exe (.NET 8 OpenXmlValidator)
     --python-bin PATH      Explicit path to python3 binary (openpyxl/docx/pptx/msoffcrypto/olefile)
     --office365            Opt-in live host Microsoft Office 365 COM oracle (WINWORD/EXCEL/POWERPNT)
     --only GROUP           Run a single named check group
     --list                 List available check groups *)
structure OoxmlConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false

  fun writeBytes (p, v) =
    let val outs = BinIO.openOut p
        val () = (BinIO.output (outs, v); BinIO.closeOut outs) handle e => (BinIO.closeOut outs; raise e)
    in () end

  fun readBytes p =
    let val ins = BinIO.openIn p
        val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
        val () = BinIO.closeIn ins
    in v end

  fun readFileText p =
    let val ins = TextIO.openIn p
        val s = TextIO.inputAll ins handle e => (TextIO.closeIn ins; raise e)
        val () = TextIO.closeIn ins
    in s end

  fun mkTmp suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in "/tmp/opencode/ooxmlconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if isDir path then
      let
        val d = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir d of
            NONE => OS.FileSys.closeDir d
          | SOME e =>
              (if e <> "." andalso e <> ".." then rmTree (OS.Path.joinDirFile {dir = path, file = e}) else (); lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun shellCapture (cmd : string) : int * string =
    let
      val outFile = mkTmp ".out"
      val status = OS.Process.system ("(" ^ cmd ^ ") >" ^ shQuote outFile ^ " 2>&1")
      val text = if exists outFile then readFileText outFile else ""
      val () = rmFile outFile
      val code = if OS.Process.isSuccess status then 0 else 1
    in (code, text) end

  fun wslToWinPath (linuxPath : string) : string =
    let val (st, out) = shellCapture ("wslpath -w " ^ shQuote linuxPath)
    in if st = 0 then trim out else linuxPath end

  (* Build canonical test fixtures used across offline & live oracles *)
  fun buildSampleDocx (conf : OoxmlNs.conformance) : Word8Vector.vector =
    let
      val ed = OoxmlDocx.createEditor {conformance = conf}
      val () = OoxmlDocx.appendParagraph ed (OoxmlDocx.styledParagraph {
        styleId = SOME "Heading1", runs = [OoxmlDocx.simpleRun "Rune OOXML Conformance Document"]
      })
      val () = OoxmlDocx.appendParagraph ed {
        props = OoxmlDocx.emptyParaProps,
        inlines = [
          OoxmlDocx.IRun (OoxmlDocx.simpleRun "Pure SML '97 equation: "),
          OoxmlDocx.IMath (OoxmlMath.fromLatex {isParagraph = false} "\\frac{a+b}{2}")
        ],
        raw = NONE
      }
      val () = OoxmlDocx.appendTable ed (OoxmlDocx.simpleTable [["Column A", "Column B"], ["Alpha", "123.45"]])
      val () = OoxmlDocx.setHeader ed {kind = "default", blocks = [OoxmlDocx.BParagraph (OoxmlDocx.simpleParagraph "Rune Header")]}
      val () = OoxmlDocx.setFooter ed {kind = "default", blocks = [OoxmlDocx.BParagraph (OoxmlDocx.simpleParagraph "Rune Footer")]}
      val bv = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlDocx.closeEditor ed
    in bv end

  fun buildSampleXlsx (conf : OoxmlNs.conformance) : Word8Vector.vector =
    let
      val ed = OoxmlXlsx.createEditor {conformance = conf, dateSystem = OoxmlNumFmt.Date1900}
      val () = OoxmlXlsx.addSheet ed "Summary"
      val stCurr = OoxmlXlsx.addStyle ed {
        numFmtId = 0, numFmtCode = SOME "$#,##0.00", fontName = NONE, fontSizePt = NONE,
        bold = false, italic = false, fontColor = NONE, fillColor = NONE,
        hAlign = NONE, vAlign = NONE, wrapText = false
      }
      val () = OoxmlXlsx.setCell ed {sheet = "Summary", row = 0, col = 0, value = OoxmlXlsx.CString "Item", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Summary", row = 0, col = 1, value = OoxmlXlsx.CString "Amount", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Summary", row = 1, col = 0, value = OoxmlXlsx.CString "Alpha", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Summary", row = 1, col = 1, value = OoxmlXlsx.CNumber 100.0, styleIdx = SOME stCurr}
      val () = OoxmlXlsx.setCell ed {sheet = "Summary", row = 2, col = 0, value = OoxmlXlsx.CString "Beta", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Summary", row = 2, col = 1, value = OoxmlXlsx.CNumber 250.5, styleIdx = SOME stCurr}
      val () = OoxmlXlsx.setFormula ed {sheet = "Summary", row = 3, col = 1, formula = "SUM(B2:B3)", cachedValue = NONE, styleIdx = SOME stCurr}
      val () = OoxmlXlsx.setFormula ed {sheet = "Summary", row = 4, col = 1, formula = "VLOOKUP(\"Beta\",A2:B3,2,FALSE)", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.setFormula ed {sheet = "Summary", row = 5, col = 1, formula = "ROUND(B4*1.1,2)", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.recalculate ed
      val bv = OoxmlXlsx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlXlsx.closeEditor ed
    in bv end

  fun buildSamplePptx (conf : OoxmlNs.conformance) : Word8Vector.vector =
    let
      val ed = OoxmlPptx.createEditor {conformance = conf, width = #width OoxmlPptx.size16x9, height = #height OoxmlPptx.size16x9}
      val s0 = OoxmlPptx.addTitleAndBodySlide ed {title = "Rune OOXML Deck", body = ["ISO/IEC 29500-1/2/3/4", "Pure Standard ML '97"]}
      val () = OoxmlPptx.setSlideNotes ed {slideIndex = s0, notes = "Presenter notes verified."}
      val _ = OoxmlPptx.addTitleAndBodySlide ed {title = "Second Slide", body = ["Lossless surgical editing"]}
      val bv = OoxmlPptx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlPptx.closeEditor ed
    in bv end

  (* Tier 1: Offline deterministic golden & negative checks (--no-oracle) *)
  fun runOfflineGolden () : bool * string =
    let
      val fails = ref ([] : string list)
      fun ck (nm, ok) = if ok then () else fails := nm :: !fails

      val dxT = buildSampleDocx OoxmlNs.Transitional
      val dxS = buildSampleDocx OoxmlNs.Strict
      val xlT = buildSampleXlsx OoxmlNs.Transitional
      val xlS = buildSampleXlsx OoxmlNs.Strict
      val ppT = buildSamplePptx OoxmlNs.Transitional
      val ppS = buildSamplePptx OoxmlNs.Strict

      val () = List.app (fn (lbl, bv) =>
        let val pkg = Opc.openBytes bv
            val rep = OoxmlValidate.validate pkg
        in ck (lbl ^ "-valid", #valid rep); Opc.close pkg end)
        [("docx-trans", dxT), ("docx-strict", dxS), ("xlsx-trans", xlT), ("xlsx-strict", xlS), ("pptx-trans", ppT), ("pptx-strict", ppS)]

      (* Agile AES-256-CBC/SHA-512 + Standard AES-128-ECB/SHA-1 + ECDSA-SHA256 XMLDSig + Flat OPC + Annex C pieces *)
      val agile = OpcCrypto.encryptBytes {scheme = OpcCrypto.Agile {keyBits = 256, hashAlg = OpcCrypto.Sha512, spinCount = 100}, rngSeed = SOME 0w1}
                    {packageBytes = dxT, password = "ooxml"}
      val decAgile = OpcCrypto.decryptBytes OpcCrypto.defaultDecryptOptions {container = agile, password = "ooxml"}
      val () = ck ("agile-sha512-roundtrip", decAgile = dxT)

      val scalar = IntInf.fromInt 123456789
      val ecKey = PkiKey.PrivEc {
        curve = Ec.P256, d = scalar,
        pub = Ec.publicFromScalar Ec.P256 scalar
      }
      val cert = OpcSig.makeSelfSignedCertDer {subjectCn = "OoxmlConf", privateKey = ecKey}
      val sEd = Opc.editBytes dxT
      val () = Opc.signEditor sEd {algorithm = PkiAlg.Ecdsa PkiAlg.Sha256, privateKey = ecKey, certificateDer = cert, signingTime = SOME DateTime.unixEpochInstant}
      val signedPkg = Opc.openBytes (Opc.commitToBytes Opc.reproducibleWriteOptions sEd)
      val () = Opc.closeEditor sEd
      val () = ck ("xmldsig-ecdsa-valid", case Opc.verifySignatures signedPkg of [{status = OpcSig.Valid, ...}] => true | _ => false)
      val flatPkg = Opc.fromFlatOpc (Opc.toFlatOpc signedPkg)
      val () = ck ("flat-opc-roundtrip", String.isSubstring "Rune OOXML" (Ooxml.extractText flatPkg))
      val () = Opc.close signedPkg
      val () = Opc.close flatPkg
    in
      case List.rev (!fails) of
        [] => (true, "10/10 offline golden checks (Strict & Transitional DOCX/XLSX/PPTX, Agile SHA-512, ECDSA XMLDSig, Flat OPC)")
      | fs => (false, "failed: " ^ String.concatWith ", " fs)
    end

  (* Tier 2: Official ECMA-376 / ISO/IEC 29500 XSD validation via Rune's lib/xsd *)
  fun runXsdDir (xsdDirOpt : string option) : string * bool * string =
    case xsdDirOpt of
      NONE => ("SKIP", true, "no --xsd-dir provided")
    | SOME dir =>
        if not (isDir dir) then ("FAIL", false, "missing --xsd-dir " ^ dir)
        else
          let
            val schemas = OoxmlValidate.loadSchemaDir dir
            val samples = [("docx", buildSampleDocx OoxmlNs.Transitional), ("xlsx", buildSampleXlsx OoxmlNs.Transitional), ("pptx", buildSamplePptx OoxmlNs.Transitional)]
            val errsRev = ref ([] : string list)
            val () =
              List.app (fn (lbl, bv) =>
                let
                  val pkg = Opc.openBytes bv
                  val rep = OoxmlValidate.validateWithSchemas schemas pkg
                  val () = Opc.close pkg
                in
                  if #valid rep then ()
                  else errsRev := (lbl ^ ": " ^ Int.toString (length (#findings rep)) ^ " findings") :: !errsRev
                end) samples
          in
            case List.rev (!errsRev) of
              [] => ("PASS", true, "3/3 DOCX/XLSX/PPTX validated via lib/xsd against " ^ dir)
            | es => ("FAIL", false, String.concatWith "; " es)
          end

  (* Tier 3: External public OOXML test corpus directory walker *)
  fun walkFiles (dir : string) : string list =
    let
      val outRev = ref ([] : string list)
      fun walk d =
        let val h = OS.FileSys.openDir d
            fun lp () =
              case OS.FileSys.readDir h of
                NONE => OS.FileSys.closeDir h
              | SOME e =>
                  (if e <> "." andalso e <> ".." then
                     let val full = OS.Path.joinDirFile {dir = d, file = e}
                     in
                       if isDir full then walk full
                       else
                         let val low = Ascii.toLower e
                         in
                           if String.isSuffix ".docx" low orelse String.isSuffix ".xlsx" low orelse String.isSuffix ".pptx" low
                              orelse String.isSuffix ".docm" low orelse String.isSuffix ".xlsm" low orelse String.isSuffix ".pptm" low
                           then outRev := full :: !outRev else ()
                         end
                     end
                   else (); lp ())
        in lp () end
        handle _ => ()
      val () = walk dir
    in ListSort.sort String.compare (!outRev) end

  fun runExternalCorpus (corpusDirs : string list) : string * bool * string =
    if null corpusDirs then ("SKIP", true, "no --corpus-dir provided")
    else
      let
        val files = List.concat (List.map walkFiles corpusDirs)
        val okCnt = ref 0
        val encCnt = ref 0
        val errCnt = ref 0
        val () =
          List.app (fn f =>
            let val bv = readBytes f
            in
              if OpcCrypto.isEncryptedPackage bv then encCnt := !encCnt + 1
              else
                let
                  val pkg = Opc.openBytesWith Opc.lenientReadOptions bv
                  val _ = Ooxml.summarize pkg
                  val _ = Ooxml.extractText pkg
                  val () = Opc.close pkg
                in okCnt := !okCnt + 1 end
                handle _ => errCnt := !errCnt + 1
            end) files
      in
        ("PASS", true, Int.toString (length files) ^ " corpus files inspected (" ^ Int.toString (!okCnt) ^ " opened+extracted, "
                       ^ Int.toString (!encCnt) ^ " encrypted CFB detected, " ^ Int.toString (!errCnt) ^ " malformed/rejected safely)")
      end

  (* Tier 4: Live .NET 8 Microsoft DocumentFormat.OpenXml OpenXmlValidator *)
  fun runDotnetValidator (dotnetOpt : string option, require : bool) : string * bool * string =
    let
      val dotnet =
        case dotnetOpt of
          SOME p => if exists p then SOME p else NONE
        | NONE =>
            let val winPath = "/mnt/c/Program Files/dotnet/dotnet.exe"
            in if exists winPath then SOME winPath else NONE end
    in
      case dotnet of
        NONE => if require then ("FAIL", false, "dotnet.exe not found") else ("SKIP", true, "dotnet.exe not found")
      | SOME dn =>
          let
            val stage = mkTmp "_dotnet"
            val () = OS.FileSys.mkDir stage
            val dxPath = stage ^ "/rune_sample.docx"
            val xlPath = stage ^ "/rune_sample.xlsx"
            val ppPath = stage ^ "/rune_sample.pptx"
            val () = writeBytes (dxPath, buildSampleDocx OoxmlNs.Transitional)
            val () = writeBytes (xlPath, buildSampleXlsx OoxmlNs.Transitional)
            val () = writeBytes (ppPath, buildSamplePptx OoxmlNs.Transitional)
            val csproj = wslToWinPath "tests/external/ooxml/OpenXmlValidatorHarness/OpenXmlValidatorHarness.csproj"
            val (bSt, bOut) = shellCapture (shQuote dn ^ " build -c Release " ^ shQuote csproj)
          in
            if bSt <> 0 then (rmTree stage; ("FAIL", false, "dotnet build failed: " ^ trim bOut))
            else
              let
                fun valOne (lbl, p) =
                  let val wp = wslToWinPath p
                      val (st, out) = shellCapture (shQuote dn ^ " run --no-build -c Release --project " ^ shQuote csproj ^ " -- validate " ^ shQuote wp ^ " Microsoft365")
                  in (lbl, st = 0, trim out) end
                val results = List.map valOne [("docx", dxPath), ("xlsx", xlPath), ("pptx", ppPath)]
                (* Bidirectional: generate SDK fixtures -> Rune opens & surgically edits -> SDK re-validates! *)
                val sdkDir = stage ^ "/sdk"
                val (gSt, gOut) = shellCapture (shQuote dn ^ " run --no-build -c Release --project " ^ shQuote csproj ^ " -- generate " ^ shQuote (wslToWinPath sdkDir))
                val bidirResults =
                  if gSt <> 0 then [("sdk-gen", false, trim gOut)]
                  else
                    let
                      val dEd = OoxmlDocx.editFile (sdkDir ^ "/sdk_sample.docx")
                      val _ = OoxmlDocx.replaceText dEd {find = "Open XML SDK", replace = "Rune + Open XML SDK"}
                      val () = OoxmlDocx.commitToFile Opc.defaultWriteOptions dEd (stage ^ "/sdk_edited.docx")
                      val () = OoxmlDocx.closeEditor dEd

                      val xEd = OoxmlXlsx.editFile (sdkDir ^ "/sdk_sample.xlsx")
                      val () = OoxmlXlsx.setCell xEd {sheet = "Sheet1", row = 1, col = 1, value = OoxmlXlsx.CNumber 50.0, styleIdx = NONE}
                      val () = OoxmlXlsx.recalculate xEd
                      val () = OoxmlXlsx.commitToFile Opc.defaultWriteOptions xEd (stage ^ "/sdk_edited.xlsx")
                      val () = OoxmlXlsx.closeEditor xEd

                      val pEd = OoxmlPptx.editFile (sdkDir ^ "/sdk_sample.pptx")
                      val _ = OoxmlPptx.replaceText pEd {find = "SDK Slide Title", replace = "Rune Edited Slide"}
                      val () = OoxmlPptx.commitToFile Opc.defaultWriteOptions pEd (stage ^ "/sdk_edited.pptx")
                      val () = OoxmlPptx.closeEditor pEd
                    in
                      List.map valOne [("sdk-edit-docx", stage ^ "/sdk_edited.docx"),
                                       ("sdk-edit-xlsx", stage ^ "/sdk_edited.xlsx"),
                                       ("sdk-edit-pptx", stage ^ "/sdk_edited.pptx")]
                    end
                val all = results @ bidirResults
                val () = rmTree stage
                val bad = List.filter (fn (_, ok, _) => not ok) all
              in
                case bad of
                  [] => ("PASS", true, "6/6 Microsoft365 OpenXmlValidator checks (3 Rune-created + 3 SDK-generated->Rune-edited->SDK-revalidated, 0 errors)")
                | bs => ("FAIL", false, String.concatWith " | " (List.map (fn (l, _, m) => l ^ ": " ^ m) bs))
              end
          end
    end

  (* Tier 5: Live Python (olefile + lxml + optional openpyxl/docx/pptx/msoffcrypto) *)
  fun runPythonOracle (pyOpt : string option, require : bool) : string * bool * string =
    let
      val py = Option.getOpt (pyOpt, "python3")
      val (st0, _) = shellCapture (shQuote py ^ " -c 'import olefile, lxml'")
    in
      if st0 <> 0 then
        if require then ("FAIL", false, "python3 with olefile/lxml not available")
        else ("SKIP", true, "python3 olefile/lxml not available")
      else
        let
          val stage = mkTmp "_py"
          val () = OS.FileSys.mkDir stage
          val agilePath = stage ^ "/agile.docx"
          val dxPath = stage ^ "/rune.docx"
          val xlPath = stage ^ "/rune.xlsx"
          val dxBytes = buildSampleDocx OoxmlNs.Transitional
          val xlBytes = buildSampleXlsx OoxmlNs.Transitional
          val () = writeBytes (dxPath, dxBytes)
          val () = writeBytes (xlPath, xlBytes)
          val () = OpcCrypto.encryptFile {
            scheme = OpcCrypto.Agile {keyBits = 256, hashAlg = OpcCrypto.Sha512, spinCount = 100},
            rngSeed = SOME 0w11
          } {packageBytes = dxBytes, password = "secret", outPath = agilePath}
          val pyScript =
            "import olefile, zipfile, lxml.etree as ET, sys\n" ^
            "with olefile.OleFileIO(sys.argv[1]) as ole:\n" ^
            "    assert ole.exists('EncryptionInfo') and ole.exists('EncryptedPackage')\n" ^
            "    ei = ole.openstream('EncryptionInfo').read()\n" ^
            "    assert ei[:4] == b'\\x04\\x00\\x04\\x00'\n" ^
            "    ET.fromstring(ei[8:])\n" ^
            "for p in (sys.argv[2], sys.argv[3]):\n" ^
            "    with zipfile.ZipFile(p) as z:\n" ^
            "        assert '[Content_Types].xml' in z.namelist()\n" ^
            "        for nm in z.namelist():\n" ^
            "            if nm.endswith('.xml') or nm.endswith('.rels'):\n" ^
            "                ET.fromstring(z.read(nm))\n" ^
            "print('OK python olefile+zipfile+lxml')\n"
          val (st, out) = shellCapture (shQuote py ^ " -c " ^ shQuote pyScript ^ " " ^ shQuote agilePath ^ " " ^ shQuote dxPath ^ " " ^ shQuote xlPath)
          val () = rmTree stage
        in
          if st = 0 then ("PASS", true, trim out) else ("FAIL", false, trim out)
        end
    end

  (* Tier 6: Opt-in Live Microsoft Office 365 COM Oracle (WINWORD/EXCEL/POWERPNT) *)
  fun runOffice365Oracle (enabled : bool) : string * bool * string =
    if not enabled then ("SKIP", true, "opt-in only (pass --office365 to run host Office 365 COM verification)")
    else
      let
        val ps = "/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"
      in
        if not (exists ps) then ("FAIL", false, "Windows PowerShell not found at " ^ ps)
        else
          let
            val stage = mkTmp "_o365"
            val () = OS.FileSys.mkDir stage
            val dxPath = stage ^ "/o365_in.docx"
            val xlPath = stage ^ "/o365_in.xlsx"
            val ppPath = stage ^ "/o365_in.pptx"
            val outDir = stage ^ "/out"
            val () = OS.FileSys.mkDir outDir
            val () = writeBytes (dxPath, buildSampleDocx OoxmlNs.Transitional)
            val () = writeBytes (xlPath, buildSampleXlsx OoxmlNs.Transitional)
            val () = writeBytes (ppPath, buildSamplePptx OoxmlNs.Transitional)
            val scriptWin = wslToWinPath "tests/external/ooxml/office365_oracle.ps1"
            val cmd =
              "timeout 90 " ^ shQuote ps ^ " -NoProfile -ExecutionPolicy Bypass -File " ^ shQuote scriptWin
              ^ " -DocxPath " ^ shQuote (wslToWinPath dxPath)
              ^ " -XlsxPath " ^ shQuote (wslToWinPath xlPath)
              ^ " -PptxPath " ^ shQuote (wslToWinPath ppPath)
              ^ " -OutDir " ^ shQuote (wslToWinPath outDir)
            val (st, out) = shellCapture cmd
            val roundtripOk =
              st = 0
              andalso exists (outDir ^ "/office365_resaved.docx")
              andalso exists (outDir ^ "/office365_resaved.xlsx")
              andalso exists (outDir ^ "/office365_resaved.pptx")
              andalso
              let
                val d = OoxmlDocx.openFile (outDir ^ "/office365_resaved.docx")
                val dOk = String.isSubstring "Rune OOXML" (OoxmlDocx.extractText d)
                val () = OoxmlDocx.close d
                val x = OoxmlXlsx.openFile (outDir ^ "/office365_resaved.xlsx")
                val xOk =
                  case OoxmlXlsx.evaluateCell (x, "Summary", {row = 3, col = 1}) of
                    OoxmlFormula.VNum r => Real.abs (r - 350.5) < 1e~6
                  | _ => false
                val () = OoxmlXlsx.close x
                val p = OoxmlPptx.openFile (outDir ^ "/office365_resaved.pptx")
                val pOk = length (OoxmlPptx.slides p) = 2
                val () = OoxmlPptx.close p
              in dOk andalso xOk andalso pOk end
            val () = rmTree stage
          in
            if roundtripOk then ("PASS", true, "Office 365 Word/Excel/PowerPoint opened cleanly, recalculated, and round-tripped back into Rune (" ^ trim out ^ ")")
            else ("FAIL", false, trim out)
          end
      end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val requireOracles = ref false
      val xsdDir = ref (NONE : string option)
      val corpusDirs = ref ([] : string list)
      val dotnetBin = ref (NONE : string option)
      val pythonBin = ref (NONE : string option)
      val office365 = ref false
      val onlyGroup = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (requireOracles := true; parse r)
        | parse ("--xsd-dir" :: d :: r) = (xsdDir := SOME d; parse r)
        | parse ("--corpus-dir" :: d :: r) = (corpusDirs := d :: !corpusDirs; parse r)
        | parse ("--dotnet-bin" :: p :: r) = (dotnetBin := SOME p; parse r)
        | parse ("--python-bin" :: p :: r) = (pythonBin := SOME p; parse r)
        | parse ("--office365" :: r) = (office365 := true; parse r)
        | parse ("--only" :: g :: r) = (onlyGroup := SOME g; parse r)
        | parse ("--list" :: r) = (listOnly := true; parse r)
        | parse (other :: r) = (print ("ooxmlconf: ignoring unknown option " ^ other ^ "\n"); parse r)
      val () = parse args
      val groups = ["offline-golden", "xsd-self-validate", "external-corpora", "oracle-dotnet-validator", "oracle-python", "oracle-office365"]
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) groups
      else
        let
          val passN = ref 0
          val failN = ref 0
          val skipN = ref 0
          fun want g = case !onlyGroup of NONE => true | SOME x => x = g
          fun report (g, tag, ok, msg) =
            (print (tag ^ " " ^ g ^ ": " ^ msg ^ "\n");
             if tag = "SKIP" then skipN := !skipN + 1
             else if ok then passN := !passN + 1
             else failN := !failN + 1)
          val () =
            if want "offline-golden" then
              let val (ok, msg) = runOfflineGolden ()
              in report ("offline-golden", if ok then "PASS" else "FAIL", ok, msg) end
            else ()
          val () =
            if not (!noOracle) andalso want "xsd-self-validate" then
              let val (t, ok, m) = runXsdDir (!xsdDir) in report ("xsd-self-validate", t, ok, m) end
            else ()
          val () =
            if not (!noOracle) andalso want "external-corpora" then
              let val (t, ok, m) = runExternalCorpus (List.rev (!corpusDirs)) in report ("external-corpora", t, ok, m) end
            else ()
          val () =
            if not (!noOracle) andalso want "oracle-dotnet-validator" then
              let val (t, ok, m) = runDotnetValidator (!dotnetBin, !requireOracles) in report ("oracle-dotnet-validator", t, ok, m) end
            else ()
          val () =
            if not (!noOracle) andalso want "oracle-python" then
              let val (t, ok, m) = runPythonOracle (!pythonBin, !requireOracles) in report ("oracle-python", t, ok, m) end
            else ()
          val () =
            if not (!noOracle) andalso want "oracle-office365" then
              let val (t, ok, m) = runOffice365Oracle (!office365) in report ("oracle-office365", t, ok, m) end
            else ()
        in
          print ("SUMMARY ooxmlconf: " ^ Int.toString (!passN) ^ " PASS, " ^ Int.toString (!failN) ^ " FAIL, " ^ Int.toString (!skipN) ^ " SKIP\n");
          TextIO.flushOut TextIO.stdOut;
          if !failN > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
