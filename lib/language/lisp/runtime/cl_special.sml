(* Shallow-bound dynamic `SPECIAL` variable trail and `PROGV` (`cl_special_sig.sml`).

   Implements: CL_SPECIAL *)
structure ClSpecial :> CL_SPECIAL =
struct
  structure V = ClVal

  exception ConstantBinding of ClSym.sym

  type trail_entry = {
    valRef : V.cl_val ref,
    boundRef : bool ref,
    prevVal : V.cl_val,
    prevBound : bool
  }

  val trail : trail_entry list ref = ref []
  val depth : int ref = ref 0

  fun mark () : int = !depth
  fun trailDepth () : int = !depth

  fun checkMutable (s : ClSym.sym) : unit =
    if ClSym.isConstant s orelse ClSym.isSelfEvaluating s then
      raise ConstantBinding s
    else ()

  fun setCellRaw (valRef : V.cl_val ref, boundRef : bool ref, v : V.cl_val) : unit =
    case v of
      V.Unbound => (valRef := V.Unbound; boundRef := false)
    | _ => (valRef := v; boundRef := true)

  fun pushOne (cell : V.cl_val ClSym.cell, newVal : V.cl_val) : unit =
    let
      val s = ClSym.cellSym cell
      val () = checkMutable s
      val vr = ClSym.cellValRef cell
      val br = ClSym.cellBoundRef cell
      val entry : trail_entry = {
        valRef = vr,
        boundRef = br,
        prevVal = !vr,
        prevBound = !br
      }
    in
      trail := entry :: !trail;
      depth := !depth + 1;
      setCellRaw (vr, br, newVal)
    end

  fun pushBinding (cell : V.cl_val ClSym.cell, newVal : V.cl_val) : int =
    let val m = !depth in
      pushOne (cell, newVal);
      m
    end

  fun unwindTo (targetDepth : int) : unit =
    while !depth > targetDepth do
      case !trail of
        [] => depth := targetDepth
      | {valRef, boundRef, prevVal, prevBound} :: rest =>
          (trail := rest;
           depth := !depth - 1;
           valRef := prevVal;
           boundRef := prevBound)

  fun pushBindings (pairs : (V.cl_val ClSym.cell * V.cl_val) list) : int =
    let
      val m = !depth
    in
      (List.app pushOne pairs; m)
      handle e => (unwindTo m; raise e)
    end

  fun setSpecialVal (cell : V.cl_val ClSym.cell, newVal : V.cl_val) : V.cl_val =
    let
      val s = ClSym.cellSym cell
      val () = checkMutable s
    in
      setCellRaw (ClSym.cellValRef cell, ClSym.cellBoundRef cell, newVal);
      newVal
    end

  fun getSpecialVal (cell : V.cl_val ClSym.cell) : V.cl_val option =
    let val v = !(ClSym.cellValRef cell) in
      case v of
        V.Unbound => NONE
      | _ => SOME v
    end

  fun progv (cells : V.cl_val ClSym.cell list, vals : V.cl_val list, thunk : unit -> 'a) : 'a =
    let
      val m = !depth
      fun pairUp ([], _) = []
        | pairUp (c :: cs, []) = (c, V.Unbound) :: pairUp (cs, [])
        | pairUp (c :: cs, v :: vs) = (c, v) :: pairUp (cs, vs)
      val pairs = pairUp (cells, vals)
    in
      (List.app pushOne pairs;
       let val res = thunk () in
         unwindTo m;
         res
       end)
      handle e => (unwindTo m; raise e)
    end

  fun reset () : unit = unwindTo 0
end
