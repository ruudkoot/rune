(* Genuine pure functional O(1) Huet CST zipper over IniDoc.doc (docs/plans/lib/ini.md, M8). *)

(* Implements: INI_CURSOR *)
structure IniCursor :> INI_CURSOR =
struct
  datatype focus =
      FocusDoc
    | FocusSection of Ini.section_key
    | FocusEntry of {
        section : Ini.section_key,
        key : string,
        occurrence : int,
        value : string option
      }

  (* Pure Huet zipper directly over IniCst.block and IniCst.item lists. *)
  datatype loc =
      AtDoc of IniCst.block list
    | AtSection of {
        leftBlocksRev : IniCst.block list,
        curBlock : IniCst.block,
        rightBlocks : IniCst.block list
      }
    | AtEntry of {
        leftBlocksRev : IniCst.block list,
        header : Ini.section_key,
        headerNode : IniCst.header_node option,
        rightBlocks : IniCst.block list,
        leftItemsRev : IniCst.item list,
        curEntry : IniCst.entry_node,
        rightItems : IniCst.item list
      }

  type cursor = {
    baseDoc : IniCst.doc,
    rewrittenDelta : int,
    insertedDelta : int,
    deletedDelta : int,
    loc : loc
  }

  fun err (code, msg) =
    raise IniPos.IniError {
      category = IniPos.Patch,
      code = code,
      message = msg,
      span = IniPos.emptySpan,
      context = NONE
    }

  fun sameSec (cfg : IniConfig.config, a : Ini.section_key, b : Ini.section_key) : bool =
    let
      fun norm s =
        case s of
          Ini.Root => Ini.Root
        | Ini.Section {name, subsection} =>
            Ini.Section {
              name = IniInput.normalizeCase (IniConfig.sectionCaseOf cfg, name),
              subsection = Option.map (fn sub => IniInput.normalizeCase (IniConfig.subsectionCaseOf cfg, sub)) subsection
            }
    in
      norm a = norm b
    end

  fun sameKey (cfg : IniConfig.config, a : string, b : string) : bool =
    IniInput.normalizeCase (IniConfig.keyCaseOf cfg, a) =
    IniInput.normalizeCase (IniConfig.keyCaseOf cfg, b)

  fun hasEntries (items : IniCst.item list) : bool =
    List.exists (fn IniCst.ItemEntry _ => true | _ => false) items

  fun isLogicalSection (b : IniCst.block) : bool =
    #header b <> Ini.Root orelse hasEntries (#items b)

  fun occurrenceInLeft (cfg : IniConfig.config, k : string, leftItemsRev : IniCst.item list) : int =
    List.foldl (fn (IniCst.ItemEntry en, acc) => if sameKey (cfg, #key en, k) then acc + 1 else acc
                 | (_, acc) => acc) 0 leftItemsRev

  fun occurrenceInPriorBlocks (cfg : IniConfig.config, header : Ini.section_key, k : string,
                               leftBlocksRev : IniCst.block list) : int =
    List.foldl (fn (b, acc) =>
      if sameSec (cfg, #header b, header) then
        List.foldl (fn (IniCst.ItemEntry en, a) => if sameKey (cfg, #key en, k) then a + 1 else a
                     | (_, a) => a) acc (#items b)
      else acc) 0 leftBlocksRev

  fun fromDoc (d : IniDoc.doc) : cursor =
    {
      baseDoc = d,
      rewrittenDelta = 0,
      insertedDelta = 0,
      deletedDelta = 0,
      loc = AtDoc (#blocks d)
    }

  fun currentFocus (c : cursor) : focus =
    case #loc c of
      AtDoc _ => FocusDoc
    | AtSection {curBlock, ...} => FocusSection (#header curBlock)
    | AtEntry {leftBlocksRev, header, leftItemsRev, curEntry, ...} =>
        let val cfg = #cfg (#baseDoc c)
        in
          FocusEntry {
            section = header,
            key = #key curEntry,
            occurrence = occurrenceInPriorBlocks (cfg, header, #key curEntry, leftBlocksRev)
                         + occurrenceInLeft (cfg, #key curEntry, leftItemsRev),
            value = #value curEntry
          }
        end

  fun currentSection (c : cursor) =
    case #loc c of
      AtDoc _ => NONE
    | AtSection {curBlock, ...} => SOME (#header curBlock)
    | AtEntry {header, ...} => SOME header

  fun currentKey (c : cursor) =
    case #loc c of
      AtEntry {curEntry, ...} => SOME (#key curEntry)
    | _ => NONE

  fun currentValue (c : cursor) =
    case #loc c of
      AtEntry {curEntry, ...} => #value curEntry
    | _ => NONE

  fun path (c : cursor) : IniPath.path =
    case #loc c of
      AtDoc _ => IniPath.root
    | AtSection {curBlock, ...} => IniPath.section (#header curBlock)
    | AtEntry {leftBlocksRev, header, leftItemsRev, curEntry, ...} =>
        let
          val cfg = #cfg (#baseDoc c)
          val occ =
            occurrenceInPriorBlocks (cfg, header, #key curEntry, leftBlocksRev)
            + occurrenceInLeft (cfg, #key curEntry, leftItemsRev)
        in
          IniPath.index (header, #key curEntry, occ)
        end

  fun parent (c : cursor) : cursor option =
    case #loc c of
      AtDoc _ => NONE
    | AtSection {leftBlocksRev, curBlock, rightBlocks} =>
        SOME {
          baseDoc = #baseDoc c,
          rewrittenDelta = #rewrittenDelta c,
          insertedDelta = #insertedDelta c,
          deletedDelta = #deletedDelta c,
          loc = AtDoc (List.revAppend (leftBlocksRev, curBlock :: rightBlocks))
        }
    | AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
        let
          val curBlk : IniCst.block = {
            header = header,
            headerNode = headerNode,
            items = List.revAppend (leftItemsRev, IniCst.ItemEntry curEntry :: rightItems)
          }
        in
          SOME {
            baseDoc = #baseDoc c,
            rewrittenDelta = #rewrittenDelta c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            loc = AtSection {leftBlocksRev = leftBlocksRev, curBlock = curBlk, rightBlocks = rightBlocks}
          }
        end

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun downSection (c : cursor, target : Ini.section_key) : cursor option =
    case #loc c of
      AtDoc blocks =>
        let
          val cfg = #cfg (#baseDoc c)
          fun scan ([], _) = NONE
            | scan (b :: rest, leftRev) =
                if isLogicalSection b andalso sameSec (cfg, #header b, target) then
                  SOME {
                    baseDoc = #baseDoc c,
                    rewrittenDelta = #rewrittenDelta c,
                    insertedDelta = #insertedDelta c,
                    deletedDelta = #deletedDelta c,
                    loc = AtSection {leftBlocksRev = leftRev, curBlock = b, rightBlocks = rest}
                  }
                else scan (rest, b :: leftRev)
        in
          scan (blocks, [])
        end
    | _ => NONE

  fun downKeyAt (c : cursor, targetKey : string, targetOcc : int) : cursor option =
    case #loc c of
      AtSection {leftBlocksRev, curBlock, rightBlocks} =>
        let
          val cfg = #cfg (#baseDoc c)
          val effTarget =
            if targetOcc >= 0 then targetOcc
            else
              let
                val total =
                  List.foldl (fn (IniCst.ItemEntry en, a) => if sameKey (cfg, #key en, targetKey) then a + 1 else a
                               | (_, a) => a) 0 (#items curBlock)
              in
                total + targetOcc
              end
          fun scan ([], _, _) = NONE
            | scan (it :: rest, leftRev, occ) =
                case it of
                  IniCst.ItemEntry en =>
                    if sameKey (cfg, #key en, targetKey) then
                      if occ = effTarget then
                        SOME {
                          baseDoc = #baseDoc c,
                          rewrittenDelta = #rewrittenDelta c,
                          insertedDelta = #insertedDelta c,
                          deletedDelta = #deletedDelta c,
                          loc = AtEntry {
                            leftBlocksRev = leftBlocksRev,
                            header = #header curBlock,
                            headerNode = #headerNode curBlock,
                            rightBlocks = rightBlocks,
                            leftItemsRev = leftRev,
                            curEntry = en,
                            rightItems = rest
                          }
                        }
                      else scan (rest, it :: leftRev, occ + 1)
                    else scan (rest, it :: leftRev, occ)
                | _ => scan (rest, it :: leftRev, occ)
        in
          if effTarget < 0 then NONE
          else scan (#items curBlock, [], 0)
        end
    | _ => NONE

  fun downKey (c : cursor, targetKey : string) : cursor option =
    downKeyAt (c, targetKey, 0)

  fun findFirstLogicalBlock ([], _) = NONE
    | findFirstLogicalBlock (b :: rest, skippedRev) =
        if isLogicalSection b then SOME (skippedRev, b, rest)
        else findFirstLogicalBlock (rest, b :: skippedRev)

  fun findFirstEntryItem ([], _) = NONE
    | findFirstEntryItem ((it as IniCst.ItemEntry en) :: rest, skippedRev) =
        SOME (skippedRev, en, rest)
    | findFirstEntryItem (it :: rest, skippedRev) =
        findFirstEntryItem (rest, it :: skippedRev)

  fun firstChild (c : cursor) : cursor option =
    case #loc c of
      AtDoc blocks =>
        (case findFirstLogicalBlock (blocks, []) of
           NONE => NONE
         | SOME (leftRev, b, right) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtSection {leftBlocksRev = leftRev, curBlock = b, rightBlocks = right}
             })
    | AtSection {leftBlocksRev, curBlock, rightBlocks} =>
        (case findFirstEntryItem (#items curBlock, []) of
           NONE => NONE
         | SOME (leftItemsRev, en, rightItems) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtEntry {
                 leftBlocksRev = leftBlocksRev,
                 header = #header curBlock,
                 headerNode = #headerNode curBlock,
                 rightBlocks = rightBlocks,
                 leftItemsRev = leftItemsRev,
                 curEntry = en,
                 rightItems = rightItems
               }
             })
    | AtEntry _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #loc c of
      AtDoc blocks =>
        (case findFirstLogicalBlock (List.rev blocks, []) of
           NONE => NONE
         | SOME (rightRev, b, leftRev) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtSection {leftBlocksRev = leftRev, curBlock = b, rightBlocks = List.rev rightRev}
             })
    | AtSection {leftBlocksRev, curBlock, rightBlocks} =>
        (case findFirstEntryItem (List.rev (#items curBlock), []) of
           NONE => NONE
         | SOME (rightItemsRev, en, leftItemsRev) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtEntry {
                 leftBlocksRev = leftBlocksRev,
                 header = #header curBlock,
                 headerNode = #headerNode curBlock,
                 rightBlocks = rightBlocks,
                 leftItemsRev = leftItemsRev,
                 curEntry = en,
                 rightItems = List.rev rightItemsRev
               }
             })
    | AtEntry _ => NONE

  fun nextSibling (c : cursor) : cursor option =
    case #loc c of
      AtDoc _ => NONE
    | AtSection {leftBlocksRev, curBlock, rightBlocks} =>
        (case findFirstLogicalBlock (rightBlocks, curBlock :: leftBlocksRev) of
           NONE => NONE
         | SOME (newLeftRev, nx, newRight) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtSection {leftBlocksRev = newLeftRev, curBlock = nx, rightBlocks = newRight}
             })
    | AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
        (case findFirstEntryItem (rightItems, IniCst.ItemEntry curEntry :: leftItemsRev) of
           NONE => NONE
         | SOME (newLeftRev, nxEn, newRight) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtEntry {
                 leftBlocksRev = leftBlocksRev,
                 header = header,
                 headerNode = headerNode,
                 rightBlocks = rightBlocks,
                 leftItemsRev = newLeftRev,
                 curEntry = nxEn,
                 rightItems = newRight
               }
             })

  fun prevSibling (c : cursor) : cursor option =
    case #loc c of
      AtDoc _ => NONE
    | AtSection {leftBlocksRev, curBlock, rightBlocks} =>
        (case findFirstLogicalBlock (leftBlocksRev, curBlock :: rightBlocks) of
           NONE => NONE
         | SOME (newRightRev, pr, newLeftRev) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtSection {leftBlocksRev = newLeftRev, curBlock = pr, rightBlocks = newRightRev}
             })
    | AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
        (case findFirstEntryItem (leftItemsRev, IniCst.ItemEntry curEntry :: rightItems) of
           NONE => NONE
         | SOME (newRightRev, prEn, newLeftRev) =>
             SOME {
               baseDoc = #baseDoc c,
               rewrittenDelta = #rewrittenDelta c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               loc = AtEntry {
                 leftBlocksRev = leftBlocksRev,
                 header = header,
                 headerNode = headerNode,
                 rightBlocks = rightBlocks,
                 leftItemsRev = newLeftRev,
                 curEntry = prEn,
                 rightItems = newRightRev
               }
             })

  fun children (c : cursor) : cursor list =
    let
      fun collect (NONE, acc) = List.rev acc
        | collect (SOME cur, acc) = collect (nextSibling cur, cur :: acc)
    in
      collect (firstChild c, [])
    end

  (* ---- O(1) Local Lossless CST Edits ---- *)

  fun styleFromEntry (cfg : IniConfig.config, en : IniCst.entry_node) =
    let
      val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val defDelim = case IniConfig.delimitersOf cfg of d :: _ => d | [] => #delimiter emit
      val defSpace = if #spaceAroundDelimiter emit then " " else ""
    in
      case #delimiter en of
        SOME d => {
          indent = #indent en,
          afterKeyWs = if String.size (#afterKeyWs en) > 0 then " " else "",
          delimiter = d,
          afterDelimWs = if String.size (#afterDelimWs en) > 0 then " " else ""
        }
      | NONE => {
          indent = #indent en,
          afterKeyWs = defSpace,
          delimiter = defDelim,
          afterDelimWs = defSpace
        }
    end

  fun replaceValue (v : string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
        let
          val cfg = #cfg (#baseDoc c)
          val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
          val (delim1, afterKey1, afterDelim1) =
            case #delimiter curEntry of
              SOME d => (SOME d, #afterKeyWs curEntry, #afterDelimWs curEntry)
            | NONE =>
                let
                  val d = case IniConfig.delimitersOf cfg of x :: _ => x | [] => #delimiter emit
                  val sp = if #spaceAroundDelimiter emit then " " else ""
                in
                  (SOME d, sp, sp)
                end
          val en1 : IniCst.entry_node = {
            raw = IniCst.Dirty "",
            indent = #indent curEntry, key = #key curEntry, arrayKey = #arrayKey curEntry,
            afterKeyWs = afterKey1, delimiter = delim1, afterDelimWs = afterDelim1,
            value = SOME v, rawValue = SOME v, quoteChar = #quoteChar curEntry,
            beforeCommentWs = #beforeCommentWs curEntry,
            inlineComment = #inlineComment curEntry, eol = #eol curEntry
          }
          val txt = IniCst.renderEntryDirty (cfg, en1, NONE)
          val en2 : IniCst.entry_node = {
            raw = IniCst.Dirty txt,
            indent = #indent en1, key = #key en1, arrayKey = #arrayKey en1,
            afterKeyWs = #afterKeyWs en1, delimiter = #delimiter en1, afterDelimWs = #afterDelimWs en1,
            value = #value en1, rawValue = #rawValue en1, quoteChar = #quoteChar en1,
            beforeCommentWs = #beforeCommentWs en1, inlineComment = #inlineComment en1, eol = #eol en1
          }
        in
          {
            baseDoc = #baseDoc c,
            rewrittenDelta = #rewrittenDelta c + 1,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            loc = AtEntry {
              leftBlocksRev = leftBlocksRev, header = header, headerNode = headerNode,
              rightBlocks = rightBlocks, leftItemsRev = leftItemsRev,
              curEntry = en2, rightItems = rightItems
            }
          }
        end
    | _ => err ("CU01", "replaceValue requires cursor focused on an entry")

  fun modifyValue (f : string -> string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {curEntry, ...} =>
        (case #value curEntry of
           SOME v => replaceValue (f v) c
         | NONE => err ("CU02", "cannot modifyValue on a valueless entry"))
    | _ => err ("CU01", "modifyValue requires cursor focused on an entry")

  fun delete (c : cursor) : cursor option =
    case #loc c of
      AtDoc _ => NONE
    | AtSection {leftBlocksRev, curBlock = _, rightBlocks} =>
        SOME {
          baseDoc = #baseDoc c,
          rewrittenDelta = #rewrittenDelta c,
          insertedDelta = #insertedDelta c,
          deletedDelta = #deletedDelta c + 1,
          loc = AtDoc (List.revAppend (leftBlocksRev, rightBlocks))
        }
    | AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry = _, rightItems} =>
        SOME {
          baseDoc = #baseDoc c,
          rewrittenDelta = #rewrittenDelta c,
          insertedDelta = #insertedDelta c,
          deletedDelta = #deletedDelta c + 1,
          loc = AtSection {
            leftBlocksRev = leftBlocksRev,
            curBlock = {header = header, headerNode = headerNode, items = List.revAppend (leftItemsRev, rightItems)},
            rightBlocks = rightBlocks
          }
        }

  fun insertAfterEntry (k : string, v : string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
        let
          val d = #baseDoc c
          val cfg = #cfg d
          val eol = #lineEnding d
          val style = styleFromEntry (cfg, curEntry)
          val curFixed =
            case IniCst.ensureTrailingEolOnItem (#source d, eol, IniCst.ItemEntry curEntry) of
              IniCst.ItemEntry en => en
            | _ => curEntry
          val newEn = IniCst.makeFreshEntry (cfg, style, eol, k, v, NONE)
        in
          {
            baseDoc = d,
            rewrittenDelta = #rewrittenDelta c,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            loc = AtEntry {
              leftBlocksRev = leftBlocksRev, header = header, headerNode = headerNode,
              rightBlocks = rightBlocks, leftItemsRev = leftItemsRev,
              curEntry = curFixed, rightItems = IniCst.ItemEntry newEn :: rightItems
            }
          }
        end
    | _ => err ("CU03", "insertAfterEntry requires cursor focused on an entry")

  fun insertBeforeEntry (k : string, v : string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
        let
          val d = #baseDoc c
          val cfg = #cfg d
          val eol = #lineEnding d
          val style = styleFromEntry (cfg, curEntry)
          val newEn = IniCst.makeFreshEntry (cfg, style, eol, k, v, NONE)
        in
          {
            baseDoc = d,
            rewrittenDelta = #rewrittenDelta c,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            loc = AtEntry {
              leftBlocksRev = leftBlocksRev, header = header, headerNode = headerNode,
              rightBlocks = rightBlocks,
              leftItemsRev = IniCst.ItemEntry newEn :: leftItemsRev,
              curEntry = curEntry, rightItems = rightItems
            }
          }
        end
    | _ => err ("CU03", "insertBeforeEntry requires cursor focused on an entry")

  fun commentOut (c : cursor) : cursor =
    case #loc c of
      AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
        let
          val d = #baseDoc c
          val cn = IniCst.commentOutEntry (#cfg d, #source d, curEntry)
          val newItems = List.revAppend (leftItemsRev, IniCst.ItemComment cn :: rightItems)
        in
          {
            baseDoc = d,
            rewrittenDelta = #rewrittenDelta c + 1,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            loc = AtSection {
              leftBlocksRev = leftBlocksRev,
              curBlock = {header = header, headerNode = headerNode, items = newItems},
              rightBlocks = rightBlocks
            }
          }
        end
    | _ => err ("CU04", "commentOut requires cursor focused on an entry")

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    let
      val d = #baseDoc c
      val cfg = #cfg d
      val eol = #lineEnding d
    in
      case #loc c of
        AtDoc blocks =>
          let
            val newCs = case opt of NONE => [] | SOME txt => IniCst.makeCommentItems (cfg, "", eol, txt)
            val blocks1 =
              case blocks of
                [] => [{header = Ini.Root, headerNode = NONE, items = newCs}]
              | b :: rest =>
                  if #header b = Ini.Root then
                    let
                      fun dropLead (IniCst.ItemComment _ :: xs) = dropLead xs
                        | dropLead xs = xs
                    in
                      {header = Ini.Root, headerNode = NONE, items = newCs @ dropLead (#items b)} :: rest
                    end
                  else
                    {header = Ini.Root, headerNode = NONE, items = newCs} :: b :: rest
          in
            {
              baseDoc = d,
              rewrittenDelta = #rewrittenDelta c + 1,
              insertedDelta = #insertedDelta c,
              deletedDelta = #deletedDelta c,
              loc = AtDoc blocks1
            }
          end
      | AtSection {leftBlocksRev, curBlock, rightBlocks} =>
          let
            val newCs = case opt of NONE => [] | SOME txt => IniCst.makeCommentItems (cfg, "", eol, txt)
            val left1 =
              case leftBlocksRev of
                [] => [{header = Ini.Root, headerNode = NONE, items = newCs}]
              | prevBlk :: restLeft =>
                  let
                    val (remRev, _) = IniCst.dropTrailingComments (List.rev (#items prevBlk))
                    val (hdrFixed, items1) =
                      case remRev of
                        last :: restR =>
                          (#headerNode prevBlk,
                           List.rev (IniCst.ensureTrailingEolOnItem (#source d, eol, last) :: restR) @ newCs)
                      | [] =>
                          let
                            val hnOpt =
                              case #headerNode prevBlk of
                                NONE => NONE
                              | SOME hn =>
                                  if #eol hn <> "" then SOME hn
                                  else
                                    let val s = IniCst.renderSpan (#source d, #raw hn)
                                    in SOME {
                                      raw = IniCst.Dirty (s ^ eol),
                                      indent = #indent hn, header = #header hn,
                                      beforeCommentWs = #beforeCommentWs hn,
                                      inlineComment = #inlineComment hn, eol = eol
                                    } end
                          in
                            (hnOpt, newCs)
                          end
                    val prev1 : IniCst.block = {
                      header = #header prevBlk,
                      headerNode = hdrFixed,
                      items = items1
                    }
                  in
                    prev1 :: restLeft
                  end
          in
            {
              baseDoc = d,
              rewrittenDelta = #rewrittenDelta c + 1,
              insertedDelta = #insertedDelta c,
              deletedDelta = #deletedDelta c,
              loc = AtSection {leftBlocksRev = left1, curBlock = curBlock, rightBlocks = rightBlocks}
            }
          end
      | AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
          let
            val (baseRev, _) = IniCst.dropTrailingComments leftItemsRev
            val newCs = case opt of NONE => [] | SOME txt => IniCst.makeCommentItems (cfg, #indent curEntry, eol, txt)
            val newLeftRev = List.revAppend (newCs, baseRev)
          in
            {
              baseDoc = d,
              rewrittenDelta = #rewrittenDelta c + 1,
              insertedDelta = #insertedDelta c,
              deletedDelta = #deletedDelta c,
              loc = AtEntry {
                leftBlocksRev = leftBlocksRev, header = header, headerNode = headerNode,
                rightBlocks = rightBlocks, leftItemsRev = newLeftRev,
                curEntry = curEntry, rightItems = rightItems
              }
            }
          end
    end

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    let
      val d = #baseDoc c
      val cfg = #cfg d
      val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val pfx =
        case IniConfig.inlineCommentPrefixesOf cfg of
          x :: _ => x
        | [] =>
            (case IniConfig.commentPrefixesOf cfg of
               x :: _ => x
             | [] => #commentPrefix emit)
      val icVal = Option.map (fn txt => (pfx, if String.size txt = 0 then "" else " " ^ txt)) opt
    in
      case #loc c of
        AtDoc _ => err ("PT12", "document root cannot have an inline comment")
      | AtSection {leftBlocksRev, curBlock, rightBlocks} =>
          (case #headerNode curBlock of
             NONE => err ("PT12", "Root cannot have an inline comment")
           | SOME hn =>
               let
                 val hn1 : IniCst.header_node = {
                   raw = IniCst.Dirty "",
                   indent = #indent hn, header = #header hn,
                   beforeCommentWs = if String.size (#beforeCommentWs hn) > 0 then #beforeCommentWs hn else "  ",
                   inlineComment = icVal, eol = #eol hn
                 }
                 val txt = IniCst.renderHeaderDirty (cfg, hn1)
                 val hn2 : IniCst.header_node = {
                   raw = IniCst.Dirty txt, indent = #indent hn1, header = #header hn1,
                   beforeCommentWs = #beforeCommentWs hn1, inlineComment = icVal, eol = #eol hn1
                 }
                 val blk1 : IniCst.block = {
                   header = #header curBlock, headerNode = SOME hn2, items = #items curBlock
                 }
               in
                 {
                   baseDoc = d,
                   rewrittenDelta = #rewrittenDelta c + 1,
                   insertedDelta = #insertedDelta c,
                   deletedDelta = #deletedDelta c,
                   loc = AtSection {leftBlocksRev = leftBlocksRev, curBlock = blk1, rightBlocks = rightBlocks}
                 }
               end)
      | AtEntry {leftBlocksRev, header, headerNode, rightBlocks, leftItemsRev, curEntry, rightItems} =>
          let
            val en1 : IniCst.entry_node = {
              raw = IniCst.Dirty "",
              indent = #indent curEntry, key = #key curEntry, arrayKey = #arrayKey curEntry,
              afterKeyWs = #afterKeyWs curEntry, delimiter = #delimiter curEntry,
              afterDelimWs = #afterDelimWs curEntry,
              value = #value curEntry, rawValue = #rawValue curEntry, quoteChar = #quoteChar curEntry,
              beforeCommentWs = if String.size (#beforeCommentWs curEntry) > 0 then #beforeCommentWs curEntry else "  ",
              inlineComment = icVal, eol = #eol curEntry
            }
            val txt = IniCst.renderEntryDirty (cfg, en1, #rawValue curEntry)
            val en2 : IniCst.entry_node = {
              raw = IniCst.Dirty txt,
              indent = #indent en1, key = #key en1, arrayKey = #arrayKey en1,
              afterKeyWs = #afterKeyWs en1, delimiter = #delimiter en1, afterDelimWs = #afterDelimWs en1,
              value = #value en1, rawValue = #rawValue en1, quoteChar = #quoteChar en1,
              beforeCommentWs = #beforeCommentWs en1, inlineComment = icVal, eol = #eol en1
            }
          in
            {
              baseDoc = d,
              rewrittenDelta = #rewrittenDelta c + 1,
              insertedDelta = #insertedDelta c,
              deletedDelta = #deletedDelta c,
              loc = AtEntry {
                leftBlocksRev = leftBlocksRev, header = header, headerNode = headerNode,
                rightBlocks = rightBlocks, leftItemsRev = leftItemsRev,
                curEntry = en2, rightItems = rightItems
              }
            }
          end
    end

  fun toDoc (c : cursor) : IniDoc.doc =
    let
      val r = root c
      val d = #baseDoc r
      val blocks =
        case #loc r of
          AtDoc bs => bs
        | _ => #blocks d
    in
      if #rewrittenDelta r = 0 andalso #insertedDelta r = 0 andalso #deletedDelta r = 0 then
        d
      else
        {
          source = #source d,
          cfg = #cfg d,
          encoding = #encoding d,
          hasBom = #hasBom d,
          lineEnding = #lineEnding d,
          blocks = blocks,
          rewrittenNodes = #rewrittenNodes d + #rewrittenDelta r,
          insertedNodes = #insertedNodes d + #insertedDelta r,
          deletedNodes = #deletedNodes d + #deletedDelta r
        }
    end
end
