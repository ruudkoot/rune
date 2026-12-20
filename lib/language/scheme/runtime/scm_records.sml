(* Implements: SCM_RECORDS *)
structure ScmRecords :> SCM_RECORDS =
struct
  structure V = ScmVal
  structure C = ScmControl

  datatype 'a rec_res =
      RecOk of 'a
    | RecErr of string

  val uidRegistry : V.rtd StringMap.map ref = ref StringMap.empty

  fun sameOptRtd (NONE, NONE) = true
    | sameOptRtd (SOME (V.Rtd a), SOME (V.Rtd b)) = #id a = #id b
    | sameOptRtd _ = false

  fun sameFields (f1 : (string * bool) vector, f2 : (string * bool) vector) : bool =
    let
      val n = Vector.length f1
      fun loop i =
        if i >= n then true
        else Vector.sub (f1, i) = Vector.sub (f2, i) andalso loop (i + 1)
    in
      n = Vector.length f2 andalso loop 0
    end

  fun makeRtd {name, parent, uid, sealed, opaque, fields} : V.rtd rec_res =
    case parent of
      SOME (V.Rtd p) =>
        if #sealed p then
          RecErr ("make-record-type-descriptor: cannot extend sealed record type " ^ #name p)
        else
          finishMakeRtd {
            name = name,
            parent = parent,
            uid = uid,
            sealed = sealed,
            opaque = opaque orelse #opaque p,
            fields = fields,
            parentCount = #totalFields p
          }
    | NONE =>
        finishMakeRtd {
          name = name,
          parent = NONE,
          uid = uid,
          sealed = sealed,
          opaque = opaque,
          fields = fields,
          parentCount = 0
        }

  and finishMakeRtd {name, parent, uid, sealed, opaque, fields, parentCount} : V.rtd rec_res =
    let
      val totalFields = parentCount + Vector.length fields
    in
      case uid of
        NONE =>
          RecOk (V.Rtd {
            id = V.freshRtdId (),
            name = name,
            uid = NONE,
            sealed = sealed,
            opaque = opaque,
            parent = parent,
            fields = fields,
            totalFields = totalFields,
            parentCount = parentCount
          })
      | SOME u =>
          case StringMap.find (!uidRegistry, u) of
            SOME (existing as V.Rtd er) =>
              if sameOptRtd (#parent er, parent)
                 andalso #sealed er = sealed
                 andalso #opaque er = opaque
                 andalso sameFields (#fields er, fields) then
                RecOk existing
              else
                RecErr ("make-record-type-descriptor: incompatible nongenerative uid " ^ u)
          | NONE =>
              let
                val r = V.Rtd {
                  id = V.freshRtdId (),
                  name = name,
                  uid = SOME u,
                  sealed = sealed,
                  opaque = opaque,
                  parent = parent,
                  fields = fields,
                  totalFields = totalFields,
                  parentCount = parentCount
                }
              in
                uidRegistry := StringMap.insert (!uidRegistry, u, r);
                RecOk r
              end
    end

  fun isRtd (V.Rtd a, V.Rtd b) : bool = #id a = #id b

  fun isSubtype (child : V.rtd, target : V.rtd) : bool =
    let
      fun walk (V.Rtd c) =
        if #id c = (case target of V.Rtd t => #id t) then true
        else
          case #parent c of
            SOME p => walk p
          | NONE => false
    in
      walk child
    end

  fun isInstanceOf (target : V.rtd, V.Record (rtd, _)) : bool = isSubtype (rtd, target)
    | isInstanceOf _ = false

  fun makeRcd {rtd as V.Rtd r, parentRcd, protocol} : V.rcd rec_res =
    case (#parent r, parentRcd) of
      (NONE, SOME _) =>
        RecErr "make-record-constructor-descriptor: unexpected parent constructor descriptor"
    | (SOME p, SOME (V.Rcd pr)) =>
        if isRtd (p, #rtd pr) then
          RecOk (V.Rcd {rtd = rtd, parentRcd = parentRcd, protocol = protocol})
        else
          RecErr "make-record-constructor-descriptor: parent constructor descriptor mismatch"
    | (SOME p, NONE) =>
        let
          val defaultParent = V.Rcd {rtd = p, parentRcd = NONE, protocol = NONE}
        in
          RecOk (V.Rcd {rtd = rtd, parentRcd = SOME defaultParent, protocol = protocol})
        end
    | (NONE, NONE) =>
        RecOk (V.Rcd {rtd = rtd, parentRcd = NONE, protocol = protocol})

  fun buildChain (rcd as V.Rcd {rtd as V.Rtd r, parentRcd, protocol})
                 (finishFields : V.scm_val list -> (V.scm_val -> unit) -> unit) : V.proc_val =
    let
      val nOwn = Vector.length (#fields r)
      fun makeNew (parentArgs : V.scm_val list) : V.proc_val =
        V.ProcN (fn (k, ownVec) =>
          if Vector.length ownVec <> nOwn then
            C.raiseNonContinuable (
              C.makeSimpleError ("record-constructor",
                "expected " ^ Int.toString nOwn ^ " field(s) for " ^ #name r, []),
              k)
          else
            let
              val ownList = Vector.foldr op:: [] ownVec
            in
              finishFields (parentArgs @ ownList) k
            end)
      val seeder : V.proc_val =
        case parentRcd of
          NONE => makeNew []
        | SOME prcd =>
            V.ProcN (fn (kSeed, pArgsVec) =>
              let
                val pArgs = Vector.foldr op:: [] pArgsVec
                val innerBuilder = buildChain prcd (fn fullParentArgs => fn kInner =>
                  kInner (V.Proc (makeNew fullParentArgs)))
              in
                C.callProcN (innerBuilder, kSeed, Vector.fromList pArgs)
              end)
    in
      case protocol of
        NONE =>
          V.ProcN (fn (k, args) =>
            let
              val total = #totalFields r
            in
              if Vector.length args <> total then
                C.raiseNonContinuable (
                  C.makeSimpleError ("record-constructor",
                    #name r ^ ": expected " ^ Int.toString total ^ " argument(s)", []),
                  k)
              else
                finishFields (Vector.foldr op:: [] args) k
            end)
      | SOME proto =>
          (* Protocol `(lambda (n) (lambda ... (n ...)))` or `(lambda (p) (lambda ... ((p ...) ...)))` *)
          V.ProcN (fn (k, userArgs) =>
            C.callProc1 (proto, fn ctorVal =>
              case ctorVal of
                V.Proc ctorProc => C.callProcN (ctorProc, k, userArgs)
              | _ =>
                  C.raiseNonContinuable (
                    C.makeSimpleError ("record-constructor", "protocol did not return a procedure", [ctorVal]),
                    k),
              V.Proc seeder))
    end

  fun recordConstructor (rcd as V.Rcd {rtd as V.Rtd r, ...}) : V.proc_val =
    buildChain rcd (fn allFields => fn k =>
      let
        val arr = Array.fromList allFields
      in
        if Array.length arr <> #totalFields r then
          C.raiseNonContinuable (
            C.makeSimpleError ("record-constructor", "wrong total field count for " ^ #name r, []),
            k)
        else
          k (V.Record (rtd, arr))
      end)

  fun makeRecordDirect (rtd as V.Rtd r, vals : V.scm_val list) : V.scm_val rec_res =
    let
      val arr = Array.fromList vals
    in
      if Array.length arr <> #totalFields r then
        RecErr ("make-record: expected " ^ Int.toString (#totalFields r) ^ " fields for " ^ #name r)
      else
        RecOk (V.Record (rtd, arr))
    end

  fun recordPredicate (rtd : V.rtd) (v : V.scm_val) : bool =
    isInstanceOf (rtd, v)

  fun recordAccessor (rtd as V.Rtd r, idx : int) (v : V.scm_val) : V.scm_val rec_res =
    if idx < 0 orelse idx >= Vector.length (#fields r) then
      RecErr ("record-accessor: field index out of range for " ^ #name r)
    else
      case v of
        V.Record (vrtd, arr) =>
          if isSubtype (vrtd, rtd) then
            RecOk (Array.sub (arr, #parentCount r + idx))
          else
            RecErr ("record-accessor: expected instance of " ^ #name r)
      | _ => RecErr ("record-accessor: expected instance of " ^ #name r)

  fun recordMutator (rtd as V.Rtd r, idx : int) (v : V.scm_val, newVal : V.scm_val) : unit rec_res =
    if idx < 0 orelse idx >= Vector.length (#fields r) then
      RecErr ("record-mutator: field index out of range for " ^ #name r)
    else if not (#2 (Vector.sub (#fields r, idx))) then
      RecErr ("record-mutator: field is immutable on " ^ #name r)
    else
      case v of
        V.Record (vrtd, arr) =>
          if isSubtype (vrtd, rtd) then
            (Array.update (arr, #parentCount r + idx, newVal); RecOk ())
          else
            RecErr ("record-mutator: expected instance of " ^ #name r)
      | _ => RecErr ("record-mutator: expected instance of " ^ #name r)

  (* ---- Inspection ---- *)

  fun isRecord (V.Record (V.Rtd r, _)) = not (#opaque r)
    | isRecord _ = false

  fun recordRtd (V.Record (rtd as V.Rtd r, _)) =
        if #opaque r then RecErr "record-rtd: record type is opaque"
        else RecOk rtd
    | recordRtd _ = RecErr "record-rtd: expected non-opaque record"

  fun rtdName (V.Rtd r) = #name r
  fun rtdParent (V.Rtd r) = #parent r
  fun rtdUid (V.Rtd r) = #uid r
  fun isRtdGenerative (V.Rtd r) = not (Option.isSome (#uid r))
  fun isRtdSealed (V.Rtd r) = #sealed r
  fun isRtdOpaque (V.Rtd r) = #opaque r
  fun rtdFieldNames (V.Rtd r) = Vector.map #1 (#fields r)

  fun isRtdFieldMutable (V.Rtd r, idx : int) =
    if idx < 0 orelse idx >= Vector.length (#fields r) then
      RecErr "record-type-field-mutable?: index out of range"
    else
      RecOk (#2 (Vector.sub (#fields r, idx)))

  (* ---- R6RS Standard Condition Hierarchy ---- *)

  fun mustRtd (name, parent, fields) : V.rtd =
    case makeRtd {
      name = name,
      parent = parent,
      uid = SOME ("rnrs:" ^ name),
      sealed = false,
      opaque = false,
      fields = Vector.fromList (List.map (fn f => (f, false)) fields)
    } of
      RecOk r => r
    | RecErr m => raise Fail ("internal condition RTD error: " ^ m)

  val rtdCondition = mustRtd ("&condition", NONE, [])
  val rtdMessage = mustRtd ("&message", SOME rtdCondition, ["message"])
  val rtdWarning = mustRtd ("&warning", SOME rtdCondition, [])
  val rtdSerious = mustRtd ("&serious", SOME rtdCondition, [])
  val rtdError = mustRtd ("&error", SOME rtdSerious, [])
  val rtdViolation = mustRtd ("&violation", SOME rtdSerious, [])
  val rtdAssertion = mustRtd ("&assertion", SOME rtdViolation, [])
  val rtdIrritants = mustRtd ("&irritants", SOME rtdCondition, ["irritants"])
  val rtdWho = mustRtd ("&who", SOME rtdCondition, ["who"])
  val rtdNonContinuable = mustRtd ("&non-continuable", SOME rtdViolation, [])
  val rtdImplRestriction = mustRtd ("&implementation-restriction", SOME rtdViolation, [])
  val rtdLexical = mustRtd ("&lexical", SOME rtdViolation, [])
  val rtdSyntax = mustRtd ("&syntax", SOME rtdViolation, ["form", "subform"])
  val rtdUndefined = mustRtd ("&undefined", SOME rtdViolation, [])
  val rtdIo = mustRtd ("&i/o", SOME rtdError, [])
  val rtdIoRead = mustRtd ("&i/o-read", SOME rtdIo, [])
  val rtdIoWrite = mustRtd ("&i/o-write", SOME rtdIo, [])
  val rtdIoInvalidPosition = mustRtd ("&i/o-invalid-position", SOME rtdIo, ["position"])
  val rtdIoFilename = mustRtd ("&i/o-filename", SOME rtdIo, ["filename"])
  val rtdIoFileProtection = mustRtd ("&i/o-file-protection", SOME rtdIoFilename, [])
  val rtdIoFileIsReadOnly = mustRtd ("&i/o-file-is-read-only", SOME rtdIoFileProtection, [])
  val rtdIoFileAlreadyExists = mustRtd ("&i/o-file-already-exists", SOME rtdIoFilename, [])
  val rtdIoFileDoesNotExist = mustRtd ("&i/o-file-does-not-exist", SOME rtdIoFilename, [])
  val rtdIoPort = mustRtd ("&i/o-port", SOME rtdIo, ["port"])
  val rtdIoDecoding = mustRtd ("&i/o-decoding", SOME rtdIoPort, [])
  val rtdIoEncoding = mustRtd ("&i/o-encoding", SOME rtdIoPort, ["char"])
  val rtdNoInfinities = mustRtd ("&no-infinities", SOME rtdImplRestriction, [])
  val rtdNoNans = mustRtd ("&no-nans", SOME rtdImplRestriction, [])

  fun isSimpleCondition (v : V.scm_val) : bool =
    isInstanceOf (rtdCondition, v)

  fun isCondition (V.Cond _) = true
    | isCondition v = isSimpleCondition v

  fun simpleConditions (V.Cond vec) = RecOk (Vector.foldr op:: [] vec)
    | simpleConditions v =
        if isSimpleCondition v then RecOk [v]
        else RecErr "simple-conditions: expected condition"

  fun makeCondition (cs : V.scm_val list) : V.scm_val rec_res =
    let
      fun collect ([], acc) = RecOk (V.Cond (Vector.fromList (List.rev acc)))
        | collect (c :: rest, acc) =
            case c of
              V.Cond vec =>
                collect (rest, Vector.foldl op:: acc vec)
            | _ =>
                if isSimpleCondition c then collect (rest, c :: acc)
                else RecErr "condition: expected condition object"
    in
      collect (cs, [])
    end

  fun conditionPredicate (rtd : V.rtd) (v : V.scm_val) : bool =
    case v of
      V.Cond vec => Vector.exists (fn sc => isInstanceOf (rtd, sc)) vec
    | _ => isInstanceOf (rtd, v)

  fun conditionAccessor (rtd : V.rtd, acc : V.scm_val -> V.scm_val rec_res)
                        (v : V.scm_val) : V.scm_val rec_res =
    case v of
      V.Cond vec =>
        (case Vector.find (fn sc => isInstanceOf (rtd, sc)) vec of
           SOME sc => acc sc
         | NONE => RecErr "condition-accessor: condition lacks required subtype")
    | _ =>
        if isInstanceOf (rtd, v) then acc v
        else RecErr "condition-accessor: condition lacks required subtype"

  fun makeCompound (parts : (V.rtd * V.scm_val list) list) : V.scm_val =
    let
      val simples =
        List.map (fn (r, args) =>
          case makeRecordDirect (r, args) of
            RecOk recVal => recVal
          | RecErr m => raise Fail m) parts
    in
      V.Cond (Vector.fromList simples)
    end

  fun makeAssertionError (who : string, msg : string, irritants : V.scm_val list) : V.scm_val =
    makeCompound [
      (rtdAssertion, []),
      (rtdWho, [V.internSym who]),
      (rtdMessage, [V.makeStr (msg, false)]),
      (rtdIrritants, [V.smlToListImm irritants])
    ]

  fun makeRuntimeError (who : string, msg : string, irritants : V.scm_val list) : V.scm_val =
    makeCompound [
      (rtdError, []),
      (rtdWho, [V.internSym who]),
      (rtdMessage, [V.makeStr (msg, false)]),
      (rtdIrritants, [V.smlToListImm irritants])
    ]

  fun makeIoError (ioRtd : V.rtd, who : string, msg : string, irritants : V.scm_val list) : V.scm_val =
    makeCompound [
      (ioRtd, List.tabulate (case ioRtd of V.Rtd r => #totalFields r, fn _ => V.Void)),
      (rtdWho, [V.internSym who]),
      (rtdMessage, [V.makeStr (msg, false)]),
      (rtdIrritants, [V.smlToListImm irritants])
    ]

  (* ---- R7RS Error Objects ---- *)

  fun isErrorObject (v : V.scm_val) : bool =
    conditionPredicate rtdError v
    orelse
    (case v of
       V.Pair (ca, _, _) =>
         (case !ca of
            V.Sym (_, "error") => true
          | _ => false)
     | _ => false)

  fun errorObjectMessage (v : V.scm_val) : string rec_res =
    if conditionPredicate rtdError v then
      case conditionAccessor (rtdMessage, recordAccessor (rtdMessage, 0)) v of
        RecOk (V.Str (arr, _)) => RecOk (V.strToUtf8 arr)
      | RecOk other => RecOk (V.formatSimple other)
      | RecErr _ => RecOk ""
    else
      case V.listToSml v of
        SOME [V.Sym (_, "error"), _, V.Str (arr, _), _] => RecOk (V.strToUtf8 arr)
      | SOME [V.Sym (_, "error"), V.Str (arr, _), _] => RecOk (V.strToUtf8 arr)
      | _ => RecErr "error-object-message: expected error object"

  fun errorObjectIrritants (v : V.scm_val) : V.scm_val rec_res =
    if conditionPredicate rtdError v then
      case conditionAccessor (rtdIrritants, recordAccessor (rtdIrritants, 0)) v of
        RecOk ir => RecOk ir
      | RecErr _ => RecOk V.Nil
    else
      case V.listToSml v of
        SOME [V.Sym (_, "error"), _, _, ir] => RecOk ir
      | _ => RecErr "error-object-irritants: expected error object"

  fun isReadError v = conditionPredicate rtdLexical v orelse conditionPredicate rtdIoRead v
  fun isFileError v = conditionPredicate rtdIo v
end
