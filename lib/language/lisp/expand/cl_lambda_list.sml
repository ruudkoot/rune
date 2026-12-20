(* Parser and destructuring compiler for all 10 ANSI Common Lisp section 3.4
   lambda-list kinds.

   Implements: CL_LAMBDA_LIST *)
structure ClLambdaList :> CL_LAMBDA_LIST =
struct
  structure S = ClSource
  structure R = ClReader
  structure P = ClPackage
  structure C = ClCore

  datatype kind =
      Ordinary
    | GenericFunction
    | Specialized
    | Macro
    | Destructuring
    | Boa
    | Defsetf
    | Deftype
    | DefineModifyMacro
    | DefineMethodCombination

  exception LambdaListError of S.span * string

  datatype pattern =
      PatVar of ClSym.sym * S.span
    | PatTree of parsed

  and parsed = Parsed of {
    kind : kind,
    whole : (pattern * S.span) option,
    env : (ClSym.sym * S.span) option,
    req : {
      pat : pattern,
      specializer : R.spanned option,
      span : S.span
    } list,
    opt : {
      pat : pattern,
      init : R.spanned option,
      suppliedP : (ClSym.sym * S.span) option,
      span : S.span
    } list,
    rest : (pattern * bool * S.span) option,
    dottedRest : bool,
    key : {
      key : ClSym.sym,
      pat : pattern,
      init : R.spanned option,
      suppliedP : (ClSym.sym * S.span) option,
      span : S.span
    } list,
    hasKey : bool,
    allowOtherKeys : bool,
    aux : {
      var : ClSym.sym,
      init : R.spanned option,
      span : S.span
    } list,
    span : S.span
  }

  type req_param = {
    pat : pattern,
    specializer : R.spanned option,
    span : S.span
  }

  type opt_param = {
    pat : pattern,
    init : R.spanned option,
    suppliedP : (ClSym.sym * S.span) option,
    span : S.span
  }

  type key_param = {
    key : ClSym.sym,
    pat : pattern,
    init : R.spanned option,
    suppliedP : (ClSym.sym * S.span) option,
    span : S.span
  }

  type aux_param = {
    var : ClSym.sym,
    init : R.spanned option,
    span : S.span
  }

  type 'env compile_hooks = {
    pkgReg : P.registry,
    freshStamp : unit -> int,
    compileInit : 'env * R.spanned -> C.cl_exp,
    bindSym : 'env * ClSym.sym * int * S.span -> 'env * bool,
    symRef : ClSym.sym -> C.sym_ref,
    span : S.span
  }

  fun kindName (k : kind) : string =
    case k of
      Ordinary => "ordinary"
    | GenericFunction => "generic-function"
    | Specialized => "specialized"
    | Macro => "macro"
    | Destructuring => "destructuring"
    | Boa => "boa"
    | Defsetf => "defsetf"
    | Deftype => "deftype"
    | DefineModifyMacro => "define-modify-macro"
    | DefineMethodCombination => "define-method-combination"

  fun fail (sp : S.span, msg : string) : 'a =
    raise LambdaListError (sp, msg)

  fun isClSymNamed (s : ClSym.sym, target : string) : bool =
    ClSym.homePkgId s = SOME ClSym.clPkgId andalso ClSym.name s = target

  fun isLambdaListKeyword (s : ClSym.sym) : bool =
    ClSym.homePkgId s = SOME ClSym.clPkgId andalso
    (case ClSym.name s of
       "&OPTIONAL" => true
     | "&REST" => true
     | "&BODY" => true
     | "&KEY" => true
     | "&ALLOW-OTHER-KEYS" => true
     | "&AUX" => true
     | "&WHOLE" => true
     | "&ENVIRONMENT" => true
     | _ => false)

  fun kwKind (s : ClSym.sym) : string option =
    if isLambdaListKeyword s then SOME (ClSym.name s) else NONE

  fun datumSymOpt (R.Spanned (n, _)) : ClSym.sym option =
    case n of
      R.SAtom R.ANil => SOME ClSym.nilSym
    | R.SAtom R.AT => SOME ClSym.tSym
    | R.SAtom (R.ASym s) => SOME s
    | _ => NONE

  fun validateBindableSym (sp : S.span, s : ClSym.sym) : ClSym.sym =
    if ClSym.isNil s then
      fail (sp, "Cannot bind constant symbol NIL as a lambda-list parameter")
    else if ClSym.isT s then
      fail (sp, "Cannot bind constant symbol T as a lambda-list parameter")
    else if ClSym.isKeyword s then
      fail (sp, "Cannot bind keyword :" ^ ClSym.name s ^ " as a lambda-list parameter")
    else if ClSym.isConstant s then
      fail (sp, "Cannot bind constant symbol " ^ ClSym.name s ^ " as a lambda-list parameter")
    else if isLambdaListKeyword s then
      fail (sp, "Unexpected lambda-list keyword " ^ ClSym.name s ^ " in variable position")
    else
      s

  fun isConsOrNil (R.Spanned (n, _)) : bool =
    case n of
      R.SCons _ => true
    | R.SAtom R.ANil => true
    | R.SAtom (R.ASym s) => ClSym.isNil s
    | _ => false

  fun unpackList (form : R.spanned) : R.spanned list * R.spanned option =
    let
      fun loop (cur as R.Spanned (n, _), acc) =
        case n of
          R.SAtom R.ANil => (List.rev acc, NONE)
        | R.SAtom (R.ASym s) =>
            if ClSym.isNil s then (List.rev acc, NONE)
            else (List.rev acc, SOME cur)
        | R.SCons (a, d) => loop (d, a :: acc)
        | _ => (List.rev acc, SOME cur)
    in
      loop (form, [])
    end

  fun unpackProperList (sp : S.span, what : string, form : R.spanned) : R.spanned list =
    case unpackList form of
      (elems, NONE) => elems
    | (_, SOME _) => fail (sp, what ^ " must be a proper list")

  fun allowDestructuring (k : kind) : bool =
    case k of
      Macro => true
    | Destructuring => true
    | Deftype => true
    | _ => false

  fun allowWhole (k : kind, isNested : bool) : bool =
    if isNested then allowDestructuring k
    else
      case k of
        Macro => true
      | Destructuring => true
      | Deftype => true
      | DefineMethodCombination => true
      | _ => false

  fun allowEnv (k : kind, isNested : bool) : bool =
    if isNested then false
    else
      case k of
        Macro => true
      | Defsetf => true
      | Deftype => true
      | _ => false

  fun allowBody (k : kind) : bool = allowDestructuring k

  fun allowKey (k : kind) : bool =
    case k of
      DefineModifyMacro => false
    | _ => true

  fun allowAux (k : kind) : bool =
    case k of
      GenericFunction => false
    | Defsetf => false
    | DefineModifyMacro => false
    | _ => true

  fun allowOptKeyInit (k : kind) : bool =
    case k of
      GenericFunction => false
    | _ => true

  fun allowSpec (k : kind, isNested : bool) : bool =
    (not isNested) andalso k = Specialized

  fun internKw (reg : P.registry, s : ClSym.sym) : ClSym.sym =
    #1 (P.intern (reg, ClSym.name s, P.keywordPackage reg))

  datatype section =
      SecReq
    | SecOpt
    | SecRest
    | SecKey
    | SecAllowOther
    | SecAux
    | SecEnd

  fun parseInternal (k : kind, reg : P.registry, isNested : bool, form : R.spanned) : parsed =
    let
      val listSpan = R.spanOf form
      val () =
        if isConsOrNil form then ()
        else fail (listSpan, "Expected " ^ kindName k ^ " lambda list")
      val (items, dottedOpt) = unpackList form
      val () =
        case dottedOpt of
          NONE => ()
        | SOME tailForm =>
            if allowDestructuring k then ()
            else fail (R.spanOf tailForm, "Dotted lambda list is not allowed in " ^ kindName k ^ " lambda list")

      fun parsePattern (patForm : R.spanned) : pattern =
        let val psp = R.spanOf patForm in
          case datumSymOpt patForm of
            SOME s =>
              if ClSym.isNil s andalso allowDestructuring k then
                PatTree (parseInternal (k, reg, true, patForm))
              else
                PatVar (validateBindableSym (psp, s), psp)
          | NONE =>
              if isConsOrNil patForm then
                if allowDestructuring k then
                  PatTree (parseInternal (k, reg, true, patForm))
                else
                  fail (psp, "Nested destructuring pattern is not allowed in " ^ kindName k ^ " lambda list")
              else
                fail (psp, "Invalid parameter pattern in " ^ kindName k ^ " lambda list")
        end

      fun parseVarSym (symForm : R.spanned) : ClSym.sym * S.span =
        let val sp = R.spanOf symForm in
          case datumSymOpt symForm of
            SOME s => (validateBindableSym (sp, s), sp)
          | NONE => fail (sp, "Expected parameter symbol")
        end

      fun parseReqItem (item : R.spanned) : req_param =
        let val isp = R.spanOf item in
          if allowSpec (k, isNested) andalso isConsOrNil item then
            case unpackProperList (isp, "specialized parameter", item) of
              [vForm] =>
                let val (vSym, vSp) = parseVarSym vForm in
                  {pat = PatVar (vSym, vSp), specializer = NONE, span = isp}
                end
            | [vForm, specForm] =>
                let
                  val (vSym, vSp) = parseVarSym vForm
                  val sps = R.spanOf specForm
                  val () =
                    case R.nodeOf specForm of
                      R.SAtom (R.ASym _) => ()
                    | R.SAtom R.AT => ()
                    | R.SCons _ =>
                        (case unpackProperList (sps, "specializer", specForm) of
                           [head, _] =>
                             (case datumSymOpt head of
                                SOME hs =>
                                  if isClSymNamed (hs, "EQL") then ()
                                  else fail (sps, "Invalid specializer form; expected symbol or (EQL form)")
                              | NONE => fail (sps, "Invalid specializer form"))
                         | _ => fail (sps, "Invalid specializer form; expected symbol or (EQL form)"))
                    | _ => fail (sps, "Invalid specializer; expected class symbol or (EQL form)")
                in
                  {pat = PatVar (vSym, vSp), specializer = SOME specForm, span = isp}
                end
            | _ => fail (isp, "Malformed specialized parameter; expected var or (var specializer)")
          else
            {pat = parsePattern item, specializer = NONE, span = isp}
        end

      fun parseOptItem (item : R.spanned) : opt_param =
        let val isp = R.spanOf item in
          case datumSymOpt item of
            SOME s =>
              {pat = PatVar (validateBindableSym (isp, s), isp), init = NONE, suppliedP = NONE, span = isp}
          | NONE =>
              if isConsOrNil item then
                case unpackProperList (isp, "&optional parameter", item) of
                  [patForm] =>
                    {pat = parsePattern patForm, init = NONE, suppliedP = NONE, span = isp}
                | [patForm, initForm] =>
                    if allowOptKeyInit k then
                      {pat = parsePattern patForm, init = SOME initForm, suppliedP = NONE, span = isp}
                    else
                      fail (isp, "Init-form is not allowed in " ^ kindName k ^ " &optional parameter")
                | [patForm, initForm, spForm] =>
                    if allowOptKeyInit k then
                      {pat = parsePattern patForm, init = SOME initForm, suppliedP = SOME (parseVarSym spForm), span = isp}
                    else
                      fail (isp, "Init-form/supplied-p is not allowed in " ^ kindName k ^ " &optional parameter")
                | _ => fail (isp, "Malformed &optional parameter")
              else
                fail (isp, "Invalid &optional parameter")
        end

      fun parseKeyNameAndPat (specForm : R.spanned) : ClSym.sym * pattern =
        let val sp = R.spanOf specForm in
          case datumSymOpt specForm of
            SOME s =>
              let val vs = validateBindableSym (sp, s) in
                (internKw (reg, vs), PatVar (vs, sp))
              end
          | NONE =>
              if isConsOrNil specForm then
                case unpackProperList (sp, "&key variable specifier", specForm) of
                  [kwForm, patForm] =>
                    let
                      val kwSym =
                        case datumSymOpt kwForm of
                          SOME ks => ks
                        | NONE => fail (R.spanOf kwForm, "&key keyword-name must be a symbol")
                    in
                      (kwSym, parsePattern patForm)
                    end
                | _ => fail (sp, "Malformed &key variable specifier; expected var or (keyword-name var)")
              else
                fail (sp, "Invalid &key variable specifier")
        end

      fun parseKeyItem (item : R.spanned) : key_param =
        let val isp = R.spanOf item in
          case datumSymOpt item of
            SOME s =>
              let val vs = validateBindableSym (isp, s) in
                {key = internKw (reg, vs), pat = PatVar (vs, isp), init = NONE, suppliedP = NONE, span = isp}
              end
          | NONE =>
              if isConsOrNil item then
                case unpackProperList (isp, "&key parameter", item) of
                  [specForm] =>
                    let val (kw, pat) = parseKeyNameAndPat specForm in
                      {key = kw, pat = pat, init = NONE, suppliedP = NONE, span = isp}
                    end
                | [specForm, initForm] =>
                    if allowOptKeyInit k then
                      let val (kw, pat) = parseKeyNameAndPat specForm in
                        {key = kw, pat = pat, init = SOME initForm, suppliedP = NONE, span = isp}
                      end
                    else
                      fail (isp, "Init-form is not allowed in " ^ kindName k ^ " &key parameter")
                | [specForm, initForm, spForm] =>
                    if allowOptKeyInit k then
                      let val (kw, pat) = parseKeyNameAndPat specForm in
                        {key = kw, pat = pat, init = SOME initForm, suppliedP = SOME (parseVarSym spForm), span = isp}
                      end
                    else
                      fail (isp, "Init-form/supplied-p is not allowed in " ^ kindName k ^ " &key parameter")
                | _ => fail (isp, "Malformed &key parameter")
              else
                fail (isp, "Invalid &key parameter")
        end

      fun parseAuxItem (item : R.spanned) : aux_param =
        let val isp = R.spanOf item in
          case datumSymOpt item of
            SOME s =>
              {var = validateBindableSym (isp, s), init = NONE, span = isp}
          | NONE =>
              if isConsOrNil item then
                case unpackProperList (isp, "&aux binding", item) of
                  [vForm] =>
                    let val (vs, _) = parseVarSym vForm in
                      {var = vs, init = NONE, span = isp}
                    end
                | [vForm, initForm] =>
                    let val (vs, _) = parseVarSym vForm in
                      {var = vs, init = SOME initForm, span = isp}
                    end
                | _ => fail (isp, "Malformed &aux binding")
              else
                fail (isp, "Invalid &aux binding")
        end

      fun sectionOrder SecReq = 0
        | sectionOrder SecOpt = 1
        | sectionOrder SecRest = 2
        | sectionOrder SecKey = 3
        | sectionOrder SecAllowOther = 4
        | sectionOrder SecAux = 5
        | sectionOrder SecEnd = 6

      (* State accumulated while scanning lambda-list items *)
      val wholeRef : (pattern * S.span) option ref = ref NONE
      val envRef : (ClSym.sym * S.span) option ref = ref NONE
      val reqRef : req_param list ref = ref []
      val optRef : opt_param list ref = ref []
      val restRef : (pattern * bool * S.span) option ref = ref NONE
      val keyRef : key_param list ref = ref []
      val hasKeyRef : bool ref = ref false
      val allowOtherRef : bool ref = ref false
      val auxRef : aux_param list ref = ref []
      val curSec : section ref = ref SecReq

      fun checkAtEndForDefsetf (restItems : R.spanned list) : unit =
        if k = Defsetf then () (* Defsetf allows &environment at end or standard section boundary *)
        else ignore restItems

      fun advanceSection (nextSec : section, sp : S.span, kwName : string) : unit =
        let
          val curOrd = sectionOrder (!curSec)
          val nxtOrd = sectionOrder nextSec
        in
          if nxtOrd <= curOrd then
            fail (sp, "Misplaced or duplicate " ^ kwName ^ " in " ^ kindName k ^ " lambda list")
          else
            curSec := nextSec
        end

      fun scan ([], isFirst) = ()
        | scan (x :: xs, isFirst) =
            let
              val xsp = R.spanOf x
              val kwOpt =
                case datumSymOpt x of
                  SOME s => kwKind s
                | NONE => NONE
            in
              case kwOpt of
                SOME "&WHOLE" =>
                  if not isFirst then
                    fail (xsp, "&WHOLE must appear first in " ^ kindName k ^ " lambda list")
                  else if not (allowWhole (k, isNested)) then
                    fail (xsp, "&WHOLE is not allowed in " ^ kindName k ^ " lambda list")
                  else
                    (case xs of
                       vForm :: restXs =>
                         let
                           val wPat =
                             if allowDestructuring k then parsePattern vForm
                             else let val (ws, wsp) = parseVarSym vForm in PatVar (ws, wsp) end
                         in
                           wholeRef := SOME (wPat, R.spanOf vForm);
                           scan (restXs, false)
                         end
                     | [] => fail (xsp, "Missing variable after &WHOLE"))
              | SOME "&ENVIRONMENT" =>
                  if not (allowEnv (k, isNested)) then
                    fail (xsp, "&ENVIRONMENT is not allowed in " ^ kindName k ^ " lambda list")
                  else if Option.isSome (!envRef) then
                    fail (xsp, "Duplicate &ENVIRONMENT in lambda list")
                  else
                    (case xs of
                       vForm :: restXs =>
                         (envRef := SOME (parseVarSym vForm);
                          if k = Defsetf andalso null restXs then
                            curSec := SecEnd
                          else ();
                          scan (restXs, false))
                     | [] => fail (xsp, "Missing variable after &ENVIRONMENT"))
              | SOME "&OPTIONAL" => (
                  advanceSection (SecOpt, xsp, "&OPTIONAL");
                  scan (xs, false)
                )
              | SOME "&REST" => (
                  advanceSection (SecRest, xsp, "&REST");
                  case xs of
                    patForm :: restXs =>
                      (restRef := SOME (parsePattern patForm, false, R.spanOf patForm);
                       scan (restXs, false))
                  | [] => fail (xsp, "Missing variable after &REST")
                )
              | SOME "&BODY" =>
                  if not (allowBody k) then
                    fail (xsp, "&BODY is not allowed in " ^ kindName k ^ " lambda list")
                  else (
                    advanceSection (SecRest, xsp, "&BODY");
                    case xs of
                      patForm :: restXs =>
                        (restRef := SOME (parsePattern patForm, true, R.spanOf patForm);
                         scan (restXs, false))
                    | [] => fail (xsp, "Missing variable after &BODY")
                  )
              | SOME "&KEY" =>
                  if not (allowKey k) then
                    fail (xsp, "&KEY is not allowed in " ^ kindName k ^ " lambda list")
                  else (
                    advanceSection (SecKey, xsp, "&KEY");
                    hasKeyRef := true;
                    scan (xs, false)
                  )
              | SOME "&ALLOW-OTHER-KEYS" =>
                  if !curSec <> SecKey then
                    fail (xsp, "&ALLOW-OTHER-KEYS may only appear after &KEY")
                  else (
                    advanceSection (SecAllowOther, xsp, "&ALLOW-OTHER-KEYS");
                    allowOtherRef := true;
                    scan (xs, false)
                  )
              | SOME "&AUX" =>
                  if not (allowAux k) then
                    fail (xsp, "&AUX is not allowed in " ^ kindName k ^ " lambda list")
                  else (
                    advanceSection (SecAux, xsp, "&AUX");
                    scan (xs, false)
                  )
              | NONE => (
                  case !curSec of
                    SecReq => reqRef := parseReqItem x :: !reqRef
                  | SecOpt => optRef := parseOptItem x :: !optRef
                  | SecRest => fail (xsp, "Only one parameter may follow &REST/&BODY")
                  | SecKey => keyRef := parseKeyItem x :: !keyRef
                  | SecAllowOther => fail (xsp, "Unexpected parameter after &ALLOW-OTHER-KEYS")
                  | SecAux => auxRef := parseAuxItem x :: !auxRef
                  | SecEnd => fail (xsp, "Unexpected parameter after trailing &ENVIRONMENT");
                  scan (xs, false)
                )
              | SOME kw => fail (xsp, "Unsupported lambda-list keyword " ^ kw)
            end

      val () = scan (items, true)
      val () = checkAtEndForDefsetf items

      val dottedRest =
        case dottedOpt of
          NONE => false
        | SOME tailForm =>
            if Option.isSome (!restRef) orelse !hasKeyRef orelse not (null (!auxRef)) orelse !curSec = SecEnd then
              fail (R.spanOf tailForm, "Dotted rest tail cannot follow &REST, &BODY, &KEY, or &AUX")
            else
              let val (tailSym, tailSp) = parseVarSym tailForm in
                restRef := SOME (PatVar (tailSym, tailSp), false, tailSp);
                true
              end

      val result = Parsed {
        kind = k,
        whole = !wholeRef,
        env = !envRef,
        req = List.rev (!reqRef),
        opt = List.rev (!optRef),
        rest = !restRef,
        dottedRest = dottedRest,
        key = List.rev (!keyRef),
        hasKey = !hasKeyRef,
        allowOtherKeys = !allowOtherRef,
        aux = List.rev (!auxRef),
        span = listSpan
      }

      (* Check duplicate parameter names across the entire lambda list *)
      val allVars =
        let
          fun collectPat (PatVar vs, acc) = vs :: acc
            | collectPat (PatTree (Parsed r), acc) =
                let
                  val a1 = case #whole r of SOME (wp, _) => collectPat (wp, acc) | NONE => acc
                  val a2 = case #env r of SOME vs => vs :: a1 | NONE => a1
                  val a3 = List.foldl (fn ({pat, ...}, a) => collectPat (pat, a)) a2 (#req r)
                  val a4 = List.foldl (fn ({pat, suppliedP, ...}, a) =>
                    let val a' = collectPat (pat, a) in
                      case suppliedP of SOME sp => sp :: a' | NONE => a'
                    end) a3 (#opt r)
                  val a5 = case #rest r of SOME (pat, _, _) => collectPat (pat, a4) | NONE => a4
                  val a6 = List.foldl (fn ({pat, suppliedP, ...}, a) =>
                    let val a' = collectPat (pat, a) in
                      case suppliedP of SOME sp => sp :: a' | NONE => a'
                    end) a5 (#key r)
                  val a7 = List.foldl (fn ({var, span, ...}, a) => (var, span) :: a) a6 (#aux r)
                in
                  a7
                end
        in
          List.rev (collectPat (PatTree result, []))
        end

      fun checkDup ([], _) = ()
        | checkDup ((sym, sp) :: rest, seen) =
            if IntSet.member (seen, ClSym.id sym) then
              fail (sp, "Duplicate lambda-list parameter " ^ ClSym.name sym)
            else
              checkDup (rest, IntSet.add (seen, ClSym.id sym))
      val () = checkDup (allVars, IntSet.empty)
    in
      result
    end

  fun parse (k : kind, reg : P.registry, form : R.spanned) : parsed =
    parseInternal (k, reg, false, form)

  fun boundVars (p : parsed) : (ClSym.sym * S.span) list =
    let
      fun collectPat (PatVar vs, acc) = vs :: acc
        | collectPat (PatTree (Parsed r), acc) =
            let
              val a1 = case #whole r of SOME (wp, _) => collectPat (wp, acc) | NONE => acc
              val a2 = case #env r of SOME vs => vs :: a1 | NONE => a1
              val a3 = List.foldl (fn ({pat, ...}, a) => collectPat (pat, a)) a2 (#req r)
              val a4 = List.foldl (fn ({pat, suppliedP, ...}, a) =>
                let val a' = collectPat (pat, a) in
                  case suppliedP of SOME sp => sp :: a' | NONE => a'
                end) a3 (#opt r)
              val a5 = case #rest r of SOME (pat, _, _) => collectPat (pat, a4) | NONE => a4
              val a6 = List.foldl (fn ({pat, suppliedP, ...}, a) =>
                let val a' = collectPat (pat, a) in
                  case suppliedP of SOME sp => sp :: a' | NONE => a'
                end) a5 (#key r)
              val a7 = List.foldl (fn ({var, span, ...}, a) => (var, span) :: a) a6 (#aux r)
            in
              a7
            end
    in
      List.rev (collectPat (PatTree p, []))
    end

  fun makeQuotedStar (reg : P.registry, sp : S.span) : R.spanned =
    let
      val clPkg = P.clPackage reg
      val quoteSym = #1 (P.intern (reg, "QUOTE", clPkg))
      val starSym = #1 (P.intern (reg, "*", clPkg))
    in
      R.Spanned (
        R.SCons (
          R.Spanned (R.SAtom (R.ASym quoteSym), sp),
          R.Spanned (
            R.SCons (
              R.Spanned (R.SAtom (R.ASym starSym), sp),
              R.Spanned (R.SAtom R.ANil, sp)),
            sp)),
        sp)
    end

  fun effectiveOptInit (reg : P.registry, Parsed {kind, ...}, {init, span, ...} : opt_param) : R.spanned =
    case init of
      SOME e => e
    | NONE =>
        if kind = Deftype then makeQuotedStar (reg, span)
        else R.Spanned (R.SAtom R.ANil, span)

  fun effectiveKeyInit (reg : P.registry, Parsed {kind, ...}, {init, span, ...} : key_param) : R.spanned =
    case init of
      SOME e => e
    | NONE =>
        if kind = Deftype then makeQuotedStar (reg, span)
        else R.Spanned (R.SAtom R.ANil, span)

  fun compileDestructure (hooks : 'env compile_hooks,
                          p : parsed,
                          inputs : {wholeExp : C.cl_exp, argsExp : C.cl_exp, envExp : C.cl_exp option},
                          bodyFn : 'env -> C.cl_exp,
                          initEnv : 'env) : C.cl_exp =
    let
      val sp = S.toCoreSpan (#span hooks)
      val fresh = #freshStamp hooks
      val reg = #pkgReg hooks
      val allowOtherKwRef : C.sym_ref = {pkg = SOME "KEYWORD", name = "ALLOW-OTHER-KEYS"}

      fun prim (nm, args) = C.PrimOp (nm, args, sp)
      fun errExp (_ : string) =
        prim ("$error", [C.Lit (C.CSym {pkg = SOME "COMMON-LISP", name = "PROGRAM-ERROR"})])

      fun bindOneSym (env : 'env, sym : ClSym.sym, rhs : C.cl_exp, bsp : S.span,
                      cont : 'env -> C.cl_exp) : C.cl_exp =
        let
          val st = fresh ()
          val (env', isSpecial) = #bindSym hooks (env, sym, st, bsp)
        in
          if isSpecial then
            C.Let ([(st, rhs)], C.SpecBind ([(#symRef hooks sym, C.LexRef st)], cont env'))
          else
            C.Let ([(st, rhs)], cont env')
        end

      fun bindPat (env : 'env, pat : pattern, rhs : C.cl_exp, cont : 'env -> C.cl_exp) : C.cl_exp =
        case pat of
          PatVar (sym, bsp) => bindOneSym (env, sym, rhs, bsp, cont)
        | PatTree subParsed =>
            let val subSt = fresh () in
              C.Let ([(subSt, rhs)],
                compileNode (subParsed, C.LexRef subSt, C.LexRef subSt, NONE, cont, env))
            end

      and compileNode (node as Parsed r : parsed,
                       wholeE : C.cl_exp,
                       argsE : C.cl_exp,
                       envEOpt : C.cl_exp option,
                       cont : 'env -> C.cl_exp,
                       env0 : 'env) : C.cl_exp =
        let
          fun stepWhole (env, contW) =
            case #whole r of
              NONE => contW env
            | SOME (wPat, _) => bindPat (env, wPat, wholeE, contW)

          fun stepEnv (env, contE) =
            case #env r of
              NONE => contE env
            | SOME (eSym, eSp) =>
                let val ee = case envEOpt of SOME e => e | NONE => C.Lit C.CNil in
                  bindOneSym (env, eSym, ee, eSp, contE)
                end

          fun stepReq (env, curSt, [], contR) = contR (env, curSt)
            | stepReq (env, curSt, {pat, ...} :: restReq, contR) =
                let
                  val carSt = fresh ()
                  val cdrSt = fresh ()
                in
                  C.If (
                    prim ("consp", [C.LexRef curSt]),
                    C.Let (
                      [(carSt, prim ("car", [C.LexRef curSt])),
                       (cdrSt, prim ("cdr", [C.LexRef curSt]))],
                      bindPat (env, pat, C.LexRef carSt, fn env' =>
                        stepReq (env', cdrSt, restReq, contR))),
                    errExp ("Too few arguments in " ^ kindName (#kind r) ^ " lambda list"))
                end

          fun stepOpt (env, curSt, [], contO) = contO (env, curSt)
            | stepOpt (env, curSt, (opP as {pat, suppliedP, ...}) :: restOpt, contO) =
                let
                  val presSt = fresh ()
                  val valSt = fresh ()
                  val spSt = fresh ()
                  val nextSt = fresh ()
                  val defSpanned = effectiveOptInit (reg, node, opP)
                  fun bindSp e =
                    case suppliedP of
                      NONE => stepOpt (e, nextSt, restOpt, contO)
                    | SOME (spSym, spSpan) =>
                        bindOneSym (e, spSym, C.LexRef spSt, spSpan, fn e' =>
                          stepOpt (e', nextSt, restOpt, contO))
                in
                  C.Let ([(presSt, prim ("consp", [C.LexRef curSt]))],
                    C.Let (
                      [(valSt, C.If (C.LexRef presSt,
                                     prim ("car", [C.LexRef curSt]),
                                     #compileInit hooks (env, defSpanned))),
                       (spSt, C.If (C.LexRef presSt, C.Lit C.CT, C.Lit C.CNil)),
                       (nextSt, C.If (C.LexRef presSt, prim ("cdr", [C.LexRef curSt]), C.LexRef curSt))],
                      bindPat (env, pat, C.LexRef valSt, bindSp)))
                end

          fun stepRestAndKey (env, curSt, contK) =
            let
              fun afterRest env1 =
                if not (#hasKey r) then
                  if Option.isSome (#rest r) then
                    contK env1
                  else
                    C.If (
                      prim ("null", [C.LexRef curSt]),
                      contK env1,
                      errExp ("Too many arguments in " ^ kindName (#kind r) ^ " lambda list"))
                else
                  let
                    val checkEvenFn = fresh ()
                    val checkEvenArg = fresh ()
                    val findFn = fresh ()
                    val findLst = fresh ()
                    val findKey = fresh ()
                    val validateFn = fresh ()
                    val valLst = fresh ()
                    val aokSt = fresh ()

                    val knownKeys : C.sym_ref list =
                      List.map (fn {key, ...} => #symRef hooks key) (#key r)

                    fun validKeyTest kExp =
                      List.foldl (fn (kr, acc) =>
                        C.If (prim ("eq", [kExp, C.Lit (C.CSym kr)]), C.Lit C.CT, acc))
                        (C.If (prim ("eq", [kExp, C.Lit (C.CSym allowOtherKwRef)]), C.Lit C.CT, C.Lit C.CNil))
                        knownKeys

                    val checkEvenLam : C.cl_lam = {
                      id = fresh (), name = NONE,
                      spec = C.simpleLambdaSpec [checkEvenArg],
                      body = C.If (
                        prim ("null", [C.LexRef checkEvenArg]),
                        C.Lit C.CT,
                        C.If (
                          prim ("consp", [C.LexRef checkEvenArg]),
                          C.If (
                            prim ("consp", [prim ("cdr", [C.LexRef checkEvenArg])]),
                            C.App (C.LexRef checkEvenFn, [prim ("cdr", [prim ("cdr", [C.LexRef checkEvenArg])])], sp),
                            errExp "Odd number of &key arguments in destructuring lambda list"),
                          errExp "Improper &key argument list in destructuring lambda list")),
                      span = sp
                    }

                    val findLam : C.cl_lam = {
                      id = fresh (), name = NONE,
                      spec = C.simpleLambdaSpec [findLst, findKey],
                      body = C.If (
                        prim ("null", [C.LexRef findLst]),
                        C.Lit C.CNil,
                        C.If (
                          prim ("eq", [prim ("car", [C.LexRef findLst]), C.LexRef findKey]),
                          prim ("cons", [C.Lit C.CT, prim ("car", [prim ("cdr", [C.LexRef findLst])])]),
                          C.App (C.LexRef findFn, [prim ("cdr", [prim ("cdr", [C.LexRef findLst])]), C.LexRef findKey], sp))),
                      span = sp
                    }

                    val validateLam : C.cl_lam = {
                      id = fresh (), name = NONE,
                      spec = C.simpleLambdaSpec [valLst],
                      body = C.If (
                        prim ("null", [C.LexRef valLst]),
                        C.Lit C.CT,
                        C.If (
                          validKeyTest (prim ("car", [C.LexRef valLst])),
                          C.App (C.LexRef validateFn, [prim ("cdr", [prim ("cdr", [C.LexRef valLst])])], sp),
                          errExp "Unknown &key argument in destructuring lambda list")),
                      span = sp
                    }

                    fun bindKeys (e, []) = contK e
                      | bindKeys (e, (kp as {key, pat, suppliedP, ...}) :: restKeys) =
                          let
                            val hitSt = fresh ()
                            val valSt = fresh ()
                            val spSt = fresh ()
                            val defSpanned = effectiveKeyInit (reg, node, kp)
                            fun afterPat e' =
                              case suppliedP of
                                NONE => bindKeys (e', restKeys)
                              | SOME (spSym, spSpan) =>
                                  bindOneSym (e', spSym, C.LexRef spSt, spSpan, fn e'' =>
                                    bindKeys (e'', restKeys))
                          in
                            C.Let ([(hitSt, C.App (C.LexRef findFn, [C.LexRef curSt, C.Lit (C.CSym (#symRef hooks key))], sp))],
                              C.Let (
                                [(valSt, C.If (C.LexRef hitSt,
                                               prim ("cdr", [C.LexRef hitSt]),
                                               #compileInit hooks (e, defSpanned))),
                                 (spSt, C.If (C.LexRef hitSt, C.Lit C.CT, C.Lit C.CNil))],
                                bindPat (e, pat, C.LexRef valSt, afterPat)))
                          end
                  in
                    C.Labels (
                      [(checkEvenFn, checkEvenLam), (findFn, findLam), (validateFn, validateLam)],
                      C.Progn [
                        C.App (C.LexRef checkEvenFn, [C.LexRef curSt], sp),
                        C.Let (
                          [(aokSt,
                            if #allowOtherKeys r then C.Lit C.CT
                            else
                              let val hit = fresh () in
                                C.Let ([(hit, C.App (C.LexRef findFn, [C.LexRef curSt, C.Lit (C.CSym allowOtherKwRef)], sp))],
                                  C.If (C.LexRef hit, prim ("cdr", [C.LexRef hit]), C.Lit C.CNil))
                              end)],
                          C.Progn [
                            C.If (C.LexRef aokSt, C.Lit C.CT, C.App (C.LexRef validateFn, [C.LexRef curSt], sp)),
                            bindKeys (env1, #key r)
                          ])
                      ])
                  end
            in
              case #rest r of
                NONE => afterRest env
              | SOME (restPat, _, _) => bindPat (env, restPat, C.LexRef curSt, afterRest)
            end

          fun stepAux (env, [], contA) = contA env
            | stepAux (env, {var, init, span} :: restAux, contA) =
                let
                  val initExp =
                    case init of
                      SOME e => #compileInit hooks (env, e)
                    | NONE => C.Lit C.CNil
                in
                  bindOneSym (env, var, initExp, span, fn env' =>
                    stepAux (env', restAux, contA))
                end
        in
          stepWhole (env0, fn env1 =>
            stepEnv (env1, fn env2 =>
              let val curSt = fresh () in
                C.Let ([(curSt, argsE)],
                  stepReq (env2, curSt, #req r, fn (env3, curSt1) =>
                    stepOpt (env3, curSt1, #opt r, fn (env4, curSt2) =>
                      stepRestAndKey (env4, curSt2, fn env5 =>
                        stepAux (env5, #aux r, cont)))))
              end))
        end

      val wholeTmp = fresh ()
      val argsTmp = fresh ()
    in
      C.Let ([(wholeTmp, #wholeExp inputs), (argsTmp, #argsExp inputs)],
        compileNode (p, C.LexRef wholeTmp, C.LexRef argsTmp, #envExp inputs, bodyFn, initEnv))
    end
end
