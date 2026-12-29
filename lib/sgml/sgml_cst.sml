(* Dual physical/logical byte-span CST indexer for lossless minimal-diff
   SGML updating (`SgmlDoc` and `SgmlCursor`).

   Indexes the primary document entity's physical spans (prolog, internal DTD
   entities, comments, PIs, marked sections, element start/end tags, per-
   attribute spans/quotes, and entity references) in lockstep with the validated
   `Sgml.document`, keeping untouched bytes verbatim. *)
structure SgmlCst =
struct
  structure L = SgmlLexer

  type span2 = int * int

  datatype end_kind =
      ExplicitEnd
    | EmptyEnd
    | NetEnd
    | OmittedEnd

  type attr_span = {
    name : string,
    origName : string,
    fullSpan : span2,
    valSpan : span2 option,
    quote : string option,
    minimized : bool
  }

  type entity_decl_span = {
    name : string,
    fullSpan : span2,
    valSpan : span2,
    quote : string
  }

  type comment_span = {
    fullSpan : span2,
    bodySpan : span2
  }

  type pi_span = {
    fullSpan : span2,
    bodySpan : span2
  }

  type ms_span = {
    fullSpan : span2,
    statusSpan : span2,
    status : SgmlStream.marked_section_status
  }

  datatype cst_elem_rec = CstElem of {
    gi : string,
    origGi : string,
    fullSpan : span2,
    startTagSpan : span2 option,
    giSpan : span2 option,
    attrInsertOffset : int,
    attrs : attr_span list,
    contentStart : int,
    contentEnd : int,
    endTagSpan : span2 option,
    endGiSpan : span2 option,
    endKind : end_kind,
    hasEntityRef : bool,
    children : cst_elem_rec list
  }

  type index = {
    doctypeSpan : span2 option,
    subsetSpan : span2 option,
    subsetInsertOffset : int option,
    internalEntities : entity_decl_span list,
    comments : comment_span list,
    pis : pi_span list,
    markedSections : ms_span list,
    rootElem : cst_elem_rec option
  }

  fun skipWsIdx (syn : L.compiled_syntax, s : string, i : int) : int =
    let val n = String.size s
    in
      if i >= n then i
      else
        let val (cp, w) = Utf8.next (s, i)
        in if L.isSChar (syn, cp) then skipWsIdx (syn, s, i + w) else i
        end
    end

  fun scanLiteralSpan (s : string, i : int, q : string) : (int * int * int) option =
    let
      val n = String.size s
      val qlen = String.size q
    in
      if not (L.matchAt (s, i, q)) then NONE
      else
        let
          val bodyStart = i + qlen
          fun loop j =
            if j >= n then NONE
            else if L.matchAt (s, j, q) then SOME (bodyStart, j, j + qlen)
            else loop (j + 1)
        in loop bodyStart
        end
    end

  (* Scan internal DTD subset `[ ... ]` for `<!ENTITY name "...">` declarations
     and comments/PIs. *)
  fun indexSubset (syn : L.compiled_syntax, s : string, startI : int, endI : int,
                   entsRev : entity_decl_span list ref,
                   comsRev : comment_span list ref,
                   pisRev : pi_span list ref) : unit =
    let
      fun loop i =
        if i >= endI then ()
        else if L.matchAt (s, i, #pio syn) then
          let
            val bodyStart = i + String.size (#pio syn)
            fun findEnd j =
              if j >= endI then endI
              else if L.matchAt (s, j, #pic syn) then j
              else findEnd (j + 1)
            val bodyEnd = findEnd bodyStart
            val fullEnd = Int.min (endI, bodyEnd + String.size (#pic syn))
          in
            pisRev := {fullSpan = (i, fullEnd), bodySpan = (bodyStart, bodyEnd)} :: !pisRev;
            loop fullEnd
          end
        else if L.matchAt (s, i, #mdo syn) then
          let val afterMdo = i + String.size (#mdo syn)
          in
            if L.matchAt (s, afterMdo, #com syn) then
              let
                fun scanComs j =
                  let val j1 = skipWsIdx (syn, s, j)
                  in
                    if j1 >= endI then endI
                    else if L.matchAt (s, j1, #mdc syn) then j1 + String.size (#mdc syn)
                    else if L.matchAt (s, j1, #com syn) then
                      let
                        val bs = j1 + String.size (#com syn)
                        fun findC k =
                          if k >= endI then endI
                          else if L.matchAt (s, k, #com syn) then k
                          else findC (k + 1)
                        val be = findC bs
                        val after = Int.min (endI, be + String.size (#com syn))
                      in
                        comsRev := {fullSpan = (j1, after), bodySpan = (bs, be)} :: !comsRev;
                        scanComs after
                      end
                    else j1 + 1
                  end
              in loop (scanComs afterMdo)
              end
            else if L.matchAt (s, afterMdo, #dso syn) then
              loop (afterMdo + String.size (#dso syn))
            else
              case L.scanName (syn, s, afterMdo) of
                SOME (kw, j1) =>
                  let
                    val ckw = L.canonReserved (syn, kw)
                    (* Find end of this declaration respecting quotes & comments *)
                    fun findMdc (k, inQ : string option, inC) =
                      if k >= endI then endI
                      else
                        case (inQ, inC) of
                          (SOME q, _) =>
                            if L.matchAt (s, k, q) then findMdc (k + String.size q, NONE, false)
                            else findMdc (k + 1, SOME q, false)
                        | (NONE, true) =>
                            if L.matchAt (s, k, #com syn) then findMdc (k + String.size (#com syn), NONE, false)
                            else findMdc (k + 1, NONE, true)
                        | (NONE, false) =>
                            if L.matchAt (s, k, #com syn) then findMdc (k + String.size (#com syn), NONE, true)
                            else if L.matchAt (s, k, #lit syn) then findMdc (k + String.size (#lit syn), SOME (#lit syn), false)
                            else if L.matchAt (s, k, #lita syn) then findMdc (k + String.size (#lita syn), SOME (#lita syn), false)
                            else if L.matchAt (s, k, #mdc syn) then k + String.size (#mdc syn)
                            else findMdc (k + 1, NONE, false)
                    val declEnd = findMdc (j1, NONE, false)
                  in
                    if ckw = "ENTITY" then
                      let
                        val k1 = skipWsIdx (syn, s, j1)
                        (* Skip parameter entities `% name`; record general internal entities *)
                        val isParam = L.matchAt (s, k1, #pero syn)
                      in
                        if not isParam then
                          (case L.scanName (syn, s, k1) of
                             SOME (ename, k2) =>
                               let
                                 val k3 = skipWsIdx (syn, s, k2)
                                 val k4 =
                                   if L.matchAt (s, k3, #lit syn) orelse L.matchAt (s, k3, #lita syn) then k3
                                   else
                                     (case L.scanName (syn, s, k3) of
                                        SOME (ek, k3b) =>
                                          let val u = L.canonReserved (syn, ek)
                                          in
                                            if u = "CDATA" orelse u = "SDATA" orelse u = "PI"
                                               orelse u = "STARTTAG" orelse u = "ENDTAG"
                                               orelse u = "MS" orelse u = "MD" then
                                              skipWsIdx (syn, s, k3b)
                                            else k3
                                          end
                                      | NONE => k3)
                                 val litRes =
                                   if L.matchAt (s, k4, #lit syn) then
                                     Option.map (fn (a, b, _) => (a, b, #lit syn)) (scanLiteralSpan (s, k4, #lit syn))
                                   else if L.matchAt (s, k4, #lita syn) then
                                     Option.map (fn (a, b, _) => (a, b, #lita syn)) (scanLiteralSpan (s, k4, #lita syn))
                                   else NONE
                               in
                                 case litRes of
                                   SOME (vs, ve, q) =>
                                     entsRev := {
                                       name = L.foldEntity (syn, ename),
                                       fullSpan = (i, declEnd),
                                       valSpan = (vs, ve),
                                       quote = q
                                     } :: !entsRev
                                 | NONE => ()
                               end
                           | NONE => ())
                        else ()
                      end
                    else ();
                    loop declEnd
                  end
              | NONE => loop (afterMdo + 1)
          end
        else loop (i + 1)
    in
      loop startI
    end

  (* Build full physical CST index over primary `source` using resolved `decl` & `dtd`. *)
  fun buildIndex (decl : SgmlDecl.decl, dtd : SgmlDtd.dtd, src : string) : index =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf decl)
      val prologSyn =
        case SgmlDecl.scopeOf decl of
          SgmlDecl.ScopeInstance => L.compileSyntax (SgmlDecl.syntaxOf SgmlDecl.reference)
        | SgmlDecl.ScopeDocument => syn
      val feat = SgmlDecl.featuresOf decl
      val n = String.size src

      val doctypeSpanRef = ref (NONE : span2 option)
      val subsetSpanRef = ref (NONE : span2 option)
      val subsetInsertRef = ref (NONE : int option)
      val entsRev = ref ([] : entity_decl_span list)
      val comsRev = ref ([] : comment_span list)
      val pisRev = ref ([] : pi_span list)
      val msRev = ref ([] : ms_span list)

      (* Scan prolog first to locate <!SGML>, <!DOCTYPE ... [ ... ]>, comments, PIs *)
      fun scanProlog i =
        let val i1 = skipWsIdx (prologSyn, src, i)
        in
          if i1 >= n then i1
          else if L.matchAt (src, i1, #pio prologSyn) then
            let
              val bs = i1 + String.size (#pio prologSyn)
              fun f j = if j >= n orelse L.matchAt (src, j, #pic prologSyn) then j else f (j + 1)
              val be = f bs
              val fe = Int.min (n, be + String.size (#pic prologSyn))
            in
              pisRev := {fullSpan = (i1, fe), bodySpan = (bs, be)} :: !pisRev;
              scanProlog fe
            end
          else if L.matchAt (src, i1, #mdo prologSyn) then
            let val a = i1 + String.size (#mdo prologSyn)
            in
              if L.matchAt (src, a, #com prologSyn) orelse L.matchAt (src, a, #mdc prologSyn) then
                let
                  fun sc j =
                    let val j1 = skipWsIdx (prologSyn, src, j)
                    in
                      if j1 >= n then n
                      else if L.matchAt (src, j1, #mdc prologSyn) then j1 + String.size (#mdc prologSyn)
                      else if L.matchAt (src, j1, #com prologSyn) then
                        let
                          val bs = j1 + String.size (#com prologSyn)
                          fun fc k = if k >= n orelse L.matchAt (src, k, #com prologSyn) then k else fc (k + 1)
                          val be = fc bs
                          val fe = Int.min (n, be + String.size (#com prologSyn))
                        in comsRev := {fullSpan = (j1, fe), bodySpan = (bs, be)} :: !comsRev; sc fe
                        end
                      else j1 + 1
                    end
                in scanProlog (sc a)
                end
              else
                case L.scanName (prologSyn, src, a) of
                  SOME (kw, j1) =>
                    let
                      val ckw = L.canonReserved (prologSyn, kw)
                      fun findDeclEnd (k, depth, inQ : string option, inC, subStartOpt : int option, subEndOpt : int option) =
                        if k >= n then (n, subStartOpt, subEndOpt)
                        else
                          case (inQ, inC) of
                            (SOME q, _) =>
                              if L.matchAt (src, k, q) then findDeclEnd (k + String.size q, depth, NONE, false, subStartOpt, subEndOpt)
                              else findDeclEnd (k + 1, depth, SOME q, false, subStartOpt, subEndOpt)
                          | (NONE, true) =>
                              if L.matchAt (src, k, #com prologSyn) then findDeclEnd (k + String.size (#com prologSyn), depth, NONE, false, subStartOpt, subEndOpt)
                              else findDeclEnd (k + 1, depth, NONE, true, subStartOpt, subEndOpt)
                          | (NONE, false) =>
                              if L.matchAt (src, k, #com prologSyn) then findDeclEnd (k + String.size (#com prologSyn), depth, NONE, true, subStartOpt, subEndOpt)
                              else if L.matchAt (src, k, #lit prologSyn) then findDeclEnd (k + String.size (#lit prologSyn), depth, SOME (#lit prologSyn), false, subStartOpt, subEndOpt)
                              else if L.matchAt (src, k, #lita prologSyn) then findDeclEnd (k + String.size (#lita prologSyn), depth, SOME (#lita prologSyn), false, subStartOpt, subEndOpt)
                              else if L.matchAt (src, k, #dso prologSyn) then
                                let val ss = if depth = 0 then SOME (k + String.size (#dso prologSyn)) else subStartOpt
                                in findDeclEnd (k + String.size (#dso prologSyn), depth + 1, NONE, false, ss, subEndOpt)
                                end
                              else if L.matchAt (src, k, #dsc prologSyn) then
                                let val se = if depth = 1 then SOME k else subEndOpt
                                in findDeclEnd (k + String.size (#dsc prologSyn), Int.max (0, depth - 1), NONE, false, subStartOpt, se)
                                end
                              else if depth = 0 andalso L.matchAt (src, k, #mdc prologSyn) then
                                (k + String.size (#mdc prologSyn), subStartOpt, subEndOpt)
                              else findDeclEnd (k + 1, depth, NONE, false, subStartOpt, subEndOpt)
                      val (declEnd, subS, subE) = findDeclEnd (j1, 0, NONE, false, NONE, NONE)
                    in
                      if ckw = "DOCTYPE" andalso not (isSome (!doctypeSpanRef)) then
                        (doctypeSpanRef := SOME (i1, declEnd);
                         case (subS, subE) of
                           (SOME ss, SOME se) =>
                             (subsetSpanRef := SOME (ss, se);
                              subsetInsertRef := SOME se;
                              indexSubset (prologSyn, src, ss, se, entsRev, comsRev, pisRev))
                         | _ => subsetInsertRef := SOME (declEnd - String.size (#mdc prologSyn)))
                      else ();
                      scanProlog declEnd
                    end
                | NONE => i1
            end
          else i1
        end

      val instStart = scanProlog 0

      (* Now scan document instance to build the physical element span tree +
         marked-section / comment / PI spans! *)
      type open_cst = {
        gi : string,
        origGi : string,
        startOff : int,
        startTagSpan : span2 option,
        giSpan : span2 option,
        attrInsertOffset : int,
        attrs : attr_span list,
        contentStart : int,
        netEnabled : bool,
        hasEntityRef : bool ref,
        childrenRev : cst_elem_rec list ref
      }

      val stack = ref ([] : open_cst list)
      val rootOpt = ref (NONE : cst_elem_rec option)
      val lastOpenedGi = ref (NONE : string option)
      val msOpenStack = ref ([] : (int * span2 * SgmlStream.marked_section_status) list)

      fun isEmptyDecl gi =
        case SgmlDtd.lookupElement (dtd, gi) of
          SOME {content = SgmlDtd.EmptySpec, ...} => true
        | _ => false

      fun isEndOmissible gi =
        case SgmlDtd.lookupElement (dtd, gi) of
          SOME {endMin = SgmlDtd.OmissibleTag, ...} => true
        | _ => false

      fun pushCompletedElem (ce : cst_elem_rec) =
        case !stack of
          pf :: _ => #childrenRev pf := ce :: !(#childrenRev pf)
        | [] => if not (isSome (!rootOpt)) then rootOpt := SOME ce else ()

      fun closeTop (contentEnd : int, endTagSpan : span2 option, endGiSpan : span2 option, endKind : end_kind, fullEnd : int) =
        case !stack of
          [] => ()
        | f :: rest =>
            let
              val ce = CstElem {
                gi = #gi f, origGi = #origGi f,
                fullSpan = (#startOff f, fullEnd),
                startTagSpan = #startTagSpan f,
                giSpan = #giSpan f,
                attrInsertOffset = #attrInsertOffset f,
                attrs = #attrs f,
                contentStart = #contentStart f,
                contentEnd = contentEnd,
                endTagSpan = endTagSpan,
                endGiSpan = endGiSpan,
                endKind = endKind,
                hasEntityRef = !(#hasEntityRef f),
                children = List.rev (!(#childrenRev f))
              }
            in
              stack := rest;
              pushCompletedElem ce
            end

      fun canContainChild (parentGi : string, childGi : string) : bool =
        case SgmlDtd.lookupElement (dtd, parentGi) of
          NONE => true
        | SOME {content = SgmlDtd.EmptySpec, ...} => false
        | SOME {content = SgmlDtd.AnySpec, ...} => true
        | SOME {content = SgmlDtd.CDataSpec, ...} => false
        | SOME {content = SgmlDtd.RCDataSpec, ...} => false
        | SOME {content = SgmlDtd.ModelSpec {model, inclusions, exclusions}, ...} =>
            if List.exists (fn e => e = childGi) exclusions then false
            else if List.exists (fn e => e = childGi) inclusions then true
            else
              let
                fun appears p =
                  case p of
                    SgmlDtd.NameCp nm => nm = childGi
                  | SgmlDtd.DataTagCp {gi, ...} => gi = childGi
                  | SgmlDtd.SeqCp ps => List.exists appears ps
                  | SgmlDtd.ChoiceCp ps => List.exists appears ps
                  | SgmlDtd.AndCp ps => List.exists appears ps
                  | SgmlDtd.OptCp q => appears q
                  | SgmlDtd.StarCp q => appears q
                  | SgmlDtd.PlusCp q => appears q
                  | SgmlDtd.PcDataCp => false
              in appears model
              end

      fun autoCloseForChild (childGi : string, atOff : int) =
        if not (#omittag feat) then ()
        else
          case !stack of
            f :: _ =>
              if isEndOmissible (#gi f) andalso not (canContainChild (#gi f, childGi)) then
                (closeTop (atOff, NONE, NONE, OmittedEnd, atOff);
                 autoCloseForChild (childGi, atOff))
              else ()
          | [] => ()

      fun scanStartTag (tagStart : int) : int =
        let
          val i0 = tagStart + String.size (#stago syn)
          val nestcStr = Option.getOpt (#nestc syn, "")
          val hasNestc = isSome (#nestc syn) andalso String.size nestcStr > 0
          val (origGi, giSpanOpt, i1) =
            if L.matchAt (src, i0, #tagc syn) then
              (Option.getOpt (!lastOpenedGi, ""), NONE, i0)
            else
              case L.scanName (syn, src, i0) of
                SOME (nm, j) => (nm, SOME (i0, j), j)
              | NONE => ("", NONE, i0)
          val gi = L.foldGeneral (syn, origGi)
          val () = lastOpenedGi := SOME gi

          fun readAttrs (k, acc) =
            let val k1 = skipWsIdx (syn, src, k)
            in
              if k1 >= n then (List.rev acc, k1, k1, false, false)
              else if L.matchAt (src, k1, #tagc syn) then
                (List.rev acc, k1, k1 + String.size (#tagc syn), false, false)
              else if hasNestc andalso L.matchAt (src, k1, nestcStr ^ #net syn) then
                (List.rev acc, k1, k1 + String.size nestcStr + String.size (#net syn), false, true)
              else if not hasNestc andalso #startNetenabl (#shorttag feat) = SgmlDecl.NetAll
                      andalso L.matchAt (src, k1, #net syn) then
                (List.rev acc, k1, k1 + String.size (#net syn), true, false)
              else if L.matchAt (src, k1, #stago syn) orelse L.matchAt (src, k1, #etago syn) then
                (List.rev acc, k1, k1, false, false)
              else
                case L.scanNmToken (syn, src, k1) of
                  SOME (tok, k2) =>
                    let val k3 = skipWsIdx (syn, src, k2)
                    in
                      if L.matchAt (src, k3, #vi syn) then
                        let
                          val k4 = skipWsIdx (syn, src, k3 + String.size (#vi syn))
                        in
                          if L.matchAt (src, k4, #lit syn) then
                            (case scanLiteralSpan (src, k4, #lit syn) of
                               SOME (vs, ve, after) =>
                                 readAttrs (after, {
                                   name = L.foldGeneral (syn, tok), origName = tok,
                                   fullSpan = (k1, after), valSpan = SOME (vs, ve),
                                   quote = SOME (#lit syn), minimized = false
                                 } :: acc)
                             | NONE => (List.rev acc, n, n, false, false))
                          else if L.matchAt (src, k4, #lita syn) then
                            (case scanLiteralSpan (src, k4, #lita syn) of
                               SOME (vs, ve, after) =>
                                 readAttrs (after, {
                                   name = L.foldGeneral (syn, tok), origName = tok,
                                   fullSpan = (k1, after), valSpan = SOME (vs, ve),
                                   quote = SOME (#lita syn), minimized = false
                                 } :: acc)
                             | NONE => (List.rev acc, n, n, false, false))
                          else
                            (case L.scanNmToken (syn, src, k4) of
                               SOME (_, after) =>
                                 readAttrs (after, {
                                   name = L.foldGeneral (syn, tok), origName = tok,
                                   fullSpan = (k1, after), valSpan = SOME (k4, after),
                                   quote = NONE, minimized = false
                                 } :: acc)
                             | NONE => (List.rev acc, k4, k4, false, false))
                        end
                      else
                        readAttrs (k2, {
                          name = L.foldGeneral (syn, tok), origName = tok,
                          fullSpan = (k1, k2), valSpan = SOME (k1, k2),
                          quote = NONE, minimized = true
                        } :: acc)
                    end
                | NONE => (List.rev acc, k1, k1 + 1, false, false)
            end

          val (attrs, attrInsOff, tagEnd, netEn, immedEmpty) = readAttrs (i1, [])
          val () = autoCloseForChild (gi, tagStart)
          val isEmpty = immedEmpty orelse (isEmptyDecl gi andalso not (#emptynrm feat))
        in
          if isEmpty then
            let
              val ce = CstElem {
                gi = gi, origGi = origGi,
                fullSpan = (tagStart, tagEnd),
                startTagSpan = SOME (tagStart, tagEnd),
                giSpan = giSpanOpt,
                attrInsertOffset = attrInsOff,
                attrs = attrs,
                contentStart = tagEnd,
                contentEnd = tagEnd,
                endTagSpan = NONE,
                endGiSpan = NONE,
                endKind = if immedEmpty then NetEnd else OmittedEnd,
                hasEntityRef = false,
                children = []
              }
            in
              pushCompletedElem ce;
              tagEnd
            end
          else
            (stack := {
               gi = gi, origGi = origGi, startOff = tagStart,
               startTagSpan = SOME (tagStart, tagEnd), giSpan = giSpanOpt,
               attrInsertOffset = attrInsOff, attrs = attrs,
               contentStart = tagEnd, netEnabled = netEn,
               hasEntityRef = ref false, childrenRev = ref []
             } :: !stack;
             tagEnd)
        end

      fun rawModeOfGi gi =
        case SgmlDtd.lookupElement (dtd, gi) of
          SOME {content = SgmlDtd.CDataSpec, ...} => 1
        | SOME {content = SgmlDtd.RCDataSpec, ...} => 2
        | _ => 0

      fun isEtagoValidAt idx =
        if not (L.matchAt (src, idx, #etago syn)) then false
        else
          let val a = idx + String.size (#etago syn)
          in
            a < n andalso
            (L.matchAt (src, a, #tagc syn) orelse L.isNameStart (syn, #1 (Utf8.next (src, a))))
          end

      fun scanInstance i =
        if i >= n then ()
        else
          let
            val topNet = case !stack of f :: _ => #netEnabled f | [] => false
            val msMode =
              case !msOpenStack of
                (_, _, SgmlStream.MsCData) :: _ => 1
              | (_, _, SgmlStream.MsRCData) :: _ => 2
              | _ => 0
            val elemRawMode =
              case !stack of
                f :: _ => rawModeOfGi (#gi f)
              | [] => 0
          in
            if not (null (!msOpenStack)) andalso L.matchAt (src, i, #msc syn ^ #mdc syn) then
              let
                val fe = i + String.size (#msc syn) + String.size (#mdc syn)
              in
                (case !msOpenStack of
                   (msStart, stSpan, stVal) :: rest =>
                     (msOpenStack := rest;
                      msRev := {fullSpan = (msStart, fe), statusSpan = stSpan, status = stVal} :: !msRev)
                 | [] => ());
                scanInstance fe
              end
            else if msMode > 0 then
              if msMode = 2 andalso L.matchAt (src, i, #ero syn) andalso not (L.matchAt (src, i, #cro syn)) then
                let val a = i + String.size (#ero syn)
                in
                  case L.scanName (syn, src, a) of
                    SOME (_, j) =>
                      let val j' = if L.matchAt (src, j, #refc syn) then j + String.size (#refc syn) else j
                      in
                        (case !stack of f :: _ => #hasEntityRef f := true | [] => ());
                        scanInstance j'
                      end
                  | NONE => scanInstance a
                end
              else scanInstance (i + 1)
            else if elemRawMode > 0 then
              if topNet andalso L.matchAt (src, i, #net syn) then
                let val fe = i + String.size (#net syn)
                in closeTop (i, SOME (i, fe), NONE, NetEnd, fe); scanInstance fe
                end
              else if isEtagoValidAt i then
                let val a = i + String.size (#etago syn)
                in
                  if L.matchAt (src, a, #tagc syn) then
                    let val fe = a + String.size (#tagc syn)
                    in closeTop (i, SOME (i, fe), NONE, EmptyEnd, fe); scanInstance fe
                    end
                  else
                    case L.scanName (syn, src, a) of
                      SOME (rawGi, j1) =>
                        let
                          val gi = L.foldGeneral (syn, rawGi)
                          val j2 = skipWsIdx (syn, src, j1)
                          val fe = if L.matchAt (src, j2, #tagc syn) then j2 + String.size (#tagc syn) else j2
                          fun unwind () =
                            case !stack of
                              [] => ()
                            | f :: _ =>
                                if #gi f = gi then
                                  closeTop (i, SOME (i, fe), SOME (a, j1), ExplicitEnd, fe)
                                else if #omittag feat andalso isEndOmissible (#gi f) then
                                  (closeTop (i, NONE, NONE, OmittedEnd, i); unwind ())
                                else ()
                        in unwind (); scanInstance fe
                        end
                    | NONE => scanInstance a
                end
              else if elemRawMode = 2 andalso L.matchAt (src, i, #ero syn) andalso not (L.matchAt (src, i, #cro syn)) then
                let val a = i + String.size (#ero syn)
                in
                  case L.scanName (syn, src, a) of
                    SOME (_, j) =>
                      let val j' = if L.matchAt (src, j, #refc syn) then j + String.size (#refc syn) else j
                      in
                        (case !stack of f :: _ => #hasEntityRef f := true | [] => ());
                        scanInstance j'
                      end
                  | NONE => scanInstance a
                end
              else scanInstance (i + 1)
            else if topNet andalso L.matchAt (src, i, #net syn) then
              let val fe = i + String.size (#net syn)
              in
                closeTop (i, SOME (i, fe), NONE, NetEnd, fe);
                scanInstance fe
              end
            else if L.matchAt (src, i, #etago syn) then
              let
                val a = i + String.size (#etago syn)
              in
                if L.matchAt (src, a, #tagc syn) then
                  let val fe = a + String.size (#tagc syn)
                  in closeTop (i, SOME (i, fe), NONE, EmptyEnd, fe); scanInstance fe
                  end
                else
                  case L.scanName (syn, src, a) of
                    SOME (rawGi, j1) =>
                      let
                        val gi = L.foldGeneral (syn, rawGi)
                        val j2 = skipWsIdx (syn, src, j1)
                        val fe =
                          if L.matchAt (src, j2, #tagc syn) then j2 + String.size (#tagc syn) else j2
                        fun unwind () =
                          case !stack of
                            [] => ()
                          | f :: _ =>
                              if #gi f = gi then
                                closeTop (i, SOME (i, fe), SOME (a, j1), ExplicitEnd, fe)
                              else if #omittag feat andalso isEndOmissible (#gi f) then
                                (closeTop (i, NONE, NONE, OmittedEnd, i); unwind ())
                              else ()
                      in unwind (); scanInstance fe
                      end
                  | NONE => scanInstance (a)
              end
            else if L.matchAt (src, i, #pio syn) then
              let
                val bs = i + String.size (#pio syn)
                fun f j = if j >= n orelse L.matchAt (src, j, #pic syn) then j else f (j + 1)
                val be = f bs
                val fe = Int.min (n, be + String.size (#pic syn))
              in
                pisRev := {fullSpan = (i, fe), bodySpan = (bs, be)} :: !pisRev;
                scanInstance fe
              end
            else if L.matchAt (src, i, #mdo syn) then
              let val a = i + String.size (#mdo syn)
              in
                if L.matchAt (src, a, #dso syn) then
                  let
                    val stStart = skipWsIdx (syn, src, a + String.size (#dso syn))
                    fun findDso j = if j >= n orelse L.matchAt (src, j, #dso syn) then j else findDso (j + 1)
                    val dsoPos = findDso stStart
                    val stText = Ascii.trim (String.substring (src, stStart, Int.max (0, dsoPos - stStart)))
                    val stEnd = stStart + String.size stText
                    val status =
                      if String.isSubstring "IGNORE" (Ascii.toUpper stText) then SgmlStream.MsIgnore
                      else if String.isSubstring "CDATA" (Ascii.toUpper stText) then SgmlStream.MsCData
                      else if String.isSubstring "RCDATA" (Ascii.toUpper stText) then SgmlStream.MsRCData
                      else if String.isSubstring "TEMP" (Ascii.toUpper stText) then SgmlStream.MsTemp
                      else SgmlStream.MsInclude
                    val bodyStart = Int.min (n, dsoPos + String.size (#dso syn))
                  in
                    if status = SgmlStream.MsIgnore then
                      let
                        fun skipIgn (k, d) =
                          if k >= n then n
                          else if L.matchAt (src, k, #mdo syn ^ #dso syn) then
                            skipIgn (k + String.size (#mdo syn) + String.size (#dso syn), d + 1)
                          else if L.matchAt (src, k, #msc syn ^ #mdc syn) then
                            let val fe = k + String.size (#msc syn) + String.size (#mdc syn)
                            in if d <= 1 then fe else skipIgn (fe, d - 1)
                            end
                          else skipIgn (k + 1, d)
                        val fe = skipIgn (bodyStart, 1)
                      in
                        msRev := {fullSpan = (i, fe), statusSpan = (stStart, stEnd), status = status} :: !msRev;
                        scanInstance fe
                      end
                    else
                      (msOpenStack := (i, (stStart, stEnd), status) :: !msOpenStack;
                       scanInstance bodyStart)
                  end
                else if L.matchAt (src, a, #com syn) orelse L.matchAt (src, a, #mdc syn) then
                  let
                    fun sc j =
                      let val j1 = skipWsIdx (syn, src, j)
                      in
                        if j1 >= n then n
                        else if L.matchAt (src, j1, #mdc syn) then j1 + String.size (#mdc syn)
                        else if L.matchAt (src, j1, #com syn) then
                          let
                            val bs = j1 + String.size (#com syn)
                            fun fc k = if k >= n orelse L.matchAt (src, k, #com syn) then k else fc (k + 1)
                            val be = fc bs
                            val fe = Int.min (n, be + String.size (#com syn))
                          in comsRev := {fullSpan = (j1, fe), bodySpan = (bs, be)} :: !comsRev; sc fe
                          end
                        else j1 + 1
                      end
                  in scanInstance (sc a)
                  end
                else
                  let
                    fun skipMdc j = if j >= n then n else if L.matchAt (src, j, #mdc syn) then j + String.size (#mdc syn) else skipMdc (j + 1)
                  in scanInstance (skipMdc a)
                  end
              end
            else if L.matchAt (src, i, #stago syn) then
              let
                val a = i + String.size (#stago syn)
                val isTag =
                  a < n andalso
                  (L.matchAt (src, a, #tagc syn) orelse L.isNameStart (syn, #1 (Utf8.next (src, a))))
              in
                if isTag then scanInstance (scanStartTag i)
                else scanInstance a
              end
            else if L.matchAt (src, i, #ero syn) andalso not (L.matchAt (src, i, #cro syn)) then
              let
                val a = i + String.size (#ero syn)
              in
                case L.scanName (syn, src, a) of
                  SOME (_, j) =>
                    let val j' = if L.matchAt (src, j, #refc syn) then j + String.size (#refc syn) else j
                    in
                      (case !stack of f :: _ => #hasEntityRef f := true | [] => ());
                      scanInstance j'
                    end
                | NONE => scanInstance a
              end
            else scanInstance (i + 1)
          end

      val () = scanInstance instStart
      fun closeRem () =
        case !stack of
          [] => ()
        | _ => (closeTop (n, NONE, NONE, OmittedEnd, n); closeRem ())
      val () = closeRem ()
    in
      {
        doctypeSpan = !doctypeSpanRef,
        subsetSpan = !subsetSpanRef,
        subsetInsertOffset = !subsetInsertRef,
        internalEntities = List.rev (!entsRev),
        comments = List.rev (!comsRev),
        pis = List.rev (!pisRev),
        markedSections = List.rev (!msRev),
        rootElem = !rootOpt
      }
    end
end
