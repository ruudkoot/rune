(* High-level PDF 1.7 and PDF 2.0 (ISO 32000-2:2020) document implementation:
   parsing, authoring, XMP metadata, OutputIntents, Outlines, Tagged PDF
   StructTreeRoot, incremental updates, and Unicode text extraction. *)

structure PdfDocInternal :>
sig
  datatype version = Pdf1_7 | Pdf2_0
  datatype xref_mode = ClassicXref | XrefStream of {useObjectStreams : bool}

  type xmp_info = PdfXmpCore.xmp_info

  datatype outline_item = OutlineItem of {
    title : string,
    targetPage : int,
    targetY : real option,
    openByDefault : bool,
    children : outline_item list
  }

  type output_intent = {
    subtype : string,
    outputConditionIdentifier : string,
    info : string,
    registryName : string option,
    destOutputProfile : Icc.profile
  }

  datatype struct_elem = StructElem of {
    role : string,
    lang : string option,
    altText : string option,
    pageIndex : int option,
    mcid : int option,
    children : struct_elem list
  }

  type limits = {
    maxObjects : int,
    maxPages : int,
    maxStreamBytes : int,
    maxFilterDepth : int,
    maxRefDepth : int
  }

  type write_options = {
    version : version,
    xref : xref_mode,
    compressStreams : bool,
    deterministicId : bool
  }

  type document

  val defaultLimits : limits
  val defaultWriteOptions : write_options
  val emptyXmp : xmp_info

  val empty : unit -> document
  val emptyWith : version -> document
  val parse : Word8Vector.vector -> document
  val parseWithLimits : limits -> Word8Vector.vector -> document
  val openFile : string -> document
  val openFileWithLimits : limits -> string -> document
  val write : document -> Word8Vector.vector
  val writeWith : write_options -> document -> Word8Vector.vector
  val writeFile : string * document -> unit
  val writeAtomic : string * document -> unit
  val toPretty : document -> unit Pretty.doc
  val writeIncremental : {original : Word8Vector.vector, modified : document} -> Word8Vector.vector

  val version : document -> version
  val store : document -> PdfCos.store
  val withStore : PdfCos.store -> document -> document
  val catalogRef : document -> PdfCos.obj_ref
  val pageCount : document -> int
  val pages : document -> PdfPage.page vector
  val getPage : document * int -> PdfPage.page
  val addBlankPage : document * PdfPage.box -> document * int
  val addFont : document * string * PdfFont.font_handle -> document * string
  val addImage : document * string * Image.t -> document * string
  val addJpeg : document * string * Word8Vector.vector -> document * string
  val addTiffG4 : document * string * Word8Vector.vector -> document * string
  val updatePage : document * int * (PdfPage.page -> PdfPage.page) -> document

  val xmpMetadata : document -> xmp_info option
  val withXmpMetadata : xmp_info -> document -> document
  val withOutputIntents : output_intent list -> document -> document
  val withOutlines : outline_item list -> document -> document
  val withStructTree : struct_elem -> document -> document
  val extractPageText : document * int -> string
  val buildXmpPacket : xmp_info -> Word8Vector.vector
  val parseXmpPacket : Word8Vector.vector -> xmp_info
  val wrapXmpPacket : Xml.element -> Word8Vector.vector
  val xmpRawBytes : document -> Word8Vector.vector option
  val attachXmpBytes : Word8Vector.vector -> document -> document

  (* Internal helpers for PdfEdit and PdfValidate *)
  val finalize : document -> PdfCos.store
  val trailerInfo : document -> PdfCos.obj_ref option
  val effectivePageResources : PdfCos.store * PdfPage.page -> (string * PdfCos.obj) list
  val fromParts : {
    version : version,
    store : PdfCos.store,
    catalogRef : PdfCos.obj_ref,
    trailerInfo : PdfCos.obj_ref option,
    sharedResRef : PdfCos.obj_ref option,
    limits : limits
  } -> document
