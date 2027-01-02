(* The room of a frame claimed where the stack's clean part ends within it
   (VM.stack_clean, runtime/vm.h): every slot of the frame is a value before
   the code has written it, which the .vmargs' check of the heap holds
   before each collection. deep leaves pointers in the stack far above, and
   a collection moves what they point at and cleans no more than a part of
   it; wide, whose frame has more than two hundred slots, then goes down past
   that part's end and collects at the bottom, where no frame of it has
   written most of its slots. on moves where the frames begin. *)
fun next (r : int ref) = (r := !r + 1; if !r > 1000000000 then raise Fail "never" else !r)
fun deep (n, l) : int = if n = 0 then List.length l else deep (n - 1, n :: l) + hd l
fun wide (n : int, r : int ref) : int =
  let
    val below = if n = 0 then (Runtime.collect (); 0) else wide (n - 1, r)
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
    val a96 = next r val a97 = next r val a98 = next r val a99 = next r val a100 = next r val a101 = next r
    val a102 = next r val a103 = next r val a104 = next r val a105 = next r val a106 = next r val a107 = next r
    val a108 = next r val a109 = next r val a110 = next r val a111 = next r val a112 = next r val a113 = next r
    val a114 = next r val a115 = next r val a116 = next r val a117 = next r val a118 = next r val a119 = next r
    val a120 = next r val a121 = next r val a122 = next r val a123 = next r val a124 = next r val a125 = next r
    val a126 = next r val a127 = next r val a128 = next r val a129 = next r val a130 = next r val a131 = next r
    val a132 = next r val a133 = next r val a134 = next r val a135 = next r val a136 = next r val a137 = next r
    val a138 = next r val a139 = next r val a140 = next r val a141 = next r val a142 = next r val a143 = next r
    val a144 = next r val a145 = next r val a146 = next r val a147 = next r val a148 = next r val a149 = next r
    val a150 = next r val a151 = next r val a152 = next r val a153 = next r val a154 = next r val a155 = next r
    val a156 = next r val a157 = next r val a158 = next r val a159 = next r val a160 = next r val a161 = next r
    val a162 = next r val a163 = next r val a164 = next r val a165 = next r val a166 = next r val a167 = next r
    val a168 = next r val a169 = next r val a170 = next r val a171 = next r val a172 = next r val a173 = next r
    val a174 = next r val a175 = next r val a176 = next r val a177 = next r val a178 = next r val a179 = next r
    val a180 = next r val a181 = next r val a182 = next r val a183 = next r val a184 = next r val a185 = next r
    val a186 = next r val a187 = next r val a188 = next r val a189 = next r val a190 = next r val a191 = next r
    val a192 = next r val a193 = next r val a194 = next r val a195 = next r val a196 = next r val a197 = next r
    val a198 = next r val a199 = next r
  in
    (below +
      a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9 + a10 + a11 + a12 + a13 +
      a14 + a15 + a16 + a17 + a18 + a19 + a20 + a21 + a22 + a23 + a24 + a25 + a26 + a27 +
      a28 + a29 + a30 + a31 + a32 + a33 + a34 + a35 + a36 + a37 + a38 + a39 + a40 + a41 +
      a42 + a43 + a44 + a45 + a46 + a47 + a48 + a49 + a50 + a51 + a52 + a53 + a54 + a55 +
      a56 + a57 + a58 + a59 + a60 + a61 + a62 + a63 + a64 + a65 + a66 + a67 + a68 + a69 +
      a70 + a71 + a72 + a73 + a74 + a75 + a76 + a77 + a78 + a79 + a80 + a81 + a82 + a83 +
      a84 + a85 + a86 + a87 + a88 + a89 + a90 + a91 + a92 + a93 + a94 + a95 + a96 + a97 +
      a98 + a99 + a100 + a101 + a102 + a103 + a104 + a105 + a106 + a107 + a108 + a109 + a110 + a111 +
      a112 + a113 + a114 + a115 + a116 + a117 + a118 + a119 + a120 + a121 + a122 + a123 + a124 + a125 +
      a126 + a127 + a128 + a129 + a130 + a131 + a132 + a133 + a134 + a135 + a136 + a137 + a138 + a139 +
      a140 + a141 + a142 + a143 + a144 + a145 + a146 + a147 + a148 + a149 + a150 + a151 + a152 + a153 +
      a154 + a155 + a156 + a157 + a158 + a159 + a160 + a161 + a162 + a163 + a164 + a165 + a166 + a167 +
      a168 + a169 + a170 + a171 + a172 + a173 + a174 + a175 + a176 + a177 + a178 + a179 + a180 + a181 +
      a182 + a183 + a184 + a185 + a186 + a187 + a188 + a189 + a190 + a191 + a192 + a193 + a194 + a195 +
      a196 + a197 + a198 + a199) mod 1000003
  end
fun on (n, r) : int = if n = 0 then wide (30, r) else 1 + on (n - 1, r)
fun rounds (i, r, s) =
  if i = 0 then s
  else
    let
      val a = deep (3000, [0])
      val () = Runtime.collect ()
      val b = on (i, r)
    in rounds (i - 1, r, (s + a + b) mod 1000003) end
val () = print (Int.toString (rounds (12, ref 0, 0)) ^ "\n")
