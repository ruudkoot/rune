(* The representation of the values of a datatype (docs/ir.md, Low;
   docs/plans/middle-end.md, M11): how a constructor with an argument is
   made. One whose declared argument is a tuple of two or more -- a record
   too -- is one object of those fields, its tag in the object's header
   (Low's Con of the fields, and Field; CONN and FIELD); any other boxes its
   argument, a constructor object of one field (Con of one, and Decon; CON
   and DECON). The choice is the datatype's, whatever types it is used at,
   so that every use of a constructor agrees; a list's :: is of two fields,
   which is what the C of the VM makes and walks (vm_cons, list_head,
   list_tail). An instance of a datatype a
   functor's body declares keeps the layout the body gave it (Ty.layoutOf,
   pinned). *)
structure Rep =
struct
  (* the number of fields of each constructor of a datatype, by its stamp,
     then by tag (the first the layout gives of a tag, as a search of it
     would find): NONE for one that boxes its argument or has none, or that
     the layout does not give *)
  val known : int option vector StampTable.table = StampTable.table 64
  val () = CompilerState.tableRoot ("Rep.known", known)

  fun ofDatatype (stamp : int) : int option vector =
    case StampTable.find (known, stamp) of
      SOME v => v
    | NONE =>
        let
          val cs = Ty.layoutOf stamp
          val top = List.foldl (fn ((t, _), m) => Int.max (t, m)) ~1 cs
          val a = Array.array (top + 1, NONE)
          (* from the last, so that the first of a tag is what is left *)
          val () = List.app (fn (t, n) => if t >= 0 then Array.update (a, t, n) else ()) (List.rev cs)
          val v = Array.vector a
        in StampTable.insert (known, stamp, v); v end

  (* SOME n where the constructor with the tag of the datatype t is made of
     the n fields of its argument; NONE where it boxes it. *)
  fun fields (t : Ty.ty, tag : int) : int option =
    case Ty.view t of
      Ty.Con (stamp, _, _) =>
        let val v = ofDatatype stamp
        in if tag >= 0 andalso tag < Vector.length v then Vector.sub (v, tag) else NONE end
    | _ => NONE
end
