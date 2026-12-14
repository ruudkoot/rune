(* XQuery Update Facility 3.0 static classification (XUST0001, XUST0002),
   Pending Update List (PUL) conflict validation (XUDY0014-XUDY0021), and
   deterministic section 3.2.2 functional immutable tree rebuilding
   (docs/plans/lib/xml-part2.md, M9 / D5). *)

structure XQueryUpdate =
struct
  open XQueryAst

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
              (reqSimp base "arrow base";
               (case target of ArrowExpr te => reqSimp te "arrow target" | _ => ());
               List.app (fn ArgExpr a => reqSimp a "arrow argument" | ArgPlaceholder => ()) args;
               case target of
                 ArrowQName q =>
                   if isUpdatingFn (q, List.length args + 1) then CatUpdating else CatSimple
               | _ => CatSimple)
          | ECall {name, args} =>
              (List.app (fn ArgExpr a => reqSimp a "function argument" | ArgPlaceholder => ()) args;
               if isFnErrorCall name then CatVacuous
               else if isUpdatingFn (name, List.length args) then CatUpdating
               else CatSimple)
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
          | EFTContains {source, ignore, ...} =>
              (reqSimp source "contains text source";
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
      fun hasDup (nodes : Xdm.node list) : bool =
        let
          fun loop [] = false
            | loop (x :: xs) = List.exists (fn y => Xdm.sameNode (x, y)) xs orelse loop xs
        in loop nodes end

      val renames = List.mapPartial (fn PRename {target, ...} => SOME target | _ => NONE) p
      val repNodes = List.mapPartial (fn PReplaceNode {target, ...} => SOME target | _ => NONE) p
      val repVals = List.mapPartial (fn PReplaceValue {target, ...} => SOME target
                                      | PReplaceElemContent {target, ...} => SOME target
                                      | _ => NONE) p
    in
      if hasDup renames then
        fail ("XUDY0015", "Multiple rename primitives target the same node", NONE)
      else if hasDup repNodes then
        fail ("XUDY0016", "Multiple replace node primitives target the same node", NONE)
      else if hasDup repVals then
        fail ("XUDY0017", "Multiple replace value of node primitives target the same node", NONE)
      else ()
    end

  (* ---- Functional immutable section 3.2.2 applyUpdates ---- *)

  fun checkUniqueAttrs (attrs : Xdm.node list) : unit =
    let
      fun loop [] = ()
        | loop (a :: rest) =
            let
              val q1 =
                case Xdm.nodeName a of
                  SOME q => q
                | NONE => fail ("XUDY0021", "Attribute node has no name", NONE)
              val dup =
                List.exists (fn b =>
                  case Xdm.nodeName b of
                    SOME q2 => XmlName.equalExpanded (q1, q2)
                  | NONE => false) rest
            in
              if dup then
                fail ("XUDY0021", "Duplicate attribute '" ^ XmlName.qualifiedName q1 ^ "' after updates", NONE)
              else loop rest
            end
    in
      loop attrs
    end

  fun fixupNamespaces (elemName : XmlName.qname, attrs : Xdm.node list, origNs : (string option * string) list) : (string option * string) list =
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

      val ns2 =
        List.foldl (fn (a, acc) =>
          case Xdm.nodeName a of
            SOME q =>
              (case (#prefix q, #uri q) of
                 (SOME "xml", _) => acc
               | (SOME p, SOME u) => bind (SOME p, u, acc)
               | _ => acc)
          | NONE => acc) ns1 attrs
    in
      ns2
    end

  fun applyUpdates (schemaOpt : Xsd.schema option) (p : pul) (rootNode : Xdm.node) : Xdm.node =
    let
      val () = validatePulConflicts p
      val targetTree = Xdm.treeId rootNode
      val rel = List.filter (fn pr => Xdm.treeId (primTarget pr) = targetTree) p

      fun findRename n =
        case List.find (fn PRename {target, ...} => Xdm.sameNode (target, n) | _ => false) rel of
          SOME (PRename {newName, ...}) => SOME newName
        | _ => NONE

      fun findReplaceVal n =
        case List.find (fn PReplaceValue {target, ...} => Xdm.sameNode (target, n) | _ => false) rel of
          SOME (PReplaceValue {value, ...}) => SOME value
        | _ => NONE

      fun findReplaceElemContent n =
        case List.find (fn PReplaceElemContent {target, ...} => Xdm.sameNode (target, n) | _ => false) rel of
          SOME (PReplaceElemContent {textOpt, ...}) => SOME textOpt
        | _ => NONE

      fun findReplaceNode n =
        case List.find (fn PReplaceNode {target, ...} => Xdm.sameNode (target, n) | _ => false) rel of
          SOME (PReplaceNode {replacement, ...}) => SOME replacement
        | _ => NONE

      fun isDeleted n =
        List.exists (fn PDelete {target} => Xdm.sameNode (target, n) | _ => false) rel

      fun collectNodes pred =
        List.concat (List.mapPartial pred rel)

      fun insertsBefore n =
        collectNodes (fn PInsertBefore {target, content} => if Xdm.sameNode (target, n) then SOME content else NONE | _ => NONE)

      fun insertsAfter n =
        collectNodes (fn PInsertAfter {target, content} => if Xdm.sameNode (target, n) then SOME content else NONE | _ => NONE)

      fun insertsFirst n =
        collectNodes (fn PInsertFirst {target, content} => if Xdm.sameNode (target, n) then SOME content else NONE | _ => NONE)

      fun insertsInto n =
        collectNodes (fn PInsertInto {target, content} => if Xdm.sameNode (target, n) then SOME content else NONE | _ => NONE)

      fun insertsLast n =
        collectNodes (fn PInsertLast {target, content} => if Xdm.sameNode (target, n) then SOME content else NONE | _ => NONE)

      fun insertsAttrs n =
        collectNodes (fn PInsertAttrs {target, attrs} => if Xdm.sameNode (target, n) then SOME attrs else NONE | _ => NONE)

      fun copyAll ns = List.map Xdm.copySubtree ns

      fun rebuildAttr (a : Xdm.node) : Xdm.node list =
        if isDeleted a then []
        else
          case findReplaceNode a of
            SOME reps => copyAll reps
          | NONE =>
              let
                val origName =
                  case Xdm.nodeName a of
                    SOME q => q
                  | NONE => {uri = NONE, localName = "", prefix = NONE}
                val nm = Option.getOpt (findRename a, origName)
                val v = Option.getOpt (findReplaceVal a, Xdm.stringValue a)
              in
                [Xdm.makeAttribute {name = nm, value = v}]
              end

      fun rebuildChild (c : Xdm.node) : Xdm.node list =
        let
          val bef = copyAll (insertsBefore c)
          val aft = copyAll (insertsAfter c)
          val mid =
            if isDeleted c then []
            else
              case findReplaceNode c of
                SOME reps => copyAll reps
              | NONE => [rebuildNode c]
        in
          bef @ mid @ aft
        end

      and rebuildNode (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            let
              val kids =
                copyAll (insertsFirst n) @
                List.concat (List.map rebuildChild (Xdm.children n)) @
                copyAll (insertsInto n) @
                copyAll (insertsLast n)
            in
              Xdm.makeDocument {baseUri = Xdm.baseUri n, children = kids}
            end
        | Xdm.ElementNode =>
            let
              val origName = Option.valOf (Xdm.nodeName n)
              val nm = Option.getOpt (findRename n, origName)
              val origAttrs = List.concat (List.map rebuildAttr (Xdm.attributes n))
              val addedAttrs = copyAll (insertsAttrs n)
              val allAttrs = origAttrs @ addedAttrs
              val () = checkUniqueAttrs allAttrs
              val fixedNs = fixupNamespaces (nm, allAttrs, Xdm.namespaces n)
              val kids =
                case findReplaceElemContent n of
                  SOME NONE => []
                | SOME (SOME txt) => if txt = "" then [] else [Xdm.makeText txt]
                | NONE =>
                    copyAll (insertsFirst n) @
                    List.concat (List.map rebuildChild (Xdm.children n)) @
                    copyAll (insertsInto n) @
                    copyAll (insertsLast n)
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
              val nm = Option.getOpt (findRename n, origName)
              val v = Option.getOpt (findReplaceVal n, Xdm.stringValue n)
            in
              Xdm.makeAttribute {name = nm, value = v}
            end
        | Xdm.TextNode =>
            Xdm.makeText (Option.getOpt (findReplaceVal n, Xdm.stringValue n))
        | Xdm.CommentNode =>
            let
              val v = Option.getOpt (findReplaceVal n, Xdm.stringValue n)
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
              val tgt = case findRename n of SOME q => #localName q | NONE => origTgt
              val v = Option.getOpt (findReplaceVal n, Xdm.stringValue n)
              val () =
                if String.isSubstring "?>" v then
                  fail ("XQDY0026", "Invalid processing-instruction content containing '?>'", NONE)
                else ()
            in
              Xdm.makePI {target = tgt, data = v}
            end
        | Xdm.NamespaceNode => Xdm.copySubtree n

      val rebuilt =
        case findReplaceNode rootNode of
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
