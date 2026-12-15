(** Runtime bridge wiring `ClSupport` reverse hooks to `ClReader`, `ClExpand`,
 * `ClCore`, `ClFasl`, and `ClInterp`.
 *
 * Area: runtime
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

  (* ---- Bridge state ---- *)

  val bridgeOpaqueNext : int ref = ref 0
  val bridgeOpaqueTable : V.cl_val IntMap.map ref = ref IntMap.empty

  val bridgeConsNext : int ref = ref ~1000000000
  val bridgeVarNext : int ref = ref 1
  val bridgeLamNext : int ref = ref 1000000
  val bridgeLtvNext : int ref = ref 1000000

  val bridgeExpandEnvRef : Ex.env option ref = ref NONE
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
      bridgeOpaqueTable := IntMap.insert (!bridgeOpaqueTable, id, v);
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

  fun lookupOpaqueMarker (id : int) : V.cl_val =
    case IntMap.find (!bridgeOpaqueTable, id) of
      SOME v => v
    | NONE => C.error (C.makeSimpleCondition ("CONTROL-ERROR", "stale bridge opaque handle", []))

  (* ---- Error helpers ---- *)

  fun sigCtrl (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("CONTROL-ERROR", msg, []))

  fun sigProg (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("PROGRAM-ERROR", msg, []))

  fun sigType (msg : string, datum : V.cl_val, expType : string) : 'a =
    C.error (C.makeSimpleCondition ("TYPE-ERROR", msg, [("DATUM", datum), ("EXPECTED-TYPE", V.internCl expType)]))

  fun sigReader (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("READER-ERROR", msg, []))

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

  fun clSymFromInterpSym (uninternedMap : Sym.sym IntMap.map ref, s : Sym.sym) : Sym.sym =
    if Sym.isNil s then internClSym "NIL"
    else if Sym.isT s then internClSym "T"
    else
      case Sym.homePkgId s of
        NONE =>
          (case IntMap.find (!uninternedMap, Sym.id s) of
             SOME u => u
           | NONE =>
               let
                 val u = Sym.makeSymbol (Sym.name s)
               in
                 uninternedMap := IntMap.insert (!uninternedMap, Sym.id s, u);
                 u
               end)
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

  (* ---- ClVal <-> ClInterp.value conversions ---- *)

  fun valToInterpWith (memo : (V.cl_val ref * I.value) list ref, v : V.cl_val) : I.value =
    case v of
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
          else
            I.VSym {
              id = Sym.id s,
              pkg = interpSymPkgName s,
              name = Sym.name s,
              uninterned = not (Option.isSome (Sym.homePkgId s))
            }
        end
    | V.Cons (hdRef, tlRef) =>
        let
          fun findMemo [] = NONE
            | findMemo ((r, iv) :: rest) =
                if r = hdRef then SOME iv else findMemo rest
        in
          case findMemo (!memo) of
            SOME iv => iv
          | NONE =>
              let
                val outHd = ref I.VNil
                val outTl = ref I.VNil
                val iv = I.VCons {id = freshBridgeConsId (), car = outHd, cdr = outTl}
              in
                memo := (hdRef, iv) :: !memo;
                outHd := valToInterpWith (memo, !hdRef);
                outTl := valToInterpWith (memo, !tlRef);
                iv
              end
        end
    | V.Pathname p => I.VPath (ClPathname.namestring p)
    | _ => I.VOpaque (BridgeOpaqueVal v)

  fun valToInterp (v : V.cl_val) : I.value =
    valToInterpWith (ref [], v)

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
    V.Fun (V.FunN (fn args =>
      let
        val vm =
          case !bridgeVmRef of
            SOME vm => vm
          | NONE => sigCtrl "bridge VM not initialized"
        val iArgs = Vector.foldr (fn (a, acc) => valToInterp a :: acc) [] args
        val outcome = I.apply (vm, fnVal, iArgs)
      in
        case outcome of
          I.Done vs => C.setValuesList (map interpToVal vs)
        | I.Uncaught u => C.error (interpToVal u)
        | I.StepLimit => sigCtrl "interpreter step limit exceeded"
      end))

  and interpToValWith
      (memo : (I.value ref * V.cl_val) list ref,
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
          (case IntMap.find (!uninternedMap, id) of
             SOME u => V.symToVal u
           | NONE =>
               let
                 val u = Sym.makeSymbol name
               in
                 uninternedMap := IntMap.insert (!uninternedMap, id, u);
                 V.symToVal u
               end)
        else
          V.symToVal (internInPkgName (pkg, name))
    | I.VStr (cps, _) =>
        V.makeString (Utf8.implode (Array.foldr op:: [] cps))
    | I.VCons {car, cdr, ...} =>
        let
          fun findMemo [] = NONE
            | findMemo ((r, cv) :: rest) =
                if r = car then SOME cv else findMemo rest
        in
          case findMemo (!memo) of
            SOME cv => cv
          | NONE =>
              let
                val outHd = ref V.Nil
                val outTl = ref V.Nil
                val cv = V.Cons (outHd, outTl)
              in
                memo := (car, cv) :: !memo;
                outHd := interpToValWith (memo, uninternedMap, !car);
                outTl := interpToValWith (memo, uninternedMap, !cdr);
                cv
              end
        end
    | I.VVec {elems, ...} =>
        makeSimpleVecArr (Vector.tabulate (Array.length elems, fn i =>
          interpToValWith (memo, uninternedMap, Array.sub (elems, i))))
    | I.VBitVec {bits, ...} =>
        makeBitVecArr (Vector.tabulate (Array.length bits, fn i => Array.sub (bits, i)))
    | I.VArray {dims, data, ...} =>
        makeMultiDimArr (dims, Vector.tabulate (Array.length data, fn i =>
          interpToValWith (memo, uninternedMap, Array.sub (data, i))))
    | I.VHashTab {test, entries, ...} =>
        let
          val t =
            if test = "EQ" then V.HtEq
            else if test = "EQUAL" then V.HtEqual
            else if test = "EQUALP" then V.HtEqualp
            else V.HtEql
          val ht = H.makeHashTable {test = t, size = 16, rehashSize = 1.5, rehashThreshold = 0.8}
          val _ = List.app (fn (k, v) =>
            ignore (H.puthash (ht, interpToValWith (memo, uninternedMap, k), interpToValWith (memo, uninternedMap, v)))) (!entries)
        in
          V.HashTab ht
        end
    | I.VFun _ => wrapInterpFun iv
    | I.VCondition {condType, message, slots} =>
        C.makeSimpleCondition (#name condType, message,
          map (fn (k, v) => (k, interpToValWith (memo, uninternedMap, v))) slots)
    | I.VPath s => V.Pathname (ClPathname.parseNamestring s)
    | I.VOpaque (BridgeOpaqueVal v) => v
    | I.VOpaque _ => V.Nil

  and interpToVal (iv : I.value) : V.cl_val =
    interpToValWith (ref [], ref IntMap.empty, iv)

  (* ---- ClVal <-> ClReader.datum conversions ---- *)

  fun valToDatum (v : V.cl_val) : R.datum =
    let
      val visited : (V.cl_val ref * int) list ref = ref []
      val labelDefd : int list ref = ref []
      val nextLabel : int ref = ref 1

      fun findCons r [] = NONE
        | findCons r ((r', lbl) :: rest) =
            if r = r' then SOME lbl else findCons r rest

      fun markConsCounts (V.Cons (hdRef, tlRef)) =
            (case findCons hdRef (!visited) of
               SOME lbl =>
                 if List.exists (fn l => l = lbl) (!labelDefd) then ()
                 else labelDefd := lbl :: !labelDefd
             | NONE =>
                 let
                   val lbl = !nextLabel
                 in
                   nextLabel := lbl + 1;
                   visited := (hdRef, lbl) :: !visited;
                   markConsCounts (!hdRef);
                   markConsCounts (!tlRef)
                 end)
        | markConsCounts _ = ()

      val _ = markConsCounts v
      val emittedDefs : int list ref = ref []

      fun realToNumLit (V.Fix z) = R.NumInt (IntInf.fromInt z)
        | realToNumLit (V.Big z) = R.NumInt z
        | realToNumLit (V.Ratio r) = R.NumRat (Rational.num r, Rational.den r)
        | realToNumLit (V.SingleFloat x) = R.NumSFloat x
        | realToNumLit (V.DoubleFloat x) = R.NumDFloat x

      fun conv (cur : V.cl_val) : R.datum =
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
            (case findCons hdRef (!visited) of
               SOME lbl =>
                 if List.exists (fn l => l = lbl) (!labelDefd) then
                   if List.exists (fn l => l = lbl) (!emittedDefs) then
                     R.DLabelRef lbl
                   else
                     let
                       val _ = emittedDefs := lbl :: !emittedDefs
                       val d = R.DCons (conv (!hdRef), conv (!tlRef))
                     in
                       R.DLabelDef (lbl, d)
                     end
                 else
                   R.DCons (conv (!hdRef), conv (!tlRef))
             | NONE => R.DCons (conv (!hdRef), conv (!tlRef)))
        | V.Arr a =>
            if A.isString a then
              R.DStr (A.stringToUtf8 a)
            else
              R.DAtom (R.ASym (allocOpaqueMarker cur))
        | V.Pathname p => R.DPath (ClPathname.namestring p)
        | _ => R.DAtom (R.ASym (allocOpaqueMarker cur))
    in
      conv v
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
            (case inner of
               R.Spanned (R.SCons (a, d), _) =>
                 let
                   val hdRef = ref V.Nil
                   val tlRef = ref V.Nil
                   val cell = V.Cons (hdRef, tlRef)
                 in
                   labels := IntMap.insert (!labels, lbl, cell);
                   hdRef := conv a;
                   tlRef := conv d;
                   cell
                 end
             | _ =>
                 let
                   val v = conv inner
                 in
                   labels := IntMap.insert (!labels, lbl, v);
                   v
                 end)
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
           SOME id => Core.PrimOp ("$bridge-opaque-lit", [Core.Lit (Core.CFix (IntInf.fromInt id))], Core.noSpan)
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
          else exp
      | Core.LexRef _ => exp
      | Core.LexSet (v, rhs) => Core.LexSet (v, rw rhs)
      | Core.SpecRef {pkg = NONE, name} =>
          (case parseOpaqueMarkerName name of
             SOME id => Core.PrimOp ("$bridge-opaque-lit", [Core.Lit (Core.CFix (IntInf.fromInt id))], Core.noSpan)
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
          Core.Lam {id = id, name = name, spec = rwSpec spec, body = rw body, span = span}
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
          Core.Labels (
            map (fn (v, {id, name, spec, body = fbody, span}) =>
              (v, {id = id, name = name, spec = rwSpec spec, body = rw fbody, span = span})) funs,
            rw body)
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
      SOME s => Sym.setSymbolFunction (V.symRegistry, s, fnVal)
    | NONE =>
        (case V.listToSml nameVal of
           SOME [hdV, symV] =>
             (case (V.resolveSym hdV, V.resolveSym symV) of
                (SOME h, SOME s) =>
                  if Sym.name h = "SETF" then
                    Sym.setSymbolSetfFunction (V.symRegistry, s, fnVal)
                  else
                    sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))")
              | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))"))
         | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))"))

  fun lookupFunByName (nameVal : V.cl_val) : V.cl_val =
    case V.resolveSym nameVal of
      SOME _ => ClSupport.rt_sym_fun nameVal
    | NONE =>
        (case V.listToSml nameVal of
           SOME [hdV, symV] =>
             (case (V.resolveSym hdV, V.resolveSym symV) of
                (SOME h, SOME _) =>
                  if Sym.name h = "SETF" then
                    ClSupport.rt_sym_setf_fun symV
                  else
                    sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))")
              | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))"))
         | _ => sigType ("invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))"))

  fun makeBridgeExtraPrims () : (string * (I.value list -> I.prim_result)) list =
    let
      fun vm () =
        case !bridgeVmRef of
          SOME v => v
        | NONE => sigCtrl "bridge VM not initialized"

      fun wrapClPrim (name : string) (args : I.value list) : I.prim_result =
        let
          val argVals = map interpToVal args
          val _ = C.mvCount := 1
          val res = ClPrims.callPrim (name, argVals)
        in
          I.PrimMV (map valToInterp (C.getValuesList res))
        end

      fun pOpaqueLit [I.VFix z] =
            I.PrimMV [valToInterp (lookupOpaqueMarker (IntInf.toInt z))]
        | pOpaqueLit _ = sigCtrl "malformed opaque literal"

      fun pSpecRef [symIv] =
            let
              val cell = primSymCell symIv
            in
              case Sp.getSpecialVal cell of
                SOME v => I.PrimMV [valToInterp v]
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
              fun bind ([], []) = ()
                | bind (sIv :: sr, vIv :: vr) =
                    let
                      val cell = primSymCell sIv
                      val cv = interpToVal vIv
                    in
                      ignore (Sp.pushBinding (cell, cv));
                      bind (sr, vr)
                    end
                | bind _ = sigProg "$bridge-spec-bind: mismatched symbol/value lengths"
              val _ = bind (symList, valList)
              val vs =
                callInterpThunk (vm (), thunk, [])
                handle exn => (Sp.unwindTo mark; raise exn)
            in
              Sp.unwindTo mark;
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

      fun pDefun [symIv, fnIv] =
            let
              val s = primSym symIv
              val fnVal = interpToVal fnIv
            in
              Sym.setSymbolFunction (V.symRegistry, s, fnVal);
              I.PrimMV [valToInterp (V.symToVal s)]
            end
        | pDefun _ = sigProg "$defun expects 2 arguments"

      fun pSetFdefinition [nameIv, fnIv] =
            let
              val nameVal = interpToVal nameIv
              val fnVal = interpToVal fnIv
            in
              setFunByName (nameVal, fnVal);
              I.PrimMV [fnIv]
            end
        | pSetFdefinition _ = sigProg "$set-fdefinition expects 2 arguments"

      fun pFdefinition [nameIv] =
            let
              val nameVal = interpToVal nameIv
            in
              I.PrimMV [valToInterp (lookupFunByName nameVal)]
            end
        | pFdefinition _ = sigProg "$fdefinition expects 1 argument"

      fun pFboundp [nameIv] =
            let
              val nameVal = interpToVal nameIv
            in
              case V.resolveSym nameVal of
                SOME s =>
                  I.PrimMV [if Sym.fboundp (V.symRegistry, s) then I.VT else I.VNil]
              | NONE =>
                  (case V.listToSml nameVal of
                     SOME [hdV, symV] =>
                       (case (V.resolveSym hdV, V.resolveSym symV) of
                          (SOME h, SOME s) =>
                            if Sym.name h = "SETF" then
                              I.PrimMV [if Sym.setfBoundp (V.symRegistry, s) then I.VT else I.VNil]
                            else
                              sigType ("FBOUNDP: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))")
                        | _ => sigType ("FBOUNDP: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))"))
                   | _ => sigType ("FBOUNDP: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF)))"))
            end
        | pFboundp _ = sigProg "$fboundp expects 1 argument"

      fun pFmakunbound [nameIv] =
            let
              val nameVal = interpToVal nameIv
              val s =
                case V.resolveSym nameVal of
                  SOME sym => sym
                | NONE => sigType ("FMAKUNBOUND: expected symbol", nameVal, "SYMBOL")
            in
              ignore (Sym.fmakunbound (V.symRegistry, s));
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

      fun pSignal (args : I.value list) : I.prim_result =
        let
          val cond =
            case args of
              [] => sigProg "SIGNAL expects at least 1 argument"
            | [x] =>
                let
                  val vx = interpToVal x
                in
                  case vx of
                    V.Struct _ => vx
                  | V.Sym _ => C.makeSimpleCondition (Sym.name (primSym x), "", [])
                  | _ => C.makeSimpleCondition ("SIMPLE-CONDITION", Strm.formatSimple vx, [])
                end
            | (datum :: rest) =>
                let
                  val vd = interpToVal datum
                in
                  case vd of
                    V.Struct _ => vd
                  | V.Sym _ =>
                      C.makeSimpleCondition (Sym.name (primSym datum),
                        String.concatWith " " (map (fn a => Strm.formatSimple (interpToVal a)) rest), [])
                  | _ =>
                      let
                        val fmt = ClPrims.callPrim ("format", V.Nil :: vd :: map interpToVal rest)
                      in
                        C.makeSimpleCondition ("SIMPLE-CONDITION",
                          case fmt of V.Arr a => if A.isString a then A.stringToUtf8 a else "" | _ => "",
                          [])
                      end
                end
        in
          C.signal cond;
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
                  case vx of
                    V.Struct _ => vx
                  | V.Sym _ => C.makeSimpleCondition (Sym.name (primSym x), Sym.name (primSym x), [])
                  | _ => C.makeSimpleCondition ("SIMPLE-ERROR",
                           case vx of V.Arr a => if A.isString a then A.stringToUtf8 a else Strm.formatSimple vx
                           | _ => Strm.formatSimple vx,
                           [])
                end
            | (datum :: rest) =>
                let
                  val vd = interpToVal datum
                in
                  case vd of
                    V.Struct _ => vd
                  | V.Sym _ =>
                      C.makeSimpleCondition (Sym.name (primSym datum),
                        String.concatWith " " (map (fn a => Strm.formatSimple (interpToVal a)) rest), [])
                  | _ =>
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

      fun pEq [a, b] =
            I.PrimMV [if E.eq (interpToVal a, interpToVal b) then I.VT else I.VNil]
        | pEq _ = sigProg "EQ expects 2 arguments"

      fun pEql [a, b] =
            I.PrimMV [if E.eql (interpToVal a, interpToVal b) then I.VT else I.VNil]
        | pEql _ = sigProg "EQL expects 2 arguments"

      fun pEqual [a, b] =
            I.PrimMV [if E.equal (interpToVal a, interpToVal b) then I.VT else I.VNil]
        | pEqual _ = sigProg "EQUAL expects 2 arguments"

      fun pEqualp [a, b] =
            I.PrimMV [if E.equalp (interpToVal a, interpToVal b) then I.VT else I.VNil]
        | pEqualp _ = sigProg "EQUALP expects 2 arguments"

      val clDelegatedNames = [
        "typep", "subtypep",
        "arrayp", "vectorp", "stringp", "bit-vector-p", "simple-vector-p",
        "simple-string-p", "simple-bit-vector-p",
        "make-array", "aref", "$set-aref", "svref", "$set-svref",
        "char", "$set-char", "schar", "$set-schar",
        "bit", "$set-bit", "sbit", "$set-sbit",
        "array-dimension", "array-dimensions", "array-rank", "array-total-size",
        "array-row-major-index", "row-major-aref", "$set-row-major-aref",
        "fill-pointer", "$set-fill-pointer", "vector-push", "vector-push-extend",
        "vector-pop", "adjust-array", "adjustable-array-p", "array-has-fill-pointer-p",
        "length", "elt", "$set-elt", "reverse", "nreverse", "subseq", "copy-seq",
        "concatenate", "fill", "replace", "vector",
        "string=", "string/=", "string<", "string>", "string<=", "string>=",
        "string-equal", "string-not-equal", "string-lessp", "string-greaterp",
        "string-upcase", "string-downcase", "string-capitalize", "string",
        "hash-table-p", "make-hash-table", "gethash", "$set-gethash", "remhash",
        "clrhash", "hash-table-count", "hash-table-size", "hash-table-test", "maphash",
        "streamp", "input-stream-p", "output-stream-p", "open-stream-p",
        "interactive-stream-p", "stream-element-type", "stream-external-format",
        "make-string-output-stream", "get-output-stream-string",
        "make-string-input-stream", "make-broadcast-stream", "broadcast-stream-streams",
        "make-concatenated-stream", "concatenated-stream-streams",
        "make-synonym-stream", "synonym-stream-symbol",
        "make-two-way-stream", "two-way-stream-input-stream", "two-way-stream-output-stream",
        "make-echo-stream", "echo-stream-input-stream", "echo-stream-output-stream",
        "stream-error-stream", "file-length", "file-position", "file-string-length",
        "format", "princ", "prin1", "print", "pprint", "write",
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
        "packagep", "find-package", "make-package", "delete-package",
        "package-name", "package-nicknames", "package-use-list", "package-used-by-list",
        "list-all-packages", "intern", "find-symbol", "unintern",
        "export", "unexport", "import", "shadow", "shadowing-import", "use-package", "unuse-package",
        "$defpackage", "$in-package",
        "pathnamep", "logical-pathname-p", "pathname", "make-pathname",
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
        "random", "make-random-state", "random-state-p",
        "gensym", "gentemp",
        "eval", "load", "compile", "compile-file", "macroexpand", "macroexpand-1",
        "read", "read-from-string", "read-preserving-whitespace",
        "restart-name", "restartp",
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
        "char/=", "char-equal", "char-not-equal", "char-lessp", "char-greaterp",
        "char-not-greaterp", "char-not-lessp",
        "%pln-local-nicknames", "%pln-locally-nicknamed-by-list",
        "%pln-add-local-nickname", "%pln-remove-local-nickname",
        "%os-getenv", "%os-setenv", "%os-unsetenv", "%os-environ",
        "%os-argv", "%os-exit", "%os-getcwd", "%os-chdir",
        "%os-stat", "%os-mkdir", "%os-rmdir", "%os-waitpid",
        "%os-kill", "%os-run-program"
      ]

      val delegated =
        List.mapPartial (fn nm =>
          if ClPrims.hasPrim nm then SOME (nm, wrapClPrim nm)
          else NONE) clDelegatedNames
    in
      [
        ("$bridge-opaque-lit", pOpaqueLit),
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
        ("$error", pError),
        ("error", pError),
        ("$compute-restarts", pComputeRestarts),
        ("$find-restart", pFindRestart),
        ("$invoke-restart", pInvokeRestart),
        ("eq", pEq),
        ("eql", pEql),
        ("equal", pEqual),
        ("equalp", pEqualp)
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
                       val res = C.callVal (v, Vector.fromList (map interpToVal args))
                     in
                       SOME (map valToInterp (C.getValuesList res))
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
      #package cfg := currentDynamicPackage ();
      #readEval cfg := currentReadEvalEnabled ();
      #evalHook cfg := SOME onReadEval;
      cfg
    end

  and ensureExpandEnv () : Ex.env =
    let
      val env =
        case !bridgeExpandEnvRef of
          SOME e => e
        | NONE =>
            let
              val e = Ex.initialEnvWithReader (bridgeReaderConfig ())
            in
              bridgeExpandEnvRef := SOME e;
              e
            end
      val env' = Ex.setCurrentPackage (env, currentDynamicPackage ())
    in
      bridgeExpandEnvRef := SOME env';
      env'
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
      val _ = bridgeExpandEnvRef := SOME env2
      val rewritten = rewriteExp (IntMap.empty, IntMap.empty, coreExp)
      val outcome = I.evalExp (vm, rewritten)
    in
      case outcome of
        I.Done vs => C.setValuesList (map interpToVal vs)
      | I.Uncaught u => C.error (interpToVal u)
      | I.StepLimit => sigCtrl "interpreter step limit exceeded"
    end

  and bridgeEval (form : V.cl_val) : V.cl_val =
    let
      val d = valToDatum form
    in
      evalDatumWithEnv d
    end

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
    in
      case I.loadProgram (vm, rwProg) of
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

  and hasRlfExtension (path : string) : bool =
    String.isSuffix ".rlf" path

  and loadSourceFile (path : string) : V.cl_val =
    let
      val src = readTextFile path
      val cfg = bridgeReaderConfig ()
      val forms =
        R.readAll (cfg, path, src)
        handle R.ReadError err => sigReader (R.formatError err)
      fun evalOne sp =
        let
          val v = spannedToVal sp
        in
          ignore (bridgeEval v)
        end
    in
      List.app evalOne forms;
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
    | V.Pathname p => ClPathname.namestring p
    | _ => sigType (who ^ ": expected pathname or string", v, "(OR PATHNAME STRING)")

  and bridgeLoad (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 then
      sigProg "LOAD expects at least 1 argument"
    else
      let
        val path = pathArgToString ("LOAD", Vector.sub (args, 0))
      in
        if hasRlfExtension path then
          loadFaslFile path
        else
          loadSourceFile path
      end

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
              (case defVal of
                 V.Fun _ => defVal
               | _ => bridgeEval defVal)
          | (_, NONE) =>
              (ignore (lookupFunByName nameArg);
               nameArg)
          | (_, SOME V.Nil) =>
              (ignore (lookupFunByName nameArg);
               nameArg)
          | (_, SOME defVal) =>
              let
                val fnVal =
                  case defVal of
                    V.Fun _ => defVal
                  | _ => bridgeEval defVal
              in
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

  and bridgeCompileFile (args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 then
      sigProg "COMPILE-FILE expects at least 1 argument"
    else
      let
        val inPath = pathArgToString ("COMPILE-FILE", Vector.sub (args, 0))
        val outPath =
          case findOutputFileKeyword (args, 1) of
            SOME p => p
          | NONE => defaultCompileFileOutput inPath
        val src = readTextFile inPath
        val env0 = ensureExpandEnv ()
        val res =
          Ex.expandCompileFileSource (env0, inPath, src)
          handle Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
               | R.ReadError err => sigReader (R.formatError err)
        val _ = bridgeExpandEnvRef := SOME (#env res)
        val unit : Fasl.fasl_unit = {
          version = Fasl.formatVersion,
          sourceFile = inPath,
          package = #package (#program res),
          symbols = [],
          literals = [],
          loadTimeValues = [],
          macros = #macros res,
          payload = Fasl.CorePayload (#program res)
        }
        val _ =
          Fasl.writeFile (outPath, unit)
          handle Fasl.FaslError msg => sigFile ("FASL write error: " ^ msg, outPath)
        val outPn = V.Pathname (ClPathname.parseNamestring outPath)
      in
        C.setValues3 (outPn, V.Nil, V.Nil)
      end

  and runMacroexpand (stepOnly : bool, args : V.cl_val vector) : V.cl_val =
    if Vector.length args < 1 orelse Vector.length args > 2 then
      sigProg ((if stepOnly then "MACROEXPAND-1" else "MACROEXPAND") ^ " expects 1 or 2 arguments")
    else
      let
        val formVal = Vector.sub (args, 0)
        val d = valToDatum formVal
        val env0 = ensureExpandEnv ()
        val env1 = syncSpecialsInDatum (env0, d)
        val (expandedSp, didExpand) =
          if stepOnly then
            Ex.macroexpand1 (env1, R.fromPlain d)
            handle Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
          else
            Ex.macroexpand (env1, R.fromPlain d)
            handle Ex.ExpandError (sp, msg) => sigProg (Ex.formatError (sp, msg))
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
      val strm = resolveInputStreamOpt (if argc >= 1 then SOME (Vector.sub (args, 0)) else NONE)
      val eofErrorP = if argc >= 2 then V.isTruthy (Vector.sub (args, 1)) else true
      val eofVal = if argc >= 3 then Vector.sub (args, 2) else V.Nil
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
      handle R.ReadError err => sigReader (R.formatError err)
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
        fun parseKeys (i : int, startPos : int, endPos : int option, preserveWs : bool) =
          if i + 1 >= argc then (startPos, endPos, preserveWs)
          else
            let
              val k = Vector.sub (args, i)
              val v = Vector.sub (args, i + 1)
              val kwName =
                case V.resolveSym k of
                  SOME sym => if Sym.isKeyword sym then Sym.name sym else ""
                | NONE => ""
            in
              case kwName of
                "START" =>
                  let val n = case V.valToIntInf v of SOME z => IntInf.toInt z | NONE => 0
                  in parseKeys (i + 2, n, endPos, preserveWs) end
              | "END" =>
                  let val eo = if V.isTruthy v then SOME (case V.valToIntInf v of SOME z => IntInf.toInt z | NONE => String.size s) else NONE
                  in parseKeys (i + 2, startPos, eo, preserveWs) end
              | "PRESERVE-WHITESPACE" =>
                  parseKeys (i + 2, startPos, endPos, V.isTruthy v)
              | _ => parseKeys (i + 2, startPos, endPos, preserveWs)
            end
        val (startPos, endPos, preserveWs) = parseKeys (3, 0, NONE, false)
        val cfg = bridgeReaderConfig ()
        val (opt, nextPos) =
          R.readFromStringRange (cfg, s, startPos, endPos, preserveWs)
          handle R.ReadError err => sigReader (R.formatError err)
      in
        case opt of
          SOME sp => C.setValues2 (spannedToVal sp, V.intInfToVal (IntInf.fromInt nextPos))
        | NONE =>
            if eofErrorP then sigReader "READ-FROM-STRING: unexpected end of string"
            else C.setValues2 (eofVal, V.intInfToVal (IntInf.fromInt nextPos))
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
     ignore (ensureBridgeVm ());
     ignore (ensureExpandEnv ()))
end
