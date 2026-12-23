fun after (n : int) =
  n + 1
fun stop (n : int) = (Runtime.collect (); after n)
fun many (k : int) =
  let
    val l0 = [k + 0] val l1 = [k + 1] val l2 = [k + 2] val l3 = [k + 3] val l4 = [k + 4] val l5 = [k + 5] val l6 = [k + 6] val l7 = [k + 7]
    val l8 = [k + 8] val l9 = [k + 9] val l10 = [k + 10] val l11 = [k + 11] val l12 = [k + 12] val l13 = [k + 13] val l14 = [k + 14] val l15 = [k + 15]
    val l16 = [k + 16] val l17 = [k + 17] val l18 = [k + 18] val l19 = [k + 19] val l20 = [k + 20] val l21 = [k + 21] val l22 = [k + 22] val l23 = [k + 23]
    val l24 = [k + 24] val l25 = [k + 25] val l26 = [k + 26] val l27 = [k + 27] val l28 = [k + 28] val l29 = [k + 29] val l30 = [k + 30] val l31 = [k + 31]
    val l32 = [k + 32] val l33 = [k + 33] val l34 = [k + 34] val l35 = [k + 35] val l36 = [k + 36] val l37 = [k + 37] val l38 = [k + 38] val l39 = [k + 39]
    val l40 = [k + 40] val l41 = [k + 41] val l42 = [k + 42] val l43 = [k + 43] val l44 = [k + 44] val l45 = [k + 45] val l46 = [k + 46] val l47 = [k + 47]
    val l48 = [k + 48] val l49 = [k + 49] val l50 = [k + 50] val l51 = [k + 51] val l52 = [k + 52] val l53 = [k + 53] val l54 = [k + 54] val l55 = [k + 55]
    val l56 = [k + 56] val l57 = [k + 57] val l58 = [k + 58] val l59 = [k + 59] val l60 = [k + 60] val l61 = [k + 61] val l62 = [k + 62] val l63 = [k + 63]
    val l64 = [k + 64] val l65 = [k + 65] val l66 = [k + 66] val l67 = [k + 67] val l68 = [k + 68] val l69 = [k + 69] val l70 = [k + 70] val l71 = [k + 71]
    val l72 = [k + 72] val l73 = [k + 73] val l74 = [k + 74] val l75 = [k + 75] val l76 = [k + 76] val l77 = [k + 77] val l78 = [k + 78] val l79 = [k + 79]
    val n = hd l0 + hd l1 + hd l2 + hd l3 + hd l4 + hd l5 + hd l6 + hd l7 + hd l8 + hd l9 + hd l10
      + hd l11 + hd l12 + hd l13 + hd l14 + hd l15 + hd l16 + hd l17 + hd l18 + hd l19 + hd l20
      + hd l21 + hd l22 + hd l23 + hd l24 + hd l25 + hd l26 + hd l27 + hd l28 + hd l29 + hd l30
      + hd l31 + hd l32 + hd l33 + hd l34 + hd l35 + hd l36 + hd l37 + hd l38 + hd l39 + hd l40
      + hd l41 + hd l42 + hd l43 + hd l44 + hd l45 + hd l46 + hd l47 + hd l48 + hd l49 + hd l50
      + hd l51 + hd l52 + hd l53 + hd l54 + hd l55 + hd l56 + hd l57 + hd l58 + hd l59 + hd l60
      + hd l61 + hd l62 + hd l63 + hd l64 + hd l65 + hd l66 + hd l67 + hd l68 + hd l69 + hd l70
      + hd l71 + hd l72 + hd l73 + hd l74 + hd l75 + hd l76 + hd l77 + hd l78 + hd l79
  in stop n + k end
(* The debugger shows a variable for as long as its frame has it, however many
   registers the frame has: many waits, its eighty lists read for the last
   time, while stop collects; tests/repl/debugmany.in stops in after. *)
