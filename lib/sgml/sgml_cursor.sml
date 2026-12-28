(* Pure functional Huet zipper over `SgmlDoc.doc` and `Sgml.document`.

   Structural edits (`setAttr`, `removeAttr`, `setText`, `replace`,
   `insertBefore`, `insertAfter`, `delete`) mutate only the local zipper focus
   or top crumb in O(1) without re-parsing or re-walking the document; `toDoc`
   reconstructs the lossless CST `SgmlDoc.doc` in one pass while keeping
   untouched subtrees and gaps byte-identical. *)
structure SgmlCursor :> SGML_CURSOR =
struct
  structure C = SgmlCst
  structure L = SgmlLexer

  datatype znode = ZNode of {
    logical : Sgml.node,
    origLogical : Sgml.node option,
    cstOpt : C.cst_elem_rec option,
    attrsDirty : bool,
    textDirty : bool,
    childrenDirty : bool,
    selfDirty : bool,
    origIdx : int option,
    kidsOpt : znode list option
  }

  type crumb = {
    elem : Sgml.element,
    origElem : Sgml.element option,
    cstOpt : C.cst_elem_rec option,
    attrsDirty : bool,
    childrenDirty : bool,
    selfDirty : bool,
    origIdx : int option,
    leftRev : znode list,
    right : znode list
  }

  type cursor = {
    focus : znode,
    crumbs : crumb list,
    docTemplate : Sgml.document,
    baseDocOpt : SgmlDoc.doc option,
    rewritten : int,
    inserted : int,
    deleted : int
  }

  fun znodeDirty (ZNode z) : bool =
    #attrsDirty z orelse #textDirty z orelse #childrenDirty z orelse #selfDirty z

  fun mkFreshZNode (n : Sgml.node) : znode =
    ZNode {
      logical = n,
      origLogical = NONE,
      cstOpt = NONE,
      attrsDirty = false,
      textDirty = false,
      childrenDirty = false,
      selfDirty = true,
      origIdx = NONE,
      kidsOpt = NONE
    }

  fun fromDocument (doc : Sgml.document) : cursor =
    let
      val rootNode = Sgml.Element (Sgml.rootOf doc)
    in
      {
        focus = ZNode {
          logical = rootNode,
          origLogical = SOME rootNode,
          cstOpt = NONE,
          attrsDirty = false,
          textDirty = false,
          childrenDirty = false,
          selfDirty = false,
          origIdx = SOME 0,
          kidsOpt = NONE
        },
        crumbs = [],
        docTemplate = doc,
        baseDocOpt = NONE,
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  fun fromDoc (d : SgmlDoc.doc) : cursor =
    let
      val logical = SgmlDoc.toDocument d
      val rootNode = Sgml.Element (Sgml.rootOf logical)
    in
      {
        focus = ZNode {
          logical = rootNode,
          origLogical = SOME rootNode,
          cstOpt = #rootElem (#index d),
          attrsDirty = false,
          textDirty = false,
          childrenDirty = false,
          selfDirty = false,
          origIdx = SOME 0,
          kidsOpt = NONE
        },
        crumbs = [],
        docTemplate = logical,
        baseDocOpt = SOME d,
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  fun current (c : cursor) =
    let val ZNode z = #focus c
    in #logical z
    end

  fun currentElement (c : cursor) =
    case current c of
      Sgml.Element e => SOME e
    | _ => NONE

  fun expandKids (ZNode z) : znode list =
    case #kidsOpt z of
      SOME ks => ks
    | NONE =>
        (case #logical z of
           Sgml.Element e =>
             let
               val cstKids =
                 case #cstOpt z of
                   SOME (C.CstElem ce) => #children ce
                 | NONE => []
               val freshParent = #selfDirty z orelse not (isSome (#origLogical z))
               fun build ([], _, _, acc) = List.rev acc
                 | build (ch :: chRest, cstRest, idx, acc) =
                     let
                       val (chCst, nextCst) =
                         case ch of
                           Sgml.Element _ =>
                             (case cstRest of
                                cst :: cs => (SOME cst, cs)
                              | [] => (NONE, []))
                         | _ => (NONE, cstRest)
                       val zn = ZNode {
                         logical = ch,
                         origLogical = if freshParent then NONE else SOME ch,
                         cstOpt = chCst,
                         attrsDirty = false,
                         textDirty = false,
                         childrenDirty = false,
                         selfDirty = freshParent,
                         origIdx = if freshParent then NONE else SOME idx,
                         kidsOpt = NONE
                       }
                     in
                       build (chRest, nextCst, idx + 1, zn :: acc)
                     end
             in
               build (#children e, cstKids, 0, [])
             end
         | _ => [])

  fun rebuildParent (cr : crumb, curNode : znode) : znode =
    let
      val e = #elem cr
      val kidsZ = List.revAppend (#leftRev cr, curNode :: #right cr)
      val kidsLogical = List.map (fn ZNode k => #logical k) kidsZ
      val anyKidDirty = List.exists znodeDirty kidsZ
      val parentLogical = Sgml.Element {
        gi = #gi e,
        attributes = #attributes e,
        linkAttributes = #linkAttributes e,
        children = kidsLogical,
        omittedStart = #omittedStart e,
        omittedEnd = #omittedEnd e,
        included = #included e
      }
      val origNodeOpt = Option.map Sgml.Element (#origElem cr)
    in
      ZNode {
        logical = parentLogical,
        origLogical = origNodeOpt,
        cstOpt = #cstOpt cr,
        attrsDirty = #attrsDirty cr,
        textDirty = false,
        childrenDirty = #childrenDirty cr orelse anyKidDirty,
        selfDirty = #selfDirty cr,
        origIdx = #origIdx cr,
        kidsOpt = SOME kidsZ
      }
    end

  fun parent (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        SOME {
          focus = rebuildParent (cr, #focus c),
          crumbs = rest,
          docTemplate = #docTemplate c,
          baseDocOpt = #baseDocOpt c,
          rewritten = #rewritten c,
          inserted = #inserted c,
          deleted = #deleted c
        }

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun firstChild (c : cursor) : cursor option =
    let val ZNode z = #focus c
    in
      case #logical z of
        Sgml.Element e =>
          (case expandKids (ZNode z) of
             [] => NONE
           | ch :: rest =>
               let
                 val origElOpt =
                   case #origLogical z of
                     SOME (Sgml.Element oe) => SOME oe
                   | _ => NONE
                 val cr : crumb = {
                   elem = e,
                   origElem = origElOpt,
                   cstOpt = #cstOpt z,
                   attrsDirty = #attrsDirty z,
                   childrenDirty = #childrenDirty z,
                   selfDirty = #selfDirty z,
                   origIdx = #origIdx z,
                   leftRev = [],
                   right = rest
                 }
               in
                 SOME {
                   focus = ch,
                   crumbs = cr :: #crumbs c,
                   docTemplate = #docTemplate c,
                   baseDocOpt = #baseDocOpt c,
                   rewritten = #rewritten c,
                   inserted = #inserted c,
                   deleted = #deleted c
                 }
               end)
      | _ => NONE
    end

  fun lastChild (c : cursor) : cursor option =
    let val ZNode z = #focus c
    in
      case #logical z of
        Sgml.Element e =>
          (case List.rev (expandKids (ZNode z)) of
             [] => NONE
           | ch :: leftRev =>
               let
                 val origElOpt =
                   case #origLogical z of
                     SOME (Sgml.Element oe) => SOME oe
                   | _ => NONE
                 val cr : crumb = {
                   elem = e,
                   origElem = origElOpt,
                   cstOpt = #cstOpt z,
                   attrsDirty = #attrsDirty z,
                   childrenDirty = #childrenDirty z,
                   selfDirty = #selfDirty z,
                   origIdx = #origIdx z,
                   leftRev = leftRev,
                   right = []
                 }
               in
                 SOME {
                   focus = ch,
                   crumbs = cr :: #crumbs c,
                   docTemplate = #docTemplate c,
                   baseDocOpt = #baseDocOpt c,
                   rewritten = #rewritten c,
                   inserted = #inserted c,
                   deleted = #deleted c
                 }
               end)
      | _ => NONE
    end

  fun nextSibling (c : cursor) : cursor option =
    case #crumbs c of
      cr :: rest =>
        (case #right cr of
           r :: rs =>
             SOME {
               focus = r,
               crumbs = {
                 elem = #elem cr,
                 origElem = #origElem cr,
                 cstOpt = #cstOpt cr,
                 attrsDirty = #attrsDirty cr,
                 childrenDirty = #childrenDirty cr,
                 selfDirty = #selfDirty cr,
                 origIdx = #origIdx cr,
                 leftRev = #focus c :: #leftRev cr,
                 right = rs
               } :: rest,
               docTemplate = #docTemplate c,
               baseDocOpt = #baseDocOpt c,
               rewritten = #rewritten c,
               inserted = #inserted c,
               deleted = #deleted c
             }
         | [] => NONE)
    | [] => NONE

  fun prevSibling (c : cursor) : cursor option =
    case #crumbs c of
      cr :: rest =>
        (case #leftRev cr of
           l :: ls =>
             SOME {
               focus = l,
               crumbs = {
                 elem = #elem cr,
                 origElem = #origElem cr,
                 cstOpt = #cstOpt cr,
                 attrsDirty = #attrsDirty cr,
                 childrenDirty = #childrenDirty cr,
                 selfDirty = #selfDirty cr,
                 origIdx = #origIdx cr,
                 leftRev = ls,
                 right = #focus c :: #right cr
               } :: rest,
               docTemplate = #docTemplate c,
               baseDocOpt = #baseDocOpt c,
               rewritten = #rewritten c,
               inserted = #inserted c,
               deleted = #deleted c
             }
         | [] => NONE)
    | [] => NONE

  fun children (c : cursor) : cursor list =
    case firstChild c of
      NONE => []
    | SOME ch =>
        let
          fun loop cur acc =
            case nextSibling cur of
              NONE => List.rev (cur :: acc)
            | SOME nxt => loop nxt (cur :: acc)
        in loop ch []
        end

  fun childElements c =
    List.filter (fn ch => isSome (currentElement ch)) (children c)

  fun ancestors c =
    case parent c of
      NONE => []
    | SOME p => p :: ancestors p

  fun ancestorsOrSelf c = c :: ancestors c

  fun descendantsOrSelf c =
    let
      fun go (cur, accRev) =
        List.foldl (fn (ch, a) => go (ch, a)) (cur :: accRev) (children cur)
    in
      List.rev (go (c, []))
    end

  fun descendants c =
    case descendantsOrSelf c of
      [] => []
    | _ :: ds => ds

  fun precedingSiblings c =
    let
      fun loop cur acc =
        case prevSibling cur of
          NONE => acc
        | SOME prev => loop prev (prev :: acc)
    in loop c []
    end

  fun followingSiblings c =
    let
      fun loop cur acc =
        case nextSibling cur of
          NONE => List.rev acc
        | SOME nxt => loop nxt (nxt :: acc)
    in loop c []
    end

  fun preceding c =
    let
      val pathTopDown = List.rev (ancestorsOrSelf c)
      fun collect ([], accRev) = List.rev accRev
        | collect (nodeCur :: rest, accRev) =
            let
              val sibs = precedingSiblings nodeCur
              val acc1 =
                List.foldl
                  (fn (s, a) => List.foldl (fn (d, a2) => d :: a2) a (descendantsOrSelf s))
                  accRev sibs
            in
              collect (rest, acc1)
            end
    in
      collect (pathTopDown, [])
    end

  fun following c =
    let
      fun collect ([], accRev) = List.rev accRev
        | collect (nodeCur :: rest, accRev) =
            let
              val sibs = followingSiblings nodeCur
              val acc1 =
                List.foldl
                  (fn (s, a) => List.foldl (fn (d, a2) => d :: a2) a (descendantsOrSelf s))
                  accRev sibs
            in
              collect (rest, acc1)
            end
    in
      collect (ancestorsOrSelf c, [])
    end

  (* 1-based child-node coordinates `[1, i1, i2, ...]` from root, counting all
     sibling node kinds (`Element`, `Text`, `Comment`, `PI`, etc.). *)
  fun treeLocOf (c : cursor) : int list =
    let
      fun climb ([], acc) = 1 :: acc
        | climb ({leftRev, ...} :: rest, acc) =
            climb (rest, (List.length leftRev + 1) :: acc)
    in
      climb (#crumbs c, [])
    end

  fun findById (doc : Sgml.document, targetId : string) : cursor option =
    let
      val r = fromDocument doc
      fun hasId cur =
        case currentElement cur of
          SOME e =>
            List.exists (fn (a : Sgml.attribute) =>
              (#attrType a = SgmlDtd.Id orelse Ascii.eqIgnoreCase (#name a, "ID"))
              andalso (#value a = targetId orelse Ascii.eqIgnoreCase (#value a, targetId))) (#attributes e)
        | NONE => false
      fun dfs cur =
        if hasId cur then SOME cur
        else
          let
            fun walkSibs sibOpt =
              case sibOpt of
                NONE => NONE
              | SOME ch =>
                  (case dfs ch of
                     SOME hit => SOME hit
                   | NONE => walkSibs (nextSibling ch))
          in walkSibs (firstChild cur)
          end
    in
      dfs r
    end

  fun ancestorElemsRootFirst (c : cursor) : Sgml.element list =
    List.rev (List.mapPartial currentElement (c :: ancestors c))

  fun activeUseMap (c : cursor) : string option =
    let
      val dtd = Sgml.dtdOf (#docTemplate c)
      fun step (e : Sgml.element, curMap) =
        case SgmlDtd.useMapOf (dtd, #gi e) of
          SOME "#EMPTY" => NONE
        | SOME m => SOME m
        | NONE => curMap
    in
      List.foldl step NONE (ancestorElemsRootFirst c)
    end

  fun inScopeInclusions (c : cursor) : string list =
    let
      val dtd = Sgml.dtdOf (#docTemplate c)
      val s =
        List.foldl (fn (e : Sgml.element, acc) =>
          case SgmlDtd.lookupElement (dtd, #gi e) of
            SOME {content = SgmlDtd.ModelSpec {inclusions, ...}, ...} =>
              StringSet.union (acc, StringSet.fromList inclusions)
          | _ => acc) StringSet.empty (ancestorElemsRootFirst c)
    in StringSet.toList s
    end

  fun inScopeExclusions (c : cursor) : string list =
    let
      val dtd = Sgml.dtdOf (#docTemplate c)
      val s =
        List.foldl (fn (e : Sgml.element, acc) =>
          case SgmlDtd.lookupElement (dtd, #gi e) of
            SOME {content = SgmlDtd.ModelSpec {exclusions, ...}, ...} =>
              StringSet.union (acc, StringSet.fromList exclusions)
          | _ => acc) StringSet.empty (ancestorElemsRootFirst c)
    in StringSet.toList s
    end

  (* ---- O(1) Local Edits ---- *)

  fun setAttr (name, value) (c : cursor) : cursor =
    let val ZNode z = #focus c
    in
      case #logical z of
        Sgml.Element e =>
          let
            val exists = List.exists (fn (a : Sgml.attribute) => Ascii.eqIgnoreCase (#name a, name)) (#attributes e)
            val attrs' =
              if exists then
                List.map (fn a =>
                  if Ascii.eqIgnoreCase (#name a, name) then
                    {name = #name a, value = value, attrType = #attrType a, specified = true}
                  else a) (#attributes e)
              else
                #attributes e @ [{name = name, value = value, attrType = SgmlDtd.CData, specified = true}]
            val focus' = ZNode {
              logical = Sgml.Element {
                gi = #gi e,
                attributes = attrs',
                linkAttributes = #linkAttributes e,
                children = #children e,
                omittedStart = #omittedStart e,
                omittedEnd = #omittedEnd e,
                included = #included e
              },
              origLogical = #origLogical z,
              cstOpt = #cstOpt z,
              attrsDirty = true,
              textDirty = #textDirty z,
              childrenDirty = #childrenDirty z,
              selfDirty = #selfDirty z,
              origIdx = #origIdx z,
              kidsOpt = #kidsOpt z
            }
          in
            {
              focus = focus',
              crumbs = #crumbs c,
              docTemplate = #docTemplate c,
              baseDocOpt = #baseDocOpt c,
              rewritten = #rewritten c + (if exists then 1 else 0),
              inserted = #inserted c + (if exists then 0 else 1),
              deleted = #deleted c
            }
          end
      | _ => c
    end

  fun removeAttr name (c : cursor) : cursor =
    let val ZNode z = #focus c
    in
      case #logical z of
        Sgml.Element e =>
          let
            val existed = List.exists (fn (a : Sgml.attribute) => Ascii.eqIgnoreCase (#name a, name)) (#attributes e)
          in
            if not existed then c
            else
              let
                val attrs' =
                  List.filter (fn (a : Sgml.attribute) => not (Ascii.eqIgnoreCase (#name a, name))) (#attributes e)
                val focus' = ZNode {
                  logical = Sgml.Element {
                    gi = #gi e,
                    attributes = attrs',
                    linkAttributes = #linkAttributes e,
                    children = #children e,
                    omittedStart = #omittedStart e,
                    omittedEnd = #omittedEnd e,
                    included = #included e
                  },
                  origLogical = #origLogical z,
                  cstOpt = #cstOpt z,
                  attrsDirty = true,
                  textDirty = #textDirty z,
                  childrenDirty = #childrenDirty z,
                  selfDirty = #selfDirty z,
                  origIdx = #origIdx z,
                  kidsOpt = #kidsOpt z
                }
              in
                {
                  focus = focus',
                  crumbs = #crumbs c,
                  docTemplate = #docTemplate c,
                  baseDocOpt = #baseDocOpt c,
                  rewritten = #rewritten c,
                  inserted = #inserted c,
                  deleted = #deleted c + 1
                }
              end
          end
      | _ => c
    end

  fun setText text (c : cursor) : cursor =
    let val ZNode z = #focus c
    in
      case #logical z of
        Sgml.Element e =>
          let
            val () =
              case #cstOpt z of
                SOME (C.CstElem ce) =>
                  if #hasEntityRef ce then
                    raise SgmlInput.mkError (
                      SgmlPos.EntityBoundary,
                      "ENTITY-BOUNDARY",
                      "cannot overwrite element " ^ #gi ce ^ " containing entity reference without explicit expansion",
                      NONE,
                      SgmlPos.start,
                      []
                    )
                  else ()
              | NONE => ()
            val focus' = ZNode {
              logical = Sgml.Element {
                gi = #gi e,
                attributes = #attributes e,
                linkAttributes = #linkAttributes e,
                children = if text = "" then [] else [Sgml.Text text],
                omittedStart = #omittedStart e,
                omittedEnd = #omittedEnd e,
                included = #included e
              },
              origLogical = #origLogical z,
              cstOpt = #cstOpt z,
              attrsDirty = #attrsDirty z,
              textDirty = true,
              childrenDirty = true,
              selfDirty = #selfDirty z,
              origIdx = #origIdx z,
              kidsOpt = NONE
            }
          in
            {
              focus = focus',
              crumbs = #crumbs c,
              docTemplate = #docTemplate c,
              baseDocOpt = #baseDocOpt c,
              rewritten = #rewritten c + 1,
              inserted = #inserted c,
              deleted = #deleted c
            }
          end
      | _ => c
    end

  fun replace n (c : cursor) : cursor =
    let
      val () =
        case (#crumbs c, n) of
          ([], Sgml.Element _) => ()
        | ([], _) =>
            raise SgmlInput.mkError (SgmlPos.Serialization, "ROOT-REPLACE",
                                     "cannot replace root element with a non-element node",
                                     NONE, SgmlPos.start, [])
        | _ => ()
    in
      {
        focus = mkFreshZNode n,
        crumbs = #crumbs c,
        docTemplate = #docTemplate c,
        baseDocOpt = #baseDocOpt c,
        rewritten = #rewritten c + 1,
        inserted = #inserted c,
        deleted = #deleted c
      }
    end

  fun insertBefore n (c : cursor) : cursor =
    case #crumbs c of
      cr :: rest =>
        {
          focus = #focus c,
          crumbs = {
            elem = #elem cr,
            origElem = #origElem cr,
            cstOpt = #cstOpt cr,
            attrsDirty = #attrsDirty cr,
            childrenDirty = true,
            selfDirty = #selfDirty cr,
            origIdx = #origIdx cr,
            leftRev = mkFreshZNode n :: #leftRev cr,
            right = #right cr
          } :: rest,
          docTemplate = #docTemplate c,
          baseDocOpt = #baseDocOpt c,
          rewritten = #rewritten c,
          inserted = #inserted c + 1,
          deleted = #deleted c
        }
    | [] => c

  fun insertAfter n (c : cursor) : cursor =
    case #crumbs c of
      cr :: rest =>
        {
          focus = #focus c,
          crumbs = {
            elem = #elem cr,
            origElem = #origElem cr,
            cstOpt = #cstOpt cr,
            attrsDirty = #attrsDirty cr,
            childrenDirty = true,
            selfDirty = #selfDirty cr,
            origIdx = #origIdx cr,
            leftRev = #leftRev cr,
            right = mkFreshZNode n :: #right cr
          } :: rest,
          docTemplate = #docTemplate c,
          baseDocOpt = #baseDocOpt c,
          rewritten = #rewritten c,
          inserted = #inserted c + 1,
          deleted = #deleted c
        }
    | [] => c

  fun delete (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        let
          val e = #elem cr
          val kidsZ = List.revAppend (#leftRev cr, #right cr)
          val kidsLogical = List.map (fn ZNode k => #logical k) kidsZ
          val parentLogical = Sgml.Element {
            gi = #gi e,
            attributes = #attributes e,
            linkAttributes = #linkAttributes e,
            children = kidsLogical,
            omittedStart = #omittedStart e,
            omittedEnd = #omittedEnd e,
            included = #included e
          }
          val parentZ = ZNode {
            logical = parentLogical,
            origLogical = Option.map Sgml.Element (#origElem cr),
            cstOpt = #cstOpt cr,
            attrsDirty = #attrsDirty cr,
            textDirty = false,
            childrenDirty = true,
            selfDirty = #selfDirty cr,
            origIdx = #origIdx cr,
            kidsOpt = SOME kidsZ
          }
        in
          SOME {
            focus = parentZ,
            crumbs = rest,
            docTemplate = #docTemplate c,
            baseDocOpt = #baseDocOpt c,
            rewritten = #rewritten c,
            inserted = #inserted c,
            deleted = #deleted c + 1
          }
        end

  (* ---- Lossless CST Reconstruction (once at `toDoc`) ---- *)

  fun giEq (a, b) = a = b orelse Ascii.eqIgnoreCase (a, b)

  fun escapeForQuote (syn : L.compiled_syntax, q : string, v : string) : string =
    let
      val buf = CharBuf.new (String.size v)
      val n = String.size v
      fun loop i =
        if i >= n then CharBuf.toString buf
        else if L.matchAt (v, i, q) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (q, 0))) ^ #refc syn);
           loop (i + String.size q))
        else if L.matchAt (v, i, #ero syn) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (#ero syn, 0))) ^ #refc syn);
           loop (i + String.size (#ero syn)))
        else
          let val c = String.sub (v, i)
          in
            if c = #"\t" orelse c = #"\n" orelse c = #"\r" then
              CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord c) ^ #refc syn)
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in loop 0
    end

  fun renderNodeWithDecl (decl : SgmlDecl.decl, dtd : SgmlDtd.dtd, n : Sgml.node) : string =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf decl)
      fun go nd =
        case nd of
          Sgml.Text s => SgmlParser.escapeText (syn, s)
        | Sgml.Sdata {entityName, text} =>
            if entityName <> "" then #ero syn ^ entityName ^ #refc syn
            else SgmlParser.escapeText (syn, text)
        | Sgml.ExternalData nm => #ero syn ^ nm ^ #refc syn
        | Sgml.Subdoc {entityName, ...} => #ero syn ^ entityName ^ #refc syn
        | Sgml.Comment c => #mdo syn ^ #com syn ^ c ^ #com syn ^ #mdc syn
        | Sgml.PI p => #pio syn ^ p ^ #pic syn
        | Sgml.Element e =>
            let
              val isEmpty = SgmlEmit.isDeclaredEmpty (dtd, #gi e) andalso null (#children e)
              val attrStr =
                String.concat (List.map (fn (a : Sgml.attribute) =>
                  " " ^ #name a ^ #vi syn ^ SgmlParser.escapeAttrVal (syn, #value a)) (#attributes e))
            in
              if isEmpty then #stago syn ^ #gi e ^ attrStr ^ #tagc syn
              else
                #stago syn ^ #gi e ^ attrStr ^ #tagc syn ^
                String.concat (List.map go (#children e)) ^
                #etago syn ^ #gi e ^ #tagc syn
            end
    in go n
    end

  fun renderStartTag (origSrc : string, syn : L.compiled_syntax,
                      C.CstElem ce, e : Sgml.element, origElemOpt : Sgml.element option,
                      attrsDirty : bool) : string =
    if not attrsDirty then
      (case #startTagSpan ce of
         SOME (ss, se) => String.substring (origSrc, ss, se - ss)
       | NONE => "")
    else
      let
        val curAttrs = #attributes e
        val origAttrs = case origElemOpt of SOME oe => #attributes oe | NONE => []
        fun findAttr (nm, xs : Sgml.attribute list) =
          List.find (fn (a : Sgml.attribute) => giEq (#name a, nm)) xs
        val preferQuote =
          case List.find (fn (a : C.attr_span) => isSome (#quote a)) (#attrs ce) of
            SOME {quote = SOME q, ...} => q
          | _ => #lit syn
        val addedAttrs =
          List.filter (fn (a : Sgml.attribute) =>
            #specified a andalso
            not (List.exists (fn (ca : C.attr_span) => giEq (#name ca, #name a)) (#attrs ce))) curAttrs
        val addedStr =
          String.concat (List.map (fn (a : Sgml.attribute) =>
            " " ^ #name a ^ #vi syn ^ preferQuote ^ escapeForQuote (syn, preferQuote, #value a) ^ preferQuote) addedAttrs)
      in
        case #startTagSpan ce of
          NONE =>
            #stago syn ^ #origGi ce ^ addedStr ^ #tagc syn
        | SOME (ss, se) =>
            let
              val insOff = #attrInsertOffset ce
              fun walkAttrs (pos, [], accRev) =
                    let
                      val tailBeforeIns = String.substring (origSrc, pos, insOff - pos)
                      val afterIns = String.substring (origSrc, insOff, se - insOff)
                    in
                      String.concat (List.rev (afterIns :: addedStr :: tailBeforeIns :: accRev))
                    end
                | walkAttrs (pos, (ca : C.attr_span) :: rest, accRev) =
                    let val (afs, afe) = #fullSpan ca
                    in
                      case findAttr (#name ca, curAttrs) of
                        NONE =>
                          let
                            val cutStart =
                              if afs > pos andalso Ascii.isSpace (String.sub (origSrc, afs - 1)) then
                                afs - 1
                              else afs
                            val prefix = String.substring (origSrc, pos, cutStart - pos)
                          in
                            walkAttrs (afe, rest, prefix :: accRev)
                          end
                      | SOME curAttr =>
                          let
                            val unchanged =
                              case findAttr (#name ca, origAttrs) of
                                SOME origAttr => #value origAttr = #value curAttr
                              | NONE => false
                          in
                            if unchanged then
                              let val seg = String.substring (origSrc, pos, afe - pos)
                              in walkAttrs (afe, rest, seg :: accRev)
                              end
                            else
                              (case (#quote ca, #valSpan ca, #minimized ca) of
                                 (SOME q, SOME (vs, ve), false) =>
                                   let
                                     val pre = String.substring (origSrc, pos, vs - pos)
                                     val vStr = escapeForQuote (syn, q, #value curAttr)
                                     val afterVal = String.substring (origSrc, ve, afe - ve)
                                   in
                                     walkAttrs (afe, rest, afterVal :: vStr :: pre :: accRev)
                                   end
                               | (NONE, SOME (vs, ve), false) =>
                                   let
                                     val pre = String.substring (origSrc, pos, vs - pos)
                                     val vStr =
                                       if SgmlEmit.isSimpleToken (syn, #value curAttr) then #value curAttr
                                       else SgmlParser.escapeAttrVal (syn, #value curAttr)
                                     val afterVal = String.substring (origSrc, ve, afe - ve)
                                   in
                                     walkAttrs (afe, rest, afterVal :: vStr :: pre :: accRev)
                                   end
                               | _ =>
                                   let
                                     val pre = String.substring (origSrc, pos, afs - pos)
                                     val repl = #origName ca ^ #vi syn ^ SgmlParser.escapeAttrVal (syn, #value curAttr)
                                   in
                                     walkAttrs (afe, rest, repl :: pre :: accRev)
                                   end)
                          end
                    end
            in
              walkAttrs (ss, #attrs ce, [])
            end
      end

  fun renderZNode (origSrc : string, decl : SgmlDecl.decl, syn : L.compiled_syntax,
                   dtd : SgmlDtd.dtd, zn as ZNode z : znode) : string =
    if not (znodeDirty zn) andalso isSome (#cstOpt z) then
      let val C.CstElem ce = valOf (#cstOpt z)
          val (fs, fe) = #fullSpan ce
      in String.substring (origSrc, fs, fe - fs)
      end
    else if not (#selfDirty z) andalso isSome (#cstOpt z) then
      (case #logical z of
         Sgml.Element e =>
           let
             val C.CstElem ce = valOf (#cstOpt z)
             val origElemOpt =
               case #origLogical z of
                 SOME (Sgml.Element oe) => SOME oe
               | _ => NONE
             val startStr0 = renderStartTag (origSrc, syn, C.CstElem ce, e, origElemOpt, #attrsDirty z)
             val contentStr =
               if not (#childrenDirty z) then
                 String.substring (origSrc, #contentStart ce, #contentEnd ce - #contentStart ce)
               else if #textDirty z then
                 let
                   val txt =
                     case #children e of
                       [Sgml.Text s] => s
                     | _ => Sgml.textContent e
                   val esc = SgmlParser.escapeText (syn, txt)
                 in
                   if #endKind ce = C.NetEnd andalso isSome (#endTagSpan ce)
                      andalso String.size (#net syn) > 0 andalso String.isSubstring (#net syn) esc then
                     let
                       val net = #net syn
                       val en = String.size esc
                       val b = CharBuf.new en
                       val repl = #cro syn ^ Int.toString (Char.ord (String.sub (net, 0))) ^ #refc syn
                       fun lp i =
                         if i >= en then CharBuf.toString b
                         else if L.matchAt (esc, i, net) then (CharBuf.pushString (b, repl); lp (i + 1))
                         else (CharBuf.pushChar (b, String.sub (esc, i)); lp (i + 1))
                     in lp 0
                     end
                   else esc
                 end
               else
                 renderDirtyChildren (origSrc, decl, syn, dtd, C.CstElem ce, origElemOpt, expandKids zn)
             val (_, fe) = #fullSpan ce
             val endStr0 = String.substring (origSrc, #contentEnd ce, fe - #contentEnd ce)
             val (startStr, endStr) =
               if #endKind ce = C.NetEnd andalso not (isSome (#endTagSpan ce)) andalso contentStr <> "" then
                 let
                   val suf = Option.getOpt (#nestc syn, "") ^ #net syn
                   val sLen = String.size startStr0
                   val sufLen = String.size suf
                   val openFixed =
                     if sufLen > 0 andalso String.isSuffix suf startStr0 then
                       String.substring (startStr0, 0, sLen - sufLen) ^ #tagc syn
                     else startStr0
                 in
                   (openFixed, #etago syn ^ #origGi ce ^ #tagc syn)
                 end
               else (startStr0, endStr0)
           in
             startStr ^ contentStr ^ endStr
           end
       | n => renderNodeWithDecl (decl, dtd, n))
    else
      renderNodeWithDecl (decl, dtd, #logical z)

  and renderDirtyChildren (origSrc : string, decl : SgmlDecl.decl, syn : L.compiled_syntax,
                           dtd : SgmlDtd.dtd, C.CstElem parentCe, origElemOpt : Sgml.element option,
                           zkids : znode list) : string =
    let
      (* Compute expected original child indices per gap between original CST elements *)
      val origElemChildIdxs : (int * C.cst_elem_rec * int list) list =
        case origElemOpt of
          NONE => []
        | SOME oe =>
            let
              fun scan ([], _, csts, nonRev, acc) =
                    List.rev acc
                | scan (ch :: rest, idx, csts, nonRev, acc) =
                    case ch of
                      Sgml.Element _ =>
                        (case csts of
                           cst :: cs => scan (rest, idx + 1, cs, [], (idx, cst, List.rev nonRev) :: acc)
                         | [] => scan (rest, idx + 1, [], idx :: nonRev, acc))
                    | _ => scan (rest, idx + 1, csts, idx :: nonRev, acc)
            in
              scan (#children oe, 0, #children parentCe, [], [])
            end

      val trailingOrigNonElems : int list =
        case origElemOpt of
          NONE => []
        | SOME oe =>
            let
              val lastElemIdx =
                case List.rev origElemChildIdxs of
                  (idx, _, _) :: _ => idx
                | [] => ~1
              fun collect ([], _, acc) = List.rev acc
                | collect (ch :: rest, idx, acc) =
                    if idx > lastElemIdx then collect (rest, idx + 1, idx :: acc)
                    else collect (rest, idx + 1, acc)
            in
              collect (#children oe, 0, [])
            end

      fun isAnchorCst (ZNode kz) =
        not (#selfDirty kz) andalso isSome (#cstOpt kz) andalso isSome (#origIdx kz)

      fun anchorMeta (ZNode kz) =
        (valOf (#origIdx kz), valOf (#cstOpt kz))

      fun gapMatchesExpected (seg : znode list, expected : int list) : bool =
        let
          fun extract ([], acc) = SOME (List.rev acc)
            | extract (ZNode kz :: rest, acc) =
                if #selfDirty kz orelse not (isSome (#origIdx kz)) then NONE
                else extract (rest, valOf (#origIdx kz) :: acc)
        in
          case extract (seg, []) of
            SOME ids => ids = expected
          | NONE => false
        end

      val initGapStart = #contentStart parentCe
      val parentEnd = #contentEnd parentCe

      fun walk (prevPos : int, curRemCstMeta, nodes : znode list,
                segRev : znode list, accRev : string list) : string =
        case nodes of
          [] =>
            let
              val seg = List.rev segRev
              val expectedTail =
                if null curRemCstMeta then trailingOrigNonElems else []
              val tailStr =
                if null curRemCstMeta andalso gapMatchesExpected (seg, expectedTail) then
                  String.substring (origSrc, prevPos, parentEnd - prevPos)
                else if null expectedTail andalso not (List.exists (fn ZNode kz => not (#selfDirty kz)) seg)
                        andalso null curRemCstMeta then
                  String.concat (List.map (fn n => renderZNode (origSrc, decl, syn, dtd, n)) seg) ^
                  String.substring (origSrc, prevPos, parentEnd - prevPos)
                else
                  String.concat (List.map (fn n => renderZNode (origSrc, decl, syn, dtd, n)) seg)
            in
              String.concat (List.rev (tailStr :: accRev))
            end
        | nd :: rest =>
            if isAnchorCst nd then
              let
                val (origIdx, C.CstElem anchorCe) = anchorMeta nd
                val (afs, afe) = #fullSpan anchorCe
                val seg = List.rev segRev
                (* Check whether this anchor matches the next remaining original CST element *)
                val (expectedNonElems, isConsecutive, nextMeta) =
                  case curRemCstMeta of
                    (nextIdx, _, expNon) :: restMeta =>
                      if nextIdx = origIdx then (expNon, true, restMeta)
                      else
                        let
                          fun dropUntil [] = ([], [])
                            | dropUntil ((i, c, ne) :: rm) =
                                if i = origIdx then (ne, rm)
                                else if i > origIdx then ([], (i, c, ne) :: rm)
                                else dropUntil rm
                          val (_, remAfter) = dropUntil curRemCstMeta
                        in
                          ([], false, remAfter)
                        end
                  | [] => ([], false, [])
                val gapStr =
                  if isConsecutive andalso gapMatchesExpected (seg, expectedNonElems) then
                    String.substring (origSrc, prevPos, afs - prevPos)
                  else if isConsecutive andalso null expectedNonElems andalso
                          not (List.exists (fn ZNode kz => isSome (#origIdx kz)) seg) then
                    (* Inserted nodes around empty/ignorable-whitespace gap: emit new nodes + original gap *)
                    String.concat (List.map (fn n => renderZNode (origSrc, decl, syn, dtd, n)) seg) ^
                    String.substring (origSrc, prevPos, afs - prevPos)
                  else
                    String.concat (List.map (fn n => renderZNode (origSrc, decl, syn, dtd, n)) seg)
                val anchorStr = renderZNode (origSrc, decl, syn, dtd, nd)
              in
                walk (afe, nextMeta, rest, [], anchorStr :: gapStr :: accRev)
              end
            else
              walk (prevPos, curRemCstMeta, rest, nd :: segRev, accRev)
    in
      walk (initGapStart, origElemChildIdxs, zkids, [], [])
    end

  fun toDocumentFromRoot (c : cursor, r : cursor) : Sgml.document =
    let
      val Sgml.DocumentRec tmpl = #docTemplate c
      val ZNode rz = #focus r
      val rootElem =
        case #logical rz of
          Sgml.Element e => e
        | _ => #root tmpl
    in
      Sgml.DocumentRec {
        decl = #decl tmpl,
        encoding = #encoding tmpl,
        baseUri = #baseUri tmpl,
        prolog = #prolog tmpl,
        doctypeName = #doctypeName tmpl,
        publicId = #publicId tmpl,
        systemId = #systemId tmpl,
        dtd = #dtd tmpl,
        root = rootElem,
        concur = #concur tmpl,
        epilog = #epilog tmpl,
        entityInventory = #entityInventory tmpl
      }
    end

  fun toDocument (c : cursor) : Sgml.document =
    toDocumentFromRoot (c, root c)

  fun toDoc (c : cursor) : SgmlDoc.doc option =
    case #baseDocOpt c of
      NONE => NONE
    | SOME baseDoc =>
        if #rewritten c = 0 andalso #inserted c = 0 andalso #deleted c = 0 then
          SOME baseDoc
        else
          let
            val r = root c
            val ZNode rz = #focus r
          in
            if not (znodeDirty (#focus r)) then SOME baseDoc
            else
              let
                val origSrc = #curSource baseDoc
                val logicalDoc = toDocumentFromRoot (c, r)
                val decl = Sgml.declOf logicalDoc
                val dtd = Sgml.dtdOf logicalDoc
                val syn = L.compileSyntax (SgmlDecl.syntaxOf decl)
                val nextSrc =
                  case #rootElem (#index baseDoc) of
                    SOME (C.CstElem rootCe) =>
                      let
                        val (rfs, rfe) = #fullSpan rootCe
                        val rootRendered = renderZNode (origSrc, decl, syn, dtd, #focus r)
                      in
                        String.substring (origSrc, 0, rfs) ^ rootRendered ^ String.extract (origSrc, rfe, NONE)
                      end
                  | NONE => Sgml.toString logicalDoc
                val nextLogical =
                  Sgml.parseWith (#cfg baseDoc) nextSrc
                  handle SgmlPos.SgmlError _ => logicalDoc
                val nextIdx = C.buildIndex (Sgml.declOf nextLogical, Sgml.dtdOf nextLogical, nextSrc)
              in
                SOME {
                  cfg = #cfg baseDoc,
                  origSource = #origSource baseDoc,
                  curSource = nextSrc,
                  encoding = #encoding baseDoc,
                  hadBom = #hadBom baseDoc,
                  logical = nextLogical,
                  index = nextIdx,
                  rewritten = #rewritten baseDoc + #rewritten c,
                  inserted = #inserted baseDoc + #inserted c,
                  deleted = #deleted baseDoc + #deleted c
                }
              end
          end
end
