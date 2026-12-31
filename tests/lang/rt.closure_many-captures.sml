(* A local function that captures 300 variables, given to a loop: the
   compiler makes no function of so many parameters (Target.maxArgs) of the
   two, whose calls would write their arguments past the room that native
   code asks for (rune --native, runevm --native). Called at each depth of
   the stack up to 100 *)
fun row (a : int array, i : int) =
  let fun at k = Array.sub (a, 10 * i + k)
  in (at 0, at 1, at 2, at 3, at 4, at 5, at 6, at 7, at 8, at 9) end
fun loop (f : int -> int) (n : int) (acc : int) : int =
  if n <= 0 then acc else loop f (n - 1) (acc + f n)
fun run (a : int array) : int =
  let
    val (x0, x1, x2, x3, x4, x5, x6, x7, x8, x9) = row (a, 0)
    val (x10, x11, x12, x13, x14, x15, x16, x17, x18, x19) = row (a, 1)
    val (x20, x21, x22, x23, x24, x25, x26, x27, x28, x29) = row (a, 2)
    val (x30, x31, x32, x33, x34, x35, x36, x37, x38, x39) = row (a, 3)
    val (x40, x41, x42, x43, x44, x45, x46, x47, x48, x49) = row (a, 4)
    val (x50, x51, x52, x53, x54, x55, x56, x57, x58, x59) = row (a, 5)
    val (x60, x61, x62, x63, x64, x65, x66, x67, x68, x69) = row (a, 6)
    val (x70, x71, x72, x73, x74, x75, x76, x77, x78, x79) = row (a, 7)
    val (x80, x81, x82, x83, x84, x85, x86, x87, x88, x89) = row (a, 8)
    val (x90, x91, x92, x93, x94, x95, x96, x97, x98, x99) = row (a, 9)
    val (x100, x101, x102, x103, x104, x105, x106, x107, x108, x109) = row (a, 10)
    val (x110, x111, x112, x113, x114, x115, x116, x117, x118, x119) = row (a, 11)
    val (x120, x121, x122, x123, x124, x125, x126, x127, x128, x129) = row (a, 12)
    val (x130, x131, x132, x133, x134, x135, x136, x137, x138, x139) = row (a, 13)
    val (x140, x141, x142, x143, x144, x145, x146, x147, x148, x149) = row (a, 14)
    val (x150, x151, x152, x153, x154, x155, x156, x157, x158, x159) = row (a, 15)
    val (x160, x161, x162, x163, x164, x165, x166, x167, x168, x169) = row (a, 16)
    val (x170, x171, x172, x173, x174, x175, x176, x177, x178, x179) = row (a, 17)
    val (x180, x181, x182, x183, x184, x185, x186, x187, x188, x189) = row (a, 18)
    val (x190, x191, x192, x193, x194, x195, x196, x197, x198, x199) = row (a, 19)
    val (x200, x201, x202, x203, x204, x205, x206, x207, x208, x209) = row (a, 20)
    val (x210, x211, x212, x213, x214, x215, x216, x217, x218, x219) = row (a, 21)
    val (x220, x221, x222, x223, x224, x225, x226, x227, x228, x229) = row (a, 22)
    val (x230, x231, x232, x233, x234, x235, x236, x237, x238, x239) = row (a, 23)
    val (x240, x241, x242, x243, x244, x245, x246, x247, x248, x249) = row (a, 24)
    val (x250, x251, x252, x253, x254, x255, x256, x257, x258, x259) = row (a, 25)
    val (x260, x261, x262, x263, x264, x265, x266, x267, x268, x269) = row (a, 26)
    val (x270, x271, x272, x273, x274, x275, x276, x277, x278, x279) = row (a, 27)
    val (x280, x281, x282, x283, x284, x285, x286, x287, x288, x289) = row (a, 28)
    val (x290, x291, x292, x293, x294, x295, x296, x297, x298, x299) = row (a, 29)
    fun f y =
      y
      + x0 + x1 + x2 + x3 + x4 + x5 + x6 + x7 + x8 + x9
      + x10 + x11 + x12 + x13 + x14 + x15 + x16 + x17 + x18 + x19
      + x20 + x21 + x22 + x23 + x24 + x25 + x26 + x27 + x28 + x29
      + x30 + x31 + x32 + x33 + x34 + x35 + x36 + x37 + x38 + x39
      + x40 + x41 + x42 + x43 + x44 + x45 + x46 + x47 + x48 + x49
      + x50 + x51 + x52 + x53 + x54 + x55 + x56 + x57 + x58 + x59
      + x60 + x61 + x62 + x63 + x64 + x65 + x66 + x67 + x68 + x69
      + x70 + x71 + x72 + x73 + x74 + x75 + x76 + x77 + x78 + x79
      + x80 + x81 + x82 + x83 + x84 + x85 + x86 + x87 + x88 + x89
      + x90 + x91 + x92 + x93 + x94 + x95 + x96 + x97 + x98 + x99
      + x100 + x101 + x102 + x103 + x104 + x105 + x106 + x107 + x108 + x109
      + x110 + x111 + x112 + x113 + x114 + x115 + x116 + x117 + x118 + x119
      + x120 + x121 + x122 + x123 + x124 + x125 + x126 + x127 + x128 + x129
      + x130 + x131 + x132 + x133 + x134 + x135 + x136 + x137 + x138 + x139
      + x140 + x141 + x142 + x143 + x144 + x145 + x146 + x147 + x148 + x149
      + x150 + x151 + x152 + x153 + x154 + x155 + x156 + x157 + x158 + x159
      + x160 + x161 + x162 + x163 + x164 + x165 + x166 + x167 + x168 + x169
      + x170 + x171 + x172 + x173 + x174 + x175 + x176 + x177 + x178 + x179
      + x180 + x181 + x182 + x183 + x184 + x185 + x186 + x187 + x188 + x189
      + x190 + x191 + x192 + x193 + x194 + x195 + x196 + x197 + x198 + x199
      + x200 + x201 + x202 + x203 + x204 + x205 + x206 + x207 + x208 + x209
      + x210 + x211 + x212 + x213 + x214 + x215 + x216 + x217 + x218 + x219
      + x220 + x221 + x222 + x223 + x224 + x225 + x226 + x227 + x228 + x229
      + x230 + x231 + x232 + x233 + x234 + x235 + x236 + x237 + x238 + x239
      + x240 + x241 + x242 + x243 + x244 + x245 + x246 + x247 + x248 + x249
      + x250 + x251 + x252 + x253 + x254 + x255 + x256 + x257 + x258 + x259
      + x260 + x261 + x262 + x263 + x264 + x265 + x266 + x267 + x268 + x269
      + x270 + x271 + x272 + x273 + x274 + x275 + x276 + x277 + x278 + x279
      + x280 + x281 + x282 + x283 + x284 + x285 + x286 + x287 + x288 + x289
      + x290 + x291 + x292 + x293 + x294 + x295 + x296 + x297 + x298 + x299
  in loop f 3 0 end
val numbers = Array.tabulate (300, fn i => i + 1)
fun deep (d : int) : int = if d = 0 then run numbers else 1 + deep (d - 1)
fun sweep (d : int) : string =
  if d > 100 then "all right\n"
  else if deep d = 135456 + d then sweep (d + 1)
  else "wrong at depth " ^ Int.toString d ^ "\n"
val () = print (sweep 0)
