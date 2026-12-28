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

  fun validate (prof : profile) (doc : Pdf.document) : diagnostic list =
    let
      val st = PdfDocInternal.finalize doc
      val catRef = Pdf.catalogRef doc
      val diagsRef : diagnostic list ref = ref []

      fun emit (sev : severity, code : string, refOpt : PdfCos.obj_ref option, msg : string) : unit =
        diagsRef := {severity = sev, code = code, objRef = refOpt, message = msg} :: !diagsRef

      fun err (code, refOpt, msg) = emit (SeverityError, code, refOpt, msg)
      fun warn (code, refOpt, msg) = emit (SeverityWarning, code, refOpt, msg)

      val cyclicWarnedRef : IntSet.set ref = ref IntSet.empty

      fun safeResolve (ownerOpt : PdfCos.obj_ref option, ob : PdfCos.obj) : PdfCos.obj =
        PdfCos.resolve (st, ob)
        handle PdfCos.PdfError {code = PdfCos.CyclicReference, message, ...} => (
          (case ob of
             PdfCos.Ref r =>
               if IntSet.member (!cyclicWarnedRef, #objNum r) then ()
               else (
                 cyclicWarnedRef := IntSet.add (!cyclicWarnedRef, #objNum r);
                 err ("CYCLIC-REF", ownerOpt, message)
               )
           | _ => err ("CYCLIC-REF", ownerOpt, message));
          PdfCos.Null
        )

      fun safeObjToBox (ownerOpt : PdfCos.obj_ref option, ob : PdfCos.obj) : PdfPage.box option =
        PdfPageInternal.objToBox (st, ob)
        handle PdfCos.PdfError {code = PdfCos.CyclicReference, message, ...} => (
          err ("CYCLIC-REF", ownerOpt, message);
          NONE
        )

      fun mergeRes (ownerOpt : PdfCos.obj_ref option,
                    parentOpt : (string * PdfCos.obj) list option,
                    childOpt : (string * PdfCos.obj) list option) : (string * PdfCos.obj) list option =
        case (parentOpt, childOpt) of
          (NONE, NONE) => NONE
        | (SOME p, NONE) => SOME p
        | (NONE, SOME c) => SOME c
        | (SOME p, SOME c) =>
            let
              fun mergeSub (k, childVal, acc) =
                case (PdfCos.dictGet (acc, k), safeResolve (ownerOpt, childVal)) of
                  (SOME parentVal, PdfCos.Dict cd) =>
                    (case safeResolve (ownerOpt, parentVal) of
                       PdfCos.Dict pd =>
                         let
                           val mergedSub =
                             List.foldl (fn ((sk, sv), d) => PdfCos.dictSet (d, sk, sv)) pd cd
                         in
                           PdfCos.dictSet (acc, k, PdfCos.Dict mergedSub)
                         end
                     | _ => PdfCos.dictSet (acc, k, childVal))
                | _ => PdfCos.dictSet (acc, k, childVal)
            in
              SOME (List.foldl (fn ((k, v), acc) => mergeSub (k, v, acc)) p c)
            end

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

                        val seenInternalPagesRef : IntSet.set ref = ref IntSet.empty
                        val visitsRef = ref 0
                        val maxPagesDepth = 64
                        val maxPagesVisits = 100000

                        fun walkPages (visited : IntSet.set, depth : int, nodeRef : PdfCos.obj_ref,
                                       inhMedia : PdfCos.obj option,
                                       inhRes : (string * PdfCos.obj) list option) : int =
                          if IntSet.member (visited, #objNum nodeRef) then (
                            err ("PAGES-CYCLE", SOME nodeRef, "circular reference in /Pages tree");
                            0
                          ) else if depth > maxPagesDepth then (
                            err ("PAGES-CYCLE", SOME nodeRef, "/Pages tree depth exceeded maximum limit");
                            0
                          ) else if !visitsRef >= maxPagesVisits then (
                            err ("PAGES-LIMIT", SOME nodeRef, "/Pages tree traversal exceeded maximum node limit");
                            0
                          ) else
                            let
                              val () = visitsRef := !visitsRef + 1
                              val visited' = IntSet.add (visited, #objNum nodeRef)
                            in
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
                                    val ownRes =
                                      case PdfCos.dictGet (nd, "Resources") of
                                        SOME rObj =>
                                          (case safeResolve (SOME nodeRef, rObj) of
                                             PdfCos.Dict rd => SOME rd
                                           | _ => NONE)
                                      | NONE => NONE
                                    val curRes = mergeRes (SOME nodeRef, inhRes, ownRes)
                                    val ty =
                                      case PdfCos.dictGet (nd, "Type") of
                                        SOME v => PdfCos.asName (safeResolve (SOME nodeRef, v))
                                      | NONE => NONE
                                  in
                                    case ty of
                                      SOME "Pages" =>
                                        if IntSet.member (!seenInternalPagesRef, #objNum nodeRef) then (
                                          err ("PAGES-CYCLE", SOME nodeRef,
                                               "duplicate /Pages node in page tree (non-tree DAG)");
                                          0
                                        ) else (
                                          seenInternalPagesRef := IntSet.add (!seenInternalPagesRef, #objNum nodeRef);
                                          case PdfCos.dictGet (nd, "Kids") of
                                            SOME kObj =>
                                              (case safeResolve (SOME nodeRef, kObj) of
                                                 PdfCos.Array arr =>
                                                   Vector.foldl (fn (el, acc) =>
                                                     case el of
                                                       PdfCos.Ref kr =>
                                                         acc + walkPages (visited', depth + 1, kr, curMedia, curRes)
                                                     | _ => (
                                                         err ("INVALID-KIDS-ENTRY", SOME nodeRef,
                                                              "/Kids entry is not an indirect reference");
                                                         acc
                                                       )) 0 arr
                                               | _ => (err ("INVALID-KIDS", SOME nodeRef, "/Pages /Kids is not an array"); 0))
                                          | NONE => (err ("MISSING-KIDS", SOME nodeRef, "/Pages node missing /Kids"); 0)
                                        )
                                    | SOME "Page" =>
                                        let
                                          val () =
                                            case curMedia of
                                              NONE =>
                                                err ("MISSING-MEDIABOX", SOME nodeRef,
                                                     "page missing required /MediaBox")
                                            | SOME mbObj =>
                                                (case safeObjToBox (SOME nodeRef, mbObj) of
                                                   NONE =>
                                                     err ("INVALID-MEDIABOX", SOME nodeRef,
                                                          "page /MediaBox is not a valid 4-number rectangle")
                                                 | SOME {llx, lly, urx, ury} =>
                                                     if not (Real.isFinite llx andalso Real.isFinite lly
                                                             andalso Real.isFinite urx andalso Real.isFinite ury)
                                                        orelse not (urx > llx andalso ury > lly)
                                                     then
                                                       err ("INVALID-MEDIABOX", SOME nodeRef,
                                                            "page /MediaBox has non-positive or non-finite dimensions")
                                                     else ())
                                          val () =
                                            case PdfCos.dictGet (nd, "Rotate") of
                                              NONE => ()
                                            | SOME rObj =>
                                                (case safeResolve (SOME nodeRef, rObj) of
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
                            end

                        val actualCount = walkPages (IntSet.empty, 0, pagesRootRef, NONE, NONE)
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

      val visitedScanRef : IntSet.set ref = ref IntSet.empty
      val danglingSeenRef : IntSet.set ref = ref IntSet.empty
      val scanWorklistRef : (PdfCos.obj_ref * PdfCos.obj) list ref = ref []

      fun checkCryptParm (ownerRef : PdfCos.obj_ref, dpOpt : (string * PdfCos.obj) list option) : unit =
        case dpOpt of
          NONE => ()
        | SOME dp =>
            (case PdfCos.dictGet (dp, "Name") of
               NONE => ()
             | SOME nmRaw =>
                 (case safeResolve (SOME ownerRef, nmRaw) of
                    PdfCos.Null => ()
                  | PdfCos.Name "Identity" => ()
                  | _ =>
                      if prof = ProfilePdfA4 then
                        err ("PDFA-ENCRYPT-DISALLOWED", SOME ownerRef,
                             "encryption (/Crypt) is forbidden in PDF/A-4")
                      else ()))

      fun checkStreamFilters (ownerRef : PdfCos.obj_ref, dict : (string * PdfCos.obj) list) : unit =
        let
          val filterNames : string list =
            case PdfCos.dictGet (dict, "Filter") of
              NONE => []
            | SOME fRaw =>
                (case safeResolve (SOME ownerRef, fRaw) of
                   PdfCos.Name nm => [nm]
                 | PdfCos.Array arr =>
                     Vector.foldr (fn (el, acc) =>
                       case safeResolve (SOME ownerRef, el) of
                         PdfCos.Name nm => nm :: acc
                       | _ => acc) [] arr
                 | _ => [])
          val parmsOptVec : (string * PdfCos.obj) list option vector =
            case PdfCos.dictGet (dict, "DecodeParms") of
              NONE => Vector.fromList []
            | SOME dpRaw =>
                (case safeResolve (SOME ownerRef, dpRaw) of
                   PdfCos.Dict dp => Vector.fromList [SOME dp]
                 | PdfCos.Array darr =>
                     Vector.map (fn el =>
                       case safeResolve (SOME ownerRef, el) of
                         PdfCos.Dict dp => SOME dp
                       | _ => NONE) darr
                 | _ => Vector.fromList [])
          fun parmForIdx idx =
            if idx < Vector.length parmsOptVec then Vector.sub (parmsOptVec, idx)
            else if Vector.length parmsOptVec = 1 then Vector.sub (parmsOptVec, 0)
            else NONE
          fun checkIdx (_, []) = ()
            | checkIdx (idx, nm :: rest) = (
                if prof = ProfilePdfA4 andalso (nm = "LZWDecode" orelse nm = "LZW") then
                  err ("PDFA-FORBIDDEN-FILTER", SOME ownerRef,
                       "LZWDecode filter is forbidden in PDF/A-4")
                else if nm = "Crypt" then
                  checkCryptParm (ownerRef, parmForIdx idx)
                else ();
                checkIdx (idx + 1, rest)
              )
        in
          checkIdx (0, filterNames)
        end

      fun enqueueScanRef (ownerRef : PdfCos.obj_ref, r : PdfCos.obj_ref) : unit =
        case PdfCos.lookup (st, r) of
          NONE =>
            if IntSet.member (!danglingSeenRef, #objNum r) then ()
            else (
              danglingSeenRef := IntSet.add (!danglingSeenRef, #objNum r);
              err ("DANGLING-REF", SOME ownerRef,
                   "dangling indirect reference to missing object "
                   ^ PdfLex.formatInt (#objNum r) ^ " " ^ PdfLex.formatInt (#gen r) ^ " R")
            )
        | SOME target =>
            if IntSet.member (!visitedScanRef, #objNum r) then ()
            else (
              visitedScanRef := IntSet.add (!visitedScanRef, #objNum r);
              scanWorklistRef := (r, target) :: !scanWorklistRef
            )

      fun scanDirect (ownerRef : PdfCos.obj_ref, ob : PdfCos.obj) : unit =
        case ob of
          PdfCos.Ref r => enqueueScanRef (ownerRef, r)
        | PdfCos.Array arr => Vector.app (fn el => scanDirect (ownerRef, el)) arr
        | PdfCos.Dict entries => (
            (case PdfCos.dictGet (entries, "Encrypt") of
               SOME PdfCos.Null => ()
             | SOME _ =>
                 if prof = ProfilePdfA4 then
                   err ("PDFA-ENCRYPT-DISALLOWED", SOME ownerRef,
                        "encryption (/Encrypt) is forbidden in PDF/A-4")
                 else ()
             | NONE => ());
            List.app (fn (_, v) => scanDirect (ownerRef, v)) entries
          )
        | PdfCos.Stream {dict, ...} => (
            checkStreamFilters (ownerRef, dict);
            List.app (fn (_, v) => scanDirect (ownerRef, v)) dict
          )
        | _ => ()

      fun drainScan () =
        case !scanWorklistRef of
          [] => ()
        | (r, target) :: rest => (
            scanWorklistRef := rest;
            scanDirect (r, target);
            drainScan ()
          )

      val () = enqueueScanRef (catRef, catRef)
      val () =
        case PdfDocInternal.trailerInfo doc of
          SOME ir => enqueueScanRef (ir, ir)
        | NONE => ()
      val () = drainScan ()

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
                    case safeResolve (mRefOpt, mObj) of
                      PdfCos.Stream {dict, rawData} => (
                        (case PdfCos.dictGet (dict, "Filter") of
                           NONE => ()
                         | SOME fObj =>
                             (case safeResolve (mRefOpt, fObj) of
                                PdfCos.Null => ()
                              | _ =>
                                  err ("PDFA-COMPRESSED-METADATA", mRefOpt,
                                       "PDF/A-4 /Metadata stream must not be compressed (/Filter disallowed)")));
                        let
                          val bytes =
                            PdfFilter.decodeStream PdfFilter.defaultLimits (st, dict, rawData)
                            handle PdfCos.PdfError _ => rawData
                          val xmpOpt = (SOME (PdfXmpCore.parseXmpPacket bytes)) handle PdfCos.PdfError _ => NONE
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
                  (case safeResolve (SOME catRef, oiRaw) of
                     PdfCos.Array arr =>
                       let
                         val validCountRef = ref 0
                         val () =
                           Vector.app (fn el =>
                             let val rOpt = case el of PdfCos.Ref r => SOME r | _ => SOME catRef
                             in
                               case safeResolve (rOpt, el) of
                                 PdfCos.Dict oid =>
                                   (case PdfCos.dictGet (oid, "DestOutputProfile") of
                                      SOME pObj =>
                                        (case safeResolve (rOpt, pObj) of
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
            val checkedFontsRef : IntSet.set ref = ref IntSet.empty
            val checkedFormsRef : IntSet.set ref = ref IntSet.empty
            val checkedImgsRef  : IntSet.set ref = ref IntSet.empty
            val contentStreamCacheRef : Word8Vector.vector IntMap.map ref = ref IntMap.empty

            fun hasEmbeddedFontFile (ownerOpt : PdfCos.obj_ref option, descObj : PdfCos.obj) : bool =
              case safeResolve (ownerOpt, descObj) of
                PdfCos.Dict dd =>
                  let
                    fun isStm key =
                      case PdfCos.dictGet (dd, key) of
                        SOME v =>
                          (case safeResolve (ownerOpt, v) of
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
                      if IntSet.member (!checkedFontsRef, #objNum r) then NONE
                      else (checkedFontsRef := IntSet.add (!checkedFontsRef, #objNum r);
                            SOME (SOME r, safeResolve (SOME r, fObj)))
                  | _ => SOME (SOME ownerRef, safeResolve (SOME ownerRef, fObj))
              in
                case checkTarget of
                  NONE => ()
                | SOME (rOpt, PdfCos.Dict fd) =>
                    let
                      val subOpt =
                        case PdfCos.dictGet (fd, "Subtype") of
                          SOME sv => PdfCos.asName (safeResolve (rOpt, sv))
                        | NONE => NONE
                    in
                      case subOpt of
                        SOME "Type3" => () (* Type3 glyph procs are inline *)
                      | SOME "Type0" =>
                          let
                            val ok =
                              case PdfCos.dictGet (fd, "DescendantFonts") of
                                SOME dfObj =>
                                  (case safeResolve (rOpt, dfObj) of
                                     PdfCos.Array arr =>
                                       Vector.length arr >= 1 andalso
                                       (case safeResolve (rOpt, Vector.sub (arr, 0)) of
                                          PdfCos.Dict cidd =>
                                            (case PdfCos.dictGet (cidd, "FontDescriptor") of
                                               SOME desc => hasEmbeddedFontFile (rOpt, desc)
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
                                SOME desc => hasEmbeddedFontFile (rOpt, desc)
                              | NONE => false
                          in
                            if not ok then
                              err ("PDFA-FONT-NOT-EMBEDDED", rOpt,
                                   "font /" ^ fName ^ " is not embedded (PDF/A-4 requires all fonts embedded)")
                            else ()
                          end
                    end
                | SOME _ => ()
              end

            fun checkDeviceColorName (ownerRef : PdfCos.obj_ref, csName : string) : unit =
              case csName of
                "DeviceRGB" =>
                  if not hasRgbIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceRGB used without an RGB ICC /OutputIntent in PDF/A-4")
                  else ()
              | "RGB" =>
                  if not hasRgbIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceRGB used without an RGB ICC /OutputIntent in PDF/A-4")
                  else ()
              | "DeviceCMYK" =>
                  if not hasCmykIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceCMYK used without a CMYK ICC /OutputIntent in PDF/A-4")
                  else ()
              | "CMYK" =>
                  if not hasCmykIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceCMYK used without a CMYK ICC /OutputIntent in PDF/A-4")
                  else ()
              | "DeviceGray" =>
                  if not hasAnyIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceGray used without an ICC /OutputIntent in PDF/A-4")
                  else ()
              | "G" =>
                  if not hasAnyIntent then
                    err ("PDFA-UNTAGGED-DEVICE-COLOR", SOME ownerRef,
                         "DeviceGray used without an ICC /OutputIntent in PDF/A-4")
                  else ()
              | _ => ()

            fun checkColorSpaceObj (ownerRef : PdfCos.obj_ref, csObj : PdfCos.obj) : unit =
              case safeResolve (SOME ownerRef, csObj) of
                PdfCos.Name nm => checkDeviceColorName (ownerRef, nm)
              | PdfCos.Array arr =>
                  if Vector.length arr >= 1 then
                    (case safeResolve (SOME ownerRef, Vector.sub (arr, 0)) of
                       PdfCos.Name "Indexed" =>
                         if Vector.length arr >= 2 then
                           (case safeResolve (SOME ownerRef, Vector.sub (arr, 1)) of
                              PdfCos.Name baseNm => checkDeviceColorName (ownerRef, baseNm)
                            | _ => ())
                         else ()
                     | PdfCos.Name "I" =>
                         if Vector.length arr >= 2 then
                           (case safeResolve (SOME ownerRef, Vector.sub (arr, 1)) of
                              PdfCos.Name baseNm => checkDeviceColorName (ownerRef, baseNm)
                            | _ => ())
                         else ()
                     | PdfCos.Name nm => checkDeviceColorName (ownerRef, nm)
                     | _ => ())
                  else ()
              | _ => ()

            fun checkContentColors (ownerRef : PdfCos.obj_ref, rawContent : Word8Vector.vector) : unit =
              let
                val ops = (PdfContent.parse rawContent) handle PdfCos.PdfError _ => []
                val usedRgbRef  = ref false
                val usedCmykRef = ref false
                val usedGrayRef = ref false
                fun markCsName s =
                  if s = "DeviceRGB" orelse s = "RGB" then usedRgbRef := true
                  else if s = "DeviceCMYK" orelse s = "CMYK" then usedCmykRef := true
                  else if s = "DeviceGray" orelse s = "G" then usedGrayRef := true
                  else ()
                val () =
                  List.app (fn opC =>
                    case opC of
                      PdfContent.SetFillRgb _ => usedRgbRef := true
                    | PdfContent.SetStrokeRgb _ => usedRgbRef := true
                    | PdfContent.SetFillCmyk _ => usedCmykRef := true
                    | PdfContent.SetStrokeCmyk _ => usedCmykRef := true
                    | PdfContent.SetFillGray _ => usedGrayRef := true
                    | PdfContent.SetStrokeGray _ => usedGrayRef := true
                    | PdfContent.SetFillColorSpace s => markCsName s
                    | PdfContent.SetStrokeColorSpace s => markCsName s
                    | PdfContent.InlineImage {dict = idict, ...} =>
                        let
                          val csOpt =
                            case PdfCos.dictGet (idict, "CS") of
                              SOME v => SOME v
                            | NONE => PdfCos.dictGet (idict, "ColorSpace")
                        in
                          case csOpt of
                            SOME (PdfCos.Name s) => markCsName s
                          | SOME (PdfCos.Array arr) =>
                              if Vector.length arr >= 1 then
                                (case Vector.sub (arr, 0) of
                                   PdfCos.Name "I" =>
                                     if Vector.length arr >= 2 then
                                       (case Vector.sub (arr, 1) of
                                          PdfCos.Name s => markCsName s
                                        | _ => ())
                                     else ()
                                 | PdfCos.Name "Indexed" =>
                                     if Vector.length arr >= 2 then
                                       (case Vector.sub (arr, 1) of
                                          PdfCos.Name s => markCsName s
                                        | _ => ())
                                     else ()
                                 | PdfCos.Name s => markCsName s
                                 | _ => ())
                              else ()
                          | _ => ()
                        end
                    | _ => ()) ops
              in
                if !usedRgbRef then checkDeviceColorName (ownerRef, "DeviceRGB") else ();
                if !usedCmykRef then checkDeviceColorName (ownerRef, "DeviceCMYK") else ();
                if !usedGrayRef then checkDeviceColorName (ownerRef, "DeviceGray") else ()
              end

            fun checkResources (depth : int, ownerRef : PdfCos.obj_ref,
                                rd : (string * PdfCos.obj) list) : unit =
              if depth > 32 then ()
              else
                let
                  val () =
                    case PdfCos.dictGet (rd, "Font") of
                      SOME fObj =>
                        (case safeResolve (SOME ownerRef, fObj) of
                           PdfCos.Dict fd => List.app (fn (nm, v) => checkFont (ownerRef, nm, v)) fd
                         | _ => ())
                    | NONE => ()
                  val () =
                    case PdfCos.dictGet (rd, "XObject") of
                      SOME xObj =>
                        (case safeResolve (SOME ownerRef, xObj) of
                           PdfCos.Dict xd =>
                             List.app (fn (_, v) =>
                               let
                                 val rOpt = case v of PdfCos.Ref r => SOME r | _ => NONE
                                 val xOwner = getOpt (rOpt, ownerRef)
                               in
                                 case safeResolve (SOME ownerRef, v) of
                                   PdfCos.Stream {dict = xDict, rawData = xRaw} =>
                                     let
                                       val subOpt =
                                         case PdfCos.dictGet (xDict, "Subtype") of
                                           SOME sv => PdfCos.asName (safeResolve (SOME xOwner, sv))
                                         | NONE => NONE
                                     in
                                       case subOpt of
                                         SOME "Image" =>
                                           let
                                             val already =
                                               case rOpt of
                                                 SOME r => IntSet.member (!checkedImgsRef, #objNum r)
                                               | NONE => false
                                           in
                                             if already then ()
                                             else (
                                               (case rOpt of
                                                  SOME r => checkedImgsRef := IntSet.add (!checkedImgsRef, #objNum r)
                                                | NONE => ());
                                               case PdfCos.dictGet (xDict, "ColorSpace") of
                                                 SOME csObj => checkColorSpaceObj (xOwner, csObj)
                                               | NONE => ()
                                             )
                                           end
                                       | SOME "Form" =>
                                           let
                                             val already =
                                               case rOpt of
                                                 SOME r => IntSet.member (!checkedFormsRef, #objNum r)
                                               | NONE => false
                                           in
                                             if already then ()
                                             else (
                                               (case rOpt of
                                                  SOME r => checkedFormsRef := IntSet.add (!checkedFormsRef, #objNum r)
                                                | NONE => ());
                                               (case PdfCos.dictGet (xDict, "Resources") of
                                                  SOME fr =>
                                                    (case safeResolve (SOME xOwner, fr) of
                                                       PdfCos.Dict frd => checkResources (depth + 1, xOwner, frd)
                                                     | _ => ())
                                                | NONE => ());
                                               let
                                                 val dec =
                                                   PdfFilter.decodeStream PdfFilter.defaultLimits (st, xDict, xRaw)
                                                   handle PdfCos.PdfError _ => Word8Vector.fromList []
                                               in
                                                 checkContentColors (xOwner, dec)
                                               end
                                             )
                                           end
                                       | _ => ()
                                     end
                                 | _ => ()
                               end) xd
                         | _ => ())
                    | NONE => ()
                in
                  ()
                end

            val maxValContentBytes = #maxOutputBytes PdfFilter.defaultLimits

            fun decodeContentObjCached (ownerRef : PdfCos.obj_ref, ob : PdfCos.obj) : Word8Vector.vector =
              let
                val keyOpt =
                  case ob of
                    PdfCos.Ref r =>
                      (case PdfCos.lookup (st, r) of
                         SOME (PdfCos.Stream _) => SOME (#objNum r)
                       | _ => NONE)
                  | _ => NONE
              in
                case keyOpt of
                  SOME num =>
                    (case IntMap.find (!contentStreamCacheRef, num) of
                       SOME cached => cached
                     | NONE =>
                         (case safeResolve (SOME ownerRef, ob) of
                            PdfCos.Stream {dict = cd, rawData = cr} =>
                              let
                                val dec =
                                  PdfFilter.decodeStream PdfFilter.defaultLimits (st, cd, cr)
                                  handle PdfCos.PdfError _ => Word8Vector.fromList []
                              in
                                contentStreamCacheRef := IntMap.insert (!contentStreamCacheRef, num, dec);
                                dec
                              end
                          | _ => Word8Vector.fromList []))
                | NONE =>
                    (case safeResolve (SOME ownerRef, ob) of
                       PdfCos.Stream {dict = cd, rawData = cr} =>
                         (PdfFilter.decodeStream PdfFilter.defaultLimits (st, cd, cr)
                          handle PdfCos.PdfError _ => Word8Vector.fromList [])
                     | _ => Word8Vector.fromList [])
              end

            val () =
              List.app (fn (pRef, pDict, resOpt) => (
                (case resOpt of SOME rd => checkResources (0, pRef, rd) | NONE => ());
                let
                  val rawContent =
                    case PdfCos.dictGet (pDict, "Contents") of
                      NONE => Word8Vector.fromList []
                    | SOME cObj =>
                        (case safeResolve (SOME pRef, cObj) of
                           PdfCos.Stream _ => decodeContentObjCached (pRef, cObj)
                         | PdfCos.Array arr =>
                             let
                               val b = PdfLex.mkBuf 256
                               val n = Vector.length arr
                               fun lp i =
                                 if i >= n then ()
                                 else
                                   let
                                     val part = decodeContentObjCached (pRef, Vector.sub (arr, i))
                                     val sepLen = if i > 0 then 1 else 0
                                     val partLen = Word8Vector.length part
                                   in
                                     if sepLen > maxValContentBytes - PdfLex.bufLength b
                                        orelse partLen > maxValContentBytes - PdfLex.bufLength b - sepLen
                                     then ()
                                     else (
                                       if i > 0 then PdfLex.bufPushIntByte (b, 0x20) else ();
                                       PdfLex.bufPushVec (b, part);
                                       lp (i + 1)
                                     )
                                   end
                             in
                               lp 0;
                               PdfLex.bufToVector b
                             end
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
