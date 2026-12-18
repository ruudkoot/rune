(* Direct-style Common Lisp control runtime (`cl_control_sig.sml`).

   Implements: CL_CONTROL *)
structure ClControl :> CL_CONTROL =
struct
  structure V = ClVal
  structure E = ClEqual

  exception ClExit of int * V.cl_val
  exception ClThrow of int * V.cl_val
  exception ClCondition of V.cl_val

  type mv_snapshot = {
    count : int,
    primary : V.cl_val,
    extra : V.cl_val list
  }

  type handler_entry = {
    condType : V.cl_val,
    handler : V.cl_fun
  }

  val multipleValuesLimit : int = 256
  val mvCount : int ref = ref 1
  val mvBuf : V.cl_val array = Array.array (multipleValuesLimit, V.Nil)

  val catchStack : (int * V.cl_val) list ref = ref []
  val handlerStack : handler_entry list list ref = ref []
  val restartStack : V.cl_restart list list ref = ref []
  val nextTokenCounter : int ref = ref 1

  fun freshToken () : int =
    let val t = !nextTokenCounter in
      nextTokenCounter := t + 1;
      t
    end

  fun reset () : unit =
    (mvCount := 1;
     Array.modify (fn _ => V.Nil) mvBuf;
     catchStack := [];
     handlerStack := [];
     restartStack := [])

  (* ---- Multiple-value side-buffer ---- *)

  fun setValues0 () : V.cl_val =
    (mvCount := 0; V.Nil)

  fun setValues1 (v : V.cl_val) : V.cl_val =
    (mvCount := 1; v)

  fun setValues2 (v0 : V.cl_val, v1 : V.cl_val) : V.cl_val =
    (Array.update (mvBuf, 1, v1);
     mvCount := 2;
     v0)

  fun setValues3 (v0 : V.cl_val, v1 : V.cl_val, v2 : V.cl_val) : V.cl_val =
    (Array.update (mvBuf, 1, v1);
     Array.update (mvBuf, 2, v2);
     mvCount := 3;
     v0)

  fun setValuesVec (vec : V.cl_val vector) : V.cl_val =
    let
      val n = Vector.length vec
    in
      if n = 0 then (mvCount := 0; V.Nil)
      else if n = 1 then (mvCount := 1; Vector.sub (vec, 0))
      else
        let
          val cnt = Int.min (n, multipleValuesLimit)
          fun fill i =
            if i >= cnt then ()
            else (Array.update (mvBuf, i, Vector.sub (vec, i)); fill (i + 1))
        in
          fill 1;
          mvCount := cnt;
          Vector.sub (vec, 0)
        end
    end

  fun setValuesList (xs : V.cl_val list) : V.cl_val =
    setValuesVec (Vector.fromList xs)

  fun getValuesList (primary : V.cl_val) : V.cl_val list =
    let
      val cnt = !mvCount
      val () = mvCount := 1
    in
      if cnt <= 0 then []
      else if cnt = 1 then [primary]
      else
        let
          fun collect (i, acc) =
            if i < 1 then primary :: acc
            else collect (i - 1, Array.sub (mvBuf, i) :: acc)
        in
          collect (Int.min (cnt, multipleValuesLimit) - 1, [])
        end
    end

  fun saveMV (primary : V.cl_val) : mv_snapshot =
    let
      val cnt = !mvCount
      val () = mvCount := 1
      fun collect (i, acc) =
        if i < 1 then acc
        else collect (i - 1, Array.sub (mvBuf, i) :: acc)
      val extra =
        if cnt <= 1 then []
        else collect (Int.min (cnt, multipleValuesLimit) - 1, [])
    in
      {count = cnt, primary = primary, extra = extra}
    end

  fun restoreMV ({count, primary, extra} : mv_snapshot) : V.cl_val =
    if count <= 0 then (mvCount := 0; V.Nil)
    else if count = 1 then (mvCount := 1; primary)
    else
      let
        fun fill (_, []) = ()
          | fill (i, x :: xs) =
              if i >= multipleValuesLimit then ()
              else (Array.update (mvBuf, i, x); fill (i + 1, xs))
      in
        fill (1, extra);
        mvCount := count;
        primary
      end

  (* ---- Built-in condition struct hierarchy ---- *)

  fun symOfCl (nm : string) : ClSym.sym =
    let val (s, _) = ClPackage.intern (V.pkgRegistry, nm, ClPackage.clPackage V.pkgRegistry) in s end

  val condDescs : (string * V.cl_struct_desc * string list) list =
    let
      val tbl : (string * V.cl_struct_desc * string list) list ref = ref []
      fun mkDesc (name : string, parentOpt : V.cl_struct_desc option, slots : string list) : V.cl_struct_desc =
        let
          val allSlots =
            case parentOpt of
              NONE => slots
            | SOME (V.ClStructDesc pd) =>
                let
                  val pSlots = Vector.foldr (fn (s, a) => ClSym.name s :: a) [] (#slotNames pd)
                  fun addMissing ([], acc) = List.rev acc
                    | addMissing (x :: xs, acc) =
                        if List.exists (fn y => y = x) pSlots then addMissing (xs, acc)
                        else addMissing (xs, x :: acc)
                in
                  pSlots @ addMissing (slots, [])
                end
          val desc = V.ClStructDesc {
            id = V.freshObjId (),
            name = symOfCl name,
            parent = parentOpt,
            slotNames = Vector.fromList (List.map symOfCl allSlots),
            printFn = NONE
          }
        in
          tbl := (name, desc, allSlots) :: !tbl;
          desc
        end
      val dCond = mkDesc ("CONDITION", NONE, [])
      val dSer = mkDesc ("SERIOUS-CONDITION", SOME dCond, [])
      val dSto = mkDesc ("STORAGE-CONDITION", SOME dSer, [])
      val dErr = mkDesc ("ERROR", SOME dSer, [])
      val dCtrl = mkDesc ("CONTROL-ERROR", SOME dErr, [])
      val dProg = mkDesc ("PROGRAM-ERROR", SOME dErr, [])
      val dType = mkDesc ("TYPE-ERROR", SOME dErr, ["DATUM", "EXPECTED-TYPE"])
      val dCell = mkDesc ("CELL-ERROR", SOME dErr, ["NAME"])
      val dUnbVar = mkDesc ("UNBOUND-VARIABLE", SOME dCell, [])
      val dUndefFn = mkDesc ("UNDEFINED-FUNCTION", SOME dCell, [])
      val dUnbSlot = mkDesc ("UNBOUND-SLOT", SOME dCell, ["INSTANCE"])
      val dArith = mkDesc ("ARITHMETIC-ERROR", SOME dErr, ["OPERATION", "OPERANDS"])
      val dDiv0 = mkDesc ("DIVISION-BY-ZERO", SOME dArith, [])
      val dFltOvf = mkDesc ("FLOATING-POINT-OVERFLOW", SOME dArith, [])
      val dFltUnf = mkDesc ("FLOATING-POINT-UNDERFLOW", SOME dArith, [])
      val dFltInex = mkDesc ("FLOATING-POINT-INEXACT", SOME dArith, [])
      val dFltInv = mkDesc ("FLOATING-POINT-INVALID-OPERATION", SOME dArith, [])
      val dFile = mkDesc ("FILE-ERROR", SOME dErr, ["PATHNAME"])
      val dStream = mkDesc ("STREAM-ERROR", SOME dErr, ["STREAM"])
      val dEof = mkDesc ("END-OF-FILE", SOME dStream, [])
      val dPkg = mkDesc ("PACKAGE-ERROR", SOME dErr, ["PACKAGE"])
      val dParse = mkDesc ("PARSE-ERROR", SOME dErr, [])
      val dReader = mkDesc ("READER-ERROR", SOME dParse, ["STREAM"])
      val dPrintNR = mkDesc ("PRINT-NOT-READABLE", SOME dErr, ["OBJECT"])
      val dWarn = mkDesc ("WARNING", SOME dCond, [])
      val dStyleWarn = mkDesc ("STYLE-WARNING", SOME dWarn, [])
      val dSimple = mkDesc ("SIMPLE-CONDITION", SOME dCond, ["FORMAT-CONTROL", "FORMAT-ARGUMENTS"])
      val dSimpleErr = mkDesc ("SIMPLE-ERROR", SOME dErr, ["FORMAT-CONTROL", "FORMAT-ARGUMENTS"])
      val dSimpleWarn = mkDesc ("SIMPLE-WARNING", SOME dWarn, ["FORMAT-CONTROL", "FORMAT-ARGUMENTS"])
      val dSimpleType = mkDesc ("SIMPLE-TYPE-ERROR", SOME dType, ["FORMAT-CONTROL", "FORMAT-ARGUMENTS"])
      val _ = (dSto, dCtrl, dProg, dUnbVar, dUndefFn, dUnbSlot, dDiv0, dFltOvf, dFltUnf,
               dFltInex, dFltInv, dFile, dEof, dPkg, dReader, dPrintNR, dStyleWarn,
               dSimple, dSimpleErr, dSimpleWarn, dSimpleType)
    in
      List.rev (!tbl)
    end

  fun conditionDesc (name : string) : V.cl_struct_desc option =
    case List.find (fn (nm, _, _) => nm = name) condDescs of
      SOME (_, d, _) => SOME d
    | NONE => NONE

  val condDescIds : int list =
    List.map (fn (_, V.ClStructDesc d, _) => #id d) condDescs

  fun isConditionStruct (V.Struct (V.ClStruct s)) : bool =
        let val V.ClStructDesc d = #desc s in
          List.exists (fn id => id = #id d) condDescIds
        end
    | isConditionStruct _ = false

  fun makeSimpleCondition (typeName : string, msg : string, slots : (string * V.cl_val) list) : V.cl_val =
    let
      val desc as V.ClStructDesc d =
        case conditionDesc typeName of
          SOME dc => dc
        | NONE => valOf (conditionDesc "SIMPLE-ERROR")
      val nSlots = Vector.length (#slotNames d)
      val arr = Array.array (nSlots, V.Nil)
      fun setSlot (sname : string, v : V.cl_val) : unit =
        let
          fun lp i =
            if i >= nSlots then ()
            else if ClSym.name (Vector.sub (#slotNames d, i)) = sname then Array.update (arr, i, v)
            else lp (i + 1)
        in
          lp 0
        end
    in
      setSlot ("FORMAT-CONTROL", V.makeString msg);
      setSlot ("FORMAT-ARGUMENTS", V.Nil);
      List.app setSlot slots;
      V.Struct (V.ClStruct {id = V.freshObjId (), desc = desc, slots = arr})
    end

  fun builtinSubtypeName (sub : string, sup : string) : bool =
    if sub = sup then true
    else if sup = "T" then true
    else if sup = "SIMPLE-CONDITION" andalso
            (sub = "SIMPLE-ERROR" orelse sub = "SIMPLE-WARNING" orelse sub = "SIMPLE-TYPE-ERROR") then true
    else if sup = "STREAM-ERROR" andalso sub = "READER-ERROR" then true
    else
      case conditionDesc sub of
        NONE => false
      | SOME d =>
          let
            fun walk (V.ClStructDesc r) =
              if ClSym.name (#name r) = sup then true
              else
                case #parent r of
                  NONE => false
                | SOME p => walk p
          in
            walk d
          end

  fun defaultCondSubtype (condVal : V.cl_val, typeSpec : V.cl_val) : bool =
    case typeSpec of
      V.Nil => false
    | _ =>
        let
          val supNameOpt =
            case V.resolveSym typeSpec of
              SOME s => SOME (ClSym.name s)
            | NONE => NONE
        in
          case (condVal, supNameOpt) of
            (V.Struct (V.ClStruct s), SOME supNm) =>
              let val V.ClStructDesc d = #desc s in
                builtinSubtypeName (ClSym.name (#name d), supNm)
              end
          | (_, SOME "T") => true
          | _ => false
        end

  type cond_subtype_hook = V.cl_val * V.cl_val -> bool
  val condSubtypeHook : cond_subtype_hook ref = ref defaultCondSubtype

  fun defaultMakeCond (ty : V.cl_val, args : V.cl_val list) : V.cl_val =
    let
      val tyName =
        case V.resolveSym ty of
          SOME s => ClSym.name s
        | NONE => "SIMPLE-ERROR"
      fun parseSlots [] = []
        | parseSlots [x] = []
        | parseSlots (k :: v :: rest) =
            (case V.resolveSym k of
               SOME s => (ClSym.name s, v) :: parseSlots rest
             | NONE => parseSlots rest)
      val (msg, slots) =
        case args of
          [] => (tyName, [])
        | [V.Arr a] =>
            (case a of V.ClArray r =>
               if #elemType r = V.ElemChar orelse #elemType r = V.ElemNil then (V.strToUtf8 a, [])
               else (tyName, []))
        | (k :: _) =>
            (case V.resolveSym k of
               SOME s =>
                 if ClSym.isKeyword s then
                   let
                     val ss = parseSlots args
                     val msgStr =
                       case List.find (fn (nm, _) => nm = "FORMAT-CONTROL") ss of
                         SOME (_, V.Arr a) =>
                           (case a of V.ClArray r =>
                              if #elemType r = V.ElemChar orelse #elemType r = V.ElemNil then V.strToUtf8 a
                              else tyName)
                       | _ => tyName
                   in
                     (msgStr, ss)
                   end
                 else (tyName, [])
             | NONE => (tyName, []))
    in
      makeSimpleCondition (tyName, msg, slots)
    end

  type make_condition_hook = V.cl_val * V.cl_val list -> V.cl_val
  type debugger_hook = V.cl_val * V.cl_restart list -> V.cl_val
  val makeConditionHook : make_condition_hook ref = ref defaultMakeCond
  val debuggerHook : debugger_hook option ref = ref NONE

  type eval_hook = V.cl_val -> V.cl_val
  type load_hook = V.cl_val vector -> V.cl_val
  type compile_hook = V.cl_val vector -> V.cl_val
  type compile_file_hook = V.cl_val vector -> V.cl_val
  type macroexpand_hook = V.cl_val vector -> V.cl_val
  type read_eval_hook = V.cl_val -> V.cl_val

  fun condMatchesType (condVal : V.cl_val, typeSpec : V.cl_val) : bool =
    !condSubtypeHook (condVal, typeSpec)

  (* ---- Uniform callable invocation ---- *)

  and unwrapFun (V.FunNamed (_, f)) = unwrapFun f
    | unwrapFun f = f

  and failCond (msg : string, ty : string, slots : (string * V.cl_val) list) : exn =
    (signal (makeSimpleCondition (ty, msg, slots));
     let val c = makeSimpleCondition (ty, msg, slots) in
       (case !debuggerHook of
          SOME dbgFn => ignore (dbgFn (c, computeRestarts (SOME c)))
        | NONE => ());
       ClCondition c
     end)

  and toFun (v : V.cl_val) : V.cl_fun =
    case v of
      V.Fun f => f
    | V.Clos (V.ClClosInstance inst) =>
        (case !(#funcallable inst) of
           SOME f => f
         | NONE => raise (failCond ("Object is not a function", "TYPE-ERROR", [("DATUM", v), ("EXPECTED-TYPE", V.internCl "FUNCTION")])))
    | _ =>
        (case V.resolveSym v of
           SOME s =>
             if ClSym.isMacro s orelse ClSym.isSpecialOp s then
               raise (failCond ("Undefined function: " ^ ClSym.name s, "UNDEFINED-FUNCTION", [("NAME", v)]))
             else
               let
                 val fnVal =
                   ClSym.symbolFunction (V.symRegistry, s)
                   handle ClSym.UndefinedFunction _ =>
                     raise (failCond ("Undefined function: " ^ ClSym.name s, "UNDEFINED-FUNCTION", [("NAME", v)]))
               in
                 case fnVal of
                   V.Fun f => f
                 | V.Clos (V.ClClosInstance inst) =>
                     (case !(#funcallable inst) of
                        SOME f => f
                      | NONE => raise (failCond ("Object is not a function", "TYPE-ERROR", [("DATUM", fnVal), ("EXPECTED-TYPE", V.internCl "FUNCTION")])))
                 | _ => raise (failCond ("Object is not a function", "TYPE-ERROR", [("DATUM", fnVal), ("EXPECTED-TYPE", V.internCl "FUNCTION")]))
               end
         | NONE =>
             raise (failCond ("Object is not a function", "TYPE-ERROR", [("DATUM", v), ("EXPECTED-TYPE", V.internCl "FUNCTION")])))

  and callFun0 (f : V.cl_fun) : V.cl_val =
    case unwrapFun f of
      V.Fun0 g => g ()
    | V.FunN g => g (Vector.fromList [])
    | _ => raise (failCond ("Wrong number of arguments: expected 0", "PROGRAM-ERROR", []))

  and callFun1 (f : V.cl_fun, a1 : V.cl_val) : V.cl_val =
    case unwrapFun f of
      V.Fun1 g => g a1
    | V.FunN g => g (Vector.fromList [a1])
    | _ => raise (failCond ("Wrong number of arguments: expected 1", "PROGRAM-ERROR", []))

  and callFun2 (f : V.cl_fun, a1 : V.cl_val, a2 : V.cl_val) : V.cl_val =
    case unwrapFun f of
      V.Fun2 g => g (a1, a2)
    | V.FunN g => g (Vector.fromList [a1, a2])
    | _ => raise (failCond ("Wrong number of arguments: expected 2", "PROGRAM-ERROR", []))

  and callFun3 (f : V.cl_fun, a1 : V.cl_val, a2 : V.cl_val, a3 : V.cl_val) : V.cl_val =
    case unwrapFun f of
      V.Fun3 g => g (a1, a2, a3)
    | V.FunN g => g (Vector.fromList [a1, a2, a3])
    | _ => raise (failCond ("Wrong number of arguments: expected 3", "PROGRAM-ERROR", []))

  and callFun4 (f : V.cl_fun, a1 : V.cl_val, a2 : V.cl_val, a3 : V.cl_val, a4 : V.cl_val) : V.cl_val =
    case unwrapFun f of
      V.Fun4 g => g (a1, a2, a3, a4)
    | V.FunN g => g (Vector.fromList [a1, a2, a3, a4])
    | _ => raise (failCond ("Wrong number of arguments: expected 4", "PROGRAM-ERROR", []))

  and callFunN (f : V.cl_fun, args : V.cl_val vector) : V.cl_val =
    case Vector.length args of
      0 => callFun0 f
    | 1 => callFun1 (f, Vector.sub (args, 0))
    | 2 => callFun2 (f, Vector.sub (args, 0), Vector.sub (args, 1))
    | 3 => callFun3 (f, Vector.sub (args, 0), Vector.sub (args, 1), Vector.sub (args, 2))
    | 4 => callFun4 (f, Vector.sub (args, 0), Vector.sub (args, 1), Vector.sub (args, 2), Vector.sub (args, 3))
    | _ =>
        case unwrapFun f of
          V.FunN g => g args
        | _ => raise (failCond ("Wrong number of arguments: got " ^ Int.toString (Vector.length args), "PROGRAM-ERROR", []))

  and callVal (v : V.cl_val, args : V.cl_val vector) : V.cl_val =
    callFunN (toFun v, args)

  (* ---- Signals, errors, and restarts ---- *)

  and signal (condVal : V.cl_val) : V.cl_val =
    let
      val saved = !handlerStack
      fun tryClusters [] = V.Nil
        | tryClusters (cluster :: outer) =
            let
              fun tryEntries [] = tryClusters outer
                | tryEntries ({condType, handler} :: rest) =
                    if condMatchesType (condVal, condType) then (
                      handlerStack := outer;
                      (ignore (callFun1 (handler, condVal));
                       handlerStack := saved)
                      handle ex => (handlerStack := saved; raise ex);
                      tryEntries rest
                    ) else
                      tryEntries rest
            in
              tryEntries cluster
            end
    in
      tryClusters saved
    end

  and errorImpl (condVal : V.cl_val) : unit =
    let
      val _ = signal condVal
    in
      case !debuggerHook of
        SOME dbgFn => ignore (dbgFn (condVal, computeRestarts (SOME condVal)))
      | NONE => ();
      raise ClCondition condVal
    end

  and cerror (continueMsg : string, condVal : V.cl_val) : V.cl_val =
    let
      val tok = freshToken ()
      val contRestart = V.ClRestart {
        id = V.freshObjId (),
        name = symOfCl "CONTINUE",
        function = V.FunN (fn _ => raise ClExit (tok, V.Nil)),
        interactive = NONE,
        report = SOME (V.Fun1 (fn _ => V.makeString continueMsg)),
        test = NONE,
        conditions = ref [condVal]
      }
      val saved = !restartStack
      val () = restartStack := [contRestart] :: saved
      fun pop () = restartStack := saved
    in
      (errorImpl condVal; pop (); V.Nil)
      handle ClExit (t, v) => (pop (); if t = tok then v else raise ClExit (t, v))
           | ex => (pop (); raise ex)
    end

  and warn (condVal : V.cl_val) : V.cl_val =
    let
      val tok = freshToken ()
      val muffleRestart = V.ClRestart {
        id = V.freshObjId (),
        name = symOfCl "MUFFLE-WARNING",
        function = V.Fun0 (fn () => raise ClExit (tok, V.Nil)),
        interactive = NONE,
        report = NONE,
        test = NONE,
        conditions = ref [condVal]
      }
      val saved = !restartStack
      val () = restartStack := [muffleRestart] :: saved
      fun pop () = restartStack := saved
    in
      (ignore (signal condVal);
       pop ();
       TextIO.output (TextIO.stdErr, "; Warning signalled\n");
       V.Nil)
      handle ClExit (t, v) => (pop (); if t = tok then v else raise ClExit (t, v))
           | ex => (pop (); raise ex)
    end

  and restartVisible (V.ClRestart r : V.cl_restart, condOpt : V.cl_val option) : bool =
    let
      val condOk =
        case (condOpt, !(#conditions r)) of
          (NONE, _) => true
        | (SOME _, []) => true
        | (SOME c, cs) => List.exists (fn c2 => E.eq (c, c2)) cs
      val testOk =
        case #test r of
          NONE => true
        | SOME tf =>
            let val arg = case condOpt of NONE => V.Nil | SOME c => c in
              V.isTruthy (callFun1 (tf, arg))
            end
    in
      condOk andalso testOk
    end

  and computeRestarts (condOpt : V.cl_val option) : V.cl_restart list =
    let
      val all = List.concat (!restartStack)
    in
      List.filter (fn r => restartVisible (r, condOpt)) all
    end

  and findRestart (designator : V.cl_val, condOpt : V.cl_val option) : V.cl_restart option =
    case designator of
      V.Restart (r as V.ClRestart _) =>
        if List.exists (fn (V.ClRestart r2) => #id r2 =
            (case r of V.ClRestart rr => #id rr)) (computeRestarts condOpt)
        then SOME r
        else NONE
    | _ =>
        case V.resolveSym designator of
          NONE => NONE
        | SOME sym =>
            List.find (fn (V.ClRestart r) => ClSym.equal (#name r, sym)) (computeRestarts condOpt)

  and invokeRestart (designator : V.cl_val, args : V.cl_val list) : V.cl_val =
    case findRestart (designator, NONE) of
      SOME (V.ClRestart r) => callFunN (#function r, Vector.fromList args)
    | NONE => raise (failCond ("Restart is not active", "CONTROL-ERROR", []))

  fun error (condVal : V.cl_val) : 'a =
    (errorImpl condVal; raise ClCondition condVal)

  val evalStubMsg = "eval/compile support layer not linked (bin/rlisp.eval.layer required)"
  fun evalStubErr () : 'a =
    error (makeSimpleCondition ("CONTROL-ERROR", evalStubMsg, []))

  val evalHook : eval_hook ref = ref (fn _ => evalStubErr ())
  val loadHook : load_hook ref = ref (fn _ => evalStubErr ())
  val compileHook : compile_hook ref = ref (fn _ => evalStubErr ())
  val compileFileHook : compile_file_hook ref = ref (fn _ => evalStubErr ())
  val macroexpandHook : macroexpand_hook ref = ref (fn _ => evalStubErr ())
  val readEvalHook : read_eval_hook ref = ref (fn _ => evalStubErr ())

  fun withHandlerBind (cluster : handler_entry list, thunk : unit -> 'a) : 'a =
    let
      val saved = !handlerStack
      val () = handlerStack := cluster :: saved
    in
      (thunk () before handlerStack := saved)
      handle ex => (handlerStack := saved; raise ex)
    end

  and withRestartBind (cluster : V.cl_restart list, thunk : unit -> 'a) : 'a =
    let
      val saved = !restartStack
      val () = restartStack := cluster :: saved
    in
      (thunk () before restartStack := saved)
      handle ex => (restartStack := saved; raise ex)
    end

  and withConditionRestarts (condVal : V.cl_val, restarts : V.cl_restart list, thunk : unit -> 'a) : 'a =
    let
      val () = List.app (fn (V.ClRestart r) => #conditions r := condVal :: !(#conditions r)) restarts
      fun pop () =
        List.app (fn (V.ClRestart r) =>
          #conditions r := List.filter (fn c => not (E.eq (c, condVal))) (!(#conditions r))) restarts
    in
      (thunk () before pop ())
      handle ex => (pop (); raise ex)
    end

  (* ---- Dynamic extents & CATCH / THROW ---- *)

  fun enterExtent () : int * bool ref = (freshToken (), ref true)

  fun exitExtent (tok : int, alive : bool ref, v : V.cl_val) : 'a =
    if !alive then raise ClExit (tok, v)
    else error (makeSimpleCondition ("CONTROL-ERROR", "Non-local exit attempted on expired BLOCK or TAGBODY extent", []))

  fun pushCatch (tag : V.cl_val) : int * (int * V.cl_val) list =
    let
      val tok = freshToken ()
      val saved = !catchStack
    in
      catchStack := (tok, tag) :: saved;
      (tok, saved)
    end

  fun popCatch (saved : (int * V.cl_val) list) : unit =
    catchStack := saved

  fun throwTo (tag : V.cl_val, v : V.cl_val) : 'a =
    let
      fun findMatch [] = NONE
        | findMatch ((tok, t) :: rest) =
            if E.eq (t, tag) then SOME tok else findMatch rest
    in
      case findMatch (!catchStack) of
        SOME tok => raise ClThrow (tok, v)
      | NONE => error (makeSimpleCondition ("CONTROL-ERROR", "THROW to unknown catch tag", []))
    end
end
