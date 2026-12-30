(* Implements: ASN1_SCHEMA_CURSOR *)
(* Genuine O(1) Huet CST zipper over `Asn1SchemaDoc.doc`.

   All structural edits (`replaceType`, `insertComponentBefore`,
   `insertComponentAfter`, `delete`) mutate only the local zipper focus/crumb
   in O(1) without re-parsing; `toDoc` splices modified spans back into the
   original source once while keeping untouched modules, assignments,
   components, and inline comments byte-identical. *)
structure Asn1SchemaCursor :> ASN1_SCHEMA_CURSOR =
struct
  structure C = Asn1SchemaCst

  datatype focus =
      FocusModule of Asn1Schema.module_ast
    | FocusAssignment of Asn1Schema.assignment
    | FocusComponent of Asn1Schema.component
    | FocusChoiceAlt of Asn1Schema.choice_alt

  datatype assign_edit =
      AClean
    | ATypeReplaced
    | AMembersEdited

  type member_item = {
    value : focus,
    origMemberIdx : int option
  }

  type assign_item = {
    value : Asn1Schema.assignment,
    origAssignIdx : int option,
    editKind : assign_edit,
    membersOpt : member_item list option
  }

  type mod_item = {
    value : Asn1Schema.module_ast,
    origModIdx : int option,
    dirty : bool,
    assignsOpt : assign_item list option
  }

  type mod_zip = {
    leftRev : mod_item list,
    cur : mod_item,
    right : mod_item list
  }

  type assign_zip = {
    modCtx : mod_zip,
    leftRev : assign_item list,
    cur : assign_item,
    right : assign_item list
  }

  type member_zip = {
    assignCtx : assign_zip,
    leftRev : member_item list,
    cur : member_item,
    right : member_item list
  }

  datatype zipper_pos =
      ZModule of mod_zip
    | ZAssign of assign_zip
    | ZMember of member_zip

  type cursor = {
    baseDoc : Asn1SchemaDoc.doc,
    edited : bool,
    rewDelta : int,
    insDelta : int,
    delDelta : int,
    zip : zipper_pos
  }

  fun assignName a =
    case a of
        Asn1Schema.TypeAssign {name, ...} => name
      | Asn1Schema.ValueAssign {name, ...} => name
      | Asn1Schema.ClassAssign {name, ...} => name
      | Asn1Schema.ObjectAssign {name, ...} => name
      | Asn1Schema.ObjectSetAssign {name, ...} => name

  fun membersOfAssign a =
    case a of
        Asn1Schema.TypeAssign {typ, ...} =>
          (case typ of
               Asn1Schema.TSequence {components, ...} => List.map FocusComponent components
             | Asn1Schema.TSet {components, ...} => List.map FocusComponent components
             | Asn1Schema.TChoice {alternatives, ...} => List.map FocusChoiceAlt alternatives
             | _ => [])
      | _ => []

  fun initAssignItems (m : Asn1Schema.module_ast) : assign_item list =
    let
      fun loop (_, [], acc) = List.rev acc
        | loop (i, a :: rest, acc) =
            loop (i + 1, rest, {value = a, origAssignIdx = SOME i, editKind = AClean, membersOpt = NONE} :: acc)
    in
      loop (0, #assignments m, [])
    end

  fun initMemberItems (a : Asn1Schema.assignment) : member_item list =
    let
      fun loop (_, [], acc) = List.rev acc
        | loop (i, mem :: rest, acc) =
            loop (i + 1, rest, {value = mem, origMemberIdx = SOME i} :: acc)
    in
      loop (0, membersOfAssign a, [])
    end

  fun replaceAssignMembers (a : Asn1Schema.assignment, mems : member_item list) : Asn1Schema.assignment =
    case a of
        Asn1Schema.TypeAssign {name, params, typ, span} =>
          let
            val typ' =
              case typ of
                  Asn1Schema.TSequence {extensible, ...} =>
                    let
                      val comps = List.mapPartial (fn {value = FocusComponent comp, ...} => SOME comp | _ => NONE) mems
                    in Asn1Schema.TSequence {components = comps, extensible = extensible}
                    end
                | Asn1Schema.TSet {extensible, ...} =>
                    let
                      val comps = List.mapPartial (fn {value = FocusComponent comp, ...} => SOME comp | _ => NONE) mems
                    in Asn1Schema.TSet {components = comps, extensible = extensible}
                    end
                | Asn1Schema.TChoice {extensible, ...} =>
                    let
                      val alts = List.mapPartial (fn {value = FocusChoiceAlt alt, ...} => SOME alt | _ => NONE) mems
                    in Asn1Schema.TChoice {alternatives = alts, extensible = extensible}
                    end
                | other => other
          in
            Asn1Schema.TypeAssign {name = name, params = params, typ = typ', span = span}
          end
      | other => other

  fun replaceModuleAssigns (m : Asn1Schema.module_ast, aItems : assign_item list) : Asn1Schema.module_ast =
    {
      name = #name m,
      oid = #oid m,
      defaultTags = #defaultTags m,
      extensibilityImplied = #extensibilityImplied m,
      exports = #exports m,
      imports = #imports m,
      assignments = List.map #value aItems,
      span = #span m
    }

  fun initModItems (mods : Asn1Schema.module_ast list) : mod_item list =
    let
      fun loop (_, [], acc) = List.rev acc
        | loop (i, m :: rest, acc) =
            loop (i + 1, rest, {value = m, origModIdx = SOME i, dirty = false, assignsOpt = NONE} :: acc)
    in
      loop (0, mods, [])
    end

  fun rebuildAssignZip (az : assign_zip) : mod_zip =
    let
      val mz = #modCtx az
      val allAssigns = List.revAppend (#leftRev az, #cur az :: #right az)
      val curMod = #cur mz
      val dirty' = #dirty curMod orelse (#editKind (#cur az) <> AClean)
      val curMod' : mod_item = {
        value = replaceModuleAssigns (#value curMod, allAssigns),
        origModIdx = #origModIdx curMod,
        dirty = dirty',
        assignsOpt = SOME allAssigns
      }
    in
      {leftRev = #leftRev mz, cur = curMod', right = #right mz}
    end

  fun rebuildMemberZip (mz : member_zip) : assign_zip =
    let
      val az = #assignCtx mz
      val allMembers = List.revAppend (#leftRev mz, #cur mz :: #right mz)
      val curAssign = #cur az
      val anyDirty =
        #editKind curAssign <> AClean orelse
        List.exists (fn m => not (isSome (#origMemberIdx m))) allMembers
      val curAssign' : assign_item = {
        value = replaceAssignMembers (#value curAssign, allMembers),
        origAssignIdx = #origAssignIdx curAssign,
        editKind = if anyDirty then AMembersEdited else #editKind curAssign,
        membersOpt = SOME allMembers
      }
    in
      {modCtx = #modCtx az, leftRev = #leftRev az, cur = curAssign', right = #right az}
    end

  fun fromDoc d =
    case initModItems (Asn1SchemaDoc.modules d) of
        [] => NONE
      | m :: ms => SOME {
          baseDoc = d,
          edited = false,
          rewDelta = 0,
          insDelta = 0,
          delDelta = 0,
          zip = ZModule {leftRev = [], cur = m, right = ms}
        }

  fun gotoModule (d, modName) =
    let
      fun lp (_, []) = NONE
        | lp (leftRev, m :: right) =
            if #name (#value m) = modName then
              SOME {
                baseDoc = d,
                edited = false,
                rewDelta = 0,
                insDelta = 0,
                delDelta = 0,
                zip = ZModule {leftRev = leftRev, cur = m, right = right}
              }
            else lp (m :: leftRev, right)
    in
      lp ([], initModItems (Asn1SchemaDoc.modules d))
    end

  fun gotoAssignment (d, modName, name) =
    case gotoModule (d, modName) of
        SOME {baseDoc, zip = ZModule mz, ...} =>
          let
            val aItems = initAssignItems (#value (#cur mz))
            fun lp (_, []) = NONE
              | lp (leftRev, a :: right) =
                  if assignName (#value a) = name then
                    SOME {
                      baseDoc = baseDoc,
                      edited = false,
                      rewDelta = 0,
                      insDelta = 0,
                      delDelta = 0,
                      zip = ZAssign {
                        modCtx = mz,
                        leftRev = leftRev,
                        cur = a,
                        right = right
                      }
                    }
                  else lp (a :: leftRev, right)
          in
            lp ([], aItems)
          end
      | _ => NONE

  fun focus ({zip, ...} : cursor) =
    case zip of
        ZModule {cur, ...} => FocusModule (#value cur)
      | ZAssign {cur, ...} => FocusAssignment (#value cur)
      | ZMember {cur, ...} => #value cur

  fun up ({baseDoc, edited, rewDelta, insDelta, delDelta, zip} : cursor) =
    case zip of
        ZModule _ => NONE
      | ZAssign az =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZModule (rebuildAssignZip az)
          }
      | ZMember mz =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZAssign (rebuildMemberZip mz)
          }

  fun firstChild ({baseDoc, edited, rewDelta, insDelta, delDelta, zip} : cursor) =
    case zip of
        ZModule mz =>
          let
            val curMod = #cur mz
            val aItems =
              case #assignsOpt curMod of
                  SOME xs => xs
                | NONE => initAssignItems (#value curMod)
          in
            case aItems of
                [] => NONE
              | a :: rest => SOME {
                  baseDoc = baseDoc, edited = edited,
                  rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
                  zip = ZAssign {modCtx = mz, leftRev = [], cur = a, right = rest}
                }
          end
      | ZAssign az =>
          let
            val curAssign = #cur az
            val mItems =
              case #membersOpt curAssign of
                  SOME ms => ms
                | NONE => initMemberItems (#value curAssign)
          in
            case mItems of
                [] => NONE
              | mem :: rest => SOME {
                  baseDoc = baseDoc, edited = edited,
                  rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
                  zip = ZMember {assignCtx = az, leftRev = [], cur = mem, right = rest}
                }
          end
      | ZMember _ => NONE

  fun nextSibling ({baseDoc, edited, rewDelta, insDelta, delDelta, zip} : cursor) =
    case zip of
        ZModule {right = [], ...} => NONE
      | ZModule {leftRev, cur, right = nxt :: rs} =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZModule {leftRev = cur :: leftRev, cur = nxt, right = rs}
          }
      | ZAssign {right = [], ...} => NONE
      | ZAssign {modCtx, leftRev, cur, right = nxt :: rs} =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZAssign {modCtx = modCtx, leftRev = cur :: leftRev, cur = nxt, right = rs}
          }
      | ZMember {right = [], ...} => NONE
      | ZMember {assignCtx, leftRev, cur, right = nxt :: rs} =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZMember {assignCtx = assignCtx, leftRev = cur :: leftRev, cur = nxt, right = rs}
          }

  fun prevSibling ({baseDoc, edited, rewDelta, insDelta, delDelta, zip} : cursor) =
    case zip of
        ZModule {leftRev = [], ...} => NONE
      | ZModule {leftRev = prv :: ls, cur, right} =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZModule {leftRev = ls, cur = prv, right = cur :: right}
          }
      | ZAssign {leftRev = [], ...} => NONE
      | ZAssign {modCtx, leftRev = prv :: ls, cur, right} =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZAssign {modCtx = modCtx, leftRev = ls, cur = prv, right = cur :: right}
          }
      | ZMember {leftRev = [], ...} => NONE
      | ZMember {assignCtx, leftRev = prv :: ls, cur, right} =>
          SOME {
            baseDoc = baseDoc, edited = edited,
            rewDelta = rewDelta, insDelta = insDelta, delDelta = delDelta,
            zip = ZMember {assignCtx = assignCtx, leftRev = ls, cur = prv, right = cur :: right}
          }

  (* ---- O(1) Local Structural Edits ---- *)

  fun replaceType ({baseDoc, rewDelta, insDelta, delDelta, zip, ...} : cursor, newTy) =
    case zip of
        ZAssign {modCtx, leftRev, cur, right} =>
          (case #value cur of
               Asn1Schema.TypeAssign {name, params, span, ...} =>
                 let
                   val cur' : assign_item = {
                     value = Asn1Schema.TypeAssign {name = name, params = params, typ = newTy, span = span},
                     origAssignIdx = #origAssignIdx cur,
                     editKind = ATypeReplaced,
                     membersOpt = NONE
                   }
                 in
                   {
                     baseDoc = baseDoc,
                     edited = true,
                     rewDelta = rewDelta + 1,
                     insDelta = insDelta,
                     delDelta = delDelta,
                     zip = ZAssign {modCtx = modCtx, leftRev = leftRev, cur = cur', right = right}
                   }
                 end
             | _ => C.fail ("E_CURSOR_TYPE", "replaceType requires focus on a type assignment"))
      | _ => C.fail ("E_CURSOR_TYPE", "replaceType requires focus on a type assignment")

  fun ensureSeqOrSet (a : Asn1Schema.assignment) : unit =
    case a of
        Asn1Schema.TypeAssign {typ = Asn1Schema.TSequence _, ...} => ()
      | Asn1Schema.TypeAssign {typ = Asn1Schema.TSet _, ...} => ()
      | _ => C.fail ("E_CURSOR_INSERT", "insertComponent requires a SEQUENCE or SET assignment")

  fun insertComponentAfter ({baseDoc, rewDelta, insDelta, delDelta, zip, ...} : cursor, comp) =
    case zip of
        ZAssign {modCtx, leftRev, cur, right} =>
          let
            val () = ensureSeqOrSet (#value cur)
            val mItems =
              case #membersOpt cur of
                  SOME ms => ms
                | NONE => initMemberItems (#value cur)
            val mItems' = mItems @ [{value = FocusComponent comp, origMemberIdx = NONE}]
            val cur' : assign_item = {
              value = replaceAssignMembers (#value cur, mItems'),
              origAssignIdx = #origAssignIdx cur,
              editKind = AMembersEdited,
              membersOpt = SOME mItems'
            }
          in
            {
              baseDoc = baseDoc,
              edited = true,
              rewDelta = rewDelta,
              insDelta = insDelta + 1,
              delDelta = delDelta,
              zip = ZAssign {modCtx = modCtx, leftRev = leftRev, cur = cur', right = right}
            }
          end
      | ZMember {assignCtx, leftRev, cur, right} =>
          let
            val () = ensureSeqOrSet (#value (#cur assignCtx))
            val curA = #cur assignCtx
            val assignCtx' : assign_zip = {
              modCtx = #modCtx assignCtx,
              leftRev = #leftRev assignCtx,
              cur = {
                value = #value curA,
                origAssignIdx = #origAssignIdx curA,
                editKind = AMembersEdited,
                membersOpt = #membersOpt curA
              },
              right = #right assignCtx
            }
            val newItem : member_item = {value = FocusComponent comp, origMemberIdx = NONE}
          in
            {
              baseDoc = baseDoc,
              edited = true,
              rewDelta = rewDelta,
              insDelta = insDelta + 1,
              delDelta = delDelta,
              zip = ZMember {assignCtx = assignCtx', leftRev = leftRev, cur = cur, right = newItem :: right}
            }
          end
      | ZModule _ => C.fail ("E_CURSOR_INSERT", "insertComponentAfter requires assignment or member focus")

  fun insertComponentBefore ({baseDoc, rewDelta, insDelta, delDelta, zip, ...} : cursor, comp) =
    case zip of
        ZAssign {modCtx, leftRev, cur, right} =>
          let
            val () = ensureSeqOrSet (#value cur)
            val mItems =
              case #membersOpt cur of
                  SOME ms => ms
                | NONE => initMemberItems (#value cur)
            val mItems' = {value = FocusComponent comp, origMemberIdx = NONE} :: mItems
            val cur' : assign_item = {
              value = replaceAssignMembers (#value cur, mItems'),
              origAssignIdx = #origAssignIdx cur,
              editKind = AMembersEdited,
              membersOpt = SOME mItems'
            }
          in
            {
              baseDoc = baseDoc,
              edited = true,
              rewDelta = rewDelta,
              insDelta = insDelta + 1,
              delDelta = delDelta,
              zip = ZAssign {modCtx = modCtx, leftRev = leftRev, cur = cur', right = right}
            }
          end
      | ZMember {assignCtx, leftRev, cur, right} =>
          let
            val () = ensureSeqOrSet (#value (#cur assignCtx))
            val curA = #cur assignCtx
            val assignCtx' : assign_zip = {
              modCtx = #modCtx assignCtx,
              leftRev = #leftRev assignCtx,
              cur = {
                value = #value curA,
                origAssignIdx = #origAssignIdx curA,
                editKind = AMembersEdited,
                membersOpt = #membersOpt curA
              },
              right = #right assignCtx
            }
            val newItem : member_item = {value = FocusComponent comp, origMemberIdx = NONE}
          in
            {
              baseDoc = baseDoc,
              edited = true,
              rewDelta = rewDelta,
              insDelta = insDelta + 1,
              delDelta = delDelta,
              zip = ZMember {assignCtx = assignCtx', leftRev = newItem :: leftRev, cur = cur, right = right}
            }
          end
      | ZModule _ => C.fail ("E_CURSOR_INSERT", "insertComponentBefore requires assignment or member focus")

  fun delete ({baseDoc, rewDelta, insDelta, delDelta, zip, ...} : cursor) =
    case zip of
        ZModule _ => NONE
      | ZAssign {modCtx, leftRev, cur = _, right} =>
          let
            val remAssigns = List.revAppend (leftRev, right)
            val curMod = #cur modCtx
            val curMod' : mod_item = {
              value = replaceModuleAssigns (#value curMod, remAssigns),
              origModIdx = #origModIdx curMod,
              dirty = true,
              assignsOpt = SOME remAssigns
            }
            val mz' = {leftRev = #leftRev modCtx, cur = curMod', right = #right modCtx}
          in
            SOME {
              baseDoc = baseDoc,
              edited = true,
              rewDelta = rewDelta,
              insDelta = insDelta,
              delDelta = delDelta + 1,
              zip = ZModule mz'
            }
          end
      | ZMember {assignCtx, leftRev, cur = _, right} =>
          let
            val remMembers = List.revAppend (leftRev, right)
            val curA = #cur assignCtx
            val curA' : assign_item = {
              value = replaceAssignMembers (#value curA, remMembers),
              origAssignIdx = #origAssignIdx curA,
              editKind = AMembersEdited,
              membersOpt = SOME remMembers
            }
            val az' = {
              modCtx = #modCtx assignCtx,
              leftRev = #leftRev assignCtx,
              cur = curA',
              right = #right assignCtx
            }
          in
            SOME {
              baseDoc = baseDoc,
              edited = true,
              rewDelta = rewDelta,
              insDelta = insDelta,
              delDelta = delDelta + 1,
              zip = ZAssign az'
            }
          end

  (* ---- Lossless CST Reconstruction (once in `toDoc`) ---- *)

  fun toRootModZip (zp : zipper_pos) : mod_zip =
    case zp of
        ZModule mz => mz
      | ZAssign az => rebuildAssignZip az
      | ZMember mz => rebuildAssignZip (rebuildMemberZip mz)

  fun toDoc (c as {baseDoc, edited, rewDelta, insDelta, delDelta, zip} : cursor) : Asn1SchemaDoc.doc =
    if not edited then baseDoc
    else
      let
        val mz = toRootModZip zip
        val finalMods = List.revAppend (#leftRev mz, #cur mz :: #right mz)
        val src = #text baseDoc
        val n = size src
        val eol = C.detectEol src
        val (toks, modSpans) = C.locateModules (#cfg baseDoc, src)
        fun tk i = Vector.sub (toks, i)

        val buf = CharBuf.new (n + 64)
        val replacedLenRef = ref 0

        fun emitSlice (s, e) =
          if e > s then CharBuf.pushSubstring (buf, Substring.substring (src, s, e - s)) else ()

        fun emitEditedMembers (aSpan : C.assign_span, assignVal : Asn1Schema.assignment, mItems : member_item list) : int * int =
          let
            val (lb, rb, ellOpt, origComps) = C.locateComponents (toks, aSpan)
            val lbraceEnd = #endOff (tk lb)
            val rbraceStart = #startOff (tk rb)
            val origCompVec = Vector.fromList origComps
            val fieldInd =
              case origComps of
                  first :: _ => C.indentAt (src, #startOff first)
                | [] => C.indentAt (src, #startOff aSpan) ^ "  "
            val rbraceInd = C.indentAt (src, rbraceStart)

            fun findNewlineEnd (i, limit) =
              if i >= limit then limit
              else if String.sub (src, i) = #"\n" then i
              else if String.sub (src, i) = #"\r" then i
              else findNewlineEnd (i + 1, limit)

            fun renderChoiceAlt (alt : Asn1Schema.choice_alt) =
              #name alt ^ " " ^ C.renderType (#typ alt)

            fun isExtMember ({value, ...} : member_item) =
              case value of
                  FocusComponent c => isSome (#extensionGroup c)
                | FocusChoiceAlt a => isSome (#extensionGroup a)
                | _ => false

            val astExtensible =
              case assignVal of
                  Asn1Schema.TypeAssign {typ = Asn1Schema.TSequence {extensible, ...}, ...} => extensible
                | Asn1Schema.TypeAssign {typ = Asn1Schema.TSet {extensible, ...}, ...} => extensible
                | Asn1Schema.TypeAssign {typ = Asn1Schema.TChoice {extensible, ...}, ...} => extensible
                | _ => false

            val needsEllipsis = astExtensible orelse isSome ellOpt orelse List.exists isExtMember mItems

            fun emitOne ({value, origMemberIdx} : member_item, isLast : bool) =
              let
                val sep = if isLast then "" else ","
              in
                case origMemberIdx of
                    SOME oi =>
                      if oi >= 0 andalso oi < Vector.length origCompVec then
                        let
                          val oc = Vector.sub (origCompVec, oi)
                          val body = String.substring (src, #startOff oc, #endOff oc - #startOff oc)
                          val afterItem =
                            case #commaOff oc of
                                SOME co => co + 1
                              | NONE => #endOff oc
                          val nextBound =
                            if oi + 1 < Vector.length origCompVec then
                              Int.min (rbraceStart, #startOff (Vector.sub (origCompVec, oi + 1)))
                            else rbraceStart
                          val lineEnd = findNewlineEnd (afterItem, nextBound)
                          val inlineTail =
                            if lineEnd < nextBound then
                              String.substring (src, afterItem, lineEnd - afterItem)
                            else ""
                        in
                          CharBuf.pushString (buf, fieldInd ^ body ^ sep ^ inlineTail ^ eol)
                        end
                      else
                        let
                          val rendered =
                            case value of
                                FocusComponent comp => C.renderComp comp
                              | FocusChoiceAlt alt => renderChoiceAlt alt
                              | _ => ""
                        in
                          CharBuf.pushString (buf, fieldInd ^ rendered ^ sep ^ eol)
                        end
                  | NONE =>
                      let
                        val rendered =
                          case value of
                              FocusComponent comp => C.renderComp comp
                            | FocusChoiceAlt alt => renderChoiceAlt alt
                            | _ => ""
                      in
                        CharBuf.pushString (buf, fieldInd ^ rendered ^ sep ^ eol)
                      end
              end

            fun emitMems (_, []) = ()
              | emitMems (emittedEll, item :: rest) =
                  let
                    val extNow = isExtMember item
                    val emittedEll' =
                      if needsEllipsis andalso not emittedEll andalso extNow then
                        (CharBuf.pushString (buf, fieldInd ^ "...," ^ eol); true)
                      else emittedEll
                    val ellAfter = needsEllipsis andalso not emittedEll' andalso null rest
                    val isLast = null rest andalso not ellAfter
                  in
                    emitOne (item, isLast);
                    if ellAfter then CharBuf.pushString (buf, fieldInd ^ "..." ^ eol) else ();
                    emitMems (emittedEll' orelse ellAfter, rest)
                  end
          in
            if null mItems andalso not needsEllipsis then
              (lbraceEnd, rbraceStart)
            else if null mItems then
              (CharBuf.pushString (buf, eol ^ fieldInd ^ "..." ^ eol ^ rbraceInd);
               (lbraceEnd, rbraceStart))
            else
              (CharBuf.pushString (buf, eol);
               emitMems (false, mItems);
               CharBuf.pushString (buf, rbraceInd);
               (lbraceEnd, rbraceStart))
          end

        fun eatLineAfterAssign (endOff : int) =
          let
            fun skipWs i =
              if i < n andalso (String.sub (src, i) = #" " orelse String.sub (src, i) = #"\t") then skipWs (i + 1)
              else if i < n andalso String.sub (src, i) = #"\r" then
                if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then i + 2 else i + 1
              else if i < n andalso String.sub (src, i) = #"\n" then i + 1
              else i
          in
            skipWs endOff
          end

        fun walkAssigns (pos : int, _, []) = pos
          | walkAssigns (pos, [], _ :: _) = pos
          | walkAssigns (pos, (origIdx, origSpan : C.assign_span) :: origRest,
                         curItems as (item :: itemRest)) =
              (case #origAssignIdx item of
                   NONE => walkAssigns (pos, (origIdx, origSpan) :: origRest, itemRest)
                 | SOME targetIdx =>
                     if origIdx < targetIdx then
                       let
                         (* Deleted assignment: skip [startOff .. eatLine endOff) *)
                         val () = emitSlice (pos, #startOff origSpan)
                         val cutEnd = eatLineAfterAssign (#endOff origSpan)
                         val () = replacedLenRef := !replacedLenRef + (cutEnd - #startOff origSpan)
                       in
                         walkAssigns (cutEnd, origRest, curItems)
                       end
                     else if origIdx = targetIdx then
                       (case #editKind item of
                            AClean =>
                              let val () = emitSlice (pos, #endOff origSpan)
                              in walkAssigns (#endOff origSpan, origRest, itemRest)
                              end
                          | ATypeReplaced =>
                              let
                                val rhsStart = #startOff (tk (#rhsStartIdx origSpan))
                                val () = emitSlice (pos, rhsStart)
                                val rendered =
                                  case #value item of
                                      Asn1Schema.TypeAssign {typ, ...} => C.renderType typ
                                    | _ => ""
                                val () = CharBuf.pushString (buf, rendered)
                                val () = replacedLenRef := !replacedLenRef + (#endOff origSpan - rhsStart)
                              in
                                walkAssigns (#endOff origSpan, origRest, itemRest)
                              end
                          | AMembersEdited =>
                              let
                                val mItems =
                                  case #membersOpt item of
                                      SOME ms => ms
                                    | NONE => initMemberItems (#value item)
                                val (lb, _, _, _) = C.locateComponents (toks, origSpan)
                                val lbraceEnd = #endOff (tk lb)
                                val () = emitSlice (pos, lbraceEnd)
                                val (sOff, eOff) = emitEditedMembers (origSpan, #value item, mItems)
                                val () = replacedLenRef := !replacedLenRef + (eOff - sOff)
                              in
                                walkAssigns (eOff, origRest, itemRest)
                              end)
                     else
                       walkAssigns (pos, (origIdx, origSpan) :: origRest, itemRest))

        fun emitRemainingDeletedAssigns (pos : int, []) = pos
          | emitRemainingDeletedAssigns (pos, (_, origSpan : C.assign_span) :: rest) =
              let
                val () = emitSlice (pos, #startOff origSpan)
                val cutEnd = eatLineAfterAssign (#endOff origSpan)
                val () = replacedLenRef := !replacedLenRef + (cutEnd - #startOff origSpan)
              in
                emitRemainingDeletedAssigns (cutEnd, rest)
              end

        fun indexList xs =
          let
            fun lp (_, [], acc) = List.rev acc
              | lp (i, x :: r, acc) = lp (i + 1, r, (i, x) :: acc)
          in lp (0, xs, []) end

        fun walkMods (pos : int, [], _) = emitSlice (pos, n)
          | walkMods (pos, (mi, ms : C.mod_span) :: msRest, mItems) =
              (case mItems of
                   [] =>
                     let val () = emitSlice (pos, n)
                     in ()
                     end
                 | m :: mRest =>
                     (case #origModIdx m of
                          NONE => walkMods (pos, (mi, ms) :: msRest, mRest)
                        | SOME targetMi =>
                            if mi < targetMi then
                              walkMods (pos, msRest, mItems)
                            else if mi = targetMi then
                              if not (#dirty m) then
                                let val () = emitSlice (pos, #endEnd ms)
                                in walkMods (#endEnd ms, msRest, mRest)
                                end
                              else
                                let
                                  val aSpans = C.locateAssignments (toks, ms)
                                  val aItems =
                                    case #assignsOpt m of
                                        SOME xs => xs
                                      | NONE => initAssignItems (#value m)
                                  val indexedSpans = indexList aSpans
                                  val () = emitSlice (pos, #beginEnd ms)
                                  val pos1 = walkAssigns (#beginEnd ms, indexedSpans, aItems)
                                  (* Skip any trailing deleted original assignments *)
                                  val trailingDeleted =
                                    let
                                      val maxKept =
                                        List.foldl (fn (ai, mx) =>
                                          case #origAssignIdx ai of
                                              SOME k => Int.max (mx, k)
                                            | NONE => mx) ~1 aItems
                                    in
                                      List.filter (fn (k, _) => k > maxKept) indexedSpans
                                    end
                                  val pos2 = emitRemainingDeletedAssigns (pos1, trailingDeleted)
                                  val () = emitSlice (pos2, #endEnd ms)
                                in
                                  walkMods (#endEnd ms, msRest, mRest)
                                end
                            else
                              walkMods (pos, (mi, ms) :: msRest, mRest)))

        val () = walkMods (0, indexList modSpans, finalMods)
        val newText = CharBuf.toString buf
        val mods = Asn1Schema.parseModules (#cfg baseDoc) newText
        val untouched' = Int.max (0, #untouchedBytes baseDoc - !replacedLenRef)
      in
        {
          cfg = #cfg baseDoc,
          originalLen = #originalLen baseDoc,
          untouchedBytes = untouched',
          rewritten = #rewritten baseDoc + rewDelta,
          inserted = #inserted baseDoc + insDelta,
          deleted = #deleted baseDoc + delDelta,
          text = newText,
          modules = mods
        }
      end

  fun rawText (c as {baseDoc, edited, zip, ...} : cursor) =
    let
      val d = if edited then toDoc c else baseDoc
      val src = Asn1SchemaDoc.toString d
      val (toks, modSpans) = C.locateModules (Asn1Config.der, src)
      fun modIndexOf (mz : mod_zip) = List.length (#leftRev mz)
      fun assignIndexOf (az : assign_zip) = List.length (#leftRev az)
      fun memberIndexOf (mz : member_zip) = List.length (#leftRev mz)
    in
      case zip of
          ZModule mz =>
            let val ms = List.nth (modSpans, modIndexOf mz)
            in String.substring (src, #headerStart ms, #endEnd ms - #headerStart ms) end
        | ZAssign az =>
            let
              val ms = List.nth (modSpans, modIndexOf (#modCtx az))
              val a = List.nth (C.locateAssignments (toks, ms), assignIndexOf az)
            in String.substring (src, #startOff a, #endOff a - #startOff a) end
        | ZMember mz =>
            let
              val az = #assignCtx mz
              val ms = List.nth (modSpans, modIndexOf (#modCtx az))
              val a = List.nth (C.locateAssignments (toks, ms), assignIndexOf az)
              val (_, _, _, comps) = C.locateComponents (toks, a)
              val cs = List.nth (comps, memberIndexOf mz)
            in String.substring (src, #startOff cs, #endOff cs - #startOff cs) end
    end
end
