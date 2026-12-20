(** Runtime bridge wiring `ClSupport` reverse hooks to `ClReader`, `ClExpand`,
 * `ClCore`, `ClFasl`, and `ClInterp`.
 *
 * Area: Compiler and languages
 *)
(* Implements: CL_EVAL_BRIDGE *)
structure ClEvalBridge :> CL_EVAL_BRIDGE =
struct
  structure V = ClVal
  structure Sp = ClSpecial
  structure C = ClControl
  structure E = ClEqual
  structure N = ClNum
  structure A = ClArray
  structure H = ClHashtab
  structure Strm = ClStream
  structure P = ClPackage
  structure Sym = ClSym
  structure S = ClSource
  structure Rt = ClReadtable
  structure R = ClReader
  structure Core = ClCore
  structure CoreText = ClCoreText
  structure Fasl = ClFasl
  structure I = ClInterp
  structure Ex = ClExpand

  (* Opaque payload exceptions stored inside `ClInterp.VOpaque`. *)
  exception BridgeOpaqueVal of V.cl_val
  exception BridgeOpaqueExtent of int * bool ref
  exception BridgeReadtable of R.spanned Rt.readtable
  exception BridgeStreamOps of R.spanned Rt.stream_ops

  (* ---- Bridge state ---- *)

  val bridgeOpaqueNext : int ref = ref 0
  val bridgeOpaqueGenCap : int = 20000
  val bridgeOpaqueCurCount : int ref = ref 0
  val bridgeOpaqueCurGen : V.cl_val IntMap.map ref = ref IntMap.empty
  val bridgeOpaquePrevGen : V.cl_val IntMap.map ref = ref IntMap.empty
  val bridgeOpaquePinned : V.cl_val IntMap.map ref = ref IntMap.empty
  val rewriteLamDepth : int ref = ref 0
  val compiledFunUids : IntSet.set ref = ref IntSet.empty

  val bridgeConsNext : int ref = ref ~1000000000
  type bridge_cons_entry = {
    vhd : V.cl_val ref,
    vtl : V.cl_val ref,
    cv : V.cl_val,
    lastVhd : V.cl_val ref,
    lastVtl : V.cl_val ref
  }
  val bridgeConsGenCap : int = 100000
  val bridgeConsCurCount : int ref = ref 0
  val bridgeConsCurGen : bridge_cons_entry IntMap.map ref = ref IntMap.empty
  val bridgeConsPrevGen : bridge_cons_entry IntMap.map ref = ref IntMap.empty

  fun bridgeConsInsert (nid : int, entry : bridge_cons_entry) : unit =
    (if !bridgeConsCurCount >= bridgeConsGenCap then
       (bridgeConsPrevGen := !bridgeConsCurGen;
        bridgeConsCurGen := IntMap.empty;
        bridgeConsCurCount := 0)
     else ();
     bridgeConsCurGen := IntMap.insert (!bridgeConsCurGen, nid, entry);
     bridgeConsCurCount := !bridgeConsCurCount + 1)

  fun bridgeConsFind (nid : int) : bridge_cons_entry option =
    case IntMap.find (!bridgeConsCurGen, nid) of
      SOME r => SOME r
    | NONE => IntMap.find (!bridgeConsPrevGen, nid)

  val bridgeUninternedIdNext : int ref = ref ~500000000
  val bridgeUninternedGenCap : int = 40000
  val bridgeUninternedCurCount : int ref = ref 0
  val bridgeUninternedSymCur : Sym.sym IntMap.map ref = ref IntMap.empty
  val bridgeUninternedSymPrev : Sym.sym IntMap.map ref = ref IntMap.empty
  val bridgeInterpIdCur : int IntMap.map ref = ref IntMap.empty
  val bridgeInterpIdPrev : int IntMap.map ref = ref IntMap.empty

  fun bridgeUninternedRotateIfFull () : unit =
    if !bridgeUninternedCurCount >= bridgeUninternedGenCap then
      (bridgeUninternedSymPrev := !bridgeUninternedSymCur;
       bridgeUninternedSymCur := IntMap.empty;
       bridgeInterpIdPrev := !bridgeInterpIdCur;
       bridgeInterpIdCur := IntMap.empty;
       bridgeUninternedCurCount := 0)
    else ()

  fun bridgeUninternedFindByInterpId (iid : int) : Sym.sym option =
    case IntMap.find (!bridgeUninternedSymCur, iid) of
      SOME s => SOME s
    | NONE => IntMap.find (!bridgeUninternedSymPrev, iid)

  fun bridgeUninternedFindBySymId (sid : int) : int option =
    case IntMap.find (!bridgeInterpIdCur, sid) of
      SOME iid => SOME iid
    | NONE => IntMap.find (!bridgeInterpIdPrev, sid)

  fun bridgeUninternedBindAlias (sid : int, iid : int, s : Sym.sym) : unit =
    (bridgeUninternedRotateIfFull ();
     bridgeUninternedSymCur := IntMap.insert (!bridgeUninternedSymCur, iid, s);
     (case bridgeUninternedFindBySymId sid of
        SOME _ => ()
      | NONE => bridgeInterpIdCur := IntMap.insert (!bridgeInterpIdCur, sid, iid));
     bridgeUninternedCurCount := !bridgeUninternedCurCount + 1)

  fun bridgeUninternedInsert (sid : int, iid : int, s : Sym.sym) : unit =
    (bridgeUninternedRotateIfFull ();
     bridgeUninternedSymCur := IntMap.insert (!bridgeUninternedSymCur, iid, s);
     bridgeInterpIdCur := IntMap.insert (!bridgeInterpIdCur, sid, iid);
     bridgeUninternedCurCount := !bridgeUninternedCurCount + 1)

  (* Persistent generational bridge table for `&environment` objects *)
  val lexEnvStructDesc : V.cl_struct_desc =
    V.ClStructDesc {
      id = V.freshObjId (),
      name = Sym.makeSymbol "%LEXICAL-ENVIRONMENT",
      parent = NONE,
      slotNames = Vector.fromList [],
      printFn = NONE
    }
  val bridgeEnvGenCap : int = 2048
  val bridgeEnvCurCount : int ref = ref 0
  val bridgeEnvCur : Ex.env IntMap.map ref = ref IntMap.empty
  val bridgeEnvPrev : Ex.env IntMap.map ref = ref IntMap.empty

  fun wrapMacroEnvVal (e : Ex.env) : V.cl_val =
    let val eid = V.freshObjId () in
      if !bridgeEnvCurCount >= bridgeEnvGenCap then
        (bridgeEnvPrev := !bridgeEnvCur;
         bridgeEnvCur := IntMap.empty;
         bridgeEnvCurCount := 0)
      else ();
      bridgeEnvCur := IntMap.insert (!bridgeEnvCur, eid, e);
      bridgeEnvCurCount := !bridgeEnvCurCount + 1;
      V.Struct (V.ClStruct {id = eid, desc = lexEnvStructDesc, slots = Array.fromList []})
    end

  fun extractMacroEnvById (eid : int) : Ex.env option =
    case IntMap.find (!bridgeEnvCur, eid) of
      SOME e => SOME e
    | NONE => IntMap.find (!bridgeEnvPrev, eid)

  fun extractMacroEnvVal (v : V.cl_val) : Ex.env option =
    case v of
      V.Struct (V.ClStruct {id, ...}) => extractMacroEnvById id
    | _ => NONE

  (* Persistent generational bridge identity cache for I.VStr so string literals
     retain EQ identity across separate ClPrims calls (e.g. EQ hash tables). *)
  val bridgeStrGenCap : int = 2048
  val bridgeStrCurCount : int ref = ref 0
  val bridgeStrCur : (int array * V.cl_array * I.value) list ref = ref []
  val bridgeStrPrev : (int array * V.cl_array * I.value) list ref = ref []
  val bridgeArrBackCur : I.value IntMap.map ref = ref IntMap.empty
  val bridgeArrBackPrev : I.value IntMap.map ref = ref IntMap.empty

  val bridgeInternedSymById : Sym.sym IntMap.map ref = ref IntMap.empty

  (* Persistent generational bridge identity cache for wrapped ClInterp functions
     so (eq (setf (symbol-function sym) f) f) and *debugger-hook* preserve EQ. *)
  val bridgeFunGenCap : int = 4096
  val bridgeFunNextId : int ref = ref 1
  val bridgeFunCurCount : int ref = ref 0
  val bridgeFunCur : I.value IntMap.map ref = ref IntMap.empty
  val bridgeFunPrev : I.value IntMap.map ref = ref IntMap.empty
  val bridgeFunFwdCur : V.cl_val IntMap.map ref = ref IntMap.empty
  val bridgeFunFwdPrev : V.cl_val IntMap.map ref = ref IntMap.empty
  val bridgePrimFwd : (string * V.cl_val) list ref = ref []

  fun bridgeFunFwdFind (uid : int) : V.cl_val option =
    case IntMap.find (!bridgeFunFwdCur, uid) of
      SOME v => SOME v
    | NONE => IntMap.find (!bridgeFunFwdPrev, uid)

  fun bridgePrimFwdFind (nm : string) : V.cl_val option =
    let
      fun lp [] = NONE
        | lp ((k, v) :: rest) = if k = nm then SOME v else lp rest
    in
      lp (!bridgePrimFwd)
    end

  fun bridgeFunInsert (fnVal : I.value, fv : V.cl_val, fid : int) : unit =
    (if !bridgeFunCurCount >= bridgeFunGenCap then
       (bridgeFunPrev := !bridgeFunCur;
        bridgeFunCur := IntMap.empty;
        bridgeFunFwdPrev := !bridgeFunFwdCur;
        bridgeFunFwdCur := IntMap.empty;
        bridgeFunCurCount := 0)
     else ();
     bridgeFunCur := IntMap.insert (!bridgeFunCur, fid, fnVal);
     (case fnVal of
        I.VFun (I.FClosure {uid, ...}) =>
          bridgeFunFwdCur := IntMap.insert (!bridgeFunFwdCur, uid, fv)
      | I.VFun (I.FPrim nm) =>
          bridgePrimFwd := (nm, fv) :: (!bridgePrimFwd)
      | _ => ());
     bridgeFunCurCount := !bridgeFunCurCount + 1)

  fun bridgeFunFind (fid : int) : I.value option =
    case IntMap.find (!bridgeFunCur, fid) of
      SOME iv => SOME iv
    | NONE => IntMap.find (!bridgeFunPrev, fid)

  fun bridgeStrFindByCps (cps : int array) : (V.cl_array * I.value) option =
    let
      fun lp [] = NONE
        | lp ((c', a, iv) :: rest) = if cps = c' then SOME (a, iv) else lp rest
    in
      case lp (!bridgeStrCur) of
        SOME r => SOME r
      | NONE => lp (!bridgeStrPrev)
    end

  fun bridgeArrBackFind (arrId : int) : I.value option =
    case IntMap.find (!bridgeArrBackCur, arrId) of
      SOME iv => SOME iv
    | NONE => IntMap.find (!bridgeArrBackPrev, arrId)

  fun bridgeStrInsert (cps : int array, arr as V.ClArray r : V.cl_array, iv : I.value) : unit =
    (if !bridgeStrCurCount >= bridgeStrGenCap then
       (bridgeStrPrev := !bridgeStrCur;
        bridgeStrCur := [];
        bridgeArrBackPrev := !bridgeArrBackCur;
        bridgeArrBackCur := IntMap.empty;
        bridgeStrCurCount := 0)
     else ();
     bridgeStrCur := (cps, arr, iv) :: !bridgeStrCur;
     bridgeArrBackCur := IntMap.insert (!bridgeArrBackCur, #id r, iv);
     bridgeStrCurCount := !bridgeStrCurCount + 1)
  val bridgeVarNext : int ref = ref 1
  val bridgeLamNext : int ref = ref 1000000
  val bridgeLtvNext : int ref = ref 1000000

  val bridgeExpandEnvRef : Ex.env option ref = ref NONE
  val inCompileFileDepth : int ref = ref 0

  type cf_obj_state = {
    nextId : int ref,
    byObjId : int IntMap.map ref,
    objs : (int * V.cl_val) list ref
  }

  val cfObjStateRef : cf_obj_state option ref = ref NONE
  val cfObjPrefix = "$CF-OBJ-"

  fun newCfObjState () : cf_obj_state = {
    nextId = ref 0,
    byObjId = ref IntMap.empty,
    objs = ref []
  }

  fun parseCfObjName (nm : string) : int option =
    if String.isPrefix cfObjPrefix nm then
      Int.fromString (String.extract (nm, String.size cfObjPrefix, NONE))
    else NONE

  fun allocCfObjMarker (v : V.cl_val) : Sym.sym option =
    case !cfObjStateRef of
      NONE => NONE
    | SOME st =>
        let
          val oid = V.objId v
          val idx =
            if oid > 0 then
              case IntMap.find (!(#byObjId st), oid) of
                SOME existing => existing
              | NONE =>
                  let val n = !(#nextId st) in
                    #nextId st := n + 1;
                    #byObjId st := IntMap.insert (!(#byObjId st), oid, n);
                    #objs st := (n, v) :: !(#objs st);
                    n
                  end
            else
              let val n = !(#nextId st) in
                #nextId st := n + 1;
                #objs st := (n, v) :: !(#objs st);
                n
              end
        in
          SOME (Sym.makeSymbol (cfObjPrefix ^ Int.toString idx))
        end
  val bridgeVmRef : I.vm option ref = ref NONE
  val bridgeSyncedSpecials : unit IntMap.map ref = ref IntMap.empty

  val emptySpec : Core.lambda_spec = {
    req = [],
    opt = [],
    rest = NONE,
    key = [],
    allowOtherKeys = false,
    aux = []
  }

  fun freshBridgeConsId () : int =
    let
      val n = !bridgeConsNext
    in
      bridgeConsNext := n - 1;
      n
    end

  fun freshBridgeUninternedId () : int =
    let
      val n = !bridgeUninternedIdNext
    in
      bridgeUninternedIdNext := n - 1;
      n
    end

  fun freshBridgeVar () : int =
    let
      val n = !bridgeVarNext
    in
      bridgeVarNext := n + 1;
      ~n
    end

  fun freshBridgeLamId () : int =
    let
      val n = !bridgeLamNext
    in
      bridgeLamNext := n + 1;
      n
    end

  fun freshBridgeLtvId () : int =
    let
      val n = !bridgeLtvNext
    in
      bridgeLtvNext := n + 1;
      n
    end

  fun allocOpaqueMarker (v : V.cl_val) : Sym.sym =
    let
      val id = !bridgeOpaqueNext
    in
      bridgeOpaqueNext := id + 1;
      if !bridgeOpaqueCurCount >= bridgeOpaqueGenCap then
        (bridgeOpaquePrevGen := !bridgeOpaqueCurGen;
         bridgeOpaqueCurGen := IntMap.empty;
         bridgeOpaqueCurCount := 0)
      else ();
      bridgeOpaqueCurGen := IntMap.insert (!bridgeOpaqueCurGen, id, v);
      bridgeOpaqueCurCount := !bridgeOpaqueCurCount + 1;
      Sym.makeSymbol ("$BRIDGE-OPAQUE-" ^ Int.toString id)
    end

  fun parseOpaqueMarkerName (name : string) : int option =
    let
      val prefix = "$BRIDGE-OPAQUE-"
      val plen = String.size prefix
    in
      if String.size name > plen andalso String.substring (name, 0, plen) = prefix then
        Int.fromString (String.extract (name, plen, NONE))
      else
        NONE
    end

  fun lookupOpaqueMarkerOpt (id : int) : V.cl_val option =
    case IntMap.find (!bridgeOpaqueCurGen, id) of
      SOME v => SOME v
    | NONE =>
        (case IntMap.find (!bridgeOpaquePrevGen, id) of
           SOME v => SOME v
         | NONE => IntMap.find (!bridgeOpaquePinned, id))

  fun pinOpaqueMarker (id : int) : unit =
    case IntMap.find (!bridgeOpaquePinned, id) of
      SOME _ => ()
    | NONE =>
        (case lookupOpaqueMarkerOpt id of
           SOME v => bridgeOpaquePinned := IntMap.insert (!bridgeOpaquePinned, id, v)
         | NONE => ())

  fun lookupOpaqueMarker (id : int) : V.cl_val =
    case lookupOpaqueMarkerOpt id of
      SOME v => v
    | NONE => C.error (C.makeSimpleCondition ("CONTROL-ERROR", "stale bridge opaque handle", []))

  (* ---- Error helpers ---- *)

  fun sigCtrl (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("CONTROL-ERROR", msg, []))

  fun sigProg (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("PROGRAM-ERROR", msg, []))

  fun sigType (msg : string, datum : V.cl_val, expType : string) : 'a =
    C.error (C.makeSimpleCondition ("TYPE-ERROR", msg, [("DATUM", datum), ("EXPECTED-TYPE", ClPrims.parseTypeSpec expType)]))

  fun sigReader (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("READER-ERROR", msg, []))

  fun sigReaderStream (msg : string, strm : V.cl_stream) : 'a =
    C.error (C.makeSimpleCondition ("READER-ERROR", msg, [("STREAM", V.Stream strm)]))

  fun sigEofStream (msg : string, strm : V.cl_stream) : 'a =
    C.error (C.makeSimpleCondition ("END-OF-FILE", msg, [("STREAM", V.Stream strm)]))

  fun sigFile (msg : string, path : string) : 'a =
    C.error (C.makeSimpleCondition ("FILE-ERROR", msg, [("PATHNAME", V.makeString path)]))

  fun sigUndefFun (nameVal : V.cl_val) : 'a =
    C.error (C.makeSimpleCondition ("UNDEFINED-FUNCTION", "Undefined function", [("NAME", nameVal)]))

  fun sigUnboundVar (symVal : V.cl_val) : 'a =
    C.error (C.makeSimpleCondition ("UNBOUND-VARIABLE", "Unbound variable", [("NAME", symVal)]))

  (* ---- Symbol / package helpers ---- *)

  fun internClSym (name : string) : Sym.sym =
    #1 (P.intern (V.pkgRegistry, name, P.clPackage V.pkgRegistry))

  fun internInPkgName (pkgOpt : string option, name : string) : Sym.sym =
    case pkgOpt of
      NONE => Sym.makeSymbol name
    | SOME p =>
        (case P.findPackage (V.pkgRegistry, p) of
           SOME pk => #1 (P.intern (V.pkgRegistry, name, pk))
         | NONE =>
             let
               val pk = P.makePackage (V.pkgRegistry, {name = p, nicknames = [], use = []})
             in
               #1 (P.intern (V.pkgRegistry, name, pk))
             end)

  fun symRefToClSym ({pkg, name} : Core.sym_ref) : Sym.sym =
    internInPkgName (pkg, name)

  fun symRefToClVal (sr : Core.sym_ref) : V.cl_val =
    V.symToVal (symRefToClSym sr)

  fun pkgNameById (pid : int) : string option =
    case List.find (fn pk => P.packageId pk = pid) (P.listAllPackages V.pkgRegistry) of
      SOME pk => P.packageName pk
    | NONE => NONE

  fun interpSymPkgName (s : Sym.sym) : string option =
    case Sym.homePkgId s of
      NONE => NONE
    | SOME pid =>
        (case pkgNameById pid of
           SOME nm => SOME nm
         | NONE =>
             if Sym.isKeyword s then SOME "KEYWORD"
             else SOME "COMMON-LISP")

  fun clSymFromInterpSym (_ : Sym.sym IntMap.map ref, s : Sym.sym) : Sym.sym =
    if Sym.isNil s then internClSym "NIL"
    else if Sym.isT s then internClSym "T"
    else
      case Sym.homePkgId s of
        NONE => s
      | SOME _ =>
          internInPkgName (interpSymPkgName s, Sym.name s)

  fun currentDynamicPackage () : P.package =
    let
      val pkgSym = internClSym "*PACKAGE*"
      val cell = Sym.cellOf (V.symRegistry, pkgSym)
    in
      case Sp.getSpecialVal cell of
        SOME (V.Pkg p) => p
      | _ => P.clUserPackage V.pkgRegistry
    end

  fun currentReadEvalEnabled () : bool =
    let
      val reSym = internClSym "*READ-EVAL*"
      val cell = Sym.cellOf (V.symRegistry, reSym)
    in
      case Sp.getSpecialVal cell of
        SOME v => V.isTruthy v
      | NONE => true
    end

  fun currentReadBase () : int =
    let
      val rbSym = internClSym "*READ-BASE*"
      val cell = Sym.cellOf (V.symRegistry, rbSym)
    in
      case Sp.getSpecialVal cell of
        SOME (V.Fixnum n) => if n >= 2 andalso n <= 36 then n else 10
      | SOME (V.Bignum z) =>
          let val n = IntInf.toInt z handle Overflow => 10 in
            if n >= 2 andalso n <= 36 then n else 10
          end
      | _ => 10
    end

  fun currentReadSuppress () : bool =
    let
      val rsSym = internClSym "*READ-SUPPRESS*"
      val cell = Sym.cellOf (V.symRegistry, rsSym)
    in
      case Sp.getSpecialVal cell of
        SOME v => V.isTruthy v
      | NONE => false
    end

  fun currentReadDefaultFloatFormat () : R.float_format =
    let
      val ffSym = internClSym "*READ-DEFAULT-FLOAT-FORMAT*"
      val cell = Sym.cellOf (V.symRegistry, ffSym)
    in
      case Sp.getSpecialVal cell of
        SOME v =>
          (case V.resolveSym v of
             SOME s =>
               (case Sym.name s of
                  "SHORT-FLOAT" => R.ShortFloat
                | "DOUBLE-FLOAT" => R.DoubleFloat
                | "LONG-FLOAT" => R.LongFloat
                | _ => R.SingleFloat)
           | NONE => R.SingleFloat)
      | NONE => R.SingleFloat
    end

  (* ---- ClVal <-> ClInterp.value conversions ---- *)

  type cons_v2i = {
    vhd : V.cl_val ref,
    vtl : V.cl_val ref,
    icar : I.value ref,
    icdr : I.value ref,
    origCar : I.value,
    origCdr : I.value
  }

  type cons_i2v = {
    icar : I.value ref,
    icdr : I.value ref,
    vhd : V.cl_val ref,
    vtl : V.cl_val ref,
    origHd : V.cl_val,
    origTl : V.cl_val
  }

  fun interpValEq (I.VNil, I.VNil) = true
    | interpValEq (I.VT, I.VT) = true
    | interpValEq (I.VFix a, I.VFix b) = a = b
    | interpValEq (I.VChar a, I.VChar b) = a = b
    | interpValEq (I.VCons {car = a, ...}, I.VCons {car = b, ...}) = a = b
    | interpValEq (I.VVec {id = a, ...}, I.VVec {id = b, ...}) = a = b
    | interpValEq (I.VBitVec {id = a, ...}, I.VBitVec {id = b, ...}) = a = b
    | interpValEq (I.VArray {id = a, ...}, I.VArray {id = b, ...}) = a = b
    | interpValEq (I.VHashTab {id = a, ...}, I.VHashTab {id = b, ...}) = a = b
    | interpValEq (I.VSym {id = ia, uninterned = ua, pkg = pa, name = na},
                   I.VSym {id = ib, uninterned = ub, pkg = pb, name = nb}) =
        if ua orelse ub then ua andalso ub andalso ia = ib
        else pa = pb andalso na = nb
    | interpValEq _ = false

  type arr_v2i = {
    id : int,
    arr : V.cl_array,
    iv : I.value,
    origElems : V.cl_val vector option
  }
  type i2v_memo = V.cl_val IntMap.map ref
  type v2i_memo = {
    list : (V.cl_val ref * I.value) list ref,
    count : int ref,
    arrs : arr_v2i list ref,
    funs : (int * I.value) list ref
  }
  val v2iMemoLimit = 512

  fun newI2VMemo () : i2v_memo = ref IntMap.empty
  fun newV2IMemo () : v2i_memo = {list = ref [], count = ref 0, arrs = ref [], funs = ref []}

  fun findV2IFun (m : v2i_memo, fid : int) : I.value option =
    let
      fun lp [] = NONE
        | lp ((k, iv) :: rest) = if k = fid then SOME iv else lp rest
    in
      lp (!(#funs m))
    end

  fun insertV2IFun (m : v2i_memo, fid : int, iv : I.value) : unit =
    #funs m := (fid, iv) :: !(#funs m)

  val evalOpaqueMemoRef : v2i_memo option ref = ref NONE
  val activeRevConsRef : (V.cl_val ref * V.cl_val ref * V.cl_val * V.cl_val * I.value) list ref = ref []
  val constLitNextId : int ref = ref 1
  val constLitTbl : (Core.const_datum * I.value option ref) IntMap.map ref = ref IntMap.empty
  val specIvCache : (V.cl_val * I.value) IntMap.map ref = ref IntMap.empty

  fun isCacheableSpecIv (iv : I.value) : bool =
    case iv of
      I.VCons _ => false
    | I.VStr _ => false
    | I.VVec _ => false
    | I.VBitVec _ => false
    | I.VArray _ => false
    | I.VHashTab _ => false
    | _ => true

  fun findV2IArr (m : v2i_memo, arrId : int) : I.value option =
    let
      fun lp [] = NONE
        | lp (e :: rest) = if #id e = arrId then SOME (#iv e) else lp rest
    in
      lp (!(#arrs m))
    end

  fun findV2IStrByCps (m : v2i_memo, cps : int array) : V.cl_val option =
    let
      fun lp [] = NONE
        | lp (e :: rest) =
            (case #iv e of
               I.VStr (cps', _) => if cps = cps' then SOME (V.Arr (#arr e)) else lp rest
             | _ => lp rest)
    in
      lp (!(#arrs m))
    end

  fun insertV2IArr (m : v2i_memo, arr as V.ClArray r : V.cl_array, iv : I.value, origElems : V.cl_val vector option) : unit =
    #arrs m := {id = #id r, arr = arr, iv = iv, origElems = origElems} :: !(#arrs m)

  fun findV2IMemo (m : v2i_memo, r : V.cl_val ref) : I.value option =
    let
      fun lp [] = NONE
        | lp ((r', iv) :: rest) = if r = r' then SOME iv else lp rest
    in
      lp (!(#list m))
    end

  fun insertV2IMemo (m : v2i_memo, r : V.cl_val ref, iv : I.value) : unit =
    let val c = !(#count m) in
      if c < v2iMemoLimit then
        (#list m := (r, iv) :: !(#list m);
         #count m := c + 1)
      else ()
    end

  fun insertV2IMemoAt (m : v2i_memo, r : V.cl_val ref, iv : I.value, tlDepth : int) : unit =
    if tlDepth < 64 then insertV2IMemo (m, r, iv) else ()

  fun valToInterpStep
      (memo : v2i_memo,
       revMemo : i2v_memo,
       consLog : cons_v2i list ref,
       _ : (V.cl_val ref * I.value * int * int) option,
       _ : int,
       v : V.cl_val) : I.value =
    let
      exception SpineCycle of int * I.value
      fun step
          (brent : (V.cl_val ref * I.value * int * int) option,
           spine : (V.cl_val ref * I.value) list,
           spineDepth : int,
           tlDepth : int,
           cur : V.cl_val) : I.value =
        case cur of
          V.Nil => I.VNil
        | V.Fixnum z => I.VFix (IntInf.fromInt z)
        | V.Bignum z => I.VFix z
        | V.Rat r => I.VRat r
        | V.SFloat x => I.VSFloat x
        | V.DFloat x => I.VDFloat x
        | V.Complex (re, im) =>
            let
              fun rToI (V.Fix z) = I.RInt (IntInf.fromInt z)
                | rToI (V.Big z) = I.RInt z
                | rToI (V.Ratio r) = I.RRat r
                | rToI (V.SingleFloat x) = I.RSFlo x
                | rToI (V.DoubleFloat x) = I.RDFlo x
            in
              I.VComp (rToI re, rToI im)
            end
        | V.Char c => I.VChar c
        | V.Sym cell =>
            let
              val s = Sym.cellSym cell
            in
              if Sym.isNil s then I.VNil
              else if Sym.isT s then I.VT
              else if not (Option.isSome (Sym.homePkgId s)) then
                let
                  val sid = Sym.id s
                  val iid =
                    case bridgeUninternedFindBySymId sid of
                      SOME existing => existing
                    | NONE =>
                        let val nid = freshBridgeUninternedId () in
                          bridgeUninternedInsert (sid, nid, s);
                          nid
                        end
                in
                  I.VSym {
                    id = iid,
                    pkg = NONE,
                    name = Sym.name s,
                    uninterned = true
                  }
                end
              else
                let
                  val bid = ~1000000 - Sym.id s
                  val () = bridgeInternedSymById := IntMap.insert (!bridgeInternedSymById, bid, s)
                in
                  I.VSym {
                    id = bid,
                    pkg = interpSymPkgName s,
                    name = Sym.name s,
                    uninterned = false
                  }
                end
            end
        | V.Cons (hdRef, tlRef) =>
            (case findV2IMemo (memo, hdRef) of
               SOME iv => iv
             | NONE =>
                 let
                   fun findActiveRev [] = NONE
                     | findActiveRev ((vhd, vtl, oh, ot, iv as I.VCons {id, car = icar, cdr = icdr}) :: rest) =
                         if hdRef = vhd andalso E.eq (!hdRef, oh) andalso E.eq (!tlRef, ot) then
                           (revMemo := IntMap.insert (!revMemo, id, cur);
                            consLog := {vhd = vhd, vtl = vtl, icar = icar, icdr = icdr,
                                        origCar = !icar, origCdr = !icdr} :: !consLog;
                            SOME iv)
                         else findActiveRev rest
                     | findActiveRev (_ :: rest) = findActiveRev rest
                 in
                   case findActiveRev (!activeRevConsRef) of
                     SOME iv => iv
                   | NONE =>
                 let
                   fun allocAndRecurse () =
                     let
                       val nid = freshBridgeConsId ()
                       val outHd = ref I.VNil
                       val outTl = ref I.VNil
                       val iv = I.VCons {id = nid, car = outHd, cdr = outTl}
                       val lhd = ref (!hdRef)
                       val ltl = ref (!tlRef)
                       val nextBrent =
                         case brent of
                           NONE => SOME (hdRef, iv, 0, 1)
                         | SOME (bRef, bIv, steps, power) =>
                             if steps + 1 = power then SOME (hdRef, iv, 0, power * 2)
                             else SOME (bRef, bIv, steps + 1, power)
                       val nextSpine = (hdRef, iv) :: spine
                       val nextDepth = spineDepth + 1
                       val memoSnap = (!(#list memo), !(#count memo))
                       val () = insertV2IMemoAt (memo, hdRef, iv, tlDepth)
                       fun runChild (childTlDepth, childVal) =
                         step (nextBrent, nextSpine, nextDepth, childTlDepth, childVal)
                         handle SpineCycle (d, entryIv) =>
                           if d = spineDepth then entryIv
                           else
                             (#list memo := #1 memoSnap;
                              #count memo := #2 memoSnap;
                              raise SpineCycle (d, entryIv))
                     in
                       outHd := runChild (0, !hdRef);
                       outTl := runChild (tlDepth + 1, !tlRef);
                       revMemo := IntMap.insert (!revMemo, nid, cur);
                       bridgeConsInsert (nid, {
                         vhd = hdRef,
                         vtl = tlRef,
                         cv = cur,
                         lastVhd = lhd,
                         lastVtl = ltl
                       });
                       lhd := !hdRef;
                       ltl := !tlRef;
                       consLog := {
                         vhd = hdRef,
                         vtl = tlRef,
                         icar = outHd,
                         icdr = outTl,
                         origCar = !outHd,
                         origCdr = !outTl
                       } :: !consLog;
                       iv
                     end
                 in
                   case brent of
                     SOME (bRef, bIv, steps, _) =>
                       if hdRef = bRef then
                         let
                           val lambda = steps + 1
                           val arr = Vector.fromList (List.rev spine)
                           val len = Vector.length arr
                           fun findEntry (i, j) =
                             if j >= len then NONE
                             else
                               let val (ri, iv_i) = Vector.sub (arr, i)
                                   val (rj, _) = Vector.sub (arr, j)
                               in
                                 if ri = rj then SOME (i, iv_i)
                                 else findEntry (i + 1, j + 1)
                               end
                         in
                           case findEntry (0, lambda) of
                             SOME (entryIdx, entryIv) =>
                               raise SpineCycle (entryIdx + lambda - 1, entryIv)
                           | NONE => bIv
                         end
                       else allocAndRecurse ()
                   | NONE => allocAndRecurse ()
                 end
                 end)
        | V.Arr (V.ClArray r) =>
            (case findV2IArr (memo, #id r) of
               SOME iv => iv
             | NONE =>
                 (case bridgeArrBackFind (#id r) of
                    SOME iv => iv
                  | NONE => I.VOpaque (BridgeOpaqueVal cur)))
        | V.Struct (V.ClStruct {id, ...}) =>
            (case extractMacroEnvById id of
               SOME e => Ex.wrapMacroEnv e
             | NONE => I.VOpaque (BridgeOpaqueVal cur))
        | V.Fun (V.FunNamed (tag, _)) =>
            if String.isPrefix "$BFN:" tag then
              (case Int.fromString (String.extract (tag, 5, NONE)) of
                 SOME fid =>
                   (case findV2IFun (memo, fid) of
                      SOME iv => iv
                    | NONE =>
                        (case bridgeFunFind fid of
                           SOME iv => iv
                         | NONE => I.VOpaque (BridgeOpaqueVal cur)))
               | NONE => I.VOpaque (BridgeOpaqueVal cur))
            else I.VOpaque (BridgeOpaqueVal cur)
        | _ => I.VOpaque (BridgeOpaqueVal cur)
    in
      step (NONE, [], 0, 0, v)
    end

  and valToInterpTracked
      (memo : v2i_memo,
       revMemo : i2v_memo,
       consLog : cons_v2i list ref,
       v : V.cl_val) : I.value =
    valToInterpStep (memo, revMemo, consLog, NONE, 0, v)

  fun valToInterp (v : V.cl_val) : I.value =
    valToInterpTracked (newV2IMemo (), newI2VMemo (), ref [], v)

  fun makeSimpleVecArr (vec : V.cl_val vector) : V.cl_val =
    let
      val n = Vector.length vec
      val arr = A.makeArray {
        dims = [n], elemType = V.ElemT, initialElement = NONE,
        initialContents = NONE, fillPtr = NONE, adjustable = false,
        displacedTo = NONE, displacedOffset = 0
      }
      fun fill i = if i >= n then () else (ignore (A.rowMajorAset (arr, i, Vector.sub (vec, i))); fill (i + 1))
    in
      fill 0;
      V.Arr arr
    end

  fun makeBitVecArr (bvec : bool vector) : V.cl_val =
    let
      val n = Vector.length bvec
      val arr = A.makeArray {
        dims = [n], elemType = V.ElemBit, initialElement = NONE,
        initialContents = NONE, fillPtr = NONE, adjustable = false,
        displacedTo = NONE, displacedOffset = 0
      }
      fun fill i =
        if i >= n then ()
        else (ignore (A.rowMajorAset (arr, i, V.Fixnum (if Vector.sub (bvec, i) then 1 else 0))); fill (i + 1))
    in
      fill 0;
      V.Arr arr
    end

  fun makeMultiDimArr (dims : int list, flat : V.cl_val vector) : V.cl_val =
    let
      val n = Vector.length flat
      val arr = A.makeArray {
        dims = dims, elemType = V.ElemT, initialElement = NONE,
        initialContents = NONE, fillPtr = NONE, adjustable = false,
        displacedTo = NONE, displacedOffset = 0
      }
      fun fill i = if i >= n then () else (ignore (A.rowMajorAset (arr, i, Vector.sub (flat, i))); fill (i + 1))
    in
      fill 0;
      V.Arr arr
    end

  fun wrapInterpFun (fnVal : I.value) : V.cl_val =
    let
      val cached =
        case fnVal of
          I.VFun (I.FClosure {uid, ...}) => bridgeFunFwdFind uid
        | I.VFun (I.FPrim nm) => bridgePrimFwdFind nm
        | _ => NONE
    in
      case cached of
        SOME fv => fv
      | NONE =>
          let
            val fid = !bridgeFunNextId
            val () = bridgeFunNextId := fid + 1
            val fv = V.Fun (V.FunNamed ("$BFN:" ^ Int.toString fid, V.FunN (fn args =>
              let
                val vm =
                  case !bridgeVmRef of
                    SOME vm => vm
                  | NONE => sigCtrl "bridge VM not initialized"
                val memo = newV2IMemo ()
                val revMemo = newI2VMemo ()
                val consLog : cons_v2i list ref = ref []
                val uMap : Sym.sym IntMap.map ref = ref IntMap.empty
                val curRevCons = !activeRevConsRef
                val iArgs = Vector.foldr (fn (a, acc) => valToInterpTracked (memo, revMemo, consLog, a) :: acc) [] args
                val () = activeRevConsRef := []
                fun syncV2I () =
                  let val i2vLog : cons_i2v list ref = ref [] in
                    List.app (fn {vhd, vtl, icar, icdr, origCar, origCdr} =>
                      (if not (interpValEq (!icar, origCar)) then
                         vhd := interpToValTracked (revMemo, memo, i2vLog, uMap, !icar)
                       else ();
                       if not (interpValEq (!icdr, origCdr)) then
                         vtl := interpToValTracked (revMemo, memo, i2vLog, uMap, !icdr)
                       else ())) (!consLog)
                  end
                val outcome =
                  I.apply (vm, fnVal, iArgs)
                  handle exn => (activeRevConsRef := curRevCons; syncV2I (); raise exn)
                val () = activeRevConsRef := curRevCons
                val () = syncV2I ()
                val dummyI2V : cons_i2v list ref = ref []
              in
                case outcome of
                  I.Done vs => C.setValuesList (map (fn x => interpToValTracked (revMemo, memo, dummyI2V, uMap, x)) vs)
                | I.Uncaught u => C.error (interpToValTracked (revMemo, memo, dummyI2V, uMap, u))
                | I.StepLimit => sigCtrl "interpreter step limit exceeded"
              end)))
          in
            bridgeFunInsert (fnVal, fv, fid);
            fv
          end
    end

  and interpToValTracked
      (memo : i2v_memo,
       revMemo : v2i_memo,
       consLog : cons_i2v list ref,
       uninternedMap : Sym.sym IntMap.map ref,
       iv : I.value) : V.cl_val =
    case iv of
      I.VNil => V.Nil
    | I.VT => V.tVal
    | I.VFix z => V.intInfToVal z
    | I.VRat r => V.Rat r
    | I.VSFloat x => V.SFloat (V.realToSingle x)
    | I.VDFloat x => V.DFloat x
    | I.VComp (re, im) =>
        let
          fun iToR (I.RInt z) = V.Big z
            | iToR (I.RRat r) = V.Ratio r
            | iToR (I.RSFlo x) = V.SingleFloat x
            | iToR (I.RDFlo x) = V.DoubleFloat x
        in
          V.makeComplex (iToR re, iToR im)
        end
    | I.VChar c => V.Char c
    | I.VSym {id, pkg, name, uninterned} =>
        if not uninterned andalso pkg = SOME "COMMON-LISP" andalso name = "NIL" then V.Nil
        else if not uninterned andalso pkg = SOME "COMMON-LISP" andalso name = "T" then V.tVal
        else if uninterned then
          (case bridgeUninternedFindByInterpId id of
             SOME u => V.symToVal u
           | NONE =>
               let
                 val u = Sym.makeSymbol name
               in
                 bridgeUninternedInsert (Sym.id u, id, u);
                 V.symToVal u
               end)
        else if id <= ~1000000 then
          (case IntMap.find (!bridgeInternedSymById, id) of
             SOME s => V.symToVal s
           | NONE => V.symToVal (internInPkgName (pkg, name)))
        else
          V.symToVal (internInPkgName (pkg, name))
    | I.VStr (cps, _) =>
        (case findV2IStrByCps (revMemo, cps) of
           SOME cv => cv
         | NONE =>
             (case bridgeStrFindByCps cps of
                SOME (arr, _) =>
                  let
                    (* Refresh cached V.Arr if cps was mutated locally *)
                    val n = Int.min (Array.length cps, A.totalSize arr)
                    fun syncIn i =
                      if i >= n then ()
                      else (
                        (case A.rowMajorAref (arr, i) of
                           V.Char c =>
                             let val want = Array.sub (cps, i) in
                               if c <> want then ignore (A.rowMajorAset (arr, i, V.Char want)) else ()
                             end
                         | _ => ());
                        syncIn (i + 1)
                      )
                  in
                    syncIn 0;
                    insertV2IArr (revMemo, arr, iv, NONE);
                    V.Arr arr
                  end
              | NONE =>
                  let
                    val cv = V.makeString (Utf8.implode (Array.foldr op:: [] cps))
                  in
                    (case cv of
                       V.Arr arr =>
                         (bridgeStrInsert (cps, arr, iv);
                          insertV2IArr (revMemo, arr, iv, NONE))
                     | _ => ());
                    cv
                  end))
    | I.VCons {id, car, cdr} =>
        (case IntMap.find (!memo, id) of
           SOME cv => cv
         | NONE =>
             (case bridgeConsFind id of
                SOME {vhd, vtl, cv, ...} =>
                  (memo := IntMap.insert (!memo, id, cv);
                   insertV2IMemo (revMemo, vhd, iv);
                   consLog := {
                     icar = car,
                     icdr = cdr,
                     vhd = vhd,
                     vtl = vtl,
                     origHd = !vhd,
                     origTl = !vtl
                   } :: !consLog;
                   cv)
              | NONE =>
                  let
                    val outHd = ref V.Nil
                    val outTl = ref V.Nil
                    val cv = V.Cons (outHd, outTl)
                    val lhd = ref V.Nil
                    val ltl = ref V.Nil
                  in
                    memo := IntMap.insert (!memo, id, cv);
                    insertV2IMemo (revMemo, outHd, iv);
                    bridgeConsInsert (id, {
                      vhd = outHd,
                      vtl = outTl,
                      cv = cv,
                      lastVhd = lhd,
                      lastVtl = ltl
                    });
                    outHd := interpToValTracked (memo, revMemo, consLog, uninternedMap, !car);
                    outTl := interpToValTracked (memo, revMemo, consLog, uninternedMap, !cdr);
                    lhd := !outHd;
                    ltl := !outTl;
                    consLog := {
                      icar = car,
                      icdr = cdr,
                      vhd = outHd,
                      vtl = outTl,
                      origHd = !outHd,
                      origTl = !outTl
                    } :: !consLog;
                    cv
                  end))
    | I.VVec {id, elems} =>
        (case IntMap.find (!memo, id) of
           SOME cv => cv
         | NONE =>
             let
               val vec = Vector.tabulate (Array.length elems, fn i =>
                 interpToValTracked (memo, revMemo, consLog, uninternedMap, Array.sub (elems, i)))
               val cv = makeSimpleVecArr vec
             in
               memo := IntMap.insert (!memo, id, cv);
               (case cv of
                  V.Arr arr => insertV2IArr (revMemo, arr, iv, SOME vec)
                | _ => ());
               cv
             end)
    | I.VBitVec {id, bits} =>
        (case IntMap.find (!memo, id) of
           SOME cv => cv
         | NONE =>
             let
               val cv = makeBitVecArr (Vector.tabulate (Array.length bits, fn i => Array.sub (bits, i)))
             in
               memo := IntMap.insert (!memo, id, cv);
               (case cv of
                  V.Arr arr => insertV2IArr (revMemo, arr, iv, NONE)
                | _ => ());
               cv
             end)
    | I.VArray {dims, data, ...} =>
        makeMultiDimArr (dims, Vector.tabulate (Array.length data, fn i =>
          interpToValTracked (memo, revMemo, consLog, uninternedMap, Array.sub (data, i))))
    | I.VHashTab {test, entries, ...} =>
        let
          val t =
            if test = "EQ" then V.HtEq
            else if test = "EQUAL" then V.HtEqual
            else if test = "EQUALP" then V.HtEqualp
            else V.HtEql
          val ht = H.makeHashTable {test = t, size = 16, rehashSize = 1.5, rehashSizeVal = NONE, rehashThreshold = 0.8}
          val _ = List.app (fn (k, v) =>
            ignore (H.puthash (ht,
              interpToValTracked (memo, revMemo, consLog, uninternedMap, k),
              interpToValTracked (memo, revMemo, consLog, uninternedMap, v)))) (!entries)
        in
          V.HashTab ht
        end
    | I.VFun _ => wrapInterpFun iv
    | I.VCondition {condType, message, slots} =>
        C.makeSimpleCondition (#name condType, message,
          map (fn (k, v) => (k, interpToValTracked (memo, revMemo, consLog, uninternedMap, v))) slots)
    | I.VPath s => V.Pathname (ClPathname.parseNamestring s)
    | I.VOpaque (BridgeOpaqueVal v) =>
        ((case v of
            V.Cons (vhd, _) =>
              if not (Option.isSome (findV2IMemo (revMemo, vhd))) then
                insertV2IMemo (revMemo, vhd, iv)
              else ()
          | V.Arr (arr as V.ClArray r) =>
              if not (Option.isSome (findV2IArr (revMemo, #id r))) then
                insertV2IArr (revMemo, arr, iv, NONE)
              else ()
          | V.Fun (V.FunNamed (tag, _)) =>
              if String.isPrefix "$BFN:" tag then
                (case Int.fromString (String.extract (tag, 5, NONE)) of
                   SOME fid =>
                     if not (Option.isSome (findV2IFun (revMemo, fid))) then
                       insertV2IFun (revMemo, fid, iv)
                     else ()
                 | NONE => ())
              else ()
          | _ => ());
         v)
    | I.VOpaque _ =>
        (case Ex.extractMacroEnv iv of
           SOME e => wrapMacroEnvVal e
         | NONE => V.Nil)

  and interpToVal (iv : I.value) : V.cl_val =
    interpToValTracked (newI2VMemo (), newV2IMemo (), ref [], ref IntMap.empty, iv)

  fun syncI2VAll
      (memo : i2v_memo,
       revMemo : v2i_memo,
       consLog : cons_i2v list ref,
       v2iLog : cons_v2i list ref) : unit =
    (List.app (fn {icar, icdr, vhd, vtl, origHd, origTl} =>
       (if not (E.eq (!vhd, origHd)) then
          icar := valToInterpTracked (revMemo, memo, v2iLog, !vhd)
        else ();
        if not (E.eq (!vtl, origTl)) then
          icdr := valToInterpTracked (revMemo, memo, v2iLog, !vtl)
        else ())) (!consLog);
     List.app (fn {arr, iv, origElems, ...} =>
       case iv of
         I.VStr (cps, _) =>
           let
             val n = Int.min (Array.length cps, A.totalSize arr)
             fun lp i =
               if i >= n then ()
               else (
                 (case A.rowMajorAref (arr, i) of
                    V.Char c => if Array.sub (cps, i) <> c then Array.update (cps, i, c) else ()
                  | _ => ());
                 lp (i + 1)
               )
           in
             lp 0
           end
       | I.VVec {elems, ...} =>
           let
             val n = Int.min (Array.length elems, A.totalSize arr)
             fun lp i =
               if i >= n then ()
               else (
                 let
                   val cur = A.rowMajorAref (arr, i)
                   val unchanged =
                     case origElems of
                       SOME ov => i < Vector.length ov andalso E.eq (cur, Vector.sub (ov, i))
                     | NONE => false
                 in
                   if unchanged then ()
                   else Array.update (elems, i, valToInterpTracked (revMemo, memo, v2iLog, cur))
                 end;
                 lp (i + 1)
               )
           in
             lp 0
           end
       | I.VBitVec {bits, ...} =>
           let
             val n = Int.min (Array.length bits, A.totalSize arr)
             fun lp i =
               if i >= n then ()
               else (
                 (case A.rowMajorAref (arr, i) of
                    V.Fixnum b =>
                      let val bv = b <> 0 in
                        if Array.sub (bits, i) <> bv then Array.update (bits, i, bv) else ()
                      end
                  | _ => ());
                 lp (i + 1)
               )
           in
             lp 0
           end
       | _ => ()) (!(#arrs revMemo)))

  (* ---- ClVal <-> ClReader.datum conversions ---- *)

  fun valToDatum (v : V.cl_val) : R.datum =
    let
      val visited : (V.cl_val ref * int) list ref = ref []
      val visitedCount : int ref = ref 0
      val cycleTargets : (V.cl_val ref * int) list ref = ref []
      val labelDefd : IntSet.set ref = ref IntSet.empty
      val nextLabel : int ref = ref 1
      val opaqueCache : Sym.sym IntMap.map ref = ref IntMap.empty
      val consOpaques : (V.cl_val ref * Sym.sym) list ref = ref []

      fun allocOpaqueDedup (cur : V.cl_val) : Sym.sym =
        let val oid = V.objId cur in
          if oid > 0 then
            case IntMap.find (!opaqueCache, oid) of
              SOME s => s
            | NONE =>
                let val s = allocOpaqueMarker cur in
                  opaqueCache := IntMap.insert (!opaqueCache, oid, s);
                  s
                end
          else allocOpaqueMarker cur
        end

      fun allocConsOpaqueDedup (r : V.cl_val ref, cur : V.cl_val) : Sym.sym =
        let
          fun find [] = NONE
            | find ((r', s) :: rest) = if r = r' then SOME s else find rest
        in
          case find (!consOpaques) of
            SOME s => s
          | NONE =>
              let val s = allocOpaqueMarker cur in
                consOpaques := (r, s) :: !consOpaques;
                s
              end
        end

      fun findCons r [] = NONE
        | findCons r ((r', lbl) :: rest) =
            if r = r' then SOME lbl else findCons r rest

      fun addCycleTarget (r, lbl) =
        (if IntSet.member (!labelDefd, lbl) then ()
         else (labelDefd := IntSet.add (!labelDefd, lbl);
               cycleTargets := (r, lbl) :: !cycleTargets))

      (* Only mark true cycles (back-edges to DFS ancestors on the active path),
         never non-cyclic DAG sharing (which breaks expression expansion with #=). *)
      fun markConsCounts brent spine active tlDepth (V.Cons (hdRef, tlRef)) =
            (case findCons hdRef active of
               SOME lbl => addCycleTarget (hdRef, lbl)
             | NONE =>
                 (case brent of
                    SOME (bRef, bLbl, steps, power) =>
                      if hdRef = bRef then
                        let
                          val lambda = steps + 1
                          val arr = Vector.fromList (List.rev spine)
                          val len = Vector.length arr
                          fun findEntry (i, j) =
                            if j >= len then NONE
                            else
                              let val (ri, lbl_i) = Vector.sub (arr, i)
                                  val (rj, _) = Vector.sub (arr, j)
                              in
                                if ri = rj then SOME (ri, lbl_i)
                                else findEntry (i + 1, j + 1)
                              end
                        in
                          case findEntry (0, lambda) of
                            SOME (entryRef, entryLbl) => addCycleTarget (entryRef, entryLbl)
                          | NONE => addCycleTarget (bRef, bLbl)
                        end
                      else
                        let val lbl = !nextLabel in
                          nextLabel := lbl + 1;
                          let
                            val active' = if tlDepth < 64 then (hdRef, lbl) :: active else active
                            val nextBrent =
                              if steps + 1 = power then SOME (hdRef, lbl, 0, power * 2)
                              else SOME (bRef, bLbl, steps + 1, power)
                            val nextSpine = (hdRef, lbl) :: spine
                          in
                            markConsCounts nextBrent nextSpine active' 0 (!hdRef);
                            markConsCounts nextBrent nextSpine active' (tlDepth + 1) (!tlRef)
                          end
                        end
                  | NONE =>
                      let val lbl = !nextLabel in
                        nextLabel := lbl + 1;
                        let
                          val active' = if tlDepth < 64 then (hdRef, lbl) :: active else active
                          val nextBrent = SOME (hdRef, lbl, 0, 1)
                          val nextSpine = (hdRef, lbl) :: spine
                        in
                          markConsCounts nextBrent nextSpine active' 0 (!hdRef);
                          markConsCounts nextBrent nextSpine active' (tlDepth + 1) (!tlRef)
                        end
                      end))
        | markConsCounts _ _ _ _ _ = ()

      val _ = markConsCounts NONE [] [] 0 v
      val emittedDefs : IntSet.set ref = ref IntSet.empty

      fun realToNumLit (V.Fix z) = R.NumInt (IntInf.fromInt z)
        | realToNumLit (V.Big z) = R.NumInt z
        | realToNumLit (V.Ratio r) = R.NumRat (Rational.num r, Rational.den r)
        | realToNumLit (V.SingleFloat x) = R.NumSFloat x
        | realToNumLit (V.DoubleFloat x) = R.NumDFloat x

      fun isBqSymVal (cur : V.cl_val) : string option =
        case cur of
          V.Sym cell =>
            let val s = Sym.cellSym cell in
              if not (Option.isSome (Sym.homePkgId s)) then
                let val nm = Sym.name s in
                  if nm = "QUASIQUOTE" orelse nm = "UNQUOTE" orelse nm = "UNQUOTE-SPLICING" then
                    SOME nm
                  else NONE
                end
              else NONE
            end
        | _ => NONE

      fun containsBqVal (cur : V.cl_val) : bool =
        let
          val budget = ref 2048
          fun lp v =
            case v of
              V.Sym _ => Option.isSome (isBqSymVal v)
            | V.Cons (h, t) =>
                if !budget <= 0 then true
                else (budget := !budget - 1; lp (!h) orelse lp (!t))
            | _ => false
        in
          lp cur
        end

      fun convQuoted (cur : V.cl_val) : R.datum =
        if !inCompileFileDepth > 0 then conv (0, cur)
        else
          case cur of
            V.Cons (r, _) =>
              if containsBqVal cur then conv (0, cur)
              else R.DAtom (R.ASym (allocConsOpaqueDedup (r, cur)))
          | _ => conv (0, cur)

      and convCaseKeyList (cur : V.cl_val) : R.datum =
        case cur of
          V.Cons (kHd, kTl) => R.DCons (convQuoted (!kHd), convCaseKeyList (!kTl))
        | _ => conv (0, cur)

      and convCaseClauses (cur : V.cl_val) : R.datum =
        case cur of
          V.Cons (clHd, clTl) =>
            let
              val clDatum =
                case !clHd of
                  V.Cons (keysRef, bodyRef) =>
                    let
                      val keysDatum =
                        case !keysRef of
                          V.Cons _ => convCaseKeyList (!keysRef)
                        | other => conv (0, other)
                    in
                      R.DCons (keysDatum, conv (0, !bodyRef))
                    end
                | other => conv (0, other)
            in
              R.DCons (clDatum, convCaseClauses (!clTl))
            end
        | _ => conv (0, cur)

      and conv (bqDepth : int, cur : V.cl_val) : R.datum =
        case cur of
          V.Nil => R.DAtom R.ANil
        | V.Fixnum z => R.DAtom (R.ANum (R.NumInt (IntInf.fromInt z)))
        | V.Bignum z => R.DAtom (R.ANum (R.NumInt z))
        | V.Rat r => R.DAtom (R.ANum (R.NumRat (Rational.num r, Rational.den r)))
        | V.SFloat x => R.DAtom (R.ANum (R.NumSFloat x))
        | V.DFloat x => R.DAtom (R.ANum (R.NumDFloat x))
        | V.Complex (re, im) =>
            R.DAtom (R.ANum (R.NumComp (realToNumLit re, realToNumLit im)))
        | V.Char c => R.DAtom (R.AChar c)
        | V.Sym cell =>
            let
              val s = Sym.cellSym cell
            in
              if Sym.isNil s then R.DAtom R.ANil
              else if Sym.isT s then R.DAtom R.AT
              else R.DAtom (R.ASym s)
            end
        | V.Cons (hdRef, tlRef) =>
            (case findCons hdRef (!cycleTargets) of
               SOME lbl =>
                 if IntSet.member (!emittedDefs, lbl) then
                   R.DLabelRef lbl
                 else
                   let
                     val _ = emittedDefs := IntSet.add (!emittedDefs, lbl)
                     val d = R.DCons (conv (bqDepth, !hdRef), conv (bqDepth, !tlRef))
                   in
                     R.DLabelDef (lbl, d)
                   end
             | NONE =>
                 case isBqSymVal (!hdRef) of
                   SOME "QUASIQUOTE" =>
                     R.DCons (conv (bqDepth, !hdRef), conv (bqDepth + 1, !tlRef))
                 | SOME _ =>
                     R.DCons (conv (bqDepth, !hdRef), conv (Int.max (0, bqDepth - 1), !tlRef))
                 | NONE =>
                     if bqDepth > 0 then
                       R.DCons (conv (bqDepth, !hdRef), conv (bqDepth, !tlRef))
                     else
                       let
                         val headClName =
                           case !hdRef of
                             V.Sym cell =>
                               let val s = Sym.cellSym cell in
                                 if Sym.homePkgId s = SOME Sym.clPkgId then SOME (Sym.name s)
                                 else NONE
                               end
                           | _ => NONE
                       in
                         case (headClName, !tlRef) of
                           (SOME "QUOTE", V.Cons (argRef, restRef)) =>
                             (case !restRef of
                                V.Nil => R.DCons (conv (0, !hdRef), R.DCons (convQuoted (!argRef), R.DAtom R.ANil))
                              | _ => R.DCons (conv (0, !hdRef), conv (0, !tlRef)))
                         | (SOME "CASE", V.Cons (kfRef, clausesRef)) =>
                             R.DCons (conv (0, !hdRef), R.DCons (conv (0, !kfRef), convCaseClauses (!clausesRef)))
                         | (SOME "CCASE", V.Cons (kfRef, clausesRef)) =>
                             R.DCons (conv (0, !hdRef), R.DCons (conv (0, !kfRef), convCaseClauses (!clausesRef)))
                         | (SOME "ECASE", V.Cons (kfRef, clausesRef)) =>
                             R.DCons (conv (0, !hdRef), R.DCons (conv (0, !kfRef), convCaseClauses (!clausesRef)))
                         | _ => R.DCons (conv (0, !hdRef), conv (0, !tlRef))
                       end)
        | V.Arr a =>
            if !inCompileFileDepth > 0 then
              if A.isString a andalso A.elemType a = V.ElemChar then R.DStr (A.stringToUtf8 a)
              else if A.elemType a = V.ElemNil then
                (case allocCfObjMarker cur of
                   SOME sym => R.DAtom (R.ASym sym)
                 | NONE => R.DAtom (R.ASym (allocOpaqueDedup cur)))
              else if A.isBitVector a then
                R.DBitVec (Vector.tabulate (A.length a, fn i =>
                  case A.rowMajorAref (a, i) of V.Fixnum 0 => false | _ => true))
              else if A.rank a = 1 andalso A.isSimpleArray a andalso A.elemType a = V.ElemT then
                R.DVec (Vector.tabulate (A.length a, fn i => conv (0, A.rowMajorAref (a, i))))
              else
                R.DArray {
                  rank = A.rank a,
                  dims = A.dimensions a,
                  elems = Vector.tabulate (A.totalSize a, fn i => conv (0, A.rowMajorAref (a, i)))
                }
            else
              R.DAtom (R.ASym (allocOpaqueDedup cur))
        | V.Pathname p =>
            if !inCompileFileDepth > 0 then
              let
                val ns = ClPathname.namestring p
                val rtOk =
                  let
                    val V.ClPathname r1 = p
                    val V.ClPathname r2 = ClPathname.parseNamestring ns
                  in
                    #host r1 = #host r2 andalso
                    #device r1 = #device r2 andalso
                    #directory r1 = #directory r2 andalso
                    #name r1 = #name r2 andalso
                    #ptype r1 = #ptype r2 andalso
                    #version r1 = #version r2 andalso
                    #logical r1 = #logical r2
                  end
                  handle _ => false
              in
                if rtOk then R.DPath ns
                else
                  case allocCfObjMarker cur of
                    SOME sym => R.DAtom (R.ASym sym)
                  | NONE => R.DPath ns
              end
            else
              R.DAtom (R.ASym (allocOpaqueDedup cur))
        | V.Clos _ =>
            if !inCompileFileDepth > 0 then
              (case allocCfObjMarker cur of
                 SOME sym => R.DAtom (R.ASym sym)
               | NONE => R.DAtom (R.ASym (allocOpaqueDedup cur)))
            else
              R.DAtom (R.ASym (allocOpaqueDedup cur))
        | V.Struct _ =>
            if !inCompileFileDepth > 0 then
              (case allocCfObjMarker cur of
                 SOME sym => R.DAtom (R.ASym sym)
               | NONE => R.DAtom (R.ASym (allocOpaqueDedup cur)))
            else
              R.DAtom (R.ASym (allocOpaqueDedup cur))
        | _ => R.DAtom (R.ASym (allocOpaqueDedup cur))
    in
      conv (0, v)
    end

  fun numLitToVal (nl : R.num_lit) : V.cl_val =
    case nl of
      R.NumInt z => V.intInfToVal z
    | R.NumRat (n, d) => V.ratToVal (Rational.make (n, d))
    | R.NumSFloat x => V.SFloat (V.realToSingle x)
    | R.NumDFloat x => V.DFloat x
    | R.NumComp (re, im) =>
        let
          fun nlToR (R.NumInt z) = V.Big z
            | nlToR (R.NumRat (n, d)) = V.Ratio (Rational.make (n, d))
            | nlToR (R.NumSFloat x) = V.SingleFloat x
            | nlToR (R.NumDFloat x) = V.DoubleFloat x
            | nlToR _ = V.Fix 0
        in
          V.makeComplex (nlToR re, nlToR im)
        end

  fun spannedToVal (sp : R.spanned) : V.cl_val =
    let
      val labels : V.cl_val IntMap.map ref = ref IntMap.empty
      val uninternedMap : Sym.sym IntMap.map ref = ref IntMap.empty

      fun conv (R.Spanned (node, _)) : V.cl_val =
        case node of
          R.SAtom a =>
            (case a of
               R.ANil => V.Nil
             | R.AT => V.tVal
             | R.ASym s =>
                 (case parseOpaqueMarkerName (Sym.name s) of
                    SOME id =>
                      (case Sym.homePkgId s of
                         NONE => lookupOpaqueMarker id
                       | SOME _ => V.symToVal (clSymFromInterpSym (uninternedMap, s)))
                  | NONE => V.symToVal (clSymFromInterpSym (uninternedMap, s)))
             | R.AChar c => V.Char c
             | R.ANum nl => numLitToVal nl)
        | R.SStr s => V.makeString s
        | R.SCons (a, d) => V.cons (conv a, conv d)
        | R.SVec vec => makeSimpleVecArr (Vector.map conv vec)
        | R.SBitVec bvec => makeBitVecArr bvec
        | R.SPath p => V.Pathname (ClPathname.parseNamestring p)
        | R.SStruct {typeName, slots} =>
            let
              val typeVal = V.symToVal (clSymFromInterpSym (uninternedMap, typeName))
              val plistVal =
                V.smlToList (List.concat (List.map (fn (k, vForm) =>
                  [V.symToVal (clSymFromInterpSym (uninternedMap, k)), conv vForm]) slots))
              fun call2 (V.Fun f, a, b) =
                    let
                      fun go (V.Fun2 fn2) = fn2 (a, b)
                        | go (V.FunN fnN) = fnN (Vector.fromList [a, b])
                        | go (V.FunNamed (_, inner)) = go inner
                        | go _ = sigCtrl "#S reader constructor arity mismatch"
                    in
                      go f
                    end
                | call2 _ = sigCtrl "#S reader constructor is not a function"
              val fnOpt =
                case V.internCl "%MAKE-STRUCT-FROM-S-READER" of
                  V.Sym ctorCell =>
                    let val s = Sym.cellSym ctorCell in
                      if Sym.fboundp (V.symRegistry, s) then SOME (Sym.symbolFunction (V.symRegistry, s))
                      else NONE
                    end
                | _ => NONE
            in
              case fnOpt of
                SOME fnVal => call2 (fnVal, typeVal, plistVal)
              | NONE => sigCtrl "#S literal requires COMMON-LISP::%MAKE-STRUCT-FROM-S-READER"
            end
        | R.SArray {dims, elems, ...} =>
            makeMultiDimArr (dims, Vector.map conv elems)
        | R.SLabelDef (lbl, inner) =>
            let
              fun defLabels (ns : int list, bsp as R.Spanned (bnode, _)) : V.cl_val =
                case bnode of
                  R.SLabelDef (m, rest) => defLabels (m :: ns, rest)
                | R.SCons (a, d) =>
                    let
                      val hdRef = ref V.Nil
                      val tlRef = ref V.Nil
                      val cell = V.Cons (hdRef, tlRef)
                      val () = List.app (fn n => labels := IntMap.insert (!labels, n, cell)) ns
                    in
                      hdRef := conv a;
                      tlRef := conv d;
                      cell
                    end
                | R.SVec vec =>
                    let
                      val n = Vector.length vec
                      val arr = A.makeArray {
                        dims = [n], elemType = V.ElemT, initialElement = NONE,
                        initialContents = NONE, fillPtr = NONE, adjustable = false,
                        displacedTo = NONE, displacedOffset = 0
                      }
                      val vecVal = V.Arr arr
                      val () = List.app (fn n0 => labels := IntMap.insert (!labels, n0, vecVal)) ns
                      fun fill i =
                        if i >= n then ()
                        else (ignore (A.rowMajorAset (arr, i, conv (Vector.sub (vec, i)))); fill (i + 1))
                    in
                      fill 0;
                      vecVal
                    end
                | R.SArray {dims, elems, ...} =>
                    let
                      val n = Vector.length elems
                      val arr = A.makeArray {
                        dims = dims, elemType = V.ElemT, initialElement = NONE,
                        initialContents = NONE, fillPtr = NONE, adjustable = false,
                        displacedTo = NONE, displacedOffset = 0
                      }
                      val arrVal = V.Arr arr
                      val () = List.app (fn n0 => labels := IntMap.insert (!labels, n0, arrVal)) ns
                      fun fill i =
                        if i >= n then ()
                        else (ignore (A.rowMajorAset (arr, i, conv (Vector.sub (elems, i)))); fill (i + 1))
                    in
                      fill 0;
                      arrVal
                    end
                | _ =>
                    let
                      val v = conv bsp
                    in
                      List.app (fn n0 => labels := IntMap.insert (!labels, n0, v)) ns;
                      v
                    end
            in
              defLabels ([lbl], inner)
            end
        | R.SLabelRef lbl =>
            (case IntMap.find (!labels, lbl) of
               SOME v => v
             | NONE => sigReader ("unresolved datum label #" ^ Int.toString lbl ^ "#"))
    in
      conv sp
    end

  (* ---- Bridge Core AST rewriting ---- *)

  fun constHasOpaque (cd : Core.const_datum) : bool =
    case cd of
      Core.CSym {pkg = NONE, name} => Option.isSome (parseOpaqueMarkerName name)
    | Core.CCons (a, d) => constHasOpaque a orelse constHasOpaque d
    | Core.CVec vec => Vector.exists constHasOpaque vec
    | Core.CGraph {nodes, ...} =>
        Vector.exists (fn Core.GAtom a => constHasOpaque a | _ => false) nodes
    | _ => false

  fun rebuildConstWithOpaque (cd : Core.const_datum) : Core.cl_exp =
    case cd of
      Core.CSym {pkg = NONE, name} =>
        (case parseOpaqueMarkerName name of
           SOME id =>
             (if !rewriteLamDepth > 0 then pinOpaqueMarker id else ();
              Core.PrimOp ("$bridge-opaque-lit", [Core.Lit (Core.CFix (IntInf.fromInt id))], Core.noSpan))
         | NONE => Core.Lit cd)
    | Core.CCons (a, d) =>
        if constHasOpaque cd then
          Core.PrimOp ("cons", [rebuildConstWithOpaque a, rebuildConstWithOpaque d], Core.noSpan)
        else
          Core.Lit cd
    | Core.CVec vec =>
        if constHasOpaque cd then
          Core.PrimOp ("vector", Vector.foldr (fn (x, acc) => rebuildConstWithOpaque x :: acc) [] vec, Core.noSpan)
        else
          Core.Lit cd
    | _ => Core.Lit cd

  fun rewriteExp
      (bVars : int IntMap.map,
       tVars : int IntMap.map,
       exp : Core.cl_exp) : Core.cl_exp =
    let
      fun rw e = rewriteExp (bVars, tVars, e)
      fun rwSpec ({req, opt, rest, key, allowOtherKeys, aux} : Core.lambda_spec) : Core.lambda_spec = {
        req = req,
        opt = map (fn {var, init, suppliedP} => {var = var, init = rw init, suppliedP = suppliedP}) opt,
        rest = rest,
        key = map (fn {key = k, var, init, suppliedP} => {key = k, var = var, init = rw init, suppliedP = suppliedP}) key,
        allowOtherKeys = allowOtherKeys,
        aux = map (fn {var, init} => {var = var, init = rw init}) aux
      }
      fun symLit ({pkg, name} : Core.sym_ref) : Core.cl_exp =
        Core.Lit (Core.CSym {pkg = pkg, name = name})
    in
      case exp of
        Core.Lit cd =>
          if constHasOpaque cd then rebuildConstWithOpaque cd
          else
            (case cd of
               Core.CVec vec =>
                 if Vector.length vec >= 16 andalso !rewriteLamDepth > 0 then
                   let
                     val cid = !constLitNextId
                     val () = constLitNextId := cid + 1
                     val () = constLitTbl := IntMap.insert (!constLitTbl, cid, (cd, ref NONE))
                   in
                     Core.PrimOp ("$bridge-const-lit", [Core.Lit (Core.CFix (IntInf.fromInt cid))], Core.noSpan)
                   end
                 else exp
             | _ => exp)
      | Core.LexRef _ => exp
      | Core.LexSet (v, rhs) => Core.LexSet (v, rw rhs)
      | Core.SpecRef {pkg = NONE, name} =>
          (case parseOpaqueMarkerName name of
             SOME id =>
               (if !rewriteLamDepth > 0 then pinOpaqueMarker id else ();
                Core.PrimOp ("$bridge-opaque-lit", [Core.Lit (Core.CFix (IntInf.fromInt id))], Core.noSpan))
           | NONE => Core.PrimOp ("$bridge-spec-ref", [symLit {pkg = NONE, name = name}], Core.noSpan))
      | Core.SpecRef sr =>
          Core.PrimOp ("$bridge-spec-ref", [symLit sr], Core.noSpan)
      | Core.SpecSet (sr, rhs) =>
          Core.PrimOp ("$bridge-spec-set", [symLit sr, rw rhs], Core.noSpan)
      | Core.SpecBind (binds, body) =>
          let
            val syms = map (fn (sr, _) => symLit sr) binds
            val vals = map (fn (_, rhs) => rw rhs) binds
            val symList = Core.PrimOp ("list", syms, Core.noSpan)
            val valList = Core.PrimOp ("list", vals, Core.noSpan)
            val thunk = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = emptySpec,
              body = rw body,
              span = Core.noSpan
            }
          in
            Core.PrimOp ("$bridge-spec-bind", [symList, valList, thunk], Core.noSpan)
          end
      | Core.Progv (sExp, vExp, body) =>
          let
            val thunk = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = emptySpec,
              body = rw body,
              span = Core.noSpan
            }
          in
            Core.PrimOp ("$bridge-progv", [rw sExp, rw vExp, thunk], Core.noSpan)
          end
      | Core.FunRef (Core.FunSym sr) =>
          Core.PrimOp ("$bridge-fun-ref", [symLit sr], Core.noSpan)
      | Core.FunRef (Core.FunSetf sr) =>
          Core.PrimOp ("$bridge-setf-fun-ref", [symLit sr], Core.noSpan)
      | Core.Lam {id, name, spec, body, span} =>
          let
            val () = rewriteLamDepth := !rewriteLamDepth + 1
            val res =
              (Core.Lam {id = id, name = name, spec = rwSpec spec, body = rw body, span = span}
               before (rewriteLamDepth := !rewriteLamDepth - 1))
              handle ex => (rewriteLamDepth := !rewriteLamDepth - 1; raise ex)
          in
            res
          end
      | Core.App (f, args, span) =>
          Core.App (rw f, map rw args, span)
      | Core.MVCall (f, args, span) =>
          Core.MVCall (rw f, map rw args, span)
      | Core.MVProg1 (first, rest) =>
          Core.MVProg1 (rw first, map rw rest)
      | Core.Values exps =>
          Core.Values (map rw exps)
      | Core.If (c, t, e) =>
          Core.If (rw c, rw t, rw e)
      | Core.Progn exps =>
          Core.Progn (map rw exps)
      | Core.Let (binds, body) =>
          Core.Let (map (fn (v, rhs) => (v, rw rhs)) binds, rw body)
      | Core.Labels (funs, body) =>
          let
            val () = rewriteLamDepth := !rewriteLamDepth + 1
            val funs' =
              (map (fn (v, {id, name, spec, body = fbody, span}) =>
                 (v, {id = id, name = name, spec = rwSpec spec, body = rw fbody, span = span})) funs
               before (rewriteLamDepth := !rewriteLamDepth - 1))
              handle ex => (rewriteLamDepth := !rewriteLamDepth - 1; raise ex)
          in
            Core.Labels (funs', rw body)
          end
      | Core.Block {id, name = _, escapes = _, body, span} =>
          let
            val tokVar = freshBridgeVar ()
            val bVars' = IntMap.insert (bVars, id, tokVar)
            val body' = rewriteExp (bVars', tVars, body)
            val thunk = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = emptySpec,
              body = body',
              span = span
            }
          in
            Core.Let ([(tokVar, Core.PrimOp ("$bridge-enter-extent", [], span))],
              Core.PrimOp ("$bridge-block", [Core.LexRef tokVar, thunk], span))
          end
      | Core.ReturnFrom {id, value, span} =>
          (case IntMap.find (bVars, id) of
             SOME tokVar =>
               let
                 val valsVar = freshBridgeVar ()
                 val mvFn = Core.Lam {
                   id = freshBridgeLamId (),
                   name = NONE,
                   spec = {
                     req = [],
                     opt = [],
                     rest = SOME valsVar,
                     key = [],
                     allowOtherKeys = false,
                     aux = []
                   },
                   body = Core.PrimOp ("$bridge-return-from-mv", [Core.LexRef tokVar, Core.LexRef valsVar], span),
                   span = span
                 }
               in
                 Core.MVCall (mvFn, [rw value], span)
               end
           | NONE =>
               Core.PrimOp ("$bridge-bad-return-from", [], span))
      | Core.Tagbody {id, escapes = _, entry, segments, span} =>
          let
            val tbVar = freshBridgeVar ()
            val tVars' = IntMap.insert (tVars, id, tbVar)
            val entry' = rewriteExp (bVars, tVars', entry)
            val segIdsLit = Core.Lit (Core.CVec (Vector.fromList (map (fn (sid, _, _) => Core.CFix (IntInf.fromInt sid)) segments)))
            val segThunks =
              map (fn (_, _, sb) =>
                Core.Lam {
                  id = freshBridgeLamId (),
                  name = NONE,
                  spec = emptySpec,
                  body = rewriteExp (bVars, tVars', sb),
                  span = span
                }) segments
            val entryThunk = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = emptySpec,
              body = entry',
              span = span
            }
          in
            Core.Let ([(tbVar, Core.PrimOp ("$bridge-enter-extent", [], span))],
              Core.PrimOp ("$bridge-tagbody", [Core.LexRef tbVar, entryThunk, segIdsLit] @ segThunks, span))
          end
      | Core.Go {tagbodyId, segId, span} =>
          (case IntMap.find (tVars, tagbodyId) of
             SOME tbVar =>
               Core.PrimOp ("$bridge-go", [Core.LexRef tbVar, Core.Lit (Core.CFix (IntInf.fromInt segId))], span)
           | NONE =>
               Core.PrimOp ("$bridge-bad-go", [], span))
      | Core.Catch (tagExp, body, span) =>
          let
            val thunk = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = emptySpec,
              body = rw body,
              span = span
            }
          in
            Core.PrimOp ("$bridge-catch", [rw tagExp, thunk], span)
          end
      | Core.Throw (tagExp, valExp, span) =>
          let
            val tagVar = freshBridgeVar ()
            val valsVar = freshBridgeVar ()
            val mvFn = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = {
                req = [],
                opt = [],
                rest = SOME valsVar,
                key = [],
                allowOtherKeys = false,
                aux = []
              },
              body = Core.PrimOp ("$bridge-throw-mv", [Core.LexRef tagVar, Core.LexRef valsVar], span),
              span = span
            }
          in
            Core.Let ([(tagVar, rw tagExp)], Core.MVCall (mvFn, [rw valExp], span))
          end
      | Core.UnwindProtect (protExp, cleanupExp, span) =>
          let
            val protThunk = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = emptySpec,
              body = rw protExp,
              span = span
            }
            val cleanThunk = Core.Lam {
              id = freshBridgeLamId (),
              name = NONE,
              spec = emptySpec,
              body = rw cleanupExp,
              span = span
            }
          in
            Core.PrimOp ("$bridge-unwind-protect", [protThunk, cleanThunk], span)
          end
      | Core.LoadTimeValue {form, readOnly, span, ...} =>
          Core.LoadTimeValue {
            id = freshBridgeLtvId (),
            form = rw form,
            readOnly = readOnly,
            span = span
          }
      | Core.PrimOp (name, args, span) =>
          Core.PrimOp (name, map rw args, span)
    end

  (* ---- Bridge VM & primitives ---- *)

  fun callInterpThunk (vm : I.vm, fnVal : I.value, args : I.value list) : I.value list =
    case I.apply (vm, fnVal, args) of
      I.Done vs => vs
    | I.Uncaught u => C.error (interpToVal u)
    | I.StepLimit => sigCtrl "interpreter step limit exceeded"

  fun needProperList (who : string, v : V.cl_val) : V.cl_val list =
    case V.listToSml v of
      SOME xs => xs
    | NONE => sigType (who ^ ": expected proper list", v, "LIST")

  fun primSym (iv : I.value) : Sym.sym =
    let
      val v = interpToVal iv
    in
      case V.resolveSym v of
        SOME s => s
      | NONE => sigType ("expected symbol", v, "SYMBOL")
    end

  fun primSymCell (iv : I.value) : V.cl_val Sym.cell =
    Sym.cellOf (V.symRegistry, primSym iv)

  fun setFunByName (nameVal : V.cl_val, fnVal : V.cl_val) : unit =
    case V.resolveSym nameVal of
      SOME s =>
        (ClPrims.unregisterRuntimeMacro s;
         Sym.setSymbolFunction (V.symRegistry, s, fnVal))
    | NONE =>
        (case V.listToSml nameVal of
           SOME [hdV, symV] =>
             (case (V.resolveSym hdV, V.resolveSym symV) of
                (SOME h, SOME s) =>
                  if Sym.homePkgId h = SOME Sym.clPkgId andalso Sym.name h = "SETF" then
                    Sym.setSymbolSetfFunction (V.symRegistry, s, fnVal)
                  else
                    sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
              | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
         | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))

  fun lookupFunByName (nameVal : V.cl_val) : V.cl_val =
    case V.resolveSym nameVal of
      SOME _ => ClSupport.rt_sym_fun nameVal
    | NONE =>
        (case V.listToSml nameVal of
           SOME [hdV, symV] =>
             (case (V.resolveSym hdV, V.resolveSym symV) of
                (SOME h, SOME _) =>
                  if Sym.homePkgId h = SOME Sym.clPkgId andalso Sym.name h = "SETF" then
                    ClSupport.rt_sym_setf_fun symV
                  else
                    sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
              | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
         | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))

  fun makeBridgeExtraPrims () : (string * (I.value list -> I.prim_result)) list =
    let
      fun vm () =
        case !bridgeVmRef of
          SOME v => v
        | NONE => sigCtrl "bridge VM not initialized"

      fun wrapClPrim (name : string) (args : I.value list) : I.prim_result =
        let
          val memo = newI2VMemo ()
          val revMemo = newV2IMemo ()
          val consLog : cons_i2v list ref = ref []
          val uMap : Sym.sym IntMap.map ref = ref IntMap.empty
          val argVals = map (fn a => interpToValTracked (memo, revMemo, consLog, uMap, a)) args
          val _ = C.mvCount := 1
          val v2iLog : cons_v2i list ref = ref []
          val res =
            ClPrims.callPrim (name, argVals)
            handle exn => (syncI2VAll (memo, revMemo, consLog, v2iLog); raise exn)
          val () = syncI2VAll (memo, revMemo, consLog, v2iLog)
        in
          I.PrimMV (map (fn x => valToInterpTracked (revMemo, memo, v2iLog, x)) (C.getValuesList res))
        end

      fun pExpandUninternedSym [I.VFix sidZ] =
            let val sid = IntInf.toInt sidZ in
              case !bridgeExpandEnvRef of
                SOME env0 =>
                  (case Ex.lookupUninternedSymById (env0, sid) of
                     SOME (vid, s) =>
                       (bridgeUninternedBindAlias (Sym.id s, vid, s);
                        I.PrimMV [I.VSym {id = vid, pkg = NONE, name = Sym.name s, uninterned = true}])
                   | NONE => sigProg "$expand-uninterned-sym: unknown symbol id")
              | NONE => sigProg "$expand-uninterned-sym: expander environment not initialized"
            end
        | pExpandUninternedSym _ = sigProg "$expand-uninterned-sym expects integer id"

      fun pConstLit [I.VFix z] =
            let val cid = IntInf.toInt z in
              case IntMap.find (!constLitTbl, cid) of
                SOME (cd, cell) =>
                  (case !cell of
                     SOME iv => I.PrimMV [iv]
                   | NONE =>
                       let
                         val vm = case !bridgeVmRef of SOME vm => vm | NONE => sigCtrl "bridge VM not initialized"
                         val iv = I.constToValue (vm, cd)
                         val () = cell := SOME iv
                       in
                         I.PrimMV [iv]
                       end)
              | NONE => sigCtrl "unknown const literal"
            end
        | pConstLit _ = sigCtrl "malformed const literal"

      fun pOpaqueLit [I.VFix z] =
            let
              val v = lookupOpaqueMarker (IntInf.toInt z)
              val iv =
                case !evalOpaqueMemoRef of
                  SOME m => valToInterpTracked (m, newI2VMemo (), ref [], v)
                | NONE => valToInterp v
            in
              I.PrimMV [iv]
            end
        | pOpaqueLit _ = sigCtrl "malformed opaque literal"

      fun pSpecRef [symIv] =
            let
              val cell = primSymCell symIv
            in
              case Sp.getSpecialVal cell of
                SOME v =>
                  let val sid = Sym.id (Sym.cellSym cell) in
                    case IntMap.find (!specIvCache, sid) of
                      SOME (cv, iv) =>
                        if E.eq (v, cv) then I.PrimMV [iv]
                        else
                          let val iv' = valToInterp v in
                            if isCacheableSpecIv iv' then
                              specIvCache := IntMap.insert (!specIvCache, sid, (v, iv'))
                            else ();
                            I.PrimMV [iv']
                          end
                    | NONE =>
                        let val iv' = valToInterp v in
                          if isCacheableSpecIv iv' then
                            specIvCache := IntMap.insert (!specIvCache, sid, (v, iv'))
                          else ();
                          I.PrimMV [iv']
                        end
                  end
              | NONE => sigUnboundVar (V.symToVal (Sym.cellSym cell))
            end
        | pSpecRef _ = sigProg "$bridge-spec-ref expects 1 argument"

      fun pSpecSet [symIv, valIv] =
            let
              val cell = primSymCell symIv
              val s = Sym.cellSym cell
              val cv = interpToVal valIv
            in
              if Sym.isConstant s then
                sigProg ("cannot assign to constant " ^ Sym.name s)
              else
                (Sp.setSpecialVal (cell, cv);
                 if isCacheableSpecIv valIv then
                   specIvCache := IntMap.insert (!specIvCache, Sym.id s, (cv, valIv))
                 else ();
                 I.PrimMV [valIv])
            end
        | pSpecSet _ = sigProg "$bridge-spec-set expects 2 arguments"

      fun pSpecBind [symsIv, valsIv, thunk] =
            let
              fun seqToList I.VNil = []
                | seqToList (I.VCons {car, cdr, ...}) = !car :: seqToList (!cdr)
                | seqToList (I.VVec {elems, ...}) = Array.foldr op:: [] elems
                | seqToList _ = sigProg "$bridge-spec-bind expects symbol/value sequences"
              val symList = seqToList symsIv
              val valList = seqToList valsIv
              val mark = Sp.mark ()
              val savedCache : (int * (V.cl_val * I.value) option) list ref = ref []
              fun restoreCache () =
                List.app (fn (sid, prevOpt) =>
                  case prevOpt of
                    SOME e => specIvCache := IntMap.insert (!specIvCache, sid, e)
                  | NONE => ()) (!savedCache)
              fun bind ([], []) = ()
                | bind (sIv :: sr, vIv :: vr) =
                    let
                      val cell = primSymCell sIv
                      val sid = Sym.id (Sym.cellSym cell)
                      val cv = interpToVal vIv
                    in
                      ignore (Sp.pushBinding (cell, cv));
                      if isCacheableSpecIv vIv then
                        (savedCache := (sid, IntMap.find (!specIvCache, sid)) :: !savedCache;
                         specIvCache := IntMap.insert (!specIvCache, sid, (cv, vIv)))
                      else ();
                      bind (sr, vr)
                    end
                | bind _ = sigProg "$bridge-spec-bind: mismatched symbol/value lengths"
              val _ = bind (symList, valList)
              val vs =
                callInterpThunk (vm (), thunk, [])
                handle exn => (Sp.unwindTo mark; restoreCache (); raise exn)
            in
              Sp.unwindTo mark;
              restoreCache ();
              I.PrimMV vs
            end
        | pSpecBind _ = sigProg "$bridge-spec-bind expects 3 arguments"

      fun pProgv [symsIv, valsIv, thunk] =
            let
              val symsList = needProperList ("PROGV", interpToVal symsIv)
              val valsList = needProperList ("PROGV", interpToVal valsIv)
              val cells =
                map (fn sv =>
                  case V.resolveSym sv of
                    SOME s => Sym.cellOf (V.symRegistry, s)
                  | NONE => sigType ("PROGV: expected symbol", sv, "SYMBOL")) symsList
              val resRef = ref ([] : I.value list)
            in
              Sp.progv (cells, valsList, fn () =>
                (resRef := callInterpThunk (vm (), thunk, []);
                 V.Nil));
              I.PrimMV (!resRef)
            end
        | pProgv _ = sigProg "$bridge-progv expects 3 arguments"

      fun pFunRef [symIv] =
            let
              val s = primSym symIv
            in
              if Sym.fboundp (V.symRegistry, s) then
                I.PrimMV [valToInterp (Sym.symbolFunction (V.symRegistry, s))]
              else
                sigUndefFun (V.symToVal s)
            end
        | pFunRef _ = sigProg "$bridge-fun-ref expects 1 argument"

      fun pSetfFunRef [symIv] =
            let
              val s = primSym symIv
              val sv = V.symToVal s
              val fname = V.cons (V.symToVal (internClSym "SETF"), V.cons (sv, V.Nil))
            in
              if Sym.setfBoundp (V.symRegistry, s) then
                I.PrimMV [valToInterp (Sym.symbolSetfFunction (V.symRegistry, s))]
              else
                sigUndefFun fname
            end
        | pSetfFunRef _ = sigProg "$bridge-setf-fun-ref expects 1 argument"

      fun pEnterExtent [] =
            let
              val (tok, alive) = C.enterExtent ()
            in
              I.PrimMV [I.VOpaque (BridgeOpaqueExtent (tok, alive))]
            end
        | pEnterExtent _ = sigProg "$bridge-enter-extent expects 0 arguments"

      fun pBlock [I.VOpaque (BridgeOpaqueExtent (tok, alive)), thunk] =
            let
              val vs =
                callInterpThunk (vm (), thunk, [])
                handle C.ClExit (t, pv) =>
                  if t = tok then
                    map valToInterp (C.getValuesList pv)
                  else
                    (alive := false;
                     raise C.ClExit (t, pv))
                | exn =>
                    (alive := false;
                     raise exn)
            in
              alive := false;
              I.PrimMV vs
            end
        | pBlock _ = sigProg "$bridge-block expects 2 arguments"

      fun pReturnFromMv [I.VOpaque (BridgeOpaqueExtent (tok, alive)), valsIv] =
            if not (!alive) then
              sigCtrl "RETURN-FROM target block extent has ended"
            else
              let
                fun toList I.VNil = []
                  | toList (I.VCons {car, cdr, ...}) = interpToVal (!car) :: toList (!cdr)
                  | toList x = [interpToVal x]
                val pv = C.setValuesList (toList valsIv)
              in
                raise C.ClExit (tok, pv)
              end
        | pReturnFromMv _ = sigProg "$bridge-return-from-mv expects 2 arguments"

      fun pBadReturnFrom _ =
        sigCtrl "RETURN-FROM target block is not active"

      fun pTagbody (I.VOpaque (BridgeOpaqueExtent (tok, alive)) :: entryThunk :: I.VVec {elems = segIds, ...} :: segThunks) =
            let
              val segArr = Vector.fromList segThunks
              val nSegs = Vector.length segArr

              fun findSegIdx (target : IntInf.int, i : int) : int option =
                if i >= nSegs then NONE
                else
                  case Array.sub (segIds, i) of
                    I.VFix z => if z = target then SOME i else findSegIdx (target, i + 1)
                  | _ => findSegIdx (target, i + 1)

              fun runIdx (idx : int) : I.value list =
                if idx >= nSegs then
                  [I.VNil]
                else
                  let
                    val thunk = if idx < 0 then entryThunk else Vector.sub (segArr, idx)
                    val jumped =
                      (ignore (callInterpThunk (vm (), thunk, [])); NONE)
                      handle C.ClExit (t, pv) =>
                        if t = tok then
                          (case V.valToIntInf pv of
                             SOME sid =>
                               (case findSegIdx (sid, 0) of
                                  SOME nextI => SOME nextI
                                | NONE => sigCtrl "GO target segment not found")
                           | NONE => sigCtrl "corrupt GO payload")
                        else
                          raise C.ClExit (t, pv)
                  in
                    case jumped of
                      SOME nextI => runIdx nextI
                    | NONE => runIdx (idx + 1)
                  end

              val res =
                runIdx ~1
                handle exn => (alive := false; raise exn)
            in
              alive := false;
              I.PrimMV res
            end
        | pTagbody _ = sigProg "$bridge-tagbody malformed arguments"

      fun pGo [I.VOpaque (BridgeOpaqueExtent (tok, alive)), I.VFix segId] =
            if not (!alive) then
              sigCtrl "GO target tagbody extent has ended"
            else
              raise C.ClExit (tok, V.intInfToVal segId)
        | pGo _ = sigProg "$bridge-go expects 2 arguments"

      fun pBadGo _ =
        sigCtrl "GO target tagbody is not active"

      fun pCatch [tagIv, thunk] =
            let
              val tagVal = interpToVal tagIv
              val (cid, saved) = C.pushCatch tagVal
              val vs =
                callInterpThunk (vm (), thunk, [])
                handle C.ClThrow (tCid, pv) =>
                  if tCid = cid then
                    map valToInterp (C.getValuesList pv)
                  else
                    (C.popCatch saved;
                     raise C.ClThrow (tCid, pv))
                | exn =>
                    (C.popCatch saved;
                     raise exn)
            in
              C.popCatch saved;
              I.PrimMV vs
            end
        | pCatch _ = sigProg "$bridge-catch expects 2 arguments"

      fun pThrowMv [tagIv, valsIv] =
            let
              val tagVal = interpToVal tagIv
              fun toList I.VNil = []
                | toList (I.VCons {car, cdr, ...}) = interpToVal (!car) :: toList (!cdr)
                | toList x = [interpToVal x]
              val pv = C.setValuesList (toList valsIv)
            in
              C.throwTo (tagVal, pv)
            end
        | pThrowMv _ = sigProg "$bridge-throw-mv expects 2 arguments"

      fun pUnwindProtect [protThunk, cleanThunk] =
            let
              val vs =
                callInterpThunk (vm (), protThunk, [])
                handle exn =>
                  let
                    val snap = C.saveMV V.Nil
                    val _ = callInterpThunk (vm (), cleanThunk, [])
                    val _ = C.restoreMV snap
                  in
                    raise exn
                  end
              val _ = callInterpThunk (vm (), cleanThunk, [])
            in
              I.PrimMV vs
            end
        | pUnwindProtect _ = sigProg "$bridge-unwind-protect expects 2 arguments"

      fun pDefun [nameIv, fnIv] =
            let
              val nameVal = interpToVal nameIv
              val fnVal = interpToVal fnIv
            in
              setFunByName (nameVal, fnVal);
              I.PrimMV [nameIv]
            end
        | pDefun _ = sigProg "$defun expects 2 arguments"

      fun pSetFdefinition [nameIv, fnIv] =
            let
              val nameVal = interpToVal nameIv
              val fnVal = interpToVal fnIv
              val isFn =
                case fnVal of
                  V.Fun _ => true
                | V.Clos (V.ClClosInstance i) => Option.isSome (!(#funcallable i))
                | _ => false
              val () = if isFn then () else sigType ("(setf fdefinition): expected function", fnVal, "FUNCTION")
            in
              setFunByName (nameVal, fnVal);
              I.PrimMV [fnIv]
            end
        | pSetFdefinition _ = sigProg "$set-fdefinition expects 2 arguments"

      fun isSpecialOpSym (s : Sym.sym) : bool =
        Sym.homePkgId s = SOME Sym.clPkgId andalso
        (case Sym.name s of
           "BLOCK" => true | "CATCH" => true | "EVAL-WHEN" => true | "FLET" => true
         | "FUNCTION" => true | "GO" => true | "IF" => true | "LABELS" => true
         | "LET" => true | "LET*" => true | "LOAD-TIME-VALUE" => true | "LOCALLY" => true
         | "MACROLET" => true | "MULTIPLE-VALUE-CALL" => true | "MULTIPLE-VALUE-PROG1" => true
         | "PROGN" => true | "PROGV" => true | "QUOTE" => true | "RETURN-FROM" => true
         | "SETQ" => true | "SYMBOL-MACROLET" => true | "TAGBODY" => true | "THE" => true
         | "THROW" => true | "UNWIND-PROTECT" => true
         | _ => false)

      fun isCoreBuiltinMacroSym (s : Sym.sym) : bool =
        Sym.homePkgId s = SOME Sym.clPkgId andalso
        (case Sym.name s of
           "COND" => true | "AND" => true | "OR" => true | "PROG1" => true | "PROG2" => true
         | "LAMBDA" => true | "DEFUN" => true | "DEFMACRO" => true
         | "DEFINE-SYMBOL-MACRO" => true | "DEFINE-COMPILER-MACRO" => true
         | "DECLAIM" => true | "DEFVAR" => true | "DEFPARAMETER" => true | "DEFCONSTANT" => true
         | "IN-PACKAGE" => true | "DEFPACKAGE" => true | "PSETQ" => true
         | _ => false)

      fun pFdefinition [nameIv] =
            let
              val nameVal = interpToVal nameIv
              val resVal =
                case V.resolveSym nameVal of
                  SOME s =>
                    (Sym.symbolFunction (V.symRegistry, s)
                     handle Sym.UndefinedFunction _ =>
                       let
                         val hasExpMacro =
                           case !bridgeExpandEnvRef of
                             SOME env0 => Option.isSome (Ex.macroFunction (env0, s))
                           | NONE => false
                       in
                         if isSpecialOpSym s then
                           V.cons (V.internKw "SPECIAL-OPERATOR", nameVal)
                         else if Option.isSome (ClPrims.lookupRuntimeMacro s) orelse isCoreBuiltinMacroSym s orelse hasExpMacro then
                           V.cons (V.internKw "MACRO", nameVal)
                         else sigUndefFun nameVal
                       end)
                | NONE => lookupFunByName nameVal
            in
              I.PrimMV [valToInterp resVal]
            end
        | pFdefinition _ = sigProg "$fdefinition expects 1 argument"

      fun pCompiledFunctionP [argIv] =
            let
              val isComp =
                case argIv of
                  I.VFun (I.FPrim _) => true
                | I.VFun (I.FClosure {uid, ...}) => IntSet.member (!compiledFunUids, uid)
                | I.VOpaque (BridgeOpaqueVal (V.Fun (V.FunNamed (tag, _)))) =>
                    if String.isPrefix "$BFN:" tag then
                      (case Int.fromString (String.extract (tag, 5, NONE)) of
                         SOME fid =>
                           (case bridgeFunFind fid of
                              SOME (I.VFun (I.FClosure {uid, ...})) => IntSet.member (!compiledFunUids, uid)
                            | SOME (I.VFun (I.FPrim _)) => true
                            | _ => true)
                       | NONE => true)
                    else true
                | I.VOpaque (BridgeOpaqueVal (V.Fun _)) => true
                | _ => false
            in
              I.PrimMV [if isComp then I.VT else I.VNil]
            end
        | pCompiledFunctionP _ = sigProg "compiled-function-p expects 1 argument"

      fun pFboundp [nameIv] =
            let
              val nameVal = interpToVal nameIv
            in
              case V.resolveSym nameVal of
                SOME s =>
                  let
                    val hasExpMacro =
                      case !bridgeExpandEnvRef of
                        SOME env0 => Option.isSome (Ex.macroFunction (env0, s))
                      | NONE => false
                    val bound =
                      Sym.fboundp (V.symRegistry, s)
                      orelse isSpecialOpSym s
                      orelse isCoreBuiltinMacroSym s
                      orelse Option.isSome (ClPrims.lookupRuntimeMacro s)
                      orelse hasExpMacro
                  in
                    I.PrimMV [if bound then I.VT else I.VNil]
                  end
              | NONE =>
                  (case V.listToSml nameVal of
                     SOME [hdV, symV] =>
                       (case (V.resolveSym hdV, V.resolveSym symV) of
                          (SOME h, SOME s) =>
                            if Sym.homePkgId h = SOME Sym.clPkgId andalso Sym.name h = "SETF" then
                              I.PrimMV [if Sym.setfBoundp (V.symRegistry, s) then I.VT else I.VNil]
                            else
                              sigType ("FBOUNDP: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
                        | _ => sigType ("FBOUNDP: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                   | _ => sigType ("FBOUNDP: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
            end
        | pFboundp _ = sigProg "$fboundp expects 1 argument"

      fun pFmakunbound [nameIv] =
            let
              val nameVal = interpToVal nameIv
            in
              (case V.resolveSym nameVal of
                 SOME s =>
                   (ignore (Sym.fmakunbound (V.symRegistry, s));
                    ClPrims.unregisterRuntimeMacro s)
               | NONE =>
                   (case V.listToSml nameVal of
                      SOME [hdV, symV] =>
                        (case (V.resolveSym hdV, V.resolveSym symV) of
                           (SOME h, SOME s) =>
                             if Sym.homePkgId h = SOME Sym.clPkgId andalso Sym.name h = "SETF" then
                               ignore (Sym.fmakunboundSetf (V.symRegistry, s))
                             else
                               sigType ("FMAKUNBOUND: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
                         | _ => sigType ("FMAKUNBOUND: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                    | _ => sigType ("FMAKUNBOUND: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")));
              I.PrimMV [nameIv]
            end
        | pFmakunbound _ = sigProg "$fmakunbound expects 1 argument"

      fun pProclaimSpecial [symIv] =
            let
              val s = primSym symIv
            in
              Sym.setSpecial (s, true);
              I.PrimMV [I.VT]
            end
        | pProclaimSpecial _ = sigProg "$proclaim-special expects 1 argument"

      fun pBoundp [symIv] =
            let
              val cell = primSymCell symIv
            in
              I.PrimMV [if Option.isSome (Sp.getSpecialVal cell) then I.VT else I.VNil]
            end
        | pBoundp _ = sigProg "$boundp expects 1 argument"

      fun pMakunbound [symIv] =
            let
              val cell = primSymCell symIv
            in
              Sp.setSpecialVal (cell, V.Unbound);
              I.PrimMV [symIv]
            end
        | pMakunbound _ = sigProg "$makunbound expects 1 argument"

      fun pHandlerBind [pairsIv, thunk] =
            let
              val pairs = needProperList ("$handler-bind", interpToVal pairsIv)
              val parsed =
                map (fn p =>
                  case p of
                    V.Cons (tsRef, fnRef) =>
                      let
                        val fnVal =
                          case !fnRef of
                            V.Cons (fHd, _) => !fHd
                          | other => other
                      in
                        {condType = !tsRef, handler = C.toFun fnVal}
                      end
                  | _ => sigProg "$handler-bind: malformed handler entry") pairs
              val resRef = ref ([] : I.value list)
            in
              ignore (C.withHandlerBind (parsed, fn () =>
                (resRef := callInterpThunk (vm (), thunk, []);
                 V.Nil)));
              I.PrimMV (!resRef)
            end
        | pHandlerBind _ = sigProg "$handler-bind expects 2 arguments"

      fun pRestartBind [entriesIv, thunk] =
            let
              val entries = needProperList ("$restart-bind", interpToVal entriesIv)
              fun toRestartSpec entry =
                case V.listToSml entry of
                  SOME (nameVal :: fnVal :: rest) =>
                    let
                      val nmSym =
                        case V.resolveSym nameVal of
                          SOME s => s
                        | NONE => sigType ("RESTART-BIND: expected symbol name", nameVal, "SYMBOL")
                      val (interpOpt, reportOpt, testOpt, assocOpt) =
                        case rest of
                          [iO, rO, tO, aO] => (iO, rO, tO, aO)
                        | [iO, rO, tO] => (iO, rO, tO, V.Nil)
                        | [iO, rO] => (iO, rO, V.Nil, V.Nil)
                        | [iO] => (iO, V.Nil, V.Nil, V.Nil)
                        | _ => (V.Nil, V.Nil, V.Nil, V.Nil)
                    in
                      V.ClRestart {
                        id = V.freshObjId (),
                        name = nmSym,
                        function = C.toFun fnVal,
                        interactive = if V.isTruthy interpOpt then SOME (C.toFun interpOpt) else NONE,
                        report = if V.isTruthy reportOpt then SOME (C.toFun reportOpt) else NONE,
                        test = if V.isTruthy testOpt then SOME (C.toFun testOpt) else NONE,
                        conditions = ref (if V.isTruthy assocOpt then [assocOpt] else [])
                      }
                    end
                | _ => sigProg "$restart-bind: malformed restart entry"
              val specs = map toRestartSpec entries
              val resRef = ref ([] : I.value list)
            in
              ignore (C.withRestartBind (specs, fn () =>
                (resRef := callInterpThunk (vm (), thunk, []);
                 V.Nil)));
              I.PrimMV (!resRef)
            end
        | pRestartBind _ = sigProg "$restart-bind expects 2 arguments"

      fun pWithCondRestarts [condIv, restartsIv, thunk] =
            let
              val condVal = interpToVal condIv
              val restarts =
                map (fn rv =>
                  case rv of
                    V.Restart r => r
                  | _ => sigType ("WITH-CONDITION-RESTARTS: expected restart", rv, "RESTART"))
                  (needProperList ("WITH-CONDITION-RESTARTS", interpToVal restartsIv))
              val resRef = ref ([] : I.value list)
            in
              ignore (C.withConditionRestarts (condVal, restarts, fn () =>
                (resRef := callInterpThunk (vm (), thunk, []);
                 V.Nil)));
              I.PrimMV (!resRef)
            end
        | pWithCondRestarts _ = sigProg "$with-condition-restarts expects 3 arguments"

      fun pMakeCondition (tyIv :: slotIvs) =
            let
              val cond = (!C.makeConditionHook) (interpToVal tyIv, List.map interpToVal slotIvs)
            in
              I.PrimMV [valToInterp cond]
            end
        | pMakeCondition [] = sigProg "$make-condition expects at least 1 argument"

      fun isCondVal (v : V.cl_val) : bool =
        case v of
          V.Struct _ => C.isConditionStruct v
        | V.Clos _ => true
        | _ => false

      fun pSignal (args : I.value list) : I.prim_result =
        let
          val cond =
            case args of
              [] => sigProg "SIGNAL expects at least 1 argument"
            | [x] =>
                let
                  val vx = interpToVal x
                in
                  if isCondVal vx then vx
                  else
                    case V.resolveSym vx of
                      SOME _ => (!C.makeConditionHook) (vx, [])
                    | NONE => C.makeSimpleCondition ("SIMPLE-CONDITION", Strm.formatSimple vx, [])
                end
            | (datum :: rest) =>
                let
                  val vd = interpToVal datum
                in
                  if isCondVal vd then vd
                  else
                    case V.resolveSym vd of
                      SOME _ => (!C.makeConditionHook) (vd, map interpToVal rest)
                    | NONE =>
                        let
                          val fmt = ClPrims.callPrim ("format", V.Nil :: vd :: map interpToVal rest)
                        in
                          C.makeSimpleCondition ("SIMPLE-CONDITION",
                            case fmt of V.Arr a => if A.isString a then A.stringToUtf8 a else "" | _ => "",
                            [])
                        end
                end
        in
          ignore (C.signal cond);
          I.PrimMV [I.VNil]
        end

      fun pError (args : I.value list) : I.prim_result =
        let
          val cond =
            case args of
              [] => sigProg "ERROR expects at least 1 argument"
            | [x] =>
                let
                  val vx = interpToVal x
                in
                  if isCondVal vx then vx
                  else
                    case V.resolveSym vx of
                      SOME _ => (!C.makeConditionHook) (vx, [])
                    | NONE =>
                        C.makeSimpleCondition ("SIMPLE-ERROR",
                          case vx of V.Arr a => if A.isString a then A.stringToUtf8 a else Strm.formatSimple vx
                          | _ => Strm.formatSimple vx,
                          [])
                end
            | (datum :: rest) =>
                let
                  val vd = interpToVal datum
                in
                  if isCondVal vd then vd
                  else
                    case V.resolveSym vd of
                      SOME _ => (!C.makeConditionHook) (vd, map interpToVal rest)
                    | NONE =>
                        let
                          val fmt = ClPrims.callPrim ("format", V.Nil :: vd :: map interpToVal rest)
                        in
                          C.makeSimpleCondition ("SIMPLE-ERROR",
                            case fmt of V.Arr a => if A.isString a then A.stringToUtf8 a else "" | _ => "",
                            [])
                        end
                end
        in
          C.error cond
        end

      fun pCerror (args : I.value list) : I.prim_result =
        case args of
          cMsgIv :: datumIv :: rest =>
            let
              val cMsg =
                case interpToVal cMsgIv of
                  V.Arr a => if A.isString a then A.stringToUtf8 a else Strm.formatSimple (interpToVal cMsgIv)
                | v => Strm.formatSimple v
              val vd = interpToVal datumIv
              val cond =
                if isCondVal vd then vd
                else
                  case V.resolveSym vd of
                    SOME _ => (!C.makeConditionHook) (vd, map interpToVal rest)
                  | NONE =>
                      let
                        val fmt = ClPrims.callPrim ("format", V.Nil :: vd :: map interpToVal rest)
                      in
                        C.makeSimpleCondition ("SIMPLE-ERROR",
                          case fmt of V.Arr a => if A.isString a then A.stringToUtf8 a else "" | _ => "",
                          [])
                      end
            in
              ignore (C.cerror (cMsg, cond));
              I.PrimMV [I.VNil]
            end
        | _ => sigProg "CERROR expects at least 2 arguments"

      fun pWarn (args : I.value list) : I.prim_result =
        case args of
          datumIv :: rest =>
            let
              val vd = interpToVal datumIv
              val cond =
                if isCondVal vd then vd
                else
                  case V.resolveSym vd of
                    SOME _ => (!C.makeConditionHook) (vd, map interpToVal rest)
                  | NONE =>
                      let
                        val fmt = ClPrims.callPrim ("format", V.Nil :: vd :: map interpToVal rest)
                      in
                        C.makeSimpleCondition ("SIMPLE-WARNING",
                          case fmt of V.Arr a => if A.isString a then A.stringToUtf8 a else "" | _ => "",
                          [])
                      end
            in
              ignore (C.warn cond);
              I.PrimMV [I.VNil]
            end
        | [] => sigProg "WARN expects at least 1 argument"

      fun tryCallClSym (clName : string, fallback : I.value list -> I.prim_result) (args : I.value list) : I.prim_result =
        let val sym = internClSym clName in
          if Sym.fboundp (V.symRegistry, sym) then
            let
              val fnVal = Sym.symbolFunction (V.symRegistry, sym)
              val argVals = Vector.fromList (map interpToVal args)
              val _ = C.mvCount := 1
              val res = C.callVal (fnVal, argVals)
            in
              I.PrimMV (map valToInterp (C.getValuesList res))
            end
          else
            fallback args
        end

      fun pComputeRestarts args =
        let
          val condOpt =
            case args of
              [] => NONE
            | [I.VNil] => NONE
            | [c] => SOME (interpToVal c)
            | _ => sigProg "COMPUTE-RESTARTS: too many arguments"
          val rs = C.computeRestarts condOpt
        in
          I.PrimMV [valToInterp (V.smlToList (map V.Restart rs))]
        end

      fun pFindRestart args =
        let
          val (idVal, condOpt) =
            case args of
              [idIv] => (interpToVal idIv, NONE)
            | [idIv, I.VNil] => (interpToVal idIv, NONE)
            | [idIv, c] => (interpToVal idIv, SOME (interpToVal c))
            | _ => sigProg "FIND-RESTART expects 1 or 2 arguments"
        in
          case C.findRestart (idVal, condOpt) of
            SOME r => I.PrimMV [valToInterp (V.Restart r)]
          | NONE => I.PrimMV [I.VNil]
        end

      fun pInvokeRestart (rIv :: argIvs) =
            let
              val rv = interpToVal rIv
              val argVals = map interpToVal argIvs
              val _ = C.mvCount := 1
              val res = C.invokeRestart (rv, argVals)
            in
              I.PrimMV (map valToInterp (C.getValuesList res))
            end
        | pInvokeRestart [] = sigProg "INVOKE-RESTART expects at least 1 argument"

      fun pRplaca [cellIv as I.VCons {id, car, ...}, newValIv] =
            (case bridgeConsFind id of
               SOME {vhd, lastVhd, ...} =>
                 let val nv = interpToVal newValIv in
                   vhd := nv;
                   lastVhd := nv;
                   car := newValIv;
                   I.PrimMV [cellIv]
                 end
             | NONE =>
                 (car := newValIv;
                  I.PrimMV [cellIv]))
        | pRplaca [x, _] = sigType ("RPLACA: expected cons", interpToVal x, "CONS")
        | pRplaca _ = sigProg "RPLACA expects 2 arguments"

      fun pRplacd [cellIv as I.VCons {id, cdr, ...}, newValIv] =
            (case bridgeConsFind id of
               SOME {vtl, lastVtl, ...} =>
                 let val nv = interpToVal newValIv in
                   vtl := nv;
                   lastVtl := nv;
                   cdr := newValIv;
                   I.PrimMV [cellIv]
                 end
             | NONE =>
                 (cdr := newValIv;
                  I.PrimMV [cellIv]))
        | pRplacd [x, _] = sigType ("RPLACD: expected cons", interpToVal x, "CONS")
        | pRplacd _ = sigProg "RPLACD expects 2 arguments"

      fun bridgeCarOf (I.VCons {id, car, ...}) =
            (case bridgeConsFind id of
               SOME {vhd, lastVhd, ...} =>
                 let val cur = !vhd in
                   if E.eq (cur, !lastVhd) then !car
                   else
                     let val iv = valToInterp cur in
                       lastVhd := cur;
                       car := iv;
                       iv
                     end
                 end
             | NONE => !car)
        | bridgeCarOf _ = I.VNil

      fun bridgeCdrOf (I.VCons {id, cdr, ...}) =
            (case bridgeConsFind id of
               SOME {vtl, lastVtl, ...} =>
                 let val cur = !vtl in
                   if E.eq (cur, !lastVtl) then !cdr
                   else
                     let val iv = valToInterp cur in
                       lastVtl := cur;
                       cdr := iv;
                       iv
                     end
                 end
             | NONE => !cdr)
        | bridgeCdrOf _ = I.VNil

      fun pCar [I.VNil] = I.PrimMV [I.VNil]
        | pCar [cell as I.VCons _] = I.PrimMV [bridgeCarOf cell]
        | pCar [x] = sigType ("CAR: expected list", interpToVal x, "LIST")
        | pCar _ = sigProg "CAR expects 1 argument"

      fun pCdr [I.VNil] = I.PrimMV [I.VNil]
        | pCdr [cell as I.VCons _] = I.PrimMV [bridgeCdrOf cell]
        | pCdr [x] = sigType ("CDR: expected list", interpToVal x, "LIST")
        | pCdr _ = sigProg "CDR expects 1 argument"

      fun pNth [nIv, lstIv] =
            let
              val n =
                case nIv of
                  I.VFix z =>
                    if z < 0 then sigType ("NTH: negative index", interpToVal nIv, "UNSIGNED-BYTE")
                    else z
                | _ => sigType ("NTH: expected non-negative integer", interpToVal nIv, "UNSIGNED-BYTE")
              fun lp (_, I.VNil) = I.VNil
                | lp (k, cell as I.VCons _) =
                    if k = 0 then bridgeCarOf cell
                    else lp (k - 1, bridgeCdrOf cell)
                | lp (_, bad) = sigType ("NTH: expected list", interpToVal bad, "LIST")
            in
              I.PrimMV [lp (n, lstIv)]
            end
        | pNth _ = sigProg "NTH expects 2 arguments"

      fun pNthcdr [nIv, lstIv] =
            let
              val n =
                case nIv of
                  I.VFix z =>
                    if z < 0 then sigType ("NTHCDR: negative index", interpToVal nIv, "UNSIGNED-BYTE")
                    else z
                | _ => sigType ("NTHCDR: expected non-negative integer", interpToVal nIv, "UNSIGNED-BYTE")
              fun lp (k, cur) =
                if k = 0 then cur
                else
                  case cur of
                    I.VNil => I.VNil
                  | I.VCons _ => lp (k - 1, bridgeCdrOf cur)
                  | bad => sigType ("NTHCDR: expected list", interpToVal bad, "LIST")
            in
              I.PrimMV [lp (n, lstIv)]
            end
        | pNthcdr _ = sigProg "NTHCDR expects 2 arguments"

      fun pLast (lstIv :: opt) =
            let
              val n =
                case opt of
                  [] => 1 : IntInf.int
                | [nv] =>
                    (case nv of
                       I.VFix z =>
                         if z < 0 then sigType ("LAST: negative count", interpToVal nv, "UNSIGNED-BYTE")
                         else z
                     | _ => sigType ("LAST: expected non-negative integer", interpToVal nv, "UNSIGNED-BYTE"))
                | _ => sigProg "LAST expects 1 or 2 arguments"
            in
              case lstIv of
                I.VNil => I.PrimMV [I.VNil]
              | I.VCons _ =>
                  let
                    fun countLen (cur as I.VCons _, acc) = countLen (bridgeCdrOf cur, acc + 1)
                      | countLen (_, acc) = acc
                    val total = countLen (lstIv, 0 : IntInf.int)
                    fun drop (cur, k) =
                      if k <= 0 then cur
                      else
                        case cur of
                          I.VCons _ => drop (bridgeCdrOf cur, k - 1)
                        | _ => cur
                  in
                    I.PrimMV [if n >= total then lstIv else drop (lstIv, total - n)]
                  end
              | _ => sigType ("LAST: expected list", interpToVal lstIv, "LIST")
            end
        | pLast _ = sigProg "LAST expects 1 or 2 arguments"

      fun pCopyList [I.VNil] = I.PrimMV [I.VNil]
        | pCopyList [lstIv as I.VCons _] =
            let
              fun copy (cur as I.VCons _) =
                    let
                      val hd = bridgeCarOf cur
                      val tl = copy (bridgeCdrOf cur)
                    in
                      I.VCons {id = freshBridgeConsId (), car = ref hd, cdr = ref tl}
                    end
                | copy tail = tail
            in
              I.PrimMV [copy lstIv]
            end
        | pCopyList [bad] = sigType ("COPY-LIST: expected list", interpToVal bad, "LIST")
        | pCopyList _ = sigProg "COPY-LIST expects 1 argument"

      fun pNreverse [I.VNil] = I.PrimMV [I.VNil]
        | pNreverse [lstIv as I.VCons _] =
            let
              fun collect (I.VNil, acc) = List.rev acc
                | collect (cur as I.VCons _, acc) = collect (bridgeCdrOf cur, cur :: acc)
                | collect (bad, _) = sigType ("NREVERSE: expected proper list", interpToVal bad, "LIST")
              val cells = collect (lstIv, [])
              val memo = newI2VMemo ()
              val revMemo = newV2IMemo ()
              val cLog : cons_i2v list ref = ref []
              val uMap : Sym.sym IntMap.map ref = ref IntMap.empty
              fun setLink (I.VCons {id, cdr, ...}, prevIv) =
                    (cdr := prevIv;
                     case bridgeConsFind id of
                       SOME {vtl, lastVtl, ...} =>
                         let
                           val nv =
                             case prevIv of
                               I.VNil => V.Nil
                             | I.VCons {id = nid, ...} =>
                                 (case bridgeConsFind nid of
                                    SOME {cv, ...} => cv
                                  | NONE => interpToValTracked (memo, revMemo, cLog, uMap, prevIv))
                             | _ => interpToValTracked (memo, revMemo, cLog, uMap, prevIv)
                         in
                           vtl := nv;
                           lastVtl := nv
                         end
                     | NONE => ())
                | setLink _ = ()
              fun walk ([], prevIv) = prevIv
                | walk (c :: rest, prevIv) = (setLink (c, prevIv); walk (rest, c))
            in
              I.PrimMV [walk (cells, I.VNil)]
            end
        | pNreverse [v as I.VVec {elems, ...}] =
            let
              fun swap (i, j) =
                if i >= j then ()
                else
                  let val tmp = Array.sub (elems, i) in
                    Array.update (elems, i, Array.sub (elems, j));
                    Array.update (elems, j, tmp);
                    swap (i + 1, j - 1)
                  end
            in
              swap (0, Array.length elems - 1);
              I.PrimMV [v]
            end
        | pNreverse [v as I.VStr (arr, _)] =
            let
              fun swap (i, j) =
                if i >= j then ()
                else
                  let val tmp = Array.sub (arr, i) in
                    Array.update (arr, i, Array.sub (arr, j));
                    Array.update (arr, j, tmp);
                    swap (i + 1, j - 1)
                  end
            in
              swap (0, Array.length arr - 1);
              I.PrimMV [v]
            end
        | pNreverse [v as I.VBitVec {bits, ...}] =
            let
              fun swap (i, j) =
                if i >= j then ()
                else
                  let val tmp = Array.sub (bits, i) in
                    Array.update (bits, i, Array.sub (bits, j));
                    Array.update (bits, j, tmp);
                    swap (i + 1, j - 1)
                  end
            in
              swap (0, Array.length bits - 1);
              I.PrimMV [v]
            end
        | pNreverse [v as I.VOpaque _] = wrapClPrim "nreverse" [v]
        | pNreverse [bad] = sigType ("NREVERSE: expected sequence", interpToVal bad, "SEQUENCE")
        | pNreverse _ = sigProg "NREVERSE expects 1 argument"

      fun fastConsEq (I.VCons {id = id1, car = c1, ...}, I.VCons {id = id2, car = c2, ...}) =
            c1 = c2 orelse
            (case (bridgeConsFind id1, bridgeConsFind id2) of
               (SOME r1, SOME r2) => #vhd r1 = #vhd r2
             | _ => false)
        | fastConsEq _ = false

      fun fastEqPrim (a : I.value, b : I.value) : bool =
        case (a, b) of
          (I.VCons _, I.VCons _) => fastConsEq (a, b)
        | (I.VCons _, _) => false
        | (_, I.VCons _) => false
        | (I.VVec {id = ia, ...}, I.VVec {id = ib, ...}) => ia = ib
        | (I.VVec _, _) => false
        | (_, I.VVec _) => false
        | (I.VBitVec {id = ia, ...}, I.VBitVec {id = ib, ...}) => ia = ib
        | (I.VBitVec _, _) => false
        | (_, I.VBitVec _) => false
        | (I.VArray {id = ia, ...}, I.VArray {id = ib, ...}) => ia = ib
        | (I.VArray _, _) => false
        | (_, I.VArray _) => false
        | (I.VHashTab {id = ia, ...}, I.VHashTab {id = ib, ...}) => ia = ib
        | (I.VHashTab _, _) => false
        | (_, I.VHashTab _) => false
        | (I.VStr (a1, _), I.VStr (a2, _)) => a1 = a2
        | (I.VOpaque (BridgeOpaqueVal va), I.VOpaque (BridgeOpaqueVal vb)) => E.eq (va, vb)
        | _ => E.eq (interpToVal a, interpToVal b)

      fun pEq [a, b] = I.PrimMV [if fastEqPrim (a, b) then I.VT else I.VNil]
        | pEq _ = sigProg "EQ expects 2 arguments"

      fun fastEqlPrim (a : I.value, b : I.value) : bool =
        case (a, b) of
          (I.VCons _, _) => fastConsEq (a, b)
        | (_, I.VCons _) => false
        | (I.VVec _, _) => fastEqPrim (a, b)
        | (_, I.VVec _) => false
        | (I.VBitVec _, _) => fastEqPrim (a, b)
        | (_, I.VBitVec _) => false
        | (I.VArray _, _) => fastEqPrim (a, b)
        | (_, I.VArray _) => false
        | (I.VHashTab _, _) => fastEqPrim (a, b)
        | (_, I.VHashTab _) => false
        | (I.VStr _, _) => fastEqPrim (a, b)
        | (_, I.VStr _) => false
        | (I.VOpaque (BridgeOpaqueVal va), I.VOpaque (BridgeOpaqueVal vb)) => E.eql (va, vb)
        | _ => E.eql (interpToVal a, interpToVal b)

      fun pEql [a, b] = I.PrimMV [if fastEqlPrim (a, b) then I.VT else I.VNil]
        | pEql _ = sigProg "EQL expects 2 arguments"

      fun fastStrEqArr (c1 : int array, n1 : int, c2 : int array, n2 : int) : bool =
            if n1 <> n2 then false
            else
              let
                fun lp i =
                  if i >= n1 then true
                  else if Array.sub (c1, i) <> Array.sub (c2, i) then false
                  else lp (i + 1)
              in
                lp 0
              end

      fun fastEqualShallow (depth : int, a : I.value, b : I.value) : bool option =
            if depth > 32 then NONE
            else
              case (a, b) of
                (I.VNil, I.VNil) => SOME true
              | (I.VT, I.VT) => SOME true
              | (I.VStr (c1, _), I.VStr (c2, _)) =>
                  SOME (fastStrEqArr (c1, Array.length c1, c2, Array.length c2))
              | (I.VSym s1, I.VSym s2) =>
                  if #id s1 = #id s2 then SOME true
                  else if not (#uninterned s1) andalso not (#uninterned s2) then
                    SOME (#pkg s1 = #pkg s2 andalso #name s1 = #name s2)
                  else NONE
              | (I.VChar c1, I.VChar c2) => SOME (c1 = c2)
              | (I.VFix z1, I.VFix z2) => SOME (z1 = z2)
              | (I.VCons ca, I.VCons cb) =>
                  if #id ca = #id cb then SOME true
                  else
                    (case fastEqualShallow (depth + 1, bridgeCarOf a, bridgeCarOf b) of
                       SOME false => SOME false
                     | SOME true => fastEqualShallow (depth + 1, bridgeCdrOf a, bridgeCdrOf b)
                     | NONE => NONE)
              | (I.VCons _, I.VNil) => SOME false
              | (I.VNil, I.VCons _) => SOME false
              | (I.VStr _, I.VNil) => SOME false
              | (I.VNil, I.VStr _) => SOME false
              | (I.VStr _, I.VCons _) => SOME false
              | (I.VCons _, I.VStr _) => SOME false
              | _ => NONE

      fun pEqual [a, b] =
            (case fastEqualShallow (0, a, b) of
               SOME r => I.PrimMV [if r then I.VT else I.VNil]
             | NONE =>
                 let
                   val memo = newI2VMemo ()
                   val revMemo = newV2IMemo ()
                   val cLog : cons_i2v list ref = ref []
                   val uMap : Sym.sym IntMap.map ref = ref IntMap.empty
                   val va = interpToValTracked (memo, revMemo, cLog, uMap, a)
                   val vb = interpToValTracked (memo, revMemo, cLog, uMap, b)
                 in
                   I.PrimMV [if E.equal (va, vb) then I.VT else I.VNil]
                 end)
        | pEqual _ = sigProg "EQUAL expects 2 arguments"

      fun isStructArr (V.ClArray r : V.cl_array) : bool =
        #elemType r = V.ElemT andalso !(#dims r) = [3]
        andalso not (Option.isSome (!(#fillPtr r)))
        andalso not (Option.isSome (!(#displacedTo r))) andalso
        (case !(#data r) of
           V.DataT arr =>
             Array.length arr = 3 andalso
             (case Array.sub (arr, 0) of
                V.Sym c => Sym.name (Sym.cellSym c) = "%__RLISP-STRUCT-INSTANCE__"
              | _ => false)
         | _ => false)

      fun isStructVVec (elems : I.value array) : bool =
        Array.length elems = 3 andalso
        (case Array.sub (elems, 0) of
           I.VSym {name = "%__RLISP-STRUCT-INSTANCE__", ...} => true
         | _ => false)

      fun mkFastPred (nm : string, test : I.value -> bool) : I.value list -> I.prim_result =
        let val fallback = wrapClPrim nm in
          fn [x] => I.PrimMV [if test x then I.VT else I.VNil]
           | xs => fallback xs
        end

      val pArrayp = mkFastPred ("arrayp", fn x =>
        case x of
          I.VVec {elems, ...} => not (isStructVVec elems)
        | I.VStr _ => true
        | I.VBitVec _ => true
        | I.VArray _ => true
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) => not (isStructArr a)
        | _ => false)

      val pVectorp = mkFastPred ("vectorp", fn x =>
        case x of
          I.VVec {elems, ...} => not (isStructVVec elems)
        | I.VStr _ => true
        | I.VBitVec _ => true
        | I.VArray {dims, ...} => List.length dims = 1
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) => A.rank a = 1 andalso not (isStructArr a)
        | _ => false)

      val pStringp = mkFastPred ("stringp", fn x =>
        case x of
          I.VStr _ => true
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) => A.isString a
        | _ => false)

      val pBitVectorP = mkFastPred ("bit-vector-p", fn x =>
        case x of
          I.VBitVec _ => true
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) => A.isBitVector a
        | _ => false)

      val pSimpleVectorP = mkFastPred ("simple-vector-p", fn x =>
        case x of
          I.VVec {elems, ...} => not (isStructVVec elems)
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) =>
            A.rank a = 1 andalso A.isSimpleArray a andalso A.elemType a = V.ElemT andalso not (isStructArr a)
        | _ => false)

      val pSimpleStringP = mkFastPred ("simple-string-p", fn x =>
        case x of
          I.VStr _ => true
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) => A.isString a andalso A.isSimpleArray a
        | _ => false)

      val pSimpleBitVectorP = mkFastPred ("simple-bit-vector-p", fn x =>
        case x of
          I.VBitVec _ => true
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) => A.isBitVector a andalso A.isSimpleArray a
        | _ => false)

      val pHashTableP = mkFastPred ("hash-table-p", fn x =>
        case x of
          I.VHashTab _ => true
        | I.VOpaque (BridgeOpaqueVal (V.HashTab _)) => true
        | _ => false)

      val pPathnameP = mkFastPred ("pathnamep", fn x =>
        case x of
          I.VPath _ => true
        | I.VOpaque (BridgeOpaqueVal (V.Pathname _)) => true
        | _ => false)

      val pStreamP = mkFastPred ("streamp", fn x =>
        case x of
          I.VOpaque (BridgeOpaqueVal (V.Stream _)) => true
        | _ => false)

      val pPackageP = mkFastPred ("packagep", fn x =>
        case x of
          I.VOpaque (BridgeOpaqueVal (V.Pkg _)) => true
        | _ => false)

      val pRandomStateP = mkFastPred ("random-state-p", fn x =>
        case x of
          I.VOpaque (BridgeOpaqueVal (V.RandomState _)) => true
        | _ => false)

      val pReadtableP = mkFastPred ("readtablep", fn x =>
        case x of
          I.VOpaque (BridgeOpaqueVal (V.Readtable _)) => true
        | _ => false)

      val pRestartP = mkFastPred ("restartp", fn x =>
        case x of
          I.VOpaque (BridgeOpaqueVal (V.Restart _)) => true
        | _ => false)

      val pStructInstanceP = mkFastPred ("$struct-instance-p", fn x =>
        case x of
          I.VVec {elems, ...} => isStructVVec elems
        | I.VOpaque (BridgeOpaqueVal (V.Arr a)) => isStructArr a
        | I.VOpaque (BridgeOpaqueVal (V.Struct _)) => true
        | _ => false)

      val fbLength = wrapClPrim "length"
      fun pLength [I.VNil] = I.PrimMV [I.VFix (IntInf.fromInt 0)]
        | pLength [x as I.VVec {elems, ...}] =
            if isStructVVec elems then fbLength [x]
            else I.PrimMV [I.VFix (IntInf.fromInt (Array.length elems))]
        | pLength [I.VStr (cps, _)] =
            I.PrimMV [I.VFix (IntInf.fromInt (Array.length cps))]
        | pLength [I.VBitVec {bits, ...}] = I.PrimMV [I.VFix (IntInf.fromInt (Array.length bits))]
        | pLength [I.VArray {dims = [d], fillPtr, ...}] =
            I.PrimMV [I.VFix (IntInf.fromInt (case !fillPtr of SOME n => n | NONE => d))]
        | pLength [x as I.VOpaque (BridgeOpaqueVal (V.Arr a))] =
            if A.rank a = 1 andalso not (isStructArr a) then I.PrimMV [I.VFix (IntInf.fromInt (A.length a))]
            else fbLength [x]
        | pLength [x as I.VCons _] =
            let
              fun count (I.VNil, n) = SOME n
                | count (cell as I.VCons _, n) =
                    if n > 100000 then NONE else count (bridgeCdrOf cell, n + 1)
                | count _ = NONE
            in
              case count (x, 0) of
                SOME n => I.PrimMV [I.VFix (IntInf.fromInt n)]
              | NONE => fbLength [x]
            end
        | pLength xs = fbLength xs

      val fbElt = wrapClPrim "elt"
      fun pElt (args as [seq, I.VFix z]) =
            let
              val iOpt = SOME (IntInf.toInt z) handle Overflow => NONE
            in
              case (seq, iOpt) of
                (I.VVec {elems, ...}, SOME i) =>
                  if not (isStructVVec elems) andalso i >= 0 andalso i < Array.length elems then
                    I.PrimMV [Array.sub (elems, i)]
                  else fbElt args
              | (I.VStr (cps, _), SOME i) =>
                  if i >= 0 andalso i < Array.length cps then I.PrimMV [I.VChar (Array.sub (cps, i))]
                  else fbElt args
              | (I.VBitVec {bits, ...}, SOME i) =>
                  if i >= 0 andalso i < Array.length bits then
                    I.PrimMV [I.VFix (IntInf.fromInt (if Array.sub (bits, i) then 1 else 0))]
                  else fbElt args
              | (I.VOpaque (BridgeOpaqueVal (V.Arr a)), SOME i) =>
                  if A.rank a = 1 andalso not (isStructArr a) andalso i >= 0 andalso i < A.length a then
                    I.PrimMV [valToInterp (A.aref (a, [i]))]
                  else fbElt args
              | _ => fbElt args
            end
        | pElt xs = fbElt xs

      val fbSvref = wrapClPrim "svref"
      fun pSvref (args as [seq, I.VFix z]) =
            let
              val iOpt = SOME (IntInf.toInt z) handle Overflow => NONE
            in
              case (seq, iOpt) of
                (I.VVec {elems, ...}, SOME i) =>
                  if not (isStructVVec elems) andalso i >= 0 andalso i < Array.length elems then
                    I.PrimMV [Array.sub (elems, i)]
                  else fbSvref args
              | (I.VOpaque (BridgeOpaqueVal (V.Arr a)), SOME i) =>
                  if A.rank a = 1 andalso A.isSimpleArray a andalso A.elemType a = V.ElemT
                     andalso not (isStructArr a) andalso i >= 0 andalso i < A.totalSize a then
                    I.PrimMV [valToInterp (A.aref (a, [i]))]
                  else fbSvref args
              | _ => fbSvref args
            end
        | pSvref xs = fbSvref xs

      val fbAref = wrapClPrim "aref"
      fun pAref (args as [seq, I.VFix z]) =
            let
              val iOpt = SOME (IntInf.toInt z) handle Overflow => NONE
            in
              case (seq, iOpt) of
                (I.VVec {elems, ...}, SOME i) =>
                  if not (isStructVVec elems) andalso i >= 0 andalso i < Array.length elems then
                    I.PrimMV [Array.sub (elems, i)]
                  else fbAref args
              | (I.VStr (cps, _), SOME i) =>
                  if i >= 0 andalso i < Array.length cps then I.PrimMV [I.VChar (Array.sub (cps, i))]
                  else fbAref args
              | (I.VBitVec {bits, ...}, SOME i) =>
                  if i >= 0 andalso i < Array.length bits then
                    I.PrimMV [I.VFix (IntInf.fromInt (if Array.sub (bits, i) then 1 else 0))]
                  else fbAref args
              | (I.VOpaque (BridgeOpaqueVal (V.Arr a)), SOME i) =>
                  if A.rank a = 1 andalso not (isStructArr a) andalso i >= 0 andalso i < A.totalSize a then
                    I.PrimMV [valToInterp (A.aref (a, [i]))]
                  else fbAref args
              | _ => fbAref args
            end
        | pAref xs = fbAref xs

      val fbChar = wrapClPrim "char"
      fun pChar (args as [seq, I.VFix z]) =
            let
              val iOpt = SOME (IntInf.toInt z) handle Overflow => NONE
            in
              case (seq, iOpt) of
                (I.VStr (cps, _), SOME i) =>
                  if i >= 0 andalso i < Array.length cps then I.PrimMV [I.VChar (Array.sub (cps, i))]
                  else fbChar args
              | (I.VOpaque (BridgeOpaqueVal (V.Arr a)), SOME i) =>
                  if A.isString a andalso i >= 0 andalso i < A.totalSize a then
                    I.PrimMV [valToInterp (A.aref (a, [i]))]
                  else fbChar args
              | _ => fbChar args
            end
        | pChar xs = fbChar xs

      val fbSchar = wrapClPrim "schar"
      fun pSchar (args as [seq, I.VFix z]) =
            let
              val iOpt = SOME (IntInf.toInt z) handle Overflow => NONE
            in
              case (seq, iOpt) of
                (I.VStr (cps, _), SOME i) =>
                  if i >= 0 andalso i < Array.length cps then
                    I.PrimMV [I.VChar (Array.sub (cps, i))]
                  else fbSchar args
              | (I.VOpaque (BridgeOpaqueVal (V.Arr a)), SOME i) =>
                  if A.isString a andalso A.isSimpleArray a andalso i >= 0 andalso i < A.totalSize a then
                    I.PrimMV [valToInterp (A.aref (a, [i]))]
                  else fbSchar args
              | _ => fbSchar args
            end
        | pSchar xs = fbSchar xs

      val fbStringEq = wrapClPrim "string="
      fun pStringEq (args as [I.VStr (c1, _), I.VStr (c2, _)]) =
            I.PrimMV [if fastStrEqArr (c1, Array.length c1, c2, Array.length c2) then I.VT else I.VNil]
        | pStringEq xs = fbStringEq xs

      val fbConcatStrs = wrapClPrim "concatenate-strings"
      fun pConcatStrs (args : I.value list) : I.prim_result =
            let
              fun collect ([], acc, tot) = SOME (List.rev acc, tot)
                | collect (I.VStr (cps, _) :: rest, acc, tot) =
                    let val n = Array.length cps in
                      collect (rest, (cps, n) :: acc, tot + n)
                    end
                | collect _ = NONE
            in
              case collect (args, [], 0) of
                SOME (parts, tot) =>
                  let
                    val out = Array.array (tot, 0)
                    fun copyAll ([], _) = ()
                      | copyAll ((cps, n) :: rest, pos) =
                          let
                            fun lp j =
                              if j >= n then ()
                              else (Array.update (out, pos + j, Array.sub (cps, j)); lp (j + 1))
                          in
                            lp 0;
                            copyAll (rest, pos + n)
                          end
                  in
                    copyAll (parts, 0);
                    I.PrimMV [I.VStr (out, true)]
                  end
              | NONE => fbConcatStrs args
            end

      fun pEqualp [a, b] =
            let
              val memo = newI2VMemo ()
              val revMemo = newV2IMemo ()
              val cLog : cons_i2v list ref = ref []
              val uMap : Sym.sym IntMap.map ref = ref IntMap.empty
              val va = interpToValTracked (memo, revMemo, cLog, uMap, a)
              val vb = interpToValTracked (memo, revMemo, cLog, uMap, b)
            in
              I.PrimMV [if E.equalp (va, vb) then I.VT else I.VNil]
            end
        | pEqualp _ = sigProg "EQUALP expects 2 arguments"

      val clDelegatedNames = [
        "typep", "subtypep", "%prim-subtypep",
        "$raw-svref", "$cl-interp-tagged-array-p",
        "max", "min", "abs", "gcd", "lcm", "ash", "logbitp", "integer-length",
        "char=", "char<", "char>", "char<=", "char>=",
        "make-array", "set-aref", "$set-aref", "set-svref", "$set-svref",
        "set-char", "$set-char", "$set-schar",
        "bit", "set-bit", "$set-bit", "sbit", "$set-sbit",
        "array-dimension", "array-dimensions", "array-rank", "array-total-size",
        "array-element-type", "upgraded-array-element-type", "array-displacement",
        "array-in-bounds-p", "array-row-major-index", "row-major-aref", "set-row-major-aref", "$set-row-major-aref",
        "fill-pointer", "set-fill-pointer", "$set-fill-pointer", "vector-push", "vector-push-extend",
        "vector-pop", "adjust-array", "%adjust-array", "adjustable-array-p", "array-has-fill-pointer-p",
        "%bit-op", "%bit-not",
        "$set-elt", "reverse", "subseq", "copy-seq",
        "concatenate", "fill", "replace", "vector",
        "make-string", "string/=", "string<", "string>", "string<=", "string>=",
        "string-equal", "string-not-equal", "string-lessp", "string-greaterp",
        "string-upcase", "string-downcase", "string-capitalize", "string",
        "make-hash-table", "gethash", "set-gethash", "$set-gethash", "remhash",
        "clrhash", "hash-table-count", "hash-table-size", "hash-table-test",
        "hash-table-rehash-size", "hash-table-rehash-threshold", "%ht-entries", "maphash", "sxhash",
        "asin", "acos", "atan", "sinh", "cosh", "tanh", "asinh", "acosh", "atanh",
        "input-stream-p", "output-stream-p", "open-stream-p",
        "interactive-stream-p", "stream-element-type", "stream-external-format",
        "make-string-output-stream", "get-output-stream-string",
        "make-string-input-stream", "make-broadcast-stream", "broadcast-stream-streams",
        "make-concatenated-stream", "concatenated-stream-streams",
        "make-synonym-stream", "synonym-stream-symbol",
        "make-two-way-stream", "two-way-stream-input-stream", "two-way-stream-output-stream",
        "make-echo-stream", "echo-stream-input-stream", "echo-stream-output-stream",
        "stream-error-stream", "file-length", "file-position", "file-string-length",
        "format", "princ", "prin1", "print", "pprint", "write",
        "prin1-to-string", "princ-to-string", "write-to-string",
        "write-char", "write-string", "write-line", "terpri", "fresh-line",
        "finish-output", "force-output", "clear-output",
        "read-char", "read-char-no-hang", "peek-char", "unread-char",
        "read-byte", "write-byte", "listen", "clear-input", "close", "open",
        "$stream-std-var", "$stream-open", "$stream-close", "$stream-class-tag",
        "$stream-pathname-str",
        "$stream-make-string-output", "$stream-make-broadcast", "$stream-make-concatenated",
        "$stream-read-char", "$stream-read-char-no-hang",
        "$stream-peek-char", "$stream-unread-char", "$stream-read-line-pair",
        "$stream-listen", "$stream-clear-input", "$stream-write-char",
        "$stream-write-string", "$stream-write-line", "$stream-terpri",
        "$stream-fresh-line", "$stream-finish-output", "$stream-force-output",
        "$stream-clear-output", "$stream-read-byte", "$stream-write-byte",
        "$stream-read-sequence", "$stream-write-sequence",
        "$stream-prin1", "$stream-princ", "$stream-print",
        "find-package", "make-package", "delete-package",
        "package-name", "package-nicknames", "package-use-list", "package-used-by-list",
        "package-shadowing-symbols", "rename-package",
        "list-all-packages", "intern", "find-symbol", "find-all-symbols", "unintern",
        "symbol-name", "symbol-package",
        "export", "unexport", "import", "shadow", "shadowing-import", "use-package", "unuse-package",
        "special-operator-p",
        "$defpackage", "$in-package",
        "logical-pathname-p", "pathname", "make-pathname",
        "$make-pathname-spec", "pathname-host", "pathname-device",
        "pathname-directory", "pathname-name", "pathname-type", "pathname-version",
        "parse-namestring", "merge-pathnames", "namestring", "file-namestring",
        "directory-namestring", "host-namestring", "enough-namestring",
        "wild-pathname-p", "pathname-match-p", "translate-pathname",
        "logical-pathname", "logical-pathname-translations",
        "$set-logical-pathname-translations", "translate-logical-pathname",
        "load-logical-pathname-translations",
        "compile-file-pathname", "probe-file", "truename", "directory",
        "ensure-directories-exist", "rename-file", "delete-file",
        "file-author", "file-write-date", "user-homedir-pathname",
        "random", "make-random-state",
        "%random-state-to-string", "%make-random-state-from-string",
        "%float-shortest-digits",
        "funcall", "$funcall", "apply", "$apply",
        "gensym", "gentemp", "make-symbol",
        "eval", "load", "compile", "compile-file", "macroexpand", "macroexpand-1",
        "read", "read-from-string", "read-preserving-whitespace",
        "restart-name",
        "functionp", "boundp", "symbol-value", "constantp", "symbol-plist", "set-symbol-plist",
        "get", "put", "remprop", "get-internal-real-time", "$set-cond-hooks",
        "%clos-make-wrapper", "%clos-wrapper-id", "%clos-wrapper-obsolete-p",
        "%clos-mark-obsolete", "%clos-wrapper-class", "%clos-set-wrapper-class",
        "%clos-wrapper-class-name", "%clos-wrapper-slot-names", "%clos-set-wrapper-update-fn",
        "%clos-make-instance", "%clos-instance-p", "%clos-ensure-current",
        "%clos-instance-wrapper", "%clos-instance-class", "%clos-instance-slot-count",
        "%clos-slot-index", "%clos-slot-ref-or", "%clos-slot-set-at",
        "%clos-slot-boundp-at", "%clos-slot-makunbound-at", "%clos-reset-slots",
        "%clos-set-funcallable-fn", "%clos-funcallable-p",
        "%clos-make-pic4", "%clos-invalidate-pic4", "%clos-pic4-dispatch",
        "%eval-eval", "%eval-load", "%eval-compile", "%eval-compile-file",
        "%env-internal-run-time", "%env-local-tz", "%env-sleep",
        "%env-consing-bytes", "%env-room-stats", "%env-impl-version",
        "%env-machine-type", "%env-machine-version", "%env-machine-instance",
        "%env-software-type", "%env-software-version", "%env-short-site-name",
        "%env-long-site-name", "%env-package-symbols", "%env-disassemble", "%env-ed",
        "alpha-char-p", "upper-case-p", "lower-case-p", "both-case-p",
        "graphic-char-p", "alphanumericp", "standard-char-p", "char-int",
        "char-upcase", "char-downcase",
        "char/=", "char-equal", "char-not-equal", "char-lessp", "char-greaterp",
        "char-not-greaterp", "char-not-lessp",
        "%pln-local-nicknames", "%pln-locally-nicknamed-by-list",
        "%pln-add-local-nickname", "%pln-remove-local-nickname",
        "%os-getenv", "%os-setenv", "%os-unsetenv", "%os-environ",
        "%os-argv", "%os-exit", "%os-getcwd", "%os-chdir",
        "%os-stat", "%os-mkdir", "%os-rmdir", "%os-waitpid",
        "%os-kill", "%os-run-program",
        "$register-macro", "$register-compiler-macro", "$set-doc",
        "$proclaim-inline", "$proclaim-notinline", "$proclaim-constant",
        "float", "rationalize"
      ]

      val delegated =
        List.mapPartial (fn nm =>
          if ClPrims.hasPrim nm then SOME (nm, wrapClPrim nm)
          else NONE) clDelegatedNames
    in
      [
        ("$bridge-opaque-lit", pOpaqueLit),
        ("$bridge-const-lit", pConstLit),
        ("$expand-uninterned-sym", pExpandUninternedSym),
        ("$bridge-nreverse", wrapClPrim "nreverse"),
        ("$bridge-spec-ref", pSpecRef),
        ("$bridge-spec-set", pSpecSet),
        ("$bridge-spec-bind", pSpecBind),
        ("$bridge-progv", pProgv),
        ("$bridge-fun-ref", pFunRef),
        ("$bridge-setf-fun-ref", pSetfFunRef),
        ("$bridge-enter-extent", pEnterExtent),
        ("$bridge-block", pBlock),
        ("$bridge-return-from-mv", pReturnFromMv),
        ("$bridge-bad-return-from", pBadReturnFrom),
        ("$bridge-tagbody", pTagbody),
        ("$bridge-go", pGo),
        ("$bridge-bad-go", pBadGo),
        ("$bridge-catch", pCatch),
        ("$bridge-throw-mv", pThrowMv),
        ("$bridge-unwind-protect", pUnwindProtect),
        ("$defun", pDefun),
        ("$set-fdefinition", pSetFdefinition),
        ("$fdefinition", pFdefinition),
        ("compiled-function-p", pCompiledFunctionP),
        ("$fboundp", pFboundp),
        ("$fmakunbound", pFmakunbound),
        ("$proclaim-special", pProclaimSpecial),
        ("$boundp", pBoundp),
        ("$makunbound", pMakunbound),
        ("$symbol-value", pSpecRef),
        ("$set-symbol-value", pSpecSet),
        ("$handler-bind", pHandlerBind),
        ("$restart-bind", pRestartBind),
        ("$with-condition-restarts", pWithCondRestarts),
        ("$make-condition", pMakeCondition),
        ("$signal", pSignal),
        ("signal", tryCallClSym ("SIGNAL", pSignal)),
        ("$error", pError),
        ("error", tryCallClSym ("ERROR", pError)),
        ("$cerror", pCerror),
        ("cerror", tryCallClSym ("CERROR", pCerror)),
        ("$warn", pWarn),
        ("warn", tryCallClSym ("WARN", pWarn)),
        ("$compute-restarts", pComputeRestarts),
        ("$find-restart", pFindRestart),
        ("$invoke-restart", pInvokeRestart),
        ("eq", pEq),
        ("eql", pEql),
        ("equal", pEqual),
        ("equalp", pEqualp),
        ("rplaca", pRplaca),
        ("rplacd", pRplacd),
        ("car", pCar),
        ("cdr", pCdr),
        ("nth", pNth),
        ("nthcdr", pNthcdr),
        ("last", pLast),
        ("copy-list", pCopyList),
        ("nreverse", pNreverse),
        ("arrayp", pArrayp),
        ("vectorp", pVectorp),
        ("stringp", pStringp),
        ("bit-vector-p", pBitVectorP),
        ("simple-vector-p", pSimpleVectorP),
        ("simple-string-p", pSimpleStringP),
        ("simple-bit-vector-p", pSimpleBitVectorP),
        ("hash-table-p", pHashTableP),
        ("pathnamep", pPathnameP),
        ("streamp", pStreamP),
        ("packagep", pPackageP),
        ("random-state-p", pRandomStateP),
        ("readtablep", pReadtableP),
        ("restartp", pRestartP),
        ("$struct-instance-p", pStructInstanceP),
        ("length", pLength),
        ("elt", pElt),
        ("svref", pSvref),
        ("aref", pAref),
        ("char", pChar),
        ("schar", pSchar),
        ("string=", pStringEq),
        ("concatenate-strings", pConcatStrs)
      ] @ delegated
    end

  fun ensureBridgeVm () : I.vm =
    case !bridgeVmRef of
      SOME vm => vm
    | NONE =>
        let
          val dummyProg : Core.program = {
            package = NONE,
            decls = [],
            init = Core.Lit Core.CNil
          }
          fun applyOpaqueFn (fnIv, args, _) =
            case fnIv of
              I.VOpaque ex =>
                (case ex of
                   BridgeOpaqueVal v =>
                     let
                       val _ = C.mvCount := 1
                       val memo = newI2VMemo ()
                       val revMemo = newV2IMemo ()
                       val consLog : cons_i2v list ref = ref []
                       val uMap : Sym.sym IntMap.map ref = ref IntMap.empty
                       val vArgs = map (fn a => interpToValTracked (memo, revMemo, consLog, uMap, a)) args
                       val v2iLog : cons_v2i list ref = ref []
                       val prevRevCons = !activeRevConsRef
                       val topRevCons =
                         ListPair.foldr (fn (aIv, vArg, acc) =>
                           case (aIv, vArg) of
                             (I.VCons _, V.Cons (vhd, vtl)) => (vhd, vtl, !vhd, !vtl, aIv) :: acc
                           | _ => acc) [] (args, vArgs)
                       val () = activeRevConsRef := topRevCons
                       val res =
                         C.callVal (v, Vector.fromList vArgs)
                         handle exn => (activeRevConsRef := prevRevCons; syncI2VAll (memo, revMemo, consLog, v2iLog); raise exn)
                       val () = activeRevConsRef := prevRevCons
                       val () = syncI2VAll (memo, revMemo, consLog, v2iLog)
                     in
                       SOME (map (fn x => valToInterpTracked (revMemo, memo, v2iLog, x)) (C.getValuesList res))
                     end
                 | _ => NONE)
            | _ => NONE
          val cfg : I.config = {
            steps = NONE,
            debug = I.defaultDebugHooks,
            extraPrims = makeBridgeExtraPrims (),
            applyOpaque = SOME applyOpaqueFn
          }
          val vm = I.createWithHooks (dummyProg, cfg, I.defaultRuntimeHooks ())
        in
          bridgeVmRef := SOME vm;
          vm
        end

  and currentDynamicReadtable () : R.spanned Rt.readtable option =
    let
      val rtSym = internClSym "*READTABLE*"
      val cell = Sym.cellOf (V.symRegistry, rtSym)
    in
      case Sp.getSpecialVal cell of
        SOME (V.Readtable (V.ClReadtable {payload, ...})) =>
          (case !payload of
             SOME (BridgeReadtable rt) => SOME rt
           | _ => NONE)
      | _ => NONE
    end

  and currentFeatures () : Sym.sym list =
    let
      val featSym = internClSym "*FEATURES*"
      val cell = Sym.cellOf (V.symRegistry, featSym)
      fun collect (V.Cons (h, t), acc) =
            (case V.resolveSym (!h) of
               SOME s => collect (!t, s :: acc)
             | NONE => collect (!t, acc))
        | collect (_, acc) = List.rev acc
    in
      case Sp.getSpecialVal cell of
        SOME v => collect (v, [])
      | NONE => []
    end

  and bridgeReaderConfig () : R.config =
    let
      val cfg = R.defaultConfig V.pkgRegistry
      fun onReadEval (sp : R.spanned) : R.spanned =
        if not (currentReadEvalEnabled ()) then
          sigReader "#. read-time evaluation disabled when *READ-EVAL* is NIL"
        else
          let
            val formVal = spannedToVal sp
            val resVal = ClSupport.rt_read_eval formVal
          in
            R.fromPlain (valToDatum resVal)
          end
    in
      (case currentDynamicReadtable () of
         SOME rt => #readtable cfg := rt
       | NONE => ());
      #package cfg := currentDynamicPackage ();
      #readBase cfg := currentReadBase ();
      #readSuppress cfg := currentReadSuppress ();
      #defaultFloatFormat cfg := currentReadDefaultFloatFormat ();
      #readEval cfg := currentReadEvalEnabled ();
      #features cfg := currentFeatures ();
      #evalHook cfg := SOME onReadEval;
      cfg
    end

  and syncReaderCfg (cfg : R.config) : unit =
    (case currentDynamicReadtable () of
       SOME rt => #readtable cfg := rt
     | NONE => ();
     #package cfg := currentDynamicPackage ();
     #readBase cfg := currentReadBase ();
     #readSuppress cfg := currentReadSuppress ();
     #defaultFloatFormat cfg := currentReadDefaultFloatFormat ();
     #readEval cfg := currentReadEvalEnabled ();
     #features cfg := currentFeatures ())

  and withBoundPackageAndReadtable (f : unit -> V.cl_val) : V.cl_val =
    let
      val pkgCell = Sym.cellOf (V.symRegistry, internClSym "*PACKAGE*")
      val rtCell = Sym.cellOf (V.symRegistry, internClSym "*READTABLE*")
      val curPkg = V.Pkg (currentDynamicPackage ())
      val binds =
        case Sp.getSpecialVal rtCell of
          SOME v => [(pkgCell, curPkg), (rtCell, v)]
        | NONE => [(pkgCell, curPkg)]
      val mark = Sp.mark ()
    in
      ignore (Sp.pushBindings binds);
      let
        val res = f ()
          handle exn => (Sp.unwindTo mark; raise exn)
      in
        Sp.unwindTo mark;
        res
      end
    end

  and rawExpandEnv () : Ex.env =
    case !bridgeExpandEnvRef of
      SOME e => e
    | NONE =>
        let
          val e = Ex.initialEnvWithReader (bridgeReaderConfig ())
        in
          bridgeExpandEnvRef := SOME e;
          e
        end

  and ensureExpandEnv () : Ex.env =
    let
      val env = rawExpandEnv ()
    in
      if !inCompileFileDepth = 0 then
        Ex.syncReaderConfig (env, bridgeReaderConfig ())
      else
        ();
      env
    end

  and syncSpecialsInDatum (env0 : Ex.env, d : R.datum) : Ex.env =
    let
      val envRef = ref env0

      fun syncSym (s : Sym.sym) : unit =
        let
          val cell = Sym.cellOf (V.symRegistry, s)
          val sid = Sym.id (Sym.cellSym cell)
        in
          if Sym.isSpecial (Sym.cellSym cell)
             andalso not (Option.isSome (IntMap.find (!bridgeSyncedSpecials, sid)))
          then
            let
              val _ = bridgeSyncedSpecials := IntMap.insert (!bridgeSyncedSpecials, sid, ())
              val proclaimSym = internClSym "PROCLAIM"
              val quoteSym = internClSym "QUOTE"
              val specialSym = internClSym "SPECIAL"
              val form = R.DCons (R.DAtom (R.ASym proclaimSym),
                           R.DCons (R.DCons (R.DAtom (R.ASym quoteSym),
                             R.DCons (R.DCons (R.DAtom (R.ASym specialSym),
                               R.DCons (R.DAtom (R.ASym s), R.DAtom R.ANil)),
                               R.DAtom R.ANil)),
                             R.DAtom R.ANil))
              val (_, env1) = Ex.expandOne (!envRef, R.fromPlain form)
            in
              envRef := env1
            end
          else
            ()
        end

      fun walk (R.DAtom (R.ASym s)) =
            (case Sym.homePkgId s of
               NONE => ()
             | SOME _ => syncSym s)
        | walk (R.DCons (a, b)) = (walk a; walk b)
        | walk (R.DVec vec) = Vector.app walk vec
        | walk (R.DLabelDef (_, inner)) = walk inner
        | walk _ = ()
    in
      walk d;
      bridgeExpandEnvRef := SOME (!envRef);
      !envRef
    end

  and evalDatumWithEnv (d : R.datum) : V.cl_val =
    let
      val vm = ensureBridgeVm ()
      val env0 = ensureExpandEnv ()
      val env1 = syncSpecialsInDatum (env0, d)
      val (coreExp, env2) =
        Ex.expandOne (env1, R.fromPlain d)
        handle Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
             | ClLambdaList.LambdaListError (sp, msg) => sigProg (Ex.formatError (sp, msg))
      val _ = bridgeExpandEnvRef := SOME env2
      val rewritten = rewriteExp (IntMap.empty, IntMap.empty, coreExp)
      val prevMemo = !evalOpaqueMemoRef
      val () = evalOpaqueMemoRef := SOME (newV2IMemo ())
      val outcome =
        I.evalExp (vm, rewritten)
        handle ex => (evalOpaqueMemoRef := prevMemo; raise ex)
      val () = evalOpaqueMemoRef := prevMemo
    in
      case outcome of
        I.Done vs => C.setValuesList (map interpToVal vs)
      | I.Uncaught u => C.error (interpToVal u)
      | I.StepLimit => sigCtrl "interpreter step limit exceeded"
    end

  and bridgeEval (form : V.cl_val) : V.cl_val =
    case form of
      V.Cons _ => evalDatumWithEnv (valToDatum form)
    | V.Sym _ => evalDatumWithEnv (valToDatum form)
    | _ => C.setValues1 form

  and bridgeReadEval (form : V.cl_val) : V.cl_val =
    bridgeEval form

  and evalRewrittenProgram (prog : Core.program) : unit =
    let
      val vm = ensureBridgeVm ()
      val rwProg : Core.program = {
        package = #package prog,
        decls = #decls prog,
        init = rewriteExp (IntMap.empty, IntMap.empty, #init prog)
      }
      val prevMemo = !evalOpaqueMemoRef
      val () = evalOpaqueMemoRef := SOME (newV2IMemo ())
      val res =
        I.loadProgram (vm, rwProg)
        handle ex => (evalOpaqueMemoRef := prevMemo; raise ex)
      val () = evalOpaqueMemoRef := prevMemo
    in
      case res of
        I.Done _ => ()
      | I.Uncaught u => C.error (interpToVal u)
      | I.StepLimit => sigCtrl "interpreter step limit exceeded"
    end

  and readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
        handle IO.Io _ => sigFile ("cannot open file for reading: " ^ path, path)
      val txt = TextIO.inputAll ins
        handle exn => (TextIO.closeIn ins; raise exn)
    in
      TextIO.closeIn ins;
      txt
    end

  and isFaslFile (path : string) : bool =
    let
      val ins = BinIO.openIn path
      val bv = (BinIO.inputN (ins, 4) before BinIO.closeIn ins)
               handle exn => (BinIO.closeIn ins; raise exn)
    in
      Word8Vector.length bv = 4
      andalso Word8.toInt (Word8Vector.sub (bv, 0)) = Char.ord #"R"
      andalso Word8.toInt (Word8Vector.sub (bv, 1)) = Char.ord #"L"
      andalso Word8.toInt (Word8Vector.sub (bv, 2)) = Char.ord #"F"
      andalso Word8.toInt (Word8Vector.sub (bv, 3)) = Char.ord #"1"
    end
    handle _ => String.isSuffix ".rlf" path

  and loadSourceFile (path : string, printForms : bool) : V.cl_val =
    let
      val src = readTextFile path
      val cfg = bridgeReaderConfig ()
      val strm = R.openString (cfg, path, src)
      fun printVal v =
        let
          val stdOut = Strm.currentStandardOutput ()
          val prin1Sym = internClSym "PRIN1"
          val freshSym = internClSym "FRESH-LINE"
          val terpriSym = internClSym "TERPRI"
        in
          if Sym.fboundp (V.symRegistry, freshSym) then
            ignore (C.callVal (Sym.symbolFunction (V.symRegistry, freshSym), Vector.fromList [V.Stream stdOut]))
          else ();
          if Sym.fboundp (V.symRegistry, prin1Sym) then
            ignore (C.callVal (Sym.symbolFunction (V.symRegistry, prin1Sym), Vector.fromList [v, V.Stream stdOut]))
          else ();
          if Sym.fboundp (V.symRegistry, terpriSym) then
            ignore (C.callVal (Sym.symbolFunction (V.symRegistry, terpriSym), Vector.fromList [V.Stream stdOut]))
          else ()
        end
      fun loop () =
        let
          val _ = syncReaderCfg cfg
          val spOpt =
            R.read strm
            handle R.ReadError err => sigReader (R.formatError err)
        in
          case spOpt of
            NONE => ()
          | SOME sp =>
              let val resVal = bridgeEval (spannedToVal sp) in
                if printForms then printVal resVal else ();
                loop ()
              end
        end
    in
      loop ();
      V.tVal
    end

  and loadFaslFile (path : string) : V.cl_val =
    let
      val unit =
        Fasl.readFile path
        handle Fasl.FaslError msg => sigFile ("FASL load error: " ^ msg, path)
    in
      case #payload unit of
        Fasl.CorePayload prog => (evalRewrittenProgram prog; V.tVal)
      | Fasl.CoreTextPayload txt =>
          let
            val prog =
              CoreText.fromString txt
              handle Fail msg => sigFile ("FASL core-text error: " ^ msg, path)
          in
            evalRewrittenProgram prog;
            V.tVal
          end
      | Fasl.RbuPayload _ =>
          sigFile ("cannot dynamically load native RBU FASL payload into interpreter", path)
    end

  and pathArgToString (who : string, v : V.cl_val) : string =
    case v of
      V.Arr a =>
        if A.isString a then A.stringToUtf8 a
        else sigType (who ^ ": expected pathname or string", v, "(OR PATHNAME STRING)")
    | V.Pathname p =>
        let
          val phys = if ClPathname.isLogical p then ClPathname.translateLogicalPathname p else p
        in
          ClPathname.namestring phys
        end
    | _ => sigType (who ^ ": expected pathname or string", v, "(OR PATHNAME STRING)")

  and bridgeLoad (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 then
      sigProg "LOAD expects at least 1 argument"
    else
      withBoundPackageAndReadtable (fn () =>
        let
          val path = pathArgToString ("LOAD", Vector.sub (args, 0))
          val printForms =
            if Vector.length args >= 3 then V.isTruthy (Vector.sub (args, 2))
            else
              let val c = Sym.cellOf (V.symRegistry, internClSym "*LOAD-PRINT*") in
                case Sp.getSpecialVal c of SOME v => V.isTruthy v | NONE => false
              end
        in
          if isFaslFile path then
            loadFaslFile path
          else
            loadSourceFile (path, printForms)
        end)

  and markCompiledVal (v : V.cl_val) : unit =
    case v of
      V.Fun (V.FunNamed (tag, _)) =>
        if String.isPrefix "$BFN:" tag then
          (case Int.fromString (String.extract (tag, 5, NONE)) of
             SOME fid =>
               (case bridgeFunFind fid of
                  SOME (I.VFun (I.FClosure {uid, ...})) =>
                    compiledFunUids := IntSet.add (!compiledFunUids, uid)
                | _ => ())
           | NONE => ())
        else ()
    | _ => ()

  and bridgeCompile (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 orelse Vector.length args > 2 then
      sigProg "COMPILE expects 1 or 2 arguments"
    else
      let
        val nameArg = Vector.sub (args, 0)
        val defOpt = if Vector.length args >= 2 then SOME (Vector.sub (args, 1)) else NONE
        val resultPrimary =
          case (nameArg, defOpt) of
            (V.Nil, NONE) => sigProg "COMPILE: definition required when name is NIL"
          | (V.Nil, SOME V.Nil) => sigProg "COMPILE: definition required when name is NIL"
          | (V.Nil, SOME defVal) =>
              let
                val fnVal =
                  case defVal of
                    V.Fun _ => defVal
                  | _ => bridgeEval defVal
              in
                markCompiledVal fnVal;
                fnVal
              end
          | (_, NONE) =>
              let val fnVal = lookupFunByName nameArg in
                markCompiledVal fnVal;
                nameArg
              end
          | (_, SOME V.Nil) =>
              let val fnVal = lookupFunByName nameArg in
                markCompiledVal fnVal;
                nameArg
              end
          | (_, SOME defVal) =>
              let
                val fnVal =
                  case defVal of
                    V.Fun _ => defVal
                  | _ => bridgeEval defVal
              in
                markCompiledVal fnVal;
                setFunByName (nameArg, fnVal);
                nameArg
              end
      in
        C.setValues3 (resultPrimary, V.Nil, V.Nil)
      end

  and defaultCompileFileOutput (inPath : string) : string =
    if String.isSuffix ".lisp" inPath then
      String.substring (inPath, 0, String.size inPath - 5) ^ ".rlf"
    else if String.isSuffix ".lsp" inPath then
      String.substring (inPath, 0, String.size inPath - 4) ^ ".rlf"
    else
      inPath ^ ".rlf"

  and findOutputFileKeyword (args : V.cl_val vector, startIdx : int) : string option =
    if startIdx + 1 >= Vector.length args then NONE
    else
      let
        val k = Vector.sub (args, startIdx)
        val v = Vector.sub (args, startIdx + 1)
      in
        case V.resolveSym k of
          SOME s =>
            if Sym.isKeyword s andalso Sym.name s = "OUTPUT-FILE" then
              if V.isTruthy v then SOME (pathArgToString ("COMPILE-FILE", v))
              else NONE
            else
              findOutputFileKeyword (args, startIdx + 2)
        | NONE => findOutputFileKeyword (args, startIdx + 2)
      end

  and buildMlfProgram (envInit : Ex.env, st : cf_obj_state, origProg : Core.program) : Core.program * Ex.env =
    if List.null (!(#objs st)) then (origProg, envInit)
    else
      let
        val rootOrder = List.map #1 (List.rev (!(#objs st)))
        val curEnvRef = ref envInit
        val makeDepsTbl : int list IntMap.map ref = ref IntMap.empty
        val initDepsTbl : int list IntMap.map ref = ref IntMap.empty
        val createCoreTbl : Core.cl_exp IntMap.map ref = ref IntMap.empty
        val initCoreTbl : Core.cl_exp option IntMap.map ref = ref IntMap.empty
        val processedSet : IntSet.set ref = ref IntSet.empty

        fun clS nm = R.DAtom (R.ASym (internClSym nm))
        fun kwS nm = R.DAtom (R.ASym (Sym.cellSym (case V.internKw nm of V.Sym c => c | _ => raise Fail "kw")))
        fun dList xs = List.foldr R.DCons (R.DAtom R.ANil) xs
        fun dQuote x = dList [clS "QUOTE", x]

        fun pathnameToCreateDatum (V.ClPathname pr) : R.datum =
          let
            fun optStr NONE = R.DAtom R.ANil
              | optStr (SOME s) = R.DStr s
            fun compD V.PathNil = R.DAtom R.ANil
              | compD V.PathUnspec = kwS "UNSPECIFIC"
              | compD V.PathWild = kwS "WILD"
              | compD (V.PathExact s) = R.DStr s
              | compD (V.PathWildStr {prefix, suffix}) = R.DStr (prefix ^ "*" ^ suffix)
            fun dirItemD (V.DirLit s) = R.DStr s
              | dirItemD V.DirWild = kwS "WILD"
              | dirItemD V.DirWildInferiors = kwS "WILD-INFERIORS"
              | dirItemD V.DirUp = kwS "UP"
              | dirItemD V.DirBack = kwS "BACK"
            fun dirD V.DirUnspec = R.DAtom R.ANil
              | dirD (V.DirAbs items) = dQuote (dList (kwS "ABSOLUTE" :: List.map dirItemD items))
              | dirD (V.DirRel items) = dQuote (dList (kwS "RELATIVE" :: List.map dirItemD items))
            fun verD V.VerNil = R.DAtom R.ANil
              | verD V.VerUnspec = kwS "UNSPECIFIC"
              | verD V.VerNewest = kwS "NEWEST"
              | verD V.VerWild = kwS "WILD"
              | verD (V.VerInt n) = R.DAtom (R.ANum (R.NumInt (IntInf.fromInt n)))
          in
            dList [
              clS "MAKE-PATHNAME",
              kwS "HOST", optStr (#host pr),
              kwS "DEVICE", optStr (#device pr),
              kwS "DIRECTORY", dirD (#directory pr),
              kwS "NAME", compD (#name pr),
              kwS "TYPE", compD (#ptype pr),
              kwS "VERSION", verD (#version pr)
            ]
          end

        fun tryNamedClass (obj : V.cl_val) : Sym.sym option =
          let
            val typepSym = internClSym "TYPEP"
            val classSym = internClSym "CLASS"
            val cnameSym = internClSym "CLASS-NAME"
          in
            if Sym.fboundp (V.symRegistry, typepSym) andalso Sym.fboundp (V.symRegistry, cnameSym) then
              let
                val isCls = C.callVal (Sym.symbolFunction (V.symRegistry, typepSym),
                                       Vector.fromList [obj, V.symToVal classSym])
              in
                if V.isTruthy isCls then
                  let val nmV = C.callVal (Sym.symbolFunction (V.symRegistry, cnameSym), Vector.fromList [obj]) in
                    case V.resolveSym nmV of
                      SOME s => if Sym.isNil s then NONE else SOME s
                    | NONE => NONE
                  end
                else NONE
              end
            else NONE
          end
          handle _ => NONE

        fun collectCfRefs (selfIdx : int, d : R.datum) : int list =
          let
            val seen = ref IntSet.empty
            val revAcc = ref ([] : int list)
            fun walk (R.DAtom (R.ASym s)) =
                  (case parseCfObjName (Sym.name s) of
                     SOME k =>
                       if k <> selfIdx andalso not (IntSet.member (!seen, k)) then
                         (seen := IntSet.add (!seen, k);
                          revAcc := k :: !revAcc)
                       else ()
                   | NONE => ())
              | walk (R.DCons (a, b)) = (walk a; walk b)
              | walk (R.DVec v) = Vector.app walk v
              | walk (R.DArray {elems, ...}) = Vector.app walk elems
              | walk (R.DStruct {slots, ...}) = List.app (fn (_, x) => walk x) slots
              | walk (R.DLabelDef (_, x)) = walk x
              | walk _ = ()
          in
            walk d;
            List.rev (!revAcc)
          end

        fun expandDatum (d : R.datum) : Core.cl_exp =
          let
            val (ce, env') =
              Ex.expandOne (!curEnvRef, R.fromPlain d)
              handle Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
                   | ClLambdaList.LambdaListError (sp, msg) => sigProg (Ex.formatError (sp, msg))
          in
            curEnvRef := env';
            ce
          end

        fun processAllPending () =
          let
            val pending =
              List.filter (fn (idx, _) => not (IntSet.member (!processedSet, idx)))
                (List.rev (!(#objs st)))
          in
            case pending of
              [] => ()
            | _ =>
                (List.app (fn (idx, obj) =>
                  if IntSet.member (!processedSet, idx) then ()
                  else
                    (processedSet := IntSet.add (!processedSet, idx);
                     case obj of
                       V.Pathname p =>
                         let val cExp = expandDatum (pathnameToCreateDatum p) in
                           makeDepsTbl := IntMap.insert (!makeDepsTbl, idx, []);
                           initDepsTbl := IntMap.insert (!initDepsTbl, idx, []);
                           createCoreTbl := IntMap.insert (!createCoreTbl, idx, cExp);
                           initCoreTbl := IntMap.insert (!initCoreTbl, idx, NONE)
                         end
                     | _ =>
                         (case tryNamedClass obj of
                            SOME clsSym =>
                              let
                                val cDat = dList [clS "FIND-CLASS", dQuote (R.DAtom (R.ASym clsSym))]
                                val cExp = expandDatum cDat
                              in
                                makeDepsTbl := IntMap.insert (!makeDepsTbl, idx, []);
                                initDepsTbl := IntMap.insert (!initDepsTbl, idx, []);
                                createCoreTbl := IntMap.insert (!createCoreTbl, idx, cExp);
                                initCoreTbl := IntMap.insert (!initCoreTbl, idx, NONE)
                              end
                          | NONE =>
                              let
                                val mlfSym = internClSym "MAKE-LOAD-FORM"
                                val mlfFn =
                                  if Sym.fboundp (V.symRegistry, mlfSym) then
                                    Sym.symbolFunction (V.symRegistry, mlfSym)
                                  else sigProg "MAKE-LOAD-FORM is not defined"
                                val _ = C.mvCount := 1
                                val resV = C.callVal (mlfFn, Vector.fromList [obj, V.Nil])
                                val mvs = C.getValuesList resV
                                val (cVal, iValOpt) =
                                  case mvs of
                                    [c] => (c, NONE)
                                  | c :: V.Nil :: _ => (c, NONE)
                                  | c :: i :: _ => (c, SOME i)
                                  | [] => (V.Nil, NONE)
                                val cDat = valToDatum cVal
                                val mDeps = collectCfRefs (idx, cDat)
                                val (iDeps, iCoreOpt) =
                                  case iValOpt of
                                    NONE => ([], NONE)
                                  | SOME iv =>
                                      let
                                        val iDat = valToDatum iv
                                        val idp = collectCfRefs (idx, iDat)
                                      in
                                        (idp, SOME (expandDatum iDat))
                                      end
                                val cCore = expandDatum cDat
                              in
                                makeDepsTbl := IntMap.insert (!makeDepsTbl, idx, mDeps);
                                initDepsTbl := IntMap.insert (!initDepsTbl, idx, iDeps);
                                createCoreTbl := IntMap.insert (!createCoreTbl, idx, cCore);
                                initCoreTbl := IntMap.insert (!initCoreTbl, idx, iCoreOpt)
                              end))) pending;
                 processAllPending ())
          end

        val () = processAllPending ()
        val numObjs = !(#nextId st)
        val mlfVar = 99999999

        fun slotRef (i : int) : Core.cl_exp =
          Core.PrimOp ("svref", [Core.LexRef mlfVar, Core.Lit (Core.CFix (IntInf.fromInt i))], Core.noSpan)

        fun slotSet (i : int, rhs : Core.cl_exp) : Core.cl_exp =
          Core.PrimOp ("set-svref", [Core.LexRef mlfVar, Core.Lit (Core.CFix (IntInf.fromInt i)), rhs], Core.noSpan)

        fun getMakeDeps i = Option.getOpt (IntMap.find (!makeDepsTbl, i), [])
        fun getInitDeps i = Option.getOpt (IntMap.find (!initDepsTbl, i), [])
        fun getCreateCore i = Option.getOpt (IntMap.find (!createCoreTbl, i), Core.Lit Core.CNil)
        fun getInitCore i = Option.getOpt (IntMap.find (!initCoreTbl, i), NONE)

        val created = ref IntSet.empty
        val creating = ref IntSet.empty
        val initialized = ref IntSet.empty
        val initializing = ref IntSet.empty
        val deferred : int list ref = ref []
        val emitted : Core.cl_exp list ref = ref []

        fun hasInitCycleTo (start : int, forbidden : IntSet.set) : bool =
          let
            val visited = ref IntSet.empty
            fun dfs i =
              if IntSet.member (forbidden, i) then true
              else if IntSet.member (!visited, i) then false
              else
                (visited := IntSet.add (!visited, i);
                 List.exists (fn d => not (IntSet.member (!created, d)) andalso dfs d) (getMakeDeps i)
                 orelse
                 List.exists (fn d => not (IntSet.member (!initialized, d)) andalso dfs d) (getInitDeps i))
          in
            List.exists dfs (getInitDeps start)
          end

        fun flushDeferred () =
          let
            fun popReady [] = false
              | popReady (j :: rest) =
                  if IntSet.member (!initialized, j) then
                    (deferred := rest; popReady rest)
                  else if not (hasInitCycleTo (j, IntSet.union (!creating, !initializing))) then
                    (deferred := rest;
                     doInit j;
                     true)
                  else false
          in
            if popReady (!deferred) then flushDeferred () else ()
          end

        and doInit (i : int) =
          if IntSet.member (!initialized, i) orelse IntSet.member (!initializing, i) then ()
          else
            let val forbid = IntSet.union (!creating, !initializing) in
              if hasInitCycleTo (i, forbid) then
                (if List.exists (fn x => x = i) (!deferred) then ()
                 else deferred := i :: !deferred)
              else
                (initializing := IntSet.add (!initializing, i);
                 List.app (fn d => ensureCreated d) (getInitDeps i);
                 (case getInitCore i of
                    SOME e => emitted := e :: !emitted
                  | NONE => ());
                 initializing := IntSet.remove (!initializing, i);
                 initialized := IntSet.add (!initialized, i);
                 flushDeferred ())
            end

        and ensureCreated (i : int) =
          if IntSet.member (!created, i) orelse IntSet.member (!creating, i) then ()
          else
            (creating := IntSet.add (!creating, i);
             List.app (fn d => ensureCreated d) (getMakeDeps i);
             emitted := slotSet (i, getCreateCore i) :: !emitted;
             creating := IntSet.remove (!creating, i);
             created := IntSet.add (!created, i);
             doInit i)

        val () = List.app ensureCreated rootOrder
        val () = flushDeferred ()

        fun datumHasCf (d : Core.const_datum) : bool =
          case d of
            Core.CSym {pkg = NONE, name} => Option.isSome (parseCfObjName name)
          | Core.CCons (a, b) => datumHasCf a orelse datumHasCf b
          | Core.CVec v => Vector.exists datumHasCf v
          | _ => false

        fun lowerDatum (d : Core.const_datum) : Core.cl_exp =
          if not (datumHasCf d) then Core.Lit d
          else
            case d of
              Core.CSym {pkg = NONE, name} =>
                (case parseCfObjName name of
                   SOME idx => slotRef idx
                 | NONE => Core.Lit d)
            | Core.CCons (a, b) => Core.PrimOp ("cons", [lowerDatum a, lowerDatum b], Core.noSpan)
            | Core.CVec v => Core.PrimOp ("vector", Vector.foldr (fn (x, acc) => lowerDatum x :: acc) [] v, Core.noSpan)
            | _ => Core.Lit d

        fun rwCfSpec {req, opt, rest, key, allowOtherKeys, aux} = {
          req = req,
          opt = List.map (fn {var, init, suppliedP} => {var = var, init = rwCf init, suppliedP = suppliedP}) opt,
          rest = rest,
          key = List.map (fn {key = k, var, init, suppliedP} => {key = k, var = var, init = rwCf init, suppliedP = suppliedP}) key,
          allowOtherKeys = allowOtherKeys,
          aux = List.map (fn {var, init} => {var = var, init = rwCf init}) aux
        }

        and rwCf (e : Core.cl_exp) : Core.cl_exp =
          case e of
            Core.Lit d => lowerDatum d
          | Core.LexRef _ => e
          | Core.LexSet (v, rhs) => Core.LexSet (v, rwCf rhs)
          | Core.SpecRef _ => e
          | Core.SpecSet (s, rhs) => Core.SpecSet (s, rwCf rhs)
          | Core.SpecBind (bs, b) => Core.SpecBind (List.map (fn (s, r) => (s, rwCf r)) bs, rwCf b)
          | Core.Progv (s, v, b) => Core.Progv (rwCf s, rwCf v, rwCf b)
          | Core.FunRef _ => e
          | Core.Lam {id, name, spec, body, span} =>
              Core.Lam {id = id, name = name, spec = rwCfSpec spec, body = rwCf body, span = span}
          | Core.App (f, xs, sp) => Core.App (rwCf f, List.map rwCf xs, sp)
          | Core.MVCall (f, xs, sp) => Core.MVCall (rwCf f, List.map rwCf xs, sp)
          | Core.MVProg1 (a, bs) => Core.MVProg1 (rwCf a, List.map rwCf bs)
          | Core.Values xs => Core.Values (List.map rwCf xs)
          | Core.If (c, t, f) => Core.If (rwCf c, rwCf t, rwCf f)
          | Core.Progn xs => Core.Progn (List.map rwCf xs)
          | Core.Let (bs, b) => Core.Let (List.map (fn (v, r) => (v, rwCf r)) bs, rwCf b)
          | Core.Labels (fs, b) =>
              Core.Labels (List.map (fn (v, {id, name, spec, body, span}) =>
                (v, {id = id, name = name, spec = rwCfSpec spec, body = rwCf body, span = span})) fs, rwCf b)
          | Core.Block {id, name, escapes, body, span} =>
              Core.Block {id = id, name = name, escapes = escapes, body = rwCf body, span = span}
          | Core.ReturnFrom {id, value, span} =>
              Core.ReturnFrom {id = id, value = rwCf value, span = span}
          | Core.Tagbody {id, escapes, entry, segments, span} =>
              Core.Tagbody {id = id, escapes = escapes, entry = rwCf entry,
                segments = List.map (fn (sid, lbl, sb) => (sid, lbl, rwCf sb)) segments, span = span}
          | Core.Go _ => e
          | Core.Catch (t, b, sp) => Core.Catch (rwCf t, rwCf b, sp)
          | Core.Throw (t, v, sp) => Core.Throw (rwCf t, rwCf v, sp)
          | Core.UnwindProtect (p, c, sp) => Core.UnwindProtect (rwCf p, rwCf c, sp)
          | Core.LoadTimeValue {id, form, readOnly, span} =>
              Core.LoadTimeValue {id = id, form = rwCf form, readOnly = readOnly, span = span}
          | Core.PrimOp (nm, xs, sp) => Core.PrimOp (nm, List.map rwCf xs, sp)

        val initForms = List.map rwCf (List.rev (!emitted))
        val bodyExp = rwCf (#init origProg)
        val mkArrExp = Core.PrimOp ("make-array", [Core.Lit (Core.CFix (IntInf.fromInt numObjs))], Core.noSpan)
        val wrappedForm = Core.Let ([(mlfVar, mkArrExp)], Core.Progn (initForms @ [bodyExp]))
        val newProg : Core.program = {
          package = #package origProg,
          decls = #decls origProg,
          init = wrappedForm
        }
      in
        (newProg, !curEnvRef)
      end

  and bridgeCompileFile (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 then
      sigProg "COMPILE-FILE expects at least 1 argument"
    else
      withBoundPackageAndReadtable (fn () =>
        let
          val inPath = pathArgToString ("COMPILE-FILE", Vector.sub (args, 0))
          val outPath =
            case findOutputFileKeyword (args, 1) of
              SOME p => p
            | NONE => defaultCompileFileOutput inPath
          val src = readTextFile inPath
          val env0 = ensureExpandEnv ()
          val prevCfState = !cfObjStateRef
          val cfState = newCfObjState ()
          val _ = cfObjStateRef := SOME cfState
          val _ = inCompileFileDepth := !inCompileFileDepth + 1
          fun cleanup () =
            (inCompileFileDepth := !inCompileFileDepth - 1;
             cfObjStateRef := prevCfState;
             if !inCompileFileDepth = 0 then Ex.syncReaderConfig (env0, bridgeReaderConfig ()) else ())
          val res =
            Ex.expandCompileFileSource (env0, inPath, src)
            handle ex =>
              (cleanup ();
               case ex of
                 Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
               | ClLambdaList.LambdaListError (sp, msg) => sigProg (Ex.formatError (sp, msg))
               | R.ReadError err => sigReader (R.formatError err)
               | _ => raise ex)
          val (finalProg, finalEnv) =
            buildMlfProgram (#env res, cfState, #program res)
            handle ex => (cleanup (); raise ex)
          val _ = inCompileFileDepth := !inCompileFileDepth - 1
          val _ = cfObjStateRef := prevCfState
          val _ = bridgeExpandEnvRef := SOME finalEnv
          val _ = if !inCompileFileDepth = 0 then Ex.syncReaderConfig (finalEnv, bridgeReaderConfig ()) else ()
          val unit : Fasl.fasl_unit = {
            version = Fasl.formatVersion,
            sourceFile = inPath,
            package = #package finalProg,
            symbols = [],
            literals = [],
            loadTimeValues = [],
            macros = #macros res,
            payload = Fasl.CorePayload finalProg
          }
          val _ =
            Fasl.writeFile (outPath, unit)
            handle Fasl.FaslError msg => sigFile ("FASL write error: " ^ msg, outPath)
          val outPn = V.Pathname (ClPathname.parseNamestring outPath)
        in
          C.setValues3 (outPn, V.Nil, V.Nil)
        end)

  and runMacroexpand (stepOnly : bool, args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 orelse Vector.length args > 2 then
      sigProg ((if stepOnly then "MACROEXPAND-1" else "MACROEXPAND") ^ " expects 1 or 2 arguments")
    else
      let
        val formVal = Vector.sub (args, 0)
        val d = valToDatum formVal
        val env0 =
          if Vector.length args = 2 then
            case extractMacroEnvVal (Vector.sub (args, 1)) of
              SOME lexEnv => lexEnv
            | NONE => ensureExpandEnv ()
          else
            ensureExpandEnv ()
        val env1 = syncSpecialsInDatum (env0, d)
        val (expandedSp, didExpand) =
          if stepOnly then
            Ex.macroexpand1 (env1, R.fromPlain d)
            handle Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
                 | ClLambdaList.LambdaListError (sp, msg) => sigProg (Ex.formatError (sp, msg))
          else
            Ex.macroexpand (env1, R.fromPlain d)
            handle Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
                 | ClLambdaList.LambdaListError (sp, msg) => sigProg (Ex.formatError (sp, msg))
        val outVal =
          if didExpand then spannedToVal expandedSp
          else formVal
      in
        C.setValues2 (outVal, V.boolVal didExpand)
      end

  and bridgeMacroexpand (args : V.cl_val vector) : V.cl_val =
    runMacroexpand (false, args)

  and bridgeMacroexpand1 (args : V.cl_val vector) : V.cl_val =
    runMacroexpand (true, args)

  (* ---- CL:READ / READ-FROM-STRING / READ-PRESERVING-WHITESPACE ---- *)

  fun resolveInputStreamOpt (argOpt : V.cl_val option) : V.cl_stream =
    case argOpt of
      NONE => Strm.currentStandardInput ()
    | SOME V.Nil => Strm.currentStandardInput ()
    | SOME (V.Stream s) => s
    | SOME v =>
        if V.isTruthy v andalso (case V.resolveSym v of SOME s => Sym.isT s | NONE => false) then
          Strm.currentTerminalIo ()
        else
          sigType ("expected input stream", v, "STREAM")

  fun readWithStream (preserving : bool, args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc > 4 then sigProg "READ expects at most 4 arguments" else ()
      val strm = resolveInputStreamOpt (if argc >= 1 then SOME (Vector.sub (args, 0)) else NONE)
      val eofErrorP = if argc >= 2 then V.isTruthy (Vector.sub (args, 1)) else true
      val eofVal = if argc >= 3 then Vector.sub (args, 2) else V.Nil
      val V.ClStream stRec = strm
      fun defaultRead () =
        let
          val cfg = bridgeReaderConfig ()

          fun isDelimOrWs (cp : int) : bool =
            cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 12
            orelse cp = 40 orelse cp = 41 orelse cp = 34 orelse cp = 59
            orelse cp = 39 orelse cp = 96 orelse cp = 44

          fun pushBackBytes (src : string, fromIdx : int) : unit =
            let
              val revCps = Utf8.explode (String.extract (src, fromIdx, NONE))
              fun pushRev [] = ()
                | pushRev (c :: rest) = (pushRev rest; Strm.unreadChar (c, strm))
            in
              pushRev revCps
            end

          fun readLoop (revCps : int list) : V.cl_val =
            case Strm.readChar strm of
              NONE =>
                let
                  val txt = Utf8.implode (List.rev revCps)
                in
                  case R.readFromStringRange (cfg, txt, 0, NONE, preserving) of
                    (SOME sp, nextByte) =>
                      (if nextByte < String.size txt then pushBackBytes (txt, nextByte) else ();
                       spannedToVal sp)
                  | (NONE, _) =>
                      if eofErrorP then
                        C.error (C.makeSimpleCondition ("END-OF-FILE", "end of file during READ", [("STREAM", V.Stream strm)]))
                      else
                        eofVal
                end
            | SOME cp =>
                let
                  val revCps' = cp :: revCps
                in
                  if not (isDelimOrWs cp) then
                    readLoop revCps'
                  else
                    let
                      val txt = Utf8.implode (List.rev revCps')
                    in
                      case R.completeness (cfg, txt) of
                        R.Incomplete => readLoop revCps'
                      | R.Complete =>
                          (case R.readFromStringRange (cfg, txt, 0, NONE, preserving) of
                             (SOME sp, nextByte) =>
                               (if nextByte < String.size txt then pushBackBytes (txt, nextByte) else ();
                                spannedToVal sp)
                           | (NONE, _) => readLoop revCps')
                      | R.Invalid _ =>
                          (case R.readFromStringRange (cfg, txt, 0, NONE, preserving) of
                             (SOME sp, nextByte) =>
                               (if nextByte < String.size txt then pushBackBytes (txt, nextByte) else ();
                                spannedToVal sp)
                           | (NONE, _) => readLoop revCps')
                    end
                end
        in
          readLoop []
          handle R.ReadError (err as {kind = R.ErrEof, ...}) => sigEofStream (R.formatError err, strm)
               | R.ReadError err => sigReaderStream (R.formatError err, strm)
        end
    in
      case #backing stRec of
        V.StreamGray ex =>
          (case ex of
             BridgeStreamOps ops =>
               (let
                  val sp = if preserving then #readPreservingWhitespace ops () else #read ops ()
                in
                  spannedToVal sp
                end
                handle R.ReadError (err as {kind = R.ErrEof, ...}) => sigEofStream (R.formatError err, strm)
                     | R.ReadError err => sigReaderStream (R.formatError err, strm))
           | _ => defaultRead ())
      | _ => defaultRead ()
    end

  fun readDelimitedListFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc < 1 orelse argc > 3 then sigProg "READ-DELIMITED-LIST expects 1 to 3 arguments" else ()
      val delimCp =
        case Vector.sub (args, 0) of
          V.Char cp => cp
        | v => sigType ("READ-DELIMITED-LIST: expected character", v, "CHARACTER")
      val strm = resolveInputStreamOpt (if argc >= 2 then SOME (Vector.sub (args, 1)) else NONE)
      val recP = if argc >= 3 then V.isTruthy (Vector.sub (args, 2)) else false
      val V.ClStream stRec = strm
      fun defaultDelim () =
        let
          val cfg = bridgeReaderConfig ()
          fun readChars acc =
            case Strm.readChar strm of
              NONE => List.rev acc
            | SOME cp => readChars (cp :: acc)
          val txt = Utf8.implode (readChars [])
          val rSt = R.openString (cfg, "<stream>", txt)
          val items = R.readDelimitedList (rSt, delimCp, recP)
            handle R.ReadError (err as {kind = R.ErrEof, ...}) => sigEofStream (R.formatError err, strm)
                 | R.ReadError err => sigReaderStream (R.formatError err, strm)
          val {offset, ...} = R.streamPos rSt
          val rem = if offset < String.size txt then Utf8.explode (String.extract (txt, offset, NONE)) else []
          fun pushRev [] = () | pushRev (c :: rest) = (pushRev rest; Strm.unreadChar (c, strm))
          val () = pushRev rem
        in
          V.smlToList (List.map spannedToVal items)
        end
    in
      case #backing stRec of
        V.StreamGray ex =>
          (case ex of
             BridgeStreamOps ops =>
               (V.smlToList (List.map spannedToVal (#readDelimitedList ops (delimCp, recP)))
                handle R.ReadError (err as {kind = R.ErrEof, ...}) => sigEofStream (R.formatError err, strm)
                     | R.ReadError err => sigReaderStream (R.formatError err, strm))
           | _ => defaultDelim ())
      | _ => defaultDelim ()
    end

  val standardReadtableObj : V.cl_val option ref = ref NONE

  fun rtCaseToInt Rt.Upcase = 0
    | rtCaseToInt Rt.Downcase = 1
    | rtCaseToInt Rt.Preserve = 2
    | rtCaseToInt Rt.Invert = 3

  fun makeRtVal (rt : R.spanned Rt.readtable) : V.cl_val =
    V.Readtable (V.ClReadtable {
      id = V.freshObjId (),
      caseMode = ref (rtCaseToInt (Rt.readtableCase rt)),
      payload = ref (SOME (BridgeReadtable rt))
    })

  fun unwrapRtOpt (v : V.cl_val) : R.spanned Rt.readtable option =
    case v of
      V.Nil => SOME (Rt.standardReadtable ())
    | V.Readtable (V.ClReadtable {payload, ...}) =>
        (case !payload of
           SOME (BridgeReadtable rt) => SOME rt
         | _ => NONE)
    | _ => sigType ("Expected readtable or NIL", v, "(OR READTABLE NULL)")

  fun resolveRt (v : V.cl_val) : R.spanned Rt.readtable =
    case v of
      V.Nil =>
        (case currentDynamicReadtable () of
           SOME rt => rt
         | NONE => Rt.standardReadtable ())
    | V.Readtable (V.ClReadtable {payload, ...}) =>
        (case !payload of
           SOME (BridgeReadtable rt) => rt
         | _ => Rt.standardReadtable ())
    | _ => sigType ("Expected readtable", v, "READTABLE")

  fun wrapStreamOps (ops : R.spanned Rt.stream_ops) : V.cl_val =
    V.Stream (V.ClStream {
      id = V.freshObjId (),
      dir = V.StreamIn,
      elemType = V.StreamChar,
      closed = ref false,
      unreadChars = ref [],
      unreadBytes = ref [],
      column = ref 0,
      backing = V.StreamGray (BridgeStreamOps ops)
    })

  fun wrapUserMacroFn (fnVal : V.cl_val) : R.spanned Rt.macro_handler =
    let
      val f = C.toFun fnVal
    in
      Rt.UserMacro (fn (ops, cp) =>
        let
          val stVal = wrapStreamOps ops
          val chVal = V.Char cp
          val _ = C.mvCount := 1
          val res = C.callFun2 (f, stVal, chVal)
          val mvs = C.getValuesList res
        in
          case mvs of
            [] => Rt.MacroNoValue
          | v :: _ => Rt.MacroValue (R.fromPlain (valToDatum v))
        end)
    end

  fun wrapUserDispatchFn (fnVal : V.cl_val) : R.spanned Rt.dispatch_handler =
    let
      val f = C.toFun fnVal
    in
      Rt.UserDispatch (fn (ops, subCp, argOpt) =>
        let
          val stVal = wrapStreamOps ops
          val chVal = V.Char subCp
          val argVal = case argOpt of SOME n => V.intInfToVal n | NONE => V.Nil
          val _ = C.mvCount := 1
          val res = C.callFun3 (f, stVal, chVal, argVal)
          val mvs = C.getValuesList res
        in
          case mvs of
            [] => Rt.MacroNoValue
          | v :: _ => Rt.MacroValue (R.fromPlain (valToDatum v))
        end)
    end

  fun copyReadtableFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc > 2 then sigProg "COPY-READTABLE expects at most 2 arguments" else ()
      val fromOpt =
        if argc = 0 then
          case currentDynamicReadtable () of SOME rt => SOME rt | NONE => NONE
        else if argc >= 1 then
          case Vector.sub (args, 0) of
            V.Nil => NONE
          | v => unwrapRtOpt v
        else NONE
    in
      if argc >= 2 andalso not (V.isTruthy (Vector.sub (args, 1)) = false) then
        case Vector.sub (args, 1) of
          V.Nil => makeRtVal (Rt.copyReadtable fromOpt)
        | toV as V.Readtable (V.ClReadtable {caseMode, payload, ...}) =>
            let val toRt = resolveRt toV
                val res = Rt.copyReadtableInto (fromOpt, toRt)
            in
              caseMode := rtCaseToInt (Rt.readtableCase res);
              payload := SOME (BridgeReadtable res);
              toV
            end
        | v => sigType ("COPY-READTABLE: expected readtable or NIL", v, "(OR READTABLE NULL)")
      else
        makeRtVal (Rt.copyReadtable fromOpt)
    end

  fun requireRealRt (who : string, v : V.cl_val) : R.spanned Rt.readtable =
    case v of
      V.Readtable (V.ClReadtable {payload, ...}) =>
        (case !payload of
           SOME (BridgeReadtable rt) => rt
         | _ => Rt.standardReadtable ())
    | _ => sigType (who ^ ": expected readtable", v, "READTABLE")

  fun readtableCaseFn [v] : V.cl_val =
        let val rt = requireRealRt ("READTABLE-CASE", v) in
          case Rt.readtableCase rt of
            Rt.Upcase => V.internKw "UPCASE"
          | Rt.Downcase => V.internKw "DOWNCASE"
          | Rt.Preserve => V.internKw "PRESERVE"
          | Rt.Invert => V.internKw "INVERT"
        end
    | readtableCaseFn _ = sigProg "READTABLE-CASE expects 1 argument"

  fun setReadtableCaseFn [newModeV, rtV] : V.cl_val =
        let
          val rt = requireRealRt ("(SETF READTABLE-CASE)", rtV)
          val mode =
            case V.resolveSym newModeV of
              SOME s =>
                if ClSym.name s = "UPCASE" then Rt.Upcase
                else if ClSym.name s = "DOWNCASE" then Rt.Downcase
                else if ClSym.name s = "PRESERVE" then Rt.Preserve
                else if ClSym.name s = "INVERT" then Rt.Invert
                else sigType ("(SETF READTABLE-CASE): invalid mode", newModeV, "KEYWORD")
            | NONE => sigType ("(SETF READTABLE-CASE): expected keyword", newModeV, "KEYWORD")
        in
          Rt.setReadtableCase (rt, mode);
          (case rtV of V.Readtable (V.ClReadtable {caseMode, ...}) => caseMode := rtCaseToInt mode | _ => ());
          newModeV
        end
    | setReadtableCaseFn _ = sigProg "(SETF READTABLE-CASE) expects 2 arguments"

  val bridgeMacroHandlerNext : int ref = ref 1
  val bridgeMacroHandlerTbl : R.spanned Rt.macro_handler IntMap.map ref = ref IntMap.empty

  fun registerMacroHandler (h : R.spanned Rt.macro_handler) : V.cl_val =
    let
      val hid = !bridgeMacroHandlerNext
      val () = bridgeMacroHandlerNext := hid + 1
      val () = bridgeMacroHandlerTbl := IntMap.insert (!bridgeMacroHandlerTbl, hid, h)
    in
      V.Fun (V.FunNamed ("$BMAC:" ^ Int.toString hid, V.FunN (fn _ => sigProg "reader macro handler")))
    end

  fun lookupMacroHandler (v : V.cl_val) : R.spanned Rt.macro_handler option =
    case v of
      V.Fun (V.FunNamed (tag, _)) =>
        if String.isPrefix "$BMAC:" tag then
          (case Int.fromString (String.extract (tag, 6, NONE)) of
             SOME hid => IntMap.find (!bridgeMacroHandlerTbl, hid)
           | NONE => NONE)
        else NONE
    | _ => NONE

  fun getMacroCharFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc < 1 orelse argc > 2 then sigProg "GET-MACRO-CHARACTER expects 1 or 2 arguments" else ()
      val cp = case Vector.sub (args, 0) of V.Char c => c | v => sigType ("GET-MACRO-CHARACTER: expected character", v, "CHARACTER")
      val rt = if argc >= 2 then resolveRt (Vector.sub (args, 1)) else resolveRt V.Nil
      val (fnOpt, nonTerm) = Rt.getMacroCharacter (rt, cp)
      val fnVal =
        case fnOpt of
          NONE => V.Nil
        | SOME h => registerMacroHandler h
    in
      C.setValues2 (fnVal, V.boolVal nonTerm)
    end

  fun setMacroCharFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc < 2 orelse argc > 4 then sigProg "SET-MACRO-CHARACTER expects 2 to 4 arguments" else ()
      val cp = case Vector.sub (args, 0) of V.Char c => c | v => sigType ("SET-MACRO-CHARACTER: expected character", v, "CHARACTER")
      val fnV = Vector.sub (args, 1)
      val nonTerm = if argc >= 3 then V.isTruthy (Vector.sub (args, 2)) else false
      val rt = if argc >= 4 then resolveRt (Vector.sub (args, 3)) else resolveRt V.Nil
      val handler =
        case lookupMacroHandler fnV of
          SOME h => h
        | NONE => wrapUserMacroFn fnV
    in
      Rt.setMacroCharacter (rt, cp, handler, nonTerm);
      V.tVal
    end

  fun makeDispatchMacroCharFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc < 1 orelse argc > 3 then sigProg "MAKE-DISPATCH-MACRO-CHARACTER expects 1 to 3 arguments" else ()
      val cp = case Vector.sub (args, 0) of V.Char c => c | v => sigType ("MAKE-DISPATCH-MACRO-CHARACTER: expected character", v, "CHARACTER")
      val nonTerm = if argc >= 2 then V.isTruthy (Vector.sub (args, 1)) else false
      val rt = if argc >= 3 then resolveRt (Vector.sub (args, 2)) else resolveRt V.Nil
    in
      Rt.makeDispatchMacroCharacter (rt, cp, nonTerm);
      V.tVal
    end

  fun getDispatchMacroCharFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc < 2 orelse argc > 3 then sigProg "GET-DISPATCH-MACRO-CHARACTER expects 2 or 3 arguments" else ()
      val dispCp = case Vector.sub (args, 0) of V.Char c => c | v => sigType ("GET-DISPATCH-MACRO-CHARACTER: expected char", v, "CHARACTER")
      val subCp = case Vector.sub (args, 1) of V.Char c => c | v => sigType ("GET-DISPATCH-MACRO-CHARACTER: expected char", v, "CHARACTER")
      val rt = if argc >= 3 then resolveRt (Vector.sub (args, 2)) else resolveRt V.Nil
    in
      (case Rt.getDispatchMacroCharacter (rt, dispCp, subCp) of
         NONE => V.Nil
       | SOME _ => V.Fun (V.FunN (fn _ => sigProg "dispatch reader macro")))
      handle Rt.ReadtableError msg => C.error (C.makeSimpleCondition ("SIMPLE-ERROR", msg, []))
    end

  fun setDispatchMacroCharFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc < 3 orelse argc > 4 then sigProg "SET-DISPATCH-MACRO-CHARACTER expects 3 or 4 arguments" else ()
      val dispCp = case Vector.sub (args, 0) of V.Char c => c | v => sigType ("SET-DISPATCH-MACRO-CHARACTER: expected char", v, "CHARACTER")
      val subCp = case Vector.sub (args, 1) of V.Char c => c | v => sigType ("SET-DISPATCH-MACRO-CHARACTER: expected char", v, "CHARACTER")
      val fnV = Vector.sub (args, 2)
      val rt = if argc >= 4 then resolveRt (Vector.sub (args, 3)) else resolveRt V.Nil
      val hOpt = case fnV of V.Nil => NONE | _ => SOME (wrapUserDispatchFn fnV)
    in
      (Rt.setDispatchMacroCharacter (rt, dispCp, subCp, hOpt);
       V.tVal)
      handle Rt.ReadtableError msg => C.error (C.makeSimpleCondition ("SIMPLE-ERROR", msg, []))
    end

  fun setSyntaxFromCharFn (args : V.cl_val vector) : V.cl_val =
    let
      val argc = Vector.length args
      val _ = if argc < 2 orelse argc > 4 then sigProg "SET-SYNTAX-FROM-CHAR expects 2 to 4 arguments" else ()
      val toCp = case Vector.sub (args, 0) of V.Char c => c | v => sigType ("SET-SYNTAX-FROM-CHAR: expected char", v, "CHARACTER")
      val fromCp = case Vector.sub (args, 1) of V.Char c => c | v => sigType ("SET-SYNTAX-FROM-CHAR: expected char", v, "CHARACTER")
      val toRt = if argc >= 3 then resolveRt (Vector.sub (args, 2)) else resolveRt V.Nil
      val fromRt = if argc >= 4 andalso not (case Vector.sub (args, 3) of V.Nil => true | _ => false)
                   then resolveRt (Vector.sub (args, 3))
                   else Rt.standardReadtable ()
    in
      Rt.setSyntaxFromChar (toRt, toCp, fromRt, fromCp);
      V.tVal
    end

  fun macroFunctionFn (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 orelse Vector.length args > 2 then
      sigProg "MACRO-FUNCTION expects 1 or 2 arguments"
    else
      let
        val symV = Vector.sub (args, 0)
        val sym = case V.resolveSym symV of SOME s => s | NONE => sigType ("MACRO-FUNCTION: expected symbol", symV, "SYMBOL")
        fun wrapMacroIv iv =
          case iv of
            I.VOpaque (BridgeOpaqueVal fv) => fv
          | _ =>
              V.Fun (V.Fun2 (fn (formV, envArg) =>
                let val vm = ensureBridgeVm () in
                  case I.apply (vm, iv, [valToInterp formV, valToInterp envArg]) of
                    I.Done (v :: _) => interpToVal v
                  | I.Done [] => V.Nil
                  | I.Uncaught cond => C.error (interpToVal cond)
                  | I.StepLimit => sigProg "macro-function exceeded step limit"
                end))
        val lexEnvOpt =
          if Vector.length args = 2 then extractMacroEnvVal (Vector.sub (args, 1))
          else NONE
      in
        case lexEnvOpt of
          SOME lexEnv =>
            (case Ex.macroFunction (lexEnv, sym) of
               SOME iv => wrapMacroIv iv
             | NONE => V.Nil)
        | NONE =>
            (case ClPrims.lookupRuntimeMacro sym of
               SOME fv => fv
             | NONE =>
                 let val env0 = rawExpandEnv () in
                   case Ex.macroFunction (env0, sym) of
                     NONE => V.Nil
                   | SOME iv => wrapMacroIv iv
                 end)
      end

  fun setMacroFunctionFn (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 2 orelse Vector.length args > 3 then
      sigProg "(SETF MACRO-FUNCTION) expects 2 or 3 arguments"
    else
      let
        val newFn = Vector.sub (args, 0)
        val symV = Vector.sub (args, 1)
        val sym = case V.resolveSym symV of SOME s => s | NONE => sigType ("(SETF MACRO-FUNCTION): expected symbol", symV, "SYMBOL")
      in
        Ex.undefGlobalMacro (rawExpandEnv (), sym);
        (case newFn of
           V.Nil =>
             (ClPrims.unregisterRuntimeMacro sym;
              Sym.setMacro (sym, false))
         | _ =>
             (ClPrims.registerRuntimeMacro (sym, newFn);
              Sym.setMacro (sym, true)));
        newFn
      end

  fun readFromStringFn (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 then
      sigProg "READ-FROM-STRING expects at least 1 argument"
    else
      let
        val argc = Vector.length args
        val s =
          case Vector.sub (args, 0) of
            V.Arr a =>
              if A.isString a then A.stringToUtf8 a
              else sigType ("READ-FROM-STRING: expected string", Vector.sub (args, 0), "STRING")
          | v => sigType ("READ-FROM-STRING: expected string", v, "STRING")
        val eofErrorP = if argc >= 2 then V.isTruthy (Vector.sub (args, 1)) else true
        val eofVal = if argc >= 3 then Vector.sub (args, 2) else V.Nil
        val () = if argc > 3 andalso ((argc - 3) mod 2) <> 0 then sigProg "READ-FROM-STRING: odd number of keyword arguments" else ()
        val allowOther =
          let
            fun scan i =
              if i + 1 >= argc then false
              else
                case V.resolveSym (Vector.sub (args, i)) of
                  SOME sym =>
                    if Sym.isKeyword sym andalso Sym.name sym = "ALLOW-OTHER-KEYS" then
                      V.isTruthy (Vector.sub (args, i + 1))
                    else scan (i + 2)
                | NONE => scan (i + 2)
          in
            scan 3
          end
        val isAscii = CharVector.all (fn c => Char.ord c < 128) s
        val cpVecOpt = if isAscii then NONE else SOME (Vector.fromList (Utf8.explode s))
        val cpLen = case cpVecOpt of NONE => String.size s | SOME v => Vector.length v
        fun parseKeys (i : int, startPos : int, startSet : bool, endPos : int option, endSet : bool, preserveWs : bool, pwSet : bool) =
          if i + 1 >= argc then (startPos, endPos, preserveWs)
          else
            let
              val k = Vector.sub (args, i)
              val v = Vector.sub (args, i + 1)
              val kwName =
                case V.resolveSym k of
                  SOME sym => if Sym.isKeyword sym then SOME (Sym.name sym) else NONE
                | NONE => NONE
            in
              case kwName of
                SOME "START" =>
                  if startSet then parseKeys (i + 2, startPos, true, endPos, endSet, preserveWs, pwSet)
                  else
                    let
                      val n =
                        case V.valToIntInf v of
                          SOME z =>
                            let val ni = IntInf.toInt z handle Overflow => ~1 in
                              if ni >= 0 andalso ni <= cpLen then ni
                              else sigType ("READ-FROM-STRING: invalid :START", v, "(INTEGER 0 " ^ Int.toString cpLen ^ ")")
                            end
                        | NONE => sigType ("READ-FROM-STRING: :START must be an integer", v, "INTEGER")
                    in
                      parseKeys (i + 2, n, true, endPos, endSet, preserveWs, pwSet)
                    end
              | SOME "END" =>
                  if endSet then parseKeys (i + 2, startPos, startSet, endPos, true, preserveWs, pwSet)
                  else
                    let
                      val eo =
                        case v of
                          V.Nil => NONE
                        | _ =>
                            (case V.valToIntInf v of
                               SOME z =>
                                 let val ni = IntInf.toInt z handle Overflow => ~1 in
                                   if ni >= 0 andalso ni <= cpLen then SOME ni
                                   else sigType ("READ-FROM-STRING: invalid :END", v, "(OR NULL (INTEGER 0 " ^ Int.toString cpLen ^ "))")
                                 end
                             | NONE => sigType ("READ-FROM-STRING: :END must be an integer or NIL", v, "(OR NULL INTEGER)"))
                    in
                      parseKeys (i + 2, startPos, startSet, eo, true, preserveWs, pwSet)
                    end
              | SOME "PRESERVE-WHITESPACE" =>
                  if pwSet then parseKeys (i + 2, startPos, startSet, endPos, endSet, preserveWs, true)
                  else parseKeys (i + 2, startPos, startSet, endPos, endSet, V.isTruthy v, true)
              | SOME "ALLOW-OTHER-KEYS" =>
                  parseKeys (i + 2, startPos, startSet, endPos, endSet, preserveWs, pwSet)
              | _ =>
                  if allowOther then parseKeys (i + 2, startPos, startSet, endPos, endSet, preserveWs, pwSet)
                  else sigProg "READ-FROM-STRING: unrecognized keyword argument"
            end
        val (startPos, endPos, preserveWs) = parseKeys (3, 0, false, NONE, false, false, false)
        val effEnd = case endPos of SOME e => e | NONE => cpLen
        val () = if startPos > effEnd then sigType ("READ-FROM-STRING: :START exceeds :END", V.Fixnum startPos, "(INTEGER 0 " ^ Int.toString effEnd ^ ")") else ()
        val cfg = bridgeReaderConfig ()
        fun mkErrStrm () = Strm.makeStringInputStream (s, startPos, SOME effEnd)
        val (opt, nextCpPos) =
          case cpVecOpt of
            NONE =>
              (R.readFromStringRange (cfg, s, startPos, SOME effEnd, preserveWs)
               handle R.ReadError (err as {kind = R.ErrEof, ...}) => sigEofStream (R.formatError err, mkErrStrm ())
                    | R.ReadError err => sigReaderStream (R.formatError err, mkErrStrm ()))
          | SOME vec =>
              let
                val sliceStr = Utf8.implode (List.tabulate (effEnd - startPos, fn j => Vector.sub (vec, startPos + j)))
                val (rOpt, nextByte) =
                  R.readFromStringRange (cfg, sliceStr, 0, NONE, preserveWs)
                  handle R.ReadError (err as {kind = R.ErrEof, ...}) => sigEofStream (R.formatError err, mkErrStrm ())
                       | R.ReadError err => sigReaderStream (R.formatError err, mkErrStrm ())
                val consumedCps = List.length (Utf8.explode (String.substring (sliceStr, 0, nextByte)))
              in
                (rOpt, startPos + consumedCps)
              end
      in
        case opt of
          SOME sp => C.setValues2 (spannedToVal sp, V.intInfToVal (IntInf.fromInt nextCpPos))
        | NONE =>
            if eofErrorP then sigEofStream ("READ-FROM-STRING: unexpected end of string", mkErrStrm ())
            else C.setValues2 (eofVal, V.intInfToVal (IntInf.fromInt nextCpPos))
      end

  fun bindFun (name : string, f : V.cl_fun) : unit =
    let
      val sym = internClSym name
    in
      Sym.setSymbolFunction (V.symRegistry, sym, V.Fun f)
    end

  fun bindPrimFuns () : unit =
    List.app (fn nm =>
      if String.isPrefix "$" nm then ()
      else
        let
          val upper = String.map Char.toUpper nm
          val sym = internClSym upper
        in
          if Sym.fboundp (V.symRegistry, sym) then ()
          else
            Sym.setSymbolFunction (V.symRegistry, sym,
              V.Fun (V.FunN (fn args =>
                ClPrims.callPrim (nm, Vector.foldr op:: [] args))))
        end) (ClPrims.primNames ())

  fun install () : unit =
    (ClSupport.evalHook := bridgeEval;
     ClSupport.loadHook := bridgeLoad;
     ClSupport.compileHook := bridgeCompile;
     ClSupport.compileFileHook := bridgeCompileFile;
     ClSupport.macroexpandHook := bridgeMacroexpand;
     ClSupport.readEvalHook := bridgeReadEval;
     Strm.grayReadOpsHook := (fn ex =>
       case ex of
         BridgeStreamOps ops => SOME {readChar = #readChar ops, unreadChar = #unreadChar ops, peekChar = #peekChar ops}
       | _ => NONE);
     Strm.readtableWhitespaceHook := (fn cp =>
       case currentDynamicReadtable () of
         SOME rt => Rt.syntaxTrait (rt, cp) = Rt.Whitespace
       | NONE => cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 12);
     (let val rtSym = internClSym "*READTABLE*"
          val cell = Sym.cellOf (V.symRegistry, rtSym)
          fun initDyn (nm, defVal) =
            let val s = internClSym nm
                val c = Sym.cellOf (V.symRegistry, s)
            in
              Sym.setSpecial (s, true);
              case Sp.getSpecialVal c of
                SOME _ => ()
              | NONE => ignore (Sp.setSpecialVal (c, defVal))
            end
      in
        Sym.setSpecial (rtSym, true);
        case Sp.getSpecialVal cell of
          SOME _ => ()
        | NONE =>
            let val rtv = makeRtVal (Rt.standardReadtable ()) in
              standardReadtableObj := SOME rtv;
              ignore (Sp.setSpecialVal (cell, rtv))
            end;
        initDyn ("*READ-BASE*", V.Fixnum 10);
        initDyn ("*READ-DEFAULT-FLOAT-FORMAT*", V.Sym (Sym.cellOf (V.symRegistry, internClSym "SINGLE-FLOAT")));
        initDyn ("*READ-EVAL*", V.tVal);
        initDyn ("*READ-SUPPRESS*", V.Nil)
      end);
     bindPrimFuns ();
     bindFun ("EVAL", V.Fun1 bridgeEval);
     bindFun ("LOAD", V.FunN bridgeLoad);
     bindFun ("COMPILE", V.FunN bridgeCompile);
     bindFun ("COMPILE-FILE", V.FunN bridgeCompileFile);
     bindFun ("MACROEXPAND", V.FunN bridgeMacroexpand);
     bindFun ("MACROEXPAND-1", V.FunN bridgeMacroexpand1);
     bindFun ("READ", V.FunN (fn args => readWithStream (false, args)));
     bindFun ("READ-PRESERVING-WHITESPACE", V.FunN (fn args => readWithStream (true, args)));
     bindFun ("READ-FROM-STRING", V.FunN readFromStringFn);
     bindFun ("READ-DELIMITED-LIST", V.FunN readDelimitedListFn);
     bindFun ("COPY-READTABLE", V.FunN copyReadtableFn);
     bindFun ("READTABLE-CASE", V.FunN (fn args => readtableCaseFn (Vector.foldr op:: [] args)));
     bindFun ("SET-MACRO-CHARACTER", V.FunN setMacroCharFn);
     bindFun ("GET-MACRO-CHARACTER", V.FunN getMacroCharFn);
     bindFun ("MAKE-DISPATCH-MACRO-CHARACTER", V.FunN makeDispatchMacroCharFn);
     bindFun ("SET-DISPATCH-MACRO-CHARACTER", V.FunN setDispatchMacroCharFn);
     bindFun ("GET-DISPATCH-MACRO-CHARACTER", V.FunN getDispatchMacroCharFn);
     bindFun ("SET-SYNTAX-FROM-CHAR", V.FunN setSyntaxFromCharFn);
     bindFun ("MACRO-FUNCTION", V.FunN macroFunctionFn);
     (let
        fun regBuiltinMacro (nm : string, xf : V.cl_val * V.cl_val -> V.cl_val) =
          let val sym = internClSym nm in
            if Option.isSome (ClPrims.lookupRuntimeMacro sym) then ()
            else (
              Sym.setMacro (sym, true);
              ClPrims.registerRuntimeMacro (sym, V.Fun (V.Fun2 xf))
            )
          end
        fun needMacroList (nm, formV) =
          case V.listToSml formV of
            SOME (_ :: args) => args
          | _ => sigProg (nm ^ ": malformed macro form")
        fun clS nm = V.symToVal (internClSym nm)
        fun qt x = V.smlToList [clS "QUOTE", x]
        fun psetqExpand (formV, _) =
          let
            val args = needMacroList ("PSETQ", formV)
            val _ = if (List.length args) mod 2 <> 0 then sigProg "PSETQ: odd number of arguments" else ()
            fun splitPairs ([], bs, ss) = (List.rev bs, List.rev ss)
              | splitPairs (v :: e :: rest, bs, ss) =
                  let
                    val _ = case V.resolveSym v of SOME _ => () | NONE => sigProg "PSETQ: variable must be a symbol"
                    val g = V.symToVal (Sym.makeSymbol "PSETQ-G")
                  in
                    splitPairs (rest, V.smlToList [g, e] :: bs, g :: v :: ss)
                  end
              | splitPairs _ = sigProg "PSETQ: odd number of arguments"
          in
            case args of
              [] => V.Nil
            | _ =>
                let val (binds, sets) = splitPairs (args, [], []) in
                  V.smlToList [clS "LET", V.smlToList binds, V.smlToList (clS "SETF" :: sets), V.Nil]
                end
          end
      in
        regBuiltinMacro ("LAMBDA", fn (formV, _) =>
          case V.listToSml formV of
            SOME (_ :: _ :: _) => V.smlToList [clS "FUNCTION", formV]
          | _ => sigProg "LAMBDA: malformed form");
        regBuiltinMacro ("PSETQ", psetqExpand);
        regBuiltinMacro ("DEFUN", fn (formV, _) =>
          case needMacroList ("DEFUN", formV) of
            nm :: ll :: body =>
              V.smlToList [clS "PROGN",
                V.smlToList [clS "$DEFUN", qt nm, V.smlToList [clS "FUNCTION", V.smlToList (clS "LAMBDA" :: ll :: body)]],
                qt nm]
          | _ => sigProg "DEFUN: expected name and lambda-list");
        regBuiltinMacro ("DEFMACRO", fn (formV, _) =>
          case needMacroList ("DEFMACRO", formV) of
            nm :: _ :: _ =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "EVAL-WHEN", V.smlToList [V.internKw "COMPILE-TOPLEVEL", V.internKw "LOAD-TOPLEVEL", V.internKw "EXECUTE"], formV]
               | NONE => sigProg "DEFMACRO: name must be a symbol")
          | _ => sigProg "DEFMACRO: expected name and lambda-list");
        regBuiltinMacro ("DEFVAR", fn (formV, _) =>
          case needMacroList ("DEFVAR", formV) of
            [nm] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "PROGN", V.smlToList [clS "PROCLAIM", qt (V.smlToList [clS "SPECIAL", nm])], qt nm]
               | NONE => sigProg "DEFVAR: name must be a symbol")
          | [nm, initV] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "PROGN", V.smlToList [clS "PROCLAIM", qt (V.smlToList [clS "SPECIAL", nm])], V.smlToList [clS "UNLESS", V.smlToList [clS "BOUNDP", qt nm], V.smlToList [clS "SET", qt nm, initV]], qt nm]
               | NONE => sigProg "DEFVAR: name must be a symbol")
          | [nm, initV, _] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "PROGN", V.smlToList [clS "PROCLAIM", qt (V.smlToList [clS "SPECIAL", nm])], V.smlToList [clS "UNLESS", V.smlToList [clS "BOUNDP", qt nm], V.smlToList [clS "SET", qt nm, initV]], qt nm]
               | NONE => sigProg "DEFVAR: name must be a symbol")
          | _ => sigProg "DEFVAR: expected 1 to 3 arguments");
        regBuiltinMacro ("DEFPARAMETER", fn (formV, _) =>
          case needMacroList ("DEFPARAMETER", formV) of
            [nm, initV] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "PROGN", V.smlToList [clS "PROCLAIM", qt (V.smlToList [clS "SPECIAL", nm])], V.smlToList [clS "SET", qt nm, initV], qt nm]
               | NONE => sigProg "DEFPARAMETER: name must be a symbol")
          | [nm, initV, _] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "PROGN", V.smlToList [clS "PROCLAIM", qt (V.smlToList [clS "SPECIAL", nm])], V.smlToList [clS "SET", qt nm, initV], qt nm]
               | NONE => sigProg "DEFPARAMETER: name must be a symbol")
          | _ => sigProg "DEFPARAMETER: expected 2 or 3 arguments");
        regBuiltinMacro ("DEFCONSTANT", fn (formV, _) =>
          case needMacroList ("DEFCONSTANT", formV) of
            [nm, initV] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "PROGN", V.smlToList [clS "$PROCLAIM-CONSTANT", qt nm, initV], qt nm]
               | NONE => sigProg "DEFCONSTANT: name must be a symbol")
          | [nm, initV, _] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "PROGN", V.smlToList [clS "$PROCLAIM-CONSTANT", qt nm, initV], qt nm]
               | NONE => sigProg "DEFCONSTANT: name must be a symbol")
          | _ => sigProg "DEFCONSTANT: expected 2 or 3 arguments");
        regBuiltinMacro ("DEFINE-SYMBOL-MACRO", fn (formV, _) =>
          case needMacroList ("DEFINE-SYMBOL-MACRO", formV) of
            [nm, _] =>
              (case V.resolveSym nm of
                 SOME _ => V.smlToList [clS "EVAL-WHEN", V.smlToList [V.internKw "COMPILE-TOPLEVEL", V.internKw "LOAD-TOPLEVEL", V.internKw "EXECUTE"], formV]
               | NONE => sigProg "DEFINE-SYMBOL-MACRO: name must be a symbol")
          | _ => sigProg "DEFINE-SYMBOL-MACRO: expected 2 arguments");
        regBuiltinMacro ("DEFINE-COMPILER-MACRO", fn (formV, _) =>
          case needMacroList ("DEFINE-COMPILER-MACRO", formV) of
            _ :: _ :: _ => V.smlToList [clS "EVAL-WHEN", V.smlToList [V.internKw "COMPILE-TOPLEVEL", V.internKw "LOAD-TOPLEVEL", V.internKw "EXECUTE"], formV]
          | _ => sigProg "DEFINE-COMPILER-MACRO: expected name and lambda-list");
        regBuiltinMacro ("DECLAIM", fn (formV, _) =>
          let val decls = needMacroList ("DECLAIM", formV) in
            V.smlToList (clS "PROGN" :: List.map (fn d => V.smlToList [clS "PROCLAIM", qt d]) decls)
          end);
        regBuiltinMacro ("IN-PACKAGE", fn (formV, _) =>
          case needMacroList ("IN-PACKAGE", formV) of
            [nm] => V.smlToList [clS "SETQ", clS "*PACKAGE*", V.smlToList [clS "FIND-PACKAGE", qt nm]]
          | _ => sigProg "IN-PACKAGE: expected 1 argument");
        regBuiltinMacro ("DEFPACKAGE", fn (formV, _) =>
          case needMacroList ("DEFPACKAGE", formV) of
            _ :: _ => V.smlToList [clS "EVAL-WHEN", V.smlToList [V.internKw "COMPILE-TOPLEVEL", V.internKw "LOAD-TOPLEVEL", V.internKw "EXECUTE"], formV]
          | _ => sigProg "DEFPACKAGE: expected package name")
      end);
     (let val sym = internClSym "MACRO-FUNCTION" in
        Sym.setSymbolSetfFunction (V.symRegistry, sym, V.Fun (V.FunN setMacroFunctionFn))
      end);
     (let val sym = internClSym "READTABLE-CASE" in
        Sym.setSymbolSetfFunction (V.symRegistry, sym, V.Fun (V.FunN (fn args => setReadtableCaseFn (Vector.foldr op:: [] args))))
      end);
     (let
        val mfHookSym = internClSym "*%EVAL-SET-MACRO-FUNCTION-HOOK*"
        val mfCell = Sym.cellOf (V.symRegistry, mfHookSym)
        val rtHookSym = internClSym "*%EVAL-SET-READTABLE-CASE-HOOK*"
        val rtCell = Sym.cellOf (V.symRegistry, rtHookSym)
      in
        Sym.setSpecial (mfHookSym, true);
        ignore (Sp.setSpecialVal (mfCell, V.Fun (V.FunN setMacroFunctionFn)));
        Sym.setSpecial (rtHookSym, true);
        ignore (Sp.setSpecialVal (rtCell, V.Fun (V.FunN (fn args => setReadtableCaseFn (Vector.foldr op:: [] args)))));
        let
          val smSym = internClSym "*%SETF-MACROEXPAND-1-FN*"
          val smCell = Sym.cellOf (V.symRegistry, smSym)
          val ctSym = internClSym "*%COND-STRUCT-TYPE-HOOK*"
          val ctCell = Sym.cellOf (V.symRegistry, ctSym)
          val csSym = internClSym "*%COND-STRUCT-SLOT-HOOK*"
          val csCell = Sym.cellOf (V.symRegistry, csSym)
          fun condStructTypeFn v =
            case v of
              V.Struct (V.ClStruct s) =>
                if C.isConditionStruct v then
                  let val V.ClStructDesc d = #desc s in V.symToVal (#name d) end
                else V.Nil
            | _ => V.Nil
          fun condStructSlotFn (v, slotV) =
            case (v, V.resolveSym slotV) of
              (V.Struct (V.ClStruct s), SOME slotSym) =>
                let
                  val V.ClStructDesc d = #desc s
                  val target = Sym.name slotSym
                  fun findSlot i =
                    if i >= Vector.length (#slotNames d) then V.Nil
                    else if Sym.name (Vector.sub (#slotNames d, i)) = target then
                      Array.sub (#slots s, i)
                    else findSlot (i + 1)
                in
                  findSlot 0
                end
            | _ => V.Nil
        in
          Sym.setSpecial (smSym, true);
          ignore (Sp.setSpecialVal (smCell, V.Fun (V.FunN bridgeMacroexpand1)));
          Sym.setSpecial (ctSym, true);
          ignore (Sp.setSpecialVal (ctCell, V.Fun (V.Fun1 condStructTypeFn)));
          Sym.setSpecial (csSym, true);
          ignore (Sp.setSpecialVal (csCell, V.Fun (V.Fun2 condStructSlotFn)))
        end
      end);
     Ex.setExternalMacroHook (fn sym =>
       case ClPrims.lookupRuntimeMacro sym of
         SOME fv => SOME (I.VOpaque (BridgeOpaqueVal fv))
       | NONE => NONE);
     Ex.setExternalOpaqueStrHook (fn sym =>
       case parseOpaqueMarkerName (Sym.name sym) of
         SOME id =>
           (case lookupOpaqueMarkerOpt id of
              SOME (V.Arr a) => if A.isString a then SOME (A.stringToUtf8 a) else NONE
            | _ => NONE)
       | NONE => NONE);
     R.setOpaqueStrHook (fn sym =>
       case parseOpaqueMarkerName (Sym.name sym) of
         SOME id =>
           (case lookupOpaqueMarkerOpt id of
              SOME (V.Arr a) => if A.isString a then SOME (A.stringToUtf8 a) else NONE
            | _ => NONE)
       | NONE => NONE);
     R.setOpaqueSeqHook (fn sym =>
       case parseOpaqueMarkerName (Sym.name sym) of
         SOME id =>
           (case lookupOpaqueMarkerOpt id of
              SOME (V.Arr a) =>
                if A.rank a = 1 then
                  SOME (List.tabulate (A.length a, fn i => R.fromPlain (valToDatum (A.rowMajorAref (a, i)))))
                else NONE
            | _ => NONE)
       | NONE => NONE);
     Ex.setExternalOpaqueValHook (fn sym =>
       case parseOpaqueMarkerName (Sym.name sym) of
         SOME id =>
           (case lookupOpaqueMarkerOpt id of
              SOME (v as V.Arr a) =>
                if A.isString a then SOME (valToInterp v)
                else SOME (I.VOpaque (BridgeOpaqueVal v))
            | SOME v => SOME (I.VOpaque (BridgeOpaqueVal v))
            | NONE => NONE)
       | NONE => NONE);
     Ex.setExternalInlineHook (fn fnName =>
       let
         val k =
           case fnName of
             Core.FunSym sr =>
               "F:" ^ (case #pkg sr of NONE => "\001" | SOME p => p ^ "\000") ^ #name sr
           | Core.FunSetf sr =>
               "S:" ^ (case #pkg sr of NONE => "\001" | SOME p => p ^ "\000") ^ #name sr
         val keepBuiltin =
           k = "F:COMMON-LISP\000EQ" orelse
           k = "F:COMMON-LISP\000EQL" orelse
           k = "F:COMMON-LISP\000EQUAL"
       in
         if keepBuiltin then NONE
         else
           case ClPrims.lookupRuntimeInline k of
             SOME true => SOME Ex.InlineYes
           | SOME false => SOME Ex.InlineNo
           | NONE => NONE
       end);
     ClPrims.setRuntimeInlineHook (SOME (fn (k, isInl) =>
       if not isInl andalso
          (k = "F:COMMON-LISP\000EQ" orelse
           k = "F:COMMON-LISP\000EQL" orelse
           k = "F:COMMON-LISP\000EQUAL") then ()
       else
         Ex.setGlobalInlineKey (rawExpandEnv (), k, if isInl then Ex.InlineYes else Ex.InlineNo)));
     ClPrims.setRuntimeMacroHooks (SOME {
       hasMacro = fn sym =>
         Option.isSome (Ex.macroFunction (ensureExpandEnv (), sym)),
       undefMacro = fn sym =>
         (case !bridgeExpandEnvRef of
            SOME env0 => Ex.undefGlobalMacro (env0, sym)
          | NONE => ())
     });
     I.setOpaqueEqHook (SOME (fn (BridgeOpaqueVal v1, BridgeOpaqueVal v2) => E.eq (v1, v2)
                               | _ => false));
     Ex.setExternalEvalHooks (SOME {
       evalExp = fn ce =>
         let
           val prevMemo = !evalOpaqueMemoRef
           val () = evalOpaqueMemoRef := SOME (newV2IMemo ())
           val res =
             I.evalExp (ensureBridgeVm (), rewriteExp (IntMap.empty, IntMap.empty, ce))
             handle ex => (evalOpaqueMemoRef := prevMemo; raise ex)
           val () = evalOpaqueMemoRef := prevMemo
         in
           res
         end,
       apply = fn (f, xs) => I.apply (ensureBridgeVm (), f, xs),
       resolveUninternedSym = bridgeUninternedFindByInterpId,
       getMacroexpandHook = fn () =>
         let
           val c = Sym.cellOf (V.symRegistry, internClSym "*MACROEXPAND-HOOK*")
         in
           case Sp.getSpecialVal c of
             SOME v =>
               if V.isTruthy v then
                 let
                   val fv =
                     case V.resolveSym v of
                       SOME s =>
                         if Sym.fboundp (V.symRegistry, s) then Sym.symbolFunction (V.symRegistry, s)
                         else v
                     | NONE => v
                 in
                   SOME (valToInterp fv)
                 end
               else NONE
           | NONE => NONE
         end,
       getFun = fn fnName =>
         (case fnName of
            Core.FunSym sr =>
              let val s = symRefToClSym sr in
                if Sym.fboundp (V.symRegistry, s) then
                  SOME (valToInterp (Sym.symbolFunction (V.symRegistry, s)))
                else NONE
              end
          | Core.FunSetf sr =>
              let val s = symRefToClSym sr in
                if Sym.setfBoundp (V.symRegistry, s) then
                  SOME (valToInterp (Sym.symbolSetfFunction (V.symRegistry, s)))
                else NONE
              end),
       opaqueToSpanned = fn (ex, sp) =>
         case ex of
           BridgeOpaqueVal v =>
             if !inCompileFileDepth > 0 then
               SOME (R.fromPlain (valToDatum v))
             else
               SOME (R.Spanned (R.SAtom (R.ASym (allocOpaqueMarker v)), sp))
         | _ => NONE
     });
     ignore (ensureBridgeVm ());
     ignore (ensureExpandEnv ()))
end
