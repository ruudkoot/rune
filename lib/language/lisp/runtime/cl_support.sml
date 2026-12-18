(* Flat monomorphic runtime support ABI (`cl_support_sig.sml`).

   Implements: CL_SUPPORT *)
structure ClSupport :> CL_SUPPORT =
struct
  structure V = ClVal
  structure N = ClNum
  structure E = ClEqual
  structure Sp = ClSpecial
  structure C = ClControl
  structure A = ClArray
  structure St = ClSubtype
  structure Strm = ClStream
  structure Pr = ClPrims

  type eval_hook = C.eval_hook
  type load_hook = C.load_hook
  type compile_hook = C.compile_hook
  type compile_file_hook = C.compile_file_hook
  type macroexpand_hook = C.macroexpand_hook
  type read_eval_hook = C.read_eval_hook

  val evalHook : eval_hook ref = C.evalHook
  val loadHook : load_hook ref = C.loadHook
  val compileHook : compile_hook ref = C.compileHook
  val compileFileHook : compile_file_hook ref = C.compileFileHook
  val macroexpandHook : macroexpand_hook ref = C.macroexpandHook
  val readEvalHook : read_eval_hook ref = C.readEvalHook

  (* ---- Lifecycle, tags, and multiple values ---- *)

  fun bindPrimFuns () : unit =
    let
      val clPkg = ClPackage.clPackage V.pkgRegistry
    in
      List.app (fn nm =>
        if String.isPrefix "$" nm then ()
        else
          let
            val upper = String.map Char.toUpper nm
            val (sym, _) = ClPackage.intern (V.pkgRegistry, upper, clPkg)
          in
            if ClSym.fboundp (V.symRegistry, sym) then ()
            else
              ClSym.setSymbolFunction (V.symRegistry, sym,
                V.Fun (V.FunN (fn args =>
                  Pr.callPrim (nm, Vector.foldr op:: [] args))))
          end) (Pr.primNames ())
    end

  fun rt_init () : unit =
    (C.reset ();
     Sp.reset ();
     Strm.resetStandardStreams ();
     bindPrimFuns ())

  fun rt_val_tag (v : V.cl_val) : int = V.valTag v
  fun rt_real_tag (r : V.cl_real) : int = V.realTag r
  fun rt_mv_count_ref () : int ref = C.mvCount
  fun rt_mv_buf () : V.cl_val array = C.mvBuf

  fun rt_values_list (lst : V.cl_val) : V.cl_val =
    case V.listToSml lst of
      SOME xs => C.setValuesList xs
    | NONE => C.error (C.makeSimpleCondition ("TYPE-ERROR", "values-list: expected proper list", [("DATUM", lst), ("EXPECTED-TYPE", V.internCl "LIST")]))

  fun rt_values_vec (vec : V.cl_val vector) : V.cl_val =
    C.setValuesVec vec

  fun rt_mv_capture (primary : V.cl_val) : V.cl_val =
    V.smlToList (C.getValuesList primary)

  datatype mv_carrier = MvCarrier of C.mv_snapshot
  exception ExMvCarrier of mv_carrier

  fun rt_mv_save (primary : V.cl_val) : V.cl_val =
    let
      val snap = C.saveMV primary
      val ex = ExMvCarrier (MvCarrier snap)
    in
      V.Stream (V.ClStream {
        id = V.freshObjId (),
        dir = V.StreamProbe,
        elemType = V.StreamChar,
        closed = ref true,
        unreadChars = ref [],
        unreadBytes = ref [],
        column = ref 0,
        backing = V.StreamGray ex
      })
    end

  fun rt_mv_restore (carrier : V.cl_val) : V.cl_val =
    case carrier of
      V.Stream (V.ClStream {backing = V.StreamGray (ExMvCarrier (MvCarrier snap)), ...}) =>
        C.restoreMV snap
    | _ => carrier

  (* ---- Symbols, packages, and shallow SPECIAL trail ---- *)

  fun rt_intern_cl (name : string) : V.cl_val = V.internCl name
  fun rt_intern_kw (name : string) : V.cl_val = V.internKw name

  fun rt_intern_in (vec : string vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_intern_in: expected #[pkg, sym]", []))
    else
      let
        val pkgName = Vector.sub (vec, 0)
        val symName = Vector.sub (vec, 1)
      in
        case ClPackage.findPackage (V.pkgRegistry, pkgName) of
          SOME pkg =>
            let val (s, _) = ClPackage.intern (V.pkgRegistry, symName, pkg) in
              V.symToVal s
            end
        | NONE =>
            let
              val pkg = ClPackage.makePackage (V.pkgRegistry, {
                name = pkgName,
                nicknames = [],
                use = []
              })
              val (s, _) = ClPackage.intern (V.pkgRegistry, symName, pkg)
            in
              V.symToVal s
            end
      end

  fun rt_make_uninterned (name : string) : V.cl_val = V.makeUninterned name

  fun symCellOf (v : V.cl_val) : V.cl_val ClSym.cell =
    case V.resolveSym v of
      SOME s => ClSym.cellOf (V.symRegistry, s)
    | NONE => C.error (C.makeSimpleCondition ("TYPE-ERROR", "Expected symbol", [("DATUM", v), ("EXPECTED-TYPE", V.internCl "SYMBOL")]))

  fun rt_sym_val_ref (symVal : V.cl_val) : V.cl_val ref =
    ClSym.cellValRef (symCellOf symVal)

  fun rt_sym_val (symVal : V.cl_val) : V.cl_val =
    let val cell = symCellOf symVal in
      case Sp.getSpecialVal cell of
        SOME v => v
      | NONE => C.error (C.makeSimpleCondition ("UNBOUND-VARIABLE", "Unbound variable", [("NAME", symVal)]))
    end

  fun rt_set_sym_val (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_set_sym_val: expected 2 arguments", []))
    else
      let
        val symVal = Vector.sub (vec, 0)
        val newVal = Vector.sub (vec, 1)
        val cell = symCellOf symVal
      in
        Sp.setSpecialVal (cell, newVal)
        handle Sp.ConstantBinding _ =>
          C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "Cannot assign constant symbol", []))
      end

  fun rt_sym_fun (symVal : V.cl_val) : V.cl_val =
    let val cell = symCellOf symVal in
      ClSym.symbolFunction (V.symRegistry, ClSym.cellSym cell)
      handle ClSym.UndefinedFunction _ =>
        C.error (C.makeSimpleCondition ("UNDEFINED-FUNCTION", "Undefined function", [("NAME", symVal)]))
    end

  fun rt_set_sym_fun (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_set_sym_fun: expected 2 arguments", []))
    else
      let
        val symVal = Vector.sub (vec, 0)
        val fnVal = Vector.sub (vec, 1)
        val cell = symCellOf symVal
      in
        ClPrims.unregisterRuntimeMacro (ClSym.cellSym cell);
        ClSym.setSymbolFunction (V.symRegistry, ClSym.cellSym cell, fnVal);
        fnVal
      end

  fun rt_sym_setf_fun (symVal : V.cl_val) : V.cl_val =
    let val cell = symCellOf symVal in
      ClSym.symbolSetfFunction (V.symRegistry, ClSym.cellSym cell)
      handle ClSym.UndefinedFunction _ =>
        C.error (C.makeSimpleCondition ("UNDEFINED-FUNCTION", "Undefined (SETF ...) function",
          [("NAME", V.smlToList [V.internCl "SETF", symVal])]))
    end

  fun rt_set_sym_setf_fun (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_set_sym_setf_fun: expected 2 arguments", []))
    else
      let
        val symVal = Vector.sub (vec, 0)
        val fnVal = Vector.sub (vec, 1)
        val cell = symCellOf symVal
      in
        ClSym.setSymbolSetfFunction (V.symRegistry, ClSym.cellSym cell, fnVal);
        fnVal
      end

  fun rt_spec_mark () : int = Sp.mark ()

  fun rt_spec_push (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_spec_push: expected 2 arguments", []))
    else
      let
        val symVal = Vector.sub (vec, 0)
        val newVal = Vector.sub (vec, 1)
        val cell = symCellOf symVal
      in
        ignore (Sp.pushBinding (cell, newVal)
          handle Sp.ConstantBinding _ =>
            C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "Cannot dynamically bind constant symbol", [])));
        V.Nil
      end

  fun rt_spec_unwind (m : int) : unit = Sp.unwindTo m

  fun rt_progv (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 3 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_progv: expected 3 arguments", []))
    else
      let
        val symsVal = Vector.sub (vec, 0)
        val valsVal = Vector.sub (vec, 1)
        val thunkVal = Vector.sub (vec, 2)
        val syms =
          case V.listToSml symsVal of
            SOME xs => List.map symCellOf xs
          | NONE => C.error (C.makeSimpleCondition ("TYPE-ERROR", "PROGV symbols must be proper list", [("DATUM", symsVal), ("EXPECTED-TYPE", V.internCl "LIST")]))
        val vals =
          case V.listToSml valsVal of
            SOME xs => xs
          | NONE => C.error (C.makeSimpleCondition ("TYPE-ERROR", "PROGV values must be proper list", [("DATUM", valsVal), ("EXPECTED-TYPE", V.internCl "LIST")]))
        val f = C.toFun thunkVal
      in
        Sp.progv (syms, vals, fn () => C.callFun0 f)
        handle Sp.ConstantBinding _ =>
          C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "Cannot bind constant symbol in PROGV", []))
      end

  (* ---- Direct-style control & catch/throw ---- *)

  fun rt_fresh_token () : int = C.freshToken ()

  fun rt_make_exit_exn (vec : V.cl_val vector) : exn =
    if Vector.length vec <> 2 then
      C.ClCondition (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_make_exit_exn: expected 2 arguments", []))
    else
      case Vector.sub (vec, 0) of
        V.Fixnum tok => C.ClExit (tok, Vector.sub (vec, 1))
      | _ => C.ClCondition (C.makeSimpleCondition ("CONTROL-ERROR", "Invalid exit token", []))

  fun rt_exn_is_exit (C.ClExit (tok, _)) : int = tok
    | rt_exn_is_exit _ = ~1

  fun rt_exn_exit_val (C.ClExit (_, v)) : V.cl_val = v
    | rt_exn_exit_val _ = V.Nil

  fun rt_raise_expired_exit (msg : string) : V.cl_val =
    C.error (C.makeSimpleCondition ("CONTROL-ERROR", msg, []))

  fun rt_catch_push (tag : V.cl_val) : int =
    let val (tok, _) = C.pushCatch tag in
      tok
    end

  fun rt_catch_pop (tok : int) : unit =
    let
      fun dropTo [] = []
        | dropTo ((t, x) :: rest) =
            if t = tok then rest else dropTo rest
    in
      C.popCatch (dropTo (!C.catchStack))
    end

  fun rt_make_throw_exn (vec : V.cl_val vector) : exn =
    if Vector.length vec <> 2 then
      C.ClCondition (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_make_throw_exn: expected 2 arguments", []))
    else
      let
        val tag = Vector.sub (vec, 0)
        val v = Vector.sub (vec, 1)
        fun findMatch [] = NONE
          | findMatch ((tok, t) :: rest) =
              if E.eq (t, tag) then SOME tok else findMatch rest
      in
        case findMatch (!C.catchStack) of
          SOME tok => C.ClThrow (tok, v)
        | NONE =>
            let val _ = C.error (C.makeSimpleCondition ("CONTROL-ERROR", "THROW to unknown catch tag", [])) in
              C.ClCondition V.Nil
            end
      end

  fun rt_exn_is_throw (C.ClThrow (tok, _)) : int = tok
    | rt_exn_is_throw _ = ~1

  fun rt_exn_throw_val (C.ClThrow (_, v)) : V.cl_val = v
    | rt_exn_throw_val _ = V.Nil

  fun rt_handler_bind (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_handler_bind: expected 2 arguments", []))
    else
      Pr.callPrim ("$handler-bind", [Vector.sub (vec, 0), Vector.sub (vec, 1)])

  fun rt_restart_bind (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_restart_bind: expected 2 arguments", []))
    else
      Pr.callPrim ("$restart-bind", [Vector.sub (vec, 0), Vector.sub (vec, 1)])

  fun rt_signal (condVal : V.cl_val) : V.cl_val = C.signal condVal
  fun rt_error (condVal : V.cl_val) : V.cl_val = C.error condVal

  fun rt_invoke_restart (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec < 1 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_invoke_restart: expected at least 1 argument", []))
    else
      let
        val d = Vector.sub (vec, 0)
        fun tail (i, acc) =
          if i < 1 then acc else tail (i - 1, Vector.sub (vec, i) :: acc)
      in
        C.invokeRestart (d, tail (Vector.length vec - 1, []))
      end

  (* ---- Function application, literals, equality, primitives, I/O ---- *)

  fun vecSlice (vec : V.cl_val vector, start : int) : V.cl_val vector =
    Vector.tabulate (Vector.length vec - start, fn i => Vector.sub (vec, start + i))

  fun vecToListFrom (vec : V.cl_val vector, start : int) : V.cl_val list =
    let
      fun lp (i, acc) =
        if i < start then acc
        else lp (i - 1, Vector.sub (vec, i) :: acc)
    in
      lp (Vector.length vec - 1, [])
    end

  fun rt_funcall (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec < 1 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "funcall: expected function", []))
    else
      C.callVal (Vector.sub (vec, 0), vecSlice (vec, 1))

  fun rt_apply (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec < 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "apply: expected function and argument list", []))
    else
      Pr.callPrim ("apply", vecToListFrom (vec, 0))

  fun rt_prim_call (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec < 1 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_prim_call: missing primitive name", []))
    else
      let
        val nm =
          case Vector.sub (vec, 0) of
            V.Arr a =>
              if A.isString a then A.stringToUtf8 a
              else C.error (C.makeSimpleCondition ("TYPE-ERROR", "rt_prim_call: expected string/symbol name", []))
          | v =>
              case V.resolveSym v of
                SOME s => String.map Char.toLower (ClSym.name s)
              | NONE => C.error (C.makeSimpleCondition ("TYPE-ERROR", "rt_prim_call: expected string/symbol name", []))
      in
        Pr.callPrim (nm, vecToListFrom (vec, 1))
      end

  fun rt_make_bignum (s : string) : V.cl_val =
    let val sml = String.map (fn #"-" => #"~" | c => c) s in
      case IntInf.fromString sml of
        SOME z => V.intInfToVal z
      | NONE => C.error (C.makeSimpleCondition ("PARSE-ERROR", "Invalid integer literal: " ^ s, []))
    end

  fun rt_make_rat (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_make_rat: expected 2 arguments", []))
    else
      case (V.valToIntInf (Vector.sub (vec, 0)), V.valToIntInf (Vector.sub (vec, 1))) of
        (SOME n, SOME d) =>
          if IntInf.compare (d, IntInf.fromInt 0) = EQUAL then
            C.error (C.makeSimpleCondition ("DIVISION-BY-ZERO", "Ratio denominator is zero", []))
          else V.ratToVal (Rational.make (n, d))
      | _ => C.error (C.makeSimpleCondition ("TYPE-ERROR", "rt_make_rat: expected integers", []))

  fun rt_make_complex (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_make_complex: expected 2 arguments", []))
    else
      Pr.callPrim ("complex", [Vector.sub (vec, 0), Vector.sub (vec, 1)])

  fun rt_make_string (s : string) : V.cl_val = V.makeString s

  fun rt_make_bitvec (vec : bool vector) : V.cl_val =
    V.Arr (A.makeBitVector (Vector.foldr op:: [] vec))

  fun rt_parse_namestring (s : string) : V.cl_val =
    V.Pathname (ClPathname.parseNamestring s)

  fun rt_eq (vec : V.cl_val vector) : bool =
    Vector.length vec = 2 andalso E.eq (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_eql (vec : V.cl_val vector) : bool =
    Vector.length vec = 2 andalso E.eql (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_equal (vec : V.cl_val vector) : bool =
    Vector.length vec = 2 andalso E.equal (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_equalp (vec : V.cl_val vector) : bool =
    Vector.length vec = 2 andalso E.equalp (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_obj_id (v : V.cl_val) : int = V.objId v
  fun rt_sxhash (v : V.cl_val) : int = E.sxhash v

  fun rt_num_add vec = Pr.callPrim ("+", vecToListFrom (vec, 0))
  fun rt_num_sub vec = Pr.callPrim ("-", vecToListFrom (vec, 0))
  fun rt_num_mul vec = Pr.callPrim ("*", vecToListFrom (vec, 0))
  fun rt_num_div vec = Pr.callPrim ("/", vecToListFrom (vec, 0))
  fun rt_num_eq vec = V.isTruthy (Pr.callPrim ("=", vecToListFrom (vec, 0)))
  fun rt_num_lt vec = V.isTruthy (Pr.callPrim ("<", vecToListFrom (vec, 0)))
  fun rt_num_gt vec = V.isTruthy (Pr.callPrim (">", vecToListFrom (vec, 0)))
  fun rt_num_le vec = V.isTruthy (Pr.callPrim ("<=", vecToListFrom (vec, 0)))
  fun rt_num_ge vec = V.isTruthy (Pr.callPrim (">=", vecToListFrom (vec, 0)))

  fun rt_typep (vec : V.cl_val vector) : bool =
    Vector.length vec = 2 andalso St.typep (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_subtypep (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_subtypep: expected 2 arguments", []))
    else
      Pr.callPrim ("subtypep", [Vector.sub (vec, 0), Vector.sub (vec, 1)])

  fun rt_type_of (v : V.cl_val) : V.cl_val = St.typeOf v

  fun rt_coerce (vec : V.cl_val vector) : V.cl_val =
    if Vector.length vec <> 2 then
      C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "rt_coerce: expected 2 arguments", []))
    else
      St.coerce (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_format_val (v : V.cl_val) : string = Strm.formatSimple v

  fun rt_print_val (v : V.cl_val) : V.cl_val =
    Pr.callPrim ("print", [v])

  fun rt_flush_streams () : unit =
    (Strm.finishOutput (Strm.currentStandardOutput ());
     Strm.finishOutput (Strm.currentErrorOutput ());
     TextIO.flushOut TextIO.stdOut;
     TextIO.flushOut TextIO.stdErr)

  fun rt_exit (v : V.cl_val) : unit =
    let
      val code =
        case v of
          V.Nil => 0
        | V.Fixnum n => IntInf.toInt (IntInf.mod (IntInf.fromInt n, IntInf.fromInt 256))
        | V.Bignum z => IntInf.toInt (IntInf.mod (z, IntInf.fromInt 256))
        | _ => 0
    in
      rt_flush_streams ();
      if code = 0 then OS.Process.exit OS.Process.success
      else if code = 1 then OS.Process.exit OS.Process.failure
      else ((Posix.Process.exit (Word8.fromInt code)) handle _ => OS.Process.exit OS.Process.failure)
    end

  (* ---- Eval / compile / macroexpand reverse-hook entrypoints ---- *)

  fun rt_eval form = !evalHook form
  fun rt_load vec = !loadHook vec
  fun rt_compile vec = !compileHook vec
  fun rt_compile_file vec = !compileFileHook vec
  fun rt_macroexpand vec = !macroexpandHook vec
  fun rt_read_eval form = !readEvalHook form
end
