(* Metaobject-first CLOS runtime support: `ClassWrapper`, obsolete instance
   lazy updates, slot accessors, and 4-entry polymorphic inline dispatch cache
   (`PIC4`) (docs/plans/language/lisp.md, D8, D22, M7, M17, M18).

   Area: Compiler and languages *)
signature CL_CLOS_RT =
sig
  (* 4-entry polymorphic class-wrapper inline cache (`D22` / `E4`). *)
  type pic4

  (* ---- Class wrappers & instances ---- *)

  (* `makeWrapper spec` allocates a fresh non-obsolete `class_wrapper`. *)
  val makeWrapper : {
    classObj : ClVal.cl_val,
    className : ClSym.sym,
    slotNames : ClSym.sym list,
    updateFn : (ClVal.cl_clos_instance -> unit) option
  } -> ClVal.class_wrapper

  (* `wrapperId w` returns the unique monotonic wrapper identifier. *)
  val wrapperId : ClVal.class_wrapper -> int

  (* `isObsolete w` returns `true` iff `w` has been invalidated by class redefinition. *)
  val isObsolete : ClVal.class_wrapper -> bool

  (* `markObsolete w` marks wrapper `w` obsolete for lazy instance migration. *)
  val markObsolete : ClVal.class_wrapper -> unit

  (* `lookupWrapper id` returns the `class_wrapper` registered under `id`, signaling an error if absent. *)
  val lookupWrapper : int -> ClVal.class_wrapper

  (* `wrapperClassObj w` returns the class metaobject bound to wrapper `w`. *)
  val wrapperClassObj : ClVal.class_wrapper -> ClVal.cl_val

  (* `setWrapperClassObj (w, cls)` updates the class metaobject bound to `w`. *)
  val setWrapperClassObj : ClVal.class_wrapper * ClVal.cl_val -> unit

  (* `wrapperClassName w` returns the class name symbol of wrapper `w`. *)
  val wrapperClassName : ClVal.class_wrapper -> ClSym.sym

  (* `wrapperSlotNames w` returns the ordered instance slot names of `w`. *)
  val wrapperSlotNames : ClVal.class_wrapper -> ClSym.sym list

  (* `setWrapperUpdateFn (w, fnOpt)` sets or clears the lazy migration callback of `w`. *)
  val setWrapperUpdateFn : ClVal.class_wrapper * (ClVal.cl_clos_instance -> unit) option -> unit

  (* `makeInstance (w, slots, fnOpt)` allocates a CLOS standard or funcallable instance. *)
  val makeInstance : ClVal.class_wrapper * ClVal.cl_val array * ClVal.cl_fun option -> ClVal.cl_clos_instance

  (* `makeUnboundInstance (w, nSlots, fnOpt)` allocates a CLOS instance with `nSlots` unbound slots. *)
  val makeUnboundInstance : ClVal.class_wrapper * int * ClVal.cl_fun option -> ClVal.cl_clos_instance

  (* `ensureCurrent inst` runs any pending lazy obsolete-instance migration and returns `inst`'s current wrapper. *)
  val ensureCurrent : ClVal.cl_clos_instance -> ClVal.class_wrapper

  (* `ensureCurrentId inst` ensures `inst` is current and returns its wrapper integer id. *)
  val ensureCurrentId : ClVal.cl_clos_instance -> int

  (* `instanceSlotArray inst` returns the mutable backing slot array of `inst`. *)
  val instanceSlotArray : ClVal.cl_clos_instance -> ClVal.cl_val array

  (* `instanceWrapper inst` returns `inst`'s stored wrapper without triggering migration. *)
  val instanceWrapper : ClVal.cl_clos_instance -> ClVal.class_wrapper

  (* `setInstanceWrapper (inst, w)` updates `inst`'s wrapper directly during migration. *)
  val setInstanceWrapper : ClVal.cl_clos_instance * ClVal.class_wrapper -> unit

  (* `instanceClassObj inst` ensures `inst` is current and returns its class metaobject. *)
  val instanceClassObj : ClVal.cl_clos_instance -> ClVal.cl_val

  (* `instanceSlotCount inst` returns the length of `inst`'s slot vector. *)
  val instanceSlotCount : ClVal.cl_clos_instance -> int

  (* `setInstanceSlots (inst, slots)` replaces `inst`'s slot storage array. *)
  val setInstanceSlots : ClVal.cl_clos_instance * ClVal.cl_val array -> unit

  (* `slotIndexOpt (w, slotSym)` returns `SOME idx` if `slotSym` is an instance slot in `w`. *)
  val slotIndexOpt : ClVal.class_wrapper * ClSym.sym -> int option

  (* `instanceSlotAt (inst, idx)` reads raw slot index `idx` of `inst` (may return `ClVal.Unbound`). *)
  val instanceSlotAt : ClVal.cl_clos_instance * int -> ClVal.cl_val

  (* `instanceSlotAtOr (inst, idx, fallback)` reads slot index `idx` of `inst`, returning `fallback` if `ClVal.Unbound`. *)
  val instanceSlotAtOr : ClVal.cl_clos_instance * int * ClVal.cl_val -> ClVal.cl_val

  (* `resetSlots (inst, newW, nSlots, initPairs)` migrates `inst`'s wrapper to `newW` with a fresh `nSlots` unbound array populated by `initPairs`. *)
  val resetSlots : ClVal.cl_clos_instance * ClVal.class_wrapper * int * (int * ClVal.cl_val) list -> ClVal.cl_clos_instance

  (* `setInstanceSlotAt (inst, idx, v)` writes `v` to raw slot index `idx` of `inst` and returns `v`. *)
  val setInstanceSlotAt : ClVal.cl_clos_instance * int * ClVal.cl_val -> ClVal.cl_val

  (* `instanceSlotBoundpAt (inst, idx)` returns `true` iff raw slot index `idx` is not `ClVal.Unbound`. *)
  val instanceSlotBoundpAt : ClVal.cl_clos_instance * int -> bool

  (* `instanceSlotMakunboundAt (inst, idx)` resets raw slot index `idx` of `inst` to `ClVal.Unbound`. *)
  val instanceSlotMakunboundAt : ClVal.cl_clos_instance * int -> unit

  (* `slotExistsP (inst, slotSym)` returns `true` iff `slotSym` is an instance slot on `inst`'s current wrapper. *)
  val slotExistsP : ClVal.cl_clos_instance * ClSym.sym -> bool

  (* `slotValue (inst, slotSym)` reads slot `slotSym` of `inst`, signaling `UNBOUND-SLOT` if unbound. *)
  val slotValue : ClVal.cl_clos_instance * ClSym.sym -> ClVal.cl_val

  (* `setSlotValue (inst, slotSym, v)` updates slot `slotSym` of `inst` and returns `v`. *)
  val setSlotValue : ClVal.cl_clos_instance * ClSym.sym * ClVal.cl_val -> ClVal.cl_val

  (* `slotBoundp (inst, slotSym)` returns `true` iff `slotSym` exists and is not `Unbound`. *)
  val slotBoundp : ClVal.cl_clos_instance * ClSym.sym -> bool

  (* `slotMakunbound (inst, slotSym)` resets `slotSym` of `inst` to `Unbound` and returns `inst`. *)
  val slotMakunbound : ClVal.cl_clos_instance * ClSym.sym -> ClVal.cl_clos_instance

  (* `setFuncallableInstanceFunction (inst, f)` installs `f` on `inst`. *)
  val setFuncallableInstanceFunction : ClVal.cl_clos_instance * ClVal.cl_fun -> unit

  (* `isFuncallableInstance inst` returns `true` iff `inst` has an installed funcallable function. *)
  val isFuncallableInstance : ClVal.cl_clos_instance -> bool

  (* `funcallableFnOpt inst` returns the installed funcallable function of `inst`, if any. *)
  val funcallableFnOpt : ClVal.cl_clos_instance -> ClVal.cl_fun option

  (* ---- 4-entry polymorphic inline cache (`PIC4`) ---- *)

  (* `makePic4 (arity, resolve)` creates an empty 4-entry polymorphic dispatch cache. *)
  val makePic4 : int * (ClVal.cl_val vector -> ClVal.cl_fun) -> pic4

  (* `invalidatePic4 pic` clears all cached wrapper entries in `pic`. *)
  val invalidatePic4 : pic4 -> unit

  (* `dispatchPic41 (pic, a0)` dispatches a 1-argument generic function via `pic`. *)
  val dispatchPic41 : pic4 * ClVal.cl_val -> ClVal.cl_val

  (* `dispatchPic42 (pic, a0, a1)` dispatches a 2-argument generic function via `pic`. *)
  val dispatchPic42 : pic4 * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `dispatchPic4N (pic, args)` dispatches an N-argument generic function via `pic`. *)
  val dispatchPic4N : pic4 * ClVal.cl_val vector -> ClVal.cl_val

  (* `makePic4Id (arity, resolve)` allocates a `pic4` in the runtime handle table and returns its integer id. *)
  val makePic4Id : int * (ClVal.cl_val vector -> ClVal.cl_fun) -> int

  (* `invalidatePic4Id id` clears the `pic4` registered under `id`. *)
  val invalidatePic4Id : int -> unit

  (* `dispatchPic4Id (id, args)` dispatches `args` through the `pic4` registered under `id`. *)
  val dispatchPic4Id : int * ClVal.cl_val vector -> ClVal.cl_val

  (* `dispatchPic4Id1 (id, a0)` dispatches 1-argument call through `pic4` registered under `id`. *)
  val dispatchPic4Id1 : int * ClVal.cl_val -> ClVal.cl_val

  (* `dispatchPic4Id2 (id, a0, a1)` dispatches 2-argument call through `pic4` registered under `id`. *)
  val dispatchPic4Id2 : int * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
end
