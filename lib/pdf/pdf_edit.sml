(* PDF structural editing: merge, split/extract, reorder, rotate, Form XObject
   imposition/stamping, and mark-and-sweep COS garbage collection. *)

(* Implements: PDF_EDIT *)
structure PdfEdit :> PDF_EDIT =
struct
  datatype layer = Underlay | Overlay

  (* ---- Cycle-safe deep object graph remapper across COS stores ---- *)

  fun isPageOrPagesDict (ob : PdfCos.obj) : bool =
    case ob of
      PdfCos.Dict d =>
        (case PdfCos.dictGet (d, "Type") of
           SOME (PdfCos.Name "Page") => true
         | SOME (PdfCos.Name "Pages") => true
         | _ => false)
    | _ => false

  fun copyObj (srcSt : PdfCos.store,
               dstStRef : PdfCos.store ref,
               refMapRef : PdfCos.obj_ref PdfCmap.imap ref,
               ob : PdfCos.obj) : PdfCos.obj =
    case ob of
      PdfCos.Null => PdfCos.Null
    | PdfCos.Bool b => PdfCos.Bool b
    | PdfCos.Int n => PdfCos.Int n
    | PdfCos.Real r => PdfCos.Real r
    | PdfCos.Str v => PdfCos.Str v
    | PdfCos.Name s => PdfCos.Name s
    | PdfCos.Array arr =>
        PdfCos.Array (Vector.map (fn el => copyObj (srcSt, dstStRef, refMapRef, el)) arr)
    | PdfCos.Dict entries =>
        PdfCos.Dict (List.map (fn (k, v) => (k, copyObj (srcSt, dstStRef, refMapRef, v))) entries)
    | PdfCos.Stream {dict, rawData} =>
        let
          val d' = List.map (fn (k, v) => (k, copyObj (srcSt, dstStRef, refMapRef, v))) dict
        in
          PdfCos.Stream {dict = d', rawData = rawData}
        end
    | PdfCos.Ref r =>
        (case PdfCmap.imapFind (!refMapRef, #objNum r) of
           SOME dstR => PdfCos.Ref dstR
         | NONE =>
             (case PdfCos.lookup (srcSt, r) of
                NONE => PdfCos.Null
              | SOME target =>
                  (* Never pull in un-selected /Page or /Pages trees via back-pointers *)
                  if isPageOrPagesDict target then PdfCos.Null
                  else
                    let
                      val (st1, dstR) = PdfCos.alloc (!dstStRef, PdfCos.Null)
                      val () = dstStRef := st1
                      val () = refMapRef := PdfCmap.imapInsert (!refMapRef, #objNum r, dstR)
                      val copiedTarget = copyObj (srcSt, dstStRef, refMapRef, target)
                      val () = dstStRef := PdfCos.update (!dstStRef, dstR, copiedTarget)
                    in
                      PdfCos.Ref dstR
                    end))

  fun copyPageInto (srcSt : PdfCos.store,
                    dstStRef : PdfCos.store ref,
                    refMapRef : PdfCos.obj_ref PdfCmap.imap ref,
                    dstPagesRef : PdfCos.obj_ref,
                    dstPageRef : PdfCos.obj_ref,
                    pg : PdfPage.page) : unit =
    let
      val srcRef = PdfPage.pageRef pg
      val srcDict =
        case PdfCos.lookup (srcSt, srcRef) of
          SOME (PdfCos.Dict d) => d
        | _ => []
      val d0 = PdfCos.dictRemove (PdfCos.dictRemove (srcDict, "Parent"), "StructParents")
      (* Materialize inherited MediaBox, CropBox, Rotate, and Resources directly on copied page *)
      val d1 =
        case PdfCos.dictGet (d0, "MediaBox") of
          SOME _ => d0
        | NONE => PdfCos.dictSet (d0, "MediaBox", PdfPageInternal.boxToObj (PdfPage.mediaBox pg))
      val d2 =
        case (PdfCos.dictGet (d1, "CropBox"), PdfPage.cropBox pg) of
          (NONE, SOME cb) => PdfCos.dictSet (d1, "CropBox", PdfPageInternal.boxToObj cb)
        | _ => d1
      val d3 =
        case PdfCos.dictGet (d2, "Rotate") of
          SOME _ => d2
        | NONE =>
            let val rot = PdfPage.rotation pg
            in if rot <> 0 then PdfCos.dictSet (d2, "Rotate", PdfCos.Int rot) else d2 end
      val d4 =
        case PdfCos.dictGet (d3, "Resources") of
          SOME _ =>
            (case PdfPageInternal.inheritedResources pg of
               SOME _ =>
                 PdfCos.dictSet (d3, "Resources",
                   PdfCos.Dict (PdfDocInternal.effectivePageResources (srcSt, pg)))
             | NONE => d3)
        | NONE =>
            PdfCos.dictSet (d3, "Resources",
              PdfCos.Dict (PdfDocInternal.effectivePageResources (srcSt, pg)))
      val d5 = PdfCos.dictSet (d4, "Type", PdfCos.Name "Page")
      val copiedEntries =
        List.map (fn (k, v) => (k, copyObj (srcSt, dstStRef, refMapRef, v))) d5
      val finalDict = PdfCos.dictSet (copiedEntries, "Parent", PdfCos.Ref dstPagesRef)
    in
      dstStRef := PdfCos.update (!dstStRef, dstPageRef, PdfCos.Dict finalDict)
    end

  (* ---- merge ---- *)

  fun merge (docs : Pdf.document list) : Pdf.document =
    let
      val dstSt0 = PdfCos.emptyStore
      val (dstSt1, catRef) = PdfCos.alloc (dstSt0, PdfCos.Null)
      val (dstSt2, pagesRef) = PdfCos.alloc (dstSt1, PdfCos.Null)
      val dstStRef = ref dstSt2
      val allPageRefsRef : PdfCos.obj_ref list ref = ref []

      fun appendDoc (doc : Pdf.document) : unit =
        let
          val srcSt = PdfDocInternal.finalize doc
          val pVec = Pdf.pages doc
          val n = Vector.length pVec
          val refMapRef : PdfCos.obj_ref PdfCmap.imap ref = ref PdfCmap.E
          (* Pre-allocate destination refs for all pages of this doc so internal links remap *)
          val dstRefs =
            Vector.tabulate (n, fn i =>
              let
                val pg = Vector.sub (pVec, i)
                val srcR = PdfPage.pageRef pg
                val (s', dstR) = PdfCos.alloc (!dstStRef, PdfCos.Null)
              in
                dstStRef := s';
                refMapRef := PdfCmap.imapInsert (!refMapRef, #objNum srcR, dstR);
                dstR
              end)
          fun copyLoop i =
            if i >= n then ()
            else (
              copyPageInto (srcSt, dstStRef, refMapRef, pagesRef,
                            Vector.sub (dstRefs, i), Vector.sub (pVec, i));
              allPageRefsRef := Vector.sub (dstRefs, i) :: !allPageRefsRef;
              copyLoop (i + 1)
            )
        in
          copyLoop 0
        end

      val () = List.app appendDoc docs
      val pageRefs = List.rev (!allPageRefsRef)
      val pagesDict = PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Kids", PdfCos.Array (Vector.fromList (List.map PdfCos.Ref pageRefs))),
        ("Count", PdfCos.Int (List.length pageRefs))
      ]
      val () = dstStRef := PdfCos.update (!dstStRef, pagesRef, pagesDict)
      val () = dstStRef := PdfCos.update (!dstStRef, catRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Catalog"),
        ("Pages", PdfCos.Ref pagesRef)
      ])
      val ver =
        if List.exists (fn d => Pdf.version d = Pdf.Pdf2_0) docs then Pdf.Pdf2_0
        else if List.null docs then Pdf.Pdf2_0
        else Pdf.Pdf1_7
    in
      PdfDocInternal.fromParts {
        version = ver,
        store = !dstStRef,
        catalogRef = catRef,
        trailerInfo = NONE,
        sharedResRef = NONE,
        limits = Pdf.defaultLimits
      }
    end

  (* ---- extractPages ---- *)

  fun extractPages (doc : Pdf.document, indices : int list) : Pdf.document =
    let
      val nPages = Pdf.pageCount doc
      val () =
        List.app (fn idx =>
          if idx < 0 orelse idx >= nPages then
            PdfLex.fail PdfCos.MissingObject NONE
              ("extractPages index out of bounds: " ^ PdfLex.formatInt idx)
          else ()) indices
      val srcSt = PdfDocInternal.finalize doc
      val dstSt0 = PdfCos.emptyStore
      val (dstSt1, catRef) = PdfCos.alloc (dstSt0, PdfCos.Null)
      val (dstSt2, pagesRef) = PdfCos.alloc (dstSt1, PdfCos.Null)
      val dstStRef = ref dstSt2
      val refMapRef : PdfCos.obj_ref PdfCmap.imap ref = ref PdfCmap.E

      (* Allocate a distinct page ref per output slot; first occurrence maps srcPageRef *)
      val slots =
        List.map (fn idx =>
          let
            val pg = Pdf.getPage (doc, idx)
            val srcR = PdfPage.pageRef pg
            val (s', dstR) = PdfCos.alloc (!dstStRef, PdfCos.Null)
            val () = dstStRef := s'
            val () =
              case PdfCmap.imapFind (!refMapRef, #objNum srcR) of
                SOME _ => ()
              | NONE => refMapRef := PdfCmap.imapInsert (!refMapRef, #objNum srcR, dstR)
          in
            (pg, dstR)
          end) indices

      val () =
        List.app (fn (pg, dstR) =>
          copyPageInto (srcSt, dstStRef, refMapRef, pagesRef, dstR, pg)) slots

      val outRefs = List.map #2 slots
      val () = dstStRef := PdfCos.update (!dstStRef, pagesRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Kids", PdfCos.Array (Vector.fromList (List.map PdfCos.Ref outRefs))),
        ("Count", PdfCos.Int (List.length outRefs))
      ])
      val () = dstStRef := PdfCos.update (!dstStRef, catRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Catalog"),
        ("Pages", PdfCos.Ref pagesRef)
      ])
    in
      PdfDocInternal.fromParts {
        version = Pdf.version doc,
        store = !dstStRef,
        catalogRef = catRef,
        trailerInfo = NONE,
        sharedResRef = NONE,
        limits = Pdf.defaultLimits
      }
    end

  (* ---- reorderPages ---- *)

  fun reorderPages (doc : Pdf.document, order : int list) : Pdf.document =
    let
      val n = Pdf.pageCount doc
      val () =
        if List.length order <> n then
          PdfLex.fail PdfCos.SyntaxError NONE "reorderPages length does not match page count"
        else ()
      val seen = Array.array (n, false)
      val () =
        List.app (fn idx =>
          if idx < 0 orelse idx >= n then
            PdfLex.fail PdfCos.MissingObject NONE
              ("reorderPages index out of bounds: " ^ PdfLex.formatInt idx)
          else if Array.sub (seen, idx) then
            PdfLex.fail PdfCos.SyntaxError NONE
              ("duplicate page index in reorderPages: " ^ PdfLex.formatInt idx)
          else
            Array.update (seen, idx, true)) order

      val st0 = PdfDocInternal.finalize doc
      val catRef = Pdf.catalogRef doc
      val catDict =
        case PdfCos.lookup (st0, catRef) of
          SOME (PdfCos.Dict d) => d
        | _ => PdfLex.fail PdfCos.MissingObject NONE "document /Catalog missing"
      val pagesRef =
        case PdfCos.dictGet (catDict, "Pages") of
          SOME (PdfCos.Ref r) => r
        | _ => PdfLex.fail PdfCos.MissingObject NONE "document /Pages missing"

      val orderedPages = List.map (fn idx => Pdf.getPage (doc, idx)) order
      val orderedRefs = List.map PdfPage.pageRef orderedPages

      (* Materialize any inherited page attributes and reparent directly under pagesRef *)
      val st1 =
        List.foldl (fn (pg, stAcc) =>
          let val pRef = PdfPage.pageRef pg
          in
            case PdfCos.lookup (stAcc, pRef) of
              SOME (PdfCos.Dict pd) =>
                let
                  val pd1 = PdfCos.dictSet (pd, "Parent", PdfCos.Ref pagesRef)
                  val pd2 =
                    case PdfCos.dictGet (pd1, "MediaBox") of
                      SOME _ => pd1
                    | NONE => PdfCos.dictSet (pd1, "MediaBox", PdfPageInternal.boxToObj (PdfPage.mediaBox pg))
                  val pd3 =
                    case (PdfCos.dictGet (pd2, "Resources"), PdfPageInternal.inheritedResources pg) of
                      (NONE, SOME _) =>
                        PdfCos.dictSet (pd2, "Resources",
                          PdfCos.Dict (PdfDocInternal.effectivePageResources (stAcc, pg)))
                    | _ => pd2
                in
                  PdfCos.update (stAcc, pRef, PdfCos.Dict pd3)
                end
            | _ => stAcc
          end) st0 orderedPages

      val pagesDict =
        case PdfCos.lookup (st1, pagesRef) of
          SOME (PdfCos.Dict d) => d
        | _ => [("Type", PdfCos.Name "Pages")]
      val pagesDict' =
        PdfCos.dictSet (
          PdfCos.dictSet (pagesDict, "Kids", PdfCos.Array (Vector.fromList (List.map PdfCos.Ref orderedRefs))),
          "Count", PdfCos.Int n)
      val st2 = PdfCos.update (st1, pagesRef, PdfCos.Dict pagesDict')
    in
      PdfDocInternal.fromParts {
        version = Pdf.version doc,
        store = st2,
        catalogRef = catRef,
        trailerInfo = PdfDocInternal.trailerInfo doc,
        sharedResRef = NONE,
        limits = Pdf.defaultLimits
      }
    end

  (* ---- rotatePages ---- *)

  fun rotatePages (doc : Pdf.document, indices : int list, deltaDeg : int) : Pdf.document =
    List.foldl (fn (idx, d) =>
      Pdf.updatePage (d, idx, fn pg => PdfPage.withRotation (PdfPage.rotation pg + deltaDeg) pg))
      doc indices

  (* ---- pageToFormXObject ---- *)

  fun pageToFormXObject (targetDoc : Pdf.document, sourceDoc : Pdf.document, pageIndex : int)
      : Pdf.document * PdfCos.obj_ref =
    let
      val pg = Pdf.getPage (sourceDoc, pageIndex)
      val srcSt = PdfDocInternal.finalize sourceDoc
      val dstSt0 = PdfDocInternal.finalize targetDoc
      val dstStRef = ref dstSt0
      val refMapRef : PdfCos.obj_ref PdfCmap.imap ref = ref PdfCmap.E

      val bbox =
        case PdfPage.cropBox pg of
          SOME cb => cb
        | NONE => PdfPage.mediaBox pg
      val srcRes = PdfDocInternal.effectivePageResources (srcSt, pg)
      val copiedRes =
        copyObj (srcSt, dstStRef, refMapRef, PdfCos.Dict srcRes)

      val rawBytes = PdfPage.contentBytes pg
      val (payload, filterEntries) =
        if Word8Vector.length rawBytes = 0 then (rawBytes, [])
        else
          (PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} rawBytes,
           [("Filter", PdfCos.Name "FlateDecode")])

      val formDict = [
        ("Type", PdfCos.Name "XObject"),
        ("Subtype", PdfCos.Name "Form"),
        ("FormType", PdfCos.Int 1),
        ("BBox", PdfPageInternal.boxToObj bbox),
        ("Matrix", PdfCos.Array (Vector.fromList [
          PdfCos.Int 1, PdfCos.Int 0, PdfCos.Int 0,
          PdfCos.Int 1, PdfCos.Int 0, PdfCos.Int 0
        ])),
        ("Resources", copiedRes)
      ] @ filterEntries @ [("Length", PdfCos.Int (Word8Vector.length payload))]

      val (dstSt1, formRef) =
        PdfCos.alloc (!dstStRef, PdfCos.Stream {dict = formDict, rawData = payload})
    in
      (Pdf.withStore dstSt1 targetDoc, formRef)
    end

  (* ---- stampPage ---- *)

  fun stampPage {doc, pageIndex, layer, ops} : Pdf.document =
    let
      val _ = Pdf.getPage (doc, pageIndex)
      val stampBytes = PdfContent.serialize (PdfContent.Save :: ops @ [PdfContent.Restore])
    in
      Pdf.updatePage (doc, pageIndex, fn pg =>
        let
          val existing = PdfPage.contentBytes pg
          val combined =
            if Word8Vector.length existing = 0 then stampBytes
            else
              let
                val wrapped = Word8Vector.concat [
                  Byte.stringToBytes "q\n", existing, Byte.stringToBytes "\nQ"
                ]
              in
                case layer of
                  Overlay => Word8Vector.concat [wrapped, Byte.stringToBytes "\n", stampBytes]
                | Underlay => Word8Vector.concat [stampBytes, Byte.stringToBytes "\n", wrapped]
              end
        in
          PdfPageInternal.withRawContents combined pg
        end)
    end

  (* ---- stampFormXObject ---- *)

  fun stampFormXObject {doc, pageIndex, layer, formRef, transform} : Pdf.document =
    let
      val pg = Pdf.getPage (doc, pageIndex)
      val st0 = PdfDocInternal.finalize doc
      val () =
        case PdfCos.lookup (st0, formRef) of
          SOME _ => ()
        | NONE =>
            PdfLex.fail PdfCos.MissingObject NONE
              ("stampFormXObject formRef not found: " ^ PdfLex.formatInt (#objNum formRef))

      val effRes = PdfDocInternal.effectivePageResources (st0, pg)
      val existingXObjs =
        case PdfCos.dictGet (effRes, "XObject") of
          SOME xObj =>
            (case PdfCos.resolve (st0, xObj) of
               PdfCos.Dict xd => xd
             | _ => [])
        | NONE => []

      fun pickFmName k =
        let val cand = "Fm" ^ PdfLex.formatInt k
        in
          case PdfCos.dictGet (existingXObjs, cand) of
            NONE => cand
          | SOME _ => pickFmName (k + 1)
        end
      val fmName = pickFmName 1

      val newXObjs = PdfCos.dictSet (existingXObjs, fmName, PdfCos.Ref formRef)
      val newRes = PdfCos.dictSet (effRes, "XObject", PdfCos.Dict newXObjs)
      val pRef = PdfPage.pageRef pg
      val pd =
        case PdfCos.lookup (st0, pRef) of
          SOME (PdfCos.Dict d) => d
        | _ => PdfLex.fail PdfCos.MissingObject NONE "target page missing from store"
      val st1 = PdfCos.update (st0, pRef, PdfCos.Dict (PdfCos.dictSet (pd, "Resources", PdfCos.Dict newRes)))
      val doc1 = Pdf.withStore st1 doc
    in
      stampPage {
        doc = doc1,
        pageIndex = pageIndex,
        layer = layer,
        ops = [PdfContent.ConcatMatrix transform, PdfContent.PaintXObject fmName]
      }
    end

  (* ---- gcUnreachable (mark-and-sweep from catalog and trailer /Info) ---- *)

  fun gcUnreachable (doc : Pdf.document) : Pdf.document =
    let
      val st0 = PdfDocInternal.finalize doc
      val markedRef : unit PdfCmap.imap ref = ref PdfCmap.E

      fun markObj (ob : PdfCos.obj) : unit =
        case ob of
          PdfCos.Ref r => markRef r
        | PdfCos.Array arr => Vector.app markObj arr
        | PdfCos.Dict entries => List.app (fn (_, v) => markObj v) entries
        | PdfCos.Stream {dict, ...} => List.app (fn (_, v) => markObj v) dict
        | _ => ()

      and markRef (r : PdfCos.obj_ref) : unit =
        case PdfCmap.imapFind (!markedRef, #objNum r) of
          SOME () => ()
        | NONE =>
            (markedRef := PdfCmap.imapInsert (!markedRef, #objNum r, ());
             case PdfCos.lookup (st0, r) of
               SOME ob => markObj ob
             | NONE => ())

      val () = markRef (Pdf.catalogRef doc)
      val () =
        case PdfDocInternal.trailerInfo doc of
          SOME infoR => markRef infoR
        | NONE => ()

      val stClean =
        PdfCosInternal.filterEntries
          (fn (r, _) => Option.isSome (PdfCmap.imapFind (!markedRef, #objNum r))) st0
    in
      Pdf.withStore stClean doc
    end
end
