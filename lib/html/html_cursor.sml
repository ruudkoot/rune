(* Pure Huet zipper cursor over HTML documents, elements, and inert `<template>`
   fragments with XPath axes, HTML contextual resolution, and functional edits. *)

(* Implements: HTML_CURSOR *)
structure HtmlCursor :> HTML_CURSOR =
struct
  datatype crumb =
      ElementChildren of {
        ns : Html.namespace,
        tag : string,
        attributes : Html.attribute list,
        leftRev : Html.node list,
        right : Html.node list,
        templateContent : Html.node list option
      }
    | TemplateFragment of {
        ns : Html.namespace,
        tag : string,
        attributes : Html.attribute list,
        children : Html.node list,
        leftRev : Html.node list,
        right : Html.node list
      }

  type doc_context = {
    quirks : Html.quirks_mode,
    encoding : Encoding.scheme,
    baseUri : string option,
    beforeNodesRev : Html.doc_node list,
    afterNodes : Html.doc_node list
  }

  type cursor = {
    docContext : doc_context option,
    focus : Html.node,
    crumbs : crumb list
  }

  fun fromDocument (doc : Html.document) : cursor option =
    let
      fun split [] _ = NONE
        | split (Html.DocElement el :: rest) beforeRev =
            SOME (beforeRev, el, rest)
        | split (n :: rest) beforeRev =
            split rest (n :: beforeRev)
    in
      case split (#nodes doc) [] of
        NONE => NONE
      | SOME (beforeRev, rootEl, after) =>
          SOME {
            docContext = SOME {
              quirks = #quirks doc,
              encoding = #encoding doc,
              baseUri = #baseUri doc,
              beforeNodesRev = beforeRev,
              afterNodes = after
            },
            focus = Html.Element rootEl,
            crumbs = []
          }
    end

  fun fromElement (elem : Html.element) : cursor =
    {
      docContext = NONE,
      focus = Html.Element elem,
      crumbs = []
    }

  fun current (c : cursor) : Html.node = #focus c

  fun currentElement (c : cursor) : Html.element option =
    case #focus c of
      Html.Element el => SOME el
    | _ => NONE

  fun quirksMode (c : cursor) : Html.quirks_mode =
    case #docContext c of
      SOME ctx => #quirks ctx
    | NONE => Html.NoQuirks

  fun parent (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | ElementChildren {ns, tag, attributes, leftRev, right, templateContent} :: rest =>
        let
          val ch = List.revAppend (leftRev, #focus c :: right)
          val el : Html.element = {
            ns = ns,
            tag = tag,
            attributes = attributes,
            children = ch,
            templateContent = templateContent
          }
        in
          SOME {docContext = #docContext c, focus = Html.Element el, crumbs = rest}
        end
    | TemplateFragment {ns, tag, attributes, children, leftRev, right} :: rest =>
        let
          val tch = List.revAppend (leftRev, #focus c :: right)
          val el : Html.element = {
            ns = ns,
            tag = tag,
            attributes = attributes,
            children = children,
            templateContent = SOME tch
          }
        in
          SOME {docContext = #docContext c, focus = Html.Element el, crumbs = rest}
        end

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun firstChild (c : cursor) : cursor option =
    case currentElement c of
      SOME el =>
        (case #children el of
           [] => NONE
         | ch1 :: rest =>
             let
               val cr = ElementChildren {
                 ns = #ns el,
                 tag = #tag el,
                 attributes = #attributes el,
                 leftRev = [],
                 right = rest,
                 templateContent = #templateContent el
               }
             in
               SOME {docContext = #docContext c, focus = ch1, crumbs = cr :: #crumbs c}
             end)
    | NONE => NONE

  fun lastChild (c : cursor) : cursor option =
    case currentElement c of
      SOME el =>
        (case List.rev (#children el) of
           [] => NONE
         | chLast :: leftRev =>
             let
               val cr = ElementChildren {
                 ns = #ns el,
                 tag = #tag el,
                 attributes = #attributes el,
                 leftRev = leftRev,
                 right = [],
                 templateContent = #templateContent el
               }
             in
               SOME {docContext = #docContext c, focus = chLast, crumbs = cr :: #crumbs c}
             end)
    | NONE => NONE

  fun nextSibling (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | ElementChildren {ns, tag, attributes, leftRev, right, templateContent} :: rest =>
        (case right of
           [] => NONE
         | r1 :: rs =>
             let
               val cr = ElementChildren {
                 ns = ns,
                 tag = tag,
                 attributes = attributes,
                 leftRev = #focus c :: leftRev,
                 right = rs,
                 templateContent = templateContent
               }
             in
               SOME {docContext = #docContext c, focus = r1, crumbs = cr :: rest}
             end)
    | TemplateFragment {ns, tag, attributes, children, leftRev, right} :: rest =>
        (case right of
           [] => NONE
         | r1 :: rs =>
             let
               val cr = TemplateFragment {
                 ns = ns,
                 tag = tag,
                 attributes = attributes,
                 children = children,
                 leftRev = #focus c :: leftRev,
                 right = rs
               }
             in
               SOME {docContext = #docContext c, focus = r1, crumbs = cr :: rest}
             end)

  fun prevSibling (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | ElementChildren {ns, tag, attributes, leftRev, right, templateContent} :: rest =>
        (case leftRev of
           [] => NONE
         | l1 :: ls =>
             let
               val cr = ElementChildren {
                 ns = ns,
                 tag = tag,
                 attributes = attributes,
                 leftRev = ls,
                 right = #focus c :: right,
                 templateContent = templateContent
               }
             in
               SOME {docContext = #docContext c, focus = l1, crumbs = cr :: rest}
             end)
    | TemplateFragment {ns, tag, attributes, children, leftRev, right} :: rest =>
        (case leftRev of
           [] => NONE
         | l1 :: ls =>
             let
               val cr = TemplateFragment {
                 ns = ns,
                 tag = tag,
                 attributes = attributes,
                 children = children,
                 leftRev = ls,
                 right = #focus c :: right
               }
             in
               SOME {docContext = #docContext c, focus = l1, crumbs = cr :: rest}
             end)

  fun enterTemplate (c : cursor) : cursor option =
    case currentElement c of
      SOME el =>
        (case #templateContent el of
           SOME (t1 :: trest) =>
             let
               val cr = TemplateFragment {
                 ns = #ns el,
                 tag = #tag el,
                 attributes = #attributes el,
                 children = #children el,
                 leftRev = [],
                 right = trest
               }
             in
               SOME {docContext = #docContext c, focus = t1, crumbs = cr :: #crumbs c}
             end
         | _ => NONE)
    | NONE => NONE

  fun isInsideTemplate (c : cursor) : bool =
    List.exists (fn TemplateFragment _ => true | _ => false) (#crumbs c)

  fun followingSiblings (c : cursor) : cursor list =
    let
      fun loop (cur, accRev) =
        case nextSibling cur of
          NONE => List.rev accRev
        | SOME nxt => loop (nxt, nxt :: accRev)
    in
      loop (c, [])
    end

  fun precedingSiblings (c : cursor) : cursor list =
    let
      fun loop (cur, acc) =
        case prevSibling cur of
          NONE => acc
        | SOME prv => loop (prv, prv :: acc)
    in
      loop (c, [])
    end

  fun children (c : cursor) : cursor list =
    case firstChild c of
      NONE => []
    | SOME fc => fc :: followingSiblings fc

  fun childElements (c : cursor) : cursor list =
    List.filter (fn ch => Option.isSome (currentElement ch)) (children c)

  fun ancestors (c : cursor) : cursor list =
    let
      fun loop (cur, accRev) =
        case parent cur of
          NONE => List.rev accRev
        | SOME p => loop (p, p :: accRev)
    in
      loop (c, [])
    end

  fun ancestorsOrSelf (c : cursor) : cursor list = c :: ancestors c

  fun descendantsOrSelf (c : cursor) : cursor list =
    let
      fun go ([], accRev) = List.rev accRev
        | go (cur :: stack, accRev) =
            let
              val stack1 =
                case nextSibling cur of
                    SOME ns => ns :: stack
                  | NONE => stack
              val stack2 =
                case firstChild cur of
                    SOME fc => fc :: stack1
                  | NONE => stack1
            in
              go (stack2, cur :: accRev)
            end
    in
      case firstChild c of
          NONE => [c]
        | SOME fc => go ([fc], [c])
    end

  fun findFirstInSubtree (pred : cursor -> bool) (c : cursor) : cursor option =
    if pred c then SOME c
    else
      let
        fun go [] = NONE
          | go (cur :: stack) =
              if pred cur then SOME cur
              else
                let
                  val stack1 =
                    case nextSibling cur of
                        SOME ns => ns :: stack
                      | NONE => stack
                  val stack2 =
                    case firstChild cur of
                        SOME fc => fc :: stack1
                      | NONE => stack1
                in
                  go stack2
                end
      in
        case firstChild c of
            NONE => NONE
          | SOME fc => go [fc]
      end

  fun descendants (c : cursor) : cursor list =
    case descendantsOrSelf c of
      [] => []
    | _ :: ds => ds

  fun preceding (c : cursor) : cursor list =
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

  fun following (c : cursor) : cursor list =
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

  fun elementChainTopDown (c : cursor) : Html.element list =
    let
      val path = List.rev (ancestorsOrSelf c)
    in
      List.mapPartial currentElement path
    end

  fun lang (c : cursor) : string option =
    let
      val chain = elementChainTopDown c
      fun step (el : Html.element, acc) =
        case Html.getAttrNs (el, Html.XmlNs, "lang") of
            SOME "" => NONE
          | SOME v => SOME v
          | NONE =>
              (case Html.getAttr (el, "lang") of
                   SOME "" => NONE
                 | SOME v => SOME v
                 | NONE =>
                     (case Html.getAttr (el, "xml:lang") of
                          SOME "" => NONE
                        | SOME v => SOME v
                        | NONE => acc))
    in
      List.foldl step NONE chain
    end

  fun dir (c : cursor) : string option =
    let
      val chain = elementChainTopDown c
      fun step (el : Html.element, acc) =
        case Html.getAttr (el, "dir") of
            SOME v =>
              let val lv = HtmlTables.lowerStr v in
                if lv = "ltr" orelse lv = "rtl" orelse lv = "auto" then SOME lv
                else acc
              end
          | NONE => acc
    in
      List.foldl step NONE chain
    end

  fun parseUriOpt s =
    (SOME (Uri.parse (Uri.Rfc3986, s))) handle Uri.InvalidUri _ => NONE

  fun findDocBaseHref (c : cursor) : string option =
    let
      val r = root c
      fun isBaseWithHref cur =
        case currentElement cur of
            SOME el =>
              #ns el = Html.HtmlNs andalso #tag el = "base"
              andalso Option.isSome (Html.getAttr (el, "href"))
          | NONE => false
    in
      case findFirstInSubtree isBaseWithHref r of
          SOME cur =>
            (case currentElement cur of
                 SOME el => Html.getAttr (el, "href")
               | NONE => NONE)
        | NONE => NONE
    end

  fun baseUri (c : cursor) : Uri.t option =
    let
      val docBaseFallback =
        case #docContext c of
          SOME ctx =>
            (case #baseUri ctx of
               SOME s => parseUriOpt s
             | NONE => NONE)
        | NONE => NONE

      val docBase =
        case findDocBaseHref c of
          NONE => docBaseFallback
        | SOME baseHref =>
            (case parseUriOpt baseHref of
               NONE => docBaseFallback
             | SOME refUri =>
                 if Uri.hasScheme refUri then
                   SOME refUri
                 else
                   (case docBaseFallback of
                      SOME b =>
                        ((SOME (Uri.resolve {base = b, reference = refUri}))
                         handle Uri.InvalidUri _ => docBaseFallback)
                    | NONE => NONE))

      val chain = elementChainTopDown c
      fun step (el : Html.element, acc) =
        case Html.getAttr (el, "xml:base") of
          NONE =>
            (case Html.getAttrNs (el, Html.XmlNs, "base") of
               NONE => acc
             | SOME raw => resolveRaw (raw, acc))
        | SOME raw => resolveRaw (raw, acc)
      and resolveRaw (raw, acc) =
        case parseUriOpt raw of
          NONE => acc
        | SOME r =>
            if Uri.hasScheme r then SOME r
            else
              (case acc of
                 NONE => SOME r
               | SOME b =>
                   ((SOME (Uri.resolve {base = b, reference = r}))
                    handle Uri.InvalidUri _ => acc))
    in
      List.foldl step docBase chain
    end

  fun resolveHref (c : cursor, href : string) : Uri.t option =
    case parseUriOpt href of
      NONE => NONE
    | SOME refUri =>
        if Uri.hasScheme refUri then
          SOME refUri
        else
          (case baseUri c of
             NONE => NONE
           | SOME b =>
               ((SOME (Uri.resolve {base = b, reference = refUri}))
                handle Uri.InvalidUri _ => NONE))

  fun findById (doc : Html.document, idStr : string) : cursor option =
    if idStr = "" then NONE
    else
      case fromDocument doc of
          NONE => NONE
        | SOME r =>
            let
              fun matches cur =
                case currentElement cur of
                    SOME el => Html.getAttr (el, "id") = SOME idStr
                  | NONE => false
            in
              findFirstInSubtree matches r
            end

  fun replace (n : Html.node) (c : cursor) : cursor =
    {docContext = #docContext c, focus = n, crumbs = #crumbs c}

  fun insertBefore (n : Html.node) (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | ElementChildren {ns, tag, attributes, leftRev, right, templateContent} :: rest =>
        SOME {
          docContext = #docContext c,
          focus = #focus c,
          crumbs = ElementChildren {
            ns = ns,
            tag = tag,
            attributes = attributes,
            leftRev = n :: leftRev,
            right = right,
            templateContent = templateContent
          } :: rest
        }
    | TemplateFragment {ns, tag, attributes, children, leftRev, right} :: rest =>
        SOME {
          docContext = #docContext c,
          focus = #focus c,
          crumbs = TemplateFragment {
            ns = ns,
            tag = tag,
            attributes = attributes,
            children = children,
            leftRev = n :: leftRev,
            right = right
          } :: rest
        }

  fun insertAfter (n : Html.node) (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | ElementChildren {ns, tag, attributes, leftRev, right, templateContent} :: rest =>
        SOME {
          docContext = #docContext c,
          focus = #focus c,
          crumbs = ElementChildren {
            ns = ns,
            tag = tag,
            attributes = attributes,
            leftRev = leftRev,
            right = n :: right,
            templateContent = templateContent
          } :: rest
        }
    | TemplateFragment {ns, tag, attributes, children, leftRev, right} :: rest =>
        SOME {
          docContext = #docContext c,
          focus = #focus c,
          crumbs = TemplateFragment {
            ns = ns,
            tag = tag,
            attributes = attributes,
            children = children,
            leftRev = leftRev,
            right = n :: right
          } :: rest
        }

  fun appendChild (n : Html.node) (c : cursor) : cursor option =
    case currentElement c of
      NONE => NONE
    | SOME el =>
        let
          val el' =
            case #templateContent el of
              SOME tc =>
                {
                  ns = #ns el,
                  tag = #tag el,
                  attributes = #attributes el,
                  children = #children el,
                  templateContent = SOME (tc @ [n])
                }
            | NONE =>
                {
                  ns = #ns el,
                  tag = #tag el,
                  attributes = #attributes el,
                  children = #children el @ [n],
                  templateContent = NONE
                }
        in
          SOME {docContext = #docContext c, focus = Html.Element el', crumbs = #crumbs c}
        end

  fun prependChild (n : Html.node) (c : cursor) : cursor option =
    case currentElement c of
      NONE => NONE
    | SOME el =>
        let
          val el' =
            case #templateContent el of
              SOME tc =>
                {
                  ns = #ns el,
                  tag = #tag el,
                  attributes = #attributes el,
                  children = #children el,
                  templateContent = SOME (n :: tc)
                }
            | NONE =>
                {
                  ns = #ns el,
                  tag = #tag el,
                  attributes = #attributes el,
                  children = n :: #children el,
                  templateContent = NONE
                }
        in
          SOME {docContext = #docContext c, focus = Html.Element el', crumbs = #crumbs c}
        end

  fun remove (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | ElementChildren {ns, tag, attributes, leftRev, right, templateContent} :: rest =>
        (case right of
           r1 :: rs =>
             SOME {
               docContext = #docContext c,
               focus = r1,
               crumbs = ElementChildren {
                 ns = ns,
                 tag = tag,
                 attributes = attributes,
                 leftRev = leftRev,
                 right = rs,
                 templateContent = templateContent
               } :: rest
             }
         | [] =>
             (case leftRev of
                l1 :: ls =>
                  SOME {
                    docContext = #docContext c,
                    focus = l1,
                    crumbs = ElementChildren {
                      ns = ns,
                      tag = tag,
                      attributes = attributes,
                      leftRev = ls,
                      right = [],
                      templateContent = templateContent
                    } :: rest
                  }
              | [] =>
                  let
                    val el : Html.element = {
                      ns = ns,
                      tag = tag,
                      attributes = attributes,
                      children = [],
                      templateContent = templateContent
                    }
                  in
                    SOME {docContext = #docContext c, focus = Html.Element el, crumbs = rest}
                  end))
    | TemplateFragment {ns, tag, attributes, children, leftRev, right} :: rest =>
        (case right of
           r1 :: rs =>
             SOME {
               docContext = #docContext c,
               focus = r1,
               crumbs = TemplateFragment {
                 ns = ns,
                 tag = tag,
                 attributes = attributes,
                 children = children,
                 leftRev = leftRev,
                 right = rs
               } :: rest
             }
         | [] =>
             (case leftRev of
                l1 :: ls =>
                  SOME {
                    docContext = #docContext c,
                    focus = l1,
                    crumbs = TemplateFragment {
                      ns = ns,
                      tag = tag,
                      attributes = attributes,
                      children = children,
                      leftRev = ls,
                      right = []
                    } :: rest
                  }
              | [] =>
                  let
                    val el : Html.element = {
                      ns = ns,
                      tag = tag,
                      attributes = attributes,
                      children = children,
                      templateContent = SOME []
                    }
                  in
                    SOME {docContext = #docContext c, focus = Html.Element el, crumbs = rest}
                  end))

  fun setAttr (a : Html.attribute) (c : cursor) : cursor option =
    case currentElement c of
      NONE => NONE
    | SOME el =>
        let
          val lname = if #ns el = Html.HtmlNs then HtmlTables.lowerStr (#localName a) else #localName a
          fun matches (existing : Html.attribute) =
            #ns existing = #ns a andalso
            (if #ns el = Html.HtmlNs then HtmlTables.lowerStr (#localName existing) else #localName existing) = lname
          fun update [] = [a]
            | update (x :: xs) = if matches x then a :: xs else x :: update xs
          val newAttrs =
            if List.exists matches (#attributes el) then
              update (#attributes el)
            else
              #attributes el @ [a]
          val el' : Html.element = {
            ns = #ns el,
            tag = #tag el,
            attributes = newAttrs,
            children = #children el,
            templateContent = #templateContent el
          }
        in
          SOME {docContext = #docContext c, focus = Html.Element el', crumbs = #crumbs c}
        end

  fun removeAttr (name : string) (c : cursor) : cursor option =
    case currentElement c of
      NONE => NONE
    | SOME el =>
        let
          val lname = if #ns el = Html.HtmlNs then HtmlTables.lowerStr name else name
          fun matches (existing : Html.attribute) =
            (if #ns el = Html.HtmlNs then HtmlTables.lowerStr (#localName existing) else #localName existing) = lname
          val newAttrs = List.filter (fn a => not (matches a)) (#attributes el)
          val el' : Html.element = {
            ns = #ns el,
            tag = #tag el,
            attributes = newAttrs,
            children = #children el,
            templateContent = #templateContent el
          }
        in
          SOME {docContext = #docContext c, focus = Html.Element el', crumbs = #crumbs c}
        end

  fun toElement (c : cursor) : Html.element =
    case current (root c) of
      Html.Element el => el
    | _ =>
        raise HtmlPos.HtmlError {
          category = HtmlPos.Serialization,
          code = "invalid-cursor-root",
          message = "HtmlCursor: root is not an element",
          span = HtmlPos.emptySpan,
          context = NONE
        }

  fun toDocument (c : cursor) : Html.document option =
    case #docContext c of
      NONE => NONE
    | SOME ctx =>
        let
          val rootEl = toElement c
          val nodes = List.revAppend (#beforeNodesRev ctx, Html.DocElement rootEl :: #afterNodes ctx)
        in
          SOME {
            quirks = #quirks ctx,
            encoding = #encoding ctx,
            baseUri = #baseUri ctx,
            nodes = nodes
          }
        end
end
