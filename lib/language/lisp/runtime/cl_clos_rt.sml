(* Metaobject-first CLOS runtime support and PIC4 cache (`cl_clos_rt_sig.sml`).

   Implements: CL_CLOS_RT *)
structure ClClosRt :> CL_CLOS_RT =
struct
  structure V = ClVal
  structure C = ClControl

  val wrapperBuckets : (int * V.class_wrapper) list array ref = ref (Array.array (128, []))
  val wrapperCount : int ref = ref 0

  fun registerWrapper (id : int, w : V.class_wrapper) : unit =
    let
      val tbl = !wrapperBuckets
      val cap = Array.length tbl
      val tbl' =
        if !wrapperCount < cap * 2 then tbl
        else
          let
            val ncap = cap * 2
            val arr = Array.array (ncap, [])
            fun rehashBucket [] = ()
              | rehashBucket ((k, v) :: rest) =
                  let val idx = k mod ncap in
                    Array.update (arr, idx, (k, v) :: Array.sub (arr, idx));
                    rehashBucket rest
                  end
            fun lp i = if i >= cap then () else (rehashBucket (Array.sub (tbl, i)); lp (i + 1))
          in
            lp 0;
            wrapperBuckets := arr;
            arr
          end
      val ncap = Array.length tbl'
      val idx = id mod ncap
    in
      Array.update (tbl', idx, (id, w) :: Array.sub (tbl', idx));
      wrapperCount := !wrapperCount + 1
    end

  fun lookupWrapper (id : int) : V.class_wrapper =
    let
      val tbl = !wrapperBuckets
      val cap = Array.length tbl
      val idx = if id >= 0 then id mod cap else (~id) mod cap
      fun find [] = C.error (C.makeSimpleCondition ("SIMPLE-ERROR", "Unknown CLOS wrapper id", []))
        | find ((k, w) :: rest) = if k = id then w else find rest
    in
      find (Array.sub (tbl, idx))
    end

  fun makeWrapper {classObj, className, slotNames, updateFn} : V.class_wrapper =
    let
      val id = V.freshObjId ()
      val w = V.ClassWrapper {
        id = id,
        classObj = ref classObj,
        className = className,
        slotNames = Vector.fromList slotNames,
        obsolete = ref false,
        updateFn = ref updateFn
      }
    in
      registerWrapper (id, w);
      w
    end

  fun wrapperId (V.ClassWrapper w) : int = #id w
  fun isObsolete (V.ClassWrapper w) : bool = !(#obsolete w)
  fun markObsolete (V.ClassWrapper w) : unit = #obsolete w := true
  fun wrapperClassObj (V.ClassWrapper w) : V.cl_val = !(#classObj w)
  fun setWrapperClassObj (V.ClassWrapper w, cls : V.cl_val) : unit = #classObj w := cls
  fun wrapperClassName (V.ClassWrapper w) : ClSym.sym = #className w
  fun wrapperSlotNames (V.ClassWrapper w) : ClSym.sym list = Vector.foldr (op ::) [] (#slotNames w)
  fun setWrapperUpdateFn (V.ClassWrapper w, fnOpt : (V.cl_clos_instance -> unit) option) : unit =
    #updateFn w := fnOpt

  fun makeInstance (w : V.class_wrapper, slots : V.cl_val array, fnOpt : V.cl_fun option) : V.cl_clos_instance =
    V.ClClosInstance {
      id = V.freshObjId (),
      wrapper = ref w,
      slots = ref slots,
      funcallable = ref fnOpt
    }

  fun makeUnboundInstance (w : V.class_wrapper, nSlots : int, fnOpt : V.cl_fun option) : V.cl_clos_instance =
    makeInstance (w, Array.array (if nSlots < 0 then 0 else nSlots, V.Unbound), fnOpt)

  fun ensureCurrent (inst as V.ClClosInstance r) : V.class_wrapper =
    let val w as V.ClassWrapper wr = !(#wrapper r) in
      if !(#obsolete wr) then
        (case !(#updateFn wr) of
           SOME f => (f inst; !(#wrapper r))
         | NONE => w)
      else w
    end

  fun instanceWrapper (V.ClClosInstance r) : V.class_wrapper = !(#wrapper r)
  fun setInstanceWrapper (V.ClClosInstance r, w : V.class_wrapper) : unit = #wrapper r := w
  fun instanceClassObj (inst : V.cl_clos_instance) : V.cl_val = wrapperClassObj (ensureCurrent inst)
  fun instanceSlotCount (V.ClClosInstance r) : int = Array.length (!(#slots r))
  fun setInstanceSlots (V.ClClosInstance r, slots : V.cl_val array) : unit = #slots r := slots

  fun findSlotIdx (V.ClassWrapper w : V.class_wrapper, sym : ClSym.sym) : int option =
    let
      val names = #slotNames w
      val n = Vector.length names
      fun lp i =
        if i >= n then NONE
        else if ClSym.equal (Vector.sub (names, i), sym) then SOME i
        else lp (i + 1)
    in
      lp 0
    end

  fun slotIndexOpt (w : V.class_wrapper, sym : ClSym.sym) : int option =
    findSlotIdx (w, sym)

  fun instanceSlotAt (V.ClClosInstance r, idx : int) : V.cl_val =
    let val arr = !(#slots r) in
      if idx < 0 orelse idx >= Array.length arr then
        C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot index out of range", []))
      else Array.sub (arr, idx)
    end

  fun instanceSlotAtOr (V.ClClosInstance r, idx : int, fallback : V.cl_val) : V.cl_val =
    let val arr = !(#slots r) in
      if idx < 0 orelse idx >= Array.length arr then
        C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot index out of range", []))
      else
        case Array.sub (arr, idx) of
          V.Unbound => fallback
        | v => v
    end

  fun resetSlots (inst as V.ClClosInstance r, newW : V.class_wrapper, nSlots : int, initPairs : (int * V.cl_val) list) : V.cl_clos_instance =
    let
      val n = if nSlots < 0 then 0 else nSlots
      val arr = Array.array (n, V.Unbound)
      fun applyPairs [] = ()
        | applyPairs ((idx, v) :: rest) =
            if idx >= 0 andalso idx < n then
              (Array.update (arr, idx, v); applyPairs rest)
            else
              C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot index out of range", []))
    in
      applyPairs initPairs;
      #slots r := arr;
      #wrapper r := newW;
      inst
    end

  fun setInstanceSlotAt (V.ClClosInstance r, idx : int, v : V.cl_val) : V.cl_val =
    let val arr = !(#slots r) in
      if idx < 0 orelse idx >= Array.length arr then
        C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot index out of range", []))
      else (Array.update (arr, idx, v); v)
    end

  fun instanceSlotBoundpAt (V.ClClosInstance r, idx : int) : bool =
    let val arr = !(#slots r) in
      if idx < 0 orelse idx >= Array.length arr then false
      else case Array.sub (arr, idx) of V.Unbound => false | _ => true
    end

  fun instanceSlotMakunboundAt (V.ClClosInstance r, idx : int) : unit =
    let val arr = !(#slots r) in
      if idx < 0 orelse idx >= Array.length arr then
        C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot index out of range", []))
      else Array.update (arr, idx, V.Unbound)
    end

  fun slotExistsP (inst : V.cl_clos_instance, sym : ClSym.sym) : bool =
    Option.isSome (findSlotIdx (ensureCurrent inst, sym))

  fun slotValue (inst as V.ClClosInstance r, sym : ClSym.sym) : V.cl_val =
    let val w = ensureCurrent inst in
      case findSlotIdx (w, sym) of
        NONE =>
          C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot missing: " ^ ClSym.name sym, [("NAME", V.symToVal sym)]))
      | SOME idx =>
          let val v = Array.sub (!(#slots r), idx) in
            case v of
              V.Unbound =>
                C.error (C.makeSimpleCondition ("UNBOUND-SLOT", "Slot is unbound: " ^ ClSym.name sym,
                  [("NAME", V.symToVal sym), ("INSTANCE", V.Clos inst)]))
            | _ => v
          end
    end

  fun setSlotValue (inst as V.ClClosInstance r, sym : ClSym.sym, v : V.cl_val) : V.cl_val =
    let val w = ensureCurrent inst in
      case findSlotIdx (w, sym) of
        NONE =>
          C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot missing: " ^ ClSym.name sym, [("NAME", V.symToVal sym)]))
      | SOME idx =>
          (Array.update (!(#slots r), idx, v); v)
    end

  fun slotBoundp (inst as V.ClClosInstance r, sym : ClSym.sym) : bool =
    let val w = ensureCurrent inst in
      case findSlotIdx (w, sym) of
        NONE => false
      | SOME idx =>
          case Array.sub (!(#slots r), idx) of
            V.Unbound => false
          | _ => true
    end

  fun slotMakunbound (inst as V.ClClosInstance r, sym : ClSym.sym) : V.cl_clos_instance =
    let val w = ensureCurrent inst in
      case findSlotIdx (w, sym) of
        NONE =>
          C.error (C.makeSimpleCondition ("CELL-ERROR", "Slot missing: " ^ ClSym.name sym, [("NAME", V.symToVal sym)]))
      | SOME idx =>
          (Array.update (!(#slots r), idx, V.Unbound); inst)
    end

  fun setFuncallableInstanceFunction (V.ClClosInstance r, f : V.cl_fun) : unit =
    #funcallable r := SOME f

  fun isFuncallableInstance (V.ClClosInstance r) : bool =
    Option.isSome (!(#funcallable r))

  fun funcallableFnOpt (V.ClClosInstance r) : V.cl_fun option =
    !(#funcallable r)

  (* ---- 4-entry polymorphic inline cache (`PIC4`) ---- *)

  datatype pic4 = Pic4 of {
    arity : int,
    k0 : int array,
    k1 : int array,
    keysN : int vector array,
    fns : V.cl_fun option array,
    nextSlot : int ref,
    resolve : V.cl_val vector -> V.cl_fun
  }

  fun makePic4 (arity : int, resolve : V.cl_val vector -> V.cl_fun) : pic4 =
    Pic4 {
      arity = arity,
      k0 = Array.array (4, ~1),
      k1 = Array.array (4, ~1),
      keysN = Array.array (4, Vector.fromList []),
      fns = Array.array (4, NONE),
      nextSlot = ref 0,
      resolve = resolve
    }

  fun invalidatePic4 (Pic4 p) : unit =
    let
      fun clr i =
        if i >= 4 then ()
        else (
          Array.update (#k0 p, i, ~1);
          Array.update (#k1 p, i, ~1);
          Array.update (#keysN p, i, Vector.fromList []);
          Array.update (#fns p, i, NONE);
          clr (i + 1)
        )
    in
      clr 0;
      #nextSlot p := 0
    end

  val uncacheableKey = ~1000

  fun keyOfVal (v : V.cl_val) : int =
    case v of
      V.Clos inst => wrapperId (ensureCurrent inst)
    | V.Arr (V.ClArray a) =>
        (case #elemType a of
           V.ElemChar => ~10
         | V.ElemBit => ~11
         | _ =>
             (case !(#dims a) of
                [_] => uncacheableKey
              | _ => ~12))
    | V.Struct _ => uncacheableKey
    | V.Stream _ => uncacheableKey
    | _ => V.valTag v - 100

  fun dispatchPic41 (Pic4 p, a0 : V.cl_val) : V.cl_val =
    let val c0 = keyOfVal a0 in
      if c0 = uncacheableKey then
        C.callFun1 (#resolve p (Vector.fromList [a0]), a0)
      else
        let
          val k0 = #k0 p
          val fns = #fns p
          fun miss () =
            let
              val fnVal = #resolve p (Vector.fromList [a0])
              val slot = !(#nextSlot p)
            in
              Array.update (k0, slot, c0);
              Array.update (fns, slot, SOME fnVal);
              #nextSlot p := (slot + 1) mod 4;
              C.callFun1 (fnVal, a0)
            end
        in
          if Array.sub (k0, 0) = c0 then
            case Array.sub (fns, 0) of SOME f => C.callFun1 (f, a0) | NONE => miss ()
          else if Array.sub (k0, 1) = c0 then
            case Array.sub (fns, 1) of SOME f => C.callFun1 (f, a0) | NONE => miss ()
          else if Array.sub (k0, 2) = c0 then
            case Array.sub (fns, 2) of SOME f => C.callFun1 (f, a0) | NONE => miss ()
          else if Array.sub (k0, 3) = c0 then
            case Array.sub (fns, 3) of SOME f => C.callFun1 (f, a0) | NONE => miss ()
          else
            miss ()
        end
    end

  fun dispatchPic42 (Pic4 p, a0 : V.cl_val, a1 : V.cl_val) : V.cl_val =
    let
      val c0 = keyOfVal a0
      val c1 = keyOfVal a1
    in
      if c0 = uncacheableKey orelse c1 = uncacheableKey then
        C.callFun2 (#resolve p (Vector.fromList [a0, a1]), a0, a1)
      else
        let
          val k0 = #k0 p
          val k1 = #k1 p
          val fns = #fns p
          fun miss () =
            let
              val fnVal = #resolve p (Vector.fromList [a0, a1])
              val slot = !(#nextSlot p)
            in
              Array.update (k0, slot, c0);
              Array.update (k1, slot, c1);
              Array.update (fns, slot, SOME fnVal);
              #nextSlot p := (slot + 1) mod 4;
              C.callFun2 (fnVal, a0, a1)
            end
        in
          if Array.sub (k0, 0) = c0 andalso Array.sub (k1, 0) = c1 then
            case Array.sub (fns, 0) of SOME f => C.callFun2 (f, a0, a1) | NONE => miss ()
          else if Array.sub (k0, 1) = c0 andalso Array.sub (k1, 1) = c1 then
            case Array.sub (fns, 1) of SOME f => C.callFun2 (f, a0, a1) | NONE => miss ()
          else if Array.sub (k0, 2) = c0 andalso Array.sub (k1, 2) = c1 then
            case Array.sub (fns, 2) of SOME f => C.callFun2 (f, a0, a1) | NONE => miss ()
          else if Array.sub (k0, 3) = c0 andalso Array.sub (k1, 3) = c1 then
            case Array.sub (fns, 3) of SOME f => C.callFun2 (f, a0, a1) | NONE => miss ()
          else
            miss ()
        end
    end

  fun vecIntEq (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun lp i =
        i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso lp (i + 1))
    in
      n = Vector.length b andalso lp 0
    end

  fun vecHasUncacheable (ks : int vector) : bool =
    let
      val n = Vector.length ks
      fun lp i = i < n andalso (Vector.sub (ks, i) = uncacheableKey orelse lp (i + 1))
    in
      lp 0
    end

  fun dispatchPic4N (pVal as Pic4 p, args : V.cl_val vector) : V.cl_val =
    let
      val n = Vector.length args
      val ar = #arity p
    in
      if n = 1 andalso ar = 1 then dispatchPic41 (pVal, Vector.sub (args, 0))
      else if n = 2 andalso ar = 2 then dispatchPic42 (pVal, Vector.sub (args, 0), Vector.sub (args, 1))
      else
        let
          val keyLen = if ar < 0 then n else if ar < n then ar else n
          val ks = Vector.tabulate (keyLen, fn i => keyOfVal (Vector.sub (args, i)))
        in
          if vecHasUncacheable ks then
            C.callFunN (#resolve p args, args)
          else
            let
              val keysN = #keysN p
              val fns = #fns p
              fun scan i =
                if i >= 4 then NONE
                else if vecIntEq (Array.sub (keysN, i), ks) andalso Option.isSome (Array.sub (fns, i)) then
                  Array.sub (fns, i)
                else scan (i + 1)
            in
              case scan 0 of
                SOME f => C.callFunN (f, args)
              | NONE =>
                  let
                    val fnVal = #resolve p args
                    val slot = !(#nextSlot p)
                  in
                    Array.update (keysN, slot, ks);
                    Array.update (fns, slot, SOME fnVal);
                    #nextSlot p := (slot + 1) mod 4;
                    C.callFunN (fnVal, args)
                  end
            end
        end
    end

  val picTable : pic4 option array ref = ref (Array.array (64, NONE))
  val picNextId : int ref = ref 0

  fun makePic4Id (arity : int, resolve : V.cl_val vector -> V.cl_fun) : int =
    let
      val id = !picNextId
      val tbl = !picTable
      val cap = Array.length tbl
      val tbl' =
        if id < cap then tbl
        else
          let
            val ncap = cap * 2
            val arr = Array.array (ncap, NONE)
            fun cp i = if i >= cap then () else (Array.update (arr, i, Array.sub (tbl, i)); cp (i + 1))
          in
            cp 0;
            picTable := arr;
            arr
          end
      val p = makePic4 (arity, resolve)
    in
      Array.update (tbl', id, SOME p);
      picNextId := id + 1;
      id
    end

  fun lookupPic4 (id : int) : pic4 =
    let val tbl = !picTable in
      if id < 0 orelse id >= !picNextId then
        C.error (C.makeSimpleCondition ("SIMPLE-ERROR", "Invalid PIC4 handle", []))
      else
        case Array.sub (tbl, id) of
          SOME p => p
        | NONE => C.error (C.makeSimpleCondition ("SIMPLE-ERROR", "Missing PIC4 handle", []))
    end

  fun invalidatePic4Id (id : int) : unit = invalidatePic4 (lookupPic4 id)

  fun dispatchPic4Id (id : int, args : V.cl_val vector) : V.cl_val =
    dispatchPic4N (lookupPic4 id, args)
end
