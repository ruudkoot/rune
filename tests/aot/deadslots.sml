(* Frames of more than 64 slots or registers (NativeImage.sync,
   Function.live_more in runtime/vm.h): the collector is told of each past
   the 64th, too, whether it is live. early makes a long list among a
   hundred numbers that it keeps across its calls, reads it for the last
   time and waits for held, which collects and says whether the list is
   gone; late does so with the list still wanted. mixed keeps a hundred
   short lists that end at different calls, some of them read by a handler
   alone, and adds up what it reads of them, over a small heap that is
   checked at every collection (the .vmargs): what is live must be there;
   own makes lists itself, and so runs at a collection rather than waits. *)
fun next (r : int ref) = (r := !r + 1; if !r > 1000000000 then raise Fail "never" else !r)
fun sum (l : int list) : int = case l of [] => 0 | x :: r => x + sum r
fun long (r : int ref) = List.tabulate (40000, fn i => i + !r)
fun live () = (Runtime.collect (); #live (Runtime.stats ()))
(* whether half a million bytes more are live than were *)
fun held (what : string, start : int) =
  print (what ^ ": the list is " ^ (if live () - start > 500000 then "kept" else "gone") ^ "\n")
fun early (r : int ref, start : int) : int =
  let
    val a0 = next r val a1 = next r val a2 = next r val a3 = next r val a4 = next r val a5 = next r
    val a6 = next r val a7 = next r val a8 = next r val a9 = next r val a10 = next r val a11 = next r
    val a12 = next r val a13 = next r val a14 = next r val a15 = next r val a16 = next r val a17 = next r
    val a18 = next r val a19 = next r val a20 = next r val a21 = next r val a22 = next r val a23 = next r
    val a24 = next r val a25 = next r val a26 = next r val a27 = next r val a28 = next r val a29 = next r
    val a30 = next r val a31 = next r val a32 = next r val a33 = next r val a34 = next r val a35 = next r
    val a36 = next r val a37 = next r val a38 = next r val a39 = next r val a40 = next r val a41 = next r
    val a42 = next r val a43 = next r val a44 = next r val a45 = next r val a46 = next r val a47 = next r
    val a48 = next r val a49 = next r val a50 = next r val a51 = next r val a52 = next r val a53 = next r
    val a54 = next r val a55 = next r val a56 = next r val a57 = next r val a58 = next r val a59 = next r
    val a60 = next r val a61 = next r val a62 = next r val a63 = next r val a64 = next r val a65 = next r
    val a66 = next r val a67 = next r val a68 = next r val a69 = next r val a70 = next r val a71 = next r
    val a72 = next r val a73 = next r val a74 = next r val a75 = next r val a76 = next r val a77 = next r
    val a78 = next r val a79 = next r val a80 = next r val a81 = next r val a82 = next r val a83 = next r
    val a84 = next r val a85 = next r val a86 = next r val a87 = next r val a88 = next r val a89 = next r
    val a90 = next r val a91 = next r val a92 = next r val a93 = next r val a94 = next r val a95 = next r
    val a96 = next r val a97 = next r val a98 = next r val a99 = next r
    val xs = long r
    val n = List.length xs + next r + hd xs
    val () = held ("early", start)
    val b = next r
  in
    a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9 + a10 + a11 + a12 + a13 + a14 + a15 + a16 + a17 +
      a18 + a19 + a20 + a21 + a22 + a23 + a24 + a25 + a26 + a27 + a28 + a29 + a30 + a31 + a32 + a33 + a34 +
      a35 + a36 + a37 + a38 + a39 + a40 + a41 + a42 + a43 + a44 + a45 + a46 + a47 + a48 + a49
    + a50 + a51 + a52 + a53 + a54 + a55 + a56 + a57 + a58 + a59 + a60 + a61 + a62 + a63 + a64 + a65 +
      a66 + a67 + a68 + a69 + a70 + a71 + a72 + a73 + a74 + a75 + a76 + a77 + a78 + a79 + a80 + a81 + a82 +
      a83 + a84 + a85 + a86 + a87 + a88 + a89 + a90 + a91 + a92 + a93 + a94 + a95 + a96 + a97 + a98 + a99 +
      b + n
  end
fun late (r : int ref, start : int) : int =
  let
    val a0 = next r val a1 = next r val a2 = next r val a3 = next r val a4 = next r val a5 = next r
    val a6 = next r val a7 = next r val a8 = next r val a9 = next r val a10 = next r val a11 = next r
    val a12 = next r val a13 = next r val a14 = next r val a15 = next r val a16 = next r val a17 = next r
    val a18 = next r val a19 = next r val a20 = next r val a21 = next r val a22 = next r val a23 = next r
    val a24 = next r val a25 = next r val a26 = next r val a27 = next r val a28 = next r val a29 = next r
    val a30 = next r val a31 = next r val a32 = next r val a33 = next r val a34 = next r val a35 = next r
    val a36 = next r val a37 = next r val a38 = next r val a39 = next r val a40 = next r val a41 = next r
    val a42 = next r val a43 = next r val a44 = next r val a45 = next r val a46 = next r val a47 = next r
    val a48 = next r val a49 = next r val a50 = next r val a51 = next r val a52 = next r val a53 = next r
    val a54 = next r val a55 = next r val a56 = next r val a57 = next r val a58 = next r val a59 = next r
    val a60 = next r val a61 = next r val a62 = next r val a63 = next r val a64 = next r val a65 = next r
    val a66 = next r val a67 = next r val a68 = next r val a69 = next r val a70 = next r val a71 = next r
    val a72 = next r val a73 = next r val a74 = next r val a75 = next r val a76 = next r val a77 = next r
    val a78 = next r val a79 = next r val a80 = next r val a81 = next r val a82 = next r val a83 = next r
    val a84 = next r val a85 = next r val a86 = next r val a87 = next r val a88 = next r val a89 = next r
    val a90 = next r val a91 = next r val a92 = next r val a93 = next r val a94 = next r val a95 = next r
    val a96 = next r val a97 = next r val a98 = next r val a99 = next r
    val xs = long r
    val n = List.length xs + next r + hd xs
    val () = held ("late", start)
    val b = next r
  in
    a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9 + a10 + a11 + a12 + a13 + a14 + a15 + a16 + a17 +
      a18 + a19 + a20 + a21 + a22 + a23 + a24 + a25 + a26 + a27 + a28 + a29 + a30 + a31 + a32 + a33 + a34 +
      a35 + a36 + a37 + a38 + a39 + a40 + a41 + a42 + a43 + a44 + a45 + a46 + a47 + a48 + a49
    + a50 + a51 + a52 + a53 + a54 + a55 + a56 + a57 + a58 + a59 + a60 + a61 + a62 + a63 + a64 + a65 +
      a66 + a67 + a68 + a69 + a70 + a71 + a72 + a73 + a74 + a75 + a76 + a77 + a78 + a79 + a80 + a81 + a82 +
      a83 + a84 + a85 + a86 + a87 + a88 + a89 + a90 + a91 + a92 + a93 + a94 + a95 + a96 + a97 + a98 + a99 +
      b + n + List.last xs
  end
exception Odd of int
fun visit (r : int ref, n : int) : int list =
  let val l = List.tabulate (12, fn i => i + next r) in if n > 0 andalso !r mod n = 0 then raise Odd (hd l) else l end
fun mixed (r : int ref) : int =
  let
    val l0 = visit (r, 0) val l1 = visit (r, 0) val l2 = visit (r, 0) val l3 = visit (r, 0)
    val l4 = visit (r, 0) val l5 = visit (r, 0) val l6 = visit (r, 0) val l7 = visit (r, 0)
    val l8 = visit (r, 0) val l9 = visit (r, 0) val l10 = visit (r, 0) val l11 = visit (r, 0)
    val l12 = visit (r, 0) val l13 = visit (r, 0) val l14 = visit (r, 0) val l15 = visit (r, 0)
    val l16 = visit (r, 0) val l17 = visit (r, 0) val l18 = visit (r, 0) val l19 = visit (r, 0)
    val l20 = visit (r, 0) val l21 = visit (r, 0) val l22 = visit (r, 0) val l23 = visit (r, 0)
    val l24 = visit (r, 0) val l25 = visit (r, 0) val l26 = visit (r, 0) val l27 = visit (r, 0)
    val l28 = visit (r, 0) val l29 = visit (r, 0) val l30 = visit (r, 0) val l31 = visit (r, 0)
    val l32 = visit (r, 0) val l33 = visit (r, 0) val l34 = visit (r, 0) val l35 = visit (r, 0)
    val l36 = visit (r, 0) val l37 = visit (r, 0) val l38 = visit (r, 0) val l39 = visit (r, 0)
    val l40 = visit (r, 0) val l41 = visit (r, 0) val l42 = visit (r, 0) val l43 = visit (r, 0)
    val l44 = visit (r, 0) val l45 = visit (r, 0) val l46 = visit (r, 0) val l47 = visit (r, 0)
    val l48 = visit (r, 0) val l49 = visit (r, 0) val l50 = visit (r, 0) val l51 = visit (r, 0)
    val l52 = visit (r, 0) val l53 = visit (r, 0) val l54 = visit (r, 0) val l55 = visit (r, 0)
    val l56 = visit (r, 0) val l57 = visit (r, 0) val l58 = visit (r, 0) val l59 = visit (r, 0)
    val l60 = visit (r, 0) val l61 = visit (r, 0) val l62 = visit (r, 0) val l63 = visit (r, 0)
    val l64 = visit (r, 0) val l65 = visit (r, 0) val l66 = visit (r, 0) val l67 = visit (r, 0)
    val l68 = visit (r, 0) val l69 = visit (r, 0) val l70 = visit (r, 0) val l71 = visit (r, 0)
    val l72 = visit (r, 0) val l73 = visit (r, 0) val l74 = visit (r, 0) val l75 = visit (r, 0)
    val l76 = visit (r, 0) val l77 = visit (r, 0) val l78 = visit (r, 0) val l79 = visit (r, 0)
    val l80 = visit (r, 0) val l81 = visit (r, 0) val l82 = visit (r, 0) val l83 = visit (r, 0)
    val l84 = visit (r, 0) val l85 = visit (r, 0) val l86 = visit (r, 0) val l87 = visit (r, 0)
    val l88 = visit (r, 0) val l89 = visit (r, 0) val l90 = visit (r, 0) val l91 = visit (r, 0)
    val l92 = visit (r, 0) val l93 = visit (r, 0) val l94 = visit (r, 0) val l95 = visit (r, 0)
    val l96 = visit (r, 0) val l97 = visit (r, 0) val l98 = visit (r, 0) val l99 = visit (r, 0)
    val s1 = sum (visit (r, 0)) + sum l16 + sum l20 + sum l23 + sum l24 + sum l27 + sum l36 + sum l48 +
      sum l56 + sum l57 + sum l60 + sum l72 + sum l78 + sum l79 + sum l95 + sum l98
    val s2 = s1 + sum (visit (r, 0)) + sum l10 + sum l14 + sum l22 + sum l37 + sum l42 + sum l49 + sum
      l50 + sum l52 + sum l55 + sum l65 + sum l69 + sum l74 + sum l77 + sum l91
    val s3 = (s2 + sum l19 + sum l75 + sum l82 + sum l88 + sum (visit (r, 2))) handle Odd x => x + sum
      l6 + sum l9 + sum l13
    val s4 = s3 + sum (visit (r, 0)) + sum l5 + sum l25 + sum l26 + sum l31 + sum l33 + sum l45 + sum
      l58 + sum l59 + sum l66 + sum l76 + sum l84 + sum l87 + sum l94 + sum l99
    val s5 = s4 + sum (visit (r, 0)) + sum l12 + sum l34 + sum l39 + sum l43 + sum l47 + sum l53 + sum
      l67 + sum l70 + sum l96 + sum l97
    val s6 = (s5 + sum l68 + sum l71 + sum (visit (r, 2))) handle Odd x => x + sum l29 + sum l44
    val s7 = s6 + sum (visit (r, 0)) + sum l17 + sum l40 + sum l51 + sum l54 + sum l62 + sum l63 + sum
      l64 + sum l73 + sum l89 + sum l90 + sum l92 + sum l93
    val s8 = s7 + sum (visit (r, 0)) + sum l0 + sum l2 + sum l3 + sum l8 + sum l11 + sum l18 + sum l28 +
      sum l30 + sum l35 + sum l38 + sum l61 + sum l80 + sum l81 + sum l85
    val s9 = (s8 + sum l32 + sum l41 + sum l46 + sum l83 + sum l86 + sum (visit (r, 2))) handle Odd x =>
      x + sum l1 + sum l4 + sum l7 + sum l15 + sum l21
  in s9 end
(* one that allocates itself, so that it runs, not waits, at some of the collections *)
fun own (r : int ref) : int =
  let
    val p0 = (next r, [!r]) val p1 = [!r, 1] val p2 = (next r, [!r]) val p3 = [!r, 3]
    val p4 = (next r, [!r]) val p5 = [!r, 5] val p6 = (next r, [!r]) val p7 = [!r, 7]
    val p8 = (next r, [!r]) val p9 = [!r, 9] val p10 = (next r, [!r]) val p11 = [!r, 11]
    val p12 = (next r, [!r]) val p13 = [!r, 13] val p14 = (next r, [!r]) val p15 = [!r, 15]
    val p16 = (next r, [!r]) val p17 = [!r, 17] val p18 = (next r, [!r]) val p19 = [!r, 19]
    val p20 = (next r, [!r]) val p21 = [!r, 21] val p22 = (next r, [!r]) val p23 = [!r, 23]
    val p24 = (next r, [!r]) val p25 = [!r, 25] val p26 = (next r, [!r]) val p27 = [!r, 27]
    val p28 = (next r, [!r]) val p29 = [!r, 29] val p30 = (next r, [!r]) val p31 = [!r, 31]
    val p32 = (next r, [!r]) val p33 = [!r, 33] val p34 = (next r, [!r]) val p35 = [!r, 35]
    val p36 = (next r, [!r]) val p37 = [!r, 37] val p38 = (next r, [!r]) val p39 = [!r, 39]
    val p40 = (next r, [!r]) val p41 = [!r, 41] val p42 = (next r, [!r]) val p43 = [!r, 43]
    val p44 = (next r, [!r]) val p45 = [!r, 45] val p46 = (next r, [!r]) val p47 = [!r, 47]
    val p48 = (next r, [!r]) val p49 = [!r, 49] val p50 = (next r, [!r]) val p51 = [!r, 51]
    val p52 = (next r, [!r]) val p53 = [!r, 53] val p54 = (next r, [!r]) val p55 = [!r, 55]
    val p56 = (next r, [!r]) val p57 = [!r, 57] val p58 = (next r, [!r]) val p59 = [!r, 59]
    val p60 = (next r, [!r]) val p61 = [!r, 61] val p62 = (next r, [!r]) val p63 = [!r, 63]
    val p64 = (next r, [!r]) val p65 = [!r, 65] val p66 = (next r, [!r]) val p67 = [!r, 67]
    val p68 = (next r, [!r]) val p69 = [!r, 69] val p70 = (next r, [!r]) val p71 = [!r, 71]
    val p72 = (next r, [!r]) val p73 = [!r, 73] val p74 = (next r, [!r]) val p75 = [!r, 75]
    val p76 = (next r, [!r]) val p77 = [!r, 77] val p78 = (next r, [!r]) val p79 = [!r, 79]
    val p80 = (next r, [!r]) val p81 = [!r, 81] val p82 = (next r, [!r]) val p83 = [!r, 83]
    val p84 = (next r, [!r]) val p85 = [!r, 85] val p86 = (next r, [!r]) val p87 = [!r, 87]
    val p88 = (next r, [!r]) val p89 = [!r, 89]
    val (t0, q0) = (0 + #1 p70 + sum (#2 p70) + sum p41 + #1 p38 + sum (#2 p38) + sum p87
      + #1 p58 + sum (#2 p58) + #1 p84 + sum (#2 p84) + sum p81 + sum p63 + sum p33
      + #1 p88 + sum (#2 p88) + sum p29 + #1 p44 + sum (#2 p44) + sum p25 + sum p89 + sum p7 + sum p5
      + sum p37 + sum p15 + sum p75 + #1 p42 + sum (#2 p42) + #1 p30 + sum (#2 p30)
      + #1 p2 + sum (#2 p2) + #1 p68 + sum (#2 p68) + #1 p22 + sum (#2 p22) + #1 p72 + sum (#2 p72)
      + sum p77 + #1 p56 + sum (#2 p56) + sum p53 + sum p61 + #1 p36 + sum (#2 p36), [!r, 0])
    val (t1, q1) = (t0 + sum q0 + #1 p46 + sum (#2 p46) + sum p21 + #1 p4 + sum (#2 p4)
      + #1 p16 + sum (#2 p16) + #1 p64 + sum (#2 p64) + #1 p50 + sum (#2 p50) + #1 p26 + sum (#2 p26)
      + sum p85 + sum p71 + sum p19 + #1 p24 + sum (#2 p24) + #1 p78 + sum (#2 p78) + sum p11
      + #1 p74 + sum (#2 p74) + #1 p40 + sum (#2 p40) + sum p43 + #1 p34 + sum (#2 p34)
      + #1 p12 + sum (#2 p12) + sum p65 + #1 p18 + sum (#2 p18) + sum p51 + #1 p10 + sum (#2 p10)
      + #1 p54 + sum (#2 p54) + #1 p66 + sum (#2 p66) + sum p73 + sum p57 + sum p55
      + #1 p0 + sum (#2 p0) + #1 p86 + sum (#2 p86) + #1 p8 + sum (#2 p8), [!r, 1])
    val (t2, q2) = (t1 + sum q1 + #1 p28 + sum (#2 p28) + #1 p62 + sum (#2 p62) + sum p39 + sum p17
      + sum p9 + #1 p80 + sum (#2 p80) + sum p49 + sum p23 + sum p35 + #1 p52 + sum (#2 p52) + sum p27
      + sum p1 + #1 p76 + sum (#2 p76) + sum p13 + sum p69 + #1 p48 + sum (#2 p48)
      + #1 p82 + sum (#2 p82) + #1 p60 + sum (#2 p60) + sum p47 + #1 p14 + sum (#2 p14)
      + #1 p20 + sum (#2 p20) + #1 p6 + sum (#2 p6) + sum p31 + sum p59 + sum p3 + sum p67 + sum p83
      + sum p45 + #1 p32 + sum (#2 p32) + sum p79, [!r, 2])
  in t2 + sum q2 end
val r = ref (List.length (CommandLine.arguments ()))
val start = live ()
val () = print (Int.toString (early (r, start) - early (r, start)) ^ "\n")
val () = print (Int.toString (late (r, start) - late (r, start)) ^ "\n")
fun loop (k : int, s : int) : int = if k = 0 then s else (r := k; loop (k - 1, (s * 7 + mixed r + own r) mod 1000003))
val () = print ("mixed " ^ Int.toString (loop (30, 0)) ^ "\n")