end =
struct
  datatype version = Pdf1_7 | Pdf2_0
  datatype xref_mode = ClassicXref | XrefStream of {useObjectStreams : bool}

  type xmp_info = PdfXmpCore.xmp_info

  datatype outline_item = OutlineItem of {
    title : string,
    targetPage : int,
    targetY : real option,
    openByDefault : bool,
    children : outline_item list
  }

  type output_intent = {
    subtype : string,
    outputConditionIdentifier : string,
    info : string,
    registryName : string option,
    destOutputProfile : Icc.profile
  }

  datatype struct_elem = StructElem of {
    role : string,
    lang : string option,
    altText : string option,
    pageIndex : int option,
    mcid : int option,
    children : struct_elem list
  }

  type limits = {
    maxObjects : int,
    maxPages : int,
    maxStreamBytes : int,
    maxFilterDepth : int,
    maxRefDepth : int
  }

  type write_options = {
    version : version,
    xref : xref_mode,
    compressStreams : bool,
    deterministicId : bool
  }

  type document = {
    ver : version,
    st : PdfCos.store,
    catRef : PdfCos.obj_ref,
    infoRef : PdfCos.obj_ref option,
    sharedResRef : PdfCos.obj_ref option,
    pageVec : PdfPage.page vector,
    pendingFonts : (PdfCos.obj_ref * PdfFont.font_handle) list,
    lim : limits
  }

  val defaultLimits : limits = {
    maxObjects = 200000,
    maxPages = 10000,
    maxStreamBytes = 64 * 1024 * 1024,
    maxFilterDepth = 8,
    maxRefDepth = 64
  }

  val defaultWriteOptions : write_options = {
    version = Pdf2_0,
    xref = XrefStream {useObjectStreams = false},
    compressStreams = true,
    deterministicId = true
  }

  val emptyXmp : xmp_info = PdfXmpCore.emptyXmp

  fun filterLimitsOf (lim : limits) : PdfFilter.limits = {
    maxOutputBytes = #maxStreamBytes lim,
    maxChainDepth = #maxFilterDepth lim
  }

  (* ---- Pending OpenType font finalization ---- *)

  fun finalize (doc : document) : PdfCos.store =
    List.foldl (fn ((fRef, fh), stAcc) =>
      PdfFontInternal.embedIntoRef (stAcc, fRef, fh)) (#st doc) (#pendingFonts doc)

  (* ---- Page-tree flattening & annotation parsing ---- *)

  fun mergeResourceDicts (maxDepth : int,
                          parentOpt : (string * PdfCos.obj) list option,
                          childOpt : (string * PdfCos.obj) list option,
                          st : PdfCos.store) : (string * PdfCos.obj) list option =
    case (parentOpt, childOpt) of
      (NONE, NONE) => NONE
    | (SOME p, NONE) => SOME p
    | (NONE, SOME c) => SOME c
    | (SOME p, SOME c) =>
        let
          fun mergeSub (k, childVal, acc) =
            case (PdfCos.dictGet (acc, k), PdfCos.resolveMax maxDepth (st, childVal)) of
              (SOME parentVal, PdfCos.Dict cd) =>
                (case PdfCos.resolveMax maxDepth (st, parentVal) of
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

  fun resolveDictOpt (st : PdfCos.store, maxDepth : int, obOpt : PdfCos.obj option)
      : (string * PdfCos.obj) list option =
    case obOpt of
      NONE => NONE
    | SOME ob =>
        (case PdfCos.resolveMax maxDepth (st, ob) of
           PdfCos.Dict d => SOME d
         | _ => NONE)

  fun decodePageContents (lim : limits, st : PdfCos.store,
                          streamCacheRef : Word8Vector.vector IntMap.map ref,
                          totalDecodedInfRef : IntInf.int ref,
                          maxTotalBytesInf : IntInf.int,
                          pageDict : (string * PdfCos.obj) list)
      : Word8Vector.vector =
    let
      val flim = filterLimitsOf lim
      val maxBytes = #maxStreamBytes lim
      val maxDepth = #maxRefDepth lim

      fun decodeStreamCached (ob : PdfCos.obj, dict : (string * PdfCos.obj) list,
                              rawData : Word8Vector.vector) : Word8Vector.vector =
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
              (case IntMap.find (!streamCacheRef, num) of
                 SOME cached => cached
               | NONE =>
                   let
                     val decoded = PdfFilter.decodeStream flim (st, dict, rawData)
                     val newTotal = IntInf.+ (!totalDecodedInfRef, IntInf.fromInt (Word8Vector.length decoded))
                     val () =
                       if IntInf.> (newTotal, maxTotalBytesInf) then
                         PdfLex.fail PdfCos.LimitExceeded NONE
                           "cumulative decoded page /Contents exceeds security limit"
                       else (
                         totalDecodedInfRef := newTotal;
                         streamCacheRef := IntMap.insert (!streamCacheRef, num, decoded)
                       )
                   in
                     decoded
                   end)
          | NONE =>
              let
                val decoded = PdfFilter.decodeStream flim (st, dict, rawData)
                val newTotal = IntInf.+ (!totalDecodedInfRef, IntInf.fromInt (Word8Vector.length decoded))
                val () =
                  if IntInf.> (newTotal, maxTotalBytesInf) then
                    PdfLex.fail PdfCos.LimitExceeded NONE
                      "cumulative decoded page /Contents exceeds security limit"
                  else
                    totalDecodedInfRef := newTotal
              in
                decoded
              end
        end

      fun decodeOne (ob : PdfCos.obj) : Word8Vector.vector =
        case PdfCos.resolveMax maxDepth (st, ob) of
          PdfCos.Stream {dict, rawData} => decodeStreamCached (ob, dict, rawData)
        | PdfCos.Null => Word8Vector.fromList []
        | _ => PdfLex.fail PdfCos.SyntaxError NONE "page /Contents entry is not a stream"
    in
      case PdfCos.dictGet (pageDict, "Contents") of
        NONE => Word8Vector.fromList []
      | SOME cObj =>
          (case PdfCos.resolveMax maxDepth (st, cObj) of
             PdfCos.Null => Word8Vector.fromList []
           | PdfCos.Stream {dict, rawData} => decodeStreamCached (cObj, dict, rawData)
           | PdfCos.Array arr =>
               let
                 val n = Vector.length arr
                 val b = PdfLex.mkBuf 256
                 fun lp i =
                   if i >= n then ()
                   else
                     let
                       val part = decodeOne (Vector.sub (arr, i))
                       val sepLen = if i > 0 then 1 else 0
                       val partLen = Word8Vector.length part
                       val () =
                         if sepLen > maxBytes - PdfLex.bufLength b
                            orelse partLen > maxBytes - PdfLex.bufLength b - sepLen
                         then
                           PdfLex.fail PdfCos.LimitExceeded NONE
                             "concatenated page /Contents exceeds maxStreamBytes"
                         else ()
                     in
                       if i > 0 then PdfLex.bufPushIntByte (b, 0x20) else ();
                       PdfLex.bufPushVec (b, part);
                       lp (i + 1)
                     end
               in
                 lp 0;
                 PdfLex.bufToVector b
               end
           | _ => PdfLex.fail PdfCos.SyntaxError NONE "page /Contents must be a stream or array of streams")
    end

  fun findPageIndexByRef (pageIndexMap : (int * int) IntMap.map, target : PdfCos.obj_ref) : int option =
    case IntMap.find (pageIndexMap, #objNum target) of
      SOME (idx, gen) => if gen = #gen target then SOME idx else NONE
    | NONE => NONE

  fun parseDest (st : PdfCos.store, maxDepth : int, pageIndexMap : (int * int) IntMap.map, destObj : PdfCos.obj)
      : (int * real option) option =
    case PdfCos.resolveMax maxDepth (st, destObj) of
      PdfCos.Array arr =>
        if Vector.length arr >= 1 then
          (case Vector.sub (arr, 0) of
             PdfCos.Ref targetRef =>
               (case findPageIndexByRef (pageIndexMap, targetRef) of
                  NONE => NONE
                | SOME idx =>
                    let
                      val yOpt =
                        if Vector.length arr >= 4 then
                          (case PdfCos.resolveMax maxDepth (st, Vector.sub (arr, 1)) of
                             PdfCos.Name "XYZ" =>
                               PdfCos.asReal (PdfCos.resolveMax maxDepth (st, Vector.sub (arr, 3)))
                           | _ => NONE)
                        else if Vector.length arr >= 3 then
                          (case PdfCos.resolveMax maxDepth (st, Vector.sub (arr, 1)) of
                             PdfCos.Name "FitH" =>
                               PdfCos.asReal (PdfCos.resolveMax maxDepth (st, Vector.sub (arr, 2)))
                           | PdfCos.Name "FitBH" =>
                               PdfCos.asReal (PdfCos.resolveMax maxDepth (st, Vector.sub (arr, 2)))
                           | _ => NONE)
                        else NONE
                    in
                      SOME (idx, yOpt)
                    end)
           | _ => NONE)
        else NONE
    | _ => NONE

  fun parseAnnotations (st : PdfCos.store, maxDepth : int, pageIndexMap : (int * int) IntMap.map,
                        pageDict : (string * PdfCos.obj) list) : PdfPage.annotation list =
    case PdfCos.dictGet (pageDict, "Annots") of
      NONE => []
    | SOME rawAnnots =>
        (case PdfCos.resolveMax maxDepth (st, rawAnnots) of
           PdfCos.Array arr =>
             Vector.foldr (fn (item, acc) =>
               let
                 val refOpt = case item of PdfCos.Ref r => SOME r | _ => NONE
                 val resolved = PdfCos.resolveMax maxDepth (st, item)
               in
                 case resolved of
                   PdfCos.Dict ad =>
                     let
                       val isLink =
                         case PdfCos.dictGet (ad, "Subtype") of
                           SOME v =>
                             (case PdfCos.resolveMax maxDepth (st, v) of
                                PdfCos.Name "Link" => true
                              | _ => false)
                         | NONE => false
                       val rectOpt =
                         case PdfCos.dictGet (ad, "Rect") of
                           SOME rv => PdfPageInternal.objToBoxMax (maxDepth, st, rv)
                         | NONE => NONE
                       fun fallback () =
                         case refOpt of
                           SOME r => PdfPage.RawAnnot r :: acc
                         | NONE => acc
                     in
                       if isLink then
                         case rectOpt of
                           NONE => fallback ()
                         | SOME rect =>
                             (case PdfCos.dictGet (ad, "A") of
                                SOME actRaw =>
                                  (case PdfCos.resolveMax maxDepth (st, actRaw) of
                                     PdfCos.Dict actD =>
                                       (case PdfCos.dictGet (actD, "S") of
                                          SOME sRaw =>
                                            (case PdfCos.resolveMax maxDepth (st, sRaw) of
                                               PdfCos.Name "URI" =>
                                                 (case PdfCos.dictGet (actD, "URI") of
                                                    SOME uRaw =>
                                                      (case PdfCos.resolveMax maxDepth (st, uRaw) of
                                                         PdfCos.Str uBytes =>
                                                           PdfPage.LinkUri {
                                                             rect = rect,
                                                             uri = Byte.bytesToString uBytes
                                                           } :: acc
                                                       | _ => fallback ())
                                                  | NONE => fallback ())
                                             | PdfCos.Name "GoTo" =>
                                                 (case PdfCos.dictGet (actD, "D") of
                                                    SOME dRaw =>
                                                      (case parseDest (st, maxDepth, pageIndexMap, dRaw) of
                                                         SOME (tp, ty) =>
                                                           PdfPage.LinkPage {
                                                             rect = rect,
                                                             targetPage = tp,
                                                             targetY = ty
                                                           } :: acc
                                                       | NONE => fallback ())
                                                  | NONE => fallback ())
                                             | _ => fallback ())
                                        | NONE => fallback ())
                                   | _ => fallback ())
                              | NONE =>
                                  (case PdfCos.dictGet (ad, "Dest") of
                                     SOME dRaw =>
                                       (case parseDest (st, maxDepth, pageIndexMap, dRaw) of
                                          SOME (tp, ty) =>
                                            PdfPage.LinkPage {
                                              rect = rect,
                                              targetPage = tp,
                                              targetY = ty
                                            } :: acc
                                        | NONE => fallback ())
                                   | NONE => fallback ()))
                       else fallback ()
                     end
                 | _ =>
                     (case refOpt of
                        SOME r => PdfPage.RawAnnot r :: acc
                      | NONE => acc)
               end) [] arr
         | _ => [])

  type raw_page_node = {
    pageRef : PdfCos.obj_ref,
    pageDict : (string * PdfCos.obj) list,
    mediaBox : PdfPage.box,
    cropBox : PdfPage.box option,
    rotation : int,
    inheritedRes : (string * PdfCos.obj) list option
  }

  fun collectPagesTree (lim : limits, st : PdfCos.store, catRef : PdfCos.obj_ref)
      : PdfPage.page vector =
    let
      val maxDepth = #maxRefDepth lim
      val maxPages = #maxPages lim
      val catDict =
        case PdfCos.resolveMax maxDepth (st, PdfCos.Ref catRef) of
          PdfCos.Dict d => d
        | PdfCos.Null => PdfLex.fail PdfCos.MissingObject NONE "document /Catalog object missing"
        | _ => PdfLex.fail PdfCos.SyntaxError NONE "document /Catalog is not a dictionary"
      val pagesRootRefOpt =
        case PdfCos.dictGet (catDict, "Pages") of
          SOME (PdfCos.Ref r) => SOME r
        | _ => NONE
    in
      case pagesRootRefOpt of
        NONE => Vector.fromList []
      | SOME pagesRootRef =>
          let
            val countRef = ref 0
            val visitsRef = ref 0
            val maxVisits : int =
              let
                val vInf = IntInf.+ (IntInf.* (IntInf.fromInt maxPages, IntInf.fromInt 4),
                                     IntInf.fromInt 1024)
                val safeInf = IntInf.fromInt PdfLex.maxSafeObjNum
              in
                IntInf.toInt (if IntInf.> (vInf, safeInf) then safeInf else vInf)
              end
            val seenInternalPagesRef : IntSet.set ref = ref IntSet.empty
            val outRef : raw_page_node list ref = ref []

            fun walk (visited : IntSet.set, depth : int, nodeRef : PdfCos.obj_ref,
                      inhMedia : PdfPage.box option,
                      inhCrop : PdfPage.box option,
                      inhRot : int,
                      inhRes : (string * PdfCos.obj) list option) : unit =
              let
                val () =
                  if IntSet.member (visited, #objNum nodeRef) then
                    PdfLex.fail PdfCos.CyclicReference NONE
                      ("cyclic /Pages tree at object " ^ PdfLex.formatInt (#objNum nodeRef))
                  else ()
                val () =
                  if depth > maxDepth then
                    PdfLex.fail PdfCos.CyclicReference NONE "/Pages tree depth exceeded maxRefDepth"
                  else ()
                val () = (
                  visitsRef := !visitsRef + 1;
                  if !visitsRef > maxVisits then
                    PdfLex.fail PdfCos.LimitExceeded NONE "/Pages tree node visits exceeded security limit"
                  else ()
                )
                val visited' = IntSet.add (visited, #objNum nodeRef)
                val nodeDict =
                  case PdfCos.resolveMax maxDepth (st, PdfCos.Ref nodeRef) of
                    PdfCos.Dict d => d
                  | PdfCos.Null =>
                      PdfLex.fail PdfCos.MissingObject NONE
                        ("missing /Pages or /Page object " ^ PdfLex.formatInt (#objNum nodeRef))
                  | _ => PdfLex.fail PdfCos.SyntaxError NONE "/Pages tree node is not a dictionary"
                val curMedia =
                  case PdfCos.dictGet (nodeDict, "MediaBox") of
                    SOME v =>
                      (case PdfPageInternal.objToBoxMax (maxDepth, st, v) of
                         SOME b => SOME b
                       | NONE => inhMedia)
                  | NONE => inhMedia
                val curCrop =
                  case PdfCos.dictGet (nodeDict, "CropBox") of
                    SOME v =>
                      (case PdfPageInternal.objToBoxMax (maxDepth, st, v) of
                         SOME b => SOME b
                       | NONE => inhCrop)
                  | NONE => inhCrop
                val curRot =
                  case PdfCos.dictGet (nodeDict, "Rotate") of
                    SOME v =>
                      (case PdfCos.resolveMax maxDepth (st, v) of
                         PdfCos.Int k => k
                       | _ => inhRot)
                  | NONE => inhRot
                val curRes =
                  mergeResourceDicts (maxDepth, inhRes,
                    resolveDictOpt (st, maxDepth, PdfCos.dictGet (nodeDict, "Resources")), st)
                val nodeType =
                  case PdfCos.dictGet (nodeDict, "Type") of
                    SOME v => PdfCos.asName (PdfCos.resolveMax maxDepth (st, v))
                  | NONE => NONE
              in
                case nodeType of
                  SOME "Pages" =>
                    let
                      val () =
                        if IntSet.member (!seenInternalPagesRef, #objNum nodeRef) then
                          PdfLex.fail PdfCos.CyclicReference NONE
                            ("duplicate /Pages node in page tree at object "
                             ^ PdfLex.formatInt (#objNum nodeRef))
                        else
                          seenInternalPagesRef := IntSet.add (!seenInternalPagesRef, #objNum nodeRef)
                    in
                      case PdfCos.dictGet (nodeDict, "Kids") of
                        NONE => ()
                      | SOME kObj =>
                          (case PdfCos.resolveMax maxDepth (st, kObj) of
                             PdfCos.Array arr =>
                               Vector.app (fn elem =>
                                 case elem of
                                   PdfCos.Ref kidRef =>
                                     walk (visited', depth + 1, kidRef,
                                           curMedia, curCrop, curRot, curRes)
                                 | _ =>
                                     PdfLex.fail PdfCos.SyntaxError NONE
                                       "/Pages /Kids element is not an indirect reference") arr
                           | _ => PdfLex.fail PdfCos.SyntaxError NONE "/Pages /Kids is not an array")
                    end
                | SOME "Page" =>
                    let
                      val () = (
                        countRef := !countRef + 1;
                        if !countRef > maxPages then
                          PdfLex.fail PdfCos.LimitExceeded NONE
                            ("page count exceeds maxPages limit (" ^ PdfLex.formatInt maxPages ^ ")")
                        else ()
                      )
                      val mb =
                        case curMedia of
                          SOME b => b
                        | NONE => {llx = 0.0, lly = 0.0, urx = 0.0, ury = 0.0}
                    in
                      outRef := {
                        pageRef = nodeRef,
                        pageDict = nodeDict,
                        mediaBox = mb,
                        cropBox = curCrop,
                        rotation = curRot,
                        inheritedRes = inhRes
                      } :: !outRef
                    end
                | _ =>
                    (* Some generators omit /Type on leaf pages if /Kids absent *)
                    (case PdfCos.dictGet (nodeDict, "Kids") of
                       SOME kObj =>
                         let
                           val () =
                             if IntSet.member (!seenInternalPagesRef, #objNum nodeRef) then
                               PdfLex.fail PdfCos.CyclicReference NONE
                                 ("duplicate /Pages node in page tree at object "
                                  ^ PdfLex.formatInt (#objNum nodeRef))
                             else
                               seenInternalPagesRef := IntSet.add (!seenInternalPagesRef, #objNum nodeRef)
                         in
                           case PdfCos.resolveMax maxDepth (st, kObj) of
                             PdfCos.Array arr =>
                               Vector.app (fn elem =>
                                 case elem of
                                   PdfCos.Ref kidRef =>
                                     walk (visited', depth + 1, kidRef,
                                           curMedia, curCrop, curRot, curRes)
                                 | _ => ()) arr
                           | _ => ()
                         end
                     | NONE =>
                         let
                           val () = (
                             countRef := !countRef + 1;
                             if !countRef > maxPages then
                               PdfLex.fail PdfCos.LimitExceeded NONE
                                 ("page count exceeds maxPages limit (" ^ PdfLex.formatInt maxPages ^ ")")
                             else ()
                           )
                           val mb =
                             case curMedia of
                               SOME b => b
                             | NONE => {llx = 0.0, lly = 0.0, urx = 0.0, ury = 0.0}
                         in
                           outRef := {
                             pageRef = nodeRef,
                             pageDict = nodeDict,
                             mediaBox = mb,
                             cropBox = curCrop,
                             rotation = curRot,
                             inheritedRes = inhRes
                           } :: !outRef
                         end)
              end

            val () = walk (IntSet.empty, 0, pagesRootRef, NONE, NONE, 0, NONE)
            val rawNodes = List.rev (!outRef)
            val (pageIndexMap, _) =
              List.foldl (fn (node, (m, i)) =>
                let val r = #pageRef node
                in (IntMap.insertIfAbsent (m, #objNum r, (i, #gen r)), i + 1) end)
                (IntMap.empty, 0) rawNodes
            val streamCacheRef : Word8Vector.vector IntMap.map ref = ref IntMap.empty
            val totalDecodedInfRef : IntInf.int ref = ref (IntInf.fromInt 0)
            val maxStreamInf = IntInf.fromInt (#maxStreamBytes lim)
            val maxTotalBytesInf =
              IntInf.max (maxStreamInf,
                IntInf.min (IntInf.* (maxStreamInf, IntInf.fromInt 4),
                            IntInf.fromInt (256 * 1024 * 1024)))
            val builtPages =
              List.map (fn node =>
                let
                  val contents =
                    decodePageContents (lim, st, streamCacheRef, totalDecodedInfRef,
                                        maxTotalBytesInf, #pageDict node)
                  val annots = parseAnnotations (st, maxDepth, pageIndexMap, #pageDict node)
                in
                  PdfPageInternal.make {
                    pageRef = #pageRef node,
                    mediaBox = #mediaBox node,
                    cropBox = #cropBox node,
                    rotation = #rotation node,
                    contents = contents,
                    annotations = annots,
                    inheritedResources = #inheritedRes node
                  }
                end) rawNodes
          in
            Vector.fromList builtPages
          end
    end

  (* ---- Document construction, parsing, and writing ---- *)

  fun emptyWith (ver : version) : document =
    let
      val st0 = PdfCos.emptyStore
      val (st1, catRef) = PdfCos.alloc (st0, PdfCos.Null)
      val (st2, pagesRef) = PdfCos.alloc (st1, PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Kids", PdfCos.Array (Vector.fromList [])),
        ("Count", PdfCos.Int 0)
      ])
      val (st3, resRef) = PdfCos.alloc (st2, PdfCos.Dict [
        ("Font", PdfCos.Dict []),
        ("XObject", PdfCos.Dict [])
      ])
      val st4 = PdfCos.update (st3, catRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Catalog"),
        ("Pages", PdfCos.Ref pagesRef)
      ])
    in
      {
        ver = ver,
        st = st4,
        catRef = catRef,
        infoRef = NONE,
        sharedResRef = SOME resRef,
        pageVec = Vector.fromList [],
        pendingFonts = [],
        lim = defaultLimits
      }
    end

  fun empty () : document = emptyWith Pdf2_0

  fun fromParts {version = ver, store = st, catalogRef = catRef,
                 trailerInfo = infoRef, sharedResRef, limits = lim} : document =
    let
      val pVec = collectPagesTree (lim, st, catRef)
    in
      {
        ver = ver,
        st = st,
        catRef = catRef,
        infoRef = infoRef,
        sharedResRef = sharedResRef,
        pageVec = pVec,
        pendingFonts = [],
        lim = lim
      }
    end

  fun parseWithLimits (lim : limits) (bytes : Word8Vector.vector) : document =
    let
      val () =
        if #maxPages lim < 0 then
          PdfLex.fail PdfCos.LimitExceeded NONE "negative maxPages limit"
        else ()
      val parsed = PdfXref.parseFile {
        maxObjects = #maxObjects lim,
        maxStreamBytes = #maxStreamBytes lim,
        maxFilterDepth = #maxFilterDepth lim,
        maxRefDepth = #maxRefDepth lim
      } bytes
      val ver = if #versionMajor parsed >= 2 then Pdf2_0 else Pdf1_7
      val catRef =
        case PdfCos.dictGet (#trailer parsed, "Root") of
          SOME (PdfCos.Ref r) => r
        | _ => PdfLex.fail PdfCos.InvalidXref NONE "PDF trailer missing /Root catalog reference"
      val infoRef =
        case PdfCos.dictGet (#trailer parsed, "Info") of
          SOME (PdfCos.Ref r) => SOME r
        | _ => NONE
      val pVec = collectPagesTree (lim, #store parsed, catRef)
    in
      {
        ver = ver,
        st = #store parsed,
        catRef = catRef,
        infoRef = infoRef,
        sharedResRef = NONE,
        pageVec = pVec,
        pendingFonts = [],
        lim = lim
      }
    end

  fun parse (bytes : Word8Vector.vector) : document =
    parseWithLimits defaultLimits bytes

  fun openFileWithLimits (lim : limits) (path : string) : document =
    let
      val bv =
        FileIo.readBytes path
        handle IO.Io {name, ...} => PdfLex.fail PdfCos.SyntaxError NONE ("cannot open PDF file '" ^ name ^ "'")
    in
      parseWithLimits lim bv
    end

  fun openFile (path : string) : document =
    openFileWithLimits defaultLimits path

  fun writeWith (opts : write_options) (doc : document) : Word8Vector.vector =
    let
      val stFinal = finalize doc
      val (verMaj, verMin) =
        case #version opts of
          Pdf1_7 => (1, 7)
        | Pdf2_0 => (2, 0)
      val (useXrefStm, useObjStm) =
        case #xref opts of
          ClassicXref => (false, false)
        | XrefStream {useObjectStreams} => (true, useObjectStreams)
    in
      PdfXref.writeFull {
        versionMajor = verMaj,
        versionMinor = verMin,
        useXrefStream = useXrefStm,
        useObjectStreams = useObjStm,
        compressStreams = #compressStreams opts,
        deterministicId = #deterministicId opts,
        trailerRoot = #catRef doc,
        trailerInfo = #infoRef doc,
        store = stFinal
      }
    end

  fun write (doc : document) : Word8Vector.vector =
    writeWith defaultWriteOptions doc

  fun writeFile (path : string, doc : document) : unit =
    FileIo.writeBytes (path, write doc)
    handle IO.Io {name, ...} => PdfLex.fail PdfCos.SyntaxError NONE ("cannot write PDF file '" ^ name ^ "'")

  fun writeAtomic (path : string, doc : document) : unit =
    FileIo.writeBytesAtomic (path, write doc)
    handle e as PdfCos.PdfError _ => raise e
         | e => PdfLex.fail PdfCos.SyntaxError NONE ("cannot write PDF file '" ^ path ^ "': " ^ exnMessage e)

  fun toPretty (doc : document) : unit Pretty.doc =
    let
      val verStr = case #ver doc of Pdf1_7 => "1.7" | Pdf2_0 => "2.0"
      val nPages = Vector.length (#pageVec doc)
      val nObjs = PdfCosInternal.foldEntries (fn (_, _, n) => n + 1) 0 (#st doc)
    in
      Pretty.text (
        "PDF " ^ verStr ^ " (" ^
        Int.toString nPages ^ (if nPages = 1 then " page, " else " pages, ") ^
        Int.toString nObjs ^ (if nObjs = 1 then " object)" else " objects)")
      )
    end

  fun writeIncremental {original, modified} : Word8Vector.vector =
    let
      val stFinal = finalize modified
      val (origStartXref, origSize, hdrOff, wasXrefStm, modRefs) =
        case PdfCosInternal.getOrigInfo stFinal of
          SOME info =>
            let
              val dirty = PdfCosInternal.dirtyRefs stFinal
              val rem = PdfCosInternal.removedRefs stFinal
            in
              (#origStartXref info, #origSize info, #headerOffset info, #wasXrefStream info, dirty @ rem)
            end
        | NONE =>
            let
              val origParsed = PdfXref.parseFile {
                maxObjects = #maxObjects (#lim modified),
                maxStreamBytes = #maxStreamBytes (#lim modified),
                maxFilterDepth = #maxFilterDepth (#lim modified),
                maxRefDepth = #maxRefDepth (#lim modified)
              } original
              val origSt = #store origParsed
              val origInfo = valOf (PdfCosInternal.getOrigInfo origSt)
              val dirty = PdfCosInternal.dirtyRefs stFinal
              val rem = PdfCosInternal.removedRefs stFinal
              val refs =
                if not (List.null dirty) orelse not (List.null rem) then dirty @ rem
                else
                  let
                    val changedOrAdded =
                      PdfCosInternal.foldEntries (fn (r, ob, acc) =>
                        case PdfCos.lookup (origSt, r) of
                          SOME origOb =>
                            if PdfCos.serializeObject ob = PdfCos.serializeObject origOb then acc
                            else r :: acc
                        | NONE => r :: acc) [] stFinal
                    val deleted =
                      PdfCosInternal.foldEntries (fn (r, _, acc) =>
                        case PdfCos.lookup (stFinal, r) of
                          SOME _ => acc
                        | NONE => r :: acc) [] origSt
                  in
                    changedOrAdded @ deleted
                  end
            in
              (#origStartXref origInfo, #origSize origInfo, #headerOffset origInfo,
               #wasXrefStream origInfo, refs)
            end
    in
      PdfXref.writeIncremental {
        original = original,
        origStartXref = origStartXref,
        origSize = origSize,
        headerOffset = hdrOff,
        useXrefStream = wasXrefStm,
        store = stFinal,
        modifiedRefs = modRefs,
        trailerRoot = #catRef modified,
        trailerInfo = #infoRef modified
      }
    end

  (* ---- Accessors ---- *)

  fun version (doc : document) : version = #ver doc
  fun store (doc : document) : PdfCos.store = finalize doc
  fun catalogRef (doc : document) : PdfCos.obj_ref = #catRef doc
  fun trailerInfo (doc : document) : PdfCos.obj_ref option = #infoRef doc
  fun pageCount (doc : document) : int = Vector.length (#pageVec doc)
  fun pages (doc : document) : PdfPage.page vector = #pageVec doc

  fun getPage (doc : document, idx : int) : PdfPage.page =
    if idx < 0 orelse idx >= Vector.length (#pageVec doc) then
      PdfLex.fail PdfCos.MissingObject NONE
        ("page index out of bounds: " ^ PdfLex.formatInt idx)
    else
      Vector.sub (#pageVec doc, idx)

  fun withStore (newSt : PdfCos.store) (doc : document) : document =
    let
      val pVec =
        collectPagesTree (#lim doc, newSt, #catRef doc)
        handle PdfCos.PdfError {code = PdfCos.MissingObject, ...} => Vector.fromList []
    in
      {
        ver = #ver doc,
        st = newSt,
        catRef = #catRef doc,
        infoRef = #infoRef doc,
        sharedResRef = #sharedResRef doc,
        pageVec = pVec,
        pendingFonts = [],
        lim = #lim doc
      }
    end

  (* ---- Helpers for catalog, pages root, and resources ---- *)

  fun getCatalogDict (st : PdfCos.store, catRef : PdfCos.obj_ref) : (string * PdfCos.obj) list =
    case PdfCos.lookup (st, catRef) of
      SOME (PdfCos.Dict d) => d
    | _ => PdfLex.fail PdfCos.MissingObject NONE "document /Catalog missing or not a dictionary"

  fun getOrCreatePagesRef (st0 : PdfCos.store, catRef : PdfCos.obj_ref)
      : PdfCos.store * PdfCos.obj_ref * (string * PdfCos.obj) list =
    let
      val catDict = getCatalogDict (st0, catRef)
    in
      case PdfCos.dictGet (catDict, "Pages") of
        SOME (PdfCos.Ref pRef) =>
          (case PdfCos.lookup (st0, pRef) of
             SOME (PdfCos.Dict pd) => (st0, pRef, pd)
           | _ => PdfLex.fail PdfCos.MissingObject NONE "/Pages root object missing")
      | _ =>
          let
            val pd = [
              ("Type", PdfCos.Name "Pages"),
              ("Kids", PdfCos.Array (Vector.fromList [])),
              ("Count", PdfCos.Int 0)
            ]
            val (st1, pRef) = PdfCos.alloc (st0, PdfCos.Dict pd)
            val st2 = PdfCos.update (st1, catRef, PdfCos.Dict (PdfCos.dictSet (catDict, "Pages", PdfCos.Ref pRef)))
          in
            (st2, pRef, pd)
          end
    end

  fun effectivePageResources (st : PdfCos.store, pg : PdfPage.page) : (string * PdfCos.obj) list =
    let
      val ownOpt =
        case PdfCos.lookup (st, PdfPage.pageRef pg) of
          SOME (PdfCos.Dict pd) =>
            (case PdfCos.dictGet (pd, "Resources") of
               SOME rObj =>
                 (case PdfCos.resolve (st, rObj) of
                    PdfCos.Dict rd => SOME rd
                  | _ => NONE)
             | NONE => NONE)
        | _ => NONE
    in
      case mergeResourceDicts (64, PdfPageInternal.inheritedResources pg, ownOpt, st) of
        SOME d => d
      | NONE => []
    end

  (* ---- Adding pages, fonts, and images ---- *)

  fun addBlankPage (doc : document, box : PdfPage.box) : document * int =
    let
      val (st1, pagesRef, pagesDict) = getOrCreatePagesRef (#st doc, #catRef doc)
      val (st2, resRef) =
        case #sharedResRef doc of
          SOME r => (st1, r)
        | NONE =>
            PdfCos.alloc (st1, PdfCos.Dict [
              ("Font", PdfCos.Dict []),
              ("XObject", PdfCos.Dict [])
            ])
      val pageDict = PdfCos.Dict [
        ("Type", PdfCos.Name "Page"),
        ("Parent", PdfCos.Ref pagesRef),
        ("MediaBox", PdfPageInternal.boxToObj box),
        ("Resources", PdfCos.Ref resRef)
      ]
      val (st3, pRef) = PdfCos.alloc (st2, pageDict)
      val oldKids =
        case PdfCos.dictGet (pagesDict, "Kids") of
          SOME v =>
            (case PdfCos.resolve (st3, v) of
               PdfCos.Array arr => Vector.foldr op:: [] arr
             | _ => [])
        | NONE => []
      val newKids = oldKids @ [PdfCos.Ref pRef]
      val newCount = Vector.length (#pageVec doc) + 1
      val pagesDict' =
        PdfCos.dictSet (PdfCos.dictSet (pagesDict, "Kids", PdfCos.Array (Vector.fromList newKids)),
                        "Count", PdfCos.Int newCount)
      val st4 = PdfCos.update (st3, pagesRef, PdfCos.Dict pagesDict')
      val newPage = PdfPageInternal.make {
        pageRef = pRef,
        mediaBox = box,
        cropBox = NONE,
        rotation = 0,
        contents = Word8Vector.fromList [],
        annotations = [],
        inheritedResources = NONE
      }
      val newIdx = Vector.length (#pageVec doc)
      val newVec = Vector.fromList (Vector.foldr op:: [newPage] (#pageVec doc))
      val doc' : document = {
        ver = #ver doc,
        st = st4,
        catRef = #catRef doc,
        infoRef = #infoRef doc,
        sharedResRef = SOME resRef,
        pageVec = newVec,
        pendingFonts = #pendingFonts doc,
        lim = #lim doc
      }
    in
      (doc', newIdx)
    end

  fun resourceNameUsedInSubdict (st : PdfCos.store, resObj : PdfCos.obj,
                                 subKey : string, name : string) : bool =
    case PdfCos.resolve (st, resObj) of
      PdfCos.Dict rd =>
        (case PdfCos.dictGet (rd, subKey) of
           SOME subObj =>
             (case PdfCos.resolve (st, subObj) of
                PdfCos.Dict sd => Option.isSome (PdfCos.dictGet (sd, name))
              | _ => false)
         | NONE => false)
    | _ => false

  fun pickUniqueResourceName (doc : document, subKey : string, fallbackPrefix : string,
                              requested : string) : string =
    let
      val st = #st doc
      val base = if String.size requested = 0 then fallbackPrefix else requested
      fun isUsed cand =
        let
          val inShared =
            case #sharedResRef doc of
              SOME r => resourceNameUsedInSubdict (st, PdfCos.Ref r, subKey, cand)
            | NONE => false
          val inPages =
            Vector.exists (fn pg =>
              let
                val inOwn =
                  case PdfCos.lookup (st, PdfPage.pageRef pg) of
                    SOME (PdfCos.Dict pd) =>
                      (case PdfCos.dictGet (pd, "Resources") of
                         SOME rObj => resourceNameUsedInSubdict (st, rObj, subKey, cand)
                       | NONE => false)
                  | _ => false
                val inInh =
                  case PdfPageInternal.inheritedResources pg of
                    SOME ir => resourceNameUsedInSubdict (st, PdfCos.Dict ir, subKey, cand)
                  | NONE => false
              in
                inOwn orelse inInh
              end) (#pageVec doc)
        in
          inShared orelse inPages
        end
      fun tryCand (cand, k) =
        if not (isUsed cand) then cand
        else tryCand (base ^ "_" ^ PdfLex.formatInt k, k + 1)
    in
      tryCand (base, 1)
    end

  fun addToResDict (st : PdfCos.store, rd : (string * PdfCos.obj) list,
                    subKey : string, name : string, targetRef : PdfCos.obj_ref)
      : PdfCos.store * (string * PdfCos.obj) list =
    case PdfCos.dictGet (rd, subKey) of
      SOME (PdfCos.Ref subRef) =>
        (case PdfCos.lookup (st, subRef) of
           SOME (PdfCos.Dict sd) =>
             let val sd' = PdfCos.dictSet (sd, name, PdfCos.Ref targetRef)
             in (PdfCos.update (st, subRef, PdfCos.Dict sd'), rd) end
         | _ =>
             let val rd' = PdfCos.dictSet (rd, subKey, PdfCos.Dict [(name, PdfCos.Ref targetRef)])
             in (st, rd') end)
    | SOME (PdfCos.Dict sd) =>
        let
          val sd' = PdfCos.dictSet (sd, name, PdfCos.Ref targetRef)
        in
          (st, PdfCos.dictSet (rd, subKey, PdfCos.Dict sd'))
        end
    | _ =>
        (st, PdfCos.dictSet (rd, subKey, PdfCos.Dict [(name, PdfCos.Ref targetRef)]))

  fun registerResource (doc : document, stIn : PdfCos.store, subKey : string,
                        resName : string, targetRef : PdfCos.obj_ref,
                        extraPending : (PdfCos.obj_ref * PdfFont.font_handle) list) : document =
    let
      (* 1. Update sharedResRef if present *)
      val (st1, sharedUpdatedRefOpt) =
        case #sharedResRef doc of
          SOME sr =>
            (case PdfCos.lookup (stIn, sr) of
               SOME (PdfCos.Dict rd) =>
                 let
                   val (s', rd') = addToResDict (stIn, rd, subKey, resName, targetRef)
                 in
                   (PdfCos.update (s', sr, PdfCos.Dict rd'), SOME sr)
                 end
             | _ => (stIn, NONE))
        | NONE => (stIn, NONE)

      (* 2. Update any page whose /Resources is NOT already sharedUpdatedRefOpt *)
      val updatedResNums : IntSet.set ref =
        ref (case sharedUpdatedRefOpt of SOME r => IntSet.singleton (#objNum r) | NONE => IntSet.empty)

      fun alreadyUpdated r = IntSet.member (!updatedResNums, #objNum r)

      val st2 =
        Vector.foldl (fn (pg, stAcc) =>
          let val pRef = PdfPage.pageRef pg
          in
            case PdfCos.lookup (stAcc, pRef) of
              SOME (PdfCos.Dict pd) =>
                (case PdfCos.dictGet (pd, "Resources") of
                   SOME (PdfCos.Ref rRef) =>
                     if alreadyUpdated rRef then stAcc
                     else
                       (updatedResNums := IntSet.add (!updatedResNums, #objNum rRef);
                        case PdfCos.lookup (stAcc, rRef) of
                          SOME (PdfCos.Dict rd) =>
                            let val (s', rd') = addToResDict (stAcc, rd, subKey, resName, targetRef)
                            in PdfCos.update (s', rRef, PdfCos.Dict rd') end
                        | _ => stAcc)
                 | SOME (PdfCos.Dict rd) =>
                     let
                       val (s', rd') = addToResDict (stAcc, rd, subKey, resName, targetRef)
                       val pd' = PdfCos.dictSet (pd, "Resources", PdfCos.Dict rd')
                     in
                       PdfCos.update (s', pRef, PdfCos.Dict pd')
                     end
                 | NONE =>
                     let
                       val baseRd =
                         case PdfPageInternal.inheritedResources pg of
                           SOME ir => ir
                         | NONE => []
                       val (s', rd') = addToResDict (stAcc, baseRd, subKey, resName, targetRef)
                       val pd' = PdfCos.dictSet (pd, "Resources", PdfCos.Dict rd')
                     in
                       PdfCos.update (s', pRef, PdfCos.Dict pd')
                     end
                 | _ => stAcc)
            | _ => stAcc
          end) st1 (#pageVec doc)
    in
      {
        ver = #ver doc,
        st = st2,
        catRef = #catRef doc,
        infoRef = #infoRef doc,
        sharedResRef = #sharedResRef doc,
        pageVec = #pageVec doc,
        pendingFonts = #pendingFonts doc @ extraPending,
        lim = #lim doc
      }
    end

  fun addFont (doc : document, requestedName : string, fh : PdfFont.font_handle) : document * string =
    let
      val resName = pickUniqueResourceName (doc, "Font", "F", requestedName)
      val (st1, fontRef) = PdfCos.alloc (#st doc, PdfCos.Null)
      val (st2, extraPending) =
        if PdfFontInternal.isOpenType fh then
          (st1, [(fontRef, fh)])
        else
          (PdfFontInternal.embedIntoRef (st1, fontRef, fh), [])
      val doc' = registerResource (doc, st2, "Font", resName, fontRef, extraPending)
    in
      (doc', resName)
    end

  fun addImage (doc : document, requestedName : string, img : Image.t) : document * string =
    let
      val resName = pickUniqueResourceName (doc, "XObject", "Im", requestedName)
      val (st1, imgRef) = PdfImage.embedImage (#st doc, img)
      val doc' = registerResource (doc, st1, "XObject", resName, imgRef, [])
    in
      (doc', resName)
    end

  fun addJpeg (doc : document, requestedName : string, jpegBytes : Word8Vector.vector) : document * string =
    let
      val resName = pickUniqueResourceName (doc, "XObject", "Im", requestedName)
      val (st1, imgRef) = PdfImage.embedJpegBytes (#st doc, jpegBytes)
      val doc' = registerResource (doc, st1, "XObject", resName, imgRef, [])
    in
      (doc', resName)
    end

  fun addTiffG4 (doc : document, requestedName : string, tiffBytes : Word8Vector.vector) : document * string =
    let
      val resName = pickUniqueResourceName (doc, "XObject", "Im", requestedName)
      val (st1, imgRef) = PdfImage.embedTiffBilevelG4 (#st doc, tiffBytes)
      val doc' = registerResource (doc, st1, "XObject", resName, imgRef, [])
    in
      (doc', resName)
    end

  (* ---- Synchronizing single page update into store ---- *)

  fun serializeAnnotations (st0 : PdfCos.store, pageVec : PdfPage.page vector,
                            anns : PdfPage.annotation list) : PdfCos.store * PdfCos.obj list =
    let
      val nPages = Vector.length pageVec
      fun one (ann, (stAcc, acc)) =
        case ann of
          PdfPage.RawAnnot r => (stAcc, PdfCos.Ref r :: acc)
        | PdfPage.LinkUri {rect, uri} =>
            let
              val aDict = PdfCos.Dict [
                ("Type", PdfCos.Name "Annot"),
                ("Subtype", PdfCos.Name "Link"),
                ("Rect", PdfPageInternal.boxToObj rect),
                ("Border", PdfCos.Array (Vector.fromList [PdfCos.Int 0, PdfCos.Int 0, PdfCos.Int 0])),
                ("A", PdfCos.Dict [
                  ("Type", PdfCos.Name "Action"),
                  ("S", PdfCos.Name "URI"),
                  ("URI", PdfCos.Str (Byte.stringToBytes uri))
                ])
              ]
              val (s', r') = PdfCos.alloc (stAcc, aDict)
            in
              (s', PdfCos.Ref r' :: acc)
            end
        | PdfPage.LinkPage {rect, targetPage, targetY} =>
            if targetPage < 0 orelse targetPage >= nPages then
              PdfLex.fail PdfCos.MissingObject NONE
                ("LinkPage targetPage out of bounds: " ^ PdfLex.formatInt targetPage)
            else
              let
                val tRef = PdfPage.pageRef (Vector.sub (pageVec, targetPage))
                val yObj = case targetY of SOME y => PdfCos.Real y | NONE => PdfCos.Null
                val aDict = PdfCos.Dict [
                  ("Type", PdfCos.Name "Annot"),
                  ("Subtype", PdfCos.Name "Link"),
                  ("Rect", PdfPageInternal.boxToObj rect),
                  ("Border", PdfCos.Array (Vector.fromList [PdfCos.Int 0, PdfCos.Int 0, PdfCos.Int 0])),
                  ("Dest", PdfCos.Array (Vector.fromList [
                    PdfCos.Ref tRef, PdfCos.Name "XYZ", PdfCos.Null, yObj, PdfCos.Null
                  ]))
                ]
                val (s', r') = PdfCos.alloc (stAcc, aDict)
              in
                (s', PdfCos.Ref r' :: acc)
              end
      val (stFinal, revObjs) = List.foldl one (st0, []) anns
    in
      (stFinal, List.rev revObjs)
    end

  fun updatePage (doc : document, idx : int, f : PdfPage.page -> PdfPage.page) : document =
    let
      val origPage = getPage (doc, idx)
      val newPage = f origPage
      val pRef = PdfPage.pageRef newPage
      val st0 = #st doc
      val pd0 =
        case PdfCos.lookup (st0, pRef) of
          SOME (PdfCos.Dict d) => d
        | _ => PdfLex.fail PdfCos.MissingObject NONE "page dictionary missing from store"

      val pd1 =
        if PdfPageInternal.isBoxDirty newPage then
          PdfCos.dictSet (pd0, "MediaBox", PdfPageInternal.boxToObj (PdfPage.mediaBox newPage))
        else pd0

      val pd2 =
        if PdfPageInternal.isCropDirty newPage then
          case PdfPage.cropBox newPage of
            SOME cb => PdfCos.dictSet (pd1, "CropBox", PdfPageInternal.boxToObj cb)
          | NONE => PdfCos.dictRemove (pd1, "CropBox")
        else pd1

      val pd3 =
        if PdfPageInternal.isRotDirty newPage then
          let val rot = PdfPage.rotation newPage
          in
            if rot = 0 then PdfCos.dictRemove (pd2, "Rotate")
            else PdfCos.dictSet (pd2, "Rotate", PdfCos.Int rot)
          end
        else pd2

      val (st1, pd4) =
        if PdfPageInternal.isContentsDirty newPage then
          let
            val raw = PdfPage.contentBytes newPage
            val stmObj =
              if Word8Vector.length raw = 0 then
                PdfCos.Stream {
                  dict = [("Length", PdfCos.Int 0)],
                  rawData = raw
                }
              else
                let
                  val comp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} raw
                in
                  PdfCos.Stream {
                    dict = [
                      ("Filter", PdfCos.Name "FlateDecode"),
                      ("Length", PdfCos.Int (Word8Vector.length comp))
                    ],
                    rawData = comp
                  }
                end
            val (s', cRef) = PdfCos.alloc (st0, stmObj)
          in
            (s', PdfCos.dictSet (pd3, "Contents", PdfCos.Ref cRef))
          end
        else (st0, pd3)

      val (st2, pd5) =
        if PdfPageInternal.isAnnotsDirty newPage then
          let val anns = PdfPage.annotations newPage
          in
            if List.null anns then
              (st1, PdfCos.dictRemove (pd4, "Annots"))
            else
              let val (s', aRefs) = serializeAnnotations (st1, #pageVec doc, anns)
              in (s', PdfCos.dictSet (pd4, "Annots", PdfCos.Array (Vector.fromList aRefs))) end
          end
        else (st1, pd4)

      val anyDirty =
        PdfPageInternal.isBoxDirty newPage
        orelse PdfPageInternal.isCropDirty newPage
        orelse PdfPageInternal.isRotDirty newPage
        orelse PdfPageInternal.isContentsDirty newPage
        orelse PdfPageInternal.isAnnotsDirty newPage

      val st3 =
        if anyDirty then PdfCos.update (st2, pRef, PdfCos.Dict pd5)
        else st2

      val cleanPage = PdfPageInternal.clearDirty newPage
      val newVec = Vector.tabulate (Vector.length (#pageVec doc), fn i =>
        if i = idx then cleanPage else Vector.sub (#pageVec doc, i))
    in
      {
        ver = #ver doc,
        st = st3,
        catRef = #catRef doc,
        infoRef = #infoRef doc,
        sharedResRef = #sharedResRef doc,
        pageVec = newVec,
        pendingFonts = #pendingFonts doc,
        lim = #lim doc
      }
    end

  (* ---- XMP Metadata (ISO 16684-1 over lib/xml) ---- *)

  val buildXmpPacket = PdfXmpCore.buildXmpPacket
  val parseXmpPacket = PdfXmpCore.parseXmpPacket
  val wrapXmpPacket = PdfXmpCore.wrapXmpPacket

  fun xmpRawBytes (doc : document) : Word8Vector.vector option =
    let
      val st = #st doc
      val catDict = getCatalogDict (st, #catRef doc)
    in
      case PdfCos.dictGet (catDict, "Metadata") of
        NONE => NONE
      | SOME mObj =>
          (case PdfCos.resolve (st, mObj) of
             PdfCos.Stream {dict, rawData} =>
               SOME (PdfFilter.decodeStream (filterLimitsOf (#lim doc)) (st, dict, rawData))
           | _ => NONE)
    end

  fun xmpMetadata (doc : document) : xmp_info option =
    Option.map PdfXmpCore.parseXmpPacket (xmpRawBytes doc)

  fun attachXmpBytes (xmpBytes : Word8Vector.vector) (doc : document) : document =
    let
      val st0 = #st doc
      val catDict = getCatalogDict (st0, #catRef doc)
      (* ISO 32000-2 section 14.3.2 & PDF/A-4: /Metadata stream MUST remain uncompressed *)
      val stm = PdfCos.Stream {
        dict = [
          ("Type", PdfCos.Name "Metadata"),
          ("Subtype", PdfCos.Name "XML"),
          ("Length", PdfCos.Int (Word8Vector.length xmpBytes))
        ],
        rawData = xmpBytes
      }
      val (st1, metaRef) =
        case PdfCos.dictGet (catDict, "Metadata") of
          SOME (PdfCos.Ref r) => (PdfCos.update (st0, r, stm), r)
        | _ => PdfCos.alloc (st0, stm)
      val catDict' = PdfCos.dictSet (catDict, "Metadata", PdfCos.Ref metaRef)
      val st2 = PdfCos.update (st1, #catRef doc, PdfCos.Dict catDict')
    in
      {
        ver = #ver doc,
        st = st2,
        catRef = #catRef doc,
        infoRef = #infoRef doc,
        sharedResRef = #sharedResRef doc,
        pageVec = #pageVec doc,
        pendingFonts = #pendingFonts doc,
        lim = #lim doc
      }
    end

  fun withXmpMetadata (xmp : xmp_info) (doc : document) : document =
    attachXmpBytes (PdfXmpCore.buildXmpPacket xmp) doc

  (* ---- OutputIntents (ISO 32000-2 section 14.11.5 / PDF/A-4) ---- *)

  fun withOutputIntents (intents : output_intent list) (doc : document) : document =
    let
      val st0 = #st doc
      val catDict = getCatalogDict (st0, #catRef doc)
      fun buildOne (oi : output_intent, (stAcc, acc)) =
        let
          val prof = #destOutputProfile oi
          val (nComp, altName) =
            case Icc.dataSpace prof of
              Icc.Gray => (1, "DeviceGray")
            | Icc.Rgb => (3, "DeviceRGB")
            | Icc.Cmyk => (4, "DeviceCMYK")
            | _ => (3, "DeviceRGB")
          val rawIcc = Icc.toBytes prof
          val compIcc = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} rawIcc
          val iccStm = PdfCos.Stream {
            dict = [
              ("N", PdfCos.Int nComp),
              ("Alternate", PdfCos.Name altName),
              ("Filter", PdfCos.Name "FlateDecode"),
              ("Length", PdfCos.Int (Word8Vector.length compIcc))
            ],
            rawData = compIcc
          }
          val (st1, iccRef) = PdfCos.alloc (stAcc, iccStm)
          val base = [
            ("Type", PdfCos.Name "OutputIntent"),
            ("S", PdfCos.Name (#subtype oi)),
            ("OutputConditionIdentifier", PdfCos.Str (Byte.stringToBytes (#outputConditionIdentifier oi))),
            ("Info", PdfCos.Str (Byte.stringToBytes (#info oi))),
            ("DestOutputProfile", PdfCos.Ref iccRef)
          ]
          val oiDict =
            case #registryName oi of
              SOME rn => base @ [("RegistryName", PdfCos.Str (Byte.stringToBytes rn))]
            | NONE => base
          val (st2, oiRef) = PdfCos.alloc (st1, PdfCos.Dict oiDict)
        in
          (st2, PdfCos.Ref oiRef :: acc)
        end
      val (stFinal, revRefs) = List.foldl buildOne (st0, []) intents
      val catDict' =
        if List.null intents then PdfCos.dictRemove (catDict, "OutputIntents")
        else PdfCos.dictSet (catDict, "OutputIntents", PdfCos.Array (Vector.fromList (List.rev revRefs)))
      val stOut = PdfCos.update (stFinal, #catRef doc, PdfCos.Dict catDict')
    in
      {
        ver = #ver doc,
        st = stOut,
        catRef = #catRef doc,
        infoRef = #infoRef doc,
        sharedResRef = #sharedResRef doc,
        pageVec = #pageVec doc,
        pendingFonts = #pendingFonts doc,
        lim = #lim doc
      }
    end

  (* ---- Outlines / Bookmarks (ISO 32000-2 section 12.3.3) ---- *)

  fun withOutlines (items : outline_item list) (doc : document) : document =
    let
      val st0 = #st doc
      val catDict = getCatalogDict (st0, #catRef doc)
      val nPages = Vector.length (#pageVec doc)
    in
      if List.null items then
        let val st1 = PdfCos.update (st0, #catRef doc, PdfCos.Dict (PdfCos.dictRemove (catDict, "Outlines")))
        in
          {
            ver = #ver doc, st = st1, catRef = #catRef doc, infoRef = #infoRef doc,
            sharedResRef = #sharedResRef doc, pageVec = #pageVec doc,
            pendingFonts = #pendingFonts doc, lim = #lim doc
          }
        end
      else
        let
          val (st1, rootRef) = PdfCos.alloc (st0, PdfCos.Null)

          (* Build sibling list returning (store, itemRefs, visibleCountTotal) *)
          fun buildSiblings (stAcc : PdfCos.store, parentRef : PdfCos.obj_ref,
                             siblings : outline_item list)
              : PdfCos.store * PdfCos.obj_ref list * int =
            let
              (* Pre-allocate a ref for each sibling so Prev/Next can be linked cleanly *)
              val (stAlloc, refPairs) =
                List.foldl (fn (it, (s, acc)) =>
                  let val (s', r') = PdfCos.alloc (s, PdfCos.Null)
                  in (s', (it, r') :: acc) end) (stAcc, []) siblings
              val ordered = List.rev refPairs
              val refArr = Vector.fromList (List.map #2 ordered)
              val nSib = Vector.length refArr

              fun fillIdx (i, [], sCur, visAcc) = (sCur, visAcc)
                | fillIdx (i, (OutlineItem {title, targetPage, targetY, openByDefault, children}, myRef) :: rest,
                           sCur, visAcc) =
                    let
                      val () =
                        if targetPage < 0 orelse targetPage >= nPages then
                          PdfLex.fail PdfCos.MissingObject NONE
                            ("outline targetPage out of bounds: " ^ PdfLex.formatInt targetPage)
                        else ()
                      val targetRef = PdfPage.pageRef (Vector.sub (#pageVec doc, targetPage))
                      val yObj = case targetY of SOME y => PdfCos.Real y | NONE => PdfCos.Null
                      val destObj = PdfCos.Array (Vector.fromList [
                        PdfCos.Ref targetRef, PdfCos.Name "XYZ", PdfCos.Null, yObj, PdfCos.Null
                      ])
                      val (sAfterKids, kidRefs, kidVisCount) =
                        if List.null children then (sCur, [], 0)
                        else buildSiblings (sCur, myRef, children)
                      val prevEntries =
                        if i > 0 then [("Prev", PdfCos.Ref (Vector.sub (refArr, i - 1)))]
                        else []
                      val nextEntries =
                        if i + 1 < nSib then [("Next", PdfCos.Ref (Vector.sub (refArr, i + 1)))]
                        else []
                      val kidEntries =
                        case kidRefs of
                          [] => []
                        | firstK :: _ =>
                            let
                              val lastK = List.last kidRefs
                              val cntVal = if openByDefault then kidVisCount else ~kidVisCount
                            in
                              [("First", PdfCos.Ref firstK),
                               ("Last", PdfCos.Ref lastK),
                               ("Count", PdfCos.Int cntVal)]
                            end
                      val itemDict = PdfCos.Dict (
                        [("Title", PdfCos.Str (PdfCos.encodeUtf16BeTextString title)),
                         ("Parent", PdfCos.Ref parentRef),
                         ("Dest", destObj)]
                        @ prevEntries @ nextEntries @ kidEntries)
                      val sWritten = PdfCos.update (sAfterKids, myRef, itemDict)
                      val myContribution = 1 + (if openByDefault then kidVisCount else 0)
                    in
                      fillIdx (i + 1, rest, sWritten, visAcc + myContribution)
                    end
              val (stDone, visTotal) = fillIdx (0, ordered, stAlloc, 0)
            in
              (stDone, List.map #2 ordered, visTotal)
            end

          val (st2, topRefs, totalVis) = buildSiblings (st1, rootRef, items)
          val rootDict = PdfCos.Dict [
            ("Type", PdfCos.Name "Outlines"),
            ("First", PdfCos.Ref (List.hd topRefs)),
            ("Last", PdfCos.Ref (List.last topRefs)),
            ("Count", PdfCos.Int totalVis)
          ]
          val st3 = PdfCos.update (st2, rootRef, rootDict)
          val st4 = PdfCos.update (st3, #catRef doc,
                                   PdfCos.Dict (PdfCos.dictSet (catDict, "Outlines", PdfCos.Ref rootRef)))
        in
          {
            ver = #ver doc, st = st4, catRef = #catRef doc, infoRef = #infoRef doc,
            sharedResRef = #sharedResRef doc, pageVec = #pageVec doc,
            pendingFonts = #pendingFonts doc, lim = #lim doc
          }
        end
    end

  (* ---- Tagged PDF /StructTreeRoot (ISO 32000-2 section 14.7) ---- *)

  fun withStructTree (rootElem : struct_elem) (doc : document) : document =
    let
      val st0 = #st doc
      val catDict = getCatalogDict (st0, #catRef doc)
      val nPages = Vector.length (#pageVec doc)
      val (st1, structRootRef) = PdfCos.alloc (st0, PdfCos.Null)
      val parentMapRef : (int * int * PdfCos.obj_ref) list ref = ref []

      fun buildElem (stAcc : PdfCos.store, parentRef : PdfCos.obj_ref,
                     StructElem {role, lang, altText, pageIndex, mcid, children})
          : PdfCos.store * PdfCos.obj_ref =
        let
          val (stA, myRef) = PdfCos.alloc (stAcc, PdfCos.Null)
          val (stKids, revChildRefs) =
            List.foldl (fn (ch, (s, acc)) =>
              let val (s', r') = buildElem (s, myRef, ch)
              in (s', r' :: acc) end) (stA, []) children
          val childRefs = List.rev revChildRefs
          val pgEntries =
            case pageIndex of
              NONE => []
            | SOME idx =>
                if idx < 0 orelse idx >= nPages then
                  PdfLex.fail PdfCos.MissingObject NONE
                    ("StructElem pageIndex out of bounds: " ^ PdfLex.formatInt idx)
                else
                  let
                    val pRef = PdfPage.pageRef (Vector.sub (#pageVec doc, idx))
                    val () =
                      case mcid of
                        SOME m =>
                          if m < 0 then
                            PdfLex.fail PdfCos.SyntaxError NONE
                              ("negative StructElem MCID: " ^ PdfLex.formatInt m)
                          else if m > 1000000 then
                            PdfLex.fail PdfCos.LimitExceeded NONE
                              ("StructElem MCID exceeds limit: " ^ PdfLex.formatInt m)
                          else
                            parentMapRef := (idx, m, myRef) :: !parentMapRef
                      | NONE => ()
                  in
                    [("Pg", PdfCos.Ref pRef)]
                  end
          val langEntries =
            case lang of
              SOME l => [("Lang", PdfCos.Str (Byte.stringToBytes l))]
            | NONE => []
          val altEntries =
            case altText of
              SOME a => [("Alt", PdfCos.Str (PdfCos.encodeUtf16BeTextString a))]
            | NONE => []
          val kEntries =
            case (mcid, childRefs) of
              (NONE, []) => []
            | (SOME m, []) => [("K", PdfCos.Int m)]
            | (NONE, [c]) => [("K", PdfCos.Ref c)]
            | (NONE, cs) => [("K", PdfCos.Array (Vector.fromList (List.map PdfCos.Ref cs)))]
            | (SOME m, cs) =>
                [("K", PdfCos.Array (Vector.fromList (PdfCos.Int m :: List.map PdfCos.Ref cs)))]
          val dict = PdfCos.Dict (
            [("Type", PdfCos.Name "StructElem"),
             ("S", PdfCos.Name role),
             ("P", PdfCos.Ref parentRef)]
            @ pgEntries @ langEntries @ altEntries @ kEntries)
        in
          (PdfCos.update (stKids, myRef, dict), myRef)
        end

      val (st2, rootElemRef) = buildElem (st1, structRootRef, rootElem)

      (* Build /ParentTree grouped by pageIndex and attach /StructParents on referenced pages *)
      val byPage =
        List.foldl (fn ((pIdx, mcidVal, eRef), m) =>
          let
            val prev = case IntMap.find (m, pIdx) of SOME xs => xs | NONE => []
          in
            IntMap.insert (m, pIdx, (mcidVal, eRef) :: prev)
          end) IntMap.empty (!parentMapRef)

      val pageEntries = IntMap.toList byPage

      val (st3, numsRev, maxKey) =
        List.foldl (fn ((pIdx, items), (sAcc, nums, mk)) =>
          let
            val maxM = List.foldl (fn ((m, _), acc) => Int.max (m, acc)) ~1 items
            val arrLen = Int.max (0, maxM + 1)
            val arr = Array.array (arrLen, PdfCos.Null)
            val () = List.app (fn (m, r) =>
              if m >= 0 andalso m < arrLen then Array.update (arr, m, PdfCos.Ref r) else ()) items
            val (s1, arrRef) = PdfCos.alloc (sAcc, PdfCos.Array (Array.vector arr))
            val pRef = PdfPage.pageRef (Vector.sub (#pageVec doc, pIdx))
            val s2 =
              case PdfCos.lookup (s1, pRef) of
                SOME (PdfCos.Dict pd) =>
                  PdfCos.update (s1, pRef, PdfCos.Dict (PdfCos.dictSet (pd, "StructParents", PdfCos.Int pIdx)))
              | _ => s1
          in
            (s2, PdfCos.Ref arrRef :: PdfCos.Int pIdx :: nums, Int.max (mk, pIdx + 1))
          end) (st2, [], 0) pageEntries
      val numsAcc = List.rev numsRev

      val (st4, parentTreeRef) =
        PdfCos.alloc (st3, PdfCos.Dict [("Nums", PdfCos.Array (Vector.fromList numsAcc))])
      val structRootDict = PdfCos.Dict [
        ("Type", PdfCos.Name "StructTreeRoot"),
        ("K", PdfCos.Ref rootElemRef),
        ("ParentTree", PdfCos.Ref parentTreeRef),
        ("ParentTreeNextKey", PdfCos.Int maxKey)
      ]
      val st5 = PdfCos.update (st4, structRootRef, structRootDict)
      val cat1 = PdfCos.dictSet (catDict, "StructTreeRoot", PdfCos.Ref structRootRef)
      val cat2 = PdfCos.dictSet (cat1, "MarkInfo", PdfCos.Dict [("Marked", PdfCos.Bool true)])
      val st6 = PdfCos.update (st5, #catRef doc, PdfCos.Dict cat2)
    in
      {
        ver = #ver doc, st = st6, catRef = #catRef doc, infoRef = #infoRef doc,
        sharedResRef = #sharedResRef doc, pageVec = #pageVec doc,
        pendingFonts = #pendingFonts doc, lim = #lim doc
      }
    end

  (* ---- Unicode Text Extraction (ISO 32000-2 section 9.10) ---- *)

  datatype font_decoder =
      ToUnicodeDec of {
        codeWidth : int,
        tbl : int list IntMap.map
      }
    | SingleByteDec of int list vector

  fun buildSingleByteTable (baseFn : int -> int, diffsOpt : PdfCos.obj option, st : PdfCos.store)
      : int list vector =
    let
      val arr = Array.tabulate (256, fn i => [baseFn i])
      val () =
        case diffsOpt of
          NONE => ()
        | SOME dRaw =>
            (case PdfCos.resolve (st, dRaw) of
               PdfCos.Array elems =>
                 let
                   fun apply (i, curCode) =
                     if i >= Vector.length elems then ()
                     else
                       case PdfCos.resolve (st, Vector.sub (elems, i)) of
                         PdfCos.Int code => apply (i + 1, code)
                       | PdfCos.Name gname =>
                           (if curCode >= 0 andalso curCode < 256 then
                              case PdfCmap.glyphNameToUnicode gname of
                                SOME cps => Array.update (arr, curCode, cps)
                              | NONE => ()
                            else ();
                            apply (i + 1, curCode + 1))
                       | _ => apply (i + 1, curCode)
                 in
                   apply (0, 0)
                 end
             | _ => ())
    in
      Array.vector arr
    end

  fun buildFontDecoder (flim : PdfFilter.limits, st : PdfCos.store, fontObj : PdfCos.obj)
      : font_decoder =
    case PdfCos.resolve (st, fontObj) of
      PdfCos.Dict fd =>
        let
          val isType0 =
            case PdfCos.dictGet (fd, "Subtype") of
              SOME v =>
                (case PdfCos.resolve (st, v) of
                   PdfCos.Name "Type0" => true
                 | _ => false)
            | NONE => false
        in
          case PdfCos.dictGet (fd, "ToUnicode") of
            SOME tuObj =>
              (case PdfCos.resolve (st, tuObj) of
                 PdfCos.Stream {dict, rawData} =>
                   let
                     val rawCmap = PdfFilter.decodeStream flim (st, dict, rawData)
                     val {codeLens, entries} = PdfCmap.parseToUnicodeCMapFull rawCmap
                     val tbl = IntMap.fromList entries
                     val width =
                       if List.exists (fn l => l = 2) codeLens orelse isType0 then 2
                       else 1
                   in
                     ToUnicodeDec {codeWidth = width, tbl = tbl}
                   end
               | _ => SingleByteDec (buildSingleByteTable (PdfCmap.winAnsiToUnicode, NONE, st)))
          | NONE =>
              if isType0 then
                ToUnicodeDec {codeWidth = 2, tbl = IntMap.empty}
              else
                let
                  val baseFontName =
                    case PdfCos.dictGet (fd, "BaseFont") of
                      SOME v => (case PdfCos.asName (PdfCos.resolve (st, v)) of SOME s => s | NONE => "")
                    | NONE => ""
                  val defaultBaseFn =
                    if baseFontName = "Symbol" then PdfCmap.symbolToUnicode
                    else if baseFontName = "ZapfDingbats" then PdfCmap.zapfToUnicode
                    else PdfCmap.winAnsiToUnicode
                in
                  case PdfCos.dictGet (fd, "Encoding") of
                    NONE => SingleByteDec (buildSingleByteTable (defaultBaseFn, NONE, st))
                  | SOME encRaw =>
                      (case PdfCos.resolve (st, encRaw) of
                         PdfCos.Name "WinAnsiEncoding" =>
                           SingleByteDec (buildSingleByteTable (PdfCmap.winAnsiToUnicode, NONE, st))
                       | PdfCos.Name "MacRomanEncoding" =>
                           SingleByteDec (buildSingleByteTable (PdfCmap.macRomanToUnicode, NONE, st))
                       | PdfCos.Name "StandardEncoding" =>
                           SingleByteDec (buildSingleByteTable (PdfCmap.standardEncToUnicode, NONE, st))
                       | PdfCos.Dict ed =>
                           let
                             val baseFn =
                               case PdfCos.dictGet (ed, "BaseEncoding") of
                                 SOME bv =>
                                   (case PdfCos.resolve (st, bv) of
                                      PdfCos.Name "MacRomanEncoding" => PdfCmap.macRomanToUnicode
                                    | PdfCos.Name "StandardEncoding" => PdfCmap.standardEncToUnicode
                                    | _ => PdfCmap.winAnsiToUnicode)
                               | NONE => defaultBaseFn
                           in
                             SingleByteDec (buildSingleByteTable (baseFn, PdfCos.dictGet (ed, "Differences"), st))
                           end
                       | _ => SingleByteDec (buildSingleByteTable (defaultBaseFn, NONE, st)))
                end
        end
    | _ => SingleByteDec (buildSingleByteTable (PdfCmap.winAnsiToUnicode, NONE, st))

  fun decodeTextBytes (decOpt : font_decoder option, bytes : Word8Vector.vector) : string * int =
    let
      val n = Word8Vector.length bytes
      val b = PdfLex.mkBuf (n * 2)
      val charCountRef = ref 0
      fun emitCps cps =
        List.app (fn cp =>
          if Utf8.isScalar cp andalso cp <> 0 then (
            charCountRef := !charCountRef + 1;
            if cp < 0x80 then PdfLex.bufPushIntByte (b, cp)
            else PdfLex.bufPushString (b, Utf8.encode cp)
          ) else ()) cps
    in
      case decOpt of
        SOME (ToUnicodeDec {codeWidth = 2, tbl}) =>
          let
            fun lp i =
              if i + 1 >= n then ()
              else
                let
                  val code = Binary.getU16BE (bytes, i)
                in
                  (case IntMap.find (tbl, code) of
                     SOME cps => emitCps cps
                   | NONE =>
                       if code >= 0x20 andalso code <= 0x7E then emitCps [code] else ());
                  lp (i + 2)
                end
          in
            lp 0;
            (Byte.bytesToString (PdfLex.bufToVector b), !charCountRef)
          end
      | SOME (ToUnicodeDec {codeWidth = _, tbl}) =>
          let
            fun lp i =
              if i >= n then ()
              else
                let val code = Word8.toInt (Word8Vector.sub (bytes, i))
                in
                  (case IntMap.find (tbl, code) of
                     SOME cps => emitCps cps
                   | NONE => emitCps [PdfCmap.winAnsiToUnicode code]);
                  lp (i + 1)
                end
          in
            lp 0;
            (Byte.bytesToString (PdfLex.bufToVector b), !charCountRef)
          end
      | SOME (SingleByteDec tbl) =>
          let
            fun lp i =
              if i >= n then ()
              else
                let val code = Word8.toInt (Word8Vector.sub (bytes, i))
                in
                  emitCps (Vector.sub (tbl, code));
                  lp (i + 1)
                end
          in
            lp 0;
            (Byte.bytesToString (PdfLex.bufToVector b), !charCountRef)
          end
      | NONE =>
          let
            fun lp i =
              if i >= n then ()
              else
                let val code = Word8.toInt (Word8Vector.sub (bytes, i))
                in
                  emitCps [PdfCmap.winAnsiToUnicode code];
                  lp (i + 1)
                end
          in
            lp 0;
            (Byte.bytesToString (PdfLex.bufToVector b), !charCountRef)
          end
    end

  fun extractPageText (doc : document, idx : int) : string =
    let
      val pg = getPage (doc, idx)
      val st = finalize doc
      val lim = #lim doc
      val flim = filterLimitsOf lim
      val maxDepth = #maxRefDepth lim
      val maxOutBytes = #maxStreamBytes lim
      val rootRes = effectivePageResources (st, pg)

      val outBuf = PdfLex.mkBuf 256
      val hasOutRef = ref false
      val lastCharRef = ref #"\000"
      val lastTextYRef : real option ref = ref NONE
      val lastEndXRef : real ref = ref 0.0
      val formCallsRef : int ref = ref 0
      val fontCacheRef : font_decoder IntMap.map ref = ref IntMap.empty
      val maxFormCalls = 1024
      val maxGStateDepth = 256

      fun appendStr (s : string) : unit =
        let val sz = String.size s
        in
          if sz = 0 then ()
          else if sz > maxOutBytes - PdfLex.bufLength outBuf then
            PdfLex.fail PdfCos.LimitExceeded NONE "extracted page text exceeds maxStreamBytes"
          else (
            PdfLex.bufPushString (outBuf, s);
            hasOutRef := true;
            lastCharRef := String.sub (s, sz - 1)
          )
        end

      fun emitNewline () : unit =
        if !hasOutRef andalso !lastCharRef <> #"\n" then appendStr "\n"
        else ()

      fun emitSpace () : unit =
        if !hasOutRef andalso !lastCharRef <> #" " andalso !lastCharRef <> #"\n"
           andalso !lastCharRef <> #"\t"
        then appendStr " "
        else ()

      fun resolveWithLastRef (ob : PdfCos.obj) : int option * PdfCos.obj =
        let
          fun go (visited, depth, lastNumOpt, cur) =
            case cur of
              PdfCos.Ref r =>
                if IntSet.member (visited, #objNum r) then
                  PdfLex.fail PdfCos.CyclicReference NONE
                    ("cyclic indirect reference at object " ^ PdfLex.formatInt (#objNum r))
                else if depth >= maxDepth then
                  PdfLex.fail PdfCos.CyclicReference NONE
                    "indirect reference resolution depth exceeded"
                else
                  (case PdfCos.lookup (st, r) of
                     NONE => (SOME (#objNum r), PdfCos.Null)
                   | SOME target =>
                       go (IntSet.add (visited, #objNum r), depth + 1, SOME (#objNum r), target))
            | other => (lastNumOpt, other)
        in
          go (IntSet.empty, 0, NONE, ob)
        end

      fun processStream (depth : int, activeForms : IntSet.set,
                         resDict : (string * PdfCos.obj) list,
                         contentBytes : Word8Vector.vector) : unit =
        if depth > 16 then
          PdfLex.fail PdfCos.LimitExceeded NONE "Form XObject nesting depth exceeded"
        else
          let
            val ops =
              (PdfContent.parse contentBytes)
              handle e as PdfCos.PdfError {code = PdfCos.LimitExceeded, ...} => raise e
                   | e as PdfCos.PdfError {code = PdfCos.CyclicReference, ...} => raise e
                   | PdfCos.PdfError _ => []
            val fontDict : (string * PdfCos.obj) list =
              case PdfCos.dictGet (resDict, "Font") of
                SOME fObj =>
                  (case PdfCos.resolveMax maxDepth (st, fObj) of
                     PdfCos.Dict fd => fd
                   | _ => [])
              | NONE => []
            fun lookupFont nm =
              case PdfCos.dictGet (fontDict, nm) of
                NONE => NONE
              | SOME fVal =>
                  let val (numOpt, resolvedF) = resolveWithLastRef fVal
                  in
                    case numOpt of
                      SOME num =>
                        (case IntMap.find (!fontCacheRef, num) of
                           SOME dec => SOME dec
                         | NONE =>
                             let val dec = buildFontDecoder (flim, st, resolvedF)
                             in
                               fontCacheRef := IntMap.insert (!fontCacheRef, num, dec);
                               SOME dec
                             end)
                    | NONE => SOME (buildFontDecoder (flim, st, resolvedF))
                  end

            val xobjDict : (string * PdfCos.obj) list =
              case PdfCos.dictGet (resDict, "XObject") of
                SOME xObj =>
                  (case PdfCos.resolveMax maxDepth (st, xObj) of
                     PdfCos.Dict xd => xd
                   | _ => [])
              | NONE => []

            val curFontRef : font_decoder option ref = ref NONE
            val fontSizeRef : real ref = ref 12.0
            val leadingRef : real ref = ref 0.0
            val gStackRef : (font_decoder option * real * real) list ref = ref []
            val gDepthRef : int ref = ref 0
            val tlmRef : Geom2d.matrix ref = ref Geom2d.identity
            val tmRef : Geom2d.matrix ref = ref Geom2d.identity

            fun isFiniteMat ({a, b, c, d, e, f} : Geom2d.matrix) : bool =
              Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c
              andalso Real.isFinite d andalso Real.isFinite e andalso Real.isFinite f

            fun moveText (tx : real, ty : real) : unit =
              if not (Real.isFinite tx andalso Real.isFinite ty) then ()
              else
                let
                  val {a, b, c, d, e, f} = !tlmRef
                  val ne = tx * a + ty * c + e
                  val nf = tx * b + ty * d + f
                in
                  if Real.isFinite ne andalso Real.isFinite nf then
                    let val m' = {a = a, b = b, c = c, d = d, e = ne, f = nf}
                    in
                      tlmRef := m';
                      tmRef := m'
                    end
                  else ()
                end

            fun showBytes (bs : Word8Vector.vector) : unit =
              let val (s, nChars) = decodeTextBytes (!curFontRef, bs)
              in
                if String.size s > 0 then
                  let
                    val {a, b, c, d, e = tmX, f = tmY} = !tmRef
                    val scale = Math.sqrt (a * a + b * b)
                    val effSize =
                      if Real.isFinite scale andalso scale > 1.0e~6 then
                        (!fontSizeRef) * scale
                      else !fontSizeRef
                    val () =
                      case !lastTextYRef of
                        NONE => ()
                      | SOME py =>
                          if Real.abs (tmY - py) > 1.5 then emitNewline ()
                          else if tmX > !lastEndXRef + effSize * 0.25 then emitSpace ()
                          else ()
                    val () = appendStr s
                    val newX = tmX + Real.fromInt nChars * effSize * 0.45
                  in
                    lastTextYRef := SOME tmY;
                    lastEndXRef := newX;
                    if Real.isFinite newX then
                      tmRef := {a = a, b = b, c = c, d = d, e = newX, f = tmY}
                    else ()
                  end
                else ()
              end

            fun step opCode =
              case opCode of
                PdfContent.Save => (
                  if !gDepthRef >= maxGStateDepth then
                    PdfLex.fail PdfCos.LimitExceeded NONE
                      "graphics state stack depth exceeded in extractPageText"
                  else ();
                  gDepthRef := !gDepthRef + 1;
                  gStackRef := (!curFontRef, !fontSizeRef, !leadingRef) :: !gStackRef
                )
              | PdfContent.Restore =>
                  (case !gStackRef of
                     [] => ()
                   | (cf, fs, ld) :: rest => (
                       curFontRef := cf;
                       fontSizeRef := fs;
                       leadingRef := ld;
                       gStackRef := rest;
                       gDepthRef := !gDepthRef - 1
                     ))
              | PdfContent.BeginText => (
                  tlmRef := Geom2d.identity;
                  tmRef := Geom2d.identity
                )
              | PdfContent.EndText => ()
              | PdfContent.SetFont (nm, sz) => (
                  curFontRef := lookupFont nm;
                  fontSizeRef := (if Real.isFinite sz andalso sz > 0.0 then sz else 12.0)
                )
              | PdfContent.SetLeading tl =>
                  if Real.isFinite tl then leadingRef := tl else ()
              | PdfContent.MoveText (tx, ty) => moveText (tx, ty)
              | PdfContent.MoveTextSetLeading (tx, ty) => (
                  if Real.isFinite ty then leadingRef := ~ty else ();
                  moveText (tx, ty)
                )
              | PdfContent.SetTextMatrix m =>
                  if isFiniteMat m then (tlmRef := m; tmRef := m) else ()
              | PdfContent.NextLine => (
                  moveText (0.0, ~(!leadingRef));
                  emitNewline ()
                )
              | PdfContent.ShowText bs => showBytes bs
              | PdfContent.NextLineShowText bs => (
                  moveText (0.0, ~(!leadingRef));
                  emitNewline ();
                  showBytes bs
                )
              | PdfContent.NextLineSpacingShowText (_, _, bs) => (
                  moveText (0.0, ~(!leadingRef));
                  emitNewline ();
                  showBytes bs
                )
              | PdfContent.ShowTextAdjusted items =>
                  List.app (fn it =>
                    case it of
                      PdfContent.TjText bs => showBytes bs
                    | PdfContent.TjAdjust adj =>
                        if Real.isFinite adj andalso adj <= ~180.0 then emitSpace () else ()) items
              | PdfContent.PaintXObject xName =>
                  (case PdfCos.dictGet (xobjDict, xName) of
                     NONE => ()
                   | SOME xRaw =>
                       let val (xNumOpt, xResolved) = resolveWithLastRef xRaw
                       in
                         case xResolved of
                           PdfCos.Stream {dict = xd, rawData = xData} =>
                             (case PdfCos.dictGet (xd, "Subtype") of
                                SOME sv =>
                                  (case PdfCos.resolveMax maxDepth (st, sv) of
                                     PdfCos.Name "Form" =>
                                       let
                                         val () =
                                           case xNumOpt of
                                             SOME xNum =>
                                               if IntSet.member (activeForms, xNum) then
                                                 PdfLex.fail PdfCos.CyclicReference NONE
                                                   ("cyclic Form XObject /Do reference at object "
                                                    ^ PdfLex.formatInt xNum)
                                               else ()
                                           | NONE => ()
                                         val () = (
                                           formCallsRef := !formCallsRef + 1;
                                           if !formCallsRef > maxFormCalls then
                                             PdfLex.fail PdfCos.LimitExceeded NONE
                                               "Form XObject /Do invocation count exceeded limit"
                                           else ()
                                         )
                                         val activeForms' =
                                           case xNumOpt of
                                             SOME xNum => IntSet.add (activeForms, xNum)
                                           | NONE => activeForms
                                         val formBytes = PdfFilter.decodeStream flim (st, xd, xData)
                                         val formRes =
                                           case PdfCos.dictGet (xd, "Resources") of
                                             SOME fr =>
                                               (case PdfCos.resolveMax maxDepth (st, fr) of
                                                  PdfCos.Dict fd => fd
                                                | _ => resDict)
                                           | NONE => resDict
                                       in
                                         processStream (depth + 1, activeForms', formRes, formBytes)
                                       end
                                   | _ => ())
                              | NONE => ())
                         | _ => ()
                       end)
              | _ => ()
          in
            List.app step ops
          end

      val () = processStream (0, IntSet.empty, rootRes, PdfPage.contentBytes pg)
    in
      Byte.bytesToString (PdfLex.bufToVector outBuf)
    end
end

(* Implements: PDF *)
structure Pdf : PDF =
struct
  datatype version = datatype PdfDocInternal.version
  datatype xref_mode = datatype PdfDocInternal.xref_mode
  type xmp_info = PdfDocInternal.xmp_info
  datatype outline_item = datatype PdfDocInternal.outline_item
  type output_intent = PdfDocInternal.output_intent
  datatype struct_elem = datatype PdfDocInternal.struct_elem
  type limits = PdfDocInternal.limits
  type write_options = PdfDocInternal.write_options
  type document = PdfDocInternal.document

  val defaultLimits = PdfDocInternal.defaultLimits
  val defaultWriteOptions = PdfDocInternal.defaultWriteOptions
  val emptyXmp = PdfDocInternal.emptyXmp

  val empty = PdfDocInternal.empty
  val emptyWith = PdfDocInternal.emptyWith
  val parse = PdfDocInternal.parse
  val parseWithLimits = PdfDocInternal.parseWithLimits
  val openFile = PdfDocInternal.openFile
  val openFileWithLimits = PdfDocInternal.openFileWithLimits
  val write = PdfDocInternal.write
  val writeWith = PdfDocInternal.writeWith
  val writeFile = PdfDocInternal.writeFile
  val writeAtomic = PdfDocInternal.writeAtomic
  val toPretty = PdfDocInternal.toPretty
  val writeIncremental = PdfDocInternal.writeIncremental

  val version = PdfDocInternal.version
  val store = PdfDocInternal.store
  val withStore = PdfDocInternal.withStore
  val catalogRef = PdfDocInternal.catalogRef
  val pageCount = PdfDocInternal.pageCount
  val pages = PdfDocInternal.pages
  val getPage = PdfDocInternal.getPage
  val addBlankPage = PdfDocInternal.addBlankPage
  val addFont = PdfDocInternal.addFont
  val addImage = PdfDocInternal.addImage
  val addJpeg = PdfDocInternal.addJpeg
  val addTiffG4 = PdfDocInternal.addTiffG4
  val updatePage = PdfDocInternal.updatePage

  val xmpMetadata = PdfDocInternal.xmpMetadata
  val withXmpMetadata = PdfDocInternal.withXmpMetadata
  val withOutputIntents = PdfDocInternal.withOutputIntents
  val withOutlines = PdfDocInternal.withOutlines
  val withStructTree = PdfDocInternal.withStructTree
  val extractPageText = PdfDocInternal.extractPageText
  val buildXmpPacket = PdfDocInternal.buildXmpPacket
  val parseXmpPacket = PdfDocInternal.parseXmpPacket
  val wrapXmpPacket = PdfDocInternal.wrapXmpPacket
  val xmpRawBytes = PdfDocInternal.xmpRawBytes
  val attachXmpBytes = PdfDocInternal.attachXmpBytes
end
