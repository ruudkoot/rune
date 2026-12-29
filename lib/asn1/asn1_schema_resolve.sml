(* Internal ITU-T X.680-X.683 schema linker, tagger (enforcing section 31.2.7
   always-explicit CHOICE/open-type tagging), constraint normalizer, validator,
   and lib/pretty module emitter. *)
structure Asn1SchemaResolve =
struct
  structure P = Asn1SchemaParse

  type effective_bounds = {
    lower : IntInf.int option,
    upper : IntInf.int option,
    extensible : bool
  }

  type compiled_module = {
    ast : P.module_ast,
    types : P.asn_type StringMap.map,
    params : string list StringMap.map,
    values : Asn1.value StringMap.map,
    classes : P.class_field list StringMap.map,
    objects : (string * (string * P.object_entry) list) StringMap.map,
    objectSets : (string * string list * bool) StringMap.map,
    imports : string StringMap.map (* symbol -> source module name *)
  }

  type schema = {
    modules : compiled_module StringMap.map,
    moduleOrder : string list
  }

  fun schemaFail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Schema, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun limitFail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Limit, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  (* Substitute formal type parameter names with actual types (ITU-T X.683). *)
  fun substType env ty =
    case ty of
        P.TRef {moduleName = NONE, typeName, actualParams = []} =>
          (case StringMap.find (env, typeName) of
               SOME t => t
             | NONE => ty)
      | P.TRef {moduleName, typeName, actualParams} =>
          P.TRef {moduleName = moduleName, typeName = typeName,
                  actualParams = List.map (substType env) actualParams}
      | P.TSequence {components, extensible} =>
          P.TSequence {components = List.map (fn c => {name = #name c, typ = substType env (#typ c),
                                                       optional = #optional c, defaultVal = #defaultVal c,
                                                       extensionGroup = #extensionGroup c}) components,
                       extensible = extensible}
      | P.TSet {components, extensible} =>
          P.TSet {components = List.map (fn c => {name = #name c, typ = substType env (#typ c),
                                                  optional = #optional c, defaultVal = #defaultVal c,
                                                  extensionGroup = #extensionGroup c}) components,
                  extensible = extensible}
      | P.TSequenceOf {elemName, elemType} =>
          P.TSequenceOf {elemName = elemName, elemType = substType env elemType}
      | P.TSetOf {elemName, elemType} =>
          P.TSetOf {elemName = elemName, elemType = substType env elemType}
      | P.TChoice {alternatives, extensible} =>
          P.TChoice {alternatives = List.map (fn a => {name = #name a, typ = substType env (#typ a),
                                                       extensionGroup = #extensionGroup a}) alternatives,
                     extensible = extensible}
      | P.TTagged {tagClass, number, mode, inner} =>
          P.TTagged {tagClass = tagClass, number = number, mode = mode, inner = substType env inner}
      | P.TConstrained {base, constraints} =>
          P.TConstrained {base = substType env base, constraints = constraints}
      | P.TSelection {fieldName, choiceType} =>
          P.TSelection {fieldName = fieldName, choiceType = substType env choiceType}
      | _ => ty

  fun rawLookupMod (mods, modName) = StringMap.find (mods, modName)

  fun resolveTypeTarget (mods, curModName, modOpt, typeName) =
    case modOpt of
        SOME m =>
          (case rawLookupMod (mods, m) of
               SOME cm => Option.map (fn t => (m, t)) (StringMap.find (#types cm, typeName))
             | NONE => NONE)
      | NONE =>
          (case rawLookupMod (mods, curModName) of
               NONE => NONE
             | SOME cm =>
                 (case StringMap.find (#types cm, typeName) of
                      SOME t => SOME (curModName, t)
                    | NONE =>
                        (case StringMap.find (#imports cm, typeName) of
                             SOME srcMod => resolveTypeTarget (mods, srcMod, SOME srcMod, typeName)
                           | NONE => NONE)))

  fun resolveClassTarget (mods, curModName, className, fuel) =
    if fuel <= 0 then NONE
    else
      case rawLookupMod (mods, curModName) of
          NONE => NONE
        | SOME cm =>
            (case StringMap.find (#classes cm, className) of
                 SOME flds => SOME (curModName, flds)
               | NONE =>
                   (case StringMap.find (#imports cm, className) of
                        SOME srcMod => resolveClassTarget (mods, srcMod, className, fuel - 1)
                      | NONE => NONE))

  fun findFixedClassField (mods, curModName, className, fieldName) =
    let
      fun findF [] = NONE
        | findF (P.FixedTypeValueField {name, typ, ...} :: rest) =
            if name = fieldName then SOME typ else findF rest
        | findF (_ :: rest) = findF rest
    in
      case resolveClassTarget (mods, curModName, className, 16) of
          SOME (m2, flds) => Option.map (fn t => (m2, t)) (findF flds)
        | NONE => NONE
    end

  (* Determine whether the underlying resolved type is untagged CHOICE or open type
     (ITU-T X.680 section 31.2.7: tags on these MUST ALWAYS be EXPLICIT). *)
  fun isAlwaysExplicitInner (mods, curModName, ty, fuel) =
    if fuel <= 0 then false
    else
      case ty of
          P.TChoice _ => true
        | P.TAny _ => true
        | P.TOpenType {className, fieldName} =>
            (case findFixedClassField (mods, curModName, className, fieldName) of
                 SOME (m2, fty) => isAlwaysExplicitInner (mods, m2, fty, fuel - 1)
               | NONE => true)
        | P.TConstrained {base, ...} => isAlwaysExplicitInner (mods, curModName, base, fuel - 1)
        | P.TRef {moduleName, typeName, ...} =>
            (case resolveTypeTarget (mods, curModName, moduleName, typeName) of
                 SOME (m2, t2) => isAlwaysExplicitInner (mods, m2, t2, fuel - 1)
               | NONE => false)
        | _ => false

  fun hasManualTag ty =
    case ty of
        P.TTagged _ => true
      | P.TConstrained {base, ...} => hasManualTag base
      | _ => false

  fun resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, ty) =
    let
      val () = budget := !budget - 1
      val () =
        if !budget < 0 then
          limitFail ("E_SCHEMA_EXPANSION", "ASN.1 schema expansion exceeded maxSchemaExpansion")
        else ()
    in
      case ty of
          P.TTagged {tagClass, number, mode, inner} =>
            let
              val inner' = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, inner)
              val forceExp = isAlwaysExplicitInner (mods, curModName, inner', 64)
              val mode' =
                if forceExp then SOME Asn1Tag.Explicit
                else
                  case mode of
                      SOME Asn1Tag.Explicit => SOME Asn1Tag.Explicit
                    | SOME Asn1Tag.Implicit => SOME Asn1Tag.Implicit
                    | NONE =>
                        (case defTags of
                             P.ExplicitTags => SOME Asn1Tag.Explicit
                           | P.ImplicitTags => SOME Asn1Tag.Implicit
                           | P.AutomaticTags => SOME Asn1Tag.Implicit)
            in
              P.TTagged {tagClass = tagClass, number = number, mode = mode', inner = inner'}
            end
        | P.TSequence {components, extensible} =>
            let
              val expanded = expandComponentsOf (cfg, mods, curModName, defTags, extImplied, budget, visiting, components)
              val comps1 =
                List.map (fn c => {
                  name = #name c,
                  typ = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, #typ c),
                  optional = #optional c,
                  defaultVal = #defaultVal c,
                  extensionGroup = #extensionGroup c
                }) expanded
              val rootHasTag =
                List.exists (fn c => not (isSome (#extensionGroup c)) andalso hasManualTag (#typ c)) comps1
              val comps2 =
                if defTags = P.AutomaticTags andalso not rootHasTag then
                  let
                    fun autoTag _ [] = []
                      | autoTag idx (c :: cs) =
                          let
                            val t0 = #typ c
                            val mode = if isAlwaysExplicitInner (mods, curModName, t0, 64)
                                       then Asn1Tag.Explicit else Asn1Tag.Implicit
                            val t' = P.TTagged {tagClass = Asn1Tag.Context, number = IntInf.fromInt idx,
                                                mode = SOME mode, inner = t0}
                          in
                            {name = #name c, typ = t', optional = #optional c,
                             defaultVal = #defaultVal c, extensionGroup = #extensionGroup c}
                            :: autoTag (idx + 1) cs
                          end
                  in autoTag 0 comps1 end
                else comps1
            in
              P.TSequence {components = comps2, extensible = extensible orelse extImplied}
            end
        | P.TSet {components, extensible} =>
            let
              val expanded = expandComponentsOf (cfg, mods, curModName, defTags, extImplied, budget, visiting, components)
              val comps1 =
                List.map (fn c => {
                  name = #name c,
                  typ = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, #typ c),
                  optional = #optional c,
                  defaultVal = #defaultVal c,
                  extensionGroup = #extensionGroup c
                }) expanded
              val rootHasTag =
                List.exists (fn c => not (isSome (#extensionGroup c)) andalso hasManualTag (#typ c)) comps1
              val comps2 =
                if defTags = P.AutomaticTags andalso not rootHasTag then
                  let
                    fun autoTag _ [] = []
                      | autoTag idx (c :: cs) =
                          let
                            val t0 = #typ c
                            val mode = if isAlwaysExplicitInner (mods, curModName, t0, 64)
                                       then Asn1Tag.Explicit else Asn1Tag.Implicit
                            val t' = P.TTagged {tagClass = Asn1Tag.Context, number = IntInf.fromInt idx,
                                                mode = SOME mode, inner = t0}
                          in
                            {name = #name c, typ = t', optional = #optional c,
                             defaultVal = #defaultVal c, extensionGroup = #extensionGroup c}
                            :: autoTag (idx + 1) cs
                          end
                  in autoTag 0 comps1 end
                else comps1
            in
              P.TSet {components = comps2, extensible = extensible orelse extImplied}
            end
        | P.TChoice {alternatives, extensible} =>
            let
              val alts1 =
                List.map (fn a => {
                  name = #name a,
                  typ = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, #typ a),
                  extensionGroup = #extensionGroup a
                }) alternatives
              val rootHasTag =
                List.exists (fn a => not (isSome (#extensionGroup a)) andalso hasManualTag (#typ a)) alts1
              val alts2 =
                if defTags = P.AutomaticTags andalso not rootHasTag then
                  let
                    fun autoTag _ [] = []
                      | autoTag idx (a :: alts) =
                          let
                            val t0 = #typ a
                            val mode = if isAlwaysExplicitInner (mods, curModName, t0, 64)
                                       then Asn1Tag.Explicit else Asn1Tag.Implicit
                            val t' = P.TTagged {tagClass = Asn1Tag.Context, number = IntInf.fromInt idx,
                                                mode = SOME mode, inner = t0}
                          in
                            {name = #name a, typ = t', extensionGroup = #extensionGroup a}
                            :: autoTag (idx + 1) alts
                          end
                  in autoTag 0 alts1 end
                else alts1
            in
              P.TChoice {alternatives = alts2, extensible = extensible orelse extImplied}
            end
        | P.TSequenceOf {elemName, elemType} =>
            P.TSequenceOf {elemName = elemName,
                           elemType = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, elemType)}
        | P.TSetOf {elemName, elemType} =>
            P.TSetOf {elemName = elemName,
                      elemType = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, elemType)}
        | P.TEnumerated {root, extensible, extensions} =>
            P.TEnumerated {root = root, extensible = extensible orelse extImplied, extensions = extensions}
        | P.TConstrained {base, constraints} =>
            P.TConstrained {base = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, base),
                            constraints = constraints}
        | P.TRef {moduleName, typeName, actualParams} =>
            if null actualParams then
              (* Keep non-parameterized TRef intact for recursive types, just resolve moduleName *)
              (case resolveTypeTarget (mods, curModName, moduleName, typeName) of
                   SOME (targetMod, _) => P.TRef {moduleName = SOME targetMod, typeName = typeName, actualParams = []}
                 | NONE => ty)
            else
              (* X.683 parameterized instantiation *)
              let
                val key = getOpt (moduleName, curModName) ^ "." ^ typeName
                val () =
                  if List.exists (fn k => k = key) visiting then
                    schemaFail ("E_PARAM_CYCLE", "cyclic parameterized type instantiation: " ^ key)
                  else ()
              in
                case resolveTypeTarget (mods, curModName, moduleName, typeName) of
                    SOME (targetMod, bodyTy) =>
                      let
                        val targetCm = valOf (rawLookupMod (mods, targetMod))
                        val formals = getOpt (StringMap.find (#params targetCm, typeName), [])
                        val resolvedActuals =
                          List.map (fn a => resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, a)) actualParams
                        fun zipBind ([], _, m) = m
                          | zipBind (_, [], m) = m
                          | zipBind (f :: fs, a :: xs, m) = zipBind (fs, xs, StringMap.insert (m, f, a))
                        val substEnv = zipBind (formals, resolvedActuals, StringMap.empty)
                        val instBody = substType substEnv bodyTy
                      in
                        resolveType (cfg, mods, targetMod, #defaultTags (#ast targetCm),
                                     #extensibilityImplied (#ast targetCm), budget, key :: visiting, instBody)
                      end
                  | NONE => ty
              end
        | P.TSelection {fieldName, choiceType} =>
            let
              val ct = resolveType (cfg, mods, curModName, defTags, extImplied, budget, visiting, choiceType)
              fun unwrapChoice (P.TRef {moduleName, typeName, ...}, f) =
                    if f <= 0 then NONE
                    else
                      (case resolveTypeTarget (mods, curModName, moduleName, typeName) of
                           SOME (_, t2) => unwrapChoice (t2, f - 1)
                         | NONE => NONE)
                | unwrapChoice (P.TChoice {alternatives, ...}, _) = SOME alternatives
                | unwrapChoice (P.TConstrained {base, ...}, f) = unwrapChoice (base, f - 1)
                | unwrapChoice _ = NONE
            in
              case unwrapChoice (ct, 32) of
                  SOME alts =>
                    (case List.find (fn a => #name a = fieldName) alts of
                         SOME a => #typ a
                       | NONE => schemaFail ("E_SELECTION", "unknown CHOICE field '" ^ fieldName ^ "' in selection type"))
                | NONE => P.TSelection {fieldName = fieldName, choiceType = ct}
            end
        | P.TOpenType {className, fieldName} =>
            (* ITU-T X.681: fixed-type value fields like `MY-ATTR.&id` resolve to their fixed type! *)
            (case findFixedClassField (mods, curModName, className, fieldName) of
                 SOME (targetMod, fty) =>
                   resolveType (cfg, mods, targetMod, defTags, extImplied, budget, visiting, fty)
               | NONE => ty)
        | _ => ty
    end

  and expandComponentsOf (cfg, mods, curModName, defTags, extImplied, budget, visiting, comps) =
    let
      fun expandList (seenTypes, xs) =
        let
          val () = budget := !budget - 1
          val () =
            if !budget < 0 then
              limitFail ("E_SCHEMA_EXPANSION", "COMPONENTS OF expansion exceeded maxSchemaExpansion")
            else ()
          fun one (c : P.component) =
            if #name c <> "$COMPONENTS_OF" then [c]
            else
              let
                fun deref (P.TRef {moduleName, typeName, ...}, seen, f) =
                      let val key = getOpt (moduleName, curModName) ^ "." ^ typeName
                      in
                        if f <= 0 orelse List.exists (fn k => k = key) seen then
                          schemaFail ("E_COMP_CYCLE", "cyclic COMPONENTS OF reference: " ^ key)
                        else
                          case resolveTypeTarget (mods, curModName, moduleName, typeName) of
                              SOME (_, t2) => deref (t2, key :: seen, f - 1)
                            | NONE => schemaFail ("E_UNBOUND_TYPE", "unresolved COMPONENTS OF type: " ^ typeName)
                      end
                  | deref (P.TSequence {components, ...}, seen, _) =
                      (seen, List.filter (fn x => not (isSome (#extensionGroup x))) components)
                  | deref (P.TSet {components, ...}, seen, _) =
                      (seen, List.filter (fn x => not (isSome (#extensionGroup x))) components)
                  | deref (P.TConstrained {base, ...}, seen, f) = deref (base, seen, f - 1)
                  | deref _ = schemaFail ("E_COMP_NOT_SEQ", "COMPONENTS OF must reference a SEQUENCE or SET type")
                val (seen', sub) = deref (#typ c, seenTypes, 32)
                val inherited =
                  case #extensionGroup c of
                      NONE => sub
                    | grp =>
                        List.map (fn x => {
                          name = #name x, typ = #typ x, optional = #optional x,
                          defaultVal = #defaultVal x, extensionGroup = grp
                        }) sub
              in
                expandList (seen', inherited)
              end
        in
          List.concat (List.map one xs)
        end
    in
      expandList (visiting, comps)
    end

  (* Detect direct type alias cycles (`A ::= B; B ::= A`, including through tags/constraints)
     without flagging valid recursive SEQUENCE/CHOICE. *)
  fun checkAliasCycle (mods, modName, typeName) =
    let
      fun unwrap (m, ty, seen) =
        case ty of
            P.TRef {moduleName, typeName = t2, actualParams = []} =>
              (case resolveTypeTarget (mods, m, moduleName, t2) of
                   SOME (m2, _) => walk (m2, t2, seen)
                 | NONE => ())
          | P.TTagged {inner, ...} => unwrap (m, inner, seen)
          | P.TConstrained {base, ...} => unwrap (m, base, seen)
          | _ => ()
      and walk (m, tn, seen) =
        let val key = m ^ "." ^ tn
        in
          if List.exists (fn k => k = key) seen then
            schemaFail ("E_TYPE_CYCLE", "cyclic ASN.1 type alias: " ^ key)
          else
            case rawLookupMod (mods, m) of
                NONE => ()
              | SOME cm =>
                  (case StringMap.find (#types cm, tn) of
                       SOME ty => unwrap (m, ty, key :: seen)
                     | NONE => ())
        end
    in
      walk (modName, typeName, [])
    end

  fun compile (cfg, moduleList) : schema =
    let
      val maxExp = getOpt (#maxSchemaExpansion (Asn1Config.limitsOf cfg), 16384)
      val budget = ref maxExp
      (* Pass 1: index raw module definitions *)
      fun indexMod (m : P.module_ast) : compiled_module =
        let
          val imps =
            List.foldl (fn (g : P.import_group, acc) =>
              List.foldl (fn (sym, m2) => StringMap.insert (m2, sym, #fromModule g)) acc (#symbols g))
              StringMap.empty (#imports m)
          fun addAssign (a, (ts, ps, vs, cs, os, oss)) =
            case a of
                P.TypeAssign {name, params, typ, ...} =>
                  (StringMap.insert (ts, name, typ),
                   if null params then ps else StringMap.insert (ps, name, params),
                   vs, cs, os, oss)
              | P.ValueAssign {name, value, ...} =>
                  (ts, ps, StringMap.insert (vs, name, value), cs, os, oss)
              | P.ClassAssign {name, fields, ...} =>
                  (ts, ps, vs, StringMap.insert (cs, name, fields), os, oss)
              | P.ObjectAssign {name, className, bindings, ...} =>
                  (ts, ps, vs, cs, StringMap.insert (os, name, (className, bindings)), oss)
              | P.ObjectSetAssign {name, className, objects, extensible, ...} =>
                  (ts, ps, vs, cs, os, StringMap.insert (oss, name, (className, objects, extensible)))
          val (ts, ps, vs, cs, os, oss) =
            List.foldl addAssign
              (StringMap.empty, StringMap.empty, StringMap.empty,
               StringMap.empty, StringMap.empty, StringMap.empty)
              (#assignments m)
        in
          {ast = m, types = ts, params = ps, values = vs,
           classes = cs, objects = os, objectSets = oss, imports = imps}
        end
      val rawMods =
        List.foldl (fn (m, acc) => StringMap.insert (acc, #name m, indexMod m))
          StringMap.empty moduleList
      val order = List.map #name moduleList
      (* Pass 2: check alias cycles & resolve non-parameterized type definitions *)
      val () =
        List.app (fn mName =>
          case StringMap.find (rawMods, mName) of
              NONE => ()
            | SOME cm =>
                List.app (fn (tName, _) =>
                  if not (isSome (StringMap.find (#params cm, tName))) then
                    checkAliasCycle (rawMods, mName, tName)
                  else ()) (StringMap.toList (#types cm))) order
      val resolvedMods =
        List.foldl (fn (mName, acc) =>
          let
            val cm = valOf (StringMap.find (rawMods, mName))
            val dt = #defaultTags (#ast cm)
            val ei = #extensibilityImplied (#ast cm)
            val ts' =
              List.foldl (fn ((tName, ty), tMap) =>
                if isSome (StringMap.find (#params cm, tName)) then
                  StringMap.insert (tMap, tName, ty)
                else
                  let val rty = resolveType (cfg, rawMods, mName, dt, ei, budget, [], ty)
                  in StringMap.insert (tMap, tName, rty) end)
                StringMap.empty (StringMap.toList (#types cm))
            val cm' : compiled_module = {
              ast = #ast cm, types = ts', params = #params cm, values = #values cm,
              classes = #classes cm, objects = #objects cm,
              objectSets = #objectSets cm, imports = #imports cm
            }
          in
            StringMap.insert (acc, mName, cm')
          end) StringMap.empty order
    in
      {modules = resolvedMods, moduleOrder = order}
    end

  fun moduleNames (s : schema) = #moduleOrder s

  fun typeNames (s : schema, modName) =
    case StringMap.find (#modules s, modName) of
        NONE => []
      | SOME cm => List.map #1 (StringMap.toList (#types cm))

  fun splitQualified name =
    let
      val n = size name
      fun findDot i =
        if i >= n then NONE
        else if String.sub (name, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
          SOME i => (SOME (String.substring (name, 0, i)), String.substring (name, i + 1, n - i - 1))
        | NONE => (NONE, name)
    end

  fun lookupType (s : schema, name) =
    case splitQualified name of
        (SOME m, t) =>
          (case StringMap.find (#modules s, m) of
               SOME cm => StringMap.find (#types cm, t)
             | NONE => NONE)
      | (NONE, t) =>
          let
            fun search [] = NONE
              | search (m :: ms) =
                  (case StringMap.find (#modules s, m) of
                       SOME cm =>
                         (case StringMap.find (#types cm, t) of
                              SOME ty => SOME ty
                            | NONE => search ms)
                     | NONE => search ms)
          in search (#moduleOrder s) end

  fun lookupValue (s : schema, name) =
    case splitQualified name of
        (SOME m, v) =>
          (case StringMap.find (#modules s, m) of
               SOME cm => StringMap.find (#values cm, v)
             | NONE => NONE)
      | (NONE, v) =>
          let
            fun search [] = NONE
              | search (m :: ms) =
                  (case StringMap.find (#modules s, m) of
                       SOME cm =>
                         (case StringMap.find (#values cm, v) of
                              SOME vl => SOME vl
                            | NONE => search ms)
                     | NONE => search ms)
          in search (#moduleOrder s) end

  fun resolveOpenTypeByKey (s : schema, objSetName, keyVal) =
    let
      fun resolveObjVal v =
        case v of
            Asn1.Utf8String refStr =>
              if Ascii.startsWith {prefix = "$REF:", text = refStr} then
                let val nm = String.substring (refStr, 5, size refStr - 5)
                in getOpt (lookupValue (s, nm), v) end
              else v
          | _ => v
      fun lookupObject (cm : compiled_module, onm) =
        case StringMap.find (#objects cm, onm) of
            SOME x => SOME x
          | NONE =>
              (case StringMap.find (#imports cm, onm) of
                   SOME srcMod =>
                     (case StringMap.find (#modules s, srcMod) of
                          SOME cm2 => StringMap.find (#objects cm2, onm)
                        | NONE => NONE)
                 | NONE =>
                     let
                       fun scan [] = NONE
                         | scan (m :: ms) =
                             (case StringMap.find (#modules s, m) of
                                  SOME cm2 =>
                                    (case StringMap.find (#objects cm2, onm) of
                                         SOME x => SOME x
                                       | NONE => scan ms)
                                | NONE => scan ms)
                     in scan (#moduleOrder s) end)
      fun searchMods [] = NONE
        | searchMods (m :: ms) =
            (case StringMap.find (#modules s, m) of
                 NONE => searchMods ms
               | SOME cm =>
                   (case StringMap.find (#objectSets cm, objSetName) of
                        NONE => searchMods ms
                      | SOME (_, objNames, _) =>
                          let
                            fun findObj [] = NONE
                              | findObj (onm :: rest) =
                                  (case lookupObject (cm, onm) of
                                       SOME (_, bindings) =>
                                         let
                                           val matched =
                                             List.exists (fn (_, P.ObjValue v) => Asn1.equal (resolveObjVal v, keyVal)
                                                           | _ => false) bindings
                                         in
                                           if matched then
                                             (case List.find (fn (_, P.ObjType _) => true | _ => false) bindings of
                                                  SOME (_, P.ObjType ty) => SOME ty
                                                | _ => NONE)
                                           else findObj rest
                                         end
                                     | NONE => findObj rest)
                          in findObj objNames end))
    in
      searchMods (#moduleOrder s)
    end

  (* ---- Effective PER / OER Bounds Extraction ---- *)

  val one = IntInf.fromInt 1

  fun resolveEndpointInt (s, ep) =
    case ep of
        P.EpMin => NONE
      | P.EpMax => NONE
      | P.EpValue (Asn1.Integer k) => SOME k
      | P.EpValue (Asn1.Utf8String refStr) =>
          if Ascii.startsWith {prefix = "$REF:", text = refStr} then
            let val nm = String.substring (refStr, 5, size refStr - 5)
            in
              case lookupValue (s, nm) of
                  SOME (Asn1.Integer k) => SOME k
                | _ => NONE
            end
          else NONE
      | _ => NONE

  fun mergeOptMin (SOME a, SOME b) = SOME (if IntInf.< (a, b) then a else b)
    | mergeOptMin _ = NONE

  fun mergeOptMax (SOME a, SOME b) = SOME (if IntInf.> (a, b) then a else b)
    | mergeOptMax _ = NONE

  fun intersectOptLower (SOME a, SOME b) = SOME (if IntInf.> (a, b) then a else b)
    | intersectOptLower (SOME a, NONE) = SOME a
    | intersectOptLower (NONE, SOME b) = SOME b
    | intersectOptLower (NONE, NONE) = NONE

  fun intersectOptUpper (SOME a, SOME b) = SOME (if IntInf.< (a, b) then a else b)
    | intersectOptUpper (SOME a, NONE) = SOME a
    | intersectOptUpper (NONE, SOME b) = SOME b
    | intersectOptUpper (NONE, NONE) = NONE

  fun boundsOfConstraint (s, c) : effective_bounds =
    case c of
        P.CSingleValue (Asn1.Integer k) => {lower = SOME k, upper = SOME k, extensible = false}
      | P.CSingleValue (Asn1.Utf8String refStr) =>
          (case resolveEndpointInt (s, P.EpValue (Asn1.Utf8String refStr)) of
               SOME k => {lower = SOME k, upper = SOME k, extensible = false}
             | NONE => {lower = NONE, upper = NONE, extensible = false})
      | P.CValueRange {low, lowOpen, high, highOpen} =>
          let
            val lo = Option.map (fn k => if lowOpen then IntInf.+ (k, one) else k) (resolveEndpointInt (s, low))
            val hi = Option.map (fn k => if highOpen then IntInf.- (k, one) else k) (resolveEndpointInt (s, high))
          in {lower = lo, upper = hi, extensible = false} end
      | P.CSize inner => boundsOfConstraint (s, inner)
      | P.CExtensible {root, ...} =>
          let val b = boundsOfConstraint (s, root)
          in {lower = #lower b, upper = #upper b, extensible = true} end
      | P.CUnion cs =>
          (case cs of
               [] => {lower = NONE, upper = NONE, extensible = false}
             | first :: rest =>
                 List.foldl (fn (c2, acc) =>
                   let val b2 = boundsOfConstraint (s, c2)
                   in {lower = mergeOptMin (#lower acc, #lower b2),
                       upper = mergeOptMax (#upper acc, #upper b2),
                       extensible = #extensible acc orelse #extensible b2} end)
                   (boundsOfConstraint (s, first)) rest)
      | P.CIntersection cs =>
          List.foldl (fn (c2, acc) =>
            let val b2 = boundsOfConstraint (s, c2)
            in {lower = intersectOptLower (#lower acc, #lower b2),
                upper = intersectOptUpper (#upper acc, #upper b2),
                extensible = #extensible acc orelse #extensible b2} end)
            {lower = NONE, upper = NONE, extensible = false} cs
      | _ => {lower = NONE, upper = NONE, extensible = false}

  fun sizeBoundsOfConstraint (s, c) : effective_bounds =
    case c of
        P.CSize inner => boundsOfConstraint (s, inner)
      | P.CExtensible {root, ...} =>
          let val b = sizeBoundsOfConstraint (s, root)
          in {lower = #lower b, upper = #upper b, extensible = true} end
      | P.CIntersection cs =>
          List.foldl (fn (c2, acc) =>
            let val b2 = sizeBoundsOfConstraint (s, c2)
            in {lower = intersectOptLower (#lower acc, #lower b2),
                upper = intersectOptUpper (#upper acc, #upper b2),
                extensible = #extensible acc orelse #extensible b2} end)
            {lower = NONE, upper = NONE, extensible = false} cs
      | P.CUnion cs =>
          (case List.map (fn c2 => sizeBoundsOfConstraint (s, c2)) cs of
               [] => {lower = NONE, upper = NONE, extensible = false}
             | first :: rest =>
                 List.foldl (fn (b2, acc) =>
                   {lower = mergeOptMin (#lower acc, #lower b2),
                    upper = mergeOptMax (#upper acc, #upper b2),
                    extensible = #extensible acc orelse #extensible b2}) first rest)
      | _ => {lower = NONE, upper = NONE, extensible = false}

  fun intBoundsOfConstraint (s, c) : effective_bounds =
    case c of
        P.CSize _ => {lower = NONE, upper = NONE, extensible = false}
      | P.CFrom _ => {lower = NONE, upper = NONE, extensible = false}
      | P.CTable _ => {lower = NONE, upper = NONE, extensible = false}
      | _ => boundsOfConstraint (s, c)

  fun effectiveBounds (s, ty) : effective_bounds =
    let
      fun walk (P.TConstrained {base, constraints}, isSize, fuel) =
            let
              val b0 = walk (base, isSize, fuel - 1)
              val extract = if isSize then sizeBoundsOfConstraint else intBoundsOfConstraint
              fun applyC (c, acc) =
                let
                  val bc = extract (s, c)
                  val hasBound = isSome (#lower bc) orelse isSome (#upper bc) orelse #extensible bc
                in
                  if hasBound then
                    {lower = intersectOptLower (#lower acc, #lower bc),
                     upper = intersectOptUpper (#upper acc, #upper bc),
                     extensible = #extensible bc}
                  else acc
                end
            in
              List.foldl applyC b0 constraints
            end
        | walk (P.TTagged {inner, ...}, isSize, fuel) =
            if fuel <= 0 then {lower = NONE, upper = NONE, extensible = false}
            else walk (inner, isSize, fuel - 1)
        | walk (P.TRef {moduleName, typeName, ...}, isSize, fuel) =
            if fuel <= 0 then {lower = NONE, upper = NONE, extensible = false}
            else
              let val q = case moduleName of SOME m => m ^ "." ^ typeName | NONE => typeName
              in
                case lookupType (s, q) of
                    SOME t2 => walk (t2, isSize, fuel - 1)
                  | NONE => {lower = NONE, upper = NONE, extensible = false}
              end
        | walk _ = {lower = NONE, upper = NONE, extensible = false}
      fun isIntBase (P.TInteger _) = true
        | isIntBase (P.TConstrained {base, ...}) = isIntBase base
        | isIntBase (P.TTagged {inner, ...}) = isIntBase inner
        | isIntBase (P.TRef {moduleName, typeName, ...}) =
            let val q = case moduleName of SOME m => m ^ "." ^ typeName | NONE => typeName
            in case lookupType (s, q) of SOME t2 => isIntBase t2 | NONE => false end
        | isIntBase _ = false
    in
      walk (ty, not (isIntBase ty), 64)
    end

  (* Extract permitted alphabet code points from FROM constraints (for PER known-multiplier strings). *)
  fun charsOfAlphabetC c : int list option =
    case c of
        P.CSingleValue (Asn1.Utf8String strVal) => SOME (ListSort.sortUnique Int.compare (Utf8.explode strVal))
      | P.CValueRange {low = P.EpValue (Asn1.Utf8String a), lowOpen, high = P.EpValue (Asn1.Utf8String b), highOpen} =>
          (case (Utf8.explode a, Utf8.explode b) of
               ([c1], [c2]) =>
                 let
                   val lo = if lowOpen then c1 + 1 else c1
                   val hi = if highOpen then c2 - 1 else c2
                   fun rng k acc = if k > hi then List.rev acc else rng (k + 1) (k :: acc)
                 in if lo <= hi then SOME (rng lo []) else SOME [] end
             | _ => NONE)
      | P.CUnion cs =>
          let
            fun go [] acc = SOME (ListSort.sortUnique Int.compare acc)
              | go (x :: xs) acc =
                  (case charsOfAlphabetC x of
                       SOME ys => go xs (ys @ acc)
                     | NONE => NONE)
          in go cs [] end
      | P.CIntersection cs =>
          (case List.mapPartial charsOfAlphabetC cs of
               [] => NONE
             | first :: rest =>
                 SOME (List.foldl (fn (ys, acc) =>
                   List.filter (fn x => List.exists (fn y => x = y) ys) acc) first rest))
      | P.CExcept (a, b) =>
          (case (charsOfAlphabetC a, charsOfAlphabetC b) of
               (SOME xs, SOME ys) =>
                 SOME (List.filter (fn x => not (List.exists (fn y => x = y) ys)) xs)
             | _ => NONE)
      | P.CExtensible _ => NONE (* X.691 s10.3.21: extensible FROM is not PER-visible *)
      | _ => NONE

  fun effectivePermittedAlphabet (s, ty) : int list option =
    let
      fun findFromInC c =
        case c of
            P.CFrom inner => charsOfAlphabetC inner
          | P.CIntersection cs =>
              (case List.mapPartial findFromInC cs of
                   [] => NONE
                 | first :: rest =>
                     SOME (List.foldl (fn (ys, acc) =>
                       List.filter (fn x => List.exists (fn y => x = y) ys) acc) first rest))
          | P.CExtensible _ => NONE
          | _ => NONE
      fun findFrom (P.TConstrained {base, constraints}, fuel) =
            if fuel <= 0 then NONE
            else
              let
                val found = List.mapPartial findFromInC constraints
                val baseAlph = findFrom (base, fuel - 1)
                val all = case baseAlph of SOME b => b :: found | NONE => found
              in
                case all of
                    [] => NONE
                  | first :: rest =>
                      SOME (List.foldl (fn (ys, acc) =>
                        List.filter (fn x => List.exists (fn y => x = y) ys) acc) first rest)
              end
        | findFrom (P.TTagged {inner, ...}, fuel) =
            if fuel <= 0 then NONE else findFrom (inner, fuel - 1)
        | findFrom (P.TRef {moduleName, typeName, ...}, fuel) =
            if fuel <= 0 then NONE
            else
              let val q = case moduleName of SOME m => m ^ "." ^ typeName | NONE => typeName
              in case lookupType (s, q) of SOME t2 => findFrom (t2, fuel - 1) | NONE => NONE end
        | findFrom _ = NONE
    in
      findFrom (ty, 64)
    end

  (* ---- Schema Value Validator ---- *)

  fun mkErr (cat, code, msg) : Asn1Pos.error = {
    category = cat, code = code, message = msg, span = Asn1Pos.emptySpan, context = NONE
  }

  fun unwrapTaggedVal (Asn1.Tagged {inner, ...}) = unwrapTaggedVal inner
    | unwrapTaggedVal v = v

  fun stringTagMatches (expectedTag : Asn1Tag.tag, v : Asn1.value) : bool =
    let val num = IntInf.toInt (#number expectedTag) handle Overflow => ~1
    in
      case (num, v) of
          (12, Asn1.Utf8String _) => true
        | (18, Asn1.NumericString _) => true
        | (19, Asn1.PrintableString _) => true
        | (20, Asn1.TeletexString _) => true
        | (21, Asn1.VideotexString _) => true
        | (22, Asn1.IA5String _) => true
        | (25, Asn1.GraphicString _) => true
        | (26, Asn1.VisibleString _) => true
        | (27, Asn1.GeneralString _) => true
        | (28, Asn1.UniversalString _) => true
        | (30, Asn1.BmpString _) => true
        | (7, Asn1.ObjectDescriptor _) => true
        | (8, Asn1.RawTlv _) => true
        | _ => false
    end

  fun validate {schema, typeName, value} =
    case lookupType (schema, typeName) of
        NONE => [mkErr (Asn1Pos.Schema, "E_UNKNOWN_TYPE", "unknown schema type '" ^ typeName ^ "'")]
      | SOME rootTy =>
          let
            fun resolveRefVal v =
              case v of
                  Asn1.Utf8String refStr =>
                    if Ascii.startsWith {prefix = "$REF:", text = refStr} then
                      let val nm = String.substring (refStr, 5, size refStr - 5)
                      in getOpt (lookupValue (schema, nm), v) end
                    else v
                | _ => v

            fun valueSizeOpt v =
              case v of
                  Asn1.OctetString bv => SOME (IntInf.fromInt (Word8Vector.length bv))
                | Asn1.BitString bs => SOME (IntInf.fromInt (Asn1.bitLength bs))
                | Asn1.Sequence xs => SOME (IntInf.fromInt (length xs))
                | Asn1.Set xs => SOME (IntInf.fromInt (length xs))
                | _ =>
                    (case Asn1.toStringVal v of
                         SOME s => SOME (IntInf.fromInt (Utf8.size s))
                       | NONE => NONE)

            fun evalConstraint (c, v0) : bool =
              let val v = unwrapTaggedVal v0
              in
                case c of
                    P.CExtensible _ => true
                  | P.CTable _ => true
                  | P.CContainedSubtype _ => true
                  | P.CPattern _ => true
                  | P.CInnerType _ => true
                  | P.CSingleValue sv =>
                      let val sv' = resolveRefVal sv
                      in
                        case (v, sv') of
                            (Asn1.Integer a, Asn1.Integer b) => a = b
                          | (Asn1.Bool a, Asn1.Bool b) => a = b
                          | _ =>
                              (case (Asn1.toStringVal v, Asn1.toStringVal sv') of
                                   (SOME sa, SOME sb) => sa = sb
                                 | _ => Asn1.equal (v, sv'))
                      end
                  | P.CValueRange {low, lowOpen, high, highOpen} =>
                      (case v of
                           Asn1.Integer k =>
                             let
                               val loOk =
                                 case resolveEndpointInt (schema, low) of
                                     NONE => true
                                   | SOME lo => if lowOpen then IntInf.> (k, lo) else IntInf.>= (k, lo)
                               val hiOk =
                                 case resolveEndpointInt (schema, high) of
                                     NONE => true
                                   | SOME hi => if highOpen then IntInf.< (k, hi) else IntInf.<= (k, hi)
                             in loOk andalso hiOk end
                         | _ => true)
                  | P.CSize inner =>
                      (case valueSizeOpt v of
                           SOME sz => evalConstraint (inner, Asn1.Integer sz)
                         | NONE => true)
                  | P.CFrom inner =>
                      (case (Asn1.toStringVal v, charsOfAlphabetC inner) of
                           (SOME strVal, SOME alph) =>
                             List.all (fn cp => List.exists (fn a => a = cp) alph) (Utf8.explode strVal)
                         | _ => true)
                  | P.CUnion cs => List.exists (fn c' => evalConstraint (c', v)) cs
                  | P.CIntersection cs => List.all (fn c' => evalConstraint (c', v)) cs
                  | P.CExcept (a, b) => evalConstraint (a, v) andalso not (evalConstraint (b, v))
              end

            fun check (ty, v, fuel) =
              if fuel <= 0 then [mkErr (Asn1Pos.Limit, "E_VAL_DEPTH", "validation depth exceeded")]
              else
                case ty of
                    P.TRef {moduleName, typeName = tn, ...} =>
                      let val q = case moduleName of SOME m => m ^ "." ^ tn | NONE => tn
                      in
                        case lookupType (schema, q) of
                            SOME t2 => check (t2, v, fuel - 1)
                          | NONE => [mkErr (Asn1Pos.Schema, "E_UNKNOWN_TYPE", "unresolved type '" ^ q ^ "'")]
                      end
                  | P.TTagged {tagClass, number, mode = _, inner} =>
                      (case v of
                           Asn1.Tagged {tag, inner = iv, ...} =>
                             if #tagClass tag = tagClass andalso #number tag = number then
                               check (inner, iv, fuel - 1)
                             else [mkErr (Asn1Pos.Tag, "E_TAG_MISMATCH", "tag mismatch in tagged value")]
                         | _ =>
                             (* Allow untagged value when validating logical value against schema *)
                             check (inner, v, fuel - 1))
                  | P.TConstrained {base, constraints} =>
                      let
                        val baseErrs = check (base, v, fuel - 1)
                        val cErrs = checkConstraints (constraints, v)
                      in baseErrs @ cErrs end
                  | P.TBoolean =>
                      (case v of Asn1.Bool _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected BOOLEAN")])
                  | P.TInteger _ =>
                      (case v of Asn1.Integer _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected INTEGER")])
                  | P.TEnumerated {root, extensible, extensions} =>
                      (case v of
                           Asn1.Enumerated k =>
                             if extensible orelse List.exists (fn n => #value n = k) (root @ extensions) then []
                             else [mkErr (Asn1Pos.Constraint, "E_ENUM_VAL", "ENUMERATED value not in schema")]
                         | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected ENUMERATED")])
                  | P.TBitString _ =>
                      (case v of Asn1.BitString _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected BIT STRING")])
                  | P.TOctetString =>
                      (case v of Asn1.OctetString _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected OCTET STRING")])
                  | P.TNull =>
                      (case v of Asn1.Null => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected NULL")])
                  | P.TOid =>
                      (case v of Asn1.Oid _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected OBJECT IDENTIFIER")])
                  | P.TRelOid =>
                      (case v of Asn1.RelOid _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected RELATIVE-OID")])
                  | P.TReal =>
                      (case v of Asn1.Real _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected REAL")])
                  | P.TString expectedTag =>
                      if stringTagMatches (expectedTag, v) then []
                      else [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected " ^ Asn1Tag.toString expectedTag)]
                  | P.TUtcTime =>
                      (case v of Asn1.UtcTime _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected UTCTime")])
                  | P.TGeneralizedTime =>
                      (case v of Asn1.GeneralizedTime _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected GeneralizedTime")])
                  | P.TDate =>
                      (case v of Asn1.Date _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected DATE")])
                  | P.TTimeOfDay =>
                      (case v of Asn1.TimeOfDay _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected TIME-OF-DAY")])
                  | P.TDateTime =>
                      (case v of Asn1.DateTime _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected DATE-TIME")])
                  | P.TDuration =>
                      (case v of Asn1.Duration _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected DURATION")])
                  | P.TTime =>
                      (case v of Asn1.Time _ => [] | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected TIME")])
                  | P.TAny _ => []
                  | P.TOpenType _ => []
                  | P.TSequenceOf {elemType, ...} =>
                      (case v of
                           Asn1.Sequence xs => List.concat (List.map (fn x => check (elemType, x, fuel - 1)) xs)
                         | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected SEQUENCE OF")])
                  | P.TSetOf {elemType, ...} =>
                      (case v of
                           Asn1.Set xs => List.concat (List.map (fn x => check (elemType, x, fuel - 1)) xs)
                         | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected SET OF")])
                  | P.TSequence {components, extensible} =>
                      (case v of
                           Asn1.Sequence xs =>
                             let
                               fun isOpt (c : P.component) =
                                 #optional c orelse isSome (#defaultVal c) orelse isSome (#extensionGroup c)
                               fun headMatches (tyH, x, f) =
                                 if f <= 0 then true
                                 else
                                   case tyH of
                                       P.TRef {moduleName, typeName = tn, ...} =>
                                         let val q = case moduleName of SOME m => m ^ "." ^ tn | NONE => tn
                                         in case lookupType (schema, q) of SOME t2 => headMatches (t2, x, f - 1) | NONE => false end
                                     | P.TConstrained {base, ...} => headMatches (base, x, f - 1)
                                     | P.TTagged {tagClass, number, inner, ...} =>
                                         (case x of
                                              Asn1.Tagged {tag, ...} =>
                                                #tagClass tag = tagClass andalso #number tag = number
                                            | _ => headMatches (inner, x, f - 1))
                                     | P.TBoolean => (case x of Asn1.Bool _ => true | _ => false)
                                     | P.TInteger _ => (case x of Asn1.Integer _ => true | _ => false)
                                     | P.TEnumerated _ => (case x of Asn1.Enumerated _ => true | _ => false)
                                     | P.TBitString _ => (case x of Asn1.BitString _ => true | _ => false)
                                     | P.TOctetString => (case x of Asn1.OctetString _ => true | _ => false)
                                     | P.TNull => (case x of Asn1.Null => true | _ => false)
                                     | P.TOid => (case x of Asn1.Oid _ => true | _ => false)
                                     | P.TRelOid => (case x of Asn1.RelOid _ => true | _ => false)
                                     | P.TReal => (case x of Asn1.Real _ => true | _ => false)
                                     | P.TString tg => stringTagMatches (tg, x)
                                     | P.TUtcTime => (case x of Asn1.UtcTime _ => true | _ => false)
                                     | P.TGeneralizedTime => (case x of Asn1.GeneralizedTime _ => true | _ => false)
                                     | P.TDate => (case x of Asn1.Date _ => true | _ => false)
                                     | P.TTimeOfDay => (case x of Asn1.TimeOfDay _ => true | _ => false)
                                     | P.TDateTime => (case x of Asn1.DateTime _ => true | _ => false)
                                     | P.TDuration => (case x of Asn1.Duration _ => true | _ => false)
                                     | P.TTime => (case x of Asn1.Time _ => true | _ => false)
                                     | P.TSequence _ => (case x of Asn1.Sequence _ => true | _ => false)
                                     | P.TSequenceOf _ => (case x of Asn1.Sequence _ => true | _ => false)
                                     | P.TSet _ => (case x of Asn1.Set _ => true | _ => false)
                                     | P.TSetOf _ => (case x of Asn1.Set _ => true | _ => false)
                                     | P.TChoice {alternatives, ...} =>
                                         List.exists (fn a => headMatches (#typ a, x, f - 1)) alternatives
                                     | _ => true
                               fun matchSeq ([], []) = []
                                 | matchSeq ([], _ :: _) =
                                     if extensible then []
                                     else [mkErr (Asn1Pos.Constraint, "E_SEQ_LONG", "SEQUENCE has too many components")]
                                 | matchSeq (c :: cs, []) =
                                     if isOpt c then matchSeq (cs, [])
                                     else mkErr (Asn1Pos.Constraint, "E_SEQ_SHORT",
                                                 "missing required SEQUENCE component '" ^ #name c ^ "'")
                                          :: matchSeq (cs, [])
                                 | matchSeq (c :: cs, x :: xrest) =
                                     if isOpt c andalso not (headMatches (#typ c, x, 32)) then
                                       matchSeq (cs, x :: xrest)
                                     else
                                       check (#typ c, x, fuel - 1) @ matchSeq (cs, xrest)
                             in matchSeq (components, xs) end
                         | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected SEQUENCE")])
                  | P.TSet {components, extensible} =>
                      (case v of
                           Asn1.Set xs =>
                             let
                               fun isOpt (c : P.component) =
                                 #optional c orelse isSome (#defaultVal c) orelse isSome (#extensionGroup c)
                               fun matchSet (remComps, []) =
                                     List.mapPartial (fn c =>
                                       if isOpt c then NONE
                                       else SOME (mkErr (Asn1Pos.Constraint, "E_SET_SHORT",
                                                         "missing required SET component '" ^ #name c ^ "'"))) remComps
                                 | matchSet (remComps, x :: xrest) =
                                     let
                                       fun pick ([], _) = NONE
                                         | pick (c :: cs, seenRev) =
                                             if null (check (#typ c, x, fuel - 1)) then
                                               SOME (List.revAppend (seenRev, cs))
                                             else pick (cs, c :: seenRev)
                                     in
                                       case pick (remComps, []) of
                                           SOME restComps => matchSet (restComps, xrest)
                                         | NONE =>
                                             if extensible then matchSet (remComps, xrest)
                                             else mkErr (Asn1Pos.Constraint, "E_SET_ELEM",
                                                         "SET element matches no remaining schema component")
                                                  :: matchSet (remComps, xrest)
                                     end
                             in matchSet (components, xs) end
                         | _ => [mkErr (Asn1Pos.Constraint, "E_TYPE", "expected SET")])
                  | P.TChoice {alternatives, extensible} =>
                      if List.exists (fn a => null (check (#typ a, v, fuel - 1))) alternatives orelse extensible then []
                      else [mkErr (Asn1Pos.Constraint, "E_CHOICE", "value matches no CHOICE alternative")]
                  | P.TSelection _ => []

            and checkConstraints (cs, v) =
              List.concat (List.map (fn c =>
                if evalConstraint (c, v) then []
                else [mkErr (Asn1Pos.Constraint, "E_CONSTRAINT", "value violates ASN.1 subtype constraint")]) cs)
          in
            check (rootTy, value, 128)
          end

  (* ---- Pretty-Printing `.asn` Modules (`lib/pretty`) ---- *)

  fun kw s = Pretty.annotate (Asn1.Keyword, Pretty.text s)
  fun punc s = Pretty.annotate (Asn1.Punctuation, Pretty.text s)
  fun fld s = Pretty.annotate (Asn1.FieldName, Pretty.text s)
  fun num s = Pretty.annotate (Asn1.NumberRole, Pretty.text s)
  fun tagD s = Pretty.annotate (Asn1.TagRole, Pretty.text s)

  fun formatInt k =
    if IntInf.< (k, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ k)
    else IntInf.toString k

  fun epToDoc ep =
    case ep of
        P.EpMin => kw "MIN"
      | P.EpMax => kw "MAX"
      | P.EpValue v => Asn1.toDoc Asn1Config.defaultEmit v

  fun constraintToDoc c =
    case c of
        P.CSingleValue v => Asn1.toDoc Asn1Config.defaultEmit v
      | P.CValueRange {low, lowOpen, high, highOpen} =>
          Pretty.concat [
            epToDoc low,
            if lowOpen then punc "<" else Pretty.empty,
            punc "..",
            if highOpen then punc "<" else Pretty.empty,
            epToDoc high
          ]
      | P.CSize inner => Pretty.concat [kw "SIZE", punc "(", constraintToDoc inner, punc ")"]
      | P.CFrom inner => Pretty.concat [kw "FROM", punc "(", constraintToDoc inner, punc ")"]
      | P.CContainedSubtype s => Pretty.concat [kw "INCLUDES ", Pretty.text s]
      | P.CPattern pat => Pretty.concat [kw "PATTERN ", Pretty.annotate (Asn1.StringRole, Pretty.text ("\"" ^ pat ^ "\""))]
      | P.CTable {objectSet, relation} =>
          let
            val relD =
              if null relation then Pretty.empty
              else Pretty.concat [punc "{", Pretty.text (String.concatWith ", " (List.map (fn r => "@" ^ r) relation)), punc "}"]
          in Pretty.concat [punc "{", Pretty.text objectSet, punc "}", relD] end
      | P.CUnion cs =>
          let
            fun join [] = []
              | join [x] = [constraintToDoc x]
              | join (x :: xs) = constraintToDoc x :: Pretty.text " | " :: join xs
          in Pretty.concat (join cs) end
      | P.CIntersection cs =>
          let
            fun join [] = []
              | join [x] = [constraintToDoc x]
              | join (x :: xs) = constraintToDoc x :: Pretty.text " ^ " :: join xs
          in Pretty.concat (join cs) end
      | P.CExcept (a, b) => Pretty.concat [constraintToDoc a, kw " EXCEPT ", constraintToDoc b]
      | P.CExtensible {root, extension} =>
          (case extension of
               NONE => Pretty.concat [constraintToDoc root, punc ", ..."]
             | SOME ex => Pretty.concat [constraintToDoc root, punc ", ..., ", constraintToDoc ex])
      | P.CInnerType _ => kw "WITH COMPONENTS { ... }"

  fun namedNumsDoc (emit : Asn1Config.emit_config, items) =
    if null items then Pretty.empty
    else
      let
        val ds = List.map (fn {name, value} =>
          Pretty.concat [fld name, punc "(", num (formatInt value), punc ")"]) items
        fun sep [] = []
          | sep [d] = [d]
          | sep (d :: rest) = d :: punc "," :: Pretty.line :: sep rest
      in
        Pretty.concat [Pretty.text " ", punc "{",
                       Pretty.nest (#indent emit) (Pretty.concat (Pretty.line :: sep ds)),
                       Pretty.line, punc "}"]
      end

  fun tagPrefixDoc (cls, n, modeOpt) =
    let
      val cStr =
        case cls of
            Asn1Tag.Universal => "UNIVERSAL "
          | Asn1Tag.Application => "APPLICATION "
          | Asn1Tag.Context => ""
          | Asn1Tag.Private => "PRIVATE "
      val mStr =
        case modeOpt of
            SOME Asn1Tag.Explicit => " EXPLICIT "
          | SOME Asn1Tag.Implicit => " IMPLICIT "
          | NONE => " "
    in
      Pretty.concat [tagD ("[" ^ cStr ^ IntInf.toString n ^ "]"), kw mStr]
    end

  fun stringTagName (t : Asn1Tag.tag) =
    case IntInf.toInt (#number t) of
        12 => "UTF8String" | 18 => "NumericString" | 19 => "PrintableString"
      | 20 => "TeletexString" | 21 => "VideotexString" | 22 => "IA5String"
      | 25 => "GraphicString" | 26 => "VisibleString" | 27 => "GeneralString"
      | 28 => "UniversalString" | 30 => "BMPString" | 7 => "ObjectDescriptor"
      | _ => "UTF8String"

  fun typeToDoc (emit : Asn1Config.emit_config) ty =
    case ty of
        P.TBoolean => kw "BOOLEAN"
      | P.TInteger {named} => Pretty.concat [kw "INTEGER", namedNumsDoc (emit, named)]
      | P.TEnumerated {root, extensible, extensions} =>
          let
            val rootDs = List.map (fn {name, value} =>
              Pretty.concat [fld name, punc "(", num (formatInt value), punc ")"]) root
            val extDs = List.map (fn {name, value} =>
              Pretty.concat [fld name, punc "(", num (formatInt value), punc ")"]) extensions
            val all = if extensible then rootDs @ [punc "..."] @ extDs else rootDs
            fun sep [] = [] | sep [d] = [d] | sep (d :: ds) = d :: punc "," :: Pretty.line :: sep ds
          in
            Pretty.group (Pretty.concat [kw "ENUMERATED ", punc "{",
              Pretty.nest (#indent emit) (Pretty.concat (Pretty.line :: sep all)),
              Pretty.line, punc "}"])
          end
      | P.TBitString {named} => Pretty.concat [kw "BIT STRING", namedNumsDoc (emit, named)]
      | P.TOctetString => kw "OCTET STRING"
      | P.TNull => kw "NULL"
      | P.TOid => kw "OBJECT IDENTIFIER"
      | P.TRelOid => kw "RELATIVE-OID"
      | P.TReal => kw "REAL"
      | P.TString t => kw (stringTagName t)
      | P.TUtcTime => kw "UTCTime"
      | P.TGeneralizedTime => kw "GeneralizedTime"
      | P.TTime => kw "TIME"
      | P.TDate => kw "DATE"
      | P.TTimeOfDay => kw "TIME-OF-DAY"
      | P.TDateTime => kw "DATE-TIME"
      | P.TDuration => kw "DURATION"
      | P.TAny {definedBy = NONE} => kw "ANY"
      | P.TAny {definedBy = SOME f} => Pretty.concat [kw "ANY DEFINED BY ", fld f]
      | P.TOpenType {className, fieldName} => Pretty.text (className ^ "." ^ fieldName)
      | P.TSequence {components, extensible} =>
          compsBlock (emit, "SEQUENCE", components, extensible)
      | P.TSet {components, extensible} =>
          compsBlock (emit, "SET", components, extensible)
      | P.TSequenceOf {elemName, elemType} =>
          let val nmD = case elemName of SOME s => Pretty.concat [fld s, Pretty.text " "] | NONE => Pretty.empty
          in Pretty.concat [kw "SEQUENCE OF ", nmD, typeToDoc emit elemType] end
      | P.TSetOf {elemName, elemType} =>
          let val nmD = case elemName of SOME s => Pretty.concat [fld s, Pretty.text " "] | NONE => Pretty.empty
          in Pretty.concat [kw "SET OF ", nmD, typeToDoc emit elemType] end
      | P.TChoice {alternatives, extensible} =>
          let
            val rootAlts = List.filter (fn a => not (isSome (#extensionGroup a))) alternatives
            val extAlts = List.filter (fn a => isSome (#extensionGroup a)) alternatives
            fun altD (a : P.choice_alt) = Pretty.concat [fld (#name a), Pretty.text " ", typeToDoc emit (#typ a)]
            val ds = List.map altD rootAlts @ (if extensible then [punc "..."] else []) @ List.map altD extAlts
            fun sep [] = [] | sep [d] = [d] | sep (d :: rest) = d :: punc "," :: Pretty.hardline :: sep rest
          in
            Pretty.concat [kw "CHOICE ", punc "{",
              Pretty.nest (#indent emit) (Pretty.concat (Pretty.hardline :: sep ds)),
              Pretty.hardline, punc "}"]
          end
      | P.TTagged {tagClass, number, mode, inner} =>
          Pretty.concat [tagPrefixDoc (tagClass, number, mode), typeToDoc emit inner]
      | P.TConstrained {base, constraints} =>
          let
            val csD = List.map (fn c => Pretty.concat [Pretty.text " ", punc "(", constraintToDoc c, punc ")"]) constraints
          in Pretty.concat (typeToDoc emit base :: csD) end
      | P.TRef {moduleName, typeName, actualParams} =>
          let
            val baseName = case moduleName of SOME m => m ^ "." ^ typeName | NONE => typeName
            val pD =
              if null actualParams then Pretty.empty
              else
                let
                  fun sep [] = [] | sep [d] = [d] | sep (d :: ds) = d :: punc ", " :: sep ds
                in Pretty.concat ([punc "{"] @ sep (List.map (typeToDoc emit) actualParams) @ [punc "}"]) end
          in Pretty.concat [Pretty.text baseName, pD] end
      | P.TSelection {fieldName, choiceType} =>
          Pretty.concat [fld fieldName, punc " < ", typeToDoc emit choiceType]

  and componentToDoc emit (c : P.component) =
    if #name c = "$COMPONENTS_OF" then
      Pretty.concat [kw "COMPONENTS OF ", typeToDoc emit (#typ c)]
    else
      let
        val suffix =
          case #defaultVal c of
              SOME v => Pretty.concat [kw " DEFAULT ", Asn1.toDoc emit v]
            | NONE => if #optional c then kw " OPTIONAL" else Pretty.empty
      in
        Pretty.concat [fld (#name c), Pretty.text " ", typeToDoc emit (#typ c), suffix]
      end

  and compsBlock (emit, headKw, comps, extensible) =
    if null comps andalso not extensible then Pretty.concat [kw headKw, Pretty.text " ", punc "{}"]
    else
      let
        val rootCs = List.filter (fn c => not (isSome (#extensionGroup c))) comps
        val extCs = List.filter (fn c => isSome (#extensionGroup c)) comps
        val ds = List.map (componentToDoc emit) rootCs
                 @ (if extensible then [punc "..."] else [])
                 @ List.map (componentToDoc emit) extCs
        fun sep [] = [] | sep [d] = [d] | sep (d :: rest) = d :: punc "," :: Pretty.hardline :: sep rest
      in
        Pretty.concat [kw headKw, Pretty.text " ", punc "{",
          Pretty.nest (#indent emit) (Pretty.concat (Pretty.hardline :: sep ds)),
          Pretty.hardline, punc "}"]
      end

  fun assignToDoc emit a =
    case a of
        P.TypeAssign {name, params, typ, ...} =>
          let
            val pD = if null params then Pretty.empty
                     else Pretty.concat [punc "{", Pretty.text (String.concatWith ", " params), punc "}"]
          in
            Pretty.concat [Pretty.text name, pD, punc " ::= ", typeToDoc emit typ]
          end
      | P.ValueAssign {name, typ, value, ...} =>
          Pretty.concat [fld name, Pretty.text " ", typeToDoc emit typ, punc " ::= ", Asn1.toDoc emit value]
      | P.ClassAssign {name, ...} =>
          Pretty.concat [Pretty.text name, punc " ::= ", kw "CLASS", Pretty.text " { ... }"]
      | P.ObjectAssign {name, className, ...} =>
          Pretty.concat [fld name, Pretty.text (" " ^ className), punc " ::= ", Pretty.text "{ ... }"]
      | P.ObjectSetAssign {name, className, objects, extensible, ...} =>
          let val body = String.concatWith " | " objects ^ (if extensible then ", ..." else "")
          in Pretty.concat [Pretty.text (name ^ " " ^ className), punc " ::= { ", Pretty.text body, punc " }"] end

  fun moduleToDoc emit (m : P.module_ast) =
    let
      val oidD = case #oid m of SOME o' => Pretty.concat [Pretty.text " ", Pretty.annotate (Asn1.OidRole, Pretty.text (Asn1Oid.toBraceNotation o'))]
                              | NONE => Pretty.empty
      val tagD' =
        case #defaultTags m of
            P.ExplicitTags => kw " EXPLICIT TAGS"
          | P.ImplicitTags => kw " IMPLICIT TAGS"
          | P.AutomaticTags => kw " AUTOMATIC TAGS"
      val extD = if #extensibilityImplied m then kw " EXTENSIBILITY IMPLIED" else Pretty.empty
      val header = Pretty.concat [
        Pretty.text (#name m), oidD, kw " DEFINITIONS", tagD', extD, punc " ::= ", kw "BEGIN", Pretty.hardline
      ]
      val impD =
        if null (#imports m) then Pretty.empty
        else
          let
            val grps = List.map (fn g : P.import_group =>
              Pretty.concat [
                Pretty.text ("  " ^ String.concatWith ", " (#symbols g) ^ " "),
                kw "FROM ", Pretty.text (#fromModule g), Pretty.hardline
              ]) (#imports m)
          in Pretty.concat ([Pretty.hardline, kw "IMPORTS", Pretty.hardline] @ grps @ [punc ";", Pretty.hardline]) end
      val body =
        List.concat (List.map (fn a => [Pretty.hardline, assignToDoc emit a, Pretty.hardline]) (#assignments m))
    in
      Pretty.concat ([header, impD] @ body @ [Pretty.hardline, kw "END", Pretty.hardline])
    end

  fun formatModule emit m = Pretty.render (#width emit) (moduleToDoc emit m)
end
