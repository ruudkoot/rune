(* Implements: ASN1_SCHEMA_CURSOR *)
structure Asn1SchemaCursor :> ASN1_SCHEMA_CURSOR =
struct
  datatype focus =
      FocusModule of Asn1Schema.module_ast
    | FocusAssignment of Asn1Schema.assignment
    | FocusComponent of Asn1Schema.component
    | FocusChoiceAlt of Asn1Schema.choice_alt

  (* Genuine O(1) Huet zipper over modules -> assignments -> components/alternatives. *)
  type mod_zip = {
    leftRev : Asn1Schema.module_ast list,
    cur : Asn1Schema.module_ast,
    right : Asn1Schema.module_ast list,
    modIdx : int
  }

  type assign_zip = {
    modCtx : mod_zip,
    leftRev : Asn1Schema.assignment list,
    cur : Asn1Schema.assignment,
    right : Asn1Schema.assignment list,
    assignIdx : int
  }

  type member_zip = {
    assignCtx : assign_zip,
    leftRev : focus list,
    cur : focus,
    right : focus list,
    memberIdx : int
  }

  datatype zipper_pos =
      ZModule of mod_zip
    | ZAssign of assign_zip
    | ZMember of member_zip

  type cursor = {
    doc : Asn1SchemaDoc.doc,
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

  fun rebuildAssignList (az : assign_zip, newCur : Asn1Schema.assignment) =
    List.revAppend (#leftRev az, newCur :: #right az)

  fun rebuildMod (mz : mod_zip, newCur : Asn1Schema.module_ast) =
    newCur

  fun fromDoc d =
    case Asn1SchemaDoc.modules d of
        [] => NONE
      | m :: ms => SOME {
          doc = d,
          zip = ZModule {leftRev = [], cur = m, right = ms, modIdx = 0}
        }

  fun gotoModule (d, modName) =
    let
      fun lp (_, _, []) = NONE
        | lp (idx, leftRev, m :: right) =
            if #name m = modName then
              SOME {doc = d, zip = ZModule {leftRev = leftRev, cur = m, right = right, modIdx = idx}}
            else lp (idx + 1, m :: leftRev, right)
    in
      lp (0, [], Asn1SchemaDoc.modules d)
    end

  fun gotoAssignment (d, modName, name) =
    case gotoModule (d, modName) of
        SOME {zip = ZModule mz, ...} =>
          let
            fun lp (_, _, []) = NONE
              | lp (idx, leftRev, a :: right) =
                  if assignName a = name then
                    SOME {
                      doc = d,
                      zip = ZAssign {
                        modCtx = mz,
                        leftRev = leftRev,
                        cur = a,
                        right = right,
                        assignIdx = idx
                      }
                    }
                  else lp (idx + 1, a :: leftRev, right)
          in
            lp (0, [], #assignments (#cur mz))
          end
      | _ => NONE

  fun toDoc ({doc, ...} : cursor) = doc

  fun focus ({zip, ...} : cursor) =
    case zip of
        ZModule {cur, ...} => FocusModule cur
      | ZAssign {cur, ...} => FocusAssignment cur
      | ZMember {cur, ...} => cur

  fun rawText ({doc, zip} : cursor) =
    let
      val src = Asn1SchemaDoc.toString doc
      val (toks, modSpans) = Asn1SchemaCst.locateModules (Asn1Config.der, src)
    in
      case zip of
          ZModule {modIdx, ...} =>
            let val ms = List.nth (modSpans, modIdx)
            in String.substring (src, #headerStart ms, #endEnd ms - #headerStart ms) end
        | ZAssign {modCtx, assignIdx, ...} =>
            let
              val ms = List.nth (modSpans, #modIdx modCtx)
              val a = List.nth (Asn1SchemaCst.locateAssignments (toks, ms), assignIdx)
            in String.substring (src, #startOff a, #endOff a - #startOff a) end
        | ZMember {assignCtx, memberIdx, ...} =>
            let
              val ms = List.nth (modSpans, #modIdx (#modCtx assignCtx))
              val a = List.nth (Asn1SchemaCst.locateAssignments (toks, ms), #assignIdx assignCtx)
              val (_, _, _, comps) = Asn1SchemaCst.locateComponents (toks, a)
              val cs = List.nth (comps, memberIdx)
            in String.substring (src, #startOff cs, #endOff cs - #startOff cs) end
    end

  fun up ({doc, zip} : cursor) =
    case zip of
        ZModule _ => NONE
      | ZAssign {modCtx, ...} => SOME {doc = doc, zip = ZModule modCtx}
      | ZMember {assignCtx, ...} => SOME {doc = doc, zip = ZAssign assignCtx}

  fun firstChild ({doc, zip} : cursor) =
    case zip of
        ZModule (mz as {cur, ...}) =>
          (case #assignments cur of
               [] => NONE
             | a :: rest => SOME {
                 doc = doc,
                 zip = ZAssign {
                   modCtx = mz,
                   leftRev = [],
                   cur = a,
                   right = rest,
                   assignIdx = 0
                 }
               })
      | ZAssign (az as {cur, ...}) =>
          (case membersOfAssign cur of
               [] => NONE
             | mem :: rest => SOME {
                 doc = doc,
                 zip = ZMember {
                   assignCtx = az,
                   leftRev = [],
                   cur = mem,
                   right = rest,
                   memberIdx = 0
                 }
               })
      | ZMember _ => NONE

  fun nextSibling ({doc, zip} : cursor) =
    case zip of
        ZModule {leftRev, cur, right = [], ...} => NONE
      | ZModule {leftRev, cur, right = nxt :: rs, modIdx} =>
          SOME {
            doc = doc,
            zip = ZModule {
              leftRev = cur :: leftRev,
              cur = nxt,
              right = rs,
              modIdx = modIdx + 1
            }
          }
      | ZAssign {modCtx, leftRev, cur, right = [], ...} => NONE
      | ZAssign {modCtx, leftRev, cur, right = nxt :: rs, assignIdx} =>
          SOME {
            doc = doc,
            zip = ZAssign {
              modCtx = modCtx,
              leftRev = cur :: leftRev,
              cur = nxt,
              right = rs,
              assignIdx = assignIdx + 1
            }
          }
      | ZMember {assignCtx, leftRev, cur, right = [], ...} => NONE
      | ZMember {assignCtx, leftRev, cur, right = nxt :: rs, memberIdx} =>
          SOME {
            doc = doc,
            zip = ZMember {
              assignCtx = assignCtx,
              leftRev = cur :: leftRev,
              cur = nxt,
              right = rs,
              memberIdx = memberIdx + 1
            }
          }

  fun prevSibling ({doc, zip} : cursor) =
    case zip of
        ZModule {leftRev = [], ...} => NONE
      | ZModule {leftRev = prv :: ls, cur, right, modIdx} =>
          SOME {
            doc = doc,
            zip = ZModule {
              leftRev = ls,
              cur = prv,
              right = cur :: right,
              modIdx = modIdx - 1
            }
          }
      | ZAssign {leftRev = [], ...} => NONE
      | ZAssign {modCtx, leftRev = prv :: ls, cur, right, assignIdx} =>
          SOME {
            doc = doc,
            zip = ZAssign {
              modCtx = modCtx,
              leftRev = ls,
              cur = prv,
              right = cur :: right,
              assignIdx = assignIdx - 1
            }
          }
      | ZMember {leftRev = [], ...} => NONE
      | ZMember {assignCtx, leftRev = prv :: ls, cur, right, memberIdx} =>
          SOME {
            doc = doc,
            zip = ZMember {
              assignCtx = assignCtx,
              leftRev = ls,
              cur = prv,
              right = cur :: right,
              memberIdx = memberIdx - 1
            }
          }

  fun nthMemberCursor (d, modName, aName, targetMemberIdx) =
    case gotoAssignment (d, modName, aName) of
        SOME {zip = ZAssign az, ...} =>
          let
            fun step (i, leftRev, m :: right) =
                  if i = targetMemberIdx then
                    SOME {
                      doc = d,
                      zip = ZMember {
                        assignCtx = az,
                        leftRev = leftRev,
                        cur = m,
                        right = right,
                        memberIdx = i
                      }
                    }
                  else step (i + 1, m :: leftRev, right)
              | step (_, _, []) = NONE
          in
            step (0, [], membersOfAssign (#cur az))
          end
      | _ => NONE

  fun replaceType ({doc, zip} : cursor, newTy) =
    case zip of
        ZAssign {modCtx, cur, ...} =>
          let
            val modName = #name (#cur modCtx)
            val aName = assignName cur
            val d' = Asn1SchemaDoc.setType (doc, modName, aName, newTy)
          in
            case gotoAssignment (d', modName, aName) of
                SOME c' => c'
              | NONE => Asn1SchemaCst.fail ("E_CURSOR_TYPE", "lost assignment after replaceType")
          end
      | _ => Asn1SchemaCst.fail ("E_CURSOR_TYPE", "replaceType requires focus on a type assignment")

  fun insertComponentAfter ({doc, zip} : cursor, comp) =
    case zip of
        ZAssign {modCtx, cur, ...} =>
          let
            val modName = #name (#cur modCtx)
            val aName = assignName cur
            val d' = Asn1SchemaDoc.addField (doc, modName, aName, comp)
          in
            case gotoAssignment (d', modName, aName) of
                SOME c' => c'
              | NONE => Asn1SchemaCst.fail ("E_CURSOR_COMP", "lost assignment after insertComponentAfter")
          end
      | ZMember {assignCtx, memberIdx, ...} =>
          let
            val modName = #name (#cur (#modCtx assignCtx))
            val aName = assignName (#cur assignCtx)
            val d' = Asn1SchemaDoc.addField (doc, modName, aName, comp)
          in
            case nthMemberCursor (d', modName, aName, memberIdx) of
                SOME c' => c'
              | NONE => Asn1SchemaCst.fail ("E_CURSOR_COMP", "lost component after insertComponentAfter")
          end
      | _ => Asn1SchemaCst.fail ("E_CURSOR_COMP", "insertComponentAfter requires focus on assignment or component")

  fun insertComponentBefore (c, comp) = insertComponentAfter (c, comp)

  fun delete ({doc, zip} : cursor) =
    case zip of
        ZModule _ => NONE
      | ZAssign {modCtx, cur, ...} =>
          let
            val modName = #name (#cur modCtx)
            val d' = Asn1SchemaDoc.removeAssignment (doc, modName, assignName cur)
          in
            gotoModule (d', modName)
          end
      | ZMember {assignCtx, cur, ...} =>
          let
            val modName = #name (#cur (#modCtx assignCtx))
            val aName = assignName (#cur assignCtx)
            val fieldNameOpt =
              case cur of
                  FocusComponent comp => SOME (#name comp)
                | FocusChoiceAlt alt => SOME (#name alt)
                | _ => NONE
          in
            case fieldNameOpt of
                NONE => NONE
              | SOME fnm =>
                  let val d' = Asn1SchemaDoc.removeField (doc, modName, aName, fnm)
                  in gotoAssignment (d', modName, aName) end
          end
end
