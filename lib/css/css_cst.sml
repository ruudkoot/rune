(* Internal lossless span-preserving Concrete Syntax Tree for CSS stylesheets. *)
structure CssCst =
struct
  type cst_decl = {
    raw : string option,
    leadTrivia : string,
    prop : string,
    colonTrivia : string,
    valText : string,
    important : bool,
    semi : string,
    parsed : CssSyntax.declaration
  }

  datatype cst_node =
      CstRule of {
        raw : string option,
        selectorText : string,
        selPostTrivia : string,
        openBrace : string,
        decls : cst_decl list,
        tailTrivia : string,
        closeBrace : string,
        parsed : CssSheet.style_rule
      }
    | CstAtBlock of {
        raw : string option,
        name : string,
        headerText : string,
        openBrace : string,
        items : cst_entry list,
        tailTrivia : string,
        closeBrace : string,
        kind : CssSheet.sheet_item
      }
    | CstRaw of {
        raw : string option,
        text : string,
        kind : CssSheet.sheet_item
      }

  withtype cst_entry = {
    leadTrivia : string,
    node : cst_node
  }

  type doc = {
    entries : cst_entry list,
    trailingTrivia : string,
    inserted : int,
    deleted : int
  }

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  fun docFail (cfg : CssConfig.config, cat, code, msg, byteOff) =
    raise CssPos.CssError {
      category = cat,
      code = code,
      message = msg,
      span = SourcePos.atByte (CssConfig.sourceNameOf cfg, IntInf.fromInt byteOff),
      context = NONE
    }

  fun declToParsed (decls : cst_decl list) =
    List.mapPartial (fn d => if #prop d = "" then NONE else SOME (#parsed d)) decls

  fun sheetItemOfNode nd =
    case nd of
        CstRule {decls, parsed = {selectors, ...}, ...} =>
          CssSheet.StyleRule {selectors = selectors, declarations = declToParsed decls}
      | CstAtBlock {name, items, kind, ...} =>
          let
            val sub = List.map (fn {node, ...} => sheetItemOfNode node) items
          in
            case (name, kind) of
                ("media", CssSheet.MediaRule {query, ...}) =>
                  CssSheet.MediaRule {query = query, items = sub}
              | ("supports", CssSheet.SupportsRule {condition, ...}) =>
                  CssSheet.SupportsRule {condition = condition, items = sub}
              | _ => kind
          end
      | CstRaw {kind, ...} => kind

  fun emitDecl (d : cst_decl) : string =
    case #raw d of
        SOME s => s
      | NONE =>
          #leadTrivia d
          ^ #prop d
          ^ #colonTrivia d
          ^ #valText d
          ^ (if #important d then " !important" else "")
          ^ #semi d

  fun emitNode (nd : cst_node) : string =
    case nd of
        CstRule {raw = SOME s, ...} => s
      | CstRule {raw = NONE, selectorText, selPostTrivia, openBrace, decls, tailTrivia, closeBrace, ...} =>
          selectorText ^ selPostTrivia ^ openBrace
          ^ String.concat (List.map emitDecl decls)
          ^ tailTrivia ^ closeBrace
      | CstAtBlock {raw = SOME s, ...} => s
      | CstAtBlock {raw = NONE, headerText, openBrace, items, tailTrivia, closeBrace, ...} =>
          headerText ^ openBrace
          ^ String.concat (List.map emitEntry items)
          ^ tailTrivia ^ closeBrace
      | CstRaw {raw = SOME s, ...} => s
      | CstRaw {raw = NONE, text, ...} => text

  and emitEntry ({leadTrivia, node} : cst_entry) : string =
    leadTrivia ^ emitNode node
end
