(* Poly/ML's union of all types: values that one table holds, each marked with
   a tag that says of what type it is.

   A tag belongs to whoever has it, so that no two of them stand for one
   another, of one type or of several.

   Area: Concurrency

   Status: extension

   See also: `THREAD` *)
signature UNIVERSAL =
sig
  (* A value of any type, with its tag. *)
  type universal

  (* What marks values of the type `'a`. *)
  type 'a tag

  (* `tag ()` is a tag that is no other. *)
  val tag : unit -> 'a tag

  (* `tagInject t x` is `x` marked with `t`. *)
  val tagInject : 'a tag -> 'a -> universal

  (* `tagIs t u` is whether `u` was marked with `t`.

     Example: `let val t : int tag = tag () and s = tag () in (tagIs t (tagInject
     s 1), tagIs s (tagInject s 1)) end = (false, true)` *)
  val tagIs : 'a tag -> universal -> bool

  (* `tagProject t u` is the value that was marked with `t`.

     Raises: `Match` where `u` was marked with another tag.

     Example: `let val t = tag () in tagProject t (tagInject t "a") end = "a"` *)
  val tagProject : 'a tag -> universal -> 'a
end
