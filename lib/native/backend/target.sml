(* The x86-64 target of the native back end (docs/plans/performance/
   ir-and-optimization.md, D26 A): its registers and their classes, the
   roles the runtime gives some of them, the convention of its calls and
   the operand forms the selection makes. The roles are those of tier 2
   (runtime/register/README.md) and of NativeAsm: the VM in r13, the frame's
   base in r14, the allocation pointer in rbp, the count's register r15
   (kept, never written: D31); rax and r11, xmm0, xmm1 and xmm15 are any
   item's scratch; the rest are allocated, and no register survives a call. *)
structure NativeTarget =
struct
  structure X = X64

  val rax = 0 val rcx = 1 val rdx = 2 val rbx = 3 val rsp = 4 val rbp = 5 val rsi = 6 val rdi = 7
  val r8 = 8 val r9 = 9 val r10 = 10 val r11 = 11 val r12 = 12 val r13 = 13 val r14 = 14 val r15 = 15

  val vm = NativeAsm.vm
  val base = NativeAsm.base
  val heap = NativeAsm.heap
  val count = r15

  (* the registers allocated, each class's in the order the scan prefers *)
  val gPool = [rbx, r12, rsi, rdi, r10, r9, r8, rcx, rdx]
  (* a known native call's arguments (D29 B): up to six, in these *)
  val argRegs = [rdi, rsi, rdx, rcx, r8, r9]
  val maxRegArgs = 6
  (* its results (D29 B): the first in rax, the next four in rdx and then
     the argument registers after it, the rest in the VM's return area *)
  val resultRegs = [rax, rdx, rcx, r8, r9]
  val maxResultRegs = 4

  (* The convention of the calls into C, Windows's or the System V one, as
     the JIT's code follows either (runtime/register/jit/asm_x64.c): the
     register of the n-th argument, the VM the 0th; what a call may change of
     the allocated registers; and where a slow path keeps the xmm registers
     live across one. By Windows's convention C keeps rsi, rdi and xmm6 to
     xmm15, which the scan then prefers, and writes in the 32 bytes above its
     return address: the frame that the code runs in (as_stub_enter) has those
     at its bottom and room for the other four registers above them, so that the
     code never moves rsp. By the other the registers are kept below rsp,
     which the slow path moves. *)
  val windows = ref false
  val () = CompilerState.cellRoot ("NativeTarget.windows", windows)
  fun cArg n = List.nth (if !windows then [rcx, rdx, r8, r9] else [rdi, rsi, rdx, rcx], n)
  fun callerSaved r = List.exists (fn c => c = r) [r10, r9, r8, rcx, rdx] orelse (not (!windows) andalso (r = rsi orelse r = rdi))
  fun callerSavedF x = not (!windows) orelse x < 6
  fun fPool () = if !windows then [6, 7, 8, 9, 10, 11, 12, 13, 14, 2, 3, 4, 5] else [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]
  val keptAt = 32

  (* past 63 the collector takes each slot of a frame as a root, which a
     value in the slot allows (D27 A); a sync's word (fid << 12 | sp, in
     32 bits) wants its top under 4096 and the function under 2^20: a
     frame of maxFrame slots leaves room above it for what a call into C
     keeps there and its arguments *)
  val syncTopBits = 12
  val maxFrame = 4000
  val maxFunctions = 1048576

  fun memb (r, d) = X.Base {base = SOME r, index = NONE, disp = X.Int (IntInf.fromInt d)}
  fun mb (r, d) = X.M (memb (r, d))
  fun mbi (r, i, s, d) = X.M (X.Base {base = SOME r, index = SOME (i, s), disp = X.Int (IntInf.fromInt d)})
  fun imm n = X.I (X.Int (IntInf.fromInt n))
  fun slotOp s = mb (base, NativeLayout.VALUE_SIZE * s)
  fun vmf off = mb (vm, off)
  fun sym s = X.Sym {sym = s, add = 0, md = X.Plain}
  fun rip s = X.M (X.Rip (sym s))
end
