(* Pure functional Huet zipper over `SgmlDoc.doc` and `Sgml.document`. *)
structure SgmlCursor :> SGML_CURSOR =
struct
  type crumb = {
    elem : Sgml.element,
    leftRev : Sgml.node list,
    right : Sgml.node list
  }

  type cursor = {
    focus : Sgml.node,
    crumbs : crumb list,
    docTemplate : Sgml.document,
    cstOpt : SgmlDoc.doc option
  }

  fun fromDocument (doc : Sgml.document) : cursor = {
    focus = Sgml.Element (Sgml.rootOf doc),
    crumbs = [],
    docTemplate = doc,
    cstOpt = NONE
  }

  fun fromDoc (d : SgmlDoc.doc) : cursor = {
    focus = Sgml.Element (Sgml.rootOf (SgmlDoc.toSgml d)),
    crumbs = [],
    docTemplate = SgmlDoc.toSgml d,
    cstOpt = SOME d
  }

  fun current (c : cursor) = #focus c

  fun currentElement (c : cursor) =
    case #focus c of
      Sgml.Element e => SOME e
    | _ => NONE

  fun rebuildParent (cr : crumb, curNode : Sgml.node) : Sgml.element =
    let
      val e = #elem cr
      val kids = List.revAppend (#leftRev cr, curNode :: #right cr)
    in
      {
        gi = #gi e,
        attributes = #attributes e,
        linkAttributes = #linkAttributes e,
        children = kids,
        omittedStart = #omittedStart e,
        omittedEnd = #omittedEnd e,
        included = #included e
      }
    end

  fun parent (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        SOME {
          focus = Sgml.Element (rebuildParent (cr, #focus c)),
          crumbs = rest,
          docTemplate = #docTemplate c,
          cstOpt = #cstOpt c
        }

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      Sgml.Element e =>
        (case #children e of
           [] => NONE
         | ch :: rest =>
             SOME {
               focus = ch,
               crumbs = {elem = e, leftRev = [], right = rest} :: #crumbs c,
               docTemplate = #docTemplate c,
               cstOpt = #cstOpt c
             })
    | _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      Sgml.Element e =>
        (case List.rev (#children e) of
           [] => NONE
         | ch :: leftRev =>
             SOME {
               focus = ch,
               crumbs = {elem = e, leftRev = leftRev, right = []} :: #crumbs c,
               docTemplate = #docTemplate c,
               cstOpt = #cstOpt c
             })
    | _ => NONE

  fun nextSibling (c : cursor) : cursor option =
    case #crumbs c of
      {elem, leftRev, right = r :: rs} :: rest =>
        SOME {
          focus = r,
          crumbs = {elem = elem, leftRev = #focus c :: leftRev, right = rs} :: rest,
          docTemplate = #docTemplate c,
          cstOpt = #cstOpt c
        }
    | _ => NONE

  fun prevSibling (c : cursor) : cursor option =
    case #crumbs c of
      {elem, leftRev = l :: ls, right} :: rest =>
        SOME {
          focus = l,
          crumbs = {elem = elem, leftRev = ls, right = #focus c :: right} :: rest,
          docTemplate = #docTemplate c,
          cstOpt = #cstOpt c
        }
    | _ => NONE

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

  (* 1-based element child-index coordinates `[1, i1, i2, ...]` from root *)
  fun treeLocOf (c : cursor) : int list =
    let
      fun elemIndexBefore (nodes : Sgml.node list) =
        List.foldl (fn (Sgml.Element _, k) => k + 1 | (_, k) => k) 0 nodes
      fun climb ([], acc) = 1 :: acc
        | climb ({leftRev, ...} :: rest, acc) =
            climb (rest, (elemIndexBefore leftRev + 1) :: acc)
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
      val all = descendantsOrSelf r
    in
      List.find hasId all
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

  (* Navigate back to the same element treeLoc inside a freshly updated SgmlDoc.doc *)
  fun refocusAt (coords : int list, d : SgmlDoc.doc) : cursor =
    let
      val r = fromDoc d
      fun descend ([], cur) = cur
        | descend (idx :: rest, cur) =
            let
              val kids = childElements cur
              fun nth1 (_, []) = NONE
                | nth1 (1, x :: _) = SOME x
                | nth1 (k, _ :: xs) = nth1 (k - 1, xs)
            in
              case nth1 (idx, kids) of
                SOME ch => descend (rest, ch)
              | NONE => cur
            end
    in
      case coords of
        1 :: tail => descend (tail, r)
      | _ => r
    end

  fun applyCstEdit (c : cursor, editCst : SgmlDoc.doc * SgmlPath.path -> SgmlDoc.doc,
                    editPure : cursor -> cursor) : cursor =
    case #cstOpt c of
      SOME d =>
        let
          val coords = treeLocOf c
          val p = SgmlPath.treeLoc coords
          val d' = editCst (d, p)
        in
          refocusAt (coords, d')
        end
    | NONE => editPure c

  fun setAttr (name, value) (c : cursor) : cursor =
    applyCstEdit (c, fn (d, p) => SgmlDoc.setAttr (d, p, name, value), fn cur =>
      case #focus cur of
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
          in
            {
              focus = Sgml.Element {
                gi = #gi e, attributes = attrs', linkAttributes = #linkAttributes e,
                children = #children e, omittedStart = #omittedStart e,
                omittedEnd = #omittedEnd e, included = #included e
              },
              crumbs = #crumbs cur, docTemplate = #docTemplate cur, cstOpt = NONE
            }
          end
      | _ => cur)

  fun removeAttr name (c : cursor) : cursor =
    applyCstEdit (c, fn (d, p) => SgmlDoc.removeAttr (d, p, name), fn cur =>
      case #focus cur of
        Sgml.Element e =>
          let
            val attrs' = List.filter (fn (a : Sgml.attribute) => not (Ascii.eqIgnoreCase (#name a, name))) (#attributes e)
          in
            {
              focus = Sgml.Element {
                gi = #gi e, attributes = attrs', linkAttributes = #linkAttributes e,
                children = #children e, omittedStart = #omittedStart e,
                omittedEnd = #omittedEnd e, included = #included e
              },
              crumbs = #crumbs cur, docTemplate = #docTemplate cur, cstOpt = NONE
            }
          end
      | _ => cur)

  fun setText text (c : cursor) : cursor =
    applyCstEdit (c, fn (d, p) => SgmlDoc.setText (d, p, text), fn cur =>
      case #focus cur of
        Sgml.Element e =>
          {
            focus = Sgml.Element {
              gi = #gi e, attributes = #attributes e, linkAttributes = #linkAttributes e,
              children = if text = "" then [] else [Sgml.Text text],
              omittedStart = #omittedStart e, omittedEnd = #omittedEnd e, included = #included e
            },
            crumbs = #crumbs cur, docTemplate = #docTemplate cur, cstOpt = NONE
          }
      | _ => cur)

  fun replace n (c : cursor) : cursor =
    applyCstEdit (c, fn (d, p) => SgmlDoc.replaceNode (d, p, n), fn cur =>
      {focus = n, crumbs = #crumbs cur, docTemplate = #docTemplate cur, cstOpt = NONE})

  fun insertBefore n (c : cursor) : cursor =
    applyCstEdit (c, fn (d, p) => SgmlDoc.insertBefore (d, p, n), fn cur =>
      case #crumbs cur of
        {elem, leftRev, right} :: rest =>
          {focus = #focus cur,
           crumbs = {elem = elem, leftRev = n :: leftRev, right = right} :: rest,
           docTemplate = #docTemplate cur, cstOpt = NONE}
      | [] => cur)

  fun insertAfter n (c : cursor) : cursor =
    applyCstEdit (c, fn (d, p) => SgmlDoc.insertAfter (d, p, n), fn cur =>
      case #crumbs cur of
        {elem, leftRev, right} :: rest =>
          {focus = #focus cur,
           crumbs = {elem = elem, leftRev = leftRev, right = n :: right} :: rest,
           docTemplate = #docTemplate cur, cstOpt = NONE}
      | [] => cur)

  fun delete (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        (case #cstOpt c of
           SOME d =>
             let
               val coords = treeLocOf c
               val parCoords = List.take (coords, length coords - 1)
               val d' = SgmlDoc.deleteNode (d, SgmlPath.treeLoc coords)
             in SOME (refocusAt (parCoords, d'))
             end
         | NONE =>
             let
               val e = #elem cr
               val kids = List.revAppend (#leftRev cr, #right cr)
               val parentElem : Sgml.element = {
                 gi = #gi e, attributes = #attributes e, linkAttributes = #linkAttributes e,
                 children = kids, omittedStart = #omittedStart e,
                 omittedEnd = #omittedEnd e, included = #included e
               }
             in
               SOME {focus = Sgml.Element parentElem, crumbs = rest,
                     docTemplate = #docTemplate c, cstOpt = NONE}
             end)

  fun toDoc (c : cursor) : SgmlDoc.doc option = #cstOpt c

  fun toDocument (c : cursor) : Sgml.document =
    case #cstOpt c of
      SOME d => SgmlDoc.toSgml d
    | NONE =>
        let
          val r = root c
          val Sgml.DocumentRec tmpl = #docTemplate c
          val rootElem =
            case #focus r of
              Sgml.Element e => e
            | _ => #root tmpl
        in
          Sgml.DocumentRec {
            decl = #decl tmpl, encoding = #encoding tmpl, baseUri = #baseUri tmpl,
            prolog = #prolog tmpl, doctypeName = #doctypeName tmpl,
            publicId = #publicId tmpl, systemId = #systemId tmpl,
            dtd = #dtd tmpl, root = rootElem, concur = #concur tmpl,
            epilog = #epilog tmpl, entityInventory = #entityInventory tmpl
          }
        end
end
