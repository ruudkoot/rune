(* SML90.Interrupt, in a file of its own: Fiber raises it, and a program that
   names Fiber is not to load the streams and the reals that SML90 is made
   over for it. *)
structure RuneInterrupt =
struct
  exception Interrupt
end
