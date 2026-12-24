(* rt.save: an image written while a frame of more than 64 registers waits,
   just after a collection made its dead registers unit: of a hundred lists
   every third is read for the last time before the call that saves, and the
   others after it, in the program as in the one that carries the image on. *)
fun next (r : int ref) = (r := !r + 1; if !r > 1000000000 then raise Fail "never" else !r)
fun sum (l : int list) : int = case l of [] => 0 | x :: r => x + sum r
fun list (r : int ref) : int list = List.tabulate (3, fn i => i * next r)
fun save () : string =
  (Runtime.collect ();
   case Runtime.save "tests/out/rt.save_large-frame.img" of Runtime.Saved => "saved" | Runtime.Restored => "restored")
fun many (r : int ref) : string * int =
  let
    val l0 = list r val l1 = list r val l2 = list r val l3 = list r val l4 = list r val l5 = list r
    val l6 = list r val l7 = list r val l8 = list r val l9 = list r val l10 = list r val l11 = list r
    val l12 = list r val l13 = list r val l14 = list r val l15 = list r val l16 = list r val l17 = list r
    val l18 = list r val l19 = list r val l20 = list r val l21 = list r val l22 = list r val l23 = list r
    val l24 = list r val l25 = list r val l26 = list r val l27 = list r val l28 = list r val l29 = list r
    val l30 = list r val l31 = list r val l32 = list r val l33 = list r val l34 = list r val l35 = list r
    val l36 = list r val l37 = list r val l38 = list r val l39 = list r val l40 = list r val l41 = list r
    val l42 = list r val l43 = list r val l44 = list r val l45 = list r val l46 = list r val l47 = list r
    val l48 = list r val l49 = list r val l50 = list r val l51 = list r val l52 = list r val l53 = list r
    val l54 = list r val l55 = list r val l56 = list r val l57 = list r val l58 = list r val l59 = list r
    val l60 = list r val l61 = list r val l62 = list r val l63 = list r val l64 = list r val l65 = list r
    val l66 = list r val l67 = list r val l68 = list r val l69 = list r val l70 = list r val l71 = list r
    val l72 = list r val l73 = list r val l74 = list r val l75 = list r val l76 = list r val l77 = list r
    val l78 = list r val l79 = list r val l80 = list r val l81 = list r val l82 = list r val l83 = list r
    val l84 = list r val l85 = list r val l86 = list r val l87 = list r val l88 = list r val l89 = list r
    val l90 = list r val l91 = list r val l92 = list r val l93 = list r val l94 = list r val l95 = list r
    val l96 = list r val l97 = list r val l98 = list r val l99 = list r
    val n = sum l0 + sum l3 + sum l6 + sum l9 + sum l12 + sum l15 + sum l18 + sum l21 + sum l24
      + sum l27 + sum l30 + sum l33 + sum l36 + sum l39 + sum l42 + sum l45 + sum l48 + sum l51
      + sum l54 + sum l57 + sum l60 + sum l63 + sum l66 + sum l69 + sum l72 + sum l75 + sum l78
      + sum l81 + sum l84 + sum l87 + sum l90 + sum l93 + sum l96 + sum l99
    val how = save ()
    val () = Runtime.collect ()
  in
    (how, n + sum l1 + sum l2 + sum l4 + sum l5 + sum l7 + sum l8 + sum l10 + sum l11 + sum l13
      + sum l14 + sum l16 + sum l17 + sum l19 + sum l20 + sum l22 + sum l23 + sum l25 + sum l26
      + sum l28 + sum l29 + sum l31 + sum l32 + sum l34 + sum l35 + sum l37 + sum l38 + sum l40
      + sum l41 + sum l43 + sum l44 + sum l46 + sum l47 + sum l49 + sum l50 + sum l52 + sum l53
      + sum l55 + sum l56 + sum l58 + sum l59 + sum l61 + sum l62 + sum l64 + sum l65 + sum l67
      + sum l68 + sum l70 + sum l71 + sum l73 + sum l74 + sum l76 + sum l77 + sum l79 + sum l80
      + sum l82 + sum l83 + sum l85 + sum l86 + sum l88 + sum l89 + sum l91 + sum l92 + sum l94
      + sum l95 + sum l97 + sum l98)
  end
val () = let val (how, n) = many (ref 0) in print (how ^ " " ^ Int.toString n ^ "\n") end
