(* Shallow-bound dynamic `SPECIAL` variable trail and `PROGV` support
   (docs/plans/language/lisp.md, D22, M7).

   Maintains a shallow-binding unwind trail over `ClSym.cellValRef` and
   `ClSym.cellBoundRef` so dynamic variable reads/writes execute as direct
   `ref` accesses while unwinding cleanly across `UNWIND-PROTECT`,
   `RETURN-FROM`, `GO`, and `THROW`.

   Area: Compiler and languages *)
signature CL_SPECIAL =
sig
  (* Raised when attempting to bind or assign a constant symbol (`NIL`, `T`,
     keyword, or `defconstant`). *)
  exception ConstantBinding of ClSym.sym

  (* `mark ()` returns the current dynamic unwind trail depth. *)
  val mark : unit -> int

  (* `trailDepth ()` returns the number of active saved bindings on the trail. *)
  val trailDepth : unit -> int

  (* `pushBinding (cell, newVal)` saves `cell`'s previous binding on the trail
     and updates it to `newVal`, returning the trail mark before the push.

     Raises: `ConstantBinding` if the symbol is constant or self-evaluating. *)
  val pushBinding : ClVal.cl_val ClSym.cell * ClVal.cl_val -> int

  (* `pushBindings pairs` pushes parallel `(cell, newVal)` dynamic bindings onto
     the trail, returning the trail mark before the group.

     Raises: `ConstantBinding` if any symbol is constant or self-evaluating. *)
  val pushBindings : (ClVal.cl_val ClSym.cell * ClVal.cl_val) list -> int

  (* `unwindTo markDepth` pops and restores saved bindings back to `markDepth`. *)
  val unwindTo : int -> unit

  (* `setSpecialVal (cell, newVal)` sets `cell`'s current dynamic/global value.

     Raises: `ConstantBinding` if the symbol is constant or self-evaluating. *)
  val setSpecialVal : ClVal.cl_val ClSym.cell * ClVal.cl_val -> ClVal.cl_val

  (* `getSpecialVal cell` reads `cell`'s current value or `NONE` if unbound. *)
  val getSpecialVal : ClVal.cl_val ClSym.cell -> ClVal.cl_val option

  (* `progv (syms, vals, thunk)` dynamically binds `syms` to `vals` (unbinding
     any excess symbols) for the dynamic extent of `thunk ()`.

     Raises: `ConstantBinding` if any symbol in `syms` is constant. *)
  val progv : ClVal.cl_val ClSym.cell list * ClVal.cl_val list * (unit -> 'a) -> 'a

  (* `reset ()` unwinds and clears the dynamic trail. *)
  val reset : unit -> unit
end
