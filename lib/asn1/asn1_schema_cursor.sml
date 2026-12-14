(* Implements: ASN1_SCHEMA_CURSOR *)
structure Asn1SchemaCursor :> ASN1_SCHEMA_CURSOR =
struct
  datatype focus =
      FocusModule of Asn1Schema.module_ast
    | FocusAssignment of Asn1Schema.assignment
    | FocusComponent of Asn1Schema.component
    | FocusChoiceAlt of Asn1Schema.choice_alt

  datatype loc =
      AtModule of int
    | AtAssign of int * int
    | AtMember of int * int * int

  type cursor = {
    doc : Asn1SchemaDoc.doc,
    loc : loc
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

  fun fromDoc d =
    if null (Asn1SchemaDoc.modules d) then NONE
    else SOME {doc = d, loc = AtModule 0}

  fun gotoModule (d, modName) =
    let
      fun lp _ [] = NONE
        | lp i (m :: ms) = if #name m = modName then SOME {doc = d, loc = AtModule i} else lp (i + 1) ms
    in lp 0 (Asn1SchemaDoc.modules d) end

  fun gotoAssignment (d, modName, name) =
    case gotoModule (d, modName) of
        NONE => NONE
      | SOME {loc = AtModule mi, ...} =>
          let
            val m = List.nth (Asn1SchemaDoc.modules d, mi)
            fun lp _ [] = NONE
              | lp ai (a :: rest) =
                  if assignName a = name then SOME {doc = d, loc = AtAssign (mi, ai)}
                  else lp (ai + 1) rest
          in lp 0 (#assignments m) end
      | _ => NONE

  fun toDoc ({doc, ...} : cursor) = doc

  fun focus ({doc, loc} : cursor) =
    let val mods = Asn1SchemaDoc.modules doc
    in
      case loc of
          AtModule mi => FocusModule (List.nth (mods, mi))
        | AtAssign (mi, ai) => FocusAssignment (List.nth (#assignments (List.nth (mods, mi)), ai))
        | AtMember (mi, ai, ci) =>
            let val a = List.nth (#assignments (List.nth (mods, mi)), ai)
            in List.nth (membersOfAssign a, ci) end
    end

  fun rawText (c as {doc, loc}) =
    let
      val src = Asn1SchemaDoc.toString doc
      val (toks, modSpans) = Asn1SchemaCst.locateModules (Asn1Config.der, src)
    in
      case loc of
          AtModule mi =>
            let val ms = List.nth (modSpans, mi)
            in String.substring (src, #headerStart ms, #endEnd ms - #headerStart ms) end
        | AtAssign (mi, ai) =>
            let
              val ms = List.nth (modSpans, mi)
              val a = List.nth (Asn1SchemaCst.locateAssignments (toks, ms), ai)
            in String.substring (src, #startOff a, #endOff a - #startOff a) end
        | AtMember (mi, ai, ci) =>
            let
              val ms = List.nth (modSpans, mi)
              val a = List.nth (Asn1SchemaCst.locateAssignments (toks, ms), ai)
              val (_, _, _, comps) = Asn1SchemaCst.locateComponents (toks, a)
              val cs = List.nth (comps, ci)
            in String.substring (src, #startOff cs, #endOff cs - #startOff cs) end
    end

  fun up ({doc, loc} : cursor) =
    case loc of
        AtModule _ => NONE
      | AtAssign (mi, _) => SOME {doc = doc, loc = AtModule mi}
      | AtMember (mi, ai, _) => SOME {doc = doc, loc = AtAssign (mi, ai)}

  fun firstChild ({doc, loc} : cursor) =
    let val mods = Asn1SchemaDoc.modules doc
    in
      case loc of
          AtModule mi =>
            if null (#assignments (List.nth (mods, mi))) then NONE
            else SOME {doc = doc, loc = AtAssign (mi, 0)}
        | AtAssign (mi, ai) =>
            let val a = List.nth (#assignments (List.nth (mods, mi)), ai)
            in if null (membersOfAssign a) then NONE else SOME {doc = doc, loc = AtMember (mi, ai, 0)} end
        | AtMember _ => NONE
    end

  fun nextSibling ({doc, loc} : cursor) =
    let val mods = Asn1SchemaDoc.modules doc
    in
      case loc of
          AtModule mi => if mi + 1 < length mods then SOME {doc = doc, loc = AtModule (mi + 1)} else NONE
        | AtAssign (mi, ai) =>
            if ai + 1 < length (#assignments (List.nth (mods, mi)))
            then SOME {doc = doc, loc = AtAssign (mi, ai + 1)} else NONE
        | AtMember (mi, ai, ci) =>
            let val a = List.nth (#assignments (List.nth (mods, mi)), ai)
            in if ci + 1 < length (membersOfAssign a) then SOME {doc = doc, loc = AtMember (mi, ai, ci + 1)} else NONE end
    end

  fun prevSibling ({doc, loc} : cursor) =
    case loc of
        AtModule mi => if mi > 0 then SOME {doc = doc, loc = AtModule (mi - 1)} else NONE
      | AtAssign (mi, ai) => if ai > 0 then SOME {doc = doc, loc = AtAssign (mi, ai - 1)} else NONE
      | AtMember (mi, ai, ci) => if ci > 0 then SOME {doc = doc, loc = AtMember (mi, ai, ci - 1)} else NONE

  fun replaceType (c as {doc, loc}, newTy) =
    case loc of
        AtAssign (mi, ai) =>
          let
            val m = List.nth (Asn1SchemaDoc.modules doc, mi)
            val a = List.nth (#assignments m, ai)
            val d' = Asn1SchemaDoc.setType (doc, #name m, assignName a, newTy)
          in {doc = d', loc = loc} end
      | _ => Asn1SchemaCst.fail ("E_CURSOR_TYPE", "replaceType requires focus on a type assignment")

  fun insertComponentAfter (c as {doc, loc}, comp) =
    case loc of
        AtAssign (mi, ai) =>
          let
            val m = List.nth (Asn1SchemaDoc.modules doc, mi)
            val a = List.nth (#assignments m, ai)
            val d' = Asn1SchemaDoc.addField (doc, #name m, assignName a, comp)
          in {doc = d', loc = loc} end
      | AtMember (mi, ai, _) =>
          let
            val m = List.nth (Asn1SchemaDoc.modules doc, mi)
            val a = List.nth (#assignments m, ai)
            val d' = Asn1SchemaDoc.addField (doc, #name m, assignName a, comp)
          in {doc = d', loc = loc} end
      | _ => Asn1SchemaCst.fail ("E_CURSOR_COMP", "insertComponentAfter requires focus on assignment or component")

  fun insertComponentBefore (c, comp) = insertComponentAfter (c, comp)

  fun delete ({doc, loc} : cursor) =
    let val mods = Asn1SchemaDoc.modules doc
    in
      case loc of
          AtModule _ => NONE
        | AtAssign (mi, ai) =>
            let
              val m = List.nth (mods, mi)
              val a = List.nth (#assignments m, ai)
              val d' = Asn1SchemaDoc.removeAssignment (doc, #name m, assignName a)
            in SOME {doc = d', loc = AtModule mi} end
        | AtMember (mi, ai, ci) =>
            let
              val m = List.nth (mods, mi)
              val a = List.nth (#assignments m, ai)
            in
              case List.nth (membersOfAssign a, ci) of
                  FocusComponent comp =>
                    let val d' = Asn1SchemaDoc.removeField (doc, #name m, assignName a, #name comp)
                    in SOME {doc = d', loc = AtAssign (mi, ai)} end
                | FocusChoiceAlt alt =>
                    let val d' = Asn1SchemaDoc.removeField (doc, #name m, assignName a, #name alt)
                    in SOME {doc = d', loc = AtAssign (mi, ai)} end
                | _ => NONE
            end
    end
end
