(* Item: Section 4.9 [minor]. "The rules for abstype may infer type
   structures that do not respect equality": a datatype u = U of t declared
   inside the abstype still admits equality outside, so values of t can be
   compared "through the backdoor".
   Book: prints:true -- Abs (Section 4.9) removes equality from t alone; u
   keeps it (HaMLet conforms to this).
   Fix:  reject(equality-type) -- no fix is proposed; respecting equality
   would strip it from every type structure built on t inside the abstype.
   Tests: U x = U y outside the abstype. *)
abstype t = T with
  datatype u = U of t
  val v = T
end
fun eqT (x, y) = U x = U y
val () = print (if eqT (v, v) then "true\n" else "false\n")
