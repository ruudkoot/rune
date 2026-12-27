(* Implements: CSS_CURSOR *)
structure CssCursor :> CSS_CURSOR =
struct
  structure C = CssCst

  datatype focus_kind =
      FocusRule of CssSheet.style_rule
    | FocusDecl of CssSyntax.declaration
    | FocusAtBlock of CssSheet.sheet_item
    | FocusOther of CssSheet.sheet_item

  type at_frame = {
    leadTrivia : string,
    leftRev : C.cst_entry list,
    raw : string option,
    name : string,
    headerText : string,
    openBrace : string,
    tailTrivia : string,
    closeBrace : string,
    kind : CssSheet.sheet_item,
    right : C.cst_entry list
  }

  type rule_frame = {
    leadTrivia : string,
    raw : string option,
    selectorText : string,
    selPostTrivia : string,
    openBrace : string,
    tailTrivia : string,
    closeBrace : string,
    selectors : CssSelect.selector_list,
    leftEntriesRev : C.cst_entry list,
    rightEntries : C.cst_entry list
  }

  datatype focus =
      EntryFocus of {
        leftRev : C.cst_entry list,
        cur : C.cst_entry,
        right : C.cst_entry list
      }
    | DeclFocus of {
        rule : rule_frame,
        leftDeclsRev : C.cst_decl list,
        curDecl : C.cst_decl,
        rightDecls : C.cst_decl list
      }

  type cursor = {
    trailingTrivia : string,
    inserted : int,
    deleted : int,
    frames : at_frame list,
    focus : focus
  }

  fun cursorFail (code, msg) =
    raise CssPos.CssError {
      category = CssPos.Syntax,
      code = code,
      message = msg,
      span = CssPos.emptySpan,
      context = NONE
    }

  val declToParsed = C.declToParsed
  val sheetItemOfNode = C.sheetItemOfNode
  val emitDecl = C.emitDecl
  val emitNode = C.emitNode

  fun fromDoc (d : CssDoc.doc) =
    case #entries d of
        [] => NONE
      | e :: rest =>
          SOME {
            trailingTrivia = #trailingTrivia d,
            inserted = #inserted d,
            deleted = #deleted d,
            frames = [],
            focus = EntryFocus {leftRev = [], cur = e, right = rest}
          }

  fun parent ({trailingTrivia, inserted, deleted, frames, focus} : cursor) =
    case focus of
        DeclFocus {rule, leftDeclsRev, curDecl, rightDecls} =>
          let
            val decls = List.revAppend (leftDeclsRev, curDecl :: rightDecls)
            val nd = C.CstRule {
              raw = #raw rule,
              selectorText = #selectorText rule,
              selPostTrivia = #selPostTrivia rule,
              openBrace = #openBrace rule,
              decls = decls,
              tailTrivia = #tailTrivia rule,
              closeBrace = #closeBrace rule,
              parsed = {selectors = #selectors rule, declarations = declToParsed decls}
            }
            val entry : C.cst_entry = {leadTrivia = #leadTrivia rule, node = nd}
          in
            SOME {
              trailingTrivia = trailingTrivia,
              inserted = inserted,
              deleted = deleted,
              frames = frames,
              focus = EntryFocus {leftRev = #leftEntriesRev rule, cur = entry, right = #rightEntries rule}
            }
          end
      | EntryFocus {leftRev, cur, right} =>
          (case frames of
               [] => NONE
             | fr :: rest =>
                 let
                   val items = List.revAppend (leftRev, cur :: right)
                   val nd = C.CstAtBlock {
                     raw = #raw fr,
                     name = #name fr,
                     headerText = #headerText fr,
                     openBrace = #openBrace fr,
                     items = items,
                     tailTrivia = #tailTrivia fr,
                     closeBrace = #closeBrace fr,
                     kind = sheetItemOfNode (C.CstAtBlock {
                       raw = #raw fr, name = #name fr, headerText = #headerText fr,
                       openBrace = #openBrace fr, items = items, tailTrivia = #tailTrivia fr,
                       closeBrace = #closeBrace fr, kind = #kind fr
                     })
                   }
                   val entry : C.cst_entry = {leadTrivia = #leadTrivia fr, node = nd}
                 in
                   SOME {
                     trailingTrivia = trailingTrivia,
                     inserted = inserted,
                     deleted = deleted,
                     frames = rest,
                     focus = EntryFocus {leftRev = #leftRev fr, cur = entry, right = #right fr}
                   }
                 end)

  fun root c =
    case parent c of
        NONE => c
      | SOME p => root p

  fun toDoc c : CssDoc.doc =
    let
      val r = root c
      val entries =
        case #focus r of
            EntryFocus {leftRev, cur, right} => List.revAppend (leftRev, cur :: right)
          | DeclFocus _ => []
    in
      {
        entries = entries,
        trailingTrivia = #trailingTrivia r,
        inserted = #inserted r,
        deleted = #deleted r
      }
    end

  fun current ({focus, ...} : cursor) =
    case focus of
        DeclFocus {curDecl, ...} => FocusDecl (#parsed curDecl)
      | EntryFocus {cur, ...} =>
          (case #node cur of
               C.CstRule {decls, parsed = {selectors, ...}, ...} =>
                 FocusRule {selectors = selectors, declarations = declToParsed decls}
             | nd as C.CstAtBlock _ => FocusAtBlock (sheetItemOfNode nd)
             | nd as C.CstRaw _ => FocusOther (sheetItemOfNode nd))

  fun rawText ({focus, ...} : cursor) =
    case focus of
        DeclFocus {curDecl, ...} => emitDecl curDecl
      | EntryFocus {cur, ...} => emitNode (#node cur)

  fun splitAt (xs, idx) =
    let
      fun lp (0, leftRev, x :: right) = SOME (leftRev, x, right)
        | lp (k, leftRev, x :: right) = lp (k - 1, x :: leftRev, right)
        | lp (_, _, []) = NONE
    in
      if idx < 0 then NONE else lp (idx, [], xs)
    end

  fun downIndex ({trailingTrivia, inserted, deleted, frames, focus} : cursor, i) =
    case focus of
        DeclFocus _ => NONE
      | EntryFocus {leftRev, cur, right} =>
          (case #node cur of
               C.CstAtBlock {raw, name, headerText, openBrace, items, tailTrivia, closeBrace, kind} =>
                 let
                   val n = length items
                   val idx = if i < 0 then n + i else i
                 in
                   case splitAt (items, idx) of
                       NONE => NONE
                     | SOME (il, ch, ir) =>
                         let
                           val fr : at_frame = {
                             leadTrivia = #leadTrivia cur,
                             leftRev = leftRev,
                             raw = raw,
                             name = name,
                             headerText = headerText,
                             openBrace = openBrace,
                             tailTrivia = tailTrivia,
                             closeBrace = closeBrace,
                             kind = kind,
                             right = right
                           }
                         in
                           SOME {
                             trailingTrivia = trailingTrivia,
                             inserted = inserted,
                             deleted = deleted,
                             frames = fr :: frames,
                             focus = EntryFocus {leftRev = il, cur = ch, right = ir}
                           }
                         end
                 end
             | C.CstRule {raw, selectorText, selPostTrivia, openBrace, decls, tailTrivia, closeBrace, parsed} =>
                 let
                   val n = length decls
                   val idx = if i < 0 then n + i else i
                 in
                   case splitAt (decls, idx) of
                       NONE => NONE
                     | SOME (dl, cd, dr) =>
                         let
                           val rf : rule_frame = {
                             leadTrivia = #leadTrivia cur,
                             raw = raw,
                             selectorText = selectorText,
                             selPostTrivia = selPostTrivia,
                             openBrace = openBrace,
                             tailTrivia = tailTrivia,
                             closeBrace = closeBrace,
                             selectors = #selectors parsed,
                             leftEntriesRev = leftRev,
                             rightEntries = right
                           }
                         in
                           SOME {
                             trailingTrivia = trailingTrivia,
                             inserted = inserted,
                             deleted = deleted,
                             frames = frames,
                             focus = DeclFocus {rule = rf, leftDeclsRev = dl, curDecl = cd, rightDecls = dr}
                           }
                         end
                 end
             | C.CstRaw _ => NONE)

  fun firstChild c = downIndex (c, 0)
  fun lastChild c = downIndex (c, ~1)

  fun nextSibling ({trailingTrivia, inserted, deleted, frames, focus} : cursor) =
    case focus of
        EntryFocus {leftRev, cur, right = []} => NONE
      | EntryFocus {leftRev, cur, right = nxt :: rs} =>
          SOME {
            trailingTrivia = trailingTrivia,
            inserted = inserted,
            deleted = deleted,
            frames = frames,
            focus = EntryFocus {leftRev = cur :: leftRev, cur = nxt, right = rs}
          }
      | DeclFocus {rule, leftDeclsRev, curDecl, rightDecls = []} => NONE
      | DeclFocus {rule, leftDeclsRev, curDecl, rightDecls = nxt :: rs} =>
          SOME {
            trailingTrivia = trailingTrivia,
            inserted = inserted,
            deleted = deleted,
            frames = frames,
            focus = DeclFocus {
              rule = rule,
              leftDeclsRev = curDecl :: leftDeclsRev,
              curDecl = nxt,
              rightDecls = rs
            }
          }

  fun prevSibling ({trailingTrivia, inserted, deleted, frames, focus} : cursor) =
    case focus of
        EntryFocus {leftRev = [], ...} => NONE
      | EntryFocus {leftRev = prv :: ls, cur, right} =>
          SOME {
            trailingTrivia = trailingTrivia,
            inserted = inserted,
            deleted = deleted,
            frames = frames,
            focus = EntryFocus {leftRev = ls, cur = prv, right = cur :: right}
          }
      | DeclFocus {leftDeclsRev = [], ...} => NONE
      | DeclFocus {rule, leftDeclsRev = prv :: ls, curDecl, rightDecls} =>
          SOME {
            trailingTrivia = trailingTrivia,
            inserted = inserted,
            deleted = deleted,
            frames = frames,
            focus = DeclFocus {
              rule = rule,
              leftDeclsRev = ls,
              curDecl = prv,
              rightDecls = curDecl :: rightDecls
            }
          }

  fun dirtyRuleFrame (r : rule_frame) : rule_frame = {
    leadTrivia = #leadTrivia r,
    raw = NONE,
    selectorText = #selectorText r,
    selPostTrivia = #selPostTrivia r,
    openBrace = #openBrace r,
    tailTrivia = #tailTrivia r,
    closeBrace = #closeBrace r,
    selectors = #selectors r,
    leftEntriesRev = #leftEntriesRev r,
    rightEntries = #rightEntries r
  }

  fun dirtyAtFrames (fs : at_frame list) : at_frame list =
    List.map (fn fr => {
      leadTrivia = #leadTrivia fr,
      leftRev = #leftRev fr,
      raw = NONE,
      name = #name fr,
      headerText = #headerText fr,
      openBrace = #openBrace fr,
      tailTrivia = #tailTrivia fr,
      closeBrace = #closeBrace fr,
      kind = #kind fr,
      right = #right fr
    }) fs

  fun replaceDeclaration (prop, valText, important) ({trailingTrivia, inserted, deleted, frames, focus} : cursor) =
    case focus of
        DeclFocus {rule, leftDeclsRev, curDecl, rightDecls} =>
          let
            val parsed' : CssSyntax.declaration = {
              name = prop,
              value = CssSyntax.parseComponentValues valText,
              important = important
            }
            val cd' : C.cst_decl = {
              raw = NONE,
              leadTrivia = #leadTrivia curDecl,
              prop = prop,
              colonTrivia = if #colonTrivia curDecl = "" then ": " else #colonTrivia curDecl,
              valText = valText,
              important = important,
              semi = if #semi curDecl = "" then ";" else #semi curDecl,
              parsed = parsed'
            }
          in
            {
              trailingTrivia = trailingTrivia,
              inserted = inserted,
              deleted = deleted,
              frames = dirtyAtFrames frames,
              focus = DeclFocus {
                rule = dirtyRuleFrame rule,
                leftDeclsRev = leftDeclsRev,
                curDecl = cd',
                rightDecls = rightDecls
              }
            }
          end
      | _ => cursorFail ("E_NOT_DECL", "replaceDeclaration requires focus on a CSS declaration")

  fun insertDeclarationAfter (d : CssSyntax.declaration) ({trailingTrivia, inserted, deleted, frames, focus} : cursor) =
    case focus of
        DeclFocus {rule, leftDeclsRev, curDecl, rightDecls} =>
          let
            val newCd : C.cst_decl = {
              raw = NONE,
              leadTrivia = " ",
              prop = #name d,
              colonTrivia = ": ",
              valText = CssSyntax.formatValues (#value d),
              important = #important d,
              semi = ";",
              parsed = d
            }
            val cur' : C.cst_decl =
              if #semi curDecl = "" then {
                raw = NONE, leadTrivia = #leadTrivia curDecl, prop = #prop curDecl,
                colonTrivia = #colonTrivia curDecl, valText = #valText curDecl,
                important = #important curDecl, semi = ";", parsed = #parsed curDecl
              } else curDecl
          in
            {
              trailingTrivia = trailingTrivia,
              inserted = inserted + 1,
              deleted = deleted,
              frames = dirtyAtFrames frames,
              focus = DeclFocus {
                rule = dirtyRuleFrame rule,
                leftDeclsRev = leftDeclsRev,
                curDecl = cur',
                rightDecls = newCd :: rightDecls
              }
            }
          end
      | _ => cursorFail ("E_NOT_DECL", "insertDeclarationAfter requires focus on a CSS declaration")

  fun appendDeclaration (d : CssSyntax.declaration) ({trailingTrivia, inserted, deleted, frames, focus} : cursor) =
    case focus of
        EntryFocus {leftRev, cur, right} =>
          (case #node cur of
               C.CstRule {selectorText, selPostTrivia, openBrace, decls, tailTrivia, closeBrace, parsed, ...} =>
                 let
                   val newCd : C.cst_decl = {
                     raw = NONE,
                     leadTrivia = " ",
                     prop = #name d,
                     colonTrivia = ": ",
                     valText = CssSyntax.formatValues (#value d),
                     important = #important d,
                     semi = ";",
                     parsed = d
                   }
                   val declsWithSemi =
                     case List.rev decls of
                         [] => []
                       | lastCd :: revRest =>
                           let
                             val lastFixed : C.cst_decl =
                               if #semi lastCd <> "" then lastCd
                               else {
                                 raw = NONE, leadTrivia = #leadTrivia lastCd, prop = #prop lastCd,
                                 colonTrivia = #colonTrivia lastCd, valText = #valText lastCd,
                                 important = #important lastCd, semi = ";", parsed = #parsed lastCd
                               }
                           in
                             List.rev (lastFixed :: revRest)
                           end
                   val decls' = declsWithSemi @ [newCd]
                   val parsed' = {selectors = #selectors parsed, declarations = #declarations parsed @ [d]}
                   val cur' : C.cst_entry = {
                     leadTrivia = #leadTrivia cur,
                     node = C.CstRule {
                       raw = NONE, selectorText = selectorText, selPostTrivia = selPostTrivia,
                       openBrace = openBrace, decls = decls', tailTrivia = tailTrivia,
                       closeBrace = closeBrace, parsed = parsed'
                     }
                   }
                 in
                   {
                     trailingTrivia = trailingTrivia,
                     inserted = inserted + 1,
                     deleted = deleted,
                     frames = dirtyAtFrames frames,
                     focus = EntryFocus {leftRev = leftRev, cur = cur', right = right}
                   }
                 end
             | _ => cursorFail ("E_NOT_RULE", "appendDeclaration requires focus on a CSS style rule"))
      | _ => cursorFail ("E_NOT_RULE", "appendDeclaration requires focus on a CSS style rule")

  fun delete ({trailingTrivia, inserted, deleted, frames, focus} : cursor) =
    case focus of
        DeclFocus {rule, leftDeclsRev, rightDecls, ...} =>
          let
            val rf = dirtyRuleFrame rule
            val decls = List.revAppend (leftDeclsRev, rightDecls)
            val nd = C.CstRule {
              raw = NONE,
              selectorText = #selectorText rf,
              selPostTrivia = #selPostTrivia rf,
              openBrace = #openBrace rf,
              decls = decls,
              tailTrivia = #tailTrivia rf,
              closeBrace = #closeBrace rf,
              parsed = {selectors = #selectors rf, declarations = declToParsed decls}
            }
          in
            SOME {
              trailingTrivia = trailingTrivia,
              inserted = inserted,
              deleted = deleted + 1,
              frames = dirtyAtFrames frames,
              focus = EntryFocus {
                leftRev = #leftEntriesRev rf,
                cur = {leadTrivia = #leadTrivia rf, node = nd},
                right = #rightEntries rf
              }
            }
          end
      | EntryFocus {leftRev, right, ...} =>
          (case (leftRev, right) of
               (_, r :: rs) =>
                 SOME {
                   trailingTrivia = trailingTrivia,
                   inserted = inserted,
                   deleted = deleted + 1,
                   frames = dirtyAtFrames frames,
                   focus = EntryFocus {leftRev = leftRev, cur = r, right = rs}
                 }
             | (l :: ls, []) =>
                 SOME {
                   trailingTrivia = trailingTrivia,
                   inserted = inserted,
                   deleted = deleted + 1,
                   frames = dirtyAtFrames frames,
                   focus = EntryFocus {leftRev = ls, cur = l, right = []}
                 }
             | ([], []) =>
                 (case frames of
                      [] => NONE
                    | fr :: rest =>
                        let
                          val nd = C.CstAtBlock {
                            raw = NONE, name = #name fr, headerText = #headerText fr,
                            openBrace = #openBrace fr, items = [], tailTrivia = #tailTrivia fr,
                            closeBrace = #closeBrace fr, kind = sheetItemOfNode (C.CstAtBlock {
                              raw = NONE, name = #name fr, headerText = #headerText fr,
                              openBrace = #openBrace fr, items = [], tailTrivia = #tailTrivia fr,
                              closeBrace = #closeBrace fr, kind = #kind fr
                            })
                          }
                        in
                          SOME {
                            trailingTrivia = trailingTrivia,
                            inserted = inserted,
                            deleted = deleted + 1,
                            frames = dirtyAtFrames rest,
                            focus = EntryFocus {
                              leftRev = #leftRev fr,
                              cur = {leadTrivia = #leadTrivia fr, node = nd},
                              right = #right fr
                            }
                          }
                        end))
end
