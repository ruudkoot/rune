(* An image of native code (docs/plans/performance/ir-and-optimization.md,
   M13, delivery (a)): the code the back end made of a program's functions,
   which the register VM places in its JIT's region beside the program
   (runtime/register/jit/aot.c, `runevm --native`). *)
signature NATIVE_IMAGE =
sig
  (* A place the code is entered at from outside, by a return.

     Its offset from the function's start, the bytecode's pc the frame
     shows while it waits there, and the frame's slots that hold a
     value there (bit i, slot i). *)
  type landing = {offset : int, pc : int, mask : IntInf.int}

  (* A place where the code of a frame of more than 64 slots calls into C.

     The pc the frame shows there, its own among the function's, and the
     frame's slots past the 64th that hold a value there, as a landing's
     mask has them: which of the first 64 do the code tells the VM itself. *)
  type sync = {pc : int, mask : IntInf.int}

  (* A function's code.

     Its id, where it starts in the code and its size, the offset of its
     entry for a known call (arguments in registers), its frame's slots,
     the room it wants above its base, its landings and, of a frame of more
     than 64 slots, its syncs. *)
  type func = {id : int, start : int, size : int, regEntry : int, frame : int, need : int, landings : landing list, syncs : sync list}

  (* An image: the native code of a program's functions.

     The layout it is made for (`NativeLayout.layoutKey`), the program's
     file it goes with (its hash, `hash`, and its size), the program's
     functions, the functions it has, the code, the slots of the helpers to
     fill (offset and name) and those of the real constants (offset and the
     constant's index in the program's table), and flags: 1 where some
     function gives results past its first in registers to its callers'
     native code, which the loader refuses where the program has begun in
     the interpreter; 2 where C is called by Windows's convention; 4 for
     AArch64; and 8 where some frame has raw slots, whose area beside the
     stack the loader then makes. *)
  type image = {layoutKey : int, programHash : int, programSize : int, nprog : int, funcs : func list,
                code : Word8Vector.vector, helpers : (int * string) list, reals : (int * int) list, flags : int}

  (* `version` is the version of the layout `encode` writes. *)
  val version : int

  (* `hash v` is the FNV-1a hash of the bytes of `v`, its low 30 bits (an
     int of 31 bits holds it), which an image names its program's file by.

     Example: `NativeImage.hash (Word8Vector.fromList []) = 0x011C9DC5` *)
  val hash : Word8Vector.vector -> int

  (* `encode i` is the file of the image `i`: a header of eleven 32-bit
     words, then the helpers, the reals, the functions and the code.

     The header holds "RNAT", `version`, the layout's key, the program's
     hash and size, its functions, the image's functions, the code's
     bytes, the helpers, the reals and the flags, little-endian; the
     loader reads it so (runtime/register/jit/aot.c). What the landings and
     the syncs of a function have past the 64th slot is there once for all
     that have the same. *)
  val encode : image -> Word8Vector.vector

  (* `decode v` is the image whose file `v` is, as `encode` wrote it.

     Raises `Fail` where `v` is not such a file. *)
  val decode : Word8Vector.vector -> image
end
