(* Profile-aware static validator for PDF 1.7, PDF 2.0, and PDF/A-4 (ISO 19005-4). *)

(* Implements: PDF_VALIDATE *)
structure PdfValidate :> PDF_VALIDATE =
struct
  datatype profile = ProfilePdf1_7 | ProfilePdf2_0 | ProfilePdfA4
  datatype severity = SeverityError | SeverityWarning

  type diagnostic = {
    severity : severity,
    code : string,
    objRef : PdfCos.obj_ref option,
    message : string
  }

  fun sameRef (a : PdfCos.obj_ref, b : PdfCos.obj_ref) : bool =
    #objNum a = #objNum b andalso #gen a = #gen b

  fun validate (prof : profile) (doc : Pdf.document) : diagnostic list =
    let
      val st = PdfDocInternal.finalize doc
      val catRef = Pdf.catalogRef doc
      val diagsRef : diagnostic list ref = ref []

      fun emit (sev : severity, code : string, refOpt : PdfCos.obj_ref option, msg : string) : unit =
        diagsRef := {severity = sev, code = code, objRef = refOpt, message = msg} :: !diagsRef

      fun err (code, refOpt, msg) = emit (SeverityError, code, refOpt, msg)
      fun warn (code, refOpt, msg) = emit (SeverityWarning, code, refOpt, msg)

      (* ---- 1. Version and trailer checks ---- *)

      val ver = Pdf.version doc
      val () =
        case (prof, ver) of
          (ProfilePdf1_7, Pdf.Pdf2_0) =>
            warn ("VERSION-2-0-IN-1-7", NONE, "PDF 2.0 document validated against PDF 1.7 profile")
        | (ProfilePdf2_0, Pdf.Pdf1_7) =>
            err ("VERSION-MISMATCH", NONE, "PDF 2.0 profile requires %PDF-2.0 header")
        | (ProfilePdfA4, Pdf.Pdf1_7) =>
            err ("VERSION-MISMATCH", NONE, "PDF/A-4 requires PDF 2.0 (%PDF-2.0)")
        | _ => ()

      val () =
        case (prof, PdfDocInternal.trailerInfo doc) of
          (ProfilePdf2_0, SOME infoR) =>
            warn ("DEPRECATED-INFO", SOME infoR,
                  "trailer /Info dictionary is deprecated in PDF 2.0; prefer XMP /Metadata")
        | (ProfilePdfA4, SOME infoR) =>
            warn ("DEPRECATED-INFO", SOME infoR,
                  "PDF/A-4 prefers XMP /Metadata over legacy trailer /Info")
        | _ => ()

      (* ---- 2. Catalog and /Pages tree checks ---- *)

      val catDictOpt =
        case PdfCos.lookup (st, catRef) of
          SOME (PdfCos.Dict d) =>
            (case PdfCos.dictGet (d, "Type") of
               SOME (PdfCos.Name "Catalog") => SOME d
             | _ => (err ("INVALID-CATALOG", SOME catRef, "catalog dictionary missing /Type /Catalog"); SOME d))
        | SOME _ => (err ("INVALID-CATALOG", SOME catRef, "catalog object is not a dictionary"); NONE)
        | NONE => (err ("MISSING-CATALOG", SOME catRef, "catalog object missing from store"); NONE)

      val leafPagesRef : (PdfCos.obj_ref * (string * PdfCos.obj) list * (string * PdfCos.obj) list option) list ref =
        ref []

      val () =
        case catDictOpt of
          NONE => ()
        | SOME catDict =>
            (case PdfCos.dictGet (catDict, "Pages") of
               SOME (PdfCos.Ref pagesRootRef) =>
                 (case PdfCos.lookup (st, pagesRootRef) of
                    SOME (PdfCos.Dict prDict) =>
                      let
                        val () =
                          case PdfCos.dictGet (prDict, "Type") of
                            SOME (PdfCos.Name "Pages") => ()
                          | _ => err ("INVALID-PAGES", SOME pagesRootRef, "/Pages root missing /Type /Pages")

                        val declaredRootCount =
                          case PdfCos.dictGet (prDict, "Count") of
                            SOME (PdfCos.Int k) => SOME k
                          | _ => (err ("MISSING-PAGES-COUNT", SOME pagesRootRef, "/Pages root missing integer /Count"); NONE)

                        fun walkPages (visited : PdfCos.obj_ref list, nodeRef : PdfCos.obj_ref,
                                       inhMedia : PdfCos.obj option,
                                       inhRes : (string * PdfCos.obj) list option) : int =
                          if List.exists (fn r => sameRef (r, nodeRef)) visited then (
                            err ("PAGES-CYCLE", SOME nodeRef, "circular reference in /Pages tree");
                            0
                          ) else
                            case PdfCos.lookup (st, nodeRef) of
                              NONE => (
                                err ("DANGLING-PAGE-REF", SOME nodeRef, "missing node in /Pages tree");
                                0
                              )
                            | SOME (PdfCos.Dict nd) =>
                                let
                                  val curMedia =
                                    case PdfCos.dictGet (nd, "MediaBox") of
                                      SOME m => SOME m
                                    | NONE => inhMedia
                                  val curRes =
                                    case PdfCos.dictGet (nd, "Resources") of
                                      SOME rObj =>
                                        (case PdfCos.resolve (st, rObj) of
                                           PdfCos.Dict rd => SOME rd
                                         | _ => inhRes)
                                    | NONE => inhRes
                                  val ty =
                                    case PdfCos.dictGet (nd, "Type") of
                                      SOME (PdfCos.Name s) => SOME s
                                    | _ => NONE
                                in
                                  case ty of
                                    SOME "Pages" =>
                                      (case PdfCos.dictGet (nd, "Kids") of
                                         SOME kObj =>
                                           (case PdfCos.resolve (st, kObj) of
                                              PdfCos.Array arr =>
                                                Vector.foldl (fn (el, acc) =>
                                                  case el of
                                                    PdfCos.Ref kr =>
                                                      acc + walkPages (nodeRef :: visited, kr, curMedia, curRes)
                                                  | _ => (
                                                      err ("INVALID-KIDS-ENTRY", SOME nodeRef,
                                                           "/Kids entry is not an indirect reference");
                                                      acc
                                                    )) 0 arr
                                            | _ => (err ("INVALID-KIDS", SOME nodeRef, "/Pages /Kids is not an array"); 0))
                                       | NONE => (err ("MISSING-KIDS", SOME nodeRef, "/Pages node missing /Kids"); 0))
                                  | SOME "Page" =>
                                      let
                                        val () =
                                          case curMedia of
                                            NONE =>
                                              err ("MISSING-MEDIABOX", SOME nodeRef,
                                                   "page missing required /MediaBox")
                                          | SOME mbObj =>
                                              (case PdfPageInternal.objToBox (st, mbObj) of
                                                 NONE =>
                                                   err ("INVALID-MEDIABOX", SOME nodeRef,
                                                        "page /MediaBox is not a valid 4-number rectangle")
                                               | SOME {llx, lly, urx, ury} =>
                                                   if urx <= llx orelse ury <= lly then
                                                     err ("INVALID-MEDIABOX", SOME nodeRef,
                                                          "page /MediaBox has non-positive width or height")
                                                   else ())
                                        val () =
                                          case PdfCos.dictGet (nd, "Rotate") of
                                            NONE => ()
                                          | SOME rObj =>
                                              (case PdfCos.resolve (st, rObj) of
                                                 PdfCos.Int deg =>
                                                   if deg mod 90 <> 0 then
                                                     err ("INVALID-ROTATE", SOME nodeRef,
                                                          "page /Rotate must be a multiple of 90 degrees")
                                                   else ()
                                               | _ =>
                                                   err ("INVALID-ROTATE", SOME nodeRef,
                                                        "page /Rotate must be an integer"))
                                        val () =
                                          case (prof, curRes) of
                                            (ProfilePdf2_0, SOME rd) =>
                                              (case PdfCos.dictGet (rd, "ProcSet") of
                                                 SOME _ =>
                                                   warn ("DEPRECATED-PROCSET", SOME nodeRef,
                                                         "/ProcSet in page /Resources is deprecated in PDF 2.0")
                                               | NONE => ())
                                          | _ => ()
                                        val () = leafPagesRef := (nodeRef, nd, curRes) :: !leafPagesRef
                                      in
                                        1
                                      end
                                  | _ => (
                                      err ("INVALID-PAGES-NODE", SOME nodeRef,
                                           "node in /Pages tree missing /Type /Pages or /Page");
                                      0
                                    )
                                end
                            | SOME _ => (
                                err ("INVALID-PAGES-NODE", SOME nodeRef, "/Pages tree node is not a dictionary");
                                0
                              )

                        val actualCount = walkPages ([], pagesRootRef, NONE, NONE)
                      in
                        case declaredRootCount of
                          SOME c =>
                            if c <> actualCount then
                              err ("PAGES-COUNT-MISMATCH", SOME pagesRootRef,
                                   "/Pages /Count (" ^ PdfLex.formatInt c
                                   ^ ") disagrees with actual page count (" ^ PdfLex.formatInt actualCount ^ ")")
                            else ()
                        | NONE => ()
                      end
                  | _ => err ("MISSING-PAGES", SOME pagesRootRef, "/Pages root object missing or not a dictionary"))
             | _ => err ("MISSING-PAGES", SOME catRef, "catalog missing /Pages indirect reference"))

      (* ---- 3. Reachable graph scan: dangling references, /Encrypt, PDF/A-4 forbidden filters ---- *)

      val visitedScanRef : unit PdfCmap.imap ref = ref PdfCmap.E
      val danglingSeenRef : unit PdfCmap.imap ref = ref PdfCmap.E

      fun checkStreamFilters (ownerRef : PdfCos.obj_ref, dict : (string * PdfCos.obj) list) : unit =
        let
          fun checkFilterName nm =
            if prof = ProfilePdfA4 andalso (nm = "LZWDecode" orelse nm = "LZW") then
              err ("PDFA-FORBIDDEN-FILTER", SOME ownerRef,
                   "LZWDecode filter is forbidden in PDF/A-4")
            else if nm = "Crypt" then
              (case PdfCos.dictGet (dict, "DecodeParms") of
                 SOME dpRaw =>
                   (case PdfCos.resolve (st, dpRaw) of
                      PdfCos.Dict dp =>
                        (case PdfCos.dictGet (dp, "Name") of
                           SOME (PdfCos.Name "Identity") => ()
                         | NONE => ()
                         | _ =>
                             if prof = ProfilePdfA4 then
                               err ("PDFA-ENCRYPT-DISALLOWED", SOME ownerRef,
                                    "encryption (/Crypt) is forbidden in PDF/A-4")
                             else ())
                    | _ => ())
               | NONE => ())
            else ()
        in
          case PdfCos.dictGet (dict, "Filter") of
            NONE => ()
          | SOME fRaw =>
              (case PdfCos.resolve (st, fRaw) of
                 PdfCos.Name nm => checkFilterName nm
               | PdfCos.Array arr =>
                   Vector.app (fn el =>
                     case PdfCos.resolve (st, el) of
                       PdfCos.Name nm => checkFilterName nm
                     | _ => ()) arr
               | _ => ())
        end

      fun scanObj (ownerRef : PdfCos.obj_ref, ob : PdfCos.obj) : unit =
        case ob of
          PdfCos.Ref r => scanRef (ownerRef, r)
        | PdfCos.Array arr => Vector.app (fn el => scanObj (ownerRef, el)) arr
        | PdfCos.Dict entries => (
            (case PdfCos.dictGet (entries, "Encrypt") of
               SOME PdfCos.Null => ()
             | SOME _ =>
                 if prof = ProfilePdfA4 then
                   err ("PDFA-ENCRYPT-DISALLOWED", SOME ownerRef,
                        "encryption (/Encrypt) is forbidden in PDF/A-4")
                 else ()
             | NONE => ());
            List.app (fn (_, v) => scanObj (ownerRef, v)) entries
          )
        | PdfCos.Stream {dict, ...} => (
            checkStreamFilters (ownerRef, dict);
            List.app (fn (_, v) => scanObj (ownerRef, v)) dict
          )
        | _ => ()

      and scanRef (ownerRef : PdfCos.obj_ref, r : PdfCos.obj_ref) : unit =
        case PdfCos.lookup (st, r) of
          NONE =>
            (case PdfCmap.imapFind (!danglingSeenRef, #objNum r) of
               SOME () => ()
             | NONE => (
                 danglingSeenRef := PdfCmap.imapInsert (!danglingSeenRef, #objNum r, ());
                 err ("DANGLING-REF", SOME ownerRef,
                      "dangling indirect reference to missing object "
                      ^ PdfLex.formatInt (#objNum r) ^ " " ^ PdfLex.formatInt (#gen r) ^ " R")
               ))
        | SOME target =>
            (case PdfCmap.imapFind (!visitedScanRef, #objNum r) of
               SOME () => ()
             | NONE => (
                 visitedScanRef := PdfCmap.imapInsert (!visitedScanRef, #objNum r, ());
                 scanObj (r, target)
               ))

      val () = scanRef (catRef, catRef)
      val () =
        case PdfDocInternal.trailerInfo doc of
          SOME ir => scanRef (ir, ir)
        | NONE => ()

      (* ---- 4. PDF/A-4 (ISO 19005-4) compliance checks ---- *)

      val () =
        if prof <> ProfilePdfA4 then ()
        else
          let
            val catDict = case catDictOpt of SOME d => d | NONE => []

            (* 4a. Uncompressed XMP /Metadata with pdfaid:part = 4 *)
            val () =
              case PdfCos.dictGet (catDict, "Metadata") of
                NONE =>
                  err ("PDFA-MISSING-METADATA", SOME catRef,
                       "PDF/A-4 requires an uncompressed XMP /Metadata stream on /Catalog")
              | SOME mObj =>
                  let val mRefOpt = case mObj of PdfCos.Ref r => SOME r | _ => SOME catRef
                  in
                    case PdfCos.resolve (st, mObj) of
                      PdfCos.Stream {dict, rawData} => (
                        (case PdfCos.dictGet (dict, "Filter") of
                           NONE => ()
                         | SOME PdfCos.Null => ()
                         | SOME _ =>
                             err ("PDFA-COMPRESSED-METADATA", mRefOpt,
                                  "PDF/A-4 /Metadata stream must not be compressed (/Filter disallowed)"));
                        let
                          val bytes =
                            PdfFilter.decodeStream PdfFilter.defaultLimits (st, dict, rawData)
                            handle PdfCos.PdfError _ => rawData
                          val xmpOpt = (SOME (PdfXmp.parseXmpPacket bytes)) handle PdfCos.PdfError _ => NONE
                        in
                          case xmpOpt of
                            NONE =>
                              err ("PDFA-INVALID-METADATA", mRefOpt,
                                   "PDF/A-4 /Metadata stream is not a valid XMP XML packet")
                          | SOME info =>
                              (case #pdfaPart info of
                                 SOME (4, _) => ()
                               | _ =>
                                   err ("PDFA-MISSING-PDFAID", mRefOpt,
                                        "PDF/A-4 XMP /Metadata must declare pdfaid:part = 4"))
                        end
                      )
                    | _ =>
                        err ("PDFA-INVALID-METADATA", mRefOpt,
                             "/Metadata entry on /Catalog is not a stream")
                  end

            (* 4b. /OutputIntents with valid ICC profile(s) *)
            val intentSpacesRef : Icc.color_space list ref = ref []
            val () =
              case PdfCos.dictGet (catDict, "OutputIntents") of
                NONE =>
                  err ("PDFA-MISSING-OUTPUT-INTENT", SOME catRef,
                       "PDF/A-4 requires /OutputIntents with a valid /DestOutputProfile ICC profile")
              | SOME oiRaw =>
                  (case PdfCos.resolve (st, oiRaw) of
                     PdfCos.Array arr =>
                       let
                         val validCountRef = ref 0
                         val () =
                           Vector.app (fn el =>
                             let val rOpt = case el of PdfCos.Ref r => SOME r | _ => SOME catRef
                             in
                               case PdfCos.resolve (st, el) of
                                 PdfCos.Dict oid =>
                                   (case PdfCos.dictGet (oid, "DestOutputProfile") of
                                      SOME pObj =>
                                        (case PdfCos.resolve (st, pObj) of
                                           PdfCos.Stream {dict = pd, rawData = pr} =>
                                             let
                                               val rawIcc =
                                                 PdfFilter.decodeStream PdfFilter.defaultLimits (st, pd, pr)
                                                 handle PdfCos.PdfError _ => Word8Vector.fromList []
                                             in
                                               case Icc.validate rawIcc of
                                                 Icc.Valid profObj => (
                                                   validCountRef := !validCountRef + 1;
                                                   intentSpacesRef := Icc.dataSpace profObj :: !intentSpacesRef
                                                 )
                                               | Icc.Invalid {message, ...} =>
                                                   err ("PDFA-INVALID-OUTPUT-PROFILE", rOpt,
                                                        "invalid ICC profile in /OutputIntent: " ^ message)
                                             end
                                         | _ =>
                                             err ("PDFA-INVALID-OUTPUT-PROFILE", rOpt,
                                                  "/DestOutputProfile is not a stream"))
                                    | NONE =>
                                        err ("PDFA-MISSING-OUTPUT-PROFILE", rOpt,
                                             "/OutputIntent missing /DestOutputProfile"))
                               | _ => ()
                             end) arr
                       in
                         if !validCountRef = 0 then
                           err ("PDFA-MISSING-OUTPUT-INTENT", SOME catRef,
                                "PDF/A-4 requires at least one valid ICC /OutputIntent")
                         else ()
                       end
                   | _ =>
                       err ("PDFA-MISSING-OUTPUT-INTENT", SOME catRef,
                            "/OutputIntents must be an array"))

            val hasRgbIntent  = List.exists (fn s => s = Icc.Rgb) (!intentSpacesRef)
            val hasCmykIntent = List.exists (fn s => s = Icc.Cmyk) (!intentSpacesRef)
            val hasAnyIntent  = not (List.null (!intentSpacesRef))

            (* 4c. Font embedding check across all pages and Form XObjects *)
            val checkedFontsRef : unit PdfCmap.imap ref = ref PdfCmap.E
            val checkedFormsRef : unit PdfCmap.imap ref = ref PdfCmap.E
            val checkedImgsRef  : unit PdfCmap.imap ref = ref PdfCmap.E

            fun hasEmbeddedFontFile (descObj : PdfCos.obj) : bool =
              case PdfCos.resolve (st, descObj) of
                PdfCos.Dict dd =>
                  let
                    fun isStm key =
                      case PdfCos.dictGet (dd, key) of
                        SOME v =>
                          (case PdfCos.resolve (st, v) of
                             PdfCos.Stream _ => true
                           | _ => false)
                      | NONE => false
                  in
                    isStm "FontFile" orelse isStm "FontFile2" orelse isStm "FontFile3"
                  end
              | _ => false

            fun checkFont (ownerRef : PdfCos.obj_ref, fName : string, fObj : PdfCos.obj) : unit =
              let
                val checkTarget =
                  case fObj of
                    PdfCos.Ref r =>
                      (case PdfCmap.imapFind (!checkedFontsRef, #objNum r) of
                         SOME () => NONE
                       | NONE => (checkedFontsRef := PdfCmap.imapInsert (!checkedFontsRef, #objNum r, ());
                                  SOME (SOME r, PdfCos.resolve (st, fObj))))
                  | _ => SOME (SOME ownerRef, PdfCos.resolve (st, fObj))
              in
                case checkTarget of
                  NONE => ()
                | SOME (rOpt, PdfCos.Dict fd) =>
                    (case PdfCos.dictGet (fd, "Subtype") of
                       SOME (PdfCos.Name "Type3") => () (* Type3 glyph procs are inline *)
                     | SOME (PdfCos.Name "Type0") =>
                         let
                           val ok =
                             case PdfCos.dictGet (fd, "DescendantFonts") of
                               SOME dfObj =>
                                 (case PdfCos.resolve (st, dfObj) of
                                    PdfCos.Array arr =>
                                      Vector.length arr >= 1 andalso
                                      (case PdfCos.resolve (st, Vector.sub (arr, 0)) of
                                         PdfCos.Dict cidd =>
                                           (case PdfCos.dictGet (cidd, "FontDescriptor") of
                                              SOME desc => hasEmbeddedFontFile desc
                                            | NONE => false)
                                       | _ => false)
                                  | _ => false)
                             | NONE => false
                         in
                           if not ok then
                             err ("PDFA-FONT-NOT-EMBEDDED", rOpt,
                                  "Type0 font /" ^ fName ^ " must have an embedded descendant font program for PDF/A-4")
                           else ()
                         end
                     | _ =>
                         let
                           val ok =
                             case PdfCos.dictGet (fd, "FontDescriptor") of
                               SOME desc => hasEmbeddedFontFile desc
                             | NONE => false
                         in
                           if not ok then
                             err ("PDFA-FONT-NOT-EMBEDDED", rOpt,
                                  "font /" ^ fName ^ " is not embedded (PDF/A-4 requires all fonts embedded)")
                           else ()
                         end)
                | SOME _ => ()
              end

            fun checkDeviceColorName (ownerRef : PdfCos.obj_ref, csName : string) : unit =
              case csName of
                "DeviceRGB" =>
                  if not hasRgbIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceRGB used without an RGB ICC /OutputIntent in PDF/A-4")
                  else ()
              | "DeviceCMYK" =>
                  if not hasCmykIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceCMYK used without a CMYK ICC /OutputIntent in PDF/A-4")
                  else ()
              | "DeviceGray" =>
                  if not hasAnyIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceGray used without an ICC /OutputIntent in PDF/A-4")
                  else ()
              | _ => ()

            fun checkContentColors (ownerRef : PdfCos.obj_ref, rawContent : Word8Vector.vector) : unit =
              let
                val ops = (PdfContent.parse rawContent) handle PdfCos.PdfError _ => []
                val usedRgbRef  = ref false
                val usedCmykRef = ref false
                val usedGrayRef = ref false
                val () =
                  List.app (fn opC =>
                    case opC of
                      PdfContent.SetFillRgb _ => usedRgbRef := true
                    | PdfContent.SetStrokeRgb _ => usedRgbRef := true
                    | PdfContent.SetFillCmyk _ => usedCmykRef := true
                    | PdfContent.SetStrokeCmyk _ => usedCmykRef := true
                    | PdfContent.SetFillGray _ => usedGrayRef := true
                    | PdfContent.SetStrokeGray _ => usedGrayRef := true
                    | PdfContent.SetFillColorSpace s =>
                        (if s = "DeviceRGB" then usedRgbRef := true
                         else if s = "DeviceCMYK" then usedCmykRef := true
                         else if s = "DeviceGray" then usedGrayRef := true else ())
                    | PdfContent.SetStrokeColorSpace s =>
                        (if s = "DeviceRGB" then usedRgbRef := true
                         else if s = "DeviceCMYK" then usedCmykRef := true
                         else if s = "DeviceGray" then usedGrayRef := true else ())
                    | _ => ()) ops
              in
                if !usedRgbRef then checkDeviceColorName (ownerRef, "DeviceRGB") else ();
                if !usedCmykRef then checkDeviceColorName (ownerRef, "DeviceCMYK") else ();
                if !usedGrayRef then checkDeviceColorName (ownerRef, "DeviceGray") else ()
              end

            fun checkResources (ownerRef : PdfCos.obj_ref, rd : (string * PdfCos.obj) list) : unit =
              let
                val () =
                  case PdfCos.dictGet (rd, "Font") of
                    SOME fObj =>
                      (case PdfCos.resolve (st, fObj) of
                         PdfCos.Dict fd => List.app (fn (nm, v) => checkFont (ownerRef, nm, v)) fd
                       | _ => ())
                  | NONE => ()
                val () =
                  case PdfCos.dictGet (rd, "XObject") of
                    SOME xObj =>
                      (case PdfCos.resolve (st, xObj) of
                         PdfCos.Dict xd =>
                           List.app (fn (_, v) =>
                             let val rOpt = case v of PdfCos.Ref r => SOME r | _ => NONE
                             in
                               case PdfCos.resolve (st, v) of
                                 PdfCos.Stream {dict = xDict, rawData = xRaw} =>
                                   (case PdfCos.dictGet (xDict, "Subtype") of
                                      SOME (PdfCos.Name "Image") =>
                                        let
                                          val already =
                                            case rOpt of
                                              SOME r => Option.isSome (PdfCmap.imapFind (!checkedImgsRef, #objNum r))
                                            | NONE => false
                                        in
                                          if already then ()
                                          else (
                                            (case rOpt of
                                               SOME r => checkedImgsRef := PdfCmap.imapInsert (!checkedImgsRef, #objNum r, ())
                                             | NONE => ());
                                            case PdfCos.dictGet (xDict, "ColorSpace") of
                                              SOME csObj =>
                                                (case PdfCos.resolve (st, csObj) of
                                                   PdfCos.Name nm => checkDeviceColorName (getOpt (rOpt, ownerRef), nm)
                                                 | _ => ())
                                            | NONE => ()
                                          )
                                        end
                                    | SOME (PdfCos.Name "Form") =>
                                        let
                                          val already =
                                            case rOpt of
                                              SOME r => Option.isSome (PdfCmap.imapFind (!checkedFormsRef, #objNum r))
                                            | NONE => false
                                        in
                                          if already then ()
                                          else (
                                            (case rOpt of
                                               SOME r => checkedFormsRef := PdfCmap.imapInsert (!checkedFormsRef, #objNum r, ())
                                             | NONE => ());
                                            (case PdfCos.dictGet (xDict, "Resources") of
                                               SOME fr =>
                                                 (case PdfCos.resolve (st, fr) of
                                                    PdfCos.Dict frd => checkResources (getOpt (rOpt, ownerRef), frd)
                                                  | _ => ())
                                             | NONE => ());
                                            let
                                              val dec =
                                                PdfFilter.decodeStream PdfFilter.defaultLimits (st, xDict, xRaw)
                                                handle PdfCos.PdfError _ => Word8Vector.fromList []
                                            in
                                              checkContentColors (getOpt (rOpt, ownerRef), dec)
                                            end
                                          )
                                        end
                                    | _ => ())
                               | _ => ()
                             end) xd
                       | _ => ())
                  | NONE => ()
              in
                ()
              end

            val () =
              List.app (fn (pRef, pDict, resOpt) => (
                (case resOpt of SOME rd => checkResources (pRef, rd) | NONE => ());
                let
                  val rawContent =
                    case PdfCos.dictGet (pDict, "Contents") of
                      NONE => Word8Vector.fromList []
                    | SOME cObj =>
                        (case PdfCos.resolve (st, cObj) of
                           PdfCos.Stream {dict = cd, rawData = cr} =>
                             (PdfFilter.decodeStream PdfFilter.defaultLimits (st, cd, cr)
                              handle PdfCos.PdfError _ => Word8Vector.fromList [])
                         | PdfCos.Array arr =>
                             Word8Vector.concat (Vector.foldr (fn (el, acc) =>
                               case PdfCos.resolve (st, el) of
                                 PdfCos.Stream {dict = cd, rawData = cr} =>
                                   ((PdfFilter.decodeStream PdfFilter.defaultLimits (st, cd, cr)
                                     handle PdfCos.PdfError _ => Word8Vector.fromList [])
                                    :: Byte.stringToBytes " " :: acc)
                               | _ => acc) [] arr)
                         | _ => Word8Vector.fromList [])
                in
                  checkContentColors (pRef, rawContent)
                end
              )) (List.rev (!leafPagesRef))
          in
            ()
          end
    in
      List.rev (!diagsRef)
    end

  fun isValid (prof : profile) (doc : Pdf.document) : bool =
    not (List.exists (fn d => #severity d = SeverityError) (validate prof doc))
end
