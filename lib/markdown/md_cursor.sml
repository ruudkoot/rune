(* Pure O(1) Huet zipper cursor over lossless MdDoc.doc CSTs.

   Every sibling move (`firstChild`, `nextSibling`, `prevSibling`) and leaf edit
   (`replaceBlock`, `insertAfter`, `insertBefore`, `delete`) operates directly on
   the zipper's `(leftRev, cur, right)` slices in O(1) time without calling
   `MdDoc.blockAt` / `List.nth`. Section boundaries are structurally encoded by
   enclosing `section_frame`s and reassembled on `parent` / `root` / `toDoc`, so
   ancestor section bounds never become stale across edits. *)

(* Implements: MD_CURSOR *)
structure MdCursor :> MD_CURSOR =
struct
  type section_frame = {
    name : string,
    headingIdx : int,
    headingCb : MdCst.cst_block,
    leftRev : MdCst.cst_block list,
    right : MdCst.cst_block list
  }

  datatype focus =
      OnContainer of MdCst.cst_block list
    | OnBlock of {
        leftRev : MdCst.cst_block list,
        cur : MdCst.cst_block,
        right : MdCst.cst_block list,
        idx : int
      }

  type cursor = {
    baseDoc : MdCst.doc,
    frames : section_frame list,
    focus : focus,
    insDelta : int,
    delDelta : int
  }

  fun patchErr (cat, code, msg) =
    raise MdPos.MdError {category = cat, code = code, message = msg, span = MdPos.emptySpan, context = NONE}

  fun headingMatches (target : string, blk : MdAst.block) : bool =
    case blk of
      MdAst.Heading {id, children, ...} =>
        let
          val title = MdAst.plainText children
          val slug = case id of SOME explicit => explicit | NONE => MdAst.slugify title
          val tSlug = MdAst.slugify target
        in title = target orelse slug = target orelse slug = tSlug end
    | _ => false

  fun scopeStartIdx ([] : section_frame list) : int = 0
    | scopeStartIdx (f :: _) = #headingIdx f + 1

  fun headingLevel (cb : MdCst.cst_block) : int =
    case #astBlock cb of
      MdAst.Heading {level, ...} => level
    | _ => 7

  fun splitSectionBody (lvl : int, [] : MdCst.cst_block list, acc : MdCst.cst_block list) =
        (List.rev acc, [])
    | splitSectionBody (lvl, cb :: rest, acc) =
        case #astBlock cb of
          MdAst.Heading {level, ...} =>
            if level <= lvl then (List.rev acc, cb :: rest)
            else splitSectionBody (lvl, rest, cb :: acc)
        | _ => splitSectionBody (lvl, rest, cb :: acc)

  fun fromDoc (d : MdDoc.doc) : cursor =
    {baseDoc = d, frames = [], focus = OnContainer (#blocks d), insDelta = 0, delDelta = 0}

  fun currentBlock (c : cursor) : MdAst.block option =
    case #focus c of
      OnBlock {cur, ...} => SOME (#astBlock cur)
    | OnContainer _ =>
        (case #frames c of
           [] => NONE
         | f :: _ => SOME (#astBlock (#headingCb f)))

  fun currentIndex (c : cursor) : int option =
    case #focus c of
      OnBlock {idx, ...} => SOME idx
    | OnContainer _ =>
        (case #frames c of
           [] => NONE
         | f :: _ => SOME (#headingIdx f))

  fun path (c : cursor) : MdPath.path =
    let
      val baseSegs = List.map (fn f => MdPath.Section (#name f)) (List.rev (#frames c))
    in
      case #focus c of
        OnContainer _ => MdPath.fromSegments baseSegs
      | OnBlock {leftRev, ...} => MdPath.fromSegments (baseSegs @ [MdPath.Block (List.length leftRev)])
    end

  fun parent (c : cursor) : cursor option =
    case #focus c of
      OnBlock {leftRev, cur, right, ...} =>
        SOME {
          baseDoc = #baseDoc c,
          frames = #frames c,
          focus = OnContainer (List.revAppend (leftRev, cur :: right)),
          insDelta = #insDelta c,
          delDelta = #delDelta c
        }
    | OnContainer body =>
        (case #frames c of
           [] => NONE
         | f :: outer =>
             SOME {
               baseDoc = #baseDoc c,
               frames = outer,
               focus = OnContainer (List.revAppend (#leftRev f, #headingCb f :: (body @ #right f))),
               insDelta = #insDelta c,
               delDelta = #delDelta c
             })

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun downSection (c : cursor, name : string) : cursor option =
    case #focus c of
      OnBlock _ => NONE
    | OnContainer body =>
        let
          fun findSec ([], _) = NONE
            | findSec (cb :: rest, leftRev) =
                if headingMatches (name, #astBlock cb) then
                  let
                    val lvl = headingLevel cb
                    val (secBody, outerRight) = splitSectionBody (lvl, rest, [])
                    val hIdx = scopeStartIdx (#frames c) + List.length leftRev
                    val frame : section_frame = {
                      name = name,
                      headingIdx = hIdx,
                      headingCb = cb,
                      leftRev = leftRev,
                      right = outerRight
                    }
                  in
                    SOME {
                      baseDoc = #baseDoc c,
                      frames = frame :: #frames c,
                      focus = OnContainer secBody,
                      insDelta = #insDelta c,
                      delDelta = #delDelta c
                    }
                  end
                else findSec (rest, cb :: leftRev)
        in
          findSec (body, [])
        end

  fun downBlock (c : cursor, targetIdx : int) : cursor option =
    if targetIdx < 0 then NONE
    else
      case #focus c of
        OnBlock _ => NONE
      | OnContainer body =>
          let
            fun split (0, b :: rest, leftRev) =
                  SOME {
                    baseDoc = #baseDoc c,
                    frames = #frames c,
                    focus = OnBlock {
                      leftRev = leftRev,
                      cur = b,
                      right = rest,
                      idx = scopeStartIdx (#frames c) + targetIdx
                    },
                    insDelta = #insDelta c,
                    delDelta = #delDelta c
                  }
              | split (k, b :: rest, leftRev) = split (k - 1, rest, b :: leftRev)
              | split (_, [], _) = NONE
          in
            split (targetIdx, body, [])
          end

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      OnBlock _ => NONE
    | OnContainer [] => NONE
    | OnContainer (b :: rest) =>
        SOME {
          baseDoc = #baseDoc c,
          frames = #frames c,
          focus = OnBlock {
            leftRev = [],
            cur = b,
            right = rest,
            idx = scopeStartIdx (#frames c)
          },
          insDelta = #insDelta c,
          delDelta = #delDelta c
        }

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      OnBlock _ => NONE
    | OnContainer [] => NONE
    | OnContainer body =>
        let
          val n = List.length body
        in
          case List.rev body of
            last :: restRev =>
              SOME {
                baseDoc = #baseDoc c,
                frames = #frames c,
                focus = OnBlock {
                  leftRev = restRev,
                  cur = last,
                  right = [],
                  idx = scopeStartIdx (#frames c) + n - 1
                },
                insDelta = #insDelta c,
                delDelta = #delDelta c
              }
          | [] => NONE
        end

  fun nextSibling (c : cursor) : cursor option =
    case #focus c of
      OnBlock {leftRev, cur, right = nxt :: rest, idx} =>
        SOME {
          baseDoc = #baseDoc c,
          frames = #frames c,
          focus = OnBlock {leftRev = cur :: leftRev, cur = nxt, right = rest, idx = idx + 1},
          insDelta = #insDelta c,
          delDelta = #delDelta c
        }
    | OnBlock {right = [], ...} => NONE
    | OnContainer body =>
        (case #frames c of
           [] => NONE
         | f :: outer =>
             (case #right f of
                [] => NONE
              | nxtH :: restAfter =>
                  (case #astBlock nxtH of
                     MdAst.Heading {level, id, children, ...} =>
                       let
                         val pLvl = case outer of [] => 0 | pf :: _ => headingLevel (#headingCb pf)
                       in
                         if level > pLvl then
                           let
                             val sibName = case id of SOME explicit => explicit | NONE => MdAst.plainText children
                             val (sibBody, sibRight) = splitSectionBody (level, restAfter, [])
                             val leftRev' = List.revAppend (#headingCb f :: body, #leftRev f)
                             val hIdx' = #headingIdx f + 1 + List.length body
                             val f' : section_frame = {
                               name = sibName,
                               headingIdx = hIdx',
                               headingCb = nxtH,
                               leftRev = leftRev',
                               right = sibRight
                             }
                           in
                             SOME {
                               baseDoc = #baseDoc c,
                               frames = f' :: outer,
                               focus = OnContainer sibBody,
                               insDelta = #insDelta c,
                               delDelta = #delDelta c
                             }
                           end
                         else NONE
                       end
                   | _ => NONE)))

  fun prevSibling (c : cursor) : cursor option =
    case #focus c of
      OnBlock {leftRev = prv :: rest, cur, right, idx} =>
        SOME {
          baseDoc = #baseDoc c,
          frames = #frames c,
          focus = OnBlock {leftRev = rest, cur = prv, right = cur :: right, idx = idx - 1},
          insDelta = #insDelta c,
          delDelta = #delDelta c
        }
    | OnBlock {leftRev = [], ...} => NONE
    | OnContainer body =>
        (case #frames c of
           [] => NONE
         | f :: outer =>
             let
               fun scanBack ([], _, bestOpt) = bestOpt
                 | scanBack (cb :: restRev, accBody, bestOpt) =
                     let
                       val best' =
                         case #astBlock cb of
                           MdAst.Heading {level, ...} =>
                             (case bestOpt of
                                NONE => SOME (cb, accBody, restRev, level)
                              | SOME (_, _, _, bestLvl) =>
                                  if level < bestLvl then SOME (cb, accBody, restRev, level)
                                  else bestOpt)
                         | _ => bestOpt
                     in
                       scanBack (restRev, cb :: accBody, best')
                     end
             in
               case scanBack (#leftRev f, [], NONE) of
                 NONE => NONE
               | SOME (prvH, prvBody, prvLeftRev, _) =>
                   let
                     val sibName =
                       case #astBlock prvH of
                         MdAst.Heading {id = SOME explicit, ...} => explicit
                       | MdAst.Heading {children, ...} => MdAst.plainText children
                       | _ => ""
                     val right' = #headingCb f :: (body @ #right f)
                     val hIdx' = #headingIdx f - 1 - List.length prvBody
                     val f' : section_frame = {
                       name = sibName,
                       headingIdx = hIdx',
                       headingCb = prvH,
                       leftRev = prvLeftRev,
                       right = right'
                     }
                   in
                     SOME {
                       baseDoc = #baseDoc c,
                       frames = f' :: outer,
                       focus = OnContainer prvBody,
                       insDelta = #insDelta c,
                       delDelta = #delDelta c
                     }
                   end
             end)

  fun children (c : cursor) : cursor list =
    case #focus c of
      OnBlock _ => []
    | OnContainer body =>
        let
          val baseIdx = scopeStartIdx (#frames c)
          fun build ([], _, _, acc) = List.rev acc
            | build (b :: rest, leftRev, i, acc) =
                let
                  val child : cursor = {
                    baseDoc = #baseDoc c,
                    frames = #frames c,
                    focus = OnBlock {leftRev = leftRev, cur = b, right = rest, idx = i},
                    insDelta = #insDelta c,
                    delDelta = #delDelta c
                  }
                in
                  build (rest, b :: leftRev, i + 1, child :: acc)
                end
        in
          build (body, [], baseIdx, [])
        end

  fun replaceBlock (b : MdAst.block) (c : cursor) : cursor =
    case #focus c of
      OnBlock {leftRev, cur, right, idx} =>
        let
          val cur' = MdCst.makeDirtyBlock (#baseDoc c, #leadingTrivia cur, #trailingNl cur, b)
        in
          {
            baseDoc = #baseDoc c,
            frames = #frames c,
            focus = OnBlock {leftRev = leftRev, cur = cur', right = right, idx = idx},
            insDelta = #insDelta c,
            delDelta = #delDelta c
          }
        end
    | OnContainer body =>
        (case #frames c of
           [] => patchErr (MdPos.Patch, "PT03", "cursor is at document root, not focused on a block")
         | f :: outer =>
             let
               val h' = MdCst.makeDirtyBlock (#baseDoc c, #leadingTrivia (#headingCb f), #trailingNl (#headingCb f), b)
               val f' : section_frame = {
                 name = #name f, headingIdx = #headingIdx f, headingCb = h',
                 leftRev = #leftRev f, right = #right f
               }
             in
               {baseDoc = #baseDoc c, frames = f' :: outer, focus = OnContainer body,
                insDelta = #insDelta c, delDelta = #delDelta c}
             end)

  fun insertAfter (b : MdAst.block) (c : cursor) : cursor =
    let val nl = #defaultLineEnding (#baseDoc c) in
      case #focus c of
        OnBlock {leftRev, cur, right, idx} =>
          let
            val cur' = MdCst.ensureTrailingNl (nl, cur)
            val newCb = MdCst.makeDirtyBlock (#baseDoc c, nl, nl, b)
          in
            {
              baseDoc = #baseDoc c,
              frames = #frames c,
              focus = OnBlock {leftRev = leftRev, cur = cur', right = newCb :: right, idx = idx},
              insDelta = #insDelta c + 1,
              delDelta = #delDelta c
            }
          end
      | OnContainer body =>
          (case #frames c of
             [] => patchErr (MdPos.Patch, "PT03", "cursor is at document root, not focused on a block")
           | f :: outer =>
               let
                 val h' = MdCst.ensureTrailingNl (nl, #headingCb f)
                 val newCb = MdCst.makeDirtyBlock (#baseDoc c, nl, nl, b)
                 val f' : section_frame = {
                   name = #name f, headingIdx = #headingIdx f, headingCb = h',
                   leftRev = #leftRev f, right = #right f
                 }
               in
                 {baseDoc = #baseDoc c, frames = f' :: outer, focus = OnContainer (newCb :: body),
                  insDelta = #insDelta c + 1, delDelta = #delDelta c}
               end)
    end

  fun insertBefore (b : MdAst.block) (c : cursor) : cursor =
    let val nl = #defaultLineEnding (#baseDoc c) in
      case #focus c of
        OnBlock {leftRev, cur, right, idx} =>
          let
            val newCb = MdCst.makeDirtyBlock (#baseDoc c, #leadingTrivia cur, nl, b)
            val cur' : MdCst.cst_block = {
              cleanSpan = NONE, leadingTrivia = nl, bodyText = #bodyText cur,
              trailingNl = #trailingNl cur, astBlock = #astBlock cur
            }
          in
            {
              baseDoc = #baseDoc c,
              frames = #frames c,
              focus = OnBlock {leftRev = newCb :: leftRev, cur = cur', right = right, idx = idx + 1},
              insDelta = #insDelta c + 1,
              delDelta = #delDelta c
            }
          end
      | OnContainer body =>
          (case #frames c of
             [] => patchErr (MdPos.Patch, "PT03", "cursor is at document root, not focused on a block")
           | f :: outer =>
               let
                 val h = #headingCb f
                 val newCb = MdCst.makeDirtyBlock (#baseDoc c, #leadingTrivia h, nl, b)
                 val h' : MdCst.cst_block = {
                   cleanSpan = NONE, leadingTrivia = nl, bodyText = #bodyText h,
                   trailingNl = #trailingNl h, astBlock = #astBlock h
                 }
                 val f' : section_frame = {
                   name = #name f, headingIdx = #headingIdx f + 1, headingCb = h',
                   leftRev = newCb :: #leftRev f, right = #right f
                 }
               in
                 {baseDoc = #baseDoc c, frames = f' :: outer, focus = OnContainer body,
                  insDelta = #insDelta c + 1, delDelta = #delDelta c}
               end)
    end

  fun delete (c : cursor) : cursor option =
    case #focus c of
      OnBlock {leftRev, cur = _, right, ...} =>
        SOME {
          baseDoc = #baseDoc c,
          frames = #frames c,
          focus = OnContainer (List.revAppend (leftRev, right)),
          insDelta = #insDelta c,
          delDelta = #delDelta c + 1
        }
    | OnContainer body =>
        (case #frames c of
           [] => NONE
         | f :: outer =>
             SOME {
               baseDoc = #baseDoc c,
               frames = outer,
               focus = OnContainer (List.revAppend (#leftRev f, body @ #right f)),
               insDelta = #insDelta c,
               delDelta = #delDelta c + 1
             })

  fun toDoc (c : cursor) : MdDoc.doc =
    case root c of
      {baseDoc, focus = OnContainer allBlocks, insDelta, delDelta, ...} =>
        MdCst.withBlocks (baseDoc, allBlocks, insDelta, delDelta)
    | _ => #baseDoc c
end
