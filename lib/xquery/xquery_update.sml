(* XQuery Update Facility 3.0 static classification (XUST0001, XUST0002),
   Pending Update List (PUL) conflict validation (XUDY0014-XUDY0021), and
   deterministic section 3.2.2 functional immutable tree rebuilding
   (docs/plans/lib/xml-part2.md, M9 / D5). *)

structure XQueryUpdate =
struct
  open XQueryAst

  structure NodeMap = OrdMapFn (struct
    type ord_key = Xdm.node
    val compare = Xdm.compareOrder
  end)

  structure QNameMap = OrdMapFn (struct
    type ord_key = XmlName.qname
    val compare = XmlName.compareExpanded
  end)

  (* ---- Static expression classification (XUF 3.0 section 2.2) ---- *)

  datatype expr_cat =
      CatSimple
    | CatUpdating
    | CatVacuous

  fun combineBranches (c1 : expr_cat, c2 : expr_cat, span : XmlPos.span option) : expr_cat =
    case (c1, c2) of
      (CatVacuous, c) => c
    | (c, CatVacuous) => c
    | (CatSimple, CatSimple) => CatSimple
    | (CatUpdating, CatUpdating) => CatUpdating
    | _ =>
        fail ("XUST0001", "Cannot mix updating and non-vacuous simple expressions", span)

  fun requireSimple (c : expr_cat, ctx : string, span : XmlPos.span option) : unit =
    case c of
      CatUpdating =>
        fail ("XUST0001", "Updating expression not permitted in " ^ ctx, span)
    | _ => ()

  fun requireUpdatingOrVacuous (c : expr_cat, ctx : string, span : XmlPos.span option) : unit =
    case c of
      CatSimple =>
        fail ("XUST0002", "Simple non-vacuous expression not permitted in " ^ ctx, span)
    | _ => ()

  fun isFnErrorCall (q : XmlName.qname) : bool =
    #localName q = "error" andalso #uri q = SOME fnNs

  fun classifyExpr (isUpdatingFn : XmlName.qname * int -> bool) (e : expr) : expr_cat =
    let
      fun go (spOpt : XmlPos.span option) (ex : expr) : expr_cat =
        let
          fun reqSimp sub ctx = requireSimple (go spOpt sub, ctx, spOpt)
        in
          case ex of
            ESpanned (inner, sp) => go (SOME sp) inner
          | ELit _ => CatSimple
          | EVar _ => CatSimple
          | EContextItem => CatSimple
          | ERoot => CatSimple
          | ESeq [] => CatVacuous
          | ESeq es =>
              List.foldl (fn (sub, acc) => combineBranches (acc, go spOpt sub, spOpt)) CatVacuous es
          | EFlwor {clauses, ret} =>
              let
                fun checkClause cl =
                  case cl of
                    ForClause bs => List.app (fn b => reqSimp (#expr b) "for clause") bs
                  | LetClause bs => List.app (fn b => reqSimp (#expr b) "let clause") bs
                  | WindowClause {expr, startCond, endCond, ...} =>
                      (reqSimp expr "window source";
                       reqSimp (#whenExpr startCond) "window start condition";
                       case endCond of SOME ec => reqSimp (#whenExpr ec) "window end condition" | NONE => ())
                  | WhereClause w => reqSimp w "where clause"
                  | GroupByClause specs =>
                      List.app (fn s => case #initExpr s of SOME ie => reqSimp ie "group by clause" | NONE => ()) specs
                  | OrderByClause {specs, ...} =>
                      List.app (fn s => reqSimp (#expr s) "order by clause") specs
                  | CountClause _ => ()
                val () = List.app checkClause clauses
              in
                go spOpt ret
              end
          | EQuant {bindings, sat, ...} =>
              (List.app (fn (_, _, b) => reqSimp b "quantified binding") bindings;
               reqSimp sat "quantified satisfies";
               CatSimple)
          | EIf {cond, thenE, elseE} =>
              (reqSimp cond "if condition";
               combineBranches (go spOpt thenE, go spOpt elseE, spOpt))
          | ESwitch {expr, cases, default} =>
              (reqSimp expr "switch target";
               List.app (fn (ops, _) => List.app (fn oE => reqSimp oE "switch case operand") ops) cases;
               List.foldl (fn ((_, r), acc) => combineBranches (acc, go spOpt r, spOpt))
                 (go spOpt default) cases)
          | ETypeswitch {expr, cases, default} =>
              (reqSimp expr "typeswitch target";
               List.foldl (fn (c, acc) => combineBranches (acc, go spOpt (#body c), spOpt))
                 (go spOpt (#body default)) cases)
          | ETryCatch {body, catches} =>
              List.foldl (fn (c, acc) => combineBranches (acc, go spOpt (#body c), spOpt))
                (go spOpt body) catches
          | EValidate {expr, ...} => (reqSimp expr "validate expression"; CatSimple)
          | EOrdered sub => go spOpt sub
          | EUnordered sub => go spOpt sub
          | EBinOp (_, a, b) => (reqSimp a "binary operand"; reqSimp b "binary operand"; CatSimple)
          | EUnary (_, a) => (reqSimp a "unary operand"; CatSimple)
          | ESimpleMap (a, b) => (reqSimp a "simple map lhs"; reqSimp b "simple map rhs"; CatSimple)
          | EPath steps => (List.app (fn s => reqSimp s "path step") steps; CatSimple)
          | EStep {preds, ...} => (List.app (fn p => reqSimp p "predicate") preds; CatSimple)
          | EPostfix (base, ops) =>
              (reqSimp base "postfix base";
               List.app (fn PPred p => reqSimp p "predicate"
                          | PCall args => List.app (fn ArgExpr a => reqSimp a "call argument" | ArgPlaceholder => ()) args
                          | PLookup (LKExpr k) => reqSimp k "lookup key"
                          | PLookup _ => ()) ops;
               CatSimple)
          | EUnaryLookup (LKExpr k) => (reqSimp k "unary lookup key"; CatSimple)
          | EUnaryLookup _ => CatSimple
          | EArrow {base, target, args} =>
              let
                val isPartial = List.exists (fn ArgPlaceholder => true | ArgExpr _ => false) args
              in
                reqSimp base "arrow base";
                (case target of ArrowExpr te => reqSimp te "arrow target" | _ => ());
                List.app (fn ArgExpr a => reqSimp a "arrow argument" | ArgPlaceholder => ()) args;
                if isPartial then CatSimple
                else
                  case target of
                    ArrowQName q =>
                      if isUpdatingFn (q, List.length args + 1) then CatUpdating else CatSimple
                  | _ => CatSimple
              end
          | ECall {name, args} =>
              let
                val isPartial = List.exists (fn ArgPlaceholder => true | ArgExpr _ => false) args
              in
                List.app (fn ArgExpr a => reqSimp a "function argument" | ArgPlaceholder => ()) args;
                if isPartial then CatSimple
                else if isFnErrorCall name then CatVacuous
                else if isUpdatingFn (name, List.length args) then CatUpdating
                else CatSimple
              end
          | ENamedFuncRef _ => CatSimple
          | EInlineFunc {annotations, body, ...} =>
              let
                val bCat = go spOpt body
                val () =
                  if hasUpdatingAnn annotations then
                    requireUpdatingOrVacuous (bCat, "body of %updating inline function", spOpt)
                  else
                    requireSimple (bCat, "body of non-updating inline function", spOpt)
              in
                CatSimple
              end
          | EMapCtor pairs =>
              (List.app (fn (k, v) => (reqSimp k "map key"; reqSimp v "map value")) pairs; CatSimple)
          | EArraySquare es => (List.app (fn a => reqSimp a "array member") es; CatSimple)
          | EArrayCurly a => (reqSimp a "curly array"; CatSimple)
          | EInstanceOf (a, _) => (reqSimp a "instance of"; CatSimple)
          | ETreatAs (a, _) => (reqSimp a "treat as"; CatSimple)
          | ECastableAs (a, _, _) => (reqSimp a "castable as"; CatSimple)
          | ECastAs (a, _, _) => (reqSimp a "cast as"; CatSimple)
          | EDirElem de => (checkDirElem spOpt de; CatSimple)
          | EDirComment _ => CatSimple
          | EDirPI _ => CatSimple
          | ECompCtor cc => (checkCompCtor spOpt cc; CatSimple)
          | EStringCtor parts =>
              (List.app (fn StrCtorInterp (SOME a) => reqSimp a "string constructor" | _ => ()) parts; CatSimple)
          | EFTContains {source, selection, ignore} =>
              (reqSimp source "contains text source";
               checkFTSelection spOpt selection;
               (case ignore of SOME ig => reqSimp ig "without content" | NONE => ());
               CatSimple)
          | EUpdate upd =>
              (case upd of
                 UpdInsert {source, target, ...} =>
                   (reqSimp source "insert source"; reqSimp target "insert target"; CatUpdating)
               | UpdDelete target =>
                   (reqSimp target "delete target"; CatUpdating)
               | UpdReplaceNode {target, replacement} =>
                   (reqSimp target "replace target"; reqSimp replacement "replace replacement"; CatUpdating)
               | UpdReplaceValue {target, replacement} =>
                   (reqSimp target "replace value target"; reqSimp replacement "replace value replacement"; CatUpdating)
               | UpdRename {target, newName} =>
                   (reqSimp target "rename target"; reqSimp newName "rename new name"; CatUpdating)
               | UpdTransform {copies, modify, ret} =>
                   (List.app (fn (_, ce) => reqSimp ce "copy clause") copies;
                    requireUpdatingOrVacuous (go spOpt modify, "modify clause of copy/modify/return", spOpt);
                    reqSimp ret "return clause of copy/modify/return";
                    CatSimple)
               | UpdTransformWith {source, modify} =>
                   (reqSimp source "transform with source";
                    requireUpdatingOrVacuous (go spOpt modify, "modify clause of transform with", spOpt);
                    CatSimple))
        end

      and checkFTRange spOpt r =
        case r of
          FTExactly e => requireSimple (go spOpt e, "full-text range", spOpt)
        | FTAtLeast e => requireSimple (go spOpt e, "full-text range", spOpt)
        | FTAtMost e => requireSimple (go spOpt e, "full-text range", spOpt)
        | FTFromTo (a, b) =>
            (requireSimple (go spOpt a, "full-text range", spOpt);
             requireSimple (go spOpt b, "full-text range", spOpt))

      and checkFTSelection spOpt sel =
        case sel of
          FTOr ss => List.app (checkFTSelection spOpt) ss
        | FTAnd ss => List.app (checkFTSelection spOpt) ss
        | FTMildNot (a, b) => (checkFTSelection spOpt a; checkFTSelection spOpt b)
        | FTNot a => checkFTSelection spOpt a
        | FTPosFilter {inner, filters} =>
            (checkFTSelection spOpt inner;
             List.app (fn FTWindow {size, ...} => requireSimple (go spOpt size, "full-text window size", spOpt)
                        | FTDistance {range, ...} => checkFTRange spOpt range
                        | _ => ()) filters)
        | FTPrimary {body, weight, options} =>
            ((case body of
                FTGroup inner => checkFTSelection spOpt inner
              | FTWords {expr, times, ...} =>
                  (requireSimple (go spOpt expr, "full-text words", spOpt);
                   case times of SOME r => checkFTRange spOpt r | NONE => ()));
             (case weight of SOME w => requireSimple (go spOpt w, "full-text weight", spOpt) | NONE => ());
             List.app (fn FTThesaurus (FTThesaurusUri {levels = SOME r, ...}) => checkFTRange spOpt r
                        | _ => ()) options)

      and checkDirElem spOpt ({attrs, content, ...} : dir_elem) =
        (List.app (fn a =>
           List.app (fn DirAttrExpr ae => requireSimple (go spOpt ae, "attribute value", spOpt)
                      | DirAttrText _ => ()) (#parts a)) attrs;
         List.app (fn DirElem ch => checkDirElem spOpt ch
                    | DirEnclosed ee => requireSimple (go spOpt ee, "enclosed element content", spOpt)
                    | _ => ()) content)

      and checkCompCtor spOpt cc =
        let
          fun chkName (CompNameExpr ne) = requireSimple (go spOpt ne, "computed constructor name", spOpt)
            | chkName _ = ()
        in
          case cc of
            CompDoc e => requireSimple (go spOpt e, "document constructor", spOpt)
          | CompElem {name, content} =>
              (chkName name; case content of SOME e => requireSimple (go spOpt e, "element constructor", spOpt) | NONE => ())
          | CompAttr {name, content} =>
              (chkName name; case content of SOME e => requireSimple (go spOpt e, "attribute constructor", spOpt) | NONE => ())
          | CompNs {prefix, uri} => (chkName prefix; requireSimple (go spOpt uri, "namespace constructor", spOpt))
          | CompText e => requireSimple (go spOpt e, "text constructor", spOpt)
          | CompComment e => requireSimple (go spOpt e, "comment constructor", spOpt)
          | CompPI {target, content} =>
              (chkName target; case content of SOME e => requireSimple (go spOpt e, "PI constructor", spOpt) | NONE => ())
        end
    in
      go NONE e
    end

  fun checkPrologAndBody (isUpdatingFn : XmlName.qname * int -> bool, prolog : prolog_decl list, bodyOpt : expr option) : expr_cat =
    let
      val () =
        List.app (fn d =>
          case d of
            DeclContextItem {value = SOME v, ...} =>
              requireSimple (classifyExpr isUpdatingFn v, "context item declaration", NONE)
          | DeclVar {value = SOME v, ...} =>
              requireSimple (classifyExpr isUpdatingFn v, "variable declaration", NONE)
          | DeclFunc {annotations, body = SOME b, ...} =>
              let val c = classifyExpr isUpdatingFn b
              in
                if hasUpdatingAnn annotations then
                  requireUpdatingOrVacuous (c, "body of %updating function", NONE)
                else
                  requireSimple (c, "body of non-updating function", NONE)
              end
          | _ => ()) prolog
    in
      case bodyOpt of
        SOME b => classifyExpr isUpdatingFn b
      | NONE => CatSimple
    end

  (* ---- Pending Update List (PUL) primitives & validation ---- *)

  datatype upd_prim =
      PInsertBefore of {target : Xdm.node, content : Xdm.node list}
    | PInsertAfter of {target : Xdm.node, content : Xdm.node list}
    | PInsertInto of {target : Xdm.node, content : Xdm.node list}
    | PInsertFirst of {target : Xdm.node, content : Xdm.node list}
    | PInsertLast of {target : Xdm.node, content : Xdm.node list}
    | PInsertAttrs of {target : Xdm.node, attrs : Xdm.node list}
    | PDelete of {target : Xdm.node}
    | PReplaceNode of {target : Xdm.node, replacement : Xdm.node list}
    | PReplaceElemContent of {target : Xdm.node, textOpt : string option}
    | PReplaceValue of {target : Xdm.node, value : string}
    | PRename of {target : Xdm.node, newName : XmlName.qname}

  type pul = upd_prim list

  val emptyPul : pul = []

  fun mergePul (p1 : pul, p2 : pul) : pul = p1 @ p2

  fun primTarget (p : upd_prim) : Xdm.node =
    case p of
      PInsertBefore {target, ...} => target
    | PInsertAfter {target, ...} => target
    | PInsertInto {target, ...} => target
    | PInsertFirst {target, ...} => target
    | PInsertLast {target, ...} => target
    | PInsertAttrs {target, ...} => target
    | PDelete {target} => target
    | PReplaceNode {target, ...} => target
    | PReplaceElemContent {target, ...} => target
    | PReplaceValue {target, ...} => target
    | PRename {target, ...} => target

  fun checkCopiedTargets (allowedTrees : int list, p : pul) : unit =
    List.app (fn pr =>
      let val tid = Xdm.treeId (primTarget pr)
      in
        if List.exists (fn a => a = tid) allowedTrees then ()
        else fail ("XUDY0014", "Update target in transform expression was not created by copy clause", NONE)
      end) p

  fun validatePulConflicts (p : pul) : unit =
    let
      fun step (pr, (renM, repNodeM, repValM)) =
        case pr of
          PRename {target, ...} =>
            if NodeMap.member (renM, target) then
              fail ("XUDY0015", "Multiple rename primitives target the same node", NONE)
            else (NodeMap.insert (renM, target, ()), repNodeM, repValM)
        | PReplaceNode {target, ...} =>
            if NodeMap.member (repNodeM, target) then
              fail ("XUDY0016", "Multiple replace node primitives target the same node", NONE)
            else (renM, NodeMap.insert (repNodeM, target, ()), repValM)
        | PReplaceValue {target, ...} =>
            if NodeMap.member (repValM, target) then
              fail ("XUDY0017", "Multiple replace value of node primitives target the same node", NONE)
            else (renM, repNodeM, NodeMap.insert (repValM, target, ()))
        | PReplaceElemContent {target, ...} =>
            if NodeMap.member (repValM, target) then
              fail ("XUDY0017", "Multiple replace value of node primitives target the same node", NONE)
            else (renM, repNodeM, NodeMap.insert (repValM, target, ()))
        | _ => (renM, repNodeM, repValM)
      val _ = List.foldl step (NodeMap.empty, NodeMap.empty, NodeMap.empty) p
    in
      ()
    end

  (* ---- Functional immutable section 3.2.2 applyUpdates ---- *)

  fun checkUniqueAttrs (attrs : Xdm.node list) : unit =
    let
      fun step (a, seen) =
        let
          val q1 =
            case Xdm.nodeName a of
              SOME q => q
            | NONE => fail ("XUDY0021", "Attribute node has no name", NONE)
        in
          if QNameMap.member (seen, q1) then
            fail ("XUDY0021", "Duplicate attribute '" ^ XmlName.qualifiedName q1 ^ "' after updates", NONE)
          else QNameMap.insert (seen, q1, ())
        end
      val _ = List.foldl step QNameMap.empty attrs
    in
      ()
    end

  fun fixupNamespaces (elemName : XmlName.qname, attrs : Xdm.node list, origNs : (string option * string) list)
      : Xdm.node list * (string option * string) list =
    let
      fun bind (pOpt, uri, env) =
        case List.find (fn (p, _) => p = pOpt) env of
          SOME (_, existing) =>
            if existing = uri then env
            else
              (* Prefix bound to a different URI: check conflict *)
              if pOpt = NONE then (NONE, uri) :: List.filter (fn (p, _) => p <> NONE) env
              else fail ("XUDY0024", "Conflicting namespace binding for prefix '" ^ Option.valOf pOpt ^ "'", NONE)
        | NONE => (pOpt, uri) :: env

      fun freshPrefix (uri : string, env : (string option * string) list) : string =
        case List.find (fn (SOME _, u) => u = uri | _ => false) env of
          SOME (SOME p, _) => p
        | _ =>
            let
              fun tryIdx i =
                let val cand = "ns" ^ Int.toString i
                in
                  if List.exists (fn (SOME p, _) => p = cand | _ => false) env then tryIdx (i + 1)
                  else cand
                end
            in tryIdx 0 end

      val ns0 =
        List.filter (fn (SOME "xml", _) => false | _ => true) origNs

      val ns1 =
        case (#prefix elemName, #uri elemName) of
          (SOME p, SOME u) => bind (SOME p, u, ns0)
        | (NONE, SOME u) => bind (NONE, u, ns0)
        | (NONE, NONE) =>
            if List.exists (fn (NONE, u) => u <> "" | _ => false) ns0 then bind (NONE, "", ns0)
            else ns0
        | (SOME _, NONE) => ns0

      val (fixedAttrsRev, ns2) =
        List.foldl (fn (a, (aAcc, envAcc)) =>
          case Xdm.nodeName a of
            SOME q =>
              (case (#prefix q, #uri q) of
                 (SOME "xml", _) => (a :: aAcc, envAcc)
               | (SOME p, SOME u) => (a :: aAcc, bind (SOME p, u, envAcc))
               | (NONE, SOME u) =>
                   let
                     val p = freshPrefix (u, envAcc)
                     val q' = {uri = SOME u, localName = #localName q, prefix = SOME p}
                     val a' = Xdm.makeAttribute {name = q', value = Xdm.stringValue a}
                   in (a' :: aAcc, bind (SOME p, u, envAcc)) end
               | _ => (a :: aAcc, envAcc))
          | NONE => (a :: aAcc, envAcc)) ([], ns1) attrs
    in
      (List.rev fixedAttrsRev, ns2)
    end

  type node_ops = {
    rename : XmlName.qname option,
    replaceVal : string option,
    replaceElemContent : string option option,
    replaceNode : Xdm.node list option,
    deleted : bool,
    insBeforeRev : Xdm.node list list,
    insAfterRev : Xdm.node list list,
    insFirstRev : Xdm.node list list,
    insIntoRev : Xdm.node list list,
    insLastRev : Xdm.node list list,
    insAttrsRev : Xdm.node list list
  }

  val emptyNodeOps : node_ops = {
    rename = NONE,
    replaceVal = NONE,
    replaceElemContent = NONE,
    replaceNode = NONE,
    deleted = false,
    insBeforeRev = [],
    insAfterRev = [],
    insFirstRev = [],
    insIntoRev = [],
    insLastRev = [],
    insAttrsRev = []
  }

  fun applyUpdates (schemaOpt : Xsd.schema option) (p : pul) (rootNode : Xdm.node) : Xdm.node =
    let
      val () = validatePulConflicts p
      val targetTree = Xdm.treeId rootNode

      fun addPrim (pr : upd_prim, tbl : node_ops NodeMap.map) : node_ops NodeMap.map =
        let
          val tgt = primTarget pr
        in
          if Xdm.treeId tgt <> targetTree then tbl
          else
            let
              val cur = Option.getOpt (NodeMap.find (tbl, tgt), emptyNodeOps)
              val next : node_ops =
                case pr of
                  PRename {newName, ...} =>
                    {rename = SOME newName, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PReplaceValue {value, ...} =>
                    {rename = #rename cur, replaceVal = SOME value, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PReplaceElemContent {textOpt, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = SOME textOpt,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PReplaceNode {replacement, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = SOME replacement, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PDelete _ =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = true, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PInsertBefore {content, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = content :: #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PInsertAfter {content, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = content :: #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PInsertFirst {content, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = content :: #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PInsertInto {content, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = content :: #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PInsertLast {content, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = content :: #insLastRev cur, insAttrsRev = #insAttrsRev cur}
                | PInsertAttrs {attrs, ...} =>
                    {rename = #rename cur, replaceVal = #replaceVal cur, replaceElemContent = #replaceElemContent cur,
                     replaceNode = #replaceNode cur, deleted = #deleted cur, insBeforeRev = #insBeforeRev cur,
                     insAfterRev = #insAfterRev cur, insFirstRev = #insFirstRev cur, insIntoRev = #insIntoRev cur,
                     insLastRev = #insLastRev cur, insAttrsRev = attrs :: #insAttrsRev cur}
            in
              NodeMap.insert (tbl, tgt, next)
            end
        end

      val opsMap = List.foldl addPrim NodeMap.empty p

      fun opsOf n = Option.getOpt (NodeMap.find (opsMap, n), emptyNodeOps)
      fun flattenRev chunks = List.concat (List.rev chunks)
      fun copyAll ns = List.map Xdm.copySubtree ns

      fun ensureAllAttrs (ns : Xdm.node list) : unit =
        List.app (fn nd =>
          if Xdm.nodeKind nd <> Xdm.AttributeNode then
            fail ("XUTY0011", "Expected attribute node in attribute update", NONE)
          else ()) ns

      fun ensureAllContent (ns : Xdm.node list, forDoc : bool) : unit =
        List.app (fn nd =>
          case Xdm.nodeKind nd of
            Xdm.AttributeNode =>
              fail (if forDoc then "XUTY0022" else "XUTY0010", "Attribute node cannot be used as child content", NONE)
          | Xdm.NamespaceNode =>
              fail ("XUTY0010", "Namespace node cannot be used as child content", NONE)
          | _ => ()) ns

      fun rebuildAttr (a : Xdm.node) : Xdm.node list =
        let val ops = opsOf a
        in
          (* XUF 3.0 section 3.2.2: Phase 4 (replaceNode) precedes Phase 5 (delete) *)
          case #replaceNode ops of
            SOME reps => (ensureAllAttrs reps; copyAll reps)
          | NONE =>
              if #deleted ops then []
              else
                let
                  val origName =
                    case Xdm.nodeName a of
                      SOME q => q
                    | NONE => {uri = NONE, localName = "", prefix = NONE}
                  val nm = Option.getOpt (#rename ops, origName)
                  val v = Option.getOpt (#replaceVal ops, Xdm.stringValue a)
                in
                  [Xdm.makeAttribute {name = nm, value = v}]
                end
        end

      fun rebuildChild (c : Xdm.node) : Xdm.node list =
        let
          val ops = opsOf c
          val bef = copyAll (flattenRev (#insBeforeRev ops))
          val aft = copyAll (flattenRev (#insAfterRev ops))
          val mid =
            (* XUF 3.0 section 3.2.2: Phase 4 (replaceNode) precedes Phase 5 (delete) *)
            case #replaceNode ops of
              SOME reps => copyAll reps
            | NONE =>
                if #deleted ops then []
                else [rebuildNode c]
        in
          bef @ mid @ aft
        end

      and rebuildNode (n : Xdm.node) : Xdm.node =
        let val ops = opsOf n
        in
          case Xdm.nodeKind n of
            Xdm.DocumentNode =>
              let
                val kids =
                  copyAll (flattenRev (#insFirstRev ops)) @
                  List.concat (List.map rebuildChild (Xdm.children n)) @
                  copyAll (flattenRev (#insIntoRev ops)) @
                  copyAll (flattenRev (#insLastRev ops))
                val () = ensureAllContent (kids, true)
              in
                Xdm.makeDocument {baseUri = Xdm.baseUri n, children = kids}
              end
          | Xdm.ElementNode =>
              let
                val origName = Option.valOf (Xdm.nodeName n)
                val nm = Option.getOpt (#rename ops, origName)
                val origAttrs = List.concat (List.map rebuildAttr (Xdm.attributes n))
                val addedAttrs = copyAll (flattenRev (#insAttrsRev ops))
                val () = ensureAllAttrs addedAttrs
                val allAttrs0 = origAttrs @ addedAttrs
                val () = checkUniqueAttrs allAttrs0
                val (allAttrs, fixedNs) = fixupNamespaces (nm, allAttrs0, Xdm.namespaces n)
                val kids =
                  case #replaceElemContent ops of
                    SOME NONE => []
                  | SOME (SOME txt) => if txt = "" then [] else [Xdm.makeText txt]
                  | NONE =>
                      copyAll (flattenRev (#insFirstRev ops)) @
                      List.concat (List.map rebuildChild (Xdm.children n)) @
                      copyAll (flattenRev (#insIntoRev ops)) @
                      copyAll (flattenRev (#insLastRev ops))
                val () = ensureAllContent (kids, false)
              in
                Xdm.makeElement {
                  name = nm,
                  attributes = allAttrs,
                  namespaces = fixedNs,
                  children = kids,
                  baseUri = Xdm.baseUri n
                }
              end
          | Xdm.AttributeNode =>
              let
                val origName = Option.valOf (Xdm.nodeName n)
                val nm = Option.getOpt (#rename ops, origName)
                val v = Option.getOpt (#replaceVal ops, Xdm.stringValue n)
              in
                Xdm.makeAttribute {name = nm, value = v}
              end
          | Xdm.TextNode =>
              Xdm.makeText (Option.getOpt (#replaceVal ops, Xdm.stringValue n))
          | Xdm.CommentNode =>
              let
                val v = Option.getOpt (#replaceVal ops, Xdm.stringValue n)
                val () =
                  if String.isSubstring "--" v orelse (size v > 0 andalso String.sub (v, size v - 1) = #"-") then
                    fail ("XQDY0072", "Invalid comment content after replace value", NONE)
                  else ()
              in
                Xdm.makeComment v
              end
          | Xdm.PINode =>
              let
                val origTgt = Option.getOpt (Xdm.piTarget n, "")
                val tgt =
                  case #rename ops of
                    SOME q =>
                      if #uri q <> NONE orelse #prefix q <> NONE orelse not (XmlName.isNCName (#localName q)) orelse Ascii.eqIgnoreCase (#localName q, "xml") then
                        fail ("XQDY0064", "Invalid processing-instruction rename target", NONE)
                      else #localName q
                  | NONE => origTgt
                val v = Option.getOpt (#replaceVal ops, Xdm.stringValue n)
                val () =
                  if String.isSubstring "?>" v then
                    fail ("XQDY0026", "Invalid processing-instruction content containing '?>'", NONE)
                  else ()
              in
                Xdm.makePI {target = tgt, data = v}
              end
          | Xdm.NamespaceNode => Xdm.copySubtree n
        end

      val rebuilt =
        case #replaceNode (opsOf rootNode) of
          SOME [single] => Xdm.copySubtree single
        | SOME _ => fail ("XUDY0009", "Cannot replace root node with multiple or zero nodes", NONE)
        | NONE => rebuildNode rootNode
    in
      case schemaOpt of
        NONE => rebuilt
      | SOME schema =>
          if Xdm.nodeKind rebuilt = Xdm.DocumentNode orelse Xdm.nodeKind rebuilt = Xdm.ElementNode then
            let val res = Xsd.validateNode schema rebuilt
            in
              if #valid res then #psvi res
              else
                let
                  val msg =
                    case #errors res of
                      [] => "Revalidation failed after updates"
                    | e :: _ => "Revalidation failed (" ^ #code e ^ "): " ^ #message e
                in
                  fail ("XQDY0027", msg, NONE)
                end
            end
          else rebuilt
    end
end
