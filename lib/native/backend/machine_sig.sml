(* A machine of the native back end (docs/plans/performance/
   ir-and-optimization.md, M21, D26 A, D35): what the selection
   (NativeSelectFn), the emission (NativeEmitFn) and the allocation are
   told of it beyond the neutral level (NATIVE_ASM) and the runtime's
   sequences (NATIVE_SEQUENCES), over which they are written once. NativeX64
   and NativeA64 are the two. An operation takes the buffer where it is
   straight-line code, and the function that emits an instruction (`ins`)
   where it moves the machine stack's pointer or leaves the code, which the
   emission keeps account of. A register is a number; the operations of the
   neutral level keep what they are not said to change. *)
signature NATIVE_MACHINE =
sig
  structure N : NATIVE_ASM
  structure S : NATIVE_SEQUENCES
  sharing type S.t = N.t
  type place
  type symbol
  type fixup
  exception Encode of string

  (* ---- the registers and their roles ---- *)
  (* those the scan gives out, of each class, in the order it prefers,
     every number below 32 (the reals' by the target's convention of the
     calls into C) *)
  val gPool : int list
  val fPool : unit -> int list
  (* the scratch registers of every item, none in the pools: s0, C's result
     and a native function's first, and s1; two for reals; and one more, for
     a cycle of moves *)
  val s0 : N.reg
  val s1 : N.reg
  val f0 : N.freg
  val f1 : N.freg
  val f2 : N.freg
  (* the register of the count (kept, never written: D31), and that of the
     function's word of a call by the VM's protocol, no register of the
     pools (it may be s1) *)
  val count : N.reg
  val callee : N.reg
  (* a known native call's arguments, and its results: s0, and up to
     maxResultRegs more (D29 B), which the return barrier keeps (masm.c) *)
  val argRegs : N.reg list
  val resultRegs : N.reg list
  val maxResultRegs : int
  (* the arguments of a call into C, the VM its first, 0 *)
  val cArg : int -> N.reg

  (* ---- the limits of a frame and of a sync's word, fid << syncTopBits | top ---- *)
  val maxFrame : int
  val maxFunctions : int
  val syncTopBits : int

  (* ---- the buffer, whose labels are numbers, the first 0 ---- *)
  (* makes the code ready for a landing to begin at its end: the word a
     frame returns by is odd, by the landing's address (oddLandings) or by
     what is added to it *)
  val landing : N.t -> unit
  val oddLandings : bool
  (* room for a table of so many numbers of 32 bits, zeros, at the label *)
  val table : N.t * N.label * int -> unit
  val finish : N.t -> {code : Word8Vector.vector, fixups : fixup list, labelOffset : int -> int option}
  (* what an instruction does beside its work: takes so many bytes more of
     the machine stack (or gives them back), or leaves the code for good *)
  datatype effect = Nothing | Takes of int | Leaves
  val effect : N.instr -> effect

  (* ---- calls into C ---- *)
  (* the VM made exact for one that may collect: the pc written, the word
     and the slots' mask given to the stub; and what C may have moved read
     again (s0 kept). They clobber s0, but for the reload, and s1. *)
  val sync : (N.instr -> unit) * {pc : int, word : IntInf.int, live : IntInf.int} -> unit
  val reload : (N.instr -> unit) -> unit
  (* the code they call, by the names those calls use *)
  val stubs : (string * ((N.instr -> unit) -> unit)) list
  (* the call, the VM made its first argument, the others set *)
  val callC : (N.instr -> unit) * place -> unit
  (* the registers of the pools it may change; the reals of them kept on
     the machine stack, whose pointer keepReals moves by the bytes it gives
     (none where the frame has room), and taken back; and the stack given
     those bytes back alone *)
  val callerSaved : N.reg -> bool
  val callerSavedReal : N.freg -> bool
  val keepReals : (N.instr -> unit) * N.freg list -> int
  val takeReals : (N.instr -> unit) * N.freg list * int -> unit
  val dropStack : (N.instr -> unit) * int -> unit

  (* ---- places the layout fills, and jumps ---- *)
  (* the slot of a helper's address or of a real constant (H<name> and
     R<index>, the names NativeEmitFn's layout knows), and a function's native
     entry *)
  val place : string -> place
  val function : int -> symbol
  val loadPlace : (N.instr -> unit) * place * N.reg -> unit
  val loadReal : (N.instr -> unit) * place * N.freg -> unit
  val jumpPlace : (N.instr -> unit) * place -> unit
  val jumpFunction : (N.instr -> unit) * symbol -> unit
  val jumpReg : (N.instr -> unit) * N.reg -> unit
  (* to the address in memory at b + k, a number an int's code holds *)
  val jumpMem : (N.instr -> unit) * N.reg * int -> unit
  (* a frame's return word: that of the landing at a label, and the jump
     to where the word at b + k says *)
  val returnWord : N.t * N.reg * N.label -> unit
  val return : (N.instr -> unit) * N.reg * int -> unit
  (* where in the function's code a fixup is, and the symbol and the number
     added to it; NONE for one of a label never bound *)
  val named : fixup -> {offset : int, symbol : string, add : int} option
  (* `fill (code, at, fixup, t)` writes the field at offset `at` of the
     image's code for a target at offset `t` (the number added counted in);
     and the ELF relocation that fills it in an executable's object *)
  val fill : Word8Array.array * int * fixup * int -> unit
  val relocation : fixup -> int

  (* ---- what the neutral level lacks ---- *)
  (* the flags of a C int in x, and of the 32 bits or the 16 at b + k,
     against a small number, or against x; of x against any number; and of
     the byte, or the 64 bits, at b + ix + k against those of x *)
  val cmpInt : N.t * N.reg * int -> unit
  val cmpIntM : N.t * N.reg * N.reg * int -> unit
  val cmp16MI : N.t * N.reg * int * int -> unit
  val cmpImm : N.t * N.reg * IntInf.int -> unit
  val cmpByteAt : N.t * N.reg * N.reg * N.reg * int -> unit
  val cmp64At : N.t * N.reg * N.reg * N.reg * int -> unit
  (* 0 into x, x the smaller of u and v (unsigned), v kept *)
  val zero : N.t * N.reg -> unit
  val minimum : N.t * N.reg * N.reg * N.reg -> unit
  (* the byte at b + ix + k, zero-extended, and the 32 bits at b + s ix + k
     (s 2 or 4), sign-extended; a byte stored at b + ix + k; the 64 bits at
     b + k less one *)
  val ld8x : N.t * N.reg * N.reg * N.reg * int -> unit
  val ld32sx : N.t * N.reg * N.reg * N.reg * int * int -> unit
  val st8x : N.t * N.reg * N.reg * int * N.reg -> unit
  val decrement : N.t * N.reg * int -> unit
  (* the bool of a condition, and the order (LESS, EQUAL, GREATER: the
     words 1, 3, 5) of the conditions ge (EQUAL or GREATER) and gt, into d;
     s0 and s1 clobbered *)
  val bool : N.t * N.cond * N.reg -> unit
  val order : N.t * N.cond * N.cond * N.reg -> unit
  (* half of x, unsigned, into d, and whether that is 0 (`Equal`) *)
  val halve : N.t * N.reg * N.reg -> unit
  (* s1 shifted by the count in s0, 0 to 63, left or right (unsigned) *)
  val shift : N.t * bool -> unit
  (* the number in s0 over the one in s1, the quotient or (false) the
     remainder into s0: rounded to minus infinity, to zero, and unsigned.
     The divisor is not 0, nor ~1 where they are signed; s1 clobbered. *)
  val divFloor : N.t * (N.instr -> unit) * bool -> unit
  val divTrunc : N.t * (N.instr -> unit) * bool -> unit
  val divUnsigned : N.t * (N.instr -> unit) * bool -> unit
  (* the high half of the product of the numbers in s0 and s1, signed
     (true) or not, into s0; s1 kept, x, another register, clobbered *)
  val mulHigh : N.t * bool * N.reg -> unit

  (* ---- reals ---- *)
  (* a frame's raw slots (D27 B): into x what the next two take the frame's
     part of the area beside the stack by, made of VM.raw_delta, good until
     the frame or the area moves; and the double in raw slot r loaded, or
     stored *)
  val rawBase : N.t * N.reg -> unit
  val loadRaw : N.t * N.freg * N.reg * int -> unit
  val storeRaw : N.t * N.reg * int * N.freg -> unit
  datatype relation = Greater | GreaterEq | Equal
  (* the bool of a relation of x to y, false on a NaN; and a jump where it does not hold *)
  val realBool : N.t * relation * N.freg * N.freg * N.reg -> unit
  val realUnless : N.t * relation * N.freg * N.freg * N.label -> unit
  datatype arithmetic = Add | Sub | Mul | Div
  val arithmetic : N.t * arithmetic * N.freg * N.freg * N.freg -> unit
  val negate : N.t * N.freg * N.freg -> unit
  val absolute : N.t * N.freg * N.freg -> unit
  val ofInt : N.t * N.freg * N.reg -> unit
  (* the real in x as an integer in s0, truncated (0), its floor (~1) or its
     ceiling (1): past 63 bits, or by way of the label, where they do not
     hold it or it is a NaN *)
  val toInt : N.t * int * N.freg * N.label -> unit
end
